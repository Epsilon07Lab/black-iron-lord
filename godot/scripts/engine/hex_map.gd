class_name HexMapEngine
extends RefCounted

const C = preload("constants.gd")
# 旧接口保留原值，实际尺寸以 C.WORLD_SIZE_DEFS 和存档为准。
const MAP_COLS: int = 30
const MAP_ROWS: int = 34
const BLANK_LAND_RATIO: float = 0.60

const NODE_WEIGHTS: Array = [
	["farmland", 22],
	["forest_grove", 22],
	["stone_quarry", 15],
	["iron_mine", 14],
	["silver_mine", 6],
	["mana_crystal", 5],
	["village", 5],
	["gold_mine", 3],
	["spice_estate", 2],
	["port", 2],
	["ancient_ruin", 2],
	["fortress", 1],
	["city", 1]
]

const COVER_TERRAINS: Array = ["forest", "mountain", "swamp"]
# Row-major order is also the tie breaker for retreat and pathfinding.
const OFFSETS = [[0,-1],[1,-1],[-1,0],[1,0],[-1,1],[0,1]]

static func hex_id(q: int, r: int) -> String:
	return "%d,%d" % [q,r]

static func hex_distance(a: Dictionary, b: Dictionary) -> int:
	var q = int(a.q) - int(b.q)
	var r = int(a.r) - int(b.r)
	return max(abs(q),abs(r),abs(q+r))

static func get_neighbor_ids(q: int, r: int) -> Array:
	var ids = []
	for pair in OFFSETS: ids.append(hex_id(q+pair[0],r+pair[1]))
	return ids

static func find_hex(hexes: Array, target_id: String) -> Variant:
	var h = C.lookup(hexes,target_id)
	return h if h else null

# 长路线和整片领土揭图时复用调用方的坐标索引，避免每走一格都扫描全图。
static func reveal(hexes: Array, center: Dictionary, radius: int = 2, index: Dictionary = {}) -> void:
	if index.is_empty() or radius > 32 or 1 + 3 * radius * (radius + 1) > hexes.size():
		for h: Dictionary in hexes:
			if hex_distance(h, center) <= radius:
				h.explored = true
		return
	for dq in range(-radius, radius + 1):
		for dr in range(maxi(-radius, -dq - radius), mini(radius, -dq + radius) + 1):
			var tile: Variant = index.get(hex_id(center.q + dq, center.r + dr))
			if tile != null:
				tile.explored = true


static func is_scout_legion(legion: Dictionary, state: Dictionary) -> bool:
	var cmd_id = legion.get("commanderId", null)
	if cmd_id != null and str(cmd_id) == "egg_char_suethekitten":
		var officer := C.lookup(state.get("roster", []), "egg_char_suethekitten")
		if not officer.is_empty() and int(officer.get("injuredMonthsLeft", 0)) == 0:
			return true
	var total := maxi(1, int(legion.get("size", 0)))
	var units: Dictionary = legion.get("units", {})
	# 没有骑兵的种族由空骑担任斥候
	var owner_id := str(legion.get("ownerId", "player"))
	var race := str(state.get("race", "")) if owner_id == "player" else str(C.lookup(state.get("factions", []), owner_id).get("race", ""))
	var eyes := int(units.get("griffin_rider" if C.race_lacks_unit(race, "cavalry") else "cavalry", 0))
	return int(legion.get("size", 0)) > 0 and eyes * 10 >= total * 3

static func index_hexes(hexes: Array) -> Dictionary:
	var index := {}
	for h in hexes:
		if h is Dictionary:
			index[str(h.get("id", ""))] = h
	return index

static func compute_player_vision(state: Dictionary, index: Dictionary = {}) -> Dictionary:
	var hexes: Array = state.get("hexes", [])
	var visible := {}
	var pierced := {}
	if state.get("observer", false):
		for h: Dictionary in hexes:
			visible[h.id] = true
		return {"visible": visible, "pierced": visible}
	var hex_by_id := index_hexes(hexes) if index.is_empty() else index

	var district_by_id := {}
	for d_var in state.get("districts", []):
		var d: Dictionary = d_var
		district_by_id[str(d.get("id", ""))] = d

	var friendly_owners := {}
	for f_var in state.get("factions", []):
		var f: Dictionary = f_var
		if bool(f.get("alive", false)) and (bool(f.get("hasAlliance", false)) or bool(f.get("isVassalOfPlayer", false))):
			friendly_owners[str(f.get("id", ""))] = true

	var sources: Array = []
	for h_var in hexes:
		var h: Dictionary = h_var
		var owner := str(h.get("ownerId", "")) if h.get("ownerId", null) != null else ""
		if owner == "player":
			var r := 1
			var pierce_r := 0
			var did = h.get("districtId", null)
			if did != null and district_by_id.has(str(did)):
				var d: Dictionary = district_by_id[str(did)]
				for b_var in d.get("buildings", []):
					var b: Dictionary = b_var
					var level := int(b.get("activeLevel", 0))
					if level <= 0: continue
					if b.type == "lighthouse" and h.get("occupierId") == null:
						sources.append({"hex":h, "radius":2 + level, "pierce":0, "water":true})
					elif b.type in ["city_wall", "arcane_spire", "manor_hall"]:
						r = 2
						pierce_r = 1
			if str(h.get("nodeType", "")) == "fortress":
				r = 2
				pierce_r = 1
			sources.append({"hex": h, "radius": r, "pierce": pierce_r})
		elif h.get("outpost") is Dictionary and h.outpost.has("colony"):
			sources.append({"hex":h, "radius":1, "pierce":1})
		elif friendly_owners.has(owner):
			sources.append({"hex": h, "radius": 1, "pierce": 1})

	for l_var in state.get("legions", []):
		var l: Dictionary = l_var
		if l.has("fleetId") or str(l.get("ownerId", "")) != "player" or int(l.get("size", 0)) <= 0:
			continue
		var lhex: Dictionary = hex_by_id.get(str(l.get("hexId", "")), {})
		if lhex.is_empty():
			continue
		var r := 1
		var pierce_r := 0
		var cmd_id = l.get("commanderId", null)
		var sue_active := false
		if cmd_id != null and str(cmd_id) == "egg_char_suethekitten":
			var officer := C.lookup(state.get("roster", []), "egg_char_suethekitten")
			sue_active = not officer.is_empty() and int(officer.get("injuredMonthsLeft", 0)) == 0
		if sue_active:
			r = 3
			pierce_r = 3
		elif is_scout_legion(l, state) or _has_air(l):
			r = 2
			pierce_r = 2
		elif bool(l.get("isEmbarked", false)):
			r = 2
			pierce_r = 1
		sources.append({"hex": lhex, "radius": r, "pierce": pierce_r})

	for route: Dictionary in state.get("seaRoutes", []):
		if route.ownerId == "player" and hex_by_id.has(route.hexId) and hex_by_id[route.hexId].terrain == "ocean":
			sources.append({"hex":hex_by_id[route.hexId], "radius":0, "pierce":0})
	for fleet: Dictionary in state.get("fleets", []):
		if fleet.ownerId != "player" or not hex_by_id.has(fleet.hexId): continue
		var radius := fleet_vision(fleet)
		sources.append({"hex":hex_by_id[fleet.hexId], "radius":radius, "pierce":radius - 1})
	if state.has("colonists"):
		sources.append({"hex":hex_by_id[state.colonists.hexId], "radius":1, "pierce":1})
	for sc_var in state.get("scouts", []):
		if not (sc_var is Dictionary):
			continue
		var sc: Dictionary = sc_var
		if int(sc.get("restMonthsLeft", 0)) > 0:
			continue
		var schex: Dictionary = hex_by_id.get(str(sc.get("hexId", "")), {})
		if schex.is_empty():
			continue
		var sr := maxi(1, int(sc.get("visionRadius", C.SCOUT_VISION_RADIUS)))
		sources.append({"hex": schex, "radius": sr, "pierce": sr})

	# 常规视野只覆盖 7/19/37 个轴坐标，不必将每个来源和全图逐一比较。
	# 同一坐标上的多个来源合并为两位标记：1 为可见，2 为可穿透遮蔽。
	var marks := {}
	for src: Dictionary in sources:
		var radius := int(src.radius)
		var pierce_radius := int(src.pierce)
		var outer := maxi(radius, pierce_radius)
		var center: Dictionary = src.hex
		var water_only: bool = src.get("water", false)
		if outer > 32 or 1 + 3 * outer * (outer + 1) > hexes.size():
			# 保存/模组可能给出非标准半径；回退到扫描一次地图以限制工作量。
			for h: Dictionary in hexes:
				if water_only and h.terrain != "ocean": continue
				var distance := hex_distance(h, center)
				var flags := (1 if distance <= radius else 0) | (2 if distance <= pierce_radius else 0)
				if flags:
					var hid := str(h.get("id", ""))
					marks[hid] = int(marks.get(hid, 0)) | flags
			continue
		var cq := int(center.q)
		var cr := int(center.r)
		for dq in range(-outer, outer + 1):
			var min_dr := maxi(-outer, -dq - outer)
			var max_dr := mini(outer, -dq + outer)
			for dr in range(min_dr, max_dr + 1):
				var hid := hex_id(cq + dq, cr + dr)
				if not hex_by_id.has(hid):
					continue
				if water_only and hex_by_id[hid].terrain != "ocean": continue
				var distance := maxi(absi(dq), maxi(absi(dr), absi(dq + dr)))
				var flags := (1 if distance <= radius else 0) | (2 if distance <= pierce_radius else 0)
				marks[hid] = int(marks.get(hid, 0)) | flags

	# 保留原有地图顺序与遮蔽判定，不改变确定性回放。
	for h: Dictionary in hexes:
		var hid := str(h.get("id", ""))
		var flags := int(marks.get(hid, 0))
		if flags & 2:
			pierced[hid] = true
		if flags & 1 and (flags & 2 or h.get("ownerId", null) == "player" or str(h.get("terrain", "")) not in COVER_TERRAINS):
			visible[hid] = true

	return {"visible": visible, "pierced": pierced}


static func fleet_vision(fleet: Dictionary) -> int:
	if fleet.ships.any(func(ship): return ship.type == "silvermoon"): return 4
	return 3 if fleet.ships.any(func(ship): return ship.type == "sloop") else 2


static func get_hex_visibility(hex: Dictionary, vision: Dictionary) -> String:
	var hid := str(hex.get("id", ""))
	if (vision.get("visible", {}) as Dictionary).has(hid):
		return "visible"
	if bool(hex.get("explored", false)):
		return "fog"
	return "unexplored"

# 仅在同一份游戏状态内复用。地图接收新状态时整体替换，不写入存档。
static func build_nav_context(state: Dictionary) -> Dictionary:
	var hex_by_id := index_hexes(state.get("hexes", []))
	var faction_by_id := {}
	for f_var in state.get("factions", []):
		if f_var is Dictionary:
			faction_by_id[str((f_var as Dictionary).get("id", ""))] = f_var
	var hostile_legion_hexes := {}
	for l_var in state.get("legions", []):
		if l_var is Dictionary:
			var ld: Dictionary = l_var
			if not ld.has("fleetId") and str(ld.get("ownerId", "")) != "player" and int(ld.get("size", 0)) > 0:
				hostile_legion_hexes[str(ld.get("hexId", ""))] = true
	return {
		"hexById": hex_by_id,
		"factionById": faction_by_id,
		"hostileHexes": hostile_legion_hexes,
		"vision": compute_player_vision(state, hex_by_id),
	}

static func _is_undeclared_faction_hex(hex: Dictionary, faction_by_id: Dictionary) -> bool:
	var owner_v: Variant = hex.get("ownerId", null)
	if owner_v == null:
		return false
	var owner_s := str(owner_v)
	if owner_s.is_empty() or owner_s == "player" or owner_s == "raiders":
		return false
	if owner_s.begins_with("caravan-"): return true
	if faction_by_id.has(owner_s):
		var fac: Dictionary = faction_by_id[owner_s]
		return not bool(fac.get("atWarWithPlayer", false))
	return false

static func _is_hostile_hex(hex: Dictionary, hostile_hexes: Dictionary) -> bool:
	var hid := str(hex.get("id", ""))
	if hostile_hexes.has(hid):
		return true
	var owner_v: Variant = hex.get("ownerId", null)
	if owner_v != null and str(owner_v) != "" and str(owner_v) != "player":
		return true
	return int(hex.get("garrisonPower", 0)) > 0

static func _has_air(legion: Dictionary) -> bool:
	var units: Dictionary = legion.get("units", {}) if legion.get("units", {}) is Dictionary else {}
	for k in C.AIR_UNIT_TYPES:
		if int(units.get(str(k), 0)) > 0:
			return true
	return false

static func _is_pure_air(legion: Dictionary) -> bool:
	var units: Dictionary = legion.get("units", {}) if legion.get("units", {}) is Dictionary else {}
	var total := 0
	var air_cnt := 0
	for k in C.UNIT_TYPES:
		var cnt := int(units.get(str(k), 0))
		total += cnt
		if C.AIR_UNIT_TYPES.has(k):
			air_cnt += cnt
	return total > 0 and air_cnt == total

static func is_domestic_hex(hex: Dictionary, owner_id: String = "player") -> bool:
	return not hex.is_empty() and str(hex.get("terrain", "")) != "ocean" and str(hex.get("ownerId", "")) == owner_id and hex.get("occupierId", null) == null

static func legion_total_moves_left(legion: Dictionary) -> int:
	return maxi(0, int(legion.get("movesLeft", 0))) + maxi(0, int(legion.get("domesticMovesLeft", 0))) + maxi(0, int(legion.get("roadMovesLeft", 0)))

static func get_step_move_cost(hex: Dictionary, legion: Dictionary = {}) -> int:
	if _is_pure_air(legion):
		return 1
	var t := str(hex.get("terrain", "plains"))
	if t == "ocean" and bool(legion.get("isEmbarked", false)):
		return 1
	var base_c := maxi(1, int(C.TERRAIN_MOVE_COSTS.get(t, 1)))
	if str(legion.get("ownerId", "")) == "player" and not bool(legion.get("isEmbarked", false)) and is_domestic_hex(hex, "player"):
		if bool(hex.get("hasRoad", false)):
			return 1
		return maxi(1, base_c - 1)
	return base_c

static func consume_step_budget(m: int, d: int, r: int, hex: Dictionary, legion: Dictionary, is_start_full: bool) -> Dictionary:
	var is_dom := str(legion.get("ownerId", "")) == "player" and not _is_pure_air(legion) and not bool(legion.get("isEmbarked", false)) and str(hex.get("terrain", "")) != "ocean" and is_domestic_hex(hex, "player")
	var is_road := is_dom and bool(hex.get("hasRoad", false))
	var cost := get_step_move_cost(hex, legion)
	var mob := maxi(1, int(legion.get("mobility", 1)))
	var avail := (m + d + r) if is_road else ((m + d) if is_dom else m)
	if avail < cost:
		if is_start_full and m >= mob and m > 0:
			return {"ok": true, "m": 0, "d": d if is_dom else 0, "r": r if is_dom else 0, "cost": cost}
		return {"ok": false, "m": m, "d": d, "r": r, "cost": cost}
	var rem := cost
	var use_m := mini(m, rem)
	m -= use_m
	rem -= use_m
	if is_road and rem > 0:
		var use_r := mini(r, rem)
		r -= use_r
		rem -= use_r
	if is_dom and rem > 0:
		var use_d := mini(d, rem)
		d -= use_d
		rem -= use_d
	if not is_dom:
		d = 0
		r = 0
	return {"ok": true, "m": m, "d": d, "r": r, "cost": cost}

static func can_legion_enter_step(legion: Dictionary, hex: Dictionary) -> bool:
	var cur_m := maxi(0, int(legion.get("movesLeft", 0)))
	var cur_d := maxi(0, int(legion.get("domesticMovesLeft", 0)))
	var cur_r := maxi(0, int(legion.get("roadMovesLeft", 0)))
	if cur_m + cur_d + cur_r <= 0:
		return false
	var mob := maxi(1, int(legion.get("mobility", 1)))
	var res := consume_step_budget(cur_m, cur_d, cur_r, hex, legion, cur_m >= mob)
	return bool(res.ok)


static func can_scout_enter_hex(state: Dictionary, hex: Dictionary) -> bool:
	if hex.is_empty() or str(hex.get("terrain", "")) == "ocean":
		return false
	var owner_v: Variant = hex.get("ownerId", null)
	if owner_v == null:
		return true
	var owner_s := str(owner_v)
	if owner_s.is_empty() or owner_s == "player" or owner_s == "raiders":
		return true
	if owner_s.begins_with("caravan-"): return true
	var fac := C.lookup(state.get("factions", []), owner_s)
	if fac.is_empty() or not bool(fac.get("alive", false)) or bool(fac.get("atWarWithPlayer", false)):
		return false
	return bool(fac.get("hasScoutTransit", false)) or bool(fac.get("hasAlliance", false)) or bool(fac.get("isVassalOfPlayer", false))


static func get_scout_step_cost(hex: Dictionary) -> int:
	return 2 if str(hex.get("terrain", "")) == "mountain" else 1


# 高亮、悬停与执行共用同一条最短路径。沿用邻格顺序和同分时先到先得的规则。
static func _scout_search(state: Dictionary, hex_by_id: Dictionary, start_id: String, limit: int, target: String = "") -> Dictionary:
	if not hex_by_id.has(start_id) or limit == 0:
		return {"costs":{}, "parent":{}}
	var best_cost := {start_id: 0}
	var parent := {}
	var costs := {}
	var open_list: Array = [start_id]
	while not open_list.is_empty():
		var best_idx := 0
		var best_val := int(best_cost[open_list[0]])
		for i in range(1, open_list.size()):
			var v := int(best_cost[open_list[i]])
			if v < best_val:
				best_val = v
				best_idx = i
		var cur_id := str(open_list[best_idx])
		open_list.remove_at(best_idx)
		if costs.has(cur_id):
			continue
		costs[cur_id] = best_cost[cur_id]
		var cur_h: Dictionary = hex_by_id[cur_id]
		var cur_c := int(best_cost[cur_id])
		if cur_id == target:
			break
		for nb_id_v in get_neighbor_ids(int(cur_h.get("q", 0)), int(cur_h.get("r", 0))):
			var nb_id := str(nb_id_v)
			if costs.has(nb_id) or not hex_by_id.has(nb_id):
				continue
			var nb_h: Dictionary = hex_by_id[nb_id]
			if not can_scout_enter_hex(state, nb_h):
				continue
			var next_c := cur_c + get_scout_step_cost(nb_h)
			if limit >= 0 and next_c > limit:
				continue
			if not best_cost.has(nb_id) or next_c < int(best_cost[nb_id]):
				best_cost[nb_id] = next_c
				parent[nb_id] = cur_id
				if not open_list.has(nb_id):
					open_list.append(nb_id)
	costs.erase(start_id)
	return {"costs":costs, "parent":parent}


static func scout_routes(state: Dictionary, scout: Dictionary, index: Dictionary) -> Dictionary:
	var moves := 0 if int(scout.get("restMonthsLeft", 0)) > 0 else maxi(0, int(scout.get("movesLeft", 0)))
	return _scout_search(state, index, str(scout.get("hexId", "")), moves)


static func scout_path(routes: Dictionary, target: String) -> Array:
	var path := []
	var parent: Dictionary = routes.parent
	while parent.has(target):
		path.append(target)
		target = parent[target]
	path.reverse()
	return path


static func compute_scout_reachable(state: Dictionary, scout: Dictionary) -> Dictionary:
	return scout_routes(state, scout, index_hexes(state.hexes)).costs


# 独立查询可跨月，不受本月剩余机动限制。
static func find_scout_path(state: Dictionary, scout: Dictionary, target_hex_id: String) -> Array:
	var start_id := str(scout.get("hexId", ""))
	if start_id.is_empty() or target_hex_id.is_empty() or start_id == target_hex_id:
		return []
	var tiles := index_hexes(state.hexes)
	if not tiles.has(target_hex_id) or not can_scout_enter_hex(state, tiles[target_hex_id]):
		return []
	return scout_path(_scout_search(state, tiles, start_id, -1, target_hex_id), target_hex_id)


static func find_march_path(state: Dictionary, legion: Dictionary, target_hex_id: String, ctx: Dictionary = {}) -> Array:
	if legion.has("fleetId"): return []
	var start_id := str(legion.get("hexId", ""))
	if start_id.is_empty() or target_hex_id.is_empty() or start_id == target_hex_id:
		return []
	if ctx.is_empty(): ctx = build_nav_context(state)
	var hex_by_id: Dictionary = ctx.hexById
	var faction_by_id: Dictionary = ctx.factionById
	var hostile_hexes: Dictionary = ctx.hostileHexes
	var visible: Dictionary = ctx.vision.visible
	if not hex_by_id.has(start_id) or not hex_by_id.has(target_hex_id):
		return []
	var target_h: Dictionary = hex_by_id[target_hex_id]
	var embarked := bool(legion.get("isEmbarked", false))
	var pure_air := _is_pure_air(legion)
	var can_ocean := embarked or pure_air
	if not can_ocean and str(target_h.get("terrain", "")) == "ocean":
		return []
	if _is_undeclared_faction_hex(target_h, faction_by_id):
		return []

	var parent := {start_id: ""}
	var best_cost := {start_id: 0}
	var closed := {}
	var open_list: Array = [start_id]
	var found := false
	while not open_list.is_empty():
		var best_idx := 0
		var best_val := int(best_cost.get(str(open_list[0]), 999999))
		for i in range(1, open_list.size()):
			var cid := str(open_list[i])
			var cval := int(best_cost.get(cid, 999999))
			if cval < best_val:
				best_val = cval
				best_idx = i
		var cur_id := str(open_list[best_idx])
		open_list.remove_at(best_idx)
		if closed.has(cur_id):
			continue
		closed[cur_id] = true
		if cur_id == target_hex_id:
			found = true
			break
		var cur_h: Dictionary = hex_by_id[cur_id]
		var cur_is_land := str(cur_h.get("terrain", "")) != "ocean"
		if embarked and not pure_air and cur_id != start_id and cur_is_land:
			continue
		for nb_id_var in get_neighbor_ids(int(cur_h.get("q", 0)), int(cur_h.get("r", 0))):
			var nb_id := str(nb_id_var)
			if closed.has(nb_id) or not hex_by_id.has(nb_id):
				continue
			var nb: Dictionary = hex_by_id[nb_id]
			var is_ocean := str(nb.get("terrain", "")) == "ocean"
			if nb_id != target_hex_id:
				if pure_air:
					if not is_ocean:
						if _is_undeclared_faction_hex(nb, faction_by_id):
							continue
						if visible.has(nb_id) and _is_hostile_hex(nb, hostile_hexes):
							continue
				elif embarked:
					if not is_ocean:
						continue
				else:
					if is_ocean:
						continue
					if _is_undeclared_faction_hex(nb, faction_by_id):
						continue
					if visible.has(nb_id) and _is_hostile_hex(nb, hostile_hexes):
						continue
			else:
				if not can_ocean and is_ocean:
					continue
				if _is_undeclared_faction_hex(nb, faction_by_id):
					continue
			var step_cost := get_step_move_cost(nb, legion)
			var next_cost := best_val + step_cost
			if not best_cost.has(nb_id) or next_cost < int(best_cost[nb_id]):
				best_cost[nb_id] = next_cost
				parent[nb_id] = cur_id
				open_list.append(nb_id)
	if not found:
		return []
	var path: Array = []
	var trace := target_hex_id
	while trace != start_id and not trace.is_empty():
		path.push_front(trace)
		trace = str(parent.get(trace, ""))
	return path

static func compute_reachable_hexes(state: Dictionary, legion: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	var move_ids := {}
	var attack_ids := {}
	if legion.is_empty() or legion.has("fleetId") or int(legion.get("size", 0)) <= 0 or legion_total_moves_left(legion) <= 0:
		return {"move": move_ids, "attack": attack_ids}
	var start_id := str(legion.get("hexId", ""))
	var start_m := maxi(0, int(legion.get("movesLeft", 0)))
	var start_d := maxi(0, int(legion.get("domesticMovesLeft", 0)))
	var start_r := maxi(0, int(legion.get("roadMovesLeft", 0)))
	var mob := maxi(1, int(legion.get("mobility", 1)))
	var embarked := bool(legion.get("isEmbarked", false))
	var pure_air := _is_pure_air(legion)
	var can_ocean := embarked or pure_air
	if ctx.is_empty(): ctx = build_nav_context(state)
	var hex_by_id: Dictionary = ctx.hexById
	var faction_by_id: Dictionary = ctx.factionById
	var hostile_hexes: Dictionary = ctx.hostileHexes
	if not hex_by_id.has(start_id):
		return {"move": move_ids, "attack": attack_ids}

	var start_score := start_m * 100 + start_d * 10 + start_r
	var best_state := {start_id: {"m": start_m, "d": start_d, "r": start_r, "score": start_score, "spent": 0}}
	var closed := {}
	var open_list: Array = [start_id]
	while not open_list.is_empty():
		var best_idx := 0
		var best_score := int((best_state[open_list[0]] as Dictionary).score)
		for i in range(1, open_list.size()):
			var cid := str(open_list[i])
			var sc := int((best_state[cid] as Dictionary).score)
			if sc > best_score:
				best_score = sc
				best_idx = i
		var cur_id := str(open_list[best_idx])
		open_list.remove_at(best_idx)
		if closed.has(cur_id):
			continue
		closed[cur_id] = true
		var cur_st: Dictionary = best_state[cur_id]
		var cur_m := int(cur_st.m)
		var cur_d := int(cur_st.d)
		var cur_r := int(cur_st.r)
		var cur_spent := int(cur_st.spent)
		if cur_m + cur_d + cur_r <= 0:
			continue
		var cur_h: Dictionary = hex_by_id[cur_id]
		var cur_is_land := str(cur_h.get("terrain", "")) != "ocean"
		if embarked and not pure_air and cur_id != start_id and cur_is_land:
			continue
		for nb_id_var in get_neighbor_ids(int(cur_h.get("q", 0)), int(cur_h.get("r", 0))):
			var nb_id := str(nb_id_var)
			if not hex_by_id.has(nb_id):
				continue
			var nb: Dictionary = hex_by_id[nb_id]
			var nb_ocean := str(nb.get("terrain", "")) == "ocean"
			if nb_ocean:
				if not can_ocean or cur_m < 1:
					continue
				var nm := cur_m - 1
				var n_score := nm * 100
				var n_spent := cur_spent + 1
				if not best_state.has(nb_id) or n_score > int((best_state[nb_id] as Dictionary).score):
					best_state[nb_id] = {"m": nm, "d": 0, "r": 0, "score": n_score, "spent": n_spent}
					move_ids[nb_id] = n_spent
					if not open_list.has(nb_id):
						open_list.append(nb_id)
			else:
				if _is_undeclared_faction_hex(nb, faction_by_id):
					continue
				var is_start_full := (cur_id == start_id and cur_m >= mob)
				var bud := consume_step_budget(cur_m, cur_d, cur_r, nb, legion, is_start_full)
				if not bool(bud.ok):
					continue
				var nm := int(bud.m)
				var nd := int(bud.d)
				var nr := int(bud.r)
				var step_spent := (cur_m - nm) + (cur_d - nd) + (cur_r - nr)
				if step_spent <= 0:
					step_spent = 1
				var n_spent := cur_spent + step_spent
				var n_score := nm * 100 + nd * 10 + nr
				# 不可见时按探路处理，避免通过高亮颜色或后续可达范围反推伏兵。
				if ctx.vision.visible.has(nb_id) and _is_hostile_hex(nb, hostile_hexes):
					if not attack_ids.has(nb_id) or n_spent < int(attack_ids[nb_id]):
						attack_ids[nb_id] = n_spent
				else:
					var can_force_first := (is_start_full and get_step_move_cost(nb, legion) > cur_m + (cur_d if is_domestic_hex(nb, "player") else 0) + (cur_r if (is_domestic_hex(nb, "player") and bool(nb.get("hasRoad", false))) else 0))
					if not best_state.has(nb_id) or n_score > int((best_state[nb_id] as Dictionary).score):
						best_state[nb_id] = {"m": nm, "d": nd, "r": nr, "score": n_score, "spent": n_spent}
						move_ids[nb_id] = n_spent
						if (pure_air or not embarked) and not can_force_first:
							if not open_list.has(nb_id):
								open_list.append(nb_id)
	return {"move": move_ids, "attack": attack_ids}

static func is_coastal_hex(hex: Dictionary, hexes_or_index) -> bool:
	if hex.is_empty() or str(hex.get("terrain", "ocean")) == "ocean":
		return false
	var q := int(hex.get("q", 0))
	var r := int(hex.get("r", 0))
	var by_id: Dictionary = {}
	if hexes_or_index is Dictionary:
		by_id = hexes_or_index
	elif hexes_or_index is Array:
		for h_var in hexes_or_index:
			if h_var is Dictionary:
				by_id[str((h_var as Dictionary).get("id", ""))] = h_var
	for nb_id_var in get_neighbor_ids(q, r):
		var nb_var: Variant = by_id.get(str(nb_id_var), null)
		if nb_var is Dictionary and str((nb_var as Dictionary).get("terrain", "")) == "ocean":
			return true
	return false

static func has_sea_route(hexes: Array, from_hex_id: String, to_hex_id: String) -> bool:
	var by_id := {}
	for h_var in hexes:
		if h_var is Dictionary:
			by_id[str((h_var as Dictionary).get("id", ""))] = h_var
	var from_h: Variant = by_id.get(from_hex_id, null)
	var to_h: Variant = by_id.get(to_hex_id, null)
	if not (from_h is Dictionary) or not (to_h is Dictionary):
		return false
	var target_oceans := {}
	for nb_id_var in get_neighbor_ids(int((to_h as Dictionary).get("q", 0)), int((to_h as Dictionary).get("r", 0))):
		var nb_id := str(nb_id_var)
		var nb: Variant = by_id.get(nb_id, null)
		if nb is Dictionary and str((nb as Dictionary).get("terrain", "")) == "ocean":
			target_oceans[nb_id] = true
	if target_oceans.is_empty():
		return false
	var queue: Array = []
	var visited := {}
	for nb_id_var in get_neighbor_ids(int((from_h as Dictionary).get("q", 0)), int((from_h as Dictionary).get("r", 0))):
		var nb_id := str(nb_id_var)
		var nb: Variant = by_id.get(nb_id, null)
		if nb is Dictionary and str((nb as Dictionary).get("terrain", "")) == "ocean":
			if target_oceans.has(nb_id):
				return true
			visited[nb_id] = true
			queue.append(nb)
	var idx := 0
	while idx < queue.size():
		var cur: Dictionary = queue[idx]
		idx += 1
		for nb_id_var in get_neighbor_ids(int(cur.get("q", 0)), int(cur.get("r", 0))):
			var nb_id := str(nb_id_var)
			if visited.has(nb_id):
				continue
			var nb: Variant = by_id.get(nb_id, null)
			if nb is Dictionary and str((nb as Dictionary).get("terrain", "")) == "ocean":
				if target_oceans.has(nb_id):
					return true
				visited[nb_id] = true
				queue.append(nb)
	return false

static func _hash2(ix: int, iy: int, seed_val: int) -> float:
	var h: int = (ix * 374761393 + iy * 668265263 + seed_val * 1442695041) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	h = (h ^ (h >> 16)) & 0x7FFFFFFF
	return float(h & 0xFFFF) / 65535.0

static func _vnoise(x: float, y: float, seed_val: int) -> float:
	var ix := int(floor(x))
	var iy := int(floor(y))
	var fx := x - float(ix)
	var fy := y - float(iy)
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uy := fy * fy * (3.0 - 2.0 * fy)
	var a := _hash2(ix, iy, seed_val)
	var b := _hash2(ix + 1, iy, seed_val)
	var c := _hash2(ix, iy + 1, seed_val)
	var d := _hash2(ix + 1, iy + 1, seed_val)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)

static func _fbm(x: float, y: float, seed_val: int) -> float:
	return _vnoise(x, y, seed_val) * 0.65 + _vnoise(x * 2.1 + 13.7, y * 2.1 + 7.3, seed_val + 101) * 0.35

static func _blank_terrain(zone: String, r: int, rows: int, random: Dictionary) -> String:
	var roll_v := C.roll(random)
	if r <= 1 or r >= rows - 2:
		if roll_v < 0.55: return "tundra"
		if roll_v < 0.80: return "hills"
		return "mountain"
	if zone == "south_continent" and float(r) / float(maxi(1, rows)) >= 0.67:
		if roll_v < 0.22: return "desert"
		if roll_v < 0.42: return "plains"
		if roll_v < 0.54: return "farmland"
		if roll_v < 0.66: return "basin"
		if roll_v < 0.82: return "hills"
		if roll_v < 0.92: return "forest"
		return "mountain"
	if zone == "central_isthmus":
		if roll_v < 0.24: return "swamp"
		if roll_v < 0.48: return "hills"
		if roll_v < 0.66: return "basin"
		if roll_v < 0.84: return "forest"
		return "plains"
	if roll_v < 0.22: return "plains"
	if roll_v < 0.34: return "farmland"
	if roll_v < 0.46: return "basin"
	if roll_v < 0.64: return "forest"
	if roll_v < 0.80: return "hills"
	if roll_v < 0.90: return "mountain"
	if roll_v < 0.96: return "swamp"
	return "desert"

static func _organic_terrain(x: int, r: int, cols: int, rows: int, zone: String, elev_seed: int, moist_seed: int) -> String:
	if r <= 1 or r >= rows - 2:
		var m_pol := _fbm(float(x) * 0.22, float(r) * 0.22, moist_seed)
		if m_pol > 0.66: return "mountain"
		if m_pol > 0.45: return "hills"
		return "tundra"
	var lat := float(r) / float(maxi(1, rows - 1))
	var elev := _fbm(float(x) * 0.16, float(r) * 0.16, elev_seed)
	var moist := _fbm(float(x) * 0.15 + 31.0, float(r) * 0.15 + 17.0, moist_seed)
	if elev > 0.74:
		return "mountain"
	if elev > 0.59:
		return "hills"
	if zone == "central_isthmus" and moist > 0.55:
		return "swamp"
	if lat > 0.68 and moist < 0.38:
		return "desert"
	if moist > 0.67:
		return "swamp" if elev < 0.38 else "forest"
	if moist > 0.50:
		return "forest" if elev > 0.44 else "basin"
	if moist > 0.34:
		return "farmland" if elev < 0.42 else "plains"
	return "plains"

static func _blank_name(terrain: String, x: int, r: int) -> String:
	var prefix := "荒原"
	match terrain:
		"farmland": prefix = "沃野"
		"basin": prefix = "盆谷"
		"urban": prefix = "旧镇"
		"forest": prefix = "野林"
		"hills": prefix = "荒岭"
		"mountain": prefix = "峻山"
		"swamp": prefix = "泽地"
		"desert": prefix = "沙丘"
		"tundra": prefix = "冻野"
	return "%s·%d-%d" % [prefix, x + 1, r + 1]

# —— 地名：按所属或最近势力的种族取前缀，按地形与节点取后缀 ——
# 只用坐标哈希，不消耗 rngState，同一种子的其余生成结果保持不变。
const PLACE_NAME_RADIUS := 6
const PLACE_PREFIXES: Dictionary = {
	"human": ["白", "黑", "橡", "鹰", "石", "银", "麦", "柳", "狮", "红", "青", "长", "高", "旧", "晨", "铜"],
	"elf": ["月", "星", "露", "翠", "雾", "灵", "萤", "苇", "霜叶", "银叶", "风语", "白桦", "青藤", "晨歌"],
	"giant": ["霜", "雷", "熊", "岩", "狼", "铁", "风", "雪", "巨", "寒", "鹿", "碎石"],
	"undead": ["骸", "幽", "腐", "夜", "灰", "冥", "鸦", "寂", "枯", "墓", "残", "哀"],
	"vampire": ["血", "绯", "暮", "蝠", "猩", "赤", "玄", "蔷薇", "夜蔷", "残月"],
	"goblin": ["沙", "铜", "锈", "蝎", "焰", "烟", "盐", "火", "齿轮", "金秤"],
}
const PLACE_SUFFIXES: Dictionary = {
	"plains": ["原", "野", "坪"],
	"farmland": ["田", "垄", "畴"],
	"forest": ["林", "森", "木"],
	"hills": ["岭", "丘", "坡"],
	"mountain": ["峰", "山", "岳"],
	"basin": ["谷", "川", "湾"],
	"swamp": ["泽", "沼", "洼"],
	"desert": ["漠", "碛", "沙"],
	"tundra": ["冻原", "雪原", "冰野"],
	"urban": ["镇", "邑", "集"],
}
const NODE_PLACE_SUFFIX: Dictionary = {
	"village": "村", "city": "城", "port": "港", "fortress": "堡",
	"iron_mine": "铁矿", "gold_mine": "金矿", "silver_mine": "银矿", "stone_quarry": "石场",
	"mana_crystal": "晶窟", "spice_estate": "香园", "ancient_ruin": "遗迹",
	"forest_grove": "林场", "farmland": "农庄",
}
const PLACE_QUALIFIERS: Array = ["北", "南", "东", "西", "上", "下", "新"]

static func _pick_name_part(parts: Array, x: int, r: int, seed_val: int) -> String:
	return str(parts[floori(_hash2(x, r, seed_val) * float(parts.size())) % parts.size()])

static func _compose_place_name(race: String, terrain: String, node_type: String, x: int, r: int, seed_val: int) -> String:
	var prefixes: Array = PLACE_PREFIXES.get(race, PLACE_PREFIXES["human"])
	var suffixes: Array = PLACE_SUFFIXES.get(terrain, PLACE_SUFFIXES["plains"])
	var prefix := _pick_name_part(prefixes, x, r, seed_val)
	var suffix := _pick_name_part(suffixes, x, r, seed_val + 31)
	# 避免「沙沙」「雪雪原」这类前后同字。
	if prefix.right(1) == suffix.left(1):
		suffix = str(suffixes[(suffixes.find(suffix) + 1) % suffixes.size()])
	return prefix + suffix + str(NODE_PLACE_SUFFIX.get(node_type, ""))

static func _assign_place_names(tiles: Array, by_id: Dictionary, coord_of: Dictionary, capitals: Dictionary, seats: Array, start: Dictionary, player_race: String, seed_val: int) -> void:
	var anchors: Array = [{"hex": start, "race": player_race}]
	var race_of_owner := {"player": player_race}
	for seat in seats:
		var fid := str(seat[0])
		race_of_owner[fid] = str(seat[4])
		if capitals.has(fid) and by_id.has(str(capitals[fid])):
			anchors.append({"hex": by_id[str(capitals[fid])], "race": str(seat[4])})
	var used := {}
	for h_var in tiles:
		used[str((h_var as Dictionary).get("name", ""))] = true
	for h_var in tiles:
		var h: Dictionary = h_var
		# 只替换生成器留下的「类型·坐标」占位名，保留庄园、首府和保底地点的专名。
		if str(h.terrain) == "ocean" or not str(h.name).contains("·"):
			continue
		var race := "human"
		var owner: Variant = h.get("ownerId", null)
		if owner != null and race_of_owner.has(str(owner)):
			race = str(race_of_owner[str(owner)])
		else:
			var best := PLACE_NAME_RADIUS + 1
			for a in anchors:
				var d := hex_distance(h, a.hex)
				if d < best:
					best = d
					race = str(a.race)
		var xy: Vector2i = coord_of[str(h.id)]
		var label := ""
		for attempt in range(6):
			label = _compose_place_name(race, str(h.terrain), str(h.nodeType), xy.x, xy.y, seed_val + attempt * 7919)
			if not used.has(label):
				break
			label = _pick_name_part(PLACE_QUALIFIERS, xy.x, xy.y, seed_val + attempt * 104729) + label
			if not used.has(label):
				break
		if used.has(label):
			label += str(xy.x + 1)
		used[label] = true
		h.name = label

static func _pick_weighted_node(random: Dictionary) -> String:
	var total := 0
	for pair in NODE_WEIGHTS:
		total += int(pair[1])
	var target := C.roll(random) * float(total)
	var acc := 0.0
	for pair in NODE_WEIGHTS:
		acc += float(pair[1])
		if target < acc:
			return str(pair[0])
	return "farmland"

static func _terrain(kind: String, r: int, rows: int) -> String:
	if r <= 0 or r >= rows - 2: return "tundra"
	match kind:
		"farmland": return "farmland"
		"city": return "urban"
		"forest_grove": return "forest"
		"stone_quarry","iron_mine": return "mountain"
		"silver_mine","gold_mine","fortress": return "hills"
		"ancient_ruin": return "desert"
		"mana_crystal": return "swamp"
	return "plains"

static func _place_hex(h: Dictionary, kind: String, label: String, r: int, rows: int, owner = null, power: int = -1) -> Dictionary:
	h.nodeType = kind
	h.name = label
	h.ownerId = owner
	h.garrisonPower = C.NODE_YIELDS[kind].baseGarrison if power < 0 else power
	h.terrain = _terrain(kind, r, rows)
	return h

static func _place_blank_hex(h: Dictionary, x: int, r: int, terrain: String) -> Dictionary:
	h.nodeType = "none"
	h.name = _blank_name(terrain, x, r)
	h.ownerId = null
	h.garrisonPower = 0
	h.terrain = terrain
	return h

static func _seed_faction_territories(tiles: Array, capitals: Dictionary, seats: Array, player_start: Dictionary) -> void:
	var by_id := {}
	for h_var in tiles:
		var h: Dictionary = h_var
		by_id[str(h.id)] = h
	var tier_targets := {"empire": 9, "kingdom": 5, "duchy": 3, "lord": 2, "tribe": 2}
	for seat in seats:
		var fid := str(seat[0])
		var tier := str(seat[5])
		var cap_id := str(capitals.get(fid, ""))
		var cap_h: Variant = by_id.get(cap_id, null)
		if not (cap_h is Dictionary):
			continue
		var target_cnt := int(tier_targets.get(tier, 2))
		var owned_list: Array = [cap_h]
		var queue: Array = [cap_h]
		var seen := {cap_id: true}
		var idx := 0
		while idx < queue.size() and owned_list.size() < target_cnt:
			var cur: Dictionary = queue[idx]
			idx += 1
			for nb_id_var in get_neighbor_ids(int(cur.q), int(cur.r)):
				var nb_id := str(nb_id_var)
				if seen.has(nb_id):
					continue
				seen[nb_id] = true
				var nb: Variant = by_id.get(nb_id, null)
				if not (nb is Dictionary):
					continue
				var nbh: Dictionary = nb
				if str(nbh.terrain) == "ocean" or nbh.ownerId != null:
					continue
				if not player_start.is_empty() and hex_distance(nbh, player_start) < 4:
					continue
				nbh.ownerId = fid
				owned_list.append(nbh)
				queue.append(nbh)
				if owned_list.size() >= target_cnt:
					break
		if tier == "empire":
			var has_fort := false
			var has_port := false
			for i in range(1, owned_list.size()):
				var oh: Dictionary = owned_list[i]
				if not has_port and is_coastal_hex(oh, by_id):
					oh.nodeType = "port"
					oh.name = str(seat[2]) + "商港"
					oh.garrisonPower = C.NODE_YIELDS["port"].baseGarrison
					has_port = true
				elif not has_fort:
					oh.nodeType = "fortress"
					oh.name = str(seat[2]) + "要塞"
					oh.garrisonPower = C.NODE_YIELDS["fortress"].baseGarrison
					oh.terrain = "hills"
					has_fort = true

static func _shuffled_copy(items: Array, random: Dictionary) -> Array:
	var arr := items.duplicate()
	for i in range(arr.size() - 1, 0, -1):
		var j := floori(C.roll(random) * float(i + 1))
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
	return arr

static func _pick_separated_hex(
	candidates: Array,
	player_start: Dictionary,
	placed_specials: Array,
	min_d: int,
	max_d: int,
	random: Dictionary
) -> Variant:
	var pool: Array = []
	for h_var in candidates:
		var h: Dictionary = h_var
		var d := hex_distance(h, player_start)
		if d < min_d or d > max_d:
			continue
		var ok := true
		for p_var in placed_specials:
			if hex_distance(h, p_var as Dictionary) < 2:
				ok = false
				break
		if ok:
			pool.append(h)
	if pool.is_empty():
		return null
	return pool[floori(C.roll(random) * float(pool.size()))]

static func generate_world_hexes(race: String, manor_name: String, world_size: String = "medium") -> Dictionary:
	return generate_seeded(race, manor_name, {"rngState": 42}, world_size)

# 选取地理集中的一组产地。单独使用开局种子，不推进月结和战斗的随机序列。
static func seed_deposits(tiles: Array, seed_value: int) -> void:
	var rng := {"rngState":seed_value}
	var pools := {"coal":[], "horses":[], "mithril":[]}
	for h: Dictionary in tiles:
		match h.nodeType:
			"stone_quarry", "silver_mine": pools.coal.append(h)
			"farmland", "village":
				if h.nodeType == "farmland" or h.ownerId != "player": pools.horses.append(h)
			"gold_mine", "ancient_ruin": pools.mithril.append(h)
	for resource in pools:
		var pool: Array = pools[resource]
		if pool.is_empty(): continue
		var anchor: Dictionary = pool[floori(C.roll(rng) * pool.size())]
		pool.sort_custom(func(a, b): return hex_distance(a, anchor) < hex_distance(b, anchor))
		var amount := ceili(tiles.size() / (950.0 if resource == "mithril" else 125.0))
		for i in mini(amount, pool.size()):
			pool[i]["deposit"] = resource

static func strategic_resource(h: Dictionary) -> String:
	match h.get("nodeType"):
		"iron_mine": return "ironOre"
		"mana_crystal": return "manaCrystal"
	return str(h.get("deposit", ""))

static func site_multiplier(h: Dictionary, building_type: String) -> float:
	match str(h.get("nodeType", "")):
		"farmland":
			if building_type == "farm": return 1.15
		"forest_grove":
			if building_type == "lumber_camp": return 1.30
		"iron_mine":
			if building_type == "iron_mine": return 1.40
		"stone_quarry":
			if building_type == "quarry": return 1.40
	return 1.0

static func generate_seeded(race, manor_name, random, world_size: String = "medium", ai_faction_cap: int = 0) -> Dictionary:
	var deposit_seed := int(random.rngState)
	var size_def: Dictionary = C.WORLD_SIZE_DEFS.get(world_size, C.WORLD_SIZE_DEFS["medium"])
	var radius := int(size_def.radius)
	var cols := 2 * radius + 1
	var rows := cols
	var target_factions := int(size_def.get("factions", 8))
	if ai_faction_cap > 0:
		target_factions = clampi(ai_faction_cap, 3, target_factions)
	var target_islands := int(size_def.get("islands", 2))

	var tiles: Array = []
	var by_id := {}
	var coord_of := {}
	for r in range(-radius, radius + 1):
		for q in range(maxi(-radius, -r - radius), mini(radius, -r + radius) + 1):
			var hid := hex_id(q, r)
			var h := {
				"id": hid, "q": q, "r": r, "zone": "ocean", "nodeType": "none",
				"name": "外海", "terrain": "ocean", "ownerId": null,
				"explored": false, "garrisonPower": 0, "districtId": null
			}
			tiles.append(h)
			by_id[hid] = h
			coord_of[hid] = Vector2i(q + (r >> 1) + radius, r + radius)

	# 1. 随机大陆轮廓（纯确定性平滑噪声 + 随机大陆中心）
	var elev_seed := floori(C.roll(random) * 1000000.0) + 17
	var moist_seed := floori(C.roll(random) * 1000000.0) + 53
	var lobe_n_x := 0.28 + C.roll(random) * 0.44
	var lobe_n_y := 0.22 + C.roll(random) * 0.14
	var lobe_s_x := 0.28 + C.roll(random) * 0.44
	var lobe_s_y := 0.64 + C.roll(random) * 0.14
	var lobe_c_x := 0.32 + C.roll(random) * 0.36
	var lobe_c_y := 0.44 + C.roll(random) * 0.12

	var elev_scores: Array = []
	var elev_map := {}
	var board_center := {"q": 0, "r": 0}
	for h_var in tiles:
		var h: Dictionary = h_var
		var xy: Vector2i = coord_of[str(h.id)]
		var x := xy.x
		var r := xy.y
		if hex_distance(h, board_center) >= radius:
			continue
		var nx := float(x) / float(cols - 1)
		var ny := float(r) / float(rows - 1)
		var d_n := Vector2((nx - lobe_n_x) * 1.15, (ny - lobe_n_y) * 1.35).length()
		var d_s := Vector2((nx - lobe_s_x) * 1.15, (ny - lobe_s_y) * 1.35).length()
		var d_c := Vector2((nx - lobe_c_x) * 1.30, (ny - lobe_c_y) * 1.50).length()
		var lobe_val := maxf(maxf(1.0 - d_n * 1.45, 1.0 - d_s * 1.45), 0.92 - d_c * 1.65)
		var edge_d := float(radius - hex_distance(h, board_center)) / float(radius * 2)
		var edge_pen := clampf((0.10 - edge_d) * 3.2, 0.0, 0.45)
		var noise_v := _fbm(nx * 5.2, ny * 5.2, elev_seed)
		var score := lobe_val * 0.62 + noise_v * 0.52 - edge_pen
		elev_map[str(h.id)] = score
		elev_scores.append(score)

	elev_scores.sort()
	var target_land_idx := clampi(int(floor(float(elev_scores.size()) * 0.48)), 0, maxi(0, elev_scores.size() - 1))
	var land_thresh := float(elev_scores[target_land_idx]) if not elev_scores.is_empty() else 0.45

	var is_land := {}
	for hid_var in elev_map.keys():
		if float(elev_map[hid_var]) >= land_thresh:
			is_land[str(hid_var)] = true

	# 2. 连通分量分析：最大陆块为主大陆，其余保留为海岛（过小礁石沉没）
	var visited := {}
	var components: Array = []
	for hid_var in is_land.keys():
		var start_hid := str(hid_var)
		if visited.has(start_hid):
			continue
		var comp: Array = []
		var q_arr: Array = [start_hid]
		visited[start_hid] = true
		var qi := 0
		while qi < q_arr.size():
			var cid := str(q_arr[qi])
			qi += 1
			comp.append(cid)
			var ch: Dictionary = by_id[cid]
			for nb_var in get_neighbor_ids(int(ch.q), int(ch.r)):
				var nb_id := str(nb_var)
				if is_land.has(nb_id) and not visited.has(nb_id):
					visited[nb_id] = true
					q_arr.append(nb_id)
		components.append(comp)

	components.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())

	var mainland_set := {}
	var island_comps: Array = []
	if not components.is_empty():
		for hid in components[0]:
			mainland_set[str(hid)] = true
		for i in range(1, components.size()):
			var comp: Array = components[i]
			if comp.size() >= 5 and comp.size() <= 45 and island_comps.size() < target_islands + 1:
				island_comps.append(comp)
			else:
				for hid in comp:
					is_land.erase(str(hid))

	# 确保至少生成 target_islands 座独立海岛
	if island_comps.size() < target_islands:
		var ocean_seeds: Array = []
		for h_var in tiles:
			var h: Dictionary = h_var
			var hid := str(h.id)
			if is_land.has(hid):
				continue
			if hex_distance(h, board_center) > radius - 2:
				continue
			var near_land := false
			for other_var in is_land.keys():
				if hex_distance(h, by_id[other_var] as Dictionary) <= 3:
					near_land = true
					break
			if not near_land:
				ocean_seeds.append(h)
		ocean_seeds = _shuffled_copy(ocean_seeds, random)
		for seed_h_var in ocean_seeds:
			if island_comps.size() >= target_islands:
				break
			var seed_h: Dictionary = seed_h_var
			var far_enough := true
			for other_var in is_land.keys():
				if hex_distance(seed_h, by_id[other_var] as Dictionary) <= 3:
					far_enough = false
					break
			if not far_enough:
				continue
			var blob: Array = [str(seed_h.id)]
			is_land[str(seed_h.id)] = true
			var b_target := 7 + floori(C.roll(random) * 6.0)
			var bi := 0
			while bi < blob.size() and blob.size() < b_target:
				var cur_h: Dictionary = by_id[blob[bi]]
				bi += 1
				var nbs := _shuffled_copy(get_neighbor_ids(int(cur_h.q), int(cur_h.r)), random)
				for nb_id_v in nbs:
					var nb_id := str(nb_id_v)
					if is_land.has(nb_id) or not by_id.has(nb_id):
						continue
					var nbh: Dictionary = by_id[nb_id]
					if hex_distance(nbh, board_center) >= radius:
						continue
					var touches_other := false
					for nb2_v in get_neighbor_ids(int(nbh.q), int(nbh.r)):
						var nb2 := str(nb2_v)
						if is_land.has(nb2) and not blob.has(nb2):
							touches_other = true
							break
					if not touches_other:
						is_land[nb_id] = true
						blob.append(nb_id)
						if blob.size() >= b_target:
							break
			if blob.size() >= 5:
				island_comps.append(blob)

	var island_set := {}
	for comp in island_comps:
		for hid in comp:
			island_set[str(hid)] = true

	# 3. 写入区域、自然地形与野外随机节点
	var any_farmland := false
	var any_basin := false
	var mainland_hexes: Array = []
	var island_hexes: Array = []
	for h_var in tiles:
		var h: Dictionary = h_var
		var hid := str(h.id)
		if not is_land.has(hid):
			continue
		var xy: Vector2i = coord_of[hid]
		var x := xy.x
		var r := xy.y
		var zone := "islands" if island_set.has(hid) else ("north_continent" if float(r) < float(rows) * 0.42 else ("central_isthmus" if float(r) <= float(rows) * 0.58 else "south_continent"))
		h["zone"] = zone
		var terrain_val := _organic_terrain(x, r, cols, rows, zone, elev_seed, moist_seed)
		if C.roll(random) < BLANK_LAND_RATIO:
			_place_blank_hex(h, x, r, terrain_val)
		else:
			var kind := _pick_weighted_node(random)
			if kind == "port" and not is_coastal_hex(h, by_id):
				kind = "farmland"
			_place_hex(h, kind, C.NODE_YIELDS[kind].name + "·%d-%d" % [x + 1, r + 1], r, rows)
		if str(h.terrain) == "farmland":
			any_farmland = true
		elif str(h.terrain) == "basin":
			any_basin = true
		if zone == "islands":
			island_hexes.append(h)
		else:
			mainland_hexes.append(h)

	if not any_farmland and mainland_hexes.size() > 0:
		mainland_hexes[0]["terrain"] = "farmland"
	if not any_basin and mainland_hexes.size() > 1:
		mainland_hexes[1]["terrain"] = "basin"

	# 4. 选定玩家出生点（保证有足够腹地与可出海海岸）
	var island_coasts: Array = []
	for ih_var in island_hexes:
		var ih: Dictionary = ih_var
		if is_coastal_hex(ih, by_id):
			island_coasts.append(ih)

	var island_ocean := {}
	var sea_q: Array = []
	for ic_var in island_coasts:
		var ic: Dictionary = ic_var
		for nid_v in get_neighbor_ids(int(ic.q), int(ic.r)):
			var nid := str(nid_v)
			var nb: Variant = by_id.get(nid, null)
			if nb is Dictionary and str((nb as Dictionary).terrain) == "ocean" and not island_ocean.has(nid):
				island_ocean[nid] = true
				sea_q.append(nb)
	var sqi := 0
	while sqi < sea_q.size():
		var cur_o: Dictionary = sea_q[sqi]
		sqi += 1
		for nid_v in get_neighbor_ids(int(cur_o.q), int(cur_o.r)):
			var nid := str(nid_v)
			if island_ocean.has(nid):
				continue
			var nb: Variant = by_id.get(nid, null)
			if nb is Dictionary and str((nb as Dictionary).terrain) == "ocean":
				island_ocean[nid] = true
				sea_q.append(nb)

	var mainland_coasts: Array = []
	var sea_route_coasts := {}
	for mh_var in mainland_hexes:
		var mh: Dictionary = mh_var
		if is_coastal_hex(mh, by_id):
			mainland_coasts.append(mh)
			for nid_v in get_neighbor_ids(int(mh.q), int(mh.r)):
				if island_ocean.has(str(nid_v)):
					sea_route_coasts[str(mh.id)] = true
					break

	var start_pool: Array = []
	var fallback_pool: Array = []
	for mh_var in mainland_hexes:
		var mh: Dictionary = mh_var
		if hex_distance(mh, board_center) > radius - 3:
			continue
		var nb_land := 0
		for nid_v in get_neighbor_ids(int(mh.q), int(mh.r)):
			var nb: Variant = by_id.get(str(nid_v), null)
			if nb is Dictionary and mainland_set.has(str((nb as Dictionary).id)):
				nb_land += 1
		if nb_land < 5:
			continue
		var near_land := 0
		var has_near_sea_coast := false
		var has_near_coast := false
		for other_var in mainland_hexes:
			var d := hex_distance(mh, other_var as Dictionary)
			if d <= 3:
				near_land += 1
			if d >= 2 and d <= 4 and is_coastal_hex(other_var as Dictionary, by_id):
				has_near_coast = true
				if sea_route_coasts.has(str((other_var as Dictionary).id)):
					has_near_sea_coast = true
		if near_land >= 18 and has_near_sea_coast:
			start_pool.append(mh)
		elif near_land >= 14 and has_near_coast:
			fallback_pool.append(mh)

	var chosen_pool: Array = start_pool if not start_pool.is_empty() else (fallback_pool if not fallback_pool.is_empty() else mainland_hexes)
	var start: Dictionary = chosen_pool[floori(C.roll(random) * float(chosen_pool.size()))]
	var start_xy: Vector2i = coord_of[str(start.id)]
	_place_hex(start, "manor_seat", manor_name, start_xy.y, rows, "player", 0)
	start["terrain"] = "plains"

	# 相邻己方附属村庄
	var village: Dictionary = {}
	var start_nbs := _shuffled_copy(get_neighbor_ids(int(start.q), int(start.r)), random)
	for nid_v in start_nbs:
		var nb: Variant = by_id.get(str(nid_v), null)
		if nb is Dictionary and mainland_set.has(str((nb as Dictionary).id)):
			village = nb as Dictionary
			break
	if village.is_empty() and mainland_hexes.size() > 1:
		village = mainland_hexes[0] if mainland_hexes[0].id != start.id else mainland_hexes[1]
	var vil_xy: Vector2i = coord_of[str(village.id)]
	_place_hex(village, "village", "溪畔村", vil_xy.y, rows, "player", 0)
	village["terrain"] = "plains"

	# 清理出生点 3 格内多余随机节点，避免资源堆叠
	for mh_var in mainland_hexes:
		var mh: Dictionary = mh_var
		if str(mh.id) == str(start.id) or str(mh.id) == str(village.id):
			continue
		if hex_distance(mh, start) <= 3:
			var mxy: Vector2i = coord_of[str(mh.id)]
			var t_keep := str(mh.terrain)
			if t_keep == "urban":
				t_keep = _blank_terrain(str(mh.zone), mxy.x, rows, random)
			_place_blank_hex(mh, mxy.x, mxy.y, t_keep)

	# 5. 出生点周边保底一产 + 沿海渔村 + 魔晶矿 + 遗迹（两两间距 >= 2，绝不堆叠）
	var placed_specials: Array = [village]
	var sea_coast_cands := mainland_coasts.filter(func(h): return str(h.id) != str(start.id) and str(h.id) != str(village.id) and sea_route_coasts.has(str(h.id)))
	var any_coast_cands := mainland_coasts.filter(func(h): return str(h.id) != str(start.id) and str(h.id) != str(village.id))
	var non_own_main := mainland_hexes.filter(func(h): return str(h.id) != str(start.id) and str(h.id) != str(village.id))

	var coast_vil: Variant = _pick_separated_hex(sea_coast_cands, start, placed_specials, 2, 4, random)
	if coast_vil == null:
		coast_vil = _pick_separated_hex(any_coast_cands, start, placed_specials, 2, 5, random)
	if coast_vil == null:
		coast_vil = _pick_separated_hex(any_coast_cands, start, placed_specials, 1, 8, random)
	if coast_vil is Dictionary:
		var cvh: Dictionary = coast_vil
		var cv_xy: Vector2i = coord_of[str(cvh.id)]
		_place_hex(cvh, "village", "西湾渔村", cv_xy.y, rows, null, 12)
		placed_specials.append(cvh)

	var guaranteed := [
		["iron_mine", "浅层铁矿", 18, 1, 2],
		["stone_quarry", "灰岩煤矿场", 0, 1, 2],
		["forest_grove", "苍松密林", 12, 1, 2],
		["farmland", "丰穗良田", 0, 1, 2],
		["mana_crystal", "紫雾魔晶矿", 24, 3, 4],
		["ancient_ruin", "古代遗迹", 20, 2, 4],
	]
	for spec in guaranteed:
		var g_kind := str(spec[0])
		var g_name := str(spec[1])
		var g_gar := int(spec[2])
		var g_min := int(spec[3])
		var g_max := int(spec[4])
		var pick: Variant = _pick_separated_hex(non_own_main, start, placed_specials, g_min, g_max, random)
		if pick == null:
			pick = _pick_separated_hex(non_own_main, start, placed_specials, 1, g_max + 2, random)
		if pick == null:
			pick = _pick_separated_hex(non_own_main, start, placed_specials, 1, 12, random)
		if pick is Dictionary:
			var ph: Dictionary = pick
			var p_xy: Vector2i = coord_of[str(ph.id)]
			_place_hex(ph, g_kind, g_name, p_xy.y, rows, null, g_gar)
			if g_kind == "stone_quarry": ph["deposit"] = "coal"
			placed_specials.append(ph)

	reveal(tiles, start)
	reveal(tiles, village)

	# 6. 按世界规模抽取势力并随机布点（最远点采样 + 随机扰动）
	var full_pool: Array = C.SEATS.duplicate()
	if world_size == "huge":
		full_pool.append_array(C.EXTRA_SEATS)

	var active_seats: Array = []
	if target_factions >= full_pool.size():
		active_seats = full_pool
	else:
		var empires: Array = []
		var others: Array = []
		var isles_seat: Array = []
		for seat in full_pool:
			if str(seat[0]) == "isles":
				isles_seat = seat
			elif str(seat[5]) == "empire":
				empires.append(seat)
			else:
				others.append(seat)
		if not isles_seat.is_empty():
			active_seats.append(isles_seat)
		empires = _shuffled_copy(empires, random)
		if not empires.is_empty():
			active_seats.append(empires[0])
			for i in range(1, empires.size()):
				others.append(empires[i])
		others = _shuffled_copy(others, random)
		for seat in others:
			if active_seats.size() >= target_factions:
				break
			active_seats.append(seat)

	# 帝国优先选址，海商优先落岛
	var isles_list: Array = []
	var empire_list: Array = []
	var rest_list: Array = []
	for seat in active_seats:
		if str(seat[0]) == "isles":
			isles_list.append(seat)
		elif str(seat[5]) == "empire":
			empire_list.append(seat)
		else:
			rest_list.append(seat)
	rest_list = _shuffled_copy(rest_list, random)
	var ordered_seats: Array = isles_list + empire_list + rest_list

	var capitals := {}
	var occupied_anchors: Array = [start]
	var min_player_dist := 5 if world_size == "small" else 7

	for seat in ordered_seats:
		var fid := str(seat[0])
		var cap_h: Dictionary = {}
		if fid == "isles":
			var isles_cands := island_coasts.filter(func(h):
				if coast_vil is Dictionary:
					return has_sea_route(tiles, str((coast_vil as Dictionary).id), str(h.id))
				return true
			)
			if isles_cands.is_empty():
				isles_cands = island_coasts if not island_coasts.is_empty() else mainland_coasts
			if not isles_cands.is_empty():
				cap_h = isles_cands[floori(C.roll(random) * float(isles_cands.size()))]
		else:
			var scored: Array = []
			for mh_var in mainland_hexes:
				var mh: Dictionary = mh_var
				if mh.ownerId != null or hex_distance(mh, start) < min_player_dist:
					continue
				var min_d := 999
				for anc in occupied_anchors:
					min_d = mini(min_d, hex_distance(mh, anc as Dictionary))
				scored.append({"hex": mh, "dist": min_d})
			if scored.is_empty():
				for mh_var in mainland_hexes:
					var mh: Dictionary = mh_var
					if mh.ownerId == null and hex_distance(mh, start) >= 4:
						scored.append({"hex": mh, "dist": hex_distance(mh, start)})
			scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.dist) > int(b.dist))
			if not scored.is_empty():
				var top_n := mini(6, scored.size())
				cap_h = (scored[floori(C.roll(random) * float(top_n))] as Dictionary).hex
		if cap_h.is_empty():
			continue
		var cxy: Vector2i = coord_of[str(cap_h.id)]
		var kind := "port" if fid == "isles" else "city"
		_place_hex(cap_h, kind, str(seat[1]) + "首府", cxy.y, rows, fid)
		capitals[fid] = str(cap_h.id)
		occupied_anchors.append(cap_h)

	_seed_faction_territories(tiles, capitals, ordered_seats, start)
	seed_deposits(tiles, deposit_seed)
	_assign_place_names(tiles, by_id, coord_of, capitals, ordered_seats, start, str(race), elev_seed ^ moist_seed)
	return {
		"hexes": tiles,
		"playerStartHexId": str(start.id),
		"secondHexId": str(village.id),
		"factionCapitals": capitals,
		"worldSize": world_size,
		"radius": radius,
		"cols": cols,
		"rows": rows,
	}
