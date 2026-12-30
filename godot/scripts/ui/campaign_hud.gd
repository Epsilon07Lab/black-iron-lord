class_name CampaignHud
extends Control

## 地图只在卡片实际占用的矩形阻挡鼠标。按钮复用主场景的跳转和地图自身的指令。
signal navigate(target: Dictionary)
signal pin_changed(pinned: bool)

var forces := CampaignForces.new()
var advice := PanelContainer.new()
var path := PanelContainer.new()
var drawer := VBoxContainer.new()
var details := VBoxContainer.new()
var armies := VBoxContainer.new()
var _drawer_head := PanelContainer.new()
var _section: Label
var _switch := Button.new()
var _pin := Button.new()
var _advice_list := VBoxContainer.new()
var _advice_scroll := ScrollContainer.new()
var _advice_title: Label
var _advisor := Button.new()
var _fold := Button.new()
var _more := Button.new()
var _folded := false
var _expanded := false
var _dragging := false
var _drag_offset := Vector2.ZERO
var _custom_pos := Vector2(-1, -1)
var _map: HexMapView
var _prefs: Dictionary
var _layout_pending := false
var _slide: Tween
var _slide_offset := 0.0
var _fade: Tween


func _frame(pad_x: int, pad_y: int, opacity := 0.89) -> StyleBoxFlat:
	var style := IronTheme.make_box(Color(IronTheme.BG_PANEL, opacity), IronTheme.BRONZE_BORDER, 6, 1, pad_x, pad_y)
	style.shadow_color = Color(0, 0, 0, 0.25)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 2)
	return style


func setup(view: HexMapView, prefs: Dictionary) -> void:
	_map = view
	name = "CampaignHud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	path.name = "PathCard"
	path.add_theme_stylebox_override("panel", _frame(10, 7))
	add_child(path)
	_build_advice()
	_build_drawer()
	add_child(forces)
	forces.setup(view)
	forces.roster_requested.connect(open_roster)
	forces.layout_changed.connect(queue_layout)
	_map.watch_overlay_layout(queue_layout, [advice, path, drawer, forces])
	_map.empty_map_clicked.connect(_dismiss)
	resized.connect(queue_layout)
	visibility_changed.connect(queue_layout)
	for control: Control in [path, _advice_list, advice, forces, drawer]:
		control.minimum_size_changed.connect(queue_layout)
	apply_preferences(prefs)


func _build_advice() -> void:
	advice.name = "AdviceCard"
	advice.add_theme_stylebox_override("panel", _frame(9, 6, 0.84))
	add_child(advice)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	advice.add_child(body)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 2)
	body.add_child(title_row)
	_advice_title = IronTheme.make_label("本月建议", 14, IronTheme.BRONZE_BRIGHT, true)
	_advice_title.name = "AdviceHandle"
	_advice_title.mouse_filter = Control.MOUSE_FILTER_STOP
	_advice_title.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_advice_title.tooltip_text = "拖动调整位置，双击复位"
	_advice_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_advice_title.gui_input.connect(_drag_advice)
	title_row.add_child(_advice_title)
	_advisor.name = "CouncilAdvice"
	_advisor.pressed.connect(func() -> void: navigate.emit({"page":"advisors"}))
	title_row.add_child(_advisor)
	_fold.name = "FoldAdvice"
	IronTheme.style_button(_fold, "ghost", true)
	_fold.pressed.connect(func() -> void:
		_folded = not _folded
		_sync_advice()
	)
	title_row.add_child(_fold)
	_advice_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_advice_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_advice_scroll.follow_focus = true
	body.add_child(_advice_scroll)
	_advice_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_advice_list.add_theme_constant_override("separation", 1)
	_advice_scroll.add_child(_advice_list)
	_more.name = "MoreAdvice"
	IronTheme.style_button(_more, "ghost", true)
	_more.pressed.connect(func() -> void:
		_expanded = not _expanded
		_advice_scroll.scroll_vertical = 0
		_sync_advice()
	)
	body.add_child(_more)


func _drag_advice(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed and not event.double_click
		if event.double_click:
			_custom_pos = Vector2(-1, -1)
			queue_layout()
		elif _dragging:
			_drag_offset = event.position
	elif event is InputEventMouseMotion and _dragging:
		_custom_pos = (advice.position + event.position - _drag_offset).max(Vector2.ZERO)
		queue_layout()


func _build_drawer() -> void:
	drawer.name = "MapInspector"
	drawer.add_theme_constant_override("separation", 3)
	add_child(drawer)
	_drawer_head.add_theme_stylebox_override("panel", _frame(6, 4))
	drawer.add_child(_drawer_head)
	var row := HBoxContainer.new()
	_drawer_head.add_child(row)
	_section = IronTheme.make_label("", 13, IronTheme.BRONZE_BRIGHT, true)
	_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_section)
	_switch.name = "SwitchInspector"
	IronTheme.style_button(_switch, "ghost", true)
	_switch.pressed.connect(func() -> void:
		if armies.visible: open_details(true)
		else: open_roster()
	)
	row.add_child(_switch)
	_pin.name = "PinDetails"
	_pin.tooltip_text = "固定后点击地图空白处仍保留详情"
	_pin.pressed.connect(func() -> void: pin_changed.emit(_prefs.rightMode != "show"))
	row.add_child(_pin)
	var close := Button.new()
	close.name = "CloseInspector"
	close.text = "关闭"
	IronTheme.style_button(close, "ghost", true)
	close.pressed.connect(close_drawer)
	row.add_child(close)
	details.name = "MapDetails"
	armies.name = "MapArmies"
	for panel: Control in [details, armies]:
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		drawer.add_child(panel)
	_map.attach_details_to(details)
	_map.attach_legions_to(armies)
	armies.hide()
	drawer.hide()


func reset() -> void:
	_folded = false
	_expanded = false
	_dragging = false
	_custom_pos = Vector2(-1, -1)
	_advice_scroll.scroll_vertical = 0
	forces.reset()
	drawer.hide()
	armies.hide()
	details.show()
	if _prefs.rightMode == "show" and _prefs.rightDetails: open_details()


func apply_preferences(prefs: Dictionary) -> void:
	_prefs = prefs
	var pinned: bool = prefs.rightMode == "show"
	_pin.text = "已固定" if pinned else "固定"
	IronTheme.style_button(_pin, "selected" if pinned else "ghost", true)
	path.visible = prefs.leftSummary
	forces.visible = prefs.rightArmies
	_switch.visible = prefs.rightDetails and prefs.rightArmies
	if (armies.visible and not prefs.rightArmies) or (details.visible and not prefs.rightDetails):
		drawer.hide()
	if pinned and prefs.rightDetails and not drawer.visible: open_details()
	_sync_advice()
	queue_layout()


func _dismiss() -> void:
	if _prefs.rightMode != "show": drawer.hide()


func close_drawer() -> void:
	if armies.visible and _prefs.rightMode == "show" and _prefs.rightDetails:
		open_details(true)
		return
	drawer.hide()
	if _prefs.rightMode == "show": pin_changed.emit(false)


func open_details(force := false) -> void:
	if not force and not _prefs.rightDetails: return
	if not force and drawer.visible and armies.visible and not _map.is_navy_selected() and not _map.is_colony_selected(): return
	_show_drawer(false)


func open_roster() -> void:
	if not _prefs.rightArmies: return
	_show_drawer(true)


func _show_drawer(roster: bool) -> void:
	details.visible = not roster
	armies.visible = roster
	_pin.visible = not roster
	_section.text = "军团编队" if roster else "地块详情"
	_switch.text = "地块 ›" if roster else "编队 ›"
	if not drawer.visible:
		_slide_offset = IronTheme.px(48)
		drawer.show()
		if _slide and _slide.is_valid(): _slide.kill()
		_slide = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_slide.tween_method(_move_drawer, _slide_offset, 0.0, 0.17)
		_slide.parallel().tween_property(drawer, "modulate:a", 1.0, 0.15).from(0.3)
	queue_layout()


func _move_drawer(offset: float) -> void:
	_slide_offset = offset
	queue_layout()


func update_advice(items: Array, topics: Array) -> void:
	IronTheme.clear_children(_advice_list)
	style_advisor(_advisor, topics)
	for item: Dictionary in items:
		_advice_list.add_child(make_advice_row(item))
	_sync_advice()


static func style_advisor(button: Button, topics: Array) -> void:
	button.text = "顾问" if topics.is_empty() else "顾问 · %d" % topics.size()
	button.tooltip_text = "请教四位顾问" if topics.is_empty() else "新情况 · " + str(LordManual.CHAPTERS[topics.front()][1])
	IronTheme.style_button(button, "ghost" if topics.is_empty() else "amber", true)


func make_advice_row(item: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var glyph := IronTheme.SeverityGlyph.new()
	glyph.severity = "info" if item.severity == "goal" else item.severity
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(glyph)
	var link := Button.new()
	link.text = item.title + " ›"
	link.tooltip_text = item.get("detail", "")
	link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	link.alignment = HORIZONTAL_ALIGNMENT_LEFT
	link.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	IronTheme.style_button(link, "ghost", true)
	var tint := IronTheme.INK_BODY
	if item.severity == "goal": tint = IronTheme.BRONZE_BRIGHT
	elif item.severity != "info": tint = IronTheme.severity_color(item.severity)
	link.add_theme_color_override("font_color", tint)
	link.pressed.connect(navigate.emit.bind(item))
	row.add_child(link)
	return row


func _sync_advice() -> void:
	var count := _advice_list.get_child_count()
	var show_card: bool = _prefs.leftAdvice and count > 0
	if _fade and _fade.is_valid(): _fade.kill()
	if not show_card and advice.is_visible_in_tree() and _prefs.leftAdvice:
		_fade = create_tween()
		_fade.tween_property(advice, "modulate:a", 0.0, 0.18)
		_fade.tween_callback(advice.hide)
	else:
		advice.visible = show_card
		advice.modulate.a = 1.0
	_advice_title.text = "本月建议 %d" % count if _folded else "本月建议"
	_fold.text = "▸" if _folded else "▾"
	_fold.tooltip_text = "展开建议" if _folded else "收起建议"
	_more.visible = count > 3 and not _folded
	_more.text = "只看前三项" if _expanded else "其余 %d 项  ▾" % maxi(0, count - 3)
	_advice_scroll.visible = not _folded
	for i in count: _advice_list.get_child(i).visible = _expanded or i < 3
	queue_layout()


func update_path(state: Dictionary, promotion: Dictionary) -> void:
	IronTheme.clear_children(path)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 5)
	path.add_child(body)
	var next: Variant = promotion.get("nextStage")
	var empire: Dictionary = state.get("empire", {})
	var button := Button.new()
	button.name = "LordPath"
	button.text = "领主之路" if not empire.get("established", false) else "帝国之路"
	var remaining: Array[String] = []
	var fraction := 0.0
	var complete := 0
	for check: Dictionary in promotion.get("checks", []):
		fraction += clampf(float(check.current) / maxf(1.0, float(check.required)), 0, 1)
		if check.met: complete += 1
		else: remaining.append("%s %d/%d" % [check.label, check.current, check.required])
	if next:
		button.text += "  ·  " + str(GameConstants.STAGE_DEFS[next].title)
	else:
		button.text += "  ·  霸权 %d%%" % empire.get("hegemonyScore", 0)
	button.text += "  ›"
	var heir: Dictionary = state.get("heir", {})
	var heir_name := str(heir.get("name", "")) if heir.get("registered", false) else "未册封"
	button.tooltip_text = "%s  ·  继承人 %s\n%s" % [state.lordName, heir_name, "\n".join(remaining)]
	IronTheme.style_button(button, "primary" if promotion.get("ready", false) else "amber", true)
	button.pressed.connect(func() -> void: navigate.emit({"page":"path"}))
	body.add_child(button)
	var progress := ProgressBar.new()
	progress.custom_minimum_size.y = 5
	progress.show_percentage = false
	progress.max_value = maxi(1, remaining.size() + complete) if next else 100
	progress.value = fraction if next else empire.get("hegemonyScore", 0)
	progress.tooltip_text = "各项进度的平均值，已达成 %d/%d 项" % [complete, remaining.size() + complete] if next else "世界霸权"
	progress.add_theme_stylebox_override("background", IronTheme.make_box(IronTheme.BG_VOID, Color.TRANSPARENT, 2, 0, 0, 0))
	progress.add_theme_stylebox_override("fill", IronTheme.make_box(IronTheme.BRONZE, Color.TRANSPARENT, 2, 0, 0, 0))
	body.add_child(progress)
	queue_layout()


func queue_layout() -> void:
	if _layout_pending or not is_visible_in_tree(): return
	_layout_pending = true
	_layout.call_deferred()


func _layout() -> void:
	_layout_pending = false
	if not is_visible_in_tree() or size.x < 1.0 or size.y < 1.0: return
	var margins := _map.overlay_margins()
	var gap := IronTheme.px(9)
	var ceiling := maxf(IronTheme.px(36), margins.x - global_position.y + gap)
	var floor_y := size.y - margins.y
	var left_width := IronTheme.px(228)
	path.size = Vector2(left_width, path.get_combined_minimum_size().y)
	path.position = Vector2(0, floor_y - path.size.y)
	var available := floor_y - ceiling - (path.size.y + gap if path.visible else 0.0)
	var rows := _advice_list.get_combined_minimum_size().y if not _folded else 0.0
	var wanted := advice.get_combined_minimum_size().y + rows
	advice.size = Vector2(left_width, minf(maxf(0.0, available), wanted))
	var right_width := IronTheme.px(236 if _prefs.rightCompact else (286 if size.x < IronTheme.px(1150) else 310))
	var max_rows := minf(IronTheme.px(230), size.y * 0.32)
	if drawer.visible: max_rows = minf(max_rows, size.y * 0.21)
	forces.size = Vector2(IronTheme.px(262), forces.preferred_height(max_rows))
	forces.position = Vector2(size.x - forces.size.x, size.y - forces.size.y)
	var right_bottom := forces.position.y - gap if forces.visible else size.y
	var height := maxf(0.0, right_bottom - ceiling)
	if drawer.visible and details.visible and _prefs.rightMode != "show":
		height = minf(height, drawer.get_combined_minimum_size().y + _map.detail_content_height())
	drawer.size = Vector2(right_width, height)
	drawer.position = Vector2(size.x - drawer.size.x + _slide_offset, ceiling)
	var to := Vector2(size.x - advice.size.x - maxf(forces.size.x, right_width) - gap, ceiling + available - advice.size.y)
	advice.position = _custom_pos.clamp(Vector2(0, ceiling), to.max(Vector2(0, ceiling)))
