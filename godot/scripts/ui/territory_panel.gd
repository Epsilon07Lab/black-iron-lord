class_name TerritoryPanel
extends VBoxContainer

# ============================================================================
# 《黑铁领主》领地建设面板
# - 国库收支与税政、区块切换、6 建筑槽（建造/升级/拆除改建）
# - 五大类建筑目录（带前置与锁定提示）；物资与股票买卖见 ExchangePanel
# ============================================================================

signal action_requested(action: Dictionary)
signal district_selected(district_id: String)
signal jump_to_map()
signal jump_to_empire()

const DISTRICT_KIND_LABELS: Dictionary = {
	"manor": "核心庄园",
	"village": "附庸村庄",
	"town": "领地城镇",
	"fortress": "边防要塞",
	"capital": "王都核心",
}

const CATEGORY_ORDER: Array[String] = ["all", "economy", "industry", "civic", "military", "politics"]

const BUILDING_ORDER: Array[String] = [
	"farm", "lumber_camp", "quarry", "iron_mine",
	"smelter", "forge", "workshop", "alchemy_lab", "mana_refinery",
	"housing", "tavern", "market", "stock_exchange", "trade_port",
	"barracks", "archery_range", "city_wall", "arcane_spire", "griffin_aerie",
	"manor_hall", "council_hall", "royal_palace", "imperial_senate",
]

var _state: Dictionary = {}
var _selected_district_id: String = ""
var _show_locked: bool = false
var _category_filter: String = "all"
var _confirm_demolish_id: String = ""
var _grid_cols: int = 3

var _content: VBoxContainer


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(scroll)

	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	scroll.add_child(_content)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_node_ready():
		var next_cols := 2 if (size.x > 0.0 and size.x < 700.0) else 3
		if next_cols != _grid_cols:
			_grid_cols = next_cols
			if not _state.is_empty():
				_rebuild()


func update_view(state: Dictionary, selected_district_id: String) -> void:
	_state = state
	if not selected_district_id.is_empty():
		_selected_district_id = selected_district_id
	_rebuild()


func _rebuild() -> void:
	if _content == null or _state.is_empty():
		return
	IronTheme.clear_children(_content)

	var districts: Array = _state.get("districts", [])
	var roster: Array = _state.get("roster", [])
	var hexes: Array = _state.get("hexes", [])
	var pop: Dictionary = _state.get("population", {})
	var ledger: Dictionary = _state.get("previewLedger", {})
	var stage_key := str(_state.get("stage", "manor_lord"))
	var stage_def: Dictionary = GameConstants.STAGE_DEFS.get(stage_key, {})
	var current_stage_order := int(stage_def.get("order", 1))
	var max_districts := int(stage_def.get("maxDistricts", 3))

	# 寻找当前选中区块
	var active_dist: Dictionary = {}
	for d_var in districts:
		var d: Dictionary = d_var
		if str(d.get("id", "")) == _selected_district_id:
			active_dist = d
			break
	if active_dist.is_empty() and districts.size() > 0:
		active_dist = districts[0]
		_selected_district_id = str(active_dist.get("id", ""))

	# 统计全领地已建成建筑与领主府邸数量
	var built_types: Dictionary = {}
	var total_manor_halls := 0
	var total_buildings := 0
	for d_var in districts:
		var d: Dictionary = d_var
		var b_arr: Array = d.get("buildings", [])
		total_buildings += b_arr.size()
		for b_var in b_arr:
			var b: Dictionary = b_var
			var btype := str(b.get("type", ""))
			if int(b.get("activeLevel", 0)) > 0 or int(b.get("monthsLeft", 0)) == 0:
				built_types[btype] = true
			if btype == "manor_hall":
				total_manor_halls += 1

	# 1. 页头
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	var h_left := VBoxContainer.new()
	h_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_left.add_child(IronTheme.make_label("领地与建设", 16, IronTheme.INK_PRIMARY, true))
	h_left.add_child(IronTheme.make_label("区块 %d / %d · 建筑 %d / %d 槽 · 每槽可升至 3 级，拆除返还 50%% 木/石/金属" % [districts.size(), max_districts, total_buildings, districts.size() * 6], 11, IronTheme.INK_SECONDARY, false, true))
	header.add_child(h_left)

	var btn_map := Button.new()
	btn_map.text = "前往地图开辟新区块"
	IronTheme.style_button(btn_map, "steel", true)
	btn_map.pressed.connect(func() -> void: jump_to_map.emit())
	header.add_child(btn_map)
	_content.add_child(header)

	if bool(ledger.get("foodShortage", false)) and str(_state.get("race", "")) != "undead":
		_content.add_child(IronTheme.make_label("口粮告急：请建农场，或到「黑铁交易所」购粮。", 12, IronTheme.RUST_BRIGHT, true, true))

	# 2. 国库与税政（收支明细悬停查看）
	var order_now := int(round(float(pop.get("order", 75))))
	var att_info := EconomyEngine.get_subject_attitude(order_now)
	var tax_pol: Dictionary = _state.get("taxPolicy", GameConstants.default_tax_policy()) if _state.get("taxPolicy", {}) is Dictionary else GameConstants.default_tax_policy()
	var cur_tax_lv := str(tax_pol.get("level", "normal"))
	var cur_war_tax := bool(tax_pol.get("warTax", false))
	var has_war := false
	for f_var in _state.get("factions", []):
		if f_var is Dictionary and bool((f_var as Dictionary).get("alive", false)) and bool((f_var as Dictionary).get("atWarWithPlayer", false)):
			has_war = true
			break
	var net_g := int((ledger.get("net", {}) as Dictionary).get("gold", 0))
	var tax_sec := IronTheme.make_section(
		"国库与税政",
		IronTheme.make_badge("臣民态度：%s" % str(att_info.label), str(att_info.variant))
	)
	tax_sec["panel"].tooltip_text = IronTheme.format_gold_breakdown_tooltip(ledger)
	var tax_body: VBoxContainer = tax_sec["body"]
	var gold_line := HBoxContainer.new()
	gold_line.add_theme_constant_override("separation", 8)
	gold_line.add_child(IronTheme.make_label("月净 %s 金" % IronTheme.fmt_signed(float(net_g)), 13, IronTheme.delta_color(float(net_g)), true))
	var gb_lbl := IronTheme.make_label(IronTheme.format_gold_breakdown_compact(ledger), 11, IronTheme.INK_SECONDARY, false, true)
	gb_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gold_line.add_child(gb_lbl)
	tax_body.add_child(gold_line)
	var tax_row := HFlowContainer.new()
	tax_row.add_theme_constant_override("h_separation", 6)
	tax_row.add_theme_constant_override("v_separation", 6)
	for lv_var in GameConstants.TAX_LEVEL_ORDER:
		var lv_key := str(lv_var)
		var tdef: Dictionary = GameConstants.TAX_LEVELS[lv_key]
		var tbtn := Button.new()
		tbtn.text = str(tdef.name)
		tbtn.tooltip_text = str(tdef.summary)
		IronTheme.style_button(tbtn, "selected" if cur_tax_lv == lv_key else "default", true)
		tbtn.pressed.connect(func() -> void: action_requested.emit({"type": "SET_TAX_POLICY", "level": lv_key, "warTax": cur_war_tax}))
		tax_row.add_child(tbtn)
	var wbtn := Button.new()
	wbtn.text = "停征战争税" if cur_war_tax else "征收战争税"
	wbtn.disabled = (not has_war) and (not cur_war_tax)
	wbtn.tooltip_text = "战时额外加征战争税并减免 15% 军饷，每月治安 -4、人口增长 -15%（停战后自动停征）" if has_war else "须至少与 1 个势力交战方可征收战争税"
	IronTheme.style_button(wbtn, "danger" if cur_war_tax else "amber", true)
	wbtn.pressed.connect(func() -> void: action_requested.emit({"type": "SET_TAX_POLICY", "level": cur_tax_lv, "warTax": not cur_war_tax}))
	tax_row.add_child(wbtn)
	tax_body.add_child(tax_row)
	tax_body.add_child(IronTheme.make_label(str(att_info.desc), 10, IronTheme.INK_MUTED, false, true))
	_content.add_child(tax_sec["panel"])

	# 3. 多区块切换栏
	var dist_tabs := HFlowContainer.new()
	dist_tabs.add_theme_constant_override("h_separation", 6)
	dist_tabs.add_theme_constant_override("v_separation", 6)
	for d_var in districts:
		var d: Dictionary = d_var
		var did := str(d.get("id", ""))
		var is_act := did == _selected_district_id
		var kind_str := str(DISTRICT_KIND_LABELS.get(str(d.get("kind", "village")), "区块"))
		var b_cnt := (d.get("buildings", []) as Array).size()
		var max_b := int(d.get("maxBuildings", 6))
		var btn := Button.new()
		btn.text = "%s · %s (%d/%d)" % [str(d.get("name", "")), kind_str, b_cnt, max_b]
		IronTheme.style_button(btn, "selected" if is_act else "default", true)
		btn.pressed.connect(func() -> void:
			_selected_district_id = did
			_confirm_demolish_id = ""
			district_selected.emit(did)
			_rebuild()
		)
		dist_tabs.add_child(btn)
	_content.add_child(dist_tabs)

	# 4. 当前选中区块 6 槽建筑网格
	if not active_dist.is_empty():
		var active_did := str(active_dist.get("id", ""))
		var linked_hex: Variant = HexMapEngine.find_hex(hexes, str(active_dist.get("hexId", "")))
		var gov_id: Variant = active_dist.get("governorId", null)
		var gov_name := "领主直辖"
		if gov_id != null:
			for c_var in roster:
				var c: Dictionary = c_var
				if str(c.get("id", "")) == str(gov_id):
					gov_name = str(c.get("name", "总督"))
					break

		var right_tools := HFlowContainer.new()
		right_tools.add_theme_constant_override("h_separation", 6)
		right_tools.add_theme_constant_override("v_separation", 4)
		if typeof(linked_hex) == TYPE_DICTIONARY and HexMapEngine.is_coastal_hex(linked_hex as Dictionary, hexes):
			right_tools.add_child(IronTheme.make_badge("沿海省份", "bronze"))
		right_tools.add_child(IronTheme.make_badge("总督：%s" % gov_name, "steel"))
		var btn_gov := Button.new()
		btn_gov.text = "委任总督"
		IronTheme.style_button(btn_gov, "default", true)
		btn_gov.pressed.connect(func() -> void: jump_to_empire.emit())
		right_tools.add_child(btn_gov)

		var sec_title := "%s · 建筑槽 (%d/%d)" % [str(active_dist.get("name", "")), (active_dist.get("buildings", []) as Array).size(), int(active_dist.get("maxBuildings", 6))]
		var sec := IronTheme.make_section(sec_title, right_tools)
		var sec_body: VBoxContainer = sec["body"]

		if typeof(linked_hex) == TYPE_DICTIONARY:
			var lh: Dictionary = linked_hex
			var ntype := str(lh.get("nodeType", "none"))
			var nlore: Dictionary = WorldLore.NODE_LORE.get(ntype, {})
			var ny := IronTheme.get_node_yields(ntype)
			sec_body.add_child(IronTheme.make_label(
				"关联地块：%s（%s · 产出 %s/月）" % [str(lh.get("name", "")), str(nlore.get("name", ntype)), IronTheme.format_cost(ny)],
				11,
				IronTheme.INK_SECONDARY
			))

		var slots_grid := GridContainer.new()
		slots_grid.columns = _grid_cols
		slots_grid.add_theme_constant_override("h_separation", 8)
		slots_grid.add_theme_constant_override("v_separation", 8)
		sec_body.add_child(slots_grid)

		var b_arr: Array = active_dist.get("buildings", [])
		for slot_var in b_arr:
			var slot: Dictionary = slot_var
			slots_grid.add_child(_make_building_slot_card(active_did, slot, total_manor_halls))

		var empty_cnt := maxi(0, int(active_dist.get("maxBuildings", 6)) - b_arr.size())
		for _i in range(empty_cnt):
			var empty_card := PanelContainer.new()
			empty_card.custom_minimum_size = Vector2(0, 118)
			empty_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			empty_card.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER_STRONG, 5, 1, 8, 8))
			var empty_lbl := IronTheme.make_label("+ 空建筑槽\n可在下方建筑蓝图中选择兴建", 12, IronTheme.INK_MUTED, false, true)
			empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			empty_card.add_child(empty_lbl)
			slots_grid.add_child(empty_card)

		_content.add_child(sec["panel"])

		# 5. 五大类建筑目录（默认常驻展开）
		var cat_sec := IronTheme.make_section("在「%s」兴建新建筑" % str(active_dist.get("name", "")))
		var cat_body: VBoxContainer = cat_sec["body"]
		var filter_row := HFlowContainer.new()
		filter_row.add_theme_constant_override("h_separation", 6)
		filter_row.add_theme_constant_override("v_separation", 4)
		for cat in CATEGORY_ORDER:
			var fbtn := Button.new()
			fbtn.text = "全部 %d 种建筑" % BUILDING_ORDER.size() if cat == "all" else str(WorldLore.BUILDING_CATEGORY_LABELS.get(cat, cat))
			IronTheme.style_button(fbtn, "selected" if _category_filter == cat else "default", true)
			fbtn.pressed.connect(func() -> void:
				_category_filter = cat
				_rebuild()
			)
			filter_row.add_child(fbtn)
		cat_body.add_child(filter_row)

		var catalog_grid := GridContainer.new()
		catalog_grid.columns = _grid_cols
		catalog_grid.add_theme_constant_override("h_separation", 8)
		catalog_grid.add_theme_constant_override("v_separation", 8)
		cat_body.add_child(catalog_grid)

		var hidden_locked := 0
		for btype in BUILDING_ORDER:
			if not GameConstants.BUILDING_DEFS.has(btype):
				continue
			var bdef: Dictionary = GameConstants.BUILDING_DEFS[btype]
			if _category_filter != "all" and str(bdef.get("category", "")) != _category_filter:
				continue
			if not _show_locked and not _catalog_lock_reason(active_dist, bdef, built_types, current_stage_order).is_empty():
				hidden_locked += 1
				continue
			catalog_grid.add_child(_make_catalog_card(active_dist, bdef, built_types, current_stage_order))
		if catalog_grid.get_child_count() == 0:
			cat_body.add_child(IronTheme.make_label("本区块暂无可建建筑（槽位已满或尚未解锁）。", 11, IronTheme.INK_MUTED, false, true))
		if hidden_locked > 0 or _show_locked:
			var lock_btn := Button.new()
			lock_btn.text = "隐藏暂不可建的建筑" if _show_locked else "另有 %d 种建筑暂不可建，点击查看解锁条件" % hidden_locked
			IronTheme.style_button(lock_btn, "ghost", true)
			lock_btn.pressed.connect(func() -> void:
				_show_locked = not _show_locked
				_rebuild()
			)
			cat_body.add_child(lock_btn)

		_content.add_child(cat_sec["panel"])


static func _format_preview_effects(prev: Dictionary) -> String:
	var parts: Array[String] = []
	var net_delta: Dictionary = prev.get("netDelta", {})
	for k in GameConstants.RESOURCE_KEYS:
		var v := int(net_delta.get(k, 0))
		if v != 0:
			parts.append("%s%s" % [IronTheme.res_short(str(k)), IronTheme.fmt_signed(float(v))])
	var pop_g := int(prev.get("popGrowthDelta", 0))
	if pop_g != 0:
		parts.append("增长%s" % IronTheme.fmt_signed(float(pop_g)))
	var pop_c := int(prev.get("popCapDelta", 0))
	if pop_c != 0:
		parts.append("人口上限%s" % IronTheme.fmt_signed(float(pop_c)))
	var ord_d := int(prev.get("orderDelta", 0))
	if ord_d != 0:
		parts.append("治安%s" % IronTheme.fmt_signed(float(ord_d)))
	var def_d := int(prev.get("defenseDelta", 0))
	if def_d != 0:
		parts.append("防御%s" % IronTheme.fmt_signed(float(def_d)))
	return " · ".join(parts)


func _make_building_slot_card(district_id: String, slot: Dictionary, total_manor_halls: int) -> PanelContainer:
	var btype := str(slot.get("type", ""))
	var slot_id := str(slot.get("id", ""))
	var level := int(slot.get("level", 1))
	var active_level := int(slot.get("activeLevel", 1))
	var months_left := int(slot.get("monthsLeft", 0))
	var bdef: Dictionary = GameConstants.BUILDING_DEFS.get(btype, {})
	var is_working := months_left > 0

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if WorldLore.BUILDING_LORE.has(btype):
		card.tooltip_text = str(WorldLore.BUILDING_LORE[btype])
	card.add_theme_stylebox_override("panel", IronTheme.make_box(
		IronTheme.BG_PARCHMENT if is_working else IronTheme.BG_INSET,
		IronTheme.AMBER_BORDER if is_working else IronTheme.BORDER_STRONG,
		5,
		1,
		9,
		8
	))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	card.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	var nlbl := IronTheme.make_label(str(bdef.get("name", btype)), 13, IronTheme.INK_PRIMARY, true)
	nlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nlbl.clip_text = true
	nlbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(nlbl)
	head.add_child(IronTheme.make_badge("Lv.%d" % level, "bronze"))
	head.add_child(IronTheme.make_badge(str(WorldLore.BUILDING_CATEGORY_LABELS.get(str(bdef.get("category", "")), ""))))
	vb.add_child(head)

	if is_working:
		var status_txt := ("建造中 · 余 %d 月" % months_left) if active_level == 0 else ("扩建中（现按Lv.%d运作）· 余 %d 月" % [active_level, months_left])
		vb.add_child(IronTheme.make_badge(status_txt, "amber"))

	var eff_lv := maxi(1, active_level if active_level > 0 else level)
	var produces: Dictionary = bdef.get("produces", {})
	if not produces.is_empty():
		vb.add_child(IronTheme.make_label("产出：%s/月" % IronTheme.format_cost(produces, float(eff_lv)), 11, IronTheme.MOSS_BRIGHT))
	var consumes: Dictionary = bdef.get("consumes", {}) if bdef.has("consumes") and typeof(bdef["consumes"]) == TYPE_DICTIONARY else {}
	if not consumes.is_empty():
		vb.add_child(IronTheme.make_label("消耗：%s/月" % IronTheme.format_cost(consumes, float(eff_lv)), 11, IronTheme.AMBER))
	var pop_g := int(bdef.get("popGrowthPerMonth", 0))
	var pop_c := int(bdef.get("popCapBonus", 0))
	if pop_g > 0 or pop_c > 0:
		var p_txt := ("+%d人口/月 · " % pop_g if pop_g > 0 else "") + ("容量+%d" % pop_c)
		vb.add_child(IronTheme.make_label(p_txt, 11, IronTheme.MOSS_BRIGHT))
	var def_b := int(bdef.get("defenseBonus", 0))
	if def_b > 0:
		vb.add_child(IronTheme.make_label("防御 +%d" % def_b, 11, IronTheme.STEEL_BRIGHT))
	vb.add_child(IronTheme.make_label("维护：%d金/月" % int(bdef.get("upkeepGold", 0)), 11, IronTheme.INK_MUTED))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)

	# 操作按钮行
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 6)
	if _confirm_demolish_id == slot_id:
		var btn_ok := Button.new()
		btn_ok.text = "确认拆除"
		IronTheme.style_button(btn_ok, "danger", true)
		btn_ok.pressed.connect(func() -> void:
			_confirm_demolish_id = ""
			action_requested.emit({ "type": "DEMOLISH_BUILDING", "districtId": district_id, "buildingId": slot_id })
		)
		acts.add_child(btn_ok)

		var btn_cancel := Button.new()
		btn_cancel.text = "取消"
		IronTheme.style_button(btn_cancel, "default", true)
		btn_cancel.pressed.connect(func() -> void:
			_confirm_demolish_id = ""
			_rebuild()
		)
		acts.add_child(btn_cancel)
	else:
		if level < 3:
			var next_lv := level + 1
			var mult := float(bdef.get("upgradeMult2", 1.5)) if next_lv == 2 else float(bdef.get("upgradeMult3", 2.0))
			var cost: Dictionary = bdef.get("cost", {})
			var can_up := (not is_working) and IronTheme.can_afford(_state, cost, mult)
			var up_prev := ActionPreview.preview_building(_state, district_id, btype, "upgrade", slot_id)
			var up_eff := _format_preview_effects(up_prev)
			var up_risks: Array = up_prev.get("risks", [])
			if not up_risks.is_empty():
				vb.add_child(IronTheme.make_label("⚠ 升级风险：%s" % str(up_risks[0]), 10, IronTheme.RUST_BRIGHT, false, true))
			var btn_up := Button.new()
			btn_up.text = "升至 Lv.%d" % next_lv
			btn_up.disabled = not can_up
			var tip_parts: Array[String] = ["升级至 Lv.%d 造价：%s（工期 %d 月）" % [next_lv, IronTheme.format_cost(cost, mult), int(up_prev.get("months", 1))]]
			if not up_eff.is_empty():
				tip_parts.append("预计净变化：%s" % up_eff)
			for r_var in up_risks:
				tip_parts.append("⚠ %s" % str(r_var))
			btn_up.tooltip_text = "\n".join(tip_parts)
			IronTheme.style_button(btn_up, "default", true)
			btn_up.pressed.connect(func() -> void:
				action_requested.emit({ "type": "UPGRADE_BUILDING", "districtId": district_id, "buildingId": slot_id })
			)
			acts.add_child(btn_up)

		var is_last_hall := btype == "manor_hall" and total_manor_halls <= 1
		var btn_del := Button.new()
		btn_del.text = "拆除"
		btn_del.disabled = is_last_hall
		btn_del.tooltip_text = "全领地最后一座核心领主府邸不可拆除" if is_last_hall else "拆除建筑并返还 50% 木/石/金属"
		IronTheme.style_button(btn_del, "danger", true)
		btn_del.pressed.connect(func() -> void:
			_confirm_demolish_id = slot_id
			_rebuild()
		)
		acts.add_child(btn_del)

	vb.add_child(acts)
	return card


func _catalog_lock_reason(active_dist: Dictionary, bdef: Dictionary, built_types: Dictionary, current_stage_order: int) -> String:
	var btype := str(bdef.get("type", ""))
	var req_stage := str(bdef.get("requiredStage", "manor_lord"))
	var req_stage_order := int((GameConstants.STAGE_DEFS.get(req_stage, {}) as Dictionary).get("order", 1))
	var empire_est := bool((_state.get("empire", {}) as Dictionary).get("established", false))
	if bool(bdef.get("requiresEmpire", false)) and not empire_est:
		return "需建立帝国"
	if current_stage_order < req_stage_order:
		return "需阶段：%s" % str((WorldLore.STAGE_LORE.get(req_stage, {}) as Dictionary).get("title", req_stage))
	var req_bldg := str(bdef.get("requiredBuilding", "")) if bdef.get("requiredBuilding", null) != null else ""
	if not req_bldg.is_empty() and not built_types.has(req_bldg):
		return "需前置：%s" % str((GameConstants.BUILDING_DEFS.get(req_bldg, {}) as Dictionary).get("name", req_bldg))
	if bool(bdef.get("requiresCoastal", false)):
		var dh: Variant = HexMapEngine.find_hex(_state.get("hexes", []), str(active_dist.get("hexId", "")))
		if not (dh is Dictionary) or not HexMapEngine.is_coastal_hex(dh as Dictionary, _state.get("hexes", [])):
			return "需沿海区块"
	if bool(bdef.get("uniquePerDistrict", false)):
		for b_var in active_dist.get("buildings", []):
			if str((b_var as Dictionary).get("type", "")) == btype:
				return "每区块限建 1 座"
	if (active_dist.get("buildings", []) as Array).size() >= int(active_dist.get("maxBuildings", 6)):
		return "当前区块 6 槽已满"
	return ""


func _make_catalog_card(active_dist: Dictionary, bdef: Dictionary, built_types: Dictionary, current_stage_order: int) -> PanelContainer:
	var btype := str(bdef.get("type", ""))
	var lock_reason := _catalog_lock_reason(active_dist, bdef, built_types, current_stage_order)
	var is_locked := not lock_reason.is_empty()
	var cost: Dictionary = bdef.get("cost", {})
	var affordable := IronTheme.can_afford(_state, cost)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if WorldLore.BUILDING_LORE.has(btype):
		card.tooltip_text = str(WorldLore.BUILDING_LORE[btype])
	card.add_theme_stylebox_override("panel", IronTheme.make_box(
		IronTheme.BG_VOID if is_locked else IronTheme.BG_INSET,
		IronTheme.BORDER_SUBTLE if is_locked else IronTheme.BORDER_STRONG,
		5,
		1,
		9,
		7
	))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	card.add_child(vb)

	var head := HBoxContainer.new()
	var tlbl := IronTheme.make_label(str(bdef.get("name", btype)), 13, IronTheme.INK_MUTED if is_locked else IronTheme.INK_PRIMARY, true)
	tlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tlbl.clip_text = true
	tlbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(tlbl)
	head.add_child(IronTheme.make_badge(str(WorldLore.BUILDING_CATEGORY_LABELS.get(str(bdef.get("category", "")), ""))))
	vb.add_child(head)

	vb.add_child(IronTheme.make_label(str(bdef.get("shortEffect", "")), 11, IronTheme.INK_SECONDARY, false, true))
	vb.add_child(IronTheme.make_label("造价：%s" % IronTheme.format_cost(cost), 11, IronTheme.INK_BODY, false, true))
	var b_prev := ActionPreview.preview_building(_state, str(active_dist.get("id", "")), btype, "build")
	var eff_months := int(b_prev.get("months", int(bdef.get("months", 1))))
	vb.add_child(IronTheme.make_label("工期：%d 月 · 维护：%d金/月" % [eff_months, int(bdef.get("upkeepGold", 0))], 11, IronTheme.INK_MUTED))
	var eff_txt := _format_preview_effects(b_prev)
	if not eff_txt.is_empty():
		vb.add_child(IronTheme.make_label("投产预计：%s" % eff_txt, 10, IronTheme.MOSS_BRIGHT, false, true))
	var b_risks: Array = b_prev.get("risks", [])
	if not b_risks.is_empty():
		vb.add_child(IronTheme.make_label("⚠ %s" % "；".join(b_risks), 10, IronTheme.RUST_BRIGHT, false, true))

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	var status_badge := IronTheme.make_badge(lock_reason if is_locked else "可兴建", "rust" if is_locked else "moss")
	foot.add_child(status_badge)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)

	var btn_build := Button.new()
	btn_build.text = "兴建" if affordable else "资源不足"
	btn_build.disabled = is_locked or not affordable
	IronTheme.style_button(btn_build, "moss", true)
	var did := str(active_dist.get("id", ""))
	btn_build.pressed.connect(func() -> void:
		action_requested.emit({ "type": "BUILD_BUILDING", "districtId": did, "buildingType": btype })
	)
	foot.add_child(btn_build)
	vb.add_child(foot)

	return card
