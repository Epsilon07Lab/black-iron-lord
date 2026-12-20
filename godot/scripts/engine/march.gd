extends RefCounted

# 仅规划路线。预览不改变状态、不触发战斗，也不探测视野外的军队和封锁。
const C = preload("constants.gd")
const H = preload("hex_map.gd")
const M = preload("military.gd")
const TR = preload("territory.gd")
const W = preload("war.gd")


static func unit(s: Dictionary, kind: String, id: String) -> Dictionary:
	match kind:
		"legion":
			var army := C.lookup(s.legions, id)
			if army.get("ownerId") == "player": return army
		"scout": return C.lookup(s.scouts, id)
		"colonists":
			if id == "colonists": return s.get("colonists", {})
	return {}


static func clear(u: Dictionary) -> void:
	u.erase("march")
	if u.has("marchTargetHexId"): u.marchTargetHexId = null


static func valid(u: Dictionary, tiles: Dictionary) -> bool:
	if not u.has("march"): return true
	var path = u.march
	if not path is Array or path.is_empty() or path.size() >= tiles.size(): return false
	if u.has("ownerId") and (u.ownerId != "player" or u.get("marchTargetHexId") != path.back()): return false
	var here: Dictionary = tiles.get(u.get("hexId"), {})
	if here.is_empty(): return false
	var seen := {here.id:true}
	for id in path:
		if not id is String or seen.has(id) or not tiles.has(id) or H.hex_distance(here, tiles[id]) != 1: return false
		seen[id] = true
		here = tiles[id]
	return true


# 斥候通行协议、军团占领地和殖民队的边界各异。真正落脚前还会执行原有移动校验。
static func blocked(s: Dictionary, kind: String, u: Dictionary, h: Dictionary, visible := true) -> String:
	if h.terrain == "ocean":
		if kind == "scout": return "斥候不能渡海"
		if kind == "legion" and not u.isEmbarked and not M.is_pure_air_legion(u): return "陆军须先在港口组建舰队"
	if not visible: return ""
	if TR._has_foreign_legion(s, h.id, "player") or (h.ownerId == null and h.garrisonPower > 0) or h.ownerId == "raiders":
		return "前方有外军或守军"
	if h.get("occupierId") != null and h.occupierId != "player": return "前方已被占领"
	if kind == "scout":
		if not H.can_scout_enter_hex(s, h): return "无斥候过境权"
	elif kind == "colonists":
		if h.get("occupierId") != null or h.ownerId not in [null, "player"]: return "殖民队不可穿越他国或占领区"
		if h.get("outpost") is Dictionary and h.outpost.ownerId != "player": return "他方正在筹建据点"
	elif W.controller_of(h) not in ["", "player"]:
		return "军团不可自动进入他国领地"
	return ""


static func danger(s: Dictionary, here: Dictionary, tiles: Dictionary) -> String:
	for army: Dictionary in s.legions:
		if army.ownerId == "player" or army.size <= 0: continue
		if army.hexId == here.id: return "所在格出现外军"
		if H.hex_distance(tiles[army.hexId], here) != 1: continue
		if army.ownerId == "raiders" or C.lookup(s.factions, army.ownerId).get("atWarWithPlayer", false) or W.at_war(s, "player", army.ownerId):
			if H.compute_player_vision(s).visible.has(army.hexId): return "邻格发现敌军"
	return ""


static func _cost(kind: String, u: Dictionary, h: Dictionary) -> int:
	if kind == "colonists": return TR.colony_loss(h)
	if kind == "scout": return H.get_scout_step_cost(h)
	return H.get_step_move_cost(h, u)


# A* 以格距为下界，按整数代价分桶。殖民队优先减少伤亡，其余队伍按地形机动消耗规划。
static func preview(s: Dictionary, kind: String, id: String, target: String) -> Dictionary:
	var u := unit(s, kind, id)
	if u.is_empty() or u.get("size", 1) <= 0: return {"error":"未找到可行军的队伍"}
	if u.get("restMonthsLeft", 0) > 0: return {"error":"斥候正在休整"}
	var tiles := TR.hex_index(s)
	if not tiles.has(target): return {"error":"目标地块不存在"}
	var start: String = u.hexId
	if start == target: return {"error":"已在目标格"}
	var risk := danger(s, tiles[start], tiles)
	if not risk.is_empty(): return {"error":risk + "，请手动下令"}
	var visible: Dictionary = H.compute_player_vision(s).visible
	var reason := blocked(s, kind, u, tiles[target], visible.has(target))
	if not reason.is_empty(): return {"error":reason}
	var fleet := kind == "legion" and bool(u.isEmbarked) and not M.is_pure_air_legion(u)
	var estimate := 2 if kind == "colonists" else 1
	var queue := {0:[start]}
	var priority := 0
	var cost := {start:0}
	var parent := {}
	var visited := {}
	while not queue.is_empty():
		if not queue.has(priority):
			priority += 1
			continue
		var bucket: Array = queue[priority]
		var current: String = bucket.pop_back()
		if bucket.is_empty(): queue.erase(priority)
		if visited.has(current): continue
		if current == target:
			var path := []
			var uncertain := false
			while current != start:
				uncertain = uncertain or not visible.has(current)
				path.append(current)
				current = parent[current]
			path.reverse()
			var people := int(u.people) - int(cost[target]) if kind == "colonists" else 0
			if kind == "colonists" and people < TR.SETTLE_MIN:
				return {"error":"沿途损耗后不足 %d 人，请缩短路线" % TR.SETTLE_MIN}
			return {"path":path, "months":_months(s, kind, u, path, tiles), "people":people, "uncertain":uncertain}
		visited[current] = true
		var here: Dictionary = tiles[current]
		for next in H.get_neighbor_ids(here.q, here.r):
			if visited.has(next) or not tiles.has(next): continue
			var h: Dictionary = tiles[next]
			if fleet and h.terrain != "ocean" and next != target: continue
			var total := int(cost[current]) + _cost(kind, u, h)
			if cost.has(next) and cost[next] <= total: continue
			if not blocked(s, kind, u, h, visible.has(next)).is_empty(): continue
			cost[next] = total
			parent[next] = current
			var rank := total + estimate * H.hex_distance(h, tiles[target])
			if not queue.has(rank): queue[rank] = []
			queue[rank].append(next)
	return {"error":"没有可通行路线，请调整目标"}


# 按现有行动力、季节与境内/官道加成模拟换月，不预判随机事件。
static func _months(s: Dictionary, kind: String, u: Dictionary, path: Array, tiles: Dictionary) -> int:
	if kind == "colonists": return path.size() + (1 if u.movesLeft == 0 else 0)
	var months := 1
	var m := int(u.movesLeft)
	if kind == "scout":
		for id in path:
			var cost := H.get_scout_step_cost(tiles[id])
			if cost > m:
				months += 1
				m = u.mobility
			m -= cost
		return months
	var d := int(u.domesticMovesLeft)
	var r := int(u.roadMovesLeft)
	var army := u.duplicate()
	var forecast := s.duplicate()
	for id in path:
		var step := H.consume_step_budget(m, d, r, tiles[id], army, m >= army.mobility)
		if not step.ok:
			forecast.season = C.get_season_by_month((s.month + months - 1) % 12 + 1)
			months += 1
			army.mobility = M.stats(army, forecast, false).mobility
			var domestic: bool = H.is_domestic_hex(tiles[army.hexId]) and not army.isEmbarked and not M.is_pure_air_legion(army)
			d = C.DOMESTIC_MOVE_BONUS if domestic else 0
			r = C.ROAD_MOVE_BONUS if domestic else 0
			step = H.consume_step_budget(army.mobility, d, r, tiles[id], army, true)
		m = step.m
		d = step.d
		r = step.r
		army.hexId = id
	return months
