class_name NavalOps
extends RefCounted

# 航线只经过海格，港口用港口所在陆格表示。所有权、遭遇、护航均在真正踏入每一格时复查。
const C = preload("constants.gd")
const H = preload("hex_map.gd")
const N = preload("navy.gd")
const Battle = preload("naval_battle.gd")
const ControlSea = preload("sea_control.gd")
const Trade = preload("sea_trade.gd")
const F = preload("factions.gd")
const TR = preload("territory.gd")
const W = preload("war.gd")
const TACTICS = Battle.TACTICS


static func hostile(s: Dictionary, owner_a: String, owner_b: String) -> bool:
	return Battle.hostile(s, owner_a, owner_b)


static func nearest_port(s: Dictionary, hex_id: String) -> String:
	var tiles := TR.hex_index(s)
	return TR.nearest_port(s, tiles[hex_id], tiles) if tiles.has(hex_id) else ""


# 航行和预览共用同一张广度优先搜索树。非目标港口可以标亮，但绝不作为陆上捷径。
static func _search(s: Dictionary, f: Dictionary, tiles: Dictionary, start: String, goal: String, avoid: Dictionary, limit: int) -> Dictionary:
	var queue := [start]
	var parent := {}
	var distance := {start:0}
	var i := 0
	while i < queue.size():
		var at: String = queue[i]
		i += 1
		var here: Dictionary = tiles[at]
		var cost := int(distance[at]) + 1
		if limit >= 0 and cost > limit: break
		for id: String in H.get_neighbor_ids(here.q, here.r):
			if distance.has(id) or not tiles.has(id) or (avoid.has(id) and id != goal): continue
			if tiles[id].terrain != "ocean":
				if here.terrain != "ocean" or (not goal.is_empty() and id != goal): continue
				if not N.port(s, id, f.ownerId, tiles) or ControlSea.blocked(s, id, f.ownerId): continue
			else:
				queue.append(id)
			distance[id] = cost
			parent[id] = at
			if id == goal: return parent
	distance.erase(start)
	return distance if goal.is_empty() else {}


static func reachable(s: Dictionary, fleet: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	if fleet.is_empty() or fleet.movesLeft <= 0 or fleet.get("escorting", false) or fleet.has("escortRouteId"): return {}
	if ControlSea.blocked(s, fleet.hexId, fleet.ownerId): return {}
	return _search(s, fleet, TR.hex_index(s) if ctx.is_empty() else ctx.hexById, fleet.hexId, "", {}, fleet.movesLeft)


static func route(s: Dictionary, fleet: Dictionary, target_hex_id: String, via: Array = [], ctx: Dictionary = {}) -> Dictionary:
	if fleet.is_empty(): return {"error":"请选择舰队"}
	if fleet.get("escorting", false): return {"error":"护航时请移动殖民队，需要独立航行请先解除护航"}
	if fleet.has("escortRouteId"): return {"error":"商船由护航舰队随行，请先解除护商任务"}
	var tiles: Dictionary = TR.hex_index(s) if ctx.is_empty() else ctx.hexById
	var start: String = fleet.hexId
	if not tiles.has(start): return {"error":"舰队位置无效"}
	if tiles[start].terrain != "ocean" and not N.port(s, start, fleet.ownerId, tiles):
		return {"error":"停泊港已失去控制"}
	if ControlSea.blocked(s, start, fleet.ownerId): return {"error":"港口正被封锁，请选择武装舰队突围或派外海舰队解围"}
	if ControlSea.blocked(s, target_hex_id, fleet.ownerId): return {"error":"目的港被封锁，请先击退港外的封锁舰队"}
	var goals := via + [target_hex_id]
	var used := {start:true}
	for id in goals:
		if not tiles.has(id): return {"error":"航点不存在"}
		if used.has(id): return {"error":"航线不能重复经过同一格"}
		if tiles[id].terrain != "ocean" and (id != target_hex_id or not N.port(s, id, fleet.ownerId, tiles)):
			return {"error":"航点须为海格，入港限己方实控的已建港口。上岸请用「登陆」"}
		used[id] = true
	var path := []
	for id: String in goals:
		var parent := _search(s, fleet, tiles, start, id, used, -1)
		if parent.is_empty(): return {"error":"没有连通的海路，请调整航点或目的港"}
		var part := []
		var at := id
		while at != start:
			part.append(at)
			used[at] = true
			at = parent[at]
		part.reverse()
		path.append_array(part)
		start = id
	var warnings := {"danger":[], "risk":""}
	if fleet.ownerId == "player": warnings = ControlSea.dangers(s, path, "player", ctx, fleet)
	return {"path":path, "danger":warnings.danger, "risk":warnings.risk}


static func hostile_land(s: Dictionary, owner: String, target: Dictionary) -> bool:
	var ctrl := W.controller_of(target)
	if not ctrl.is_empty() and ctrl != owner: return true
	if target.ownerId == null and target.garrisonPower > 0: return true
	return TR._has_foreign_legion(s, target.id, owner)


static func landing_issue(s: Dictionary, fleet: Dictionary, target_hex_id: String) -> String:
	if fleet.is_empty() or N.passengers(s, fleet).is_empty(): return "舰队没有搭载军团"
	var here := C.lookup(s.hexes, fleet.hexId)
	var target := C.lookup(s.hexes, target_hex_id)
	if target.is_empty() or target.terrain == "ocean": return "军团只能在陆地上岸"
	if here.terrain != "ocean":
		if target_hex_id != fleet.hexId or not N.port(s, target_hex_id, fleet.ownerId): return "停泊时只能在本港卸载"
		return ""
	if H.hex_distance(here, target) != 1: return "请先航行至目标海岸旁"
	if N.port(s, target_hex_id, fleet.ownerId): return "先入港，再在港内卸载"
	if Battle.enemy_at(s, fleet.ownerId, fleet.hexId): return "请先击退本海格的敌舰"
	var ctrl := W.controller_of(target)
	if ctrl.begins_with("caravan-"): return "行商据点受保护，无法登陆"
	if not ctrl.is_empty() and ctrl != fleet.ownerId and not hostile(s, fleet.ownerId, ctrl):
		return "与当地势力尚未开战，不能登陆中立领土"
	for l: Dictionary in s.legions:
		if l.hexId != target_hex_id or l.has("fleetId") or l.ownerId == fleet.ownerId or l.size <= 0: continue
		if not hostile(s, fleet.ownerId, l.ownerId): return "当地驻有中立军团，不能强行登陆"
	var op: Variant = target.get("outpost")
	if op is Dictionary and op.ownerId != fleet.ownerId and not hostile(s, fleet.ownerId, op.ownerId): return "此地有中立势力的在建据点"
	if fleet.get("assaultTurn") == s.turn and hostile_land(s, fleet.ownerId, target):
		return "本月已经发起过敌前登陆"
	return ""


static func _land(s: Dictionary, f: Dictionary, id: String, ids: Variant) -> Variant:
	var reason := landing_issue(s, f, id)
	if not reason.is_empty(): return {"error":reason}
	if not ids is Array: return {"error":"请指定登陆的军团"}
	var armies := N.passengers(s, f)
	if not ids.is_empty():
		armies = armies.filter(func(l): return l.id in ids)
		if armies.size() != ids.size(): return {"error":"军团重复或不在本舰队"}
	var target := C.lookup(s.hexes, id)
	var assault := hostile_land(s, f.ownerId, target)
	if assault and armies.size() > C.JOINT_ATTACK_MAX_LEGIONS: return {"error":"单次抢滩最多投入 %d 支军团" % C.JOINT_ATTACK_MAX_LEGIONS}
	if assault and f.ownerId != "player" and armies.size() > 1: return {"error":"单次请选择一支远征军登陆"}
	f.march = []
	var summary := ""
	if assault:
		f["assaultTurn"] = s.turn
		var raiders: bool = target.ownerId == "raiders"
		var foreign := not C.lookup(s.factions, W.controller_of(target)).is_empty()
		var result: Dictionary
		if armies.size() == 1:
			result = F.invade(s, armies[0], target, C.roll.bind(s), false, true)
		else:
			result = F.invade_joint(s, armies, target, C.roll.bind(s), false, true)
		summary = str(result.summary) + "。"
		N.sync_cargo(s, f)
		if not result.won:
			var alive := armies.any(func(l): return l.size > 0)
			return summary + ("抢滩失利，幸存者退回%s" % f.name if alive else "登陆部队覆没")
		if f.ownerId == "player":
			s.reputation += 2 if raiders else (3 if foreign else 1)
			if raiders:
				s.resources.gold += 25
				summary += "清剿游匪缴获 25 金。"
	var landed: Array[String] = []
	for l: Dictionary in armies:
		if l.size <= 0: continue
		N.unload(s, f, l, id)
		l["landedTurn"] = s.turn
		landed.append(l.name)
	if f.ownerId == "player":
		H.reveal(s.hexes, target, 2)
		if target.nodeType == "ancient_ruin" and not target.get("ruinExplored", false):
			target.ruinExplored = true
			s.resources.relics += 1
			s.resources.manaCrystal += 6
			summary += "发现古代遗物与魔晶原石。"
	return summary + "%s在%s上岸，本月陆上机动耗尽" % ["、".join(landed), target.name]


static func _escort(s: Dictionary) -> Dictionary:
	for f: Dictionary in s.get("fleets", []):
		if f.get("escorting", false): return f
	return {}


static func release_escort(s: Dictionary) -> void:
	_escort(s).erase("escorting")


static func _toggle_escort(s: Dictionary, f: Dictionary) -> Variant:
	if f.get("escorting", false):
		f.erase("escorting")
		return f.name + "解除护航"
	if f.ownerId != "player" or s.get("colonists", {}).get("hexId") != f.hexId: return {"error":"须与殖民队同格才能护航"}
	if f.has("blockadeHexId") or f.get("patrolling", false) or f.has("escortRouteId"): return {"error":"请先解除其他海上任务"}
	if not Battle.armed(f): return {"error":"至少需要一艘有火力的战舰护航"}
	if not _escort(s).is_empty(): return {"error":"殖民队已有护航舰队"}
	f["escorting"] = true
	f.march = []
	return f.name + "为殖民队护航，随民船每月航行一格"


# 民船不能战斗，只有确认遇敌且同格护航未能守住时才退回上一安全格。
static func _raid_colonists(s: Dictionary, tiles: Dictionary) -> String:
	var team: Dictionary = s.get("colonists", {})
	if team.is_empty() or tiles[team.hexId].terrain != "ocean" or not Battle.enemy_at(s, "player", team.hexId, true): return ""
	var back: Dictionary = tiles.get(team.get("previousHexId"), {})
	var safe: bool = not back.is_empty() and H.hex_distance(tiles[team.hexId], back) == 1 and (
		back.terrain == "ocean" or N.port(s, back.id, "player", tiles)) and not Battle.enemy_at(s, "player", back.id, true)
	team.erase("march")
	team.movesLeft = 0
	release_escort(s)
	if not safe or team.people <= TR.RAID_LOSS:
		s.erase("colonists")
		return "民船遭敌舰截击，殖民队覆没"
	team.people -= TR.RAID_LOSS
	team.hexId = back.id
	team.erase("previousHexId")
	return "民船遭截击，损失 %d 人，余 %d 人退回%s" % [TR.RAID_LOSS, team.people, back.name]


# 出击的巡逻舰可能击退原移动方。由留在该海格的所有武装舰队处理民船，不依赖谁触发了这一步。
static func raids_at(s: Dictionary, sea: String, tiles: Dictionary, contact: Dictionary = {}) -> Array:
	var notes := []
	if s.get("colonists", {}).get("hexId") == sea:
		var raid := _raid_colonists(s, tiles)
		if not raid.is_empty():
			contact["raided"] = true
			notes.append(raid)
	for f: Dictionary in s.fleets:
		if f.hexId != sea or not Battle.armed(f): continue
		if f.ownerId == "pirates" or not W.enemies_of(s, f.ownerId).is_empty():
			notes.append_array(TR.intercept_voyages(s, f, contact))
		notes.append_array(Trade.intercept(s, f, contact))
	return notes


static func _encounters(s: Dictionary, f: Dictionary, tiles: Dictionary, from: String, priority: Dictionary = {}, merchant := false) -> Dictionary:
	var sea: String = f.hexId
	var notes := ControlSea.coastal_fire(s, f, tiles)
	var result := {"notes":notes, "raided":false}
	# 从被封锁港口出发时必须先接战指定的封锁舰队。
	if not priority.is_empty() and not f.ships.is_empty():
		notes.append(Battle.resolve(s, f, priority, tiles, from))
	if not f.ships.is_empty() and f.hexId == sea:
		notes.append_array(ControlSea.intercept(s, f.ownerId, sea, tiles))
	for other: Dictionary in s.fleets.duplicate():
		if f.ships.is_empty() or f.hexId != sea: break
		if other.hexId == sea and hostile(s, f.ownerId, other.ownerId):
			notes.append(Battle.resolve(s, f, other, tiles, from))
	# 护商时由商船在下方战斗结果生效后统一检查。
	if not merchant: notes.append_array(raids_at(s, sea, tiles, result))
	return result


# 已通过 SeaControl.issue 的港内武装舰队。海岸与港口相邻，所以突围只走一格。
static func breakout(s: Dictionary, f: Dictionary, target: Dictionary) -> String:
	var tiles := TR.hex_index(s)
	var port: Dictionary = tiles[f.hexId]
	f.march = []
	N.depart(s, f)
	f.movesLeft -= 1
	Battle.move_to(s, f, tiles[target.hexId], tiles)
	var notes: Array = _encounters(s, f, tiles, port.id, target).notes
	var conclusion := "仍被封锁" if ControlSea.blocked(s, port.id, f.ownerId) else "封锁解除"
	return "%s从%s突围，%s。%s" % [f.name, port.name, conclusion, "；".join(notes)]


static func merchant_step(s: Dictionary, f: Dictionary, target: Dictionary, tiles: Dictionary) -> Array:
	var from: String = f.hexId
	if tiles[from].terrain != "ocean": N.depart(s, f)
	Battle.move_to(s, f, target, tiles)
	f.movesLeft = 0
	if target.terrain != "ocean": return []
	return _encounters(s, f, tiles, from, {}, true).notes


# 外交博弈转入战争时，同格的和平舰队也会成为敌人，先处理军舰，再检查民船。
static func resolve_contacts(s: Dictionary, tiles: Dictionary = {}) -> Array:
	var notes := []
	if s.get("fleets", []).is_empty(): return notes
	if tiles.is_empty(): tiles = TR.hex_index(s)
	var groups := {}
	var civilian := {}
	var merchants := {}
	for r: Dictionary in s.get("seaRoutes", []): merchants[r.hexId] = true
	for h: Dictionary in s.hexes:
		var op: Variant = h.get("outpost")
		if op is Dictionary and op.has("voyage"): civilian[op.voyage.hexId] = true
	for f: Dictionary in s.fleets:
		if tiles[f.hexId].terrain == "ocean": groups.get_or_add(f.hexId, []).append(f)
	for id: String in groups:
		var fleets: Array = groups[id]
		for i in fleets.size():
			var a: Dictionary = fleets[i]
			for j in range(i + 1, fleets.size()):
				if a.hexId != id or a.ships.is_empty(): break
				var b: Dictionary = fleets[j]
				if b.hexId != id or b.ships.is_empty() or not hostile(s, a.ownerId, b.ownerId): continue
				var report := Battle.resolve(s, a, b, tiles, "")
				if s.get("observer", false) or "player" in [a.ownerId, b.ownerId]: notes.append(report)
		if not civilian.has(id) and not merchants.has(id): continue
		for f: Dictionary in fleets:
			if f.hexId != id or not Battle.armed(f): continue
			if civilian.has(id): notes.append_array(TR.intercept_voyages(s, f))
			if merchants.has(id): notes.append_array(Trade.intercept(s, f))
	var raid := _raid_colonists(s, tiles)
	if not raid.is_empty(): notes.append(raid)
	return notes


static func move_colonists(s: Dictionary, target: Dictionary, tiles: Dictionary, embark: bool) -> Variant:
	var step := TR.colony_move(s, target, tiles, embark)
	if step.has("error"): return step
	var escort := _escort(s)
	var sea: bool = target.terrain == "ocean"
	if sea and not escort.is_empty() and escort.movesLeft <= 0:
		return {"error":"护航舰队本月机动已耗尽，可等待下月或先解除护航"}
	var team: Dictionary = s.colonists
	var from: String = team.hexId
	var notes := []
	if embark:
		s.resources.gold -= TR.SEA_FARE
		notes.append("租民船支付 %d 金" % TR.SEA_FARE)
	team.erase("march")
	if sea: team["previousHexId"] = from
	else: team.erase("previousHexId")
	team.hexId = target.id
	team.people = step.people
	team.movesLeft = 0
	team.landed = step.landed
	H.reveal(s.hexes, target, 1, tiles)
	if sea and not escort.is_empty():
		N.depart(s, escort)
		Battle.move_to(s, escort, target, tiles)
		escort.movesLeft = 0
		notes.append_array(_encounters(s, escort, tiles, from).notes)
	elif sea:
		notes.append_array(ControlSea.intercept(s, "player", target.id, tiles))
		notes.append_array(raids_at(s, target.id, tiles))
	else:
		release_escort(s)
		if step.landed and not escort.is_empty() and escort.movesLeft > 0 and N.port(s, target.id, "player", tiles):
			Battle.move_to(s, escort, target, tiles)
			escort.movesLeft -= 1
	if s.has("colonists") and team.hexId == target.id:
		notes.append("殖民队抵达%s，损失 %d 人，余 %d 人%s" % [target.name, step.loss, step.people, "，已不足以建点" if step.months == 0 else ""])
	return "；".join(notes)


# 天候只影响船体和机动。普通损伤不伤及乘员，海战格不再叠加随机损失。
static func _weather(s: Dictionary, f: Dictionary, tiles: Dictionary) -> String:
	if C.roll(s) >= (0.20 if s.season == "winter" else 0.12): return ""
	var roll := C.roll(s)
	if roll < 0.35:
		var lost := 0
		var sunk := []
		for ship: Dictionary in f.ships.duplicate():
			ship.hp -= 5 + floori(C.roll(s) * 8)
			if ship.hp <= 0:
				lost += int(N.sink(s, f, ship).lost)
				sunk.append(N.SHIPS[ship.type].name)
		if f.ships.is_empty(): s.fleets.erase(f)
		var note := "%s遇到风暴，船体受损" % f.name
		if not sunk.is_empty(): note += "，%s沉没，船上 %d 人全部阵亡" % ["、".join(sunk), lost]
		return note
	if roll < 0.60:
		f["fogTurn"] = s.turn
		if f.ships.any(func(ship): return ship.type == "ghost"):
			return "幽灵舰借浓雾隐蔽，保持航速，本月可伏击"
		if ControlSea.lit(s, f, tiles): return "灯塔引航，浓雾中保持航速"
		f.movesLeft = maxi(0, f.movesLeft - 1)
		return "浓雾迷航，机动减 1"
	if roll < 0.90:
		f.movesLeft += 1
		return "顺风疾航，机动加 1"
	if f.ownerId == "pirates": return ""
	if f.ownerId == "player":
		s.resources.gold += 59
	else:
		var owner := C.lookup(s.factions, f.ownerId)
		if not owner.is_empty(): owner.treasury += 59
	return "打捞古商船残骸，获 59 金"


static func _advance(s: Dictionary, f: Dictionary, tiles: Dictionary) -> String:
	var notes := []
	while f.movesLeft > 0 and not f.march.is_empty():
		var from: Dictionary = tiles[f.hexId]
		var target: Dictionary = tiles.get(f.march[0], {})
		if (from.terrain != "ocean" and ControlSea.blocked(s, from.id, f.ownerId)) or ControlSea.blocked(s, f.march.back(), f.ownerId):
			f.march = []
			notes.append("航线中止，港口遭到封锁")
			break
		if target.is_empty() or H.hex_distance(from, target) != 1 or (
			target.terrain != "ocean" and (from.terrain != "ocean" or not N.port(s, target.id, f.ownerId, tiles))):
			f.march = []
			notes.append("航线中止，目的港已不可用或航路中断")
			break
		if from.terrain != "ocean": N.depart(s, f)
		f.march.pop_front()
		f.movesLeft -= 1
		Battle.move_to(s, f, target, tiles)
		if target.terrain == "ocean":
			var contact := _encounters(s, f, tiles, from.id)
			# 纯电脑之间的民船截击不会向玩家播报，但同样要停航，不能再掷天气。
			if contact.raided or not contact.notes.is_empty():
				notes.append_array(contact.notes)
				f.march = []
				break
			var weather := _weather(s, f, tiles)
			if not weather.is_empty(): notes.append(weather)
			if f.ships.is_empty(): break
	if not f.ships.is_empty():
		var here: Dictionary = tiles[f.hexId]
		notes.append("%s%s%s%s" % [f.name, "位于" if here.terrain == "ocean" else "停靠", here.name,
			"，航线余 %d 格" % f.march.size() if not f.march.is_empty() else ""])
	return "；".join(notes)


# 玩家续航在新月重置后，电脑续航在其决策前。两者均逐格检查遭遇。
static func advance_routes(s: Dictionary, player := false) -> Array:
	var notes := []
	var tiles := {}
	for f: Dictionary in s.get("fleets", []).duplicate():
		if (f.ownerId == "player") != player or f.ships.is_empty() or f.get("escorting", false): continue
		if f.march.is_empty(): continue
		if tiles.is_empty(): tiles = TR.hex_index(s)
		if f.has("npcBlockade") and (not ControlSea.can_blockade(f) or not ControlSea.hostile_port(s, f, f.npcBlockade, tiles)):
			f.march = []
			f.erase("npcBlockade")
			continue
		var note := _advance(s, f, tiles)
		if player or s.get("observer", false) or "民船遭" in note or "商船遭劫" in note: notes.append(note)
	return notes


# 被俘的船保留编号与耐久，清空乘员后交给占领方。未割让的港口不能供占领军停泊。
static func _prize(s: Dictionary, fleet: Dictionary, port: Dictionary, tiles: Dictionary) -> String:
	var captor := W.controller_of(port)
	if captor == fleet.ownerId or (captor != "player" and not C.lookup(s.factions, captor).get("alive", false)): return ""
	var berth: String = port.id
	if not N.port(s, berth, captor, tiles):
		berth = Battle.retreat_hex(s, {"ownerId":captor, "hexId":port.id}, tiles, "", true)
	if berth.is_empty(): return "，接管方无安全泊位，弃置舰船"
	for ship: Dictionary in fleet.ships: ship.cargo = {}
	var prize := N._new_fleet(s, captor, berth, fleet.ships)
	prize.movesLeft = 0
	prize["unloadedTurn"] = s.turn
	Battle.move_to(s, prize, tiles[berth], tiles)
	return "，舰船在%s编入%s" % [tiles[berth].name, prize.name]


# 港口被占时，乘员只随所在舰队转移。围死在港内的舰船连同乘员一并被俘。
static func check_ports(s: Dictionary, index: Dictionary = {}) -> Array:
	var notes := []
	if s.get("fleets", []).is_empty(): return notes
	var tiles := TR.hex_index(s) if index.is_empty() else index
	for fleet: Dictionary in s.fleets.duplicate():
		var port: Dictionary = tiles[fleet.hexId]
		if port.terrain == "ocean" or N.port(s, port.id, fleet.ownerId, tiles): continue
		var escape := Battle.retreat_hex(s, fleet, tiles, "", true)
		var note := ""
		N.depart(s, fleet)
		fleet.march = []
		fleet.movesLeft = 0
		fleet.erase("escorting")
		fleet.erase("escortRouteId")
		if fleet.tactic == "fire_attack": fleet.tactic = "balanced"
		if not escape.is_empty():
			Battle.move_to(s, fleet, tiles[escape], tiles)
			note = "%s失守，%s携所载部队撤至%s" % [port.name, fleet.name, tiles[escape].name]
		else:
			var count := 0
			for l: Dictionary in N.passengers(s, fleet):
				count += int(l.size)
				s.legions.erase(l)
			s.fleets.erase(fleet)
			note = "%s退路被封，%s的 %d 艘船及船上 %d 人全部被俘" % [port.name, fleet.name, fleet.ships.size(), count]
			note += _prize(s, fleet, port, tiles)
		if fleet.ownerId == "player" or W.controller_of(port) == "player" or s.get("observer", false): notes.append(note)
	return notes


static func act(s: Dictionary, a: Dictionary, owner_id := "player") -> Variant:
	var f := C.lookup(s.get("fleets", []), a.get("fleetId"))
	if f.is_empty() or f.ownerId != owner_id: return {"error":"请选择己方舰队"}
	var id := str(a.get("targetHexId", ""))
	match a.get("type"):
		"SAIL_FLEET":
			if not a.get("waypoints", []) is Array: return {"error":"航点无效"}
			var plan := route(s, f, id, a.get("waypoints", []))
			if plan.has("error"): return plan
			f.erase("blockadeHexId")
			f.erase("patrolling")
			f.march = plan.path
			return _advance(s, f, TR.hex_index(s))
		"CANCEL_SAIL":
			if f.march.is_empty(): return {"error":"舰队没有航行计划"}
			f.march = []
			return f.name + "取消航线"
		"LAND_FLEET":
			return _land(s, f, id, a.get("legionIds", []))
		"ESCORT_COLONISTS":
			return _toggle_escort(s, f)
		"FLEET_TACTIC":
			if not TACTICS.has(a.get("tactic")): return {"error":"请选择有效战术"}
			if a.tactic == "fire_attack":
				var reason := N.fire_issue(f)
				if not reason.is_empty(): return {"error":reason}
				f.tactic = a.tactic
				return "%s准备火攻，下次交火时消耗 1 艘火攻船，发射后恢复均衡" % f.name
			f.tactic = a.tactic
			return "%s采用「%s」战术" % [f.name, TACTICS[f.tactic]]
	return {"error":"未知海军指令"}
