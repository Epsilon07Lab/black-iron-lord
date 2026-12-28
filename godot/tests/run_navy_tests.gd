extends SceneTree

const N = preload("res://scripts/engine/navy.gd")
const M = preload("res://scripts/engine/military.gd")
const PORT := "0,0"
const SEA := "1,0"
var checks := 0
var failures := 0


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _state() -> Dictionary:
	return {
		"turn":1, "month":3, "season":"spring", "race":"human", "empire":{"activeDecree":null},
		"resources":{"gold":500,"wood":500,"metal":100}, "roster":[], "factions":[], "legions":[],
		"fleets":[], "shipOrders":[],
		"hexes":[
			{"id":PORT,"q":0,"r":0,"terrain":"plains","name":"灰杉港","ownerId":"player","districtId":"d"},
			{"id":SEA,"q":1,"r":0,"terrain":"ocean","ownerId":null},
			{"id":"2,0","q":2,"r":0,"terrain":"plains","name":"新港","ownerId":"player","colony":"sea"},
		],
		"districts":[{"id":"d","hexId":PORT,"buildings":[{"type":"trade_port","activeLevel":1},{"type":"shipyard","activeLevel":1}]}],
	}


func _army(s: Dictionary, units: Dictionary) -> Dictionary:
	var id := "l%d" % s.legions.size()
	var army: Dictionary = M.new_legion(id, id, "player", PORT, units)
	army.size = M.size_of(army.units)
	s.legions.append(army)
	return army


func _fleet(s: Dictionary, types: Array) -> Dictionary:
	var ships := []
	for kind in types: ships.append({"id":"s%d-%d" % [s.fleets.size(), ships.size()], "type":kind, "hp":100, "cargo":{}})
	return N._new_fleet(s, "player", PORT, ships)


func _board(s: Dictionary, army: Dictionary, fleet: Dictionary) -> bool:
	return N.act(s, {"type":"BOARD_FLEET","legionId":army.id,"fleetId":fleet.id}) is String


func _production() -> void:
	var s := _state()
	var h: Dictionary = s.hexes[0]
	var buildings: Array = s.districts[0].buildings
	buildings[0].activeLevel = 0
	_check(not N.port(s, PORT) and N.yard(s, PORT) == 0, "An unfinished trade port disables its yard")
	_check(N.port(s, "2,0") and N.yard(s, "2,0") == 0, "A completed colonial port needs no shipyard")
	buildings[0].activeLevel = 1
	_check(not N.build_issue(s, PORT, "ballista").is_empty(), "T1 cannot build ballista")
	buildings[1].activeLevel = 2
	_check(N.build_issue(s, PORT, "ballista").is_empty() and not N.build_issue(s, PORT, "heavy").is_empty(), "T2 unlocks ballista only")
	buildings[1].activeLevel = 3
	_check(N.build_issue(s, PORT, "heavy").is_empty(), "T3 unlocks heavy ships")
	var action := {"type":"BUILD_SHIP","hexId":PORT,"shipType":"galley"}
	s.resources.metal = 3
	_check(N.act(s, action) is Dictionary and s.resources.gold == 500 and s.shipOrders.is_empty(), "Missing materials never spend gold")
	s.resources.metal = 4
	_check(N.act(s, action) is String and s.resources == {"gold":455,"wood":476,"metal":0}, "Construction charges once on order")
	_check(N.act(s, action) is Dictionary and s.shipOrders.size() == 1 and s.resources.gold == 455, "One queue per port")
	N.month(s)
	h["occupierId"] = "other"
	N.month(s)
	_check(not N.port(s, PORT) and s.shipOrders[0].monthsLeft == 1 and s.fleets.is_empty(), "Occupied yard suspends work")
	h.erase("occupierId")
	N.month(s)
	N.month(s)
	_check(s.shipOrders.is_empty() and s.fleets.size() == 1 and s.fleets[0].hexId == PORT and N.upkeep(s) == 2, "The yard delivers exactly once")
	var fleet: Dictionary = s.fleets[0]
	var repair := {"type":"REPAIR_FLEET", "fleetId":fleet.id}
	fleet.ships[0].hp = 20
	_check(N.capacity(fleet) == 30, "Damage leaves capacity intact")
	N.set_paid(s, "player", false)
	_check(N.act(s, repair) is Dictionary and fleet.ships[0].hp == 20, "Arrears suspend repairs")
	N.set_paid(s, "player", true)
	var cost := N.repair_cost(fleet)
	_check(N.act(s, repair) is String and fleet.ships[0].hp == 100 and s.resources.gold == 455 - cost, "Repair payment and hull restoration agree")
	var npc := {"id":"other", "treasury":24, "race":"elf"}
	s.factions.append(npc)
	h.ownerId = "other"
	h["npcPort"] = true
	h["npcShipyard"] = 1
	action.shipType = "sloop"
	_check(N.act(s, action, "other") is String and npc.treasury == 0, "NPC ships use their country's treasury")
	N.month(s)
	N.month(s)
	_check(s.fleets.size() == 2 and s.fleets[1].unpaid and s.fleets[1].ownerId == "other", "Unfunded NPC ships lose readiness")
	npc.treasury = 2
	N.month(s)
	_check(not s.fleets[1].unpaid and npc.treasury == 1, "Funded NPC ships recover")


func _boarding() -> void:
	_check(N.weight("special", "human") == 1 and N.weight("special", "elf") == 8 and N.weight("special", "giant") == 8 and N.weight("special", "undead") == 8, "Race-specific guards occupy different space")
	_check(N.weight("heavy_armor") == 2 and N.weight("heavy_infantry") == 1 and N.weight("horse_gun") == 8 and N.weight("steam_airship") == 4, "Infantry, guns and air crews have different weights")
	for free in [149, 150, 151]:
		var s := _state()
		var fleet := _fleet(s, ["transport", "galley"] if free <= 150 else ["transport", "sloop", "sloop", "ballista"])
		if free != 150:
			var other := _army(s, {"light_infantry":N.capacity(fleet) - free})
			_check(_board(s, other, fleet), "Set up occupied seats")
		var army := _army(s, {"light_infantry":90, "cavalry":20})
		army["march"] = ["0,1"]
		army.marchTargetHexId = "0,1"
		fleet.hexId = SEA
		_check(not _board(s, army, fleet), "A fleet outside the harbor cannot embark a legion")
		fleet.hexId = PORT
		var before := s.duplicate(true)
		var issue := N.board_issue(s, army, fleet)
		_check(s == before and N.load_cost(s, army) == 150, "Preview is read-only and reports weighted cost")
		if free == 149:
			_check("还差 1" in issue and not _board(s, army, fleet) and s == before, "A one-point deficit is atomic")
			continue
		_check(issue.is_empty() and _board(s, army, fleet) and N.capacity(fleet) - N.used(s, fleet) == free - 150, "Exact and one-extra loads work")
		_check(army.isEmbarked and army.fleetId == fleet.id and not army.has("march") and army.marchTargetHexId == null, "Boarding cancels march even with no movement")
		_check(N.act(s, {"type":"CANCEL_BOARD","legionId":army.id}) is String and army.movesLeft == 0 and not army.isEmbarked, "Cancel never restores spent movement")
		army.movesLeft = 1
		army.domesticMovesLeft = 1
		_check(_board(s, army, fleet) and N.act(s, {"type":"CANCEL_BOARD","legionId":army.id}) is String and army.movesLeft == 1 and army.domesticMovesLeft == 1, "Cancel retains exact unspent movement")
		_check(_board(s, army, fleet), "Can reboard before leaving")
		N.month(s)
		_check(army.boardMoves.movesLeft == 3, "Uneventful month in port restores normal land movement to the cancellation record")
		N.depart(s, fleet)
		_check(not N.can_cancel(s, army), "The first sailing step ends the cancellation window")
		N.unload(s, fleet, army, PORT)
		_check(army.movesLeft == 0 and not army.has("fleetId") and N.capacity(fleet) - N.used(s, fleet) == free, "Unloading frees just this army's seats")
		_check(not _board(s, army, fleet), "No second loading after unloading this month")


func _cargo() -> void:
	var s := _state()
	var fleet := _fleet(s, ["sloop","ballista"])
	var cavalry := _army(s, {"knight":1,"dragoon":7})
	_check(_board(s, cavalry, fleet) and fleet.ships[0].cargo[cavalry.id] == {"knight":1,"dragoon":2}, "Fit all 25 points even when greedy placement would fail")
	var too_large := _army(s, {"artillery":3})
	_check(not _board(s, too_large, _fleet(s, ["sloop","ballista"])), "Three 8-point guns cannot split across 10- and 15-point holds")
	fleet = _fleet(s, ["transport","galley"])
	var a := _army(s, {"light_infantry":120, "cavalry":5})
	var b := _army(s, {"spearman":12})
	_check(_board(s, a, fleet) and _board(s, b, fleet), "Two legions can share a transport group")
	var surviving_ship: Dictionary = fleet.ships[0]
	var sunk: Dictionary = fleet.ships[1]
	var log := N.sink(s, fleet, sunk)
	_check(log.lost == 27 and log.units.light_infantry == 15 and log.units.spearman == 12, "Every passenger of the sinking ship dies, across legions")
	_check(fleet.ships == [surviving_ship] and not s.legions.has(b) and a.size == 110 and a.units.light_infantry == 105 and a.units.cavalry == 5 and N.used(s, fleet) == 120, "Other hulls and personnel are untouched")
	_check(N.sink(s, fleet, sunk).lost == 0 and a.size == 110, "No repeat loss on an already sunk vessel")
	fleet = _fleet(s, ["transport", "transport"])
	var carried := _army(s, {"mage":50})
	_check(_board(s, carried, fleet) and fleet.ships[1].cargo.is_empty(), "Leave an entire spare transport")
	_check(N.sink(s, fleet, fleet.ships[0]).lost == 50 and not s.legions.has(carried) and N.used(s, fleet) == 0, "Spare capacity never rescues a ship's passengers")
	fleet = _fleet(s, ["transport", "galley"])
	carried = _army(s, {"light_infantry":125})
	_check(_board(s, carried, fleet), "Set up failed landing")
	carried.units.light_infantry -= 4
	carried.size -= 4
	N.sync_cargo(s, fleet)
	_check(N.used(s, fleet) == 121 and N.sink(s, fleet, fleet.ships[1]).lost == 1 and carried.size == 120, "Failed landing losses are not charged again on sinking")


func _regroup() -> void:
	var s := _state()
	var source := _fleet(s, ["transport","galley"])
	var target := _fleet(s, ["sloop"])
	var army := _army(s, {"light_infantry":80})
	_check(_board(s, army, source), "Set up a loaded fleet")
	source.movesLeft = 1
	source["unloadedTurn"] = s.turn
	var split := {"type":"TRANSFER_SHIPS", "fleetId":source.id, "shipIds":[source.ships[0].id],"targetFleetId":""}
	var before := s.duplicate(true)
	_check(N.act(s, split) is Dictionary and s == before, "Split cannot leave an overloaded source fleet")
	split.shipIds = [source.ships[1].id]
	source["escorting"] = true
	_check(N.act(s, split) is Dictionary, "Active escort must retain a combat ship")
	source.escorting = false
	_check(N.act(s, split) is String and s.fleets[-1].movesLeft == 1 and s.fleets[-1].unloadedTurn == s.turn, "Split preserves movement and loading limits")
	var merge := {"type":"TRANSFER_SHIPS", "fleetId":source.id, "shipIds":[source.ships[0].id],"targetFleetId":target.id}
	_check(N.act(s, merge) is String and s.fleets.size() == 2 and army.fleetId == target.id and N.used(s, target) == 80, "Whole-fleet transfer keeps the manifest and legion identity")
	_check(target.movesLeft == 1 and target.unloadedTurn == s.turn and N.speed(target) == 3, "Merged fleet retains the slowest pace and strictest limits")
	_check(N.act(s, {"type":"RENAME_FLEET","fleetId":target.id,"name":"  西海舰队 "}) is String and target.name == "西海舰队", "Rename accepts trimmed text")
	target.hexId = SEA
	split.fleetId = target.id
	split.shipIds = [target.ships[0].id]
	_check(N.act(s, split) is Dictionary, "No reorganization at sea")
	source = _fleet(s, ["transport","galley"])
	army = _army(s, {"golem":2})
	_check(_board(s, army, source) and source.ships[0].cargo.has(army.id), "Transport gets passengers before escort")
	split.fleetId = source.id
	split.shipIds = [source.ships[0].id]
	_check(N.act(s, split) is String and N.used(s, source) == 16 and source.ships[0].cargo[army.id] == {"golem":2}, "In port, loaded ships may leave if the source still fits every soldier")
	target = s.fleets[-1]
	_check(N.used(s, target) == 0 and army.fleetId == source.id, "Partial transfer never copies passengers to a second fleet")
	source["escorting"] = true
	target.march = [SEA]
	merge.fleetId = source.id
	merge.shipIds = [source.ships[0].id]
	merge.targetFleetId = target.id
	_check(N.act(s, merge) is String and target.escorting and target.march.is_empty() and N.used(s, target) == 16, "Merging an escort carries its order instead of a conflicting sailing plan")
	_check(N.act(s, {"type":"RENAME_FLEET","fleetId":target.id,"name":"改名"}, "other") is Dictionary, "Only the owner may issue fleet orders")


func _initialize() -> void:
	quit(1)
	_production()
	_boarding()
	_cargo()
	_regroup()
	print("Navy: %d checks, %d failures" % [checks, failures])
	if failures == 0: quit(0)
