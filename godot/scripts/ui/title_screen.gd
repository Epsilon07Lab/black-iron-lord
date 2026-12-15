class_name TitleScreen
extends Control

# ============================================================================
# 《黑铁领主》V0.3.0 开局标题界面
# - 4 族卡片选择（点击同步默认庄园/领主/继承人名）
# - 领地/领主/继承人/随机种子配置
# - 右侧本地存档列表与一键续玩
# ============================================================================

signal start_game_requested(config: Dictionary)
signal load_save_requested(slot_id: String)
signal delete_save_requested(slot_id: String)
signal open_ai_settings_requested()

const RACE_ORDER: Array[String] = ["human", "elf", "giant", "undead"]

var _selected_race: String = "human"
var _manor_edited: bool = false
var _lord_edited: bool = false
var _heir_edited: bool = false
var _saves: Array = []

var _race_cards: Dictionary = {}
var _manor_input: LineEdit
var _lord_input: LineEdit
var _seed_input: LineEdit
var _heir_check: CheckBox
var _heir_input: LineEdit
var _saves_count_lbl: Label
var _saves_list_box: VBoxContainer


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	_build_ui()
	_select_race("human")
	_rebuild_saves_list()


func _build_ui() -> void:
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_DESK, IronTheme.BORDER_SUBTLE, 0, 0, 0, 0))
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	margin.add_child(root)

	# 顶部品牌栏
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BRONZE_BORDER, 6, 1, 16, 12))
	root.add_child(banner)

	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 12)
	banner.add_child(bh)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	title_col.add_child(IronTheme.make_label("黑铁领主", 24, IronTheme.BRONZE_BRIGHT, true))
	title_col.add_child(IronTheme.make_label("第四纪元 1952 · 蜂窝六边形双大陆推演 · 五阶段爵位晋升与完整帝国统治", 12, IronTheme.INK_SECONDARY))
	bh.add_child(title_col)

	var btn_ai := Button.new()
	btn_ai.text = "AI 史官设置"
	IronTheme.style_button(btn_ai, "default", false)
	btn_ai.pressed.connect(func() -> void: open_ai_settings_requested.emit())
	bh.add_child(btn_ai)

	# 主双栏工作区
	var workspace := HBoxContainer.new()
	workspace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace.add_theme_constant_override("separation", 16)
	root.add_child(workspace)

	# 左侧开局配置区
	var setup_panel := PanelContainer.new()
	setup_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	setup_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	setup_panel.size_flags_stretch_ratio = 1.65
	setup_panel.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER_STRONG, 6, 1, 14, 12))
	workspace.add_child(setup_panel)

	var setup_scroll := ScrollContainer.new()
	setup_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	setup_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	setup_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	setup_panel.add_child(setup_scroll)

	var setup_v := VBoxContainer.new()
	setup_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	setup_v.add_theme_constant_override("separation", 12)
	setup_scroll.add_child(setup_v)

	var sh := HBoxContainer.new()
	var sh_title := IronTheme.make_label("择族启封 · 奠定领主基业", 16, IronTheme.INK_PRIMARY, true)
	sh_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(sh_title)
	sh.add_child(IronTheme.make_label("1 回合 = 1 个月 · 庄园与附庸村庄双区块起步", 11, IronTheme.INK_MUTED))
	setup_v.add_child(sh)

	# 四大种族卡片网格
	var race_grid := GridContainer.new()
	race_grid.columns = 2
	race_grid.add_theme_constant_override("h_separation", 10)
	race_grid.add_theme_constant_override("v_separation", 10)
	setup_v.add_child(race_grid)

	for race_id in RACE_ORDER:
		var lore: Dictionary = WorldLore.RACE_LORE.get(race_id, {})
		var card := _make_race_card(race_id, lore)
		_race_cards[race_id] = card
		race_grid.add_child(card)

	setup_v.add_child(HSeparator.new())

	# 表单输入网格
	var form_grid := GridContainer.new()
	form_grid.columns = 3
	form_grid.add_theme_constant_override("h_separation", 10)
	form_grid.add_theme_constant_override("v_separation", 6)
	setup_v.add_child(form_grid)

	# 领地名号
	var f1 := VBoxContainer.new()
	f1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f1.add_child(IronTheme.make_label("领地名号", 12, IronTheme.INK_SECONDARY))
	_manor_input = LineEdit.new()
	_manor_input.max_length = 28
	_manor_input.text_changed.connect(func(_t: String) -> void: _manor_edited = true)
	f1.add_child(_manor_input)
	form_grid.add_child(f1)

	# 初代领主名讳
	var f2 := VBoxContainer.new()
	f2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f2.add_child(IronTheme.make_label("初代领主名讳", 12, IronTheme.INK_SECONDARY))
	_lord_input = LineEdit.new()
	_lord_input.max_length = 24
	_lord_input.text_changed.connect(func(_t: String) -> void: _lord_edited = true)
	f2.add_child(_lord_input)
	form_grid.add_child(f2)

	# 世界种子
	var f3 := VBoxContainer.new()
	f3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f3.add_child(IronTheme.make_label("世界种子（留空随机）", 12, IronTheme.INK_SECONDARY))
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 4)
	_seed_input = LineEdit.new()
	_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_input.placeholder_text = "例如 195203"
	_seed_input.max_length = 12
	seed_row.add_child(_seed_input)
	var btn_rand := Button.new()
	btn_rand.text = "随机"
	IronTheme.style_button(btn_rand, "default", true)
	btn_rand.pressed.connect(func() -> void:
		_seed_input.text = str((Time.get_ticks_msec() * 1103515245 + 12345) & 0x7fffffff)
	)
	seed_row.add_child(btn_rand)
	f3.add_child(seed_row)
	form_grid.add_child(f3)

	# 继承人配置行
	var heir_row := HBoxContainer.new()
	heir_row.add_theme_constant_override("separation", 10)
	_heir_check = CheckBox.new()
	_heir_check.text = "开局预册封合法继承人（防刺杀断嗣）"
	_heir_check.button_pressed = true
	_heir_check.toggled.connect(func(pressed: bool) -> void:
		_heir_input.editable = pressed
		_heir_input.visible = pressed
	)
	heir_row.add_child(_heir_check)

	_heir_input = LineEdit.new()
	_heir_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heir_input.max_length = 24
	_heir_input.text_changed.connect(func(_t: String) -> void: _heir_edited = true)
	heir_row.add_child(_heir_input)
	setup_v.add_child(heir_row)

	# 启程按钮栏
	var launch_row := HBoxContainer.new()
	launch_row.add_theme_constant_override("separation", 10)
	var hint := IronTheme.make_label("起于庄园领主，历经地方领主、大公、国王直至加冕称帝，统御双大陆秩序", 12, IronTheme.INK_SECONDARY, false, true)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	launch_row.add_child(hint)

	var btn_start := Button.new()
	btn_start.text = "颁布建领敕令 · 1952年3月启程 ▶"
	IronTheme.style_button(btn_start, "primary", false)
	btn_start.custom_minimum_size = Vector2(240, 38)
	btn_start.pressed.connect(_on_start_pressed)
	launch_row.add_child(btn_start)
	setup_v.add_child(launch_row)

	# 右侧存档面板
	var saves_panel := PanelContainer.new()
	saves_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	saves_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	saves_panel.size_flags_stretch_ratio = 1.0
	saves_panel.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER_STRONG, 6, 1, 14, 12))
	workspace.add_child(saves_panel)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 10)
	saves_panel.add_child(sv)

	var s_head := HBoxContainer.new()
	var s_title := IronTheme.make_label("本地历史档案", 16, IronTheme.INK_PRIMARY, true)
	s_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_head.add_child(s_title)
	_saves_count_lbl = IronTheme.make_label("0 / 5 槽", 12, IronTheme.INK_MUTED)
	s_head.add_child(_saves_count_lbl)
	sv.add_child(s_head)

	sv.add_child(HSeparator.new())

	var s_scroll := ScrollContainer.new()
	s_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sv.add_child(s_scroll)

	_saves_list_box = VBoxContainer.new()
	_saves_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_saves_list_box.add_theme_constant_override("separation", 8)
	s_scroll.add_child(_saves_list_box)


func _make_race_card(race_id: String, lore: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_select_race(race_id)
	)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vb)

	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_lbl := IronTheme.make_label(str(lore.get("name", race_id)), 15, IronTheme.INK_PRIMARY, true)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_lbl)
	head.add_child(IronTheme.make_badge("特兵：%s" % str(lore.get("specialUnitName", "")), "arcane"))
	vb.add_child(head)

	vb.add_child(IronTheme.make_label(str(lore.get("subtitle", "")), 11, IronTheme.BRONZE_BRIGHT, false, true))
	vb.add_child(IronTheme.make_label(str(lore.get("summary", "")), 11, IronTheme.INK_SECONDARY, false, true))

	var traits := HFlowContainer.new()
	traits.add_theme_constant_override("h_separation", 4)
	traits.add_theme_constant_override("v_separation", 4)
	traits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var strengths: Array = lore.get("strengths", [])
	for i in range(mini(strengths.size(), 2)):
		traits.add_child(IronTheme.make_badge(str(strengths[i]), "moss"))
	var weaknesses: Array = lore.get("weaknesses", [])
	if weaknesses.size() > 0:
		traits.add_child(IronTheme.make_badge(str(weaknesses[0]), "rust"))
	vb.add_child(traits)

	return card


func _select_race(race_id: String) -> void:
	_selected_race = race_id
	for rid in _race_cards.keys():
		var card: PanelContainer = _race_cards[rid]
		var is_sel: bool = str(rid) == _selected_race
		var bg := IronTheme.BG_PARCHMENT if is_sel else IronTheme.BG_INSET
		var bd := IronTheme.BRONZE_BRIGHT if is_sel else IronTheme.BORDER_STRONG
		card.add_theme_stylebox_override("panel", IronTheme.make_box(bg, bd, 5, 2 if is_sel else 1, 10, 8))

	var lore: Dictionary = WorldLore.RACE_LORE.get(race_id, {})
	if not _manor_edited:
		_manor_input.text = str(lore.get("defaultManor", "灰杉庄园"))
	_manor_input.placeholder_text = str(lore.get("defaultManor", "灰杉庄园"))
	if not _lord_edited:
		_lord_input.text = str(lore.get("defaultLord", "阿德里安"))
	_lord_input.placeholder_text = str(lore.get("defaultLord", "阿德里安"))
	if not _heir_edited:
		_heir_input.text = str(lore.get("defaultHeir", "埃德蒙"))
	_heir_input.placeholder_text = str(lore.get("defaultHeir", "埃德蒙"))


func _on_start_pressed() -> void:
	var lore: Dictionary = WorldLore.RACE_LORE.get(_selected_race, {})
	var manor := _manor_input.text.strip_edges()
	if manor.is_empty():
		manor = str(lore.get("defaultManor", "灰杉庄园"))
	var lord := _lord_input.text.strip_edges()
	if lord.is_empty():
		lord = str(lore.get("defaultLord", "阿德里安"))
	var reg_heir := _heir_check.button_pressed
	var heir := _heir_input.text.strip_edges()
	if reg_heir and heir.is_empty():
		heir = str(lore.get("defaultHeir", "埃德蒙"))

	var seed_text := _seed_input.text.strip_edges()
	var seed_val := 0
	if not seed_text.is_empty() and seed_text.is_valid_int():
		seed_val = int(seed_text) & 0x7fffffff
	else:
		seed_val = (int(Time.get_unix_time_from_system()) ^ int(Time.get_ticks_usec())) & 0x7fffffff
	if seed_val <= 0:
		seed_val = 195203

	start_game_requested.emit({
		"race": _selected_race,
		"manorName": manor,
		"lordName": lord,
		"registerHeir": reg_heir,
		"heirName": heir if reg_heir else "",
		"seed": seed_val,
	})


func set_saves(saves: Array) -> void:
	_saves = saves
	_rebuild_saves_list()


func _rebuild_saves_list() -> void:
	if _saves_list_box == null:
		return
	IronTheme.clear_children(_saves_list_box)
	_saves_count_lbl.text = "%d / 5 槽" % _saves.size()

	if _saves.is_empty():
		var empty := PanelContainer.new()
		empty.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 5, 1, 14, 16))
		var ev := VBoxContainer.new()
		ev.add_theme_constant_override("separation", 6)
		ev.add_child(IronTheme.make_label("案头尚无存卷。", 13, IronTheme.INK_PRIMARY, true))
		ev.add_child(IronTheme.make_label("请在左侧择族建领，于第四纪元 1952 年初春展开大战略征途。", 12, IronTheme.INK_SECONDARY, false, true))
		empty.add_child(ev)
		_saves_list_box.add_child(empty)
		return

	# 快速继续最近档案按钮
	var latest: Dictionary = _saves[0]
	var latest_slot := str(latest.get("slotId", "autosave"))
	var btn_cont := Button.new()
	btn_cont.text = "继续最近档案：%s（第 %d 月）" % [str(latest.get("manorName", "")), int(latest.get("turn", 1))]
	IronTheme.style_button(btn_cont, "primary", false)
	btn_cont.pressed.connect(func() -> void: load_save_requested.emit(latest_slot))
	_saves_list_box.add_child(btn_cont)

	for slot_var in _saves:
		var slot: Dictionary = slot_var
		var slot_id := str(slot.get("slotId", ""))
		var month_num := int(slot.get("month", 3))
		var season_key := GameConstants.get_season_by_month(clampi(month_num, 1, 12))
		var race_key := str(slot.get("race", "human"))
		var stage_key := str(slot.get("stage", "manor_lord"))
		var stage_title := str((WorldLore.STAGE_LORE.get(stage_key, {}) as Dictionary).get("title", stage_key))
		var race_name := str((WorldLore.RACE_LORE.get(race_key, {}) as Dictionary).get("name", race_key))
		var season_lbl := str(WorldLore.SEASON_LABELS.get(season_key, season_key))

		var row_card := PanelContainer.new()
		row_card.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER_STRONG, 5, 1, 10, 8))
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 8)
		row_card.add_child(rh)

		var meta := VBoxContainer.new()
		meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta.add_theme_constant_override("separation", 4)

		var title_line := HFlowContainer.new()
		title_line.add_theme_constant_override("h_separation", 5)
		title_line.add_child(IronTheme.make_label(str(slot.get("manorName", "")), 13, IronTheme.INK_PRIMARY, true))
		title_line.add_child(IronTheme.make_badge(IronTheme.slot_display_name(slot_id, false), "bronze"))
		title_line.add_child(IronTheme.make_badge(stage_title, "steel"))
		meta.add_child(title_line)

		meta.add_child(IronTheme.make_label(
			"%s · %s · 第四纪元 %d年%d月（%s · 第 %d 月）" % [
				race_name,
				str(slot.get("lordName", "")),
				int(slot.get("year", 1952)),
				month_num,
				season_lbl,
				int(slot.get("turn", 1)),
			],
			11,
			IronTheme.INK_SECONDARY,
			false,
			true
		))
		meta.add_child(IronTheme.make_label(
			"保存于 %s" % IronTheme.format_timestamp_ms(int(slot.get("updatedAt", 0))),
			10,
			IronTheme.INK_MUTED
		))
		rh.add_child(meta)

		var acts := VBoxContainer.new()
		acts.add_theme_constant_override("separation", 4)
		var btn_load := Button.new()
		btn_load.text = "读取"
		IronTheme.style_button(btn_load, "primary", true)
		btn_load.pressed.connect(func() -> void: load_save_requested.emit(slot_id))
		acts.add_child(btn_load)

		var btn_del := Button.new()
		btn_del.text = "删除"
		IronTheme.style_button(btn_del, "danger", true)
		btn_del.pressed.connect(func() -> void: delete_save_requested.emit(slot_id))
		acts.add_child(btn_del)
		rh.add_child(acts)

		_saves_list_box.add_child(row_card)
