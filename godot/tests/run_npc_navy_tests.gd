extends SceneTree

const T = preload("res://scripts/engine/turn_engine.gd")
const C = preload("res://scripts/engine/constants.gd")
const TR = preload("res://scripts/engine/territory.gd")
const F = preload("res://scripts/engine/factions.gd")
const H = preload("res://scripts/engine/hex_map.gd")
const W = preload("res://scripts/engine/war.gd")
const M = preload("res://scripts/engine/military.gd")
const Navy = preload("res://scripts/engine/navy.gd")
const Ops = preload("res://scripts/engine/naval_ops.gd")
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
	_crossing(false)
	_crossing(true)
	_civilian()
	_no_coast()
	_safe_shore()
	_foreign_coasts()
	_island_defense()
	_raid_response()
	_defend_claim()
	_observer()
	print("NPC navy tests: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


# 真实看海月结：在首趟民船、载兵舰队航行时读档并接着推演，直到有舰队空载返港。
func _observer() -> void:
	var s := T.create_new_game({"seed":42, "worldSize":"small", "observer":true, "npcExpansion":"high"})
	var voyages := {}
	var civilian := false
	var returned := false
	for i in 120:
		var result := T.dispatch_action(s, {"type":"END_MONTH"})
		if not result.ok:
			_check(false, "observer monthly action failed at turn %d" % s.turn)
			return
		s = result.state
		var index := TR.hex_index(s)
		var reload := false
		if not civilian:
			civilian = s.hexes.any(func(h):
				return h.get("outpost") is Dictionary and h.outpost.has("voyage") and index[h.outpost.voyage.hexId].terrain == "ocean"
			)
			if civilian: reload = true
		for fleet: Dictionary in s.fleets:
			var loaded := Navy.used(s, fleet) > 0
			if loaded and index[fleet.hexId].terrain == "ocean":
				if voyages.is_empty(): reload = true
				voyages[fleet.id] = fleet.get("npcHome", "")
			elif voyages.get(fleet.id) == fleet.hexId and not loaded:
				returned = true
		if reload:
			var restored: Variant = T.deserialize_game_state(T.serialize_game_state(s))
			_check(restored is Dictionary and restored == s, "observer save preserves ships, cargo, missions and civilian routes")
			if not restored is Dictionary: return
			s = restored
		if civilian and returned: break
	_check(civilian and not voyages.is_empty(), "observer runs civilian and military crossings without player orders")
	_check(returned, "an expedition reaches its home port without its passengers")


# 一条直线，三格本土、海峡和一个岛。没有陆路绕行，不给电脑任何初始舰船或船厂。
func _channel(distance: int, island_owner: Variant) -> Dictionary:
	var s := T.create_new_game({"race":"human", "seed":47, "worldSize":"small", "observer":true})
	s.hexes = []
	s.factions = [C.lookup(s.factions, "kyria")]
	var f: Dictionary = s.factions[0]
	f.capitalHexId = H.hex_id(-2, 0)
	f.treasury = 500
	f.powerRating = 140
	s["fleets"] = []
	s["shipOrders"] = []
	for q in range(-2, distance + 2):
		var water := q >= 1 and q <= distance
		var h := {"id":H.hex_id(q, 0), "q":q, "r":0, "name":"地块%d" % q, "nodeType":"none",
			"ownerId":f.id if q <= 0 else null if water else island_owner, "districtId":null,
			"terrain":"ocean" if water else "plains", "garrisonPower":0, "explored":true}
		s.hexes.append(h)
	var army: Dictionary = M.new_legion("expedition", "远征军", f.id, f.capitalHexId,
		{"light_infantry":90, "cavalry":30, "artillery":20})
	s.legions = [M.recalculate_legion(army, s)]
	return s


func _month(s: Dictionary) -> void:
	Navy.month(s)
	Ops.advance_routes(s)
	F.step_factions_month(s, C.roll.bind(s))
	Ops.check_ports(s)
	TR.step_outposts_month(s)
	T._advance_calendar(s)


func _crossing(war: bool) -> void:
	var s := _channel(8, "player" if war else "kyria")
	var f: Dictionary = s.factions[0]
	var index := TR.hex_index(s)
	var base: Dictionary = index[H.hex_id(0, 0)]
	var island: Dictionary = s.hexes.back()
	if war:
		s.observer = false
		island.garrisonPower = 45
		W.start_war(s, f.id, "player", {"kind":"conquest", "hexIds":[island.id]}, 0)
	else:
		island["npcPort"] = true
		island["colony"] = "sea"
	var started := false
	var delivered := false
	var landed := false
	var returned := false
	var at_sea := 0
	var seats := {}
	for i in 32:
		_month(s)
		var army := C.lookup(s.legions, "expedition")
		if army.is_empty(): break
		if not s.shipOrders.is_empty():
			started = true
			_check(Navy.yard(s, base.id, f.id, index) > 0, "ships must be ordered at the active home shipyard")
		if s.fleets.is_empty():
			_check(index[army.hexId].q <= 0 and not army.isEmbarked, "no free crossing while building")
		if army.isEmbarked:
			var fleet := C.lookup(s.fleets, army.fleetId)
			_check(fleet.hexId == army.hexId and Navy.used(s, fleet) == Navy.load_cost(s, army), "the manifest follows its fleet")
			if index[army.hexId].terrain == "ocean":
				at_sea += 1
				if seats.is_empty():
					seats = army.units.duplicate()
					_check(Navy.load_cost(s, army) > 240 and Navy.capacity(fleet) >= Navy.load_cost(s, army), "heavy forces wait for enough real transports")
					_check(fleet.ships.any(func(ship): return Navy.SHIPS[ship.type].fire > 0), "escort and transports share one fleet")
				_check(army.units == seats, "no recruits or upgrades at sea")
		if not landed and army.hexId == island.id and not army.isEmbarked:
			landed = true
			delivered = army.movesLeft == 0 and W.controller_of(island) == f.id
		if landed and s.fleets.any(func(ship): return ship.hexId == base.id and Navy.used(s, ship) == 0):
			returned = true
			break
	_check(started and at_sea >= 2, "a real multi-month sea passage precedes the landing")
	_check(delivered and returned, "the army stays ashore and the fleet returns (%s)" % ("assault" if war else "domestic port"))
	if war:
		_check(s.battleReports.any(func(r): return r.hexId == island.id and r.engagements.any(func(e):
			return e.modifiers.any(func(m): return m.key == "amphibious" and m.value == 10))), "NPC assault bears the 10 percent penalty")


func _civilian() -> void:
	var s := _channel(4, null)
	var f: Dictionary = s.factions[0]
	var index := TR.hex_index(s)
	var base: Dictionary = index[H.hex_id(0, 0)]
	var site: Dictionary = s.hexes.back()
	f.influence = C.NPC_INFLUENCE_CAP
	TR.step_npc_expansion(s, f, index)
	_check(site.get("outpost") == null, "ordinary coasts cannot be used to sail")
	base["npcPort"] = true
	base["occupierId"] = "player"
	TR.step_npc_expansion(s, f, index)
	_check(site.get("outpost") == null, "an occupied port provides no passage")
	base.occupierId = null
	var money := int(f.treasury)
	TR.step_npc_expansion(s, f, index)
	_check(site.get("outpost") is Dictionary and f.treasury == money - TR.outpost_cost(s, f.id).gold - 5, "one rental per voyage")
	_check(TR.valid_voyage(site.outpost, site, index), "the planned route can be saved")
	var malformed: Dictionary = site.outpost.duplicate(true)
	malformed.voyage.march = ["1,0", "2,0", "1,0", "2,0", "3,0", "4,0", site.id]
	_check(not TR.valid_voyage(malformed, site, index), "looping voyages are rejected")
	for i in range(1, 4):
		TR.step_outposts_month(s)
		var boat: Dictionary = site.outpost.voyage
		_check(boat.hexId == H.hex_id(i, 0) and boat.people == 30 - 3 * i, "civilian ships move one cell a month")
	var attacked := s.duplicate(true)
	var fleet := {"name":"阻击舰队", "ownerId":"player", "hexId":H.hex_id(3, 0), "ships":[{"type":"galley"}]}
	attacked.fleets.append(fleet)
	_check(TR.intercept_voyages(attacked, fleet).is_empty(), "neutral fleets coexist")
	W.start_war(attacked, f.id, "player", {"kind":"conquest", "hexIds":[]}, 0)
	fleet.ships = [{"type":"transport"}]
	_check(TR.intercept_voyages(attacked, fleet).is_empty(), "transports cannot intercept civilian shipping")
	fleet.ships = [{"type":"galley"}]
	var intercepted := TR.intercept_voyages(attacked, fleet)
	var retreat: Dictionary = attacked.hexes.back().outpost.voyage
	_check(not intercepted.is_empty() and retreat.hexId == H.hex_id(2, 0) and retreat.people == 18, "an intercepted boat retreats one cell and loses people")
	_check(TR.valid_voyage(attacked.hexes.back().outpost, attacked.hexes.back(), TR.hex_index(attacked)), "an intercepted boat can be saved")
	TR.step_outposts_month(attacked)
	_check(retreat.hexId == H.hex_id(2, 0), "the encounter ends this month's move")
	for i in int(site.outpost.monthsLeft): TR.step_outposts_month(s)
	_check(Navy.port(s, site.id, f.id, index) and s.fleets.is_empty(), "the colony opens a port without creating a warship")


func _no_coast() -> void:
	var s := _channel(2, null)
	s.hexes.resize(3)
	for i in 6: _month(s)
	_check(s.fleets.is_empty() and s.shipOrders.is_empty() and not s.hexes.any(func(h):
		return h.has("npcPort") or h.has("npcWorks")), "inland countries do not build navies")


func _build(s: Dictionary, h: Dictionary, kind: String) -> Dictionary:
	var ordered: Variant = Navy.act(s, {"type":"BUILD_SHIP", "hexId":h.id, "shipType":kind}, h.ownerId)
	_check(ordered is String, "ship order succeeds")
	for i in int(Navy.SHIPS[kind].months): Navy.month(s)
	return s.fleets.back()


func _safe_shore() -> void:
	var s := _channel(4, "kyria")
	var f: Dictionary = s.factions[0]
	var index := TR.hex_index(s)
	var home: Dictionary = index["0,0"]
	var lost: Dictionary = index["5,0"]
	var land_bridge: Dictionary = index["2,0"]
	land_bridge.terrain = "plains"
	for h in [home, lost]:
		h["npcPort"] = true
		h["npcShipyard"] = 1
	var fleet := _build(s, lost, "transport")
	var passenger: Dictionary = M.recalculate_legion(M.new_legion("guard","卫队",f.id,lost.id,{"archer":20}),s)
	s.legions.append(passenger)
	Navy.act(s, {"type":"BOARD_FLEET", "fleetId":fleet.id, "legionId":passenger.id}, f.id)
	Ops.act(s, {"type":"SAIL_FLEET", "fleetId":fleet.id, "targetHexId":"4,0"}, f.id)
	fleet["npcHome"] = lost.id
	lost.npcPort = false
	lost.npcShipyard = 0
	var land: Array = s.hexes.filter(func(h): return h.ownerId == f.id)
	var plan := AI.step(s, f, index, land, s.legions, {}, {}, {})
	_check(passenger.hexId == lost.id and not passenger.isEmbarked, "stranded troops disembark on the only reachable friendly coast")
	_check(not plan.acted.has("expedition") and s.shipOrders.any(func(o): return o.hexId == home.id),
		"an unreachable outpost cannot pin a home army or prevent a replacement fleet")
	land_bridge.ownerId = f.id
	land_bridge["npcPort"] = true
	land.append(land_bridge)
	Navy.month(s)
	AI.step(s, f, index, land, s.legions, {}, {}, {})
	_check(fleet.hexId == land_bridge.id, "retreat via a reachable alternative port without crossing the land bridge")


func _foreign_coasts() -> void:
	var s := _channel(4, "fritz")
	var f: Dictionary = s.factions[0]
	var port := C.lookup(s.hexes, "0,0")
	var target: Dictionary = s.hexes.back()
	var capital: Dictionary = target.duplicate()
	capital.q += 1
	capital.id = H.hex_id(capital.q, 0)
	s.hexes.append(capital)
	var foe: Dictionary = F.create_initial_factions({"fritz":capital.id})[0]
	s.factions.append(foe)
	f.personality = "expansionist"
	f.influence = C.NPC_INFLUENCE_CAP
	s.turn = C.NPC_WAR_START_TURN
	port["npcPort"] = true
	port["npcShipyard"] = 1
	var index := TR.hex_index(s)
	var army: Dictionary = s.legions[0]
	army.units = C.empty_units().merged({"light_infantry":90},true)
	army.merge(M.recalculate_legion(army,s),true)
	_build(s, port, "transport")
	_check(AI.conquest_coasts(s, f, index).is_empty(), "an unescorted transport cannot open an overseas claim")
	_build(s, port, "galley")
	_check(AI.conquest_coasts(s, f, index).is_empty(), "a separate warship is not a mixed fleet")
	AI._assemble(s, f, s.fleets)
	army.units.artillery = 20
	_check(AI.conquest_coasts(s, f, index).is_empty(), "transport capacity must fit the whole military expedition")
	army.units.artillery = 0
	target.ownerId = "player"
	_check(AI.conquest_coasts(s, f, index).is_empty(), "sea claims never target the player")
	target.ownerId = foe.id
	_check(AI.conquest_coasts(s, f, index) == {foe.id:[target.id]}, "only the reachable non-capital shore may be claimed")
	f.truces = {foe.id:s.turn + 1}
	W._npc_declare(s, func(): return 0.0, [], [])
	_check(s.wars.is_empty(), "peace treaties block naval campaigns")
	s.turn += 1
	W._npc_declare(s, func(): return 0.0, [], [])
	_check(s.wars.size() == 1 and s.wars[0].phase == "play" and s.wars[0].goal.hexIds == [target.id] and
		f.influence == C.NPC_INFLUENCE_CAP - W.claim_cost(f, "conquest", 1), "a paid diplomatic play precedes an invasion")


func _island_defense() -> void:
	var s := _channel(2, "fritz")
	var f: Dictionary = s.factions[0]
	var island: Dictionary = s.hexes.back()
	var base := C.lookup(s.hexes, "0,0")
	base["npcPort"] = true
	base["npcShipyard"] = 1
	var homeland := island.duplicate()
	homeland.q += 2
	homeland.id = H.hex_id(homeland.q, 0)
	s.hexes.append(homeland)
	var foe: Dictionary = F.create_initial_factions({"fritz":homeland.id})[0]
	s.factions.append(foe)
	var attacking: Dictionary = s.legions[0]
	attacking.hexId = base.id
	attacking.units = C.empty_units().merged({"light_infantry":100}, true)
	attacking.merge(M.recalculate_legion(attacking, s), true)
	var defending: Dictionary = M.new_legion("isolated", "孤岛守军", foe.id, island.id, {"light_infantry":40})
	s.legions.append(M.recalculate_legion(defending, s))
	W.start_war(s, f.id, foe.id, {"kind":"conquest", "hexIds":[island.id]}, 0)
	var fleet := _build(s, base, "transport")
	Navy.act(s, {"type":"BOARD_FLEET", "fleetId":fleet.id, "legionId":attacking.id}, f.id)
	Ops.act(s, {"type":"SAIL_FLEET", "fleetId":fleet.id, "targetHexId":"2,0"}, f.id)
	var lost := s.duplicate(true)
	C.lookup(lost.hexes, island.id).garrisonPower = 500
	var failed: Variant = Ops.act(lost, {"type":"LAND_FLEET", "fleetId":fleet.id, "targetHexId":island.id}, f.id)
	var survivors := C.lookup(lost.legions, attacking.id)
	_check(failed is String and not lost.battleReports.back().attackerWon, "soldiers may fail to take a fortified shore")
	_check(not survivors.is_empty() and survivors.isEmbarked and Navy.used(lost, lost.fleets[0]) == survivors.get("size", 0) and
		lost.battleReports.back().attacker.lossTotal == 100 - survivors.get("size", 0), "failed assault losses are removed from ship manifests")
	var outcome: Variant = Ops.act(s, {"type":"LAND_FLEET", "fleetId":fleet.id, "targetHexId":island.id}, f.id)
	var report: Dictionary = s.battleReports.back()
	_check(outcome is String and report.get("amphibious", false) and not report.playerInvolved and report.occupied, "observer can review NPC landing reports")
	_check(report.defenders[0].destroyed and report.defenders[0].lossTotal == 40 and report.defenders[0].losses.light_infantry == 40
		and C.lookup(s.legions, defending.id).is_empty(), "isolated defenders cannot retreat to the mainland, full losses are reported")
	_check(attacking.hexId == island.id and not attacking.isEmbarked and Navy.used(s, fleet) == 0 and
		attacking.size + report.attacker.lossTotal == 100, "winning assault disembarks only survivors")


func _raid_response() -> void:
	var s := _channel(3, "fritz")
	var f: Dictionary = s.factions[0]
	var index := TR.hex_index(s)
	var base: Dictionary = index["0,0"]
	var foe: Dictionary = index["4,0"]
	foe["npcPort"] = true
	foe["npcShipyard"] = 1
	s.factions.append(F.create_initial_factions({"fritz":foe.id})[0])
	base["npcPort"] = true
	base["npcShipyard"] = 1
	var defender := _build(s, base, "galley")
	var rival := _build(s, foe, "sloop")
	Ops.act(s, {"type":"SAIL_FLEET", "fleetId":rival.id, "targetHexId":"1,0"}, foe.ownerId)
	W.start_war(s, f.id, foe.ownerId, {"kind":"conquest", "hexIds":[foe.id]}, 0)
	AI.step(s, f, index, s.hexes.filter(func(h): return h.ownerId == f.id), s.legions, {foe.ownerId:true}, {}, {})
	_check(s.battleReports.any(func(r): return r.kind == "naval" and r.hexId == "1,0") and
		Navy.passengers(s, defender).is_empty(), "warships engage a threat outside their base before loading soldiers")


func _defend_claim() -> void:
	var s := _channel(3, "fritz")
	var index := TR.hex_index(s)
	var f: Dictionary = s.factions[0]
	var base: Dictionary = index["0,0"]
	var foe: Dictionary = index["4,0"]
	s.factions.append(F.create_initial_factions({"fritz":foe.id})[0])
	for h in [base, foe]:
		h["npcPort"] = true
		h["npcShipyard"] = 1
	var guard := _build(s, base, "galley")
	var rival := _build(s, foe, "galley")
	Ops.act(s, {"type":"SAIL_FLEET", "fleetId":rival.id, "targetHexId":"2,0"}, foe.ownerId)
	var war := W.start_war(s, foe.ownerId, f.id, {"kind":"conquest", "hexIds":[base.id]}, 2)
	var land: Array = s.hexes.filter(func(h): return h.ownerId == f.id)
	AI.step(s, f, index, land, s.legions, {}, {}, {})
	_check(guard.get("npcGuard") == base.id and guard.hexId == "1,0" and s.battleReports.is_empty(), "staging warships may cover the threatened coast without attacking in peacetime")
	var peaceful := s.duplicate(true)
	peaceful.wars.clear()
	Navy.month(peaceful)
	var index_after := TR.hex_index(peaceful)
	AI.step(peaceful, peaceful.factions[0], index_after, peaceful.hexes.filter(func(h): return h.ownerId == f.id), peaceful.legions, {}, {}, {})
	_check(peaceful.fleets[0].hexId == base.id and not peaceful.fleets[0].has("npcGuard"), "defenders return by sea when the claim is settled")
	war.phase = "war"
	war.monthsLeft = 0
	Navy.month(s)
	AI.step(s, f, index, land, s.legions, {foe.ownerId:true}, {}, {})
	_check(s.battleReports.size() == 1 and s.battleReports[0].hexId == "2,0", "an evenly matched guard sails to meet a visible raider on its own hex")
