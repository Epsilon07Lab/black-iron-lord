class_name ChroniclePanel
extends PanelContainer

# ============================================================================
# 《黑铁领主》V0.3.0 右侧常驻皇家编年史与月度收支流水面板
# - 本月预计收支摘要、预警、已执行政令、上月列强动向
# - 可滚动皇家编年史（离线/AI 来源徽章 + 手动触发 AI 润色按钮）
# ============================================================================

signal polish_entry_requested(entry: Dictionary)

const PREVIEW_KEYS: Array[String] = ["gold", "food", "wood", "stone", "metal", "weapons"]

var _preview_box: VBoxContainer
var _feed_count_lbl: Label
var _feed_list: VBoxContainer


func _init() -> void:
	custom_minimum_size = Vector2(308, 0)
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
	var net_map: Dictionary = ledger.get("net", {})
	var turn_actions: Array = state.get("turnActions", [])
	var last_world_moves: Array = state.get("lastWorldMoves", [])
	var chronicles: Array = state.get("chronicles", [])

	# 1. 重建本月预计流水
	IronTheme.clear_children(_preview_box)
	var ph := HBoxContainer.new()
	var plbl := IronTheme.make_label("本月预计流水", 12, IronTheme.INK_PRIMARY, true)
	plbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph.add_child(plbl)
	ph.add_child(IronTheme.make_badge("%d年%d月 · 第%d月" % [int(state.get("year", 1952)), int(state.get("month", 3)), int(state.get("turn", 1))]))
	_preview_box.add_child(ph)

	var pgrid := GridContainer.new()
	pgrid.columns = 2
	pgrid.add_theme_constant_override("h_separation", 8)
	pgrid.add_theme_constant_override("v_separation", 2)
	for key in PREVIEW_KEYS:
		var net := float(net_map.get(key, 0.0))
		var kv := _make_kv("%s净额" % IronTheme.res_short(key), IronTheme.fmt_signed(net), IronTheme.delta_color(net))
		if key == "gold":
			var gb_tip := IronTheme.format_gold_breakdown_tooltip(ledger)
			if not gb_tip.is_empty():
				kv.mouse_filter = Control.MOUSE_FILTER_PASS
				kv.tooltip_text = gb_tip
		pgrid.add_child(kv)
	var pg := float(ledger.get("populationGrowth", 0))
	pgrid.add_child(_make_kv("人口净增", "%s/月" % IronTheme.fmt_signed(pg), IronTheme.delta_color(pg)))
	var od := float(ledger.get("orderDelta", 0))
	pgrid.add_child(_make_kv("治安变动", IronTheme.fmt_signed(od), IronTheme.delta_color(od)))
	_preview_box.add_child(pgrid)
	var gb_compact := IronTheme.format_gold_breakdown_compact(ledger)
	if not gb_compact.is_empty():
		var gbl := IronTheme.make_label(gb_compact, 10, IronTheme.INK_MUTED, false, true)
		gbl.mouse_filter = Control.MOUSE_FILTER_PASS
		gbl.tooltip_text = IronTheme.format_gold_breakdown_tooltip(ledger)
		_preview_box.add_child(gbl)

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
			IronTheme.BRONZE_BORDER if is_ai else IronTheme.BORDER,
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
		meta.add_child(IronTheme.make_badge("AI 润色" if is_ai else "离线史官", "bronze" if is_ai else "default"))
		cv.add_child(meta)

		cv.add_child(IronTheme.make_label(str(entry.get("headline", "")), 13, IronTheme.INK_PRIMARY, true, true))
		cv.add_child(IronTheme.make_label(str(entry.get("body", "")), 12, IronTheme.INK_BODY, false, true))

		var e_ledger: Dictionary = entry.get("ledger", {})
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
		_feed_list.add_child(card)


func _make_kv(k: String, v: String, col: Color) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var kl := IronTheme.make_label(k, 11, IronTheme.INK_SECONDARY)
	kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(kl)
	hb.add_child(IronTheme.make_label(v, 11, col, true))
	return hb
