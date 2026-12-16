extends Control

## Small, non-interactive reveal indicator for the hex hover card.
const TRACK_COLOR := Color(0.60, 0.54, 0.42, 0.36)
const FILL_COLOR := Color(0.93, 0.76, 0.47, 0.96)
const STROKE := 2.0
const MAX_RADIUS := 6.5
const START_ANGLE := -PI * 0.5

var progress: float = 0.0:
	set(value):
		var next := clampf(value, 0.0, 1.0) if is_finite(value) else 0.0
		if progress != next:
			progress = next
			queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(18.0, 18.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	resized.connect(queue_redraw)


func _draw() -> void:
	var radius := minf(MAX_RADIUS, minf(size.x, size.y) * 0.5 - STROKE)
	if radius <= 0.0:
		return
	var center := size * 0.5
	draw_arc(center, radius, START_ANGLE, START_ANGLE + TAU, 48, TRACK_COLOR, STROKE, true)
	if progress > 0.0:
		var segments := maxi(2, ceili(48.0 * progress))
		draw_arc(center, radius, START_ANGLE, START_ANGLE + TAU * progress, segments, FILL_COLOR, STROKE, true)
