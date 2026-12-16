extends SceneTree

const Overlay := preload("res://scripts/map/supply_overlay.gd")


func _initialize() -> void:
	quit(1)
	var state := {
		"hexes": [
			{"id": "home", "ownerId": "player", "terrain": "plains", "explored": true},
			{"id": "lost", "ownerId": "player", "occupierId": "enemy", "terrain": "plains", "explored": true},
			{"id": "foothold", "ownerId": "enemy", "occupierId": "player", "terrain": "plains", "explored": true},
			{"id": "ally", "ownerId": "ally", "terrain": "plains", "explored": true},
			{"id": "vassal", "ownerId": "vassal", "terrain": "plains", "explored": true},
			{"id": "dead_ally", "ownerId": "dead_ally", "terrain": "plains", "explored": true},
			{"id": "neutral", "terrain": "plains"},
			{"id": "sea", "terrain": "ocean", "explored": true},
			{"id": "unknown", "ownerId": "enemy", "terrain": "plains"},
			{"id": "fogged", "ownerId": "player", "occupierId": "enemy", "terrain": "plains", "explored": true},
		],
		"factions": [
			{"id": "ally", "alive": true, "hasAlliance": true},
			{"id": "vassal", "alive": true, "isVassalOfPlayer": true},
			{"id": "dead_ally", "alive": false, "hasAlliance": true},
		],
		"legions": [{"hexId": "unknown", "ownerId": "enemy"}],
	}
	var before := state.duplicate(true)
	var expected := {
		"home": "domestic", "lost": "foreign", "foothold": "frontier",
		"ally": "frontier", "vassal": "frontier", "dead_ally": "foreign",
		"neutral": "frontier", "sea": "foreign",
	}
	var visible := {}
	for id: String in expected:
		visible[id] = true
	var actual := Overlay.build_zones(state, visible)
	if actual != expected or state != before or not Overlay.build_zones(state).is_empty():
		push_error("Supply overlay classification/visibility mismatch: %s" % str(actual))
		return
	print("Supply overlay classifications and visibility passed")
	quit(0)
