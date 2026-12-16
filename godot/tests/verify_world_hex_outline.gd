extends SceneTree

const C = preload("res://scripts/engine/constants.gd")
const H = preload("res://scripts/engine/hex_map.gd")
const T = preload("res://scripts/engine/turn_engine.gd")

func _initialize() -> void:
	var center := {"q":0, "r":0}
	var checks := 0
	for size: String in C.WORLD_SIZE_ORDER:
		var def: Dictionary = C.WORLD_SIZE_DEFS[size]
		var r := int(def.radius)
		for seed in [0, 42, 75, 1337, 3735928559]:
			var config := {"worldSize":size, "seed":seed}
			var world := T.create_new_game(config)
			var preview := T.preview_start(config)
			if world.worldRadius != r or preview.worldRadius != r or world.hexes.size() != def.tileCount or world.hexes.size() != 1 + 3*r*(r+1) or world.factions.size() != def.factions:
				_fail("Incorrect map size or faction count: %s %d" % [size, seed])
				return
			var on_ring := 0
			var ids := {}
			for h: Dictionary in world.hexes:
				var d := H.hex_distance(center, h)
				if d > r or ids.has(h.id) or h.id != H.hex_id(int(h.q), int(h.r)):
					_fail("Pixel clipping, duplicate ID, or illegal coordinate.")
					return
				if d == r:
					if h.terrain != "ocean":
						_fail("Outer navigable ocean frame should be contiguous.")
						return
					on_ring += 1
				ids[h.id] = h
			if on_ring != r * 6:
				_fail("Outer ring should include all six full sides.")
				return
			for dq in H.get_neighbor_ids(0, 0):
				var direction: Dictionary = ids[dq]
				if not ids.has(H.hex_id(int(direction.q) * r, int(direction.r) * r)):
					_fail("One of the six vertices is missing.")
					return
			var home_id := str(world.districts[0].hexId)
			if home_id != preview.hexId or not ids.has(home_id) or preview.previewTiles.size() != 37:
				_fail("Spawn preview differs from the launched map.")
				return
			for v: Dictionary in preview.previewTiles:
				var actual: Dictionary = ids[H.hex_id(int(v.q), int(v.r))]
				if v.known and v.terrain != actual.terrain:
					_fail("Known terrain differs in opening preview.")
					return
			var opponent: Dictionary = C.lookup(world.factions, "isles")
			if opponent.is_empty() or not ids.has(str(opponent.capitalHexId)) or ids[str(opponent.capitalHexId)].zone != "islands":
				_fail("Island faction missing from islands: %s %d" % [size, seed])
				return
			if not world.hexes.any(func(h): return h.name == "西湾渔村" and H.has_sea_route(world.hexes, h.id, opponent.capitalHexId)):
				_fail("Opening fishery has no sea route: %s %d" % [size, seed])
				return
			checks += 1
		print("World shape and launch verified: ", size, " ", def.tileCount)
	var source := T.create_new_game({"seed":75})
	var new_reload: Dictionary = T.deserialize_game_state(T.serialize_game_state(source))
	if new_reload.is_empty() or new_reload.worldRadius != source.worldRadius or new_reload.hexes != source.hexes:
		_fail("New outline did not survive save roundtrip.")
		return
	var saved_tile: Dictionary = source.hexes[0].duplicate(true)
	saved_tile.q = -999
	saved_tile.r = 999
	saved_tile.id = H.hex_id(saved_tile.q, saved_tile.r)
	source.hexes.append(saved_tile)
	source.erase("worldRadius")
	var loaded: Dictionary = T.deserialize_game_state(T.serialize_game_state(source))
	if loaded.is_empty() or loaded.has("worldRadius") or not H.find_hex(loaded.hexes, saved_tile.id):
		_fail("Legacy world arrays must not be replaced or clipped on load.")
		return
	print("World board engine: ", checks, " world-size/seed cases, preview and old/new persistence passed.")
	quit(0)

func _fail(problem: String) -> void:
	push_error(problem)
	quit(1)
