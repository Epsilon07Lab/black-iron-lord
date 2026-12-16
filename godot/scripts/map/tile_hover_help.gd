class_name TileHoverHelp
extends RefCounted

const C = preload("res://scripts/engine/constants.gd")
const L = preload("res://scripts/content/world_lore.gd")
const Military = preload("res://scripts/engine/military.gd")

static func describe(hex: Dictionary, vision_visible: Dictionary, factions: Array, hints: Dictionary = {}, include_supply: bool = true) -> Dictionary:
	if hex.is_empty():
		return {"title": "", "summary": "", "detail": ""}
	var visible := vision_visible.has(str(hex.get("id", "")))
	if not visible and not bool(hex.get("explored", false)):
		return {"title": "未探索", "summary": "地形未知", "detail": "派斥候或让军团靠近，才能确认这里是什么地形。"}
	var terrain := str(hex.get("terrain", ""))
	var label := str(L.TERRAIN_LABELS.get(terrain, "未知地形"))
	var node := str(hex.get("nodeType", "none"))
	var node_info: Dictionary = L.NODE_LORE.get(node, {})
	var node_label := "" if node == "none" else str(node_info.get("name", ""))
	var summary := label if node_label.is_empty() or node_label == label else "%s · %s" % [label, node_label]
	var parts: PackedStringArray = []
	var terrain_text := str(L.TERRAIN_SUMMARY.get(terrain, ""))
	if not terrain_text.is_empty():
		parts.append(terrain_text)
	if terrain != "ocean" and C.TERRAIN_MOVE_COSTS.has(terrain):
		parts.append("陆军基础移耗：%d。官道、己方地块和军团类型可能改变实际移耗。" % int(C.TERRAIN_MOVE_COSTS[terrain]))
	if not visible:
		parts.append("曾经探索；当前归属、守军和占领情况未知。")
		if include_supply:
			parts.append("\n补给影响：当前不可确认。")
		return {"title": "战争迷雾", "summary": summary, "detail": " ".join(parts)}

	var title := "无主地块"
	var owner: Variant = hex.get("ownerId")
	if terrain == "ocean":
		title = "海域"
	elif owner == "player":
		title = "我方领土"
	elif owner == "raiders":
		title = "荒野游匪"
	elif owner != null and str(owner) != "":
		title = "外部势力"
		for faction in factions:
			if faction is Dictionary and faction.get("id") == owner:
				title = str(faction.get("name", title))
				break
	var occupier: Variant = hex.get("occupierId")
	if occupier != null and str(occupier) != "":
		parts.append("此格处于战时占领状态；占领不等于改变归属。")
	if terrain != "ocean" and int(hex.get("garrisonPower", 0)) > 0:
		parts.append("地块守军战力：%d。" % int(hex.garrisonPower))
	if bool(hints.get("attack", false)):
		parts.append("当前选中的军团可以在此发起攻击。")
	elif bool(hints.get("move", false)):
		parts.append("当前选中的军团可以在此行军。")
	if bool(hints.get("scout", false)):
		parts.append("当前选中的斥候可以到达此处。")
	if include_supply:
		parts.append("\n" + _tile_supply_impact(hex, factions))
	return {"title": title, "summary": summary, "detail": " ".join(parts)}


static func _tile_supply_impact(hex: Dictionary, factions: Array) -> String:
	# 只查询当前可见的一格，不依赖地图补给图层，也不重算整张地图。
	var probe := {"ownerId": "player", "hexId": str(hex.get("id", ""))}
	var supply := Military.get_supply_zone(probe, {"hexes": [hex], "factions": factions})
	var label := "海上远征" if hex.get("terrain") == "ocean" else str(supply.label)
	var change := roundi((float(supply.mult) - 1.0) * 100.0)
	var fee := "按基准" if change == 0 else "%s%d%%" % ["+" if change > 0 else "−", absi(change)]
	return "补给影响：%s · 每月金币、粮草维护费%s。" % [label, fee]
