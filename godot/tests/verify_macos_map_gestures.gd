extends SceneTree

# 通过窗口分发真实类型的事件，同时覆盖画布的局部坐标和遮挡控件。
var failed := false


func _initialize() -> void:
	_test.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		failed = true
		push_error(label)


func _test() -> void:
	root.size = Vector2i(1280, 800)
	var canvas := HexMapView.HexCanvas.new()
	root.add_child(canvas)
	canvas.position = Vector2(40, 50)
	canvas.size = Vector2(1000, 600)
	canvas._world_bounds = Rect2(-2000, -2000, 4000, 4000)
	canvas._resize_camera()
	await process_frame

	var pivot := Vector2(370, 250)
	var zoom := canvas.zoom_level
	var world_point := canvas.screen_to_world(pivot)
	var magnify := InputEventMagnifyGesture.new()
	magnify.position = canvas.position + pivot
	magnify.factor = 1.2
	root.push_input(magnify, true)
	var mac := OS.get_name() == "macOS"
	_check(is_equal_approx(canvas.zoom_level, zoom * (1.2 if mac else 1.0)), "Pinch zoom platform guard")
	_check(canvas.screen_to_world(pivot).is_equal_approx(world_point), "Pinch shifted the point under the cursor")
	magnify.factor = 1.0 / 1.2
	root.push_input(magnify, true)
	_check(is_equal_approx(canvas.zoom_level, zoom), "Reverse pinch")

	var pan := InputEventPanGesture.new()
	pan.position = magnify.position
	pan.delta = Vector2(0.3, -0.6)
	var before := canvas.pan_offset
	root.push_input(pan, true)
	var offset := canvas.pan_offset - before
	_check(offset.x < 0 and offset.y > 0 if mac else offset.is_zero_approx(), "Diagonal pan platform guard")
	_check(is_equal_approx(canvas.zoom_level, zoom), "Pan changed zoom")

	var overlay := Control.new()
	overlay.position = canvas.position
	overlay.size = canvas.size
	root.add_child(overlay)
	var covered := canvas.capture_view()
	root.push_input(magnify, true)
	root.push_input(pan, true)
	_check(canvas.capture_view() == covered, "Gesture leaked through a panel")
	overlay.hide()

	world_point = canvas.screen_to_world(pivot)
	var wheel := InputEventMouseButton.new()
	wheel.position = pan.position
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	root.push_input(wheel, true)
	canvas._process(0.04)
	_check(zoom < canvas.zoom_level and canvas.zoom_level < zoom * 1.14, "Wheel zoom has no intermediate frame")
	_check(canvas.screen_to_world(pivot).is_equal_approx(world_point), "Smooth zoom lost the cursor anchor")
	canvas._process(0.16)
	_check(is_equal_approx(canvas.zoom_level, zoom * 1.14), "Mouse wheel zoom changed")
	if not failed:
		print("Map gestures, overlay isolation and mouse wheel passed on ", OS.get_name())
	quit(1 if failed else 0)
