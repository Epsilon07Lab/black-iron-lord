class_name WarEngine
extends RefCounted

# 战争与附庸：制造宣称、外交博弈、占领与战争分数、和谈兑现、附庸忠诚、民怨与叛乱
# 随机数只经调用方传入的 roll_fn（rngState），保持确定性

const C = preload("constants.gd")
const H = preload("hex_map.gd")
const M = preload("military.gd")
const TR = preload("territory.gd")
const Tech = preload("tech.gd")
const D = preload("game_difficulty.gd")


# —— 基础查询 ——

static func player_rank(s: Dictionary) -> int:
	return int((C.STAGE_DEFS.get(str(s.get("stage", "manor_lord")), {}) as Dictionary).get("order", 1))


static func tier_rank(f: Dictionary) -> int:
	return int(C.WAR_TIER_RANK.get(str(f.get("tier", "lord")), 2))


static func power_of(s: Dictionary, id: String) -> int:
	if id == "player":
		return M.get_total_army_size(s)
	return int(C.lookup(s.get("factions", []), id).get("powerRating", 0))


static func name_of(s: Dictionary, id: String) -> String:
	if id == "pirates": return "五海海盗"
	if id == "player":
		return str(s.get("manorName", "我方"))
	return str(C.lookup(s.get("factions", []), id).get("name", id))


static func capital_of(s: Dictionary, id: String) -> String:
	if id != "player":
		return str(C.lookup(s.get("factions", []), id).get("capitalHexId", ""))
	var fallback := ""
	for h in s.hexes:
		if str(h.get("ownerId", "")) != "player" or str(h.get("terrain", "")) == "ocean":
			continue
		if str(h.get("nodeType", "")) == "manor_seat":
			return str(h.id)
		if fallback.is_empty():
			fallback = str(h.id)
	return fallback


# 地块的实际控制者：被占领时为占领方，否则为所有者；无主为空串
static func controller_of(h: Dictionary) -> String:
	var occ: Variant = h.get("occupierId", null)
	if occ != null:
		return str(occ)
	var owner: Variant = h.get("ownerId", null)
	return "" if owner == null else str(owner)


static func wars(s: Dictionary) -> Array:
	return s.get("wars", []) if s.get("wars", []) is Array else []


static func claims(s: Dictionary) -> Array:
	return s.get("claims", []) if s.get("claims", []) is Array else []


static func side_ids(s: Dictionary, war: Dictionary, side: String) -> Array:
	var lead := str(war.get("attackerId" if side == "attacker" else "defenderId", ""))
	var other := str(war.get("defenderId" if side == "attacker" else "attackerId", ""))
	var ids := [lead]
	if lead == "player":
		for f in s.factions:
			if bool(f.get("alive", false)) and bool(f.get("isVassalOfPlayer", false)) and str(f.id) != other:
				if str(vassal_contract_of(f).get("militaryObligation", "standard")) == "exempt":
					continue
				ids.append(str(f.id))
	# 随防守方参战的盟友；中途亡国或臣服于玩家者退出
	if side == "defender":
		for id in allies_in(war):
			var ally := C.lookup(s.factions, id)
			if not ids.has(id) and id != other and bool(ally.get("alive", false)) and not bool(ally.get("isVassalOfPlayer", false)):
				ids.append(id)
	return ids


static func allies_in(war: Dictionary) -> Array:
	return war.allies if war.get("allies") is Array else []


static func side_of(s: Dictionary, war: Dictionary, id: String) -> String:
	if side_ids(s, war, "attacker").has(id):
		return "attacker"
	if side_ids(s, war, "defender").has(id):
		return "defender"
	return ""


# 与玩家直接对阵（双方均为主导方）的战争或外交博弈
static func player_war_with(s: Dictionary, fid: String) -> Dictionary:
	for w in wars(s):
		var a := str(w.get("attackerId", ""))
		var d := str(w.get("defenderId", ""))
		if (a == "player" and d == fid) or (a == fid and d == "player"):
			return w
	return {}


static func is_busy(s: Dictionary, id: String) -> bool:
	for w in wars(s):
		if str(w.get("attackerId", "")) == id or str(w.get("defenderId", "")) == id or allies_in(w).has(id):
			return true
	return false


# 该国作为盟友随他国与玩家作战的那场战争；须与主导国议和才能了结
static func ally_war_with(s: Dictionary, fid: String) -> Dictionary:
	for w in wars(s):
		if allies_in(w).has(fid) and str(w.get("attackerId", "")) == "player":
			return w
	return {}


# —— 防御同盟（电脑国家之间）：pacts = {对方 id: 到期回合}，双方各记一份 ——

static func pact_left(s: Dictionary, a: String, b: String) -> int:
	var left := 0
	for pair in [[a, b], [b, a]]:
		var book: Variant = C.lookup(s.factions, pair[0]).get("pacts")
		if book is Dictionary:
			left = maxi(left, int(book.get(pair[1], 0)) - int(s.turn))
	return left


static func pacts_of(s: Dictionary, f: Dictionary) -> Array:
	var book: Variant = f.get("pacts")
	return book.keys().filter(func(id): return int(book[id]) > int(s.turn) and bool(C.lookup(s.factions, str(id)).get("alive", false))) if book is Dictionary else []


static func sign_pact(s: Dictionary, a: Dictionary, b: Dictionary) -> void:
	for pair in [[a, b], [b, a]]:
		if not (pair[0].get("pacts") is Dictionary):
			pair[0]["pacts"] = {}
		pair[0].pacts[str(pair[1].id)] = int(s.turn) + C.NPC_PACT_MONTHS


static func purge_pacts(s: Dictionary) -> void:
	for f in s.factions:
		if not f.has("pacts"):
			continue
		var kept := {}
		if bool(f.alive) and not bool(f.isVassalOfPlayer):
			for id in pacts_of(s, f):
				if not bool(C.lookup(s.factions, str(id)).get("isVassalOfPlayer", false)):
					kept[id] = int(f.pacts[id])
		if kept.is_empty():
			f.erase("pacts")
		else:
			f["pacts"] = kept


# 若 attacker 进攻 target，会随其参战的盟友。玩家的盟友指已缔结同盟的国家
static func defenders_of(s: Dictionary, target: String, attacker: String) -> Array:
	var ids: Array = []
	if target == "player":
		for f in s.factions:
			if bool(f.hasAlliance):
				ids.append(str(f.id))
	else:
		ids = pacts_of(s, C.lookup(s.factions, target))
	return ids.filter(func(id):
		var f := C.lookup(s.factions, id)
		if id == attacker or not bool(f.get("alive", false)) or bool(f.isVassalOfPlayer) or is_busy(s, id) or pact_left(s, id, attacker) > 0:
			return false
		return attacker != "player" or not (bool(f.hasAlliance) or int(f.nonAggressionMonths) > 0))


# 进攻 target 时须面对的兵力：分身乏术者打折，盟友按比例计入
static func guard_power(s: Dictionary, target: String, attacker: String) -> float:
	var total := float(power_of(s, target)) * (C.NPC_WAR_BUSY_TARGET_MULT if is_busy(s, target) else 1.0)
	for id in defenders_of(s, target, attacker):
		total += power_of(s, id) * C.NPC_WAR_ALLY_WEIGHT
	return total


# 处于交战阶段的敌对势力集合（含附庸随宗主参战；兼容仅设置了 atWarWithPlayer 的旧数据）
static func enemies_of(s: Dictionary, id: String) -> Dictionary:
	var out := {}
	for w in wars(s):
		if str(w.get("phase", "")) != "war":
			continue
		var side := side_of(s, w, id)
		if side.is_empty():
			continue
		for e in side_ids(s, w, "defender" if side == "attacker" else "attacker"):
			out[e] = true
	for f in s.get("factions", []):
		if bool(f.get("alive", false)) and bool(f.get("atWarWithPlayer", false)):
			if id == "player":
				out[str(f.id)] = true
			elif str(f.id) == id:
				out["player"] = true
	return out


static func at_war(s: Dictionary, a: String, b: String) -> bool:
	return enemies_of(s, a).has(b)


static func update_relation(f: Dictionary) -> void:
	f.opinion = clampi(int(f.opinion), -100, 100)
	f.vassalLoyalty = clampi(int(f.vassalLoyalty), 0, 100)
	if f.isVassalOfPlayer: f.relation = "vassal"
	elif f.hasAlliance: f.relation = "allied"
	elif f.atWarWithPlayer: f.relation = "hostile"
	elif f.opinion >= 20: f.relation = "friendly"
	elif f.opinion < 0: f.relation = "tense"
	else: f.relation = "neutral"


static func sync_flags(s: Dictionary) -> void:
	var foes := {}
	for w in wars(s):
		if str(w.get("phase", "")) != "war":
			continue
		var side := side_of(s, w, "player")
		if side.is_empty():
			continue
		for e in side_ids(s, w, "defender" if side == "attacker" else "attacker"):
			foes[e] = true
	for f in s.factions:
		f.atWarWithPlayer = bool(f.get("alive", false)) and foes.has(str(f.id))
		update_relation(f)


static func eliminate(s: Dictionary, f: Dictionary) -> void:
	f.alive = false
	f.atWarWithPlayer = false
	f.hasAlliance = false
	f.isVassalOfPlayer = false
	f.hasTradePact = false
	s.legions = s.legions.filter(func(l): return l.ownerId != f.id)
	s["fleets"] = s.get("fleets", []).filter(func(fleet): return fleet.ownerId != f.id)
	s["shipOrders"] = s.get("shipOrders", []).filter(func(order): return order.ownerId != f.id)
	s["admirals"] = s.get("admirals", []).filter(func(officer): return officer.ownerId != f.id)
	for h: Dictionary in s.hexes:
		if h.get("outpost") is Dictionary and h.outpost.ownerId == f.id: h.outpost = null
		if h.get("npcWorks", {}).get("ownerId") == f.id: h.erase("npcWorks")
	f.powerRating = 0
	s["claims"] = claims(s).filter(func(c): return str(c.get("factionId", "")) != str(f.id))


# —— 战争分数 ——

static func goal_need(war: Dictionary) -> int:
	var goal: Dictionary = war.get("goal", {})
	var kind := str(goal.get("kind", "reparations"))
	if kind == "conquest":
		return maxi(1, (goal.get("hexIds", []) as Array).size()) * C.WAR_SCORE_GOAL_HEX
	return int(C.WAR_GOAL_NEED.get(kind, C.WAR_GOAL_NEED.reparations))


# 防守方取胜的门槛：独立战争为平叛，其余为索要赔款
static func defender_need(war: Dictionary) -> int:
	var kind := str((war.get("goal", {}) as Dictionary).get("kind", ""))
	return int(C.WAR_GOAL_NEED.independence if kind == "independence" else C.WAR_GOAL_NEED.reparations)


static func _hex_value(s: Dictionary, war: Dictionary, h: Dictionary, owner: String) -> int:
	if str(h.id) == capital_of(s, owner):
		return C.WAR_SCORE_CAPITAL
	if ((war.get("goal", {}) as Dictionary).get("hexIds", []) as Array).has(str(h.id)):
		return C.WAR_SCORE_GOAL_HEX
	return C.WAR_SCORE_OTHER_HEX


# 以进攻方视角计：占领对方地块与会战胜负累积，-100~100
static func war_score(s: Dictionary, war: Dictionary) -> int:
	var att := side_ids(s, war, "attacker")
	var dfn := side_ids(s, war, "defender")
	var total := int(war.get("battleScore", 0))
	for h in s.hexes:
		var occ: Variant = h.get("occupierId", null)
		var owner: Variant = h.get("ownerId", null)
		if occ == null or owner == null:
			continue
		if dfn.has(str(owner)) and att.has(str(occ)):
			total += _hex_value(s, war, h, str(owner))
		elif att.has(str(owner)) and dfn.has(str(occ)):
			total -= _hex_value(s, war, h, str(owner))
	return clampi(total, -100, 100)


static func score_for(s: Dictionary, war: Dictionary, id: String) -> int:
	var sc := war_score(s, war)
	return sc if side_of(s, war, id) == "attacker" else -sc


static func record_battle(s: Dictionary, attacker_id: String, defender_id: String, attacker_won: bool) -> void:
	if defender_id.is_empty() or defender_id == attacker_id:
		return
	for w in wars(s):
		if str(w.get("phase", "")) != "war":
			continue
		var sa := side_of(s, w, attacker_id)
		var sd := side_of(s, w, defender_id)
		if sa.is_empty() or sd.is_empty() or sa == sd:
			continue
		var delta := C.WAR_SCORE_BATTLE if attacker_won else -C.WAR_SCORE_BATTLE
		if sa == "defender":
			delta = -delta
		w.battleScore = clampi(int(w.get("battleScore", 0)) + delta, -C.WAR_SCORE_BATTLE_CAP, C.WAR_SCORE_BATTLE_CAP)
		w.score = war_score(s, w)


# 攻方取胜后处置地块：无主/游匪仅肃清；交战敌方领土记为占领；己方或友方被占地块收复
static func on_capture(s: Dictionary, army_owner: String, target: Dictionary) -> String:
	var owner: Variant = target.get("ownerId", null)
	if owner == null or str(owner) == "raiders":
		target.ownerId = null
		target.occupierId = null
		return "肃清"
	if str(owner) == army_owner or not at_war(s, army_owner, str(owner)):
		target.occupierId = null
		return "收复"
	target.occupierId = army_owner
	return "占领"


# —— 宣称（仅玩家）与外交博弈 ——

static func claim_cost(f: Dictionary, kind: String, n: int) -> int:
	if kind == "vassalize":
		return C.CLAIM_VASSAL_BASE + C.CLAIM_VASSAL_PER_RANK * tier_rank(f)
	return C.CLAIM_CONQUEST_BASE + C.CLAIM_CONQUEST_PER_HEX * maxi(1, n)


# 可宣称的对方地块：与进攻方领土相邻、非对方首府，按产出价值排序
static func conquest_candidates(s: Dictionary, attacker_id: String, fid: String, index := {}) -> Array:
	if index.is_empty():
		index = TR.hex_index(s)
	var cap := capital_of(s, fid)
	var scorer := {"personality": "expansionist"}
	if attacker_id != "player":
		scorer = C.lookup(s.factions, attacker_id)
	var out: Array = []
	for h in s.hexes:
		if str(h.get("ownerId", "")) != fid or str(h.id) == cap or str(h.get("terrain", "")) == "ocean":
			continue
		var touches := false
		for nb_id in H.get_neighbor_ids(int(h.q), int(h.r)):
			var nb: Dictionary = index.get(nb_id, {})
			if not nb.is_empty() and str(nb.get("ownerId", "")) == attacker_id:
				touches = true
				break
		if touches:
			out.append({"id": str(h.id), "score": TR.score_expansion_hex(scorer, h, 0)})
	out.sort_custom(func(a, b): return a.score > b.score or (a.score == b.score and a.id < b.id))
	return out.map(func(e): return e.id)


# 该地块距我方领土的格数（1 为接壤），超出可宣称范围为 0
static func _claim_distance(h: Dictionary, index: Dictionary) -> int:
	var best := 0
	var reach := C.CLAIM_REMOTE_RANGE
	for dq in range(-reach, reach + 1):
		for dr in range(maxi(-reach, -dq - reach), mini(reach, -dq + reach) + 1):
			var near: Dictionary = index.get(H.hex_id(int(h.q) + dq, int(h.r) + dr), {})
			if near.is_empty() or str(near.get("ownerId", "")) != "player":
				continue
			var dist := H.hex_distance(h, near)
			if best == 0 or dist < best:
				best = dist
	return best


# 玩家可宣称的对方地块：先接壤（按产出），再由近及远。电脑国家索地只用 conquest_candidates
static func claimable_hexes(s: Dictionary, fid: String) -> Array:
	var index := TR.hex_index(s)
	var out := conquest_candidates(s, "player", fid, index)
	var cap := capital_of(s, fid)
	var remote: Array = []
	for h in s.hexes:
		if str(h.get("ownerId", "")) != fid or str(h.id) == cap or str(h.get("terrain", "")) == "ocean":
			continue
		var dist := _claim_distance(h, index)
		if dist > 1:
			remote.append([dist, str(h.id)])
	remote.sort()
	return out + remote.map(func(e): return e[1])


# 逐块校验领土宣称目标。weight 为计价块数，非接壤地块按倍数计；held 为宣称中已有的地块
static func _check_claim_hexes(s: Dictionary, fid: String, ids: Array, held: Array = []) -> Dictionary:
	if held.size() + ids.size() > C.CLAIM_CONQUEST_MAX_HEXES:
		return {"reason": "一份宣称最多 %d 块地" % C.CLAIM_CONQUEST_MAX_HEXES}
	var index := TR.hex_index(s)
	var cap := capital_of(s, fid)
	var weight := 0
	for hid in ids:
		var h: Dictionary = index.get(hid, {})
		if h.is_empty() or str(h.get("ownerId", "")) != fid or str(h.get("terrain", "")) == "ocean":
			return {"reason": "宣称地块须为该国陆上领土"}
		if hid == cap:
			return {"reason": "首府不可宣称"}
		if held.has(hid) or ids.count(hid) > 1:
			return {"reason": "该地块已在宣称之内"}
		var dist := _claim_distance(h, index)
		if dist == 0:
			return {"reason": "须在我方边境 %d 格以内" % C.CLAIM_REMOTE_RANGE}
		weight += 1 if dist == 1 else C.CLAIM_REMOTE_MULT
	return {"reason": "", "weight": weight}


static func _claim_barrier(s: Dictionary, f: Dictionary) -> String:
	if f.is_empty() or not bool(f.get("alive", false)):
		return "势力已不存在"
	if not bool(f.get("discovered", true)):
		return "尚未探明该国方位"
	if bool(f.isVassalOfPlayer) or bool(f.hasAlliance):
		return "不能对盟友或臣属制造宣称"
	if not player_war_with(s, str(f.id)).is_empty():
		return "双方已处于外交博弈或交战中"
	return ""


static func check_claim(s: Dictionary, fid: String, kind: String, hex_ids: Array) -> Dictionary:
	var f := C.lookup(s.factions, fid)
	var barrier := _claim_barrier(s, f)
	if not barrier.is_empty():
		return {"ok": false, "reason": barrier}
	var replaces_stale := false
	for c in claims(s):
		if str(c.get("factionId", "")) != fid:
			continue
		if str(c.get("kind", "")) != "conquest" or not (_claim_target_ownership(s, fid, c).hexIds as Array).is_empty():
			return {"ok": false, "reason": "已对该国持有宣称"}
		# 全部失效的旧领土宣称仅在成功造出新宣称时被替换。
		replaces_stale = true
	var ids: Array = []
	var weight := 0
	if kind == "conquest":
		ids = hex_ids.map(func(x): return str(x))
		if ids.is_empty():
			ids = claimable_hexes(s, fid).slice(0, 1)
			if ids.is_empty():
				return {"ok": false, "reason": "该国没有距我方边境 %d 格以内的可宣称地块" % C.CLAIM_REMOTE_RANGE}
		var targets := _check_claim_hexes(s, fid, ids)
		if not str(targets.reason).is_empty():
			return {"ok": false, "reason": str(targets.reason)}
		weight = int(targets.weight)
	elif kind == "vassalize":
		if player_rank(s) <= tier_rank(f):
			return {"ok": false, "reason": "爵位须高于对方阶位方可发动附庸战"}
	else:
		return {"ok": false, "reason": "无效战争目标"}
	var cost := claim_cost(f, kind, weight)
	if int(s.get("influence", 0)) < cost:
		return {"ok": false, "reason": "影响力不足（需 %d）" % cost, "cost": cost}
	return {"ok": true, "reason": "", "cost": cost, "hexIds": ids, "replacesStaleClaim": replaces_stale}


# 筹备中且仍有有效目标的领土宣称，可继续追加地块；没有则为空
static func preparing_claim(s: Dictionary, fid: String) -> Dictionary:
	for c in claims(s):
		if str(c.get("factionId", "")) == fid and str(c.get("kind", "")) == "conquest" and int(c.get("monthsLeft", 0)) > 0 \
				and not (_claim_target_ownership(s, fid, c).hexIds as Array).is_empty():
			return c
	return {}


static func check_extend_claim(s: Dictionary, fid: String, hex_ids: Array) -> Dictionary:
	var barrier := _claim_barrier(s, C.lookup(s.factions, fid))
	if not barrier.is_empty():
		return {"ok": false, "reason": barrier}
	var claim := preparing_claim(s, fid)
	if claim.is_empty():
		return {"ok": false, "reason": "没有筹备中的领土宣称可追加"}
	var ids: Array = hex_ids.map(func(x): return str(x))
	if ids.is_empty():
		return {"ok": false, "reason": "未指定追加的地块"}
	var targets := _check_claim_hexes(s, fid, ids, claim.hexIds)
	if not str(targets.reason).is_empty():
		return {"ok": false, "reason": str(targets.reason)}
	var cost := C.CLAIM_CONQUEST_PER_HEX * int(targets.weight)
	if int(s.get("influence", 0)) < cost:
		return {"ok": false, "reason": "影响力不足（需 %d）" % cost, "cost": cost}
	return {"ok": true, "reason": "", "cost": cost, "hexIds": ids, "months": int(claim.monthsLeft) + C.CLAIM_EXTEND_MONTHS}


static func extend_claim(s: Dictionary, fid: String, chk: Dictionary) -> String:
	var claim := preparing_claim(s, fid)
	s.influence = int(s.influence) - int(chk.cost)
	claim.hexIds.append_array(chk.hexIds)
	claim.monthsLeft = int(chk.months)
	return "已将 %d 块地加入对%s的宣称（耗 %d 影响力，%d 个月后就绪）" % [chk.hexIds.size(), name_of(s, fid), int(chk.cost), int(chk.months)]


# 撤回领土宣称中的一块地，影响力不退；全部撤回后宣称作废。目标已失效也可撤回。失败返回空串
static func withdraw_claim_hex(s: Dictionary, fid: String, hid: String) -> String:
	for c in claims(s):
		if str(c.get("factionId", "")) != fid or str(c.get("kind", "")) != "conquest" or not (c.hexIds as Array).has(hid):
			continue
		c.hexIds.erase(hid)
		if (c.hexIds as Array).is_empty():
			s.claims.erase(c)
			return "对%s的宣称已全部撤回" % name_of(s, fid)
		return "已从对%s的宣称中撤回 1 块地，尚余 %d 块" % [name_of(s, fid), c.hexIds.size()]
	return ""


static func fabricate_claim(s: Dictionary, fid: String, kind: String, chk: Dictionary) -> String:
	var f := C.lookup(s.factions, fid)
	s.influence = int(s.influence) - int(chk.cost)
	var replaced_stale := bool(chk.get("replacesStaleClaim", false))
	if replaced_stale:
		s.claims = claims(s).filter(func(c): return str(c.get("factionId", "")) != fid)
	s.claims.append({"id": "claim-%d-%s" % [int(s.turn), fid], "factionId": fid, "kind": kind,
		"hexIds": chk.hexIds, "monthsLeft": int(C.CLAIM_MONTHS[kind])})
	f.opinion = int(f.opinion) - C.CLAIM_OPINION_HIT
	update_relation(f)
	var notice := "着手对%s制造%s宣称（耗 %d 影响力，%d 个月后就绪）" % [str(f.name), "领土" if kind == "conquest" else "附庸", int(chk.cost), int(C.CLAIM_MONTHS[kind])]
	return notice + "；已替换该国失效的旧宣称" if replaced_stale else notice


static func ready_claim(s: Dictionary, fid: String) -> Dictionary:
	for c in claims(s):
		if str(c.get("factionId", "")) == fid and int(c.get("monthsLeft", 1)) <= 0:
			return c
	return {}


# 成熟宣称仍需复核归属；此处分辨的是所有权而非临时占领。
static func _claim_target_ownership(s: Dictionary, fid: String, claim: Dictionary) -> Dictionary:
	var ids: Array = claim.get("hexIds", [])
	if str(claim.get("kind", "")) != "conquest":
		return {"hexIds": ids.duplicate(), "invalidHexIds": []}
	var index := TR.hex_index(s)
	var kept: Array = []
	var invalid: Array = []
	for hid in ids:
		var h: Dictionary = index.get(str(hid), {})
		if not h.is_empty() and str(h.get("ownerId", "")) == fid:
			kept.append(hid)
		else:
			invalid.append(hid)
	return {"hexIds": kept, "invalidHexIds": invalid}


# 只读校验。即使不能发难，也返回这份宣称的地块归属结果供详情页使用。
static func check_press_claim(s: Dictionary, fid: String) -> Dictionary:
	var claim := ready_claim(s, fid)
	var ready := not claim.is_empty()
	if not ready:
		for candidate in claims(s):
			if str(candidate.get("factionId", "")) == fid:
				claim = candidate
				break
	var result := _claim_target_ownership(s, fid, claim)
	var f := C.lookup(s.factions, fid)
	var reason := ""
	if f.is_empty() or not bool(f.get("alive", false)):
		reason = "势力已不存在"
	elif not player_war_with(s, fid).is_empty():
		reason = "双方已处于外交博弈或交战中"
	elif not ally_war_with(s, fid).is_empty():
		reason = "该国正随盟友与我方交战，须先与主导国议和"
	elif not ready:
		reason = "须先对该国制造宣称并待其就绪"
	elif bool(f.isVassalOfPlayer) or bool(f.hasAlliance):
		reason = "不能对盟友或臣属发难"
	elif str(claim.get("kind", "")) == "conquest" and (result.hexIds as Array).is_empty():
		reason = "宣称地块已全部失效，请重新制造宣称"
	result["ok"] = reason.is_empty()
	result["reason"] = reason
	result["allies"] = defenders_of(s, fid, "player")
	return result


static func start_war(s: Dictionary, attacker: String, defender: String, goal: Dictionary, play_months: int) -> Dictionary:
	if not (s.get("wars") is Array):
		s["wars"] = []
	var w := {"id": "war-%d-%s-%s" % [int(s.turn), attacker, defender], "attackerId": attacker, "defenderId": defender,
		"goal": goal, "phase": "play" if play_months > 0 else "war", "monthsLeft": play_months, "months": 0,
		"battleScore": 0, "score": 0, "startTurn": int(s.turn)}
	if str(goal.get("kind", "")) != "independence":
		var allies := defenders_of(s, defender, attacker)
		if not allies.is_empty():
			w["allies"] = allies
	s.wars.append(w)
	sync_flags(s)
	return w


# 玩家至少曾经探索或当前能看见的地块才可以显示其名称。
static func claim_target_label(hex: Dictionary, player_visible: Dictionary) -> String:
	if hex.is_empty() or (not bool(hex.get("explored", false)) and not player_visible.has(str(hex.get("id", "")))):
		return "未探明地块"
	var hex_name := str(hex.get("name", ""))
	return "未命名地块" if hex_name.is_empty() else hex_name


static func goal_text(s: Dictionary, war: Dictionary) -> String:
	var goal: Dictionary = war.get("goal", {})
	match str(goal.get("kind", "")):
		"conquest":
			var names: Array = []
			var player_involved := str(war.get("attackerId", "")) == "player" or str(war.get("defenderId", "")) == "player"
			var player_visible: Dictionary = {}
			var vision_checked := false
			for hid in goal.get("hexIds", []):
				var hex := C.lookup(s.hexes, str(hid))
				if not player_involved:
					names.append(str(hex.get("name", hid)))
					continue
				if not vision_checked and not hex.is_empty() and not bool(hex.get("explored", false)):
					player_visible = H.compute_player_vision(s).get("visible", {})
					vision_checked = true
				names.append(claim_target_label(hex, player_visible))
			return "割让" + "、".join(names)
		"vassalize":
			return "纳为附庸"
		"independence":
			return "独立"
	return "索要赔款"


# —— 和谈兑现 ——

static func _relocate(s: Dictionary, l: Dictionary) -> void:
	if l.has("fleetId"): return
	var cap := capital_of(s, str(l.ownerId))
	if not cap.is_empty() and cap != str(l.hexId):
		l.hexId = cap
		l["marchTargetHexId"] = null
		l.erase("march")


static func _transfer_hex(s: Dictionary, h: Dictionary, new_owner: String) -> void:
	var old := str(h.get("ownerId", ""))
	h.ownerId = new_owner
	h.occupierId = null
	h.garrisonPower = 0
	h.erase("unrest")
	if old == "player":
		h.districtId = null
	if new_owner == "player":
		h["control"] = C.CONTROL_START_CONQUERED
		H.reveal(s.hexes, h)
	for l in s.legions:
		if str(l.hexId) == str(h.id) and str(l.ownerId) != new_owner:
			_relocate(s, l)
	var f := C.lookup(s.factions, old)
	if not f.is_empty() and str(f.capitalHexId) == str(h.id):
		var seat := C.lookup(s.hexes, old, "ownerId")
		if not seat.is_empty():
			f.capitalHexId = seat.id
		else:
			eliminate(s, f)


static func _make_vassal(f: Dictionary) -> void:
	f.isVassalOfPlayer = true
	f.hasAlliance = false
	f.hasScoutTransit = true
	f.discovered = true
	f.contacted = true
	f.vassalLoyalty = C.VASSAL_START_LOYALTY
	f.tributeGold = C.VASSAL_START_TRIBUTE
	f["vassalContract"] = C.default_vassal_contract()


static func _pay_reparations(s: Dictionary, payer: String, payee: String) -> int:
	var amount := C.WAR_REPARATIONS_GOLD
	if payer == "player":
		amount = mini(amount, int(s.resources.gold))
		s.resources.gold = int(s.resources.gold) - amount
	else:
		var pf := C.lookup(s.factions, payer)
		pf.treasury = maxi(0, int(pf.treasury) - amount)
	if payee == "player":
		s.resources.gold = int(s.resources.gold) + amount
	else:
		var rf := C.lookup(s.factions, payee)
		if not rf.is_empty():
			rf.treasury = int(rf.treasury) + amount
	return amount


static func _end_war(s: Dictionary, war: Dictionary) -> void:
	var att := side_ids(s, war, "attacker")
	var dfn := side_ids(s, war, "defender") + allies_in(war)
	for h in s.hexes:
		var occ: Variant = h.get("occupierId", null)
		var owner: Variant = h.get("ownerId", null)
		if occ == null:
			continue
		if owner == null or (att.has(str(occ)) and dfn.has(str(owner))) or (dfn.has(str(occ)) and att.has(str(owner))):
			h.occupierId = null
	s.wars = wars(s).filter(func(w): return str(w.get("id", "")) != str(war.get("id", "")))
	for l in s.legions:
		var lh := C.lookup(s.hexes, str(l.hexId))
		var owner_v: Variant = lh.get("ownerId", null)
		if owner_v != null and str(owner_v) != str(l.ownerId) and controller_of(lh) != str(l.ownerId) and str(lh.get("terrain", "")) != "ocean":
			_relocate(s, l)
	var foes_of_player: Array = dfn if str(war.attackerId) == "player" else [str(war.attackerId)] if str(war.defenderId) == "player" else []
	for id in foes_of_player:
		var f := C.lookup(s.factions, id)
		if not f.is_empty():
			f.opinion = mini(int(f.opinion), -15)
	for id in [str(war.defenderId)] + allies_in(war):
		_sign_truce(s, str(war.attackerId), id)
	sync_flags(s)


static func _suppress(s: Dictionary, war: Dictionary) -> void:
	var rebel := C.lookup(s.factions, str(war.attackerId))
	var overlord := str(war.defenderId)
	if rebel.is_empty():
		return
	if bool(rebel.get("isRebel", false)):
		for h in s.hexes:
			if str(h.get("ownerId", "")) == str(rebel.id):
				h.ownerId = overlord
				h.occupierId = null
				if overlord == "player":
					h["control"] = C.CONTROL_START_CONQUERED
					h["unrest"] = 0
		eliminate(s, rebel)
	elif overlord == "player":
		_make_vassal(rebel)


# winner_side: "attacker" 兑现战争目标；"defender" 平叛或索赔
static func apply_outcome(s: Dictionary, war: Dictionary, winner_side: String) -> String:
	var att := str(war.attackerId)
	var dfn := str(war.defenderId)
	var kind := str((war.get("goal", {}) as Dictionary).get("kind", "reparations"))
	var text := ""
	if winner_side == "attacker":
		match kind:
			"conquest":
				var taken: Array = []
				for hid in war.goal.hexIds:
					var h := C.lookup(s.hexes, str(hid))
					if not h.is_empty() and str(h.get("ownerId", "")) == dfn:
						taken.append(str(h.name))
						_transfer_hex(s, h, att)
				text = "%s割让%s予%s" % [name_of(s, dfn), "、".join(taken) if not taken.is_empty() else "（已无可割之地）", name_of(s, att)]
			"vassalize":
				_make_vassal(C.lookup(s.factions, dfn))
				text = "%s向%s俯首称臣" % [name_of(s, dfn), name_of(s, att)]
			"independence":
				var rf := C.lookup(s.factions, att)
				rf.isRebel = false
				rf.isVassalOfPlayer = false
				text = "%s脱离%s，宣告独立" % [name_of(s, att), name_of(s, dfn)]
			_:
				text = "%s向%s赔款 %d 金" % [name_of(s, dfn), name_of(s, att), _pay_reparations(s, dfn, att)]
	else:
		if kind == "independence":
			text = "%s平定%s" % [name_of(s, dfn), name_of(s, att)]
			_suppress(s, war)
			_end_war(s, war)
			if dfn == "player":
				s.reputation = int(s.reputation) + 5
			return text
		text = "%s向%s赔款 %d 金" % [name_of(s, att), name_of(s, dfn), _pay_reparations(s, att, dfn)]
	var winner := att if winner_side == "attacker" else dfn
	if winner == "player":
		s.reputation = int(s.reputation) + 5
	_end_war(s, war)
	return text


# —— 玩家和谈（PEACE_DEAL） ——

static func check_peace(s: Dictionary, fid: String, mode: String) -> Dictionary:
	var war := player_war_with(s, fid)
	if war.is_empty():
		return {"ok": false, "reason": "双方并无战事"}
	if str(war.phase) == "play":
		return {"ok": mode == "concede", "reason": "" if mode == "concede" else "外交博弈中只能退让", "war": war}
	var mine := score_for(s, war, "player")
	match mode:
		"enforce":
			var need := goal_need(war) if str(war.attackerId) == "player" else defender_need(war)
			if mine < need:
				return {"ok": false, "reason": "战争分数不足（%d/%d）" % [mine, need], "war": war}
		"white_peace":
			if str(war.goal.kind) == "independence":
				return {"ok": false, "reason": "独立战争只能平叛或承认独立", "war": war}
			if int(war.months) < C.WAR_WHITE_PEACE_MONTHS and -mine >= 10:
				return {"ok": false, "reason": "对方战局占优，%d 个月前拒绝白和" % C.WAR_WHITE_PEACE_MONTHS, "war": war}
		"concede":
			pass
		_:
			return {"ok": false, "reason": "无效和谈方式", "war": war}
	return {"ok": true, "reason": "", "war": war}


static func make_peace(s: Dictionary, war: Dictionary, mode: String) -> String:
	var mine := "attacker" if str(war.attackerId) == "player" else "defender"
	var theirs := "defender" if mine == "attacker" else "attacker"
	var fid := str(war.defenderId) if mine == "attacker" else str(war.attackerId)
	if str(war.phase) == "play":
		if mine == "attacker":
			_end_war(s, war)
			s.reputation = int(s.reputation) - C.PLAY_BACK_DOWN_REPUTATION
			return "在外交博弈中退让，放弃对%s的宣称（信誉 -%d）" % [name_of(s, fid), C.PLAY_BACK_DOWN_REPUTATION]
		return "向%s让步：" % name_of(s, fid) + apply_outcome(s, war, theirs)
	match mode:
		"enforce":
			return "与%s议和，兑现战争目标：" % name_of(s, fid) + apply_outcome(s, war, mine)
		"white_peace":
			_end_war(s, war)
			return "与%s议和，白和停战" % name_of(s, fid)
	return "向%s认输议和：" % name_of(s, fid) + apply_outcome(s, war, theirs)


# —— 月度结算 ——

static func _npc_concedes(s: Dictionary, war: Dictionary, roll_fn: Callable) -> bool:
	var dfn := C.lookup(s.factions, str(war.defenderId))
	if dfn.is_empty() or bool(dfn.get("isRebel", false)) or str(dfn.personality) in ["expansionist", "zealot"]:
		return false
	var att_power := 0
	for id in side_ids(s, war, "attacker"):
		att_power += power_of(s, id)
	var def_power := 0
	for id in side_ids(s, war, "defender"):
		def_power += power_of(s, id)
	return att_power >= def_power * C.NPC_CONCEDE_POWER_RATIO and roll_fn.call() < 0.6


static func _npc_peace(s: Dictionary, war: Dictionary) -> String:
	var att := str(war.attackerId)
	var dfn := str(war.defenderId)
	var sc := int(war.score)
	var kind := str(war.goal.kind)
	if att != "player" and sc >= goal_need(war):
		return apply_outcome(s, war, "attacker")
	if dfn != "player" and -sc >= defender_need(war) and int(war.months) >= 3:
		return apply_outcome(s, war, "defender")
	if att != "player" and int(war.months) >= C.WAR_EXHAUSTION_MONTHS:
		if kind == "independence" and sc >= 0:
			return apply_outcome(s, war, "attacker")
		if dfn != "player" or kind != "independence":
			_end_war(s, war)
			return "%s与%s久战无果，白和停战" % [name_of(s, att), name_of(s, dfn)]
	return ""


# —— 停战协定（只约束电脑国家的主动宣战，不限制玩家发难与独立战争） ——

static func _party_alive(s: Dictionary, id: String) -> bool:
	return id == "player" or bool(C.lookup(s.factions, id).get("alive", false))


# 战争或外交博弈结束后，记在仍存续的电脑国家名下：truces = {对方 id: 到期回合}
static func _sign_truce(s: Dictionary, a: String, b: String) -> void:
	if not _party_alive(s, a) or not _party_alive(s, b):
		return
	for pair in [[a, b], [b, a]]:
		var f := C.lookup(s.factions, pair[0])
		if f.is_empty():
			continue
		if not (f.get("truces") is Dictionary):
			f["truces"] = {}
		f.truces[pair[1]] = int(s.turn) + (int(D.tolerance(s).truce) if pair[1] == "player" else C.NPC_TRUCE_MONTHS)


static func _truce_until(f: Dictionary, other: String) -> int:
	var book: Variant = f.get("truces", null)
	return int((book as Dictionary).get(other, 0)) if book is Dictionary else 0


# 两国停战剩余月数，任一方有记录即算
static func truce_left(s: Dictionary, a: String, b: String) -> int:
	return maxi(0, maxi(_truce_until(C.lookup(s.factions, a), b), _truce_until(C.lookup(s.factions, b), a)) - int(s.turn))


static func _purge_truces(s: Dictionary) -> void:
	for f in s.factions:
		if not f.has("truces"):
			continue
		var kept := {}
		if bool(f.alive) and f.truces is Dictionary:
			for id in f.truces:
				if int(f.truces[id]) > int(s.turn) and _party_alive(s, str(id)):
					kept[id] = int(f.truces[id])
		if kept.is_empty():
			f.erase("truces")
		else:
			f["truces"] = kept


# —— 电脑国家宣战与边境局势 ——

# 一次遍历得出各方陆地边界：{势力: {"hexes": 接壤外邦的己方地块数, "with": {邻国: true}}}，游匪与行商不算外邦
static func owner_borders(s: Dictionary, index: Dictionary) -> Dictionary:
	var owners := {}
	for h in s.hexes:
		var o := str(h.ownerId) if h.get("ownerId", null) != null else ""
		if not o.is_empty() and o != "raiders" and not o.begins_with("caravan-") and str(h.get("terrain", "")) != "ocean":
			owners[str(h.id)] = o
	var out := {}
	for id in owners:
		var mine: String = owners[id]
		var foreign := false
		for nb_id in H.get_neighbor_ids(int(index[id].q), int(index[id].r)):
			var o: String = owners.get(nb_id, mine)
			if o == mine:
				continue
			if not out.has(mine):
				out[mine] = {"hexes": 0, "with": {}}
			out[mine]["with"][o] = true
			foreign = true
		if foreign:
			out[mine].hexes += 1
	return out


# 该国此刻不能向目标索地的原因，可以则为空串。宣战与边境预警共用，两处判断始终一致
static func claim_block(s: Dictionary, f: Dictionary, tid: String) -> String:
	var fid := str(f.id)
	if float(C.NPC_WAR_CHANCE.get(str(f.personality), 0.0)) <= 0.0 or bool(f.get("isRebel", false)):
		return "无意对外用兵"
	if tid == "player":
		if bool(f.get("hasAlliance", false)):
			return "同盟尚在"
		if int(f.get("nonAggressionMonths", 0)) > 0:
			return "互不侵犯条约尚在"
		if bool(f.get("hasTradePact", false)):
			return "通商条约维系着和平"
		if int(s.turn) < C.NPC_WAR_ON_PLAYER_START_TURN:
			return "尚在观望我方虚实"
		if int(f.opinion) > int(D.tolerance(s).claimOpinion):
			return "关系紧张，尚未破裂"
	else:
		var tf := C.lookup(s.factions, tid)
		if tf.is_empty() or not bool(tf.alive) or bool(tf.isVassalOfPlayer):
			return "不可索地"
		if pact_left(s, fid, tid) > 0:
			return "防御同盟尚在"
	var truce := truce_left(s, fid, tid)
	if truce > 0:
		return "停战尚余 %d 个月" % truce
	if is_busy(s, fid):
		return "正忙于别处战事"
	# 同一时间最多一方主动向玩家发难
	if tid == "player" and wars(s).any(func(w): return str(w.get("defenderId", "")) == "player"):
		return "暂观他人与我方交锋"
	if float(f.powerRating) < guard_power(s, tid, fid) * float(C.NPC_WAR_POWER_RATIO.get(str(f.personality), 1.2)):
		return "兵力不占优，不敢妄动"
	if int(f.get("influence", 0)) < claim_cost(f, "conquest", 1):
		return "影响力不足，仍在筹备"
	return ""


static func _npc_declare(s: Dictionary, roll_fn: Callable, urgent: Array, news: Array, borders := {}) -> void:
	if int(s.turn) < C.NPC_WAR_START_TURN:
		return
	var index := TR.hex_index(s)
	if borders.is_empty():
		borders = owner_borders(s, index)
	for f in s.factions:
		var fid := str(f.id)
		if not bool(f.alive) or bool(f.isVassalOfPlayer) or bool(f.get("isRebel", false)) or is_busy(s, fid):
			continue
		var chance := float(C.NPC_WAR_CHANCE.get(str(f.personality), 0.0))
		if chance <= 0.0:
			continue
		var border: Dictionary = borders.get(fid, {"hexes": 0, "with": {}})
		chance += minf(C.NPC_WAR_CHANCE_BORDER_MAX, int(border.hexes) * C.NPC_WAR_CHANCE_PER_BORDER)
		var plan := TR.plan_of(f)
		chance *= float(C.NPC_WAR_GOAL_MULT.get(plan.get("goal", ""), 1.0)) * float(D.expansion(s).war)
		if roll_fn.call() >= chance:
			continue
		# 近海只能向有航路可达的电脑国家索地，与陆地接壤使用相同的外交、强弱与影响力检查。
		var coasts := preload("npc_navy.gd").conquest_coasts(s, f, index)
		var rivals: Dictionary = border["with"].merged(coasts)
		var targets: Array = rivals.keys().filter(func(tid): return claim_block(s, f, tid).is_empty()).map(func(tid): return [-1.0 if tid == plan.get("target", "") and plan.goal == "conquer" else guard_power(s, tid, fid), tid])
		targets.sort()
		for t in targets:
			var target: String = t[1]
			var hexes := conquest_candidates(s, fid, target, index)
			if hexes.is_empty(): hexes = coasts.get(target, [])
			var n := mini(hexes.size(), 3 if float(f.powerRating) >= guard_power(s, target, fid) * C.NPC_WAR_GREED_RATIO else 2)
			while n > 0 and int(f.get("influence", 0)) < claim_cost(f, "conquest", n):
				n -= 1
			if n <= 0:
				continue
			f.influence = int(f.influence) - claim_cost(f, "conquest", n)
			var w := start_war(s, fid, target, {"kind": "conquest", "hexIds": hexes.slice(0, n)}, C.PLAY_MONTHS_NPC_VS_PLAYER if target == "player" else C.PLAY_MONTHS_NPC)
			var txt := "%s对%s提出领土要求（%s），外交博弈 %d 个月后开战" % [str(f.name), name_of(s, target), goal_text(s, w).trim_prefix("割让"), int(w.monthsLeft)]
			if w.has("allies"):
				txt += "；%s将援助守方" % "、".join(w.allies.map(func(id): return name_of(s, id)))
			if target == "player":
				urgent.append(txt + "，可在外交页让步")
			else:
				news.append(txt)
			break


static func _friction_due(s: Dictionary, f: Dictionary) -> bool:
	return int(s.turn) % C.NPC_BORDER_FRICTION_EVERY == 0 and bool(f.alive) and str(f.personality) in ["expansionist", "zealot"] \
		and not bool(f.get("hasTradePact", false)) and not bool(f.get("hasAlliance", false)) and not bool(f.isVassalOfPlayer) \
		and int(f.get("nonAggressionMonths", 0)) <= 0 and int(f.opinion) > int(D.tolerance(s).floor)


static func _rubbed(s: Dictionary, f: Dictionary) -> int:
	return maxi(int(D.tolerance(s).floor), int(f.opinion) - int(D.tolerance(s).friction))


# 边境摩擦：好战邻国与玩家的关系缓慢恶化
static func step_border_friction(s: Dictionary, borders := {}) -> void:
	if int(s.turn) % C.NPC_BORDER_FRICTION_EVERY != 0:
		return
	if borders.is_empty():
		borders = owner_borders(s, TR.hex_index(s))
	var near: Dictionary = borders.get("player", {}).get("with", {})
	for f in s.factions:
		if near.has(str(f.id)) and _friction_due(s, f):
			f.opinion = _rubbed(s, f)
			update_relation(f)


# 边境局势（只读，供界面使用）。danger 按下次月结时的状态推算，与 _npc_declare 同一套条件；未探明的国家不列出
static func border_threats(s: Dictionary) -> Array:
	var index := TR.hex_index(s)
	var near: Dictionary = owner_borders(s, index).get("player", {}).get("with", {})
	var mine := power_of(s, "player")
	var out: Array = []
	for f in s.get("factions", []):
		var fid := str(f.id)
		if not bool(f.get("alive", false)) or bool(f.get("isVassalOfPlayer", false)):
			continue
		var war := player_war_with(s, fid)
		var level := ""
		var reason := ""
		if not war.is_empty():
			level = "war"
			reason = "正在交战"
			if str(war.get("phase", "")) == "play":
				reason = ("索要我方领土，%d 个月后开战" if str(war.attackerId) == fid else "外交博弈中，%d 个月后开战") % int(war.monthsLeft)
		elif near.has(fid) and bool(f.get("discovered", true)):
			# 月结先发影响力、减互不侵犯月数、算边境摩擦，之后才轮到宣战
			var next: Dictionary = f.duplicate()
			next["influence"] = mini(C.NPC_INFLUENCE_CAP, int(f.get("influence", 10)) + TR.npc_influence_income(s, f))
			next["nonAggressionMonths"] = maxi(0, int(f.get("nonAggressionMonths", 0)) - 1)
			if _friction_due(s, next):
				next.opinion = _rubbed(s, f)
			reason = claim_block(s, next, "player")
			if reason.is_empty() and conquest_candidates(s, fid, "player", index).is_empty():
				reason = "边境暂无可索之地"
			if reason.is_empty():
				level = "danger"
				reason = "关系恶劣，且自认兵力足以一战，随时可能索地"
			elif str(f.personality) in ["expansionist", "zealot"] and int(f.opinion) < 0:
				level = "watch"
		if not level.is_empty():
			out.append({"factionId": fid, "name": str(f.name), "level": level, "reason": reason, "power": power_of(s, fid), "playerPower": mine})
	var rank := {"war": 0, "danger": 1, "watch": 2}
	out.sort_custom(func(a, b): return rank[a.level] < rank[b.level] or (a.level == b.level and a.factionId < b.factionId))
	return out


# 返回 {"urgent": [...], "news": [...]}
static func step_wars_month(s: Dictionary, roll_fn: Callable) -> Dictionary:
	var urgent: Array = []
	var news: Array = []
	s.claims = claims(s).filter(func(c): return bool(C.lookup(s.factions, str(c.factionId)).get("alive", false)))
	for c in s.claims:
		if int(c.monthsLeft) > 0:
			c.monthsLeft = int(c.monthsLeft) - 1
			if int(c.monthsLeft) == 0:
				urgent.append("对%s的宣称已就绪，可发动外交博弈" % name_of(s, str(c.factionId)))
	for war in wars(s).duplicate():
		var alive := true
		for id in [str(war.attackerId), str(war.defenderId)]:
			if id != "player" and not bool(C.lookup(s.factions, id).get("alive", false)):
				alive = false
		if not alive:
			_end_war(s, war)
			continue
		var involves_player := str(war.attackerId) == "player" or str(war.defenderId) == "player"
		var out: Array = urgent if involves_player else news
		if str(war.phase) == "play":
			war.monthsLeft = int(war.monthsLeft) - 1
			if int(war.monthsLeft) > 0:
				continue
			if str(war.defenderId) != "player" and _npc_concedes(s, war, roll_fn):
				out.append("外交博弈中%s退让：" % name_of(s, str(war.defenderId)) + apply_outcome(s, war, "attacker"))
				continue
			war.phase = "war"
			sync_flags(s)
			out.append("外交博弈破裂，%s向%s开战（目标：%s）" % [name_of(s, str(war.attackerId)), name_of(s, str(war.defenderId)), goal_text(s, war)])
			continue
		war.months = int(war.months) + 1
		war.score = war_score(s, war)
		var note := _npc_peace(s, war)
		if not note.is_empty():
			out.append(note)
	_purge_truces(s)
	var borders := owner_borders(s, TR.hex_index(s))
	step_border_friction(s, borders)
	_npc_declare(s, roll_fn, urgent, news, borders)
	sync_flags(s)
	return {"urgent": urgent, "news": news}


# —— 附庸 ——

static func vassal_contract_of(f: Dictionary) -> Dictionary:
	return C.sanitize_vassal_contract(f.get("vassalContract", null))


static func vassal_contract_summary(f: Dictionary) -> Dictionary:
	var contract := vassal_contract_of(f)
	var gold_def: Dictionary = C.VASSAL_GOLD_TRIBUTE_RATES.get(str(contract.goldTribute), C.VASSAL_GOLD_TRIBUTE_RATES.normal)
	var res_def: Dictionary = C.VASSAL_TRIBUTE_RATES.get(str(contract.resourceTribute), C.VASSAL_TRIBUTE_RATES.none)
	var mil_def: Dictionary = C.VASSAL_MILITARY_OBLIGATIONS.get(str(contract.militaryObligation), C.VASSAL_MILITARY_OBLIGATIONS.standard)
	var auto_def: Dictionary = C.VASSAL_AUTONOMY_LEVELS.get(str(contract.autonomy), C.VASSAL_AUTONOMY_LEVELS.standard)
	var loyalty_delta := int(gold_def.loyaltyDelta) + int(res_def.loyaltyDelta) + int(mil_def.loyaltyDelta) + int(auto_def.loyaltyDelta)
	var opinion_delta := int(auto_def.opinionDelta)
	var strictness := int(gold_def.strictness) + int(res_def.strictness) + int(mil_def.strictness) + int(auto_def.strictness)
	var stance := "均衡"
	if strictness <= -2:
		stance = "宽松怀柔"
	elif strictness == -1:
		stance = "温和"
	elif strictness <= 3 and strictness > 0:
		stance = "严厉"
	elif strictness >= 4:
		stance = "苛酷高压"
	return {
		"contract": contract,
		"goldDef": gold_def,
		"resDef": res_def,
		"milDef": mil_def,
		"autoDef": auto_def,
		"goldMult": float(gold_def.mult),
		"loyaltyDelta": loyalty_delta,
		"opinionDelta": opinion_delta,
		"strictness": strictness,
		"stanceLabel": stance,
	}


static func vassal_monthly_loyalty_delta(s: Dictionary, f: Dictionary) -> Dictionary:
	var mine := power_of(s, "player")
	var power_d := 0
	if mine >= int(f.powerRating) * C.VASSAL_DEMAND_POWER_RATIO:
		power_d = 1
	elif mine < int(f.powerRating):
		power_d = -1
	var opinion_d := 0
	if int(f.opinion) < 0:
		opinion_d = -1
	elif int(f.opinion) >= 40:
		opinion_d = 1
	var csum := vassal_contract_summary(f)
	var contract_d := int(csum.loyaltyDelta)
	var decree_d := -2 if str((s.get("empire", {}) as Dictionary).get("activeDecree", "")) == "vassal_levy" else 0
	var tax_pol: Variant = s.get("taxPolicy", {})
	var tax_lv := str((tax_pol as Dictionary).get("level", "normal")) if tax_pol is Dictionary else "normal"
	var tax_d := -1 if tax_lv == "extortion" else 0
	return {
		"power": power_d,
		"opinion": opinion_d,
		"contract": contract_d,
		"decree": decree_d,
		"tax": tax_d,
		"total": power_d + opinion_d + contract_d + decree_d + tax_d,
	}


static func start_independence(s: Dictionary, f: Dictionary, overlord: String) -> Dictionary:
	f.isVassalOfPlayer = false
	f.hasAlliance = false
	f.hasTradePact = false
	f.hasScoutTransit = false
	f.nonAggressionMonths = 0
	f.discovered = true
	f.tributeGold = 0
	f["vassalContract"] = C.default_vassal_contract()
	return start_war(s, str(f.id), overlord, {"kind": "independence", "hexIds": []}, 0)


static func step_vassals_month(s: Dictionary) -> Array:
	var notes: Array = []
	var mine := power_of(s, "player")
	for f in s.factions:
		if not bool(f.alive) or not bool(f.isVassalOfPlayer):
			continue
		var d := 0
		if mine >= int(f.powerRating) * C.VASSAL_DEMAND_POWER_RATIO:
			d += 1
		elif mine < int(f.powerRating):
			d -= 1
		if int(f.opinion) < 0:
			d -= 1
		elif int(f.opinion) >= 40:
			d += 1
		var csum := vassal_contract_summary(f)
		d += int(csum.loyaltyDelta)
		if int(csum.opinionDelta) != 0:
			f.opinion = clampi(int(f.opinion) + int(csum.opinionDelta), -100, 100)
		f.vassalLoyalty = clampi(int(f.vassalLoyalty) + d, 0, 100)
		if int(f.vassalLoyalty) <= 0:
			start_independence(s, f, "player")
			notes.append("%s拒绝纳贡，举兵发动独立战争" % str(f.name))
	return notes


# —— 民怨与叛乱 ——

static func rebels_alive(s: Dictionary) -> int:
	return s.factions.filter(func(f): return bool(f.alive) and bool(f.get("isRebel", false))).size()


static func unrest_delta(s: Dictionary, h: Dictionary, over_capacity: bool) -> int:
	var c := TR.control_of(h)
	var d := 0
	if c < C.CONTROL_LOW:
		d += ceili(float(C.CONTROL_LOW - c) / 5.0)
	if over_capacity:
		d += 2
	if int(s.population.order) < 40:
		d += 1
	if c >= C.CONTROL_MIN_FOR_DISTRICT:
		d -= 4
	d += TR.Tech.bonus(s, "unrest")
	for l in s.legions:
		if not l.has("fleetId") and str(l.ownerId) == "player" and str(l.hexId) == str(h.id) and int(l.size) > 0:
			d -= 3
			break
	return d


static func spawn_rebels(s: Dictionary, overlord: String, hex_ids: Array) -> Dictionary:
	var seed_h := C.lookup(s.hexes, str(hex_ids[0]))
	# 去掉「铁矿」「农庄」等节点后缀，叛军以地名本身为号。
	var region := str(seed_h.name).trim_suffix(str(H.NODE_PLACE_SUFFIX.get(str(seed_h.get("nodeType", "")), "")))
	var fid := "rebel-%d-%d" % [int(s.turn), s.factions.size()]
	var race := str(s.race) if overlord == "player" else str(C.lookup(s.factions, overlord).get("race", "human"))
	var suffix: String = ["义民同盟", "自由邦", "独立军", "起义领"][s.factions.size() % 4]
	var f := {"id": fid, "name": region + suffix, "shortName": region, "color": C.REBEL_COLORS[s.factions.size() % C.REBEL_COLORS.size()],
		"race": race, "tier": "lord", "leaderName": region + "义军首领", "personality": "defensive", "capitalHexId": str(hex_ids[0]),
		"alive": true, "opinion": -50, "atWarWithPlayer": false, "hasTradePact": false, "hasAlliance": false, "isVassalOfPlayer": false,
		"discovered": true, "contacted": true, "hasScoutTransit": false, "nonAggressionMonths": 0,
		"vassalLoyalty": 0, "tributeGold": 0, "vassalContract": C.default_vassal_contract(), "treasury": 60, "powerRating": 0, "lastMoveNote": "揭竿而起",
		"influence": 0, "tech": {"known": (Tech.known(s) if overlord == "player" else C.lookup(s.factions, overlord).get("tech", {}).get("known", [])).duplicate(), "current": "", "progress": {}, "carry": 0},
		"isRebel": true, "rebelOf": overlord, "relation": "hostile"}
	for hid in hex_ids:
		var h := C.lookup(s.hexes, str(hid))
		h.ownerId = fid
		h.occupierId = null
		h.districtId = null
		h.erase("unrest")
		for l in s.legions:
			if str(l.hexId) == str(hid) and str(l.ownerId) != fid:
				_relocate(s, l)
	var n := hex_ids.size()
	var army: Dictionary = M.new_legion("army-" + fid, region + "义军", fid, str(hex_ids[0]), {"light_infantry": 10 + 6 * n, "archer": 4 * n})
	army.merge(M.recalculate_legion(army, s), true)
	f.powerRating = int(army.size)
	s.factions.append(f)
	s.legions.append(army)
	start_war(s, fid, overlord, {"kind": "independence", "hexIds": hex_ids.duplicate()}, 0)
	return f


static func _cluster(s: Dictionary, index: Dictionary, seed_id: String, owner: String, ok: Callable) -> Array:
	var out: Array = [seed_id]
	var i := 0
	while i < out.size() and out.size() < C.REBEL_CLUSTER_MAX:
		var h: Dictionary = index[out[i]]
		i += 1
		for nb_id in H.get_neighbor_ids(int(h.q), int(h.r)):
			var nb: Dictionary = index.get(nb_id, {})
			if out.size() >= C.REBEL_CLUSTER_MAX:
				break
			if not nb.is_empty() and not out.has(nb_id) and str(nb.get("ownerId", "")) == owner and ok.call(nb):
				out.append(nb_id)
	return out


static func _no_player_legion(s: Dictionary, hex_id: String) -> bool:
	for l in s.legions:
		if not l.has("fleetId") and str(l.ownerId) == "player" and str(l.hexId) == hex_id and int(l.size) > 0:
			return false
	return true


static func step_unrest_month(s: Dictionary, roll_fn: Callable) -> Array:
	var notes: Array = []
	var over := int(TR.empire_capacity(s).over) > 0
	var index := TR.hex_index(s)
	var cap := capital_of(s, "player")
	var seed_id := ""
	for h in s.hexes:
		if str(h.get("ownerId", "")) != "player" or str(h.get("terrain", "")) == "ocean":
			continue
		if h.get("districtId", null) != null or str(h.id) == cap:
			h.erase("unrest")
			continue
		h["unrest"] = clampi(int(h.get("unrest", 0)) + unrest_delta(s, h, over), 0, C.UNREST_OUTBREAK)
		if seed_id.is_empty() and int(h.unrest) >= C.UNREST_OUTBREAK and h.get("occupierId", null) == null and _no_player_legion(s, str(h.id)):
			seed_id = str(h.id)
	if not seed_id.is_empty() and rebels_alive(s) < C.REBEL_MAX:
		var ids := _cluster(s, index, seed_id, "player", func(nb): return nb.get("districtId", null) == null and str(nb.id) != cap and nb.get("occupierId", null) == null and int(nb.get("unrest", 0)) >= C.UNREST_CLUSTER and _no_player_legion(s, str(nb.id)))
		var rf := spawn_rebels(s, "player", ids)
		notes.append("%s等 %d 地民变，%s揭竿而起，发动独立战争" % [str(C.lookup(s.hexes, seed_id).name), ids.size(), str(rf.name)])
	# NPC 疆域过度膨胀同样会爆发叛乱
	for f in s.factions.duplicate():
		if not bool(f.alive) or bool(f.get("isRebel", false)) or bool(f.isVassalOfPlayer) or rebels_alive(s) >= C.REBEL_MAX:
			continue
		var cap_n := TR.npc_capacity(s, f)
		if TR.owned_land_count(s, str(f.id)) <= cap_n * C.NPC_REBEL_OVERCAP or roll_fn.call() >= C.NPC_REBEL_CHANCE:
			continue
		var fcap := C.lookup(s.hexes, str(f.capitalHexId))
		var far := ""
		var far_d := -1
		for h in s.hexes:
			if str(h.get("ownerId", "")) != str(f.id) or str(h.id) == str(f.capitalHexId) or h.get("occupierId", null) != null:
				continue
			var dist := H.hex_distance(h, fcap)
			if dist > far_d or (dist == far_d and str(h.id) < far):
				far = str(h.id)
				far_d = dist
		if far.is_empty():
			continue
		var ids2 := _cluster(s, index, far, str(f.id), func(nb): return str(nb.id) != str(f.capitalHexId) and nb.get("occupierId", null) == null)
		ids2 = ids2.slice(0, 3)
		var rf2 := spawn_rebels(s, str(f.id), ids2)
		notes.append("%s疆域膨胀失控，%s举兵独立" % [str(f.name), str(rf2.name)])
	return notes


static func pacify_unrest(s: Dictionary, hex_id: String) -> Dictionary:
	var h := C.lookup(s.hexes, hex_id)
	if h.is_empty() or str(h.get("ownerId", "")) != "player":
		return {"ok": false, "reason": "须选择我方地块"}
	if int(h.get("unrest", 0)) <= 0:
		return {"ok": false, "reason": "此地并无民怨"}
	if int(s.resources.gold) < C.PACIFY_UNREST_GOLD or int(s.get("influence", 0)) < C.PACIFY_UNREST_INFLUENCE:
		return {"ok": false, "reason": "需 %d 金与 %d 影响力" % [C.PACIFY_UNREST_GOLD, C.PACIFY_UNREST_INFLUENCE]}
	s.resources.gold = int(s.resources.gold) - C.PACIFY_UNREST_GOLD
	s.influence = int(s.influence) - C.PACIFY_UNREST_INFLUENCE
	var index := TR.hex_index(s)
	var touched := 0
	for hid in [str(h.id)] + H.get_neighbor_ids(int(h.q), int(h.r)):
		var t: Dictionary = index.get(hid, {})
		if not t.is_empty() and str(t.get("ownerId", "")) == "player" and int(t.get("unrest", 0)) > 0:
			t.unrest = maxi(0, int(t.unrest) - C.PACIFY_UNREST_AMOUNT)
			touched += 1
	return {"ok": true, "reason": "", "text": "赈济安抚%s一带（%d 地民怨 -%d）" % [str(h.name), touched, C.PACIFY_UNREST_AMOUNT]}
