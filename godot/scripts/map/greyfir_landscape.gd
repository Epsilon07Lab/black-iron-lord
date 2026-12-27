extends Node2D
## 独立于战役随机序列。一个坐标生成一份布景，舆图与沙盘按相同落点绘制。
const HEIGHTS := 0
const WOOD := 1
const MEADOW := 2
const SHEETS := [
	preload("res://assets/greyfir/heights.png"),
	preload("res://assets/greyfir/woodland.png"),
	preload("res://assets/greyfir/meadow.png"),
]
const DIRECTIONS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1)]
const BUILDINGS := ["village", "port", "manor_seat", "city", "fortress", "farmland"]

class Mark:
	var offset: Vector2
	var sheet: int
	var sprite: int
	var height: float
	var width: float
	var yaw: float

	func _init(at: Vector2, page: int, index: int, k: float, rng: RandomNumberGenerator) -> void:
		offset = at
		sheet = page
		sprite = index
		height = k
		width = rng.randf_range(0.85, 1.15)
		yaw = rng.randf_range(-PI, PI)


var tiles := {}
var _field := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _material := ShaderMaterial.new()
var _revision := -1


func _init() -> void:
	_field.frequency = 0.34
	_field.fractal_octaves = 3
	_material.shader = preload("res://scripts/map/greyfir_ink.gdshader")
	material = _material
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func sync(canvas, projection: Transform2D, radius: float) -> void:
	if _revision != canvas.revision:
		_revision = canvas.revision
		_update_tiles(canvas, radius)
	transform = projection.scaled_local(Vector2.ONE * radius)
	_material.set_shader_parameter("pixels", canvas.size)
	_material.set_shader_parameter("pivot", canvas.lens.pivot)
	_material.set_shader_parameter("blend", canvas.lens.blend)


func _update_tiles(canvas, radius: float) -> void:
	var known := {}
	for h: Dictionary in canvas.world_hexes:
		if not (h.explored or canvas.vision_visible.has(h.id)):
			continue
		if h.terrain in ["mountain", "hills", "forest", "plains", "basin", "swamp"] and h.nodeType not in BUILDINGS:
			known[Vector2i(h.q, h.r)] = h
	var next := {}
	var changed := tiles.size() != known.size()
	_field.seed = int(canvas.map_seed) & 0x7fffffff
	for coord: Vector2i in known:
		var h: Dictionary = known[coord]
		var mask := 0
		if h.terrain in ["mountain", "hills"]:
			for i in 6:
				var other: Vector2i = coord + DIRECTIONS[i]
				if known.has(other) and known[other].terrain in ["mountain", "hills"]:
					mask |= 1 << i
		var seen: bool = canvas.vision_visible.has(h.id)
		var key := [canvas.map_seed, h.terrain, mask, seen, h.get("hasRoad", false)]
		if tiles.has(h.id) and tiles[h.id].key == key:
			next[h.id] = tiles[h.id]
			continue
		var center: Vector2 = canvas.hex_to_world(h.q, h.r) / radius
		_rng.seed = hash([coord, canvas.map_seed])
		var marks: Array[Mark] = []
		if h.terrain in ["mountain", "hills"]:
			_ridge(marks, center, mask, h.terrain == "hills")
		else:
			_forest(marks, center, h.terrain == "forest", h.get("hasRoad", false))
		next[h.id] = {"center": center, "key": key, "marks": marks, "seen": seen}
		changed = true
	tiles = next
	if changed:
		queue_redraw()


func _ridge(marks: Array[Mark], center: Vector2, mask: int, hill: bool) -> void:
	# 双角求平均，反向相邻的两段山脊有相同的轴线。只在正向三条边生成连接峰。
	var direction := Vector2.ZERO
	for i in 6:
		if mask & (1 << i):
			direction += Vector2.from_angle(i * TAU / 3.0)
	var slope := _field.get_noise_2dv(center)
	var axis := Vector2.from_angle(direction.angle() * 0.5 + slope * 0.55)
	var anchor := axis * _rng.randf_range(-0.23, 0.23) + Vector2(0, 0.17 + slope * 0.26)
	var height := _rng.randf_range(0.80, 1.04) if hill else _rng.randf_range(0.94, 1.26)
	var index := _rng.randi_range(12, 23) if hill else _rng.randi_range(0, 5)
	marks.append(Mark.new(anchor, HEIGHTS, index, height, _rng))
	var side := -1
	for i in 3:
		if mask & (1 << i) and _rng.randf() < (0.32 if hill else 0.57):
			side = i
			break
	if side >= 0 or _rng.randf() < 0.52:
		var along := Vector2.from_angle(side * PI / 3.0) if side >= 0 else axis * (-1 if axis.dot(anchor) > 0 else 1)
		var foot := along * _rng.randf_range(0.57, 0.76) + Vector2(0, 0.18)
		var small := _rng.randi_range(12, 23) if hill else _rng.randi_range(6, 11)
		marks.append(Mark.new(foot, HEIGHTS, small, _rng.randf_range(0.46, 0.70), _rng))
	# 林缘的矮木向山麓延伸，给峰顶和文字留出空间。
	for i in _rng.randi_range(0, 3 if hill else 1):
		var side_tree := Vector2(_rng.randf_range(0.44, 0.69) * (-1 if i % 2 else 1), _rng.randf_range(0.24, 0.52))
		if side_tree.distance_to(anchor) > 0.60 and side_tree.distance_to(marks[-1].offset) > 0.42:
			marks.append(Mark.new(side_tree, WOOD, _rng.randi_range(0, 7), _rng.randf_range(0.38, 0.57), _rng))
	var rock := Vector2(_rng.randf_range(-0.44, 0.44), _rng.randf_range(0.50, 0.70))
	marks.append(Mark.new(rock, MEADOW, _rng.randi_range(18, 23), 0.23, _rng))


func _forest(marks: Array[Mark], center: Vector2, dense: bool, road: bool) -> void:
	# 世界空间的连续噪声决定疏密。树冠之间留最小间距，格边保留半个间距。
	var broadleaf := 0.26 + 0.42 * _field.get_noise_2dv(center * 0.53)
	for i in (76 if dense else 13):
		var d := Vector2(_rng.randf_range(-0.80, 0.80), _rng.randf_range(-0.94, 0.94))
		if absf(d.y) + absf(d.x) / sqrt(3.0) > 0.92 or (road and d.length_squared() < 0.10):
			continue
		var n := _field.get_noise_2dv((center + d) * 1.55)
		var chance := clampf(0.51 + 1.35 * n, 0.08, 0.99) if dense else 0.10 + maxf(n, 0.0) * 0.36
		if _rng.randf() > chance:
			continue
		var k := _rng.randf_range(0.5, 1.08) * (1.0 + 0.28 * n) if dense else _rng.randf_range(0.42, 0.74)
		var room := true
		for tree in marks:
			if d.distance_squared_to(tree.offset) < pow(0.144 * (tree.height + k), 2):
				room = false
				break
		if room:
			var sprite := _rng.randi_range(8, 15) if _rng.randf() < broadleaf else _rng.randi_range(0, 7)
			if _rng.randf() < 0.12:
				sprite = _rng.randi_range(16, 23)
			marks.append(Mark.new(d, WOOD, sprite, k, _rng))
	for i in _rng.randi_range(1, 3):
		var d := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.31, 0.74)
		marks.append(Mark.new(d, MEADOW, _rng.randi_range(0, 17), _rng.randf_range(0.13, 0.23), _rng))


# 只在地貌或视野变化时提交三张图集。平移、缩放与揭幕只更新变换和着色器。
func _draw() -> void:
	var groups := [[], [], []]
	for tile: Dictionary in tiles.values():
		for mark: Mark in tile.marks:
			groups[mark.sheet].append([tile.center + mark.offset, mark, tile.seen])
	for page in [MEADOW, HEIGHTS, WOOD]:
		var group: Array = groups[page]
		if group.is_empty():
			continue
		if page != MEADOW:
			group.sort_custom(func(a, b): return a[0].y < b[0].y)
		var pts := PackedVector2Array()
		var uv := PackedVector2Array()
		var colors := PackedColorArray()
		var indices := PackedInt32Array()
		for entry: Array in group:
			var m: Mark = entry[1]
			var extent := Vector2.ONE * m.height
			var base := 0.93
			var row := floori(m.sprite / 6.0)
			match page:
				HEIGHTS:
					extent *= Vector2(1.47, 1.48) if m.sprite < 12 else Vector2(1.38, 1.18)
					base = [0.85, 0.84, 0.72, 0.67][row]
				WOOD:
					extent *= 0.62 if m.sprite < 8 else (0.48 if m.sprite < 16 else 0.32)
					if m.sprite >= 16:
						base = 0.80
				MEADOW:
					base = [0.91, 0.78, 0.76, 0.64][row]
			extent.x *= m.width
			var cell := Vector2(m.sprite % 6, row)
			var start := pts.size()
			for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
				pts.append(entry[0] + (corner - Vector2(0.5, base)) * extent)
				uv.append((cell + corner * 0.984 + Vector2.ONE * 0.008) / Vector2(6, 4))
				colors.append(Color(corner.x, corner.y, base if page == WOOD else 0.0, 1 if entry[2] else 0))
			for index in [0, 1, 2, 0, 2, 3]:
				indices.append(start + index)
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, pts, colors, uv,
			PackedInt32Array(), PackedFloat32Array(), SHEETS[page].get_rid())
