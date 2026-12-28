extends SceneTree
## 使用临时战役和真实地图控件。可选 -- <目录> 保留舆图与沙盘截图，不读写存档。
const H = preload("res://scripts/engine/hex_map.gd")
const T = preload("res://scripts/engine/turn_engine.gd")
const Layout = preload("res://scripts/map/relief_layout.gd")
var view: HexMapView
var state: Dictionary
var port: String
var sea: String
var coast: String
var hidden_sea: String
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(passed: bool, message: String) -> bool:
	if not passed:
		failures += 1
		push_error(message)
	return passed


func _fleet(id: String, here: String, owner: String, types: Array) -> Dictionary:
	var ships := []
	for key: String in types:
		ships.append({"type":key, "id":"ship-%d-%s" % [ships.size(), id], "hp":100, "cargo":{}})
	return {"id":id, "name":id, "ownerId":owner, "hexId":here, "ships":ships, "movesLeft":3, "march":[], "tactic":"balanced"}


func _fixture() -> void:
	state = T.create_new_game({"worldSize":"small", "seed":75})
	port = state.districts[0].hexId
	var tiles := H.index_hexes(state.hexes)
	var home: Dictionary = tiles[port]
	var occupied: String = state.districts[1].hexId
	for id: String in H.get_neighbor_ids(home.q, home.r):
		if id != occupied and tiles.has(id):
			sea = id
			break
	var water: Dictionary = tiles[sea]
	water.merge({"terrain":"ocean", "nodeType":"none", "ownerId":null, "garrisonPower":0, "name":"灰杉湾"}, true)
	for id: String in H.get_neighbor_ids(water.q, water.r):
		if id not in [occupied, port] and tiles.has(id):
			coast = id
			break
	tiles[coast].merge({"terrain":"plains", "nodeType":"none", "ownerId":"player", "garrisonPower":0, "name":"东岸"}, true)
	for h: Dictionary in state.hexes:
		if h.terrain == "ocean" and H.hex_distance(h, home) > 6:
			hidden_sea = h.id
			break
	for kind in ["trade_port", "shipyard"]:
		state.districts[0].buildings.append(T._active(kind))
	state.legions[0].units.light_infantry = 90
	state.legions[0].units.archer = 0
	state.legions[0].units.cavalry = 20
	state.legions[0].movesLeft = 0
	state.resources.gold = 1000
	state.resources.wood = 1000
	state.fleets = [_fleet("先锋队", port, "player", ["sloop"]), _fleet("远征舰队", sea, "player", ["galley", "transport"]), _fleet("隐蔽舰队", hidden_sea, state.factions[0].id, ["heavy"])]
	state.colonists = {"people":30, "hexId":port, "movesLeft":1, "landed":false}
	T._refresh(state)


func _apply(order: Dictionary) -> void:
	var result := T.dispatch_action(state, order)
	if not _check(result.ok, str(order) + " " + str(result.error)): return
	state = result.state
	view.update_view(state, view._selected_hex_id)


func _button(id: String) -> Button:
	return view._drawer_body.find_child(id, true, false) as Button


func _press(id: String) -> bool:
	var button := _button(id)
	if not _check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled, id + " 不可用"): return false
	if button.toggle_mode:
		button.button_pressed = not button.button_pressed
	button.pressed.emit()
	return true


func _text() -> String:
	var parts: PackedStringArray = []
	for label: Label in view._drawer_body.find_children("*", "Label", true, false):
		if label.is_visible_in_tree(): parts.append(label.text)
	return " ".join(parts)


func _capture(file_name: String) -> void:
	for i in 5: await process_frame
	var area := view._drawer_body.get_parent() as ScrollContainer
	var scrollbar_width := area.get_v_scroll_bar().size.x if area.get_v_scroll_bar().visible else 0.0
	_check(view._drawer_body.size.x <= area.size.x - scrollbar_width + 1.0, "%s 详情栏横向裁切" % file_name)
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().is_empty(): return
	await RenderingServer.frame_post_draw
	var output := OS.get_cmdline_user_args()[0].path_join(file_name)
	_check(root.get_texture().get_image().save_png(output) == OK, "截图保存失败 " + output)


func _check_escort_flags() -> void:
	var canvas := view._canvas
	var original := canvas.capture_view()
	var distant := original.duplicate()
	distant.zoom = 1.25
	distant.near = false
	distant.overview = false
	canvas.restore_view(distant)
	await _capture("escort-distance.png")
	var flags := {}
	for rect: Rect2 in canvas.naval_badges:
		var badge: Dictionary = canvas.naval_badges[rect]
		if badge.hexId == sea:
			flags[badge.unitId] = rect
			_check(canvas._pick_hex_at(rect.get_center()) == sea, "同格旗标点击偏离舰队")
	if _check(flags.has("远征舰队") and flags.has("colonists"), "缺少护航舰队或民船旗标"):
		var fleet: Rect2 = flags["远征舰队"]
		var boat: Rect2 = flags.colonists
		_check(not fleet.intersects(boat) and fleet.merge(boat).size.y <= canvas.zoom_level * HexMapView.HEX_SIZE, "远景旗标重叠或超出海格中心区域")
	canvas.restore_view(original)


func _test_controls() -> void:
	view._on_left_clicked(port, false)
	if not _check(_button("BoardFleet") != null and _button("BoardFleet").disabled, "空位不能跨舰队相加"): return
	_check("需 150 运力" in _text() and "还差 140" in _text() and "舰队尚在港外" in _text(), "缺少运力或入港提示")
	_check(not view._canvas.fleets_by_hex.has(hidden_sea), "迷雾泄漏外国舰队")
	if not _press("Shipyard"): return
	await _capture("shipyard.png")
	var art := view.find_child("ShipIllustration", true, false) as Control
	_check(art != null and art.custom_minimum_size.y == IronTheme.px(88), "舰船插画应只缩放一次")
	if not _press("Build_sloop"): return
	_check(state.shipOrders.size() == 1 and "还需 1 月" in _text(), "造船订单未显示")
	if not _press("DockFleet"): return
	if not _check(view._destination == port and view._order_accept.text == "确认入港", "港外入港指令未预览"): return
	view._confirm_order()
	_check(view._active_fleet_id == "远征舰队" and view._selected_hex_id == port, "入港未跟随舰队")
	if not _press("BoardLegion"): return
	if not _check(state.legions[0].get("fleetId") == "远征舰队", "舰队侧登船失败"): return
	if not _press("CancelBoard"): return
	view._on_left_clicked(port, false)
	if not _press("BoardFleet"): return
	_check(view._active_fleet_id == "远征舰队" and not view._canvas.player_legions_by_hex.has(port), "乘员未由舰队接管")
	if not _press("FleetManifest"): return
	_check("全部阵亡" in _text() and "庄园卫队" in _text(), "缺少逐船分配或风险")
	await _capture("harbor.png")
	if not _press("EscortColonists"): return
	view._locate_colony()
	var previous := hash(state)
	view._on_right_clicked(sea, Vector2.ZERO)
	_check(hash(state) == previous, "右键绕过集结")
	if not _press("EmbarkColonists"): return
	_check(view._canvas.sea_targets.move.has(sea), "可出港海格未高亮")
	view._on_left_clicked(sea, false)
	_check(view._destination == sea and "5 金" in view._order_label.text and "27 人" in view._order_detail.text, "出海费用或人员预览错误")
	await _capture("embark.png")
	view._close_order()
	_check(hash(state) == previous and view._canvas.sea_targets.is_empty(), "取消租船修改状态")
	var gold := int(state.resources.gold)
	if not _press("EmbarkColonists"): return
	view._on_right_clicked(sea, Vector2.ZERO)
	view._confirm_order()
	if not _check(state.colonists.hexId == sea and state.colonists.people == 27 and state.resources.gold == gold - 5, "租船结算错误"): return
	_check(view._canvas.boats_by_hex.has(sea) and view._canvas.fleets_by_hex[sea].size() == 1, "民船混入军舰或未同格护航")
	view.focus_fleet("远征舰队")
	var figures := Layout.figures_at(view._canvas, view._canvas.hex_by_id[sea])
	for kind in ["vessel_galley", "vessel_transport", "vessel_civilian"]:
		_check(figures.any(func(figure: Array) -> bool: return figure[0] == kind), "沙盘缺少船模 " + kind)
	await _capture("escort.png")
	if DisplayServer.get_name() != "headless":
		if IronTheme.ui_scale == 2.0: await _check_escort_flags()
		view._switch_view("relief")
		await create_timer(0.85).timeout
		await _capture("fleet-relief.png")
		var stage = view._canvas.relief
		if not _check(stage != null and stage._tiles.has(sea), "未渲染沙盘"): return
		for key in Navy.SHIPS:
			_check(stage._meshes.has("vessel_" + key), "缺少舰船模型 " + key)
		_check(stage._meshes.has("building_shipyard"), "缺少船厂模型")
	if not _press("EscortColonists"): return
	if not _press("LandFleet"): return
	view._on_left_clicked(coast, false)
	_check(view._destination == coast and view._landing_ids == ["private"], "登陆未选中指定军团")
	view._confirm_order()
	_check(not state.legions[0].isEmbarked and state.legions[0].hexId == coast and view._active_fleet().hexId == sea, "登陆未实现人船分离")
	view._on_right_clicked(port, Vector2.ZERO)
	_check(view._canvas.draft_route == [sea, port], "返航路线错误")
	view._confirm_order()
	_check(view._active_fleet().march == [port], "机动耗尽后未保留跨月航线")
	view._order_close.pressed.emit()
	_check(view._active_fleet().march.is_empty(), "停止航行未生效")


func _test_harbor() -> void:
	_fixture()
	state.fleets[1].hexId = port
	state.fleets[1].ships[0].hp = 70
	view.update_view(state, port, true)
	view._on_left_clicked(port, false)
	if not _press("PortSplit"): return
	var unit := _button("SplitType") as OptionButton
	var count := view._drawer_body.find_child("SplitCount", true, false) as SpinBox
	if not _check(unit != null and count != null and unit.item_count == 2, "分兵未按实有兵种显示"): return
	for i in unit.item_count:
		if unit.get_item_metadata(i) == "cavalry":
			unit.select(i)
			unit.item_selected.emit(i)
	count.value = 5
	_check("原军团还需 135" in _text(), "分兵未计入兵种运力")
	await _capture("split.png")
	if not _press("SplitLegion"): return
	if not _check(state.legions[0].units.cavalry == 15 and view._canvas.player_legions_by_hex[port].size() == 2, "港内分兵或新编失败"): return
	if not _press("PortSplit"): return
	var receiver := _button("SplitTarget") as OptionButton
	if not _check(receiver.is_item_disabled(0) and receiver.selected == 1, "满编仍可新编或不能调入另一军团"): return
	if not _press("SplitLegion"): return
	_check(state.legions[0].size == 104, "同港分兵失败")
	view.focus_fleet("远征舰队")
	if not _press("RepairFleet"): return
	_check(view._active_fleet().ships[0].hp == 100, "维修未生效")
	var tactic := _button("FleetTactic") as OptionButton
	tactic.item_selected.emit(3)
	_check(view._active_fleet().tactic == "protect", "战术未生效")
	if not _press("FleetManifest"): return
	var name_edit := view._drawer_body.find_child("FleetName", true, false) as LineEdit
	name_edit.text = "护航队"
	if not _press("RenameFleet"): return
	_check(view._active_fleet().name == "护航队", "舰队改名失败")
	if not _press("FleetManifest"): return
	if not _press("SelectShip"): return
	var destination := _button("TransferTarget") as OptionButton
	destination.select(0)
	if not _press("TransferShips"): return
	if not _check(state.fleets.size() == 4 and view._active_fleet().ships.size() == 1, "拆舰失败"): return
	_check(_button("EscortColonists").disabled, "纯运输船不应能护航")
	var detached: String = state.fleets.back().id
	view.focus_fleet(detached)
	if not _press("FleetManifest"): return
	if not _press("SelectShip"): return
	destination = _button("TransferTarget") as OptionButton
	for i in destination.item_count:
		if destination.get_item_metadata(i) == "远征舰队": destination.select(i)
	if not _press("TransferShips"): return
	view.focus_fleet("远征舰队")
	if not _check(state.fleets.size() == 3 and view._active_fleet().ships.size() == 2, "舰队合编失败"): return
	if not _press("BoardLegion") or not _press("BoardLegion"): return
	if not _check(view._naval_controls.landing_ids().size() == 2, "两军团未正确登船"): return
	if not _press("LandingLegion"): return
	if not _press("LandFleet"): return
	_check(view._destination == port and view._order_accept.text == "确认下船" and view._landing_ids.size() == 1, "港内部分卸载预览错误")
	view._confirm_order()
	_check(Navy.passengers(state, view._active_fleet()).size() == 1, "逐军团下船失败")
	state.fleets.append(_fleet("海盗舰队", sea, "raiders", ["sloop"]))
	view.update_view(state, port)
	view._on_right_clicked(sea, Vector2.ZERO)
	_check(view._canvas.draft_danger == [sea] and "海盗舰队" in view._order_detail.text and "全部阵亡" in view._order_detail.text, "缺少可见敌舰和沉船警示")
	view._close_order()


func _test_civilian() -> void:
	_fixture()
	state.fleets.clear()
	state.districts[0].buildings.pop_back()
	state.colonists["seaPlan"] = [sea, coast]
	state.resources.gold = 4
	view.update_view(state, port, true)
	view._locate_colony()
	if not _check(_button("EmbarkColonists").disabled and "国库不足 5 金" in _text(), "缺金时仍可集结"): return
	state.resources.gold = 5
	view.update_view(state, port)
	if not _press("EmbarkColonists"): return
	_check(view._destination == sea and "沿原航线" in view._order_detail.text, "未载入原定首格")
	view._close_order()
	if not _press("CancelSeaPlan"): return
	_check(not state.colonists.has("seaPlan") and state.resources.gold == 5, "取消预定航线失败")
	if not _press("EmbarkColonists"): return
	view._on_left_clicked(sea, false)
	view._confirm_order()
	_check(state.resources.gold == 0 and state.colonists.hexId == sea and state.fleets.is_empty(), "没有船厂和军舰时无法独立租船")


func _run() -> void:
	var retina := OS.get_environment("BLACK_IRON_NAVAL_RETINA") == "1"
	root.size = Vector2i(2560, 1440) if retina else Vector2i(1360, 860)
	root.position = Vector2i(-30000, -30000)
	view = HexMapView.new()
	view.theme = IronTheme.build_theme()
	root.add_child(view)
	if retina:
		IronTheme.ui_scale = 2.0
		var scaler := UiScaler.new()
		scaler.attach(view)
		scaler.refresh()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.action_requested.connect(_apply)
	_fixture()
	view.update_view(state, port, true)
	await process_frame
	await _test_harbor()
	_test_civilian()
	_fixture()
	view.update_view(state, port, true)
	await _test_controls()
	state["observer"] = true
	view.use_observer_layout()
	view.update_view(state, hidden_sea, true)
	_check(view._canvas.fleets_by_hex.has(hidden_sea) and not view._map_drawer.visible, "看海未能只读显示舰队")
	view.queue_free()
	await process_frame
	print("海军地图与沙盘验证 ", "通过" if failures == 0 else "%d 项失败" % failures)
	quit(1 if failures else 0)
