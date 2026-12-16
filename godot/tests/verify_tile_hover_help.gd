extends SceneTree

const Help = preload("res://scripts/map/tile_hover_help.gd")

func _initialize() -> void:
	quit(1)
	var h := {"id":"1,2", "explored":false, "terrain":"forest", "nodeType":"iron_mine", "name":"秘密领地", "ownerId":"enemy", "occupierId":"player", "garrisonPower":123, "control":72}
	var factions := [{"id":"enemy","name":"隐秘领主"}]
	var hints := {"attack":true,"scout":true}
	var before := h.duplicate(true)
	var unseen: Dictionary = Help.describe(h, {}, factions, hints)
	if unseen != Help.describe({"id":"1,2"}, {}, [], {}):
		push_error("Unknown tile leaked hidden fields")
		return
	h.explored = true
	var fog: Dictionary = Help.describe(h, {}, factions, hints)
	var no_dynamics := {"id":h.id,"explored":true,"terrain":h.terrain,"nodeType":h.nodeType}
	if fog != Help.describe(no_dynamics, {}, [], {}) or not ("森林" in fog.summary and "未知" in fog.detail):
		push_error("Explored fog must show only static features")
		return
	var visible: Dictionary = Help.describe(h, {h.id:true}, factions, hints)
	if visible.title != "隐秘领主" or not ("占领" in visible.detail and "123" in visible.detail and "发起攻击" in visible.detail):
		push_error("Visible tile is missing actionable information")
		return
	h.explored = false
	if h != before or hints != {"attack":true,"scout":true} or factions != [{"id":"enemy","name":"隐秘领主"}]:
		push_error("Formatter mutated inputs")
		return
	var friendly := {"id":"8,3","ownerId":"player","terrain":"plains"}
	if Help.describe(friendly, {friendly.id:true}, [], {}).title != "我方领土" or Help.describe({}, {}, []).title != "":
		push_error("Friendly/empty title")
		return
	var supply_cases: Array = [
		[{"id":"domestic", "terrain":"plains", "ownerId":"player"}, "本土驻防", "−20%"],
		[{"id":"neutral", "terrain":"plains"}, "前沿补给", "按基准"],
		[{"id":"ally", "terrain":"plains", "ownerId":"ally"}, "友境补给", "按基准"],
		[{"id":"foothold", "terrain":"plains", "ownerId":"enemy", "occupierId":"player"}, "前沿补给", "按基准"],
		[{"id":"foreign", "terrain":"plains", "ownerId":"enemy"}, "境外远征", "+40%"],
		[{"id":"sea", "terrain":"ocean"}, "海上远征", "+40%"],
	]
	var ally_factions := [{"id":"ally", "alive":true, "hasAlliance":true}]
	for check: Array in supply_cases:
		var tile: Dictionary = check[0]
		var vision := {str(tile.id):true}
		var detail: String = Help.describe(tile, vision, ally_factions).detail
		if not ("补给影响：" + str(check[1]) in detail and "每月金币、粮草维护费" + str(check[2]) in detail):
			push_error("Wrong hover supply effect for %s: %s" % [tile.id, detail])
			return
		var short_hover: Dictionary = Help.describe(tile, vision, ally_factions, {}, false)
		if "补给影响" in short_hover.detail:
			push_error("Supply impact must stay behind the detail delay")
			return
	if not "补给影响：当前不可确认" in fog.detail or "+40%" in fog.detail or "境外" in fog.detail:
		push_error("Fog must not leak current supply effects")
		return
	print("Tile hover help: visibility, phase and six supply classes passed")
	quit(0)
