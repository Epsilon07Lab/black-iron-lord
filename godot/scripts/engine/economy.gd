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
	var territory_gold := 0.0
	var building_gold := 0.0
	var industry_gold := 0.0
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
		var g_before_terr := float(income.gold)
		_produce(s,income,C.NODE_YIELDS[h.nodeType].yields,1,tax,true)
		territory_gold += float(income.gold) - g_before_terr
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
			else:
				var g_before_bldg := float(income.gold)
				_produce(s,income,info.produces,level,tax,info.category == "economy")
				building_gold += float(income.gold) - g_before_bldg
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
			var g_before_ind := float(income.gold)
			_produce(s,income,info.produces,factory_factor,batch.tax,false)
			industry_gold += float(income.gold) - g_before_ind
			if info.type == "alchemy_lab": labs += 1
	var building_upkeep_gold := roundi(bldg_upkeep * (0.8 if yusang_active else 1.0))
	costs.gold += building_upkeep_gold
	if s.empire.activeDecree == "pax_cultivation":
		growth *= 1.25
		order += 2
	if apxia_active:
		growth *= 1.15
		order += 2
	return {"income":income,"consumption":costs,"populationCap":capacity,"populationGrowth":roundi(growth),
		"orderDelta":order,"defenseByHex":defense,"alchemy":labs,"alerts":alerts,
		"territoryGold":territory_gold,"buildingGold":building_gold,"industryGold":industry_gold,
		"buildingUpkeepGold":building_upkeep_gold}

static func get_market_depth_factor(state: Dictionary) -> float:
	var pacts := 0
	for f_var in state.get("factions", []):
		if not (f_var is Dictionary):
			continue
		var f: Dictionary = f_var
		if bool(f.get("alive", false)) and not bool(f.get("atWarWithPlayer", false)) and bool(f.get("hasTradePact", false)):
			pacts += 1
	return maxf(0.60, 1.0 - 0.10 * float(mini(4, pacts)))

static func get_market_equilibrium(state: Dictionary, res_key: String) -> int:
	var eq := 100
	var season := str(state.get("season", "spring"))
	match res_key:
		"food":
			if season == "winter": eq = 120
			elif season == "autumn": eq = 85
			elif season == "summer": eq = 95
		"wood", "stone":
			if season in ["spring", "summer"]: eq = 105
			elif season == "winter": eq = 95
		"herbs":
			if season == "winter": eq = 110
			elif season == "spring": eq = 95
		"weapons", "metal":
			for f_var in state.get("factions", []):
				if f_var is Dictionary and bool((f_var as Dictionary).get("alive", false)) and bool((f_var as Dictionary).get("atWarWithPlayer", false)):
					eq += 15
					break
	return clampi(eq, C.MARKET_MIN_INDEX, C.MARKET_MAX_INDEX)

static func quote_market_trade(state: Dictionary, res_key: String, mode: String, amount: int) -> Dictionary:
	if not (res_key in C.TRADABLE_RESOURCES) or amount <= 0 or not (mode in ["buy", "sell"]):
		return {"ok": false}
	var base_price := float(C.RESOURCE_MARKET_PRICES.get(res_key, 0))
	if base_price <= 0.0:
		return {"ok": false}
	var market: Dictionary = state.get("market", {}) if state.get("market", {}) is Dictionary else {}
	var start_idx := clampi(int(market.get(res_key, 100)), C.MARKET_MIN_INDEX, C.MARKET_MAX_INDEX)
	var impact := (float(amount) / 10.0) * float(C.MARKET_IMPACT_PER_10.get(res_key, 5)) * get_market_depth_factor(state)
	var end_idx := start_idx
	var total_gold := 0
	if mode == "buy":
		end_idx = clampi(roundi(float(start_idx) + impact), C.MARKET_MIN_INDEX, C.MARKET_MAX_INDEX)
		var avg_mult := (float(start_idx) + float(end_idx)) / 200.0
		total_gold = maxi(1, roundi(base_price * avg_mult * float(amount)))
	else:
		end_idx = clampi(roundi(float(start_idx) - impact), C.MARKET_MIN_INDEX, C.MARKET_MAX_INDEX)
		var avg_mult := (float(start_idx) + float(end_idx)) / 200.0
		total_gold = maxi(1, floori(base_price * 0.75 * avg_mult * float(amount)))
	return {
		"ok": true,
		"startIndex": start_idx,
		"endIndex": end_idx,
		"totalGold": total_gold,
		"unitBuy": base_price * float(start_idx) / 100.0,
		"unitSell": base_price * 0.75 * float(start_idx) / 100.0,
	}

static func step_market_month(state: Dictionary) -> void:
	if not (state.get("market") is Dictionary):
		state["market"] = C.default_market()
	var market: Dictionary = state["market"]
	for k_var in C.TRADABLE_RESOURCES:
		var k := str(k_var)
		var cur := clampi(int(market.get(k, 100)), C.MARKET_MIN_INDEX, C.MARKET_MAX_INDEX)
		var eq := get_market_equilibrium(state, k)
		var diff := eq - cur
		if absi(diff) <= 4:
			market[k] = eq
		else:
			var step := maxi(4, absi(roundi(float(diff) * 0.25)))
			var nxt := cur + (step if diff > 0 else -step)
			market[k] = clampi(nxt, C.MARKET_MIN_INDEX, C.MARKET_MAX_INDEX)

static func compute_trade_pact_details(state: Dictionary) -> Dictionary:
	var season_key := str(state.get("season", "spring"))
	var season_mult := float((C.SEASON_EFFECTS.get(season_key, {}) as Dictionary).get("tradeMult", 1.0))
	var race_key := str(state.get("race", "human"))
	var race_trade := float((C.RACE_MODIFIERS.get(race_key, C.RACE_MODIFIERS.human) as Dictionary).get("trade", 1.0))
	var decree := str((state.get("empire", {}) as Dictionary).get("activeDecree", ""))
	var decree_mult := 1.25 if decree == "mercantile_charter" else 1.0
	var aleketr_mult := 1.25 if _has_active_officer(state, "egg_char_aleketr") else 1.0
	var items: Array = []
	var total := 0
	var idx := 0
	for f_var in state.get("factions", []):
		if not (f_var is Dictionary):
			continue
		var f: Dictionary = f_var
		if not bool(f.get("alive", false)) or bool(f.get("atWarWithPlayer", false)) or not bool(f.get("hasTradePact", false)):
			continue
		idx += 1
		var eff := 1.0 if idx <= 2 else (0.75 if idx <= 4 else 0.50)
		var raw := 14.0 * season_mult * race_trade * decree_mult * aleketr_mult * eff
		var g := roundi(raw)
		total += g
		items.append({
			"factionId": str(f.get("id", "")),
			"name": str(f.get("name", "")),
			"gold": g,
			"efficiencyPct": roundi(eff * 100.0),
		})
	return {"total": total, "count": items.size(), "items": items}

static func compute_preview_ledger(state: Dictionary) -> Dictionary:
	return ledger(state,calculate_district_bonuses(state))

static func ledger(s,bonuses):
	var income = bonuses.income
	var costs = bonuses.consumption
	var race = C.RACE_MODIFIERS[s.race]
	var decree = s.empire.activeDecree
	var start = s.population.civilians
	costs.food += ceili(start*0.2*race.food)
	var trade_info := compute_trade_pact_details(s)
	var trade_g := int(trade_info.total)
	var trib_raw := 0.0
	for f in s.factions:
		if not f.alive or f.atWarWithPlayer: continue
		if f.isVassalOfPlayer: trib_raw += float(f.tributeGold)*(1.4 if decree == "vassal_levy" else 1.0)
	var trib_g := roundi(trib_raw)
	var terr_g := roundi(float(bonuses.get("territoryGold", 0.0)))
	var bldg_g := roundi(float(bonuses.get("buildingGold", 0.0)))
	var ind_g := roundi(float(bonuses.get("industryGold", 0.0)))
	var off_up := 0
	for c in s.roster: off_up += int(c.upkeepGold)
	var owned = s.hexes.filter(func(h): return h.ownerId == "player").size()
	var admin_up := maxi(0,owned-10)*(1 if s.empire.hasPrivyCouncil else 3)
	var fl = M.get_force_limit(s)
	var fl_mult = float(fl.upkeepMult)
	var army_up := 0
	for army in s.legions:
		if army.ownerId != "player": continue
		var stats = M.stats(army,s,bonuses.alchemy>0)
		army_up += ceili(float(stats.upkeepGold)*fl_mult - 1e-9)
		costs.food += ceili(float(stats.upkeepFood)*fl_mult - 1e-9)
		costs.magicMaterials += stats.upkeepMagic
	var bldg_up := int(bonuses.get("buildingUpkeepGold", int(costs.gold)))
	for k in C.RESOURCE_KEYS:
		income[k] = roundi(income[k])
	income["gold"] = terr_g + bldg_g + ind_g + trade_g + trib_g
	costs["gold"] = bldg_up + off_up + army_up + admin_up
	var net = {}
	for k in C.RESOURCE_KEYS:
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
	var gold_breakdown := {
		"income": {"territory": terr_g, "buildings": bldg_g, "industry": ind_g, "tradePacts": trade_g, "tribute": trib_g},
		"expenses": {"buildings": bldg_up, "officers": off_up, "army": army_up, "admin": admin_up},
		"tradePactCount": int(trade_info.count),
		"tradePactItems": trade_info.items,
		"forceLimitMultPct": roundi(fl_mult * 100.0),
	}
	return {"turn":s.turn,"year":s.year,"month":s.month,"season":s.season,"income":income,"consumption":costs,
		"net":net,"populationStart":start,"populationGrowth":growth,"populationEnd":start+growth,
		"populationCap":bonuses.populationCap,"foodShortage":shortage,
		"orderDelta":bonuses.orderDelta-(6 if shortage else 0)-(3 if deficit else 0)-int(fl.orderPenalty),
		"goldBreakdown":gold_breakdown,
		"actionsTaken":s.turnActions.duplicate(),"worldChanges":[],
		"eventSummaries":s.turnActions.filter(func(a): return a.begins_with("事件：")),"alerts":alerts}
