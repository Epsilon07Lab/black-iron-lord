extends Node2D
## 村路仅为舆图笔触，不接入官道路网或行军消耗。64 个绘图单位为一格半径。
const UNIT := 64.0
const HOMES := ["city", "manor_seat", "village", "port", "fortress"]
const MINES := ["iron_mine", "silver_mine", "gold_mine", "stone_quarry", "mana_crystal"]
const HOUSES := preload("res://assets/illuminated/countryside.png")
const TREES := preload("res://assets/illuminated/groves.png")
const STEPS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1)]

var _revision := -1
var _seed := 0
var _land := {}
var _lanes := {}
var _cottages := []
var _hedges := []
var _models_visible := false


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func sync(canvas, projection: Transform2D, radius: float) -> void:
	if canvas.revision != _revision:
		_revision = canvas.revision
		_rebuild(canvas)
	transform = projection.scaled_local(Vector2.ONE * radius / UNIT)
	var use_models: bool = canvas.lens.blend >= 0.5
	if _models_visible != use_models:
		_models_visible = use_models
		queue_redraw()
	modulate.a = smoothstep(0.42, 1.02, canvas.zoom_level)
	visible = modulate.a > 0.0


func _rebuild(canvas) -> void:
	var known := {}
	var homes: Array[Vector2i] = []
	for h: Dictionary in canvas.world_hexes:
		if not h.explored and not canvas.vision_visible.has(h.id):
			continue
		if h.terrain == "ocean":
			continue
		var qr := Vector2i(h.q, h.r)
		if h.nodeType in HOMES:
			homes.append(qr)
		var road: bool = h.get("hasRoad", false)
		var district: bool = h.ownerId == "player" and h.get("districtId") != null and h.districtId != ""
		known[qr] = [h.terrain, h.nodeType, road, district]
	if _seed == canvas.map_seed and known == _land:
		return
	_land = known
	_seed = canvas.map_seed
	_lanes.clear()
	_cottages.clear()
	_hedges.clear()
	homes.sort()
	for home in homes:
		_link(home)
		_yard(home)
	_round_bends()
	queue_redraw()


# 向相邻田地或林缘展开小院，避开军团、城墙和下方地名。
func _yard(home: Vector2i) -> void:
	if _land[home][1] != "village":
		return
	var side := 1.0
	for step: Vector2i in STEPS:
		if not _land.has(home + step):
			continue
		var neighbor: Array = _land[home + step]
		if neighbor[0] in ["forest", "farmland"] or neighbor[1] == "farmland":
			side = signf(step.x + step.y * 0.5)
			break
	var base := Vector2((home.x + home.y * 0.5) * sqrt(3.0), 1.5 * home.y) * UNIT
	_cottages.append([base + Vector2(side * 32, -16), 15])
	_cottages.append([base + Vector2(side * 34, 6), 11])
	_hedges.append([base + Vector2(-side * 29, -13), 6, 23])


# 只穿过已知的开阔陆地。遇到林缘、矿场、农田或聚落即止，最多走三步。
func _link(home: Vector2i) -> void:
	var queue: Array[Vector2i] = [home]
	var depth := {home: 0}
	var parent := {}
	var candidates := []
	var start := hash([home, _seed]) % 6
	var cursor := 0
	while cursor < queue.size():
		var here := queue[cursor]
		cursor += 1
		var steps: int = depth[here] + 1
		var src: Array = _land[here]
		for i in 6:
			var qr: Vector2i = here + STEPS[(start + i) % 6]
			if depth.has(qr) or not _land.has(qr):
				continue
			var dst: Array = _land[qr]
			depth[qr] = steps
			# 有官道的相邻节点之间不重画土路。
			if (src[2] and (dst[2] or dst[3])) or (dst[2] and src[3]):
				continue
			parent[qr] = here
			var rank := 0
			if dst[1] in HOMES:
				rank = 1
			elif dst[1] == "farmland" or dst[0] == "farmland":
				rank = 2
			elif dst[1] in MINES or dst[0] == "forest":
				rank = 3
			elif steps < 3 and not dst[2] and dst[0] in ["plains", "basin", "hills"]:
				queue.append(qr)
			if rank != 0 and (steps < 3 or rank == 1):
				candidates.append([steps + rank, qr])
	candidates.sort_custom(func(a, b): return a[0] < b[0])
	var branches := {}
	for pair: Array in candidates:
		var target: Vector2i = pair[1]
		var first := target
		while parent[first] != home:
			first = parent[first]
		if branches.has(first) or (target != first and _served(target)):
			continue
		branches[first] = true
		var endpoint := target
		while endpoint != home:
			var prev: Vector2i = parent[endpoint]
			_stretch(prev, endpoint)
			endpoint = prev
		if branches.size() >= 3:
			break


# 两座村庄不必同时向同一处矿井或农田绕行。
func _served(target: Vector2i) -> bool:
	if _land[target][1] in HOMES:
		return false
	for step: Vector2i in STEPS:
		var other := target + step
		if _lanes.has([target, other] if target < other else [other, target]):
			return true
	return false


# 只把二岔弯道磨圆，路口和建筑入口仍然共用同一个落点。
func _round_bends() -> void:
	var ends := {}
	for key: Array in _lanes:
		for i in 2:
			ends.get_or_add(key[i], []).append([_lanes[key], 0 if i == 0 else 16, 1 if i == 0 else -1])
	for qr: Vector2i in ends:
		if ends[qr].size() != 2 or _land[qr][1] in HOMES:
			continue
		var a: Array = ends[qr][0]
		var b: Array = ends[qr][1]
		var elbow: Vector2 = a[0][a[1]]
		var start: Vector2 = a[0][a[1] + 5 * a[2]]
		var finish: Vector2 = b[0][b[1] + 5 * b[2]]
		for j in 5:
			var t := 0.5 - j * 0.1
			a[0][a[1] + j * a[2]] = start.bezier_interpolate(elbow, elbow, finish, t)
			b[0][b[1] + j * b[2]] = finish.bezier_interpolate(elbow, elbow, start, t)


func _center(qr: Vector2i) -> Vector2:
	var center := Vector2((qr.x + 0.5 * qr.y) * sqrt(3.0), 1.5 * qr.y)
	var salt := hash([_seed, qr, "yard"])
	return (center + Vector2.from_angle((salt % 100) * TAU / 100.0) * 0.14) * UNIT


# 同一条路无论从哪端到达，都共用一条贝塞尔线和一组路旁点缀。
func _stretch(a: Vector2i, b: Vector2i) -> void:
	var key := [a, b] if a < b else [b, a]
	if _lanes.has(key):
		return
	var salt := hash([_seed, key, "lane"])
	var begin := _center(key[0])
	var finish := _center(key[1])
	var across := begin.direction_to(finish).orthogonal()
	var left := begin.lerp(finish, 0.31) + across * float(salt % 41 - 20)
	var right := begin.lerp(finish, 0.69) + across * float((salt >> 8) % 41 - 20)
	var line := PackedVector2Array()
	for i in 17:
		line.append(begin.bezier_interpolate(left, right, finish, i / 16.0))
	_lanes[key] = line
	# 农舍填在弯道内侧，避免向相邻的水域或迷雾伸出。
	var midpoint := (begin + finish) * 0.5
	var drift := (line[8] - midpoint).dot(across)
	var side := 1.0 if drift < 0 else -1.0
	var offset := across * side
	var house: bool = (_land[a][1] in HOMES or _land[b][1] in HOMES) and salt % 3 == 0
	if house:
		_cottages.append([line[8] + offset * 11.0, 13 + 2 * ((salt >> 16) % 2)])
	var bump := 2 if house else 0
	for j in 4:
		var at := line[6 + bump + j] - offset * (5.0 + (salt >> (j * 3)) % 3)
		_hedges.append([at, 4 + (salt >> (j + 20)) % 4, 9 + (salt >> (j + 13)) % 5])


# 同一条带同时绘制淡出的边沿、墨线和路面。所有小径合批，平移时只更新变换。
const OFFSETS := [-2.35, -1.66, -1.0, 1.0, 1.66, 2.35]
const TINTS := [Color("80522c00"), Color("80522c99"), Color("efd19eea"),
	Color("efd19eea"), Color("80522c99"), Color("80522c00")]


func _fade_end(qr: Vector2i) -> bool:
	var land: Array = _land[qr]
	return land[1] not in HOMES and (land[0] not in ["plains", "basin", "hills"] or land[1] in MINES or land[1] == "farmland")


func _draw() -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var stride := OFFSETS.size()
	for key: Array in _lanes:
		var line: PackedVector2Array = _lanes[key]
		var fade_start := _fade_end(key[0])
		var fade_end := _fade_end(key[1])
		var last := line.size() - 1
		for i in line.size():
			var normal := line[maxi(0, i - 1)].direction_to(line[mini(last, i + 1)]).orthogonal()
			var alpha := minf(1.0, i / 6.0 if fade_start else 1.0)
			if fade_end:
				alpha = minf(alpha, (last - i) / 6.0)
			for j in stride:
				var n := points.size()
				var tint: Color = TINTS[j]
				points.append(line[i] + normal * OFFSETS[j])
				colors.append(Color(tint, tint.a * alpha))
				if i > 0 and j > 0:
					indices.append(n - stride - 1)
					indices.append(n - stride)
					indices.append(n)
					indices.append(n - stride - 1)
					indices.append(n)
					indices.append(n - 1)
	if not indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, points, colors)
	if _models_visible:
		return
	for hedge: Array in _hedges:
		_stamp(TREES, hedge[0], hedge[1], hedge[2])
	for cottage: Array in _cottages:
		_stamp(HOUSES, cottage[0], cottage[1], 24.0)


func _stamp(sheet: Texture2D, at: Vector2, sprite: int, width: float) -> void:
	var cell := sheet.get_size() / 4.0
	var source := Rect2(Vector2(sprite % 4, floori(sprite / 4.0)) * cell, cell).grow(-3)
	var extent := Vector2.ONE * width
	draw_texture_rect_region(sheet, Rect2(at - extent * 0.5, extent), source)
