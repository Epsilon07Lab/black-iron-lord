class_name EconomyEngine
extends RefCounted

const C = preload("constants.gd")
const M = preload("military.gd")
const TR = preload("territory.gd")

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
			"magicMaterials", "manaCrystal":
				if decree == "arcane_inquisition": mult *= 1.2
			"weapons":
				if decree == "iron_mobilization": mult *= 1.25
		if collect:
			if k in ["wood","herbs"]: mult *= race.forest * (1.25 if sue_active else 1.0)
			if k in ["stone","metal","ironOre","manaCrystal"]: mult *= race.mining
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
		if official and not official.injuredMonthsLeft:
			skill = (official.stewardship+gov.autonomy/10.0)/50.0 + (0.04 if int(official.get("affinity", 50)) >= 70 else 0.0)
		var cmult := TR.control_output_mult(h)
		var tax = 1+skill*(2 if gov.get("policy") == "tax_focus" else 1)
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
		if t_food_mult > 1.0:
			income.food += (float(income.food) - f_before_terr) * (t_food_mult - 1.0)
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
				var f_before_bldg := float(income.food)
				_produce(s,income,info.produces,level*cmult,tax,info.category == "economy")
				if b.type == "farm" and t_food_mult > 1.0:
					income.food += (float(income.food) - f_before_bldg) * (t_food_mult - 1.0)
				if b.type == "trade_port" and str(h.get("nodeType", "")) == "port":
					income.gold += 10 * level
				building_gold += float(income.gold) - g_before_bldg
	# Reserve raw materials batch by batch, using this month's harvest first.
	var available = add_resources(s.resources.duplicate(),income)
	for k in available: available[k] = roundi(available[k])
	# 二产加工（工业类）：每级占用工人，并消耗工具维护（工坊自身除外）；市场等商业建筑不受此限
	var workers_left := int(s.population.get("civilians", 0))
	for batch in factories:
		var info = batch.info
		var is_industry: bool = info.category == "industry"
		var needs: Dictionary = (info.consumes as Dictionary).duplicate()
		if is_industry and info.type != "workshop":
			needs["tools"] = int(needs.get("tools", 0)) + C.INDUSTRY_TOOL_UPKEEP
		for i in batch.level:
			if is_industry and workers_left < C.INDUSTRY_WORKERS_PER_LEVEL:
				alerts.append(info.name+"人手不足（每级需 %d 名领民），部分或全部停工" % C.INDUSTRY_WORKERS_PER_LEVEL)
				break
			if not has_resources(available,info.consumes):
				alerts.append(info.name+"原料不足，部分或全部停工")
				break
			if not has_resources(available,needs):
				alerts.append(info.name+"缺少工具维护，部分或全部停工")
				break
			if is_industry: workers_left -= C.INDUSTRY_WORKERS_PER_LEVEL
			spend_resources(available,needs)
			add_resources(costs,needs)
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
		if s.get("seenEventIds", []) is Array and (s.seenEventIds as Array).has("flag:apxia_blessing"):
			order += 1
	return {"income":income,"consumption":costs,"populationCap":capacity,"populationGrowth":roundi(growth),
		"orderDelta":order,"defenseByHex":defense,"alchemy":labs,"alerts":alerts,
		"territoryGold":territory_gold,"buildingGold":building_gold,"industryGold":industry_gold,
		"buildingUpkeepGold":building_upkeep_gold}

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
	return maxf(0.45, 1.0 - 0.10 * float(mini(4, pacts)) - 0.04 * float(port_lv))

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
	var port_mult := 1.0 + minf(0.48, float(get_total_trade_port_levels(state)) * 0.08)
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
		var raw := 14.0 * season_mult * race_trade * decree_mult * aleketr_mult * port_mult * eff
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

static func step_stocks_month(state: Dictionary, ledger_data: Dictionary) -> void:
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
			if "兵营" in a or "锻造厂" in a or "靶场" in a or "城墙" in a: built_military = true
			if "农场" in a: built_farm = true
			if "市场" in a or "黑铁交易所" in a or "贸易港" in a: built_trade = true
			if "法师塔" in a or "炼金室" in a: built_magic = true
			if "矿场" in a or "采石场" in a or "工坊" in a: built_infra = true

	var net_food := int((ledger_data.get("net", {}) as Dictionary).get("food", 0))
	var food_short := bool(ledger_data.get("foodShortage", false))
	var net_magic := int((ledger_data.get("net", {}) as Dictionary).get("magicMaterials", 0))

	for sid_var in C.STOCK_ORDER:
		var sid := str(sid_var)
		var def: Dictionary = C.STOCK_DEFS[sid]
		var st: Dictionary = stocks.get(sid, {}) if stocks.get(sid, {}) is Dictionary else {}
		var base_p := int(def.basePrice)
		var cur_p := clampi(int(st.get("price", base_p)), int(def.minPrice), int(def.maxPrice))
		var pct_delta := (float(base_p - cur_p) / float(maxi(1, base_p))) * 12.0
		var reasons: Array[String] = []
		var eligible := true

		match sid:
			"iron_arms":
				if active_wars > 0:
					pct_delta += float(mini(3, active_wars)) * 4.5
					reasons.append("列强战事军械需求")
				if war_declared:
					pct_delta += 9.0
					reasons.append("新开战端")
				if battles_this_turn > 0:
					pct_delta += float(mini(3, battles_this_turn)) * 4.0
					reasons.append("前线交锋消耗")
				if recruited:
					pct_delta += 4.0
					reasons.append("扩军征募")
				if built_military:
					pct_delta += 5.0
					reasons.append("扩建军工")
				if decree == "iron_mobilization":
					pct_delta += 6.0
					reasons.append("黑铁总动员")
				if war_tax and active_wars > 0:
					pct_delta += 3.0
				if peace_made:
					pct_delta -= 8.0
					reasons.append("停战减产")
				if disbanded:
					pct_delta -= 4.0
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
					reasons.append("兴建魔导设施")
				if explored_ruin:
					pct_delta += 6.0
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
					reasons.append("开拓新区块")
				if any_build:
					pct_delta += 4.0
					reasons.append("大兴土木")
				if built_infra:
					pct_delta += 5.0
					reasons.append("矿冶扩产")
				if int(market.get("metal", 100)) >= 115:
					pct_delta += 4.0
					reasons.append("铁锭行情走强")
				elif int(market.get("metal", 100)) <= 80:
					pct_delta -= 5.0
					reasons.append("矿料滞销")
				if demolished:
					pct_delta -= 6.0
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

		pct_delta = clampf(pct_delta, -25.0, 28.0)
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

static func company_profit(state: Dictionary, company: Dictionary) -> int:
	var sec: Dictionary = C.COMPANY_SECTORS.get(str(company.get("sector", "")), {})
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
	var sdef: Dictionary = C.STOCK_DEFS[str(sec.stockId)]
	var stocks: Dictionary = state.get("stocks", {}) if state.get("stocks", {}) is Dictionary else {}
	var sprice := int((stocks.get(str(sec.stockId), {}) as Dictionary).get("price", sdef.basePrice)) if stocks.get(str(sec.stockId), {}) is Dictionary else int(sdef.basePrice)
	var sentiment := clampf(float(sprice) / float(maxi(1, int(sdef.basePrice))), 0.6, 1.6)
	return maxi(0, roundi(float(6 + 5 * levels) * sentiment))

static func company_fair_price(state: Dictionary, company: Dictionary) -> int:
	# 公司公允估值（金）= 创办成本 × 2 + 月利润 × 36；出售 / 回购 p% 股份按估值 × p / 100 计价
	return C.COMPANY_FOUND_COST * 2 + company_profit(state, company) * 36

static func company_player_income(state: Dictionary) -> Dictionary:
	var total := 0
	var items: Array = []
	for c_var in state.get("companies", []):
		if not (c_var is Dictionary):
			continue
		var c: Dictionary = c_var
		var gross := company_profit(state, c)
		var mine := roundi(float(gross) * float(100 - int(c.get("publicPct", 0))) / 100.0)
		total += mine
		items.append({"companyId": str(c.get("id", "")), "name": str(c.get("name", "")), "profit": gross, "gold": mine})
	return {"total": total, "items": items}

static func step_companies_month(state: Dictionary) -> void:
	var stocks: Dictionary = state.get("stocks", {}) if state.get("stocks", {}) is Dictionary else {}
	for c_var in state.get("companies", []):
		if not (c_var is Dictionary):
			continue
		var c: Dictionary = c_var
		var sec: Dictionary = C.COMPANY_SECTORS.get(str(c.get("sector", "")), {})
		var fair := company_fair_price(state, c)
		var cur := maxi(1, int(c.get("price", fair)))
		var next := fair
		if bool(c.get("listed", false)):
			# 上市后股价向公允价回归，并跟随同行业股票当月涨跌
			var sec_chg := int((stocks.get(str(sec.get("stockId", "")), {}) as Dictionary).get("changePct", 0)) if stocks.get(str(sec.get("stockId", "")), {}) is Dictionary else 0
			next = maxi(1, roundi(float(cur) + float(fair - cur) * 0.35 + float(cur) * float(sec_chg) * 0.005))
		var history: Array = (c.get("history", []) as Array).duplicate() if c.get("history", []) is Array else []
		history.append(cur)
		if history.size() > C.STOCK_HISTORY_MONTHS:
			history = history.slice(history.size() - C.STOCK_HISTORY_MONTHS)
		c["history"] = history
		c["prevPrice"] = cur
		c["price"] = next
		c["changePct"] = roundi(float(next - cur) / float(cur) * 100.0)
		c["profit"] = company_profit(state, c)

static func compute_preview_ledger(state: Dictionary) -> Dictionary:
	return ledger(state,calculate_district_bonuses(state))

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
	var terr_g := roundi(float(bonuses.get("territoryGold", 0.0)) * gold_tax_mult)
	var bldg_g := roundi(float(bonuses.get("buildingGold", 0.0)) * gold_tax_mult)
	var ind_g := roundi(float(bonuses.get("industryGold", 0.0)))
	var owned = s.hexes.filter(func(h): return h.ownerId == "player").size()
	var war_tax_g := roundi((float(start) * 0.15 + float(owned) * 4.0) * float(attitude.taxEff)) if war_tax_active else 0
	var div_info := compute_quarterly_dividends(s)
	var div_g := int(div_info.total) if bool(div_info.isQuarterEnd) else 0
	var comp_info := company_player_income(s)
	var comp_g := int(comp_info.total)
	var off_up := 0
	for c in s.roster: off_up += int(c.upkeepGold)
	var cap_info := TR.empire_capacity(s)
	var admin_up := floori(float(int(cap_info.over) * C.ADMIN_GOLD_PER_OVER_HEX) / (2.0 if s.empire.hasPrivyCouncil else 1.0))
	var low_control := TR.count_low_control(s)
	var fl = M.get_force_limit(s)
	var fl_mult = float(fl.upkeepMult)
	var war_upkeep_mult := 0.85 if war_tax_active else 1.0
	var army_up := 0
	for army in s.legions:
		if army.ownerId != "player": continue
		var stats = M.stats(army,s,bonuses.alchemy>0)
		army_up += ceili(float(stats.upkeepGold)*fl_mult*war_upkeep_mult - 1e-9)
		costs.food += ceili(float(stats.upkeepFood)*fl_mult - 1e-9)
		costs.magicMaterials += stats.upkeepMagic
	for sc_var in s.get("scouts", []):
		if sc_var is Dictionary:
			army_up += int((sc_var as Dictionary).get("upkeepGold", C.SCOUT_UPKEEP_GOLD))
	var bldg_up := int(bonuses.get("buildingUpkeepGold", int(costs.gold)))
	var vassal_res: Dictionary = vassal_trib.total
	for k in C.RESOURCE_KEYS:
		income[k] = roundi(income[k]) + int(vassal_res.get(k, 0))
	income["gold"] = terr_g + bldg_g + ind_g + trade_g + trib_g + war_tax_g + div_g + comp_g
	costs["gold"] = bldg_up + off_up + army_up + admin_up
	var net = {}
	for k in C.RESOURCE_KEYS:
		net[k] = income[k]-costs[k]
	var shortage = s.resources.food+net.food < 0
	var deficit = s.resources.gold+net.gold < 0
	var alerts = bonuses.alerts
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
	if shortage: alerts.append("缺粮，人口流失")
	if deficit: alerts.append("国库亏空，军心动摇")
	if s.resources.magicMaterials+net.magicMaterials < 0: alerts.append("魔材短缺，魔法部队士气受损")
	var raw_growth := float(bonuses.populationGrowth) * float(tax_def.growthMult) * (0.85 if war_tax_active else 1.0)
	var growth = mini(roundi(raw_growth),maxi(0,bonuses.populationCap-start))
	if shortage: growth = int(start*0.97)-start
	var gold_breakdown := {
		"income": {"territory": terr_g, "buildings": bldg_g, "industry": ind_g, "tradePacts": trade_g, "tribute": trib_g, "warTax": war_tax_g, "dividends": div_g, "companies": comp_g},
		"expenses": {"buildings": bldg_up, "officers": off_up, "army": army_up, "admin": admin_up},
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
		"capacity":cap_info,
		"lowControlHexes":low_control,
		"vassalResources":vassal_res,
		"goldBreakdown":gold_breakdown,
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


static func preview_auto_trades(s: Dictionary) -> Dictionary:
	var orders_var: Variant = s.get("autoTrades", {})
	var orders: Dictionary = orders_var if orders_var is Dictionary else {}
	var items: Array = []
	var est_gold := 0
	for res_key in C.TRADABLE_RESOURCES:
		var order_var: Variant = orders.get(res_key, null)
		if not (order_var is Dictionary):
			continue
		var order: Dictionary = order_var
		var mode := str(order.get("mode", ""))
		var amt := int(order.get("amount", 0))
		if mode not in ["buy", "sell"] or amt <= 0:
			continue
		var access := get_market_trade_access(s, res_key, mode)
		var q := quote_market_trade(s, res_key, mode, amt)
		var gold := int(q.get("totalGold", 0)) if bool(q.get("ok", false)) else 0
		if bool(access.get("ok", false)):
			est_gold += (-gold if mode == "buy" else gold)
		items.append({
			"resource": res_key,
			"mode": mode,
			"amount": amt,
			"estGold": gold,
			"ok": bool(access.get("ok", false)),
			"reason": str(access.get("reason", "")),
		})
	return {"items": items, "estGoldDelta": est_gold}
