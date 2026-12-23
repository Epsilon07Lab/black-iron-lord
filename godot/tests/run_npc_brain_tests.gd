extends SceneTree

# 电脑国家决策：方略、防御同盟、筑防兴业、遣使提议，以及开局的容忍度与扩张意愿

const C = preload("res://scripts/engine/constants.gd")
const T = preload("res://scripts/engine/turn_engine.gd")
const TR = preload("res://scripts/engine/territory.gd")
const W = preload("res://scripts/engine/war.gd")
const B = preload("res://scripts/engine/npc_brain.gd")
const D = preload("res://scripts/engine/game_difficulty.gd")
const F = preload("res://scripts/engine/factions.gd")
const H = preload("res://scripts/engine/hex_map.gd")
const P = preload("res://scripts/engine/action_preview.gd")

var checks := 0
var failures := 0


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _initialize() -> void:
	quit(1)
	_check_options()
	_check_plans()
	_check_alliances()
	_check_player_wars()
	_check_treasury()
	_check_offers()
	_check_saves()
	print("NPC brain tests: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _new_game(extra := {}) -> Dictionary:
	return T.create_new_game({"race": "human", "seed": 42, "worldSize": "small", "manorName": "边境领", "lordName": "测试", "registerHeir": true, "heirName": "继承人"}.merged(extra))


# 三个相邻国家连成一线 a-b-c，其余国家灭亡；兵力由调用方决定
func _line(powers: Array, extra := {}) -> Dictionary:
	var s := _new_game(extra)
	s.turn = 24
	var land := {}
	for h in s.hexes:
		if str(h.terrain) != "ocean" and h.ownerId != "player":
			h.ownerId = null
			h.garrisonPower = 0
			land[h.id] = h
	for i in s.factions.size():
		s.factions[i].alive = i < 3
		s.factions[i].erase("plan")
	for id in land:
		var row := _straight(land, land[id])
		if row.is_empty():
			continue
		for i in 9:
			row[i].ownerId = s.factions[i / 3].id
		for i in 3:
			var f: Dictionary = s.factions[i]
			f.capitalHexId = row[i * 3 + 1].id
			f.powerRating = powers[i]
			f.personality = "diplomatic"
			f.race = "human"
			f.treasury = 0
			f.influence = C.NPC_INFLUENCE_CAP
			f.discovered = true
		s.legions = s.legions.filter(func(l): return l.ownerId == "player")
		return s
	_check(false, "map has a straight run of land")
	return s


func _straight(land: Dictionary, start: Dictionary) -> Array:
	for dir in [[1, 0], [0, 1], [1, -1]]:
		var row: Array = []
		for i in 9:
			var h: Dictionary = land.get(H.hex_id(int(start.q) + dir[0] * i, int(start.r) + dir[1] * i), {})
			if h.is_empty():
				break
			row.append(h)
		if row.size() == 9:
			return row
	return []


func _think(s: Dictionary) -> Array:
	return B.step_month(s, func() -> float: return 0.99)


func _check_options() -> void:
	var plain := _new_game()
	_check(not plain.has("npcTolerance") and not plain.has("npcExpansion"), "standard levels stay out of the save")
	_check(_new_game({"npcTolerance": "standard", "npcExpansion": "bogus"}) == plain, "unknown levels fall back to standard")
	var s := _new_game({"npcTolerance": "high", "npcExpansion": "low"})
	_check(s.npcTolerance == "high" and s.npcExpansion == "low", "chosen levels are stored")
	var loaded: Variant = T.deserialize_game_state(T.serialize_game_state(s))
	_check(loaded == s, "levels survive a save")
	for tier in C.NPC_CAPACITY_BY_TIER:
		var f := {"tier": tier}
		var low := TR.npc_capacity({"npcExpansion": "low"}, f)
		var mid := TR.npc_capacity({}, f)
		var high := TR.npc_capacity({"npcExpansion": "high"}, f)
		_check(low < mid and mid < high and mid == int(C.NPC_CAPACITY_BY_TIER[tier]), "%s capacity follows expansion" % tier)
		_check(low >= int(C.NPC_PROMOTION.get(tier, {}).get("land", 0)), "%s can still be promoted when restrained" % tier)
	_check(D.TOLERANCE.high.floor > D.TOLERANCE.high.claimOpinion, "patient neighbours never drift into a claim by friction")
	_check(D.TOLERANCE.standard.floor < D.TOLERANCE.standard.claimOpinion, "standard neighbours can")


func _check_plans() -> void:
	var s := _line([600, 200, 200])
	s.factions[0].personality = "expansionist"
	s.factions[0].tier = "tribe"
	for h in s.hexes:
		if h.ownerId == null and str(h.terrain) != "ocean":
			h.ownerId = "raiders"
	_think(s)
	var a: Dictionary = s.factions[0]
	var b: Dictionary = s.factions[1]
	_check(a.plan.goal == "conquer" and a.plan.target == b.id, "a strong aggressor targets its weak neighbour (%s)" % str(a.plan))
	b.erase("plan")
	_think(s)
	_check(B._feared(b) == str(a.id), "the target notices who is after it (%s)" % str(b.plan))
	s.wars = []
	var chances: Array = []
	for goal in ["conquer", "develop"]:
		var c := s.duplicate(true)
		c.factions[0].plan = {"goal": goal, "target": str(b.id) if goal == "conquer" else "", "since": 1}
		W._npc_declare(c, func() -> float: return 0.1, [], [])
		chances.append(c.wars.size())
	_check(chances == [1, 0], "plans change how readily a country declares (%s)" % str(chances))
	b.isVassalOfPlayer = true
	_think(s)
	_check(not b.has("plan"), "vassals make no plans")
	_check(a.plan.target != str(b.id), "nobody plots against the player's vassal")


func _check_alliances() -> void:
	var s := _line([700, 300, 250])
	var a: Dictionary = s.factions[0]
	var b: Dictionary = s.factions[1]
	var c: Dictionary = s.factions[2]
	a.personality = "expansionist"
	a.plan = {"goal": "conquer", "target": str(b.id), "since": 24}
	b.plan = {"goal": "defend", "target": str(a.id), "since": 24}
	c.plan = {"goal": "defend", "target": str(a.id), "since": 24}
	var index := TR.hex_index(s)
	var ctx := {"index": index, "borders": W.owner_borders(s, index), "lands": TR.owned_counts(s), "hegemon": str(a.id), "empires": 0}
	_check(not B._seek_pact(s, b, ctx).is_empty(), "threatened neighbours ally")
	_check(W.pact_left(s, str(b.id), str(c.id)) == C.NPC_PACT_MONTHS and W.pacts_of(s, c) == [str(b.id)], "both sides keep the pact")
	_check(W.guard_power(s, str(b.id), str(a.id)) > 300.0, "an ally counts towards the defence")
	_check(W.claim_block(s, c, str(b.id)) != "", "allies do not attack each other")
	var w := W.start_war(s, str(a.id), str(b.id), {"kind": "conquest", "hexIds": []}, 0)
	_check(w.get("allies", []) == [str(c.id)], "the ally joins the defender")
	_check(W.at_war(s, str(c.id), str(a.id)) and not W.at_war(s, str(c.id), str(b.id)) and W.is_busy(s, str(c.id)), "the ally is at war with the attacker only")
	# 盟友占下的地在议和后归还，并一同停战
	var taken: Dictionary = C.lookup(s.hexes, str(a.capitalHexId))
	taken.occupierId = c.id
	_check(W.war_score(s, w) < 0, "land taken by the ally counts for the defender")
	W._end_war(s, w)
	_check(taken.occupierId == null and W.truce_left(s, str(a.id), str(c.id)) == C.NPC_TRUCE_MONTHS, "peace covers the ally")
	s.turn += C.NPC_PACT_MONTHS
	W.purge_pacts(s)
	_check(not b.has("pacts") and not c.has("pacts"), "expired pacts are cleared")


func _check_player_wars() -> void:
	var s := _line([300, 300, 300])
	var b: Dictionary = s.factions[1]
	var c: Dictionary = s.factions[2]
	W.sign_pact(s, b, c)
	s.claims = [{"id": "t", "factionId": str(b.id), "kind": "conquest", "hexIds": [str(b.capitalHexId)], "monthsLeft": 0}]
	_check(W.check_press_claim(s, str(b.id)).allies == [str(c.id)], "the player is warned about allies before declaring")
	var w := W.start_war(s, "player", str(b.id), {"kind": "conquest", "hexIds": []}, 0)
	_check(w.get("allies", []) == [str(c.id)] and bool(c.atWarWithPlayer), "the target's ally fights the player")
	var sent: Dictionary = T.dispatch_action(s, {"type": "DIPLOMACY_ACTION", "factionId": str(c.id), "kind": "improve"})
	_check(not sent.ok, "no envoys to an ally of the enemy")
	W.make_peace(s, w, "white_peace")
	_check(not bool(c.atWarWithPlayer) and W.truce_left(s, str(c.id), "player") > 0, "peace with the leader ends the ally's war")
	c.nonAggressionMonths = 5
	_check(W.defenders_of(s, str(b.id), "player").is_empty(), "a non-aggression pact keeps the ally out")

	s = _line([300, 300, 300])
	s.factions[2].hasAlliance = true
	w = W.start_war(s, str(s.factions[0].id), "player", {"kind": "conquest", "hexIds": []}, 0)
	_check(w.get("allies", []) == [str(s.factions[2].id)] and not bool(s.factions[2].atWarWithPlayer), "the player's ally defends the player")

	# 宽容档不结盟针对玩家
	for level in ["standard", "high"]:
		s = _line([300, 300, 300], {"npcTolerance": level})
		for i in [1, 2]:
			s.factions[i].plan = {"goal": "defend", "target": "player", "since": 24}
		var index := TR.hex_index(s)
		var borders := W.owner_borders(s, index)
		borders["player"] = {"hexes": 1, "with": {str(s.factions[2].id): true}}
		var made := B._seek_pact(s, s.factions[1], {"index": index, "borders": borders, "lands": {}, "hegemon": "", "empires": 0})
		_check(made.is_empty() == (level == "high"), "coalition against the player: %s" % level)


func _check_treasury() -> void:
	var s := _line([300, 300, 300])
	var b: Dictionary = s.factions[1]
	var ctx := {"index": TR.hex_index(s), "lands": {}, "hegemon": "", "empires": 0}
	b.tier = "duchy"
	b.plan = {"goal": "defend", "target": str(s.factions[0].id), "since": 24}
	b.treasury = 200
	B._spend(s, b, ctx)
	var forts: Array = s.hexes.filter(func(h): return str(h.ownerId) == str(b.id) and int(h.garrisonPower) > 0)
	_check(forts.size() == 1 and int(b.treasury) == 200 - C.NPC_FORT_COST, "a wary country fortifies one border tile")
	_check(H.get_neighbor_ids(int(forts[0].q), int(forts[0].r)).any(func(id): return str(ctx.index.get(id, {}).get("ownerId", "")) == str(s.factions[0].id)), "the fort faces the threat")
	W._transfer_hex(s, forts[0], "player")
	_check(int(forts[0].garrisonPower) == 0, "forts do not pass to the new owner")
	b.plan = {"goal": "develop", "target": "", "since": 24}
	b.treasury = 100000
	for i in 20:
		B._spend(s, b, ctx)
	_check(int(b.development) == int(C.NPC_DEVELOPMENT_CAP.duchy), "development stops at the tier's cap")
	b.treasury = C.NPC_TREASURY_FLOOR
	b.development = 0
	B._spend(s, b, ctx)
	_check(int(b.treasury) == C.NPC_TREASURY_FLOOR and int(b.development) == 0, "the reserve is never spent")
	var incomes: Array = []
	for level in [0, 4]:
		var c := s.duplicate(true)
		c.factions[1].development = level
		c.factions[1].treasury = 0
		c.factions[1].powerRating = 0
		F.step_factions_month(c, func() -> float: return 0.0)
		incomes.append(int(c.factions[1].treasury))
	_check(incomes[1] >= incomes[0], "development raises income (%s)" % str(incomes))


func _check_offers() -> void:
	var s := _line([300, 300, 300])
	var f: Dictionary = s.factions[1]
	s.factions[0].discovered = false
	s.factions[2].discovered = false
	f.opinion = 15
	f.contacted = false
	f.plan = {"goal": "develop", "target": "", "since": 24}
	s.turn = 25
	B._step_offers(s, {"borders": {}}, func() -> float: return 0.0)
	_check(B.offers(s).size() == 1 and B.offers(s)[0].kind == "trade", "a friendly developer proposes trade")
	_check(P.collect_end_month_reminders(s).any(func(r): return r.id == "npc_offer" and r.tab == "empire"), "a waiting envoy is announced")
	var fresh := _new_game()
	fresh["npcOffers"] = [{"factionId": str(fresh.factions[0].id), "kind": "alliance", "expires": 9}]
	_check(T.deserialize_game_state(T.serialize_game_state(fresh)) == fresh, "offers survive a save")
	var yes: Dictionary = T.dispatch_action(s, {"type": "RESPOND_OFFER", "factionId": str(f.id), "accept": true})
	var after: Dictionary = yes.state.factions[1]
	_check(yes.ok and bool(after.hasTradePact) and bool(after.contacted) and int(after.opinion) == 15 + C.NPC_OFFER_ACCEPT_OPINION and B.offers(yes.state).is_empty(), "accepting signs the pact")
	var no: Dictionary = T.dispatch_action(s, {"type": "RESPOND_OFFER", "factionId": str(f.id), "accept": false})
	_check(no.ok and not bool(no.state.factions[1].hasTradePact) and int(no.state.factions[1].opinion) == 15 - C.NPC_OFFER_DECLINE_OPINION, "declining only costs a little goodwill")
	_check(not T.dispatch_action(yes.state, {"type": "RESPOND_OFFER", "factionId": str(f.id), "accept": true}).ok, "an answered offer is gone")
	B._step_offers(no.state, {"borders": {}}, func() -> float: return 0.0)
	_check(B.offers(no.state).is_empty(), "no repeat during the cooldown")
	s.turn += C.NPC_OFFER_MONTHS
	B._step_offers(s, {"borders": {}}, func() -> float: return 0.99)
	_check(not s.has("npcOffers"), "offers lapse")
	s = _line([300, 300, 300])
	s.factions[1].plan = {"goal": "conquer", "target": "player", "since": 24}
	s.factions[1].opinion = 90
	_check(B._offer_kind(s, s.factions[1], {"borders": {}}).is_empty(), "a country plotting against the player offers nothing")


func _check_saves() -> void:
	var s := _new_game({"npcExpansion": "high"})
	for m in 30:
		if s.pendingEvent != null:
			for choice in s.pendingEvent.choices:
				var picked: Dictionary = T.dispatch_action(s, {"type": "RESOLVE_EVENT", "choiceId": choice.id})
				if picked.ok:
					s = picked.state
					break
		s = T.dispatch_action(s, {"type": "END_MONTH"}).state
	_check(s.factions.any(func(f): return not TR.plan_of(f).is_empty()), "countries hold plans after 30 months")
	var loaded: Variant = T.deserialize_game_state(T.serialize_game_state(s))
	_check(loaded == s, "plans, pacts and growth survive a save")
	if s.pendingEvent == null:
		_check(T.dispatch_action(s, {"type": "END_MONTH"}).state == T.dispatch_action(loaded, {"type": "END_MONTH"}).state, "a reloaded game continues identically")
	var broken := s.duplicate(true)
	broken.factions[0].merge({"plan": {"goal": 3}, "pacts": [1], "development": -4, "offerTurn": "x"}, true)
	broken["npcOffers"] = [{"kind": "tribute"}, 5]
	var fixed: Variant = T.deserialize_game_state(T.serialize_game_state(broken))
	_check(fixed is Dictionary and not fixed.has("npcOffers") and not ["plan", "pacts", "development", "offerTurn"].any(func(k): return fixed.factions[0].has(k)), "damaged optional data is dropped")
	var old := s.duplicate(true)
	for f in old.factions:
		for key in ["plan", "pacts", "development", "offerTurn"]:
			f.erase(key)
	old.pendingEvent = null
	_check(T.dispatch_action(old, {"type": "END_MONTH"}).ok, "saves from before the new AI still advance")
