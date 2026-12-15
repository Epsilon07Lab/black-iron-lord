class_name TerritoryPanel
extends VBoxContainer

# ============================================================================
# 《黑铁领主》V0.3.0 领地建设与民生市场面板
# - 区块切换、6 建筑槽（建造/升级/拆除改建，显示建造剩余月数与等级）
# - 五大类 18 种建筑目录（带前置与锁定提示）
# - 领地市场买卖（买10/买50/卖10/卖50）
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

const TRADABLE_RESOURCES: Array[String] = [
	"food",
	"wood",
	"stone",
	"metal",
	"gems",
	"magicMaterials",
	"herbs",
	"tools",
	"weapons",
]

const BUILDING_ORDER: Array[String] = [
	"farm", "lumber_camp", "quarry", "iron_mine",
	"forge", "workshop", "alchemy_lab",
	"housing", "tavern", "market", "stock_exchange",
	"barracks", "archery_range", "city_wall", "arcane_spire",
	"manor_hall", "council_hall", "royal_palace", "imperial_senate",
]

var _state: Dictionary = {}
var _selected_district_id: String = ""
var _catalog_open: bool = true
var _category_filter: String = "all"
var _confirm_demolish_id: String = ""

var _content: VBoxContainer


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	scroll.add_child(_content)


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
	var resources: Dictionary = _state.get("resources", {})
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
	h_left.add_child(IronTheme.make_label("领地建设与民生市场", 16, IronTheme.INK_PRIMARY, true))
	h_left.add_child(IronTheme.make_label("每座领地区块容纳 6 槽建筑，可自由建造、升级至 3 级或拆除改建（返还 50% 木/石/金属）", 11, IronTheme.INK_SECONDARY, false, true))
	header.add_child(h_left)

	var btn_map := Button.new()
	btn_map.text = "前往地图开辟新区块"
	IronTheme.style_button(btn_map, "steel", true)
	btn_map.pressed.connect(func() -> void: jump_to_map.emit())
	header.add_child(btn_map)
	_content.add_child(header)

	# 2. KPI 概览条
	var kpi_grid := GridContainer.new()
	kpi_grid.columns = 4
	kpi_grid.add_theme_constant_override("h_separation", 8)
	var total_pop := int(pop.get("civilians", 0)) + int(pop.get("military", 0))
	var growth := int(ledger.get("populationGrowth", 0))
	kpi_grid.add_child(_make_kpi("已开辟领地区块", "%d / %d" % [districts.size(), max_districts], "总建筑 %d / %d 槽" % [total_buildings, districts.size() * 6]))
	kpi_grid.add_child(_make_kpi("领地总人口 / 容量", "%d / %d" % [total_pop, int(pop.get("capacity", 0))], "平民 %d · 军人 %d" % [int(pop.get("civilians", 0)), int(pop.get("military", 0))]))
	kpi_grid.add_child(_make_kpi("每月人口净增长", "%s/月" % IronTheme.fmt_signed(float(growth)), "每座 1 级民居稳定提供 +5/月 人口", IronTheme.delta_color(float(growth))))
	var shortage := bool(ledger.get("foodShortage", false)) and str(_state.get("race", "")) != "undead"
	kpi_grid.add_child(_make_kpi("领地治安与粮情", "%d / 100" % int(round(float(pop.get("order", 0)))), "口粮告急，请建农田或市场购粮" if shortage else "粮草供应平稳", IronTheme.RUST_BRIGHT if shortage else IronTheme.INK_PRIMARY))
	_content.add_child(kpi_grid)

	# 2.5 国库月度收支明细
	var gb: Dictionary = ledger.get("goldBreakdown", {})
	if not gb.is_empty():
		var gb_inc: Dictionary = gb.get("income", {})
		var gb_exp: Dictionary = gb.get("expenses", {})
		var net_g := int((ledger.get("net", {}) as Dictionary).get("gold", 0))
		var gb_sec := IronTheme.make_section("国库月度收支明细", IronTheme.make_badge("月净 %s金" % IronTheme.fmt_signed(float(net_g)), "moss" if net_g >= 0 else "rust"))
		var gb_body: VBoxContainer = gb_sec["body"]
		var gb_cols := HBoxContainer.new()
		gb_cols.add_theme_constant_override("separation", 12)
		var inc_box := VBoxContainer.new()
		inc_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inc_box.add_theme_constant_override("separation", 2)
		var inc_parts: Array[String] = []
		if int(gb_inc.get("territory", 0)) > 0: inc_parts.append("地块产出 +%d" % int(gb_inc.get("territory", 0)))
		if int(gb_inc.get("buildings", 0)) > 0: inc_parts.append("建筑税收 +%d" % int(gb_inc.get("buildings", 0)))
		if int(gb_inc.get("industry", 0)) > 0: inc_parts.append("商栈炼金 +%d" % int(gb_inc.get("industry", 0)))
		if int(gb_inc.get("tradePacts", 0)) > 0: inc_parts.append("通商协定 +%d（%d份）" % [int(gb_inc.get("tradePacts", 0)), int(gb.get("tradePactCount", 0))])
		if int(gb_inc.get("tribute", 0)) > 0: inc_parts.append("臣属岁贡 +%d" % int(gb_inc.get("tribute", 0)))
		if int(gb_inc.get("warTax", 0)) > 0: inc_parts.append("战争税 +%d" % int(gb_inc.get("warTax", 0)))
		if int(gb_inc.get("dividends", 0)) > 0: inc_parts.append("股市分红 +%d" % int(gb_inc.get("dividends", 0)))
		inc_box.add_child(IronTheme.make_label("月收入：%s" % (" · ".join(inc_parts) if not inc_parts.is_empty() else "0"), 11, IronTheme.MOSS_BRIGHT, false, true))
		var tp_items: Array = gb.get("tradePactItems", [])
		if not tp_items.is_empty():
			var tp_strs: Array[String] = []
			for tp_var in tp_items:
				if tp_var is Dictionary:
					var tp: Dictionary = tp_var
					tp_strs.append("%s +%d(%d%%)" % [str(tp.get("name", "")), int(tp.get("gold", 0)), int(tp.get("efficiencyPct", 100))])
			inc_box.add_child(IronTheme.make_label("通商明细：%s" % "、".join(tp_strs), 10, IronTheme.INK_MUTED, false, true))
		gb_cols.add_child(inc_box)
		var exp_box := VBoxContainer.new()
		exp_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		exp_box.add_theme_constant_override("separation", 2)
		var exp_parts: Array[String] = []
		if int(gb_exp.get("buildings", 0)) > 0: exp_parts.append("建筑维护 -%d" % int(gb_exp.get("buildings", 0)))
		if int(gb_exp.get("officers", 0)) > 0: exp_parts.append("官僚俸禄 -%d" % int(gb_exp.get("officers", 0)))
		if int(gb_exp.get("army", 0)) > 0:
			var fl_pct := int(gb.get("forceLimitMultPct", 100))
			exp_parts.append("军团军饷 -%d%s" % [int(gb_exp.get("army", 0)), ("(超编×%.2f)" % (float(fl_pct) / 100.0)) if fl_pct > 100 else ""])
		if int(gb_exp.get("admin", 0)) > 0: exp_parts.append("疆域行政 -%d" % int(gb_exp.get("admin", 0)))
		exp_box.add_child(IronTheme.make_label("月支出：%s" % (" · ".join(exp_parts) if not exp_parts.is_empty() else "0"), 11, IronTheme.RUST_BRIGHT, false, true))
		gb_cols.add_child(exp_box)
		gb_body.add_child(gb_cols)
		_content.add_child(gb_sec["panel"])

	# 2.6 领地税政与战争税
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
	var tax_sec := IronTheme.make_section(
		"领地税政与战争税",
		IronTheme.make_badge("臣民态度：%s（治安 %d）" % [str(att_info.label), order_now], str(att_info.variant))
	)
	var tax_body: VBoxContainer = tax_sec["body"]
	tax_body.add_child(IronTheme.make_label(str(att_info.desc), 11, IronTheme.INK_SECONDARY, false, true))
	var tax_row := HFlowContainer.new()
	tax_row.add_theme_constant_override("h_separation", 6)
	tax_row.add_theme_constant_override("v_separation", 6)
	for lv_var in GameConstants.TAX_LEVEL_ORDER:
		var lv_key := str(lv_var)
		var tdef: Dictionary = GameConstants.TAX_LEVELS[lv_key]
		var tbtn := Button.new()
		tbtn.text = str(tdef.name)
		tbtn.tooltip_text = str(tdef.summary)
		IronTheme.style_button(tbtn, "primary" if cur_tax_lv == lv_key else "default", true)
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
		IronTheme.style_button(btn, "primary" if is_act else "default", true)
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

		var right_tools := HBoxContainer.new()
		right_tools.add_theme_constant_override("separation", 6)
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
		slots_grid.columns = 3
		slots_grid.add_theme_constant_override("h_separation", 8)
		slots_grid.add_theme_constant_override("v_separation", 8)
		sec_body.add_child(slots_grid)

		var b_arr: Array = active_dist.get("buildings", [])
		for slot_var in b_arr:
			var slot: Dictionary = slot_var
			slots_grid.add_child(_make_building_slot_card(active_did, slot, total_manor_halls))

		var empty_cnt := maxi(0, int(active_dist.get("maxBuildings", 6)) - b_arr.size())
		for _i in range(empty_cnt):
			var empty_btn := Button.new()
			empty_btn.text = "+ 空建筑槽\n点击展开/定位下方蓝图兴建"
			empty_btn.custom_minimum_size = Vector2(0, 118)
			empty_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			IronTheme.style_button(empty_btn, "ghost", false)
			empty_btn.add_theme_stylebox_override("normal", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER_STRONG, 5, 1, 8, 8))
			empty_btn.pressed.connect(func() -> void:
				_catalog_open = true
				_rebuild()
			)
			slots_grid.add_child(empty_btn)

		_content.add_child(sec["panel"])

		# 5. 五大类 18 种建筑目录
		var toggle_btn := Button.new()
		toggle_btn.text = "收起蓝图" if _catalog_open else "展开五大类 18 种建筑蓝图"
		IronTheme.style_button(toggle_btn, "default", true)
		toggle_btn.pressed.connect(func() -> void:
			_catalog_open = not _catalog_open
			_rebuild()
		)
		var cat_sec := IronTheme.make_section("在「%s」兴建新建筑（五大类 18 种建筑目录）" % str(active_dist.get("name", "")), toggle_btn)
		var cat_body: VBoxContainer = cat_sec["body"]
		if _catalog_open:
			var filter_row := HFlowContainer.new()
			filter_row.add_theme_constant_override("h_separation", 6)
			filter_row.add_theme_constant_override("v_separation", 4)
			for cat in CATEGORY_ORDER:
				var fbtn := Button.new()
				fbtn.text = "全部 %d 种建筑" % BUILDING_ORDER.size() if cat == "all" else str(WorldLore.BUILDING_CATEGORY_LABELS.get(cat, cat))
				IronTheme.style_button(fbtn, "primary" if _category_filter == cat else "default", true)
				fbtn.pressed.connect(func() -> void:
					_category_filter = cat
					_rebuild()
				)
				filter_row.add_child(fbtn)
			cat_body.add_child(filter_row)

			var catalog_grid := GridContainer.new()
			catalog_grid.columns = 3
			catalog_grid.add_theme_constant_override("h_separation", 8)
			catalog_grid.add_theme_constant_override("v_separation", 8)
			cat_body.add_child(catalog_grid)

			for btype in BUILDING_ORDER:
				if not GameConstants.BUILDING_DEFS.has(btype):
					continue
				var bdef: Dictionary = GameConstants.BUILDING_DEFS[btype]
				if _category_filter != "all" and str(bdef.get("category", "")) != _category_filter:
					continue
				catalog_grid.add_child(_make_catalog_card(active_dist, bdef, built_types, current_stage_order))

		_content.add_child(cat_sec["panel"])

	# 6. 领地市场买卖行
	var gold_badge := IronTheme.make_badge("国库金币：%d" % int(floor(float(resources.get("gold", 0.0)))), "bronze")
	var depth_pct := roundi((1.0 - EconomyEngine.get_market_depth_factor(_state)) * 100.0)
	var mkt_title := "领地商栈与动态物资买卖行（买涨卖跌 · 月度回归均衡%s）" % ((" · 通商稳价 -%d%%波动" % depth_pct) if depth_pct > 0 else "")
	var mkt_sec := IronTheme.make_section(mkt_title, gold_badge)
	var mkt_body: VBoxContainer = mkt_sec["body"]
	var mkt_grid := GridContainer.new()
	mkt_grid.columns = 3
	mkt_grid.add_theme_constant_override("h_separation", 8)
	mkt_grid.add_theme_constant_override("v_separation", 8)
	mkt_body.add_child(mkt_grid)

	var gold_stock := float(resources.get("gold", 0.0))
	var market_map: Dictionary = _state.get("market", {}) if _state.get("market", {}) is Dictionary else {}
	for res_key in TRADABLE_RESOURCES:
		var q_b10 := EconomyEngine.quote_market_trade(_state, res_key, "buy", 10)
		var q_b50 := EconomyEngine.quote_market_trade(_state, res_key, "buy", 50)
		var q_s10 := EconomyEngine.quote_market_trade(_state, res_key, "sell", 10)
		var q_s50 := EconomyEngine.quote_market_trade(_state, res_key, "sell", 50)
		var buy10 := int(q_b10.get("totalGold", 10))
		var buy50 := int(q_b50.get("totalGold", 50))
		var sell10 := int(q_s10.get("totalGold", 5))
		var sell50 := int(q_s50.get("totalGold", 25))
		var m_idx := int(market_map.get(res_key, 100))
		var stock := int(floor(float(resources.get(res_key, 0.0))))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 5, 1, 9, 7))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 4)
		var nlbl := IronTheme.make_label(IronTheme.res_name(res_key), 13, IronTheme.INK_PRIMARY, true)
		nlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(nlbl)
		var idx_var := "moss" if m_idx >= 112 else ("rust" if m_idx <= 88 else "default")
		var idx_txt := ("↑%d%% 紧俏" % m_idx) if m_idx >= 112 else (("↓%d%% 滞销" % m_idx) if m_idx <= 88 else "%d%% 平稳" % m_idx)
		top.add_child(IronTheme.make_badge(idx_txt, idx_var))
		top.add_child(IronTheme.make_badge("存 %d" % stock))
		cv.add_child(top)

		cv.add_child(IronTheme.make_label("买10耗 %d金 · 卖10得 %d金（买涨卖跌）" % [buy10, sell10], 11, IronTheme.INK_MUTED))

		var act_row := HBoxContainer.new()
		act_row.add_theme_constant_override("separation", 4)
		var b_buy10 := Button.new()
		b_buy10.text = "买10"
		b_buy10.disabled = gold_stock < float(buy10)
		b_buy10.tooltip_text = "购入 10 耗 %d 金，行情 %d%% → %d%%" % [buy10, int(q_b10.get("startIndex", m_idx)), int(q_b10.get("endIndex", m_idx))]
		IronTheme.style_button(b_buy10, "moss", true)
		b_buy10.pressed.connect(func() -> void: action_requested.emit({ "type": "MARKET_TRADE", "resource": res_key, "mode": "buy", "amount": 10 }))
		act_row.add_child(b_buy10)

		var b_buy50 := Button.new()
		b_buy50.text = "买50"
		b_buy50.disabled = gold_stock < float(buy50)
		b_buy50.tooltip_text = "购入 50 耗 %d 金，行情 %d%% → %d%%" % [buy50, int(q_b50.get("startIndex", m_idx)), int(q_b50.get("endIndex", m_idx))]
		IronTheme.style_button(b_buy50, "moss", true)
		b_buy50.pressed.connect(func() -> void: action_requested.emit({ "type": "MARKET_TRADE", "resource": res_key, "mode": "buy", "amount": 50 }))
		act_row.add_child(b_buy50)

		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act_row.add_child(sp)

		var b_sell10 := Button.new()
		b_sell10.text = "卖10"
		b_sell10.disabled = stock < 10
		b_sell10.tooltip_text = "售出 10 得 %d 金，行情 %d%% → %d%%" % [sell10, int(q_s10.get("startIndex", m_idx)), int(q_s10.get("endIndex", m_idx))]
		IronTheme.style_button(b_sell10, "default", true)
		b_sell10.pressed.connect(func() -> void: action_requested.emit({ "type": "MARKET_TRADE", "resource": res_key, "mode": "sell", "amount": 10 }))
		act_row.add_child(b_sell10)

		var b_sell50 := Button.new()
		b_sell50.text = "卖50"
		b_sell50.disabled = stock < 50
		b_sell50.tooltip_text = "售出 50 得 %d 金，行情 %d%% → %d%%" % [sell50, int(q_s50.get("startIndex", m_idx)), int(q_s50.get("endIndex", m_idx))]
		IronTheme.style_button(b_sell50, "default", true)
		b_sell50.pressed.connect(func() -> void: action_requested.emit({ "type": "MARKET_TRADE", "resource": res_key, "mode": "sell", "amount": 50 }))
		act_row.add_child(b_sell50)

		cv.add_child(act_row)
		mkt_grid.add_child(card)

	_content.add_child(mkt_sec["panel"])

	# 7. 黑铁证券交易所（方案 B：波段差价 + 季末景气分红）
	var ex_lv := EconomyEngine.get_stock_exchange_level(_state)
	var fee_pct := roundi(EconomyEngine.get_stock_fee_rate(_state) * 100.0)
	var ex_badge := IronTheme.make_badge(("Lv.%d 已营业 · 卖出印花税 %d%%" % [ex_lv, fee_pct]) if ex_lv > 0 else "未建成 · 需地方领主+市场+黑铁交易所", "bronze" if ex_lv > 0 else "rust")
	var ex_sec := IronTheme.make_section("黑铁证券交易所 · 「老实赚钱，很枯燥吧。」", ex_badge)
	var ex_body: VBoxContainer = ex_sec["body"]
	var div_info := EconomyEngine.compute_quarterly_dividends(_state)
	var cur_month := int(_state.get("month", 3))
	var q_note := "本月为季末结算月（%d月），持仓景气股将在推进下月时自动派发股息。" % cur_month if bool(div_info.isQuarterEnd) else "每逢 3/6/9/12 月底按持仓景气度派发约 2.5% 季末分红（当前持仓预计分红 %d 金）。" % int(div_info.total)
	ex_body.add_child(IronTheme.make_label("股价随战事、税政、建设与商路动态涨跌；单股上限 %d 股。%s" % [GameConstants.STOCK_MAX_SHARES, q_note], 11, IronTheme.INK_SECONDARY, false, true))

	var ex_grid := GridContainer.new()
	ex_grid.columns = 2
	ex_grid.add_theme_constant_override("h_separation", 8)
	ex_grid.add_theme_constant_override("v_separation", 8)
	ex_body.add_child(ex_grid)

	var stocks_map: Dictionary = _state.get("stocks", {}) if _state.get("stocks", {}) is Dictionary else {}
	for sid_var in GameConstants.STOCK_ORDER:
		var sid := str(sid_var)
		var sdef: Dictionary = GameConstants.STOCK_DEFS[sid]
		var st: Dictionary = stocks_map.get(sid, {}) if stocks_map.get(sid, {}) is Dictionary else {}
		var price := int(st.get("price", sdef.basePrice))
		var chg := int(st.get("changePct", 0))
		var shares := int(st.get("shares", 0))
		var avg_cost := int(st.get("avgCost", 0))
		var eligible := bool(st.get("dividendEligible", true)) and price >= int(sdef.basePrice)
		var note := str(st.get("note", "初登牌价，交投平稳"))

		var scard := PanelContainer.new()
		scard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scard.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 5, 1, 9, 7))
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 4)
		scard.add_child(sv)

		var stop := HBoxContainer.new()
		stop.add_theme_constant_override("separation", 4)
		var snlbl := IronTheme.make_label("%s（%s）" % [str(sdef.name), str(sdef.sector)], 12, IronTheme.INK_PRIMARY, true)
		snlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stop.add_child(snlbl)
		var chg_var := "moss" if chg > 0 else ("rust" if chg < 0 else "default")
		stop.add_child(IronTheme.make_badge("%d金 (%s%%)" % [price, IronTheme.fmt_signed(float(chg))], chg_var))
		stop.add_child(IronTheme.make_badge("景气分红" if eligible else "停发分红", "moss" if eligible else "default"))
		sv.add_child(stop)

		var hold_str := "持 %d 股 · 均价 %d 金（浮盈 %s 金）" % [shares, avg_cost, IronTheme.fmt_signed(float((price - avg_cost) * shares))] if shares > 0 else "未持仓（基准价 %d 金）" % int(sdef.basePrice)
		sv.add_child(IronTheme.make_label("%s ｜ 动因：%s" % [hold_str, note], 10, IronTheme.INK_SECONDARY, false, true))

		var srow := HBoxContainer.new()
		srow.add_theme_constant_override("separation", 4)
		var q_b5 := EconomyEngine.quote_stock_trade(_state, sid, "buy", 5)
		var q_b20 := EconomyEngine.quote_stock_trade(_state, sid, "buy", 20)
		var q_s5 := EconomyEngine.quote_stock_trade(_state, sid, "sell", 5)
		var q_sall := EconomyEngine.quote_stock_trade(_state, sid, "sell", maxi(1, shares))

		var bs5 := Button.new()
		bs5.text = "买5"
		bs5.disabled = ex_lv <= 0 or shares + 5 > GameConstants.STOCK_MAX_SHARES or gold_stock < float(int(q_b5.get("netGold", 999999)))
		bs5.tooltip_text = "买入 5 股耗 %d 金（股价 %d→%d）" % [int(q_b5.get("netGold", 0)), int(q_b5.get("startPrice", price)), int(q_b5.get("endPrice", price))]
		IronTheme.style_button(bs5, "moss", true)
		bs5.pressed.connect(func() -> void: action_requested.emit({"type": "TRADE_STOCK", "stockId": sid, "mode": "buy", "shares": 5}))
		srow.add_child(bs5)

		var bs20 := Button.new()
		bs20.text = "买20"
		bs20.disabled = ex_lv <= 0 or shares + 20 > GameConstants.STOCK_MAX_SHARES or gold_stock < float(int(q_b20.get("netGold", 999999)))
		bs20.tooltip_text = "买入 20 股耗 %d 金（股价 %d→%d）" % [int(q_b20.get("netGold", 0)), int(q_b20.get("startPrice", price)), int(q_b20.get("endPrice", price))]
		IronTheme.style_button(bs20, "moss", true)
		bs20.pressed.connect(func() -> void: action_requested.emit({"type": "TRADE_STOCK", "stockId": sid, "mode": "buy", "shares": 20}))
		srow.add_child(bs20)

		var ssp := Control.new()
		ssp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		srow.add_child(ssp)

		var ss5 := Button.new()
		ss5.text = "卖5"
		ss5.disabled = ex_lv <= 0 or shares < 5
		ss5.tooltip_text = "卖出 5 股实得 %d 金（含印花税 %d 金）" % [int(q_s5.get("netGold", 0)), int(q_s5.get("feeGold", 0))]
		IronTheme.style_button(ss5, "default", true)
		ss5.pressed.connect(func() -> void: action_requested.emit({"type": "TRADE_STOCK", "stockId": sid, "mode": "sell", "shares": 5}))
		srow.add_child(ss5)

		var ssall := Button.new()
		ssall.text = "全卖"
		ssall.disabled = ex_lv <= 0 or shares <= 0
		ssall.tooltip_text = "清仓 %d 股实得 %d 金（含印花税 %d 金）" % [shares, int(q_sall.get("netGold", 0)), int(q_sall.get("feeGold", 0))]
		IronTheme.style_button(ssall, "default", true)
		ssall.pressed.connect(func() -> void: action_requested.emit({"type": "TRADE_STOCK", "stockId": sid, "mode": "sell", "shares": shares}))
		srow.add_child(ssall)

		sv.add_child(srow)
		ex_grid.add_child(scard)

	_content.add_child(ex_sec["panel"])


func _make_kpi(title: String, val: String, note: String, val_col: Color = IronTheme.INK_PRIMARY) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER, 5, 1, 10, 7))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	pc.add_child(vb)
	vb.add_child(IronTheme.make_label(title, 11, IronTheme.INK_MUTED))
	vb.add_child(IronTheme.make_label(val, 15, val_col, true))
	vb.add_child(IronTheme.make_label(note, 10, IronTheme.INK_SECONDARY, false, true))
	return pc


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
			IronTheme.style_button(btn_up, "primary", true)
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


func _make_catalog_card(active_dist: Dictionary, bdef: Dictionary, built_types: Dictionary, current_stage_order: int) -> PanelContainer:
	var btype := str(bdef.get("type", ""))
	var req_stage := str(bdef.get("requiredStage", "manor_lord"))
	var req_stage_order := int((GameConstants.STAGE_DEFS.get(req_stage, {}) as Dictionary).get("order", 1))
	var empire_est := bool((_state.get("empire", {}) as Dictionary).get("established", false))
	var empire_locked := bool(bdef.get("requiresEmpire", false)) and not empire_est
	var stage_locked := current_stage_order < req_stage_order
	var req_bldg := str(bdef.get("requiredBuilding", "")) if bdef.get("requiredBuilding", null) != null else ""
	var req_bldg_missing := not req_bldg.is_empty() and not built_types.has(req_bldg)

	var dup_unique := false
	if bool(bdef.get("uniquePerDistrict", false)):
		for b_var in active_dist.get("buildings", []):
			if str((b_var as Dictionary).get("type", "")) == btype:
				dup_unique = true
				break
	var slots_full := (active_dist.get("buildings", []) as Array).size() >= int(active_dist.get("maxBuildings", 6))

	var lock_reason := ""
	if empire_locked:
		lock_reason = "需建立帝国"
	elif stage_locked:
		lock_reason = "需阶段：%s" % str((WorldLore.STAGE_LORE.get(req_stage, {}) as Dictionary).get("title", req_stage))
	elif req_bldg_missing:
		lock_reason = "需前置：%s" % str((GameConstants.BUILDING_DEFS.get(req_bldg, {}) as Dictionary).get("name", req_bldg))
	elif dup_unique:
		lock_reason = "每区块限建 1 座"
	elif slots_full:
		lock_reason = "当前区块 6 槽已满"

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
	IronTheme.style_button(btn_build, "primary", true)
	var did := str(active_dist.get("id", ""))
	btn_build.pressed.connect(func() -> void:
		action_requested.emit({ "type": "BUILD_BUILDING", "districtId": did, "buildingType": btype })
	)
	foot.add_child(btn_build)
	vb.add_child(foot)

	return card
