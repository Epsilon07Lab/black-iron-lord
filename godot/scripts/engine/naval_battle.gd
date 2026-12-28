class_name NavalBattle
extends RefCounted

# 海战只对独立船体结算伤害。陆军不提供火力，船毁时由货单结清全部乘员。
const C = preload("constants.gd")
const H = preload("hex_map.gd")
const M = preload("military.gd")
const N = preload("navy.gd")
const W = preload("war.gd")
const Academy = preload("naval_academy.gd")

const TACTICS := {"balanced":"均衡", "ranged":"远程压制", "boarding":"接舷突击", "protect":"保护运输", "evade":"避战", "fire_attack":"火攻（耗1舰）"}
const SPECIALTIES := {"gunnery":"远射增伤", "boarding":"接舷增伤", "guard":"减伤"}


static func hostile(s: Dictionary, a: String, b: String) -> bool:
	return a != b and (a in ["raiders", "pirates"] or b in ["raiders", "pirates"] or W.at_war(s, a, b))


static func armed(fleet: Dictionary) -> bool:
	return fleet.ships.any(func(ship): return N.SHIPS[ship.type].fire > 0)


static func enemy_at(s: Dictionary, owner: String, id: String, armed_only := false) -> bool:
	for other: Dictionary in s.get("fleets", []):
		if other.hexId == id and (not armed_only or armed(other)) and hostile(s, owner, other.ownerId): return true
	return false


static func move_to(s: Dictionary, fleet: Dictionary, tile: Dictionary, tiles: Dictionary) -> void:
	fleet.hexId = tile.id
	for l: Dictionary in N.passengers(s, fleet):
		l.hexId = tile.id
	if fleet.ownerId == "player":
		H.reveal(s.hexes, tile, H.fleet_vision(fleet), tiles)


# 优先沿来路后撤，只能退到无敌舰海格或己方有效港口。弃港时只考虑海格。
static func retreat_hex(s: Dictionary, fleet: Dictionary, tiles: Dictionary, origin := "", sea_only := false) -> String:
	var h: Dictionary = tiles[fleet.hexId]
	var ids := H.get_neighbor_ids(h.q, h.r)
	if ids.has(origin): ids.push_front(origin)
	for id: String in ids:
		var tile: Dictionary = tiles.get(id, {})
		if tile.is_empty(): continue
		if tile.terrain != "ocean" and (sea_only or not N.port(s, id, fleet.ownerId, tiles)): continue
		if not enemy_at(s, fleet.ownerId, id): return id
	return ""


static func _side(s: Dictionary, f: Dictionary) -> Dictionary:
	var start := C.empty_units()
	var armies := []
	for l: Dictionary in N.passengers(s, f):
		for key in C.UNIT_TYPES: start[key] += int(l.units.get(key, 0))
		armies.append({"id":l.id, "name":l.name, "before":l.size})
	var owner: Dictionary = s if f.ownerId == "player" else C.lookup(s.factions, f.ownerId)
	return {"ownerId":f.ownerId, "ownerName":W.name_of(s, f.ownerId), "race":owner.get("race", ""),
		"isPlayer":f.ownerId == "player", "legionId":f.id, "legionName":f.name, "type":"fleet",
		"startSize":M.size_of(start), "startUnits":start, "losses":C.empty_units(), "lossTotal":0, "passengers":armies,
		"tactic":f.tactic, "shipsBefore":f.ships.size(), "capacityBefore":N.capacity(f),
		"sunk":[], "damage":0, "retreat":"", "unpaid":f.get("unpaid", false)}


# 作战评估供交战、可见航段预览和电脑出击共用。运输舰不因船多而获得战力。
static func power(f: Dictionary) -> float:
	var power := 0.0
	for ship: Dictionary in f.get("ships", []):
		var info: Dictionary = N.SHIPS[ship.type]
		if info.fire == 0: continue
		power += (float(info.fire) * 3.0 + float(info.armor)) * float(ship.hp) * 0.01
	return power * (0.75 if f.get("unpaid", false) else 1.0)


static func outlook(fleet: Dictionary, enemy: Dictionary) -> String:
	var ours := power(fleet)
	var theirs := power(enemy)
	if theirs == 0: return "敌舰没有火力"
	if ours == 0: return "我方无护卫，只能设法脱离"
	if ours < theirs * 0.8: return "敌强我弱"
	if theirs < ours * 0.8: return "我方占优"
	return "双方实力接近"


static func _scouting(f: Dictionary, mist: bool, phases: Array) -> int:
	var score := N.speed(f) + 2 * H.fleet_vision(f)
	if mist and f.ships.any(func(ship): return ship.type == "ghost"):
		phases.append("雾中伏击 · %s的幽灵舰引航，侦察 +3" % f.name)
		score += 3
	return score


# 只在开战时读取将领专长，战后成长从下一场生效。岸炮射击只涉及防御方的减伤。
static func _orders(s: Dictionary, f: Dictionary, phases: Array, battery := false) -> Dictionary:
	var admiral := Academy.current(s, f)
	if admiral.is_empty() or (battery and admiral.specialty != "guard"): return {}
	var kind: String = admiral.specialty
	var pct := Academy.bonus(s, f, kind)
	phases.append("指挥 · %s由%s统率，%s %d%%" % [f.name, admiral.name, SPECIALTIES[kind], pct])
	return {kind:pct}


# 每场战报只写一次同一种舰船特性，且须实际命中或射击才记录。
static func _effect(phases: Array, note: String) -> void:
	if not phases.has(note): phases.append(note)


# 护卫尚在时先打护卫。接舷战能突破阵线，保护运输战术可以压低突破概率。
static func _target(s: Dictionary, f: Dictionary, breakthrough: float) -> Dictionary:
	var front := []
	var rear := []
	for ship: Dictionary in f.ships:
		if N.SHIPS[ship.type].fire > 0: front.append(ship)
		else: rear.append(ship)
	var group := front
	if front.is_empty() or (not rear.is_empty() and breakthrough > 0.0 and C.roll(s) < breakthrough):
		group = rear
	return group[floori(C.roll(s) * group.size())] if group.size() > 1 else group[0]


static func _impact(s: Dictionary, target: Dictionary, victim: Dictionary, losses: Dictionary, hit: float, battle: Dictionary) -> int:
	if victim.type == "ironclad":
		hit *= 0.80
		_effect(battle.phases, "铁甲防护 · %s的铁甲舰额外减伤 20%%" % target.name)
	var guard := int(battle.orders[target.id].get("guard", 0))
	var damage := mini(int(victim.hp), maxi(1, roundi(hit * (1.0 - guard * 0.01))))
	_hit(s, target, victim, losses, damage)
	return damage


# 一次命令只在真正交火时投放一艘。前一方的火攻可能已经摧毁后一方的火攻船或护卫。
static func _fire_attack(s: Dictionary, firing: Dictionary, target: Dictionary, own: Dictionary, enemy: Dictionary, battle: Dictionary) -> void:
	if firing.tactic != "fire_attack" or firing.ships.is_empty() or target.ships.is_empty(): return
	var reason := N.fire_issue(firing)
	firing.tactic = "balanced"
	if not reason.is_empty():
		battle.phases.append("火攻取消 · %s，%s" % [firing.name, reason])
		return
	var vessel := {}
	for ship: Dictionary in firing.ships:
		if ship.type == "fireship" and (vessel.is_empty() or ship.hp > vessel.hp): vessel = ship
	var victim := _target(s, target, 0.0)
	var hit := 105.0 * float(vessel.hp) / 100.0
	if firing.get("unpaid", false): hit *= 0.75
	hit *= 1.0 - 0.05 * float(N.SHIPS[victim.type].armor)
	_hit(s, firing, vessel, own, vessel.hp)
	var damage := _impact(s, target, victim, enemy, hit, battle)
	battle.phases.append("火攻 · %s自损 1 艘火攻船，撞击%s的%s，造成 %d 点损伤" % [
		firing.name, target.name, N.SHIPS[victim.type].name, damage])


static func _royal_formation(f: Dictionary) -> bool:
	var flagship := false
	var warships := 0
	for ship: Dictionary in f.ships:
		if ship.type == "royal": flagship = true
		if N.SHIPS[ship.type].fire > 0: warships += 1
		if flagship and warships > 1: return true
	return false


static func _volley(s: Dictionary, firing: Dictionary, target: Dictionary, losses: Dictionary, ranged: bool, battle: Dictionary) -> void:
	if firing.ships.is_empty() or target.ships.is_empty(): return
	var tactic: String = firing.tactic
	var factor := 0.75 if firing.get("unpaid", false) else 1.0
	if tactic == "ranged": factor *= 1.45 if ranged else 0.80
	if tactic == "boarding": factor *= 0.70 if ranged else 1.32
	if tactic == "evade": factor *= 0.78
	if tactic == "protect": factor *= 0.92
	if ranged and s.season == "winter": factor *= 0.85
	factor *= 1.0 + int(battle.orders[firing.id].get("gunnery" if ranged else "boarding", 0)) * 0.01
	if ranged and _royal_formation(firing):
		factor *= 1.15
		battle.phases.append("编队齐射 · %s的皇家战舰指挥全队远射增伤 15%%" % firing.name)
	for ship: Dictionary in firing.ships:
		if target.ships.is_empty(): break
		var info: Dictionary = N.SHIPS[ship.type]
		if info.fire == 0: continue
		var ratio := float(ship.hp) / 100.0
		var hit := float(info.fire) * ratio * factor * (0.85 + C.roll(s) * 0.30)
		var breach := 0.0
		if ranged:
			match ship.type:
				"steam_gunboat":
					hit *= 16.0
					_effect(battle.phases, "蒸汽重炮 · %s的蒸汽炮舰实施远程炮击" % firing.name)
				"ballista", "heavy", "ironclad", "royal": hit *= 13.0
				"silvermoon", "ghost": hit *= 9.0
				_: hit *= 3.5
			if ship.type == "ghost" and battle.mist:
				hit *= 1.50
				_effect(battle.phases, "雾中伏击 · %s的幽灵舰远射增伤 50%%" % firing.name)
		else:
			hit *= 21.0 if ship.type in ["galley", "wavebreaker"] else 13.0
			breach = 0.30 if tactic == "boarding" else 0.12
			if ship.type == "wavebreaker":
				breach += 0.20
				_effect(battle.phases, "冲撞接舷 · %s的破浪舰猛撞敌船，突破率提高 20 个百分点" % firing.name)
			if target.tactic == "protect": breach *= 0.20
		var victim := _target(s, target, breach)
		var armor: int = N.SHIPS[victim.type].armor
		_impact(s, target, victim, losses, hit * (1.0 - 0.10 * armor), battle)


static func _hit(s: Dictionary, target: Dictionary, victim: Dictionary, losses: Dictionary, damage: int) -> void:
	victim.hp -= damage
	losses.damage += damage
	if victim.hp > 0: return
	var ship_name: String = N.SHIPS[victim.type].name
	var result := N.sink(s, target, victim)
	losses.sunk.append({"name":ship_name, "id":victim.id, "lost":result.lost})
	losses.lossTotal += result.lost
	for key in result.units: losses.losses[key] += int(result.units[key])


static func _fight_round(s: Dictionary, first: Dictionary, second: Dictionary, a: Dictionary, d: Dictionary, ranged: bool, battle: Dictionary) -> String:
	var before_a: int = a.damage
	var before_d: int = d.damage
	_volley(s, first, second, d, ranged, battle)
	_volley(s, second, first, a, ranged, battle)
	return "%s船体损伤 %d，%s船体损伤 %d" % [first.name, a.damage - before_a, second.name, d.damage - before_d]


static func _retreat(s: Dictionary, loser: Dictionary, side: Dictionary, dest: String, tiles: Dictionary) -> void:
	if loser.ships.is_empty(): return
	if dest.is_empty():
		# 出口全被敌军封住，最后的船只也无法撤离。
		for ship in loser.ships.duplicate():
			var lost := N.sink(s, loser, ship)
			side.sunk.append({"name":N.SHIPS[ship.type].name, "id":ship.id, "lost":lost.lost})
			side.lossTotal += lost.lost
			for key in lost.units: side.losses[key] += int(lost.units[key])
		side["trapped"] = true
		return
	side.retreat = tiles[dest].name
	loser.movesLeft = 0
	if loser.tactic == "fire_attack": loser.tactic = "balanced"
	loser.erase("escorting")
	loser.erase("escortRouteId")
	loser.erase("patrolling")
	loser.erase("blockadeHexId")
	loser.erase("npcBlockade")
	loser.erase("npcWatchUntil")
	move_to(s, loser, tiles[dest], tiles)


static func _finish(s: Dictionary, f: Dictionary, side: Dictionary, stop := true) -> void:
	if stop: f.march = []
	if f.ships.is_empty(): s.fleets.erase(f)
	elif not armed(f):
		f.erase("escorting")
		f.erase("escortRouteId")
		f.erase("patrolling")
	side["survived"] = not f.ships.is_empty()
	side["shipsAfter"] = f.ships.size()
	side["capacityAfter"] = N.capacity(f)
	side["remaining"] = int(side.startSize) - int(side.lossTotal)
	for army: Dictionary in side.passengers:
		army["remaining"] = int(C.lookup(s.legions, army.id).get("size", 0))


static func _summary(side: Dictionary) -> String:
	var result := str(side.legionName)
	if side.sunk.is_empty():
		result += "无沉船"
	else:
		result += "沉没 %d 艘，阵亡 %d 人" % [side.sunk.size(), side.lossTotal]
	if side.survived:
		result += "，余 %d 艘" % side.shipsAfter
		if side.startSize > 0: result += "、载兵 %d 人" % side.remaining
	else: result += "，舰队覆没"
	if not side.retreat.is_empty(): result += "，退往" + str(side.retreat)
	if side.get("trapped", false): result += "，退路被截"
	return result


# 岸炮按射程打击一艘前排舰船。用同一份逐船损失逻辑，不能将炮火损伤再计为海战伤亡。
static func shore_strike(s: Dictionary, h: Dictionary, fleet: Dictionary, sea: Dictionary, damage: int) -> String:
	var battery := {"ownerId":h.ownerId, "id":"battery-" + str(h.id), "name":h.name + "海岸炮台", "tactic":"ranged", "ships":[]}
	var side := _side(s, fleet)
	var victim := _target(s, fleet, 0.0)
	var phases := []
	var orders := {fleet.id:_orders(s, fleet, phases, true)}
	_impact(s, fleet, victim, side, damage, {"phases":phases, "orders":orders})
	_finish(s, fleet, side, false)
	var result := "%s击中%s的%s，损伤 %d 点，%s" % [battery.name, fleet.name, N.SHIPS[victim.type].name, side.damage, _summary(side)]
	var involved: bool = h.ownerId == "player" or fleet.ownerId == "player"
	if involved or s.get("observer", false):
		var attacker := _side(s, battery)
		attacker["type"] = "battery"
		_finish(s, battery, attacker)
		phases.append(result)
		s.battleReports.append({"id":"battery-%d-%d" % [s.turn, s.battleReports.size() + 1], "turn":s.turn,
			"year":s.year, "month":s.month, "hexId":sea.id, "hexName":sea.name, "terrain":"ocean", "kind":"naval",
			"battery":true, "playerInvolved":involved, "attacker":attacker, "defenders":[side], "attackerWon":true,
			"occupied":false, "engagements":[], "phases":phases, "summary":result, "evaded":false})
	return result


# 每个相遇的敌对组合仅结算一次。双方离场方向在开战前确定，战斗不重复扣除运输损失。
static func resolve(s: Dictionary, attacker: Dictionary, defender: Dictionary, tiles: Dictionary, origin: String) -> String:
	var sea: Dictionary = tiles[attacker.hexId]
	var a := _side(s, attacker)
	var d := _side(s, defender)
	var retreat_a := retreat_hex(s, attacker, tiles, origin)
	var retreat_d := retreat_hex(s, defender, tiles)
	# 两支纯运输队只能避让。即便同时被困，也没有火力迫使对方沉船。
	var unarmed := not armed(attacker) and not armed(defender)
	if unarmed and retreat_a.is_empty() and retreat_d.is_empty():
		return "%s的两支运输队均无火力，也无处避让，未交火" % sea.name
	var mist: bool = s.season == "winter" or attacker.get("fogTurn") == s.turn or defender.get("fogTurn") == s.turn
	var phases := []
	var initiative := _scouting(attacker, mist, phases) - _scouting(defender, mist, phases)
	var first: bool = initiative + C.roll(s) * 4.0 >= 2.0
	phases.append("发现 · %s先发现对方" % (attacker.name if first else defender.name))
	var evaded := false
	var won := false
	for fleeing in [attacker, defender]:
		var is_attacker: bool = fleeing.id == attacker.id
		if fleeing.tactic != "evade" and armed(fleeing): continue
		if (retreat_a if is_attacker else retreat_d).is_empty(): continue
		var chance := 0.45 if fleeing.tactic == "evade" else 0.12
		chance += float(initiative if is_attacker else -initiative) * 0.09
		if unarmed or C.roll(s) < clampf(chance, 0.05, 0.90):
			evaded = true
			won = not is_attacker
			phases.append("避战 · %s成功脱离" % fleeing.name)
			break
	if not evaded:
		var orders := {attacker.id:_orders(s, attacker, phases), defender.id:_orders(s, defender, phases)}
		var battle := {"orders":orders, "phases":phases, "mist":mist}
		if first:
			_fire_attack(s, attacker, defender, a, d, battle)
			_fire_attack(s, defender, attacker, d, a, battle)
		else:
			_fire_attack(s, defender, attacker, d, a, battle)
			_fire_attack(s, attacker, defender, a, d, battle)
		for ranged in [true, false, false]:
			if attacker.ships.is_empty() or defender.ships.is_empty(): break
			var line := _fight_round(s, attacker, defender, a, d, ranged, battle) if first else _fight_round(s, defender, attacker, d, a, ranged, battle)
			phases.append(("远射 · " if ranged else "接舷 · ") + line)
			if attacker.ships.is_empty() or defender.ships.is_empty(): break
			if not ranged and (not armed(attacker) or not armed(defender)): break
			first = not first
		won = defender.ships.is_empty() or (not attacker.ships.is_empty() and armed(attacker) and (
			not armed(defender) or power(attacker) * (0.9 + C.roll(s) * 0.2) > power(defender)))
		if a.damage + d.damage > 0: W.record_battle(s, attacker.ownerId, defender.ownerId, won)
	if won: _retreat(s, defender, d, retreat_d, tiles)
	else: _retreat(s, attacker, a, retreat_a, tiles)
	if not evaded:
		var gain_a := Academy.after_battle(s, attacker, won)
		var gain_d := Academy.after_battle(s, defender, not won)
		if not gain_a.is_empty(): phases.append(gain_a)
		if not gain_d.is_empty(): phases.append(gain_d)
	_finish(s, attacker, a)
	_finish(s, defender, d)
	var loser: Dictionary = d if won else a
	phases.append("追击 · %s%s" % [loser.legionName, "撤至" + str(loser.retreat) if loser.survived else "全军覆没"])
	var summary := "%s海战 · %s。%s" % [sea.name, _summary(a), _summary(d)]
	var involved: bool = a.isPlayer or d.isPlayer
	if involved or s.get("observer", false):
		var report := {"id":"naval-%d-%d" % [s.turn, s.battleReports.size() + 1], "turn":s.turn,
			"year":s.year, "month":s.month, "hexId":sea.id, "hexName":sea.name, "terrain":"ocean", "kind":"naval",
			"playerInvolved":involved, "attacker":a, "defenders":[d], "attackerWon":won, "occupied":false,
			"engagements":[], "phases":phases, "summary":summary, "evaded":evaded}
		s.battleReports.append(report)
	return summary
