class_name UserSettings
extends RefCounted

# ============================================================================
# 《黑铁领主》V0.5.0 显示、缩放、字号与音频设置持久化服务
# - 原子写入 user://user_settings.json（.tmp + rename_absolute）
# - 严格白名单校验与默认值回退，兼容残缺 JSON
# ============================================================================

const CONFIG_PATH := "user://user_settings.json"
const WINDOW_MODES: Array[String] = ["windowed", "borderless", "fullscreen"]
const RESOLUTIONS: Array[String] = ["1280x720", "1360x860", "1600x900", "1920x1080"]
const UI_SCALES: Array[float] = [0.9, 1.0, 1.1, 1.25]
const FONT_SIZES: Array[String] = ["small", "normal", "large"]

const WINDOW_MODE_LABELS: Dictionary = {
	"windowed": "窗口模式",
	"borderless": "无边框全屏",
	"fullscreen": "独占全屏",
}

const FONT_SIZE_LABELS: Dictionary = {
	"small": "紧凑（小号）",
	"normal": "标准（默认）",
	"large": "舒适（大号）",
}


static func default_settings() -> Dictionary:
	return {
		"windowMode": "windowed",
		"resolution": "1360x860",
		"uiScale": 1.0,
		"fontSize": "normal",
		"masterVolume": 0.85,
		"bgmVolume": 0.65,
		"ambientVolume": 0.55,
		"sfxVolume": 0.80,
		"muted": false,
	}


static func sanitize_settings(raw: Variant) -> Dictionary:
	var out := default_settings()
	if not (raw is Dictionary):
		return out
	var src: Dictionary = raw

	var wm := str(src.get("windowMode", out["windowMode"]))
	if WINDOW_MODES.has(wm):
		out["windowMode"] = wm

	var res_str := str(src.get("resolution", out["resolution"]))
	if RESOLUTIONS.has(res_str):
		out["resolution"] = res_str

	var raw_scale := float(src.get("uiScale", out["uiScale"]))
	var best_scale := float(out["uiScale"])
	var best_diff := 999.0
	for s in UI_SCALES:
		var d := absf(raw_scale - s)
		if d < best_diff:
			best_diff = d
			best_scale = s
	out["uiScale"] = best_scale

	var fs := str(src.get("fontSize", out["fontSize"]))
	if FONT_SIZES.has(fs):
		out["fontSize"] = fs

	for k in ["masterVolume", "bgmVolume", "ambientVolume", "sfxVolume"]:
		var v := float(src.get(k, out[k]))
		if is_nan(v) or is_inf(v):
			v = float(out[k])
		out[k] = clampf(v, 0.0, 1.0)

	out["muted"] = bool(src.get("muted", out["muted"]))
	return out


func load_settings() -> Dictionary:
	if not FileAccess.file_exists(CONFIG_PATH):
		return default_settings()
	var f := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if f == null:
		return default_settings()
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return sanitize_settings(parsed)


func save_settings(raw: Dictionary) -> Dictionary:
	var clean := sanitize_settings(raw)
	var abs_target := ProjectSettings.globalize_path(CONFIG_PATH)
	var abs_tmp := abs_target + ".tmp"
	var f := FileAccess.open(abs_tmp, FileAccess.WRITE)
	if f == null:
		return {
			"ok": false,
			"settings": clean,
			"error": "无法打开设置文件进行写入",
		}
	f.store_string(JSON.stringify(clean, "\t"))
	f.flush()
	f.close()
	var err := DirAccess.rename_absolute(abs_tmp, abs_target)
	if err != OK:
		DirAccess.remove_absolute(abs_tmp)
		return {
			"ok": false,
			"settings": clean,
			"error": "重命名设置文件失败（错误码 %d）" % err,
		}
	return {
		"ok": true,
		"settings": clean,
		"error": "",
	}


static func parse_resolution(res_str: String) -> Vector2i:
	var parts := res_str.split("x")
	if parts.size() != 2:
		return Vector2i(1360, 860)
	var w := clampi(int(parts[0]), 960, 3840)
	var h := clampi(int(parts[1]), 640, 2160)
	return Vector2i(w, h)


static func apply_display_settings(window: Window, settings: Dictionary) -> void:
	if window == null or DisplayServer.get_name() == "headless":
		return
	var clean := sanitize_settings(settings)
	var wm := str(clean["windowMode"])
	var scale := clampf(float(clean["uiScale"]), 0.85, 1.35)
	window.content_scale_factor = scale

	match wm:
		"fullscreen":
			window.borderless = false
			window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		"borderless":
			window.borderless = false
			window.mode = Window.MODE_FULLSCREEN
		_:
			window.borderless = false
			window.mode = Window.MODE_WINDOWED
			var target := parse_resolution(str(clean["resolution"]))
			var screen_idx := DisplayServer.window_get_current_screen(window.get_window_id())
			var usable := DisplayServer.screen_get_usable_rect(screen_idx)
			if usable.size.x > 0 and usable.size.y > 0:
				window.min_size = Vector2i(mini(980, usable.size.x), mini(620, usable.size.y))
				target.x = mini(target.x, usable.size.x)
				target.y = mini(target.y, usable.size.y)
				window.size = target
				var pos := usable.position + (usable.size - target) / 2
				window.position = Vector2i(maxi(usable.position.x, pos.x), maxi(usable.position.y, pos.y))
			else:
				window.min_size = Vector2i(980, 620)
				window.size = target
