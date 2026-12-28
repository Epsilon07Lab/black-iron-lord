class_name IronTheme
extends RefCounted

# ============================================================================
# 《黑铁领主》V0.3.1 铸铁青铜与微光羊皮纸 视觉主题与组件样式工厂
# ============================================================================

# 常驻框架：深色黑铁，略偏冷的中性灰；黄铜只用于分隔、选中和关键操作。
const BG_VOID := Color("#0b0c0e")
const BG_DESK := Color("#111315")
const BG_PANEL := Color("#181b1e")
const BG_ELEVATED := Color("#22262a")
const BG_HOVER := Color("#2c3136")
const BG_INSET := Color("#101214")
const BG_PARCHMENT := Color("#28241d")
const BG_SCRIM := Color(0.030, 0.034, 0.040, 0.78)

# 阅读区：浅色纸面，用于账簿、战报、政令和编年史。
const PAPER := Color("#e5dbc5")
const PAPER_ALT := Color("#d8ccb1")
const PAPER_EDGE := Color("#a8946c")
const PAPER_RULE := Color("#bfae8a")
const PAPER_INK := Color("#261f16")
const PAPER_INK_SECONDARY := Color("#4f4434")
const PAPER_INK_MUTED := Color("#655842")
const PAPER_ACCENT := Color("#6f4a12")
const PAPER_GOOD := Color("#2a5f38")
const PAPER_BAD := Color("#92281b")
const PAPER_WARN := Color("#7f4a08")
const PAPER_STEEL := Color("#2b5273")
const PAPER_ARCANE := Color("#573a80")

const INK_PRIMARY := Color("#efe6d5")
const INK_BODY := Color("#e8dfd0")
const INK_SECONDARY := Color("#a99d8b")
const INK_MUTED := Color("#958b7e")
const INK_INVERSE := Color("#141311")

const BRONZE := Color("#c89b54")
const BRONZE_BRIGHT := Color("#ddb46d")
const BRONZE_DIM := Color("#8a6936")
const BRONZE_SUBTLE := Color(0.784, 0.608, 0.329, 0.16)
const BRONZE_BORDER := Color(0.784, 0.608, 0.329, 0.44)

const RUST := Color("#b84a39")
const RUST_BRIGHT := Color("#d46250")
const RUST_SUBTLE := Color(0.722, 0.290, 0.224, 0.18)
const RUST_BORDER := Color(0.722, 0.290, 0.224, 0.48)

const MOSS := Color("#5e9668")
const MOSS_BRIGHT := Color("#7cb386")
const MOSS_SUBTLE := Color(0.369, 0.588, 0.408, 0.18)
const MOSS_BORDER := Color(0.369, 0.588, 0.408, 0.46)

const STEEL := Color("#6388a8")
const STEEL_BRIGHT := Color("#80a6c7")
const STEEL_SUBTLE := Color(0.388, 0.533, 0.659, 0.18)
const STEEL_BORDER := Color(0.388, 0.533, 0.659, 0.46)

const AMBER := Color("#c4873b")
const AMBER_BRIGHT := Color("#e0a45a")
const AMBER_SUBTLE := Color(0.769, 0.529, 0.231, 0.18)
const AMBER_BORDER := Color(0.769, 0.529, 0.231, 0.46)

const ARCANE := Color("#8f6eb5")
const ARCANE_BRIGHT := Color("#b292d8")
const ARCANE_SUBTLE := Color(0.561, 0.431, 0.710, 0.18)
const ARCANE_BORDER := Color(0.561, 0.431, 0.710, 0.48)

const BORDER := Color("#2b3034")
const BORDER_STRONG := Color("#40474d")
const BORDER_SUBTLE := Color("#212529")

# 字号档位（标准字号下的实际像素）。界面代码继续写 10–18 的基准号，由 TYPE_STEPS 归入五档，
# 相邻档位至少差 1 像素：注释 12、次要 13、正文 14、小标题 16、页面标题 18。
const TYPE_NOTE := 11
const TYPE_SECONDARY := 12
const TYPE_BODY := 13
const TYPE_HEADING := 14
const TYPE_TITLE := 17
const TYPE_STEPS: Dictionary = {12: 13, 13: 14, 14: 16, 15: 16, 16: 18, 17: 18, 18: 20, 19: 20, 20: 22}
const TYPE_MIN := 12

const CJK_FONT_NAMES: Array[String] = [
	"Microsoft YaHei UI",
	"Microsoft YaHei",
	"PingFang SC",
	"Noto Sans CJK SC",
	"SimHei",
]

static var _cached_regular_font: SystemFont = null
static var _cached_bold_font: SystemFont = null
static var _font_size_delta: int = 0
static var _cached_icons: Dictionary = {}
# 界面倍率。窗口按 1:1 输出，由 UiScaler 按此值放大控件；自绘代码用 px() 和 native_font_size()。
static var ui_scale: float = 1.0


static func px(value: float) -> float:
	return roundf(value * ui_scale)


static func get_icon_texture(icon_key: String) -> Texture2D:
	if icon_key.is_empty():
		return null
	if _cached_icons.has(icon_key):
		return _cached_icons[icon_key] as Texture2D
	var path := "res://assets/icons/%s.png" % icon_key
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var loaded := load(path)
		if loaded is Texture2D:
			tex = loaded as Texture2D
	_cached_icons[icon_key] = tex
	return tex


static func make_icon_rect(icon_key: String, size_px: int = 18) -> TextureRect:
	var tex := get_icon_texture(icon_key)
	if tex == null:
		return null
	var rect := TextureRect.new()
	rect.texture = tex
	rect.custom_minimum_size = Vector2(size_px, size_px)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return rect


static func set_font_size_preset(preset: String) -> void:
	match preset:
		"small":
			_font_size_delta = -1
		"large":
			_font_size_delta = 2
		_:
			_font_size_delta = 0


static func get_font_size_delta() -> int:
	return _font_size_delta


static func scaled_font_size(base_size: int) -> int:
	if base_size >= 36:
		return base_size
	return clampi(int(TYPE_STEPS.get(base_size, maxi(base_size, TYPE_MIN))) + _font_size_delta, 11, 32)


# 自绘文字的实际像素字号，已含玩家字号设置与界面倍率。
static func native_font_size(base_size: int) -> int:
	return maxi(1, roundi(float(scaled_font_size(base_size)) * ui_scale))


static func apply_font_size_recursive(node: Node) -> void:
	if node == null:
		return
	if node is Control and node.has_meta("_iron_base_font_size"):
		(node as Control).add_theme_font_size_override("font_size", native_font_size(int(node.get_meta("_iron_base_font_size"))))
	for child in node.get_children():
		apply_font_size_recursive(child)


static func apply_font_clarity(f: SystemFont) -> void:
	# 窗口固定 1:1，字形按最终像素栅格化。灰阶抗锯齿，不引入 LCD 彩边。
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.hinting = TextServer.HINTING_NORMAL
	f.disable_embedded_bitmaps = true
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	# 部分 Mac 的 PingFang SC 会解析到 HK 字面，海图中的「远」「迟」缺字。
	if OS.get_name() == "macOS":
		var fallback := SystemFont.new()
		fallback.font_names = PackedStringArray(["Hiragino Sans GB", "STHeiti"])
		fallback.font_weight = f.font_weight
		f.fallbacks = [fallback]


static func get_font(bold: bool = false) -> SystemFont:
	if bold:
		if _cached_bold_font == null:
			var f := SystemFont.new()
			f.font_names = PackedStringArray(CJK_FONT_NAMES)
			f.font_weight = 700
			apply_font_clarity(f)
			_cached_bold_font = f
		return _cached_bold_font
	if _cached_regular_font == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(CJK_FONT_NAMES)
		f.font_weight = 400
		apply_font_clarity(f)
		_cached_regular_font = f
	return _cached_regular_font


static func make_box(
	bg: Color,
	border: Color = BORDER,
	radius: int = 5,
	border_w: int = 1,
	pad_h: int = 10,
	pad_v: int = 8
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	# 透明描边在圆角处会留下虚点，直接不画
	sb.set_border_width_all(border_w if border.a > 0.0 else 0)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func build_theme() -> Theme:
	var theme := Theme.new()
	var font := get_font(false)
	var base_sz := scaled_font_size(13)
	theme.default_font = font
	theme.default_font_size = base_sz

	# Labels
	theme.set_color("font_color", "Label", INK_BODY)
	theme.set_font("font", "Label", font)
	theme.set_font_size("font_size", "Label", base_sz)

	# RichTextLabel
	theme.set_color("default_color", "RichTextLabel", INK_BODY)
	theme.set_font("normal_font", "RichTextLabel", font)
	theme.set_font("bold_font", "RichTextLabel", get_font(true))
	theme.set_font_size("normal_font_size", "RichTextLabel", base_sz)

	# Panel & PanelContainer
	theme.set_stylebox("panel", "Panel", make_box(BG_DESK, BORDER_SUBTLE, 0, 0, 0, 0))
	theme.set_stylebox("panel", "PanelContainer", make_box(BG_PANEL, Color.TRANSPARENT, 5, 0, 10, 8))

	# Button
	theme.set_stylebox("normal", "Button", make_box(BG_ELEVATED, BORDER_STRONG, 4, 1, 10, 5))
	theme.set_stylebox("hover", "Button", make_box(BG_HOVER, BRONZE_BORDER, 4, 1, 10, 5))
	theme.set_stylebox("pressed", "Button", make_box(BG_INSET, BRONZE, 4, 1, 10, 5))
	theme.set_stylebox("disabled", "Button", make_box(Color(0.11, 0.10, 0.09, 0.8), BORDER_SUBTLE, 4, 1, 10, 5))
	theme.set_stylebox("focus", "Button", make_box(BG_HOVER, BRONZE_BRIGHT, 4, 1, 10, 5))
	theme.set_color("font_color", "Button", INK_PRIMARY)
	theme.set_color("font_hover_color", "Button", BRONZE_BRIGHT)
	theme.set_color("font_pressed_color", "Button", BRONZE_BRIGHT)
	theme.set_color("font_focus_color", "Button", INK_PRIMARY)
	theme.set_color("font_disabled_color", "Button", INK_MUTED)

	# OptionButton
	theme.set_stylebox("normal", "OptionButton", make_box(BG_INSET, BORDER_STRONG, 4, 1, 8, 5))
	theme.set_stylebox("hover", "OptionButton", make_box(BG_ELEVATED, BRONZE_BORDER, 4, 1, 8, 5))
	theme.set_stylebox("pressed", "OptionButton", make_box(BG_INSET, BRONZE, 4, 1, 8, 5))
	theme.set_stylebox("disabled", "OptionButton", make_box(BG_INSET, BORDER_SUBTLE, 4, 1, 8, 5))
	theme.set_color("font_color", "OptionButton", INK_PRIMARY)
	theme.set_color("font_hover_color", "OptionButton", BRONZE_BRIGHT)
	theme.set_color("font_disabled_color", "OptionButton", INK_MUTED)

	# PopupMenu
	theme.set_stylebox("panel", "PopupMenu", make_box(BG_ELEVATED, BRONZE_BORDER, 4, 1, 6, 6))
	theme.set_stylebox("hover", "PopupMenu", make_box(BRONZE_SUBTLE, BRONZE_BORDER, 3, 1, 6, 4))
	theme.set_color("font_color", "PopupMenu", INK_PRIMARY)
	theme.set_color("font_hover_color", "PopupMenu", BRONZE_BRIGHT)
	theme.set_color("font_disabled_color", "PopupMenu", INK_MUTED)

	# LineEdit & TextEdit
	var input_normal := make_box(BG_INSET, BORDER_STRONG, 4, 1, 8, 5)
	var input_focus := make_box(BG_INSET, BRONZE, 4, 1, 8, 5)
	var input_ro := make_box(BG_VOID, BORDER_SUBTLE, 4, 1, 8, 5)
	theme.set_stylebox("normal", "LineEdit", input_normal)
	theme.set_stylebox("focus", "LineEdit", input_focus)
	theme.set_stylebox("read_only", "LineEdit", input_ro)
	theme.set_color("font_color", "LineEdit", INK_PRIMARY)
	theme.set_color("font_placeholder_color", "LineEdit", INK_MUTED)
	theme.set_color("caret_color", "LineEdit", BRONZE_BRIGHT)
	theme.set_color("selection_color", "LineEdit", BRONZE_SUBTLE)

	theme.set_stylebox("normal", "TextEdit", input_normal)
	theme.set_stylebox("focus", "TextEdit", input_focus)
	theme.set_stylebox("read_only", "TextEdit", input_ro)
	theme.set_color("font_color", "TextEdit", INK_PRIMARY)
	theme.set_color("font_placeholder_color", "TextEdit", INK_MUTED)
	theme.set_color("caret_color", "TextEdit", BRONZE_BRIGHT)

	# CheckBox
	theme.set_color("font_color", "CheckBox", INK_BODY)
	theme.set_color("font_hover_color", "CheckBox", INK_PRIMARY)
	theme.set_color("font_pressed_color", "CheckBox", BRONZE_BRIGHT)
	theme.set_color("font_disabled_color", "CheckBox", INK_MUTED)
	for toggle_type: String in ["CheckBox", "CheckButton"]:
		for state_name: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			theme.set_stylebox(state_name, toggle_type, make_box(Color.TRANSPARENT, Color.TRANSPARENT, 3, 0, 4, 4))
		theme.set_stylebox("focus", toggle_type, make_box(Color.TRANSPARENT, BRONZE_DIM, 3, 1, 4, 4))
	# 引擎默认的未勾选图标是深灰底，在黑铁底色上看不见
	for state_name: String in ["", "_disabled"]:
		var rim := BORDER_STRONG if state_name == "_disabled" else INK_SECONDARY
		var mark := INK_MUTED if state_name == "_disabled" else BRONZE_BRIGHT
		theme.set_icon("unchecked" + state_name, "CheckBox", _check_icon(rim, Color.TRANSPARENT))
		theme.set_icon("checked" + state_name, "CheckBox", _check_icon(mark, mark))
		theme.set_icon("unchecked" + state_name, "CheckButton", _switch_icon(rim, false))
		theme.set_icon("checked" + state_name, "CheckButton", _switch_icon(mark, true))

	# ProgressBar
	theme.set_stylebox("background", "ProgressBar", make_box(BG_INSET, BORDER_STRONG, 4, 1, 0, 0))
	theme.set_stylebox("fill", "ProgressBar", make_box(BRONZE, BRONZE_BRIGHT, 3, 0, 0, 0))
	theme.set_color("font_color", "ProgressBar", INK_PRIMARY)

	# HSlider
	var slider_track := make_box(BG_INSET, BORDER_STRONG, 3, 1, 0, 3)
	var slider_fill := make_box(BRONZE_DIM, BRONZE, 3, 1, 0, 3)
	var slider_hl := make_box(BRONZE, BRONZE_BRIGHT, 3, 1, 0, 3)
	theme.set_stylebox("slider", "HSlider", slider_track)
	theme.set_stylebox("grabber_area", "HSlider", slider_fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", slider_hl)

	# Scrollbars
	var sb_track := make_box(BG_INSET, BORDER_SUBTLE, 2, 0, 2, 2)
	var sb_grab := make_box(BORDER_STRONG, BORDER_STRONG, 3, 0, 2, 2)
	var sb_grab_hl := make_box(BRONZE_DIM, BRONZE, 3, 0, 2, 2)
	for cls_name in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", cls_name, sb_track)
		theme.set_stylebox("grabber", cls_name, sb_grab)
		theme.set_stylebox("grabber_highlight", cls_name, sb_grab_hl)
		theme.set_stylebox("grabber_pressed", cls_name, make_box(BRONZE, BRONZE_BRIGHT, 3, 0, 2, 2))

	# Separator
	var sep := StyleBoxFlat.new()
	sep.bg_color = BORDER
	sep.content_margin_top = 1
	theme.set_stylebox("separator", "HSeparator", sep)
	var upright := StyleBoxFlat.new()
	upright.bg_color = BORDER_STRONG
	upright.content_margin_left = 1
	theme.set_stylebox("separator", "VSeparator", upright)

	# Tooltip
	theme.set_stylebox("panel", "TooltipPanel", make_box(BG_VOID, BRONZE_BORDER, 4, 1, 11, 8))
	theme.set_color("font_color", "TooltipLabel", INK_PRIMARY)
	theme.set_font("font", "TooltipLabel", font)
	theme.set_font_size("font_size", "TooltipLabel", scaled_font_size(TYPE_SECONDARY))
	theme.set_constant("line_spacing", "TooltipLabel", 4)

	return theme


static func _check_icon(rim: Color, fill: Color) -> DPITexture:
	var tick := '<path d="M4.6 8.2 7 10.6 11.6 5.6" fill="none" stroke="#%s" stroke-width="1.8"/>' % BG_VOID.to_html(false) if fill.a > 0.0 else ""
	return DPITexture.create_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><rect x="1.75" y="1.75" width="12.5" height="12.5" rx="2" fill="#%s" fill-opacity="%d" stroke="#%s" stroke-width="1.5"/>%s</svg>' % [fill.to_html(false), 1 if fill.a > 0.0 else 0, rim.to_html(false), tick])


static func _switch_icon(tone: Color, on: bool) -> DPITexture:
	var hue := tone.to_html(false)
	return DPITexture.create_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="34" height="18"><rect x="1.75" y="1.75" width="30.5" height="14.5" rx="7.25" fill="#%s" fill-opacity="%s" stroke="#%s" stroke-width="1.5"/><circle cx="%d" cy="9" r="4.5" fill="#%s"/></svg>' % [hue, "0.35" if on else "0", hue, 25 if on else 9, hue])


static func style_button(btn: Button, variant: String = "default", compact: bool = false) -> void:
	var pad_h := 8 if compact else 12
	var pad_v := 4 if compact else 6
	var font_sz := 12 if compact else 13
	btn.set_meta("_iron_base_font_size", font_sz)
	btn.set_meta("_iron_variant", variant)
	btn.set_meta("_iron_compact", compact)
	btn.add_theme_font_size_override("font_size", scaled_font_size(font_sz))
	# 不可用的按钮只留淡字，内边距与常态一致，启用前后不挪位
	btn.add_theme_stylebox_override("disabled", make_box(Color(BG_ELEVATED, 0.35), Color.TRANSPARENT, 4, 1, pad_h, pad_v))
	btn.add_theme_color_override("font_disabled_color", Color(INK_MUTED, 0.6))

	match variant:
		"primary":
			btn.add_theme_stylebox_override("normal", make_box(BRONZE, BRONZE_BRIGHT, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("hover", make_box(BRONZE_BRIGHT, INK_PRIMARY, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("pressed", make_box(BRONZE_DIM, BRONZE, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("disabled", make_box(Color(0.24, 0.20, 0.14, 0.65), BORDER, 4, 1, pad_h, pad_v))
			btn.add_theme_color_override("font_color", INK_INVERSE)
			btn.add_theme_color_override("font_hover_color", INK_INVERSE)
			btn.add_theme_color_override("font_pressed_color", INK_PRIMARY)
			btn.add_theme_color_override("font_disabled_color", INK_MUTED)
			btn.add_theme_font_override("font", get_font(true))
		"danger":
			btn.add_theme_stylebox_override("normal", make_box(RUST_SUBTLE, RUST_BORDER, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("hover", make_box(RUST, RUST_BRIGHT, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("pressed", make_box(Color("#8c3528"), RUST_BRIGHT, 4, 1, pad_h, pad_v))
			btn.add_theme_color_override("font_color", RUST_BRIGHT)
			btn.add_theme_color_override("font_hover_color", INK_PRIMARY)
			btn.add_theme_color_override("font_pressed_color", INK_PRIMARY)
		"danger_quiet":
			# 重复出现的次要危险操作：平时低调，指到才变红
			btn.add_theme_stylebox_override("normal", make_box(Color.TRANSPARENT, Color.TRANSPARENT, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("hover", make_box(RUST_SUBTLE, RUST_BORDER, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("pressed", make_box(RUST, RUST_BRIGHT, 4, 1, pad_h, pad_v))
			btn.add_theme_color_override("font_color", INK_MUTED)
			btn.add_theme_color_override("font_hover_color", RUST_BRIGHT)
			btn.add_theme_color_override("font_pressed_color", INK_PRIMARY)
		"moss":
			btn.add_theme_stylebox_override("normal", make_box(MOSS_SUBTLE, MOSS_BORDER, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("hover", make_box(MOSS, MOSS_BRIGHT, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("pressed", make_box(Color("#45704d"), MOSS_BRIGHT, 4, 1, pad_h, pad_v))
			btn.add_theme_color_override("font_color", MOSS_BRIGHT)
			btn.add_theme_color_override("font_hover_color", INK_INVERSE)
			btn.add_theme_color_override("font_pressed_color", INK_PRIMARY)
		"steel":
			btn.add_theme_stylebox_override("normal", make_box(STEEL_SUBTLE, STEEL_BORDER, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("hover", make_box(STEEL, STEEL_BRIGHT, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("pressed", make_box(Color("#476782"), STEEL_BRIGHT, 4, 1, pad_h, pad_v))
			btn.add_theme_color_override("font_color", STEEL_BRIGHT)
			btn.add_theme_color_override("font_hover_color", INK_INVERSE)
			btn.add_theme_color_override("font_pressed_color", INK_PRIMARY)
		"arcane":
			btn.add_theme_stylebox_override("normal", make_box(ARCANE_SUBTLE, ARCANE_BORDER, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("hover", make_box(ARCANE, ARCANE_BRIGHT, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("pressed", make_box(Color("#694d8a"), ARCANE_BRIGHT, 4, 1, pad_h, pad_v))
			btn.add_theme_color_override("font_color", ARCANE_BRIGHT)
			btn.add_theme_color_override("font_hover_color", INK_INVERSE)
			btn.add_theme_color_override("font_pressed_color", INK_PRIMARY)
		"ghost":
			btn.add_theme_stylebox_override("normal", make_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("hover", make_box(BG_HOVER, BORDER_STRONG, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("pressed", make_box(BG_INSET, BRONZE_DIM, 4, 1, pad_h, pad_v))
			btn.add_theme_color_override("font_color", INK_SECONDARY)
			btn.add_theme_color_override("font_hover_color", INK_PRIMARY)
		"selected":
			# 已选中的选项（税率档位、区块、筛选、地图模式）：表示状态而非待执行操作
			btn.add_theme_stylebox_override("normal", make_box(BRONZE_SUBTLE, BRONZE, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("hover", make_box(BRONZE_SUBTLE, BRONZE_BRIGHT, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("pressed", make_box(BRONZE_SUBTLE, BRONZE_BRIGHT, 4, 1, pad_h, pad_v))
			btn.add_theme_color_override("font_color", BRONZE_BRIGHT)
			btn.add_theme_color_override("font_hover_color", BRONZE_BRIGHT)
			btn.add_theme_color_override("font_pressed_color", BRONZE_BRIGHT)
			btn.add_theme_font_override("font", get_font(true))
		"nav", "nav_active":
			# 导航选中：左侧一道铜条加淡底色，不画整圈边框
			var on := variant == "nav_active"
			for state_name in ["normal", "hover", "pressed"]:
				var box := make_box(BRONZE_SUBTLE if on else (Color.TRANSPARENT if state_name == "normal" else BG_ELEVATED), BRONZE_BRIGHT if on else Color.TRANSPARENT, 3, 0, 11, 8)
				if on:
					box.border_width_left = 3
				btn.add_theme_stylebox_override(state_name, box)
			btn.add_theme_color_override("font_color", BRONZE_BRIGHT if on else INK_SECONDARY)
			btn.add_theme_color_override("font_hover_color", BRONZE_BRIGHT if on else INK_PRIMARY)
			btn.add_theme_font_override("font", get_font(on))
		"amber":
			# 次一级的重要操作：黄铜描边，不填满
			btn.add_theme_stylebox_override("normal", make_box(BRONZE_SUBTLE, BRONZE_DIM, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("hover", make_box(BRONZE_SUBTLE, BRONZE_BRIGHT, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("pressed", make_box(BG_INSET, BRONZE, 4, 1, pad_h, pad_v))
			btn.add_theme_color_override("font_color", BRONZE_BRIGHT)
			btn.add_theme_color_override("font_hover_color", INK_PRIMARY)
		"paper", "paper_ghost":
			# 纸面上的按钮：墨色文字，悬停才加深
			var quiet := variant == "paper_ghost"
			btn.add_theme_stylebox_override("normal", make_box(Color.TRANSPARENT if quiet else PAPER_ALT, Color.TRANSPARENT if quiet else PAPER_EDGE, 3, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("hover", make_box(PAPER_RULE, PAPER_INK_MUTED, 3, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("pressed", make_box(PAPER_EDGE, PAPER_INK_MUTED, 3, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("focus", make_box(PAPER_ALT, PAPER_ACCENT, 3, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("disabled", make_box(Color.TRANSPARENT, Color.TRANSPARENT, 3, 1, pad_h, pad_v))
			btn.add_theme_color_override("font_color", PAPER_INK_SECONDARY if quiet else PAPER_INK)
			btn.add_theme_color_override("font_hover_color", PAPER_INK)
			btn.add_theme_color_override("font_pressed_color", PAPER_INK)
			btn.add_theme_color_override("font_focus_color", PAPER_INK)
			btn.add_theme_color_override("font_disabled_color", Color(PAPER_INK_MUTED, 0.6))
		_:
			btn.add_theme_stylebox_override("normal", make_box(BG_ELEVATED, BORDER_STRONG, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("hover", make_box(BG_HOVER, BRONZE_BORDER, 4, 1, pad_h, pad_v))
			btn.add_theme_stylebox_override("pressed", make_box(BG_INSET, BRONZE, 4, 1, pad_h, pad_v))
			btn.add_theme_color_override("font_color", INK_PRIMARY)
			btn.add_theme_color_override("font_hover_color", BRONZE_BRIGHT)


static func make_badge(text: String, variant: String = "default", custom_border: Color = Color(0, 0, 0, 0)) -> PanelContainer:
	var pc := PanelContainer.new()
	var bg := BG_ELEVATED
	var border := BORDER_STRONG
	var fg := INK_SECONDARY

	match variant:
		"bronze":
			bg = BRONZE_SUBTLE
			border = BRONZE_BORDER
			fg = BRONZE_BRIGHT
		"moss":
			bg = MOSS_SUBTLE
			border = MOSS_BORDER
			fg = MOSS_BRIGHT
		"rust":
			bg = RUST_SUBTLE
			border = RUST_BORDER
			fg = RUST_BRIGHT
		"steel":
			bg = STEEL_SUBTLE
			border = STEEL_BORDER
			fg = STEEL_BRIGHT
		"amber":
			bg = AMBER_SUBTLE
			border = AMBER_BORDER
			fg = AMBER_BRIGHT
		"arcane":
			bg = ARCANE_SUBTLE
			border = ARCANE_BORDER
			fg = ARCANE_BRIGHT

	# 标签只用底色区分，不描边；一屏标签多时，边框最抢眼
	border.a = 0.0
	if custom_border.a > 0.01:
		border = custom_border
		fg = INK_PRIMARY
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	pc.add_theme_stylebox_override("panel", make_box(bg, border, 3, 1, 6, 2))
	var lbl := Label.new()
	lbl.text = text
	lbl.set_meta("_iron_base_font_size", 12)
	lbl.add_theme_font_size_override("font_size", scaled_font_size(12))
	lbl.add_theme_color_override("font_color", fg)
	pc.add_child(lbl)
	return pc


static func make_label(text: String, font_size: int = 13, color: Color = INK_BODY, bold: bool = false, wrap: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.set_meta("_iron_base_font_size", font_size)
	lbl.add_theme_font_size_override("font_size", scaled_font_size(font_size))
	lbl.add_theme_color_override("font_color", color)
	if bold:
		lbl.add_theme_font_override("font", get_font(true))
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return lbl


static func make_section(title: String, right_control: Control = null) -> Dictionary:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", make_box(BG_PANEL, Color.TRANSPARENT, 5, 0, 14, 12))
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	var title_lbl := make_label(title, 14, INK_PRIMARY, true)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_lbl)
	if right_control != null:
		head.add_child(right_control)
	root.add_child(head)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	root.add_child(body)

	return { "panel": panel, "head": head, "body": body }


# 浅色纸面。先照常搭好内容，再用 to_paper() 把深色主题的墨色、按钮和分隔线换成纸面配色。
static func make_paper(pad_h: int = 16, pad_v: int = 14) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", make_box(PAPER, PAPER_EDGE, 2, 1, pad_h, pad_v))
	return panel


static func paper_color(color: Color) -> Color:
	match color:
		INK_PRIMARY, INK_BODY:
			return PAPER_INK
		INK_SECONDARY:
			return PAPER_INK_SECONDARY
		INK_MUTED:
			return PAPER_INK_MUTED
		BRONZE, BRONZE_BRIGHT, BRONZE_DIM:
			return PAPER_ACCENT
		MOSS, MOSS_BRIGHT:
			return PAPER_GOOD
		RUST, RUST_BRIGHT:
			return PAPER_BAD
		AMBER, AMBER_BRIGHT:
			return PAPER_WARN
		STEEL, STEEL_BRIGHT:
			return PAPER_STEEL
		ARCANE, ARCANE_BRIGHT:
			return PAPER_ARCANE
	return color


static func to_paper(node: Node) -> void:
	if node is Label:
		var label := node as Label
		label.add_theme_color_override("font_color", paper_color(label.get_theme_color("font_color") if label.has_theme_color_override("font_color") else INK_BODY))
	elif node is Button and node.has_meta("_iron_variant"):
		var variant := str(node.get_meta("_iron_variant"))
		if variant != "primary" and not variant.begins_with("paper"):
			var tone := paper_color((node as Button).get_theme_color("font_color"))
			style_button(node as Button, "paper_ghost" if variant in ["ghost", "danger_quiet"] else "paper", bool(node.get_meta("_iron_compact")))
			if tone in [PAPER_GOOD, PAPER_BAD, PAPER_WARN, PAPER_STEEL]:
				(node as Button).add_theme_color_override("font_color", tone)
			if variant == "selected":
				node.add_theme_stylebox_override("normal", make_box(PAPER_RULE, PAPER_ACCENT, 3, 1, 8, 4))
				node.add_theme_font_override("font", get_font(true))
	elif node is PanelContainer and node.has_theme_stylebox_override("panel"):
		# 深色内衬改成略深的纸色；只有表示好坏的描边保留。
		var dark := (node as Control).get_theme_stylebox("panel") as StyleBoxFlat
		if dark != null and (dark.bg_color.a < 0.5 or dark.bg_color.get_luminance() < 0.4):
			var sheet := dark.duplicate() as StyleBoxFlat
			sheet.bg_color = Color(PAPER_ALT, 0.0 if dark.bg_color.a == 0.0 else 1.0)
			var rim := paper_color(Color(dark.border_color, 1.0))
			sheet.border_color = rim if rim in [PAPER_GOOD, PAPER_BAD, PAPER_WARN, PAPER_ACCENT] else Color.TRANSPARENT
			node.add_theme_stylebox_override("panel", sheet)
	elif node is HSeparator:
		var rule := StyleBoxFlat.new()
		rule.bg_color = PAPER_RULE
		rule.content_margin_top = 1
		(node as Control).add_theme_stylebox_override("separator", rule)
	elif node is ScrollContainer:
		var bar := (node as ScrollContainer).get_v_scroll_bar()
		bar.add_theme_stylebox_override("scroll", make_box(PAPER_ALT, Color.TRANSPARENT, 2, 0, 2, 2))
		bar.add_theme_stylebox_override("grabber", make_box(PAPER_EDGE, Color.TRANSPARENT, 3, 0, 2, 2))
		for state_name: String in ["grabber_highlight", "grabber_pressed"]:
			bar.add_theme_stylebox_override(state_name, make_box(PAPER_INK_MUTED, Color.TRANSPARENT, 3, 0, 2, 2))
	elif node is SeverityGlyph:
		(node as SeverityGlyph).on_paper = true
	for child in node.get_children():
		to_paper(child)


# 警告同时给出图标和文字，形状随级别变化，不只靠颜色区分。
static func severity_color(severity: String) -> Color:
	return RUST_BRIGHT if severity == "danger" else (AMBER_BRIGHT if severity == "warning" else INK_SECONDARY)


static func make_alert(text: String, severity: String = "danger", font_size: int = TYPE_SECONDARY, wrap: bool = true) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glyph := SeverityGlyph.new()
	glyph.severity = severity
	glyph.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if wrap else Control.SIZE_SHRINK_CENTER
	row.add_child(glyph)
	var label := make_label(text, font_size, severity_color(severity), severity == "danger", wrap)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row


# 右对齐的数字格，配合等宽数字让上下行按位对齐。
static func make_number(text: String, font_size: int = TYPE_BODY, color: Color = INK_BODY, bold: bool = false) -> Label:
	var label := make_label(text, font_size, color, bold)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return label


static func clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


static func fmt_signed(val: float) -> String:
	var r := int(round(val))
	if r > 0:
		return "+%d" % r
	return "%d" % r


static func delta_color(val: float) -> Color:
	var r := int(round(val))
	if r > 0:
		return MOSS_BRIGHT
	if r < 0:
		return RUST_BRIGHT
	return INK_MUTED


static func res_short(key: String) -> String:
	var lore: Dictionary = WorldLore.RESOURCE_LORE.get(key, {})
	if lore.has("short"):
		return str(lore["short"])
	if lore.has("shortName"):
		return str(lore["shortName"])
	return str(lore.get("name", key))


static func res_name(key: String) -> String:
	var lore: Dictionary = WorldLore.RESOURCE_LORE.get(key, {})
	return str(lore.get("name", key))


static func format_cost(cost: Dictionary, mult: float = 1.0) -> String:
	if cost.is_empty():
		return "无"
	var parts: Array[String] = []
	for key in GameConstants.RESOURCE_KEYS:
		if cost.has(key):
			var val := int(ceil(float(cost[key]) * mult))
			if val > 0:
				parts.append("%d%s" % [val, res_short(str(key))])
	for key in cost.keys():
		if not GameConstants.RESOURCE_KEYS.has(key):
			var val := int(ceil(float(cost[key]) * mult))
			if val > 0:
				parts.append("%d%s" % [val, res_short(str(key))])
	return " · ".join(parts) if parts.size() > 0 else "无"


static func can_afford(state: Dictionary, cost: Dictionary, mult: float = 1.0) -> bool:
	var resources: Dictionary = state.get("resources", {})
	for key in cost.keys():
		var need := int(ceil(float(cost[key]) * mult))
		if need > 0 and float(resources.get(key, 0.0)) < float(need):
			return false
	return true


static func get_node_yields(node_type: String) -> Dictionary:
	var raw: Variant = GameConstants.NODE_YIELDS.get(node_type, {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw
	if d.has("yields") and typeof(d["yields"]) == TYPE_DICTIONARY:
		return d["yields"]
	var out: Dictionary = {}
	for k in d.keys():
		if GameConstants.RESOURCE_KEYS.has(k):
			out[k] = d[k]
	return out


static func can_node_expand_district(node_type: String) -> bool:
	var raw: Variant = GameConstants.NODE_YIELDS.get(node_type, {})
	if typeof(raw) == TYPE_DICTIONARY:
		var d: Dictionary = raw
		if d.has("canExpandDistrict"):
			return bool(d["canExpandDistrict"])
	return node_type != "none"


static func format_gold_breakdown_tooltip(ledger: Dictionary) -> String:
	var gb: Dictionary = ledger.get("goldBreakdown", {})
	if gb.is_empty():
		return ""
	var inc: Dictionary = gb.get("income", {})
	var exp: Dictionary = gb.get("expenses", {})
	var lines: Array[String] = ["【国库月度收支明细】"]
	var inc_parts: Array[String] = []
	if int(inc.get("territory", 0)) > 0: inc_parts.append("地块产出 +%d" % int(inc.get("territory", 0)))
	if int(inc.get("buildings", 0)) > 0: inc_parts.append("建筑税收 +%d" % int(inc.get("buildings", 0)))
	if int(inc.get("industry", 0)) > 0: inc_parts.append("商栈炼金 +%d" % int(inc.get("industry", 0)))
	if int(inc.get("seaTrade", 0)) > 0: inc_parts.append("海运实收 +%d" % int(inc.seaTrade))
	var tp_g := int(inc.get("tradePacts", 0))
	if tp_g > 0:
		var tp_items: Array = gb.get("tradePactItems", [])
		var tp_names: Array[String] = []
		for item_var in tp_items:
			if item_var is Dictionary:
				var item: Dictionary = item_var
				tp_names.append("%s+%d(%d%%)" % [str(item.get("name", "")), int(item.get("gold", 0)), int(item.get("efficiencyPct", 100))])
		inc_parts.append("通商协定 +%d（%s）" % [tp_g, "、".join(tp_names)] if not tp_names.is_empty() else "通商协定 +%d" % tp_g)
	if int(inc.get("tribute", 0)) > 0: inc_parts.append("臣属岁贡 +%d" % int(inc.get("tribute", 0)))
	if int(inc.get("warTax", 0)) > 0: inc_parts.append("战争税 +%d" % int(inc.get("warTax", 0)))
	if int(inc.get("dividends", 0)) > 0: inc_parts.append("股市分红 +%d" % int(inc.get("dividends", 0)))
	if int(inc.get("companies", 0)) > 0: inc_parts.append("公司分红与企业税 +%d" % int(inc.get("companies", 0)))
	lines.append("收入：" + (" · ".join(inc_parts) if not inc_parts.is_empty() else "0"))
	var exp_parts: Array[String] = []
	if int(exp.get("buildings", 0)) > 0: exp_parts.append("建筑维护 -%d" % int(exp.get("buildings", 0)))
	if int(exp.get("officers", 0)) > 0: exp_parts.append("官僚俸禄 -%d" % int(exp.get("officers", 0)))
	if int(exp.get("army", 0)) > 0:
		var fl_pct := int(gb.get("forceLimitMultPct", 100))
		exp_parts.append("军团军饷 -%d%s" % [int(exp.get("army", 0)), ("(超编×%.2f)" % (float(fl_pct) / 100.0)) if fl_pct > 100 else ""])
	if int(exp.get("navy", 0)) > 0: exp_parts.append("舰队维护 -%d" % int(exp.navy))
	if int(exp.get("admin", 0)) > 0: exp_parts.append("疆域行政 -%d" % int(exp.get("admin", 0)))
	if int(exp.get("interest", 0)) > 0: exp_parts.append("融资利息 -%d" % int(exp.get("interest", 0)))
	lines.append("支出：" + (" · ".join(exp_parts) if not exp_parts.is_empty() else "0"))
	var net_g := int((ledger.get("net", {}) as Dictionary).get("gold", 0))
	lines.append("月净变动：%s" % fmt_signed(float(net_g)))
	lines.append_array(EconomyEngine.sea_supply_lines(ledger))
	if int(ledger.get("seaTrade", {}).get("lost", 0)) > 0:
		lines.append("本月被劫货值 %d 金，未从国库扣款" % ledger.seaTrade.lost)
	if int(ledger.get("seaTrade", {}).get("shortfall", 0)) > 0:
		lines.append("本月有 %d 金未能支付，海运货款在维护费结算后到账" % ledger.seaTrade.shortfall)
	return "\n".join(lines)


static func format_gold_breakdown_compact(ledger: Dictionary) -> String:
	var gb: Dictionary = ledger.get("goldBreakdown", {})
	if gb.is_empty():
		return ""
	var inc: Dictionary = gb.get("income", {})
	var exp: Dictionary = gb.get("expenses", {})
	var ip: Array[String] = []
	if int(inc.get("territory", 0)) > 0: ip.append("地+%d" % int(inc.get("territory", 0)))
	if int(inc.get("buildings", 0)) > 0: ip.append("建+%d" % int(inc.get("buildings", 0)))
	if int(inc.get("industry", 0)) > 0: ip.append("市+%d" % int(inc.get("industry", 0)))
	if int(inc.get("tradePacts", 0)) > 0: ip.append("商+%d" % int(inc.get("tradePacts", 0)))
	if int(inc.get("seaTrade", 0)) > 0: ip.append("海运+%d" % int(inc.seaTrade))
	if int(inc.get("tribute", 0)) > 0: ip.append("贡+%d" % int(inc.get("tribute", 0)))
	if int(inc.get("warTax", 0)) > 0: ip.append("战税+%d" % int(inc.get("warTax", 0)))
	if int(inc.get("dividends", 0)) > 0: ip.append("股息+%d" % int(inc.get("dividends", 0)))
	if int(inc.get("companies", 0)) > 0: ip.append("公司+%d" % int(inc.get("companies", 0)))
	var ep: Array[String] = []
	if int(exp.get("buildings", 0)) > 0: ep.append("建-%d" % int(exp.get("buildings", 0)))
	if int(exp.get("officers", 0)) > 0: ep.append("俸-%d" % int(exp.get("officers", 0)))
	if int(exp.get("army", 0)) > 0: ep.append("军-%d" % int(exp.get("army", 0)))
	if int(exp.get("navy", 0)) > 0: ep.append("舰-%d" % int(exp.navy))
	if int(exp.get("admin", 0)) > 0: ep.append("政-%d" % int(exp.get("admin", 0)))
	if int(exp.get("interest", 0)) > 0: ep.append("息-%d" % int(exp.get("interest", 0)))
	return "金收：%s ｜ 支：%s" % [" ".join(ip) if not ip.is_empty() else "0", " ".join(ep) if not ep.is_empty() else "0"]


static func format_timestamp_ms(ts_ms: int) -> String:
	if ts_ms <= 0:
		return "未知时间"
	# 存档时间戳为 UTC，按系统时区换算为本地时间显示
	var unix_sec := int(ts_ms / 1000) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(unix_sec)
	return "%04d-%02d-%02d %02d:%02d" % [
		int(dt.get("year", 2026)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
	]


static func make_save_pager(caption: String, occupied: Dictionary, current: int, select_page: Callable) -> HFlowContainer:
	var pager := HFlowContainer.new()
	pager.add_theme_constant_override("h_separation", 6)
	var label := make_label(caption, 12, INK_SECONDARY)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pager.add_child(label)
	var previous := Button.new()
	previous.text = "上一页"
	previous.disabled = current == 0
	style_button(previous, "ghost", true)
	previous.pressed.connect(select_page.bind(current - 1))
	pager.add_child(previous)
	for page in range(SaveManager.page_count()):
		var slots := SaveManager.slots_for_page(page)
		var used := 0
		for slot_id in slots:
			if occupied.has(slot_id):
				used += 1
		var button := Button.new()
		button.text = "第 %d 页 (%d/%d)" % [page + 1, used, slots.size()]
		style_button(button, "selected" if current == page else "default", true)
		button.pressed.connect(select_page.bind(page))
		pager.add_child(button)
	var next := Button.new()
	next.text = "下一页"
	next.disabled = current == SaveManager.page_count() - 1
	style_button(next, "ghost", true)
	next.pressed.connect(select_page.bind(current + 1))
	pager.add_child(next)
	return pager


static func slot_display_name(slot_id: String, verbose: bool = false) -> String:
	if slot_id == "autosave":
		return "自动档案（每月结束自动保存）" if verbose else "自动档案"
	if slot_id.begins_with("slot_"):
		var num := slot_id.substr(5)
		return ("手动档案槽 %s" % num) if verbose else ("档案槽 %s" % num)
	return slot_id

# 危险为实心三角，提醒为空心菱形，普通待办为圆点。
class SeverityGlyph extends Control:
	var severity := "danger"
	var on_paper := false

	func _init() -> void:
		custom_minimum_size = Vector2(14, 18)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var unit := size.x / 14.0
		var tone := IronTheme.severity_color(severity)
		var mark := IronTheme.BG_VOID
		if on_paper:
			tone = IronTheme.paper_color(tone)
			mark = IronTheme.PAPER
		draw_set_transform(size * 0.5, 0.0, Vector2.ONE * unit)
		match severity:
			"danger":
				draw_colored_polygon(PackedVector2Array([Vector2(0, -6.5), Vector2(7, 6), Vector2(-7, 6)]), tone)
				draw_line(Vector2(0, -2.5), Vector2(0, 2), mark, 1.8)
				draw_circle(Vector2(0, 4.2), 1.0, mark)
			"warning":
				draw_polyline(PackedVector2Array([Vector2(0, -6), Vector2(6, 0), Vector2(0, 6), Vector2(-6, 0), Vector2(0, -6)]), tone, 1.6, true)
				draw_line(Vector2(0, -2.8), Vector2(0, 0.8), tone, 1.6)
				draw_circle(Vector2(0, 2.8), 0.9, tone)
			_:
				draw_circle(Vector2.ZERO, 2.5, tone)


# 菜单专用浮雕按钮，流光只在交互期间重绘。
class ForgedButton extends Button:
	var primary := false
	var phase := 0.0

	func _init(caption: String, action: Callable, main := false) -> void:
		text = caption
		primary = main
		pressed.connect(action)
		custom_minimum_size = Vector2(352, 66 if main else 58)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		add_theme_font_override("font", IronTheme.get_font(true))
		var base_sz := 22 if main else 18
		set_meta("_iron_base_font_size", base_sz)
		add_theme_font_size_override("font_size", IronTheme.scaled_font_size(base_sz))
		for state in ["normal", "hover", "pressed", "focus"]:
			var box := IronTheme.make_box(Color("#b98749") if main else Color("#202328"), IronTheme.BRONZE if main else IronTheme.BRONZE_BORDER, 2, 1, 8, 6)
			if state == "focus":
				box.draw_center = false
				box.border_color = Color("#ffdf99")
			else:
				box.shadow_size = 7
				box.shadow_offset = Vector2(0, 4)
				box.shadow_color = Color(0,0,0,0.42)
				if state == "hover":
					box.bg_color = box.bg_color.lightened(0.13)
				elif state == "pressed":
					box.bg_color = box.bg_color.darkened(0.18)
			add_theme_stylebox_override(state, box)
			add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", Color("#22180e") if main else IronTheme.INK_PRIMARY)
		set_process(false)
		mouse_entered.connect(_shine)
		focus_entered.connect(_shine)

	func _shine() -> void:
		phase = 0
		set_process(true)

	func _process(delta: float) -> void:
		phase = minf(1, phase + delta * 1.25)
		queue_redraw()
		set_process(phase < 1)

	func _draw() -> void:
		var light := Color(1,0.86,0.58,0.65 if primary else 0.32)
		draw_rect(Rect2(Vector2(4,4), size - Vector2(8,8)), light, false)
		draw_line(Vector2(1,2), Vector2(size.x-1,2), light, 2)
		draw_line(Vector2(1,size.y-2), size-Vector2(1,2), Color(0,0,0,0.48), 3)
		for x in [25.0, size.x-25]:
			var p := Vector2(x, size.y/2)
			draw_set_transform(p, PI/4)
			draw_rect(Rect2(-4,-4,8,8), light, false)
			draw_rect(Rect2(-2,-2,4,4), light)
		draw_set_transform(Vector2.ZERO)
		if is_processing():
			var x := lerpf(-50, size.x+50, phase)
			for i in range(-44,45,2):
				var px := x + i
				if px > 3 and px < size.x-3:
					draw_line(Vector2(px,3),Vector2(px,size.y-3),Color(1,0.86,0.6,0.19*(1-absf(i)/44)),2)
