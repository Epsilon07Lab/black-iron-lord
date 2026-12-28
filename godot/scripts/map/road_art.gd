class_name RoadArt
extends Node2D

## 官道直接铺在纸面与乡径上。树木、田景、聚落和军团随后覆盖路面。
## 中心线与横截面均用世界坐标，平移、缩放和沙盘俯仰只更新变换。
const MAIN_HALF := 1.93
const BRANCH_HALF := 1.52
const BLEND := 9.0
const END_FADE := 12.0
const EDGE_DISTANCE := 24.0
const STONE := {
	"plains": Color("e3c086"), "farmland": Color("dcb579"), "forest": Color("d6b67d"),
	"hills": Color("dbb780"), "basin": Color("d8bc8a"), "mountain": Color("c2ab8a"),
	"tundra": Color("c7b89f"), "swamp": Color("ae7946"), "desert": Color("d7a56d"),
	"urban": Color("d8bd98"),
}

var paths := {}
var stations := {}
var terrain_offsets := {}
var _network := {}
var _ink := ShaderMaterial.new()
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _uv := PackedVector2Array()
var _indices := PackedInt32Array()


func _init() -> void:
	_ink.shader = preload("res://scripts/map/road_ink.gdshader")
	_ink.set_shader_parameter("grain", preload("res://assets/greyfir/mist.png"))
	_ink.set_shader_parameter("fibers", preload("res://assets/textures/terrain_grain.png"))
	material = _ink


func sync(net: Dictionary, projection: Transform2D, radius: float, season: String) -> void:
	transform = projection
	_ink.set_shader_parameter("radius", radius)
	_ink.set_shader_parameter("winter", 1.0 if season == "winter" else 0.0)
	_ink.set_shader_parameter("autumn", 1.0 if season == "autumn" else 0.0)
	if is_same(net, _network):
		return
	_network = net
	_rebuild(radius)
	queue_redraw()


func _draw() -> void:
	if not _indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _indices, _points, _colors, _uv)


func _rebuild(radius: float) -> void:
	paths.clear()
	stations.clear()
	terrain_offsets.clear()
	_points.clear()
	_colors.clear()
	_uv.clear()
	_indices.clear()
	var ends := {}
	var crossings := {}
	var joins := {}
	var segments: Array[Dictionary] = []
	var throughs: Array[Dictionary] = []
	for node: Dictionary in _network.nodes:
		if node.degree >= 3 and not node.hub and node.node_type == "none" and node.terrain in ["plains", "forest", "basin"]:
			crossings[node.hex] = str(node.hex).hash()
		if node.degree == 0:
			# 独立一格也保留一段小路，两端隐入地面。
			var line := PackedVector2Array()
			for i in range(-6, 7):
				line.append(node.center + Vector2(i * 3.55, 4.0 * sin(i * PI / 6.0)))
			segments.append({"hex": node.hex, "center": node.center, "terrain": node.terrain, "main": true, "points": line})
		if node.degree == 0 or (node.degree == 1 and not node.hub):
			ends[node.hex] = true
	for seg: Dictionary in _network.segments:
		var pts: PackedVector2Array = seg.points
		var edges := 0
		for p: Vector2 in [pts[0], pts[-1]]:
			if _at_edge(p, seg.center):
				var key := Vector2i((p * 2.0).round())
				joins.get_or_add(key, []).append(seg)
				edges += 1
		if edges == 2:
			throughs.append(seg)
		else:
			segments.append(seg)
	# 路肩统一铺在下面，贯通的路面最后压住岔口，避免横向墨线。
	segments.append_array(throughs)
	for seg in segments:
		var local := PackedVector2Array()
		for p: Vector2 in seg.points:
			local.append((p - seg.center) / radius)
		paths.get_or_add(seg.hex, []).append(local)
		_strip(seg, joins, ends.has(seg.hex))
	for node: Dictionary in _network.nodes:
		if node.terrain in ["swamp", "tundra", "desert"]:
			terrain_offsets[node.hex] = verge(paths[node.hex], Vector2(-0.3, -0.3))
	# 相邻岔口只留一座驿站。泥金舆图和沙盘共用同一侧的空地。
	for id: String in crossings:
		var higher := false
		for neighbor: String in _network.links[id]:
			if crossings.get(neighbor, -1) > crossings[id]:
				higher = true
				break
		if not higher:
			stations[id] = verge(paths[id], Vector2(0.47, 0.21)) * 0.79
	var count := _points.size()
	for i in count:
		_points.append(_points[i])
		_colors.append(_colors[i])
		_uv.append(_uv[i] + Vector2(5.0, 0.0))
	for i in _indices.size():
		_indices.append(_indices[i] + count)


static func _at_edge(p: Vector2, center: Vector2) -> bool:
	return p.distance_squared_to(center) > EDGE_DISTANCE * EDGE_DISTANCE


static func _width(seg: Dictionary) -> float:
	return MAIN_HALF if seg.main else BRANCH_HALF


# 在同一套格内坐标里为舆图插画与沙盘模型选址。只查本格通行的几段曲线。
static func clearance(lines: Array, point: Vector2) -> float:
	var best := INF
	for line: PackedVector2Array in lines:
		for i in range(1, line.size()):
			var foot := Geometry2D.get_closest_point_to_segment(point, line[i - 1], line[i])
			best = minf(best, point.distance_squared_to(foot))
	return sqrt(best)


static func verge(lines: Array, preferred: Vector2) -> Vector2:
	var best := preferred
	var score := -INF
	for i in 12:
		var spot := Vector2.from_angle(i * TAU / 12.0) * 0.52
		# 优先让出路面，其次贴近原落点。高物体稍往后摆，避免遮住道路。
		var room := clearance(lines, spot) - 0.16 * spot.distance_to(preferred) - 0.14 * spot.y
		if room > score:
			best = spot
			score = room
	return best


func _strip(seg: Dictionary, joins: Dictionary, fade_end: bool) -> void:
	var pts: PackedVector2Array = seg.points
	var last := pts.size() - 1
	var distances := PackedFloat32Array([0.0])
	for i in range(1, last + 1):
		distances.append(distances[-1] + pts[i - 1].distance_to(pts[i]))
	var neighbors := []
	for p: Vector2 in [pts[0], pts[last]]:
		var peer := {}
		if _at_edge(p, seg.center):
			for other: Dictionary in joins[Vector2i((p * 2.0).round())]:
				if other.hex != seg.hex:
					peer = other
		neighbors.append(peer)
	for i in pts.size():
		var p := pts[i]
		var width := _width(seg)
		var tint: Color = STONE[seg.terrain]
		var before := distances[i]
		var after := distances[-1] - before
		for end in 2:
			var distance := before if end == 0 else after
			var neighbor: Dictionary = neighbors[end]
			if not neighbor.is_empty():
				var weight := 0.5 * (1.0 - smoothstep(0.0, BLEND, distance))
				width = lerpf(width, _width(neighbor), weight)
				tint = tint.lerp(STONE[neighbor.terrain], weight)
			elif fade_end:
				tint.a *= smoothstep(0.0, END_FADE, distance)
		var tangent := pts[maxi(0, i - 1)].direction_to(pts[mini(last, i + 1)])
		if i == 0 and not neighbors[0].is_empty():
			tangent = p.direction_to(seg.center)
		elif i == last and not neighbors[1].is_empty():
			tangent = seg.center.direction_to(p)
		var side := tangent.orthogonal() * (width * 2.0)
		var n := _points.size()
		var plank := before if seg.terrain == "swamp" else -1.0
		_points.append(p - side)
		_points.append(p + side)
		_colors.append(tint)
		_colors.append(tint)
		_uv.append(Vector2(-2.0, plank))
		_uv.append(Vector2(2.0, plank))
		if i > 0:
			_indices.append_array(PackedInt32Array([n - 2, n - 1, n, n, n - 1, n + 1]))


# 专题层以细线保留交通关系，让出底图的数值配色。
static func paint_overlay(net: Dictionary, strokes: HexMapView.StrokeBatch2D) -> void:
	for seg: Dictionary in net.segments:
		strokes.begin_chunk(HexMapView.HexCanvas._stroke_chunk(seg.center))
		var pts: PackedVector2Array = seg.points
		strokes.add_polyline("clamp:3.5:2.4:6.0:1.0:0.0", pts, Color(0.17, 0.10, 0.04, 0.56))
		strokes.add_polyline("clamp:1.8:1.0:3.6:1.0:0.0", pts, Color(0.91, 0.77, 0.53, 0.94 if seg.main else 0.76))
	for node: Dictionary in net.nodes:
		if node.degree == 0:
			strokes.begin_chunk(HexMapView.HexCanvas._stroke_chunk(node.center))
			strokes.add("clamp:5.2:2.4:3.2:1.0:0.0", node.point - Vector2(2.6, 0), node.point + Vector2(2.6, 0), Color(0.09, 0.08, 0.06, 0.62))
			strokes.add("clamp:2.2:1.0:1.4:1.0:0.0", node.point - Vector2(2.2, 0), node.point + Vector2(2.2, 0), Color(0.80, 0.71, 0.52, 0.92))
