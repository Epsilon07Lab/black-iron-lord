class_name EconomyEngine
extends RefCounted

const C = preload("constants.gd")
const M = preload("military.gd")

static func has_resources(current: Dictionary, cost: Dictionary) -> bool:
	for k in C.RESOURCE_KEYS:
		var n = cost.get(k,0)
		if not (n is int or n is float) or not is_finite(n) or n < 0 or current.get(k,0) < n: return false
	return true

static func spend_resources(current: Dictionary, cost: Dictionary) -> Dictionary:
	if has_resources(current,cost):
		for k in C.RESOURCE_KEYS: current[k] = current.get(k,0)-cost.get(k,0)
	return current

static func add_resources(current: Dictionary, delta: Dictionary) -> Dictionary:
	for k in C.RESOURCE_KEYS: current[k] = current.get(k,0)+delta.get(k,0)
	return current

static func scaled(cost,mult):
	var result = {}
	for k in C.RESOURCE_KEYS: result[k] = ceili(cost.get(k,0)*mult)
	return result

static func has_building(s,kind):
	for d in s.districts:
		for b in d.buildings:
			if b.type == kind and b.activeLevel > 0: return true
	return false

static func _has_active_officer(s: Dictionary, char_id: String) -> bool:
	var c = C.lookup(s.get("roster", []), char_id)
	return not c.is_empty() and int(c.get("injuredMonthsLeft", 0)) == 0

static func _produce(s,income,output,factor,tax,collect):
	var season = C.SEASON_EFFECTS[s.season]
	var race = C.RACE_MODIFIERS[s.race]
	var decree = s.empire.activeDecree
	var sue_active = _has_active_officer(s, "egg_char_suethekitten")
	for k in output:
		var mult = float(factor)
		match k:
			"gold","gems": mult *= tax*season.tradeMult*race.trade*(1.25 if decree == "mercantile_charter" else 1.0)
			"food": mult *= season.foodMult*(1.2 if decree == "pax_cultivation" else 1.0)
			"magicMaterials":
				if decree == "arcane_inquisition": mult *= 1.2
			"weapons":
				if decree == "iron_mobilization": mult *= 1.25
		if collect:
			if k in ["wood","herbs"]: mult *= race.forest * (1.25 if sue_active else 1.0)
			if k in ["stone","metal"]: mult *= race.mining
			if k != "gold": mult *= 1+minf(0.25,s.resources.tools*0.01)
		income[k] += output[k]*mult

static func calculate_district_bonuses(s):
	var income = C.empty_resources()
	var costs = C.empty_resources()
	var defense = {}
	var factories = []
	var alerts = []
	var capacity = 0
	var growth = 0.0
	var order = 0
	var labs = 0
	var bldg_upkeep = 0
	var yusang_active = _has_active_officer(s, "egg_char_yusang")
	var apxia_active = _has_active_officer(s, "egg_char_apxia")
	for h in s.hexes:
		if h.ownerId != "player": continue
		var district = C.lookup(s.districts,h.id,"hexId")
		var gov = C.lookup(s.empire.governors,district.get("id"),"districtId")
		var official = C.lookup(s.roster,gov.get("characterId"))
		var skill = 0.0
		if official and not official.injuredMonthsLeft: skill = (official.stewardship+gov.autonomy/10.0)/50.0
		var tax = 1+skill*(2 if gov.get("policy") == "tax_focus" else 1)
		var pop = 1+skill*(2 if gov.get("policy") == "growth_focus" else 1)
		defense[h.id] = roundi(skill*(250 if gov.get("policy") == "frontier_defense" else 50))
		_produce(s,income,C.NODE_YIELDS[h.nodeType].yields,1,tax,true)
		if h.nodeType in ["village","city"]:
			capacity += 120 if h.nodeType == "city" else 60
			growth += 2*pop
		for b in district.get("buildings",[]):
			var level = int(b.activeLevel)
			if not level: continue
			var info = C.BUILDING_DEFS[b.type]
			defense[h.id] += info.defenseBonus*level
			bldg_upkeep += info.upkeepGold*level
			if b.type == "city_wall": order += level
			if b.type == "housing":
				capacity += C.HOUSING_LEVELS[level].cap
				growth += C.HOUSING_LEVELS[level].growth*pop
			else: capacity += info.popCapBonus*level
			if info.has("consumes"): factories.append({"info":info,"level":level,"tax":tax})
			else: _produce(s,income,info.produces,level,tax,info.category == "economy")
	# Reserve raw materials batch by batch, using this month's harvest first.
	var available = add_resources(s.resources.duplicate(),income)
	for k in available: available[k] = roundi(available[k])
	for batch in factories:
		var info = batch.info
		for i in batch.level:
			if not has_resources(available,info.consumes):
				alerts.append(info.name+"原料不足，部分或全部停工")
				break
			spend_resources(available,info.consumes)
			add_resources(costs,info.consumes)
			var factory_factor = 1.2 if yusang_active and info.category == "industry" else 1.0
			_produce(s,income,info.produces,factory_factor,batch.tax,false)
			if info.type == "alchemy_lab": labs += 1
	costs.gold += roundi(bldg_upkeep * (0.8 if yusang_active else 1.0))
	if s.empire.activeDecree == "pax_cultivation":
		growth *= 1.25
		order += 2
	if apxia_active:
		growth *= 1.15
		order += 2
	return {"income":income,"consumption":costs,"populationCap":capacity,"populationGrowth":roundi(growth),
		"orderDelta":order,"defenseByHex":defense,"alchemy":labs,"alerts":alerts}

static func compute_preview_ledger(state: Dictionary) -> Dictionary:
	return ledger(state,calculate_district_bonuses(state))

static func ledger(s,bonuses):
	var income = bonuses.income
	var costs = bonuses.consumption
	var race = C.RACE_MODIFIERS[s.race]
	var decree = s.empire.activeDecree
	var start = s.population.civilians
	costs.food += ceili(start*0.2*race.food)
	for f in s.factions:
		if not f.alive or f.atWarWithPlayer: continue
		if f.hasTradePact:
			var aleketr_mult = 1.25 if _has_active_officer(s, "egg_char_aleketr") else 1.0
			income.gold += 15*C.SEASON_EFFECTS[s.season].tradeMult*race.trade*(1.25 if decree == "mercantile_charter" else 1.0)*aleketr_mult
		if f.isVassalOfPlayer: income.gold += f.tributeGold*(1.4 if decree == "vassal_levy" else 1.0)
	for c in s.roster: costs.gold += c.upkeepGold
	var owned = s.hexes.filter(func(h): return h.ownerId == "player").size()
	costs.gold += maxi(0,owned-10)*(1 if s.empire.hasPrivyCouncil else 3)
	var fl = M.get_force_limit(s)
	var fl_mult = float(fl.upkeepMult)
	for army in s.legions:
		if army.ownerId != "player": continue
		var stats = M.stats(army,s,bonuses.alchemy>0)
		costs.gold += ceili(float(stats.upkeepGold)*fl_mult - 1e-9)
		costs.food += ceili(float(stats.upkeepFood)*fl_mult - 1e-9)
		costs.magicMaterials += stats.upkeepMagic
	var net = {}
	for k in C.RESOURCE_KEYS:
		income[k] = roundi(income[k])
		net[k] = income[k]-costs[k]
	var shortage = s.resources.food+net.food < 0
	var deficit = s.resources.gold+net.gold < 0
	var alerts = bonuses.alerts
	if fl.overCount > 0:
		alerts.append("兵力超出软上限（%d/%d），军费 +%d%%、治安 -%d/月" % [fl.current, fl.softCap, roundi((fl_mult-1.0)*100.0), fl.orderPenalty])
	if shortage: alerts.append("缺粮，人口流失")
	if deficit: alerts.append("国库亏空，军心动摇")
	if s.resources.magicMaterials+net.magicMaterials < 0: alerts.append("魔材短缺，魔法部队士气受损")
	var growth = mini(bonuses.populationGrowth,maxi(0,bonuses.populationCap-start))
	if shortage: growth = int(start*0.97)-start
	return {"turn":s.turn,"year":s.year,"month":s.month,"season":s.season,"income":income,"consumption":costs,
		"net":net,"populationStart":start,"populationGrowth":growth,"populationEnd":start+growth,
		"populationCap":bonuses.populationCap,"foodShortage":shortage,
		"orderDelta":bonuses.orderDelta-(6 if shortage else 0)-(3 if deficit else 0)-int(fl.orderPenalty),
		"actionsTaken":s.turnActions.duplicate(),"worldChanges":[],
		"eventSummaries":s.turnActions.filter(func(a): return a.begins_with("事件：")),"alerts":alerts}
