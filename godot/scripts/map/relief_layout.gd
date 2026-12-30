extends RefCounted
## 每个实时可见地块生成一组模型落点。坐标以地块半径为单位，不写入战役。
const Landscape = preload("res://scripts/map/greyfir_landscape.gd")
const Company = preload("res://scripts/map/illuminated_company.gd")
const NavalMarkers = preload("res://scripts/map/naval_markers.gd")
const Border = preload("res://scripts/map/border_estates.gd")
const SETTLEMENTS := Border.SETTLEMENTS
const STYLED_REALMS := ["elf", "giant", "undead"] + Border.RACES
const FIELDS := [
	"gate", "grapes", "fold", "apples", "stile", "hedge", "pasture",
	"garden", "orchard", "wain", "roses", "apiary", "windmill", "barn",
]
const LOTS := [
	Vector2(-0.51, 0.10), Vector2(0.51, 0.10), Vector2(-0.51, -0.28), Vector2(0.51, -0.28),
	Vector2(-0.29, -0.53), Vector2(0.29, -0.53), Vector2(-0.38, 0.39), Vector2(0.38, 0.39),
]
const VERMILION := Color("c53022", 0.0)

var _parts := []
var _center: Vector2


static func army_model(army: Dictionary, ocean: bool, race: String) -> String:
	var kind := Company.model_key(army, ocean)
	# 与舆图共用兵种表。流寇、运输船和三种机械始终使用通用模型。
	if Company.VARIANTS.get(race, {}).has(kind):
		kind += "_" + race
	return "unit_" + kind


static func _color(canvas, owner: String) -> Color:
	if owner == "player":
		return VERMILION
	if owner == "raiders":
		return Color("663d34", 0.0)
	if owner == "pirates":
		return Color("282130", 0.0)
	var faction: Dictionary = canvas.faction_by_id.get(owner, {})
	return Color(Color.from_string(str(faction.get("color", "")), Color("b33422")), 0.0)


static func race_of(canvas, owner: String) -> String:
	if owner == "player": return canvas.player_race
	return str(canvas.faction_by_id.get(owner, {}).get("race", "human"))


static func outpost_owner(tile: Dictionary) -> String:
	var site: Variant = tile.get("outpost")
	if site is Dictionary and not site.has("colony") and not site.has("voyage"):
		return str(site.ownerId)
	return ""


static func figures_at(canvas, tile: Dictionary) -> Array:
	var figures := []
	for army: Dictionary in canvas.legions_by_hex.get(tile.id, []):
		var race := race_of(canvas, army.ownerId)
		var model := army_model(army, tile.terrain == "ocean", race)
		var dye := _color(canvas, str(army.ownerId))
		dye.a = 1.0 if canvas.active_legion_ids.has(army.id) else 0.0
		figures.append([model, dye])
	var fleets: Array = canvas.fleets_by_hex.get(tile.id, [])
	var boats: Array = canvas.boats_by_hex.get(tile.id, [])
	var merchants: Array = canvas.merchants_by_hex.get(tile.id, [])
	if not fleets.is_empty() or not boats.is_empty() or not merchants.is_empty():
		for ship: Dictionary in NavalMarkers.representatives(fleets, boats, tile.terrain != "ocean", merchants):
			var dye := Color("#cf8516") if ship.type == "merchant" else _color(canvas, ship.ownerId)
			dye.a = 1.0 if ship.id == canvas.active_fleet_id else 0.0
			var model := ["vessel_" + NavalMarkers.appearance(ship), dye]
			# 岸位也进入沙盘的缓存签名，旁边海格有船时避免叠在一起。
			if tile.terrain != "ocean": model.append(NavalMarkers.berth(canvas, tile))
			figures.append(model)
	return figures


static func scout_offset(canvas, tile: Dictionary) -> Vector2:
	var id: String = tile.id
	var beside: bool = canvas.legions_by_hex.has(id) or tile.nodeType not in ["none", "farmland"] \
			or canvas.colony_marks.has(id) or str(tile.ownerId).begins_with("caravan-") \
			or not canvas.district_models.get(id, []).is_empty()
	return Vector2(0.507, 0.354) if beside else Vector2(0, 0.175)


func _add(kind: String, offset: Vector2, scale: Vector3, yaw := 0.0, dye := VERMILION, height := 0.0) -> void:
	var p := _center + offset
	var basis := Basis(Vector3.UP, yaw).scaled_local(scale)
	_parts.append([kind, Transform3D(basis, Vector3(p.x, height, p.y)), dye])


func _model(kind: String, offset: Vector2, k: float, yaw := 0.0, shadow := 0.76, dye := VERMILION) -> void:
	_add(kind, offset, Vector3.ONE * k, yaw, dye)
	if shadow > 0:
		var width := k * shadow
		_add("shadow", offset + Vector2(0.058, -0.037) * width, Vector3(width, 1.0, width * 0.78), yaw)


func _landscape(decor: Dictionary, crowded: bool, built: bool) -> void:
	var station: Vector2 = decor.get("station", Vector2.ZERO)
	if station != Vector2.ZERO and not crowded and not built:
		_model("building_tavern", station, 0.42, -station.x * 0.4)
	for mark in decor.get("marks", []):
		var d: Vector2 = mark.offset
		var h: float = mark.height
		var sprite: int = mark.sprite
		var yaw: float = mark.yaw
		var key: String
		if mark.sheet == Landscape.MEADOW:
			if not crowded:
				_model("shale" if sprite >= 18 else "flowers", d, h * 0.96, yaw, 0.0)
			continue
		if mark.sheet == Landscape.HEIGHTS:
			if built:
				# 矿口靠前，保留后方主峰，侧峰和矮丘给工地让路。
				if sprite >= 6:
					continue
				d = Vector2(-0.119, -0.285)
				h *= 0.57 if crowded else 0.846
			elif crowded:
				if h < 0.8: continue
				d = Vector2(d.x * 0.86, -0.37)
				h *= 0.62
			key = "hill" if sprite >= 12 else ("rock" if sprite >= 6 else "peak")
			_add(key + str(sprite % 3), d, Vector3(mark.width * 0.93, 0.94, 0.90) * h, yaw)
			_add("shadow", d, Vector3(1.33 * h, 1, 1.13 * h), yaw)
		else:
			if (crowded and d.y > -0.12) or (built and d.length() < 0.71):
				continue
			# 斜视时上沿的树冠会投到后排地块，林缘逐渐降为矮木。
			if d.y < -0.24 and absf(d.x) > 0.12:
				h = minf(h, maxf(0.243, (d.y + 0.885) * 1.41))
			key = ("fir" if sprite < 8 else "oak") + str(sprite % 3)
			if sprite >= 16:
				key = "bush"
			var w: float = mark.width * h * (0.743 if sprite < 8 else 0.57)
			_add(key, d, Vector3(w, h * 0.747, w), yaw)
			_add("shadow", d + Vector2(0.066, -0.055) * h, Vector3(w * 0.90, 1, w * 0.79))


func _farm(farm: Dictionary, season: String, busy: bool) -> void:
	var layout: int = farm.layout
	var yaw := (float(farm.seed % 9) - 4.0) * 0.063
	var pose := Landscape.farm_pose(farm)
	var offset: Vector2 = pose.offset
	var k: float = pose.scale
	if busy and not farm.busy:
		offset = Vector2(-0.42, -0.17)
		k *= 0.64
	var plot := 0
	if layout in [2, 3, 5, 6, 8, 11]:
		plot = 1  # 牧场和果园
	elif layout in [1, 7, 10]:
		plot = 2  # 藤架和菜圃
	if farm.has("verge"):
		_add("furrows" + str(plot), offset, Vector3(0.43, 0.84, 0.43), yaw)
	else:
		_add("furrows" + str(plot), Vector2.ZERO, Vector3(0.99, 0.84, 0.99), yaw)
	_model(FIELDS[layout], offset, k, -yaw, 0.74)
	if not busy and not farm.busy:
		var extra := Vector2(-0.42 if offset.x > 0 else 0.42, -0.21 if offset.y >= -0.10 else 0.17)
		if season == "autumn" and Landscape.HARVEST.has(layout):
			_model("harvest", extra, 1.0)
		elif season != "winter" and (layout in [0, 4, 5, 10] or farm.toward != Vector2.ZERO):
			_model("node_farmland" if layout % 2 == 0 else "bush", extra, 0.82, yaw, 0.47)


static func building_model(kind: String, race: String) -> String:
	var key := "building_" + kind
	if kind == "in_progress" or race not in STYLED_REALMS: return key
	# 电脑势力只经营港区。无区块的城镇另用一座民居。
	if race in Border.RACES and kind not in Border.HARBOURS and kind != "housing": return key
	return key + "_" + race


func _district(buildings: Array, levels: Array, occupied: bool, dye: Color, race: String, dense_port: bool) -> void:
	# 初始六槽和后续两槽沿聚落两侧展开。驻军占用前排时，最后两座退到侧翼。
	var k := 0.467 if buildings.size() <= 3 else 0.386
	if dense_port: k = 0.335
	for i in buildings.size():
		var lot: Vector2 = LOTS[i]
		if occupied and buildings.size() <= 3:
			lot = [Vector2(-0.58, -0.07), Vector2(0.575, 0.215), LOTS[2]][i]
		if occupied and i >= 6:
			lot = Vector2(-0.55 if i == 6 else 0.55, 0.39)
		if dense_port:
			lot = Vector2(lot.x * 1.16, lot.y + 0.14)
		var model := building_model(buildings[i], race)
		var yaw := -lot.x * 0.41
		_model(model, lot, k, yaw, 0.84, dye)
		# 二级立门柱，三级挂旗。升级途中仍按已投产的等级显示。
		if levels[i] >= 2:
			_add("extension_" + str(mini(levels[i], 3)), lot, Vector3.ONE * k, yaw, dye)


func _company(figures: Array, busy: bool) -> void:
	var count := figures.size()
	if count == 0: return
	var cols := mini(count, maxi(2, ceili(sqrt(float(count)))))
	var rows := ceili(float(count) / cols)
	var scale_factor := 1.16 if count == 1 else minf(1.39 / cols, (0.83 if busy else 1.27) / rows)
	for i in count:
		var row := floori(float(i) / cols)
		var n := mini(cols, count - row * cols)
		var x := (float(i % cols) - (n - 1) * 0.5) * (scale_factor + 0.032)
		var y := (0.423 if busy else 0.254) + (row - (rows - 1) * 0.5) * scale_factor * 0.89
		if count == 1 and busy:
			x = -0.216
			scale_factor = 0.858
		_model(figures[i][0], Vector2(x, y), scale_factor, -x * 0.28, 1.04, figures[i][1])


func compose(canvas, tile: Dictionary, center: Vector2, figures: Array, farm: Dictionary, decor: Dictionary) -> Array:
	_center = center
	var id: String = tile.id
	var site: String = tile.nodeType
	var terrain: String = tile.terrain
	var army := not figures.is_empty()
	var lots: Array = canvas.district_models.get(id, [])
	var scout: bool = canvas.scouts_by_hex.has(id)
	var colony: bool = terrain != "ocean" and canvas.colony_marks.has(id)
	var caravan := str(tile.ownerId).begins_with("caravan-")
	var camp := outpost_owner(tile)
	var traveler := scout or colony or caravan or not camp.is_empty()
	var landmark := site != "none" and site != "farmland"
	var crowded := army or traveler or not lots.is_empty()
	var dye := _color(canvas, str(tile.ownerId))
	var variant := hash([canvas.map_seed, id, "miniature"])
	var direction := (float(variant % 9) - 4.0) * 0.056
	var race := race_of(canvas, str(tile.ownerId))
	var suffix := "_" + race if race in STYLED_REALMS else ""
	# 地精穹顶和血族尖塔较宽。港区两侧都有建筑时，聚落居中给船厂和炮台留位。
	var dense_port := race in Border.RACES and NavalMarkers.crowded_port(canvas, id)
	var deposit := HexMapEngine.strategic_resource(tile)
	var resource := terrain != "ocean" and deposit in ["coal", "horses", "mithril"]
	var roadside: Dictionary = canvas.art.highways.terrain_offsets
	_landscape(decor, crowded, landmark or resource or not lots.is_empty())
	if not farm.is_empty():
		_farm(farm, canvas.current_season, crowded or landmark or resource)
	if landmark or resource:
		var offset := Vector2(0.0, 0.095)
		var k := 1.05 if lots.is_empty() else 0.818
		if army:
			offset = Vector2(0.124, -0.087)
			k *= 0.856
		elif crowded:
			offset = Vector2(0, -0.021)
		elif terrain == "mountain":
			offset = Vector2(0.093, 0.192)
			k = 0.894
		if dense_port:
			offset.x = 0.0
			k *= 0.90
		var model := "node_" + site + (suffix if site in SETTLEMENTS else "")
		if resource:
			# 矿藏优先选对应矿井。马匹和秘银在村庄、遗迹旁分列，不抹掉这些地标。
			if site in ["village", "ancient_ruin"]:
				_model(model, offset + Vector2(-0.20, -0.16), k * 0.67, direction, 1.09, dye)
				offset += Vector2(0.25, 0.09)
				k *= 0.74
			model = "deposit_" + deposit
		_model(model, offset, k, direction, 1.09, dye)
	elif terrain == "tundra":
		_model("snowpine", roadside.get(id, Vector2(-0.39, -0.19)), 0.58, direction, 0.65)
		if not roadside.has(id):
			_model("shale", Vector2(0.38, -0.21), 0.68, 0.46)
	elif terrain == "desert" and variant % 3 != 0:
		_model("oasis", roadside.get(id, Vector2(0.34, -0.282)), 0.72 if roadside.has(id) else 0.94, direction)
	elif terrain == "swamp":
		_model("marsh", roadside.get(id, Vector2(-0.26, -0.27)), 0.78 if roadside.has(id) else 1.06, direction, 0.0)
	elif terrain == "ocean" and tile.has("pirateLair"):
		_model("building_pirate_lair", Vector2(-0.35, -0.52) if crowded else Vector2.ZERO, 0.45 if crowded else 0.96)
	elif terrain == "ocean" and not crowded:
		_model("shore", Vector2(0.22 * sin(float(variant)), -0.132), 0.82, direction, 0.0)
	elif terrain == "urban" and lots.is_empty():
		_model(building_model("housing", race), Vector2(0.14, -0.22), 0.821, direction)
	if not lots.is_empty():
		_district(lots, canvas.district_levels[id], army, dye, race, dense_port)
	if not camp.is_empty():
		var beside := landmark or resource or army or scout
		_model("work_outpost", Vector2(-0.43, 0.28) if beside else Vector2.ZERO,
				0.65 if beside else 1.0, direction, 0.87, _color(canvas, camp))
	if caravan:
		_model("caravan", Vector2(0, -0.12 if army else 0.05), 0.87 if army else 1.14, direction)
	if scout:
		var anchor := scout_offset(canvas, tile)
		var tint := Color("34757d", 0.0)
		for scout_item in canvas.scouts_by_hex[id]:
			if scout_item.id == canvas.active_scout_id:
				tint.a = 1.0
		_model("scout", anchor, 0.553 if anchor.x > 0 else 1.07, 0.11, 0.59, tint)
	if colony:
		var kind := "colonists" if canvas.colony_marks[id] == "殖" else "building_in_progress"
		_model(kind, Vector2(-0.41, -0.268) if army or landmark else Vector2(0, -0.04), 0.76 if army or landmark else 1.03)
	if terrain != "ocean" and not figures.is_empty() and figures.back()[0].begins_with("vessel_"):
		var vessel: Array = figures.back()
		var anchor: Vector2 = vessel[2]
		var size := 0.35 if NavalMarkers.crowded_port(canvas, id) else 0.46
		_model(vessel[0], anchor, size, -anchor.x * 0.54, 1.04, vessel[1])
		figures = figures.slice(0, -1)
	_company(figures, landmark or not lots.is_empty() or traveler)
	return _parts
