extends SceneTree
# 真实渲染验证，需窗口和 GL Compatibility。传 -- <截图目录> 可保留图像。
const Art = preload("res://scripts/ui/court_art.gd")
const Border = preload("res://scripts/map/border_estates.gd")
const Layout = preload("res://scripts/map/relief_layout.gd")
const Company = preload("res://scripts/map/illuminated_company.gd")
const Landscape = preload("res://scripts/map/greyfir_landscape.gd")
const Districts = preload("res://scripts/map/illuminated_districts.gd")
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


func _fog_alpha(img: Image, bounds: Rect2, world: Vector2) -> float:
	var uv := (world - bounds.position) / bounds.size
	return img.get_pixelv(Vector2i(uv * Vector2(img.get_size()))).a


func _check_fog(canvas) -> void:
	_check(canvas._fog_active and canvas.fog != null, "战役缺少战争迷雾")
	if canvas.fog == null:
		return
	var img: Image = canvas.fog.get_texture().get_image()
	var bounds: Rect2 = canvas.fog.bounds
	var found_edge := false
	var found_blank := false
	for h: Dictionary in canvas.world_hexes:
		var point := HexMapView.HexCanvas.hex_to_world(h.q, h.r)
		if not h.explored and not canvas.vision_visible.has(h.id):
			_check(_fog_alpha(img, bounds, point) > 0.7, "未探索区应被纸雾遮蔽")
			found_blank = true
		elif not found_edge and canvas.vision_visible.has(h.id):
			for offset: Array in HexMapEngine.OFFSETS:
				var id := HexMapEngine.hex_id(h.q + offset[0], h.r + offset[1])
				var other: Dictionary = canvas.hex_by_id.get(id, {})
				if other.is_empty() or canvas.vision_visible.has(id) or not other.explored or str(other.ownerId).begins_with("caravan-"):
					continue
				var outside := HexMapView.HexCanvas.hex_to_world(other.q, other.r)
				var dim := _fog_alpha(img, bounds, outside)
				_check(_fog_alpha(img, bounds, point) < 0.02 and dim > 0.1 and dim < 0.7, "可见区应清晰，已探索区应留有薄雾")
				var partial := 0
				for i in range(1, 16):
					var alpha := _fog_alpha(img, bounds, point.lerp(outside, i / 16.0))
					if alpha > 0.02 and alpha < dim - 0.02:
						partial += 1
				_check(partial >= 2, "跨格视野边缘应有连续过渡")
				found_edge = true
				break
		if found_edge and found_blank:
			break
	_check(found_edge and found_blank, "测试地图应覆盖三种视野状态")


func _check_chart(canvas) -> void:
	var sea = canvas.art.sea
	var water := {}
	for h: Dictionary in canvas.world_hexes:
		if h.terrain == "ocean" and (h.explored or canvas.vision_visible.has(h.id)):
			water[Vector2i(h.q, h.r)] = h.id
	for qr in sea.marks:
		_check(water.has(qr), "海图装饰超出已知水域")
	if sea.marks.is_empty():
		return
	var original: Dictionary = sea.marks.duplicate(true)
	var at: Vector2i = original.keys()[0]
	var id: String = water[at]
	var mock := {"map_seed": canvas.map_seed, "vision_visible": canvas.vision_visible.duplicate(),
		"legions_by_hex": canvas.legions_by_hex.duplicate(), "merchants_by_hex": canvas.merchants_by_hex}
	mock.vision_visible.erase(id)
	mock.legions_by_hex[id] = ["test"]
	sea.update_chart(mock, water)
	_check(sea.marks == original, "隐藏军团影响了海图装饰")
	mock.vision_visible[id] = true
	sea.update_chart(mock, water)
	_check(not sea.marks.has(at), "海图装饰覆盖可见军团")
	sea.update_chart(canvas, water)
	_check(sea.marks == original, "相同种子重建后海图装饰漂移")


func _check_farms(canvas) -> void:
	var farms := {}
	var styles := {}
	for id in canvas.art.landscape._farms:
		var h: Dictionary = canvas.hex_by_id[id]
		var sprite: int = canvas.art.landscape._farms[id].layout
		var qr := Vector2i(h.q, h.r)
		for step in range(-3, 4):
			for row in range(maxi(-3, -3 - step), mini(3, 3 - step) + 1):
				var other: int = farms.get(qr + Vector2i(step, row), -1)
				_check(other != sprite and (sprite < 12 or other < 12), "近邻农田或建筑重复 " + id)
		farms[qr] = sprite
		styles[sprite] = true
	_check(styles.size() > 4, "农田图案未扩展")


func _check_company(canvas, home: String) -> void:
	var layer = canvas.company
	_check(layer.visible and layer.pieces.has(home), "舆图上缺少卫队")
	if not layer.pieces.has(home):
		return
	for id in layer.pieces:
		_check(canvas.vision_visible.has(id), "雾中泄露军团 " + id)
	var center: Vector2 = layer.transform * layer.pieces[home].rect.get_center()
	_check(canvas._pick_hex_at(center) == home, "兵模选格偏移")
	var group: Array = canvas.legions_by_hex[home]
	var saved: Dictionary = canvas.active_legion_ids
	var rider: Dictionary = MilitaryEngine.new_legion("test-knight", "骑士", "player", home, {"knight": 5})
	rider.size = 5
	group.append(rider)
	canvas.active_legion_ids = {rider.id: true}
	canvas.revision += 1
	canvas.queue_redraw()
	await _drawn()
	_check(layer.pieces[home].sprite == 4 and canvas._army_badges.values().count(home) == 1, "同格选中骑士未共用人数牌")
	group.pop_back()
	canvas.active_legion_ids = saved
	canvas.revision += 1
	canvas.queue_redraw()
	await _drawn()
	_check(layer.pieces[home].sprite == 0, "未恢复主力步兵")


func _countryside_pixels(canvas, seed_value: int) -> Image:
	canvas.map_seed = seed_value
	canvas.revision += 1
	canvas.invalidate_batches()
	canvas.queue_redraw()
	await _drawn()
	# 子层收到地图修订号之后才会提交新绘制指令。
	await _drawn()
	var origin := Vector2i(canvas.world_to_screen(Vector2.ZERO))
	var area := Rect2i(origin - Vector2i(100, 240), Vector2i(400, 480))
	return root.get_texture().get_image().get_region(area)


# 在全图检查和截图完成后，取中心四格构造田野、村庄、未探明邻格。
func _check_countryside(canvas) -> void:
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.clear_hover()
	canvas.camera_center = Vector2.ZERO
	canvas.pan_offset = Vector2.ZERO
	canvas.zoom_level = 3.0
	canvas.vision_visible = {}
	for qr: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i(1, -1)]:
		var h: Dictionary = canvas.hex_by_id[HexMapEngine.hex_id(qr.x, qr.y)]
		h.hasRoad = false
		h.terrain = "plains" if qr == Vector2i.DOWN else "farmland"
		h.nodeType = "village" if qr == Vector2i.DOWN else "farmland"
		h.explored = qr.y >= 0
		if h.explored:
			canvas.vision_visible[h.id] = true
	var hidden: Dictionary = canvas.hex_by_id[HexMapEngine.hex_id(1, -1)]
	var first := await _countryside_pixels(canvas, 75)
	hidden.terrain = "ocean"
	hidden.nodeType = "none"
	var masked := await _countryside_pixels(canvas, 75)
	_check(first.get_data() == masked.get_data(), "未探索邻格改变了田野或乡间小径")
	# 未探索的村庄不能提前生成院落。换季可更换插画，不能移动田块或修改战役。
	hidden.terrain = "plains"
	hidden.nodeType = "village"
	var concealed := await _countryside_pixels(canvas, 75)
	_check(first.get_data() == concealed.get_data(), "未探索村庄影响了相邻田野")
	var layout: Dictionary = canvas.art.landscape._farms.duplicate(true)
	var previous: String = canvas.current_season
	canvas.current_season = "autumn"
	var autumn := await _countryside_pixels(canvas, 75)
	_check(canvas.art.landscape._season == "autumn" and first.get_data() != autumn.get_data(), "秋收未刷新田景")
	_check(layout == canvas.art.landscape._farms, "换季改变了田块落点")
	canvas.current_season = previous
	var alternate := await _countryside_pixels(canvas, 76)
	_check(first.get_data() != alternate.get_data(), "切换种子未更新田野布景")
	var rebuilt := await _countryside_pixels(canvas, 75)
	_check(first.get_data() == rebuilt.get_data(), "切回原种子后田野或乡间小径漂移")
	# 只取共同边界西侧的窄条，避免把东格中心插画变化当成跨格衔接。
	var east: Dictionary = canvas.hex_by_id[HexMapEngine.hex_id(1, 0)]
	east.terrain = "plains"
	east.nodeType = "none"
	var isolated := await _countryside_pixels(canvas, 75)
	var half_width := floori(HexMapView.HEX_SIZE * canvas.zoom_level * sqrt(3.0) * 0.5)
	var strip := Rect2i(100 + half_width - 10, 215, 9, 50)
	_check(first.get_region(strip).get_data() != isolated.get_region(strip).get_data(), "相邻农田变化未影响本侧田界")


func _check_paintings() -> void:
	var regions := {}
	for kind: String in GameConstants.BUILDING_DEFS:
		var image := Districts.portrait(kind)
		var area := Rect2(Vector2.ZERO, image.atlas.get_size())
		_check(image.region.has_area() and area.encloses(image.region), "建筑插画越界 " + kind)
		var page: Dictionary = regions.get_or_add(image.atlas, {})
		_check(not page.has(image.region), "建筑插画重复 " + kind)
		page[image.region] = kind
	var borders := Rect2(Vector2.ZERO, Border.SHEET.get_size())
	var places: Dictionary = regions.get_or_add(Border.SHEET, {})
	for race: String in Border.RACES:
		for kind: String in Border.SETTLEMENTS + Border.HARBOURS:
			var region := Border.region(race, kind)
			_check(region.has_area() and borders.encloses(region), "聚落或港区越界 " + race + kind)
			_check(not places.has(region), "聚落或港区插画重复 " + race + kind)
			places[region] = kind
			if kind in Border.HARBOURS:
				var image := Districts.portrait(kind, race)
				_check(image.atlas == Border.SHEET and image.region == region, "港区插画错误 " + race + kind)
	for race: String in ["human", "elf", "giant", "undead"] + Border.RACES:
		for kind: String in GameConstants.UNIT_TYPES:
			if GameConstants.race_lacks_unit(race, kind):
				continue
			var stamp := Company.portrait(kind, race)
			var bounds := Rect2(Vector2.ZERO, stamp.atlas.get_size())
			_check(stamp.region.has_area() and bounds.encloses(stamp.region), "兵种插画越界 " + race + kind)
			if race != "human" and kind in ["golem", "steam_airship", "arcane_airship"]:
				_check(stamp == Company.portrait(kind, "human"), "机械外观不一致 " + kind)
				continue
			var sheet: Dictionary = regions.get_or_add(stamp.atlas, {})
			_check(not sheet.has(stamp.region), "兵种插画重复 " + race + kind)
			sheet[stamp.region] = kind
	for kind: String in GameConstants.NODE_YIELDS:
		if kind != "none" and kind not in Landscape.BUILDINGS:
			_check(Landscape.prospect({"terrain":"plains", "nodeType":kind}, true) == kind, "未绘制据点 " + kind)
	var quarry := {"terrain":"mountain", "nodeType":"stone_quarry", "deposit":"coal", "outpost":{"ownerId":"player"}}
	_check(Landscape.prospect(quarry, true) == "outpost" and Landscape.prospect(quarry, false) == "coal", "哨站与煤矿分层错误")
	var island := {"terrain":"ocean", "nodeType":"none", "pirateLair":{}}
	_check(Landscape.prospect(island, true) == "pirate_lair" and Landscape.prospect(island, false) == "", "盗巢视野错误")
	# 模组可按分类取图，内置事件应有明确的场景。
	var events := EventsData.get_event_library() + EventsData.get_hidden_event_library() + EventsData.get_easter_egg_event_library()
	for entry: Dictionary in events:
		var event: Dictionary = entry.event
		_check(Art.EVENT_SCENES.has(event.id), "未指定事件插画 " + event.id)
		var picture := Art.event_scene(event)
		var scene := picture.texture as AtlasTexture
		picture.free()
		_check(scene.region.has_area() and Rect2(Vector2.ZERO, scene.atlas.get_size()).encloses(scene.region), "事件插画越界 " + event.id)


func _check_deposits(canvas) -> void:
	for pair in [["stone_quarry", "coal"], ["silver_mine", "coal"], ["ancient_ruin", "mithril"],
			["gold_mine", "mithril"], ["farmland", "horses"], ["village", "horses"]]:
		var tile := {"id": "sample", "terrain": "plains", "nodeType": pair[0], "deposit": pair[1],
				"ownerId": null, "outpost": {"ownerId": "player", "monthsLeft": 2}}
		var parts := Layout.new().compose(canvas, tile, Vector2.ZERO, [], {}, {})
		var models := parts.map(func(item): return item[0])
		_check("deposit_" + pair[1] in models, "物产被原地标覆盖 " + pair[0])
		_check("work_outpost" in models, "普通哨站未显示工事")
		if pair[0] in ["village", "ancient_ruin"]:
			_check("node_" + pair[0] in models, "物产覆盖了聚落或遗迹")
		tile.outpost.colony = "sea"
		_check(Layout.outpost_owner(tile).is_empty(), "殖民据点错误显示普通哨站")
		tile.merge({"terrain": "ocean", "nodeType": "none", "outpost": null}, true)
		parts = Layout.new().compose(canvas, tile, Vector2.ZERO, [], {}, {})
		_check(not parts.any(func(item): return item[0].begins_with("deposit_")), "试航海面残留陆地物产")


func _check_miniatures(stage, home: String) -> void:
	var meshes: Dictionary = stage._meshes
	for kind: String in GameConstants.UNIT_TYPES:
		var army := {"ownerId": "player", "units": {kind: 3}}
		var id := Layout.army_model(army, false, "human")
		_check(id == "unit_" + kind and meshes.has(id), "兵模缺失 " + kind)
		var at_sea := Layout.army_model(army, true, "human")
		_check(at_sea == (id if kind in GameConstants.AIR_UNIT_TYPES else "unit_transport"), "海上兵模错误 " + kind)
		for race: String in ["elf", "giant", "undead"] + Border.RACES:
			var variant := Layout.army_model(army, false, race)
			var styled := kind not in ["golem", "steam_airship", "arcane_airship"]
			if race not in Border.RACES:
				styled = GameConstants.RACE_UNIT_VARIANTS[race].has(kind)
			var expected := id + "_" + race if styled else id
			_check(variant == expected and meshes.has(variant), "种族兵模错误 " + race + kind)
			var afloat := Layout.army_model(army, true, race)
			_check(afloat == (expected if kind in GameConstants.AIR_UNIT_TYPES else "unit_transport"), "海上种族兵模错误 " + race + kind)
	for kind: String in GameConstants.BUILDING_DEFS:
		_check(meshes.has("building_" + kind), "领地建筑缺失 " + kind)
		for race: String in ["elf", "giant", "undead"]:
			_check(meshes.has("building_" + kind + "_" + race), "种族建筑缺失 " + race + kind)
	for race: String in Border.RACES:
		for kind: String in Border.HARBOURS + ["housing"]:
			var key := Layout.building_model(kind, race)
			_check(key == "building_" + kind + "_" + race and meshes.has(key), "港区或民居模型错误 " + race + kind)
	for kind: String in Layout.SETTLEMENTS:
		for race: String in ["elf", "giant", "undead"] + Border.RACES:
			_check(meshes.has("node_" + kind + "_" + race), "种族聚落缺失 " + race + kind)
	for kind: String in GameConstants.NODE_YIELDS:
		if kind != "none":
			_check(meshes.has("node_" + kind), "据点缺失 " + kind)
	for model: String in Layout.FIELDS:
		_check(meshes.has(model), "田间模型缺失 " + model)
	for group in ["peak", "rock", "hill", "oak", "fir", "furrows"]:
		for i in 3:
			_check(meshes.has(group + str(i)), "山林或条田模型缺失 " + group + str(i))
	for kind in ["unit_raider", "unit_transport", "scout", "caravan", "colonists", "building_in_progress",
			"deposit_horses", "deposit_coal", "deposit_mithril", "work_outpost", "extension_2", "extension_3",
			"harvest", "snowpine", "bush", "shale", "flowers", "marsh", "oasis", "shore"]:
		_check(meshes.has(kind), "场景模型缺失 " + kind)
	var parts: Array = stage._tiles[home].parts
	var models := parts.map(func(item): return item[0])
	for id: String in ["node_manor_seat", "building_manor_hall", "building_housing", "unit_light_infantry"]:
		_check(id in models, "庄园缺少开局模型 " + id)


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
	_check_fog(canvas)
	_check_chart(canvas)
	_check_paintings()
	await _check_company(canvas, home)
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
	_check(not canvas.company.visible, "立体沙盘叠加了平面兵模")
	_check_miniatures(canvas.relief, home)
	_check_deposits(canvas)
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
	# 在同一视角检查施工、投产的模型缓存，避免只在移动镜头后刷新。
	var housing: Dictionary = state.districts[0].buildings[1]
	housing.activeLevel = 0
	map.update_view(state, home)
	await _drawn()
	var site: Array = canvas.relief._tiles[home].parts.map(func(item): return item[0])
	_check("building_in_progress" in site and not "building_housing" in site, "施工场地未替换民居")
	housing.activeLevel = 1
	army.hexId = village
	map.update_view(state, village)
	await _drawn()
	site = canvas.relief._tiles[home].parts.map(func(item): return item[0])
	_check("building_housing" in site and not "building_in_progress" in site, "完工后仍显示施工场地")
	_check(canvas.relief._tiles[home].key[2].is_empty() and not canvas.relief._tiles[village].key[2].is_empty(), "驻军模型未随军团移动")
	var race: String = state.race
	state.race = "elf"
	for level in [2, 3]:
		housing.activeLevel = level
		map.update_view(state, village)
		await _drawn()
		site = canvas.relief._tiles[home].parts.map(func(item): return item[0])
		_check("building_housing_elf" in site and "node_manor_seat_elf" in site, "庄园未切换种族模型")
		_check("extension_" + str(level) in site, "民居升级没有更新沙盘")
	housing.activeLevel = 1
	state.race = race
	map.update_view(state, village)
	await _drawn()
	canvas.set_view_mode("flat")
	await _drawn()
	_check(canvas.lens.blend == 0.0, "纯 2D 未关闭立体模型")
	_check(canvas.company.visible and not canvas.company.pieces.has(home) and canvas.company.pieces.has(village), "兵模未随军团移动")
	map._set_map_layer("supply")
	await _drawn()
	_check(not canvas.company.visible, "兵模遮挡专题图层")
	map._set_map_layer("terrain")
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
	_check_farms(canvas)
	_check(not canvas.company.visible, "全图应保留紧凑标记")
	_check(not canvas.art.sea.marks.is_empty(), "全图缺少海图装饰")
	_check_chart(canvas)
	if not OS.get_cmdline_user_args().is_empty():
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("world.png"))
	await _check_countryside(canvas)
	print("战役沙盘验证 ", state.hexes.size(), " 格，", "FAILED" if failed else "OK")
	map.queue_free()
	await process_frame
	quit(1 if failed else 0)
