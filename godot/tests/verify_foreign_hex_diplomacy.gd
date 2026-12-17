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
	root.position = Vector2i(-30000, -30000)
	_game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_game)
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

	# Reopening the right-click menu must keep the old duplicate-claim restriction,
	# and its remaining inspect action must expose the new claim and its location.
	await _click_hex(other, MOUSE_BUTTON_RIGHT)
	claim_idx = menu.get_item_index(0)
	if not menu.visible or claim_idx < 0 or not menu.is_item_disabled(claim_idx):
		_fail("A second claim against the same country must be disabled.")
		return
	await _choose_menu(menu, menu.get_item_index(1))
	var locate := _find_button(_empire, "定位", "在地图定位：" + target_name)
	if not await _click_control(locate):
		_fail("The clicked plot is missing from the country's claim location list.")
		return
	if _game.get("_active_tab") != "map" or _game.get("_selected_hex_id") != target or not (_canvas.get("camera_center") as Vector2).is_equal_approx(_hex_world(target)):
		_fail("Claim location did not return to the map and center the precise clicked plot.")
		return

	# The original diplomacy entry and conquest button must still work without
	# using the new right-click shortcut.
	if not await _click_control(_nav_button("empire")):
		_fail("The original diplomacy navigation button is unavailable.")
		return
	var return_button := _find_button(_empire, "返回国家列表")
	if return_button != null:
		await _click_control(return_button)
	if not await _click_control(_find_button(_empire, str(legacy_faction.name) + "　查看详情")):
		_fail("The original diplomacy page cannot reach the second country.")
		return
	var legacy_text := "宣称 1 地（%d 影响力）" % WarEngine.claim_cost(legacy_faction, "conquest", 1)
	var legacy_targets := WarEngine.conquest_candidates(_state(), "player", legacy_fid)
	if legacy_targets.is_empty():
		_fail("The other country must have a valid legacy claim target.")
		return
	var legacy := _find_button(_empire, legacy_text)
	if not await _click_control(legacy):
		_fail("The old diplomacy claim button is missing or disabled.")
		return
	if _diplomacy_actions != [{"type": "FABRICATE_CLAIM", "factionId": legacy_fid, "kind": "conquest", "hexIds": [legacy_targets[0]]}] or _state().claims.size() != 2:
		_fail("The old diplomacy claim button did not submit its existing action: " + str(_diplomacy_actions))
		return
	print("Foreign map right-click, legion, scout, pan, exact claim, country locator and old diplomacy input passed.")
	quit(0)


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
