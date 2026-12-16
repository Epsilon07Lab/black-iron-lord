extends SceneTree

func _initialize() -> void:
	call_deferred("_test")

func _settle() -> void:
	for frame in range(8):
		await process_frame
	RenderingServer.force_draw()

func _bounds(item: Control) -> Rect2:
	var tr := item.get_global_transform_with_canvas()
	return Rect2(tr * Vector2.ZERO, (tr * item.size) - (tr * Vector2.ZERO))

func _test() -> void:
	if not "black-iron-opening-scale-" in ProjectSettings.globalize_path("user://"):
		push_error("Use a fresh isolated APPDATA directory for the opening layout test.")
		quit(1)
		return
	var target := OS.get_environment("BLACK_IRON_OPENING_ART")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1360, 860)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var packed := load("res://scenes/main.tscn") as PackedScene
	var game := packed.instantiate() as Control
	viewport.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _settle()
	var title: Control = game.get("_title_screen")
	title.call("_switch_page", true)
	(title.get("_seed_input") as LineEdit).text = "75"
	title.call("_refresh_opening_preview")
	await create_timer(0.36).timeout
	await _settle()
	var hall: Control = title.get("_hall")
	var map: Control = title.get("_opening_map")
	var launch: Button = title.get("_start_button")
	if not hall.is_visible_in_tree() or not map.is_visible_in_tree() or not launch.is_visible_in_tree():
		push_error("Game entry point did not open the hall with map and launch footer")
		quit(1)
		return
	var scroll := map.get_parent()
	while scroll != null and not (scroll is ScrollContainer):
		scroll = scroll.get_parent()
	if scroll == null or scroll.is_ancestor_of(launch):
		push_error("Launch footer must be outside the scrollable options")
		quit(1)
		return
	var normal_scale := float(title.call("get_opening_ui_scale"))
	var normal_hall := _bounds(hall).size
	var normal_map := _bounds(map).size
	viewport.size = Vector2i(2048, 1152)
	await _settle()
	var full_scale := float(title.call("get_opening_ui_scale"))
	var full_hall := _bounds(hall).size
	var full_map := _bounds(map).size
	if normal_scale <= 0.0 or full_scale < normal_scale * 1.10 or full_hall.x < normal_hall.x * 1.10 or full_map.x < normal_map.x * 1.10 or full_map.y < normal_map.y * 1.10:
		push_error("Large layout did not scale both hall and preview: %s / %s / %s" % [[normal_scale,full_scale],[normal_hall,full_hall],[normal_map,full_map]])
		quit(1)
		return
	if absf(full_map.x / normal_map.x - full_map.y / normal_map.y) > 0.03:
		push_error("Terrain preview was stretched instead of scaled proportionally")
		quit(1)
		return
	# Send a real mouse click to the center of a scaled input.
	var seed_edit: LineEdit = title.get("_seed_input")
	var at := _bounds(seed_edit).get_center()
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	viewport.push_input(move, true)
	await _settle()
	var press := InputEventMouseButton.new()
	press.position = at
	press.global_position = at
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	viewport.push_input(press, true)
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	viewport.push_input(release, true)
	await _settle()
	if not seed_edit.has_focus():
		push_error("Scaled fields do not receive clicks at their rendered location")
		quit(1)
		return
	seed_edit.release_focus()
	await _settle()
	print("Wide screen vertical scroll remaining: %d" % int(ceilf(scroll.get_v_scroll_bar().max_value - scroll.get_v_scroll_bar().page)))
	if not target.is_empty():
		var shot := viewport.get_texture().get_image()
		if shot == null or shot.is_empty() or shot.save_png(target) != OK:
			push_error("Failed to render full-size opening hall")
			quit(1)
			return
	viewport.size = Vector2i(1040, 700)
	await _settle()
	var compact := Rect2(Vector2.ZERO, Vector2(viewport.size)).grow(2.0)
	if not compact.encloses(_bounds(launch)) or not compact.encloses(_bounds(scroll)):
		push_error("Launch footer or form scroll viewport clipped in compact layout")
		quit(1)
		return
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	var max_scroll := int(ceilf(bar.max_value - bar.page))
	if max_scroll > 0:
		scroll.scroll_vertical = max_scroll
		await _settle()
		if scroll.scroll_vertical <= 0 or not compact.encloses(_bounds(launch)):
			push_error("Options cannot scroll independently of launch footer")
			quit(1)
			return
	print("Opening scale verified: normal %.3f, large %.3f; preview %s to %s, compact scroll range %d" % [normal_scale,full_scale,normal_map,full_map,max_scroll])
	quit(0)
