class_name MilitaryEngine
extends RefCounted

const C = preload("constants.gd")
const TERRAIN = {"mountain":40,"hills":15,"forest":10,"swamp":10,"tundra":5}

const STAGE_FORCE_BASE: Dictionary = {
	"manor_lord": 80,
	"regional_lord": 180,
	"duke": 360,
	"king": 600,
	"emperor": 900,
}

const BUILDING_FORCE_BONUS: Dictionary = {
	"manor_hall": 20,
	"barracks": 35,
	"archery_range": 25,
	"arcane_spire": 25,
	"council_hall": 30,
	"royal_palace": 50,
	"imperial_senate": 80,
}

static func new_legion(id,label,owner,tile,units,imperial=false):
	return {"id":id,"name":label,"ownerId":owner,"hexId":tile,"isImperial":imperial,
		"units":C.empty_units().merged(units,true),"commanderId":null,"size":0,"attack":0,
		"defense":0,"mobility":0,"movesLeft":0,"morale":80,"upkeepGold":0,"upkeepFood":0,"upkeepMagic":0}

static func get_legion_capacity(legion: Dictionary, state: Dictionary) -> int:
	var base := 240 if bool(legion.get("isImperial", false)) else 140
	var cmd_id = legion.get("commanderId", null)
	if cmd_id != null and not str(cmd_id).is_empty():
		var person := C.lookup(state.get("roster", []), cmd_id)
		if not person.is_empty() and int(person.get("injuredMonthsLeft", 0)) == 0:
			base += int(person.get("command", 0)) * 15
	return base

static func get_force_limit(state: Dictionary) -> Dictionary:
	var stage := str(state.get("stage", "manor_lord"))
	var stage_base := int(STAGE_FORCE_BASE.get(stage, 80))
	var building_bonus := 0
	for d_var in state.get("districts", []):
		var d: Dictionary = d_var
		for b_var in d.get("buildings", []):
			var b: Dictionary = b_var
			var active_lv := int(b.get("activeLevel", 0))
			if active_lv <= 0:
				continue
			var per_lv := int(BUILDING_FORCE_BONUS.get(str(b.get("type", "")), 0))
			building_bonus += per_lv * active_lv
	var capped_building := mini(building_bonus, roundi(float(stage_base) * 0.6))
	var pop: Dictionary = state.get("population", {})
	var total_pop := int(pop.get("civilians", 0)) + int(pop.get("military", 0))
	var race := str(state.get("race", "human"))
	var mob_ratio := 0.60 if race in ["undead", "giant"] else 0.45
	var mob_floor := 60 if race == "giant" else 80
	var pop_limit := maxi(mob_floor, floori(float(total_pop) * mob_ratio))
	var soft_cap := mini(stage_base + capped_building, pop_limit)
	var hard_cap := ceili(float(soft_cap) * 1.25)
	var current := get_total_army_size(state, "player")
	var over_count := maxi(0, current - soft_cap)
	var over_ratio := float(over_count) / float(maxi(1, soft_cap))
	var upkeep_mult := 1.0 + over_ratio * 4.0
	var order_penalty := ceili(over_ratio * 16.0) if over_count > 0 else 0
	return {
		"current": current,
		"softCap": soft_cap,
		"hardCap": hard_cap,
		"stageBase": stage_base,
		"buildingBonus": capped_building,
		"popLimit": pop_limit,
		"overCount": over_count,
		"overRatio": over_ratio,
		"upkeepMult": upkeep_mult,
		"orderPenalty": order_penalty,
	}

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

static func counter_summary(attacker_units: Dictionary, defender_units: Dictionary) -> Dictionary:
	var attacker_pairs = []
	var defender_pairs = []
	for k in C.UNIT_TYPES:
		var a_cnt = int(attacker_units.get(k,0))
		var d_cnt = int(defender_units.get(k,0))
		for target in C.UNIT_DEFS[k].counters:
			if a_cnt > 0 and int(defender_units.get(target,0)) > 0:
				attacker_pairs.append({"unit":k,"target":target})
			if d_cnt > 0 and int(attacker_units.get(target,0)) > 0:
				defender_pairs.append({"unit":k,"target":target})
	return {"attackerMult":_advantage(attacker_units,defender_units),
		"defenderMult":_advantage(defender_units,attacker_units),
		"attackerPairs":attacker_pairs,"defenderPairs":defender_pairs}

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
	var att_adv = _advantage(a,b)
	var ambushed = bool(defender.get("ambush",false))
	var attack = (0.7*attacker.attack+0.3*attacker.defense)*(0.5+attacker.morale/160.0)
	attack *= att_adv
	if ambushed:
		attack *= 0.85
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
	var def_adv = _advantage(b,a)
	var defense = (strength*command*def_adv+defender_bonus+TERRAIN.get(terrain,0))*(0.92+0.16*roll_fn.call())
	var won = attacker.size > 0 and attack > defense
	var share = attack/maxf(1,attack+defense)
	var att_pursuit = _pursuit(a,attacker.mobility)
	var def_pursuit = _pursuit(b,speed)
	var own = _losses(a,minf(1,(1-share)*(0.48 if won else 1.05)+(0 if won else def_pursuit)))
	var enemy = _losses(b,minf(1,share*(1.05 if won else 0.48)+(att_pursuit if won else 0)))
	var report = attacker.name+("获胜" if won else "败退")+"，我军损失"+str(size_of(own))
	report += "，敌军损失"+str(size_of(enemy)) if defender.has("units") else ("，守军溃散" if won else "，守军坚守")
	return {"won":won,"attackPower":attack,"defensePower":defense,"attackerLosses":own,"defenderLosses":enemy,
		"attackerCounterMult":att_adv,"defenderCounterMult":def_adv,
		"attackerPursuit":att_pursuit,"defenderPursuit":def_pursuit,"ambush":ambushed,
		"attackerMoraleDelta":8 if won else -18,"defenderMoraleDelta":-18 if won else 8,"summary":report}
