extends SceneTree

const Net := preload("res://scripts/map/road_network.gd")
const TERRAINS := ["plains", "farmland", "forest", "hills", "basin", "mountain", "tundra", "swamp", "desert", "urban"]
const APOTHEM := 32.0 * 1.7320508075688772 / 2.0

var checks := 0
var failures := 0


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _initialize() -> void:
	quit(1)
	for patch_seed in range(1, 13):
		_check_patch(_random_patch(patch_seed, 5, 0.35 + 0.05 * patch_seed), "随机地块 %d" % patch_seed)
	var block: Array = []
	for r in 5:
		for q in 5:
			block.append(_hex(q - floori(r / 2.0), r))
	_check_patch(block, "5x5 实心地块")
	_check_ring()
	_check_order_independence()
	_check_locality()
	_check_eligibility()
	_check_flags()
	_measure()
	print("官道路网测试：%d 项检查，%d 项失败" % [checks, failures])
	quit(1 if failures else 0)


func _hex(q: int, r: int, extra: Dictionary = {}) -> Dictionary:
	var hex := {
		"id": HexMapEngine.hex_id(q, r), "q": q, "r": r, "terrain": "plains", "hasRoad": true, "explored": true,
		"ownerId": "player", "districtId": null, "nodeType": "none",
	}
	hex.merge(extra, true)
	return hex


func _index(hexes: Array) -> Dictionary:
	var by_id := {}
	for hex: Dictionary in hexes:
		by_id[hex.id] = hex
	return by_id


func _build(hexes: Array) -> Dictionary:
	return Net.build(hexes, _index(hexes))


# 六边形范围内的随机地图：混合道路、领地、海洋和未探索格。
func _random_patch(patch_seed: int, radius: int, road_chance: float) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = patch_seed
	var hexes: Array = []
	for r in range(-radius, radius + 1):
		for q in range(-radius, radius + 1):
			if absi(q + r) > radius:
				continue
			hexes.append(_hex(q, r, {
				"terrain": "ocean" if rng.randf() < 0.05 else TERRAINS[rng.randi() % TERRAINS.size()],
				"hasRoad": rng.randf() < road_chance,
				"explored": rng.randf() < 0.93,
				"ownerId": ["player", "rival", null][rng.randi() % 3],
				"districtId": "district" if rng.randf() < 0.3 else null,
				"nodeType": "city" if rng.randf() < 0.05 else "none",
			}))
	return hexes


# 独立写出的资格判定，作为对照。
func _eligible(a: Dictionary, b: Dictionary) -> bool:
	for hex: Dictionary in [a, b]:
		if hex.terrain == "ocean" or not hex.explored:
			return false
		if not hex.hasRoad and not (hex.ownerId == "player" and hex.districtId != null):
			return false
	return a.hasRoad or b.hasRoad


func _full_links(hexes: Array) -> Dictionary:
	var by_id := _index(hexes)
	var links := {}
	for hex: Dictionary in hexes:
		for near_id in HexMapEngine.get_neighbor_ids(hex.q, hex.r):
			if by_id.has(near_id) and _eligible(hex, by_id[near_id]):
				links.get_or_add(hex.id, []).append(near_id)
	return links


func _areas(links: Dictionary) -> Dictionary:
	var area := {}
	for start: String in links:
		if area.has(start):
			continue
		area[start] = start
		var queue := [start]
		while not queue.is_empty():
			for near: String in links[queue.pop_back()]:
				if not area.has(near):
					area[near] = start
					queue.append(near)
	return area


# 两套连线划分出的连通区域是否一致。
func _same_areas(full: Dictionary, kept: Dictionary) -> bool:
	var a := _areas(full)
	var b := _areas(kept)
	var pair := {}
	for id: String in a:
		if not b.has(id) or pair.get_or_add(a[id], b[id]) != b[id]:
			return false
	return true


func _check_patch(hexes: Array, label: String) -> void:
	var by_id := _index(hexes)
	var net := _build(hexes)
	var links: Dictionary = net.links
	var full := _full_links(hexes)
	_check(_same_areas(full, links), label + "：删减连线后仍须连通")
	var legal := true
	var symmetric := true
	var triangles := 0
	for id: String in links:
		var near: Array = links[id]
		var sorted := near.duplicate()
		sorted.sort()
		symmetric = symmetric and near == sorted
		for other: String in near:
			legal = legal and full[id].has(other)
			symmetric = symmetric and links.has(other) and links[other].has(id)
			for third: String in near:
				if third != other and links[other].has(third):
					triangles += 1
	_check(legal, label + "：只能连接合格的相邻格")
	_check(symmetric, label + "：连线须对称且有序")
	_check(triangles == 0, label + "：不应残留三角")
	_check_nodes(net, by_id, label)
	_check_geometry(net, by_id, label)


func _check_nodes(net: Dictionary, by_id: Dictionary, label: String) -> void:
	var expected := {}
	for id: String in by_id:
		var hex: Dictionary = by_id[id]
		if hex.hasRoad and hex.explored and hex.terrain != "ocean":
			expected[id] = true
	for id: String in _full_links(by_id.values()):
		expected[id] = true
	var valid: bool = net.nodes.size() == expected.size() and net.links.size() == expected.size()
	for node: Dictionary in net.nodes:
		valid = valid and expected.has(node.hex) and node.degree == net.links[node.hex].size()
		valid = valid and node.point.distance_to(node.center) <= 3.001
	_check(valid, label + "：节点、度数与汇合点须正确")


func _check_geometry(net: Dictionary, by_id: Dictionary, label: String) -> void:
	var node_of := {}
	for node: Dictionary in net.nodes:
		node_of[node.hex] = node
	var crossings := {}
	var arms := {}
	var inside := true
	var smooth := true
	var ends_ok := true
	for segment: Dictionary in net.segments:
		var points: PackedVector2Array = segment.points
		var node: Dictionary = node_of[segment.hex]
		var hex: Dictionary = by_id[segment.hex]
		inside = inside and segment.center == node.center
		for point in points:
			for offset: Array in HexMapEngine.OFFSETS:
				var normal := HexMapView.HexCanvas.hex_to_world(offset[0], offset[1]).normalized()
				inside = inside and (point - node.center).dot(normal) <= APOTHEM + 0.01
		for i in range(2, points.size()):
			var turn := absf((points[i - 1] - points[i - 2]).angle_to(points[i] - points[i - 1]))
			smooth = smooth and turn < deg_to_rad(40.0)
		var touches := 0
		for tail: Array in [[points[0], points[1], points[2]], [points[-1], points[-2], points[-3]]]:
			if tail[0].distance_to(node.point) < 0.001:
				continue
			for offset: Array in HexMapEngine.OFFSETS:
				var step := HexMapView.HexCanvas.hex_to_world(offset[0], offset[1])
				if tail[0].distance_to(node.center + step * 0.5) < 0.01:
					var other := HexMapEngine.hex_id(hex.q + offset[0], hex.r + offset[1])
					touches += 1
					arms.get_or_add(segment.hex, []).append(other)
					# 用三点推算曲线在格边处的切线，应与格边垂直。
					var inward: Vector2 = (tail[1] * 4.0 - tail[2] - tail[0] * 3.0).normalized()
					ends_ok = ends_ok and inward.dot(-step.normalized()) > cos(deg_to_rad(8.0))
					var pair := [segment.hex, other]
					pair.sort()
					crossings.get_or_add("|".join(pair), []).append([tail[0], inward, segment.main])
		ends_ok = ends_ok and touches >= 1
	for id: String in net.links:
		var reached: Array = arms.get(id, [])
		reached.sort()
		ends_ok = ends_ok and reached == net.links[id]
	var meets := true
	var same_grade := true
	for key: String in crossings:
		var halves: Array = crossings[key]
		if halves.size() != 2:
			meets = false
			continue
		meets = meets and halves[0][0].distance_to(halves[1][0]) < 0.01
		meets = meets and halves[0][1].dot(-halves[1][1]) > cos(deg_to_rad(12.0))
		same_grade = same_grade and halves[0][2] == halves[1][2]
	_check(inside, label + "：折线不得越出所在格")
	_check(smooth, label + "：折线不得有急折")
	_check(ends_ok, label + "：端点须垂直落在格边中点或汇合点，且与连线一一对应")
	_check(meets, label + "：相邻两半须在同一中点顺向相接")
	_check(same_grade, label + "：相邻两半的主次须一致")


func _check_ring() -> void:
	for terrain: String in ["plains", "mountain"]:
		var hexes: Array = []
		for offset: Array in HexMapEngine.OFFSETS:
			hexes.append(_hex(offset[0], offset[1], {"terrain": terrain}))
		hexes.append(_hex(0, 0, {"hasRoad": false}))
		var net := _build(hexes)
		var whole: bool = net.links.size() == 6
		for id: String in net.links:
			whole = whole and net.links[id].size() == 2
		_check(whole, "六格环路须完整保留：" + terrain)
		_check_patch(hexes, "六格环路 " + terrain)


func _check_order_independence() -> void:
	var hexes := _random_patch(99, 5, 0.7)
	var before := hexes.duplicate(true)
	var expected := var_to_str(_build(hexes))
	var reversed := hexes.duplicate()
	reversed.reverse()
	_check(var_to_str(_build(reversed)) == expected, "倒序输入须得到相同结果")
	seed(7)
	hexes.shuffle()
	_check(var_to_str(_build(hexes)) == expected, "乱序输入须得到相同结果")
	reversed.reverse()
	_check(reversed == before, "不得改动传入的地图")


func _check_locality() -> void:
	var local := true
	var reused := true
	for patch_seed in range(20, 28):
		var hexes := _random_patch(patch_seed, 6, 0.6)
		var old := _build(hexes)
		var added: Dictionary = {}
		for hex: Dictionary in hexes:
			if not hex.hasRoad and hex.explored and hex.terrain != "ocean" and absi(hex.q) + absi(hex.r) <= 3:
				added = hex
				break
		added.hasRoad = true
		var fresh := _build(hexes)
		var by_id := _index(hexes)
		for id: String in fresh.links:
			var was: Array = old.links.get(id, [])
			var now: Array = fresh.links[id]
			for other: String in was + now:
				if was.has(other) != now.has(other):
					# 受影响的短环必经新路格，环上任一格离它不超过两格。
					local = local and _distance(by_id[id], added) <= 2 and _distance(by_id[other], added) <= 2
		var old_points := {}
		for segment: Dictionary in old.segments:
			old_points.get_or_add(segment.hex, []).append(segment.points)
		var new_points := {}
		for segment: Dictionary in fresh.segments:
			new_points.get_or_add(segment.hex, []).append(segment.points)
		for id: String in new_points:
			if _distance(by_id[id], added) > 2:
				reused = reused and new_points[id] == old_points.get(id)
	_check(local, "新修一格只应改动两格以内的连线")
	_check(reused, "两格以外的道路形状不应变化")


func _distance(a: Dictionary, b: Dictionary) -> int:
	var dq: int = a.q - b.q
	var dr: int = a.r - b.r
	return (absi(dq) + absi(dr) + absi(dq + dr)) / 2


func _check_eligibility() -> void:
	var net := _build([_hex(0, 0), _hex(1, 0, {"explored": false}), _hex(-1, 0, {"terrain": "ocean"})])
	_check(net.links == {"0,0": []} and net.nodes.size() == 1 and net.segments.is_empty(), "未探索格与海洋不得接入")
	_check(net.nodes[0].degree == 0 and not net.nodes[0].hub, "孤立路格应是零度节点")
	var plain := {"hasRoad": false}
	var district := {"hasRoad": false, "districtId": "district"}
	net = _build([_hex(0, 0), _hex(1, 0, district), _hex(2, 0, district), _hex(0, 1, plain)])
	_check(net.links == {"0,0": ["1,0"], "1,0": ["0,0"]}, "无路领地只与有路的邻格相连")
	_check(net.nodes.size() == 2 and net.nodes[1].hub, "未接路的领地不应成为节点")
	net = _build([_hex(0, 0), _hex(1, 0, {"hasRoad": false, "districtId": "district", "ownerId": "rival"})])
	_check(net.links == {"0,0": []}, "他国无路领地不得接入")
	net = _build([])
	_check(net.links.is_empty() and net.segments.is_empty() and net.nodes.is_empty(), "空地图应得到空路网")


func _check_flags() -> void:
	# 三条互成 120 度的单格路臂：两条并成干线，剩下一条为支路。
	for with_hub: bool in [false, true]:
		var net := _build([_hex(0, 0, {"nodeType": "city" if with_hub else "none"}), _hex(0, -1), _hex(1, 0), _hex(-1, 1)])
		var side_hexes: Array = net.segments.filter(func(segment: Dictionary) -> bool: return not segment.main).map(func(segment: Dictionary) -> String: return segment.hex)
		var center: Dictionary = net.nodes.filter(func(node: Dictionary) -> bool: return node.hex == "0,0")[0]
		_check(center.degree == 3 and center.hub == with_hub, "岔路口的度数与枢纽标记须正确")
		if with_hub:
			_check(side_hexes.is_empty(), "通往枢纽的路应为干线")
		else:
			_check(side_hexes.size() == 2 and side_hexes.has("0,0"), "普通岔口应有且只有一条支路")


func _measure() -> void:
	for road_count: int in [150, 600]:
		var hexes: Array = []
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		var radius := 27
		for r in range(-radius, radius + 1):
			for q in range(-radius, radius + 1):
				if absi(q + r) <= radius:
					hexes.append(_hex(q, r, {"hasRoad": false, "ownerId": null, "terrain": TERRAINS[rng.randi() % TERRAINS.size()]}))
		# 由中心向外铺成实心一片，是连线最密的最坏情形。
		var by_distance := hexes.duplicate()
		var origin := _hex(0, 0)
		by_distance.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _distance(a, origin) < _distance(b, origin))
		for i in road_count:
			by_distance[i].hasRoad = true
		var by_id := _index(hexes)
		var times: Array[int] = []
		for i in 9:
			var start := Time.get_ticks_usec()
			Net.build(hexes, by_id)
			times.append(Time.get_ticks_usec() - start)
		times.sort()
		print("耗时：%d 格地图、%d 格官道，中位 %.2f 毫秒，最慢 %.2f 毫秒" % [hexes.size(), road_count, times[4] / 1000.0, times[-1] / 1000.0])
