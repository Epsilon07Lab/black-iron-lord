class_name TechEngine
extends RefCounted

# 科技与研究院：研究推进、解锁判定、国家加成汇总、识字率与电脑国家的研究。
# 纯确定性规则，不消耗随机数。加成一律经 bonus() 读取，各处不另行判断科技。
const C = preload("constants.gd")
const N = preload("navy.gd")
const QUEUE_LIMIT := 5
const PAGE_LABELS := {"social":"社会", "production":"生产", "military":"军事"}

static func default_state() -> Dictionary:
	return {"known":[], "current":"", "progress":{}, "carry":0}

static func known(s: Dictionary) -> Array:
	var t: Variant = s.get("tech")
	return t.get("known", []) if t is Dictionary else []

static func has_tech(s: Dictionary, id: String) -> bool:
	return known(s).has(id)

# ---------------- 种族 ----------------

# 解锁内容全都用不上、又没有国家加成的科技，对该族不适用。
static func applies(id: String, race: String) -> bool:
	if race.is_empty() or C.TECH_DEFS[id].effects.values().any(func(v): return v != 0): return true
	var open := unlocks(id)
	if open.buildings.is_empty() and open.units.is_empty(): return true
	return open.buildings.any(func(k): return not C.race_lacks_building(race, k)) or open.units.any(func(k): return not C.race_lacks_unit(race, k))

static func ids_for(race: String) -> Array:
	return C.TECH_DEFS.keys().filter(func(id): return applies(id, race))

# 该族实际需要的前置：不适用的前置换成它自己的前置。
static func requires_for(id: String, race: String) -> Array:
	var out := []
	var queue: Array = C.TECH_DEFS[id].requires.duplicate()
	var seen := {}
	while not queue.is_empty():
		var need: String = queue.pop_front()
		if seen.has(need): continue
		seen[need] = true
		if applies(need, race): out.append(need)
		else: queue.append_array(C.TECH_DEFS[need].requires)
	return out

static func tech_name(id: String) -> String:
	return str(C.TECH_DEFS.get(id, {}).get("name", id))

static func bonus(s: Dictionary, key: String) -> int:
	var total := 0
	for id in known(s):
		total += int(C.TECH_DEFS.get(id, {}).get("effects", {}).get(key, 0))
	return total

static func pct(s: Dictionary, key: String) -> float:
	return 1.0 + float(bonus(s, key)) / 100.0

static func workers_per_level(s: Dictionary) -> int:
	return C.INDUSTRY_WORKERS_PER_LEVEL + bonus(s, "industryWorkers")

# 建筑或兵种定义缺少的科技 id，空串表示已解锁。
static func missing_tech(s: Dictionary, info: Dictionary) -> String:
	var id := str(info.get("requiredTech", ""))
	return "" if id.is_empty() or has_tech(s, id) else id

static func unlocks(id: String) -> Dictionary:
	var out := {"buildings":[], "units":[], "ships":[]}
	for kind in C.BUILDING_DEFS:
		if C.BUILDING_DEFS[kind].get("requiredTech", "") == id: out.buildings.append(kind)
	for kind in C.UNIT_DEFS:
		if C.UNIT_DEFS[kind].get("requiredTech", "") == id: out.units.append(kind)
	for kind in N.SHIPS:
		if N.SHIPS[kind].get("requiredTech") == id: out.ships.append(kind)
	return out

# ---------------- 研究院 ----------------

static func capital_district(s: Dictionary) -> Dictionary:
	for d in s.districts:
		if C.lookup(s.hexes, d.hexId).get("nodeType") == "manor_seat": return d
	return s.districts[0] if s.districts else {}

# 总院须在己方未被占领的区块内运转；扩建期间按原等级计。
static func institute_level(s: Dictionary) -> int:
	for d in s.districts:
		for b in d.buildings:
			if b.type == "institute" and int(b.activeLevel) > 0:
				var h := C.lookup(s.hexes, d.hexId)
				if h.get("ownerId") == "player" and h.get("occupierId") == null: return int(b.activeLevel)
	return 0

# ---------------- 识字率 ----------------

static func literacy_target(s: Dictionary, d: Dictionary) -> int:
	var homes := 0
	var goal := C.LITERACY_BASE + bonus(s, "literacyTarget")
	for b in d.buildings:
		if b.type == "housing": homes += int(b.activeLevel)
		elif b.type == "institute" and int(b.activeLevel) > 0: goal += C.LITERACY_INSTITUTE
	goal += mini(3, homes) * C.LITERACY_PER_HOUSING
	var gov := C.lookup(s.empire.governors, d.id, "districtId")
	var official := C.lookup(s.roster, gov.get("characterId"))
	if not official.is_empty() and int(official.get("injuredMonthsLeft", 0)) == 0:
		goal += clampi(int(official.get("stewardship", 0)), 0, 10)
	return mini(goal, C.LITERACY_CAP_BASE + bonus(s, "literacyCap"))

static func average_literacy(s: Dictionary) -> float:
	var total := 0
	for d in s.districts: total += int(d.get("literacy", C.LITERACY_BASE))
	return float(total) / s.districts.size() if s.districts else 0.0

static func _step_literacy(s: Dictionary) -> void:
	for d in s.districts:
		var now := int(d.get("literacy", C.LITERACY_BASE))
		if C.lookup(s.hexes, d.hexId).get("occupierId") != null:
			d["literacy"] = maxi(0, now - 3)
		else:
			d["literacy"] = int(move_toward(now, literacy_target(s, d), 2))

# ---------------- 研究 ----------------

# 当前不能研究的原因，空串表示可以研究。
static func research_lock(s: Dictionary, id: String) -> String:
	if not C.TECH_DEFS.has(id): return "科技不存在"
	if has_tech(s, id): return "已掌握"
	if not applies(id, str(s.race)): return "本族不适用"
	var info: Dictionary = C.TECH_DEFS[id]
	var missing: Array[String] = []
	for need in requires_for(id, str(s.race)):
		if not has_tech(s, need): missing.append(tech_name(need))
	if not missing.is_empty(): return "需要先研究：" + "、".join(missing)
	if institute_level(s) < int(info.tier): return "需要%s级研究院" % ["", "一", "二", "三"][int(info.tier)]
	return ""

# 研究到该科技还差的全部科技，前置在前、自身在末；已掌握时为空。
static func missing_path(s: Dictionary, id: String) -> Array:
	var out := []
	_collect_missing(s, id, out, {})
	return out

static func _collect_missing(s: Dictionary, id: String, out: Array, seen: Dictionary) -> void:
	if seen.has(id) or has_tech(s, id): return
	seen[id] = true
	for need in requires_for(id, str(s.race)): _collect_missing(s, need, out, seen)
	out.append(id)

static func available(s: Dictionary) -> Array:
	return C.TECH_DEFS.keys().filter(func(id): return research_lock(s, id).is_empty())

static func _has_active_officer(s: Dictionary, char_id: String) -> bool:
	var c := C.lookup(s.get("roster", []), char_id)
	return not c.is_empty() and int(c.get("injuredMonthsLeft", 0)) == 0

# 每月研究点及构成；种族系数取决于科技类别，故须指定科技。
static func points(s: Dictionary, id: String) -> Dictionary:
	var institute := C.RESEARCH_INSTITUTE_BONUS[mini(institute_level(s), C.RESEARCH_INSTITUTE_BONUS.size() - 1)]
	var literacy := average_literacy(s)
	var literacy_pct := literacy * C.RESEARCH_LITERACY_PCT / 100.0
	var race_mult := float(C.RACE_RESEARCH.get(s.race, {}).get(C.TECH_DEFS.get(id, {}).get("tag", ""), 1.0))
	var four_mult := 1.15 if _has_active_officer(s, "egg_char_four_spirits") else 1.0
	return {"base":C.RESEARCH_BASE, "institute":institute, "literacy":literacy, "literacyPct":literacy_pct, "raceMult":race_mult, "fourSpiritsMult":four_mult,
		"total":maxi(1, roundi((C.RESEARCH_BASE + institute) * (1.0 + literacy_pct / 100.0) * race_mult * four_mult))}

# 学术交流：学会学术圈后，友好国家已掌握的科技更便宜。返回降幅百分比。
static func exchange_pct(s: Dictionary, id: String) -> int:
	if not has_tech(s, "academia"): return 0
	var friends: int = s.factions.filter(func(f): return f.alive and (f.hasTradePact or f.hasAlliance or f.isVassalOfPlayer) and f.tech.known.has(id)).size()
	return mini(C.EXCHANGE_PCT_MAX, friends * C.EXCHANGE_PCT_PER_NATION)

static func cost(s: Dictionary, id: String) -> int:
	return maxi(1, roundi(int(C.TECH_DEFS[id].cost) * (100 - exchange_pct(s, id)) / 100.0))

# 每个学科同时一项。current 保留最近选择，旧存档无需补字段。
static func active(t: Dictionary) -> Array:
	if t.get("current", "").is_empty(): return []
	return [t.current] + t.get("parallel", [])

static func _store_active(t: Dictionary, ids: Array) -> void:
	t.current = "" if ids.is_empty() else ids[0]
	if ids.size() > 1: t["parallel"] = ids.slice(1)
	else: t.erase("parallel")

static func months_left(s: Dictionary, id: String) -> int:
	var t: Dictionary = s.tech
	var remaining := cost(s, id) - int(t.progress.get(id, 0))
	if id == t.current or t.current.is_empty(): remaining -= int(t.carry)
	return maxi(1, ceili(float(remaining) / float(points(s, id).total)))

# 每个学科的队列只存候选项目，在研项目另计。没有排队时沿用旧存档结构。
static func queue_for(t: Dictionary, page: String) -> Array:
	return t.get("queues", {}).get(page, [])

static func _store_queue(t: Dictionary, page: String, queue: Array) -> void:
	if not queue.is_empty():
		if not t.has("queues"): t.queues = {}
		t.queues[page] = queue
	elif t.has("queues"):
		t.queues.erase(page)
		if t.queues.is_empty(): t.erase("queues")

# 按顺序找首个能开工的项目，跳过等待跨学科前置或研究院的项目。
# 研究院降级等导致在研项目暂停时，允许它与可开工的候选项目交换位置。
static func _promote(s: Dictionary, t: Dictionary) -> void:
	if not t.has("queues"): return
	var ids := active(t)
	for page in C.TECH_PAGES:
		var queue := queue_for(t, page)
		if queue.is_empty(): continue
		var index := ids.find_custom(func(k): return C.TECH_DEFS[k].page == page)
		if index >= 0 and research_lock(s, ids[index]).is_empty(): continue
		var next := queue.find_custom(func(k): return research_lock(s, k).is_empty())
		if next < 0: continue
		if index < 0:
			ids.append(queue.pop_at(next))
		else:
			var paused: String = ids[index]
			ids[index] = queue[next]
			queue[next] = paused
		_store_queue(t, page, queue)
	_store_active(t, ids)

static func planned(t: Dictionary, id: String) -> bool:
	return active(t).has(id) or queue_for(t, C.TECH_DEFS[id].page).has(id)

# 先在副本上试排，任何学科装不下时都不改动原计划。
static func _plan(s: Dictionary, id: String) -> String:
	var t: Dictionary = s.tech.duplicate(true)
	var changed := false
	for step: String in missing_path(s, id):
		if planned(t, step): continue
		var page: String = C.TECH_DEFS[step].page
		var queue := queue_for(t, page)
		queue.append(step)
		_store_queue(t, page, queue)
		changed = true
	if not changed: return "已在研究计划中"
	_promote(s, t)
	for page in C.TECH_PAGES:
		if queue_for(t, page).size() > QUEUE_LIMIT:
			return "%s队列最多预排 %d 项，请先完成或移除部分项目" % [PAGE_LABELS[page], QUEUE_LIMIT]
	s.tech = t
	return ""

static func set_research(s: Dictionary, id: String, mode: String = "start") -> String:
	if not C.TECH_DEFS.has(id): return "科技不存在"
	if has_tech(s, id): return "已掌握"
	if not applies(id, str(s.race)): return "本族不适用"
	if mode == "plan": return _plan(s, id)
	var t: Dictionary = s.tech
	var page: String = C.TECH_DEFS[id].page
	var queue := queue_for(t, page)
	var ids := active(t)
	if mode == "cancel":
		if not planned(t, id): return "未安排此项研究"
		ids.erase(id)
	elif mode == "start":
		var reason := research_lock(s, id)
		if not reason.is_empty(): return reason
		ids = [id] + ids.filter(func(k): return C.TECH_DEFS[k].page != page)
	else:
		return "未知研究操作"
	queue.erase(id)
	_store_queue(t, page, queue)
	_store_active(t, ids)
	_promote(s, t)
	return ""

static func step_month(s: Dictionary) -> Array[String]:
	var notes: Array[String] = []
	_step_literacy(s)
	var t: Dictionary = s.tech
	_promote(s, t)
	var pending := active(t)
	# 按月初条件结算，避免先完成的科技改变同月其他学科的费用。
	var completed := []
	var overflow := 0
	for id: String in pending:
		if not research_lock(s, id).is_empty(): continue
		var done := int(t.progress.get(id, 0)) + int(points(s, id).total)
		if id == t.current:
			done += int(t.carry)
			t.carry = 0
		var price := cost(s, id)
		if done < price:
			t.progress[id] = done
			continue
		overflow += done - price
		completed.append(id)
	for id: String in completed:
		t.progress.erase(id)
		t.known.append(id)
		pending.erase(id)
		var gains := describe(id, str(s.race))
		notes.append("研究完成：%s%s" % [tech_name(id), "（%s）" % "；".join(gains) if not gains.is_empty() else ""])
	t.carry += overflow
	_store_active(t, pending)
	# 月末接续的项目下月再计点，溢出只交给一个 current。
	_promote(s, t)
	return notes

const EFFECT_TEXT := {"capacity":"领地容量 %+d", "controlRise":"控制力每月恢复 %+d", "literacyCap":"识字率上限 %+d%%",
	"literacyTarget":"识字率目标 %+d%%", "governorCap":"总督名额 %+d", "governorGoldPct":"总督辖区金币 %+d%%",
	"popGrowthPct":"人口增长 %+d%%", "companyCap":"可开办公司 %+d", "unrest":"各地不满每月 %+d", "industryWorkers":"工业每级用工 %+d",
	"farmFoodPct":"农场粮食 %+d%%", "militiaOrgPct":"民兵组织度损失 %+d%%", "forceLimitPct":"全军兵力上限 %+d%%",
	"armyGoldPct":"军饷 %+d%%", "orgRecovery":"组织度每月恢复 %+d",
	"housingCap":"民居每级人口上限 %+d", "marketGoldPct":"市场金币 %+d%%", "tradePactPct":"通商条约收入 %+d%%",
	"portGoldPct":"贸易港基础收入 %+d%%", "marketImpactPct":"物资交易价格冲击 %+d%%", "companyPremiumPct":"公司商业化收益 %+d%%",
	"lumberYieldPct":"伐木场产出 %+d%%", "quarryYieldPct":"采石场产出 %+d%%", "ironYieldPct":"矿场产出 %+d%%", "coalYieldPct":"煤矿产出 %+d%%",
	"smelterMetal":"冶炼厂每级金属 %+d", "refineryCrystal":"魔能精炼坊每级魔晶消耗 %+d", "circleFood":"丰饶法阵每级粮食 %+d",
	"armyFoodPct":"军粮消耗 %+d%%", "footDefensePct":"步兵防御 %+d%%", "archerAttackPct":"弓弩兵攻击 %+d%%", "wallDefense":"城墙每级防御 %+d",
	"footAttackPct":"步兵攻击 %+d%%", "gunAttackPct":"火炮攻击 %+d%%", "mageAttackPct":"魔法兵攻击 %+d%%",
	"airDefensePct":"空军防御 %+d%%", "guardDefensePct":"种族近卫防御 %+d%%"}

static func describe(id: String, race: String = "") -> Array[String]:
	var out: Array[String] = []
	var open := unlocks(id)
	var names: Array[String] = []
	for kind in open.buildings:
		if not C.race_lacks_building(race, kind): names.append(str(C.BUILDING_DEFS[kind].name))
	for kind in open.units:
		if not C.race_lacks_unit(race, kind): names.append(str(C.unit_def(kind, race).name))
	for kind in open.ships: names.append(str(N.SHIPS[kind].name))
	if not names.is_empty(): out.append("解锁" + "、".join(names))
	var effects: Dictionary = C.TECH_DEFS[id].effects
	for key in effects:
		if EFFECT_TEXT.has(key) and int(effects[key]): out.append(EFFECT_TEXT[key] % int(effects[key]))
	return out

# ---------------- 电脑国家 ----------------

static func npc_default(tier: String) -> Dictionary:
	var out := default_state()
	out.known = C.NPC_START_TECHS.get(tier, []).duplicate()
	# 王国的排枪齐射开局已研究一半
	if tier == "kingdom": out.progress["volley_fire"] = int(C.TECH_DEFS.volley_fire.cost) / 2
	return out

# 虚拟研究院等级：大国随年代升级，小国学会学术圈后为一级；首都被占领时降一级。
static func npc_institute(s: Dictionary, f: Dictionary) -> int:
	if not f.tech.known.has("academia"): return 0
	var level: int = maxi(1, C.NPC_INSTITUTE_TURNS.get(f.tier, []).filter(func(t): return int(s.turn) >= t).size())
	if C.lookup(s.hexes, f.capitalHexId).get("occupierId") != null: level -= 1
	return level

# 电脑国家能否招募：本族有此兵种，且已掌握所需科技。
static func npc_can_field(f: Dictionary, kind: String) -> bool:
	var need := str(C.UNIT_DEFS[kind].get("requiredTech", ""))
	return not C.race_lacks_unit(f.race, kind) and (need.is_empty() or f.tech.known.has(need))

# 通往兵种的科技及其全部前置。电脑国家没有建筑经营，这些科技对它更有价值。
static func _war_techs(race: String) -> Dictionary:
	var out := {}
	var queue := []
	for kind in C.UNIT_DEFS:
		if C.UNIT_DEFS[kind].has("requiredTech") and not C.race_lacks_unit(race, kind): queue.append(C.UNIT_DEFS[kind].requiredTech)
	while not queue.is_empty():
		var id: String = queue.pop_back()
		if out.has(id): continue
		out[id] = true
		queue.append_array(requires_for(id, race))
	return out

static func _npc_choose(s: Dictionary, f: Dictionary, level: int) -> String:
	# 造船能力形成后再投资海军工业。沿用实际研究点、学科偏好和全套前置。
	var coastal: bool = s.hexes.any(func(h): return h.get("npcShipyard", 0) > 0 and h.get("ownerId") == f.id and h.get("occupierId") == null)
	var naval := {}
	if coastal:
		for kind in N.SHIPS:
			if N.SHIPS[kind].has("requiredTech"):
				for id in missing_path(f, N.SHIPS[kind].requiredTech): naval[id] = true
	var taste: Dictionary = C.NPC_RESEARCH_TASTE.get(f.personality, {})
	var useful := _war_techs(f.race)
	var best := ""
	var best_score := 0.0
	for id in ids_for(f.race):
		if f.tech.known.has(id) or int(C.TECH_DEFS[id].tier) > level: continue
		if not coastal and id == "black_iron_armor": continue
		if not requires_for(id, f.race).all(func(need): return f.tech.known.has(need)): continue
		var remaining := maxi(1, int(C.TECH_DEFS[id].cost) - int(f.tech.progress.get(id, 0)))
		var score := float(taste.get(C.TECH_DEFS[id].page, 2.0)) * (2.0 if useful.has(id) else 1.0) / float(remaining)
		# 学术圈是一切高阶科技的门槛
		if id == "academia": score *= 4.0
		if naval.has(id): score *= 3.0
		if score > best_score:
			best_score = score
			best = id
	return best

# 每月推进一次，学成时返回科技 id，否则为空串。不消耗随机数。
static func step_npc(s: Dictionary, f: Dictionary) -> String:
	var t: Dictionary = f.tech
	var level := npc_institute(s, f)
	if t.current.is_empty() or int(C.TECH_DEFS[t.current].tier) > level: t.current = _npc_choose(s, f, level)
	var id: String = t.current
	if id.is_empty(): return ""
	var race_mult := float(C.RACE_RESEARCH.get(f.race, {}).get(C.TECH_DEFS[id].tag, 1.0))
	var done := int(t.progress.get(id, 0)) + int(t.carry) + maxi(1, roundi(int(C.NPC_RESEARCH_POINTS.get(f.tier, C.NPC_RESEARCH_POINTS_DEFAULT)) * race_mult))
	t.carry = 0
	if done < int(C.TECH_DEFS[id].cost):
		t.progress[id] = done
		return ""
	t.progress.erase(id)
	t.known.append(id)
	t.carry = done - int(C.TECH_DEFS[id].cost)
	t.current = _npc_choose(s, f, level)
	return id

# ---------------- 存档 ----------------

# 清理读入的科技数据：停用的 Mod 或后续版本留下的未知科技直接忽略。
static func sanitize(raw: Variant, race: String = "") -> Dictionary:
	var out := default_state()
	if not raw is Dictionary: return out
	if raw.get("known") is Array:
		for id in raw.known:
			if id is String and C.TECH_DEFS.has(id) and not out.known.has(id): out.known.append(id)
	if raw.get("progress") is Dictionary:
		for id in raw.progress:
			var value: Variant = raw.progress[id]
			if id is String and C.TECH_DEFS.has(id) and not out.known.has(id) and value is int and value > 0: out.progress[id] = value
	var candidates := [raw.get("current")]
	if raw.get("parallel") is Array: candidates.append_array(raw.parallel)
	var ids := []
	var pages := []
	for id in candidates:
		if not id is String or not C.TECH_DEFS.has(id) or out.known.has(id): continue
		if pages.has(C.TECH_DEFS[id].page) or not applies(id, race): continue
		pages.append(C.TECH_DEFS[id].page)
		ids.append(id)
	_store_active(out, ids)
	if raw.get("queues") is Dictionary:
		for page in C.TECH_PAGES:
			if not raw.queues.get(page) is Array: continue
			var queue := []
			for id in raw.queues[page]:
				if not id is String or not C.TECH_DEFS.has(id) or C.TECH_DEFS[id].page != page: continue
				if out.known.has(id) or ids.has(id) or queue.has(id) or not applies(id, race): continue
				queue.append(id)
				if queue.size() >= QUEUE_LIMIT: break
			_store_queue(out, page, queue)
	if raw.get("carry") is int: out.carry = maxi(0, raw.carry)
	return out
