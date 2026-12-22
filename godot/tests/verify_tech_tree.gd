extends SceneTree

# 科技树界面：布局、搜索、跳转、选中路线与开始研究。用真实鼠标点击驱动。

const C = preload("res://scripts/engine/constants.gd")
const Tech = preload("res://scripts/engine/tech.gd")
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
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	root.push_input(move)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = at
		event.global_position = at
		root.push_input(event)
		await process_frame
	await _settle()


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
	if not "black-iron-tech-tree-" in ProjectSettings.globalize_path("user://"):
		push_error("Set APPDATA to an isolated black-iron-tech-tree-* directory")
		quit(1)
		return
	var game: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	root.size = Vector2i(1360, 860)
	await _settle()
	game.call("_on_start_game", {"race":"human","seed":75,"worldSize":"small","manorName":"星河","lordName":"山岚","registerHeir":true,"heirName":"新月"})
	await _settle()
	game.get("_tutorial_guide").call("hide")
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

	_check(not game.get("_right_slide_slot").visible, "automatic right sidebar leaves space for the tree")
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
		_check(game.get("_right_slide_slot").visible == (resolution.x == 1920), "automatic sidebar at %s" % resolution)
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
	_check(game.get("_right_slide_slot").visible, "leaving research restores the sidebar")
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
	_check(TechPanel.search("重炮", "human") == ["siege_shell"] and TechPanel.search("  ", "human").is_empty(), "search by unit")
	_check(TechPanel.search("排枪", "elf")[0] == "volley_fire" and TechPanel.search("研究院", "human").has("academia"), "search by name and building")
