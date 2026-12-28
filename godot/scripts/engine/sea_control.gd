class_name SeaControl
extends RefCounted

# 任务附在真实舰队上。封锁只记录目标港，不给地块叠加永久修正。
const C = preload("constants.gd")
const H = preload("hex_map.gd")
const N = preload("navy.gd")
const W = preload("war.gd")
const Battle = preload("naval_battle.gd")
const TR = preload("territory.gd")
const Ops = preload("naval_ops.gd")
const BLOCKADE_SHIPS := 2
const BLOCKADE_FIRE := 5
const PORT_LOSS := 50
const FREIGHT_LOSS := 20
const BATTERY_DAMAGE := [0, 14, 22, 30]


static func can_blockade(f: Dictionary) -> bool:
	var armed := 0
	var fire := 0
	for ship: Dictionary in f.get("ships", []):
		var rating: int = N.SHIPS[ship.type].fire
		if rating <= 0 or ship.hp <= 0: continue
		armed += 1
		fire += rating
	return armed >= BLOCKADE_SHIPS and fire >= BLOCKADE_FIRE


static func hostile_port(s: Dictionary, f: Dictionary, port_id: String, tiles: Dictionary = {}) -> bool:
	var port: Dictionary = C.lookup(s.hexes, port_id) if tiles.is_empty() else tiles.get(port_id, {})
	if port.is_empty() or port.ownerId == null or not W.at_war(s, f.ownerId, port.ownerId): return false
	return N.port(s, port_id, port.ownerId, tiles)


static func _target(s: Dictionary, f: Dictionary, port_id: String, tiles: Dictionary = {}) -> bool:
	if not hostile_port(s, f, port_id, tiles): return false
	var port: Dictionary = C.lookup(s.hexes, port_id) if tiles.is_empty() else tiles[port_id]
	var here: Dictionary = C.lookup(s.hexes, f.hexId) if tiles.is_empty() else tiles.get(f.hexId, {})
	return here.get("terrain") == "ocean" and H.hex_distance(here, port) == 1


static func active(s: Dictionary, f: Dictionary, tiles: Dictionary = {}) -> bool:
	return f.has("blockadeHexId") and can_blockade(f) and _target(s, f, f.blockadeHexId, tiles)


static func blockaders(s: Dictionary, hex_id: String, owner_id: String = "player") -> Array:
	var out := []
	for f: Dictionary in s.get("fleets", []):
		if f.get("blockadeHexId") == hex_id and active(s, f) and C.lookup(s.hexes, hex_id).ownerId == owner_id:
			out.append(f)
	return out


static func blocked(s: Dictionary, hex_id: String, owner_id: String = "player") -> bool:
	return not blockaders(s, hex_id, owner_id).is_empty()


static func embargoes(s: Dictionary, owner_id: String, tiles: Dictionary = {}) -> Dictionary:
	var ports := {}
	for f: Dictionary in s.get("fleets", []):
		if not active(s, f, tiles): continue
		var h: Dictionary = C.lookup(s.hexes, f.blockadeHexId) if tiles.is_empty() else tiles[f.blockadeHexId]
		if owner_id.is_empty() or h.ownerId == owner_id: ports[h.id] = true
	return ports


# 先检查海路是否原本连通。有任一备用港与本土开放港保持联系，就不增加整片飞地的损耗。
static func isolated(s: Dictionary, regions: Dictionary, tiles: Dictionary = {}) -> Dictionary:
	if regions.is_empty(): return {}
	var closed := embargoes(s, "player", tiles)
	if closed.is_empty(): return {}
	if tiles.is_empty(): tiles = H.index_hexes(s.hexes)
	var homeland := []
	var open := []
	for h: Dictionary in s.hexes:
		if h.ownerId != "player" or regions.has(h.id) or not N.port(s, h.id, "player", tiles): continue
		homeland.append(h)
		if not closed.has(h.id): open.append(h)
	var normal := TR.coast_routes(tiles, homeland)
	var available := normal if open.size() == homeland.size() else TR.coast_routes(tiles, open)
	var seen := {}
	var affected := {}
	for start: String in regions:
		if regions[start] != "sea" or seen.has(start): continue
		var area := [start]
		seen[start] = true
		var routes := 0
		var free := 0
		var i := 0
		while i < area.size():
			var h: Dictionary = tiles[area[i]]
			i += 1
			if N.port(s, h.id, "player", tiles):
				if normal.has(h.id): routes += 1
				if not closed.has(h.id) and available.has(h.id): free += 1
			for id: String in H.get_neighbor_ids(h.q, h.r):
				if seen.has(id) or regions.get(id) != "sea": continue
				seen[id] = true
				area.append(id)
		if routes > 0 and free == 0:
			for id in area: affected[id] = true
	return affected


static func issue(s: Dictionary, a: Dictionary, owner_id := "player") -> String:
	var f := C.lookup(s.get("fleets", []), a.get("fleetId"))
	if f.is_empty() or f.ownerId != owner_id: return "请选择己方舰队"
	if a.type == "LIFT_BLOCKADE": return "" if f.has("blockadeHexId") else "舰队没有执行封锁"
	if a.type == "PATROL_FLEET" and f.get("patrolling", false): return ""
	if f.get("escorting", false) or f.has("escortRouteId"): return "请先解除护航"
	if f.has("blockadeHexId"): return "请先解除当前封锁"
	if f.get("patrolling", false): return "请先结束巡逻"
	if not Battle.armed(f): return "至少需要一艘有火力的战舰"
	if f.movesLeft <= 0: return "本月机动已耗尽"
	match a.type:
		"PATROL_FLEET":
			if C.lookup(s.hexes, f.hexId).terrain != "ocean": return "请先驶入需要巡逻的海域"
		"BLOCKADE_PORT":
			if not can_blockade(f): return "封锁需要至少 2 艘战舰，合计火力达到 5，运输舰不计"
			if not _target(s, f, str(a.get("targetHexId", ""))): return "须在交战国有效港口的相邻海格封锁"
		"BREAK_BLOCKADE":
			var targets := blockaders(s, f.hexId, owner_id)
			if targets.is_empty(): return "须从被封锁的己方港口突围"
			if C.lookup(targets, a.get("targetFleetId")).is_empty(): return "请选择正封锁本港的敌舰队"
		_: return "未知海上任务"
	return ""


static func act(s: Dictionary, a: Dictionary, owner_id := "player") -> Variant:
	var reason := issue(s, a, owner_id)
	if not reason.is_empty(): return {"error":reason}
	var f := C.lookup(s.fleets, a.fleetId)
	match a.type:
		"BREAK_BLOCKADE":
			return Ops.breakout(s, f, C.lookup(s.fleets, a.targetFleetId))
		"LIFT_BLOCKADE":
			var port := C.lookup(s.hexes, f.blockadeHexId)
			f.erase("blockadeHexId")
			return "%s解除对%s的封锁" % [f.name, port.name]
		"PATROL_FLEET":
			if f.erase("patrolling"): return f.name + "结束巡逻"
			f.march = []
			f.movesLeft = 0
			f["patrolling"] = true
			return "%s在%s巡逻，每月可主动拦截相邻海格的敌船一次" % [f.name, C.lookup(s.hexes, f.hexId).name]
		"BLOCKADE_PORT":
			f.march = []
			f.movesLeft = 0
			f["blockadeHexId"] = a.targetHexId
			return "%s封锁%s，港口贸易减半，普通运输暂停" % [f.name, C.lookup(s.hexes, f.blockadeHexId).name]
	return {"error":"未知海上任务"}


# 只按当前实际控制和已投产等级计算，升级时原等级继续工作。
static func level(s: Dictionary, hex_id: String, kind: String, tiles: Dictionary = {}) -> int:
	var h: Dictionary = C.lookup(s.hexes, hex_id) if tiles.is_empty() else tiles.get(hex_id, {})
	if h.is_empty() or h.get("occupierId") != null or h.get("ownerId") == null: return 0
	if h.ownerId == "player":
		var district := C.lookup(s.get("districts", []), h.get("districtId"))
		var building := C.lookup(district.get("buildings", []), kind, "type")
		return int(building.get("activeLevel", 0))
	return int(h.get("npcBattery" if kind == "coastal_battery" else "npcLighthouse", 0))


# 舰炮随承运舰队自动支援，只能抵消抢滩惩罚，不赋予军舰独立占地能力。
static func support(_s: Dictionary, f: Dictionary) -> int:
	var strength := 0.0
	for ship in f.get("ships", []):
		var points := 0
		match ship.type:
			"steam_gunboat": points = 8
			"heavy": points = 6
			"ballista": points = 4
		strength += float(ship.hp) * points * 0.01
	if f.get("unpaid", false): strength *= 0.75
	return mini(roundi(C.AMPHIBIOUS_ATTACK_PENALTY * 100.0), roundi(strength))


static func lit(s: Dictionary, f: Dictionary, tiles: Dictionary) -> bool:
	if f.ownerId == "pirates": return false
	var here: Dictionary = tiles[f.hexId]
	for h: Dictionary in s.hexes:
		if h.ownerId != f.ownerId or h.terrain == "ocean": continue
		if h.get("districtId") == null and not h.has("npcLighthouse"): continue
		var radius := level(s, h.id, "lighthouse", tiles)
		if radius > 0 and H.hex_distance(here, h) <= 2 + radius: return true
	return false


static func _batteries(s: Dictionary, sea: Dictionary, owner: String, tiles: Dictionary) -> Array:
	var out := []
	for id: String in H.get_neighbor_ids(sea.q, sea.r):
		var h: Dictionary = tiles.get(id, {})
		if h.get("ownerId") == null or h.ownerId == owner or h.terrain == "ocean": continue
		if level(s, id, "coastal_battery", tiles) > 0 and Battle.hostile(s, owner, h.ownerId): out.append(h)
	return out


static func defended_by(s: Dictionary, sea_id: String, owner_id: String = "player") -> Array:
	var tiles := H.index_hexes(s.hexes)
	if not tiles.has(sea_id) or tiles[sea_id].terrain != "ocean": return []
	var batteries := _batteries(s, tiles[sea_id], owner_id, tiles)
	if owner_id != "player" or batteries.is_empty(): return batteries
	var visible: Dictionary = H.compute_player_vision(s, tiles).visible
	return batteries.filter(func(h): return visible.has(h.id))


# 进格和月末停留共用每座炮台一次的射击额度，不能靠进出同一海格触发无限炮击。
static func coastal_fire(s: Dictionary, f: Dictionary, tiles: Dictionary, visible_only := false) -> Array:
	var notes := []
	if f.ships.is_empty() or tiles[f.hexId].terrain != "ocean": return notes
	for h: Dictionary in _batteries(s, tiles[f.hexId], f.ownerId, tiles):
		if f.ships.is_empty(): break
		if h.get("batteryTurn") == s.turn: continue
		h["batteryTurn"] = s.turn
		var damage: int = BATTERY_DAMAGE[level(s, h.id, "coastal_battery", tiles)]
		var report := Battle.shore_strike(s, h, f, tiles[f.hexId], damage)
		if not visible_only or s.get("observer", false) or "player" in [h.ownerId, f.ownerId]: notes.append(report)
	return notes


static func defend_coasts(s: Dictionary) -> Array:
	var notes := []
	if s.fleets.is_empty(): return notes
	var tiles := H.index_hexes(s.hexes)
	for f: Dictionary in s.fleets.duplicate():
		if tiles[f.hexId].terrain != "ocean": continue
		notes.append_array(coastal_fire(s, f, tiles, true))
	return notes


# 对经过邻格的目标出击，直接移动一格，不递归触发另一支巡逻。败退、失去火力即结束任务。
static func intercept(s: Dictionary, owner_id: String, sea_id: String, tiles: Dictionary) -> Array:
	var notes := []
	var sea: Dictionary = tiles[sea_id]
	if sea.terrain != "ocean": return notes
	var pick := {}
	for guard: Dictionary in s.get("fleets", []):
		if not guard.get("patrolling", false) or guard.get("interceptTurn") == s.turn: continue
		if not Battle.hostile(s, guard.ownerId, owner_id) or not Battle.armed(guard): continue
		if H.hex_distance(sea, tiles[guard.hexId]) != 1: continue
		if pick.is_empty() or Battle.power(guard) > Battle.power(pick): pick = guard
	if pick.is_empty(): return notes
	var origin: String = pick.hexId
	pick["interceptTurn"] = s.turn
	pick.movesLeft = 0
	Battle.move_to(s, pick, sea, tiles)
	notes.append("%s出击，在%s拦截" % [pick.name, sea.name])
	notes.append_array(coastal_fire(s, pick, tiles))
	for other: Dictionary in s.fleets.duplicate():
		if pick.ships.is_empty() or pick.hexId != sea_id: break
		if other.hexId == sea_id and Battle.hostile(s, pick.ownerId, other.ownerId):
			notes.append(Battle.resolve(s, pick, other, tiles, origin))
	return notes


static func reconcile(s: Dictionary, tiles: Dictionary = {}) -> Array:
	var notes := []
	for f: Dictionary in s.get("fleets", []):
		if f.get("patrolling", false) and not Battle.armed(f): f.erase("patrolling")
		if not f.has("blockadeHexId") or active(s, f, tiles): continue
		var h := C.lookup(s.hexes, f.blockadeHexId)
		f.erase("blockadeHexId")
		if f.ownerId == "player" or h.get("ownerId") == "player":
			notes.append("%s已停止封锁%s" % [f.name, h.get("name", "港口")])
	return notes


# 航线预览只暴露已知威胁。可见的巡逻舰可以威胁邻格，即使目标海格本身还在雾中。
static func dangers(s: Dictionary, path: Array, owner_id := "player", ctx: Dictionary = {}, selected: Dictionary = {}) -> Dictionary:
	var tiles: Dictionary = ctx.hexById if ctx.has("hexById") else H.index_hexes(s.hexes)
	var limited: bool = owner_id == "player" and not s.get("observer", false)
	var visible: Dictionary = ctx.vision.visible if limited and ctx.has("vision") else (H.compute_player_vision(s, tiles).visible if limited else {})
	var hazard := {}
	var threats: Array[String] = []
	var segments := {}
	for id in path:
		if tiles.has(id) and tiles[id].terrain == "ocean": segments[id] = true
	for enemy: Dictionary in s.get("fleets", []):
		if (limited and not visible.has(enemy.hexId)) or not Battle.hostile(s, owner_id, enemy.ownerId): continue
		var pos: Dictionary = tiles[enemy.hexId]
		if segments.has(pos.id):
			hazard[pos.id] = true
			var group := "封锁舰队" if enemy.has("blockadeHexId") else ("海盗" if enemy.ownerId == "pirates" else "敌舰")
			var outlook := "" if selected.is_empty() else "，" + Battle.outlook(selected, enemy)
			var fleet_name := str(enemy.name)
			if not fleet_name.ends_with(group): fleet_name = group + "「" + fleet_name + "」"
			threats.append("%s有%s %d 艘%s" % [pos.name, fleet_name, enemy.ships.size(), outlook])
		if not enemy.get("patrolling", false) or enemy.get("interceptTurn") == s.turn: continue
		var nearby := false
		for id in H.get_neighbor_ids(pos.q, pos.r):
			if segments.has(id):
				hazard[id] = true
				nearby = true
		if nearby: threats.append("%s的巡逻舰可出击拦截" % pos.name)
	var batteries := {}
	for id: String in segments:
		var h: Dictionary = tiles[id]
		if h.has("pirateLair") and (not limited or visible.has(id)):
			hazard[id] = true
			threats.append("%s有海盗巢穴「%s」" % [h.name, h.pirateLair.name])
		for battery: Dictionary in _batteries(s, h, owner_id, tiles):
			if limited and not visible.has(battery.id): continue
			hazard[id] = true
			if batteries.has(battery.id): continue
			batteries[battery.id] = true
			threats.append("%s的海岸炮台覆盖航线" % battery.name)
	return {"danger":path.filter(func(id): return hazard.has(id)), "risk":"，".join(threats)}


static func valid(s: Dictionary, tiles: Dictionary) -> bool:
	for h: Dictionary in s.hexes:
		for key in ["npcBattery", "npcLighthouse"]:
			if h.has(key) and (not h[key] is int or h[key] < 0 or h[key] > 3 or h.terrain == "ocean"): return false
		if h.has("batteryTurn") and (not h.batteryTurn is int or h.batteryTurn < 1 or h.batteryTurn > s.turn): return false
	for f: Dictionary in s.fleets:
		if f.has("interceptTurn") and (not f.interceptTurn is int or f.interceptTurn < 1 or f.interceptTurn > s.turn): return false
		if f.has("patrolling") and not f.patrolling is bool: return false
		var patrol: bool = f.get("patrolling", false)
		var blockade := f.has("blockadeHexId")
		var tasks := int(patrol) + int(blockade) + int(f.get("escorting", false)) + int(f.has("escortRouteId"))
		if tasks > 1 or (tasks > 0 and not f.march.is_empty()): return false
		if patrol and (tiles[f.hexId].terrain != "ocean" or not Battle.armed(f)): return false
		if blockade and (not f.blockadeHexId is String or not active(s, f, tiles)): return false
		if f.ownerId == "pirates" and (tasks > 0 or not N.passengers(s, f).is_empty() or tiles[f.hexId].terrain != "ocean"): return false
	return true
