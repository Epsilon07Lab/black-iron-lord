class_name RoadNetwork
extends RefCounted

# 官道路网：选出保留的连线，并生成格内平滑折线。
# 只读地图数据；结果只取决于格子本身，与数组顺序、镜头和时间无关。

const HUB_NODES := ["city", "port", "fortress", "manor_seat"]
const TERRAIN_COST := {
	"urban": 0.0, "plains": 0.0, "farmland": 0.0, "desert": 0.35, "tundra": 0.35, "basin": 0.35,
	"forest": 0.5, "hills": 0.7, "swamp": 1.2, "mountain": 1.4,
}
const JUNCTION_REACH := 3.0
const ARM_STEPS := 8
const CLIMB_STEPS := 12
const APOTHEM := HexMapView.HEX_SIZE * HexMapView.SQRT3 * 0.5
const HALF_SQRT3 := HexMapView.SQRT3 * 0.5
# 与 HexMapEngine.OFFSETS 同序的单位方向。
const OUTWARD: Array[Vector2] = [
	Vector2(-0.5, -HALF_SQRT3), Vector2(0.5, -HALF_SQRT3), Vector2(-1.0, 0.0),
	Vector2(1.0, 0.0), Vector2(-0.5, HALF_SQRT3), Vector2(0.5, HALF_SQRT3),
]
# 方向 3、4、5 两侧的公共邻格：[先走的方向, 再走的方向]。
const TRIANGLES := {3: [[1, 5], [5, 1]], 4: [[2, 5], [5, 2]], 5: [[3, 4], [4, 3]]}
const NO_LINK := -1
const KEY_BASE := 1 << 20


static func build(hexes: Array, _hex_by_id: Dictionary) -> Dictionary:
	var hex_by_key := {}
	var keys := PackedInt64Array()
	for hex: Dictionary in hexes:
		if _is_vertex(hex):
			var key := _key(int(hex.q), int(hex.r))
			hex_by_key[key] = hex
			keys.append(key)
	# 排序后编号，输出便与传入顺序无关。
	keys.sort()
	var index_of := {}
	var vertices: Array[Dictionary] = []
	for key in keys:
		index_of[key] = vertices.size()
		vertices.append(hex_by_key[key])
	var kept := _select_links(vertices, index_of)
	return _assemble(vertices, kept)


static func _is_vertex(hex: Dictionary) -> bool:
	if not hex.get("explored", false) or hex.get("terrain") == "ocean":
		return false
	return hex.get("hasRoad", false) or (hex.get("ownerId") == "player" and _has_district(hex))


static func _has_district(hex: Dictionary) -> bool:
	var district: Variant = hex.get("districtId")
	return district != null and str(district) != ""


static func _is_hub(hex: Dictionary) -> bool:
	return _has_district(hex) or HUB_NODES.has(hex.get("nodeType", "none"))


static func _key(q: int, r: int) -> int:
	return (r + KEY_BASE / 2) * KEY_BASE + q + KEY_BASE / 2


# 固定散列，返回 [0, 1)。
static func _rand(q: int, r: int, salt: int) -> float:
	var h := (q * 374761393 + r * 668265263 + salt * 1274126177) & 0xffffffff
	h = ((h ^ (h >> 15)) * 2246822519) & 0xffffffff
	h = ((h ^ (h >> 13)) * 3266489917) & 0xffffffff
	return float(h ^ (h >> 16)) / 4294967296.0


# 每格一个固定“地势”，越低越吸引道路。连线权重取两端之和，
# 保留的路便像水系一样汇成干线，而不是随机碎枝。
static func _pull(hex: Dictionary, q: int, r: int) -> float:
	var hub := 0.6 if _is_hub(hex) else 0.0
	return float(TERRAIN_COST.get(hex.get("terrain"), 0.5)) + _rand(q, r, 1) * 0.8 - hub


# 返回 顶点编号*6+方向 -> 权重；未保留的为 INF。
static func _select_links(vertices: Array[Dictionary], index_of: Dictionary) -> PackedFloat64Array:
	var count := vertices.size()
	var neighbor := PackedInt32Array()
	neighbor.resize(count * 6)
	neighbor.fill(NO_LINK)
	var weight := PackedFloat64Array()
	weight.resize(count * 6)
	weight.fill(INF)
	var pull := PackedFloat64Array()
	for hex in vertices:
		pull.append(_pull(hex, int(hex.q), int(hex.r)))
	for v in count:
		var q := int(vertices[v].q)
		var r := int(vertices[v].r)
		var road: bool = vertices[v].get("hasRoad", false)
		# 只看后三个方向，另一半由对称写入。
		for dir in range(3, 6):
			var off: Array = HexMapEngine.OFFSETS[dir]
			var other: int = index_of.get(_key(q + off[0], r + off[1]), NO_LINK)
			if other == NO_LINK or not (road or vertices[other].get("hasRoad", false)):
				continue
			var w := pull[v] + pull[other] + _rand(q, r, 10 + dir) * 0.05
			neighbor[v * 6 + dir] = other
			neighbor[other * 6 + 5 - dir] = v
			weight[v * 6 + dir] = w
			weight[other * 6 + 5 - dir] = w
	# 全部对照原始连线判断：短环上最重的一条去掉，连通性不变，且只受附近格影响。
	var kept := weight.duplicate()
	for v in count:
		for dir in range(3, 6):
			var slot := v * 6 + dir
			if neighbor[slot] == NO_LINK:
				continue
			# 三角形最常见，先查这两条捷径。
			var redundant := false
			for path: Array in TRIANGLES[dir]:
				var first: int = v * 6 + path[0]
				redundant = redundant or (weight[first] < weight[slot] and weight[neighbor[first] * 6 + path[1]] < weight[slot])
			if redundant or _has_lighter_detour(v, neighbor[slot], weight[slot], neighbor, weight):
				kept[slot] = INF
				kept[neighbor[slot] * 6 + 5 - dir] = INF
	return kept


# 两端各走至多两步，只用更轻的连线；能碰头即存在四步以内的绕行路。
static func _has_lighter_detour(a: int, b: int, limit: float, neighbor: PackedInt32Array, weight: PackedFloat64Array) -> bool:
	var near_a := {a: true}
	for i in range(a * 6, a * 6 + 6):
		if weight[i] < limit:
			var step := neighbor[i]
			near_a[step] = true
			for j in range(step * 6, step * 6 + 6):
				if weight[j] < limit:
					near_a[neighbor[j]] = true
	if near_a.has(b):
		return true
	for i in range(b * 6, b * 6 + 6):
		if weight[i] < limit:
			var step := neighbor[i]
			if near_a.has(step):
				return true
			for j in range(step * 6, step * 6 + 6):
				if weight[j] < limit and near_a.has(neighbor[j]):
					return true
	return false


static func _assemble(vertices: Array[Dictionary], kept: PackedFloat64Array) -> Dictionary:
	var links := {}
	var segments: Array[Dictionary] = []
	var nodes: Array[Dictionary] = []
	var dirs_of: Array[PackedInt32Array] = []
	var through_of: Array[PackedInt32Array] = []
	var id_of := {}
	for v in vertices.size():
		var dirs := PackedInt32Array()
		for dir in 6:
			if kept[v * 6 + dir] != INF:
				dirs.append(dir)
		dirs_of.append(dirs)
		through_of.append(_through_pair(v, dirs, kept))
		id_of[_key(int(vertices[v].q), int(vertices[v].r))] = v
	var plain_basis := _arm_basis(ARM_STEPS)
	var climb_basis := _arm_basis(CLIMB_STEPS)
	for v in vertices.size():
		var hex := vertices[v]
		var dirs := dirs_of[v]
		# 没有路相接的无路领地不属于路网。
		if dirs.is_empty() and not hex.get("hasRoad", false):
			continue
		var q := int(hex.q)
		var r := int(hex.r)
		var id := str(hex.id)
		var center := HexMapView.HexCanvas.hex_to_world(q, r)
		var terrain := str(hex.terrain)
		var hub := _is_hub(hex)
		var through := through_of[v]
		var joint := _junction(q, r, through)
		var near: Array[String] = []
		var branches: Array[Dictionary] = []
		for dir in dirs:
			var off: Array = HexMapEngine.OFFSETS[dir]
			var other: int = id_of[_key(q + off[0], r + off[1])]
			near.append(str(vertices[other].id))
			if not through.has(dir):
				# 邻格把这条路当干线时，本格也按干线算，免得在格边突然变宽。
				branches.append({"dir": dir, "main": hub or _is_hub(vertices[other]) or through_of[other].has(5 - dir)})
		near.sort()
		links[id] = near
		nodes.append({
			"hex": id, "center": center, "terrain": terrain, "degree": dirs.size(), "hub": hub,
			"point": center + joint, "node_type": str(hex.get("nodeType", "none")),
		})
		var bend := _bend(q, r, terrain, dirs.size())
		var basis := climb_basis if terrain == "mountain" else plain_basis
		var flow := Vector2.ZERO
		if not through.is_empty():
			flow = (OUTWARD[through[1]] - OUTWARD[through[0]]).normalized()
			if terrain == "mountain" and dirs.size() == 2:
				# 斜穿格心，两个弯连成一个盘山的 S。
				flow = flow.rotated(-0.7)
			var points := _arm(center, OUTWARD[through[0]], joint, flow, bend.x, basis)
			var back := _arm(center, OUTWARD[through[1]], joint, -flow, bend.y, basis)
			back.reverse()
			points.append_array(back.slice(1))
			segments.append({"hex": id, "center": center, "terrain": terrain, "main": true, "points": points})
		for branch in branches:
			var inward := -OUTWARD[branch.dir]
			# 支路顺着干线方向并入，接成自然的岔口。
			var merge := (inward + flow * 0.6 * signf(inward.dot(flow))).normalized()
			segments.append({"hex": id, "center": center, "terrain": terrain, "main": branch.main,
				"points": _arm(center, -inward, joint, merge, bend.x, basis)})
	return {"links": links, "segments": segments, "nodes": nodes}


# 夹角最接近直线的一对作贯通干线；同样直时取更受青睐的连线。
static func _through_pair(v: int, dirs: PackedInt32Array, kept: PackedFloat64Array) -> PackedInt32Array:
	var best := PackedInt32Array()
	var best_score := INF
	for i in dirs.size():
		for j in range(i + 1, dirs.size()):
			var turn := roundf(OUTWARD[dirs[i]].dot(OUTWARD[dirs[j]]) * 2.0)
			var score := turn * 100.0 + kept[v * 6 + dirs[i]] + kept[v * 6 + dirs[j]]
			if score < best_score:
				best_score = score
				best = PackedInt32Array([dirs[i], dirs[j]])
	return best


# 汇合点略偏向弯道内侧，再加一点固定偏移，直路也不会像尺子画的。
static func _junction(q: int, r: int, through: PackedInt32Array) -> Vector2:
	var inner := Vector2.ZERO
	if not through.is_empty():
		inner = (OUTWARD[through[0]] + OUTWARD[through[1]]) * 1.7
	var drift := Vector2.from_angle(_rand(q, r, 2) * TAU) * (0.8 + _rand(q, r, 3) * 1.4)
	return (inner + drift).limit_length(JUNCTION_REACH)


# 两段路臂的横向摆幅。绕格心同向摆动，路臂之间不会相交。
static func _bend(q: int, r: int, terrain: String, degree: int) -> Vector2:
	if terrain == "mountain":
		# 山路不随机换向，连片山地才会左右交替地盘升。
		var swing := 8.0 if degree <= 2 else 5.0
		return Vector2(swing, swing)
	var side := 1.0 if _rand(q, r, 4) < 0.5 else -1.0
	var sway := Vector2(0.8 + _rand(q, r, 5) * 1.4, 0.8 + _rand(q, r, 6) * 1.4) * side
	return sway if degree > 2 or _rand(q, r, 7) < 0.6 else Vector2(sway.x, -sway.y)


# 三次埃尔米特系数，外加两端位置与斜率皆为零的摆动量：x 起点切线，y 终点，z 终点切线，w 摆动。
static func _arm_basis(steps: int) -> Array[Vector4]:
	var basis: Array[Vector4] = []
	for i in steps + 1:
		var t := float(i) / steps
		basis.append(Vector4(t * (1.0 - t) * (1.0 - t), t * t * (3.0 - 2.0 * t), t * t * (t - 1.0), sin(PI * t) ** 2))
	return basis


# 从格边中点垂直进入，在汇合点沿 heading 方向到达。
static func _arm(center: Vector2, outward: Vector2, joint: Vector2, heading: Vector2, bend: float, basis: Array[Vector4]) -> PackedVector2Array:
	var edge := outward * APOTHEM
	var chord := joint - edge
	var speed := chord.length()
	var enter := -outward * speed
	var leave := heading * speed
	var across := outward.orthogonal() * bend
	var points := PackedVector2Array()
	points.resize(basis.size())
	for i in basis.size():
		var k := basis[i]
		points[i] = center + edge + enter * k.x + chord * k.y + leave * k.z + across * k.w
	return points
