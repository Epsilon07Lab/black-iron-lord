extends RefCounted
## 灰杉镜头的倍率以战役开局取景为参照，地图仍由 HexCanvas 持有。
const NEAR_ENTER := 1.58
const NEAR_EXIT := 1.39
const RELIEF_ZOOM := 2.36
const BLEND_DURATION := 0.55
const CLOUD_DURATION := 0.35

var pivot := Vector2.ZERO
var blend := 0.0
var near_mode := false
var flat_only := false
var cloud_enabled := true
var cloud_alpha := 1.0
var _progress := 0.0
var _cloud_t := 1.0
var _return_rate := 0.0
var _target_zoom := 1.0


func pitch_deg() -> float:
	return lerpf(90.0, 50.0, blend)


func vertical_scale() -> float:
	return sin(deg_to_rad(pitch_deg()))


# 底图、山林、兵模和沙盘共用同一圈椭圆渐变。返回外沿半径和过渡带宽度（像素）。
func reveal_edge(win: Vector2) -> Vector2:
	var farthest := pivot.abs().max((win - pivot).abs()) / Vector2(1.0, 0.72)
	var soft := maxf(1.0, minf(win.x, win.y) * 0.16)
	return Vector2(blend * (farthest.length() + soft + 1.0), soft)


func reset(near := false) -> void:
	near_mode = near
	_progress = 1.0 if near and not flat_only else 0.0
	blend = _progress
	_return_rate = 0.0


func zoom_base(current: float, shrinking: bool) -> float:
	return _target_zoom if shrinking and _return_rate > 0.0 else current


func aim(current: float, target: float, reference: float, anchor: Vector2) -> float:
	pivot = anchor
	if target >= reference * NEAR_ENTER:
		near_mode = true
	elif target <= reference * NEAR_EXIT:
		near_mode = false
	_target_zoom = target
	_return_rate = 0.0
	if not near_mode and blend > 0.0 and target < current:
		_return_rate = (current - target) / blend
		return current
	return target


func settled() -> bool:
	return blend == (1.0 if near_mode and not flat_only else 0.0) and cloud_alpha == (1.0 if cloud_enabled else 0.0)


func tick(dt: float, current: float) -> float:
	var goal := 1.0 if near_mode and not flat_only else 0.0
	_progress = move_toward(_progress, goal, dt / BLEND_DURATION) if not flat_only else 0.0
	blend = smoothstep(0.0, 1.0, _progress)
	_cloud_t = move_toward(_cloud_t, 1.0, dt / CLOUD_DURATION) if cloud_enabled else 0.0
	cloud_alpha = smoothstep(0.0, 1.0, _cloud_t)
	if _return_rate == 0.0:
		return current
	var result := _target_zoom + _return_rate * blend
	if blend == 0.0:
		_return_rate = 0.0
	return result
