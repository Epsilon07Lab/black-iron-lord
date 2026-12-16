class_name HexMapEngine
extends RefCounted

const C = preload("constants.gd")
const MAP_COLS: int = 32
const MAP_ROWS: int = 36
const BLANK_LAND_RATIO: float = 0.58
# 扩大为 36 行 × 32 列偏移格；玩家起点及周边坐标与旧版一致（轴坐标 3,3）。
const COAST: Array = [
	"................................",
	".....NNNNNNNNNNNNNNN............",
	"..NNNNNNNNNNNNNNNNNNNN..........",
	"..NNNNNNNNNNNNNNNNNNNNN.........",
	"..NNNNNNNNNNNNNNNNNNNNNN........",
	"..NNNNNNNNNNNNNNNNNNNNNNN.......",
	"..NNNNNNNNNNNNNNNNNNNNNNN.......",
	"..NNNNNNNNNNNNNNNNNNNNNN....III.",
	"..NNNNNNNNNNNNNNNNNNNNN....IIII.",
	"...NNNNNNNNNNNNNNNNNNN....IIIII.",
	"....NNNNNNNNNNNNNNNNN.....IIII..",
	".....NNNNNNNNNNNNNNN.....IIIII..",
	"......NNNNNNNNNNNNN......IIII...",
	".......NNNNNNNNNNN......IIIII...",
	"........NNNNNNNNN.......IIII....",
	".........CCCCCC.........III.....",
	".........CCCCCCC........II......",
	"..........CCCCCC................",
	"..........CCCCCCC..........III..",
	".........SSSSSSSSS........IIII..",
	"........SSSSSSSSSSS........III..",
	".......SSSSSSSSSSSSSS...........",
	"......SSSSSSSSSSSSSSSSS.....II..",
	".....SSSSSSSSSSSSSSSSSSS...III..",
	".....SSSSSSSSSSSSSSSSSSSS..III..",
	"....SSSSSSSSSSSSSSSSSSSSS.......",
	"....SSSSSSSSSSSSSSSSSSSSS.......",
	".....SSSSSSSSSSSSSSSSSSSS.......",
	".....SSSSSSSSSSSSSSSSSSS........",
	"......SSSSSSSSSSSSSSSSSS........",
	".......SSSSSSSSSSSSSSSSS........",
	"........SSSSSSSSSSSSSSS.........",
	".........SSSSSSSSSSSSS..........",
	"..........SSSSSSSSSSS...........",
	"...........SSSSSSSS.............",
	"................................"
]

const NODE_WEIGHTS: Array = [
	["farmland", 18],
	["forest_grove", 18],
	["village", 14],
	["stone_quarry", 12],
	["iron_mine", 10],
	["silver_mine", 8],
	["spice_estate", 6],
	["port", 6],
	["gold_mine", 3],
	["mana_crystal", 3],
	["ancient_ruin", 3],
	["fortress", 2],
	["city", 1]
]

const NODES: Array = [
	"forest_grove",
	"farmland",
	"iron_mine",
	"village",
	"gold_mine",
	"stone_quarry",
	"silver_mine",
	"mana_crystal",
	"spice_estate",
	"ancient_ruin",
	"fortress",
	"port",
	"city"
]

const ZONES = {"N":"north_continent","C":"central_isthmus","S":"south_continent","I":"islands",".":"ocean"}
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

static func reveal(hexes, center, radius = 2):
	for h in hexes:
		if hex_distance(h,center) <= radius: h.explored = true

static func is_scout_legion(legion: Dictionary, state: Dictionary) -> bool:
	var cmd_id = legion.get("commanderId", null)
	if cmd_id != null and str(cmd_id) == "egg_char_suethekitten":
		var officer := C.lookup(state.get("roster", []), "egg_char_suethekitten")
		if not officer.is_empty() and int(officer.get("injuredMonthsLeft", 0)) == 0:
			return true
	var total := maxi(1, int(legion.get("size", 0)))
	var cav := int(legion.get("units", {}).get("cavalry", 0))
	return int(legion.get("size", 0)) > 0 and cav * 10 >= total * 3

static func compute_player_vision(state: Dictionary) -> Dictionary:
	var hexes: Array = state.get("hexes", [])
	var visible := {}
	var pierced := {}
	var hex_by_id := {}
	for h_var in hexes:
		var h: Dictionary = h_var
		hex_by_id[str(h.get("id", ""))] = h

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
					if int(b.get("activeLevel", 0)) > 0 and str(b.get("type", "")) in ["city_wall", "arcane_spire", "manor_hall"]:
						r = 2
						pierce_r = 1
						break
			if str(h.get("nodeType", "")) == "fortress":
				r = 2
				pierce_r = 1
			sources.append({"hex": h, "radius": r, "pierce": pierce_r})
		elif friendly_owners.has(owner):
			sources.append({"hex": h, "radius": 1, "pierce": 1})

	for l_var in state.get("legions", []):
		var l: Dictionary = l_var
		if str(l.get("ownerId", "")) != "player" or int(l.get("size", 0)) <= 0:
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

	for h_var in hexes:
		var h: Dictionary = h_var
		var hid := str(h.get("id", ""))
		for src in sources:
			var dist := hex_distance(h, src.hex)
			if dist <= int(src.radius):
				visible[hid] = true
			if dist <= int(src.pierce):
				pierced[hid] = true
		if visible.has(hid):
			var owner := str(h.get("ownerId", "")) if h.get("ownerId", null) != null else ""
			if owner != "player" and str(h.get("terrain", "")) in COVER_TERRAINS and not pierced.has(hid):
				visible.erase(hid)

	return {"visible": visible, "pierced": pierced}

static func get_hex_visibility(hex: Dictionary, vision: Dictionary) -> String:
	var hid := str(hex.get("id", ""))
	if (vision.get("visible", {}) as Dictionary).has(hid):
		return "visible"
	if bool(hex.get("explored", false)):
		return "fog"
	return "unexplored"

static func _build_nav_context(state: Dictionary) -> Dictionary:
	var hex_by_id := {}
	for h_var in state.get("hexes", []):
		if h_var is Dictionary:
			hex_by_id[str((h_var as Dictionary).get("id", ""))] = h_var
	var faction_by_id := {}
	for f_var in state.get("factions", []):
		if f_var is Dictionary:
			faction_by_id[str((f_var as Dictionary).get("id", ""))] = f_var
	var hostile_legion_hexes := {}
	for l_var in state.get("legions", []):
		if l_var is Dictionary:
			var ld: Dictionary = l_var
			if str(ld.get("ownerId", "")) != "player" and int(ld.get("size", 0)) > 0:
				hostile_legion_hexes[str(ld.get("hexId", ""))] = true
	var vision := compute_player_vision(state)
	return {
		"hexById": hex_by_id,
		"factionById": faction_by_id,
		"hostileHexes": hostile_legion_hexes,
		"visible": vision.get("visible", {}),
	}

static func _is_undeclared_faction_hex(hex: Dictionary, faction_by_id: Dictionary) -> bool:
	var owner_v: Variant = hex.get("ownerId", null)
	if owner_v == null:
		return false
	var owner_s := str(owner_v)
	if owner_s.is_empty() or owner_s == "player" or owner_s == "raiders":
		return false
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

static func get_step_move_cost(hex: Dictionary, legion: Dictionary = {}) -> int:
	if _is_pure_air(legion):
		return 1
	var t := str(hex.get("terrain", "plains"))
	if t == "ocean" and bool(legion.get("isEmbarked", false)):
		return 1
	return maxi(1, int(C.TERRAIN_MOVE_COSTS.get(t, 1)))

static func can_legion_enter_step(legion: Dictionary, hex: Dictionary) -> bool:
	var cur_moves := int(legion.get("movesLeft", 0))
	if cur_moves <= 0:
		return false
	var step_cost := get_step_move_cost(hex, legion)
	var mob := maxi(1, int(legion.get("mobility", 1)))
	return cur_moves >= step_cost or cur_moves >= mob


static func can_scout_enter_hex(state: Dictionary, hex: Dictionary) -> bool:
	if hex.is_empty() or str(hex.get("terrain", "")) == "ocean":
		return false
	var owner_v: Variant = hex.get("ownerId", null)
	if owner_v == null:
		return true
	var owner_s := str(owner_v)
	if owner_s.is_empty() or owner_s == "player" or owner_s == "raiders":
		return true
	var fac := C.lookup(state.get("factions", []), owner_s)
	if fac.is_empty() or not bool(fac.get("alive", false)) or bool(fac.get("atWarWithPlayer", false)):
		return false
	return bool(fac.get("hasScoutTransit", false)) or bool(fac.get("hasAlliance", false)) or bool(fac.get("isVassalOfPlayer", false))


static func get_scout_step_cost(hex: Dictionary) -> int:
	return 2 if str(hex.get("terrain", "")) == "mountain" else 1


static func compute_scout_reachable(state: Dictionary, scout: Dictionary) -> Dictionary:
	var out := {}
	var start_id := str(scout.get("hexId", ""))
	var moves_left := int(scout.get("movesLeft", 0))
	if start_id.is_empty() or moves_left <= 0 or int(scout.get("restMonthsLeft", 0)) > 0:
		return out
	var hex_by_id := {}
	for h_var in state.get("hexes", []):
		if h_var is Dictionary:
			hex_by_id[str((h_var as Dictionary).get("id", ""))] = h_var
	if not hex_by_id.has(start_id):
		return out
	var best_cost := {start_id: 0}
	var closed := {}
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
		if closed.has(cur_id):
			continue
		closed[cur_id] = true
		var cur_h: Dictionary = hex_by_id[cur_id]
		var cur_c := int(best_cost[cur_id])
		if cur_id != start_id:
			out[cur_id] = cur_c
		for nb_id_v in get_neighbor_ids(int(cur_h.get("q", 0)), int(cur_h.get("r", 0))):
			var nb_id := str(nb_id_v)
			if closed.has(nb_id) or not hex_by_id.has(nb_id):
				continue
			var nb_h: Dictionary = hex_by_id[nb_id]
			if not can_scout_enter_hex(state, nb_h):
				continue
			var next_c := cur_c + get_scout_step_cost(nb_h)
			if next_c > moves_left:
				continue
			if not best_cost.has(nb_id) or next_c < int(best_cost[nb_id]):
				best_cost[nb_id] = next_c
				if not open_list.has(nb_id):
					open_list.append(nb_id)
	return out


static func find_scout_path(state: Dictionary, scout: Dictionary, target_hex_id: String) -> Array:
	var start_id := str(scout.get("hexId", ""))
	if start_id.is_empty() or target_hex_id.is_empty() or start_id == target_hex_id:
		return []
	var hex_by_id := {}
	for h_var in state.get("hexes", []):
		if h_var is Dictionary:
			hex_by_id[str((h_var as Dictionary).get("id", ""))] = h_var
	if not hex_by_id.has(start_id) or not hex_by_id.has(target_hex_id):
		return []
	if not can_scout_enter_hex(state, hex_by_id[target_hex_id] as Dictionary):
		return []
	var parent := {start_id: ""}
	var best_cost := {start_id: 0}
	var closed := {}
	var open_list: Array = [start_id]
	var found := false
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
		if cur_id == target_hex_id:
			found = true
			break
		if closed.has(cur_id):
			continue
		closed[cur_id] = true
		var cur_h: Dictionary = hex_by_id[cur_id]
		var cur_c := int(best_cost[cur_id])
		for nb_id_v in get_neighbor_ids(int(cur_h.get("q", 0)), int(cur_h.get("r", 0))):
			var nb_id := str(nb_id_v)
			if closed.has(nb_id) or not hex_by_id.has(nb_id):
				continue
			var nb_h: Dictionary = hex_by_id[nb_id]
			if not can_scout_enter_hex(state, nb_h):
				continue
			var next_c := cur_c + get_scout_step_cost(nb_h)
			if not best_cost.has(nb_id) or next_c < int(best_cost[nb_id]):
				best_cost[nb_id] = next_c
				parent[nb_id] = cur_id
				if not open_list.has(nb_id):
					open_list.append(nb_id)
	if not found:
		return []
	var rev: Array = []
	var walk := target_hex_id
	while walk != start_id and not walk.is_empty():
		rev.append(walk)
		walk = str(parent.get(walk, ""))
	rev.reverse()
	return rev

static func find_march_path(state: Dictionary, legion: Dictionary, target_hex_id: String) -> Array:
	var start_id := str(legion.get("hexId", ""))
	if start_id.is_empty() or target_hex_id.is_empty() or start_id == target_hex_id:
		return []
	var ctx := _build_nav_context(state)
	var hex_by_id: Dictionary = ctx.hexById
	var faction_by_id: Dictionary = ctx.factionById
	var hostile_hexes: Dictionary = ctx.hostileHexes
	var visible: Dictionary = ctx.visible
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

static func compute_reachable_hexes(state: Dictionary, legion: Dictionary) -> Dictionary:
	var move_ids := {}
	var attack_ids := {}
	if legion.is_empty() or int(legion.get("size", 0)) <= 0 or int(legion.get("movesLeft", 0)) <= 0:
		return {"move": move_ids, "attack": attack_ids}
	var start_id := str(legion.get("hexId", ""))
	var max_steps := int(legion.get("movesLeft", 0))
	var mob := maxi(1, int(legion.get("mobility", 1)))
	var embarked := bool(legion.get("isEmbarked", false))
	var pure_air := _is_pure_air(legion)
	var can_ocean := embarked or pure_air
	var ctx := _build_nav_context(state)
	var hex_by_id: Dictionary = ctx.hexById
	var faction_by_id: Dictionary = ctx.factionById
	var hostile_hexes: Dictionary = ctx.hostileHexes
	if not hex_by_id.has(start_id):
		return {"move": move_ids, "attack": attack_ids}

	var dist_map := {start_id: 0}
	var closed := {}
	var open_list: Array = [start_id]
	while not open_list.is_empty():
		var best_idx := 0
		var best_val := int(dist_map.get(str(open_list[0]), 999999))
		for i in range(1, open_list.size()):
			var cid := str(open_list[i])
			var cval := int(dist_map.get(cid, 999999))
			if cval < best_val:
				best_val = cval
				best_idx = i
		var cur_id := str(open_list[best_idx])
		open_list.remove_at(best_idx)
		if closed.has(cur_id):
			continue
		closed[cur_id] = true
		if best_val >= max_steps:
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
				if not can_ocean:
					continue
				var next_d := best_val + 1
				if next_d > max_steps:
					continue
				if not dist_map.has(nb_id) or next_d < int(dist_map[nb_id]):
					dist_map[nb_id] = next_d
					move_ids[nb_id] = next_d
					open_list.append(nb_id)
			else:
				if _is_undeclared_faction_hex(nb, faction_by_id):
					continue
				var step_cost := get_step_move_cost(nb, legion)
				var raw_d := best_val + step_cost
				var can_force_first := (cur_id == start_id and max_steps >= mob and step_cost > max_steps)
				var eff_d := max_steps if can_force_first else raw_d
				if eff_d > max_steps:
					continue
				if _is_hostile_hex(nb, hostile_hexes):
					if not attack_ids.has(nb_id) or eff_d < int(attack_ids[nb_id]):
						attack_ids[nb_id] = eff_d
				else:
					if not dist_map.has(nb_id) or eff_d < int(dist_map[nb_id]):
						dist_map[nb_id] = eff_d
						move_ids[nb_id] = eff_d
						if (pure_air or not embarked) and not can_force_first:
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

static func _blank_terrain(zone: String, r: int, random: Dictionary) -> String:
	var roll_v := C.roll(random)
	if r <= 1 or r >= COAST.size() - 2:
		if roll_v < 0.55: return "tundra"
		if roll_v < 0.80: return "hills"
		return "mountain"
	if zone == "south_continent" and r >= 24:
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

static func _terrain(kind,r):
	if r == 0 or r >= COAST.size() - 2: return "tundra"
	match kind:
		"farmland": return "farmland"
		"city": return "urban"
		"forest_grove": return "forest"
		"stone_quarry","iron_mine": return "mountain"
		"silver_mine","gold_mine","fortress": return "hills"
		"ancient_ruin": return "desert"
		"mana_crystal": return "swamp"
	return "plains"

static func _coastal(q,r):
	for pair in OFFSETS:
		var y = r + pair[1]
		var x = q + pair[0] + (y >> 1)
		if y < 0 or y >= COAST.size() or x < 0 or x >= COAST[y].length() or COAST[y][x] == ".": return true
	return false

static func _place(tiles,x,r,kind,label,owner=null,power=-1):
	var h = tiles[r*COAST[0].length()+x]
	h.nodeType = kind
	h.name = label
	h.ownerId = owner
	h.garrisonPower = C.NODE_YIELDS[kind].baseGarrison if power < 0 else power
	h.terrain = _terrain(kind,r)
	return h

static func _place_blank(tiles: Array, x: int, r: int, terrain: String) -> Dictionary:
	var h: Dictionary = tiles[r * COAST[0].length() + x]
	h.nodeType = "none"
	h.name = _blank_name(terrain, x, r)
	h.ownerId = null
	h.garrisonPower = 0
	h.terrain = terrain
	return h

static func _seed_faction_territories(tiles: Array, capitals: Dictionary, seats: Array) -> void:
	var by_id := {}
	for h_var in tiles:
		var h: Dictionary = h_var
		by_id[str(h.id)] = h
	var player_start: Dictionary = by_id.get("3,3", {})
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

static func generate_world_hexes(race: String, manor_name: String) -> Dictionary:
	return generate_seeded(race,manor_name,{"rngState":42})

static func generate_seeded(_race,manor_name,random):
	var tiles = []
	# COAST 为 MAP_ROWS 行 × MAP_COLS 列偏移格，存储时转为轴坐标。
	for r in COAST.size():
		for x in COAST[r].length():
			var q = x - (r >> 1)
			var zone = ZONES[COAST[r][x]]
			var sea = zone == "ocean"
			var kind = "none"
			var terrain_val = "ocean"
			var label = "外海"
			if not sea:
				if C.roll(random) < BLANK_LAND_RATIO:
					terrain_val = _blank_terrain(zone, r, random)
					label = _blank_name(terrain_val, x, r)
				else:
					kind = _pick_weighted_node(random)
					if kind == "port" and not _coastal(q, r):
						kind = "farmland"
					terrain_val = _terrain(kind, r)
					label = C.NODE_YIELDS[kind].name + "·%d-%d" % [x + 1, r + 1]
			var info = C.NODE_YIELDS[kind]
			tiles.append({"id":hex_id(q,r),"q":q,"r":r,"zone":zone,"nodeType":kind,
				"name":label,
				"terrain":terrain_val,"ownerId":null,
				"explored":false,"garrisonPower":info.baseGarrison,"districtId":null})
	var start = _place(tiles,4,3,"manor_seat",manor_name,"player",0)
	var village = _place(tiles,5,3,"village","溪畔村","player",0)
	reveal(tiles,start)
	reveal(tiles,village)
	# 出生点周边去富：仅留少数基础资源点，其余为空白荒野，沿海村落留作早期出海口
	_place(tiles,4,2,"forest_grove","北林",null,15)
	_place(tiles,5,2,"iron_mine","浅层铁矿",null,18)
	_place(tiles,3,2,"stone_quarry","灰岩采石",null,0)
	_place(tiles,2,3,"village","西湾渔村",null,12)
	_place_blank(tiles,3,3,"plains")
	_place_blank(tiles,4,4,"hills")
	_place_blank(tiles,5,4,"basin")
	_place(tiles,6,4,"ancient_ruin","古代遗迹",null,20)
	_place(tiles,11,16,"fortress","地峡中关")
	_place(tiles,13,22,"silver_mine","南脊银矿")
	_place(tiles,28,19,"ancient_ruin","东海沉碑")
	_place(tiles,29,23,"gold_mine","金礁矿脉")
	var capitals = {}
	for seat in C.SEATS:
		var kind = "port" if seat[0] == "isles" else "city"
		capitals[seat[0]] = _place(tiles,seat[8],seat[9],kind,seat[1]+"首府",seat[0]).id
	_seed_faction_territories(tiles, capitals, C.SEATS)
	return {"hexes":tiles,"playerStartHexId":start.id,"secondHexId":village.id,"factionCapitals":capitals}
