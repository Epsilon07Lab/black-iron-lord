class_name UserSettings
extends RefCounted

# ============================================================================
# 《黑铁领主》V0.5.0 显示、缩放、字号与音频设置持久化服务
# - 原子写入 user://user_settings.json（.tmp + rename_absolute）
# - 严格白名单校验与默认值回退，兼容残缺 JSON
# ============================================================================

const CONFIG_PATH := "user://user_settings.json"
const WINDOW_MODES: Array[String] = ["windowed", "borderless", "fullscreen"]
const RESOLUTIONS: Array[String] = ["1280x720", "1360x860", "1600x900", "1920x1080", "2560x1440", "3840x2160"]
const UI_SCALES: Array[float] = [0.9, 1.0, 1.1, 1.25, 1.5]
const MIN_UI_LAYOUT_PX := Vector2(960.0, 600.0)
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


const SIDEBAR_RIGHT_MODES: Array[String] = ["auto", "show", "hide"]


static func default_sidebars() -> Dictionary:
	return {
		"leftVisible": true,
		"rightMode": "auto",
		"leftAdvice": true,
		"leftSummary": true,
		"leftCompact": false,
		"rightDetails": true,
		"rightArmies": true,
		"rightIntel": true,
		"rightChronicle": true,
		"rightCompact": false,
	}


static func sanitize_sidebars(raw: Variant) -> Dictionary:
	var out := default_sidebars()
	if not raw is Dictionary:
		return out
	var src: Dictionary = raw
	var right_mode: Variant = src.get("rightMode")
	if right_mode is String and SIDEBAR_RIGHT_MODES.has(right_mode):
		out["rightMode"] = right_mode
	for key in out:
		if key == "rightMode":
			continue
		var value: Variant = src.get(key)
		if value is bool:
			out[key] = value
	return out


static func default_map_shortcuts() -> Dictionary:
	return {
		"mapZoomIn": KEY_PAGEUP,
		"mapZoomOut": KEY_PAGEDOWN,
		"mapResetView": KEY_HOME,
		"mapNextLegion": KEY_TAB,
	}


static func is_bindable_map_key(code: int) -> bool:
	if code <= 0 or code > KEY_UNKNOWN:
		return false
	# Escape remains the universal cancel key. Modifiers alone are not commands.
	if code in [KEY_UNKNOWN, KEY_ESCAPE, KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK, KEY_NUMLOCK, KEY_SCROLLLOCK, KEY_PRINT, KEY_MENU]:
		return false
	return not OS.get_keycode_string(code as Key).is_empty()


static func map_shortcut_label(code: int) -> String:
	match code:
		KEY_PAGEUP: return "PgUp"
		KEY_PAGEDOWN: return "PgDn"
		KEY_HOME: return "Home"
		KEY_TAB: return "Tab"
	return OS.get_keycode_string(code as Key)


static func sanitize_map_shortcuts(raw: Variant) -> Dictionary:
	var defaults := default_map_shortcuts()
	if not raw is Dictionary:
		return defaults
	var source: Dictionary = raw
	var chosen := {}
	var used := {}
	for action: String in defaults:
		var candidate: Variant = source.get(action)
		if not (candidate is int or candidate is float):
			continue
		if not is_finite(float(candidate)) or float(candidate) != floorf(float(candidate)) or not is_bindable_map_key(int(candidate)) or used.has(int(candidate)):
			continue
		chosen[action] = int(candidate)
		used[int(candidate)] = true
	for action: String in defaults:
		if chosen.has(action):
			continue
		var fallback := int(defaults[action])
		if used.has(fallback):
			for alternate: int in defaults.values():
				if not used.has(alternate):
					fallback = alternate
					break
		chosen[action] = fallback
		used[fallback] = true
	return chosen



static func default_settings() -> Dictionary:
	return {
		"windowMode": "windowed",
		"resolution": "1360x860",
		"uiScale": 1.0,
		"autoUiScale": true,
		"fontSize": "normal",
		"masterVolume": 0.85,
		"bgmVolume": 0.65,
		"ambientVolume": 0.55,
		"sfxVolume": 0.80,
		"muted": false,
		"sidebars": default_sidebars(),
		"mapShortcuts": default_map_shortcuts(),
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

	var preferred_scale: Variant = src.get("uiScale")
	var raw_scale := 1.0
	if (preferred_scale is float or preferred_scale is int) and is_finite(float(preferred_scale)):
		raw_scale = float(preferred_scale)
	var automatic: Variant = src.get("autoUiScale")
	# Older settings only stored a number, so show and honor it as a manual pick.
	out["autoUiScale"] = bool(automatic) if automatic is bool else not src.has("uiScale")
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
	out["sidebars"] = sanitize_sidebars(src.get("sidebars"))
	out["mapShortcuts"] = sanitize_map_shortcuts(src.get("mapShortcuts"))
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


static func preferred_auto_ui_scale(pixel_size: Vector2i) -> float:
	# Rendering stays native. These steps change layout density only, and apply
	# to the actual window rather than the screen behind it.
	var relative := minf(float(pixel_size.x) / 1920.0, float(pixel_size.y) / 1080.0)
	if relative >= 1.80:
		return 1.50
	if relative >= 1.21:
		return 1.25
	if relative >= 1.10:
		return 1.10
	return 1.00


static func effective_ui_scale(settings: Dictionary, pixel_size: Vector2i) -> float:
	var wanted := preferred_auto_ui_scale(pixel_size) if bool(settings.get("autoUiScale", false)) else float(settings.get("uiScale", 1.0))
	if pixel_size.x < 1 or pixel_size.y < 1:
		return clampf(wanted, 0.9, 1.5)
	var fit := minf(float(pixel_size.x) / MIN_UI_LAYOUT_PX.x, float(pixel_size.y) / MIN_UI_LAYOUT_PX.y)
	var limit := maxf(0.9, floorf(fit * 20.0 + 0.001) / 20.0)
	return clampf(minf(wanted, limit), 0.9, 1.5)


static func apply_display_scale(window: Window, settings: Dictionary) -> void:
	if window == null or DisplayServer.get_name() == "headless":
		return
	var next := effective_ui_scale(settings, window.size)
	if not is_equal_approx(window.content_scale_factor, next):
		window.content_scale_factor = next


static func apply_display_settings(window: Window, settings: Dictionary) -> void:
	if window == null or DisplayServer.get_name() == "headless":
		return
	var clean := sanitize_settings(settings)
	var wm := str(clean["windowMode"])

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
	apply_display_scale(window, clean)
