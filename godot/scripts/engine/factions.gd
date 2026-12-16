class_name FactionsEngine
extends RefCounted

const C = preload("constants.gd")
const H = preload("hex_map.gd")
const M = preload("military.gd")
const E = preload("economy.gd")
const TR = preload("territory.gd")

static func create_initial_factions(faction_capitals: Dictionary, player_race: String = "human") -> Array:
	var factions = []
	var tier_treasury := {"empire": 320, "kingdom": 200, "duchy": 150, "lord": 120, "tribe": 120}
	var pers_base := {"mercantile": 15, "diplomatic": 5, "defensive": 0, "expansionist": -5, "zealot": -10}
	var race_row: Dictionary = C.RACE_DIPLOMACY_MATRIX.get(player_race, C.RACE_DIPLOMACY_MATRIX["human"])
	for seat in C.SEATS:
		var fid := str(seat[0])
		var f_race := str(seat[4])
		var tier := str(seat[5])
		var pers := str(seat[7])
		var init_op := int(pers_base.get(pers, 0)) + int(race_row.get(f_race, 0))
		if player_race == "giant" and fid == "kyria":
			init_op -= 10
		elif player_race == "undead" and fid == "green":
			init_op -= 10
		var f = {"id":fid,"name":seat[1],"shortName":seat[2],"color":seat[3],"race":f_race,
			"tier":tier,"leaderName":seat[6],"personality":pers,"capitalHexId":faction_capitals[fid],
			"alive":true,"opinion":clampi(init_op, -100, 100),
			"atWarWithPlayer":false,"hasTradePact":false,"hasAlliance":false,"isVassalOfPlayer":false,
			"discovered":false,"contacted":false,"hasScoutTransit":false,"nonAggressionMonths":0,
			"vassalLoyalty":0,"tributeGold":0,"treasury":int(tier_treasury.get(tier, 120)),"powerRating":50,"lastMoveNote":"整备守军"}
		update_relation(f)
		factions.append(f)
	return factions

static func _pick_guard_hex_id(f_id: String, capital_id: String, hexes: Array) -> String:
	var best_id := capital_id
	var best_dist := -1
	var cap_h: Variant = H.find_hex(hexes, capital_id)
	if cap_h == null:
		return capital_id
	for h_var in hexes:
		var h: Dictionary = h_var
		if str(h.get("ownerId", "")) == f_id and str(h.get("id", "")) != capital_id and str(h.get("terrain", "")) != "ocean":
			var d := H.hex_distance(h, cap_h)
			if d > best_dist:
				best_dist = d
				best_id = str(h.get("id", ""))
	return best_id

static func create_initial_npc_legions(factions: Array, hexes: Array) -> Array:
	var armies = []
	var context = {"season":"spring","factions":factions,"roster":[]}
	for f in factions:
		if not H.find_hex(hexes,f.capitalHexId): continue
		var tier := str(f.get("tier", "lord"))
		if tier == "empire":
			var main_army = M.new_legion("army-"+f.id,f.shortName+"禁卫军",f.id,f.capitalHexId,
				{"heavy_infantry":40,"archer":25,"spearman":25,"cavalry":20},true)
			main_army = M.recalculate_legion(main_army,context)
			main_army.movesLeft = main_army.mobility
			armies.append(main_army)
			var guard_hex := _pick_guard_hex_id(str(f.id), str(f.capitalHexId), hexes)
			var guard_army = M.new_legion("guard-"+f.id,f.shortName+"边防军",f.id,guard_hex,
				{"light_infantry":35,"heavy_infantry":20,"archer":25})
			guard_army = M.recalculate_legion(guard_army,context)
			guard_army.movesLeft = guard_army.mobility
			armies.append(guard_army)
		elif tier == "kingdom":
			var main_army = M.new_legion("army-"+f.id,f.shortName+"主力",f.id,f.capitalHexId,
				{"light_infantry":30,"heavy_infantry":15,"archer":15,"spearman":15})
			main_army = M.recalculate_legion(main_army,context)
			main_army.movesLeft = main_army.mobility
			armies.append(main_army)
			var flank_hex := _pick_guard_hex_id(str(f.id), str(f.capitalHexId), hexes)
			var flank_army = M.new_legion("flank-"+f.id,f.shortName+"游骑",f.id,flank_hex,
				{"cavalry":15,"archer":15,"light_infantry":15})
			flank_army = M.recalculate_legion(flank_army,context)
			flank_army.movesLeft = flank_army.mobility
			armies.append(flank_army)
		elif tier == "duchy":
			var army = M.new_legion("army-"+f.id,f.shortName+"常备军",f.id,f.capitalHexId,
				{"light_infantry":35,"spearman":20,"archer":20})
			army = M.recalculate_legion(army,context)
			army.movesLeft = army.mobility
			armies.append(army)
		else:
			var army = M.new_legion("army-"+f.id,f.shortName+"卫队",f.id,f.capitalHexId,
				{"light_infantry":30,"archer":10,"spearman":10})
			army = M.recalculate_legion(army,context)
			army.movesLeft = army.mobility
			armies.append(army)
		f.powerRating = M.get_total_army_size({"legions": armies}, str(f.id))
	return armies

static func update_relation(f):
	f.opinion = clampi(f.opinion,-100,100)
	f.vassalLoyalty = clampi(f.vassalLoyalty,0,100)
	if f.isVassalOfPlayer: f.relation = "vassal"
	elif f.hasAlliance: f.relation = "allied"
	elif f.atWarWithPlayer: f.relation = "hostile"
	elif f.opinion >= 20: f.relation = "friendly"
	elif f.opinion < 0: f.relation = "tense"
	else: f.relation = "neutral"

static func eliminate(s,f):
	f.alive = false
	f.atWarWithPlayer = false
	f.hasAlliance = false
	f.isVassalOfPlayer = false
	f.hasTradePact = false
	s.legions = s.legions.filter(func(l): return l.ownerId != f.id)
	f.powerRating = 0

static func _retreat(s,enemy,target):
	var fallback = null
	for tile in s.hexes:
		if tile.ownerId != enemy.ownerId or tile.id == target.id: continue
		if H.hex_distance(tile,target) == 1:
			fallback = tile
			break
		if not fallback: fallback = tile
	if fallback:
		enemy.hexId = fallback.id
		enemy.merge(M.recalculate_legion(enemy,s),true)
	else: enemy.size = 0

static func _owner_race(s, owner_id: String) -> String:
	if owner_id == "player": return str(s.get("race", "human"))
	var f = C.lookup(s.get("factions", []), owner_id)
	return str(f.get("race", "")) if not f.is_empty() else ""

static func _owner_name(s,owner_id):
	if owner_id == null or str(owner_id) == "": return "无主之地"
	if owner_id == "player": return str(s.get("manorName","领主"))
	if owner_id == "raiders": return "荒野游匪"
	var f = C.lookup(s.factions,owner_id)
	return str(f.name) if f else str(owner_id)

static func _units_copy(units):
	var out = {}
	for k in C.UNIT_TYPES: out[k] = int(units.get(k,0))
	return out

static func _loss_since(start_units,units):
	var losses = {}
	var total = 0
	for k in C.UNIT_TYPES:
		var lost = maxi(0,int(start_units.get(k,0))-int(units.get(k,0)))
		losses[k] = lost
		total += lost
	return {"units":losses,"total":total}

static func _next_report_id(s):
	var reports = s.get("battleReports",[]) if s.get("battleReports",[]) is Array else []
	var n = reports.size()+1
	while C.lookup(reports,"battle-"+str(n),"id"): n += 1
	return "battle-"+str(n)

static func _new_report(s,army,target):
	return {"id":_next_report_id(s),"turn":int(s.turn),"year":int(s.year),"month":int(s.month),
		"hexId":str(target.id),"hexName":str(target.name),"terrain":str(target.terrain),"kind":"battle","playerInvolved":true,
		"attacker":{"ownerId":str(army.ownerId),"ownerName":_owner_name(s,army.ownerId),"legionId":str(army.id),
			"legionName":str(army.name),"isPlayer":army.ownerId=="player","startUnits":_units_copy(army.units),
			"startSize":M.size_of(army.units),"losses":C.empty_units(),"lossTotal":0,
			"moraleBefore":int(army.morale),"moraleAfter":int(army.morale),"moraleDelta":0,"survived":true},
		"defenders":[],"engagements":[],"attackerWon":false,"occupied":false,
		"ownerBefore":target.ownerId,"ownerBeforeName":_owner_name(s,target.ownerId),
		"ownerAfter":target.ownerId,"ownerAfterName":_owner_name(s,target.ownerId)}

static func _new_defender_entry(s,target,enemy):
	if enemy == null:
		return {"type":"garrison","ownerId":target.ownerId,"ownerName":_owner_name(s,target.ownerId),
			"isPlayer":target.ownerId=="player","legionId":"","legionName":"本地守军",
			"startUnits":C.empty_units(),"startSize":0,"losses":C.empty_units(),"lossTotal":0,
			"moraleBefore":0,"moraleAfter":0,"moraleDelta":0,"destroyed":false,"retreated":false,"defeated":false}
	return {"type":"legion","ownerId":str(enemy.ownerId),"ownerName":_owner_name(s,enemy.ownerId),
		"isPlayer":enemy.ownerId=="player","legionId":str(enemy.id),"legionName":str(enemy.name),
		"startUnits":_units_copy(enemy.units),"startSize":M.size_of(enemy.units),
		"losses":C.empty_units(),"lossTotal":0,"moraleBefore":int(enemy.morale),"moraleAfter":int(enemy.morale),
		"moraleDelta":0,"destroyed":false,"retreated":false,"defeated":false}

static func _finish_defender_entry(entry,enemy,battle):
	if entry.type == "garrison":
		entry.defeated = bool(battle.won)
		entry.destroyed = bool(battle.won)
		return
	var loss = _loss_since(entry.startUnits,enemy.units)
	entry.losses = loss.units
	entry.lossTotal = loss.total
	entry.moraleAfter = clampi(int(enemy.morale),0,100)
	entry.moraleDelta = entry.moraleAfter-int(entry.moraleBefore)
	entry.destroyed = M.size_of(enemy.units) <= 0
	entry.retreated = bool(battle.won) and not entry.destroyed
	entry.defeated = bool(battle.won)

static func _battle_modifiers(target,local,ward_applied,att_units: Dictionary = {},def_units: Dictionary = {},battle: Dictionary = {},ambushed: bool = false):
	var mods = []
	var terrain_bonus = M.TERRAIN.get(target.terrain,0)
	if terrain_bonus: mods.append({"key":"terrain","terrain":str(target.terrain),"value":terrain_bonus})
	if target.nodeType == "fortress": mods.append({"key":"fortress","value":60})
	if local: mods.append({"key":"localDefense","value":local})
	if target.garrisonPower: mods.append({"key":"garrison","value":target.garrisonPower})
	if ward_applied: mods.append({"key":"arcaneWard","value":1.2})
	if int(battle.get("flankBonusPct", 0)) > 0:
		mods.append({"key":"flankBonus","value":int(battle.get("flankBonusPct", 0)),"dirs":int(battle.get("flankDirs", 2))})
	if int(battle.get("attackerAirSuperiorityPct", 0)) > 0:
		mods.append({"key":"attackerAirSuperiority","value":int(battle.get("attackerAirSuperiorityPct", 10))})
	if int(battle.get("defenderAirSuperiorityPct", 0)) > 0:
		mods.append({"key":"defenderAirSuperiority","value":int(battle.get("defenderAirSuperiorityPct", 10))})
	if int(battle.get("airshipSiegeBreakPct", 0)) > 0:
		mods.append({"key":"airshipSiegeBreak","value":int(battle.get("airshipSiegeBreakPct", 0))})
	if int(battle.get("amphibiousPenaltyPct", 0)) > 0:
		mods.append({"key":"amphibious","value":int(battle.get("amphibiousPenaltyPct", 10))})
	if ambushed:
		var amb_pct := int(battle.get("ambushPenaltyPct", 15))
		var amb_mod := {"key":"ambush","value":amb_pct}
		if amb_pct >= 30:
			amb_mod["forcedMarch"] = true
		mods.append(amb_mod)
	var att_t_pct := roundi((float(battle.get("attackerTerrainMult", 1.0)) - 1.0) * 100.0)
	if att_t_pct != 0:
		mods.append({"key":"attackerTerrain","terrain":str(target.terrain),"value":att_t_pct})
	var att_rt_pct := roundi((float(battle.get("attackerRaceTerrainMult", 1.0)) - 1.0) * 100.0)
	if att_rt_pct != 0:
		mods.append({"key":"attackerRaceTerrain","terrain":str(target.terrain),"value":att_rt_pct})
	var att_syn_pct := roundi((float(battle.get("attackerSynergyMult", 1.0)) - 1.0) * 100.0)
	if att_syn_pct >= 1:
		mods.append({"key":"attackerSynergy","value":att_syn_pct,"types":int(M.combined_arms_summary(att_units).activeTypes)})
	var att_org_pct := roundi((float(battle.get("attackerOrgMult", 1.0)) - 1.0) * 100.0)
	if att_org_pct <= -1:
		mods.append({"key":"attackerOrg","value":att_org_pct})
	if not def_units.is_empty():
		var cs = M.counter_summary(att_units,def_units)
		var att_pct = roundi((float(battle.get("attackerCounterMult",1.0))-1.0)*100.0)
		if att_pct >= 1:
			mods.append({"key":"attackerCounter","value":att_pct,"pairs":cs.attackerPairs})
		elif att_pct <= -1:
			mods.append({"key":"attackerCounter","value":att_pct,"pairs":cs.defenderPairs})
		var def_pct = roundi((float(battle.get("defenderCounterMult",1.0))-1.0)*100.0)
		if def_pct >= 1:
			mods.append({"key":"defenderCounter","value":def_pct,"pairs":cs.defenderPairs})
		elif def_pct <= -1:
			mods.append({"key":"defenderCounter","value":def_pct,"pairs":cs.attackerPairs})
		var def_t_pct := roundi((float(battle.get("defenderTerrainMult", 1.0)) - 1.0) * 100.0)
		if def_t_pct != 0:
			mods.append({"key":"defenderTerrain","terrain":str(target.terrain),"value":def_t_pct})
		var def_rt_pct := roundi((float(battle.get("defenderRaceTerrainMult", 1.0)) - 1.0) * 100.0)
		if def_rt_pct != 0:
			mods.append({"key":"defenderRaceTerrain","terrain":str(target.terrain),"value":def_rt_pct})
		var def_syn_pct := roundi((float(battle.get("defenderSynergyMult", 1.0)) - 1.0) * 100.0)
		if def_syn_pct >= 1:
			mods.append({"key":"defenderSynergy","value":def_syn_pct,"types":int(M.combined_arms_summary(def_units).activeTypes)})
		var def_org_pct := roundi((float(battle.get("defenderOrgMult", 1.0)) - 1.0) * 100.0)
		if def_org_pct <= -1:
			mods.append({"key":"defenderOrg","value":def_org_pct})
		if bool(battle.get("defenderForcedMarch", false)):
			mods.append({"key":"defenderForcedMarch","value":-20})
		var att_pursuit_pct = roundi(float(battle.get("attackerPursuit",0.0))*100.0)
		if bool(battle.get("won",false)) and att_pursuit_pct >= 1:
			mods.append({"key":"attackerPursuit","value":att_pursuit_pct})
		var def_pursuit_pct = roundi(float(battle.get("defenderPursuit",0.0))*100.0)
		if not bool(battle.get("won",false)) and def_pursuit_pct >= 1:
			mods.append({"key":"defenderPursuit","value":def_pursuit_pct})
	return mods

static func _new_engagement(enemy,battle,mods):
	return {"defenderType":"garrison" if enemy == null else "legion",
		"defenderLegionId":str(enemy.id) if enemy else "","defenderName":str(enemy.name) if enemy else "本地守军",
		"won":bool(battle.won),"attackPower":roundi(battle.attackPower),"defensePower":roundi(battle.defensePower),
		"modifiers":mods}

static func _finalize_report(s,report,army,target):
	var loss = _loss_since(report.attacker.startUnits,army.units)
	report.attacker.losses = loss.units
	report.attacker.lossTotal = loss.total
	report.attacker.moraleAfter = clampi(int(army.morale),0,100)
	report.attacker.moraleDelta = report.attacker.moraleAfter-int(report.attacker.moraleBefore)
	report.attacker.survived = M.size_of(army.units) > 0
	report.attackerWon = report.engagements.all(func(e): return bool(e.won))
	report.ownerAfter = target.ownerId
	report.ownerAfterName = _owner_name(s,target.ownerId)
	report.occupied = report.ownerBefore != report.ownerAfter and report.ownerAfter == army.ownerId
	report.kind = "occupation" if report.defenders.is_empty() else "battle"

static func _append_report(s,report):
	if not s.get("battleReports",[]) is Array: s["battleReports"] = []
	s.battleReports.append(report)

static func invade(s,army,target,roll,ambushed: bool = false,amphibious: bool = false):
	var defenders = s.legions.filter(func(l): return l.hexId == target.id and l.ownerId != army.ownerId and l.size)
	var local = E.calculate_district_bonuses(s).defenseByHex.get(target.id,0) if target.ownerId == "player" else 0
	var bonus = local + (60 if target.nodeType == "fortress" else 0)
	var reports = []
	if not defenders and (target.garrisonPower or local): defenders.append(null)
	var tracked = army.ownerId == "player" or target.ownerId == "player"
	var report = _new_report(s,army,target) if tracked else null
	for enemy in defenders:
		var defense = {}
		if enemy:
			defense = enemy.duplicate()
			defense.leadership = M.leadership(enemy,s)
			defense.season = s.season
			defense["race"] = _owner_race(s, str(enemy.ownerId))
			if enemy.ownerId == "player" and army.units.mage and s.empire.activeDecree == "arcane_inquisition":
				defense.ward = 1.2
		var use_ambush = ambushed and army.ownerId == "player"
		if use_ambush:
			defense["ambush"] = true
		var att_ctx = army.duplicate()
		att_ctx["race"] = _owner_race(s, str(army.ownerId))
		if amphibious and army.ownerId == "player":
			att_ctx["amphibious"] = true
		var att_units_before = _units_copy(army.units) if tracked else {}
		var def_units_before = _units_copy(enemy.units) if (tracked and enemy) else {}
		var entry = _new_defender_entry(s,target,enemy) if tracked else null
		var battle = M.resolve_combat(att_ctx,defense,target.terrain,bonus+target.garrisonPower,roll)
		var mods = _battle_modifiers(target,local,defense.get("ward",1.0)>1.0,att_units_before,def_units_before,battle,use_ambush) if tracked else []
		reports.append(battle.summary)
		M.apply_losses(army,battle.attackerLosses,battle.attackerMoraleDelta)
		if enemy:
			M.apply_losses(enemy,battle.defenderLosses,battle.defenderMoraleDelta)
			if battle.won: _retreat(s,enemy,target)
			else: enemy.merge(M.recalculate_legion(enemy,s),true)
			if not enemy.size: s.legions.erase(enemy)
		if not army.size: s.legions.erase(army)
		if tracked:
			report.defenders.append(entry)
			report.engagements.append(_new_engagement(enemy,battle,mods))
			_finish_defender_entry(entry,enemy,battle)
		if not battle.won:
			if tracked:
				_finalize_report(s,report,army,target)
				_append_report(s,report)
			return {"won":false,"summary":"；".join(reports)}
		army.merge(M.recalculate_legion(army,s),true)
		target.garrisonPower = 0
	# 无主地块与游匪营寨只被肃清，须另建哨站方可纳入版图；他国领土仍直接攻占
	var claimable = target.ownerId != null and str(target.ownerId) != "raiders"
	if claimable and target.ownerId == "player":
		s.legions = s.legions.filter(func(l): return l.hexId != target.id or l.ownerId != "player" or l.size > 0)
		target.districtId = null
	var former = C.lookup(s.factions,target.ownerId) if claimable else {}
	army.hexId = target.id
	target.ownerId = army.ownerId if claimable else null
	target.garrisonPower = 0
	if claimable and army.ownerId == "player": target.control = C.CONTROL_START_CONQUERED
	# Only a displaced capital needs a replacement, in map order.
	if former and former.capitalHexId == target.id:
		var seat = C.lookup(s.hexes,former.id,"ownerId")
		if seat: former.capitalHexId = seat.id
		else: eliminate(s,former)
	reports.append(army.name+("占领" if claimable else "肃清")+target.name)
	if tracked:
		_finalize_report(s,report,army,target)
		_append_report(s,report)
	return {"won":true,"summary":"；".join(reports)}

static func invade_joint(s: Dictionary, attackers: Array, target: Dictionary, roll: Callable, ambushed: bool = false) -> Dictionary:
	var alchemy: bool = E.calculate_district_bonuses(s).alchemy > 0
	var joint_init := M.build_joint_attacker(attackers, s, alchemy, target)
	var lead_id := str(joint_init.get("id", ""))
	var lead_ref: Dictionary = attackers[0]
	for a_var in attackers:
		if str((a_var as Dictionary).get("id", "")) == lead_id:
			lead_ref = a_var
			break
	var start_snapshots: Array = []
	for a_var in attackers:
		var l: Dictionary = a_var
		start_snapshots.append({
			"legionId": str(l.id),
			"legionName": str(l.name),
			"startUnits": _units_copy(l.units),
			"startSize": M.size_of(l.units),
			"moraleBefore": int(l.morale),
		})
	var defenders = s.legions.filter(func(l): return l.hexId == target.id and l.ownerId != "player" and l.size)
	var local = E.calculate_district_bonuses(s).defenseByHex.get(target.id, 0) if target.ownerId == "player" else 0
	var bonus = local + (60 if target.nodeType == "fortress" else 0)
	var reports: Array = []
	if not defenders and (target.garrisonPower or local):
		defenders.append(null)
	var report := {
		"id": _next_report_id(s),
		"turn": int(s.turn),
		"year": int(s.year),
		"month": int(s.month),
		"hexId": str(target.id),
		"hexName": str(target.name),
		"terrain": str(target.terrain),
		"kind": "battle",
		"playerInvolved": true,
		"attacker": {
			"ownerId": "player",
			"ownerName": _owner_name(s, "player"),
			"legionId": lead_id,
			"legionName": str(joint_init.get("name", "联军")),
			"isPlayer": true,
			"isJoint": true,
			"flankDirs": int(joint_init.get("flankDirs", 1)),
			"flankBonusPct": roundi(float(joint_init.get("flankBonus", 0.0)) * 100.0),
			"startUnits": _units_copy(joint_init.units),
			"startSize": int(joint_init.size),
			"losses": C.empty_units(),
			"lossTotal": 0,
			"moraleBefore": int(joint_init.morale),
			"moraleAfter": int(joint_init.morale),
			"moraleDelta": 0,
			"survived": true,
			"participatingLegions": [],
		},
		"defenders": [],
		"engagements": [],
		"attackerWon": false,
		"occupied": false,
		"ownerBefore": target.ownerId,
		"ownerBeforeName": _owner_name(s, target.ownerId),
		"ownerAfter": target.ownerId,
		"ownerAfterName": _owner_name(s, target.ownerId),
	}

	var alive_attackers: Array = attackers.duplicate()
	var won_all := true
	for enemy in defenders:
		if alive_attackers.is_empty():
			won_all = false
			break
		var att_ctx := M.build_joint_attacker(alive_attackers, s, alchemy, target)
		var defense := {}
		if enemy:
			defense = enemy.duplicate()
			defense.leadership = M.leadership(enemy, s)
			defense.season = s.season
			defense["race"] = _owner_race(s, str(enemy.ownerId))
		if ambushed:
			defense["ambush"] = true
		var att_units_before: Dictionary = _units_copy(att_ctx.units)
		var def_units_before: Dictionary = _units_copy(enemy.units) if enemy else {}
		var entry: Dictionary = _new_defender_entry(s, target, enemy)
		var battle := M.resolve_combat(att_ctx, defense, target.terrain, bonus + target.garrisonPower, roll)
		var mods: Array = _battle_modifiers(target, local, false, att_units_before, def_units_before, battle, ambushed)
		reports.append(battle.summary)
		var dist_losses := M.distribute_joint_losses(alive_attackers, battle.attackerLosses)
		var next_alive: Array = []
		for i in range(alive_attackers.size()):
			var al: Dictionary = alive_attackers[i]
			M.apply_losses(al, dist_losses[i], battle.attackerMoraleDelta)
			if int(al.size) <= 0:
				s.legions.erase(al)
			else:
				al.merge(M.recalculate_legion(al, s), true)
				next_alive.append(al)
		alive_attackers = next_alive
		if enemy:
			M.apply_losses(enemy, battle.defenderLosses, battle.defenderMoraleDelta)
			if battle.won: _retreat(s, enemy, target)
			else: enemy.merge(M.recalculate_legion(enemy, s), true)
			if not enemy.size: s.legions.erase(enemy)
		report.defenders.append(entry)
		report.engagements.append(_new_engagement(enemy, battle, mods))
		_finish_defender_entry(entry, enemy, battle)
		if not battle.won:
			won_all = false
			break
		target.garrisonPower = 0

	if won_all and not alive_attackers.is_empty():
		var advance_legion: Dictionary = alive_attackers[0]
		if alive_attackers.has(lead_ref):
			advance_legion = lead_ref
		else:
			var best_sz := -1
			for al_var in alive_attackers:
				var al: Dictionary = al_var
				if int(al.size) > best_sz:
					best_sz = int(al.size)
					advance_legion = al
		advance_legion.hexId = target.id
		advance_legion["isEmbarked"] = false
		var claimable: bool = target.ownerId != null and str(target.ownerId) != "raiders"
		var former = C.lookup(s.factions, target.ownerId) if claimable else {}
		target.ownerId = "player" if claimable else null
		target.garrisonPower = 0
		if claimable: target["control"] = C.CONTROL_START_CONQUERED
		if former and former.capitalHexId == target.id:
			var seat = C.lookup(s.hexes, former.id, "ownerId")
			if seat: former.capitalHexId = seat.id
			else: eliminate(s, former)
		reports.append(str(joint_init.name) + ("攻占" if claimable else "肃清") + str(target.name))

	var total_losses := C.empty_units()
	var total_loss_sum := 0
	var part_list: Array = []
	var weighted_after_morale := 0.0
	var total_remain_size := 0
	for i in range(attackers.size()):
		var al: Dictionary = attackers[i]
		var snap: Dictionary = start_snapshots[i]
		var loss: Dictionary = _loss_since(snap.startUnits, al.units)
		for k in C.UNIT_TYPES:
			total_losses[k] = int(total_losses[k]) + int(loss.units[k])
		total_loss_sum += int(loss.total)
		var rem_sz := maxi(0, int(snap.startSize) - int(loss.total))
		if rem_sz > 0:
			weighted_after_morale += float(rem_sz) * float(al.morale)
			total_remain_size += rem_sz
		part_list.append({
			"legionId": snap.legionId,
			"legionName": snap.legionName,
			"startSize": snap.startSize,
			"lossTotal": loss.total,
			"survived": rem_sz > 0,
		})
	report.attacker.losses = total_losses
	report.attacker.lossTotal = total_loss_sum
	report.attacker.survived = total_remain_size > 0
	report.attacker.moraleAfter = roundi(weighted_after_morale / float(total_remain_size)) if total_remain_size > 0 else 0
	report.attacker.moraleDelta = int(report.attacker.moraleAfter) - int(report.attacker.moraleBefore)
	report.attacker.participatingLegions = part_list
	report.attackerWon = report.engagements.all(func(e): return bool(e.won))
	report.ownerAfter = target.ownerId
	report.ownerAfterName = _owner_name(s, target.ownerId)
	report.occupied = report.ownerBefore != report.ownerAfter and report.ownerAfter == "player"
	report.kind = "occupation" if report.defenders.is_empty() else "battle"
	_append_report(s, report)
	return {"won": won_all, "summary": "；".join(reports)}

static func _neighbors(tiles):
	var index = {}
	var graph = {}
	for h in tiles:
		if h.terrain != "ocean": index[h.id] = h
	for h in index.values():
		graph[h.id] = []
		for id in H.get_neighbor_ids(h.q,h.r):
			if index.has(id): graph[h.id].append(index[id])
	return graph

# Breadth-first search. Each visited cell remembers the first move on its path.
static func _first(graph,army,goal,passage="own"):
	var queue = [army.hexId]
	var first = {army.hexId:null}
	var i = 0
	while i < queue.size():
		var id = queue[i]
		i += 1
		for h in graph[id]:
			if first.has(h.id): continue
			first[h.id] = first[id] if first[id] else h
			var own = h.ownerId == army.ownerId
			var kind = "own" if own else ("neutral" if not h.ownerId else ("player" if h.ownerId == "player" else "rival"))
			if kind == goal: return first[h.id]
			if own or passage == "all" or kind == passage: queue.append(h.id)
	return null

# 经己方或无主地块前往指定目标格（NPC 肃清扩张目标的守军）
static func _first_to(graph,army,target_id):
	var queue = [army.hexId]
	var first = {army.hexId:null}
	var i = 0
	while i < queue.size():
		var id = queue[i]
		i += 1
		for h in graph.get(id, []):
			if first.has(h.id): continue
			first[h.id] = first[id] if first[id] else h
			if h.id == target_id: return first[h.id]
			if h.ownerId == army.ownerId or h.ownerId == null: queue.append(h.id)
	return null

static func _first_unguarded_player(graph,army,legions):
	var guarded = {}
	for l in legions:
		if str(l.get("ownerId","")) == "player" and int(l.get("size",0)) > 0:
			guarded[str(l.get("hexId",""))] = true
	var queue = [army.hexId]
	var first = {army.hexId:null}
	var i = 0
	while i < queue.size():
		var id = queue[i]
		i += 1
		for h in graph[id]:
			if first.has(h.id): continue
			first[h.id] = first[id] if first[id] else h
			if h.ownerId == "player" and not guarded.has(h.id): return first[h.id]
			if h.ownerId == army.ownerId or h.ownerId == null: queue.append(h.id)
	return null

static func _step(graph,f,army,roll,s={}):
	var dest = null
	if f.atWarWithPlayer:
		if str(army.get("id","")).begins_with("flank-") and not s.is_empty():
			dest = _first_unguarded_player(graph,army,s.get("legions",[]))
		if not dest: dest = _first(graph,army,"player","neutral")
		if not dest: dest = _first(graph,army,"player","all")
	var expand_id = f.get("expandTargetHexId", null)
	if not dest and expand_id != null: dest = _first_to(graph,army,str(expand_id))
	if not dest and f.personality == "expansionist" and roll.call() < 0.2: dest = _first(graph,army,"rival")
	if not dest and roll.call() < 0.15: dest = _first(graph,army,"rival")
	if dest: return dest
	var patrol = graph[army.hexId].filter(func(h): return h.ownerId == f.id)
	var pick = floori(roll.call()*patrol.size())
	return patrol[pick] if patrol else null

static func _npc_pick_unit(f,turn: int,roll_fn: Callable) -> String:
	var r = roll_fn.call()
	if turn >= 21:
		if (f.tier in ["kingdom","empire"]) and int(f.treasury) >= 40 and r < 0.12: return "special"
		if r < 0.30: return "heavy_armor"
		if r < 0.48: return "mage"
		if r < 0.68: return "cavalry"
		if r < 0.84: return "heavy_infantry"
		return "archer"
	if turn >= 9:
		if r < 0.26: return "heavy_infantry"
		if r < 0.50: return "cavalry"
		if r < 0.72: return "archer"
		if r < 0.86: return "spearman"
		return "light_infantry"
	if r < 0.38: return "light_infantry"
	if r < 0.70: return "spearman"
	return "archer"

static func _record_raid_report(s: Dictionary, attacker_id: String, attacker_name: String, target: Dictionary, won: bool, loot_gold: int, loot_food: int) -> void:
	var rep := {
		"id": _next_report_id(s),
		"turn": int(s.turn),
		"year": int(s.year),
		"month": int(s.month),
		"hexId": str(target.id),
		"hexName": str(target.name),
		"terrain": str(target.terrain),
		"kind": "raid",
		"playerInvolved": true,
		"attacker": {
			"ownerId": attacker_id,
			"ownerName": _owner_name(s, attacker_id),
			"legionId": "raid-" + attacker_id,
			"legionName": attacker_name,
			"isPlayer": false,
			"startUnits": C.empty_units(),
			"startSize": 0,
			"losses": C.empty_units(),
			"lossTotal": 0,
			"moraleBefore": 80,
			"moraleAfter": 80,
			"moraleDelta": 0,
			"survived": true,
		},
		"defenders": [{
			"type": "garrison",
			"ownerId": "player",
			"ownerName": _owner_name(s, "player"),
			"isPlayer": true,
			"legionId": "",
			"legionName": "边境守备",
			"startUnits": C.empty_units(),
			"startSize": 0,
			"losses": C.empty_units(),
			"lossTotal": 0,
			"moraleBefore": 0,
			"moraleAfter": 0,
			"moraleDelta": 0,
			"destroyed": won,
			"retreated": false,
			"defeated": won,
		}],
		"engagements": [],
		"attackerWon": won,
		"occupied": false,
		"ownerBefore": "player",
		"ownerBeforeName": _owner_name(s, "player"),
		"ownerAfter": "player",
		"ownerAfterName": _owner_name(s, "player"),
		"loot": {"gold": loot_gold, "food": loot_food},
	}
	_append_report(s, rep)

static func _has_player_legion_at(s: Dictionary, hex_id: String) -> bool:
	for l in s.legions:
		if str(l.get("ownerId","")) == "player" and str(l.get("hexId","")) == hex_id and int(l.get("size",0)) > 0:
			return true
	return false

static func _step_border_raids(s: Dictionary, graph: Dictionary, roll_fn: Callable, urgent: Array) -> void:
	if int(s.turn) < 12: return
	var defense_map: Dictionary = E.calculate_district_bonuses(s).defenseByHex
	for f in s.factions:
		if not f.alive or f.isVassalOfPlayer or f.hasAlliance or f.atWarWithPlayer: continue
		if int(f.get("nonAggressionMonths", 0)) > 0: continue
		if int(f.opinion) > -40: continue
		if not (f.personality in ["expansionist","zealot"] or f.id == "death"): continue
		var target_hex = null
		for h in s.hexes:
			if h.ownerId != f.id or not graph.has(h.id): continue
			for nb in graph[h.id]:
				if nb.ownerId == "player" and not _has_player_legion_at(s, nb.id) and int(defense_map.get(nb.id,0)) < 60:
					target_hex = nb
					break
			if target_hex != null: break
		if target_hex == null: continue
		if roll_fn.call() >= 0.18: continue
		var local_def := int(defense_map.get(target_hex.id, 0))
		if local_def >= 30:
			_record_raid_report(s, f.id, f.shortName + "掠骑", target_hex, false, 0, 0)
			urgent.append("%s派掠骑奇袭%s，被我方边境守备击退" % [f.name, target_hex.name])
		else:
			var loot_gold := mini(int(s.resources.gold), 18 + floori(roll_fn.call() * 20))
			var loot_food := mini(int(s.resources.food), 12 + floori(roll_fn.call() * 14))
			s.resources.gold = maxi(0, int(s.resources.gold) - loot_gold)
			s.resources.food = maxi(0, int(s.resources.food) - loot_food)
			s.population.order = maxi(0, int(s.population.order) - 4)
			f.opinion = maxi(-100, int(f.opinion) - 5)
			_record_raid_report(s, f.id, f.shortName + "掠骑", target_hex, true, loot_gold, loot_food)
			urgent.append("%s派兵奇袭边境%s，掠走%d金/%d粮" % [f.name, target_hex.name, loot_gold, loot_food])
		return

static func _clear_raider_camp(s: Dictionary, hex_id: String) -> void:
	var camp := C.lookup(s.hexes, hex_id)
	if not camp.is_empty() and str(camp.get("ownerId","")) == "raiders":
		camp.ownerId = null

static func _step_raiders_month(s: Dictionary, graph: Dictionary, roll_fn: Callable, urgent: Array) -> void:
	if not s.has("raidWarnings") or not (s.raidWarnings is Array):
		s["raidWarnings"] = []
	if int(s.turn) < 12: return

	var defense_map: Dictionary = E.calculate_district_bonuses(s).defenseByHex
	var to_remove: Array = []
	for l_var in s.legions:
		var l: Dictionary = l_var
		if str(l.get("ownerId","")) != "raiders": continue
		var age := int(l.get("raiderAge", 0)) + 1
		l["raiderAge"] = age
		if age > 4 or int(l.get("size", 0)) <= 0:
			_clear_raider_camp(s, str(l.get("hexId","")))
			to_remove.append(l)
			continue
		var origin_id := str(l.get("hexId",""))
		var target_hex = null
		for nb in graph.get(origin_id, []):
			if nb.ownerId == "player":
				target_hex = nb
				break
		if target_hex != null:
			var has_guard := _has_player_legion_at(s, target_hex.id)
			var local_def := int(defense_map.get(target_hex.id, 0))
			if has_guard or local_def >= 40:
				var orig_owner = target_hex.ownerId
				var orig_dist = target_hex.districtId
				var res: Dictionary = invade(s, l, target_hex, roll_fn, false)
				if res.won:
					# 游匪不永久侵占玩家核心区块，仅劫掠后退回营寨
					target_hex.ownerId = orig_owner
					target_hex.districtId = orig_dist
					l.hexId = origin_id
					var lg := mini(int(s.resources.gold), 16 + floori(roll_fn.call() * 14))
					var lf := mini(int(s.resources.food), 10 + floori(roll_fn.call() * 12))
					s.resources.gold = maxi(0, int(s.resources.gold) - lg)
					s.resources.food = maxi(0, int(s.resources.food) - lf)
					s.population.order = maxi(0, int(s.population.order) - 5)
					urgent.append("荒野游匪突袭%s并掠走%d金/%d粮" % [target_hex.name, lg, lf])
				else:
					urgent.append("荒野游匪袭击%s，被我军击退" % target_hex.name)
					if int(l.get("size", 0)) <= 0:
						_clear_raider_camp(s, origin_id)
						to_remove.append(l)
			else:
				var lg := mini(int(s.resources.gold), 16 + floori(roll_fn.call() * 16))
				var lf := mini(int(s.resources.food), 12 + floori(roll_fn.call() * 12))
				s.resources.gold = maxi(0, int(s.resources.gold) - lg)
				s.resources.food = maxi(0, int(s.resources.food) - lf)
				s.population.order = maxi(0, int(s.population.order) - 5)
				_record_raid_report(s, "raiders", str(l.get("name","荒野游匪")), target_hex, true, lg, lf)
				urgent.append("荒野游匪劫掠无人设防的%s，夺走%d金/%d粮" % [target_hex.name, lg, lf])
	for r_l in to_remove:
		s.legions.erase(r_l)

	# 到期预警兑现
	var next_warnings: Array = []
	for w_var in s.raidWarnings:
		var w: Dictionary = w_var
		var left := int(w.get("turnsLeft", 1)) - 1
		if left > 0:
			w["turnsLeft"] = left
			next_warnings.append(w)
			continue
		var spawn_hex := C.lookup(s.hexes, str(w.get("spawnHexId","")))
		if not spawn_hex.is_empty() and spawn_hex.get("ownerId", null) == null and str(spawn_hex.get("terrain","")) != "ocean":
			spawn_hex.ownerId = "raiders"
			var base_str := int(w.get("strength", 36))
			var light_n := roundi(float(base_str) * 0.5)
			var arch_n := roundi(float(base_str) * 0.25)
			var cav_n := maxi(4, base_str - light_n - arch_n)
			var raider_legion: Dictionary = M.new_legion(
				"raider-" + str(s.turn) + "-" + str(spawn_hex.id),
				str(w.get("name", "黑林游匪")),
				"raiders",
				str(spawn_hex.id),
				{"light_infantry": light_n, "archer": arch_n, "cavalry": cav_n}
			)
			raider_legion["raiderAge"] = 0
			raider_legion = M.recalculate_legion(raider_legion, s)
			raider_legion.movesLeft = raider_legion.mobility
			s.legions.append(raider_legion)
			var tgt_hex := C.lookup(s.hexes, str(w.get("targetHexId","")))
			var tgt_name := str(tgt_hex.get("name","边境")) if not tgt_hex.is_empty() else "边境"
			urgent.append("敌袭爆发：%s在%s附近立寨，已逼近%s" % [raider_legion.name, spawn_hex.name, tgt_name])
	s.raidWarnings = next_warnings

	# 生成新预警（提前 1 月）
	var active_raiders: int = s.legions.filter(func(l): return str(l.get("ownerId","")) == "raiders" and int(l.get("size",0)) > 0).size()
	if s.raidWarnings.is_empty() and active_raiders < 2:
		var chance := 0.06
		var reasons: Array[String] = []
		if int(s.population.get("order", 75)) < 60:
			chance += 0.14
			reasons.append("治安偏低")
		if int(s.population.get("order", 75)) < 35:
			chance += 0.16
			reasons.append("苛税民怨动荡")
		var fl := M.get_force_limit(s)
		if int(fl.overCount) > 0:
			chance += 0.10
			reasons.append("军费超编动荡")
		var border_pair: Dictionary = {}
		for h in s.hexes:
			if h.ownerId != "player" or _has_player_legion_at(s, h.id) or not graph.has(h.id): continue
			for nb in graph[h.id]:
				if nb.ownerId == null and str(nb.terrain) != "ocean":
					border_pair = {"target": h, "spawn": nb}
					break
			if not border_pair.is_empty(): break
		if not border_pair.is_empty():
			chance += 0.08
			if reasons.is_empty():
				reasons.append("边境无人驻守")
			if roll_fn.call() < chance:
				var stage_mult := 1 + int(C.STAGE_DEFS[s.stage].order)
				var str_val := clampi(24 + stage_mult * 8 + floori(float(s.turn) * 0.8), 28, 115)
				var names := ["黑林游匪", "荒原劫掠团", "裂谷流寇", "灰烬马贼"]
				var pick_name: String = names[floori(roll_fn.call() * names.size())]
				s.raidWarnings.append({
					"id": "warn-" + str(s.turn),
					"targetHexId": str(border_pair.target.id),
					"spawnHexId": str(border_pair.spawn.id),
					"turnsLeft": 1,
					"name": pick_name,
					"strength": str_val,
					"reason": "、".join(reasons),
				})
				urgent.append("边境袭警：%s附近迷雾发现%s集结，下月可能来袭" % [border_pair.target.name, pick_name])

static func step_factions_month(state: Dictionary, roll_fn: Callable) -> Array:
	var s = state
	var news = []
	var urgent = []
	var graph = _neighbors(s.hexes)
	var index := TR.hex_index(s)
	var alchemy = E.calculate_district_bonuses(s).alchemy > 0
	for f in s.factions:
		if not f.alive: continue
		var count = 0
		for h in s.hexes:
			if h.ownerId == f.id: count += 1
		if not count: continue
		f.treasury += 12+count*4
		if s.empire.activeDecree == "mercantile_charter": f.opinion += 1
		var extortion_tax := str((s.get("taxPolicy", {}) as Dictionary).get("level", "normal")) == "extortion"
		if f.isVassalOfPlayer and (s.empire.activeDecree == "vassal_levy" or extortion_tax):
			if s.empire.activeDecree == "vassal_levy":
				f.vassalLoyalty -= 2
			if extortion_tax:
				f.vassalLoyalty -= 1
			if f.vassalLoyalty <= 0:
				f.isVassalOfPlayer = false
				f.hasAlliance = false
				f.hasTradePact = false
				f.hasScoutTransit = false
				f.nonAggressionMonths = 0
				f.discovered = true
				f.atWarWithPlayer = true
				f.tributeGold = 0
				urgent.append(f.name+"拒绝纳贡，举兵反叛")
		update_relation(f)
		var expand_note := TR.step_npc_expansion(s, f, index)
		var f_legions = s.legions.filter(func(l): return l.ownerId == f.id)
		if f_legions.is_empty():
			var new_army = M.new_legion("army-"+f.id,f.shortName+"新军",f.id,f.capitalHexId,{"light_infantry":18})
			s.legions.append(new_army)
			f_legions = [new_army]
		if int(s.turn) >= 8 and (f.tier in ["kingdom","empire"] or count >= 6) and f_legions.size() < 2 and int(f.treasury) >= 80:
			var flank = M.new_legion("flank-"+f.id,f.shortName+"游骑",f.id,f.capitalHexId,{"cavalry":12,"archer":10,"light_infantry":10})
			f.treasury -= 60
			s.legions.append(flank)
			f_legions.append(flank)
		if int(s.turn) >= 12 and f.tier == "empire" and f_legions.size() < 3 and int(f.treasury) >= 100:
			var third = M.new_legion("third-"+f.id,f.shortName+"巡洋铁骑",f.id,f.capitalHexId,{"cavalry":15,"heavy_infantry":15,"archer":10})
			f.treasury -= 70
			s.legions.append(third)
			f_legions.append(third)
		var cap_per_legion = mini(360, 140 + count*14 + mini(100, int(s.turn)*2))
		for army in f_legions:
			var recruits = maxi(0,min(4+floori(roll_fn.call()*6),floori(f.treasury/2.0),cap_per_legion-army.size))
			var unit_pick = _npc_pick_unit(f, int(s.turn), roll_fn)
			army.units[unit_pick] += recruits
			f.treasury -= recruits*2
			army.merge(M.recalculate_legion(army,s),true)
			var dest = _step(graph,f,army,roll_fn,s)
			if dest and dest.ownerId != f.id:
				var rival = C.lookup(s.factions,dest.ownerId)
				var result = invade(s,army,dest,roll_fn)
				f.lastMoveNote = ("与"+rival.shortName+"交锋，" if rival else "")+result.summary
			elif dest:
				army.hexId = dest.id
				f.lastMoveNote = "向"+dest.name+"调防"
			else: f.lastMoveNote = "在首府补充%d名士兵" % recruits
		if not expand_note.is_empty(): f.lastMoveNote += "，" + expand_note
		if not f.atWarWithPlayer and f.opinion >= 20 and roll_fn.call() < 0.5:
			f.opinion = mini(100,f.opinion+1)
			f.lastMoveNote += "，商队如期抵达" if f.hasTradePact else "，遣使商议通商"
		var note = f.name+"："+f.lastMoveNote
		if f.atWarWithPlayer: urgent.append(note)
		else: news.append(note)
	_step_border_raids(s, graph, roll_fn, urgent)
	_step_raiders_month(s, graph, roll_fn, urgent)
	s.legions = s.legions.map(func(l): return M.stats(l,s,alchemy))
	for f in s.factions: f.powerRating = M.get_total_army_size(s,f.id)
	var offset = int(s.turn)%maxi(1,news.size())
	var changes = (urgent+news.slice(offset)+news.slice(0,offset)).slice(0,5)
	if changes.size()<2: changes.append("各地驻军换防，尚有%d个外邦存续" % s.factions.filter(func(f): return f.alive).size())
	if changes.size()<2: changes.append("诸国皆已降服，边境战事平息")
	return changes
