class_name Piracy
extends RefCounted

# 每个巢穴同时供养一支海盗船队。清剿后，在外的船只仍在海图上，但不会再有新船。
const C = preload("constants.gd")
const H = preload("hex_map.gd")
const TR = preload("territory.gd")
const Navy = preload("navy.gd")
const Ops = preload("naval_ops.gd")
const Battle = preload("naval_battle.gd")

const BOUNTY := 35
const FIRST_SORTIE := 12
const COOLDOWN := 6
const NAMES := ["黑鸦礁", "断桅湾", "赤帆礁", "沉锚湾", "白骨礁"]


static func _vacant(h: Dictionary) -> bool:
	return h.get("terrain") == "ocean" and h.get("nodeType") == "none" and h.get("ownerId") == null \
		and h.get("districtId") == null and h.get("garrisonPower", 0) == 0 and h.get("outpost") == null and not h.has("deposit")


# 在离岸第二个海格选择空海面，偏向岛链和有人烟的海岸。沿用地图的坐标噪声，不推进月结随机数。
static func setup(s: Dictionary) -> void:
	if s.get("piracyReady", false): return
	s["piracyReady"] = true
	var tiles := TR.hex_index(s)
	var coast := {}
	var avoid := {}
	var home := {}
	for h: Dictionary in s.hexes:
		if h.terrain != "ocean":
			if h.get("districtId") == "manor": home = h
			var score := 0.6 if h.get("zone") == "islands" else 0.4 if h.ownerId != null else 0.0
			for id in H.get_neighbor_ids(h.q, h.r):
				if tiles.get(id, {}).get("terrain") == "ocean": coast[id] = maxf(coast.get(id, 0.0), score)
		if h.get("outpost") is Dictionary and h.outpost.has("voyage"): avoid[h.outpost.voyage.hexId] = true
	for group in [s.get("fleets", []), s.get("legions", []), s.get("seaRoutes", [])]:
		for obj in group: avoid[obj.hexId] = true
	if s.has("colonists"): avoid[s.colonists.hexId] = true
	var scores := {}
	for id in coast:
		var shore: Dictionary = tiles[id]
		for nid in H.get_neighbor_ids(shore.q, shore.r):
			if coast.has(nid) or avoid.has(nid): continue
			var h: Dictionary = tiles.get(nid, {})
			if not _vacant(h) or (not home.is_empty() and H.hex_distance(h, home) < 4): continue
			var value := H._hash2(h.q, h.r, s.seed) + float(coast[id])
			scores[nid] = maxf(scores.get(nid, 0.0), value)
	var ids := scores.keys()
	ids.sort_custom(func(a, b): return scores[a] > scores[b] if scores[a] != scores[b] else a < b)
	var picked := []
	var count := int({"small":2, "medium":3, "large":4, "huge":5}.get(s.worldSize, 3))
	for id in ids:
		var h: Dictionary = tiles[id]
		if picked.any(func(other): return H.hex_distance(other, h) < 6): continue
		h["pirateLair"] = {"name":NAMES[picked.size()], "nextTurn":maxi(FIRST_SORTIE, s.turn + 3) + 2 * picked.size()}
		picked.append(h)
		if picked.size() >= count: break


# 先由 NavalSave 核对舰队、船只、航路和载荷。这里核对巢穴与海盗的归属关系。
static func restore(s: Dictionary) -> bool:
	var bases := {}
	for h: Dictionary in s.hexes:
		if not h.has("pirateLair"): continue
		var lair: Variant = h.pirateLair
		if not _vacant(h) or not lair is Dictionary or not lair.get("name") is String or lair.name.strip_edges().is_empty(): return false
		if not lair.get("nextTurn") is int or lair.nextTurn < 1: return false
		bases[h.id] = true
	var bound := {}
	for fleet: Dictionary in s.fleets:
		if fleet.ownerId != "pirates":
			if fleet.has("pirateBaseHexId"): return false
			continue
		if not s.has("piracyReady") or not fleet.get("pirateBaseHexId") is String: return false
		if not fleet.march.is_empty() or fleet.get("escorting", false) or fleet.has("escortRouteId") or fleet.has("blockadeHexId") or fleet.get("patrolling", false): return false
		if not fleet.ships.all(func(ship): return ship.type in ["sloop", "galley"] and ship.cargo.is_empty()): return false
		var base: String = fleet.pirateBaseHexId
		if not base.is_empty():
			if not bases.has(base) or bound.has(base): return false
			bound[base] = true
	if not s.has("piracyReady"):
		if not bases.is_empty(): return false
		setup(s)
	return s.piracyReady is bool and s.piracyReady


static func raid_issue(s: Dictionary, fleet: Dictionary, target_hex_id: String) -> String:
	if fleet.is_empty() or fleet.ownerId == "pirates": return "请选择己方舰队"
	if fleet.hexId != target_hex_id: return "请先驶入海盗巢穴所在海格"
	if not C.lookup(s.hexes, target_hex_id).has("pirateLair"): return "此处没有海盗巢穴"
	if not Battle.armed(fleet): return "清剿海盗巢穴至少需要一艘战舰"
	if fleet.get("escorting", false) or fleet.has("escortRouteId"): return "请先解除护航"
	if fleet.has("blockadeHexId"): return "请先解除封锁"
	if Battle.enemy_at(s, fleet.ownerId, target_hex_id): return "请先击退本海格的敌舰"
	return ""


static func act(s: Dictionary, a: Dictionary, owner_id := "player") -> Variant:
	if a.get("type") != "RAID_PIRATE_BASE": return {"error":"未知清剿指令"}
	var fleet := C.lookup(s.fleets, a.get("fleetId"))
	if fleet.get("ownerId") != owner_id: return {"error":"请选择己方舰队"}
	var target := str(a.get("targetHexId", ""))
	var reason := raid_issue(s, fleet, target)
	if not reason.is_empty(): return {"error":reason}
	var h := C.lookup(s.hexes, target)
	var name: String = h.pirateLair.name
	h.erase("pirateLair")
	for other in s.fleets:
		if other.get("pirateBaseHexId") == target: other.pirateBaseHexId = ""
	fleet.movesLeft = 0
	fleet.march = []
	fleet.erase("patrolling")
	if owner_id == "player":
		s.resources.gold += BOUNTY
	else:
		C.lookup(s.factions, owner_id).treasury += BOUNTY
	return "%s摧毁%s的海盗巢穴，缴获 %d 金" % [fleet.name, name, BOUNTY]


static func _launch(s: Dictionary, h: Dictionary) -> void:
	var ship := {"type":"sloop" if s.turn < 30 else "galley", "hp":100, "cargo":{}}
	var fleet := Navy._new_fleet(s, "pirates", h.id, [ship])
	ship["id"] = "ship-%d" % s.navySerial
	fleet.name = h.pirateLair.name + "海盗"
	fleet.tactic = "boarding"
	fleet["pirateBaseHexId"] = h.id
	h.pirateLair.nextTurn = s.turn + COOLDOWN


# 只在本月可达的近海选目标。护航舰队可以威慑海盗，巡逻舰则可在对方接近时截击。
static func _prey(s: Dictionary, fleet: Dictionary, tiles: Dictionary, civilian: Dictionary) -> String:
	var reach := Ops.reachable(s, fleet, {"hexById":tiles})
	var sight := H.fleet_vision(fleet)
	for id in reach.keys():
		if id != fleet.pirateBaseHexId and H.hex_distance(tiles[fleet.hexId], tiles[id]) > sight: reach.erase(id)
	var score := {}
	var patrol := {}
	for route in s.get("seaRoutes", []):
		if route.get("plundered", false): continue
		if reach.has(route.hexId): score[route.hexId] = 300 + mini(int(route.value), 80)
		for id in route.path:
			if reach.has(id): patrol[id] = true
	for id in civilian:
		if reach.has(id): score[id] = maxi(int(score.get(id, 0)), 200)
	var danger := {}
	for other in s.fleets:
		if not reach.has(other.hexId): continue
		if other.ownerId == "pirates":
			reach.erase(other.hexId)
			continue
		danger[other.hexId] = float(danger.get(other.hexId, 0.0)) + Battle.power(other)
		if other.ships.size() == 1:
			score[other.hexId] = maxi(int(score.get(other.hexId, 0)), 100 if Battle.armed(other) else 150)
	var best := ""
	var highest := -INF
	var power := Battle.power(fleet)
	var base: Dictionary = tiles.get(fleet.pirateBaseHexId, {})
	for id in reach:
		if float(danger.get(id, 0.0)) > 1.15 * power: continue
		var value := int(score.get(id, 0))
		if value == 0:
			if not base.is_empty() and id == base.id:
				value = 10
			elif s.turn % 3 == 0 and patrol.has(id):
				value = 20
			elif base.is_empty() or (s.turn % 3 == 0 and fleet.hexId == base.id):
				value = 1
			else:
				continue
		value -= int(reach[id])
		if value > highest:
			highest = value
			best = id
	return best


static func month(s: Dictionary) -> Array:
	var notes := []
	var bases := []
	var civilian := {}
	for h: Dictionary in s.hexes:
		if h.has("pirateLair"): bases.append(h)
		if h.get("outpost") is Dictionary and h.outpost.has("voyage"): civilian[h.outpost.voyage.hexId] = true
	if s.has("colonists"): civilian[s.colonists.hexId] = true
	var active := {}
	for fleet in s.fleets:
		if fleet.ownerId == "pirates": active[fleet.pirateBaseHexId] = true
	var tiles := {}
	var vision := {}
	for h in bases:
		if active.has(h.id):
			h.pirateLair.nextTurn = maxi(h.pirateLair.nextTurn, s.turn + COOLDOWN)
			continue
		if s.turn < h.pirateLair.nextTurn or Battle.enemy_at(s, "pirates", h.id) or civilian.has(h.id): continue
		if s.get("seaRoutes", []).any(func(route): return route.hexId == h.id): continue
		_launch(s, h)
		if tiles.is_empty(): tiles = TR.hex_index(s)
		if vision.is_empty(): vision = H.compute_player_vision(s, tiles)
		if vision.visible.has(h.id): notes.append("%s海盗出航" % h.pirateLair.name)
	for fleet in s.fleets.duplicate():
		if fleet.ownerId != "pirates" or fleet.ships.is_empty() or fleet.movesLeft <= 0: continue
		if tiles.is_empty(): tiles = TR.hex_index(s)
		var goal := _prey(s, fleet, tiles, civilian)
		if goal.is_empty(): continue
		var reports: int = s.battleReports.size()
		var result: Variant = Ops.act(s, {"type":"SAIL_FLEET", "fleetId":fleet.id, "targetHexId":goal}, "pirates")
		# 迷雾或遭遇打断航行后下月重新侦察，不向已经离开的商船旧址续航。
		fleet.march = []
		if result is String and (s.battleReports.size() > reports or "民船遭" in result or "商船遭劫" in result or (s.get("observer", false) and civilian.has(goal))):
			notes.append(result)
	return notes
