extends RefCounted
# 原生缩放：按倍率放大字号、边距、样式和最小尺寸，不缩放渲染结果。
# 开场页与局内（UiScaler）共用。每个控件记下基准值和上次写入的结果，重复调用不会叠加放大；
# 若当前值不是上次写入的，说明界面代码改过它，改以新值为基准。
const GAP_OVERRIDES: Array[StringName] = [&"margin_left", &"margin_top", &"margin_right", &"margin_bottom", &"separation", &"h_separation", &"v_separation", &"line_spacing", &"icon_max_width", &"shadow_offset_x", &"shadow_offset_y"]
const STYLE_OVERRIDES: Array[StringName] = [&"panel", &"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus", &"read_only", &"separator", &"background", &"fill", &"tab_selected", &"tab_unselected", &"tab_hovered", &"tabbar_background", &"scroll", &"grabber", &"grabber_highlight", &"grabber_pressed"]
# 引擎默认主题里以像素计的常量，其余是开关、数量或透明度，不能放大。
const DEFAULT_GAPS: Array[StringName] = [&"separation", &"h_separation", &"v_separation", &"line_spacing", &"line_separation", &"arrow_margin", &"item_start_padding", &"item_end_padding", &"indent", &"side_margin", &"icon_separation", &"buttons_width", &"field_and_buttons_separation"]
const BASE := &"_ui_scale_base"
const KEEP_MINIMUM := &"_ui_scale_keep_minimum"
const FONT_BASE := &"_iron_base_font_size"


static func theme_at(scale_factor: float) -> Theme:
	var result := IronTheme.build_theme()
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
		for item in result.get_icon_list(type_name):
			(result.get_icon(item, type_name) as DPITexture).base_scale = scale_factor
	_scale_engine_defaults(result, scale_factor)
	return result


# 勾选框、下拉箭头、滑块等沿用引擎图标，按倍率重新栅格化矢量源，不拉伸位图。
static func _scale_engine_defaults(result: Theme, scale_factor: float) -> void:
	var engine := ThemeDB.get_default_theme()
	for type_name in engine.get_type_list():
		for item in engine.get_icon_list(type_name):
			var icon := engine.get_icon(item, type_name)
			if icon is DPITexture and not result.has_icon(item, type_name):
				var sharp := icon.duplicate() as DPITexture
				sharp.base_scale = (icon as DPITexture).base_scale * scale_factor
				result.set_icon(item, type_name, sharp)
		for item in engine.get_constant_list(type_name):
			if item in DEFAULT_GAPS and not result.has_constant(item, type_name):
				result.set_constant(item, type_name, roundi(float(engine.get_constant(item, type_name)) * scale_factor))
		for item in engine.get_stylebox_list(type_name):
			if not result.has_stylebox(item, type_name):
				result.set_stylebox(item, type_name, _style_at(engine.get_stylebox(item, type_name), scale_factor))


static func apply_tree(root: Control, scale_factor: float) -> void:
	apply_one(root, scale_factor)
	for child in root.get_children():
		if child is Control:
			apply_tree(child, scale_factor)


static func set_base_minimum(control: Control, minimum: Vector2, scale_factor: float) -> void:
	var record: Dictionary = control.get_meta(BASE, {})
	var applied := (minimum * scale_factor).round()
	record[&"minimum"] = [minimum, applied]
	control.set_meta(BASE, record)
	control.custom_minimum_size = applied


static func apply_one(control: Control, scale_factor: float) -> void:
	var record: Dictionary = control.get_meta(BASE, {})
	var same := is_equal_approx(scale_factor, 1.0)
	control.begin_bulk_theme_override()

	if not control.has_meta(KEEP_MINIMUM):
		var minimum: Vector2 = _base_of(record, &"minimum", control.custom_minimum_size)
		if minimum != Vector2.ZERO:
			var applied := (minimum * scale_factor).round()
			record[&"minimum"] = [minimum, applied]
			control.custom_minimum_size = applied
	for key in GAP_OVERRIDES:
		if control.has_theme_constant_override(key):
			var gap: int = _base_of(record, key, control.get_theme_constant(key))
			var applied := roundi(float(gap) * scale_factor)
			record[key] = [gap, applied]
			control.add_theme_constant_override(key, applied)

	if control.has_meta(FONT_BASE):
		var points := IronTheme.scaled_font_size(int(control.get_meta(FONT_BASE)))
		control.add_theme_font_size_override(&"font_size", _rounded(float(points), scale_factor))
	elif control.has_theme_font_size_override(&"font_size"):
		var points: int = _base_of(record, &"font_size", control.get_theme_font_size(&"font_size"))
		var applied := _rounded(float(points), scale_factor)
		record[&"font_size"] = [points, applied]
		control.add_theme_font_size_override(&"font_size", applied)

	for key in STYLE_OVERRIDES:
		if control.has_theme_stylebox_override(key):
			var style: StyleBox = _base_of(record, key, control.get_theme_stylebox(key))
			var applied := style if same else _style_at(style, scale_factor)
			record[key] = [style, applied]
			control.add_theme_stylebox_override(key, applied)

	control.end_bulk_theme_override()
	if not record.is_empty():
		control.set_meta(BASE, record)


static func base_value(control: Control, key: StringName, current: Variant) -> Variant:
	return _base_of(control.get_meta(BASE, {}), key, current)


static func _base_of(record: Dictionary, key: StringName, current: Variant) -> Variant:
	var entry: Array = record.get(key, [])
	return entry[0] if not entry.is_empty() and entry[1] == current else current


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
