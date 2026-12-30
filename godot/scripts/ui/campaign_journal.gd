class_name CampaignJournal
extends VBoxContainer

## 战役的五个阅读页共用一个窗口。按需创建史卷和战报，避免每次下令都重排全部历史。
signal closed
signal report_requested
signal locate_requested(hex_id: String)
signal battle_requested(report: Dictionary)
signal polish_requested(entry: Dictionary)
signal page_changed(page: String)

const Art = preload("res://scripts/ui/court_art.gd")
const PAGES := {"news":"本月要闻", "history":"皇家编年史", "battles":"军事战报", "world":"世界动态", "balance":"财政月报"}
var _state: Dictionary
var _tabs := {}
var _body: MarginContainer
var _ai_enabled := false
var _polishing: Dictionary
var _battle_date: Vector2i
var _history: ChroniclePanel
var _intel: IntelligencePanel
var current_page := ""


func open(state: Dictionary, prefs: Dictionary, page: String, date: Vector2i, ai: bool, polishing: Dictionary) -> void:
	name = "CampaignJournal"
	_state = state
	_battle_date = date
	if date == Vector2i.ZERO and not state.get("raidWarnings", []).is_empty():
		_battle_date = Vector2i(state.year, state.month)
	_ai_enabled = ai
	_polishing = polishing
	add_theme_constant_override("separation", 10)
	var head := HBoxContainer.new()
	add_child(head)
	var title := IronTheme.make_label("领地编年史", 20, IronTheme.BRONZE_BRIGHT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(IronTheme.make_label("%d年%d月  ·  第 %d 月" % [state.year, state.month, state.turn], 13, IronTheme.INK_SECONDARY))
	var close_button := _button("关闭  Esc", "ghost")
	close_button.pressed.connect(closed.emit)
	head.add_child(close_button)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 5)
	add_child(tabs)
	for id: String in PAGES:
		if id != page and ((id == "history" and not prefs.rightChronicle) or (id == "battles" and not prefs.rightIntel)):
			continue
		var tab := _button(PAGES[id])
		tab.name = "Journal_" + id
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(show_page.bind(id))
		tabs.add_child(tab)
		_tabs[id] = tab
	_body = MarginContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_body)
	show_page(page)


func _button(caption: String, variant := "default") -> Button:
	var button := Button.new()
	button.text = caption
	IronTheme.style_button(button, variant, true)
	return button


func show_page(id: String) -> void:
	if id == current_page: return
	current_page = id
	for key: String in _tabs:
		IronTheme.style_button(_tabs[key], "selected" if key == id else "ghost", false)
	for child: Control in _body.get_children():
		child.visible = child.name == id
	var panel := _body.get_node_or_null(id) as Control
	if not panel:
		match id:
			"history":
				_history = ChroniclePanel.new()
				_history.polish_entry_requested.connect(polish_requested.emit)
				_body.add_child(_history)
				refresh_history(_ai_enabled, _polishing)
				panel = _history
			"battles":
				_intel = IntelligencePanel.new()
				_intel.locate_requested.connect(locate_requested.emit)
				_intel.view_report_requested.connect(battle_requested.emit)
				_body.add_child(_intel)
				_intel.reset_for_state(_state)
				if _battle_date != Vector2i.ZERO: _intel.focus_month(_battle_date.x, _battle_date.y)
				panel = _intel
			_:
				var scroll := ScrollContainer.new()
				scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
				_body.add_child(scroll)
				var list := VBoxContainer.new()
				list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				list.add_theme_constant_override("separation", 9)
				scroll.add_child(list)
				match id:
					"news": _news(list)
					"world": _world(list)
					"balance": _balance(list)
				panel = scroll
		panel.name = id
	panel.modulate.a = 0.45
	panel.create_tween().tween_property(panel, "modulate:a", 1.0, 0.14)
	page_changed.emit(id)


func refresh_history(ai: bool, polishing: Dictionary) -> void:
	_ai_enabled = ai
	_polishing = polishing
	if _history: _history.update_view(_state, ai, polishing)


func _heading(list: VBoxContainer, text: String) -> void:
	list.add_child(IronTheme.make_label(text, 14, IronTheme.BRONZE_BRIGHT, true, true))


func _line(list: VBoxContainer, text: String) -> void:
	list.add_child(IronTheme.make_label(text, 13, IronTheme.INK_BODY, false, true))


func _month(entry: Dictionary) -> String:
	return "%d年%d月" % [entry.year, entry.month]


func _report_button() -> Button:
	var report := _button("上月报告  ›", "steel")
	report.name = "MonthReport"
	report.pressed.connect(report_requested.emit)
	return report


func _news(list: VBoxContainer) -> void:
	var cover := PanelContainer.new()
	cover.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BRONZE_BORDER, 5, 1, 10, 9))
	list.add_child(cover)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	cover.add_child(row)
	row.add_child(Art.scene(Art.Scene.CASTLE, 128))
	var lead := VBoxContainer.new()
	lead.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lead.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(lead)
	if _state.chronicles.is_empty():
		_heading(lead, str(_state.manorName) + " · 初登领地")
		_line(lead, "推进下月后，来这里查看收支、竣工和各国动向。")
	else:
		var latest: Dictionary = _state.chronicles[0]
		_heading(lead, str(latest.headline))
		_line(lead, _balance_summary(latest.ledger))
		var report := _report_button()
		report.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		lead.add_child(report)
	var ledger: Dictionary = _state.get("previewLedger", {})
	for alert in ledger.get("alerts", []):
		list.add_child(IronTheme.make_alert(str(alert), "danger"))
	if absf(float(ledger.get("orderDelta", 0))) >= 1.0:
		_line(list, "预计治安 %s/月" % IronTheme.fmt_signed(ledger.orderDelta))
	if not _state.chronicles.is_empty():
		var previous: Dictionary = _state.chronicles[0].ledger
		var completed := MonthBrief.developments(previous)
		if not completed.is_empty():
			_heading(list, "建设与发展")
			for line: String in completed: _line(list, line)
		var notices: Array = previous.get("marchNotices", [])
		if not notices.is_empty():
			_heading(list, "行军消息")
			for message: String in notices: _line(list, message)
	if _tabs.has("battles"):
		var recent := 0
		for battle: Dictionary in _state.get("battleReports", []):
			if battle.get("playerInvolved", true) and battle.get("turn", 0) >= _state.turn - 1:
				recent += 1
		var warnings: int = _state.get("raidWarnings", []).size()
		var summary: Array[String] = []
		if recent: summary.append("近期战报 %d" % recent)
		if warnings: summary.append("边境预警 %d" % warnings)
		if not summary.is_empty():
			var military := _button("  ·  ".join(summary) + "  ›", "amber")
			military.pressed.connect(show_page.bind("battles"))
			list.add_child(military)
	if not _state.lastWorldMoves.is_empty():
		var moves := _button("世界动态 %d  ›" % _state.lastWorldMoves.size(), "steel")
		moves.pressed.connect(show_page.bind("world"))
		list.add_child(moves)
		_line(list, str(_state.lastWorldMoves.front()))
	if not _state.turnActions.is_empty(): _heading(list, "本月政令")
	for action: String in _state.turnActions: _line(list, "·  " + action)


func _world(list: VBoxContainer) -> void:
	var shown := false
	for entry: Dictionary in _state.chronicles:
		var moves: Array = entry.ledger.get("worldChanges", [])
		if entry == _state.chronicles[0] and moves.is_empty(): moves = _state.lastWorldMoves
		if moves.is_empty(): continue
		shown = true
		_heading(list, _month(entry))
		for line in moves: _line(list, "·  " + str(line))
	if not shown: _line(list, "各国尚无公开动向。")


func _balance_summary(ledger: Dictionary) -> String:
	var net: Dictionary = ledger.get("net", {})
	return "金币 %s      粮食 %s      人口 %s" % [IronTheme.fmt_signed(net.get("gold", 0)), IronTheme.fmt_signed(net.get("food", 0)), IronTheme.fmt_signed(ledger.get("populationGrowth", 0))]


func _balance(list: VBoxContainer) -> void:
	if _state.chronicles.is_empty():
		_line(list, "第一次月结后可查阅收支。点击顶栏物资可查看本月预测。")
		return
	var intro := HBoxContainer.new()
	list.add_child(intro)
	var caption := IronTheme.make_label("月结净额 · 点击月份查看各项物资", 13, IronTheme.INK_SECONDARY)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro.add_child(caption)
	intro.add_child(_report_button())
	for entry: Dictionary in _state.chronicles:
		var ledger: Dictionary = entry.ledger
		var net: Dictionary = ledger.get("net", {})
		var button := _button(_month(entry) + "      " + _balance_summary(ledger))
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.tooltip_text = IronTheme.format_gold_breakdown_tooltip(ledger)
		list.add_child(button)
		var details := HFlowContainer.new()
		details.add_theme_constant_override("h_separation", 18)
		details.add_theme_constant_override("v_separation", 6)
		for key: String in net:
			if is_zero_approx(float(net[key])): continue
			details.add_child(IronTheme.make_label("%s %s" % [IronTheme.res_name(key), IronTheme.fmt_signed(net[key])], 13, IronTheme.delta_color(net[key])))
		if not details.get_child_count():
			details.add_child(IronTheme.make_label("本月无物资净变化。", 12, IronTheme.INK_SECONDARY))
		details.visible = entry == _state.chronicles[0]
		list.add_child(details)
		button.pressed.connect(func() -> void: details.visible = not details.visible)
