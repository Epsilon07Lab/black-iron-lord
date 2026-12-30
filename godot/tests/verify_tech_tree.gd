extends SceneTree

# 科技树界面：布局、搜索、跳转、选中路线与开始研究。用真实鼠标点击驱动。

const C = preload("res://scripts/engine/constants.gd")
const Tech = preload("res://scripts/engine/tech.gd")
const Art = preload("res://scripts/ui/court_art.gd")
var _failed := 0


func _initialize() -> void:
	call_deferred("_test")


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed += 1
		push_error("tech tree: " + label)


func _settle() -> void:
	await create_timer(0.15).timeout
	await process_frame
	await process_frame


func _click(target: Control) -> void:
	if target == null:
		_check(false, "click target missing")
		return
	var parent := target.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			parent.ensure_control_visible(target)
			await _settle()
			break
		parent = parent.get_parent()
	var at := target.get_global_rect().get_center()
	_motion(at)
	for down in [true, false]:
		_button(at, MOUSE_BUTTON_LEFT, down)
		await process_frame
	await _settle()


func _motion(at: Vector2, relative := Vector2.ZERO, mask := 0) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	move.relative = relative
	move.button_mask = mask
	root.push_input(move)


func _button(at: Vector2, index: MouseButton, down: bool, shift := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = down
	event.shift_pressed = shift
	event.position = at
	event.global_position = at
	if index == MOUSE_BUTTON_LEFT and down: event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event)


func _drag(at: Vector2, delta: Vector2) -> void:
	_motion(at)
	_button(at, MOUSE_BUTTON_LEFT, true)
	await process_frame
	for i in [1, 2]:
		_motion(at + delta * i / 2.0, delta / 2.0, MOUSE_BUTTON_MASK_LEFT)
		await process_frame
	_button(at + delta, MOUSE_BUTTON_LEFT, false)
	await _settle()


func _check_pan(panel: Control, game: Control, card: Control) -> void:
	var scroll: ScrollContainer = panel.get("_scroll")
	var summary: Control = panel.get("_summary")
	var detail: Control = panel.find_child("Detail", true, false)
	var header_rect := summary.get_global_rect()
	var detail_rect := detail.get_global_rect()
	var selected: String = panel.get("_selected")
	var research: Control = card.find_child("Research", true, false)
	if research == null:
		_check(false, "missing research button for pan test")
		return
	scroll.ensure_control_visible(card)
	await _settle()
	var bounds := card.get_global_rect()
	# 从列间空白拖动，再从卡片内反向拖回。两次松手都不应切换选中项。
	var origin := Vector2i(scroll.scroll_horizontal, scroll.scroll_vertical)
	await _drag(Vector2(bounds.position.x - 10, bounds.get_center().y), Vector2(-60, -40))
	var offset := Vector2i(scroll.scroll_horizontal, scroll.scroll_vertical)
	_check(offset - origin == Vector2i(60, 40), "empty canvas follows mouse movement on both axes")
	_check(header_rect == summary.get_global_rect() and detail_rect == detail.get_global_rect(), "panning leaves summary and details fixed")
	if not is_instance_valid(card):
		_check(false, "drag unexpectedly rebuilt the tree")
		return
	await _drag(card.get_global_rect().get_center(), Vector2(60, 40))
	_check(Vector2i(scroll.scroll_horizontal, scroll.scroll_vertical) == origin and panel.get("_selected") == selected, "card drag reverses both axes without selecting")
	if not is_instance_valid(research):
		_check(false, "card drag removed the research button")
		return
	# 在按钮内部松手，确保拖动不会被识别为一次研究指令。
	var x := scroll.scroll_horizontal
	await _drag(research.get_global_rect().get_center(), Vector2(-20, 0))
	_check(scroll.scroll_horizontal > x and game.get("_game_state").tech.current == "" and panel.get("_selected") == selected, "drag from research button pans without starting research")
	var at := scroll.get_global_rect().get_center()
	_motion(at)
	x = scroll.scroll_horizontal
	for index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
		var y := scroll.scroll_vertical
		for down in [true, false]: _button(at, index, down, index == MOUSE_BUTTON_WHEEL_UP)
		await _settle()
		var moved := scroll.scroll_vertical > y if index == MOUSE_BUTTON_WHEEL_DOWN else scroll.scroll_vertical < y
		_check(moved and scroll.scroll_horizontal == x, "wheel and Shift+wheel scroll vertically only")
	var before := Vector2i(scroll.scroll_horizontal, scroll.scroll_vertical)
	for down in [true, false]: _button(at, MOUSE_BUTTON_WHEEL_RIGHT, down)
	await _settle()
	_check(Vector2i(scroll.scroll_horizontal, scroll.scroll_vertical) == before, "horizontal wheel does not pan the tree")
	# 退回原点仍算拖动，松手不能误触按钮。
	var start := research.get_global_rect().get_center()
	_motion(start)
	_button(start, MOUSE_BUTTON_LEFT, true)
	_motion(start - Vector2(18, 0), Vector2(-18, 0), MOUSE_BUTTON_MASK_LEFT)
	_motion(start, Vector2(18, 0), MOUSE_BUTTON_MASK_LEFT)
	_button(start, MOUSE_BUTTON_LEFT, false)
	await _settle()
	_check(game.get("_game_state").tech.current.is_empty(), "dragging back to the press point does not start research")
	# 半露在右边的卡片不能在按下时抢先滚到焦点。
	var view := scroll.get_global_rect()
	var tiles: Dictionary = panel.find_child("Tree", true, false).get("cards")
	# 不依赖某一页恰好有几列。在视口右侧留出 100 像素卡片，并保留拖动空间。
	var bar := scroll.get_h_scroll_bar()
	for candidate: Control in tiles.values():
		var pos := candidate.get_global_rect().position
		if not view.has_point(Vector2(view.get_center().x, pos.y + 30)): continue
		var edge := scroll.scroll_horizontal + roundi(pos.x - view.end.x + 100)
		if edge < 0 or edge + 18 > int(bar.max_value - bar.page): continue
		scroll.scroll_horizontal = edge
		await _settle()
		break
	var tested_edge := false
	for tile: Control in tiles.values():
		var rect := tile.get_global_rect()
		if rect.end.x <= view.end.x or view.intersection(rect).size.x < 80.0 or not view.has_point(rect.position + Vector2(40, 30)): continue
		x = scroll.scroll_horizontal
		await _drag(rect.position + Vector2(40, 30), Vector2(-18, 0))
		_check(scroll.scroll_horizontal == x + 18, "partial card does not jump into focus before panning")
		tested_edge = true
		break
	_check(tested_edge, "tested a partially visible card")
	var keyboard_target: Control = tiles.arcane_aviation
	keyboard_target.grab_focus()
	await _settle()
	_check(view.has_point(keyboard_target.get_global_rect().get_center()), "keyboard focus still scrolls to offscreen cards")


func _shot(name: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [args[0], name])


# 在模拟点击自动滚屏之前检查焦点和详情，避免点击辅助方法掩盖定位错误。
func _check_selection(panel: Control, id: String, action: String) -> void:
	var card: Control = panel.find_child("Tech_" + id, true, false)
	var scroll: ScrollContainer = panel.get("_scroll")
	var detail: Control = panel.find_child("Detail", true, false)
	var viewport := root.get_visible_rect()
	var visible := scroll.get_global_rect().intersection(viewport)
	var context := "%s at %s" % [id, root.size]
	_check(card != null and panel.get("_selected") == id and visible.has_point(card.get_global_rect().get_center()), context + " scrolls the selected card into view")
	_check(not scroll.get_global_rect().intersects(detail.get_global_rect()), context + " keeps details clear of the tree")
	for key in ["Gains", "Cost", action]:
		var field: Control = detail.find_child(key, true, false)
		_check(field != null and field.is_visible_in_tree() and viewport.encloses(field.get_global_rect()), context + " shows " + key)


func _test() -> void:
	_layouts()
	var icons := {}
	for id: String in C.TECH_DEFS:
		var picture := Art.tech(id, 24)
		_check(picture != null, "缺少科技图标 " + id)
		if picture == null: continue
		var icon := picture.texture as AtlasTexture
		picture.free()
		_check(icon != null, "科技图标未使用图集 " + id)
		if icon == null: continue
		var area := Rect2(Vector2.ZERO, icon.atlas.get_size())
		_check(icon.region.has_area() and area.encloses(icon.region), "科技图标越界 " + id)
		var key := [icon.atlas, icon.region]
		_check(not icons.has(key), "科技图标重复 " + id)
		icons[key] = id
	if not "black-iron-tech-tree-" in ProjectSettings.globalize_path("user://"):
		push_error("Set APPDATA to an isolated black-iron-tech-tree-* directory")
		quit(1)
		return
	var game: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	root.size = Vector2i(1360, 860)
	await _settle()
	game.call("_on_start_game", {"race":"human","seed":75,"worldSize":"small","manorName":"星河","lordName":"山岚","registerHeir":true,"heirName":"新月","enableTutorial":false})
	await _settle()
	var state: Dictionary = game.get("_game_state")
	state.tech.known = ["household_registry", "academia", "militia_drill", "coal_mining"]
	state.tech.progress = {"crop_rotation":12}
	state.districts[0].buildings.append({"id":"inst", "type":"institute", "level":1, "activeLevel":1, "monthsLeft":0})
	for key in state.resources: state.resources[key] = 500
	game.call("_set_active_tab", "research")
	await _settle()
	var panel: Control = game.get("_tech_panel")
	var tree: Control = panel.find_child("Tree", true, false)
	var card := func(id: String) -> Control: return panel.find_child("Tech_" + id, true, false)
	var known := func() -> Array: return game.get("_game_state").tech.known

	_check(not game.get("_hud").visible and panel.get_global_rect().end.x >= root.size.x - IronTheme.px(12), "research uses the right edge of the desk")
	_check(panel.get("_scroll").size.y > panel.size.y * 0.5, "idle research leaves space for the tree")
	await _shot("tech_social")
	# 分页与卡片
	await _click(panel.find_child("Page_production", true, false))
	_check(panel.get("_page") == "production" and card.call("blast_furnace") != null and card.call("civil_service") == null, "page switches")
	if card.call("blast_furnace") == null:
		quit(1)
		return
	for id in tree.get("cards"):
		var box: Control = tree.get("cards")[id]
		_check(box.get_combined_minimum_size().x <= box.size.x + 0.5 and box.get_child(0).get_combined_minimum_size().y <= box.size.y + 0.5, "%s fits its card" % id)
	await _shot("tech_production")
	await _check_pan(panel, game, card.call("blast_furnace"))
	# 点卡片只选中，点按钮才研究
	await _click(card.call("blast_furnace"))
	_check(panel.get("_selected") == "blast_furnace" and game.get("_game_state").tech.current == "", "card click only selects")
	await _click(card.call("blast_furnace").find_child("Research", true, false))
	_check(game.get("_game_state").tech.current == "blast_furnace", "research button starts research")
	# 跨页标签跳转
	await _click(panel.find_child("Page_military", true, false))
	panel.call("focus_tech", "siege_shell")
	await _settle()
	_check(tree.get("route") == ["cannon_casting", "crop_rotation", "horse_breeding", "light_carriage", "blast_furnace", "mechanics", "siege_shell"], "route lists every missing step")
	_check(card.call("siege_shell").get_global_rect().intersects(panel.get("_scroll").get_global_rect()), "focused card is on screen")
	_check_selection(panel, "siege_shell", "Plan")
	_check("共 7 项" in panel.find_child("Cost", true, false).text and "三级研究院" in panel.find_child("Cost", true, false).text, "detail sums the route")
	await _shot("tech_military")
	await _click(card.call("siege_shell").find_child("Abroad", true, false))
	_check(panel.get("_page") == "production" and panel.get("_selected") == "mechanics", "cross page tag jumps")
	# 搜索
	var search: LineEdit = panel.find_child("Search", true, false)
	search.grab_focus()
	search.text = "重炮"
	search.text_changed.emit("重炮")
	await _settle()
	_check(panel.get("_selected") == "siege_shell" and panel.get("_page") == "military" and search.has_focus(), "search finds siege shells and keeps typing focus")
	_check(card.call("general_staff").modulate.a < 0.5 and card.call("siege_shell").modulate.a == 1.0, "misses are dimmed")
	await _shot("tech_search")
	for id in ["black_iron_armor", "steam_power"]:
		var ship_name := "铁甲舰" if id == "black_iron_armor" else "蒸汽炮舰"
		search.text = ship_name
		search.text_changed.emit(ship_name)
		await _settle()
		_check(panel.get("_selected") == id and panel.get("_page") == "production", "search selects " + ship_name)
		await _shot("tech_" + id)
	search.text = "骑兵"
	search.text_changed.emit("骑兵")
	await _settle()
	var first: String = panel.get("_selected")
	search.text_submitted.emit("骑兵")
	await _settle()
	_check(panel.get("_hits").size() > 1 and panel.get("_selected") == panel.get("_hits")[1] and panel.get("_selected") != first, "enter goes to the next hit")
	search.text = "没有这个"
	search.text_changed.emit("没有这个")
	await _settle()
	_check(panel.get("_search_note").text == "无匹配", "no match is stated")
	search.clear()
	search.text_changed.emit("")
	search.release_focus()
	# 在另一页启动研究，不应替换已有的高炉研究。
	for id in ["trade_contracts", "conscription"]:
		panel.call("focus_tech", id)
		await _settle()
		await _click(card.call(id).find_child("Research", true, false))
	_check(Tech.active(game.get("_game_state").tech) == ["conscription", "trade_contracts", "blast_furnace"], "three disciplines remain active")
	_check(panel.get("_summary").get_child(0).get_child_count() == 3, "all research projects have summary links")
	# 当前学科有在研项，规划跨科路线，再取消目标，前置计划仍保留。
	panel.call("focus_tech", "siege_shell")
	await _settle()
	var detail := panel.find_child("Detail", true, false)
	await _click(detail.find_child("Plan", true, false))
	# 改变窗口宽度后仍有足够空间阅读和操作，窄一些的窗口可以滚动。
	for resolution in [Vector2i(1920, 1080), Vector2i(1360, 860)]:
		root.size = resolution
		await _settle()
		panel.call("focus_tech", "siege_shell")
		await _settle()
		_check_selection(panel, "siege_shell", "Cancel")
		_check(not game.get("_hud").visible and panel.get_global_rect().end.x >= root.size.x - IronTheme.px(12), "research width at %s" % resolution)
		var selected: Control = card.call("siege_shell")
		var em := IronTheme.scaled_font_size(12)
		_check(selected != null and selected.size.x >= 14 * em and selected.size.y >= 9 * em, "readable card at %s" % resolution)
		await _shot("tech_queues_1080p" if resolution.x == 1920 else "tech_queues")
	var queued := panel.find_child("Queue_siege_shell", true, false)
	_check(queued != null and Tech.planned(game.get("_game_state").tech,"mechanics"), "planning fills both discipline queues")
	if queued != null:
		await _click(queued)
		await _click(detail.find_child("Cancel", true, false))
		_check(not Tech.planned(game.get("_game_state").tech,"siege_shell") and Tech.planned(game.get("_game_state").tech,"light_carriage"), "removing a queued target keeps prerequisites")
	# 兵种与建筑的锁定提示跳转
	game.get("_military_panel").set("_show_locked_units", true)
	game.call("_set_active_tab", "military")
	await _settle()
	await _shot("tech_from_military")
	_check(not game.get("_hud").visible and game.get("_military_panel").get_global_rect().end.x >= root.size.x - IronTheme.px(12), "military page retains the full workspace")
	var link: Control = game.get("_military_panel").find_child("LockedTechs", true, false)
	if link == null:
		var legion: String = game.get("_game_state").legions[0].id
		game.get("_military_panel").get("_expanded_legions")[legion] = true
		game.call("_refresh_desk", false)
		await _settle()
		link = game.get("_military_panel").find_child("LockedTechs", true, false)
	_check(link != null and link.find_child("Tech_volley_fire", true, false) != null, "locked units name their tech")
	if link != null: link.find_child("Tech_volley_fire", true, false).pressed.emit()
	await _settle()
	_check(game.get("_active_tab") == "research" and panel.get("_selected") == "volley_fire", "unit lock opens the tech")
	game.get("_territory_panel").set("_show_locked", true)
	game.call("_set_active_tab", "territory")
	await _settle()
	var territory: Control = game.get("_territory_panel")
	for kind in ["farm", "lumber_camp"]:
		await _click(territory.find_child("Build_" + kind, true, false))
	var current: Dictionary = game.get("_game_state")
	_check(current.constructionPower == 2 and current.districts[0].buildings.size() == 5, "two projects in the same district")
	_check(territory.find_child("Build_barracks", true, false).disabled and not territory.find_child("Build_quarry", true, false).disabled, "remaining construction power gates blueprints")
	_check(territory.find_child("Upgrade_" + current.districts[0].buildings[-1].id, true, false) == null and territory.find_child("Upgrade_housing", true, false) != null, "only completed buildings offer upgrades")
	await _shot("construction")
	var building: Control = game.get("_territory_panel").find_child("Tech_mechanics", true, false)
	_check(building != null, "locked buildings name their tech")
	if building != null: building.pressed.emit()
	await _settle()
	_check(game.get("_active_tab") == "research" and panel.get("_selected") == "mechanics", "building lock opens the tech")
	# 已掌握、窄窗与大字号
	panel.call("focus_tech", "academia")
	await _settle()
	_check(known.call().has("academia") and panel.find_child("Detail", true, false).find_child("Cost", true, false) == null, "known tech shows no cost")
	root.size = Vector2i(900, 700)
	IronTheme.set_font_size_preset("large")
	game.call("_refresh_desk", false)
	await _settle()
	panel.call("focus_tech", "arcane_aviation")
	await _settle()
	_check(card.call("arcane_aviation").get_global_rect().intersects(panel.get("_scroll").get_global_rect()), "narrow window scrolls to the card")
	for id in tree.get("cards"):
		var box: Control = tree.get("cards")[id]
		_check(box.get_child(0).get_combined_minimum_size().y <= box.size.y + 0.5, "%s fits with large text" % id)
	_check_selection(panel, "arcane_aviation", "Plan")
	await _shot("tech_narrow")
	# 窄窗下从队列跳到科技，再用下方的前置链接返回最初的在研项。
	await _click(panel.find_child("Queue_mechanics", true, false))
	_check_selection(panel, "mechanics", "Cancel")
	await _click(detail.find_child("Link_blast_furnace", true, false))
	_check_selection(panel, "blast_furnace", "Cancel")
	IronTheme.set_font_size_preset("normal")
	game.queue_free()
	await _settle()
	print("Tech tree UI: %d failures" % _failed)
	quit(1 if _failed else 0)


func _layouts() -> void:
	for race in ["human", "elf", "giant", "undead"]:
		var placed := 0
		for page in C.TECH_PAGES:
			var plan := TechPanel.layout(page, race)
			placed += plan.cells.size()
			var used := {}
			for id in plan.cells:
				_check(not used.has(plan.cells[id]) and plan.cells[id].x < plan.columns, "%s %s has its own cell" % [race, id])
				used[plan.cells[id]] = true
				_check(plan.rows[plan.cells[id].y] == int(C.TECH_DEFS[id].tier), "%s sits in its tier" % id)
			for edge in plan.edges:
				var a: Vector2i = plan.cells[edge[0]]
				var b: Vector2i = plan.cells[edge[1]]
				_check(a.y < b.y, "%s is above %s" % edge)
				_check(TechPanel._lane_free(plan.cells, a.x, a.y, b.y) or TechPanel._lane_free(plan.cells, b.x, a.y, b.y), "%s to %s avoids cards" % edge)
			_check(TechPanel.layout(page, race) == plan, "layout is stable")
		_check(placed == Tech.ids_for(race).size(), "%s shows every tech" % race)
	_check(TechPanel.search("铁甲舰", "giant") == ["black_iron_armor"] and TechPanel.search("蒸汽炮舰", "elf") == ["steam_power"], "search industrial warships")
	_check(TechPanel.search("重炮", "human") == ["siege_shell"] and TechPanel.search("  ", "human").is_empty(), "search by unit")
	_check(TechPanel.search("排枪", "elf")[0] == "volley_fire" and TechPanel.search("研究院", "human").has("academia"), "search by name and building")
