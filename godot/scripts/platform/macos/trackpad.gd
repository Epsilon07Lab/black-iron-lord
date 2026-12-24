extends RefCounted

# Godot 4.7 的 macOS 后端对精确滚动量乘以 0.03，已处理自然滚动方向和惯性。
# 将增量还原成屏幕点再换算为当前窗口像素，不受游戏字号或地图倍率影响。
static func scroll_pixels(delta: Vector2, window: Window) -> Vector2:
	return delta * DisplayServer.screen_get_scale(window.current_screen) / 0.03
