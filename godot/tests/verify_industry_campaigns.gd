extends "res://tests/verify_opening_paths.gd"

# 对照两张小图。固定建造与事件策略，不注入资源、不改地图和外交。
func _initialize() -> void:
	var passed := true
	for race in GameConstants.RACE_MODIFIERS:
		for seed in [42,75]:
			for export_food in [false,true]:
				passed = simulate(race,seed,export_food) and passed
	quit(0 if passed else 1)

func simulate(race: String, seed_value: int, export_food: bool) -> bool:
	var s := T.create_new_game({"race":race,"seed":seed_value,"worldSize":"small","registerHeir":true})
	var shortage := 0
	var deficit := 0
	var first_promotion := 0
	var plan := ["iron_mine","smelter","lumber_camp","workshop","farm","market"]
	var selling := false
	var sites := {}
	for id in s.commerce.posts:
		if s.commerce.posts[id].neutral: sites[id] = s.commerce.posts[id].hexId
	for m in range(1,121):
		if not plan.is_empty():
			for d in s.districts:
				if plan.is_empty(): break
				var built := _try(s,{"type":"BUILD_BUILDING","districtId":d.id,"buildingType":plan.front()})
				if not built.is_empty():
					s = built
					plan.pop_front()
		if export_food and not selling and plan.is_empty():
			var result := _try(s,{"type":"SET_AUTO_TRADE","resource":"food","mode":"sell","amount":25})
			if not result.is_empty():
				s = result
				selling = true
		if first_promotion == 0 and T.can_advance_stage(s).ready:
			var promoted := _try(s,{"type":"ADVANCE_STAGE"})
			if not promoted.is_empty():
				s = promoted
				first_promotion = m
		if s.pendingEvent:
			if not s.heir.registered:
				var heir := _try(s,{"type":"REGISTER_HEIR","name":"星","title":"继承人"})
				if not heir.is_empty(): s = heir
			for choice in s.pendingEvent.choices:
				var decision := _try(s,{"type":"RESOLVE_EVENT","choiceId":choice.id})
				if not decision.is_empty():
					s = decision
					break
		var step := T.dispatch_action(s,{"type":"END_MONTH"})
		if not step.ok:
			push_error(str(step.error)+" "+str(s.pendingEvent))
			return false
		s = step.state
		if s.is_empty() or s.ending:
			push_error("%s %d stopped at %d %s" % [race,seed_value,m,str(s.ending)])
			return false
		if m == 60:
			var restored = T.deserialize_game_state(T.serialize_game_state(s))
			if restored != s:
				push_error("roundtrip failed %s %d" % [race,seed_value])
				return false
			s = restored
		shortage += int(s.chronicles[0].ledger.foodShortage)
		deficit += int(s.population.consecutiveDeficitMonths > 0)
		for id in sites:
			if GameConstants.lookup(s.hexes,sites[id]).ownerId != id or s.hexes.filter(func(h):return h.ownerId==id).size() != 1:
				push_error("neutral post changed "+str(id))
				return false
	var volume := 0
	for id in sites: volume += int(s.commerce.posts[id].volume)
	print("%s seed=%d months=120 firstPromotion=%d foodShortage=%d deficit=%d gold=%d neutralVolume=%d autoExport=%s" % [race,seed_value,first_promotion,shortage,deficit,s.resources.gold,volume,selling])
	return not export_food or selling
