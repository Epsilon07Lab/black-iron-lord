extends SceneTree

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _check("black-iron-qhd-test-" in ProjectSettings.globalize_path("user://"), "Run with fresh, isolated QHD test APPDATA."): return
	var service := UserSettings.new()
	var qhd := Vector2i(2560, 1440)
	var defaults := UserSettings.default_settings()
	var legacy := UserSettings.sanitize_settings({"uiScale": 1.10, "resolution": "1920x1080"})
	var prefs := UserSettings.sanitize_settings({"resolution": "2560x1440", "autoUiScale": true, "uiScale": 1.5})
	if not _check(prefs.resolution == "2560x1440" and prefs.autoUiScale and is_equal_approx(prefs.uiScale, 1.5), "QHD choice or automatic preference was discarded."): return
	if not _check(not legacy.autoUiScale and is_equal_approx(UserSettings.effective_ui_scale(legacy, qhd), 1.10), "Legacy manual sizing changed."): return
	if not _check(is_equal_approx(UserSettings.effective_ui_scale(defaults, qhd), 1.25), "QHD automatic sizing is not 125%."): return
	if not _check(is_equal_approx(UserSettings.effective_ui_scale(defaults, Vector2i(1920, 1080)), 1.0), "1080p automatic sizing is not 100%."): return
	if not _check(UserSettings.effective_ui_scale({"autoUiScale": false, "uiScale": 1.5}, Vector2i(1040, 700)) <= 1.10, "Small-window accessibility cap failed."): return
	if not _check(bool(service.save_settings(prefs).ok) and service.load_settings() == prefs, "Resolution and density preferences failed disk round-trip."): return
	var scene := load("res://scenes/main.tscn") as PackedScene
	if not _check(scene != null, "Could not load main scene."): return
	var game := scene.instantiate() as Control
	if not _check(game != null and game.get_script() != null, "Could not load main game script."): return
	root.add_child(game)
	root.position = Vector2i(-30000, -30000)
	# Test the native client buffer without changing the monitor or OS desktop mode.
	root.size = qhd
	await _settle(0.32)
	if not _check(root.size == qhd and _density_is(1.25), "Actual 2K viewport does not use native 125%% density: %s at %.2f, output scale %.2f" % [root.size, IronTheme.ui_scale, root.content_scale_factor]): return
	RenderingServer.force_draw()
	var initial_pixels := root.get_texture().get_image()
	if not _check(initial_pixels != null, "No pixels from the game renderer."): return
	print("QHD diagnostic: window %s, viewport texture metadata %s, rendered pixels %s, content rect %s, stretch mode %d" % [root.size, root.get_texture().get_size(), initial_pixels.get_size(), root.get_visible_rect(), root.content_scale_mode])
	if not _check(root.content_scale_mode == Window.CONTENT_SCALE_MODE_DISABLED and initial_pixels.get_size() == qhd, "Game buffer is not native QHD: %s" % [initial_pixels.get_size()]): return
	var title: Control = game.get("_title_screen")
	title.call("_switch_page", true)
	(title.get("_seed_input") as LineEdit).text = "75"
	(title.get("_tutorial_check") as CheckBox).button_pressed = false
	title.call("_refresh_opening_preview")
	await _settle(0.40)
	var hall := title.get("_hall") as Control
	var opening_scale := float(title.call("get_opening_ui_scale"))
	var opening_font: int = (title.get("_heading") as Label).get_theme_font_size("font_size")
	if not _check(hall.scale.is_equal_approx(Vector2.ONE) and opening_scale > 1.0 and opening_font > 22, "The hall should grow via native font sizes, not a second drawing transform."): return
	var edit := title.get("_seed_input") as LineEdit
	var pixel_at := edit.get_global_rect().get_center() * root.content_scale_factor
	var opener_mouse := InputEventMouseMotion.new()
	opener_mouse.position = pixel_at
	opener_mouse.global_position = pixel_at
	root.push_input(opener_mouse, false)
	await _settle()
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = pixel_at
		mouse.global_position = pixel_at
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		root.push_input(mouse, false)
	await _settle()
	if not _check(edit.has_focus(), "A seed input at physical pixel density no longer receives clicks."): return
	edit.release_focus()
	if not _capture("黑铁领主_2K择族启封.png"): return
	title.call("_on_start_pressed")
	await _settle(0.48)
	var state: Variant = game.get("_game_state")
	var view: Control = game.get("_hex_map_view")
	if not _check(state is Dictionary and view.is_visible_in_tree(), "Did not enter the real 2K campaign."): return
	var canvas: Control = view.get("_canvas")
	var focus_rect: Rect2 = canvas.call("focus_rect")
	var right: Control = game.get("_right_stack")
	var start: Dictionary = HexMapEngine.find_hex(state.hexes, str(state.districts[0].hexId))
	var local := Vector2(32.0 * sqrt(3.0) * (float(start.q) + float(start.r) * 0.5), float(start.r) * 48.0)
	var cursor: Vector2 = canvas.get_global_rect().position + (canvas.call("world_to_screen", local) as Vector2)
	if not _check(right.is_visible_in_tree() and right.get_global_rect().end.x <= game.size.x and focus_rect.has_point(cursor), "The 2K sidebars, start or safe map bounds clipped."): return
	# Input still works in the scaled coordinate space, without changing the map zoom.
	var event := InputEventMouseMotion.new()
	event.position = cursor * root.content_scale_factor
	event.global_position = event.position
	root.push_input(event, false)
	await _settle()
	if not _check(str(canvas.get("hovered_hex_id")) == str(start.id), "Cursor no longer selects the right map hex at 125%."): return
	if not _capture("黑铁领主_2K战役界面.png"): return

	game.call("_open_settings", "display")
	await _settle(0.25)
	var modal := game.get("_modals") as Control
	var resolution := modal.find_child("DisplayResolution", true, false) as OptionButton
	var scale := modal.find_child("DisplayUIScale", true, false) as OptionButton
	if not _check(resolution != null and scale != null and "2560" in resolution.get_item_text(resolution.selected) and "1440" in resolution.get_item_text(resolution.selected) and "自动" in scale.get_item_text(scale.selected), "QHD or automatic sizing is missing from the real display panel."): return
	if not _capture("黑铁领主_2K显示设置.png"): return
	modal.call("hide_settings")
	# 反复刷新、切页和改窗口大小后，同一控件的字号、最小尺寸和边距都不能叠加放大。
	if not _check(_wrong_fonts(game).is_empty(), "Text is not at its native 125%% size: %s" % [_wrong_fonts(game)]): return
	var first := _measure(game)
	for page in ["territory", "exchange", "military", "map"]:
		game.call("_set_active_tab", page)
		await _settle()
	for again in 3:
		game.call("_refresh_desk", false)
		await _settle()
	if not _check(_wrong_fonts(game).is_empty() and _measure(game) == first, "Rebuilt controls were magnified again: %s -> %s, %s" % [first, _measure(game), _wrong_fonts(game)]): return
	root.size = Vector2i(1920, 1080)
	await _settle(0.25)
	if not _check(_density_is(1.0) and _wrong_fonts(game).is_empty(), "Density did not follow a viewport resize to 1080p."): return
	root.size = qhd
	await _settle(0.20)
	if not _check(_density_is(1.25) and _wrong_fonts(game).is_empty() and _measure(game) == first, "Density did not return when resized back to 2K: %s -> %s" % [first, _measure(game)]): return
	# 等音频线程释放战役音乐与季节环境音后再退出。
	game.queue_free()
	await _settle(0.35)
	print("Native 2560×1440 buffer, automatic/live QHD sizing, old manual prefs, rendered game and display options all passed.")
	quit(0)


# 窗口始终 1:1 输出，倍率只体现在控件的字号与尺寸上。
func _density_is(expected: float) -> bool:
	return is_equal_approx(root.content_scale_factor, 1.0) and is_equal_approx(IronTheme.ui_scale, expected)


func _wrong_fonts(game: Control) -> Array[String]:
	var wrong: Array[String] = []
	for node in game.find_children("*", "Control", true, false):
		var item := node as Control
		if not item.is_visible_in_tree() or not item.has_meta("_iron_base_font_size"): continue
		var expected := IronTheme.native_font_size(int(item.get_meta("_iron_base_font_size")))
		if item.get_theme_font_size("font_size") != expected:
			wrong.append("%s %d≠%d" % [item.get_path(), item.get_theme_font_size("font_size"), expected])
	return wrong


func _measure(game: Control) -> Array:
	var sizes: Array = []
	for key in ["_top_bar", "_nav_rail", "_right_stack"]:
		var panel := game.get(key) as Control
		sizes.append([panel.size, panel.get_combined_minimum_size()])
	return sizes


func _capture(filename: String) -> bool:
	var dir := OS.get_environment("BLACK_IRON_QHD_ART")
	if dir.is_empty():
		return true
	RenderingServer.force_draw()
	var shot := root.get_texture().get_image()
	return _check(shot != null and shot.get_size() == Vector2i(2560, 1440) and shot.save_png(dir.path_join(filename)) == OK, "Could not save 2K screenshot: " + filename)


func _settle(wait: float = 0.08) -> void:
	await create_timer(wait).timeout
	await process_frame


func _check(pass_check: bool, message: String) -> bool:
	if not pass_check:
		push_error(message)
		quit(1)
	return pass_check
