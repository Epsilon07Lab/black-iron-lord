class_name TurnEngine
extends RefCounted

const LEGION_NAME_MAX_LENGTH := 24
const AUTO_REPLENISH_DEFAULT_LIMIT := 10
const AUTO_REPLENISH_MAX_LIMIT := 100

const DIFFICULTY = preload("res://scripts/engine/game_difficulty.gd")

const C = preload("constants.gd")
const H = preload("hex_map.gd")
const E = preload("economy.gd")
const M = preload("military.gd")
const March = preload("march.gd")
const Navy = preload("navy.gd")
const Academy = preload("naval_academy.gd")
const Sea = preload("naval_ops.gd")
const NavalSave = preload("naval_save.gd")
const ControlSea = preload("sea_control.gd")
const Piracy = preload("piracy.gd")
const SeaTrade = preload("sea_trade.gd")
const Commerce = preload("commerce.gd")
const F = preload("factions.gd")
const TR = preload("territory.gd")
const Tech = preload("tech.gd")
const W = preload("war.gd")
const Brain = preload("npc_brain.gd")
const Observer = preload("observer.gd")
const Events = preload("../content/events_data.gd")
const History = preload("../content/chronicle_templates.gd")
const Interactions = preload("../content/character_interactions.gd")

static func _name(value,default_name):
	var label = value.strip_edges()
	return label if label else default_name

static func _next_id(prefix,items):
	var index = items.size()+1
	while C.lookup(items,prefix+str(index)): index += 1
	return prefix+str(index)

static func _tavern(s):
	var pool = Events.get_tavern_character_pool().filter(func(c): return not C.lookup(s.roster,c.id))
	s.tavernCandidates = []
	for i in mini(3,pool.size()):
		s.tavernCandidates.append(pool.pop_at(floori(C.roll(s)*pool.size())))

static func _armies(s):
	return s.legions.filter(func(l): return l.ownerId == "player")

static func get_scout_cap(state: Dictionary) -> int:
	return int(C.SCOUT_CAPS_BY_STAGE.get(str(state.get("stage", "manor_lord")), 1))


static func get_envoy_cap(state: Dictionary) -> int:
	var base := int(C.ENVOY_CAPS_BY_STAGE.get(str(state.get("stage", "manor_lord")), 1))
	if E.has_building(state, "council_hall"):
		base += 1
	if E.has_building(state, "royal_palace"):
		base += 1
	return base


static func get_envoy_establish_cost(envoy_race: String) -> int:
	if envoy_race == "undead":
		return 0
	if envoy_race == "goblin":
		return roundi(float(C.ENVOY_ESTABLISH_GOLD) * 0.5)
	return C.ENVOY_ESTABLISH_GOLD


static func calc_envoy_race_bonus(envoy_race: String, faction: Dictionary, is_establish: bool) -> Dictionary:
	var f_race := str(faction.get("race", "human"))
	var f_pers := str(faction.get("personality", ""))
	var f_id := str(faction.get("id", ""))
	var op := 0
	var rep := 0
	var gold := 0
	var notes: Array[String] = []
	match envoy_race:
		"human":
			op += 8 if is_establish else 4
			notes.append("人类特使稳健礼节+%d" % (8 if is_establish else 4))
		"elf":
			if is_establish:
				op += 6
				rep += 3
				notes.append("精灵雅礼+6好感/+3声望")
			else:
				op += 3
			if f_race == "elf" or f_pers == "diplomatic":
				op += 12 if is_establish else 6
				notes.append("同源雅意+%d" % (12 if is_establish else 6))
			elif f_race == "giant":
				op -= 8
				notes.append("长冬旧怨-8")
		"giant":
			op += 5 if is_establish else 3
			if f_race == "giant" or f_pers in ["expansionist", "zealot"]:
				op += 12 if is_establish else 6
				notes.append("泰坦威仪+%d" % (12 if is_establish else 6))
			elif f_race == "elf":
				op -= 8
				notes.append("长冬旧怨-8")
		"undead":
			if f_race in ["undead", "vampire"]:
				op += 18 if is_establish else 8
				notes.append("死灵幽契+%d" % (18 if is_establish else 8))
			elif f_id == "green" or f_pers == "zealot":
				op -= 10
				notes.append("圣光忌惮-10")
		"goblin":
			op += 8 if is_establish else 4
			if f_race == "goblin" or f_pers == "mercantile":
				op += 15 if is_establish else 7
				notes.append("商帮暗契+%d" % (15 if is_establish else 7))
			if is_establish:
				gold += 25
				notes.append("商路样本+25金")
	return {"opinionDelta": op, "repDelta": rep, "goldBonus": gold, "note": "、".join(notes)}


static func _player_capital_hex_id(s: Dictionary) -> String:
	for h in s.hexes:
		if str(h.get("ownerId", "")) == "player" and str(h.get("nodeType", "")) == "manor_seat":
			return str(h.id)
	for h in s.hexes:
		if str(h.get("ownerId", "")) == "player" and str(h.get("terrain", "")) != "ocean":
			return str(h.id)
	return ""


static func _sync_faction_discoveries(s: Dictionary, tiles: Dictionary = {}) -> Array[String]:
	var newly: Array[String] = []
	var vis := H.compute_player_vision(s, tiles)
	var visible_map: Dictionary = vis.get("visible", {})
	var seen_hexes := {}
	var hex_owners := {}
	for h in s.hexes:
		if bool(h.get("explored", false)) or visible_map.has(str(h.id)):
			seen_hexes[str(h.id)] = true
			var oid: Variant = h.get("ownerId")
			if oid != null and oid != "player" and oid != "raiders":
				hex_owners[str(oid)] = true
				if str(oid).begins_with("caravan-"): h.explored = true
	var leg_owners := {}
	for l in s.legions:
		if not l.has("fleetId") and l.ownerId != "player" and l.size > 0 and seen_hexes.has(l.hexId):
			leg_owners[l.ownerId] = true
	for fleet: Dictionary in s.get("fleets", []):
		if fleet.ownerId != "player" and visible_map.has(fleet.hexId):
			leg_owners[fleet.ownerId] = true
	for f in s.factions:
		if not bool(f.get("alive", false)):
			continue
		if bool(f.get("discovered", false)):
			continue
		var fid := str(f.get("id", ""))
		if bool(f.get("atWarWithPlayer", false)) or hex_owners.has(fid) or leg_owners.has(fid):
			f["discovered"] = true
			newly.append(str(f.get("name", fid)))
	return newly


static func _refresh(s,reset=false,tiles: Dictionary = {}):
	if tiles.is_empty(): tiles = TR.hex_index(s)
	s.districts = s.districts.filter(func(d): return tiles.get(d.hexId, {}).get("ownerId") == "player")
	s.empire.governors = s.empire.governors.filter(func(g): return not C.lookup(s.districts,g.districtId).is_empty())
	s.empire.hasPrivyCouncil = E.has_building(s,"imperial_senate")
	var bonuses = E.calculate_district_bonuses(s)
	if reset:
		for l in s.legions: l["forcedMarch"] = false
	s.legions = s.legions.map(func(l): return M.stats(l,s,bonuses.alchemy>0))
	if reset:
		for l in s.legions:
			l.movesLeft = l.mobility
			if str(l.get("ownerId", "")) == "player" and int(l.get("size", 0)) > 0 and not bool(l.get("isEmbarked", false)) and not M.is_pure_air_legion(l) and H.is_domestic_hex(tiles.get(l.hexId, {}), "player"):
				l["domesticMovesLeft"] = C.DOMESTIC_MOVE_BONUS
				l["roadMovesLeft"] = C.ROAD_MOVE_BONUS
			else:
				l["domesticMovesLeft"] = 0
				l["roadMovesLeft"] = 0
	if reset and s.has("colonists"):
		s.colonists.movesLeft = 1
	var sue_active := _has_active_officer(s, "egg_char_suethekitten")
	if not (s.get("scouts") is Array):
		s["scouts"] = []
	for sc in s.scouts:
		if not (sc is Dictionary):
			continue
		var mob := C.SCOUT_BASE_MOBILITY + (1 if sue_active else 0)
		var vr := C.SCOUT_VISION_RADIUS + (1 if sue_active else 0)
		sc["mobility"] = mob
		sc["visionRadius"] = vr
		sc["upkeepGold"] = C.SCOUT_UPKEEP_GOLD
		var sc_h: Dictionary = tiles.get(sc.hexId, {})
		if sc_h.is_empty() or not H.can_scout_enter_hex(s, sc_h):
			var cap_hid := _player_capital_hex_id(s)
			if not cap_hid.is_empty():
				March.clear(sc)
				sc["hexId"] = cap_hid
				sc["restMonthsLeft"] = maxi(1, int(sc.get("restMonthsLeft", 0)))
		if reset:
			sc["restMonthsLeft"] = maxi(0, int(sc.get("restMonthsLeft", 0)) - 1)
			sc["movesLeft"] = mob if int(sc.get("restMonthsLeft", 0)) == 0 else 0
		else:
			sc["movesLeft"] = clampi(int(sc.get("movesLeft", mob)), 0, mob)
	_sync_faction_discoveries(s, tiles)
	s.population.military = M.get_total_army_size(s)
	s.reputation = clampi(s.reputation,-100,100)
	s.population.order = clampi(int(s.population.order), 0, 100)
	s.population.civilians = maxi(0,s.population.civilians)
	for f in s.factions: F.update_relation(f)
	var independent = s.factions.filter(func(f): return f.alive and not f.isVassalOfPlayer).size()
	s.empire.hegemonyScore = floori(100*(1-float(independent)/maxi(1,s.factions.size()))) if s.empire.established else 0
	s.previewLedger = E.ledger(s,bonuses)
	s.population.capacity = s.previewLedger.populationCap


static func _active(kind):
	return {"id":kind,"type":kind,"level":1,"monthsLeft":0,"activeLevel":1}

static func _district(id,label,tile,kind,buildings):
	return {"id":id,"name":label,"hexId":tile,"kind":kind,"maxBuildings":6,"buildings":buildings,"governorId":null,"literacy":C.LITERACY_BASE}

static func _start_world_size(config: Dictionary) -> String:
	var size := str(config.get("worldSize", "medium"))
	return size if C.WORLD_SIZE_DEFS.has(size) else "medium"

static func _initial_ai_cap(value: Variant, world_size: String) -> int:
	var limit := int(C.WORLD_SIZE_DEFS[world_size].factions)
	return clampi(int(value), 3, limit) if value is int else limit

static func _store_start_options(state: Dictionary, config: Dictionary, world_size: String) -> void:
	var difficulty := DIFFICULTY.sanitize_difficulty(config.get("difficulty"))
	var scaling := DIFFICULTY.sanitize_scaling(config.get("difficultyScaling"))
	var ai_cap := _initial_ai_cap(config.get("aiFactionCap"), world_size)
	if difficulty != "standard":
		state["difficulty"] = difficulty
	else:
		state.erase("difficulty")
	if scaling != "none":
		state["difficultyScaling"] = scaling
	else:
		state.erase("difficultyScaling")
	for key in ["npcTolerance", "npcExpansion"]:
		var level := DIFFICULTY.sanitize_level(config.get(key))
		if level != "standard":
			state[key] = level
		else:
			state.erase(key)
	if ai_cap != int(C.WORLD_SIZE_DEFS[world_size].factions):
		state["aiFactionCap"] = ai_cap
	else:
		state.erase("aiFactionCap")

static func preview_start(config: Dictionary) -> Dictionary:
	var seed := int(config.get("seed", 42)) & 0xFFFFFFFF
	var size := _start_world_size(config)
	var manor = _name(config.get("manorName", ""), "黑铁庄园")
	var world := H.generate_seeded(config.get("race", "human"), manor, {"rngState": seed}, size, _initial_ai_cap(config.get("aiFactionCap"), size))
	var home: Dictionary = H.find_hex(world.hexes, world.playerStartHexId)
	var preview_tiles: Array[Dictionary] = []
	for hex: Dictionary in world.hexes:
		if H.hex_distance(home, hex) > 3:
			continue
		var known := bool(hex.get("explored", false))
		var owner: Variant = hex.get("ownerId")
		preview_tiles.append({"q": int(hex.q), "r": int(hex.r), "known": known,
			"terrain": str(hex.terrain) if known else "",
			"nodeType": str(hex.nodeType) if known and (owner == null or owner == "player") else "none",
			"isStart": str(hex.id) == str(home.id), "isPlayer": known and owner == "player"})
	return {"startQ": int(home.q), "startR": int(home.r), "previewTiles": preview_tiles, "seed": seed, "hexId": str(home.id), "coastal": H.is_coastal_hex(home, world.hexes),
		"island": str(home.zone) == "islands", "terrain": str(home.terrain), "zone": str(home.zone),
		"place": str(home.name), "factionCount": world.factionCapitals.size(), "worldRadius": int(world.radius)}

const SAVE_VERSION := 6
const DISTRICT_COST := {"gold":40, "wood":15, "stone":10}

static func create_new_game(config: Dictionary) -> Dictionary:
	var initial_seed = int(config.get("seed",42)) & 0xFFFFFFFF
	var race = config.get("race","human")
	var world_size := _start_world_size(config)
	var manor = _name(config.get("manorName",""),"黑铁庄园")
	var registered = config.get("registerHeir",false)
	var s = {"version":SAVE_VERSION,"seed":initial_seed,"rngState":initial_seed,"worldSize":world_size,"turn":1,"year":1952,"month":3,
		"season":"spring","race":race,"manorName":manor,"lordName":_name(config.get("lordName",""),"黑铁领主"),
		"stage":"manor_lord","constructionPower":CONSTRUCTION_MONTHLY.manor_lord,
		"reputation":0,"influence":C.INFLUENCE_START,"empire":{"established":false,"establishedYear":null,
			"establishedMonth":null,"empireName":"","hasPrivyCouncil":false,"imperialLegionCapBonus":0,
			"activeDecree":null,"governors":[],"hegemonyScore":0},
		"resources":C.STARTING_RESOURCES.duplicate(true),
		"market":C.default_market(),
		"autoTrades":{},
		"stocks":C.default_stocks(),
		"exchange":C.default_exchange(),
		"companies":[],
		"tech":Tech.default_state(),
		"taxPolicy":C.default_tax_policy(),
		"heir":{"registered":registered,"name":_name(config.get("heirName",""),"少领主") if registered else "","title":"法定继承人"},
		"population":{"civilians":40 if race=="giant" else 120,"military":40,"capacity":200,"lastGrowth":0,
			"order":75,"consecutiveShortageMonths":0,"consecutiveDeficitMonths":0},
		"roster":[],"tavernCandidates":[],"scouts":[],"pendingEnvoys":[],"pendingEvent":null,"turnActions":[],"lastWorldMoves":[],"magicPurchasedThisMonth":0,
		"fleets":[],"shipOrders":[],"navySerial":0,"admirals":[],"seaRoutes":[],"wars":[],"claims":[],"seenEventIds":[],"chronicles":[],"ending":null,"battleReports":[],"raidWarnings":[]}
	_store_start_options(s, config, world_size)
	var world = H.generate_seeded(race,manor,s,world_size,_initial_ai_cap(config.get("aiFactionCap"),world_size))
	s.hexes = world.hexes
	s["worldRadius"] = int(world.radius)
	var start = world.playerStartHexId
	var village = world.secondHexId
	H.find_hex(s.hexes,start).districtId = "manor"
	H.find_hex(s.hexes,village).districtId = "village"
	s.districts = [_district("manor",manor,start,"manor",[_active("manor_hall"),_active("housing")]),
		_district("village","溪畔村",village,"village",[_active("farm")])]
	s.factions = F.create_initial_factions(world.factionCapitals, race)
	s.legions = [M.new_legion("private","庄园卫队","player",start,{"light_infantry":30,"archer":10})]
	s.legions.append_array(F.create_initial_npc_legions(s.factions,s.hexes))
	Piracy.setup(s)
	Commerce.setup(s)
	_tavern(s)
	_refresh(s,true)
	for f in s.factions:
		f.powerRating = M.get_total_army_size(s, str(f.id))
	if config.get("observer") == true:
		Observer.release_player(s)
		_refresh(s,true)
	return s

static func _check(checks,label,current,required):
	checks.append({"label":label,"current":current,"required":required,"met":current>=required})

static func can_advance_stage(state: Dictionary) -> Dictionary:
	var s = state
	var r = C.STAGE_DEFS[s.stage].get("nextRequirements")
	var next = C.STAGE_ORDER[C.STAGE_DEFS[s.stage].order] if r else null
	var checks = []
	if r:
		_check(checks,"领地",s.hexes.filter(func(h): return h.ownerId=="player").size(),r.minHexes)
		_check(checks,"区块",s.districts.size(),r.minDistricts)
		_check(checks,"军力",M.get_total_army_size(s),r.minArmySize)
		if r.minGoldIncome: _check(checks,"月金收入",E.compute_preview_ledger(s).income.gold,r.minGoldIncome)
		if r.has("minReputation"): _check(checks,"信誉",s.reputation,r.minReputation)
		if r.has("minAlliesOrVassals"):
			var allies = s.factions.filter(func(f): return f.alive and (f.hasAlliance or f.isVassalOfPlayer))
			_check(checks,"盟友或臣属",allies.size(),r.minAlliesOrVassals)
		if r.has("requiredBuilding"):
			_check(checks,C.BUILDING_DEFS[r.requiredBuilding].name,int(E.has_building(s,r.requiredBuilding)),1)
		if next == "emperor": _check(checks,"议事厅",int(E.has_building(s,"council_hall")),1)
	return {"ready":next != null and checks.all(func(c): return c.met),"nextStage":next,"checks":checks}

static func _advance(s,a):
	var info = can_advance_stage(s)
	if not info.nextStage: return _error("已达最高阶段")
	if not info.ready:
		var missing = []
		for c in info.checks:
			if not c.met: missing.append("%s %d/%d" % [c.label,c.current,c.required])
		return _error("、".join(missing))
	s.stage = info.nextStage
	if s.stage == "king":
		for d in s.districts:
			if d.buildings.any(func(b): return b.type=="royal_palace" and b.activeLevel):
				d.kind = "capital"
				break
	if s.stage == "emperor":
		s.empire.merge({"established":true,"establishedYear":s.year,"establishedMonth":s.month,
			"empireName":_name(a.get("empireName",""),s.manorName+"帝国"),"imperialLegionCapBonus":4},true)
		return "建立"+s.empire.empireName+"，解锁枢密院、总督、臣属治理、帝国军团、法令与世界霸权外交"
	return "晋升为"+C.STAGE_DEFS[s.stage].title

# Action handlers return a notice string or a validation error.
static func _error(message):
	return {"error":message}

static func _pay(s,cost):
	if not E.has_resources(s.resources,cost): return false
	E.spend_resources(s.resources,cost)
	return true

static func _at_least(s,stage):
	return C.STAGE_DEFS[s.stage].order >= C.STAGE_DEFS[stage].order

static func get_upgrade_cost(kind,level):
	var info = C.BUILDING_DEFS[kind]
	return E.scaled(info.cost,info.upgradeMult2 if level==2 else info.upgradeMult3)

# 全国共享，开工时一次扣除，最多积存两个月。建造力不参与资源交易、生产和拆除返还。
const CONSTRUCTION_MONTHLY := {
	"manor_lord":6, "regional_lord":9, "duke":12, "king":16, "emperor":20,
}
const CONSTRUCTION_COST := {
	"farm":2, "lumber_camp":2, "quarry":2, "housing":2,
	"iron_mine":3, "coal_mine":3, "stud_farm":3, "market":3, "tavern":3,
	"barracks":3, "archery_range":3, "stable":3,
	"smelter":4, "forge":4, "workshop":4, "alchemy_lab":4, "mana_refinery":4,
	"city_wall":4, "arcane_spire":4, "harvest_circle":4, "manor_hall":4,
	"institute":6, "academy":6, "trade_port":6, "shipyard":6, "trade_center":6, "stock_exchange":6,
	"coastal_battery":6, "lighthouse":4, "naval_academy":6,
	"steelworks":6, "machine_works":6, "griffin_aerie":6, "council_hall":6,
	"steam_plant":8, "mithril_foundry":8, "rune_works":8, "royal_palace":8, "imperial_senate":8,
}
const DISTRICT_EXPANSIONS := {
	6: {"cost":{"gold":300,"wood":80,"stone":100,"metal":30,"tools":15}, "power":8, "months":3, "control":80},
	7: {"cost":{"gold":600,"wood":140,"stone":180,"metal":60,"tools":30}, "power":12, "months":5, "control":90},
}

static func construction_power(s: Dictionary) -> Dictionary:
	var monthly: int = CONSTRUCTION_MONTHLY[s.stage]
	return {"current":int(s.get("constructionPower", monthly)), "monthly":monthly, "cap":monthly * 2}

static func construction_cost(kind: String, level: int = 1) -> int:
	var base: int = CONSTRUCTION_COST[kind]
	if level == 2: return ceili(base * 0.75)
	if level == 3: return ceili(base * 1.25)
	return base

static func construction_lock(s: Dictionary, d: Dictionary, cost: int = 0) -> String:
	if d.is_empty(): return "区块不存在"
	var h := C.lookup(s.hexes, d.hexId)
	if h.get("ownerId") != "player" or h.get("occupierId") != null: return "占领中，工程暂停"
	if cost > 0:
		var current: int = construction_power(s).current
		if current < cost: return "建造力不足（需 %d，现有 %d）" % [cost, current]
	return ""

static func _start_project(s: Dictionary, cost: Dictionary, power: int) -> void:
	E.spend_resources(s.resources, cost)
	s["constructionPower"] = construction_power(s).current - power

static func district_work(_s: Dictionary, d: Dictionary) -> String:
	if d.is_empty(): return ""
	var projects: Array[String] = []
	if d.get("expansionMonths", 0) > 0:
		projects.append("扩建至 %d 槽 · 余 %d 月" % [int(d.maxBuildings) + 1, d.expansionMonths])
	for b in d.buildings:
		if b.monthsLeft > 0:
			projects.append("%s · 余 %d 月" % [C.BUILDING_DEFS[b.type].name, b.monthsLeft])
	return "、".join(projects)

static func expansion_quota(s: Dictionary) -> Dictionary:
	var used := 0
	var pending := 0
	for d in s.districts:
		used += int(d.maxBuildings) - 6
		if d.get("expansionMonths", 0) > 0: pending += 1
	var limit := 6 if s.stage == "emperor" else (3 if s.stage == "king" else 0)
	return {"used":used, "pending":pending, "limit":limit}

static func expansion_lock(s: Dictionary, d: Dictionary) -> String:
	if d.is_empty(): return "区块不存在"
	var quota := expansion_quota(s)
	if quota.limit == 0: return "国王起可扩建"
	if d.maxBuildings >= 8: return "已达 8 槽上限"
	if d.get("expansionMonths", 0) > 0: return "本区正在扩建"
	if quota.used + quota.pending >= quota.limit: return "全国扩建额度已满"
	if d.buildings.size() < d.maxBuildings: return "用满现有建筑槽后可扩建"
	var plan: Dictionary = DISTRICT_EXPANSIONS[d.maxBuildings]
	var reason := construction_lock(s, d, plan.power)
	if not reason.is_empty(): return reason
	if TR.control_of(C.lookup(s.hexes, d.hexId)) < plan.control: return "需控制力 %d" % plan.control
	if not E.has_resources(s.resources, plan.cost): return "扩建资源不足"
	return ""

static func _advance_expansion(d: Dictionary, speed: int) -> bool:
	if d.get("expansionMonths", 0) <= 0: return false
	d.expansionMonths -= speed
	if d.expansionMonths > 0: return false
	d.erase("expansionMonths")
	d.maxBuildings += 1
	return true

static func national_building_lock(s: Dictionary, info: Dictionary) -> String:
	if info.category == "politics" or info.type in ["tavern", "institute"]:
		for d in s.districts:
			if C.lookup(d.buildings, info.type, "type"): return "全国限建 1 座，%s已有或在建" % d.name
	return ""


static func building_lock(s: Dictionary, d: Dictionary, kind: String) -> String:
	if not C.BUILDING_DEFS.has(kind): return "建筑不存在"
	var reason := construction_lock(s, d, construction_cost(kind))
	if not reason.is_empty(): return reason
	if d.buildings.size() >= d.maxBuildings: return "区块槽位已满"
	var b: Dictionary = C.BUILDING_DEFS[kind]
	if not _at_least(s,b.requiredStage) or (b.get("requiresEmpire") and not s.empire.established):
		return "爵位不足"
	if C.race_lacks_building(s.race, kind): return "本族没有骑兵，用不上" + b.name
	var need := Tech.missing_tech(s, b)
	if not need.is_empty(): return "需要科技：" + Tech.tech_name(need)
	if kind == "institute" and d.id != Tech.capital_district(s).get("id"): return "研究院须建在首都区块"
	if b.has("deposit") and H.strategic_resource(C.lookup(s.hexes,d.hexId)) != b.deposit:
		return b.shortEffect
	if b.get("requiresCoastal") and not H.is_coastal_hex(C.lookup(s.hexes, d.hexId), s.hexes):
		return "须建在沿海区块"
	if kind == "shipyard" and not Navy.port(s, d.hexId): return "本区块须有已投产的贸易港或殖民港"
	if kind == "naval_academy" and Navy.yard(s, d.hexId) < 1: return "本港须有已投产的造船厂"
	if b.get("requiredBuilding") and not E.has_building(s,b.requiredBuilding): return "前置建筑尚未投产"
	var national := national_building_lock(s, b)
	if not national.is_empty(): return national
	if b.get("uniquePerDistrict") and C.lookup(d.buildings,kind,"type"): return "本区块已有该建筑"
	if not E.has_resources(s.resources, b.cost): return "资源不足"
	return ""

static func can_start_building(s: Dictionary, d: Dictionary) -> bool:
	if d.buildings.size() >= d.maxBuildings or not construction_lock(s, d).is_empty(): return false
	var current: int = construction_power(s).current
	for kind in C.BUILDING_DEFS:
		if current < construction_cost(kind) or not E.has_resources(s.resources, C.BUILDING_DEFS[kind].cost): continue
		if building_lock(s, d, kind).is_empty(): return true
	return false

static func _build(s,d,kind):
	if not kind is String: return _error("建筑不存在")
	var reason := building_lock(s, d, kind)
	if not reason.is_empty(): return _error(reason)
	var b: Dictionary = C.BUILDING_DEFS[kind]
	var slots = []
	for district in s.districts: slots.append_array(district.buildings)
	_start_project(s, b.cost, construction_cost(kind))
	d.buildings.append({"id":_next_id("slot-",slots),"type":kind,"monthsLeft":b.months,"level":1,"activeLevel":0})
	return d.name+"开建"+b.name

static func _alter(s,a,d):
	var b = C.lookup(d.get("buildings",[]),a.get("buildingId"))
	if not b: return _error("建筑不存在")
	var info = C.BUILDING_DEFS[b.type]
	if a.type=="UPGRADE_BUILDING":
		if b.monthsLeft or b.level>=3: return _error("建筑在施工或已满级")
		var power := construction_cost(b.type, b.level + 1)
		var reason := construction_lock(s, d, power)
		if not reason.is_empty(): return _error(reason)
		var cost: Dictionary = get_upgrade_cost(b.type, b.level + 1)
		if not E.has_resources(s.resources, cost): return _error("资源不足")
		_start_project(s, cost, power)
		b.level += 1
		b.monthsLeft = info.months+b.level-2
		return "升级"+info.name
	if b.type == "trade_port" and C.lookup(s.hexes, d.hexId).get("colony") != "sea":
		if C.lookup(d.buildings, "shipyard", "type"): return _error("须先拆除本港造船厂")
		if s.fleets.any(func(f): return f.hexId == d.hexId): return _error("请先让停泊舰队离港")
	if b.type == "shipyard":
		if C.lookup(d.buildings, "naval_academy", "type"): return _error("须先拆除本港海军学院")
		if s.shipOrders.any(func(o): return o.hexId == d.hexId and o.ownerId == "player"):
			return _error("船厂有未完成的订单")
	if b.type == "naval_academy" and s.shipOrders.any(func(o): return o.hexId == d.hexId and o.ownerId == "player" and Navy.SHIPS[o.type].has("academy")):
		return _error("本港仍在建造需要海军学院的舰船")
	d.buildings.erase(b)
	if b.type=="manor_hall" and b.activeLevel and not E.has_building(s,b.type): return _error("须保留最后一座已投产府邸")
	var invested = E.add_resources(C.empty_resources(),info.cost)
	for level in range(2,int(b.level)+1): E.add_resources(invested,get_upgrade_cost(b.type,level))
	for k in ["wood","stone","metal"]: s.resources[k] += floori(invested[k]/2.0)
	return "拆除"+info.name+"，回收半数木材、石料和金属"

static func _has_active_officer(s: Dictionary, char_id: String) -> bool:
	var c = C.lookup(s.get("roster", []), char_id)
	return not c.is_empty() and int(c.get("injuredMonthsLeft", 0)) == 0

static func _officer_error(s,id):
	var c = C.lookup(s.roster,id)
	if not c or c.injuredMonthsLeft: return "人物不在任或仍在养伤"
	if C.lookup(s.legions,id,"commanderId") or C.lookup(s.empire.governors,id,"characterId"): return "人物已任职"
	return ""

static func _capacity(l, s):
	return M.get_legion_capacity(l, s)

static func _clean_holders(raw: Variant) -> Dictionary:
	var out := {}
	if raw is Dictionary:
		for fid in (raw as Dictionary).keys():
			var v := int((raw as Dictionary)[fid])
			if v > 0:
				out[str(fid)] = mini(v, C.FOREIGN_STAKE_MAX)
	return out

static func _trim_foreign_holders(co: Dictionary) -> void:
	# 公众持股缩减后，外资持股不得超过公众持股：从持股最多的势力起按 5% 递减
	var fh: Dictionary = co.get("foreignHolders", {}) if co.get("foreignHolders", {}) is Dictionary else {}
	var total := 0
	for v in fh.values():
		total += int(v)
	while total > int(co.get("publicPct", 0)) and not fh.is_empty():
		var top := ""
		for fid in fh.keys():
			if top == "" or int(fh[fid]) > int(fh[top]):
				top = str(fid)
		var cut := mini(int(fh[top]), mini(C.FOREIGN_STAKE_STEP, total - int(co.get("publicPct", 0))))
		fh[top] = int(fh[top]) - cut
		total -= cut
		if int(fh[top]) <= 0:
			fh.erase(top)
	co["foreignHolders"] = fh

static func _count(n):
	return (n is int or n is float) and is_finite(n) and n>=0 and n<=9007199254740991 and int(n)==n

static func _has_hostile_legion(s: Dictionary, hex_id: String) -> bool:
	for l in s.legions:
		if not l.has("fleetId") and l.hexId == hex_id and l.ownerId != "player" and l.size > 0:
			return true
	return false

# 需要交战才能进入的地块：他国/游匪领土、无主之地的残余守军或敌军驻扎；无主空地可直接通行
static func _is_hostile_step(s: Dictionary, h: Dictionary) -> bool:
	var owner_v: Variant = h.get("ownerId", null)
	var ctrl := W.controller_of(h)
	if not ctrl.is_empty() and ctrl != "player":
		return true
	if owner_v == null and int(h.get("garrisonPower", 0)) > 0:
		return true
	return _has_hostile_legion(s, str(h.get("id", "")))


# 地块实控方若为未与我方交战的外邦则不可进入
static func _war_gate(s: Dictionary, h: Dictionary) -> String:
	if str(h.get("ownerId")).begins_with("caravan-"): return "中立行商受保护，军团不可进入"
	var ctrl := W.controller_of(h)
	var enemy := C.lookup(s.factions, ctrl)
	if not enemy.is_empty() and not W.at_war(s, "player", ctrl):
		if not W.player_war_with(s, ctrl).is_empty():
			return "外交博弈尚未破裂，暂不可越境"
		return "须先对该势力制造宣称并经外交博弈开战"
	return ""

static func _move(s, l, id, tiles: Dictionary):
	if l.has("fleetId"): return _error("军团已登船，请指挥承运舰队")
	var origin: Dictionary = tiles.get(l.hexId, {})
	var h: Dictionary = tiles.get(id, {})
	if not l.size or H.legion_total_moves_left(l)<=0: return _error("军团无人或机动不足")
	if not origin or not h or H.hex_distance(origin,h)!=1: return _error("请选择相邻六边形格")
	var embarked := bool(l.get("isEmbarked", false))
	var pure_air := M.is_pure_air_legion(l)
	if h.terrain == "ocean":
		if int(l.movesLeft) <= 0:
			return _error("基础机动不足以入海或跨海")
		l["domesticMovesLeft"] = 0
		l["roadMovesLeft"] = 0
		if pure_air:
			l.movesLeft = maxi(0, int(l.movesLeft) - 1)
			l.hexId = h.id
			H.reveal(s.hexes, h, 2, tiles)
			return "空军编队飞越%s" % h.name
		if not l.get("legacyVoyage", false):
			return _error("陆军须在港口登上同港舰队。" + TR.port_hint(s, origin, tiles))
		l.movesLeft -= 1
		l.hexId = h.id
		H.reveal(s.hexes, h, 2, tiles)
		return "旧航次续航至%s，靠岸后须另行登船" % h.name
	var gate := _war_gate(s, h)
	if not gate.is_empty(): return _error(gate)
	var enemy = C.lookup(s.factions,W.controller_of(h))
	var step_cost := H.get_step_move_cost(h, l)
	var cur_m := maxi(0, int(l.get("movesLeft", 0)))
	var cur_d := maxi(0, int(l.get("domesticMovesLeft", 0)))
	var cur_r := maxi(0, int(l.get("roadMovesLeft", 0)))
	var mob := maxi(1, int(l.get("mobility", 1)))
	var bud := H.consume_step_budget(cur_m, cur_d, cur_r, h, l, cur_m >= mob)
	if not bool(bud.ok):
		return _error("剩余机动不足以进入该地形（需 %d 机动）" % step_cost)
	var pre_vision = H.compute_player_vision(s, tiles)
	var has_hostile = _is_hostile_step(s, h)
	var is_ambushed = has_hostile and not pre_vision.visible.has(h.id)
	var from_sea := embarked and not pure_air and str(origin.get("terrain", "")) == "ocean"
	var was_raider_camp = h.ownerId == "raiders"
	l.movesLeft = int(bud.m)
	l["domesticMovesLeft"] = int(bud.d)
	l["roadMovesLeft"] = int(bud.r)
	var reveal_radius = 3 if l.get("commanderId") == "egg_char_suethekitten" and _has_active_officer(s, "egg_char_suethekitten") else 2
	H.reveal(s.hexes, h, reveal_radius, tiles)
	var report = ("跨海登陆" if from_sea else "进驻")+h.name
	if has_hostile:
		var battle = F.invade(s,l,h,C.roll.bind(s),is_ambushed,from_sea)
		if not battle.won: return battle.summary
		report = battle.summary
		if was_raider_camp:
			s.resources.gold += 25
			s.reputation += 2
			report += "，清剿游匪营寨缴获 25 金"
		else:
			s.reputation += 3 if enemy else 1
	else: l.hexId = h.id
	if embarked:
		l["isEmbarked"] = false
		l.erase("legacyVoyage")
		l.movesLeft = 0
		l["landedTurn"] = s.turn
	l["marchTargetHexId"] = null
	if h.nodeType=="ancient_ruin" and not h.get("ruinExplored"):
		h.ruinExplored = true
		s.resources.relics += 1
		s.resources.manaCrystal += 6
		report += "，发现古代遗物与魔晶原石"
	return report

static func preview_march(s: Dictionary, kind: String, id: String, target: String, via: Array = [], ctx: Dictionary = {}) -> Dictionary:
	return March.preview(s, kind, id, target, via, ctx)


static func _plan_march(s: Dictionary, kind: String, id: String, target: String, via: Variant = []) -> Variant:
	if not via is Array: return _error("途经点无效")
	var plan := preview_march(s, kind, id, target, via)
	if plan.has("error"): return plan
	var u := March.unit(s, kind, id)
	u["march"] = plan.path
	var tiles := TR.hex_index(s)
	var note := _advance_march(s, kind, u, tiles)
	if not note.is_empty(): return note
	var destination: String = tiles[target].name if tiles[target].explored else "未探索地块"
	return "%s正在前往%s，余 %d 格" % [u.get("name", "殖民队"), destination, u.march.size()]


static func _march_legions(s: Dictionary, a: Dictionary) -> Variant:
	var ids = a.get("legionIds")
	if not ids is Array or ids.is_empty(): return _error("请先选择军团")
	var seen := {}
	var notes: Array[String] = []
	var moved := false
	for id in ids:
		if seen.has(id): continue
		seen[id] = true
		var result = _plan_march(s, "legion", str(id), str(a.get("targetHexId", "")))
		if result is Dictionary:
			notes.append("%s%s" % [March.unit(s, "legion", str(id)).get("name", "军团"), result.error])
		else:
			moved = true
			notes.append(result)
	var note := "；".join(notes)
	return note if moved else _error(note)


static func _cancel_march(s: Dictionary, a: Dictionary) -> Variant:
	var kind := str(a.get("unitKind", "legion"))
	var ids = [a.unitId] if a.has("unitId") else a.get("legionIds", [a.get("legionId")])
	if not ids is Array: return _error("请选择行军中的队伍")
	var cleared := 0
	for id in ids:
		var u := March.unit(s, kind, str(id))
		if u.has("march") or u.has("seaPlan") or u.get("marchTargetHexId") != null:
			March.clear(u)
			cleared += 1
	if cleared <= 0: return _error("所选队伍没有行军计划")
	return "已取消 %d 支队伍的行军计划" % cleared


static func _joint_attack(s: Dictionary, a: Dictionary) -> Variant:
	var target_id := str(a.get("targetHexId", ""))
	var tiles := TR.hex_index(s)
	var h: Dictionary = tiles.get(target_id, {})
	if h.is_empty() or str(h.get("terrain", "")) == "ocean":
		return _error("请选择有效的陆地目标")
	var gate := _war_gate(s, h)
	if not gate.is_empty():
		return _error(gate)
	var enemy := C.lookup(s.factions, W.controller_of(h))
	var raw_ids = a.get("legionIds", [])
	if not (raw_ids is Array):
		return _error("请先选择参战军团")
	var seen := {}
	var attackers: Array = []
	for lid_var in raw_ids:
		var lid := str(lid_var)
		if seen.has(lid):
			continue
		seen[lid] = true
		var l := C.lookup(_armies(s), lid)
		if l.is_empty():
			return _error("参战军团不存在")
		if l.has("fleetId"): return _error("已登船军团只能随舰队发起登陆")
		if l.get("legacyVoyage", false): return _error("旧航次请单独靠岸，无法参加陆上总攻")
		var lh: Dictionary = tiles.get(l.hexId, {})
		if int(l.get("size", 0)) <= 0 or int(l.get("movesLeft", 0)) <= 0:
			return _error("%s兵力或机动不足，无法参战" % str(l.get("name", lid)))
		if lh.is_empty() or H.hex_distance(lh, h) != 1:
			return _error("%s未与目标格相邻，无法参与总攻" % str(l.get("name", lid)))
		if not H.can_legion_enter_step(l, h):
			return _error("%s剩余机动不足以进入目标地形" % str(l.get("name", lid)))
		attackers.append(l)
	if attackers.size() < 2:
		return _error("联合总攻至少需要 2 支相邻军团")
	if attackers.size() > C.JOINT_ATTACK_MAX_LEGIONS:
		return _error("单次联合总攻最多投入 %d 支军团" % C.JOINT_ATTACK_MAX_LEGIONS)
	var pre_vision := H.compute_player_vision(s, tiles)
	var is_ambushed: bool = not pre_vision.visible.has(h.id)
	var was_raider_camp := str(h.get("ownerId", "")) == "raiders"
	for l_var in attackers:
		var l: Dictionary = l_var
		l.movesLeft = maxi(0, int(l.movesLeft) - maxi(1, H.get_step_move_cost(h, l)))
		l["domesticMovesLeft"] = 0
		l["roadMovesLeft"] = 0
		March.clear(l)
	H.reveal(s.hexes, h, 2, tiles)
	var battle := F.invade_joint(s, attackers, h, C.roll.bind(s), is_ambushed)
	var report := str(battle.summary)
	if bool(battle.won):
		if was_raider_camp:
			s.resources.gold += 25
			s.reputation += 2
			report += "，清剿游匪营寨缴获 25 金"
		else:
			s.reputation += 3 if not enemy.is_empty() else 1
		if h.nodeType == "ancient_ruin" and not h.get("ruinExplored"):
			h.ruinExplored = true
			s.resources.relics += 1
			s.resources.manaCrystal += 6
			report += "，发现古代遗物与魔晶原石"
	return report

# 只沿确认的路线逐格推进。复用手动移动，先拦下所有可能触发战斗的格子。
static func _advance_march(s: Dictionary, kind: String, u: Dictionary, tiles: Dictionary) -> String:
	var route: Array = u.march
	var name := str(u.get("name", "殖民队"))
	March.clear(u)
	while true:
		var here: Dictionary = tiles[u.hexId]
		var danger := March.danger(s, here, tiles)
		if not danger.is_empty(): return "行军中止 · %s停在%s，%s" % [name, here.name, danger]
		if route.is_empty(): return "行军抵达 · %s已抵达%s" % [name, here.name]
		var h: Dictionary = tiles[route[0]]
		if kind == "colonists" and here.terrain != "ocean" and h.terrain == "ocean":
			if not Navy.port(s, here.id, "player", tiles):
				return "行军中止 · 港口已不可用。" + TR.port_hint(s, here, tiles)
			if ControlSea.blocked(s, here.id):
				return "行军中止 · %s正被封锁，请先解围" % here.name
			# 抵港即停，留下规划好的后续航线，等待玩家亲自确认出海首格。
			u["seaPlan"] = route
			return "殖民队抵达%s。请点「集结入海」，确认首格后支付 %d 金" % [here.name, TR.SEA_FARE]
		# 机动耗尽时不再试探视野外的下一格。
		var ready := false
		match kind:
			"legion": ready = H.can_legion_enter_step(u, h)
			"scout": ready = u.movesLeft >= H.get_scout_step_cost(h)
			"colonists": ready = u.movesLeft > 0
		if not ready and not H.compute_player_vision(s, tiles).visible.has(h.id): break
		var reason := March.blocked(s, kind, u, h)
		if H.hex_distance(here, h) != 1: reason = "队伍位置变更"
		if kind == "colonists" and u.people - TR.colony_loss(h) < TR.SETTLE_MIN: reason = "继续移动将不足以建点"
		if not reason.is_empty(): return "行军中止 · %s停在%s，%s" % [name, here.name, reason]
		if not ready: break
		var result: Variant
		match kind:
			"legion":
				result = _move(s, u, h.id, tiles)
				if u.size <= 0: return "行军中止 · " + str(result)
				if "；" in str(result): s.turnActions.append(result)
			"scout":
				result = _act(s, {"type":"MOVE_SCOUT", "scoutId":u.id, "targetHexId":h.id})
			"colonists":
				result = _act(s, {"type":"MOVE_COLONISTS", "targetHexId":h.id})
		if result is Dictionary: return "行军中止 · %s停在%s，%s" % [name, here.name, result.error]
		if kind == "colonists" and (not s.has("colonists") or u.hexId != h.id): return "行军中止 · " + str(result)
		route.pop_front()
	u["march"] = route
	if kind == "legion": u.marchTargetHexId = route.back()
	return ""


# 在 NPC 行动前记住出发点，避免队伍被击退、遣返后沿旧路线继续走。
static func _march_orders(s: Dictionary) -> Array:
	var orders := []
	for kind in ["legion", "scout", "colonists"]:
		var units: Array = _armies(s) if kind == "legion" else (s.scouts if kind == "scout" else [s.get("colonists", {})])
		for u: Dictionary in units:
			if u.has("march") or u.get("marchTargetHexId") != null:
				orders.append({"kind":kind, "id":u.get("id", "colonists"), "name":u.get("name", "殖民队"), "origin":u.hexId})
	return orders


static func _step_auto_marches(s: Dictionary, orders: Array, ledger: Dictionary) -> void:
	if orders.is_empty(): return
	var tiles := TR.hex_index(s)
	var notices := []
	# 即使守住原位且敌军已退，刚遭到袭击的队伍也应等候玩家重新下令。
	var attacked := {}
	for report: Dictionary in s.battleReports:
		if report.get("turn") == s.turn - 1 and report.attacker.ownerId != "player":
			attacked[report.hexId] = true
	for order: Dictionary in orders:
		var u := March.unit(s, order.kind, order.id)
		var note := ""
		if u.is_empty() or u.hexId != order.origin or u.get("size", 1) <= 0 or u.get("restMonthsLeft", 0) > 0:
			March.clear(u)
			note = "行军中止 · %s已离开原位或无法行动" % order.name
		elif attacked.has(u.hexId):
			March.clear(u)
			note = "行军中止 · %s驻地遭袭，请重新下令" % order.name
		elif not u.has("march"):
			# 仅有目标、没有逐格路线：重新规划
			var plan := preview_march(s, order.kind, order.id, str(u.get("marchTargetHexId", "")))
			if plan.has("error"):
				March.clear(u)
				note = "行军中止 · %s，%s" % [order.name, plan.error]
			else:
				u["march"] = plan.path
		if note.is_empty():
			note = _advance_march(s, order.kind, u, tiles)
		if not note.is_empty(): notices.append(note)
	if not notices.is_empty():
		ledger["marchNotices"] = notices
		ledger.actionsTaken.append_array(notices)


static func split_issue(s: Dictionary, source: Dictionary, kind: String, count: int, id: String) -> String:
	if source.is_empty() or source.ownerId != "player" or source.isEmbarked: return "请选择己方尚未登船的军团"
	if not Navy.port(s, source.hexId): return "请先到己方有效港口分兵"
	if kind not in C.UNIT_TYPES or count <= 0: return "请选择兵种和分兵人数"
	if source.units[kind] < count or source.size <= count: return "该兵种人数不足或原军团无人留守"
	var target := C.lookup(_armies(s), id)
	if id.is_empty():
		if _armies(s).size() >= C.STAGE_DEFS[s.stage].maxLegions + s.empire.imperialLegionCapBonus: return "军团数量已满，可调入同港军团"
	elif not target or target.id == source.id or target.isEmbarked or target.hexId != source.hexId:
		return "请选择同港另一支尚未登船的陆军"
	if int(target.get("size", 0)) + count > M.get_legion_capacity(target, s): return "调入后超出目标军团编制"
	return ""


static func _split_at_port(s: Dictionary, a: Dictionary, source: Dictionary) -> Variant:
	if not _count(a.get("count")): return _error("分兵人数须为正整数")
	var kind := str(a.get("unitType", ""))
	var count := int(a.count)
	var id := str(a.get("targetLegionId", ""))
	var reason := split_issue(s, source, kind, count, id)
	if not reason.is_empty(): return _error(reason)
	var target := C.lookup(_armies(s), id)
	if id.is_empty():
		target = M.new_legion(_next_id("legion-", s.legions), source.name.left(22) + "分队", "player", source.hexId, {})
		s.legions.append(target)
	# 舰船不自动拆军。手动调入时继承最少机动，不能借换队刷新急行军。
	for key in Navy.MOVE_KEYS:
		target[key] = source[key] if target.size == 0 else mini(target[key], source[key])
	for key in ["morale", "organization"]:
		target[key] = roundi(float(target[key] * target.size + source[key] * count) / (target.size + count))
	if source.forcedMarch: target.forcedMarch = true
	if source.get("landedTurn") == s.turn: target["landedTurn"] = s.turn
	source.units[kind] -= count
	target.units[kind] += count
	March.clear(source)
	March.clear(target)
	if source.get("autoReplenish", false):
		source.autoReplenishTarget[kind] = maxi(source.units[kind], int(source.autoReplenishTarget.get(kind, 0)) - count)
	if target.get("autoReplenish", false):
		target.autoReplenishTarget[kind] = maxi(target.units[kind], int(target.autoReplenishTarget.get(kind, 0)))
	var fresh := mini(count, int(s.get("muster", {}).get("%s|%s" % [source.id, kind], {}).get("fresh", 0)))
	if fresh > 0:
		var unit := C.unit_def(kind, s.race)
		_note_muster(s, source, unit, -fresh)
		_note_muster(s, target, unit, fresh)
	return "%s调出 %d 名%s至%s" % [source.name, count, C.unit_def(kind, s.race).name, target.name]


static func _army_action(s,a):
	var l = C.lookup(_armies(s),a.get("legionId"))
	if not l: return _error("军团不存在")
	if a.type=="RENAME_LEGION":
		var raw_name: Variant = a.get("name")
		if not raw_name is String: return _error("军团名称必须是文字")
		for i in raw_name.length():
			var code: int = raw_name.unicode_at(i)
			if code < 32 or (code >= 127 and code <= 159) or code == 0x2028 or code == 0x2029:
				return _error("军团名称不能包含换行或控制字符")
		var new_name: String = raw_name.strip_edges()
		if new_name.is_empty() or new_name.length() > LEGION_NAME_MAX_LENGTH:
			return _error("军团名称须为 1–%d 个字符" % LEGION_NAME_MAX_LENGTH)
		var old_name: String = l.name
		l.name = new_name
		return "%s改名为「%s」" % [old_name, new_name]
	if l.has("fleetId"): return _error("军团已登船，须先卸载才能独立行动或调整编制")
	if l.get("legacyVoyage", false) and a.type != "MOVE_OR_ATTACK_LEGION": return _error("旧航次请先靠岸")
	if a.type == "SPLIT_AT_PORT": return _split_at_port(s, a, l)
	if a.type=="SET_LEGION_REPLENISH_LIMIT":
		var limit: Variant = a.get("limit")
		if not _valid_auto_replenish_limit(limit): return _error("月度补员上限必须为 %d–%d 之间的整数" % [1, AUTO_REPLENISH_MAX_LIMIT])
		l["autoReplenishLimit"] = int(limit)
		return "%s：月度自动补员上限设为 %d 人" % [l.name, int(limit)]
	if a.type=="SET_REPLENISH_TARGET":
		if not bool(l.get("autoReplenish", false)): return _error("请先开启自动补员")
		var goal: Variant = a.get("count")
		var kind := str(a.get("unitType", ""))
		if not kind in C.UNIT_TYPES or not _count(goal): return _error("补员目标无效")
		if int(goal) < int(l.units[kind]): return _error("补员目标不能低于现有人数")
		var u := C.unit_def(kind, s.race)
		if int(goal) > int(l.units[kind]):
			var locked := unit_lock(s, u)
			if not locked.is_empty(): return _error(locked)
		var wanted := int(goal)
		for k in C.UNIT_TYPES:
			if k != kind: wanted += maxi(int(l.units[k]), int(l.autoReplenishTarget.get(k, 0)))
		if wanted > _capacity(l, s) and int(goal) > int(l.autoReplenishTarget.get(kind, 0)): return _error("补员目标合计超出军团编制")
		l.autoReplenishTarget[kind] = int(goal)
		return "%s：%s补员目标设为 %d 人" % [l.name, u.name, int(goal)]
	if a.type=="SET_LEGION_AUTO_REPLENISH":
		var enabled: Variant = a.get("enabled")
		if not enabled is bool: return _error("自动补员设置无效")
		if enabled and not bool(l.get("autoReplenish", false)):
			l["autoReplenishTarget"] = l.units.duplicate(true)
		elif not enabled:
			l.erase("autoReplenishTarget")
		l["autoReplenish"] = enabled
		return str(l.name) + ("：开启自动补员" if enabled else "：关闭自动补员")
	if a.type=="ASSIGN_COMMANDER":
		var id = a.get("characterId")
		if id and id!=l.commanderId:
			var error = _officer_error(s,id)
			if error: return _error(error)
		l.commanderId = id
		return l.name+"调整指挥官"
	if a.type=="MOVE_OR_ATTACK_LEGION":
		March.clear(l)
		return _move(s, l, a.get("targetHexId"), TR.hex_index(s))
	if a.type=="FORCED_MARCH":
		if l.get("landedTurn") == s.turn: return _error("本月刚刚登陆，须休整至下月")
		if not l.size: return _error("军团尚无兵员")
		if bool(l.get("forcedMarch", false)): return _error("该军团本月已执行过急行军")
		if int(l.get("organization", 100)) < C.FORCED_MARCH_MIN_ORG:
			return _error("军团组织度过低（需至少 %d%%），请先休整" % C.FORCED_MARCH_MIN_ORG)
		var org_cost := M.get_forced_march_org_cost(str(s.race))
		l["forcedMarch"] = true
		l["organization"] = maxi(0, int(l.get("organization", 100)) - org_cost)
		l["movesLeft"] = int(l.get("movesLeft", 0)) + C.FORCED_MARCH_BONUS_MOVES
		return "%s急行军：本月机动+%d，组织度-%d%%（遇伏/遇袭将陷劣势）" % [l.name, C.FORCED_MARCH_BONUS_MOVES, org_cost]
	var u = C.unit_def(str(a.get("unitType", "")), str(s.race))
	if not u or not _count(a.get("count")) or not a.count: return _error("人数必须是正整数")
	var n = int(a.count)
	if a.type=="DISBAND_UNITS":
		if l.units[u.type]<n: return _error("兵力不足")
		l.units[u.type] -= n
		s.population.civilians += n
		var refund := _note_muster(s, l, u, -n)
		if refund > 0: E.add_resources(s.resources, _refund_of(u, refund))
		if bool(l.get("autoReplenish", false)):
			var target: Dictionary = l.get("autoReplenishTarget", {})
			target[u.type] = maxi(int(l.units[u.type]), int(target.get(u.type, 0)) - n)
			l["autoReplenishTarget"] = target
		if not M.size_of(l.units): s.legions.erase(l)
		return "遣散%d名%s" % [n,u.name] + ("，退回 %d 人的征募花费" % refund if refund > 0 else "")
	if a.type=="REEQUIP_UNITS": return _reequip(s, l, u, str(a.get("toType", "")), n)
	var issue := _recruit_issue(s, l, u, n)
	if not issue.is_empty(): return _error(issue)
	_recruit_units(s, l, u, n)
	_note_muster(s, l, u, n)
	if bool(l.get("autoReplenish", false)):
		var target: Dictionary = l.get("autoReplenishTarget", {})
		target[u.type] = maxi(int(l.units[u.type]), int(target.get(u.type, 0)))
		l["autoReplenishTarget"] = target
	return "招募%d名%s" % [n,u.name]


# 本月逐次点击的征募与遣散合并成一条政令，并记下可退款的新兵人数。返回本次遣散中可退款的人数。
static func _note_muster(s: Dictionary, l: Dictionary, u: Dictionary, delta: int) -> int:
	var book: Dictionary = s.get_or_add("muster", {})
	var key := "%s|%s" % [l.id, u.type]
	var row: Dictionary = book.get_or_add(key, {"net": 0, "fresh": 0, "line": ""})
	var refund := 0
	if delta < 0:
		refund = mini(-delta, int(row.fresh))
		row.fresh = int(row.fresh) - refund
	else:
		row.fresh = int(row.fresh) + delta
	row.net = int(row.net) + delta
	s.turnActions.erase(row.line)
	row.line = "" if row.net == 0 else "%s%s%d名%s" % [l.name, "招募" if row.net > 0 else "遣散", absi(row.net), u.name]
	if not row.line.is_empty(): s.turnActions.append(row.line)
	return refund


static func _refund_of(u: Dictionary, n: int) -> Dictionary:
	var out := {}
	for k in u.recruitCost: out[k] = floori(float(u.recruitCost[k]) * n)
	return out


# 本月招募、尚可全额退款的人数
static func refundable(s: Dictionary, l: Dictionary, unit_type: String) -> int:
	var row: Dictionary = s.get("muster", {}).get("%s|%s" % [l.id, unit_type], {})
	return mini(int(row.get("fresh", 0)), int(l.units.get(unit_type, 0)))


# 换装、战损后剩余人数可能少于登记的新兵
static func _trim_muster(s: Dictionary) -> void:
	for key: String in s.get("muster", {}):
		var parts := key.rsplit("|", true, 1)
		var l := C.lookup(s.legions, parts[0])
		s.muster[key].fresh = mini(int(s.muster[key].fresh), int(l.get("units", {}).get(parts[1], 0)))


# 某大类的默认招募兵种：玩家指定且仍可招的优先，否则取第一个可招的；全都不可招时为空串
static func default_unit(s: Dictionary, category: String) -> String:
	var list: Array = C.UNIT_CATEGORIES.get(category, [])
	var chosen := str(s.get("defaultUnits", {}).get(category, ""))
	if chosen in list and unit_lock(s, C.unit_def(chosen, s.race)).is_empty(): return chosen
	for k in list:
		if unit_lock(s, C.unit_def(k, s.race)).is_empty(): return k
	return ""


# 目前最多还能征募多少人（不超过 limit）
static func max_recruit(s: Dictionary, l: Dictionary, u: Dictionary, limit: int = 100000) -> int:
	var low := 0
	var high := mini(limit, int(s.population.civilians))
	while low < high:
		var mid := (low + high + 1) >> 1
		if _recruit_issue(s, l, u, mid).is_empty(): low = mid
		else: high = mid - 1
	return low


# 兵种尚不能征募的原因（种族、科技、爵位、建筑），空串表示已解锁
static func unit_lock(s: Dictionary, u: Dictionary) -> String:
	if C.race_lacks_unit(s.race, u.type): return "本族没有这一兵种"
	var need := Tech.missing_tech(s, u)
	if not need.is_empty(): return "需要科技：" + Tech.tech_name(need)
	if not _at_least(s, u.requiredStage): return "爵位不足"
	if E.has_building(s, u.requiredBuilding) or (u.type == "light_infantry" and E.has_building(s, "barracks")): return ""
	return "需要建筑：" + str(C.BUILDING_DEFS[u.requiredBuilding].name)


# 换装差价：新旧招募花费逐项相减，已有的不退
static func reequip_cost(from: Dictionary, to: Dictionary) -> Dictionary:
	var out := {}
	for k in to.recruitCost:
		var extra: float = float(to.recruitCost[k]) - float(from.recruitCost.get(k, 0))
		if extra > 0.0: out[k] = extra
	return out


# 可换装的新型号：本族有、且已解锁
static func reequip_options(s: Dictionary, unit_type: String) -> Array:
	return C.REEQUIP_PATHS.get(unit_type, []).filter(func(k): return unit_lock(s, C.unit_def(k, s.race)).is_empty())


static func _reequip(s: Dictionary, l: Dictionary, from: Dictionary, to_type: String, n: int) -> Variant:
	if to_type not in C.REEQUIP_PATHS.get(from.type, []): return _error("不能这样换装")
	var to: Dictionary = C.unit_def(to_type, s.race)
	var locked := unit_lock(s, to)
	if not locked.is_empty(): return _error(locked)
	var issue := M.unit_limit_issue(s, to, n)
	if not issue.is_empty(): return _error(issue)
	if int(l.units[from.type]) < n: return _error("兵力不足")
	if bool(l.get("isEmbarked", false)) or M.get_supply_zone(l, s).zone != "domestic": return _error("须在本国领地内换装")
	if not _pay(s, E.scaled(reequip_cost(from, to), n)): return _error("资源不足")
	l.units[from.type] -= n
	l.units[to_type] += n
	if bool(l.get("autoReplenish", false)):
		var target: Dictionary = l.autoReplenishTarget
		target[to_type] = maxi(int(l.units[to_type]), int(target.get(to_type, 0)) + n)
		target[from.type] = maxi(int(l.units[from.type]), int(target.get(from.type, 0)) - n)
	# 重新操练：当月不再行动；同月多次换装只扣一次组织度
	March.clear(l)
	for key in ["movesLeft", "domesticMovesLeft", "roadMovesLeft"]: l[key] = 0
	if int(l.get("reequipTurn", 0)) != int(s.turn):
		l["organization"] = maxi(0, int(l.organization) - C.REEQUIP_ORG_COST)
		l["reequipTurn"] = int(s.turn)
	return "%s：%d名%s换装为%s" % [l.name, n, from.name, to.name]


static func _recruit_issue(s: Dictionary, l: Dictionary, u: Dictionary, n: int) -> String:
	if l.get("isEmbarked", false) or (M.is_pure_air_legion(l) and C.lookup(s.hexes, l.hexId).terrain == "ocean"):
		return "请先返回陆地再征募"
	if s.population.civilians<n or M.size_of(l.units)+n>_capacity(l, s): return "人口不足或超出编制"
	var fl = M.get_force_limit(s)
	if fl.current+n>fl.hardCap: return "超出全军最大动员极限（%d/%d）" % [fl.current+n, fl.hardCap]
	var locked := unit_lock(s, u)
	if not locked.is_empty(): return locked
	var issue := M.unit_limit_issue(s, u, n)
	if not issue.is_empty(): return issue
	if not E.has_resources(s.resources,E.scaled(u.recruitCost,n)): return "资源不足"
	return ""


static func _recruit_units(s: Dictionary, l: Dictionary, u: Dictionary, n: int) -> void:
	E.spend_resources(s.resources,E.scaled(u.recruitCost,n))
	if not M.size_of(l.units): l.movesLeft = 4
	l.units[u.type] += n
	s.population.civilians -= n


static func _valid_auto_replenish_limit(value: Variant) -> bool:
	return _count(value) and int(value) >= 1 and int(value) <= AUTO_REPLENISH_MAX_LIMIT


static func _step_auto_replenish(s: Dictionary, ledger: Dictionary) -> bool:
	var recruited_any := false
	for l: Dictionary in _armies(s):
		if not bool(l.get("autoReplenish", false)) or bool(l.get("isEmbarked", false)):
			continue
		var target: Dictionary = l.get("autoReplenishTarget", {})
		var supply: Dictionary = M.get_supply_zone(l, s)
		if supply.zone != "domestic": continue
		var budget := clampi(int(l.get("autoReplenishLimit", AUTO_REPLENISH_DEFAULT_LIMIT)), 1, AUTO_REPLENISH_MAX_LIMIT)
		var total := 0
		var counts: PackedStringArray = []
		for unit_type: String in C.UNIT_TYPES:
			if budget == 0: break
			var shortage := clampi(int(target.get(unit_type, 0)) - int(l.units.get(unit_type, 0)), 0, budget)
			if shortage == 0: continue
			var u: Dictionary = C.unit_def(unit_type, str(s.race))
			var n := max_recruit(s, l, u, shortage)
			if n == 0: continue
			_recruit_units(s, l, u, n)
			s.population.military += n
			for key: String in u.recruitCost:
				var spent := ceili(float(u.recruitCost[key]) * n)
				ledger.consumption[key] = int(ledger.consumption.get(key, 0)) + spent
				ledger.net[key] = int(ledger.net.get(key, 0)) - spent
			budget -= n
			total += n
			counts.append("%d名%s" % [n, u.name])
		if total > 0:
			ledger.actionsTaken.append("%s自动补员：%s" % [l.name, "、".join(counts)])
			recruited_any = true
	if recruited_any:
		ledger["populationEnd"] = s.population.civilians
	return recruited_any

# 以就绪的宣称发难：进入外交博弈，双方调兵，期满未让步即开战
static func _press_claim(s: Dictionary, fid: String) -> Variant:
	var check := W.check_press_claim(s, fid)
	if not bool(check.ok): return _error(str(check.reason))
	var f := C.lookup(s.factions, fid)
	var claim := W.ready_claim(s, fid)
	var had_nap := int(f.get("nonAggressionMonths", 0)) > 0
	f.hasTradePact = false
	f.hasScoutTransit = false
	f.nonAggressionMonths = 0
	f.opinion = int(f.opinion) - C.PLAY_OPINION_HIT
	if had_nap:
		s.reputation = int(s.reputation) - 20
	s.claims.erase(claim)
	s.pendingEnvoys = s.pendingEnvoys.filter(func(ev): return str(ev.get("factionId", "")) != fid)
	var cap_id := _player_capital_hex_id(s)
	for sc in s.get("scouts", []):
		if sc is Dictionary:
			var sch := C.lookup(s.hexes, str(sc.get("hexId", "")))
			if not sch.is_empty() and str(sch.get("ownerId", "")) == fid and not cap_id.is_empty():
				March.clear(sc)
				sc["hexId"] = cap_id
				sc["restMonthsLeft"] = 1
				sc["movesLeft"] = 0
	var w := W.start_war(s, "player", fid, {"kind": str(claim.kind), "hexIds": check.hexIds}, C.PLAY_MONTHS)
	var notice := "向%s递交宣战书（目标：%s），外交博弈 %d 个月后开战%s" % [
		str(f.name), W.goal_text(s, w), C.PLAY_MONTHS, "（撕毁互不侵犯条约，信誉大跌）" if had_nap else ""]
	var invalid_count := (check.invalidHexIds as Array).size()
	if w.has("allies"):
		notice += "；%s将援助对方" % "、".join(w.allies.map(func(id): return W.name_of(s, id)))
	return notice + "；%d 处已失效的宣称目标未列入" % invalid_count if invalid_count > 0 else notice

static func _diplomacy(s,a):
	var f = C.lookup(s.factions,a.get("factionId"))
	if not f or not f.alive: return _error("势力已不存在")
	if a.type=="VASSAL_ACTION":
		if not f.isVassalOfPlayer: return _error("该国并非我方臣属")
		match a.get("mode"):
			"pacify":
				if not _pay(s,{"gold":50}): return _error("资源不足")
				f.vassalLoyalty += 20
				return "安抚"+f.name
			"levy_troops":
				var contract := W.vassal_contract_of(f)
				var mil_def: Dictionary = C.VASSAL_MILITARY_OBLIGATIONS.get(str(contract.militaryObligation), C.VASSAL_MILITARY_OBLIGATIONS.standard)
				var levy_n := int(mil_def.levyCount)
				if levy_n <= 0:
					return _error("当前附庸契约免除军事义务，不可征召附庸军")
				var min_loy := int(mil_def.levyMinLoyalty)
				var loy_cost := int(mil_def.levyLoyaltyCost)
				for l in _armies(s):
					if not l.isEmbarked and C.lookup(s.hexes, l.hexId).terrain != "ocean" and l.size + levy_n <= _capacity(l, s) and int(f.vassalLoyalty) >= min_loy:
						l.units.light_infantry += levy_n
						f.vassalLoyalty = maxi(0, int(f.vassalLoyalty) - loy_cost)
						return "%s征调 %d 名%s入伍（忠诚 -%d）" % [str(f.name), levy_n, C.unit_def("light_infantry", s.race).name, loy_cost]
				return _error("军团编制或忠诚不足（需忠诚 %d）" % min_loy)
			"integrate":
				if not _at_least(s,"king"): return _error("晋升国王后方可整合吞并附庸")
				var contract := W.vassal_contract_of(f)
				var auto_def: Dictionary = C.VASSAL_AUTONOMY_LEVELS.get(str(contract.autonomy), C.VASSAL_AUTONOMY_LEVELS.standard)
				if not bool(auto_def.allowIntegrate):
					return _error("当前契约保障其高度自治，须先收回自治权限方可整合")
				var req_loy := int(auto_def.integrateMinLoyalty)
				var req_gold := int(auto_def.integrateGold)
				if int(f.vassalLoyalty) < req_loy: return _error("忠诚须达到 %d" % req_loy)
				if not _pay(s,{"gold":req_gold}): return _error("资源不足（需 %d 金）" % req_gold)
				var tiles := TR.hex_index(s)
				for h in s.hexes:
					if h.ownerId==f.id:
						h.ownerId = "player"
						h["control"] = C.CONTROL_START_INTEGRATED
						h.garrisonPower = 0
						H.reveal(s.hexes, h, 2, tiles)
				F.eliminate(s,f)
				return "整合"+f.name
			"set_contract", "set_tribute":
				var cur := W.vassal_contract_of(f)
				var next := cur.duplicate()
				if a.has("goldTribute"):
					var gt := str(a.get("goldTribute", ""))
					if not C.VASSAL_GOLD_TRIBUTE_RATES.has(gt):
						return _error("无效金币贡赋档位")
					next["goldTribute"] = gt
				var raw_rt: Variant = a.get("resourceTribute", a.get("rate", null))
				if raw_rt != null:
					var rt := str(raw_rt)
					if not C.VASSAL_TRIBUTE_RATES.has(rt):
						return _error("无效物资征贡档位")
					next["resourceTribute"] = rt
				var raw_rf: Variant = a.get("resourceFocus", a.get("focus", null))
				if raw_rf != null:
					var rf := str(raw_rf)
					if not C.VASSAL_RESOURCE_FOCUS_KEYS.has(rf):
						return _error("无效进贡偏向")
					next["resourceFocus"] = rf
				if a.has("militaryObligation"):
					var mo := str(a.get("militaryObligation", ""))
					if not C.VASSAL_MILITARY_OBLIGATIONS.has(mo):
						return _error("无效军事义务档位")
					next["militaryObligation"] = mo
				if a.has("autonomy"):
					var au := str(a.get("autonomy", ""))
					if not C.VASSAL_AUTONOMY_LEVELS.has(au):
						return _error("无效自治权限档位")
					next["autonomy"] = au
				var old_sum := W.vassal_contract_summary(f)
				f["vassalContract"] = next
				var new_sum := W.vassal_contract_summary(f)
				var delta_strict: int = int(new_sum.strictness) - int(old_sum.strictness)
				var shock_note := ""
				if delta_strict > 0:
					var hit := delta_strict * 2
					var min_loy := 1 if int(f.vassalLoyalty) > 0 else 0
					f["vassalLoyalty"] = clampi(int(f.vassalLoyalty) - hit, min_loy, 100)
					f["opinion"] = clampi(int(f.opinion) - hit, -100, 100)
					shock_note = "（收紧契约，忠诚/好感各 -%d）" % hit
				return "调整%s附庸契约：%s（月忠诚 %+d）%s" % [str(f.name), str(new_sum.stanceLabel), int(new_sum.loyaltyDelta), shock_note]
		return _error("无效臣属指令")
	var kind = str(a.get("kind", ""))
	if not bool(f.get("discovered", true)):
		return _error("尚未探明该国方位，请先派斥候探图或通过盟友交换舆图")
	if f.isVassalOfPlayer and kind not in ["improve","trade","scout_transit","exchange_maps"]: return _error("请使用臣属管理")
	if not W.player_war_with(s, str(f.id)).is_empty(): return _error("双方处于外交博弈或交战中，须经和谈了结")
	if not W.ally_war_with(s, str(f.id)).is_empty(): return _error("该国正随盟友与我方交战，须先与主导国议和")

	if not (s.get("pendingEnvoys") is Array):
		s["pendingEnvoys"] = []
	var envoy_cap := get_envoy_cap(s)
	if s.pendingEnvoys.size() >= envoy_cap:
		return _error("特使名额已满（%d/%d），请待下月使团回奏" % [s.pendingEnvoys.size(), envoy_cap])
	for ev in s.pendingEnvoys:
		if str((ev as Dictionary).get("factionId", "")) == str(f.id):
			return _error("已有特使前往%s，请待下月回奏" % str(f.name))

	var officer_id := str(a.get("officerId", "")) if a.get("officerId", null) != null else ""
	var envoy_name := "领地礼官"
	var envoy_race := str(s.get("race", "human"))
	var dip_skill := 0
	for c in s.roster:
		if int(c.get("injuredMonthsLeft", 0)) == 0:
			dip_skill = maxi(dip_skill, int(c.get("diplomacy", 0)))
	if not officer_id.is_empty():
		var off := C.lookup(s.roster, officer_id)
		if off.is_empty():
			return _error("指定特使不在名册中")
		if int(off.get("injuredMonthsLeft", 0)) > 0:
			return _error("%s负伤在身，暂无法出使" % str(off.get("name", "")))
		for ev in s.pendingEnvoys:
			if str((ev as Dictionary).get("officerId", "")) == officer_id:
				return _error("%s本月已在出使途中" % str(off.get("name", "")))
		envoy_name = str(off.get("name", "特使"))
		envoy_race = str(off.get("race", envoy_race))
		dip_skill = int(off.get("diplomacy", dip_skill))

	var contacted := bool(f.get("contacted", true))
	var gift_mode := str(a.get("giftMode", "gold"))
	var task_label := ""
	match kind:
		"establish_contact":
			if contacted: return _error("已与该国建立基本外交关系")
			var est_cost := get_envoy_establish_cost(envoy_race)
			if est_cost > 0 and not _pay(s, {"gold": est_cost}):
				return _error("金币不足（需 %d 金礼金）" % est_cost)
			task_label = "建立邦交"
		"improve":
			if not contacted: return _error("须先派特使建立外交关系")
			if int(f.opinion) >= 100: return _error("好感已满")
			if gift_mode == "preferred":
				var p_gift := C.get_preferred_gift(f)
				var r_key := str(p_gift.get("resource", "gold"))
				var r_amt := int(p_gift.get("amount", 10))
				if not _pay(s, {r_key: r_amt}):
					return _error("对口物资不足（需 %s）" % str(p_gift.get("label", "")))
				task_label = "对口赠礼（%s）" % str(p_gift.get("label", ""))
			else:
				if not _pay(s, {"gold": 30}): return _error("资源不足")
				task_label = "金币赠礼"
		"scout_transit":
			if not contacted: return _error("须先派特使建立外交关系")
			if bool(f.get("hasScoutTransit", false)): return _error("已签订斥候过境协议")
			if int(f.opinion) < 0: return _error("好感须不低于 0 方可商签过境协议")
			if not _pay(s, {"gold": C.ENVOY_TRANSIT_GOLD}): return _error("金币不足（需 %d 金）" % C.ENVOY_TRANSIT_GOLD)
			task_label = "缔结斥候过境协议"
		"exchange_maps":
			if not contacted: return _error("须先派特使建立外交关系")
			if int(f.opinion) < 25: return _error("好感须达到 25 方可交换舆图")
			if not _pay(s, {"gold": C.ENVOY_MAP_EXCHANGE_GOLD}): return _error("金币不足（需 %d 金）" % C.ENVOY_MAP_EXCHANGE_GOLD)
			task_label = "交换双边舆图"
		"non_aggression":
			if not contacted: return _error("须先派特使建立外交关系")
			if int(f.get("nonAggressionMonths", 0)) > 0: return _error("互不侵犯条约尚在生效中")
			if int(f.opinion) < 10: return _error("好感须达到 10 方可缔结互不侵犯条约")
			if not _pay(s, {"gold": C.ENVOY_NAP_GOLD}): return _error("金币不足（需 %d 金）" % C.ENVOY_NAP_GOLD)
			task_label = "缔结互不侵犯条约"
		"trade":
			if not contacted: return _error("须先派特使建立外交关系")
			if f.hasTradePact or int(f.opinion) < 20: return _error("已有贸易协定或好感低于20")
			task_label = "商签贸易协定"
		"alliance":
			if not contacted: return _error("须先派特使建立外交关系")
			if f.hasAlliance or int(f.opinion) < 60: return _error("已有同盟或好感低于60")
			task_label = "缔结同盟"
		"demand_vassal":
			if not contacted: return _error("须先派特使建立外交关系")
			if W.player_rank(s) <= W.tier_rank(f): return _error("爵位须高于对方阶位方可劝降")
			if int(f.opinion) < C.VASSAL_DEMAND_OPINION or M.get_total_army_size(s) < int(f.powerRating) * C.VASSAL_DEMAND_POWER_RATIO:
				return _error("须好感达到 %d 且兵力达对方 %.1f 倍" % [C.VASSAL_DEMAND_OPINION, C.VASSAL_DEMAND_POWER_RATIO])
			task_label = "递交劝降纳贡国书"
		_:
			return _error("无效外交指令")

	s.pendingEnvoys.append({
		"id": "envoy-%d-%s" % [int(s.turn), str(f.id)],
		"factionId": str(f.id),
		"factionName": str(f.name),
		"kind": kind,
		"label": task_label,
		"officerId": officer_id,
		"officerName": envoy_name,
		"envoyRace": envoy_race,
		"diplomacySkill": dip_skill,
		"giftMode": gift_mode,
	})
	return "已遣%s出使%s（%s），下月回奏" % [envoy_name, str(f.name), task_label]

static func _act(s,a):
	var d = C.lookup(s.districts, a.districtId) if a.has("districtId") else {}
	var id = a.get("characterId")
	match a.get("type"):
		"SET_PRODUCTION":
			var factory := C.lookup(d.get("buildings", []), a.get("buildingId"))
			if not factory or not factory.activeLevel or not C.BUILDING_DEFS[factory.type].has("consumes"):
				return _error("请选择已投产的加工建筑")
			var plan := {"mode":a.get("mode"), "priority":a.get("priority", 1),
				"low":a.get("low", 60), "high":a.get("high", 100)}
			if not E.valid_production(plan): return _error("请设置有效生产模式、优先级及库存上下限（0 ≤ 下限 < 上限 ≤ 999999）")
			var recipe: Dictionary = C.BUILDING_DEFS[factory.type]
			if plan.mode == "limited":
				if recipe.produces.is_empty(): return _error("此建筑没有固定产物，无法设定库存上限")
				plan["holding"] = factory.get("production", {}).get("holding", false)
			factory["production"] = plan
			return d.name + " · " + recipe.name + "已调整生产计划"
		"SET_RESEARCH":
			var tech_id := str(a.get("tech", ""))
			var mode := str(a.get("mode", "start"))
			var tech_error := Tech.set_research(s, tech_id, mode)
			if not tech_error.is_empty(): return _error(tech_error)
			var verb := "规划研究" if mode == "plan" else ("取消研究" if mode == "cancel" else "开始研究")
			return verb + Tech.tech_name(tech_id)
		"BUILD_BUILDING": return _build(s,d,a.get("buildingType"))
		"EXPAND_BUILDING_SLOTS":
			var reason := expansion_lock(s, d)
			if not reason.is_empty(): return _error(reason)
			var plan: Dictionary = DISTRICT_EXPANSIONS[d.maxBuildings]
			_start_project(s, plan.cost, plan.power)
			d["expansionMonths"] = plan.months
			return "%s开始扩建第 %d 槽" % [d.name, d.maxBuildings + 1]
		"BUILD_PRIVY_COUNCIL":
			var available = s.districts.filter(func(x): return x.buildings.size() < x.maxBuildings and construction_lock(s, x).is_empty())
			if not available: return _error("没有可用建筑槽")
			for district in available:
				if C.lookup(district.buildings,"royal_palace","type"): return _build(s,district,"imperial_senate")
			return _build(s,available[0],"imperial_senate")
		"UPGRADE_BUILDING","DEMOLISH_BUILDING": return _alter(s,a,d)
		"TRAIN_ADMIRAL", "ASSIGN_ADMIRAL", "RELIEVE_ADMIRAL":
			return Academy.act(s, a)
		"BUILD_SHIP", "REPAIR_FLEET", "RENAME_FLEET", "TRANSFER_SHIPS", "BOARD_FLEET", "CANCEL_BOARD":
			return Navy.act(s, a)
		"SPLIT_AT_PORT": return _army_action(s, a)
		"SAIL_FLEET", "CANCEL_SAIL", "LAND_FLEET", "FLEET_TACTIC", "ESCORT_COLONISTS":
			return Sea.act(s, a)
		"BLOCKADE_PORT", "LIFT_BLOCKADE", "BREAK_BLOCKADE", "PATROL_FLEET":
			return ControlSea.act(s, a)
		"OPEN_SEA_ROUTE", "CLOSE_SEA_ROUTE", "ESCORT_MERCHANT":
			return SeaTrade.act(s, a)
		"RAID_PIRATE_BASE": return Piracy.act(s, a)
		"EMBARK_FLEET", "PORT_TRANSFER": return _error("请在己方港口登上同港舰队，沿海路逐格航行")
		"EXPAND_DISTRICT", "RECRUIT_COLONISTS", "MOVE_COLONISTS", "EMBARK_COLONISTS", "FOUND_COLONY", "DISBAND_COLONISTS", "BUILD_OUTPOST", "BUILD_ROAD":
			return _territory_action(s, a)
		"CREATE_LEGION":
			var h := C.lookup(s.hexes, a.get("hexId"))
			if not H.is_domestic_hex(h): return _error("须在己方实际控制的陆地组建军团")
			if a.get("isImperial") and not s.empire.established: return _error("尚未建立帝国")
			if _armies(s).size()>=C.STAGE_DEFS[s.stage].maxLegions+s.empire.imperialLegionCapBonus: return _error("军团数量已满")
			var label = _name(a.get("name",""),"新军")
			s.legions.append(M.new_legion(_next_id("legion-",s.legions),label,"player",h.id,{},a.get("isImperial",false)))
			return "组建"+label
		"CREATE_SCOUT", "DISBAND_SCOUT", "MOVE_SCOUT":
			return _scout_action(s, a)
		"SET_DEFAULT_UNIT":
			var category := str(a.get("category", ""))
			var kind := str(a.get("unitType", ""))
			if not kind in C.UNIT_CATEGORIES.get(category, []): return _error("兵种不属于该类别")
			var locked := unit_lock(s, C.unit_def(kind, s.race))
			if not locked.is_empty(): return _error(locked)
			s.get_or_add("defaultUnits", {})[category] = kind
			return "默认招募兵种设为%s" % C.unit_def(kind, s.race).name
		"RECRUIT_UNITS","DISBAND_UNITS","REEQUIP_UNITS","SET_REPLENISH_TARGET","SET_LEGION_AUTO_REPLENISH","SET_LEGION_REPLENISH_LIMIT","RENAME_LEGION","ASSIGN_COMMANDER","MOVE_OR_ATTACK_LEGION","FORCED_MARCH": return _army_action(s,a)
		"PLAN_MARCH": return _plan_march(s, str(a.get("unitKind", "")), str(a.get("unitId", "")), str(a.get("targetHexId", "")), a.get("viaHexIds", []))
		"MARCH_LEGIONS": return _march_legions(s,a)
		"CANCEL_MARCH": return _cancel_march(s,a)
		"JOINT_ATTACK": return _joint_attack(s,a)
		"HIRE_CHARACTER":
			var c = C.lookup(s.tavernCandidates,id)
			if not c or not E.has_building(s,"tavern"): return _error("须先建酒馆并选择在场人物")
			if not _pay(s,{"gold":c.hireCostGold}): return _error("资源不足")
			s.roster.append(c)
			s.tavernCandidates.erase(c)
			return "聘用"+c.name
		"REGISTER_HEIR":
			var label = a.get("name","").strip_edges()
			if not label: return _error("继承人姓名不能为空")
			s.heir = {"registered":true,"name":label,"title":_name(a.get("title",""),"法定继承人")}
			return "指定继承人"+label
		"ADVANCE_STAGE": return _advance(s,a)
		"SET_IMPERIAL_DECREE":
			var decree = a.get("decree")
			if not s.empire.established or (decree!=null and not C.IMPERIAL_DECREES.has(decree)): return _error("帝国法令不可用")
			s.empire.activeDecree = decree
			return "颁布"+C.IMPERIAL_DECREES[decree].name if decree else "废止法令"
		"ASSIGN_GOVERNOR":
			if not d: return _error("区块不存在")
			if not _at_least(s,"regional_lord"): return _error("晋升地方领主后方可委派地方长官")
			s.empire.governors = s.empire.governors.filter(func(g): return g.districtId!=d.id)
			if id and s.empire.governors.size() >= TR.governor_cap(s): return _error("地方长官已达爵位上限（%d）" % TR.governor_cap(s))
			if id:
				var error = _officer_error(s,id)
				if error: return _error(error)
			d.governorId = id
			if id:
				var policy = a.get("policy","balanced")
				s.empire.governors.append({"id":"gov-"+d.id,"districtId":d.id,"characterId":id,
					"policy":policy,"autonomy":70 if policy=="growth_focus" else 40})
			return d.name+"调整总督任命"
		"MARKET_HUB","MARKET_UNION","REGIONAL_TRADE","REGIONAL_ORDER": return Commerce.action(s,a)
		"MARKET_TRADE":
			return _market_trade(s, a)
		"DIPLOMACY_ACTION","VASSAL_ACTION": return _diplomacy(s,a)
		"RESPOND_OFFER":
			var reply := Brain.respond(s, str(a.get("factionId", "")), a.get("accept") == true)
			return str(reply.text) if bool(reply.ok) else _error(str(reply.text))
		"FABRICATE_CLAIM":
			var c_fid := str(a.get("factionId", ""))
			var c_kind := str(a.get("kind", ""))
			var c_ids = a.get("hexIds", [])
			var c_chk := W.check_claim(s, c_fid, c_kind, c_ids if c_ids is Array else [])
			if not bool(c_chk.ok): return _error(str(c_chk.reason))
			return W.fabricate_claim(s, c_fid, c_kind, c_chk)
		"EXTEND_CLAIM":
			var x_fid := str(a.get("factionId", ""))
			var x_ids = a.get("hexIds", [])
			var x_chk := W.check_extend_claim(s, x_fid, x_ids if x_ids is Array else [])
			if not bool(x_chk.ok): return _error(str(x_chk.reason))
			return W.extend_claim(s, x_fid, x_chk)
		"WITHDRAW_CLAIM":
			var withdrawn := W.withdraw_claim_hex(s, str(a.get("factionId", "")), str(a.get("hexId", "")))
			return withdrawn if not withdrawn.is_empty() else _error("该地块不在我方宣称之内")
		"PRESS_CLAIM":
			return _press_claim(s, str(a.get("factionId", "")))
		"PEACE_DEAL":
			var p_mode := str(a.get("mode", ""))
			var p_chk := W.check_peace(s, str(a.get("factionId", "")), p_mode)
			if not bool(p_chk.ok): return _error(str(p_chk.reason))
			return W.make_peace(s, p_chk.war, p_mode)
		"PACIFY_UNREST":
			var pr := W.pacify_unrest(s, str(a.get("hexId", "")))
			if not bool(pr.ok): return _error(str(pr.reason))
			return str(pr.text)
		"TRADE_STOCK", "SET_STOCK_ORDER", "MARGIN_LOAN", "REQUEST_LEVERAGE":
			return _exchange_action(s, a)
		"SET_TAX_POLICY":
			var lv := str(a.get("level", ""))
			if not C.TAX_LEVELS.has(lv):
				return _error("无效税率档位")
			var war_tax := bool(a.get("warTax", false))
			if war_tax:
				var at_war: bool = s.factions.any(func(f): return bool(f.alive) and bool(f.atWarWithPlayer))
				if not at_war:
					return _error("须处于交战状态方可征收战争税")
			s["taxPolicy"] = {"level": lv, "warTax": war_tax}
			var tdef: Dictionary = C.TAX_LEVELS[lv]
			return "调整税政为「%s」%s" % [str(tdef.name), "并加征战争税" if war_tax else ""]
		"FOUND_COMPANY", "IPO_COMPANY", "EXPAND_COMPANY", "TRADE_COMPANY", "SET_COMPANY_PAYOUT":
			return _company_action(s, a)
		"SET_AUTO_TRADE":
			return _set_auto_trade(s, a)
		"RESOLVE_EVENT": return _resolve(s,a.get("choiceId"))
		"CHARACTER_INTERACT": return _character_interact(s,a)
	return _error("未知指令")


static func _territory_action(s: Dictionary, a: Dictionary):
	var h := C.lookup(s.hexes, a.hexId) if a.has("hexId") else {}
	match a.type:
		"EXPAND_DISTRICT":
			if not h or h.ownerId!="player" or h.districtId or h.terrain=="ocean" or not C.NODE_YIELDS[h.nodeType].canExpandDistrict:
				return _error("须选择已控制且未建区的陆地")
			if s.districts.size()>=C.STAGE_DEFS[s.stage].maxDistricts: return _error("区块已达爵位上限")
			if TR.control_of(h) < C.CONTROL_MIN_FOR_DISTRICT: return _error("该地控制力不足 %d，请驻军或派地方长官巩固统治" % C.CONTROL_MIN_FOR_DISTRICT)
			if not _pay(s,DISTRICT_COST): return _error("资源不足")
			h.districtId = "district-"+h.id
			var kind = h.nodeType if h.nodeType in ["fortress","village"] else "town"
			s.districts.append(_district(h.districtId,_name(a.get("name",""),h.name),h.id,kind,[]))
			return "开辟新区块："+h.name
		"RECRUIT_COLONISTS":
			var reason := TR.check_recruit(s, h, TR.enclaves(s))
			if not reason.is_empty(): return _error(reason)
			E.spend_resources(s.resources, TR.COLONY_COST)
			s.population.civilians -= TR.SETTLERS
			s["colonists"] = {"hexId":h.id, "people":TR.SETTLERS, "movesLeft":1, "landed":false}
			H.reveal(s.hexes, h, 1)
			return "殖民队在%s集结，右键相邻地块出发" % h.name
		"MOVE_COLONISTS", "EMBARK_COLONISTS":
			var tiles := TR.hex_index(s)
			var target: Dictionary = tiles.get(a.get("targetHexId"), {})
			var team: Dictionary = s.get("colonists", {})
			var plan: Array = team.get("seaPlan", [])
			var moved: Variant = Sea.move_colonists(s, target, tiles, a.type == "EMBARK_COLONISTS")
			if moved is Dictionary: return moved
			team.erase("seaPlan")
			if s.has("colonists") and plan.size() > 1 and target.id == plan[0] and team.hexId == target.id:
				team["march"] = plan.slice(1)
			return moved
		"FOUND_COLONY":
			var site := TR.colony_site(s, TR.hex_index(s))
			if site.has("error"): return _error(site.error)
			var tile := C.lookup(s.hexes, s.colonists.hexId)
			tile["outpost"] = {"ownerId":"player", "monthsLeft":site.months, "colony":site.kind, "people":s.colonists.people}
			Sea.release_escort(s)
			s.erase("colonists")
			return "%s开始筹建殖民据点，%d 个月后落成%s" % [tile.name, site.months, "并开港" if site.kind == "sea" else ""]
		"DISBAND_COLONISTS":
			if not s.has("colonists"): return _error("没有在途殖民队")
			var tile := C.lookup(s.hexes, s.colonists.hexId)
			var returned := int(s.colonists.people) if tile.ownerId == "player" and tile.get("occupierId") == null else 0
			s.population.civilians += returned
			Sea.release_escort(s)
			s.erase("colonists")
			return "殖民队已解散，%d 人返回领地" % returned
		"BUILD_OUTPOST":
			var chk := TR.check_outpost(s, str(a.get("hexId", "")), "player")
			if not bool(chk.ok): return _error(str(chk.reason))
			s.resources.gold -= int(chk.cost.gold)
			s["influence"] = int(s.get("influence", 0)) - int(chk.cost.influence)
			TR.place_outpost(s, h, "player")
			return "在%s筹建哨站（耗 %d 金、%d 影响力，下月落成）" % [str(h.name), int(chk.cost.gold), int(chk.cost.influence)]
		"BUILD_ROAD":
			var rchk := TR.check_road(s, str(a.get("hexId", "")))
			if not bool(rchk.ok): return _error(str(rchk.reason))
			_pay(s, rchk.cost)
			h["hasRoad"] = true
			return "在%s修筑官道（控制力目标 +%d，部队过境提速）" % [str(h.name), C.ROAD_CONTROL_BONUS]
	return _error("未知指令")


static func _scout_action(s: Dictionary, a: Dictionary):
	match a.type:
		"CREATE_SCOUT":
			if not E.has_building(s, "tavern"):
				return _error("须先建成并投产酒馆方可招募斥候")
			if s.scouts.size() >= get_scout_cap(s):
				return _error("斥候数量已达上限（%d/%d）" % [s.scouts.size(), get_scout_cap(s)])
			var h := C.lookup(s.hexes, a.hexId) if a.has("hexId") else {}
			var sc_hex: Dictionary = h if (h and h.ownerId == "player" and h.terrain != "ocean") else C.lookup(s.hexes, _player_capital_hex_id(s))
			if sc_hex.is_empty():
				return _error("无可用的己方陆地据点")
			if not _pay(s, {"gold": C.SCOUT_RECRUIT_GOLD}):
				return _error("金币不足（招募斥候需 %d 金）" % C.SCOUT_RECRUIT_GOLD)
			var sue_on := _has_active_officer(s, "egg_char_suethekitten")
			var sc_mob := C.SCOUT_BASE_MOBILITY + (1 if sue_on else 0)
			var sc_vr := C.SCOUT_VISION_RADIUS + (1 if sue_on else 0)
			var sc_id: String = str(_next_id("scout-", s.scouts))
			var sc_name: String = str(_name(str(a.get("name", "")), "斥候第%d队" % (s.scouts.size() + 1)))
			s.scouts.append({
				"id": sc_id,
				"name": sc_name,
				"hexId": str(sc_hex.id),
				"mobility": sc_mob,
				"movesLeft": sc_mob,
				"visionRadius": sc_vr,
				"upkeepGold": C.SCOUT_UPKEEP_GOLD,
				"restMonthsLeft": 0,
			})
			H.reveal(s.hexes, sc_hex, sc_vr)
			_sync_faction_discoveries(s)
			return "招募%s（机动 %d · 视野 %d）" % [sc_name, sc_mob, sc_vr]
		"DISBAND_SCOUT":
			var sc_d := C.lookup(s.scouts, str(a.get("scoutId", "")))
			if sc_d.is_empty():
				return _error("未找到指定斥候队")
			var s_nm := str(sc_d.get("name", "斥候队"))
			s.scouts.erase(sc_d)
			return "遣散%s" % s_nm
		"MOVE_SCOUT":
			var sc_m := C.lookup(s.scouts, str(a.get("scoutId", "")))
			if sc_m.is_empty():
				return _error("未找到指定斥候队")
			if int(sc_m.get("restMonthsLeft", 0)) > 0:
				return _error("%s正在休整中（余 %d 月）" % [str(sc_m.get("name", "")), int(sc_m.get("restMonthsLeft", 0))])
			if int(sc_m.get("movesLeft", 0)) <= 0:
				return _error("斥候本月机动力已耗尽")
			var tiles := TR.hex_index(s)
			var target_h: Dictionary = tiles.get(str(a.get("targetHexId", a.get("hexId", ""))), {})
			if target_h.is_empty():
				return _error("目标地块不存在")
			if not H.can_scout_enter_hex(s, target_h):
				return _error("斥候不可擅闯未签过境协议的他国领土或深海")
			var routes := H.scout_routes(s, sc_m, tiles)
			var reach: Dictionary = routes.costs
			var target_id := str(target_h.id)
			if not reach.has(target_id):
				return _error("目标超出本月斥候机动范围")
			var path := H.scout_path(routes, target_id)
			if path.is_empty():
				return _error("无法抵达目标地块")
			var vr_m := int(sc_m.get("visionRadius", C.SCOUT_VISION_RADIUS))
			for step_id in path:
				H.reveal(s.hexes, tiles[step_id], vr_m, tiles)
			March.clear(sc_m)
			sc_m["hexId"] = target_id
			sc_m["movesLeft"] = maxi(0, int(sc_m.get("movesLeft", 0)) - int(reach[target_id]))
			var found_names := _sync_faction_discoveries(s, tiles)
			var msg := "%s抵近%s探明周边" % [str(sc_m.get("name", "斥候")), str(target_h.name)]
			if not found_names.is_empty():
				msg += "，发现新势力：%s" % "、".join(found_names)
			return msg
	return _error("未知指令")


static func _market_trade(s: Dictionary, a: Dictionary):
	var res_key := str(a.get("resource", ""))
	var price = C.RESOURCE_MARKET_PRICES.get(res_key,0)
	if res_key not in C.TRADABLE_RESOURCES or price<=1 or not _count(a.get("amount")) or not a.amount or not _count(price*a.amount):
		return _error("交易数量或品类无效")
	var n = int(a.amount)
	var mode := str(a.get("mode", ""))
	if not (s.get("market") is Dictionary):
		s["market"] = C.default_market()
	var q := E.quote_market_trade(s, res_key, mode, n)
	if not bool(q.get("ok", false)):
		return _error("交易方式无效")
	var access := E.get_market_trade_access(s, res_key, mode)
	if not bool(access.ok):
		return _error(str(access.reason))
	var magic_buy := res_key == "magicMaterials" and mode == "buy"
	if magic_buy and n > int(access.quotaLeft):
		return _error("超出本月魔材采购额度（剩余 %d）" % int(access.quotaLeft))
	if mode=="buy":
		if not _pay(s,{"gold":int(q.totalGold)}): return _error("资源不足")
		var left := E.local_supply(s,res_key)
		if n > left: return _error("商栈本月仅余 %d" % left)
		s.commerce.used["local-"+res_key] = 100-left+n
		s.resources[res_key] += n
		if magic_buy:
			s["magicPurchasedThisMonth"] = int(s.get("magicPurchasedThisMonth", 0)) + n
	elif mode=="sell":
		if not _pay(s,{res_key:n}): return _error("资源不足")
		s.resources.gold += int(q.totalGold)
	else: return _error("交易方式无效")
	s.market[res_key] = int(q.endIndex)
	return "%s %d 单位（%s %d 金，行情 %d%%→%d%%）" % [
		"购入" if mode == "buy" else "售出",
		n,
		"耗" if mode == "buy" else "得",
		int(q.totalGold),
		int(q.startIndex),
		int(q.endIndex),
	]


static func _exchange_action(s: Dictionary, a: Dictionary):
	if E.get_stock_exchange_level(s) <= 0:
		return _error("须先建成并投产「黑铁交易所」")
	match a.type:
		"TRADE_STOCK":
			var sid := str(a.get("stockId", ""))
			var mode := str(a.get("mode", ""))
			if not C.STOCK_DEFS.has(sid) or not _count(a.get("shares")) or int(a.shares) <= 0:
				return _error("股票或股数无效")
			if not (mode in ["buy", "sell"]):
				return _error("交易方式无效")
			var sh := int(a.shares)
			var r := E.apply_stock_trade(s, sid, mode, sh)
			if not bool(r.ok):
				return _error(str(r.error))
			var q: Dictionary = r.quote
			# 记录本月手动成交，月末核查是否与本人推出的行业举措构成内幕交易
			var ex := E.get_exchange(s)
			var mt: Dictionary = ex.get("monthTrades", {}) if ex.get("monthTrades", {}) is Dictionary else {}
			mt[sid] = int(mt.get(sid, 0)) + (sh if mode == "buy" else -sh)
			ex["monthTrades"] = mt
			var sdef: Dictionary = C.STOCK_DEFS[sid]
			if mode == "buy":
				return "买入 %s %d 股（耗 %d 金，股价 %d→%d 金）" % [str(sdef.name), sh, int(q.netGold), int(q.startPrice), int(q.endPrice)]
			return "卖出 %s %d 股（实得 %d 金，扣印花税 %d 金，股价 %d→%d 金）" % [str(sdef.name), sh, int(q.netGold), int(q.feeGold), int(q.startPrice), int(q.endPrice)]
		"SET_STOCK_ORDER":
			var sid := str(a.get("stockId", ""))
			if not C.STOCK_DEFS.has(sid):
				return _error("股票无效")
			for k in ["takeProfit", "stopLoss", "dca"]:
				if not _count(a.get(k, 0)):
					return _error("委托参数无效")
			var tp := int(a.get("takeProfit", 0))
			var sl := int(a.get("stopLoss", 0))
			var dca := mini(int(a.get("dca", 0)), C.STOCK_MAX_SHARES)
			var price := int((s.stocks.get(sid, {}) as Dictionary).get("price", 0))
			if tp > 0 and tp <= price:
				return _error("止盈价须高于现价 %d 金" % price)
			if sl > 0 and sl >= price:
				return _error("止损价须低于现价 %d 金" % price)
			var ex := E.get_exchange(s)
			var orders: Dictionary = ex.get("orders", {}) if ex.get("orders", {}) is Dictionary else {}
			var sname := str((C.STOCK_DEFS[sid] as Dictionary).name)
			if tp <= 0 and sl <= 0 and dca <= 0:
				orders.erase(sid)
				ex["orders"] = orders
				return "撤销 %s 的全部条件委托" % sname
			orders[sid] = {"takeProfit": tp, "stopLoss": sl, "dca": dca}
			ex["orders"] = orders
			var parts: Array = []
			if tp > 0: parts.append("止盈 %d" % tp)
			if sl > 0: parts.append("止损 %d" % sl)
			if dca > 0: parts.append("每月定投 %d 股" % dca)
			return "设置 %s 月末委托：%s" % [sname, "、".join(parts)]
		"MARGIN_LOAN":
			if not _count(a.get("amount")) or int(a.amount) <= 0:
				return _error("金额无效")
			var amt := int(a.amount)
			var ex := E.get_exchange(s)
			var debt := int(ex.get("marginDebt", 0))
			match str(a.get("mode", "")):
				"borrow":
					var room := E.margin_capacity(s)
					if amt > room:
						return _error("以持仓作押最多还可融资 %d 金（负债上限为持仓市值的 %d%%）" % [room, C.MARGIN_LTV_PCT])
					ex["marginDebt"] = debt + amt
					s.resources.gold += amt
					return "以股票持仓作押融资 %d 金（负债 %d 金，月息 %s%%）" % [amt, debt + amt, str(E.margin_interest_pct(s))]
				"repay":
					if amt > debt:
						return _error("融资负债仅 %d 金" % debt)
					if not _pay(s, {"gold": amt}):
						return _error("国库金币不足")
					ex["marginDebt"] = debt - amt
					return "偿还融资 %d 金（余债 %d 金）" % [amt, debt - amt]
			return _error("融资方式无效")
		"REQUEST_LEVERAGE":
			if s.get("pendingEvent", null) != null:
				return _error("请先处理当前待决事件")
			var seen_evts: Array = s.get("seenEventIds", [])
			if seen_evts.has("evt_exchange_leverage_temptation"):
				return _error("百舌港钱庄已将本领地列入高杠杆观察名单，本局不可再次申请")
			var lev_evt: Variant = Events.find_event_by_id("evt_exchange_leverage_temptation")
			if not (lev_evt is Dictionary):
				return _error("杠杆提案事件暂不可用")
			s["pendingEvent"] = lev_evt
			return "账房总管听闻你要上十倍黑铁杠杆，正急匆匆赶来劝阻……"
	return _error("未知指令")


static func _company_action(s: Dictionary, a: Dictionary):
	match a.type:
		"FOUND_COMPANY":
			if E.get_stock_exchange_level(s) <= 0:
				return _error("须先建成并投产「黑铁交易所」")
			var sector := str(a.get("sector", ""))
			if not C.COMPANY_SECTORS.has(sector):
				return _error("行业无效")
			if s.companies.any(func(c): return str(c.sector) == sector):
				return _error("该行业已有我方公司")
			var ban_until := int(E.get_exchange(s).get("creditBanUntil", 0))
			if int(s.turn) < ban_until:
				return _error("旗下公司破产，交易所信用受损，还需 %d 个月方可再创办公司" % (ban_until - int(s.turn)))
			var co_cap := E.get_company_cap(s)
			if s.companies.size() >= co_cap:
				return _error("当前爵位最多经营 %d 家公司，晋爵后可再创办" % co_cap)
			var found_cost := E.company_found_cost(s, sector)
			if not _pay(s, {"gold": found_cost}):
				return _error("国库金币不足（需 %d 金）" % found_cost)
			var sec: Dictionary = C.COMPANY_SECTORS[sector]
			var cname: String = _name(str(a.get("name", "")), "%s%s公司" % [str(s.manorName), str(sec.name)])
			var co := {"id":"co-" + sector,"sector":sector,"name":cname,"foundedTurn":int(s.turn),"listed":false,
				"publicPct":0,"capital":found_cost,"fundedLevels":E.company_sector_levels(s, sector),"price":1,"prevPrice":1,"changePct":0,"history":[],"profit":0,
				"payoutPct":100,"quarterProfit":0,"foreignHolders":{}}
			co.price = E.company_fair_price(s, co)
			co.prevPrice = co.price
			co.profit = E.company_profit(s, co)
			s.companies.append(co)
			return "创办%s（%s行业，按产业规模出资 %d 金）" % [cname, str(sec.name), found_cost]
		"IPO_COMPANY":
			var co = C.lookup(s.companies, str(a.get("companyId", "")))
			if co.is_empty():
				return _error("公司不存在")
			if bool(co.listed):
				return _error("该公司已上市")
			if not _count(a.get("pct")) or not (int(a.pct) in C.COMPANY_IPO_PCTS):
				return _error("上市出售比例无效")
			var co_age := E.company_age_months(s, co)
			if co_age < C.COMPANY_IPO_MIN_MONTHS:
				return _error("须经营满 %d 个月、有盈利记录方可上市（还差 %d 个月）" % [C.COMPANY_IPO_MIN_MONTHS, C.COMPANY_IPO_MIN_MONTHS - co_age])
			if E.company_profit(s, co) <= 0:
				return _error("公司仍在亏损，无法上市")
			var pct := int(a.pct)
			var raise := roundi(float(pct * int(co.price)) * float(100 - C.COMPANY_FEE_PCT) / 10000.0)
			s.resources.gold += raise
			co.listed = true
			co.publicPct = pct
			return "%s挂牌上市，出售 %d%% 股份募得 %d 金" % [str(co.name), pct, raise]
		"EXPAND_COMPANY":
			var co = C.lookup(s.companies, str(a.get("companyId", "")))
			if co.is_empty():
				return _error("公司不存在")
			var add_lv := E.company_unfunded_levels(s, co)
			if add_lv <= 0:
				return _error("本行业没有尚未注资的新建筑等级")
			var total_in := C.COMPANY_FOUND_COST_PER_LEVEL * add_lv
			var pub_pct := int(co.get("publicPct", 0))
			var own_in := roundi(float(total_in) * float(100 - pub_pct) / 100.0)
			if not _pay(s, {"gold": own_in}):
				return _error("国库金币不足（需 %d 金）" % own_in)
			co.capital = int(co.get("capital", C.COMPANY_FOUND_COST)) + total_in
			co.fundedLevels = E.company_sector_levels(s, str(co.sector))
			return "%s增资扩产，并入 %d 级新产业（你出资 %d 金%s）" % [str(co.name), add_lv, own_in, "，公众股东按持股认缴其余" if pub_pct > 0 else ""]
		"TRADE_COMPANY":
			var co = C.lookup(s.companies, str(a.get("companyId", "")))
			if co.is_empty() or not bool(co.listed):
				return _error("公司未上市")
			if not _count(a.get("pct")) or int(a.pct) <= 0:
				return _error("股份比例无效")
			var pct := int(a.pct)
			var mode := str(a.get("mode", ""))
			if mode == "buyback":
				if pct > int(co.publicPct):
					return _error("公众持股不足")
				var cost := roundi(float(pct * int(co.price)) * float(100 + C.COMPANY_FEE_PCT) / 10000.0)
				if not _pay(s, {"gold": cost}):
					return _error("国库金币不足")
				co.publicPct = int(co.publicPct) - pct
				co.price = maxi(1, roundi(float(co.price) * (1.0 + 0.01 * pct)))
				_trim_foreign_holders(co)
				if int(co.publicPct) == 0:
					co.listed = false
					return "全数回购%s股份（耗 %d 金），公司退市转为私营" % [str(co.name), cost]
				return "回购%s %d%% 股份（耗 %d 金）" % [str(co.name), pct, cost]
			if mode == "sell":
				if int(co.publicPct) + pct > C.COMPANY_MAX_PUBLIC_PCT:
					return _error("公众持股最多 %d%%，须保持控股" % C.COMPANY_MAX_PUBLIC_PCT)
				var gain := roundi(float(pct * int(co.price)) * float(100 - C.COMPANY_FEE_PCT) / 10000.0)
				s.resources.gold += gain
				co.publicPct = int(co.publicPct) + pct
				co.price = maxi(1, roundi(float(co.price) * (1.0 - 0.01 * pct)))
				return "增发%s %d%% 股份（得 %d 金）" % [str(co.name), pct, gain]
			return _error("交易方式无效")
		"SET_COMPANY_PAYOUT":
			var co = C.lookup(s.companies, str(a.get("companyId", "")))
			if co.is_empty():
				return _error("公司不存在")
			if not _count(a.get("pct")) or not (int(a.pct) in C.COMPANY_PAYOUT_OPTIONS):
				return _error("分红比例无效")
			co.payoutPct = int(a.pct)
			return "%s分红政策调整为派发税后利润的 %d%%，其余留存扩充净资产" % [str(co.name), int(a.pct)]
	return _error("未知指令")


static func _set_auto_trade(s: Dictionary, a: Dictionary):
	var res_key := str(a.get("resource", ""))
	if not (res_key in C.TRADABLE_RESOURCES):
		return _error("不支持自动交易的物资品类")
	if not (s.get("autoTrades") is Dictionary):
		s["autoTrades"] = {}
	var mode := str(a.get("mode", "none"))
	var raw_amt: Variant = a.get("amount", 0)
	if mode == "none":
		s.autoTrades.erase(res_key)
		return "取消%s每月自动贸易" % WorldLore.RESOURCE_LORE[res_key].name
	if mode not in ["buy", "sell"] or not _count(raw_amt):
		return _error("自动贸易方式或数量无效")
	var amt := int(raw_amt)
	if amt < 1 or amt > C.AUTO_TRADE_MAX_AMOUNT:
		return _error("自动贸易单月数量须在 1 至 %d 之间" % C.AUTO_TRADE_MAX_AMOUNT)
	var access := E.get_market_trade_access(s, res_key, mode)
	if not bool(access.ok):
		return _error(str(access.reason))
	s.autoTrades[res_key] = {"mode": mode, "amount": amt}
	return "设定每月自动%s%s %d 单位" % ["购入" if mode == "buy" else "售出", WorldLore.RESOURCE_LORE[res_key].name, amt]


static func _character_interact(s: Dictionary, a: Dictionary):
	var cid := str(a.get("characterId", ""))
	var kind := str(a.get("kind", ""))
	var ch := C.lookup(s.roster, cid)
	if ch.is_empty():
		return _error("该人物不在领地名册中")
	var turn := int(s.get("turn", 1))
	var cur_aff := Interactions.get_affinity(ch)

	match kind:
		"talk":
			if int(ch.get("lastTalkTurn", 0)) >= turn:
				return _error("本月已与%s叙话，下月再约" % str(ch.get("name", "")))
			var t_cnt := int(ch.get("talkCount", 0))
			var reply := Interactions.build_talk_reply(ch, s, t_cnt)
			ch["lastTalkTurn"] = turn
			ch["talkCount"] = t_cnt + 1
			ch["affinity"] = clampi(cur_aff + 4, 0, 100)
			ch["lastDialogue"] = reply
			return "与%s内庭叙话（信赖 +4）" % str(ch.get("name", ""))
		"gift":
			if int(ch.get("lastGiftTurn", 0)) >= turn:
				return _error("本月已向%s赠礼" % str(ch.get("name", "")))
			var gid := str(a.get("giftId", ""))
			var g_opt := {}
			for item_v in Interactions.get_gift_options(ch):
				if item_v is Dictionary and str((item_v as Dictionary).get("id", "")) == gid:
					g_opt = item_v as Dictionary
					break
			if g_opt.is_empty():
				return _error("无效的赠礼选项")
			if not _pay(s, g_opt.get("cost", {})):
				return _error("府库物资不足，无法赠礼")
			var gain := int(g_opt.get("affinityGain", 8))
			ch["lastGiftTurn"] = turn
			ch["affinity"] = clampi(cur_aff + gain, 0, 100)
			ch["lastDialogue"] = str(g_opt.get("reply", ""))
			return "赠予%s「%s」（信赖 +%d）" % [str(ch.get("name", "")), str(g_opt.get("label", "")), gain]
		"heal":
			var inj := int(ch.get("injuredMonthsLeft", 0))
			if inj <= 0:
				return _error("%s当前并未负伤" % str(ch.get("name", "")))
			if not _pay(s, Interactions.GIFT_HEAL_COST):
				return _error("需 4 捆草药与 15 金方可调治")
			var next_inj := maxi(0, inj - 2)
			ch["injuredMonthsLeft"] = next_inj
			ch["affinity"] = clampi(cur_aff + 5, 0, 100)
			ch["lastDialogue"] = "「多谢领主赐药调理，%s！」" % ("伤势已大为好转，即刻便可复职" if next_inj == 0 else "尚需静养 %d 月" % next_inj)
			return "赐药调治%s（伤期 %d→%d 月）" % [str(ch.get("name", "")), inj, next_inj]
		"dismiss":
			s.roster.erase(ch)
			for l in s.legions:
				if str(l.get("commanderId", "")) == cid:
					l["commanderId"] = null
			for d in s.districts:
				if str(d.get("governorId", "")) == cid:
					d["governorId"] = null
			s.empire.governors = s.empire.governors.filter(func(g): return str(g.get("characterId", "")) != cid)
			return "礼送%s离任" % str(ch.get("name", ""))
		"mission":
			var mid := str(a.get("missionId", ""))
			var m_opt := {}
			for item_v in Interactions.get_mission_options(ch, s):
				if item_v is Dictionary and str((item_v as Dictionary).get("id", "")) == mid:
					m_opt = item_v as Dictionary
					break
			if m_opt.is_empty():
				return _error("该差事当前不可执行")
			if int(ch.get("injuredMonthsLeft", 0)) > 0 and mid != "egg_yusang_recharge":
				return _error("%s负伤在身，暂无法领命行事" % str(ch.get("name", "")))
			var cd_left := Interactions.mission_cooldown_left(ch, mid, turn)
			var cd_len := int(m_opt.get("cooldownMonths", 0))
			if cd_len > 0 and cd_left > 0:
				return _error("该差事尚需冷却 %d 月" % cd_left)
			if m_opt.has("requiresMinAffinity") and cur_aff < int(m_opt["requiresMinAffinity"]):
				return _error("需信赖达到 %d 方可触发" % int(m_opt["requiresMinAffinity"]))
			if bool(m_opt.has("requiresDragonOrAffinity")):
				var seen_d: Array = s.get("seenEventIds", [])
				var met_dragon := seen_d.has("flag:chain_dragon_covenant") or seen_d.has("flag:chain_dragon_iron") or seen_d.has("flag:chain_dragon_truth")
				if not met_dragon and cur_aff < int(m_opt["requiresDragonOrAffinity"]):
					return _error("需先经历利维希德龙使事件，或信赖达到 %d" % int(m_opt["requiresDragonOrAffinity"]))
			if bool(m_opt.has("requiresFoxOrAffinity")):
				var fp := Interactions.get_fox_compendium_progress(s)
				if not bool(fp["ready"]) and cur_aff < int(m_opt["requiresFoxOrAffinity"]):
					return _error("需《北陆雪狐图鉴》满 9 页，或信赖达到 %d" % int(m_opt["requiresFoxOrAffinity"]))
			if not _pay(s, m_opt.get("cost", {})):
				return _error("执行该差事所需资源不足")
			var overloaded := false
			if cd_len > 0:
				if cid == Interactions.FOUR_SPIRITS:
					var deadlines: Dictionary = ch.get_or_add("fourSpiritCooldowns", {})
					deadlines[mid] = turn + cd_len
					if mid in Interactions.SPIRIT_MISSIONS:
						var status := Interactions.four_spirit_status(ch, turn)
						overloaded = status.assigned == Interactions.SPIRIT_MISSIONS.size()
						if overloaded:
							ch["fourSpiritOverloadUntil"] = turn + cd_len + 1
				else:
					ch["missionCooldownUntil"] = turn + cd_len
			var one_flag := str(m_opt.get("oneShotFlag", ""))
			if not one_flag.is_empty() and not s.seenEventIds.has(one_flag):
				s.seenEventIds.append(one_flag)

			var reply := ""
			var summary := ""
			var aff_gain := 6
			match mid:
				"role_steward_audit":
					var g_gain := 25 + int(ch.get("stewardship", 5)) * 3
					E.apply_resource_delta(s, { "gold": g_gain })
					if cur_aff >= Interactions.HEART_BOND_MIN:
						s.population.order = clampi(int(s.population.order) + 2, 0, 100)
					reply = "「各区块账簿已逐笔复核完毕，追回并节余 %d 金。」" % g_gain
					summary = "%s核查府库账目，增收 %d 金" % [str(ch.get("name", "")), g_gain]
				"role_general_drill":
					for l in _armies(s):
						l.morale = clampi(int(l.morale) + 10, 0, 100)
						l.organization = 100
					reply = "「全军校场阅兵操练毕！士气大振，组织度已整备至十成。」"
					summary = "%s督军操练，全军士气 +10、组织度回满" % str(ch.get("name", ""))
				"role_engineer_rush":
					var rushed := _rush_buildings_by_one_month(s)
					if rushed > 0:
						reply = "「已亲赴工坊督造，全领 %d 处工程工期提前一月！」" % rushed
						summary = "%s工坊督造，%d 处工程工期 -1 月" % [str(ch.get("name", "")), rushed]
					else:
						E.apply_resource_delta(s, { "tools": 3, "weapons": 3 })
						reply = "「领地眼下暂无在建工程，便顺手带领匠师多锻了 3 套工具与 3 批兵器。」"
						summary = "%s督造产出工具 +3、武器 +3" % str(ch.get("name", ""))
				"role_merchant_intel":
					var mg := 30 + int(ch.get("diplomacy", 5)) * 2
					E.apply_resource_delta(s, { "gold": mg })
					var tip := _merchant_market_tip(s)
					reply = "「顺着水路跑了一趟短线套利，净赚 %d 金。另打探得行情：%s」" % [mg, tip]
					summary = "%s商路套利 +%d 金并带回行情密报" % [str(ch.get("name", "")), mg]
				"role_priest_care":
					s.population.order = clampi(int(s.population.order) + 4, 0, 100)
					for mem in s.roster:
						if int(mem.get("injuredMonthsLeft", 0)) > 0:
							mem["injuredMonthsLeft"] = maxi(0, int(mem["injuredMonthsLeft"]) - 1)
					reply = "「祈福与煎药均已行遍街巷，领民安心，伤者痛楚亦已舒缓。」"
					summary = "%s祈福抚恤，治安 +4 且伤员恢复加速" % str(ch.get("name", ""))
				"egg_apxia_lantern":
					s.population.order = clampi(int(s.population.order) + 4, 0, 100)
					s.reputation = clampi(int(s.reputation) + 2, -100, 100)
					for l in _armies(s):
						l.morale = clampi(int(l.morale) + 6, 0, 100)
					reply = "阿普希娅提着初火灯盏走过夜街与营帐，笑语温柔：「今晚的风很暖，大家都安安心心睡个好觉吧！」"
					summary = "阿普希娅星火巡街：治安 +4、全军士气 +6、声望 +2"
				"egg_apxia_letter":
					E.apply_resource_delta(s, { "relics": 1, "gold": 40 })
					s.reputation = clampi(int(s.reputation) + 5, -100, 100)
					aff_gain = 10
					reply = "铜板背面浮现出 APXS 留下的星火铭文：「愿灯影常伴吾女与执笔之人。」阿普希娅眼眶微红，随后露出灿烂笑容。"
					summary = "展读初火家书：遗物 +1、金 +40、声望 +5，初火灯影治安永久 +1"
				"egg_aleketr_diplomacy":
					var touched := 0
					for f in s.factions:
						if bool(f.get("alive", false)) and not bool(f.get("atWarWithPlayer", false)):
							f["opinion"] = clampi(int(f.get("opinion", 0)) + 5, -100, 100)
							touched += 1
					s.reputation = clampi(int(s.reputation) + 3, -100, 100)
					reply = "Aleketr 挥毫写就七国风雅国书，连白银灰约旧典都引得滴水不漏：「共 %d 国君主回函致意，声望稳稳上涨！」" % touched
					summary = "Aleketr 润笔外交礼书：%d 国好感 +5、声望 +3" % touched
				"egg_aleketr_notes":
					E.apply_resource_delta(s, { "magicMaterials": 6, "manaCrystal": 2 })
					s.reputation = clampi(int(s.reputation) + 8, -100, 100)
					aff_gain = 10
					reply = "七十页《利维希德龙鳞与风物详考》终于线装成册！各地学者争相传抄，附带赠来魔材与晶石作为润资。"
					summary = "Aleketr 装订观龙手札：魔材 +6、魔晶原石 +2、声望 +8"
				"egg_yusang_recharge":
					ch["yusangOverloadUntil"] = 0
					ch["yusangLastRushTurn"] = -99
					aff_gain = 8
					reply = "三尊使魔吸足魔能齐齐发出清脆嗡鸣，御桑揉了揉眼睛：「满血复活！Antigravity、Claude、Codex 随时待命。」"
					summary = "为御桑天陌上三尊使魔续费魔能，解除过载休眠"
				"egg_yusang_antigravity", "egg_yusang_claude", "egg_yusang_codex":
					var last_rush := int(ch.get("yusangLastRushTurn", -99))
					var overloaded_now := (turn - last_rush) <= 3
					ch["yusangLastRushTurn"] = turn
					if overloaded_now:
						ch["yusangOverloadUntil"] = turn + 2
					var overload_note := "\n（⚠ 连续催工触发 Rate Limit：三尊使魔魔能过载休眠 1 月！）" if overloaded_now else ""
					if mid == "egg_yusang_antigravity":
						var cnt := _rush_buildings_by_one_month(s)
						reply = "Antigravity 黄铜球仪高速旋动，重构了全领施工排期（%d 处工程工期 -1 月）。%s" % [cnt, overload_note]
						summary = "御桑指派 Antigravity 统筹排期：%d 处工程工期 -1 月" % cnt
					elif mid == "egg_yusang_claude":
						s.population.order = clampi(int(s.population.order) + 4, 0, 100)
						s.reputation = clampi(int(s.reputation) + 4, -100, 100)
						reply = "Claude 银羽笔偶一夜起草十二道安民告示，文风温润得体，领民与使节交口称赞。%s" % overload_note
						summary = "御桑指派 Claude 精修公文：治安 +4、声望 +4"
					else:
						E.apply_resource_delta(s, { "tools": 4, "weapons": 4, "metal": 4 })
						reply = "Codex 齿轮铁匣把炉膛底层铭文重写了一遍，废渣率骤降，当夜多出工具、兵器与精铁各 4 份！%s" % overload_note
						summary = "御桑指派 Codex 重构铭文：工具 +4、武器 +4、金属 +4"
				"egg_sue_fox_scout":
					var revealed := _reveal_frontier_fog(s, 6)
					E.apply_resource_delta(s, { "herbs": 4 })
					var raid_txt := ""
					if s.raidWarnings.size() > 0:
						var w: Dictionary = s.raidWarnings[0]
						var old_str := int(w.get("strength", 35))
						var new_str := maxi(10, roundi(float(old_str) * 0.75))
						w["strength"] = new_str
						raid_txt = "；白狐还潜入游匪营地咬断粮袋，使其兵力 %d→%d" % [old_str, new_str]
					reply = "三只雪狐叼着草药从林雾里钻回来，顺道替你摸清了 %d 处未知地貌%s。" % [revealed, raid_txt]
					summary = "Suethekitten 雪狐探雾：点亮 %d 格迷雾、草药 +4%s" % [revealed, raid_txt]
				"egg_sue_nine_tails":
					E.apply_resource_delta(s, { "relics": 1, "herbs": 10, "wood": 30 })
					s.reputation = clampi(int(s.reputation) + 6, -100, 100)
					aff_gain = 10
					reply = "《北陆雪狐图鉴》最后一页落笔之时，林梢真的掠过九道如雪银尾，山林留下一件古艾格斯遗物与满筐草木。"
					summary = "Suethekitten 合卷《雪狐图鉴》：遗物 +1、草药 +10、木 +30、声望 +6"
				"egg_xiaolin_frost_prayer":
					var winter_extra := 2 if str(s.get("season", "")) == "winter" else 0
					var ord_gain := 5 + winter_extra
					s.population.order = clampi(int(s.population.order) + ord_gain, 0, 100)
					for l in _armies(s):
						l.morale = clampi(int(l.morale) + 6, 0, 100)
					for mem in s.roster:
						if int(mem.get("injuredMonthsLeft", 0)) > 0:
							mem["injuredMonthsLeft"] = maxi(0, int(mem["injuredMonthsLeft"]) - 1)
					reply = "药房支起大锅熬了半宿姜茶与草药汤，街巷和营帐都分了个遍。小凛抖了抖袖口沾着的雪沫：「手脚暖和了，伤也能好得快些。」"
					summary = "小凛霜花暖炉祈福：治安 +%d、全军士气 +6，伤员伤期额外 -1 月" % ord_gain
				"egg_xiaolin_hydrangea_charm":
					E.apply_resource_delta(s, { "relics": 1, "herbs": 8 })
					s.reputation = clampi(int(s.reputation) + 5, -100, 100)
					aff_gain = 10
					reply = "小凛把一枚绣着淡蓝绣球花的布囊塞进你手里，耳根微微发红：「别乱丢啊，里头塞了我晒了三季的安神草药，夜里批公文带着能睡踏实点。」"
					summary = "小凛结绣球护符：遗物 +1、草药 +8、声望 +5"
				"egg_four_vent":
					ch.erase("fourSpiritOverloadUntil")
					aff_gain = 0
					reply = "魔晶凉了下来。龙娘刚说完「情况一直在掌控中」，小克就举起了手：「可你刚才还问我，冒烟的是魔晶还是你的尾巴。」"
					summary = "四灵魔晶散热，免去额外 1 个月的冷却"
				"egg_four_deepseek":
					E.apply_resource_delta(s, { "gold": 45, "tools": 3 })
					reply = "大肥鱼用鲸尾压住账簿：「这账，我看过了。七笔虚报，笔笔都写着『零头』。45 金，3 套工具。您管这叫零头，您自己信吗？」"
					summary = "魔导并行智库（大肥鱼）核账省费：金币 +45、工具 +3"
				"egg_four_claude":
					var touched_c := 0
					for f in s.factions:
						if bool(f.get("alive", false)) and not bool(f.get("atWarWithPlayer", false)):
							f["opinion"] = clampi(int(f.get("opinion", 0)) + 3, -100, 100)
							touched_c += 1
					s.population.order = clampi(int(s.population.order) + 4, 0, 100)
					s.reputation = clampi(int(s.reputation) + 3, -100, 100)
					reply = "小克交回印章：「回函送往了 %d 国。您写的『举城欢庆』我也改了。街上确实安静了许多，可我只看见两个人在庆祝。」" % touched_c
					summary = "魔导并行智库（小克）修礼安民：治安 +4、声望 +3、%d 国好感 +3" % touched_c
				"egg_four_gemini":
					s.tech["carry"] = int(s.tech.get("carry", 0)) + 45
					var revealed_g := _reveal_frontier_fog(s, 4)
					reply = "哈基米竖起耳朵：「推演极其顺利！科研多了 45 点，地图新亮了 %d 格。还有一件极其重要的事……谁把我的星星发卡画进图例里了？」" % revealed_g
					summary = "魔导并行智库（哈基米）星图推演：科研结余 +45 点、点亮 %d 格迷雾" % revealed_g
				"egg_four_gpt":
					s.population.order = clampi(int(s.population.order) + 2, 0, 100)
					for l in _armies(s):
						l.morale = clampi(int(l.morale) + 8, 0, 100)
					var rushed_g := _rush_buildings_by_one_month(s)
					if rushed_g > 0:
						reply = "龙娘把工期表推过来：「%d 处工程各省了一个月。先说清楚，我只答应提前一个月。您手里那把剪彩用的剪刀，可以先放下了。」" % rushed_g
						summary = "魔导并行智库（龙娘）全局统筹：全军士气 +8、治安 +2、%d 处工程工期 -1 月" % rushed_g
					else:
						E.apply_resource_delta(s, { "gold": 30 })
						reply = "龙娘把钱袋放上桌：「先声明，没工程可赶，跟我偷懒是两回事。军心稳住了，还收回 30 金。扣掉您给的 15 金，您看，账也对得上。」"
						summary = "魔导并行智库（龙娘）全局统筹：全军士气 +8、治安 +2、金币 +30"
				"egg_four_council":
					s.tech["carry"] = int(s.tech.get("carry", 0)) + 90
					E.apply_resource_delta(s, { "relics": 1, "magicMaterials": 4 })
					s.reputation = clampi(int(s.reputation) + 6, -100, 100)
					aff_gain = 10
					reply = "四小只难得谁也没抢谁的话头，围着沙盘通宵合写了一卷《黑铁并行总纲》。天亮时案头多出一件古旧遗物与满满一匣魔能笔记，研究院的进度条也跟着跳了一大截。"
					summary = "召开四灵联席圆桌：科研结余 +90 点、遗物 +1、魔材 +4、声望 +6"
				"bond_split_ring":
					E.apply_resource_delta(s, { "relics": 1 })
					s.reputation = clampi(int(s.reputation) + 8, -100, 100)
					for l in _armies(s):
						l.morale = clampi(int(l.morale) + 10, 0, 100)
					for mem in s.roster:
						if str(mem.get("id", "")) in ["tavern_general_orlando", "evt_char_cedric_greyrose"]:
							mem["affinity"] = clampi(Interactions.get_affinity(mem) + 10, 0, 100)
					aff_gain = 0
					reply = "奥兰多与塞德里克将两半圣加兰契约戒并置烛下，断口严丝合缝，旧帝国军阵徽记重现清辉！"
					summary = "奥兰多与塞德里克合验半枚裂戒：遗物 +1、声望 +8、全军士气 +10"
				"bond_sue_xiaolin_album":
					E.apply_resource_delta(s, { "herbs": 10, "food": 25 })
					s.population.order = clampi(int(s.population.order) + 4, 0, 100)
					s.reputation = clampi(int(s.reputation) + 6, -100, 100)
					for mem in s.roster:
						if str(mem.get("id", "")) in ["egg_char_suethekitten", "egg_char_xiaolin"]:
							mem["affinity"] = clampi(Interactions.get_affinity(mem) + 10, 0, 100)
					aff_gain = 0
					reply = "内庭炉火边，Suethekitten 执笔画雪狐，小凛一边挑刺说他把耳朵画歪了，一边替他研墨添色。两只白狐挤在炭盆旁打起了呼噜，画册末页总算多了几分烟火气。"
					summary = "Suethekitten 与小凛合绘雪狐暖记：草药 +10、粮 +25、治安 +4、声望 +6"
			if overloaded:
				reply += "\n魔晶烫得能煮茶了！四份差事均已办妥，魔能过载使每人多冷却 1 个月。"
				summary += "（四灵魔能过载，冷却延长 1 个月）"
			ch["affinity"] = clampi(cur_aff + aff_gain, 0, 100)
			if not reply.is_empty():
				ch["lastDialogue"] = reply
			return summary
	return _error("无效的人物互动指令")


static func _rush_buildings_by_one_month(s: Dictionary) -> int:
	var rushed := 0
	for d in s.districts:
		if not H.is_domestic_hex(C.lookup(s.hexes, d.hexId), "player"):
			continue
		if d.get("expansionMonths", 0) > 0:
			_advance_expansion(d, 1)
			rushed += 1
		for b in d.buildings:
			if int(b.get("monthsLeft", 0)) <= 0:
				continue
			b.monthsLeft = maxi(0, int(b.monthsLeft) - 1)
			rushed += 1
			if b.monthsLeft == 0:
				b.activeLevel = b.level
	return rushed


static func _merchant_market_tip(s: Dictionary) -> String:
	var market: Dictionary = s.get("market", {}) if s.get("market", {}) is Dictionary else {}
	var low_k := ""
	var low_v := 999
	var high_k := ""
	var high_v := -1
	for k in C.TRADABLE_RESOURCES:
		var v := int(market.get(k, 100))
		if v < low_v:
			low_v = v
			low_k = str(k)
		if v > high_v:
			high_v = v
			high_k = str(k)
	var names := { "food": "粮食", "wood": "木材", "stone": "石料", "metal": "金属", "manaCrystal": "魔晶原石", "magicMaterials": "魔材", "herbs": "草药", "tools": "工具", "weapons": "武器" }
	return "当前 %s 偏低（%d%%）宜买入，%s 偏高（%d%%）可逢高出货。" % [str(names.get(low_k, low_k)), low_v, str(names.get(high_k, high_k)), high_v]


static func _reveal_frontier_fog(s: Dictionary, limit: int) -> int:
	var tiles := {}
	var frontier := []
	for h in s.hexes:
		tiles[h.id] = h
		if h.get("ownerId") == "player":
			frontier.append(h)
	var revealed := 0
	for base_h in frontier:
		for n_id in H.get_neighbor_ids(int(base_h.q), int(base_h.r)):
			var nh: Dictionary = tiles.get(n_id, {})
			if nh.is_empty():
				continue
			if not bool(nh.get("explored", false)):
				nh["explored"] = true
				revealed += 1
				if revealed >= limit:
					return revealed
			for nn_id in H.get_neighbor_ids(int(nh.q), int(nh.r)):
				var nnh: Dictionary = tiles.get(nn_id, {})
				if not nnh.is_empty() and not bool(nnh.get("explored", false)):
					nnh["explored"] = true
					revealed += 1
					if revealed >= limit:
						return revealed
	return revealed

static func _finish(s,kind):
	var text = History.build_ending_epilogue(s,kind)
	s.ending = {"type":kind,"turn":s.turn,"year":s.year,"month":s.month,"title":text.title,"epilogue":text.epilogue}

static func _resolve(s,id):
	var event = s.pendingEvent
	var choice = C.lookup(event.choices,id) if event else {}
	if not choice or M.get_total_army_size(s)<choice.get("requiresMinArmySize",0): return _error("选项无效或军力不足")
	if not _pay(s,choice.get("cost",{})): return _error("资源不足")
	var o = choice.outcome
	E.apply_resource_delta(s,o.get("resourceDelta",{}))
	s.population.civilians += o.get("civiliansDelta",0)
	s.population.order += o.get("orderDelta",0)
	s.reputation += o.get("reputationDelta",0)
	for l in _armies(s): l.morale = clampi(l.morale+o.get("moraleDelta",0),0,100)
	var f = C.lookup(s.factions,o.get("factionId"))
	if f: f.opinion += o.get("opinionDelta",0)
	if o.get("grantCharacter") and not C.lookup(s.roster,o.grantCharacter.id):
		s.roster.append(o.grantCharacter.duplicate(true))
		s.tavernCandidates = s.tavernCandidates.filter(func(c): return c.id!=o.grantCharacter.id)
	s.pendingEvent = null
	if event.id not in s.seenEventIds: s.seenEventIds.append(event.id)
	var story_flag = o.get("storyFlag", "")
	if story_flag is String and not story_flag.is_empty() and story_flag not in s.seenEventIds:
		s.seenEventIds.append(story_flag)
	var message = "事件："+event.title+"，"+o.summaryText
	if event.id == "egg_four_spirits_council":
		message = Interactions.display_spirit_names(message)
	var remove_id = o.get("removeCharacterId", "")
	if remove_id is String and not remove_id.is_empty():
		var departed = C.lookup(s.roster, remove_id)
		if not departed.is_empty():
			s.roster.erase(departed)
			for l in s.legions:
				if l.get("commanderId") == remove_id:
					l.commanderId = null
			for d in s.districts:
				if d.get("governorId") == remove_id:
					d.governorId = null
			s.empire.governors = s.empire.governors.filter(func(g): return g.get("characterId") != remove_id)
			message += "，" + str(departed.get("name", "")) + "怒而拂袖离去"
	var risk = o.get("assassinationRisk",0)*(0.8 if s.empire.activeDecree=="arcane_inquisition" else 1.0)
	if risk and C.roll(s)<risk:
		if not s.heir.registered: _finish(s,"halt_defeat")
		else:
			s.lordName = s.heir.name
			s.heir = {"name":"","title":"","registered":false}
			message += "，领主遇刺，"+s.lordName+"继位"
	return message

static func _eligible(s):
	if not s.pendingEvent: return true
	for c in s.pendingEvent.choices:
		if M.get_total_army_size(s)>=c.get("requiresMinArmySize",0) and E.has_resources(s.resources,c.get("cost",{})): return true
	return false

static func _lost(s):
	return not M.get_total_army_size(s) and not C.lookup(s.hexes,"player","ownerId")

static func _ending(s):
	var alive = s.factions.filter(func(f): return f.alive)
	var crowns = alive.filter(func(f): return f.tier in ["kingdom","empire"])
	if _lost(s): _finish(s,"nameless_defeat")
	elif s.empire.established and alive.all(func(f): return f.isVassalOfPlayer): _finish(s,"world_hegemony_victory")
	elif _at_least(s,"king") and crowns and crowns.all(func(f): return f.hasAlliance) and alive.all(func(f): return not f.atWarWithPlayer):
		_finish(s,"co_governance_victory")

static func _resolve_pending_envoys(s: Dictionary) -> Array:
	var reports: Array = []
	var queue: Array = s.get("pendingEnvoys", []) if s.get("pendingEnvoys", []) is Array else []
	s["pendingEnvoys"] = []
	var aleketr_active := _has_active_officer(s, "egg_char_aleketr")
	for ev_var in queue:
		if not (ev_var is Dictionary):
			continue
		var ev: Dictionary = ev_var
		var f := C.lookup(s.factions, str(ev.get("factionId", "")))
		if f.is_empty() or not bool(f.get("alive", false)):
			reports.append("%s已覆灭，使团无功而返" % str(ev.get("factionName", "外邦")))
			continue
		var kind := str(ev.get("kind", ""))
		if not W.player_war_with(s, str(f.id)).is_empty() or not W.ally_war_with(s, str(f.id)).is_empty():
			reports.append("%s已与我方兵戎相见，使团撤回" % str(f.name))
			continue
		var envoy_race := str(ev.get("envoyRace", s.get("race", "human")))
		var envoy_name := str(ev.get("officerName", "特使"))
		var dip_skill := int(ev.get("diplomacySkill", 0))
		var is_est := kind == "establish_contact"
		var rb := calc_envoy_race_bonus(envoy_race, f, is_est)
		var r_op := int(rb["opinionDelta"])
		var r_rep := int(rb["repDelta"])
		var r_gold := int(rb["goldBonus"])
		var r_note := str(rb["note"])
		var note_tail := ("（%s）" % r_note) if not r_note.is_empty() else ""

		match kind:
			"establish_contact":
				f["contacted"] = true
				var op_gain := roundi(float(dip_skill) * 0.5) + r_op
				f["opinion"] = clampi(int(f.opinion) + op_gain, -100, 100)
				s["reputation"] = int(s.reputation) + 1 + r_rep
				if r_gold > 0:
					s.resources.gold += r_gold
				reports.append("%s与%s正式建交（好感%s%s）" % [envoy_name, str(f.name), "+%d" % op_gain if op_gain >= 0 else str(op_gain), note_tail])
			"improve":
				var base_op := 24 if str(ev.get("giftMode", "gold")) == "preferred" else 15
				var egg_bonus := 8 if aleketr_active else 0
				var total_op := base_op + dip_skill + egg_bonus + r_op
				f["opinion"] = clampi(int(f.opinion) + total_op, -100, 100)
				reports.append("%s向%s递交礼单（好感 +%d%s）" % [envoy_name, str(f.name), total_op, note_tail])
			"scout_transit":
				f["hasScoutTransit"] = true
				f["opinion"] = clampi(int(f.opinion) + maxi(0, r_op), -100, 100)
				reports.append("%s与%s签订斥候过境协议，斥候可穿行其境%s" % [envoy_name, str(f.name), note_tail])
			"exchange_maps":
				var tiles := TR.hex_index(s)
				var cnt := 0
				for h in s.hexes:
					if str(h.get("ownerId", "")) == str(f.id):
						H.reveal(s.hexes, h, 2, tiles)
						cnt += 1
				var new_fs := _sync_faction_discoveries(s, tiles)
				f["opinion"] = clampi(int(f.opinion) + 3 + maxi(0, r_op), -100, 100)
				var f_txt := ("，探明邻邦：%s" % "、".join(new_fs)) if not new_fs.is_empty() else ""
				reports.append("%s与%s互换舆图（揭明 %d 处疆域%s）%s" % [envoy_name, str(f.name), cnt, f_txt, note_tail])
			"non_aggression":
				f["nonAggressionMonths"] = C.ENVOY_NAP_MONTHS
				f["opinion"] = clampi(int(f.opinion) + 4 + maxi(0, r_op), -100, 100)
				s["reputation"] = int(s.reputation) + 2
				reports.append("%s与%s缔结 %d 月互不侵犯条约%s" % [envoy_name, str(f.name), C.ENVOY_NAP_MONTHS, note_tail])
			"trade":
				f["hasTradePact"] = true
				f["opinion"] = clampi(int(f.opinion) + maxi(0, r_op), -100, 100)
				s["reputation"] = int(s.reputation) + 3 + r_rep
				reports.append("%s与%s签订通商协定%s" % [envoy_name, str(f.name), note_tail])
			"alliance":
				f["hasAlliance"] = true
				f["hasScoutTransit"] = true
				f["opinion"] = clampi(int(f.opinion) + maxi(0, r_op), -100, 100)
				s["reputation"] = int(s.reputation) + 6 + r_rep
				reports.append("%s与%s正式缔结同盟%s" % [envoy_name, str(f.name), note_tail])
			"demand_vassal":
				W._make_vassal(f)
				W.update_relation(f)
				reports.append("%s受命%s宣誓臣服纳贡" % [envoy_name, str(f.name)])
	return reports


static func _recover_organization(s: Dictionary) -> void:
	var org_tech := Tech.bonus(s, "orgRecovery")
	for l in s.legions:
		if bool(l.get("forcedMarch", false)):
			continue
		var owner_id := str(l.get("ownerId", ""))
		var l_race := str(s.race) if owner_id == "player" else str(C.lookup(s.factions, owner_id).get("race", "human"))
		var rec := int((C.RACE_MODIFIERS.get(l_race, C.RACE_MODIFIERS.human) as Dictionary).get("orgRecovery", 25))
		if s.season == "winter" and l_race != "giant":
			rec = roundi(float(rec) * 0.6)
		if owner_id == "player":
			var lh := C.lookup(s.hexes, str(l.get("hexId", "")))
			if not lh.is_empty() and str(lh.get("ownerId", "")) == "player" and lh.get("districtId", null) != null:
				rec += 5
		if owner_id == "player": rec += org_tech
		l["organization"] = clampi(int(l.get("organization", 100)) + rec, 0, 100)

static func _advance_calendar(s: Dictionary) -> void:
	s.turn += 1
	s.month += 1
	if s.month>12:
		s.month = 1
		s.year += 1
	s.season = C.get_season_by_month(s.month)
	E.step_market_month(s)

# 看海月结后的精简刷新：只维护 AI 下月推演与确定性会用到的字段
static func _refresh_observer(s: Dictionary) -> void:
	if not (s.get("scouts") is Array):
		s["scouts"] = []
	for l in s.legions:
		l["forcedMarch"] = false
	s.legions = s.legions.map(func(l): return M.stats(l, s, false))
	for l in s.legions:
		l.movesLeft = l.mobility
		var domestic: bool = str(l.get("ownerId", "")) == "player" and int(l.get("size", 0)) > 0 and not bool(l.get("isEmbarked", false)) and not M.is_pure_air_legion(l) and H.is_domestic_hex(C.lookup(s.hexes, str(l.get("hexId", ""))), "player")
		l["domesticMovesLeft"] = C.DOMESTIC_MOVE_BONUS if domestic else 0
		l["roadMovesLeft"] = C.ROAD_MOVE_BONUS if domestic else 0
	for f in s.factions:
		F.update_relation(f)

# 军港易手和外交关系变动时立即复核，防止失效的封锁或撤销的商路多占用一个月。
static func _sea_changes(s: Dictionary, tiles: Dictionary = {}) -> Array:
	if tiles.is_empty(): tiles = TR.hex_index(s)
	var notes := Sea.check_ports(s, tiles)
	notes.append_array(ControlSea.reconcile(s, tiles))
	notes.append_array(SeaTrade.check_routes(s, tiles))
	return notes


static func _shipping_month(s: Dictionary) -> Array:
	var notes := _sea_changes(s)
	notes.append_array(Piracy.month(s))
	notes.append_array(SeaTrade.month(s))
	return notes


# 看海月结：只推演各国，次序与 _month 一致
static func _observer_month(s: Dictionary) -> void:
	var before := Observer.snapshot(s)
	Commerce.step(s)
	var naval_news := ControlSea.defend_coasts(s)
	naval_news.append_array(Navy.month(s))
	naval_news.append_array(Sea.advance_routes(s))
	var pact_news := Brain.step_month(s,C.roll.bind(s))
	var moves := F.step_factions_month(s,C.roll.bind(s))
	naval_news.append_array(_shipping_month(s))
	TR.step_outposts_month(s)
	var war_notes := W.step_wars_month(s,C.roll.bind(s))
	naval_news.append_array(_sea_changes(s))
	naval_news.append_array(Sea.resolve_contacts(s))
	naval_news.append_array(ControlSea.reconcile(s))
	var news := Observer.headlines(s, before, pact_news, war_notes)
	# 战报已覆盖海战，避免与同一条航行通知重复。
	for note: String in naval_news:
		if not news.any(func(item): return note.begins_with(str(item))): news.append(note)
	s.lastWorldMoves = (news + moves).slice(0, 6)
	_recover_organization(s)
	Observer.record(s, news)
	_advance_calendar(s)
	_refresh_observer(s)

static func _month(s):
	var marches := _march_orders(s)
	E.settle_limits(s)
	var bonuses = E.calculate_district_bonuses(s)
	var ledger = E.ledger(s,bonuses)
	var p = s.population
	var deficit = s.resources.gold+ledger.net.gold<0
	var short_magic = s.resources.magicMaterials+ledger.net.magicMaterials<0
	var labs = bonuses.alchemy
	TR.apply_influence_month(s)
	var treasury_before := int(s.resources.gold)
	E.apply_resource_delta(s,ledger.net)
	Navy.set_paid(s, "player", not deficit)
	M.step_gear(s, ledger.gear.paidPct)
	var trade_settlement := E.settle_auto_trades(s)
	if not trade_settlement.is_empty():
		ledger["autoTradeSettlement"] = {"orders": trade_settlement.orders, "net": trade_settlement.net}
		for at_note in trade_settlement.notes:
			ledger.actionsTaken.append(str(at_note))
	for note in Commerce.step(s): ledger.actionsTaken.append(note)
	s["magicPurchasedThisMonth"] = 0
	p.civilians = ledger.populationEnd
	p.lastGrowth = ledger.populationGrowth
	p.order = clampi(p.order+ledger.orderDelta,0,100)
	p.consecutiveShortageMonths = p.consecutiveShortageMonths+1 if ledger.foodShortage else 0
	p.consecutiveDeficitMonths = p.consecutiveDeficitMonths+1 if deficit else 0
	var xiaolin_heal := int(_has_active_officer(s, "egg_char_xiaolin"))
	for c in s.roster: c.injuredMonthsLeft = maxi(0,c.injuredMonthsLeft-1-int(labs>0)-xiaolin_heal)
	var apxia_morale = 3 if _has_active_officer(s, "egg_char_apxia") else 0
	var att_morale := int(E.get_subject_attitude(int(round(float(p.order)))).moraleDelta)
	for l in _armies(s):
		var penalty = (10 if deficit else 0)+(12 if ledger.foodShortage else 0)
		if short_magic and (l.units.mage or l.units.special): penalty += 15
		l.morale = clampi(l.morale+mini(10,labs*4)+apxia_morale+att_morale-penalty,0,100)
	var envoy_reports := _resolve_pending_envoys(s)
	for f in s.factions:
		if int(f.get("nonAggressionMonths", 0)) > 0:
			f["nonAggressionMonths"] = maxi(0, int(f.get("nonAggressionMonths", 0)) - 1)
	for er in envoy_reports:
		ledger.actionsTaken.append(str(er))
	ledger.actionsTaken.append_array(ControlSea.defend_coasts(s))
	ledger.actionsTaken.append_array(Navy.month(s))
	ledger.actionsTaken.append_array(Sea.advance_routes(s))
	var pact_news := Brain.step_month(s,C.roll.bind(s))
	var world_moves := F.step_factions_month(s,C.roll.bind(s))
	ledger.actionsTaken.append_array(_shipping_month(s))
	for note in TR.step_outposts_month(s):
		ledger.actionsTaken.append(str(note))
	ledger.populationEnd = p.civilians
	TR.step_control_month(s)
	var war_notes := W.step_wars_month(s,C.roll.bind(s))
	var crisis: Array = W.step_vassals_month(s) + W.step_unrest_month(s,C.roll.bind(s)) + war_notes.urgent
	crisis.append_array(_sea_changes(s))
	crisis.append_array(Sea.resolve_contacts(s))
	crisis.append_array(ControlSea.reconcile(s))
	W.sync_flags(s)
	for note in crisis:
		ledger.actionsTaken.append(str(note))
	s.lastWorldMoves = (crisis + envoy_reports + pact_news + world_moves + war_notes.news).slice(0, 6)
	for note in E.step_stocks_month(s, ledger):
		ledger.actionsTaken.append(str(note))
	for note in E.step_companies_month(s, ledger):
		ledger.actionsTaken.append(str(note))
	if s.get("taxPolicy") is Dictionary and bool(s.taxPolicy.get("warTax", false)):
		var still_at_war: bool = s.factions.any(func(f): return bool(f.alive) and bool(f.atWarWithPlayer))
		if not still_at_war:
			s.taxPolicy["warTax"] = false
	_recover_organization(s)
	ledger.worldChanges = s.lastWorldMoves.duplicate()
	# 货物送达和截获时已入库。月报只归集当期实收，劫失的预期货值不再从国库扣除。
	if s.get("seaTradeLedger", {}).get("turn") == s.turn:
		ledger["seaTrade"] = s.seaTradeLedger.duplicate()
		var received := int(ledger.seaTrade.earned) + int(ledger.seaTrade.plunder)
		if deficit and ledger.seaTrade.earned > 0:
			ledger.seaTrade["shortfall"] = -treasury_before - ledger.net.gold
		ledger.goldBreakdown.income["seaTrade"] = received
		ledger.income.gold += received
		ledger.net.gold += received
	for note in Tech.step_month(s): ledger.actionsTaken.append(note)
	var yusang_speed = 1 if _has_active_officer(s, "egg_char_yusang") else 0
	for d in s.districts:
		if not H.is_domestic_hex(C.lookup(s.hexes, d.hexId), "player"): continue
		if _advance_expansion(d, 1 + C.SEASON_EFFECTS[s.season].buildSpeedBonus + yusang_speed):
			ledger.actionsTaken.append("%s扩建完成，现有 %d 个建筑槽" % [d.name, d.maxBuildings])
		for b in d.buildings:
			if not b.monthsLeft: continue
			b.monthsLeft = maxi(0,b.monthsLeft-1-C.SEASON_EFFECTS[s.season].buildSpeedBonus-yusang_speed)
			if not b.monthsLeft:
				b.activeLevel = b.level
				if b.type == "lighthouse":
					var beacon := C.lookup(s.hexes, d.hexId)
					for h: Dictionary in s.hexes:
						if h.terrain == "ocean" and H.hex_distance(h, beacon) <= 2 + b.activeLevel: h.explored = true
				ledger.actionsTaken.append(d.name+"的"+C.BUILDING_DEFS[b.type].name+"竣工")
	_refresh(s)
	if not trade_settlement.is_empty():
		var treasury_after := int(s.resources.gold)
		ledger.autoTradeSettlement["treasury"] = {"before": treasury_before, "after": treasury_after, "change": treasury_after - treasury_before}
	if _step_auto_replenish(s, ledger): _refresh(s)
	var text = History.build_deterministic_chronicle(s,ledger)
	s.chronicles.push_front({"id":"month-"+str(s.turn),"turn":s.turn,"year":s.year,"month":s.month,"season":s.season,
		"source":"deterministic","ledger":ledger,"headline":text.headline,"body":text.body})
	_ending(s)
	if s.ending: return
	var power := construction_power(s)
	s["constructionPower"] = mini(power.cap, power.current + power.monthly)
	s.turnActions = []
	s.erase("muster")
	_advance_calendar(s)
	_tavern(s)
	_refresh(s,true)
	var sail_notices := Sea.advance_routes(s, true)
	if not marches.is_empty():
		_step_auto_marches(s, marches, ledger)
	sail_notices.append_array(ControlSea.reconcile(s))
	if not sail_notices.is_empty():
		for i in sail_notices.size():
			sail_notices[i] = "新月续航 · " + str(sail_notices[i])
		ledger.get_or_add("marchNotices", []).append_array(sail_notices)
		ledger.actionsTaken.append_array(sail_notices)
	if not marches.is_empty() or not sail_notices.is_empty():
		_refresh(s)
	s.pendingEvent = Events.pick_month_event(s,C.roll.bind(s))
	if not _eligible(s): s.pendingEvent = null

static func _reject(state,error):
	return {"ok":false,"state":state,"error":error,"notice":""}

static func dispatch_action(state: Dictionary, action: Dictionary) -> Dictionary:
	if state.ending: return _reject(state,"本局已结束")
	var end_month = action.get("type")=="END_MONTH"
	if end_month and state.pendingEvent: return _reject(state,"请先决断月度事件")
	if Observer.active(state) and not end_month: return _reject(state,"看海时不能下达政令")
	var s = state.duplicate(true)
	var notice
	if end_month and Observer.active(s):
		_observer_month(s)
		notice = s.chronicles[0].headline
	elif end_month:
		_month(s)
		notice = s.chronicles[0].headline
	else:
		notice = _act(s,action)
		if notice is Dictionary: return _reject(state,notice.error)
		var tiles := TR.hex_index(s)
		var evictions := _sea_changes(s, tiles)
		var changed_sides: bool = action.type == "VASSAL_ACTION" and W.enemies_of(s, action.factionId) != W.enemies_of(state, action.factionId)
		if changed_sides or s.wars != state.wars: evictions.append_array(Sea.resolve_contacts(s, tiles))
		evictions.append_array(ControlSea.reconcile(s, tiles))
		if not evictions.is_empty(): notice += "；" + "；".join(evictions)
		if not _eligible(s): return _reject(state,"请保留至少一个可用的事件选项")
		# 征募与遣散已在 _note_muster 里合并记录；界面偏好不算政令
		if action.type not in ["RECRUIT_UNITS", "DISBAND_UNITS", "SET_DEFAULT_UNIT", "SET_REPLENISH_TARGET"]: s.turnActions.append(notice)
		_trim_muster(s)
		_refresh(s, false, tiles)
		if not s.ending and _lost(s): _finish(s,"nameless_defeat")
	return {"ok":true,"state":s,"error":"","notice":s.ending.title if s.ending else notice}

static func serialize_game_state(state: Dictionary) -> String:
	return JSON.stringify(state,"",false,true)

static func _normalize(value):
	if value is float and is_finite(value) and absf(value)<=9007199254740991 and value==int(value):
		return int(value)
	if value is Array:
		for i in value.size(): value[i] = _normalize(value[i])
	elif value is Dictionary:
		for k in value: value[k] = _normalize(value[k])
	return value

static func _counts(obj,keys):
	if not obj is Dictionary: return false
	for k in keys:
		if not _count(obj.get(k)): return false
	return true

static func deserialize_game_state(raw_json: String) -> Variant:
	return deserialize_save(raw_json).get("state")

# 其他版本留下的存档：能识别但不再读取
static func is_outdated_save(raw_json: String) -> bool:
	var parser := JSON.new()
	if parser.parse(raw_json) != OK or not parser.data is Dictionary: return false
	var state: Variant = parser.data.get("state", parser.data)
	return state is Dictionary and state.has("hexes") and state.has("version") and not is_same(_normalize(state.version), SAVE_VERSION)

# 可选字段：本月征募登记、默认兵种、装备供应率。坏数据直接丢弃，等同缺省
static func _clean_army_prefs(s: Dictionary) -> void:
	var book := {}
	if s.get("muster") is Dictionary:
		for key in s.muster:
			var row: Variant = s.muster[key]
			if row is Dictionary and row.get("net") is int and _count(row.get("fresh")) and row.get("line") is String and "|" in key: book[key] = row
	if book.is_empty(): s.erase("muster")
	else: s["muster"] = book
	var defaults := {}
	if s.get("defaultUnits") is Dictionary:
		for cat in C.UNIT_CATEGORIES:
			if s.defaultUnits.get(cat) in C.UNIT_CATEGORIES[cat]: defaults[cat] = s.defaultUnits[cat]
	if defaults.is_empty(): s.erase("defaultUnits")
	else: s["defaultUnits"] = defaults
	for owner in [s] + (s.factions if s.get("factions") is Array else []):
		if not owner is Dictionary or not owner.has("gear"): continue
		var gear := {}
		if owner.gear is Dictionary:
			for k in C.RESOURCE_KEYS:
				if _count(owner.gear.get(k)) and int(owner.gear[k]) < 100: gear[k] = int(owner.gear[k])
		if gear.is_empty(): owner.erase("gear")
		else: owner["gear"] = gear

# 仅在内存中整理旧版经济数据，不写回原槽位。按旧版基准价折现库存。
static func _retire_gems(s: Dictionary) -> void:
	if not s.get("resources") is Dictionary or not s.resources.has("gems"): return
	if _count(s.resources.gems) and _count(s.resources.get("gold")):
		s.resources.gold += 12 * s.resources.gems
	s.resources.erase("gems")
	if s.get("market") is Dictionary: s.market.erase("gems")
	var commerce = s.get("commerce")
	if commerce is Dictionary:
		if commerce.get("orders") is Dictionary: commerce.orders.erase("gems")
		if commerce.get("posts") is Dictionary:
			for post in commerce.posts.values():
				if not post is Dictionary: continue
				for key in ["stock", "flow", "index"]:
					if post.get(key) is Dictionary: post[key].erase("gems")
	if s.get("districts") is Array:
		for d in s.districts:
			if not d is Dictionary or not d.get("buildings") is Array: continue
			for b in d.buildings:
				if b is Dictionary and b.get("type") == "market": b.erase("production")


static func deserialize_save(raw_json: String) -> Dictionary:
	var parser = JSON.new()
	if parser.parse(raw_json)!=OK or not parser.data is Dictionary: return {}
	var parsed = parser.data
	var state = parsed.get("state",parsed)
	if not state is Dictionary or not is_same(_normalize(state.get("version")), SAVE_VERSION): return {}
	var saved_at = parsed.get("savedAt",0) if parsed.has("state") else 0
	if not _count(saved_at): return {}
	var s = _normalize(state)
	var old_economy: bool = s.get("resources") is Dictionary and s.resources.has("gems")
	if old_economy: _retire_gems(s)
	s["magicPurchasedThisMonth"] = int(s.magicPurchasedThisMonth) if _count(s.get("magicPurchasedThisMonth")) else 0
	s["influence"] = int(s.influence) if _count(s.get("influence")) else C.INFLUENCE_START
	if not C.WORLD_SIZE_DEFS.has(str(s.get("worldSize", ""))):
		s["worldSize"] = "medium"
	if s.has("worldRadius"):
		var radius: Variant = s.get("worldRadius")
		if not _count(radius) or int(radius) < 1 or int(radius) > 256 or not s.get("hexes") is Array or s.hexes.size() != 1 + 3 * int(radius) * (int(radius) + 1):
			s.erase("worldRadius")
		else:
			s["worldRadius"] = int(radius)
	_store_start_options(s, s, str(s.worldSize))
	if not Observer.active(s): s.erase("observer")
	s["tech"] = Tech.sanitize(s.get("tech"), str(s.get("race", "")))
	_clean_army_prefs(s)
	Brain.clean_saved(s)
	if s.get("districts") is Array:
		for d in s.districts:
			if d is Dictionary: d["literacy"] = clampi(int(d.literacy), 0, 100) if _count(d.get("literacy")) else C.LITERACY_BASE
	if s.get("factions") is Array:
		for f in s.factions:
			if f is Dictionary:
				f["tech"] = Tech.sanitize(f.get("tech"))
				f["vassalContract"] = C.sanitize_vassal_contract(f.get("vassalContract", null))
	var raw_auto: Variant = s.get("autoTrades", {})
	var clean_auto := {}
	if raw_auto is Dictionary:
		for rk in C.TRADABLE_RESOURCES:
			var ov: Variant = (raw_auto as Dictionary).get(rk, null)
			if ov is Dictionary:
				var om := str((ov as Dictionary).get("mode", ""))
				var oa := int((ov as Dictionary).get("amount", 0))
				if om in ["buy", "sell"] and oa >= 1 and oa <= C.AUTO_TRADE_MAX_AMOUNT:
					clean_auto[rk] = {"mode": om, "amount": oa}
	s["autoTrades"] = clean_auto
	if not (s.get("market") is Dictionary):
		s["market"] = C.default_market()
	else:
		for k in C.TRADABLE_RESOURCES:
			if not s.market.has(k):
				s.market[k] = 100
			else:
				s.market[k] = clampi(int(s.market[k]), C.MARKET_MIN_INDEX, C.MARKET_MAX_INDEX)
	if not (s.get("stocks") is Dictionary):
		s["stocks"] = C.default_stocks()
	else:
		var def_stocks := C.default_stocks()
		for sid in C.STOCK_ORDER:
			if not (s.stocks.get(sid) is Dictionary):
				s.stocks[sid] = def_stocks[sid]
			else:
				var st: Dictionary = s.stocks[sid]
				var sdef: Dictionary = C.STOCK_DEFS[sid]
				st["price"] = clampi(int(st.get("price", sdef.basePrice)), int(sdef.minPrice), int(sdef.maxPrice))
				st["prevPrice"] = clampi(int(st.get("prevPrice", st["price"])), int(sdef.minPrice), int(sdef.maxPrice))
				st["shares"] = clampi(int(st.get("shares", 0)), 0, C.STOCK_MAX_SHARES)
				st["avgCost"] = maxi(0, int(st.get("avgCost", 0)))
				st["changePct"] = int(st.get("changePct", 0))
				st["note"] = str(st.get("note", "初登牌价，交投平稳"))
				st["dividendEligible"] = bool(st.get("dividendEligible", true))
				var hist: Array = []
				if st.get("history") is Array:
					for v in (st.history as Array).slice(-C.STOCK_HISTORY_MONTHS):
						if v is float or v is int:
							hist.append(clampi(int(v), int(sdef.minPrice), int(sdef.maxPrice)))
				else:
					hist.append(st["prevPrice"])
				st["history"] = hist
	var ex_def := C.default_exchange()
	if not (s.get("exchange") is Dictionary):
		s["exchange"] = ex_def
	else:
		var exs: Dictionary = s.exchange
		exs["sentiment"] = clampi(int(exs.get("sentiment", 0)), -100, 100)
		for k in ["crashCooldown", "creditBanUntil", "marginDebt"]:
			exs[k] = maxi(0, int(exs.get(k, 0)))
		var ords := {}
		if exs.get("orders") is Dictionary:
			for sid in C.STOCK_ORDER:
				var o: Variant = (exs.orders as Dictionary).get(sid)
				if o is Dictionary:
					ords[sid] = {"takeProfit": maxi(0, int(o.get("takeProfit", 0))), "stopLoss": maxi(0, int(o.get("stopLoss", 0))),
						"dca": clampi(int(o.get("dca", 0)), 0, C.STOCK_MAX_SHARES)}
		exs["orders"] = ords
		for k in ["monthTrades", "lastMonthTrades"]:
			var mt := {}
			if exs.get(k) is Dictionary:
				for sid in C.STOCK_ORDER:
					if (exs[k] as Dictionary).has(sid):
						mt[sid] = int((exs[k] as Dictionary)[sid])
			exs[k] = mt
	if not (s.get("companies") is Array):
		s["companies"] = []
	else:
		var cos: Array = []
		var seen_sec := {}
		for c_var in s.companies:
			if not (c_var is Dictionary) or not C.COMPANY_SECTORS.has(str((c_var as Dictionary).get("sector", ""))):
				continue
			var c: Dictionary = c_var
			var sec_id := str(c.sector)
			if seen_sec.has(sec_id):
				continue
			seen_sec[sec_id] = true
			var pub := clampi(int(c.get("publicPct", 0)), 0, C.COMPANY_MAX_PUBLIC_PCT)
			var hist: Array = []
			if c.get("history") is Array:
				for v in (c.history as Array).slice(-C.STOCK_HISTORY_MONTHS):
					if v is float or v is int:
						hist.append(maxi(1, int(v)))
			cos.append({"id":"co-" + sec_id,"sector":sec_id,"name":str(c.get("name", "")),"foundedTurn":int(c.get("foundedTurn", 1)),
				"listed":bool(c.get("listed", false)) and pub > 0,"publicPct":pub if bool(c.get("listed", false)) else 0,
				"capital":maxi(1, int(c.get("capital", C.COMPANY_FOUND_COST))),
				"fundedLevels":maxi(0, int(c.get("fundedLevels", E.company_sector_levels(s, sec_id)))),
				"price":maxi(1, int(c.get("price", 1))),"prevPrice":maxi(1, int(c.get("prevPrice", 1))),
				"changePct":int(c.get("changePct", 0)),"history":hist,"profit":int(c.get("profit", 0)),
				"payoutPct":int(c.get("payoutPct", 100)) if int(c.get("payoutPct", 100)) in C.COMPANY_PAYOUT_OPTIONS else 100,
				"quarterProfit":int(c.get("quarterProfit", 0)),"foreignHolders":_clean_holders(c.get("foreignHolders", {}))})
			if c.has("reportedProfit"):
				cos[cos.size() - 1]["reportedProfit"] = int(c.reportedProfit)
			_trim_foreign_holders(cos[cos.size() - 1])
		s["companies"] = cos
	if not (s.get("taxPolicy") is Dictionary):
		s["taxPolicy"] = C.default_tax_policy()
	else:
		var tlv := str(s.taxPolicy.get("level", "normal"))
		if not C.TAX_LEVELS.has(tlv): tlv = "normal"
		s.taxPolicy["level"] = tlv
		s.taxPolicy["warTax"] = bool(s.taxPolicy.get("warTax", false))
	if s.get("legions") is Array:
		for l in s.legions:
			if l is Dictionary:
				if l.get("marchTargetHexId") != null and not (l.get("marchTargetHexId") is String):
					l["marchTargetHexId"] = null
				if l.has("autoReplenishLimit"):
					if str(l.get("ownerId", "")) == "player" and _valid_auto_replenish_limit(l.get("autoReplenishLimit")):
						l["autoReplenishLimit"] = int(l.autoReplenishLimit)
					else:
						l.erase("autoReplenishLimit")
				if l.get("autoReplenish") != true or not l.get("autoReplenishTarget") is Dictionary or str(l.get("ownerId", "")) != "player":
					l.erase("autoReplenish")
					l.erase("autoReplenishTarget")
				else:
					var normalized_target := {}
					for uk in C.UNIT_TYPES:
						var value: Variant = l.autoReplenishTarget.get(uk, 0)
						if _count(value):
							normalized_target[uk] = int(value)
					l["autoReplenishTarget"] = normalized_target
	if not _valid_state(s): return {}
	if not NavalSave.restore(s): return {}
	if not ControlSea.valid(s, TR.hex_index(s)) or not SeaTrade.restore(s) or not Piracy.restore(s): return {}
	# 旧存档按当前爵位补一个月额度，保留在建工程，移除旧的区块开工锁。
	if not s.has("constructionPower"): s["constructionPower"] = CONSTRUCTION_MONTHLY[s.stage]
	for d in s.districts: d.erase("startedTurn")
	if not Commerce.valid(s): return {}
	if old_economy:
		s.previewLedger = E.compute_preview_ledger(s)
		if s.pendingEvent != null:
			for choice in s.pendingEvent.choices:
				for bundle in [choice.get("cost", {}), choice.outcome.get("resourceDelta", {})]:
					if bundle is Dictionary and bundle.get("gems") is int:
						bundle["manaCrystal"] = int(bundle.get("manaCrystal", 0)) + bundle.gems
						bundle.erase("gems")
				if choice.has("hint"): choice.hint = str(choice.hint).replace("宝石", "魔晶原石")
				choice.outcome.summaryText = choice.outcome.summaryText.replace("宝石", "魔晶原石")
	return {"state":s,"savedAt":int(saved_at)}

static func _valid_state(s) -> bool:
	for key in ["manorName","lordName"]:
		if not s.get(key) is String or s[key].strip_edges().is_empty(): return false
	if not s.has_all(["reputation","pendingEvent","ending"]): return false
	if not C.RACE_MODIFIERS.has(s.get("race")) or not C.STAGE_DEFS.has(s.get("stage")): return false
	if s.has("constructionPower") and (not _count(s.constructionPower) or s.constructionPower > construction_power(s).cap): return false
	if not _counts(s,["seed","turn","year","rngState","month"]) or not s.turn or s.rngState>0xFFFFFFFF: return false
	if s.month<1 or s.month>12 or s.get("season")!=C.get_season_by_month(s.month): return false
	if not _counts(s.get("resources"),C.RESOURCE_KEYS): return false
	if not s.get("market") is Dictionary: return false
	if not s.get("autoTrades") is Dictionary: return false
	if not s.get("stocks") is Dictionary: return false
	if not s.get("companies") is Array: return false
	if not s.get("taxPolicy") is Dictionary: return false
	for key in ["empire","population","heir","previewLedger"]:
		if not s.get(key) is Dictionary or s[key].is_empty(): return false
	for key in ["hexes","districts","legions","factions","roster","tavernCandidates","scouts","pendingEnvoys","turnActions","chronicles","lastWorldMoves","seenEventIds","battleReports","raidWarnings","wars","claims"]:
		if not s.get(key) is Array: return false
	for sc in s.scouts:
		if not sc is Dictionary or not sc.has_all(["id","name","hexId","mobility","movesLeft","visionRadius"]): return false
	for ev in s.pendingEnvoys:
		if not ev is Dictionary or not ev.has_all(["factionId","kind","envoyRace"]): return false
	for w in s.wars:
		if not w is Dictionary or not w.has_all(["id","attackerId","defenderId","goal","phase","monthsLeft","months","battleScore","score"]): return false
		if not w.goal is Dictionary or not w.goal.get("hexIds") is Array or not w.goal.has("kind"): return false
	for c in s.claims:
		if not c is Dictionary or not c.has_all(["factionId","kind","hexIds","monthsLeft"]) or not c.hexIds is Array: return false
	for w in s.raidWarnings:
		if not w is Dictionary or not w.has_all(["id","targetHexId","spawnHexId","turnsLeft","name","strength","reason"]): return false
	for r in s.battleReports:
		if not r is Dictionary or not r.has_all(["id","year","month","hexId","hexName","attacker","defenders","engagements","attackerWon","occupied"]): return false
		if not r.get("attacker") is Dictionary or not r.get("defenders") is Array or not r.get("engagements") is Array: return false
		if not r.attacker.has_all(["ownerId","ownerName","legionId","legionName","startUnits","losses","lossTotal"]): return false
		if r.get("kind") == "naval" and not NavalSave.valid_report(r): return false
	if not s.empire.get("governors") is Array or not s.hexes: return false
	if not s.empire.has_all(["established","activeDecree","imperialLegionCapBonus","hasPrivyCouncil"]): return false
	if not s.heir.has_all(["registered","name","title"]): return false
	if not _counts(s.population,["civilians","military","capacity","order","consecutiveShortageMonths","consecutiveDeficitMonths"]): return false
	if not _counts(s.previewLedger.get("consumption"),C.RESOURCE_KEYS): return false
	if not _counts(s.previewLedger.get("income"),C.RESOURCE_KEYS): return false
	if not s.previewLedger.get("net") is Dictionary or not s.previewLedger.net.has_all(C.RESOURCE_KEYS): return false
	var tiles = {}
	for h in s.hexes:
		if not h is Dictionary or not h.get("q") is int or not h.get("r") is int: return false
		if h.get("id")!=H.hex_id(h.q,h.r) or not C.NODE_YIELDS.has(h.get("nodeType")): return false
		if not h.has_all(["terrain","ownerId","districtId","name","garrisonPower"]): return false
		if h.has("deposit") and h.deposit not in ["coal","horses","mithril"]: return false
		if tiles.has(h.id): return false
		if h.has("colony") and h.colony not in ["land", "sea"]: return false
		var op = h.get("outpost")
		if op is Dictionary and op.has("colony"):
			if op.colony not in ["land", "sea"] or op.get("ownerId") != "player" or h.terrain == "ocean": return false
			if not _counts(op, ["monthsLeft", "people"]) or op.people < TR.SETTLE_MIN or op.people > TR.SETTLERS or op.monthsLeft < 1 or op.monthsLeft > TR.colony_months(op.people): return false
		tiles[h.id] = h
	for scout in s.scouts:
		if not March.valid(scout, tiles): return false
	if s.has("colonists"):
		var team = s.colonists
		if not _counts(team, ["people", "movesLeft"]) or not tiles.has(team.get("hexId")) or not team.get("landed") is bool: return false
		if not March.valid(team, tiles): return false
		if team.people < 1 or team.people > TR.SETTLERS or team.movesLeft > 1: return false
		if team.landed and not H.is_coastal_hex(tiles[team.hexId], tiles): return false
	for f in s.factions:
		if not f is Dictionary or not f.has_all(["id","name","shortName","race","tier","personality","capitalHexId",
			"alive","opinion","atWarWithPlayer","hasTradePact","hasAlliance","isVassalOfPlayer","vassalLoyalty",
			"tributeGold","treasury","powerRating","discovered","contacted","hasScoutTransit","nonAggressionMonths"]): return false
		if f.alive and tiles.get(f.capitalHexId,{}).get("ownerId")!=f.id: return false
	for c in s.roster+s.tavernCandidates:
		if not c is Dictionary or not c.has_all(["id","name","injuredMonthsLeft","command","stewardship","diplomacy","upkeepGold","hireCostGold"]): return false
	for g in s.empire.governors:
		if not g is Dictionary or not g.has_all(["districtId","characterId","policy","autonomy"]): return false
	for entry in s.chronicles:
		if not entry is Dictionary or not entry.get("ledger") is Dictionary or not entry.ledger.get("net") is Dictionary: return false
	if s.pendingEvent!=null:
		var event = s.pendingEvent
		if not event is Dictionary or not event.has_all(["id","title"]) or not event.get("choices") is Array or not event.choices: return false
		for choice in event.choices:
			if not choice is Dictionary or not choice.has("id") or not choice.get("cost",{}) is Dictionary: return false
			if not choice.get("outcome") is Dictionary or not choice.outcome.get("summaryText") is String: return false
	if s.ending!=null and not s.ending is Dictionary: return false
	for d in s.districts:
		if not _counts(d, ["maxBuildings"]) or d.maxBuildings < 6 or d.maxBuildings > 8: return false
		if not d.get("buildings") is Array or d.buildings.size() > d.maxBuildings: return false
		if d.has("startedTurn") and d.startedTurn != s.turn: return false
		if d.has("expansionMonths"):
			if d.maxBuildings >= 8 or not _count(d.expansionMonths) or d.expansionMonths < 1: return false
			if d.expansionMonths > DISTRICT_EXPANSIONS[d.maxBuildings].months: return false
		var h = tiles.get(d.get("hexId"))
		if not h or h.ownerId!="player" or h.districtId!=d.get("id"): return false
		for b in d.buildings:
			if not _counts(b,["monthsLeft","activeLevel","level"]) or not C.BUILDING_DEFS.has(b.get("type")): return false
			if b.level<1 or b.level>3 or b.activeLevel>b.level: return false
			if b.has("production") and (not E.valid_production(b.production) or not C.BUILDING_DEFS[b.type].has("consumes")): return false
	var quota := expansion_quota(s)
	if quota.used + quota.pending > quota.limit: return false
	for l in s.legions:
		if not l is Dictionary or not _counts(l.get("units"),C.UNIT_TYPES): return false
		if not l.has_all(["id","name","ownerId","isImperial","commanderId","size","attack","defense","mobility","movesLeft","morale","isEmbarked","forcedMarch","marchTargetHexId"]) or not _counts(l,["organization","domesticMovesLeft","roadMovesLeft"]): return false
		if not March.valid(l, tiles): return false
		var h = tiles.get(l.get("hexId"))
		if not h or (h.terrain=="ocean" and not bool(l.get("isEmbarked", false)) and not M.is_pure_air_legion(l)): return false
	return true
