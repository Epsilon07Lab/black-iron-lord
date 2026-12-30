extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not check("black-iron-regional-test-" in ProjectSettings.globalize_path("user://"), "Use a fresh isolated APPDATA directory for the regional and unit UI test."): return
	var scene := load("res://scenes/main.tscn") as PackedScene
	if not check(scene != null, "Could not load the game scene"): return
	var game := scene.instantiate()
	if not check(game.get_script() != null, "Could not load the game script"):
		game.free()
		return
	root.add_child(game)
	# The scene applies display preferences on ready. Set the target size afterwards.
	root.position = Vector2i(-30000, -30000)
	root.size = Vector2i(2048, 1152)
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
	var state: Variant = game.get("_game_state")
	var view: Control = game.get("_hex_map_view")
	if not check(state is Dictionary and view.is_visible_in_tree(), "Campaign did not launch"): return
	if not check(root.size == Vector2i(2048, 1152), "Expected the 2048×1152 reference viewport, got %s" % str(root.size)): return
	var canvas: Control = view.get("_canvas")
	var manor: Dictionary = HexMapEngine.find_hex(state.hexes, str(state.districts[0].hexId))
	var focus: Rect2 = canvas.call("focus_rect")
	var zoom := float(canvas.get("zoom_level"))
	var wide := focus.size.x / (zoom * 31.0 * sqrt(3.0))
	if not check(absf(wide - 7.55) < 0.06 and zoom > 2.45, "Unexpected regional framing: %.3f tiles at %.3f zoom" % [wide, zoom]): return
	if not check((canvas.call("world_to_screen", world(manor)) as Vector2).distance_to(focus.get_center()) < 1.0, "Manor not centered"): return
	var tiles: Array = canvas.get("world_hexes")
	if not check(tiles.size() == state.hexes.size() and tiles.any(func(h): return not focus.has_point(canvas.call("world_to_screen", world(h)))), "Close-up must retain the entire board beyond the viewport"): return
	if not OS.get_environment("BLACK_IRON_REGIONAL_ART").is_empty():
		await create_timer(4.0).timeout
	if not shot("黑铁领主_本国近景.png"): return
	key(KEY_PAGEUP)
	await create_timer(0.20).timeout
	if not check(float(canvas.get("zoom_level")) > zoom, "Regional zoom hit cap"): return
	key(KEY_PAGEDOWN)
	await create_timer(0.20).timeout
	if not check(is_equal_approx(float(canvas.get("zoom_level")), zoom), "PgDn failed"): return
	key(KEY_PAGEUP)
	key(KEY_HOME)
	if not check(is_equal_approx(float(canvas.get("zoom_level")), zoom), "Home failed"): return
	var cursor := focus.get_center() + Vector2(150, -80)
	var under_mouse: Vector2 = canvas.call("screen_to_world", cursor)
	wheel(canvas.global_position + cursor, MOUSE_BUTTON_WHEEL_DOWN)
	await create_timer(0.20).timeout
	if not check(float(canvas.get("zoom_level")) < zoom and (canvas.call("world_to_screen", under_mouse) as Vector2).distance_to(cursor) < 0.1, "Wheel did not zoom around the cursor"): return
	for i in 40: wheel(canvas.global_position + cursor, MOUSE_BUTTON_WHEEL_DOWN)
	await create_timer(0.20).timeout
	await frames()
	var radius := int(state.get("worldRadius", 0))
	var outline: PackedVector2Array = canvas.call("_world_board_outline")
	focus = canvas.call("focus_rect")
	if not check(radius > 0 and tiles.size() == 1 + 3 * radius * (radius + 1) and world_fit(canvas), "Invalid hex world radius, tile count, or framing"): return
	if not check(outline.size() == 6 and (canvas.call("world_to_screen", Vector2.ZERO) as Vector2).distance_to(focus.get_center()) < 0.1, "World outline is not a centered hexagon"): return
	for corner in outline:
		if not check(focus.grow(0.5).has_point(corner), "World outline clipped at %s (focus %s, radius %d)" % [str(corner), str(focus), radius]): return
	var edges := 0
	var edge_tile: Dictionary = {}
	var seen: Dictionary = {}
	for tile: Dictionary in tiles:
		var q := int(tile.q)
		var r := int(tile.r)
		var distance := maxi(absi(q), maxi(absi(r), absi(q + r)))
		if not check(distance <= radius and not seen.has(Vector2i(q, r)), "World includes a square corner or duplicate"): return
		seen[Vector2i(q,r)] = true
		if not check(canvas.call("_pick_hex_at", canvas.call("world_to_screen", world(tile))) == tile.id, "Unpickable tile " + str(tile.id)): return
		if distance == radius:
			edges += 1
			if q == radius and r == 0: edge_tile = tile
	if not check(edges == 6 * radius and not edge_tile.is_empty(), "Hex perimeter is incomplete"): return
	if not shot("黑铁领主_六边形世界地图.png"): return
	click(canvas.global_position + (canvas.call("world_to_screen", world(edge_tile)) as Vector2))
	await frames()
	if not check(view.get("_selected_hex_id") == str(edge_tile.id), "Could not select outermost tile"): return
	if not check(world_fit(canvas), "Selecting a distant tile moved the camera"): return
	view.call("_set_map_layer", "terrain")
	await frames()
	if not check(canvas.get("layer_mode") == "terrain" and world_fit(canvas), "Changing layers moved the camera"): return
	view.call("_set_map_layer", "political")
	var hud: CampaignHud = game.get("_hud")
	if not check(hud.drawer.visible and hud.details.visible, "Tile did not open its detail card"): return
	click(hud.find_child("CloseInspector", true, false).get_global_rect().get_center())
	await frames()
	var edge_pos: Vector2 = canvas.call("world_to_screen", world(edge_tile))
	for i in 40: wheel(canvas.global_position + edge_pos, MOUSE_BUTTON_WHEEL_UP)
	await create_timer(0.20).timeout
	var cap := float(canvas.get("zoom_level"))
	wheel(canvas.global_position + edge_pos, MOUSE_BUTTON_WHEEL_UP)
	await create_timer(0.20).timeout
	if not check(cap > zoom and is_equal_approx(cap, float(canvas.get("zoom_level"))) and (canvas.call("world_to_screen", world(edge_tile)) as Vector2).distance_to(edge_pos) < 0.1, "Zooming into outer tile lost the cursor or failed to cap"): return
	key(KEY_HOME)
	if not check(is_equal_approx(zoom, float(canvas.get("zoom_level"))) and (canvas.call("world_to_screen", world(manor)) as Vector2).distance_to(focus.get_center()) < 1.0, "Home did not return from the outer edge to the manor"): return
	# A save without worldRadius still has to fit, without drawing a hexagonal frame.
	canvas.set("world_board_radius", 0)
	for i in 40: key(KEY_PAGEDOWN)
	await create_timer(0.20).timeout
	if not check((canvas.call("_world_board_outline") as PackedVector2Array).is_empty() and world_fit(canvas), "Legacy board framing failed"): return
	canvas.set("world_board_radius", radius)
	print("Hex world radius %d, %d tiles, %d perimeter tiles; six unclipped outline corners and legacy fallback passed." % [radius, tiles.size(), edges])
	root.size = Vector2i(1600, 570)
	await frames()
	if not check(world_fit(canvas), "Resizing clipped the world overview"): return
	key(KEY_HOME)
	focus = canvas.call("focus_rect")
	var short := focus.size.y / (float(canvas.get("zoom_level")) * 62.0)
	if not check(short >= 2.29, "Short viewport vertical floor missing: %.3f" % short): return
	root.size = Vector2i(2048, 1152)
	await frames()
	key(KEY_HOME)
	# 通过右下部队栏打开完整编队，再从同一浮窗切回详情。
	await create_timer(0.3).timeout
	click(hud.find_child("OpenRoster", true, false).get_global_rect().get_center())
	await create_timer(0.25).timeout
	var roster: Control = hud.armies
	var infantry := find(roster, "UnitCount_light_infantry") as Button
	var archer := find(roster, "UnitCount_archer") as Button
	if not check(open(infantry) and open(archer), "Unit count buttons not visible"): return
	click(infantry.get_global_rect().get_center())
	await frames()
	var popup := find(view, "UnitReferencePopup")
	if not check(valid_reference(popup), "Infantry click did not open its unit reference"): return
	var portrait := find(popup, "UnitReferencePortrait") as TextureRect
	if not check(portrait.custom_minimum_size.y <= IronTheme.px(82) and portrait.custom_minimum_size.y <= root.size.y * 0.11 + 1, "Unit portrait scaled twice"): return
	var infantry_name := (find(popup, "UnitReferenceName") as Label).text
	if not shot("黑铁领主_兵种图鉴.png"): return
	var close := find(popup, "UnitReferenceClose") as Button
	if not check(open(close), "Reference lacks close button"): return
	click(close.get_global_rect().get_center())
	await frames()
	if not check(not open(find(view, "UnitReferencePopup")), "Close button failed"): return
	click(archer.get_global_rect().get_center())
	await frames()
	popup = find(view, "UnitReferencePopup")
	if not check(valid_reference(popup) and (find(popup, "UnitReferenceName") as Label).text != infantry_name, "Archer click did not open a distinct reference"): return
	key(KEY_ESCAPE)
	await frames()
	if not check(not open(find(view, "UnitReferencePopup")), "Esc failed"): return
	click(archer.get_global_rect().get_center())
	await frames()
	if not check(open(find(view, "UnitReferencePopup")), "Archer reference could not reopen"): return
	click(Vector2(22, 20))
	await frames()
	if not check(not open(find(view, "UnitReferencePopup")), "Outside click failed"): return
	click(hud.find_child("SwitchInspector", true, false).get_global_rect().get_center())
	await frames()
	var recruit := find(game, "RecruitColonists") as Button
	if not check(open(recruit) and not recruit.disabled, "Missing recruit action on home tile"): return
	click(recruit.get_global_rect().get_center())
	await frames()
	var locate := find(view, "LocateColonists") as Button
	if not check(open(locate) and view.get("_colonists_active") and game.get("_game_state").colonists.people == 30, "New expedition must be selected"): return
	key(KEY_ESCAPE)
	await frames()
	if not check(not view.get("_colonists_active"), "Esc did not release the colonists"): return
	click(locate.get_global_rect().get_center())
	await frames()
	var target: Dictionary = {}
	for id in canvas.get("colonist_steps"):
		var tile: Dictionary = canvas.get("hex_by_id")[id]
		if not canvas.get("colonist_steps")[id].has("error") and tile.ownerId == null and tile.terrain != "ocean":
			target = tile
			break
	if not check(not target.is_empty(), "Expected a reachable empty site next to the manor"): return
	var dest: Vector2 = canvas.global_position + canvas.call("world_to_screen", world(target))
	# A route preview must leave real population and movement untouched until confirmed.
	var plan := find(view, "PlanMarch") as Button
	if not check(open(plan), "Missing planning button on selected team"): return
	click(plan.get_global_rect().get_center())
	await frames()
	click(dest)
	await frames()
	var accept := find(view, "ConfirmMarch") as Button
	if not check(open(accept) and canvas.get("draft_route") == [manor.id, target.id] and game.get("_game_state").colonists.people == 30, "Preview must not spend colonists"): return
	key(KEY_ESCAPE)
	await frames()
	if not check(not open(accept) and canvas.get("draft_route").is_empty(), "Esc did not dismiss the preview"): return
	click(dest, MOUSE_BUTTON_RIGHT)
	await frames()
	var found := find(game, "FoundColony") as Button
	if not check(open(found) and game.get("_game_state").colonists.people == 28 and view.get("_selected_hex_id") == target.id, "Move did not switch to the correct settlement controls"): return
	if not shot("黑铁领主_殖民队.png"): return
	# Plan from an exhausted unit, then stop before the next month to build here.
	focus = canvas.call("focus_rect")
	for n in 8: wheel(canvas.global_position + focus.get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	await frames()
	var remote: Dictionary = {}
	for tile: Dictionary in tiles:
		if HexMapEngine.hex_distance(tile, target) != 4 or tile.terrain == "ocean" or tile.ownerId != null: continue
		var point: Vector2 = canvas.call("world_to_screen", world(tile))
		if not focus.grow(-100).has_point(point) or point.y < focus.get_center().y: continue
		var preview := TurnEngine.preview_march(game.get("_game_state"), "colonists", "colonists", tile.id)
		if preview.has("path"):
			remote = tile
			break
	if not check(not remote.is_empty(), "Missing distant site for preview"): return
	click(canvas.global_position + (canvas.call("world_to_screen", world(remote)) as Vector2), MOUSE_BUTTON_RIGHT)
	await frames()
	if not check(open(accept) and canvas.get("draft_route").back() == remote.id and "余" in view.get("_order_detail").text, "Long range order lacks destination or losses"): return
	if not shot("黑铁领主_行军路线.png"): return
	click(accept.get_global_rect().get_center())
	await frames()
	var stop := find(view, "CloseOrder") as Button
	if not check(open(stop) and stop.text == "停止行军" and game.get("_game_state").colonists.march.back() == remote.id, "Route was not queued"): return
	click(plan.get_global_rect().get_center())
	await frames()
	click(canvas.global_position + (canvas.call("world_to_screen", world(manor)) as Vector2))
	await frames()
	if not check(open(accept) and game.get("_game_state").colonists.march.back() == remote.id, "Changing a draft must preserve the current order"): return
	click(accept.get_global_rect().get_center())
	await frames()
	if not check(game.get("_game_state").colonists.march == [manor.id], "New route failed to replace the old one"): return
	click(stop.get_global_rect().get_center())
	await frames()
	if not check(not game.get("_game_state").colonists.has("march") and game.get("_game_state").colonists.people == 28, "Cancel failed"): return
	found = find(game, "FoundColony") as Button
	click(found.get_global_rect().get_center())
	await frames()
	var site: Dictionary = canvas.get("hex_by_id")[target.id]
	if not check(not game.get("_game_state").has("colonists") and site.ownerId == null and site.outpost.monthsLeft == 3 and locate.text.contains("余3月"), "Settlement was not staged on the selected tile"): return
	for month in 3:
		var current: Dictionary = game.get("_game_state")
		if current.pendingEvent != null:
			for choice in current.pendingEvent.choices:
				var resolve := {"type":"RESOLVE_EVENT", "choiceId":choice.id}
				if TurnEngine.dispatch_action(current, resolve).ok:
					game.call("_dispatch_player_action", resolve)
					break
		game.call("_dispatch_player_action", {"type":"END_MONTH"})
		await frames()
		site = canvas.get("hex_by_id")[target.id]
		if month < 2 and not check(site.ownerId == null and site.outpost.monthsLeft == 2 - month, "Colony countdown was incorrect"): return
	if not check(site.ownerId == "player" and site.get("colony") == "land" and not open(locate), "Settlement did not finish on month three"): return
	print("Colonist recruitment, selection, movement, attrition and outpost controls passed.")
	if not await verify_orders(game, view, canvas, state.duplicate(true)): return
	print("Regional %.2f hexes across; short height %.2f hexes; world fit/cap; two unit references and three dismissals passed." % [wide, short])
	game.queue_free()
	await create_timer(0.5).timeout
	quit(0)

func verify_orders(game: Node, view: Control, canvas: Control, state: Dictionary) -> bool:
	# Verify the real map commands on a short, initially clear road.
	root.size = Vector2i(1360, 860)
	var home: Dictionary = GameConstants.lookup(state.hexes, state.districts[0].hexId)
	var scout_hex: Dictionary = GameConstants.lookup(state.hexes, state.districts[1].hexId)
	var goal: Dictionary = {}
	for id in HexMapEngine.get_neighbor_ids(scout_hex.q, scout_hex.r):
		var h := GameConstants.lookup(state.hexes, id)
		if h.get("ownerId") == null and h.get("terrain") == "plains":
			goal = h
			break
	if not check(not goal.is_empty(), "Expected a frontier tile for the interruption fixture"): return false
	goal.garrisonPower = 0
	state.scouts.append({"id":"test-scout", "name":"斥候", "hexId":scout_hex.id, "movesLeft":0,
		"mobility":6, "restMonthsLeft":0, "visionRadius":3, "upkeepGold":1})
	var army := GameConstants.lookup(state.legions, "private")
	army.movesLeft = 0
	army.domesticMovesLeft = 0
	army.roadMovesLeft = 0
	game.set("_game_state", state)
	game.call("_refresh_desk", true)
	await frames()
	if not OS.get_environment("BLACK_IRON_REGIONAL_ART").is_empty():
		await create_timer(4.0).timeout
	for origin: Dictionary in [home, scout_hex]:
		view.call("focus_hex", origin.id)
		await frames()
		click(canvas.global_position + canvas.call("world_to_screen", world(origin)))
		await frames()
		var plan := find(view, "PlanMarch") as Button
		if not check(open(plan), "Missing plan action for " + origin.name): return false
		click(plan.get_global_rect().get_center())
		await frames()
		click(canvas.global_position + canvas.call("world_to_screen", world(goal)))
		await frames()
		var confirm := find(view, "ConfirmMarch") as Button
		if not check(open(confirm), "Unable to plan for " + origin.name): return false
		click(confirm.get_global_rect().get_center())
		await frames()
	state = game.get("_game_state")
	if not check(state.scouts[0].has("march") and GameConstants.lookup(state.legions, "private").has("march"), "Missing queued orders"): return false
	GameConstants.lookup(state.hexes, goal.id).garrisonPower = 100
	game.call("_dispatch_player_action", {"type":"END_MONTH"})
	await frames()
	state = game.get("_game_state")
	var messages: Array = state.chronicles[0].ledger.get("marchNotices", [])
	var warned: bool = game.get("_toast_stack").get_children().any(func(c): return "行军中止" in c.get_meta("msg", ""))
	if not check(warned and messages.size() == 2 and state.scouts[0].hexId == scout_hex.id and not state.scouts[0].has("march") and not GameConstants.lookup(state.legions, "private").has("march"), "Blocked routes must stop and notify the player"): return false
	state.pendingEvent = null
	game.get("_modals").hide_event()
	game.call("_open_journal", "history")
	await frames()
	var history: Array = game.get("_journal").find_children("*", "Label", true, false)
	if not check(history.any(func(label): return "行军中止" in label.text), "Missing march interruption in chronicle"): return false
	if not shot("黑铁领主_行军中止.png"): return false
	game.get("_modals").hide_council()
	GameConstants.lookup(state.hexes, state.commerce.posts["caravan-0"].hexId).explored = true
	state.commerce.used[home.id] = 20
	view.emit_signal("open_market", "caravan-0")
	await frames()
	var locate := find(game, "LocateTradeBlock") as Button
	if not check(open(locate), "Market lacks the trade blockage link"): return false
	click(locate.get_global_rect().get_center())
	await frames()
	if not check(open(view) and canvas.get("trade_block") == home.id and view.get("_selected_hex_id") == home.id and "运力" in view.get("_order_detail").text, "Trade diagnosis did not locate the blocked hex"): return false
	if OS.get_environment("BLACK_IRON_REGIONAL_ART") != "": await create_timer(5.0).timeout
	if not shot("黑铁领主_商路断点.png"): return false
	key(KEY_ESCAPE)
	print("Army and scout map orders, blocked marches, toast and market-to-map navigation passed.")
	return check(canvas.get("trade_block") == "", "Trade marker did not dismiss")

func world(h: Dictionary) -> Vector2:
	return Vector2(32.0 * sqrt(3.0) * (float(h.q) + float(h.r) * 0.5), float(h.r) * 48.0)

func world_fit(canvas: Control) -> bool:
	var tiles: Array = canvas.get("world_hexes")
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for h: Dictionary in tiles:
		low = low.min(world(h))
		high = high.max(world(h))
	var span := (high - low + Vector2.ONE * 102.4).max(Vector2.ONE * 100.0)
	var f: Rect2 = canvas.call("focus_rect")
	var fit := minf(f.size.x / span.x, f.size.y / span.y)
	return absf(fit - float(canvas.get("zoom_level"))) < 0.001 and (canvas.call("world_to_screen", (low + high) * 0.5) as Vector2).distance_to(f.get_center()) < 0.1

func wheel(p: Vector2, direction: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.position = p
	event.global_position = p
	event.button_index = direction
	for down in [true, false]:
		event.pressed = down
		root.push_input(event, true)

func find(node: Node, n: String) -> Node:
	return node.find_child(n, true, false)

func open(node: Node) -> bool:
	return is_instance_valid(node) and (node as Control).is_visible_in_tree()

func valid_reference(node: Node) -> bool:
	if not open(node): return false
	var portrait := find(node, "UnitReferencePortrait") as TextureRect
	if portrait == null or portrait.texture == null or not portrait.is_visible_in_tree(): return false
	var heading := find(node, "UnitReferenceName") as Label
	var role := find(node, "UnitReferenceRole") as Label
	var stats := find(node, "UnitReferenceStats")
	return heading != null and not heading.text.is_empty() and role != null and not role.text.is_empty() and stats != null and not stats.find_children("*", "Label", true, false).is_empty()

func key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	root.push_input(e, true)

func click(p: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var move := InputEventMouseMotion.new()
	move.position = p
	move.global_position = p
	root.push_input(move, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = p
		e.global_position = p
		e.button_index = button
		e.pressed = down
		root.push_input(e, true)

func frames(n: int = 8) -> void:
	for i in n: await process_frame

func shot(name: String) -> bool:
	var path := OS.get_environment("BLACK_IRON_REGIONAL_ART")
	if path.is_empty(): return true
	RenderingServer.force_draw()
	var image := root.get_texture().get_image()
	return check(image != null and not image.is_empty() and image.save_png(path.path_join(name)) == OK, "Could not save " + name)

func check(ok: bool, why: String) -> bool:
	if not ok:
		push_error(why)
		quit(1)
	return ok
