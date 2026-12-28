class_name NpcNavy
extends RefCounted

# 每国先在首府能调兵抵达的海岸经营一处军港。NPC 只抽象建设用料，
# 造船、调拨、登船、逐格航行和抢滩与玩家调用完全相同的规则。
const C = preload("constants.gd")
const H = preload("hex_map.gd")
const M = preload("military.gd")
const W = preload("war.gd")
const TR = preload("territory.gd")
const Navy = preload("navy.gd")
const Academy = preload("naval_academy.gd")
const Ops = preload("naval_ops.gd")
const Battle = preload("naval_battle.gd")
const ControlSea = preload("sea_control.gd")
const Pirates = preload("piracy.gd")
const HARBOR_LEVELS := {"shipyard":"npcShipyard", "coastal_battery":"npcBattery", "lighthouse":"npcLighthouse", "naval_academy":"npcNavalAcademy"}
# 五个月的桨帆舰航程。对已开战国家的军港作战，和近海殖民、索地的距离限制分开。
const BLOCKADE_RANGE := 15


# 反向记录本国各地前往集结地的第一步。海格不在路网内。
static func _approach(index: Dictionary, fid: String, start: String) -> Dictionary:
	var next := {start:start}
	var queue := [start]
	var i := 0
	while i < queue.size():
		var h: Dictionary = index[queue[i]]
		i += 1
		for id in H.get_neighbor_ids(h.q, h.r):
			if next.has(id): continue
			var nb: Dictionary = index.get(id, {})
			if nb.is_empty() or nb.terrain == "ocean" or W.controller_of(nb) != fid: continue
			next[id] = h.id
			queue.append(id)
	return next


static func _harbor(s: Dictionary, f: Dictionary, land: Array, index: Dictionary, notes: Array) -> Dictionary:
	var coast := []
	for h in land:
		if not H.is_domestic_hex(h, f.id) or not H.is_coastal_hex(h, index): continue
		if h.has("npcWorks"):
			var works: Dictionary = h.npcWorks
			if works.ownerId == f.id:
				works.monthsLeft -= 1
				if works.monthsLeft > 0: return h
				if works.type == "trade_port":
					h["npcPort"] = true
				else:
					var field: String = HARBOR_LEVELS[works.type]
					h[field] = int(h.get(field, 0)) + 1
				notes.append("%s的%s落成" % [h.name, C.BUILDING_DEFS[works.type].name])
			h.erase("npcWorks")
		coast.append(h)
	if coast.is_empty(): return {}
	var capital: Dictionary = index[f.capitalHexId]
	var home := _approach(index, f.id, capital.id)
	var best := {}
	var best_score := -INF
	for h in coast:
		var score := 5000 if home.has(h.id) else 0
		score += 500 * Navy.yard(s, h.id, f.id, index)
		if Navy.port(s, h.id, f.id, index): score += 100
		if h.nodeType == "port": score += 20
		score -= H.hex_distance(capital, h)
		if score > best_score:
			best = h
			best_score = score
	return best


static func _construct(f: Dictionary, port: Dictionary, kind: String, level: int, budget: Dictionary, notes: Array) -> void:
	var info: Dictionary = C.BUILDING_DEFS[kind]
	var price := ceili(float(info.cost.gold) * (float(info.upgradeMult3) if level == 3 else float(info.upgradeMult2) if level == 2 else 1.0))
	if f.treasury < price:
		budget["saving"] = maxi(budget.get("saving", 0), price)
		return
	f.treasury -= price
	port["npcWorks"] = {"type":kind, "ownerId":f.id, "monthsLeft":info.months + maxi(0, level - 2)}
	notes.append("在%s%s%s" % [port.name, "扩建" if level > 1 else "开建", info.name])


# 先保证船厂和护卫。平时培养舰长，商港先点灯，战时先架炮。
static func _coastal_works(s: Dictionary, f: Dictionary, port: Dictionary, enemies: Dictionary, budget: Dictionary, notes: Array) -> void:
	var available := int(f.treasury) - int(budget.get("saving", 0))
	if port.has("npcWorks") or s.turn < 12 or available < 120: return
	var busy: bool = s.get("seaRoutes", []).any(func(route): return route.ownerId == f.id and route.fromHexId == port.id)
	var kinds := ["lighthouse", "coastal_battery"] if busy and enemies.is_empty() else ["coastal_battery", "lighthouse"]
	kinds.insert(0 if not busy and enemies.is_empty() else 1, "naval_academy")
	var limit := 3 if f.tier == "empire" else 2 if f.tier == "kingdom" else 1
	for level in range(1, limit + 1):
		if level > 1 and (available < 300 or s.turn < 18 * level): break
		for kind in kinds:
			if int(port.get(HARBOR_LEVELS[kind], 0)) >= level: continue
			# 晋级后按实控学院总名额扩建，已有闲置名额就不重复投资。
			if kind == "naval_academy" and level > 1 and Academy.capacity(s, f.id) > Academy.roster(s, f.id).size(): continue
			_construct(f, port, kind, level, budget, notes)
			return


static func _assemble(s: Dictionary, f: Dictionary, docked: Array) -> Dictionary:
	if docked.is_empty(): return {}
	var fleet: Dictionary = docked[0]
	for source in docked.slice(1):
		Navy.act(s, {"type":"TRANSFER_SHIPS", "fleetId":source.id, "targetFleetId":fleet.id,
			"shipIds":source.ships.map(func(ship): return ship.id)}, f.id)
	if Navy.repair_cost(fleet) > 0:
		Navy.act(s, {"type":"REPAIR_FLEET", "fleetId":fleet.id}, f.id)
	return fleet


static func _fire(fleet: Dictionary) -> int:
	var n := 0
	for ship in fleet.get("ships", []):
		n += int(Navy.SHIPS[ship.type].fire)
	return n


static func _has_transport(fleet: Dictionary) -> bool:
	return fleet.get("ships", []).any(func(ship): return ship.type in ["transport", "large_transport"])


# 待命将领优先于新人。只在己港换将，专长相同则保留久经战阵的舰长。
static func _command(s: Dictionary, f: Dictionary, fleet: Dictionary, specialty: String, budget: Dictionary, notes: Array) -> void:
	if _fire(fleet) == 0: return
	var current := Academy.current(s, fleet)
	var best := current
	var roster := Academy.roster(s, f.id)
	for officer in roster:
		if not Academy.fleet_of(s, officer.id).is_empty(): continue
		if best.is_empty() or _command_score(officer, specialty) > _command_score(best, specialty): best = officer
	if (best.is_empty() or (best.specialty != specialty and best.xp < 3 and roster.size() == 1)) \
			and int(f.treasury) - int(budget.get("saving", 0)) >= Academy.TRAIN_COST + 60:
		var trained: Variant = Academy.act(s, {"type":"TRAIN_ADMIRAL", "hexId":fleet.hexId, "specialty":specialty}, f.id)
		if trained is String:
			notes.append(trained)
			best = Academy.roster(s, f.id).back()
	if best.is_empty(): return
	if best != current:
		if not current.is_empty():
			Academy.act(s, {"type":"RELIEVE_ADMIRAL", "fleetId":fleet.id}, f.id)
		var assigned: Variant = Academy.act(s, {"type":"ASSIGN_ADMIRAL", "fleetId":fleet.id, "admiralId":best.id}, f.id)
		if assigned is String: notes.append(assigned)
	if fleet.tactic != "fire_attack":
		var tactic := "boarding" if best.specialty == "boarding" else "ranged" if best.specialty == "gunnery" else "protect"
		if fleet.tactic != tactic: Ops.act(s, {"type":"FLEET_TACTIC", "fleetId":fleet.id, "tactic":tactic}, f.id)


static func _command_score(officer: Dictionary, specialty: String) -> int:
	return mini(8, int(officer.xp)) + (5 if officer.specialty == specialty else 0)


static func _prepare_fire(s: Dictionary, fleet: Dictionary, enemy: Dictionary = {}) -> void:
	if not enemy.is_empty() and (enemy.ownerId == "pirates" or _fire(enemy) < 2): return
	if not Navy.fire_issue(fleet).is_empty(): return
	Ops.act(s, {"type":"FLEET_TACTIC", "fleetId":fleet.id, "tactic":"fire_attack"}, fleet.ownerId)


static func _shore_score(s: Dictionary, h: Dictionary, distance: int) -> int:
	var score := -distance - int(h.garrisonPower)
	if h.get("npcPort", false) or h.get("colony") == "sea": score += 20
	for l in s.legions:
		if l.hexId == h.id and not l.isEmbarked: score -= int(l.size)
	return score


# 预估运力时把副本放到军港校验逐舰舱位。真正登船前仍须逐格走到同一座港口。
static func _fits(s: Dictionary, l: Dictionary, fleet: Dictionary, index: Dictionary) -> bool:
	if fleet.is_empty() or Navy.capacity(fleet) < Navy.load_cost(s, l): return false
	var preview := l.duplicate()
	preview.hexId = fleet.hexId
	return Navy.board_issue(s, preview, fleet, index).is_empty()


# 只提供可实装的近海索地目标。外交检查仍由战争模块执行，不扩大对玩家的宣战范围。
static func conquest_coasts(s: Dictionary, f: Dictionary, index: Dictionary) -> Dictionary:
	var coasts := {}
	if C.NPC_WAR_CHANCE.get(f.personality, 0.0) <= 0.0: return coasts
	var score := {}
	for fleet in s.get("fleets", []):
		if fleet.ownerId != f.id or fleet.get("unpaid", false) or fleet.has("npcHome") or fleet.has("escortRouteId") or not fleet.march.is_empty(): continue
		if not _has_transport(fleet) or _fire(fleet) == 0 or Navy.used(s, fleet) > 0: continue
		if Navy.yard(s, fleet.hexId, f.id, index) == 0: continue
		var home := _approach(index, f.id, fleet.hexId)
		if not s.legions.any(func(l):
			return l.ownerId == f.id and not l.isEmbarked and l.size > 0 and l.get("landedTurn") != s.turn \
				and home.has(l.hexId) and not M.is_pure_air_legion(l) and _fits(s, l, fleet, index)
		): continue
		var routes := TR.coast_routes(index, [index[fleet.hexId]], {}, C.NPC_SEA_VENTURE_RANGE)
		for id in routes:
			var h: Dictionary = index[id]
			if h.ownerId in [null, f.id, "player"] or h.get("occupierId") != null: continue
			var other := C.lookup(s.factions, h.ownerId)
			if not other.get("alive", false) or id == other.capitalHexId: continue
			if H.get_neighbor_ids(h.q, h.r).any(func(n): return home.has(n)): continue
			var value := _shore_score(s, h, routes[id])
			if not score.has(id): coasts.get_or_add(h.ownerId, []).append(id)
			score[id] = maxi(int(score.get(id, value)), value)
	for ids in coasts.values():
		ids.sort_custom(func(a, b): return score[a] > score[b] if score[a] != score[b] else a < b)
	return coasts


# 军港附近发生接触时，只应对己方视野内且海路连通的目标。
static func _threat(s: Dictionary, origin: Dictionary, enemies: Dictionary, index: Dictionary, guard: Dictionary) -> Dictionary:
	var strongest := {}
	var reach := {}
	var radius := 2 if guard.is_empty() else H.fleet_vision(guard)
	var fid: String = guard.get("ownerId", origin.ownerId)
	if origin.terrain != "ocean": radius = maxi(radius, 2 + int(origin.get("npcLighthouse", 0)))
	for fleet in s.get("fleets", []):
		if not enemies.has(fleet.ownerId) and fleet.ownerId != "pirates": continue
		var h: Dictionary = index[fleet.hexId]
		var distance := H.hex_distance(origin, h)
		if h.terrain != "ocean" or distance > maxi(3, radius): continue
		if distance > radius and not H.get_neighbor_ids(h.q, h.r).any(func(id):
			return H.is_domestic_hex(index.get(id, {}), fid)
		): continue
		if distance > 1:
			if guard.is_empty(): continue
			if reach.is_empty(): reach = Ops.reachable(s, guard, {"hexById":index})
			if not reach.has(h.id): continue
		if strongest.is_empty() or Battle.power(fleet) > Battle.power(strongest): strongest = fleet
	return strongest


# 对方已公开索取不接壤的海岸，守军可在外交博弈期驶到岸外。仍须同格且正式开战才交火。
static func _guard_posts(s: Dictionary, fid: String, index: Dictionary) -> Dictionary:
	var posts := {}
	for id in ControlSea.embargoes(s, fid, index): posts[id] = {}
	for war in W.wars(s):
		if war.defenderId != fid or war.goal.kind != "conquest": continue
		for id in war.goal.hexIds:
			var h: Dictionary = index.get(id, {})
			if not H.is_domestic_hex(h, fid) or not H.is_coastal_hex(h, index): continue
			if H.get_neighbor_ids(h.q, h.r).any(func(n): return index.get(n, {}).get("ownerId") == war.attackerId): continue
			posts[id] = index.get(W.capital_of(s, war.attackerId), {})
	return posts


static func _defend(s: Dictionary, fleet: Dictionary, port: Dictionary, index: Dictionary, posts: Dictionary, notes: Array) -> bool:
	for id in posts:
		var coast: Dictionary = index[id]
		if H.hex_distance(port, coast) > C.NPC_SEA_VENTURE_RANGE + 1: continue
		var best := ""
		var least := 2147483647
		var besiegers := ControlSea.blockaders(s, id, fleet.ownerId)
		for neighbor in H.get_neighbor_ids(coast.q, coast.r):
			if index.get(neighbor, {}).get("terrain") != "ocean": continue
			if not besiegers.is_empty():
				var enemy := C.lookup(besiegers, neighbor, "hexId")
				if enemy.is_empty() or Battle.power(enemy) > Battle.power(fleet): continue
			var plan := Ops.route(s, fleet, neighbor, [], {"hexById":index})
			if plan.has("error") or plan.path.size() > C.NPC_SEA_VENTURE_RANGE: continue
			# 用公开的敌方首府估算来袭方向，不读取视野外的舰队航线。
			var score: int = plan.path.size()
			if not posts[id].is_empty(): score += 3 * H.hex_distance(index[neighbor], posts[id])
			if score >= least: continue
			best = neighbor
			least = score
		if best.is_empty(): continue
		fleet["npcHome"] = port.id
		fleet["npcGuard"] = id
		if not besiegers.is_empty(): _prepare_fire(s, fleet, C.lookup(besiegers, best, "hexId"))
		if _sail(s, fleet, best, notes):
			if fleet.hexId == best: _patrol(s, fleet, notes)
			return true
		fleet.erase("npcHome")
		fleet.erase("npcGuard")
	return false


# 空余预算才追求重舰和特种船。已在役的同型舰不重复订购，未研究的舰种不能挡住后续选项。
static func _upgrade(s: Dictionary, f: Dictionary, port: Dictionary, level: int, fleet: Dictionary,
		available: int, plan: Dictionary, need_guns: bool) -> String:
	var candidates := []
	if level >= 2:
		if not need_guns:
			if int(plan.get("load", 0)) > Navy.capacity(fleet): candidates.append("large_transport")
			if plan.get("distant", false): candidates.append("supply")
		if int(port.get("npcNavalAcademy", 0)) > 0:
			for kind in Navy.catalog(s, f.id):
				if Navy.SHIPS[kind].has("race"): candidates.append(kind)
		if level >= 3:
			# 远征偏好高速炮舰，封锁敌港优先重甲。国库充足时才同时养两艘工业舰。
			var industrial := ["steam_gunboat", "ironclad"] if plan.get("distant", false) else ["ironclad", "steam_gunboat"]
			if available >= 350 or not fleet.ships.any(func(ship): return ship.type in industrial):
				candidates.append_array(industrial)
	if not need_guns and plan.get("war", false): candidates.append("fireship")
	for kind in candidates:
		if available < Navy.SHIPS[kind].cost.gold or fleet.ships.any(func(ship): return ship.type == kind): continue
		if Navy.build_issue(s, port.id, kind, f.id).is_empty(): return kind
	return ""


static func _produce(s: Dictionary, f: Dictionary, port: Dictionary, level: int, fleet: Dictionary, need: int,
		guard: int, budget: Dictionary, notes: Array, plan: Dictionary = {}) -> void:
	if s.get("shipOrders", []).any(func(o): return o.hexId == port.id and o.ownerId == f.id): return
	var capacity := 0 if fleet.is_empty() else Navy.capacity(fleet)
	var fire := _fire(fleet)
	var kind := ""
	var available := int(f.treasury) - int(budget.get("saving", 0)) - 60
	if need > 0 and (not _has_transport(fleet) or (capacity < need and fire > 0)):
		kind = "transport"
		if need - capacity > Navy.SHIPS.transport.capacity and available >= Navy.SHIPS.large_transport.cost.gold \
				and Navy.build_issue(s, port.id, "large_transport", f.id).is_empty():
			kind = "large_transport"
	else:
		var need_guns := fire < guard or (guard >= ControlSea.BLOCKADE_FIRE and not ControlSea.can_blockade(fleet))
		if fire > 0 and available > 0:
			kind = _upgrade(s, f, port, level, fleet, available, plan, need_guns)
		if kind.is_empty() and need_guns:
			kind = "heavy" if level == 3 else "ballista" if level == 2 else "galley" if guard >= 2 else "sloop"
	if kind.is_empty(): return
	var price := int(Navy.SHIPS[kind].cost.gold)
	if f.treasury < price:
		budget["saving"] = maxi(budget.get("saving", 0), price)
		return
	var result: Variant = Navy.act(s, {"type":"BUILD_SHIP", "hexId":port.id, "shipType":kind}, f.id)
	if result is String: notes.append(result)


# 有守军的飞地已经得到保护。和平时不重复调兵，交战时优先收复失地或进攻不接壤的战争目标。
static func _target(s: Dictionary, f: Dictionary, index: Dictionary, port: Dictionary, home: Dictionary,
		land: Array, armies: Array, enemies: Dictionary, goals: Dictionary) -> Dictionary:
	var defended := home.duplicate()
	for l in armies:
		if not l.isEmbarked and not defended.has(l.hexId) and W.controller_of(index[l.hexId]) == f.id:
			defended.merge(_approach(index, f.id, l.hexId))
	var isolated := land.any(func(h): return not defended.has(h.id) and W.controller_of(h) == f.id)
	if enemies.is_empty() and not isolated: return {}
	var best := {}
	var best_score := -INF
	# 主动索地限近海，支援飞地和争夺既定的战争目标可以远航。
	var distant := isolated or goals.keys().any(func(id):
		return not home.has(id) and index.has(id) and H.is_coastal_hex(index[id], index) and H.hex_distance(index[id], port) > C.NPC_SEA_VENTURE_RANGE
	)
	var routes := TR.coast_routes(index, [port], {}, -1 if distant else C.NPC_SEA_VENTURE_RANGE)
	for id in routes:
		var h: Dictionary = index[id]
		if defended.has(id) or h.ownerId == null: continue
		var ctrl := W.controller_of(h)
		var hostile := enemies.has(ctrl)
		if not hostile and ctrl != f.id: continue
		if hostile and routes[id] > C.NPC_SEA_VENTURE_RANGE and not goals.has(id): continue
		# 本土接壤处由陆军直接处置，不抢占其进攻机会。
		if hostile and H.get_neighbor_ids(h.q, h.r).any(func(n): return home.has(n)): continue
		var score := _shore_score(s, h, routes[id])
		if hostile: score += 150
		if hostile and h.ownerId == f.id: score += 1000
		if goals.has(h.id): score += 800
		if score > best_score or (score == best_score and id < best.id):
			best_score = score
			best = h
	return best


static func _expedition(s: Dictionary, fleet: Dictionary, armies: Array, home: Dictionary, acted: Dictionary,
		target: Dictionary, index: Dictionary) -> Dictionary:
	var choice := {}
	var ready := false
	for l in armies:
		if not home.has(l.hexId) or acted.has(l.id) or int(l.size) <= 0 or M.is_pure_air_legion(l): continue
		var fits := _fits(s, l, fleet, index)
		if ready and not fits: continue
		if choice.is_empty() or (fits and not ready) or (l.size > choice.size if target.ownerId != l.ownerId else l.size < choice.size):
			choice = l
			ready = fits
	return choice


# 确认能抵达目标岸边的海格后才登船，不把敌港或普通陆地当作舰队航点。
static func _approach_sea(s: Dictionary, fleet: Dictionary, target: Dictionary, index: Dictionary) -> String:
	if Navy.port(s, target.id, fleet.ownerId, index):
		if fleet.hexId == target.id or not Ops.route(s, fleet, target.id, [], {"hexById":index}).has("error"): return target.id
		return ""
	var start: Dictionary = index[fleet.hexId]
	var ids := H.get_neighbor_ids(target.q, target.r).filter(func(id): return index.get(id, {}).get("terrain") == "ocean")
	ids.sort_custom(func(a, b): return H.hex_distance(start, index[a]) < H.hex_distance(start, index[b]))
	for id in ids:
		if id == start.id or not Ops.route(s, fleet, id, [], {"hexById":index}).has("error"): return id
	return ""


static func _sail(s: Dictionary, fleet: Dictionary, id: String, notes: Array) -> bool:
	if id.is_empty(): return false
	var result: Variant = Ops.act(s, {"type":"SAIL_FLEET", "fleetId":fleet.id, "targetHexId":id}, fleet.ownerId)
	if result is Dictionary: return false
	notes.append(result)
	return true


static func _patrol(s: Dictionary, fleet: Dictionary, notes: Array) -> void:
	if fleet.ships.is_empty() or fleet.movesLeft <= 0 or fleet.get("patrolling", false): return
	var result: Variant = ControlSea.act(s, {"type":"PATROL_FLEET", "fleetId":fleet.id}, fleet.ownerId)
	if result is String: notes.append(result)


static func _raid_here(s: Dictionary, fleet: Dictionary, index: Dictionary, notes: Array) -> bool:
	if fleet.ships.is_empty() or not index[fleet.hexId].has("pirateLair"): return false
	var result: Variant = Pirates.act(s, {"type":"RAID_PIRATE_BASE", "fleetId":fleet.id, "targetHexId":fleet.hexId}, fleet.ownerId)
	if not result is String: return false
	notes.append(result)
	return true


# 没有远征任务时短期出港巡逻。只主动清剿侦察范围内、本月能抵达的巢穴。
static func _watch(s: Dictionary, fleet: Dictionary, port: Dictionary, index: Dictionary, notes: Array) -> void:
	if s.turn < 16 or (s.turn + fleet.ownerId.hash()) % 8 != 0 or _fire(fleet) < 2: return
	var sight := maxi(H.fleet_vision(fleet), 2 + int(port.get("npcLighthouse", 0)))
	var reach := Ops.reachable(s, fleet, {"hexById":index})
	var goal := ""
	for id in reach:
		if not index[id].has("pirateLair") or reach[id] > sight: continue
		if not s.fleets.any(func(other): return other.hexId == id and Battle.power(other) > Battle.power(fleet)):
			goal = id
			break
	if goal.is_empty():
		for route in s.get("seaRoutes", []):
			if route.ownerId == fleet.ownerId and route.fromHexId == port.id:
				goal = route.path[1]
				break
	if goal.is_empty():
		for id in H.get_neighbor_ids(port.q, port.r):
			if reach.has(id) and index[id].terrain == "ocean":
				goal = id
				break
	if not _sail(s, fleet, goal, notes) or fleet.ships.is_empty(): return
	fleet["npcHome"] = port.id
	if _raid_here(s, fleet, index, notes): return
	if fleet.hexId == goal:
		fleet["npcWatchUntil"] = s.turn + 2
		_patrol(s, fleet, notes)


static func _breakout(s: Dictionary, fleet: Dictionary, enemies: Array, notes: Array) -> bool:
	var target: Dictionary = enemies[0]
	for enemy in enemies:
		if Battle.power(enemy) < Battle.power(target): target = enemy
	if Battle.power(fleet) < Battle.power(target): return false
	var home: String = fleet.hexId
	_prepare_fire(s, fleet, target)
	var result: Variant = ControlSea.act(s, {"type":"BREAK_BLOCKADE", "fleetId":fleet.id, "targetFleetId":target.id}, fleet.ownerId)
	if not result is String: return false
	if not fleet.ships.is_empty() and fleet.hexId != home: fleet["npcHome"] = home
	notes.append(result)
	return true


# 在陆战僵持或缺少可登陆兵力时优先封锁通商港。只从连通的海域选择合法的交战国港口。
static func _blockade_target(s: Dictionary, port: Dictionary, enemies: Dictionary, index: Dictionary, limit := BLOCKADE_RANGE) -> Dictionary:
	var best := {}
	var highest := -INF
	var routes := TR.coast_routes(index, [port], {}, limit)
	for id in routes:
		var h: Dictionary = index[id]
		if not enemies.has(h.ownerId) or not Navy.port(s, id, h.ownerId, index) or ControlSea.blocked(s, id, h.ownerId): continue
		var score := -int(routes[id])
		for route in s.get("seaRoutes", []):
			if route.fromHexId == id or route.toHexId == id: score += int(route.value)
		if score > highest:
			highest = score
			best = h
	return best


# 封锁自抵达并成功下令起持续三个月。目标港易手、议和、火力损失或被驱离后撤回。
static func _hold_blockade(s: Dictionary, fleet: Dictionary, index: Dictionary, notes: Array) -> bool:
	var port: Dictionary = index[fleet.npcBlockade]
	if not ControlSea.can_blockade(fleet) or not ControlSea.hostile_port(s, fleet, port.id, index): return false
	if fleet.has("npcWatchUntil"): return s.turn < fleet.npcWatchUntil and ControlSea.active(s, fleet, index)
	if not fleet.march.is_empty(): return true
	if H.hex_distance(index[fleet.hexId], port) != 1:
		# 途中获胜或截获商船也会中止航线。若任务仍在，重排下一月的航程，不跳过本月的停航。
		var approach := _approach_sea(s, fleet, port, index)
		if approach.is_empty(): return false
		var plan := Ops.route(s, fleet, approach, [], {"hexById":index})
		if plan.has("error"): return false
		fleet.march = plan.path
		return true
	if fleet.movesLeft <= 0: return true
	var result: Variant = ControlSea.act(s, {"type":"BLOCKADE_PORT", "fleetId":fleet.id, "targetHexId":port.id}, fleet.ownerId)
	if not result is String: return false
	fleet["npcWatchUntil"] = s.turn + 3
	notes.append(result)
	return true


static func _besiege(s: Dictionary, fleet: Dictionary, port: Dictionary, target: Dictionary, index: Dictionary, notes: Array) -> bool:
	var approach := _approach_sea(s, fleet, target, index)
	if approach.is_empty(): return false
	fleet["npcBlockade"] = target.id
	# 敌港封锁舰主动备战，航行中遭巡逻拦截也能先放火。运兵时仍以保护乘员为先。
	_prepare_fire(s, fleet)
	if fleet.hexId != approach and not _sail(s, fleet, approach, notes):
		fleet.erase("npcBlockade")
		return false
	if fleet.ships.is_empty(): return true
	fleet["npcHome"] = port.id
	if not fleet.has("npcBlockade") or not _hold_blockade(s, fleet, index, notes):
		_return(s, fleet, port, index, notes)
	return true


# 母港失守或航路断绝时，只在连通的海域寻找避风港。没有港口仍可就近送回本国海岸。
static func _shelter(s: Dictionary, fleet: Dictionary, index: Dictionary) -> Dictionary:
	var here: Dictionary = index[fleet.hexId]
	if Navy.port(s, here.id, fleet.ownerId, index): return here
	var routes := TR.coast_routes(index, [here])
	var shore := {}
	for id in routes:
		if not H.is_domestic_hex(index[id], fleet.ownerId): continue
		if ControlSea.blocked(s, id, fleet.ownerId): continue
		if Navy.port(s, id, fleet.ownerId, index): return index[id]
		if shore.is_empty(): shore = index[id]
	return shore if not Navy.passengers(s, fleet).is_empty() else {}


static func _return(s: Dictionary, fleet: Dictionary, port: Dictionary, index: Dictionary, notes: Array) -> void:
	if fleet.tactic == "fire_attack": fleet.tactic = "balanced"
	if fleet.has("blockadeHexId"): ControlSea.act(s, {"type":"LIFT_BLOCKADE", "fleetId":fleet.id}, fleet.ownerId)
	if fleet.get("patrolling", false): ControlSea.act(s, {"type":"PATROL_FLEET", "fleetId":fleet.id}, fleet.ownerId)
	fleet.erase("npcBlockade")
	fleet.erase("npcWatchUntil")
	fleet.erase("npcLanding")
	fleet.erase("npcGuard")
	fleet.erase("npcHome")
	var dest := port
	if not port.is_empty() and Navy.passengers(s, fleet).is_empty():
		for enemy in ControlSea.blockaders(s, port.id, fleet.ownerId):
			if Battle.power(fleet) < Battle.power(enemy): continue
			_prepare_fire(s, fleet, enemy)
			if not _sail(s, fleet, enemy.hexId, notes): continue
			fleet["npcHome"] = port.id
			fleet["npcGuard"] = port.id
			return
	if dest.is_empty() or not Navy.port(s, dest.id, fleet.ownerId, index) or (
			fleet.hexId != dest.id and Ops.route(s, fleet, dest.id, [], {"hexById":index}).has("error")):
		dest = _shelter(s, fleet, index)
	if dest.is_empty(): return
	var dock := Navy.port(s, dest.id, fleet.ownerId, index)
	var goal := str(dest.id) if dock else _approach_sea(s, fleet, dest, index)
	if fleet.hexId != goal:
		fleet["npcHome" if dock else "npcLanding"] = dest.id
		_sail(s, fleet, goal, notes)
		if fleet.ships.is_empty() or fleet.hexId != goal: return
	fleet.erase("npcHome")
	fleet.erase("npcLanding")
	if not Navy.passengers(s, fleet).is_empty():
		var res: Variant = Ops.act(s, {"type":"LAND_FLEET", "fleetId":fleet.id, "targetHexId":dest.id}, fleet.ownerId)
		if res is String: notes.append(res)


# 月初已由航行引擎逐格推进。这里处理抵达、遭遇中断、和谈改道以及登陆后的返航。
static func _continue(s: Dictionary, fleet: Dictionary, port: Dictionary, index: Dictionary, enemies: Dictionary, notes: Array) -> void:
	var target: Dictionary = index.get(fleet.get("npcLanding"), {})
	var home: Dictionary = index.get(fleet.get("npcHome"), {})
	if home.is_empty() or not Navy.port(s, home.id, fleet.ownerId, index): home = port
	if fleet.has("npcBlockade") or fleet.has("npcWatchUntil"):
		if fleet.has("npcBlockade"):
			if (home.is_empty() or not ControlSea.blocked(s, home.id, fleet.ownerId)) and _hold_blockade(s, fleet, index, notes): return
		elif s.turn < fleet.npcWatchUntil and enemies.is_empty() and fleet.get("patrolling", false):
			if _raid_here(s, fleet, index, notes): fleet.erase("npcWatchUntil")
			return
		fleet.march = []
		_return(s, fleet, home, index, notes)
		return
	if fleet.has("npcGuard"):
		var guard: Dictionary = index[fleet.npcGuard]
		if fleet.npcGuard in _guard_posts(s, fleet.ownerId, index) and _fire(fleet) > 0:
			if not fleet.march.is_empty(): return
			var here: Dictionary = index[fleet.hexId]
			if here.terrain == "ocean" and H.hex_distance(here, guard) == 1:
				var threat := _threat(s, here, enemies, index, fleet)
				if threat.is_empty():
					_patrol(s, fleet, notes)
					return
				if Battle.power(fleet) >= Battle.power(threat):
					if fleet.movesLeft > 0:
						_prepare_fire(s, fleet, threat)
						_sail(s, fleet, threat.hexId, notes)
					return
		fleet.march = []
		_return(s, fleet, home, index, notes)
		return
	var ctrl := W.controller_of(target)
	if (ctrl != fleet.ownerId and (not enemies.has(ctrl) or _fire(fleet) == 0)) or Navy.passengers(s, fleet).is_empty():
		target = {}
	if not fleet.march.is_empty():
		if not target.is_empty() or (not home.is_empty() and fleet.march.back() == home.id): return
		Ops.act(s, {"type":"CANCEL_SAIL", "fleetId":fleet.id}, fleet.ownerId)
	if target.is_empty() and _raid_here(s, fleet, index, notes): return
	if not target.is_empty():
		var dock := Navy.port(s, target.id, fleet.ownerId, index)
		if fleet.hexId != target.id and (dock or H.hex_distance(index[fleet.hexId], target) > 1):
			var approach := _approach_sea(s, fleet, target, index)
			if approach.is_empty():
				_return(s, fleet, home, index, notes)
				return
			_sail(s, fleet, approach, notes)
			if fleet.ships.is_empty() or fleet.hexId != approach: return
		var result: Variant = Ops.act(s, {"type":"LAND_FLEET", "fleetId":fleet.id, "targetHexId":target.id}, fleet.ownerId)
		if result is String: notes.append(result)
		# 成功抢滩后可用原护卫压制同一片海域的敌军港。仍载有败军时先送回本土。
		if enemies.has(ctrl) and not home.is_empty() and Navy.passengers(s, fleet).is_empty() and ControlSea.can_blockade(fleet):
			var blockade := _blockade_target(s, index[fleet.hexId], enemies, index, C.NPC_SEA_VENTURE_RANGE)
			if not blockade.is_empty() and _besiege(s, fleet, home, blockade, index, notes): return
	_return(s, fleet, home, index, notes)


static func step(s: Dictionary, f: Dictionary, index: Dictionary, land: Array, armies: Array, enemies: Dictionary,
		goals: Dictionary, budget: Dictionary) -> Dictionary:
	var notes := []
	var acted := {}
	var result := {"notes":notes, "acted":acted}
	for army in armies:
		if army.isEmbarked or army.get("landedTurn") == s.turn: acted[army.id] = true
	var upkeep := 0
	for h in land:
		if not H.is_domestic_hex(h, f.id): continue
		for kind in ["coastal_battery", "lighthouse", "naval_academy"]:
			var level := int(h.get(HARBOR_LEVELS[kind], 0))
			if level > 0: upkeep += level * int(C.BUILDING_DEFS[kind].upkeepGold)
	f.treasury -= mini(upkeep, maxi(0, int(f.treasury)))
	var port := _harbor(s, f, land, index, notes)
	var docked := []
	var deployed := false
	for fleet in s.get("fleets", []).duplicate():
		if fleet.ownerId != f.id or fleet.has("escortRouteId"): continue
		# 护商舰可能停在副港。优先在实际驻港突围，否则常规返航会被本港封锁一直拒绝。
		if fleet.hexId != port.get("id") and index[fleet.hexId].terrain != "ocean" and fleet.movesLeft > 0:
			var local := ControlSea.blockaders(s, fleet.hexId, f.id)
			if not local.is_empty() and _breakout(s, fleet, local, notes): continue
		if fleet.has("npcHome") or fleet.has("npcLanding") or fleet.hexId != port.get("id") or not Navy.passengers(s, fleet).is_empty():
			_continue(s, fleet, port, index, enemies, notes)
			# 一支失去母港、滞留其他海域的舰队不应占住新港的船厂与发兵机会。
			if fleet.ships.is_empty(): continue
			if not port.is_empty() and fleet.get("npcHome") == port.id: deployed = true
		if fleet.hexId == port.get("id") and fleet.march.is_empty() and Navy.passengers(s, fleet).is_empty():
			docked.append(fleet)
	budget["saving"] = int(budget.get("saving", 0)) + Navy.upkeep(s, f.id) + upkeep
	if port.is_empty(): return result
	var level := Navy.yard(s, port.id, f.id, index)
	if port.has("npcWorks") and level == 0: return result
	if not Navy.port(s, port.id, f.id, index):
		_construct(f, port, "trade_port", 1, budget, notes)
		return result
	if level == 0:
		_construct(f, port, "shipyard", 1, budget, notes)
		return result
	var besiegers := ControlSea.blockaders(s, port.id, f.id)
	if deployed and besiegers.is_empty():
		_coastal_works(s, f, port, enemies, budget, notes)
		return result
	var fleet := _assemble(s, f, docked)
	var ready: bool = not fleet.is_empty() and fleet.get("unloadedTurn") != s.turn and fleet.movesLeft > 0
	var specialty := "boarding" if f.race == "giant" else "gunnery"
	if not besiegers.is_empty():
		_command(s, f, fleet, specialty, budget, notes)
		if ready and _breakout(s, fleet, besiegers, notes): return result
		var reinforce := 0
		for enemy in besiegers: reinforce += _fire(enemy)
		_produce(s, f, port, level, fleet, 0, mini(16, reinforce + 2), budget, notes)
		_coastal_works(s, f, port, enemies, budget, notes)
		return result
	var threat := _threat(s, port, enemies, index, fleet)
	if ready and _fire(fleet) > 0:
		if not threat.is_empty() and Battle.power(fleet) >= Battle.power(threat):
			_command(s, f, fleet, specialty, budget, notes)
			_prepare_fire(s, fleet, threat)
			fleet["npcHome"] = port.id
			if _sail(s, fleet, threat.hexId, notes):
				_raid_here(s, fleet, index, notes)
				return result
			fleet.erase("npcHome")
		if threat.is_empty():
			var posts := _guard_posts(s, f.id, index)
			if not posts.is_empty():
				_command(s, f, fleet, specialty, budget, notes)
				if _defend(s, fleet, port, index, posts, notes): return result
	var home := _approach(index, f.id, port.id)
	var target := _target(s, f, index, port, home, land, armies, enemies, goals)
	var army := {} if target.is_empty() else _expedition(s, fleet, armies, home, acted, target, index)
	_command(s, f, fleet, specialty if army.is_empty() else "guard", budget, notes)
	var blockade := {}
	if not enemies.is_empty() and threat.is_empty() and (army.is_empty() or not _fits(s, army, fleet, index)):
		blockade = _blockade_target(s, port, enemies, index)
		if ready and not blockade.is_empty() and ControlSea.can_blockade(fleet) and _besiege(s, fleet, port, blockade, index, notes):
			return result
	var guard := 1 if enemies.is_empty() and f.tier not in ["kingdom", "empire"] else 2
	guard = maxi(guard, mini(12, _fire(threat) + 1))
	var need := int(Navy.SHIPS.transport.capacity)
	var largest := 0
	if army.is_empty() and int(s.turn) >= C.NPC_WAR_START_TURN and (f.tier in ["kingdom", "empire"] or f.personality in ["expansionist", "zealot"]):
		# 有海军预算的大国提前备足至少一支适合渡海的本土军团所需舱位。
		var lightest := 0
		for l in armies:
			if not home.has(l.hexId) or l.size <= 0 or M.is_pure_air_legion(l): continue
			var cost := Navy.load_cost(s, l)
			if lightest == 0 or cost < lightest: lightest = cost
			largest = maxi(cost, largest)
		need = maxi(need, lightest)
	if not army.is_empty():
		need = Navy.load_cost(s, army)
		acted[army.id] = true
		if army.hexId != port.id:
			army.hexId = home[army.hexId]
			notes.append("%s向%s集结" % [army.name, port.name])
	if ready and threat.is_empty() and not army.is_empty() and army.hexId == port.id and _fire(fleet) >= guard:
		if Navy.board_issue(s, army, fleet, index).is_empty():
			var sea := _approach_sea(s, fleet, target, index)
			if not sea.is_empty():
				var boarded: Variant = Navy.act(s, {"type":"BOARD_FLEET", "fleetId":fleet.id, "legionId":army.id}, f.id)
				if boarded is String:
					notes.append(boarded)
					fleet["npcLanding"] = target.id
					fleet["npcHome"] = port.id
					fleet.tactic = "protect"
					_sail(s, fleet, sea, notes)
					if not fleet.ships.is_empty() and fleet.hexId == sea:
						_continue(s, fleet, port, index, enemies, notes)
					return result
		else:
			# 总运力足够也可能没有单舰能再放下一门炮。
			need = maxi(need, Navy.capacity(fleet) + 1)
	var surplus := int(f.treasury) - int(budget.get("saving", 0))
	var prosperous: bool = (f.tier in ["kingdom", "empire"] and surplus >= 220) or (s.turn >= 36 and surplus >= 400)
	var industrial: bool = f.tech.known.has(Navy.SHIPS.ironclad.requiredTech) or f.tech.known.has(Navy.SHIPS.steam_gunboat.requiredTech)
	var preferred := 3 if f.tier == "empire" or industrial else 2
	if prosperous and not port.has("npcWorks") and level < preferred and _fire(fleet) > 0 and army.is_empty():
		_construct(f, port, "shipyard", level + 1, budget, notes)
	elif prosperous and level >= 2:
		guard = maxi(guard, 8 if level == 3 else 5)
	if not blockade.is_empty() or (s.turn >= 18 and f.treasury >= 100 and (f.tier in ["kingdom", "empire"] or f.personality == "expansionist")):
		guard = maxi(guard, ControlSea.BLOCKADE_FIRE)
	var distant := (not target.is_empty() and H.hex_distance(port, target) >= 6) \
			or (not blockade.is_empty() and H.hex_distance(port, blockade) >= 6) \
			or land.any(func(h): return not home.has(h.id) and H.is_domestic_hex(h, f.id) and H.hex_distance(port, h) >= 6)
	_produce(s, f, port, level, fleet, need, guard, budget, notes, {"load":largest, "war":not enemies.is_empty(), "distant":distant})
	if _fire(fleet) > 0:
		_coastal_works(s, f, port, enemies, budget, notes)
		if ready and army.is_empty() and enemies.is_empty() and threat.is_empty() and not W.is_busy(s, f.id):
			_watch(s, fleet, port, index, notes)
	return result
