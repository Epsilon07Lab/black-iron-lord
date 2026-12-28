class_name SeaTrade
extends RefCounted

# 一条航线只有一艘商船，往返两程分别装货。劫掠只截走本程货物，不从国库重复扣款。
const C = preload("constants.gd")
const H = preload("hex_map.gd")
const N = preload("navy.gd")
const TR = preload("territory.gd")
const W = preload("war.gd")
const Battle = preload("naval_battle.gd")
const Ops = preload("naval_ops.gd")
const SC = preload("sea_control.gd")


static func _partner(s: Dictionary, owner: String, other: String) -> bool:
	if owner == other: return true
	if "player" in [owner, other]:
		var f := C.lookup(s.factions, other if owner == "player" else owner)
		return f.get("hasTradePact", false) and not W.at_war(s, owner, other)
	# 外邦之间没有对玩家的通商协定字段，和平通商，优先选择防御同盟。
	for war: Dictionary in W.wars(s):
		var side := W.side_of(s, war, owner)
		if side.is_empty(): continue
		var rival := W.side_of(s, war, other)
		if not rival.is_empty() and side != rival: return false
	return true


static func _port(s: Dictionary, h: Dictionary, owner: String, tiles: Dictionary) -> bool:
	if owner != "player" and not C.lookup(s.factions, owner).get("alive", false): return false
	return h.get("ownerId") == owner and N.port(s, h.id, owner, tiles)


static func _valid_ports(s: Dictionary, r: Dictionary, tiles: Dictionary) -> bool:
	if not _port(s, tiles.get(r.fromHexId, {}), r.ownerId, tiles): return false
	if not _port(s, tiles.get(r.toHexId, {}), r.toOwnerId, tiles): return false
	return _partner(s, r.ownerId, r.toOwnerId)


static func _blocked(s: Dictionary, r: Dictionary) -> bool:
	return SC.blocked(s, r.fromHexId, r.ownerId) or SC.blocked(s, r.toHexId, r.toOwnerId)


static func _value(path: Array, foreign: bool) -> int:
	return mini(12, path.size() - 1) * (5 if foreign else 3)


static func _options(s: Dictionary, start: String, owner: String, tiles: Dictionary, ctx: Dictionary) -> Array:
	if not _port(s, tiles.get(start, {}), owner, tiles) or SC.blocked(s, start, owner): return []
	var excluded := {}
	for r: Dictionary in s.get("seaRoutes", []):
		if r.fromHexId == start: return []
		if r.ownerId == owner and r.toHexId == start: excluded[r.fromHexId] = true
	var parent := {}
	var ports := TR.coast_routes(tiles, [tiles[start]], parent)
	var choices := []
	for id: String in ports:
		var h: Dictionary = tiles[id]
		if h.ownerId == null or excluded.has(id): continue
		if owner == "player" and h.ownerId != owner and not h.get("explored", false) and not ctx.vision.visible.has(id): continue
		if not _port(s, h, h.ownerId, tiles) or not _partner(s, owner, h.ownerId): continue
		if SC.blocked(s, id, h.ownerId): continue
		var path := [id]
		while path.back() != start: path.append(parent[path.back()])
		path.reverse()
		var risks := SC.dangers(s, path, owner, ctx) if owner == "player" else {"danger":[], "risk":""}
		choices.append({"toHexId":id, "path":path, "value":_value(path, owner != h.ownerId), "danger":risks.danger, "risk":risks.risk})
	return choices


static func candidates(s: Dictionary, from_hex_id: String, owner_id := "player") -> Array:
	var ctx := H.build_nav_context(s) if owner_id == "player" else {"hexById":TR.hex_index(s)}
	return _options(s, from_hex_id, owner_id, ctx.hexById, ctx)


static func _escort(s: Dictionary, r: Dictionary) -> Dictionary:
	for f: Dictionary in s.fleets:
		if f.get("escortRouteId") == r.id: return f
	return {}


static func _escort_hex(r: Dictionary) -> String:
	# 商船获准靠泊外国港口，军舰留在港外，返航第一步与商船重新会合。
	if r.ownerId != r.toOwnerId and r.hexId == r.toHexId: return r.path[-2]
	return r.hexId


static func _guard_issue(f: Dictionary, r: Dictionary) -> String:
	if f.is_empty() or f.ownerId != r.ownerId: return "请选择己方舰队"
	if f.hexId != _escort_hex(r): return "请先与商船会合，外港停泊时在港外海格等候"
	if not Battle.armed(f): return "护商至少需要一艘有火力的战舰"
	if f.ships.any(func(ship): return not ship.cargo.is_empty()): return "请先卸载部队再护商"
	if not f.march.is_empty() or f.get("escorting", false) or f.get("patrolling", false) or f.has("blockadeHexId"):
		return "请先取消航线或解除当前任务"
	for key in ["npcHome", "npcLanding", "npcGuard", "npcBlockade", "npcWatchUntil"]:
		if f.has(key): return "舰队另有任务"
	return ""


static func escort_issue(s: Dictionary, f: Dictionary, r: Dictionary) -> String:
	if r.is_empty(): return "请选择贸易航线"
	if f.get("escortRouteId") == r.id: return ""
	if f.has("escortRouteId"): return "请先解除原有护商任务"
	if not _escort(s, r).is_empty(): return "此航线已有护商舰队"
	return _guard_issue(f, r)


static func status(s: Dictionary, r: Dictionary) -> String:
	var at: int = r.path.find(r.hexId)
	var left: int = r.path.size() - 1 - at if r.direction > 0 else at
	var parts := ["去程" if r.direction > 0 else "返程", "距港 %d 格" % left]
	if _blocked(s, r): parts.push_front("封锁停航")
	if r.plundered: parts.append("货物被劫，空船航行")
	var f := _escort(s, r)
	parts.append("无护航" if f.is_empty() else f.name + "护商")
	return " · ".join(parts)


static func _open(s: Dictionary, choice: Dictionary, tiles: Dictionary) -> String:
	var a: Dictionary = tiles[choice.path.front()]
	var b: Dictionary = tiles[choice.path.back()]
	var r := {"id":"sea-" + str(a.id), "ownerId":a.ownerId, "toOwnerId":b.ownerId,
		"fromHexId":a.id, "toHexId":b.id, "path":choice.path.duplicate(), "value":choice.value,
		"hexId":a.id, "direction":1, "plundered":false, "lastTurn":0}
	s.get_or_add("seaRoutes", []).append(r)
	return "%s开辟%s至%s的贸易航线，单程货值 %d 金" % [W.name_of(s, a.ownerId), a.name, b.name, r.value]


static func _close(s: Dictionary, r: Dictionary) -> void:
	_escort(s, r).erase("escortRouteId")
	s.seaRoutes.erase(r)


static func act(s: Dictionary, a: Dictionary, owner_id := "player") -> Variant:
	if a.get("type") == "OPEN_SEA_ROUTE":
		var start := str(a.get("fromHexId", ""))
		var ctx := H.build_nav_context(s) if owner_id == "player" else {"hexById":TR.hex_index(s)}
		var options := _options(s, start, owner_id, ctx.hexById, ctx)
		var choice := C.lookup(options, a.get("toHexId"), "toHexId")
		if choice.is_empty(): return {"error":"请选未封锁且海路相通的本国或通商港口，每港限始发一条，不能反向重复开航"}
		return _open(s, choice, ctx.hexById)
	var r := C.lookup(s.get("seaRoutes", []), a.get("routeId"))
	if r.is_empty() or r.ownerId != owner_id: return {"error":"请选择己方贸易航线"}
	if a.get("type") == "CLOSE_SEA_ROUTE":
		_close(s, r)
		return "已停运贸易航线，在途货物不结算"
	if a.get("type") != "ESCORT_MERCHANT": return {"error":"未知海贸指令"}
	var f := C.lookup(s.fleets, a.get("fleetId"))
	if f.is_empty() or f.ownerId != owner_id: return {"error":"请选择己方舰队"}
	if f.get("escortRouteId") == r.id:
		f.erase("escortRouteId")
		return f.name + "解除护商"
	var issue := escort_issue(s, f, r)
	if not issue.is_empty(): return {"error":issue}
	f["escortRouteId"] = r.id
	return f.name + "开始护商，每月随商船航行一格"


static func check_routes(s: Dictionary, tiles: Dictionary = {}) -> Array:
	var notes := []
	var routes: Array = s.get("seaRoutes", [])
	if not routes.is_empty() and tiles.is_empty(): tiles = TR.hex_index(s)
	for r: Dictionary in routes.duplicate():
		if _valid_ports(s, r, tiles): continue
		if r.ownerId == "player" or s.get("observer", false):
			notes.append("%s至%s因港口易手或通商中止而停运" % [tiles[r.fromHexId].name, tiles[r.toHexId].name])
		_close(s, r)
	for f: Dictionary in s.fleets:
		if not f.has("escortRouteId"): continue
		var r := C.lookup(routes, f.escortRouteId)
		if not r.is_empty() and _guard_issue(f, r).is_empty(): continue
		f.erase("escortRouteId")
		if f.ownerId == "player" or s.get("observer", false): notes.append(f.name + "已脱离护商")
	return notes


static func _record(s: Dictionary, field: String, gold: int) -> void:
	if s.get("seaTradeLedger", {}).get("turn") != s.turn:
		s["seaTradeLedger"] = {"turn":s.turn, "earned":0, "lost":0, "plunder":0}
	s.seaTradeLedger[field] += gold


static func _credit(s: Dictionary, owner: String, gold: int, field: String) -> void:
	if owner == "player":
		s.resources.gold += gold
		_record(s, field, gold)
	else:
		var f := C.lookup(s.factions, owner)
		if not f.is_empty(): f.treasury += gold


# 先由航行引擎结算战舰遭遇。护卫失去战力或退离后，存活的敌舰才能对商船下手。
static func intercept(s: Dictionary, f: Dictionary, contact: Dictionary = {}) -> Array:
	var notes := []
	if f.is_empty() or not Battle.armed(f): return notes
	for r: Dictionary in s.get("seaRoutes", []):
		if r.hexId != f.hexId or r.plundered or r.hexId in [r.fromHexId, r.toHexId]: continue
		if not Battle.hostile(s, f.ownerId, r.ownerId): continue
		var guard := _escort(s, r)
		if not guard.is_empty():
			if _guard_issue(guard, r).is_empty(): continue
			guard.erase("escortRouteId")
		r.plundered = true
		contact["raided"] = true
		var loot := floori(float(r.value) * 0.5)
		if r.ownerId == "player": _record(s, "lost", r.value)
		if f.ownerId != "pirates": _credit(s, f.ownerId, loot, "plunder")
		if f.ownerId == "player" or s.get("observer", false) or r.ownerId == "player":
			var who := W.name_of(s, r.ownerId)
			if r.ownerId == "player" or s.get("observer", false):
				who += "从%s开出的" % C.lookup(s.hexes, r.fromHexId).name
			var text := "%s商船遭劫，%s夺走价值 %d 金的货物" % [who, f.name, r.value]
			if f.ownerId == "player" or (s.get("observer", false) and f.ownerId != "pirates"):
				text += "，缴获 %d 金" % loot
			notes.append(text)
	return notes


static func _raids_at(s: Dictionary, id: String, notes: Array) -> void:
	for f: Dictionary in s.fleets:
		if f.hexId == id: notes.append_array(intercept(s, f))


static func _step(s: Dictionary, r: Dictionary, tiles: Dictionary, notes: Array) -> void:
	if r.lastTurn == s.turn: return
	r.lastTurn = s.turn
	if tiles[r.hexId].terrain == "ocean": _raids_at(s, r.hexId, notes)
	if _blocked(s, r):
		# 受阻时电脑可调回护商舰队参加解围，玩家保留自己的护航指令。
		if r.ownerId != "player": _escort(s, r).erase("escortRouteId")
		return
	_npc_escort(s, r, tiles, notes)
	var guard := _escort(s, r)
	if not guard.is_empty() and guard.movesLeft <= 0: return
	var next: Dictionary = tiles[r.path[r.path.find(r.hexId) + r.direction]]
	r.hexId = next.id
	var sea: bool = next.terrain == "ocean"
	var visible: bool = r.ownerId == "player" or s.get("observer", false)
	var contacts := []
	var reports: Array = s.get("battleReports", [])
	var before := reports.size()
	if not guard.is_empty():
		if guard.hexId == _escort_hex(r):
			guard.movesLeft = 0
			if sea: contacts = SC.intercept(s, r.ownerId, next.id, tiles)
		else:
			contacts = Ops.merchant_step(s, guard, next, tiles)
		if not _guard_issue(guard, r).is_empty():
			guard.erase("escortRouteId")
			if visible: notes.append("商船失去护航")
	elif sea:
		contacts = SC.intercept(s, r.ownerId, next.id, tiles)
	if visible:
		notes.append_array(contacts)
	else:
		# 域外商船可能在途经时触发我方巡逻或炮台，不公开其他境外海战。
		for i in range(before, reports.size()):
			if reports[i].get("playerInvolved", false): notes.append(reports[i].summary)
	if sea:
		if r.ownerId == "player": H.reveal(s.hexes, next, 0, tiles)
		notes.append_array(Ops.raids_at(s, next.id, tiles))
		return
	if not r.plundered: _credit(s, r.ownerId, r.value, "earned")
	if visible:
		var result := "货物已被劫，本程无收入" if r.plundered else "货款 %d 金到账" % r.value
		notes.append("%s商船抵达%s，%s" % [W.name_of(s, r.ownerId), next.name, result])
	r.direction *= -1
	r.plundered = false


# 每个电脑国家先经营一条商路。优先通商伙伴，其次在可达港口中选择航程较短的。
static func _npc_open(s: Dictionary, tiles: Dictionary, notes: Array) -> void:
	var running := {}
	for r: Dictionary in s.seaRoutes: running[r.ownerId] = true
	var ports := {}
	for h: Dictionary in s.hexes:
		var id: Variant = h.ownerId
		if id == null or id == "player" or running.has(id): continue
		if not h.get("npcPort", false) and h.get("colony") != "sea": continue
		if _port(s, h, id, tiles): ports.get_or_add(id, []).append(h.id)
	for owner: String in ports:
		for start: String in ports[owner]:
			var best := {}
			var score := -INF
			for choice: Dictionary in _options(s, start, owner, tiles, {}):
				var dest: String = tiles[choice.toHexId].ownerId
				var priority := 0 if dest == owner else 10
				if dest == "player" or W.pact_left(s, owner, dest) > 0: priority += 20
				priority -= choice.path.size()
				if priority > score:
					best = choice
					score = priority
			if best.is_empty(): continue
			var text := _open(s, best, tiles)
			if s.get("observer", false): notes.append(text)
			break


static func _npc_escort(s: Dictionary, r: Dictionary, tiles: Dictionary, notes: Array) -> void:
	if r.ownerId == "player" or not _escort(s, r).is_empty(): return
	for f: Dictionary in s.fleets:
		if f.ownerId != r.ownerId or f.movesLeft <= 0 or not escort_issue(s, f, r).is_empty(): continue
		# 拆出一艘常规战舰护商，保留火攻船和战时最后一艘主战舰。
		var guard := f
		var ships: Array = f.ships.filter(func(ship): return ship.type != "fireship" and N.SHIPS[ship.type].fire > 0)
		if ships.is_empty(): continue
		if ships.size() == 1 and not W.enemies_of(s, f.ownerId).is_empty(): continue
		if f.ships.size() > 1 and tiles[f.hexId].terrain != "ocean":
			ships.sort_custom(func(a, b): return N.SHIPS[a.type].upkeep < N.SHIPS[b.type].upkeep)
			var split: Variant = N.act(s, {"type":"TRANSFER_SHIPS", "fleetId":f.id, "shipIds":[ships[0].id]}, f.ownerId)
			if split is Dictionary: continue
			guard = s.fleets.back()
		var assigned: Variant = act(s, {"type":"ESCORT_MERCHANT", "fleetId":guard.id, "routeId":r.id}, r.ownerId)
		if assigned is String and s.get("observer", false): notes.append(assigned)
		return


static func month(s: Dictionary) -> Array:
	s.get_or_add("seaRoutes", [])
	var tiles := TR.hex_index(s)
	var notes := check_routes(s, tiles)
	_npc_open(s, tiles, notes)
	for r: Dictionary in s.seaRoutes: _step(s, r, tiles, notes)
	notes.append_array(check_routes(s, tiles))
	return notes


static func _valid_route(s: Dictionary, r: Dictionary, tiles: Dictionary) -> bool:
	for key in ["id", "ownerId", "toOwnerId", "fromHexId", "toHexId", "hexId"]:
		if not r.get(key) is String or r[key].is_empty(): return false
	if not r.get("path") is Array or r.path.size() < 3 or r.path.size() > tiles.size(): return false
	if r.path.front() != r.fromHexId or r.path.back() != r.toHexId or not r.path.has(r.hexId): return false
	if not _valid_ports(s, r, tiles) or not r.get("plundered") is bool: return false
	if not r.get("direction") is int or r.direction not in [1, -1]: return false
	if not r.get("lastTurn") is int or r.lastTurn < 0 or r.lastTurn > s.turn: return false
	if not r.get("value") is int or r.value != _value(r.path, r.ownerId != r.toOwnerId): return false
	if r.hexId == r.fromHexId and (r.direction != 1 or r.plundered): return false
	if r.hexId == r.toHexId and (r.direction != -1 or r.plundered): return false
	var seen := {r.fromHexId:true}
	var here: Dictionary = tiles[r.fromHexId]
	for i in range(1, r.path.size()):
		var id: Variant = r.path[i]
		if not id is String or seen.has(id) or not tiles.has(id) or H.hex_distance(here, tiles[id]) != 1: return false
		if id != r.toHexId and tiles[id].terrain != "ocean": return false
		seen[id] = true
		here = tiles[id]
	return true


static func restore(s: Dictionary) -> bool:
	if not s.has("seaRoutes"): s["seaRoutes"] = []
	if not s.seaRoutes is Array: return false
	var tiles := TR.hex_index(s) if not s.seaRoutes.is_empty() else {}
	var routes := {}
	var starts := {}
	for r in s.seaRoutes:
		if not r is Dictionary or not _valid_route(s, r, tiles): return false
		if routes.has(r.id) or starts.has(r.fromHexId): return false
		if r.ownerId == r.toOwnerId and starts.get(r.toHexId) == r.fromHexId: return false
		routes[r.id] = r
		starts[r.fromHexId] = r.toHexId
	for f: Dictionary in s.get("fleets", []):
		if not f.has("escortRouteId"): continue
		if not f.escortRouteId is String or not routes.has(f.escortRouteId): return false
		if not _guard_issue(f, routes[f.escortRouteId]).is_empty(): return false
		routes.erase(f.escortRouteId)
	if s.has("seaTradeLedger"):
		var row: Variant = s.seaTradeLedger
		if not row is Dictionary or not row.get("turn") is int or row.turn < 1 or row.turn > s.turn: return false
		for key in ["earned", "lost", "plunder"]:
			if not row.get(key) is int or row[key] < 0: return false
	return true
