class_name StockChart
extends Control

# ============================================================================
# 股价涨跌折线图：完整模式带网格、基准价/持仓均价参考线与悬停读数；
# compact 模式仅绘制迷你走势线，用于行情列表。
# ============================================================================

var compact: bool = false

var _series: Array[int] = []
var _base_price: int = 0
var _avg_cost: int = 0
var _end_year: int = 1952
var _end_month: int = 3
var _hover_idx: int = -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_data(series: Array, base_price: int, avg_cost: int = 0, end_year: int = 1952, end_month: int = 3) -> void:
	_series.clear()
	for v in series:
		_series.append(int(v))
	_base_price = base_price
	_avg_cost = avg_cost
	_end_year = end_year
	_end_month = end_month
	_hover_idx = -1
	mouse_filter = Control.MOUSE_FILTER_IGNORE if compact else Control.MOUSE_FILTER_PASS
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if compact or not (event is InputEventMouseMotion):
		return
	var idx := _index_at(get_local_mouse_position().x)
	if idx != _hover_idx:
		_hover_idx = idx
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover_idx != -1:
		_hover_idx = -1
		queue_redraw()


func _plot_rect() -> Rect2:
	var u := IronTheme.ui_scale
	if compact:
		return Rect2(Vector2(1, 2) * u, size - Vector2(2, 4) * u)
	return Rect2(Vector2(46, 10) * u, size - Vector2(58, 34) * u)


func _index_at(x: float) -> int:
	if _series.size() < 2:
		return -1
	var r := _plot_rect()
	var t := clampf((x - r.position.x) / maxf(1.0, r.size.x), 0.0, 1.0)
	return roundi(t * float(_series.size() - 1))


func _point(i: int, lo: float, hi: float, r: Rect2) -> Vector2:
	var n := maxi(1, _series.size() - 1)
	var x := r.position.x + r.size.x * float(i) / float(n)
	var y := r.position.y + r.size.y * (1.0 - (float(_series[i]) - lo) / maxf(1.0, hi - lo))
	return Vector2(x, y)


func _month_label(offset: int) -> String:
	var idx := _end_year * 12 + (_end_month - 1) - offset
	return "%d年%d月" % [floori(float(idx) / 12.0), ((idx % 12) + 12) % 12 + 1]


func _draw() -> void:
	var r := _plot_rect()
	var font := IronTheme.get_font()
	var fs := IronTheme.native_font_size(IronTheme.TYPE_SECONDARY)
	var u := IronTheme.ui_scale
	if not compact:
		draw_style_box(IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 5, 1, 0, 0), Rect2(Vector2.ZERO, size))
	if _series.is_empty():
		return
	if _series.size() < 2 and not compact:
		draw_string(font, Vector2(r.position.x, r.get_center().y), "交易所开市满一个月后显示走势", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, IronTheme.INK_MUTED)

	var lo := float(_series.min())
	var hi := float(_series.max())
	if not compact:
		if _base_price > 0:
			lo = minf(lo, float(_base_price))
			hi = maxf(hi, float(_base_price))
		if _avg_cost > 0:
			lo = minf(lo, float(_avg_cost))
			hi = maxf(hi, float(_avg_cost))
	var pad := maxf(1.0, (hi - lo) * 0.12)
	lo -= pad
	hi += pad

	var up: bool = _series.back() >= _series.front()
	var line_col := IronTheme.MOSS_BRIGHT if up else IronTheme.RUST_BRIGHT
	var fill_col := IronTheme.MOSS_SUBTLE if up else IronTheme.RUST_SUBTLE

	if not compact:
		for g in 4:
			var gy := r.position.y + r.size.y * float(g) / 3.0
			draw_line(Vector2(r.position.x, gy), Vector2(r.end.x, gy), IronTheme.BORDER_SUBTLE, 1.0)
			var gv := hi - (hi - lo) * float(g) / 3.0
			draw_string(font, Vector2(2 * u, gy + fs * 0.35), str(roundi(gv)), HORIZONTAL_ALIGNMENT_RIGHT, 38 * u, fs, IronTheme.INK_MUTED)
		_draw_ref_line(_base_price, lo, hi, r, IronTheme.BRONZE_DIM, "基准", font, fs)
		_draw_ref_line(_avg_cost, lo, hi, r, IronTheme.STEEL_BRIGHT, "均价", font, fs)

	if _series.size() >= 2:
		var pts := PackedVector2Array()
		for i in _series.size():
			pts.append(_point(i, lo, hi, r))
		var poly := pts.duplicate()
		poly.append(Vector2(r.end.x, r.end.y))
		poly.append(Vector2(r.position.x, r.end.y))
		draw_colored_polygon(poly, fill_col)
		draw_polyline(pts, line_col, (1.5 if compact else 2.0) * u, true)

	var last := _point(_series.size() - 1, lo, hi, r)
	draw_circle(last, (2.0 if compact else 3.5) * u, line_col)
	if compact:
		return

	draw_string(font, Vector2(r.position.x, size.y - 6 * u), _month_label(_series.size() - 1), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, IronTheme.INK_MUTED)
	draw_string(font, Vector2(r.end.x - 80 * u, size.y - 6 * u), "本月", HORIZONTAL_ALIGNMENT_RIGHT, 80 * u, fs, IronTheme.INK_MUTED)

	if _hover_idx >= 0 and _hover_idx < _series.size():
		var hp := _point(_hover_idx, lo, hi, r)
		draw_line(Vector2(hp.x, r.position.y), Vector2(hp.x, r.end.y), IronTheme.BORDER_STRONG, 1.0)
		draw_circle(hp, 4.0 * u, IronTheme.BRONZE_BRIGHT)
		var txt := "%s  %d 金" % [_month_label(_series.size() - 1 - _hover_idx), _series[_hover_idx]]
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12.0 * u
		var bx := clampf(hp.x - tw / 2.0, r.position.x, r.end.x - tw)
		var by := r.position.y + 2.0 * u if hp.y > r.position.y + 30.0 * u else r.end.y - (fs + 10.0 * u)
		draw_style_box(IronTheme.make_box(IronTheme.BG_ELEVATED, IronTheme.BRONZE_BORDER, 4, 1, 0, 0), Rect2(bx, by, tw, fs + 8.0 * u))
		draw_string(font, Vector2(bx + 6 * u, by + fs + 2.0 * u), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, IronTheme.INK_PRIMARY)


func _draw_ref_line(value: int, lo: float, hi: float, r: Rect2, col: Color, label: String, font: Font, fs: int) -> void:
	if value <= 0:
		return
	var y := r.position.y + r.size.y * (1.0 - (float(value) - lo) / maxf(1.0, hi - lo))
	draw_dashed_line(Vector2(r.position.x, y), Vector2(r.end.x, y), col, IronTheme.ui_scale, 5.0 * IronTheme.ui_scale)
	var width := 90.0 * IronTheme.ui_scale
	draw_string(font, Vector2(r.end.x - width, y - 3 * IronTheme.ui_scale), "%s %d" % [label, value], HORIZONTAL_ALIGNMENT_RIGHT, width, fs, col)
