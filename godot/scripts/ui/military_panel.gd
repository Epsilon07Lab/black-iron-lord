class_name MilitaryPanel
extends VBoxContainer

const Art = preload("res://scripts/ui/court_art.gd")

# ============================================================================
# 《黑铁领主》军团编制、兵种招募与人物册封面板
# - 军团列表与六维属性（人数/攻/防/机动/士气/维护）
# - 新建常规/帝国军团、兵种招募/换装/遣散、委任将领
# - 酒馆人物招募、封臣名录与合法继承人登记
# ============================================================================

signal action_requested(action: Dictionary)
signal locate_hex_requested(hex_id: String)
signal locate_fleet_requested(fleet_id: String)
signal locate_sea_route_requested(route_id: String)
signal character_interact_requested(character_id: String)
signal tech_requested(tech_id: String)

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
var _open_groups: Dictionary = {}
var _goal_mode: Dictionary = {}
var _show_locked_units := false
var _heir_name_draft: String = ""
var _heir_title_draft: String = "领地继承人"
var _heir_initialized: bool = false
var _is_narrow: bool = false
var _sub_view: String = "legions"
var _batch_size := 1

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
		var next_narrow := size.x > 0.0 and size.x < IronTheme.px(720.0)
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


func manual_topic() -> String:
	if _sub_view == "navy": return "navy"
	return "muster" if _sub_view == "legions" else "heir"


func reset_section() -> void:
	_batch_size = 1
	_sub_view = "legions"
	_expanded_legions.clear()
	_open_groups.clear()
	_goal_mode.clear()
	_heir_initialized = false


func focus_section(section: String) -> void:
	_sub_view = "legions" if section == "muster" else section
	if section == "muster":
		for legion: Dictionary in _state.legions:
			if legion.ownerId != "player" or legion.isEmbarked: continue
			_expanded_legions[legion.id] = true
			_goal_mode[legion.id] = false
			_open_groups[str(legion.id) + "|infantry"] = true
			break
	_rebuild()
	var scroll := _content.get_parent() as ScrollContainer
	scroll.scroll_vertical = 0
	if section != "muster": return
	await get_tree().process_frame
	await get_tree().process_frame
	var target := recruit_target()
	if target != null: scroll.ensure_control_visible(target)


func lesson_recruit_target() -> Control:
	if _batch_size < 5:
		return _content.find_child("RecruitBatch5", true, false) as Control
	return recruit_target()


func recruit_target() -> Control:
	var unit := _content.find_child("Unit_light_infantry", true, false)
	return unit.find_child("Add", true, false) as Control if unit != null else null


func _unit_display_name(unit_type: String) -> String:
	return WorldLore.unit_name(unit_type, str(_state.get("race", "human")))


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
		if HexMapEngine.is_domestic_hex(h):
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
	header.add_child(IronTheme.make_label("军团 %d / %d" % [player_legions.size(), max_legions], 13, IronTheme.BRONZE_BRIGHT, true))
	_content.add_child(header)

	var fleets: Array = _state.get("fleets", []).filter(func(f): return f.ownerId == "player")
	var sub_bar := HFlowContainer.new()
	sub_bar.add_theme_constant_override("h_separation", 6)
	sub_bar.add_theme_constant_override("v_separation", 4)
	var sub_items := [
		{ "id": "legions", "label": "军团编制 (%d)" % player_legions.size() },
		{ "id": "navy", "label": "舰队与港口 (%d)" % fleets.size() },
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

	if _sub_view == "legions":
		var toolbar := HBoxContainer.new()
		toolbar.add_theme_constant_override("separation", 5)
		_content.add_child(toolbar)
		toolbar.add_child(IronTheme.make_label("单次招募", 12, IronTheme.INK_SECONDARY, true))
		for amount: int in [1, 5, 10]:
			var batch := Button.new()
			batch.name = "RecruitBatch%d" % amount
			batch.text = "%d 人" % amount
			batch.tooltip_text = "仅影响招募加号，按住 Ctrl 或 Shift 可临时调整。"
			IronTheme.style_button(batch, "selected" if amount == _batch_size else "default", true)
			batch.pressed.connect(func() -> void:
				_batch_size = amount
				_rebuild()
			)
			toolbar.add_child(batch)
		var note := "悬停「＋」查看开支。当月新兵可全额退回，老兵遣散不退钱。"
		var hint := IronTheme.make_label(note, 12, IronTheme.INK_SECONDARY, false, true)
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		toolbar.add_child(hint)
		# 现役军团卡片列表
		if player_legions.is_empty():
			var empty := PanelContainer.new()
			empty.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, Color.TRANSPARENT, 5, 0, 14, 14))
			empty.add_child(IronTheme.make_label("当前尚无常备军团，请在下方组建第一支军团并征募兵员。", 12, IronTheme.INK_SECONDARY, false, true))
			_content.add_child(empty)
		else:
			for idx in range(player_legions.size()):
				var leg: Dictionary = player_legions[idx]
				_content.add_child(_make_legion_card(leg, idx, hex_by_id, roster, commander_map))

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
		else:
			_rally_hex_id = ""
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

	if _sub_view == "navy":
		_build_navy(fleets, hex_by_id, owned_land_hexes)

	if _sub_view == "roster":
		_content.add_child(_build_roster_section(roster))

	if _sub_view == "tavern":
		# 下部双栏：酒馆招募 + 合法继承人
		var lower: BoxContainer = VBoxContainer.new() if _is_narrow else HBoxContainer.new()
		lower.add_theme_constant_override("separation", 10)
		_content.add_child(lower)

		# 左：酒馆人物招募
		var tav_sec := IronTheme.make_section("酒馆人物招募", IronTheme.make_label("候任 %d 人" % candidates.size(), 12, IronTheme.INK_SECONDARY))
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
				crow.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, Color.TRANSPARENT, 4, 0, 10, 8))
				var cv := VBoxContainer.new()
				cv.add_theme_constant_override("separation", 4)
				crow.add_child(cv)

				var ch := HBoxContainer.new()
				ch.add_theme_constant_override("separation", 8)
				ch.add_child(Art.character(cand, 42))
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
				stats_flow.add_theme_constant_override("h_separation", 12)
				stats_flow.add_child(IronTheme.make_label("统率 %d · 内政 %d · 外交 %d · 俸 %d金/月" % [int(cand.get("command", 1)), int(cand.get("stewardship", 1)), int(cand.get("diplomacy", 1)), int(cand.get("upkeepGold", 0))], 11, IronTheme.INK_BODY))
				stats_flow.add_child(IronTheme.make_label("特质：%s" % str(cand.get("trait", "")), 11, IronTheme.BRONZE_BRIGHT))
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
			Color.TRANSPARENT,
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
			iv.add_child(IronTheme.make_alert("尚未册封合法继承人。一旦遭遇暗杀危机确认身亡，将直接导致断嗣终局。"))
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


func _build_navy(fleets: Array, tiles: Dictionary, land: Array) -> void:
	var closed := SeaControl.embargoes(_state, "player", tiles)
	var ports := IronTheme.make_section("港口与船厂", IronTheme.make_label("舰队维护 %d 金/月" % Navy.upkeep(_state), 12, IronTheme.BRONZE_BRIGHT))
	_content.add_child(ports.panel)
	for h: Dictionary in land:
		if not Navy.port(_state, h.id, "player", tiles): continue
		var level := Navy.yard(_state, h.id, "player", tiles)
		var work := "造船厂 %d 级 · 空闲" % level if level else "可停泊、租民船"
		for order in _state.shipOrders:
			if order.ownerId == "player" and order.hexId == h.id:
				work = "%s · 余 %d 月" % [Navy.SHIPS[order.type].name, order.monthsLeft]
		var academy := NavalAcademy.level(_state, h.id, "player", tiles)
		if academy > 0: work += " · 学院 %d 级" % academy
		var port := Button.new()
		port.clip_text = true
		if closed.has(h.id):
			work = "遭封锁 · " + (work if level else "可登船突围")
		port.text = "%s  ·  %s  ›" % [h.name, work]
		port.tooltip_text = "由港内战舰突围或调外海舰队解围，造船与维修仍可进行" if closed.has(h.id) else "在地图打开港口，查看造船、商路、驻军、舰队和殖民队"
		IronTheme.style_button(port, "steel", true)
		if closed.has(h.id): port.add_theme_color_override("font_color", IronTheme.RUST_BRIGHT)
		port.pressed.connect(locate_hex_requested.emit.bind(h.id))
		ports.body.add_child(port)
	if ports.body.get_child_count() == 0:
		ports.body.add_child(IronTheme.make_label("先在沿海区块建贸易港，或在海岸登陆后就地建成殖民港。港口区块可加建造船厂。", 12, IronTheme.INK_BODY, false, true))
	for order in _state.shipOrders:
		if order.ownerId == "player" and not Navy.port(_state, order.hexId, "player", tiles):
			ports.body.add_child(IronTheme.make_alert("%s失去控制，%s停工" % [tiles[order.hexId].name, Navy.SHIPS[order.type].name], "warning"))
	_build_naval_academy()
	_build_sea_routes(tiles)
	for f: Dictionary in fleets:
		var loc := Button.new()
		loc.text = "指挥舰队 ›"
		IronTheme.style_button(loc, "moss", true)
		loc.pressed.connect(locate_fleet_requested.emit.bind(f.id))
		var section := IronTheme.make_section(f.name, loc)
		_content.add_child(section.panel)
		var capacity := Navy.capacity(f)
		var task := "护航殖民队" if f.get("escorting", false) else ("停泊" if tiles[f.hexId].terrain != "ocean" else "待命")
		if not f.march.is_empty(): task = "航线余 %d 格" % f.march.size()
		elif f.has("blockadeHexId"): task = "封锁" + tiles[f.blockadeHexId].name
		elif f.has("escortRouteId"): task = "护送商船"
		elif f.get("patrolling", false): task = "巡逻 · 本月已拦截" if f.get("interceptTurn") == _state.turn else "巡逻 · 可拦截"
		section.body.add_child(IronTheme.make_label("%s · %s · %s · 机动 %d/%d · 空余运力 %d/%d" % [
			tiles[f.hexId].name, task, NavalOps.TACTICS[f.tactic], f.movesLeft, Navy.speed(f), capacity - Navy.used(_state, f), capacity
		], 12, IronTheme.INK_BODY, true, true))
		var officer := NavalAcademy.current(_state, f)
		if not officer.is_empty():
			section.body.add_child(IronTheme.make_label(NavalAcademy.describe(officer), 12, IronTheme.BRONZE_BRIGHT, true, true))
		var stores := Navy.supply_status(f)
		if not stores.is_empty():
			section.body.add_child(IronTheme.make_label(stores, 12, IronTheme.MOSS_BRIGHT, false, true))
		if f.get("unpaid", false):
			section.body.add_child(IronTheme.make_alert("欠付维护费，火力降低 25%，暂不能维修", "warning"))
		var ships: Array[String] = []
		for ship: Dictionary in f.ships:
			var people := 0
			for units: Dictionary in ship.cargo.values(): people += MilitaryEngine.size_of(units)
			ships.append("%s  耐久 %d  ·  载兵 %d 人" % [Navy.SHIPS[ship.type].name, ship.hp, people])
		section.body.add_child(IronTheme.make_label("\n".join(ships), 12, IronTheme.INK_SECONDARY, false, true))
	_content.add_child(IronTheme.make_label("从地图的港口详情造船、改编和装载。沉船时该船乘员全部阵亡，请为运输舰配备护卫。殖民队在港口集结入海，每航次租金 5 金。", 12, IronTheme.INK_SECONDARY, false, true))


func _build_naval_academy() -> void:
	var officers := NavalAcademy.roster(_state)
	var seats := NavalAcademy.capacity(_state)
	var quota := IronTheme.make_label("将领 %d 人 · 可培养 %d 人" % [officers.size(), maxi(0, seats - officers.size())], 12, IronTheme.BRONZE_BRIGHT)
	var academy := IronTheme.make_section("海军学院", quota)
	_content.add_child(academy.panel)
	var hint := "点击上方港口，在海军学院花 %d 金培养将领。舰队停在己方港口时可任免。" % NavalAcademy.TRAIN_COST
	if seats == 0:
		hint = "在有造船厂的区块建海军学院。每级增加一名将领的培养名额，学院还可解锁火攻船、大型运输舰和本族战舰。"
	elif seats <= officers.size():
		hint = "将领名额已满，升级或增建海军学院可继续培养。舰队停在己方港口时可任免。"
	academy.body.add_child(IronTheme.make_label(hint, 12, IronTheme.INK_BODY, false, true))
	for officer: Dictionary in officers:
		var fleet := NavalAcademy.fleet_of(_state, officer.id)
		var row := Art.admiral_row(academy.body, str(_state.race), officer.specialty)
		if fleet.is_empty():
			var idle := IronTheme.make_label("待命 · " + NavalAcademy.describe(officer), 12, IronTheme.MOSS_BRIGHT, false, true)
			idle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(idle)
			continue
		var locate := Button.new()
		locate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		locate.text = "%s · %s  ›" % [officer.name, fleet.name]
		locate.clip_text = true
		locate.tooltip_text = NavalAcademy.describe(officer)
		IronTheme.style_button(locate, "steel", true)
		locate.pressed.connect(locate_fleet_requested.emit.bind(fleet.id))
		row.add_child(locate)
	var industry := HFlowContainer.new()
	academy.body.add_child(industry)
	industry.add_child(IronTheme.make_label("三级船厂 · 无需学院", 12, IronTheme.INK_SECONDARY))
	for kind in ["ironclad", "steam_gunboat"]:
		var ship: Dictionary = Navy.SHIPS[kind]
		var tech: String = ship.requiredTech
		var link := Button.new()
		link.text = "%s · %s  ›" % [ship.name, "已掌握" if TechEngine.has_tech(_state, tech) else TechEngine.tech_name(tech)]
		link.tooltip_text = "%s · 需三级造船厂和%s\n%s" % [ship.name, TechEngine.tech_name(tech), ship.desc]
		link.pressed.connect(tech_requested.emit.bind(tech))
		IronTheme.style_button(link, "steel", true)
		industry.add_child(link)


func _build_sea_routes(tiles: Dictionary) -> void:
	var section := IronTheme.make_section("海上商路")
	_content.add_child(section.panel)
	var vision := HexMapEngine.compute_player_vision(_state, tiles)
	for r: Dictionary in _state.get("seaRoutes", []):
		if r.ownerId != "player": continue
		var risk := SeaControl.dangers(_state, r.path, "player", {"hexById":tiles, "vision":vision})
		var route := Button.new()
		route.text = "%s ↔ %s · 单程 %d 金  ›" % [tiles[r.fromHexId].name, tiles[r.toHexId].name, r.value]
		route.tooltip_text = "定位商船，查看整条航线并安排护航"
		route.pressed.connect(locate_sea_route_requested.emit.bind(r.id))
		IronTheme.style_button(route, "steel", true)
		section.body.add_child(route)
		var status := "%s · %s" % [tiles[r.hexId].name, SeaTrade.status(_state, r)]
		if not risk.danger.is_empty(): status += " · %d 格有威胁" % risk.danger.size()
		var detail := IronTheme.make_label(status, 12, IronTheme.INK_BODY if risk.danger.is_empty() else IronTheme.RUST_BRIGHT, false, true)
		detail.mouse_filter = Control.MOUSE_FILTER_PASS
		detail.tooltip_text = risk.risk
		section.body.add_child(detail)
	if section.body.get_child_count() == 0:
		section.body.add_child(IronTheme.make_label("从港口开辟通往己方或通商国港口的航线。商船每月航行一格，到港才收款。", 12, IronTheme.INK_SECONDARY, false, true))
	for h: Dictionary in _state.hexes:
		if not h.has("pirateLair") or not vision.visible.has(h.id): continue
		var lair := Button.new()
		lair.text = "海盗巢穴 · %s  ›" % h.name
		lair.tooltip_text = "战舰抵达并击退敌船后，可摧毁巢穴"
		IronTheme.style_button(lair, "steel", true)
		lair.pressed.connect(locate_hex_requested.emit.bind(h.id))
		section.body.add_child(lair)


func _build_roster_section(roster: Array) -> PanelContainer:
	var sec := IronTheme.make_section("在任封臣与内庭名录", IronTheme.make_label("在册 %d 人" % roster.size(), 12, IronTheme.INK_SECONDARY))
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
			IronTheme.BRONZE_BORDER if is_egg else Color.TRANSPARENT,
			5, 1, 10, 8
		))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)

		var top := HFlowContainer.new()
		top.add_theme_constant_override("h_separation", 6)
		top.add_theme_constant_override("v_separation", 4)
		top.add_child(Art.character(c, 44))
		var name_lbl := IronTheme.make_label("%s · %s" % [str(c.get("name", "")), str(c.get("title", ""))], 13, IronTheme.BRONZE_BRIGHT if is_egg else IronTheme.INK_PRIMARY, true, true)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name_lbl)
		top.add_child(IronTheme.make_badge(str(ROLE_LABELS.get(str(c.get("role", "")), "封臣")), "steel"))
		if is_egg:
			top.add_child(IronTheme.make_badge("隐世奇才", "arcane"))
		top.add_child(IronTheme.make_badge("%s %d" % [str(bond["label"]), aff], str(bond["variant"])))
		if inj > 0:
			top.add_child(IronTheme.make_badge("负伤 %d 月" % inj, "rust"))
		elif cid == CharacterInteractions.FOUR_SPIRITS:
			var spirits := CharacterInteractions.four_spirit_status(c, turn)
			if spirits.overloadLeft > 0:
				top.add_child(IronTheme.make_badge("魔能过载 %d 月" % spirits.overloadLeft, "rust"))
			else:
				top.add_child(IronTheme.make_badge("可点名 %d/4" % spirits.ready, "arcane"))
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
		meta_flow.add_child(IronTheme.make_label("%s · 统率 %d · 内政 %d · 外交 %d · 俸 %d金/月" % [duty, int(c.get("command", 0)), int(c.get("stewardship", 0)), int(c.get("diplomacy", 0)), int(c.get("upkeepGold", 0))], 11, IronTheme.INK_BODY))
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
	var sec := IronTheme.make_section("斥候编队（酒馆探图）", IronTheme.make_label("斥候 %d / %d" % [scouts.size(), sc_cap], 12, IronTheme.INK_SECONDARY))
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
	commander_map: Dictionary
) -> PanelContainer:
	var lid := str(leg.get("id", ""))
	var lhex_id := str(leg.get("hexId", ""))
	var carrier := GameConstants.lookup(_state.get("fleets", []), leg.get("fleetId"))
	var is_imp := bool(leg.get("isImperial", false))
	var expanded: bool = bool(_expanded_legions.get(lid, idx == 0))

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", IronTheme.make_box(
		IronTheme.BG_PARCHMENT if is_imp else IronTheme.BG_PANEL,
		IronTheme.BRONZE_BORDER if is_imp else Color.TRANSPARENT,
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
	var facts: Array[String] = []
	if leg_org < 90 or leg_forced: badges_flow.add_child(IronTheme.make_badge("组织度 %d%%" % leg_org, "rust" if leg_forced or leg_org < 60 else "amber"))
	else: facts.append("组织度 %d%%" % leg_org)
	var sup := MilitaryEngine.get_supply_zone(leg, _state)
	var sup_zone := str(sup.get("zone", "frontier"))
	var sup_mult := float(sup.get("mult", 1.0))
	var sup_lbl := str(sup.get("label", "前沿补给"))
	if sup_zone == "foreign": badges_flow.add_child(IronTheme.make_badge("%s 军费 +%d%%" % [sup_lbl, roundi((sup_mult - 1.0) * 100.0)], "rust"))
	elif sup_zone == "domestic": facts.append("%s 军费 -%d%%" % [sup_lbl, roundi((1.0 - sup_mult) * 100.0)])
	else: facts.append(sup_lbl)
	if leg_forced:
		badges_flow.add_child(IronTheme.make_badge("急行军中", "rust"))
	var syn := MilitaryEngine.combined_arms_summary(leg.get("units", {}))
	if int(syn.get("pct", 0)) > 0: facts.append("协同 +%d%%" % int(syn.get("pct", 0)))
	elif int(leg.get("size", 0)) > 0: facts.append("单兵种，无协同")
	if MilitaryEngine.is_pure_air_legion(leg): facts.append("纯空编队，越山跨海")
	elif MilitaryEngine.has_air_units(leg): facts.append("含空军，制空 +10%")
	var screen := MilitaryEngine.gun_screen(leg.get("units", {}))
	if screen < 1.0:
		badges_flow.add_child(IronTheme.make_badge("火炮掩护 %d%%" % roundi(screen * 100.0), "rust"))
	badges_flow.add_child(IronTheme.make_label(" · ".join(facts), 11, IronTheme.INK_SECONDARY))
	head.add_child(badges_flow)

	# 用横排而非流式容器：流式容器只按最窄一项要宽度，会把按钮竖着堆起来
	var head_actions := HBoxContainer.new()
	head_actions.add_theme_constant_override("separation", 6)
	var loc_name := str((hex_by_id.get(lhex_id, {}) as Dictionary).get("name", lhex_id))
	var btn_loc := Button.new()
	btn_loc.text = "驻地：%s ›" % loc_name if carrier.is_empty() else "搭乘%s ›" % carrier.name
	btn_loc.tooltip_text = "在地图上查看" if carrier.is_empty() else "定位承运舰队 · %s" % loc_name
	btn_loc.clip_text = not carrier.is_empty()
	if not carrier.is_empty(): btn_loc.custom_minimum_size.x = 128
	IronTheme.style_button(btn_loc, "ghost", true)
	if carrier.is_empty(): btn_loc.pressed.connect(locate_hex_requested.emit.bind(lhex_id))
	else: btn_loc.pressed.connect(locate_fleet_requested.emit.bind(carrier.id))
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
			var portrait := Art.character(ch, 32)
			badges_flow.add_child(portrait)
			badges_flow.move_child(portrait, 0)
	cmd_opt.select(sel_cmd_idx)
	cmd_opt.disabled = leg.isEmbarked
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
	btn_exp.text = "收起 ▲" if expanded else ("乘员 ▼" if leg.isEmbarked else "征募 ▼")
	IronTheme.style_button(btn_exp, "ghost" if expanded else "moss", true)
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
	var gear_need := MilitaryEngine.gear_need([leg], str(_state.race))
	for k in gear_need: upkeep_str += " %d%s" % [gear_need[k], IronTheme.res_short(k)]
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

	if expanded and leg.isEmbarked:
		var units: Array[String] = []
		for key in GameConstants.UNIT_TYPES:
			if leg.units[key] > 0: units.append("%s %d × %d" % [_unit_display_name(key), leg.units[key], Navy.weight(key, _state.race)])
		var status := "占用 %d 运力，随舰队行动。登陆前暂停征募、补员和换装。" % Navy.load_cost(_state, leg)
		if carrier.is_empty(): status = "旧航次仍可继续航行，靠岸后须在港口登上己方舰队。"
		vb.add_child(IronTheme.make_label(status + "\n" + "  ·  ".join(units), 12, IronTheme.INK_BODY, false, true))
	elif expanded:
		vb.add_child(_make_muster_box(leg))

	return card


# ---------------- 征募区 ----------------

const CATEGORY_LABELS: Dictionary = {"infantry":"步兵", "cavalry":"骑兵", "artillery":"火炮", "ranged":"远程与法术", "elite":"特殊兵种"}

# 悬停时才计算提示，避免每次点击都为全部兵种推演账本
class HintButton extends Button:
	var hint: Callable
	func _get_tooltip(_at: Vector2) -> String:
		return hint.call() if hint.is_valid() else tooltip_text


# 点击 1 人，Ctrl 5 人，Shift 10 人；两键同按返回 -1，表示尽量招满
static func step_amount(ctrl: bool, shift: bool) -> int:
	if ctrl and shift: return -1
	return 10 if shift else 5 if ctrl else 1


static func _held_step() -> int:
	return step_amount(Input.is_key_pressed(KEY_CTRL), Input.is_key_pressed(KEY_SHIFT))


func _step_button(text: String, node_name: String, enabled: bool, hint: Callable, on_press: Callable) -> Button:
	var btn := HintButton.new()
	btn.name = node_name
	btn.text = text
	btn.custom_minimum_size = Vector2(28, 0)
	btn.disabled = not enabled
	btn.hint = hint
	IronTheme.style_button(btn, "default", true)
	btn.add_theme_color_override("font_color", IronTheme.MOSS_BRIGHT if text == "＋" else IronTheme.INK_SECONDARY)
	btn.pressed.connect(on_press)
	return btn


func _make_muster_box(leg: Dictionary) -> VBoxContainer:
	var lid := str(leg.id)
	var race := str(_state.race)
	var auto_on := bool(leg.get("autoReplenish", false))
	var goals: bool = auto_on and _goal_mode.get(lid, false)
	var box := VBoxContainer.new()
	box.name = "Muster_" + lid
	box.add_theme_constant_override("separation", 10)
	box.add_child(HSeparator.new())
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", 12)
	var auto := CheckBox.new()
	auto.name = "AutoReplenish"
	auto.text = "自动补员"
	auto.button_pressed = auto_on
	auto.tooltip_text = "每月初在国内按目标人数补充缺员。开启后可逐个兵种调整目标。"
	auto.toggled.connect(func(on: bool) -> void: action_requested.emit({"type":"SET_LEGION_AUTO_REPLENISH", "legionId":lid, "enabled":on}))
	top.add_child(auto)
	if auto_on:
		# 加减号同一时间只改一种数字，免得每行摆两组按钮
		var modes := HBoxContainer.new()
		modes.add_theme_constant_override("separation", 2)
		for mode: bool in [false, true]:
			var btn := Button.new()
			btn.name = "ModeGoal" if mode else "ModeCount"
			btn.text = "调整补员目标" if mode else "调整现有人数"
			IronTheme.style_button(btn, "selected" if goals == mode else "ghost", true)
			btn.pressed.connect(func() -> void:
				_goal_mode[lid] = mode
				_rebuild())
			modes.add_child(btn)
		top.add_child(modes)
	var step_text := "调整目标 ±1" if goals else "招募 +%d · 遣散 −1" % _batch_size
	var hint := IronTheme.make_label("%s　Ctrl ±5 · Shift ±10 · 同按%s" % [step_text, "设到上限" if goals else "招满"], 11, IronTheme.INK_BODY)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(hint)
	box.add_child(top)

	var locked: Array[String] = []
	var locked_techs: Dictionary = {}
	for category: String in GameConstants.UNIT_CATEGORIES:
		var shown: Array = []
		var total := 0
		for kind: String in GameConstants.UNIT_CATEGORIES[category]:
			var count := int(leg.units.get(kind, 0))
			if GameConstants.race_lacks_unit(race, kind) and count == 0: continue
			var lock := TurnEngine.unit_lock(_state, GameConstants.unit_def(kind, race))
			total += count
			if lock.is_empty() or count > 0: shown.append(kind)
			else:
				var need := TechEngine.missing_tech(_state, GameConstants.unit_def(kind, race))
				if need.is_empty(): locked.append("%s（%s）" % [_unit_display_name(kind), lock])
				else: locked_techs.get_or_add(need, []).append(_unit_display_name(kind))
		if shown.is_empty(): continue
		var open_key := lid + "|" + category
		var open: bool = _open_groups.get(open_key, total > 0 or category == "infantry")
		var group := VBoxContainer.new()
		group.add_theme_constant_override("separation", 2)
		group.add_child(_make_group_head(leg, category, total, open, open_key, goals))
		if open:
			var grid := GridContainer.new()
			grid.columns = 1 if _is_narrow else 2
			grid.add_theme_constant_override("h_separation", 20)
			grid.add_theme_constant_override("v_separation", 0)
			for kind: String in shown: grid.add_child(_make_unit_row(leg, kind, goals))
			# 补齐空格，只有一个兵种时各类的列也对齐
			if not _is_narrow and shown.size() == 1:
				var gap := Control.new()
				gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				grid.add_child(gap)
			group.add_child(grid)
		box.add_child(group)
	_add_locked_units(box, locked, locked_techs)
	return box


# 未解锁的兵种默认收成一行
func _add_locked_units(box: VBoxContainer, locked: Array[String], locked_techs: Dictionary) -> void:
	var total := locked.size()
	for tech in locked_techs: total += locked_techs[tech].size()
	if total == 0: return
	var toggle := Button.new()
	toggle.name = "LockedToggle"
	toggle.text = "%s 另有 %d 种兵种未解锁" % ["▼" if _show_locked_units else "▶", total]
	toggle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	IronTheme.style_button(toggle, "ghost", true)
	toggle.pressed.connect(func() -> void:
		_show_locked_units = not _show_locked_units
		_rebuild())
	box.add_child(toggle)
	if not _show_locked_units: return
	var links := GridContainer.new()
	links.name = "LockedTechs"
	links.columns = 1 if _is_narrow else 2
	links.add_theme_constant_override("h_separation", 20)
	links.add_theme_constant_override("v_separation", 0)
	for tech: String in locked_techs:
		var link := Button.new()
		link.name = "Tech_" + tech
		link.text = "%s：%s ›" % [TechEngine.tech_name(tech), "、".join(locked_techs[tech])]
		link.alignment = HORIZONTAL_ALIGNMENT_LEFT
		link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		link.clip_text = true
		link.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		link.tooltip_text = "研究「%s」后解锁，点击在科技树中查看" % TechEngine.tech_name(tech)
		IronTheme.style_button(link, "ghost", true)
		link.pressed.connect(func() -> void: tech_requested.emit(tech))
		links.add_child(link)
	box.add_child(links)
	if not locked.is_empty(): box.add_child(IronTheme.make_label("  " + "、".join(locked), 11, IronTheme.INK_MUTED, false, true))


func _make_group_head(leg: Dictionary, category: String, total: int, open: bool, open_key: String, goals: bool) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.name = "Group_" + category
	line.add_theme_constant_override("separation", 6)
	var fold := Button.new()
	fold.name = "Fold"
	fold.text = "%s %s  %d" % ["▼" if open else "▶", CATEGORY_LABELS[category], total]
	fold.alignment = HORIZONTAL_ALIGNMENT_LEFT
	IronTheme.style_button(fold, "ghost", true)
	fold.add_theme_color_override("font_color", IronTheme.BRONZE_BRIGHT)
	fold.add_theme_font_override("font", IronTheme.get_font(true))
	fold.pressed.connect(func() -> void:
		_open_groups[open_key] = not open
		_rebuild())
	line.add_child(fold)
	var rule := HSeparator.new()
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(rule)
	var race := str(_state.race)
	var current := TurnEngine.default_unit(_state, category)
	if current.is_empty() or goals: return line
	var pick := MenuButton.new()
	pick.name = "Default"
	pick.text = "默认 %s ▾" % _unit_display_name(current)
	pick.tooltip_text = "设定本类默认招募的兵种，右侧加号按它招募"
	IronTheme.style_button(pick, "ghost", true)
	var choices: Array = GameConstants.UNIT_CATEGORIES[category].filter(func(k): return TurnEngine.unit_lock(_state, GameConstants.unit_def(k, race)).is_empty())
	var popup := pick.get_popup()
	for kind: String in choices:
		var u := GameConstants.unit_def(kind, race)
		popup.add_radio_check_item("%s   攻 %d · 防 %d   每10人月耗 %s" % [_unit_display_name(kind), u.attack, u.defense, _upkeep_text(u, 10)])
		popup.set_item_checked(-1, kind == current)
	popup.index_pressed.connect(func(index: int) -> void: action_requested.emit({"type":"SET_DEFAULT_UNIT", "category":category, "unitType":choices[index]}))
	line.add_child(pick)
	line.add_child(_recruit_button(leg, current))
	return line


func _recruit_step() -> int:
	var step := _held_step()
	return _batch_size if step == 1 else (100000 if step < 0 else step)


func _recruit_button(leg: Dictionary, kind: String) -> Button:
	var u := GameConstants.unit_def(kind, str(_state.race))
	var issue := TurnEngine._recruit_issue(_state, leg, u, 1)
	return _step_button("＋", "Add", issue.is_empty(),
		func() -> String:
			if not issue.is_empty(): return issue
			var n := TurnEngine.max_recruit(_state, leg, u, _recruit_step())
			return "%s（按住 Ctrl 招 5 人，Shift 招 10 人，两键同按招满）\n%s" % [_unit_display_name(kind), _format_recruit_tooltip(n, u.recruitCost, ActionPreview.preview_recruit(_state, str(leg.id), kind, n))],
		func() -> void:
			var n := TurnEngine.max_recruit(_state, leg, u, _recruit_step())
			if n > 0: action_requested.emit({"type":"RECRUIT_UNITS", "legionId":str(leg.id), "unitType":kind, "count":n}))


# 减到只剩最后一人时停住，再点一次才解散整个军团
static func disband_amount(step: int, count: int, legion_size: int) -> int:
	var n := mini(10 if step < 0 else step, count)
	return legion_size - 1 if n >= legion_size and legion_size > 1 else n


# 一行只留名称、攻防、人数和加减号，定位、维护、克制与地形都在悬停提示里
func _make_unit_row(leg: Dictionary, kind: String, goals: bool) -> PanelContainer:
	var lid := str(leg.id)
	var u := GameConstants.unit_def(kind, str(_state.race))
	var lore: Dictionary = WorldLore.UNIT_LORE.get(kind, {})
	if kind == "griffin_rider": lore = lore.merged(WorldLore.RACE_AIR_UNIT_LORE.get(str(_state.race), {}), true)
	var count := int(leg.units.get(kind, 0))
	var lock := TurnEngine.unit_lock(_state, u)
	var row := PanelContainer.new()
	row.name = "Unit_" + kind
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_stylebox_override("panel", IronTheme.make_box(Color.TRANSPARENT, Color.TRANSPARENT, 4, 0, 8, 2))
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.tooltip_text = "定位：%s\n" % str(lore.get("role", "")) + _unit_detail_tooltip(kind, u) + ("\n特性：" + str(lore.trait) if lore.has("trait") else "")
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	row.add_child(line)
	var title := IronTheme.make_label(_unit_display_name(kind), 13, IronTheme.INK_PRIMARY if count > 0 else IronTheme.INK_SECONDARY, count > 0)
	title.custom_minimum_size = Vector2(84, 0)
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(title)
	var weak := roundi((1.0 - MilitaryEngine.gear_mult_of(_state.get("gear", {}), u)) * 100.0)
	var note := lock if not lock.is_empty() else "缺装备，战力 -%d%%" % weak if weak > 0 and count > 0 else "攻 %d  防 %d" % [u.attack, u.defense]
	var limit := MilitaryEngine.unit_limit(_state, u)
	if not limit.is_empty() and lock.is_empty():
		note = "全国 %d/%d · " % [limit.current, limit.cap] + note
	var note_label := IronTheme.make_label(note, 11, IronTheme.RUST_BRIGHT if weak > 0 and count > 0 and lock.is_empty() else IronTheme.INK_MUTED)
	note_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note_label.clip_text = true
	note_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(note_label)

	var goal := maxi(count, int(leg.get("autoReplenishTarget", {}).get(kind, 0))) if bool(leg.get("autoReplenish", false)) else count
	if goals:
		var room := MilitaryEngine.get_legion_capacity(leg, _state)
		for k in GameConstants.UNIT_TYPES: room -= maxi(int(leg.units[k]), int(leg.autoReplenishTarget.get(k, 0)))
		var send := func(next: int) -> void: action_requested.emit({"type":"SET_REPLENISH_TARGET", "legionId":lid, "unitType":kind, "count":next})
		line.add_child(_step_button("－", "GoalDown", goal > count, func() -> String: return "降低自动补员目标，最低为现有人数",
			func() -> void: send.call(count if _held_step() < 0 else maxi(count, goal - _held_step()))))
		line.add_child(_count_label("Goal", str(goal), IronTheme.STEEL_BRIGHT if goal > 0 else IronTheme.INK_MUTED))
		line.add_child(_step_button("＋", "GoalUp", lock.is_empty() and room > 0, func() -> String: return "提高自动补员目标，每月初在国内逐步补足" if room > 0 else "各兵种目标合计已达军团编制",
			func() -> void: send.call(goal + (room if _held_step() < 0 else mini(room, _held_step())))))
	else:
		var fresh := TurnEngine.refundable(_state, leg, kind)
		line.add_child(_step_button("－", "Remove", count > 0,
			func() -> String:
				var text := "遣散回归平民。"
				text += "本月新招的 %d 人可全额退款" % fresh if fresh > 0 else "老兵不退招募花费"
				return text + ("\n军团只剩最后一人，再减将解散军团" if int(leg.size) == 1 else ""),
			func() -> void:
				action_requested.emit({"type":"DISBAND_UNITS", "legionId":lid, "unitType":kind, "count":disband_amount(_held_step(), count, int(leg.size))})))
		line.add_child(_count_label("Count", "%d/%d" % [count, goal] if goal > count else str(count), IronTheme.BRONZE_BRIGHT if count > 0 else IronTheme.INK_MUTED))
		line.add_child(_recruit_button(leg, kind))
	# 换装列始终占位，各行的加减号才能上下对齐
	var refit: Control = _make_reequip_button(leg, u, count) if count > 0 and not goals else null
	if refit == null: refit = Control.new()
	refit.custom_minimum_size.x = 46
	line.add_child(refit)
	return row


func _count_label(node_name: String, value: String, color: Color) -> Label:
	var label := IronTheme.make_label(value, 14, color, true)
	label.name = node_name
	label.custom_minimum_size = Vector2(52, 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.add_theme_stylebox_override("normal", IronTheme.make_box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0, 10, 0))
	return label


# n 人每月的维护，例如「5金 3粮 0.2武器」
func _upkeep_text(u: Dictionary, n: int) -> String:
	var parts: Array[String] = []
	for row in [["金", u.upkeepGold], ["粮", u.upkeepFood], ["魔材", u.upkeepMagic]]:
		if float(row[1]) > 0.0: parts.append("%s%s" % [_short_number(float(row[1]) * n), row[0]])
	for k in u.get("upkeepGoods", {}):
		if float(u.upkeepGoods[k]) > 0.0: parts.append("%s%s" % [_short_number(float(u.upkeepGoods[k]) * n), GameConstants.GEAR_LABELS.get(k, k)])
	return " ".join(parts)


static func _short_number(value: float) -> String:
	return str(roundi(value)) if is_equal_approx(value, roundf(value)) else "%.1f" % value


# 换装菜单：列出可改编的新型号，每种可换 10 人或全部
func _make_reequip_button(leg: Dictionary, udef: Dictionary, count: int) -> MenuButton:
	var options := TurnEngine.reequip_options(_state, udef.type)
	if options.is_empty(): return null
	var btn := MenuButton.new()
	btn.name = "Reequip_" + str(udef.type)
	btn.text = "换装"
	btn.flat = false
	IronTheme.style_button(btn, "default", true)
	if bool(leg.get("isEmbarked", false)) or MilitaryEngine.get_supply_zone(leg, _state).zone != "domestic":
		btn.disabled = true
		btn.tooltip_text = "须在本国领地内换装"
		return btn
	btn.tooltip_text = "补交差价改编为新型号。军团当月不再行动，组织度 -%d（同月多次只扣一次）" % GameConstants.REEQUIP_ORG_COST
	var choices: Array = []
	var popup := btn.get_popup()
	for to_type: String in options:
		var price := TurnEngine.reequip_cost(udef, GameConstants.unit_def(to_type, str(_state.race)))
		var limit := MilitaryEngine.unit_limit(_state, GameConstants.unit_def(to_type, str(_state.race)))
		var room := mini(count, int(limit.get("free", count)))
		if room == 0:
			popup.add_item(_unit_display_name(to_type) + "（全国名额已满）")
			popup.set_item_disabled(-1, true)
			choices.append({})
			continue
		var sizes := [room] if room <= 10 else [10, room]
		for n: int in sizes:
			popup.add_item("%d 人 → %s（%s）" % [n, _unit_display_name(to_type), "无需补差价" if price.is_empty() else IronTheme.format_cost(price, float(n))])
			popup.set_item_disabled(-1, not IronTheme.can_afford(_state, price, float(n)))
			choices.append({"type":"REEQUIP_UNITS", "legionId":str(leg.id), "unitType":str(udef.type), "toType":to_type, "count":n})
	popup.index_pressed.connect(func(index: int) -> void: action_requested.emit(choices[index]))
	return btn


func _unit_detail_tooltip(utype: String, udef: Dictionary) -> String:
	var lines: Array[String] = []
	lines.append("攻 %d · 防 %d · 机动 %d" % [int(udef.attack), int(udef.defense), int(udef.mobility)])
	var limit := MilitaryEngine.unit_limit(_state, udef)
	if not limit.is_empty():
		lines.append("全国 %d/%d · 每座%s为本兵种提供 %s 个名额" % [limit.current, limit.cap, GameConstants.BUILDING_DEFS[udef.requiredBuilding].name, "/".join(MilitaryEngine.UNIT_CAPACITY.slice(1))])
	lines.append("每人招募：%s" % IronTheme.format_cost(udef.recruitCost))
	lines.append("每 100 人月耗：%s" % _upkeep_text(udef, 100))
	if udef.get("upkeepGoods", {}).values().any(func(v): return float(v) > 0.0):
		lines.append("装备供应不足时战力逐月下降，最多 -%d%%" % roundi(GameConstants.GEAR_MAX_PENALTY * 100.0))
	var tech := str(udef.get("requiredTech", ""))
	if not tech.is_empty(): lines.append("所需科技：%s%s" % [TechEngine.tech_name(tech), "" if TechEngine.has_tech(_state, tech) else "（未掌握）"])
	# 敌方种族不定，克制对象用通用名；自家兵种若另有本族名，先注明类别
	var common := WorldLore.unit_name(utype)
	if utype != "special" and common != _unit_display_name(utype): lines.push_front("类别：" + common)
	var counters: Array[String] = []
	for c in udef.get("counters", []):
		counters.append(WorldLore.unit_name(str(c)))
	var feared: Array[String] = []
	for c in udef.get("counteredBy", []):
		feared.append(WorldLore.unit_name(str(c)))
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
	pc.add_theme_stylebox_override("panel", IronTheme.make_box(Color.TRANSPARENT, Color.TRANSPARENT, 4, 0, 0, 2))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	vb.add_child(IronTheme.make_label(lbl, 10, IronTheme.INK_MUTED))
	vb.add_child(IronTheme.make_label(val, 13, col, true))
	pc.add_child(vb)
	return pc
