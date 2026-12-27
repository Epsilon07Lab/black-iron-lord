extends Node2D
## 兵模按世界坐标绘制。点击仍走 HexCanvas 的六边形和军团人数牌。
const SHEET := preload("res://assets/illuminated/retinues.png")
const FIGURES := {
	"light_infantry": 0, "heavy_infantry": 1, "spearman": 2, "archer": 3,
	"knight": 4, "cavalry": 5, "dragoon": 5, "lancer": 6,
	"volley_infantry": 7, "jager": 7, "trench_grenadier": 7,
	"mage": 8, "special": 9, "field_gun": 10, "horse_gun": 10,
	"canister_gun": 10, "artillery": 10, "heavy_armor": 11, "golem": 11,
	"griffin_rider": 12, "steam_airship": 13, "arcane_airship": 13,
}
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


static func figure(army: Dictionary, ocean: bool) -> int:
	var kind := model_key(army, ocean)
	if kind == "transport": return 15
	if kind == "raider": return 14
	return FIGURES.get(kind, 0)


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
		var dye := Color.WHITE if own else Color(str(canvas.faction_by_id.get(lead.ownerId, {}).get("color", "#625039")))
		var beside: bool = h.nodeType in ["manor_seat", "city", "fortress", "port", "village"]
		var side := 0.99 if beside else 1.08
		var offset := Vector2(-0.395 if beside else 0.0, 0.43)
		var rect := Rect2(center + offset - Vector2(0.5, 1.0) * side, Vector2.ONE * side)
		pieces[id] = {"sprite": figure(lead, h.terrain == "ocean"), "rect": rect, "dye": dye, "own": own}
	queue_redraw()


func _draw() -> void:
	var cell := SHEET.get_size() / 4.0
	for piece: Dictionary in pieces.values():
		var index: int = piece.sprite
		var src := Rect2(Vector2(index % 4, floori(index / 4.0)) * cell, cell).grow(-2.0)
		var rect: Rect2 = piece.rect
		if not piece.own:
			rect.size.x *= -1.0
		draw_texture_rect_region(SHEET, rect, src, piece.dye)
