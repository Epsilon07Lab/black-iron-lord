extends SceneTree

# System menu, fixed top-bar entry, Esc priority, in-game load confirmation and leave guards.
# Set APPDATA to new "black-iron-system-menu-*" folder before running.
func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	if not "black-iron-system-menu-" in ProjectSettings.globalize_path("user://"):
		_fail("Use a fresh isolated APPDATA directory containing black-iron-system-menu-.")
		return
	var pack := load("res://scenes/main.tscn") as PackedScene
	if not _check(pack != null, "Could not load main scene."):
		return
	var game := pack.instantiate() as Control
	root.add_child(game)
	root.position = Vector2i(-30000, -30000)
	root.size = Vector2i(1360, 860)
	await _settle(0.32)
	var title: Control = game.get("_title_screen")
	title.call("_switch_page", true)
	(title.get("_seed_input") as LineEdit).text = "75"
	(title.get("_tutorial_check") as CheckBox).button_pressed = false
	title.call("_refresh_opening_preview")
	await _settle()
	title.call("_on_start_pressed")
	await _settle(0.36)
	var state: Dictionary = game.get("_game_state")
	if not _check(not state.is_empty(), "Could not enter campaign for system menu test."):
		return
	var modals: Control = game.get("_modals")
	var top: Control = game.get("_top_bar")
	var menu_btn := top.get("_btn_menu") as Button
	if not _check(menu_btn != null and menu_btn.text == "菜单 (Esc)", "Top bar menu entry must use the fixed 菜单 (Esc) caption."):
		return
	top.call("update_view", state, true)
	if not _check(menu_btn.text == "菜单 (Esc)" and top.find_child("AiChroniclerIndicator", true, false) != null, "AI enabled state must not rename the menu button and must show a separate indicator."):
		return
	top.call("update_view", state, false)
	if not _check(menu_btn.text == "菜单 (Esc)" and top.find_child("AiChroniclerIndicator", true, false) == null, "AI disabled state changed the fixed menu button."):
		return

	# Esc must cancel map planning before opening the system menu.
	var view: Control = game.get("_hex_map_view")
	view.set("_planning", true)
	_key(KEY_ESCAPE)
	await _settle()
	if not _check(not bool(modals.get("_system_menu_open")), "Esc opened the system menu while a map order was being planned."):
		return
	view.set("_planning", false)

	# Idle Esc opens the same menu as the top-bar button; Esc again resumes.
	_key(KEY_ESCAPE)
	await _settle()
	if not _check(bool(modals.get("_system_menu_open")) and modals.visible, "Idle Esc did not open the system menu."):
		return
	var resume := modals.find_child("SystemMenuResume", true, false) as Button
	var quit := modals.find_child("SystemMenuQuit", true, false) as Button
	if not _check(resume != null and quit != null and resume.has_focus(), "System menu must default focus 返回游戏."):
		return
	await _settle()
	if not _check(quit.get_global_rect().size.x < resume.get_global_rect().size.x, "Quit button should be narrower than the resume button."):
		return
	_snapshot("system_menu.png")
	_key(KEY_ESCAPE)
	await _settle()
	if not _check(not bool(modals.get("_system_menu_open")) and not modals.visible, "Second Esc did not resume the game."):
		return
	menu_btn.pressed.emit()
	await _settle()
	if not _check(bool(modals.get("_system_menu_open")), "Top bar menu button did not open the same system menu."):
		return

	# Music attribution shares the settings dialog. Esc still returns to the menu.
	(modals.find_child("SystemMenuSettings", true, false) as Button).pressed.emit()
	await _settle()
	if not _check(bool(modals.get("_settings_open")) and modals.find_child("DisplayResolution", true, false) != null and modals.find_child("ShortcutSettingsTab", true, false) != null, "System settings did not open display and shortcut tabs."):
		return
	if not _check(not _has_button_containing(modals, "本地存档管理"), "Save management must not remain mixed into the settings modal."):
		return
	_snapshot("system_settings.png")
	var music := _find_button(modals, "配乐署名")
	if not _check(music != null, "系统设置缺少配乐署名入口"):
		return
	music.pressed.emit()
	await _settle()
	var links := {}
	for link: LinkButton in modals.find_children("*", "LinkButton", true, false):
		links[link.text] = link.uri
	for track: Dictionary in DynamicScore.TRACKS.values():
		if not _check(links.get(track.title, "").ends_with(track.isrc), "缺少曲目来源 " + track.title):
			return
	if not _check("https://creativecommons.org/licenses/by/4.0/" in links.values(), "配乐署名缺少许可链接"):
		return
	_snapshot("music_credits.png")
	_key(KEY_ESCAPE)
	await _settle()
	if not _check(bool(modals.get("_system_menu_open")) and not bool(modals.get("_settings_open")), "Esc from system settings should return to the system menu."):
		return

	# Save page still saves, and load page highlights 读取 with a secondary confirmation.
	(modals.find_child("SystemMenuSave", true, false) as Button).pressed.emit()
	await _settle()
	if not _check(bool(modals.get("_save_slots_open")) and str(modals.get("_save_mode")) == "save", "保存游戏 did not open save slots in save mode."):
		return
	var save_btn := _find_button(modals, "保存至此")
	if not _check(save_btn != null, "Save slots in save mode lost 保存至此."):
		return
	save_btn.pressed.emit()
	await _settle(0.2)
	if not _check(game.get("_save_manager").list_save_slots().size() >= 2 and bool(modals.get("_save_slots_open")), "Saving a slot did not keep the save list open."):
		return
	(modals.find_child("SaveSlotsBack", true, false) as Button).pressed.emit()
	await _settle()
	if not _check(bool(modals.get("_system_menu_open")), "Back from save slots did not return to the system menu."):
		return
	(modals.find_child("SystemMenuLoad", true, false) as Button).pressed.emit()
	await _settle()
	if not _check(bool(modals.get("_save_slots_open")) and str(modals.get("_save_mode")) == "load", "载入游戏 did not open save slots in load mode."):
		return
	var load_btn := modals.find_child("LoadSlot_autosave", true, false) as Button
	if not _check(load_btn != null and load_btn.text == "读取", "Load mode must offer 读取 for an occupied slot."):
		return
	var load_style := load_btn.get_theme_stylebox("normal") as StyleBoxFlat
	if not _check(load_style != null and load_style.bg_color == IronTheme.BRONZE, "Load mode must highlight 读取 as the primary action."):
		return
	_snapshot("system_load_slots.png")
	load_btn.pressed.emit()
	await _settle()
	if not _check(str(modals.get("_pending_load_slot")) == "autosave" and modals.find_child("ConfirmLoadSlot", true, false) != null, "读取 must ask for secondary confirmation."):
		return
	_snapshot("system_load_confirm.png")
	_key(KEY_ESCAPE)
	await _settle()
	if not _check(str(modals.get("_pending_load_slot")).is_empty() and bool(modals.get("_save_slots_open")), "Esc must cancel only the load confirmation."):
		return
	(modals.find_child("LoadSlot_autosave", true, false) as Button).pressed.emit()
	await _settle()
	(modals.find_child("ConfirmLoadSlot", true, false) as Button).pressed.emit()
	await _settle(0.25)
	if not _check(not modals.visible and game.get("_game_state") != null, "Confirmed in-game load did not load and close the menu."):
		return

	# Return-to-title and quit use a lightweight confirmation with autosave/direct options.
	game.call("_open_system_menu")
	await _settle()
	(modals.find_child("SystemMenuReturnTitle", true, false) as Button).pressed.emit()
	await _settle()
	if not _check(str(modals.get("_exit_confirm_mode")) == "title" and _find_button(modals, "保存至自动档案并返回") != null and _find_button(modals, "直接返回") != null, "返回主菜单 did not offer autosave/direct confirmation."):
		return
	_snapshot("system_exit_confirm.png")
	(modals.find_child("ExitConfirmCancel", true, false) as Button).pressed.emit()
	await _settle()
	if not _check(bool(modals.get("_system_menu_open")) and str(modals.get("_exit_confirm_mode")).is_empty(), "Cancel did not return to the system menu."):
		return
	(modals.find_child("SystemMenuReturnTitle", true, false) as Button).pressed.emit()
	await _settle()
	(modals.find_child("ExitConfirmSave", true, false) as Button).pressed.emit()
	await _settle(0.25)
	if not _check(game.get("_game_state") == null and title.visible and game.get("_save_manager").load_game("autosave") != null, "Autosave-and-return did not save and return to title."):
		return

	# Start again and verify the quit confirmation wording/cancel without exiting the test runner.
	title.call("_switch_page", true)
	(title.get("_seed_input") as LineEdit).text = "76"
	(title.get("_tutorial_check") as CheckBox).button_pressed = false
	title.call("_refresh_opening_preview")
	await _settle()
	title.call("_on_start_pressed")
	await _settle(0.32)
	game.call("_open_system_menu")
	await _settle()
	(modals.find_child("SystemMenuQuit", true, false) as Button).pressed.emit()
	await _settle()
	if not _check(str(modals.get("_exit_confirm_mode")) == "quit" and _find_button(modals, "保存至自动档案并退出") != null and _find_button(modals, "直接退出") != null, "退出游戏 did not offer autosave/direct confirmation."):
		return
	(modals.find_child("ExitConfirmCancel", true, false) as Button).pressed.emit()
	await _settle()
	print("System menu, fixed top-bar entry, Esc priority, load confirmation and leave guards passed.")
	game.queue_free()
	await _settle(0.15)
	quit(0)


func _find_button(parent: Node, caption: String) -> Button:
	for node in parent.find_children("*", "Button", true, false):
		var button := node as Button
		if button.is_visible_in_tree() and button.text == caption and not button.disabled:
			return button
	return null


func _has_button_containing(parent: Node, caption: String) -> bool:
	for node in parent.find_children("*", "Button", true, false):
		if (node as Button).text.contains(caption):
			return true
	return false


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	root.push_input(e, true)
	e = InputEventKey.new()
	e.keycode = code
	root.push_input(e, true)


func _settle(seconds: float = 0.08) -> void:
	await create_timer(seconds).timeout
	await process_frame


func _snapshot(file_name: String) -> void:
	var directory := OS.get_environment("BLACK_IRON_SYSTEM_ART")
	if directory.is_empty():
		return
	RenderingServer.force_draw()
	var image := root.get_texture().get_image()
	if image != null and not image.is_empty():
		image.save_png(directory.path_join(file_name))


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	_fail(message)
	return false


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
