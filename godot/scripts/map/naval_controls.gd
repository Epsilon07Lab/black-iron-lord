extends "res://scripts/map/naval_widgets.gd"
## 港口和海格的共用指令栏。复用地块详情的滚动区，选择变化只重建这一列。
const Navy = preload("res://scripts/engine/navy.gd")
const Ops = preload("res://scripts/engine/naval_ops.gd")
const Sea = preload("res://scripts/engine/sea_control.gd")
const Pirates = preload("res://scripts/engine/piracy.gd")
const TradeControls = preload("res://scripts/map/merchant_controls.gd")
const Academy = preload("res://scripts/engine/naval_academy.gd")
const NavalOffice = preload("res://scripts/map/naval_office.gd")

signal fleet_selected(fleet_id: String)
signal breakout_requested(order: Dictionary)
signal trade_preview_requested(path: Array, danger: Array, route_id: String, frame: bool)
signal route_selected(route_id: String)
signal landing_requested(legion_ids: Array)
signal boarding_requested
signal sailing_requested(target_id: String)
signal district_requested(district_id: String)

var _state: Dictionary
var _tile: Dictionary
var _tiles: Dictionary
var _at_port := false
var _fleets: Array = []
var _landing_checks: Array[CheckBox] = []
var _visible: Dictionary
var _besiegers: Array = []


func present(state: Dictionary, tile: Dictionary, tiles: Dictionary, visible_fleets: Dictionary, legion: Dictionary, active: Dictionary, colonists: bool, visible_now: Dictionary, route_id: String, prefs: Dictionary = {}) -> void:
	_state = state
	_tile = tile
	_tiles = tiles
	_visible = visible_now
	name = "NavalControls"
	add_theme_constant_override("separation", 5)
	if not _visible.has(tile.id):
		_trade_controls(active, route_id)
		return
	_at_port = Navy.port(state, tile.id, "player", tiles)
	var local: Array = visible_fleets.get(tile.id, [])
	_fleets = local.filter(func(f: Dictionary) -> bool: return f.ownerId == "player")
	_waterfront(active)
	if _at_port:
		var office := NavalOffice.new()
		add_child(office)
		office.order_requested.connect(order_requested.emit)
		office.district_requested.connect(district_requested.emit)
		office.present(state, tile, tiles, _fleets, active, prefs)
	if colonists:
		_colonists()
	if _at_port and not legion.is_empty() and legion.hexId == tile.id and legion.size > 0:
		_embark(legion)
	if not active.is_empty() and active.hexId == tile.id:
		_fleet_controls(active)
	_trade_controls(active, route_id)
	# 港内和海面均可有多支舰队，选择某一支不会合并同格其他舰队的运力。
	for fleet: Dictionary in local:
		if fleet.ownerId != "player":
			var owner := str(GameConstants.lookup(state.factions, fleet.ownerId).get("shortName", "海盗"))
			var enemy := Ops.hostile(state, "player", fleet.ownerId)
			_text(self, "%s · %s · %d 艘%s" % [owner, fleet.name, fleet.ships.size(), " · 敌对" if enemy else ""], IronTheme.RUST_BRIGHT if enemy else IronTheme.INK_BODY, true)
			if fleet.get("patrolling", false):
				_text(self, "正在巡逻邻近海域。", IronTheme.AMBER)
			elif fleet.get("blockadeHexId", "") != "":
				var port: String = fleet.blockadeHexId
				_text(self, "封锁" + str(_tiles[port].name) if _visible.has(port) else "执行封锁", IronTheme.AMBER)
			elif fleet.get("escortRouteId", "") != "":
				_text(self, "正在护送商船。")
		elif fleet.id != active.get("id"):
			var select := _button(self, "%s · %d 艘 · 空余 %d" % [fleet.name, fleet.ships.size(), _space(fleet)], "steel", "SelectFleet")
			select.tooltip_text = select.text + " 运力，点击指挥舰队"
			select.pressed.connect(fleet_selected.emit.bind(fleet.id))
	if _at_port:
		_harbor()
	elif tile.terrain != "ocean":
		for pending: Dictionary in state.get("shipOrders", []):
			if pending.ownerId == "player" and pending.hexId == tile.id:
				_text(self, "%s停工 · 港口恢复后还需 %d 月" % [Navy.SHIPS[pending.type].name, pending.monthsLeft], IronTheme.AMBER)
	visible = get_child_count() > 0


func _trade_controls(active: Dictionary, route_id: String) -> void:
	var trade := TradeControls.new()
	add_child(trade)
	trade.order_requested.connect(order_requested.emit)
	trade.preview_requested.connect(trade_preview_requested.emit)
	trade.route_selected.connect(route_selected.emit)
	trade.fleet_selected.connect(fleet_selected.emit)
	trade.present(_state, _tile, _tiles, _at_port, _fleets, active, route_id, _visible.has(_tile.id))


func _space(fleet: Dictionary) -> int:
	return Navy.capacity(fleet) - Navy.used(_state, fleet)


func _adjacent() -> Array:
	var nearby := []
	for id in HexMapEngine.get_neighbor_ids(_tile.q, _tile.r):
		if _tiles.has(id):
			nearby.append(_tiles[id])
	return nearby


func _waterfront(active: Dictionary) -> void:
	if _tile.has("pirateLair"):
		_text(self, "海盗巢穴 · " + _tile.pirateLair.name, IronTheme.RUST_BRIGHT, true)
		_text(self, "击退守船后可原地清剿，缴获 %d 金，耗尽本月机动。" % Pirates.BOUNTY, IronTheme.AMBER)
		if not active.is_empty():
			var issue := Pirates.raid_issue(_state, active, _tile.id)
			var raid := _button(self, "清剿海盗巢穴", "amber", "RaidPirateBase")
			_command(raid, {"type":"RAID_PIRATE_BASE", "fleetId":active.id, "targetHexId":_tile.id}, issue)
			if not issue.is_empty(): _text(self, issue, IronTheme.AMBER)
	if _tile.terrain == "ocean": return
	var battery := Sea.level(_state, _tile.id, "coastal_battery", _tiles)
	var beacon := Sea.level(_state, _tile.id, "lighthouse", _tiles)
	if battery > 0:
		_text(self, "海岸炮台 %d 级 · 每月打击邻海一艘敌船，伤害 %d。" % [battery, Sea.BATTERY_DAMAGE[battery]], IronTheme.STEEL_BRIGHT)
	if beacon > 0:
		_text(self, "灯塔 %d 级 · 照亮 %d 格海域，抵御浓雾减速。" % [beacon, 2 + beacon], IronTheme.STEEL_BRIGHT)
	if not _at_port or not Sea.blocked(_state, _tile.id, "player"): return
	_besiegers = Sea.blockaders(_state, _tile.id, "player")
	_text(self, "港口遭封锁 · 海贸收入减半", IronTheme.RUST_BRIGHT, true)
	_text(self, "常规航行、租船和商船进出暂停。可照常造船、维修和登船。", IronTheme.AMBER)
	for enemy: Dictionary in _besiegers:
		if not _visible.has(enemy.hexId): continue
		var here: Dictionary = _tiles[enemy.hexId]
		_text(self, "%s · %d 艘 · (%d, %d)" % [enemy.name, enemy.ships.size(), here.q, here.r], IronTheme.INK_BODY)
		var armadas := [active] if not active.is_empty() else _fleets
		for fleet: Dictionary in armadas:
			var order := {"type":"BREAK_BLOCKADE", "fleetId":fleet.id, "targetFleetId":enemy.id}
			var why := Sea.issue(_state, order)
			var attack := _button(self, "突围 · " + fleet.name, "amber", "BreakBlockade")
			attack.tooltip_text = "进入封锁海格，与%s交战。沉船时该船上的士兵全部阵亡。" % enemy.name
			attack.disabled = not why.is_empty()
			attack.pressed.connect(breakout_requested.emit.bind(order))
			if attack.disabled: _text(self, why, IronTheme.AMBER)
		var rescuers: Array = _state.fleets.filter(func(f: Dictionary) -> bool:
			return f.ownerId == "player" and _tiles[f.hexId].terrain == "ocean" and not _escorting(f) and Ops.Battle.armed(f)
		)
		if rescuers.is_empty():
			_text(self, "外海武装舰队可驶入封锁海格解围。")
			continue
		_fold(self, "从外海解围", "ReliefFleets", false, _rescue_choices.bind(rescuers, enemy.hexId))


func _rescue_choices(open: bool, box: VBoxContainer, rescuers: Array, target: String) -> void:
	if not open or box.get_child_count() > 0: return
	var ctx := {"hexById":_tiles, "vision":{"visible":_visible}}
	for ally: Dictionary in rescuers:
		var path := Ops.route(_state, ally, target, [], ctx)
		var select := _button(box, ally.name + " · 预览航线", "steel", "RelievePort")
		if path.has("error"):
			select.disabled = true
			_text(box, path.error, IronTheme.AMBER)
			continue
		select.tooltip_text = "距封锁舰队 %d 格，%s" % [path.path.size(), path.risk]
		select.pressed.connect(func() -> void:
			fleet_selected.emit(ally.id)
			sailing_requested.emit(target)
		)


func _escorting(fleet: Dictionary) -> bool:
	return fleet.get("escorting", false) or not str(fleet.get("escortRouteId", "")).is_empty()


func _missions(fleet: Dictionary) -> void:
	if _at_port: return
	var guns := Sea.defended_by(_state, fleet.hexId, fleet.ownerId)
	for post: Dictionary in guns:
		if _visible.has(post.id):
			_text(self, "位于%s海岸炮台射程内" % post.name, IronTheme.RUST_BRIGHT, true)
	if _escorting(fleet): return
	var patrol: bool = fleet.get("patrolling", false)
	var siege := str(fleet.get("blockadeHexId", ""))
	if not siege.is_empty():
		_text(self, "封锁中 · " + str(_tiles[siege].name), IronTheme.AMBER, true)
		_command(_button(self, "解除封锁", "steel", "LiftBlockade"), {"type":"LIFT_BLOCKADE", "fleetId":fleet.id})
	else:
		var action := {"type":"PATROL_FLEET", "fleetId":fleet.id}
		var patrol_button := _button(self, "停止巡逻" if patrol else "巡逻邻海 · 结束机动", "selected" if patrol else "steel", "PatrolFleet")
		patrol_button.tooltip_text = "守卫邻近海格，每月最多主动拦截一次。开始巡逻会取消原航线并结束本月机动。"
		_command(patrol_button, action, Sea.issue(_state, action))
		if patrol:
			_text(self, "巡逻中 · 每月最多拦截一次邻海敌舰。", IronTheme.MOSS_BRIGHT)
		for h: Dictionary in _adjacent():
			if not _visible.has(h.id) or h.terrain == "ocean" or h.ownerId == null or h.ownerId == "player": continue
			if not Navy.port(_state, h.id, h.ownerId, _tiles): continue
			var blockade := {"type":"BLOCKADE_PORT", "fleetId":fleet.id, "targetHexId":h.id}
			var issue := Sea.issue(_state, blockade)
			var button := _button(self, "封锁 · " + h.name, "amber", "BlockadePort")
			button.tooltip_text = "封锁交战国港口，结束本月机动。须至少 2 艘战舰、总火力不低于 5。"
			_command(button, blockade, issue)
			_text(self, issue if button.disabled else "封锁后本月机动归零。", IronTheme.AMBER if button.disabled else IronTheme.INK_SECONDARY)
	if patrol or not siege.is_empty(): _text(self, "独立航行会解除当前任务。")


func _colonists() -> void:
	var team: Dictionary = _state.colonists
	if _tile.terrain == "ocean":
		var guard := _fleets.filter(func(f: Dictionary) -> bool: return f.get("escorting", false))
		_text(self, "民船 · %s" % ("暂无护航" if guard.is_empty() else guard[0].name + "护航中"), IronTheme.AMBER if guard.is_empty() else IronTheme.MOSS_BRIGHT, true)
		return
	if not _at_port:
		if HexMapEngine.is_coastal_hex(_tile, _tiles):
			var port := Ops.nearest_port(_state, _tile.id)
			_text(self, "这里不能出海。" + ("请先建成贸易港。" if port.is_empty() else "最近可用港口为%s。" % port), IronTheme.AMBER)
		return
	var fare := TerritoryEngine.SEA_FARE
	var rent := _button(self, "集结入海 · %d 金" % fare, "primary", "EmbarkColonists")
	var reason := ""
	if not _besiegers.is_empty():
		reason = "先解除港口封锁才能租船。"
	elif team.movesLeft <= 0:
		reason = "本月已移动，下月可租民船。"
	elif _state.resources.gold < fare:
		reason = "国库不足 %d 金。" % fare
	rent.disabled = not reason.is_empty()
	rent.pressed.connect(boarding_requested.emit)
	_text(self, reason if not reason.is_empty() else "选定相邻海格并确认时付费，无需军舰。", IronTheme.AMBER if rent.disabled else IronTheme.INK_SECONDARY)
	if not team.get("seaPlan", []).is_empty():
		var first: Dictionary = _tiles[team.seaPlan[0]]
		_text(self, "原航线首格 (%d, %d) · 集结后可确认或改选" % [first.q, first.r], IronTheme.STEEL_BRIGHT)
		_command(_button(self, "取消原航线", "ghost", "CancelSeaPlan"), {"type":"CANCEL_MARCH", "unitKind":"colonists", "unitId":"colonists"})


func _harbor() -> void:
	var outside := []
	var sea_ids := _adjacent().filter(func(h: Dictionary) -> bool: return h.terrain == "ocean").map(func(h: Dictionary): return h.id)
	for fleet: Dictionary in _state.get("fleets", []):
		if fleet.ownerId == "player" and fleet.hexId in sea_ids:
			outside.append(fleet)
	if not outside.is_empty():
		_text(self, "舰队尚在港外 · 入港后可登船", IronTheme.AMBER, true)
		for fleet: Dictionary in outside:
			var row := HBoxContainer.new()
			add_child(row)
			var select := _button(row, "%s · 定位" % fleet.name, "ghost", "LocateOffshore")
			select.pressed.connect(fleet_selected.emit.bind(fleet.id))
			var dock := _button(row, "入港", "steel", "DockFleet")
			dock.clip_text = false
			dock.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			dock.size_flags_horizontal = Control.SIZE_SHRINK_END
			dock.disabled = _escorting(fleet) or not _besiegers.is_empty()
			if dock.disabled: dock.tooltip_text = "港口遭封锁。" if not _besiegers.is_empty() else "入港前请先解除护航。"
			dock.pressed.connect(func() -> void:
				fleet_selected.emit(fleet.id)
				sailing_requested.emit(_tile.id)
			)
	if _fleets.is_empty() and outside.is_empty():
		_text(self, "港内暂无舰队", IronTheme.INK_MUTED)


func _composition(units: Dictionary) -> String:
	var parts: PackedStringArray = []
	for type: String in units:
		var amount := int(units[type])
		if amount > 0:
			parts.append("%s %d×%d" % [WorldLore.unit_name(type, _state.race), amount, Navy.weight(type, _state.race)])
	return " · ".join(parts)


func _embark(legion: Dictionary) -> void:
	var cost := Navy.load_cost(_state, legion)
	_text(self, "%s\n%d 人 · 需 %d 运力" % [legion.name, legion.size, cost], IronTheme.BRONZE_BRIGHT, true)
	_text(_fold(self, "按兵种查看运力", "BoardWeights"), _composition(legion.units))
	var candidates := []
	for fleet: Dictionary in _fleets:
		candidates.append({"fleet":fleet, "reason":Navy.board_issue(_state, legion, fleet, _tiles), "space":_space(fleet), "speed":Navy.speed(fleet)})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.reason.is_empty() != b.reason.is_empty(): return a.reason.is_empty()
		if a.space == b.space: return a.speed > b.speed
		return a.space > b.space
	)
	for choice: Dictionary in candidates:
		var fleet: Dictionary = choice.fleet
		var embark := _button(self, "登船 · " + fleet.name, "primary", "BoardFleet")
		_command(embark, {"type":"BOARD_FLEET", "legionId":legion.id, "fleetId":fleet.id}, choice.reason)
		_text(self, "空余 %d / %d · 月行 %d 格" % [choice.space, Navy.capacity(fleet), choice.speed])
		if embark.disabled:
			_text(self, choice.reason, IronTheme.AMBER)
	if legion.size > 1:
		var body := _fold(self, "港内分兵", "PortSplit")
		body.visibility_changed.connect(func() -> void:
			if body.is_visible_in_tree() and body.get_child_count() == 0:
				_split_controls(body, legion)
		)


func _split_controls(body: VBoxContainer, source: Dictionary) -> void:
	_text(body, "原军团至少留 1 人。分兵后双方原有行军计划取消。")
	var unit := _selector(body, "SplitType")
	for kind: String in source.units:
		if source.units[kind] <= 0: continue
		unit.add_item("%s · %d 名 · 每人 %d" % [WorldLore.unit_name(kind, _state.race), source.units[kind], Navy.weight(kind, _state.race)])
		unit.set_item_metadata(unit.item_count - 1, kind)
	var target := _selector(body, "SplitTarget")
	var blocked := TurnEngine.split_issue(_state, source, unit.get_selected_metadata(), 1, "")
	target.add_item("新编军团" if blocked.is_empty() else "新编军团 · 编制已满")
	target.set_item_metadata(0, "")
	target.set_item_disabled(0, not blocked.is_empty())
	for army: Dictionary in _state.legions:
		if army.ownerId != "player" or army.id == source.id or army.isEmbarked or army.hexId != source.hexId: continue
		var room: int = MilitaryEngine.get_legion_capacity(army, _state) - army.size
		target.add_item("调入%s · 余 %d" % [army.name, maxi(0, room)])
		var idx := target.item_count - 1
		target.set_item_metadata(idx, army.id)
		target.set_item_disabled(idx, room <= 0)
		if target.is_item_disabled(target.selected) and room > 0:
			target.select(idx)
	var count := SpinBox.new()
	count.name = "SplitCount"
	count.min_value = 1
	count.prefix = "调出"
	count.suffix = "人"
	count.add_theme_font_size_override("font_size", IronTheme.scaled_font_size(12))
	body.add_child(count)
	var preview := _text(body, "")
	var apply := _button(body, "确认分兵", "amber", "SplitLegion")
	var refresh := func() -> void:
		var kind: String = unit.get_selected_metadata()
		count.max_value = mini(source.size - 1, source.units[kind])
		var amount := int(count.value)
		var reason := TurnEngine.split_issue(_state, source, kind, amount, target.get_selected_metadata())
		apply.disabled = not reason.is_empty()
		var weight := amount * Navy.weight(kind, _state.race)
		preview.text = reason if apply.disabled else "调出需 %d 运力 · 原军团还需 %d" % [weight, Navy.load_cost(_state, source) - weight]
		preview.add_theme_color_override("font_color", IronTheme.AMBER if apply.disabled else IronTheme.INK_BODY)
	unit.item_selected.connect(func(_index: int) -> void: refresh.call())
	target.item_selected.connect(func(_index: int) -> void: refresh.call())
	count.value_changed.connect(func(_value: float) -> void: refresh.call())
	apply.pressed.connect(func() -> void:
		count.apply()
		if not apply.disabled:
			order_requested.emit({"type":"SPLIT_AT_PORT", "legionId":source.id, "unitType":unit.get_selected_metadata(), "count":int(count.value), "targetLegionId":target.get_selected_metadata()})
	)
	refresh.call()


func _fleet_controls(fleet: Dictionary) -> void:
	_text(self, "%s · %d 艘%s" % [fleet.name, fleet.ships.size(), " · 停泊中" if _at_port else ""], IronTheme.BRONZE_BRIGHT, true)
	_text(self, "剩余运力 %d / %d · 机动 %d / %d" % [_space(fleet), Navy.capacity(fleet), fleet.movesLeft, Navy.speed(fleet)], IronTheme.INK_BODY)
	var officer := Academy.current(_state, fleet)
	if not officer.is_empty():
		var commander := _text(self, "将领 · " + Academy.describe(officer), IronTheme.BRONZE_BRIGHT)
		commander.tooltip_text = Academy.SPECIALTIES[officer.specialty].desc
	var supplies := Navy.supply_status(fleet)
	if not supplies.is_empty():
		_text(self, supplies, IronTheme.STEEL_BRIGHT).tooltip_text = Navy.SHIPS.supply.desc
	if fleet.get("unpaid", false):
		_text(self, "军费欠付，战备降低，暂不能维修。", IronTheme.AMBER)
	if not _escorting(fleet) and _besiegers.is_empty():
		if OS.get_name() == "macOS":
			var plan := "规划航线" if fleet.get("march", []).is_empty() else "更改航线"
			_text(self, "点「%s」后选择海格或己方港口，也可用触控板双指点按目标（右键）。" % plan)
		else:
			_text(self, "右键海格或己方港口规划航线。")
	if not _at_port and not _escorting(fleet):
		for h: Dictionary in _adjacent():
			if Navy.port(_state, h.id, "player", _tiles):
				var dock := _button(self, "入港 · " + h.name, "steel", "DockFleet")
				dock.disabled = Sea.blocked(_state, h.id, "player")
				if dock.disabled: dock.tooltip_text = "请先解除该港封锁。"
				dock.pressed.connect(sailing_requested.emit.bind(h.id))
	var tactic := _selector(self, "FleetTactic")
	var fire_issue := Navy.fire_issue(fleet)
	for key: String in Ops.TACTICS:
		tactic.add_item("战术 · " + Ops.TACTICS[key])
		if key == "fire_attack":
			tactic.set_item_disabled(tactic.item_count - 1, not fire_issue.is_empty())
			tactic.set_item_tooltip(tactic.item_count - 1, fire_issue if not fire_issue.is_empty() else Navy.SHIPS.fireship.desc)
		if fleet.get("tactic", "balanced") == key:
			tactic.select(tactic.item_count - 1)
	tactic.item_selected.connect(func(index: int) -> void:
		order_requested.emit({"type":"FLEET_TACTIC", "fleetId":fleet.id, "tactic":Ops.TACTICS.keys()[index]})
	)
	if fleet.get("tactic") == "fire_attack":
		_text(self, "下次交战将消耗 1 艘火攻船，随后恢复均衡。避战成功不消耗。", IronTheme.AMBER, true)
	elif fleet.ships.any(func(s: Dictionary) -> bool: return s.type == "fireship"):
		_text(self, "战术可选火攻 · 交战时消耗 1 艘火攻船。" if fire_issue.is_empty() else fire_issue, IronTheme.AMBER)
	_missions(fleet)
	if _state.get("colonists", {}).get("hexId") == _tile.id or fleet.get("escorting", false):
		var escorting: bool = fleet.get("escorting", false)
		var escort := _button(self, "解除护航" if escorting else "护航殖民队", "selected" if escorting else "moss", "EscortColonists")
		escort.tooltip_text = "与殖民队同格同行，由殖民队下达移动命令。"
		var unavailable := ""
		if not escorting:
			if _escorting(fleet) or fleet.get("patrolling", false) or fleet.get("blockadeHexId", "") != "":
				unavailable = "请先解除舰队现有任务。"
			elif not Ops.Battle.armed(fleet):
				unavailable = "护航至少需要一艘有火力的战舰。"
			elif _fleets.any(func(f: Dictionary) -> bool: return f.get("escorting", false)):
				unavailable = "殖民队已有护航舰队。"
		_command(escort, {"type":"ESCORT_COLONISTS", "fleetId":fleet.id}, unavailable)
		if escorting:
			_text(self, "正在护航，请选中殖民队下达航行命令。", IronTheme.MOSS_BRIGHT)
	var passengers := Navy.passengers(_state, fleet)
	if not passengers.is_empty():
		var support := Sea.support(_state, fleet)
		if support > 0:
			_text(self, "舰炮支援 · 抢滩惩罚减免 %d 个百分点" % support, IronTheme.MOSS_BRIGHT)
		_passengers(passengers)
	if _at_port:
		for legion: Dictionary in _state.legions:
			if legion.ownerId != "player" or legion.hexId != fleet.hexId or legion.has("fleetId") or legion.size <= 0:
				continue
			var embark := _button(self, "登船 · %s · 需 %d" % [legion.name, Navy.load_cost(_state, legion)], "amber", "BoardLegion")
			var reason := Navy.board_issue(_state, legion, fleet, _tiles)
			_command(embark, {"type":"BOARD_FLEET", "legionId":legion.id, "fleetId":fleet.id}, reason)
			if embark.disabled:
				_text(self, reason, IronTheme.AMBER)
		if Navy.repair_cost(fleet) > 0:
			var repair := _button(self, "维修全队 · %d 金" % Navy.repair_cost(fleet), "moss", "RepairFleet")
			_command(repair, {"type":"REPAIR_FLEET", "fleetId":fleet.id}, Navy.repair_issue(_state, fleet, _tiles))
	_ships(fleet)


func _passengers(passengers: Array) -> void:
	_text(self, "勾选下船军团 · 上岸后本月陆地机动归零", IronTheme.INK_BODY)
	for army: Dictionary in passengers:
		var check := CheckBox.new()
		check.name = "LandingLegion"
		check.text = army.name
		check.tooltip_text = army.name
		check.clip_text = true
		check.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		check.add_theme_font_size_override("font_size", IronTheme.scaled_font_size(12))
		check.set_meta("legion_id", army.id)
		check.button_pressed = true
		add_child(check)
		_landing_checks.append(check)
		_text(self, "%d 人 · 占用 %d 运力" % [army.size, Navy.load_cost(_state, army)], IronTheme.INK_BODY)
		if Navy.can_cancel(_state, army, _tiles):
			var revoke := _button(self, "撤销登船 · " + army.name, "ghost", "CancelBoard")
			revoke.tooltip_text = "尚未离港，可撤销并恢复登船前的机动。"
			_command(revoke, {"type":"CANCEL_BOARD", "legionId":army.id})
	var land := _button(self, "在本港下船" if _at_port else "选择登陆地点", "primary", "LandFleet")
	land.tooltip_text = "可逐军团或同时下船。舰队保留航行机动，本月不能再装载。"
	land.pressed.connect(func() -> void: landing_requested.emit(landing_ids()))
	for check in _landing_checks:
		check.toggled.connect(func(_on: bool) -> void: land.disabled = landing_ids().is_empty())


func landing_ids() -> Array:
	var ids := []
	for check in _landing_checks:
		if check.button_pressed:
			ids.append(check.get_meta("legion_id"))
	return ids


func _ships(fleet: Dictionary) -> void:
	var can_transfer := _at_port and not fleet.has("escortRouteId")
	var manifest := _fold(self, "逐船乘员与编组" if can_transfer else "舰船耐久与乘员", "FleetManifest")
	_text(manifest, "沉船时该船上的士兵全部阵亡。", IronTheme.AMBER)
	var selected: Array[CheckBox] = []
	for i in fleet.ships.size():
		var ship: Dictionary = fleet.ships[i]
		var info: Dictionary = Navy.SHIPS[ship.type]
		var caption := "%d · %s · 耐久 %d" % [i + 1, info.name, ship.hp]
		if can_transfer:
			var check := CheckBox.new()
			check.name = "SelectShip"
			check.text = caption
			check.add_theme_font_size_override("font_size", IronTheme.scaled_font_size(12))
			check.set_meta("ship_id", ship.id)
			manifest.add_child(check)
			selected.append(check)
		else:
			_text(manifest, caption, IronTheme.BRONZE_BRIGHT, true)
		_text(manifest, "运力 %d · 火力 %d · 防护 %d · 航速 %d" % [info.capacity, info.fire, info.armor, info.speed]).tooltip_text = info.desc
		if ship.type == "supply":
			_text(manifest, Navy.supply_status({"ships":[ship]}), IronTheme.STEEL_BRIGHT)
		if ship.type == "fireship":
			_text(manifest, "不能载兵 · 火攻时消耗", IronTheme.AMBER)
			continue
		if ship.cargo.is_empty():
			_text(manifest, "未装载", IronTheme.INK_MUTED)
		for id: String in ship.cargo:
			var army := GameConstants.lookup(_state.legions, id)
			_text(manifest, "%s · %d 人\n%s" % [army.name, MilitaryEngine.size_of(ship.cargo[id]), _composition(ship.cargo[id])], IronTheme.INK_BODY)
	if not can_transfer:
		return
	_text(manifest, "勾选舰船拆分或转移，整队转移即合编。")
	var picker := _selector(manifest, "TransferTarget")
	picker.add_item("拆为新舰队")
	picker.set_item_metadata(0, "")
	for other: Dictionary in _fleets:
		if other.id == fleet.id or other.has("escortRouteId"): continue
		picker.add_item("编入 " + other.name)
		picker.set_item_metadata(picker.item_count - 1, other.id)
	if picker.item_count > 1:
		picker.select(1)
	var transfer := _button(manifest, "转移所选舰船", "amber", "TransferShips")
	transfer.disabled = true
	for check in selected:
		check.toggled.connect(func(_on: bool) -> void:
			transfer.disabled = not selected.any(func(c: CheckBox) -> bool: return c.button_pressed)
		)
	transfer.pressed.connect(func() -> void:
		var ship_ids := []
		for check in selected:
			if check.button_pressed:
				ship_ids.append(check.get_meta("ship_id"))
		order_requested.emit({"type":"TRANSFER_SHIPS", "fleetId":fleet.id, "targetFleetId":picker.get_selected_metadata(), "shipIds":ship_ids})
	)
	var row := HBoxContainer.new()
	manifest.add_child(row)
	var edit := LineEdit.new()
	edit.name = "FleetName"
	edit.text = fleet.name
	edit.max_length = 24
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(edit)
	var rename := _button(row, "改名", "steel", "RenameFleet")
	rename.clip_text = false
	rename.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	rename.size_flags_horizontal = Control.SIZE_SHRINK_END
	rename.pressed.connect(func() -> void:
		order_requested.emit({"type":"RENAME_FLEET", "fleetId":fleet.id, "name":edit.text.strip_edges()})
	)
	edit.text_submitted.connect(func(_text: String) -> void: rename.pressed.emit())
