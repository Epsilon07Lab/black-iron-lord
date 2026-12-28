extends "res://tests/run_engine_tests.gd"
## 第三期。实际战役验证建造、委任和存读，独立舰队验证物资与乘员守恒。
const A = preload("res://scripts/engine/naval_academy.gd")
const Ops = preload("res://scripts/engine/naval_ops.gd")
const SPECIAL := {"human":"royal","elf":"silvermoon","giant":"wavebreaker","undead":"ghost"}


func _initialize():
	quit(1)
	_opening()
	_shipyards()
	_admirals()
	_supplies()
	_manifest_and_loss()
	print("Dreadnought campaign: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _save(s: Dictionary) -> Variant:
	return T.deserialize_game_state(T.serialize_game_state(s))


func _base(race := "human") -> Dictionary:
	var s: Dictionary = _game(race, 5, "medium")
	for key in s.resources: s.resources[key] = 1000
	for kind in ["trade_port", "shipyard", "naval_academy"]:
		_active(s, kind)
	var yard := C.lookup(s.districts[0].buildings, "shipyard", "type")
	yard.activeLevel = 3
	yard.level = 3
	T._refresh(s)
	return s


func _squadron(s: Dictionary, kinds: Array) -> Dictionary:
	var ships := []
	for kind in kinds:
		ships.append({"id":"hull-%d-%d" % [s.navySerial, ships.size()], "type":kind, "hp":100, "cargo":{}})
	return N._new_fleet(s, "player", _start_id(s), ships)


func _order(s: Dictionary, kind: String) -> Dictionary:
	return {"type":"BUILD_SHIP", "hexId":_start_id(s), "shipType":kind}


func _opening() -> void:
	# 按说明从零起步，不修改开局物资、科技或建造力。
	var s: Dictionary = _game("human", 5, "medium")
	var home := _start_id(s)
	var teach := {"type":"TRAIN_ADMIRAL","hexId":home,"specialty":"gunnery"}
	var school := {"type":"BUILD_BUILDING","districtId":"manor","buildingType":"naval_academy"}
	_fail(s, school)
	for kind in ["trade_port", "shipyard"]:
		s = _run(s, {"type":"BUILD_BUILDING","districtId":"manor","buildingType":kind})
		s = _month(s)
		_fail(s, school)
		s = _month(s)
	_fail(s, _order(s, "fireship"))
	s = _run(s, _order(s, "galley"))
	s = _run(s, school)
	s = _month(s)
	_fail(s, teach)
	s = _month(s)
	_check(s.turn == 7 and A.capacity(s) == 1 and N.upkeep(s) == 2, "first ship and academy ready in turn seven")
	if s.pendingEvent: s = _run(s, {"type":"RESOLVE_EVENT","choiceId":s.pendingEvent.choices[0].id})
	var fleet: Dictionary = C.lookup(s.fleets, "player", "ownerId")
	var cost: int = s.resources.gold
	s = _run(s, teach)
	_check(A.roster(s).size() == 1 and s.resources.gold == cost - 45, "single payment for training")
	_fail(s, teach)
	s = _run(s, {"type":"ASSIGN_ADMIRAL","admiralId":A.roster(s)[0].id,"fleetId":fleet.id})
	s = _run(s, _order(s, "fireship"))
	for kind in ["shipyard", "naval_academy"]:
		var b := C.lookup(s.districts[0].buildings, kind, "type")
		_fail(s, {"type":"DEMOLISH_BUILDING","districtId":"manor","buildingId":b.id})
	_check(_save(s) == s, "academy, assigned gunner and order survive save")
	s = _month(s)
	if s.pendingEvent: s = _run(s, {"type":"RESOLVE_EVENT","choiceId":s.pendingEvent.choices[0].id})
	var fire: Dictionary = s.fleets.filter(func(f): return f.ownerId == "player" and f.ships[0].type == "fireship")[0]
	_fail(s, {"type":"FLEET_TACTIC","fleetId":fire.id,"tactic":"fire_attack"})
	s = _run(s, {"type":"TRANSFER_SHIPS","fleetId":fire.id,"shipIds":[fire.ships[0].id],"targetFleetId":fleet.id})
	s = _run(s, {"type":"FLEET_TACTIC","fleetId":fleet.id,"tactic":"fire_attack"})
	_check(_save(s) == s, "fire order saved before departure")
	var retreat := s.duplicate(true)
	C.lookup(retreat.hexes, home).occupierId = "iron_crown"
	Ops.check_ports(retreat)
	var escaped := C.lookup(retreat.fleets, fleet.id)
	_check(escaped.get("hexId") != home and escaped.get("tactic") == "balanced" and escaped.ships.size() == 2, "port evacuation cancels fire without a loss")
	s = _run(s, {"type":"TRANSFER_SHIPS","fleetId":fleet.id,"shipIds":[fire.ships[0].id]})
	_check(C.lookup(s.fleets, fleet.id).tactic == "balanced" and _save(s) == s, "fire order cleared after splitting off its ship")


func _shipyards() -> void:
	_check(N.SHIPS.size() == 14, "five original and nine new hulls")
	for race: String in SPECIAL:
		var s := _base(race)
		var home := _start_id(s)
		var types := N.catalog(s)
		_check(types.size() == 11 and types.has(SPECIAL[race]), "ten shared and one racial ship " + race)
		for kind in SPECIAL.values():
			if kind == SPECIAL[race]: continue
			_check(not types.has(kind) and "本族" in N.build_issue(s, home, kind), "racial shipyard gate " + kind)
		var orders := [SPECIAL[race]]
		if race == "human":
			for kind in ["ironclad", "steam_gunboat"]:
				_check("科技" in N.build_issue(s, home, kind), "industrial research gate " + kind)
				_fail(s, _order(s, kind))
			orders.append_array(["supply", "fireship", "large_transport", "ironclad", "steam_gunboat"])
		s.tech.known = C.TECH_DEFS.keys()
		for kind in ["ironclad", "steam_gunboat"]:
			_check(N.build_issue(s, home, kind).is_empty(), race + " can use both industrial routes")
		for kind: String in orders:
			var info: Dictionary = N.SHIPS[kind]
			var batch := s.duplicate(true)
			for item in info.cost:
				if item not in ["steel", "parts", "coal"]: continue
				var poor := batch.duplicate(true)
				poor.resources[item] = info.cost[item] - 1
				_fail(poor, _order(poor, kind))
			batch = _run(batch, _order(batch, kind))
			for item in info.cost:
				_check(batch.resources[item] == s.resources[item] - info.cost[item], kind + " pays " + item)
			_check(_save(batch) == batch, "saved order " + kind)
			_fail(batch, _order(batch, kind))
			var hex := C.lookup(batch.hexes, home)
			hex.occupierId = "iron_crown"
			N.month(batch)
			_check(batch.shipOrders[0].monthsLeft == info.months, "no occupied ship construction " + kind)
			hex.occupierId = null
			for i in info.months: N.month(batch)
			var ship: Dictionary = batch.fleets[0].ships[0]
			_check(ship.type == kind and batch.shipOrders.is_empty() and N.upkeep(batch) == info.upkeep, "delivery and upkeep " + kind)
			_check(_save(batch) == batch, "delivered " + kind)
	var industrial := _base()
	industrial.districts[0].buildings.pop_back()
	industrial.tech.known = C.TECH_DEFS.keys()
	for kind in ["ironclad", "steam_gunboat", "supply"]:
		_check(N.build_issue(industrial, _start_id(industrial), kind).is_empty(), "academy optional " + kind)
	for kind in ["fireship", "large_transport", "royal"]:
		_check("海军学院" in N.build_issue(industrial, _start_id(industrial), kind), "academy needed " + kind)
	industrial.shipOrders.append({"ownerId":"player", "hexId":_start_id(industrial), "type":"ghost", "monthsLeft":1})
	_check(_save(industrial) == null, "reject forged foreign orders")


func _admirals() -> void:
	var s := _base()
	var teach := {"type":"TRAIN_ADMIRAL","hexId":_start_id(s),"specialty":"guard"}
	_fail(s, teach.merged({"specialty":"navigator"}, true))
	s.resources.gold = 44
	_fail(s, teach)
	s.resources.gold = 500
	var academy := C.lookup(s.districts[0].buildings, "naval_academy", "type")
	academy.level = 2
	s = _run(s, teach)
	_fail(s, teach)
	academy = C.lookup(s.districts[0].buildings, "naval_academy", "type")
	academy.activeLevel = 2
	s = _run(s, teach.merged({"specialty":"boarding"}, true))
	var officers := A.roster(s)
	var rival := C.lookup(s.factions, "human", "race")
	var before: int = s.rngState
	var name_for_rival := A._next_name(s, rival.id)
	_check(name_for_rival not in [officers[0].name, officers[1].name] and s.rngState == before, "rival admirals have distinct names without a random draw")
	_check(officers.size() == 2 and officers[0].xp == 0 and officers[1].xp == 1, "only operational levels grant seats and training experience")
	var first := _squadron(s, ["royal"])
	var second := _squadron(s, ["ghost"])
	var appoint := {"type":"ASSIGN_ADMIRAL","fleetId":first.id,"admiralId":officers[0].id}
	_fail(s, appoint.merged({"admiralId":"unknown"}, true))
	s = _run(s, appoint)
	_fail(s, appoint.merged({"fleetId":second.id}, true))
	_fail(s, appoint.merged({"admiralId":officers[1].id}, true))
	var sea := s.duplicate(true)
	C.lookup(sea.fleets, first.id).hexId = "11,0"
	_fail(sea, {"type":"RELIEVE_ADMIRAL","fleetId":first.id})
	var merge := {"type":"TRANSFER_SHIPS","fleetId":first.id,"targetFleetId":second.id,"shipIds":[first.ships[0].id]}
	var inherit = _run(s, merge)
	_check(A.fleet_of(inherit, officers[0].id).id == second.id and _save(inherit) == inherit, "captured hull and admiral transfer on full merge")
	s = _run(s, {"type":"ASSIGN_ADMIRAL","fleetId":second.id,"admiralId":officers[1].id})
	var bad := s.duplicate(true)
	bad.fleets[1].admiralId = officers[0].id
	_check(_save(bad) == null, "reject duplicate command")
	for key in ["admiralId", "tactic", "fogTurn"]:
		bad = s.duplicate(true)
		bad.fleets[0][key] = {"admiralId":"missing","tactic":"fire_attack","fogTurn":s.turn+1}[key]
		_check(_save(bad) == null, "reject invalid " + key)
	for edit in [{"xp":-1},{"xp":9},{"xp":0.5},{"ownerId":"pirates"},{"specialty":"scout"},{"id":officers[1].id}]:
		bad = s.duplicate(true)
		bad.admirals[0].merge(edit, true)
		_check(_save(bad) == null, "reject invalid officer " + str(edit))
	s = _run(s, merge)
	_check(A.fleet_of(s, officers[0].id).is_empty() and A.fleet_of(s, officers[1].id).id == second.id, "receiving commander stays")
	s = _run(s, {"type":"DEMOLISH_BUILDING","districtId":"manor","buildingId":academy.id})
	_check(A.capacity(s) == 0 and A.roster(s).size() == 2 and _save(s) == s, "officers retained when academy lost")
	_fail(s, teach)


func _supplies() -> void:
	var s := _base()
	var f := _squadron(s, ["supply","galley","transport"])
	var supply: Dictionary = f.ships[0]
	f.hexId = "11,0"
	f.ships[1].hp = 79
	f.ships[2].hp = 49
	N.month(s)
	_check(supply.stores == 3 and f.ships[2].hp == 61 and f.ships[1].hp == 79, "single repair targets lowest hull")
	N.set_paid(s, "player", false)
	N.month(s)
	_check(supply.stores == 3 and f.ships[2].hp == 61, "unpaid crews do not repair")
	N.set_paid(s, "player", true)
	for i in 3: N.month(s)
	_check(supply.stores == 0 and f.ships[2].hp == 85 and f.ships[1].hp == 85, "four stores, repairs capped at 85")
	f.ships[1].hp = 50
	N.month(s)
	_check(f.ships[1].hp == 50 and _save(s) == s, "empty stores persist")
	f.hexId = _start_id(s)
	var split = _run(s, {"type":"TRANSFER_SHIPS","fleetId":f.id,"shipIds":[supply.id]})
	_check(split.fleets.back().ships[0].stores == 0 and N.supply_status(split.fleets[0]).is_empty(), "no supplies created by splitting")
	var blocked := s.duplicate(true)
	blocked.wars.append({"phase":"war","attackerId":"iron_crown","defenderId":"player"})
	var enemy := _squadron(blocked, ["ironclad","galley"])
	enemy.ownerId = "iron_crown"
	enemy.hexId = "11,0"
	enemy.blockadeHexId = _start_id(s)
	N.month(blocked)
	_check(blocked.fleets[0].ships[0].stores == 0, "blockaded ports do not replenish")
	N.month(s)
	_check(supply.stores == 4 and f.ships[1].hp == 50 and _save(s) == s, "free port replenishes stores, no free dock repair")
	for invalid in [5, -1, 2.5, null]:
		var bad := s.duplicate(true)
		bad.fleets[0].ships[0].stores = invalid
		_check(_save(bad) == null, "invalid stores " + str(invalid))
	f.ships[2].stores = 4
	_check(_save(s) == null, "no stores on transport")


func _manifest_and_loss() -> void:
	var ports := _base()
	var waiting := _squadron(ports, ["galley"])
	var guard: Dictionary = ports.legions[0]
	guard.units.light_infantry = 165
	_check("1 艘大型运输舰" in N.board_issue(ports, guard, waiting), "offer a large transport at an eligible port")
	ports.districts[1].buildings.append({"type":"trade_port","activeLevel":1})
	guard.hexId = _village_id(ports)
	_check("同一港口" in N.board_issue(ports, guard, waiting), "explain when units are at different ports")
	waiting.hexId = "11,0"
	_check("港外" in N.board_issue(ports, guard, waiting), "a ship at sea still needs to enter port")
	for kind in ["light_infantry", "field_gun", "cavalry"]:
		var s := _base()
		var f := _squadron(s, ["fireship","large_transport"])
		var count: int = {"light_infantry":280, "field_gun":35, "cavalry":93}[kind]
		var units := C.empty_units()
		units[kind] = count + 1
		var army: Dictionary = M.new_legion("troops", "远征军", "player", _start_id(s), units)
		army.size = count + 1
		s.legions.append(army)
		var board := {"type":"BOARD_FLEET","legionId":army.id,"fleetId":f.id}
		_check(N.act(s, board) is Dictionary, "reject overload " + kind)
		army.units[kind] = count
		army.size = count
		_check(N.act(s, board) is String and f.ships[0].cargo.is_empty() and N.used(s, f) == N.weight(kind) * count, "fire ship carries no troops " + kind)
		var losses := N.sink(s, f, f.ships[1])
		_check(losses.lost == count and C.lookup(s.legions, army.id).is_empty() and f.ships.size() == 1, "everyone aboard the lost transport dies " + kind)
