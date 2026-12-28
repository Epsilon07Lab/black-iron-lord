extends RefCounted

# version 6 增量字段。旧航次不生成军舰，新档逐船核对载荷，拒绝幽灵乘员与重复货单。
const C = preload("constants.gd")
const H = preload("hex_map.gd")
const M = preload("military.gd")
const N = preload("navy.gd")
const Academy = preload("naval_academy.gd")
const Battle = preload("naval_battle.gd")
const March = preload("march.gd")
const TR = preload("territory.gd")


static func _count(value: Variant, minimum := 0) -> bool:
	return value is int and value >= minimum


# 情报窗会直接取双方的战术、沉船和乘员明细。读档时先核对字段和损失合计。
static func valid_report(report: Dictionary) -> bool:
	if not report.get("summary") is String or not report.get("phases") is Array or report.defenders.size() != 1: return false
	for phase in report.phases:
		if not phase is String: return false
	for side in [report.attacker, report.defenders[0]]:
		if not side is Dictionary or not Battle.TACTICS.has(side.get("tactic")): return false
		if not side.get("losses") is Dictionary or not side.get("sunk") is Array: return false
		for key in ["ownerId", "ownerName", "legionName", "retreat"]:
			if not side.get(key) is String: return false
		for key in ["isPlayer", "survived", "unpaid"]:
			if not side.get(key) is bool: return false
		for key in ["shipsBefore", "shipsAfter", "capacityBefore", "capacityAfter", "startSize", "remaining", "lossTotal", "damage"]:
			if not _count(side.get(key)): return false
		var lost := 0
		for hull in side.sunk:
			if not hull is Dictionary or not hull.get("name") is String or not _count(hull.get("lost")): return false
			lost += int(hull.lost)
		for kind in C.UNIT_TYPES:
			if not _count(side.losses.get(kind)): return false
		if lost != side.lossTotal or lost != M.size_of(side.losses) or lost + side.remaining != side.startSize: return false
		if side.shipsAfter + side.sunk.size() != side.shipsBefore or side.survived != (side.shipsAfter > 0): return false
		if not side.get("passengers") is Array: return false
		var soldiers := 0
		var survivors := 0
		for army in side.passengers:
			if not army is Dictionary or not army.get("name") is String or not _count(army.get("before"), 1): return false
			if not _count(army.get("remaining")) or army.remaining > army.before: return false
			soldiers += int(army.before)
			survivors += int(army.remaining)
		if soldiers != side.startSize or survivors != side.remaining: return false
	return true


static func _valid_route(f: Dictionary, tiles: Dictionary) -> bool:
	if not f.get("march") is Array or f.march.size() >= tiles.size(): return false
	var here: Dictionary = tiles[f.hexId]
	var seen := {here.id:true}
	for id in f.march:
		if not id is String or not tiles.has(id) or seen.has(id) or H.hex_distance(tiles[id], here) != 1: return false
		if tiles[id].terrain != "ocean" and (here.terrain != "ocean" or id != f.march.back()): return false
		here = tiles[id]
		seen[id] = true
	if f.has("npcWatchUntil") and not _count(f.npcWatchUntil, 1): return false
	for key in ["npcHome", "npcLanding", "npcGuard", "npcBlockade"]:
		if f.has(key) and (not tiles.has(f[key]) or tiles[f[key]].terrain == "ocean"): return false
	return true


static func _ship(ship: Variant, f: Dictionary, armies: Dictionary, cargo: Dictionary, ids: Dictionary, race: String) -> bool:
	if not ship is Dictionary or not ship.get("id") is String or ship.id.is_empty() or ids.has(ship.id): return false
	if not N.SHIPS.has(ship.get("type")) or not _count(ship.get("hp"), 1) or ship.hp > 100: return false
	if ship.type == "supply":
		if not _count(ship.get("stores")) or ship.stores > N.SUPPLY_STORES: return false
	elif ship.has("stores"): return false
	if not ship.get("cargo") is Dictionary: return false
	ids[ship.id] = true
	var used := 0
	for lid in ship.cargo:
		var l: Dictionary = armies.get(lid, {})
		if l.get("fleetId") != f.id or l.ownerId != f.ownerId or l.hexId != f.hexId: return false
		var row: Variant = ship.cargo[lid]
		if not row is Dictionary or row.is_empty(): return false
		if not cargo.has(lid): cargo[lid] = C.empty_units()
		for kind in row:
			if kind not in C.UNIT_TYPES or not _count(row[kind], 1) or row[kind] > N.SHIPS[ship.type].capacity: return false
			used += row[kind] * N.weight(kind, race)
			cargo[lid][kind] += row[kind]
	return used <= N.SHIPS[ship.type].capacity


static func _ports(s: Dictionary, tiles: Dictionary, owners: Dictionary) -> bool:
	var yards := {}
	for order in s.shipOrders:
		if not order is Dictionary or not owners.has(order.get("ownerId")) or not tiles.has(order.get("hexId")): return false
		if not N.SHIPS.has(order.get("type")) or not _count(order.get("monthsLeft"), 1) or order.monthsLeft > N.SHIPS[order.type].months: return false
		if N.SHIPS[order.type].get("race", owners[order.ownerId]) != owners[order.ownerId]: return false
		var key := "%s/%s" % [order.ownerId, order.hexId]
		if yards.has(key) or not H.is_coastal_hex(tiles[order.hexId], tiles): return false
		yards[key] = true
	for h: Dictionary in s.hexes:
		if h.has("npcPort") and not h.npcPort is bool: return false
		if h.has("npcShipyard") and (not _count(h.npcShipyard) or h.npcShipyard > 3): return false
		if h.has("npcNavalAcademy") and (not _count(h.npcNavalAcademy) or h.npcNavalAcademy > 3 or h.terrain == "ocean"): return false
		if h.has("npcWorks"):
			var works: Variant = h.npcWorks
			if not works is Dictionary or not works.get("ownerId") is String or not _count(works.get("monthsLeft"), 1): return false
			if works.get("type") not in ["trade_port", "shipyard", "naval_academy", "coastal_battery", "lighthouse"]: return false
		var op: Variant = h.get("outpost")
		if op is Dictionary and (op.has("voyage") or op.has("overseas")) and not TR.valid_voyage(op, h, tiles): return false
	return true


static func restore(s: Dictionary) -> bool:
	var tiles := TR.hex_index(s)
	var old: bool = not s.has("fleets") and not s.has("shipOrders") and not s.has("navySerial")
	if old:
		s["fleets"] = []
		s["shipOrders"] = []
		s["navySerial"] = 0
	if not s.get("fleets") is Array or not s.get("shipOrders") is Array or not _count(s.get("navySerial", 0)): return false
	var owners := {"player":s.race}
	for faction: Dictionary in s.factions:
		if faction.alive: owners[faction.id] = faction.race
	if not _ports(s, tiles, owners): return false
	# 学院失守不会抹掉已培养的将领。名额只在培养时检查。
	if not s.get_or_add("admirals", []) is Array: return false
	var ranks := {}
	var officers := {}
	for officer in s.admirals:
		if not officer is Dictionary or not owners.has(officer.get("ownerId")): return false
		if not officer.get("name") is String or officer.name.strip_edges().is_empty(): return false
		if not Academy.SPECIALTIES.has(officer.get("specialty")) or not _count(officer.get("xp")) or officer.xp > 8: return false
		var number := int(ranks.get(officer.ownerId, 0)) + 1
		if officer.get("id") != "admiral-%s-%d" % [officer.ownerId, number]: return false
		ranks[officer.ownerId] = number
		officers[officer.id] = officer.ownerId
	owners["pirates"] = "human"
	var team: Dictionary = s.get("colonists", {})
	if team.has("previousHexId"):
		if not tiles.has(team.previousHexId) or tiles[team.hexId].terrain != "ocean": return false
		if H.hex_distance(tiles[team.hexId], tiles[team.previousHexId]) != 1: return false
	if team.has("seaPlan"):
		if team.has("march") or not March.valid({"hexId":team.hexId, "march":team.seaPlan}, tiles): return false
		if tiles[team.hexId].terrain == "ocean" or tiles[team.seaPlan[0]].terrain != "ocean": return false
	var armies := {}
	for l: Dictionary in s.legions:
		if not l.id is String or armies.has(l.id) or not l.isEmbarked is bool: return false
		armies[l.id] = l
		if old and l.isEmbarked:
			if tiles[l.hexId].terrain == "ocean":
				l["legacyVoyage"] = true
			else:
				l.isEmbarked = false
				March.clear(l)
				l.movesLeft = mini(l.movesLeft, M.stats(l, s, false).mobility)
		if l.has("legacyVoyage") and (l.legacyVoyage != true or not l.isEmbarked or l.has("fleetId") or tiles[l.hexId].terrain != "ocean"): return false
		if l.has("landedTurn") and (not _count(l.landedTurn, 1) or l.landedTurn > s.turn): return false
		if l.has("boardMoves"):
			if not l.has("fleetId") or tiles[l.hexId].terrain == "ocean" or not l.boardMoves is Dictionary: return false
			for key in N.MOVE_KEYS:
				if not _count(l.boardMoves.get(key)): return false
			if l.boardMoves.domesticMovesLeft > C.DOMESTIC_MOVE_BONUS or l.boardMoves.roadMovesLeft > C.ROAD_MOVE_BONUS: return false
	var fleets := {}
	var ships := {}
	var cargo := {}
	var escort := false
	for f in s.fleets:
		if not f is Dictionary or not f.get("id") is String or f.id.is_empty() or fleets.has(f.id): return false
		if not f.get("name") is String or f.name.strip_edges().is_empty() or not owners.has(f.get("ownerId")): return false
		if not f.get("ships") is Array or f.ships.is_empty() or not tiles.has(f.get("hexId")): return false
		if not Battle.TACTICS.has(f.get("tactic")) or not _count(f.get("movesLeft")) or not _valid_route(f, tiles): return false
		if tiles[f.hexId].terrain != "ocean" and not N.port(s, f.hexId, f.ownerId, tiles): return false
		if f.has("admiralId"):
			if officers.get(f.admiralId) != f.ownerId: return false
			officers.erase(f.admiralId)
		for key in ["unloadedTurn", "assaultTurn", "fogTurn"]:
			if f.has(key) and (not _count(f[key], 1) or f[key] > s.turn): return false
		for key in ["unpaid", "escorting"]:
			if f.has(key) and not f[key] is bool: return false
		for ship in f.ships:
			if not _ship(ship, f, armies, cargo, ships, owners[f.ownerId]): return false
		if f.tactic == "fire_attack" and not N.fire_issue(f).is_empty(): return false
		if f.movesLeft > N.speed(f): return false
		if f.get("escorting", false):
			if escort or f.ownerId != "player" or not f.march.is_empty() or team.get("hexId") != f.hexId or not Battle.armed(f): return false
			escort = true
		fleets[f.id] = true
	# 新船、拆队共用递增序号。缺号旧快照按已有最大编号恢复，避免下次交付重号。
	var serial := int(s.get("navySerial", 0))
	for id: String in fleets:
		if id.begins_with("fleet-"): serial = maxi(serial, int(id.trim_prefix("fleet-")))
	for id: String in ships:
		if id.begins_with("ship-"): serial = maxi(serial, int(id.trim_prefix("ship-")))
	s["navySerial"] = serial
	for l: Dictionary in s.legions:
		if l.has("fleetId"):
			if not l.isEmbarked or not fleets.has(l.fleetId) or not cargo.has(l.id) or l.has("march") or l.marchTargetHexId != null: return false
			if H.legion_total_moves_left(l) != 0 or l.size != M.size_of(l.units): return false
			for kind in C.UNIT_TYPES:
				if cargo[l.id][kind] != l.units[kind]: return false
		elif l.isEmbarked and not l.get("legacyVoyage", false): return false
	return true
