class_name TerritoryPanel
extends VBoxContainer

const DistrictArt = preload("res://scripts/map/illuminated_districts.gd")

# ============================================================================
# 《黑铁领主》领地建设面板
# - 国库收支与税政、区块切换、建筑槽（建造/升级/拆除改建/扩建）
# - 五大类建筑目录（带前置与锁定提示）；物资与股票买卖见 ExchangePanel
# ============================================================================

signal action_requested(action: Dictionary)
signal district_selected(district_id: String)
signal jump_to_map()
signal jump_to_empire()
signal tech_requested(tech_id: String)

const DISTRICT_KIND_LABELS: Dictionary = {
	"manor": "核心庄园",
	"village": "附庸村庄",
	"town": "领地城镇",
	"fortress": "边防要塞",
	"capital": "王都核心",
}

const CATEGORY_ORDER: Array[String] = ["suggested", "all", "economy", "industry", "civic", "military", "politics"]
const SECTIONS := {"build":"区块建设", "industry":"产业管理", "finance":"财政与人口"}

const BUILDING_ORDER: Array[String] = [
	"farm", "lumber_camp", "quarry", "iron_mine", "coal_mine", "stud_farm",
	"smelter", "forge", "workshop", "alchemy_lab", "mana_refinery",
	"steelworks", "machine_works", "steam_plant", "mithril_foundry", "rune_works", "harvest_circle",
	"housing", "institute", "tavern", "market", "stock_exchange", "trade_center", "trade_port", "shipyard", "naval_academy", "coastal_battery", "lighthouse",
	"barracks", "archery_range", "stable", "city_wall", "arcane_spire", "griffin_aerie", "academy",
	"manor_hall", "council_hall", "royal_palace", "imperial_senate",
]

var _state: Dictionary = {}
var _selected_district_id: String = ""
var _show_locked: bool = false
var _category_filter: String = "all"
var _confirm_demolish_id: String = ""
var _grid_cols: int = 3

var _content: VBoxContainer
var _production_open := false
var _finance_open := false
var _focused_kind := ""
var _sections: HFlowContainer
var _resource_focus := "metal"


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	_sections = HFlowContainer.new()
	_sections.add_theme_constant_override("h_separation", 6)
	add_child(_sections)
	for id: String in SECTIONS:
		var tab := Button.new()
		tab.name = id
		tab.text = SECTIONS[id]
		tab.pressed.connect(func() -> void:
			open_section(id)
			_rebuild()
		)
		_sections.add_child(tab)
	var catalog := Button.new()
	catalog.name = "BrowseCatalog"
	catalog.text = "建筑蓝图 ↓"
	IronTheme.style_button(catalog, "steel", true)
	catalog.pressed.connect(func() -> void:
		prepare_construction_focus()
		_rebuild()
	)
	_sections.add_child(catalog)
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
		var next_cols := 2 if (size.x > 0.0 and size.x < IronTheme.px(700.0)) else 3
		if next_cols != _grid_cols:
			_grid_cols = next_cols
			if not _state.is_empty():
				_rebuild()


func update_view(state: Dictionary, selected_district_id: String) -> void:
	_state = state
	if not selected_district_id.is_empty():
		_selected_district_id = selected_district_id
	_rebuild()


func manual_topic() -> String:
	if _production_open: return "industry"
	return "budget" if _finance_open else "build"


func open_section(section: String, resource := "") -> void:
	_production_open = section == "industry"
	_finance_open = section == "finance"
	_focused_kind = ""
	if not resource.is_empty(): _resource_focus = resource
	(_content.get_parent() as ScrollContainer).scroll_vertical = 0


func focus_facility(id: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var card := _content.find_child("Facility_" + id, true, false) as Control
	if card != null and card.is_visible_in_tree():
		var scroll := _content.get_parent() as ScrollContainer
		scroll.scroll_vertical = maxi(0, int(card.global_position.y - _content.global_position.y - IronTheme.px(12)))


func prepare_construction_focus(kind := "") -> void:
	_focused_kind = kind
	_finance_open = false
	_production_open = false
	_category_filter = "all"
	_confirm_demolish_id = ""
	# 切页后内容与网格列数可能各重建一次，等待容器布局完成再定位。
	await get_tree().process_frame
	await get_tree().process_frame
	var catalog := _content.get_node_or_null("BuildingCatalog") as Control
	if catalog != null and catalog.is_visible_in_tree():
		var scroll := _content.get_parent() as ScrollContainer
		scroll.scroll_vertical = int(catalog.position.y)
		if not kind.is_empty():
			var card := catalog.find_child("Blueprint_" + kind, true, false) as Control
			if card != null:
				scroll.scroll_vertical = maxi(0, int(card.global_position.y - _content.global_position.y - IronTheme.px(14)))


func _rebuild() -> void:
	if _content == null or _state.is_empty():
		return
	IronTheme.clear_children(_content)
	var selected := "industry" if _production_open else ("finance" if _finance_open else "build")
	for id: String in SECTIONS:
		IronTheme.style_button(_sections.get_node(id), "selected" if selected == id else "default", false)
	_sections.get_node("BrowseCatalog").visible = selected == "build"
	if _production_open:
		_show_production()
		return
	if _finance_open:
		_show_finance()
		return

	var districts: Array = _state.get("districts", [])
	var roster: Array = _state.get("roster", [])
	var hexes: Array = _state.get("hexes", [])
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
	var total_capacity := 0
	for d_var in districts:
		var d: Dictionary = d_var
		var b_arr: Array = d.get("buildings", [])
		total_buildings += b_arr.size()
		total_capacity += int(d.maxBuildings)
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
	h_left.add_child(IronTheme.make_label("区块 %d / %d · 建筑 %d / %d 槽 · 每槽可升至 3 级，拆除返还 50%% 木/石/金属" % [districts.size(), max_districts, total_buildings, total_capacity], 11, IronTheme.INK_SECONDARY, false, true))
	var power := TurnEngine.construction_power(_state)
	h_left.add_child(IronTheme.make_label("全国建造力 %d/%d（每月 +%d） · 同区可并行开工，拆除或催工不返还建造力" % [power.current, power.cap, power.monthly], 12, IronTheme.STEEL_BRIGHT, false, true))
	header.add_child(h_left)


	var btn_map := Button.new()
	btn_map.text = "前往地图开辟新区块"
	IronTheme.style_button(btn_map, "steel", true)
	btn_map.pressed.connect(func() -> void: jump_to_map.emit())
	btn_map.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(btn_map)
	_content.add_child(header)

	if bool(ledger.get("foodShortage", false)) and str(_state.get("race", "")) != "undead":
		_content.add_child(IronTheme.make_alert("口粮告急：请建农场，或到「黑铁交易所」购粮。"))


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
		var job := TurnEngine.district_work(_state, d)
		if not job.is_empty():
			btn.text += " · 施工中"
			btn.tooltip_text = job
		IronTheme.style_button(btn, "selected" if is_act else "default", true)
		btn.pressed.connect(func() -> void:
			_selected_district_id = did
			_confirm_demolish_id = ""
			district_selected.emit(did)
			_rebuild()
		)
		dist_tabs.add_child(btn)
	_content.add_child(dist_tabs)

	# 4. 当前选中区块的工程与建筑网格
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
		if typeof(linked_hex) == TYPE_DICTIONARY and HexMapEngine.is_coastal_hex(linked_hex as Dictionary, hexes):
			right_tools.add_child(IronTheme.make_label("沿海省份", 12, IronTheme.STEEL_BRIGHT))
		right_tools.add_child(IronTheme.make_label("总督 · %s" % gov_name, 12, IronTheme.INK_SECONDARY))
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

			var deposit := HexMapEngine.strategic_resource(lh)
			if not deposit.is_empty():
				sec_body.add_child(IronTheme.make_label("本地资源 · " + IronTheme.res_name(deposit), 11, IronTheme.MOSS_BRIGHT))

		var quota := TurnEngine.expansion_quota(_state)
		var work := TurnEngine.district_work(_state, active_dist)
		var blocked := TurnEngine.construction_lock(_state, active_dist)
		var job_label := "暂无工程" if work.is_empty() else work
		if not blocked.is_empty(): job_label += " · " + blocked
		sec_body.add_child(IronTheme.make_label("本区 · %s　全国扩建 · 已完成 %d，在建 %d，上限 %d" % [job_label, quota.used, quota.pending, quota.limit], 12, IronTheme.INK_SECONDARY, false, true))
		var capacity := int(active_dist.maxBuildings)
		if quota.limit > 0 and capacity < 8 and not active_dist.has("expansionMonths"):
			var plan: Dictionary = TurnEngine.DISTRICT_EXPANSIONS[capacity]
			var reason := TurnEngine.expansion_lock(_state, active_dist)
			var row := HBoxContainer.new()
			sec_body.add_child(row)
			var expand := Button.new()
			expand.text = "扩建至 %d 槽" % (capacity + 1)
			expand.disabled = not reason.is_empty()
			expand.tooltip_text = "扩建可与其他建筑工程同时进行。永久失地释放扩建额度。"
			IronTheme.style_button(expand, "amber", true)
			expand.pressed.connect(func() -> void: action_requested.emit({"type":"EXPAND_BUILDING_SLOTS","districtId":active_did}))
			row.add_child(expand)
			var requirements := IronTheme.make_label("%s · 建造力 %d · %d 月 · 控制力 ≥ %d　%s" % [IronTheme.format_cost(plan.cost), plan.power, plan.months, plan.control, reason], 11, IronTheme.INK_SECONDARY, false, true)
			requirements.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(requirements)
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
			empty_card.add_theme_stylebox_override("panel", IronTheme.make_box(Color.TRANSPARENT, IronTheme.BORDER, 5, 1, 8, 8))
			var empty_lbl := IronTheme.make_label("+ 空建筑槽\n" + ("可在下方建筑蓝图中选择兴建" if blocked.is_empty() else blocked), 12, IronTheme.INK_MUTED, false, true)
			empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			empty_card.add_child(empty_lbl)
			slots_grid.add_child(empty_card)

		_content.add_child(sec["panel"])

		# 5. 五大类建筑目录（默认常驻展开）
		var cat_sec := IronTheme.make_section("在「%s」兴建新建筑" % str(active_dist.get("name", "")))
		cat_sec["panel"].name = "BuildingCatalog"
		var cat_body: VBoxContainer = cat_sec["body"]
		var suggested := LordPath.plans(_state)
		var filter_row := HFlowContainer.new()
		filter_row.add_theme_constant_override("h_separation", 6)
		filter_row.add_theme_constant_override("v_separation", 4)
		for cat in CATEGORY_ORDER:
			var fbtn := Button.new()
			fbtn.text = "推荐建设" if cat == "suggested" else ("全部 %d 种建筑" % BUILDING_ORDER.size() if cat == "all" else str(WorldLore.BUILDING_CATEGORY_LABELS.get(cat, cat)))
			fbtn.name = "Filter_" + cat
			IronTheme.style_button(fbtn, "selected" if _category_filter == cat else "default", true)
			fbtn.pressed.connect(func() -> void:
				_focused_kind = ""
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
		for btype in (suggested if _category_filter == "suggested" else BUILDING_ORDER):
			if not GameConstants.BUILDING_DEFS.has(btype):
				continue
			var bdef: Dictionary = GameConstants.BUILDING_DEFS[btype]
			if _category_filter not in ["all", "suggested"] and str(bdef.get("category", "")) != _category_filter:
				continue
			if btype != _focused_kind and not _show_locked and not _catalog_lock_reason(active_dist, bdef, built_types, current_stage_order).is_empty():
				hidden_locked += 1
				continue
			var card := _make_catalog_card(active_dist, bdef, built_types, current_stage_order)
			card.name = "Blueprint_" + btype
			if btype == _focused_kind or (_category_filter == "suggested" and TurnEngine.building_lock(_state, active_dist, btype).is_empty()):
				card.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BRONZE_BORDER, 5, 1, 9, 7))
			catalog_grid.add_child(card)
		if catalog_grid.get_child_count() == 0:
			var empty := "暂无推荐项目，可按发展方向浏览全部建筑。" if _category_filter == "suggested" else "本区块暂无可建建筑（槽位已满或尚未解锁）。"
			cat_body.add_child(IronTheme.make_label(empty, 12, IronTheme.INK_MUTED, false, true))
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


func _show_finance() -> void:
	var pop: Dictionary = _state.population
	var ledger: Dictionary = _state.previewLedger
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
	var people := IronTheme.make_section("人口与劳力")
	_content.add_child(people.panel)
	var workers := int(EconomyEngine.calculate_district_bonuses(_state).workers)
	var body: VBoxContainer = people.body
	body.add_child(IronTheme.make_label("总人口 %d / %d 人　下月预计 %s 人" % [pop.civilians + pop.military, pop.capacity, IronTheme.fmt_signed(ledger.populationGrowth)], 14, IronTheme.INK_PRIMARY, true, true))
	body.add_child(IronTheme.make_label("平民 %d　军人 %d　工人 %d　剩余劳力 %d" % [pop.civilians, pop.military, workers, pop.civilians - workers], 13, IronTheme.INK_BODY, false, true))
	body.add_child(IronTheme.make_label("治安 %d / 100　预计变化 %s。征兵占用平民，工厂缺人时可以调整生产次序。" % [pop.order, IronTheme.fmt_signed(ledger.orderDelta)], 13, IronTheme.INK_SECONDARY, false, true))
	var details := IronTheme.make_section("金库收支明细")
	details.body.add_child(IronTheme.make_label(IronTheme.format_gold_breakdown_tooltip(ledger), 13, IronTheme.INK_BODY, false, true))
	_content.add_child(details.panel)


func _show_production() -> void:
	var view := EconomyEngine.production_outlook(_state)
	var pop: Dictionary = _state.population
	var workers := "军人 %d    平民 %d    在岗工人 %d    可用劳力 %d" % [pop.military, pop.civilians, view.workers, pop.civilians - view.workers]
	_content.add_child(IronTheme.make_label(workers, 14, IronTheme.INK_PRIMARY, true, true))
	if not view.winter.is_empty():
		var path: Array[String] = []
		var warning := ""
		for step in view.winter:
			path.append("%d月 %d" % [step.month, step.balance])
			if step.balance < 0 and warning.is_empty(): warning = " · %d月首次缺粮" % step.month
		_content.add_child(IronTheme.make_label("越冬粮食余缺    " + "   →   ".join(path) + warning, 13, IronTheme.RUST_BRIGHT if warning else IronTheme.MOSS_BRIGHT, true, true))
	var section := IronTheme.make_section("全国收支 · 选择物资查看去向")
	var body: VBoxContainer = section.body
	var sheet: PanelContainer = section.panel
	sheet.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.PAPER, IronTheme.PAPER_EDGE, 2, 1, 18, 14))
	_content.add_child(section.panel)
	body.add_child(IronTheme.make_label("本月起推演 12 个月，含换季、人口增减和在建工程。按现有部队与政策估算，不含贸易订单、事件和战损。满需按未暂停的生产计划计算。", 11, IronTheme.INK_SECONDARY, false, true))
	_resource_details(body, view)
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 12 if _grid_cols == 2 else 24)
	grid.add_theme_constant_override("v_separation", 2)
	body.add_child(grid)
	for caption in ["物资","库存","产出","消耗","满需","月净","首次缺料停工"]:
		var label := IronTheme.make_label(caption, 12, IronTheme.INK_SECONDARY, true)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if caption not in ["物资", "首次缺料停工"]: label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(label)
	var book: Dictionary = view.ledger
	for key in GameConstants.RESOURCE_KEYS:
		var focus := Button.new()
		focus.text = IronTheme.res_name(key)
		IronTheme.style_button(focus, "selected" if key == _resource_focus else "ghost", true)
		focus.alignment = HORIZONTAL_ALIGNMENT_LEFT
		focus.pressed.connect(func() -> void:
			_resource_focus = key
			_rebuild()
		)
		grid.add_child(focus)
		for n in [_state.resources[key], book.income[key], book.consumption[key], view.fullDemand[key]]:
			grid.add_child(IronTheme.make_number(str(n), 13, IronTheme.INK_MUTED if n == 0 else IronTheme.INK_BODY))
		grid.add_child(IronTheme.make_number(IronTheme.fmt_signed(book.net[key]), 13, IronTheme.delta_color(book.net[key]), book.net[key] != 0))
		var stop: Dictionary = view.firstStop.get(key, {})
		var when := "—" if stop.is_empty() else ("本月" if stop.offset == 0 else "%d月" % stop.month)
		var notice: Control = IronTheme.make_label(when, 12, IronTheme.INK_MUTED) if stop.is_empty() else IronTheme.make_alert(when, "danger", 12, false)
		notice.mouse_filter = Control.MOUSE_FILTER_PASS
		notice.tooltip_text = stop.get("factory", "")
		grid.add_child(notice)
	IronTheme.to_paper(section.panel)
	var planning := IronTheme.make_section("调度生产 · 按分料次序排列")
	_content.add_child(planning.panel)
	var plans: VBoxContainer = planning.body
	if view.lines.is_empty():
		plans.add_child(IronTheme.make_label("建成加工厂后可在此分配原料。"))
		return
	plans.add_child(IronTheme.make_label("同优先级按地图及建筑顺序分料。限产时月初库存达到上限就停，降至下限复工。主动停产的工厂仅付四分之一维护费，向上取整。", 11, IronTheme.INK_SECONDARY, false, true))
	for line in view.lines:
		_plan_row(plans, line)


func _resource_details(body: VBoxContainer, view: Dictionary) -> void:
	var k := _resource_focus
	var parts := MonthBrief.resource_usage(_state, k, view.lines)
	if view.firstStop.has(k):
		parts.append("首先受影响 · " + view.firstStop[k].factory)
	body.add_child(IronTheme.make_label(IronTheme.res_name(k) + "   " + ("暂无建筑、部队或贸易订单" if parts.is_empty() else "   /   ".join(parts)), 12, IronTheme.STEEL_BRIGHT, true, true))


func _plan_row(body: VBoxContainer, line: Dictionary) -> void:
	var p: Dictionary = line.plan
	var reason := str(line.reason)
	for k in line.missing: reason += " " + IronTheme.res_short(k)
	var title := "%s  ·  %d/%d级  %s    每级投入 %s" % [line.name, line.running, line.level, reason, IronTheme.format_cost(line.needs)]
	body.add_child(IronTheme.make_label(title, 13, IronTheme.INK_PRIMARY, true, true) if reason.is_empty() else IronTheme.make_alert(title, "danger", 13))
	var row := HFlowContainer.new()
	body.add_child(row)
	var modes := ["normal", "limited", "paused"]
	var mode := OptionButton.new()
	for caption in ["正常","限产","暂停"]: mode.add_item(caption)
	mode.set_item_disabled(1, GameConstants.BUILDING_DEFS[line.type].produces.is_empty())
	mode.select(modes.find(p.get("mode", "normal")))
	row.add_child(mode)
	var priority := OptionButton.new()
	for caption in ["低优先","常规","高优先"]: priority.add_item(caption)
	priority.select(p.get("priority", 1))
	row.add_child(priority)
	var limits := HBoxContainer.new()
	limits.visible = mode.selected == 1
	row.add_child(limits)
	mode.item_selected.connect(func(i: int) -> void: limits.visible = i == 1)
	var fields: Array[SpinBox] = []
	if not line.output.is_empty():
		limits.add_child(IronTheme.make_label(IronTheme.res_short(line.output.keys()[0]) + "库存"))
	for k in ["low", "high"]:
		limits.add_child(IronTheme.make_label("下限" if k == "low" else "上限"))
		var value := SpinBox.new()
		value.max_value = 999999
		value.value = p.get(k, 60 if k == "low" else 100)
		limits.add_child(value)
		fields.append(value)
	var confirm := Button.new()
	confirm.text = "应用计划"
	IronTheme.style_button(confirm, "moss", true)
	confirm.pressed.connect(func() -> void:
		action_requested.emit({"type":"SET_PRODUCTION", "districtId":line.districtId, "buildingId":line.buildingId,
			"mode":modes[mode.selected], "priority":priority.selected, "low":int(fields[0].value), "high":int(fields[1].value)})
	)
	row.add_child(confirm)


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


func _trains_regulars(kind: String) -> bool:
	for unit in GameConstants.UNIT_TYPES:
		if unit != "light_infantry" and GameConstants.UNIT_DEFS[unit].requiredBuilding == kind and not GameConstants.race_lacks_unit(_state.race, unit):
			return true
	return false


func _building_portrait(kind: String, locked := false) -> TextureRect:
	var image := TextureRect.new()
	image.name = "BuildingPortrait"
	image.texture = DistrictArt.portrait(kind)
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2.ONE * 48.0
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if locked:
		image.modulate = Color(0.76, 0.78, 0.82, 0.78)
	return image


func _make_building_slot_card(district_id: String, slot: Dictionary, total_manor_halls: int) -> PanelContainer:
	var btype := str(slot.get("type", ""))
	var slot_id := str(slot.get("id", ""))
	var level := int(slot.get("level", 1))
	var active_level := int(slot.get("activeLevel", 1))
	var months_left := int(slot.get("monthsLeft", 0))
	var bdef: Dictionary = EconomyEngine.tech_recipe(_state, GameConstants.BUILDING_DEFS.get(btype, {}))
	if btype == "steam_plant":
		var dist := GameConstants.lookup(_state.districts, district_id)
		bdef = EconomyEngine.district_recipe(bdef, dist, GameConstants.lookup(_state.hexes, dist.hexId))
	var is_working := months_left > 0

	var card := PanelContainer.new()
	card.name = "Facility_" + str(slot.id)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if WorldLore.BUILDING_LORE.has(btype):
		card.tooltip_text = str(WorldLore.BUILDING_LORE[btype])
	card.add_theme_stylebox_override("panel", IronTheme.make_box(
		IronTheme.BG_PARCHMENT if is_working else IronTheme.BG_INSET,
		IronTheme.AMBER_BORDER if is_working else Color.TRANSPARENT,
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
	head.add_child(_building_portrait(btype))
	var nlbl := IronTheme.make_label(str(bdef.get("name", btype)), 13, IronTheme.INK_PRIMARY, true)
	nlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nlbl.clip_text = true
	nlbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(nlbl)
	head.add_child(IronTheme.make_label(str(WorldLore.BUILDING_CATEGORY_LABELS.get(str(bdef.get("category", "")), "")), 11, IronTheme.INK_MUTED))
	head.add_child(IronTheme.make_label("%d 级" % level, 12, IronTheme.BRONZE_BRIGHT, true))
	vb.add_child(head)
	var trains := _trains_regulars(btype)
	if trains:
		var text := "每兵种名额 +%d" % MilitaryEngine.UNIT_CAPACITY[active_level]
		if active_level < level: text += "（完工后 +%d）" % MilitaryEngine.UNIT_CAPACITY[level]
		if GameConstants.lookup(_state.hexes, GameConstants.lookup(_state.districts, district_id).hexId).get("occupierId") != null:
			text = "占领期间暂停提供名额"
		vb.add_child(IronTheme.make_label(text, 11, IronTheme.MOSS_BRIGHT))

	if is_working:
		var status_txt := ("建造中 · 余 %d 月" % months_left) if active_level == 0 else ("扩建中（现按 %d 级运作）· 余 %d 月" % [active_level, months_left])
		vb.add_child(IronTheme.make_badge(status_txt, "amber"))

	var eff_lv := maxi(1, active_level if active_level > 0 else level)
	var produces: Dictionary = bdef.get("produces", {})
	if btype == "steam_plant" and produces.is_empty():
		vb.add_child(IronTheme.make_label("本区无采集设施，动力站待机", 11, IronTheme.AMBER))
	if not produces.is_empty():
		vb.add_child(IronTheme.make_label("基础产出：%s/月" % IronTheme.format_cost(produces, float(eff_lv)), 11, IronTheme.MOSS_BRIGHT))
	var consumes: Dictionary = bdef.get("consumes", {}) if bdef.has("consumes") and typeof(bdef["consumes"]) == TYPE_DICTIONARY else {}
	if not consumes.is_empty():
		vb.add_child(IronTheme.make_label("消耗：%s/月" % IronTheme.format_cost(consumes, float(eff_lv)), 11, IronTheme.AMBER))
	var pop_g := int(bdef.get("popGrowthPerMonth", 0))
	var pop_c := int(bdef.get("popCapBonus", 0)) * eff_lv
	if btype == "housing":
		pop_g = GameConstants.HOUSING_LEVELS[eff_lv].growth
		pop_c = GameConstants.HOUSING_LEVELS[eff_lv].cap + TechEngine.bonus(_state, "housingCap") * eff_lv
	if pop_g > 0 or pop_c > 0:
		var p_txt := ("+%d人口/月 · " % pop_g if pop_g > 0 else "") + ("容量+%d" % pop_c)
		vb.add_child(IronTheme.make_label(p_txt, 11, IronTheme.MOSS_BRIGHT))
	var def_b := int(bdef.get("defenseBonus", 0)) * eff_lv
	if def_b > 0:
		vb.add_child(IronTheme.make_label("防御 +%d" % def_b, 11, IronTheme.STEEL_BRIGHT))
	vb.add_child(IronTheme.make_label("维护：%d金/月" % (int(bdef.get("upkeepGold", 0)) * eff_lv), 11, IronTheme.INK_MUTED))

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
		if not is_working and level < 3:
			var next_lv := level + 1
			var mult := float(bdef.get("upgradeMult2", 1.5)) if next_lv == 2 else float(bdef.get("upgradeMult3", 2.0))
			var cost: Dictionary = bdef.get("cost", {})
			var power_cost := TurnEngine.construction_cost(btype, next_lv)
			var job := TurnEngine.construction_lock(_state, GameConstants.lookup(_state.districts, district_id), power_cost)
			var can_up := job.is_empty() and IronTheme.can_afford(_state, cost, mult)
			var up_prev := ActionPreview.preview_building(_state, district_id, btype, "upgrade", slot_id)
			var up_eff := _format_preview_effects(up_prev)
			var up_risks: Array = up_prev.get("risks", [])
			if not up_risks.is_empty():
				vb.add_child(IronTheme.make_alert("升级风险：%s" % str(up_risks[0]), "warning", 11))
			var btn_up := Button.new()
			btn_up.name = "Upgrade_" + slot_id
			btn_up.text = "升至 %d 级 · 建造力 %d" % [next_lv, power_cost]
			btn_up.disabled = not can_up
			var tip_parts: Array[String] = ["升至 %d 级造价：%s（工期 %d 月）" % [next_lv, IronTheme.format_cost(cost, mult), int(up_prev.get("months", 1))]]
			tip_parts.append("消耗建造力 %d" % power_cost)
			if trains: tip_parts.append("每兵种名额从 %d 提升至 %d" % [MilitaryEngine.UNIT_CAPACITY[level], MilitaryEngine.UNIT_CAPACITY[next_lv]])
			if not job.is_empty(): tip_parts.append(job)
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
		if trains: btn_del.tooltip_text += "\n拆除后减少训练名额，超额部队保留，暂停新增。"
		IronTheme.style_button(btn_del, "danger_quiet", true)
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
	if GameConstants.race_lacks_building(str(_state.get("race", "")), btype):
		return "本族没有骑兵，用不上"
	var need := TechEngine.missing_tech(_state, bdef)
	if not need.is_empty():
		return "需要科技：" + TechEngine.tech_name(need)
	if btype == "institute":
		if str(active_dist.get("id", "")) != str(TechEngine.capital_district(_state).get("id", "")):
			return "须建在首都区块"
	var national := TurnEngine.national_building_lock(_state, bdef)
	if not national.is_empty(): return national
	var req_bldg := str(bdef.get("requiredBuilding", "")) if bdef.get("requiredBuilding", null) != null else ""
	if not req_bldg.is_empty() and not built_types.has(req_bldg):
		return "需前置：%s" % str((GameConstants.BUILDING_DEFS.get(req_bldg, {}) as Dictionary).get("name", req_bldg))
	if bdef.has("deposit"):
		var site := GameConstants.lookup(_state.hexes, active_dist.hexId)
		if HexMapEngine.strategic_resource(site) != bdef.deposit:
			return "需本区出产%s" % IronTheme.res_name(bdef.deposit)
	if bool(bdef.get("requiresCoastal", false)):
		var dh: Variant = HexMapEngine.find_hex(_state.get("hexes", []), str(active_dist.get("hexId", "")))
		if not (dh is Dictionary) or not HexMapEngine.is_coastal_hex(dh as Dictionary, _state.get("hexes", [])):
			return "需沿海区块"
	if bool(bdef.get("uniquePerDistrict", false)):
		for b_var in active_dist.get("buildings", []):
			if str((b_var as Dictionary).get("type", "")) == btype:
				return "每区块限建 1 座"
	if (active_dist.get("buildings", []) as Array).size() >= int(active_dist.get("maxBuildings", 6)):
		return "当前区块 %d 槽已满" % active_dist.maxBuildings
	return TurnEngine.construction_lock(_state, active_dist)


func _make_catalog_card(active_dist: Dictionary, bdef: Dictionary, built_types: Dictionary, current_stage_order: int) -> PanelContainer:
	var btype := str(bdef.get("type", ""))
	var lock_reason := _catalog_lock_reason(active_dist, bdef, built_types, current_stage_order)
	var is_locked := not lock_reason.is_empty()
	var cost: Dictionary = bdef.get("cost", {})
	var power_cost := TurnEngine.construction_cost(btype)
	var power_ok: bool = TurnEngine.construction_power(_state).current >= power_cost
	var affordable := IronTheme.can_afford(_state, cost)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if WorldLore.BUILDING_LORE.has(btype):
		card.tooltip_text = str(WorldLore.BUILDING_LORE[btype])
	card.add_theme_stylebox_override("panel", IronTheme.make_box(
		IronTheme.BG_VOID if is_locked else IronTheme.BG_INSET,
		Color.TRANSPARENT,
		5,
		0,
		9,
		7
	))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	card.add_child(vb)

	var head := HBoxContainer.new()
	head.add_child(_building_portrait(btype, is_locked))
	var tlbl := IronTheme.make_label(str(bdef.get("name", btype)), 13, IronTheme.INK_MUTED if is_locked else IronTheme.INK_PRIMARY, true)
	tlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tlbl.clip_text = true
	tlbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(tlbl)
	head.add_child(IronTheme.make_label(str(WorldLore.BUILDING_CATEGORY_LABELS.get(str(bdef.get("category", "")), "")), 11, IronTheme.INK_MUTED))
	vb.add_child(head)

	var effect := str(bdef.get("shortEffect", ""))
	if _trains_regulars(btype): effect += " · 每兵种独立上限 +" + "/".join(MilitaryEngine.UNIT_CAPACITY.slice(1))
	if bdef.category == "politics" or btype == "tavern": effect += " · 全国限建 1 座"
	vb.add_child(IronTheme.make_label(effect, 11, IronTheme.INK_SECONDARY, false, true))
	vb.add_child(IronTheme.make_label("造价：%s · 建造力 %d" % [IronTheme.format_cost(cost), power_cost], 11, IronTheme.INK_BODY, false, true))
	var b_prev := ActionPreview.preview_building(_state, str(active_dist.get("id", "")), btype, "build")
	var remaining: Array[String] = []
	for key in cost:
		if cost[key] > 0: remaining.append("%s%d" % [IronTheme.res_short(key), b_prev.afterCost[key]])
	if affordable and power_ok and not remaining.is_empty():
		remaining.append("建造力%d" % b_prev.powerAfter)
		vb.add_child(IronTheme.make_label("开工余量 · " + " ".join(remaining), 10, IronTheme.INK_SECONDARY, false, true))
	if bdef.category == "industry" and bdef.has("consumes"):
		var tools := 0 if btype == "workshop" else GameConstants.INDUSTRY_TOOL_UPKEEP
		vb.add_child(IronTheme.make_label("每级 %d 名工人 · 每月维护 %d 工具" % [TechEngine.workers_per_level(_state), tools], 11, IronTheme.STEEL_BRIGHT, false, true))
	var eff_months := int(b_prev.get("months", int(bdef.get("months", 1))))
	vb.add_child(IronTheme.make_label("工期：%d 月 · 维护：%d金/月" % [eff_months, int(bdef.get("upkeepGold", 0))], 11, IronTheme.INK_MUTED))
	var eff_txt := _format_preview_effects(b_prev)
	if not eff_txt.is_empty():
		vb.add_child(IronTheme.make_label("投产预计：%s" % eff_txt, 10, IronTheme.MOSS_BRIGHT, false, true))
	var b_risks: Array = b_prev.get("risks", [])
	if not b_risks.is_empty():
		vb.add_child(IronTheme.make_alert("；".join(b_risks), "warning", 11))

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	var need_tech := TechEngine.missing_tech(_state, bdef)
	if not need_tech.is_empty() and lock_reason.ends_with(TechEngine.tech_name(need_tech)):
		var btn_tech := Button.new()
		btn_tech.name = "Tech_" + need_tech
		btn_tech.text = lock_reason + " ›"
		btn_tech.tooltip_text = "在科技树中查看"
		IronTheme.style_button(btn_tech, "ghost", true)
		btn_tech.add_theme_color_override("font_color", IronTheme.STEEL_BRIGHT)
		btn_tech.pressed.connect(func() -> void: tech_requested.emit(need_tech))
		foot.add_child(btn_tech)
	elif is_locked and lock_reason.begins_with("需前置"):
		var prerequisite := Button.new()
		prerequisite.text = lock_reason + " ›"
		IronTheme.style_button(prerequisite, "ghost", true)
		prerequisite.pressed.connect(func() -> void:
			prepare_construction_focus(bdef.requiredBuilding)
			_rebuild()
		)
		foot.add_child(prerequisite)
	elif is_locked:
		var block := IronTheme.make_label(lock_reason, 11, IronTheme.AMBER_BRIGHT, false, true)
		block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(block)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)

	var btn_build := Button.new()
	btn_build.name = "Build_" + btype
	btn_build.text = ("兴建" if affordable else "资源不足") if power_ok else "建造力不足"
	var reason := TurnEngine.building_lock(_state, active_dist, btype)
	btn_build.disabled = is_locked or not reason.is_empty()
	btn_build.tooltip_text = reason if not reason.is_empty() else "兴建" + str(bdef.name)
	if not affordable:
		var missing: Array[String] = []
		for key: String in cost:
			var gap := int(cost[key]) - int(_state.resources.get(key, 0))
			if gap > 0: missing.append("%s %d" % [IronTheme.res_name(key), gap])
		btn_build.tooltip_text += "，还缺" + "、".join(missing)
	IronTheme.style_button(btn_build, "moss", true)
	var did := str(active_dist.get("id", ""))
	btn_build.pressed.connect(func() -> void:
		action_requested.emit({ "type": "BUILD_BUILDING", "districtId": did, "buildingType": btype })
	)
	foot.add_child(btn_build)
	vb.add_child(foot)

	return card
