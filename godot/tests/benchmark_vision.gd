extends SceneTree

const Turn = preload("res://scripts/engine/turn_engine.gd")
const Hex = preload("res://scripts/engine/hex_map.gd")
const SAMPLES := 7
const VISION_ITERATIONS := 3

func _initialize() -> void:
	var opening: Dictionary = Turn.create_new_game({"race": "elf", "seed": 75, "worldSize": "huge"})
	var late: Dictionary = opening.duplicate(true)
	var additions := 0
	for h: Dictionary in late.hexes:
		if h.ownerId == null and h.terrain != "ocean":
			h.ownerId = "player"
			additions += 1
			if additions == 300:
				break
	if additions != 300:
		push_error("Benchmark seed does not have 300 unowned land tiles.")
		quit(1)
		return
	print("Benchmark: huge world, seed 75, %d tiles, median of %d samples." % [opening.hexes.size(), SAMPLES])
	var passed := (
		_measure("vision_opening", Hex.compute_player_vision.bind(opening), VISION_ITERATIONS)
		and _measure("vision_300_more_tiles", Hex.compute_player_vision.bind(late), VISION_ITERATIONS)
		and _measure("end_month_opening", Turn.dispatch_action.bind(opening, {"type": "END_MONTH"}), 1)
		and _measure("end_month_300_more_tiles", Turn.dispatch_action.bind(late, {"type": "END_MONTH"}), 1)
	)
	quit(0 if passed else 1)

func _measure(label: String, callback: Callable, iterations: int) -> bool:
	var warm: Dictionary = callback.call()
	if not bool(warm.get("ok", true)):
		push_error("Benchmark action failed: " + label)
		return false
	var elapsed: Array[float] = []
	for sample in range(SAMPLES):
		var start := Time.get_ticks_usec()
		for iteration in range(iterations):
			callback.call()
		elapsed.append(float(Time.get_ticks_usec() - start) / (1000.0 * float(iterations)))
	elapsed.sort()
	print("%s: %.3f ms" % [label, elapsed[SAMPLES >> 1]])
	return true
