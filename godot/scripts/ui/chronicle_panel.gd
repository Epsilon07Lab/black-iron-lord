class_name ChroniclePanel
extends PanelContainer

# ============================================================================
# 《黑铁领主》V0.3.0 右侧常驻皇家编年史与月度收支流水面板
# - 本月预警、已执行政令、上月列强动向（资源净额见顶栏）
# - 可滚动皇家编年史（离线/AI 来源徽章 + 手动触发 AI 润色按钮）
# ============================================================================

signal polish_entry_requested(entry: Dictionary)

var _preview_box: VBoxContainer
var _feed_count_lbl: Label
var _feed_list: VBoxContainer
var _open_entries: Dictionary = {}
var _expanded_settlement_id := ""


func _init() -> void:
	custom_minimum_size = Vector2(0, 0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER_STRONG, 0, 1, 10, 8))
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	# 顶部本月预计流水容器
	var preview_panel := PanelContainer.new()
	preview_panel.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 5, 1, 8, 7))
	root.add_child(preview_panel)

	_preview_box = VBoxContainer.new()
	_preview_box.add_theme_constant_override("separation", 5)
	preview_panel.add_child(_preview_box)

	# 编年史标题栏
	var feed_head := HBoxContainer.new()
	var title := IronTheme.make_label("皇家史官编年史", 14, IronTheme.BRONZE_BRIGHT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feed_head.add_child(title)
	_feed_count_lbl = IronTheme.make_label("共 0 卷", 11, IronTheme.INK_MUTED)
	feed_head.add_child(_feed_count_lbl)
	root.add_child(feed_head)

	root.add_child(HSeparator.new())

	# 可滚动编年史列表
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_feed_list = VBoxContainer.new()
	_feed_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feed_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_feed_list)


func update_view(state: Dictionary, ai_enabled: bool, polishing_ids: Dictionary) -> void:
	if _preview_box == null or _feed_list == null:
		return

	var ledger: Dictionary = state.get("previewLedger", {})
	var turn_actions: Array = state.get("turnActions", [])
	var last_world_moves: Array = state.get("lastWorldMoves", [])
	var chronicles: Array = state.get("chronicles", [])

	# 1. 重建本月动态
	IronTheme.clear_children(_preview_box)
	var ph := HBoxContainer.new()
	var plbl := IronTheme.make_label("本月动态", 12, IronTheme.INK_PRIMARY, true)
	plbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph.add_child(plbl)
	ph.add_child(IronTheme.make_badge("%d年%d月 · 第%d月" % [int(state.get("year", 1952)), int(state.get("month", 3)), int(state.get("turn", 1))]))
	_preview_box.add_child(ph)
	# 资源净额已在顶栏显示，这里只补顶栏没有的治安变动
	var od := float(ledger.get("orderDelta", 0))
	if absf(od) >= 1.0:
		_preview_box.add_child(IronTheme.make_label("治安 %s/月" % IronTheme.fmt_signed(od), 11, IronTheme.delta_color(od)))

	var alerts: Array = ledger.get("alerts", [])
	if alerts.size() > 0:
		for al in alerts:
			_preview_box.add_child(IronTheme.make_label("▲ %s" % str(al), 11, IronTheme.RUST_BRIGHT, true, true))

	_preview_box.add_child(HSeparator.new())
	if turn_actions.is_empty():
		_preview_box.add_child(IronTheme.make_label("本月尚未颁布政令，可在地图与各署自由调度。", 11, IronTheme.INK_MUTED, false, true))
	else:
		var start_idx := maxi(0, turn_actions.size() - 4)
		for i in range(start_idx, turn_actions.size()):
			_preview_box.add_child(IronTheme.make_label("› %s" % str(turn_actions[i]), 11, IronTheme.INK_SECONDARY, false, true))

	if last_world_moves.size() > 0:
		_preview_box.add_child(HSeparator.new())
		_preview_box.add_child(IronTheme.make_label("上月列强动向", 11, IronTheme.BRONZE_BRIGHT, true))
		for i in range(mini(last_world_moves.size(), 3)):
			_preview_box.add_child(IronTheme.make_label("· %s" % str(last_world_moves[i]), 11, IronTheme.INK_SECONDARY, false, true))

	# 2. 重建编年史条目
	_feed_count_lbl.text = "共 %d 卷" % chronicles.size()
	IronTheme.clear_children(_feed_list)

	if chronicles.is_empty():
		_expanded_settlement_id = ""
		var empty := PanelContainer.new()
		empty.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 5, 1, 10, 12))
		empty.add_child(IronTheme.make_label("初登领地，史卷待启。点击「推进下月」后，皇家史官将在此录下第一卷月度纪事。", 12, IronTheme.INK_SECONDARY, false, true))
		_feed_list.add_child(empty)
		return

	for entry_var in chronicles:
		var entry: Dictionary = entry_var
		var eid := str(entry.get("id", ""))
		var src := str(entry.get("source", "deterministic"))
		var is_ai := src == "ai"
		var is_polishing := bool(polishing_ids.get(eid, false))
		var e_season := str(entry.get("season", "spring"))
		var season_lbl := str(WorldLore.SEASON_LABELS.get(e_season, e_season))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", IronTheme.make_box(
			IronTheme.BG_PARCHMENT if is_ai else IronTheme.BG_INSET,
			IronTheme.BRONZE_BORDER if is_ai else IronTheme.BORDER_SUBTLE,
			5,
			1,
			10,
			8
		))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)

		var meta := HBoxContainer.new()
		var mlbl := IronTheme.make_label("第 %d 月 · %d年%d月（%s）" % [
			int(entry.get("turn", 1)),
			int(entry.get("year", 1952)),
			int(entry.get("month", 3)),
			season_lbl,
		], 10, IronTheme.INK_MUTED)
		mlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta.add_child(mlbl)
		if is_ai: meta.add_child(IronTheme.make_badge("AI 润色", "bronze"))
		# 默认只展开最新一卷，旧卷点开再读
		var open: bool = _open_entries.get(eid, entry_var == chronicles[0])
		var fold := Button.new()
		fold.name = "Fold"
		fold.text = "收起" if open else "展开"
		IronTheme.style_button(fold, "ghost", true)
		meta.add_child(fold)
		cv.add_child(meta)

		cv.add_child(IronTheme.make_label(str(entry.get("headline", "")), 13, IronTheme.INK_PRIMARY, true, true))
		var prose := IronTheme.make_label(str(entry.get("body", "")), 12, IronTheme.INK_BODY, false, true)
		prose.add_theme_constant_override("line_spacing", 5)
		prose.visible = open
		cv.add_child(prose)
		fold.pressed.connect(func() -> void:
			prose.visible = not prose.visible
			_open_entries[eid] = prose.visible
			fold.text = "收起" if prose.visible else "展开")

		var e_ledger: Dictionary = entry.get("ledger", {})
		for report: String in e_ledger.get("marchNotices", []):
			var tint := IronTheme.RUST_BRIGHT if report.begins_with("行军中止") else IronTheme.MOSS_BRIGHT
			cv.add_child(IronTheme.make_label(report, 12, tint, false, true))
		var e_net: Dictionary = e_ledger.get("net", {})
		var foot := HBoxContainer.new()
		var flbl := IronTheme.make_label("金 %s · 粮 %s · 人口 %s" % [
			IronTheme.fmt_signed(float(e_net.get("gold", 0.0))),
			IronTheme.fmt_signed(float(e_net.get("food", 0.0))),
			IronTheme.fmt_signed(float(e_ledger.get("populationGrowth", 0))),
		], 10, IronTheme.INK_MUTED)
		flbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(flbl)

		if ai_enabled and not is_ai:
			var btn_pol := Button.new()
			btn_pol.text = "润色中..." if is_polishing else "AI 润色"
			btn_pol.disabled = is_polishing
			IronTheme.style_button(btn_pol, "default", true)
			var entry_copy := entry.duplicate(true)
			btn_pol.pressed.connect(func() -> void: polish_entry_requested.emit(entry_copy))
			foot.add_child(btn_pol)

		cv.add_child(foot)
		var trade_var: Variant = e_ledger.get("autoTradeSettlement")
		if trade_var is Dictionary:
			_add_settlement(cv, flbl, eid, trade_var)
		_feed_list.add_child(card)


func _add_settlement(card_body: VBoxContainer, operating_label: Label, entry_id: String, trade: Dictionary) -> void:
	var orders_var: Variant = trade.get("orders")
	var orders: Array = orders_var if orders_var is Array else []
	var trade_lines: Array[String] = []
	for order_var in orders:
		if not order_var is Dictionary:
			continue
		var order: Dictionary = order_var
		var reason := str(order.get("reason", ""))
		trade_lines.append("%s%s %d/%d · 金 %s%s" % [
			"买" if str(order.get("mode", "")) == "buy" else "卖",
			IronTheme.res_name(str(order.get("resource", ""))),
			int(order.get("filled", 0)), int(order.get("requested", 0)),
			IronTheme.fmt_signed(float(order.get("goldDelta", 0))),
			"（%s）" % reason if not reason.is_empty() else "",
		])
	if trade_lines.is_empty():
		return

	operating_label.text = "经营 · " + operating_label.text
	operating_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	operating_label.tooltip_text = "经营净额，不含自动贸易"
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", IronTheme.make_box(
		Color(0.13, 0.11, 0.085, 0.90), IronTheme.BRONZE_BORDER, 5, 1, 8, 6
	))
	card_body.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 3)
	panel.add_child(content)

	var treasury_var: Variant = trade.get("treasury")
	if treasury_var is Dictionary:
		var treasury: Dictionary = treasury_var
		if treasury.has_all(["before", "after", "change"]):
			var change := float(treasury.change)
			content.add_child(IronTheme.make_label(
				"国库实变 %s 金" % IronTheme.fmt_signed(change), 12,
				IronTheme.delta_color(change) if change != 0 else IronTheme.BRONZE_BRIGHT, true, true
			))
			content.add_child(IronTheme.make_label(
				"%d → %d 金" % [int(treasury.before), int(treasury.after)], 10, IronTheme.INK_BODY, false, true
			))

	var net_var: Variant = trade.get("net")
	var trade_net: Dictionary = net_var if net_var is Dictionary else {}
	content.add_child(IronTheme.make_label("自动贸易 · 金 %s · 粮 %s" % [
		IronTheme.fmt_signed(float(trade_net.get("gold", 0))),
		IronTheme.fmt_signed(float(trade_net.get("food", 0))),
	], 10, IronTheme.INK_BODY, false, true))

	var details_button := Button.new()
	details_button.toggle_mode = true
	details_button.button_pressed = not entry_id.is_empty() and _expanded_settlement_id == entry_id
	details_button.text = "收起委托明细" if details_button.button_pressed else "查看 %d 项委托" % trade_lines.size()
	IronTheme.style_button(details_button, "ghost", true)
	content.add_child(details_button)

	var detail := VBoxContainer.new()
	detail.add_theme_constant_override("separation", 2)
	detail.visible = details_button.button_pressed
	content.add_child(detail)
	for line in trade_lines:
		detail.add_child(IronTheme.make_label(line, 10, IronTheme.INK_BODY, false, true))
	details_button.toggled.connect(func(expanded: bool) -> void:
		detail.visible = expanded
		details_button.text = "收起委托明细" if expanded else "查看 %d 项委托" % trade_lines.size()
		if expanded:
			_expanded_settlement_id = entry_id
		elif _expanded_settlement_id == entry_id:
			_expanded_settlement_id = ""
	)
