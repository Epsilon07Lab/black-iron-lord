extends SceneTree

const C = preload("res://scripts/engine/constants.gd")
const T = preload("res://scripts/engine/turn_engine.gd")
const TR = preload("res://scripts/engine/territory.gd")
const W = preload("res://scripts/engine/war.gd")
const D = preload("res://scripts/engine/game_difficulty.gd")
const H = preload("res://scripts/engine/hex_map.gd")
const P = preload("res://scripts/engine/action_preview.gd")
const F = preload("res://scripts/engine/factions.gd")
const Navy = preload("res://scripts/engine/navy.gd")

var checks := 0
var failures := 0


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _initialize() -> void:
	quit(1)
	var base := _new_game()
	_check_promotion(base)
	_check_expansion(base)
	_check_sea_expansion(base)
	_check_sea_venture(base)
	_check_saving(base)
	_check_war_on_player(base)
	_check_friction(base)
	_check_saved_and_repeatable()
	print("NPC dynamics tests: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _new_game() -> Dictionary:
	return T.create_new_game({"race": "human", "seed": 42, "worldSize": "small", "manorName": "边境领", "lordName": "测试", "registerHeir": true, "heirName": "继承人"})


func _month(s: Dictionary) -> Dictionary:
	if s.pendingEvent != null:
		for choice in s.pendingEvent.choices:
			var picked: Dictionary = T.dispatch_action(s, {"type": "RESOLVE_EVENT", "choiceId": choice.id})
			if picked.ok:
				s = picked.state
				break
	var result: Dictionary = T.dispatch_action(s, {"type": "END_MONTH"})
	_check(result.ok, "month advances: %s" % str(result.get("error", "")))
	return result.state if result.ok else s


func _set_land(s: Dictionary, f: Dictionary, wanted: int) -> void:
	var have := TR.owned_land_count(s, str(f.id))
	for h in s.hexes:
		if have == wanted:
			return
		if str(h.terrain) == "ocean":
			continue
		if have < wanted and h.ownerId == null:
			h.ownerId = f.id
			have += 1
		elif have > wanted and str(h.ownerId) == str(f.id) and str(h.id) != str(f.capitalHexId):
			h.ownerId = null
			have -= 1


# ---------------- 晋升 ----------------

func _promotable(base: Dictionary, tier: String) -> Dictionary:
	var s := base.duplicate(true)
	var rule: Dictionary = C.NPC_PROMOTION[tier]
	var f: Dictionary = s.factions[0]
	for other in s.factions:
		other.tier = "lord"
	f.tier = tier
	f.erase("tierSince")
	f.powerRating = int(rule.power)
	f.treasury = int(rule.cost) + 7
	s.turn = int(rule.turn)
	_set_land(s, f, int(rule.land))
	return s


func _blocked(s: Dictionary, label: String) -> void:
	var f: Dictionary = s.factions[0]
	var tier := str(f.tier)
	var gold := int(f.treasury)
	_check(TR.step_npc_promotion(s, f) == "" and str(f.tier) == tier and int(f.treasury) == gold, "promotion blocked: " + label)


func _check_promotion(base: Dictionary) -> void:
	for tier in C.NPC_PROMOTION:
		var rule: Dictionary = C.NPC_PROMOTION[tier]
		var s := _promotable(base, tier)
		var f: Dictionary = s.factions[0]
		_check(TR.step_npc_promotion(s, f) != "" and str(f.tier) == str(rule.to), "%s is promoted at the thresholds" % tier)
		_check(int(f.treasury) == 7 and int(f.tierSince) == int(s.turn), "%s pays the cost and records the turn" % tier)
	var s := _promotable(base, "duchy")
	_set_land(s, s.factions[0], int(C.NPC_PROMOTION.duchy.land) - 1)
	_blocked(s, "land")
	s = _promotable(base, "duchy")
	s.factions[0].powerRating -= 1
	_blocked(s, "power")
	s = _promotable(base, "duchy")
	s.factions[0].treasury = int(C.NPC_PROMOTION.duchy.cost) - 1
	_blocked(s, "treasury")
	s = _promotable(base, "duchy")
	s.turn -= 1
	_blocked(s, "turn")
	s = _promotable(base, "duchy")
	s.factions[0]["tierSince"] = int(s.turn) - C.NPC_PROMOTION_COOLDOWN + 1
	_blocked(s, "cooldown")
	s.factions[0]["tierSince"] = int(s.turn) - C.NPC_PROMOTION_COOLDOWN
	_check(TR.step_npc_promotion(s, s.factions[0]) != "", "promotion resumes after the cooldown")
	s = _promotable(base, "duchy")
	s.factions[0].isVassalOfPlayer = true
	_blocked(s, "vassal")
	s = _promotable(base, "duchy")
	s.factions[0]["isRebel"] = true
	_blocked(s, "rebel")
	s = _promotable(base, "kingdom")
	for i in range(1, C.NPC_MAX_EMPIRES + 1):
		s.factions[i].tier = "empire"
	_blocked(s, "enough empires")
	s.factions[1].alive = false
	_check(TR.step_npc_promotion(s, s.factions[0]) != "", "a fallen empire frees the slot")


# ---------------- 扩张 ----------------

func _pending(s: Dictionary, fid: String) -> Array:
	return s.hexes.filter(func(h): return h.get("outpost") is Dictionary and str(h.outpost.ownerId) == fid)


func _expand(s: Dictionary, f: Dictionary) -> void:
	f.treasury = 9999
	f.influence = C.NPC_INFLUENCE_CAP
	TR.step_npc_expansion(s, f, TR.hex_index(s), TR.owned_counts(s))


func _check_expansion(base: Dictionary) -> void:
	for tier in ["lord", "empire"]:
		var s := base.duplicate(true)
		var f: Dictionary = s.factions[0]
		var fid := str(f.id)
		f.tier = tier
		for h in s.hexes:
			h.garrisonPower = 0
		_check(int(TR.owned_counts(s).get(fid, 0)) == TR.owned_land_count(s, fid), "owned_counts agrees with owned_land_count")
		var cap := int(C.NPC_OUTPOST_CONCURRENT[tier])
		for i in 3:
			_expand(s, f)
		_check(_pending(s, fid).size() == cap, "%s fills exactly %d outpost slots" % [tier, cap])
		# 只差一格到上限时，在建哨站也要占名额。
		for h in _pending(s, fid):
			h.erase("outpost")
		_set_land(s, f, int(C.NPC_CAPACITY_BY_TIER[tier]) - 1)
		for i in 3:
			_expand(s, f)
		_check(_pending(s, fid).size() == 1, "%s counts pending outposts towards capacity" % tier)
		for i in C.OUTPOST_MONTHS + 1:
			TR.step_outposts_month(s)
			_expand(s, f)
		_check(TR.owned_land_count(s, fid) == int(C.NPC_CAPACITY_BY_TIER[tier]) and _pending(s, fid).is_empty(), "%s stops at capacity" % tier)


# 海商占满本岛，别无陆地可扩
func _islander(base: Dictionary) -> Dictionary:
	var s := base.duplicate(true)
	var f := C.lookup(s.factions, "isles")
	f.tier = "duchy"
	for h in s.hexes:
		if str(h.zone) == "islands":
			h.garrisonPower = 0
			h.ownerId = "isles"
	return s


func _check_sea_expansion(base: Dictionary) -> void:
	var s := _islander(base)
	var f := C.lookup(s.factions, "isles")
	var index := TR.hex_index(s)
	_check(TR.npc_expansion_candidates(s, f, index).is_empty(), "the island is full")
	_check(TR.sea_reach(s, "isles", index).is_empty(), "an ordinary coast cannot launch colonists")
	for h in s.hexes:
		if h.ownerId == f.id and H.is_coastal_hex(h, index):
			h["npcPort"] = true
	f.treasury = 9999
	f.influence = 0
	TR.step_npc_expansion(s, f, index)
	_check(_pending(s, "isles").is_empty(), "sailing needs influence")
	var site := TR.overseas_site(s, f, index)
	var cost := TR.outpost_cost(s, "isles")
	_expand(s, f)
	var made := _pending(s, "isles")
	_check(made.size() == 1 and H.is_coastal_hex(made[0], index) and str(made[0].zone) != "islands", "a full island settles another shore")
	if made.is_empty():
		return
	_check(int(f.treasury) == 9999 - int(cost.gold) - TR.SEA_FARE and int(f.influence) == C.NPC_INFLUENCE_CAP - int(cost.influence) - int(site.sea) * C.NPC_SEA_INFLUENCE_PER_HEX, "sea passage costs five gold once, influence varies with distance")
	_check(Navy.port(s, made[0].outpost.voyage.hexId, "isles", index) and made[0].outpost.voyage.march == site.march, "the colony starts from its real port with the complete route")
	for i in int(made[0].outpost.monthsLeft):
		TR.step_outposts_month(s)
	_check(str(made[0].ownerId) == "isles" and Navy.port(s, made[0].id, "isles", index), "the overseas outpost becomes a port")
	_check(not TR.npc_expansion_candidates(s, f, index).is_empty(), "expansion continues inland")

	var graph := F._graph(index)
	var army: Dictionary = s.legions.filter(func(l): return str(l.ownerId) == "isles")[0]
	army.hexId = f.capitalHexId
	var goal := func(h, _ctrl): return h.id == made[0].id
	_check(F._seek(graph, army, goal, {}, true) == null, "armies cannot walk across the sea")
	_check(s.get("fleets", []).is_empty() and army.hexId == f.capitalHexId, "civilian shipping creates no military ferry")


# 家门口有空地的王国只在远征期内攒钱渡海，去占无主外岛
func _check_sea_venture(base: Dictionary) -> void:
	var s := base.duplicate(true)
	var f: Dictionary = s.factions.filter(func(x): return str(x.id) != "isles")[0]
	var fid := str(f.id)
	f.tier = "kingdom"
	f["plan"] = {"goal": "expand", "target": "", "since": 0}
	var isles := C.lookup(s.factions, "isles")
	for h in s.hexes:
		h.garrisonPower = 0
		if str(h.ownerId) == "isles" and str(h.id) != str(isles.capitalHexId):
			h.ownerId = null
	var index := TR.hex_index(s)
	index[isles.capitalHexId]["npcPort"] = true
	var reach := TR.sea_reach(s, "isles", index)
	for h in s.hexes:
		if h.ownerId == null and str(h.zone) != "islands" and int(reach.get(h.id, 99)) <= 4:
			h.ownerId = fid
			h["npcPort"] = true
			break
	s.turn = C.NPC_SEA_VENTURE_START_TURN
	while not TR._sea_venture_due(s, f):
		s.turn += 1
	_expand(s, f)
	_check(_pending(s, fid).size() == 1 and str(_pending(s, fid)[0].zone) == "islands", "a kingdom settles an empty island")
	_check(TR.overseas_site(s, f, index, true).is_empty(), "one landing per island")
	for h in _pending(s, fid):
		h.erase("outpost")
	f.influence = 0
	f.treasury = 9999
	TR.step_npc_expansion(s, f, index)
	_check(_pending(s, fid).is_empty(), "the venture waits until influence suffices")
	while TR._sea_venture_due(s, f):
		s.turn += 1
	_expand(s, f)
	_check(not _pending(s, fid).is_empty() and _pending(s, fid).all(func(h): return str(h.zone) != "islands"), "otherwise it expands on land")


# 收入仅够养兵的小国，也要先攒出建哨站的钱
func _check_saving(base: Dictionary) -> void:
	var s := base.duplicate(true)
	var f: Dictionary = s.factions[0]
	for h in s.hexes:
		h.garrisonPower = 0
	f.influence = C.NPC_INFLUENCE_CAP
	f.treasury = 0
	var budget := {}
	TR.step_npc_expansion(s, f, TR.hex_index(s), {}, budget)
	_check(int(budget.get("saving", 0)) == int(TR.outpost_cost(s, str(f.id)).gold), "a poor country saves for its next outpost")
	f.influence = 0
	budget = {}
	TR.step_npc_expansion(s, f, TR.hex_index(s), {}, budget)
	_check(not budget.has("saving"), "no saving while influence is short")


# ---------------- 对玩家宣战 ----------------

# 一个强国与玩家的非首府领地接壤且关系恶劣；其他国家不会主动开战。
func _hostile(base: Dictionary) -> Dictionary:
	var s := base.duplicate(true)
	# 后期存档带本月登陆、卸载等回合标记，搭建接壤场景时不能把时钟倒拨。
	s.turn = maxi(int(s.turn), C.NPC_WAR_ON_PLAYER_START_TURN)
	var f: Dictionary = s.factions[0]
	for other in s.factions:
		other.personality = "defensive"
	f.personality = "expansionist"
	f.discovered = true
	f.opinion = -60
	f.influence = C.NPC_INFLUENCE_CAP
	f.powerRating = 9999
	var capital := W.capital_of(s, "player")
	var index := TR.hex_index(s)
	for h in s.hexes:
		if str(h.ownerId) != "player" or str(h.id) == capital or str(h.terrain) == "ocean":
			continue
		for nid in H.get_neighbor_ids(int(h.q), int(h.r)):
			var nb: Dictionary = index.get(nid, {})
			if not nb.is_empty() and nb.ownerId == null and str(nb.terrain) != "ocean":
				nb.ownerId = f.id
				W.sync_flags(s)
				return s
	_check(false, "test map has a player border")
	return s


func _declares(state: Dictionary) -> bool:
	var s := state.duplicate(true)
	var old: int = s.wars.size()
	W._npc_declare(s, func() -> float: return 0.0, [], [])
	return s.wars.slice(old).any(func(w): return str(w.defenderId) == "player")


func _level(s: Dictionary) -> String:
	for t in W.border_threats(s):
		if str(t.factionId) == str(s.factions[0].id):
			return str(t.level)
	return ""


func _agrees(s: Dictionary, expected: bool, label: String) -> void:
	var declared := _declares(s)
	_check(declared == expected, "declaration on player: " + label)
	_check((_level(s) == "danger") == declared, "border_threats agrees: %s (%s)" % [label, _level(s)])


func _check_war_on_player(base: Dictionary) -> void:
	var s := _hostile(base)
	_agrees(s, true, "strong hostile neighbour")
	var threat: Dictionary = W.border_threats(s).filter(func(t): return str(t.level) == "danger")[0]
	_check(threat.has_all(["factionId", "name", "level", "reason", "power", "playerPower"]) and int(threat.power) == 9999 and int(threat.playerPower) == W.power_of(s, "player") and str(threat.reason) != "", "threat carries what the interface shows")
	var reminders := P.collect_end_month_reminders(s).filter(func(r): return r.id == "border_threat")
	_check(reminders.size() == 1 and reminders[0].tab == "empire" and str(s.factions[0].name) in str(reminders[0].title), "danger adds one reminder leading to diplomacy")

	s = _hostile(base)
	s.turn = C.NPC_WAR_ON_PLAYER_START_TURN - 1
	_agrees(s, false, "opening grace period")
	s = _hostile(base)
	s.factions[0]["truces"] = {"player": int(s.turn) + 1}
	_agrees(s, false, "truce")
	s.turn += 2
	_agrees(s, true, "truce expired")
	for key in ["hasTradePact", "hasAlliance"]:
		s = _hostile(base)
		s.factions[0][key] = true
		_agrees(s, false, key)
	s = _hostile(base)
	s.factions[0].nonAggressionMonths = 3
	_agrees(s, false, "non-aggression pact")
	s = _hostile(base)
	s.factions[0].opinion = 0
	_agrees(s, false, "tolerable relations")
	s = _hostile(base)
	s.factions[0].powerRating = 1
	_agrees(s, false, "weaker neighbour")
	s = _hostile(base)
	W.start_war(s, str(s.factions[1].id), "player", {"kind": "conquest", "hexIds": []}, C.PLAY_MONTHS_NPC_VS_PLAYER)
	_agrees(s, false, "another country already attacks")
	_check(not P.collect_end_month_reminders(s).any(func(r): return r.id == "border_threat"), "no reminder without danger")


# ---------------- 边境摩擦 ----------------

func _check_friction(base: Dictionary) -> void:
	var s := _hostile(base)
	var f: Dictionary = s.factions[0]
	var borders := W.owner_borders(s, TR.hex_index(s))
	f.opinion = int(D.TOLERANCE.standard.floor) + 3
	var before := int(f.opinion)
	for i in 60:
		s.turn += 1
		W.step_border_friction(s, borders)
	_check(int(f.opinion) < before and int(f.opinion) == int(D.TOLERANCE.standard.floor), "friction stops at the floor (%d)" % int(f.opinion))
	f.opinion = int(D.TOLERANCE.standard.floor) - 20
	for i in 12:
		s.turn += 1
		W.step_border_friction(s, borders)
	_check(int(f.opinion) == int(D.TOLERANCE.standard.floor) - 20, "friction never raises a worse opinion")


# ---------------- 存档与确定性 ----------------

func _check_saved_and_repeatable() -> void:
	var a := _new_game()
	var b := _new_game()
	for i in 30:
		a = _month(a)
		b = _month(b)
	_check(a == b, "same seed gives the same world")
	var s := _hostile(a)
	var f: Dictionary = s.factions[0]
	var rival := str(s.factions[1].id)
	f["tierSince"] = int(s.turn)
	for target in ["player", rival]:
		for w in s.wars.duplicate():
			W._end_war(s, w)
		W._end_war(s, W.start_war(s, str(f.id), target, {"kind": "conquest", "hexIds": []}, 0))
		_check(int(f.get("truces", {}).get(target, 0)) == int(s.turn) + C.NPC_TRUCE_MONTHS, "peace with %s leaves a truce" % target)
	_check(int(s.factions[1].get("truces", {}).get(str(f.id), 0)) == int(s.turn) + C.NPC_TRUCE_MONTHS, "both countries keep the truce")
	var loaded: Variant = T.deserialize_game_state(T.serialize_game_state(s))
	_check(loaded is Dictionary and loaded == s, "save keeps truces and tierSince unchanged")
	if loaded is Dictionary and not loaded.is_empty():
		s.pendingEvent = null
		loaded.pendingEvent = null
		_check(_month(s) == _month(loaded), "loaded world continues identically")
