class_name TitleScreen
extends Control

# ============================================================================
# 《黑铁领主》V0.3.1 开局标题界面
# - 4 族卡片选择（点击同步默认庄园/领主/继承人名）
# - 领地/领主/继承人/随机种子配置
# - 独立历史档案页与一键续玩
# ============================================================================

signal start_game_requested(config: Dictionary)
signal load_save_requested(slot_id: String)
signal delete_save_requested(slot_id: String)
signal open_ai_settings_requested()

const RACE_ORDER: Array[String] = ["human", "elf", "giant", "undead"]
const OPENING_REFERENCE_SIZE := Vector2(1200.0, 918.0)
const OPENING_NATIVE_LAYOUT := preload("res://scripts/ui/opening_native_layout.gd")

var _selected_race: String = "human"
var _selected_world_size: String = "medium"
var _world_size_buttons: Dictionary = {}
var _world_size_desc: Label
var _opening_preview: Label
var _opening_map: OpeningMap
var _preview_timer: Timer
var _ai_cap: SpinBox
var _difficulty: OptionButton
var _difficulty_scaling: OptionButton
var _difficulty_note: Label
var _npc_tolerance: OptionButton
var _npc_expansion: OptionButton
var _start_button: Button
var _launch_hint: Label
var _seed_rng := RandomNumberGenerator.new()
var _blank_seed := 0
var _cap_changed := false
var _updating_cap := false

const DIFFICULTY_IDS := ["story", "standard", "hard", "very_hard", "extreme"]
const NPC_LEVEL_IDS := ["low", "standard", "high"]
const DIFFICULTY_LABELS := ["故事", "标准", "困难", "严酷", "极限"]
const DIFFICULTY_RATES := [80, 100, 125, 150, 175]
const SCALING_IDS := ["none", "mid", "late"]
var _manor_edited: bool = false
var _lord_edited: bool = false
var _heir_edited: bool = false
var _rebuild_pending := false
var _saves: Array = []
var _saves_page: int = 0

var _race_cards: Dictionary = {}
var _manor_input: LineEdit
var _lord_input: LineEdit
var _seed_input: LineEdit
var _heir_check: CheckBox
var _heir_input: LineEdit
var _tutorial_check: CheckBox
var _tutorial_default: bool = true
var _saves_count_lbl: Label
var _saves_list_box: VBoxContainer
# 看海与建领共用开局页；这里登记只在建领时出现的控件
var _observing := false
var _lord_only: Array[Control] = []
var _setup_title: Label
var _preview_title: Label



signal open_mods_requested()

var _menu := Control.new()
var _hall := MarginContainer.new()
var _setup_panel := PanelContainer.new()
var _setup_scroll: ScrollContainer
var _opening_ui_scale := 1.0
var _footer: HBoxContainer
var _opening_layout_applied := 0.0
var _opening_font_delta := -999
var _archives := PanelContainer.new()
var _heading := IronTheme.make_label("择族启封",22,IronTheme.BRONZE_BRIGHT,true)
var _recent := IronTheme.make_label("", 12, IronTheme.INK_SECONDARY)
var _transition: Tween
var _history := IronTheme.make_label("",13,IronTheme.INK_SECONDARY,false,true)

class OpeningMap extends Control:
	const PALETTE := {
		"ocean": Color("#305b78"), "plains": Color("#718954"), "forest": Color("#315940"),
		"farmland": Color("#a28c4e"), "hills": Color("#89745f"), "mountain": Color("#8798ae"),
		"basin": Color("#527a6a"), "tundra": Color("#9eb6bd"), "swamp": Color("#49656d"),
		"desert": Color("#a57d50"), "urban": Color("#997572"),
	}
	const HEX_SCALE_X := 1.7320508075688772
	const CROWN := Color("#ffdc8b")
	const UNKNOWN := Color("#182029")
	var tiles: Array = []
	var spawn := Vector2i.ZERO

	func _init() -> void:
		custom_minimum_size = Vector2(196, 128)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_PASS

	func show_preview(preview: Dictionary) -> void:
		tiles = preview.get("previewTiles", [])
		spawn = Vector2i(int(preview.get("startQ", 0)), int(preview.get("startR", 0)))
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

	func _draw() -> void:
		var bounds := Rect2(Vector2.ZERO, size)
		draw_rect(bounds, Color("#10151b"))
		draw_rect(bounds.grow(-0.5), Color("#504636"), false, 1.0)
		if tiles.is_empty():
			return
		var radius := minf((size.y - 8.0) / 11.0, (size.x - 8.0) / (7.0 * HEX_SCALE_X))
		var origin := size * 0.5
		for tile: Dictionary in tiles:
			var q := int(tile.get("q", 0)) - spawn.x
			var r := int(tile.get("r", 0)) - spawn.y
			var center := origin + radius * Vector2(HEX_SCALE_X * (float(q) + float(r) * 0.5), 1.5 * float(r))
			var known := bool(tile.get("known", false))
			var terrain := str(tile.get("terrain", "")) if known else ""
			var fill: Color = PALETTE.get(terrain, UNKNOWN)
			var corners := PackedVector2Array()
			for index in range(6):
				var theta := PI / 6.0 + float(index) * PI / 3.0
				corners.append(center + Vector2.from_angle(theta) * (radius - 0.8))
			draw_colored_polygon(corners, fill)
			corners.append(corners[0])
			var start := known and bool(tile.get("isStart", false))
			var owned := known and bool(tile.get("isPlayer", false))
			draw_polyline(corners, CROWN if start or owned else Color("#3e4a51"), 2.0 if start else 1.0, true)
			if start:
				var roof := PackedVector2Array([center + Vector2(-4, 0), center + Vector2(0, -4), center + Vector2(4, 0)])
				draw_colored_polygon(roof, CROWN)
				draw_rect(Rect2(center + Vector2(-3, 0), Vector2(6, 4)), CROWN)
			elif known and terrain == "ocean":
				draw_line(center + Vector2(-3, 0), center + Vector2(3, 0), Color("#91c1da"), 1.0, true)
			elif known and terrain == "mountain":
				draw_polyline(PackedVector2Array([center + Vector2(-3, 2), center + Vector2(0, -3), center + Vector2(3, 2)]), Color("#e3eff8"), 1.0, true)


class Chart extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(w,0),size,Vector2(0,h)]),
			PackedColorArray([Color("#182029"),Color("#283238"),Color("#251913"),Color("#090d11")]))
		var ink := Color(0.87,0.74,0.49,0.065)
		var hex := PackedVector2Array()
		for i in 7:
			hex.append(Vector2.UP.rotated(i*PI/3)*36)
		for row in range(-1, ceili(h/54)+1):
			for col in range(ceili(w/62.354)+1):
				draw_set_transform(Vector2((col+0.5*(row&1))*62.354,row*54))
				draw_polyline(hex,Color(ink,0.029),1,true)
		draw_set_transform(Vector2.ZERO)
		var center := size*Vector2(0.72,0.49)
		for i in range(-8,9):
			draw_line(center,center+Vector2.RIGHT.rotated(i*PI/8)*w,ink,1,true)
			draw_arc(center+Vector2(0,h*(2+i*0.14)),h*2,PI,TAU,160,ink,1,true)
		# 刻绘海岸等高线
		var noise := FastNoiseLite.new()
		noise.frequency = 0.008
		for origin in [Vector2(w*0.48,-60),Vector2(w+65,h*0.71),Vector2(w*0.38,h+110)]:
			for band in 7:
				var coast := PackedVector2Array()
				for i in 721:
					var ray := Vector2.UP.rotated(TAU*i/720)
					var point: Vector2 = origin + ray*200
					coast.append(origin+ray*(235+band*7+noise.get_noise_2dv(point)*98))
				draw_polyline(coast,Color(ink,0.16 if band==0 else 0.05),1,true)
		draw_rect(Rect2(Vector2(18,18),size-Vector2(36,36)),IronTheme.BRONZE_SUBTLE,false)
		for corner in [Vector2(18,18),Vector2(w-18,18),size-Vector2(18,18),Vector2(18,h-18)]:
			draw_set_transform(corner,PI/4)
			draw_rect(Rect2(-4,-4,8,8),IronTheme.BRONZE_DIM)

class Embers extends Control:
	var t := 0.0
	var elapsed := 0.0
	var glow := GradientTexture2D.new()

	func _init() -> void:
		glow.gradient = Gradient.new()
		glow.gradient.offsets = PackedFloat32Array([0,0.38,1])
		glow.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0.38),Color(1,1,1,0)])
		glow.fill = GradientTexture2D.FILL_RADIAL
		glow.fill_from = Vector2(0.5,0.5)
		glow.fill_to = Vector2(1,0.5)
		glow.width = 256
		glow.height = 256

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		elapsed += delta
		if elapsed >= 0.033:
			t += elapsed
			elapsed = 0
			queue_redraw()

	func _draw() -> void:
		var c := size*Vector2(0.72,0.53)
		var r := minf(size.x*0.36,size.y*0.6)
		draw_texture_rect(glow,Rect2(c-Vector2.ONE*r,Vector2.ONE*2*r),false,Color(1,0.52,0.14,0.24+0.045*sin(t*0.85)))
		draw_texture_rect(glow,Rect2(size*Vector2(0.28,0.68),size*Vector2(0.85,0.74)),false,Color(1,0.32,0.06,0.28+0.04*sin(t)))
		for i in 96:
			var age := fmod(i*0.618+t*(0.025+0.003*(i%7)),1)
			var pos := Vector2(size.x*fmod(i*0.347,1)+14*sin(i+t*0.46),size.y*(1-age))
			var light := Color(1,0.69,0.27,sin(PI*age)*(0.48+0.32*sin(i+t)))
			draw_texture_rect(glow,Rect2(pos-Vector2(7,7),Vector2(14,14)),false,Color(light,light.a*0.4))
			draw_circle(pos,0.6+0.35*(i%4),light,true,-1,true)

class Seal extends Control:
	const GOLD := Color("#e6be78")
	const EDGE := Color("#966638")
	const IRON := Color("#10171d")

	func _facet(points: Array, fill: Color, rim := Color.TRANSPARENT) -> void:
		var path := PackedVector2Array()
		for i in range(0,points.size(),2):
			path.append(Vector2(points[i],points[i+1]))
		draw_colored_polygon(path,fill)
		if rim.a > 0:
			path.append(path[0])
			draw_polyline(path,rim,1.4,true)

	func _draw() -> void:
		var unit := minf(size.x,size.y)/600
		if unit <= 0:
			return
		var c := size/2
		draw_set_transform(c,0,Vector2.ONE*unit)
		for r in [209,215,239,263,266]:
			draw_arc(Vector2.ZERO,r,0,TAU,240,Color(GOLD,0.48 if r==263 else 0.26),1,true)
		for i in 120:
			var d := Vector2.UP.rotated(i*TAU/120)
			draw_line(d*243,d*(260 if i%5==0 else 249),Color(GOLD,0.62),2 if i%5==0 else 1,true)
		for i in 6:
			draw_set_transform(c,i*PI/3,Vector2.ONE*unit)
			_facet([0,-298,9,-258,0,-230,-9,-258],IRON,GOLD)
			_facet([0,-298,9,-258,0,-248],GOLD)
			draw_line(Vector2(0,-229),Vector2(199,-114),GOLD,2,true)
			draw_line(Vector2(0,-220),Vector2(191,-110),EDGE,3,true)
			draw_circle(Vector2(0,-258),3,GOLD)
		draw_set_transform(c,0,Vector2.ONE*unit)
		_facet([0,-212,184,-106,184,106,0,212,-184,106,-184,-106],Color("#131b20"),EDGE)
		for i in 60:
			var ray := Vector2.UP.rotated(i*TAU/60)
			draw_line(ray*94,ray*178,Color(GOLD,0.12),1,true)
		# 左右镜像锻面，冠尖、冠箍、铆钉和琥珀印玺
		for side in [-1,1]:
			draw_set_transform(c,0,Vector2(side,1)*unit)
			var steel := Color("#59616a") if side<0 else Color("#34393b")
			_facet([0,184,0,135,142,72,103,124],IRON,EDGE)
			_facet([0,176,0,158,92,124],EDGE)
			_facet([24,15,76,-121,98,-10],IRON,EDGE)
			_facet([76,-121,74,-10,46,-25],steel)
			_facet([0,-161,62,-8,151,-84,112,58,0,84],IRON,GOLD)
			_facet([0,-161,62,-8,29,18,0,-44],steel)
			_facet([0,-161,13,-100,0,-58],GOLD)
			_facet([151,-84,112,58,83,33],steel)
			_facet([151,-84,66,14,99,-12],EDGE)
			_facet([0,18,118,-4,108,69,0,106],IRON,GOLD)
			_facet([0,18,118,-4,116,6,0,36],GOLD if side<0 else EDGE)
			_facet([0,86,109,56,108,69,0,106],EDGE,GOLD)
			for j in 3:
				var p := Vector2(45+j*23,47-j*5)
				draw_circle(p,6,EDGE)
				draw_circle(p-Vector2(1,2),3,GOLD)
			_facet([0,-37,37,54,0,127],IRON,GOLD)
			_facet([0,-14,24,54,0,98],Color("#f08c36") if side<0 else Color("#983711"),EDGE)
			_facet([0,27,24,54,0,64],Color("#ffdc81") if side<0 else Color("#ffae44"))


func _open_setup(observing: bool) -> void:
	_observing = observing
	for control in _lord_only:
		control.visible = not observing
	_setup_title.text = "看海 · 旁观列国兴衰" if observing else "择族启封 · 奠定领主基业"
	_preview_title.text = "世界与势力规则" if observing else "开局预览与势力规则"
	_start_button.text = "开始看海 ▶" if observing else "颁布建领敕令 · 1952年3月启程 ▶"
	_setup_scroll.scroll_vertical = 0
	_switch_page(true)


func _switch_page(hall: bool, archives := false) -> void:
	_setup_panel.visible = not archives
	_archives.visible = archives
	_heading.text = "继续游戏  /  历史档案" if archives else ("看海" if _observing else "择族启封")
	_layout_hall_width()
	if _transition:
		_transition.kill()
	var page := _hall if hall else _menu
	_hall.visible = hall
	_menu.visible = not hall
	if hall and not archives:
		if _seed_input.text.strip_edges().is_empty():
			_roll_opening_seed()
		_schedule_opening_preview()
	page.modulate.a = 0
	_transition = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_transition.tween_property(page,"modulate:a",1.0,0.32)

func get_opening_ui_scale() -> float:
	return _opening_ui_scale


# 开场表单按窗口贴合，倍率与局内不同，由本页自行缩放。
func native_subtrees() -> Array[Control]:
	return [_hall]


func _layout_hall_width() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	var logical_size := Vector2.ZERO
	if _archives.visible:
		# 档案页跟随全局界面倍率。
		_opening_ui_scale = IronTheme.ui_scale
		logical_size = Vector2(minf(size.x * 0.72, 1040.0 * _opening_ui_scale), size.y) / _opening_ui_scale
	else:
		# Fit the complete form, not just its width. A large window gets uniformly
		# larger typography, buttons and painted preview; a short window scrolls
		# within the form instead of indefinitely shrinking its text.
		var available := Vector2(size.x * 0.86, size.y - maxf(size.y - OPENING_REFERENCE_SIZE.y, 0.0) * 0.12)
		_opening_ui_scale = maxf(IronTheme.ui_scale, minf(available.x / OPENING_REFERENCE_SIZE.x, available.y / OPENING_REFERENCE_SIZE.y))
		logical_size = (available / _opening_ui_scale).min(OPENING_REFERENCE_SIZE)
	# Use real integer sizes for type, spacing and controls, without a drawing transform.
	_apply_native_opening_layout()
	_hall.size = (logical_size * _opening_ui_scale).round()
	_hall.position = ((size - _hall.size) * 0.5).round()


func _apply_native_opening_layout() -> void:
	# Limit style/cache churn while someone drags the window edge.
	var factor := maxf(0.9, floorf(_opening_ui_scale * 100.0 + 0.001) * 0.01)
	var font_delta := IronTheme.get_font_size_delta()
	if is_equal_approx(factor, _opening_layout_applied) and font_delta == _opening_font_delta:
		return
	_opening_layout_applied = factor
	_opening_font_delta = font_delta
	_hall.theme = OPENING_NATIVE_LAYOUT.theme_at(factor)
	OPENING_NATIVE_LAYOUT.apply_tree(_hall, factor)


func refresh_opening_fonts() -> void:
	_layout_footer()
	_reapply_hall()


func _layout_footer() -> void:
	_footer.offset_left = IronTheme.px(44)
	_footer.offset_right = -IronTheme.px(44)
	_footer.offset_top = -IronTheme.px(78)
	_footer.offset_bottom = -IronTheme.px(38)


# 表单内容重建后，从基准值重新套用当前倍率。
func _reapply_hall() -> void:
	_opening_layout_applied = 0.0
	_layout_hall_width()


func show_menu() -> void:
	_switch_page(false)

func _unhandled_input(event: InputEvent) -> void:
	if _hall.is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		show_menu()
		get_viewport().set_input_as_handled()

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	_seed_rng.randomize()
	_build_ui()
	_layout_hall_width()
	resized.connect(_layout_hall_width)
	_select_race("human")
	set_saves(_saves)


func _build_ui() -> void:
	var app_ver := str(ProjectSettings.get_setting("application/config/version", ""))
	var chart := Chart.new()
	chart.set_anchors_preset(PRESET_FULL_RECT)
	add_child(chart)
	_menu.set_anchors_preset(PRESET_FULL_RECT)
	add_child(_menu)
	var sparks := Embers.new()
	sparks.set_anchors_preset(PRESET_FULL_RECT)
	_menu.add_child(sparks)
	var seal := Seal.new()
	seal.anchor_left = 0.49
	seal.anchor_right = 0.95
	seal.anchor_top = 0.08
	seal.anchor_bottom = 0.90
	_menu.add_child(seal)

	var center := CenterContainer.new()
	center.anchor_right = 0.52
	center.anchor_bottom = 0.95
	_menu.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",14)
	center.add_child(col)
	var title := IronTheme.make_label("黑 铁 领 主",72,Color("#f6e3ba"),true)
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["STZhongsong","SimSun","Songti SC","Noto Serif CJK SC"])
	serif.font_weight = 700
	title.add_theme_font_override("font",serif)
	title.add_theme_color_override("font_shadow_color",Color("#633e21"))
	title.add_theme_constant_override("shadow_offset_y",3)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var sub := IronTheme.make_label("BLACK IRON LORD · 第四纪元 1952",16,IronTheme.BRONZE_BRIGHT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	var rule := HBoxContainer.new()
	rule.add_theme_constant_override("separation",14)
	for i in 2:
		var line := ColorRect.new()
		line.color = IronTheme.BRONZE_DIM
		line.custom_minimum_size.y = 1
		line.size_flags_vertical = SIZE_SHRINK_CENTER
		line.size_flags_horizontal = SIZE_EXPAND_FILL
		rule.add_child(line)
		if i == 0:
			rule.add_child(IronTheme.make_badge("  V%s  " % app_ver, "bronze"))
	col.add_child(rule)
	col.add_child(Control.new())
	col.add_child(IronTheme.ForgedButton.new("开始游戏",_open_setup.bind(false),true))
	var resume := VBoxContainer.new()
	resume.add_theme_constant_override("separation",7)
	col.add_child(resume)
	resume.add_child(IronTheme.ForgedButton.new("继续游戏",_switch_page.bind(true,true)))
	_recent.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_recent.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	resume.add_child(_recent)
	var observe := IronTheme.ForgedButton.new("看海",_open_setup.bind(true))
	observe.name = "ObserveButton"
	observe.tooltip_text = "不建领地，以全图视角旁观各国自行发展，可随机切换国家并调整每月速度。"
	col.add_child(observe)
	col.add_child(IronTheme.ForgedButton.new("设置",open_ai_settings_requested.emit))
	col.add_child(IronTheme.ForgedButton.new("模组 / Mod",open_mods_requested.emit))
	var footer := HBoxContainer.new()
	footer.set_anchors_preset(PRESET_BOTTOM_WIDE)
	_footer = footer
	_layout_footer()
	_menu.add_child(footer)
	var leave := Button.new()
	leave.text = "退出游戏"
	IronTheme.style_button(leave,"ghost")
	leave.pressed.connect(func(): get_tree().quit())
	footer.add_child(leave)
	var credit := IronTheme.make_label("V%s · Epsilon07Lab" % app_ver,13,IronTheme.INK_SECONDARY)
	credit.size_flags_horizontal = SIZE_EXPAND_FILL
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	footer.add_child(credit)

	_hall.hide()
	var margin := _hall
	margin.set_anchors_preset(Control.PRESET_TOP_LEFT)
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

	var back := Button.new()
	back.text = "← 返回主菜单"
	IronTheme.style_button(back,"nav_active")
	back.pressed.connect(show_menu)
	bh.add_child(back)
	_heading.size_flags_horizontal = SIZE_EXPAND_FILL
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bh.add_child(_heading)

	var btn_ai := Button.new()
	btn_ai.text = "全局设置"
	IronTheme.style_button(btn_ai, "default", false)
	btn_ai.pressed.connect(func() -> void: open_ai_settings_requested.emit())
	bh.add_child(btn_ai)

	_setup_panel.size_flags_vertical = SIZE_EXPAND_FILL
	_setup_panel.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BRONZE_BORDER, 5, 1, 22, 14))
	root.add_child(_setup_panel)

	var setup_layout := VBoxContainer.new()
	setup_layout.add_theme_constant_override("separation", 6)
	_setup_panel.add_child(setup_layout)
	var setup_scroll := ScrollContainer.new()
	_setup_scroll = setup_scroll
	setup_scroll.name = "OpeningSetupScroll"
	setup_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	setup_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	setup_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	setup_layout.add_child(setup_scroll)

	var setup_v := VBoxContainer.new()
	setup_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	setup_v.add_theme_constant_override("separation", 9)
	setup_scroll.add_child(setup_v)

	var sh := HBoxContainer.new()
	var sh_title := IronTheme.make_label("择族启封 · 奠定领主基业", 16, IronTheme.INK_PRIMARY, true)
	_setup_title = sh_title
	sh_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(sh_title)
	var sh_note := IronTheme.make_label("1 回合 = 1 个月 · 庄园与附庸村庄双区块起步", 11, IronTheme.INK_MUTED)
	sh.add_child(sh_note)
	setup_v.add_child(sh)

	# 四大种族卡片网格
	var race_grid := GridContainer.new()
	race_grid.columns = 2
	race_grid.add_theme_constant_override("h_separation", 12)
	race_grid.add_theme_constant_override("v_separation", 8)
	setup_v.add_child(race_grid)

	for race_id in RACE_ORDER:
		var lore: Dictionary = WorldLore.RACE_LORE.get(race_id, {})
		var card := _make_race_card(race_id, lore)
		_race_cards[race_id] = card
		race_grid.add_child(card)

	var history_panel := PanelContainer.new()
	history_panel.add_theme_stylebox_override("panel",IronTheme.make_box(IronTheme.BG_PARCHMENT,IronTheme.BORDER_STRONG,2,1,12,8))
	_history.add_theme_constant_override("line_spacing",5)
	history_panel.add_child(_history)
	var edict := IronTheme.make_label("领主敕书",16,IronTheme.BRONZE_BRIGHT,true)
	setup_v.add_child(edict)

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
	_seed_input.tooltip_text = "留空时每次进入开局页都会随机生成种子，开局沿用当前预览。输入整数可复现开局。"
	_seed_input.text_changed.connect(func(text: String) -> void:
		if text.strip_edges().is_empty():
			_roll_opening_seed()
		_schedule_opening_preview()
	)
	_seed_input.text_submitted.connect(func(_text: String) -> void: _refresh_opening_preview())
	_seed_input.max_length = 12
	seed_row.add_child(_seed_input)
	var btn_rand := Button.new()
	btn_rand.text = "随机"
	IronTheme.style_button(btn_rand, "default", true)
	btn_rand.pressed.connect(func() -> void:
		_roll_opening_seed()
		_seed_input.text = str(_blank_seed)
		_schedule_opening_preview()
	)
	seed_row.add_child(btn_rand)
	f3.add_child(seed_row)
	form_grid.add_child(f3)

	# 世界规模选择（真随机地图）
	var ws_row := HFlowContainer.new()
	ws_row.add_theme_constant_override("h_separation", 8)
	ws_row.add_theme_constant_override("v_separation", 6)
	ws_row.add_child(IronTheme.make_label("世界规模（六边棋盘）", 12, IronTheme.INK_SECONDARY))
	for ws_id_var in GameConstants.WORLD_SIZE_ORDER:
		var ws_id := str(ws_id_var)
		var ws_def: Dictionary = GameConstants.WORLD_SIZE_DEFS.get(ws_id, {})
		var btn_ws := Button.new()
		btn_ws.text = str(ws_def.get("name", ws_id))
		btn_ws.pressed.connect(func() -> void: _select_world_size(ws_id))
		_world_size_buttons[ws_id] = btn_ws
		ws_row.add_child(btn_ws)
	_world_size_desc = IronTheme.make_label("", 11, IronTheme.INK_MUTED)
	_world_size_desc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ws_row.add_child(_world_size_desc)
	setup_v.add_child(ws_row)
	_build_opening_card(setup_v)
	_select_world_size(_selected_world_size)
	setup_v.add_child(history_panel)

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

	_tutorial_check = CheckBox.new()
	_tutorial_check.text = "开启新手教程（无存档时默认勾选，局内可重开或跳过）"
	_tutorial_check.button_pressed = _tutorial_default
	setup_v.add_child(_tutorial_check)
	_lord_only.append_array([sh_note, race_grid, edict, f1, f2, history_panel, heir_row, _tutorial_check])

	# 启程栏固定在滚动表单下方，仅在新游戏页显示。
	setup_layout.add_child(HSeparator.new())
	var launch_row := HBoxContainer.new()
	launch_row.add_theme_constant_override("separation", 10)
	_launch_hint = IronTheme.make_label("等待出生地预览…", 12, IronTheme.INK_SECONDARY, false, true)
	_launch_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_launch_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	launch_row.add_child(_launch_hint)
	var beginner := Button.new()
	beginner.name = "BeginnerPreset"
	beginner.text = "新手推荐"
	beginner.tooltip_text = "人类 · 中型 · 种子 42 · 4 国 · 故事难度 · 宽容 · 克制\n预册封继承人并开启引导。应用后仍可调整，点击启程才会开局。"
	IronTheme.style_button(beginner, "steel", false)
	beginner.pressed.connect(_apply_beginner_preset)
	launch_row.add_child(beginner)
	_lord_only.append(beginner)

	var btn_start := Button.new()
	_start_button = btn_start
	btn_start.text = "颁布建领敕令 · 1952年3月启程 ▶"
	IronTheme.style_button(btn_start, "primary", false)
	btn_start.custom_minimum_size = Vector2(240, 38)
	btn_start.pressed.connect(_on_start_pressed)
	launch_row.add_child(btn_start)
	setup_layout.add_child(launch_row)

	_archives.size_flags_vertical = SIZE_EXPAND_FILL
	_archives.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BRONZE_BORDER, 5, 1, 24, 20))
	root.add_child(_archives)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 10)
	_archives.add_child(sv)

	var s_head := HBoxContainer.new()
	var s_title := IronTheme.make_label("领地存卷", 16, IronTheme.INK_PRIMARY, true)
	s_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_head.add_child(s_title)
	_saves_count_lbl = IronTheme.make_label("0 / %d 槽" % SaveManager.SLOT_IDS.size(), 12, IronTheme.INK_MUTED)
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

	card.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	card.focus_mode = FOCUS_ALL
	card.gui_input.connect(func(event: InputEvent):
		if event.is_action_pressed("ui_accept"):
			_select_race(race_id)
	)
	var accent: Color = [IronTheme.BRONZE_BRIGHT,IronTheme.MOSS_BRIGHT,IronTheme.STEEL_BRIGHT,IronTheme.ARCANE_BRIGHT][RACE_ORDER.find(race_id)]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",14)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	card.add_child(row)
	var ribbon := ColorRect.new()
	ribbon.color = accent
	ribbon.custom_minimum_size.x = 4
	ribbon.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(ribbon)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation",4)
	vb.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(vb)
	var head := HBoxContainer.new()
	head.mouse_filter = MOUSE_FILTER_IGNORE
	var name_lbl := IronTheme.make_label(lore.name,19,accent,true)
	name_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(name_lbl)
	head.add_child(IronTheme.make_label(lore.specialUnitName,12,IronTheme.INK_BODY))
	vb.add_child(head)
	vb.add_child(IronTheme.make_label(lore.subtitle,12,IronTheme.INK_SECONDARY,false,true))
	vb.add_child(IronTheme.make_label("＋  "+str(lore.strengths[0]),13,IronTheme.INK_PRIMARY,false,true))
	vb.add_child(IronTheme.make_label("－  "+str(lore.weaknesses[0]),12,Color("#dfaa90"),false,true))
	card.tooltip_text = "\n".join(lore.strengths)+"\n"+"\n".join(lore.weaknesses)
	card.focus_entered.connect(func(): ribbon.color = Color.WHITE)
	card.focus_exited.connect(func(): ribbon.color = accent)
	return card


func _select_race(race_id: String) -> void:
	_selected_race = race_id
	for rid in _race_cards.keys():
		var card: PanelContainer = _race_cards[rid]
		var is_sel: bool = str(rid) == _selected_race
		var bg := Color("#382c1e") if is_sel else Color("#202225")
		var bd := IronTheme.BRONZE_BRIGHT if is_sel else IronTheme.BORDER_STRONG
		var frame := IronTheme.make_box(bg,bd,3,2 if is_sel else 1,15,11)
		frame.shadow_color = IronTheme.BRONZE_SUBTLE
		frame.shadow_size = 5 if is_sel else 0
		card.add_theme_stylebox_override("panel",frame)
		if _opening_layout_applied > 0.0:
			OPENING_NATIVE_LAYOUT.apply_one(card, _opening_layout_applied)

	var lore: Dictionary = WorldLore.RACE_LORE.get(race_id, {})
	_history.text = str(lore.get("summary",""))
	if not _manor_edited:
		_manor_input.text = str(lore.get("defaultManor", "灰杉庄园"))
	_manor_input.placeholder_text = str(lore.get("defaultManor", "灰杉庄园"))
	if not _lord_edited:
		_lord_input.text = str(lore.get("defaultLord", "阿德里安"))
	_lord_input.placeholder_text = str(lore.get("defaultLord", "阿德里安"))
	if not _heir_edited:
		_heir_input.text = str(lore.get("defaultHeir", "埃德蒙"))
	_heir_input.placeholder_text = str(lore.get("defaultHeir", "埃德蒙"))
	_schedule_opening_preview()


func _build_opening_card(parent: VBoxContainer) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BRONZE_BORDER, 5, 1, 14, 10))
	parent.add_child(panel)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	panel.add_child(columns)
	var map_col := VBoxContainer.new()
	map_col.add_theme_constant_override("separation", 4)
	columns.add_child(map_col)
	_opening_map = OpeningMap.new()
	map_col.add_child(_opening_map)
	var map_legend := IronTheme.make_label("金色 · 庄园  蓝色 · 海岸水域", 11, IronTheme.INK_SECONDARY)
	map_col.add_child(map_legend)
	map_col.add_child(IronTheme.make_label("暗格 · 尚未探索", 11, IronTheme.INK_MUTED))
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_theme_constant_override("separation", 8)
	columns.add_child(body)
	_preview_title = IronTheme.make_label("开局预览与势力规则", 15, IronTheme.BRONZE_BRIGHT, true)
	body.add_child(_preview_title)
	_opening_preview = IronTheme.make_label("打开启封大厅以预览出生地。", 13, IronTheme.INK_PRIMARY, true, true)
	body.add_child(_opening_preview)
	var fields := HFlowContainer.new()
	fields.add_theme_constant_override("h_separation", 16)
	fields.add_theme_constant_override("v_separation", 8)
	body.add_child(fields)

	_ai_cap = SpinBox.new()
	_ai_cap.min_value = 3
	_ai_cap.step = 1
	_ai_cap.update_on_text_changed = false
	_ai_cap.tooltip_text = "限制初始 AI 势力数，不计玩家，也不限制后续叛乱产生的新势力。上限随世界规模变化。"
	_ai_cap.value_changed.connect(func(_value: float) -> void:
		if not _updating_cap:
			_cap_changed = true
		_schedule_opening_preview()
	)
	_add_opening_field(fields, "初始 AI 势力上限", _ai_cap)

	_difficulty = OptionButton.new()
	for label in DIFFICULTY_LABELS:
		_difficulty.add_item(label)
	_difficulty.select(1)
	_difficulty.tooltip_text = "故事 80% · 标准 100% · 困难 125% · 严酷 150% · 极限 175%。只影响 AI 常规每月国库收入，不加成战斗。"
	_difficulty.item_selected.connect(func(_index: int) -> void: _update_difficulty_note())
	_add_opening_field(fields, "难度", _difficulty)

	_difficulty_scaling = OptionButton.new()
	for label in ["关闭 · 开局全额", "中期 · 第 61 月", "后期 · 第 121 月"]:
		_difficulty_scaling.add_item(label)
	_difficulty_scaling.select(0)
	_difficulty_scaling.tooltip_text = "标准以上可用。由标准国库收入起步，逐月增长，第 61 或 121 回合达到所选难度的完整倍率。"
	_difficulty_scaling.item_selected.connect(func(_index: int) -> void: _update_difficulty_note())
	_add_opening_field(fields, "难度渐进", _difficulty_scaling)
	_npc_tolerance = _make_level_option(["苛刻", "标准", "宽容"], "各国对你的容忍度。\n苛刻：边境关系恶化更快，更早向你索地，停战期减半。\n标准：好战邻国会逐渐与你交恶。\n宽容：只有你主动得罪对方才会被索地，各国也不会结盟针对你。")
	_add_opening_field(fields, "对玩家容忍度", _npc_tolerance)
	_lord_only.append_array([map_col, _npc_tolerance.get_parent()])
	_npc_expansion = _make_level_option(["克制", "标准", "进取"], "各国扩张的意愿，影响疆域上限、占地速度与开战频率。")
	_add_opening_field(fields, "列强扩张意愿", _npc_expansion)
	_difficulty_note = IronTheme.make_label("", 11, IronTheme.INK_MUTED, false, true)
	body.add_child(_difficulty_note)
	_update_difficulty_note()

	_preview_timer = Timer.new()
	_preview_timer.one_shot = true
	_preview_timer.wait_time = 0.35
	_preview_timer.timeout.connect(_refresh_opening_preview)
	add_child(_preview_timer)


func _make_level_option(labels: Array, hint: String) -> OptionButton:
	var option := OptionButton.new()
	for label in labels:
		option.add_item(label)
	option.select(1)
	option.tooltip_text = hint
	return option


func _add_opening_field(parent: HFlowContainer, label: String, input: Control) -> void:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 135
	col.add_child(IronTheme.make_label(label, 12, IronTheme.INK_SECONDARY))
	col.add_child(input)
	parent.add_child(col)


func _update_difficulty_note() -> void:
	var level := _difficulty.selected
	_difficulty_scaling.disabled = level <= 1
	var progress := ""
	if level > 1 and _difficulty_scaling.selected > 0:
		progress = "，从 100% 起步，第 " + str(61 if _difficulty_scaling.selected == 1 else 121) + " 月达到全额"
	_difficulty_note.text = "AI 常规月收入：标准档的 " + str(DIFFICULTY_RATES[level]) + "%" + progress + "。不改变战斗数值。"


# 仅在进入空白开局、清空输入或点击随机时换种，调整选项和正式开局共用预览值。
func _roll_opening_seed() -> void:
	var previous := _selected_opening_seed()
	var next_seed := _seed_rng.randi_range(1, 0x7fffffff)
	while next_seed == previous or next_seed == _blank_seed:
		next_seed = _seed_rng.randi_range(1, 0x7fffffff)
	_blank_seed = next_seed
	_seed_input.placeholder_text = str(_blank_seed)


func _selected_opening_seed() -> int:
	var input := _seed_input.text.strip_edges()
	return _blank_seed if input.is_empty() else (int(input) & 0x7fffffff if input.is_valid_int() else 0)


func _schedule_opening_preview() -> void:
	if _preview_timer == null or not _hall.visible or not _setup_panel.visible:
		return
	_opening_map.show_preview({})
	_set_opening_preview_text("正在生成世界…" if _observing else "正在准备出生预览…")
	if _start_button != null:
		_start_button.disabled = true
	_preview_timer.start()


func _refresh_opening_preview() -> void:
	_preview_timer.stop()
	var config := _opening_config()
	if int(config.seed) <= 0:
		_opening_map.show_preview({})
		_set_opening_preview_text("种子无效：请输入可用整数，或点「随机」。")
		_start_button.disabled = true
		return
	var preview: Dictionary = TurnEngine.preview_start(config)
	if preview.is_empty():
		_opening_map.show_preview({})
		_set_opening_preview_text("未生成出生预览，请更换种子再试。")
		_start_button.disabled = true
		return
	_opening_map.show_preview(preview)
	if _observing:
		_set_opening_preview_text("种子 %d  |  %d 个国家" % [int(config.seed), int(preview.get("factionCount", config.aiFactionCap))])
		_opening_preview.tooltip_text = ""
		_start_button.disabled = false
		return
	var place := "岛屿" if bool(preview.get("island", false)) else ("大陆沿海" if bool(preview.get("coastal", false)) else "大陆内陆")
	var terrain_id := str(preview.get("terrain", ""))
	var terrain := str(WorldLore.TERRAIN_LABELS.get(terrain_id, terrain_id))
	_set_opening_preview_text("%s · %s  |  种子 %d  |  %d 个初始 AI 势力" % [place, terrain, int(config.seed), int(preview.get("factionCount", config.aiFactionCap))])
	_opening_preview.tooltip_text = "出生地由地图生成器决定；当前生成规则从大陆选址，不提供强制岛屿开局。"
	_start_button.disabled = false


func _set_opening_preview_text(value: String) -> void:
	_opening_preview.text = value
	if _launch_hint != null:
		_launch_hint.text = value


# 使用一张邻接无守军资源点的普通地图，不更改任何规则或开局资源。
func _apply_beginner_preset() -> void:
	if _observing: return
	_select_race("human")
	_select_world_size("medium")
	_seed_input.text = "42"
	_ai_cap.value = 4
	_difficulty.select(DIFFICULTY_IDS.find("story"))
	_difficulty_scaling.select(0)
	_npc_tolerance.select(NPC_LEVEL_IDS.find("high"))
	_npc_expansion.select(NPC_LEVEL_IDS.find("low"))
	_heir_check.button_pressed = true
	_tutorial_check.button_pressed = true
	_update_difficulty_note()
	_refresh_opening_preview()
	_launch_hint.text = "已应用新手推荐　" + _launch_hint.text


func _on_start_pressed() -> void:
	if not _start_button.disabled:
		start_game_requested.emit(_opening_config())


func _opening_config() -> Dictionary:
	var config := _lord_config()
	if _observing:
		config.merge({"observer": true, "manorName": "看海", "lordName": "旁观者", "registerHeir": false, "heirName": "", "npcTolerance": "standard", "enableTutorial": false}, true)
	return config


func _lord_config() -> Dictionary:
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

	return {
		"race": _selected_race,
		"worldSize": _selected_world_size,
		"manorName": manor,
		"lordName": lord,
		"registerHeir": reg_heir,
		"heirName": heir if reg_heir else "",
		"seed": _selected_opening_seed(),
		"aiFactionCap": int(_ai_cap.value),
		"difficulty": DIFFICULTY_IDS[_difficulty.selected],
		"difficultyScaling": SCALING_IDS[_difficulty_scaling.selected] if _difficulty.selected > 1 else "none",
		"npcTolerance": NPC_LEVEL_IDS[_npc_tolerance.selected],
		"npcExpansion": NPC_LEVEL_IDS[_npc_expansion.selected],
		"enableTutorial": _tutorial_check.button_pressed if _tutorial_check != null else _tutorial_default,
	}


func _select_world_size(ws_id: String) -> void:
	if not GameConstants.WORLD_SIZE_DEFS.has(ws_id):
		ws_id = "medium"
	_selected_world_size = ws_id
	for k in _world_size_buttons.keys():
		var btn: Button = _world_size_buttons[k]
		IronTheme.style_button(btn, "selected" if str(k) == ws_id else "default", true)
		if _opening_layout_applied > 0.0:
			OPENING_NATIVE_LAYOUT.apply_one(btn, _opening_layout_applied)
	if _world_size_desc != null:
		var ws_def: Dictionary = GameConstants.WORLD_SIZE_DEFS.get(ws_id, {})
		_world_size_desc.text = str(ws_def.get("desc", ""))
		if _ai_cap != null:
			_updating_cap = true
			var previous := _ai_cap.value
			_ai_cap.max_value = float(ws_def.get("factions", 8))
			_ai_cap.value = clampf(previous, _ai_cap.min_value, _ai_cap.max_value) if _cap_changed else _ai_cap.max_value
			_updating_cap = false
	_schedule_opening_preview()


func set_tutorial_default(enabled: bool) -> void:
	_tutorial_default = enabled
	if _tutorial_check != null:
		_tutorial_check.button_pressed = enabled


func set_saves(saves: Array) -> void:
	_saves = saves
	_recent.text = "暂无档案"
	if not saves.is_empty() and not saves[0].has("outdated"):
		var latest: Dictionary = saves[0]
		_recent.text = "最近  ·  %s   /   %d 年 %d 月" % [str(latest.manorName).left(14), int(latest.year), int(latest.month)]
	if not _rebuild_pending:
		_rebuild_pending = true
		_rebuild_saves_list.call_deferred()


func _select_save_page(page: int) -> void:
	_saves_page = page
	_rebuild_saves_list.call_deferred()


func _rebuild_saves_list() -> void:
	_rebuild_pending = false
	if not is_inside_tree():
		return
	IronTheme.clear_children(_saves_list_box)
	_saves_count_lbl.text = "%d / %d 槽" % [_saves.size(), SaveManager.SLOT_IDS.size()]
	_saves_page = clampi(_saves_page, 0, SaveManager.page_count() - 1)
	_saves_list_box.size_flags_vertical = SIZE_EXPAND_FILL
	var occupied := {}
	for summary in _saves:
		occupied[summary.slotId] = summary

	if _saves.is_empty():
		var stamp := Seal.new()
		stamp.size_flags_vertical = SIZE_EXPAND_FILL
		stamp.custom_minimum_size.y = 110
		stamp.modulate = Color(1,0.87,0.67,0.72)
		_saves_list_box.add_child(stamp)
		var caption := IronTheme.make_label("史册尚待落笔",19,IronTheme.BRONZE_BRIGHT,true)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_saves_list_box.add_child(caption)
		var note := IronTheme.make_label("从「开始游戏」择族建领，第一卷编年史将在此归档。",13,IronTheme.INK_SECONDARY)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_saves_list_box.add_child(note)
	elif not _saves[0].has("outdated"):
		var latest: Dictionary = _saves[0]
		var latest_slot := str(latest.slotId)
		var quick := IronTheme.ForgedButton.new("继续最近档案   ·   %s   /   %d 年 %d 月" % [
			str(latest.manorName).left(12), int(latest.year), int(latest.month)
		], load_save_requested.emit.bind(latest_slot), true)
		quick.clip_text = true
		quick.add_theme_font_size_override("font_size", 18)
		_saves_list_box.add_child(quick)

	_saves_list_box.add_child(IronTheme.make_save_pager("档案页", occupied, _saves_page, _select_save_page))

	for slot_id in SaveManager.slots_for_page(_saves_page):
		if not occupied.has(slot_id):
			_add_empty_slot(slot_id)
			continue
		var slot: Dictionary = occupied[slot_id]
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
		var manor_label := IronTheme.make_label(str(slot.get("manorName", "")), 14, IronTheme.INK_PRIMARY, true)
		manor_label.custom_minimum_size.x = 180
		manor_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		manor_label.tooltip_text = manor_label.text
		manor_label.mouse_filter = MOUSE_FILTER_PASS
		title_line.add_child(manor_label)
		title_line.add_child(IronTheme.make_badge(IronTheme.slot_display_name(slot_id, false), "bronze"))
		if not slot.get("observer", false): title_line.add_child(IronTheme.make_badge(stage_title, "steel"))
		if slot.has("outdated"): title_line.add_child(IronTheme.make_badge("版本过旧，无法读取", "rust"))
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

		var acts := HBoxContainer.new()
		acts.size_flags_vertical = SIZE_SHRINK_CENTER
		acts.add_theme_constant_override("separation", 12)
		var btn_load := Button.new()
		btn_load.text = "读取"
		btn_load.disabled = slot.has("outdated")
		IronTheme.style_button(btn_load, "primary")
		btn_load.pressed.connect(load_save_requested.emit.bind(slot_id))
		acts.add_child(btn_load)

		var btn_del := Button.new()
		btn_del.text = "删除"
		IronTheme.style_button(btn_del, "danger")
		btn_del.pressed.connect(delete_save_requested.emit.bind(slot_id))
		acts.add_child(btn_del)
		rh.add_child(acts)

		_saves_list_box.add_child(row_card)

	if not _saves.is_empty():
		var watermark := Seal.new()
		watermark.size_flags_vertical = SIZE_EXPAND_FILL
		watermark.modulate = Color(1,0.83,0.61,0.36)
		_saves_list_box.add_child(watermark)
	_reapply_hall()


func _add_empty_slot(slot_id: String) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",IronTheme.make_box(IronTheme.BG_PARCHMENT,IronTheme.BORDER_STRONG,3,1,16,14))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",14)
	var seal := Seal.new()
	seal.custom_minimum_size = Vector2(34,34)
	seal.modulate = Color(1,0.86,0.65,0.72)
	row.add_child(seal)
	row.add_child(IronTheme.make_label(IronTheme.slot_display_name(slot_id),14,IronTheme.INK_SECONDARY))
	row.add_spacer(false)
	row.add_child(IronTheme.make_label("尚未归档",12,IronTheme.INK_SECONDARY))
	panel.add_child(row)
	_saves_list_box.add_child(panel)
