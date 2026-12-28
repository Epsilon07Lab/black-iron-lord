class_name NpcBrain
extends RefCounted

# 电脑国家的决策：评估局势，定下方略（扩张、征服、戒备、休养）与对手，再据此结盟、筑防、兴业、遣使。
# 只决定“想做什么”；占地、宣战、行军仍由 territory / war / factions 按 f.plan 执行。
# 方略评估不用随机数，只有遣使时机经 roll_fn，保持确定性

const C = preload("constants.gd")
const H = preload("hex_map.gd")
const TR = preload("territory.gd")
const W = preload("war.gd")
const NavalAI = preload("npc_navy.gd")
const D = preload("game_difficulty.gd")

const WARLIKE := ["expansionist", "zealot"]
const OFFER_LABELS := {"trade": "签订通商协定", "non_aggression": "缔结互不侵犯条约", "alliance": "缔结同盟"}


# 月初决策，返回可公开的要闻
static func step_month(s: Dictionary, roll_fn: Callable) -> Array:
	var news: Array = []
	var index := TR.hex_index(s)
	var ctx := {"index": index, "borders": W.owner_borders(s, index), "lands": TR.owned_counts(s), "hegemon": hegemon(s),
		"empires": s.factions.filter(func(f): return bool(f.alive) and str(f.tier) == "empire").size()}
	W.purge_pacts(s)
	for i in s.factions.size():
		var f: Dictionary = s.factions[i]
		if not _acts(f):
			f.erase("plan")
			continue
		var due: bool = (int(s.turn) + i) % C.NPC_PLAN_EVERY == 0
		if due or _stale(s, f):
			f["plan"] = _assess(s, f, ctx)
		if not _feared(f).is_empty():
			var pact := _seek_pact(s, f, ctx)
			if not pact.is_empty():
				news.append(pact)
		_spend(s, f, ctx)
	if not s.get("observer", false):
		_step_offers(s, ctx, roll_fn)
	return news


# 需要拉拢盟友来防备的对象
static func _feared(f: Dictionary) -> String:
	var plan := TR.plan_of(f)
	return str(plan.target) if plan.get("goal", "") == "defend" else str(plan.get("threat", ""))


static func _acts(f: Dictionary) -> bool:
	return bool(f.alive) and not bool(f.isVassalOfPlayer) and not bool(f.get("isRebel", false))


static func _stale(s: Dictionary, f: Dictionary) -> bool:
	var plan := TR.plan_of(f)
	if plan.is_empty():
		return true
	var target := str(plan.target)
	if W.is_busy(s, str(f.id)):
		return target != _war_foe(s, str(f.id))
	if target.is_empty():
		return false
	if target != "player" and not bool(C.lookup(s.factions, target).get("alive", false)):
		return true
	return plan.goal == "conquer" and W.truce_left(s, str(f.id), target) > 0


static func _war_foe(s: Dictionary, fid: String) -> String:
	for w in W.wars(s):
		var side := W.side_of(s, w, fid)
		if not side.is_empty():
			return str(w.defenderId if side == "attacker" else w.attackerId)
	return ""


# 一家独大的势力（可能是玩家），没有则为空串
static func hegemon(s: Dictionary) -> String:
	var lands := TR.owned_counts(s)
	var total := 0.0
	var best := 0.0
	var top := ""
	var ids: Array = s.factions.filter(func(f): return _acts(f)).map(func(f): return str(f.id))
	if not s.get("observer", false):
		ids.append("player")
	for id in ids:
		var weight := float(W.power_of(s, id) + int(lands.get(id, 0)) * C.NPC_HEGEMON_LAND_WEIGHT)
		total += weight
		if weight > best:
			best = weight
			top = id
	return top if ids.size() > 2 and best >= C.NPC_HEGEMON_RATIO * (total - best) / (ids.size() - 1) else ""


# —— 方略 ——

static func _assess(s: Dictionary, f: Dictionary, ctx: Dictionary) -> Dictionary:
	var fid := str(f.id)
	var plan := {"goal": "develop", "target": "", "since": int(s.turn)}
	if W.is_busy(s, fid):
		var foe := _war_foe(s, fid)
		var leading: bool = W.wars(s).any(func(w): return str(w.attackerId) == fid)
		return plan.merged({"goal": "conquer" if leading else "defend", "target": foe}, true)
	var taste: Dictionary = C.NPC_GOAL_TASTE.get(str(f.personality), C.NPC_GOAL_TASTE.diplomatic)
	var drive := float(D.expansion(s).drive)
	var last := TR.plan_of(f)
	var open_land := _has_open_land(s, fid, ctx.index) or not TR.overseas_site(s, f, ctx.index).is_empty()
	# 国力已到本阶位上限时，休养不再有意义
	var growth := C.NPC_DEVELOP_BASE + clampf(int(f.treasury) / 30.0, 0.0, 15.0) if int(f.get("development", 0)) < development_cap(f) else 12.0
	var options: Array = [["develop", "", growth * float(taste.develop)]]
	var cap := TR.npc_capacity(s, f)
	var room := cap - int(ctx.lands.get(fid, 0))
	if room > 0 and open_land:
		options.append(["expand", "", (30.0 + 30.0 * room / cap) * float(taste.expand) * drive])
	var prey := _best_prey(s, f, ctx)
	if not prey.is_empty():
		options.append(["conquer", prey[0], (float(prey[1]) + (0.0 if open_land and room > 0 else 15.0)) * float(taste.conquer) * drive])
	var threat := _worst_threat(s, f, ctx)
	if not threat.is_empty():
		options.append(["defend", threat[0], float(threat[1]) * float(taste.defend)])
	var best := -1.0
	for o in options:
		# 略偏向沿用旧方略，免得来回摇摆
		var score: float = o[2] + (8.0 if last.get("goal", "") == o[0] and last.get("target", "") == o[1] else 0.0)
		if score > best:
			best = score
			plan.goal = o[0]
			plan.target = o[1]
	# 即便方略另有所图，也记下最大的威胁，供结盟参考
	if not threat.is_empty() and float(threat[1]) >= C.NPC_THREAT_ALERT and threat[0] != plan.target:
		plan["threat"] = threat[0]
	if last.get("goal", "") == plan.goal and last.get("target", "") == plan.target:
		plan.since = int(last.get("since", s.turn))
	return plan


static func _has_open_land(s: Dictionary, fid: String, index: Dictionary) -> bool:
	for h in s.hexes:
		if str(h.ownerId) != fid:
			continue
		for nid in H.get_neighbor_ids(int(h.q), int(h.r)):
			var nb: Dictionary = index.get(nid, {})
			if not nb.is_empty() and nb.ownerId == null and str(nb.terrain) != "ocean":
				return true
	return false


# 最值得下手的邻国或近海对手 [id, 分数]。影响力可以慢慢攒，其余条件与宣战相同。
static func _best_prey(s: Dictionary, f: Dictionary, ctx: Dictionary) -> Array:
	var rich := f.duplicate()
	rich["influence"] = C.NPC_INFLUENCE_CAP
	var best: Array = []
	var coasts := NavalAI.conquest_coasts(s, f, ctx.index)
	var targets: Array = ctx.borders.get(str(f.id), {}).get("with", {}).merged(coasts).keys()
	targets.sort()
	for tid in targets:
		if not W.claim_block(s, rich, tid).is_empty() or (not coasts.has(tid) and W.conquest_candidates(s, str(f.id), tid, ctx.index).is_empty()):
			continue
		var score := 45.0 * clampf(float(f.powerRating) / maxf(1.0, W.guard_power(s, tid, str(f.id))), 0.5, 2.0)
		if tid == ctx.hegemon:
			score += 8.0
		if best.is_empty() or score > best[1]:
			best = [tid, score]
	return best


# 最大的威胁 [id, 分数]：看兵力、性格，以及对方是否正图谋自己
static func _worst_threat(s: Dictionary, f: Dictionary, ctx: Dictionary) -> Array:
	var fid := str(f.id)
	var near := _neighbours(f, ctx)
	var ids := near.duplicate()
	if not str(ctx.hegemon).is_empty() and ctx.hegemon != fid and not ids.has(ctx.hegemon):
		ids.append(ctx.hegemon)
	var best: Array = []
	for tid in ids:
		if W.pact_left(s, fid, tid) > 0:
			continue
		var score := 40.0 * clampf(float(W.power_of(s, tid)) / maxf(1.0, float(f.powerRating)), 0.0, 2.0)
		if tid == "player":
			if bool(f.hasAlliance) or int(f.nonAggressionMonths) > 0:
				continue
			score *= 0.2 if int(f.opinion) >= 20 else float(D.tolerance(s).suspicion)
			if W.claims(s).any(func(c): return str(c.factionId) == fid):
				score += 40.0
		else:
			var t := C.lookup(s.factions, tid)
			score *= 1.0 if str(t.get("personality", "")) in WARLIKE else 0.35
			var intent := TR.plan_of(t)
			if intent.get("goal", "") == "conquer" and intent.get("target", "") == fid:
				score += 30.0
		if tid == ctx.hegemon:
			score += 20.0
		if not near.has(tid):
			score *= 0.4
		if W.truce_left(s, fid, tid) > 0:
			score *= 0.4
		if best.is_empty() or score > best[1]:
			best = [tid, score]
	return best


# 接壤各方，按 id 排序保证次序稳定
static func _neighbours(f: Dictionary, ctx: Dictionary) -> Array:
	var ids: Array = ctx.borders.get(str(f.id), {}).get("with", {}).keys()
	ids.sort()
	return ids


# —— 防御同盟 ——

static func _seek_pact(s: Dictionary, f: Dictionary, ctx: Dictionary) -> String:
	var foe := _feared(f)
	if int(s.turn) < C.NPC_WAR_START_TURN or foe.is_empty() or W.pacts_of(s, f).size() >= C.NPC_PACT_MAX or W.is_busy(s, str(f.id)):
		return ""
	if foe == "player" and not bool(D.tolerance(s).coalition):
		return ""
	var pick := {}
	var best := C.NPC_PACT_MIN_SCORE - 1
	for g in s.factions:
		var score := _pact_score(s, f, g, foe, ctx)
		if score > best:
			best = score
			pick = g
	if pick.is_empty():
		return ""
	W.sign_pact(s, f, pick)
	return "%s与%s缔结防御同盟，共御%s" % [str(f.name), str(pick.name), W.name_of(s, foe)]


static func _pact_score(s: Dictionary, f: Dictionary, g: Dictionary, foe: String, ctx: Dictionary) -> int:
	var fid := str(f.id)
	var gid := str(g.id)
	if gid == fid or gid == foe or not _acts(g) or W.is_busy(s, gid) or W.pacts_of(s, g).size() >= C.NPC_PACT_MAX:
		return -1
	if W.pact_left(s, fid, gid) > 0 or W.pact_left(s, gid, foe) > 0 or W.truce_left(s, fid, gid) > 0:
		return -1
	if foe == "player" and (bool(g.hasAlliance) or int(g.nonAggressionMonths) > 0):
		return -1
	var intent := TR.plan_of(g)
	if intent.get("goal", "") == "conquer" and intent.get("target", "") == fid:
		return -1
	var beside_foe: bool = ctx.borders.get(foe, {}).get("with", {}).has(gid)
	var beside_me: bool = ctx.borders.get(fid, {}).get("with", {}).has(gid)
	if not beside_foe and not beside_me:
		return -1
	var score := 30 if beside_foe else 0
	if _feared(g) == foe:
		score += 20
	if foe == ctx.hegemon:
		score += 10
	if str(g.race) == str(f.race):
		score += 10
	if str(g.personality) not in WARLIKE:
		score += 10
	elif beside_me:
		score -= 25
	return score


# —— 国库 ——

static func development_cap(f: Dictionary) -> int:
	return int(C.NPC_DEVELOPMENT_CAP.get(str(f.tier), 2))


static func development_cost(f: Dictionary) -> int:
	return C.NPC_DEVELOPMENT_BASE_COST + C.NPC_DEVELOPMENT_STEP_COST * int(f.get("development", 0))


# 留足晋升与周转的钱，余款用于筑防或兴业
static func _spend(s: Dictionary, f: Dictionary, ctx: Dictionary) -> void:
	var rule: Dictionary = C.NPC_PROMOTION.get(str(f.tier), {})
	var spare := int(f.treasury) - C.NPC_TREASURY_FLOOR
	# 帝国名额已满时不必为晋升存钱
	if not rule.is_empty() and not (rule.to == "empire" and int(ctx.empires) >= C.NPC_MAX_EMPIRES) and int(ctx.lands.get(str(f.id), 0)) * 4 >= int(rule.land) * 3:
		spare -= int(rule.cost)
	var plan := TR.plan_of(f)
	if plan.goal == "defend" and int(s.turn) >= C.NPC_WAR_START_TURN and spare >= C.NPC_FORT_COST:
		var site := _fort_site(s, f, str(plan.target), ctx.index)
		if not site.is_empty():
			site.garrisonPower = mini(C.NPC_FORT_MAX, int(site.garrisonPower) + C.NPC_FORT_STEP)
			f.treasury = int(f.treasury) - C.NPC_FORT_COST
			return
	var cost := development_cost(f)
	if int(f.get("development", 0)) < development_cap(f) and spare >= cost * (1 if plan.goal == "develop" else 2):
		f["development"] = int(f.get("development", 0)) + 1
		f.treasury = int(f.treasury) - cost


# 面向对手的边境中，最要紧且尚未修满的一格
static func _fort_site(s: Dictionary, f: Dictionary, foe: String, index: Dictionary) -> Dictionary:
	var best := {}
	var best_score := -INF
	for h in s.hexes:
		if str(h.ownerId) != str(f.id) or h.get("occupierId") != null or str(h.terrain) == "ocean" or int(h.garrisonPower) >= C.NPC_FORT_MAX:
			continue
		if not H.get_neighbor_ids(int(h.q), int(h.r)).any(func(nid): return str(index.get(nid, {}).get("ownerId", "")) == foe):
			continue
		var score := TR.score_expansion_hex(f, h, 0) + (30.0 if str(h.id) == str(f.capitalHexId) else 0.0)
		if score > best_score:
			best_score = score
			best = h
	return best


# —— 向玩家遣使提议 ——

static func offers(s: Dictionary) -> Array:
	return s.npcOffers if s.get("npcOffers") is Array else []


static func _offer_valid(s: Dictionary, f: Dictionary, kind: String) -> bool:
	if f.is_empty() or not _acts(f) or not bool(f.discovered) or bool(f.atWarWithPlayer) or not W.player_war_with(s, str(f.id)).is_empty():
		return false
	match kind:
		"trade": return not bool(f.hasTradePact)
		"non_aggression": return int(f.nonAggressionMonths) <= 0 and not bool(f.hasAlliance)
		"alliance": return not bool(f.hasAlliance)
	return false


static func _step_offers(s: Dictionary, ctx: Dictionary, roll_fn: Callable) -> void:
	var kept := offers(s).filter(func(o): return int(o.expires) > int(s.turn) and _offer_valid(s, C.lookup(s.factions, str(o.factionId)), str(o.kind)))
	if kept.is_empty() and int(s.turn) >= C.NPC_OFFER_START_TURN and roll_fn.call() < C.NPC_OFFER_CHANCE:
		for f in s.factions:
			if int(s.turn) - int(f.get("offerTurn", -999)) < C.NPC_OFFER_COOLDOWN:
				continue
			var kind := _offer_kind(s, f, ctx)
			if not kind.is_empty():
				f["offerTurn"] = int(s.turn)
				kept.append({"factionId": str(f.id), "kind": kind, "expires": int(s.turn) + C.NPC_OFFER_MONTHS})
				break
	if kept.is_empty():
		s.erase("npcOffers")
	else:
		s["npcOffers"] = kept


static func _offer_kind(s: Dictionary, f: Dictionary, ctx: Dictionary) -> String:
	var plan := TR.plan_of(f)
	var mood := int(f.opinion) + int(D.tolerance(s).goodwill)
	if plan.is_empty() or plan.target == "player":
		return ""
	if mood >= 45 and plan.goal == "defend" and _offer_valid(s, f, "alliance"):
		return "alliance"
	if mood >= 0 and ctx.borders.get("player", {}).get("with", {}).has(str(f.id)) and _offer_valid(s, f, "non_aggression") \
			and (plan.goal != "expand" or W.power_of(s, "player") >= int(f.powerRating)):
		return "non_aggression"
	if mood >= 10 and (plan.goal == "develop" or str(f.personality) in ["mercantile", "diplomatic"]) and _offer_valid(s, f, "trade"):
		return "trade"
	return ""


# 玩家答复。返回 {"ok", "text"}
static func respond(s: Dictionary, fid: String, accept: bool) -> Dictionary:
	var offer: Dictionary = {}
	for o in offers(s):
		if str(o.factionId) == fid:
			offer = o
	var f := C.lookup(s.factions, fid)
	if offer.is_empty() or not _offer_valid(s, f, str(offer.kind)):
		return {"ok": false, "text": "该提议已失效"}
	s.npcOffers = offers(s).filter(func(o): return str(o.factionId) != fid)
	if s.npcOffers.is_empty():
		s.erase("npcOffers")
	f.contacted = true
	if not accept:
		f.opinion = int(f.opinion) - C.NPC_OFFER_DECLINE_OPINION
		W.update_relation(f)
		return {"ok": true, "text": "婉拒%s%s的提议" % [str(f.name), OFFER_LABELS[offer.kind]]}
	match str(offer.kind):
		"trade": f.hasTradePact = true
		"non_aggression": f.nonAggressionMonths = C.ENVOY_NAP_MONTHS
		"alliance":
			f.hasAlliance = true
			f.hasScoutTransit = true
	f.opinion = int(f.opinion) + C.NPC_OFFER_ACCEPT_OPINION
	W.update_relation(f)
	return {"ok": true, "text": "应%s之请，%s" % [str(f.name), OFFER_LABELS[offer.kind]]}


# —— 界面文案 ——

# 已建交国家的大致意图；对手尚未探明时不透露名字
static func intent_text(s: Dictionary, f: Dictionary) -> String:
	var plan := TR.plan_of(f)
	if plan.is_empty() or not _acts(f):
		return ""
	var target := str(plan.target)
	var who := "我方" if target == "player" else W.name_of(s, target) if bool(C.lookup(s.factions, target).get("discovered", false)) else "某邻国"
	match str(plan.goal):
		"expand": return "开拓疆土"
		"conquer": return "图谋%s" % who
		"defend": return "戒备%s" % who
	return "休养生息"


# 存档里的坏数据直接丢弃，等同缺省
static func clean_saved(s: Dictionary) -> void:
	for f in s.factions if s.get("factions") is Array else []:
		if not f is Dictionary:
			continue
		if f.has("plan") and TR.plan_of(f).is_empty():
			f.erase("plan")
		if f.has("pacts") and not (f.pacts is Dictionary and f.pacts.values().all(func(v): return v is int)):
			f.erase("pacts")
		for key in ["development", "offerTurn"]:
			if f.has(key) and not (f[key] is int and f[key] >= 0):
				f.erase(key)
		if f.has("development"):
			f["development"] = mini(int(f.development), int(C.NPC_DEVELOPMENT_CAP.empire))
	if s.has("npcOffers"):
		var good := offers(s).filter(func(o): return o is Dictionary and o.get("factionId") is String and OFFER_LABELS.has(o.get("kind")) and o.get("expires") is int)
		if good.is_empty():
			s.erase("npcOffers")
		else:
			s["npcOffers"] = good
