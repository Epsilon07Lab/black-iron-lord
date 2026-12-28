extends RefCounted
## 仅按静态海陆形状与世界种子排版。探索和临时遮挡由绘制层处理，航行不会重排海图。

const STEPS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1)]
const WHITE_WHALE := 44
# 每片海域依次列出主兽、小生物、海景。编号与海图图集一致。
const HABITATS := {
	"北方寒海": [[3, 5, 9, 10, 37], [20, 21, 27, 40, 43], [29, 33, 35]],
	"南方暖海": [[0, 1, 2, 7, 38, 39], [16, 22, 23, 25, 26, 41], [28, 30, 34]],
	"近岸浅海": [[0, 1, 4, 7, 36], [19, 23, 26, 27, 40, 41, 42], [28, 31, 33, 34]],
	"开阔远洋": [[1, 4, 5, 8, 10, 36, 37, 39], [16, 18, 22, 24, 27, 41, 43], [31, 32, 35]],
	"深渊海域": [[6, 8, 9, 11, 39], [16, 17, 18, 24], [32, 34, 35]],
	"群岛海域": [[2, 5, 7, 8, 38], [19, 23, 25, 26, 40, 42], [28, 30, 31, 33]],
}


static func build(seed_value: int, world_hexes: Array) -> Dictionary:
	if world_hexes.is_empty(): return {}
	var rank := {}
	var islands := {}
	var depth := {}
	var shore: Array[Vector2i] = []
	var north := int(world_hexes[0].r)
	var south := north
	for tile: Dictionary in world_hexes:
		var qr := Vector2i(tile.q, tile.r)
		north = mini(north, qr.y)
		south = maxi(south, qr.y)
		if tile.terrain == "ocean":
			rank[qr] = hash([seed_value, qr, "chart"])
		else:
			shore.append(qr)
			depth[qr] = 0
			if tile.get("zone") == "islands": _cover(islands, qr, 2)
	if rank.is_empty(): return {}

	# 从陆地向外逐环标记，四格以外作深水。棋盘边缘并非海岸。
	for distance in range(1, 5):
		var front: Array[Vector2i] = []
		for here in shore:
			for step: Vector2i in STEPS:
				var next := here + step
				if not rank.has(next): continue
				# 每多一侧靠岸，优先级增加半个哈希值域，让早期沿岸探索更易遇到小生物。
				if distance == 1: rank[next] += 0x80000000
				if depth.has(next): continue
				depth[next] = distance
				front.append(next)
		shore = front

	var water := rank.keys()
	water.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return rank[a] > rank[b] if rank[a] != rank[b] else a < b
	)
	var open := {}
	for qr: Vector2i in water:
		if _surrounded(qr, rank): open[qr] = true

	# 优先给传说海兽留出两圈海面，狭海只需一圈。先定大图，再在空隙点缀小图。
	var marks := {}
	var used := {}
	var occupied := {}
	var apart := {}
	var legends := clampi(roundi(water.size() / 420.0), 1, 3)
	for roomy in [true, false]:
		for qr: Vector2i in open:
			if marks.size() >= legends: break
			if apart.has(qr) or (roomy and not _surrounded(qr, open)): continue
			var region := _region(qr, depth, islands, north, south)
			var sprite := _pick([12, 13, 14, 15], seed_value, qr, used)
			marks[qr] = {"sprite": sprite, "region": region, "span": 4.0 if roomy else 3.6}
			_cover(apart, qr, 6)
			_cover(occupied, qr, 3)

	var beasts := roundi(water.size() / 46.0)
	var whale_slot := {}
	for qr: Vector2i in open:
		if marks.size() >= beasts: break
		if occupied.has(qr): continue
		var region := _region(qr, depth, islands, north, south)
		var sprite := _pick(HABITATS[region][0], seed_value, qr, used)
		marks[qr] = {"sprite": sprite, "region": region, "span": 2.6 + 0.1 * (rank[qr] % 5)}
		if whale_slot.is_empty() or sprite == 37:
			whale_slot = marks[qr]
		_cover(occupied, qr, 3)

	# 1851 年的航次。沿用喷水鲸或第一只普通海兽的位置，保留其他图样的选取顺序。
	if not whale_slot.is_empty() and (seed_value == 1851 or hash([seed_value, "doubloon"]) % 32 == 0):
		whale_slot.sprite = WHITE_WHALE
		whale_slot.span = 3.5

	# 主兽之间至少四格，小图与其他插画之间至少三格。
	occupied.clear()
	for qr in marks: _cover(occupied, qr, 2)
	var total := ceili(water.size() / 12.0)
	for qr: Vector2i in water:
		if marks.size() >= total: break
		if occupied.has(qr): continue
		var region := _region(qr, depth, islands, north, south)
		var scenery := hash([seed_value, qr, "seascape"]) % 4 == 0
		var sprite := _pick(HABITATS[region][2 if scenery else 1], seed_value, qr, used)
		var span := 1.9 if scenery and open.has(qr) else 1.25
		marks[qr] = {"sprite": sprite, "region": region, "span": span}
		_cover(occupied, qr, 2)
	return marks


static func _surrounded(qr: Vector2i, area: Dictionary) -> bool:
	for step: Vector2i in STEPS:
		if not area.has(qr + step): return false
	return true


static func _cover(area: Dictionary, center: Vector2i, radius: int) -> void:
	for q in range(-radius, radius + 1):
		for r in range(maxi(-radius, -radius - q), mini(radius, radius - q) + 1):
			area[center + Vector2i(q, r)] = true


static func _region(qr: Vector2i, depth: Dictionary, islands: Dictionary, north: int, south: int) -> String:
	if islands.has(qr): return "群岛海域"
	var latitude := float(qr.y - north) / (south - north) if south > north else 0.5
	if latitude < 0.23: return "北方寒海"
	if latitude > 0.77: return "南方暖海"
	var distance: int = depth.get(qr, 5)
	if distance <= 2: return "近岸浅海"
	if distance >= 5: return "深渊海域"
	return "开阔远洋"


# 同一海域里优先选全图较少出现的图样，种子决定同频时的顺序。
static func _pick(pool: Array, seed_value: int, qr: Vector2i, used: Dictionary) -> int:
	var start := hash([qr, seed_value, "motif"]) % pool.size()
	var choice: int = pool[start]
	for i in range(1, pool.size()):
		var candidate: int = pool[(start + i) % pool.size()]
		if used.get(candidate, 0) < used.get(choice, 0): choice = candidate
	used[choice] = used.get(choice, 0) + 1
	return choice
