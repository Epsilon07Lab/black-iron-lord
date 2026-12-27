class_name RoadArt
extends RefCounted

# 官道绘制：把 RoadNetwork 的路段铺成有宽度、有材质的石路，并按地形补少量路旁细节。
# 三角形按追加顺序叠放：先全部坡影与路基，再全部路面，最后路旁细节，路口因此不会露出路基线。

const MAIN_HALF := 2.7
const BRANCH_HALF := 2.05
const SHOULDER := 0.6
const FEATHER := 0.5
# 路基向外化开得更宽，像压实的土肩而不是描边
const SHOULDER_FEATHER := 1.5
const SHOULDER_ALPHA := 0.78
const PLAZA_RADIUS := 7.4
# 相邻地块石色在共享边两侧各过渡这么长，避免换地形时路面突然变色
const BLEND := 9.0
# 路口附近雪、沙、车辙逐渐隐去，免得一条支路的路缘横穿另一条
const NODE_FADE := 8.0
# 断头路在格心前这么长一段逐渐没入地面，也给格心的地名让出位置
const END_FADE := 13.0
# 端点离地块中心超过此值就是共享边中点（中点距中心 27.7）
const EDGE_DISTANCE := 24.0

# 地形：[石色, 路基色]，都压向各自地表的色调
const STONE := {
	"plains": [Color("#847f6b"), Color("#2d3a2e")],
	"farmland": [Color("#897e5e"), Color("#3d3a22")],
	"forest": [Color("#70755f"), Color("#1b3228")],
	"hills": [Color("#8b7b66"), Color("#3f3429")],
	"basin": [Color("#768170"), Color("#263d35")],
	"mountain": [Color("#7e828e"), Color("#2c313d")],
	"tundra": [Color("#9daab0"), Color("#43535c")],
	"swamp": [Color("#75624a"), Color("#15241f")],
	"desert": [Color("#9b815d"), Color("#5a4228")],
	"urban": [Color("#8b7f73"), Color("#3d3030")],
}
const SNOW := Color("#c9d5de")
const SNOW_AMOUNT := {"tundra": 1.0, "mountain": 1.0, "urban": 0.45, "desert": 0.0}
const SEASON_TONE := {"spring": Color(0.42, 0.50, 0.40, 0.08), "summer": Color(0.62, 0.56, 0.42, 0.05), "autumn": Color(0.52, 0.38, 0.24, 0.13)}


# 一种地形在当季的四种颜色
class Tone:
	var crown: Color
	var rut: Color
	var edge: Color
	var casing: Color


class Ribbon:
	var hex := ""
	var key := 0
	var center: Vector2
	var terrain := ""
	var main := false
	var tone: Tone
	var pts: PackedVector2Array
	var normals: PackedVector2Array
	var along: PackedFloat32Array
	var half: PackedFloat32Array
	var fade: PackedFloat32Array
	# 路面不透明度，只在断头处降到 0
	var solid: PackedFloat32Array
	# 与邻格混色的比例，及两端邻格的色调（同地形时为空）
	var mix: PackedFloat32Array
	var tone_a: Tone
	var tone_b: Tone
	# 沙、坡影等只属于本地形的带子，遇到换地形的边要收住
	var own: PackedFloat32Array


static func paint(net: Dictionary, season: String, detailed: bool, tri: HexMapView.TriBatch2D, strokes: HexMapView.StrokeBatch2D, illuminated := false) -> void:
	if not detailed:
		_paint_atlas(net, strokes)
		return
	var tones := _season_tones(season, illuminated)
	var winter := season == "winter"
	# 支路在下、汇入路口的主路居中、贯通主路在上；只有后者两端都落在格边
	var branches: Array[Ribbon] = []
	var arms: Array[Ribbon] = []
	var throughs: Array[Ribbon] = []
	for rb: Ribbon in _make_ribbons(net, tones):
		if rb.fade[0] == 1.0 and rb.fade[-1] == 1.0:
			throughs.append(rb)
		elif rb.main:
			arms.append(rb)
		else:
			branches.append(rb)
	branches.append_array(arms)
	var ribbons := branches + throughs
	var by_hex := {}
	for rb: Ribbon in ribbons:
		if by_hex.has(rb.hex):
			by_hex[rb.hex].append(rb)
		else:
			by_hex[rb.hex] = [rb]
		if rb.terrain == "mountain":
			_mountain_slope(tri, rb)
	for rb: Ribbon in ribbons:
		_casing(tri, rb)
	# 两条路臂的普通地块由贯通路段直接铺过，不需要端帽
	for node: Dictionary in net.nodes:
		if _has_cap(node) or _is_plaza(node):
			var casing := Color(tones[node.terrain].casing, SHOULDER_ALPHA)
			_disc(tri, node.point, _node_radius(node) + SHOULDER, casing, casing)
	for rb: Ribbon in branches:
		_pave(tri, strokes, rb)
	for node: Dictionary in net.nodes:
		if _has_cap(node) and not _is_plaza(node):
			_disc(tri, node.point, _node_radius(node), tones[node.terrain].crown, tones[node.terrain].crown)
	for rb: Ribbon in throughs:
		_pave(tri, strokes, rb)
	for node: Dictionary in net.nodes:
		if _is_plaza(node):
			_disc(tri, node.point, PLAZA_RADIUS, tones[node.terrain].rut, tones[node.terrain].edge)
	for rb: Ribbon in ribbons:
		var snow: float = SNOW_AMOUNT.get(rb.terrain, 0.8) if winter else 0.0
		if rb.terrain == "desert":
			_drift(tri, rb, Color("#8b6b46"), 1.0, 40)
		elif snow > 0.0:
			_drift(tri, rb, SNOW, 0.8 * snow, 50)
		elif rb.terrain == "tundra":
			_drift(tri, rb, SNOW, 0.5, 60)
		if rb.terrain != "swamp":
			_joints(strokes, rb, Color(STONE[rb.terrain][1], 0.26))
	var stations := _station_spots(net, by_hex)
	for node: Dictionary in net.nodes:
		strokes.begin_chunk(HexMapView.HexCanvas._stroke_chunk(node.center))
		if _is_plaza(node):
			_plaza_lines(strokes, node)
		if stations.has(node.hex):
			_waystation(tri, strokes, stations[node.hex], winter)
		if node.terrain == "forest":
			_trees(tri, strokes, node, by_hex.get(node.hex, []), season, stations.get(node.hex, Vector2.INF))


# 远景只画一条旧地图式路线：深色衬底加浅色细线，支路略淡；孤立的一格路点一小点
static func _paint_atlas(net: Dictionary, strokes: HexMapView.StrokeBatch2D) -> void:
	for seg: Dictionary in net.segments:
		strokes.begin_chunk(HexMapView.HexCanvas._stroke_chunk(seg.center))
		var pts: PackedVector2Array = seg.points
		var last := pts.size() - 1
		var prev := pts[0]
		for i in range(2, last + 2, 2):
			var cur := pts[mini(i, last)]
			strokes.add("clamp:5.2:2.4:3.2:1.0:0.0", prev, cur, Color(0.09, 0.08, 0.06, 0.62))
			strokes.add("clamp:2.2:1.0:1.4:1.0:0.0", prev, cur, Color(0.80, 0.71, 0.52, 0.92 if seg.main else 0.62))
			prev = cur
	for node: Dictionary in net.nodes:
		if node.degree == 0:
			strokes.begin_chunk(HexMapView.HexCanvas._stroke_chunk(node.center))
			strokes.add("clamp:5.2:2.4:3.2:1.0:0.0", node.point - Vector2(2.6, 0), node.point + Vector2(2.6, 0), Color(0.09, 0.08, 0.06, 0.62))
			strokes.add("clamp:2.2:1.0:1.4:1.0:0.0", node.point - Vector2(2.2, 0), node.point + Vector2(2.2, 0), Color(0.80, 0.71, 0.52, 0.92))


# 只由地块坐标决定的 0 到 1 变化量；铺路循环里调用频繁，故比画布的散列更短
static func _noise(key: int, salt: int) -> float:
	var h := (key + salt * 83492791) & 0x7fffffff
	h = (h ^ (h >> 13)) * 1274126177 & 0x7fffffff
	return float((h ^ (h >> 16)) & 0xffff) / 65535.0


static func _season_tones(season: String, illuminated: bool) -> Dictionary:
	var out := {}
	var wash: Color = SEASON_TONE.get(season, Color(0, 0, 0, 0))
	for terrain: String in STONE:
		var stone: Color = STONE[terrain][0]
		if illuminated:
			stone = stone.lerp(Color("efc57d"), 0.84)
		stone = stone.lerp(Color(wash, 1.0), wash.a)
		var tone := Tone.new()
		tone.crown = stone.lightened(0.02)
		tone.rut = stone.darkened(0.09)
		tone.edge = stone.lightened(0.05)
		tone.casing = Color("80512d") if illuminated else STONE[terrain][1]
		if season == "winter":
			var snow: float = SNOW_AMOUNT.get(terrain, 0.8)
			# 冬天反过来：路肩积雪发白，车辙压出石色
			tone.crown = tone.crown.lerp(SNOW, 0.34 * snow)
			tone.rut = tone.rut.darkened(0.10 * snow)
			tone.edge = tone.edge.lerp(SNOW, 0.55 * snow)
			tone.casing = tone.casing.lerp(SNOW, 0.24 * snow)
		out[terrain] = tone
	return out


static func _make_ribbons(net: Dictionary, tones: Dictionary) -> Array[Ribbon]:
	# 共享边中点 -> 两侧路段的 [地形, 半宽]，用来让宽度与石色在边上对齐
	var joins := {}
	for seg: Dictionary in net.segments:
		var pts: PackedVector2Array = seg.points
		var entry := [seg.terrain, MAIN_HALF if seg.main else BRANCH_HALF, seg.hex]
		for p: Vector2 in [pts[0], pts[-1]]:
			if p.distance_squared_to(seg.center) > EDGE_DISTANCE * EDGE_DISTANCE:
				var key := Vector2i((p * 2.0).round())
				if joins.has(key):
					joins[key].append(entry)
				else:
					joins[key] = [entry]
	var dead_ends := {}
	for node: Dictionary in net.nodes:
		if node.degree < 2 and not _has_cap(node) and not _is_plaza(node):
			dead_ends[node.hex] = true
	var out: Array[Ribbon] = []
	# 四周无路的一格画一小段两端淡出的路，玩家才看得出已经修好
	for node: Dictionary in net.nodes:
		if node.degree == 0 and dead_ends.has(node.hex):
			var lone := {"hex": node.hex, "center": node.center, "terrain": node.terrain, "main": true, "points": PackedVector2Array()}
			for i in range(-6, 7):
				lone.points.append(node.center + Vector2(i * 3.4, -5.0 * sin(i * PI / 6.0)))
			out.append(_make_ribbon(lone, joins, tones, true))
	for seg: Dictionary in net.segments:
		out.append(_make_ribbon(seg, joins, tones, dead_ends.has(seg.hex)))
	return out


static func _make_ribbon(seg: Dictionary, joins: Dictionary, tones: Dictionary, dead_end: bool) -> Ribbon:
	var rb := Ribbon.new()
	rb.hex = seg.hex
	rb.key = rb.hex.hash()
	rb.center = seg.center
	rb.terrain = seg.terrain
	rb.main = seg.main
	rb.tone = tones[seg.terrain]
	rb.pts = _thin(seg.points)
	var pts := rb.pts
	var n := pts.size()
	var own_half := MAIN_HALF if seg.main else BRANCH_HALF
	var along := PackedFloat32Array()
	var normals := PackedVector2Array()
	along.resize(n)
	normals.resize(n)
	var total := 0.0
	var dir := (pts[1] - pts[0]).normalized()
	normals[0] = dir.orthogonal()
	for i in range(1, n):
		total += pts[i - 1].distance_to(pts[i])
		along[i] = total
		var next := (pts[i + 1] - pts[i]).normalized() if i < n - 1 else dir
		var bisector := (dir + next).normalized()
		# 斜接长度设上限，急弯内侧才不会甩出尖角
		normals[i] = bisector.orthogonal() / maxf(0.75, bisector.dot(dir))
		dir = next
	var half_a := own_half
	var half_b := own_half
	var at_edge_a := pts[0].distance_squared_to(rb.center) > EDGE_DISTANCE * EDGE_DISTANCE
	var at_edge_b := pts[-1].distance_squared_to(rb.center) > EDGE_DISTANCE * EDGE_DISTANCE
	var foreign_a := false
	var foreign_b := false
	if at_edge_a:
		# 端面沿共享边方向切齐，两侧路段无论角度如何都严丝合缝
		normals[0] = (rb.center - pts[0]).normalized().orthogonal()
		for other: Array in joins[Vector2i((pts[0] * 2.0).round())]:
			if other[2] != seg.hex:
				half_a = (own_half + other[1]) * 0.5
				foreign_a = other[0] != seg.terrain
				if foreign_a and other[0] != "swamp":
					rb.tone_a = tones[other[0]]
	if at_edge_b:
		normals[n - 1] = (pts[-1] - rb.center).normalized().orthogonal()
		for other: Array in joins[Vector2i((pts[-1] * 2.0).round())]:
			if other[2] != seg.hex:
				half_b = (own_half + other[1]) * 0.5
				foreign_b = other[0] != seg.terrain
				if foreign_b and other[0] != "swamp":
					rb.tone_b = tones[other[0]]
	var half := PackedFloat32Array()
	var fade := PackedFloat32Array()
	var solid := PackedFloat32Array()
	var mix := PackedFloat32Array()
	var own := PackedFloat32Array()
	half.resize(n)
	fade.resize(n)
	solid.resize(n)
	mix.resize(n)
	own.resize(n)
	for i in range(n):
		var from_a := along[i]
		var from_b := total - from_a
		var wa := maxf(0.0, 1.0 - from_a / BLEND)
		var wb := maxf(0.0, 1.0 - from_b / BLEND)
		half[i] = own_half + (half_a - own_half) * wa + (half_b - own_half) * wb
		var f := 1.0
		if not at_edge_a:
			f = minf(f, from_a / NODE_FADE)
		if not at_edge_b:
			f = minf(f, from_b / NODE_FADE)
		fade[i] = f
		solid[i] = clampf(minf(INF if at_edge_a else from_a, INF if at_edge_b else from_b) / END_FADE, 0.0, 1.0) if dead_end else 1.0
		own[i] = f * (1.0 - wa if foreign_a else 1.0) * (1.0 - wb if foreign_b else 1.0)
		# 正值偏向起点邻格，负值偏向终点邻格
		if wa > 0.0 and rb.tone_a != null:
			mix[i] = wa * 0.5
		elif wb > 0.0 and rb.tone_b != null:
			mix[i] = -wb * 0.5
	rb.along = along
	rb.normals = normals
	rb.half = half
	rb.fade = fade
	rb.solid = solid
	rb.mix = mix
	rb.own = own
	return rb


# 只有真正的城镇要塞与市区岔口铺广场；普通领地连片时若格格有圆环会显得堆砌
static func _is_plaza(node: Dictionary) -> bool:
	return RoadNetwork.HUB_NODES.has(node.node_type) or node.terrain == "urban" and node.degree > 2


# 贯通路段自己铺过格心；普通断头路淡出，不收圆头
static func _has_cap(node: Dictionary) -> bool:
	return node.degree > 2 or node.degree == 1 and node.hub


# 直段的点隔远些、弯处照留：近景看不出差别，顶点少四成
static func _thin(src: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array([src[0]])
	var last := src.size() - 1
	var kept := 0
	var dir := src[1] - src[0]
	for i in range(1, last):
		var next := src[i + 1] - src[i]
		if absf(dir.angle_to(next)) > 0.09 or i - kept >= 3:
			out.append(src[i])
			kept = i
			dir = next
	out.append(src[last])
	return out


static func _node_radius(node: Dictionary) -> float:
	if _is_plaza(node):
		return PLAZA_RADIUS
	return MAIN_HALF if node.degree > 1 else MAIN_HALF * 1.1


static func _pave(tri: HexMapView.TriBatch2D, strokes: HexMapView.StrokeBatch2D, rb: Ribbon) -> void:
	if rb.terrain == "swamp":
		_deck(tri, strokes, rb)
	else:
		_surface(tri, rb)


# 横截面每圈 columns 个顶点，把相邻两圈缝成三角形
static func _stitch(idx: PackedInt32Array, base: int, rows: int, columns: int) -> void:
	var at := idx.size()
	idx.resize(at + (rows - 1) * (columns - 1) * 6)
	for i in range(rows - 1):
		for c in range(columns - 1):
			var v := base + i * columns + c
			idx[at] = v
			idx[at + 1] = v + 1
			idx[at + 2] = v + columns
			idx[at + 3] = v + 1
			idx[at + 4] = v + columns + 1
			idx[at + 5] = v + columns
			at += 6


static func _casing(tri: HexMapView.TriBatch2D, rb: Ribbon) -> void:
	var pts := tri.pts
	var cols := tri.cols
	var n := rb.pts.size()
	var base := pts.size()
	pts.resize(base + n * 4)
	cols.resize(base + n * 4)
	var at := base
	for i in range(n):
		var p := rb.pts[i]
		var side := rb.normals[i]
		var w := rb.half[i] + SHOULDER
		if i > 0 and i < n - 1:
			w += _noise(rb.key, 200 + i) * 0.7 - 0.35
		var col := rb.tone.casing
		var mix := rb.mix[i]
		if mix > 0.0:
			col = col.lerp(rb.tone_a.casing, mix)
		elif mix < 0.0:
			col = col.lerp(rb.tone_b.casing, -mix)
		col.a = SHOULDER_ALPHA * rb.solid[i]
		var clear := Color(col, 0.0)
		pts[at] = p - side * (w + SHOULDER_FEATHER)
		pts[at + 1] = p - side * w
		pts[at + 2] = p + side * w
		pts[at + 3] = p + side * (w + SHOULDER_FEATHER)
		cols[at] = clear
		cols[at + 1] = col
		cols[at + 2] = col
		cols[at + 3] = clear
		at += 4
	_stitch(tri.idx, base, n, 4)


# 路面横截面：两缘略亮、两道车辙略暗，用顶点渐变而非细线，远近都不闪
static func _surface(tri: HexMapView.TriBatch2D, rb: Ribbon) -> void:
	var pts := tri.pts
	var cols := tri.cols
	var n := rb.pts.size()
	var base := pts.size()
	pts.resize(base + n * 7)
	cols.resize(base + n * 7)
	var at := base
	for i in range(n):
		var p := rb.pts[i]
		var side := rb.normals[i]
		var w := rb.half[i]
		var crown := rb.tone.crown
		var rut := rb.tone.rut
		var edge := rb.tone.edge
		var mix := rb.mix[i]
		if mix != 0.0:
			var other := rb.tone_a if mix > 0.0 else rb.tone_b
			mix = absf(mix)
			crown = crown.lerp(other.crown, mix)
			rut = rut.lerp(other.rut, mix)
			edge = edge.lerp(other.edge, mix)
		# 石板深浅略有不同；格边不变，邻格才接得上
		if i > 0 and i < n - 1:
			var worn := _noise(rb.key, 220 + i) * 0.07
			crown = crown.darkened(worn)
			edge = edge.darkened(worn)
		if rb.fade[i] < 1.0:
			rut = crown.lerp(rut, rb.fade[i])
			edge = crown.lerp(edge, rb.fade[i])
		crown.a = rb.solid[i]
		rut.a = rb.solid[i]
		edge.a = rb.solid[i]
		var clear := Color(edge, 0.0)
		pts[at] = p - side * (w + FEATHER)
		pts[at + 1] = p - side * w
		pts[at + 2] = p - side * (w * 0.48)
		pts[at + 3] = p
		pts[at + 4] = p + side * (w * 0.48)
		pts[at + 5] = p + side * w
		pts[at + 6] = p + side * (w + FEATHER)
		cols[at] = clear
		cols[at + 1] = edge
		cols[at + 2] = rut
		cols[at + 3] = crown
		cols[at + 4] = rut
		cols[at + 5] = edge
		cols[at + 6] = clear
		at += 7
	_stitch(tri.idx, base, n, 7)


# 圆形端帽、路口与广场：中心、边缘、羽化三圈
static func _disc(tri: HexMapView.TriBatch2D, center: Vector2, radius: float, inner: Color, outer: Color) -> void:
	var sides := 12 if radius < 6.0 else 24
	var pts := tri.pts
	var cols := tri.cols
	var idx := tri.idx
	var base := pts.size()
	var clear := Color(outer, 0.0)
	var step := Vector2.from_angle(TAU / sides)
	var ray := Vector2.RIGHT
	pts.append(center)
	cols.append(inner)
	for i in range(sides):
		pts.append(center + ray * radius)
		pts.append(center + ray * (radius + FEATHER))
		cols.append(outer)
		cols.append(clear)
		var a := base + 1 + i * 2
		var b := base + 1 + (i + 1) % sides * 2
		idx.append(base)
		idx.append(a)
		idx.append(b)
		idx.append(a)
		idx.append(a + 1)
		idx.append(b)
		idx.append(b)
		idx.append(a + 1)
		idx.append(b + 1)
		ray = Vector2(ray.x * step.x - ray.y * step.y, ray.x * step.y + ray.y * step.x)


# 沿路一侧的三列渐变带。weights 逐点给出不透明度，inner/mid/outer 是离路面边缘的距离
static func _band(tri: HexMapView.TriBatch2D, rb: Ribbon, sign_: float, offsets: Vector3, alphas: Vector3, col: Color, weights: PackedFloat32Array) -> void:
	var pts := tri.pts
	var cols := tri.cols
	var n := rb.pts.size()
	var base := pts.size()
	pts.resize(base + n * 3)
	cols.resize(base + n * 3)
	var at := base
	for i in range(n):
		var p := rb.pts[i]
		var side := rb.normals[i] * sign_
		var w := rb.half[i]
		var k := weights[i]
		pts[at] = p + side * (w + offsets.x * (0.4 + 0.6 * k))
		pts[at + 1] = p + side * (w + offsets.y)
		pts[at + 2] = p + side * (w + offsets.z * (0.5 + 0.5 * k))
		cols[at] = Color(col, alphas.x * k)
		cols[at + 1] = Color(col, alphas.y * k)
		cols[at + 2] = Color(col, alphas.z * k)
		at += 3
	_stitch(tri.idx, base, n, 3)


# 积雪或流沙从路肩漫上路面，沿路忽多忽少
static func _drift(tri: HexMapView.TriBatch2D, rb: Ribbon, col: Color, strength: float, salt: int) -> void:
	var weights := PackedFloat32Array()
	var n := rb.pts.size()
	weights.resize(n)
	for side in [-1.0, 1.0]:
		var phase := _noise(rb.key, salt + int(side)) * TAU
		for i in range(n):
			# 共享边处取固定值，相邻两格的雪线才能接上
			var wave := 0.45 + 0.42 * sin(phase + rb.along[i] * 0.36) + 0.13 * sin(phase * 3.0 + rb.along[i] * 0.95)
			var from_edge := minf(rb.along[i], rb.along[-1] - rb.along[i]) / 6.0
			weights[i] = lerpf(0.45, wave, minf(1.0, from_edge)) * (rb.own[i] if salt != 50 else rb.fade[i])
		_band(tri, rb, side, Vector3(-1.9, 0.5, 2.3), Vector3(0.0, strength, 0.0), col, weights)


# 山路：靠山一侧是切坡暗影与亮棱，临崖一侧是挡墙；上下坡由法线朝向决定，盘山弯自然换边
static func _mountain_slope(tri: HexMapView.TriBatch2D, rb: Ribbon) -> void:
	var n := rb.pts.size()
	var up := PackedFloat32Array()
	var down := PackedFloat32Array()
	up.resize(n)
	down.resize(n)
	for side in [-1.0, 1.0]:
		for i in range(n):
			var slope: float = rb.normals[i].y * side
			up[i] = clampf(-slope * 1.4, 0.0, 1.0) * rb.own[i] * rb.solid[i]
			down[i] = clampf(slope * 1.4, 0.0, 1.0) * rb.own[i] * rb.solid[i]
		_band(tri, rb, side, Vector3(1.0, 3.4, 4.6), Vector3(0.85, 0.55, 0.0), Color("#1a1f29"), up)
		_band(tri, rb, side, Vector3(1.0, 3.0, 4.4), Vector3(1.0, 1.0, 0.0), Color("#676d7a"), down)


# 按固定弧长取样，返回 [位置, 法线, 半宽在法线长度里]
static func _resample(rb: Ribbon, start: float, step: float) -> Array[PackedVector2Array]:
	var at := PackedVector2Array()
	var side := PackedVector2Array()
	var total := rb.along[-1]
	var i := 0
	var s := start
	while s <= total + 0.001:
		while i < rb.along.size() - 2 and rb.along[i + 1] < s:
			i += 1
		var t := clampf((s - rb.along[i]) / (rb.along[i + 1] - rb.along[i]), 0.0, 1.0)
		at.append(rb.pts[i].lerp(rb.pts[i + 1], t))
		side.append(rb.normals[i].lerp(rb.normals[i + 1], t) * lerpf(rb.half[i], rb.half[i + 1], t))
		s += step
	return [at, side]


# 石板缝左右错开、长短疏密不一，只画半幅，避免看成铁轨枕木
static func _joints(strokes: HexMapView.StrokeBatch2D, rb: Ribbon, ink: Color) -> void:
	strokes.begin_chunk(HexMapView.HexCanvas._stroke_chunk(rb.center))
	var flip := 1.0
	for i in range(rb.pts.size() - 1):
		var a := rb.pts[i]
		var b := rb.pts[i + 1]
		var count := maxi(1, int((rb.along[i + 1] - rb.along[i]) / 4.0))
		var side := (rb.normals[i] + rb.normals[i + 1]) * rb.half[i] * 0.5
		for k in range(count):
			var chance := _noise(rb.key, 60 + i * 4 + k)
			flip = -flip
			if chance > 0.15 and rb.solid[i] > 0.6 and rb.solid[i + 1] > 0.6:
				var p := a.lerp(b, (k + 0.25 + chance * 0.5) / count)
				strokes.add("max:0.4:0.4:1.0:0.0", p - side * (0.05 * flip), p + side * (flip * (0.55 + chance * 0.38)), ink)


# 沼泽栈道：逐块木板略有深浅，两侧扶手的抗锯齿线正好盖住板端
static func _deck(tri: HexMapView.TriBatch2D, strokes: HexMapView.StrokeBatch2D, rb: Ribbon) -> void:
	strokes.begin_chunk(HexMapView.HexCanvas._stroke_chunk(rb.center))
	var total := rb.along[-1]
	var count := maxi(2, roundi(total / 2.5))
	var got := _resample(rb, 0.0, total / count)
	var at := got[0]
	var side := got[1]
	var pts := tri.pts
	var cols := tri.cols
	var idx := tri.idx
	var gap := Color(STONE.swamp[1], 0.5)
	for i in range(at.size() - 1):
		var col := rb.tone.crown.darkened(0.16 * _noise(rb.key, 70 + i))
		var base := pts.size()
		pts.append(at[i] - side[i])
		pts.append(at[i] + side[i])
		pts.append(at[i + 1] + side[i + 1])
		pts.append(at[i + 1] - side[i + 1])
		for k in range(4):
			cols.append(col)
		for k: int in [0, 1, 2, 0, 2, 3]:
			idx.append(base + k)
		strokes.add("max:0.4:0.45:1.0:0.0", pts[base], pts[base + 1], gap)
	var rail := rb.tone.edge.lightened(0.12)
	for s in [-1.0, 1.0]:
		var line := PackedVector2Array()
		for i in range(rb.pts.size()):
			line.append(rb.pts[i] + rb.normals[i] * (rb.half[i] + 0.35) * s)
		strokes.add_polyline("max:0.8:0.85:1.0:0.0", line, rail)
		for i in range(1, at.size() - 1, 3):
			var post: Vector2 = at[i] + side[i] * (1.0 + 0.35 / side[i].length()) * s
			strokes.add("max:1.2:1.5:1.0:0.0", post + Vector2(0, -1.3), post + Vector2(0, 0.9), rail.darkened(0.25))


static func _plaza_lines(strokes: HexMapView.StrokeBatch2D, node: Dictionary) -> void:
	var col := Color(STONE[node.terrain][1], 0.24)
	for radius: float in [PLAZA_RADIUS * 0.62, PLAZA_RADIUS * 0.94]:
		strokes.add_arc("max:0.5:0.45:1.0:0.0", node.point, radius, 0.0, TAU, 25, col)
	for i in range(12):
		var ray := Vector2.from_angle(TAU * i / 12.0)
		strokes.add("max:0.5:0.45:1.0:0.0", node.point + ray * PLAZA_RADIUS * 0.62, node.point + ray * PLAZA_RADIUS * 0.94, col)


static func _clearance(p: Vector2, roads: Array) -> float:
	var best := INF
	for rb: Ribbon in roads:
		for q in rb.pts:
			best = minf(best, p.distance_squared_to(q))
	return sqrt(best)


# 驿站只设在普通岔口；相连的岔口只留一座，路网密集处才不会满眼小屋。
# 位置在左上或右下，避开格心的文字与棋子；右下优先，因为左上常有领地旗
static func _station_spots(net: Dictionary, by_hex: Dictionary) -> Dictionary:
	var rank := {}
	for node: Dictionary in net.nodes:
		if node.degree >= 3 and not node.hub and node.node_type == "none" and node.terrain != "urban":
			rank[node.hex] = _noise(str(node.hex).hash(), 90)
	var out := {}
	for node: Dictionary in net.nodes:
		if not rank.has(node.hex) or net.links[node.hex].any(func(nb: String) -> bool: return rank.get(nb, -1.0) > rank[node.hex]):
			continue
		var spots: Array[Vector2] = [Vector2(16.5, 10.5), Vector2(-16.5, -8.0)]
		# 林地底图四角有树，另两处会与树叠在一起
		if node.terrain != "forest":
			spots.append_array([Vector2(9.5, 18.5), Vector2(-9.5, -17.0)])
		var best_score := -INF
		for spot in spots:
			var score := minf(_clearance(node.center + spot, by_hex[node.hex]), 10.0) + (1.0 if spot.x > 0.0 else 0.0)
			if score > best_score:
				best_score = score
				out[node.hex] = node.center + spot
	return out


static func _waystation(tri: HexMapView.TriBatch2D, strokes: HexMapView.StrokeBatch2D, p: Vector2, winter: bool) -> void:
	var roof := Color("#8a5a43")
	var ink := Color(0.10, 0.08, 0.07, 0.85)
	tri.add_quad(p + Vector2(-4.6, 3.2), p + Vector2(5.4, 3.2), p + Vector2(6.4, 4.4), p + Vector2(-3.6, 4.4), Color(0.04, 0.06, 0.06, 0.45))
	tri.add_rect(Rect2(p + Vector2(-4.0, -0.6), Vector2(8.0, 4.0)), Color("#a08f74"))
	tri.add_rect(Rect2(p + Vector2(-1.0, 0.9), Vector2(2.0, 2.5)), Color("#33271f"))
	var eave_l := p + Vector2(-5.2, -0.4)
	var eave_r := p + Vector2(5.2, -0.4)
	var ridge_l := p + Vector2(-2.8, -4.4)
	var ridge_r := p + Vector2(2.8, -4.4)
	tri.add_quad(eave_l, ridge_l, ridge_r, eave_r, roof)
	if winter:
		tri.add_quad(eave_l.lerp(ridge_l, 0.35), ridge_l, ridge_r, eave_r.lerp(ridge_r, 0.35), SNOW)
	strokes.add_closed("max:0.7:0.55:1.0:0.0", PackedVector2Array([eave_l, ridge_l, ridge_r, eave_r]), ink)
	strokes.add_polyline("max:0.7:0.5:1.0:0.0", PackedVector2Array([p + Vector2(-4.0, -0.4), p + Vector2(-4.0, 3.4), p + Vector2(4.0, 3.4), p + Vector2(4.0, -0.4)]), ink)


# 行道树沿用林地原有的树形与季节色，只是小一号；每格至多三棵
static func _trees(tri: HexMapView.TriBatch2D, strokes: HexMapView.StrokeBatch2D, node: Dictionary, roads: Array, season: String, station: Vector2) -> void:
	var leaf := Color("#1c3523", 0.92)
	var light := Color("#3a6342", 0.72)
	if season == "autumn":
		leaf = Color("#6e3b1f", 0.92)
		light = Color("#b36c2e", 0.72)
	elif season == "winter":
		leaf = Color("#2b3c42", 0.92)
		light = Color("#b8c8d4", 0.72)
	var center: Vector2 = node.center
	var key := str(node.hex).hash()
	# 林地底图已有四棵树的位置
	var taken: Array[Vector2] = [center + Vector2(-11, -9), center + Vector2(11, -8), center + Vector2(-13, 6), center + Vector2(12, 7), station]
	var placed := 0
	for rb: Ribbon in roads:
		var got := _resample(rb, 5.0, 5.5)
		for i in range(got[0].size()):
			if placed == 3:
				return
			var salt := 80 + i * 3
			var side := 1.0 if _noise(key, salt) > 0.5 else -1.0
			var ts := 3.3 + _noise(key, salt + 1) * 1.1
			var p := got[0][i] + got[1][i].normalized() * side * (8.0 + _noise(key, salt + 2) * 2.5)
			var off := p - center
			if off.length() > 23.0 or absf(off.x) < 15.0 and absf(off.y) < 7.0:
				continue
			var free := true
			for other in taken:
				free = free and other.distance_squared_to(p) > 49.0
			# 树冠向上伸出，按树身中点量离路距离
			if not free or _clearance(p + Vector2(0, -ts * 0.4), roads) < 7.6:
				continue
			taken.append(p)
			placed += 1
			_tree(tri, strokes, p, ts, leaf, light)


static func _tree(tri: HexMapView.TriBatch2D, strokes: HexMapView.StrokeBatch2D, tp: Vector2, ts: float, leaf: Color, light: Color) -> void:
	var top := tp + Vector2(0, -ts * 1.46)
	var shape := PackedVector2Array([
		top, tp + Vector2(ts * 0.52, -ts * 0.44), tp + Vector2(ts * 0.27, -ts * 0.48),
		tp + Vector2(ts * 0.95, ts * 0.58), tp + Vector2(-ts * 0.95, ts * 0.58),
		tp + Vector2(-ts * 0.27, -ts * 0.48), tp + Vector2(-ts * 0.52, -ts * 0.44),
	])
	strokes.add("px:1.35", tp + Vector2(-ts, ts * 0.69), tp + Vector2(ts * 1.08, ts * 0.69), Color(0.05, 0.12, 0.11, 0.36))
	tri.add_tri_solid(top, shape[1], shape[6], leaf)
	tri.add_quad(shape[5], shape[2], shape[3], shape[4], leaf)
	strokes.add_polyline("px:1.0", PackedVector2Array([shape[6], top, shape[1], shape[2], shape[3]]), light)
