extends SubViewport
## 灰杉河谷的透明沙盘，叠在战役地表与军令、迷雾、标记之间。
## 外层只合成揭幕与云，内层正交相机渲染真实视野里的微缩模型。
const Layout = preload("res://scripts/map/relief_layout.gd")
const NavalMiniatures = preload("res://scripts/map/naval_miniatures.gd")
const PIGMENT = preload("res://scripts/map/gilded_pigment.gdshader")
const CAM_DISTANCE: float = 20.0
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
	// 从剪影与色块边界提取深褐色笔痕。接地阴影只做薄染。
	vec2 dx = vec2(TEXTURE_PIXEL_SIZE.x, 0.0);
	vec2 dy = vec2(0.0, TEXTURE_PIXEL_SIZE.y);
	vec4 a = texture(TEXTURE, UV + dx);
	vec4 b = texture(TEXTURE, UV - dx);
	vec4 c = texture(TEXTURE, UV + dy);
	vec4 d = texture(TEXTURE, UV - dy);
	float lo = min(min(a.a, b.a), min(c.a, d.a));
	float hi = max(max(a.a, b.a), max(c.a, d.a));
	float rim = smoothstep(0.18, 0.94, hi - lo) * smoothstep(0.38, 0.96, hi);
	float contrast = max(length(a.rgb - b.rgb), length(c.rgb - d.rgb));
	float stroke = max(0.86 * rim, 0.64 * smoothstep(0.19, 0.70, contrast) * tex.a);
	vec3 ink = mix(tex.rgb, vec3(0.205, 0.112, 0.070), stroke);
	COLOR = vec4(ink, max(tex.a, rim * 0.59) * mask);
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
var _paint := ShaderMaterial.new()
var _wash := StandardMaterial3D.new()


func _ready() -> void:
	transparent_bg = true
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_mist_tex = load("res://assets/greyfir/mist.png")
	_paint.shader = PIGMENT
	_wash.albedo_texture = load("res://assets/greyfir/contact.png")
	_wash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wash.albedo_color = Color(1.0, 0.82, 0.55, 0.41)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	_meshes["shadow"] = plane
	# 惰性加载，未进入战役近景时不实例化模型库。
	for path: String in ["res://assets/greyfir/gilded.glb", "res://assets/greyfir/retinues.glb",
			"res://assets/greyfir/pirates.glb", "res://assets/greyfir/provinces.glb", "res://assets/greyfir/envoys.glb"]:
		var scene := (load(path) as PackedScene).instantiate()
		for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[str(node.name)] = node.mesh
		scene.free()
	_meshes.merge(NavalMiniatures.meshes())
	_build_3d()
	_build_mist_layer()


func render(canvas, lens, transform: Transform2D, revision: int, radius: float) -> void:
	var win: Vector2 = canvas.size
	var view := [win, transform, lens.blend, lens.pivot, lens.cloud_alpha, revision,
			canvas.current_season, canvas.active_legion_ids.keys(), canvas.active_scout_id, canvas.active_fleet_id]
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
	var edge: Vector2 = lens.reveal_edge(win)
	var strength: float = sin(PI * lens.blend) * lens.cloud_alpha
	_apply_shader_params(_reveal_mat, win, lens.pivot, edge, lens.blend, strength)
	_apply_shader_params(_mist_mat, win, lens.pivot, edge, lens.blend, strength)
	_mist_layer.visible = strength > 0.0 and lens.blend < 1.0
	_paint.set_shader_parameter("season", ["spring", "summer", "autumn", "winter"].find(canvas.current_season))
	_sync_tiles(canvas, (transform.affine_inverse() * Rect2(Vector2.ZERO, win)).grow(radius * 2.5), radius)
	# 旗面、麦穗、风车由顶点着色器驱动。切回舆图后不再采样两级视口。
	viewport_3d.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE


func _sync_tiles(canvas, bounds: Rect2, radius: float) -> void:
	# 只查实时视野。缓存独立签名，避免在切换阵营、换季或建筑投产后沿用旧模型。
	var kept := {}
	var changed := false
	for id: String in canvas.vision_visible:
		var tile: Dictionary = canvas.hex_by_id[id]
		var pos: Vector2 = canvas.hex_to_world(tile.q, tile.r)
		if not bounds.has_point(pos):
			continue
		var figures := Layout.figures_at(canvas, tile)
		var decor: Dictionary = canvas.art.landscape.tiles.get(id, {})
		var farm: Dictionary = canvas.art.landscape.farm_at(id)
		var key := [tile.terrain, tile.nodeType, figures, decor.get("key", []), farm, tile.has("pirateLair"),
				canvas.art.highways.terrain_offsets.get(id),
				canvas.district_models.get(id, []), canvas.district_levels.get(id, []),
				tile.ownerId, Layout.race_of(canvas, str(tile.ownerId)), Layout.outpost_owner(tile),
				tile.get("deposit"), canvas.map_seed,
				canvas.colony_marks.get(id), canvas.scouts_by_hex.has(id), canvas.active_scout_id,
				canvas.current_season]
		if _tiles.has(id) and _tiles[id].key == key:
			kept[id] = _tiles[id]
		else:
			var parts := Layout.new().compose(canvas, tile, pos / radius, figures, farm, decor)
			kept[id] = {"key": key, "parts": parts}
			changed = true
	if changed or kept.size() != _tiles.size():
		_tiles = kept
		_sync_scenery()


func _batch(key: String) -> MultiMesh:
	if _scenery.has(key):
		return _scenery[key]
	var group := MultiMeshInstance3D.new()
	group.name = key
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = true
	instances.use_custom_data = true
	instances.mesh = _meshes[key]
	group.multimesh = instances
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.material_override = _wash if key == "shadow" else _paint
	viewport_3d.add_child(group)
	_scenery[key] = instances
	return instances


func _sync_scenery() -> void:
	var groups := {}
	for record: Dictionary in _tiles.values():
		for item: Array in record.parts:
			groups.get_or_add(item[0], []).append(item)
	for key: String in _scenery:
		if not groups.has(key):
			_scenery[key].visible_instance_count = 0
	for key: String in groups:
		var items: Array = groups[key]
		var instances := _batch(key)
		if instances.instance_count < items.size():
			instances.instance_count = maxi(items.size(), instances.instance_count * 2)
			# 兼容渲染器会将实例色与顶点色相乘，染色信息另存于 custom_data。
			for i in instances.instance_count:
				instances.set_instance_color(i, Color.WHITE)
		instances.visible_instance_count = items.size()
		for i in items.size():
			instances.set_instance_transform(i, items[i][1])
			instances.set_instance_custom_data(i, items[i][2])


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
