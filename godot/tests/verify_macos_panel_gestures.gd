extends SceneTree

# 通过真实 GUI 分发验证科技树、普通滚动容器与弹窗的手势边界，无需开局或写入存档。
var _failures := 0
var _clicks := 0
var _background_events := 0


func _initialize() -> void:
	call_deferred("_test")


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		push_error(label)


func _pan(at: Vector2, delta: Vector2) -> void:
	var gesture := InputEventPanGesture.new()
	gesture.position = at
	gesture.delta = delta
	root.push_input(gesture, true)


func _test() -> void:
	if OS.get_name() != "macOS":
		print("macOS panel gestures skipped on ", OS.get_name())
		quit()
		return

	root.size = Vector2i(1280, 720)
	var background := Control.new()
	root.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventGesture: _background_events += 1
	)

	var panel := TechPanel.new()
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel._canvas.custom_minimum_size = Vector2(2400, 1600)
	var button := Button.new()
	panel._canvas.add_child(button)
	button.size = panel._canvas.custom_minimum_size
	button.pressed.connect(func() -> void: _clicks += 1)
	panel._bind_canvas_input(button)
	await process_frame
	await process_frame
	var scroll := panel._scroll
	var at := scroll.get_global_rect().get_center()
	var delta := Vector2(0.9, 0.6)
	_pan(at, delta)
	var expected := Vector2(30, 20) * DisplayServer.screen_get_scale(root.current_screen)
	var offset := Vector2(scroll.get_h_scroll_bar().value, scroll.get_v_scroll_bar().value)
	_check(offset.is_equal_approx(expected), "科技树应按触控板位移平移两轴，不能叠加原生滚动")
	_pan(at, -delta)
	_check(scroll.scroll_horizontal == 0 and scroll.scroll_vertical == 0 and _clicks == 0, "反向平移不应触发研究按钮")

	panel.hide()
	var modals := GameModals.new()
	root.add_child(modals)
	modals.show_settings("display", null, [], {})
	await process_frame
	await process_frame
	var settings := modals.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
	var center := settings.get_global_rect().get_center()
	_pan(center, Vector2.DOWN)
	_check(settings.scroll_vertical > 0, "设置页应保留原生双指滚动")
	_pan(Vector2(4, 4), Vector2.DOWN)
	var pinch := InputEventMagnifyGesture.new()
	pinch.position = Vector2(4, 4)
	pinch.factor = 1.2
	root.push_input(pinch, true)
	_check(_background_events == 0, "弹窗和科技树手势不应穿透到底层地图")
	print("macOS panel gestures: %d failures" % _failures)
	quit(1 if _failures else 0)
