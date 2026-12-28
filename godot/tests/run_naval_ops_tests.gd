extends "res://tests/run_engine_tests.gd"

# 复用引擎测试的真实指令和存读档检查。造舰、装载排列与兵种换算另见 run_navy_tests。
const Sea = preload("res://scripts/engine/naval_ops.gd")
const Battle = preload("res://scripts/engine/naval_battle.gd")
var bay: Array = []
var rival: String


func _initialize():
	quit(1)
	var s = _coast()
	_journey(s.duplicate(true))
	_interception(s.duplicate(true))
	_landings(s.duplicate(true))
	_civilians(s.duplicate(true))
	_lost_port(s.duplicate(true))
	_migration(s.duplicate(true))
	print("Naval operations: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _coast() -> Dictionary:
	var s = _game("human", 75, "small")
	var tiles := TR.hex_index(s)
	var home: Dictionary = tiles[_start_id(s)]
	rival = s.factions[0].id
	for offset in H.OFFSETS:
		bay = [home.id]
		for i in range(1, 9):
			var id := H.hex_id(home.q + i * offset[0], home.r + i * offset[1])
			if not tiles.has(id) or tiles[id].districtId != null or str(tiles[id].ownerId).begins_with("caravan-"): break
			if s.legions.any(func(l): return l.hexId == id) or s.factions.any(func(f): return f.capitalHexId == id): break
			bay.append(id)
		if bay.size() == 9: break
	_check(bay.size() == 9, "a clear eight-hex crossing")
	for id in bay.slice(1):
		var h: Dictionary = tiles[id]
		h.merge({"terrain":"ocean", "nodeType":"none", "ownerId":null, "garrisonPower":0, "explored":false}, true)
	tiles[bay.back()].terrain = "plains"
	home["colony"] = "sea"
	s.legions[0].units = C.empty_units().merged({"light_infantry":30}, true)
	s.resources.gold = 200
	s.rngState = 42
	T._refresh(s, true)
	_check(_restore(s) == s, "base scenario permits loading")
	return s


func _fleet(s: Dictionary, owner: String, id: String, types: Array) -> Dictionary:
	var ships := []
	for kind in types:
		ships.append({"id":"hull-%d-%d" % [s.navySerial, ships.size()], "hp":100, "type":kind, "cargo":{}})
	return N._new_fleet(s, owner, id, ships)


func _restore(s: Dictionary) -> Variant:
	return T.deserialize_game_state(T.serialize_game_state(s))


func _war(s: Dictionary) -> void:
	W.start_war(s, "player", rival, {"kind":"reparations", "hexIds":[]}, 0)


func _board_action(f: Dictionary, lid := "private") -> Dictionary:
	return {"type":"BOARD_FLEET", "fleetId":f.id, "legionId":lid}


func _journey(s):
	var f := _fleet(s, "player", bay[0], ["transport", "galley"])
	f.ships[0].hp = 69
	_check(P.collect_end_month_reminders(s).any(func(item): return item.id == "idle_transport" and item.fleetId == f.id), "idle transport reminder locates the fleet")
	s = _run(s, _board_action(f))
	_check(not P.collect_end_month_reminders(s).any(func(item): return item.id == "idle_transport"), "loaded fleet is no longer idle")
	_check(_restore(s) == s, "cancel movement and ship damage survive loading while docked")
	var move := {"type":"SAIL_FLEET", "fleetId":f.id, "targetHexId":bay[7], "waypoints":[bay[2], bay[6]]}
	_fail(s, move.merged({"waypoints":[bay[4], bay[4]]}, true))
	_fail(s, move.merged({"targetHexId":bay[8]}, true))
	s = _run(s, move)
	f = s.fleets[0]
	_check(f.hexId != bay[0] and f.movesLeft == 0 and not f.march.is_empty() and f.march.back() == bay[7], "voyage continues over multiple months")
	_check(s.legions[0].hexId == f.hexId and not s.legions[0].has("boardMoves") and _restore(s) == s, "manifest, movement and route survive save at sea")
	_fail(s, {"type":"CANCEL_BOARD", "legionId":"private"})
	_fail(s, {"type":"RECRUIT_UNITS", "unitType":"light_infantry", "count":1, "legionId":"private"})
	_fail(s, {"type":"TRANSFER_SHIPS", "fleetId":f.id, "shipIds":[f.ships[0].id]})
	_fail(s, {"type":"LAND_FLEET", "fleetId":f.id, "targetHexId":bay[2]})
	_fail(s, {"type":"PLAN_MARCH", "unitKind":"legion", "unitId":"private", "targetHexId":bay[7]})
	var corrupt = s.duplicate(true)
	corrupt.fleets[0].ships[0].cargo.private.light_infantry += 1
	_check(_restore(corrupt) == null, "reject overreported passengers")
	corrupt = s.duplicate(true)
	corrupt.fleets[0].ships[0].cargo["missing"] = {"cavalry":1}
	_check(_restore(corrupt) == null, "reject passengers with no matching army")
	corrupt = s.duplicate(true)
	corrupt.fleets[0].march = [bay[0]]
	_check(_restore(corrupt) == null, "reject a teleporting route")
	s = _restore(s)
	for month in 3:
		if C.lookup(s.fleets, f.id).march.is_empty(): break
		s.pendingEvent = null
		s = _month(s)
	var arrived := C.lookup(s.fleets, f.id)
	_check(arrived.hexId == bay[7] and arrived.march.is_empty() and s.legions[0].hexId == bay[7], "automatic sailing arrives with passengers")
	s = _run(s, {"type":"LAND_FLEET", "fleetId":f.id, "targetHexId":bay[8]})
	_check(not s.legions[0].isEmbarked and s.legions[0].hexId == bay[8] and H.legion_total_moves_left(s.legions[0]) == 0, "landfall spends only the army's movement")
	_fail(s, {"type":"FORCED_MARCH", "legionId":"private"})
	_check(N.used(s, C.lookup(s.fleets, f.id)) == 0 and _restore(s) == s, "ships survive to sail back empty")


func _interception(s):
	var f := _fleet(s, "player", bay[0], ["galley"])
	f.ships[0].hp = 1
	s = _run(s, _board_action(f))
	# 另有空载运输舰时，也不能用它的余舱抵消战舰上的死亡。
	var spare := _fleet(s, "player", bay[0], ["transport"])
	s = _run(s, {"type":"TRANSFER_SHIPS", "fleetId":spare.id, "shipIds":[spare.ships[0].id], "targetFleetId":f.id})
	_fleet(s, rival, bay[2], ["heavy"])
	_fleet(s, rival, bay[7], ["galley"])
	var move := {"type":"SAIL_FLEET", "fleetId":f.id, "targetHexId":bay[7], "waypoints":[bay[1], bay[2]]}
	var peaceful = _run(s, move)
	_check(peaceful.battleReports.is_empty() and not peaceful.fleets[0].march.is_empty(), "neutral fleets do not block or interrupt")
	_war(s)
	var plan := Sea.route(s, s.fleets[0], bay[7], move.waypoints)
	_check(plan.danger == [bay[2]], "risk preview omits undiscovered enemies")
	var delayed = s.duplicate(true)
	delayed.fleets[0].movesLeft = 1
	delayed = _run(delayed, move)
	N.month(delayed)
	Sea.advance_routes(delayed, true)
	_check(delayed.battleReports.size() == 1 and delayed.battleReports[0].hexId == bay[2], "automatic sailing checks the first occupied step")
	s = _run(s, move)
	var report: Dictionary = s.battleReports[0]
	_check(s.battleReports.size() == 1 and report.kind == "naval" and report.hexId == bay[2], "intermediate interception stops a manual route")
	_check(report.attacker.lossTotal == 30 and report.attacker.sunk[0].lost == 30 and report.attacker.remaining == 0 and report.attacker.capacityAfter == 120, "empty transport cannot rescue anyone from the sunk galley")
	_check(report.attacker.passengers[0].before == 30 and report.attacker.passengers[0].remaining == 0, "the report keeps the lost army's own roll")
	_check(C.lookup(s.legions, "private").is_empty() and report.attacker.shipsAfter == 1 and s.fleets[0].march.is_empty(), "death is applied once and the defeated fleet drops its route")
	_check("海战" in L.outcome_title(report) and "桨帆战舰" in L.naval_losses(report.attacker) and _restore(s) == s, "naval report and survivors persist")
	var bad_report = s.duplicate(true)
	bad_report.battleReports[0].defenders = []
	_check(_restore(bad_report) == null, "reject an incomplete naval report before opening it")
	var collision = _coast()
	_fleet(collision, "player", bay[1], ["galley"])
	_fleet(collision, rival, bay[1], ["heavy"])
	Sea.resolve_contacts(collision)
	_war(collision)
	Sea.resolve_contacts(collision)
	Sea.resolve_contacts(collision)
	_check(collision.battleReports.size() == 1, "war starting on an occupied sea hex resolves the contact once")
	var convoys = _coast()
	_war(convoys)
	_fleet(convoys, "player", bay[1], ["transport"])
	_fleet(convoys, rival, bay[1], ["transport"])
	# 先用单格封闭海域，再开放退路。无火力的运输队只能相互避让。
	Sea.resolve_contacts(convoys, {bay[1]:C.lookup(convoys.hexes, bay[1])})
	_check(convoys.fleets.size() == 2 and convoys.battleReports.is_empty(), "trapped transports cannot sink one another")
	Sea.resolve_contacts(convoys)
	_check(convoys.battleReports.size() == 1 and convoys.battleReports[0].evaded and convoys.fleets[0].hexId != bay[1], "two unarmed convoys disengage without firing")


func _landings(s):
	var target: Dictionary = TR.hex_index(s)[bay[8]]
	target.ownerId = rival
	target.garrisonPower = 5000
	var f := _fleet(s, "player", bay[0], ["transport"])
	s.legions.append(M.new_legion("relief", "援军", "player", bay[0], {"archer":15}))
	T._refresh(s)
	s = _run(s, _board_action(f))
	s = _run(s, _board_action(f, "relief"))
	f = s.fleets[0]
	var tiles := TR.hex_index(s)
	N.depart(s, f)
	Battle.move_to(s, f, tiles[bay[7]], tiles)
	var land := {"type":"LAND_FLEET", "fleetId":f.id, "targetHexId":bay[8], "legionIds":["private"]}
	_fail(s, land)
	_war(s)
	_fail(s, land.merged({"legionIds":["private", "private"]}, true))
	var destroyed = _run(s, land)
	_check(C.lookup(destroyed.legions, "private").is_empty() and N.used(destroyed, destroyed.fleets[0]) == 15 and _restore(destroyed) == destroyed, "a wiped assault leaves only the reserve on board")
	tiles[bay[8]].garrisonPower = 140
	var failed = _run(s, land)
	var survivors := C.lookup(failed.legions, "private")
	var report: Dictionary = failed.battleReports.back()
	_check(not report.attackerWon and report.engagements[0].modifiers.has({"key":"amphibious", "value":10}), "contested landing incurs the amphibious penalty")
	_check(survivors.get("size", 0) > 0 and survivors.size < 30 and survivors.fleetId == f.id and survivors.hexId == bay[7], "failed landing survivors stay with their own fleet")
	_check(N.used(failed, failed.fleets[0]) == survivors.get("size", 0) + 15 and _restore(failed) == failed, "no duplication or second loss after a failed assault")
	_fail(failed, land.merged({"legionIds":["relief"]}, true))
	tiles[bay[8]].garrisonPower = 1
	var joint = _run(s, land.merged({"legionIds":[]}, true))
	_check(joint.battleReports.back().attackerWon and N.passengers(joint, joint.fleets[0]).is_empty(), "successful joint landing unloads both legions")
	_check(C.lookup(joint.legions, "relief").hexId == bay[8] and joint.fleets[0].hexId == bay[7] and _restore(joint) == joint, "joint attack leaves fleet offshore")
	tiles[bay[8]].ownerId = null
	tiles[bay[8]].garrisonPower = 0
	s = _run(s, land)
	_check(N.used(s, s.fleets[0]) == 15 and C.lookup(s.legions, "relief").fleetId == f.id, "partial landing only releases the selected seats")
	s = _run(s, {"type":"SAIL_FLEET", "fleetId":f.id, "targetHexId":bay[0]})
	_check(C.lookup(s.legions, "private").hexId == bay[8] and C.lookup(s.legions, "relief").hexId == s.fleets[0].hexId, "return trip only moves the remaining passengers")


func _civilians(s):
	s.colonists = {"hexId":bay[0], "movesLeft":1, "people":30, "landed":false}
	var embark := {"type":"EMBARK_COLONISTS", "targetHexId":bay[1]}
	var sail := {"type":"MOVE_COLONISTS", "targetHexId":bay[2]}
	var gold: int = s.resources.gold
	var plan := T.preview_march(s, "colonists", "colonists", bay[2], [bay[1]])
	_check(plan.fare == 5 and not plan.portName.is_empty() and plan.people == 24, "forecast shows departure, one fare and losses")
	var planned = _run(s, {"type":"PLAN_MARCH", "unitKind":"colonists", "unitId":"colonists", "targetHexId":bay[2], "viaHexIds":[bay[1]]})
	_check(planned.colonists.hexId == bay[0] and planned.colonists.seaPlan == [bay[1], bay[2]] and planned.resources.gold == gold, "march waits in port without charging")
	planned = _restore(planned)
	var poor = planned.duplicate(true)
	poor.resources.gold = 4
	_fail(poor, embark)
	planned = _run(planned, embark)
	_check(planned.resources.gold == gold - 5 and planned.colonists.people == 27 and planned.colonists.march == [bay[2]], "only confirmed departure charges and restores the remaining plan")
	_check(P.collect_end_month_reminders(planned).any(func(item): return item.id == "unescorted" and item.hexId == bay[1]), "unescorted civilian reminder locates the boat")
	planned.colonists.movesLeft = 1
	_fail(planned, embark.merged({"targetHexId":bay[2]}, true))
	planned = _run(planned, sail)
	_check(planned.resources.gold == gold - 5 and planned.colonists.people == 24 and planned.fleets.is_empty(), "second sea hex does not cost more or add permanent ships")
	_fleet(s, rival, bay[1], ["sloop"])
	var peaceful = _run(s, embark)
	_check(peaceful.colonists.people == 27 and peaceful.colonists.hexId == bay[1], "peaceful traffic allows civilian passage")
	_war(s)
	var routed = _run(s, embark)
	_check(routed.colonists.hexId == bay[0] and routed.colonists.people == 24 and routed.colonists.movesLeft == 0 and routed.resources.gold == gold - 5, "unescorted civilians lose people and return to a safe port")
	var trapped = planned.duplicate(true)
	_war(trapped)
	_fleet(trapped, rival, bay[1], ["sloop"])
	_fleet(trapped, rival, bay[2], ["sloop"])
	Sea.resolve_contacts(trapped)
	_check(not trapped.has("colonists"), "no retreat destroys the expedition")
	var f := _fleet(s, "player", bay[0], ["heavy", "heavy"])
	s = _run(s, {"type":"ESCORT_COLONISTS", "fleetId":f.id})
	_fail(s, {"type":"SAIL_FLEET", "fleetId":f.id, "targetHexId":bay[1]})
	s = _run(s, embark)
	f = C.lookup(s.fleets, f.id)
	_check(f.hexId == bay[1] and f.movesLeft == 0 and s.colonists.people == 27 and s.battleReports.size() == 1, "escort fights before any raid and travels at civilian speed")
	_check(not P.collect_end_month_reminders(s).any(func(item): return item.id == "unescorted"), "active escort suppresses the warning")
	_check(_restore(s) == s, "escort and last safe hex survive saving")
	s.colonists.movesLeft = 1
	N.month(s)
	s = _run(s, {"type":"MOVE_COLONISTS", "targetHexId":bay[0]})
	_check(not C.lookup(s.fleets, f.id).has("escorting") and s.colonists.landed, "the escort ends at landfall")


func _lost_port(s):
	_war(s)
	var f := _fleet(s, "player", bay[0], ["transport"])
	s = _run(s, _board_action(f))
	var tiles := TR.hex_index(s)
	tiles[bay[0]].occupierId = rival
	_fail(s, {"type":"CREATE_LEGION", "hexId":bay[0]})
	var surrounded = s.duplicate(true)
	surrounded.fleets[0].ships[0].hp = 73
	Sea.check_ports(s, tiles)
	_check(s.fleets[0].hexId != bay[0] and s.legions[0].hexId == s.fleets[0].hexId and not s.legions[0].has("boardMoves"), "port lost, passengers retreat with ships")
	var h: Dictionary = tiles[bay[0]]
	for id in H.get_neighbor_ids(h.q, h.r):
		if tiles.has(id) and tiles[id].terrain == "ocean": _fleet(surrounded, rival, id, ["galley"])
	var notes := Sea.check_ports(surrounded)
	_check(not notes.is_empty() and "被俘" in notes[0] and C.lookup(surrounded.fleets, f.id).is_empty() and C.lookup(surrounded.legions, "private").is_empty(), "trapped fleet and soldiers are accounted for as captives")
	var prize: Dictionary = surrounded.fleets.back()
	_check(prize.ownerId == rival and prize.hexId != bay[0] and prize.movesLeft == 0 and prize.ships[0].id == f.ships[0].id and prize.ships[0].hp == 73 and prize.ships[0].cargo.is_empty(), "captor receives the same damaged hull without soldiers or free movement")
	_check(_restore(surrounded) == surrounded, "captured hulls and an occupied port survive loading")


func _migration(s):
	for key in ["fleets", "shipOrders", "navySerial"]: s.erase(key)
	s.legions[0].isEmbarked = true
	var docked = _restore(s)
	_check(not docked.legions[0].isEmbarked and docked.fleets.is_empty(), "old port muster becomes an ordinary army")
	s.legions[0].hexId = bay[1]
	s.legions[0].movesLeft = 3
	s.colonists = {"people":24, "landed":false, "hexId":bay[2], "movesLeft":1}
	s = _restore(s)
	_check(s.legions[0].legacyVoyage and s.fleets.is_empty() and _restore(s) == s, "old sea army receives one voyage, no permanent ships")
	var gold: int = s.resources.gold
	s = _run(s, {"type":"MOVE_COLONISTS", "targetHexId":bay[1]})
	_check(s.resources.gold == gold and s.colonists.people == 21, "old civilian voyage continues without a retroactive fare")
	s = _move(s, bay[0])
	_check(not s.legions[0].has("legacyVoyage") and not s.legions[0].isEmbarked and s.fleets.is_empty(), "legacy status ends immediately on land")
	s.legions[0].movesLeft = 3
	_fail(s, {"type":"MOVE_OR_ATTACK_LEGION", "legionId":"private", "targetHexId":bay[1]})
