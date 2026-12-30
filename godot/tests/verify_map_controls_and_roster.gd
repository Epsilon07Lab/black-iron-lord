extends SceneTree

# End-to-end input, floating campaign controls and automatic replenishment in the real game scene.
# Set APPDATA to new "black-iron-map-controls-*" folder before running.
func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	if not "black-iron-map-controls-" in ProjectSettings.globalize_path("user://"):
		_fail("Use a fresh isolated APPDATA directory containing black-iron-map-controls-.")
		return
	var pack := load("res://scenes/main.tscn") as PackedScene
	if pack == null:
		_fail("Could not load main scene.")
		return
	var game := pack.instantiate()
	if game.get_script() == null:
		game.free()
		_fail("The main scene loaded without its game code.")
		return
	root.add_child(game)
	root.position = Vector2i(-30000, -30000)
	# 保持两组窗口的逻辑尺寸，分别检查默认和紧凑详情窗。
	var scale := maxi(1, roundi(UserSettings.macos_screen_scale())) if game.get("_settings_data").autoUiScale else 1
	root.size = Vector2i(1360, 860) * scale
	await _settle(0.32)
	var title: Control = game.get("_title_screen")
	title.call("_switch_page", true)
	(title.get("_seed_input") as LineEdit).text = "75"
	title.call("_refresh_opening_preview")
	await _settle()
	if not (title.get("_tutorial_check") as CheckBox).button_pressed:
		_fail("A player with no saves must be offered the tutorial by default.")
		return
	(title.get("_tutorial_check") as CheckBox).button_pressed = false
	title.call("_on_start_pressed")
	await _settle(0.4)
	if game.get("_game_state") == null:
		_fail("Opening page did not launch the game.")
		return
	var view: Control = game.get("_hex_map_view")
	if not await _verify_hud(game, view): return
	if not await _verify_advice(game, view):
		return
	var canvas: Control = view.get("_canvas")
	var hud: CampaignHud = game.get("_hud")
	var roster: Control = view.get("_legion_roster_panel")
	var buttons: Control = view.get("_map_toolbar")
	var actions: Button = view.get("_world_moves_button")
	var prefs: Dictionary = game.get("_sidebar_prefs")
	if not hud.forces.is_visible_in_tree() or not hud.details.is_visible_in_tree() or roster.get_parent() != hud.armies:
		_fail("The quick force bar and selected tile must coexist, with a separate roster.")
		return
	var names: Array[String] = []
	for node in buttons.find_children("*", "Button", true, false):
		names.append((node as Button).text)
	var mode := buttons.find_child("CampaignView", true, false) as MenuButton
	if "/".join(names) != "政治/视角 ▾" or not mode or not mode.is_visible_in_tree():
		_fail("Expected the layer selector and campaign view menu: " + str(names))
		return
	var popup := mode.get_popup()
	if popup.item_count != 7 or not popup.get_item_text(1).begins_with("沙盘") or not popup.get_item_text(2).begins_with("纯 2D"):
		_fail("The campaign view menu must offer the 3D table and 2D mode.")
		return
	if popup.get_item_text(5) != "海图动效" or popup.get_item_text(6) != "海图见闻":
		_fail("Missing sea chart controls in the view menu.")
		return
	# 以逻辑像素约束工具栏，Retina 自动倍率也要保留同样的操作间距。
	if buttons.size.x - mode.size.x > IronTheme.px(120) or mode.size.x > IronTheme.px(80) or actions.get_global_rect().position.x < buttons.get_global_rect().end.x + IronTheme.px(100):
		_fail("Keep both selectors compact and leave space before world activity: " + str(buttons.get_global_rect()) + " / " + str(actions.get_global_rect()))
		return
	await _click(hud.forces.find_child("OpenRoster", true, false).get_global_rect().get_center())
	await _settle(0.24)
	var toggle := roster.find_child("AutoReplenish", true, false) as CheckButton
	if toggle == null or not toggle.is_visible_in_tree() or toggle.button_pressed:
		_fail("Each legion needs a visible auto-replenish switch, off by default.")
		return
	var limit := roster.find_child("LegionReplenishLimit", true, false) as SpinBox
	var apply_limit := roster.find_child("ApplyLegionReplenishLimit", true, false) as Button
	var original: Dictionary = _legion(game.get("_game_state"))
	if limit == null or apply_limit == null or int(limit.value) != TurnEngine.AUTO_REPLENISH_DEFAULT_LIMIT or int(limit.max_value) != 100 or not _composition_matches(roster, original, str(game.get("_game_state").race)):
		_fail("The roster must show actual per-unit counts and the legacy default limit.")
		return
	var limit_edit := limit.get_line_edit()
	await _click(limit_edit.get_global_rect().get_center())
	await _settle()
	limit_edit.select_all()
	var digit := InputEventKey.new()
	digit.keycode = KEY_3
	digit.unicode = 51
	digit.pressed = true
	root.push_input(digit, true)
	await _settle()
	var entered := limit_edit.text
	var input_focused := limit_edit.has_focus()
	await _click(apply_limit.get_global_rect().get_center())
	await _settle()
	var configured: Dictionary = _legion(game.get("_game_state"))
	toggle = roster.find_child("AutoReplenish", true, false) as CheckButton
	if int(configured.get("autoReplenishLimit", -1)) != 3 or toggle.button_pressed:
		_fail("Applying an entered limit of 3 must work before auto-replenishing is turned on: " + "[saved %s, entered %s, focused %s, limit rect %s, apply rect %s]" % [configured.get("autoReplenishLimit", -1), entered, input_focused, limit.get_global_rect(), apply_limit.get_global_rect()])
		return
	await _click(toggle.get_global_rect().get_center())
	await _settle()
	var state: Dictionary = game.get("_game_state")
	var initial: Dictionary = _legion(state)
	toggle = roster.find_child("AutoReplenish", true, false) as CheckButton
	if not bool(initial.get("autoReplenish", false)) or not toggle.button_pressed or initial.get("autoReplenishTarget") != initial.units:
		_fail("Pressing the switch did not save the enabled setting and target composition.")
		return
	var old_id := str(initial.id)
	var old_name := str(initial.name)
	var old_units_before_rename: Dictionary = initial.units.duplicate(true)
	var rename_button := roster.find_child("RenameLegion", true, false) as Button
	var name_input := roster.find_child("LegionNameEdit", true, false) as LineEdit
	if rename_button == null or name_input == null or name_input.is_visible_in_tree():
		_fail("Rename should start as a compact button and an unopened editor.")
		return
	await _click(rename_button.get_global_rect().get_center())
	await _settle()
	if not name_input.is_visible_in_tree() or name_input.text != old_name or not name_input.has_focus():
		_fail("Clicking rename should open and focus the current name.")
		return
	name_input.text = "未保存名称"
	_key(KEY_ESCAPE)
	await _settle()
	if name_input.is_visible_in_tree() or _legion(game.get("_game_state")).name != old_name:
		_fail("Escape should close the editor without changing the legion.")
		return
	await _click(rename_button.get_global_rect().get_center())
	await _settle()
	name_input.text = " 松原守卫 "
	_key(KEY_ENTER)
	await _settle()
	state = game.get("_game_state")
	initial = _legion(state)
	if str(initial.name) != "松原守卫" or str(initial.id) != old_id or initial.units != old_units_before_rename or int(initial.get("autoReplenishLimit", -1)) != 3 or not bool(initial.get("autoReplenish", false)):
		_fail("Rename did not keep the legion identity, troop mix and custom limits intact: " + str(initial.name))
		return
	if not _composition_matches(roster, initial, str(state.race)):
		_fail("The troop composition disappeared after renaming.")
		return
	var loc: Button
	for node in roster.find_children("*", "Button", true, false):
		if (node as Button).tooltip_text.ends_with("点击定位"):
			loc = node
			break
	if loc == null:
		_fail("Legion locate control missing.")
		return
	await _click(loc.get_global_rect().get_center())
	await _settle()
	if not hud.armies.is_visible_in_tree() or view.get("_active_legion_id") != initial.id:
		_fail("Locating a legion either failed or closed the roster.")
		return

	var group := roster.find_children("*", "CheckBox", true, false).front() as CheckBox
	if group == null or not group.button_pressed:
		_fail("Locating a legion should also select its group checkbox.")
		return
	await _click(group.get_global_rect().get_center())
	await _settle()
	if not view.get("_selected_legion_ids").is_empty() or not view.get("_active_legion_id").is_empty():
		_fail("Unchecking the last legion should clear the active group.")
		return
	await _click(loc.get_global_rect().get_center())
	await _settle()
	if not group.button_pressed or view.get("_selected_legion_ids") != [initial.id]:
		_fail("Re-selecting a legion must keep its checkbox and active group in sync.")
		return

	var base := float(canvas.get("zoom_level"))
	_key(KEY_PAGEDOWN)
	await _settle(0.22)
	var down := float(canvas.get("zoom_level"))
	_key(KEY_PAGEUP)
	await _settle(0.22)
	var up := float(canvas.get("zoom_level"))
	if down >= base or up <= down:
		_fail("PgDn/PgUp did not zoom in opposite directions.")
		return
	var test_cursor := Vector2(590, 515) * scale
	_mouse_button(test_cursor, MOUSE_BUTTON_WHEEL_DOWN, true)
	_mouse_button(test_cursor, MOUSE_BUTTON_WHEEL_DOWN, false)
	await _settle(0.22)
	if float(canvas.get("zoom_level")) >= up:
		_fail("Map scroll wheel no longer changes the zoom.")
		return
	_mouse_button(test_cursor, MOUSE_BUTTON_MIDDLE, true)
	_mouse(test_cursor + Vector2(55, 33), MOUSE_BUTTON_MASK_MIDDLE)
	_mouse_button(test_cursor + Vector2(55, 33), MOUSE_BUTTON_MIDDLE, false)
	var pan_before: Vector2 = canvas.get("pan_offset")
	_key(KEY_HOME)
	var pan_after: Vector2 = canvas.get("pan_offset")
	if pan_before.length() < 10.0 or pan_after.length() > 1.0 or not is_equal_approx(float(canvas.get("zoom_level")), base):
		_fail("Home did not restore the default pan/zoom: %s -> %s, zoom %.3f vs %.3f" % [pan_before, pan_after, float(canvas.get("zoom_level")), base])
		return
	var edit := LineEdit.new()
	game.add_child(edit)
	edit.text = "输入时 Home 应移动光标"
	edit.grab_focus()
	edit.caret_column = edit.text.length()
	_key(KEY_LEFT)
	_key(KEY_A)
	await _settle(0.14)
	if not (canvas.get("pan_offset") as Vector2).is_zero_approx():
		_fail("Keyboard pan must not fire when editing text.")
		return
	_key(KEY_HOME)
	if edit.caret_column != 0:
		_fail("The map Home shortcut swallowed text editing.")
		return
	edit.queue_free()
	var modals: Control = game.get("_modals")
	modals.show()
	_key(KEY_PAGEDOWN)
	if not is_equal_approx(float(canvas.get("zoom_level")), base):
		_fail("Map shortcuts must not fire behind a modal.")
		return
	modals.hide()
	var home: Dictionary = HexMapEngine.find_hex(state.hexes, str(initial.hexId))
	var r := float(home.r)
	var world := Vector2(32.0 * sqrt(3.0) * (float(home.q) + r * 0.5), r * 48.0)
	_mouse(canvas.get_global_rect().position + (canvas.call("world_to_screen", world) as Vector2))
	await _settle(0.55)
	var ring: Control = view.get("_tile_hover_ring")
	var detail: Label = view.get("_tile_hover_detail")
	if float(ring.get("progress")) <= 0.08 or detail.is_visible_in_tree():
		_fail("Hover progress did not run before details.")
		return
	await _settle(1.08)
	if float(ring.get("progress")) < 0.995 or not detail.is_visible_in_tree() or not detail.text.contains("补给影响"):
		_fail("Hover did not expand around 1.5 seconds with supply details.")
		return
	_mouse(Vector2(55, 230))
	await _settle()
	if not _snapshot("黑铁领主_兵种构成与补员上限.png"):
		return

	# With five casualties but a player-selected cap of three, two should remain missing.
	const TEST_UNIT := "light_infantry"
	var old_units := int(initial.units[TEST_UNIT])
	initial.units[TEST_UNIT] = old_units - 5
	game.call("_dispatch_player_action", {"type": "END_MONTH"})
	await _settle()
	var after: Dictionary = game.get("_game_state")
	var filled: Dictionary = _legion(after)
	if int(after.turn) <= int(state.turn) or int(filled.units[TEST_UNIT]) != old_units - 2 or int(filled.get("autoReplenishLimit", -1)) != 3:
		_fail("The live monthly turn did not replenish exactly 3 of the 5 missing troops.")
		return
	if not _composition_matches(roster, filled, str(after.race)):
		_fail("The visible composition did not update after replenishment.")
		return
	# Compact sidebar with large text still fits without horizontal overflow.
	root.size = Vector2i(1040, 700) * scale
	prefs = game.get("_sidebar_prefs")
	prefs["rightCompact"] = true
	game.call("_save_sidebar_prefs")
	await _settle(0.4)
	var stack: Control = hud.drawer
	apply_limit = roster.find_child("ApplyLegionReplenishLimit", true, false) as Button
	if not hud.armies.is_visible_in_tree() or not roster.is_visible_in_tree() or roster.get_global_rect().end.x > float(root.size.x) or stack.size.x > IronTheme.px(239) or not roster.get_global_rect().has_point(apply_limit.get_global_rect().get_center()):
		_fail("Compact sidebar lost or clipped the roster: " + str(stack.get_global_rect()))
		return
	game.call("_fill_layout_menu")
	var menu: PopupMenu = game.get("_top_bar").layout_menu.get_popup()
	var toggle_armies := -1
	for i in menu.item_count:
		if menu.get_item_text(i) == "部队栏与编队": toggle_armies = menu.get_item_id(i)
	game.call("_on_layout_option", toggle_armies)
	await _settle()
	if hud.forces.visible or hud.drawer.visible:
		_fail("Hiding the force bar must also close its roster.")
		return
	game.call("_on_layout_option", toggle_armies)
	if not hud.forces.is_visible_in_tree():
		_fail("Layout settings could not restore the force bar.")
		return
	game.call("_open_settings", "shortcuts")
	await _settle()
	var zoom_bind := modals.find_child("Shortcut_mapZoomIn", true, false) as Button
	var reset_bind := modals.find_child("Shortcut_mapResetView", true, false) as Button
	if zoom_bind == null or reset_bind == null or not zoom_bind.is_visible_in_tree():
		_fail("The Settings shortcuts tab did not expose its bindings.")
		return
	zoom_bind.pressed.emit()
	await _settle()
	_key(KEY_Q)
	await _settle()
	if zoom_bind.text != "Q":
		_fail("Binding capture did not accept a key: button %s, rect %s, modal %s, capture %s, mouse %s, window %s" % [zoom_bind.text, zoom_bind.get_global_rect(), modals.get_global_rect(), modals.get("_map_key_capture"), root.gui_get_hovered_control(), root.size])
		return
	reset_bind.pressed.emit()
	_key(KEY_Q)
	if zoom_bind.text != "Home" or reset_bind.text != "Q":
		_fail("Assigning a duplicate did not swap the two mappings.")
		return
	reset_bind.pressed.emit()
	_key(KEY_ESCAPE)
	if reset_bind.text != "Q" or not modals.is_visible_in_tree():
		_fail("Escape should cancel only key capture and preserve the draft.")
		return
	var restore := modals.find_child("ResetMapShortcuts", true, false) as Button
	if restore == null:
		_fail("Restore key defaults button is missing.")
		return
	restore.pressed.emit()
	if zoom_bind.text != "PgUp" or reset_bind.text != "Home":
		_fail("Restoring defaults did not reset the shortcut draft.")
		return
	zoom_bind.pressed.emit()
	_key(KEY_Q)
	if not _snapshot("黑铁领主_自定义按键.png"):
		return
	var quick := modals.find_child("Shortcut_mapForce1", true, false) as Button
	quick.pressed.emit()
	_key(KEY_X)
	if quick.text != "Alt+X":
		_fail("Custom quick slot did not retain its Alt modifier.")
		return
	var apply := modals.find_child("SaveMapShortcuts", true, false) as Button
	if apply == null:
		_fail("Save key settings button is missing.")
		return
	apply.pressed.emit()
	await _settle()
	modals.call("hide_settings")
	await _settle(0.35)
	var stored := UserSettings.new().load_settings()
	if int(stored.mapShortcuts.mapZoomIn) != KEY_Q or int(stored.mapShortcuts.mapForce1) != (KEY_MASK_ALT | KEY_X):
		_fail("The changed key did not reach persistent settings.")
		return
	_key(KEY_PAGEDOWN)
	await _settle(0.22)
	var changed_base := float(canvas.get("zoom_level"))
	_key(KEY_PAGEUP)
	await _settle(0.22)
	if not is_equal_approx(float(canvas.get("zoom_level")), changed_base):
		_fail("The old mapped key still zooms after saving.")
		return
	_key(KEY_Q)
	await _settle(0.22)
	if float(canvas.get("zoom_level")) <= changed_base:
		_fail("The freshly remapped key is not wired to the map.")
		return
	view.call("clear_unit_selection")
	_key(KEY_X, true)
	if view.get("_active_legion_id") != old_id:
		_fail("Saved Alt+X shortcut did not select the first legion.")
		return
	if not await _verify_journal(game, view): return
	if not await _verify_force_groups(game, view): return
	print("Map controls, 1.5-second hover, roster fit, rename, custom monthly auto-replenish and persistent custom keys passed.")
	if not await _verify_save_pages(game, modals, title):
		return
	game.queue_free()
	await create_timer(0.15).timeout
	quit(0)


func _verify_hud(game: Node, view: HexMapView) -> bool:
	var hud: CampaignHud = game.get("_hud")
	var canvas := view._canvas
	var top: TopBar = game.get("_top_bar")
	var state: Dictionary = game.get("_game_state")
	var legion := _legion(state)
	if hud.drawer.visible or not hud.advice.is_visible_in_tree() or not top._secondary_row.is_visible_in_tree():
		_fail("Opening map must show the advice, supplies and no permanent inspector.")
		return false
	var military := top.find_child("Inspect_army", true, false)
	var icons := military.find_children("*", "TextureRect", true, false) if military else []
	if icons.size() != 1 or icons[0].texture == null or icons[0].texture != IronTheme.get_icon_texture("army"):
		_fail("Army metric must show its own icon.")
		return false
	var position := hud.advice.global_position
	var handle := hud.find_child("AdviceHandle", true, false) as Control
	var down := handle.get_global_rect().get_center()
	_mouse(down)
	await process_frame
	_mouse_button(down, MOUSE_BUTTON_LEFT, true)
	await process_frame
	_mouse(down + Vector2(20, 60), MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	_mouse_button(down + Vector2(20, 60), MOUSE_BUTTON_LEFT, false)
	await _settle()
	if hud.advice.global_position.distance_to(position) < 20 or not canvas.pan_offset.is_zero_approx():
		_fail("Dragging advice should only move that card: %s to %s, camera %s" % [position, hud.advice.global_position, canvas.pan_offset])
		return false
	await _click(hud.find_child("FoldAdvice", true, false).get_global_rect().get_center())
	await _settle()
	if hud._advice_scroll.visible:
		_fail("The floating advice list did not collapse.")
		return false
	await _click(hud.find_child("FoldAdvice", true, false).get_global_rect().get_center())
	await _click(game.get("_nav_toggle").get_global_rect().get_center())
	await _settle()
	if (game.get("_nav_buttons_by_id").map as Button).text != "六边形地图":
		_fail("Navigation did not expand to text.")
		return false
	await _click(game.get("_nav_toggle").get_global_rect().get_center())
	await _settle()
	if not _snapshot("01-战役地图.png"): return false
	_key(KEY_W)
	await _settle(0.15)
	if canvas.pan_offset.y < 1.0:
		_fail("Quick W tap did not move the camera up.")
		return false
	var held := InputEventKey.new()
	held.keycode = KEY_RIGHT
	held.pressed = true
	root.push_input(held, true)
	await _settle(0.12)
	var first_x := canvas.pan_offset.x
	await _settle(0.16)
	if first_x >= 0 or canvas.pan_offset.x >= first_x - 10:
		_fail("A held arrow must keep moving without repeated OS events.")
		return false
	held.pressed = false
	root.push_input(held, true)
	await _settle(0.40)
	var stopped := canvas.pan_offset
	await _settle()
	if not stopped.is_equal_approx(canvas.pan_offset):
		_fail("Camera drifted after release.")
		return false
	_key(KEY_HOME)
	await _click(hud.forces.find_child("Force1", true, false).get_global_rect().get_center())
	await _settle(0.22)
	if view._active_legion_id != legion.id or not hud.details.is_visible_in_tree() or hud.drawer.get_global_rect().intersects(hud.forces.get_global_rect()):
		_fail("Quick locate did not open a separate, unobstructed detail card.")
		return false
	await _click(hud.find_child("PinDetails", true, false).get_global_rect().get_center())
	view._on_left_clicked("", false)
	if not hud.drawer.visible:
		_fail("Blank click closed a pinned card.")
		return false
	await _click(hud.find_child("PinDetails", true, false).get_global_rect().get_center())
	view._on_left_clicked("", false)
	if hud.drawer.visible:
		_fail("Blank click did not dismiss an unpinned card.")
		return false
	_key(KEY_1, true)
	if view._active_legion_id != legion.id:
		_fail("Alt+1 did not select the first army.")
		return false
	return true


func _verify_force_groups(game: Node, view: HexMapView) -> bool:
	var hud: CampaignHud = game.get("_hud")
	hud.close_drawer()
	var units := hud.forces
	var sample: Dictionary = game.get("_game_state").duplicate(true)
	var original: String = game.get("_selected_hex_id")
	var sea: Dictionary = sample.hexes.filter(func(h: Dictionary) -> bool: return h.terrain == "ocean").front()
	var fleet_ids: Array[String] = []
	for i in 6:
		var fleet := Navy._new_fleet(sample, "player", sea.id, [{"id":"ship-%d" % i, "type":"sloop", "hp":100, "cargo":{}}])
		fleet_ids.append(fleet.id)
	view.update_view(sample, original)
	units.refresh(sample, game.get("_settings_data").mapShortcuts)
	await _settle()
	_key(KEY_6, true)
	await _settle(0.25)
	var selected := units.find_child("Force6", true, false) as Button
	if view._active_fleet_id != fleet_ids[4] or not units._scroll.get_global_rect().grow(1).encloses(selected.get_global_rect()):
		_snapshot("部队列表检查.png")
		_fail("Fleet %s expected %s. Row %s should remain inside %s." % [view._active_fleet_id, fleet_ids[4], selected.get_global_rect(), units._scroll.get_global_rect()])
		return false
	await _click(units.find_child("Toggle_army", true, false).get_global_rect().get_center())
	_key(KEY_X, true)
	if view._active_legion_id != _legion(sample).id or units._groups.army.list.visible:
		_fail("Folding an army group must preserve its slot numbers and shortcuts.")
		return false
	game.set("_selected_hex_id", original)
	hud.reset()
	game.call("_refresh_desk", true)
	return true


func _verify_journal(game: Node, view: HexMapView) -> bool:
	var top: TopBar = game.get("_top_bar")
	var before: Dictionary = game.get("_game_state").duplicate(true)
	if top.journal_button.text == "编年史":
		_fail("New monthly history missing from the unread count.")
		return false
	await _click(top.journal_button.get_global_rect().get_center())
	await _settle(0.20)
	var journal: CampaignJournal = game.get("_journal")
	if not journal or journal.current_page != "news" or top.journal_button.text != "编年史":
		_snapshot("检查编年史入口.png")
		_fail("Journal did not open or acknowledge new entries: %s, %s, %s, modal %s" % [journal, journal.current_page if journal else "", top.journal_button.text, game.get("_modals").visible])
		return false
	var origin := view._canvas.pan_offset
	_key(KEY_D)
	await _settle(0.15)
	if not view._canvas.pan_offset.is_equal_approx(origin):
		_fail("Map moved behind the journal.")
		return false
	for page: String in CampaignJournal.PAGES:
		var tab := journal.find_child("Journal_" + page, true, false) as Button
		await _click(tab.get_global_rect().get_center())
		await _settle(0.18)
		if journal.current_page != page or not root.get_visible_rect().encloses(journal.get_global_rect()):
			_fail("Journal section missing or off screen: " + page)
			return false
		if not _snapshot("编年史-" + page + ".png"): return false
	_key(KEY_ESCAPE)
	await _settle()
	if game.get("_modals").visible or before != game.get("_game_state"):
		_fail("Reading the journal changed this campaign or failed to close.")
		return false
	await _click(view._world_moves_button.get_global_rect().get_center())
	await _settle()
	if game.get("_journal").current_page != "world":
		_fail("World activity did not link to the correct page.")
		return false
	_key(KEY_ESCAPE)
	return true


func _press_visible(parent: Node, caption: String) -> bool:
	for node in parent.find_children("*", "Button", true, false):
		var button := node as Button
		if button.is_visible_in_tree() and button.text == caption and not button.disabled:
			button.pressed.emit()
			await _settle()
			return true
	_fail("Missing enabled button: " + caption)
	return false


func _verify_advice(game: Node, view: Control) -> bool:
	var state: Dictionary = game.get("_game_state")
	var panel: Control = game.get("_territory_panel")
	var modals: Control = game.get("_modals")
	var advice: Control = game.get("_nav_advice_box")
	panel.set("_production_open", true)
	game.call("_on_end_month_requested")
	await _settle()
	if not await _press_visible(modals, "打开建筑蓝图"): return false
	await _settle()
	var catalog := panel.find_child("BuildingCatalog", true, false) as Control
	if not panel.is_visible_in_tree() or catalog == null or not panel.get_global_rect().has_point(catalog.global_position + Vector2(12, 12)):
		_fail("The construction reminder did not bring the building catalog into view.")
		return false
	var first := str(game.get("_selected_district_id"))
	if not await _press_visible(advice, "2 个区块有空槽可开工 ›"): return false
	if panel.get("_selected_district_id") == first:
		_fail("Repeated reminders must cycle through available districts.")
		return false
	game.call("_on_end_month_requested")
	await _settle()
	if not await _press_visible(modals, "定位军团"): return false
	var legion := _legion(state)
	if not view.is_visible_in_tree() or view.get("_active_legion_id") != legion.id or game.get("_selected_hex_id") != legion.hexId or game.get("_game_state").turn != state.turn:
		_fail("The end-month jump must select the ready legion without advancing the turn.")
		return false
	var marching := legion.duplicate(true)
	marching["march"] = [state.districts[1].hexId]
	if ActionPreview.is_ready_legion(marching):
		_fail("An army following a route should not be marked as idle.")
		return false
	view.call("clear_unit_selection")
	return true


func _verify_save_pages(game: Node, modals: Control, title: Control) -> bool:
	game.call("_open_settings", "saves")
	await _settle()
	if not await _press_visible(modals, "下一页"): return false
	if not await _press_visible(modals, "保存至此"): return false
	var saves: SaveManager = game.get("_save_manager")
	if modals.get("_saves_page") != 1 or saves.load_game("slot_5") == null:
		_fail("Saving in slot 5 must keep the second page open.")
		return false
	(title.get("_tutorial_check") as CheckBox).button_pressed = true
	game.call("_on_return_to_title")
	if (title.get("_tutorial_check") as CheckBox).button_pressed:
		_fail("A returning player with saves should opt in to replay the tutorial.")
		return false
	title.call("_switch_page", true, true)
	await _settle()
	if not await _press_visible(title, "下一页"): return false
	if not await _press_visible(title, "读取"): return false
	if game.get("_game_state") == null or game.get("_game_state").seed != 75:
		_fail("Could not load the second-page save from the title screen.")
		return false
	game.call("_open_settings", "saves")
	await _settle()
	if not await _press_visible(modals, "下一页"): return false
	if not await _press_visible(modals, "删除"): return false
	if modals.get("_saves_page") != 1 or saves.load_game("slot_5") != null:
		_fail("Deleting slot 5 must keep the second page open.")
		return false
	print("Second-page save, title load and deletion passed.")
	return true


func _composition_matches(roster: Control, legion: Dictionary, race: String) -> bool:
	var section := roster.find_child("LegionComposition", true, false) as Control
	if section == null:
		return false
	var expected := 0
	for unit_type: String in GameConstants.UNIT_TYPES:
		var count := int(legion.units.get(unit_type, 0))
		if count <= 0:
			continue
		expected += 1
		var badge := section.get_node_or_null("UnitCount_" + unit_type) as Button
		var definition: Dictionary = GameConstants.unit_def(unit_type, race)
		if badge == null or badge.text != "%s ×%d" % [definition.name, count]:
			return false
	return section.get_child_count() == expected


func _legion(state: Dictionary) -> Dictionary:
	for l: Dictionary in state.get("legions", []):
		if l.get("ownerId") == "player":
			return l
	return {}


func _mouse(p: Vector2, mask: int = 0) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.button_mask = mask
	root.push_input(e, true)


func _mouse_button(p: Vector2, button: MouseButton, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = p
	e.global_position = p
	e.button_index = button
	e.pressed = pressed
	root.push_input(e, true)


func _click(p: Vector2) -> void:
	_mouse(p)
	await process_frame
	_mouse_button(p, MOUSE_BUTTON_LEFT, true)
	await process_frame
	_mouse_button(p, MOUSE_BUTTON_LEFT, false)
	await process_frame


func _key(code: Key, alt := false) -> void:
	var e := InputEventKey.new()
	e.alt_pressed = alt
	e.keycode = code
	e.pressed = true
	root.push_input(e, true)
	e = InputEventKey.new()
	e.keycode = code
	root.push_input(e, true)


func _settle(seconds: float = 0.06) -> void:
	await create_timer(seconds).timeout
	await process_frame


func _snapshot(name: String) -> bool:
	var directory := OS.get_environment("BLACK_IRON_MAP_ART")
	if directory.is_empty():
		return true
	RenderingServer.force_draw()
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(directory.path_join(name)) != OK:
		_fail("Could not capture the current game UX.")
		return false
	return true


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
