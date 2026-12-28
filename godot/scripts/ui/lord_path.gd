class_name LordPath
extends RefCounted

## 战役引导只读取当前状态，返回可由主界面定位的目标。不会下令、消耗随机数或写入存档。
const C = preload("res://scripts/engine/constants.gd")
const TR = preload("res://scripts/engine/territory.gd")
const H = preload("res://scripts/engine/hex_map.gd")
const T = preload("res://scripts/engine/turn_engine.gd")

const SUPPLIERS := {
	"food":"farm", "wood":"lumber_camp", "stone":"quarry", "ironOre":"iron_mine",
	"metal":"smelter", "tools":"workshop", "weapons":"forge", "coal":"coal_mine",
	"steel":"steelworks", "horses":"stud_farm", "parts":"machine_works", "mithril":"mithril_foundry",
	"cores":"rune_works", "herbs":"lumber_camp", "magicMaterials":"mana_refinery",
}


static func building_site(state: Dictionary, kind: String) -> String:
	for district: Dictionary in state.districts:
		if T.building_lock(state, district, kind).is_empty():
			return district.id
	return ""


static func plans(state: Dictionary) -> Array[String]:
	var kinds: Array[String] = []
	var ledger: Dictionary = state.previewLedger
	if state.race != "undead" and (ledger.foodShortage or ledger.net.food < 0):
		kinds.append("farm")
	for need: Dictionary in MonthBrief.shortages(state):
		var kind: String = SUPPLIERS.get(need.key, "")
		if not kind.is_empty() and not kinds.has(kind): kinds.append(kind)
	var existing := {}
	for district: Dictionary in state.districts:
		for building: Dictionary in district.buildings:
			existing[building.type] = true
	var priorities := ["lumber_camp", "iron_mine", "smelter", "workshop", "tavern", "market"]
	var needed: String = C.STAGE_DEFS[state.stage].get("nextRequirements", {}).get("requiredBuilding", "")
	if not needed.is_empty(): priorities.push_front(needed)
	for kind: String in priorities:
		if not existing.has(kind) and not kinds.has(kind): kinds.append(kind)
	return kinds


static func research_target(state: Dictionary) -> String:
	var occupied := {}
	for id: String in TechEngine.active(state.tech):
		occupied[C.TECH_DEFS[id].page] = true
	for id: String in TechEngine.available(state):
		var page: String = C.TECH_DEFS[id].page
		if not occupied.has(page) and TechEngine.queue_for(state.tech, page).is_empty(): return id
	return ""


static func district_hint(state: Dictionary, h: Dictionary) -> String:
	var control := TR.control_of(h)
	if control < C.CONTROL_MIN_FOR_DISTRICT:
		return "控制力 %d/%d。驻军或修筑官道可提高控制力上限，推进月份巩固统治。" % [control, C.CONTROL_MIN_FOR_DISTRICT]
	var cost := IronTheme.format_cost(T.DISTRICT_COST)
	if not EconomyEngine.has_resources(state.resources, T.DISTRICT_COST):
		return "开辟区块需 %s。先备齐物资。" % cost
	return "花费 %s 开辟区块，即可在此兴建建筑。" % cost


static func _site(h: Dictionary, focus: String, title: String, detail: String) -> Dictionary:
	return {"id":"frontier", "tab":"map", "focus":focus, "hexId":h.id, "title":title, "detail":detail}


# 只检查可见的接壤陆地，优先可设区的资源点。迷雾里的敌军、矿脉和地名均不参与排序。
static func frontier(state: Dictionary) -> Dictionary:
	var index := H.index_hexes(state.hexes)
	var owned: Array[Dictionary] = []
	var waiting := {}
	var district := {}
	for h: Dictionary in state.hexes:
		if h.get("outpost") is Dictionary and h.outpost.ownerId == "player":
			waiting = h
		if h.ownerId != "player" or h.terrain == "ocean": continue
		owned.append(h)
		if h.districtId or not C.NODE_YIELDS[h.nodeType].canExpandDistrict: continue
		if district.is_empty() or TR.control_of(h) > TR.control_of(district): district = h
	if not district.is_empty() and state.districts.size() < C.STAGE_DEFS[state.stage].maxDistricts:
		var ready := TR.control_of(district) >= C.CONTROL_MIN_FOR_DISTRICT and EconomyEngine.has_resources(state.resources, T.DISTRICT_COST)
		return _site(district, "district", ("开辟区块" if ready else "筹备设区") + " · " + str(district.name), district_hint(state, district))
	if not waiting.is_empty():
		return _site(waiting, "pending", "守护据点 · " + str(waiting.name), "还有 %d 个月建成。确保当地没有敌军，推进月份等待并入。" % waiting.outpost.monthsLeft)
	var requirements: Dictionary = C.STAGE_DEFS[state.stage].get("nextRequirements", {})
	var need_site: bool = owned.size() >= int(requirements.get("minHexes", 0)) and state.districts.size() < int(requirements.get("minDistricts", 0))
	var vision := H.compute_player_vision(state, index)
	var best := {}
	var score := -1
	var seen := {}
	for home in owned:
		for id: String in H.get_neighbor_ids(home.q, home.r):
			if seen.has(id) or not index.has(id): continue
			seen[id] = true
			var h: Dictionary = index[id]
			if H.get_hex_visibility(h, vision) != "visible" or not h.explored: continue
			if h.ownerId != null or h.terrain == "ocean" or h.get("outpost") is Dictionary: continue
			var can_expand: bool = C.NODE_YIELDS[h.nodeType].canExpandDistrict
			if need_site and not can_expand: continue
			var check := TR.check_outpost(state, id, "player", index)
			var guarded: bool = h.garrisonPower > 0
			var rank := (4 if can_expand else 0) + (3 if check.ok else (1 if guarded else 2))
			if rank <= score: continue
			score = rank
			var detail := "可开辟区块。" if can_expand else "此处只能扩张领土，无法开辟区块。"
			var caption := "建立哨站" if check.ok else ("勘察守军" if guarded else "筹备哨站")
			if check.ok:
				detail += "建立哨站需 %d 金、%d 影响力，%d 个月后并入。" % [check.cost.gold, check.cost.influence, C.OUTPOST_MONTHS]
			else:
				detail += str(check.reason) + "。"
				if guarded: detail += "先选军团，查看战前预估，再决定是否出击。"
			best = _site(h, "outpost", caption + " · " + str(h.name), detail)
	if not best.is_empty(): return best
	if need_site:
		return {"id":"frontier", "tab":"map", "focus":"explore", "title":"寻找可设区的地块", "detail":"领地数量已达标。普通荒野无法设区，派军团或斥候探明附近的良田、密林或矿场，再向资源点延伸领土。"}
	return {"id":"frontier", "tab":"map", "focus":"explore", "title":"侦察边境", "detail":"尚未发现可用的相邻无主地。派斥候探路，或从军团编队选择部队侦察。边境已封闭时，可考虑外交或殖民。"}


static func objective(state: Dictionary, promotion: Dictionary) -> Dictionary:
	if promotion.ready:
		return {"id":"stage_ready", "tab":"empire", "title":"晋升爵位", "detail":"各项条件均已满足，前往外交与帝国完成晋升。"}
	for check: Dictionary in promotion.checks:
		if check.met: continue
		match check.label:
			"领地", "区块": return frontier(state)
			"军力": return {"id":"recruit", "tab":"military", "focus":"muster", "title":"扩充军队", "detail":"距晋升还需 %d 人。招募前核对可用平民、动员上限与每月军费。" % (check.required - check.current)}
			"月金收入": return {"id":"income", "tab":"territory", "focus":"finance", "title":"提高月金收入", "detail":"爵位考察月度总收入，查看税收与商贸收入。"}
			_:
				for kind: String in C.BUILDING_DEFS:
					if C.BUILDING_DEFS[kind].name == check.label:
						return construction(state, kind)
				return {"id":"relations", "tab":"empire", "title":"改善外交关系", "detail":"还需提升「%s」，查看晋升条件与列国关系。" % check.label}
	return {}


static func construction(state: Dictionary, kind: String) -> Dictionary:
	var site := building_site(state, kind)
	var info: Dictionary = C.BUILDING_DEFS[kind]
	var detail: String = info.shortEffect
	if site.is_empty(): detail += "。暂时无法开工，查看各区的建筑条件。"
	return {"id":"build", "tab":"territory", "focus":"build", "kind":kind, "districtId":site, "title":"查看" + str(info.name), "detail":detail}


# 可随时加入的进阶实战，依照现有战役判断进度，允许先做后学。
const PRACTICE := {
	"school":["兴办学堂", "institute", "在首都建成研究院，再用它解锁高阶科技。"],
	"tools":["自制工具", "industry", "从采矿到制成工具，检验原料、劳工与设备能否一起运转。"],
	"command":["委任将领", "muster", "让一位在任人物接管军团，并检查整支军队的动员负担。"],
	"trade":["跨国贸易", "market", "建立贸易设施，再让使节联系已经发现的邻国。"],
	"sail":["舰队出航", "navy", "从沿海区块和第一座船厂起步，练习造船与出航。"],
	"govern":["帝国治理", "empire", "称帝后筹建枢密院，设置总督并选择适合当前局势的法令。"],
}


static func _step(title: String, met: bool, detail: String, link: String, target: Dictionary) -> Dictionary:
	return {"title":title, "met":met, "detail":detail, "link":link, "target":target}


static func _research(s: Dictionary, id: String) -> Dictionary:
	var title := TechEngine.tech_name(id)
	var text := "在科技树点击研究。%s。" % "、".join(TechEngine.describe(id, s.race))
	if TechEngine.planned(s.tech, id):
		text = "已列入研究安排。检查队列与剩余时间，推进月份等待完成。"
	elif not TechEngine.research_lock(s, id).is_empty():
		text = TechEngine.research_lock(s, id) + "。可查看科技树中的规划路线。"
	return _step("完成「%s」" % title, TechEngine.has_tech(s, id), text, "查看科技", {"tab":"research","tech":id})


static func _building(s: Dictionary, kind: String) -> Dictionary:
	var name: String = C.BUILDING_DEFS[kind].name
	if EconomyEngine.has_building(s, kind):
		return _step("建成" + name, true, "", "", {})
	for district: Dictionary in s.districts:
		if C.lookup(district.buildings, kind, "type"):
			return _step("建成" + name, false, "%s正在施工，推进月份后查看工程进度。" % district.name, "查看区块", {"tab":"territory","districtId":district.id})
	var build := construction(s, kind)
	return _step("建成" + name, false, build.detail, "定位蓝图", build)


static func practice(s: Dictionary, course: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	match course:
		"school":
			rows.append(_research(s, "household_registry"))
			rows.append(_research(s, "academia"))
			rows.append(_building(s, "institute"))
			rows.append(_research(s, "public_education"))
		"tools":
			for kind: String in ["lumber_camp","iron_mine","smelter","workshop"]:
				rows.append(_building(s, kind))
			var lines: Array = EconomyEngine.calculate_district_bonuses(s).lines
			var making := lines.any(func(line: Dictionary) -> bool: return line.type == "workshop" and line.running > 0)
			rows.append(_step("让工坊开工", making, "查看工具的生产计划，确保木材、金属与工人供应充足。", "查看工具", {"tab":"territory","focus":"industry","resource":"tools"}))
		"command":
			rows.append(_building(s, "tavern"))
			rows.append(_step("招揽一位人物", not s.roster.is_empty(), "查看候选人的统率和俸禄，挑选合适的人选。", "去酒馆", {"tab":"military","focus":"tavern"}))
			var assigned: bool = s.legions.any(func(legion: Dictionary) -> bool: return legion.ownerId == "player" and legion.get("commanderId") != null)
			rows.append(_step("为一支军团委任主将", assigned, "在军团编制里点军团名称旁的主将选框。负伤人员需要先休养。", "查看军团", {"tab":"military","focus":"legions"}))
			var force := MilitaryEngine.get_force_limit(s)
			rows.append(_step("避免超编", force.overCount == 0, "超编 %d 人。查看维护开支，暂缓扩军或提高动员上限。" % force.overCount, "核对军费", {"tab":"military","focus":"legions"}))
		"trade":
			rows.append(_building(s, "market"))
			rows.append(_research(s, "trade_contracts"))
			rows.append(_building(s, "trade_center"))
			var known: Array = s.factions.filter(func(f: Dictionary) -> bool: return f.alive and f.get("discovered", true))
			rows.append(_step("发现一国", not known.is_empty(), "派斥候或军团靠近边境。先探索迷雾，再决定接触哪一国。", "前往地图", {"tab":"map"}))
			var pact := known.any(func(f: Dictionary) -> bool: return f.hasTradePact)
			rows.append(_step("签订通商协定", pact, "在国家详情查看关系和使节选项，达成通商后可在交易所检查商路。", "查看列国", {"tab":"empire"}))
		"sail":
			var port := ""
			var yard := ""
			var tiles := H.index_hexes(s.hexes)
			for district: Dictionary in s.districts:
				if not Navy.port(s, district.hexId, "player", tiles): continue
				port = district.hexId
				if Navy.yard(s, port, "player", tiles) > 0:
					yard = port
					break
			var first := _building(s, "trade_port")
			first.title = "在区块启用贸易港或殖民港"
			first.met = not port.is_empty()
			if first.target.is_empty() and not first.met:
				first.detail = "港口必须在己方实控的沿海区块。请先检查港区的控制权。"
				first.link = "前往地图"
				first.target = {"tab":"map"}
			rows.append(first)
			var shipyard := _building(s, "shipyard")
			shipyard.met = not yard.is_empty()
			if shipyard.target.is_empty() and not shipyard.met:
				shipyard.detail = "本港须有已投产的船厂，请检查港区控制权与建筑状态。"
				shipyard.link = "查看港口"
				shipyard.target = {"tab":"military","focus":"navy"}
			rows.append(shipyard)
			var fleets: Array = s.get("fleets", []).filter(func(f: Dictionary) -> bool: return f.ownerId == "player")
			rows.append(_step("组建第一支舰队", not fleets.is_empty(), "在地图上点船厂所在港口，选择舰种下单，待船只下水后查看编队。", "前往船厂", {"tab":"map","hexId":yard}))
			var at_sea := fleets.any(func(f: Dictionary) -> bool: return tiles[f.hexId].terrain == "ocean")
			rows.append(_step("让舰队驶入海格", at_sea, "点击指挥舰队，右键邻近海格预览并确认航行。检查耐久与敌情。", "检阅舰队", {"tab":"military","focus":"navy"}))
		"govern":
			rows.append(_step("晋升皇帝", s.stage == "emperor", "逐项补齐爵位要求。称帝前先准备王宫、议事厅、盟友与信誉。", "查看爵位", {"page":"path"}))
			rows.append(_building(s, "imperial_senate"))
			rows.append(_step("委任总督", not s.empire.governors.is_empty(), "在帝国管理中查看区块，挑选合适的在任人物担任总督。", "管理帝国", {"tab":"empire"}))
			rows.append(_step("颁布帝国法令", s.empire.activeDecree != null, "比较各项法令的收益与代价，选定适合局势的一项。", "查看法令", {"tab":"empire"}))
	return rows
