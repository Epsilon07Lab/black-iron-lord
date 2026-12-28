extends SceneTree

const T = preload("res://scripts/engine/turn_engine.gd")
const C = preload("res://scripts/engine/constants.gd")
const F = preload("res://scripts/engine/factions.gd")
const M = preload("res://scripts/engine/military.gd")
const W = preload("res://scripts/engine/war.gd")
const H = preload("res://scripts/engine/hex_map.gd")
const TR = preload("res://scripts/engine/territory.gd")
const Navy = preload("res://scripts/engine/navy.gd")
const Academy = preload("res://scripts/engine/naval_academy.gd")
const Battle = preload("res://scripts/engine/naval_battle.gd")
const Trade = preload("res://scripts/engine/sea_trade.gd")
const AI = preload("res://scripts/engine/npc_navy.gd")

var checks := 0
var failures := 0


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _initialize() -> void:
	quit(1)
	_budget()
	_racial_squadrons()
	_industry()
	_expedition()
	_fire_attack()
	_merchant_escort()
	_save_after_fire()
	print("NPC dreadnought tests: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


# 一座军港、七格海面、一处海岸。只替换地理与初始部队，建造、领饷、训练和作战走正式接口。
func _strait(yard: int, academy: int) -> Dictionary:
	var s := T.create_new_game({"seed":42, "worldSize":"small", "observer":true})
	s.factions = F.create_initial_factions({"kyria":"0,0", "fritz":"8,0"})
	var f: Dictionary = s.factions[0]
	f.tier = "kingdom"
	f.treasury = 1000
	s.hexes = []
	s.legions = []
	for q in 9:
		var water := q > 0 and q < 8
		s.hexes.append({"id":"%d,0" % q, "q":q, "r":0, "name":"海岸%d" % q, "nodeType":"none", "districtId":null,
			"terrain":"ocean" if water else "plains", "ownerId":null if water else f.id if q == 0 else s.factions[1].id,
			"garrisonPower":0, "explored":true})
	s.hexes[0].merge({"npcPort":true, "npcShipyard":yard, "npcNavalAcademy":academy})
	return s


func _fleet(s: Dictionary, kinds: Array, enemy := false) -> Dictionary:
	var ships := []
	for kind in kinds:
		ships.append({"id":"hull-%d-%d" % [s.navySerial, ships.size()], "type":kind, "hp":100, "cargo":{}})
	return Navy._new_fleet(s, s.factions[1 if enemy else 0].id, "1,0" if enemy else "0,0", ships)


func _step(s: Dictionary) -> void:
	var f: Dictionary = s.factions[0]
	var land: Array = s.hexes.filter(func(h): return h.ownerId == f.id)
	AI.step(s, f, TR.hex_index(s), land, s.legions, W.enemies_of(s, f.id), {}, {})


func _deliver(s: Dictionary, kind: String) -> void:
	for i in Navy.SHIPS[kind].months:
		T._advance_calendar(s)
		Navy.month(s)


func _ordered(s: Dictionary) -> String:
	return s.shipOrders.front().type if not s.shipOrders.is_empty() else ""


func _budget() -> void:
	var s := _strait(1, 0)
	s.turn = 8
	var f: Dictionary = s.factions[0]
	var port: Dictionary = s.hexes[0]
	var inland := s.duplicate(true)
	inland.hexes[1].terrain = "plains"
	_step(inland)
	_check(inland.factions[0].treasury == f.treasury and not inland.hexes[0].has("npcWorks") and inland.shipOrders.is_empty(),
		"an inland court does not spend on naval construction")
	f.treasury = 180
	_step(s)
	_check(_ordered(s) == "transport" and not port.has("npcWorks"), "a new port orders transports before an academy")
	_deliver(s, "transport")
	_step(s)
	_check(_ordered(s) == "galley" and not port.has("npcWorks"), "an escort comes before officer training")
	_deliver(s, "galley")
	f.treasury = 200
	_step(s)
	_check(port.get("npcWorks", {}).get("type") == "naval_academy" and f.treasury == 200 - C.BUILDING_DEFS.naval_academy.cost.gold,
		"the operating harbor pays for its academy")
	if not port.has("npcWorks"): return
	port["occupierId"] = s.factions[1].id
	var before := s.duplicate(true)
	_step(s)
	_check(s == before, "an occupied academy cannot progress, charge its original owner or train an officer")
	port.erase("occupierId")
	# 月初支付实控建筑的维护。学院完工的下一个月首次计费。
	var elapsed := int(C.BUILDING_DEFS.naval_academy.months) + 1
	for i in elapsed:
		T._advance_calendar(s)
		Navy.month(s)
		_step(s)
	var active := Academy.current(s, s.fleets.front())
	_check(Academy.level(s, port.id, f.id) == 1 and active.get("specialty") == "gunnery", "a trained gunner commands the operational fleet")
	_check(f.treasury == before.factions[0].treasury - C.BUILDING_DEFS.naval_academy.upkeepGold - Academy.TRAIN_COST \
		- Navy.upkeep(s, f.id) * elapsed, "academy upkeep and officer training are paid exactly once")


func _racial_squadrons() -> void:
	var flagships := {"human":"royal", "elf":"silvermoon", "giant":"wavebreaker", "undead":"ghost"}
	for race in flagships:
		var s := _strait(2, 1)
		s.factions[0].race = race
		var line := _fleet(s, ["transport", "galley"])
		var escort := _fleet(s, ["sloop"])
		escort["escortRouteId"] = "merchant"
		_step(s)
		var kind: String = flagships[race]
		_check(_ordered(s) == kind, "%s selects its own flagship" % race)
		_deliver(s, kind)
		_step(s)
		_check(line.ships.any(func(ship): return ship.type == kind) and s.fleets.has(escort) and escort.ships.size() == 1,
			"the new %s joins the battle line without commandeering a merchant escort" % kind)
		var commander := Academy.current(s, line)
		_check(commander.get("specialty") == ("boarding" if race == "giant" else "gunnery") \
			and Academy.roster(s, line.ownerId).size() == 1, "the %s fleet keeps a single appropriate officer" % race)


func _industry() -> void:
	var s := _strait(3, 1)
	var f: Dictionary = s.factions[0]
	var line := _fleet(s, ["transport", "galley", "royal", "heavy"])
	_step(s)
	_check(s.shipOrders.is_empty(), "gold and a level-three yard cannot bypass industrial technology")
	for kind in ["ironclad", "steam_gunboat"]:
		f.tech.known.append(Navy.SHIPS[kind].requiredTech)
		T._advance_calendar(s)
		Navy.month(s)
		var gold := int(f.treasury)
		_step(s)
		_check(_ordered(s) == kind and f.treasury == gold - Navy.SHIPS[kind].cost.gold - C.BUILDING_DEFS.naval_academy.upkeepGold,
			"%s unlocks and spends real treasury" % kind)
		_deliver(s, kind)
		_step(s)
		_check(line.ships.any(func(ship): return ship.type == kind) and s.shipOrders.is_empty(), "%s is delivered without a duplicate order" % kind)


func _expedition() -> void:
	var s := _strait(2, 2)
	var f: Dictionary = s.factions[0]
	var outpost: Dictionary = s.hexes.back()
	outpost.ownerId = f.id
	outpost["npcPort"] = true
	var line := _fleet(s, ["transport", "galley", "royal"])
	s.legions = [M.recalculate_legion(M.new_legion("post", "海岛守军", f.id, outpost.id, {"light_infantry":10}), s)]
	_step(s)
	_check(_ordered(s) == "supply", "a distant garrison justifies a tender")
	_deliver(s, "supply")
	var artillery: Dictionary = M.recalculate_legion(M.new_legion("guns", "炮兵军", f.id, f.capitalHexId, {"artillery":45}), s)
	s.legions = [artillery]
	_step(s)
	_check(_ordered(s) == "large_transport" and not artillery.isEmbarked, "heavy expedition waits for real large transports")
	_deliver(s, "large_transport")
	_step(s)
	_check(artillery.isEmbarked and line.hexId != f.capitalHexId and Navy.used(s, line) == Navy.load_cost(s, artillery) \
		and line.ships.any(func(ship): return ship.type == "supply" and ship.stores == Navy.SUPPLY_STORES),
		"the tender and large hull sail with the loaded expedition")
	var officer := Academy.current(s, line)
	_check(officer.get("specialty") == "guard" and officer.get("xp") == 1 and Academy.roster(s, f.id).size() == 2 \
		and Academy.fleet_of(s, Academy.roster(s, f.id).front().id).is_empty(), "port command transfers to a trained guard and the gunner is available")


func _fire_attack() -> void:
	var s := _strait(1, 1)
	var f: Dictionary = s.factions[0]
	W.start_war(s, f.id, s.factions[1].id, {"kind":"reparations", "hexIds":[]}, 0)
	var line := _fleet(s, ["transport", "galley", "heavy"])
	_step(s)
	_check(_ordered(s) == "fireship", "a wartime fleet can procure a single fire ship")
	_deliver(s, "fireship")
	var siege := s.duplicate(true)
	siege.hexes.back()["npcPort"] = true
	_step(siege)
	var squadron: Dictionary = siege.fleets.front()
	_check(squadron.has("npcBlockade") and squadron.tactic == "fire_attack", "a siege force arms before enemy patrols can intercept it")
	siege.wars.clear()
	T._advance_calendar(siege)
	Navy.month(siege)
	_step(siege)
	_check(not squadron.has("npcBlockade") and squadron.tactic != "fire_attack", "peace recalls an unused fire order with the siege")
	_fleet(s, ["galley"], true)
	_step(s)
	_check(s.battleReports.any(func(report): return report.kind == "naval") and not line.ships.any(func(ship): return ship.type == "fireship") \
		and line.tactic != "fire_attack", "an armed escort launches its fire ship once during the sortie")


func _merchant_escort() -> void:
	var s := _strait(2, 1)
	s.hexes.back().ownerId = s.factions[0].id
	s.hexes.back()["npcPort"] = true
	var alone := s.duplicate(true)
	var wartime := s.duplicate(true)
	var main := _fleet(s, ["fireship", "heavy", "galley"])
	Trade.month(s)
	var escort := Trade._escort(s, s.seaRoutes.front())
	_check(not escort.is_empty() and escort.ships.size() == 1 and escort.ships[0].type == "galley" \
		and escort.hexId == s.seaRoutes.front().hexId and main.hexId == "0,0" and Navy.fire_issue(main).is_empty(),
		"the merchant sails with a conventional escort while the main fleet retains a working fire attack")
	var fire := _fleet(alone, ["fireship"])
	Trade.month(alone)
	_check(alone.seaRoutes.front().hexId == "1,0" and not fire.has("escortRouteId") and fire.hexId == "0,0",
		"a merchant sails unescorted if only a fire ship is available")
	var reserve := _fleet(wartime, ["fireship", "galley"])
	W.start_war(wartime, wartime.factions[0].id, wartime.factions[1].id, {"kind":"reparations", "hexIds":[]}, 0)
	Trade.month(wartime)
	_check(wartime.seaRoutes.front().hexId == "1,0" and wartime.fleets.size() == 1 and reserve.hexId == "0,0" \
		and Navy.fire_issue(reserve).is_empty(), "a fire ship does not count as a replacement for the last wartime escort")


# 同一份实图快照分别检验主动投放、岸炮先击沉一舰、整队覆没。
func _save_after_fire() -> void:
	var s := T.create_new_game({"seed":42, "worldSize":"small", "observer":true})
	var tiles := TR.hex_index(s)
	var coasts: Array = s.hexes.filter(func(h): return h.ownerId != null and C.lookup(s.factions, h.ownerId).get("alive", false) and H.is_coastal_hex(h, tiles))
	var port: Dictionary = coasts.front()
	var fort: Dictionary = coasts.filter(func(h): return h.ownerId != port.ownerId).front()
	var sea: String = H.get_neighbor_ids(fort.q, fort.r).filter(func(id): return tiles.get(id, {}).get("terrain") == "ocean").front()
	var f := C.lookup(s.factions, port.ownerId)
	port.merge({"npcPort":true, "npcShipyard":1, "npcNavalAcademy":1}, true)
	fort["npcBattery"] = 1
	W.start_war(s, f.id, fort.ownerId, {"kind":"reparations", "hexIds":[]}, 0)
	var line := Navy._new_fleet(s, f.id, port.id, [{"id":"guard", "type":"galley", "hp":100, "cargo":{}},
		{"id":"fire", "type":"fireship", "hp":100, "cargo":{}}])
	AI._command(s, f, line, "gunnery", {}, [])
	line.hexId = sea
	var enemy := Navy._new_fleet(s, fort.ownerId, sea, [{"id":"foe", "type":"galley", "hp":100, "cargo":{}}])
	AI._prepare_fire(s, line, enemy)
	var passive := s.duplicate(true)
	Battle.resolve(s, line, enemy, tiles, "")
	_check(s.battleReports.back().phases.any(func(text): return "火攻船" in text) \
		and T.deserialize_game_state(T.serialize_game_state(s)) == s, "the fire attack and admiral experience survive a full game save")
	var victims: Dictionary = passive.fleets.front()
	for ship in victims.ships: ship.hp = 1
	Battle.shore_strike(passive, fort, victims, tiles[sea], 14)
	_check(victims.ships.size() == 1 and victims.tactic == "balanced" and T.deserialize_game_state(T.serialize_game_state(passive)) == passive,
		"a passive loss cancels impossible fire orders before saving")
	Battle.shore_strike(passive, fort, victims, tiles[sea], 14)
	_check(not passive.fleets.has(victims) and Academy.fleet_of(passive, victims.admiralId).is_empty() \
		and T.deserialize_game_state(T.serialize_game_state(passive)) == passive, "the surviving commander returns to the roster on reload")
