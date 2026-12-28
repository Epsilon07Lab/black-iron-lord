extends SceneTree

const T = preload("res://scripts/engine/turn_engine.gd")
const H = preload("res://scripts/engine/hex_map.gd")
const N = preload("res://scripts/engine/navy.gd")
const Trade = preload("res://scripts/engine/sea_trade.gd")
const Ops = preload("res://scripts/engine/naval_ops.gd")
const FROM := "0,0"
const TO := "4,0"
const OPEN := {"type":"OPEN_SEA_ROUTE", "fromHexId":FROM, "toHexId":TO}
var checks := 0
var failures := 0


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _state(first := "player", last := "player") -> Dictionary:
	var s := {"turn":1, "year":1, "month":1, "season":"winter", "rngState":42, "race":"human",
		"resources":{"gold":100}, "fleets":[], "legions":[], "districts":[], "factions":[],
		"shipOrders":[], "seaRoutes":[], "navySerial":0, "wars":[], "hexes":[], "battleReports":[]}
	for owner in ["red", "blue"]:
		s.factions.append({"id":owner, "alive":true, "name":owner, "race":"human", "treasury":100,
			"atWarWithPlayer":false, "hasTradePact":false})
	for i in 5:
		var port := i in [0, 4]
		var h := {"id":"%d,0" % i, "q":i, "r":0, "name":"港湾%d" % i, "explored":port,
			"terrain":"plains" if port else "ocean", "ownerId":null}
		if port:
			h.ownerId = first if i == 0 else last
			if h.ownerId == "player": h["colony"] = "sea"
			else: h["npcPort"] = true
		s.hexes.append(h)
	s.hexes.append({"id":"1,-1", "q":1, "r":-1, "name":"海峡", "terrain":"ocean", "ownerId":null})
	return s


func _fleet(s: Dictionary, owner: String, pos: String, types: Array) -> Dictionary:
	var ships := []
	for kind in types:
		ships.append({"id":"ship-%d-%d" % [s.navySerial, ships.size()], "hp":100, "type":kind, "cargo":{}})
	return N._new_fleet(s, owner, pos, ships)


func _escort(s: Dictionary, f: Dictionary) -> Variant:
	return Trade.act(s, {"type":"ESCORT_MERCHANT", "fleetId":f.id, "routeId":s.seaRoutes[0].id})


func _next(s: Dictionary) -> Array:
	s.turn += 1
	for f: Dictionary in s.fleets: f.movesLeft = N.speed(f)
	return Trade.month(s)


func _roundtrip(s: Dictionary) -> Dictionary:
	var loaded: Dictionary = T._normalize(JSON.parse_string(T.serialize_game_state(s)))
	_check(Trade.restore(loaded) and loaded == s, "Sea routes survive a JSON round trip")
	return loaded


func _journey() -> void:
	var s := _state()
	var original := s.duplicate(true)
	var options := Trade.candidates(s, FROM)
	_check(s == original and options.size() == 1 and options[0].path == [FROM, "1,0", "2,0", "3,0", TO], "Path includes both ports, is sea-only and pure")
	s.hexes[2].terrain = "plains"
	_check(Trade.act(s, OPEN) is Dictionary and s.seaRoutes.is_empty(), "No port linkage through a land bridge")
	s.hexes[2].terrain = "ocean"
	_check(Trade.act(s, OPEN) is String and s.resources.gold == 100, "Opening a route grants no gold")
	var before := s.duplicate(true)
	_check(Trade.act(s, OPEN) is Dictionary and Trade.act(s, {"type":"OPEN_SEA_ROUTE", "fromHexId":TO, "toHexId":FROM}) is Dictionary and s == before, "No duplicate or mirrored domestic routes")
	var r: Dictionary = s.seaRoutes[0]
	Trade.month(s)
	Trade.month(s)
	_check(r.hexId == "1,0" and s.resources.gold == 100 and not s.has("seaTradeLedger"), "One step per month, never paid in transit")
	_next(s)
	s = _roundtrip(s)
	r = s.seaRoutes[0]
	_next(s)
	_next(s)
	Trade.month(s)
	_check(r.hexId == TO and r.direction == -1 and s.resources.gold == 100 + r.value and s.seaTradeLedger.earned == r.value, "Pay once upon arrival and turn around")
	for i in 4: _next(s)
	_check(r.hexId == FROM and r.direction == 1 and s.resources.gold == 100 + 2 * r.value, "Returning cargo pays only upon homecoming")
	_next(s)
	var close := {"type":"CLOSE_SEA_ROUTE", "routeId":r.id}
	_check(Trade.act(s, close, "red") is Dictionary and Trade.act(s, close) is String, "Only the owner may retire a merchant")
	_check(Trade.act(s, OPEN) is String and s.resources.gold == 100 + 2 * r.value, "Closing and reopening cannot cash in a shipment")


func _foreign() -> void:
	var s := _state("player", "red")
	_check(Trade.act(s, OPEN) is Dictionary, "A foreign port requires a pact")
	s.factions[0].hasTradePact = true
	s.hexes[4].explored = false
	_check(Trade.candidates(s, FROM).is_empty(), "Unknown foreign port is not exposed")
	s.hexes[4].explored = true
	_check(Trade.act(s, OPEN) is String, "Known trading partner accepts a merchant")
	var r: Dictionary = s.seaRoutes[0]
	var guard := _fleet(s, "player", FROM, ["galley"])
	_check(_escort(s, guard) is String, "Assign an armed escort")
	Trade.month(s)
	for i in 3: _next(s)
	_check(r.hexId == TO and guard.hexId == "3,0" and guard.movesLeft == 0 and s.resources.gold == 100 + r.value, "A warship waits outside the foreign port")
	s = _roundtrip(s)
	guard = s.fleets[0]
	r = s.seaRoutes[0]
	s.factions[1].atWarWithPlayer = true
	var rival := _fleet(s, "blue", "2,0", ["sloop"])
	rival["patrolling"] = true
	rival.ships[0].hp = 1
	_next(s)
	_check(r.hexId == guard.hexId and r.hexId == "3,0", "Merchant reunites with the waiting escort without teleporting")
	_check(rival.ships.is_empty() and not r.plundered, "The offshore escort also defends the first return step against patrols")
	s.factions[0].hasTradePact = false
	Trade.check_routes(s)
	_check(s.seaRoutes.is_empty() and not guard.has("escortRouteId"), "Ending a pact retires both countries' routes and releases the escort")


func _blockade() -> void:
	var s := _state()
	s.factions[0].atWarWithPlayer = true
	var enemy := _fleet(s, "red", "1,-1", ["galley", "heavy"])
	enemy["blockadeHexId"] = FROM
	_check(Trade.act(s, OPEN) is Dictionary, "A blockaded port cannot open a new route")
	enemy.erase("blockadeHexId")
	Trade.act(s, OPEN)
	var r: Dictionary = s.seaRoutes[0]
	Trade.month(s)
	enemy["blockadeHexId"] = FROM
	_next(s)
	_check(r.hexId == "1,0" and s.resources.gold == 100 and "封锁" in Trade.status(s, r), "Blockade freezes an existing voyage without paying")
	enemy.erase("blockadeHexId")
	_next(s)
	_check(r.hexId == "2,0", "An unblocked ship resumes at the next actual hex")
	s.hexes[4]["occupierId"] = "red"
	Trade.check_routes(s)
	_check(s.seaRoutes.is_empty(), "Occupation retires an invalid route")


func _plunder() -> void:
	var s := _state()
	s.factions[0].atWarWithPlayer = true
	var patrol := _fleet(s, "red", "1,-1", ["galley"])
	patrol["patrolling"] = true
	_fleet(s, "pirates", "2,0", ["galley"])
	var offer: Dictionary = Trade.candidates(s, FROM)[0]
	_check(offer.danger == ["1,0"] and "巡逻舰" in offer.risk and "海盗" not in offer.risk, "Only the visible patrol is identified in the route and warning")
	Trade.act(s, OPEN)
	var r: Dictionary = s.seaRoutes[0]
	Trade.month(s)
	_check(patrol.hexId == r.hexId and patrol.interceptTurn == s.turn and r.plundered, "Patrol intercepts a merchant entering an adjacent hex")
	var loot := floori(float(r.value) * 0.5)
	_check(s.resources.gold == 100 and s.seaTradeLedger.lost == r.value and s.factions[0].treasury == 100 + loot, "Only unrealized cargo is lost, and the raider receives its share")
	_check(Trade.intercept(s, patrol).is_empty() and s.factions[0].treasury == 100 + loot, "No second raid on empty cargo")
	s = _roundtrip(s)
	r = s.seaRoutes[0]
	_next(s)
	_check(r.plundered and r.hexId == "2,0" and s.seaTradeLedger.turn < s.turn, "Second enemy cannot raid the same shipment in a later month")
	_next(s)
	_next(s)
	_check(r.hexId == TO and not r.plundered and s.resources.gold == 100, "An empty ship reloads without a payoff")
	s = _state("red", "red")
	s.factions[0].atWarWithPlayer = true
	Trade.month(s)
	r = s.seaRoutes[0]
	var hunter := _fleet(s, "player", "1,-1", ["sloop"])
	var action := {"type":"SAIL_FLEET", "fleetId":hunter.id, "targetHexId":r.hexId}
	_check(Ops.act(s, action) is String and r.plundered and s.resources.gold == 100 + loot and s.seaTradeLedger.plunder == loot, "A player warship moving onto an NPC merchant seizes carried cargo")
	# 同一场截击，无人旁观时也要在第一格停下，不能额外掷一次天气。
	var hidden := _state("red", "red")
	Trade.month(hidden)
	var raider := _fleet(hidden, "pirates", "1,-1", ["sloop"])
	var watched := hidden.duplicate(true)
	watched["observer"] = true
	var sail := {"type":"SAIL_FLEET", "fleetId":raider.id, "targetHexId":"3,0"}
	for game in [hidden, watched]:
		Ops.act(game, sail, "pirates")
		_check(game.fleets[0].hexId == "1,0" and game.fleets[0].march.is_empty() and game.seaRoutes[0].plundered and game.rngState == 42, "merchant interception always stops movement")


func _declaration() -> void:
	var s := _state()
	var visitor := _fleet(s, "red", "1,0", ["galley"])
	Trade.act(s, OPEN)
	Trade.month(s)
	var r: Dictionary = s.seaRoutes[0]
	_check(visitor.hexId == r.hexId and not r.plundered, "Peaceful warships do not seize cargo")
	s.factions[0].atWarWithPlayer = true
	Ops.resolve_contacts(s)
	var taken: int = s.factions[0].treasury
	Ops.resolve_contacts(s)
	_check(r.plundered and taken > 100 and s.factions[0].treasury == taken, "A declaration triggers a single raid before either vessel can leave")


func _guards() -> void:
	var s := _state()
	Trade.act(s, OPEN)
	var guard := _fleet(s, "player", FROM, ["heavy"])
	var other := _fleet(s, "player", FROM, ["sloop"])
	var transport := _fleet(s, "player", FROM, ["transport"])
	_check(_escort(s, transport) is Dictionary, "Unarmed transports cannot guard merchants")
	guard.ships[0].cargo["army"] = {"cavalry":1}
	_check(_escort(s, guard) is Dictionary, "Occupied holds prevent commercial escort duty")
	guard.ships[0].cargo.clear()
	guard["escorting"] = true
	_check(_escort(s, guard) is Dictionary, "Colonial escort duty is exclusive")
	guard.erase("escorting")
	_check(_escort(s, guard) is String and _escort(s, other) is Dictionary, "Only one escort per route")
	_check(Ops.route(s, guard, "1,0").has("error"), "An assigned fleet cannot break formation by sailing independently")
	var pirate := _fleet(s, "pirates", "1,0", ["sloop"])
	pirate.ships[0].hp = 1
	Trade.month(s)
	_check(not s.seaRoutes[0].plundered and guard.hexId == "1,0" and guard.movesLeft == 0 and pirate.ships.is_empty(), "The escort fights first and prevents plunder")
	_check(_escort(s, guard) is String and not guard.has("escortRouteId"), "A manual toggle releases the escort at its current hex")
	_check(_escort(s, guard) is String, "Rejoin the merchant at sea")
	guard.ships[0].hp = 1
	_fleet(s, "pirates", "2,0", ["heavy"])
	_next(s)
	_check(guard.ships.is_empty() and s.seaRoutes[0].plundered and s.seaTradeLedger.lost == s.seaRoutes[0].value, "An escort lost in combat cannot protect the cargo")


func _ai_and_saves() -> void:
	var s := _state("red", "blue")
	s["observer"] = true
	_fleet(s, "red", FROM, ["transport", "sloop"])
	var news := Trade.month(s)
	_check(s.seaRoutes.size() == 2 and not news.is_empty(), "Peacetime NPC trade is visible in observer mode")
	_check(s.fleets.size() == 2 and s.fleets.back().has("escortRouteId") and s.fleets.back().hexId == "1,0", "The AI splits an escort from a bigger fleet and sails with the merchant")
	s = _roundtrip(s)
	for i in 3: _next(s)
	_check(s.factions[0].treasury > 100 and s.factions[1].treasury > 100 and not s.has("seaTradeLedger"), "Both NPCs receive cargo revenue outside the player ledger")
	s = _state()
	s.erase("seaRoutes")
	_check(Trade.restore(s) and s.seaRoutes.is_empty(), "Older saves gain empty merchant data")
	Trade.act(s, OPEN)
	_escort(s, _fleet(s, "player", FROM, ["galley"]))
	var corrupt := s.duplicate(true)
	corrupt.seaRoutes[0].value += 1000
	_check(not Trade.restore(corrupt), "Reject inflated cargo value")
	corrupt = s.duplicate(true)
	corrupt.seaRoutes[0].path[1] = "2,0"
	_check(not Trade.restore(corrupt), "Reject repeated or skipped sea tiles")
	corrupt = s.duplicate(true)
	corrupt.seaRoutes[0].direction = -1
	_check(not Trade.restore(corrupt), "Reject a direction beyond the route")
	corrupt = s.duplicate(true)
	corrupt.fleets[0].hexId = "1,0"
	_check(not Trade.restore(corrupt), "Reject an escort separated from the merchant")
	corrupt = s.duplicate(true)
	corrupt.fleets[0].escortRouteId = "ghost"
	_check(not Trade.restore(corrupt), "Reject an escort without a valid route")


func _campaign() -> void:
	var s: Dictionary = T.create_new_game({"race":"human", "seed":75, "worldSize":"small"})
	var tiles := H.index_hexes(s.hexes)
	var home: Dictionary = tiles[s.districts[0].hexId]
	var dest := {}
	for offset in H.OFFSETS:
		var a: Dictionary = tiles.get(H.hex_id(home.q + offset[0], home.r + offset[1]), {})
		var b: Dictionary = tiles.get(H.hex_id(home.q + 2 * offset[0], home.r + 2 * offset[1]), {})
		if a.is_empty() or b.is_empty() or a.ownerId != null or b.ownerId != null: continue
		if s.legions.any(func(l): return l.hexId in [a.id, b.id]): continue
		a.merge({"terrain":"ocean", "garrisonPower":0, "nodeType":"none"}, true)
		b.merge({"terrain":"plains", "garrisonPower":0, "ownerId":"player", "colony":"sea"}, true)
		home["colony"] = "sea"
		dest = b
		break
	_check(not dest.is_empty(), "A two-step harbor crossing exists")
	var guard := _fleet(s, "player", home.id, ["sloop"])
	T._refresh(s, true)
	var open := {"type":"OPEN_SEA_ROUTE", "fromHexId":home.id, "toHexId":dest.id}
	var result := T.dispatch_action(s, open)
	_check(result.ok and s.seaRoutes.is_empty(), "Opening through TurnEngine leaves the original state unchanged")
	s = result.state
	_check(not T.dispatch_action(s, open).ok, "Duplicate orders fail through the real dispatcher")
	s = T.dispatch_action(s, {"type":"ESCORT_MERCHANT", "fleetId":guard.id, "routeId":s.seaRoutes[0].id}).state
	s = T.dispatch_action(s, {"type":"END_MONTH"}).state
	var loaded: Variant = T.deserialize_game_state(T.serialize_game_state(s))
	_check(loaded != null and loaded.seaRoutes == s.seaRoutes and loaded.fleets == s.fleets, "The full campaign loads an escorted merchant at sea")
	s = loaded
	s.pendingEvent = null
	var price: int = s.seaRoutes[0].value
	var baseline: Dictionary = T.dispatch_action(s, {"type":"CLOSE_SEA_ROUTE", "routeId":s.seaRoutes[0].id}).state
	baseline = T.dispatch_action(baseline, {"type":"END_MONTH"}).state
	s = T.dispatch_action(s, {"type":"END_MONTH"}).state
	_check(s.seaRoutes[0].hexId == dest.id and s.chronicles[0].ledger.seaTrade.earned == price, "The monthly report lists actual delivery income")
	_check(s.resources.gold == baseline.resources.gold + price, "The report does not pay an arrival twice")


func _initialize() -> void:
	quit(1)
	_journey()
	_foreign()
	_blockade()
	_plunder()
	_declaration()
	_guards()
	_ai_and_saves()
	_campaign()
	print("Sea trade: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
