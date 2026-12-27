extends SceneTree
# 真实渲染验证，需窗口和 GL Compatibility。传 -- <截图目录> 可保留图像。
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		push_error(what)
		failed = true


func _drawn() -> void:
	await process_frame
	await RenderingServer.frame_post_draw


func _layout(canvas) -> Array:
	var result := []
	for id in canvas.art.landscape.tiles:
		var tile: Dictionary = canvas.art.landscape.tiles[id]
		_check(canvas.vision_visible.has(id) or canvas.hex_by_id[id].explored, "未探索区生成布景 " + id)
		for mark in tile.marks:
			result.append([id, mark.offset, mark.sheet, mark.sprite, mark.height, mark.width, mark.yaw])
	return result


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("需要窗口来验证战役舆图和沙盘")
		quit(1)
		return
	root.size = Vector2i(1360, 860)
	var map := HexMapView.new()
	root.add_child(map)
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var canvas: Control = map._canvas
	var state := TurnEngine.create_new_game({"seed": 75, "worldSize": "huge"})
	var army := GameConstants.lookup(state.legions, "private")
	var home: String = army.hexId
	var village: String = state.districts[1].hexId
	map.update_view(state, home, true)
	await _drawn()
	var initial := _layout(canvas)
	_check(not initial.is_empty(), "已探索区域缺少山林")
	_check(not canvas.art.landscape.tiles.has(home), "庄园被山林覆盖")
	var village_tile: Dictionary = canvas.hex_by_id[village]
	var point := HexMapView.HexCanvas.hex_to_world(village_tile.q, village_tile.r)
	var pivot: Vector2 = canvas.world_to_screen(point)
	var before := hash(state)
	canvas.adjust_zoom(1.4, pivot)
	await create_timer(0.2).timeout
	_check(canvas.lens.blend > 0.0 and canvas.lens.blend < 1.0, "镜头应在过渡中")
	canvas.adjust_zoom(0.55, pivot)
	await create_timer(0.12).timeout
	canvas.adjust_zoom(1.6, pivot)
	await create_timer(0.7).timeout
	await _drawn()
	_check(canvas.lens.blend == 1.0 and canvas._pick_hex_at(pivot) == village, "反向缩放后应选中原格")
	_check(canvas.world_to_screen(point).distance_to(pivot) < 0.1, "非中心缩放锚点发生偏移")
	_check(canvas.relief != null and canvas.relief._tiles.has(home), "庄园模型未生成")
	if canvas.relief == null or not canvas.relief._tiles.has(home):
		quit(1)
		return
	_check(not canvas.relief._tiles[home].key[2].is_empty(), "庄园驻军模型未生成")
	for id in canvas.relief._tiles:
		_check(canvas.vision_visible.has(id), "雾中出现模型 " + str(id))
	var instances := 0
	for group: MultiMesh in canvas.relief._scenery.values():
		instances += group.visible_instance_count
	_check(instances > 0, "沙盘未绘制山林")
	for layer in HexMapView.MAP_LAYERS:
		map._set_map_layer(layer[0])
		await _drawn()
		_check(canvas.art.visible == (layer[0] in ["political", "terrain"]), "专题着色被遮挡 " + str(layer[0]))
		_check(canvas.lens.blend == 1.0, "切换图层改变视角")
	_check(_layout(canvas) == initial, "切换图层或视角后布景漂移")
	canvas.art.landscape.tiles.clear()
	canvas.revision += 1
	canvas.queue_redraw()
	await _drawn()
	_check(_layout(canvas) == initial, "相同种子重建后布景漂移")
	_check(hash(state) == before, "切换视角改写了战役数据")
	map._set_map_layer("terrain")
	army.hexId = village
	map.update_view(state, village)
	await _drawn()
	_check(canvas.relief._tiles[home].key[2].is_empty() and not canvas.relief._tiles[village].key[2].is_empty(), "驻军模型未随军团移动")
	canvas.set_view_mode("flat")
	await _drawn()
	_check(canvas.lens.blend == 0.0, "纯 2D 未关闭立体模型")
	canvas.set_view_mode("flat")
	canvas.set_view_mode("cloud")
	canvas.set_view_mode("overview")
	await create_timer(0.7).timeout
	_check(canvas.lens.blend == 0.0 and canvas.lens.cloud_alpha == 0.0, "退场后云层未消散")
	for h: Dictionary in state.hexes:
		h.explored = true
	map.update_view(state, village)
	map.show_world()
	await _drawn()
	if not OS.get_cmdline_user_args().is_empty():
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("world.png"))
	print("战役沙盘验证 ", state.hexes.size(), " 格，", "FAILED" if failed else "OK")
	map.queue_free()
	await process_frame
	quit(1 if failed else 0)
