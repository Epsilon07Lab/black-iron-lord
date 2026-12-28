extends RefCounted

const C = preload("res://scripts/engine/constants.gd")
const M = preload("res://scripts/engine/military.gd")


static func describe(state: Dictionary, legion: Dictionary, unit_type: String) -> Dictionary:
	var race := str(state.get("race", "human"))
	var owner_id := str(legion.get("ownerId", "player"))
	if owner_id != "player":
		var faction := C.lookup(state.get("factions", []), owner_id)
		race = str(faction.get("race", "human"))
	var def := C.unit_def(unit_type, race)
	if def.is_empty():
		return {}
	var lore: Dictionary = WorldLore.UNIT_LORE.get(unit_type, {})
	if unit_type == "griffin_rider": lore = lore.merged(WorldLore.RACE_AIR_UNIT_LORE.get(race, {}), true)
	return {
		"race": race,
		"name": WorldLore.unit_name(unit_type, race),
		"role": str(lore.get("desc", "")),
		"count": maxi(0, int(legion.get("units", {}).get(unit_type, 0))),
		"attack": def.attack,
		"defense": def.defense,
		"speed": def.mobility,
		"domain": "空中" if M.is_air_unit(unit_type) else "陆地",
		"counters": _unit_names(def.get("counters", [])),
		"countered_by": _unit_names(def.get("counteredBy", [])),
		"combat_note": "这里是当前种族兵种的单兵基础值，不是该军团的战斗力。实际表现还取决于军团编成、指挥官、种族加成、战场地形、士气、组织度和敌方编制；克制不代表必胜。",
	}


static func _unit_names(ids: Array) -> Array[String]:
	var names: Array[String] = []
	# Enemy race is unknown for a reference card; use shared archetype names.
	for id: String in ids:
		var entry := C.unit_def(id)
		if not entry.is_empty():
			names.append(WorldLore.unit_name(id))
	return names
