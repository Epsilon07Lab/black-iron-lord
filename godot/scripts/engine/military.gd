class_name MilitaryEngine
extends RefCounted

const C = preload("constants.gd")
const Tech = preload("tech.gd")
const TERRAIN = {"mountain":40,"urban":25,"hills":15,"basin":15,"forest":10,"swamp":10,"tundra":5}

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
	"archery_range": 15,
	"stable": 10,
	"arcane_spire": 25,
	"council_hall": 30,
	"royal_palace": 50,
	"imperial_senate": 80,
}

# 每座设施为每种可训练的常备兵分别提供名额。民兵只受人口、动员和军团编制约束。
const UNIT_CAPACITY := [0, 30, 50, 80]

static func unit_limit(s: Dictionary, u: Dictionary) -> Dictionary:
	if u.type == "light_infantry": return {}
	var cap := 0
	var current := 0
	for d in s.districts:
		for b in d.buildings:
			if b.type != u.requiredBuilding or b.activeLevel <= 0: continue
			if C.lookup(s.hexes, d.hexId).get("occupierId") == null:
				cap += int(UNIT_CAPACITY[int(b.activeLevel)])
	for l in s.legions:
		if l.ownerId == "player": current += int(l.units.get(u.type, 0))
	return {"current":current, "cap":cap, "free":maxi(0, cap - current)}

static func unit_limit_issue(s: Dictionary, u: Dictionary, count: int) -> String:
	var limit := unit_limit(s, u)
	if limit.is_empty() or count <= limit.free: return ""
	return "%s全国名额不足（%d/%d），请增建或升级%s" % [u.name, limit.current, limit.cap, C.BUILDING_DEFS[u.requiredBuilding].name]


static func new_legion(id,label,owner,tile,units,imperial=false):
	return {"id":id,"name":label,"ownerId":owner,"hexId":tile,"isImperial":imperial,
		"isEmbarked":false,"marchTargetHexId":null,
		"units":C.empty_units().merged(units,true),"commanderId":null,"size":0,"attack":0,
		"defense":0,"mobility":0,"movesLeft":0,"domesticMovesLeft":0,"roadMovesLeft":0,"morale":80,"organization":100,"forcedMarch":false,
		"upkeepGold":0,"upkeepFood":0,"upkeepMagic":0}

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
	var soft_cap := mini(roundi(float(stage_base + capped_building) * Tech.pct(state, "forceLimitPct")), pop_limit)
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

static func is_air_unit(unit_type: String) -> bool:
	return C.AIR_UNIT_TYPES.has(unit_type)

static func _extract_units(legion_or_units: Dictionary) -> Dictionary:
	if legion_or_units.has("units") and legion_or_units["units"] is Dictionary:
		return legion_or_units["units"] as Dictionary
	return legion_or_units

static func air_unit_count(legion_or_units: Dictionary) -> int:
	var u := _extract_units(legion_or_units)
	var total := 0
	for k in C.AIR_UNIT_TYPES:
		total += int(u.get(str(k), 0))
	return total

static func has_air_units(legion_or_units: Dictionary) -> bool:
	return air_unit_count(legion_or_units) > 0

static func is_pure_air_legion(legion_or_units: Dictionary) -> bool:
	var u := _extract_units(legion_or_units)
	var total := int(size_of(u))
	return total > 0 and air_unit_count(u) == total

static func get_total_army_size(state: Dictionary, owner_id: String = "player") -> int:
	var total = 0
	for army in state.legions:
		if army.ownerId == owner_id: total += size_of(army.units)
	return total

static func leadership(army,state):
	var person = C.lookup(state.roster,army.commanderId)
	if not person or person.injuredMonthsLeft:
		return 1.0
	var aff_bonus := 0.05 if int(person.get("affinity", 50)) >= 70 else 0.0
	return 1.0 + person.command*0.035 + aff_bonus

static func get_supply_zone(legion: Dictionary, state: Dictionary) -> Dictionary:
	if str(legion.get("ownerId", "")) != "player":
		return {"zone": "frontier", "label": "", "mult": 1.0}
	var h := C.lookup(state.get("hexes", []), str(legion.get("hexId", "")))
	if h.is_empty() or str(h.get("terrain", "")) == "ocean" or bool(legion.get("isEmbarked", false)):
		return {"zone": "foreign", "label": "境外远征", "mult": C.UPKEEP_SUPPLY_FOREIGN_MULT}
	if str(h.get("ownerId", "")) == "player" and h.get("occupierId", null) == null:
		return {"zone": "domestic", "label": "本土驻防", "mult": C.UPKEEP_SUPPLY_DOMESTIC_MULT}
	if str(h.get("occupierId", "")) == "player" or h.get("ownerId", null) == null:
		return {"zone": "frontier", "label": "前沿补给", "mult": C.UPKEEP_SUPPLY_FRONTIER_MULT}
	var f := C.lookup(state.get("factions", []), str(h.get("ownerId", "")))
	if not f.is_empty() and bool(f.get("alive", false)) and (bool(f.get("hasAlliance", false)) or bool(f.get("isVassalOfPlayer", false))):
		return {"zone": "frontier", "label": "友境补给", "mult": C.UPKEEP_SUPPLY_FRONTIER_MULT}
	return {"zone": "foreign", "label": "境外远征", "mult": C.UPKEEP_SUPPLY_FOREIGN_MULT}

static func recalculate_legion(legion: Dictionary, state: Dictionary) -> Dictionary:
	return stats(legion,state,state.get("previewLedger",{}).get("consumption",{}).get("herbs",0)>0)

static func stats(army,state,alchemy):
	var player = army.ownerId == "player"
	var owner: Dictionary = state if player else C.lookup(state.factions, army.ownerId)
	var race = owner.get("race")
	var mods = C.RACE_MODIFIERS.get(race,C.RACE_MODIFIERS.human)
	var gear: Dictionary = owner.get("gear", {})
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
	var defense = 0.0
	var speed = 4
	var gold = 0.0
	var food = 0.0
	var magic = 0.0
	for k in C.UNIT_TYPES:
		var count = army.units.get(k,0)
		if not count: continue
		var u = C.unit_def(k, str(race))
		var factor := race_attack_factor(k, u, mods)
		if k in ["mage","special"]:
			factor *= 1.15 if player and alchemy else 1.0
			if aleketr_cmd:
				factor *= (1.30 if dragon_seen else 1.20)
		var gear_mult := gear_mult_of(gear, u)
		var defense_factor := 1.0
		if k in C.FOOT_UNITS:
			factor *= Tech.pct(owner, "footAttackPct")
			defense_factor = Tech.pct(owner, "footDefensePct")
		elif k in C.GUN_UNITS:
			factor *= Tech.pct(owner, "gunAttackPct")
		elif k in C.AIR_UNIT_TYPES:
			defense_factor = Tech.pct(owner, "airDefensePct")
		elif k == "archer":
			factor *= Tech.pct(owner, "archerAttackPct")
		elif k == "mage":
			factor *= Tech.pct(owner, "mageAttackPct")
		elif k == "special":
			defense_factor = Tech.pct(owner, "guardDefensePct")
		attack += count*u.attack*factor*gear_mult
		defense += count*u.defense*gear_mult*defense_factor
		speed = mini(speed,u.mobility)
		gold += count*u.upkeepGold
		food += count*u.upkeepFood
		magic += count*u.upkeepMagic
	var bonus = leadership(army,state)*(1.2 if army.isImperial else 1.0)
	var result = army.duplicate(true)
	result.size = size_of(army.units)
	result.attack = roundi(attack*bonus*mods.attack*(1.12 if mobilized else 1.0))
	result.defense = roundi(defense*bonus*mods.defense)
	var mob_pen = 0 if (sue_cmd or is_pure_air_legion(army)) else season.mobilityPenalty
	var embarked := bool(army.get("isEmbarked", false))
	result["isEmbarked"] = embarked
	result["marchTargetHexId"] = army.get("marchTargetHexId", null)
	if army.has("fleetId"):
		result.mobility = 0
	elif embarked:
		result.mobility = (3 if state.season == "winter" else 4) if result.size else 0
	else:
		result.mobility = (maxi(1,speed-mob_pen) + (1 if sue_cmd else 0)) if result.size else 0
	result["organization"] = clampi(int(army.get("organization", 100)), 0, 100)
	result["forcedMarch"] = bool(army.get("forcedMarch", false))
	var max_moves: int = result.mobility + (C.FORCED_MARCH_BONUS_MOVES if result["forcedMarch"] and not embarked else 0)
	result.movesLeft = mini(int(army.get("movesLeft", 0)), max_moves)
	result["domesticMovesLeft"] = clampi(int(army.get("domesticMovesLeft", 0)), 0, C.DOMESTIC_MOVE_BONUS) if result.size > 0 else 0
	result["roadMovesLeft"] = clampi(int(army.get("roadMovesLeft", 0)), 0, C.ROAD_MOVE_BONUS) if result.size > 0 else 0
	var supply_mult := float(get_supply_zone(army, state).mult)
	result.upkeepGold = ceili(gold*mods.pay*(0.9 if mobilized else 1.0)*season.supplyCostMult*supply_mult-1e-9)
	result.upkeepFood = ceili(food*mods.food*season.supplyCostMult*supply_mult*Tech.pct(owner, "armyFoodPct")-1e-9)
	result.upkeepMagic = ceili(magic*(0.70 if aleketr_cmd else 1.0)*season.supplyCostMult-1e-9)
	return result

# ---------------- 装备维护 ----------------

# 供应率低于 100% 的装备使对应兵种攻防下降，取最缺的一项。gear 只记录不足额的物资。
static func gear_mult_of(gear: Dictionary, udef: Dictionary) -> float:
	var worst := 100
	for k in udef.get("upkeepGoods", {}):
		if float(udef.upkeepGoods[k]) > 0.0: worst = mini(worst, int(gear.get(k, 100)))
	return 1.0 - C.GEAR_MAX_PENALTY * (100 - worst) / 100.0

# 若干军团合计的每月装备需求。先合计再取整，零星部队不会每月白付一整件。
static func gear_need(armies: Array, race: String) -> Dictionary:
	var raw := {}
	for l in armies:
		for k in l.units:
			if int(l.units[k]) <= 0: continue
			var goods: Dictionary = C.unit_def(k, race).get("upkeepGoods", {})
			for g in goods: raw[g] = float(raw.get(g, 0.0)) + float(goods[g]) * int(l.units[k])
	var out := {}
	for g in raw:
		var n := roundi(float(raw[g]))
		if n > 0: out[g] = n
	return out

# 供应率逐月向实付比例靠拢；owner 为玩家的 state 或电脑国家
static func step_gear(owner: Dictionary, paid_pct: Dictionary) -> void:
	var gear: Dictionary = owner.get("gear", {})
	var next := {}
	for k in C.RESOURCE_KEYS:
		var now := int(gear.get(k, 100))
		now += clampi(int(paid_pct.get(k, 100)) - now, -C.GEAR_STEP_PCT, C.GEAR_STEP_PCT)
		if now < 100: next[k] = now
	if next.is_empty(): owner.erase("gear")
	else: owner["gear"] = next

# 种族对该兵种攻击的专项系数（不含全军攻防系数）
static func race_attack_factor(unit_type: String, udef: Dictionary, mods: Dictionary) -> float:
	if bool(udef.get("archeryScaled", false)): return float(mods.get("archery", 1.0))
	var factor := float(mods.get(C.RACE_ATTACK_KEYS.get(unit_type, ""), 1.0))
	return factor * float(mods.get("magic", 1.0)) if unit_type == "mage" else factor

static func org_combat_mult(org: int) -> float:
	return 0.65 + 0.35 * (float(clampi(org, 0, 100)) / 100.0)

static func race_terrain_mult(race: String, terrain: String) -> float:
	return float((C.RACE_TERRAIN_MODIFIERS.get(race, {}) as Dictionary).get(terrain, 1.0))

static func get_forced_march_org_cost(race: String) -> int:
	return int((C.RACE_MODIFIERS.get(race, C.RACE_MODIFIERS.human) as Dictionary).get("forcedMarchCost", C.FORCED_MARCH_DEFAULT_ORG_COST))

# 克制加成：按双方兵种配对的占比计。骑兵对部分种族的克制效果打折（horseCounter），被克制的一方同样少吃亏。
static func _advantage(a, b, race_a: String = "", race_b: String = ""):
	var size_a: int = size_of(a)
	var size_b: int = size_of(b)
	if size_a <= 0 or size_b <= 0:
		return 1.0
	var bonus_pairs := 0.0
	var penalty_pairs := 0.0
	var horse_hit := float((C.RACE_MODIFIERS.get(race_b, {}) as Dictionary).get("horseCounter", 1.0))
	var horse_taken := float((C.RACE_MODIFIERS.get(race_a, {}) as Dictionary).get("horseCounter", 1.0))
	for k in C.UNIT_TYPES:
		var a_cnt := int(a.get(k, 0))
		if a_cnt <= 0:
			continue
		var udef: Dictionary = C.unit_def(k, race_a)
		for target in udef.counters:
			bonus_pairs += a_cnt * int(b.get(target, 0)) * (horse_hit if k in C.HORSE_UNITS else 1.0)
		for foe in udef.counteredBy:
			penalty_pairs += a_cnt * int(b.get(foe, 0)) * (horse_taken if foe in C.HORSE_UNITS else 1.0)
	var denom := float(maxi(1, size_a * size_b))
	return clampf(1.0 + 0.45 * (bonus_pairs / denom) - 0.25 * (penalty_pairs / denom), 0.70, 1.50)

static func terrain_unit_summary(units: Dictionary, terrain: String) -> Dictionary:
	var total: int = size_of(units)
	if total <= 0:
		return {"mult": 1.0, "pct": 0, "bonuses": [], "penalties": []}
	var mods: Dictionary = C.TERRAIN_UNIT_MODIFIERS.get(terrain, {})
	var weighted := 0.0
	var bonuses: Array = []
	var penalties: Array = []
	for k in C.UNIT_TYPES:
		var cnt := int(units.get(k, 0))
		if cnt <= 0:
			continue
		var m := float(mods.get(k, 1.0))
		if is_air_unit(str(k)):
			m = maxf(1.0, m)
		weighted += float(cnt) * m
		var u_pct := roundi((m - 1.0) * 100.0)
		if u_pct > 0:
			bonuses.append({"unit": k, "pct": u_pct})
		elif u_pct < 0:
			penalties.append({"unit": k, "pct": u_pct})
	var mult := clampf(weighted / float(total), 0.55, 1.35)
	return {
		"mult": mult,
		"pct": roundi((mult - 1.0) * 100.0),
		"bonuses": bonuses,
		"penalties": penalties,
	}

static func get_unit_terrain_profile(unit_type: String) -> Dictionary:
	var strong: Array = []
	var weak: Array = []
	for t in ["plains", "farmland", "forest", "hills", "basin", "mountain", "swamp", "desert", "tundra", "urban"]:
		var mods: Dictionary = C.TERRAIN_UNIT_MODIFIERS.get(t, {})
		if not mods.has(unit_type):
			continue
		var pct := roundi((float(mods[unit_type]) - 1.0) * 100.0)
		if pct > 0:
			strong.append({"terrain": t, "pct": pct})
		elif pct < 0:
			weak.append({"terrain": t, "pct": pct})
	return {"strong": strong, "weak": weak}

static func combined_arms_summary(units: Dictionary) -> Dictionary:
	var total: int = size_of(units)
	if total <= 0:
		return {"activeTypes": 0, "mult": 1.0, "pct": 0}
	# 步兵线、骑兵、火炮各有多种型号，同一类只算一种，避免用新旧型号凑混编
	var by_kind := {}
	for k in C.UNIT_TYPES:
		var kind: String = "line" if k in C.LINE_UNITS else "horse" if k in C.HORSE_UNITS else "gun" if k in C.GUN_UNITS else k
		by_kind[kind] = int(by_kind.get(kind, 0)) + int(units.get(k, 0))
	var active_types := by_kind.values().filter(func(n): return n > 0 and n * 10 >= total).size()
	var mult := 1.0
	var pct := 0
	if active_types >= 3:
		mult = 1.10
		pct = 10
	elif active_types == 2:
		mult = 1.05
		pct = 5
	return {"activeTypes": active_types, "mult": mult, "pct": pct}

static func counter_summary(attacker_units: Dictionary, defender_units: Dictionary, attacker_race: String = "", defender_race: String = "") -> Dictionary:
	var attacker_pairs = []
	var defender_pairs = []
	for k in C.UNIT_TYPES:
		if int(attacker_units.get(k,0)) > 0:
			for target in C.unit_def(k, attacker_race).counters:
				if int(defender_units.get(target,0)) > 0:
					attacker_pairs.append({"unit":k,"target":target})
		if int(defender_units.get(k,0)) > 0:
			for target in C.unit_def(k, defender_race).counters:
				if int(attacker_units.get(target,0)) > 0:
					defender_pairs.append({"unit":k,"target":target})
	return {"attackerMult":_advantage(attacker_units,defender_units,attacker_race,defender_race),
		"defenderMult":_advantage(defender_units,attacker_units,defender_race,attacker_race),
		"attackerPairs":attacker_pairs,"defenderPairs":defender_pairs}

# 追击的额外伤亡：骑兵按型号折算，部分种族的步兵也能追击（footPursuit）
static func _pursuit(units,speed,terrain = "plains",race = ""):
	var sz := float(maxi(1, size_of(units)))
	var chasers := 0.0
	for k in C.PURSUIT_WEIGHTS: chasers += float(units.get(k,0)) * float(C.PURSUIT_WEIGHTS[k])
	var foot := float((C.RACE_MODIFIERS.get(race, {}) as Dictionary).get("footPursuit", 0.0))
	if foot > 0.0:
		for k in C.FOOT_UNITS: chasers += float(units.get(k,0)) * foot
	var cav_pursuit := chasers / sz * float(speed) * 0.07 * float(C.TERRAIN_PURSUIT_MULT.get(terrain,1.0))
	var air_pursuit := float(units.get("griffin_rider",0)) / sz * float(speed) * 0.06
	return cav_pursuit + air_pursuit

static func _losses(units,rate):
	var losses = {}
	var total = 0
	# Round cumulative losses so mixed formations lose the same total.
	for k in C.UNIT_TYPES:
		var before = roundi(total*rate)
		total += units.get(k,0)
		losses[k] = roundi(total*rate)-before
	return losses

# 掩护充足度 0~1：每门火炮配两名掩护兵即为 1；没有火炮时视为充足
static func gun_screen(units: Dictionary) -> float:
	var guns := 0
	var screen := 0
	for k in C.GUN_UNITS: guns += int(units.get(k,0))
	if guns <= 0: return 1.0
	for k in C.SCREEN_UNITS: screen += int(units.get(k,0))
	return minf(1.0, float(screen) / (float(guns) * C.GUN_FULL_SCREEN_RATIO))

# 掩护不足只折损火炮自身的贡献，按火炮在全军攻防中的占比折算（炼金与主将技能的专项加成不计入占比）
static func gun_screen_summary(units: Dictionary, race: String = "") -> Dictionary:
	var out := {"screen": gun_screen(units), "attackMult": 1.0, "defenseMult": 1.0}
	if out.screen >= 1.0:
		return out
	var mods: Dictionary = C.RACE_MODIFIERS.get(race, {})
	var attack := 0.0
	var defense := 0.0
	var gun_attack := 0.0
	var gun_defense := 0.0
	for k in C.UNIT_TYPES:
		var count := int(units.get(k,0))
		if count <= 0: continue
		var u: Dictionary = C.unit_def(k, race)
		var factor := race_attack_factor(k, u, mods)
		var unit_attack := float(count) * float(u.attack) * factor
		var unit_defense := float(count) * float(u.defense)
		attack += unit_attack
		defense += unit_defense
		if k in C.GUN_UNITS:
			gun_attack += unit_attack
			gun_defense += unit_defense
	var lost := (1.0 - C.GUN_UNSCREENED_MULT) * (1.0 - float(out.screen))
	out.attackMult = 1.0 - lost * gun_attack / maxf(1.0, attack)
	out.defenseMult = 1.0 - lost * gun_defense / maxf(1.0, defense)
	return out

static func _loss_weight(unit_type: String, screen: float) -> float:
	if unit_type in C.GUN_UNITS: return lerpf(1.0, C.LOSS_WEIGHT_GUN_SCREENED, screen)
	if unit_type in C.LINE_UNITS: return C.LOSS_WEIGHT_LINE
	if unit_type in C.SCREEN_UNITS: return C.LOSS_WEIGHT_SCREEN
	return 1.0

# 会战伤亡：总数与平摊时相同，按兵种权重分配；某兵种全灭后余下的伤亡由其他兵种承担
static func combat_losses(units: Dictionary, rate: float) -> Dictionary:
	var screen := gun_screen(units)
	var expected := {}
	var open: Array = C.UNIT_TYPES.filter(func(k): return int(units.get(k,0)) > 0)
	var remaining := float(size_of(units)) * clampf(rate, 0.0, 1.0)
	while not open.is_empty():
		var weighted := 0.0
		for k in open: weighted += float(units[k]) * _loss_weight(k, screen)
		var scale := remaining / weighted
		var wiped: Array = open.filter(func(k): return scale * _loss_weight(k, screen) >= 1.0)
		if wiped.is_empty():
			for k in open: expected[k] = float(units[k]) * _loss_weight(k, screen) * scale
			break
		for k in wiped:
			expected[k] = float(units[k])
			remaining = maxf(0.0, remaining - float(units[k]))
			open.erase(k)
	var losses := {}
	var total := 0.0
	# 累计取整，保证混编与单一兵种的总伤亡一致
	for k in C.UNIT_TYPES:
		var before := roundi(total)
		total += float(expected.get(k, 0.0))
		losses[k] = clampi(roundi(total) - before, 0, int(units.get(k,0)))
	return losses

# 会战组织度损失：随自身伤亡率在 10~25 之间变化，步兵占比达到一半时减少 40%
# militia_pct：操练科技对民兵部分的增减（百分比）
static func battle_org_loss(units: Dictionary, losses: Dictionary, militia_pct: int = 0) -> int:
	var total: int = size_of(units)
	if total <= 0: return 0
	var foot := 0
	for k in C.FOOT_UNITS: foot += int(units.get(k,0))
	var severity := minf(1.0, float(size_of(losses)) / float(total) / 0.5)
	var loss := lerpf(C.BATTLE_ORG_LOSS_MIN, C.BATTLE_ORG_LOSS_MAX, severity)
	loss *= 1.0 + float(militia_pct) / 100.0 * float(units.get("light_infantry", 0)) / float(total)
	return roundi(loss * (1.0 - C.BATTLE_ORG_FOOT_REDUCTION * minf(1.0, float(foot) / float(total) / 0.5)))

static func apply_losses(army,losses,delta,org_loss := 0):
	for k in C.UNIT_TYPES: army.units[k] -= losses[k]
	army.size = size_of(army.units)
	army.morale = clampi(army.morale+delta,0,100)
	if org_loss: army.organization = clampi(int(army.get("organization",100))-org_loss,0,100)

# 掩护不足造成的战力变化（百分比，0 或负数）；attack_weight 为进攻方 0.7、防守方 0.3
static func _screen_pct(summary: Dictionary, army: Dictionary, attack_weight: float) -> int:
	var attack := float(army.get("attack", 0)) * attack_weight
	var defense := float(army.get("defense", 0)) * (1.0 - attack_weight)
	if attack + defense <= 0.0: return 0
	return roundi(((attack * float(summary.attackMult) + defense * float(summary.defenseMult)) / (attack + defense) - 1.0) * 100.0)

static func resolve_combat(attacker: Dictionary, defender: Dictionary, terrain: String, defender_bonus: float, roll_fn: Callable) -> Dictionary:
	var a = attacker.units
	var b = defender.get("units",{})
	var att_race := str(attacker.get("race", ""))
	var def_race := str(defender.get("race", ""))
	var att_adv = _advantage(a,b,att_race,def_race)
	var att_t = terrain_unit_summary(a, terrain)
	var att_syn = combined_arms_summary(a)
	var att_race_t = race_terrain_mult(att_race, terrain)
	var att_org := int(attacker.get("organization", 100))
	var att_org_mult := org_combat_mult(att_org)
	var att_forced := bool(attacker.get("forcedMarch", false))
	var att_pure_air := is_pure_air_legion(a)
	var att_has_air := has_air_units(a)
	var def_has_air := has_air_units(b)
	var att_air_sup := att_has_air and not def_has_air
	var def_air_sup := def_has_air and not att_has_air
	var amphibious := bool(attacker.get("amphibious", false)) and not att_pure_air and (size_of(b) > 0 or defender_bonus > 0.0)
	var base_penalty := roundi(C.AMPHIBIOUS_ATTACK_PENALTY * 100.0) if amphibious else 0
	var support := clampi(int(attacker.get("navalSupportPct", 0)), 0, base_penalty)
	var flank_bonus := clampf(float(attacker.get("flankBonus", 0.0)), 0.0, C.JOINT_FLANK_BONUS_MAX)
	var ambushed = bool(defender.get("ambush",false))
	var ambush_penalty := (C.FORCED_MARCH_AMBUSH_PENALTY if att_forced else 0.15) if ambushed else 0.0
	if att_has_air and ambush_penalty > 0.0:
		ambush_penalty *= 0.5
	var att_screen := gun_screen_summary(a, att_race)
	var attack = (0.7*attacker.attack*att_screen.attackMult+0.3*attacker.defense*att_screen.defenseMult)*(0.5+attacker.morale/160.0)
	attack *= att_adv * float(att_t.mult) * att_race_t * float(att_syn.mult) * att_org_mult
	if att_air_sup:
		attack *= (1.0 + C.AIR_SUPERIORITY_BONUS)
	if flank_bonus > 0.0:
		attack *= (1.0 + flank_bonus)
	if amphibious:
		attack *= 1.0 - float(base_penalty - support) * 0.01
	if ambushed:
		attack *= (1.0 - ambush_penalty)
	attack *= 0.92+0.16*roll_fn.call()
	# Defender stats already include command. Remove it before applying the weighted counter bonus.
	var command = defender.get("leadership",1.0)
	var def_screen := gun_screen_summary(b, def_race)
	var strength = (0.7*defender.get("defense",0)*def_screen.defenseMult*defender.get("ward",1.0)+0.3*defender.get("attack",0)*def_screen.attackMult)
	strength = defender.get("power",strength*(0.5+defender.get("morale",80)/160.0)/command)
	var speed = 4
	var base = 0.0
	for k in C.UNIT_TYPES:
		if not b.get(k,0): continue
		var unit = C.unit_def(k, def_race)
		base += b[k]*(unit.defense*0.7*def_screen.defenseMult+unit.attack*0.3*def_screen.attackMult)
		speed = mini(speed,unit.mobility)
	if not strength: strength = base
	speed = maxi(1,speed-C.SEASON_EFFECTS[defender.get("season","spring")].mobilityPenalty)
	var has_field_def: bool = size_of(b) > 0
	var def_adv = _advantage(b,a,def_race,att_race) if has_field_def else 1.0
	var def_t = terrain_unit_summary(b, terrain) if has_field_def else {"mult": 1.0, "pct": 0}
	var def_syn = combined_arms_summary(b) if has_field_def else {"mult": 1.0, "pct": 0}
	var def_race_t = race_terrain_mult(def_race, terrain) if has_field_def else 1.0
	var def_org_mult = org_combat_mult(int(defender.get("organization", 100))) if has_field_def else 1.0
	var def_forced = has_field_def and bool(defender.get("forcedMarch", false))
	var def_forced_mult = (1.0 - C.FORCED_MARCH_DEFENSE_PENALTY) if def_forced else 1.0
	var def_air_mult := (1.0 + C.AIR_SUPERIORITY_BONUS) if def_air_sup else 1.0
	var fort_def := float(defender_bonus) + float(TERRAIN.get(terrain, 0))
	var siege_cnt := 0
	for k in C.SIEGE_BREAK_UNITS: siege_cnt += int(a.get(k, 0))
	var siege_break_pct := 0
	if siege_cnt > 0 and fort_def > 0.0 and size_of(a) > 0:
		var break_ratio := minf(C.AIRSHIP_SIEGE_BREAK_MAX, 0.15 + 0.35 * float(siege_cnt) / float(maxi(1, size_of(a))))
		fort_def *= (1.0 - break_ratio)
		siege_break_pct = roundi(break_ratio * 100.0)
	var defense = (strength*command*def_adv*float(def_t.mult)*def_race_t*float(def_syn.mult)*def_org_mult*def_forced_mult*def_air_mult+fort_def)*(0.92+0.16*roll_fn.call())
	var won = attacker.size > 0 and attack > defense
	var share = attack/maxf(1,attack+defense)
	var att_pursuit = _pursuit(a,attacker.mobility,terrain,att_race)
	var def_pursuit = _pursuit(b,speed,terrain,def_race)
	var own = combat_losses(a,minf(1,(1-share)*(0.48 if won else 1.05)+(0 if won else def_pursuit)))
	var enemy = combat_losses(b,minf(1,share*(1.05 if won else 0.48)+(att_pursuit if won else 0)))
	var report = attacker.name+("获胜" if won else "败退")+"，我军损失"+str(size_of(own))
	report += "，敌军损失"+str(size_of(enemy)) if defender.has("units") else ("，守军溃散" if won else "，守军坚守")
	return {"won":won,"attackPower":attack,"defensePower":defense,"attackerLosses":own,"defenderLosses":enemy,
		"attackerCounterMult":att_adv,"defenderCounterMult":def_adv,"attackerRace":att_race,"defenderRace":def_race,
		"attackerTerrainMult":float(att_t.mult),"defenderTerrainMult":float(def_t.mult),
		"attackerRaceTerrainMult":att_race_t,"defenderRaceTerrainMult":def_race_t,
		"attackerSynergyMult":float(att_syn.mult),"defenderSynergyMult":float(def_syn.mult),
		"attackerOrgMult":att_org_mult,"defenderOrgMult":def_org_mult,
		"attackerOrgLoss":battle_org_loss(a,own,int(attacker.get("militiaOrgPct",0))),"defenderOrgLoss":battle_org_loss(b,enemy,int(defender.get("militiaOrgPct",0))),
		"attackerScreenPct":_screen_pct(att_screen,attacker,0.7),"defenderScreenPct":_screen_pct(def_screen,defender,0.3),
		"attackerAirSuperiorityPct":roundi(C.AIR_SUPERIORITY_BONUS * 100.0) if att_air_sup else 0,
		"defenderAirSuperiorityPct":roundi(C.AIR_SUPERIORITY_BONUS * 100.0) if def_air_sup else 0,
		"airshipSiegeBreakPct":siege_break_pct,
		"flankBonusPct":roundi(flank_bonus * 100.0),"flankDirs":int(attacker.get("flankDirs", 1)),
		"amphibiousPenaltyPct":base_penalty - support, "navalSupportPct":support,
		"ambushPenaltyPct":roundi(ambush_penalty * 100.0),"defenderForcedMarch":def_forced,
		"attackerPursuit":att_pursuit,"defenderPursuit":def_pursuit,"ambush":ambushed,
		"attackerMoraleDelta":8 if won else -18,"defenderMoraleDelta":-18 if won else 8,"summary":report}

static func build_joint_attacker(legions: Array, state: Dictionary, alchemy: bool, _target_hex: Dictionary = {}) -> Dictionary:
	var combined_units: Dictionary = C.empty_units()
	var total_size := 0
	var total_atk := 0
	var total_def := 0
	var min_mob := 99
	var weighted_morale := 0.0
	var weighted_org := 0.0
	var origin_hex_ids := {}
	var hex_by_id := {}
	for h_var in state.get("hexes", []):
		if h_var is Dictionary:
			hex_by_id[str((h_var as Dictionary).get("id", ""))] = h_var
	var all_amphibious := not legions.is_empty()
	var lead: Dictionary = {}
	var lead_size := -1
	var any_forced := false
	for l_var in legions:
		if not (l_var is Dictionary):
			continue
		var st: Dictionary = stats(l_var as Dictionary, state, alchemy)
		var sz := int(st.get("size", 0))
		if sz <= 0:
			continue
		for k in C.UNIT_TYPES:
			combined_units[k] = int(combined_units[k]) + int((st.get("units", {}) as Dictionary).get(k, 0))
		total_size += sz
		total_atk += int(st.get("attack", 0))
		total_def += int(st.get("defense", 0))
		min_mob = mini(min_mob, int(st.get("mobility", 1)))
		weighted_morale += float(sz) * float(st.get("morale", 80))
		weighted_org += float(sz) * float(st.get("organization", 100))
		var ohid := str(st.get("hexId", ""))
		origin_hex_ids[ohid] = true
		var ohex: Dictionary = hex_by_id.get(ohid, {})
		if not bool(st.get("isEmbarked", false)) or str(ohex.get("terrain", "")) != "ocean":
			all_amphibious = false
		if bool(st.get("forcedMarch", false)):
			any_forced = true
		if sz > lead_size:
			lead_size = sz
			lead = st
	var flank_dirs := origin_hex_ids.size()
	var flank_bonus := minf(C.JOINT_FLANK_BONUS_MAX, float(maxi(0, flank_dirs - 1)) * C.JOINT_FLANK_BONUS_PER_DIR)
	var label := "%s等%d路联军" % [str(lead.get("name", "联军")), legions.size()] if legions.size() > 1 else str(lead.get("name", "联军"))
	return {
		"id": str(lead.get("id", "joint")),
		"name": label,
		"ownerId": "player",
		"race": str(state.get("race", "human")),
		"militiaOrgPct": Tech.bonus(state, "militiaOrgPct"),
		"units": combined_units,
		"size": total_size,
		"attack": total_atk,
		"defense": total_def,
		"mobility": 0 if min_mob == 99 else min_mob,
		"morale": roundi(weighted_morale / float(maxi(1, total_size))),
		"organization": roundi(weighted_org / float(maxi(1, total_size))),
		"forcedMarch": any_forced,
		"amphibious": all_amphibious,
		"flankDirs": flank_dirs,
		"flankBonus": flank_bonus,
	}

static func distribute_joint_losses(legions: Array, total_losses: Dictionary) -> Array:
	var out: Array = []
	for _i in range(legions.size()):
		out.append(C.empty_units())
	if legions.is_empty():
		return out
	for k in C.UNIT_TYPES:
		var sum_k := 0
		for l_var in legions:
			sum_k += int(((l_var as Dictionary).get("units", {}) as Dictionary).get(k, 0))
		var target_lost := mini(sum_k, int(total_losses.get(k, 0)))
		if target_lost <= 0 or sum_k <= 0:
			continue
		var remain := target_lost
		var rems: Array = []
		for i in range(legions.size()):
			var cnt := int(((legions[i] as Dictionary).get("units", {}) as Dictionary).get(k, 0))
			var exact := float(target_lost * cnt) / float(sum_k)
			var base := mini(cnt, floori(exact))
			out[i][k] = base
			remain -= base
			rems.append({"idx": i, "rem": exact - float(base), "cap": cnt - base})
		rems.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if not is_equal_approx(float(a.rem), float(b.rem)):
				return float(a.rem) > float(b.rem)
			return int(a.idx) < int(b.idx)
		)
		var r_i := 0
		while remain > 0 and r_i < rems.size():
			var item: Dictionary = rems[r_i]
			r_i += 1
			if int(item.cap) <= 0:
				continue
			out[int(item.idx)][k] = int(out[int(item.idx)][k]) + 1
			remain -= 1
	return out
