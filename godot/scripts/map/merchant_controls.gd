extends "res://scripts/map/naval_widgets.gd"
## 商路图与商船指令。折叠期间不做寻路，境外只显示本格可见的外邦商船。
const Trade = preload("res://scripts/engine/sea_trade.gd")
const Sea = preload("res://scripts/engine/sea_control.gd")
const Ops = preload("res://scripts/engine/naval_ops.gd")

signal preview_requested(path: Array, danger: Array, route_id: String, frame: bool)
signal route_selected(route_id: String)
signal fleet_selected(fleet_id: String)

var _state: Dictionary
var _tile: Dictionary
var _tiles: Dictionary
var _available_fleets: Array
var _preview_id := ""
var _initializing := true


func present(state: Dictionary, tile: Dictionary, tiles: Dictionary, at_port: bool, fleets: Array, active: Dictionary, route_id: String, visible_now: bool) -> void:
	name = "MerchantControls"
	_state = state
	_tile = tile
	_tiles = tiles
	_available_fleets = fleets
	var outgoing := false
	for route: Dictionary in state.get("seaRoutes", []):
		var local: bool = route.hexId == tile.id
		if route.ownerId != "player":
			if local and visible_now: _foreign(route)
			continue
		var origin: bool = route.fromHexId == tile.id
		outgoing = outgoing or origin
		var guard: bool = active.get("escortRouteId", "") == route.id
		var waiting: bool = route.toOwnerId != "player" and route.hexId == route.toHexId and route.path[-2] == tile.id
		if origin or local or guard or waiting or route.toHexId == tile.id:
			var expand: bool = route_id == route.id or guard or (local and (tile.terrain == "ocean" or not visible_now) and route_id.is_empty() and _preview_id.is_empty())
			_route(route, expand, local or waiting)
	if at_port and not outgoing:
		_fold(self, "开辟海上商路", "SeaTradeOffer", false, _open_offer)
	visible = get_child_count() > 0
	_initializing = false


func _foreign(route: Dictionary) -> void:
	var owner := str(GameConstants.lookup(_state.factions, route.ownerId).get("shortName", "外邦"))
	var hostile := Ops.hostile(_state, "player", route.ownerId)
	var value := 0 if route.plundered else int(route.value)
	_text(self, "%s商船 · 货值 %d 金" % [owner, value], IronTheme.RUST_BRIGHT if hostile else IronTheme.BRONZE_BRIGHT, true)
	if hostile and value > 0 and _tile.terrain == "ocean":
		_text(self, "武装舰队进入该海格并击退护航舰后可掠夺货物。")


func _show(route: Dictionary, danger: Array) -> void:
	_preview_id = str(route.get("id", "offer"))
	# 更新商船位置或进入护商舰队时保留玩家镜头，手动展开才展示完整航路。
	preview_requested.emit(route.path, danger, _preview_id, not _initializing)


func _hide(id: String) -> void:
	if _preview_id != id: return
	_preview_id = ""
	preview_requested.emit([], [], "", false)


func _travel_info(label: Label, route: Dictionary) -> void:
	var length := int(route.path.size()) - 1
	var risk := "暂无已知威胁" if route.danger.is_empty() else "危险航段 %d 格 · %s" % [route.danger.size(), route.risk]
	label.text = "%s → %s\n每程 %d 金 · %d 个月\n%s" % [_tiles[route.get("fromHexId", _tile.id)].name, _tiles[route.toHexId].name, route.value, length, risk]
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.max_lines_visible = 6
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = label.text + "\n正常单程时间，不含封锁、拦截等停航时间。"
	label.add_theme_color_override("font_color", IronTheme.AMBER if not route.danger.is_empty() else IronTheme.INK_BODY)


func _open_offer(open: bool, box: VBoxContainer) -> void:
	if not open:
		_hide("offer")
		return
	IronTheme.clear_children(box)
	if Sea.blocked(_state, _tile.id, "player"):
		_text(box, "请先解围，恢复商船通行。", IronTheme.AMBER)
		return
	var options := Trade.candidates(_state, _tile.id)
	if options.is_empty():
		_text(box, "暂无可通航的目的港。请探索连通海域，寻找其他友好港口。", IronTheme.AMBER)
		return
	_text(box, "选择目的港预览航线。开航免费，每月一格，抵港结算。")
	var picker := _selector(box, "RouteDestination")
	for candidate: Dictionary in options:
		var dest: Dictionary = _tiles[candidate.toHexId]
		var owner := "我方" if dest.ownerId == "player" else str(GameConstants.lookup(_state.factions, dest.ownerId).get("shortName", "外邦"))
		picker.add_item("%s · %s · %d 金" % [owner, dest.name, candidate.value])
		picker.set_item_metadata(picker.item_count - 1, dest.id)
	var info := _text(box, "")
	var refresh := func(index: int) -> void:
		var selected: Dictionary = options[index]
		_travel_info(info, selected)
		_show(selected, selected.danger)
	picker.item_selected.connect(refresh)
	refresh.call(0)
	var start := _button(box, "确认开航", "amber", "OpenSeaRoute")
	start.pressed.connect(func() -> void:
		order_requested.emit({"type":"OPEN_SEA_ROUTE", "fromHexId":_tile.id, "toHexId":picker.get_selected_metadata()})
	)


func _route(route: Dictionary, expanded: bool, can_meet: bool) -> void:
	var caption := "商路 · %s · %d 金" % [_tiles[route.toHexId].name, route.value]
	_fold(self, caption, "MerchantRoute", expanded, _show_route.bind(route, can_meet))


func _show_route(on: bool, box: VBoxContainer, route: Dictionary, can_meet: bool) -> void:
	if not on:
		_hide(route.id)
		return
	var risks := Sea.dangers(_state, route.path, "player", {"hexById":_tiles})
	_show(route, risks.danger)
	IronTheme.clear_children(box)
	_travel_info(_text(box, "", IronTheme.INK_BODY, true), route.merged(risks))
	_text(box, Trade.status(_state, route), IronTheme.AMBER if route.plundered else IronTheme.INK_BODY)
	var locate := _button(box, "定位商船", "steel", "LocateMerchant")
	locate.pressed.connect(route_selected.emit.bind(route.id))
	var guards: Array = _state.fleets.filter(func(f: Dictionary) -> bool: return f.ownerId == "player" and f.get("escortRouteId") == route.id)
	if not guards.is_empty():
		var guard: Dictionary = guards[0]
		var escort := _button(box, "护商 · " + guard.name, "moss", "LocateEscort")
		escort.pressed.connect(fleet_selected.emit.bind(guard.id))
		_command(_button(box, "解除护商", "ghost", "ReleaseMerchant"), {"type":"ESCORT_MERCHANT", "fleetId":guard.id, "routeId":route.id})
	else:
		var foreign: bool = route.toOwnerId != "player" and route.hexId == route.toHexId
		var ships := _available_fleets
		if foreign:
			var meeting: Dictionary = _tiles[route.path[-2]]
			_text(box, "商船停靠外港，空载战舰可在港外 (%d, %d) 接应。" % [meeting.q, meeting.r], IronTheme.AMBER)
			ships = _state.fleets.filter(func(f: Dictionary) -> bool: return f.ownerId == "player" and f.hexId == meeting.id)
		else:
			_text(box, "将空载战舰调至商船所在格可派出护商。", IronTheme.AMBER)
		if can_meet:
			for fleet: Dictionary in ships:
				var reason := Trade.escort_issue(_state, fleet, route)
				var escort := _button(box, "派遣护商 · " + fleet.name, "moss", "EscortMerchant")
				_command(escort, {"type":"ESCORT_MERCHANT", "fleetId":fleet.id, "routeId":route.id}, reason)
				if escort.disabled: _text(box, reason, IronTheme.INK_SECONDARY)
	var close := _button(box, "停运并取消商路", "ghost", "CloseSeaRoute")
	close.pressed.connect(func() -> void:
		if not close.get_meta("confirm", false):
			close.text = "确认取消 · 货物不结算"
			close.set_meta("confirm", true)
			return
		order_requested.emit({"type":"CLOSE_SEA_ROUTE", "routeId":route.id})
	)
