extends SceneTree

# 地图静态合批：缩放跨越细节分级、同级缩放、近景平移之后，画面都应与强制重建后的画面一致
# 只比较像素，不依赖缓存内部结构。需要真实窗口。末尾可加 -- <截图目录>

const DETAIL_ZOOM := 0.62
# 单通道差超过 CHANNEL_TOLERANCE 才算不同的像素；允许不同像素占比不超过 MAX_DIFF
const CHANNEL_TOLERANCE := 8
const MAX_DIFF := 0.0002

var failed := false


func _initialize() -> void:
	_test.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		failed = true
		push_error(label)


func _grab(canvas: Control) -> Image:
	canvas.clear_hover()
	canvas.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image


func _fresh(canvas: Control) -> Image:
	canvas.invalidate_batches()
	return await _grab(canvas)


func _diff_ratio(a: Image, b: Image) -> float:
	var x := a.get_data()
	var y := b.get_data()
	if x == y:
		return 0.0
	var count := 0
	for i in range(0, x.size(), 3):
		if absi(x[i] - y[i]) > CHANNEL_TOLERANCE or absi(x[i + 1] - y[i + 1]) > CHANNEL_TOLERANCE or absi(x[i + 2] - y[i + 2]) > CHANNEL_TOLERANCE:
			count += 1
	return float(count) * 3.0 / x.size()


func _same(a: Image, b: Image, label: String) -> void:
	var ratio := _diff_ratio(a, b)
	print("%s：不同像素 %.4f%%" % [label, ratio * 100.0])
	_check(ratio <= MAX_DIFF, "%s：画面与强制重建后不一致，不同像素占 %.3f%%" % [label, ratio * 100.0])
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		a.save_png("%s/%s_实际.png" % [args[0], label])
		b.save_png("%s/%s_应有.png" % [args[0], label])


# 在当前镜头重建并画好，再移动镜头，比较沿用缓存与强制重建的画面
func _case(canvas: Control, label: String, move: Callable) -> void:
	var before := await _fresh(canvas)
	move.call()
	# 看海与战役共用沙盘，等俯角与退场倍率收敛后再比较相同镜头。
	if not canvas.lens.settled():
		await create_timer(0.65).timeout
	# 同一镜头的两次采样使用同一着色器时刻，避免把风车转动、旗帜飘动当作缓存偏差。
	var speed := Engine.time_scale
	Engine.time_scale = 0.0
	var actual := await _grab(canvas)
	_check(_diff_ratio(before, actual) > 0.01, "%s：镜头没有移动，用例无效" % label)
	_same(actual, await _fresh(canvas), label)
	Engine.time_scale = speed


func _zoom_to(canvas: Control, zoom: float) -> void:
	canvas.adjust_zoom(zoom / canvas.zoom_level)


func _check_roads(canvas: Control, mode: String) -> void:
	var roads: RoadArt = canvas.art.highways
	var landscape = canvas.art.landscape
	_check(roads.get_index() < landscape.get_index(), mode + "：官道应在山林和聚落下方")
	_check(not roads.paths.is_empty(), mode + "：未生成官道")
	for id: String in roads.paths:
		var h: Dictionary = canvas.hex_by_id[id]
		_check(h.explored and h.terrain != "ocean", mode + "：道路越过海面或未知区域 " + id)
		var lines: Array = roads.paths[id]
		var farm: Dictionary = landscape.farm_at(id)
		if not farm.is_empty():
			_check(farm.has("verge") and RoadArt.clearance(lines, farm.verge) > 0.19, mode + "：田块遮住官道 " + id)
		for mark in landscape.tiles.get(id, {}).get("marks", []):
			_check(RoadArt.clearance(lines, mark.offset) >= 0.119, mode + "：地貌堵住官道 " + id)


func _run(map: HexMapView, mode: String, country: String) -> void:
	var canvas: Control = map._canvas
	# 只留地图画布，且不响应鼠标，避免界面与悬停影响像素
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in map.get_children():
		if child is Control and child != canvas:
			child.hide()
	await create_timer(0.2).timeout

	map.show_world()
	_check(canvas.zoom_level < DETAIL_ZOOM, "%s：世界全景应低于细节分级" % mode)
	await _case(canvas, mode + "_跨级放大", map.frame_country.bind(country))
	_check_roads(canvas, mode)
	_check(canvas.zoom_level >= DETAIL_ZOOM, "%s：取景国家应高于细节分级" % mode)
	await _case(canvas, mode + "_跨级缩小", map.show_world)

	map.frame_country(country)
	_zoom_to(canvas, 1.0)
	await _case(canvas, mode + "_同级放大", _zoom_to.bind(canvas, 4.0))
	_check(is_equal_approx(canvas.zoom_level, 4.0), "%s：应能放大到 4 倍" % mode)
	await _case(canvas, mode + "_同级缩小", _zoom_to.bind(canvas, 1.0))
	_check(canvas.company.visible, "%s：缩回 1 倍时应保留舆图兵模" % mode)

	# 先在一屏多以外建好缓存再移回本国，覆盖一次移出剔除范围的情况
	_zoom_to(canvas, 2.5)
	var far := Vector2(1700, 1000)
	canvas.pan_offset += far
	await _case(canvas, mode + "_远距平移", func() -> void: canvas.pan_offset -= far)
	var before := await _fresh(canvas)
	var shift := Vector2i(420, 260)
	var pan := func() -> void: canvas.pan_offset += Vector2(shift)
	await _case(canvas, mode + "_近景平移", pan)
	# 平移前贴着窗口边缘的图案此刻在画面内部，两者一致才说明屏外剔除没有切掉边缘
	var after := await _grab(canvas)
	var overlap := before.get_size() - shift
	_same(before.get_region(Rect2i(Vector2i.ZERO, overlap)), after.get_region(Rect2i(shift, overlap)), mode + "_平移边缘")


func _state(observer: bool) -> Dictionary:
	var config := {"seed": 7, "worldSize": "small"}
	if observer:
		config.observer = true
	var state := TurnEngine.create_new_game(config)
	for hex: Dictionary in state.hexes:
		if hex.terrain != "ocean" and (observer or bool(hex.get("explored", false))):
			hex.hasRoad = true
	return state


func _test() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("本测试要比较画面像素，请去掉 --headless，在真实窗口中运行")
		quit(1)
		return
	root.size = Vector2i(1280, 800)
	var desk := ObserverDesk.new()
	root.add_child(desk)
	desk.open(_state(true))
	desk.set_playing(false)
	for child in desk.get_children():
		if child is Control and child != desk._map:
			child.hide()
	await _run(desk._map, "看海", desk.followed)
	desk.close()
	desk.queue_free()

	var map := HexMapView.new()
	root.add_child(map)
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map.update_view(_state(false), "", true)
	await _run(map, "战役", "player")
	map.queue_free()
	await process_frame
	print("地图合批缩放验证: ", "FAILED" if failed else "OK")
	quit(1 if failed else 0)
