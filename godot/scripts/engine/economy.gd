class_name EconomyEngine
extends RefCounted

const C = preload("constants.gd")
const M = preload("military.gd")
const Navy = preload("navy.gd")
const ControlSea = preload("sea_control.gd")
const TR = preload("territory.gd")
const H = preload("hex_map.gd")
const Tech = preload("tech.gd")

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

static func apply_resource_delta(s: Dictionary, delta: Dictionary) -> void:
	add_resources(s.resources,delta)
	for k in C.RESOURCE_KEYS: s.resources[k] = maxi(0,s.resources[k])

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
	var xiaolin_active = _has_active_officer(s, "egg_char_xiaolin")
	for k in output:
		var mult = float(factor)
		match k:
			"gold": mult *= tax*season.tradeMult*race.trade*(1.25 if decree == "mercantile_charter" else 1.0)
			"food": mult *= season.foodMult*(1.2 if decree == "pax_cultivation" else 1.0)
			"magicMaterials", "manaCrystal":
				if decree == "arcane_inquisition": mult *= 1.2
			"weapons":
				if decree == "iron_mobilization": mult *= 1.25
		if collect:
			if k in ["wood","herbs"]: mult *= race.forest * (1.25 if sue_active else 1.0)
			if k == "herbs" and xiaolin_active: mult *= 1.2
			if k in ["stone","metal","ironOre","manaCrystal","coal"]: mult *= race.mining
			if k != "gold": mult *= 1+minf(0.25,s.resources.tools*0.01)
		income[k] += output[k]*mult


# 生产、库存预览与领地面板共用每级配方，不改写全局建筑定义。
const TECH_RECIPES := {
	"smelter": ["produces", "metal", "smelterMetal"],
	"mana_refinery": ["consumes", "manaCrystal", "refineryCrystal"],
	"harvest_circle": ["produces", "food", "circleFood"]
}

static func tech_recipe(state: Dictionary, info: Dictionary) -> Dictionary:
	if info.get("type") == "city_wall":
		var wall_bonus := Tech.bonus(state, "wallDefense")
		if wall_bonus == 0: return info
		var wall := info.duplicate()
		wall.defenseBonus += wall_bonus
		return wall
	var rule: Array = TECH_RECIPES.get(info.get("type", ""), [])
	if rule.is_empty() or not info.get(rule[0], {}).has(rule[1]): return info
	var delta := Tech.bonus(state, rule[2])
	if delta == 0: return info
	var recipe := info.duplicate(true)
	recipe[rule[0]][rule[1]] = maxi(1, int(info[rule[0]][rule[1]]) + delta)
	return recipe

# 蒸汽增产计为独立加工批次，不在月内循环供料。停机时保留基础采集。
const STEAM_OUTPUT := {"farm":["food",35], "lumber_camp":["wood",14], "iron_mine":["ironOre",14], "quarry":["stone",20]}

static func district_recipe(info: Dictionary, district: Dictionary, h: Dictionary) -> Dictionary:
	if info.type != "steam_plant": return info
	var steam := info.duplicate(true)
	for b in district.get("buildings", []):
		if b.activeLevel < 1 or not STEAM_OUTPUT.has(b.type): continue
		var goods: Array = STEAM_OUTPUT[b.type]
		steam.produces[goods[0]] = roundi(goods[1] * H.site_multiplier(h, b.type) * TR.control_output_mult(h))
	# 没有可驱动的设施，仅保留建筑维护费。
	if steam.produces.is_empty():
		steam.erase("consumes")
	return steam

static func valid_production(p: Variant) -> bool:
	return p is Dictionary and p.get("mode") in ["normal", "limited", "paused"] \
		and p.get("priority") is int and p.priority in [0, 1, 2] \
		and p.get("low") is int and p.get("high") is int and p.low >= 0 and p.low < p.high and p.high <= 999999 \
		and p.get("holding", false) is bool

static func _holding(s: Dictionary, p: Dictionary, output: Dictionary) -> bool:
	if p.get("mode") != "limited" or output.is_empty(): return false
	var stock := int(s.resources.get(output.keys()[0], 0))
	return stock >= int(p.high) or (p.get("holding", false) and stock > int(p.low))

# 月初库存控制启停。预览只读，月结才记录限产状态。
static func settle_limits(s: Dictionary) -> void:
	for d in s.districts:
		for b in d.buildings:
			if b.has("production") and b.production.mode == "limited":
				b.production.holding = _holding(s, b.production, C.BUILDING_DEFS[b.type].produces)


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
	var regions := TR.enclaves(s)
	var closed := ControlSea.embargoes(s, "player")
	var cut := ControlSea.isolated(s, regions) if not closed.is_empty() else {}
	var supply := {"ports":[], "freight":{}}
	var port_rate := 1.0 - ControlSea.PORT_LOSS / 100.0
	var territory_gold := 0.0
	var building_gold := 0.0
	var industry_gold := 0.0
	# 按建筑类型记录本月实际运转等级、金币产出与维护费，供公司划转核算
	var type_levels := {}
	var type_bldg_gold := {}
	var type_ind_gold := {}
	var type_upkeep := {}
	var yusang_active = _has_active_officer(s, "egg_char_yusang")
	var apxia_active = _has_active_officer(s, "egg_char_apxia")
	var xiaolin_active = _has_active_officer(s, "egg_char_xiaolin")
	var governed_gold := Tech.pct(s, "governorGoldPct")
	var output_mult := {
		"farm": Tech.pct(s, "farmFoodPct"),
		"market": Tech.pct(s, "marketGoldPct"),
		"trade_port": Tech.pct(s, "portGoldPct"),
		"lumber_camp": Tech.pct(s, "lumberYieldPct"),
		"quarry": Tech.pct(s, "quarryYieldPct"),
		"iron_mine": Tech.pct(s, "ironYieldPct"),
		"coal_mine": Tech.pct(s, "coalYieldPct")
	}
	var housing_cap := Tech.bonus(s, "housingCap")
	var workers_each := Tech.workers_per_level(s)
	for h in s.hexes:
		if h.ownerId != "player": continue
		var district = C.lookup(s.districts,h.id,"hexId")
		var gov = C.lookup(s.empire.governors,district.get("id"),"districtId")
		var official = C.lookup(s.roster,gov.get("characterId"))
		var skill = 0.0
		if official and not official.injuredMonthsLeft:
			skill = (official.stewardship+gov.autonomy/10.0)/50.0 + (0.04 if int(official.get("affinity", 50)) >= 70 else 0.0)
		var base_loss := int(TR.ENCLAVE_LOSS.get(regions.get(h.id, ""), 0))
		var extra := ControlSea.FREIGHT_LOSS if cut.has(h.id) else 0
		if base_loss > 0:
			var group: String = "isolated" if extra else regions[h.id]
			supply.freight.get_or_add(group, {"names":[], "basePct":base_loss, "blockadePct":extra}).names.append(h.name)
		var delivery := 1.0 - (base_loss + extra) / 100.0
		if closed.has(h.id): supply.ports.append(h.name)
		var cmult := TR.control_output_mult(h) * delivery
		var tax = 1+skill*(2 if gov.get("policy") == "tax_focus" else 1)
		if skill > 0.0: tax *= governed_gold
		var pop = 1+skill*(2 if gov.get("policy") == "growth_focus" else 1)
		defense[h.id] = roundi(skill*(250 if gov.get("policy") == "frontier_defense" else 50))
		var terrain_key := str(h.get("terrain", ""))
		var t_econ: Dictionary = C.TERRAIN_ECON_BONUSES.get(terrain_key, {})
		var t_food_mult := float(t_econ.get("foodMult", 1.0))
		if t_econ.has("popGrowthBonus"):
			growth += float(t_econ["popGrowthBonus"]) * pop
		if t_econ.has("popCapBonus"):
			capacity += int(t_econ["popCapBonus"])
		if t_econ.has("goldBonus"):
			var tg: float = float(t_econ["goldBonus"]) * float(tax) * cmult
			income.gold += tg
			territory_gold += tg
		var g_before_terr := float(income.gold)
		var f_before_terr := float(income.food)
		_produce(s,income,C.NODE_YIELDS[h.nodeType].yields,cmult,tax,true)
		if h.nodeType == "port" and closed.has(h.id):
			income.gold = g_before_terr + (float(income.gold) - g_before_terr) * port_rate
		if t_food_mult > 1.0:
			income.food += (float(income.food) - f_before_terr) * (t_food_mult - 1.0)
		territory_gold += float(income.gold) - g_before_terr
		if h.nodeType in ["village","city"]:
			capacity += 120 if h.nodeType == "city" else 60
			growth += 2*pop
		for b in district.get("buildings",[]):
			var level = int(b.activeLevel)
			if not level: continue
			var info = district_recipe(tech_recipe(s, C.BUILDING_DEFS[b.type]), district, h)
			defense[h.id] += info.defenseBonus*level
			var plan: Dictionary = b.get("production", {})
			var idle: bool = plan.get("mode") == "paused" or _holding(s, plan, info.produces)
			var upkeep: int = int(info.upkeepGold) * level
			if idle and info.category == "industry": upkeep = ceili(upkeep * 0.25)
			bldg_upkeep += upkeep
			type_upkeep[b.type] = int(type_upkeep.get(b.type, 0)) + upkeep
			if b.type == "city_wall": order += level
			if b.type == "housing":
				capacity += C.HOUSING_LEVELS[level].cap + housing_cap * level
				growth += C.HOUSING_LEVELS[level].growth*pop
			else: capacity += info.popCapBonus*level
			if info.has("consumes"):
				factories.append({"info":info, "level":level, "delivery":delivery, "tax":tax, "idle":idle, "plan":plan,
					"districtId":district.id, "buildingId":b.id, "name":district.name + " · " + info.name,
					"priority":plan.get("priority", 1), "index":factories.size()})
			else:
				var g_before_bldg := float(income.gold)
				var f_before_bldg := float(income.food)
				_produce(s,income,info.produces,level*cmult*H.site_multiplier(h,b.type)*float(output_mult.get(b.type, 1.0)),tax,info.category == "economy")
				if b.type == "farm" and t_food_mult > 1.0:
					income.food += (float(income.food) - f_before_bldg) * (t_food_mult - 1.0)
				if b.type == "trade_port" and str(h.get("nodeType", "")) == "port":
					income.gold += 10 * level * delivery
				if b.type == "trade_port" and closed.has(h.id):
					income.gold = g_before_bldg + (float(income.gold) - g_before_bldg) * port_rate
				building_gold += float(income.gold) - g_before_bldg
				type_bldg_gold[b.type] = float(type_bldg_gold.get(b.type, 0.0)) + float(income.gold) - g_before_bldg
				type_levels[b.type] = int(type_levels.get(b.type, 0)) + level
	# Reserve raw materials batch by batch, using this month's harvest first.
	var available = add_resources(s.resources.duplicate(),income)
	for k in available: available[k] = roundi(available[k])
	# 二产加工（工业类）：每级占用工人，并消耗工具维护（工坊自身除外）；市场等商业建筑不受此限
	var workers_left := int(s.population.get("civilians", 0))
	var lines := []
	var unmet := C.empty_resources()
	# 同优先级沿用原地块与建筑遍历次序，显式打破并列，避免不稳定排序。
	factories.sort_custom(func(a,b): return a.priority > b.priority if a.priority != b.priority else a.index < b.index)
	for batch in factories:
		var info = batch.info
		var is_industry: bool = info.category == "industry"
		var needs: Dictionary = (info.consumes as Dictionary).duplicate()
		if is_industry and info.type != "workshop":
			needs["tools"] = int(needs.get("tools", 0)) + C.INDUSTRY_TOOL_UPKEEP
		var output: Dictionary = info.produces
		var line := {"name":batch.name, "districtId":batch.districtId, "buildingId":batch.buildingId,
			"type":info.type, "level":batch.level, "running":0, "needs":needs, "output":output,
			"plan":batch.plan, "reason":"", "missing":[]}
		lines.append(line)
		if batch.idle:
			line.reason = "主动暂停" if batch.plan.mode == "paused" else "库存达标"
			continue
		for i in batch.level:
			if is_industry and workers_left < workers_each:
				line.reason = "人手不足"
				alerts.append(batch.name+"人手不足（每级需 %d 名领民），部分或全部停工" % workers_each)
				break
			if not has_resources(available,needs):
				for k in needs:
					if available.get(k, 0) < needs[k]: line.missing.append(k)
				line.reason = "缺少工具维护" if has_resources(available,info.consumes) else "原料不足"
				alerts.append(batch.name + line.reason+"，部分或全部停工")
				break
			line.running += 1
			if is_industry: workers_left -= workers_each
			spend_resources(available,needs)
			add_resources(costs,needs)
			var factory_factor = 1.2 if yusang_active and info.category == "industry" else 1.0
			var g_before_ind := float(income.gold)
			_produce(s,income,output,factory_factor * batch.delivery,batch.tax,false)
			industry_gold += float(income.gold) - g_before_ind
			type_ind_gold[info.type] = float(type_ind_gold.get(info.type, 0.0)) + float(income.gold) - g_before_ind
			type_levels[info.type] = int(type_levels.get(info.type, 0)) + 1
			if info.type == "alchemy_lab": labs += 1
		for k in needs:
			unmet[k] += needs[k] * (batch.level - line.running)
	var building_upkeep_gold := roundi(bldg_upkeep * (0.8 if yusang_active else 1.0))
	costs.gold += building_upkeep_gold
	if s.empire.activeDecree == "pax_cultivation":
		growth *= 1.25
		order += 2
	if apxia_active:
		growth *= 1.15
		order += 2
		if s.get("seenEventIds", []) is Array and (s.seenEventIds as Array).has("flag:apxia_blessing"):
			order += 1
	if xiaolin_active and str(s.get("season", "")) == "winter":
		order += 2
	return {"income":income,"consumption":costs,"populationCap":capacity,"populationGrowth":roundi(growth),
		"orderDelta":order,"defenseByHex":defense,"alchemy":labs,"alerts":alerts,
		"territoryGold":territory_gold,"buildingGold":building_gold,"industryGold":industry_gold,
		"buildingUpkeepGold":building_upkeep_gold, "seaSupply":supply,
		"workers":int(s.population.civilians)-workers_left, "lines":lines, "unmet":unmet,
		"typeLevels":type_levels,"typeBuildingGold":type_bldg_gold,"typeIndustryGold":type_ind_gold,
		"typeUpkeep":type_upkeep,"upkeepMult":0.8 if yusang_active else 1.0}

static func sea_supply_lines(book: Dictionary, warnings_only := false) -> Array[String]:
	var supply: Dictionary = book.get("seaSupply", {})
	var lines: Array[String] = []
	if not supply.get("ports", []).is_empty():
		lines.append("港口封锁 · %s贸易收入减少 %d%%，暂停租船和常规运输" % ["、".join(supply.ports), ControlSea.PORT_LOSS])
	for key in ["land", "sea", "isolated"]:
		if warnings_only and key != "isolated": continue
		var row: Dictionary = supply.get("freight", {}).get(key, {})
		if row.is_empty(): continue
		var line := "%s飞地 · %d 处运输基础损耗 %d%%" % ["陆上" if key == "land" else "海外", row.names.size(), row.basePct]
		if row.blockadePct:
			line += "，封锁另增 %d 个百分点，合计 %d%%（%s）" % [row.blockadePct, row.basePct + row.blockadePct, "、".join(row.names)]
		lines.append(line)
	return lines


static func get_total_trade_port_levels(state: Dictionary) -> int:
	var total := 0
	for d_var in state.get("districts", []):
		if not (d_var is Dictionary):
			continue
		for b_var in (d_var as Dictionary).get("buildings", []):
			if not (b_var is Dictionary):
				continue
			var b: Dictionary = b_var
			if str(b.get("type", "")) == "trade_port":
				total += int(b.get("activeLevel", 0))
	return total

static func get_market_depth_factor(state: Dictionary) -> float:
	var pacts := 0
	for f_var in state.get("factions", []):
		if not (f_var is Dictionary):
			continue
		var f: Dictionary = f_var
		if bool(f.get("alive", false)) and not bool(f.get("atWarWithPlayer", false)) and bool(f.get("hasTradePact", false)):
			pacts += 1
	var port_lv := mini(6, get_total_trade_port_levels(state))
	var four_mult := 0.85 if _has_active_officer(state, "egg_char_four_spirits") else 1.0
	return maxf(0.45, 1.0 - 0.10 * float(mini(4, pacts)) - 0.04 * float(port_lv)) * Tech.pct(state, "marketImpactPct") * four_mult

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
	var pact_mult := Tech.pct(state, "tradePactPct")
	var levels := float(get_total_trade_port_levels(state))
	for id: String in ControlSea.embargoes(state, "player"):
		var district := C.lookup(state.districts, id, "hexId")
		var port := C.lookup(district.get("buildings", []), "trade_port", "type")
		levels -= int(port.get("activeLevel", 0)) * ControlSea.PORT_LOSS / 100.0
	var port_mult := 1.0 + minf(0.48, levels * 0.08)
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
		var raw := 14.0 * season_mult * race_trade * decree_mult * aleketr_mult * port_mult * eff * pact_mult
		var g := roundi(raw)
		total += g
		items.append({
			"factionId": str(f.get("id", "")),
			"name": str(f.get("name", "")),
			"gold": g,
			"efficiencyPct": roundi(eff * 100.0),
		})
	return {"total": total, "count": items.size(), "items": items}

static func get_subject_attitude(order_val: int) -> Dictionary:
	if order_val >= 85:
		return {"id":"devoted","label":"爱戴拥护","taxEff":1.05,"moraleDelta":1,"variant":"moss","desc":"民心归附，税收征稽顺畅（+5%）"}
	if order_val >= 65:
		return {"id":"content","label":"安居乐业","taxEff":1.00,"moraleDelta":0,"variant":"bronze","desc":"秩序安定，税赋按章足额缴纳"}
	if order_val >= 45:
		return {"id":"grumbling","label":"颇有怨言","taxEff":1.00,"moraleDelta":0,"variant":"amber","desc":"民间已有议论，若再加税恐生流寇"}
	if order_val >= 25:
		return {"id":"resentful","label":"民怨沸腾","taxEff":0.85,"moraleDelta":-2,"variant":"rust","desc":"抗税逃役频发（税收 -15%），治安持续恶化"}
	return {"id":"rebellious","label":"濒临叛乱","taxEff":0.70,"moraleDelta":-4,"variant":"rust","desc":"各地骚乱四起（税收 -30%），军心亦受动摇"}

static func get_stock_exchange_level(state: Dictionary) -> int:
	var best := 0
	for d_var in state.get("districts", []):
		if not (d_var is Dictionary):
			continue
		for b_var in (d_var as Dictionary).get("buildings", []):
			if not (b_var is Dictionary):
				continue
			var b: Dictionary = b_var
			if str(b.get("type", "")) == "stock_exchange":
				best = maxi(best, int(b.get("activeLevel", 0)))
	return best

static func get_best_building_level(state: Dictionary, kinds: Array) -> int:
	var best := 0
	for d_var in state.get("districts", []):
		if not (d_var is Dictionary):
			continue
		for b_var in (d_var as Dictionary).get("buildings", []):
			if b_var is Dictionary and str((b_var as Dictionary).get("type", "")) in kinds:
				best = maxi(best, int((b_var as Dictionary).get("activeLevel", 0)))
	return best

static func get_magic_buy_quota_left(state: Dictionary) -> int:
	var quota := get_best_building_level(state, C.MAGIC_BUY_BUILDINGS) * C.MAGIC_BUY_QUOTA_PER_LEVEL
	return maxi(0, quota - int(state.get("magicPurchasedThisMonth", 0)))

# 物资商栈准入：品类按市场 / 交易所等级分级开放，魔材购入另需持证建筑并受月度限额约束
static func local_supply(s: Dictionary, k: String) -> int:
	# 地方商栈本月来货量，手动和自动采购共用；战略新品只走地区市场。
	return maxi(0,100 - int(s.get("commerce",{}).get("used",{}).get("local-"+k,0)))

static func get_market_trade_access(state: Dictionary, res_key: String, mode: String) -> Dictionary:
	if not C.MARKET_ACCESS_TIERS.has(res_key):
		return {"ok": false, "reason": "该物资不可交易"}
	var tier := int(C.MARKET_ACCESS_TIERS[res_key])
	if tier <= 0:
		if not has_building(state, "market"):
			return {"ok": false, "reason": "须先建成并投产「市场」"}
	elif get_stock_exchange_level(state) < tier:
		return {"ok": false, "reason": "须「黑铁交易所」达到 %d 级" % tier}
	if res_key == "magicMaterials" and mode == "buy":
		if get_best_building_level(state, C.MAGIC_BUY_BUILDINGS) <= 0:
			return {"ok": false, "reason": "购入魔材须有投产的「法师塔」或「炼金室」"}
		var left := get_magic_buy_quota_left(state)
		if left <= 0:
			return {"ok": false, "reason": "本月魔材采购额度已用尽"}
		return {"ok": true, "reason": "", "quotaLeft": left}
	return {"ok": true, "reason": ""}

static func get_stock_fee_rate(state: Dictionary) -> float:
	var lv := get_stock_exchange_level(state)
	if lv >= 3: return 0.02
	if lv == 2: return 0.03
	return 0.05

static func quote_stock_trade(state: Dictionary, stock_id: String, mode: String, shares: int) -> Dictionary:
	if not C.STOCK_DEFS.has(stock_id) or shares <= 0 or not (mode in ["buy", "sell"]):
		return {"ok": false}
	var def: Dictionary = C.STOCK_DEFS[stock_id]
	var stocks: Dictionary = state.get("stocks", {}) if state.get("stocks", {}) is Dictionary else {}
	var st: Dictionary = stocks.get(stock_id, {}) if stocks.get(stock_id, {}) is Dictionary else {}
	var min_p := int(def.minPrice)
	var max_p := int(def.maxPrice)
	var start_p := clampi(int(st.get("price", def.basePrice)), min_p, max_p)
	var shift_pct := float(shares) * 0.002
	var end_p := start_p
	if mode == "buy":
		end_p = clampi(roundi(float(start_p) * (1.0 + shift_pct)), min_p, max_p)
	else:
		end_p = clampi(roundi(float(start_p) * maxf(0.5, 1.0 - shift_pct)), min_p, max_p)
	var avg_p := (float(start_p) + float(end_p)) / 2.0
	var gross := maxi(1, roundi(avg_p * float(shares)))
	var fee_rate := get_stock_fee_rate(state)
	var fee_gold := 0
	var net_gold := gross
	if mode == "sell":
		fee_gold = maxi(1, roundi(float(gross) * fee_rate)) if gross > 1 else 0
		net_gold = maxi(1, gross - fee_gold)
	return {
		"ok": true,
		"stockId": stock_id,
		"startPrice": start_p,
		"endPrice": end_p,
		"grossGold": gross,
		"feeGold": fee_gold,
		"feePct": roundi(fee_rate * 100.0),
		"netGold": net_gold,
	}

static func compute_quarterly_dividends(state: Dictionary) -> Dictionary:
	var m := int(state.get("month", 3))
	var is_q := m in [3, 6, 9, 12]
	var stocks: Dictionary = state.get("stocks", {}) if state.get("stocks", {}) is Dictionary else {}
	var items: Array = []
	var total := 0
	for sid_var in C.STOCK_ORDER:
		var sid := str(sid_var)
		var def: Dictionary = C.STOCK_DEFS[sid]
		var st: Dictionary = stocks.get(sid, {}) if stocks.get(sid, {}) is Dictionary else {}
		var sh := int(st.get("shares", 0))
		var price := int(st.get("price", def.basePrice))
		var eligible := bool(st.get("dividendEligible", true)) and price >= int(def.basePrice)
		if sh > 0 and eligible:
			var div_g := maxi(1, roundi(float(sh) * float(price) * 0.025))
			total += div_g
			items.append({"stockId": sid, "name": str(def.name), "gold": div_g})
	return {"isQuarterEnd": is_q, "total": total, "items": items}

static func step_stocks_month(state: Dictionary, ledger_data: Dictionary) -> Array:
	var notes: Array = []
	var ex := get_exchange(state)
	if not (state.get("stocks") is Dictionary):
		state["stocks"] = C.default_stocks()
	var stocks: Dictionary = state["stocks"]
	var turn_actions: Array = state.get("turnActions", []) if state.get("turnActions", []) is Array else []
	var market: Dictionary = state.get("market", {}) if state.get("market", {}) is Dictionary else {}
	var tax_pol: Dictionary = state.get("taxPolicy", C.default_tax_policy()) if state.get("taxPolicy", {}) is Dictionary else C.default_tax_policy()
	var tax_lv := str(tax_pol.get("level", "normal"))
	var war_tax := bool(tax_pol.get("warTax", false))
	var decree := str((state.get("empire", {}) as Dictionary).get("activeDecree", ""))
	var season := str(state.get("season", "spring"))
	var active_wars := 0
	var trade_pacts := 0
	var alliances := 0
	for f_var in state.get("factions", []):
		if not (f_var is Dictionary):
			continue
		var f: Dictionary = f_var
		if not bool(f.get("alive", false)):
			continue
		if bool(f.get("atWarWithPlayer", false)):
			active_wars += 1
		elif bool(f.get("hasTradePact", false)):
			trade_pacts += 1
		if bool(f.get("hasAlliance", false)):
			alliances += 1

	var cur_turn := int(state.get("turn", 1))
	var battles_this_turn := 0
	for r_var in state.get("battleReports", []):
		if r_var is Dictionary and int((r_var as Dictionary).get("turn", 0)) == cur_turn and str((r_var as Dictionary).get("kind", "")) == "battle":
			battles_this_turn += 1

	var war_declared := false
	var peace_made := false
	var recruited := false
	var disbanded := false
	var built_military := false
	var built_farm := false
	var built_trade := false
	var built_magic := false
	var built_infra := false
	var demolished := false
	var expanded := false
	var explored_ruin := false
	var any_build := false
	for act_var in turn_actions:
		var a := str(act_var)
		if "宣战" in a: war_declared = true
		if "议和" in a: peace_made = true
		if a.begins_with("招募"): recruited = true
		if a.begins_with("遣散"): disbanded = true
		if "开辟新区块" in a: expanded = true
		if "拆除" in a: demolished = true
		if "探索" in a or "古代遗物" in a: explored_ruin = true
		if "开建" in a or "升级" in a:
			any_build = true
			if "兵营" in a or "锻造厂" in a or "靶场" in a or "马厩" in a or "城墙" in a: built_military = true
			if "农场" in a: built_farm = true
			if "市场" in a or "黑铁交易所" in a or "贸易港" in a: built_trade = true
			if "法师塔" in a or "炼金室" in a: built_magic = true
			if "矿场" in a or "采石场" in a or "工坊" in a: built_infra = true

	var net_food := int((ledger_data.get("net", {}) as Dictionary).get("food", 0))
	var food_short := bool(ledger_data.get("foodShortage", false))
	var net_magic := int((ledger_data.get("net", {}) as Dictionary).get("magicMaterials", 0))

	# 市场大势：情绪向 30 月全市场周期回归，叠加确定性噪声（不消耗 rngState）与时局冲击；过热易崩盘
	var seed_off := posmod(int(state.get("seed", 0)), 30)
	var m_phase := posmod(cur_turn + seed_off, 30)
	var m_cycle := 35.0 * (1.0 - 4.0 * absf(float(m_phase) / 30.0 - 0.5))
	var sent := float(ex.get("sentiment", 0)) * 0.6 + m_cycle * 0.4 + (market_noise(state, 11) - 0.5) * 20.0
	if war_declared: sent -= 15.0
	if peace_made: sent += 8.0
	if food_short: sent -= 6.0
	sent -= float(mini(3, active_wars)) * 2.0
	sent += float(mini(4, trade_pacts))
	if any_build: sent += 2.0
	match tax_lv:
		"low": sent += 2.0
		"high": sent -= 2.0
		"extortion": sent -= 4.0
	sent = clampf(sent, -100.0, 100.0)
	var crash := false
	var cooldown := maxi(0, int(ex.get("crashCooldown", 0)) - 1)
	if cooldown <= 0 and (sent <= -70.0 or (sent >= float(C.STOCK_BUBBLE_LINE) and market_noise(state, 29) < (sent - 40.0) / 100.0)):
		crash = true
		cooldown = C.STOCK_CRASH_COOLDOWN
		notes.append("股市崩盘：%s，恐慌踩踏，各股齐跌" % ("泡沫破裂" if sent > 0.0 else "时局惊变"))
		sent = -60.0
	ex["sentiment"] = roundi(sent)
	ex["crashCooldown"] = cooldown
	var trades_now: Dictionary = ex.get("monthTrades", {}) if ex.get("monthTrades", {}) is Dictionary else {}
	var trades_prev: Dictionary = ex.get("lastMonthTrades", {}) if ex.get("lastMonthTrades", {}) is Dictionary else {}

	for sid_var in C.STOCK_ORDER:
		var sid := str(sid_var)
		var def: Dictionary = C.STOCK_DEFS[sid]
		var st: Dictionary = stocks.get(sid, {}) if stocks.get(sid, {}) is Dictionary else {}
		var base_p := int(def.basePrice)
		var cur_p := clampi(int(st.get("price", base_p)), int(def.minPrice), int(def.maxPrice))
		var pct_delta := (float(base_p - cur_p) / float(maxi(1, base_p))) * 12.0
		var reasons: Array[String] = []
		var eligible := true
		var policy := 0.0

		match sid:
			"iron_arms":
				if active_wars > 0:
					pct_delta += float(mini(3, active_wars)) * 4.5
					reasons.append("列强战事军械需求")
				if war_declared:
					pct_delta += 9.0
					policy += 9.0
					reasons.append("新开战端")
				if battles_this_turn > 0:
					pct_delta += float(mini(3, battles_this_turn)) * 4.0
					reasons.append("前线交锋消耗")
				if recruited:
					pct_delta += 4.0
					policy += 4.0
					reasons.append("扩军征募")
				if built_military:
					pct_delta += 5.0
					policy += 5.0
					reasons.append("扩建军工")
				if decree == "iron_mobilization":
					pct_delta += 6.0
					reasons.append("黑铁总动员")
				if war_tax and active_wars > 0:
					pct_delta += 3.0
				if peace_made:
					pct_delta -= 8.0
					policy -= 8.0
					reasons.append("停战减产")
				if disbanded:
					pct_delta -= 4.0
					policy -= 4.0
					reasons.append("裁撤军备")
				if active_wars == 0 and battles_this_turn == 0 and not recruited:
					pct_delta -= 2.5
					eligible = cur_p >= base_p and not peace_made
			"grain_guild":
				if season == "winter":
					pct_delta += 7.0
					reasons.append("严冬粮价走高")
				elif season == "autumn":
					pct_delta -= 6.0
					reasons.append("秋收谷贱")
				if food_short or net_food < 0:
					pct_delta += 8.0
					reasons.append("领地余粮告急")
				if int(market.get("food", 100)) >= 115:
					pct_delta += 5.0
					reasons.append("粮市紧俏")
				elif int(market.get("food", 100)) <= 80:
					pct_delta -= 6.0
					reasons.append("抛粮压价")
				if built_farm:
					pct_delta += 4.0
					policy += 4.0
					reasons.append("兴修农田")
				if decree == "pax_cultivation":
					pct_delta += 5.0
					reasons.append("垦殖安民")
				eligible = not (season == "autumn" and int(market.get("food", 100)) <= 85)
			"maritime_trade":
				if season == "summer":
					pct_delta += 3.0
					reasons.append("夏季航运旺季")
				elif season == "winter":
					pct_delta -= 3.0
					reasons.append("冬季封港")
				if trade_pacts > 0:
					pct_delta += float(mini(4, trade_pacts)) * 3.5
					reasons.append("多国通商畅行")
				if alliances > 0:
					pct_delta += 2.5
				if built_trade:
					pct_delta += 6.0
					policy += 6.0
					reasons.append("兴建商市")
				var port_lv_stock := get_total_trade_port_levels(state)
				if port_lv_stock > 0:
					pct_delta += minf(4.5, float(port_lv_stock) * 1.5)
					reasons.append("贸易港海运畅旺")
				if decree == "mercantile_charter":
					pct_delta += 6.0
					reasons.append("通商敕令")
				if war_declared:
					pct_delta -= 10.0
					policy -= 10.0
					reasons.append("战火阻断商路")
					eligible = false
				if war_tax and active_wars > 0:
					pct_delta -= 6.0
					reasons.append("战争税压抑商贸")
					eligible = false
				if tax_lv == "extortion":
					pct_delta -= 5.0
					reasons.append("苛税伤商")
					eligible = false
				elif tax_lv == "low":
					pct_delta += 3.0
					reasons.append("轻税养商")
			"arcane_spire_co":
				if built_magic:
					pct_delta += 7.0
					policy += 7.0
					reasons.append("兴建魔导设施")
				if explored_ruin:
					pct_delta += 6.0
					policy += 6.0
					reasons.append("遗迹秘法现世")
				if int(market.get("magicMaterials", 100)) >= 115:
					pct_delta += 5.0
					reasons.append("魔材紧俏")
				if decree == "arcane_inquisition":
					pct_delta -= 11.0
					reasons.append("抑魔肃清打压")
					eligible = false
				if net_magic < 0:
					pct_delta -= 5.0
					reasons.append("魔材供给短缺")
					eligible = false
			"iron_mining":
				if season == "spring":
					pct_delta += 3.0
					reasons.append("开春动工")
				if expanded:
					pct_delta += 7.0
					policy += 7.0
					reasons.append("开拓新区块")
				if any_build:
					pct_delta += 4.0
					policy += 4.0
					reasons.append("大兴土木")
				if built_infra:
					pct_delta += 5.0
					policy += 5.0
					reasons.append("矿冶扩产")
				if int(market.get("metal", 100)) >= 115:
					pct_delta += 4.0
					reasons.append("铁锭行情走强")
				elif int(market.get("metal", 100)) <= 80:
					pct_delta -= 5.0
					reasons.append("矿料滞销")
				if demolished:
					pct_delta -= 6.0
					policy -= 6.0
					reasons.append("拆建缩减")
					eligible = false

		# 行业景气周期：按回合推进的三角波（只用整数取模与四则运算，不消耗随机数）
		var period := int(def.get("cycleMonths", 0))
		if period >= 2:
			var phase := posmod(cur_turn + int(def.get("cycleOffset", 0)), period)
			var tri := 1.0 - 4.0 * absf(float(phase) / float(period) - 0.5)
			var cyc := float(def.get("cycleAmp", 0)) * tri
			pct_delta += cyc
			if cyc >= 2.5:
				reasons.append("行业景气上行")
			elif cyc <= -2.5:
				reasons.append("行业景气回落")

		pct_delta += sent * C.STOCK_SENTIMENT_PCT
		if crash:
			pct_delta -= 20.0
			reasons.push_front("崩盘踩踏")
		elif sent >= float(C.STOCK_BULL_LINE):
			reasons.append("牛市人气")
		elif sent <= -float(C.STOCK_BULL_LINE):
			reasons.append("熊市低迷")
		# 内幕交易：近两月手动买入（卖出）后，本月又亲自推出利好（利空）本行业的举措，可能被钱庄监察揭发
		var traded := int(trades_now.get(sid, 0)) + int(trades_prev.get(sid, 0))
		if traded != 0 and absf(policy) >= C.INSIDER_PUSH_MIN and (traded > 0) == (policy > 0.0):
			var risk := minf(0.6, C.INSIDER_BASE_RISK + float(absi(traded)) / 400.0)
			if market_noise(state, 101 + C.STOCK_ORDER.find(sid)) < risk:
				var fine := roundi(float(absi(traded) * cur_p) * float(C.INSIDER_FINE_PCT) / 100.0)
				var res: Dictionary = state.get("resources", {})
				res["gold"] = max(0, res.get("gold", 0) - fine)
				state["reputation"] = clampi(int(state.get("reputation", 0)) - C.INSIDER_REPUTATION, -100, 100)
				notes.append("内幕交易败露：%s成交后随即推出相关举措，罚没 %d 金、声望 -%d" % [str(def.name), fine, C.INSIDER_REPUTATION])
				trades_now.erase(sid)
				trades_prev.erase(sid)
		pct_delta = clampf(pct_delta, -35.0 if crash else -25.0, 28.0)
		var next_p := clampi(roundi(float(cur_p) * (1.0 + pct_delta / 100.0)), int(def.minPrice), int(def.maxPrice))
		if next_p == cur_p and absf(pct_delta) >= 3.0:
			next_p = clampi(cur_p + (1 if pct_delta > 0.0 else -1), int(def.minPrice), int(def.maxPrice))
		var real_pct := roundi((float(next_p - cur_p) / float(maxi(1, cur_p))) * 100.0)
		var history: Array = (st.get("history", []) as Array).duplicate() if st.get("history", []) is Array else []
		history.append(cur_p)
		if history.size() > C.STOCK_HISTORY_MONTHS:
			history = history.slice(history.size() - C.STOCK_HISTORY_MONTHS)
		stocks[sid] = {
			"price": next_p,
			"prevPrice": cur_p,
			"shares": int(st.get("shares", 0)),
			"avgCost": int(st.get("avgCost", 0)),
			"changePct": real_pct,
			"note": "、".join(reasons.slice(0, 2)) if not reasons.is_empty() else "盘面随市微调",
			"dividendEligible": eligible and next_p >= base_p,
			"history": history,
		}
	ex["lastMonthTrades"] = trades_now
	ex["monthTrades"] = {}
	notes.append_array(_run_stock_orders(state))
	notes.append_array(_margin_call(state))
	return notes

static func market_noise(state: Dictionary, salt: int) -> float:
	# 由种子、回合与盐值派生的确定性噪声 [0,1)，不推进 rngState，避免打乱事件随机序列
	var x := (int(state.get("seed", 0)) * 73856093 + int(state.get("turn", 1)) * 19349663 + salt * 83492791) & 0xFFFFFFFF
	for i in 3:
		x = (1664525 * x + 1013904223) & 0xFFFFFFFF
	return float(x) / 4294967296.0

static func get_exchange(state: Dictionary) -> Dictionary:
	if not (state.get("exchange") is Dictionary):
		state["exchange"] = C.default_exchange()
	return state["exchange"]

static func stock_holdings_value(state: Dictionary) -> int:
	var total := 0
	var stocks: Dictionary = state.get("stocks", {}) if state.get("stocks", {}) is Dictionary else {}
	for sid in C.STOCK_ORDER:
		var st: Dictionary = stocks.get(sid, {}) if stocks.get(sid, {}) is Dictionary else {}
		total += int(st.get("shares", 0)) * int(st.get("price", (C.STOCK_DEFS[sid] as Dictionary).basePrice))
	return total

static func margin_interest_pct(state: Dictionary) -> float:
	return float(C.MARGIN_INTEREST_PCT_BY_LEVEL.get(clampi(get_stock_exchange_level(state), 1, 3), 2.0))

static func margin_interest(state: Dictionary) -> int:
	var ex: Dictionary = state.get("exchange", {}) if state.get("exchange", {}) is Dictionary else {}
	var debt := int(ex.get("marginDebt", 0))
	return ceili(float(debt) * margin_interest_pct(state) / 100.0) if debt > 0 else 0

static func margin_capacity(state: Dictionary) -> int:
	var ex: Dictionary = state.get("exchange", {}) if state.get("exchange", {}) is Dictionary else {}
	return maxi(0, floori(float(stock_holdings_value(state)) * float(C.MARGIN_LTV_PCT) / 100.0) - int(ex.get("marginDebt", 0)))

static func apply_stock_trade(state: Dictionary, sid: String, mode: String, sh: int) -> Dictionary:
	# 按报价成交并更新持仓、均价与股价；买入从国库扣款，卖出入账（已扣印花税）。失败时不改动状态
	if not (state.get("stocks") is Dictionary):
		state["stocks"] = C.default_stocks()
	var st: Dictionary = state.stocks.get(sid, C.default_stocks()[sid])
	var cur_sh := int(st.get("shares", 0))
	if mode == "buy" and cur_sh + sh > C.STOCK_MAX_SHARES:
		return {"ok": false, "error": "单只股票最多持有 %d 股" % C.STOCK_MAX_SHARES}
	if mode == "sell" and cur_sh < sh:
		return {"ok": false, "error": "持有股数不足"}
	var q := quote_stock_trade(state, sid, mode, sh)
	if not bool(q.get("ok", false)):
		return {"ok": false, "error": "交易报价失败"}
	var res: Dictionary = state.resources
	if mode == "buy":
		if float(res.get("gold", 0)) < float(q.netGold):
			return {"ok": false, "error": "国库金币不足"}
		res["gold"] = res.gold - int(q.netGold)
		var total_cost := cur_sh * int(st.get("avgCost", 0)) + int(q.netGold)
		st["shares"] = cur_sh + sh
		st["avgCost"] = roundi(float(total_cost) / float(maxi(1, cur_sh + sh)))
	else:
		res["gold"] = res.get("gold", 0) + int(q.netGold)
		st["shares"] = cur_sh - sh
		if cur_sh - sh <= 0:
			st["avgCost"] = 0
	st["price"] = int(q.endPrice)
	state.stocks[sid] = st
	return {"ok": true, "quote": q}

static func _run_stock_orders(state: Dictionary) -> Array:
	# 月末条件委托：按收盘价检查止盈 / 止损（触发即清仓并撤销该价位）与定投（金币或额度不足则跳过）
	var notes: Array = []
	var ex := get_exchange(state)
	var orders: Dictionary = ex.get("orders", {}) if ex.get("orders", {}) is Dictionary else {}
	for sid in C.STOCK_ORDER:
		if not (orders.get(sid) is Dictionary):
			continue
		var o: Dictionary = orders[sid]
		var sname := str((C.STOCK_DEFS[sid] as Dictionary).name)
		var st: Dictionary = state.stocks.get(sid, {})
		var held := int(st.get("shares", 0))
		var price := int(st.get("price", 0))
		var tp := int(o.get("takeProfit", 0))
		var sl := int(o.get("stopLoss", 0))
		if held > 0 and ((tp > 0 and price >= tp) or (sl > 0 and price <= sl)):
			var hit_tp := tp > 0 and price >= tp
			var r := apply_stock_trade(state, sid, "sell", held)
			if bool(r.ok):
				notes.append("%s委托触发：卖出 %s %d 股，得 %d 金" % ["止盈" if hit_tp else "止损", sname, held, int(r.quote.netGold)])
				o["takeProfit"] = 0
				o["stopLoss"] = 0
		var dca := int(o.get("dca", 0))
		if dca > 0:
			var n := mini(dca, C.STOCK_MAX_SHARES - int((state.stocks[sid] as Dictionary).get("shares", 0)))
			if n > 0:
				var r2 := apply_stock_trade(state, sid, "buy", n)
				if bool(r2.ok):
					notes.append("定投买入 %s %d 股，耗 %d 金" % [sname, n, int(r2.quote.netGold)])
		if int(o.get("takeProfit", 0)) <= 0 and int(o.get("stopLoss", 0)) <= 0 and int(o.get("dca", 0)) <= 0:
			orders.erase(sid)
	ex["orders"] = orders
	return notes

static func _margin_call(state: Dictionary) -> Array:
	# 融资负债超过持仓市值 70% 时强制平仓（先卖市值最大的持仓），所得直接偿债，直至回到 50% 以内
	var ex := get_exchange(state)
	var debt := int(ex.get("marginDebt", 0))
	if debt <= 0:
		return []
	if float(debt) <= float(stock_holdings_value(state)) * float(C.MARGIN_CALL_PCT) / 100.0:
		return []
	var sold: Array = []
	var guard := 0
	while debt > 0 and float(debt) > float(stock_holdings_value(state)) * float(C.MARGIN_LTV_PCT) / 100.0 and guard < 20:
		guard += 1
		var best := ""
		var best_v := 0
		for sid in C.STOCK_ORDER:
			var st: Dictionary = state.stocks.get(sid, {})
			var v := int(st.get("shares", 0)) * int(st.get("price", 0))
			if v > best_v:
				best_v = v
				best = sid
		if best == "":
			break
		var held := int((state.stocks[best] as Dictionary).shares)
		var n := mini(held, maxi(1, ceili(float(held) / 2.0)))
		var r := apply_stock_trade(state, best, "sell", n)
		if not bool(r.ok):
			break
		var pay := mini(int(r.quote.netGold), debt)
		state.resources["gold"] = state.resources.gold - pay
		debt -= pay
		sold.append("%s %d 股" % [str((C.STOCK_DEFS[best] as Dictionary).name), n])
	ex["marginDebt"] = debt
	return ["追加保证金不足，强制平仓 %s，余债 %d 金" % ["、".join(sold), debt]] if not sold.is_empty() else []

static func company_sector_levels(state: Dictionary, sector: String) -> int:
	var sec: Dictionary = C.COMPANY_SECTORS.get(sector, {})
	if sec.is_empty():
		return 0
	var types: Array = sec.buildings
	var levels := 0
	for d_var in state.get("districts", []):
		if not (d_var is Dictionary):
			continue
		for b_var in (d_var as Dictionary).get("buildings", []):
			if b_var is Dictionary and str((b_var as Dictionary).get("type", "")) in types:
				levels += int((b_var as Dictionary).get("activeLevel", 0))
	return levels

static func company_found_cost(state: Dictionary, sector: String) -> int:
	return C.COMPANY_FOUND_COST + C.COMPANY_FOUND_COST_PER_LEVEL * company_sector_levels(state, sector)

static func get_company_cap(state: Dictionary) -> int:
	return int(C.COMPANY_CAPS_BY_STAGE.get(str(state.get("stage", "manor_lord")), 1)) + Tech.bonus(state, "companyCap")

static func company_finance(state: Dictionary, company: Dictionary, bonuses: Dictionary = {}, steady: bool = false) -> Dictionary:
	# 公司接手本行业已注资建筑的经营：其金币产出与维护费从国库划到公司账上（实物产出仍归领地），
	# 另得商业化收益、付管理费。steady = 按满爬坡、全部建筑已注资估算（创办前预览用）
	var sec: Dictionary = C.COMPANY_SECTORS.get(str(company.get("sector", "")), {})
	var out := {"levels": 0, "fundedLevels": 0, "transferBuildingGold": 0, "transferIndustryGold": 0, "transferUpkeep": 0,
		"premium": 0, "overhead": 0, "revenue": 0, "cost": 0, "profit": 0, "tax": 0, "netProfit": 0, "rampPct": 100}
	if sec.is_empty():
		return out
	var b: Dictionary = bonuses if bonuses.has("typeLevels") else calculate_district_bonuses(state)
	var op_levels := 0
	var bldg_gold := 0.0
	var ind_gold := 0.0
	var upkeep := 0.0
	for t in sec.buildings:
		op_levels += int((b.typeLevels as Dictionary).get(t, 0))
		bldg_gold += float((b.typeBuildingGold as Dictionary).get(t, 0.0))
		ind_gold += float((b.typeIndustryGold as Dictionary).get(t, 0.0))
		upkeep += float((b.typeUpkeep as Dictionary).get(t, 0))
	upkeep *= float(b.get("upkeepMult", 1.0))
	var funded := op_levels if steady else mini(op_levels, int(company.get("fundedLevels", op_levels)))
	var share := float(funded) / float(op_levels) if op_levels > 0 else 0.0
	var sdef: Dictionary = C.STOCK_DEFS[str(sec.stockId)]
	var stocks: Dictionary = state.get("stocks", {}) if state.get("stocks", {}) is Dictionary else {}
	var sprice := int((stocks.get(str(sec.stockId), {}) as Dictionary).get("price", sdef.basePrice)) if stocks.get(str(sec.stockId), {}) is Dictionary else int(sdef.basePrice)
	var sentiment := clampf(float(sprice) / float(maxi(1, int(sdef.basePrice))), 0.6, 1.6)
	var ramp := 1.0 if steady else minf(1.0, float(company_age_months(state, company) + 1) / float(C.COMPANY_RAMP_MONTHS))
	out.levels = op_levels
	out.fundedLevels = funded
	out.transferBuildingGold = roundi(bldg_gold * share)
	out.transferIndustryGold = roundi(ind_gold * share)
	out.transferUpkeep = roundi(upkeep * share)
	out.premium = roundi(float(C.COMPANY_PREMIUM_BASE + C.COMPANY_PREMIUM_PER_LEVEL * funded) * sentiment * ramp * Tech.pct(state, "companyPremiumPct"))
	out.overhead = C.COMPANY_OVERHEAD_BASE + C.COMPANY_OVERHEAD_PER_LEVEL * funded
	out.revenue = int(out.transferBuildingGold) + int(out.transferIndustryGold) + int(out.premium)
	out.cost = int(out.transferUpkeep) + int(out.overhead)
	out.profit = int(out.revenue) - int(out.cost)
	# 企业所得税：盈利 × 20% × 税率档倍数（轻税 0.8 ~ 苛税 1.5）
	var tax_pol: Dictionary = state.get("taxPolicy", {}) if state.get("taxPolicy", {}) is Dictionary else {}
	var tdef: Dictionary = C.TAX_LEVELS.get(str(tax_pol.get("level", "normal")), C.TAX_LEVELS.normal)
	out.tax = roundi(float(maxi(0, int(out.profit))) * float(C.COMPANY_TAX_PCT) / 100.0 * float(tdef.taxMult))
	out.netProfit = int(out.profit) - int(out.tax)
	out.rampPct = roundi(ramp * 100.0)
	return out

static func company_profit(state: Dictionary, company: Dictionary, bonuses: Dictionary = {}) -> int:
	return int(company_finance(state, company, bonuses).profit)

static func company_unfunded_levels(state: Dictionary, company: Dictionary) -> int:
	return maxi(0, company_sector_levels(state, str(company.get("sector", ""))) - int(company.get("fundedLevels", 0)))

static func company_age_months(state: Dictionary, company: Dictionary) -> int:
	return maxi(0, int(state.get("turn", 1)) - int(company.get("foundedTurn", state.get("turn", 1))))

static func company_fair_price(state: Dictionary, company: Dictionary, extra_months: int = 0, bonuses: Dictionary = {}) -> int:
	# 公司公允估值（金）= 净资产（出资 + 留存 − 累计亏损）+ 税后月利 × 市盈倍数；倍数 = min(36, 3 × 经营月数)，
	# 刚创办的公司没有盈利记录，只值本金；亏损时按至多 6 个月亏损折价。出售 / 回购 p% 股份按估值 × p / 100 计价
	var age := company_age_months(state, company) + maxi(0, extra_months)
	var multiple := mini(C.COMPANY_PE_MAX_MONTHS, C.COMPANY_PE_RAMP_PER_MONTH * age)
	var capital := maxi(1, int(company.get("capital", C.COMPANY_FOUND_COST)))
	var fin := company_finance(state, company, bonuses)
	if int(fin.profit) < 0:
		return maxi(1, capital + int(fin.profit) * mini(multiple, C.COMPANY_LOSS_VALUE_MONTHS))
	return capital + int(fin.netProfit) * multiple

static func company_player_income(state: Dictionary, bonuses: Dictionary = {}) -> Dictionary:
	# 盈利先缴企业所得税入国库，税后按分红政策派发（你按持股分得），其余留存进公司净资产；
	# 亏损由公司净资产承担，不从国库扣。划转的建筑金币与维护费另行汇总，供账本从国库项目中扣除
	var total := 0
	var items: Array = []
	var t_bldg := 0
	var t_ind := 0
	var t_up := 0
	var b: Dictionary = bonuses if bonuses.has("typeLevels") else calculate_district_bonuses(state)
	for c_var in state.get("companies", []):
		if not (c_var is Dictionary):
			continue
		var c: Dictionary = c_var
		var fin := company_finance(state, c, b)
		var gross := int(fin.profit)
		var net := int(fin.netProfit)
		var payout := clampi(int(c.get("payoutPct", 100)), 0, 100)
		var dist := roundi(float(maxi(0, net)) * float(payout) / 100.0)
		var mine := roundi(float(dist) * float(100 - int(c.get("publicPct", 0))) / 100.0)
		total += mine + int(fin.tax)
		t_bldg += int(fin.transferBuildingGold)
		t_ind += int(fin.transferIndustryGold)
		t_up += int(fin.transferUpkeep)
		items.append({"companyId": str(c.get("id", "")), "name": str(c.get("name", "")), "profit": gross, "gold": mine + int(fin.tax),
			"tax": int(fin.tax), "netProfit": net, "dividend": mine, "retained": maxi(0, net) - dist,
			"revenue": int(fin.revenue), "cost": int(fin.cost), "capital": int(c.get("capital", C.COMPANY_FOUND_COST))})
	return {"total": total, "items": items, "transferBuildingGold": t_bldg, "transferIndustryGold": t_ind, "transferUpkeep": t_up}

static func _bankrupt_company(state: Dictionary, c: Dictionary, notes: Array) -> void:
	# 破产后果：声望受损；已上市另伤民心；交易所信用受损期间不得创办公司；持股外国势力好感下降
	var listed := bool(c.get("listed", false)) and int(c.get("publicPct", 0)) > 0
	state["reputation"] = clampi(int(state.get("reputation", 0)) - C.COMPANY_BANKRUPT_REPUTATION, -100, 100)
	if listed and state.get("population") is Dictionary:
		state.population["order"] = clampi(int(state.population.get("order", 75)) - C.COMPANY_BANKRUPT_ORDER, 0, 100)
	var fh: Dictionary = c.get("foreignHolders", {}) if c.get("foreignHolders", {}) is Dictionary else {}
	for fid in fh.keys():
		var f := C.lookup(state.get("factions", []), str(fid))
		if not f.is_empty():
			f["opinion"] = clampi(int(f.get("opinion", 0)) - 10, -100, 100)
	get_exchange(state)["creditBanUntil"] = int(state.get("turn", 1)) + C.COMPANY_BANKRUPT_BAN_MONTHS
	notes.append("%s资不抵债宣告破产，所辖产业收归国库%s；声望 -%d，%d 个月内不得再创办公司" % [
		str(c.get("name", "")), "，公众股东血本无归、治安 -%d" % C.COMPANY_BANKRUPT_ORDER if listed else "",
		C.COMPANY_BANKRUPT_REPUTATION, C.COMPANY_BANKRUPT_BAN_MONTHS])

static func step_companies_month(state: Dictionary, ledger_data: Dictionary = {}) -> Array:
	# 本月盈利留存转入净资产、亏损冲减净资产，耗尽即破产；季末发布季报；外国势力认购或撤资；返回月报提示
	var stocks: Dictionary = state.get("stocks", {}) if state.get("stocks", {}) is Dictionary else {}
	var bonuses: Dictionary = calculate_district_bonuses(state)
	var month_items := {}
	var gb: Variant = ledger_data.get("goldBreakdown", {})
	if gb is Dictionary and (gb as Dictionary).get("companyItems", []) is Array:
		for it in (gb as Dictionary).companyItems:
			if it is Dictionary:
				month_items[str((it as Dictionary).get("companyId", ""))] = it
	var cur_items: Array = company_player_income(state, bonuses).items
	var is_quarter := int(state.get("month", 3)) in [3, 6, 9, 12]
	var notes: Array = []
	var keep: Array = []
	for c_var in state.get("companies", []):
		if not (c_var is Dictionary):
			continue
		var c: Dictionary = c_var
		var sec: Dictionary = C.COMPANY_SECTORS.get(str(c.get("sector", "")), {})
		var cid := str(c.get("id", ""))
		var item: Dictionary = month_items.get(cid, {})
		if item.is_empty():
			for ci in cur_items:
				if str(ci.companyId) == cid:
					item = ci
		var month_p := int(item.get("profit", 0))
		var net_p := int(item.get("netProfit", month_p))
		if month_p < 0:
			c["capital"] = int(c.get("capital", C.COMPANY_FOUND_COST)) + month_p
			if int(c.capital) <= 0:
				_bankrupt_company(state, c, notes)
				continue
			notes.append("%s本月亏损 %d 金，净资产余 %d 金" % [str(c.get("name", "")), -month_p, int(c.capital)])
		else:
			c["capital"] = int(c.get("capital", C.COMPANY_FOUND_COST)) + int(item.get("retained", 0))
		keep.append(c)
		var listed := bool(c.get("listed", false))
		var price_mult := 1.0
		# 季报：季度税后利润对比上季水平，上市公司超预期 / 不及预期时股价跳涨 / 跳水
		c["quarterProfit"] = int(c.get("quarterProfit", 0)) + net_p
		if is_quarter:
			var q := int(c.quarterProfit)
			if listed and c.has("reportedProfit"):
				var expected := int(c.reportedProfit) * 3
				var surprise := float(q - expected) * 100.0 / float(maxi(10, absi(expected)))
				if surprise >= float(C.COMPANY_REPORT_SURPRISE_PCT):
					price_mult *= 1.08
					notes.append("%s季报超预期：季度税后利润 %d 金（预期 %d），股价跳涨" % [str(c.get("name", "")), q, expected])
				elif surprise <= -float(C.COMPANY_REPORT_SURPRISE_PCT):
					price_mult *= 0.9
					notes.append("%s季报不及预期：季度税后利润 %d 金（预期 %d），股价跳水" % [str(c.get("name", "")), q, expected])
			c["reportedProfit"] = roundi(float(q) / 3.0)
			c["quarterProfit"] = 0
		# 外国势力持股：交战即抛售撤资；持股 ≥10% 的势力好感逐月上升；盈利上市公司每月至多被认购一次
		var fh: Dictionary = (c.get("foreignHolders", {}) as Dictionary).duplicate() if c.get("foreignHolders", {}) is Dictionary else {}
		for fid in fh.keys():
			var f := C.lookup(state.get("factions", []), str(fid))
			if f.is_empty() or not bool(f.get("alive", false)):
				fh.erase(fid)
			elif bool(f.get("atWarWithPlayer", false)):
				notes.append("%s因战事抛售所持%s %d%% 股份撤资，股价重挫" % [str(f.get("name", fid)), str(c.get("name", "")), int(fh[fid])])
				fh.erase(fid)
				price_mult *= 0.85
			elif int(fh[fid]) >= 10:
				f["opinion"] = mini(100, int(f.get("opinion", 0)) + 1)
		if listed and net_p > 0:
			var held := 0
			for v in fh.values():
				held += int(v)
			if int(c.get("publicPct", 0)) - held >= C.FOREIGN_STAKE_STEP:
				var factions: Array = state.get("factions", [])
				var sec_idx := C.COMPANY_SECTOR_ORDER.find(str(c.get("sector", "")))
				for fi in factions.size():
					var f: Dictionary = factions[fi]
					var fid := str(f.get("id", ""))
					if not bool(f.get("alive", false)) or bool(f.get("atWarWithPlayer", false)) or not bool(f.get("contacted", true)) or bool(f.get("isRebel", false)):
						continue
					if int(f.get("opinion", 0)) < C.FOREIGN_MIN_OPINION or int(fh.get(fid, 0)) + C.FOREIGN_STAKE_STEP > C.FOREIGN_STAKE_MAX:
						continue
					if market_noise(state, 300 + fi * 13 + sec_idx) < 0.12:
						fh[fid] = int(fh.get(fid, 0)) + C.FOREIGN_STAKE_STEP
						price_mult *= 1.03
						notes.append("%s认购%s %d%% 流通股（合计 %d%%）" % [str(f.get("name", fid)), str(c.get("name", "")), C.FOREIGN_STAKE_STEP, int(fh[fid])])
						break
		c["foreignHolders"] = fh
		# 月结时本月经营已完成（turn 尚未 +1），按多经营 1 个月估值
		var fair := company_fair_price(state, c, 1, bonuses)
		var cur := maxi(1, int(c.get("price", fair)))
		var next := fair
		if listed:
			# 上市后股价向公允价回归，跟随同行业股票当月涨跌，再叠加季报与外资进出的冲击
			var sec_chg := int((stocks.get(str(sec.get("stockId", "")), {}) as Dictionary).get("changePct", 0)) if stocks.get(str(sec.get("stockId", "")), {}) is Dictionary else 0
			next = maxi(1, roundi((float(cur) + float(fair - cur) * 0.35 + float(cur) * float(sec_chg) * 0.005) * price_mult))
		var history: Array = (c.get("history", []) as Array).duplicate() if c.get("history", []) is Array else []
		history.append(cur)
		if history.size() > C.STOCK_HISTORY_MONTHS:
			history = history.slice(history.size() - C.STOCK_HISTORY_MONTHS)
		c["history"] = history
		c["prevPrice"] = cur
		c["price"] = next
		c["changePct"] = roundi(float(next - cur) / float(cur) * 100.0)
		c["profit"] = month_p
	state["companies"] = keep
	return notes

static func compute_preview_ledger(state: Dictionary) -> Dictionary:
	return ledger(state,calculate_district_bonuses(state))

# 只在玩家展开产业页时推演一年，沿用月结配方和先生产、后竣工的顺序。
static func production_outlook(state: Dictionary) -> Dictionary:
	var sim := state.duplicate()
	for key in ["resources", "districts", "population"]:
		sim[key] = state[key].duplicate(true)
	var result := {"firstStop":{}, "winter":[], "foodGap":0}
	var track_winter := int(state.month) >= 9 or int(state.month) <= 2
	var speed := 1 if _has_active_officer(sim, "egg_char_yusang") else 0
	for offset in 12:
		settle_limits(sim)
		var bonuses: Dictionary = calculate_district_bonuses(sim)
		var book: Dictionary = ledger(sim, bonuses)
		if offset == 0:
			result["ledger"] = book
			result["workers"] = bonuses.workers
			result["lines"] = bonuses.lines.duplicate(true)
			result["fullDemand"] = add_resources(book.consumption.duplicate(), bonuses.unmet)
		for line in bonuses.lines:
			for k in line.missing:
				if not result.firstStop.has(k):
					result.firstStop[k] = {"offset":offset, "month":sim.month, "factory":line.name}
		for key in C.RESOURCE_KEYS:
			sim.resources[key] = maxi(0, int(sim.resources[key]) + int(book.net[key]))
		if track_winter:
			result.foodGap += int(book.net.food)
			result.winter.append({"month":sim.month, "balance":int(state.resources.food) + result.foodGap})
			if sim.month == 2: track_winter = false
		sim.population.civilians = book.populationEnd
		for d in sim.districts:
			for b in d.buildings:
				if not b.monthsLeft: continue
				b.monthsLeft = maxi(0, b.monthsLeft - 1 - C.SEASON_EFFECTS[sim.season].buildSpeedBonus - speed)
				if not b.monthsLeft: b.activeLevel = b.level
		sim.turn += 1
		sim.month = int(sim.month) % 12 + 1
		if sim.month == 1: sim.year += 1
		sim.season = C.get_season_by_month(sim.month)
	return result

static func ledger(s,bonuses):
	var income = bonuses.income
	var costs = bonuses.consumption
	var race = C.RACE_MODIFIERS[s.race]
	var decree = s.empire.activeDecree
	var start = s.population.civilians
	costs.food += ceili(start*0.2*race.food)
	var tax_pol: Dictionary = s.get("taxPolicy", C.default_tax_policy()) if s.get("taxPolicy", {}) is Dictionary else C.default_tax_policy()
	var tax_lv := str(tax_pol.get("level", "normal"))
	var tax_def: Dictionary = C.TAX_LEVELS.get(tax_lv, C.TAX_LEVELS.normal)
	var attitude := get_subject_attitude(int(round(float(s.population.get("order", 75)))))
	var has_active_war := false
	for f in s.factions:
		if not f.alive: continue
		if f.atWarWithPlayer:
			has_active_war = true
			break
	var vassal_trib := compute_vassal_resource_tribute(s)
	var war_tax_active := bool(tax_pol.get("warTax", false)) and has_active_war
	var gold_tax_mult := float(tax_def.taxMult) * float(attitude.taxEff)
	var trade_info := compute_trade_pact_details(s)
	var trade_g := int(trade_info.total)
	var trib_g := int(vassal_trib.goldTotal)
	# 公司经营的建筑：金币产出与维护费划到公司账上，国库只按持股分得公司盈利
	var comp_info := company_player_income(s, bonuses)
	var comp_g := int(comp_info.total)
	var terr_g := roundi(float(bonuses.get("territoryGold", 0.0)) * gold_tax_mult)
	var bldg_g := maxi(0, roundi((float(bonuses.get("buildingGold", 0.0)) - float(comp_info.transferBuildingGold)) * gold_tax_mult))
	var ind_g := maxi(0, roundi(float(bonuses.get("industryGold", 0.0)) - float(comp_info.transferIndustryGold)))
	var owned = s.hexes.filter(func(h): return h.ownerId == "player").size()
	var war_tax_g := roundi((float(start) * 0.15 + float(owned) * 4.0) * float(attitude.taxEff)) if war_tax_active else 0
	var div_info := compute_quarterly_dividends(s)
	var div_g := int(div_info.total) if bool(div_info.isQuarterEnd) else 0
	var off_up := 0
	for c in s.roster: off_up += int(c.upkeepGold)
	var cap_info := TR.empire_capacity(s)
	var admin_up := floori(float(int(cap_info.over) * C.ADMIN_GOLD_PER_OVER_HEX) / (2.0 if s.empire.hasPrivyCouncil else 1.0))
	var low_control := TR.count_low_control(s)
	var fl = M.get_force_limit(s)
	var fl_mult = float(fl.upkeepMult)
	var war_upkeep_mult := 0.85 if war_tax_active else 1.0
	var army_gold := Tech.pct(s, "armyGoldPct")
	var army_up := 0
	for army in s.legions:
		if army.ownerId != "player": continue
		var stats = M.stats(army,s,bonuses.alchemy>0)
		army_up += ceili(float(stats.upkeepGold)*fl_mult*war_upkeep_mult*army_gold - 1e-9)
		costs.food += ceili(float(stats.upkeepFood)*fl_mult - 1e-9)
		costs.magicMaterials += stats.upkeepMagic
	var gear_need := M.gear_need(s.legions.filter(func(l): return l.ownerId == "player"), str(s.race))
	for sc_var in s.get("scouts", []):
		if sc_var is Dictionary:
			army_up += int((sc_var as Dictionary).get("upkeepGold", C.SCOUT_UPKEEP_GOLD))
	var bldg_up := maxi(0, int(bonuses.get("buildingUpkeepGold", int(costs.gold))) - int(comp_info.get("transferUpkeep", 0)))
	var vassal_res: Dictionary = vassal_trib.total
	for k in C.RESOURCE_KEYS:
		income[k] = roundi(income[k]) + int(vassal_res.get(k, 0))
	income["gold"] = terr_g + bldg_g + ind_g + trade_g + trib_g + war_tax_g + div_g + comp_g
	var interest_g := margin_interest(s)
	var navy_up := Navy.upkeep(s)
	costs["gold"] = bldg_up + off_up + army_up + navy_up + admin_up + interest_g
	# 装备在其他用途之后支取，供应率为实付比例
	var gear_paid := {}
	for k in gear_need:
		var left: int = maxi(0, int(s.resources[k]) + int(income[k]) - ceili(float(costs[k])))
		gear_paid[k] = mini(100, left * 100 / int(gear_need[k]))
		costs[k] += gear_need[k]
	var net = {}
	for k in C.RESOURCE_KEYS:
		net[k] = income[k]-costs[k]
	var shortage = s.resources.food+net.food < 0
	var deficit = s.resources.gold+net.gold < 0
	var alerts = bonuses.alerts
	if not bonuses.seaSupply.ports.is_empty():
		alerts.append_array(sea_supply_lines(bonuses, true))
	if navy_up > 0 and deficit:
		alerts.append("舰队维护需 %d 金，欠费将暂停修理并降低 25%% 火力" % navy_up)
	if int(cap_info.over) > 0:
		alerts.append("疆域超出帝国容量（%d/%d），全境控制力下滑并加收行政金与影响力" % [int(cap_info.used), int(cap_info.cap)])
	if low_control > 0:
		alerts.append("%d 块领地控制力低于 %d，民心浮动" % [low_control, C.CONTROL_LOW])
	var unrest_hot: Array = []
	var occupied_n := 0
	for h in s.hexes:
		if str(h.get("ownerId", "")) != "player":
			continue
		if h.get("occupierId", null) != null:
			occupied_n += 1
		if int(h.get("unrest", 0)) >= C.UNREST_WARNING:
			unrest_hot.append(str(h.name))
	if not unrest_hot.is_empty():
		alerts.append("叛乱预警：%s民怨沸腾（满 %d 将起事），可驻军、派地方长官或赈济安抚" % ["、".join(unrest_hot.slice(0, 3)), C.UNREST_OUTBREAK])
	if occupied_n > 0:
		alerts.append("%d 块领地被敌军占领，停止产出" % occupied_n)
	if fl.overCount > 0:
		alerts.append("兵力超出软上限（%d/%d），军费 +%d%%、治安 -%d/月" % [fl.current, fl.softCap, roundi((fl_mult-1.0)*100.0), fl.orderPenalty])
	if int(round(float(s.population.get("order", 75)))) < 45:
		alerts.append("臣民「%s」（%s）" % [str(attitude.label), str(attitude.desc)])
	for it in comp_info.items:
		if int(it.profit) < 0:
			alerts.append("%s本月预计亏损 %d 金（净资产 %d 金），耗尽即破产" % [str(it.name), -int(it.profit), int(it.capital)])
	if shortage: alerts.append("缺粮，人口流失")
	if deficit: alerts.append("国库亏空，军心动摇")
	if s.resources.magicMaterials+net.magicMaterials < 0: alerts.append("魔材短缺，魔法部队士气受损")
	var gear_short: Array = gear_paid.keys().filter(func(k): return gear_paid[k] < 100)
	if not gear_short.is_empty():
		alerts.append("军队装备不足（%s），相关兵种战力将下降" % "、".join(gear_short.map(func(k): return "%s %d%%" % [C.GEAR_LABELS.get(k, k), gear_paid[k]])))
	var raw_growth := float(bonuses.populationGrowth) * float(tax_def.growthMult) * (0.85 if war_tax_active else 1.0) * Tech.pct(s, "popGrowthPct")
	var growth = mini(roundi(raw_growth),maxi(0,bonuses.populationCap-start))
	if shortage: growth = int(start*0.97)-start
	var gold_breakdown := {
		"income": {"territory": terr_g, "buildings": bldg_g, "industry": ind_g, "tradePacts": trade_g, "tribute": trib_g, "warTax": war_tax_g, "dividends": div_g, "companies": comp_g},
		"expenses": {"buildings": bldg_up, "officers": off_up, "army": army_up, "navy": navy_up, "admin": admin_up, "interest": interest_g},
		"tradePactCount": int(trade_info.count),
		"tradePactItems": trade_info.items,
		"dividendItems": div_info.items if bool(div_info.isQuarterEnd) else [],
		"companyItems": comp_info.items,
		"forceLimitMultPct": roundi(fl_mult * 100.0),
		"taxLevel": tax_lv,
		"warTaxActive": war_tax_active,
		"attitudeId": str(attitude.id),
		"attitudeLabel": str(attitude.label),
		"taxEffPct": roundi(float(attitude.taxEff) * 100.0),
	}
	return {"turn":s.turn,"year":s.year,"month":s.month,"season":s.season,"income":income,"consumption":costs,
		"net":net,"populationStart":start,"populationGrowth":growth,"populationEnd":start+growth,
		"populationCap":bonuses.populationCap,"foodShortage":shortage,
		"orderDelta":bonuses.orderDelta+int(tax_def.orderDelta)-(4 if war_tax_active else 0)-(6 if shortage else 0)-(3 if deficit else 0)-int(fl.orderPenalty)-floori(float(low_control)/2.0),
		"influence":TR.influence_breakdown(s),
		"gear":{"need":gear_need,"paidPct":gear_paid},
		"capacity":cap_info,
		"lowControlHexes":low_control,
		"vassalResources":vassal_res,
		"goldBreakdown":gold_breakdown, "seaSupply":bonuses.seaSupply,
		"actionsTaken":s.turnActions.duplicate(),"worldChanges":[],
		"eventSummaries":s.turnActions.filter(func(a): return a.begins_with("事件：")),"alerts":alerts}


static func get_vassal_resource_pool(s: Dictionary, f: Dictionary) -> Dictionary:
	var tier := str(f.get("tier", "lord"))
	var base: Dictionary = C.VASSAL_BASE_RESOURCE_POOL.get(tier, C.VASSAL_BASE_RESOURCE_POOL.lord)
	var pool := {
		"food": float(base.get("food", 0)),
		"wood": float(base.get("wood", 0)),
		"stone": float(base.get("stone", 0)),
		"iron": float(base.get("iron", 0)),
		"magicMaterials": float(base.get("magicMaterials", 0)),
	}
	var fid := str(f.get("id", ""))
	for h_var in s.get("hexes", []):
		if not (h_var is Dictionary):
			continue
		var h: Dictionary = h_var
		if str(h.get("ownerId", "")) != fid or h.get("occupierId", null) != null:
			continue
		var ny: Dictionary = (C.NODE_YIELDS.get(str(h.get("nodeType", "empty")), {}) as Dictionary).get("yield", {})
		for k in ["food", "wood", "stone", "iron", "magicMaterials"]:
			pool[k] = float(pool[k]) + float(ny.get(k, 0))
		pool["iron"] = float(pool["iron"]) + float(ny.get("ironOre", 0)) * 0.5
		pool["magicMaterials"] = float(pool["magicMaterials"]) + float(ny.get("manaCrystal", 0)) * 0.5
	return {
		"food": roundi(float(pool["food"])),
		"wood": roundi(float(pool["wood"])),
		"stone": roundi(float(pool["stone"])),
		"iron": roundi(float(pool["iron"])),
		"magicMaterials": roundi(float(pool["magicMaterials"])),
	}


static func compute_vassal_tribute_for(s: Dictionary, f: Dictionary) -> Dictionary:
	var contract := C.sanitize_vassal_contract(f.get("vassalContract", null))
	var decree := str((s.get("empire", {}) as Dictionary).get("activeDecree", ""))
	var decree_mult := 1.4 if decree == "vassal_levy" else 1.0
	var gold_def: Dictionary = C.VASSAL_GOLD_TRIBUTE_RATES.get(str(contract.goldTribute), C.VASSAL_GOLD_TRIBUTE_RATES.normal)
	var gold := roundi(float(f.get("tributeGold", 0)) * float(gold_def.mult) * decree_mult)
	var res_def: Dictionary = C.VASSAL_TRIBUTE_RATES.get(str(contract.resourceTribute), C.VASSAL_TRIBUTE_RATES.none)
	var ratio := float(res_def.ratio)
	var focus := str(contract.resourceFocus)
	var pool := get_vassal_resource_pool(s, f)
	var resources := {"food": 0, "wood": 0, "stone": 0, "iron": 0, "magicMaterials": 0}
	if ratio > 0.0:
		if focus == "all":
			for k in ["food", "wood", "stone", "iron", "magicMaterials"]:
				resources[k] = roundi(float(pool.get(k, 0)) * ratio * decree_mult)
		elif resources.has(focus):
			resources[focus] = roundi(float(pool.get(focus, 0)) * ratio * 2.0 * decree_mult)
	return {"gold": gold, "resources": resources, "pool": pool, "contract": contract}


static func compute_vassal_resource_tribute(s: Dictionary) -> Dictionary:
	var total := {"food": 0, "wood": 0, "stone": 0, "iron": 0, "magicMaterials": 0}
	var gold_total := 0
	var items: Array = []
	for f_var in s.get("factions", []):
		if not (f_var is Dictionary):
			continue
		var f: Dictionary = f_var
		if not bool(f.get("alive", false)) or bool(f.get("atWarWithPlayer", false)) or not bool(f.get("isVassalOfPlayer", false)):
			continue
		var t := compute_vassal_tribute_for(s, f)
		gold_total += int(t.gold)
		var res: Dictionary = t.resources
		for k in ["food", "wood", "stone", "iron", "magicMaterials"]:
			total[k] = int(total[k]) + int(res.get(k, 0))
		items.append({
			"factionId": str(f.get("id", "")),
			"name": str(f.get("name", "")),
			"gold": int(t.gold),
			"resources": res,
			"contract": t.contract,
		})
	return {"total": total, "goldTotal": gold_total, "items": items}


# 月末按固定物资顺序成交，上一笔的收支可改变下一笔的购买能力。
static func settle_auto_trades(s: Dictionary) -> Dictionary:
	var orders_var: Variant = s.get("autoTrades", {})
	if not (orders_var is Dictionary) or (orders_var as Dictionary).is_empty():
		return {}
	var orders: Dictionary = orders_var
	if not (s.get("market") is Dictionary):
		s["market"] = C.default_market()
	var notes: Array = []
	var orders_settled: Array = []
	var net := {"gold": 0}
	for res_key in C.TRADABLE_RESOURCES:
		var order_var: Variant = orders.get(res_key, null)
		if not (order_var is Dictionary):
			continue
		var order: Dictionary = order_var
		var mode := str(order.get("mode", ""))
		var amt := int(order.get("amount", 0))
		if mode not in ["buy", "sell"] or amt <= 0:
			continue
		var entry := {"resource": res_key, "mode": mode, "requested": amt, "filled": 0, "goldDelta": 0, "reason": ""}
		orders_settled.append(entry)
		var access := get_market_trade_access(s, res_key, mode)
		if not bool(access.ok):
			entry["reason"] = str(access.get("reason", ""))
			continue
		var exec_amt := amt
		if mode == "buy":
			var left := local_supply(s,res_key)
			exec_amt = mini(exec_amt,left)
			if exec_amt <= 0:
				entry["reason"] = "商栈本月货源售罄"
				continue
			if res_key == "magicMaterials":
				exec_amt = mini(exec_amt, int(access.get("quotaLeft", 0)))
			if exec_amt <= 0:
				entry["reason"] = "当月魔材采购额度不足"
				continue
			var q := quote_market_trade(s, res_key, "buy", exec_amt)
			if not bool(q.get("ok", false)):
				entry["reason"] = "无法取得成交报价"
				continue
			var cost := int(q.totalGold)
			if int(s.resources.gold) < cost:
				entry["reason"] = "国库不足"
				notes.append("自动购入%s略过（国库不足 %d 金）" % [res_key, cost])
				continue
			s.resources.gold = int(s.resources.gold) - cost
			s.commerce.used["local-"+res_key] = 100-left+exec_amt
			s.resources[res_key] = int(s.resources[res_key]) + exec_amt
			s.market[res_key] = int(q.endIndex)
			if res_key == "magicMaterials":
				s["magicPurchasedThisMonth"] = int(s.get("magicPurchasedThisMonth", 0)) + exec_amt
			entry["filled"] = exec_amt
			entry["goldDelta"] = -cost
			if exec_amt < amt:
				entry["reason"] = "商栈余量不足" if exec_amt == left else "受当月魔材采购额度限制"
			net["gold"] -= cost
			net[res_key] = exec_amt
			notes.append("自动购入 %s %d（-%d 金）" % [res_key, exec_amt, cost])
		else:
			var stock := int(floor(float(s.resources.get(res_key, 0))))
			exec_amt = mini(exec_amt, stock)
			if exec_amt <= 0:
				entry["reason"] = "库存不足"
				continue
			var q := quote_market_trade(s, res_key, "sell", exec_amt)
			if not bool(q.get("ok", false)):
				entry["reason"] = "无法取得成交报价"
				continue
			var gain := int(q.totalGold)
			s.resources[res_key] = int(s.resources[res_key]) - exec_amt
			s.resources.gold = int(s.resources.gold) + gain
			s.market[res_key] = int(q.endIndex)
			entry["filled"] = exec_amt
			entry["goldDelta"] = gain
			if exec_amt < amt:
				entry["reason"] = "库存不足"
			net["gold"] += gain
			net[res_key] = -exec_amt
			notes.append("自动售出 %s %d（+%d 金）" % [res_key, exec_amt, gain])
	return {"orders": orders_settled, "net": net, "notes": notes}


static func preview_auto_trades(s: Dictionary) -> Dictionary:
	var items := []
	if not s.get("autoTrades") is Dictionary or s.autoTrades.is_empty():
		return {"items":items, "estGoldDelta":0}
	# 只复制结算会写入的分支。经营收支先于委托入账，手动采购与委托共用余量。
	var sim := s.duplicate()
	sim.resources = s.resources.duplicate()
	sim.market = s.get("market", {}).duplicate()
	sim.commerce = s.get("commerce", {}).duplicate()
	sim.commerce.used = sim.commerce.get("used", {}).duplicate()
	apply_resource_delta(sim, s.get("previewLedger", {}).get("net", {}))
	var settled := settle_auto_trades(sim)
	for entry: Dictionary in settled.orders:
		items.append({
			"resource":entry.resource, "mode":entry.mode, "requested":entry.requested,
			"amount":entry.filled, "estGold":absi(entry.goldDelta),
			"ok":entry.filled > 0, "reason":entry.reason,
		})
	return {"items":items, "estGoldDelta":settled.net.gold}
