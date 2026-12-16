extends SceneTree

const T = preload("res://scripts/engine/turn_engine.gd")
const H = preload("res://scripts/engine/hex_map.gd")

func _initialize() -> void:
	var success := true
	for seed in [42, 75, 1337]:
		var industrial := _industry(seed)
		var frontier := _frontier(seed)
		print("Opening seed %d: industry=%d, frontier=%d (completed months; 0 means not achieved)" % [seed, industrial, frontier])
		success = success and industrial > 0 and frontier > 0
	quit(0 if success else 1)

func _new(seed: int) -> Dictionary:
	return T.create_new_game({"race": "human", "seed": seed, "worldSize": "medium", "registerHeir": true, "heirName": "First Heir"})

func _try(s: Dictionary, action: Dictionary) -> Dictionary:
	var result: Dictionary = T.dispatch_action(s, action)
	return result.state if result.ok else {}

func _next(s: Dictionary) -> Dictionary:
	if s.pendingEvent:
		for choice: Dictionary in s.pendingEvent.choices:
			if choice.outcome.get("assassinationRisk", false):
				continue
			var resolved := _try(s, {"type": "RESOLVE_EVENT", "choiceId": choice.id})
			if not resolved.is_empty():
				s = resolved
				break
	return _try(s, {"type": "END_MONTH"})

func _industry(seed: int) -> int:
	var s := _new(seed)
	var mine := false
	var smelter := false
	for month in range(1, 13):
		for d: Dictionary in s.districts:
			if not mine:
				var result := _try(s, {"type": "BUILD_BUILDING", "districtId": d.id, "buildingType": "iron_mine"})
				if not result.is_empty():
					s = result
					mine = true
			if mine and not smelter:
				var result := _try(s, {"type": "BUILD_BUILDING", "districtId": d.id, "buildingType": "smelter"})
				if not result.is_empty():
					s = result
					smelter = true
		s = _next(s)
		if s.is_empty():
			return 0
		if mine and smelter and s.chronicles[0].ledger.income.metal > 0 and s.chronicles[0].ledger.income.ironOre > 0:
			return month
	return 0

func _frontier(seed: int) -> int:
	var s := _new(seed)
	var tavern := false
	var scouted := false
	var site := ""
	for month in range(1, 13):
		if not tavern:
			for d: Dictionary in s.districts:
				var result := _try(s, {"type": "BUILD_BUILDING", "districtId": d.id, "buildingType": "tavern"})
				if not result.is_empty():
					s = result
					tavern = true
					break
		if tavern and s.scouts.is_empty():
			var result := _try(s, {"type": "CREATE_SCOUT", "hexId": s.districts[0].hexId})
			if not result.is_empty():
				s = result
		if not scouted and not s.scouts.is_empty():
			for target: String in H.compute_scout_reachable(s, s.scouts[0]).keys():
				var h: Dictionary = H.find_hex(s.hexes, target)
				if h.ownerId != null:
					continue
				var result := _try(s, {"type": "MOVE_SCOUT", "scoutId": s.scouts[0].id, "targetHexId": target})
				if not result.is_empty():
					scouted = true
					s = result
					break
		if scouted and site.is_empty():
			var legion: Dictionary = s.legions[0]
			var reach := H.compute_reachable_hexes(s, legion)
			for target: String in reach.attack.keys() + reach.move.keys():
				var h: Dictionary = H.find_hex(s.hexes, target)
				if h.ownerId != null or h.terrain == "ocean" or not h.explored:
					continue
				var moved := _try(s, {"type": "MOVE_OR_ATTACK_LEGION", "legionId": legion.id, "targetHexId": target})
				if moved.is_empty():
					continue
				var built := _try(moved, {"type": "BUILD_OUTPOST", "hexId": target})
				if not built.is_empty():
					s = built
					site = target
					break
		s = _next(s)
		if s.is_empty():
			return 0
		if not site.is_empty() and H.find_hex(s.hexes, site).ownerId == "player":
			return month
	return 0
