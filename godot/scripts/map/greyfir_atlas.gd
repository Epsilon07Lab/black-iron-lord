extends ColorRect
## 彩绘底图、海图、山林与聚落分层。军团、道路、迷雾和选格仍由 HexCanvas 绘制。
const TERRAINS := ["ocean", "plains", "forest", "mountain", "hills", "farmland", "desert", "tundra", "swamp", "basin", "urban"]
const SEA := 11
const UNKNOWN := 12
const CORNERS := preload("res://assets/illuminated/corners.png")
# 底层保留纸面与季节光色，单独为麦垄指定颜料。
const WHEAT := {
	"spring": Color("e1b761"), "summer": Color("eabd63"),
	"autumn": Color("f5b856"), "winter": Color("cbb897"),
}
var _mat := ShaderMaterial.new()
var _revision := -1
var landscape := preload("res://scripts/map/greyfir_landscape.gd").new()
var districts := preload("res://scripts/map/illuminated_districts.gd").new()
var lanes := preload("res://scripts/map/country_lanes.gd").new()
var highways := RoadArt.new()
var sea := preload("res://scripts/map/illuminated_sea.gd").new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mat.shader = preload("res://scripts/map/greyfir_ground.gdshader")
	_mat.set_shader_parameter("paper", load("res://assets/greyfir/plate.webp"))
	_mat.set_shader_parameter("felt", load("res://assets/greyfir/felt.webp"))
	_mat.set_shader_parameter("fibers", load("res://assets/textures/terrain_grain.png"))
	_mat.set_shader_parameter("grain", load("res://assets/greyfir/mist.png"))
	material = _mat
	add_child(sea)
	add_child(lanes)
	add_child(highways)
	add_child(landscape)
	add_child(districts)


func sync(canvas, xform: Transform2D, radius: float) -> void:
	if _revision != canvas.revision:
		_revision = canvas.revision
		var bounds := Rect2i(Vector2i.ZERO, Vector2i.ZERO)
		for h: Dictionary in canvas.world_hexes:
			bounds = bounds.expand(Vector2i(h.q, h.r))
		var cells := Image.create(bounds.size.x + 1, bounds.size.y + 1, false, Image.FORMAT_RGBA8)
		cells.fill(Color.BLACK)
		var allegiances := Image.create(cells.get_width(), cells.get_height(), false, Image.FORMAT_RGBA8)
		allegiances.fill(Color.TRANSPARENT)
		var water := {}
		for h: Dictionary in canvas.world_hexes:
			var seen: bool = canvas.vision_visible.has(h.id)
			var qr := Vector2i(h.q, h.r)
			var kind := UNKNOWN
			var crop := 0
			if seen or h.get("explored", false):
				if h.terrain == "ocean":
					kind = SEA
					water[qr] = h.id
				else:
					kind = maxi(TERRAINS.find(h.terrain), 1)
					if canvas.layer_mode == "political" and h.ownerId != null:
						var dye := Color.TRANSPARENT
						if h.ownerId == "player":
							dye = Color(0.87, 0.66, 0.27, 0.18)
						elif h.ownerId == "raiders" and seen:
							dye = Color(0.72, 0.26, 0.17, 0.32)
						elif canvas.faction_by_id.has(h.ownerId):
							var color := Color(str(canvas.faction_by_id[h.ownerId].get("color", "#b84a39")))
							dye = Color(color, 0.32 if seen else 0.18)
						allegiances.set_pixelv(qr - bounds.position, dye)
					if h.nodeType in lanes.HOMES:
						crop = 106 if h.nodeType == "village" else 55
					elif h.nodeType == "farmland" or h.terrain == "farmland":
						crop = 255
			cells.set_pixelv(qr - bounds.position, Color8(kind, 255 if seen else 0, crop, 255 if crop == 255 and landscape.beside_village(h.id) else 0))
		var salt := hash([canvas.map_seed, "furrows"])
		_mat.set_shader_parameter("field_shift", Vector2(salt % 139, (salt >> 9) % 173))
		var occupied: Dictionary = canvas.fleets_by_hex.merged(canvas.boats_by_hex)
		occupied.merge(canvas.merchants_by_hex)
		occupied.merge(canvas.sea_sites)
		sea.update_chart(canvas, water, occupied)
		_mat.set_shader_parameter("cells", ImageTexture.create_from_image(cells))
		_mat.set_shader_parameter("allegiances", ImageTexture.create_from_image(allegiances))
		_mat.set_shader_parameter("political", canvas.layer_mode == "political")
		_mat.set_shader_parameter("board_apothem", (canvas.world_board_radius + 0.73) * 1.5 if canvas.world_board_radius > 0 else 0.0)
		_mat.set_shader_parameter("first_cell", Vector2(bounds.position))
		var wheat: Color = WHEAT[canvas.current_season]
		_mat.set_shader_parameter("wheat", Vector3(wheat.r, wheat.g, wheat.b))
		var tone: Color = canvas._apply_season_terrain_tint(Color.WHITE, "plains")
		_mat.set_shader_parameter("season", Vector3(tone.r, tone.g, tone.b))
	lanes.sync(canvas, xform, radius)
	districts.visible = canvas.zoom_level >= HexMapView.PLACE_NAME_ZOOM and canvas.lens.blend < 1.0
	if districts.visible:
		districts.sync(canvas, xform, radius)
	sea.transform = xform.scaled_local(Vector2.ONE * radius)
	sea.modulate.a = 1.0 - canvas.lens.blend
	var inverse := xform.affine_inverse()
	_mat.set_shader_parameter("origin", inverse.origin / radius)
	_mat.set_shader_parameter("span", inverse.basis_xform(canvas.size) / radius)
	_mat.set_shader_parameter("pixels", canvas.size)
	_mat.set_shader_parameter("pivot", canvas.lens.pivot)
	_mat.set_shader_parameter("blend", canvas.lens.blend)
	_mat.set_shader_parameter("reveal_edge", canvas.lens.reveal_edge(canvas.size))


# 只沿可用地图区域装饰，不覆盖侧栏、军团指令或顶部工具栏。
func illuminate(canvas, frame: Rect2, opacity: float) -> void:
	if opacity <= 0.0 or frame.size.x < 350 or frame.size.y < 240:
		return
	var edge := frame.grow(-4.0)
	var leaf := Vector2.ONE * clampf(frame.size.y * 0.087, 32, 76)
	var half := CORNERS.get_size() * 0.5
	# 让画框外的地形逐渐退到侧栏、按钮和观战台文字下方。
	var inner := edge.grow(-leaf.x * 0.24)
	var outer := edge.grow(leaf.x * 0.65)
	var full := outer.merge(Rect2(Vector2.ZERO, canvas.size)).grow(1.0)
	var corners := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
	var shade := Color("0e1c20", 0.69)
	var clear := Color(shade, 0.0)
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var p := outer.position + outer.size * a
		var q := outer.position + outer.size * b
		canvas.draw_polygon(PackedVector2Array([inner.position + inner.size * a, inner.position + inner.size * b, q, p]),
				PackedColorArray([clear, clear, shade, shade]))
		canvas.draw_colored_polygon(PackedVector2Array([p, q, full.position + full.size * b, full.position + full.size * a]), shade)
	canvas.draw_rect(edge, Color("69411f", opacity * 0.9), false, 3.5, true)
	canvas.draw_rect(edge, Color("edbd62", opacity), false, 1.6, true)
	canvas.draw_rect(edge.grow(-3), Color("a46b30", opacity * 0.84), false, 1.0)
	for corner: Vector2 in corners:
		var pos := edge.position + (edge.size - leaf) * corner
		canvas.draw_texture_rect_region(CORNERS, Rect2(pos, leaf), Rect2(corner * half, half), Color(1, 1, 1, opacity))
