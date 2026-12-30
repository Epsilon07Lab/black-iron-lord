extends Node2D
## 独立于战役随机序列。一个坐标生成一份布景，舆图与沙盘按相同落点绘制。
const Border = preload("res://scripts/map/border_estates.gd")
const HEIGHTS := 0
const WOOD := 1
const MEADOW := 2
const PLACE := 3
const FARM := 4
const MANOR := 5
const SEASONS := 6
const PROSPECTS := 7
const BORDER := 8
const SHEETS := [
	preload("res://assets/illuminated/ridges.png"),
	preload("res://assets/illuminated/groves.png"),
	preload("res://assets/greyfir/meadow.png"),
	preload("res://assets/illuminated/settlements.png"),
	preload("res://assets/illuminated/countryside.png"),
	preload("res://assets/illuminated/manor.png"),
	preload("res://assets/illuminated/field_seasons.png"),
	preload("res://assets/illuminated/prospects.png"),
	Border.SHEET,
]
const DIRECTIONS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1)]
const BUILDINGS := Border.SETTLEMENTS + ["farmland"]
const SITES := {
	"forest_grove": 0, "stone_quarry": 1, "iron_mine": 2, "silver_mine": 3,
	"mana_crystal": 4, "gold_mine": 5, "spice_estate": 6, "ancient_ruin": 7,
	"coal": 8, "horses": 9, "mithril": 10, "outpost": 11,
	"desert": 12, "tundra": 13, "swamp": 14, "pirate_lair": 15,
}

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
var _places := {}
var _border_places := {}
var _prospects := {}
var _farms := {}
var _season := ""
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
	_material.set_shader_parameter("reveal_edge", canvas.lens.reveal_edge(canvas.size))


# 轴坐标相距一至三步时，q + 4r 的差值非零且绝对值不超过 12。
# 因此模 13 后不会撞图，风车和谷仓共用一个余数。
static func farm_sprite(qr: Vector2i, seed_value: int, variant: int) -> int:
	var band := posmod((qr.x + 4 * qr.y + seed_value) * (1 + posmod(seed_value, 12)), 13)
	return 13 if band == 12 and variant % 4 != 0 else band


static func prospect(h: Dictionary, seen: bool) -> String:
	# 不在战争迷雾下暴露海盗巢穴或新建哨站。
	if h.terrain == "ocean":
		return "pirate_lair" if seen and h.has("pirateLair") else ""
	if seen and h.get("outpost") is Dictionary and not h.outpost.has("voyage") and not h.outpost.has("colony"):
		return "outpost"
	if h.get("deposit") in ["coal", "horses", "mithril"]:
		return h.deposit
	if h.nodeType in SITES:
		return h.nodeType
	if h.nodeType == "none" and h.terrain in SITES:
		return h.terrain
	return ""


func _update_tiles(canvas, radius: float) -> void:
	var known := {}
	var settlements := {}
	var cropland := {}
	var places := {}
	var border_places := {}
	var farms := {}
	var prospects := {}
	var paths: Dictionary = canvas.art.highways.paths
	for h: Dictionary in canvas.world_hexes:
		var visible_now: bool = canvas.vision_visible.has(h.id)
		if not (h.explored or visible_now):
			continue
		var site := prospect(h, visible_now)
		var built: bool = visible_now and not canvas.district_models.get(h.id, []).is_empty()
		var garrison: bool = visible_now and canvas.legions_by_hex.has(h.id)
		if not site.is_empty():
			var pos: Vector2 = canvas.hex_to_world(h.q, h.r) / radius
			var width := 0.88 if built else 1.05
			var mirror := false
			if site == "pirate_lair":
				if canvas.fleets_by_hex.has(h.id) or canvas.boats_by_hex.has(h.id) or canvas.merchants_by_hex.has(h.id):
					pos += Vector2(0.51, 0.23)
					width = 0.58
				else:
					pos.y += 0.18
			elif site in ["desert", "tundra", "swamp"]:
				var salt := hash([h.id, canvas.map_seed])
				mirror = (salt & 1) == 1
				width = 0.58 + (salt % 6) * 0.05
				var spot := Vector2(-0.23 if mirror else 0.23, -0.28 if garrison else 0.09)
				if paths.has(h.id):
					spot = canvas.art.highways.terrain_offsets[h.id]
					width = 0.55
				pos += spot
			elif garrison:
				pos += Vector2(0.0, -0.17) if built else Vector2(0.26, -0.18)
				width = 0.72
			elif h.nodeType in BUILDINGS and h.nodeType != "farmland":
				pos += Vector2(0.23, 0.23)
				width = 0.63
			prospects[h.id] = [pos, SITES[site], visible_now, Vector2.ONE * width, mirror]
		if h.terrain == "ocean":
			continue
		if h.nodeType in Border.SETTLEMENTS:
			settlements[Vector2i(h.q, h.r)] = true
		if h.nodeType in BUILDINGS or h.terrain == "farmland":
			var variant := hash([canvas.map_seed, Vector2i(h.q, h.r), "miniature"])
			var sprite := -1
			match h.nodeType:
				"manor_seat":
					sprite = 1
				"city":
					sprite = 0 if variant % 2 == 0 else 3
				"fortress":
					sprite = 2
				"village":
					sprite = 4 + variant % 4
				"port":
					sprite = 8 + variant % 2
			var at: Vector2 = canvas.hex_to_world(h.q, h.r) / radius
			if sprite == -1:
				sprite = farm_sprite(Vector2i(h.q, h.r), canvas.map_seed, variant)
				var occupied: bool = visible_now and (
					canvas.legions_by_hex.has(h.id) or canvas.scouts_by_hex.has(h.id)
					or canvas.colony_marks.has(h.id) or str(h.ownerId).begins_with("caravan-")
				)
				cropland[Vector2i(h.q, h.r)] = h.id
				farms[h.id] = {
					"at": at, "layout": sprite, "seen": visible_now, "seed": variant,
					"toward": Vector2.ZERO, "busy": occupied or paths.has(h.id),
				}
				if paths.has(h.id):
					farms[h.id].verge = RoadArt.verge(paths[h.id], Vector2(0.3 if variant % 2 else -0.3, -0.28))
			else:
				# 雾下只保留原有节点插画，不按当前领主刷新未见的聚落。
				var race: String = canvas.faction_by_id.get(h.ownerId, {}).get("race", "") if visible_now else ""
				var region := Border.region(race, h.nodeType)
				if region.has_area():
					border_places[h.id] = [at, sprite, visible_now, garrison, built, region]
				else:
					places[h.id] = [at, sprite, visible_now, garrison, built]
		elif h.terrain in ["mountain", "hills", "forest", "plains", "basin", "swamp"]:
			known[Vector2i(h.q, h.r)] = h
	# 沿村路的两侧摆放菜圃、果树，格心留给军团和官道。
	for qr: Vector2i in cropland:
		var farm: Dictionary = farms[cropland[qr]]
		for i in 6:
			if settlements.has(qr + DIRECTIONS[i]):
				farm.toward = Vector2.from_angle(i * PI / 3.0)
				if farm.layout == 13:
					farm.layout = 12
				break
	var next := {}
	var changed := tiles.size() != known.size()
	_field.seed = int(canvas.map_seed) & 0x7fffffff
	for coord: Vector2i in known:
		var h: Dictionary = known[coord]
		var mask := 0
		var woods := 0
		var outskirts := 0
		# 仅查看已知邻格。补绘树丛和坡脚时只重建邻接关系变化的地块。
		for i in 6:
			var other: Vector2i = coord + DIRECTIONS[i]
			if known.has(other):
				if known[other].terrain in ["mountain", "hills"]:
					mask |= 1 << i
				elif known[other].terrain == "forest":
					woods |= 1 << i
			elif h.terrain == "forest" and settlements.has(other):
				outskirts |= 1 << i
		var seen: bool = canvas.vision_visible.has(h.id)
		var path: Array = paths.get(h.id, [])
		var station: Vector2 = canvas.art.highways.stations.get(h.id, Vector2.ZERO)
		var key := [canvas.map_seed, h.terrain, mask, seen, path, woods, outskirts, station]
		if tiles.has(h.id) and tiles[h.id].key == key:
			next[h.id] = tiles[h.id]
			continue
		var center: Vector2 = canvas.hex_to_world(h.q, h.r) / radius
		_rng.seed = hash([coord, canvas.map_seed])
		var marks: Array[Mark] = []
		if h.terrain in ["mountain", "hills"]:
			_ridge(marks, center, mask, h.terrain == "hills")
		else:
			_forest(marks, center, h.terrain == "forest")
		_fringe(marks, center, h.terrain, mask, woods, outskirts)
		if not path.is_empty():
			_clear_road(marks, path, station)
		next[h.id] = {"center": center, "key": key, "marks": marks, "seen": seen, "station": station}
		changed = true
	tiles = next
	if changed or _places != places or _border_places != border_places or _prospects != prospects or _farms != farms or _season != canvas.current_season:
		_season = canvas.current_season
		_places = places
		_border_places = border_places
		_prospects = prospects
		_farms = farms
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
	# 正向每条共边只铺一次，斜向山脊用稍高的岩脊衔接高差。
	for i in 3:
		if not (mask & (1 << i)):
			continue
		var along := Vector2.from_angle(i * PI / 3.0)
		var joint := along * 0.86 + Vector2(_rng.randf_range(-0.09, 0.09), 0.14)
		var shoulder := _rng.randi_range(12, 23) if hill else _rng.randi_range(6, 11)
		var size := _rng.randf_range(0.54, 0.70) * (1.15 if i > 0 else 1.0)
		marks.append(Mark.new(joint, HEIGHTS, shoulder, size, _rng))
	if mask == 0 and _rng.randf() < 0.52:
		var along := axis * (-1 if axis.dot(anchor) > 0 else 1)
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


func _fringe(marks: Array[Mark], center: Vector2, terrain: String, ridges: int, woods: int, outskirts: int) -> void:
	var meadow := terrain == "plains" or terrain == "basin"
	for i in 6:
		var bit := 1 << i
		var forest_edge := ((woods | outskirts) & bit) != 0
		if not forest_edge and not (meadow and (ridges & bit) != 0):
			continue
		var normal := Vector2.from_angle(i * PI / 3.0)
		var tangent := normal.orthogonal() * (1.0 if i < 3 else -1.0)
		# 共边两侧取同一处噪声，树冠沿林带交错，避免每条边中央都出现一排树。
		var middle := center + normal * (sqrt(3.0) * 0.5)
		var drift := _field.get_noise_2dv(middle * 1.8)
		_rng.seed = hash([_field.seed, center, i])
		var d := normal * 0.74 + tangent * (drift * 0.45)
		if not forest_edge:
			if _rng.randf() < 0.45:
				var spur: int = [16, 18, 22][_rng.randi_range(0, 2)]
				marks.append(Mark.new(d, HEIGHTS, spur, _rng.randf_range(0.33, 0.51), _rng))
			marks.append(Mark.new(d * 0.66, MEADOW, _rng.randi_range(6, 11), 0.23, _rng))
			continue
		var interior := terrain == "forest" and (woods & bit) != 0
		for j: int in (2 if interior or meadow else 1):
			var p := d + tangent * _rng.randf_range(-0.13, 0.13) - normal * j * 0.21
			if p.y > 0.49 and absf(p.x) < 0.35:
				continue
			var k := _rng.randf_range(0.65, 0.87) if interior else _rng.randf_range(0.41, 0.62) - j * 0.13
			var room := true
			for m in marks:
				if m.sheet == WOOD and m.offset.distance_squared_to(p) < pow(0.14 * (m.height + k), 2):
					room = false
					break
			if room:
				var sprite := _rng.randi_range(0, 7) if drift < 0.22 else _rng.randi_range(8, 15)
				marks.append(Mark.new(p, WOOD, sprite, k, _rng))


func _clear_road(marks: Array[Mark], path: Array, station: Vector2) -> void:
	# 先生成完整植被再让路，保留其余树木的落点和朝向。
	for i in range(marks.size() - 1, -1, -1):
		var mark := marks[i]
		if mark.sheet == HEIGHTS and i == 0:
			mark.offset = RoadArt.verge(path, Vector2(mark.offset.x, -0.37))
			var width := RoadArt.clearance(path, mark.offset)
			mark.height = minf(mark.height, clampf(width * 1.46, 0.39, 0.73))
			mark.width *= 0.90
			continue
		var gap := RoadArt.clearance(path, mark.offset)
		if station != Vector2.ZERO and mark.offset.distance_to(station) < 0.28:
			marks.remove_at(i)
		elif gap < 0.12 or (mark.sheet == HEIGHTS and gap < 0.39):
			marks.remove_at(i)
		elif mark.sheet == WOOD:
			mark.height = minf(mark.height, gap * 1.85)


func _forest(marks: Array[Mark], center: Vector2, dense: bool) -> void:
	# 世界空间的连续噪声决定疏密。树冠之间留最小间距，格边保留半个间距。
	var broadleaf := 0.26 + 0.42 * _field.get_noise_2dv(center * 0.53)
	for i in (76 if dense else 13):
		var d := Vector2(_rng.randf_range(-0.80, 0.80), _rng.randf_range(-0.94, 0.94))
		if absf(d.y) + absf(d.x) / sqrt(3.0) > 0.92:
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
	for i in _rng.randi_range(2, 4):
		var d := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.31, 0.74)
		marks.append(Mark.new(d, MEADOW, _rng.randi_range(0, 17), _rng.randf_range(0.15, 0.25), _rng))


func beside_village(id: String) -> bool:
	return _farms.has(id) and _farms[id].toward != Vector2.ZERO


# 主景表依次为画幅、图集和格号。只替换当季有变化的图，保留每格的落点。
const FIELD_ART := [
	[Vector2(0.56, 0.43), MANOR, 5],   # 篱门
	[Vector2(0.71, 0.58), MANOR, 7],   # 葡萄架
	[Vector2(1.15, 0.79), MANOR, 0],   # 羊栏
	[Vector2(0.65, 0.56), SEASONS, 12], # 两棵果树
	[Vector2(0.66, 0.56), MANOR, 4],   # 木栏
	[Vector2(0.56, 0.46), MANOR, 6],   # 树篱
	[Vector2(0.57, 0.50), MANOR, 10],  # 放牧
	[Vector2(0.78, 0.57), MANOR, 1],   # 菜圃
	[Vector2(0.93, 0.80), MANOR, 2],   # 果园
	[Vector2(0.58, 0.58), FARM, 9],    # 牛车
	[Vector2(0.58, 0.53), MANOR, 9],   # 野花
	[Vector2(0.55, 0.51), SEASONS, 14], # 蜂箱
	[Vector2(0.87, 0.82), MANOR, 3],   # 风车
	[Vector2(0.78, 0.76), FARM, 15],   # 谷仓
]
const SPRING_ART := {1: 10, 7: 9, 8: 8, 10: 11}
const WINTER_ART := {0: 7, 1: 2, 3: 3, 5: 4, 7: 1, 8: 0, 10: 5, 11: 6}
# 秋收人物同样遵循三步间隔，每种动作只给一种田景。
const HARVEST := {0: 14, 4: 13, 8: 12, 3: 15, 7: 15, 10: 15}


func farm_at(id: String) -> Dictionary:
	return _farms.get(id, {})


static func farm_pose(farm: Dictionary) -> Dictionary:
	var kind: int = farm.layout
	var salt: int = farm.seed
	var toward: Vector2 = farm.toward
	var yard := toward != Vector2.ZERO
	var side := -1.0 if salt & 4 else 1.0
	var offset := Vector2(((salt >> 5) % 13 - 6) * 0.043, ((salt >> 10) % 9 - 4) * 0.045)
	if yard:
		offset = toward * 0.22 + toward.orthogonal() * side * 0.29
	if farm.busy:
		offset = Vector2(side * 0.55, -0.24)
	offset.y = minf(offset.y, -0.08 if kind >= 12 else 0.13)
	var size := 0.53 if farm.busy else (1.0 if yard else 0.78)
	if farm.has("verge"):
		offset = farm.verge
		size = 0.48
	return {"offset": offset, "scale": size, "side": side}


func _farm_marks(groups: Array, farm: Dictionary) -> void:
	var kind: int = farm.layout
	var toward: Vector2 = farm.toward
	var yard := toward != Vector2.ZERO
	var pose := farm_pose(farm)
	var side: float = pose.side
	var offset: Vector2 = pose.offset
	var size: float = pose.scale
	var flip := side < 0
	var art: Array = FIELD_ART[kind]
	var page: int = art[1]
	var sprite: int = art[2]
	if _season == "winter" and WINTER_ART.has(kind):
		page = SEASONS
		sprite = WINTER_ART[kind]
	elif _season == "spring" and SPRING_ART.has(kind):
		page = SEASONS
		sprite = SPRING_ART[kind]
	elif _season == "spring" and kind == 3:
		page = MANOR
		sprite = 11
	elif _season == "autumn" and kind == 3:
		page = FARM
		sprite = 5
	groups[page].append([farm.at + offset, sprite, farm.seen, art[0] * size, flip])
	if farm.busy or _season == "winter":
		return
	# 村口沿田界补一处矮树或篱笆，两边都给地名留出净空。
	if yard:
		var approach := toward * 0.80 - toward.orthogonal() * side * 0.28
		if absf(approach.y) < 0.40 or absf(approach.x) > 0.57:
			var plant := 12 if kind % 2 == 0 else 11
			groups[SEASONS].append([farm.at + approach, plant, farm.seen, Vector2(0.42, 0.40), flip])
	var across: Vector2 = farm.at + Vector2(-0.43 if offset.x > 0.0 else 0.43, -0.32 if offset.y >= -0.10 else 0.15)
	if _season == "autumn" and HARVEST.has(kind):
		var reaper: int = HARVEST[kind]
		var extent: Vector2 = Vector2.ONE * [0.51, 0.48, 0.67, 0.40][reaper - 12]
		groups[MANOR].append([across, reaper, farm.seen, extent, not flip])
	elif yard or kind in [4, 5, 10]:
		var accent := 8 if kind % 2 == 0 else 6
		var sheet := MANOR
		if kind in [0, 4, 5, 10]:
			sheet = SEASONS
			accent = 12 if yard else 13
		elif kind == 2:
			sheet = SEASONS
			accent = 15
		groups[sheet].append([across, accent, farm.seen, Vector2(0.49, 0.42), not flip])


# 只在地貌或视野变化时提交图集。平移、缩放与揭幕只更新变换和着色器。
func _draw() -> void:
	var groups := [[], [], [], _places.values(), [], [], [], _prospects.values(), _border_places.values()]
	for id: String in _farms:
		# 产马地保留条田底色，中心的场景留给马群。
		if not _prospects.has(id):
			_farm_marks(groups, _farms[id])
	for tile: Dictionary in tiles.values():
		if tile.station != Vector2.ZERO:
			groups[FARM].append([tile.center + tile.station, 13, tile.seen, Vector2.ONE * 0.46, false])
		for mark: Mark in tile.marks:
			groups[mark.sheet].append([tile.center + mark.offset, mark, tile.seen])
	for page in [MEADOW, HEIGHTS, WOOD, FARM, MANOR, SEASONS, PLACE, BORDER, PROSPECTS]:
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
			var cols := 6 if page == MEADOW else 4
			var sprite: int
			var extent: Vector2
			var base := 0.85
			var mirror := false
			var at: Vector2 = entry[0]
			if page == PLACE or page == BORDER:
				sprite = entry[1]
				extent = Vector2.ONE * (1.35 if sprite < 4 else 1.14)
				base = 0.59
				if entry[4]:
					extent = Vector2.ONE * 0.88
				if entry[3]:
					at += Vector2(0.0, -0.17) if entry[4] else Vector2(0.31, 0.0)
					extent *= 0.81
			elif page in [FARM, MANOR, SEASONS, PROSPECTS]:
				sprite = entry[1]
				extent = entry[3]
				mirror = entry[4]
				base = 0.58
			else:
				var m: Mark = entry[1]
				sprite = m.sprite
				extent = Vector2.ONE * m.height
				match page:
					HEIGHTS:
						if m.sprite < 12:
							sprite = (0 if m.sprite < 6 else 4) + m.sprite % 4
						else:
							sprite = 8 + m.sprite % 8
						extent *= Vector2(1.49, 1.42) if sprite < 8 else Vector2(1.37, 1.20)
						base = [0.86, 0.79, 0.75, 0.70][floori(sprite / 4.0)]
					WOOD:
						sprite = floori(m.sprite / 8.0) * 4 + m.sprite % 4
						extent *= 0.62 if sprite < 4 else (0.52 if sprite < 8 else 0.37)
						base = 0.91 if sprite < 8 else 0.81
					MEADOW:
						base = [0.91, 0.78, 0.76, 0.64][floori(m.sprite / 6.0)]
				extent.x *= m.width
			var cell := Vector2(sprite % cols, floori(float(sprite) / cols))
			# 蓝通道区分山脚（半高）与树根（全高），其余图案不加晕染。
			var foot := base if page == WOOD else (base * 0.5 if page == HEIGHTS else 0.0)
			var start := pts.size()
			for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
				pts.append(at + (corner - Vector2(0.5, base)) * extent)
				var sample_at := Vector2(1.0 - corner.x, corner.y) if mirror else corner
				if page == MANOR or page == SEASONS:
					# 风车和耕牛贴近图集边缘，按行收进采样范围，避免相邻图案渗色。
					var inset := Vector2(0.034, 0.055 if sprite >= 4 else 0.012)
					sample_at = inset + sample_at * (Vector2.ONE - 2.0 * inset)
					if page == MANOR and sprite == 14:
						# 犁田人衣摆越过本格左线，借用相邻格的透明边距。
						sample_at.x = lerpf(-0.038, 0.994, 1.0 - corner.x if mirror else corner.x)
				elif page != BORDER:
					sample_at = sample_at * 0.984 + Vector2.ONE * 0.008
				if page == BORDER:
					var region: Rect2 = entry[5]
					uv.append((region.position + sample_at * region.size) / Border.SHEET.get_size())
				else:
					uv.append((cell + sample_at) / Vector2(cols, 4))
				colors.append(Color(corner.x, corner.y, foot, 1 if entry[2] else 0))
			for index in [0, 1, 2, 0, 2, 3]:
				indices.append(start + index)
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, pts, colors, uv,
			PackedInt32Array(), PackedFloat32Array(), SHEETS[page].get_rid())
