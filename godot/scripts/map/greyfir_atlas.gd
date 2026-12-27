extends ColorRect
## 灰杉彩绘原图按 13 × 12 世界单位展开，下面的取样坐标用每单位 80 点表示。
## 底图、山林和城镇分层，山林与立体模型使用同一份落点。
const ATLAS := Vector2(1040, 960)
const MANOR := [
	Vector2(473, 456), Vector2(478, 438), Vector2(478, 419), Vector2(496, 423),
	Vector2(507, 411), Vector2(520, 414), Vector2(532, 395), Vector2(532, 381),
	Vector2(555, 392), Vector2(536, 397), Vector2(554, 415), Vector2(555, 409),
	Vector2(574, 419), Vector2(556, 425), Vector2(574, 456), Vector2(570, 490),
	Vector2(539, 496), Vector2(539, 505), Vector2(505, 505), Vector2(505, 497),
	Vector2(472, 494)
]
const VILLAGE := [
	Vector2(686, 349), Vector2(700, 337), Vector2(720, 346), Vector2(734, 329),
	Vector2(749, 337), Vector2(769, 357), Vector2(765, 379), Vector2(739, 391),
	Vector2(704, 390), Vector2(686, 373)
]
const TERRAINS := ["ocean", "plains", "forest", "mountain", "hills", "farmland", "desert", "tundra", "swamp", "basin", "urban"]
var plate: Texture2D = load("res://assets/greyfir/plate.webp")
var _mat := ShaderMaterial.new()
var _revision := -1
var landscape := preload("res://scripts/map/greyfir_landscape.gd").new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mat.shader = load("res://scripts/map/greyfir_ground.gdshader")
	_mat.set_shader_parameter("paper", plate)
	_mat.set_shader_parameter("ground", load("res://assets/greyfir/land.webp"))
	_mat.set_shader_parameter("felt", load("res://assets/greyfir/felt.webp"))
	_mat.set_shader_parameter("grain", load("res://assets/greyfir/mist.png"))
	material = _mat
	add_child(landscape)


func sync(canvas, xform: Transform2D, radius: float) -> void:
	if _revision != canvas.revision:
		_revision = canvas.revision
		var bounds := Rect2i(Vector2i.ZERO, Vector2i.ZERO)
		for h: Dictionary in canvas.world_hexes:
			bounds = bounds.expand(Vector2i(h.q, h.r))
		var cells := Image.create(bounds.size.x + 1, bounds.size.y + 1, false, Image.FORMAT_RGBA8)
		cells.fill(Color.BLACK)
		for h: Dictionary in canvas.world_hexes:
			var seen: bool = canvas.vision_visible.has(h.id)
			if not seen and not h.get("explored", false):
				continue
			var kind := TERRAINS.find(h.terrain)
			if kind < 0:
				kind = 1
			cells.set_pixelv(Vector2i(h.q, h.r) - bounds.position, Color8(kind, 255 if seen else 0, 0))
		_mat.set_shader_parameter("cells", ImageTexture.create_from_image(cells))
		_mat.set_shader_parameter("first_cell", Vector2(bounds.position))
		var tone: Color = canvas._apply_season_terrain_tint(Color.WHITE, "plains")
		_mat.set_shader_parameter("season", Vector3(tone.r, tone.g, tone.b))
	var inverse := xform.affine_inverse()
	_mat.set_shader_parameter("origin", inverse.origin / radius)
	_mat.set_shader_parameter("span", inverse.basis_xform(canvas.size) / radius)
	_mat.set_shader_parameter("pixels", canvas.size)
	_mat.set_shader_parameter("pivot", canvas.lens.pivot)
	_mat.set_shader_parameter("blend", canvas.lens.blend)


func landmark(batch, kind: String, center: Vector2, radius: float) -> void:
	match kind:
		"manor_seat", "fortress", "city":
			_stamp(batch, center, radius, MANOR, Vector2(522, 450))
		"village", "port":
			_stamp(batch, center, radius, VILLAGE, Vector2(727, 363))


func _stamp(batch, center: Vector2, radius: float, outline: Array, origin: Vector2) -> void:
	var tri := Geometry2D.triangulate_polygon(PackedVector2Array(outline))
	for i in range(0, tri.size(), 3):
		var a: Vector2 = outline[tri[i]]
		var b: Vector2 = outline[tri[i + 1]]
		var c: Vector2 = outline[tri[i + 2]]
		var k := radius / 90.0
		batch.add_tri(center + (a - origin) * k, center + (b - origin) * k, center + (c - origin) * k,
			Color.WHITE, Color.WHITE, Color.WHITE, a / ATLAS, b / ATLAS, c / ATLAS)


# 只沿云缘收起城镇插图，地形混合不参与房屋绘制。
func fade_ink(batch, lens, xform: Transform2D) -> void:
	var far := Vector2(maxf(absf(lens.pivot.x), absf(size.x - lens.pivot.x)), maxf(absf(lens.pivot.y), absf(size.y - lens.pivot.y)) / 0.72)
	var soft := maxf(1.0, minf(size.x, size.y) * 0.09)
	var edge: float = lens.blend * (far.length() + soft + 1.0)
	for i in batch.pts.size():
		var delta: Vector2 = xform * batch.pts[i] - lens.pivot
		delta.y /= 0.72
		batch.cols[i].a = 1.0 - smoothstep(0.0, soft, edge - delta.length())
