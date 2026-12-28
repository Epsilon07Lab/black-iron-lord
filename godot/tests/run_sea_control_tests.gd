extends "res://tests/run_naval_ops_tests.gd"

const SC = preload("res://scripts/engine/sea_control.gd")
const Brief = preload("res://scripts/ui/month_brief.gd")


func _initialize():
	quit(1)
	var s := _coast()
	_orders(s.duplicate(true))
	_relief(s.duplicate(true))
	_supply(s.duplicate(true))
	_patrol(s.duplicate(true))
	_changes_of_side(s.duplicate(true))
	_beacon(s.duplicate(true))
	_battery(s.duplicate(true))
	_support(s.duplicate(true))
	print("Sea control: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _orders(s: Dictionary):
	var port := C.lookup(s.hexes, bay[8])
	port.ownerId = rival
	port["npcPort"] = true
	var group := _fleet(s, "player", bay[7], ["ballista", "sloop"])
	var order := {"type":"BLOCKADE_PORT", "fleetId":group.id, "targetHexId":port.id}
	_fail(s, order)
	_war(s)
	_fail(s, order.merged({"targetHexId":bay[0]}, true))
	for kinds in [["heavy", "transport"], ["galley", "galley"]]:
		var weak := _fleet(s, "player", bay[7], kinds)
		_fail(s, order.merged({"fleetId":weak.id}, true))
	s = _run(s, order)
	group = s.fleets[0]
	_check(SC.active(s, group) and group.movesLeft == 0 and SC.embargoes(s, rival).size() == 1, "2 armed ships with 5 fire close one hostile port")
	_check(_restore(s) == s, "active blockade survives roundtrip")
	_fail(s, {"type":"PATROL_FLEET", "fleetId":group.id})
	for key in ["patrolling", "blockadeHexId", "interceptTurn", "march"]:
		var broken := s.duplicate(true)
		broken.fleets[0][key] = {"patrolling":true, "blockadeHexId":bay[5], "interceptTurn":s.turn + 1, "march":[bay[6]]}[key]
		_check(_restore(broken) == null, "reject inconsistent blockade " + key)
	var peace := s.duplicate(true)
	peace.wars.clear()
	W.sync_flags(peace)
	SC.reconcile(peace)
	_check(not peace.fleets[0].has("blockadeHexId"), "peace lifts blockade")
	var routed := s.duplicate(true)
	N.sink(routed, routed.fleets[0], routed.fleets[0].ships[1])
	SC.reconcile(routed)
	_check(not routed.fleets[0].has("blockadeHexId"), "falling below threshold lifts blockade")
	group.movesLeft = 2
	s = _run(s, {"type":"SAIL_FLEET", "fleetId":group.id, "targetHexId":bay[6]})
	_check(s.fleets[0].hexId == bay[6] and not SC.blocked(s, port.id, rival), "sailing away releases the port")


func _siege(s: Dictionary, where: String, port: String) -> Dictionary:
	var f := _fleet(s, rival, where, ["sloop", "ballista"])
	for ship in f.ships: ship.hp = 12
	f["blockadeHexId"] = port
	f.movesLeft = 0
	return f


func _facility(s: Dictionary, kind: String) -> void:
	s.districts[0].buildings.append({"id":kind + "-test", "type":kind, "level":1, "activeLevel":1, "monthsLeft":0})


func _relief(s: Dictionary):
	_war(s)
	_facility(s, "shipyard")
	s.resources.wood = 100
	s.colonists = {"hexId":bay[0], "movesLeft":1, "people":30, "landed":false}
	var target := _siege(s, bay[1], bay[0])
	var warships := _fleet(s, "player", bay[0], ["heavy", "heavy", "heavy", "transport"])
	warships.ships[1].hp = 70
	var cargo := _fleet(s, "player", bay[0], ["transport"])
	var charge := {"type":"BREAK_BLOCKADE", "fleetId":warships.id, "targetFleetId":target.id}
	T._refresh(s, true)
	_fail(s, {"type":"SAIL_FLEET", "fleetId":warships.id, "targetHexId":bay[1]})
	_fail(s, {"type":"EMBARK_COLONISTS", "targetHexId":bay[1]})
	_fail(s, {"type":"PLAN_MARCH", "unitKind":"colonists", "unitId":"colonists", "targetHexId":bay[2], "viaHexIds":[bay[1]]})
	_fail(s, charge.merged({"fleetId":cargo.id}, true))
	_fail(s, charge.merged({"targetFleetId":warships.id}, true))
	_check(C.lookup(Brief.advice(s), "blockaded_port").get("hexId") == bay[0], "monthly reminder points to the affected port")
	var outside := s.duplicate(true)
	var relief := _fleet(outside, "player", bay[2], ["heavy", "heavy", "heavy"])
	_fail(outside, {"type":"SAIL_FLEET", "fleetId":relief.id, "targetHexId":bay[0]})
	outside = _run(outside, {"type":"SAIL_FLEET", "fleetId":relief.id, "targetHexId":bay[1]})
	_check(not SC.blocked(outside, bay[0]) and outside.battleReports.back().kind == "naval", "outside fleet relieves a besieged port")
	s = _run(s, {"type":"BUILD_SHIP", "hexId":bay[0], "shipType":"sloop"})
	s = _run(s, {"type":"REPAIR_FLEET", "fleetId":warships.id})
	s = _run(s, _board_action(warships))
	_check(s.shipOrders.size() == 1 and C.lookup(s.fleets, warships.id).ships[1].hp == 100, "blockade does not stop building, repair or boarding")
	s = _run(s, charge)
	_check(not SC.blocked(s, bay[0]) and s.battleReports.back().defenders[0].legionName == target.name, "breakout fights the designated blockade fleet")
	_check(s.legions[0].hexId == bay[1] and _restore(s) == s, "troops remain on ship after a successful breakout")
	var fare: int = s.resources.gold
	s = _run(s, {"type":"EMBARK_COLONISTS", "targetHexId":bay[1]})
	_check(s.resources.gold == fare - 5, "a civilian voyage costs five only once the port is open")


func _supply(s: Dictionary):
	var tiles := TR.hex_index(s)
	_war(s)
	_facility(s, "trade_port")
	tiles[bay[8]].merge({"ownerId":"player","nodeType":"village","colony":"sea"}, true)
	var baseline: Dictionary = E.calculate_district_bonuses(s)
	var first := _siege(s, bay[1], bay[0])
	var one: Dictionary = E.calculate_district_bonuses(s)
	var other := _siege(s, bay[1], bay[0])
	var two: Dictionary = E.calculate_district_bonuses(s)
	_check(one.income == two.income and two.seaSupply.ports.size() == 1, "multiple blockaders do not stack")
	_check(is_equal_approx(float(one.typeBuildingGold.trade_port) * 2.0, float(baseline.typeBuildingGold.trade_port)), "port earns half its normal yield")
	_check(one.income.food < baseline.income.food and one.seaSupply.freight.isolated.names.has(tiles[bay[8]].name), "overseas supplies take an additional loss")
	var ledger: Dictionary = E.ledger(s, two)
	var record := E.sea_supply_lines(ledger)
	_check(record.any(func(line): return line.contains("35%") and line.contains("20") and line.contains("55%")), "base loss and extra blockade loss itemized")
	first.erase("blockadeHexId")
	_check(SC.blocked(s, bay[0]), "lifting one blockade does not cancel another")
	other.erase("blockadeHexId")
	_check(E.calculate_district_bonuses(s).income == baseline.income, "lifting last blockade fully restores output")
	# 同一片岛屿上的第二个港口仍有海路，不能把全岛一起算作断供。
	var alt := {}
	var far: Dictionary = tiles[bay[8]]
	for id in H.get_neighbor_ids(far.q, far.r):
		if tiles.has(id) and tiles[id].ownerId == null and H.hex_distance(tiles[id], tiles[bay[7]]) == 1:
			alt = tiles[id]
			break
	_check(not alt.is_empty(), "alternate coastal site")
	if alt.is_empty(): return
	alt.merge({"ownerId":"player", "terrain":"plains", "colony":"sea"}, true)
	_siege(s, bay[7], bay[8])
	_check(SC.isolated(s, TR.enclaves(s)).is_empty(), "open secondary port supplies the whole island")
	_siege(s, bay[7], alt.id)
	var cut := SC.isolated(s, TR.enclaves(s))
	_check(cut.has_all([alt.id, far.id]) and not cut.has(bay[0]), "only isolated island affected when both terminals close")


func _patrol(s: Dictionary):
	var guard := _fleet(s, "player", bay[3], ["heavy", "heavy", "transport"])
	var order := {"type":"PATROL_FLEET", "fleetId":guard.id}
	s = _run(s, order)
	guard = s.fleets[0]
	_check(guard.movesLeft == 0 and _restore(s) == s, "patrol spends movement and persists")
	var tiles := TR.hex_index(s)
	_check(SC.intercept(s, rival, bay[2], tiles).is_empty(), "patrol leaves neutral ships alone")
	_war(s)
	_check(SC.intercept(s, rival, bay[1], tiles).is_empty(), "patrol cannot reach two tiles")
	var runner := _fleet(s, rival, bay[2], ["transport"])
	runner.ships[0].hp = 1
	SC.intercept(s, rival, bay[2], tiles)
	_check(guard.hexId == bay[2] and guard.interceptTurn == s.turn and s.battleReports.size() == 1, "patrol sails into neighboring sea and engages")
	_check(SC.intercept(s, rival, bay[1], tiles).is_empty(), "one interception per month")
	guard.movesLeft = 1
	_check(C.lookup(Brief.advice(s), "idle_transport").is_empty(), "on-duty transport is not idle")
	s = _run(s, order)
	_check(not s.fleets[0].get("patrolling", false), "cancel patrol explicitly")
	s = _run(s, order)
	_check(SC.intercept(s, rival, bay[1], TR.hex_index(s)).is_empty(), "restarting patrol cannot bypass monthly limit")
	s.turn += 1
	_check(not SC.intercept(s, rival, bay[1], TR.hex_index(s)).is_empty(), "new month restores the interception")
	var civilian := _coast()
	_war(civilian)
	var landing := C.lookup(civilian.hexes, bay[8])
	landing.ownerId = "player"
	landing["colony"] = "sea"
	civilian = _run(civilian, {"type":"OPEN_SEA_ROUTE", "fromHexId":bay[0], "toHexId":bay[8]})
	civilian.seaRoutes[0].hexId = bay[1]
	var hunter := _fleet(civilian, rival, bay[2], ["sloop"])
	hunter["patrolling"] = true
	civilian.colonists = {"hexId":bay[0], "movesLeft":1, "people":30, "landed":false}
	civilian = _run(civilian, {"type":"EMBARK_COLONISTS", "targetHexId":bay[1]})
	_check(civilian.fleets[0].hexId == bay[1] and civilian.colonists.hexId == bay[0] and civilian.colonists.people == 24, "enemy patrol intercepts a civilian voyage once")
	_check(civilian.seaRoutes[0].plundered and civilian.seaTradeLedger.lost == civilian.seaRoutes[0].value, "the same interception reaches a merchant already in this sea")


func _changes_of_side(s: Dictionary):
	var ally: Dictionary = s.factions[1]
	var talks := s.duplicate(true)
	talks.pendingEnvoys = [{"factionId":ally.id, "kind":"trade"}]
	var war := W.start_war(talks, "player", rival, {"kind":"reparations", "hexIds":[]}, 2)
	war["allies"] = [ally.id]
	var reports := T._resolve_pending_envoys(talks)
	_check(reports[0].contains("撤回") and not talks.factions[1].hasTradePact, "pending trade mission cannot make a deal with the opposing wartime ally")
	ally.isVassalOfPlayer = true
	ally["vassalContract"] = C.default_vassal_contract()
	ally.vassalContract.militaryObligation = "exempt"
	_war(s)
	var prize := _fleet(s, rival, bay[3], ["sloop"])
	prize.ships[0].hp = 1
	_fleet(s, ally.id, bay[3], ["heavy", "heavy"])
	_check(not W.at_war(s, ally.id, rival), "exempt vassal starts neutral")
	s = _run(s, {"type":"VASSAL_ACTION", "mode":"set_contract", "militaryObligation":"standard", "factionId":ally.id})
	_check(W.at_war(s, ally.id, rival) and C.lookup(s.fleets, prize.id).is_empty(), "a vassal returning to service engages a co-located enemy immediately")


func _beacon(s: Dictionary):
	for k in s.resources: s.resources[k] = 500
	var d: Dictionary = s.districts[0]
	var initial := H.compute_player_vision(s)
	s = _run(s, {"type":"BUILD_BUILDING", "districtId":d.id, "buildingType":"lighthouse"})
	_check(SC.level(s, bay[0], "lighthouse") == 0, "lighthouse must finish first")
	for i in 2:
		s.pendingEvent = null
		s = _month(s)
	var tiles := TR.hex_index(s)
	var coast: Dictionary = tiles[bay[0]]
	var bright := H.compute_player_vision(s)
	_check(bright.visible.has(bay[3]) and tiles[bay[3]].explored, "finished lighthouse reveals water")
	var dark := s.duplicate(true)
	C.lookup(dark.districts[0].buildings, "lighthouse", "type").activeLevel = 0
	var no_light := H.compute_player_vision(dark)
	var new_sea := 0
	for id in bright.visible:
		if no_light.visible.has(id): continue
		_check(tiles[id].terrain == "ocean" and H.hex_distance(tiles[id], coast) <= 3, "lighthouse does not reveal inland tiles")
		new_sea += 1
	_check(new_sea > 0 and not initial.visible.has(bay[4]), "lighthouse increases sea vision")
	var f := _fleet(s, "player", bay[3], ["galley"])
	var pilot := _fleet(dark, "player", bay[3], ["galley"])
	# 固定到有浓雾的两次天气掷骰，对照相同海域的两支同型船。
	dark.rngState = 1975
	s.rngState = dark.rngState
	var weather := Sea._weather(dark, pilot, TR.hex_index(dark))
	var guided := Sea._weather(s, f, tiles)
	_check(weather.contains("浓雾") and guided.contains("灯塔") and f.movesLeft == 3 and pilot.movesLeft == 2, "lighthouse protects against the same fog roll")
	coast["occupierId"] = rival
	_check(not SC.lit(s, f, tiles), "occupied lighthouse is inactive")


func _battery(s: Dictionary):
	_war(s)
	var fort := C.lookup(s.hexes, bay[8])
	fort.ownerId = rival
	fort["npcBattery"] = 3
	_check(SC.dangers(s, [bay[7]]).danger.is_empty(), "fog hides enemy batteries")
	var f := _fleet(s, "player", bay[0], ["transport"])
	s = _run(s, _board_action(f))
	f = s.fleets[0]
	f.ships[0].hp = 20
	N.depart(s, f)
	var tiles := TR.hex_index(s)
	Battle.move_to(s, f, tiles[bay[6]], tiles)
	_fleet(s, "player", bay[7], ["transport"])
	_check(SC.dangers(s, [bay[7]]).danger.has(bay[7]), "visible coastal battery threatens the approach")
	s = _run(s, {"type":"SAIL_FLEET", "fleetId":f.id, "targetHexId":bay[7]})
	var report: Dictionary = s.battleReports.back()
	_check(report.battery and report.defenders[0].lossTotal == 30 and report.defenders[0].sunk.size() == 1, "battery records the exact hull and all losses")
	_check(C.lookup(s.legions, "private").is_empty() and s.fleets.size() == 1 and N.used(s, s.fleets[0]) == 0, "unused transports do not rescue a sinking ship")
	_check(SC.defend_coasts(s).is_empty() and s.fleets[0].ships[0].hp == 100, "entry and monthly fire share a single shot")
	_check(_restore(s) == s, "coastal battle and losses can be loaded")
	s.turn += 1
	SC.defend_coasts(s)
	_check(s.fleets[0].ships[0].hp == 70, "battery fires again next month at a stationary ship")
	var shore := _coast()
	_war(shore)
	for key in shore.resources: shore.resources[key] = 500
	shore = _run(shore, {"type":"BUILD_BUILDING", "districtId":shore.districts[0].id, "buildingType":"coastal_battery"})
	for i in 2:
		shore.pendingEvent = null
		shore = _month(shore)
	var raider := _fleet(shore, rival, bay[1], ["galley"])
	_check(SC.defend_coasts(shore).size() == 1 and raider.ships[0].hp < 100, "completed player battery fires on nearby enemies")


func _support(s: Dictionary):
	_war(s)
	var land := C.lookup(s.hexes, bay[8])
	land.ownerId = rival
	land.garrisonPower = 80
	var f := _fleet(s, "player", bay[0], ["transport", "ballista", "heavy"])
	s.legions.append(M.new_legion("relief", "援军", "player", bay[0], {"archer":15}))
	T._refresh(s)
	s = _run(s, _board_action(f))
	s = _run(s, _board_action(f, "relief"))
	f = s.fleets[0]
	N.depart(s, f)
	var tiles := TR.hex_index(s)
	Battle.move_to(s, f, tiles[bay[7]], tiles)
	var assault := {"type":"LAND_FLEET", "fleetId":f.id, "targetHexId":bay[8], "legionIds":[]}
	var joint = _run(s, assault)
	var mods: Array = joint.battleReports.back().engagements[0].modifiers
	_check(mods.has({"key":"naval_support", "value":10}) and C.lookup(mods, "amphibious", "key").is_empty(), "joint naval support cancels up to the landing penalty")
	f.ships[2].hp = 50
	assault.legionIds = ["private"]
	var solo = _run(s, assault)
	mods = solo.battleReports.back().engagements[0].modifiers
	_check(mods.has({"key":"naval_support", "value":7}) and mods.has({"key":"amphibious", "value":3}), "support falls with hull damage, leaving a net penalty")
	_check(_restore(solo) == solo, "supported landing report survives loading")
	var empty := _fleet(s, "player", bay[7], ["heavy", "heavy", "heavy"])
	_check(SC.support(s, empty) == 10, "gunfire cannot turn into an attack bonus")
	_fail(s, assault.merged({"fleetId":empty.id, "legionIds":[]}, true))
