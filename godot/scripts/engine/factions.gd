class_name FactionsEngine
extends RefCounted

const C = preload("constants.gd")
const H = preload("hex_map.gd")
const M = preload("military.gd")
const E = preload("economy.gd")
const TR = preload("territory.gd")
const W = preload("war.gd")
const Tech = preload("tech.gd")
const DIFFICULTY = preload("game_difficulty.gd")

static func create_initial_factions(faction_capitals: Dictionary, player_race: String = "human") -> Array:
	var factions = []
	var tier_treasury := {"empire": 320, "kingdom": 200, "duchy": 150, "lord": 120, "tribe": 120}
	var pers_base := {"mercantile": 15, "diplomatic": 5, "defensive": 0, "expansionist": -5, "zealot": -10}
	var race_row: Dictionary = C.RACE_DIPLOMACY_MATRIX.get(player_race, C.RACE_DIPLOMACY_MATRIX["human"])
	for seat in C.SEATS + C.EXTRA_SEATS:
		var fid := str(seat[0])
		if not faction_capitals.has(fid):
			continue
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
			"vassalLoyalty":0,"tributeGold":0,"vassalContract":C.default_vassal_contract(),"treasury":int(tier_treasury.get(tier, 120)),"powerRating":50,"lastMoveNote":"整备守军","tech":Tech.npc_default(tier)}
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

static func _flank_name(f: Dictionary) -> String:
	return "游骑" if Tech.npc_can_field(f, "cavalry") else "前锋"

static func create_initial_npc_legions(factions: Array, hexes: Array) -> Array:
	var armies = []
	var context = {"season":"spring","factions":factions,"roster":[]}
	for f in factions:
		if not H.find_hex(hexes,f.capitalHexId): continue
		var tier := str(f.get("tier", "lord"))
		if tier == "empire":
			var main_army = M.new_legion("army-"+f.id,f.shortName+"禁卫军",f.id,f.capitalHexId,
				_muster(f,{"heavy_infantry":40,"archer":25,"spearman":25,"cavalry":20}),true)
			main_army = M.recalculate_legion(main_army,context)
			main_army.movesLeft = main_army.mobility
			armies.append(main_army)
			var guard_hex := _pick_guard_hex_id(str(f.id), str(f.capitalHexId), hexes)
			var guard_army = M.new_legion("guard-"+f.id,f.shortName+"边防军",f.id,guard_hex,
				_muster(f,{"volley_infantry":35,"heavy_infantry":20,"archer":25}))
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
			var flank_army = M.new_legion("flank-"+f.id,f.shortName+_flank_name(f),f.id,flank_hex,
				_muster(f,{"cavalry":15,"archer":15,"light_infantry":15}))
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
	W.update_relation(f)

static func eliminate(s,f):
	W.eliminate(s,f)

# 战报记录的地块归属：被占领时为占领方，无主为 null
static func _ctrl(h):
	var c := W.controller_of(h)
	return null if c.is_empty() else c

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
		"attacker":{"ownerId":str(army.ownerId),"race":_owner_race(s,str(army.ownerId)),"ownerName":_owner_name(s,army.ownerId),"legionId":str(army.id),
			"legionName":str(army.name),"isPlayer":army.ownerId=="player","startUnits":_units_copy(army.units),
			"startSize":M.size_of(army.units),"losses":C.empty_units(),"lossTotal":0,
			"moraleBefore":int(army.morale),"moraleAfter":int(army.morale),"moraleDelta":0,"survived":true},
		"defenders":[],"engagements":[],"attackerWon":false,"occupied":false,
		"ownerBefore":_ctrl(target),"ownerBeforeName":_owner_name(s,_ctrl(target)),
		"ownerAfter":_ctrl(target),"ownerAfterName":_owner_name(s,_ctrl(target))}

static func _new_defender_entry(s,target,enemy):
	if enemy == null:
		return {"type":"garrison","ownerId":target.ownerId,"ownerName":_owner_name(s,target.ownerId),
			"isPlayer":target.ownerId=="player","legionId":"","legionName":"本地守军",
			"startUnits":C.empty_units(),"startSize":0,"losses":C.empty_units(),"lossTotal":0,
			"moraleBefore":0,"moraleAfter":0,"moraleDelta":0,"destroyed":false,"retreated":false,"defeated":false}
	return {"type":"legion","ownerId":str(enemy.ownerId),"race":_owner_race(s,str(enemy.ownerId)),"ownerName":_owner_name(s,enemy.ownerId),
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
	if int(battle.get("attackerScreenPct", 0)) <= -1:
		mods.append({"key":"attackerScreen","value":int(battle.attackerScreenPct)})
	if not def_units.is_empty():
		var cs = M.counter_summary(att_units,def_units,str(battle.get("attackerRace","")),str(battle.get("defenderRace","")))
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
		if int(battle.get("defenderScreenPct", 0)) <= -1:
			mods.append({"key":"defenderScreen","value":int(battle.defenderScreenPct)})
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
		"attackerOrgLoss":int(battle.attackerOrgLoss),"defenderOrgLoss":int(battle.defenderOrgLoss),
		"modifiers":mods}

static func _finalize_report(s,report,army,target):
	var loss = _loss_since(report.attacker.startUnits,army.units)
	report.attacker.losses = loss.units
	report.attacker.lossTotal = loss.total
	report.attacker.moraleAfter = clampi(int(army.morale),0,100)
	report.attacker.moraleDelta = report.attacker.moraleAfter-int(report.attacker.moraleBefore)
	report.attacker.survived = M.size_of(army.units) > 0
	report.attackerWon = report.engagements.all(func(e): return bool(e.won))
	report.ownerAfter = _ctrl(target)
	report.ownerAfterName = _owner_name(s,report.ownerAfter)
	report.occupied = report.ownerBefore != report.ownerAfter and report.ownerAfter == army.ownerId
	report.kind = "occupation" if report.defenders.is_empty() else "battle"

static func _append_report(s,report):
	if not s.get("battleReports",[]) is Array: s["battleReports"] = []
	s.battleReports.append(report)

static func invade(s,army,target,roll,ambushed: bool = false,amphibious: bool = false):
	var defenders = s.legions.filter(func(l): return l.hexId == target.id and l.ownerId != army.ownerId and l.size)
	var def_id := W.controller_of(target)
	var local = E.calculate_district_bonuses(s).defenseByHex.get(target.id,0) if def_id == "player" else 0
	var bonus = local + (60 if target.nodeType == "fortress" else 0)
	var reports = []
	if not defenders and (target.garrisonPower or local): defenders.append(null)
	var fought: bool = not defenders.is_empty()
	var tracked = army.ownerId == "player" or target.ownerId == "player" or def_id == "player"
	var report = _new_report(s,army,target) if tracked else null
	for enemy in defenders:
		var defense = {}
		if enemy:
			defense = enemy.duplicate()
			defense.leadership = M.leadership(enemy,s)
			defense.season = s.season
			defense["race"] = _owner_race(s, str(enemy.ownerId))
			if enemy.ownerId == "player": defense["militiaOrgPct"] = M.Tech.bonus(s, "militiaOrgPct")
			if enemy.ownerId == "player" and army.units.mage and s.empire.activeDecree == "arcane_inquisition":
				defense.ward = 1.2
		var use_ambush = ambushed and army.ownerId == "player"
		if use_ambush:
			defense["ambush"] = true
		var att_ctx = army.duplicate()
		att_ctx["race"] = _owner_race(s, str(army.ownerId))
		if army.ownerId == "player": att_ctx["militiaOrgPct"] = M.Tech.bonus(s, "militiaOrgPct")
		if amphibious and army.ownerId == "player":
			att_ctx["amphibious"] = true
		var att_units_before = _units_copy(army.units) if tracked else {}
		var def_units_before = _units_copy(enemy.units) if (tracked and enemy) else {}
		var entry = _new_defender_entry(s,target,enemy) if tracked else null
		var battle = M.resolve_combat(att_ctx,defense,target.terrain,bonus+target.garrisonPower,roll)
		var mods = _battle_modifiers(target,local,defense.get("ward",1.0)>1.0,att_units_before,def_units_before,battle,use_ambush) if tracked else []
		reports.append(battle.summary)
		M.apply_losses(army,battle.attackerLosses,battle.attackerMoraleDelta,battle.attackerOrgLoss)
		if enemy:
			M.apply_losses(enemy,battle.defenderLosses,battle.defenderMoraleDelta,battle.defenderOrgLoss)
			if battle.won: _retreat(s,enemy,target)
			else: enemy.merge(M.recalculate_legion(enemy,s),true)
			if not enemy.size: s.legions.erase(enemy)
		if not army.size: s.legions.erase(army)
		if tracked:
			report.defenders.append(entry)
			report.engagements.append(_new_engagement(enemy,battle,mods))
			_finish_defender_entry(entry,enemy,battle)
		if not battle.won:
			W.record_battle(s,str(army.ownerId),def_id,false)
			if tracked:
				_finalize_report(s,report,army,target)
				_append_report(s,report)
			return {"won":false,"summary":"；".join(reports)}
		army.merge(M.recalculate_legion(army,s),true)
		target.garrisonPower = 0
	if fought: W.record_battle(s,str(army.ownerId),def_id,true)
	# 无主地块与游匪营寨只被肃清（须另建哨站）；交战敌方领土记为占领，归属待和谈兑现
	var verb := W.on_capture(s,str(army.ownerId),target)
	army.hexId = target.id
	target.garrisonPower = 0
	reports.append(army.name+verb+target.name)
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
	var def_id := W.controller_of(target)
	var local = E.calculate_district_bonuses(s).defenseByHex.get(target.id, 0) if def_id == "player" else 0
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
			"race": str(s.race),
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
		"ownerBefore": _ctrl(target),
		"ownerBeforeName": _owner_name(s, _ctrl(target)),
		"ownerAfter": _ctrl(target),
		"ownerAfterName": _owner_name(s, _ctrl(target)),
	}

	var alive_attackers: Array = attackers.duplicate()
	var won_all := true
	for enemy in defenders:
		if alive_attackers.is_empty():
			won_all = false
			break
		var att_ctx := M.build_joint_attacker(alive_attackers, s, alchemy, target)
		att_ctx["race"] = _owner_race(s, str((alive_attackers[0] as Dictionary).get("ownerId", "player")))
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
			M.apply_losses(al, dist_losses[i], battle.attackerMoraleDelta, battle.attackerOrgLoss)
			if int(al.size) <= 0:
				s.legions.erase(al)
			else:
				al.merge(M.recalculate_legion(al, s), true)
				next_alive.append(al)
		alive_attackers = next_alive
		if enemy:
			M.apply_losses(enemy, battle.defenderLosses, battle.defenderMoraleDelta, battle.defenderOrgLoss)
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
		if not report.defenders.is_empty(): W.record_battle(s, "player", def_id, true)
		var verb := W.on_capture(s, "player", target)
		target.garrisonPower = 0
		reports.append(str(joint_init.name) + verb + str(target.name))
	elif not report.defenders.is_empty():
		W.record_battle(s, "player", def_id, false)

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
	report.ownerAfter = _ctrl(target)
	report.ownerAfterName = _owner_name(s, report.ownerAfter)
	report.occupied = report.ownerBefore != report.ownerAfter and report.ownerAfter == "player"
	report.kind = "occupation" if report.defenders.is_empty() else "battle"
	_append_report(s, report)
	return {"won": won_all, "summary": "；".join(reports)}

# 陆地邻格查询：按需计算并缓存，寻路只触及少数地块，不必每月为全图建表
static func _graph(index: Dictionary) -> Dictionary:
	return {"index":index, "near":{}}

static func _near(graph: Dictionary, id) -> Array:
	var near: Dictionary = graph.near
	if near.has(id): return near[id]
	var out := []
	var here: Dictionary = graph.index.get(id, {})
	if not here.is_empty() and here.terrain != "ocean":
		for nid in H.get_neighbor_ids(here.q, here.r):
			var h: Dictionary = graph.index.get(nid, {})
			if not h.is_empty() and h.terrain != "ocean": out.append(h)
	near[id] = out
	return out

# 每片海域编号 {海格: 编号}，用来排除只通内湖的岸边。海陆不变，整月共用
static func _seas(graph: Dictionary) -> Dictionary:
	if graph.has("seas"): return graph.seas
	var seas := {}
	var label := 0
	for start in graph.index:
		if seas.has(start) or graph.index[start].terrain != "ocean": continue
		label += 1
		seas[start] = label
		var queue := [start]
		var i := 0
		while i < queue.size():
			var here: Dictionary = graph.index[queue[i]]
			i += 1
			for nid in H.get_neighbor_ids(here.q, here.r):
				if not seas.has(nid) and graph.index.get(nid, {}).get("terrain", "") == "ocean":
					seas[nid] = label
					queue.append(nid)
	graph["seas"] = seas
	return seas

# 领土被海水或他国隔开时，各片之间的渡海航线 {岸边地块: [对岸本国登陆点]}；领土连成一片则为空
static func _ferries(graph: Dictionary, land: Array, fid: String) -> Dictionary:
	var part := {}
	var parts := 0
	for h in land:
		if part.has(h.id) or W.controller_of(h) != fid or h.terrain == "ocean": continue
		parts += 1
		part[h.id] = parts
		var queue := [h.id]
		var i := 0
		while i < queue.size():
			for n in _near(graph, queue[i]):
				if not part.has(n.id) and W.controller_of(n) == fid:
					part[n.id] = parts
					queue.append(n.id)
			i += 1
	if parts < 2: return {}
	var seas := _seas(graph)
	var coasts := {}
	var landings := {}
	for id in part:
		var h: Dictionary = graph.index[id]
		for nid in H.get_neighbor_ids(h.q, h.r):
			if not seas.has(nid): continue
			var sea: int = seas[nid]
			if not coasts.has(id): coasts[id] = {}
			coasts[id][sea] = true
			if not landings.has(sea): landings[sea] = {}
			# 每片领土在每片海域取一处登陆点，优先港口
			var at: Dictionary = landings[sea].get(part[id], {})
			if at.is_empty() or (h.nodeType == "port" and at.nodeType != "port"): landings[sea][part[id]] = h
	var out := {}
	for id in coasts:
		var over := []
		for sea in coasts[id]:
			for p in landings[sea]:
				if p != part[id]: over.append(landings[sea][p])
		if not over.is_empty(): out[id] = over
	return out

# 地块按所有者分组，保持地图次序。各国行动期间只有无主与游匪地块会易主，整月可共用
static func _lands_by_owner(s: Dictionary) -> Dictionary:
	var out := {}
	for h in s.hexes:
		if h.ownerId == null: continue
		if out.has(h.ownerId): out[h.ownerId].append(h)
		else: out[h.ownerId] = [h]
	return out

# 他方军团在各地块的总兵力
static func _foreign_strength(s: Dictionary, owner_id: String) -> Dictionary:
	var out := {}
	for l in s.get("legions", []):
		if str(l.ownerId) != owner_id: out[l.hexId] = int(out.get(l.hexId, 0)) + int(l.size)
	return out

# Breadth-first search through own or neutral land. Each visited cell remembers the first move on its path.
# goal(地块, 实控方) 判定终点，返回途中第一步。foes 中兵力超过本军两倍的地块绕行；home_only 时只走己方土地
static func _seek(graph: Dictionary, army: Dictionary, goal: Callable, foes: Dictionary = {}, home_only := false, reach := -1):
	var limit := reach if reach >= 0 else int(army.size) * 2
	var queue = [army.hexId]
	var first = {army.hexId:null}
	var ferries: Dictionary = graph.get("ferries", {})
	var i = 0
	while i < queue.size():
		var id = queue[i]
		i += 1
		for h in _near(graph, id) + ferries[id] if ferries.has(id) else _near(graph, id):
			if first.has(h.id): continue
			var ctrl := W.controller_of(h)
			if ctrl != army.ownerId and int(foes.get(h.id, 0)) > limit: continue
			first[h.id] = first[id] if first[id] else h
			if goal.call(h, ctrl): return first[h.id]
			if ctrl == army.ownerId or (ctrl.is_empty() and not home_only): queue.append(h.id)
	return null

# 处于外交博弈、尚未开战的对手
static func _play_rivals(s: Dictionary, fid: String) -> Dictionary:
	var out := {}
	for w in W.wars(s):
		if str(w.get("phase", "")) != "play": continue
		var side := W.side_of(s, w, fid)
		if side.is_empty(): continue
		for id in W.side_ids(s, w, "defender" if side == "attacker" else "attacker"): out[id] = true
	return out

# 该国参与的战争中须夺取或收复的地块
static func _war_goals(s: Dictionary, fid: String, land: Array) -> Dictionary:
	var out := {}
	for w in W.wars(s):
		if str(w.get("phase", "")) == "war" and not W.side_of(s, w, fid).is_empty():
			for id in w.goal.get("hexIds", []): out[id] = true
	for h in land:
		if h.get("occupierId") != null: out[h.id] = true
	return out

# 与对手实控地相邻的本国地块，供集结布防
static func _border_posts(graph: Dictionary, land: Array, fid: String, rivals: Dictionary) -> Dictionary:
	var out := {}
	if rivals.is_empty(): return out
	for h in land:
		if W.controller_of(h) == fid and _near(graph, h.id).any(func(n): return rivals.has(W.controller_of(n))): out[h.id] = true
	return out

# 本月去向，返回当前所在地块表示原地驻守。战时进攻最近的交战方实控地块（含己方失地，游骑优先袭扰无人驻守的玩家地块），
# 敌军悬殊则另寻弱处或退守本土；博弈期在本土向边境集结；平时肃清扩张目标或巡防
static func _step(graph: Dictionary, f: Dictionary, army: Dictionary, roll: Callable, s: Dictionary, enemies: Dictionary, rivals: Dictionary, goals: Dictionary = {}, posts: Dictionary = {}):
	var fid := str(f.id)
	var here: Dictionary = graph.index.get(army.hexId, {})
	var at_home := W.controller_of(here) == fid
	var is_home := func(_h, ctrl): return ctrl == fid
	var foes := _foreign_strength(s, fid)
	# 邻近友军可以接连进攻同一处，合力足够时不必绕行
	var reach := int(army.size) * 2
	var group := 0
	for l in s.legions:
		if l.ownerId == fid and H.hex_distance(graph.index[l.hexId], here) <= 2: group += int(l.size)
	reach = maxi(reach, group)
	var dest = null
	if not enemies.is_empty():
		if enemies.has("player") and str(army.id).begins_with("flank-"):
			var guarded := {}
			for l in s.legions:
				if l.ownerId == "player" and int(l.size) > 0: guarded[l.hexId] = true
			dest = _seek(graph, army, func(h, ctrl): return ctrl == "player" and not guarded.has(h.id), foes)
		var is_enemy := func(_h, ctrl): return enemies.has(ctrl)
		# 先收复失地、夺取战争目标，各军团因此汇向同一处；途中不绕过身旁打得过的敌人
		if not dest and not goals.is_empty():
			dest = _seek(graph, army, func(h, ctrl): return goals.has(h.id) and enemies.has(ctrl), foes, false, reach)
			if dest and not enemies.has(W.controller_of(dest)) and _near(graph, army.hexId).any(func(h): return enemies.has(W.controller_of(h)) and int(foes.get(h.id, 0)) <= reach): dest = null
		if not dest: dest = _seek(graph, army, is_enemy, foes, false, reach)
		if not dest and _seek(graph, army, is_enemy) != null:
			return here if at_home else _seek(graph, army, is_home, foes)
	elif not rivals.is_empty():
		if posts.has(here.id): dest = here
		elif not posts.is_empty(): dest = _seek(graph, army, func(h, _ctrl): return posts.has(h.id), {}, true)
	var expand_id = f.get("expandTargetHexId", null)
	if not dest and rivals.is_empty() and expand_id != null: dest = _seek(graph, army, func(h, _ctrl): return h.id == expand_id, foes)
	if dest: return dest
	var patrol = _near(graph, army.hexId).filter(func(h): return W.controller_of(h) == fid)
	var pick = floori(roll.call()*patrol.size())
	return patrol[pick] if patrol else null

# 王国疆域达到此数即可供养第三支军团，帝国不限
const NPC_THIRD_LEGION_LAND := 24

# 军团 id 按编号取首个空缺，主力覆灭后补建时不与现存偏师重号
static func _free_slot(f: Dictionary, armies: Array, slots: Array) -> String:
	for slot in slots:
		if C.lookup(armies, slot + f.id).is_empty(): return slot + f.id
	return slots[0] + f.id

# 电脑国家征兵的偏好权重；基础兵种随新型号出现而减少，火炮不超过全军两成
const NPC_UNIT_WEIGHTS := {"light_infantry":4.0, "heavy_infantry":3.0, "spearman":2.5, "volley_infantry":5.0, "jager":2.0,
	"trench_grenadier":3.0, "heavy_armor":2.0, "cavalry":2.0, "dragoon":1.5, "knight":1.5, "lancer":1.5, "archer":3.0, "mage":2.0,
	"field_gun":2.0, "horse_gun":1.5, "canister_gun":1.5, "artillery":1.5, "special":1.5}
const NPC_OUTDATED_BY := {"light_infantry":"volley_infantry", "heavy_infantry":"volley_infantry", "spearman":"volley_infantry",
	"archer":"volley_infantry", "field_gun":"horse_gun"}

static func _npc_pick_unit(f: Dictionary, army: Dictionary, turn: int, roll_fn: Callable) -> String:
	var guns := 0
	for k in C.GUN_UNITS: guns += int(army.units[k])
	var mods: Dictionary = C.RACE_MODIFIERS.get(f.race, C.RACE_MODIFIERS.human)
	var pool := {}
	var total := 0.0
	for k in C.UNIT_TYPES:
		if not NPC_UNIT_WEIGHTS.has(k) or not Tech.npc_can_field(f, k): continue
		# 开局几个月只补基础兵员
		if turn < 9 and (k == "heavy_infantry" or k in C.HORSE_UNITS): continue
		if k in C.GUN_UNITS and guns * 5 >= int(army.size): continue
		if k == "special" and (f.tier not in ["kingdom", "empire"] or int(f.treasury) < 40): continue
		var weight: float = NPC_UNIT_WEIGHTS[k] * M.race_attack_factor(k, C.unit_def(k, f.race), mods)
		if NPC_OUTDATED_BY.has(k) and Tech.npc_can_field(f, NPC_OUTDATED_BY[k]): weight *= 0.3
		pool[k] = weight
		total += weight
	var pick: float = roll_fn.call() * total
	for k in pool:
		pick -= pool[k]
		if pick < 0.0: return k
	return "light_infantry"

# 开局与扩编的编制：没有的兵种改为重步兵，尚未掌握的改为民兵
static func _muster(f: Dictionary, units: Dictionary) -> Dictionary:
	var out := {}
	for k in units:
		var kind: String = k if Tech.npc_can_field(f, k) else "heavy_infantry" if C.race_lacks_unit(f.race, k) else "light_infantry"
		out[kind] = int(out.get(kind, 0)) + int(units[k])
	return out

# 逐月把本土驻军换成更新的型号，每人 2 金（与征兵同价）。第三项是新型号在两者中的占比上限，留出基础兵员
const NPC_REEQUIP := [["light_infantry","volley_infantry",1.0], ["volley_infantry","trench_grenadier",0.3], ["volley_infantry","jager",0.15],
	["cavalry","lancer",0.4], ["field_gun","artillery",0.4], ["field_gun","canister_gun",0.4], ["field_gun","horse_gun",0.5]]

static func _npc_reequip(f: Dictionary, army: Dictionary, on_home_soil: bool) -> void:
	if not on_home_soil: return
	var left := mini(C.NPC_REEQUIP_PER_MONTH, maxi(0, int(f.treasury)) / 2)
	for row in NPC_REEQUIP:
		if left <= 0: return
		if not Tech.npc_can_field(f, row[1]): continue
		var old := int(army.units[row[0]])
		var fresh := int(army.units[row[1]])
		var n := mini(mini(old, left), floori((old + fresh) * float(row[2])) - fresh)
		if n <= 0: continue
		army.units[row[0]] = old - n
		army.units[row[1]] = fresh + n
		f.treasury -= n * 2
		left -= n

# 电脑国家没有物资库存，装备维护按市价的一半（约为自产成本）折成金币；付不足时战力同样下降
static func _npc_pay_gear(f: Dictionary, armies: Array) -> void:
	var need := M.gear_need(armies, f.race)
	var bill := 0
	for k in need: bill += int(need[k]) * int(C.RESOURCE_MARKET_PRICES[k])
	bill = ceili(bill * C.NPC_GEAR_COST_MULT)
	var paid := mini(bill, maxi(0, int(f.treasury)))
	f.treasury -= paid
	var pct := {}
	for k in need: pct[k] = paid * 100 / bill if bill > 0 else 100
	M.step_gear(f, pct)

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
			"race": str(s.race),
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

static func _step_border_raids(s: Dictionary, graph: Dictionary, lands: Dictionary, defense_map: Dictionary, roll_fn: Callable, urgent: Array) -> void:
	if int(s.turn) < 12: return
	for f in s.factions:
		if not f.alive or f.isVassalOfPlayer or f.hasAlliance or f.atWarWithPlayer: continue
		if int(f.get("nonAggressionMonths", 0)) > 0: continue
		if int(f.opinion) > -40: continue
		if not (f.personality in ["expansionist","zealot"] or f.id == "death"): continue
		var target_hex = null
		for h in lands.get(f.id, []):
			for nb in _near(graph, h.id):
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

static func _step_raiders_month(s: Dictionary, graph: Dictionary, lands: Dictionary, defense_map: Dictionary, roll_fn: Callable, urgent: Array) -> void:
	if not s.has("raidWarnings") or not (s.raidWarnings is Array):
		s["raidWarnings"] = []
	if int(s.turn) < 12: return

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
		for nb in _near(graph, origin_id):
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
		for h in lands.get("player", []):
			if _has_player_legion_at(s, h.id): continue
			for nb in _near(graph, h.id):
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
	var raids = []
	var promotions = []
	var index := TR.hex_index(s)
	var graph := _graph(index)
	var lands := _lands_by_owner(s)
	var counts := TR.owned_counts(s)
	# 各国行动不影响建筑与官员，本月的加成只算一次
	var bonuses: Dictionary = E.calculate_district_bonuses(s)
	var alchemy: bool = bonuses.alchemy > 0
	var fresh := {}
	var income_multiplier := DIFFICULTY.treasury_multiplier(s.get("difficulty"), s.get("difficultyScaling"), int(s.turn))
	for f in s.factions:
		if not f.alive: continue
		var land: Array = lands.get(f.id, [])
		if land.is_empty(): continue
		var count := 0
		for h in land:
			if h.get("occupierId", null) == null: count += 1
		var treasury_income: int = 12 + count * 4
		var development := int(f.get("development", 0))
		treasury_income = roundi(treasury_income * (1.0 + C.NPC_DEVELOPMENT_INCOME * development))
		if not bool(f.isVassalOfPlayer) and income_multiplier != 1.0:
			treasury_income = roundi(float(treasury_income) * income_multiplier)
		f.treasury += treasury_income
		if s.empire.activeDecree == "mercantile_charter": f.opinion += 1
		var extortion_tax := str((s.get("taxPolicy", {}) as Dictionary).get("level", "normal")) == "extortion"
		if f.isVassalOfPlayer and (s.empire.activeDecree == "vassal_levy" or extortion_tax):
			if s.empire.activeDecree == "vassal_levy":
				f.vassalLoyalty -= 2
			if extortion_tax:
				f.vassalLoyalty -= 1
		var learned := Tech.step_npc(s, f)
		update_relation(f)
		var promoted := TR.step_npc_promotion(s, f)
		if not promoted.is_empty(): promotions.append(promoted)
		var budget := {}
		var expand_note := TR.step_npc_expansion(s, f, index, counts, budget)
		if budget.has("overseas"): promotions.append(str(f.name) + expand_note)
		var f_legions = s.legions.filter(func(l): return l.ownerId == f.id)
		if f_legions.is_empty():
			var new_army = M.new_legion("army-"+f.id,f.shortName+"新军",f.id,f.capitalHexId,{"light_infantry":18})
			s.legions.append(new_army)
			f_legions = [new_army]
		if int(s.turn) >= 8 and (f.tier in ["kingdom","empire"] or count >= 6) and f_legions.size() < 2 and int(f.treasury) >= 80:
			var flank = M.new_legion(_free_slot(f,f_legions,["flank-","third-","army-"]),f.shortName+_flank_name(f),f.id,f.capitalHexId,_muster(f,{"cavalry":12,"archer":10,"light_infantry":10}))
			f.treasury -= 60
			s.legions.append(flank)
			f_legions.append(flank)
		var wants_third: bool = f.tier == "empire" or (f.tier == "kingdom" and int(counts.get(f.id, 0)) >= NPC_THIRD_LEGION_LAND)
		if int(s.turn) >= 12 and wants_third and f_legions.size() < 3 and int(f.treasury) >= 100:
			var third = M.new_legion(_free_slot(f,f_legions,["third-","flank-","army-"]),f.shortName+("巡洋铁骑" if Tech.npc_can_field(f,"cavalry") else "巡洋铁卫"),f.id,f.capitalHexId,_muster(f,{"cavalry":15,"heavy_infantry":15,"archer":10}))
			f.treasury -= 70
			s.legions.append(third)
			f_legions.append(third)
		_npc_pay_gear(f, f_legions)
		var cap_per_legion = mini(360, 140 + count*14 + mini(100, int(s.turn)*2)) + C.NPC_DEVELOPMENT_LEGION_CAP * development
		var enemies := W.enemies_of(s, str(f.id))
		var rivals := _play_rivals(s, str(f.id)) if enemies.is_empty() else {}
		var plan := TR.plan_of(f)
		var staging: Dictionary = {plan.target: true} if enemies.is_empty() and rivals.is_empty() and plan.get("goal", "") in ["conquer", "defend"] else {}
		var goals := _war_goals(s, str(f.id), land) if not enemies.is_empty() else {}
		var posts := _border_posts(graph, land, str(f.id), rivals if not rivals.is_empty() else staging)
		# 平时先凑够建据点的钱，余款才征兵，免得小国的收入全被养兵耗尽
		var saving := int(budget.get("saving", 0)) if enemies.is_empty() else 0
		graph["ferries"] = _ferries(graph, land, str(f.id)) if int(f.treasury) >= C.PORT_TRANSFER_GOLD_COST else {}
		for army in f_legions:
			var recruits = maxi(0,min(4+floori(roll_fn.call()*6),floori((f.treasury-saving)/2.0),cap_per_legion-army.size))
			var unit_pick = _npc_pick_unit(f, army, int(s.turn), roll_fn)
			army.units[unit_pick] += recruits
			f.treasury -= recruits*2
			if saving == 0: _npc_reequip(f, army, W.controller_of(index.get(army.hexId, {})) == f.id)
			army.merge(M.recalculate_legion(army,s),true)
			fresh[army.id] = fresh.get(army.id, true)
			var dest = _step(graph,f,army,roll_fn,s,enemies,staging if rivals.is_empty() and not str(army.id).begins_with("army-") else rivals,goals,posts)
			if dest and W.controller_of(dest) != str(f.id):
				var rival = C.lookup(s.factions,W.controller_of(dest))
				var result = invade(s,army,dest,roll_fn)
				if not result.won: fresh[army.id] = false
				f.lastMoveNote = ("与"+rival.shortName+"交锋，" if rival else "")+result.summary
			elif dest and dest.id == army.hexId: f.lastMoveNote = "在%s集结备战" % dest.name
			elif dest:
				var by_sea := H.hex_distance(index[army.hexId], dest) > 1
				if by_sea: f.treasury -= mini(int(f.treasury), C.PORT_TRANSFER_GOLD_COST)
				army.hexId = dest.id
				f.lastMoveNote = ("渡海调防至" if by_sea else "向")+dest.name+("" if by_sea else "调防")
			else: f.lastMoveNote = "在首府补充%d名士兵" % recruits
		if not expand_note.is_empty(): f.lastMoveNote += "，" + expand_note
		if not learned.is_empty(): f.lastMoveNote += "，学会" + Tech.tech_name(learned)
		if not f.atWarWithPlayer and f.opinion >= 20 and roll_fn.call() < 0.5:
			f.opinion = mini(100,f.opinion+1)
			f.lastMoveNote += "，商队如期抵达" if f.hasTradePact else "，遣使商议通商"
		var note = f.name+"："+f.lastMoveNote
		if f.atWarWithPlayer: urgent.append(note)
		else: news.append(note)
	_step_border_raids(s, graph, lands, bonuses.defenseByHex, roll_fn, raids)
	_step_raiders_month(s, graph, lands, bonuses.defenseByHex, roll_fn, raids)
	# 本月刚核算过且未再受损的外邦军团不必重算
	s.legions = s.legions.map(func(l): return l if fresh.get(l.id, false) else M.stats(l,s,alchemy))
	for f in s.factions: f.powerRating = M.get_total_army_size(s,f.id)
	var offset = int(s.turn)%maxi(1,news.size())
	# 关乎玩家的在前（受袭先于交战国动向），其次晋升，最后例行调动；玩家消息再多也给晋升留一席
	var mine: Array = raids + urgent
	if not promotions.is_empty(): mine = mine.slice(0,4)
	var changes = (mine+promotions+news.slice(offset)+news.slice(0,offset)).slice(0,5)
	if changes.size()<2: changes.append("各地驻军换防，尚有%d个外邦存续" % s.factions.filter(func(f): return f.alive).size())
	if changes.size()<2: changes.append("诸国皆已降服，边境战事平息")
	return changes
