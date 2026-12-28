class_name TerritoryEngine
extends RefCounted

# 疆域治理：影响力收支、哨站占地、帝国容量、每格控制力与 NPC 打分扩张（纯确定性，零随机数）

const C = preload("constants.gd")
const H = preload("hex_map.gd")
const Tech = preload("tech.gd")
const D = preload("game_difficulty.gd")
const Navy = preload("navy.gd")
const Sea = preload("naval_battle.gd")
const Ops = preload("naval_ops.gd")
const ControlSea = preload("sea_control.gd")
const SEA_FARE := 5
const SEA_LOSS := 3
const LAND_LOSS := 2
const RAID_LOSS := 3


static func hex_index(s: Dictionary) -> Dictionary:
	return H.index_hexes(s.get("hexes", []))


static func _stage(s: Dictionary) -> String:
	var st := str(s.get("stage", "manor_lord"))
	return st if C.STAGE_DEFS.has(st) else "manor_lord"


static func _owner_of(h: Dictionary) -> String:
	var o: Variant = h.get("ownerId", null)
	return "" if o == null else str(o)


static func owned_land_count(s: Dictionary, owner_id: String) -> int:
	var n := 0
	for h_var in s.get("hexes", []):
		var h: Dictionary = h_var
		if _owner_of(h) == owner_id and str(h.get("terrain", "")) != "ocean":
			n += 1
	return n


# 各方陆地数一次扫完，供月结逐国复用
static func owned_counts(s: Dictionary) -> Dictionary:
	var out := {}
	for h: Dictionary in s.get("hexes", []):
		var o := _owner_of(h)
		if not o.is_empty() and str(h.get("terrain", "")) != "ocean":
			out[o] = int(out.get(o, 0)) + 1
	return out


static func _building_levels(s: Dictionary, table: Dictionary) -> int:
	var total := 0
	for d_var in s.get("districts", []):
		for b_var in (d_var as Dictionary).get("buildings", []):
			var b: Dictionary = b_var
			if table.has(str(b.get("type", ""))):
				total += int(table[str(b.type)]) * int(b.get("activeLevel", 0))
	return total


# ---------------- 帝国容量 ----------------

static func governor_cap(s: Dictionary) -> int:
	return int(C.GOVERNOR_CAPS.get(_stage(s), 0)) + Tech.bonus(s, "governorCap")


static func empire_capacity(s: Dictionary) -> Dictionary:
	var empire: Dictionary = s.get("empire", {})
	var governors: Array = empire.get("governors", []) if empire.get("governors", []) is Array else []
	var cap := int(C.EMPIRE_CAPACITY.get(_stage(s), 6)) + _building_levels(s, C.CAPACITY_BUILDING_BONUS) + governors.size() * C.CAPACITY_PER_GOVERNOR + Tech.bonus(s, "capacity")
	var used := owned_land_count(s, "player")
	return {"cap": cap, "used": used, "over": maxi(0, used - cap)}


# ---------------- 影响力 ----------------

static func influence_cap(s: Dictionary) -> int:
	return C.INFLUENCE_CAP_BASE + C.INFLUENCE_CAP_PER_STAGE * int((C.STAGE_DEFS[_stage(s)] as Dictionary).order)


static func influence_breakdown(s: Dictionary) -> Dictionary:
	var stage_inc := int(C.INFLUENCE_STAGE_INCOME.get(_stage(s), 2))
	var bldg_inc := _building_levels(s, C.INFLUENCE_BUILDING_INCOME)
	var rep_inc := floori(float(maxi(0, int(s.get("reputation", 0)))) / 25.0)
	var cap_info := empire_capacity(s)
	var overcap := ceili(float(cap_info.over) / 2.0)
	var income := stage_inc + bldg_inc + rep_inc
	return {
		"income": income,
		"upkeep": overcap,
		"net": income - overcap,
		"cap": influence_cap(s),
		"items": {"stage": stage_inc, "buildings": bldg_inc, "reputation": rep_inc, "overCapacity": -overcap},
	}


static func apply_influence_month(s: Dictionary) -> void:
	var info := influence_breakdown(s)
	s["influence"] = clampi(int(s.get("influence", 0)) + int(info.net), 0, int(info.cap))


# 飞地随实际陆路连通性变化。只遍历我方陆地，海港的影响覆盖同一片飞地。
const SETTLERS := 30
const SETTLE_MIN := 8
const COLONY_COST := {"gold": 40, "food": 30, "wood": 20}
const ENCLAVE_LOSS := {"land": 25, "sea": 35}
const ENCLAVE_CONTROL := {"land": 10, "sea": 15}
const ENCLAVE_FREIGHT := {"land": 1, "sea": 2}


static func enclaves(s: Dictionary) -> Dictionary:
	var land := {}
	var home := ""
	for h: Dictionary in s.hexes:
		if h.ownerId != "player" or h.terrain == "ocean" or h.get("occupierId") != null:
			continue
		land[h.id] = h
		if home.is_empty() and h.nodeType == "manor_seat":
			home = h.id
	if home.is_empty() and not land.is_empty(): home = land.keys()[0]
	var visited := {}
	var result := {}
	for start in land:
		if visited.has(start):
			continue
		var region := [start]
		visited[start] = true
		var kind := "land"
		var cursor := 0
		while cursor < region.size():
			var tile: Dictionary = land[region[cursor]]
			cursor += 1
			if tile.get("colony") == "sea":
				kind = "sea"
			for id in H.get_neighbor_ids(tile.q, tile.r):
				if land.has(id) and not visited.has(id):
					visited[id] = true
					region.append(id)
		if home not in region:
			for id in region:
				result[id] = kind
	return result


static func colony_months(people: int) -> int:
	if people < SETTLE_MIN: return 0
	if people < 14: return 7
	return 5 if people < 22 else 3


static func check_recruit(s: Dictionary, h: Dictionary, regions: Dictionary) -> String:
	if s.has("colonists"): return "已有一支殖民队在外"
	if h.is_empty() or h.ownerId != "player" or h.terrain == "ocean" or h.get("occupierId") != null or regions.has(h.id):
		return "只能在与庄园陆路相连的己方领土招募"
	if s.population.civilians <= SETTLERS: return "本土须至少留下 1 名平民"
	for k in COLONY_COST:
		if s.resources[k] < COLONY_COST[k]: return "物资不足，需 40 金、30 粮和 20 木"
	return ""


static func colony_loss(target: Dictionary) -> int:
	return SEA_LOSS if target.terrain == "ocean" else LAND_LOSS


static func colony_move(s: Dictionary, target: Dictionary, index: Dictionary, embark := false) -> Dictionary:
	var team: Dictionary = s.get("colonists", {})
	if team.is_empty(): return {"error":"没有在途殖民队"}
	if team.movesLeft <= 0: return {"error":"殖民队负重行军，每月只能移动一格"}
	var here: Dictionary = index[team.hexId]
	if target.is_empty() or H.hex_distance(here, target) != 1: return {"error":"请选择相邻的一格"}
	var leaving: bool = here.terrain != "ocean" and target.terrain == "ocean"
	if leaving:
		if not Navy.port(s, here.id, "player", index):
			return {"error":"须从己方实控的贸易港或殖民港集结入海。" + port_hint(s, here, index)}
		if ControlSea.blocked(s, here.id): return {"error":"本港被封锁，须先解围才能租用民船"}
		if not embark: return {"error":"请先点「集结入海」，确认首个海格后支付 %d 金" % SEA_FARE}
		if s.resources.gold < SEA_FARE: return {"error":"租用民船需要 %d 金" % SEA_FARE}
	elif embark:
		return {"error":"请从港口选择相邻海格出航"}
	if here.terrain == "ocean" and ControlSea.blocked(s, target.id): return {"error":"目的港被封锁，请改在其他海岸登陆"}
	if target.ownerId != null and target.ownerId != "player": return {"error":"殖民队不能进入他国领土"}
	if target.get("occupierId") != null or (target.garrisonPower > 0 and target.ownerId == null) or _has_foreign_legion(s, target.id, "player"):
		return {"error":"此地有守军或敌军，须先派军团肃清"}
	if target.get("outpost") is Dictionary and target.outpost.ownerId != "player":
		return {"error":"此地已有他方据点在筹建"}
	var loss := colony_loss(target)
	var left := int(team.people) - loss
	if left <= 0: return {"error":"人数不足以继续行军，请解散队伍"}
	return {"loss":loss, "people":left, "months":colony_months(left), "landed":here.terrain == "ocean" and target.terrain != "ocean"}


static func nearest_port(s: Dictionary, here: Dictionary, index: Dictionary) -> String:
	var distance := 2147483647
	var name := ""
	for h: Dictionary in s.hexes:
		if h.ownerId != "player" or (h.get("districtId") == null and h.get("colony") != "sea"): continue
		if not Navy.port(s, h.id, "player", index) or ControlSea.blocked(s, h.id): continue
		var d := H.hex_distance(here, h)
		if d < distance:
			distance = d
			name = h.name
	return name


static func port_hint(s: Dictionary, here: Dictionary, index: Dictionary) -> String:
	var name := nearest_port(s, here, index)
	return "最近可用港口为%s" % name if not name.is_empty() else "请先在沿海区块建成贸易港"


static func colony_site(s: Dictionary, index: Dictionary) -> Dictionary:
	var team: Dictionary = s.get("colonists", {})
	if team.is_empty(): return {"error":"没有在途殖民队"}
	var months := colony_months(team.people)
	if months == 0: return {"error":"不足 %d 人，无法建立殖民据点" % SETTLE_MIN}
	var h: Dictionary = index[team.hexId]
	if h.terrain == "ocean": return {"error":"请先登陆，在海岸建立据点即可开港"}
	if h.ownerId != null: return {"error":"请前往无主且无守军的陆地建点"}
	var check := check_outpost(s, h.id, "player", index, true)
	if not check.ok: return {"error":check.reason}
	return {"months":months, "kind":"sea" if team.landed else "land"}


# ---------------- 哨站 ----------------

static func outpost_cost(s: Dictionary, owner_id: String, owned := -1) -> Dictionary:
	if owned < 0: owned = owned_land_count(s, owner_id)
	return {
		"gold": C.OUTPOST_BASE_GOLD + C.OUTPOST_GOLD_PER_HEX * owned,
		"influence": C.OUTPOST_BASE_INFLUENCE + floori(float(owned) / float(C.OUTPOST_HEXES_PER_INFLUENCE)),
	}


static func pending_outposts(s: Dictionary, owner_id: String) -> int:
	var n := 0
	for h_var in s.get("hexes", []):
		var op: Variant = (h_var as Dictionary).get("outpost", null)
		if op is Dictionary and str((op as Dictionary).get("ownerId", "")) == owner_id:
			n += 1
	return n


static func outpost_concurrent_cap(s: Dictionary, owner_id: String) -> int:
	if owner_id == "player":
		return int(C.OUTPOST_CONCURRENT.get(_stage(s), 1))
	var f := C.lookup(s.get("factions", []), owner_id)
	return 1 if bool(f.get("isRebel", false)) else int(C.NPC_OUTPOST_CONCURRENT.get(str(f.get("tier", "")), 1))


static func _borders_owner(index: Dictionary, h: Dictionary, owner_id: String) -> bool:
	for nid in H.get_neighbor_ids(int(h.q), int(h.r)):
		var nb: Variant = index.get(nid, null)
		if nb is Dictionary and _owner_of(nb) == owner_id and str((nb as Dictionary).get("terrain", "")) != "ocean":
			return true
	return false


static func _has_foreign_legion(s: Dictionary, hex_id: String, owner_id: String) -> bool:
	for l_var in s.get("legions", []):
		var l: Dictionary = l_var
		if not l.has("fleetId") and str(l.get("hexId", "")) == hex_id and str(l.get("ownerId", "")) != owner_id and int(l.get("size", 0)) > 0:
			return true
	return false


# 建立哨站前置校验：玩家与 NPC 共用同一规则（NPC 以国库代替金币）
static func check_outpost(s: Dictionary, hex_id: String, owner_id: String = "player", index: Dictionary = {}, colony := false) -> Dictionary:
	var idx := index if not index.is_empty() else hex_index(s)
	var h: Variant = idx.get(hex_id, null)
	var cost := outpost_cost(s, owner_id)
	var fail := func(reason: String) -> Dictionary: return {"ok": false, "reason": reason, "cost": cost}
	if not (h is Dictionary):
		return fail.call("地块不存在")
	var hd: Dictionary = h
	if str(hd.get("terrain", "")) == "ocean":
		return fail.call("海域无法建立哨站")
	if hd.get("ownerId", null) != null:
		return fail.call("只能在无主之地建立哨站")
	if hd.get("outpost", null) is Dictionary:
		return fail.call("该地已有哨站在筹建")
	if owner_id == "player" and not bool(hd.get("explored", false)):
		return fail.call("须先探明该地")
	if int(hd.get("garrisonPower", 0)) > 0:
		return fail.call("须先派军团肃清当地守军")
	if _has_foreign_legion(s, hex_id, owner_id):
		return fail.call("该地有他方军队驻扎")
	if not colony and not _borders_owner(idx, hd, owner_id):
		return fail.call("哨站须与现有领土相邻")
	var cap := outpost_concurrent_cap(s, owner_id)
	if pending_outposts(s, owner_id) >= cap:
		return fail.call("同时筹建的哨站已达上限（%d）" % cap)
	if owner_id == "player" and not colony:
		if int((s.get("resources", {}) as Dictionary).get("gold", 0)) < int(cost.gold):
			return fail.call("金币不足（需 %d 金）" % int(cost.gold))
		if int(s.get("influence", 0)) < int(cost.influence):
			return fail.call("影响力不足（需 %d）" % int(cost.influence))
	return {"ok": true, "reason": "", "cost": cost}


static func place_outpost(s: Dictionary, h: Dictionary, owner_id: String, months := C.OUTPOST_MONTHS) -> void:
	h["outpost"] = {"ownerId": owner_id, "monthsLeft": months}


# 月结：哨站倒计时，期满且仍为无主、无敌军时并入版图；否则作废
static func step_outposts_month(s: Dictionary) -> Array:
	var notes: Array = []
	var tiles := {}
	for h_var in s.get("hexes", []):
		var h: Dictionary = h_var
		var op: Variant = h.get("outpost", null)
		if not (op is Dictionary):
			continue
		var owner_id := str((op as Dictionary).get("ownerId", ""))
		var left := int((op as Dictionary).get("monthsLeft", 1)) - 1
		if h.get("ownerId", null) != null or int(h.get("garrisonPower", 0)) > 0 or _has_foreign_legion(s, str(h.id), owner_id):
			h["outpost"] = null
			if owner_id == "player":
				notes.append("%s的%s筹建受阻，已作废" % [h.name, "殖民据点" if op.has("colony") else "哨站"])
			continue
		if op.has("voyage"):
			if tiles.is_empty(): tiles = hex_index(s)
			_advance_voyage(s, h, tiles, notes)
			continue
		if left > 0:
			(op as Dictionary)["monthsLeft"] = left
			continue
		h["outpost"] = null
		h["ownerId"] = owner_id
		if owner_id != "player" and op.get("overseas", false):
			h["npcPort"] = true
			h["colony"] = "sea"
			if h.nodeType == "none": h.nodeType = "port"
		if owner_id == "player":
			h["control"] = C.CONTROL_START_OUTPOST
			if op.has("colony"):
				h["colony"] = op.colony
				# 保留当地矿藏等特产。荒野随移民建成村庄或港口。
				if h.nodeType == "none":
					h.nodeType = "port" if op.colony == "sea" else "village"
				s.population.civilians += int(op.people)
				H.reveal(s.hexes, h, 1)
				notes.append("%s殖民据点落成，%d 人定居%s" % [h.name, op.people, "，殖民港已启用" if op.colony == "sea" else ""])
			else:
				notes.append("%s哨站落成，正式纳入版图" % str(h.get("name", "")))
	return notes


static func check_road(s: Dictionary, hex_id: String, index: Dictionary = {}) -> Dictionary:
	var idx := index if not index.is_empty() else hex_index(s)
	var h: Variant = idx.get(hex_id, null)
	var cost: Dictionary = C.ROAD_BUILD_COST
	var fail := func(reason: String) -> Dictionary: return {"ok": false, "reason": reason, "cost": cost}
	if not (h is Dictionary):
		return fail.call("地块不存在")
	var hd: Dictionary = h
	if str(hd.get("terrain", "")) == "ocean":
		return fail.call("海域无法修筑官道")
	if _owner_of(hd) != "player" or hd.get("occupierId", null) != null:
		return fail.call("须在己方实控领土修筑官道")
	if bool(hd.get("hasRoad", false)):
		return fail.call("该地已通官道")
	var res: Dictionary = s.get("resources", {})
	for k in cost.keys():
		if int(res.get(k, 0)) < int(cost[k]):
			return fail.call("资源不足（需 %d 金、%d 石、%d 木）" % [int(cost.gold), int(cost.stone), int(cost.wood)])
	return {"ok": true, "reason": "", "cost": cost}


# ---------------- 控制力 ----------------

static func control_of(h: Dictionary) -> int:
	return clampi(int(h.get("control", 100)), 0, 100)


static func control_output_mult(h: Dictionary) -> float:
	if h.get("occupierId", null) != null:
		return 0.0
	return 0.3 + 0.7 * float(control_of(h)) / 100.0


static func _admin_base(dist: int) -> int:
	var table: Array = C.CONTROL_BY_ADMIN_DISTANCE
	return int(table[mini(dist, table.size() - 1)])


# 每格控制力目标值与构成（供月结推进与界面拆解共用）
static func control_targets(s: Dictionary, index: Dictionary = {}) -> Dictionary:
	var idx := index if not index.is_empty() else hex_index(s)
	var regions := enclaves(s)
	var centers: Array = []
	for d_var in s.get("districts", []):
		var ch: Variant = idx.get(str((d_var as Dictionary).get("hexId", "")), null)
		if ch is Dictionary and _owner_of(ch) == "player":
			centers.append(ch)
	var garrison := {}
	for l_var in s.get("legions", []):
		var l: Dictionary = l_var
		if l.has("fleetId") or str(l.get("ownerId", "")) != "player" or int(l.get("size", 0)) <= 0:
			continue
		var lh: Variant = idx.get(str(l.get("hexId", "")), null)
		if not (lh is Dictionary):
			continue
		var bonus := clampi(floori(float(l.size) / 2.0), 0, C.CONTROL_GARRISON_MAX)
		garrison[str(lh.id)] = maxi(int(garrison.get(str(lh.id), 0)), bonus)
		for nid in H.get_neighbor_ids(int(lh.q), int(lh.r)):
			garrison[nid] = maxi(int(garrison.get(nid, 0)), floori(float(bonus) / 2.0))
	var gov_sources: Array = []
	var empire: Dictionary = s.get("empire", {})
	for g_var in empire.get("governors", []):
		var g: Dictionary = g_var
		var d := C.lookup(s.get("districts", []), g.get("districtId"))
		var official := C.lookup(s.get("roster", []), g.get("characterId"))
		var gh: Variant = idx.get(str(d.get("hexId", "")), null)
		if d.is_empty() or official.is_empty() or int(official.get("injuredMonthsLeft", 0)) > 0 or not (gh is Dictionary):
			continue
		gov_sources.append({"hex": gh, "bonus": clampi(C.CONTROL_GOVERNOR_BASE + floori(float(official.get("stewardship", 0)) / 2.0), C.CONTROL_GOVERNOR_BASE, C.CONTROL_GOVERNOR_MAX)})
	var cap_info := empire_capacity(s)
	var overcap := mini(C.CONTROL_OVERCAP_MAX_PENALTY, roundi(100.0 * float(cap_info.over) / float(maxi(1, int(cap_info.cap)))))
	var out := {}
	for h_var in s.get("hexes", []):
		var h: Dictionary = h_var
		if _owner_of(h) != "player" or str(h.get("terrain", "")) == "ocean":
			continue
		var dist := 99
		for c_var in centers:
			dist = mini(dist, H.hex_distance(h, c_var))
		var base := _admin_base(dist)
		# 据点提供基本行政能力，边远殖民地仍可逐步达到开辟区块的门槛。
		if h.has("colony"): base = maxi(base, 65)
		var isolated := int(ENCLAVE_CONTROL.get(regions.get(h.id, ""), 0))
		var gar := int(garrison.get(str(h.id), 0))
		var gov := 0
		for src in gov_sources:
			if H.hex_distance(h, src.hex) <= C.CONTROL_GOVERNOR_RADIUS:
				gov = maxi(gov, int(src.bonus))
		var road_b := C.ROAD_CONTROL_BONUS if bool(h.get("hasRoad", false)) else 0
		out[str(h.id)] = {
			"target": clampi(base + gar + gov + road_b - overcap - isolated, 0, 100),
			"base": base, "isolation": -isolated, "garrison": gar, "governor": gov, "road": road_b, "overCapacity": -overcap,
		}
	return out


static func step_control_month(s: Dictionary) -> void:
	var targets := control_targets(s)
	var rise := C.CONTROL_RISE_PER_MONTH + Tech.bonus(s, "controlRise")
	for h_var in s.get("hexes", []):
		var h: Dictionary = h_var
		var t: Variant = targets.get(str(h.get("id", "")), null)
		if not (t is Dictionary):
			continue
		var cur := control_of(h)
		var goal := int((t as Dictionary).target)
		if goal > cur:
			cur = mini(goal, cur + rise)
		elif goal < cur:
			cur = maxi(goal, cur - C.CONTROL_FALL_PER_MONTH)
		h["control"] = cur


static func count_low_control(s: Dictionary) -> int:
	var n := 0
	for h_var in s.get("hexes", []):
		var h: Dictionary = h_var
		if _owner_of(h) == "player" and str(h.get("terrain", "")) != "ocean" and control_of(h) < C.CONTROL_LOW:
			n += 1
	return n


# ---------------- NPC 打分扩张 ----------------

const _YIELD_VALUE := {"gold": 1.0, "food": 0.4, "wood": 0.5, "stone": 0.5, "metal": 1.2, "ironOre": 1.2, "manaCrystal": 2.5, "magicMaterials": 2.5, "herbs": 0.6}
const _NODE_BONUS := {"city": 25.0, "port": 12.0, "fortress": 10.0, "ancient_ruin": 6.0}


static func score_expansion_hex(f: Dictionary, h: Dictionary, own_neighbors: int) -> float:
	var pers := str(f.get("personality", ""))
	var node := str(h.get("nodeType", "none"))
	var yields: Dictionary = (C.NODE_YIELDS.get(node, C.NODE_YIELDS.none) as Dictionary).yields
	var val := 0.0
	for k in yields:
		var w := float(_YIELD_VALUE.get(k, 0.5))
		if pers == "mercantile" and k == "gold": w *= 2.0
		if pers == "zealot" and k in ["magicMaterials", "manaCrystal"]: w *= 2.0
		val += w * float(yields[k])
	val += float(_NODE_BONUS.get(node, 0.0))
	if pers == "mercantile" and node == "port": val += 15.0
	if pers == "defensive" and node == "fortress": val += 15.0
	if pers == "zealot" and node == "ancient_ruin": val += 12.0
	var compact_w := 7.0 if pers == "defensive" else (3.0 if pers == "expansionist" else 4.0)
	val += float(own_neighbors) * compact_w
	if pers == "expansionist": val += 3.0
	var econ: Dictionary = C.TERRAIN_ECON_BONUSES.get(str(h.get("terrain", "")), {})
	if not econ.is_empty(): val += 3.0
	val -= float(h.get("garrisonPower", 0)) * 0.15
	val -= float(C.TERRAIN_MOVE_COSTS.get(str(h.get("terrain", "")), 1)) * 1.5
	return val


static func npc_expansion_candidates(s: Dictionary, f: Dictionary, index: Dictionary) -> Array:
	var fid := str(f.id)
	var own: Array = []
	var foreign := PackedVector2Array()
	var box := Rect2()
	for h: Dictionary in s.get("hexes", []):
		var o := _owner_of(h)
		if o.is_empty():
			continue
		var at := Vector2(int(h.q), int(h.r))
		if o == fid:
			box = Rect2(at, Vector2.ZERO) if own.is_empty() else box.expand(at)
			own.append(h)
		elif o != "raiders" and not o.begins_with("caravan-") and str(h.get("terrain", "")) != "ocean":
			foreign.append(at)
	# 只留本国周边的他国领土，候选地逐一比距离即可
	var reach := box.grow(C.NPC_FRONTIER_RANGE + 1.5)
	var near := PackedVector2Array()
	for at in foreign:
		if reach.has_point(at): near.append(at)
	var pull := float(C.NPC_FRONTIER_PULL.get(str(f.get("personality", "")), 0.0))
	var seen := {}
	var out: Array = []
	for h: Dictionary in own:
		for nid in H.get_neighbor_ids(int(h.q), int(h.r)):
			if seen.has(nid):
				continue
			seen[nid] = true
			var nb: Variant = index.get(nid, null)
			if not (nb is Dictionary):
				continue
			var nd: Dictionary = nb
			if nd.get("ownerId", null) != null or str(nd.get("terrain", "")) == "ocean" or nd.get("outpost", null) is Dictionary:
				continue
			var own_nb := 0
			for nn in H.get_neighbor_ids(int(nd.q), int(nd.r)):
				var x: Variant = index.get(nn, null)
				if x is Dictionary and _owner_of(x) == fid:
					own_nb += 1
			var score := score_expansion_hex(f, nd, own_nb) + pull * _frontier_closeness(nd, near)
			out.append({"hex": nd, "score": score})
	out.sort_custom(func(a, b):
		if is_equal_approx(float(a.score), float(b.score)):
			return str(a.hex.id) < str(b.hex.id)
		return float(a.score) > float(b.score)
	)
	return out


# 从本国已投产且实控的港口出发。只沿海格扩展，记录最短航路，不能穿越陆桥。
static func sea_reach(s: Dictionary, fid: String, index: Dictionary, previous := {}, limit := -1) -> Dictionary:
	var ports := []
	for h: Dictionary in s.get("hexes", []):
		if _owner_of(h) == fid and Navy.port(s, h.id, fid, index) and not ControlSea.blocked(s, h.id, fid):
			ports.append(h)
	var reach := coast_routes(index, ports, previous, limit)
	for id in reach.keys():
		if _owner_of(index[id]) == fid: reach.erase(id)
	return reach


# 首次抵达的海岸只作为终点，不能穿港。民船可从多港择近出发，军舰只从实际所在港规划。
static func coast_routes(index: Dictionary, ports: Array, previous := {}, limit := -1) -> Dictionary:
	var sea := {}
	var starts := {}
	var queue: Array = []
	for h: Dictionary in ports:
		starts[h.id] = true
		if h.terrain == "ocean":
			sea[h.id] = 0
			queue.append(h.id)
			continue
		for nid in H.get_neighbor_ids(int(h.q), int(h.r)):
			if not sea.has(nid) and str(index.get(nid, {}).get("terrain", "")) == "ocean":
				sea[nid] = 1
				previous[nid] = h.id
				queue.append(nid)
	var out := {}
	var i := 0
	while i < queue.size():
		var here: Dictionary = index[queue[i]]
		var steps := int(sea[queue[i]])
		i += 1
		for nid in H.get_neighbor_ids(int(here.q), int(here.r)):
			var nb: Dictionary = index.get(nid, {})
			if nb.is_empty():
				continue
			if str(nb.get("terrain", "")) != "ocean":
				if not out.has(nid) and not starts.has(nid):
					out[nid] = steps
					previous[nid] = here.id
			elif not sea.has(nid) and (limit < 0 or steps < limit):
				sea[nid] = steps + 1
				previous[nid] = here.id
				queue.append(nid)
	return out


# 只选人员足以登陆建点的航线，返回目的地、海程、出发港与按月执行的路线。
static func overseas_site(s: Dictionary, f: Dictionary, index: Dictionary, islands_only := false) -> Dictionary:
	var fid := str(f.id)
	var previous := {}
	var max_sea := floori(float(SETTLERS - SETTLE_MIN - LAND_LOSS) / SEA_LOSS)
	var reach := sea_reach(s, fid, index, previous, max_sea)
	# 已经立足或正在筹建的外岛不再重复登陆
	var settled: Array = []
	if islands_only:
		settled = s.hexes.filter(func(h): return str(h.get("zone", "")) == "islands" and (_owner_of(h) == fid or (h.get("outpost") is Dictionary and str(h.outpost.ownerId) == fid)))
	var best := {}
	var best_score := -INF
	for hid in reach:
		var h: Dictionary = index[hid]
		if h.get("ownerId") != null or h.get("outpost") is Dictionary or int(h.get("garrisonPower", 0)) > 0:
			continue
		if islands_only and (str(h.get("zone", "")) != "islands" or int(reach[hid]) > C.NPC_SEA_VENTURE_RANGE):
			continue
		if settled.any(func(o): return H.hex_distance(o, h) <= C.NPC_SEA_VENTURE_RANGE):
			continue
		if _borders_owner(index, h, fid) or _has_foreign_legion(s, hid, fid):
			continue
		# 周围空地越多，登陆后越容易站稳
		var room := 0
		for nid in H.get_neighbor_ids(int(h.q), int(h.r)):
			var nb: Dictionary = index.get(nid, {})
			if not nb.is_empty() and nb.get("ownerId") == null and str(nb.get("terrain", "")) != "ocean":
				room += 1
		var score := score_expansion_hex(f, h, 0) + room * 2.0 - int(reach[hid]) * C.NPC_SEA_SCORE_PER_HEX
		if score > best_score or (score == best_score and str(hid) < str(best.hex.id)):
			best_score = score
			best = {"hex": h, "sea": int(reach[hid])}
	if not best.is_empty():
		var id := str(best.hex.id)
		var path := []
		while previous.has(id):
			path.push_front(id)
			id = previous[id]
		best["portId"] = id
		best["march"] = path
	return best


# 民船只携带殖民人口。预订的据点占用并发名额，船抵岸后才开始建设。
static func valid_voyage(op: Dictionary, h: Dictionary, tiles: Dictionary) -> bool:
	if op.get("overseas") != true or not op.get("ownerId") is String or op.ownerId == "player" or not H.is_coastal_hex(h, tiles):
		return false
	if not op.get("monthsLeft") is int or op.monthsLeft < 1: return false
	if not op.has("voyage"): return op.monthsLeft <= colony_months(SETTLE_MIN)
	var v: Variant = op.voyage
	if not v is Dictionary or not v.get("people") is int or v.people < SETTLE_MIN or v.people > SETTLERS:
		return false
	if not v.get("march") is Array or v.march.is_empty() or v.march.back() != h.id or not tiles.has(v.get("hexId")):
		return false
	var here: Dictionary = tiles[v.hexId]
	if v.has("stoppedTurn") and (not v.stoppedTurn is int or v.stoppedTurn < 1): return false
	if here.terrain != "ocean" and (v.has("previousHexId") or v.people != SETTLERS or v.march.size() < 2): return false
	if v.has("previousHexId") and (not tiles.has(v.previousHexId) or H.hex_distance(tiles[v.previousHexId], here) != 1):
		return false
	var arrived: int = int(v.people) - (v.march.size() - 1) * SEA_LOSS - LAND_LOSS
	if arrived < SETTLE_MIN or op.monthsLeft != v.march.size() + colony_months(arrived): return false
	var visited := {v.hexId:true}
	for id in v.march:
		if visited.has(id) or not tiles.has(id) or H.hex_distance(here, tiles[id]) != 1: return false
		visited[id] = true
		here = tiles[id]
		if id != h.id and here.terrain != "ocean": return false
	return true


static func _enemy_fleet(s: Dictionary, fid: String, id: String) -> Dictionary:
	for fleet in s.get("fleets", []):
		if fleet.hexId == id and Sea.hostile(s, fid, fleet.ownerId) and Sea.armed(fleet): return fleet
	return {}


static func _repel_voyage(s: Dictionary, h: Dictionary, enemy: Dictionary, tiles: Dictionary, notes: Array) -> void:
	var op: Dictionary = h.outpost
	var v: Dictionary = op.voyage
	var prev: Dictionary = tiles.get(v.get("previousHexId"), {})
	var name := str(C.lookup(s.factions, op.ownerId).get("name", op.ownerId))
	var result := "无路可退，全队覆没"
	v.people -= RAID_LOSS
	if not prev.is_empty() and prev.terrain == "ocean" and _enemy_fleet(s, op.ownerId, prev.id).is_empty():
		v.march.push_front(v.hexId)
		v.hexId = prev.id
		v.erase("previousHexId")
		v["stoppedTurn"] = s.turn
		var survivors: int = int(v.people) - (v.march.size() - 1) * SEA_LOSS - LAND_LOSS
		if survivors >= SETTLE_MIN:
			op.monthsLeft = v.march.size() + colony_months(survivors)
			result = "损失 %d 人，退回%s" % [RAID_LOSS, prev.name]
		else:
			result = "余员不足，放弃远征"
			h.outpost = null
	else:
		if not prev.is_empty() and Navy.port(s, prev.id, op.ownerId, tiles):
			result = "损失 %d 人，撤回%s" % [RAID_LOSS, prev.name]
		h.outpost = null
	if enemy.ownerId == "player" or s.get("observer", false):
		notes.append("%s拦截%s的民船，%s" % [enemy.name, name, result])


# 军舰本月途经民船所在海格也要逐格拦截。海战已经结算，存活的敌舰才可攻击民船。
static func intercept_voyages(s: Dictionary, fleet: Dictionary, contact: Dictionary = {}) -> Array:
	var notes := []
	if not Sea.armed(fleet): return notes
	var tiles := {}
	for h in s.hexes:
		var op: Variant = h.get("outpost")
		if not op is Dictionary or op.get("voyage", {}).get("hexId") != fleet.hexId: continue
		if not Sea.hostile(s, fleet.ownerId, op.ownerId): continue
		contact["raided"] = true
		if tiles.is_empty(): tiles = hex_index(s)
		_repel_voyage(s, h, fleet, tiles, notes)
	return notes


static func _advance_voyage(s: Dictionary, h: Dictionary, tiles: Dictionary, notes: Array) -> void:
	var op: Dictionary = h.outpost
	var v: Dictionary = op.voyage
	if v.get("stoppedTurn") == s.turn: return
	v.erase("stoppedTurn")
	var here: Dictionary = tiles[v.hexId]
	if here.terrain != "ocean" and not Navy.port(s, here.id, op.ownerId, tiles):
		h.outpost = null
		return
	if here.terrain != "ocean" and ControlSea.blocked(s, here.id, op.ownerId): return
	var next: Dictionary = tiles[v.march.pop_front()]
	v["previousHexId"] = v.hexId
	v.hexId = next.id
	v.people -= colony_loss(next)
	op.monthsLeft -= 1
	if next.id == h.id:
		op.erase("voyage")
		op.monthsLeft = colony_months(v.people)
		if op.monthsLeft <= 0: h.outpost = null
		return
	var contacts := ControlSea.intercept(s, op.ownerId, next.id, tiles)
	if not contacts.is_empty():
		if s.get("observer", false): notes.append_array(contacts)
		notes.append_array(Ops.raids_at(s, next.id, tiles))
		return
	var enemy := _enemy_fleet(s, op.ownerId, next.id)
	if not enemy.is_empty(): _repel_voyage(s, h, enemy, tiles, notes)


static func _sea_venture_due(s: Dictionary, f: Dictionary) -> bool:
	var turn := int(s.get("turn", 0))
	return turn >= C.NPC_SEA_VENTURE_START_TURN and str(f.get("tier", "")) in ["kingdom", "empire"] and plan_of(f).get("goal", "") == "expand" \
			and (turn + str(f.id).hash()) % C.NPC_SEA_VENTURE_EVERY < C.NPC_SEA_VENTURE_WINDOW


# 离最近的他国领土越近越大，范围外为 0
static func _frontier_closeness(h: Dictionary, foreign: PackedVector2Array) -> int:
	var at := Vector2(int(h.q), int(h.r))
	var best := C.NPC_FRONTIER_RANGE
	for p in foreign:
		var d := p - at
		best = mini(best, int(maxf(maxf(absf(d.x), absf(d.y)), absf(d.x + d.y))))
		if best <= 1: break
	return C.NPC_FRONTIER_RANGE - best


# 电脑国家当前方略 {goal, target, since}，由 npc_brain 制定；没有或损坏时为空
static func plan_of(f: Dictionary) -> Dictionary:
	var plan: Variant = f.get("plan")
	return plan if plan is Dictionary and plan.get("goal") in ["expand", "conquer", "defend", "develop"] and plan.get("target") is String else {}


# 疆域上限随扩张意愿增减，但不低于晋升所需
static func npc_capacity(s: Dictionary, f: Dictionary) -> int:
	var tier := str(f.get("tier", "lord"))
	var base := roundi(int(C.NPC_CAPACITY_BY_TIER.get(tier, 10)) * float(D.expansion(s).capacity))
	return maxi(base, int(C.NPC_PROMOTION.get(tier, {}).get("land", 0)))


static func npc_influence_income(s: Dictionary, f: Dictionary) -> int:
	return int(C.NPC_INFLUENCE_INCOME.get(str(f.get("tier", "lord")), 2)) + int(D.expansion(s).influence)


# NPC 月度扩张：累积影响力，在疆域软上限与并发上限内为高分的已肃清无主地块筹建哨站；
# 最高分若仍有守军，则记为 expandTargetHexId 交由军团前往肃清。陆上无地可扩时渡海另觅据点。
# 只差金币时把所需数额记入 budget.saving，供调用方本月少征兵；渡海时记 budget.overseas
static func step_npc_expansion(s: Dictionary, f: Dictionary, index: Dictionary, counts: Dictionary = {}, budget: Dictionary = {}) -> String:
	f["influence"] = mini(C.NPC_INFLUENCE_CAP, int(f.get("influence", 10)) + npc_influence_income(s, f))
	f["expandTargetHexId"] = null
	var fid := str(f.id)
	var owned := owned_land_count(s, fid) if counts.is_empty() else int(counts.get(fid, 0))
	var room := npc_capacity(s, f) - owned
	if room <= 0:
		return ""
	# 在建哨站也占疆域名额
	var pending := pending_outposts(s, fid)
	room = mini(room, outpost_concurrent_cap(s, fid)) - pending
	if room <= 0:
		return ""
	var cost := outpost_cost(s, fid, owned)
	var reserve := 0
	if int(s.get("turn", 0)) >= C.NPC_WAR_START_TURN:
		match str(plan_of(f).get("goal", "")):
			"conquer": reserve = C.NPC_WAR_PLAN_RESERVE
			"expand": reserve = 0
			_: reserve = int(C.NPC_WAR_INFLUENCE_RESERVE.get(str(f.get("personality", "")), 0))
	var candidates := npc_expansion_candidates(s, f, index)
	var landlocked := candidates.is_empty()
	if landlocked or _sea_venture_due(s, f):
		var spare := int(f.influence) - int(cost.influence) - reserve
		var site := {}
		if not landlocked or spare >= C.NPC_SEA_INFLUENCE_PER_HEX:
			site = overseas_site(s, f, index, not landlocked)
		if not site.is_empty():
			var gold := int(cost.gold) + SEA_FARE
			var influence := int(site.sea) * C.NPC_SEA_INFLUENCE_PER_HEX
			# 远征期内先攒够花费，暂不就近占地
			if spare < influence:
				return ""
			if int(f.get("treasury", 0)) < gold:
				budget["saving"] = gold
				return ""
			f["treasury"] = int(f.treasury) - gold
			f["influence"] = int(f.influence) - int(cost.influence) - influence
			var survivors := SETTLERS - int(site.sea) * SEA_LOSS - LAND_LOSS
			place_outpost(s, site.hex, fid, site.march.size() + colony_months(survivors))
			site.hex.outpost["overseas"] = true
			site.hex.outpost["voyage"] = {"hexId":site.portId, "people":SETTLERS, "march":site.march}
			budget["overseas"] = true
			return "从%s租船出海，前往%s" % [index[site.portId].name, site.hex.name]
	var places: Array = []
	for c in candidates:
		var h: Dictionary = c.hex
		if int(h.get("garrisonPower", 0)) > 0:
			if f.expandTargetHexId == null:
				f["expandTargetHexId"] = str(h.id)
			continue
		if _has_foreign_legion(s, str(h.id), fid):
			continue
		if int(f.influence) < int(cost.influence) + reserve:
			break
		if int(f.get("treasury", 0)) < int(cost.gold):
			budget["saving"] = int(cost.gold)
			break
		f["treasury"] = int(f.treasury) - int(cost.gold)
		f["influence"] = int(f.influence) - int(cost.influence)
		place_outpost(s, h, fid)
		places.append(str(h.get("name", "")))
		if places.size() >= room:
			break
	return "" if places.is_empty() else "在%s筹建哨站" % "、".join(places)


# ---------------- NPC 晋升 ----------------

const _TIER_LABEL := {"duchy": "公国", "kingdom": "王国", "empire": "帝国"}


# 疆域、兵力、国库与年代都达标则升一级并支付花费；附庸与叛军不晋升，帝国数量有上限
static func step_npc_promotion(s: Dictionary, f: Dictionary) -> String:
	var rule: Dictionary = C.NPC_PROMOTION.get(str(f.get("tier", "")), {})
	if rule.is_empty() or not bool(f.get("alive", false)) or bool(f.get("isVassalOfPlayer", false)) or bool(f.get("isRebel", false)):
		return ""
	var turn := int(s.get("turn", 0))
	if turn < int(rule.turn) or turn - int(f.get("tierSince", -999)) < C.NPC_PROMOTION_COOLDOWN:
		return ""
	if int(f.get("powerRating", 0)) < int(rule.power) or int(f.get("treasury", 0)) < int(rule.cost) or owned_land_count(s, str(f.id)) < int(rule.land):
		return ""
	if rule.to == "empire" and s.factions.filter(func(x): return bool(x.get("alive", false)) and str(x.get("tier", "")) == "empire").size() >= C.NPC_MAX_EMPIRES:
		return ""
	f["treasury"] = int(f.treasury) - int(rule.cost)
	f["tier"] = rule.to
	f["tierSince"] = turn
	return "%s疆域日广，晋为%s" % [str(f.name), _TIER_LABEL[rule.to]]
