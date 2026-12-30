extends Node2D
## 兵模按世界坐标绘制。点击仍走 HexCanvas 的六边形和军团人数牌。
const ShipIllustration = preload("res://scripts/map/ship_illustration.gd")
const SHEETS := [
	preload("res://assets/illuminated/retinues.png"),
	preload("res://assets/illuminated/silverleaf.png"),
	preload("res://assets/illuminated/frostguard.png"),
	preload("res://assets/illuminated/gravehost.png"),
	preload("res://assets/illuminated/ironhost.png"),
	preload("res://assets/illuminated/brassguard.png"),
	preload("res://assets/illuminated/nightguard.png"),
	preload("res://assets/illuminated/border_patrol.png"),
]
# 每页预留 16 个编号。巨人页末两格为苍白之手和人类重装兵。
const COLUMNS := [4, 4, 4, 4, 3, 4, 4, 3]
const BASE := {
	"light_infantry": 0, "heavy_infantry": 1, "spearman": 2, "knight": 4,
	"cavalry": 5, "lancer": 6, "volley_infantry": 7, "mage": 8,
	"field_gun": 10, "golem": 11, "griffin_rider": 12, "steam_airship": 13,
	"raider": 14, "transport": 15, "heavy_armor": 47,
	"archer": 64, "dragoon": 65, "jager": 66, "trench_grenadier": 67,
	"horse_gun": 68, "canister_gun": 69, "artillery": 70, "special": 71, "arcane_airship": 72,
}
const VARIANTS := {
	"elf": {
		"light_infantry": 16, "heavy_infantry": 17, "spearman": 18, "volley_infantry": 19,
		"jager": 20, "trench_grenadier": 21, "heavy_armor": 22, "cavalry": 23,
		"dragoon": 24, "lancer": 25, "archer": 26, "mage": 27,
		"field_gun": 28, "horse_gun": 29, "special": 30, "griffin_rider": 31,
	},
	"giant": {
		"light_infantry": 32, "heavy_infantry": 33, "spearman": 34, "volley_infantry": 35,
		"trench_grenadier": 36, "heavy_armor": 37, "archer": 38, "mage": 39,
		"field_gun": 40, "horse_gun": 41, "canister_gun": 42, "artillery": 43,
		"special": 44, "griffin_rider": 45,
	},
	"undead": {
		"special": 46,
		"light_infantry": 48, "heavy_infantry": 49, "spearman": 50, "volley_infantry": 51,
		"trench_grenadier": 52, "heavy_armor": 53, "cavalry": 54, "knight": 55,
		"lancer": 56, "archer": 57, "mage": 58, "field_gun": 59,
		"horse_gun": 60, "canister_gun": 61, "artillery": 62, "griffin_rider": 63,
	},
	"goblin": {
		"light_infantry": 80, "heavy_infantry": 81, "spearman": 82, "volley_infantry": 83,
		"jager": 84, "trench_grenadier": 85, "heavy_armor": 86, "archer": 87,
		"mage": 88, "cavalry": 89, "dragoon": 90, "knight": 91,
		"horse_gun": 94, "canister_gun": 95, "artillery": 112, "special": 113,
		"griffin_rider": 114, "lancer": 118, "field_gun": 119,
	},
	"vampire": {
		"light_infantry": 96, "heavy_infantry": 97, "spearman": 98, "volley_infantry": 99,
		"jager": 100, "trench_grenadier": 101, "heavy_armor": 102, "archer": 103,
		"mage": 104, "cavalry": 105, "dragoon": 106, "knight": 107,
		"lancer": 108, "field_gun": 109, "horse_gun": 110, "artillery": 115,
		"special": 116, "griffin_rider": 117, "canister_gun": 120,
	},
}
# 按原画透明边距修正越过等分线的枪尖、旗帜与蝠翼。其余采用等分格。
const REGIONS := {
	39: Rect2(943, 306, 307, 316),
	44: Rect2(2, 932, 308, 318), 46: Rect2(628, 932, 307, 318),
	56: Rect2(4, 630, 327, 306), 57: Rect2(334, 630, 272, 306),
	58: Rect2(611, 630, 306, 306), 59: Rect2(922, 630, 329, 306),
	62: Rect2(617, 944, 301, 306), 63: Rect2(921, 944, 330, 306),
	67: Rect2(5, 412, 381, 408), 68: Rect2(398, 412, 411, 394),
	69: Rect2(818, 412, 430, 400), 70: Rect2(3, 833, 389, 414),
	71: Rect2(400, 810, 402, 437), 72: Rect2(814, 823, 437, 424),
	82: Rect2(621, 1, 323, 312), 86: Rect2(617, 314, 318, 309),
	89: Rect2(309, 623, 311, 313), 91: Rect2(937, 622, 315, 315),
	103: Rect2(948, 305, 311, 314),
	104: Rect2(7, 606, 295, 311), 105: Rect2(318, 606, 299, 311),
	108: Rect2(2, 918, 305, 325), 109: Rect2(311, 939, 316, 305),
	113: Rect2(418, 2, 398, 395), 114: Rect2(818, 2, 433, 399),
	115: Rect2(6, 403, 383, 398), 116: Rect2(393, 404, 411, 404), 117: Rect2(813, 416, 438, 385),
	118: Rect2(4, 802, 397, 441), 119: Rect2(406, 846, 403, 396),
	120: Rect2(818, 846, 433, 396),
}
static var _portraits := {}
var pieces := {}
var _revision := -1
var _selected := {}
var _ink := ShaderMaterial.new()


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ink.shader = preload("res://scripts/map/company_ink.gdshader")
	material = _ink


static func model_key(army: Dictionary, ocean: bool) -> String:
	if ocean and not MilitaryEngine.is_pure_air_legion(army):
		return "transport"
	if army.ownerId == "raiders":
		return "raider"
	var kind := "light_infantry"
	var count := 0
	for key in GameConstants.UNIT_TYPES:
		var n := int(army.units.get(key, 0))
		if n > count:
			kind = key
			count = n
	return kind


static func _index(kind: String, race: String) -> int:
	return VARIANTS.get(race, {}).get(kind, BASE[kind])


static func portrait(kind: String, race: String) -> AtlasTexture:
	return _sprite(_index(kind, race))


static func _sprite(index: int) -> AtlasTexture:
	if not _portraits.has(index):
		var image := AtlasTexture.new()
		image.atlas = SHEETS[index >> 4]
		var cols: int = COLUMNS[index >> 4]
		var cell := image.atlas.get_size() / cols
		var pos := index % 16
		var origin := Vector2(pos % cols, floori(float(pos) / cols)) * cell
		image.region = REGIONS.get(index, Rect2(origin, cell).grow(-2.0))
		image.filter_clip = true
		_portraits[index] = image
	return _portraits[index]


func sync(canvas, projection: Transform2D, radius: float) -> void:
	transform = projection.scaled_local(Vector2.ONE * radius)
	_ink.set_shader_parameter("reveal_edge", canvas.lens.reveal_edge(canvas.size))
	_ink.set_shader_parameter("pivot", canvas.lens.pivot)
	_ink.set_shader_parameter("pixels", canvas.size)
	if canvas.revision == _revision and _selected == canvas.active_legion_ids:
		return
	_revision = canvas.revision
	_selected = canvas.active_legion_ids.duplicate()
	pieces.clear()
	for id: String in canvas.legions_by_hex:
		if not canvas.vision_visible.has(id):
			continue
		var h: Dictionary = canvas.hex_by_id[id]
		var units: Array = canvas.legions_by_hex[id]
		# 每格一个代表。优先显示选中军团，同优先级取人数最多者，人数牌仍合计全格。
		var lead: Dictionary = units[0]
		for army: Dictionary in units:
			var preferred := _selected.has(army.id)
			if preferred == _selected.has(lead.id):
				preferred = army.size > lead.size
			if preferred:
				lead = army
		var center: Vector2 = canvas.hex_to_world(h.q, h.r) / radius
		var own: bool = lead.ownerId == "player"
		var faction: Dictionary = canvas.faction_by_id.get(lead.ownerId, {})
		var dye := Color.WHITE if own else Color(str(faction.get("color", "#625039")))
		var race: String = canvas.player_race if own else str(faction.get("race", "human"))
		var beside: bool = h.nodeType not in ["none", "farmland"] or h.get("outpost") is Dictionary or h.has("deposit")
		var side := 0.99 if beside else 1.08
		var offset := Vector2(-0.395 if beside else 0.0, 0.43)
		if not canvas.district_models.get(id, []).is_empty():
			side = 0.78
			offset = Vector2(0.0, 0.55)
		var rect := Rect2(center + offset - Vector2(0.5, 1.0) * side, Vector2.ONE * side)
		var index := _index(model_key(lead, h.terrain == "ocean"), race)
		pieces[id] = {"sprite": index, "rect": rect, "dye": dye, "own": own}
	queue_redraw()


func _draw() -> void:
	for piece: Dictionary in pieces.values():
		var index: int = piece.sprite
		var rect: Rect2 = piece.rect
		# 旧存档中的海上军团也使用新运输舰，保留原有朝向和阵营色。
		if index == BASE.transport:
			ShipIllustration.paint(self, "transport", rect.get_center(), rect.size.x * 0.9, piece.dye, not piece.own)
			continue
		var image := _sprite(index)
		var extent := image.region.size * (rect.size.x / maxf(image.region.size.x, image.region.size.y))
		rect = Rect2(rect.get_center() - extent * 0.5, extent)
		# 血族驮载骑炮原画朝左。地图上同一方的兵种统一朝向。
		if (not piece.own) != (index == VARIANTS.vampire.horse_gun):
			rect.size.x *= -1.0
		draw_texture_rect_region(image.atlas, rect, image.region, piece.dye)
