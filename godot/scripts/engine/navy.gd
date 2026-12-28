class_name Navy
extends RefCounted

const C = preload("constants.gd")
const H = preload("hex_map.gd")
const M = preload("military.gd")

const Academy = preload("naval_academy.gd")
const ControlSea = preload("sea_control.gd")
const Tech = preload("tech.gd")
const SUPPLY_STORES := 4
const PATCH_HP := 12
const PATCH_LIMIT := 85

const SHIPS := {
	"sloop": {"name":"轻型帆船", "capacity":10, "fire":1, "armor":1, "speed":5, "cost":{"gold":24,"wood":14}, "months":1, "upkeep":1, "level":1,
		"desc":"视野 3 格，适合侦察、巡逻和护商。"},
	"galley": {"name":"桨帆战舰", "capacity":30, "fire":2, "armor":3, "speed":3, "cost":{"gold":45,"wood":24,"metal":4}, "months":2, "upkeep":2, "level":1,
		"desc":"接舷威力强，适合拦截和护送陆军。"},
	"ballista": {"name":"弩炮战舰", "capacity":15, "fire":4, "armor":2, "speed":3, "cost":{"gold":60,"wood":28,"metal":8}, "months":2, "upkeep":3, "level":2,
		"desc":"擅长远射。满耐久抵消 4 个百分点的抢滩惩罚。"},
	"heavy": {"name":"重型战舰", "capacity":50, "fire":5, "armor":5, "speed":2, "cost":{"gold":110,"wood":48,"metal":18}, "months":4, "upkeep":5, "level":3,
		"desc":"重甲远射。满耐久抵消 6 个百分点的抢滩惩罚。"},
	"transport": {"name":"运输舰", "capacity":120, "fire":0, "armor":1, "speed":3, "cost":{"gold":40,"wood":30}, "months":2, "upkeep":2, "level":1,
		"desc":"专职运兵，无法还击。沉船时该船乘员全部阵亡。"},
	"supply": {"name":"补给舰", "capacity":20, "fire":0, "armor":2, "speed":3, "cost":{"gold":72,"wood":36,"metal":6}, "months":2, "upkeep":3, "level":2,
		"desc":"携 4 份补给。海上每月用 1 份修补 1 艘船，耐久最多恢复 12 点，上限 85。停在己方通航港过月补满。"},
	"fireship": {"name":"火攻船", "capacity":0, "fire":1, "armor":1, "speed":4, "cost":{"gold":30,"wood":16,"metal":2}, "months":1, "upkeep":1, "level":1, "academy":1,
		"desc":"与其他战舰编队后可下令火攻，交战时消耗 1 艘，重创敌船。不能载兵。"},
	"large_transport": {"name":"大型运输舰", "capacity":280, "fire":0, "armor":2, "speed":3, "cost":{"gold":82,"wood":60,"metal":10}, "months":3, "upkeep":4, "level":2, "academy":1,
		"desc":"可载 280 名步兵或 35 门火炮。无火力，请编入护卫。"},
	"ironclad": {"name":"铁甲舰", "capacity":40, "fire":5, "armor":5, "speed":2, "cost":{"gold":165,"wood":28,"steel":18}, "months":5, "upkeep":7, "level":3, "requiredTech":"black_iron_armor",
		"desc":"黑铁装甲使本舰受到的伤害额外降低 20%，适合顶着岸炮封锁港口。"},
	"steam_gunboat": {"name":"蒸汽炮舰", "capacity":20, "fire":5, "armor":3, "speed":4, "cost":{"gold":155,"wood":24,"steel":10,"parts":8,"coal":10}, "months":4, "upkeep":7, "level":3, "requiredTech":"steam_power",
		"desc":"高速重炮远射。满耐久抵消 8 个百分点的抢滩惩罚。"},
	"royal": {"name":"皇家战舰", "capacity":40, "fire":4, "armor":4, "speed":3, "cost":{"gold":105,"wood":44,"metal":14}, "months":3, "upkeep":5, "level":2, "academy":1, "race":"human",
		"desc":"人类 · 与其他战舰编队齐射，全队远射伤害提升 15%，同类不叠加。"},
	"silvermoon": {"name":"银月舰", "capacity":15, "fire":3, "armor":2, "speed":6, "cost":{"gold":95,"wood":42,"metal":10}, "months":3, "upkeep":4, "level":2, "academy":1, "race":"elf",
		"desc":"精灵 · 视野 4 格，单独航行每月可走 6 格。混编仍按最慢舰船计速。"},
	"wavebreaker": {"name":"破浪舰", "capacity":60, "fire":4, "armor":5, "speed":3, "cost":{"gold":110,"wood":48,"metal":16}, "months":3, "upkeep":5, "level":2, "academy":1, "race":"giant",
		"desc":"巨人 · 冲撞接舷威力强，接近敌船时更容易突破护卫。"},
	"ghost": {"name":"幽灵舰", "capacity":25, "fire":3, "armor":3, "speed":4, "cost":{"gold":98,"wood":36,"metal":12}, "months":3, "upkeep":4, "level":2, "academy":1, "race":"undead",
		"desc":"亡灵 · 本队遇雾不减速。冬季或雾中擅长伏击，本舰远射伤害提升 50%。"},
}
const MOVE_KEYS := ["movesLeft", "domesticMovesLeft", "roadMovesLeft"]


# -1 为不可用，0 为可停泊但没有船厂。升级中的设施继续按原等级提供服务。
static func _port_level(s: Dictionary, hex_id: String, owner_id: String, tiles: Dictionary) -> int:
	var h: Dictionary = C.lookup(s.hexes, hex_id) if tiles.is_empty() else tiles.get(hex_id, {})
	if not H.is_domestic_hex(h, owner_id): return -1
	var active: bool = h.get("colony") == "sea"
	var level := 0
	if owner_id == "player":
		var d := C.lookup(s.get("districts", []), h.get("districtId"))
		if d.get("hexId") == hex_id:
			for b in d.buildings:
				if b.type == "trade_port" and int(b.activeLevel) > 0: active = true
				if b.type == "shipyard": level = int(b.activeLevel)
	else:
		active = active or bool(h.get("npcPort", false))
		level = int(h.get("npcShipyard", 0))
	if not active or not H.is_coastal_hex(h, s.hexes if tiles.is_empty() else tiles): return -1
	return level


static func port(s: Dictionary, hex_id: String, owner_id: String = "player", tiles: Dictionary = {}) -> bool:
	return _port_level(s, hex_id, owner_id, tiles) >= 0


static func yard(s: Dictionary, hex_id: String, owner_id: String = "player", tiles: Dictionary = {}) -> int:
	return maxi(0, _port_level(s, hex_id, owner_id, tiles))


static func weight(unit_type: String, race: String = "human") -> int:
	if unit_type in C.GUN_UNITS or unit_type == "golem": return 8
	if unit_type == "special": return 1 if race == "human" else 8
	if unit_type in C.AIR_UNIT_TYPES or unit_type in ["knight", "lancer"]: return 4
	if unit_type in ["cavalry", "dragoon"]: return 3
	if unit_type == "heavy_armor": return 2
	return 1


static func _race(s: Dictionary, owner_id: String) -> String:
	var owner: Dictionary = s if owner_id == "player" else C.lookup(s.factions, owner_id)
	return str(owner.get("race", "human"))


static func catalog(s: Dictionary, owner_id: String = "player") -> Array:
	var race := _race(s, owner_id)
	return SHIPS.keys().filter(func(id): return SHIPS[id].get("race", race) == race)


static func fire_issue(fleet: Dictionary) -> String:
	var fuel := false
	var escort := false
	for ship: Dictionary in fleet.ships:
		if ship.type == "fireship": fuel = true
		elif SHIPS[ship.type].fire > 0: escort = true
	if not fuel: return "火攻需要一艘火攻船"
	if not escort: return "火攻船须与其他有火力的战舰编队"
	return ""


static func _cost(units: Dictionary, race: String) -> int:
	var total := 0
	for kind in units:
		total += int(units[kind]) * weight(kind, race)
	return total


static func load_cost(s: Dictionary, legion: Dictionary) -> int:
	return _cost(legion.units, _race(s, str(legion.ownerId)))


static func capacity(fleet: Dictionary) -> int:
	var total := 0
	for ship in fleet.ships:
		if ship.hp > 0: total += int(SHIPS[ship.type].capacity)
	return total


static func _ship_load(ship: Dictionary, race: String) -> int:
	var total := 0
	for units in ship.cargo.values(): total += _cost(units, race)
	return total


static func used(s: Dictionary, fleet: Dictionary) -> int:
	var total := 0
	var race := _race(s, str(fleet.ownerId))
	for ship in fleet.ships: total += _ship_load(ship, race)
	return total


static func speed(fleet: Dictionary) -> int:
	var slowest := 0
	for ship in fleet.ships:
		var rate := int(SHIPS[ship.type].speed)
		if ship.hp > 0 and (slowest == 0 or rate < slowest): slowest = rate
	return slowest


static func passengers(s: Dictionary, fleet: Dictionary) -> Array:
	var armies := []
	for legion in s.legions:
		if legion.get("fleetId") == fleet.id: armies.append(legion)
	return armies


static func upkeep(s: Dictionary, owner_id: String = "player") -> int:
	var total := 0
	for fleet in s.get("fleets", []):
		if fleet.ownerId == owner_id:
			for ship in fleet.ships: total += int(SHIPS[ship.type].upkeep)
	return total


static func set_paid(s: Dictionary, owner_id: String, paid: bool) -> void:
	for fleet in s.get("fleets", []):
		if fleet.ownerId == owner_id: fleet["unpaid"] = not paid


static func _gold(s: Dictionary, owner_id: String) -> int:
	return int(s.resources.gold) if owner_id == "player" else int(C.lookup(s.factions, owner_id).get("treasury", 0))


static func _spend(s: Dictionary, owner_id: String, cost: Dictionary) -> void:
	if owner_id == "player":
		for key in cost: s.resources[key] -= cost[key]
	else:
		var owner := C.lookup(s.factions, owner_id)
		owner.treasury -= cost.gold


static func build_issue(s: Dictionary, hex_id: String, ship_type: String, owner_id: String = "player", tiles: Dictionary = {}) -> String:
	var info: Dictionary = SHIPS.get(ship_type, {})
	if info.is_empty(): return "舰种不存在"
	var level := _port_level(s, hex_id, owner_id, tiles)
	if level < 0: return "须在己方实控且已投产的沿海港口造船"
	if info.has("race") and info.race != _race(s, owner_id): return "本族不能建造" + info.name
	if level < info.level: return "建造%s需要本港 %d 级造船厂" % [info.name, info.level]
	if info.has("academy") and Academy.level(s, hex_id, owner_id, tiles) < info.academy:
		return "建造%s需要本港 %d 级海军学院" % [info.name, info.academy]
	if info.has("requiredTech"):
		var owner := s if owner_id == "player" else C.lookup(s.factions, owner_id)
		var tech := Tech.missing_tech(owner, info)
		if not tech.is_empty(): return "需要科技「%s」" % Tech.tech_name(tech)
	for order in s.get("shipOrders", []):
		if order.hexId == hex_id and order.ownerId == owner_id: return "本港船厂已有订单"
	if _gold(s, owner_id) < info.cost.gold: return "国库金币不足，需 %d 金" % info.cost.gold
	if owner_id == "player":
		var names := {"wood":"木材", "metal":"金属", "steel":"钢铁", "parts":"零件", "coal":"煤炭"}
		var missing := []
		for key: String in info.cost:
			var gap := int(info.cost[key]) - int(s.resources.get(key, 0))
			if gap > 0: missing.append("%s %d" % [names.get(key, key), gap])
		if not missing.is_empty(): return "材料不足，还缺" + "、".join(missing)
	return ""


static func _build(s: Dictionary, hex_id: String, ship_type: String, owner_id: String) -> Variant:
	var issue := build_issue(s, hex_id, ship_type, owner_id)
	if not issue.is_empty(): return {"error":issue}
	var info: Dictionary = SHIPS[ship_type]
	_spend(s, owner_id, info.cost)
	s.get_or_add("shipOrders", []).append({"ownerId":owner_id, "hexId":hex_id, "type":ship_type, "monthsLeft":info.months})
	return "%s开工建造%s，工期 %d 个月" % [C.lookup(s.hexes, hex_id).name, info.name, info.months]


# 每艘船的修理费按新造金币的一半乘以损伤比例，逐舰取整。
static func repair_cost(fleet: Dictionary) -> int:
	var total := 0
	for ship in fleet.ships:
		total += ceili(float(SHIPS[ship.type].cost.gold) * (100 - int(ship.hp)) / 200.0)
	return total


static func repair_issue(s: Dictionary, fleet: Dictionary, tiles: Dictionary = {}) -> String:
	if fleet.get("unpaid", false): return "上月未付清维护费，暂不能修理"
	if yard(s, fleet.hexId, fleet.ownerId, tiles) < 1: return "请先停靠己方设有造船厂的港口"
	var cost := repair_cost(fleet)
	if cost == 0: return "全舰队耐久已满"
	if _gold(s, fleet.ownerId) < cost: return "修理需要 %d 金" % cost
	return ""


static func _repair(s: Dictionary, fleet: Dictionary) -> Variant:
	var issue := repair_issue(s, fleet)
	if not issue.is_empty(): return {"error":issue}
	var cost := repair_cost(fleet)
	_spend(s, fleet.ownerId, {"gold":cost})
	for ship in fleet.ships: ship.hp = 100
	return "%s完成修理，花费 %d 金" % [fleet.name, cost]


static func _new_fleet(s: Dictionary, owner_id: String, hex_id: String, ships: Array) -> Dictionary:
	for ship: Dictionary in ships:
		if ship.type == "supply" and not ship.has("stores"): ship["stores"] = SUPPLY_STORES
	var serial := int(s.get("navySerial", 0)) + 1
	s["navySerial"] = serial
	# 标识全局唯一，番号在本国编列，避免从玩家第一支舰队推知迷雾中各国的造船量。
	var names := {}
	for other in s.get("fleets", []):
		if other.ownerId == owner_id: names[other.name] = true
	var prefix := "" if owner_id == "player" else str(C.lookup(s.factions, owner_id).get("shortName", ""))
	var number := 1
	while names.has(prefix + "第%d舰队" % number): number += 1
	var fleet := {"id":"fleet-%d" % serial, "name":prefix + "第%d舰队" % number, "ownerId":owner_id, "hexId":hex_id,
		"ships":ships, "march":[], "tactic":"balanced", "movesLeft":0}
	fleet.movesLeft = speed(fleet)
	s.get_or_add("fleets", []).append(fleet)
	return fleet


# 每艘补给舰单独携行储备。调拨只带走该船剩余物资，不按编队刷新。
static func supply_status(fleet: Dictionary) -> String:
	var stores := 0
	var limit := 0
	for ship: Dictionary in fleet.ships:
		if ship.type != "supply": continue
		stores += int(ship.stores)
		limit += SUPPLY_STORES
	if limit == 0: return ""
	var line := "海上补给 %d/%d" % [stores, limit]
	if fleet.get("unpaid", false): return line + " · 欠饷停用"
	if stores == 0: return line + " · 请在通航港过月补充"
	return line


static func _supply_month(s: Dictionary, fleet: Dictionary, notes: Array) -> void:
	if fleet.get("unpaid", false): return
	var tenders: Array = fleet.ships.filter(func(ship): return ship.type == "supply")
	if tenders.is_empty(): return
	var here := C.lookup(s.hexes, fleet.hexId)
	var repaired := 0
	var replenished := 0
	if here.terrain == "ocean":
		for supply: Dictionary in tenders:
			if supply.stores <= 0: continue
			var damaged := {}
			for ship: Dictionary in fleet.ships:
				if ship.hp < PATCH_LIMIT and (damaged.is_empty() or ship.hp < damaged.hp):
					damaged = ship
			if damaged.is_empty(): break
			var amount := mini(PATCH_HP, PATCH_LIMIT - int(damaged.hp))
			damaged.hp += amount
			supply.stores -= 1
			repaired += amount
	elif port(s, here.id, fleet.ownerId) and not ControlSea.blocked(s, here.id, fleet.ownerId):
		for supply: Dictionary in tenders:
			replenished += SUPPLY_STORES - int(supply.stores)
			supply.stores = SUPPLY_STORES
	if fleet.ownerId != "player" and not s.get("observer", false): return
	if replenished: notes.append("%s在%s补充 %d 份物资" % [fleet.name, here.name, replenished])
	if repaired: notes.append("%s航修恢复 %d 点耐久，%s" % [fleet.name, repaired, supply_status(fleet)])


static func month(s: Dictionary) -> Array:
	var notes := []
	var due := {}
	for fleet in s.get("fleets", []):
		fleet.movesLeft = speed(fleet)
		if fleet.ownerId in ["player", "pirates"]: continue
		var gold := int(due.get(fleet.ownerId, 0))
		for ship in fleet.ships: gold += int(SHIPS[ship.type].upkeep)
		due[fleet.ownerId] = gold
	for owner_id in due:
		var paid := mini(_gold(s, owner_id), due[owner_id])
		if paid > 0: _spend(s, owner_id, {"gold":paid})
		set_paid(s, owner_id, paid == due[owner_id])
	for f: Dictionary in s.get("fleets", []): _supply_month(s, f, notes)
	_refresh_board_moves(s)
	if s.get("shipOrders", []).is_empty(): return notes
	var tiles := {}
	for h in s.hexes: tiles[h.id] = h
	for order in s.shipOrders.duplicate():
		var info: Dictionary = SHIPS[order.type]
		if yard(s, order.hexId, order.ownerId, tiles) < info.level: continue
		if info.has("academy") and Academy.level(s, order.hexId, order.ownerId, tiles) < info.academy: continue
		order.monthsLeft -= 1
		if order.monthsLeft > 0: continue
		var ship := {"type":order.type, "hp":100, "cargo":{}}
		var fleet := _new_fleet(s, order.ownerId, order.hexId, [ship])
		ship["id"] = "ship-%d" % s.navySerial
		s.shipOrders.erase(order)
		if order.ownerId == "player":
			notes.append("%s的%s已下水，编入%s" % [tiles[order.hexId].name, info.name, fleet.name])
	return notes


# 装载计划只记每条船分到多少个各重量单位，确定可行后再落到军团和兵种。
static func _layout(rooms: Array, counts: Dictionary, reserved: Array = []) -> Array:
	var left := counts.duplicate()
	var layout := []
	for i in rooms.size():
		var free := int(rooms[i])
		var row := {}
		if not reserved.is_empty():
			row[3] = reserved[i]
			left[3] -= reserved[i]
			free -= 3 * int(reserved[i])
		for w in [8, 4, 3, 2, 1]:
			if row.has(w): continue
			var n := mini(left[w], floori(float(free) / float(w)))
			row[w] = n
			left[w] -= n
			free -= n * int(w)
		layout.append(row)
	for n in left.values():
		if n > 0: return []
	return layout


static func _slots(room: int) -> Vector3i:
	return Vector3i(room >> 3, room >> 2, room >> 1)


# 先装重兵偶尔会把空舱切碎。例如 15 和 10 两舱，要装 1 名胸甲骑兵、7 名骠骑兵。
# 只有 3 与其余重量不整除。尝试各舱分配的 3 点兵，保留足够的 8/4/2 点整位，
# 再从重到轻填充即可。不逐人枚举，也不把一门炮拆到两船。
static func _reserve_three(rooms: Array, reserved: Array, prefix: Array, misses: Array, size: int, need: int, spare: Vector3i) -> bool:
	if need == 0: return true
	# 从小船开始。每种整位可用于骑兵的总空间至多为富余整位加上各船的零头。
	var bound: Vector4i = prefix[size]
	if need > bound.x or 3 * need > mini(8 * spare.x + bound.y, mini(4 * spare.y + bound.z, 2 * spare.z + bound.w)):
		return false
	var i := size - 1
	var key := Vector4i(need, spare.x, spare.y, spare.z)
	if misses[i].has(key): return false
	var room := int(rooms[i])
	var maximum := mini(need, floori(float(room) / 3.0))
	var minimum := maxi(0, need - int(prefix[i].x))
	for n in range(maximum, minimum - 1, -1):
		var next := spare - _slots(room) + _slots(room - n * 3)
		if next.x < 0 or next.y < 0 or next.z < 0: continue
		if _reserve_three(rooms, reserved, prefix, misses, i, need - n, next):
			reserved[i] = n
			return true
	misses[i][key] = true
	return false


static func _fit(rooms: Array, counts: Dictionary) -> Array:
	var layout := _layout(rooms, counts)
	if not layout.is_empty() or counts[3] == 0: return layout
	var big := int(counts[8])
	var medium := 2 * big + int(counts[4])
	var spare := -Vector3i(big, medium, 2 * medium + int(counts[2]))
	var reserved := []
	var misses := []
	var prefix := [Vector4i.ZERO]
	for room: int in rooms:
		spare += _slots(room)
		reserved.append(0)
		misses.append({})
		prefix.append(prefix.back() + Vector4i(floori(float(room) / 3.0), room % 8, room % 4, room % 2))
	if spare.x < 0 or spare.y < 0 or spare.z < 0: return []
	if not _reserve_three(rooms, reserved, prefix, misses, rooms.size(), counts[3], spare): return []
	return _layout(rooms, counts, reserved)


static func _manifest(ships: Array, armies: Array, race: String, retain: bool) -> Dictionary:
	var ordered := ships.duplicate()
	ordered.sort_custom(func(a, b):
		var ca := int(SHIPS[a.type].capacity)
		var cb := int(SHIPS[b.type].capacity)
		return ca > cb if ca != cb else a.id < b.id)
	var rooms := []
	var manifest := {}
	var available := 0
	for ship in ordered:
		var room := int(SHIPS[ship.type].capacity) - (_ship_load(ship, race) if retain else 0)
		rooms.append(room)
		available += room
		manifest[ship.id] = ship.cargo.duplicate(true) if retain else {}
	var counts := {8:0, 4:0, 3:0, 2:0, 1:0}
	for army in armies:
		for kind in army.units:
			var w := weight(kind, race)
			counts[w] += int(army.units[kind])
			available -= w * int(army.units[kind])
	if available < 0: return {}
	var layout := _fit(rooms, counts)
	if layout.is_empty(): return {}
	for army in armies:
		for kind in C.UNIT_TYPES:
			var left := int(army.units.get(kind, 0))
			if left == 0: continue
			var w := weight(kind, race)
			for i in ordered.size():
				var n := mini(left, layout[i][w])
				if n == 0: continue
				var cargo: Dictionary = manifest[ordered[i].id]
				cargo.get_or_add(army.id, {})[kind] = n
				layout[i][w] -= n
				left -= n
				if left == 0: break
	return manifest


static func _board_plan(s: Dictionary, legion: Dictionary, fleet: Dictionary, tiles: Dictionary = {}) -> Dictionary:
	if legion.is_empty() or M.size_of(legion.units) == 0: return {"error":"军团尚无兵员"}
	if legion.get("isEmbarked", false): return {"error":"该军团已登船"}
	if fleet.is_empty() or fleet.ownerId != legion.ownerId: return {"error":"请选择本国舰队"}
	if fleet.has("escortRouteId"): return {"error":"请先解除商船护航"}
	if not port(s, legion.hexId, legion.ownerId, tiles): return {"error":"须先抵达己方实控且已投产的港口"}
	if fleet.hexId != legion.hexId:
		if port(s, fleet.hexId, fleet.ownerId, tiles):
			var here: Dictionary = C.lookup(s.hexes, fleet.hexId) if tiles.is_empty() else tiles[fleet.hexId]
			return {"error":"舰队停在%s，请把军团和舰队调到同一港口" % here.get("name", fleet.hexId)}
		return {"error":"舰队尚在港外，请先入港"}
	if fleet.get("unloadedTurn") == s.turn: return {"error":"本月已经卸载部队，下月方可再次装载"}
	var need := load_cost(s, legion)
	var free := capacity(fleet) - used(s, fleet)
	if need > free:
		var gap := need - free
		var suggestion := "可增派 %d 艘运输舰" % ceili(float(gap) / float(SHIPS.transport.capacity))
		if gap > SHIPS.transport.capacity and yard(s, fleet.hexId, fleet.ownerId, tiles) >= SHIPS.large_transport.level \
				and Academy.level(s, fleet.hexId, fleet.ownerId, tiles) >= SHIPS.large_transport.academy:
			suggestion = "可增派 %d 艘大型运输舰" % ceili(float(gap) / float(SHIPS.large_transport.capacity))
		if gap <= SHIPS.galley.capacity: suggestion = "可增派 1 艘桨帆战舰"
		if gap <= SHIPS.sloop.capacity: suggestion = "可增派 1 艘轻型帆船"
		return {"error":"需要 %d 运力，尚余 %d，还差 %d。%s" % [need, free, gap, suggestion]}
	var race := _race(s, legion.ownerId)
	var plan := _manifest(fleet.ships, [legion], race, true)
	# 优先保持已登船人员原位。仅当空舱分散且仍在港内，才尝试全队重排。
	if plan.is_empty() and free < capacity(fleet):
		plan = _manifest(fleet.ships, passengers(s, fleet) + [legion], race, false)
	if plan.is_empty(): return {"error":"空舱分散，部分重型单位在单舰上放不下。请增派运输舰或分兵"}
	return {"cargo":plan}


static func board_issue(s: Dictionary, legion: Dictionary, fleet: Dictionary, tiles: Dictionary = {}) -> String:
	return str(_board_plan(s, legion, fleet, tiles).get("error", ""))


static func _board(s: Dictionary, legion: Dictionary, fleet: Dictionary) -> Variant:
	var plan := _board_plan(s, legion, fleet)
	if plan.has("error"): return plan
	for ship in fleet.ships: ship.cargo = plan.cargo[ship.id]
	legion.isEmbarked = true
	legion["fleetId"] = fleet.id
	legion.erase("march")
	legion.marchTargetHexId = null
	legion["boardMoves"] = {}
	for key in MOVE_KEYS:
		legion.boardMoves[key] = int(legion.get(key, 0))
		legion[key] = 0
	return "%s登上%s，占用 %d 运力" % [legion.name, fleet.name, load_cost(s, legion)]


static func _refresh_board_moves(s: Dictionary) -> void:
	for legion in s.legions:
		if not legion.has("boardMoves"): continue
		var land := (legion as Dictionary).duplicate()
		land.isEmbarked = false
		land.erase("fleetId")
		land.forcedMarch = false
		var context := s.duplicate()
		context.season = C.get_season_by_month(int(s.month) % 12 + 1)
		var domestic: bool = legion.ownerId == "player" and not M.is_pure_air_legion(legion)
		legion.boardMoves = {
			"movesLeft":M.stats(land, context, false).mobility,
			"domesticMovesLeft":C.DOMESTIC_MOVE_BONUS if domestic else 0,
			"roadMovesLeft":C.ROAD_MOVE_BONUS if domestic else 0,
		}


static func can_cancel(s: Dictionary, legion: Dictionary, tiles: Dictionary = {}) -> bool:
	if not legion.has("boardMoves"): return false
	var fleet := C.lookup(s.fleets, legion.fleetId)
	return fleet.get("hexId") == legion.hexId and port(s, legion.hexId, legion.ownerId, tiles)


static func depart(s: Dictionary, fleet: Dictionary) -> void:
	for legion in passengers(s, fleet): legion.erase("boardMoves")


static func _remove_passenger(fleet: Dictionary, legion: Dictionary) -> void:
	for ship in fleet.ships: ship.cargo.erase(legion.id)
	legion.isEmbarked = false
	legion.erase("fleetId")
	legion.erase("boardMoves")


static func _cancel(s: Dictionary, legion: Dictionary) -> Variant:
	if not can_cancel(s, legion): return {"error":"仅可在登船后尚未离港时撤销"}
	for key in MOVE_KEYS: legion[key] = legion.boardMoves[key]
	_remove_passenger(C.lookup(s.fleets, legion.fleetId), legion)
	return "%s撤销登船，恢复原有机动" % legion.name


static func unload(s: Dictionary, fleet: Dictionary, legion: Dictionary, target_hex_id: String) -> void:
	_remove_passenger(fleet, legion)
	legion.hexId = target_hex_id
	for key in MOVE_KEYS: legion[key] = 0
	fleet["unloadedTurn"] = s.turn


# 抢滩失利后从各船原有清单中删减伤亡，绝不把幸存者移去另一艘船。
static func sync_cargo(s: Dictionary, fleet: Dictionary) -> void:
	var remaining := {}
	for legion in passengers(s, fleet): remaining[legion.id] = legion.units.duplicate()
	for ship in fleet.ships:
		for lid in ship.cargo.keys():
			var seated: Dictionary = ship.cargo[lid]
			var alive: Dictionary = remaining.get(lid, {})
			for kind in seated.keys():
				var n := mini(seated[kind], alive.get(kind, 0))
				if n == 0: seated.erase(kind)
				else:
					seated[kind] = n
					alive[kind] -= n
			if seated.is_empty(): ship.cargo.erase(lid)


# 仅扣除沉没舰船上已登记的人。其他舰船即使有空位，也不参与减损或救援。
static func sink(s: Dictionary, fleet: Dictionary, ship: Dictionary) -> Dictionary:
	var losses := C.empty_units()
	var hull := C.lookup(fleet.ships, ship.id)
	if hull.is_empty(): return {"lost":0, "units":losses}
	for lid in hull.cargo:
		var legion := C.lookup(s.legions, lid)
		for kind in hull.cargo[lid]:
			var n := int(hull.cargo[lid][kind])
			losses[kind] += n
			legion.units[kind] -= n
		legion.size = M.size_of(legion.units)
		if legion.size == 0:
			s.legions.erase(legion)
		else:
			legion.merge(M.recalculate_legion(legion, s), true)
	hull.hp = 0
	hull.cargo.clear()
	fleet.ships.erase(hull)
	if fleet.get("tactic") == "fire_attack" and not fire_issue(fleet).is_empty(): fleet.tactic = "balanced"
	return {"lost":M.size_of(losses), "units":losses}


static func _transfer(s: Dictionary, a: Dictionary, source: Dictionary) -> Variant:
	if not port(s, source.hexId, source.ownerId): return {"error":"舰队须停靠己方港口才能改编"}
	if source.has("escortRouteId"): return {"error":"请先解除商船护航"}
	var ids: Variant = a.get("shipIds")
	if not ids is Array or ids.is_empty(): return {"error":"请选择要调拨的舰船"}
	var moving := []
	var staying := []
	for ship in source.ships:
		if ids.has(ship.id): moving.append(ship)
		else: staying.append(ship)
	if moving.size() != ids.size(): return {"error":"舰船重复或不属于本舰队"}
	var target_id := str(a.get("targetFleetId", ""))
	var target := {}
	if target_id.is_empty():
		if staying.is_empty(): return {"error":"拆分后原舰队须保留至少一艘船"}
	else:
		target = C.lookup(s.fleets, target_id)
		if target.is_empty() or target.id == source.id or target.ownerId != source.ownerId or target.hexId != source.hexId:
			return {"error":"请选择同港的另一支己方舰队"}
		if target.has("escortRouteId"): return {"error":"请先解除商船护航"}
	var escort: bool = source.get("escorting", false)
	if escort and not staying.is_empty() and not staying.any(func(ship): return SHIPS[ship.type].fire > 0):
		return {"error":"请先解除护航或保留至少一艘战舰"}
	var manifest := {}
	if not staying.is_empty() and moving.any(func(ship): return not ship.cargo.is_empty()):
		manifest = _manifest(staying, passengers(s, source), _race(s, source.ownerId), false)
		if manifest.is_empty(): return {"error":"改编后原舰队无法装下所载部队，请先卸载或增派舰船"}
	# 在所有检查通过后再改动两队。并队时乘员随船，其余调拨只移动舰船。
	if target.is_empty(): target = _new_fleet(s, source.ownerId, source.hexId, moving)
	else: target.ships.append_array(moving)
	if staying.is_empty():
		if source.has("admiralId") and not target.has("admiralId"): target["admiralId"] = source.admiralId
		for army in passengers(s, source): army.fleetId = target.id
		if escort:
			target["escorting"] = true
			target.march = []
		s.fleets.erase(source)
	else:
		if not manifest.is_empty():
			for ship in staying: ship.cargo = manifest[ship.id]
			for ship in moving: ship.cargo = {}
		source.ships = staying
		if source.get("tactic") == "fire_attack" and not fire_issue(source).is_empty(): source.tactic = "balanced"
		source.movesLeft = mini(source.movesLeft, speed(source))
	target.movesLeft = mini(mini(target.movesLeft, source.movesLeft), speed(target))
	for key in ["assaultTurn", "unloadedTurn", "interceptTurn"]:
		if source.get(key) == s.turn: target[key] = s.turn
	if source.get("unpaid", false): target["unpaid"] = true
	return "%s向%s调拨 %d 艘舰船" % [source.name, target.name, moving.size()]


static func _rename(fleet: Dictionary, value: Variant) -> Variant:
	if not value is String: return {"error":"舰队名称必须是文字"}
	for i in value.length():
		var c: int = value.unicode_at(i)
		if c < 32 or (c >= 127 and c <= 159) or c == 0x2028 or c == 0x2029:
			return {"error":"舰队名称不能包含换行或控制字符"}
	var label: String = value.strip_edges()
	if label.is_empty() or label.length() > 24: return {"error":"舰队名称须为 1–24 个字符"}
	var old_name := str(fleet.name)
	fleet.name = label
	return "%s改名为「%s」" % [old_name, label]


# 调用方已复制游戏状态。NPC 与玩家使用同一套生产、运输、整编检查。
static func act(s: Dictionary, a: Dictionary, owner_id: String = "player") -> Variant:
	var kind := str(a.get("type", ""))
	if kind == "BUILD_SHIP": return _build(s, str(a.get("hexId", "")), str(a.get("shipType", "")), owner_id)
	var legion := {}
	if kind in ["BOARD_FLEET", "CANCEL_BOARD"]:
		legion = C.lookup(s.legions, a.get("legionId"))
		if legion.is_empty() or legion.ownerId != owner_id: return {"error":"请选择本国军团"}
		if kind == "CANCEL_BOARD": return _cancel(s, legion)
	var fleet := C.lookup(s.get("fleets", []), a.get("fleetId"))
	if fleet.is_empty() or fleet.ownerId != owner_id: return {"error":"请选择本国舰队"}
	match kind:
		"BOARD_FLEET": return _board(s, legion, fleet)
		"TRANSFER_SHIPS": return _transfer(s, a, fleet)
		"REPAIR_FLEET": return _repair(s, fleet)
		"RENAME_FLEET": return _rename(fleet, a.get("name"))
	return {"error":"未知舰队指令"}
