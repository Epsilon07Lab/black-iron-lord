extends SceneTree

# 平衡用开发工具：玩家只处理事件，其余时间旁观，统计各国兴衰。
# 用法：--script res://tests/simulate_world.gd -- [种族] [种子] [small|medium|large|huge] [月数] [容忍度 low|standard|high] [扩张意愿 low|standard|high]
# 一个进程只跑一局，可并行跑多个种子。

const T = preload("res://scripts/engine/turn_engine.gd")
const W = preload("res://scripts/engine/war.gd")
const TR = preload("res://scripts/engine/territory.gd")
const C = preload("res://scripts/engine/constants.gd")
const CHECKPOINTS := [36, 72, 120]
const TIERS := ["tribe", "lord", "duchy", "kingdom", "empire"]

var tag := ""
var seen := {}
var npc_wars := 0
var player_wars := 0
var revolts := 0
var outcomes := {"attacker": 0, "defender": 0, "white": 0, "conceded": 0, "void": 0}
var flips := 0
var danger_months := 0
var pacts := 0
var allied_wars := 0
var offers := 0
var total_ms := 0.0
var worst_ms := 0.0
var played := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var race := args[0] if args.size() > 0 else "human"
	var game_seed := int(args[1]) if args.size() > 1 else 1
	var world_size := args[2] if args.size() > 2 else "large"
	var months := int(args[3]) if args.size() > 3 else 120
	var tolerance := args[4] if args.size() > 4 else "standard"
	var expansion := args[5] if args.size() > 5 else "standard"
	tag = "%s/%d/%s" % [race, game_seed, world_size]
	if args.size() > 4:
		tag += "/%s-%s" % [tolerance, expansion]
	var s: Dictionary = T.create_new_game({"race": race, "seed": game_seed, "worldSize": world_size, "manorName": "观察领", "lordName": "观察者", "registerHeir": true, "heirName": "继承人", "npcTolerance": tolerance, "npcExpansion": expansion})
	var failed := false
	for m in range(1, months + 1):
		s = _resolve_event(s)
		if s.get("ending") != null:
			print("%s 第%d月结局：%s" % [tag, m, str(s.ending)])
			break
		var owners := {}
		for h in s.hexes:
			owners[h.id] = h.ownerId
		var before: Array = s.wars
		var started := Time.get_ticks_usec()
		var result: Dictionary = T.dispatch_action(s, {"type": "END_MONTH"})
		var ms := (Time.get_ticks_usec() - started) / 1000.0
		if not result.ok:
			print("%s 第%d月无法推进：%s" % [tag, m, str(result.error)])
			failed = true
			break
		s = result.state
		played = m
		total_ms += ms
		worst_ms = maxf(worst_ms, ms)
		_track(s, before, owners)
		if m in CHECKPOINTS or m == months:
			_report(s, m)
	quit(1 if failed else 0)


func _resolve_event(s: Dictionary) -> Dictionary:
	if s.get("pendingEvent") == null:
		return s
	for choice in s.pendingEvent.choices:
		var result: Dictionary = T.dispatch_action(s, {"type": "RESOLVE_EVENT", "choiceId": choice.id})
		if result.ok:
			return result.state
	return s


func _track(s: Dictionary, before: Array, owners: Dictionary) -> void:
	var live := {}
	for w in s.wars:
		live[w.id] = true
		if not seen.has(w.id):
			seen[w.id] = true
			allied_wars += int(w.has("allies"))
			if str(w.goal.kind) == "independence":
				revolts += 1
			elif str(w.defenderId) == "player":
				player_wars += 1
			else:
				npc_wars += 1
	for w in before:
		if not live.has(w.id) and str(w.goal.kind) != "independence":
			outcomes[_outcome(s, w, owners)] += 1
	pacts += s.lastWorldMoves.filter(func(line): return "缔结防御同盟" in str(line)).size()
	offers += s.get("npcOffers", []).filter(func(o): return int(o.expires) == int(s.turn) - 1 + C.NPC_OFFER_MONTHS).size()
	for h in s.hexes:
		if owners[h.id] != null and h.ownerId != null and owners[h.id] != h.ownerId:
			flips += 1
	if W.border_threats(s).any(func(t): return str(t.level) == "danger"):
		danger_months += 1


# 状态里不存战争结局，按目标地块归属和终局分数推断。
func _outcome(s: Dictionary, w: Dictionary, owners: Dictionary) -> String:
	for id in [str(w.attackerId), str(w.defenderId)]:
		if id != "player" and not s.factions.any(func(f): return str(f.id) == id and bool(f.alive)):
			return "void"
	var gained := false
	for hid in w.goal.get("hexIds", []):
		for h in s.hexes:
			if str(h.id) == str(hid) and str(owners[h.id]) == str(w.defenderId) and str(h.ownerId) == str(w.attackerId):
				gained = true
	if gained:
		return "conceded" if str(w.phase) == "play" else "attacker"
	return "white" if int(w.months) + 1 >= C.WAR_EXHAUSTION_MONTHS and int(w.score) > -W.defender_need(w) else "defender"


func _report(s: Dictionary, month: int) -> void:
	var counts := {}
	var neutral := 0
	for h in s.hexes:
		if str(h.terrain) == "ocean":
			continue
		if h.ownerId == null:
			neutral += 1
		else:
			counts[str(h.ownerId)] = int(counts.get(str(h.ownerId), 0)) + 1
	var tiers := {}
	var lands: Array = []
	var npc_land := 0
	var powers: Array = []
	var goals := {}
	var levels: Array = []
	for f in s.factions:
		var land := int(counts.get(str(f.id), 0))
		if not bool(f.alive) or land == 0:
			continue
		tiers[f.tier] = int(tiers.get(f.tier, 0)) + 1
		lands.append(land)
		powers.append(int(f.powerRating))
		levels.append(int(f.get("development", 0)))
		var goal := str(TR.plan_of(f).get("goal", "none"))
		goals[goal] = int(goals.get(goal, 0)) + 1
		npc_land += land
	lands.sort()
	lands.reverse()
	powers.sort()
	powers.reverse()
	var tier_text := " ".join(TIERS.filter(func(t): return tiers.has(t)).map(func(t): return "%s:%d" % [t, tiers[t]]))
	print("%s m=%d alive=%d tiers=[%s] land=%s top=%d%% neutral=%d power=%s wars=%d vs_player=%d revolts=%d ends=%s flips=%d player=%d army=%d danger=%dm pacts=%d allied_wars=%d offers=%d goals=%s dev=%s ms=%.0f/%.0f" % [
		tag, month, lands.size(), tier_text, str(lands), roundi(100.0 * float(lands[0] if not lands.is_empty() else 0) / maxf(1.0, npc_land)),
		neutral, str(powers), npc_wars, player_wars, revolts, JSON.stringify(outcomes), flips, TR.owned_land_count(s, "player"), W.power_of(s, "player"),
		danger_months, pacts, allied_wars, offers, JSON.stringify(goals), str(levels), total_ms / maxi(1, played), worst_ms])
