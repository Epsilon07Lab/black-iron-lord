extends SceneTree

# 看海：没有玩家领地的观战局能长期推演、可复现、可存读，且拒绝一切政令

const T = preload("res://scripts/engine/turn_engine.gd")
const O = preload("res://scripts/engine/observer.gd")
const H = preload("res://scripts/engine/hex_map.gd")

var checks := 0
var failures := 0


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func _initialize() -> void:
	var config := {"race": "human", "seed": 7, "worldSize": "small", "manorName": "看海", "lordName": "观战者", "npcExpansion": "high", "observer": true}
	var s: Dictionary = T.create_new_game(config)
	_check(_no_player(s), "观战局不应保留玩家领地、军团或区块")
	_check(H.compute_player_vision(s).visible.size() == s.hexes.size(), "全图应当可见")
	_check(s.factions.all(func(f): return f.discovered), "各国应当全部已知")
	var kept := JSON.stringify(s)
	_check(not T.dispatch_action(s, {"type": "SET_TAX_POLICY", "level": "low"}).ok, "看海时应拒绝政令")
	_check(JSON.stringify(s) == kept, "被拒绝的政令不得改动状态")

	s = _run(s, 30)
	_check(JSON.stringify(_run(T.create_new_game(config), 30)) == JSON.stringify(s), "同一种子应得到相同历史")
	var loaded: Variant = T.deserialize_game_state(T.serialize_game_state(s))
	_check(loaded is Dictionary and O.active(loaded), "看海档应能存读")
	if loaded is Dictionary:
		_check(JSON.stringify(_run(loaded, 90)) == JSON.stringify(_run(s, 90)), "读档后应延续相同历史")
	s = _run(s, 110)
	_check(int(s.turn) == 141 and s.ending == null and s.pendingEvent == null, "应能连续推演且不弹事件或结局")
	_check(_no_player(s) and s.get("npcOffers", []).is_empty(), "推演中不应出现玩家势力或遣使提议")
	_check(s.chronicles.size() == O.HISTORY_MONTHS, "要闻只保留最近的月份")
	_check(s.chronicles.any(func(c): return not c.ledger.worldChanges.is_empty()), "应记录世界要闻")
	var rows: Array = O.ranking(s)
	_check(rows.size() == s.factions.filter(func(f): return f.alive).size(), "国家榜应列出全部存续国家")
	for row in rows:
		_check(O.country(s, row.id).land == row.land, "国家近况应与榜单一致")
	print("Observer tests: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _run(s: Dictionary, months: int) -> Dictionary:
	for i in months:
		var result: Dictionary = T.dispatch_action(s, {"type": "END_MONTH"})
		if not result.ok:
			_check(false, "无法推进：%s" % result.error)
			return s
		s = result.state
	return s


func _no_player(s: Dictionary) -> bool:
	return s.districts.is_empty() and not s.hexes.any(func(h): return h.ownerId == "player") and not s.legions.any(func(l): return l.ownerId == "player")
