class_name IronTheme
extends RefCounted

# ============================================================================
# 《黑铁领主》V0.3.1 铸铁青铜与微光羊皮纸 视觉主题与组件样式工厂
# ============================================================================

const BG_VOID := Color("#0e0d0c")
const BG_DESK := Color("#141311")
const BG_PANEL := Color("#1b1916")
const BG_ELEVATED := Color("#24211c")
const BG_HOVER := Color("#2c2822")
const BG_INSET := Color("#11100e")
const BG_PARCHMENT := Color("#211d17")
const BG_SCRIM := Color(0.035, 0.031, 0.027, 0.80)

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
const AMBER_SUBTLE := Color(0.769, 0.529, 0.231, 0.18)
const AMBER_BORDER := Color(0.769, 0.529, 0.231, 0.46)

const ARCANE := Color("#8f6eb5")
const ARCANE_BRIGHT := Color("#b292d8")
const ARCANE_SUBTLE := Color(0.561, 0.431, 0.710, 0.18)
const ARCANE_BORDER := Color(0.561, 0.431, 0.710, 0.48)

const BORDER := Color("#2e2923")
const BORDER_STRONG := Color("#433b31")
const BORDER_SUBTLE := Color("#24201b")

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
static var _font_oversampling: float = 1.0
static var _cached_icons: Dictionary = {}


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
	# 正文最小 12 号，更小的字长时间看会累
	return clampi(maxi(base_size, 12) + _font_size_delta, 11, 32)


static func apply_font_size_recursive(node: Node) -> void:
	if node == null:
		return
	if node is Control:
		var ctrl := node as Control
		if ctrl.has_meta("_iron_base_font_size"):
			var base_sz := int(ctrl.get_meta("_iron_base_font_size"))
			ctrl.add_theme_font_size_override("font_size", scaled_font_size(base_sz))
	for child in node.get_children():
		apply_font_size_recursive(child)


static func apply_font_clarity(f: SystemFont) -> void:
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	# 分数 UI 缩放时 SystemFont 默认按 1x 栅格化后再拉伸，字形会发虚；
	# 按最终画布缩放做字形体素采样，保持灰阶抗锯齿，不引入 LCD 彩边。
	f.hinting = TextServer.HINTING_NORMAL
	f.disable_embedded_bitmaps = true
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	f.oversampling = maxf(0.1, _font_oversampling)


static func set_font_oversampling(scale: float) -> void:
	_font_oversampling = maxf(0.1, scale)
	if _cached_regular_font != null:
		apply_font_clarity(_cached_regular_font)
	if _cached_bold_font != null:
		apply_font_clarity(_cached_bold_font)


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
	theme.set_stylebox("panel", "PanelContainer", make_box(BG_PANEL, BORDER, 6, 1, 10, 8))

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
	sep.content_margin_bottom = 1
	theme.set_stylebox("separator", "HSeparator", sep)
	theme.set_stylebox("separator", "VSeparator", sep)

	# Tooltip
	theme.set_stylebox("panel", "TooltipPanel", make_box(BG_VOID, BRONZE_BORDER, 4, 1, 8, 6))
	theme.set_color("font_color", "TooltipLabel", INK_PRIMARY)
	theme.set_font("font", "TooltipLabel", font)
	theme.set_font_size("font_size", "TooltipLabel", scaled_font_size(12))

	return theme


static func style_button(btn: Button, variant: String = "default", compact: bool = false) -> void:
	var pad_h := 8 if compact else 12
	var pad_v := 4 if compact else 6
	var font_sz := 12 if compact else 13
	btn.set_meta("_iron_base_font_size", font_sz)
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
		"nav":
			btn.add_theme_stylebox_override("normal", make_box(Color(0, 0, 0, 0), Color.TRANSPARENT, 5, 1, 10, 8))
			btn.add_theme_stylebox_override("hover", make_box(BG_ELEVATED, BORDER_STRONG, 5, 1, 10, 8))
			btn.add_theme_stylebox_override("pressed", make_box(BG_PARCHMENT, BRONZE_BORDER, 5, 1, 10, 8))
			btn.add_theme_color_override("font_color", INK_SECONDARY)
			btn.add_theme_color_override("font_hover_color", INK_PRIMARY)
		"nav_active":
			btn.add_theme_stylebox_override("normal", make_box(BRONZE_SUBTLE, BRONZE, 5, 1, 10, 8))
			btn.add_theme_stylebox_override("hover", make_box(BRONZE_SUBTLE, BRONZE_BRIGHT, 5, 1, 10, 8))
			btn.add_theme_stylebox_override("pressed", make_box(BRONZE_SUBTLE, BRONZE_BRIGHT, 5, 1, 10, 8))
			btn.add_theme_color_override("font_color", BRONZE_BRIGHT)
			btn.add_theme_color_override("font_hover_color", BRONZE_BRIGHT)
			btn.add_theme_font_override("font", get_font(true))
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
			fg = AMBER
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
	panel.add_theme_stylebox_override("panel", make_box(BG_PANEL, BORDER_SUBTLE, 6, 1, 14, 12))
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


static func get_market_buy_price(res_key: String) -> float:
	var entry: Variant = GameConstants.RESOURCE_MARKET_PRICES.get(res_key, 2.0)
	if typeof(entry) == TYPE_INT or typeof(entry) == TYPE_FLOAT:
		return float(entry)
	if typeof(entry) == TYPE_DICTIONARY:
		var d: Dictionary = entry
		return float(d.get("buy", 2.0))
	return 2.0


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
	if int(exp.get("admin", 0)) > 0: exp_parts.append("疆域行政 -%d" % int(exp.get("admin", 0)))
	if int(exp.get("interest", 0)) > 0: exp_parts.append("融资利息 -%d" % int(exp.get("interest", 0)))
	lines.append("支出：" + (" · ".join(exp_parts) if not exp_parts.is_empty() else "0"))
	var net_g := int((ledger.get("net", {}) as Dictionary).get("gold", 0))
	lines.append("月净变动：%s" % fmt_signed(float(net_g)))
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
	if int(inc.get("tribute", 0)) > 0: ip.append("贡+%d" % int(inc.get("tribute", 0)))
	if int(inc.get("warTax", 0)) > 0: ip.append("战税+%d" % int(inc.get("warTax", 0)))
	if int(inc.get("dividends", 0)) > 0: ip.append("股息+%d" % int(inc.get("dividends", 0)))
	if int(inc.get("companies", 0)) > 0: ip.append("公司+%d" % int(inc.get("companies", 0)))
	var ep: Array[String] = []
	if int(exp.get("buildings", 0)) > 0: ep.append("建-%d" % int(exp.get("buildings", 0)))
	if int(exp.get("officers", 0)) > 0: ep.append("俸-%d" % int(exp.get("officers", 0)))
	if int(exp.get("army", 0)) > 0: ep.append("军-%d" % int(exp.get("army", 0)))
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
