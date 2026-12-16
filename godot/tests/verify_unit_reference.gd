extends SceneTree

const C = preload("res://scripts/engine/constants.gd")
const Ref = preload("res://scripts/map/unit_reference.gd")

func _initialize() -> void:
	quit(1)
	var cases := 0
	for race: String in C.RACE_MODIFIERS:
		for unit_type: String in C.UNIT_TYPES:
			var expected := C.unit_def(unit_type, race)
			var units := {"ownerId":"player", "units":{unit_type: 11}}
			var d := Ref.describe({"race":race}, units, unit_type)
			if d.name != expected.name or d.attack != expected.attack or d.defense != expected.defense or d.speed != expected.mobility or d.count != 11 or d.role.is_empty() or d.combat_note.is_empty():
				push_error("Incorrect unit card stats/role: %s %s" % [race, unit_type])
				return
			if d.counters.size() != expected.counters.size() or d.countered_by.size() != expected.counteredBy.size() or d.domain != ("空中" if unit_type in C.AIR_UNIT_TYPES else "陆地"):
				push_error("Incorrect unit card counters or domain.")
				return
			for i in expected.counters.size():
				if d.counters[i] != C.unit_def(expected.counters[i]).name:
					push_error("Card shows noncanonical enemy name.")
					return
			cases += 1
	var faction := {"factions":[{"id":"foreign","race":"elf"}]}
	var elf_air := Ref.describe(faction, {"ownerId":"foreign"}, "griffin_rider")
	if elf_air.name != C.unit_def("griffin_rider", "elf").name or elf_air.count != 0 or not Ref.describe({}, {}, "not_a_unit").is_empty():
		push_error("NPC variant, absent counts, or unknown IDs failed.")
		return
	print("Unit references: %d race/unit combinations plus NPC, absent and unknown cases passed" % cases)
	quit(0)
