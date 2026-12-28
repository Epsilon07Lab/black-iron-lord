extends "res://scripts/map/naval_widgets.gd"
## 港务折页。只保存选择项，重建时从当前国库、队列、名册与生效建筑重新计算指令。
const Navy = preload("res://scripts/engine/navy.gd")
const Academy = preload("res://scripts/engine/naval_academy.gd")
const Tech = preload("res://scripts/engine/tech.gd")
const Illustration = preload("res://scripts/map/ship_illustration.gd")
const Art = preload("res://scripts/ui/court_art.gd")

signal district_requested(district_id: String)

var _state: Dictionary
var _tile: Dictionary
var _tiles: Dictionary
var _prefs: Dictionary


func present(state: Dictionary, tile: Dictionary, tiles: Dictionary, fleets: Array, active: Dictionary, prefs: Dictionary) -> void:
	_state = state
	_tile = tile
	_tiles = tiles
	_prefs = prefs
	name = "NavalOffice"
	var yard := Navy.yard(state, tile.id, "player", tiles)
	var academy := Academy.level(state, tile.id, "player", tiles)
	for order: Dictionary in state.get("shipOrders", []):
		if order.ownerId == "player" and order.hexId == tile.id:
			_text(self, "在建 · %s还需 %d 月" % [Navy.SHIPS[order.type].name, order.monthsLeft], IronTheme.BRONZE_BRIGHT, true)
	var label := "造船厂 %d 级 · 舰种" % yard if yard > 0 else "舰种图鉴 · 未建船厂"
	_section(label, "Shipyard", _shipyard.bind(yard))
	label = "海军学院 %d 级 · 将领" % academy if academy > 0 else "海军将领 · 任免"
	_section(label, "NavalAcademy", _academy.bind(academy, fleets, active))


func _section(caption: String, key: String, populate: Callable) -> void:
	_fold(self, caption, key, _prefs.get(key, false), func(open: bool, body: VBoxContainer) -> void:
		_prefs[key] = open
		if open and body.get_child_count() == 0: populate.call(body)
	)


func _go_build(parent: Container, button_id: String) -> void:
	if _tile.get("districtId") != null:
		var build := _button(parent, "前往区块建设", "ghost", button_id)
		build.pressed.connect(district_requested.emit.bind(_tile.districtId))


func _shipyard(parent: Container, level: int) -> void:
	if level == 0:
		_text(parent, "本港可装卸、停泊和租船。造船与维修需要造船厂。")
		_go_build(parent, "BuildShipyard")
	var types := Navy.catalog(_state)
	var picker := _selector(parent, "ShipType")
	for kind: String in types:
		var issue := Navy.build_issue(_state, _tile.id, kind, "player", _tiles)
		picker.add_item(Navy.SHIPS[kind].name + (" · 受限" if not issue.is_empty() else ""))
		picker.set_item_metadata(picker.item_count - 1, kind)
		picker.set_item_tooltip(picker.item_count - 1, issue if not issue.is_empty() else Navy.SHIPS[kind].desc)
		if kind == _prefs.get("ship"): picker.select(picker.item_count - 1)
	var card := VBoxContainer.new()
	parent.add_child(card)
	picker.item_selected.connect(func(index: int) -> void:
		_prefs.ship = types[index]
		_show_ship(card, types[index])
	)
	_show_ship(card, types[picker.selected])


func _show_ship(card: Container, kind: String) -> void:
	IronTheme.clear_children(card)
	var ship: Dictionary = Navy.SHIPS[kind]
	var art := Illustration.new()
	art.name = "ShipIllustration"
	art.kind = kind
	art.custom_minimum_size.y = IronTheme.px(88)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(art)
	_text(card, "运力 %d · 火力 %d\n防护 %d · 航速 %d" % [ship.capacity, ship.fire, ship.armor, ship.speed], IronTheme.INK_BODY, true)
	_text(card, ship.desc)
	var needs := "造船厂 %d 级" % ship.level
	if ship.has("academy"): needs += " · 海军学院 %d 级" % ship.academy
	if ship.has("requiredTech"): needs += " · " + Tech.tech_name(ship.requiredTech)
	_text(card, needs, IronTheme.STEEL_BRIGHT)
	_text(card, "造价 · " + IronTheme.format_cost(ship.cost), IronTheme.BRONZE_BRIGHT, true)
	_text(card, "工期 %d 月 · 月维护 %d 金" % [ship.months, ship.upkeep])
	var issue := Navy.build_issue(_state, _tile.id, kind, "player", _tiles)
	var order := _button(card, "建造" + str(ship.name), "amber", "Build_" + kind)
	_command(order, {"type":"BUILD_SHIP", "hexId":_tile.id, "shipType":kind}, issue)
	if not issue.is_empty(): _text(card, issue, IronTheme.AMBER)


func _academy(parent: Container, level: int, fleets: Array, active: Dictionary) -> void:
	var roster := Academy.roster(_state)
	var ready := roster.filter(func(officer: Dictionary) -> bool: return Academy.fleet_of(_state, officer.id).is_empty())
	_text(parent, "将领 %d / %d · 待命 %d" % [roster.size(), Academy.capacity(_state), ready.size()], IronTheme.BRONZE_BRIGHT, true)
	if level > 0:
		_training(parent, level)
	else:
		_text(parent, "训练将领需本港建有海军学院。任免可在任一己方港口办理。")
		_go_build(parent, "BuildAcademy")
	if fleets.is_empty():
		_text(parent, "请先将舰队停靠本港，再任命将领。")
		return
	var picker := _selector(parent, "AdmiralFleet")
	if active.get("id", "") != _prefs.get("active", ""):
		_prefs.active = active.get("id", "")
		_prefs.command = _prefs.active
	for fleet: Dictionary in fleets:
		picker.add_item("任免 · " + str(fleet.name))
		picker.set_item_metadata(picker.item_count - 1, fleet.id)
		if fleet.id == _prefs.get("command"): picker.select(picker.item_count - 1)
	var command := VBoxContainer.new()
	parent.add_child(command)
	picker.item_selected.connect(func(index: int) -> void:
		_prefs.command = fleets[index].id
		_appointment(command, fleets[index], ready)
	)
	_appointment(command, fleets[picker.selected], ready)


func _training(parent: Container, level: int) -> void:
	var picker := _selector(parent, "AdmiralSpecialty")
	for key: String in Academy.SPECIALTIES:
		picker.add_item("专长 · " + str(Academy.SPECIALTIES[key].name))
		picker.set_item_metadata(picker.item_count - 1, key)
		if key == _prefs.get("specialty"): picker.select(picker.item_count - 1)
	var info := _text(parent, "")
	var action := {"type":"TRAIN_ADMIRAL", "hexId":_tile.id}
	var update := func(index: int) -> void:
		var specialty: String = picker.get_item_metadata(index)
		_prefs.specialty = specialty
		action.specialty = specialty
		info.text = Academy.SPECIALTIES[specialty].desc + ("。结业时获得 %d 经验。" % (level - 1) if level > 1 else "。")
	picker.item_selected.connect(update)
	update.call(picker.selected)
	var train := _button(parent, "培养将领 · %d 金" % Academy.TRAIN_COST, "amber", "TrainAdmiral")
	var issue := Academy.issue(_state, action)
	_command(train, action, issue)
	if not issue.is_empty(): _text(parent, issue, IronTheme.AMBER)


func _appointment(parent: Container, fleet: Dictionary, ready: Array) -> void:
	IronTheme.clear_children(parent)
	var current := Academy.current(_state, fleet)
	if not current.is_empty():
		var row := Art.admiral_row(parent, str(_state.race), current.specialty)
		_text(row, Academy.describe(current), IronTheme.INK_BODY).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var action := {"type":"RELIEVE_ADMIRAL", "fleetId":fleet.id}
		_command(_button(parent, "卸任 · 归队待命", "ghost", "RelieveAdmiral"), action, Academy.issue(_state, action))
	elif ready.is_empty():
		_text(parent, "暂无待命将领。可培养新人，或让其他停港舰队的将领卸任。")
	else:
		var picker := _selector(parent, "AvailableAdmiral")
		for officer: Dictionary in ready:
			picker.add_item("%s · %s" % [officer.name, Academy.SPECIALTIES[officer.specialty].name])
			picker.set_item_metadata(picker.item_count - 1, officer.id)
		var row := Art.admiral_row(parent, str(_state.race), ready[0].specialty)
		var portrait: TextureRect = row.get_child(0)
		var info := _text(row, Academy.describe(ready[0]), IronTheme.INK_BODY)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var action := {"type":"ASSIGN_ADMIRAL", "fleetId":fleet.id, "admiralId":ready[0].id}
		picker.item_selected.connect(func(index: int) -> void:
			action.admiralId = ready[index].id
			portrait.texture = Art.admiral(str(_state.race), ready[index].specialty)
			info.text = Academy.describe(ready[index])
		)
		_command(_button(parent, "任命舰队将领", "moss", "AssignAdmiral"), action, Academy.issue(_state, action))
