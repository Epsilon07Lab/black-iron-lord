extends SceneTree

const T = preload("res://scripts/engine/turn_engine.gd")
const C = preload("res://scripts/engine/constants.gd")

func _initialize() -> void:
	quit(1)
	var s := T.create_new_game({"seed":75})
	var l: Dictionary = s.legions[0]
	if bool(l.get("autoReplenish", false)):
		push_error("Old and new legions must default off.")
		return
	var id := str(l.id)
	var on := T.dispatch_action(s, {"type":"SET_LEGION_AUTO_REPLENISH","legionId":id,"enabled":true})
	if not on.ok or not bool(on.state.legions[0].autoReplenish) or on.state.legions[0].autoReplenishTarget != l.units:
		push_error("Toggle did not snapshot starting unit counts.")
		return
	s = T.deserialize_game_state(T.serialize_game_state(on.state))
	if s.is_empty() or not bool(s.legions[0].autoReplenish):
		push_error("Auto replenish target did not survive save/load.")
		return
	l = s.legions[0]
	l.units.light_infantry -= 15
	var ledger := {"net": {}, "consumption": {}, "actionsTaken": []}
	var starting_gold := int(s.resources.gold)
	var starting_food := int(s.resources.food)
	var starting_pop := int(s.population.civilians)
	if not T._step_auto_replenish(s, ledger) or int(l.units.light_infantry) != 25 or int(s.resources.gold) != starting_gold-20 or int(s.resources.food) != starting_food-10 or int(s.population.civilians) != starting_pop-10 or int(ledger.net.gold) != -20 or ledger.actionsTaken.size() != 1:
		push_error("A regular replacement month must replenish at most 10 and pay exactly manual rates.")
		return
	l.isEmbarked = true
	if T._step_auto_replenish(s, ledger) or int(l.units.light_infantry) != 25:
		push_error("Embarked armies must not replenish.")
		return
	l.isEmbarked = false
	s.resources.gold = 3
	if not T._step_auto_replenish(s, ledger) or int(l.units.light_infantry) != 26 or int(s.resources.gold) != 1:
		push_error("Scarce funds must only buy an affordable replacement.")
		return
	var off := T.dispatch_action(s, {"type":"SET_LEGION_AUTO_REPLENISH","legionId":id,"enabled":false})
	if not off.ok or T._step_auto_replenish(off.state, ledger):
		push_error("Disabled armies must not replenish.")
		return
	s.resources.gold = 300
	s.pendingEvent = null
	var month := T.dispatch_action(s, {"type":"END_MONTH"})
	if not month.ok or not month.state.chronicles[0].ledger.actionsTaken.any(func(n): return str(n).contains("自动补员")):
		push_error("Actual end month must report enabled replenishment in the chronicle.")
		return
	var off_state := T.create_new_game({"seed":75})
	var id2 := str(off_state.legions[0].id)
	for invalid: Variant in [null, false, "20", -1, 0, 100.5, 101]:
		var rejected := T.dispatch_action(off_state, {"type":"SET_LEGION_REPLENISH_LIMIT","legionId":id2,"limit":invalid})
		if rejected.ok or rejected.state.legions[0].has("autoReplenishLimit"):
			push_error("Invalid monthly limit was accepted: %s" % str(invalid))
			return
	for cap: int in [1, 3, 18, T.AUTO_REPLENISH_MAX_LIMIT]:
		var changed := T.dispatch_action(off_state, {"type":"SET_LEGION_REPLENISH_LIMIT","legionId":id2,"limit":cap})
		var saved: Dictionary = T.deserialize_game_state(T.serialize_game_state(changed.state))
		if not changed.ok or bool(saved.legions[0].get("autoReplenish", false)) or int(saved.legions[0].autoReplenishLimit) != cap or saved.legions[0].has("autoReplenishTarget"):
			push_error("Editing must persist while off without changing the mode or target.")
			return
		var switched := T.dispatch_action(saved, {"type":"SET_LEGION_AUTO_REPLENISH","legionId":id2,"enabled":true})
		var troop: Dictionary = switched.state.legions[0]
		troop.units.light_infantry = 10
		var old_target: Dictionary = troop.autoReplenishTarget.duplicate(true)
		var configure_live := T.dispatch_action(switched.state, {"type":"SET_LEGION_REPLENISH_LIMIT","legionId":id2,"limit":cap})
		troop = configure_live.state.legions[0]
		if not configure_live.ok or not bool(troop.autoReplenish) or troop.autoReplenishTarget != old_target:
			push_error("Editing while enabled must not reset the target to the depleted roster.")
			return
		if not T._step_auto_replenish(configure_live.state, {"net": {}, "consumption": {}, "actionsTaken": []}) or int(troop.units.light_infantry) != mini(30, 10 + cap) or int(troop.units.archer) != 10:
			push_error("Custom limit must obey the set monthly cap and original force mix.")
			return
		var switched_off := T.dispatch_action(configure_live.state, {"type":"SET_LEGION_AUTO_REPLENISH","legionId":id2,"enabled":false})
		if not switched_off.ok or int(switched_off.state.legions[0].autoReplenishLimit) != cap:
			push_error("Disabling must not discard the custom limit.")
			return
	print("Legion limits: saved while off, explicit 1/3/18/100 caps, invalid values, unchanged targets passed")
	print("Legion auto replenish: default, target, save/load, caps, spending, embarkation and monthly chronicle passed")
	quit(0)
