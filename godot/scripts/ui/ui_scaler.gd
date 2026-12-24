class_name UiScaler
extends Node

# 局内原生缩放：窗口始终 1:1 输出像素，字号、边距和最小尺寸按 IronTheme.ui_scale 真实放大。
# 界面代码只写 100% 时的基准值。新控件入树后在当帧绘制前统一放大，重建面板不必自行处理。
# 自绘、位置和运行中改动的最小尺寸不经过这里，分别用 IronTheme.px() 与 set_minimum()。

const NATIVE := preload("res://scripts/ui/opening_native_layout.gd")

# 自行管理缩放的子树（开场表单按窗口贴合），整棵跳过。
var excluded: Array[Control] = []

var _root: Control
var _pending: Array[Control] = []
var _queued := false
var _applying := false


func attach(root: Control) -> void:
	_root = root
	root.add_child(self)
	get_tree().node_added.connect(_on_node_added)


# 倍率或字号变化后调用：重建主题并从基准值重新计算整棵界面。
func refresh() -> void:
	_pending.clear()
	_applying = true
	_root.theme = NATIVE.theme_at(IronTheme.ui_scale)
	_apply_tree(_root)
	_applying = false


# 立即处理排队的控件。需要当场测量尺寸时使用。
func flush() -> void:
	_queued = false
	if _pending.is_empty():
		return
	var batch := _pending
	_pending = []
	_applying = true
	for control in batch:
		if is_instance_valid(control) and control.is_inside_tree() and not _is_excluded(control):
			_apply(control)
	_applying = false


# 改动已显示控件的最小尺寸。base 为 100% 时的数值。
static func set_minimum(control: Control, base: Vector2) -> void:
	NATIVE.set_base_minimum(control, base, IronTheme.ui_scale)


# 紧凑栏在 180% 下的 8 像素间距会取整为 14，恰好等于常规栏的基准值。
# 明确记录新基准，避免布局切换时被当成上一次缩放的结果。
static func set_separation(control: BoxContainer, base: int) -> void:
	var record: Dictionary = control.get_meta(NATIVE.BASE, {})
	var applied := roundi(base * IronTheme.ui_scale)
	record[&"separation"] = [base, applied]
	control.set_meta(NATIVE.BASE, record)
	control.add_theme_constant_override(&"separation", applied)


# 最小尺寸已是实际像素（动画、按窗口计算）的控件，缩放时不再相乘。
static func keep_minimum(control: Control) -> void:
	control.set_meta(NATIVE.KEEP_MINIMUM, true)


# 面板当前样式的 100% 基准值，供界面代码在两套样式之间切换。
static func base_stylebox(control: Control, item: StringName) -> StyleBox:
	return NATIVE.base_value(control, item, control.get_theme_stylebox(item)) as StyleBox


func _on_node_added(node: Node) -> void:
	if node is Control and not is_equal_approx(IronTheme.ui_scale, 1.0) and _root.is_ancestor_of(node):
		_queue(node as Control)


func _on_theme_changed(control: Control) -> void:
	# 已显示的按钮重新套样式会写回基准值，这里补上放大。
	if not _applying and not is_equal_approx(IronTheme.ui_scale, 1.0) and control.is_inside_tree():
		_queue(control)


func _queue(control: Control) -> void:
	_pending.append(control)
	if not _queued:
		_queued = true
		flush.call_deferred()


func _is_excluded(control: Control) -> bool:
	for branch in excluded:
		if branch == control or branch.is_ancestor_of(control):
			return true
	return false


func _apply_tree(control: Control) -> void:
	if control in excluded:
		return
	_apply(control)
	for child in control.get_children():
		if child is Control:
			_apply_tree(child as Control)


func _apply(control: Control) -> void:
	if control != _root:
		NATIVE.apply_one(control, IronTheme.ui_scale)
		var watch := _on_theme_changed.bind(control)
		if not control.has_meta(&"_ui_scale_watched"):
			control.set_meta(&"_ui_scale_watched", true)
			control.theme_changed.connect(watch)
