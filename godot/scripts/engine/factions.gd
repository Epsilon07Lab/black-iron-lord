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

static func invade(s,army,target,roll):
	var defenders = s.legions.filter(func(l): return l.hexId == target.id and l.ownerId != army.ownerId and l.size)
	var local = E.calculate_district_bonuses(s).defenseByHex.get(target.id,0) if target.ownerId == "player" else 0
	var bonus = local + (60 if target.nodeType == "fortress" else 0)
	var reports = []
	if not defenders and (target.garrisonPower or local): defenders.append(null)
	for enemy in defenders:
		var defense = {}
		if enemy:
			defense = enemy.duplicate()
			defense.leadership = M.leadership(enemy,s)
			defense.season = s.season
			if enemy.ownerId == "player" and army.units.mage and s.empire.activeDecree == "arcane_inquisition":
				defense.ward = 1.2
		var battle = M.resolve_combat(army,defense,target.terrain,bonus+target.garrisonPower,roll)
		reports.append(battle.summary)
		M.apply_losses(army,battle.attackerLosses,battle.attackerMoraleDelta)
		if enemy:
			M.apply_losses(enemy,battle.defenderLosses,battle.defenderMoraleDelta)
			if battle.won: _retreat(s,enemy,target)
			else: enemy.merge(M.recalculate_legion(enemy,s),true)
			if not enemy.size: s.legions.erase(enemy)
		if not army.size: s.legions.erase(army)
		if not battle.won: return {"won":false,"summary":"；".join(reports)}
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
