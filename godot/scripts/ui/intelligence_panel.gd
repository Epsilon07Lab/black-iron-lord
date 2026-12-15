class_name IntelligencePanel
extends PanelContainer

# ============================================================================
# 情报官 · 本月军情：常驻战场旁，按年月回看玩家相关战事与占领消息
# ============================================================================

signal locate_requested(hex_id: String)
signal view_report_requested(report: Dictionary)

var _state: Dictionary = {}
var _view_year: int = 1952
var _view_month: int = 3
var _initialized := false
var _root_ready := false
var _month_lbl: Label
var _prev_btn: Button
var _next_btn: Button
var _list_box: VBoxContainer


func _init() -> void:
	custom_minimum_size = Vector2(308, 250)
	size_flags_horizontal = Control.SIZE_FILL
	size_flags_vertical = Control.SIZE_FILL


func _ready() -> void:
	add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER_STRONG, 0, 1, 10, 8))
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	var title := IronTheme.make_label("情报官 · 本月军情", 14, IronTheme.BRONZE_BRIGHT, true)
	root.add_child(title)

	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 6)
	_prev_btn = Button.new()
	_prev_btn.text = "◀"
	_prev_btn.tooltip_text = "上一月"
	IronTheme.style_button(_prev_btn, "default", true)
	_prev_btn.pressed.connect(func() -> void: _step_month(-1))
	nav.add_child(_prev_btn)

	_month_lbl = IronTheme.make_label("", 12, IronTheme.INK_PRIMARY, true)
	_month_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_month_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(_month_lbl)

	_next_btn = Button.new()
	_next_btn.text = "▶"
	_next_btn.tooltip_text = "下一月"
	IronTheme.style_button(_next_btn, "default", true)
	_next_btn.pressed.connect(func() -> void: _step_month(1))
	nav.add_child(_next_btn)
	root.add_child(nav)

	root.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 152)
	root.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_list_box)
	_root_ready = true
	if not _state.is_empty():
		_render()


func reset_for_state(state: Dictionary) -> void:
	_state = state
	var latest := _latest_report_ym(state)
	_view_year = int(latest.get("year", state.get("year", 1952)))
	_view_month = int(latest.get("month", state.get("month", 3)))
	_initialized = true
	_clamp_view()
	_render()


func refresh(state: Dictionary) -> void:
	_state = state
	if not _initialized:
		reset_for_state(state)
		return
	_clamp_view()
	_render()


func focus_month(year: int, month: int) -> void:
	if _state.is_empty():
		return
	_view_year = year
	_view_month = month
	_initialized = true
	_clamp_view()
	_render()


func _latest_report_ym(state: Dictionary) -> Dictionary:
	var reports: Array = state.get("battleReports", []) if state.get("battleReports", []) is Array else []
	for i in range(reports.size() - 1, -1, -1):
		var r: Variant = reports[i]
		if r is Dictionary and bool((r as Dictionary).get("playerInvolved", true)):
			return {"year": int(r.get("year", 0)), "month": int(r.get("month", 1))}
	return {"year": int(state.get("year", 1952)), "month": int(state.get("month", 3))}


func _month_index(year: int, month: int) -> int:
	return year * 12 + (month - 1)


func _from_month_index(idx: int) -> Dictionary:
	return {"year": floori(float(idx) / 12.0), "month": ((idx % 12) + 12) % 12 + 1}


func _bounds() -> Dictionary:
	var cur_y := int(_state.get("year", 1952))
	var cur_m := int(_state.get("month", 3))
	var cur_idx := _month_index(cur_y, cur_m)
	var min_idx := cur_idx - (maxi(1, int(_state.get("turn", 1))) - 1)
	var max_idx := cur_idx
	var reports: Array = _state.get("battleReports", []) if _state.get("battleReports", []) is Array else []
	for r_var in reports:
		if not r_var is Dictionary:
			continue
		var r: Dictionary = r_var
		var idx := _month_index(int(r.get("year", cur_y)), int(r.get("month", cur_m)))
		min_idx = mini(min_idx, idx)
		max_idx = maxi(max_idx, idx)
	var view_idx := _month_index(_view_year, _view_month)
	return {"min": min_idx, "max": max_idx, "view": view_idx}


func _clamp_view() -> void:
	if _state.is_empty():
		return
	var b := _bounds()
	var idx := clampi(int(b["view"]), int(b["min"]), int(b["max"]))
	var ym := _from_month_index(idx)
	_view_year = int(ym["year"])
	_view_month = int(ym["month"])


func _step_month(delta: int) -> void:
	if _state.is_empty():
		return
	var b := _bounds()
	var idx := clampi(int(b["view"]) + delta, int(b["min"]), int(b["max"]))
	var ym := _from_month_index(idx)
	_view_year = int(ym["year"])
	_view_month = int(ym["month"])
	_render()


func _month_reports() -> Array:
	var out: Array = []
	var reports: Array = _state.get("battleReports", []) if _state.get("battleReports", []) is Array else []
	for r_var in reports:
		if not r_var is Dictionary:
			continue
		var r: Dictionary = r_var
		if not bool(r.get("playerInvolved", true)):
			continue
		if int(r.get("year", 0)) == _view_year and int(r.get("month", 0)) == _view_month:
			out.append(r)
	return out


func _render() -> void:
	if not _root_ready:
		return
	var season_key := GameConstants.get_season_by_month(clampi(_view_month, 1, 12))
	var season_lbl := str(WorldLore.SEASON_LABELS.get(season_key, season_key))
	_month_lbl.text = "%d年%d月 · %s" % [_view_year, _view_month, season_lbl]

	var b := _bounds()
	_prev_btn.disabled = int(b["view"]) <= int(b["min"])
	_next_btn.disabled = int(b["view"]) >= int(b["max"])

	IronTheme.clear_children(_list_box)
	var cur_y := int(_state.get("year", 1952))
	var cur_m := int(_state.get("month", 3))
	var raid_warnings: Array = _state.get("raidWarnings", []) if _state.get("raidWarnings", []) is Array else []
	if _view_year == cur_y and _view_month == cur_m and not raid_warnings.is_empty():
		for w_var in raid_warnings:
			if w_var is Dictionary:
				_list_box.add_child(_build_warning_card(w_var as Dictionary))

	var reports := _month_reports()
	if reports.is_empty() and (_view_year != cur_y or _view_month != cur_m or raid_warnings.is_empty()):
		var empty := PanelContainer.new()
		empty.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 5, 1, 10, 10))
		var ev := VBoxContainer.new()
		ev.add_theme_constant_override("separation", 4)
		ev.add_child(IronTheme.make_label("本月无战事", 13, IronTheme.INK_PRIMARY, true))
		ev.add_child(IronTheme.make_label("本月没有与我方相关的交战或占领消息。", 11, IronTheme.INK_SECONDARY, false, true))
		empty.add_child(ev)
		_list_box.add_child(empty)
		return

	for r_var in reports:
		var r: Dictionary = r_var
		_list_box.add_child(_build_report_card(r))


func _build_report_card(report: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	var is_occupation := str(report.get("kind", "battle")) == "occupation"
	card.add_theme_stylebox_override("panel", IronTheme.make_box(
		IronTheme.BG_INSET,
		IronTheme.STEEL_BORDER if is_occupation else IronTheme.BORDER_STRONG,
		5,
		1,
		8,
		7
	))
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 5)
	card.add_child(cv)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	var badge_info := BattleReportLore.outcome_badge(report)
	top.add_child(IronTheme.make_badge(str(badge_info["text"]), str(badge_info["variant"])))
	var name_lbl := IronTheme.make_label(str(report.get("hexName", "")), 12, IronTheme.INK_PRIMARY, true)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_lbl)
	cv.add_child(top)

	cv.add_child(IronTheme.make_label(BattleReportLore.summary_line(report), 12, IronTheme.INK_BODY, false, true))

	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 5)
	var btn_locate := Button.new()
	btn_locate.text = "定位"
	btn_locate.tooltip_text = "在地图上定位到交战地块"
	IronTheme.style_button(btn_locate, "steel", true)
	var hex_id := str(report.get("hexId", ""))
	btn_locate.pressed.connect(func() -> void: locate_requested.emit(hex_id))
	acts.add_child(btn_locate)

	var btn_report := Button.new()
	btn_report.text = "查看战报"
	IronTheme.style_button(btn_report, "default", true)
	var report_copy := report.duplicate(true)
	btn_report.pressed.connect(func() -> void: view_report_requested.emit(report_copy))
	acts.add_child(btn_report)
	cv.add_child(acts)
	return card


func _build_warning_card(warning: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.RUST_SUBTLE, IronTheme.RUST_BORDER, 5, 1, 8, 7))
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 5)
	card.add_child(cv)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	top.add_child(IronTheme.make_badge("袭警", "rust"))
	var name_lbl := IronTheme.make_label(str(warning.get("name", "荒野游匪")), 12, IronTheme.RUST_BRIGHT, true)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_lbl)
	cv.add_child(top)

	var reason := str(warning.get("reason", "边境无人驻守"))
	cv.add_child(IronTheme.make_label("迷雾中发现游匪集结（%s），预计兵力约 %d 人，下月可能立寨来袭。" % [reason, int(warning.get("strength", 35))], 11, IronTheme.INK_BODY, false, true))

	var btn_loc := Button.new()
	btn_loc.text = "定位受威胁边境"
	IronTheme.style_button(btn_loc, "danger", true)
	var target_hid := str(warning.get("targetHexId", ""))
	btn_loc.pressed.connect(func() -> void: locate_requested.emit(target_hid))
	cv.add_child(btn_loc)
	return card
