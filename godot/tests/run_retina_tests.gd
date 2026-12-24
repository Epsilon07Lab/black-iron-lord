extends SceneTree

var failures := 0


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)


func _initialize() -> void:
	var defaults := UserSettings.default_settings()
	var qhd := Vector2i(2560, 1440)
	var uhd := Vector2i(3840, 2160)
	var manual := {"uiScale": 2.5, "autoUiScale": false}
	_check(UserSettings.ui_scales(false) == [0.9, 1.0, 1.1, 1.25, 1.5], "Desktop scale choices changed.")
	_check(UserSettings.effective_ui_scale(defaults, qhd) == 1.25, "Desktop automatic scale changed.")
	_check(UserSettings.effective_ui_scale(manual, uhd) == 1.5, "Desktop scale cap changed.")
	_check(UserSettings.effective_ui_scale(defaults, qhd, 1.0) == 1.25, "Standard Mac display must use desktop density.")
	_check(UserSettings.effective_ui_scale(defaults, qhd, 2.0) == 2.0, "Retina should use native point density at QHD.")
	_check(UserSettings.effective_ui_scale({"uiScale": 1.1}, qhd, 2.0) == 1.1, "Retina overrides an old manual setting.")
	_check(UserSettings.effective_ui_scale(manual, uhd, 2.0) == 2.5, "Large Mac window must allow 250%.")
	_check(is_equal_approx(UserSettings.effective_ui_scale(manual, qhd, 2.0), 2.4), "Manual scale must leave room for 960 × 600.")
	_check(UserSettings.effective_ui_scale(defaults, Vector2i(1040, 700), 2.0) <= 1.10, "Small Retina window clipped.")
	var saved := UserSettings.sanitize_settings(manual)
	_check(saved.uiScale == (2.5 if OS.get_name() == "macOS" else 1.5) and not saved.autoUiScale, "Incorrect platform preferences.")
	print("Retina and desktop scaling: %d failures" % failures)
	quit(1 if failures else 0)
