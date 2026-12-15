class_name FactionsEngine
extends RefCounted

const C = preload("constants.gd")
const H = preload("hex_map.gd")
const M = preload("military.gd")
const E = preload("economy.gd")

static func create_initial_factions(faction_capitals: Dictionary) -> Array:
	var factions = []
	for seat in C.SEATS:
		var friendly = seat[7] == "mercantile"
		var f = {"id":seat[0],"name":seat[1],"shortName":seat[2],"color":seat[3],"race":seat[4],
			"tier":seat[5],"leaderName":seat[6],"personality":seat[7],"capitalHexId":faction_capitals[seat[0]],
			"alive":true,"opinion":25 if friendly else (-25 if seat[0]=="death" else 0),
			"atWarWithPlayer":false,"hasTradePact":false,"hasAlliance":false,"isVassalOfPlayer":false,
			"vassalLoyalty":0,"tributeGold":0,"treasury":120,"powerRating":50,"lastMoveNote":"整备守军"}
		update_relation(f)
		factions.append(f)
	return factions

static func create_initial_npc_legions(factions: Array, hexes: Array) -> Array:
	var armies = []
	var context = {"season":"spring","factions":factions,"roster":[]}
	for f in factions:
		if not H.find_hex(hexes,f.capitalHexId): continue
		var army = M.new_legion("army-"+f.id,f.shortName+"卫队",f.id,f.capitalHexId,
			{"light_infantry":30,"archer":10,"spearman":10})
		army = M.recalculate_legion(army,context)
		army.movesLeft = army.mobility
		armies.append(army)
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

static func _owner_name(s,owner_id):
	if owner_id == null or str(owner_id) == "": return "无主之地"
	if owner_id == "player": return str(s.get("manorName","领主"))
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

static func _battle_modifiers(target,local,ward_applied):
	var mods = []
	var terrain_bonus = M.TERRAIN.get(target.terrain,0)
	if terrain_bonus: mods.append({"key":"terrain","terrain":str(target.terrain),"value":terrain_bonus})
	if target.nodeType == "fortress": mods.append({"key":"fortress","value":60})
	if local: mods.append({"key":"localDefense","value":local})
	if target.garrisonPower: mods.append({"key":"garrison","value":target.garrisonPower})
	if ward_applied: mods.append({"key":"arcaneWard","value":1.2})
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
	report.occupied = report.ownerBefore != report.ownerAfter
	report.kind = "occupation" if report.defenders.is_empty() else "battle"

static func _append_report(s,report):
	if not s.get("battleReports",[]) is Array: s["battleReports"] = []
	s.battleReports.append(report)

static func invade(s,army,target,roll):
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
			if enemy.ownerId == "player" and army.units.mage and s.empire.activeDecree == "arcane_inquisition":
				defense.ward = 1.2
		var entry = _new_defender_entry(s,target,enemy) if tracked else null
		var mods = _battle_modifiers(target,local,defense.get("ward",1.0)>1.0) if tracked else []
		var battle = M.resolve_combat(army,defense,target.terrain,bonus+target.garrisonPower,roll)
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
	if target.ownerId == "player":
		s.legions = s.legions.filter(func(l): return l.hexId != target.id or l.ownerId != "player" or l.size > 0)
		target.districtId = null
	var former = C.lookup(s.factions,target.ownerId)
	army.hexId = target.id
	target.ownerId = army.ownerId
	target.garrisonPower = 0
	# Only a displaced capital needs a replacement, in map order.
	if former and former.capitalHexId == target.id:
		var seat = C.lookup(s.hexes,former.id,"ownerId")
		if seat: former.capitalHexId = seat.id
		else: eliminate(s,former)
	reports.append(army.name+"占领"+target.name)
	if tracked:
		_finalize_report(s,report,army,target)
		_append_report(s,report)
	return {"won":true,"summary":"；".join(reports)}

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

static func _step(graph,f,army,roll):
	var dest = null
	if f.atWarWithPlayer:
		dest = _first(graph,army,"player","neutral")
		if not dest: dest = _first(graph,army,"player","all")
	if not dest and f.personality == "expansionist" and roll.call() < 0.2: dest = _first(graph,army,"rival")
	if not dest: dest = _first(graph,army,"neutral")
	if not dest and roll.call() < 0.55: dest = _first(graph,army,"rival")
	if dest: return dest
	var patrol = graph[army.hexId].filter(func(h): return h.ownerId == f.id)
	var pick = floori(roll.call()*patrol.size())
	return patrol[pick] if patrol else null

static func step_factions_month(state: Dictionary, roll_fn: Callable) -> Array:
	var s = state
	var news = []
	var urgent = []
	var graph = _neighbors(s.hexes)
	var alchemy = E.calculate_district_bonuses(s).alchemy > 0
	for f in s.factions:
		if not f.alive: continue
		var count = 0
		for h in s.hexes:
			if h.ownerId == f.id: count += 1
		if not count: continue
		f.treasury += 12+count*4
		if s.empire.activeDecree == "mercantile_charter": f.opinion += 1
		if s.empire.activeDecree == "vassal_levy" and f.isVassalOfPlayer:
			f.vassalLoyalty -= 2
			if f.vassalLoyalty <= 0:
				f.isVassalOfPlayer = false
				f.hasAlliance = false
				f.hasTradePact = false
				f.atWarWithPlayer = true
				f.tributeGold = 0
				urgent.append(f.name+"拒绝纳贡，举兵反叛")
		update_relation(f)
		var army = C.lookup(s.legions,f.id,"ownerId")
		if not army:
			army = M.new_legion("army-"+f.id,f.shortName+"新军",f.id,f.capitalHexId,{"light_infantry":18})
			s.legions.append(army)
		var recruits = maxi(0,min(4+floori(roll_fn.call()*5),floori(f.treasury/2.0),120+count*10-army.size))
		army.units["spearman" if roll_fn.call()<0.5 else "light_infantry"] += recruits
		f.treasury -= recruits*2
		army.merge(M.recalculate_legion(army,s),true)
		var dest = _step(graph,f,army,roll_fn)
		if dest and dest.ownerId != f.id:
			var rival = C.lookup(s.factions,dest.ownerId)
			var result = invade(s,army,dest,roll_fn)
			f.lastMoveNote = ("与"+rival.shortName+"交锋，" if rival else "")+result.summary
		elif dest:
			army.hexId = dest.id
			f.lastMoveNote = "向"+dest.name+"调防"
		else: f.lastMoveNote = "在首府补充%d名士兵" % recruits
		if not f.atWarWithPlayer and f.opinion >= 20 and roll_fn.call() < 0.5:
			f.opinion = mini(100,f.opinion+1)
			f.lastMoveNote += "，商队如期抵达" if f.hasTradePact else "，遣使商议通商"
		var note = f.name+"："+f.lastMoveNote
		if f.atWarWithPlayer: urgent.append(note)
		else: news.append(note)
	s.legions = s.legions.map(func(l): return M.stats(l,s,alchemy))
	for f in s.factions: f.powerRating = M.get_total_army_size(s,f.id)
	var offset = int(s.turn)%maxi(1,news.size())
	var changes = (urgent+news.slice(offset)+news.slice(0,offset)).slice(0,5)
	if changes.size()<2: changes.append("各地驻军换防，尚有%d个外邦存续" % s.factions.filter(func(f): return f.alive).size())
	if changes.size()<2: changes.append("诸国皆已降服，边境战事平息")
	return changes
