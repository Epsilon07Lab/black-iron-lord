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
const REQUEST_TIMEOUT_SEC := 35.0
const TEST_TIMEOUT_SEC := 20.0

const DEFAULT_CONFIG: Dictionary = {
	"enabled": false,
	"baseUrl": "https://api.deepseek.com/v1",
	"apiKey": "",
	"model": "deepseek-chat",
	"styleNote": "严肃厚重的黑铁时代奇幻史官笔法，凝练克制，180~260字",
}

const BUILDING_LABELS: Dictionary = {
	"farm": "农场",
	"lumber_camp": "伐木场",
	"quarry": "采石场",
	"iron_mine": "铁矿场",
	"forge": "锻造厂",
	"workshop": "工坊",
	"alchemy_lab": "炼金室",
	"housing": "民居",
	"tavern": "酒馆",
	"market": "市场",
	"barracks": "兵营",
	"archery_range": "靶场与马厩",
	"city_wall": "城墙",
	"arcane_spire": "法师塔/种族秘殿",
	"manor_hall": "领主府邸",
	"council_hall": "议事厅",
	"royal_palace": "王宫",
	"imperial_senate": "帝国枢密院",
}

var config: Dictionary = DEFAULT_CONFIG.duplicate(true)
var session_epoch: int = 1

var _next_request_id: int = 1
var _active_requests: Dictionary = {}
var _test_http: HTTPRequest = null
var _test_started_msec: int = 0
var _test_model: String = ""


func _ready() -> void:
	load_config()


static func normalize_config(raw: Variant) -> Dictionary:
	var out := DEFAULT_CONFIG.duplicate(true)
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = raw
	if d.has("enabled"):
		out["enabled"] = bool(d["enabled"])
	if d.has("baseUrl") and typeof(d["baseUrl"]) == TYPE_STRING:
		out["baseUrl"] = str(d["baseUrl"])
	if d.has("apiKey") and typeof(d["apiKey"]) == TYPE_STRING:
		out["apiKey"] = str(d["apiKey"])
	if d.has("model") and typeof(d["model"]) == TYPE_STRING:
		out["model"] = str(d["model"])
	if d.has("styleNote") and typeof(d["styleNote"]) == TYPE_STRING:
		out["styleNote"] = str(d["styleNote"])
	return out


func load_config() -> Dictionary:
	if not FileAccess.file_exists(CONFIG_PATH):
		config = DEFAULT_CONFIG.duplicate(true)
		return config.duplicate(true)
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		config = DEFAULT_CONFIG.duplicate(true)
		return config.duplicate(true)
	var raw := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(raw) != OK:
		config = DEFAULT_CONFIG.duplicate(true)
		return config.duplicate(true)
	config = normalize_config(json.data)
	return config.duplicate(true)


func save_config(next_cfg: Dictionary) -> Dictionary:
	var norm := normalize_config(next_cfg)
	norm["baseUrl"] = str(norm["baseUrl"]).strip_edges()
	norm["apiKey"] = str(norm["apiKey"]).strip_edges()
	norm["model"] = str(norm["model"]).strip_edges()
	norm["styleNote"] = str(norm["styleNote"]).strip_edges()
	config = norm

	var file := FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(norm, "  "))
		file.flush()
		file.close()
	return config.duplicate(true)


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
	var lower := url.strip_edges().to_lower()
	return lower.begins_with("http://") or lower.begins_with("https://")


static func build_endpoint(base_url: String) -> String:
	var trimmed := base_url.strip_edges()
	while trimmed.ends_with("/"):
		trimmed = trimmed.substr(0, trimmed.length() - 1)
	if trimmed.is_empty():
		return ""
	if trimmed.ends_with("/chat/completions"):
		return trimmed
	return "%s/chat/completions" % trimmed


static func _truncate_text(text: String, max_len: int) -> String:
	var cleaned := text.replace("\r", " ").replace("\n", " ").strip_edges()
	if cleaned.length() <= max_len:
		return cleaned
	return "%s…" % cleaned.substr(0, max_len)


static func _strip_outer_quotes(text: String) -> String:
	var s := text.strip_edges()
	var quotes := PackedStringArray(["\"", "'", "“", "”"])
	while s.length() > 0 and quotes.has(s.substr(0, 1)):
		s = s.substr(1).strip_edges()
	while s.length() > 0 and quotes.has(s.substr(s.length() - 1, 1)):
		s = s.substr(0, s.length() - 1).strip_edges()
	return s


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
	if json.parse(raw_body) != OK:
		return ""
	if typeof(json.data) != TYPE_DICTIONARY:
		return ""
	var data: Dictionary = json.data
	var choices: Variant = data.get("choices", [])
	if typeof(choices) != TYPE_ARRAY or (choices as Array).is_empty():
		return ""
	var first: Variant = (choices as Array)[0]
	if typeof(first) != TYPE_DICTIONARY:
		return ""
	var msg: Variant = (first as Dictionary).get("message", null)
	if typeof(msg) != TYPE_DICTIONARY:
		return ""
	var content: Variant = (msg as Dictionary).get("content", "")
	if typeof(content) != TYPE_STRING:
		return ""
	return str(content).strip_edges()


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
			if not h.is_empty() and not b.is_empty():
				return { "headline": h, "body": b }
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


func build_state_anchor(state: Dictionary, ledger: Dictionary) -> Dictionary:
	var districts_out: Array = []
	for dist in state.get("districts", []):
		var d: Dictionary = dist
		var b_list: Array = []
		for slot in d.get("buildings", []):
			var s: Dictionary = slot
			var b_type := str(s.get("type", ""))
			b_list.append({
				"name": str(BUILDING_LABELS.get(b_type, b_type)),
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
	}


func request_polish(state: Dictionary, entry: Dictionary, cfg_override: Dictionary = {}) -> int:
	var req_id := _next_request_id
	_next_request_id += 1
	var entry_id := str(entry.get("id", ""))
	var fallback := {
		"headline": str(entry.get("headline", "")),
		"body": str(entry.get("body", "")),
	}

	var cfg := normalize_config(cfg_override) if not cfg_override.is_empty() else config.duplicate(true)
	var base_url := str(cfg.get("baseUrl", "")).strip_edges()
	var model := str(cfg.get("model", "")).strip_edges()
	var api_key := str(cfg.get("apiKey", "")).strip_edges()
	var style_note := str(cfg.get("styleNote", "")).strip_edges()
	if style_note.is_empty():
		style_note = str(DEFAULT_CONFIG["styleNote"])

	if not bool(cfg.get("enabled", false)) or base_url.is_empty() or model.is_empty():
		call_deferred("emit_signal", "chronicle_polished", req_id, entry_id, {
			"headline": fallback["headline"],
			"body": fallback["body"],
			"source": "deterministic",
		})
		return req_id

	var endpoint := build_endpoint(base_url)
	if not is_valid_http_url(endpoint):
		call_deferred("emit_signal", "chronicle_polished", req_id, entry_id, {
			"headline": fallback["headline"],
			"body": fallback["body"],
			"source": "deterministic",
			"error": "API Base URL 必须以 http:// 或 https:// 开头",
		})
		return req_id

	var ledger: Dictionary = entry.get("ledger", state.get("previewLedger", {}))
	var stage_key := str(state.get("stage", "manor_lord"))
	var stage_title := str((WorldLore.STAGE_LORE.get(stage_key, {}) as Dictionary).get("title", stage_key))
	var season_key := str(ledger.get("season", state.get("season", "spring")))
	var season_label := str(WorldLore.SEASON_LABELS.get(season_key, season_key))
	var month_num := int(ledger.get("month", state.get("month", 3)))

	var system_prompt := "\n".join([
		"你是《黑铁领主》第四纪元黑铁时代的皇家史官。",
		"写作风格：%s。" % style_note,
		"必须严格遵守以下铁律：",
		"1. 只能使用用户提供的【事实锚点】中的数字、人名、地名、爵位与事件，绝不编造或篡改任何数字；",
		"2. 用 2~4 句凝练考究的中文散文，总字数控制在 180~260 字，忠实反映当月气候、多资源收支盈亏、人口粮情与治安、疆域建筑与军团、当前爵位阶段（或帝国状态）以及地图上其他势力的动态；",
		"3. 保持严肃厚重的史诗基调，严禁色情或低俗描写；",
		"4. 只输出以下两种格式之一：纯 JSON {\"headline\":\"标题\",\"body\":\"正文\"}，或清晰的两行结构“标题：...\\n正文：...”；不要输出任何额外解释。",
	])

	var anchor := build_state_anchor(state, ledger)
	var ev_arr: Array = ledger.get("eventSummaries", [])
	var world_arr: Array = ledger.get("worldChanges", [])
	var event_line := "；".join(ev_arr) if ev_arr.size() > 0 else "无"
	var world_line := "；".join(world_arr) if world_arr.size() > 0 else "无"

	var user_prompt := "\n\n".join([
		"【事实锚点】\n%s" % JSON.stringify(anchor, "  "),
		"【本月事件摘要】%s" % event_line,
		"【列国势力动态】%s" % world_line,
		"【离线草稿（仅供改写参考，数字不可改）】\n标题：%s\n正文：%s" % [fallback["headline"], fallback["body"]],
		"请基于以上事实锚点，以皇家史官口吻改写本月编年史（当前爵位阶段：%s，%s·%s季），输出 JSON 或“标题：...\\n正文：...”格式，180~260 字。" % [stage_title, _month_label(month_num), season_label],
	])

	var http := HTTPRequest.new()
	http.timeout = REQUEST_TIMEOUT_SEC
	add_child(http)

	var req_epoch := session_epoch
	_active_requests[req_id] = {
		"http": http,
		"epoch": req_epoch,
		"entry_id": entry_id,
		"fallback": fallback,
	}
	http.request_completed.connect(_on_polish_completed.bind(req_id))

	var headers := PackedStringArray(["Content-Type: application/json"])
	if not api_key.is_empty():
		headers.append("Authorization: Bearer %s" % api_key)

	var body_json := JSON.stringify({
		"model": model,
		"messages": [
			{ "role": "system", "content": system_prompt },
			{ "role": "user", "content": user_prompt },
		],
		"temperature": 0.7,
		"max_tokens": 560,
	})

	var err := http.request(endpoint, headers, HTTPClient.METHOD_POST, body_json)
	if err != OK:
		_cleanup_request(req_id)
		call_deferred("emit_signal", "chronicle_polished", req_id, entry_id, {
			"headline": fallback["headline"],
			"body": fallback["body"],
			"source": "deterministic",
			"error": "发起 AI HTTP 请求失败（错误码 %d），已回退离线史官" % err,
		})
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
		var err_reason := "AI 请求超时" if result_code == HTTPRequest.RESULT_TIMEOUT else "网络异常（代码 %d）" % result_code
		chronicle_polished.emit(req_id, entry_id, {
			"headline": fallback.get("headline", ""),
			"body": fallback.get("body", ""),
			"source": "deterministic",
			"error": "AI 编年史调用失败（%s），已回退离线史官文本" % err_reason,
		})
		return

	var body_text := body.get_string_from_utf8()
	if response_code < 200 or response_code >= 300:
		var suffix := "：%s" % _truncate_text(body_text, 100) if not body_text.strip_edges().is_empty() else ""
		chronicle_polished.emit(req_id, entry_id, {
			"headline": fallback.get("headline", ""),
			"body": fallback.get("body", ""),
			"source": "deterministic",
			"error": "AI 编年史调用失败（HTTP %d%s），已回退离线史官文本" % [response_code, suffix],
		})
		return

	var content := _extract_chat_text(body_text)
	if content.is_empty():
		chronicle_polished.emit(req_id, entry_id, {
			"headline": fallback.get("headline", ""),
			"body": fallback.get("body", ""),
			"source": "deterministic",
			"error": "AI 接口返回内容为空，已回退离线史官文本",
		})
		return

	var parsed: Variant = parse_ai_chronicle(content, fallback)
	if typeof(parsed) != TYPE_DICTIONARY:
		chronicle_polished.emit(req_id, entry_id, {
			"headline": fallback.get("headline", ""),
			"body": fallback.get("body", ""),
			"source": "deterministic",
			"error": "AI 返回内容格式无法解析，已回退离线史官文本",
		})
		return

	var p: Dictionary = parsed
	chronicle_polished.emit(req_id, entry_id, {
		"headline": str(p.get("headline", fallback.get("headline", ""))),
		"body": str(p.get("body", fallback.get("body", ""))),
		"source": "ai",
	})


func test_connection(cfg_input: Dictionary) -> void:
	var cfg := normalize_config(cfg_input)
	var base_url := str(cfg.get("baseUrl", "")).strip_edges()
	var model := str(cfg.get("model", "")).strip_edges()
	var api_key := str(cfg.get("apiKey", "")).strip_edges()

	if base_url.is_empty() or model.is_empty():
		call_deferred("emit_signal", "connection_tested", false, "请先填写 API Base URL 与模型名称")
		return
	var endpoint := build_endpoint(base_url)
	if not is_valid_http_url(endpoint):
		call_deferred("emit_signal", "connection_tested", false, "API Base URL 必须以 http:// 或 https:// 开头")
		return

	if is_instance_valid(_test_http):
		_test_http.cancel_request()
		_test_http.queue_free()

	_test_http = HTTPRequest.new()
	_test_http.timeout = TEST_TIMEOUT_SEC
	add_child(_test_http)
	_test_started_msec = Time.get_ticks_msec()
	_test_model = model
	_test_http.request_completed.connect(_on_test_completed)

	var headers := PackedStringArray(["Content-Type: application/json"])
	if not api_key.is_empty():
		headers.append("Authorization: Bearer %s" % api_key)

	var body_json := JSON.stringify({
		"model": model,
		"messages": [
			{ "role": "system", "content": "你是连通性测试助手，只回复指定短语，不输出任何其他内容。" },
			{ "role": "user", "content": "请只回复：连通正常" },
		],
		"temperature": 0.0,
		"max_tokens": 24,
	})

	var err := _test_http.request(endpoint, headers, HTTPClient.METHOD_POST, body_json)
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

	var body_text := body.get_string_from_utf8()
	if response_code < 200 or response_code >= 300:
		var suffix := "：%s" % _truncate_text(body_text, 100) if not body_text.strip_edges().is_empty() else ""
		connection_tested.emit(false, "连接失败（%d ms）：HTTP %d%s" % [latency, response_code, suffix])
		return

	var text := _extract_chat_text(body_text)
	if text.is_empty():
		connection_tested.emit(false, "连接失败（%d ms）：接口未返回有效文本" % latency)
		return

	connection_tested.emit(true, "连接成功（%d ms，模型 %s）：%s" % [latency, model, _truncate_text(text, 40)])
