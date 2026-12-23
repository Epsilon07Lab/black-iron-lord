extends SceneTree

const MARCH = preload("res://scripts/engine/march.gd")

# Scheme B march planning UX: double right-click / Enter confirmation, left-click safety and drag guards.
# Set APPDATA to new "black-iron-march-planning-*" folder before running.
func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	if not check("black-iron-march-planning-" in ProjectSettings.globalize_path("user://"), "Use a fresh isolated APPDATA directory for the march planning UX test."): return
	var scene := load("res://scenes/main.tscn") as PackedScene
	if not check(scene != null, "Could not load the game scene"): return
	var game := scene.instantiate()
	if not check(game.get_script() != null, "Could not load the game script"):
		game.free()
		return
	root.add_child(game)
	root.position = Vector2i(-30000, -30000)
	root.size = Vector2i(1360, 860)
	await frames()
	var title: Control = game.get("_title_screen")
	title.call("_switch_page", true)
	await frames()
	(title.get("_seed_input") as LineEdit).text = "75"
	(title.get("_tutorial_check") as CheckBox).button_pressed = false
	title.call("_refresh_opening_preview")
	await frames()
	title.call("_on_start_pressed")
	await frames(20)
	var view: Control = game.get("_hex_map_view")
	var state: Dictionary = game.get("_game_state")
	if not check(not state.is_empty() and view.is_visible_in_tree(), "Campaign did not launch"): return
	var canvas: Control = view.get("_canvas")
	var manor: Dictionary = HexMapEngine.find_hex(state.hexes, str(state.districts[0].hexId))
	var plan := find(view, "PlanMarch") as Button
	var accept := find(view, "ConfirmMarch") as Button
	var order_label := view.get("_order_label") as Label
	var order_detail := view.get("_order_detail") as Label

	# ── Legion: double right-click confirms; drag does not; left-click elsewhere exits ──
	var army := GameConstants.lookup(state.legions, "private")
	army.movesLeft = 0
	army.domesticMovesLeft = 0
	army.roadMovesLeft = 0
	game.call("_refresh_desk", false)
	await frames()
	view.call("focus_hex", manor.id)
	await frames()
	click(canvas.global_position + (canvas.call("world_to_screen", world(manor)) as Vector2))
	await frames()
	if not check(view.get("_active_legion_id") == "private" and open(plan), "Could not select the manor legion for planning"): return
	var target_a := find_route_target(state, view, "legion", "private", 3)
	if not check(not target_a.is_empty(), "No reachable far target for legion preview"): return
	var point_a := focus_tile(view, canvas, target_a)
	await frames()
	drag(point_a, point_a + Vector2(42, 8), MOUSE_BUTTON_RIGHT)
	await frames()
	if not check(not view.get("_planning"), "Right-drag panning must not trigger a preview click"): return
	point_a = canvas.global_position + (canvas.call("world_to_screen", world(target_a)) as Vector2)
	click(point_a, MOUSE_BUTTON_RIGHT)
	await frames()
	if not check(view.get("_planning") and view.get("_destination") == target_a.id and canvas.get("draft_route").back() == target_a.id and open(accept), "First right-click did not enter preview"): return
	if not check("未确认" in order_label.text and "预览" in order_label.text and "再次右键目的地" in order_detail.text and "Enter" in order_detail.text, "Draft preview lacks clear unconfirmed/confirm hint: %s / %s" % [order_label.text, order_detail.text]): return
	if not check(not GameConstants.lookup(game.get("_game_state").legions, "private").has("march"), "Preview must not save a march order"): return

	# Left-drag panning must not be treated as a click and must preserve the draft.
	drag(point_a, point_a + Vector2(42, 8), MOUSE_BUTTON_LEFT)
	await frames()
	if not check(view.get("_planning") and view.get("_destination") == target_a.id and canvas.get("draft_route").back() == target_a.id, "Left-drag panning changed or dismissed the draft route"): return

	point_a = canvas.global_position + (canvas.call("world_to_screen", world(target_a)) as Vector2)
	click(point_a, MOUSE_BUTTON_RIGHT)
	await frames()
	state = game.get("_game_state")
	if not check(not view.get("_planning") and GameConstants.lookup(state.legions, "private").get("march", []).back() == target_a.id, "Second right-click on the same target did not confirm PLAN_MARCH"): return
	if not check("自动行军中" in order_detail.text and "剩余" in order_detail.text and "未确认" not in order_label.text, "Confirmed order should show saved march status: %s / %s" % [order_label.text, order_detail.text]): return

	var target_b := find_route_target(state, view, "legion", "private", 3, target_a.id)
	if not check(not target_b.is_empty(), "No second reachable target for legion preview"): return
	var point_b := focus_tile(view, canvas, target_b)
	await frames()
	click(point_b, MOUSE_BUTTON_RIGHT)
	await frames()
	if not check(view.get("_planning") and view.get("_destination") == target_b.id and canvas.get("draft_route").back() == target_b.id, "Right-clicking another tile did not switch the preview target"): return
	var other := find_visible_other_tile(state, target_b, str(army.hexId))
	if not check(not other.is_empty(), "No other tile for left-click safety test"): return
	var selected_before := str(view.get("_selected_hex_id"))
	click(canvas.global_position + (canvas.call("world_to_screen", world(other)) as Vector2))
	await frames()
	state = game.get("_game_state")
	if not check(not view.get("_planning") and view.get("_destination") == "" and canvas.get("draft_route").is_empty(), "Left-clicking another tile must exit the draft preview"): return
	if not check(GameConstants.lookup(state.legions, "private").get("march", []).back() == target_a.id, "Left-clicking another tile overwrote the saved route or saved the wrong target"): return
	if not check(has_toast(game, "已退出路线预览（未保存）"), "Left-clicking out of a draft did not emit the unsaved-preview notice"): return
	if not check(str(view.get("_selected_hex_id")) == selected_before, "Exiting a draft by left-click unexpectedly changed the selected tile"): return
	game.call("_dispatch_player_action", {"type": "CANCEL_MARCH", "legionId": "private"})
	await frames()

	# ── Plan button -> left-click first pick -> same-tile left click confirms ──
	var target_c := find_route_target(game.get("_game_state"), view, "legion", "private", 3)
	if not check(not target_c.is_empty(), "No target for plan-button left-click flow"): return
	view.call("focus_hex", manor.id)
	await frames()
	click(canvas.global_position + (canvas.call("world_to_screen", world(manor)) as Vector2))
	await frames()
	if not check(view.get("_active_legion_id") == "private" and open(plan), "Plan button missing after cancelling the legion route"): return
	var point_c := focus_tile(view, canvas, target_c)
	await frames()
	click(plan.get_global_rect().get_center())
	await frames()
	if not check(view.get("_planning") and view.get("_destination") == "", "Plan button should enter preview without a destination"): return
	click(point_c)
	await frames()
	if not check(view.get("_planning") and view.get("_destination") == target_c.id and canvas.get("draft_route").back() == target_c.id, "Left-click after Plan button must preview the picked destination"): return
	click(point_c)
	await frames()
	state = game.get("_game_state")
	if not check(not view.get("_planning") and GameConstants.lookup(state.legions, "private").get("march", []).back() == target_c.id, "Left-clicking the previewed destination must confirm the route"): return
	game.call("_dispatch_player_action", {"type": "CANCEL_MARCH", "legionId": "private"})
	await frames()

	if not await verify_waypoints(game, view, canvas, manor, target_c): return
	if not await verify_return_view(game, view, canvas, manor): return

	# ── Unreachable target: Enter and second right-click must never confirm ──
	view.call("focus_hex", manor.id)
	await frames()
	click(canvas.global_position + (canvas.call("world_to_screen", world(manor)) as Vector2))
	await frames()
	var unreachable := find_unreachable_target(game.get("_game_state"), view, "legion", "private")
	if not check(not unreachable.is_empty(), "No unreachable target fixture for legion"): return
	var bad_point := focus_tile(view, canvas, unreachable)
	await frames()
	click(bad_point, MOUSE_BUTTON_RIGHT)
	await frames()
	if not check(view.get("_planning") and view.get("_destination") == "" and canvas.get("draft_route").is_empty() and "无法前往" in order_label.text, "Unreachable target should show an error without a destination"): return
	key(KEY_ENTER)
	await frames()
	if not check(not GameConstants.lookup(game.get("_game_state").legions, "private").has("march") and view.get("_planning") and view.get("_destination") == "", "Enter confirmed an unreachable preview"): return
	click(bad_point, MOUSE_BUTTON_RIGHT)
	await frames()
	if not check(not GameConstants.lookup(game.get("_game_state").legions, "private").has("march") and view.get("_destination") == "", "Second right-click confirmed an unreachable preview"): return
	key(KEY_ESCAPE)
	await frames()
	if not check(not view.get("_planning"), "Esc did not close the unreachable preview"): return

	# ── Scout: Enter confirms the preview ──
	state = game.get("_game_state")
	var scout_hex: Dictionary = GameConstants.lookup(state.hexes, str(state.districts[1].hexId))
	state.scouts.append({"id":"test-scout", "name":"斥候", "hexId":scout_hex.id, "movesLeft":0, "mobility":6, "restMonthsLeft":0, "visionRadius":3, "upkeepGold":1})
	game.call("_refresh_desk", true)
	await frames()
	view.call("focus_hex", scout_hex.id)
	await frames()
	click(canvas.global_position + (canvas.call("world_to_screen", world(scout_hex)) as Vector2))
	await frames()
	if not check(view.get("_active_scout_id") == "test-scout", "Could not select the scout on the map"): return
	var scout_target := find_route_target(game.get("_game_state"), view, "scout", "test-scout", 3)
	if not check(not scout_target.is_empty(), "No reachable far target for scout preview"): return
	var scout_point := focus_tile(view, canvas, scout_target)
	await frames()
	click(scout_point, MOUSE_BUTTON_RIGHT)
	await frames()
	if not check(view.get("_planning") and view.get("_destination") == scout_target.id and canvas.get("draft_route").back() == scout_target.id, "Scout right-click did not enter preview"): return
	key(KEY_ENTER)
	await frames()
	state = game.get("_game_state")
	if not check(not view.get("_planning") and state.scouts[0].get("march", []).back() == scout_target.id, "Enter did not confirm the scout PLAN_MARCH"): return
	game.call("_dispatch_player_action", {"type": "CANCEL_MARCH", "unitKind": "scout", "unitId": "test-scout"})
	await frames()

	# ── Colonists: same right-click double-confirm flow ──
	game.call("_dispatch_player_action", {"type": "RECRUIT_COLONISTS", "hexId": manor.id})
	await frames()
	state = game.get("_game_state")
	if not check(state.has("colonists"), "Could not recruit colonists for the planning test"): return
	game.call("_refresh_desk", false)
	await frames()
	view.call("focus_hex", manor.id)
	await frames()
	view.call("_select_colonists")
	await frames()
	if not check(view.get("_colonists_active"), "Could not select the colonist expedition"): return
	var colonist_target := find_route_target(game.get("_game_state"), view, "colonists", "colonists", 3)
	if not check(not colonist_target.is_empty(), "No reachable far target for colonist preview"): return
	canvas.call("center_on_hex", colonist_target)
	await frames()
	var colonist_point := canvas.global_position + (canvas.call("world_to_screen", world(colonist_target)) as Vector2)
	click(colonist_point, MOUSE_BUTTON_RIGHT)
	await frames()
	if not check(view.get("_planning") and view.get("_destination") == colonist_target.id and canvas.get("draft_route").back() == colonist_target.id, "Colonist right-click did not enter preview"): return
	if not check("未确认" in order_label.text and "预计损失" in order_detail.text and "再次右键目的地" in order_detail.text, "Colonist preview lacks loss or unconfirmed hint: %s / %s" % [order_label.text, order_detail.text]): return
	click(colonist_point, MOUSE_BUTTON_RIGHT)
	await frames()
	state = game.get("_game_state")
	if not check(not view.get("_planning") and state.colonists.get("march", []).back() == colonist_target.id, "Second right-click did not confirm the colonist PLAN_MARCH"): return
	print("March planning UX: double right-click, Enter, left-click guard, unreachable guard, drag guard, waypoints, return view, and legion/scout/colonist consistency passed.")
	game.queue_free()
	await frames()
	quit(0)


# Shift+right-click queues waypoints; Backspace undoes; Esc keeps the confirmed order.
func verify_waypoints(game: Node, view: Control, canvas: Control, manor: Dictionary, target: Dictionary) -> bool:
	view.call("focus_hex", manor.id)
	await frames()
	click(canvas.global_position + (canvas.call("world_to_screen", world(manor)) as Vector2))
	await frames()
	var state: Dictionary = game.get("_game_state")
	var stops: Array = []
	for tile: Dictionary in state.hexes:
		if tile.id in [manor.id, target.id] or HexMapEngine.hex_distance(manor, tile) > 4: continue
		var goals: Array = stops.map(func(h): return h.id) + [tile.id]
		if TurnEngine.preview_march(state, "legion", "private", target.id, goals).has("path"): stops.append(tile)
		if stops.size() == 2: break
	if not check(stops.size() == 2, "No waypoint fixture"): return false
	var undo := find(view, "UndoWaypoint") as Button
	for tile: Dictionary in stops:
		click(pan_to(canvas, tile), MOUSE_BUTTON_RIGHT, true)
		await frames()
	if not check(view.get("_planning") and view.get("_waypoints") == [stops[0].id, stops[1].id] and view.get("_destination") == "" and canvas.get("draft_route").back() == stops[1].id and open(undo), "Shift+right-click did not queue two waypoints: %s / %s / %s" % [view.get("_waypoints"), stops.map(func(h): return h.id), (view.get("_order_label") as Label).text + (view.get("_order_detail") as Label).text]): return false
	key(KEY_BACKSPACE)
	await frames()
	if not check(view.get("_waypoints") == [stops[0].id] and canvas.get("draft_route").back() == stops[0].id, "Backspace did not undo the last waypoint"): return false
	click(pan_to(canvas, stops[1]), MOUSE_BUTTON_RIGHT, true)
	await frames()
	var point := pan_to(canvas, target)
	click(point, MOUSE_BUTTON_RIGHT)
	await frames()
	var draft: Array = canvas.get("draft_route").duplicate()
	if not check(view.get("_destination") == target.id and draft.find(stops[0].id) < draft.find(stops[1].id) and draft.back() == target.id and canvas.get("draft_marks").back().hexId == target.id, "Waypoint draft lost its order or month marks"): return false
	# A refused waypoint leaves the whole draft in place.
	view.call("_add_waypoint", manor.id)
	await frames()
	if not check(canvas.get("draft_route") == draft and view.get("_destination") == target.id and "未加入途经点" in (view.get("_order_label") as Label).text, "Refused waypoint changed the draft"): return false
	click(point, MOUSE_BUTTON_RIGHT)
	await frames()
	var saved: Array = GameConstants.lookup(game.get("_game_state").legions, "private").get("march", [])
	if not check(not view.get("_planning") and saved == draft.slice(1), "Confirming did not save the stitched route"): return false
	click(pan_to(canvas, stops[0]), MOUSE_BUTTON_RIGHT, true)
	await frames()
	key(KEY_ESCAPE)
	await frames()
	if not check(not view.get("_planning") and GameConstants.lookup(game.get("_game_state").legions, "private").get("march", []) == saved, "Cancelling a new draft changed the confirmed order"): return false
	game.call("_dispatch_player_action", {"type": "CANCEL_MARCH", "legionId": "private"})
	await frames()
	return true


# Locating from another page offers one way back, until the player moves on or reloads.
func verify_return_view(game: Node, view: Control, canvas: Control, manor: Dictionary) -> bool:
	var back := find(view, "ReturnView") as Button
	var spots: Array = game.get("_game_state").hexes.filter(func(h): return h.explored and HexMapEngine.hex_distance(h, manor) == 3)
	view.call("focus_hex", manor.id)
	canvas.call("adjust_zoom", 0.7)
	var origin: Dictionary = canvas.call("capture_view")
	if not check(not open(back), "Return control must stay hidden before a jump"): return false
	game.call("_set_active_tab", "empire")
	await frames()
	game.call("_on_claim_location_requested", spots[0].id)
	await frames()
	game.call("_on_intel_locate", spots[1].id)
	await frames()
	if not check(open(back) and canvas.call("capture_view") != origin, "Locating did not offer a way back"): return false
	click(back.get_global_rect().get_center())
	await frames()
	if not check(canvas.call("capture_view") == origin and not open(back), "Return did not restore the first camera"): return false
	game.call("_on_intel_locate", spots[0].id)
	await frames()
	var middle := canvas.global_position + (canvas.call("world_to_screen", world(spots[0])) as Vector2)
	drag(middle, middle + Vector2(20, 10), MOUSE_BUTTON_RIGHT)
	await frames()
	if not check(open(back), "A small pan must keep the way back"): return false
	for i in 4: drag(middle, middle + Vector2(260, 0), MOUSE_BUTTON_RIGHT)
	await frames()
	if not check(not open(back), "Panning away must drop the way back"): return false
	game.call("_on_intel_locate", spots[0].id)
	await frames()
	game.call("_refresh_desk", true)
	await frames()
	return check(not open(back), "Loading or restarting must drop the way back")


func find_route_target(state: Dictionary, view: Control, kind: String, id: String, min_distance: int = 3, exclude_id: String = "") -> Dictionary:
	var unit: Dictionary = MARCH.unit(state, kind, id)
	if unit.is_empty(): return {}
	var origin: Dictionary = HexMapEngine.find_hex(state.hexes, str(unit.hexId))
	if origin.is_empty(): return {}
	for tile_var in state.hexes:
		var tile: Dictionary = tile_var
		if str(tile.id) == str(origin.id) or str(tile.id) == exclude_id: continue
		if HexMapEngine.hex_distance(origin, tile) < min_distance: continue
		if not TurnEngine.preview_march(state, kind, id, str(tile.id)).has("path"): continue
		if bool(view.call("_needs_route", unit, tile)): return tile
	return {}


func find_unreachable_target(state: Dictionary, view: Control, kind: String, id: String) -> Dictionary:
	var unit: Dictionary = MARCH.unit(state, kind, id)
	var origin: Dictionary = HexMapEngine.find_hex(state.hexes, str(unit.hexId))
	for tile_var in state.hexes:
		var tile: Dictionary = tile_var
		if str(tile.id) == str(origin.id): continue
		if HexMapEngine.hex_distance(origin, tile) < 2: continue
		if not TurnEngine.preview_march(state, kind, id, str(tile.id)).has("error"): continue
		if bool(view.call("_needs_route", unit, tile)): return tile
	return {}


func find_visible_other_tile(state: Dictionary, near_tile: Dictionary, origin_id: String) -> Dictionary:
	# Pick a neighbor of the centered preview target so it stays on screen without moving the camera.
	for id in HexMapEngine.get_neighbor_ids(int(near_tile.q), int(near_tile.r)):
		var tile: Dictionary = GameConstants.lookup(state.hexes, id)
		if tile.is_empty() or str(tile.id) == str(near_tile.id) or str(tile.id) == origin_id: continue
		if str(tile.terrain) == "ocean": continue
		return tile
	return {}


func has_toast(game: Node, text: String) -> bool:
	var stack: Node = game.get("_toast_stack")
	if stack == null: return false
	for child in stack.get_children():
		if child.has_meta("msg") and str(child.get_meta("msg")) == text: return true
	return false


func focus_tile(view: Control, canvas: Control, tile: Dictionary) -> Vector2:
	view.call("focus_hex", str(tile.id))
	return canvas.global_position + (canvas.call("world_to_screen", world(tile)) as Vector2)


# Moves only the camera, so an open draft survives.
func pan_to(canvas: Control, tile: Dictionary) -> Vector2:
	canvas.call("center_on_hex", tile)
	return canvas.global_position + (canvas.call("world_to_screen", world(tile)) as Vector2)


func world(h: Dictionary) -> Vector2:
	return Vector2(32.0 * sqrt(3.0) * (float(h.q) + float(h.r) * 0.5), float(h.r) * 48.0)


func key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	root.push_input(e, true)


func click(p: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT, shift := false) -> void:
	var move := InputEventMouseMotion.new()
	move.position = p
	move.global_position = p
	root.push_input(move, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = p
		e.global_position = p
		e.button_index = button
		e.shift_pressed = shift
		e.pressed = down
		root.push_input(e, true)


func drag(from: Vector2, to: Vector2, button: MouseButton) -> void:
	var move := InputEventMouseMotion.new()
	move.position = from
	move.global_position = from
	root.push_input(move, true)
	var down := InputEventMouseButton.new()
	down.position = from
	down.global_position = from
	down.button_index = button
	down.pressed = true
	root.push_input(down, true)
	var motion := InputEventMouseMotion.new()
	motion.position = to
	motion.global_position = to
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	root.push_input(motion, true)
	var up := InputEventMouseButton.new()
	up.position = to
	up.global_position = to
	up.button_index = button
	up.pressed = false
	root.push_input(up, true)


func find(node: Node, n: String) -> Node:
	return node.find_child(n, true, false)


func open(node: Node) -> bool:
	return is_instance_valid(node) and (node as Control).is_visible_in_tree()


func frames(n: int = 8) -> void:
	for i in n: await process_frame


func check(ok: bool, why: String) -> bool:
	if not ok:
		push_error(why)
		quit(1)
	return ok
