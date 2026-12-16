extends SceneTree

const T = preload("res://scripts/engine/turn_engine.gd")
const H = preload("res://scripts/engine/hex_map.gd")

func _initialize() -> void:
	quit(1)
	var hidden_count := 0
	for size in ["small", "medium", "large", "huge"]:
		var cfg := {"worldSize": size, "seed": 75, "aiFactionCap": 3}
		var snapshot := cfg.duplicate(true)
		var preview := T.preview_start(cfg)
		var game := T.create_new_game(cfg)
		var start: Dictionary = H.find_hex(game.hexes, game.districts[0].hexId)
		if cfg != snapshot or preview.startQ != start.q or preview.startR != start.r or preview.previewTiles.size() > 37:
			push_error("Preview origin, size or mutation: " + size)
			return
		var expected := 0
		for hex: Dictionary in game.hexes:
			if H.hex_distance(start, hex) <= 3:
				expected += 1
		var seen := {}
		for tile: Dictionary in preview.previewTiles:
			var id := H.hex_id(tile.q, tile.r)
			var actual: Dictionary = H.find_hex(game.hexes, id)
			if seen.has(id) or H.hex_distance(start, actual) > 3 or tile.known != actual.explored or tile.isStart != (id == start.id) or tile.isPlayer != (tile.known and actual.ownerId == "player") or tile.size() != 7:
				push_error("Incorrect tile metadata: " + id)
				return
			seen[id] = true
			if tile.known and (tile.terrain != actual.terrain or tile.nodeType != actual.nodeType):
				push_error("Incorrect known tile: " + id)
				return
			if not tile.known:
				hidden_count += 1
				if tile.terrain != "" or tile.nodeType != "none":
					push_error("Hidden tile leaked terrain or resource: " + id)
					return
		if seen.size() != expected or not seen.has(start.id) or preview != T.preview_start(cfg):
			push_error("Incomplete or nondeterministic preview: " + size)
			return
	if hidden_count == 0:
		push_error("No fog masking exercised")
		return
	print("Opening terrain preview: four sizes passed; masked %d tiles" % hidden_count)
	quit(0)
