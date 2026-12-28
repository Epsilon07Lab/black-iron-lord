extends "res://tests/verify_naval_map.gd"
## 复用临时战役、真实地图和动作派发，-- <目录> 可保存窗口截图。无须写入正式玩家存档。
const Markers = preload("res://scripts/map/naval_markers.gd")
const Miniatures = preload("res://scripts/map/naval_miniatures.gd")
const Academy = preload("res://scripts/engine/naval_academy.gd")
const Ops = preload("res://scripts/engine/naval_ops.gd")
const TYPES := ["supply", "large_transport", "fireship", "ironclad", "steam_gunboat", "royal", "silvermoon", "wavebreaker", "ghost"]


func _choose(node: String, value: String) -> bool:
	var picker := _button(node) as OptionButton
	if not _check(is_instance_valid(picker) and picker.is_visible_in_tree(), "缺少选择器 " + node): return false
	for i in picker.item_count:
		if picker.get_item_metadata(i) == value:
			if not _check(not picker.is_item_disabled(i), "不可查看 " + value): return false
			picker.select(i)
			picker.item_selected.emit(i)
			return true
	return _check(false, "%s 不含 %s" % [node, value])


func _focus_button(node: String) -> void:
	for i in 3: await process_frame
	var area := view._drawer_body.get_parent() as ScrollContainer
	var button := _button(node)
	if is_instance_valid(button):
		area.scroll_vertical = maxi(0, roundi(button.global_position.y - view._drawer_body.global_position.y - 45))


func _prepare() -> void:
	_fixture()
	state.race = "human"
	var yard := GameConstants.lookup(state.districts[0].buildings, "shipyard", "type")
	yard.activeLevel = 3
	yard.level = 3
	state.fleets = [_fleet("黑铁舰队", port, "player", ["steam_gunboat", "fireship", "supply"]),
		_fleet("后备队", port, "player", ["large_transport", "fireship"])]
	state.fleets[0].ships[2]["stores"] = 2
	state.resources.steel = 24
	state.resources.parts = 0
	state.resources.coal = 0
	T._refresh(state)
	view.update_view(state, port, true)
	view.focus_fleet("黑铁舰队")


func _test_yard() -> void:
	var before := hash(state)
	if not _press("Shipyard"): return
	var picker := _button("ShipType") as OptionButton
	if not _check(picker != null and picker.item_count == 11, "舰种选择应有 10 通用和 1 本族舰种"): return
	var ids := []
	for index in picker.item_count: ids.append(picker.get_item_metadata(index))
	_check("royal" in ids and "silvermoon" not in ids and "ghost" not in ids and "wavebreaker" not in ids, "他族舰船出现在造舰栏")
	if not _choose("ShipType", "royal"): return
	_check(_button("Build_royal").disabled and "本港 1 级海军学院" in _text(), "学院门槛未显示")
	if not _choose("ShipType", "ironclad"): return
	_check(_button("Build_ironclad").disabled and "黑铁装甲" in _text(), "科技门槛未显示")
	if not _choose("ShipType", "steam_gunboat"): return
	var card := view._drawer_body.find_child("ShipIllustration", true, false)
	_check(card.kind == "steam_gunboat" and "蒸汽动力" in _text(), "舰种预览没有重建")
	_check(IronTheme.format_cost(Navy.SHIPS.steam_gunboat.cost) in _text(), "多种工业材料未完整列出")
	_check(before == hash(state), "浏览舰种改动战役")
	state.tech.known.append("steam_power")
	view.update_view(state, port)
	_check(_button("Build_steam_gunboat").disabled and "零件 8" in _text() and "煤炭 10" in _text(), "刷新后未显示材料缺口")
	state.resources.parts = 8
	state.resources.coal = 10
	view.update_view(state, port)
	await _focus_button("Shipyard")
	await _capture("steam-yard.png")
	if not _press("Build_steam_gunboat"): return
	_check(state.shipOrders.size() == 1 and "蒸汽炮舰还需 4 月" in _text(), "实机造舰未写入队列")
	_check(state.resources.parts == 0 and state.resources.steel == 14 and state.resources.coal == 0, "实际扣除材料与图鉴不符")
	if not _choose("ShipType", "supply"): return
	_check(_button("Build_supply").disabled and "已有订单" in _text(), "有订单时未保留图鉴或允许重复下单")
	_press("Shipyard")


func _test_academy() -> void:
	var school: Dictionary = T._active("naval_academy")
	school.activeLevel = 0
	state.districts[0].buildings.append(school)
	view.update_view(state, port)
	_check("naval_academy" not in view._canvas.district_models[port], "施工中的学院提前生成模型")
	school.activeLevel = 1
	view.update_view(state, port)
	_check(view._canvas.sea_sites.get(port, {}).has("academy") and "naval_academy" in view._canvas.district_models[port], "学院投产未更新")
	if not _press("NavalAcademy") or not _choose("AdmiralSpecialty", "guard"): return
	_check(Academy.SPECIALTIES.guard.desc in _text(), "专长效果没有切换")
	var gold: int = state.resources.gold
	if not _press("TrainAdmiral"): return
	if not _check(state.get("admirals", []).size() == 1 and state.admirals[0].specialty == "guard", "培养出的专长与选择不符"): return
	_check(state.resources.gold == gold - Academy.TRAIN_COST and _button("TrainAdmiral").disabled and "培养名额已满" in _text(), "培养后未更新费用或名额")
	if not _press("AssignAdmiral"): return
	var officer: Dictionary = state.admirals[0]
	_check(Academy.current(state,state.fleets[0]) == officer and Academy.describe(officer) in _text(), "将领未显示或未任命")
	await _focus_button("NavalAcademy")
	await _capture("academy.png")
	if DisplayServer.get_name() != "headless":
		view._switch_view("relief")
		await create_timer(0.9).timeout
		await _capture("academy-relief.png")
		var stage = view._canvas.relief
		if _check(stage != null and stage._tiles.has(port), "学院所在港口未生成"):
			_check(stage._tiles[port].parts.any(func(part: Array) -> bool: return part[0] == "building_naval_academy"), "学院未实例化")
		view._switch_view("flat")
	if not _press("RelieveAdmiral") or not _choose("AdmiralFleet","后备队") or not _press("AssignAdmiral"): return
	_check(Academy.current(state,state.fleets[0]).is_empty() and Academy.current(state,state.fleets[1]) == officer, "待命将领转任失败")
	if not _press("RelieveAdmiral"): return
	state.districts[0].buildings.pop_back()
	view.update_view(state, port)
	_check(not view._canvas.sea_sites.get(port, {}).has("academy"), "学院拆除后仍有标记")
	if not _choose("AdmiralFleet","黑铁舰队") or not _press("AssignAdmiral"): return
	_check(Academy.current(state,state.fleets[0]) == officer, "无学院港口也应能任命将领")
	_press("NavalAcademy")


func _test_fire() -> void:
	var index := Ops.TACTICS.keys().find("fire_attack")
	if not _check(index >= 0, "缺少火攻战术"): return
	view.focus_fleet("后备队")
	var picker := _button("FleetTactic") as OptionButton
	_check(picker.is_item_disabled(index) and Navy.fire_issue(state.fleets[1]) in _text(), "缺少战舰时没有禁用火攻")
	view.focus_fleet("黑铁舰队")
	picker = _button("FleetTactic") as OptionButton
	_check(not picker.is_item_disabled(index) and "海上补给 2/4" in _text(), "补给舰储备未显示或错误禁用火攻")
	picker.select(index)
	picker.item_selected.emit(index)
	_check("消耗 1 艘火攻船" in _text() and state.fleets[0].tactic == "fire_attack", "没有提示下一场交战的火攻消耗")
	await _focus_button("FleetTactic")
	view._on_right_clicked(sea,Vector2.ZERO)
	_check("消耗 1 艘火攻船" in view._order_detail.text and state.fleets[0].ships.size() == 3, "航线预览漏掉火攻损耗或预扣")
	await _capture("fire-attack.png")
	view._close_order()
	state.fleets[0].ships[2].stores = 0
	state.fleets[0].hexId = sea
	view.update_view(state, sea)
	view.focus_fleet("黑铁舰队")
	_check(_button("NavalAcademy") == null and "海上补给 0/4" in _text() and "通航港" in _text(), "海上开放任免或补给耗尽未刷新")


func _test_models() -> void:
	var regions := {}
	for kind: String in Miniatures.VESSELS + ["pirate_sloop", "pirate_galley"]:
		var sprite: Array = Markers.Illustration.SPRITES.get(kind, [])
		if not _check(sprite.size() == 2, "缺少船只插画 " + kind): continue
		var rect: Rect2 = sprite[1]
		_check(rect.has_area() and Rect2(Vector2.ZERO, sprite[0].get_size()).encloses(rect), "插画超出图集 " + kind)
		var used: Array = regions.get_or_add(sprite[0], [])
		_check(not used.has(rect), "船只重复使用插画 " + kind)
		used.append(rect)
	var group := {"ownerId":"player", "id":"fleet-1", "ships":[{"type":"supply"}, {"type":"ironclad"}, {"type":"steam_gunboat"}, {"type":"transport"}]}
	var models := Markers.representatives([group], [], false).map(func(ship): return ship.type)
	_check(models == ["ironclad", "supply", "steam_gunboat"], "混编不应重复展示唯一的铁甲舰")
	var meshes := Miniatures.meshes()
	var keys := {}
	for kind: String in TYPES:
		if not _check(meshes.has("vessel_" + kind), "缺少模型 " + kind): continue
		var model: ArrayMesh = meshes["vessel_" + kind]
		var vertices: PackedVector3Array = model.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_check(vertices.size() > 300 and not keys.has(hash(vertices)), "模型过简或重复 " + kind)
		keys[hash(vertices)] = true
		_check(model.get_aabb().size.x >= 0.90 and model.get_aabb().size.y > 0.48, "三维剪影异常 " + kind)
	_check(meshes.has("building_naval_academy"), "缺少海军学院立体模型")


func _test_visibility() -> void:
	var tiles := H.index_hexes(state.hexes)
	var rival: String = state.factions[0].id
	tiles[hidden_sea].merge({"ownerId":rival, "terrain":"plains", "explored":true, "npcPort":true, "npcShipyard":3, "npcNavalAcademy":2}, true)
	state.fleets.append(_fleet("幽灵游弋队", hidden_sea, rival, ["ghost"]))
	view.update_view(state, port)
	var canvas := view._canvas
	_check(not canvas.fleets_by_hex.has(hidden_sea) and not canvas.district_models.has(hidden_sea) and not canvas.sea_sites.has(hidden_sea), "战争迷雾显示敌船或将领驻地")
	_check("幽灵" not in Markers.describe(canvas,hidden_sea), "提示泄露迷雾内舰种")
	state.observer = true
	view.use_observer_layout()
	view.update_view(state, hidden_sea, true)
	_check(canvas.sea_sites.get(hidden_sea, {}).has("academy") and "幽灵舰" in Markers.describe(canvas,hidden_sea) and not view._map_drawer.visible, "看海模式未展示实际海军或开放指令")


func _test_gallery() -> void:
	var tiles := H.index_hexes(state.hexes)
	var targets := []
	state.fleets = []
	var center := {}
	for tile: Dictionary in state.hexes:
		if H.hex_distance(tile, tiles[port]) <= 5: continue
		if not tiles.has(H.hex_id(tile.q-3,tile.r-3)) or not tiles.has(H.hex_id(tile.q+3,tile.r+3)): continue
		if not tiles.has(H.hex_id(tile.q-3,tile.r+3)) or not tiles.has(H.hex_id(tile.q+3,tile.r-3)): continue
		center = tile
		break
	if not _check(not center.is_empty(), "地图上找不到连续试航区域"): return
	for tile: Dictionary in state.hexes:
		if H.hex_distance(tile, center) <= 4:
			tile.merge({"terrain":"ocean", "nodeType":"none", "ownerId":null, "explored":true, "garrisonPower":0},true)
			for key in ["npcPort","npcShipyard","npcNavalAcademy","pirateLair","outpost"]: tile.erase(key)
	for i in TYPES.size():
		var q := int(center.q) + i%3 - 1
		var r := int(center.r) + floori(i/3.0) - 1
		var tile: Dictionary = tiles[H.hex_id(q, r)]
		var fleet := _fleet("试航队%d" % i, tile.id, "player", [TYPES[i]])
		if TYPES[i] == "supply": fleet.ships[0]["stores"] = 3
		state.fleets.append(fleet)
		targets.append(tile)
	view.update_view(state, center.id, true)
	var canvas := view._canvas
	for i in TYPES.size():
		var kind: String = TYPES[i]
		var tile: Dictionary = targets[i]
		var figures := Layout.figures_at(canvas,tile)
		_check(figures.any(func(part: Array) -> bool: return part[0] == "vessel_" + kind), "沙盘错误替换 " + kind)
		_check(Navy.SHIPS[kind].name in Markers.describe(canvas,tile.id), "舰种悬停提示缺失 " + kind)
	canvas.frame_hexes(targets)
	await _capture("fleet-art.png")
	if DisplayServer.get_name() != "headless":
		view._switch_view("relief")
		canvas.adjust_zoom(0.745)
		await create_timer(0.9).timeout
		await _capture("dreadnought-relief.png")
		for i in TYPES.size():
			var id: String = targets[i].id
			var stage = canvas.relief
			if not _check(stage != null and stage._tiles.has(id), "沙盘未生成地块 " + id): continue
			_check(stage._tiles[id].parts.any(func(part: Array) -> bool: return part[0] == "vessel_" + TYPES[i]), "近景模型实例缺失 " + TYPES[i])


func _run() -> void:
	root.size = Vector2i(1360,860)
	root.position = Vector2i(-30000,-30000)
	view = HexMapView.new()
	view.theme = IronTheme.build_theme()
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.action_requested.connect(_apply)
	_prepare()
	await process_frame
	await _test_yard()
	await _test_academy()
	await _test_fire()
	_test_models()
	_test_visibility()
	await _test_gallery()
	view.queue_free()
	await process_frame
	print("黑铁巨舰地图与沙盘验证 ", "通过" if failures == 0 else "%d 项失败" % failures)
	quit(1 if failures else 0)
