class_name AiChronicler
extends Node

# ============================================================================
# 《黑铁领主》V0.3.0 原生外部 AI 史官服务（基于 Godot HTTPRequest）
# - 仅允许 http:// / https:// 端点，35 秒超时
# - 构建事实锚点调用 OpenAI 兼容 /chat/completions
# - 兼容 JSON 与 "标题：/正文：" 两行解析，失败无缝回退离线模板
# - 使用 session_epoch + request_id 防止读档/新开局后旧请求串档覆盖
# ============================================================================

signal chronicle_polished(request_id: int, entry_id: String, result: Dictionary)
signal connection_tested(ok: bool, message: String)

const CONFIG_PATH := "user://ai_config.json"
const DPAPI_KEY_PATH := "user://ai_key.dpapi"
const ENV_API_KEY := "BLACK_IRON_LORD_AI_API_KEY"
const DPAPI_ENTROPY := "BlackIronLord.AiChronicler.v1"
const STORAGE_MODE_SESSION := "session"
const STORAGE_MODE_OS_PROTECTED := "os_protected"
const REQUEST_TIMEOUT_SEC := 35.0
const TEST_TIMEOUT_SEC := 20.0

const DEFAULT_CONFIG: Dictionary = {
	"enabled": false,
	"baseUrl": "https://api.deepseek.com/v1",
	"apiKey": "",
	"model": "deepseek-chat",
	"styleNote": "严肃厚重的黑铁时代奇幻史官笔法，凝练克制，180~260字",
	"keyStorageMode": STORAGE_MODE_SESSION,
}

var config: Dictionary = DEFAULT_CONFIG.duplicate()
var config_path: String = CONFIG_PATH
var dpapi_key_path: String = DPAPI_KEY_PATH
var api_key_source: String = "none"
var migrated_legacy_plaintext: bool = false
var last_save_warning: String = ""
var session_epoch: int = 1

var _next_request_id: int = 1
var _active_requests: Dictionary = {}
var _test_http: HTTPRequest = null
var _test_started_msec: int = 0
var _test_model: String = ""


func _ready() -> void:
	load_config()


static func is_os_protected_supported() -> bool:
	return OS.get_name() == "Windows" and OS.has_method("execute_with_pipe")


static func _to_abs_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


static func _write_text_atomic(path: String, content: String) -> bool:
	var abs_path := _to_abs_path(path)
	var parent := abs_path.get_base_dir()
	if not parent.is_empty() and not DirAccess.dir_exists_absolute(parent):
		DirAccess.make_dir_recursive_absolute(parent)
	var tmp_path := "%s.tmp" % abs_path
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(content)
	file.flush()
	file.close()
	var err := DirAccess.rename_absolute(tmp_path, abs_path)
	if err != OK:
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)
			err = DirAccess.rename_absolute(tmp_path, abs_path)
	if err != OK:
		DirAccess.remove_absolute(tmp_path)
		return false
	return true


static func _remove_file_if_exists(path: String) -> void:
	var abs_path := _to_abs_path(path)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)


static func _dpapi_pipe(ps_cmd: String, input_line: String) -> Dictionary:
	if not is_os_protected_supported():
		return { "ok": false, "out": "" }
	if "\n" in input_line or "\r" in input_line:
		return { "ok": false, "out": "" }
	var t0 := Time.get_ticks_msec()
	var info: Dictionary = OS.execute_with_pipe(
		"powershell.exe",
		["-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass", "-Command", ps_cmd],
		false
	)
	var stdio: FileAccess = info.get("stdio", null)
	var pid: int = int(info.get("pid", -1))
	if stdio == null or pid <= 0:
		return { "ok": false, "out": "" }
	stdio.store_string(input_line + "\n")
	stdio.flush()
	var out_line := ""
	while OS.is_process_running(pid) or stdio.get_length() > 0:
		var chunk := stdio.get_line()
		if not chunk.is_empty():
			out_line = chunk
			break
		if Time.get_ticks_msec() - t0 > 8000:
			break
		OS.delay_msec(10)
	if OS.is_process_running(pid):
		OS.kill(pid)
	stdio.close()
	var cleaned := out_line.strip_edges()
	return { "ok": not cleaned.is_empty(), "out": cleaned }


static func _dpapi_protect(plain: String) -> Dictionary:
	var cmd := "Add-Type -AssemblyName System.Security; $s=[Console]::In.ReadLine(); $b=[Text.Encoding]::UTF8.GetBytes($s); $ent=[Text.Encoding]::UTF8.GetBytes('%s'); $e=[Security.Cryptography.ProtectedData]::Protect($b,$ent,[Security.Cryptography.DataProtectionScope]::CurrentUser); [Console]::Out.WriteLine([Convert]::ToBase64String($e))" % DPAPI_ENTROPY
	return _dpapi_pipe(cmd, plain)


static func _dpapi_unprotect(b64_blob: String) -> Dictionary:
	var cmd := "Add-Type -AssemblyName System.Security; $s=[Console]::In.ReadLine(); $b=[Convert]::FromBase64String($s); $ent=[Text.Encoding]::UTF8.GetBytes('%s'); $d=[Security.Cryptography.ProtectedData]::Unprotect($b,$ent,[Security.Cryptography.DataProtectionScope]::CurrentUser); [Console]::Out.WriteLine([Text.Encoding]::UTF8.GetString($d))" % DPAPI_ENTROPY
	return _dpapi_pipe(cmd, b64_blob.strip_edges())


static func _disk_payload_from_config(cfg: Dictionary) -> Dictionary:
	return {
		"enabled": bool(cfg.get("enabled", false)),
		"baseUrl": str(cfg.get("baseUrl", DEFAULT_CONFIG.baseUrl)),
		"model": str(cfg.get("model", DEFAULT_CONFIG.model)),
		"styleNote": str(cfg.get("styleNote", DEFAULT_CONFIG.styleNote)),
		"keyStorageMode": str(cfg.get("keyStorageMode", STORAGE_MODE_SESSION)),
	}


static func normalize_config(raw: Variant) -> Dictionary:
	var out := DEFAULT_CONFIG.duplicate()
	if raw is Dictionary:
		for key in DEFAULT_CONFIG:
			var value: Variant = raw.get(key)
			if typeof(value) == typeof(DEFAULT_CONFIG[key]):
				out[key] = value.strip_edges() if value is String else value
		var mode := str(out.get("keyStorageMode", STORAGE_MODE_SESSION))
		if mode not in [STORAGE_MODE_SESSION, STORAGE_MODE_OS_PROTECTED]:
			mode = STORAGE_MODE_SESSION
		if mode == STORAGE_MODE_OS_PROTECTED and not is_os_protected_supported():
			mode = STORAGE_MODE_SESSION
		out["keyStorageMode"] = mode
		if not out.apiKey.is_empty() and not (raw.get("baseUrl") is String):
			out.baseUrl = ""
	return out


func load_config() -> Dictionary:
	migrated_legacy_plaintext = false
	api_key_source = "none"
	var abs_cfg := _to_abs_path(config_path)
	var parsed: Variant = null
	if FileAccess.file_exists(abs_cfg):
		var file := FileAccess.open(abs_cfg, FileAccess.READ)
		if file != null:
			var json := JSON.new()
			if json.parse(file.get_as_text()) == OK:
				parsed = json.data
			file.close()

	config = normalize_config(parsed)
	var had_legacy_key := parsed is Dictionary and (parsed as Dictionary).has("apiKey")
	if had_legacy_key:
		var legacy_key := str(config.get("apiKey", "")).strip_edges()
		config["keyStorageMode"] = STORAGE_MODE_SESSION
		_write_text_atomic(config_path, JSON.stringify(_disk_payload_from_config(config), "  ") + "\n")
		if not legacy_key.is_empty():
			config["apiKey"] = legacy_key
			migrated_legacy_plaintext = true
			api_key_source = "migrated_session"
			return config.duplicate()

	if str(config.get("keyStorageMode", STORAGE_MODE_SESSION)) == STORAGE_MODE_OS_PROTECTED:
		var abs_dpapi := _to_abs_path(dpapi_key_path)
		if FileAccess.file_exists(abs_dpapi):
			var kf := FileAccess.open(abs_dpapi, FileAccess.READ)
			if kf != null:
				var blob := kf.get_as_text().strip_edges()
				kf.close()
				if not blob.is_empty():
					var dec := _dpapi_unprotect(blob)
					if bool(dec.get("ok", false)):
						config["apiKey"] = str(dec["out"])
						api_key_source = "os_protected"

	if str(config.get("apiKey", "")).is_empty():
		var env_key := OS.get_environment(ENV_API_KEY).strip_edges()
		if not env_key.is_empty():
			config["apiKey"] = env_key
			api_key_source = "env"

	return config.duplicate()


func save_config(next_cfg: Dictionary) -> Dictionary:
	last_save_warning = ""
	migrated_legacy_plaintext = false
	var norm := normalize_config(next_cfg)
	var wanted_mode := str(next_cfg.get("keyStorageMode", norm.get("keyStorageMode", STORAGE_MODE_SESSION)))
	if wanted_mode == STORAGE_MODE_OS_PROTECTED and not is_os_protected_supported():
		norm["keyStorageMode"] = STORAGE_MODE_SESSION
		last_save_warning = "当前系统不支持 Windows DPAPI 隔离保存，已自动切换为仅本次会话保存。"

	var key_text := str(norm.get("apiKey", ""))
	if str(norm.get("keyStorageMode", STORAGE_MODE_SESSION)) == STORAGE_MODE_OS_PROTECTED and not key_text.is_empty():
		var enc := _dpapi_protect(key_text)
		if bool(enc.get("ok", false)) and _write_text_atomic(dpapi_key_path, str(enc["out"]) + "\n"):
			api_key_source = "os_protected"
		else:
			norm["keyStorageMode"] = STORAGE_MODE_SESSION
			_remove_file_if_exists(dpapi_key_path)
			api_key_source = "session"
			last_save_warning = "Windows DPAPI 加密保存失败，为防止明文落盘已降级为仅本次会话保存。"
	else:
		_remove_file_if_exists(dpapi_key_path)
		api_key_source = "session" if not key_text.is_empty() else "none"

	if not _write_text_atomic(config_path, JSON.stringify(_disk_payload_from_config(norm), "  ") + "\n"):
		return {}
	config = norm
	return config.duplicate()


func clear_api_key() -> Dictionary:
	var cleared := config.duplicate()
	cleared["apiKey"] = ""
	_remove_file_if_exists(dpapi_key_path)
	migrated_legacy_plaintext = false
	var saved := save_config(cleared)
	api_key_source = "none"
	return saved


func get_security_meta() -> Dictionary:
	return {
		"keyStorageMode": str(config.get("keyStorageMode", STORAGE_MODE_SESSION)),
		"apiKeySource": api_key_source,
		"migratedLegacyPlaintext": migrated_legacy_plaintext,
		"osProtectedSupported": is_os_protected_supported(),
		"hasKey": not str(config.get("apiKey", "")).is_empty(),
	}


func bump_session_epoch() -> int:
	session_epoch += 1
	for req_id in _active_requests.keys():
		var info: Dictionary = _active_requests[req_id]
		var http: HTTPRequest = info.get("http", null)
		if is_instance_valid(http):
			http.cancel_request()
			http.queue_free()
	_active_requests.clear()
	return session_epoch


static func is_valid_http_url(url: String) -> bool:
	var parts := url.split("://", true, 1)
	if parts.size() != 2 or parts[0].to_lower() not in ["http", "https"]:
		return false
	var host := parts[1].get_slice("/", 0)
	return not host.is_empty() and "@" not in host and url == url.strip_escapes() and " " not in url


static func build_endpoint(base_url: String) -> String:
	var url := base_url.strip_edges().rstrip("/")
	if url.is_empty() or url.ends_with("/chat/completions"):
		return url
	return url + "/chat/completions"


static func _config_error(cfg: Dictionary) -> String:
	if cfg.baseUrl.is_empty() or cfg.model.is_empty():
		return "请先填写 API Base URL 与模型名称"
	if not is_valid_http_url(cfg.baseUrl):
		return "请填写有效的 HTTP 或 HTTPS 接口地址"
	if cfg.apiKey != cfg.apiKey.strip_escapes():
		return "API Key 包含无效控制字符"
	return ""


func _new_request(timeout: float) -> HTTPRequest:
	var http := HTTPRequest.new()
	http.timeout = timeout
	http.max_redirects = 0
	http.body_size_limit = 1024 * 1024
	add_child(http)
	return http


static func _post_chat(http: HTTPRequest, cfg: Dictionary, system_prompt: String, user_prompt: String,
		temperature: float, max_tokens: int) -> Error:
	var headers := PackedStringArray(["Content-Type: application/json"])
	if not cfg.apiKey.is_empty():
		headers.append("Authorization: Bearer %s" % cfg.apiKey)
	var body := JSON.stringify({
		"model": cfg.model,
		"messages": [
			{ "role": "system", "content": system_prompt },
			{ "role": "user", "content": user_prompt },
		],
		"temperature": temperature,
		"max_tokens": max_tokens,
	})
	return http.request(build_endpoint(cfg.baseUrl), headers, HTTPClient.METHOD_POST, body)


static func _truncate_text(text: String, max_len: int) -> String:
	var cleaned := text.replace("\r", " ").replace("\n", " ").strip_edges()
	if cleaned.length() <= max_len:
		return cleaned
	return "%s…" % cleaned.substr(0, max_len)


static func _strip_outer_quotes(text: String) -> String:
	const QUOTES := "\"'“”"
	return text.strip_edges().lstrip(QUOTES).rstrip(QUOTES).strip_edges()


static func _cleanup_wrapped_text(text: String) -> String:
	var trimmed := text.strip_edges()
	if trimmed.begins_with("```"):
		var first_nl := trimmed.find("\n")
		if first_nl >= 0:
			var rest := trimmed.substr(first_nl + 1)
			var end_fence := rest.rfind("```")
			if end_fence >= 0:
				return rest.substr(0, end_fence).strip_edges()
	return trimmed


static func _extract_chat_text(raw_body: String) -> String:
	var json := JSON.new()
	if json.parse(raw_body) != OK or not json.data is Dictionary:
		return ""
	var choices: Variant = json.data.get("choices")
	if not choices is Array or choices.is_empty() or not choices[0] is Dictionary:
		return ""
	var msg: Variant = choices[0].get("message")
	if not msg is Dictionary or not msg.get("content") is String:
		return ""
	return msg.content.strip_edges()


static func parse_ai_chronicle(text: String, fallback: Dictionary) -> Variant:
	var cleaned := _cleanup_wrapped_text(text)
	if cleaned.is_empty():
		return null

	var fallback_headline := str(fallback.get("headline", ""))
	var json_start := cleaned.find("{")
	var json_end := cleaned.rfind("}")
	if json_start >= 0 and json_end > json_start:
		var candidate := cleaned.substr(json_start, json_end - json_start + 1)
		var json := JSON.new()
		if json.parse(candidate) == OK and typeof(json.data) == TYPE_DICTIONARY:
			var parsed: Dictionary = json.data
			var h := _strip_outer_quotes(str(parsed.get("headline", ""))) if typeof(parsed.get("headline", null)) == TYPE_STRING else ""
			var b := _strip_outer_quotes(str(parsed.get("body", ""))) if typeof(parsed.get("body", null)) == TYPE_STRING else ""
			if not b.is_empty():
				return { "headline": h if not h.is_empty() else fallback_headline, "body": b }

	var lines := cleaned.replace("\r\n", "\n").split("\n")
	var headline := ""
	var in_body := false
	var body_lines: Array[String] = []
	for line in lines:
		var trimmed_line := line.strip_edges()
		if not in_body:
			var lower := trimmed_line.to_lower()
			if trimmed_line.begins_with("标题：") or trimmed_line.begins_with("标题:") or lower.begins_with("headline:") or lower.begins_with("headline："):
				var colon_idx := trimmed_line.find("：")
				if colon_idx < 0:
					colon_idx = trimmed_line.find(":")
				if colon_idx >= 0:
					headline = _strip_outer_quotes(trimmed_line.substr(colon_idx + 1))
				continue
			if trimmed_line.begins_with("正文：") or trimmed_line.begins_with("正文:") or lower.begins_with("body:") or lower.begins_with("body："):
				in_body = true
				var colon_idx2 := trimmed_line.find("：")
				if colon_idx2 < 0:
					colon_idx2 = trimmed_line.find(":")
				if colon_idx2 >= 0:
					var first_line := trimmed_line.substr(colon_idx2 + 1).strip_edges()
					if not first_line.is_empty():
						body_lines.append(first_line)
				continue
		elif not trimmed_line.is_empty():
			body_lines.append(trimmed_line)

	var body := _strip_outer_quotes("\n".join(body_lines))
	if body.is_empty():
		return null
	var final_headline := headline if not headline.is_empty() else fallback_headline
	if final_headline.is_empty():
		return null
	return { "headline": final_headline, "body": body }


func _month_label(month: int) -> String:
	if WorldLore.MONTH_LABELS.has(month):
		return str(WorldLore.MONTH_LABELS[month])
	return "%d月" % month


func _build_lore_notes(state: Dictionary) -> Array:
	var notes: Array = []
	var seen_ids: Array = state.get("seenEventIds", [])
	var roster_ids: Dictionary = {}
	for mem_var in state.get("roster", []):
		roster_ids[str((mem_var as Dictionary).get("id", ""))] = true

	if seen_ids.has("flag:chain_dragon_covenant"):
		notes.append("本邦已与天空之城利维希德重续百年白银灰约")
	elif seen_ids.has("flag:chain_dragon_iron"):
		notes.append("本邦曾以黑铁礼炮回应利维希德龙使，宣示地上秩序自主")
	elif seen_ids.has("flag:chain_sage_revealed"):
		notes.append("隐秘贤者已与领地共修密阁，黑铁矿脉与圣加兰镇纹的关联已入档")
	elif seen_ids.has("flag:iron_supremacy"):
		notes.append("领地正不顾地脉警告全速开采抑魔黑铁")
	elif seen_ids.has("flag:chain_ring_true"):
		notes.append("所罗门十二戒残章与断钥已重归军阵")
	elif seen_ids.has("flag:dark_pact"):
		notes.append("领地曾与魔女暗桩暗通款曲，黄昏修道院骑士长因此反目")

	if roster_ids.has("tavern_general_orlando") and roster_ids.has("evt_char_cedric_greyrose"):
		notes.append("奥兰多与塞德里克袖中各藏半枚断口吻合的裂戒")
	elif roster_ids.has("tavern_steward_elena"):
		notes.append("隐秘贤者学者伊莲娜正随行整理古加兰矿脉与遗迹拓片")

	if roster_ids.has("egg_char_apxia"):
		notes.append("初火铸者 APXS 之女阿普希娅（白发红瞳）正留驻内庭，所至之处灯火安宁")
	if roster_ids.has("egg_char_aleketr"):
		notes.append("观龙奇客 Aleketr 在幕中兼领外交与军务，仍惦记着云端龙裔使节")
	if roster_ids.has("egg_char_yusang"):
		notes.append("御桑天陌上正驱策反重力、克劳德与法典机三尊自律使魔并行修缮工坊")
	if roster_ids.has("egg_char_suethekitten"):
		notes.append("雪尾寻狐客 Suethekitten 带着几只蓬松白狐负责林野斥候与草木巡查")
	if roster_ids.has("egg_char_xiaolin"):
		if roster_ids.has("egg_char_suethekitten"):
			notes.append("Suethekitten 的养女小凛（白狐耳少女）亦在内庭司药祈福，与养父一同照看营中雪狐")
		else:
			notes.append("Suethekitten 的养女小凛（白狐耳少女）正留驻内庭司药祈福")
	if roster_ids.has("egg_char_four_spirits"):
		notes.append("魔导并行智库的四位成员同驻内庭，大肥鱼核账、小克校文、哈基米推演星图、龙娘统筹政务")

	var empire: Dictionary = state.get("empire", {})
	if str(empire.get("activeDecree", "")) == "arcane_inquisition":
		notes.append("现行抑魔肃清令沿用了圣加兰黄昏前夜的禁魔旧档")

	var res: Dictionary = state.get("resources", {})
	if float(res.get("relics", 0)) >= 2.0:
		notes.append("府库藏有圣加兰或古艾格斯时代遗物，引人侧目")

	if notes.size() > 4:
		return notes.slice(0, 4)
	return notes


func build_state_anchor(state: Dictionary, ledger: Dictionary) -> Dictionary:
	var districts_out: Array = []
	for dist in state.get("districts", []):
		var d: Dictionary = dist
		var b_list: Array = []
		for slot in d.get("buildings", []):
			var s: Dictionary = slot
			var b_type := str(s.get("type", ""))
			b_list.append({
				"name": GameConstants.BUILDING_DEFS.get(b_type, {}).get("name", b_type),
				"level": int(s.get("level", 1)),
				"activeLevel": int(s.get("activeLevel", 1)),
				"monthsLeft": int(s.get("monthsLeft", 0)),
			})
		districts_out.append({
			"name": str(d.get("name", "")),
			"kind": str(d.get("kind", "")),
			"governorAssigned": d.get("governorId", null) != null,
			"buildings": b_list,
		})

	var legions_out: Array = []
	for leg in state.get("legions", []):
		var l: Dictionary = leg
		if str(l.get("ownerId", "")) != "player":
			continue
		legions_out.append({
			"name": str(l.get("name", "")),
			"hexId": str(l.get("hexId", "")),
			"isImperial": bool(l.get("isImperial", false)),
			"size": int(l.get("size", 0)),
			"attack": int(l.get("attack", 0)),
			"defense": int(l.get("defense", 0)),
			"mobility": int(l.get("mobility", 0)),
			"morale": int(l.get("morale", 0)),
		})

	var factions_out: Array = []
	for fac in state.get("factions", []):
		var f: Dictionary = fac
		if not bool(f.get("alive", false)):
			continue
		var rel_key := str(f.get("relation", "neutral"))
		factions_out.append({
			"name": str(f.get("name", "")),
			"shortName": str(f.get("shortName", "")),
			"tier": str(f.get("tier", "")),
			"leaderName": str(f.get("leaderName", "")),
			"relation": str(WorldLore.RELATION_LABELS.get(rel_key, rel_key)),
			"opinion": int(f.get("opinion", 0)),
			"atWarWithPlayer": bool(f.get("atWarWithPlayer", false)),
			"hasTradePact": bool(f.get("hasTradePact", false)),
			"hasAlliance": bool(f.get("hasAlliance", false)),
			"isVassalOfPlayer": bool(f.get("isVassalOfPlayer", false)),
			"powerRating": int(f.get("powerRating", 0)),
			"lastMoveNote": str(f.get("lastMoveNote", "")),
		})

	var resources_out: Array = []
	var res_dict: Dictionary = state.get("resources", {})
	for key in GameConstants.RESOURCE_KEYS:
		resources_out.append({
			"key": str(key),
			"name": IronTheme.res_name(str(key)),
			"value": int(floor(float(res_dict.get(key, 0.0)))),
		})

	var owned_hexes := 0
	var controlled_nodes: Array = []
	for hex in state.get("hexes", []):
		var h: Dictionary = hex
		if str(h.get("ownerId", "")) == "player":
			owned_hexes += 1
			var ntype := str(h.get("nodeType", "none"))
			if ntype != "none":
				var nlore: Dictionary = WorldLore.NODE_LORE.get(ntype, {})
				controlled_nodes.append("%s（%s）" % [str(h.get("name", "")), str(nlore.get("name", ntype))])

	var stage_key := str(state.get("stage", "manor_lord"))
	var race_key := str(state.get("race", "human"))
	var season_key := str(ledger.get("season", state.get("season", "spring")))
	var month_num := int(ledger.get("month", state.get("month", 3)))
	var empire: Dictionary = state.get("empire", {})
	var pop: Dictionary = state.get("population", {})

	return {
		"calendar": {
			"year": int(ledger.get("year", state.get("year", 1952))),
			"month": month_num,
			"monthLabel": _month_label(month_num),
			"season": str(WorldLore.SEASON_LABELS.get(season_key, season_key)),
			"turn": int(ledger.get("turn", state.get("turn", 1))),
		},
		"realm": {
			"manor": str(state.get("manorName", "")),
			"lord": str(state.get("lordName", "")),
			"race": str((WorldLore.RACE_LORE.get(race_key, {}) as Dictionary).get("name", race_key)),
			"stage": stage_key,
			"stageTitle": str((WorldLore.STAGE_LORE.get(stage_key, {}) as Dictionary).get("title", stage_key)),
			"reputation": int(state.get("reputation", 0)),
		},
		"empire": {
			"established": bool(empire.get("established", false)),
			"empireName": str(empire.get("empireName", "")),
			"activeDecree": empire.get("activeDecree", null),
			"hegemonyScore": int(empire.get("hegemonyScore", 0)),
		},
		"resources": resources_out,
		"population": {
			"civilians": int(pop.get("civilians", 0)),
			"military": int(pop.get("military", 0)),
			"capacity": int(pop.get("capacity", 0)),
			"order": int(round(float(pop.get("order", 0)))),
		},
		"territory": {
			"ownedHexes": owned_hexes,
			"districtCount": districts_out.size(),
			"controlledNodes": controlled_nodes,
			"districts": districts_out,
		},
		"legions": legions_out,
		"factions": factions_out,
		"ledger": {
			"net": ledger.get("net", {}),
			"populationGrowth": int(ledger.get("populationGrowth", 0)),
			"foodShortage": bool(ledger.get("foodShortage", false)),
			"orderDelta": int(ledger.get("orderDelta", 0)),
			"actionsTaken": ledger.get("actionsTaken", []),
			"worldChanges": ledger.get("worldChanges", []),
			"eventSummaries": ledger.get("eventSummaries", []),
			"alerts": ledger.get("alerts", []),
		},
		"loreNotes": _build_lore_notes(state),
	}


func request_polish(state: Dictionary, entry: Dictionary, cfg_override: Dictionary = {}) -> int:
	var req_id := _next_request_id
	_next_request_id += 1
	var entry_id := str(entry.get("id", ""))
	var fallback := {
		"headline": str(entry.get("headline", "")),
		"body": str(entry.get("body", "")),
		"source": "deterministic",
	}

	var cfg := normalize_config(cfg_override) if not cfg_override.is_empty() else config
	var error := _config_error(cfg) if cfg.enabled else ""
	if not cfg.enabled or not error.is_empty():
		fallback["error"] = error
		call_deferred("emit_signal", "chronicle_polished", req_id, entry_id, fallback)
		return req_id

	var style_note: String = cfg.styleNote if not cfg.styleNote.is_empty() else DEFAULT_CONFIG.styleNote
	var ledger: Dictionary = entry.get("ledger", state.get("previewLedger", {}))
	var system_prompt := "\n".join([
		"你是《黑铁领主》第四纪元黑铁时代的皇家史官。",
		"写作风格：%s。" % style_note,
		"必须严格遵守以下铁律：",
		"1. 只能使用用户提供的【事实锚点】中的数字、人名、地名、爵位与事件，绝不编造或篡改任何数字；",
		"2. 用 2~4 句凝练考究的中文散文，总字数控制在 180~260 字，忠实反映当月气候、多资源收支盈亏、人口粮情与治安、疆域建筑与军团、当前爵位阶段（或帝国状态）以及地图上其他势力的动态；",
		"3. 保持严肃厚重的史诗基调，严禁色情或低俗描写；若锚点中 loreNotes 非空，可自然暗合其中一笔第四纪元暗史余韵，切忌生硬说教或编造未给出的数字；",
		"4. 只输出以下两种格式之一：纯 JSON {\"headline\":\"标题\",\"body\":\"正文\"}，或清晰的两行结构“标题：...\\n正文：...”；不要输出任何额外解释。",
	])

	var anchor := build_state_anchor(state, ledger)
	var user_prompt := "\n\n".join([
		"【事实锚点】\n%s" % JSON.stringify(anchor, "", false),
		"【离线草稿（仅供改写参考，数字不可改）】\n标题：%s\n正文：%s" % [fallback["headline"], fallback["body"]],
		"请基于以上事实锚点，以皇家史官口吻改写本月编年史。",
	])

	var http := _new_request(REQUEST_TIMEOUT_SEC)
	_active_requests[req_id] = {
		"http": http,
		"epoch": session_epoch,
		"entry_id": entry_id,
		"fallback": fallback,
	}
	http.request_completed.connect(_on_polish_completed.bind(req_id))
	var err := _post_chat(http, cfg, system_prompt, user_prompt, 0.7, 560)
	if err != OK:
		_cleanup_request(req_id)
		fallback["error"] = "发起 AI HTTP 请求失败（错误码 %d），已回退离线史官" % err
		call_deferred("emit_signal", "chronicle_polished", req_id, entry_id, fallback)
	return req_id


func _cleanup_request(req_id: int) -> void:
	if _active_requests.has(req_id):
		var info: Dictionary = _active_requests[req_id]
		var http: HTTPRequest = info.get("http", null)
		if is_instance_valid(http):
			http.queue_free()
		_active_requests.erase(req_id)


func _on_polish_completed(
	result_code: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray,
	req_id: int
) -> void:
	if not _active_requests.has(req_id):
		return
	var info: Dictionary = _active_requests[req_id]
	var req_epoch: int = int(info.get("epoch", -1))
	var entry_id: String = str(info.get("entry_id", ""))
	var fallback: Dictionary = info.get("fallback", {})
	_cleanup_request(req_id)

	# 防止读档/重开局后旧请求串档覆盖
	if req_epoch != session_epoch:
		return

	if result_code != HTTPRequest.RESULT_SUCCESS:
		fallback["error"] = "AI 请求超时" if result_code == HTTPRequest.RESULT_TIMEOUT else "AI 请求失败（代码 %d）" % result_code
	elif response_code < 200 or response_code >= 300:
		fallback["error"] = "AI 编年史调用失败（HTTP %d）" % response_code
	else:
		var content := _extract_chat_text(body.get_string_from_utf8())
		var parsed: Variant = parse_ai_chronicle(content, fallback)
		if parsed is Dictionary:
			parsed["source"] = "ai"
			chronicle_polished.emit(req_id, entry_id, parsed)
			return
		fallback["error"] = "AI 返回内容格式无法解析，已回退离线史官文本"
	chronicle_polished.emit(req_id, entry_id, fallback)


func test_connection(cfg_input: Dictionary) -> void:
	var cfg := normalize_config(cfg_input)
	var error := _config_error(cfg)
	if not error.is_empty():
		call_deferred("emit_signal", "connection_tested", false, error)
		return

	if is_instance_valid(_test_http):
		_test_http.cancel_request()
		_test_http.queue_free()

	_test_http = _new_request(TEST_TIMEOUT_SEC)
	_test_started_msec = Time.get_ticks_msec()
	_test_model = cfg.model
	_test_http.request_completed.connect(_on_test_completed)
	var err := _post_chat(_test_http, cfg, "你是连通性测试助手，只回复指定短语，不输出任何其他内容。",
		"请只回复：连通正常", 0.0, 24)
	if err != OK:
		_test_http.queue_free()
		_test_http = null
		call_deferred("emit_signal", "connection_tested", false, "无法发起连接请求（错误码 %d）" % err)


func _on_test_completed(
	result_code: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	var latency := maxi(0, Time.get_ticks_msec() - _test_started_msec)
	var model := _test_model
	if is_instance_valid(_test_http):
		_test_http.queue_free()
	_test_http = null

	if result_code != HTTPRequest.RESULT_SUCCESS:
		var reason := "请求超时" if result_code == HTTPRequest.RESULT_TIMEOUT else "网络错误（代码 %d）" % result_code
		connection_tested.emit(false, "连接失败（%d ms）：%s" % [latency, reason])
		return

	if response_code < 200 or response_code >= 300:
		connection_tested.emit(false, "连接失败（%d ms）：HTTP %d" % [latency, response_code])
		return

	var text := _extract_chat_text(body.get_string_from_utf8())
	if text.is_empty():
		connection_tested.emit(false, "连接失败（%d ms）：接口未返回有效文本" % latency)
		return

	connection_tested.emit(true, "连接成功（%d ms，模型 %s）：%s" % [latency, model, _truncate_text(text, 40)])
