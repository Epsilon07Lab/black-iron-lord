extends Node2D
## 区块鸟瞰和建设卡片共用同一裁切区域。图集各行分隔略有偏移。
const Border = preload("res://scripts/map/border_estates.gd")
const GUILDS = preload("res://assets/illuminated/guilds.png")
const ESTATES = preload("res://assets/illuminated/estates.png")
const HARBOURS = preload("res://assets/illuminated/harbours.png")
const PLATES := {
	"farm": [GUILDS, Rect2(3, 3, 308, 308)],
	"lumber_camp": [GUILDS, Rect2(317, 3, 307, 308)],
	"quarry": [GUILDS, Rect2(630, 3, 308, 308)],
	"iron_mine": [GUILDS, Rect2(944, 3, 307, 308)],
	"smelter": [GUILDS, Rect2(3, 317, 308, 301)],
	"forge": [GUILDS, Rect2(317, 317, 307, 301)],
	"workshop": [GUILDS, Rect2(630, 317, 308, 301)],
	"alchemy_lab": [GUILDS, Rect2(944, 317, 307, 301)],
	"mana_refinery": [GUILDS, Rect2(3, 624, 308, 314)],
	"coal_mine": [GUILDS, Rect2(317, 624, 307, 314)],
	"stud_farm": [GUILDS, Rect2(630, 624, 308, 314)],
	"steelworks": [GUILDS, Rect2(944, 624, 307, 314)],
	"machine_works": [GUILDS, Rect2(3, 944, 308, 307)],
	"steam_plant": [GUILDS, Rect2(317, 944, 307, 307)],
	"mithril_foundry": [GUILDS, Rect2(630, 944, 308, 307)],
	"rune_works": [GUILDS, Rect2(944, 944, 307, 307)],
	"harvest_circle": [ESTATES, Rect2(3, 3, 308, 308)],
	"housing": [ESTATES, Rect2(317, 3, 307, 308)],
	"tavern": [ESTATES, Rect2(630, 3, 308, 308)],
	"market": [ESTATES, Rect2(944, 3, 307, 308)],
	"stock_exchange": [ESTATES, Rect2(3, 317, 308, 307)],
	"institute": [ESTATES, Rect2(317, 317, 307, 307)],
	"trade_center": [ESTATES, Rect2(630, 317, 308, 307)],
	"academy": [ESTATES, Rect2(944, 317, 307, 307)],
	"barracks": [ESTATES, Rect2(3, 630, 308, 284)],
	"archery_range": [ESTATES, Rect2(317, 630, 307, 284)],
	"stable": [ESTATES, Rect2(630, 630, 308, 284)],
	"city_wall": [ESTATES, Rect2(944, 630, 307, 284)],
	"arcane_spire": [ESTATES, Rect2(3, 920, 308, 331)],
	"griffin_aerie": [ESTATES, Rect2(317, 920, 307, 331)],
	"manor_hall": [ESTATES, Rect2(630, 920, 308, 331)],
	"council_hall": [ESTATES, Rect2(944, 920, 307, 331)],
	"royal_palace": [HARBOURS, Rect2(3, 3, 412, 412)],
	"imperial_senate": [HARBOURS, Rect2(421, 3, 412, 412)],
	"in_progress": [HARBOURS, Rect2(839, 3, 412, 412)],
	"trade_port": [HARBOURS, Rect2(3, 421, 412, 395)],
	"shipyard": [HARBOURS, Rect2(421, 421, 412, 395)],
	"naval_academy": [HARBOURS, Rect2(839, 421, 412, 395)],
	"coastal_battery": [HARBOURS, Rect2(3, 822, 412, 429)],
	"lighthouse": [HARBOURS, Rect2(421, 822, 412, 429)],
	"outpost": [HARBOURS, Rect2(839, 822, 412, 429)],
}
const LOTS := [
	Vector2(-0.57, 0.21), Vector2(0.57, 0.21),
	Vector2(-0.57, -0.23), Vector2(0.57, -0.23),
	Vector2(-0.22, -0.53), Vector2(0.22, -0.53),
	Vector2(-0.21, 0.38), Vector2(0.21, 0.38),
]
# 驻军移到中轴前排，八槽建筑沿两侧和后排展开。
const GARRISON_LOTS := [
	Vector2(-0.59, 0.32), Vector2(0.59, 0.32),
	Vector2(-0.59, -0.05), Vector2(0.59, -0.05),
	Vector2(-0.51, -0.42), Vector2(0.51, -0.42),
	Vector2(-0.17, -0.53), Vector2(0.17, -0.53),
]

static var _portraits := {}
var _revision := -1
var _ink := ShaderMaterial.new()
var _stamps := []


static func portrait(kind: String, race := "") -> AtlasTexture:
	var variant := race in Border.RACES and kind in Border.HARBOURS
	var key := kind + "_" + race if variant else kind
	if not _portraits.has(key):
		var image := AtlasTexture.new()
		if variant:
			image.atlas = Border.SHEET
			image.region = Border.region(race, kind)
		else:
			var entry: Array = PLATES[kind]
			image.atlas = entry[0]
			image.region = entry[1]
		image.filter_clip = true
		_portraits[key] = image
	return _portraits[key]


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ink.shader = preload("res://scripts/map/company_ink.gdshader")
	material = _ink


func sync(canvas, xform: Transform2D, radius: float) -> void:
	transform = xform.scaled_local(Vector2.ONE * radius)
	_ink.set_shader_parameter("reveal_edge", canvas.lens.reveal_edge(canvas.size))
	_ink.set_shader_parameter("pivot", canvas.lens.pivot)
	_ink.set_shader_parameter("pixels", canvas.size)
	if _revision == canvas.revision:
		return
	_revision = canvas.revision
	_stamps.clear()
	for id: String in canvas.district_models:
		if not canvas.vision_visible.has(id):
			continue
		var tile: Dictionary = canvas.hex_by_id[id]
		var center: Vector2 = canvas.hex_to_world(tile.q, tile.r) / radius
		var race: String = canvas.faction_by_id.get(tile.ownerId, {}).get("race", "")
		var buildings: Array = canvas.district_models[id]
		var occupied: bool = canvas.legions_by_hex.has(id)
		var tight := occupied and buildings.size() > 4
		var side := 0.48 if buildings.size() <= 3 else (0.40 if buildings.size() <= 6 and not tight else 0.34)
		for i in buildings.size():
			var p: Vector2 = GARRISON_LOTS[i] if tight else LOTS[i]
			_stamps.append([portrait(buildings[i], race), Rect2(center + p - Vector2.ONE * side * 0.5, Vector2.ONE * side)])
	queue_redraw()


func _draw() -> void:
	for stamp: Array in _stamps:
		draw_texture_rect(stamp[0], stamp[1], false)
