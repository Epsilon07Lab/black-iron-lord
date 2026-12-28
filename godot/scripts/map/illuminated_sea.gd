extends Node2D
## 海图插画只读已探索水域。贴图和波纹随世界移动，不拦截地图输入。
const SHEET := preload("res://assets/illuminated/maritime.png")
const NEIGHBORS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1)]
var marks := {}
var _seed := 0


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


# 候选点优先级只由世界种子和坐标决定，揭开迷雾时不会把邻近的图案挤走。
func _priority(qr: Vector2i) -> int:
	return hash([_seed, qr, "chart"])


func _spaced(qr: Vector2i, priority: int) -> bool:
	for q in range(-2, 3):
		for r in range(maxi(-2, -2 - q), mini(2, 2 - q) + 1):
			if _priority(qr + Vector2i(q, r)) > priority:
				return false
	return true


func update_chart(canvas, water: Dictionary, vessels: Dictionary = {}) -> void:
	_seed = canvas.map_seed
	var next := {}
	for qr: Vector2i in water:
		var id: String = water[qr]
		if canvas.vision_visible.has(id) and (canvas.legions_by_hex.has(id) or vessels.has(id)):
			continue
		var rank := _priority(qr)
		if rank < 0xb0000000 or not _spaced(qr, rank):
			continue
		var clear := true
		for step: Vector2i in NEIGHBORS:
			var adjacent: String = water.get(qr + step, "")
			if adjacent.is_empty() or (canvas.vision_visible.has(adjacent) and (canvas.legions_by_hex.has(adjacent) or vessels.has(adjacent))):
				clear = false
				break
		var variant := hash([qr, _seed, "motif"])
		# 船帆插画留给真实舰队；海图装饰只画海兽、鱼群和海鸟。
		var sprite := variant % 4 if clear and variant % 3 == 0 else 8 + variant % 4
		var span := 0.98 if sprite >= 8 else 2.92
		var world := Vector2((qr.x + qr.y * 0.5) * sqrt(3.0), qr.y * 1.5)
		next[qr] = {"position": world, "sprite": sprite, "span": span}
	if marks != next:
		marks = next
		queue_redraw()


func _draw() -> void:
	var cell := SHEET.get_size() / 4.0
	for mark: Dictionary in marks.values():
		var sprite: int = mark.sprite
		var origin := Vector2(sprite % 4, floori(sprite / 4.0)) * cell
		var extent: Vector2 = Vector2.ONE * mark.span
		var src := Rect2(origin, cell).grow(-3.0)
		var tint := Color(1.0, 0.98, 0.90, 0.94)
		draw_texture_rect_region(SHEET, Rect2(mark.position - extent * 0.5, extent), src, tint)
