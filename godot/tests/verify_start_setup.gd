extends SceneTree
const T = preload("res://scripts/engine/turn_engine.gd")
const H = preload("res://scripts/engine/hex_map.gd")
var failures := 0

func _initialize() -> void:
	for size in ["small", "medium", "large", "huge"]:
		var cfg := {"seed": 75, "worldSize": size, "aiFactionCap": 3, "difficulty": "hard", "difficultyScaling": "late"}
		var preview := T.preview_start(cfg)
		var world := T.create_new_game(cfg)
		var home: Dictionary = H.find_hex(world.hexes, world.districts[0].hexId)
		_check(preview.seed == world.seed and preview.hexId == home.id and preview.terrain == home.terrain and preview.place == home.name and preview.coastal == H.is_coastal_hex(home, world.hexes) and not preview.island, size + " preview")
		_check(preview.factionCount == 3 and world.factions.size() == 3, size + " faction cap")
		var loaded: Dictionary = T.deserialize_game_state(T.serialize_game_state(world))
		_check(loaded.get("difficulty") == "hard" and loaded.get("difficultyScaling") == "late" and loaded.get("aiFactionCap") == 3, size + " round-trip")
	var plain := T.create_new_game({"seed": 75})
	var explicit := T.create_new_game({"seed": 75, "aiFactionCap": 8, "difficulty": "standard", "difficultyScaling": "none"})
	_check(plain == explicit and plain.factions.size() == 8 and not plain.has("aiFactionCap"), "sparse defaults preserve state")
	var restored: Dictionary = T.deserialize_game_state(T.serialize_game_state(plain))
	_check(not restored.has("aiFactionCap") and not restored.has("difficulty") and not restored.has("difficultyScaling"), "sparse defaults survive save and load")
	_check(T.preview_start({"worldSize": "small", "aiFactionCap": 1}).factionCount == 3, "lower clamp")
	_check(T.preview_start({"worldSize": "small", "aiFactionCap": 99}).factionCount == 6, "upper clamp")
	print("Opening setup verification: ", failures, " failed checks")
	quit(0 if failures == 0 else 1)

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)
