extends SceneTree
## 独立检查视角、事件优先级和曲目轮播，不启动战役或改写用户数据。

var failures := 0


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _initialize() -> void:
	quit(1)
	_test_scenes()
	_test_rotation()
	print("Dynamic score: %d failures" % failures)
	quit(0 if failures == 0 else 1)


func _test_scenes() -> void:
	var s := {"season": "spring", "race": "human", "rngState": 25, "battleReports": [],
		"factions": [{"id": "a", "alive": true, "race": "elf"}, {"id": "b", "alive": true, "race": "giant"}],
		"wars": [{"attackerId": "a", "defenderId": "b", "phase": "play"}]}
	var original := s.duplicate(true)
	_check(DynamicScore.context_for(s, "player", false, false) == "campaign", "人类经营")
	_check(DynamicScore.context_for(s, "a", false, false) == "elf", "看海按所选国家取族群，外交对峙尚未开战")
	_check(DynamicScore.context_for(s, "b", false, false) == "giant", "巨人曲目")
	_check(DynamicScore.context_for(s, "player", true, false) == "sea", "远航")
	_check(DynamicScore.context_for(s, "player", false, true) == "chronicle", "编年史")
	_check(s == original, "选曲不得改写战役状态")
	s.race = "undead"
	_check(DynamicScore.context_for(s, "player", false, false) == "undead", "亡灵曲目")
	s.season = "winter"
	s.wars[0].phase = "war"
	_check(DynamicScore.context_for(s, "player", false, false) == "winter", "列国战争不影响玩家")
	_check(DynamicScore.context_for(s, "a", true, false) == "war", "关注国家交战优先于远航")
	s.wars[0].defenderId = "player"
	_check(DynamicScore.context_for(s, "player", true, true) == "war", "玩家参战优先于海域和季节")
	_check(DynamicScore.action_cue(s, original, {"type": "PEACE_DEAL"}) == "aftermath", "停战余波")
	s.pendingEvent = {"id": "evt_autumn_harvest"}
	_check(DynamicScore.context_for(s, "player", false, false) == "feast", "丰收庆典")
	s.ending = {"type": "co_governance_victory"}
	_check(DynamicScore.context_for(s, "player", false, false) == "victory", "终局优先")
	s.ending.type = "halt_defeat"
	_check(DynamicScore.context_for(s, "player", false, false) == "defeat", "败局")
	s.stage = "emperor"
	_check(DynamicScore.action_cue(original, s, {"type": "ADVANCE_STAGE"}) == "coronation", "加冕")
	s.battleReports.append({"kind": "naval", "playerInvolved": true, "attacker": {"isPlayer": false}, "attackerWon": true})
	_check(DynamicScore.action_cue(original, s, {"type": "END_MONTH"}) == "aftermath", "守方海战失利")
	_check(DynamicScore.action_cue(s, s, {"type": "END_MONTH"}).is_empty(), "旧战报不重播")


func _test_rotation() -> void:
	var score := DynamicScore.new()
	var used := {}
	for context: String in DynamicScore.PLAYLISTS:
		var pool: Array = DynamicScore.PLAYLISTS[context]
		var last := ""
		for cycle in 4:
			var seen := {}
			for i in pool.size():
				var track := score.draw(context, last)
				_check(track in pool and not seen.has(track), context + " 同一轮有遗漏或重复")
				_check(pool.size() == 1 or last != track, context + " 跨轮连播同一首")
				seen[track] = true
				used[track] = true
				last = track
	_check(used.size() == DynamicScore.TRACKS.size(), "曲目表与播放列表不符")
	var interrupted := score.draw("campaign", "")
	score.remember(interrupted, 45.0, 180.0)
	score.draw("sea", interrupted)
	_check(score.draw("campaign", "skye_cuillin") == interrupted and score.start_at == 45.0, "返回原场景应接续上次进度")
	_check(score.draw("campaign", interrupted) != interrupted and score.start_at == 0.0, "续播后沿用原轮次，下一首从头播放")
	for id: String in used:
		var stream := load("res://assets/audio/bgm/%s.mp3" % id) as AudioStreamMP3
		_check(DynamicScore.TRACKS.has(id) and stream != null and not stream.loop and stream.get_length() > 0.0, "署名、录音或轮播导入设置有误 " + id)
