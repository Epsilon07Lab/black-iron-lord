extends SubViewport
## 按世界坐标缓存一张连续雾图，平移、缩放和切换沙盘只变换同一张图。
## 覆在地表、道路和模型之上，仍给军令、高亮、国界和人数牌留出上层。
const PIXELS_PER_RADIUS := 16
const FOG_SHADER := preload("res://scripts/map/war_fog.gdshader")

var bounds := Rect2()
var _material := ShaderMaterial.new()
var _signature := -1
var _parchment := false


func _ready() -> void:
	disable_3d = true
	transparent_bg = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var wash := ColorRect.new()
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wash.material = _material
	_material.shader = FOG_SHADER
	_material.set_shader_parameter("mist", load("res://assets/greyfir/mist.png"))
	add_child(wash)
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func sync(canvas, signature: int, radius: float, parchment: bool) -> void:
	if signature == _signature and _parchment == parchment:
		return
	if signature != _signature:
		_signature = signature
		var rect := Rect2i()
		var plane := Rect2()
		for h: Dictionary in canvas.world_hexes:
			rect = rect.expand(Vector2i(h.q, h.r))
			plane = plane.expand(canvas.hex_to_world(h.q, h.r) / radius)
		var cells := Image.create(rect.size.x + 1, rect.size.y + 1, false, Image.FORMAT_RGB8)
		cells.fill(Color.BLACK)
		for h: Dictionary in canvas.world_hexes:
			var clear: bool = canvas.vision_visible.has(h.id)
			var explored: bool = clear or h.get("explored", false)
			# 行商据点沿用原先的常亮规则，仅影响雾色，不授予附近军团视野。
			clear = clear or (explored and str(h.ownerId).begins_with("caravan-"))
			cells.set_pixelv(Vector2i(h.q, h.r) - rect.position, Color8(255, 255 if explored else 0, 255 if clear else 0))
		plane = plane.grow(1.6)
		size = Vector2i((plane.size * PIXELS_PER_RADIUS).ceil())
		bounds = Rect2(plane.position * radius, plane.size * radius)
		_material.set_shader_parameter("sight", ImageTexture.create_from_image(cells))
		_material.set_shader_parameter("first_cell", Vector2(rect.position))
		_material.set_shader_parameter("origin", plane.position)
		_material.set_shader_parameter("span", plane.size)
	_parchment = parchment
	_material.set_shader_parameter("parchment", parchment)
	render_target_update_mode = SubViewport.UPDATE_ONCE
