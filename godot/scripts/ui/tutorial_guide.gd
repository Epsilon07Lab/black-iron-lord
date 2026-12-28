class_name TutorialGuide
extends Control

signal navigate_requested(target: Dictionary)
signal tutorial_completed()
signal tutorial_dismissed()
signal guide_state_changed(is_open: bool)
signal overlay_changed

const CONFIG_PATH := "user://tutorial_config.json"
const CARD_WIDTH := 350.0
const Lessons = preload("res://scripts/ui/campaign_lessons.gd")

var _config := {}
var _live_autosave := 0
var _target_provider: Callable
var _active := false
var _collapsed := false
var _suppressed := false
var _step_index := 0
var _state := {}
var _actions := {}
var _lesson := {}
var _skipped := {}
var hints_enabled := false
var _read_topics := {}
var _pending_topics: Array[String] = []
var _user_dragged_step := false
var _dragging_card := false
var _drag_offset := Vector2.ZERO
var _reposition_queued := false
var _pulse_time := 0.0
var _pulse_elapsed := 0.0
var _last_rect := Rect2()

var _card: PanelContainer
var _card_header: PanelContainer
var _title_lbl: Label
var _body_lbl: Label
var _tip_lbl: Label
var _status: Label
var _why: Button
var _steps: MenuButton
var _prev: Button
var _jump: Button
var _next: Button
var _pill: PanelContainer
var _expand: Button


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)
	_load_config()


func _ready() -> void:
	_build_ui()
	_card.minimum_size_changed.connect(_queue_reposition)
	for panel: Control in [_card, _pill]:
		panel.item_rect_changed.connect(overlay_changed.emit)
		panel.visibility_changed.connect(overlay_changed.emit)
	_sync_visibility()


func overlay_rect() -> Rect2:
	var panel := _pill if _collapsed else _card
	return panel.get_global_rect() if panel.is_visible_in_tree() else Rect2()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _active and not _suppressed and not _collapsed:
		_queue_reposition()


func set_target_provider(provider: Callable) -> void:
	_target_provider = provider


func is_guiding() -> bool:
	return _active


func current_step() -> String:
	return Lessons.IDS[_step_index]


func start_guide(state: Dictionary, enabled: bool) -> void:
	_live_autosave = 0
	_state = state
	_active = enabled
	_step_index = 0
	_actions.clear()
	_skipped.clear()
	hints_enabled = enabled
	_read_topics.clear()
	_pending_topics.clear()
	if enabled: discover_topics(state)
	_collapsed = false
	_user_dragged_step = false
	_why.button_pressed = false
	_update()


func toggle_from_toolbar(state: Dictionary) -> void:
	_state = state
	if _active and not _collapsed:
		close_without_saving()
	else:
		_active = true
		_collapsed = false
		_update()
	_remember_ui()


func close_without_saving() -> void:
	_active = false
	_dragging_card = false
	_sync_visibility()
	guide_state_changed.emit(false)


func set_suppressed(suppressed: bool) -> void:
	_suppressed = suppressed
	_sync_visibility()
	if visible: _queue_reposition()


func sync_state(state: Dictionary) -> void:
	_state = state
	if not _active: return
	_refresh_card()
	_queue_reposition()


func record_action(before: Dictionary, after: Dictionary, action: Dictionary) -> void:
	_live_autosave = 0
	Lessons.record(_actions, before, after, action)


func discover_topics(state: Dictionary, suggestions: Variant = null) -> void:
	if not hints_enabled: return
	var found := CouncilAdvisors.topics(state, suggestions if suggestions is Array else MonthBrief.advice(state))
	for topic: String in found:
		if not _read_topics.has(topic) and not _pending_topics.has(topic):
			_pending_topics.append(topic)


func set_hints(state: Dictionary, enabled: bool) -> void:
	hints_enabled = enabled
	discover_topics(state)
	_remember_ui()


func pending_topics() -> Array[String]:
	var topics: Array[String] = []
	if hints_enabled: topics.assign(_pending_topics)
	return topics


func read_topic(id: String) -> void:
	if not LordManual.CHAPTERS.has(id) or _read_topics.has(id): return
	_read_topics[id] = true
	_pending_topics.erase(id)
	_remember_ui()


func needs_first_report() -> bool:
	return _active and _state.get("turn") == 2 and not _actions.has("review")


func report_read() -> void:
	if _actions.has("review") or _state.chronicles.is_empty(): return
	_actions.review = true
	_remember_ui()
	if _active: _refresh_card()


func _update() -> void:
	if _active: _refresh_card()
	_sync_visibility()
	_queue_reposition()
	guide_state_changed.emit(_active)


# 同一自动档还有效时，记住翻页、关闭和读完月报等纯界面动作。
# 下达游戏指令后立即解除关联，避免把未来的成果写进旧档。手动档保留保存时的进度。
func _remember_ui() -> void:
	if _live_autosave > 0: checkpoint("autosave", _live_autosave)


# 只在相应游戏档案已成功落盘后记录教学进度。旧档与同槽替换的外部档不会串用记录。
func checkpoint(slot: String, stamp: int) -> void:
	if slot == "autosave": _live_autosave = stamp
	if not _config.get("slots") is Dictionary: _config.slots = {}
	_config.slots[slot] = {"stamp":stamp, "step":current_step(), "active":_active, "collapsed":_collapsed,
		"actions":_actions.duplicate(), "skipped":_skipped.duplicate(),
		"hintsEnabled":hints_enabled, "readTopics":_read_topics.duplicate(), "pendingTopics":_pending_topics.duplicate()}
	if not _save_config(): push_warning("引导进度未能写入，游戏档案已保存。")


func restore(state: Dictionary, slot: String, stamp: int) -> void:
	start_guide(state, false)
	if not _config.get("slots") is Dictionary: return
	var data: Variant = _config.slots.get(slot)
	if not data is Dictionary or not data.get("stamp") is float and not data.get("stamp") is int: return
	if stamp <= 0 or int(data.stamp) != stamp: return
	if slot == "autosave": _live_autosave = stamp
	_step_index = maxi(0, Lessons.IDS.find(data.get("step")))
	if data.get("actions") is Dictionary: _actions = data.actions.duplicate()
	if data.get("skipped") is Dictionary: _skipped = data.skipped.duplicate()
	_active = data.get("active") == true and not state.has("observer")
	_collapsed = data.get("collapsed") == true
	hints_enabled = data.get("hintsEnabled", _active) == true and not state.has("observer")
	if data.get("readTopics") is Dictionary: _read_topics = data.readTopics.duplicate()
	if data.get("pendingTopics") is Array:
		for id in data.pendingTopics:
			if id is String and LordManual.CHAPTERS.has(id) and not _read_topics.has(id): _pending_topics.append(id)
	discover_topics(state)
	_update()


func _load_config() -> void:
	var abs_path := ProjectSettings.globalize_path(CONFIG_PATH)
	if not FileAccess.file_exists(abs_path):
		return
	var file := FileAccess.open(abs_path, FileAccess.READ)
	if file == null:
		return
	var raw := file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(raw) != OK or not (parser.data is Dictionary):
		return
	var parsed: Dictionary = parser.data
	_config = parsed


func _save_config() -> bool:
	var abs_path := ProjectSettings.globalize_path(CONFIG_PATH)
	var parent := abs_path.get_base_dir()
	if not parent.is_empty():
		var mk_err := DirAccess.make_dir_recursive_absolute(parent)
		if mk_err != OK and not DirAccess.dir_exists_absolute(parent):
			return false
	var tmp_path := "%s.tmp" % abs_path
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_string(JSON.stringify(_config))
	file.flush()
	var write_err := file.get_error()
	file.close()
	if not written or write_err != OK:
		DirAccess.remove_absolute(tmp_path)
		return false
	var rename_err := DirAccess.rename_absolute(tmp_path, abs_path)
	if rename_err != OK:
		DirAccess.remove_absolute(tmp_path)
		return false
	return true


func _button(parent: Container, caption: String, callback: Callable, style := "ghost") -> Button:
	var button := Button.new()
	button.text = caption
	IronTheme.style_button(button, style, true)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _build_ui() -> void:
	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BRONZE_BRIGHT, 6, 2, 12, 10))
	add_child(_card)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	_card.add_child(root)
	_card_header = PanelContainer.new()
	_card_header.mouse_filter = Control.MOUSE_FILTER_STOP
	_card_header.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_card_header.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_ELEVATED, IronTheme.BORDER_STRONG, 4, 1, 4, 3))
	_card_header.gui_input.connect(_on_header_gui_input)
	root.add_child(_card_header)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_header.add_child(head)
	_steps = MenuButton.new()
	_steps.tooltip_text = "选择章节，回看已跳过的任务"
	IronTheme.style_button(_steps, "steel", true)
	_steps.about_to_popup.connect(_fill_steps)
	_steps.get_popup().id_pressed.connect(_go)
	head.add_child(_steps)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(spacer)
	_button(head, "收起", _collapse)
	_button(head, "退出", _dismiss)
	_title_lbl = IronTheme.make_label("", 16, IronTheme.BRONZE_BRIGHT, true, true)
	root.add_child(_title_lbl)
	_body_lbl = IronTheme.make_label("", 13, IronTheme.INK_PRIMARY, false, true)
	root.add_child(_body_lbl)
	var hints := HBoxContainer.new()
	root.add_child(hints)
	_status = IronTheme.make_label("", 12, IronTheme.MOSS_BRIGHT, true)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hints.add_child(_status)
	_why = _button(hints, "为什么 ▾", _refresh_card)
	_why.toggle_mode = true
	_tip_lbl = IronTheme.make_label("", 12, IronTheme.INK_SECONDARY, false, true)
	root.add_child(_tip_lbl)
	root.add_child(HSeparator.new())
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	root.add_child(row)
	_prev = _button(row, "上一步", func() -> void: _go(_step_index - 1))
	_jump = _button(row, "前往", _on_jump, "primary")
	_next = _button(row, "下一步", _advance)
	_pill = PanelContainer.new()
	_pill.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BRONZE_BORDER, 5, 1, 5, 4))
	add_child(_pill)
	_expand = _button(_pill, "", func() -> void:
		_collapsed = false
		_update()
		_remember_ui()
	, "steel")


func _fill_steps() -> void:
	var menu := _steps.get_popup()
	menu.clear()
	for i in Lessons.IDS.size():
		var id: String = Lessons.IDS[i]
		var state := "已跳过" if _skipped.has(id) else "待学习"
		if Lessons.achieved(id, _state, _actions): state = "已达成" if i != 0 else "介绍"
		menu.add_item("%d　%s　·　%s" % [i+1, Lessons.LABELS[i], state], i)


func _refresh_card() -> void:
	if not _active or _state.is_empty(): return
	var id := current_step()
	_lesson = Lessons.describe(id, _state)
	var done := Lessons.achieved(id, _state, _actions)
	var last := _step_index == Lessons.IDS.size()-1
	_steps.text = "引导 %d/%d ▾" % [_step_index + 1, Lessons.IDS.size()]
	_expand.text = "引导 · %s  ▴" % Lessons.LABELS[_step_index]
	_title_lbl.text = _lesson.title
	_body_lbl.text = Lessons.feedback(id, _state) if done and id != "welcome" else _lesson.task
	_why.text = "收起说明 ▴" if _why.button_pressed else "为什么 ▾"
	_tip_lbl.visible = _why.button_pressed
	_tip_lbl.text = _lesson.why
	_status.text = "自由学习 · 可选章节" if id == "welcome" else ("✓ 已达成" if done else ("已跳过 · 可以补做" if _skipped.has(id) else "待完成"))
	_status.add_theme_color_override("font_color", IronTheme.MOSS_BRIGHT if done else IronTheme.INK_SECONDARY)
	_prev.disabled = _step_index == 0
	_jump.visible = not _lesson.destination.is_empty() and (not done or id in ["welcome", "review", "promote"])
	_jump.text = _lesson.jump
	IronTheme.style_button(_jump, "steel" if done else "primary", true)
	_next.text = ("结束引导" if done else "稍后继续") if last else ("下一步" if done else "跳过此步")
	IronTheme.style_button(_next, "primary" if done else "ghost", true)
	_queue_reposition()


func _go(at: int) -> void:
	_step_index = clampi(at, 0, Lessons.IDS.size()-1)
	_why.button_pressed = false
	_user_dragged_step = false
	_last_rect = Rect2()
	_refresh_card()
	_remember_ui()


func _advance() -> void:
	var id := current_step()
	var done := Lessons.achieved(id, _state, _actions)
	if done: _skipped.erase(id)
	else: _skipped[id] = true
	if _step_index < Lessons.IDS.size()-1:
		_go(_step_index + 1)
	elif done:
		_config.completed = true
		close_without_saving()
		_step_index = 0
		_remember_ui()
		tutorial_completed.emit()
	else:
		_collapse()


func _on_jump() -> void:
	_user_dragged_step = false
	navigate_requested.emit(_lesson.destination)
	_queue_reposition()


func _collapse() -> void:
	_collapsed = true
	_sync_visibility()
	_queue_reposition()
	_remember_ui()


func _dismiss() -> void:
	close_without_saving()
	_remember_ui()
	tutorial_dismissed.emit()


func _sync_visibility() -> void:
	visible = _active and not _suppressed
	_card.visible = visible and not _collapsed
	_pill.visible = visible and _collapsed
	set_process(visible and not _collapsed)
	queue_redraw()


func _target_rect() -> Rect2:
	if not _target_provider.is_valid() or _lesson.is_empty(): return Rect2()
	if current_step() != "welcome" and Lessons.achieved(current_step(), _state, _actions): return Rect2()
	var target: Variant = _target_provider.call(_lesson.target, _lesson.destination)
	if target is Rect2: return target
	if not target is Control or not is_instance_valid(target) or not target.is_visible_in_tree(): return Rect2()
	var rect: Rect2 = target.get_global_rect()
	var parent: Control = target.get_parent_control()
	while parent != null:
		if parent.clip_contents: rect = rect.intersection(parent.get_global_rect())
		parent = parent.get_parent_control()
	return rect


func _queue_reposition() -> void:
	if _reposition_queued: return
	_reposition_queued = true
	_reposition_card.call_deferred()


func _reposition_card() -> void:
	_reposition_queued = false
	if not visible or size.x < 100 or size.y < 100: return
	var edge := IronTheme.px(14)
	var left := IronTheme.px(201) if size.x > IronTheme.px(1000) else edge
	if _collapsed:
		_pill.reset_size()
		_pill.position = Vector2(left, size.y - _pill.size.y - edge)
		return
	UiScaler.set_minimum(_card, Vector2(CARD_WIDTH, 0))
	var width := IronTheme.px(CARD_WIDTH)
	var inner := width - _card.get_theme_stylebox("panel").get_minimum_size().x
	for label in [_title_lbl, _body_lbl, _tip_lbl]:
		label.size.x = inner
		label.update_minimum_size()
	_card.reset_size()
	var card_sz := _card.get_combined_minimum_size()
	_card.size = card_sz
	if _user_dragged_step:
		_card.position = _clamp_card_pos(_card.position, card_sz, size)
		return
	var target := _target_rect()
	var top := IronTheme.px(112)
	var bottom := size.y - edge - card_sz.y
	var right := maxf(left, size.x - IronTheme.px(334) - card_sz.x)
	var best := Vector2(right, bottom)
	var best_area := INF
	for x in [right, left, size.x - card_sz.x - edge, edge]:
		for y in [bottom, top]:
			var point := _clamp_card_pos(Vector2(x, y), card_sz, size)
			var overlap := Rect2(point, card_sz).grow(edge).intersection(target).get_area()
			if overlap < best_area:
				best_area = overlap
				best = point
	_card.position = best


func _clamp_card_pos(pos: Vector2, card_sz: Vector2, vp: Vector2) -> Vector2:
	var edge := IronTheme.px(12.0)
	return Vector2(clampf(pos.x, edge, maxf(edge, vp.x - card_sz.x - edge)), clampf(pos.y, edge, maxf(edge, vp.y - card_sz.y - edge)))


func _process(delta: float) -> void:
	if not visible or not _active or _collapsed or _suppressed:
		return
	_pulse_elapsed += delta
	if _pulse_elapsed >= 0.033:
		_pulse_time += _pulse_elapsed
		_pulse_elapsed = 0.0
		var rect := _target_rect()
		if rect != _last_rect:
			_last_rect = rect
			if rect.intersects(_card.get_global_rect()): _queue_reposition()
		queue_redraw()


func _draw() -> void:
	if not visible or not _active or _collapsed or _suppressed:
		return
	var grect := _last_rect
	if grect.size.x <= 2.0 or grect.size.y <= 2.0:
		return

	var local_pos := grect.position - global_position
	var rect := Rect2(local_pos, grect.size).grow(4.0)
	var pulse := 0.5 + 0.5 * sin(_pulse_time * 3.6)

	var glow_rect := rect.grow(3.0 + pulse * 2.0)
	draw_rect(glow_rect, Color(0.867, 0.706, 0.427, 0.14 + 0.14 * pulse), false, 4.0)
	draw_rect(rect, Color(0.92, 0.76, 0.46, 0.72 + 0.25 * pulse), false, 2.0)

	# 四角锻铁角标
	var c := Color("#ffdf99")
	var arm := minf(12.0, minf(rect.size.x, rect.size.y) * 0.28)
	var tl := rect.position
	var tr := Vector2(rect.end.x, rect.position.y)
	var bl := Vector2(rect.position.x, rect.end.y)
	var br := rect.end
	draw_line(tl, tl + Vector2(arm, 0), c, 2.5)
	draw_line(tl, tl + Vector2(0, arm), c, 2.5)
	draw_line(tr, tr + Vector2(-arm, 0), c, 2.5)
	draw_line(tr, tr + Vector2(0, arm), c, 2.5)
	draw_line(bl, bl + Vector2(arm, 0), c, 2.5)
	draw_line(bl, bl + Vector2(0, -arm), c, 2.5)
	draw_line(br, br + Vector2(-arm, 0), c, 2.5)
	draw_line(br, br + Vector2(0, -arm), c, 2.5)


# ── 交互回调 ──────────────────────────────────────────────────────────────────

func _on_header_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging_card = true
				_drag_offset = get_global_mouse_position() - _card.global_position
			else:
				_dragging_card = false
	elif event is InputEventMouseMotion and _dragging_card:
		_user_dragged_step = true
		var next_pos := get_global_mouse_position() - _drag_offset - global_position
		_card.position = _clamp_card_pos(next_pos, _card.size, size)
