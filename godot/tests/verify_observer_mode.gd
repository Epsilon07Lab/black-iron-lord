extends SceneTree

# 看海界面：标题页入口、自动推演与调速、随机看遍各国、不覆盖自动档案、手动存读、返回标题
# 用全新的 APPDATA 目录运行，目录名须含 black-iron-observer-。末尾可加 -- <截图目录>

var failed := false


func _initialize() -> void:
	_test.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		failed = true
		push_error(label)


func _settle(seconds := 0.1) -> void:
	await create_timer(seconds).timeout
	await process_frame


func _shot(label: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [args[0], label])


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
	await _settle(0.1)


func _test() -> void:
	if not "black-iron-observer-" in ProjectSettings.globalize_path("user://"):
		push_error("请使用名称含 black-iron-observer- 的全新 APPDATA 目录")
		quit(1)
		return
	var game: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	root.size = Vector2i(1440, 900)
	await _settle(0.5)
	await _shot("1_title")
	var title: Control = game._title_screen
	var saves: RefCounted = game._save_manager
	# 先放一份战役自动档，确认看海不会动它
	saves.save_game("autosave", TurnEngine.create_new_game({"seed": 3, "worldSize": "small", "manorName": "我的战役", "lordName": "领主"}))

	(title.find_child("ObserveButton", true, false) as Button).pressed.emit()
	title._select_world_size("medium")
	title._seed_input.text = "7"
	title._refresh_opening_preview()
	await _settle(0.5)
	_check(not title._manor_input.is_visible_in_tree() and title._npc_expansion.is_visible_in_tree(), "看海开局页应只保留世界与势力选项")
	await _shot("2_setup")
	title._start_button.pressed.emit()
	await _settle(0.3)

	var desk: Control = game._observer_desk
	_check(desk.visible and not game._desk_root.visible and desk.playing, "应进入观战台并自动推演")
	_check(desk._map._canvas.vision_visible.size() == desk.state.hexes.size(), "地图应当全开")
	_check(desk.size == game.size and desk._map._canvas.size == game.size, "观战台与地图应铺满窗口")
	_check(not desk._map._map_drawer.visible, "观战台不应弹出领主用的地块详情栏")
	await _shot("3_world")

	await _key(KEY_5)
	_check(desk.speed == 4, "数字键应能调速")
	var from := int(desk.state.turn)
	await _settle(6.0)
	print("极速 6 秒推进 %d 个月" % (int(desk.state.turn) - from))
	_check(int(desk.state.turn) > from + 5, "极速应连续推进")
	desk._slider.value = 0
	_check(is_equal_approx(desk.SPEEDS[desk.speed], 6.0), "滑杆应能调速")

	await _key(KEY_SPACE)
	await _settle(0.5)
	_check(not desk.playing, "空格应暂停")
	from = int(desk.state.turn)
	await _settle(0.6)
	_check(int(desk.state.turn) == from, "暂停后不应推进")
	desk._step.pressed.emit()
	await _settle(0.8)
	_check(int(desk.state.turn) == from + 1, "单步应只推进一个月")

	var seen := {}
	desk._bag.clear()
	var total: int = ObserverEngine.ranking(desk.state).size()
	seen[desk.followed] = true
	for i in total - 1:
		await _key(KEY_R)
		seen[desk.followed] = true
	_check(seen.size() == total, "一轮随机应看遍各国")
	await _shot("4_country")

	# 弹出菜单时计时停住
	desk.set_speed(4)
	desk.set_playing(true)
	await _key(KEY_ESCAPE)
	await _settle(0.5)
	from = int(desk.state.turn)
	_check(game._modals.has_active_modal() and desk.suspended, "Esc 应打开系统菜单并停住推演")
	await _settle(0.6)
	_check(int(desk.state.turn) == from, "菜单打开时不应推进")
	game._modals.save_to_slot_requested.emit("slot_1")
	await _settle(0.3)
	game._modals.hide_settings()
	var rows: Array = saves.list_save_slots()
	_check(rows.any(func(r): return r.slotId == "autosave" and r.manorName == "我的战役"), "看海不得覆盖战役自动档案")
	_check(rows.any(func(r): return r.slotId == "slot_1" and r.observer), "应能手动保存看海")

	game._modals.load_slot_requested.emit("autosave")
	await _settle(0.5)
	_check(not desk.visible and game._desk_root.visible and str(game._game_state.manorName) == "我的战役", "应能从看海读回战役")
	game._modals.load_slot_requested.emit("slot_1")
	await _settle(0.5)
	_check(desk.visible and not game._desk_root.visible, "应能读回看海")
	desk._tour.button_pressed = true
	desk.set_speed(4)
	await _settle(8.0)
	await _shot("5_later")
	game._modals.return_to_title_confirmed.emit(true)
	await _settle(0.4)
	_check(title.visible and not desk.visible and desk.state.is_empty(), "应能返回标题页")
	print("Observer UI: %s" % ("FAILED" if failed else "OK"))
	game.queue_free()
	await _settle(0.15)
	quit(1 if failed else 0)
