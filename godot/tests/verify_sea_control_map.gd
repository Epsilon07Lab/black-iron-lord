extends "res://tests/verify_naval_map.gd"
## 海上霸权的指令、地图索引与实际沙盘。复用第一期的固定种子、控件和截图工具。
const Sea = preload("res://scripts/engine/sea_control.gd")
const Trade = preload("res://scripts/engine/sea_trade.gd")
const Markers = preload("res://scripts/map/naval_markers.gd")
const Pirates = preload("res://scripts/engine/piracy.gd")

var rival: String
var west: String


func _setup_harbor(war := false) -> void:
	_fixture()
	var tiles := H.index_hexes(state.hexes)
	var bay: Dictionary = tiles[sea]
	for id: String in H.get_neighbor_ids(bay.q, bay.r):
		if id not in [port, coast, state.districts[1].hexId] and tiles.has(id):
			west = id
			break
	tiles[west].merge({"terrain":"ocean", "nodeType":"none", "ownerId":null, "garrisonPower":0, "name":"外海"}, true)
	for kind in ["coastal_battery", "lighthouse"]:
		state.districts[0].buildings.append(T._active(kind))
	rival = state.factions[0].id
	state.fleets = [_fleet("卫港舰队", port, "player", ["heavy", "heavy", "transport"])]
	state.fleets[0].movesLeft = Navy.speed(state.fleets[0])
	if war:
		WarEngine.start_war(state, "player", rival, {"kind":"reparations", "hexIds":[]}, 0)
		tiles[coast].merge({"ownerId":rival, "npcPort":true, "npcLighthouse":1, "npcBattery":1}, true)
	else:
		tiles[coast]["colony"] = "sea"
	state.seaRoutes = []
	T._refresh(state)


func _test_trade() -> void:
	_setup_harbor()
	var tiles := H.index_hexes(state.hexes)
	tiles[sea]["pirateLair"] = {"name":"暗礁", "nextTurn":state.turn + 6}
	view.update_view(state, port, true)
	var before := hash(state)
	if not _press("SeaTradeOffer"): return
	var picker := _button("RouteDestination") as OptionButton
	if not _check(is_instance_valid(picker), "没有可选商港"): return
	for i in picker.item_count:
		if picker.get_item_metadata(i) == coast:
			picker.select(i)
			picker.item_selected.emit(i)
	_check(view._canvas.trade_preview.get("points") == [port, sea, coast], "商路预览不含两端港口")
	_check(view._canvas.trade_preview.get("danger") == [sea] and "东岸" in _text() and "海盗巢穴「暗礁」" in _text(), "海盗巢穴和货值未标出")
	await _capture("trade-offer.png")
	if not _press("SeaTradeOffer"): return
	_check(view._canvas.trade_preview.is_empty() and hash(state) == before, "收起商路预览改动状态或留下路线")
	if not _press("SeaTradeOffer") or not _press("OpenSeaRoute"): return
	if not _check(state.seaRoutes.size() == 1, "未开辟商路"): return
	var route_id: String = state.seaRoutes[0].id
	view.focus_sea_route(route_id)
	_check(view._canvas.trade_preview.get("id") == route_id and view.is_navy_selected(), "外部定位商路失效")
	if not _press("EscortMerchant"): return
	_check(state.fleets[0].get("escortRouteId") == route_id, "未派出护商军舰")
	view.focus_fleet("卫港舰队")
	view._on_right_clicked(sea, Vector2.ZERO)
	_check(not view._planning and not view._plan_button.visible, "护商时仍可独立航行")
	Trade.month(state)
	T._refresh(state)
	view.update_view(state, port)
	if not _check(state.seaRoutes[0].hexId == sea and view._canvas.merchants_by_hex.has(sea), "商船本月未航行"): return
	view._on_left_clicked(sea, false, "merchant@" + route_id)
	_check(view._selected_hex_id == sea and "商船" in Markers.describe(view._canvas, sea), "地图商船标记无法选中")
	var figures := Layout.figures_at(view._canvas, view._canvas.hex_by_id[sea])
	_check(figures.any(func(item: Array) -> bool: return item[0] == "vessel_merchant"), "沙盘没有实际商船")
	await _capture("merchant.png")
	if DisplayServer.get_name() != "headless":
		view._switch_view("relief")
		await create_timer(0.9).timeout
		await _capture("merchant-relief.png")
		var stage = view._canvas.relief
		if not _check(stage != null and stage._tiles.has(sea), "沙盘未生成商路"): return
		for kind in ["building_lighthouse", "building_coastal_battery", "building_pirate_lair", "vessel_merchant",
				"vessel_pirate_sloop", "vessel_pirate_galley"]:
			_check(stage._meshes.has(kind), "沙盘缺少海权模型 " + kind)
		view._switch_view("flat")
	if not _press("ReleaseMerchant"): return
	_check(not state.fleets[0].has("escortRouteId"), "护商不能解除")
	if not _press("CloseSeaRoute"): return
	_check(state.seaRoutes.size() == 1, "停航未二次确认")
	if not _press("CloseSeaRoute"): return
	_check(state.seaRoutes.is_empty() and not view._canvas.merchants_by_hex.has(sea), "取消航线后商船残留")


func _test_blockade() -> void:
	_setup_harbor(true)
	view.update_view(state, port, true)
	view.focus_fleet("卫港舰队")
	if not _press("BoardLegion"): return
	view._on_right_clicked(sea, Vector2.ZERO)
	_check("炮台" in view._order_detail.text and sea in view._canvas.draft_danger, "海岸炮台未进入航线风险")
	view._confirm_order()
	_check("舰炮支援" in _text() and "海岸炮台" in _text(), "舰炮支援或炮台威胁未显示")
	view._on_right_clicked(coast, Vector2.ZERO)
	_check("舰炮已抵消" in view._order_detail.text and view._order_accept.text == "确认抢滩", "登陆修正缺少实际支援")
	view._close_order()
	if not _press("BlockadePort"): return
	_check(Sea.blocked(state, coast, rival) and view._canvas.sea_sites.get(coast, {}).has("blockade"), "封锁未写入港口与标记")
	await _capture("blockade.png")
	if not _press("LiftBlockade"): return
	_check(not Sea.blocked(state, coast, rival) and not view._canvas.sea_sites.get(coast, {}).has("blockade"), "解除封锁后标记残留")
	_setup_harbor(true)
	state.fleets.append(_fleet("外海援军", west, "player", ["heavy"]))
	var enemy := _fleet("西风舰队", sea, rival, ["ballista", "sloop"])
	enemy["blockadeHexId"] = port
	state.fleets.append(enemy)
	view.update_view(state, port, true)
	view._locate_colony()
	if not _check(_button("EmbarkColonists").disabled and "港口遭封锁" in _text(), "封锁未限制民船"): return
	if not _press("ReliefFleets"): return
	await _capture("relief-orders.png")
	if not _press("RelievePort"): return
	_check(view._active_fleet_id == "外海援军" and view._destination == sea, "外海解围没有定位封锁海格 %s→%s，舰队 %s，航线 %s" % [west, sea, view._active_fleet_id, view._order_detail.text])
	view._close_order()
	view.focus_fleet("卫港舰队")
	var before := hash(state)
	if not _press("BreakBlockade"): return
	_check(view._destination == sea and view._order_accept.text == "确认突围" and hash(state) == before, "突围未先预览敌情")
	await _capture("breakout.png")
	view._confirm_order()
	_check(not Sea.blocked(state, port, "player") and state.fleets[0].hexId == sea, "突围未先击退封锁舰队")


func _test_foreign_harbor() -> void:
	_setup_harbor()
	var tiles := H.index_hexes(state.hexes)
	var here: Dictionary = tiles[sea]
	for i in range(1, 5):
		var id := H.hex_id(here.q + i, here.r)
		tiles[id].merge({"terrain":"ocean", "nodeType":"none", "ownerId":null, "garrisonPower":0}, true)
	var end := H.hex_id(here.q + 5, here.r)
	tiles[end].merge({"name":"外港", "terrain":"plains", "nodeType":"village", "ownerId":rival, "garrisonPower":999, "npcPort":true, "npcBattery":2, "npcLighthouse":2, "explored":true}, true)
	state.factions[0].merge({"hasTradePact":true, "hasAlliance":false, "isVassalOfPlayer":false}, true)
	state.fleets = [_fleet("雾中守船", end, rival, ["heavy"])]
	var result := T.dispatch_action(state, {"type":"OPEN_SEA_ROUTE", "fromHexId":port, "toHexId":end})
	if not _check(result.ok, "外港商路无法开航 " + str(result.error)): return
	state = result.state
	var route: Dictionary = state.seaRoutes[0]
	route.hexId = end
	route.direction = -1
	state.seaRoutes.append({"id":"hidden-abroad", "ownerId":rival, "hexId":end, "value":99, "plundered":false})
	view.update_view(state, port, true)
	view.focus_sea_route(route.id)
	_check(view._selected_hex_id == end and view._canvas.trade_preview.get("id") == route.id, "无法定位外港商船")
	_check(not view._canvas.vision_visible.has(end) and not view._canvas.fleets_by_hex.has(end) and not view._canvas.sea_sites.has(end), "商船泄露外港视野")
	_check(view._canvas.merchants_by_hex[end].size() == 1 and "暂无岸上视野" in _text() and "999" not in _text() and "雾中守船" not in _text() and "海岸炮台" not in _text(), "外港详情泄露外国军情")


func _test_raids() -> void:
	_setup_harbor()
	var tiles := H.index_hexes(state.hexes)
	state.fleets[0].hexId = sea
	view.update_view(state, sea, true)
	view.focus_fleet("卫港舰队")
	if not _press("PatrolFleet"): return
	_check(state.fleets[0].get("patrolling", false) and state.fleets[0].movesLeft == 0, "开始巡逻未结束机动")
	if not _press("PatrolFleet"): return
	_check(not state.fleets[0].get("patrolling", false) and state.fleets[0].movesLeft == 0, "取消巡逻恢复了机动")
	tiles = H.index_hexes(state.hexes)
	tiles[sea]["pirateLair"] = {"name":"黑礁", "nextTurn":state.turn + 5}
	state.fleets.append(_fleet("黑礁海盗", sea, "pirates", ["sloop"]))
	view.update_view(state, sea)
	var figures := Layout.figures_at(view._canvas, tiles[sea])
	_check(figures.any(func(item: Array) -> bool: return item[0] == "vessel_pirate_sloop"), "海盗仍使用普通帆船")
	for kind in ["sloop", "galley"]:
		_check(Markers.appearance({"ownerId":"pirates", "type":kind}) == "pirate_" + kind, "缺少黑帆 " + kind)
		_check(Markers.appearance({"ownerId":rival, "type":kind}) == kind, "普通战舰误用黑帆 " + kind)
	if not _check(_button("RaidPirateBase").disabled, "未击退海盗就能清剿"): return
	state.fleets[1].hexId = west
	view.update_view(state, sea)
	var gold := int(state.resources.gold)
	await _capture("piracy.png")
	if not _press("RaidPirateBase"): return
	_check(state.resources.gold == gold + Pirates.BOUNTY and not view._canvas.sea_sites.has(sea), "清剿收益或标记错误")
	tiles = H.index_hexes(state.hexes)
	tiles[hidden_sea]["pirateLair"] = {"name":"雾岛", "nextTurn":state.turn}
	state.fleets[1].hexId = hidden_sea
	state.seaRoutes = [{"id":"hidden", "ownerId":rival, "hexId":hidden_sea, "value":25, "plundered":false}]
	view.update_view(state, sea)
	_check(not view._canvas.merchants_by_hex.has(hidden_sea) and not view._canvas.sea_sites.has(hidden_sea) and Markers.describe(view._canvas, hidden_sea).is_empty(), "迷雾泄漏海盗或商船")
	state["observer"] = true
	view.use_observer_layout()
	view.update_view(state, hidden_sea, true)
	_check(view._canvas.merchants_by_hex.has(hidden_sea) and view._canvas.sea_sites.has(hidden_sea) and not view._map_drawer.visible, "看海未显示真实海况或开放了指令")


func _run() -> void:
	root.size = Vector2i(1360, 860)
	root.position = Vector2i(-30000, -30000)
	view = HexMapView.new()
	view.theme = IronTheme.build_theme()
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.action_requested.connect(_apply)
	await process_frame
	await _test_trade()
	await _test_blockade()
	_test_foreign_harbor()
	await _test_raids()
	view.queue_free()
	await process_frame
	print("海权地图与沙盘验证 ", "通过" if failures == 0 else "%d 项失败" % failures)
	quit(1 if failures else 0)
