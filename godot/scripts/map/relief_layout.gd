extends RefCounted
## 每个实时可见地块生成一组模型落点。坐标以地块半径为单位，不写入战役。
const Landscape = preload("res://scripts/map/greyfir_landscape.gd")
const Company = preload("res://scripts/map/illuminated_company.gd")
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
	if kind in ["special", "griffin_rider"] and race in ["elf", "giant", "undead"]:
		kind += "_" + race
	return "unit_" + kind


static func _color(canvas, owner: String) -> Color:
	if owner == "player":
		return VERMILION
	if owner == "raiders":
		return Color("663d34", 0.0)
	var faction: Dictionary = canvas.faction_by_id.get(owner, {})
	return Color(Color.from_string(str(faction.get("color", "")), Color("b33422")), 0.0)


static func figures_at(canvas, tile: Dictionary) -> Array:
	var figures := []
	for army: Dictionary in canvas.legions_by_hex.get(tile.id, []):
		var faction: Dictionary = canvas.faction_by_id.get(army.ownerId, {})
		var race: String = canvas.player_race if army.ownerId == "player" else str(faction.get("race", "human"))
		var model := army_model(army, tile.terrain == "ocean", race)
		var dye := _color(canvas, str(army.ownerId))
		dye.a = 1.0 if canvas.active_legion_ids.has(army.id) else 0.0
		figures.append([model, dye])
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
	_add("furrows" + str(plot), Vector2.ZERO, Vector3(0.99, 0.84, 0.99), yaw)
	_model(FIELDS[layout], offset, k, -yaw, 0.74)
	if not busy and not farm.busy:
		var extra := Vector2(-0.42 if offset.x > 0 else 0.42, -0.21 if offset.y >= -0.10 else 0.17)
		if season == "autumn" and Landscape.HARVEST.has(layout):
			_model("harvest", extra, 1.0)
		elif season != "winter" and (layout in [0, 4, 5, 10] or farm.toward != Vector2.ZERO):
			_model("node_farmland" if layout % 2 == 0 else "bush", extra, 0.82, yaw, 0.47)


func _district(buildings: Array, occupied: bool, dye: Color) -> void:
	# 初始六槽和后续两槽沿聚落两侧展开。驻军占用前排时，最后两座退到侧翼。
	var k := 0.467 if buildings.size() <= 3 else 0.386
	for i in buildings.size():
		var lot: Vector2 = LOTS[i]
		if occupied and buildings.size() <= 3:
			lot = [Vector2(-0.58, -0.07), Vector2(0.575, 0.215), LOTS[2]][i]
		if occupied and i >= 6:
			lot = Vector2(-0.55 if i == 6 else 0.55, 0.39)
		_model("building_" + buildings[i], lot, k, -lot.x * 0.41, 0.84, dye)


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
	var colony: bool = canvas.colony_marks.has(id)
	var caravan := str(tile.ownerId).begins_with("caravan-")
	var traveler := scout or colony or caravan
	var landmark := site != "none" and site != "farmland"
	var crowded := army or traveler or not lots.is_empty()
	var dye := _color(canvas, str(tile.ownerId))
	var variant := hash([canvas.map_seed, id, "miniature"])
	var direction := (float(variant % 9) - 4.0) * 0.056
	var coal := HexMapEngine.strategic_resource(tile) == "coal"
	_landscape(decor, crowded, landmark or coal or not lots.is_empty())
	if not farm.is_empty():
		_farm(farm, canvas.current_season, crowded or landmark)
	if landmark:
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
		_model("node_" + site, offset, k, direction, 1.09, dye)
	elif coal:
		_model("building_coal_mine", Vector2(0, -0.18 if crowded else 0.20), 0.887 if crowded else 1.04, direction)
	elif terrain == "tundra":
		_model("snowpine", Vector2(-0.39, -0.19), 0.58, direction, 0.65)
		_model("shale", Vector2(0.38, -0.21), 0.68, 0.46)
	elif terrain == "desert" and variant % 3 != 0:
		_model("oasis", Vector2(0.34, -0.282), 0.94, direction)
	elif terrain == "swamp":
		_model("marsh", Vector2(-0.26, -0.27), 1.06, direction, 0.0)
	elif terrain == "ocean" and not crowded:
		_model("shore", Vector2(0.22 * sin(float(variant)), -0.132), 0.82, direction, 0.0)
	elif terrain == "urban" and lots.is_empty():
		_model("building_housing", Vector2(0.14, -0.22), 0.821, direction)
	if not lots.is_empty():
		_district(lots, army, dye)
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
	_company(figures, landmark or not lots.is_empty() or traveler)
	return _parts
