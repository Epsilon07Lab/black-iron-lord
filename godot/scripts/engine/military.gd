class_name MilitaryEngine
extends RefCounted

const C = preload("constants.gd")
const TERRAIN = {"mountain":40,"hills":15,"forest":10,"swamp":10,"tundra":5}

static func new_legion(id,label,owner,tile,units,imperial=false):
	return {"id":id,"name":label,"ownerId":owner,"hexId":tile,"isImperial":imperial,
		"units":C.empty_units().merged(units,true),"commanderId":null,"size":0,"attack":0,
		"defense":0,"mobility":0,"movesLeft":0,"morale":80,"upkeepGold":0,"upkeepFood":0,"upkeepMagic":0}

static func size_of(units):
	var total = 0
	for k in C.UNIT_TYPES: total += int(units.get(k,0))
	return total

static func get_total_army_size(state: Dictionary, owner_id: String = "player") -> int:
	var total = 0
	for army in state.legions:
		if army.ownerId == owner_id: total += size_of(army.units)
	return total

static func leadership(army,state):
	var person = C.lookup(state.roster,army.commanderId)
	return 1.0 + person.command*0.035 if person and not person.injuredMonthsLeft else 1.0

static func recalculate_legion(legion: Dictionary, state: Dictionary) -> Dictionary:
	return stats(legion,state,state.get("previewLedger",{}).get("consumption",{}).get("herbs",0)>0)

static func stats(army,state,alchemy):
	var player = army.ownerId == "player"
	var race = state.race if player else C.lookup(state.factions,army.ownerId).get("race")
	var mods = C.RACE_MODIFIERS.get(race,C.RACE_MODIFIERS.human)
	var mobilized = player and state.empire.activeDecree == "iron_mobilization"
	var season = C.SEASON_EFFECTS[state.season]
	var cmd_id = army.get("commanderId")
	var cmd = C.lookup(state.get("roster", []), cmd_id)
	var cmd_active = player and not cmd.is_empty() and int(cmd.get("injuredMonthsLeft", 0)) == 0
	var aleketr_cmd = cmd_active and cmd_id == "egg_char_aleketr"
	var sue_cmd = cmd_active and cmd_id == "egg_char_suethekitten"
	var dragon_seen = false
	if aleketr_cmd:
		var seen_ids: Array = state.get("seenEventIds", [])
		dragon_seen = seen_ids.has("flag:chain_dragon_covenant") or seen_ids.has("flag:chain_dragon_iron") or seen_ids.has("flag:chain_dragon_truth")
	var attack = 0.0
	var defense = 0
	var speed = 4
	var gold = 0.0
	var food = 0.0
	var magic = 0.0
	for k in C.UNIT_TYPES:
		var count = army.units.get(k,0)
		if not count: continue
		var u = C.UNIT_DEFS[k]
		var factor = mods.archery if k == "archer" else 1.0
		if k in ["mage","special"]:
			factor = mods.magic * (1.15 if player and alchemy else 1.0)
			if aleketr_cmd:
				factor *= (1.30 if dragon_seen else 1.20)
		attack += count*u.attack*factor
		defense += count*u.defense
		speed = mini(speed,u.mobility)
		gold += count*u.upkeepGold
		food += count*u.upkeepFood
		magic += count*u.upkeepMagic
	var bonus = leadership(army,state)*(1.2 if army.isImperial else 1.0)
	var result = army.duplicate(true)
	result.size = size_of(army.units)
	result.attack = roundi(attack*bonus*mods.attack*(1.12 if mobilized else 1.0))
	result.defense = roundi(defense*bonus*mods.defense)
	var mob_pen = 0 if sue_cmd else season.mobilityPenalty
	result.mobility = (maxi(1,speed-mob_pen) + (1 if sue_cmd else 0)) if result.size else 0
	result.movesLeft = mini(army.movesLeft,result.mobility)
	result.upkeepGold = ceili(gold*mods.pay*(0.9 if mobilized else 1.0)*season.supplyCostMult-1e-9)
	result.upkeepFood = ceili(food*mods.food*season.supplyCostMult-1e-9)
	result.upkeepMagic = ceili(magic*(0.70 if aleketr_cmd else 1.0)*season.supplyCostMult-1e-9)
	return result

static func _advantage(a,b):
	var pairs = 0
	for k in C.UNIT_TYPES:
		for target in C.UNIT_DEFS[k].counters: pairs += a.get(k,0)*b.get(target,0)
	return 1.0 + 0.65*pairs/maxi(1,size_of(a)*size_of(b))

static func _pursuit(units,speed):
	return float(units.get("cavalry",0))/maxi(1,size_of(units))*speed*0.07

static func _losses(units,rate):
	var losses = {}
	var total = 0
	# Round cumulative losses so mixed formations lose the same total.
	for k in C.UNIT_TYPES:
		var before = roundi(total*rate)
		total += units.get(k,0)
		losses[k] = roundi(total*rate)-before
	return losses

static func apply_losses(army,losses,delta):
	for k in C.UNIT_TYPES: army.units[k] -= losses[k]
	army.size = size_of(army.units)
	army.morale = clampi(army.morale+delta,0,100)

static func resolve_combat(attacker: Dictionary, defender: Dictionary, terrain: String, defender_bonus: float, roll_fn: Callable) -> Dictionary:
	var a = attacker.units
	var b = defender.get("units",{})
	var attack = (0.7*attacker.attack+0.3*attacker.defense)*(0.5+attacker.morale/160.0)
	attack *= _advantage(a,b)
	attack *= 0.92+0.16*roll_fn.call()
	# Defender stats already include command. Remove it before applying the weighted counter bonus.
	var command = defender.get("leadership",1.0)
	var strength = (0.7*defender.get("defense",0)*defender.get("ward",1.0)+0.3*defender.get("attack",0))
	strength = defender.get("power",strength*(0.5+defender.get("morale",80)/160.0)/command)
	var speed = 4
	var base = 0.0
	for k in C.UNIT_TYPES:
		if not b.get(k,0): continue
		var unit = C.UNIT_DEFS[k]
		base += b[k]*(unit.defense*0.7+unit.attack*0.3)
		speed = mini(speed,unit.mobility)
	if not strength: strength = base
	speed = maxi(1,speed-C.SEASON_EFFECTS[defender.get("season","spring")].mobilityPenalty)
	var defense = (strength*command*_advantage(b,a)+defender_bonus+TERRAIN.get(terrain,0))*(0.92+0.16*roll_fn.call())
	var won = attacker.size > 0 and attack > defense
	var share = attack/maxf(1,attack+defense)
	var own = _losses(a,minf(1,(1-share)*(0.48 if won else 1.05)+(0 if won else _pursuit(b,speed))))
	var enemy = _losses(b,minf(1,share*(1.05 if won else 0.48)+(_pursuit(a,attacker.mobility) if won else 0)))
	var report = attacker.name+("获胜" if won else "败退")+"，我军损失"+str(size_of(own))
	report += "，敌军损失"+str(size_of(enemy)) if defender.has("units") else ("，守军溃散" if won else "，守军坚守")
	return {"won":won,"attackPower":attack,"defensePower":defense,"attackerLosses":own,"defenderLosses":enemy,
		"attackerMoraleDelta":8 if won else -18,"defenderMoraleDelta":-18 if won else 8,"summary":report}
