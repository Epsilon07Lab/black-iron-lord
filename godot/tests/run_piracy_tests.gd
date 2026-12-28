extends SceneTree

const T = preload("res://scripts/engine/turn_engine.gd")
const C = preload("res://scripts/engine/constants.gd")
const H = preload("res://scripts/engine/hex_map.gd")
const TR = preload("res://scripts/engine/territory.gd")
const W = preload("res://scripts/engine/war.gd")
const F = preload("res://scripts/engine/factions.gd")
const Navy = preload("res://scripts/engine/navy.gd")
const Ops = preload("res://scripts/engine/naval_ops.gd")
const ControlSea = preload("res://scripts/engine/sea_control.gd")
const Pirates = preload("res://scripts/engine/piracy.gd")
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
	_setup_and_save()
	_raid()
	_hunt()
	_blockade()
	_relief()
	_home_defense()
	print("Piracy tests: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _setup_and_save() -> void:
	var s := T.create_new_game({"seed":42, "worldSize":"small"})
	var original := int(s.rngState)
	s.erase("piracyReady")
	for h in s.hexes: h.erase("pirateLair")
	_check(Pirates.restore(s), "legacy states receive pirate bases")
	var lairs: Array = s.hexes.filter(func(h): return h.has("pirateLair"))
	_check(not lairs.is_empty() and lairs.all(func(h): return h.nodeType == "none" and h.terrain == "ocean"), "bases use empty sea cells")
	var snapshot := s.duplicate(true)
	Pirates.setup(s)
	_check(s == snapshot and s.rngState == original, "placement is idempotent and preserves the game random sequence")
	s.turn = Pirates.FIRST_SORTIE - 1
	Pirates.month(s)
	_check(s.fleets.is_empty() and s.rngState == original, "no early sorties or idle random events")
	s.turn = 18
	Pirates.month(s)
	_check(s.fleets.size() == lairs.size() and s.fleets.all(func(f): return f.ownerId == "pirates" and f.ships.size() == 1 and f.ships[0].type == "sloop"), "one light raider per base")
	_check(Pirates.restore(s), "deployed raiders retain their base")
	var reloaded: Variant = T.deserialize_game_state(T.serialize_game_state(s))
	_check(reloaded is Dictionary and reloaded == s, "pirate hulls, locations and launch dates survive a game save")
	var bad := s.duplicate(true)
	bad.fleets[0].pirateBaseHexId = "invalid"
	_check(not Pirates.restore(bad), "a missing base reference is rejected")
	bad = s.duplicate(true)
	bad.fleets[0].pirateBaseHexId = bad.fleets[1].pirateBaseHexId
	_check(not Pirates.restore(bad), "one base cannot launch duplicate fleets")
	bad = s.duplicate(true)
	C.lookup(bad.hexes, lairs[0].id).terrain = "plains"
	_check(not Pirates.restore(bad), "land bases are invalid")


func _fleet(s: Dictionary, owner: String, id: String, kinds: Array) -> Dictionary:
	var ships := []
	for kind in kinds:
		ships.append({"id":"test-%d-%d" % [s.navySerial, ships.size()], "type":kind, "hp":100, "cargo":{}})
	return Navy._new_fleet(s, owner, id, ships)


func _raid() -> void:
	var s := T.create_new_game({"seed":19, "worldSize":"small"})
	var lairs: Array = s.hexes.filter(func(h): return h.has("pirateLair"))
	var h: Dictionary = lairs.front()
	var ship := _fleet(s, "player", h.id, ["transport"])
	var order := {"type":"RAID_PIRATE_BASE", "fleetId":ship.id, "targetHexId":h.id}
	var snapshot := s.duplicate(true)
	var failed := T.dispatch_action(s, order)
	_check(not failed.ok and s == snapshot, "transport cannot clear a lair or change state")
	ship.ships[0].type = "galley"
	ship.movesLeft = 0
	ship["escorting"] = true
	_check(not Pirates.raid_issue(s, ship, h.id).is_empty(), "escort must be relieved first")
	ship.erase("escorting")
	_check(not Pirates.raid_issue(s, ship, lairs.back().id).is_empty(), "a distant base cannot be attacked")
	Pirates._launch(s, h)
	_check(not Pirates.raid_issue(s, ship, h.id).is_empty(), "a surviving defender blocks the raid")
	var raider: Dictionary = s.fleets.back()
	var index := TR.hex_index(s)
	raider.hexId = H.get_neighbor_ids(h.q, h.r).filter(func(id): return index.get(id, {}).get("terrain") == "ocean")[0]
	var before := int(s.resources.gold)
	var result := T.dispatch_action(s, order)
	_check(result.ok and result.state.resources.gold == before + Pirates.BOUNTY and s.resources.gold == before, "successful raid pays once after a full move")
	s = result.state
	_check(not C.lookup(s.hexes, h.id).has("pirateLair") and C.lookup(s.fleets, raider.id).pirateBaseHexId == "", "overseas raiders survive their base")
	_check(not T.dispatch_action(s, order).ok, "destroyed lair cannot pay twice")
	for tile in s.hexes: tile.erase("pirateLair")
	var loaded: Variant = T.deserialize_game_state(T.serialize_game_state(s))
	_check(loaded is Dictionary and loaded == s, "destroying every base persists across saves")


# 陆地间只有一条海峡。所有舰船均用正式的舰队格式，按真实航行、天气和海战规则结算。
func _strait() -> Dictionary:
	var s := T.create_new_game({"seed":42, "worldSize":"small", "observer":true})
	s.factions = F.create_initial_factions({"kyria":"0,0", "fritz":"5,0"})
	s.hexes = []
	s.legions = []
	s.turn = 21
	for q in 6:
		var water := q > 0 and q < 5
		var h := {"id":H.hex_id(q, 0), "q":q, "r":0, "name":"海峡%d" % q, "nodeType":"none", "ownerId":null,
			"districtId":null, "terrain":"ocean" if water else "plains", "garrisonPower":0, "explored":true}
		if not water:
			var f: Dictionary = s.factions[0 if q == 0 else 1]
			f.capitalHexId = h.id
			f.treasury = 600
			h.ownerId = f.id
			h["npcPort"] = true
			h["npcShipyard"] = 1
		s.hexes.append(h)
	return s


func _hunt() -> void:
	var s := _strait()
	var base: Dictionary = s.hexes[2]
	base["pirateLair"] = {"name":"断桅湾", "nextTurn":s.turn}
	var route := {"id":"convoy", "ownerId":"player", "fromHexId":"0,0", "toHexId":"5,0", "hexId":"4,0",
		"path":s.hexes.map(func(h): return h.id), "value":25, "plundered":false}
	s.seaRoutes = [route]
	s["colonists"] = {"people":24, "movesLeft":1, "hexId":"1,0", "previousHexId":"2,0"}
	var escorted := s.duplicate(true)
	var guard := _fleet(escorted, "player", route.hexId, ["heavy"])
	guard["escortRouteId"] = route.id
	var notes := Pirates.month(s)
	_check(route.plundered and s.fleets[0].hexId == route.hexId and s.colonists.people == 24, "a visible laden merchant is the priority")
	_check(s.seaTradeLedger.lost == route.value and notes.any(func(n): return "商船遭劫" in n), "merchant losses are reported once")
	var raided := s.duplicate(true)
	raided.fleets.clear()
	raided.turn += 1
	Pirates.month(raided)
	_check(raided.fleets.is_empty(), "sinking a pirate does not trigger instant reinforcement")
	Pirates.month(escorted)
	_check(not escorted.seaRoutes[0].plundered and escorted.colonists.hexId == "2,0" and escorted.colonists.people == 21,
		"protection diverts pirates to the unguarded civilian boat, which retreats on its previous route")
	var divided := _strait()
	divided.hexes[3].terrain = "plains"
	divided.hexes[1]["pirateLair"] = {"name":"黑鸦礁", "nextTurn":1}
	_fleet(divided, "player", "4,0", ["transport"])
	Pirates.month(divided)
	_check(divided.fleets.back().hexId in ["1,0","2,0"] and divided.battleReports.is_empty(), "pirates cannot cross a land bridge")
	var distant := _strait()
	distant.turn = 22
	distant.hexes[5].terrain = "ocean"
	distant.hexes[5].ownerId = null
	distant.hexes[1]["pirateLair"] = {"name":"断桅湾", "nextTurn":1}
	_fleet(distant, "player", "5,0", ["transport"])
	Pirates.month(distant)
	_check(distant.battleReports.is_empty() and distant.fleets.back().hexId == "1,0", "raiders cannot spot a lone transport beyond scouting range even if it is within sailing range")


func _step(s: Dictionary, f: Dictionary) -> Dictionary:
	var land: Array = s.hexes.filter(func(h): return h.ownerId == f.id)
	return AI.step(s, f, TR.hex_index(s), land, [], W.enemies_of(s, f.id), {}, {})


func _advance(s: Dictionary) -> void:
	T._advance_calendar(s)
	Navy.month(s)
	Ops.advance_routes(s)


func _blockade() -> void:
	var s := _strait()
	var attacker: Dictionary = s.factions[0]
	var defender: Dictionary = s.factions[1]
	W.start_war(s, attacker.id, defender.id, {"kind":"reparations", "hexIds":[]}, 0)
	var siege := _fleet(s, attacker.id, "0,0", ["heavy","ballista"])
	var enroute := s.duplicate(true)
	var before := T.Observer.snapshot(s)
	var fight := s.duplicate(true)
	var screen := _fleet(fight, defender.id, "1,0", ["sloop"])
	screen.ships[0].hp = 1
	var winner: Dictionary = fight.fleets[0]
	var index := TR.hex_index(fight)
	AI._besiege(fight, winner, index["0,0"], index["5,0"], index, [])
	_check(winner.hexId == "1,0" and winner.march.back() == "4,0" and winner.has("npcBlockade"), "an en-route victory stops for this month and replans the approach")
	var defeat := s.duplicate(true)
	var strong := _fleet(defeat, defender.id, "1,0", ["heavy", "heavy", "heavy", "heavy"])
	var loser: Dictionary = defeat.fleets[0]
	index = TR.hex_index(defeat)
	AI._besiege(defeat, loser, index["0,0"], index["5,0"], index, [])
	_check(not strong.ships.is_empty() and (loser.ships.is_empty() or not loser.has("npcBlockade")), "defeat cancels the blockade mission")
	_step(enroute, enroute.factions[0])
	_check(T.Observer._siege_news(enroute, before.sea).any(func(line): return "准备封锁" in line), "observer can track a departing blockade fleet")
	var group: Dictionary = enroute.fleets[0]
	var previous: String = group.hexId
	_check(group.has("npcBlockade") and not group.march.is_empty(), "blockade approach takes several months")
	enroute.wars.clear()
	_advance(enroute)
	_check(group.hexId == previous and group.march.is_empty() and not group.has("npcBlockade"), "an armistice cancels the approach before sailing")
	for i in 5:
		_step(s, attacker)
		if ControlSea.active(s, siege): break
		_advance(s)
	_check(ControlSea.active(s, siege) and siege.hexId == "4,0" and siege.movesLeft == 0, "attackers sail to an enemy port and blockade it")
	_check(T.Observer._siege_news(s, before.sea).any(func(line): return "贸易减半" in line), "observer reports the blockade on arrival")
	var sealed := T.Observer.snapshot(s)
	var peace := s.duplicate(true)
	peace.wars.clear()
	_advance(peace)
	_step(peace, peace.factions[0])
	var survivor := C.lookup(peace.fleets, siege.id)
	_check(not survivor.has("blockadeHexId") and not survivor.has("npcBlockade"), "a peace settlement ends the mission")
	_fleet(s, defender.id, "5,0", ["heavy", "heavy", "heavy", "heavy"])
	var result := _step(s, defender)
	_check(T.Observer._siege_news(s, sealed.sea).any(func(line): return "恢复通航" in line), "observer sees shipping reopen after the breakout")
	_check(result.notes.any(func(n): return "突围" in n) and not ControlSea.blocked(s, "5,0", defender.id)
		and s.battleReports.any(func(r): return r.kind == "naval" and r.hexId == "4,0"), "defender breaks out through the blockading fleet")


func _relief() -> void:
	var s := _strait()
	var f: Dictionary = s.factions[0]
	var foe: Dictionary = s.factions[1]
	s.hexes[5].ownerId = f.id
	W.start_war(s, foe.id, f.id, {"kind":"reparations", "hexIds":[]}, 0)
	var enemy := _fleet(s, foe.id, "4,0", ["ballista", "sloop"])
	ControlSea.act(s, {"type":"BLOCKADE_PORT", "fleetId":enemy.id, "targetHexId":"5,0"}, foe.id)
	_fleet(s, f.id, "0,0", ["heavy", "heavy", "heavy"])
	_check(ControlSea.blocked(s, "5,0", f.id), "distant port starts under blockade")
	var local := s.duplicate(true)
	_fleet(local, f.id, "5,0", ["heavy","heavy","heavy"])
	var response := _step(local, local.factions[0])
	_check(response.notes.any(func(n): return "突围" in n) and not ControlSea.blocked(local, "5,0", f.id), "a strong squadron in a secondary port can break out")
	for i in 4:
		_step(s, f)
		if not ControlSea.blocked(s, "5,0", f.id): break
		_advance(s)
	_check(not ControlSea.blocked(s, "5,0", f.id) and s.battleReports.any(func(r):
		return r.kind == "naval" and r.hexId == "4,0"), "a fleet from another port sails to relieve the blockade")


func _home_defense() -> void:
	var s := _strait()
	var f: Dictionary = s.factions[0]
	var port: Dictionary = s.hexes.front()
	var guard := _fleet(s, f.id, "0,0", ["galley","transport"])
	var escort := _fleet(s, f.id, "0,0", ["sloop"])
	escort["escortRouteId"] = "merchant"
	var patrol := false
	for i in 12:
		_step(s, f)
		if guard.get("patrolling", false): patrol = true
		_advance(s)
	_check(patrol, "a free squadron patrols home waters")
	_check(escort.hexId == port.id and escort.ships.size() == 1 and s.fleets.has(escort), "commercial escorts cannot be commandeered")
	_check(port.get("npcBattery", 0) > 0 and port.get("npcLighthouse", 0) > 0 and f.treasury < 600, "the treasury finances coastal works")
	var raid := _strait()
	var home: Dictionary = raid.factions[0]
	var sea: Dictionary = raid.hexes[1]
	sea["pirateLair"] = {"name":"黑鸦礁", "nextTurn":1}
	Pirates._launch(raid, sea)
	_fleet(raid, home.id, "0,0", ["heavy","heavy"])
	_step(raid, home)
	_check(not sea.has("pirateLair") and raid.battleReports.size() == 1, "a visible pirate fleet triggers a sortie and NPC base clearance")
	var build := _strait()
	var squadron := _fleet(build, build.factions[0].id, "0,0", ["heavy", "transport"])
	AI._produce(build, build.factions[0], build.hexes[0], 1, squadron, 120, ControlSea.BLOCKADE_FIRE, {}, [])
	_check(build.shipOrders.size() == 1 and Navy.SHIPS[build.shipOrders[0].type].fire > 0, "a single heavy ship needs a second warship to blockade")
