class_name TopBar
extends PanelContainer

# ============================================================================
# 《黑铁领主》V0.3.0 顶部战略资源与月度历法状态栏
# - 年月季节与季节特效提示、18 项资源数字与月净值（红负绿正）
# - 人口/治安/声望、Esc 系统菜单、醒目的「推进下月」按钮
# ============================================================================

signal end_month_requested()
signal open_menu_requested()
signal tutorial_requested()
signal toggle_left_rail_requested()
signal toggle_right_rail_requested()

const PRIMARY_RESOURCES: Array[String] = ["gold", "food", "wood", "stone", "metal"]
const SECONDARY_RESOURCES: Array[String] = ["ironOre", "manaCrystal", "magicMaterials", "herbs", "tools", "weapons", "relics", "coal", "horses", "steel", "parts", "mithril", "cores"]

var _show_secondary: bool = true
var _compact_mode: bool = false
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
var _secondary_row: HBoxContainer
var _btn_toggle_sec: Button
var _btn_tutorial: Button
var _btn_menu: Button
var _btn_left_rail: Button
var _btn_right_rail: Button
var _btn_end_month: Button


func _ready() -> void:
	add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER_STRONG, 0, 1, 12, 8))
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	# 第一行：领地与历法 + 核心资源/人口/治安/声望 + 操作按钮
	_primary_row = HBoxContainer.new()
	_primary_row.add_theme_constant_override("separation", 10)
	root.add_child(_primary_row)

	_realm_box = VBoxContainer.new()
	_realm_box.custom_minimum_size = Vector2(168, 0)
	_realm_box.add_theme_constant_override("separation", 3)
	_primary_row.add_child(_realm_box)

	var scroll_metrics := ScrollContainer.new()
	scroll_metrics.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_metrics.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll_metrics.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_primary_row.add_child(scroll_metrics)

	_metrics_box = HBoxContainer.new()
	_metrics_box.add_theme_constant_override("separation", 4)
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
	_btn_end_month.custom_minimum_size = Vector2(114, 34)
	_btn_end_month.pressed.connect(func() -> void: end_month_requested.emit())
	right_box.add_child(_btn_end_month)

	# 第二行：次级工业与特种物资 + 预警与法令徽章
	_secondary_row = HBoxContainer.new()
	_secondary_row.add_theme_constant_override("separation", 10)
	root.add_child(_secondary_row)


func update_view(state: Dictionary, ai_enabled: bool) -> void:
	if _realm_box == null:
		return

	var resources: Dictionary = state.get("resources", {})
	var ledger: Dictionary = state.get("previewLedger", {})
	var net_map: Dictionary = ledger.get("net", {})
	var pop: Dictionary = state.get("population", {})
	var empire: Dictionary = state.get("empire", {})
	var season_key := str(state.get("season", "spring"))
	var stage_key := str(state.get("stage", "manor_lord"))
	var stage_lore: Dictionary = WorldLore.STAGE_LORE.get(stage_key, {})
	var season_eff: Dictionary = GameConstants.SEASON_EFFECTS.get(season_key, {})
	var realm_title := str(empire.get("empireName", "")) if (bool(empire.get("established", false)) and not str(empire.get("empireName", "")).is_empty()) else str(state.get("manorName", ""))

	# 领地名与历法
	IronTheme.clear_children(_realm_box)
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 6)
	var realm_lbl := IronTheme.make_label(realm_title, 15, IronTheme.BRONZE_BRIGHT, true)
	realm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	realm_lbl.clip_text = true
	realm_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	realm_lbl.tooltip_text = realm_title
	r1.add_child(realm_lbl)
	r1.add_child(IronTheme.make_badge(str(stage_lore.get("title", stage_key)), "bronze" if stage_key == "emperor" else "steel"))
	_realm_box.add_child(r1)

	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 6)
	var month_num := int(state.get("month", 3))
	var season_lbl := str(WorldLore.SEASON_LABELS.get(season_key, season_key))
	r2.add_child(IronTheme.make_label("第四纪元 %d年%d月" % [int(state.get("year", 1952)), month_num], 11, IronTheme.INK_SECONDARY))
	var season_tip := "%s：%s（粮产×%s，商贸×%s）" % [
		str(season_eff.get("name", season_lbl)),
		str(season_eff.get("summary", "")),
		str(season_eff.get("foodMult", 1.0)),
		str(season_eff.get("tradeMult", 1.0)),
	]
	var season_icon := IronTheme.make_icon_rect(season_key, 16)
	if season_icon != null:
		var season_chip := HBoxContainer.new()
		season_chip.add_theme_constant_override("separation", 3)
		season_chip.tooltip_text = season_tip
		season_chip.add_child(season_icon)
		season_chip.add_child(IronTheme.make_label(season_lbl, 11, IronTheme.INK_SECONDARY))
		r2.add_child(season_chip)
	else:
		var season_variant := "moss" if season_key == "spring" else ("amber" if season_key == "autumn" else ("steel" if season_key == "winter" else "bronze"))
		var sp := IronTheme.make_badge(str(season_eff.get("name", season_lbl)), season_variant)
		sp.tooltip_text = season_tip
		r2.add_child(sp)
	_realm_box.add_child(r2)

	# 5 主资源 + 人口 + 治安 + 声望
	IronTheme.clear_children(_metrics_box)
	for res_key in PRIMARY_RESOURCES:
		var val := int(floor(float(resources.get(res_key, 0.0))))
		var net := float(net_map.get(res_key, 0.0))
		var tip := "%s：%s（下月预计净变动 %s）" % [
			IronTheme.res_name(res_key),
			str((WorldLore.RESOURCE_LORE.get(res_key, {}) as Dictionary).get("desc", "")),
			IronTheme.fmt_signed(net),
		]
		if res_key == "gold":
			var gb_tip := IronTheme.format_gold_breakdown_tooltip(ledger)
			if not gb_tip.is_empty():
				tip += "\n\n" + gb_tip
		_metrics_box.add_child(_make_metric_chip(IronTheme.res_short(res_key), str(val), IronTheme.fmt_signed(net), IronTheme.delta_color(net), tip, IronTheme.INK_PRIMARY, res_key))

	var total_pop := int(pop.get("civilians", 0)) + int(pop.get("military", 0))
	var pop_cap := int(pop.get("capacity", 0))
	var pop_growth := float(ledger.get("populationGrowth", 0))
	var pop_tip := "总人口 %d（平民 %d / 军人 %d），上限 %d；预计下月净增 %s 人" % [
		total_pop,
		int(pop.get("civilians", 0)),
		int(pop.get("military", 0)),
		pop_cap,
		IronTheme.fmt_signed(pop_growth),
	]
	_metrics_box.add_child(_make_metric_chip("人口", "%d/%d" % [total_pop, pop_cap], "%s/月" % IronTheme.fmt_signed(pop_growth), IronTheme.delta_color(pop_growth), pop_tip, IronTheme.INK_PRIMARY, "population"))

	var order_val := int(round(float(pop.get("order", 0))))
	var order_delta := float(ledger.get("orderDelta", 0))
	var att := EconomyEngine.get_subject_attitude(order_val)
	var tax_pol: Dictionary = state.get("taxPolicy", GameConstants.default_tax_policy()) if state.get("taxPolicy", {}) is Dictionary else GameConstants.default_tax_policy()
	var tax_def: Dictionary = GameConstants.TAX_LEVELS.get(str(tax_pol.get("level", "normal")), GameConstants.TAX_LEVELS.normal)
	var war_tax_str := " · 战争税征稽中" if bool(tax_pol.get("warTax", false)) else ""
	_metrics_box.add_child(_make_metric_chip(
		"治安",
		str(order_val),
		IronTheme.fmt_signed(order_delta) if int(round(order_delta)) != 0 else "",
		IronTheme.delta_color(order_delta),
		"领地治安 %d/100（下月预计 %s）\n臣民态度：%s（%s）\n当前税政：%s%s" % [order_val, IronTheme.fmt_signed(order_delta), str(att.label), str(att.desc), str(tax_def.name), war_tax_str],
		IronTheme.RUST_BRIGHT if order_val < 40 else IronTheme.INK_PRIMARY,
		"order"
	))

	var rep := int(state.get("reputation", 0))
	_metrics_box.add_child(_make_metric_chip(
		"声望",
		IronTheme.fmt_signed(float(rep)),
		"",
		IronTheme.INK_MUTED,
		"外交信誉与列强威望（-100 ~ +100）",
		IronTheme.MOSS_BRIGHT if rep >= 10 else (IronTheme.RUST_BRIGHT if rep < 0 else IronTheme.INK_PRIMARY),
		"prestige"
	))

	var prev_ledger: Dictionary = state.get("previewLedger", {}) if state.get("previewLedger", {}) is Dictionary else {}
	var inf_info: Dictionary = prev_ledger.get("influence", {}) if prev_ledger.get("influence", {}) is Dictionary else {}
	var inf_val := int(state.get("influence", 0))
	var inf_net := float(inf_info.get("net", 0))
	var inf_items: Dictionary = inf_info.get("items", {})
	_metrics_box.add_child(_make_metric_chip(
		"影响力",
		"%d/%d" % [inf_val, int(inf_info.get("cap", 0))],
		IronTheme.fmt_signed(inf_net) if int(round(inf_net)) != 0 else "",
		IronTheme.delta_color(inf_net),
		"影响力：建立哨站（及日后的战争宣称）所需的政治点数\n月入：爵位 +%d、府邸议事厅王宫 +%d、声望 +%d\n超出帝国容量：%d" % [int(inf_items.get("stage", 0)), int(inf_items.get("buildings", 0)), int(inf_items.get("reputation", 0)), int(inf_items.get("overCapacity", 0))],
		IronTheme.INK_PRIMARY
	))
	var power := TurnEngine.construction_power(state)
	_metrics_box.add_child(_make_metric_chip(
		"建造力", "%d/%d" % [power.current, power.cap], "+%d/月" % power.monthly, IronTheme.MOSS_BRIGHT,
		"全国共享建造力。新建、升级和扩建在开工时扣除，可同时开工多项。\n每月恢复 %d 点，最多储存 %d 点。拆除或催工不返还建造力。" % [power.monthly, power.cap]
	))
	var cap_info: Dictionary = prev_ledger.get("capacity", {}) if prev_ledger.get("capacity", {}) is Dictionary else {}
	var cap_over := int(cap_info.get("over", 0))
	_metrics_box.add_child(_make_metric_chip(
		"疆域",
		"%d/%d" % [int(cap_info.get("used", 0)), int(cap_info.get("cap", 0))],
		"",
		IronTheme.INK_MUTED,
		"帝国容量：已控地块 / 可有效治理上限（随爵位、议事厅/王宫/枢密院等级与地方长官提升）\n超出后全境控制力下滑，并按超额加收影响力与行政金\n低控制力（<%d）地块：%d" % [GameConstants.CONTROL_LOW, int(prev_ledger.get("lowControlHexes", 0))],
		IronTheme.RUST_BRIGHT if cap_over > 0 else IronTheme.INK_PRIMARY
	))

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
		var reminders := ActionPreview.collect_end_month_reminders(state)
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

	# 次级物资行
	IronTheme.clear_children(_secondary_row)
	var sec_left := HFlowContainer.new()
	sec_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec_left.add_theme_constant_override("h_separation", 14)
	sec_left.add_theme_constant_override("v_separation", 3)
	_secondary_row.add_child(sec_left)

	for res_key in SECONDARY_RESOURCES:
		var val := int(floor(float(resources.get(res_key, 0.0))))
		var net := float(net_map.get(res_key, 0.0))
		if res_key in GameConstants.STRATEGIC_RESOURCES and val == 0 and net == 0:
			continue
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 4)
		item.tooltip_text = "%s：%d（下月预计 %s）\n%s" % [
			IronTheme.res_name(res_key),
			val,
			IronTheme.fmt_signed(net),
			str((WorldLore.RESOURCE_LORE.get(res_key, {}) as Dictionary).get("desc", "")),
		]
		var icon := IronTheme.make_icon_rect(res_key, 16)
		if icon != null:
			item.add_child(icon)
		else:
			item.add_child(IronTheme.make_label(IronTheme.res_short(res_key), 11, IronTheme.INK_SECONDARY))
		item.add_child(IronTheme.make_label(str(val), 12, IronTheme.INK_PRIMARY, true))
		if roundi(net) != 0: item.add_child(IronTheme.make_label(IronTheme.fmt_signed(net), 11, IronTheme.delta_color(net)))
		sec_left.add_child(item)

	var sec_tags := HFlowContainer.new()
	sec_tags.add_theme_constant_override("h_separation", 6)
	sec_tags.add_theme_constant_override("v_separation", 3)
	_secondary_row.add_child(sec_tags)

	if bool(ledger.get("foodShortage", false)) and str(state.get("race", "")) != "undead":
		sec_tags.add_child(IronTheme.make_badge("粮荒预警", "rust"))

	var fl: Dictionary = MilitaryEngine.get_force_limit(state)
	if int(fl.get("overCount", 0)) > 0:
		var ob := IronTheme.make_badge("超编 +%d" % int(fl.get("overCount", 0)), "amber")
		ob.tooltip_text = "全军兵力超出软上限（%d/%d），军费 ×%.2f、治安 -%d/月" % [
			int(fl.get("current", 0)),
			int(fl.get("softCap", 80)),
			float(fl.get("upkeepMult", 1.0)),
			int(fl.get("orderPenalty", 0)),
		]
		sec_tags.add_child(ob)

	var raid_warnings: Array = state.get("raidWarnings", []) if state.get("raidWarnings", []) is Array else []
	if not raid_warnings.is_empty():
		var rb := IronTheme.make_badge("边境袭警", "rust")
		rb.tooltip_text = "迷雾中发现游匪集结：%s" % str((raid_warnings[0] as Dictionary).get("name", "荒野游匪"))
		sec_tags.add_child(rb)

	var active_decree: Variant = empire.get("activeDecree", null)
	if active_decree != null and GameConstants.IMPERIAL_DECREES.has(str(active_decree)):
		var dec_info: Dictionary = GameConstants.IMPERIAL_DECREES[str(active_decree)]
		var b := IronTheme.make_badge("法令：%s" % str(dec_info.get("name", "")), "arcane")
		b.tooltip_text = str(dec_info.get("summary", ""))
		sec_tags.add_child(b)

	sec_tags.add_child(IronTheme.make_badge("第 %d 月" % int(state.get("turn", 1))))
	if ai_enabled:
		var ai_badge := IronTheme.make_badge("AI 史官 ●", "bronze")
		ai_badge.name = "AiChroniclerIndicator"
		ai_badge.tooltip_text = "外部 AI 史官已启用；可在「菜单 → 系统设置 → 外部 AI 史官接口」调整"
		sec_tags.add_child(ai_badge)


func _make_metric_chip(
	label_text: String,
	val_text: String,
	delta_text: String,
	delta_col: Color,
	tip: String,
	val_col: Color = IronTheme.INK_PRIMARY,
	icon_key: String = ""
) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", IronTheme.make_box(Color.TRANSPARENT, Color.TRANSPARENT, 4, 0, 6, 4))
	pc.tooltip_text = tip
	var icon := IronTheme.make_icon_rect(icon_key, 20)
	if icon != null:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		row.add_child(icon)
		var vb_i := VBoxContainer.new()
		vb_i.add_theme_constant_override("separation", 0)
		vb_i.alignment = BoxContainer.ALIGNMENT_CENTER
		vb_i.add_child(IronTheme.make_label(val_text, 13, val_col, true))
		if not delta_text.is_empty():
			vb_i.add_child(IronTheme.make_label(delta_text, 11, delta_col))
		row.add_child(vb_i)
		pc.add_child(row)
		return pc
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	pc.add_child(vb)

	vb.add_child(IronTheme.make_label(label_text, 10, IronTheme.INK_MUTED))
	var vh := HBoxContainer.new()
	vh.add_theme_constant_override("separation", 4)
	vh.add_child(IronTheme.make_label(val_text, 13, val_col, true))
	if not delta_text.is_empty():
		vh.add_child(IronTheme.make_label(delta_text, 11, delta_col))
	vb.add_child(vh)
	return pc


func set_compact_mode(compact: bool) -> void:
	if _compact_mode == compact and _btn_end_month != null:
		return
	_compact_mode = compact
	if _primary_row != null:
		_primary_row.add_theme_constant_override("separation", 6 if compact else 10)
	if _btn_end_month != null:
		_btn_end_month.custom_minimum_size = Vector2(88 if compact else 114, 34)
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
