class_name SaveManager
extends RefCounted

# ============================================================================
# 《黑铁领主》V0.3.0 原生本地存档管理器
# 存档目录：user://saves/，槽位白名单 autosave / slot_1..4
# 原子写入：先落盘 .tmp 再 rename_absolute，兼容裸 GameState(version == 2)
# ============================================================================

const SAVE_DIR := "user://saves"
const SLOT_IDS: Array[String] = ["autosave", "slot_1", "slot_2", "slot_3", "slot_4"]
const VALID_RACES: Array[String] = ["human", "elf", "giant", "undead"]
const VALID_STAGES: Array[String] = ["manor_lord", "regional_lord", "duke", "king", "emperor"]

var _save_dir: String = SAVE_DIR
var _last_error: String = ""


func _init(dir_path: String = SAVE_DIR) -> void:
	_save_dir = dir_path


func get_last_error() -> String:
	return _last_error


func is_valid_slot(slot_id: String) -> bool:
	return SLOT_IDS.has(slot_id)


func _slot_path(slot_id: String) -> String:
	return "%s/%s.json" % [_save_dir, slot_id]


func _ensure_dir() -> bool:
	var abs_dir := ProjectSettings.globalize_path(_save_dir)
	var err := DirAccess.make_dir_recursive_absolute(abs_dir)
	return err == OK


func _extract_valid_state(raw: String) -> Variant:
	var json := JSON.new()
	if json.parse(raw) != OK:
		return null
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return null

	var parsed_dict: Dictionary = parsed
	var candidate: Variant = parsed_dict
	var saved_at: int = 0
	if parsed_dict.has("state") and typeof(parsed_dict["state"]) == TYPE_DICTIONARY:
		candidate = parsed_dict["state"]
		if parsed_dict.has("savedAt"):
			saved_at = int(parsed_dict["savedAt"])

	var validated: Variant = TurnEngine.deserialize_game_state(JSON.stringify(candidate))
	if typeof(validated) != TYPE_DICTIONARY:
		return null

	var st: Dictionary = validated
	if int(st.get("version", 0)) != 2:
		return null
	if not VALID_RACES.has(str(st.get("race", ""))):
		return null
	if not VALID_STAGES.has(str(st.get("stage", ""))):
		return null
	if str(st.get("manorName", "")).is_empty() or str(st.get("lordName", "")).is_empty():
		return null
	if typeof(st.get("resources", null)) != TYPE_DICTIONARY:
		return null
	if typeof(st.get("population", null)) != TYPE_DICTIONARY:
		return null
	if typeof(st.get("hexes", null)) != TYPE_ARRAY:
		return null
	if typeof(st.get("districts", null)) != TYPE_ARRAY:
		return null

	return { "state": st, "savedAt": saved_at }


func save_game(slot_id: String, state: Dictionary) -> Dictionary:
	if not is_valid_slot(slot_id):
		return { "ok": false, "error": "非法存档槽位：%s" % slot_id }
	if not _ensure_dir():
		return { "ok": false, "error": "无法创建存档目录：%s" % _save_dir }

	var saved_at := int(Time.get_unix_time_from_system() * 1000.0)
	var payload := {
		"savedAt": saved_at,
		"state": state,
	}
	var raw := JSON.stringify(payload, "  ")
	var target_path := _slot_path(slot_id)
	var tmp_path := "%s.tmp" % target_path

	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return { "ok": false, "error": "无法打开临时存档文件写入" }
	file.store_string(raw)
	file.flush()
	file.close()

	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_target := ProjectSettings.globalize_path(target_path)
	var rename_err := DirAccess.rename_absolute(abs_tmp, abs_target)
	if rename_err != OK:
		if FileAccess.file_exists(target_path):
			DirAccess.remove_absolute(abs_target)
		rename_err = DirAccess.rename_absolute(abs_tmp, abs_target)
	if rename_err != OK:
		DirAccess.remove_absolute(abs_tmp)
		return { "ok": false, "error": "原子替换存档文件失败（错误码 %d）" % rename_err }

	return { "ok": true, "slotId": slot_id, "savedAt": saved_at }


func load_game(slot_id: String) -> Variant:
	if not is_valid_slot(slot_id):
		return null
	var path := _slot_path(slot_id)
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var raw := file.get_as_text()
	file.close()
	var extracted: Variant = _extract_valid_state(raw)
	if typeof(extracted) != TYPE_DICTIONARY:
		return null
	return (extracted as Dictionary)["state"]


func list_save_slots() -> Array:
	var results: Array = []
	for slot_id in SLOT_IDS:
		var path := _slot_path(slot_id)
		if not FileAccess.file_exists(path):
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		var raw := file.get_as_text()
		file.close()

		var extracted: Variant = _extract_valid_state(raw)
		if typeof(extracted) != TYPE_DICTIONARY:
			continue
		var ext: Dictionary = extracted
		var st: Dictionary = ext["state"]
		var saved_at: int = int(ext["savedAt"])
		if saved_at <= 0:
			saved_at = int(FileAccess.get_modified_time(path)) * 1000

		results.append({
			"slotId": slot_id,
			"manorName": str(st.get("manorName", "")),
			"lordName": str(st.get("lordName", "")),
			"race": str(st.get("race", "human")),
			"stage": str(st.get("stage", "manor_lord")),
			"turn": int(st.get("turn", 1)),
			"year": int(st.get("year", 1952)),
			"month": int(st.get("month", 3)),
			"updatedAt": saved_at,
		})

	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("updatedAt", 0)) > int(b.get("updatedAt", 0))
	)
	return results


func delete_save(slot_id: String) -> bool:
	_last_error = ""
	if not is_valid_slot(slot_id):
		_last_error = "非法存档槽位：%s" % slot_id
		return false
	var file_name := "%s.json" % slot_id
	var tmp_name := "%s.json.tmp" % slot_id
	var path := _slot_path(slot_id)
	var tmp_path := "%s.tmp" % path
	var abs_path := ProjectSettings.globalize_path(path)
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)

	var dir := DirAccess.open(_save_dir)
	if dir != null and dir.file_exists(tmp_name):
		dir.remove(tmp_name)
	elif FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(abs_tmp)

	var exists_now := (dir != null and dir.file_exists(file_name)) or FileAccess.file_exists(path)
	if not exists_now:
		_last_error = "槽位为空（文件不存在）"
		return false

	var err: Error = ERR_CANT_OPEN
	if dir != null:
		err = dir.remove(file_name)
	if err != OK or FileAccess.file_exists(path):
		err = DirAccess.remove_absolute(abs_path)
	if FileAccess.file_exists(path):
		_last_error = "系统拒绝删除文件（错误码 %d）" % err
		return false
	return true
