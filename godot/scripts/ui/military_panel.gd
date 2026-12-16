class_name MilitaryPanel
extends VBoxContainer

# ============================================================================
# 《黑铁领主》V0.3.0 军团编制、八大兵种与人物册封面板
# - 军团列表与六维属性（人数/攻/防/机动/士气/维护）
# - 新建常规/帝国军团、8 兵种招募/遣散、委任将领
# - 酒馆人物招募、封臣名录与合法继承人登记
# ============================================================================

signal action_requested(action: Dictionary)
signal locate_hex_requested(hex_id: String)
signal character_interact_requested(character_id: String)

const ROLE_LABELS: Dictionary = {
	"steward": "内政官",
	"general": "统帅将领",
	"engineer": "工坊技师",
	"merchant": "行会巨贾",
	"priest": "神职祭司",
}

var _state: Dictionary = {}
var _new_legion_name: String = ""
var _rally_hex_id: String = ""
var _create_imperial: bool = false
var _expanded_legions: Dictionary = {}
var _heir_name_draft: String = ""
var _heir_title_draft: String = "领地继承人"
var _heir_initialized: bool = false
var _is_narrow: bool = false
var _sub_view: String = "all"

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
		var next_narrow := size.x > 0.0 and size.x < 720.0
		if next_narrow != _is_narrow:
			_is_narrow = next_narrow
			if not _state.is_empty():
				_rebuild()


func update_view(state: Dictionary) -> void:
	_state = state
	if not _heir_initialized:
		var heir: Dictionary = state.get("heir", {})
		_heir_name_draft = str(heir.get("name", ""))
		var t := str(heir.get("title", ""))
		_heir_title_draft = t if not t.is_empty() else "领地继承人"
		_heir_initialized = true
	_rebuild()


func _unit_display_name(unit_type: String) -> String:
	var race_key := str(_state.get("race", "human"))
	if unit_type == "special":
		return str((WorldLore.RACE_LORE.get(race_key, {}) as Dictionary).get("specialUnitName", "种族近卫"))
	if unit_type == "griffin_rider":
		return str(GameConstants.unit_def(unit_type, race_key).get("name", "狮鹫骑兵"))
	var ulore: Dictionary = WorldLore.UNIT_LORE.get(unit_type, {})
	if ulore.has("name"):
		return str(ulore["name"])
	return str((GameConstants.UNIT_DEFS.get(unit_type, {}) as Dictionary).get("name", unit_type))


func _rebuild() -> void:
	if _content == null or _state.is_empty():
		return
	IronTheme.clear_children(_content)

	var legions: Array = _state.get("legions", [])
	var hexes: Array = _state.get("hexes", [])
	var districts: Array = _state.get("districts", [])
	var roster: Array = _state.get("roster", [])
	var candidates: Array = _state.get("tavernCandidates", [])
	var pop: Dictionary = _state.get("population", {})
	var empire: Dictionary = _state.get("empire", {})
	var resources: Dictionary = _state.get("resources", {})
	var stage_key := str(_state.get("stage", "manor_lord"))
	var stage_def: Dictionary = GameConstants.STAGE_DEFS.get(stage_key, {})
	var current_stage_order := int(stage_def.get("order", 1))
	var max_legions := int(stage_def.get("maxLegions", 2)) + int(empire.get("imperialLegionCapBonus", 0))
	var empire_est := bool(empire.get("established", false))

	var player_legions: Array = []
	var commander_map: Dictionary = {}
	var total_soldiers := 0
	var total_atk := 0
	var total_def := 0
	var total_upkeep_g := 0
	var total_upkeep_f := 0
	var total_upkeep_m := 0
	for l_var in legions:
		var l: Dictionary = l_var
		if str(l.get("ownerId", "")) != "player":
			continue
		player_legions.append(l)
		total_soldiers += int(l.get("size", 0))
		total_atk += int(l.get("attack", 0))
		total_def += int(l.get("defense", 0))
		total_upkeep_g += int(round(float(l.get("upkeepGold", 0))))
		total_upkeep_f += int(round(float(l.get("upkeepFood", 0))))
		total_upkeep_m += int(round(float(l.get("upkeepMagic", 0))))
		var cid: Variant = l.get("commanderId", null)
		if cid != null and not str(cid).is_empty():
			commander_map[str(cid)] = str(l.get("name", ""))

	var owned_land_hexes: Array = []
	var hex_by_id: Dictionary = {}
	for h_var in hexes:
		var h: Dictionary = h_var
		hex_by_id[str(h.get("id", ""))] = h
		if str(h.get("ownerId", "")) == "player" and str(h.get("terrain", "")) != "ocean":
			owned_land_hexes.append(h)

	var built_buildings: Dictionary = {}
	for d_var in districts:
		for b_var in (d_var as Dictionary).get("buildings", []):
			var b: Dictionary = b_var
			if int(b.get("activeLevel", 0)) > 0 or int(b.get("monthsLeft", 0)) == 0:
				built_buildings[str(b.get("type", ""))] = true

	# 1. 页头（全军概况压成一行）
	var fl: Dictionary = MilitaryEngine.get_force_limit(_state)
	var fl_soft := int(fl.get("softCap", 80))
	var fl_over := int(fl.get("overCount", 0))
	var header := HBoxContainer.new()
	var hl := VBoxContainer.new()
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hl.add_child(IronTheme.make_label("军团与人物", 16, IronTheme.INK_PRIMARY, true))
	var summary := "全军 %d / %d 人 · 攻 %d / 防 %d · 军费 %d金 %d粮%s/月 · 待征平民 %d" % [
		total_soldiers, fl_soft, total_atk, total_def, total_upkeep_g, total_upkeep_f,
		(" %d魔材" % total_upkeep_m) if total_upkeep_m > 0 else "", int(pop.get("civilians", 0)),
	]
	if fl_over > 0:
		summary += " ｜ 超编 %d：军费 ×%.2f、治安 -%d/月" % [fl_over, float(fl.get("upkeepMult", 1.0)), int(fl.get("orderPenalty", 0))]
	hl.add_child(IronTheme.make_label(summary, 11, IronTheme.RUST_BRIGHT if fl_over > 0 else IronTheme.INK_SECONDARY, false, true))
	header.add_child(hl)
	header.add_child(IronTheme.make_badge("军团 %d / %d" % [player_legions.size(), max_legions], "bronze"))
	_content.add_child(header)

	# 视图筛选栏：全部 / 军团编制 / 在任封臣 / 酒馆与继承
	var sub_bar := HFlowContainer.new()
	sub_bar.add_theme_constant_override("h_separation", 6)
	sub_bar.add_theme_constant_override("v_separation", 4)
	var sub_items := [
		{ "id": "all", "label": "全部总览" },
		{ "id": "legions", "label": "军团编制 (%d)" % player_legions.size() },
		{ "id": "roster", "label": "在任封臣 (%d)" % roster.size() },
		{ "id": "tavern", "label": "酒馆与继承 (%d)" % candidates.size() },
	]
	for sitem in sub_items:
		var sid := str(sitem["id"])
		var sbtn := Button.new()
		sbtn.text = str(sitem["label"])
		IronTheme.style_button(sbtn, "selected" if _sub_view == sid else "default", true)
		sbtn.pressed.connect(func() -> void:
			_sub_view = sid
			_rebuild()
		)
		sub_bar.add_child(sbtn)
	_content.add_child(sub_bar)

	if _sub_view == "all" or _sub_view == "legions":
		# 现役军团卡片列表
		if player_legions.is_empty():
			var empty := PanelContainer.new()
			empty.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER, 5, 1, 14, 14))
			empty.add_child(IronTheme.make_label("当前尚无常备军团，请在下方组建第一支军团并征募兵员。", 12, IronTheme.INK_SECONDARY, false, true))
			_content.add_child(empty)
		else:
			for idx in range(player_legions.size()):
				var leg: Dictionary = player_legions[idx]
				_content.add_child(_make_legion_card(leg, idx, hex_by_id, roster, commander_map, built_buildings, current_stage_order, int(pop.get("civilians", 0))))

		# 组建新军团
		var create_sec := IronTheme.make_section("组建新军团", IronTheme.make_label("新军团可混编多兵种并指派将领", 11, IronTheme.INK_MUTED))
		var create_body: VBoxContainer = create_sec["body"]
		var bar: BoxContainer = VBoxContainer.new() if _is_narrow else HBoxContainer.new()
		bar.add_theme_constant_override("separation", 8)

		var name_in := LineEdit.new()
		if not _is_narrow:
			name_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_in.max_length = 22
		name_in.text = _new_legion_name
		name_in.placeholder_text = "黑铁第%d军团" % (player_legions.size() + 1)
		name_in.text_changed.connect(func(t: String) -> void: _new_legion_name = t)
		bar.add_child(name_in)

		var rally_opt := OptionButton.new()
		rally_opt.custom_minimum_size = Vector2(138, 0)
		rally_opt.clip_text = true
		var rally_idx := 0
		for i in range(owned_land_hexes.size()):
			var h: Dictionary = owned_land_hexes[i]
			rally_opt.add_item("%s (%d,%d)" % [str(h.get("name", "")), int(h.get("q", 0)), int(h.get("r", 0))], i)
			if str(h.get("id", "")) == _rally_hex_id:
				rally_idx = i
		if owned_land_hexes.size() > 0:
			rally_opt.select(rally_idx)
			_rally_hex_id = str((owned_land_hexes[rally_idx] as Dictionary).get("id", ""))
		rally_opt.item_selected.connect(func(idx: int) -> void:
			if idx >= 0 and idx < owned_land_hexes.size():
				_rally_hex_id = str((owned_land_hexes[idx] as Dictionary).get("id", ""))
		)
		bar.add_child(rally_opt)

		var imp_chk := CheckBox.new()
		imp_chk.text = "帝国级军团"
		imp_chk.disabled = not empire_est
		imp_chk.button_pressed = _create_imperial and empire_est
		imp_chk.toggled.connect(func(p: bool) -> void: _create_imperial = p)
		if empire_est:
			bar.add_child(imp_chk)
		else:
			imp_chk.queue_free()

		var btn_create := Button.new()
		btn_create.text = "组建军团"
		btn_create.disabled = player_legions.size() >= max_legions or _rally_hex_id.is_empty()
		IronTheme.style_button(btn_create, "primary" if player_legions.is_empty() else "moss", false)
		btn_create.pressed.connect(func() -> void:
			if _rally_hex_id.is_empty():
				return
			var use_imp := _create_imperial and empire_est
			var def_name := ("帝国第%d近卫军团" % (player_legions.size() + 1)) if use_imp else ("黑铁第%d军团" % (player_legions.size() + 1))
			var final_name := _new_legion_name.strip_edges()
			if final_name.is_empty():
				final_name = def_name
			_new_legion_name = ""
			action_requested.emit({
				"type": "CREATE_LEGION",
				"name": final_name,
				"hexId": _rally_hex_id,
				"isImperial": use_imp,
			})
		)
		bar.add_child(btn_create)
		create_body.add_child(bar)
		_content.add_child(create_sec["panel"])
		_content.add_child(_build_scout_section(built_buildings, owned_land_hexes, float(resources.get("gold", 0.0)), hex_by_id))

	if _sub_view == "all" or _sub_view == "roster":
		_content.add_child(_build_roster_section(roster))

	if _sub_view == "all" or _sub_view == "tavern":
		# 下部双栏：酒馆招募 + 合法继承人
		var lower: BoxContainer = VBoxContainer.new() if _is_narrow else HBoxContainer.new()
		lower.add_theme_constant_override("separation", 10)
		_content.add_child(lower)

		# 左：酒馆人物招募
		var tav_sec := IronTheme.make_section("酒馆人物招募", IronTheme.make_badge("候任 %d 人" % candidates.size()))
		var tav_panel: PanelContainer = tav_sec["panel"]
		tav_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not _is_narrow:
			tav_panel.size_flags_stretch_ratio = 1.35
		var tav_body: VBoxContainer = tav_sec["body"]
		var gold_stock := float(resources.get("gold", 0.0))

		if candidates.is_empty():
			tav_body.add_child(IronTheme.make_label("本月酒馆暂无候任奇才，建有酒馆后下月将有新将领、总督与学者来投。", 11, IronTheme.INK_MUTED, false, true))
		else:
			for cand_var in candidates:
				var cand: Dictionary = cand_var
				var cid := str(cand.get("id", ""))
				var hire_cost := int(cand.get("hireCostGold", 40))
				var crow := PanelContainer.new()
				crow.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 4, 1, 8, 6))
				var cv := VBoxContainer.new()
				cv.add_theme_constant_override("separation", 4)
				crow.add_child(cv)

				var ch := HBoxContainer.new()
				var cl := IronTheme.make_label("%s · %s" % [str(cand.get("name", "")), str(cand.get("title", ""))], 12, IronTheme.INK_PRIMARY, true, true)
				cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				ch.add_child(cl)
				ch.add_child(IronTheme.make_badge(str(ROLE_LABELS.get(str(cand.get("role", "")), "")), "steel"))
				var btn_hire := Button.new()
				btn_hire.text = "招募 · %d金" % hire_cost
				btn_hire.disabled = gold_stock < float(hire_cost)
				IronTheme.style_button(btn_hire, "moss", true)
				btn_hire.pressed.connect(func() -> void: action_requested.emit({ "type": "HIRE_CHARACTER", "characterId": cid }))
				ch.add_child(btn_hire)
				cv.add_child(ch)

				var stats_flow := HFlowContainer.new()
				stats_flow.add_theme_constant_override("h_separation", 4)
				stats_flow.add_child(IronTheme.make_badge("统率 %d" % int(cand.get("command", 1)), "rust"))
				stats_flow.add_child(IronTheme.make_badge("内政 %d" % int(cand.get("stewardship", 1)), "moss"))
				stats_flow.add_child(IronTheme.make_badge("外交 %d" % int(cand.get("diplomacy", 1)), "bronze"))
				stats_flow.add_child(IronTheme.make_badge("特质：%s" % str(cand.get("trait", ""))))
				stats_flow.add_child(IronTheme.make_badge("俸 %d金/月" % int(cand.get("upkeepGold", 0))))
				cv.add_child(stats_flow)
				cv.add_child(IronTheme.make_label(str(cand.get("bio", "")), 11, IronTheme.INK_SECONDARY, false, true))
				tav_body.add_child(crow)
		lower.add_child(tav_panel)

		# 右：血脉与合法继承人
		var heir: Dictionary = _state.get("heir", {})
		var reg := bool(heir.get("registered", false))
		var heir_sec := IronTheme.make_section("血脉与合法继承人", IronTheme.make_badge("已册封" if reg else "未册封（高危）", "moss" if reg else "rust"))
		var heir_panel: PanelContainer = heir_sec["panel"]
		heir_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heir_panel.size_flags_stretch_ratio = 1.0
		var heir_body: VBoxContainer = heir_sec["body"]

		var info_box := PanelContainer.new()
		info_box.add_theme_stylebox_override("panel", IronTheme.make_box(
			IronTheme.BG_INSET if reg else IronTheme.RUST_SUBTLE,
			IronTheme.BORDER if reg else IronTheme.RUST_BORDER,
			4,
			1,
			9,
			7
		))
		var iv := VBoxContainer.new()
		iv.add_theme_constant_override("separation", 3)
		if reg:
			iv.add_child(IronTheme.make_label("当前合法继承人：%s · %s" % [str(heir.get("name", "")), str(heir.get("title", ""))], 13, IronTheme.BRONZE_BRIGHT, true, true))
			iv.add_child(IronTheme.make_label("若领主在暗杀或乱局中不幸身亡，合法继承人将接掌领地与军权，避免触发「停止」败局。", 11, IronTheme.INK_SECONDARY, false, true))
		else:
			iv.add_child(IronTheme.make_label("尚未册封合法继承人！一旦遭遇暗杀危机确认身亡，将直接导致断嗣终局。", 11, IronTheme.RUST_BRIGHT, true, true))
		info_box.add_child(iv)
		heir_body.add_child(info_box)

		heir_body.add_child(IronTheme.make_label("继承人名讳", 11, IronTheme.INK_SECONDARY))
		var h_name := LineEdit.new()
		h_name.max_length = 22
		h_name.text = _heir_name_draft
		h_name.placeholder_text = "输入继承人姓名"
		h_name.text_changed.connect(func(t: String) -> void: _heir_name_draft = t)
		heir_body.add_child(h_name)

		heir_body.add_child(IronTheme.make_label("册封头衔", 11, IronTheme.INK_SECONDARY))
		var h_title := LineEdit.new()
		h_title.max_length = 18
		h_title.text = _heir_title_draft
		h_title.placeholder_text = "王储 / 领地继承人"
		h_title.text_changed.connect(func(t: String) -> void: _heir_title_draft = t)
		heir_body.add_child(h_title)

		var btn_heir := Button.new()
		btn_heir.text = "更易册封" if reg else "颁布册封"
		IronTheme.style_button(btn_heir, "default" if reg else "primary", false)
		btn_heir.pressed.connect(func() -> void:
			var n := _heir_name_draft.strip_edges()
			if n.is_empty():
				return
			var t := _heir_title_draft.strip_edges()
			if t.is_empty():
				t = "合法继承人"
			action_requested.emit({ "type": "REGISTER_HEIR", "name": n, "title": t })
		)
		heir_body.add_child(btn_heir)
		lower.add_child(heir_panel)


func _build_roster_section(roster: Array) -> PanelContainer:
	var sec := IronTheme.make_section("在任封臣与内庭名录", IronTheme.make_badge("在册 %d 人" % roster.size(), "bronze"))
	var body: VBoxContainer = sec["body"]
	if roster.is_empty():
		body.add_child(IronTheme.make_label("当前尚无在任封臣。可在下方酒馆延揽奇才，或通过探索、月度事件结识隐世人物。", 11, IronTheme.INK_MUTED, false, true))
		return sec["panel"]

	var turn := int(_state.get("turn", 1))
	for c_var in roster:
		var c: Dictionary = c_var
		var cid := str(c.get("id", ""))
		var aff := CharacterInteractions.get_affinity(c)
		var bond := CharacterInteractions.get_bond_info(aff)
		var is_egg := CharacterInteractions.is_easter_egg(c)
		var inj := int(c.get("injuredMonthsLeft", 0))
		var cd_left := maxi(0, int(c.get("missionCooldownUntil", 0)) - turn)
		var duty := CharacterInteractions.get_officer_assignment(cid, _state)

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", IronTheme.make_box(
			IronTheme.BG_PARCHMENT if is_egg else IronTheme.BG_INSET,
			IronTheme.BRONZE_BORDER if is_egg else IronTheme.BORDER_STRONG,
			5, 1, 10, 8
		))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)

		var top := HFlowContainer.new()
		top.add_theme_constant_override("h_separation", 6)
		top.add_theme_constant_override("v_separation", 4)
		var name_lbl := IronTheme.make_label("%s · %s" % [str(c.get("name", "")), str(c.get("title", ""))], 13, IronTheme.BRONZE_BRIGHT if is_egg else IronTheme.INK_PRIMARY, true, true)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name_lbl)
		top.add_child(IronTheme.make_badge(str(ROLE_LABELS.get(str(c.get("role", "")), "封臣")), "steel"))
		if is_egg:
			top.add_child(IronTheme.make_badge("隐世奇才", "arcane"))
		top.add_child(IronTheme.make_badge("%s %d" % [str(bond["label"]), aff], str(bond["variant"])))
		if inj > 0:
			top.add_child(IronTheme.make_badge("负伤 %d 月" % inj, "rust"))
		elif cd_left > 0:
			top.add_child(IronTheme.make_badge("差事冷却 %d 月" % cd_left, "amber"))
		var btn_talk := Button.new()
		btn_talk.text = "召见互动"
		IronTheme.style_button(btn_talk, "primary" if is_egg else "default", true)
		btn_talk.pressed.connect(func() -> void: character_interact_requested.emit(cid))
		top.add_child(btn_talk)
		cv.add_child(top)

		var meta_flow := HFlowContainer.new()
		meta_flow.add_theme_constant_override("h_separation", 6)
		meta_flow.add_theme_constant_override("v_separation", 3)
		meta_flow.add_child(IronTheme.make_badge("职务：%s" % duty))
		meta_flow.add_child(IronTheme.make_badge("统%d 政%d 交%d" % [int(c.get("command", 0)), int(c.get("stewardship", 0)), int(c.get("diplomacy", 0))]))
		meta_flow.add_child(IronTheme.make_badge("俸 %d金/月" % int(c.get("upkeepGold", 0))))
		cv.add_child(meta_flow)

		var trait_txt := str(c.get("trait", ""))
		if not trait_txt.is_empty():
			cv.add_child(IronTheme.make_label(trait_txt, 11, IronTheme.INK_SECONDARY, false, true))

		body.add_child(card)
	return sec["panel"]


func _build_scout_section(built_buildings: Dictionary, owned_land_hexes: Array, gold_stock: float, hex_by_id: Dictionary) -> PanelContainer:
	var scouts: Array = _state.get("scouts", []) if _state.get("scouts", []) is Array else []
	var sc_cap := TurnEngine.get_scout_cap(_state)
	var has_tavern := built_buildings.has("tavern")
	var sec := IronTheme.make_section("斥候编队（酒馆探图）", IronTheme.make_badge("斥候 %d / %d" % [scouts.size(), sc_cap], "steel"))
	var body: VBoxContainer = sec["body"]

	body.add_child(IronTheme.make_label("斥候无任何作战能力，亦不可占领领土；机动力 %d、视野 %d 格（维护 %d 金/月）。仅签订「斥候过境协议」后方可穿行他国领土，主力军团仍不可借道。" % [
		GameConstants.SCOUT_BASE_MOBILITY, GameConstants.SCOUT_VISION_RADIUS, GameConstants.SCOUT_UPKEEP_GOLD
	], 11, IronTheme.INK_SECONDARY, false, true))

	for sc_var in scouts:
		if not (sc_var is Dictionary):
			continue
		var sc: Dictionary = sc_var
		var scid := str(sc.get("id", ""))
		var schid := str(sc.get("hexId", ""))
		var loc_name := str((hex_by_id.get(schid, {}) as Dictionary).get("name", schid))
		var rest := int(sc.get("restMonthsLeft", 0))
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 6)
		row.add_theme_constant_override("v_separation", 4)
		var lbl := IronTheme.make_label("%s · 驻地 %s" % [str(sc.get("name", "")), loc_name], 12, IronTheme.INK_PRIMARY, true)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		row.add_child(IronTheme.make_badge(("休整 %d 月" % rest) if rest > 0 else ("机动 %d/%d" % [int(sc.get("movesLeft", 0)), int(sc.get("mobility", 6))]), "rust" if rest > 0 else "steel"))
		row.add_child(IronTheme.make_badge("视野 %d" % int(sc.get("visionRadius", 3))))
		var b_loc := Button.new()
		b_loc.text = "定位"
		IronTheme.style_button(b_loc, "default", true)
		b_loc.pressed.connect(func() -> void: locate_hex_requested.emit(schid))
		row.add_child(b_loc)
		var b_dis := Button.new()
		b_dis.text = "遣散"
		IronTheme.style_button(b_dis, "ghost", true)
		b_dis.pressed.connect(func() -> void: action_requested.emit({"type": "DISBAND_SCOUT", "scoutId": scid}))
		row.add_child(b_dis)
		body.add_child(row)

	# 自动换行的 Label 放进 HFlowContainer 时最小宽度≈0，会被挤成逐字竖排；提示文字直接放进纵向 body。
	if not has_tavern:
		body.add_child(IronTheme.make_label("须先在领地建成「酒馆」方可招募斥候。", 11, IronTheme.AMBER, false, true))
	var foot := HFlowContainer.new()
	foot.add_theme_constant_override("h_separation", 8)
	foot.add_theme_constant_override("v_separation", 4)
	var btn_rec := Button.new()
	btn_rec.text = "招募斥候队 · %d金" % GameConstants.SCOUT_RECRUIT_GOLD
	btn_rec.disabled = (not has_tavern) or scouts.size() >= sc_cap or owned_land_hexes.is_empty() or gold_stock < float(GameConstants.SCOUT_RECRUIT_GOLD)
	IronTheme.style_button(btn_rec, "steel", true)
	btn_rec.pressed.connect(func() -> void:
		var start_hid := str((owned_land_hexes[0] as Dictionary).get("id", "")) if not owned_land_hexes.is_empty() else ""
		action_requested.emit({"type": "CREATE_SCOUT", "hexId": start_hid})
	)
	foot.add_child(btn_rec)
	body.add_child(foot)
	return sec["panel"]


func _make_legion_card(
	leg: Dictionary,
	idx: int,
	hex_by_id: Dictionary,
	roster: Array,
	commander_map: Dictionary,
	built_buildings: Dictionary,
	current_stage_order: int,
	civilians: int
) -> PanelContainer:
	var lid := str(leg.get("id", ""))
	var lhex_id := str(leg.get("hexId", ""))
	var is_imp := bool(leg.get("isImperial", false))
	var expanded: bool = bool(_expanded_legions.get(lid, idx == 0))

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", IronTheme.make_box(
		IronTheme.BG_PARCHMENT if is_imp else IronTheme.BG_PANEL,
		IronTheme.BRONZE_BORDER if is_imp else IronTheme.BORDER_STRONG,
		6,
		1,
		12,
		10
	))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	# 顶部栏（窄屏可折成两行，徽章流式排布）
	var head: BoxContainer = VBoxContainer.new() if _is_narrow else HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)

	var badges_flow := HFlowContainer.new()
	badges_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	badges_flow.add_theme_constant_override("h_separation", 6)
	badges_flow.add_theme_constant_override("v_separation", 4)
	badges_flow.add_child(IronTheme.make_label(str(leg.get("name", "")), 14, IronTheme.BRONZE_BRIGHT if is_imp else IronTheme.INK_PRIMARY, true))
	if is_imp:
		badges_flow.add_child(IronTheme.make_badge("帝国级军团", "bronze"))
	var leg_org := int(leg.get("organization", 100))
	var leg_forced := bool(leg.get("forcedMarch", false))
	var org_badge_var := "rust" if leg_forced or leg_org < 60 else ("amber" if leg_org < 90 else "moss")
	badges_flow.add_child(IronTheme.make_badge("组织度 %d%%" % leg_org, org_badge_var))
	var sup := MilitaryEngine.get_supply_zone(leg, _state)
	var sup_zone := str(sup.get("zone", "frontier"))
	var sup_mult := float(sup.get("mult", 1.0))
	var sup_lbl := str(sup.get("label", "前沿补给"))
	if sup_zone == "domestic":
		badges_flow.add_child(IronTheme.make_badge("%s -%d%%" % [sup_lbl, roundi((1.0 - sup_mult) * 100.0)], "moss"))
	elif sup_zone == "foreign":
		badges_flow.add_child(IronTheme.make_badge("%s +%d%%" % [sup_lbl, roundi((sup_mult - 1.0) * 100.0)], "rust"))
	else:
		badges_flow.add_child(IronTheme.make_badge(sup_lbl, "steel"))
	if leg_forced:
		badges_flow.add_child(IronTheme.make_badge("急行军中", "rust"))
	var syn := MilitaryEngine.combined_arms_summary(leg.get("units", {}))
	if int(syn.get("pct", 0)) > 0:
		badges_flow.add_child(IronTheme.make_badge("协同 +%d%%（%d兵种）" % [int(syn.get("pct", 0)), int(syn.get("activeTypes", 0))], "moss"))
	elif int(leg.get("size", 0)) > 0:
		badges_flow.add_child(IronTheme.make_badge("单兵种"))
	if MilitaryEngine.is_pure_air_legion(leg):
		badges_flow.add_child(IronTheme.make_badge("纯空编队 · 越山跨海", "steel"))
	elif MilitaryEngine.has_air_units(leg):
		badges_flow.add_child(IronTheme.make_badge("含空军 · 制空+10%", "steel"))
	head.add_child(badges_flow)

	var head_actions := HFlowContainer.new()
	head_actions.add_theme_constant_override("h_separation", 6)
	head_actions.add_theme_constant_override("v_separation", 4)
	var loc_name := str((hex_by_id.get(lhex_id, {}) as Dictionary).get("name", lhex_id))
	var btn_loc := Button.new()
	btn_loc.text = "驻地：%s" % loc_name
	IronTheme.style_button(btn_loc, "default", true)
	btn_loc.pressed.connect(func() -> void: locate_hex_requested.emit(lhex_id))
	head_actions.add_child(btn_loc)

	# 将领委任下拉
	var cmd_opt := OptionButton.new()
	cmd_opt.custom_minimum_size = Vector2(138, 0)
	cmd_opt.clip_text = true
	cmd_opt.add_item("无主将（默认校尉）", 0)
	var cur_cmd := str(leg.get("commanderId", "")) if leg.get("commanderId", null) != null else ""
	var sel_cmd_idx := 0
	var char_ids: Array[String] = [""]
	for i in range(roster.size()):
		var ch: Dictionary = roster[i]
		var ch_id := str(ch.get("id", ""))
		var inj := int(ch.get("injuredMonthsLeft", 0))
		var other := str(commander_map.get(ch_id, ""))
		var suffix := ""
		if inj > 0:
			suffix = "（负伤%d月）" % inj
		elif not other.is_empty() and other != str(leg.get("name", "")):
			suffix = "（现领%s）" % other
		cmd_opt.add_item("%s · 统率%d%s" % [str(ch.get("name", "")), int(ch.get("command", 0)), suffix], i + 1)
		if inj > 0:
			cmd_opt.set_item_disabled(i + 1, true)
		char_ids.append(ch_id)
		if ch_id == cur_cmd:
			sel_cmd_idx = i + 1
	cmd_opt.select(sel_cmd_idx)
	cmd_opt.item_selected.connect(func(sel_i: int) -> void:
		var chosen := char_ids[sel_i] if sel_i >= 0 and sel_i < char_ids.size() else ""
		action_requested.emit({
			"type": "ASSIGN_COMMANDER",
			"legionId": lid,
			"characterId": chosen if not chosen.is_empty() else null,
		})
	)
	head_actions.add_child(cmd_opt)

	var btn_exp := Button.new()
	btn_exp.text = "收起兵种 ▲" if expanded else "征募兵种 ▼"
	IronTheme.style_button(btn_exp, "default", true)
	btn_exp.pressed.connect(func() -> void:
		_expanded_legions[lid] = not expanded
		_rebuild()
	)
	head_actions.add_child(btn_exp)
	head.add_child(head_actions)
	vb.add_child(head)

	# 六维核心属性条
	var stats_grid := GridContainer.new()
	stats_grid.columns = 3 if _is_narrow else 6
	stats_grid.add_theme_constant_override("h_separation", 6)
	stats_grid.add_theme_constant_override("v_separation", 6)
	var morale := int(round(float(leg.get("morale", 0))))
	var up_m := int(round(float(leg.get("upkeepMagic", 0))))
	var upkeep_str := "%d金 %d粮%s" % [int(round(float(leg.get("upkeepGold", 0)))), int(round(float(leg.get("upkeepFood", 0)))), (" %d魔" % up_m) if up_m > 0 else ""]
	var cur_size := int(leg.get("size", 0))
	var leg_cap := MilitaryEngine.get_legion_capacity(leg, _state)
	var base_cap := 240 if is_imp else 140
	var cmd_bonus := leg_cap - base_cap
	var size_str := "%d / %d%s" % [cur_size, leg_cap, (" (统率+%d)" % cmd_bonus) if cmd_bonus > 0 else ""]
	stats_grid.add_child(_make_stat_cell("人数 / 编制", size_str, IronTheme.AMBER if cur_size >= leg_cap else IronTheme.INK_PRIMARY))
	stats_grid.add_child(_make_stat_cell("攻击", "%d" % int(leg.get("attack", 0))))
	stats_grid.add_child(_make_stat_cell("防御", "%d" % int(leg.get("defense", 0))))
	var extra_mv := maxi(0, int(leg.get("domesticMovesLeft", 0))) + maxi(0, int(leg.get("roadMovesLeft", 0)))
	var mob_str := "%d / %d (+%d内线)" % [int(leg.get("movesLeft", 0)), int(leg.get("mobility", 0)), extra_mv] if extra_mv > 0 else "%d / %d" % [int(leg.get("movesLeft", 0)), int(leg.get("mobility", 0))]
	stats_grid.add_child(_make_stat_cell("机动(余/上限)", mob_str))
	stats_grid.add_child(_make_stat_cell("士气", "%d%%" % morale, IronTheme.RUST_BRIGHT if morale < 45 else IronTheme.MOSS_BRIGHT))
	stats_grid.add_child(_make_stat_cell("月维护", upkeep_str))
	vb.add_child(stats_grid)

	# 展开的兵种征募列表：已解锁兵种一行一项，详情放在悬停提示；未解锁兵种合并为一行
	if expanded:
		var ulist := VBoxContainer.new()
		ulist.add_theme_constant_override("separation", 4)
		var units_map: Dictionary = leg.get("units", {})
		var locked_parts: Array[String] = []
		var fl_now: Dictionary = MilitaryEngine.get_force_limit(_state)
		var leg_cap_now := MilitaryEngine.get_legion_capacity(leg, _state)
		var leg_size_now := int(leg.get("size", 0))
		var fl_cur_now := int(fl_now.get("current", 0))
		var fl_hard_now := int(fl_now.get("hardCap", 100))

		for utype_var in GameConstants.UNIT_TYPES:
			var utype := str(utype_var)
			var udef: Dictionary = GameConstants.unit_def(utype, str(_state.get("race", "human")))
			var ulore: Dictionary = WorldLore.UNIT_LORE.get(utype, {})
			if utype == "griffin_rider":
				ulore = ulore.merged(WorldLore.RACE_AIR_UNIT_LORE.get(str(_state.get("race", "human")), {}), true)
			var count := int(units_map.get(utype, 0))
			var req_stage := str(udef.get("requiredStage", "manor_lord"))
			var req_bldg := str(udef.get("requiredBuilding", "manor_hall"))
			var stage_locked := current_stage_order < int((GameConstants.STAGE_DEFS.get(req_stage, {}) as Dictionary).get("order", 1))
			var bldg_locked := not built_buildings.has(req_bldg)
			if (stage_locked or bldg_locked) and count <= 0:
				var need := ("需%s" % str((WorldLore.STAGE_LORE.get(req_stage, {}) as Dictionary).get("title", req_stage))) if stage_locked else ("需建%s" % str((GameConstants.BUILDING_DEFS.get(req_bldg, {}) as Dictionary).get("name", req_bldg)))
				locked_parts.append("%s（%s）" % [_unit_display_name(utype), need])
				continue
			var is_locked := stage_locked or bldg_locked
			var rcost: Dictionary = udef.get("recruitCost", {})
			var can10 := (not is_locked) and civilians >= 10 and leg_size_now + 10 <= leg_cap_now and fl_cur_now + 10 <= fl_hard_now and IronTheme.can_afford(_state, rcost, 10.0)
			var can30 := (not is_locked) and civilians >= 30 and leg_size_now + 30 <= leg_cap_now and fl_cur_now + 30 <= fl_hard_now and IronTheme.can_afford(_state, rcost, 30.0)
			var prev10: Dictionary = {} if is_locked else ActionPreview.preview_recruit(_state, lid, utype, 10)
			var prev30: Dictionary = {} if is_locked else ActionPreview.preview_recruit(_state, lid, utype, 30)
			var risks: Array = prev10.get("risks", [])

			var row := PanelContainer.new()
			row.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 4, 1, 8, 4))
			row.mouse_filter = Control.MOUSE_FILTER_PASS
			row.tooltip_text = _unit_detail_tooltip(utype, udef)
			if ulore.has("trait"):
				row.tooltip_text += "\n特性：%s" % str(ulore["trait"])
			var rh := HBoxContainer.new()
			rh.add_theme_constant_override("separation", 6)
			row.add_child(rh)
			var nm := IronTheme.make_label(("⚠ " if not risks.is_empty() else "") + _unit_display_name(utype), 12, IronTheme.RUST_BRIGHT if not risks.is_empty() else IronTheme.INK_PRIMARY, true)
			nm.custom_minimum_size = Vector2(82, 0)
			nm.clip_text = true
			nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			rh.add_child(nm)
			rh.add_child(IronTheme.make_badge(str(ulore.get("role", ""))))
			if str(udef.get("domain", "")) == "air":
				rh.add_child(IronTheme.make_badge("空军 · 免地形罚", "steel"))
			var cl := IronTheme.make_label("现编 %d 人" % count, 11, IronTheme.BRONZE_BRIGHT if count > 0 else IronTheme.INK_MUTED)
			cl.custom_minimum_size = Vector2(58, 0)
			rh.add_child(cl)
			var cost_lbl := IronTheme.make_label("已停招（%s）" % ("阶段不足" if stage_locked else "缺少建筑") if is_locked else "10人 %s" % IronTheme.format_cost(rcost, 10.0), 10, IronTheme.INK_MUTED)
			cost_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cost_lbl.clip_text = true
			cost_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			cost_lbl.tooltip_text = cost_lbl.text
			rh.add_child(cost_lbl)

			var b10 := Button.new()
			b10.text = "+10"
			b10.disabled = not can10
			if not prev10.is_empty():
				b10.tooltip_text = _format_recruit_tooltip(10, rcost, prev10)
			IronTheme.style_button(b10, "moss", true)
			b10.pressed.connect(func() -> void: action_requested.emit({ "type": "RECRUIT_UNITS", "legionId": lid, "unitType": utype, "count": 10 }))
			rh.add_child(b10)

			var b30 := Button.new()
			b30.text = "+30"
			b30.disabled = not can30
			if not prev30.is_empty():
				b30.tooltip_text = _format_recruit_tooltip(30, rcost, prev30)
			IronTheme.style_button(b30, "default", true)
			b30.pressed.connect(func() -> void: action_requested.emit({ "type": "RECRUIT_UNITS", "legionId": lid, "unitType": utype, "count": 30 }))
			rh.add_child(b30)

			var bdis := Button.new()
			bdis.text = "裁10"
			bdis.disabled = count <= 0
			bdis.tooltip_text = "遣散至多 10 人回归平民"
			IronTheme.style_button(bdis, "ghost", true)
			bdis.pressed.connect(func() -> void: action_requested.emit({ "type": "DISBAND_UNITS", "legionId": lid, "unitType": utype, "count": mini(10, count) }))
			rh.add_child(bdis)
			ulist.add_child(row)

		if not locked_parts.is_empty():
			ulist.add_child(IronTheme.make_label("尚未解锁：%s" % "、".join(locked_parts), 10, IronTheme.INK_MUTED, false, true))
		ulist.add_child(IronTheme.make_label("鼠标悬停兵种可查看属性、克制与地形；悬停按钮可查看招募后变化。", 10, IronTheme.INK_MUTED, false, true))
		vb.add_child(ulist)

	return card


func _unit_detail_tooltip(utype: String, udef: Dictionary) -> String:
	var lines: Array[String] = []
	var m_up := float(udef.get("upkeepMagic", 0.0))
	lines.append("攻 %d · 防 %d · 机动 %d · 10人维护 %d金/%d粮%s" % [
		int(udef.get("attack", 0)), int(udef.get("defense", 0)), int(udef.get("mobility", 0)),
		int(round(float(udef.get("upkeepGold", 0.0)) * 10.0)), int(round(float(udef.get("upkeepFood", 0.0)) * 10.0)),
		("/%.1f魔" % (m_up * 10.0)) if m_up > 0.0 else "",
	])
	var counters: Array[String] = []
	for c in udef.get("counters", []):
		counters.append(_unit_display_name(str(c)))
	var feared: Array[String] = []
	for c in udef.get("counteredBy", []):
		feared.append(_unit_display_name(str(c)))
	if not counters.is_empty():
		lines.append("克制：%s" % "、".join(counters))
	if not feared.is_empty():
		lines.append("惧怕：%s" % "、".join(feared))
	var t_prof := MilitaryEngine.get_unit_terrain_profile(utype)
	var strong: Array[String] = []
	for item in t_prof.get("strong", []):
		strong.append("%s+%d%%" % [str(WorldLore.TERRAIN_LABELS.get(str(item.terrain), str(item.terrain))), int(item.pct)])
	var weak: Array[String] = []
	for item in t_prof.get("weak", []):
		weak.append("%s%d%%" % [str(WorldLore.TERRAIN_LABELS.get(str(item.terrain), str(item.terrain))), int(item.pct)])
	if not strong.is_empty():
		lines.append("地形优势：%s" % " ".join(strong))
	if not weak.is_empty():
		lines.append("地形劣势：%s" % " ".join(weak))
	return "\n".join(lines)


func _format_recruit_tooltip(count: int, rcost: Dictionary, prev: Dictionary) -> String:
	var lines: Array[String] = [
		"招募 %d 人造价：%s" % [count, IronTheme.format_cost(rcost, float(count))],
		"军团变化：攻 %s · 防 %s · 机动 %d→%d" % [
			IronTheme.fmt_signed(float(prev.get("attackDelta", 0))),
			IronTheme.fmt_signed(float(prev.get("defenseDelta", 0))),
			int(prev.get("mobilityBefore", 0)),
			int(prev.get("mobilityAfter", 0)),
		],
		"招后月净值：金 %s · 粮 %s · 魔材 %s" % [
			IronTheme.fmt_signed(float(prev.get("netGoldAfter", 0))),
			IronTheme.fmt_signed(float(prev.get("netFoodAfter", 0))),
			IronTheme.fmt_signed(float(prev.get("netMagicAfter", 0))),
		],
	]
	for r_var in prev.get("risks", []):
		lines.append("⚠ %s" % str(r_var))
	return "\n".join(lines)


func _make_stat_cell(lbl: String, val: String, col: Color = IronTheme.INK_PRIMARY) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER_SUBTLE, 4, 1, 7, 5))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	vb.add_child(IronTheme.make_label(lbl, 10, IronTheme.INK_MUTED))
	vb.add_child(IronTheme.make_label(val, 13, col, true))
	pc.add_child(vb)
	return pc
