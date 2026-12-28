class_name SaveManager
extends RefCounted

# ============================================================================
# 《黑铁领主》V0.3.0 原生本地存档管理器
# 存档目录：user://saves/，槽位白名单 autosave / slot_1..9（共 10 个槽位，每页 5 个）
# 原子写入：先落盘 .tmp 再 rename_absolute，兼容裸 GameState(version == 2)
# ============================================================================

const SAVE_DIR := "user://saves"
const SLOT_IDS: Array[String] = [
	"autosave",
	"slot_1", "slot_2", "slot_3", "slot_4",
	"slot_5", "slot_6", "slot_7", "slot_8", "slot_9",
]
const SLOTS_PER_PAGE: int = 5

var _save_dir: String = SAVE_DIR
var _last_error: String = ""


func _init(dir_path: String = SAVE_DIR) -> void:
	_save_dir = dir_path


func get_last_error() -> String:
	return _last_error


func is_valid_slot(slot_id: String) -> bool:
	return SLOT_IDS.has(slot_id)


static func page_count() -> int:
	return maxi(1, ceili(float(SLOT_IDS.size()) / float(SLOTS_PER_PAGE)))


static func slots_for_page(page_index: int) -> Array[String]:
	var clamped := clampi(page_index, 0, page_count() - 1)
	var start := clamped * SLOTS_PER_PAGE
	var end_idx := mini(start + SLOTS_PER_PAGE, SLOT_IDS.size())
	var result: Array[String] = []
	for i in range(start, end_idx):
		result.append(SLOT_IDS[i])
	return result


func _slot_path(slot_id: String) -> String:
	return "%s/%s.json" % [_save_dir, slot_id]


func _ensure_dir() -> bool:
	var abs_dir := ProjectSettings.globalize_path(_save_dir)
	var err := DirAccess.make_dir_recursive_absolute(abs_dir)
	return err == OK


func _read_save(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	return TurnEngine.deserialize_save(file.get_as_text()) if file else {}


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
	var raw := JSON.stringify(payload, "", false, true)
	var target_path := _slot_path(slot_id)
	var tmp_path := "%s.tmp" % target_path

	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return { "ok": false, "error": "无法打开临时存档文件写入" }
	var written := file.store_string(raw)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if not written or write_error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
		return { "ok": false, "error": "临时存档写入失败" }

	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_target := ProjectSettings.globalize_path(target_path)
	var rename_err := DirAccess.rename_absolute(abs_tmp, abs_target)
	if rename_err != OK:
		DirAccess.remove_absolute(abs_tmp)
		return { "ok": false, "error": "原子替换存档文件失败（错误码 %d）" % rename_err }

	return { "ok": true, "slotId": slot_id, "savedAt": saved_at }


func load_snapshot(slot_id: String) -> Dictionary:
	return _read_save(_slot_path(slot_id)) if is_valid_slot(slot_id) else {}


func load_game(slot_id: String) -> Variant:
	return load_snapshot(slot_id).get("state")


func is_outdated(slot_id: String) -> bool:
	if not is_valid_slot(slot_id): return false
	return TurnEngine.is_outdated_save(FileAccess.get_file_as_string(_slot_path(slot_id)))


# 旧版存档只取出名称与日期供辨认，文件保持原样
func _outdated_summary(slot_id: String) -> Dictionary:
	var path := _slot_path(slot_id)
	var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var st: Dictionary = parsed.get("state", parsed)
	var out := {"slotId": slot_id, "outdated": true, "updatedAt": int(FileAccess.get_modified_time(path)) * 1000}
	for key in ["manorName", "lordName", "race", "stage"]: out[key] = str(st.get(key, ""))
	for key in ["turn", "year", "month"]: out[key] = int(st[key]) if st.get(key) is float else 1
	return out


func list_save_slots() -> Array:
	var results: Array = []
	for slot_id in SLOT_IDS:
		var path := _slot_path(slot_id)
		var save := _read_save(path)
		if save.is_empty():
			if is_outdated(slot_id): results.append(_outdated_summary(slot_id))
			continue
		var st: Dictionary = save.state
		var saved_at: int = save.savedAt
		if saved_at <= 0:
			saved_at = int(FileAccess.get_modified_time(path)) * 1000

		results.append({
			"slotId": slot_id,
			"manorName": st.manorName,
			"lordName": st.lordName,
			"race": st.race,
			"stage": st.stage,
			"turn": st.turn,
			"year": st.year,
			"month": st.month,
			"observer": st.has("observer"),
			"updatedAt": saved_at,
		})

	# 读不了的旧版存档排在最后，"最近存档"始终取可读的
	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.has("outdated") != b.has("outdated"): return b.has("outdated")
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
