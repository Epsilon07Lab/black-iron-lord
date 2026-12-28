class_name EmpirePanel
extends VBoxContainer

const Art = preload("res://scripts/ui/court_art.gd")

# ============================================================================
# 《黑铁领主》V0.3.0 五阶段爵位进阶、帝国枢密院与列强外交面板
# - 5 阶段晋升进度条与达标项 checklist + 晋升按钮（称帝可自定义帝国名）
# - 称帝后展示帝国枢密院、5 项帝国法令切换、总督委任与臣属国管理
# - 8 大 NPC 势力外交操作（改善/贸易/结盟/劝降纳贡/宣战/媾和）
# ============================================================================

signal action_requested(action: Dictionary)
signal claim_location_requested(hex_id: String)

const DECREE_ORDER: Array[String] = [
	"pax_cultivation",
	"iron_mobilization",
	"mercantile_charter",
	"arcane_inquisition",
	"vassal_levy",
]

const GOVERNOR_POLICIES: Array[String] = ["balanced", "tax_focus", "growth_focus", "frontier_defense"]
const GOVERNOR_POLICY_LABELS: Dictionary = {
	"balanced": "均衡治理",
	"tax_focus": "重税聚财",
	"growth_focus": "休养生息",
	"frontier_defense": "边防戒备",
}

const PERSONALITY_LABELS: Dictionary = {
	"expansionist": "扩张主义",
	"mercantile": "重商主义",
	"defensive": "守成固土",
	"zealot": "铁血狂热",
	"diplomatic": "纵横外交",
}

const TIER_LABELS: Dictionary = {
	"tribe": "部族",
	"lord": "领主",
	"duchy": "公国",
	"kingdom": "王国",
	"empire": "帝国",
}

const IMPERIAL_PRIVILEGES_PREVIEW: Array = [
	{ "title": "帝国枢密院", "desc": "统合辽阔疆域行政中枢，大幅缓解跨大陆大规模领土治理惩罚。" },
	{ "title": "五项帝国法令", "desc": "实时颁布或切换垦殖、黑铁总动员、通商敕令、抑魔肃清或诸侯纳贡令。" },
	{ "title": "行省总督与地方自治", "desc": "为各领地区块委任封臣总督，灵活设定重税、民生或边防治理方针。" },
	{ "title": "帝国级近卫军团", "desc": "提升军团编制上限并可组建高编制、高属性加成的帝国级王牌军团。" },
	{ "title": "世界霸权征途", "desc": "称帝并非终局！开启帝国纪元专属事件链与双大陆霸权统一进程。" },
]

var _state: Dictionary = {}
var _empire_name_draft: String = ""
var _empire_name_inited: bool = false
var _selected_envoy_id: String = ""
var _selected_faction_id: String = ""
var _country_list_scroll: int = 0
var _pending_scroll := -1
var _scroll_revision := 0
var _is_narrow: bool = false
var _border_threats: Dictionary = {}
var _scroll: ScrollContainer
var _content: VBoxContainer


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(_scroll)

	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	_scroll.add_child(_content)
	_rebuild()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_node_ready():
		var next_narrow := size.x > 0.0 and size.x < IronTheme.px(720.0)
		if next_narrow != _is_narrow:
			_is_narrow = next_narrow
			if not _state.is_empty():
				_rebuild()


func update_view(state: Dictionary) -> void:
	_state = state
	if not _empire_name_inited:
		var emp_name := str((state.get("empire", {}) as Dictionary).get("empireName", ""))
		_empire_name_draft = emp_name if not emp_name.is_empty() else ("%s帝国" % str(state.get("manorName", "黑铁")))
		_empire_name_inited = true
	_rebuild()


# 只打开玩家已经探明且仍然存续的国家。
func open_country(faction_id: String) -> void:
	if faction_id.is_empty() or faction_id == _selected_faction_id:
		return
	if not _state.is_empty() and _known_country(faction_id).is_empty():
		return
	if _scroll != null:
		if _selected_faction_id.is_empty():
			_country_list_scroll = _requested_scroll()
		_scroll.set_deferred("scroll_horizontal", 0)
	_pending_scroll = 0
	_selected_faction_id = faction_id
	_rebuild()


func _show_country_list() -> void:
	_selected_faction_id = ""
	_pending_scroll = _country_list_scroll
	_rebuild()


# Only a successful new game/load replaces the campaign; ordinary refreshes keep this view.
func reset_country_navigation() -> void:
	_selected_faction_id = ""
	_country_list_scroll = 0
	_pending_scroll = 0
	_scroll_revision += 1


func _requested_scroll() -> int:
	return _pending_scroll if _pending_scroll >= 0 else _scroll.scroll_vertical


func _restore_scroll_after_layout(position: int) -> void:
	_pending_scroll = position
	_scroll_revision += 1
	var revision := _scroll_revision
	# Child replacement can shrink the scrollbar before the new content finishes layout.
	await get_tree().process_frame
	if revision != _scroll_revision:
		return
	await get_tree().process_frame
	if revision == _scroll_revision:
		_scroll.scroll_vertical = _pending_scroll
		_pending_scroll = -1


func _known_country(faction_id: String) -> Dictionary:
	var fac := GameConstants.lookup(_state.get("factions", []), faction_id)
	if bool(fac.get("alive", false)) and bool(fac.get("discovered", true)):
		return fac
	return {}


func _rebuild() -> void:
	if _content == null or _state.is_empty():
		return
	var next_scroll := _requested_scroll()
	IronTheme.clear_children(_content)
	_border_threats.clear()
	for threat: Dictionary in WarEngine.border_threats(_state):
		_border_threats[str(threat.factionId)] = threat
	if not _selected_faction_id.is_empty():
		var fac := _known_country(_selected_faction_id)
		if not fac.is_empty():
			_build_country_detail(fac)
			_restore_scroll_after_layout(next_scroll)
			return
		_selected_faction_id = ""
		next_scroll = _country_list_scroll

	var stage_key := str(_state.get("stage", "manor_lord"))
	var stage_order: Array = GameConstants.STAGE_ORDER
	var cur_idx := stage_order.find(stage_key)
	var next_stage := str(stage_order[cur_idx + 1]) if (cur_idx >= 0 and cur_idx < stage_order.size() - 1) else ""
	var stage_def: Dictionary = GameConstants.STAGE_DEFS.get(stage_key, {})
	var empire: Dictionary = _state.get("empire", {})
	var empire_est := bool(empire.get("established", false))
	var rep := int(_state.get("reputation", 0))

	var adv_info: Dictionary = TurnEngine.can_advance_stage(_state)
	var ready_to_adv := (not next_stage.is_empty()) and bool(adv_info.get("ready", adv_info.get("ok", false)))
	var checks: Array = adv_info.get("checks", adv_info.get("requirements", []))

	# 1. 页头
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	header.add_child(Art.court(str(_state.race), false, 54))
	var hl := VBoxContainer.new()
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hl.add_child(IronTheme.make_label("外交与帝国", 16, IronTheme.INK_PRIMARY, true))
	hl.add_child(IronTheme.make_label("满足条件即可晋升爵位，称帝后解锁帝国统治；下方可与各国外交。", 11, IronTheme.INK_SECONDARY, false, true))
	header.add_child(hl)
	header.add_child(IronTheme.make_badge("外交信誉 %s" % IronTheme.fmt_signed(float(rep)), "bronze"))
	_content.add_child(header)

	# 2. 五阶段爵位进阶体系
	var stage_badge := IronTheme.make_badge("当前：%s（区块上限 %d · 军团上限 %d）" % [
		str((WorldLore.STAGE_LORE.get(stage_key, {}) as Dictionary).get("title", stage_key)),
		int(stage_def.get("maxDistricts", 3)),
		int(stage_def.get("maxLegions", 2)) + int(empire.get("imperialLegionCapBonus", 0)),
	], "bronze")
	var stage_sec := IronTheme.make_section("五阶段爵位进阶体系", stage_badge)
	var stage_body: VBoxContainer = stage_sec["body"]

	# 5 阶段步进卡片
	var stepper := GridContainer.new()
	stepper.columns = 3 if _is_narrow else 5
	stepper.add_theme_constant_override("h_separation", 6)
	stepper.add_theme_constant_override("v_separation", 6)
	for i in range(stage_order.size()):
		var sid := str(stage_order[i])
		var slore: Dictionary = WorldLore.STAGE_LORE.get(sid, {})
		var is_done := i < cur_idx
		var is_cur := i == cur_idx
		var bg := IronTheme.BRONZE_SUBTLE if is_cur else (IronTheme.MOSS_SUBTLE if is_done else IronTheme.BG_INSET)
		var bd := IronTheme.BRONZE_BRIGHT if is_cur else (IronTheme.MOSS_BORDER if is_done else IronTheme.BORDER)
		var scard := PanelContainer.new()
		scard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scard.add_theme_stylebox_override("panel", IronTheme.make_box(bg, bd, 4, 2 if is_cur else 1, 7, 6))
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 2)
		var step_suffix := " · 已达" if is_done else (" · 当前" if is_cur else "")
		sv.add_child(IronTheme.make_label("第 %d 阶段%s" % [i + 1, step_suffix], 10, IronTheme.BRONZE_BRIGHT if is_cur else (IronTheme.MOSS_BRIGHT if is_done else IronTheme.INK_MUTED)))
		sv.add_child(IronTheme.make_label(str(slore.get("title", sid)), 13, IronTheme.INK_PRIMARY, true))
		sv.add_child(IronTheme.make_label(str(slore.get("badge", "")), 10, IronTheme.INK_SECONDARY))
		scard.add_child(sv)
		stepper.add_child(scard)
	stage_body.add_child(stepper)

	# 进度条
	var prog := ProgressBar.new()
	prog.custom_minimum_size = Vector2(0, 14)
	prog.min_value = 0.0
	prog.max_value = 100.0
	var pct := float(maxi(0, cur_idx)) * 25.0
	if checks.size() > 0 and not next_stage.is_empty():
		var met_cnt := 0
		for chk in checks:
			var cd: Dictionary = chk
			if bool(cd.get("met", cd.get("ok", false))):
				met_cnt += 1
		pct += 25.0 * (float(met_cnt) / float(checks.size()))
	elif next_stage.is_empty():
		pct = 100.0
	prog.value = clampf(pct, 0.0, 100.0)
	prog.show_percentage = false
	stage_body.add_child(prog)

	if not next_stage.is_empty():
		var next_lore: Dictionary = WorldLore.STAGE_LORE.get(next_stage, {})
		var req_head := HFlowContainer.new()
		req_head.add_theme_constant_override("h_separation", 6)
		req_head.add_theme_constant_override("v_separation", 4)
		var rlbl := IronTheme.make_label("晋升下一阶段「%s」达标条件：" % str(next_lore.get("title", next_stage)), 12, IronTheme.INK_PRIMARY, true)
		rlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		req_head.add_child(rlbl)
		if next_stage == "emperor":
			req_head.add_child(IronTheme.make_badge("建立帝国是重大新纪元里程碑，不会结束游戏！", "arcane"))
		stage_body.add_child(req_head)

		var chk_grid := GridContainer.new()
		chk_grid.columns = 1 if _is_narrow else 2
		chk_grid.add_theme_constant_override("h_separation", 8)
		chk_grid.add_theme_constant_override("v_separation", 6)
		for chk in checks:
			var cd: Dictionary = chk
			var met := bool(cd.get("met", cd.get("ok", false)))
			var item_panel := PanelContainer.new()
			item_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			item_panel.add_theme_stylebox_override("panel", IronTheme.make_box(
				IronTheme.MOSS_SUBTLE if met else IronTheme.BG_INSET,
				IronTheme.MOSS_BORDER if met else IronTheme.BORDER,
				4,
				1,
				8,
				5
			))
			var ih := HBoxContainer.new()
			var mark := "✓ " if met else "○ "
			var ll := IronTheme.make_label(mark + str(cd.get("label", "")), 12, IronTheme.MOSS_BRIGHT if met else IronTheme.INK_SECONDARY)
			ll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ih.add_child(ll)
			var right_val := ""
			if cd.has("detail"):
				right_val = str(cd["detail"])
			elif cd.has("current") and cd.has("required"):
				right_val = "%s / %s" % [str(cd["current"]), str(cd["required"])]
			ih.add_child(IronTheme.make_label(right_val, 12, IronTheme.INK_PRIMARY, true))
			item_panel.add_child(ih)
			chk_grid.add_child(item_panel)
		stage_body.add_child(chk_grid)

		var adv_row := HBoxContainer.new()
		adv_row.add_theme_constant_override("separation", 10)
		if next_stage == "emperor":
			adv_row.add_child(IronTheme.make_label("帝国国号：", 12, IronTheme.BRONZE_BRIGHT, true))
			var emp_in := LineEdit.new()
			emp_in.custom_minimum_size = Vector2(220, 0)
			emp_in.max_length = 24
			emp_in.text = _empire_name_draft
			emp_in.placeholder_text = "%s帝国" % str(_state.get("manorName", ""))
			emp_in.text_changed.connect(func(t: String) -> void: _empire_name_draft = t)
			adv_row.add_child(emp_in)
			var sp := Control.new()
			sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			adv_row.add_child(sp)
		else:
			var unlocks: Array = next_lore.get("unlocks", [])
			var ulbl := IronTheme.make_label("晋升解锁：%s" % " · ".join(unlocks), 11, IronTheme.INK_SECONDARY, false, true)
			ulbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			adv_row.add_child(ulbl)

		var btn_adv := Button.new()
		btn_adv.name = "AdvanceStage"
		var unmet := 0
		for cd_var in checks:
			if cd_var is Dictionary and not bool((cd_var as Dictionary).get("met", (cd_var as Dictionary).get("ok", false))):
				unmet += 1
		if not ready_to_adv and unmet > 0:
			btn_adv.text = "还差 %d 项条件" % unmet
		else:
			btn_adv.text = "加冕称帝 · 建立帝国" if next_stage == "emperor" else ("晋升为 %s" % str(next_lore.get("title", next_stage)))
		btn_adv.disabled = not ready_to_adv
		IronTheme.style_button(btn_adv, "primary", false)
		btn_adv.pressed.connect(func() -> void:
			var act := { "type": "ADVANCE_STAGE" }
			if next_stage == "emperor":
				var en := _empire_name_draft.strip_edges()
				act["empireName"] = en if not en.is_empty() else ("%s帝国" % str(_state.get("manorName", "黑铁")))
			action_requested.emit(act)
		)
		adv_row.add_child(btn_adv)
		stage_body.add_child(adv_row)
	else:
		var banner := PanelContainer.new()
		banner.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BRONZE_SUBTLE, IronTheme.BRONZE_BORDER, 5, 1, 10, 8))
		var bv := VBoxContainer.new()
		bv.add_child(IronTheme.make_label("帝国纪元已启 · %s" % str(empire.get("empireName", "")), 14, IronTheme.BRONZE_BRIGHT, true))
		bv.add_child(IronTheme.make_label("建国于第四纪元 %s年%s月。继续统御臣属、颁布帝国法令、征伐或结盟列强，迈向世界霸权或列强共治！" % [str(empire.get("establishedYear", "")), str(empire.get("establishedMonth", ""))], 11, IronTheme.INK_SECONDARY, false, true))
		banner.add_child(bv)
		stage_body.add_child(banner)

	_content.add_child(stage_sec["panel"])

	# 3. 帝国统治中枢
	var factions: Array = _state.get("factions", [])
	var alive_factions: Array = []
	var vassal_factions: Array = []
	for f_var in factions:
		var f: Dictionary = f_var
		if bool(f.get("alive", false)):
			alive_factions.append(f)
			if bool(f.get("isVassalOfPlayer", false)):
				vassal_factions.append(f)

	var emp_title := ("%s · 帝国统治中枢" % str(empire.get("empireName", ""))) if empire_est else "帝国统治体制预览（称帝后全面解锁）"
	var emp_right := IronTheme.make_badge("世界霸权进度 %d%%" % int(empire.get("hegemonyScore", 0)), "bronze") if empire_est else IronTheme.make_badge("尚未称帝")
	var emp_sec := IronTheme.make_section(emp_title, emp_right)
	var emp_body: VBoxContainer = emp_sec["body"]

	var regional_order := int((GameConstants.STAGE_DEFS.get("regional_lord", {}) as Dictionary).get("order", 2))
	var can_assign_gov := empire_est or int(stage_def.get("order", 1)) >= regional_order

	if not empire_est:
		# 称帝前只用一行列出将解锁的内容，详情悬停查看
		var titles: Array[String] = []
		var tips: Array[String] = []
		for priv in IMPERIAL_PRIVILEGES_PREVIEW:
			titles.append(str(priv["title"]))
			tips.append("%s：%s" % [str(priv["title"]), str(priv["desc"])])
		var plbl := IronTheme.make_label("称帝后解锁：%s" % " · ".join(titles), 11, IronTheme.INK_SECONDARY, false, true)
		plbl.mouse_filter = Control.MOUSE_FILTER_PASS
		plbl.tooltip_text = "\n".join(tips)
		emp_body.add_child(plbl)
		if can_assign_gov:
			emp_body.add_child(HSeparator.new())
			emp_body.add_child(IronTheme.make_label("地方长官委任（地方领主起开放，上限 %d 人；辖区两格内控制力提升，每人扩充帝国容量 %d）" % [TerritoryEngine.governor_cap(_state), GameConstants.CAPACITY_PER_GOVERNOR], 12, IronTheme.BRONZE_BRIGHT, true, true))
			emp_body.add_child(_build_governor_table(false))
		if not vassal_factions.is_empty():
			emp_body.add_child(HSeparator.new())
			emp_body.add_child(_build_vassal_section(vassal_factions))
	else:
		# 霸权进度 + 枢密院
		var top_imp := HBoxContainer.new()
		top_imp.add_theme_constant_override("separation", 10)

		var heg_card := PanelContainer.new()
		heg_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heg_card.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 4, 1, 10, 7))
		var hv := VBoxContainer.new()
		hv.add_theme_constant_override("separation", 4)
		var hscore := int(empire.get("hegemonyScore", 0))
		hv.add_child(IronTheme.make_label("世界霸权统一进度：%d%%" % hscore, 12, IronTheme.INK_PRIMARY, true))
		var hbar := ProgressBar.new()
		hbar.custom_minimum_size = Vector2(0, 14)
		hbar.min_value = 0.0
		hbar.max_value = 100.0
		hbar.value = clampf(float(hscore), 0.0, 100.0)
		hbar.show_percentage = false
		hv.add_child(hbar)
		heg_card.add_child(hv)
		top_imp.add_child(heg_card)

		var pc_card := PanelContainer.new()
		pc_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc_card.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 4, 1, 10, 7))
		var pch := HBoxContainer.new()
		var pcv := VBoxContainer.new()
		pcv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pcv.add_child(IronTheme.make_label("帝国枢密院", 11, IronTheme.INK_MUTED))
		var has_pc := bool(empire.get("hasPrivyCouncil", false))
		pcv.add_child(IronTheme.make_label("已落成运转" if has_pc else "尚未兴建", 13, IronTheme.MOSS_BRIGHT if has_pc else IronTheme.AMBER, true))
		pch.add_child(pcv)
		if not has_pc:
			var btn_pc := Button.new()
			var power := TurnEngine.construction_cost("imperial_senate")
			var info: Dictionary = GameConstants.BUILDING_DEFS.imperial_senate
			var reason := TurnEngine.national_building_lock(_state, info)
			if reason.is_empty():
				reason = "没有可用建筑槽"
				for district in _state.districts:
					if district.buildings.size() < district.maxBuildings and TurnEngine.construction_lock(_state, district).is_empty():
						reason = TurnEngine.building_lock(_state, district, info.type)
						break
			btn_pc.text = "兴建枢密院 · 建造力 %d" % power
			btn_pc.disabled = not reason.is_empty()
			btn_pc.tooltip_text = IronTheme.format_cost(info.cost) + ("\n" + reason if btn_pc.disabled else "")
			IronTheme.style_button(btn_pc, "primary", true)
			btn_pc.pressed.connect(func() -> void: action_requested.emit({ "type": "BUILD_PRIVY_COUNCIL" }))
			pch.add_child(btn_pc)
		pc_card.add_child(pch)
		top_imp.add_child(pc_card)
		emp_body.add_child(top_imp)

		# 5 项帝国法令
		var dec_head := HBoxContainer.new()
		var dlbl := IronTheme.make_label("帝国法令（五选一实时颁布/切换）", 12, IronTheme.BRONZE_BRIGHT, true)
		dlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dec_head.add_child(dlbl)
		var cur_decree := str(empire.get("activeDecree", "")) if empire.get("activeDecree", null) != null else ""
		if not cur_decree.is_empty():
			var btn_clr := Button.new()
			btn_clr.text = "撤回当前法令"
			IronTheme.style_button(btn_clr, "ghost", true)
			btn_clr.pressed.connect(func() -> void: action_requested.emit({ "type": "SET_IMPERIAL_DECREE", "decree": null }))
			dec_head.add_child(btn_clr)
		emp_body.add_child(dec_head)

		var dec_grid := GridContainer.new()
		dec_grid.columns = 2 if _is_narrow else 3
		dec_grid.add_theme_constant_override("h_separation", 8)
		dec_grid.add_theme_constant_override("v_separation", 8)
		for did in DECREE_ORDER:
			if not GameConstants.IMPERIAL_DECREES.has(did):
				continue
			var dinfo: Dictionary = GameConstants.IMPERIAL_DECREES[did]
			var is_act := cur_decree == did
			var dbtn := Button.new()
			dbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			dbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			dbtn.text = "%s%s\n%s" % [str(dinfo.get("name", did)), " [生效中]" if is_act else "", str(dinfo.get("summary", ""))]
			if WorldLore.DECREE_LORE.has(did):
				dbtn.tooltip_text = str(WorldLore.DECREE_LORE[did])
			IronTheme.style_button(dbtn, "nav_active" if is_act else "default", false)
			dbtn.pressed.connect(func() -> void: action_requested.emit({ "type": "SET_IMPERIAL_DECREE", "decree": did }))
			dec_grid.add_child(dbtn)
		emp_body.add_child(dec_grid)

		# 行省总督
		emp_body.add_child(HSeparator.new())
		emp_body.add_child(IronTheme.make_label("行省总督与地方治理方针", 12, IronTheme.BRONZE_BRIGHT, true))
		emp_body.add_child(_build_governor_table(true))

		# 臣属国管理
		emp_body.add_child(HSeparator.new())
		emp_body.add_child(_build_vassal_section(vassal_factions))

	# 4. 世界列强与诸侯外交（称帝前排在帝国预览之前，常用内容优先）
	var hex_cnt_by_fac := _hex_counts_by_owner()
	var discovered_factions: Array = []
	for f_var in alive_factions:
		if bool((f_var as Dictionary).get("discovered", true)):
			discovered_factions.append(f_var)

	var dip_sec := IronTheme.make_section("世界列强与诸侯外交", IronTheme.make_badge("已探明 %d / %d 国" % [discovered_factions.size(), alive_factions.size()]))
	var dip_body: VBoxContainer = dip_sec["body"]
	for offer in NpcBrain.offers(_state):
		dip_body.add_child(_make_offer_row(offer))
	dip_body.add_child(_build_envoy_bar())
	if discovered_factions.is_empty():
		dip_body.add_child(IronTheme.make_label("尚未探明任何域外势力。请在酒馆招募斥候出境探图，以发现周边列强并派遣特使建交。", 12, IronTheme.AMBER, false, true))
	else:
		for f: Dictionary in _sorted_countries(discovered_factions, hex_cnt_by_fac):
			dip_body.add_child(_make_country_list_row(f, int(hex_cnt_by_fac.get(str(f.get("id", "")), 0))))
		if discovered_factions.size() < alive_factions.size():
			dip_body.add_child(IronTheme.make_label("另有 %d 个势力尚隐于战争迷雾中，可派斥候探图或与已建交国家「交换舆图」探明。" % (alive_factions.size() - discovered_factions.size()), 11, IronTheme.INK_MUTED, false, true))
	if empire_est:
		_content.add_child(emp_sec["panel"])
		_content.add_child(dip_sec["panel"])
	else:
		_content.add_child(dip_sec["panel"])
		_content.add_child(emp_sec["panel"])
	_restore_scroll_after_layout(next_scroll)


func _hex_counts_by_owner() -> Dictionary:
	var counts: Dictionary = {}
	for h_var in _state.get("hexes", []):
		var owner: Variant = (h_var as Dictionary).get("ownerId", null)
		if owner != null:
			var key := str(owner)
			counts[key] = int(counts.get(key, 0)) + 1
	return counts


# 交战、博弈中的国家置顶，其次是可能索地的国家，同组按疆域从大到小。
func _sorted_countries(countries: Array, hex_counts: Dictionary) -> Array:
	var keyed: Array = []
	for i in countries.size():
		var fac: Dictionary = countries[i]
		var fid := str(fac.get("id", ""))
		var rank := 3
		if _in_war(fac):
			rank = 0
		elif not WarEngine.player_war_with(_state, fid).is_empty():
			rank = 1
		elif str((_border_threats.get(fid, {}) as Dictionary).get("level", "")) == "danger":
			rank = 2
		keyed.append([rank, -int(hex_counts.get(fid, 0)), i])
	keyed.sort()
	return keyed.map(func(entry: Array) -> Dictionary: return countries[entry[2]])


func _in_war(fac: Dictionary) -> bool:
	return bool(fac.get("atWarWithPlayer", false))


# 与我方的战事或宣称进展，只占一枚徽记；战事优先。
func _add_status_badge(row: Container, fac: Dictionary, with_claims: bool) -> void:
	var fid := str(fac.get("id", ""))
	var war := WarEngine.player_war_with(_state, fid)
	if _in_war(fac):
		row.add_child(IronTheme.make_badge("交战中", "rust"))
	elif not war.is_empty():
		row.add_child(IronTheme.make_badge("外交博弈 %d 月" % int(war.get("monthsLeft", 0)), "amber"))
	elif with_claims:
		var claims := _country_claims(fid)
		if claims.is_empty():
			return
		var months := int(claims[0].get("monthsLeft", 0))
		if str(claims[0].get("kind", "")) == "conquest" and (WarEngine.check_press_claim(_state, fid).hexIds as Array).is_empty():
			row.add_child(IronTheme.make_badge("宣称失效"))
		elif months > 0:
			row.add_child(IronTheme.make_badge("宣称筹备 %d 月" % months, "bronze"))
		else:
			row.add_child(IronTheme.make_badge("宣称就绪", "moss"))


func _make_country_list_row(fac: Dictionary, hex_count: int) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 4)
	var fid := str(fac.get("id", ""))
	var open_button := Button.new()
	open_button.text = "%s　查看详情" % str(fac.get("name", fid))
	var standing := "%s · 实力 %d（我方 %d）" % [str(TIER_LABELS.get(str(fac.get("tier", "")), "领主")), WarEngine.power_of(_state, fid), WarEngine.power_of(_state, "player")]
	open_button.tooltip_text = "\n".join([str(fac.get("name", fid)), standing] + _border_notes(fid))
	IronTheme.style_button(open_button, "steel", true)
	open_button.pressed.connect(open_country.bind(fid))
	row.add_child(open_button)
	var relation := str(fac.get("relation", "neutral"))
	row.add_child(IronTheme.make_badge(str(WorldLore.RELATION_LABELS.get(relation, relation))))
	_add_status_badge(row, fac, true)
	_add_danger_badge(row, fac)
	row.add_child(IronTheme.make_label("%d 格" % hex_count, 11, IronTheme.INK_SECONDARY))
	return row


# 他国主动提出的邀约，条款放在悬停提示里
func _make_offer_row(offer: Dictionary) -> HFlowContainer:
	var fid := str(offer.get("factionId", ""))
	var kind := str(offer.get("kind", ""))
	var row := HFlowContainer.new()
	row.name = "NpcOffer"
	row.add_theme_constant_override("h_separation", 8)
	var sender := GameConstants.lookup(_state.factions, fid)
	row.add_child(Art.court(str(sender.get("race", "human")), true, 32))
	row.add_child(IronTheme.make_label("%s遣使，愿与我方%s" % [WarEngine.name_of(_state, fid), str(NpcBrain.OFFER_LABELS.get(kind, ""))], 12, IronTheme.BRONZE_BRIGHT))
	var terms := {
		"trade": "每月增加金币收入，对方不会向我方索地",
		"non_aggression": "%d 个月内对方不会索地或奇袭，毁约将重挫信誉" % GameConstants.ENVOY_NAP_MONTHS,
		"alliance": "对方不会索地，并在我方遭到索地时参战",
	}
	for accept in [true, false]:
		var button := Button.new()
		button.text = "接受" if accept else "婉拒"
		button.tooltip_text = (str(terms.get(kind, "")) + "。无需费用") if accept else "好感 -%d" % GameConstants.NPC_OFFER_DECLINE_OPINION
		IronTheme.style_button(button, "moss" if accept else "ghost", true)
		button.pressed.connect(func() -> void: action_requested.emit({"type": "RESPOND_OFFER", "factionId": fid, "accept": accept}))
		row.add_child(button)
	return row


# 只有随时可能索地的国家才占一枚徽记，缘由与化解办法放在悬停提示里。
func _add_danger_badge(row: Container, fac: Dictionary) -> void:
	var threat: Dictionary = _border_threats.get(str(fac.get("id", "")), {})
	if str(threat.get("level", "")) != "danger":
		return
	var badge := IronTheme.make_badge("可能索地", "amber")
	badge.tooltip_text = "%s\n实力：对方 %d，我方 %d\n化解：%s赠礼改善关系，签订通商、互不侵犯或同盟，或增兵使对方不敢妄动。" % [
		str(threat.get("reason", "")), int(threat.get("power", 0)), int(threat.get("playerPower", 0)),
		"" if bool(fac.get("contacted", true)) else "先派特使建交，再",
	]
	row.add_child(badge)


func _border_notes(faction_id: String) -> Array[String]:
	var notes: Array[String] = []
	var threat: Dictionary = _border_threats.get(faction_id, {})
	var truce := WarEngine.truce_left(_state, faction_id, "player")
	if truce > 0:
		notes.append("停战：对方 %d 个月内不会主动向我方索地" % truce)
	elif str(threat.get("level", "")) == "watch":
		notes.append("边境留意：%s" % str(threat.get("reason", "")))
	var fac := GameConstants.lookup(_state.get("factions", []), faction_id)
	if bool(fac.get("contacted", false)):
		var intent := NpcBrain.intent_text(_state, fac)
		if not intent.is_empty():
			notes.append("近期意图：%s" % intent)
		var friends := WarEngine.pacts_of(_state, fac).filter(func(id): return bool(GameConstants.lookup(_state.get("factions", []), str(id)).get("discovered", false)))
		if not friends.is_empty():
			notes.append("防御同盟：%s" % "、".join(friends.map(func(id): return WarEngine.name_of(_state, str(id)))))
	return notes


func _build_country_detail(fac: Dictionary) -> void:
	var back := Button.new()
	back.text = "返回国家列表"
	IronTheme.style_button(back, "ghost", true)
	back.pressed.connect(_show_country_list)
	var detail := IronTheme.make_section("国家详情", back)
	var body: VBoxContainer = detail["body"]
	body.add_child(_build_envoy_bar())
	var fid := str(fac.get("id", ""))
	body.add_child(_make_faction_card(fac, int(_hex_counts_by_owner().get(fid, 0))))
	_content.add_child(detail["panel"])


func _country_claims(faction_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in WarEngine.claims(_state):
		if entry is Dictionary and str((entry as Dictionary).get("factionId", "")) == faction_id:
			result.append(entry as Dictionary)
	return result


func _claim_target_names(targets: Array, vision: Dictionary) -> Array[String]:
	var names: Array[String] = []
	for entry in targets:
		var hex := GameConstants.lookup(_state.get("hexes", []), str(entry))
		names.append(WarEngine.claim_target_label(hex, vision.get("visible", {})))
	return names


func _build_claim_progress(claims: Array[Dictionary], press_check: Dictionary, vision: Dictionary) -> VBoxContainer:
	var progress := VBoxContainer.new()
	progress.add_theme_constant_override("separation", 4)
	progress.add_child(IronTheme.make_label("宣称进度", 12, IronTheme.BRONZE_BRIGHT, true))
	if claims.is_empty():
		progress.add_child(IronTheme.make_label("尚无对该国的宣称", 11, IronTheme.INK_MUTED))
		return progress

	var hexes: Array = _state.get("hexes", [])
	for claim in claims:
		var is_vassal_claim := str(claim.get("kind", "")) == "vassalize"
		var kind := "附庸战" if is_vassal_claim else "领土"
		var months_left := int(claim.get("monthsLeft", 0))
		var valid: Array = press_check.get("hexIds", [])
		var invalid: Array = press_check.get("invalidHexIds", [])
		var all_invalid := not is_vassal_claim and valid.is_empty()
		var status := "已失效" if all_invalid else ("筹备中（%d 月）" % months_left if months_left > 0 else "已就绪")
		var status_color := IronTheme.RUST_BRIGHT if all_invalid else (IronTheme.AMBER if months_left > 0 else IronTheme.MOSS_BRIGHT)
		var count := "" if is_vassal_claim else " · %d/%d 块" % [(claim.get("hexIds", []) as Array).size(), GameConstants.CLAIM_CONQUEST_MAX_HEXES]
		progress.add_child(IronTheme.make_label("%s宣称 · %s%s" % [kind, status, count], 11, status_color, true))
		if not is_vassal_claim and not invalid.is_empty() and not all_invalid:
			var warning := "%d 块目标已不可用；发难只包含其余 %d 块有效地块。" % [invalid.size(), valid.size()]
			progress.add_child(IronTheme.make_label(warning, 11, IronTheme.AMBER, false, true))
		var reason := str(press_check.get("reason", ""))
		if not bool(press_check.get("ok", false)) and (all_invalid or months_left <= 0) and not reason.is_empty():
			progress.add_child(IronTheme.make_label("无法发难：%s" % reason, 11, IronTheme.RUST_BRIGHT, false, true))

		var targets: Variant = claim.get("hexIds", [])
		if not targets is Array or (targets as Array).is_empty():
			var empty_text := "附庸战无指定地块" if is_vassal_claim else "未记录目标地块"
			progress.add_child(IronTheme.make_label(empty_text, 11, IronTheme.INK_MUTED))
			continue
		for entry in targets:
			var hid := str(entry) if entry is String else ""
			var hex := GameConstants.lookup(hexes, hid) if not hid.is_empty() else {}
			var can_locate := not hex.is_empty() and valid.has(hid) and HexMapEngine.get_hex_visibility(hex, vision) != "unexplored"
			var place := WarEngine.claim_target_label(hex, vision.get("visible", {}))
			if not hex.is_empty() and not valid.has(hid):
				place += " · 不可用"

			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var label := IronTheme.make_label(place, 11, IronTheme.INK_SECONDARY, false, true)
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(label)
			if can_locate:
				var locate := Button.new()
				locate.text = "定位"
				locate.tooltip_text = "在地图定位：%s" % place
				IronTheme.style_button(locate, "steel", true)
				locate.pressed.connect(_request_claim_location.bind(hid, str(claim.get("factionId", ""))))
				row.add_child(locate)
			var withdraw := Button.new()
			withdraw.text = "撤回"
			withdraw.tooltip_text = "撤回这块地，影响力不退" + ("；这是最后一块，宣称将作废" if (targets as Array).size() == 1 else "")
			IronTheme.style_button(withdraw, "ghost", true)
			withdraw.pressed.connect(func() -> void: action_requested.emit({"type": "WITHDRAW_CLAIM", "factionId": str(claim.get("factionId", "")), "hexId": hid}))
			row.add_child(withdraw)
			progress.add_child(row)
	return progress


func _request_claim_location(hex_id: String, faction_id: String) -> void:
	var hex := GameConstants.lookup(_state.get("hexes", []), hex_id)
	if hex.is_empty() or str(hex.get("ownerId", "")) != faction_id:
		return
	if HexMapEngine.get_hex_visibility(hex, HexMapEngine.compute_player_vision(_state)) != "unexplored":
		claim_location_requested.emit(hex_id)


func _allies_warning(press_check: Dictionary) -> String:
	var known: Array = press_check.get("allies", []).map(func(id): return GameConstants.lookup(_state.get("factions", []), str(id))).map(func(f): return str(f.name) if bool(f.get("discovered", false)) else "未探明的国家")
	return "" if known.is_empty() else "。\n%s与其有防御同盟，将一同参战" % "、".join(known)


# 领土宣称由玩家在地图上右键选地，此处只负责把镜头带到最合适的地块。
func _add_claim_pick_button(acts: HFlowContainer, fid: String, vision: Dictionary, extending: bool) -> bool:
	var target := ""
	var check := {"reason": "距我方边境 %d 格内没有已探明的可宣称地块" % GameConstants.CLAIM_REMOTE_RANGE}
	var held: Array = WarEngine.preparing_claim(_state, fid).get("hexIds", [])
	for hid: String in WarEngine.claimable_hexes(_state, fid):
		if held.has(hid) or HexMapEngine.get_hex_visibility(GameConstants.lookup(_state.get("hexes", []), hid), vision) == "unexplored":
			continue
		target = hid
		check = WarEngine.check_extend_claim(_state, fid, [hid]) if extending else WarEngine.check_claim(_state, fid, "conquest", [hid])
		break
	var button := Button.new()
	button.name = "ClaimPickButton"
	button.text = "在地图追加地块" if extending else "在地图选地宣称"
	button.disabled = not bool(check.get("ok", false))
	button.tooltip_text = str(check.reason) if button.disabled else "未选中部队时，右键该国地块即可%s（此处 %d 影响力）。\n距边境 %d 格内均可，非接壤地块费用翻倍；一份最多 %d 块，每次追加顺延 %d 个月。" % [
		"追加" if extending else "宣称", int(check.cost), GameConstants.CLAIM_REMOTE_RANGE, GameConstants.CLAIM_CONQUEST_MAX_HEXES, GameConstants.CLAIM_EXTEND_MONTHS]
	IronTheme.style_button(button, "steel" if extending else "danger", true)
	button.pressed.connect(_request_claim_location.bind(target, fid))
	acts.add_child(button)
	return bool(check.get("replacesStaleClaim", false))


# 制造宣称与发难入口。
func _add_claim_controls(acts: HFlowContainer, fac: Dictionary, claims: Array[Dictionary], press_check: Dictionary, vision: Dictionary) -> void:
	var fid := str(fac.get("id", ""))
	if not claims.is_empty():
		var claim: Dictionary = claims[0]
		var is_conquest := str(claim.get("kind", "")) == "conquest"
		var valid: Array = press_check.get("hexIds", [])
		var invalid: Array = press_check.get("invalidHexIds", [])
		var all_invalid := is_conquest and valid.is_empty()
		if int(claim.get("monthsLeft", 0)) <= 0 or all_invalid:
			var kind_lbl := "领土" if is_conquest else "附庸战"
			if not invalid.is_empty() and not all_invalid:
				kind_lbl = "仅 %d 块有效领土" % valid.size()
			var b_press := Button.new()
			b_press.name = "ClaimPressButton"
			b_press.text = "发难宣战（%s）" % kind_lbl
			b_press.disabled = not bool(press_check.get("ok", false))
			b_press.tooltip_text = str(press_check.get("reason", "")) if b_press.disabled else ("递交宣战书进入 %d 个月外交博弈：双方调兵布防，期满对方不让步即开战；撕毁互不侵犯条约将重挫信誉%s" % [GameConstants.PLAY_MONTHS, _allies_warning(press_check)])
			IronTheme.style_button(b_press, "danger", true)
			b_press.pressed.connect(func() -> void: action_requested.emit({ "type": "PRESS_CLAIM", "factionId": fid }))
			acts.add_child(b_press)
		if not all_invalid:
			if is_conquest and int(claim.get("monthsLeft", 0)) > 0:
				_add_claim_pick_button(acts, fid, vision, true)
			return
	var can_replace := _add_claim_pick_button(acts, fid, vision, false)
	var vchk := WarEngine.check_claim(_state, fid, "vassalize", [])
	can_replace = can_replace or bool(vchk.get("replacesStaleClaim", false))
	if can_replace:
		acts.add_child(IronTheme.make_label("可重新制造宣称；成功后会替换已全部失效的旧宣称。", 11, IronTheme.AMBER, false, true))
	var b_vw := Button.new()
	b_vw.text = "宣称附庸战（%d 影响力）" % WarEngine.claim_cost(fac, "vassalize", 0)
	b_vw.disabled = not bool(vchk.get("ok", false))
	b_vw.tooltip_text = "爵位须高于对方阶位。%d 个月后就绪；战胜后令其称臣纳贡（不占帝国容量）。%s" % [int(GameConstants.CLAIM_MONTHS.vassalize), "" if not b_vw.disabled else str(vchk.get("reason", ""))]
	IronTheme.style_button(b_vw, "danger", true)
	b_vw.pressed.connect(func() -> void: action_requested.emit({ "type": "FABRICATE_CLAIM", "factionId": fid, "kind": "vassalize" }))
	acts.add_child(b_vw)


# 外交博弈与交战中的和谈选项
func _add_war_controls(vb: VBoxContainer, acts: HFlowContainer, war: Dictionary, fid: String, vision: Dictionary) -> void:
	var mine_attacker := str(war.get("attackerId", "")) == "player"
	var goal_data: Dictionary = war.get("goal", {})
	var goal := "割让" + "、".join(_claim_target_names(goal_data.get("hexIds", []), vision)) if str(goal_data.get("kind", "")) == "conquest" else WarEngine.goal_text(_state, war)
	if str(war.get("phase", "")) == "play":
		var who := "我方发难" if mine_attacker else "对方向我方发难"
		vb.add_child(IronTheme.make_label("外交博弈：%s（目标：%s），%d 个月后开战。期间可调兵布防，或退让了结。" % [who, goal, int(war.get("monthsLeft", 0))], 11, IronTheme.AMBER, false, true))
		var b_yield := Button.new()
		b_yield.text = "退让（信誉 -%d）" % GameConstants.PLAY_BACK_DOWN_REPUTATION if mine_attacker else "让步（接受%s）" % goal
		IronTheme.style_button(b_yield, "default", true)
		b_yield.pressed.connect(func() -> void: action_requested.emit({ "type": "PEACE_DEAL", "factionId": fid, "mode": "concede" }))
		acts.add_child(b_yield)
		return
	var mine := WarEngine.score_for(_state, war, "player")
	var need := WarEngine.goal_need(war) if mine_attacker else WarEngine.defender_need(war)
	vb.add_child(IronTheme.make_label("交战中 · %s目标：%s · 我方战争分数 %s / 兑现需 %d · 已战 %d 月" % [
		"我方" if mine_attacker else "对方", goal, IronTheme.fmt_signed(float(mine)), need, int(war.get("months", 0))], 11, IronTheme.RUST_BRIGHT if mine < 0 else IronTheme.INK_SECONDARY, false, true))
	var e_chk := WarEngine.check_peace(_state, fid, "enforce")
	var b_enf := Button.new()
	var is_indep := str((war.get("goal", {}) as Dictionary).get("kind", "")) == "independence"
	b_enf.text = ("兑现战争目标" if mine_attacker else ("平定叛乱" if is_indep else "索赔议和"))
	b_enf.disabled = not bool(e_chk.get("ok", false))
	b_enf.tooltip_text = str(e_chk.get("reason", "")) if b_enf.disabled else "以当前战争分数强制和谈"
	IronTheme.style_button(b_enf, "moss", true)
	b_enf.pressed.connect(func() -> void: action_requested.emit({ "type": "PEACE_DEAL", "factionId": fid, "mode": "enforce" }))
	acts.add_child(b_enf)
	var w_chk := WarEngine.check_peace(_state, fid, "white_peace")
	var b_white := Button.new()
	b_white.text = "白和停战"
	b_white.disabled = not bool(w_chk.get("ok", false))
	b_white.tooltip_text = str(w_chk.get("reason", "")) if b_white.disabled else "双方各自撤军，占领地归还原主"
	IronTheme.style_button(b_white, "default", true)
	b_white.pressed.connect(func() -> void: action_requested.emit({ "type": "PEACE_DEAL", "factionId": fid, "mode": "white_peace" }))
	acts.add_child(b_white)
	var b_give := Button.new()
	b_give.text = "认输议和"
	b_give.tooltip_text = "接受对方的战争目标（%s）" % ("承认独立" if is_indep else ("赔款" if mine_attacker else goal))
	IronTheme.style_button(b_give, "danger", true)
	b_give.pressed.connect(func() -> void: action_requested.emit({ "type": "PEACE_DEAL", "factionId": fid, "mode": "concede" }))
	acts.add_child(b_give)


func _build_vassal_section(vassal_factions: Array) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	box.add_child(IronTheme.make_label("臣属诸侯国管理（%d 国）" % vassal_factions.size(), 12, IronTheme.BRONZE_BRIGHT, true))
	if vassal_factions.is_empty():
		box.add_child(IronTheme.make_label("当前尚无臣属国。爵位高于对方阶位时，可「劝降纳贡」或发动附庸战令其称臣；附庸不占帝国容量，忠诚随宗主实力与好感涨落，归零即举兵独立。", 11, IronTheme.INK_MUTED, false, true))
		return box
	var king_order := int((GameConstants.STAGE_DEFS.get("king", {}) as Dictionary).get("order", 4))
	var can_integrate := int((GameConstants.STAGE_DEFS.get(str(_state.get("stage", "")), {}) as Dictionary).get("order", 1)) >= king_order
	for v_var in vassal_factions:
		var v: Dictionary = v_var
		var vid := str(v.get("id", ""))
		var loy := int(round(float(v.get("vassalLoyalty", 0))))
		var csum := WarEngine.vassal_contract_summary(v)
		var contract: Dictionary = csum.contract
		var trib := EconomyEngine.compute_vassal_tribute_for(_state, v)
		var loy_info := WarEngine.vassal_monthly_loyalty_delta(_state, v)
		var loy_total := int(loy_info.total)
		var vcard := PanelContainer.new()
		vcard.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BRONZE_BORDER, 4, 1, 9, 7))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)

		var vh := HBoxContainer.new()
		vh.add_theme_constant_override("separation", 6)
		vh.add_child(IronTheme.make_label(str(v.get("name", "")), 13, IronTheme.INK_PRIMARY, true))
		vh.add_child(IronTheme.make_badge("月贡 +%d 金" % int(trib.gold), "bronze"))
		var res_parts: Array = []
		var res_map: Dictionary = trib.resources
		for rk in ["food", "wood", "stone", "iron", "magicMaterials"]:
			var rv := int(res_map.get(rk, 0))
			if rv > 0:
				res_parts.append("%s+%d" % [IronTheme.res_name(rk), rv])
		if not res_parts.is_empty():
			vh.add_child(IronTheme.make_badge("物资 " + " ".join(res_parts), "steel"))
		vh.add_child(IronTheme.make_badge("忠诚 %d%% (%+d/月)" % [loy, loy_total], "rust" if (loy < 40 or loy_total < 0) else "moss"))
		var strictness := int(csum.strictness)
		vh.add_child(IronTheme.make_badge(str(csum.stanceLabel), "moss" if strictness < 0 else ("rust" if strictness > 0 else "default")))
		var vsp := Control.new()
		vsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vh.add_child(vsp)

		var b_pac := Button.new()
		b_pac.text = "安抚赏赐"
		IronTheme.style_button(b_pac, "moss", true)
		b_pac.pressed.connect(func() -> void: action_requested.emit({ "type": "VASSAL_ACTION", "factionId": vid, "mode": "pacify" }))
		vh.add_child(b_pac)

		var mil_def: Dictionary = csum.milDef
		var levy_n := int(mil_def.get("levyCount", 20))
		var b_lev := Button.new()
		b_lev.text = "征召附庸军"
		b_lev.disabled = levy_n <= 0
		b_lev.tooltip_text = "当前契约免除军事义务" if levy_n <= 0 else "征调 %d 名%s（忠诚 -%d，需忠诚 %d）" % [levy_n, WorldLore.unit_name("light_infantry", str(_state.get("race", ""))), int(mil_def.get("levyLoyaltyCost", 15)), int(mil_def.get("levyMinLoyalty", 30))]
		IronTheme.style_button(b_lev, "steel", true)
		b_lev.pressed.connect(func() -> void: action_requested.emit({ "type": "VASSAL_ACTION", "factionId": vid, "mode": "levy_troops" }))
		vh.add_child(b_lev)

		var auto_def: Dictionary = csum.autoDef
		var allow_int := bool(auto_def.get("allowIntegrate", true))
		var b_int := Button.new()
		b_int.text = "整合吞并"
		b_int.disabled = (not can_integrate) or (not allow_int)
		if not can_integrate:
			b_int.tooltip_text = "晋升国王后方可整合吞并附庸"
		elif not allow_int:
			b_int.tooltip_text = "当前高度自治契约禁止整合，请先收回自治权限"
		else:
			b_int.tooltip_text = "忠诚达 %d 并支付 %d 金，将其领土并入版图（占用帝国容量）" % [int(auto_def.get("integrateMinLoyalty", 80)), int(auto_def.get("integrateGold", 200))]
		IronTheme.style_button(b_int, "arcane", true)
		b_int.pressed.connect(func() -> void: action_requested.emit({ "type": "VASSAL_ACTION", "factionId": vid, "mode": "integrate" }))
		vh.add_child(b_int)
		cv.add_child(vh)

		var clauses := [
			["金币贡赋", "goldTribute", [["exempt", "免税 (+2/月)"], ["light", "轻税 (+1/月)"], ["normal", "常税"], ["heavy", "重税 (-2/月)"]]],
			["物资征贡", "resourceTribute", [["none", "免征"], ["light", "轻征 (-1/月)"], ["heavy", "重征 (-3/月)"]]],
			["军事义务", "militaryObligation", [["exempt", "免役 (+1/月)"], ["standard", "常役"], ["strict", "严役 (-2/月)"]]],
			["自治权限", "autonomy", [["charter", "高度自治 (+2/月)"], ["standard", "常规统辖"], ["centralized", "强力集权 (-2/月)"]]],
		]
		for cl in clauses:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			var lbl := IronTheme.make_label(str(cl[0]), 11, IronTheme.INK_MUTED)
			lbl.custom_minimum_size = Vector2(58, 0)
			row.add_child(lbl)
			var ckey := str(cl[1])
			var cur_val := str(contract.get(ckey, ""))
			for opt in cl[2]:
				var oval := str(opt[0])
				var ob := Button.new()
				ob.text = str(opt[1])
				IronTheme.style_button(ob, "moss" if oval == cur_val else "ghost", true)
				ob.tooltip_text = "越宽松越易顺从，越严苛越易不满；收紧契约会立刻降低忠诚与好感"
				ob.pressed.connect(func() -> void: action_requested.emit({ "type": "VASSAL_ACTION", "factionId": vid, "mode": "set_contract", ckey: oval }))
				row.add_child(ob)
			cv.add_child(row)

		if str(contract.get("resourceTribute", "none")) != "none":
			var frow := HBoxContainer.new()
			frow.add_theme_constant_override("separation", 4)
			var flbl := IronTheme.make_label("进贡偏向", 11, IronTheme.INK_MUTED)
			flbl.custom_minimum_size = Vector2(58, 0)
			frow.add_child(flbl)
			var cur_focus := str(contract.get("resourceFocus", "all"))
			for fk in GameConstants.VASSAL_RESOURCE_FOCUS_KEYS:
				var fkey := str(fk)
				var fb := Button.new()
				fb.text = "均衡" if fkey == "all" else IronTheme.res_name(fkey)
				IronTheme.style_button(fb, "steel" if fkey == cur_focus else "ghost", true)
				fb.tooltip_text = "均衡按各物资产出征贡；指定单项则集中翻倍征收该类物资"
				fb.pressed.connect(func() -> void: action_requested.emit({ "type": "VASSAL_ACTION", "factionId": vid, "mode": "set_contract", "resourceFocus": fkey }))
				frow.add_child(fb)
			cv.add_child(frow)

		vcard.add_child(cv)
		box.add_child(vcard)
	return box


func _build_governor_table(is_emperor: bool) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var roster: Array = _state.get("roster", [])
	var empire: Dictionary = _state.get("empire", {})
	var gov_by_dist: Dictionary = {}
	for g_var in empire.get("governors", []):
		var g: Dictionary = g_var
		gov_by_dist[str(g.get("districtId", ""))] = g

	for d_var in _state.get("districts", []):
		var d: Dictionary = d_var
		var did := str(d.get("id", ""))
		var assign: Dictionary = gov_by_dist.get(did, {})
		var cur_policy := str(assign.get("policy", "balanced"))
		var cur_gov := str(d.get("governorId", "")) if d.get("governorId", null) != null else ""

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var nlbl := IronTheme.make_label(str(d.get("name", "")), 12, IronTheme.INK_PRIMARY, true)
		nlbl.custom_minimum_size = Vector2(96, 0)
		nlbl.clip_text = true
		nlbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(nlbl)

		var gov_opt := OptionButton.new()
		gov_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gov_opt.clip_text = true
		gov_opt.add_item("皇帝直辖（无总督）" if is_emperor else "领主直辖（无总督）", 0)
		var char_ids: Array[String] = [""]
		var sel_g := 0
		for i in range(roster.size()):
			var c: Dictionary = roster[i]
			var cid := str(c.get("id", ""))
			gov_opt.add_item("%s（内政%d · 统率%d）" % [str(c.get("name", "")), int(c.get("stewardship", 0)), int(c.get("command", 0))], i + 1)
			char_ids.append(cid)
			if cid == cur_gov:
				sel_g = i + 1
		gov_opt.select(sel_g)
		gov_opt.item_selected.connect(func(idx: int) -> void:
			var chosen := char_ids[idx] if idx >= 0 and idx < char_ids.size() else ""
			action_requested.emit({
				"type": "ASSIGN_GOVERNOR",
				"districtId": did,
				"characterId": chosen if not chosen.is_empty() else null,
				"policy": cur_policy,
			})
		)
		row.add_child(gov_opt)

		var pol_opt := OptionButton.new()
		pol_opt.custom_minimum_size = Vector2(115, 0)
		pol_opt.disabled = cur_gov.is_empty()
		var sel_p := 0
		for i in range(GOVERNOR_POLICIES.size()):
			var pk := GOVERNOR_POLICIES[i]
			pol_opt.add_item(str(GOVERNOR_POLICY_LABELS.get(pk, pk)), i)
			if pk == cur_policy:
				sel_p = i
		pol_opt.select(sel_p)
		pol_opt.item_selected.connect(func(idx: int) -> void:
			var pk := GOVERNOR_POLICIES[idx] if idx >= 0 and idx < GOVERNOR_POLICIES.size() else "balanced"
			action_requested.emit({
				"type": "ASSIGN_GOVERNOR",
				"districtId": did,
				"characterId": cur_gov,
				"policy": pk,
			})
		)
		row.add_child(pol_opt)

		row.add_child(IronTheme.make_badge("自治 %d%%" % int(assign.get("autonomy", 0))))
		box.add_child(row)
	return box


func _build_envoy_bar() -> PanelContainer:
	var pending: Array = _state.get("pendingEnvoys", []) if _state.get("pendingEnvoys", []) is Array else []
	var cap := TurnEngine.get_envoy_cap(_state)
	var busy_officers := {}
	for ev_var in pending:
		if ev_var is Dictionary and not str((ev_var as Dictionary).get("officerId", "")).is_empty():
			busy_officers[str((ev_var as Dictionary).get("officerId", ""))] = true

	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BRONZE_BORDER, 5, 1, 10, 8))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	box.add_child(vb)

	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", 8)
	top.add_theme_constant_override("v_separation", 4)
	top.add_child(IronTheme.make_label("特使署（下月回奏）", 12, IronTheme.BRONZE_BRIGHT, true))
	top.add_child(IronTheme.make_badge("在途使团 %d / %d" % [pending.size(), cap], "rust" if pending.size() >= cap else "bronze"))
	top.add_child(IronTheme.make_label("当前特使：", 11, IronTheme.INK_SECONDARY))

	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(210, 0)
	opt.clip_text = true
	var p_race := str(_state.get("race", "human"))
	var p_race_name := str((GameConstants.ENVOY_RACE_META.get(p_race, {}) as Dictionary).get("name", p_race))
	opt.add_item("领地礼官（%s · 本族）" % p_race_name, 0)
	var ids: Array[String] = [""]
	var races: Array[String] = [p_race]
	var sel_idx := 0
	var roster: Array = _state.get("roster", [])
	for c_var in roster:
		if not (c_var is Dictionary):
			continue
		var c: Dictionary = c_var
		var cid := str(c.get("id", ""))
		if int(c.get("injuredMonthsLeft", 0)) > 0 or busy_officers.has(cid):
			continue
		var cr := str(c.get("race", "human"))
		var cr_name := str((GameConstants.ENVOY_RACE_META.get(cr, {}) as Dictionary).get("name", cr))
		opt.add_item("%s（%s · 外交%d）" % [str(c.get("name", "")), cr_name, int(c.get("diplomacy", 0))], ids.size())
		ids.append(cid)
		races.append(cr)
		if cid == _selected_envoy_id:
			sel_idx = ids.size() - 1
	opt.select(sel_idx)
	_selected_envoy_id = ids[sel_idx]
	opt.item_selected.connect(func(i: int) -> void:
		if i >= 0 and i < ids.size():
			_selected_envoy_id = ids[i]
			_rebuild()
	)
	if sel_idx == 0:
		top.add_child(Art.court(p_race, true, 38))
	else:
		top.add_child(Art.character(GameConstants.lookup(roster, _selected_envoy_id), 38))
	top.add_child(opt)
	vb.add_child(top)

	var sel_race := races[sel_idx]
	var meta_sum := str((GameConstants.ENVOY_RACE_META.get(sel_race, {}) as Dictionary).get("summary", ""))
	if not meta_sum.is_empty():
		vb.add_child(IronTheme.make_label("特使种族特性：%s" % meta_sum, 11, IronTheme.INK_SECONDARY, false, true))

	if not pending.is_empty():
		var p_parts: Array[String] = []
		for ev_var in pending:
			if ev_var is Dictionary:
				var ev: Dictionary = ev_var
				p_parts.append("%s → %s（%s）" % [str(ev.get("officerName", "特使")), str(ev.get("factionName", "")), str(ev.get("label", ""))])
		vb.add_child(IronTheme.make_label("本月已派出：" + "；".join(p_parts), 11, IronTheme.AMBER, false, true))

	return box


func _make_faction_card(fac: Dictionary, hex_count: int) -> PanelContainer:
	var fid := str(fac.get("id", ""))
	var at_war := bool(fac.get("atWarWithPlayer", false))
	var is_vassal := bool(fac.get("isVassalOfPlayer", false))
	var contacted := bool(fac.get("contacted", true))
	var has_transit := bool(fac.get("hasScoutTransit", false))
	var nap_months := int(fac.get("nonAggressionMonths", 0))
	var f_race := str(fac.get("race", "human"))
	var f_race_lbl := str((GameConstants.ENVOY_RACE_META.get(f_race, {}) as Dictionary).get("name", f_race))
	if f_race == "vampire":
		f_race_lbl = "血裔"
	var rel_key := str(fac.get("relation", "neutral"))
	var opinion := int(fac.get("opinion", 0))
	var fcol := Color(str(fac.get("color", "#888888")))

	var pending_here := false
	var pending_arr: Array = _state.get("pendingEnvoys", []) if _state.get("pendingEnvoys", []) is Array else []
	for ev_var in pending_arr:
		if ev_var is Dictionary and str((ev_var as Dictionary).get("factionId", "")) == fid:
			pending_here = true
			break
	var envoy_full := pending_arr.size() >= TurnEngine.get_envoy_cap(_state)
	var envoy_busy := pending_here or envoy_full
	var sel_race := str(_state.get("race", "human"))
	if not _selected_envoy_id.is_empty():
		var off := GameConstants.lookup(_state.get("roster", []), _selected_envoy_id)
		if not off.is_empty():
			sel_race = str(off.get("race", sel_race))

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", IronTheme.make_box(
		IronTheme.RUST_SUBTLE if at_war else (IronTheme.BRONZE_SUBTLE if is_vassal else IronTheme.BG_INSET),
		IronTheme.RUST_BORDER if at_war else (IronTheme.BRONZE_BORDER if is_vassal else IronTheme.BORDER_STRONG),
		5,
		1,
		10,
		8
	))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)

	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", 6)
	top.add_theme_constant_override("v_separation", 4)

	top.add_child(Art.court(f_race, false, 50))
	var swatch := Panel.new()
	swatch.custom_minimum_size = Vector2(12, 12)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.add_theme_stylebox_override("panel", IronTheme.make_box(fcol, IronTheme.INK_PRIMARY, 2, 1, 0, 0))
	top.add_child(swatch)

	top.add_child(IronTheme.make_label(str(fac.get("name", fid)), 13, IronTheme.INK_PRIMARY, true))
	top.add_child(IronTheme.make_badge(f_race_lbl, "steel"))
	top.add_child(IronTheme.make_badge(str(TIER_LABELS.get(str(fac.get("tier", "")), ""))))
	top.add_child(IronTheme.make_badge(str(PERSONALITY_LABELS.get(str(fac.get("personality", "")), ""))))

	var rel_var := "rust" if rel_key == "hostile" else ("amber" if rel_key == "tense" else ("moss" if (rel_key == "allied" or rel_key == "friendly") else ("bronze" if rel_key == "vassal" else "default")))
	var relation_badge := IronTheme.make_badge("%s (%s)" % [str(WorldLore.RELATION_LABELS.get(rel_key, rel_key)), IronTheme.fmt_signed(float(opinion))], rel_var)
	relation_badge.tooltip_text = "\n".join(_border_notes(fid))
	top.add_child(relation_badge)
	_add_danger_badge(top, fac)

	if not contacted and not at_war:
		top.add_child(IronTheme.make_badge("尚未建交", "amber"))
	var war := WarEngine.player_war_with(_state, fid)
	_add_status_badge(top, fac, false)
	if bool(fac.get("isRebel", false)):
		top.add_child(IronTheme.make_badge("叛军", "rust"))
	if has_transit:
		top.add_child(IronTheme.make_badge("斥候过境", "steel"))
	if nap_months > 0:
		top.add_child(IronTheme.make_badge("互不侵犯 %d月" % nap_months, "moss"))
	if bool(fac.get("hasTradePact", false)):
		var tp_gold := 0
		var gb: Dictionary = (_state.get("previewLedger", {}) as Dictionary).get("goldBreakdown", {})
		for tp_var in gb.get("tradePactItems", []):
			if tp_var is Dictionary and str((tp_var as Dictionary).get("factionId", "")) == fid:
				tp_gold = int((tp_var as Dictionary).get("gold", 0))
				break
		var tp_txt := ("通商协定 (+%d金/月)" % tp_gold) if tp_gold > 0 else "通商协定"
		top.add_child(IronTheme.make_badge(tp_txt, "bronze"))
	if bool(fac.get("hasAlliance", false)):
		top.add_child(IronTheme.make_badge("同盟", "moss"))
	if is_vassal:
		top.add_child(IronTheme.make_badge("臣属国", "bronze"))
	if pending_here:
		top.add_child(IronTheme.make_badge("特使在途", "amber"))

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	top.add_child(IronTheme.make_label("执政：%s · %d格 · 实力 %d" % [str(fac.get("leaderName", "")), hex_count, int(fac.get("powerRating", 0))], 11, IronTheme.INK_SECONDARY))
	vb.add_child(top)

	if WorldLore.FACTION_LORE.has(fid):
		vb.add_child(IronTheme.make_label(str(WorldLore.FACTION_LORE[fid]), 11, IronTheme.INK_SECONDARY, false, true))

	var note := str(fac.get("lastMoveNote", ""))
	if not note.is_empty():
		vb.add_child(IronTheme.make_label("最新动向：%s" % note, 11, IronTheme.INK_MUTED, false, true))

	var claims := _country_claims(fid)
	var vision := HexMapEngine.compute_player_vision(_state)
	var press_check := WarEngine.check_press_claim(_state, fid) if not claims.is_empty() else {}
	vb.add_child(_build_claim_progress(claims, press_check, vision))

	var acts := HFlowContainer.new()
	acts.add_theme_constant_override("h_separation", 6)
	acts.add_theme_constant_override("v_separation", 4)
	var oid_param: Variant = _selected_envoy_id if not _selected_envoy_id.is_empty() else null
	if not war.is_empty():
		_add_war_controls(vb, acts, war, fid, vision)
	elif not contacted and not is_vassal:
		var est_cost := TurnEngine.get_envoy_establish_cost(sel_race)
		var rb := TurnEngine.calc_envoy_race_bonus(sel_race, fac, true)
		var b_est := Button.new()
		b_est.text = "特使在途" if pending_here else ("派特使建交 (%s)" % ("免金" if est_cost == 0 else ("%d金" % est_cost)))
		b_est.disabled = envoy_busy
		b_est.tooltip_text = "派遣特使建立正式外交关系，下月回奏。%s" % str(rb.get("note", ""))
		IronTheme.style_button(b_est, "primary", true)
		b_est.pressed.connect(func() -> void: action_requested.emit({ "type": "DIPLOMACY_ACTION", "factionId": fid, "kind": "establish_contact", "officerId": oid_param }))
		acts.add_child(b_est)

		_add_claim_controls(acts, fac, claims, press_check, vision)
	elif not is_vassal:
		var b_imp := Button.new()
		b_imp.text = "金币赠礼 (30金)"
		b_imp.disabled = envoy_busy or opinion >= 100
		IronTheme.style_button(b_imp, "default", true)
		b_imp.pressed.connect(func() -> void: action_requested.emit({ "type": "DIPLOMACY_ACTION", "factionId": fid, "kind": "improve", "giftMode": "gold", "officerId": oid_param }))
		acts.add_child(b_imp)

		var pgift := GameConstants.get_preferred_gift(fac)
		var b_pref := Button.new()
		b_pref.text = "对口赠礼 (%s)" % str(pgift.get("label", ""))
		b_pref.disabled = envoy_busy or opinion >= 100
		b_pref.tooltip_text = "投其所好赠送偏好物资，大幅提升好感（+24 及特使加成）"
		IronTheme.style_button(b_pref, "moss", true)
		b_pref.pressed.connect(func() -> void: action_requested.emit({ "type": "DIPLOMACY_ACTION", "factionId": fid, "kind": "improve", "giftMode": "preferred", "officerId": oid_param }))
		acts.add_child(b_pref)

		if not has_transit:
			var b_trn := Button.new()
			b_trn.text = "斥候过境 (%d金)" % GameConstants.ENVOY_TRANSIT_GOLD
			b_trn.disabled = envoy_busy or opinion < 0
			b_trn.tooltip_text = "好感 ≥ 0 可签：允许我方斥候穿行其领土探图（军队仍不可借道）"
			IronTheme.style_button(b_trn, "steel", true)
			b_trn.pressed.connect(func() -> void: action_requested.emit({ "type": "DIPLOMACY_ACTION", "factionId": fid, "kind": "scout_transit", "officerId": oid_param }))
			acts.add_child(b_trn)

		var b_map := Button.new()
		b_map.text = "交换舆图 (%d金)" % GameConstants.ENVOY_MAP_EXCHANGE_GOLD
		b_map.disabled = envoy_busy or opinion < 25
		b_map.tooltip_text = "好感 ≥ 25 可签：揭明对方疆域与周边迷雾，探明邻邦"
		IronTheme.style_button(b_map, "default", true)
		b_map.pressed.connect(func() -> void: action_requested.emit({ "type": "DIPLOMACY_ACTION", "factionId": fid, "kind": "exchange_maps", "officerId": oid_param }))
		acts.add_child(b_map)

		if nap_months <= 0:
			var b_nap := Button.new()
			b_nap.text = "互不侵犯 (%d金)" % GameConstants.ENVOY_NAP_GOLD
			b_nap.disabled = envoy_busy or opinion < 10
			b_nap.tooltip_text = "好感 ≥ 10 可签：缔结 12 个月互不侵犯条约（期间免遭边境奇袭，撕约重扣声望）"
			IronTheme.style_button(b_nap, "default", true)
			b_nap.pressed.connect(func() -> void: action_requested.emit({ "type": "DIPLOMACY_ACTION", "factionId": fid, "kind": "non_aggression", "officerId": oid_param }))
			acts.add_child(b_nap)

		if not bool(fac.get("hasTradePact", false)):
			var b_tr := Button.new()
			b_tr.text = "贸易协定"
			b_tr.disabled = envoy_busy or opinion < 20
			b_tr.tooltip_text = "好感 ≥ 20 可签：按月获得金币收益并减缓市场物价波动 10%"
			IronTheme.style_button(b_tr, "default", true)
			b_tr.pressed.connect(func() -> void: action_requested.emit({ "type": "DIPLOMACY_ACTION", "factionId": fid, "kind": "trade", "officerId": oid_param }))
			acts.add_child(b_tr)

		if not bool(fac.get("hasAlliance", false)):
			var b_al := Button.new()
			b_al.text = "缔结同盟"
			b_al.disabled = envoy_busy or opinion < 60
			b_al.tooltip_text = "好感 ≥ 60 可签：对方不会索地，并在我方遭到索地时参战"
			IronTheme.style_button(b_al, "default", true)
			b_al.pressed.connect(func() -> void: action_requested.emit({ "type": "DIPLOMACY_ACTION", "factionId": fid, "kind": "alliance", "officerId": oid_param }))
			acts.add_child(b_al)

		var rank_ok := WarEngine.player_rank(_state) > WarEngine.tier_rank(fac)
		var b_vas := Button.new()
		b_vas.text = "劝降纳贡"
		b_vas.disabled = envoy_busy or not rank_ok or opinion < GameConstants.VASSAL_DEMAND_OPINION
		b_vas.tooltip_text = "爵位须高于对方阶位，好感 ≥ %d 且兵力达对方 %.1f 倍；成为附庸后按月纳贡%s" % [GameConstants.VASSAL_DEMAND_OPINION, GameConstants.VASSAL_DEMAND_POWER_RATIO, "" if rank_ok else "（当前爵位不足）"]
		IronTheme.style_button(b_vas, "default", true)
		b_vas.pressed.connect(func() -> void: action_requested.emit({ "type": "DIPLOMACY_ACTION", "factionId": fid, "kind": "demand_vassal", "officerId": oid_param }))
		acts.add_child(b_vas)

		_add_claim_controls(acts, fac, claims, press_check, vision)
	else:
		vb.add_child(IronTheme.make_label("该国已向我方称臣纳贡。返回国家列表后，可在帝国中枢管理臣属事务。", 11, IronTheme.BRONZE, false, true))
	vb.add_child(acts)

	return card
