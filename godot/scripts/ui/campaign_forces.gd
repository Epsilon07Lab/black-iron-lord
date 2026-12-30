class_name CampaignForces
extends PanelContainer

## 编组、改名、补员仍归地图的完整编队面板。快捷栏只负责显示和定位。
signal roster_requested
signal layout_changed

var _map: HexMapView
var _header := HBoxContainer.new()
var _scroll := ScrollContainer.new()
var _list := VBoxContainer.new()
var _groups := {}
var _collapsed := {"army": false, "fleet": false}
var _slots: Array[Dictionary] = []
var _selected := ""
var _roster := Button.new()


func setup(view: HexMapView) -> void:
	name = "CampaignForces"
	_map = view
	_map.force_slot_requested.connect(locate)
	_map.selection_changed.connect(_select)
	add_theme_stylebox_override("panel", IronTheme.make_box(Color(IronTheme.BG_PANEL, 0.92), IronTheme.BRONZE_BORDER, 6, 1, 7, 6))
	var body := VBoxContainer.new()
	add_child(body)
	body.add_child(_header)
	for kind: String in _collapsed:
		var button := Button.new()
		button.name = "Toggle_" + kind
		button.tooltip_text = "展开或折叠这组部队"
		IronTheme.style_button(button, "ghost", true)
		_header.add_child(button)
		var group := VBoxContainer.new()
		group.add_theme_constant_override("separation", 3)
		_list.add_child(group)
		_groups[kind] = {"button":button, "list":group}
		button.pressed.connect(func() -> void:
			_collapsed[kind] = not _collapsed[kind]
			_sync_groups()
		)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(gap)
	_roster.name = "OpenRoster"
	_roster.text = "编队 ›"
	_roster.tooltip_text = "编组、改名、自动补员和斥候"
	IronTheme.style_button(_roster, "amber", true)
	_roster.pressed.connect(roster_requested.emit)
	_header.add_child(_roster)
	body.add_child(_scroll)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	_scroll.get_v_scroll_bar().changed.connect(_reveal_selected, CONNECT_DEFERRED)
	_list.add_theme_constant_override("separation", 3)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	_list.minimum_size_changed.connect(layout_changed.emit)
	_list.resized.connect(_reveal_selected, CONNECT_DEFERRED)


func preferred_height(limit: float) -> float:
	var header := get_combined_minimum_size().y
	if not _scroll.visible or _slots.is_empty(): return header
	var gap := _list.get_theme_constant("separation")
	var stride: float = _slots[0].button.get_combined_minimum_size().y + gap
	var count := maxi(1, roundi((limit - header + gap) / stride))
	return header + minf(_list.get_combined_minimum_size().y, count * stride - gap)


func _sync_groups() -> void:
	var any := false
	for kind: String in _groups:
		var group: VBoxContainer = _groups[kind].list
		var button: Button = _groups[kind].button
		var count := group.get_child_count()
		group.visible = count > 0 and not _collapsed[kind]
		any = any or group.visible
		button.visible = count > 0 or (kind == "army" and _slots.is_empty())
		button.disabled = count == 0
		button.text = "%s %d%s" % ["军团" if kind == "army" else "舰队", count, " ▾" if group.visible else " ▸"]
	_scroll.visible = any
	layout_changed.emit()


func reset() -> void:
	_collapsed = {"army":false, "fleet":false}
	_scroll.scroll_vertical = 0
	_selected = ""


func refresh(state: Dictionary, bindings: Dictionary) -> void:
	_slots.clear()
	for group: Dictionary in _groups.values(): IronTheme.clear_children(group.list)
	var engaged := {}
	for report: Dictionary in state.get("battleReports", []):
		if not report.get("playerInvolved", true) or report.get("turn", 0) != state.turn: continue
		var attacker: Dictionary = report.get("attacker", {})
		for side: Dictionary in [attacker] + report.get("defenders", []) + attacker.get("participatingLegions", []):
			engaged[side.get("legionId", "")] = true
	var notices: Array = state.chronicles[0].ledger.get("marchNotices", []) if not state.chronicles.is_empty() else []
	for kind: String in _groups:
		for unit: Dictionary in state.get("fleets" if kind == "fleet" else "legions", []):
			if unit.ownerId != "player" or unit.has("fleetId"): continue
			var status := _status(unit, kind == "fleet", engaged.has(unit.id), notices)
			_add_unit(kind, unit, status, bindings, state)
	_sync_groups()


func _status(unit: Dictionary, fleet: bool, battle: bool, notices: Array) -> Dictionary:
	if not unit.get("march", []).is_empty() or not unit.get("seaPlan", []).is_empty() or unit.get("marchTargetHexId"):
		return {"text":"航行" if fleet else "行军", "color":IronTheme.STEEL_BRIGHT}
	if battle:
		return {"text":"交战", "color":IronTheme.RUST_BRIGHT}
	if fleet and unit.get("blockadeHexId"):
		return {"text":"封锁", "color":IronTheme.BRONZE_BRIGHT}
	for line: String in notices:
		var reason := line.trim_prefix("行军中止 · " + str(unit.name))
		var stopped := reason != line and (reason.begins_with("停在") or reason.begins_with("已离开") or reason.begins_with("驻地遭袭") or reason.begins_with("，"))
		if stopped or (fleet and line.begins_with(str(unit.name) + "遇到风暴")):
			return {"text":"受阻", "color":IronTheme.RUST_BRIGHT, "note":line}
	var ready := int(unit.movesLeft) > 0 if fleet else ActionPreview.is_ready_legion(unit)
	if ready: return {"text":"待命", "color":IronTheme.MOSS_BRIGHT}
	return {"text":"休整" if fleet or unit.size else "空编", "color":IronTheme.INK_SECONDARY}


func _add_unit(kind: String, unit: Dictionary, status: Dictionary, bindings: Dictionary, state: Dictionary) -> void:
	var index := _slots.size() + 1
	var fleet := kind == "fleet"
	var total := "%d 艘" % unit.ships.size() if fleet else "%d 人" % unit.size
	var key := "mapForce%d" % index
	var hint := UserSettings.map_shortcut_label(bindings[key]) if bindings.has(key) else ""
	var button := Button.new()
	button.name = "Force%d" % index
	button.tooltip_text = "%s  ·  %s  ·  %s\n点击定位  %s" % [unit.name, total, status.text, hint]
	if status.has("note"): button.tooltip_text += "\n" + status.note
	if fleet:
		for passenger: Dictionary in Navy.passengers(state, unit):
			button.tooltip_text += "\n搭载 %s  %d 人" % [passenger.name, passenger.size]
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	button.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = IronTheme.px(9)
	row.offset_right = -IronTheme.px(9)
	row.add_child(IronTheme.make_number(str(index), 12, IronTheme.BRONZE_BRIGHT, true))
	var title := IronTheme.make_label(unit.name, 13, IronTheme.INK_PRIMARY, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.clip_text = true
	row.add_child(title)
	row.add_child(IronTheme.make_number(total, 12, IronTheme.INK_BODY))
	row.add_child(IronTheme.make_label(status.text, 12, status.color))
	button.custom_minimum_size = Vector2(0, 32)
	button.pressed.connect(locate.bind(index - 1))
	_groups[kind].list.add_child(button)
	_slots.append({"kind":kind, "id":unit.id, "button":button})
	IronTheme.style_button(button, "selected" if _selected == unit.id else "default", true)


func _select(legion: String, fleet: String) -> void:
	var active := legion if fleet.is_empty() else fleet
	if active == _selected: return
	for slot: Dictionary in _slots:
		if slot.id in [active, _selected]:
			IronTheme.style_button(slot.button, "selected" if slot.id == active else "default", true)
	_selected = active
	_reveal_selected()


# 打开详情窗会压缩部队栏，滚动区完成重排后仍需看得见刚选中的行。
func _reveal_selected() -> void:
	for slot: Dictionary in _slots:
		if slot.id == _selected and slot.button.is_visible_in_tree():
			# 同帧可能连续收到选中、重排和尺寸变化，按列表坐标计算绝对滚动值。
			var row: Button = slot.button
			var top := roundi(row.global_position.y - _list.global_position.y)
			var bottom := top + ceili(row.size.y - _scroll.size.y)
			_scroll.scroll_vertical = clampi(_scroll.scroll_vertical, maxi(0, bottom), top)
			return


func locate(index: int) -> void:
	if index < 0 or index >= _slots.size(): return
	var slot: Dictionary = _slots[index]
	if slot.kind == "fleet": _map.focus_fleet(slot.id)
	else: _map.focus_legion(slot.id)
	_reveal_selected()
