extends SceneTree

# 用隔离的 APPDATA 运行。走新手预设的真实战役，从点击教学目标到首次晋升。
var game: Control
var guide: TutorialGuide
var modals: GameModals
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _settle() -> void:
	await process_frame
	await process_frame
	await process_frame
	await process_frame


func _check(ok: bool, label: String) -> bool:
	if not ok:
		errors += 1
		push_error(label)
		quit(1)
	return ok


func _capture(label: String) -> void:
	await _settle()
	if "--shots" not in OS.get_cmdline_user_args(): return
	RenderingServer.force_draw()
	var image := root.get_texture().get_image()
	_check(image != null and image.save_png("user://" + label + ".png") == OK, "截图失败 " + label)


func _click(node: Control) -> void:
	if not _check(node != null and node.is_visible_in_tree(), "缺少可见控件 " + guide.current_step()): return
	await _at(node.get_global_rect().get_center())


func _at(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	root.push_input(move, true)
	await process_frame
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = button
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await _settle()


func _target() -> void:
	await _settle()
	var rect := guide._target_rect()
	if not _check(rect.has_area() and not rect.intersects(guide.overlay_rect()), "目标被挡住或不存在 " + guide.current_step() + str(rect)): return
	await _at(rect.get_center())


func _button(text: String) -> Button:
	for b: Button in game.find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree(): return b
	return null


func _next() -> void:
	if not _check(guide._next.text == "下一步", "目标未达成 " + guide.current_step()): return
	await _click(guide._next)


func _month() -> void:
	var state: Dictionary = game.get("_game_state")
	await _click((game.get("_top_bar") as TopBar).get_end_month_button())
	var confirm := _button("确认推进下月 ▶")
	if confirm != null: await _click(confirm)
	var after: Dictionary = game.get("_game_state")
	if not _check(after.turn == state.turn + 1, "未推进月份"): return
	if after.pendingEvent:
		for choice: Dictionary in after.pendingEvent.choices:
			if choice.outcome.get("assassinationRisk", false): continue
			if TurnEngine.dispatch_action(after, {"type":"RESOLVE_EVENT", "choiceId":choice.id}).ok:
				modals.event_choice_selected.emit(choice.id)
				await _settle()
				break


func _manual() -> void:
	var before: Dictionary = game.get("_game_state").duplicate(true)
	await _click(game.find_child("Inspect_gold", true, false))
	await _capture("12-gold")
	await _click(_button("财政与人口"))
	var territory: TerritoryPanel = game.get("_territory_panel")
	if not _check(territory.visible and territory.manual_topic() == "budget", "国库未打开财税页"): return
	await _capture("13-budget")
	await _click(game.find_child("Handbook", true, false))
	var desk: CouncilDesk = game.find_child("CouncilDesk", true, false)
	if not _check(desk != null and desk._selected == "budget", "手册未识别财税页"): return
	var search := desk._search
	search.text = "并不存在的手册条目"
	search.text_changed.emit(search.text)
	await _settle()
	if not _check(_button("重置筛选") != null, "空搜索应允许重置"): return
	await _click(_button("重置筛选"))
	search.text = "研究院"
	search.text_changed.emit(search.text)
	await _settle()
	await _click(desk.find_child("Entry_building_institute", true, false))
	await _capture("14-search")
	await _click(desk.find_child("OpenEntry", true, false))
	if not _check(territory.find_child("Blueprint_institute", true, false) != null, "无法从手册查看锁定蓝图"): return
	await _capture("15-locked")
	game.call("_set_active_tab", "research")
	await _settle()
	var panel: TechPanel = game.get("_tech_panel")
	for index in range(1, panel._direction.item_count):
		panel._choose_direction(index)
		await _settle()
		if not _check(not panel._path.is_empty(), "未显示推荐路线"): return
	await _capture("16-route")
	await _click(game.find_child("Handbook", true, false))
	await _click(game.find_child("AskAdvisors", true, false))
	await _capture("17-advisors")
	var toggle := game.find_child("ContextHints", true, false) as CheckBox
	if not _check(toggle != null and toggle.button_pressed and guide.pending_topics().has("rank"), "晋升后未出现进阶讲解"): return
	await _click(game.find_child("Topic_rank", true, false))
	if not _check(not guide.pending_topics().has("rank"), "已阅读的讲解不应重复提示"): return
	await _click(game.find_child("AskAdvisors", true, false))
	await _click(game.find_child("ContextHints", true, false))
	if not _check(not guide.hints_enabled and guide.pending_topics().is_empty(), "关闭情境提示失败"): return
	await _click(_button("关闭  Esc"))
	if not _check(game.get("_game_state") == before, "查阅手册、切换研究方向或顾问改变了游戏状态"): return
	game.call("_on_save_to_slot", "slot_3")
	game.call("_on_load_from_slot", "slot_3")
	await _settle()
	if not _check(not guide.hints_enabled and not guide.visible, "读档未保留引导设置"): return
	await _click(game.find_child("CouncilAdvice", true, false))
	await _click(game.find_child("ContextHints", true, false))
	if not _check(guide.hints_enabled and not guide.pending_topics().has("rank"), "重开讲解不应丢失阅读记录"): return
	await _click(game.find_child("Advice_general", true, false))
	_check(game.get("_active_tab") == "military" and not modals.visible, "顾问跳转未到军团页")


func _run() -> void:
	if not _check("black-iron-lords-path-test-" in ProjectSettings.globalize_path("user://"), "使用新建的 black-iron-lords-path-test-* 隔离目录"): return
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	root.position = Vector2i(-30000, -30000)
	root.size = Vector2i(1040, 700) if "--small" in OS.get_cmdline_user_args() else Vector2i(1360, 860)
	guide = game.get("_tutorial_guide")
	modals = game.get("_modals")
	await create_timer(0.35).timeout
	if "--large-text" in OS.get_cmdline_user_args():
		IronTheme.set_font_size_preset("large")
		IronTheme.apply_font_size_recursive(game)
	var title: TitleScreen = game.get("_title_screen")
	title._open_setup(false)
	await _settle()
	await _click(title.find_child("BeginnerPreset", true, false))
	await _capture("01-opening")
	await _click(title._start_button)
	await create_timer(0.3).timeout
	var state: Dictionary = game.get("_game_state")
	if not _check(state.seed == 42 and state.heir.registered and guide.visible, "新手预设未生效"): return
	await _capture("02-start")
	await _click(guide._jump)
	await _capture("03-path")
	await _click(_button("关闭  Esc"))
	await _next()
	await _click(guide._jump)
	await _capture("04-build")
	await _target()
	await _next()
	await _click(guide._jump)
	await _capture("05-research")
	await _target()
	await _next()
	await _click(guide._jump)
	await _capture("06-recruit")
	var recruit := guide._target_rect()
	var batch := game.find_child("RecruitBatch5", true, false) as Button
	if not _check(recruit.has_point(batch.get_global_rect().get_center()) and not recruit.intersects(guide.overlay_rect()), "未先定位批量招募选项"): return
	await _click((game.get("_military_panel") as MilitaryPanel).recruit_target())
	if not _check(guide._next.text == "跳过此步", "单人招募不应算作批量"): return
	await _click(game.find_child("RecruitBatch10", true, false))
	await _target()
	if not _check(GameConstants.lookup(game.get("_game_state").legions, "private").size == 51, "单次招募人数没有生效"): return
	await _next()
	await _click(guide._jump)
	await _capture("07-move")
	await _at(guide._target_rect().get_center(), MOUSE_BUTTON_RIGHT)
	await _next()
	await _month()
	await _capture("08-month")
	# 新工地不能遮住其他区块已有的产能。
	var progress: Dictionary = game.get("_game_state").duplicate(true)
	progress.districts.reverse()
	progress.districts.front().buildings.push_front({"id":"pending", "type":"lumber_camp", "level":1, "activeLevel":0, "monthsLeft":1})
	if not _check(LordPath.practice(progress, "tools").front().met, "重复建设不能撤销已投产的实战目标"): return
	await _click(_button("继续执政"))
	await _next()
	await _next()
	await _click(guide._jump)
	await _capture("09-outpost")
	await _target()
	await _next()
	game.call("_on_save_to_slot", "slot_4")
	guide._dismiss()
	game.call("_on_load_from_slot", "slot_4")
	await _settle()
	if not _check(guide.visible and guide.current_step() == "district", "引导未从手动存档恢复"): return
	for i in 8:
		var step := LordPath.frontier(game.get("_game_state"))
		if step.focus == "district":
			await _click(guide._jump)
			var target := game.find_child("FoundDistrict", true, false) as Button
			if target and not target.disabled:
				await _capture("10-district")
				await _target()
				break
		await _month()
	await _next()
	await _click(guide._jump)
	await _click(_button("前往处理"))
	await _click(game.find_child("BuildOutpost", true, false))
	await _month()
	await _click(guide._jump)
	await _click(_button("前往处理"))
	await _click(game.find_child("RecruitBatch10", true, false))
	await _click((game.get("_military_panel") as MilitaryPanel).recruit_target())
	if not _check(TurnEngine.can_advance_stage(game.get("_game_state")).ready, "预设路线无法满足晋升条件"): return
	await _click(guide._jump)
	await _capture("11-advance")
	await _target()
	if not _check(guide._next.text == "结束引导", "晋升后教学没有达成"): return
	await _click(guide._jump)
	for id: String in LordPath.PRACTICE:
		await _click(game.find_child("Practice_" + id, true, false))
		if not _check(game.get("_practice_key") == id and game.find_child("PracticeNext", true, false) != null, "进阶实战缺少目标 " + id): return
		if id == "sail": await _capture("18-sail")
	await _click(game.find_child("Practice_school", true, false))
	await _capture("19-school")
	await _click(game.find_child("PracticeNext", true, false))
	if not _check(game.get("_active_tab") == "research" and (game.get("_tech_panel") as TechPanel)._selected == "academia", "进阶实战没有定位未完成的学术圈"): return
	await _click(guide._next)
	if not _check(not guide.visible, "教学结束后应该收起"): return
	game.call("_on_load_from_slot", "autosave")
	await _settle()
	if not _check(not guide.is_guiding() and game.get("_game_state").stage == "regional_lord", "晋升后读取自动档不应重开已结束的教程"): return
	await _manual()
	game.queue_free()
	await create_timer(0.3).timeout
	print("Lord's path: preset, guided actions, first month, outposts, save/restore, district, promotion, resources, handbook, routes and advisors passed.")
	quit(errors)
