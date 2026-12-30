extends SceneTree

# Exercise the real main scene and GUI input. Use a fresh APPDATA (Windows) or
# XDG_DATA_HOME directory containing "black-iron-claim-ui-" to isolate user://.
const GREEN := "green"
const SCOUT := "scout-claim-test"

var _game: Node
var _map: HexMapView
var _canvas: Control
var _empire: Control
var _map_actions: Array[Dictionary] = []
var _diplomacy_actions: Array[Dictionary] = []
var _countries: Array[String] = []


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	if not "black-iron-claim-ui-" in ProjectSettings.globalize_path("user://"):
		_fail("Use a fresh isolated profile containing black-iron-claim-ui-.")
		return
	create_timer(30.0).timeout.connect(func() -> void: _fail("Foreign diplomacy UI test timed out."))
	root.size = Vector2i(1360, 860)
	_game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_game)
	# 主场景加载时会把窗口居中，须在其后移出屏幕，避免真实鼠标打断模拟点击。
	root.position = Vector2i(-30000, -30000)
	await _settle(0.3)
	var title: Control = _game.get("_title_screen")
	title.call("_switch_page", true)
	(title.get("_seed_input") as LineEdit).text = "42"
	title.call("_refresh_opening_preview")
	await _settle()
	(title.get("_tutorial_check") as CheckBox).button_pressed = false
	title.call("_on_start_pressed")
	await _settle(0.4)
	if _game.get("_game_state") == null:
		_fail("New game did not start.")
		return

	_map = _game.get("_hex_map_view")
	_canvas = _map.get("_canvas")
	_empire = _game.get("_empire_panel")
	var menu := _map.find_child("ForeignHexContextMenu", true, false) as PopupMenu
	if menu == null or not _map.has_signal("country_inspect_requested") or not _empire.has_method("open_country") or not _empire.has_signal("claim_location_requested"):
		_fail("Foreign hex menu or country navigation contract missing.")
		return
	_map.action_requested.connect(func(action: Dictionary) -> void: _map_actions.append(action.duplicate(true)))
	_map.connect("country_inspect_requested", func(fid: String) -> void: _countries.append(fid))
	_empire.connect("action_requested", func(action: Dictionary) -> void: _diplomacy_actions.append(action.duplicate(true)))

	var state := _state()
	var army := GameConstants.lookup(state.legions, "private")
	if army.is_empty() or state.districts.size() < 2:
		_fail("The fixed opening does not have the test legion and its companion district.")
		return
	var home := str(army.hexId)
	var scout_hex := str(state.districts[1].hexId)
	var frontier := _border_tiles(state, home)
	if frontier.size() < 3 or scout_hex == home:
		_fail("The fixed opening needs three border plots and a separate scout district.")
		return
	var green := GameConstants.lookup(state.factions, GREEN)
	var legacy_faction: Dictionary = {}
	for f: Dictionary in state.factions:
		if bool(f.alive) and str(f.id) != GREEN:
			legacy_faction = f
			break
	if green.is_empty() or legacy_faction.is_empty():
		_fail("The fixed opening needs two living factions.")
		return
	var legacy_fid := str(legacy_faction.id)
	frontier[0].ownerId = GREEN
	frontier[1].ownerId = GREEN
	frontier[2].ownerId = legacy_fid
	var first := str(frontier[0].id)
	var second := str(frontier[1].id)
	for faction: Dictionary in [green, legacy_faction]:
		faction.discovered = true
		faction.hasAlliance = false
		faction.isVassalOfPlayer = false
	state.influence = 100
	state.scouts.append({"id": SCOUT, "name": "验收斥候", "hexId": scout_hex,
		"mobility": 6, "movesLeft": 6, "visionRadius": 3, "upkeepGold": 1, "restMonthsLeft": 0})
	_game.call("_refresh_desk", false)
	await _settle()
	var ranked := WarEngine.conquest_candidates(state, "player", GREEN)
	if ranked.size() < 2:
		_fail("Both green plots should be on the player's border.")
		return
	var target := second if ranked[0] == first else first
	var other := first if target == second else second
	var target_name := str(GameConstants.lookup(state.hexes, target).name)

	# A selected legion or scout consumes right-click using its old command.
	await _click_hex(home)
	await _click_hex(first, MOUSE_BUTTON_RIGHT)
	var first_action: Dictionary = _map_actions.back() if not _map_actions.is_empty() else {}
	var first_hex: Dictionary = GameConstants.lookup(state.hexes, first)
	var home_hex: Dictionary = GameConstants.lookup(state.hexes, home)
	var expected_move := "MOVE_OR_ATTACK_LEGION" if HexMapEngine.hex_distance(home_hex, first_hex) == 1 else "MARCH_LEGIONS"
	var army_ids: Array = first_action.get("legionIds", [first_action.get("legionId")])
	if menu.visible or _map_actions.size() != 1 or first_action.get("type") != expected_move or first_action.get("targetHexId") != first or army_ids != ["private"]:
		_fail("Selected legion did not retain its map order: " + str(_map_actions))
		return
	await _click_hex(scout_hex)
	await _click_hex(target, MOUSE_BUTTON_RIGHT)
	if menu.visible or _map_actions.size() != 2 or _map_actions[1] != {"type": "MOVE_SCOUT", "scoutId": SCOUT, "targetHexId": target}:
		_fail("Selected scout did not retain its map order: " + str(_map_actions))
		return

	# Click one plot to clear selections. Right-drag across the other plot must
	# still pan instead of opening a menu or emitting an order.
	await _click_hex(other)
	var p := _hex_position(target)
	var delta := Vector2(36, 28)
	_motion(p)
	_button(p, MOUSE_BUTTON_RIGHT, true)
	_motion(p + delta, MOUSE_BUTTON_MASK_RIGHT, delta)
	_button(p + delta, MOUSE_BUTTON_RIGHT, false)
	await _settle()
	if menu.visible or _map_actions.size() != 2 or (_canvas.get("pan_offset") as Vector2).length() < 10.0:
		_fail("Right drag should only pan while no unit is selected.")
		return
	await _click_hex(home, MOUSE_BUTTON_RIGHT)
	if menu.visible or _map_actions.size() != 2:
		_fail("Right-clicking our own plot with no unit selected should not open a foreign menu.")
		return

	# Right-click the non-default ranked plot while a different plot is selected.
	await _click_hex(target, MOUSE_BUTTON_RIGHT)
	var claim_idx := menu.get_item_index(0)
	var view_idx := menu.get_item_index(1)
	if not menu.visible or claim_idx < 0 or view_idx < 0 or menu.is_item_disabled(claim_idx) or _map_actions.size() != 2:
		_fail("Right-click on a foreign border plot should offer both actions before issuing any order.")
		return
	await _choose_menu(menu, view_idx)
	if _countries != [GREEN] or _game.get("_active_tab") != "empire" or not _label_visible(_empire, str(green.name)):
		_fail("Inspect must open the right-clicked country's detail page.")
		return
	if not await _click_control(_nav_button("map")):
		_fail("The map navigation button is unavailable.")
		return

	await _click_hex(target, MOUSE_BUTTON_RIGHT)
	if not menu.visible:
		_fail("Could not reopen the foreign menu after returning from country details.")
		return
	await _choose_menu(menu, menu.get_item_index(0))
	var expected := {"type": "FABRICATE_CLAIM", "factionId": GREEN, "kind": "conquest", "hexIds": [target]}
	if _map_actions.size() != 3 or _map_actions[2] != expected:
		_fail("The new right-click route must send the old action with the exact clicked hex: " + str(_map_actions))
		return
	var after := _state()
	if after.claims.size() != 1 or after.claims[0].hexIds != [target] or after.claims[0].factionId != GREEN or after.influence != 100 - WarEngine.claim_cost(green, "conquest", 1):
		_fail("The real game did not create and charge for exactly the clicked plot.")
		return

	# While preparing, right-clicking another plot extends the same claim; a plot
	# already inside it stays disabled, and inspect exposes the claim's locations.
	if (_canvas.get("claim_marks") as Dictionary).get(target) != "preparing":
		_fail("A preparing claim must use the dashed map mark.")
		return
	await _click_hex(other, MOUSE_BUTTON_RIGHT)
	claim_idx = menu.get_item_index(0)
	if not menu.visible or menu.is_item_disabled(claim_idx) or menu.get_item_text(claim_idx) != "加入对%s的宣称（+%d 影响力）" % [green.name, GameConstants.CLAIM_CONQUEST_PER_HEX]:
		_fail("Another plot of the same country must be offered as an extension.")
		return
	_shot("menu_extend")
	await _choose_menu(menu, claim_idx)
	if _map_actions.back() != {"type": "EXTEND_CLAIM", "factionId": GREEN, "hexIds": [other]} or _state().claims[0].hexIds != [target, other] or int(_state().claims[0].monthsLeft) != 3:
		_fail("The extension did not join the preparing claim: " + str(_map_actions.back()))
		return
	await _click_hex(target, MOUSE_BUTTON_RIGHT)
	if not menu.visible or not menu.is_item_disabled(menu.get_item_index(0)):
		_fail("A plot already inside the claim must be disabled.")
		return
	await _choose_menu(menu, menu.get_item_index(1))
	_shot("country_detail")
	if not await _click_control(_withdraw_button(1)) or _state().claims[0].hexIds != [target]:
		_fail("The second plot could not be withdrawn from the country's claim list.")
		return
	_diplomacy_actions.clear()
	var locate := _find_button(_empire, "定位", "在地图定位：" + target_name)
	if not await _click_control(locate):
		_fail("The clicked plot is missing from the country's claim location list.")
		return
	if _game.get("_active_tab") != "map" or _game.get("_selected_hex_id") != target or not (_canvas.get("camera_center") as Vector2).is_equal_approx(_hex_world(target)):
		_fail("Claim location did not return to the map and center the precise clicked plot.")
		return

	# The diplomacy page leads to the map, where the player picks the plot.
	if not await _click_control(_nav_button("empire")):
		_fail("The original diplomacy navigation button is unavailable.")
		return
	var return_button := _find_button(_empire, "返回国家列表")
	if return_button != null:
		await _click_control(return_button)
	if not _visible_text_contains(_empire, "宣称筹备 3 月"):
		_fail("The country list must show the preparing claim.")
		return
	_shot("country_list")
	if not await _click_control(_find_button(_empire, str(legacy_faction.name) + "　查看详情")):
		_fail("The original diplomacy page cannot reach the second country.")
		return
	var legacy_targets := WarEngine.conquest_candidates(_state(), "player", legacy_fid)
	if legacy_targets.is_empty():
		_fail("The other country must have a valid claim target.")
		return
	if not await _click_control(_find_button(_empire, "在地图选地宣称")) or _game.get("_active_tab") != "map" or _game.get("_selected_hex_id") != legacy_targets[0]:
		_fail("The diplomacy claim button must center its best plot on the map.")
		return
	await _click_hex(legacy_targets[0], MOUSE_BUTTON_RIGHT)
	await _choose_menu(menu, menu.get_item_index(0))
	if not _diplomacy_actions.is_empty() or _state().claims.size() != 2 or _state().claims[1].hexIds != [legacy_targets[0]]:
		_fail("The picked plot was not claimed from the map: " + str(_state().claims))
		return
	if not await _claim_visibility_and_session_regressions(menu, target, other, legacy_fid):
		return
	print("Foreign diplomacy UI passed: right-click, old orders, fog, claim ownership, scroll, load and fresh campaign.")
	_game.queue_free()
	await _settle(0.15)
	quit(0)


func _claim_visibility_and_session_regressions(menu: PopupMenu, target: String, lost: String, other_fid: String) -> bool:
	const SECRET := "验收专用未探明真名"
	var state := _state()
	var vision := HexMapEngine.compute_player_vision(state)
	var hidden: Dictionary = {}
	for tile: Dictionary in state.hexes:
		if tile.ownerId == null and tile.terrain != "ocean" and HexMapEngine.get_hex_visibility(tile, vision) == "unexplored":
			hidden = tile
			break
	if hidden.is_empty():
		return _check_extra(false, "Expected an unexplored tile outside current vision.")
	# Model a stored claim on a plot no longer known by the player (e.g. a legacy save).
	hidden.ownerId = GREEN
	hidden.name = SECRET
	var hidden_id := str(hidden.id)
	var own: Dictionary = state.claims.filter(func(c: Dictionary) -> bool: return c.factionId == GREEN)[0]
	own.hexIds = [target, hidden_id]
	own.monthsLeft = 0
	var nation := GameConstants.lookup(state.factions, GREEN)
	var caption := str(nation.name) + "　查看详情"
	if not await _click_control(_nav_button("map")):
		return _check_extra(false, "Cannot open the map for the fog check.")
	var focus: Rect2 = _canvas.call("focus_rect")
	for i in 40:
		_button(_canvas.global_position + focus.get_center(), MOUSE_BUTTON_WHEEL_DOWN, true)
		_button(_canvas.global_position + focus.get_center(), MOUSE_BUTTON_WHEEL_DOWN, false)
	await _settle(0.22)
	var hidden_pos: Vector2 = _canvas.call("world_to_screen", _hex_world(hidden_id))
	if not focus.has_point(hidden_pos) or _canvas.call("_pick_hex_at", hidden_pos) != hidden_id:
		return _check_extra(false, "The unexplored foreign tile must be reachable in the overview.")
	var old_menu_actions := _map_actions.size()
	var old_inspects := _countries.size()
	await _click_at(_canvas.global_position + hidden_pos, MOUSE_BUTTON_RIGHT)
	if menu.visible or _map_actions.size() != old_menu_actions or _countries.size() != old_inspects:
		return _check_extra(false, "Right-click exposed an unexplored foreign tile.")
	if not await _click_control(_nav_button("empire")):
		return _check_extra(false, "Cannot open diplomacy for the hidden claim check.")
	if not await _click_control(_find_button(_empire, "返回国家列表")) or not await _click_control(_find_button(_empire, caption)):
		return _check_extra(false, "Cannot reach the claim detail for the hidden plot.")
	var locate_count := 0
	for node in _empire.find_children("*", "Button", true, false):
		if (node as Button).is_visible_in_tree() and (node as Button).text == "定位":
			locate_count += 1
	if _visible_text_contains(_empire, SECRET) or not _visible_text_contains(_empire, "未探明地块") or locate_count != 1:
		return _check_extra(false, "Unexplored claim must show a generic label, never the true name or an extra locator.")

	# Claim page survives normal refreshes, but all-lost targeting is disabled.
	var scroll := _empire.get("_scroll") as ScrollContainer
	var detail_scroll := scroll.scroll_vertical
	var old_target := GameConstants.lookup(state.hexes, target)
	var lost_tile := GameConstants.lookup(state.hexes, lost)
	old_target.ownerId = other_fid
	lost_tile.ownerId = "player"
	own.hexIds = [target, lost]
	var before := TurnEngine.serialize_game_state(state)
	_game.call("_refresh_desk", false)
	await _settle()
	var press := _empire.find_child("ClaimPressButton", true, false) as Button
	if _find_button(_empire, "返回国家列表") == null or scroll.scroll_vertical != detail_scroll:
		return _check_extra(false, "Same-campaign refresh reset the country detail or its scroll.")
	if press == null or not press.disabled or not _visible_text_contains(_empire, "已全部失效") or TurnEngine.serialize_game_state(_state()) != before:
		return _check_extra(false, "All transferred targets must be indicated, block press and leave state unchanged.")

	# A real save/load of the same campaign must clear its old country selection.
	var save_manager: SaveManager = _game.get("_save_manager")
	if not save_manager.save_game("slot_1", state).ok:
		return _check_extra(false, "Could not create the isolated same-campaign save fixture.")
	var title: TitleScreen = _game.get("_title_screen")
	var starting_config: Dictionary = (_game.get("_last_config") as Dictionary).duplicate(true)
	title.load_save_requested.emit("slot_1")
	await _settle(0.3)
	var home := str(_state().districts[0].hexId)
	if not (_canvas.get("camera_center") as Vector2).is_equal_approx(_hex_world(home)) or _canvas.get("pan_offset") != Vector2.ZERO:
		return _check_extra(false, "Loading the same campaign must return the camera to the manor.")
	if is_same(_state(), state) or _state().seed != state.seed or not await _click_control(_nav_button("empire")):
		return _check_extra(false, "The existing save did not actually load.")
	if _find_button(_empire, "返回国家列表") != null or _find_button(_empire, caption) == null or scroll.scroll_vertical != 0:
		return _check_extra(false, "Loading the same campaign must reset country detail and list scroll.")
	state = _state()
	for faction: Dictionary in state.factions:
		faction.discovered = true
	# Real late-game lists can grow after new nations rise; force enough known
	# rows that the test cannot pass with a zero scroll at any window scale.
	var template := GameConstants.lookup(state.factions, GREEN)
	for i in range(18):
		var extra := template.duplicate(true)
		extra.id = "scroll-fixture-%02d" % i
		extra.name = "滚动验收国 %02d" % i
		state.factions.append(extra)
	_game.call("_refresh_desk", false)
	await _settle()
	var last_row: Button
	for node in _empire.find_children("*", "Button", true, false):
		var row := node as Button
		if row.is_visible_in_tree() and row.text.ends_with("　查看详情"):
			last_row = row
	if last_row == null:
		return _check_extra(false, "No country row is available for the scroll test.")
	scroll.ensure_control_visible(last_row)
	await _settle()
	var list_scroll := scroll.scroll_vertical
	if list_scroll <= 0 or not await _click_control(last_row) or not await _click_control(_find_button(_empire, "返回国家列表")) or scroll.scroll_vertical != list_scroll:
		return _check_extra(false, "Returning from a country must restore the list's pre-entry scroll (%d → %d)." % [list_scroll, scroll.scroll_vertical])

	# Restore just one original target; the real button must present a valid partial press.
	GameConstants.lookup(state.hexes, target).ownerId = GREEN
	_game.call("_refresh_desk", false)
	await _settle()
	if not await _click_control(_find_button(_empire, caption)):
		return _check_extra(false, "Cannot reopen the partially valid country claim.")
	press = _empire.find_child("ClaimPressButton", true, false) as Button
	if press == null or press.disabled or not _visible_text_contains(_empire, "只包含其余 1 块有效地块"):
		return _check_extra(false, "Partial target transfer must warn without disabling the remaining legal press.")
	if not await _click_control(press):
		return _check_extra(false, "Real press-button click was unavailable.")
	var war := WarEngine.player_war_with(_state(), GREEN)
	if war.get("phase") != "play" or (war.get("goal", {}) as Dictionary).get("hexIds") != [target]:
		return _check_extra(false, "Press button did not leave the transferred plot out of the war goal.")
	if not await _click_control(_find_button(_empire, "返回国家列表")):
		return _check_extra(false, "Cannot return to the country list during diplomatic play.")
	var rows := _empire.find_children("*", "Button", true, false).filter(func(node: Node) -> bool: return (node as Button).text.ends_with("　查看详情"))
	if (rows[0] as Button).text != caption or not _visible_text_contains(_empire, "外交博弈 2 月"):
		return _check_extra(false, "A country in diplomatic play must lead the list with its status.")
	_shot("country_list_play")

	# The title entry is also tested with the same seed, so checking only seed
	# changes cannot accidentally pass the fresh-campaign reset.
	starting_config["enableTutorial"] = false
	title.start_game_requested.emit(starting_config)
	await _settle(0.4)
	state = _state()
	if state.turn != 1 or not state.claims.is_empty() or not state.wars.is_empty() or state.seed != starting_config.seed:
		return _check_extra(false, "The fresh campaign didn't restart with identical starting options.")
	GameConstants.lookup(state.factions, GREEN).discovered = true
	if not await _click_control(_nav_button("empire")) or _find_button(_empire, "返回国家列表") != null or _find_button(_empire, caption) == null:
		return _check_extra(false, "Reopening the same-seed campaign must clear old country detail, even for a newly discovered country.")
	return true


func _withdraw_button(index: int) -> Button:
	var found := _empire.find_children("*", "Button", true, false).filter(func(node: Node) -> bool: return (node as Button).text == "撤回")
	return found[index] if index < found.size() else null


# 设置 CLAIM_UI_SHOTS 目录时保存截图，供人工检查；无头模式没有画面。
func _shot(label: String) -> void:
	var folder := OS.get_environment("CLAIM_UI_SHOTS")
	if folder.is_empty() or DisplayServer.get_name() == "headless":
		return
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(folder.path_join(label + ".png"))


func _visible_text_contains(parent: Node, fragment: String) -> bool:
	for child in parent.find_children("*", "Control", true, false):
		var control := child as Control
		if not control.is_visible_in_tree():
			continue
		if control.tooltip_text.contains(fragment):
			return true
		if control is Label and (control as Label).text.contains(fragment):
			return true
		if control is Button and (control as Button).text.contains(fragment):
			return true
		if control is RichTextLabel and (control as RichTextLabel).get_parsed_text().contains(fragment):
			return true
	return false


func _check_extra(ok: bool, message: String) -> bool:
	if not ok:
		_fail(message)
	return ok


func _state() -> Dictionary:
	return _game.get("_game_state")


func _border_tiles(state: Dictionary, home: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	var owners: Array = [GameConstants.lookup(state.hexes, home)]
	for hex: Dictionary in state.hexes:
		if hex.ownerId == "player" and hex.id != home:
			owners.append(hex)
	for h: Dictionary in owners:
		for id in HexMapEngine.get_neighbor_ids(int(h.q), int(h.r)):
			var tile := GameConstants.lookup(state.hexes, id)
			if tile.is_empty() or tile.ownerId != null or tile.terrain == "ocean" or seen.has(id):
				continue
			seen[id] = true
			tile.terrain = "plains"
			tile.explored = true
			out.append(tile)
			if out.size() == 3:
				return out
	return out


func _hex_world(hid: String) -> Vector2:
	var hex: Dictionary = GameConstants.lookup(_state().hexes, hid)
	var r := float(hex.r)
	return Vector2(32.0 * sqrt(3.0) * (float(hex.q) + r * 0.5), r * 48.0)


func _hex_position(hid: String) -> Vector2:
	# Fixture camera setup only. Selection, panning, menu and locator still use GUI input.
	_canvas.call("center_on_hex", GameConstants.lookup(_state().hexes, hid))
	return _canvas.get_global_rect().position + (_canvas.call("world_to_screen", _hex_world(hid)) as Vector2)


func _nav_button(id: String) -> Button:
	var buttons: Dictionary = _game.get("_nav_buttons_by_id")
	return buttons.get(id) as Button


func _find_button(parent: Node, caption: String, tooltip: String = "") -> Button:
	for node in parent.find_children("*", "Button", true, false):
		var button := node as Button
		if button.is_visible_in_tree() and button.text == caption and (tooltip.is_empty() or button.tooltip_text == tooltip):
			return button
	return null


func _label_visible(parent: Node, caption: String) -> bool:
	for node in parent.find_children("*", "Label", true, false):
		var label := node as Label
		if label.is_visible_in_tree() and label.text == caption:
			return true
	return false


func _click_control(button: Button) -> bool:
	if button == null or not button.is_visible_in_tree() or button.disabled:
		return false
	var parent := button.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			(parent as ScrollContainer).ensure_control_visible(button)
		parent = parent.get_parent()
	await _settle()
	await _click_at(button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	return true


func _click_hex(hid: String, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	await _click_at(_hex_position(hid), button)


func _click_at(p: Vector2, button: MouseButton) -> void:
	_motion(p)
	await process_frame
	_button(p, button, true)
	await process_frame
	_button(p, button, false)
	await _settle()


func _motion(p: Vector2, mask: int = 0, delta: Vector2 = Vector2.ZERO) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.relative = delta
	e.button_mask = mask
	root.push_input(e, true)


func _button(p: Vector2, button: MouseButton, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = p
	e.global_position = p
	e.button_index = button
	e.pressed = pressed
	root.push_input(e, true)


func _choose_menu(menu: PopupMenu, index: int) -> void:
	if index < 0:
		return
	# Focus the requested menu row, then let the real popup process Enter.
	menu.set_focused_item(index)
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = pressed
		root.push_input(key, true)
	await _settle()


func _settle(seconds: float = 0.08) -> void:
	await create_timer(seconds).timeout
	await process_frame


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
