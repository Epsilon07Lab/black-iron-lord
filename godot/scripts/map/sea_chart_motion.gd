extends Node2D
## 插画上独立的细笔。只更新屏内近景，不扰动地块、输入和静态绘制批次。
const GOLD := Color("ffe394")
const PEARL := Color("fff9de")
const FOAM := Color("e3fbf3")
const SPARKS := [Vector2(0.28, 0.47), Vector2(0.35, 0.40), Vector2(0.57, 0.34), Vector2(0.69, 0.45)]
const CROWN := [Vector2(0.467, 0.161), Vector2(0.545, 0.15), Vector2(0.606, 0.144)]
const WHITE_WHALE = preload("res://scripts/map/sea_chart_layout.gd").WHITE_WHALE
const MOTIFS := [6, 9, 11, 12, 13, 14, 15, 17, 18, 24, 30, 31, 32, 34, 37, 41, WHITE_WHALE]
var _nearby := []
var _time := 0.0
var _elapsed := 0.0


func _init() -> void:
	set_process(false)
	visibility_changed.connect(_refresh_activity)


func _refresh_activity() -> void:
	set_process(is_visible_in_tree() and not _nearby.is_empty())


func sync(marks: Dictionary, routes: Dictionary, projection: Transform2D, window: Vector2, blend: float) -> void:
	var next := []
	var pixels := projection.x.length()
	var minimum := IronTheme.px(48)
	if blend < 0.5 and pixels * 4.0 >= minimum:
		var bounds := projection.affine_inverse() * Rect2(Vector2.ZERO, window)
		for mark: Dictionary in marks.values():
			if mark.sprite not in MOTIFS or routes.has(mark.id): continue
			if mark.span * pixels < minimum or not bounds.intersects(mark.rect): continue
			next.append(mark)
	if next != _nearby:
		_nearby = next
		_refresh_activity()
		queue_redraw()


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < 1.0 / 24.0: return
	_time = fmod(_time + _elapsed, 60.0)
	_elapsed = 0.0
	queue_redraw()


func _draw() -> void:
	for mark: Dictionary in _nearby:
		var rect: Rect2 = mark.rect
		draw_set_transform(rect.position, 0.0, rect.size)
		# 只在短暂的潮头出现，错开每个落点。
		var phase := fposmod(_time / 10.0 + float(mark.phase), 1.0)
		var t := phase * 3.0
		var strength := sin(PI * minf(1.0, t))
		match int(mark.sprite):
			6, 18, 24, 30, 31, 34:
				if t < 1.0: _bubbles(t, strength)
			9:
				if t < 1.0:
					for i in 5:
						var pulse := maxf(0.0, 1.0 - absf(t * 8.0 - i - 2.0))
						_light(Vector2(0.36 + 0.077 * i, 0.60 + 0.018 * i), Color("87f6ff"), pulse)
			11, 14:
				if t < 1.0:
					var points := SPARKS if mark.sprite == 11 else CROWN
					for i in points.size():
						_star(points[i], maxf(0.0, 1.0 - absf(t * (points.size() + 2) - i - 1.5)))
			12:
				if t < 1.0: _gulls(t, strength)
			13:
				if t < 1.0: _light(Vector2(0.432, 0.34), GOLD, strength * 0.85)
			15:
				if t < 1.0: _star(Vector2(0.468, 0.437), strength * 0.72)
			17:
				_light(Vector2(0.146, 0.39), GOLD, 0.55 + 0.42 * sin(phase * TAU * 3.0))
			32:
				for i in 3:
					var arc := PackedVector2Array()
					for j in 10:
						var a := phase * TAU * 2.0 + TAU * i / 3.0 + j * 0.08
						arc.append(Vector2(0.547, 0.566) + Vector2(cos(a), sin(a) * 0.64) * (0.087 + j * 0.007))
					draw_polyline(arc, Color(FOAM, 0.75), 0.008, true)
			37:
				if t < 1.0: _spray(Vector2(0.40, 0.255), t, strength)
			41:
				if t < 1.0: _spray(Vector2(0.31, 0.59), t, strength)
			WHITE_WHALE:
				if t < 1.0:
					_spray(Vector2(0.145, 0.19), t, strength, Vector2(0.17, -0.04))
					_star(Vector2(0.341, 0.551), strength * 0.56)


func _bubbles(t: float, strength: float) -> void:
	for i in 4:
		var u := fposmod(t + 0.28 * i, 1.0)
		var point := Vector2(0.74 + 0.04 * i + 0.025 * sin(7.0 * u + i), 0.60 - 0.54 * u)
		draw_arc(point, 0.012 + 0.016 * u, 0.0, TAU * 0.81, 12, Color(FOAM, strength * sin(u * PI)), 0.009, true)


func _light(point: Vector2, color: Color, power: float) -> void:
	for i in 5:
		draw_circle(point, 0.09 - i * 0.017, Color(color, power * 0.18), true, -1, true)
	draw_circle(point, 0.018, Color(PEARL, power), true, -1, true)


func _star(point: Vector2, power: float) -> void:
	if power <= 0.01: return
	_light(point, GOLD, power)
	for direction: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
		var ray := direction * (0.067 * power)
		draw_line(point - ray, point + ray, Color(PEARL, power), 0.007, true)


func _gulls(t: float, strength: float) -> void:
	for i in 3:
		var center := Vector2(0.13 + 0.66 * t + i * 0.051, 0.18 - 0.102 * sin(t * PI) + i * 0.043)
		var y := 0.012 * cos(t * 32 + i) - 0.005
		var points := PackedVector2Array([center + Vector2(-0.025, y), center, center + Vector2(0.025, y)])
		draw_polyline(points, Color("3c483f", strength), 0.006, true)


func _spray(start: Vector2, t: float, strength: float, drift := Vector2.ZERO) -> void:
	for i in 9:
		var u := clampf(t * 1.65 - i * 0.07, 0.0, 1.0)
		var offset := Vector2((0.04 + i * 0.023) * (-1 if i % 2 == 0 else 1) * u,
			u * (0.97 * u - 0.86 + i * 0.024))
		draw_circle(start + offset + drift * u, 0.009 + (i % 3) * 0.003, Color(FOAM, sin(u * PI) * strength), true, -1, true)
