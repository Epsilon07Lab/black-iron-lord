extends "res://tests/run_naval_ops_tests.gd"

const SC = preload("res://scripts/engine/sea_control.gd")
const Academy = preload("res://scripts/engine/naval_academy.gd")
const NavalSave = preload("res://scripts/engine/naval_save.gd")


func _initialize():
	quit(1)
	var s := _coast()
	_war(s)
	_old_ships(s.duplicate(true))
	_fire_order(s.duplicate(true))
	_counterfire(s.duplicate(true))
	_escape(s.duplicate(true))
	_losses(s.duplicate(true))
	_specialties(s.duplicate(true))
	_ambush(s.duplicate(true))
	print("Dreadnought combat: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _captain(s: Dictionary, f: Dictionary, specialty: String) -> Dictionary:
	var officer := {"id":"admiral-%s-1" % f.ownerId, "ownerId":f.ownerId, "specialty":specialty,
		"name":"林海" if f.ownerId == "player" else "康拉德", "xp":1}
	s.get_or_add("admirals", []).append(officer)
	f["admiralId"] = officer.id
	return officer


func _sea_duel(s: Dictionary, a: Dictionary, d: Dictionary) -> Dictionary:
	Battle.resolve(s, a, d, TR.hex_index(s), bay[1])
	var report: Dictionary = s.battleReports.back()
	_check(NavalSave.valid_report(report), "battle report matches surviving ships and passenger losses")
	return report


func _old_ships(s: Dictionary):
	var a := _fleet(s, "player", bay[2], ["galley"])
	var d := _fleet(s, rival, bay[2], ["heavy"])
	s.season = "spring"
	s.rngState = 42
	var report := _sea_duel(s, a, d)
	_check(not report.attackerWon and a.ships.is_empty() and d.ships[0].hp == 91 and s.rngState == 1921058495,
		"ordinary battles retain their seeded damage and random sequence")


func _fire_order(s: Dictionary):
	for types in [["galley"], ["fireship"], ["fireship", "fireship", "large_transport", "supply"]]:
		var invalid := _fleet(s, "player", bay[0], types)
		_fail(s, {"type":"FLEET_TACTIC", "fleetId":invalid.id, "tactic":"fire_attack"})
		s.fleets.erase(invalid)
	var f := _fleet(s, "player", bay[0], ["fireship", "fireship", "galley"])
	s = _run(s, _board_action(f))
	s = _run(s, {"type":"FLEET_TACTIC", "fleetId":f.id, "tactic":"fire_attack"})
	_check(_restore(s) == s, "pending fire order survives a save")
	_fleet(s, rival, bay[1], ["sloop"])
	s = _run(s, {"type":"SAIL_FLEET", "fleetId":f.id, "targetHexId":bay[1]})
	f = C.lookup(s.fleets, f.id)
	var report: Dictionary = s.battleReports.back()
	_check(report.attacker.tactic == "fire_attack" and f.tactic == "balanced" and f.ships.size() == 2,
		"one fire order consumes one hull and reverts to balanced")
	_check(report.attacker.sunk.size() == 1 and report.attacker.sunk[0].lost == 0 and report.attacker.remaining == 30,
		"all soldiers stay on the escorting galley")
	_check(report.defenders[0].damage == 100 and not report.defenders[0].survived and "火攻 · " in "".join(report.phases),
		"fire strike resolves before a destroyed enemy can fire")
	_check(_restore(s) == s, "one-shot fire attack and losses survive reloading")
	var next := _fleet(s, rival, bay[1], ["sloop"])
	var second := _sea_duel(s, f, next)
	_check("火攻 · " not in "".join(second.phases) and f.ships.any(func(ship): return ship.type == "fireship"),
		"another contact does not relaunch the spare fireship")


func _counterfire(s: Dictionary):
	var a := _fleet(s, "player", bay[2], ["silvermoon", "fireship"])
	var d := _fleet(s, rival, bay[2], ["fireship", "sloop"])
	a.tactic = "fire_attack"
	d.tactic = "fire_attack"
	s.rngState = 42
	var ready := s.duplicate(true)
	# 第一发摧毁敌火攻船，后手不得再投放。相同开局换为耐烧的前排，则双方各发一次。
	var report := _sea_duel(s, a, d)
	_check("".join(report.phases).count("火攻 · ") == 1 and report.defenders[0].sunk[0].name == N.SHIPS.fireship.name,
		"an enemy fireship sunk by the first strike cannot be launched")
	var target: Dictionary = ready.fleets[1]
	target.ships = [target.ships[1], target.ships[0]]
	target.ships[0].type = "heavy"
	target.movesLeft = N.speed(target)
	var both := _sea_duel(ready, ready.fleets[0], target)
	_check("".join(both.phases).count("火攻 · ") == 2, "both surviving formations may launch once")


func _escape(s: Dictionary):
	var a := _fleet(s, "player", bay[2], ["fireship", "galley"])
	var d := _fleet(s, rival, bay[2], ["sloop"])
	a.tactic = "fire_attack"
	d.tactic = "evade"
	var captain := _captain(s, a, "gunnery")
	s.rngState = 42
	var report := _sea_duel(s, a, d)
	_check(report.evaded and a.tactic == "fire_attack" and a.ships.size() == 2 and captain.xp == 1,
		"successful disengagement spends neither fire order nor hull and awards no experience")
	N.sink(s, a, a.ships.back())
	_check(a.tactic == "balanced", "loss of the last other warship cancels the fire order")


func _losses(s: Dictionary):
	var d := _fleet(s, "player", bay[0], ["galley"])
	s = _run(s, _board_action(d))
	d = s.fleets[0]
	var tiles := TR.hex_index(s)
	N.depart(s, d)
	Battle.move_to(s, d, tiles[bay[2]], tiles)
	d.ships[0].hp = 1
	var a := _fleet(s, rival, bay[2], ["fireship", "galley"])
	a.tactic = "fire_attack"
	var loser := _captain(s, d, "guard")
	var winner := _captain(s, a, "boarding")
	var report := _sea_duel(s, a, d)
	_check(report.defenders[0].lossTotal == 30 and C.lookup(s.legions, "private").is_empty(),
		"burning a loaded ship kills every passenger exactly once")
	_check(loser.xp == 2 and winner.xp == 3 and Academy.fleet_of(s, loser.id).is_empty(),
		"both commanders gain experience once and a lost fleet releases its commander")
	var log := "".join(report.phases)
	_check(loser.name in log and winner.name in log and "晋升" in log and "归队" in log,
		"the report names both commanders and records promotion and return to duty")


func _specialties(s: Dictionary):
	var a := _fleet(s, "player", bay[2], ["steam_gunboat", "royal", "royal", "wavebreaker", "silvermoon"])
	var d := _fleet(s, rival, bay[2], ["ironclad", "ironclad", "ironclad", "large_transport"])
	_check(SC.support(s, a) == 8 and H.fleet_vision(a) == 4 and N.speed(a) == 3,
		"steam naval support and silvermoon vision work in a slower formation")
	var guard := _captain(s, d, "guard")
	var tiles := TR.hex_index(s)
	Battle.shore_strike(s, tiles[bay[0]], d, tiles[bay[2]], 50)
	var battery: Dictionary = s.battleReports.back()
	_check(battery.defenders[0].damage == 37 and guard.xp == 1 and NavalSave.valid_report(battery),
		"iron and guard reduce battery damage without farming experience")
	_captain(s, a, "gunnery")
	var report := _sea_duel(s, a, d)
	var log := "".join(report.phases)
	_check(log.count("编队齐射") == 1 and "蒸汽重炮" in log and "远射增伤 10%" in log,
		"two royal flagships provide one volley bonus alongside steam fire and gunnery")
	_check("冲撞接舷" in log and "铁甲防护" in log, "ramming and extra armor are recorded on contact")


func _ambush(s: Dictionary):
	var a := _fleet(s, "player", bay[2], ["ghost"])
	var d := _fleet(s, rival, bay[2], ["galley"])
	s.season = "spring"
	s.rngState = 1975
	var weather := Sea._weather(s, a, TR.hex_index(s))
	_check(a.fogTurn == s.turn and a.movesLeft == N.speed(a) and "浓雾" in weather,
		"ghost navigation preserves speed when fog is rolled")
	var clear := s.duplicate(true)
	clear.turn += 1
	var winter := clear.duplicate(true)
	winter.season = "winter"
	var mist_report := _sea_duel(s, a, d)
	var clear_report := _sea_duel(clear, clear.fleets[0], clear.fleets[1])
	var winter_report := _sea_duel(winter, winter.fleets[0], winter.fleets[1])
	_check("远射增伤 50%" in "".join(mist_report.phases) and "雾中伏击" not in "".join(clear_report.phases)
		and "雾中伏击" in "".join(winter_report.phases), "mist ambush expires next month and returns in winter")
