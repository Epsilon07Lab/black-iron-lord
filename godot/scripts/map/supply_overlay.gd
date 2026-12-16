extends RefCounted

const Military := preload("res://scripts/engine/military.gd")


# Classify terrain for a hypothetical player legion, never an actual unit.
# Ocean is foreign; an embarked unit's own upkeep still follows the engine.
static func build_zones(state: Dictionary, vision_visible: Dictionary = {}) -> Dictionary:
	var zones := {}
	var tile_slot: Array = [{}]
	var local_state := {"hexes": tile_slot, "factions": state.get("factions", [])}
	var probe := {"ownerId": "player", "hexId": ""}
	for tile: Dictionary in state.get("hexes", []):
		var id := str(tile.get("id", ""))
		# This uses current occupation and diplomacy; tinting old fog would
		# disclose changes the player has not actually observed.
		if id.is_empty() or not vision_visible.has(id):
			continue
		# The classifier only looks up the legion's tile. Reuse a single-tile
		# view so classifying the map does not repeatedly scan every tile.
		tile_slot[0] = tile
		probe["hexId"] = id
		zones[id] = Military.get_supply_zone(probe, local_state)["zone"]
	return zones
