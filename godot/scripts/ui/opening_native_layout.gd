extends RefCounted
# Opening UI scales layout and font sizes, never its whole rendered subtree.
const GAP_OVERRIDES := ["margin_left", "margin_top", "margin_right", "margin_bottom", "separation", "h_separation", "v_separation", "line_spacing"]
const STYLE_OVERRIDES := ["panel", "normal", "hover", "pressed", "hover_pressed", "disabled", "focus", "read_only"]
static var _opening_font_faces: Dictionary = {}

static func theme_at(scale_factor: float) -> Theme:
	var result := IronTheme.build_theme()
	result.default_font = _opening_face(result.default_font)
	for type_name in result.get_type_list():
		for item in result.get_font_list(type_name):
			result.set_font(item, type_name, _opening_face(result.get_font(item, type_name)))
	if is_equal_approx(scale_factor, 1.0):
		return result
	result.default_font_size = _rounded(float(result.default_font_size), scale_factor)
	for type_name in result.get_type_list():
		for item in result.get_font_size_list(type_name):
			result.set_font_size(item, type_name, _rounded(float(result.get_font_size(item, type_name)), scale_factor))
		for item in result.get_constant_list(type_name):
			result.set_constant(item, type_name, roundi(float(result.get_constant(item, type_name)) * scale_factor))
		for item in result.get_stylebox_list(type_name):
			result.set_stylebox(item, type_name, _style_at(result.get_stylebox(item, type_name), scale_factor))
	return result


static func apply_tree(root: Control, scale_factor: float) -> void:
	apply_one(root, scale_factor)
	for child in root.get_children():
		if child is Control:
			apply_tree(child, scale_factor)


static func apply_one(control: Control, scale_factor: float) -> void:
	if not control.has_meta("_opening_base_layout"):
		var gaps := {}
		for key in GAP_OVERRIDES:
			if control.has_theme_constant_override(key):
				gaps[key] = control.get_theme_constant(key)
		control.set_meta("_opening_base_layout", {"minimum": control.custom_minimum_size, "gaps": gaps})
	var base: Dictionary = control.get_meta("_opening_base_layout")
	control.custom_minimum_size = (Vector2(base.minimum) * scale_factor).round()
	for key: String in base.gaps:
		control.add_theme_constant_override(key, roundi(float(base.gaps[key]) * scale_factor))

	if control.has_theme_font_override("font"):
		control.add_theme_font_override("font", _opening_face(control.get_theme_font("font")))
	if control.has_meta("_iron_base_font_size"):
		var pt := IronTheme.scaled_font_size(int(control.get_meta("_iron_base_font_size")))
		control.add_theme_font_size_override("font_size", _rounded(float(pt), scale_factor))

	var entries: Dictionary = control.get_meta("_opening_base_styles", {})
	for key in STYLE_OVERRIDES:
		if not control.has_theme_stylebox_override(key):
			continue
		var current := control.get_theme_stylebox(key)
		var entry: Dictionary = entries.get(key, {})
		if entry.is_empty() or current != entry.get("applied"):
			# Selected race / size buttons reset their own styles; use that new
			# style as a fresh source, never multiply an earlier result.
			entry = {"base": current}
		var original: StyleBox = entry.base
		var styled := _style_at(original, scale_factor) if not is_equal_approx(scale_factor, 1.0) else original
		control.add_theme_stylebox_override(key, styled)
		entry["applied"] = styled
		entries[key] = entry
	if not entries.is_empty():
		control.set_meta("_opening_base_styles", entries)


static func _opening_face(source: Font) -> Font:
	if not source is SystemFont:
		return source
	var id := source.get_instance_id()
	if not _opening_font_faces.has(id):
		var face := source.duplicate() as SystemFont
		# Opening-only: use both axes of glyph grid fitting and keep grayscale AA.
		face.hinting = TextServer.HINTING_NORMAL
		face.disable_embedded_bitmaps = true
		_opening_font_faces[id] = face
		_opening_font_faces[face.get_instance_id()] = face
	return _opening_font_faces[id]


static func _rounded(base: float, scale_factor: float) -> int:
	return maxi(1, roundi(base * scale_factor))


static func _style_at(source: StyleBox, scale_factor: float) -> StyleBox:
	var item := source.duplicate() as StyleBox
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		var padding := source.get_content_margin(side)
		if padding >= 0.0:
			item.set_content_margin(side, roundf(padding * scale_factor))
	if item is StyleBoxFlat:
		var flat := item as StyleBoxFlat
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			flat.set_border_width(side, roundi(float(flat.get_border_width(side)) * scale_factor))
			flat.set_expand_margin(side, roundf(flat.get_expand_margin(side) * scale_factor))
		for corner in [CORNER_TOP_LEFT, CORNER_TOP_RIGHT, CORNER_BOTTOM_RIGHT, CORNER_BOTTOM_LEFT]:
			flat.set_corner_radius(corner, roundi(float(flat.get_corner_radius(corner)) * scale_factor))
		flat.shadow_size = roundi(float(flat.shadow_size) * scale_factor)
		flat.shadow_offset = (flat.shadow_offset * scale_factor).round()
	elif item is StyleBoxLine:
		var rule := item as StyleBoxLine
		rule.thickness = _rounded(float(rule.thickness), scale_factor)
	return item
