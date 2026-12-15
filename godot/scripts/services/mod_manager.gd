class_name ModManager
extends RefCounted

# ============================================================================
# 《黑铁领主》V0.3.1 轻量本地 Mod 管理器（零外部依赖）
# - 扫描 user://mods/（可写主目录）与可执行文件/项目同级 mods/（只读兼容）
# - mod.json 的 id 强制正则校验 ^[a-zA-Z0-9_-]{1,48}$，杜绝路径穿越
# - 启停与顺序持久化到 user://mods_config.json（.tmp 原子重命名写入）
# - 任何坏 JSON 只标记 valid=false 或记录 warnings，绝不崩溃
# ============================================================================

const USER_MODS_DIR := "user://mods"
const CONFIG_PATH := "user://mods_config.json"
const MOD_MANIFEST := "mod.json"
const SAMPLE_MOD_DIR_NAME := "sample_iron_chronicle"
const ID_PATTERN := "^[a-zA-Z0-9_-]{1,48}$"
const ALLOWED_HOOKS: Array[String] = ["lore", "events", "balance", "ui_theme"]
const OVERRIDE_FILES: Dictionary = {
	"lore": "lore_override.json",
	"events": "events_override.json",
	"balance": "balance_override.json",
}

var _id_regex: RegEx


func _init() -> void:
	_id_regex = RegEx.new()
	_id_regex.compile(ID_PATTERN)


func is_valid_mod_id(mod_id: String) -> bool:
	if mod_id.is_empty():
		return false
	if mod_id.length() > 48:
		return false
	if mod_id.contains("\n") or mod_id.contains("\r"):
		return false
	return _id_regex.search(mod_id) != null


# ----------------------------------------------------------------------------
# 路径与文件工具
# ----------------------------------------------------------------------------

func _to_abs(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


func _normalize_path(path: String) -> String:
	return path.replace("\\", "/").simplify_path()


func _read_text(path: String) -> Dictionary:
	var abs_path := _to_abs(path)
	if not FileAccess.file_exists(abs_path):
		return { "ok": false, "error": "文件不存在", "text": "" }
	var file := FileAccess.open(abs_path, FileAccess.READ)
	if file == null:
		return { "ok": false, "error": "无法打开文件（错误码 %d）" % FileAccess.get_open_error(), "text": "" }
	var text := file.get_as_text()
	file.close()
	return { "ok": true, "error": "", "text": text }


func _write_text_atomic(path: String, content: String) -> Dictionary:
	var abs_path := _to_abs(path)
	var parent := abs_path.get_base_dir()
	if not parent.is_empty():
		var mk_err := DirAccess.make_dir_recursive_absolute(parent)
		if mk_err != OK and not DirAccess.dir_exists_absolute(parent):
			return { "ok": false, "error": "无法创建目录：%s（错误码 %d）" % [parent, mk_err] }
	var tmp_path := "%s.tmp" % abs_path
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return { "ok": false, "error": "无法打开临时文件写入（错误码 %d）" % FileAccess.get_open_error() }
	file.store_string(content)
	file.flush()
	file.close()

	var rename_err := DirAccess.rename_absolute(tmp_path, abs_path)
	if rename_err != OK:
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)
			rename_err = DirAccess.rename_absolute(tmp_path, abs_path)
	if rename_err != OK:
		DirAccess.remove_absolute(tmp_path)
		return { "ok": false, "error": "原子替换文件失败（错误码 %d）" % rename_err }
	return { "ok": true, "error": "" }


# ----------------------------------------------------------------------------
# 公开接口（CONTRACT.md §4.3）
# ----------------------------------------------------------------------------

func get_user_mods_dir() -> String:
	var abs_dir := _normalize_path(_to_abs(USER_MODS_DIR))
	if not DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.make_dir_recursive_absolute(abs_dir)
	return abs_dir


func scan_mods() -> Array:
	var config := _read_config()
	var enabled_ids: Array = config["enabled"]
	var order_ids: Array = config["order"]
	var entries: Array = []
	var seen_ids: Dictionary = {}

	for root_v in _collect_scan_roots():
		var root: Dictionary = root_v
		var root_path := str(root["path"])
		var source := str(root["source"])
		var dir := DirAccess.open(root_path)
		if dir == null:
			continue
		var folder_names: Array = []
		dir.list_dir_begin()
		var folder := dir.get_next()
		while not folder.is_empty():
			if dir.current_is_dir() and not folder.begins_with("."):
				folder_names.append(folder)
			folder = dir.get_next()
		dir.list_dir_end()
		folder_names.sort()

		for folder_v in folder_names:
			var folder_name := str(folder_v)
			var entry := _read_mod_entry(root_path.path_join(folder_name), folder_name, source, enabled_ids)
			var entry_id := str(entry["id"])
			if bool(entry["valid"]):
				if seen_ids.has(entry_id):
					entry["valid"] = false
					entry["error"] = "Mod ID 重复：%s" % entry_id
				else:
					seen_ids[entry_id] = true
			entries.append(entry)

	_sort_entries(entries, order_ids)
	return entries


func set_mod_enabled(mod_id: String, enabled: bool) -> Dictionary:
	if not is_valid_mod_id(mod_id):
		return { "ok": false, "error": "非法 Mod ID：%s" % mod_id, "mods": scan_mods() }

	var mods := scan_mods()
	var target: Variant = null
	for mod_v in mods:
		var entry: Dictionary = mod_v
		if str(entry.get("id", "")) == mod_id:
			target = entry
			break
	if typeof(target) != TYPE_DICTIONARY:
		return { "ok": false, "error": "未找到 Mod：%s" % mod_id, "mods": mods }
	var target_entry: Dictionary = target
	if not bool(target_entry.get("valid", false)):
		return {
			"ok": false,
			"error": "Mod 无效，无法启停：%s（%s）" % [mod_id, str(target_entry.get("error", ""))],
			"mods": mods,
		}

	var config := _read_config()
	var enabled_ids: Array = config["enabled"]
	var order_ids: Array = config["order"]

	var new_order: Array = []
	for mod_v in mods:
		var entry: Dictionary = mod_v
		var entry_id := str(entry.get("id", ""))
		if is_valid_mod_id(entry_id) and not new_order.has(entry_id):
			new_order.append(entry_id)
	for order_v in order_ids:
		var order_id := str(order_v)
		if is_valid_mod_id(order_id) and not new_order.has(order_id):
			new_order.append(order_id)
	if not new_order.has(mod_id):
		new_order.append(mod_id)

	var new_enabled: Array = []
	for enabled_v in enabled_ids:
		var enabled_id := str(enabled_v)
		if enabled_id != mod_id and is_valid_mod_id(enabled_id):
			new_enabled.append(enabled_id)
	if enabled:
		new_enabled.append(mod_id)

	var write_res := _write_config(new_enabled, new_order)
	if not bool(write_res["ok"]):
		return { "ok": false, "error": str(write_res["error"]), "mods": mods }
	return { "ok": true, "error": "", "mods": scan_mods() }


func get_enabled_mods() -> Array:
	var result: Array = []
	for mod_v in scan_mods():
		var entry: Dictionary = mod_v
		if bool(entry.get("valid", false)) and bool(entry.get("enabled", false)):
			result.append(entry)
	return result


func create_sample_mod() -> Dictionary:
	var root_dir := get_user_mods_dir()
	var mod_dir := _normalize_path(root_dir.path_join(SAMPLE_MOD_DIR_NAME))
	var mk_err := DirAccess.make_dir_recursive_absolute(mod_dir)
	if mk_err != OK and not DirAccess.dir_exists_absolute(mod_dir):
		return {
			"ok": false,
			"path": mod_dir,
			"error": "无法创建示例 Mod 目录（错误码 %d）" % mk_err,
			"mods": scan_mods(),
		}

	var manifest := {
		"id": SAMPLE_MOD_DIR_NAME,
		"name": "铁血编年史·示例扩展",
		"version": "0.1.0",
		"author": "黑铁领主 Mod 工坊",
		"description": "V0.3.1 示例 Mod：演示 mod.json 清单与 balance_override.json 覆盖文件，可随时停用或删除。",
		"minGameVersion": "0.3.1",
		"hooks": ["balance"],
	}
	var balance_override := {
		"resourceMarketPrices": {
			"food": 3,
			"wood": 4,
			"stone": 5,
			"metal": 7,
			"gems": 12,
			"magicMaterials": 15,
			"herbs": 6,
			"tools": 9,
			"weapons": 11,
			"relics": 25,
		},
		"startingResources": {
			"gold": 1250,
		},
		"seasonEffects": {
			"winter": {
				"foodMult": 0.85,
			},
		},
		"note": "示例覆盖数据：顶层键会与其他已启用 Mod 深度合并，后加载者覆盖先加载者。",
	}
	var readme_text := _build_sample_readme()

	var writes: Array = [
		{ "name": "mod.json", "content": JSON.stringify(manifest, "  ") + "\n" },
		{ "name": "README.txt", "content": readme_text },
		{ "name": "balance_override.json", "content": JSON.stringify(balance_override, "  ") + "\n" },
	]
	for write_v in writes:
		var write_item: Dictionary = write_v
		var file_name := str(write_item["name"])
		var res := _write_text_atomic(mod_dir.path_join(file_name), str(write_item["content"]))
		if not bool(res["ok"]):
			return {
				"ok": false,
				"path": mod_dir,
				"error": "写入 %s 失败：%s" % [file_name, str(res["error"])],
				"mods": scan_mods(),
			}

	return { "ok": true, "path": mod_dir, "error": "", "mods": scan_mods() }


func collect_active_overrides() -> Dictionary:
	var result := {
		"lore": {},
		"events": [],
		"balance": {},
		"activeModIds": [],
		"warnings": [],
	}
	for mod_v in get_enabled_mods():
		var entry: Dictionary = mod_v
		var mod_id := str(entry.get("id", ""))
		var mod_path := str(entry.get("path", ""))
		result["activeModIds"].append(mod_id)
		_load_override(mod_path, mod_id, "lore", result)
		_load_override(mod_path, mod_id, "events", result)
		_load_override(mod_path, mod_id, "balance", result)
	return result


# ----------------------------------------------------------------------------
# 内部实现
# ----------------------------------------------------------------------------

func _collect_scan_roots() -> Array:
	var roots: Array = []
	var seen_paths: Dictionary = {}
	var user_root := get_user_mods_dir()
	roots.append({ "path": user_root, "source": "user" })
	seen_paths[user_root.to_lower()] = true

	var candidates: Array = []
	var project_mods := _normalize_path(ProjectSettings.globalize_path("res://mods"))
	if not project_mods.is_empty():
		candidates.append(project_mods)
	var exe_path := OS.get_executable_path()
	if not exe_path.is_empty():
		candidates.append(_normalize_path(exe_path.get_base_dir().path_join("mods")))

	for candidate_v in candidates:
		var candidate := str(candidate_v)
		var key := candidate.to_lower()
		if seen_paths.has(key):
			continue
		if not DirAccess.dir_exists_absolute(candidate):
			continue
		seen_paths[key] = true
		roots.append({ "path": candidate, "source": "local" })
	return roots


func _read_config() -> Dictionary:
	var result := { "enabled": [], "order": [] }
	var read_res := _read_text(CONFIG_PATH)
	if not bool(read_res["ok"]):
		return result
	var json := JSON.new()
	if json.parse(str(read_res["text"])) != OK:
		return result
	if typeof(json.data) != TYPE_DICTIONARY:
		return result
	var data: Dictionary = json.data
	result["enabled"] = _sanitize_id_list(data.get("enabled", []))
	result["order"] = _sanitize_id_list(data.get("order", []))
	return result


func _sanitize_id_list(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	var arr: Array = raw
	for item in arr:
		if typeof(item) != TYPE_STRING:
			continue
		var mod_id := str(item).strip_edges()
		if not is_valid_mod_id(mod_id):
			continue
		if out.has(mod_id):
			continue
		out.append(mod_id)
	return out


func _write_config(enabled: Array, order: Array) -> Dictionary:
	var payload := {
		"enabled": enabled,
		"order": order,
	}
	return _write_text_atomic(CONFIG_PATH, JSON.stringify(payload, "  ") + "\n")


func _read_mod_entry(dir_path: String, folder_name: String, source: String, enabled_ids: Array) -> Dictionary:
	var entry := {
		"id": folder_name,
		"name": folder_name,
		"version": "0.0.0",
		"author": "",
		"description": "",
		"minGameVersion": "",
		"hooks": [],
		"path": dir_path,
		"source": source,
		"enabled": enabled_ids.has(folder_name),
		"valid": false,
		"error": "",
	}
	var read_res := _read_text(dir_path.path_join(MOD_MANIFEST))
	if not bool(read_res["ok"]):
		entry["error"] = "缺少 mod.json 或无法读取"
		return entry

	var json := JSON.new()
	if json.parse(str(read_res["text"])) != OK:
		entry["error"] = "mod.json JSON 解析失败（第 %d 行：%s）" % [json.get_error_line(), json.get_error_message()]
		return entry
	if typeof(json.data) != TYPE_DICTIONARY:
		entry["error"] = "mod.json 顶层必须是 JSON 对象"
		return entry

	var data: Dictionary = json.data
	var raw_id: Variant = data.get("id", null)
	var declared_id := ""
	if typeof(raw_id) == TYPE_STRING:
		declared_id = str(raw_id).strip_edges()
	if not is_valid_mod_id(declared_id):
		entry["error"] = "mod.json 的 id 非法（必须匹配 %s）" % ID_PATTERN
		return entry

	entry["id"] = declared_id
	entry["name"] = _read_string_field(data, "name", declared_id)
	entry["version"] = _read_string_field(data, "version", "0.0.0")
	entry["author"] = _read_string_field(data, "author", "")
	entry["description"] = _read_string_field(data, "description", "")
	entry["minGameVersion"] = _read_string_field(data, "minGameVersion", "")
	entry["enabled"] = enabled_ids.has(declared_id)

	var hooks_res := _parse_hooks(data.get("hooks", []))
	if not bool(hooks_res["ok"]):
		entry["error"] = str(hooks_res["error"])
		return entry
	entry["hooks"] = hooks_res["hooks"]
	entry["valid"] = true
	entry["error"] = ""
	return entry


func _read_string_field(data: Dictionary, key: String, fallback: String) -> String:
	var value: Variant = data.get(key, null)
	if typeof(value) == TYPE_STRING:
		var text := str(value).strip_edges()
		if not text.is_empty():
			return text
	return fallback


func _parse_hooks(raw: Variant) -> Dictionary:
	var hooks: Array = []
	if typeof(raw) == TYPE_NIL:
		return { "ok": true, "hooks": hooks, "error": "" }
	if typeof(raw) != TYPE_ARRAY:
		return { "ok": false, "hooks": hooks, "error": "mod.json 的 hooks 必须是字符串数组" }
	var arr: Array = raw
	for item in arr:
		if typeof(item) != TYPE_STRING:
			return { "ok": false, "hooks": hooks, "error": "mod.json 的 hooks 含非字符串项" }
		var hook := str(item).strip_edges()
		if not ALLOWED_HOOKS.has(hook):
			return { "ok": false, "hooks": hooks, "error": "mod.json 含不支持的 hook 标签：%s" % hook }
		if not hooks.has(hook):
			hooks.append(hook)
	return { "ok": true, "hooks": hooks, "error": "" }


func _sort_entries(entries: Array, order_ids: Array) -> void:
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var id_a := str(a.get("id", ""))
		var id_b := str(b.get("id", ""))
		var index_a := order_ids.find(id_a)
		var index_b := order_ids.find(id_b)
		if index_a == -1:
			index_a = 1000000
		if index_b == -1:
			index_b = 1000000
		if index_a != index_b:
			return index_a < index_b
		return id_a < id_b
	)


func _load_override(mod_path: String, mod_id: String, kind: String, result: Dictionary) -> void:
	var file_name := str(OVERRIDE_FILES.get(kind, ""))
	if file_name.is_empty():
		return
	var path := mod_path.path_join(file_name)
	if not FileAccess.file_exists(path):
		return
	var read_res := _read_text(path)
	if not bool(read_res["ok"]):
		result["warnings"].append("%s / %s：%s" % [mod_id, file_name, str(read_res["error"])])
		return

	var json := JSON.new()
	if json.parse(str(read_res["text"])) != OK:
		result["warnings"].append("%s / %s：JSON 解析失败（第 %d 行：%s）" % [
			mod_id, file_name, json.get_error_line(), json.get_error_message(),
		])
		return

	if kind == "events":
		if typeof(json.data) != TYPE_ARRAY:
			result["warnings"].append("%s / %s：顶层必须是 JSON 数组" % [mod_id, file_name])
			return
		var incoming_events: Array = json.data
		var target_events: Array = result["events"]
		target_events.append_array(incoming_events)
		return

	if typeof(json.data) != TYPE_DICTIONARY:
		result["warnings"].append("%s / %s：顶层必须是 JSON 对象" % [mod_id, file_name])
		return
	var incoming: Dictionary = json.data
	var target: Dictionary = result[kind]
	_deep_merge(target, incoming)


func _deep_merge(target: Dictionary, incoming: Dictionary) -> void:
	for key in incoming.keys():
		var value: Variant = incoming[key]
		if typeof(value) == TYPE_DICTIONARY and target.has(key) and typeof(target[key]) == TYPE_DICTIONARY:
			var target_sub: Dictionary = target[key]
			var incoming_sub: Dictionary = value
			_deep_merge(target_sub, incoming_sub)
		else:
			target[key] = value


func _build_sample_readme() -> String:
	return """《黑铁领主》示例 Mod：铁血编年史·示例扩展
==========================================

你好，领主大人！这是由 ModManager.create_sample_mod() 一键生成的示例 Mod，
用于向你展示一个合法 Mod 目录应包含哪些文件。

本目录：user://mods/sample_iron_chronicle/

一、文件说明
1. mod.json
   Mod 清单文件，必须存在，必须包含合法的 id（仅允许字母、数字、下划线、连字符，
   长度 1~48），以及 name、version、author、description、minGameVersion、hooks。
   本示例的 id 为 sample_iron_chronicle，hooks 为 ["balance"]。

2. balance_override.json
   可选的数值/规则覆盖文件，顶层必须是 JSON 对象。
   本示例给出 resourceMarketPrices、startingResources、seasonEffects 等可读示例数据。
   游戏层通过 ModManager.collect_active_overrides() 读取所有已启用 Mod 的覆盖内容。

3. README.txt
   即本文件，用于说明 Mod 的玩法、安装与卸载方式，纯文本即可。

二、可选覆盖文件
除了 balance_override.json，你还可以在同一目录放置：
- lore_override.json：顶层必须是 JSON 对象，用于覆盖世界观/文本设定（需在 hooks 中声明 "lore"）。
- events_override.json：顶层必须是 JSON 数组，用于追加自定义事件条目（需在 hooks 中声明 "events"）。
- 如果后续版本需要界面配色，可声明 "ui_theme" 钩子。

三、如何启用
1. 启动《黑铁领主》，在主菜单点击「模组」。
2. 在 Mod 列表中找到「铁血编年史·示例扩展」，点击启用。
3. 启用状态保存在 user://mods_config.json 中，重启游戏后仍然有效。
4. 再次点击即可停用；也可以直接删除本目录来卸载。

四、注意事项
- 修改 JSON 后请确认使用 UTF-8 编码且语法正确；损坏的 JSON 只会被标记为无效或记录警告，不会导致游戏崩溃。
- 停用或删除 Mod 后，它提供的覆盖内容将不再被收集。
- 本示例可随意复制为新 Mod 的起点，但请务必把 mod.json 中的 id 改成你自己的唯一 id，
  并同步重命名文件夹以避免混淆（id 与文件夹名一致更便于管理）。
"""
