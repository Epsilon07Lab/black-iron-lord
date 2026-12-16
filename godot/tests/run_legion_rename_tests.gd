extends SceneTree

const T = preload("res://scripts/engine/turn_engine.gd")

func _initialize() -> void:
	quit(1)
	var state := T.create_new_game({"seed":75})
	var legion: Dictionary = state.legions[0]
	var id := str(legion.id)
	var other: Dictionary = legion.duplicate(true)
	other.id = "duplicate-name-allowed"
	other.name = '苍铁「一团」"Ω"'
	state.legions.append(other)
	legion["marchTargetHexId"] = str(state.hexes[0].id)
	legion["autoReplenish"] = true
	legion["autoReplenishLimit"] = 17
	legion["autoReplenishTarget"] = legion.units.duplicate(true)
	var before: Dictionary = legion.duplicate(true)
	var new_name := str(other.name)
	var renamed := T.dispatch_action(state, {"type":"RENAME_LEGION","legionId":id,"name":"  " + new_name + "  "})
	if not renamed.ok or renamed.state.legions[0].name != new_name or renamed.state.legions[-1].name != new_name or state.legions[0].name != before.name:
		push_error("Rename must trim, allow duplicate display names and not mutate the input.")
		return
	var restored: Dictionary = T.deserialize_game_state(T.serialize_game_state(renamed.state))
	var found: Dictionary = restored.legions[0]
	if found.name != new_name:
		push_error("Quoted Unicode name did not survive save/load.")
		return
	for key in ["id", "ownerId", "units", "marchTargetHexId", "autoReplenish", "autoReplenishLimit", "autoReplenishTarget"]:
		if found[key] != before[key]:
			push_error("Rename changed unrelated field: %s" % key)
			return
	var invalid: Array = [42, "", "  ", "雾".repeat(T.LEGION_NAME_MAX_LENGTH + 1), "中\n文", "\t开头", "末尾\r", "甲" + String.chr(0x2028) + "乙"]
	for bad: Variant in invalid:
		var rejected := T.dispatch_action(state, {"type":"RENAME_LEGION","legionId":id,"name":bad})
		if rejected.ok or rejected.state.legions[0].name != before.name:
			push_error("Invalid name was accepted.")
			return
	var enemy: Dictionary = state.legions[1]
	if enemy.ownerId == "player" or T.dispatch_action(state, {"type":"RENAME_LEGION","legionId":enemy.id,"name":"别人的军队"}).ok:
		push_error("Renaming an enemy must be rejected.")
		return
	var boundary := T.dispatch_action(state, {"type":"RENAME_LEGION","legionId":id,"name":"铁".repeat(T.LEGION_NAME_MAX_LENGTH)})
	if not boundary.ok:
		push_error("Name exactly at Unicode length limit was rejected.")
		return
	print("Legion rename: Unicode/quotes, trim/length, controls, ownership, duplicate name, save and stable orders/mix all passed")
	quit(0)
