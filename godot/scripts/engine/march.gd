extends RefCounted

# 仅规划路线。预览不改变状态、不触发战斗，也不探测视野外的军队和封锁。
const C = preload("constants.gd")
const H = preload("hex_map.gd")
const M = preload("military.gd")
const TR = preload("territory.gd")
const W = preload("war.gd")
const Navy = preload("navy.gd")
const ControlSea = preload("sea_control.gd")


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
	u.erase("seaPlan")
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
		if kind == "legion" and not u.isEmbarked and not M.is_pure_air_legion(u): return "陆军须在港口登上同港舰队"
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


static func danger(s: Dictionary, here: Dictionary, tiles: Dictionary, visible: Dictionary = {}) -> String:
	for army: Dictionary in s.legions:
		if army.ownerId == "player" or army.has("fleetId") or army.size <= 0: continue
		if army.hexId == here.id: return "所在格出现外军"
		if H.hex_distance(tiles[army.hexId], here) != 1: continue
		if army.ownerId == "raiders" or C.lookup(s.factions, army.ownerId).get("atWarWithPlayer", false) or W.at_war(s, "player", army.ownerId):
			if visible.is_empty(): visible = H.compute_player_vision(s, tiles).visible
			if visible.has(army.hexId): return "邻格发现敌军"
	return ""


static func _cost(kind: String, u: Dictionary, h: Dictionary) -> int:
	if kind == "colonists": return TR.colony_loss(h)
	if kind == "scout": return H.get_scout_step_cost(h)
	return H.get_step_move_cost(h, u)


# 途经点依次为 via，与目的地各成一段，拼成一条不重复经过任何格子的路线。
# 后段避开已走的格子，前段也让开后面的途经点和目的地。
static func preview(s: Dictionary, kind: String, id: String, target: String, via: Array = [], ctx: Dictionary = {}) -> Dictionary:
	var u := unit(s, kind, id)
	if u.is_empty() or u.get("size", 1) <= 0: return {"error":"未找到可行军的队伍"}
	if u.has("fleetId"): return {"error":"军团已登船，请指挥承运舰队"}
	if u.get("restMonthsLeft", 0) > 0: return {"error":"斥候正在休整"}
	var tiles: Dictionary = TR.hex_index(s) if ctx.is_empty() else ctx.hexById
	var goals: Array = via + [target]
	for goal in goals:
		if not tiles.has(goal): return {"error":"目标地块不存在"}
	var start: String = u.hexId
	if start == target and via.is_empty(): return {"error":"已在目标格"}
	var visible: Dictionary = H.compute_player_vision(s, tiles).visible if ctx.is_empty() else ctx.vision.visible
	var risk := danger(s, tiles[start], tiles, visible)
	if not risk.is_empty(): return {"error":risk + "，请手动下令"}
	var used := {start:true}
	for goal in goals:
		if used.has(goal): return {"error":"%s已在路线上，不能重复经过" % _label(tiles[goal])}
		used[goal] = true
	var walker := u.duplicate()
	var path := []
	var from := start
	for i in goals.size():
		var goal: String = goals[i]
		var leg := "" if via.is_empty() else "第 %d 段（%s → %s）" % [i + 1, _label(tiles[from]), _label(tiles[goal])]
		var reason := blocked(s, kind, walker, tiles[goal], visible.has(goal))
		if not reason.is_empty() and kind == "legion" and tiles[goal].terrain == "ocean":
			reason += "。" + TR.port_hint(s, tiles[from], tiles)
		if not reason.is_empty(): return {"error":leg + reason}
		var part := _route(s, kind, walker, from, goal, tiles, visible, used)
		if part.is_empty():
			if not via.is_empty() and not _route(s, kind, walker, from, goal, tiles, visible, {}).is_empty():
				return {"error":leg + "只能重复经过路线上的格子，请调整途经点"}
			if kind == "colonists" and tiles[from].terrain != "ocean":
				return {"error":leg + "没有可通行路线。出海须经过己方有效港口。" + TR.port_hint(s, tiles[from], tiles)}
			return {"error":leg + "没有可通行路线，请调整目标"}
		for step in part: used[step] = true
		path.append_array(part)
		# 舰队在途经点登陆后，后续按陆军行进。
		if walker.get("isEmbarked", false) and tiles[goal].terrain != "ocean": walker.isEmbarked = false
		from = goal
	var people := 0
	var ports: Array[String] = []
	var sea_risk := ""
	if kind == "colonists":
		people = int(u.people)
		var prev: Dictionary = tiles[start]
		for step in path:
			var next: Dictionary = tiles[step]
			people -= TR.colony_loss(next)
			if prev.terrain != "ocean" and next.terrain == "ocean": ports.append(prev.name)
			prev = next
		if people < TR.SETTLE_MIN: return {"error":"预计剩余 %d 人，不足 %d 人建点，请缩短路线或分段手动返回" % [maxi(0, people), TR.SETTLE_MIN]}
		var threats := ControlSea.dangers(s, path, "player", {"hexById":tiles, "vision":{"visible":visible}})
		if not threats.danger.is_empty(): sea_risk = threats.risk + "，建议派战舰同格护航"
	var halts := stops(s, kind, u, path, tiles)
	var plan := {"path":path, "months":halts.back().months, "stops":halts, "people":people,
		"uncertain":path.any(func(step): return not visible.has(step))}
	if not ports.is_empty():
		plan.merge({"portName":"、".join(ports), "fare":TR.SEA_FARE * ports.size()})
	if not sea_risk.is_empty(): plan["seaRisk"] = sea_risk
	return plan


static func _label(h: Dictionary) -> String:
	return h.name if h.explored else "未探索地块"


# A* 以格距为下界，按整数代价分桶。殖民队优先减少伤亡，其余队伍按地形机动消耗规划。
# 不进入 avoid 中的格子（目标除外）；走不通时返回空数组。
static func _route(s: Dictionary, kind: String, u: Dictionary, start: String, target: String, tiles: Dictionary, visible: Dictionary, avoid: Dictionary) -> Array:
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
			while current != start:
				path.append(current)
				current = parent[current]
			path.reverse()
			return path
		visited[current] = true
		var here: Dictionary = tiles[current]
		for next in H.get_neighbor_ids(here.q, here.r):
			if visited.has(next) or not tiles.has(next) or (avoid.has(next) and next != target): continue
			var h: Dictionary = tiles[next]
			if kind == "colonists":
				if h.terrain == "ocean" and here.terrain != "ocean" and (not Navy.port(s, current, "player", tiles) or ControlSea.blocked(s, current)): continue
				if here.terrain == "ocean" and h.terrain != "ocean" and ControlSea.blocked(s, h.id): continue
			if fleet and h.terrain != "ocean" and next != target: continue
			var total := int(cost[current]) + _cost(kind, u, h)
			if cost.has(next) and cost[next] <= total: continue
			if not blocked(s, kind, u, h, visible.has(next)).is_empty(): continue
			cost[next] = total
			parent[next] = current
			var rank := total + estimate * H.hex_distance(h, tiles[target])
			if not queue.has(rank): queue[rank] = []
			queue[rank].append(next)
	return []


# 各月月末的预计位置 {hexId, months}，months 含当月，末项为终点。当月走不动时不列出发格。
# 按现有行动力、季节与境内/官道加成模拟换月，不预判随机事件。
static func stops(s: Dictionary, kind: String, u: Dictionary, path: Array, tiles: Dictionary) -> Array:
	var out := []
	if path.is_empty(): return out
	var months := 1
	var m := int(u.movesLeft)
	if kind == "colonists":
		if m == 0: months = 2
		for id in path:
			out.append({"hexId":id, "months":months})
			months += 1
		return out
	var at: String = u.hexId
	if kind == "scout":
		for id in path:
			var cost := H.get_scout_step_cost(tiles[id])
			if cost > m:
				if at != u.hexId: out.append({"hexId":at, "months":months})
				months += 1
				m = u.mobility
			m -= cost
			at = id
		out.append({"hexId":at, "months":months})
		return out
	var d := int(u.domesticMovesLeft)
	var r := int(u.roadMovesLeft)
	var army := u.duplicate()
	var forecast := s.duplicate()
	for id in path:
		var step := H.consume_step_budget(m, d, r, tiles[id], army, m >= army.mobility)
		if not step.ok:
			if at != u.hexId: out.append({"hexId":at, "months":months})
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
		if army.isEmbarked and tiles[id].terrain != "ocean":
			army.isEmbarked = false
			m = 0
			d = 0
			r = 0
		at = id
	out.append({"hexId":at, "months":months})
	return out


# 沿途陆地地形对军团战力的修正，沿用会战的兵种与种族系数。
# 按途经次序列出，未探明的格子只计数，不透露地形。
static func terrain_notes(s: Dictionary, army: Dictionary, path: Array, tiles: Dictionary, visible: Dictionary) -> Dictionary:
	var known := {}
	var unknown := 0
	for id in path:
		var h: Dictionary = tiles[id]
		if not h.explored and not visible.has(id):
			unknown += 1
		elif known.has(h.terrain):
			known[h.terrain].tiles += 1
		elif h.terrain != "ocean":
			var note := M.terrain_unit_summary(army.units, h.terrain)
			note.merge({"terrain":h.terrain, "tiles":1, "racePct":roundi((M.race_terrain_mult(str(s.race), h.terrain) - 1.0) * 100.0)})
			known[h.terrain] = note
	return {"known":known.values(), "unknown":unknown}
