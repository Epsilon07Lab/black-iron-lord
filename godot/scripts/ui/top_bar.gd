class_name TopBar
extends PanelContainer

const Art = preload("res://scripts/ui/court_art.gd")

# ============================================================================
# 《黑铁领主》顶栏
# - 第一行只突出日期、国库、粮食、人口与本月紧缺物资，右侧为菜单与「推进下月」
# - 第二行（物资栏，可收起）安静列出其余国情与库存，月净值、来源和耗尽月份在悬停提示里
# ============================================================================

signal end_month_requested()
signal open_menu_requested()
signal tutorial_requested()
signal council_requested(page: String, key: String)
signal overview_requested(tab: String)
signal toggle_left_rail_requested()
signal toggle_right_rail_requested()

const SCARCE_SHOWN := 4
const SECONDARY_RESOURCES: Array[String] = ["wood", "stone", "metal", "ironOre", "manaCrystal", "magicMaterials", "herbs", "tools", "weapons", "relics", "coal", "horses", "steel", "parts", "mithril", "cores"]

var _show_secondary: bool = true
var _compact_mode: bool = false
var _last_state: Dictionary = {}
var _left_rail_open: bool = true
var _right_rail_open: bool = true
var _last_ai_enabled: bool = false
var _last_has_event: bool = false
var _last_danger_cnt: int = 0
var _last_warn_cnt: int = 0
var _last_rem_cnt: int = 0

var _primary_row: HBoxContainer
var _realm_box: VBoxContainer
var _metrics_box: HBoxContainer
var _secondary_row: HFlowContainer
var _btn_toggle_sec: Button
var _btn_tutorial: Button
var _btn_menu: Button
var _btn_left_rail: Button
var _btn_right_rail: Button
var _btn_end_month: Button


func _ready() -> void:
	var frame := IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BRONZE_BORDER, 0, 0, 14, 8)
	frame.border_width_bottom = 1
	add_theme_stylebox_override("panel", frame)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	_primary_row = HBoxContainer.new()
	_primary_row.add_theme_constant_override("separation", 14)
	root.add_child(_primary_row)

	_realm_box = VBoxContainer.new()
	_realm_box.custom_minimum_size = Vector2(172, 0)
	_realm_box.add_theme_constant_override("separation", 0)
	_primary_row.add_child(_realm_box)

	var scroll_metrics := ScrollContainer.new()
	scroll_metrics.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_metrics.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll_metrics.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_primary_row.add_child(scroll_metrics)

	_metrics_box = HBoxContainer.new()
	_metrics_box.add_theme_constant_override("separation", 13)
	scroll_metrics.add_child(_metrics_box)

	var right_box := HBoxContainer.new()
	right_box.add_theme_constant_override("separation", 6)
	_primary_row.add_child(right_box)

	_btn_toggle_sec = Button.new()
	_btn_toggle_sec.text = "物资栏 ▲"
	IronTheme.style_button(_btn_toggle_sec, "ghost", true)
	_btn_toggle_sec.pressed.connect(func() -> void:
		_show_secondary = not _show_secondary
		_secondary_row.visible = _show_secondary
		_sync_button_labels()
	)
	right_box.add_child(_btn_toggle_sec)

	_btn_tutorial = Button.new()
	_btn_tutorial.text = "新手引导"
	_btn_tutorial.tooltip_text = "打开或收起新手教程引导"
	IronTheme.style_button(_btn_tutorial, "ghost", true)
	_btn_tutorial.pressed.connect(func() -> void: tutorial_requested.emit())
	right_box.add_child(_btn_tutorial)
	var book := Button.new()
	book.name = "Handbook"
	book.text = "手册"
	book.tooltip_text = "查阅领主手册、顾问和上月报告"
	IronTheme.style_button(book, "ghost", true)
	book.pressed.connect(func() -> void: council_requested.emit("manual", ""))
	right_box.add_child(book)

	_btn_menu = Button.new()
	_btn_menu.text = "菜单 (Esc)"
	_btn_menu.tooltip_text = "打开系统菜单（Esc）"
	IronTheme.style_button(_btn_menu, "default", false)
	_btn_menu.pressed.connect(func() -> void: open_menu_requested.emit())
	right_box.add_child(_btn_menu)

	_btn_left_rail = Button.new()
	_btn_left_rail.text = "左栏 ◂"
	IronTheme.style_button(_btn_left_rail, "ghost", true)
	_btn_left_rail.pressed.connect(func() -> void: toggle_left_rail_requested.emit())
	right_box.add_child(_btn_left_rail)

	_btn_right_rail = Button.new()
	_btn_right_rail.text = "右栏 ▸"
	_btn_right_rail.tooltip_text = "展开或收起右侧地块详情、军情与编年史"
	IronTheme.style_button(_btn_right_rail, "ghost", true)
	_btn_right_rail.pressed.connect(func() -> void: toggle_right_rail_requested.emit())
	right_box.add_child(_btn_right_rail)

	_btn_end_month = Button.new()
	_btn_end_month.text = "推进下月 ▶"
	IronTheme.style_button(_btn_end_month, "primary", false)
	_btn_end_month.custom_minimum_size = Vector2(124, 40)
	_btn_end_month.pressed.connect(func() -> void: end_month_requested.emit())
	right_box.add_child(_btn_end_month)

	_secondary_row = HFlowContainer.new()
	_secondary_row.add_theme_constant_override("h_separation", 16)
	_secondary_row.add_theme_constant_override("v_separation", 2)
	root.add_child(_secondary_row)


func update_view(state: Dictionary, ai_enabled: bool, suggestions: Variant = null) -> void:
	if _realm_box == null:
		return
	_last_state = state
	_rebuild_calendar(state)
	_rebuild_essentials(state)
	_rebuild_stock_row(state, ai_enabled)

	# 按钮状态
	_last_ai_enabled = ai_enabled
	var has_event := state.get("pendingEvent", null) != null
	var has_ending := state.get("ending", null) != null
	_last_has_event = has_event
	_btn_end_month.disabled = has_event or has_ending
	if has_event:
		_last_danger_cnt = 0
		_last_warn_cnt = 0
		_last_rem_cnt = 0
		_btn_end_month.tooltip_text = "请先处理当前弹出的月度事件"
	else:
		var reminders: Array = suggestions if suggestions is Array else MonthBrief.advice(state)
		var danger_cnt := 0
		var warn_cnt := 0
		var tip_lines: Array[String] = []
		for r_var in reminders:
			var r: Dictionary = r_var
			var sev := str(r.get("severity", "info"))
			if sev == "danger":
				danger_cnt += 1
			elif sev == "warning":
				warn_cnt += 1
			if tip_lines.size() < 4:
				tip_lines.append("· %s" % str(r.get("title", "")))
		_last_danger_cnt = danger_cnt
		_last_warn_cnt = warn_cnt
		_last_rem_cnt = reminders.size()
		if danger_cnt > 0:
			_btn_end_month.tooltip_text = "存在 %d 项高危风险：\n%s" % [danger_cnt, "\n".join(tip_lines)]
		elif warn_cnt > 0:
			_btn_end_month.tooltip_text = "推进前提醒（%d 项）：\n%s" % [reminders.size(), "\n".join(tip_lines)]
		else:
			_btn_end_month.tooltip_text = "结算本月收支、建筑工期、人口增长、军团机动与列强动态" + (("\n" + "\n".join(tip_lines)) if not tip_lines.is_empty() else "")
	_sync_button_labels()


# 日期最醒目，领地名与爵位退为次行；季节影响放在悬停提示。
func _rebuild_calendar(state: Dictionary) -> void:
	IronTheme.clear_children(_realm_box)
	var empire: Dictionary = state.get("empire", {})
	var season_key := str(state.get("season", "spring"))
	var stage_key := str(state.get("stage", "manor_lord"))
	var stage_title := str((WorldLore.STAGE_LORE.get(stage_key, {}) as Dictionary).get("title", stage_key))
	var season: Dictionary = GameConstants.SEASON_EFFECTS.get(season_key, {})
	var season_label := str(WorldLore.SEASON_LABELS.get(season_key, season_key))
	var realm := str(state.get("manorName", ""))
	if bool(empire.get("established", false)) and not str(empire.get("empireName", "")).is_empty():
		realm = str(empire.empireName)

	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 7)
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	line.tooltip_text = "第四纪元 %d年%d月，第 %d 月\n%s：%s（粮产×%s，商贸×%s）" % [
		int(state.get("year", 1952)), int(state.get("month", 3)), int(state.get("turn", 1)),
		str(season.get("name", season_label)), str(season.get("summary", "")),
		str(season.get("foodMult", 1.0)), str(season.get("tradeMult", 1.0)),
	]
	line.add_child(IronTheme.make_label("%d年%d月" % [int(state.get("year", 1952)), int(state.get("month", 3))], 18, IronTheme.INK_PRIMARY, true))
	var icon := IronTheme.make_icon_rect(season_key, 18)
	if icon != null: line.add_child(icon)
	line.add_child(IronTheme.make_label(season_label, IronTheme.TYPE_SECONDARY, IronTheme.INK_SECONDARY))
	_realm_box.add_child(line)

	var realm_line := IronTheme.make_label("%s · %s" % [realm, stage_title], IronTheme.TYPE_SECONDARY, IronTheme.BRONZE_BRIGHT)
	realm_line.clip_text = true
	realm_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	realm_line.tooltip_text = realm_line.text
	realm_line.mouse_filter = Control.MOUSE_FILTER_PASS
	_realm_box.add_child(realm_line)


func _rebuild_essentials(state: Dictionary) -> void:
	IronTheme.clear_children(_metrics_box)
	var ledger: Dictionary = state.get("previewLedger", {})
	var resources: Dictionary = state.get("resources", {})
	var pop: Dictionary = state.get("population", {})
	for key: String in ["gold", "food"]:
		var stock := float(resources.get(key, 0.0))
		var net := float((ledger.get("net", {}) as Dictionary).get(key, 0.0))
		var left := MonthBrief.months_left(stock, net)
		var severity := "danger" if left < 1 else ("warning" if left <= MonthBrief.SCARCE_MONTHS else "")
		if key == "food" and str(state.get("race", "")) != "undead" and bool(ledger.get("foodShortage", false)):
			severity = "danger"
		var note := IronTheme.fmt_signed(net) + "/月"
		if left <= MonthBrief.SCARCE_MONTHS: note += " · 余%d月" % left
		_metrics_box.add_child(_make_metric(key, str(floori(stock)), note, IronTheme.delta_color(net), MonthBrief.resource_tooltip(state, key), severity))

	var people := int(pop.get("civilians", 0)) + int(pop.get("military", 0))
	var growth := float(ledger.get("populationGrowth", 0))
	var population_note := ("%s / %d" if _compact_mode else "%s / 上限 %d") % [IronTheme.fmt_signed(growth), int(pop.get("capacity", 0))]
	_metrics_box.add_child(_make_metric("population", str(people), population_note, IronTheme.delta_color(growth),
		"总人口 %d，上限 %d\n平民 %d，军人 %d\n预计下月 %s" % [people, int(pop.get("capacity", 0)), int(pop.get("civilians", 0)), int(pop.get("military", 0)), IronTheme.fmt_signed(growth)]))

	var army := MilitaryEngine.get_total_army_size(state)
	_metrics_box.add_child(_make_metric("army", str(army), "军力", IronTheme.INK_SECONDARY, "现役士兵 %d 人，点击管理军团" % army))
	var scarce := MonthBrief.shortages(state)
	if scarce.is_empty():
		return
	_metrics_box.add_child(VSeparator.new())
	for item: Dictionary in scarce.slice(0, 2 if _compact_mode else SCARCE_SHOWN):
		var stalled: bool = not item.users.is_empty()
		var severity := "danger" if stalled or item.months < 1 else "warning"
		var note := "停工缺料" if stalled else ("下月用尽" if item.months < 1 else "余 %d 月" % item.months)
		_metrics_box.add_child(_make_metric(item.key, "%s %d" % [IronTheme.res_name(item.key), item.stock], note, IronTheme.severity_color(severity), MonthBrief.resource_tooltip(state, item.key, item.users), severity, IronTheme.TYPE_HEADING))
	var rest := scarce.slice(2 if _compact_mode else SCARCE_SHOWN)
	if not rest.is_empty():
		var more := IronTheme.make_label("另 %d 项" % rest.size(), IronTheme.TYPE_SECONDARY, IronTheme.INK_SECONDARY)
		more.mouse_filter = Control.MOUSE_FILTER_PASS
		more.tooltip_text = "同样紧缺：%s" % "、".join(rest.map(func(item: Dictionary) -> String: return "%s %d" % [IronTheme.res_name(item.key), item.stock]))
		_metrics_box.add_child(more)


# 大字数值在上，月净值或状态在下，两行右对齐，个位上下对正。
func _make_metric(icon_key: String, value: String, note: String, note_color: Color, tip: String, severity: String = "", value_size: int = IronTheme.TYPE_TITLE) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.tooltip_text = tip
	var icon := IronTheme.make_icon_rect(icon_key, 24)
	if icon != null:
		row.add_child(icon)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", -2)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(IronTheme.make_number(value, value_size, IronTheme.INK_PRIMARY, true))
	var under := HBoxContainer.new()
	under.alignment = BoxContainer.ALIGNMENT_END
	under.add_theme_constant_override("separation", 3)
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not severity.is_empty():
		var glyph := IronTheme.SeverityGlyph.new()
		glyph.severity = severity
		glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		under.add_child(glyph)
	under.add_child(IronTheme.make_number(note, IronTheme.TYPE_SECONDARY, note_color))
	stack.add_child(under)
	row.add_child(stack)
	_make_interactive(row, icon_key)
	return row


func _make_interactive(row: HBoxContainer, key: String) -> void:
	row.name = "Inspect_" + key
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.tooltip_text += "\n点击查看详情"
	row.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			row.accept_event()
			match key:
				"population", "order": overview_requested.emit("territory")
				"army": overview_requested.emit("military")
				"prestige", "decree": overview_requested.emit("empire")
				"influence", "territory": council_requested.emit("path", "")
				"construction": council_requested.emit("manual", "build")
				_: council_requested.emit("resource", key)
	)


func _rebuild_stock_row(state: Dictionary, ai_enabled: bool) -> void:
	IronTheme.clear_children(_secondary_row)
	var ledger: Dictionary = state.get("previewLedger", {})
	var resources: Dictionary = state.get("resources", {})
	var net_map: Dictionary = ledger.get("net", {})
	var empire: Dictionary = state.get("empire", {})

	var order := roundi(float((state.get("population", {}) as Dictionary).get("order", 0)))
	var order_delta := float(ledger.get("orderDelta", 0))
	var attitude := EconomyEngine.get_subject_attitude(order)
	var tax: Dictionary = state.taxPolicy if state.get("taxPolicy") is Dictionary else GameConstants.default_tax_policy()
	var tax_def: Dictionary = GameConstants.TAX_LEVELS.get(str(tax.get("level", "normal")), GameConstants.TAX_LEVELS.normal)
	_add_stock("治安", "order", str(order), "治安 %d/100，预计下月 %s\n臣民态度：%s（%s）\n当前税政：%s%s" % [
		order, IronTheme.fmt_signed(order_delta), str(attitude.label), str(attitude.desc), str(tax_def.name), "，正在征收战争税" if bool(tax.get("warTax", false)) else "",
	], order < 40)
	var reputation := int(state.get("reputation", 0))
	_add_stock("声望", "prestige", IronTheme.fmt_signed(float(reputation)), "声望 %s\n外交信誉与列强威望，范围 -100 到 +100" % IronTheme.fmt_signed(float(reputation)), reputation < 0)
	var influence: Dictionary = ledger.get("influence", {}) if ledger.get("influence", {}) is Dictionary else {}
	var sources: Dictionary = influence.get("items", {})
	_add_stock("影响力", "influence", "%d/%d" % [int(state.get("influence", 0)), int(influence.get("cap", 0))], "影响力，预计下月 %s\n爵位 +%d，府邸、议事厅与王宫 +%d，声望 +%d，超出帝国容量 %d\n用于建立哨站和制造战争宣称" % [
		IronTheme.fmt_signed(float(influence.get("net", 0))), int(sources.get("stage", 0)), int(sources.get("buildings", 0)), int(sources.get("reputation", 0)), int(sources.get("overCapacity", 0)),
	])
	var power := TurnEngine.construction_power(state)
	_add_stock("建造力", "construction", "%d/%d" % [power.current, power.cap], "全国共享建造力，每月恢复 %d 点，最多储存 %d 点\n新建、升级和扩建在开工时扣除，可同时开工多项\n拆除或催工不返还" % [power.monthly, power.cap])
	var capacity: Dictionary = ledger.get("capacity", {}) if ledger.get("capacity", {}) is Dictionary else {}
	_add_stock("疆域", "territory", "%d/%d" % [int(capacity.get("used", 0)), int(capacity.get("cap", 0))], "已控地块 / 可有效治理的上限\n上限随爵位、议事厅、王宫、枢密院和地方长官提升\n超出后全境控制力下滑，并加收影响力与行政金\n控制力低于 %d 的地块：%d" % [GameConstants.CONTROL_LOW, int(ledger.get("lowControlHexes", 0))], int(capacity.get("over", 0)) > 0)
	_secondary_row.add_child(VSeparator.new())

	for key: String in SECONDARY_RESOURCES:
		var stock := floori(float(resources.get(key, 0.0)))
		if (_compact_mode or key in GameConstants.STRATEGIC_RESOURCES) and stock == 0 and float(net_map.get(key, 0.0)) == 0.0:
			continue
		_add_stock(IronTheme.res_short(key), key, str(stock), MonthBrief.resource_tooltip(state, key))

	var decree := str(empire.get("activeDecree", ""))
	if GameConstants.IMPERIAL_DECREES.has(decree):
		_add_stock("法令", "decree", str(GameConstants.IMPERIAL_DECREES[decree].get("name", "")), str(GameConstants.IMPERIAL_DECREES[decree].get("summary", "")))
	if ai_enabled:
		var mark := IronTheme.make_label("AI 史官已启用", IronTheme.TYPE_NOTE, IronTheme.INK_SECONDARY)
		mark.name = "AiChroniclerIndicator"
		mark.mouse_filter = Control.MOUSE_FILTER_PASS
		mark.tooltip_text = "外部 AI 史官已启用；可在「菜单 → 系统设置 → 外部 AI 史官接口」调整"
		_secondary_row.add_child(mark)


func _add_stock(caption: String, icon_key: String, value: String, tip: String, alarming: bool = false) -> void:
	var item := HBoxContainer.new()
	item.add_theme_constant_override("separation", 5)
	item.mouse_filter = Control.MOUSE_FILTER_PASS
	item.tooltip_text = tip
	if alarming:
		var glyph := IronTheme.SeverityGlyph.new()
		glyph.severity = "warning"
		item.add_child(glyph)
	var icon := Art.metric(icon_key) if icon_key in Art.METRICS else IronTheme.make_icon_rect(icon_key, 16)
	item.add_child(icon if icon != null else IronTheme.make_label(caption, IronTheme.TYPE_NOTE, IronTheme.INK_MUTED))
	item.add_child(IronTheme.make_label(value, IronTheme.TYPE_SECONDARY, IronTheme.AMBER_BRIGHT if alarming else IronTheme.INK_BODY))
	_make_interactive(item, icon_key)
	_secondary_row.add_child(item)


func set_compact_mode(compact: bool) -> void:
	if _compact_mode == compact and _btn_end_month != null:
		return
	_compact_mode = compact
	if _primary_row != null:
		var gap := 8 if compact else 14
		UiScaler.set_separation(_metrics_box, 8 if compact else 13)
		if not _last_state.is_empty():
			_rebuild_essentials(_last_state)
			_rebuild_stock_row(_last_state, _last_ai_enabled)
		if OS.get_name() == "macOS":
			UiScaler.set_separation(_primary_row, gap)
		else:
			_primary_row.add_theme_constant_override("separation", gap)
	if _btn_end_month != null:
		UiScaler.set_minimum(_btn_end_month, Vector2(92 if compact else 124, 40))
	_sync_button_labels()


func set_left_rail_open(is_open: bool) -> void:
	_left_rail_open = is_open
	_sync_button_labels()


func set_right_rail_open(is_open: bool) -> void:
	_right_rail_open = is_open
	_sync_button_labels()


func _sync_button_labels() -> void:
	if _btn_toggle_sec == null:
		return
	var arrow := "▲" if _show_secondary else "▼"
	_btn_toggle_sec.text = ("物资 %s" if _compact_mode else "物资栏 %s") % arrow
	_btn_tutorial.text = "引导" if _compact_mode else "新手引导"
	_btn_menu.text = "菜单" if _compact_mode else "菜单 (Esc)"
	if _btn_left_rail != null:
		_btn_left_rail.text = "左栏 ◂" if _left_rail_open else "左栏 ▸"
		_btn_left_rail.tooltip_text = "收起左侧操作栏" if _left_rail_open else "恢复左侧操作栏"
		IronTheme.style_button(_btn_left_rail, "ghost", true)
	if _btn_right_rail != null:
		_btn_right_rail.text = "右栏 ▸" if _right_rail_open else "右栏 ◂"
		_btn_right_rail.tooltip_text = "收起右侧地块详情、军情与编年史" if _right_rail_open else "恢复右侧地块详情、军情与编年史"
		IronTheme.style_button(_btn_right_rail, "ghost", true)
	if _last_has_event:
		_btn_end_month.text = "下月 ▶" if _compact_mode else "推进下月 ▶"
	elif _last_danger_cnt > 0:
		_btn_end_month.text = ("下月 ⚠%d" if _compact_mode else "推进下月 ⚠%d") % _last_danger_cnt
	elif _last_warn_cnt > 0:
		_btn_end_month.text = ("下月 (%d)" if _compact_mode else "推进下月 (%d)") % _last_rem_cnt
	else:
		_btn_end_month.text = "下月 ▶" if _compact_mode else "推进下月 ▶"


func set_tutorial_active(active: bool) -> void:
	if _btn_tutorial == null:
		return
	IronTheme.style_button(_btn_tutorial, "steel" if active else "ghost", true)


func get_end_month_button() -> Button:
	return _btn_end_month


func get_tutorial_button() -> Button:
	return _btn_tutorial
