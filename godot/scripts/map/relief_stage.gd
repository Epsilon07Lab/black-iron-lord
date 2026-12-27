extends SubViewport
## 灰杉河谷的透明沙盘，叠在战役地表与军令、迷雾、标记之间。
## 外层只合成揭幕与云，内层正交相机渲染真实视野里的微缩模型。
const Landscape = preload("res://scripts/map/greyfir_landscape.gd")
const TREES := ["tree1", "tree2", "tree4", "tree6"]
const PEAKS := ["peak3", "peak4", "peak5"]
const CAM_DISTANCE: float = 20.0
const REVEAL_FLATTEN: float = 0.72
const SHADER_COMMON: String = """
uniform sampler2D vapor : repeat_enable, filter_linear_mipmap;
uniform vec2 stage_size = vec2(1.0);
uniform vec2 pivot_px = vec2(0.0);
uniform float outer_radius = 0.0;
uniform float edge_soft = 1.0;
uniform float vis_blend = 0.0;
uniform float mist_strength = 0.0;
uniform float vapor_ready = 0.0;

float cloud_edge(vec2 screen_uv) {
	vec2 d = screen_uv * stage_size - pivot_px;
	float s = max(min(stage_size.x, stage_size.y), 0.001);
	vec2 q = d / (s * vec2(1.24, 1.02)) + vec2(0.38, 0.55);
	float dist = length(d / vec2(1.0, 0.72));
	float t = vis_blend;
	float z = outer_radius - 0.5 * edge_soft - dist;
	if (vapor_ready > 0.5 && t > 0.0 && t < 1.0) {
		float r = texture(vapor, q).r;
		z += (r - 0.5) * (0.255 * s) * 4.0 * t * (1.0 - t) * smoothstep(0.06, 0.23, dist / s);
	}
	return z;
}
"""
const REVEAL_SHADER: String = "shader_type canvas_item;\n" + SHADER_COMMON + """
void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float mask = 1.0;
	if (vis_blend < 1.0) {
		float z = cloud_edge(SCREEN_UV);
		mask = smoothstep(-0.5 * edge_soft, 0.5 * edge_soft, z);
	}
	COLOR = vec4(tex.rgb, tex.a * mask);
}
"""
const CLOUD_SHADER: String = "shader_type canvas_item;\n" + SHADER_COMMON + """
void fragment() {
	vec4 result = vec4(0.0);
	if (vapor_ready > 0.5) {
		float t = vis_blend;
		vec2 d = SCREEN_UV * stage_size - pivot_px;
		float s = max(min(stage_size.x, stage_size.y), 0.001);
		float dist = length(d / vec2(1.0, 0.72));
		vec2 n = d / s;
		float j = t - 0.5;
		float z = cloud_edge(SCREEN_UV) / s;
		// 双层反向对位：低层云团、高层云丝，并偏移采样低层得云影密度。
		vec2 L = vec2(0.95, 0.84) + n * (1.0 - 0.33 * j) / vec2(1.53, 1.18) + vec2(-0.083, 0.036) * j;
		vec2 H = vec2(0.279, 0.631) + n * (1.0 - 0.49 * j) / vec2(1.18, 0.96) + vec2(-0.158, 0.062) * j;
		vec2 cloud = texture(vapor, L).gb;
		float g = cloud.x;
		float b = cloud.y;
		float strands = texture(vapor, H).a;
		float cast_density = texture(vapor, L - vec2(0.019, 0.032)).g;
		float k = mist_strength * smoothstep(0.075, 0.166, dist / s);
		float bank = (1.0 - smoothstep(0.067, 0.42 + 0.19 * g, z)) * (1.0 - smoothstep(0.13, 0.60 + 0.17 * g, -z));
		// 自上而下：高层云丝、低层云团、偏移云影，叠出正常透明合成权重。
		float h = (1.0 - smoothstep(0.07, 0.61, abs(z + 0.052))) * pow(strands, 1.55) * 0.40 * k;
		float m = bank * g * 0.91 * k;
		float f = bank * 0.17 * cast_density * k;
		float w_h = h;
		float w_m = m * (1.0 - h);
		float w_f = f * (1.0 - m) * (1.0 - h);
		float alpha = w_h + w_m + w_f;
		vec3 rgb = vec3(0.97, 0.969, 0.943) * w_h
			+ mix(vec3(0.624, 0.688, 0.739), vec3(1.0, 0.992, 0.964), b) * w_m
			+ vec3(0.117, 0.156, 0.205) * w_f;
		// 颜色加权和按 alpha 还原为非预乘 RGB，普通 alpha 输出避免加色或黑边。
		result = vec4(rgb / max(alpha, 0.00001), alpha);
	}
	COLOR = result;
}
"""

var camera: Camera3D
var viewport_3d: SubViewport
var _mist_tex: Texture2D
var _screen: TextureRect
var _reveal_mat: ShaderMaterial
var _mist_mat: ShaderMaterial
var _mist_layer: ColorRect
var _meshes := {}
var _tiles := {}
var _scenery := {}
var _last_view := []
var _paint := StandardMaterial3D.new()
var _contact: Texture2D


func _ready() -> void:
	transparent_bg = true
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_mist_tex = load("res://assets/greyfir/mist.png")
	_contact = load("res://assets/greyfir/contact.png")
	_paint.vertex_color_use_as_albedo = true
	_paint.roughness = 1.0
	_paint.metallic_specular = 0.0
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	for path in ["res://assets/greyfir/miniatures.glb", "res://assets/greyfir/bases.glb"]:
		var scene := (load(path) as PackedScene).instantiate()
		for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[str(node.name)] = node.mesh
		scene.free()
	_build_3d()
	_build_scenery()
	_build_mist_layer()


func render(canvas, lens, transform: Transform2D, revision: int, radius: float) -> void:
	var win: Vector2 = canvas.size
	var view := [win, transform, lens.blend, lens.pivot, lens.cloud_alpha, revision]
	if view == _last_view:
		return
	_last_view = view
	size = Vector2i(win.round()).max(Vector2i.ONE)
	viewport_3d.size = size
	var focus: Vector2 = transform.affine_inverse() * (win * 0.5) / radius
	var pitch: float = deg_to_rad(lens.pitch_deg())
	camera.size = win.y / (radius * transform.x.x)
	camera.position = Vector3(focus.x, 0.0, focus.y) + Vector3(0.0, sin(pitch), cos(pitch)) * CAM_DISTANCE
	camera.rotation.x = -pitch
	var edge := _reveal_edge(win, lens.pivot, lens.blend)
	var strength: float = sin(PI * lens.blend) * lens.cloud_alpha
	_apply_shader_params(_reveal_mat, win, lens.pivot, edge, lens.blend, strength)
	_apply_shader_params(_mist_mat, win, lens.pivot, edge, lens.blend, strength)
	_mist_layer.visible = strength > 0.0 and lens.blend < 1.0
	_sync_tiles(canvas, (transform.affine_inverse() * Rect2(Vector2.ZERO, win)).grow(radius * 2.5), radius)
	viewport_3d.render_target_update_mode = SubViewport.UPDATE_ONCE
	render_target_update_mode = SubViewport.UPDATE_ONCE


func _sync_tiles(canvas, bounds: Rect2, radius: float) -> void:
	# 按坐标取视口附近的格子。未探索区和雾中不建模型，雾中保留原有舆图。
	var kept := {}
	var changed := false
	for id: String in canvas.vision_visible:
		var tile: Dictionary = canvas.hex_by_id[id]
		var pos: Vector2 = canvas.hex_to_world(tile.q, tile.r)
		if not bounds.has_point(pos):
			continue
		var units: Array = canvas.legions_by_hex.get(id, [])
		var figures := []
		for unit: Dictionary in units:
			var own: bool = unit.ownerId == "player"
			var troops: Dictionary = unit.get("units", {})
			var ranged := int(troops.get("archer", 0)) > int(unit.size) / 2.0
			figures.append(("fox" if own else "pine") if ranged else ("iron" if own else "ash"))
		var decoration: Dictionary = canvas.art.landscape.tiles.get(id, {})
		var key := [tile.terrain, tile.nodeType, figures, decoration.get("key", [])]
		if _tiles.has(id) and _tiles[id].key == key:
			kept[id] = _tiles[id]
			continue
		changed = true
		var holder := Node3D.new()
		viewport_3d.add_child(holder)
		holder.position = Vector3(pos.x, 0, pos.y) / radius
		_populate(holder, tile, figures)
		kept[id] = {"key": key, "node": holder}
	for id: String in _tiles:
		if not kept.has(id) or kept[id].node != _tiles[id].node:
			changed = true
			_tiles[id].node.free()
	_tiles = kept
	if changed:
		_sync_scenery(canvas)


# 静态山林按模型实例化，同一视口内的树共用绘制调用。
func _build_scenery() -> void:
	# 从原有岩峰保留不规则山脚，将上坡的顶点展宽、压低并按海拔着色。
	var model_keys := TREES.duplicate()
	for peak: String in PEAKS:
		var data: Array = _meshes[peak].surface_get_arrays(0)
		var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
		for i in colors.size():
			if colors[i].get_luminance() > 0.78:
				colors[i] = Color("998a71")
		data[Mesh.ARRAY_COLOR] = colors
		var rock := ArrayMesh.new()
		rock.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		_meshes["rock_" + peak] = rock
		var hill := SurfaceTool.new()
		hill.begin(Mesh.PRIMITIVE_TRIANGLES)
		hill.set_smooth_group(-1)
		var summit: float = _meshes[peak].get_aabb().size.y
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		for i in vertices.size():
			var v := vertices[i]
			var t := v.y / summit
			v.y = 0.46 * sin(t * PI * 0.5)
			v.x *= 1.0 + 0.25 * t
			v.z *= 0.82
			var grass := Color("465034").lerp(Color("7d774d"), t)
			hill.set_color(grass.lerp(colors[i], 0.45 if v.z > 0.08 and v.x > 0.1 else 0.08))
			hill.add_vertex(v)
		hill.generate_normals()
		_meshes["hill_" + peak] = hill.commit()
		model_keys.append_array([peak, "hill_" + peak, "rock_" + peak])
	for key: String in model_keys:
		var group := MultiMeshInstance3D.new()
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_colors = true
		instances.mesh = _meshes[key]
		group.multimesh = instances
		group.material_override = _paint
		viewport_3d.add_child(group)
		_scenery[key] = instances


func _sync_scenery(canvas) -> void:
	var groups := {}
	for id: String in _tiles:
		var tile: Dictionary = canvas.art.landscape.tiles.get(id, {})
		if tile.is_empty():
			continue
		var occupied: bool = not _tiles[id].key[2].is_empty()
		for mark in tile.marks:
			if mark.sheet == Landscape.MEADOW:
				continue
			var offset: Vector2 = mark.offset
			var k: float = mark.height
			var sprite: int = mark.sprite
			var key: String
			var tint := Color.WHITE
			var scale: Vector3
			if mark.sheet == Landscape.HEIGHTS:
				if occupied:
					if k < 0.80:
						continue
					offset = Vector2(offset.x, -0.32)
					k *= 0.70
				if sprite >= 12:
					key = "hill_" + PEAKS[sprite % 3]
					scale = Vector3(mark.width, 0.86 + 0.26 * mark.width, 0.84) * k
					tint = Color("d6dfd2").lerp(Color("f5eddf"), (sprite - 12) / 11.0)
				else:
					key = ("rock_" if sprite >= 6 else "") + PEAKS[sprite % 3]
					scale = Vector3(mark.width * 0.84, 0.89, 0.79) * k
			else:
				if occupied and offset.y > -0.12:
					continue
				key = TREES[1 + sprite % 3] if sprite < 8 else TREES[0]
				scale = Vector3(mark.width, 1.0, mark.width) * k
				if sprite >= 16:
					scale *= Vector3(0.86, 0.46, 0.86)
				tint = Color.WHITE.lerp(Color("bbd8c5"), (sprite % 5) * 0.20)
			var p: Vector2 = tile.center + offset
			var basis := Basis(Vector3.UP, mark.yaw).scaled_local(scale)
			groups.get_or_add(key, []).append([Transform3D(basis, Vector3(p.x, 0, p.y)), tint])
	for key: String in _scenery:
		var instances: MultiMesh = _scenery[key]
		var items: Array = groups.get(key, [])
		if instances.instance_count < items.size():
			instances.instance_count = maxi(items.size(), instances.instance_count * 2)
		instances.visible_instance_count = items.size()
		for i in items.size():
			instances.set_instance_transform(i, items[i][0])
			instances.set_instance_color(i, items[i][1])


func _put(parent: Node3D, key: String, offset: Vector2, scale_factor := 1.0) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.mesh = _meshes[key]
	model.material_override = _paint
	model.position = Vector3(offset.x, 0, offset.y)
	model.scale = Vector3.ONE * scale_factor
	parent.add_child(model)
	return model


func _populate(holder: Node3D, tile: Dictionary, figures: Array) -> void:
	var terrain: String = tile.terrain
	var base := "plains"
	var occupied := not figures.is_empty()
	var back := Vector2(0, -0.28 if occupied else 0.0)
	match tile.nodeType:
		"manor_seat", "fortress", "city":
			base = "manor"
			_put(holder, "manor", back)
		"village", "port":
			base = "village"
			_put(holder, "village", back)
		"farmland":
			base = "farm"
			_put(holder, "mill", back)
		_:
			if terrain in ["mountain", "hills"]:
				base = "mountain"
			elif terrain == "farmland":
				base = "farm"
				_put(holder, "mill", back)
			elif terrain == "ocean":
				base = "bank"
			elif terrain == "forest":
				base = "forest"
	# 复用灰杉双人间距和环形队列。
	var shown := figures.size()
	for i in shown:
		var slot := Vector2(0, 0.5)
		if shown == 2:
			slot.x = (i - 0.5) * 0.60
		elif shown >= 3:
			slot = Vector2.from_angle(-PI / 2.0 + TAU * i / shown) * 0.43
		var fig := _put(holder, figures[i], slot)
		_put(fig, "terrain_" + base, Vector2.ZERO)
		var shadow := Sprite3D.new()
		shadow.texture = _contact
		shadow.pixel_size = 0.73 / 128.0
		shadow.position.y = 0.0001
		shadow.rotation.x = -PI / 2.0
		shadow.shaded = false
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fig.add_child(shadow)


func _reveal_edge(win: Vector2, pivot_px: Vector2, progress: float) -> Vector2:
	var rx: float = maxf(absf(pivot_px.x), absf(win.x - pivot_px.x))
	var ry: float = maxf(absf(pivot_px.y), absf(win.y - pivot_px.y)) / REVEAL_FLATTEN
	var soft: float = maxf(1.0, minf(win.x, win.y) * 0.09)
	return Vector2(progress * (sqrt(rx * rx + ry * ry) + soft + 1.0), soft)


func _apply_shader_params(mat: ShaderMaterial, win: Vector2, pivot_px: Vector2, edge: Vector2, vis_blend: float, strength: float) -> void:
	mat.set_shader_parameter("stage_size", win)
	mat.set_shader_parameter("pivot_px", pivot_px)
	mat.set_shader_parameter("outer_radius", edge.x)
	mat.set_shader_parameter("edge_soft", edge.y)
	mat.set_shader_parameter("vis_blend", vis_blend)
	mat.set_shader_parameter("mist_strength", strength)
	mat.set_shader_parameter("vapor_ready", 1.0 if _mist_tex != null else 0.0)
	mat.set_shader_parameter("vapor", _mist_tex)


func _build_mist_layer() -> void:
	var mist_shader: Shader = Shader.new()
	mist_shader.code = CLOUD_SHADER
	_mist_mat = ShaderMaterial.new()
	_mist_mat.shader = mist_shader
	_mist_layer = ColorRect.new()
	_mist_layer.name = "MistLayer"
	_mist_layer.color = Color(1.0, 1.0, 1.0, 0.0)
	_mist_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mist_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_mist_layer.material = _mist_mat
	_mist_layer.visible = false
	add_child(_mist_layer)
	_mist_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_3d() -> void:
	viewport_3d = SubViewport.new()
	viewport_3d.name = "ReliefViewport"
	viewport_3d.transparent_bg = true
	viewport_3d.own_world_3d = true
	viewport_3d.size = Vector2i(1, 1)
	viewport_3d.msaa_3d = Viewport.MSAA_4X
	viewport_3d.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport_3d)

	camera = Camera3D.new()
	camera.name = "StageCamera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 0.1
	camera.far = 80.0
	camera.current = true
	viewport_3d.add_child(camera)

	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.82, 0.89, 1.0)
	env.ambient_light_energy = 0.78
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.name = "ReliefEnvironment"
	world_env.environment = env
	viewport_3d.add_child(world_env)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "WarmSun"
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.light_energy = 0.72
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 48.0
	sun.rotation_degrees = Vector3(-52.0, -45.0, 0.0)
	viewport_3d.add_child(sun)

	var reveal_shader: Shader = Shader.new()
	reveal_shader.code = REVEAL_SHADER
	_reveal_mat = ShaderMaterial.new()
	_reveal_mat.shader = reveal_shader

	_screen = TextureRect.new()
	_screen.name = "ReliefView"
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.stretch_mode = TextureRect.STRETCH_SCALE
	_screen.modulate = Color.WHITE
	_screen.material = _reveal_mat
	_screen.visible = true
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.texture = viewport_3d.get_texture()
