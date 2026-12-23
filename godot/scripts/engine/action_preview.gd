class_name ActionPreview
extends RefCounted

const C = preload("constants.gd")
const H = preload("hex_map.gd")
const E = preload("economy.gd")
const M = preload("military.gd")
const T = preload("turn_engine.gd")
const W = preload("war.gd")

static func _has_active_officer(state: Dictionary, char_id: String) -> bool:
	var c := C.lookup(state.get("roster", []), char_id)
	return not c.is_empty() and int(c.get("injuredMonthsLeft", 0)) == 0

static func _scaled_cost(cost: Dictionary, mult: float) -> Dictionary:
	var out := {}
	for k in cost.keys():
		var v := ceili(float(cost[k]) * mult)
		if v > 0:
			out[k] = v
	return out

static func _apply_cost_clamped(resources: Dictionary, cost: Dictionary) -> void:
	for k in C.RESOURCE_KEYS:
		var v := int(cost.get(k, 0))
		if v > 0:
			resources[k] = maxi(0, int(resources.get(k, 0)) - v)

static func _unit_display_name(state: Dictionary, unit_type: String) -> String:
	return str(C.unit_def(unit_type, str(state.get("race", "human"))).get("name", unit_type))

static func _effective_build_months(state: Dictionary, base_months: int) -> int:
	var season_key := str(state.get("season", "spring"))
	var season_bonus := int((C.SEASON_EFFECTS.get(season_key, {}) as Dictionary).get("buildSpeedBonus", 0))
	var yusang_speed := 1 if _has_active_officer(state, "egg_char_yusang") else 0
	var speed_per_month := 1 + season_bonus + yusang_speed
	return maxi(1, ceili(float(base_months) / float(maxi(1, speed_per_month))))

static func preview_building(
	state: Dictionary,
	district_id: String,
	building_type: String,
	mode: String = "build",
	building_id: String = ""
) -> Dictionary:
	var bdef: Dictionary = C.BUILDING_DEFS.get(building_type, {})
	var base_months := int(bdef.get("months", 1))
	var power: int = T.construction_power(state).current
	var empty_preview := {
		"netDelta": C.empty_resources(), "popGrowthDelta": 0, "popCapDelta": 0,
		"orderDelta": 0, "defenseDelta": 0, "months": base_months, "risks": [],
		"powerCost": 0, "powerAfter": power,
	}
	if bdef.is_empty(): return empty_preview

	var base_bonuses: Dictionary = E.calculate_district_bonuses(state)
	var base_ledger: Dictionary = E.ledger(state, base_bonuses)
	var sim := state.duplicate(true)
	var dist := C.lookup(sim.get("districts", []), district_id)
	if dist.is_empty(): return empty_preview

	var cost := {}
	var power_cost := T.construction_cost(building_type)
	if mode == "upgrade":
		var bldg := C.lookup(dist.get("buildings", []), building_id)
		if bldg.is_empty(): return empty_preview
		var next_lv := mini(3, int(bldg.get("level", 1)) + 1)
		power_cost = T.construction_cost(building_type, next_lv)
		var mult := float(bdef.get("upgradeMult2", 1.5)) if next_lv == 2 else float(bdef.get("upgradeMult3", 2.0))
		cost = _scaled_cost(bdef.get("cost", {}), mult)
		base_months = int(bdef.get("months", 1)) + next_lv - 2
		bldg["level"] = next_lv
		bldg["activeLevel"] = next_lv
		bldg["monthsLeft"] = 0
	else:
		cost = _scaled_cost(bdef.get("cost", {}), 1.0)
		var b_arr: Array = dist.get("buildings", [])
		b_arr.append({"id": "__preview__", "type": building_type, "level": 1, "activeLevel": 1, "monthsLeft": 0})

	var affordable_now := power >= power_cost and E.has_resources(sim.get("resources", {}), cost)
	_apply_cost_clamped(sim["resources"], cost)

	var sim_bonuses: Dictionary = E.calculate_district_bonuses(sim)
	var sim_ledger: Dictionary = E.ledger(sim, sim_bonuses)

	var net_delta := {}
	for k in C.RESOURCE_KEYS:
		net_delta[k] = int(sim_ledger.net.get(k, 0)) - int(base_ledger.net.get(k, 0))

	var hex_id := str(dist.get("hexId", ""))
	var def_before := int(base_bonuses.defenseByHex.get(hex_id, 0))
	var def_after := int(sim_bonuses.defenseByHex.get(hex_id, 0))

	var risks: Array[String] = []
	var base_alerts: Array = base_ledger.get("alerts", [])
	for al_var in sim_ledger.get("alerts", []):
		var al := str(al_var)
		if not base_alerts.has(al) and not risks.has(al):
			risks.append(al)

	var consumes: Dictionary = bdef.get("consumes", {}) if bdef.get("consumes", null) is Dictionary else {}
	for rk_var in consumes.keys():
		var rk := str(rk_var)
		if int(consumes[rk]) > 0 and int(sim_ledger.net.get(rk, 0)) < 0:
			var r_label := _resource_short(rk)
			risks.append("原料消耗将使%s月净值为负（%d/月）" % [r_label, int(sim_ledger.net.get(rk, 0))])

	if int(base_ledger.net.get("gold", 0)) >= 0 and int(sim_ledger.net.get("gold", 0)) < 0:
		risks.append("维护费用将使月金币净值转为负值（%d/月）" % int(sim_ledger.net.get("gold", 0)))

	if affordable_now and int(sim.resources.get("gold", 0)) < 30 and int(cost.get("gold", 0)) > 0:
		risks.append("建成后国库余金偏低（余 %d 金）" % int(sim.resources.get("gold", 0)))

	return {
		"afterCost": sim.resources,
		"powerCost": power_cost,
		"powerAfter": maxi(0, power - power_cost),
		"netDelta": net_delta,
		"popGrowthDelta": int(sim_ledger.get("populationGrowth", 0)) - int(base_ledger.get("populationGrowth", 0)),
		"popCapDelta": int(sim_ledger.get("populationCap", 0)) - int(base_ledger.get("populationCap", 0)),
		"orderDelta": int(sim_ledger.get("orderDelta", 0)) - int(base_ledger.get("orderDelta", 0)),
		"defenseDelta": def_after - def_before,
		"months": _effective_build_months(state, base_months),
		"risks": risks,
	}

static func preview_recruit(state: Dictionary, legion_id: String, unit_type: String, count: int) -> Dictionary:
	var udef: Dictionary = C.unit_def(unit_type, str(state.get("race", "human")))
	if udef.is_empty() or count <= 0:
		return {"attackDelta": 0, "defenseDelta": 0, "mobilityBefore": 0, "mobilityAfter": 0, "mobilityDelta": 0, "upkeepGoldDelta": 0, "upkeepFoodDelta": 0, "upkeepMagicDelta": 0, "netGoldAfter": 0, "netFoodAfter": 0, "netMagicAfter": 0, "risks": []}

	var base_bonuses: Dictionary = E.calculate_district_bonuses(state)
	var base_ledger: Dictionary = E.ledger(state, base_bonuses)
	var base_legion: Dictionary = C.lookup(state.get("legions", []), legion_id)
	if base_legion.is_empty():
		return {"attackDelta": 0, "defenseDelta": 0, "mobilityBefore": 0, "mobilityAfter": 0, "mobilityDelta": 0, "upkeepGoldDelta": 0, "upkeepFoodDelta": 0, "upkeepMagicDelta": 0, "netGoldAfter": int(base_ledger.net.get("gold", 0)), "netFoodAfter": int(base_ledger.net.get("food", 0)), "netMagicAfter": int(base_ledger.net.get("magicMaterials", 0)), "risks": []}

	var alchemy := int(base_bonuses.get("alchemy", 0)) > 0
	var before_stats: Dictionary = M.stats(base_legion, state, alchemy)

	var sim := state.duplicate(true)
	var sim_legion: Dictionary = C.lookup(sim.get("legions", []), legion_id)
	var cost := _scaled_cost(udef.get("recruitCost", {}), float(count))
	_apply_cost_clamped(sim["resources"], cost)
	sim_legion["units"][unit_type] = int(sim_legion["units"].get(unit_type, 0)) + count
	sim["population"]["civilians"] = maxi(0, int(sim["population"].get("civilians", 0)) - count)
	var after_stats: Dictionary = M.stats(sim_legion, sim, alchemy)
	for i in range(sim["legions"].size()):
		if str(sim["legions"][i].get("id", "")) == legion_id:
			sim["legions"][i] = after_stats
			break

	var sim_bonuses: Dictionary = E.calculate_district_bonuses(sim)
	var sim_ledger: Dictionary = E.ledger(sim, sim_bonuses)
	var mob_before := int(before_stats.get("mobility", 0))
	var mob_after := int(after_stats.get("mobility", 0))
	var mob_delta := (mob_after - mob_before) if int(before_stats.get("size", 0)) > 0 else 0
	var fl_after: Dictionary = M.get_force_limit(sim)
	var fl_current := int(fl_after.get("current", 0))
	var fl_soft := int(fl_after.get("softCap", 80))
	var fl_hard := int(fl_after.get("hardCap", 100))
	var over_soft := fl_current > fl_soft
	var exceeds_hard := fl_current > fl_hard
	var over_mult := float(fl_after.get("upkeepMult", 1.0))
	var over_order := int(fl_after.get("orderPenalty", 0))

	var risks: Array[String] = []
	var issue := M.unit_limit_issue(state, udef, count)
	if not issue.is_empty(): risks.append(issue)
	for i in sim_bonuses.lines.size():
		var line: Dictionary = sim_bonuses.lines[i]
		if line.running < base_bonuses.lines[i].running:
			risks.append("征募后%s因%s减产或停工" % [line.name, line.reason])
	if exceeds_hard:
		risks.append("将超过全军最大动员极限（%d/%d），无法继续征兵" % [fl_current, fl_hard])
	elif over_soft:
		risks.append("将超出全军软上限（%d/%d），军费升至 ×%.2f、治安 -%d/月" % [fl_current, fl_soft, over_mult, over_order])
	if int(before_stats.get("size", 0)) > 0 and mob_after < mob_before:
		risks.append("编入慢速兵种，军团机动将由 %d 降至 %d" % [mob_before, mob_after])
	if str(state.get("race", "")) != "undead":
		if bool(sim_ledger.get("foodShortage", false)):
			risks.append("征募后下月将出现缺粮（粮食净值 %d）" % int(sim_ledger.net.get("food", 0)))
		elif int(base_ledger.net.get("food", 0)) >= 0 and int(sim_ledger.net.get("food", 0)) < 0:
			risks.append("军粮维护将使月粮食净值转为负值（%d/月）" % int(sim_ledger.net.get("food", 0)))
	if int(sim.resources.get("gold", 0)) + int(sim_ledger.net.get("gold", 0)) < 0:
		risks.append("征募后下月国库将出现亏空")
	elif int(base_ledger.net.get("gold", 0)) >= 0 and int(sim_ledger.net.get("gold", 0)) < 0:
		risks.append("军饷维护将使月金币净值转为负值（%d/月）" % int(sim_ledger.net.get("gold", 0)))
	if int(after_stats.get("upkeepMagic", 0)) > int(before_stats.get("upkeepMagic", 0)) and int(sim.resources.get("magicMaterials", 0)) + int(sim_ledger.net.get("magicMaterials", 0)) < 0:
		risks.append("魔材储量不足以支撑魔法部队维护")
	if int(sim["population"].get("civilians", 0)) < 20:
		risks.append("征后剩余平民不足 20 人，将压低后续产出与征兵空间")

	return {
		"attackDelta": int(after_stats.get("attack", 0)) - int(before_stats.get("attack", 0)),
		"defenseDelta": int(after_stats.get("defense", 0)) - int(before_stats.get("defense", 0)),
		"mobilityBefore": mob_before,
		"mobilityAfter": mob_after,
		"mobilityDelta": mob_delta,
		"upkeepGoldDelta": int(after_stats.get("upkeepGold", 0)) - int(before_stats.get("upkeepGold", 0)),
		"upkeepFoodDelta": int(after_stats.get("upkeepFood", 0)) - int(before_stats.get("upkeepFood", 0)),
		"upkeepMagicDelta": int(after_stats.get("upkeepMagic", 0)) - int(before_stats.get("upkeepMagic", 0)),
		"netGoldAfter": int(sim_ledger.net.get("gold", 0)),
		"netFoodAfter": int(sim_ledger.net.get("food", 0)),
		"netMagicAfter": int(sim_ledger.net.get("magicMaterials", 0)),
		"forceCurrentAfter": fl_current,
		"forceSoftCap": fl_soft,
		"forceHardCap": fl_hard,
		"overSoftCap": over_soft,
		"exceedsHardCap": exceeds_hard,
		"risks": risks,
	}

static func _note_gun_screen(units: Dictionary, race: String, army: Dictionary, mod_notes: Array[String], risks: Array[String]) -> void:
	var pct := M._screen_pct(M.gun_screen_summary(units, race), army, 0.7)
	if pct <= -1:
		mod_notes.append("火炮缺掩护 %d%%" % pct)
		risks.append("火炮缺少步兵掩护（战力 %d%%），每门炮宜配两名步兵、重装兵或魔像" % pct)

static func _simulate_combat_chain(state: Dictionary, legion: Dictionary, target_hex: Dictionary, defenders: Array, att_roll: float, def_roll: float) -> Dictionary:
	var bonuses: Dictionary = E.calculate_district_bonuses(state)
	var alchemy := int(bonuses.get("alchemy", 0)) > 0
	var sim_army: Dictionary = M.stats(legion, state, alchemy)
	sim_army["race"] = str(state.get("race", "human"))
	sim_army["militiaOrgPct"] = M.Tech.bonus(state, "militiaOrgPct")
	var origin_hex := C.lookup(state.get("hexes", []), str(legion.get("hexId", "")))
	if bool(legion.get("isEmbarked", false)) and str(origin_hex.get("terrain", "")) == "ocean":
		sim_army["amphibious"] = true
	var start_size := int(sim_army.get("size", 0))
	var local := int(bonuses.defenseByHex.get(target_hex.id, 0)) if str(target_hex.get("ownerId", "")) == "player" else 0
	var bonus := local + (60 if str(target_hex.get("nodeType", "")) == "fortress" else 0)
	var garrison := int(target_hex.get("garrisonPower", 0))
	var won := true
	var first_att_power := 0.0
	var first_def_power := 0.0
	var first := true
	var org_loss := 0

	for enemy_var in defenders:
		var defense := {}
		if enemy_var != null:
			var enemy: Dictionary = enemy_var
			defense = enemy.duplicate(true)
			defense["leadership"] = M.leadership(enemy, state)
			defense["season"] = state.get("season", "spring")
			var def_fac := C.lookup(state.get("factions", []), str(enemy.get("ownerId", "")))
			defense["race"] = str(def_fac.get("race", "")) if not def_fac.is_empty() else ""
			if str(enemy.get("ownerId", "")) == "player" and int(sim_army.units.get("mage", 0)) > 0 and state.get("empire", {}).get("activeDecree") == "arcane_inquisition":
				defense["ward"] = 1.2
		var toggle := {"idx": 0}
		var roll_fn := func() -> float:
			var val := att_roll if toggle["idx"] == 0 else def_roll
			toggle["idx"] += 1
			return val
		var battle := M.resolve_combat(sim_army, defense, str(target_hex.get("terrain", "plains")), bonus + garrison, roll_fn)
		if first:
			first_att_power = float(battle.get("attackPower", 0.0))
			first_def_power = float(battle.get("defensePower", 0.0))
			first = false
		M.apply_losses(sim_army, battle.attackerLosses, battle.attackerMoraleDelta, battle.attackerOrgLoss)
		org_loss += int(battle.attackerOrgLoss)
		sim_army = M.stats(sim_army, state, alchemy)
		garrison = 0
		if not bool(battle.get("won", false)):
			won = false
			break

	var loss_total := maxi(0, start_size - int(sim_army.get("size", 0)))
	return {
		"won": won,
		"lossTotal": loss_total,
		"wipeout": start_size > 0 and int(sim_army.get("size", 0)) <= 0,
		"attackPower": roundi(first_att_power),
		"defensePower": roundi(first_def_power),
		"orgLoss": org_loss,
	}

static func preview_combat(state: Dictionary, legion_id: String, target_hex_id: String) -> Dictionary:
	var legion := C.lookup(state.get("legions", []), legion_id)
	var target_hex := C.lookup(state.get("hexes", []), target_hex_id)
	if legion.is_empty() or target_hex.is_empty() or str(target_hex.get("ownerId")).begins_with("caravan-"):
		return {}

	var owner_id = target_hex.get("ownerId", null)
	var vision: Dictionary = H.compute_player_vision(state)
	var vis_state := H.get_hex_visibility(target_hex, vision)
	var enemy_faction := C.lookup(state.get("factions", []), W.controller_of(target_hex))
	var needs_war := not enemy_faction.is_empty() and not W.at_war(state, "player", str(enemy_faction.get("id", "")))
	var defenders: Array = state.get("legions", []).filter(func(l): return str(l.get("hexId", "")) == target_hex_id and str(l.get("ownerId", "")) != "player" and int(l.get("size", 0)) > 0)
	var garrison := int(target_hex.get("garrisonPower", 0))
	if defenders.is_empty() and garrison > 0:
		defenders = [null]

	var is_own_safe := str(owner_id) == "player" and defenders.is_empty()
	var fog_obscured := vis_state != "visible" and not is_own_safe

	var gains: Array[String] = []
	if str(owner_id) != "player":
		if vis_state == "unexplored":
			gains.append("揭开未知区域战争迷雾")
		else:
			var ntype := str(target_hex.get("nodeType", "none"))
			var ninfo: Dictionary = C.NODE_YIELDS.get(ntype, {})
			var nyields: Dictionary = ninfo.get("yields", {})
			for rk in C.RESOURCE_KEYS:
				var yv := int(nyields.get(rk, 0))
				if yv > 0:
					gains.append("+%d %s/月" % [yv, _resource_short(rk)])
			if ntype == "ancient_ruin" and not bool(target_hex.get("ruinExplored", false)):
				gains.append("探索遗迹 +1遗物 · +6魔晶原石")
		if str(owner_id) == "raiders":
			gains.append("清剿游匪赏金 +25 金 · 声望 +2")
		else:
			gains.append("声望 +%d" % (3 if not enemy_faction.is_empty() else 1))
	else:
		if str(target_hex.get("nodeType", "")) == "ancient_ruin" and not bool(target_hex.get("ruinExplored", false)):
			gains.append("探索遗迹 +1遗物 · +6魔晶原石")

	var risks: Array[String] = []
	if needs_war:
		risks.append("须先对「%s」制造宣称并经外交博弈开战" % str(enemy_faction.get("name", "")))
	if str(state.get("season", "")) == "winter":
		risks.append("严冬季节：军团机动 -1 且补给消耗 +35%")
	if int(legion.get("morale", 80)) < 60:
		risks.append("当前军团士气偏低（%d%%），将削弱有效攻击" % int(legion.get("morale", 80)))

	if fog_obscured:
		if bool(legion.get("forcedMarch", false)):
			risks.append("正处于急行军状态，踏入迷雾将遭遇重创伏击（攻方有效战力 -30%）")
		else:
			risks.append("目标处于战争迷雾或隐蔽地形，敌军兵力不明，直接进攻将遭遇伏击（攻方攻击 -15%）；可先派斥候、骠骑兵或靠近破雾")
		return {
			"kind": "fog",
			"visibility": vis_state,
			"fogObscured": true,
			"ambushRisk": true,
			"needsWarDeclaration": needs_war,
			"enemyFactionName": str(enemy_faction.get("name", "")) if not enemy_faction.is_empty() else "",
			"expectedAttackPower": int(legion.get("attack", 0)),
			"expectedDefensePower": 0,
			"lossMin": 0,
			"lossExpected": 0,
			"lossMax": 0,
			"wipeoutRisk": false,
			"winLabel": "敌情不明（迷雾伏击风险）",
			"riskLevel": "high",
			"attackerCounterPct": 0,
			"defenderCounterPct": 0,
			"modNotes": [],
			"counterNotes": [],
			"gains": gains,
			"risks": risks,
		}

	var mod_notes: Array[String] = []
	var origin_hex_p := C.lookup(state.get("hexes", []), str(legion.get("hexId", "")))
	if bool(legion.get("isEmbarked", false)) and str(origin_hex_p.get("terrain", "")) == "ocean" and not defenders.is_empty():
		mod_notes.append("抢滩登陆 -10%")
	var terrain := str(target_hex.get("terrain", "plains"))
	var terrain_bonus := int(M.TERRAIN.get(terrain, 0))
	if terrain_bonus > 0:
		mod_notes.append("地形防御 +%d" % terrain_bonus)
	if str(target_hex.get("nodeType", "")) == "fortress":
		mod_notes.append("要塞工事 +60")
	if garrison > 0:
		mod_notes.append("地块守备 +%d" % garrison)

	var att_counter_pct := 0
	var def_counter_pct := 0
	var counter_notes: Array[String] = []
	var terrain_label := _terrain_label(terrain)
	var att_units: Dictionary = legion.get("units", {})
	var att_t := M.terrain_unit_summary(att_units, terrain)
	var att_t_pct := int(att_t.get("pct", 0))
	if att_t_pct > 0:
		var t_units := _format_terrain_units(state, att_t.get("bonuses", []))
		counter_notes.append("我方地形优势 +%d%%%s" % [att_t_pct, ("（%s）" % t_units) if not t_units.is_empty() else ""])
	elif att_t_pct < 0:
		var t_units := _format_terrain_units(state, att_t.get("penalties", []))
		counter_notes.append("地形不利 %d%%%s" % [att_t_pct, ("（%s）" % t_units) if not t_units.is_empty() else ""])
		risks.append("当前编成在%s地形受阻（%d%%），建议换兵或避战" % [terrain_label, att_t_pct])
	var att_rt_pct := roundi((M.race_terrain_mult(str(state.get("race", "human")), terrain) - 1.0) * 100.0)
	if att_rt_pct > 0:
		counter_notes.append("我方种族地形 +%d%%" % att_rt_pct)
	elif att_rt_pct < 0:
		counter_notes.append("种族地形不利 %d%%" % att_rt_pct)
	var att_syn := M.combined_arms_summary(att_units)
	if int(att_syn.get("pct", 0)) > 0:
		mod_notes.append("多兵种协同 +%d%%（%d 兵种）" % [int(att_syn.get("pct", 0)), int(att_syn.get("activeTypes", 0))])
	_note_gun_screen(att_units, str(state.get("race", "human")), legion, mod_notes, risks)
	var att_org := int(legion.get("organization", 100))
	var att_org_pct := roundi((M.org_combat_mult(att_org) - 1.0) * 100.0)
	if att_org_pct < 0:
		mod_notes.append("组织度 %d%%（战力 %d%%）" % [att_org, att_org_pct])
		risks.append("军团组织度偏低（%d%%），有效战力折损 %d%%" % [att_org, absi(att_org_pct)])
	if not defenders.is_empty() and defenders[0] != null:
		var lead_def: Dictionary = defenders[0]
		var lead_def_race := str(C.lookup(state.get("factions", []), str(lead_def.get("ownerId", ""))).get("race", ""))
		var cs := M.counter_summary(att_units, lead_def.get("units", {}), str(state.get("race", "human")), lead_def_race)
		att_counter_pct = roundi((float(cs.get("attackerMult", 1.0)) - 1.0) * 100.0)
		def_counter_pct = roundi((float(cs.get("defenderMult", 1.0)) - 1.0) * 100.0)
		if att_counter_pct >= 1:
			var pairs_txt := _format_pairs(state, cs.attackerPairs)
			counter_notes.append("我方克制 +%d%%%s" % [att_counter_pct, ("（%s）" % pairs_txt) if not pairs_txt.is_empty() else ""])
		elif att_counter_pct <= -1:
			var pairs_txt := _format_pairs(state, cs.defenderPairs)
			counter_notes.append("我方被克 %d%%%s" % [att_counter_pct, ("（%s）" % pairs_txt) if not pairs_txt.is_empty() else ""])
			risks.append("我方兵种被敌方压制（%d%%）" % att_counter_pct)
		if def_counter_pct >= 1:
			var pairs_txt := _format_pairs(state, cs.defenderPairs)
			counter_notes.append("敌方克制 +%d%%%s" % [def_counter_pct, ("（%s）" % pairs_txt) if not pairs_txt.is_empty() else ""])
			if att_counter_pct > -1:
				risks.append("敌方兵种对我方存在克制（+%d%%）" % def_counter_pct)
		var def_t := M.terrain_unit_summary(lead_def.get("units", {}), terrain)
		var def_t_pct := int(def_t.get("pct", 0))
		if def_t_pct > 0:
			counter_notes.append("敌方地形优势 +%d%%" % def_t_pct)
			risks.append("敌军在%s地形享有兵种优势（+%d%%）" % [terrain_label, def_t_pct])
		elif def_t_pct < 0:
			counter_notes.append("敌方地形受阻 %d%%" % def_t_pct)
		var def_fac := C.lookup(state.get("factions", []), str(lead_def.get("ownerId", "")))
		var def_rt_pct := roundi((M.race_terrain_mult(str(def_fac.get("race", "")), terrain) - 1.0) * 100.0)
		if def_rt_pct > 0:
			counter_notes.append("敌方种族地形 +%d%%" % def_rt_pct)
		elif def_rt_pct < 0:
			counter_notes.append("敌方种族地形不利 %d%%" % def_rt_pct)
		if bool(lead_def.get("forcedMarch", false)):
			counter_notes.append("敌方急行军 -20%")
		if defenders.size() > 1:
			risks.append("目标格驻有 %d 支敌军，将连续交锋" % defenders.size())

	if defenders.is_empty():
		var is_own := str(owner_id) == "player" or owner_id == null
		return {
			"kind": "move" if is_own else "occupation",
			"visibility": vis_state,
			"fogObscured": false,
			"ambushRisk": false,
			"needsWarDeclaration": needs_war,
			"enemyFactionName": str(enemy_faction.get("name", "")) if not enemy_faction.is_empty() else "",
			"expectedAttackPower": int(legion.get("attack", 0)),
			"expectedDefensePower": 0,
			"lossMin": 0,
			"lossExpected": 0,
			"lossMax": 0,
			"wipeoutRisk": false,
			"winLabel": ("安全调防" if str(owner_id) == "player" else "进驻无主之地（可建哨站）") if is_own else "无抵抗占领",
			"riskLevel": "safe",
			"attackerCounterPct": 0,
			"defenderCounterPct": 0,
			"modNotes": mod_notes,
			"counterNotes": counter_notes,
			"gains": gains,
			"risks": risks,
		}

	var best := _simulate_combat_chain(state, legion, target_hex, defenders, 1.0, 0.0)
	var mid := _simulate_combat_chain(state, legion, target_hex, defenders, 0.5, 0.5)
	var worst := _simulate_combat_chain(state, legion, target_hex, defenders, 0.0, 1.0)

	mod_notes.append("预计组织度 -%d%%" % int(mid.orgLoss))
	var loss_min := mini(best.lossTotal, mini(mid.lossTotal, worst.lossTotal))
	var loss_max := maxi(best.lossTotal, maxi(mid.lossTotal, worst.lossTotal))
	var wipeout := bool(worst.wipeout)
	if wipeout:
		risks.append("极端不利波动下存在全军覆没风险")

	var win_label := "必胜"
	var risk_level := "low"
	if bool(best.won) and bool(mid.won) and bool(worst.won):
		win_label = "稳操胜券" if loss_max <= maxi(5, int(legion.get("size", 0)) / 10) else "胜算极大"
		risk_level = "low"
	elif bool(mid.won):
		win_label = "胜算占优（有波动）"
		risk_level = "medium"
	elif bool(best.won):
		win_label = "胜负难料（偏劣）"
		risk_level = "high"
	else:
		win_label = "难以取胜（高危）"
		risk_level = "extreme"

	return {
		"kind": "battle",
		"visibility": vis_state,
		"fogObscured": false,
		"ambushRisk": false,
		"needsWarDeclaration": needs_war,
		"enemyFactionName": str(enemy_faction.get("name", "")) if not enemy_faction.is_empty() else "",
		"expectedAttackPower": int(mid.attackPower),
		"expectedDefensePower": int(mid.defensePower),
		"lossMin": loss_min,
		"lossExpected": int(mid.lossExpected) if mid.has("lossExpected") else int(mid.lossTotal),
		"lossMax": loss_max,
		"wipeoutRisk": wipeout,
		"winLabel": win_label,
		"riskLevel": risk_level,
		"attackerCounterPct": att_counter_pct,
		"defenderCounterPct": def_counter_pct,
		"modNotes": mod_notes,
		"counterNotes": counter_notes,
		"gains": gains,
		"risks": risks,
	}

static func _simulate_joint_chain(state: Dictionary, att_base: Dictionary, target_hex: Dictionary, defenders: Array, att_roll: float, def_roll: float) -> Dictionary:
	var sim_army: Dictionary = att_base.duplicate(true)
	var start_size := int(sim_army.get("size", 0))
	var bonuses: Dictionary = E.calculate_district_bonuses(state)
	var local := int(bonuses.defenseByHex.get(target_hex.id, 0)) if str(target_hex.get("ownerId", "")) == "player" else 0
	var bonus := local + (60 if str(target_hex.get("nodeType", "")) == "fortress" else 0)
	var garrison := int(target_hex.get("garrisonPower", 0))
	var won := true
	var first_att_power := 0.0
	var first_def_power := 0.0
	var first := true
	var org_loss := 0
	for enemy_var in defenders:
		var defense := {}
		if enemy_var != null:
			var enemy: Dictionary = enemy_var
			defense = enemy.duplicate(true)
			defense["leadership"] = M.leadership(enemy, state)
			defense["season"] = state.get("season", "spring")
			var def_fac := C.lookup(state.get("factions", []), str(enemy.get("ownerId", "")))
			defense["race"] = str(def_fac.get("race", "")) if not def_fac.is_empty() else ""
		var toggle := {"idx": 0}
		var roll_fn := func() -> float:
			var val := att_roll if toggle["idx"] == 0 else def_roll
			toggle["idx"] += 1
			return val
		var battle := M.resolve_combat(sim_army, defense, str(target_hex.get("terrain", "plains")), bonus + garrison, roll_fn)
		if first:
			first_att_power = float(battle.get("attackPower", 0.0))
			first_def_power = float(battle.get("defensePower", 0.0))
			first = false
		M.apply_losses(sim_army, battle.attackerLosses, battle.attackerMoraleDelta, battle.attackerOrgLoss)
		org_loss += int(battle.attackerOrgLoss)
		garrison = 0
		if not bool(battle.get("won", false)):
			won = false
			break
	var loss_total := maxi(0, start_size - int(sim_army.get("size", 0)))
	return {
		"won": won,
		"lossTotal": loss_total,
		"wipeout": start_size > 0 and int(sim_army.get("size", 0)) <= 0,
		"attackPower": roundi(first_att_power),
		"defensePower": roundi(first_def_power),
		"orgLoss": org_loss,
	}

static func preview_joint_combat(state: Dictionary, legion_ids: Array, target_hex_id: String) -> Dictionary:
	var target_hex := C.lookup(state.get("hexes", []), target_hex_id)
	if target_hex.is_empty() or str(target_hex.get("ownerId")).begins_with("caravan-") or str(target_hex.get("terrain", "")) == "ocean":
		return {}
	var seen := {}
	var attackers: Array = []
	var names: Array[String] = []
	for lid_var in legion_ids:
		var lid := str(lid_var)
		if seen.has(lid):
			continue
		seen[lid] = true
		var l := C.lookup(state.get("legions", []), lid)
		if l.is_empty() or str(l.get("ownerId", "")) != "player":
			continue
		if int(l.get("size", 0)) <= 0 or int(l.get("movesLeft", 0)) <= 0:
			continue
		var lh := C.lookup(state.get("hexes", []), str(l.get("hexId", "")))
		if lh.is_empty() or H.hex_distance(lh, target_hex) != 1:
			continue
		attackers.append(l)
		names.append(str(l.get("name", lid)))
		if attackers.size() >= C.JOINT_ATTACK_MAX_LEGIONS:
			break
	if attackers.size() < 2:
		return {}
	var bonuses: Dictionary = E.calculate_district_bonuses(state)
	var alchemy := int(bonuses.get("alchemy", 0)) > 0
	var joint := M.build_joint_attacker(attackers, state, alchemy, target_hex)
	var flank_dirs := int(joint.get("flankDirs", 1))
	var flank_pct := roundi(float(joint.get("flankBonus", 0.0)) * 100.0)
	var owner_id = target_hex.get("ownerId", null)
	var vision: Dictionary = H.compute_player_vision(state)
	var vis_state := H.get_hex_visibility(target_hex, vision)
	var enemy_faction := C.lookup(state.get("factions", []), W.controller_of(target_hex))
	var needs_war := not enemy_faction.is_empty() and not W.at_war(state, "player", str(enemy_faction.get("id", "")))
	var defenders: Array = state.get("legions", []).filter(func(l): return str(l.get("hexId", "")) == target_hex_id and str(l.get("ownerId", "")) != "player" and int(l.get("size", 0)) > 0)
	var garrison := int(target_hex.get("garrisonPower", 0))
	if defenders.is_empty() and garrison > 0:
		defenders = [null]
	var risks: Array[String] = []
	if needs_war:
		risks.append("须先对「%s」制造宣称并经外交博弈开战" % str(enemy_faction.get("name", "")))
	if vis_state != "visible" and not (str(owner_id) == "player" and defenders.is_empty()):
		risks.append("目标处于迷雾中，联合总攻仍将遭遇伏击（攻方攻击 -15%）")
		return {
			"kind": "fog",
			"isJoint": true,
			"flankDirs": flank_dirs,
			"flankBonusPct": flank_pct,
			"participatingNames": names,
			"needsWarDeclaration": needs_war,
			"winLabel": "联军敌情不明（迷雾伏击）",
			"riskLevel": "high",
			"modNotes": ["%d 支联军合击" % attackers.size()],
			"counterNotes": [],
			"gains": [],
			"risks": risks,
		}
	var mod_notes: Array[String] = []
	if flank_pct > 0:
		mod_notes.append("%d路联军夹击 +%d%%" % [flank_dirs, flank_pct])
	else:
		mod_notes.append("%d支联军合击" % attackers.size())
	if bool(joint.get("amphibious", false)) and not defenders.is_empty():
		mod_notes.append("抢滩登陆 -10%")
	var terrain := str(target_hex.get("terrain", "plains"))
	var terrain_bonus := int(M.TERRAIN.get(terrain, 0))
	if terrain_bonus > 0:
		mod_notes.append("地形防御 +%d" % terrain_bonus)
	if str(target_hex.get("nodeType", "")) == "fortress":
		mod_notes.append("要塞工事 +60")
	if garrison > 0:
		mod_notes.append("地块守备 +%d" % garrison)
	var att_syn := M.combined_arms_summary(joint.get("units", {}))
	if int(att_syn.get("pct", 0)) > 0:
		mod_notes.append("联军兵种协同 +%d%%" % int(att_syn.get("pct", 0)))
	_note_gun_screen(joint.get("units", {}), str(state.get("race", "human")), joint, mod_notes, risks)
	if defenders.is_empty():
		return {
			"kind": "occupation",
			"isJoint": true,
			"flankDirs": flank_dirs,
			"flankBonusPct": flank_pct,
			"participatingNames": names,
			"needsWarDeclaration": needs_war,
			"expectedAttackPower": int(joint.get("attack", 0)),
			"expectedDefensePower": 0,
			"lossMin": 0,
			"lossExpected": 0,
			"lossMax": 0,
			"wipeoutRisk": false,
			"winLabel": "联军无抵抗占领",
			"riskLevel": "safe",
			"modNotes": mod_notes,
			"counterNotes": [],
			"gains": [],
			"risks": risks,
		}
	var best := _simulate_joint_chain(state, joint, target_hex, defenders, 1.0, 0.0)
	var mid := _simulate_joint_chain(state, joint, target_hex, defenders, 0.5, 0.5)
	var worst := _simulate_joint_chain(state, joint, target_hex, defenders, 0.0, 1.0)
	mod_notes.append("预计组织度 -%d%%" % int(mid.orgLoss))
	var loss_min := mini(best.lossTotal, mini(mid.lossTotal, worst.lossTotal))
	var loss_max := maxi(best.lossTotal, maxi(mid.lossTotal, worst.lossTotal))
	var wipeout := bool(worst.wipeout)
	if wipeout:
		risks.append("极端不利波动下存在全军覆没风险")
	var win_label := "胜算极大" if (bool(best.won) and bool(mid.won) and bool(worst.won)) else ("胜算占优（有波动）" if bool(mid.won) else ("胜负难料（偏劣）" if bool(best.won) else "难以取胜（高危）"))
	var risk_level := "low" if (bool(best.won) and bool(mid.won) and bool(worst.won)) else ("medium" if bool(mid.won) else ("high" if bool(best.won) else "extreme"))
	return {
		"kind": "battle",
		"isJoint": true,
		"flankDirs": flank_dirs,
		"flankBonusPct": flank_pct,
		"participatingNames": names,
		"needsWarDeclaration": needs_war,
		"expectedAttackPower": int(mid.attackPower),
		"expectedDefensePower": int(mid.defensePower),
		"lossMin": loss_min,
		"lossExpected": int(mid.lossTotal),
		"lossMax": loss_max,
		"wipeoutRisk": wipeout,
		"winLabel": win_label,
		"riskLevel": risk_level,
		"modNotes": mod_notes,
		"counterNotes": [],
		"gains": [],
		"risks": risks,
	}

static func is_ready_legion(legion: Dictionary) -> bool:
	return legion.get("ownerId") == "player" and int(legion.get("size", 0)) > 0 \
		and legion.get("march", []).is_empty() and not legion.get("marchTargetHexId") \
		and H.legion_total_moves_left(legion) > 0

static func collect_end_month_reminders(state: Dictionary) -> Array:
	var out: Array = []
	var ledger: Dictionary = state.get("previewLedger", {})
	var resources: Dictionary = state.get("resources", {})
	var is_undead := str(state.get("race", "")) == "undead"

	# 1. danger 级风险
	if not is_undead and bool(ledger.get("foodShortage", false)):
		out.append({
			"id": "food_shortage",
			"severity": "danger",
			"title": "下月将出现缺粮危机",
			"detail": "预计下月粮食净值 %d，可能导致人口流失与军团士气下降。" % int(ledger.get("net", {}).get("food", 0)),
			"tab": "territory",
		})
	var net_gold := int(ledger.get("net", {}).get("gold", 0))
	if int(resources.get("gold", 0)) + net_gold < 0:
		out.append({
			"id": "gold_deficit",
			"severity": "danger",
			"title": "下月国库将出现亏空",
			"detail": "预计下月金币余量不足以支付维护与俸禄，军团士气将动摇。",
			"tab": "territory",
		})
	var net_magic := int(ledger.get("net", {}).get("magicMaterials", 0))
	if int(resources.get("magicMaterials", 0)) + net_magic < 0:
		var has_magic_unit := false
		for l_var in state.get("legions", []):
			var l: Dictionary = l_var
			if str(l.get("ownerId", "")) == "player" and (int(l.get("units", {}).get("mage", 0)) > 0 or int(l.get("units", {}).get("special", 0)) > 0):
				has_magic_unit = true
				break
		if has_magic_unit:
			out.append({
				"id": "magic_shortage",
				"severity": "danger",
				"title": "下月魔材短缺",
				"detail": "魔法部队维护所需魔法材料不足，士气将额外受损。",
				"tab": "territory",
			})

	var gear: Dictionary = ledger.get("gear", {}).get("paidPct", {})
	var short: Array = gear.keys().filter(func(k): return int(gear[k]) < 100)
	if not short.is_empty():
		out.append({
			"id": "gear_shortage",
			"severity": "warning",
			"title": "下月军队装备不足",
			"detail": "%s供应不足，相关兵种战力将逐月下降，最多降低 %d%%。" % ["、".join(short.map(func(k): return C.GEAR_LABELS.get(k, k))), roundi(C.GEAR_MAX_PENALTY * 100.0)],
			"tab": "military",
		})

	var raid_warnings: Array = state.get("raidWarnings", []) if state.get("raidWarnings", []) is Array else []
	if not raid_warnings.is_empty():
		var w0: Dictionary = raid_warnings[0]
		out.append({
			"id": "raid_warning",
			"severity": "danger",
			"title": "边境收到游匪袭警（%s）" % str(w0.get("name", "荒野游匪")),
			"detail": "迷雾中发现游匪集结，下月可能立寨来袭，建议调兵或修筑防御。",
			"tab": "map",
		})

	# 2. warning 级重要事项
	# 多国同时觊觎边境也只提醒一条，一般的紧张关系不打扰。
	var border_dangers := W.border_threats(state).filter(func(t): return str(t.level) == "danger")
	if not border_dangers.is_empty():
		out.append({
			"id": "border_threat",
			"severity": "warning",
			"title": "%s可能索要边境领地" % "、".join(border_dangers.map(func(t): return str(t.name))),
			"detail": "关系恶劣，且对方自认足以一战。可赠礼、通商、签互不侵犯、结盟或增兵化解。",
			"tab": "empire",
		})
	for offer in state.get("npcOffers", []) if state.get("npcOffers") is Array else []:
		out.append({
			"id": "npc_offer",
			"severity": "info",
			"title": "%s的使节正等候答复" % W.name_of(state, str(offer.factionId)),
			"detail": "可在外交页接受或婉拒，逾期作废。",
			"tab": "empire",
		})
	var fl: Dictionary = M.get_force_limit(state)
	if int(fl.get("overCount", 0)) > 0:
		out.append({
			"id": "over_force_limit",
			"severity": "warning",
			"title": "兵力超出全军软上限（%d/%d）" % [int(fl.get("current", 0)), int(fl.get("softCap", 80))],
			"detail": "超编导致军费升至 ×%.2f、治安 -%d/月，可考虑适当裁兵或晋升扩编。" % [float(fl.get("upkeepMult", 1.0)), int(fl.get("orderPenalty", 0))],
			"tab": "military",
		})
	for al_var in ledger.get("alerts", []):
		var al := str(al_var)
		if "停工" in al:
			out.append({
				"id": "factory_idle",
				"severity": "warning",
				"title": "加工建筑原料不足",
				"detail": al + "，可在领地商栈补充原料。",
				"tab": "territory",
			})
			break

	var heir: Dictionary = state.get("heir", {})
	if not bool(heir.get("registered", false)):
		out.append({
			"id": "unregistered_heir",
			"severity": "warning",
			"title": "尚未册封合法继承人",
			"detail": "若遭遇刺杀事件身亡且无继承人，将直接触发断嗣败局。",
			"tab": "military",
		})

	var stage_info := T.can_advance_stage(state)
	if bool(stage_info.get("ready", false)) and stage_info.get("nextStage", null) != null:
		var next_key := str(stage_info.get("nextStage", ""))
		var next_title := str((C.STAGE_DEFS.get(next_key, {}) as Dictionary).get("title", next_key))
		out.append({
			"id": "stage_ready",
			"severity": "warning",
			"title": "已满足晋升「%s」条件" % next_title,
			"detail": "可前往「外交与帝国」立即晋升爵位并解锁新上限。",
			"tab": "empire",
		})

	# 队列等待前置条件时仍保留规划，避免提示玩家重复选题。
	var tech: Dictionary = state.get("tech", {})
	var active := M.Tech.active(tech)
	var waiting: bool = not tech.get("queues", {}).is_empty()
	if active.is_empty() and state.has("tech") and (waiting or not M.Tech.available(state).is_empty()):
		out.append({
			"id": "no_research",
			"severity": "warning",
			"title": "研究队列等待条件" if waiting else "尚未选定研究的科技",
			"detail": "请检查队列中的前置科技和研究院等级，也可先研究其他科技。" if waiting else "没有选定科技时，本月研究点不会保留。",
			"tab": "research",
		})
	for id: String in active:
		if M.Tech.research_lock(state, id).is_empty(): continue
		out.append({
			"id": "research_paused",
			"severity": "warning",
			"title": "「%s」研究暂停" % M.Tech.tech_name(id),
			"detail": "%s。进度会保留，也可以先改研其他科技。" % M.Tech.research_lock(state, id),
			"tab": "research",
		})

	# 3. info 级常规待办
	var ready_legions: Array[String] = []
	for l_var in state.get("legions", []):
		var l: Dictionary = l_var
		if is_ready_legion(l):
			ready_legions.append("%s(%d)" % [str(l.get("name", "")), H.legion_total_moves_left(l)])
	if not ready_legions.is_empty():
		out.append({
			"id": "unused_mobility",
			"severity": "info",
			"title": "%d 支军团待命" % ready_legions.size(),
			"detail": "剩余机动含境内和官道加成。%s。点击可依次定位。" % "、".join(ready_legions),
			"tab": "map",
		})

	var free_districts: Array[String] = []
	var free_ids: Array[String] = []
	for d_var in state.get("districts", []):
		var d: Dictionary = d_var
		if T.can_start_building(state, d):
			free_districts.append(d.name)
			free_ids.append(d.id)
	if not free_districts.is_empty():
		out.append({
			"id": "idle_build_slot",
			"districtIds": free_ids,
			"severity": "info",
			"title": "%d 个区块有空槽可开工" % free_districts.size(),
			"detail": "%s有可开工的建筑。点击可依次打开各区建筑蓝图。" % "、".join(free_districts),
			"tab": "territory",
		})

	return out

static func _resource_short(key: String) -> String:
	match key:
		"gold": return "金"
		"food": return "粮"
		"wood": return "木"
		"stone": return "石"
		"metal": return "金属"
		"ironOre": return "铁矿石"
		"manaCrystal": return "魔晶原石"
		"magicMaterials": return "魔材"
		"herbs": return "草药"
		"tools": return "工具"
		"weapons": return "武器"
		"coal": return "煤炭"
		"horses": return "军马"
		"steel": return "钢材"
		"parts": return "机械零件"
		"mithril": return "魔金"
		"cores": return "魔导核心"
		"relics": return "遗物"
		_: return key

static func _terrain_label(terrain: String) -> String:
	match terrain:
		"plains": return "平原"
		"farmland": return "农田"
		"forest": return "森林"
		"hills": return "丘陵"
		"basin": return "盆地"
		"mountain": return "山脉"
		"swamp": return "沼泽"
		"desert": return "荒漠"
		"tundra": return "冻原"
		"urban": return "城镇"
		"ocean": return "海洋"
		_: return terrain

static func _format_terrain_units(state: Dictionary, items: Array) -> String:
	var parts: Array[String] = []
	for item_var in items:
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var
		var u := str(item.get("unit", ""))
		var pct := int(item.get("pct", 0))
		if not u.is_empty() and pct != 0:
			parts.append("%s %+d%%" % [_unit_display_name(state, u), pct])
	return "、".join(parts)

static func _format_pairs(state: Dictionary, pairs: Array) -> String:
	var parts: Array[String] = []
	for p_var in pairs:
		if not (p_var is Dictionary):
			continue
		var p: Dictionary = p_var
		var u := str(p.get("unit", ""))
		var t := str(p.get("target", ""))
		if not u.is_empty() and not t.is_empty():
			parts.append("%s克%s" % [_unit_display_name(state, u), _unit_display_name(state, t)])
	return "、".join(parts)
