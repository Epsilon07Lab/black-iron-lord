extends VBoxContainer
## 由已探索海格即时装订。图样去重，不列未发现的海兽，也不向战役写入收集进度。
const Art = preload("res://scripts/map/sea_chart_art.gd")
const Lore = preload("res://scripts/map/sea_chart_lore.gd")
const VELLUM := Color("f2d699")
const WASH := Color("93c7c4")

var _plate := Plate.new()
var _title := IronTheme.make_label("", 20, VELLUM, true)
var _caption := IronTheme.make_label("", 12, WASH)
var _story := IronTheme.make_label("", 14, IronTheme.INK_BODY, false, true)
var _stamps := {}
var _shown := -1
var _location := ""
var _coin: TextureButton


static func page_width(count: int) -> float:
	if count == 0: return 370.0
	return 480.0 if count <= 9 else 592.0


# 罗盘刻度衬底与原图分层，按当前面板尺寸绘制，避免头像在高清屏二次放大。
class Plate extends Control:
	const CORNERS = preload("res://assets/illuminated/corners.png")
	var sprite := -1

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func _draw() -> void:
		var mid := size * 0.5
		var radius := minf(mid.x, mid.y)
		var gold := Color("c6a368")
		var line := maxf(1.0, IronTheme.ui_scale * 0.7)
		var ink := Color("17353c")
		draw_rect(Rect2(Vector2.ZERO, size), ink)
		for side in [-1, 1]:
			var end := mid + Vector2(side * mid.x, 0)
			for i in range(-3, 4):
				draw_line(mid, end + Vector2(0, i * radius / 3.0), Color(gold, 0.19), line, true)
		for r in [0.68, 0.89, 0.95]:
			draw_arc(mid, radius * r, 0, TAU, 96, Color(gold, 0.49), line, true)
		for i in 48:
			var axis := Vector2.from_angle(TAU * i / 48.0)
			var tick := 0.83 if i % 6 == 0 else 0.89
			draw_line(mid + axis * radius * tick, mid + axis * radius * 0.95, Color(gold, 0.68), line, true)
		if radius > IronTheme.px(70):
			draw_rect(Rect2(Vector2.ZERO, size).grow(-line), Color(gold, 0.55), false, line)
			var leaf := Vector2.ONE * radius * 0.32
			var half := CORNERS.get_size() * 0.5
			for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
				draw_texture_rect_region(CORNERS, Rect2((size - leaf) * corner, leaf), Rect2(corner * half, half), Color(1, 1, 1, 0.78))
		var rect := Art.region(sprite) if sprite >= 0 else Rect2(Art.MARITIME.get_size() * Vector2(0.50, 0.75), Art.MARITIME.get_size() * 0.25)
		var extent := rect.size * (radius * 1.86 / maxf(rect.size.x, rect.size.y))
		var chart := Rect2(mid - extent * 0.5, extent)
		draw_texture_rect_region(Art.sheet(sprite) if sprite >= 0 else Art.MARITIME, chart, rect)


static func card(item: Dictionary, browse: Callable) -> Control:
	var sprite: int = item.sprite
	var entry: Dictionary = Lore.ENTRIES[sprite]
	var box := VBoxContainer.new()
	box.name = "SeaChartNote"
	box.add_theme_constant_override("separation", 5)
	var plate := Plate.new()
	plate.sprite = sprite
	plate.custom_minimum_size.y = 105
	box.add_child(plate)
	box.add_child(IronTheme.make_label(entry.name, 16, VELLUM, true))
	box.add_child(IronTheme.make_label("%s · %s" % [item.region, Art.category(sprite)], 11, WASH, false, true))
	box.add_child(IronTheme.make_label(entry.story, 12, IronTheme.INK_BODY, false, true))
	var page := Button.new()
	page.name = "BrowseSeaChart"
	page.text = "翻阅海图见闻"
	IronTheme.style_button(page, "steel", true)
	page.pressed.connect(browse.bind(item, page))
	box.add_child(page)
	return box


func open(entries: Dictionary, current: Dictionary, dismiss: Callable, locate: Callable) -> void:
	name = "SeaChartBook"
	add_theme_constant_override("separation", 10)
	var top := HBoxContainer.new()
	add_child(top)
	var heading := IronTheme.make_label("万海奇谭", 21, VELLUM, true)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	var close := Button.new()
	close.name = "CloseSeaChart"
	close.text = "合上"
	IronTheme.style_button(close, "ghost", true)
	close.pressed.connect(dismiss)
	top.add_child(close)
	_plate.custom_minimum_size = Vector2(230, 196)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	add_child(body)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(page)
	page.add_child(_plate)
	if entries.has(Art.WHITE_WHALE):
		_attach_doubloon()
	_title.name = "SeaChartName"
	page.add_child(_title)
	page.add_child(_caption)
	_story.name = "SeaChartStory"
	page.add_child(_story)
	if entries.is_empty():
		_title.text = "海图待绘"
		_caption.hide()
		_story.text = "沿海探索，遇见的生灵与遗迹会绘入这本见闻。"
		close.grab_focus()
		return

	# 翻阅长短不同的见闻时保持按钮网格原位。
	_story.custom_minimum_size.y = 108
	if locate.is_valid():
		var find := Button.new()
		find.name = "LocateSeaChart"
		find.text = "在海图上查看"
		find.tooltip_text = "前往已探明的海域，保留当前选格与命令"
		IronTheme.style_button(find, "steel", true)
		find.pressed.connect(func() -> void: locate.call(_location))
		page.add_child(find)
	var catalog := VBoxContainer.new()
	catalog.add_theme_constant_override("separation", 9)
	body.add_child(catalog)
	catalog.add_child(IronTheme.make_label("海图见闻  ·  已绘 %d 种" % entries.size(), 13, WASH, true))
	var grid := GridContainer.new()
	grid.columns = 3 if entries.size() <= 9 else 6
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	catalog.add_child(grid)
	var ids := entries.keys()
	ids.sort()
	var first: Dictionary = entries[ids[0]]
	for id: int in ids:
		var item: Dictionary = entries[id]
		if Art.is_legend(id) and not Art.is_legend(first.sprite): first = item
		var button := Button.new()
		button.name = "SeaStamp_%d" % id
		button.tooltip_text = Lore.ENTRIES[id].name
		button.icon = Art.portrait(id)
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		button.custom_minimum_size = Vector2(43, 43)
		IronTheme.style_button(button, "default", true)
		button.pressed.connect(_read.bind(item))
		grid.add_child(button)
		_stamps[id] = button
	_read(first if current.is_empty() else current)
	close.grab_focus()


func _attach_doubloon() -> void:
	_coin = TextureButton.new()
	_coin.name = "Doubloon"
	_coin.toggle_mode = true
	_coin.ignore_texture_size = true
	_coin.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_coin.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_coin.texture_normal = Art.doubloon_face(false)
	_coin.texture_pressed = Art.doubloon_face(true)
	_plate.add_child(_coin)
	_coin.anchor_left = 0.78
	_coin.anchor_top = 0.65
	_coin.anchor_right = 0.98
	_coin.anchor_bottom = 0.92
	_coin.toggled.connect(_show_story)


func _show_story(reverse: bool) -> void:
	var entry: Dictionary = Lore.ENTRIES[_shown]
	var text: Dictionary = entry.reverse if reverse else entry
	_title.text = text.name
	_story.text = text.story
	if _shown == Art.WHITE_WHALE:
		_coin.tooltip_text = "翻回正面" if reverse else "金币的边缘微微翘起。"


func _read(item: Dictionary) -> void:
	if _shown >= 0: IronTheme.style_button(_stamps[_shown], "default", true)
	_shown = item.sprite
	_location = item.id
	IronTheme.style_button(_stamps[_shown], "selected", true)
	_plate.sprite = _shown
	_plate.queue_redraw()
	_caption.text = "%s · %s   (%s)" % [item.region, Art.category(_shown), _location]
	if _coin != null:
		_coin.visible = _shown == Art.WHITE_WHALE
		_coin.set_pressed_no_signal(false)
	_show_story(false)
