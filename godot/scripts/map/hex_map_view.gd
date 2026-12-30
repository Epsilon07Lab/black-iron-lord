class_name HexMapView
extends Control

# ============================================================================
# 《黑铁领主》战役舆图与微缩沙盘
# - Pointy-top 六边形网格自定义 _draw() 渲染
# - 左键点选格子、右键/中键拖拽平移、滚轮连续缩放、复位至本国庄园
# - 侧边地块详情栏：开辟领地区块 / 跳转领地建设 / 军团行军攻城
# ============================================================================

signal hex_selected(hex_id: String)
signal empty_map_clicked
signal selection_changed(legion_id: String, fleet_id: String)
signal force_slot_requested(slot: int)
signal world_history_requested
signal action_requested(action: Dictionary)
signal country_inspect_requested(faction_id: String)
signal jump_to_district(district_id: String)
signal jump_to_military()
signal open_market(partner: String)
signal map_layer_changed(layer: String)
signal notice_requested(message: String)

enum ContextAction { FABRICATE_CLAIM, INSPECT_COUNTRY }

const HEX_SIZE := 32.0
const SQRT3 := 1.7320508075688772

const SUPPLY_OVERLAY = preload("res://scripts/map/supply_overlay.gd")
const Navy = preload("res://scripts/engine/navy.gd")
const Ops = preload("res://scripts/engine/naval_ops.gd")
const Sea = preload("res://scripts/engine/sea_control.gd")
const NavalControls = preload("res://scripts/map/naval_controls.gd")
const NavalMarkers = preload("res://scripts/map/naval_markers.gd")
const SeaBook = preload("res://scripts/map/sea_chart_book.gd")
const TILE_HOVER_HELP = preload("res://scripts/map/tile_hover_help.gd")
const UNIT_REFERENCE = preload("res://scripts/map/unit_reference.gd")
const HOVER_PROGRESS_RING = preload("res://scripts/map/hover_progress_ring.gd")
const TILE_HOVER_DETAIL_DELAY := 1.50
# 近景取景按地图净宽约 5.55 个六边形适配，不受双侧栏或显示缩放影响。
const CLOSE_WIDTH_HEXES := 5.55
const CLOSE_MIN_HEIGHT_HEXES := 2.3
const TERRAIN_COLORS: Dictionary = {
	"ocean": Color("#19364c"),
	"plains": Color("#4a5f4b"),
	"farmland": Color("#666439"),
	"forest": Color("#2d5545"),
	"hills": Color("#665747"),
	"basin": Color("#3e6055"),
	"mountain": Color("#555967"),
	"tundra": Color("#647883"),
	"swamp": Color("#365357"),
	"desert": Color("#765a3e"),
	"urban": Color("#67504e"),
}
const SUPPLY_ZONES: Dictionary = {
	"domestic": {"name": "本土", "color": Color("#56a983"), "mult": GameConstants.UPKEEP_SUPPLY_DOMESTIC_MULT},
	"frontier": {"name": "前沿", "color": Color("#bd9760"), "mult": GameConstants.UPKEEP_SUPPLY_FRONTIER_MULT},
	"foreign": {"name": "境外", "color": Color("#ba697c"), "mult": GameConstants.UPKEEP_SUPPLY_FOREIGN_MULT},
}

# 地图图层：政治为默认视图，其余为专题着色。顺序即下拉菜单顺序。
const MAP_LAYERS: Array = [
	["political", "政治", "势力疆域与国界"],
	["terrain", "地形", "只看地形，隐去势力色块，保留国界线"],
	["control", "控制力", "我方各地控制力：越低产出越少、越易生乱"],
	["race", "种族", "各地统治者的种族分布"],
	["resource", "资源", "按产出类别标出资源节点"],
	["diplomacy", "外交", "各国对我方的关系；金纹为我方宣称，虚线为筹备中，红纹为敌方索要的我方领土"],
	["supply", "补给", "当前可见地块的驻军维护费变化，迷雾内不显示实时补给。基准花 10 时，本土花 8，前沿花 10，境外和海上花 14；不表示可通行。"],
]
const RACE_LAYER_COLORS: Dictionary = {
	"human": Color("#d2b06a"), "elf": Color("#4fae78"), "giant": Color("#7aa0c0"),
	"undead": Color("#8f86a8"), "vampire": Color("#b2405e"), "goblin": Color("#c98a3a"),
}
const RACE_FALLBACK_LABELS: Dictionary = {"vampire": "血族", "goblin": "地精"}
const RELATION_LAYER_COLORS: Dictionary = {
	"vassal": Color("#9a74d0"), "allied": Color("#4f8fd0"), "friendly": Color("#5fae7a"),
	"neutral": Color("#8a9096"), "tense": Color("#d0a040"), "hostile": Color("#c94f3c"),
}
const RESOURCE_LAYER_GROUPS: Array = [
	["粮食", Color("#c9ad45")], ["木石铁", Color("#6f9bb8")], ["金银魔晶", Color("#b874c8")], ["据点", Color("#d0704f")],
]
# 节点类型 → RESOURCE_LAYER_GROUPS 下标
const RESOURCE_GROUP_OF: Dictionary = {
	"farmland": 0, "village": 0, "spice_estate": 0,
	"forest_grove": 1, "stone_quarry": 1, "iron_mine": 1,
	"gold_mine": 2, "silver_mine": 2, "mana_crystal": 2,
	"manor_seat": 3, "city": 3, "port": 3, "fortress": 3, "ancient_ruin": 3,
}
const LAYER_DIM := Color(0.13, 0.15, 0.17, 0.55)
const CONTROL_LOW := Color("#c94f3c")
const CONTROL_MID := Color("#d0a040")
const CONTROL_HIGH := Color("#5fae7a")

const ATLAS_DETAIL_ZOOM := 0.62
# 描边按世界坐标分块存放，绘制时只取镜头内的块。
const STROKE_CHUNK := HEX_SIZE * 8.0
const ALL_NODE_LABELS_ZOOM := 0.73
const PLACE_NAME_ZOOM := 1.1
const LANDMARK_TYPES := ["manor_seat", "fortress", "city", "port"]
const HEX_CORNERS := [
	Vector2(SQRT3 * 0.5, -0.5), Vector2(SQRT3 * 0.5, 0.5), Vector2(0.0, 1.0),
	Vector2(-SQRT3 * 0.5, 0.5), Vector2(-SQRT3 * 0.5, -0.5), Vector2(0.0, -1.0),
]
# HexMapEngine.OFFSETS 顺序对应的多边形边。
const NEIGHBOR_EDGE := [4, 5, 3, 0, 2, 1]

const NODE_SHORT_TAG: Dictionary = {
	"none": "",
	"manor_seat": "庄园",
	"village": "村庄",
	"farmland": "良田",
	"forest_grove": "密林",
	"iron_mine": "铁矿",
	"stone_quarry": "采石",
	"gold_mine": "金矿",
	"silver_mine": "银矿",
	"mana_crystal": "魔晶",
	"spice_estate": "香料",
	"ancient_ruin": "遗迹",
	"fortress": "要塞",
	"port": "港口",
	"city": "城镇",
}


class TriBatch2D:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var has_uv := false

	func add_tri(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color, ua: Vector2 = Vector2.ZERO, ub: Vector2 = Vector2.ZERO, uc: Vector2 = Vector2.ZERO) -> void:
		var base := pts.size()
		pts.append(a)
		pts.append(b)
		pts.append(c)
		cols.append(ca)
		cols.append(cb)
		cols.append(cc)
		if has_uv:
			uvs.append(ua)
			uvs.append(ub)
			uvs.append(uc)
		idx.append(base)
		idx.append(base + 1)
		idx.append(base + 2)

	func add_tri_solid(a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
		add_tri(a, b, c, col, col, col)

	func add_poly(poly: PackedVector2Array, col: Color) -> void:
		if poly.size() < 3:
			return
		var tri := Geometry2D.triangulate_polygon(poly)
		if tri.is_empty():
			for i in range(1, poly.size() - 1):
				add_tri_solid(poly[0], poly[i], poly[i + 1], col)
			return
		var base := pts.size()
		for i in range(poly.size()):
			pts.append(poly[i])
			cols.append(col)
			if has_uv:
				uvs.append(Vector2.ZERO)
		for i in range(tri.size()):
			idx.append(base + tri[i])

	func add_quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
		add_tri_solid(a, b, c, col)
		add_tri_solid(a, c, d, col)

	func add_rect(rect: Rect2, col: Color) -> void:
		add_quad(rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y), col)

	func add_circle(center: Vector2, radius: float, col: Color, segments: int = 16) -> void:
		var prev := center + Vector2(radius, 0.0)
		for i in range(1, segments + 1):
			var cur := center + Vector2.from_angle(TAU * float(i) / float(segments)) * radius
			add_tri_solid(center, prev, cur, col)
			prev = cur

	# 专题图保留格心的图例色，靠近格边才渐变到三个相邻格共享的顶点色。
	func add_hex_fan(center: Vector2, ring: PackedVector2Array, center_col: Color, ring_cols: PackedColorArray) -> void:
		var base := pts.size()
		pts.append(center)
		cols.append(center_col)
		for i in 6:
			pts.append(center.lerp(ring[i], 0.54))
			cols.append(center_col)
			pts.append(ring[i])
			cols.append(ring_cols[i])
			var a := base + 1 + i * 2
			var b := base + 1 + ((i + 1) % 6) * 2
			idx.append_array(PackedInt32Array([base, a, b, a, a + 1, b, b, a + 1, b + 1]))

	func add_textured_fan(center: Vector2, ring: PackedVector2Array, ring_uvs: PackedVector2Array, center_uv: Vector2, tint: Color) -> void:
		var base := pts.size()
		pts.append(center)
		cols.append(tint)
		uvs.append(center_uv)
		for i in range(6):
			pts.append(ring[i])
			cols.append(tint)
			uvs.append(ring_uvs[i])
		for i in range(6):
			idx.append(base)
			idx.append(base + 1 + i)
			idx.append(base + 1 + (i + 1) % 6)


class StrokeBucket2D:
	var points := PackedVector2Array()
	var colors := PackedColorArray()


class StrokeBatch2D:
	# 样式按首次出现的顺序绘制，保证分块后叠放次序不变。
	var styles: Dictionary = {}
	var chunks: Dictionary = {}
	var _buckets: Dictionary = {}

	func begin_chunk(chunk: Vector2i) -> void:
		if not chunks.has(chunk):
			chunks[chunk] = {}
		_buckets = chunks[chunk]

	func add(style: String, a: Vector2, b: Vector2, col: Color) -> void:
		var bkt: Variant = _buckets.get(style, null)
		if bkt == null:
			bkt = StrokeBucket2D.new()
			_buckets[style] = bkt
			styles[style] = true
		var bucket: StrokeBucket2D = bkt
		bucket.points.append(a)
		bucket.points.append(b)
		bucket.colors.append(col)

	func add_polyline(style: String, pts: PackedVector2Array, col: Color) -> void:
		for i in range(pts.size() - 1):
			add(style, pts[i], pts[i + 1], col)

	func add_closed(style: String, pts: PackedVector2Array, col: Color) -> void:
		var n := pts.size()
		for i in range(n):
			add(style, pts[i], pts[(i + 1) % n], col)

	func add_arc(style: String, center: Vector2, radius: float, a0: float, a1: float, steps: int, col: Color) -> void:
		var prev := center + Vector2.from_angle(a0) * radius
		for i in range(1, steps):
			var t := float(i) / float(maxi(1, steps - 1))
			var cur := center + Vector2.from_angle(lerpf(a0, a1, t)) * radius
			add(style, prev, cur, col)
			prev = cur


class HexCanvas extends Control:
	const MAC_TRACKPAD = preload("res://scripts/platform/macos/trackpad.gd")

	signal hex_clicked(hex_id: String)
	signal hex_left_clicked(hex_id: String, shift_pressed: bool)
	signal vessel_clicked(hex_id: String, shift_pressed: bool, vessel_id: String)
	signal hex_right_clicked(hex_id: String, viewport_position: Vector2, shift_pressed: bool)
	signal hex_hover_changed(hex_id: String)
	signal view_moved

	# 远景与近景各存一套合批，缩放跨档时切换，首次用到才建立。
	var _batch_tiers: Dictionary = {}
	var _batch_signature: int = 0
	var _batch_signature_valid := false

	var world_hexes: Array = []
	var world_board_radius := 0
	var hex_by_id: Dictionary = {}
	var faction_by_id: Dictionary = {}
	var legions_by_hex: Dictionary = {}
	var player_legions_by_hex: Dictionary = {}
	var fleets_by_hex: Dictionary = {}
	var boats_by_hex: Dictionary = {}
	var merchants_by_hex := {}
	var sea_sites := {}
	var trade_preview := {}
	var active_fleet_id := ""
	var naval_badges := {}
	var draft_danger: Array = []
	var sea_targets := {}
	var district_models := {}
	var district_levels := {}
	var player_race := "human"
	var colony_marks := {}
	var colonist_steps := {}
	var scouts_by_hex: Dictionary = {}
	var active_legion_ids: Dictionary = {}
	var active_scout_id: String = ""
	var reachable_move_ids: Dictionary = {}
	var reachable_attack_ids: Dictionary = {}
	var scout_reachable_ids: Dictionary = {}
	var vision_visible: Dictionary = {}
	var raid_target_ids: Dictionary = {}
	var raid_spawn_ids: Dictionary = {}
	var trade_port_hex_ids: Dictionary = {}
	var hub_ids: Dictionary = {}
	var draft_route: Array = []
	var draft_waypoints: Array = []
	# 月末位置 [{hexId, text}]，规划时只标草案。
	var draft_marks: Array = []
	var trade_block := ""
	var planned_routes: Array = []
	var hover_routes: Array = []
	var hover_badge_text: String = ""
	var hover_badge_color: Color = Color("#e8c882")
	var selected_hex_id: String = ""
	var hovered_hex_id: String = ""
	var current_season: String = "spring"

	var _tex_terrain: Texture2D = null
	var _tex_parchment: Texture2D = null
	const WAR_FOG = preload("res://scripts/map/war_fog.gd")
	var fog: WAR_FOG
	var _fog_active := false
	var _tex_ocean: Texture2D = null
	var _atlas_coast_edges: Dictionary = {}
	var _tile_surface_colors: Dictionary = {}
	var _coast_signature: int = 0
	var _coast_signature_valid := false
	var _surface_world_signature: int = 0
	var _surface_world_signature_valid := false
	var supply_zones: Dictionary = {}
	# 专题图层：layer_colors 的 alpha 表示向专题色混合的比例；claim_marks 标出宣称与被索要地块。
	var layer_mode: String = "political"
	var layer_colors: Dictionary = {}
	var claim_marks: Dictionary = {}

	var camera_center: Vector2 = Vector2.ZERO
	const RELIEF_STAGE = preload("res://scripts/map/relief_stage.gd")
	var lens = preload("res://scripts/map/relief_lens.gd").new()
	var relief: RELIEF_STAGE
	const GREYFIR_ATLAS = preload("res://scripts/map/greyfir_atlas.gd")
	var art: GREYFIR_ATLAS
	const COUNTRYSIDE := preload("res://assets/illuminated/countryside.png")
	const COMPANY = preload("res://scripts/map/illuminated_company.gd")
	var company: COMPANY
	var map_seed := 0
	var grid_on := false
	var revision := 0
	var _army_badges := {}
	var pan_offset: Vector2 = Vector2.ZERO
	var zoom_level: float = 1.0
	var focus_insets := Vector4.ZERO
	var _world_bounds := Rect2()
	var _world_zoom := 0.0

	func focus_rect() -> Rect2:
		var lo := Vector2(minf(focus_insets.x, size.x * 0.4), minf(focus_insets.y, size.y * 0.4))
		var hi := Vector2(minf(focus_insets.z, size.x * 0.4), minf(focus_insets.w, size.y * 0.4))
		return Rect2(lo, (size - lo - hi).max(Vector2.ONE))

	func set_focus_insets(next: Vector4) -> void:
		if focus_insets == next:
			return
		focus_insets = next
		_resize_camera()

	var _dragging: bool = false
	var _drag_button: int = 0
	var _drag_start_pos: Vector2 = Vector2.ZERO
	var _drag_last_pos: Vector2 = Vector2.ZERO
	var _drag_moved: bool = false
	# 窗口变化时跟随初始近景或全景，保留玩家手动调整的中间视角。
	var _user_moved: bool = false
	var close_width_hexes := CLOSE_WIDTH_HEXES
	const PAN_KEYS := {
		KEY_W: Vector2.UP, KEY_UP: Vector2.UP, KEY_S: Vector2.DOWN, KEY_DOWN: Vector2.DOWN,
		KEY_A: Vector2.LEFT, KEY_LEFT: Vector2.LEFT, KEY_D: Vector2.RIGHT, KEY_RIGHT: Vector2.RIGHT,
	}
	const ZOOM_SECONDS := 0.16
	var _held := {}
	var _velocity := Vector2.ZERO
	var _zoom_time := 0.0
	var _zoom_start := 0.0
	var _zoom_goal := 0.0
	var _zoom_anchor := Vector2.ZERO

	func _init() -> void:
		clip_contents = true
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_exited.connect(clear_hover)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(280, 240)
		_tex_terrain = _safe_load_tex("res://assets/textures/terrain_grain.png")
		_tex_parchment = _safe_load_tex("res://assets/textures/parchment_grain.png")
		_tex_ocean = _safe_load_tex("res://assets/textures/ocean_waves.png")

	static func _safe_load_tex(path: String) -> Texture2D:
		if ResourceLoader.exists(path):
			return ResourceLoader.load(path) as Texture2D
		return null

	static func _hex_hash(q: int, r: int, salt: int = 0) -> int:
		var h: int = (q * 374761393 + r * 668265263 + salt * 1442695041) & 0x7FFFFFFF
		h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
		return (h ^ (h >> 16)) & 0x7FFFFFFF

	static func _hex_rand01(q: int, r: int, salt: int = 0) -> float:
		return float(_hex_hash(q, r, salt) & 0xFFFF) / 65535.0

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_resize_camera()
		elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
			stop_motion()

	static func hex_to_world(q: int, r: int) -> Vector2:
		var x := HEX_SIZE * SQRT3 * (float(q) + float(r) * 0.5)
		var y := HEX_SIZE * 1.5 * float(r)
		return Vector2(x, y)

	static func build_hex_polygon(center: Vector2, radius: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		pts.resize(6)
		for i in range(6):
			pts[i] = center + HEX_CORNERS[i] * radius
		return pts

	func _projection() -> Transform2D:
		var scale_xy := Vector2(zoom_level, zoom_level * lens.vertical_scale())
		var origin := focus_rect().get_center() + pan_offset - camera_center * scale_xy
		return Transform2D(0.0, scale_xy, 0.0, origin)

	func world_to_screen(world_pt: Vector2) -> Vector2:
		return _projection() * world_pt

	func screen_to_world(screen_pt: Vector2) -> Vector2:
		return _projection().affine_inverse() * screen_pt

	func _screen_hex(center: Vector2, radius: float) -> PackedVector2Array:
		var pts := build_hex_polygon(center, radius)
		if lens.blend > 0.0:
			var sy: float = lens.vertical_scale()
			for i in 6:
				pts[i].y = center.y + (pts[i].y - center.y) * sy
		return pts

	func _reference_zoom() -> float:
		# 复用开局近景和原有最大倍率，初始仍为舆图。
		return _close_zoom(focus_rect().size) * 1.65 / lens.RELIEF_ZOOM

	func _ensure_stage() -> void:
		if relief == null and art != null and lens.near_mode and not lens.flat_only:
			relief = RELIEF_STAGE.new()
			add_child(relief)

	func stop_motion() -> void:
		_held.clear()
		_velocity = Vector2.ZERO
		_zoom_time = 0.0

	func set_pan_key(code: Key, pressed: bool) -> void:
		if pressed:
			if _held.is_empty():
				# 同帧松开也保留一小段惯性。连续点按可叠加，速度不超过持续按住。
				_velocity = (_velocity + PAN_KEYS[code] * 0.44).limit_length()
			_held[code] = PAN_KEYS[code]
		else:
			_held.erase(code)

	func _pan_keyboard(dt: float) -> void:
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit or _dragging:
			stop_motion()
			return
		var dir := Vector2.ZERO
		for v: Vector2 in _held.values(): dir += v
		dir = dir.clamp(Vector2(-1, -1), Vector2.ONE).normalized()
		var previous := _velocity
		_velocity = dir + (previous - dir) * exp(-dt * 15.0)
		if _velocity.length_squared() < 0.0001: _velocity = Vector2.ZERO
		if is_equal_approx(zoom_level, _world_zoom): return
		var centre := focus_rect().get_center()
		var distance := (dir * dt + (previous - _velocity) / 15.0) * maxf(500.0, focus_rect().size.y * 0.92)
		var point := screen_to_world(centre + distance).clamp(_world_bounds.position, _world_bounds.end)
		# 世界的四角没有格子，限制镜头中心在六边形外沿附近。
		if world_board_radius > 0:
			var r := point.y / (HEX_SIZE * 1.5)
			var q := point.x / (HEX_SIZE * SQRT3) - r * 0.5
			var radius := maxf(absf(q), maxf(absf(r), absf(q + r)))
			if radius > world_board_radius + 0.5: point *= (world_board_radius + 0.5) / radius
		clear_hover()
		pan_offset += centre - world_to_screen(point)
		_user_moved = true
		view_moved.emit()
		queue_redraw()

	func _process(delta: float) -> void:
		if not is_visible_in_tree(): return
		if _zoom_time > 0.0:
			_zoom_time = maxf(0.0, _zoom_time - delta)
			var t := _zoom_time / ZOOM_SECONDS
			_zoom_to(lerpf(_zoom_start, _zoom_goal, 1.0 - t * t * t), _zoom_anchor)
		if not _held.is_empty() or not _velocity.is_zero_approx():
			_pan_keyboard(minf(delta, 0.075))
		if art == null or lens.settled():
			return
		var old_blend: float = lens.blend
		var old_cloud: float = lens.cloud_alpha
		var point := screen_to_world(lens.pivot)
		zoom_level = lens.tick(delta, zoom_level)
		if old_blend != lens.blend:
			pan_offset += lens.pivot - world_to_screen(point)
			if is_equal_approx(zoom_level, _world_zoom):
				_center_world()
			view_moved.emit()
			queue_redraw()
		elif old_cloud != lens.cloud_alpha:
			queue_redraw()

	func set_view_mode(mode: String) -> void:
		stop_motion()
		clear_hover()
		match mode:
			"grid":
				grid_on = not grid_on
				invalidate_batches()
				queue_redraw()
			"flat":
				lens.flat_only = not lens.flat_only
				_ensure_stage()
				_process(0.0)
			"cloud":
				lens.cloud_enabled = not lens.cloud_enabled
				_process(0.0)
			"overview", "relief":
				if mode == "relief":
					lens.flat_only = false
				var target: float = _reference_zoom() * (lens.RELIEF_ZOOM if mode == "relief" else 1.0)
				_zoom_to(target, focus_rect().get_center())

	func reset_camera(home: Dictionary) -> void:
		stop_motion()
		if home.is_empty():
			return
		camera_center = hex_to_world(int(home.q), int(home.r))
		pan_offset = Vector2.ZERO
		_user_moved = false
		lens.reset()
		# 从实际地块计算边界，兼容没有 worldRadius 的旧棋盘。
		_world_bounds = Rect2(camera_center, Vector2.ZERO)
		for h: Dictionary in world_hexes:
			_world_bounds = _world_bounds.expand(hex_to_world(int(h.q), int(h.r)))
		_world_bounds = _world_bounds.grow(HEX_SIZE * 1.6)
		_resize_camera()

	func _resize_camera() -> void:
		if not _world_bounds.has_area():
			return
		var usable := focus_rect().size
		var was_overview := is_equal_approx(zoom_level, _world_zoom)
		var fit := usable / _world_bounds.size
		_world_zoom = minf(fit.x, fit.y)
		if not _user_moved:
			zoom_level = _close_zoom(usable)
		elif was_overview or zoom_level < _world_zoom:
			_center_world()
		queue_redraw()

	func _center_world() -> void:
		lens.reset()
		camera_center = _world_bounds.get_center()
		pan_offset = Vector2.ZERO
		zoom_level = _world_zoom

	func show_world() -> void:
		stop_motion()
		_user_moved = true
		_center_world()
		view_moved.emit()
		queue_redraw()

	func capture_view() -> Dictionary:
		return {"near": lens.near_mode, "center": camera_center, "pan": pan_offset, "zoom": zoom_level, "moved": _user_moved, "overview": is_equal_approx(zoom_level, _world_zoom)}

	func restore_view(view: Dictionary) -> void:
		stop_motion()
		lens.reset(view.get("near", false))
		_ensure_stage()
		camera_center = view.center
		pan_offset = view.pan
		zoom_level = maxf(float(view.zoom), _world_zoom)
		_user_moved = view.moved
		# 期间窗口可能变化，全景重新贴合当前大小。
		if view.overview:
			_center_world()
		queue_redraw()

	# 取景框住一片疆域，四周留两格多余地；不会比开局近景更近。
	func frame_hexes(targets: Array) -> void:
		stop_motion()
		if targets.is_empty():
			return
		var bounds := Rect2(hex_to_world(int(targets[0].q), int(targets[0].r)), Vector2.ZERO)
		for h: Dictionary in targets:
			bounds = bounds.expand(hex_to_world(int(h.q), int(h.r)))
		bounds = bounds.grow(HEX_SIZE * 4.0)
		var usable := focus_rect().size
		var fit := usable / bounds.size
		lens.reset()
		camera_center = bounds.get_center()
		pan_offset = Vector2.ZERO
		zoom_level = clampf(minf(fit.x, fit.y), _world_zoom, maxf(_world_zoom, _close_zoom(usable)))
		_user_moved = true
		view_moved.emit()
		queue_redraw()

	func _close_zoom(usable: Vector2) -> float:
		var edge_radius := HEX_SIZE - 1.0
		var width_zoom := usable.x / (SQRT3 * edge_radius * close_width_hexes)
		# 超宽或矮窗仍至少留出两格多的垂直空间，不只看见一条地带。
		var height_zoom := usable.y / (2.0 * edge_radius * CLOSE_MIN_HEIGHT_HEXES)
		return clampf(minf(width_zoom, height_zoom), 0.25, 16.0)

	# 只对离散输入缓动。连续滚轮以尚未抵达的目标累乘，手势及程序化取景直接跟手。
	func glide_zoom(factor: float, pivot_screen := Vector2(-1, -1)) -> void:
		_zoom_anchor = pivot_screen if pivot_screen.x >= 0.0 else focus_rect().get_center()
		var base: float = _zoom_goal if _zoom_time > 0.0 else lens.zoom_base(zoom_level, factor < 1.0)
		_zoom_start = zoom_level
		_zoom_goal = clampf(base * factor, _world_zoom, _max_zoom())
		_zoom_time = ZOOM_SECONDS

	func _max_zoom() -> float:
		return maxf(4.5, maxf(zoom_level, _close_zoom(focus_rect().size) * 1.65))

	func adjust_zoom(factor: float, pivot_screen: Vector2 = Vector2(-1, -1)) -> void:
		_zoom_time = 0.0
		var pivot := pivot_screen if pivot_screen.x >= 0.0 else focus_rect().get_center()
		_zoom_to(lens.zoom_base(zoom_level, factor < 1.0) * factor, pivot)

	func _zoom_to(requested: float, pivot: Vector2) -> void:
		var usable := focus_rect()
		var world_before := screen_to_world(pivot)
		var target := clampf(requested, _world_zoom, _max_zoom())
		var shrinking := target < zoom_level
		if art != null and target > _world_zoom:
			zoom_level = lens.aim(zoom_level, target, _reference_zoom(), pivot)
			_ensure_stage()
		else:
			zoom_level = target
		if zoom_level <= _world_zoom:
			_center_world()
		else:
			# 平时围绕鼠标缩放，接近全图时逐步收拢偏移，避免最后一步突然跳转。
			pan_offset += pivot - world_to_screen(world_before)
			if shrinking:
				var offset := world_to_screen(_world_bounds.get_center()) - usable.get_center()
				var limit := _world_bounds.size * (zoom_level - _world_zoom) * 0.5
				pan_offset += offset.clamp(-limit, limit) - offset
		_user_moved = true
		view_moved.emit()
		queue_redraw()

	func center_on_hex(hex: Dictionary) -> void:
		stop_motion()
		if hex.is_empty():
			return
		var world_pt := hex_to_world(int(hex.get("q", 0)), int(hex.get("r", 0)))
		lens.reset(lens.near_mode)
		camera_center = world_pt
		zoom_level = maxf(zoom_level, _close_zoom(focus_rect().size))
		pan_offset = Vector2.ZERO
		_user_moved = true
		view_moved.emit()
		queue_redraw()

	func _pick_hex_at(screen_pos: Vector2) -> String:
		for rect: Rect2 in naval_badges:
			if rect.has_point(screen_pos):
				return naval_badges[rect].hexId
		for rect: Rect2 in _army_badges:
			if rect.has_point(screen_pos):
				return _army_badges[rect]
		var world_pt := screen_to_world(screen_pos)
		# 尖顶六边形在同一行内紧密相接，只需检查上下两行各自最近的格子。
		var row := floori(world_pt.y / (HEX_SIZE * 1.5))
		for r in range(row, row + 2):
			var q := roundi(world_pt.x / (HEX_SIZE * SQRT3) - float(r) * 0.5)
			var hid := HexMapEngine.hex_id(q, r)
			if hex_by_id.has(hid) and Geometry2D.is_point_in_polygon(world_pt, build_hex_polygon(hex_to_world(q, r), HEX_SIZE)):
				return hid
		return ""

	func clear_hover() -> void:
		if hovered_hex_id.is_empty():
			return
		hovered_hex_id = ""
		hex_hover_changed.emit("")
		queue_redraw()

	# 仅在画布接收手势，避免滚动弹窗或侧栏时移动其下方的地图。
	func _mac_trackpad_input(event: InputEventGesture) -> void:
		if _dragging or not _world_bounds.has_area():
			return
		if event is InputEventMagnifyGesture:
			if event.factor != 1.0:
				clear_hover()
				adjust_zoom(event.factor, event.position)
		elif event is InputEventPanGesture:
			var shift := MAC_TRACKPAD.scroll_pixels(event.delta, get_window())
			if shift.is_zero_approx():
				return
			clear_hover()
			pan_offset -= shift
			_user_moved = true
			view_moved.emit()
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventGesture and OS.get_name() == "macOS":
			_mac_trackpad_input(event)
			accept_event()
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed:
				clear_hover()
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				glide_zoom(1.14, mb.position)
				accept_event()
				return
			if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				glide_zoom(1.0 / 1.14, mb.position)
				accept_event()
				return
			if mb.pressed: stop_motion()
			if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
				if mb.pressed:
					_dragging = true
					_drag_button = mb.button_index
					_drag_start_pos = mb.position
					_drag_last_pos = mb.position
					_drag_moved = false
				else:
					var is_right_click := mb.button_index == MOUSE_BUTTON_RIGHT and _dragging and _drag_button == MOUSE_BUTTON_RIGHT and not _drag_moved and mb.position.distance_to(_drag_start_pos) <= 6.0
					_dragging = false
					if _drag_moved:
						view_moved.emit()
					if is_right_click:
						var hit_r := _pick_hex_at(mb.position)
						if not hit_r.is_empty():
							hex_right_clicked.emit(hit_r, get_global_transform_with_canvas() * mb.position, mb.shift_pressed)
				accept_event()
				return
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_dragging = true
					_drag_button = MOUSE_BUTTON_LEFT
					_drag_start_pos = mb.position
					_drag_last_pos = mb.position
					_drag_moved = false
				else:
					var was_drag := _drag_moved
					_dragging = false
					if was_drag:
						view_moved.emit()
					else:
						var hit_id := _pick_hex_at(mb.position)
						if not hit_id.is_empty():
							hex_clicked.emit(hit_id)
						for rect: Rect2 in naval_badges:
							if rect.has_point(mb.position):
								vessel_clicked.emit(hit_id, mb.shift_pressed, naval_badges[rect].unitId)
								accept_event()
								return
						hex_left_clicked.emit(hit_id, mb.shift_pressed)
				accept_event()
				return
		elif event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			if _dragging:
				var delta := mm.position - _drag_last_pos
				_drag_last_pos = mm.position
				if mm.position.distance_to(_drag_start_pos) > 6.0:
					_drag_moved = true
					pan_offset += delta
					_user_moved = true
					queue_redraw()
				accept_event()
				return
			var next_hover := _pick_hex_at(mm.position) if focus_rect().has_point(mm.position) else ""
			if next_hover != hovered_hex_id:
				hovered_hex_id = next_hover
				hex_hover_changed.emit(next_hover)
				queue_redraw()

	func _draw() -> void:
		var painted := art != null and layer_mode in ["political", "terrain"] and not world_hexes.is_empty()
		# 军团与行旅跟随地图细节分级。全图和专题层保留紧凑标记，不再叠加旧棋座。
		var detailed := zoom_level >= ATLAS_DETAIL_ZOOM
		var show_miniatures := painted and detailed and not is_equal_approx(zoom_level, _world_zoom)
		if art != null:
			art.visible = painted
			# 看海沙盘中全图都已换成立体模型，不再提交一层全透明的平面山林。
			art.landscape.visible = lens.blend < 1.0 or _fog_active
			company.visible = show_miniatures and lens.blend < 1.0
		if not painted:
			var background := PackedColorArray([Color("#101d2a"), Color("#111c28"), Color("#0a1119"), Color("#0c1620")])
			draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)]), background)
		if world_hexes.is_empty():
			return

		var global_edge := _world_board_outline()
		if not painted and not global_edge.is_empty():
			draw_colored_polygon(global_edge, Color("#183042"))
		var font_reg := IronTheme.get_font(false)
		var font_bold := IronTheme.get_font(true)
		var z := zoom_level
		var r_outer := (HEX_SIZE - 1.0) * z
		var r_tint := (HEX_SIZE - 3.6) * z
		var r_dist := (HEX_SIZE - 6.6) * z

		_army_badges.clear()
		naval_badges.clear()
		var highlight_queue: Array = []
		var player_flag_queue: Array = []
		# 袭警标记画在迷雾之上
		var raid_marks: Array = []

		var xform := _projection()
		var cache := _ensure_batches()
		if art != null and (painted or lens.blend > 0.0):
			art.highways.sync(cache["road_net"], xform, HEX_SIZE, current_season)
			art.landscape.sync(self, xform, HEX_SIZE)
		if painted:
			art.sync(self, xform, HEX_SIZE)
			if company.visible:
				company.sync(self, xform, HEX_SIZE)
		_draw_tri(cache["fill"], xform)
		if detailed:
			if _tex_ocean != null:
				_draw_tri(cache["tex_ocean"], xform, _tex_ocean)
			if _tex_terrain != null:
				_draw_tri(cache["tex_terrain"], xform, _tex_terrain)
			if _tex_parchment != null:
				_draw_tri(cache["tex_parchment"], xform, _tex_parchment)
			_draw_tri(cache["detail"], xform)
			_draw_strokes(cache["stroke_detail"], xform)
		else:
			_draw_tri(cache["atlas"], xform)
			_draw_strokes(cache["stroke_atlas"], xform)
		_draw_tri(cache["snowcaps"], xform)
		_draw_strokes(cache["stroke_crease"], xform)
		_draw_tri(cache["tint"], xform)
		_draw_strokes(cache["stroke_tint"], xform)
		_draw_strokes(cache["stroke_hex_det"] if detailed else cache["stroke_hex_atlas"], xform)
		_draw_strokes(cache["stroke_common"], xform)
		if not painted:
			_draw_strokes(cache["stroke_roads"], xform)
		var in_relief: bool = relief != null and lens.blend > 0.0
		if in_relief:
			relief.render(self, lens, xform, revision, HEX_SIZE)
			draw_texture_rect(relief.get_texture(), Rect2(Vector2.ZERO, size), false)

		var moves: Dictionary = sea_targets.get("move", reachable_move_ids)
		var attacks: Dictionary = sea_targets.get("attack", reachable_attack_ids)
		for h_var in world_hexes:
			var hex: Dictionary = h_var
			var q := int(hex.get("q", 0))
			var r := int(hex.get("r", 0))
			var world_c := hex_to_world(q, r)
			var sc := xform * world_c
			if sc.x < -r_outer * 1.5 or sc.x > size.x + r_outer * 1.5 or sc.y < -r_outer * 1.5 or sc.y > size.y + r_outer * 1.5:
				continue

			var hid := str(hex.get("id", ""))
			var terrain := str(hex.get("terrain", "ocean"))
			var is_ocean := terrain == "ocean"
			var is_visible_now := vision_visible.has(hid)
			var is_explored := bool(hex.get("explored", false)) or is_visible_now
			var vis_state := "visible" if is_visible_now else ("fog" if is_explored else "unexplored")

			var poly := _screen_hex(sc, r_outer)
			if vis_state == "unexplored":
				var is_sel_u := hid == selected_hex_id
				var is_hov_u := hid == hovered_hex_id
				var is_mv_u := moves.has(hid)
				var is_atk_u := attacks.has(hid)
				var has_marker := is_sel_u or is_hov_u or is_mv_u or is_atk_u
				if has_marker:
					var u_loop := poly.duplicate()
					u_loop.append(poly[0])
					highlight_queue.append({"loop": u_loop, "selected": is_sel_u, "hovered": is_hov_u, "move": is_mv_u, "attack": is_atk_u, "unknown": is_sel_u or is_hov_u})
				continue

			var owner_id: Variant = hex.get("ownerId", null)
			var is_player := owner_id != null and str(owner_id) == "player"
			var is_raider_camp := owner_id != null and str(owner_id) == "raiders"
			var owner_fac: Dictionary = {}
			if owner_id != null and not is_player and not is_raider_camp and faction_by_id.has(str(owner_id)):
				owner_fac = faction_by_id[str(owner_id)]

			if claim_marks.has(hid):
				_draw_claim_mark(str(claim_marks[hid]), sc, r_tint, font_bold)

			# 已建领地区块内框
			if hex.get("districtId", null) != null and str(hex.get("districtId", "")) != "":
				var dist_poly := _screen_hex(sc, r_dist)
				var dist_loop := dist_poly.duplicate()
				dist_loop.append(dist_poly[0])
				draw_polyline(dist_loop, IronTheme.BRONZE_BRIGHT, 1.25, true)

			var loop_pts := poly.duplicate()
			loop_pts.append(poly[0])
			# 延迟绘制高亮框（保证不被邻格覆盖）
			var is_sel := hid == selected_hex_id
			var is_hov := hid == hovered_hex_id
			var is_mv := moves.has(hid)
			var is_atk := attacks.has(hid)
			var is_sc := scout_reachable_ids.has(hid)
			if is_sel or is_hov or is_mv or is_atk or is_sc:
				highlight_queue.append({
					"loop": loop_pts,
					"selected": is_sel,
					"hovered": is_hov,
					"move": is_mv,
					"attack": is_atk,
					"scout": is_sc,
				})

			var colored := painted and not is_ocean
			var show_figures: bool = is_visible_now and (lens.blend >= 0.5 or show_miniatures) and legions_by_hex.has(hid)
			if show_figures:
				# 沙盘把人数牌压在上沿，给城堡的旗尖和军团纹章留出空间。
				var badge_y := 1.008 if lens.blend >= 0.5 else 0.88
				var badge_center := sc - Vector2(0, r_outer * badge_y * lens.vertical_scale())
				var badge_scale := minf(IronTheme.ui_scale, maxf(0.70, r_outer / 66.0))
				var badge_size := Vector2(96 if legions_by_hex[hid].size() > 1 else 64, 25) * badge_scale
				if z < PLACE_NAME_ZOOM:
					badge_size = Vector2(minf(badge_size.x, r_outer * 1.58), 14.0)
				_army_badges[Rect2(badge_center - badge_size * 0.5, badge_size)] = hid
			if is_ocean:
				if is_visible_now and not show_figures:
					var sea_mines: Array = player_legions_by_hex.get(hid, [])
					if not sea_mines.is_empty():
						_draw_player_unit_token(font_bold, sc, r_outer, sea_mines, true)
				continue

			if is_player:
				player_flag_queue.append(sc)

			var stationed: Array = legions_by_hex.get(hid, []) if is_visible_now else []
			var my_all: Array = player_legions_by_hex.get(hid, [])
			var enemy_unit: Dictionary = {}
			for l_var in stationed:
				var leg: Dictionary = l_var
				if str(leg.get("ownerId", "")) != "player" and enemy_unit.is_empty():
					enemy_unit = leg

			var ntype := str(hex.get("nodeType", "none"))
			var node_tag := str(NODE_SHORT_TAG.get(ntype, ""))
			var illustrated: bool = show_miniatures and lens.blend < 0.5
			if str(hex.ownerId).begins_with("caravan-"):
				if is_visible_now and lens.blend >= 0.5:
					_draw_ink(font_bold, sc + Vector2(0, 0.46 * r_outer), "商队", _text_px(r_outer * 0.13, 10, 17))
					continue
				if illustrated:
					_draw_traveler(1, sc - Vector2(0, 0.09 * r_outer), 1.43 * r_outer)
					continue
				draw_circle(sc, _mark_px(13.0 * z, 8, 23), Color("#24483f"))
				draw_arc(sc, _mark_px(13.0 * z, 8, 23), 0, TAU, 24, Color("#f7d68e"), 1.6 * IronTheme.ui_scale, true)
				_draw_centered_text(font_bold, sc + Vector2(0, 5) * IronTheme.ui_scale, "商", int(IronTheme.px(15)), Color("#fff1bd"))
				continue
			var deposit := HexMapEngine.strategic_resource(hex)
			if deposit == "coal":
				node_tag = "煤矿"
			elif deposit != "" and z >= ALL_NODE_LABELS_ZOOM * IronTheme.ui_scale:
				node_tag = IronTheme.res_name(deposit)
			var close_labels := z > 2.3 * IronTheme.ui_scale
			var label_sz := _text_px(10.5 * z, 8, 22 if close_labels else 15)
			var sub_sz := _text_px(8.5 * z, 7, 17 if close_labels else 12)

			# 远景仅保留庄园、城镇、港口和要塞；放大后再逐步显示资源标签。
			var landmark := deposit == "coal" or ntype in LANDMARK_TYPES or hid == str(owner_fac.get("capitalHexId", ""))
			if not node_tag.is_empty() and (z >= ALL_NODE_LABELS_ZOOM * IronTheme.ui_scale or (landmark and detailed)):
				# 格子中心有驻军时，文字和徽记按当前视角避让。
				var has_unit := not my_all.is_empty() or not enemy_unit.is_empty()
				var ny := sc.y - (14.0 if has_unit else 1.0) * z
				if (in_relief and is_visible_now) or (colored and (z >= PLACE_NAME_ZOOM or show_figures)):
					ny = sc.y + r_outer * 0.68 * lens.vertical_scale()
					if show_figures and lens.blend >= 0.5:
						ny = sc.y + r_outer * 0.84 * lens.vertical_scale()
					elif in_relief and is_visible_now and (deposit == "coal" or ntype in ["iron_mine", "gold_mine", "silver_mine"]):
						ny = sc.y + r_outer * 0.90 * lens.vertical_scale()
					if (colored or lens.blend >= 0.5) and not has_unit and z >= PLACE_NAME_ZOOM * IronTheme.ui_scale:
						var guards := int(hex.get("garrisonPower", 0)) if is_visible_now else 0
						var detail := ("守%d" % guards) if guards > 0 else str(hex.get("name", "")).substr(0, 4)
						if not detail.is_empty() and detail != node_tag:
							node_tag += " · " + detail
						label_sz = mini(label_sz, _text_px(r_outer * 0.13, 10, 17))
				if not colored and z >= 0.68 * IronTheme.ui_scale and (not has_unit or close_labels) and lens.blend < 0.5:
					_draw_node_emblem(ntype, Vector2(sc.x, ny - (9.0 if has_unit else 11.5) * z), z, is_visible_now)
				var f_use := font_bold if landmark else font_reg
				if colored:
					_draw_ink(f_use, Vector2(sc.x, ny), node_tag, label_sz)
				else:
					_draw_centered_text(f_use, Vector2(sc.x, ny), node_tag, label_sz, IronTheme.INK_PRIMARY if is_visible_now else IronTheme.INK_SECONDARY)
			elif landmark and not detailed and my_all.is_empty() and enemy_unit.is_empty():
				var radius := _mark_px(9.0 * z, 2.0, 5.0)
				var pin := PackedVector2Array([sc + Vector2(0, -radius), sc + Vector2(radius, 0), sc + Vector2(0, radius), sc + Vector2(-radius, 0)])
				var pin_color := Color("#e5c88a") if is_visible_now else Color("#8da6ab")
				draw_colored_polygon(pin, pin_color)
				pin.append(pin[0])
				draw_polyline(pin, Color("#281e17"), 1.0, true)

			# 放大后显示地名和守军。
			if my_all.is_empty() and enemy_unit.is_empty() and z >= PLACE_NAME_ZOOM * IronTheme.ui_scale and not ((colored or (is_visible_now and lens.blend >= 0.5)) and not node_tag.is_empty()):
				var garrison := int(hex.get("garrisonPower", 0)) if is_visible_now else 0
				var sub_text := ("守%d" % garrison) if garrison > 0 else str(hex.get("name", "")).substr(0, 4)
				var sy := sc.y + (11.5 * z if not node_tag.is_empty() else 3.0 * z)
				if colored or (in_relief and is_visible_now):
					sy = sc.y + r_outer * 0.64 * lens.vertical_scale()
				# 石路底色偏亮，路上的地名用主文字色才看得清
				var sub_col := IronTheme.AMBER if garrison > 0 else (IronTheme.INK_PRIMARY if cache["road_net"].links.has(hid) else IronTheme.INK_SECONDARY)
				if colored:
					_draw_ink(font_reg, Vector2(sc.x, sy), sub_text, sub_sz)
				else:
					_draw_centered_text(font_reg, Vector2(sc.x, sy), sub_text, sub_sz, sub_col)

			# 军团棋子（我方始终高亮显示，敌方仅实时视野内绘制）
			if not show_figures and not my_all.is_empty():
				_draw_player_unit_token(font_bold, sc, r_outer, my_all, false)
			elif not show_figures and not enemy_unit.is_empty():
				var pill_w := _mark_px(38.0 * maxf(0.72 * IronTheme.ui_scale, z), 26.0, 52.0)
				var pill_h := _mark_px(16.0 * maxf(0.72 * IronTheme.ui_scale, z), 12.0, 22.0)
				var pill_rect := Rect2(sc.x - pill_w * 0.5, sc.y + 1.5 * z, pill_w, pill_h)
				var is_raider_unit := str(enemy_unit.get("ownerId", "")) == "raiders"
				var f_owner := str(enemy_unit.get("ownerId", ""))
				var pill_bg := IronTheme.RUST
				if not is_raider_unit and faction_by_id.has(f_owner):
					pill_bg = Color(str((faction_by_id[f_owner] as Dictionary).get("color", "#b84a39")))
				draw_rect(pill_rect, pill_bg, true)
				draw_rect(pill_rect, IronTheme.BG_VOID, false, 1.2)
				var cnt_sz := _text_px(9.5 * maxf(0.75 * IronTheme.ui_scale, z), 9, 14)
				var cnt_str := ("匪%d" % int(enemy_unit.get("size", 0))) if is_raider_unit else ("%d" % int(enemy_unit.get("size", 0)))
				_draw_centered_text(font_bold, Vector2(sc.x, pill_rect.position.y + pill_h * 0.74), cnt_str, cnt_sz, IronTheme.INK_PRIMARY, false)

			if scouts_by_hex.has(hid):
				var sc_arr: Array = scouts_by_hex[hid]
				if not sc_arr.is_empty():
					var sc0: Dictionary = sc_arr[0]
					var is_act_sc := false
					for sc_item in sc_arr:
						if str((sc_item as Dictionary).get("id", "")) == active_scout_id:
							sc0 = sc_item
							is_act_sc = true
							break
					if is_visible_now and lens.blend >= 0.5:
						var anchor := RELIEF_STAGE.Layout.scout_offset(self, hex)
						var foot := sc + anchor * Vector2(1, lens.vertical_scale()) * HEX_SIZE * z
						if is_act_sc:
							draw_arc(foot, r_outer * (0.18 if anchor.x > 0 else 0.33), 0, TAU, 36, Color("#ffe198"), 2.0, true)
						if int(sc0.get("restMonthsLeft", 0)) > 0:
							_draw_ink(font_bold, foot + Vector2(0.14, -0.09) * r_outer, "休", _text_px(r_outer * 0.16, 9, 15))
					elif illustrated:
						var busy := show_figures or ntype in LANDMARK_TYPES or ntype == "village"
						var pos := sc + Vector2(0.54 if busy else 0.0, -0.08) * r_outer
						var side := (0.85 if busy else 1.24) * r_outer
						var resting := int(sc0.get("restMonthsLeft", 0)) > 0
						if is_act_sc:
							draw_arc(pos, side * 0.44, 0, TAU, 36, Color("#76431e"), 3.5, true)
							draw_arc(pos, side * 0.44, 0, TAU, 36, Color("#ffe198"), 1.8, true)
						_draw_traveler(0, pos, side, Color("a6b9c4") if resting else Color.WHITE)
						if resting:
							_draw_ink(font_bold, pos + Vector2(side * 0.26, -side * 0.21), "休", _text_px(side * 0.19, 9, 15))
					else:
						var off_y := -13.0 * z if not my_all.is_empty() else 1.0 * z
						var off_x := 14.0 * z if not my_all.is_empty() else 0.0
						var ctr := sc + Vector2(off_x, off_y)
						var rad := _mark_px(10.0 * maxf(0.75 * IronTheme.ui_scale, z), 8.0, 15.0)
						var dia := PackedVector2Array([ctr + Vector2(0, -rad), ctr + Vector2(rad, 0), ctr + Vector2(0, rad), ctr + Vector2(-rad, 0)])
						draw_colored_polygon(dia, Color("#1c4e63") if int(sc0.get("restMonthsLeft", 0)) > 0 else Color("#287d9c"))
						var dloop := dia.duplicate()
						dloop.append(dia[0])
						draw_polyline(dloop, Color("#f5e6c8") if is_act_sc else Color("#7ce2f5"), 2.0 if is_act_sc else 1.3, true)
						_draw_centered_text(font_bold, ctr + Vector2(0, 3.5 * maxf(0.75 * IronTheme.ui_scale, z)), "斥", _text_px(9.5 * maxf(0.75 * IronTheme.ui_scale, z), 8, 13), Color("#e6fbff"), false)

			if hub_ids.has(hid) and z >= 0.60 * IronTheme.ui_scale:
				var badge := sc + Vector2(-0.48, -0.38) * r_outer
				if illustrated:
					_draw_traveler(3, badge, 0.58 * r_outer)
				else:
					draw_circle(badge, IronTheme.px(10), Color("#24483f"))
					_draw_centered_text(font_bold, badge + Vector2(0, 4) * IronTheme.ui_scale, "市", int(IronTheme.px(12)), Color("#fff1bd"))
			if trade_port_hex_ids.has(hid) and not fleets_by_hex.has(hid) and is_visible_now and z >= 0.60 * IronTheme.ui_scale:
				_draw_trade_port_anchor(sc, r_outer)

			# 边境袭警标记
			if raid_target_ids.has(hid) or raid_spawn_ids.has(hid):
				var warn_col := IronTheme.RUST_BRIGHT if raid_spawn_ids.has(hid) else IronTheme.AMBER
				var wy := sc.y - 14.0 * z
				var ws := 5.5 * z
				var diamond := PackedVector2Array([
					Vector2(sc.x, wy - ws),
					Vector2(sc.x + ws, wy),
					Vector2(sc.x, wy + ws),
					Vector2(sc.x - ws, wy),
				])
				raid_marks.append([diamond, warn_col])

		if _fog_active:
			draw_texture_rect(fog.get_texture(), xform * fog.bounds, false)
		for mark: Array in raid_marks:
			draw_colored_polygon(mark[0], mark[1])
		_draw_strokes(cache["stroke_borders"], xform)
		if z >= 0.6:
			for flag_sc in player_flag_queue:
				_draw_owner_flag(flag_sc, r_outer)
		if not global_edge.is_empty():
			global_edge.append(global_edge[0])
			draw_polyline(global_edge, Color("#c99e51") if painted else Color(0.36, 0.55, 0.64, 0.86), 1.5, true)
		if is_equal_approx(z, _world_zoom):
			_draw_plate_ornaments()

		for hl_var in highlight_queue:
			var hl: Dictionary = hl_var
			var lp: PackedVector2Array = hl["loop"]
			if hl.get("unknown", false) and z >= 0.7 * IronTheme.ui_scale:
				var mark := (lp[0] + lp[3]) * 0.5 + Vector2(0, 4.0 * z)
				_draw_centered_text(font_reg, mark, "?", _text_px(11.0 * z, 8, 15), Color("#51412e") if painted else Color("#a3b8c5"), false)
			if bool(hl["move"]) or bool(hl["attack"]) or bool(hl.get("scout", false)):
				# 行动提示画在格子内侧，避免与国界线混淆
				var c := (lp[0] + lp[3]) * 0.5
				var inset := _screen_hex(c, maxf(4.0, r_outer - 6.0 * z))
				inset.append(inset[0])
				var hcol := Color("#5ad2e6") if bool(hl.get("scout", false)) else (Color("#7cb386") if bool(hl["move"]) else Color("#d46250"))
				draw_polyline(inset, hcol, 2.0, true)
			if bool(hl["hovered"]) and not bool(hl["selected"]):
				draw_polyline(lp, Color(0.96, 0.90, 0.78, 0.55), 2.2, true)
			if bool(hl["selected"]):
				draw_polyline(lp, Color("#f5e6c8"), 3.2, true)

		for id in colony_marks:
			var tile: Dictionary = hex_by_id[id]
			if tile.terrain == "ocean": continue
			var center := world_to_screen(hex_to_world(tile.q, tile.r))
			if lens.blend >= 0.5 and vision_visible.has(id) and colony_marks[id] == "殖":
				continue
			var pos := center + Vector2(-0.47, 0.36) * r_outer
			if show_miniatures and lens.blend < 0.5 and colony_marks[id] == "殖":
				var offset := Vector2(0.47, 0.23) if legions_by_hex.has(id) else Vector2(-0.25, -0.07)
				_draw_traveler(2, center + offset * r_outer, r_outer * (0.86 if legions_by_hex.has(id) else 1.18))
				continue
			var radius := minf(r_outer * 0.32, 15.0)
			draw_circle(pos, radius, Color("#124044"))
			draw_arc(pos, radius, 0, TAU, 24, Color("#86f1db"), 1.5, true)
			if radius >= 8.0:
				_draw_centered_text(font_bold, pos + Vector2(0, 4), colony_marks[id], 12, Color("#cffff5"), false)

		_draw_routes(planned_routes, false)
		if not trade_preview.is_empty() and draft_route.is_empty():
			_draw_routes([trade_preview], true)
		if not draft_route.is_empty():
			_draw_routes([{"points":draft_route, "color":Color("#ffda86"), "draft":true, "danger":draft_danger}], true)
		if draft_route.is_empty():
			_draw_month_marks(planned_routes)
		else:
			_draw_month_marks([{"marks": draft_marks, "color": Color("#ffda86")}])
		for i in draft_waypoints.size():
			var stop: Dictionary = hex_by_id[draft_waypoints[i]]
			var badge_r := _mark_px(7.0 * z, 6.0, 13.0)
			# 标在格子上缘，让开地名和军团。
			var badge_c := world_to_screen(hex_to_world(stop.q, stop.r)) - Vector2(0, r_outer * 0.74)
			draw_circle(badge_c, badge_r, Color("#141d26"))
			draw_arc(badge_c, badge_r, 0, TAU, 24, Color("#ffda86"), 1.6, true)
			_draw_centered_text(font_bold, badge_c + Vector2(0, badge_r * 0.40), str(i + 1), roundi(badge_r * 1.2), Color("#ffda86"), false)
		if hex_by_id.has(trade_block):
			var blocked: Dictionary = hex_by_id[trade_block]
			var point := world_to_screen(hex_to_world(blocked.q, blocked.r))
			var outline := _screen_hex(point, r_outer * 0.86)
			outline.append(outline[0])
			draw_polyline(outline, Color("#ff9169"), 3.5, true)
			var pin := point - Vector2(0, r_outer * 0.78)
			draw_circle(pin, IronTheme.px(11), Color("#952f1a"))
			_draw_centered_text(font_bold, pin + Vector2(0, 5) * IronTheme.ui_scale, "!", int(IronTheme.px(15)), Color.WHITE, false)
		_draw_routes(hover_routes, true)
		for rect: Rect2 in _army_badges:
			_draw_army_badge(rect, legions_by_hex[_army_badges[rect]], font_bold)
		NavalMarkers.draw(self, font_bold, r_outer, in_relief)
		if not hover_badge_text.is_empty() and not hovered_hex_id.is_empty() and hex_by_id.has(hovered_hex_id):
			var hh: Dictionary = hex_by_id[hovered_hex_id]
			var hsc := world_to_screen(hex_to_world(int(hh.get("q", 0)), int(hh.get("r", 0))))
			var bw := font_bold.get_string_size(hover_badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(IronTheme.px(11))).x + IronTheme.px(16.0)
			var bh := IronTheme.px(20.0)
			var bx := clampf(hsc.x - bw * 0.5, 0.0, maxf(0.0, size.x - bw))
			var brect := Rect2(bx, maxf(0.0, hsc.y - r_outer - IronTheme.px(24.0)), bw, bh)
			draw_rect(brect, Color(0.08, 0.10, 0.13, 0.92), true)
			draw_rect(brect, hover_badge_color, false, 1.4)
			_draw_centered_text(font_bold, Vector2(brect.get_center().x, brect.position.y + IronTheme.px(14.0)), hover_badge_text, int(IronTheme.px(11)), hover_badge_color, false)

	func _draw_traveler(index: int, center: Vector2, side: float, tint := Color.WHITE) -> void:
		var cell := COUNTRYSIDE.get_size() * 0.25
		var src := Rect2(Vector2(index * cell.x, 0), cell).grow(-4.0)
		var size_px := Vector2.ONE * side
		draw_texture_rect_region(COUNTRYSIDE, Rect2(center - size_px * 0.5, size_px), src, tint)

	func _draw_army_badge(rect: Rect2, units: Array, font: Font) -> void:
		var total := 0
		var active := false
		for unit: Dictionary in units:
			total += int(unit.size)
			active = active or active_legion_ids.has(unit.id)
		var compact := zoom_level < PLACE_NAME_ZOOM
		var label := str(total) if units.size() == 1 or compact else "%d · %d 队" % [total, units.size()]
		var owner := str(units[0].ownerId)
		var color := Color("#164843") if owner == "player" else Color(str(faction_by_id.get(owner, {}).get("color", "#7b2922"))).darkened(0.3)
		draw_rect(rect, color, true)
		draw_rect(rect, IronTheme.AMBER if active else IronTheme.BRONZE_BRIGHT, false, 2.0 if active else 1.0)
		var font_size := 10 if compact else _text_px(13.0 * IronTheme.ui_scale, 10, 18)
		_draw_centered_text(font, rect.get_center() + Vector2(0, rect.size.y * 0.2), label, font_size, Color.WHITE)

	func _ensure_batches() -> Dictionary:
		var detailed := zoom_level >= ATLAS_DETAIL_ZOOM
		if not _batch_tiers.has(detailed):
			_batch_tiers[detailed] = _build_batches(detailed)
		var cache: Dictionary = _batch_tiers[detailed]
		_sync_borders(cache)
		return cache

	# 国界内缩量有屏幕像素上下限，换算到世界坐标后随缩放变化，只重算国界。
	func _sync_borders(cache: Dictionary) -> void:
		var border_w := clampf(3.2 * zoom_level, 1.4, 5.0) / zoom_level
		if cache.get("border_width") == border_w:
			return
		cache["border_width"] = border_w
		var borders := StrokeBatch2D.new()
		for edge: Array in cache["border_edges"]:
			var world_c: Vector2 = edge[0]
			var i: int = edge[1]
			var is_me: bool = edge[3]
			var radius := HEX_SIZE - border_w * (0.68 if is_me else 0.45)
			var p1: Vector2 = world_c + HEX_CORNERS[i] * radius
			var p2: Vector2 = world_c + HEX_CORNERS[(i + 1) % 6] * radius
			borders.begin_chunk(_stroke_chunk(world_c))
			var ink: Color = edge[2]
			borders.add("clamp:3.2:1.4:5.0:1.2:3.0", p1, p2, Color(ink, ink.a * 0.16))
			if is_me:
				borders.add("clamp:3.2:1.4:5.0:1.1:1.8", p1, p2, Color(0.21, 0.13, 0.06, 0.72))
			borders.add("clamp:3.2:1.4:5.0:1.1:0.0" if is_me else "clamp:3.2:1.4:5.0:0.76:0.0", p1, p2, Color(ink, ink.a * (0.96 if is_me else 0.83)))
		cache["stroke_borders"] = borders

	static func _stroke_chunk(world_pt: Vector2) -> Vector2i:
		return Vector2i((world_pt / STROKE_CHUNK).floor())

	# 线宽一律为屏幕像素
	func _stroke_width(style: String) -> float:
		var p := style.split(":")
		match p[0]:
			"clamp":
				return clampf(float(p[1]) * zoom_level, float(p[2]), float(p[3])) * float(p[4]) + float(p[5])
			"max":
				return maxf(float(p[1]), float(p[2]) * zoom_level) * float(p[3]) + float(p[4])
		return float(p[1])

	func _draw_tri(batch: TriBatch2D, xform: Transform2D, tex: Texture2D = null) -> void:
		if batch.idx.is_empty():
			return
		var tex_rid := RID()
		if tex != null:
			tex_rid = tex.get_rid()
		var uv_arr := batch.uvs if batch.has_uv else PackedVector2Array()
		draw_set_transform_matrix(xform)
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), batch.idx, batch.pts, batch.cols, uv_arr, PackedInt32Array(), PackedFloat32Array(), tex_rid)
		draw_set_transform_matrix(Transform2D.IDENTITY)

	# 抗锯齿线段的顶点开销很大，镜头外的块不提交；可见块按样式合并，不增加 Draw Calls。
	# 先换算到屏幕坐标再画：抗锯齿羽化宽度按本地单位计算，套用缩放变换会让近景线条发糊。
	func _draw_strokes(batch: StrokeBatch2D, xform: Transform2D) -> void:
		var view := (xform.affine_inverse() * Rect2(Vector2.ZERO, size)).grow(HEX_SIZE * 2.0)
		var visible_chunks: Array = []
		for chunk: Vector2i in batch.chunks:
			if view.intersects(Rect2(Vector2(chunk) * STROKE_CHUNK, Vector2.ONE * STROKE_CHUNK)):
				visible_chunks.append(batch.chunks[chunk])
		for style: String in batch.styles:
			var points := PackedVector2Array()
			var colors := PackedColorArray()
			for buckets: Dictionary in visible_chunks:
				var bucket: StrokeBucket2D = buckets.get(style)
				if bucket != null:
					points.append_array(bucket.points)
					colors.append_array(bucket.colors)
			if not points.is_empty():
				draw_multiline_colors(xform * points, colors, _stroke_width(style), true)

	func _batch_textured_hex(tri: TriBatch2D, world_c: Vector2, world_r: float, tint: Color, tile_px: float) -> void:
		var ring := build_hex_polygon(world_c, world_r)
		var ring_uvs := PackedVector2Array()
		for i in range(6):
			ring_uvs.append((world_c + HEX_CORNERS[i] * world_r) / tile_px)
		tri.add_textured_fan(world_c, ring, ring_uvs, world_c / tile_px, tint)


	func _collect_border_edges(edges: Array, q: int, r: int, world_c: Vector2, owner: String, color: Color, is_me: bool) -> void:
		for n in range(HexMapEngine.OFFSETS.size()):
			var off: Array = HexMapEngine.OFFSETS[n]
			var nb: Variant = hex_by_id.get(HexMapEngine.hex_id(q + int(off[0]), r + int(off[1])), null)
			var nb_owner := ""
			if nb is Dictionary and (nb.get("explored", false) or vision_visible.has(nb.id)) and nb.get("ownerId") != null:
				nb_owner = str((nb as Dictionary).ownerId)
			if nb_owner != owner:
				edges.append([world_c, NEIGHBOR_EDGE[n], color, is_me])

	# 山体默认退到路后；东北来路会从山顶穿过，改为让到没有路的一侧。
	static func _landmark_road_shift(q: int, r: int, linked: Array) -> Vector2:
		if not linked.has(HexMapEngine.hex_id(q + 1, r - 1)):
			return Vector2(0.0, -8.0)
		return Vector2(-13.0 if linked.has(HexMapEngine.hex_id(q + 1, r)) else 13.0, 0.0)

	func _batch_landmark(terrain: String, world_c: Vector2, is_visible_now: bool, detailed: bool, road_shift: Vector2, tri: TriBatch2D, strokes: StrokeBatch2D, snowcaps: TriBatch2D, creases: StrokeBatch2D) -> void:
		var p := world_c + Vector2(0.0, -6.0)
		var opacity := 0.90 if is_visible_now else 0.57
		if terrain == "mountain":
			# 通官道时山体缩小、退到路后，盘山路从山脚绕过
			var s := 1.0 if road_shift == Vector2.ZERO else 0.8
			p += road_shift
			var peak := p + Vector2(-3, -11) * s
			var left := p + Vector2(-16, 9) * s
			var right := p + Vector2(16, 9) * s
			var ridge := p + Vector2(6, 1) * s
			var shape := PackedVector2Array([left, peak, ridge, p + Vector2(9, -4) * s, right])
			tri.add_poly(shape, Color("#364052", opacity))
			strokes.add_polyline("max:1.0:1.4:1.0:0.0", shape, Color("#a6b4cc", opacity))
			# 雪顶与山脊折线压在轮廓线之上，单独成批
			snowcaps.add_poly(PackedVector2Array([peak, peak.lerp(ridge, 0.60), p + Vector2(-4, -4) * s, peak.lerp(left, 0.42)]), Color("#eef6ff", opacity))
			if detailed:
				creases.add("max:1.0:1.0:1.0:0.0", peak + Vector2(0, 2), p + Vector2(3, 8) * s, Color("#17242f", opacity))
		elif road_shift == Vector2.ZERO:
			var grass := Color("#aecb8e" if current_season != "winter" else "#b2c7c0", opacity * 0.83)
			# Low, widely spaced strokes read as open country rather than a ridge.
			strokes.add("max:0.9:1.05:1.0:0.0", p + Vector2(-13, 5), p + Vector2(13, 5), grass)
			strokes.add_polyline("max:0.8:1.0:1.0:0.0", PackedVector2Array([p + Vector2(-9, 0), p + Vector2(-4, 3), p + Vector2(-3, -3), p + Vector2(-2, 3), p + Vector2(3, 0)]), grass)
			if detailed:
				strokes.add("max:0.8:1.0:1.0:0.0", p + Vector2(4, 2), p + Vector2(10, -1), grass)

	func _batch_atlas_glyph(terrain: String, world_c: Vector2, is_visible_now: bool, tri: TriBatch2D, strokes: StrokeBatch2D) -> void:
		var p := world_c + Vector2(0, -4)
		var alpha := 0.74 if is_visible_now else 0.46
		var w := "max:0.9:1.05:1.0:0.0"
		match terrain:
			"forest":
				var green := Color("#83b8a0", alpha)
				tri.add_poly(PackedVector2Array([p + Vector2(-13, 7), p + Vector2(-6, -8), p + Vector2(0, 7)]), green)
				tri.add_poly(PackedVector2Array([p + Vector2(-2, 7), p + Vector2(5, -5), p + Vector2(12, 7)]), green)
			"hills":
				strokes.add_arc(w, p + Vector2(-5, 5), 8.0, PI, TAU, 9, Color("#bea58b", alpha))
				strokes.add_arc(w, p + Vector2(8, 5), 6.0, PI, TAU, 7, Color("#bea58b", alpha))
			"farmland":
				for row in [-5.0, 0.0, 5.0]:
					strokes.add(w, p + Vector2(-10, row + 3), p + Vector2(10, row - 2), Color("#d5c183", alpha))
			"basin":
				strokes.add_arc(w, p, 10.0, 0.20, PI - 0.20, 10, Color("#83c3aa", alpha))
			"tundra":
				for k in range(3):
					var ray := Vector2.from_angle(float(k) * PI / 3.0) * 8.0
					strokes.add(w, p - ray, p + ray, Color("#ccedfa", alpha))
			"swamp":
				strokes.add_arc(w, p + Vector2(0, 3), 7.0, 0.0, TAU, 10, Color("#7bb5bc", alpha))
				strokes.add(w, p + Vector2(7, -7), p + Vector2(7, 1), Color("#abc6a2", alpha))
			"desert":
				strokes.add_polyline(w, PackedVector2Array([p + Vector2(-14, 5), p + Vector2(-7, -1), p + Vector2(0, 1), p + Vector2(7, -3), p + Vector2(14, 2)]), Color("#efc08a", alpha))
			"urban":
				var brick := Color("#d5a7a1", alpha)
				tri.add_rect(Rect2(p + Vector2(-11, -3), Vector2(8, 10)), brick)
				tri.add_rect(Rect2(p + Vector2(0, -8), Vector2(9, 15)), brick)

	func _batch_terrain_detail(hex: Dictionary, q: int, r: int, terrain: String, world_c: Vector2, is_visible_now: bool, tri: TriBatch2D, strokes: StrokeBatch2D) -> void:
		var alpha := 0.85 if is_visible_now else 0.45
		match terrain:
			"ocean":
				# 手绘波纹
				var wave_col := Color(0.45, 0.65, 0.82, 0.26 * alpha)
				var w_off := (_hex_rand01(q, r, 1) - 0.5) * 10.0
				strokes.add_arc("px:1.1", world_c + Vector2(w_off, -4.0), 8.5, deg_to_rad(20), deg_to_rad(160), 8, wave_col)
				strokes.add_arc("px:1.0", world_c + Vector2(-w_off * 0.7, 7.0), 7.0, deg_to_rad(200), deg_to_rad(340), 8, wave_col)
			"forest":
				var leaf_col := Color("#1c3523")
				var hi_col := Color("#3a6342")
				if current_season == "autumn":
					leaf_col = Color("#6e3b1f")
					hi_col = Color("#b36c2e")
				elif current_season == "winter":
					leaf_col = Color("#2b3c42")
					hi_col = Color("#b8c8d4")
				leaf_col.a = 0.85 * alpha
				hi_col.a = 0.72 * alpha
				var tree_offsets: Array[Vector2] = [
					Vector2(-11.0, -9.0),
					Vector2(11.0, -8.0),
					Vector2(-13.0, 6.0),
					Vector2(12.0, 7.0),
				]
				for i in range(tree_offsets.size()):
					var tp: Vector2 = world_c + tree_offsets[i] + Vector2((_hex_rand01(q, r, 30 + i) - 0.5) * 4.0, 0)
					var ts := 4.8 + _hex_rand01(q, r, 40 + i) * 1.8
					var top := tp + Vector2(0, -ts * 1.46)
					var shape := PackedVector2Array([
						top, tp + Vector2(ts * 0.52, -ts * 0.44), tp + Vector2(ts * 0.27, -ts * 0.48),
						tp + Vector2(ts * 0.95, ts * 0.58), tp + Vector2(-ts * 0.95, ts * 0.58),
						tp + Vector2(-ts * 0.27, -ts * 0.48), tp + Vector2(-ts * 0.52, -ts * 0.44),
					])
					strokes.add("px:1.35", tp + Vector2(-ts * 1.0, ts * 0.69), tp + Vector2(ts * 1.08, ts * 0.69), Color(0.05, 0.12, 0.11, 0.42 * alpha))
					tri.add_poly(shape, leaf_col)
					strokes.add_polyline("px:1.0", PackedVector2Array([shape[6], top, shape[1], shape[2], shape[3]]), hi_col)
			"hills":
				var hill_col := Color(0.72, 0.63, 0.47, 0.45 * alpha)
				var shade_col := Color(0.18, 0.15, 0.11, 0.38 * alpha)
				for i in range(2):
					var hc := world_c + Vector2(-6.0 + float(i) * 12.0, 4.0 - float(i) * 7.0)
					strokes.add_arc("px:1.4", hc, 8.5, PI * 1.08, PI * 1.92, 10, hill_col)
					strokes.add("px:1.0", hc + Vector2(2.0, -4.5), hc + Vector2(5.5, -1.0), shade_col)
			"tundra":
				var ice_col := Color(0.75, 0.84, 0.90, 0.42 * alpha)
				strokes.add("px:1.1", world_c + Vector2(-10.0, -5.0), world_c + Vector2(-2.0, -8.0), ice_col)
				strokes.add("px:1.1", world_c + Vector2(4.0, 6.0), world_c + Vector2(12.0, 3.0), ice_col)
				strokes.add_arc("px:1.0", world_c + Vector2(-7.0, 7.0), 5.0, PI, TAU, 8, ice_col)
			"swamp":
				var pool_col := Color(0.11, 0.18, 0.16, 0.70 * alpha)
				var reed_col := Color(0.48, 0.56, 0.36, 0.65 * alpha)
				var p1 := world_c + Vector2(-7.0, 6.0)
				strokes.add_arc("px:2.2", p1, 5.5, 0, TAU, 10, pool_col)
				for rx in [-10.0, -8.0, 9.0, 11.0]:
					var rp := world_c + Vector2(rx, -3.0)
					strokes.add("px:1.1", rp, rp + Vector2(0, -6.5), reed_col)
			"desert":
				var dune_col := Color(0.84, 0.72, 0.48, 0.42 * alpha)
				strokes.add_arc("px:1.3", world_c + Vector2(-6.0, -4.0), 9.0, PI * 1.1, PI * 1.85, 8, dune_col)
				strokes.add_arc("px:1.2", world_c + Vector2(7.0, 6.0), 8.0, PI * 0.1, PI * 0.85, 8, dune_col)
			"farmland":
				var furrow_col := Color(0.78, 0.72, 0.36, 0.42 * alpha) if current_season != "winter" else Color(0.75, 0.82, 0.88, 0.35 * alpha)
				var rows := 1.0 if (q + r) % 2 == 0 else -1.0
				var field := PackedVector2Array([world_c + Vector2(-15, -5 * rows), world_c + Vector2(9, -10 * rows),
					world_c + Vector2(15, 5 * rows), world_c + Vector2(-9, 10 * rows)])
				tri.add_poly(field, Color(0.21, 0.25, 0.14, 0.55 * alpha))
				for i in range(1, 5):
					var t := float(i) / 5.0
					strokes.add("px:1.2", field[0].lerp(field[3], t), field[1].lerp(field[2], t), furrow_col)
				var grain_col := Color(0.90, 0.78, 0.34, 0.55 * alpha)
				for j in range(3):
					var gx := -8.0 + float(j) * 8.0
					tri.add_circle(world_c + Vector2(gx, -5.0), 1.3, grain_col, 10)
			"basin":
				var rim_col := Color(0.56, 0.66, 0.54, 0.46 * alpha)
				var creek_col := Color(0.38, 0.62, 0.76, 0.52 * alpha)
				strokes.add_arc("px:1.5", world_c + Vector2(0, 2.0), 13.5, PI * 1.12, PI * 1.88, 12, rim_col)
				strokes.add_arc("px:1.3", world_c + Vector2(0, -1.0), 13.5, PI * 0.15, PI * 0.85, 12, rim_col)
				strokes.add("px:1.2", world_c + Vector2(-9.0, 0), world_c + Vector2(0, 2.0), creek_col)
				strokes.add("px:1.2", world_c + Vector2(0, 2.0), world_c + Vector2(9.0, -1.5), creek_col)
			"urban":
				var roof_col := Color(0.76, 0.52, 0.38, 0.75 * alpha)
				var wall_col := Color(0.24, 0.21, 0.20, 0.85 * alpha)
				var rects := [
					Rect2(world_c + Vector2(-12.0, -7.0), Vector2(8.0, 6.0)),
					Rect2(world_c + Vector2(3.0, -8.0), Vector2(8.5, 6.5)),
					Rect2(world_c + Vector2(-4.5, 2.0), Vector2(10.0, 6.5)),
				]
				for br in rects:
					var rr: Rect2 = br
					tri.add_rect(rr, roof_col)
					strokes.add_polyline("px:1.0", PackedVector2Array([rr.position, Vector2(rr.end.x, rr.position.y), rr.end, Vector2(rr.position.x, rr.end.y), rr.position]), wall_col)

	func _build_batches(detailed: bool) -> Dictionary:
		var cache := {}
		for n in ["fill", "tint", "detail", "atlas", "snowcaps"]:
			cache[n] = TriBatch2D.new()
		for n in ["tex_ocean", "tex_terrain", "tex_parchment"]:
			var tb := TriBatch2D.new()
			tb.has_uv = true
			cache[n] = tb
		var stroke_batches: Array[StrokeBatch2D] = []
		for n in ["stroke_detail", "stroke_atlas", "stroke_crease", "stroke_tint", "stroke_common", "stroke_hex_det", "stroke_hex_atlas", "stroke_roads"]:
			var sb := StrokeBatch2D.new()
			stroke_batches.append(sb)
			cache[n] = sb
		var border_edges: Array = []
		cache["border_edges"] = border_edges
		var fill: TriBatch2D = cache["fill"]
		var tint: TriBatch2D = cache["tint"]
		var detail: TriBatch2D = cache["detail"]
		var atlas: TriBatch2D = cache["atlas"]
		var snowcaps: TriBatch2D = cache["snowcaps"]
		var tex_ocean: TriBatch2D = cache["tex_ocean"]
		var tex_terrain: TriBatch2D = cache["tex_terrain"]
		var tex_parchment: TriBatch2D = cache["tex_parchment"]
		var stroke_detail: StrokeBatch2D = cache["stroke_detail"]
		var stroke_atlas: StrokeBatch2D = cache["stroke_atlas"]
		var stroke_crease: StrokeBatch2D = cache["stroke_crease"]
		var stroke_tint: StrokeBatch2D = cache["stroke_tint"]
		var stroke_common: StrokeBatch2D = cache["stroke_common"]
		var stroke_hex_det: StrokeBatch2D = cache["stroke_hex_det"]
		var stroke_hex_atlas: StrokeBatch2D = cache["stroke_hex_atlas"]

		var painted := art != null and layer_mode in ["political", "terrain"]
		var palette := {}
		if not painted:
			for h: Dictionary in world_hexes:
				var known: bool = h.get("explored", false) or vision_visible.has(h.id)
				palette[h.id] = _surface_color(h.id, h.q, h.r, h.terrain) if known else Color("#202f3d")
		var w_r_tint := HEX_SIZE - 3.6
		# 手抄本政治图已经在地表上混合国色，避免再盖上硬边的六角形。
		var owner_tint := layer_mode == "supply" or (not painted and layer_mode == "political")
		var hex_strokes := stroke_hex_det if detailed else stroke_hex_atlas
		var terrain_tri := detail if detailed else atlas
		var terrain_strokes := stroke_detail if detailed else stroke_atlas

		# 远近景复用同一份曲线，切换档位时不重铺官道。
		var roads: Dictionary = _batch_tiers[not detailed].road_net if _batch_tiers.has(not detailed) else RoadNetwork.build(world_hexes, hex_by_id)
		cache["road_net"] = roads
		var chunk := Vector2i.MAX
		for h_var in world_hexes:
			var hex: Dictionary = h_var
			var q := int(hex.get("q", 0))
			var r := int(hex.get("r", 0))
			var world_c := hex_to_world(q, r)
			if _stroke_chunk(world_c) != chunk:
				chunk = _stroke_chunk(world_c)
				for sb in stroke_batches:
					sb.begin_chunk(chunk)
			var hid := str(hex.get("id", ""))
			var terrain := str(hex.get("terrain", "ocean"))
			var is_ocean := terrain == "ocean"
			var is_visible_now := vision_visible.has(hid)
			var is_explored := bool(hex.get("explored", false)) or is_visible_now
			var poly := build_hex_polygon(world_c, HEX_SIZE)
			if not painted:
				var base: Color = palette[hid]
				fill.add_hex_fan(world_c, poly, base, _surface_corners(q, r, base, palette))
			if not is_explored:
				if grid_on and detailed:
					stroke_hex_det.add_closed("px:1.0", poly, Color(0.24, 0.17, 0.09, 0.16))
				continue

			if detailed and not painted:
				if is_ocean:
					if _tex_ocean != null:
						_batch_textured_hex(tex_ocean, world_c, HEX_SIZE, Color(0.39, 0.57, 0.72, 0.26), 132.0)
				else:
					if _tex_terrain != null:
						_batch_textured_hex(tex_terrain, world_c, HEX_SIZE, Color(0.81, 0.89, 0.89, 0.18), 110.0)
					if _tex_parchment != null:
						_batch_textured_hex(tex_parchment, world_c, HEX_SIZE, Color(0.64, 0.70, 0.75, 0.07), 175.0)
				_batch_terrain_detail(hex, q, r, terrain, world_c, is_visible_now, detail, stroke_detail)
			if not painted and terrain in ["mountain", "plains"]:
				var road_shift := Vector2.ZERO
				if detailed and roads.links.has(hid):
					road_shift = _landmark_road_shift(q, r, roads.links[hid])
				_batch_landmark(terrain, world_c, is_visible_now, detailed, road_shift, terrain_tri, terrain_strokes, snowcaps, stroke_crease)
			elif not painted and not detailed and not is_ocean:
				_batch_atlas_glyph(terrain, world_c, is_visible_now, atlas, stroke_atlas)

			var owner_id: Variant = hex.get("ownerId", null)
			var is_player := owner_id != null and str(owner_id) == "player"
			var is_raider_camp := owner_id != null and str(owner_id) == "raiders"
			var owner_fac: Dictionary = {}
			if owner_id != null and not is_player and not is_raider_camp and faction_by_id.has(str(owner_id)):
				owner_fac = faction_by_id[str(owner_id)]

			if not is_ocean and is_player:
				if owner_tint:
					tint.add_poly(build_hex_polygon(world_c, w_r_tint), Color(0.76, 0.64, 0.37, 0.14))
				_collect_border_edges(border_edges, q, r, world_c, "player", IronTheme.BRONZE_BRIGHT, true)
			elif not is_ocean and is_raider_camp and is_visible_now:
				if owner_tint:
					tint.add_poly(build_hex_polygon(world_c, w_r_tint), Color(0.722, 0.290, 0.224, 0.28))
			elif not is_ocean and not owner_fac.is_empty():
				if owner_tint:
					var fcol := Color(str(owner_fac.get("color", "#b84a39")))
					fcol.a = 0.19 if is_visible_now else 0.13
					tint.add_poly(build_hex_polygon(world_c, w_r_tint), fcol)
				var bcol := Color(str(owner_fac.get("color", "#b84a39"))).lightened(0.15)
				if not is_visible_now:
					bcol.a = 0.85
				_collect_border_edges(border_edges, q, r, world_c, str(owner_id), bcol, false)

			# 战时占领：内嵌占领方色块
			var occ_v: Variant = hex.get("occupierId", null)
			if not is_ocean and occ_v != null:
				var occ_col: Color = IronTheme.BRONZE_BRIGHT if str(occ_v) == "player" else Color(str((faction_by_id.get(str(occ_v), {}) as Dictionary).get("color", "#b84a39")))
				var occ_poly := build_hex_polygon(world_c, w_r_tint * 0.55)
				tint.add_poly(occ_poly, Color(occ_col.r, occ_col.g, occ_col.b, 0.42))
				stroke_tint.add_closed("px:2.0", occ_poly, occ_col)

			# 基础边框
			var stroke_col := Color(0.11, 0.20, 0.27, 0.26) if is_ocean else Color(0.08, 0.13, 0.17, 0.35)
			var stroke_style := ("px:1.0" if is_ocean else "px:1.25") if detailed else "px:0.85"
			if is_raider_camp and is_visible_now:
				stroke_col = IronTheme.RUST_BRIGHT
				stroke_style = "px:2.0"
			elif painted:
				stroke_col = Color(0.30, 0.21, 0.11, 0.23) if not is_ocean else Color(0.67, 0.82, 0.84, 0.18)
			if (detailed or not is_ocean) and (grid_on or is_raider_camp and is_visible_now):
				hex_strokes.add_closed(stroke_style, poly, stroke_col)
			if not is_ocean and not painted:
				for edge in _coast_edges_for(hid, q, r):
					var cp1 := poly[edge]
					var cp2 := poly[(edge + 1) % 6]
					stroke_common.add("px:2.0", cp1, cp2, Color("#0d242d", 0.5))
					stroke_common.add("px:0.85", cp1, cp2, Color(0.50, 0.78, 0.75, 0.49))


		if not painted:
			RoadArt.paint_overlay(roads, cache["stroke_roads"])
		return cache

	# 我方宣称画金色斜纹（筹备中只画虚线边），被敌方索要画红色斜纹，放大后附「宣」「索」字样。
	func _draw_claim_mark(kind: String, sc: Vector2, r_tint: float, font: Font) -> void:
		var col := Color("#e0604c") if kind == "threat" else Color("#e8c45a")
		var inner := _screen_hex(sc, r_tint * 0.92)
		var width := _mark_px(2.0 * zoom_level, 1.2, 3.0)
		if kind == "preparing":
			for i in inner.size():
				draw_dashed_line(inner[i], inner[(i + 1) % inner.size()], col, width, maxf(3.0, r_tint * 0.2), true, true)
		else:
			var loop := inner.duplicate()
			loop.append(inner[0])
			draw_polyline(loop, col, width, true)
			var stripe := Color(col, 0.42)
			for k in range(-2, 3):
				var off := float(k) * r_tint * 0.34
				draw_line(sc + Vector2(-r_tint * 0.45, off + r_tint * 0.20), sc + Vector2(r_tint * 0.45, off - r_tint * 0.20), stripe, maxf(1.0, 1.4 * zoom_level), true)
		if zoom_level >= 0.7 * IronTheme.ui_scale:
			var bc := sc + Vector2(r_tint * 0.55, -r_tint * 0.48)
			var br := _mark_px(7.0 * zoom_level, 6.0, 11.0)
			draw_circle(bc, br, Color(0.06, 0.08, 0.10, 0.92))
			draw_arc(bc, br, 0.0, TAU, 24, col, 1.3, true)
			_draw_centered_text(font, bc + Vector2(0, br * 0.42), "索" if kind == "threat" else "宣", _text_px(br * 1.15, 8, 13), col, false)

	# 缩放倍率已含窗口分辨率，只有上下限需要跟着界面倍率放大。
	func _mark_px(value: float, low: float, high: float) -> float:
		return clampf(value, low * IronTheme.ui_scale, high * IronTheme.ui_scale)

	func _text_px(value: float, low: float, high: float) -> int:
		return roundi(_mark_px(value, low, high))

	func _draw_ink(font: Font, point: Vector2, text: String, px: int) -> void:
		var pos := point - Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5, 0)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color("#f2e6c7"))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color("#342718"))

	func _draw_centered_text(font: Font, center_baseline: Vector2, text: String, font_size: int, color: Color, with_shadow: bool = true) -> void:
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var pos := Vector2(center_baseline.x - tw * 0.5, center_baseline.y)
		if with_shadow:
			draw_string(font, pos + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.03, 0.03, 0.03, 0.90))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

	func invalidate_tile_art() -> void:
		invalidate_coast_edges()
		invalidate_surface_colors()

	func invalidate_coast_edges() -> void:
		_atlas_coast_edges.clear()
		invalidate_batches()

	func invalidate_surface_colors() -> void:
		_tile_surface_colors.clear()
		invalidate_batches()

	func invalidate_batches() -> void:
		_batch_tiers.clear()

	# 仅当静态地图外观输入变化时才重建合批网格；平移、同档缩放、悬停不触发重建。
	func sync_batches(signature: int) -> void:
		if not _batch_signature_valid or signature != _batch_signature:
			invalidate_batches()
		_batch_signature_valid = true
		_batch_signature = signature

	# 仅当地表配色输入或世界地形实际变化时清空地表缓存。
	func apply_surface_inputs(season: String, layer: String, zones: Dictionary, colors: Dictionary, world_sig: int) -> void:
		var changed := not _surface_world_signature_valid or world_sig != _surface_world_signature
		changed = changed or season != current_season or layer != layer_mode
		changed = changed or zones != supply_zones or colors != layer_colors
		if changed:
			invalidate_surface_colors()
		_surface_world_signature_valid = true
		_surface_world_signature = world_sig
		current_season = season
		layer_mode = layer
		supply_zones = zones
		layer_colors = colors

	# 岸线只随世界地形或探索/视野变化失效，普通月结可继续复用。
	func sync_coast_edges(signature: int) -> void:
		if not _coast_signature_valid or signature != _coast_signature:
			invalidate_coast_edges()
		_coast_signature_valid = true
		_coast_signature = signature

	func sync_fog(signature: int) -> void:
		_fog_active = art != null and vision_visible.size() < world_hexes.size()
		if not _fog_active:
			return
		if fog == null:
			fog = WAR_FOG.new()
			add_child(fog)
		fog.sync(self, signature, HEX_SIZE, layer_mode in ["political", "terrain"])

	func _surface_color(hid: String, q: int, r: int, terrain: String) -> Color:
		if _tile_surface_colors.has(hid):
			return _tile_surface_colors[hid]
		var base: Color = TERRAIN_COLORS.get(terrain, Color("#2b353f"))
		base = _apply_season_terrain_tint(base, terrain)
		var wash := (_hex_rand01(q, r, 362) - 0.5) * (0.026 if terrain == "ocean" else 0.06)
		base = base.lightened(wash) if wash >= 0.0 else base.darkened(-wash)
		var supply: Dictionary = SUPPLY_ZONES.get(supply_zones.get(hid, ""), {})
		if not supply.is_empty():
			base = base.lerp(supply.color, 0.56)
		var layer_v: Variant = layer_colors.get(hid, null)
		if layer_v is Color:
			var layer_c: Color = layer_v
			base = base.lerp(Color(layer_c, 1.0), layer_c.a)
		_tile_surface_colors[hid] = base
		return base

	# 每条邻边为两个角各贡献一次颜色。未探明处只给留白色，地图外沿沿用格心色。
	func _surface_corners(q: int, r: int, base: Color, palette: Dictionary) -> PackedColorArray:
		var colors := PackedColorArray([base, base, base, base, base, base])
		for n in HexMapEngine.OFFSETS.size():
			var off: Array = HexMapEngine.OFFSETS[n]
			var adjacent: Color = palette.get(HexMapEngine.hex_id(q + int(off[0]), r + int(off[1])), base)
			var edge: int = NEIGHBOR_EDGE[n]
			colors[edge] += adjacent
			colors[(edge + 1) % 6] += adjacent
		for i in 6:
			colors[i] /= 3.0
		return colors

	func _coast_edges_for(hid: String, q: int, r: int) -> PackedByteArray:
		# 仅绘制双方均已探明的岸线；雾中地形不参与边界判定。
		# 同一地图状态下复用邻边，悬停和平移不会再次检查邻格。
		var cached: Variant = _atlas_coast_edges.get(hid, null)
		if cached != null:
			return cached
		var known_edges := PackedByteArray()
		for n in range(HexMapEngine.OFFSETS.size()):
			var off: Array = HexMapEngine.OFFSETS[n]
			var id := HexMapEngine.hex_id(q + int(off[0]), r + int(off[1]))
			var nb: Dictionary = hex_by_id.get(id, {})
			if nb.get("terrain", "") == "ocean" and (nb.get("explored", false) or vision_visible.has(id)):
				known_edges.append(NEIGHBOR_EDGE[n])
		_atlas_coast_edges[hid] = known_edges
		return known_edges

	func _draw_coastal_ink(hid: String, q: int, r: int, poly: PackedVector2Array) -> void:
		for edge in _coast_edges_for(hid, q, r):
			var p1 := poly[edge]
			var p2 := poly[(edge + 1) % 6]
			draw_line(p1, p2, Color("#0d242d"), 2.0, true)
			draw_line(p1.lerp(p2, 0.09), p2.lerp(p1, 0.09), Color(0.50, 0.78, 0.75, 0.75), 0.85, true)

	func _world_board_outline() -> PackedVector2Array:
		var points := PackedVector2Array()
		if world_board_radius <= 0:
			return points
		# 六边棋盘的六个角以原点为中心。每边外让略多于一个小格的半径，
		# 让最外圈小格的顶点落在描边内，不会把描边误认为不可点击区域。
		var edge_radius := HEX_SIZE * SQRT3 * (float(world_board_radius) + 0.73)
		for corner in range(6):
			var axis := Vector2.RIGHT.rotated(float(corner) * TAU / 6.0)
			points.append(world_to_screen(axis * edge_radius))
		return points

	func _draw_plate_ornaments() -> void:
		var clear := focus_rect()
		if clear.size.x < 270.0 or clear.size.y < 170.0:
			return
		var painted := art != null and layer_mode in ["political", "terrain"]
		var ink := Color("#f6d38b") if painted else Color("#adc7cf")
		var brass := Color("#6b8b97")
		var border_title := Rect2(clear.position + (Vector2(75, 18) if painted else Vector2(11, 12)), Vector2(126, 27))
		draw_rect(border_title, Color(0.055, 0.10, 0.14, 0.84), true)
		draw_rect(border_title, Color(0.36, 0.52, 0.57, 0.60), false, 1.0)
		_draw_centered_text(IronTheme.get_font(true), border_title.position + Vector2(63, 18), "黑铁海图 · 第四纪元", 11, ink, false)
		var pivot := Vector2(clear.end.x - 34.0, clear.position.y + 47.0)
		if painted:
			var rose := art.sea.SHEET
			var cell: Vector2 = rose.get_size() / 4.0
			var rect := Rect2(clear.end.x - 100.0, clear.position.y + 35.0, 71, 71)
			draw_texture_rect_region(rose, rect, Rect2(Vector2(0, cell.y * 3), cell))
			return
		draw_circle(pivot, 25.0, Color(0.06, 0.11, 0.15, 0.94))
		draw_arc(pivot, 25.0, 0.0, TAU, 42, brass, 1.0, true)
		draw_arc(pivot, 21.0, 0.0, TAU, 42, Color(0.50, 0.69, 0.76, 0.32), 0.7, true)
		for k in range(8):
			var axis := Vector2.UP.rotated(float(k) * TAU / 8.0)
			var side := axis.orthogonal() * (4.0 if k % 2 == 0 else 2.0)
			var tip := pivot + axis * (20.0 if k % 2 == 0 else 12.0)
			draw_colored_polygon(PackedVector2Array([pivot, pivot + side, tip]), ink if k % 2 == 0 else brass)
			draw_colored_polygon(PackedVector2Array([pivot, tip, pivot - side]), brass)
		draw_circle(pivot, 2.0, ink)
		_draw_centered_text(IronTheme.get_font(true), pivot - Vector2(0, 29), "北", 11, ink, false)

	func _draw_textured_hex(poly: PackedVector2Array, world_c: Vector2, world_radius: float, tint: Color, tex: Texture2D, tile_px: float) -> void:
		var uvs := PackedVector2Array()
		uvs.resize(6)
		for i in range(6):
			uvs[i] = (world_c + HEX_CORNERS[i] * world_radius) / tile_px
		draw_colored_polygon(poly, tint, uvs, tex)

	func _apply_season_terrain_tint(base: Color, terrain: String) -> Color:
		match current_season:
			"autumn":
				if terrain == "farmland":
					return base.lerp(Color("#8c6d2c"), 0.28)
				if terrain == "forest" or terrain == "plains" or terrain == "basin":
					return base.lerp(Color("#6b4a2b"), 0.22)
			"winter":
				if terrain == "ocean":
					return base.lerp(Color("#122330"), 0.18)
				if terrain != "desert":
					return base.lerp(Color("#6f7f8c"), 0.24)
			"summer":
				if terrain == "farmland":
					return base.lerp(Color("#6b7434"), 0.16)
				if terrain == "plains":
					return base.lerp(Color("#4c5732"), 0.15)
		return base

	# 国界线：只在与不同势力（或无主地、海洋）相邻的边上画粗线，内侧收进半个线宽，
	# 两国接壤时双方各占一侧，颜色互不覆盖。
	func _draw_borders(entries: Array, r_outer: float) -> void:
		var base_w := clampf(3.2 * zoom_level, 1.4, 5.0)
		for e_var in entries:
			var e: Dictionary = e_var
			var q := int(e.q)
			var r := int(e.r)
			var is_me := str(e.owner) == "player"
			var w := base_w * (1.6 if is_me else 1.0)
			var pts := build_hex_polygon(e.sc, r_outer - w * 0.5)
			for n in range(HexMapEngine.OFFSETS.size()):
				var off: Array = HexMapEngine.OFFSETS[n]
				var nb: Variant = hex_by_id.get(HexMapEngine.hex_id(q + int(off[0]), r + int(off[1])), null)
				var nb_owner := ""
				if nb is Dictionary and (nb as Dictionary).get("ownerId", null) != null:
					nb_owner = str((nb as Dictionary).ownerId)
				if nb_owner == str(e.owner):
					continue
				var i: int = NEIGHBOR_EDGE[n]
				if is_me:
					draw_line(pts[i], pts[(i + 1) % 6], Color(0.05, 0.04, 0.02, 0.85), w + 2.0, true)
				draw_line(pts[i], pts[(i + 1) % 6], e.color, w, true)
			if is_me and zoom_level >= 0.6:
				_draw_owner_flag(e.sc, r_outer)

	# 我方领土角标：六边形左上角的小金旗
	func _draw_owner_flag(sc: Vector2, r_outer: float) -> void:
		var z := _mark_px(zoom_level, 0.6, 2.0)
		var base := sc + Vector2(-r_outer * 0.50, -r_outer * 0.58 * lens.vertical_scale())
		var top := base + Vector2(0, -11.0 * z)
		draw_line(base, top, Color("#2a2010"), 2.2 * z, true)
		draw_line(base, top, IronTheme.BRONZE_BRIGHT, 1.2 * z, true)
		var flag := PackedVector2Array([top, top + Vector2(8.0 * z, 2.6 * z), top + Vector2(0, 5.2 * z)])
		draw_colored_polygon(flag, IronTheme.BRONZE_BRIGHT)
		draw_polyline(PackedVector2Array([flag[0], flag[1], flag[2], flag[0]]), Color("#2a2010"), 1.0, true)


	func _draw_landmark(terrain: String, sc: Vector2, is_visible_now: bool, detailed: bool) -> void:
		var z := zoom_level
		var p := sc + Vector2(0.0, -6.0 * z)
		var opacity := 0.90 if is_visible_now else 0.57
		if terrain == "mountain":
			var peak := p + Vector2(-3, -11) * z
			var left := p + Vector2(-16, 9) * z
			var right := p + Vector2(16, 9) * z
			var ridge := p + Vector2(6, 1) * z
			var shape := PackedVector2Array([left, peak, ridge, p + Vector2(9, -4) * z, right])
			draw_colored_polygon(shape, Color("#364052", opacity))
			draw_polyline(shape, Color("#a6b4cc", opacity), maxf(1.0, 1.4 * z), true)
			draw_colored_polygon(PackedVector2Array([peak, peak.lerp(ridge, 0.60), p + Vector2(-4, -4) * z, peak.lerp(left, 0.42)]), Color("#eef6ff", opacity))
			if detailed:
				draw_line(peak + Vector2(0, 2) * z, p + Vector2(3, 8) * z, Color("#17242f", opacity), maxf(1.0, z), true)
		else:
			var grass := Color("#aecb8e" if current_season != "winter" else "#b2c7c0", opacity * 0.83)
			# Low, widely spaced strokes read as open country rather than a ridge.
			draw_line(p + Vector2(-13, 5) * z, p + Vector2(13, 5) * z, grass, maxf(0.9, 1.05 * z), true)
			draw_polyline(PackedVector2Array([p + Vector2(-9, 0) * z, p + Vector2(-4, 3) * z, p + Vector2(-3, -3) * z, p + Vector2(-2, 3) * z, p + Vector2(3, 0) * z]), grass, maxf(0.8, z), true)
			if detailed:
				draw_line(p + Vector2(4, 2) * z, p + Vector2(10, -1) * z, grass, maxf(0.8, z), true)


	func _draw_atlas_glyph(terrain: String, sc: Vector2, is_visible_now: bool) -> void:
		var z := zoom_level
		var p := sc + Vector2(0, -4) * z
		var alpha := 0.74 if is_visible_now else 0.46
		var w := maxf(0.9, 1.05 * z)
		match terrain:
			"forest":
				var green := Color("#83b8a0", alpha)
				draw_colored_polygon(PackedVector2Array([p + Vector2(-13, 7) * z, p + Vector2(-6, -8) * z, p + Vector2(0, 7) * z]), green)
				draw_colored_polygon(PackedVector2Array([p + Vector2(-2, 7) * z, p + Vector2(5, -5) * z, p + Vector2(12, 7) * z]), green)
			"hills":
				draw_arc(p + Vector2(-5, 5) * z, 8.0 * z, PI, TAU, 9, Color("#bea58b", alpha), w, true)
				draw_arc(p + Vector2(8, 5) * z, 6.0 * z, PI, TAU, 7, Color("#bea58b", alpha), w, true)
			"farmland":
				for row in [-5.0, 0.0, 5.0]:
					draw_line(p + Vector2(-10, row + 3) * z, p + Vector2(10, row - 2) * z, Color("#d5c183", alpha), w, true)
			"basin":
				draw_arc(p, 10.0 * z, 0.20, PI - 0.20, 10, Color("#83c3aa", alpha), w, true)
			"tundra":
				for k in range(3):
					var ray := Vector2.from_angle(float(k) * PI / 3.0) * 8.0 * z
					draw_line(p - ray, p + ray, Color("#ccedfa", alpha), w, true)
			"swamp":
				draw_arc(p + Vector2(0, 3) * z, 7.0 * z, 0.0, TAU, 10, Color("#7bb5bc", alpha), w, true)
				draw_line(p + Vector2(7, -7) * z, p + Vector2(7, 1) * z, Color("#abc6a2", alpha), w, true)
			"desert":
				draw_polyline(PackedVector2Array([p + Vector2(-14, 5) * z, p + Vector2(-7, -1) * z, p + Vector2(0, 1) * z, p + Vector2(7, -3) * z, p + Vector2(14, 2) * z]), Color("#efc08a", alpha), w, true)
			"urban":
				var brick := Color("#d5a7a1", alpha)
				draw_rect(Rect2(p + Vector2(-11, -3) * z, Vector2(8, 10) * z), brick)
				draw_rect(Rect2(p + Vector2(0, -8) * z, Vector2(9, 15) * z), brick)


	func _draw_terrain_detail(hex: Dictionary, q: int, r: int, terrain: String, sc: Vector2, r_outer: float, is_visible_now: bool) -> void:
		if zoom_level < 0.48:
			return
		var z := zoom_level
		var alpha := 0.85 if is_visible_now else 0.45
		match terrain:
			"ocean":
				# 手绘波纹
				var wave_col := Color(0.45, 0.65, 0.82, 0.26 * alpha)
				var w_off := (_hex_rand01(q, r, 1) - 0.5) * 10.0 * z
				draw_arc(sc + Vector2(w_off, -4.0 * z), 8.5 * z, deg_to_rad(20), deg_to_rad(160), 8, wave_col, 1.1, true)
				draw_arc(sc + Vector2(-w_off * 0.7, 7.0 * z), 7.0 * z, deg_to_rad(200), deg_to_rad(340), 8, wave_col, 1.0, true)
			"forest":
				var leaf_col := Color("#1c3523")
				var hi_col := Color("#3a6342")
				if current_season == "autumn":
					leaf_col = Color("#6e3b1f")
					hi_col = Color("#b36c2e")
				elif current_season == "winter":
					leaf_col = Color("#2b3c42")
					hi_col = Color("#b8c8d4")
				leaf_col.a = 0.85 * alpha
				hi_col.a = 0.72 * alpha
				var tree_offsets: Array[Vector2] = [
					Vector2(-11.0 * z, -9.0 * z),
					Vector2(11.0 * z, -8.0 * z),
					Vector2(-13.0 * z, 6.0 * z),
					Vector2(12.0 * z, 7.0 * z),
				]
				for i in range(tree_offsets.size()):
					var tp: Vector2 = sc + tree_offsets[i] + Vector2((_hex_rand01(q, r, 30 + i) - 0.5) * 4.0 * z, 0)
					var ts := (4.8 + _hex_rand01(q, r, 40 + i) * 1.8) * z
					var top := tp + Vector2(0, -ts * 1.46)
					var shape := PackedVector2Array([
						top, tp + Vector2(ts * 0.52, -ts * 0.44), tp + Vector2(ts * 0.27, -ts * 0.48),
						tp + Vector2(ts * 0.95, ts * 0.58), tp + Vector2(-ts * 0.95, ts * 0.58),
						tp + Vector2(-ts * 0.27, -ts * 0.48), tp + Vector2(-ts * 0.52, -ts * 0.44),
					])
					draw_line(tp + Vector2(-ts * 1.0, ts * 0.69), tp + Vector2(ts * 1.08, ts * 0.69), Color(0.05, 0.12, 0.11, 0.42 * alpha), 1.35, true)
					draw_colored_polygon(shape, leaf_col)
					draw_polyline(PackedVector2Array([shape[6], top, shape[1], shape[2], shape[3]]), hi_col, 1.0, true)
			"hills":
				var hill_col := Color(0.72, 0.63, 0.47, 0.45 * alpha)
				var shade_col := Color(0.18, 0.15, 0.11, 0.38 * alpha)
				for i in range(2):
					var hc := sc + Vector2((-6.0 + float(i) * 12.0) * z, (4.0 - float(i) * 7.0) * z)
					draw_arc(hc, 8.5 * z, PI * 1.08, PI * 1.92, 10, hill_col, 1.4, true)
					draw_line(hc + Vector2(2.0 * z, -4.5 * z), hc + Vector2(5.5 * z, -1.0 * z), shade_col, 1.0, true)
			"tundra":
				var ice_col := Color(0.75, 0.84, 0.90, 0.42 * alpha)
				draw_line(sc + Vector2(-10.0 * z, -5.0 * z), sc + Vector2(-2.0 * z, -8.0 * z), ice_col, 1.1, true)
				draw_line(sc + Vector2(4.0 * z, 6.0 * z), sc + Vector2(12.0 * z, 3.0 * z), ice_col, 1.1, true)
				draw_arc(sc + Vector2(-7.0 * z, 7.0 * z), 5.0 * z, PI, TAU, 8, ice_col, 1.0, true)
			"swamp":
				var pool_col := Color(0.11, 0.18, 0.16, 0.70 * alpha)
				var reed_col := Color(0.48, 0.56, 0.36, 0.65 * alpha)
				var p1 := sc + Vector2(-7.0 * z, 6.0 * z)
				draw_arc(p1, 5.5 * z, 0, TAU, 10, pool_col, 2.2, true)
				for rx in [-10.0, -8.0, 9.0, 11.0]:
					var rp := sc + Vector2(rx * z, -3.0 * z)
					draw_line(rp, rp + Vector2(0, -6.5 * z), reed_col, 1.1, true)
			"desert":
				var dune_col := Color(0.84, 0.72, 0.48, 0.42 * alpha)
				draw_arc(sc + Vector2(-6.0 * z, -4.0 * z), 9.0 * z, PI * 1.1, PI * 1.85, 8, dune_col, 1.3, true)
				draw_arc(sc + Vector2(7.0 * z, 6.0 * z), 8.0 * z, PI * 0.1, PI * 0.85, 8, dune_col, 1.2, true)
			"farmland":
				var furrow_col := Color(0.78, 0.72, 0.36, 0.42 * alpha) if current_season != "winter" else Color(0.75, 0.82, 0.88, 0.35 * alpha)
				var rows := 1.0 if (q + r) % 2 == 0 else -1.0
				var field := PackedVector2Array([sc + Vector2(-15, -5 * rows) * z, sc + Vector2(9, -10 * rows) * z,
					sc + Vector2(15, 5 * rows) * z, sc + Vector2(-9, 10 * rows) * z])
				draw_colored_polygon(field, Color(0.21, 0.25, 0.14, 0.55 * alpha))
				for i in range(1, 5):
					var t := float(i) / 5.0
					draw_line(field[0].lerp(field[3], t), field[1].lerp(field[2], t), furrow_col, 1.2, true)
				var grain_col := Color(0.90, 0.78, 0.34, 0.55 * alpha)
				for j in range(3):
					var gx := (-8.0 + float(j) * 8.0) * z
					draw_circle(sc + Vector2(gx, -5.0 * z), 1.3 * z, grain_col)
			"basin":
				var rim_col := Color(0.56, 0.66, 0.54, 0.46 * alpha)
				var creek_col := Color(0.38, 0.62, 0.76, 0.52 * alpha)
				draw_arc(sc + Vector2(0, 2.0 * z), 13.5 * z, PI * 1.12, PI * 1.88, 12, rim_col, 1.5, true)
				draw_arc(sc + Vector2(0, -1.0 * z), 13.5 * z, PI * 0.15, PI * 0.85, 12, rim_col, 1.3, true)
				draw_line(sc + Vector2(-9.0 * z, 0), sc + Vector2(0, 2.0 * z), creek_col, 1.2, true)
				draw_line(sc + Vector2(0, 2.0 * z), sc + Vector2(9.0 * z, -1.5 * z), creek_col, 1.2, true)
			"urban":
				var roof_col := Color(0.76, 0.52, 0.38, 0.75 * alpha)
				var wall_col := Color(0.24, 0.21, 0.20, 0.85 * alpha)
				var rects := [
					Rect2(sc + Vector2(-12.0 * z, -7.0 * z), Vector2(8.0 * z, 6.0 * z)),
					Rect2(sc + Vector2(3.0 * z, -8.0 * z), Vector2(8.5 * z, 6.5 * z)),
					Rect2(sc + Vector2(-4.5 * z, 2.0 * z), Vector2(10.0 * z, 6.5 * z)),
				]
				for br in rects:
					draw_rect(br, roof_col, true)
					draw_rect(br, wall_col, false, 1.0)

	func _draw_player_unit_token(font_bold: Font, sc: Vector2, r_outer: float, my_legions: Array, is_sea: bool) -> void:
		var z := _mark_px(zoom_level, 0.72, 1.85)
		var total_size := 0
		var any_active := false
		var any_ready := false
		var any_forced := false
		var any_march := false
		var any_imp := false
		var any_air := false
		var lead_legion: Dictionary = my_legions[0]
		for l_var in my_legions:
			var l: Dictionary = l_var
			var sz := int(l.get("size", 0))
			total_size += sz
			if active_legion_ids.has(str(l.get("id", ""))):
				any_active = true
			if sz > 0 and HexMapEngine.legion_total_moves_left(l) > 0:
				any_ready = true
			if bool(l.get("forcedMarch", false)):
				any_forced = true
			if l.get("marchTargetHexId", null) != null:
				any_march = true
			if bool(l.get("isImperial", false)):
				any_imp = true
			if MilitaryEngine.is_pure_air_legion(l):
				any_air = true
			if sz > int(lead_legion.get("size", 0)):
				lead_legion = l

		if any_active:
			var ring_col := Color("#74c7ec") if active_legion_ids.size() > 1 else Color("#f8d98c")
			var ring_pts := _screen_hex(sc, maxf(10.0, r_outer - 2.5 * z))
			var ring_loop := ring_pts.duplicate()
			ring_loop.append(ring_pts[0])
			draw_polyline(ring_loop, ring_col, 2.4, true)

		var token_w := _mark_px(44.0 * z, 30.0, 62.0)
		var token_h := _mark_px(18.0 * z, 14.0, 26.0)
		var ty := (sc.y - token_h * 0.5) if is_sea else (sc.y + 1.5 * z)
		var rect := Rect2(sc.x - token_w * 0.5, ty, token_w, token_h)
		draw_rect(Rect2(rect.position + Vector2(1.5, 2.0), rect.size), Color(0.02, 0.02, 0.03, 0.65), true)

		var bg_col := Color("#1f4e73") if is_sea else (Color("#40311d") if any_imp else Color("#2c251c"))
		if total_size <= 0:
			bg_col = Color("#1e2329")
		var bd_col := Color("#74c7ec") if (is_sea or any_air) else (Color("#f5cb73") if any_active else (IronTheme.BRONZE_BRIGHT if any_imp else IronTheme.BRONZE))
		draw_rect(rect, bg_col, true)
		draw_rect(rect, bd_col, false, 2.0 if any_active else 1.4)

		# 左侧兵种图标（简化矢量）
		var icon_c := rect.position + Vector2(8.0 * z, token_h * 0.5)
		var icon_col := Color("#9ed4f5") if (is_sea or any_air) else IronTheme.BRONZE_BRIGHT
		_draw_unit_type_glyph(lead_legion, is_sea and not MilitaryEngine.is_pure_air_legion(lead_legion), icon_c, 3.6 * z, icon_col)

		# 中间兵力数
		var cnt_sz := _text_px(10.0 * z, 9, 14)
		var cnt_col := IronTheme.INK_PRIMARY if total_size > 0 else IronTheme.INK_MUTED
		_draw_centered_text(font_bold, Vector2(rect.position.x + token_w * 0.54, rect.position.y + token_h * 0.75), str(total_size), cnt_sz, cnt_col, false)

		# 右侧机动力/行军状态圆点
		var dot_pos := rect.position + Vector2(token_w - 5.5 * z, token_h * 0.5)
		var dot_col := Color("#556270")
		if any_forced:
			dot_col = Color("#e06c53")
		elif any_ready:
			dot_col = Color("#7bd88f")
		elif any_march:
			dot_col = Color("#63b3ed")
		draw_circle(dot_pos, 2.7 * z, dot_col)

		# 堆叠角标 ×N
		if my_legions.size() > 1:
			var badge_rect := Rect2(rect.position.x + token_w - 13.0 * z, rect.position.y - 8.0 * z, 15.0 * z, 10.5 * z)
			draw_rect(badge_rect, Color("#15191f"), true)
			draw_rect(badge_rect, IronTheme.BRONZE_BRIGHT, false, 1.0)
			_draw_centered_text(font_bold, Vector2(badge_rect.position.x + badge_rect.size.x * 0.5, badge_rect.position.y + 8.5 * z), "×%d" % my_legions.size(), _text_px(8.0 * z, 8, 11), IronTheme.BRONZE_BRIGHT, false)

	func _draw_unit_type_glyph(legion: Dictionary, is_sea: bool, pos: Vector2, s: float, col: Color) -> void:
		if is_sea:
			var sail := PackedVector2Array([pos + Vector2(0, -s), pos + Vector2(s * 0.9, s * 0.5), pos + Vector2(-s * 0.6, s * 0.5)])
			draw_colored_polygon(sail, col)
			return
		var units: Dictionary = legion.get("units", {})
		var best_type := "light_infantry"
		var best_cnt := -1
		for k in GameConstants.UNIT_TYPES:
			var c := int(units.get(k, 0))
			if c > best_cnt:
				best_cnt = c
				best_type = str(k)
		match best_type:
			"cavalry", "dragoon", "knight", "lancer":
				draw_line(pos + Vector2(-s * 0.8, s * 0.7), pos + Vector2(s * 0.8, -s * 0.7), col, 1.6, true)
				draw_circle(pos + Vector2(s * 0.5, -s * 0.4), s * 0.35, col)
			"archer":
				draw_arc(pos + Vector2(-s * 0.2, 0), s * 0.8, -PI * 0.45, PI * 0.45, 6, col, 1.4, true)
				draw_line(pos + Vector2(-s * 0.5, 0), pos + Vector2(s * 0.8, 0), col, 1.2, true)
			"mage", "special":
				var dia := PackedVector2Array([pos + Vector2(0, -s), pos + Vector2(s * 0.75, 0), pos + Vector2(0, s), pos + Vector2(-s * 0.75, 0)])
				draw_colored_polygon(dia, Color("#b893e6") if best_type == "mage" else col)
			"field_gun", "horse_gun", "canister_gun", "artillery":
				draw_line(pos + Vector2(-s * 0.3, s * 0.1), pos + Vector2(s * 0.9, -s * 0.6), col, 2.4, true)
				draw_circle(pos + Vector2(-s * 0.3, s * 0.35), s * 0.42, col)
			"griffin_rider", "steam_airship", "arcane_airship":
				draw_line(pos + Vector2(-s, -s * 0.35), pos, col, 1.5, true)
				draw_line(pos, pos + Vector2(s, -s * 0.35), col, 1.5, true)
				draw_line(pos, pos + Vector2(0, s * 0.7), col, 1.3, true)
			_:
				var shield := PackedVector2Array([pos + Vector2(-s * 0.65, -s * 0.75), pos + Vector2(s * 0.65, -s * 0.75), pos + Vector2(s * 0.55, s * 0.2), pos + Vector2(0, s * 0.85), pos + Vector2(-s * 0.55, s * 0.2)])
				draw_colored_polygon(shield, col)

	func _draw_routes(routes: Array, is_hover: bool) -> void:
		var ui := IronTheme.ui_scale
		for r_var in routes:
			if not (r_var is Dictionary):
				continue
			var r: Dictionary = r_var
			var pts_ids: Array = r.get("points", [])
			if pts_ids.size() < 2:
				continue
			var col: Color = r.get("color", Color("#63b3ed"))
			var danger: Array = r.get("danger", [])
			for i in range(pts_ids.size() - 1):
				var h1: Dictionary = hex_by_id.get(str(pts_ids[i]), {})
				var h2: Dictionary = hex_by_id.get(str(pts_ids[i + 1]), {})
				if h1.is_empty() or h2.is_empty():
					continue
				var p1 := world_to_screen(hex_to_world(int(h1.get("q", 0)), int(h1.get("r", 0))))
				var p2 := world_to_screen(hex_to_world(int(h2.get("q", 0)), int(h2.get("r", 0))))
				var tint := Color("#ff6854") if h2.id in danger else col
				if r.get("draft", false):
					draw_line(p1, p2, Color("#141d26cb"), 6.0 * ui, true)
					draw_line(p1, p2, tint, 2.6 * ui, true)
					var d := (p2 - p1).normalized()
					var mid := p1.lerp(p2, 0.55)
					var tip := minf(6.0 * ui, p1.distance_to(p2) * 0.24)
					draw_polyline(PackedVector2Array([mid + d.rotated(2.4) * tip, mid, mid + d.rotated(-2.4) * tip]), tint, 2.6 * ui, true)
				else:
					draw_dashed_line(p1, p2, tint, (2.4 if is_hover else 1.8) * ui, 6.0 * ui, true)
			var last_h: Dictionary = hex_by_id.get(str(pts_ids.back()), {})
			if not last_h.is_empty():
				var ep := world_to_screen(hex_to_world(int(last_h.get("q", 0)), int(last_h.get("r", 0))))
				if r.get("draft", false):
					draw_arc(ep, 10.0 * ui, 0, TAU, 28, col, 2.5 * ui, true)
				draw_circle(ep, (4.0 if is_hover else 3.2) * ui, col)

	# 月末位置写在格子下缘，与地名同一档缩放才显示。多条路线同格时合并。
	func _draw_month_marks(routes: Array) -> void:
		if zoom_level < PLACE_NAME_ZOOM * IronTheme.ui_scale:
			return
		var marks := {}
		for route: Dictionary in routes:
			for mark: Dictionary in route.get("marks", []):
				if not marks.has(mark.hexId):
					marks[mark.hexId] = {"text": mark.text, "color": route.color}
				elif not str(mark.text) in str(marks[mark.hexId].text):
					marks[mark.hexId].text += " / " + str(mark.text)
		var font := IronTheme.get_font(true)
		var font_size := _text_px(8.5 * zoom_level, 9, 17)
		for hid: String in marks:
			var tile: Dictionary = hex_by_id[hid]
			var text_size := font.get_string_size(marks[hid].text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			var spot := world_to_screen(hex_to_world(tile.q, tile.r))
			var occupied: bool = player_legions_by_hex.has(hid) or (vision_visible.has(hid) and legions_by_hex.has(hid))
			# 有驻军时再下移一些，不压住兵棋。
			var center := spot + Vector2(0, HEX_SIZE * (0.80 if occupied else 0.66) * zoom_level)
			var rect := Rect2(center - Vector2(text_size.x * 0.5 + IronTheme.px(4.0), font_size * 0.66), Vector2(text_size.x + IronTheme.px(8.0), font_size * 1.32))
			draw_rect(rect, Color(0.08, 0.11, 0.15, 0.88), true)
			draw_rect(rect, Color(marks[hid].color, 0.8), false, 1.0)
			_draw_centered_text(font, center + Vector2(0, font_size * 0.36), marks[hid].text, font_size, marks[hid].color, false)

	func _draw_trade_port_anchor(sc: Vector2, r_outer: float) -> void:
		var z := _mark_px(zoom_level, 0.6, 2.0)
		var pos := sc + Vector2(r_outer * 0.44, -r_outer * 0.48)
		draw_line(pos + Vector2(0, -5.0 * z), pos + Vector2(0, 4.5 * z), Color("#8fd0f5"), 1.6 * z, true)
		draw_line(pos + Vector2(-3.5 * z, -2.5 * z), pos + Vector2(3.5 * z, -2.5 * z), Color("#8fd0f5"), 1.3 * z, true)
		draw_arc(pos + Vector2(0, 1.5 * z), 4.2 * z, 0.15, PI - 0.15, 8, Color("#8fd0f5"), 1.4 * z, true)

	func _draw_node_emblem(ntype: String, pos: Vector2, z: float, is_visible_now: bool) -> void:
		var col := IronTheme.BRONZE_BRIGHT if is_visible_now else IronTheme.INK_SECONDARY
		var s := 4.2 * z
		match ntype:
			"manor_seat", "city":
				# 王冠/城堡轮廓
				var pts := PackedVector2Array([
					pos + Vector2(-s, s * 0.5),
					pos + Vector2(-s, -s * 0.4),
					pos + Vector2(-s * 0.4, 0),
					pos + Vector2(0, -s * 0.7),
					pos + Vector2(s * 0.4, 0),
					pos + Vector2(s, -s * 0.4),
					pos + Vector2(s, s * 0.5),
				])
				draw_colored_polygon(pts, col)
			"iron_mine", "gold_mine", "silver_mine", "stone_quarry", "mana_crystal":
				var dia := PackedVector2Array([
					pos + Vector2(0, -s * 0.85),
					pos + Vector2(s * 0.75, 0),
					pos + Vector2(0, s * 0.85),
					pos + Vector2(-s * 0.75, 0),
				])
				draw_colored_polygon(dia, Color("#b292d8") if ntype == "mana_crystal" else col)
			"fortress":
				draw_rect(Rect2(pos - Vector2(s * 0.7, s * 0.6), Vector2(s * 1.4, s * 1.2)), col, false, 1.3)
			"port":
				draw_arc(pos, s * 0.65, 0.2, PI - 0.2, 8, Color("#80a6c7"), 1.3, true)
				draw_line(pos + Vector2(0, -s * 0.7), pos + Vector2(0, s * 0.65), Color("#80a6c7"), 1.3, true)
			"ancient_ruin":
				draw_arc(pos + Vector2(0, s * 0.2), s * 0.7, PI, TAU, 8, Color("#b292d8"), 1.3, true)


var _state: Dictionary = {}
var _nav: Dictionary = {}
var _scout_routes: Dictionary = {}
var _control_targets: Dictionary = {}
var _player_legions: Dictionary = {}
var _unit_chips: Array[Dictionary] = []
var _selected_hex_id: String = ""
var _active_legion_id: String = ""
var _plan_button: Button
var _order_panel: PanelContainer
var _order_label: Label
var _order_detail: Label
var _order_accept: Button
var _order_close: Button
var _planning := false
var _destination := ""
var _waypoints: Array[String] = []
var _order_undo: Button
var _return_button: Button
var _return_view := {}
var _return_target := ""
var _colonists_active := false
var _colony_button: Button
var _colony_target := ""
var _regions := {}
var _cut_off := {}
var _sea_risk := {}
var _route_id := ""
var _active_scout_id: String = ""
var _selected_legion_ids: Array[String] = []
var _custom_district_name: String = ""
var _active_fleet_id := ""
var _naval_controls: NavalControls
var _sea_order := ""
var _breakout := {}
var _landing_ids: Array = []

var _layer_select: OptionButton
var _view_menu: MenuButton
var _layer_legend: HFlowContainer
var _layer_legend_panel: PanelContainer
var _map_layer := "political"
const MAP_USER_SETTINGS := preload("res://scripts/services/user_settings.gd")
var _map_shortcuts: Dictionary = MAP_USER_SETTINGS.default_map_shortcuts()
var _next_legion_button: Button
var _legion_box: HFlowContainer
var _legion_roster_panel: PanelContainer
var _legion_chips_box: VBoxContainer
var _canvas: HexCanvas
var _foreign_hex_menu: PopupMenu
var _context_hex_id := ""
var _context_faction_id := ""
var _drawer_body: VBoxContainer
var _drawer_hex_id := ""
var _office_prefs := {}
var _world_moves_box: VBoxContainer
var _map_overlays: VBoxContainer
var _map_toolbar: PanelContainer
var _map_drawer: PanelContainer
var _drawer_external := false
var _map_moves: PanelContainer
var _world_moves_button: Button
var _world_moves_revision: Array = []
var _hud_insets := Vector4.ZERO
var _tile_hover_panel: PanelContainer
var _hud_cards: Array[Control] = []
var _tile_hover_title: Label
var _tile_hover_summary: Label
var _tile_hover_detail: Label
var _tile_hover_ring: Control
var _tile_hover_tween: Tween
var _tile_hover_id := ""
var _tile_hover_phase := 0
var _unit_reference_overlay: Control
var _unit_reference_panel: PanelContainer
var _unit_reference_body: VBoxContainer
var _unit_reference_source: Button


func set_map_shortcuts(bindings: Dictionary) -> void:
	_map_shortcuts = MAP_USER_SETTINGS.sanitize_map_shortcuts(bindings)
	_update_shortcut_labels()


func _shortcut_label(action: String) -> String:
	return MAP_USER_SETTINGS.map_shortcut_label(int(_map_shortcuts[action]))


func _update_shortcut_labels() -> void:
	if is_instance_valid(_layer_select):
		_layer_select.tooltip_text = "切换地图图层\n滚轮或 %s/%s 缩放，向下滚动可查看全图，%s 复位视角" % [_shortcut_label("mapZoomIn"), _shortcut_label("mapZoomOut"), _shortcut_label("mapResetView")]
		if not _state.get("observer", false):
			_layer_select.tooltip_text += "\nWASD 或方向键移动镜头，可长按"
		if OS.get_name() == "macOS":
			_layer_select.tooltip_text += "\n触控板：双指捏合或张开缩放，双指滑动平移"
	if is_instance_valid(_next_legion_button):
		_next_legion_button.text = "下一待命 (%s)" % _shortcut_label("mapNextLegion")


func set_hud_insets(left: float, top: float, right: float, bottom: float) -> void:
	_hud_insets = Vector4(maxf(0.0, left), maxf(0.0, top), maxf(0.0, right), maxf(0.0, bottom))
	_layout_map_overlays()


# 战役浮窗直接承载地图原有的详情和编组控件，独立地图沿用内部布局。
func attach_details_to(target: Container) -> void:
	if not is_instance_valid(target) or not is_instance_valid(_map_drawer):
		return
	_drawer_external = true
	# 战役取消常驻宽边栏后，近景多显示两列地块。独立地图和看海维持原有取景。
	_canvas.close_width_hexes = CLOSE_WIDTH_HEXES + 2.0
	_map_drawer.add_theme_stylebox_override("panel", IronTheme.make_box(Color(IronTheme.BG_PANEL, 0.95), IronTheme.BRONZE_BORDER, 6, 1, 10, 8))
	if _map_drawer.get_parent() != target:
		_map_drawer.reparent(target, false)
	_map_drawer.custom_minimum_size.x = 0.0
	_map_drawer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_drawer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_layout_map_overlays()


func attach_legions_to(target: Container) -> void:
	if not is_instance_valid(target) or not is_instance_valid(_legion_roster_panel):
		return
	if _legion_roster_panel.get_parent() != target:
		_legion_roster_panel.reparent(target, false)
	_legion_roster_panel.add_theme_stylebox_override("panel", IronTheme.make_box(Color(IronTheme.BG_PANEL, 0.95), IronTheme.BRONZE_BORDER, 6, 1, 8, 8))
	_legion_roster_panel.show()


# 让悬浮卡避让路线预览和专题图例。地图内部变化不要求主场景重新生成界面。
func watch_overlay_layout(callback: Callable, cards: Array[Control]) -> void:
	_hud_cards = cards
	_drawer_body.minimum_size_changed.connect(callback)
	for panel: Control in [_map_toolbar, _order_panel, _layer_legend_panel]:
		panel.resized.connect(callback)
		panel.visibility_changed.connect(callback)


func detail_content_height() -> float:
	return _drawer_body.get_combined_minimum_size().y


func overlay_margins() -> Vector2:
	var top := _map_toolbar.get_global_rect().end.y
	if _order_panel.is_visible_in_tree():
		top = _order_panel.get_global_rect().end.y
	var bottom := _layer_legend_panel.size.y + IronTheme.px(8) if _layer_legend_panel.is_visible_in_tree() else 0.0
	return Vector2(top, bottom)


func _layout_map_overlays() -> void:
	if not is_instance_valid(_map_overlays) or not is_instance_valid(_map_moves):
		return
	var left := minf(_hud_insets.x, size.x * 0.26)
	var right := minf(_hud_insets.z, size.x * 0.30)
	var top := minf(_hud_insets.y, size.y * 0.25)
	var bottom := minf(_hud_insets.w, size.y * 0.25)
	UiScaler.keep_minimum(_order_panel)
	_order_panel.custom_minimum_size.x = clampf(size.x - left - right - IronTheme.px(16.0), IronTheme.px(220.0), IronTheme.px(590.0))
	_map_overlays.offset_left = left + 8.0
	_map_overlays.offset_top = top + 7.0
	_map_overlays.offset_right = -right - 8.0
	_map_overlays.offset_bottom = -bottom - 7.0
	_canvas.set_focus_insets(Vector4(left + 8.0, top + _map_toolbar.size.y + 16.0, right + (0.0 if _drawer_external or not _map_drawer.visible else _map_drawer.size.x) + 14.0, bottom + 14.0))
	if is_instance_valid(_world_moves_button):
		var button_size := _world_moves_button.get_combined_minimum_size()
		_world_moves_button.size = button_size
		_world_moves_button.position = Vector2(maxf(8.0, size.x - right - 8.0 - button_size.x), top + 7.0)
	if _map_moves.visible:
		_place_world_moves.call_deferred()
	if _tile_hover_phase > 0:
		_place_tile_hover.call_deferred()

func _hud_style(fill: Color, border: Color, radius: int, margin_x: int, margin_y: int) -> StyleBoxFlat:
	return IronTheme.make_box(Color(fill, 0.83), Color(border, 0.77), radius, 1, margin_x, margin_y)


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	_build_ui()
	_build_foreign_hex_menu()
	_build_tile_hover()
	_build_unit_reference_popup()
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			_canvas.stop_motion()
			_canvas.clear_hover()
			_clear_tile_hover()
			_foreign_hex_menu.hide()
			_set_world_moves_open(false)
			_hide_unit_reference()
	)


func _build_ui() -> void:
	_canvas = HexCanvas.new()
	_canvas.custom_minimum_size = Vector2.ZERO
	_canvas.hex_left_clicked.connect(_on_left_clicked)
	_canvas.vessel_clicked.connect(_on_left_clicked)
	_canvas.hex_right_clicked.connect(_on_right_clicked)
	_canvas.hex_hover_changed.connect(_on_hover_changed)
	_canvas.view_moved.connect(_expire_return_view)
	add_child(_canvas)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 金边固定在屏幕上，独立于随镜头平移的地形与图案。
	var border := Control.new()
	border.name = "ChartBorder"
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(border)
	border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(border.queue_redraw)
	border.draw.connect(func() -> void:
		if _canvas.art != null and _canvas.art.visible:
			_canvas.art.illuminate(border, _canvas.focus_rect(), 1.0 - 0.14 * _canvas.lens.blend)
	)

	var root := VBoxContainer.new()
	_map_overlays = root
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	# 两组独立悬浮按钮，中间区域仍可直接操作地图。
	var toolbar_row := HBoxContainer.new()
	toolbar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toolbar_row)

	var toolbar_panel := PanelContainer.new()
	toolbar_panel.name = "MapLayerToolbar"
	_map_toolbar = toolbar_panel
	toolbar_panel.add_theme_stylebox_override("panel", _hud_style(IronTheme.BG_PANEL, IronTheme.BORDER, 5, 5, 4))
	toolbar_row.add_child(toolbar_panel)
	_layer_select = OptionButton.new()
	_layer_select.name = "MapLayerSelect"
	_layer_select.get_popup().about_to_popup.connect(stop_camera_motion)
	_layer_select.fit_to_longest_item = true
	for i in range(MAP_LAYERS.size()):
		var layer_def: Array = MAP_LAYERS[i]
		_layer_select.add_item(str(layer_def[1]), i)
		_layer_select.set_item_tooltip(i, str(layer_def[2]))
	_layer_select.item_selected.connect(func(index: int) -> void: _set_map_layer(str((MAP_LAYERS[_layer_select.get_item_id(index)] as Array)[0])))
	IronTheme.style_button(_layer_select, "default", true)
	var selectors := HBoxContainer.new()
	toolbar_panel.add_child(selectors)
	selectors.add_child(_layer_select)
	var mode := MenuButton.new()
	_view_menu = mode
	mode.name = "CampaignView"
	mode.text = "视角 ▾"
	mode.tooltip_text = "WASD 或方向键移动地图，可按住连续移动。滚轮拉近进入沙盘，拉远返回舆图。"
	mode.about_to_popup.connect(stop_camera_motion)
	IronTheme.style_button(mode, "default", true)
	selectors.add_child(mode)
	var popup := mode.get_popup()
	popup.add_item("舆图    1", 0)
	popup.add_item("沙盘    2", 1)
	popup.add_check_item("纯 2D    F", 2)
	popup.add_check_item("过渡云    C", 3)
	popup.add_check_item("地图格线    G", 4)
	popup.add_check_item("海图动效", 5)
	popup.add_item("海图见闻", 6)
	popup.about_to_popup.connect(func() -> void:
		popup.set_item_checked(2, _canvas.lens.flat_only)
		popup.set_item_checked(3, _canvas.lens.cloud_enabled)
		popup.set_item_checked(4, _canvas.grid_on)
		popup.set_item_checked(5, _canvas.art != null and _canvas.art.sea.motion_enabled)
	)
	popup.id_pressed.connect(func(id: int) -> void:
		if id == 5:
			if _canvas.art != null:
				_canvas.art.sea.motion_enabled = not _canvas.art.sea.motion_enabled
			return
		if id == 6:
			_show_sea_book({}, null)
			return
		_switch_view(["overview", "relief", "flat", "cloud", "grid"][id])
	)

	_colony_button = Button.new()
	_colony_button.name = "LocateColonists"
	_colony_button.hide()
	_colony_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_colony_button.pressed.connect(_locate_colony)
	toolbar_row.add_child(_colony_button)

	_return_button = Button.new()
	_return_button.name = "ReturnView"
	_return_button.text = "返回原视角"
	_return_button.tooltip_text = "回到定位前的位置和缩放\n移开所定位的地块后不再保留"
	_return_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_return_button.pressed.connect(_go_back_view)
	IronTheme.style_button(_return_button, "default", true)
	toolbar_row.add_child(_return_button)
	_return_button.hide()

	_build_orders(toolbar_row, root)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar_row.add_child(spacer)
	_world_moves_button = Button.new()
	_world_moves_button.name = "WorldMovesButton"
	_world_moves_button.text = "动态 ▾"
	_world_moves_button.tooltip_text = "打开本月世界势力动态"
	_world_moves_button.toggle_mode = true
	_world_moves_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_world_moves_button.toggled.connect(_set_world_moves_open)
	IronTheme.style_button(_world_moves_button, "default", true)
	add_child(_world_moves_button)

	_legion_roster_panel = PanelContainer.new()
	_legion_roster_panel.name = "LegionRoster"
	_legion_roster_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_legion_roster_panel.add_theme_stylebox_override("panel", _hud_style(IronTheme.BG_PANEL, IronTheme.BORDER_STRONG, 5, 8, 8))
	add_child(_legion_roster_panel)
	_legion_roster_panel.hide()
	var roster_scroll := ScrollContainer.new()
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_legion_roster_panel.add_child(roster_scroll)
	var roster_content := VBoxContainer.new()
	roster_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_content.add_theme_constant_override("separation", 8)
	roster_scroll.add_child(roster_content)
	roster_content.add_child(IronTheme.make_label("勾选编组，点击军团定位。", 11, IronTheme.INK_SECONDARY, false, true))
	_legion_box = HFlowContainer.new()
	_legion_box.add_theme_constant_override("h_separation", 5)
	_legion_box.add_theme_constant_override("v_separation", 4)
	roster_content.add_child(_legion_box)
	_legion_chips_box = VBoxContainer.new()
	_legion_chips_box.add_theme_constant_override("separation", 6)
	roster_content.add_child(_legion_chips_box)
	# 中间主工作区（左画布 + 右侧详情）
	var work := HBoxContainer.new()
	work.mouse_filter = Control.MOUSE_FILTER_IGNORE
	work.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	work.size_flags_vertical = Control.SIZE_EXPAND_FILL
	work.add_theme_constant_override("separation", 8)
	root.add_child(work)

	var left_col := VBoxContainer.new()
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 5)
	work.add_child(left_col)

	var open_map := Control.new()
	open_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	open_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_child(open_map)

	# 专题图层图例浮在地图左下角，政治图层不显示。
	_layer_legend_panel = PanelContainer.new()
	_layer_legend_panel.name = "MapLayerLegend"
	_layer_legend_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer_legend_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_layer_legend_panel.add_theme_stylebox_override("panel", _hud_style(IronTheme.BG_PANEL, IronTheme.BORDER, 5, 8, 5))
	left_col.add_child(_layer_legend_panel)
	_layer_legend_panel.hide()
	_layer_legend = HFlowContainer.new()
	_layer_legend.custom_minimum_size = Vector2(240, 0)
	_layer_legend.add_theme_constant_override("h_separation", 10)
	_layer_legend.add_theme_constant_override("v_separation", 2)
	_layer_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer_legend_panel.add_child(_layer_legend)

	# 右侧地块详情与指令栏
	var drawer_panel := PanelContainer.new()
	_map_drawer = drawer_panel
	drawer_panel.custom_minimum_size = Vector2(210, 0)
	drawer_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	drawer_panel.add_theme_stylebox_override("panel", _hud_style(IronTheme.BG_PANEL, IronTheme.BORDER_STRONG, 5, 10, 8))
	work.add_child(drawer_panel)

	var drawer_scroll := ScrollContainer.new()
	drawer_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drawer_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	drawer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	drawer_panel.add_child(drawer_scroll)

	_drawer_body = VBoxContainer.new()
	_drawer_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drawer_body.add_theme_constant_override("separation", 8)
	drawer_scroll.add_child(_drawer_body)

	# 世界动态按需在右上角展开，不占用底部地图空间。
	var moves_panel := PanelContainer.new()
	_map_moves = moves_panel
	moves_panel.name = "WorldMovesPopup"
	moves_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	moves_panel.add_theme_stylebox_override("panel", IronTheme.make_box(Color(0.052, 0.080, 0.105, 0.96), Color(0.37, 0.51, 0.55, 0.82), 10, 1, 12, 10))
	add_child(moves_panel)
	moves_panel.hide()

	_world_moves_box = VBoxContainer.new()
	_world_moves_box.add_theme_constant_override("separation", 6)
	moves_panel.add_child(_world_moves_box)

	resized.connect(_layout_map_overlays)
	for panel: Control in [toolbar_panel, drawer_panel]:
		panel.resized.connect(_layout_map_overlays)
	_update_shortcut_labels()
	_layout_map_overlays()


func _build_orders(toolbar: HBoxContainer, root: VBoxContainer) -> void:
	_plan_button = Button.new()
	_plan_button.name = "PlanMarch"
	_plan_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_plan_button.tooltip_text = "点选目的地，预览路线后自动逐月行军。遇敌或道路受阻时暂停。\nShift+右键地图可依次加入途经点。"
	_plan_button.pressed.connect(func() -> void:
		if _planning: _close_order()
		else: _preview_order("")
	)
	toolbar.add_child(_plan_button)
	_plan_button.hide()
	_order_panel = PanelContainer.new()
	_order_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_order_panel.name = "MapOrder"
	_order_panel.add_theme_stylebox_override("panel", _hud_style(IronTheme.BG_PANEL, IronTheme.BRONZE_BORDER, 6, 10, 7))
	root.add_child(_order_panel)
	_order_panel.hide()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_order_panel.add_child(row)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(body)
	_order_label = IronTheme.make_label("", 13, IronTheme.BRONZE_BRIGHT, true, true)
	_order_detail = IronTheme.make_label("", 12, IronTheme.INK_SECONDARY, false, true)
	body.add_child(_order_label)
	body.add_child(_order_detail)
	_order_accept = Button.new()
	_order_accept.name = "ConfirmMarch"
	_order_accept.text = "确认行军"
	_order_accept.tooltip_text = "再次右键目的地或按 Enter 也可确认"
	IronTheme.style_button(_order_accept, "primary", true)
	_order_accept.pressed.connect(_confirm_order)
	_order_undo = Button.new()
	_order_undo.name = "UndoWaypoint"
	_order_undo.text = "撤销途经点"
	_order_undo.tooltip_text = "移除最后一个途经点，也可按 Backspace"
	IronTheme.style_button(_order_undo, "ghost", true)
	_order_undo.pressed.connect(_undo_waypoint)
	_order_close = Button.new()
	_order_close.name = "CloseOrder"
	IronTheme.style_button(_order_close, "ghost", true)
	_order_close.pressed.connect(func() -> void:
		if _planning or not _canvas.trade_block.is_empty(): _close_order()
		else: action_requested.emit(_order_action("CANCEL_MARCH"))
	)
	for btn: Button in [_order_accept, _order_undo, _order_close]:
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(btn)


func _order_action(type: String) -> Dictionary:
	if not _active_fleet_id.is_empty():
		return {"type":"CANCEL_SAIL" if type == "CANCEL_MARCH" else "SAIL_FLEET", "fleetId":_active_fleet_id}
	if _colonists_active:
		return {"type":type, "unitKind":"colonists", "unitId":"colonists"}
	if not _active_scout_id.is_empty():
		return {"type":type, "unitKind":"scout", "unitId":_active_scout_id}
	return {"type":type, "unitKind":"legion", "unitId":_active_legion_id}


func _order_unit() -> Dictionary:
	if not _active_fleet_id.is_empty(): return _active_fleet()
	if _colonists_active: return _state.get("colonists", {})
	if not _active_scout_id.is_empty(): return GameConstants.lookup(_state.scouts, _active_scout_id)
	if _selected_legion_ids.size() != 1: return {}
	return GameConstants.lookup(_state.legions, _active_legion_id)


func _target_label(hid: String) -> String:
	var tile: Dictionary = _canvas.hex_by_id[hid]
	var title: String = tile.name if tile.explored or _canvas.vision_visible.has(hid) else "未探索地块"
	return "%s (%d, %d)" % [title, tile.q, tile.r]


func _show_order(title: String, detail: String, close: String, confirm := false, tip := "") -> void:
	_order_label.text = title
	_order_detail.text = detail
	_order_detail.visible = not detail.is_empty()
	_order_close.text = close
	_order_close.tooltip_text = "左键点别处或按 Esc 也可退出，草案不保存" if _planning else ""
	_order_accept.visible = confirm
	_order_undo.visible = _planning and not _waypoints.is_empty()
	_order_panel.tooltip_text = tip
	_order_panel.show()
	_canvas.clear_hover()
	_canvas.queue_redraw()


func _close_order() -> void:
	_planning = false
	_sea_order = ""
	_breakout = {}
	_landing_ids = []
	_canvas.sea_targets.clear()
	_order_accept.text = "确认行军"
	_destination = ""
	_waypoints.clear()
	_clear_draft()
	_canvas.trade_block = ""
	_order_panel.hide()
	_plan_button.hide()
	var unit := _order_unit()
	if not unit.is_empty() and not _on_escort(unit):
		var path: Array = unit.get("march", [])
		var sailing := unit.has("ships")
		_order_accept.text = "确认航行" if sailing else "确认行军"
		var route_name := "航线" if sailing else "路线"
		_plan_button.text = ("规划" if path.is_empty() else "更改") + route_name
		IronTheme.style_button(_plan_button, "steel", true)
		_plan_button.show()
		if not path.is_empty():
			var verb := "航行" if sailing else "行军"
			_show_order("%s  →  %s" % [unit.get("name", "殖民队"), _target_label(path.back())], "自动%s中 · 剩余 %d 格 · 预计%s抵达 · 遇敌或受阻时停止" % [verb, path.size(), _eta_text(_march_stops(unit, path).back().months)], "停止" + verb, false, _terrain_text(unit, path).tip)
	_canvas.queue_redraw()


func _clear_draft() -> void:
	_canvas.draft_route = []
	_canvas.draft_waypoints = []
	_canvas.draft_marks = []
	_canvas.draft_danger = []


func _eta_text(months: int) -> String:
	return "本月" if months <= 1 else ("下月" if months == 2 else "%d 个月后" % (months - 1))


func _march_stops(unit: Dictionary, path: Array) -> Array:
	if unit.has("ships"):
		var stops := []
		var month := 1
		var moves := int(unit.movesLeft)
		for i in path.size():
			if moves <= 0:
				month += 1
				moves = Navy.speed(unit)
			moves -= 1
			if moves == 0 or i == path.size() - 1:
				stops.append({"hexId":path[i], "months":month})
		return stops
	var kind := "legion" if unit.has("units") else ("colonists" if unit.has("people") else "scout")
	return TurnEngine.March.stops(_state, kind, unit, path, _canvas.hex_by_id)


func _month_marks(stops: Array) -> Array:
	return stops.map(func(stop: Dictionary) -> Dictionary:
		var ahead := int(stop.months) - 1
		return {"hexId": stop.hexId, "text": "%d月末" % ((int(_state.month) + ahead - 1) % 12 + 1) if ahead < 12 else "%d个月后" % ahead})


# 途经地形只报军团在该地形交战时的既有修正，逐项构成放进悬停提示。
func _terrain_text(unit: Dictionary, path: Array) -> Dictionary:
	if not unit.has("units"): return {"line": "", "tip": ""}
	var notes := TurnEngine.March.terrain_notes(_state, unit, path, _canvas.hex_by_id, _canvas.vision_visible)
	var brief: Array[String] = []
	var tip: Array[String] = ["在沿途地形交战时，本军团的战力修正（攻守相同，非胜率）"]
	for note: Dictionary in notes.known:
		var label := ActionPreview._terrain_label(note.terrain)
		var race := " · 种族 %+d%%" % note.racePct if note.racePct != 0 else ""
		if note.pct != 0 or note.racePct != 0:
			brief.append(label + (" %+d%%" % note.pct if note.pct != 0 else "") + ("（种族 %+d%%）" % note.racePct if note.racePct != 0 else ""))
		var units := ActionPreview._format_terrain_units(_state, note.bonuses + note.penalties)
		tip.append("%s %d 格：%s%s%s" % [label, note.tiles, "兵种 %+d%%" % note.pct if note.pct != 0 else "兵种无修正", "（%s）" % units if not units.is_empty() else "", race])
	if notes.unknown > 0: tip.append("未探明 %d 格：地形未知" % notes.unknown)
	if tip.size() == 1: return {"line": "", "tip": ""}
	var line := ""
	if not brief.is_empty(): line = "沿途交战修正：" + "、".join(brief)
	elif not notes.known.is_empty(): line = "沿途地形对该军团无明显利弊"
	return {"line": line, "tip": "\n".join(tip)}


func _preview_path(hid: String, via: Array) -> Dictionary:
	if _active_fleet_id.is_empty():
		var order := _order_action("PLAN_MARCH")
		return TurnEngine.preview_march(_state, order.unitKind, order.unitId, hid, via, _nav)
	var fleet := _active_fleet()
	var preview := Ops.route(_state, fleet, hid, via, _nav)
	if preview.has("error"): return preview
	if preview.path.is_empty(): return {"error":"舰队已在此处"}
	preview.stops = _march_stops(fleet, preview.path)
	preview.months = preview.stops.back().months
	return preview


# hid 为空时等待点选目的地，已加入的途经点继续保留。
func _preview_order(hid: String) -> void:
	if _sea_order == "breakout":
		_close_order()
		return
	if not _sea_order.is_empty():
		_preview_sea_order(hid)
		return
	var unit := _order_unit()
	if unit.is_empty(): return
	_planning = true
	_plan_button.text = "退出规划"
	IronTheme.style_button(_plan_button, "selected", true)
	_destination = ""
	_clear_draft()
	var name_text: String = unit.get("name", "殖民队")
	if hid == unit.hexId and _waypoints.is_empty(): hid = ""
	# 直接右键最后一个途经点，就以它为目的地。
	if not _waypoints.is_empty() and hid == _waypoints.back(): _waypoints.pop_back()
	var preview := {}
	if not hid.is_empty():
		preview = _preview_path(hid, _waypoints)
	var error := str(preview.get("error", ""))
	if hid.is_empty() or not error.is_empty():
		if not _waypoints.is_empty():
			_draw_draft(unit, _preview_path(_waypoints.back(), _waypoints.slice(0, -1)))
		if not error.is_empty():
			_show_order(name_text + " · 无法前往", error + "。可另选目的地。", "取消")
		elif _waypoints.is_empty():
			_show_order(name_text + " · 请点选目的地", "左键或右键选点，Shift+右键加途经点，拖动地图查看远方。", "取消")
		else:
			_show_order("%s · 已设 %d 个途经点，请点选目的地" % [name_text, _waypoints.size()], "Shift+右键继续加途经点 · Backspace 撤销上一个", "取消")
		return
	_destination = hid
	_draw_draft(unit, preview)
	var via := "（经 %d 处）" % _waypoints.size() if not _waypoints.is_empty() else ""
	var title := "预览：%s  →  %s%s · %d 格 · 预计%s抵达 [未确认]" % [name_text, _target_label(hid), via, preview.path.size(), _eta_text(preview.months)]
	var detail := "遇敌或受阻时停止"
	if unit.has("ships"):
		var aboard := 0
		for army: Dictionary in Navy.passengers(_state, unit):
			aboard += int(army.size)
		var risk := str(preview.get("risk", ""))
		if risk.is_empty():
			risk = "已知航段未发现敌舰"
		detail = "%d 艘 · 载兵 %d 人 · %s" % [unit.ships.size(), aboard, risk]
		if preview.path.any(func(id: String) -> bool: return not _canvas.vision_visible.has(id)):
			detail += " · 途经视野外"
		if not preview.danger.is_empty():
			detail += "\n遭遇敌舰将自动交战。" + ("沉船时该船上的士兵全部阵亡。" if aboard > 0 else "")
		if unit.get("tactic") == "fire_attack":
			detail += "\n已选火攻，交战将消耗 1 艘火攻船。"
		if unit.get("patrolling", false) or unit.get("blockadeHexId", "") != "":
			detail += "\n启航会解除现有巡逻或封锁。"
		if Navy.port(_state, hid, "player", _canvas.hex_by_id):
			_order_accept.text = "确认入港"
		else:
			_order_accept.text = "确认航行"
	if _colonists_active:
		var tile: Dictionary = _canvas.hex_by_id[hid]
		var construction := "届时建点需 %d 个月" % TerritoryEngine.colony_months(preview.people)
		if preview.people < TerritoryEngine.SETTLE_MIN: construction = "人数不足，无法建点"
		elif not tile.explored: construction = "建点需先探明目标"
		elif tile.terrain == "ocean": construction = "须登陆后建点"
		elif tile.ownerId != null: construction = "须在无主地建点"
		detail = "预计损失 %d 人，余 %d 人 · %s · " % [unit.people - preview.people, preview.people, construction] + detail
		if preview.has("portName"):
			detail += "\n抵达%s后停步，请点「集结入海」租民船（%d 金）。" % [preview.portName, preview.fare]
		if not str(preview.get("seaRisk", "")).is_empty():
			detail += "\n" + str(preview.seaRisk)
		if tile.terrain != "ocean" and _canvas.vision_visible.has(hid) and not Navy.port(_state, hid, "player", _canvas.hex_by_id):
			var previous: String = preview.path[-2] if preview.path.size() > 1 else unit.hexId
			if _canvas.hex_by_id[previous].terrain == "ocean":
				detail += " 此地暂不能再次出海。"
	if preview.get("uncertain", false): detail += " · 途经视野外"
	var terrain := _terrain_text(unit, preview.path)
	if not str(terrain.line).is_empty(): detail = "%s\n%s" % [terrain.line, detail]
	detail += "\n再次右键目的地或按 Enter 确认 · Shift+右键加途经点"
	_show_order(title, detail, "取消", true, terrain.tip)


func _draw_draft(unit: Dictionary, preview: Dictionary) -> void:
	_canvas.draft_waypoints = _waypoints.duplicate()
	if preview.has("path"):
		_canvas.draft_route = [unit.hexId] + preview.path
		_canvas.draft_marks = _month_marks(preview.stops)
		_canvas.draft_danger = _danger_ids(preview.path) if unit.has("people") else preview.get("danger", [])


# 已有目的地时插在它之前。走不通则草案不变，只说明原因。
func _add_waypoint(hid: String) -> void:
	if not _planning: _preview_order("")
	var target := _destination if _destination != hid else ""
	var goals: Array = _waypoints + [hid]
	if not target.is_empty(): goals.append(target)
	var preview := _preview_path(goals.back(), goals.slice(0, -1))
	if preview.has("error"):
		var kept := "原草案保留，可另选途经点。" if not _canvas.draft_route.is_empty() else "可另选途经点。"
		_show_order("%s · 未加入途经点" % _order_unit().get("name", "殖民队"), "%s。%s" % [preview.error, kept], "取消", not _destination.is_empty())
		return
	_waypoints.append(hid)
	if target.is_empty(): _preview_order("")
	else: _preview_order(target)


func _undo_waypoint() -> void:
	if _waypoints.is_empty(): return
	_waypoints.pop_back()
	_preview_order(_destination)


func _confirm_order() -> void:
	if not _planning or _destination.is_empty(): return
	if _sea_order == "breakout":
		var battle := _breakout
		_close_order()
		action_requested.emit(battle)
		return
	var action := _order_action("PLAN_MARCH")
	if _sea_order == "embark":
		action = {"type":"EMBARK_COLONISTS"}
	elif _sea_order == "land":
		action = {"type":"LAND_FLEET", "fleetId":_active_fleet_id, "legionIds":_landing_ids}
	action.targetHexId = _destination
	if not _waypoints.is_empty():
		action["viaHexIds" if _active_fleet_id.is_empty() else "waypoints"] = _waypoints.duplicate()
	_close_order()
	action_requested.emit(action)


func _preview_breakout(order: Dictionary) -> void:
	focus_fleet(order.fleetId)
	var fleet := _active_fleet()
	var enemy := GameConstants.lookup(_state.fleets, order.targetFleetId)
	_close_order()
	_breakout = order
	_planning = true
	_sea_order = "breakout"
	_destination = enemy.hexId
	_plan_button.hide()
	_canvas.sea_targets = {"move":{}, "attack":{enemy.hexId:true}}
	_canvas.draft_route = [fleet.hexId, enemy.hexId]
	_canvas.draft_danger = [enemy.hexId]
	var troops := 0
	for army: Dictionary in Navy.passengers(_state, fleet):
		troops += int(army.size)
	var threats := Sea.dangers(_state, [enemy.hexId], "player", _nav, fleet)
	var detail := "%s。\n我方 %d 艘 · 载兵 %d 人。突围将立即交战。" % [threats.risk, fleet.ships.size(), troops]
	if troops > 0: detail += "沉船时该船上的士兵全部阵亡。"
	if fleet.get("tactic") == "fire_attack": detail += "火攻将消耗 1 艘火攻船。"
	_order_accept.text = "确认突围"
	_show_order("%s突围 → %s" % [fleet.name, enemy.name], detail, "取消", true)


func _begin_sea_order(mode: String, legion_ids: Array = [], target_id := "") -> void:
	_close_order()
	_sea_order = mode
	_landing_ids = legion_ids
	_planning = true
	_plan_button.hide()
	var unit := _order_unit()
	var start: Dictionary = _canvas.hex_by_id[unit.hexId]
	var nearby := HexMapEngine.get_neighbor_ids(start.q, start.r)
	var moves := {}
	var attacks := {}
	if mode == "land" and start.terrain != "ocean":
		# 已经入港，只能在当前港口卸船。
		target_id = start.id
		nearby = [start.id]
	elif mode == "embark" and not unit.get("seaPlan", []).is_empty():
		target_id = unit.seaPlan[0]
	var hot := _danger_ids(nearby) if mode == "embark" else []
	for id: String in nearby:
		var tile: Dictionary = _canvas.hex_by_id.get(id, {})
		if tile.is_empty(): continue
		if mode == "embark":
			if tile.terrain != "ocean" or TerritoryEngine.colony_move(_state, tile, _canvas.hex_by_id, true).has("error"):
				continue
			if id in hot: attacks[id] = true
			else: moves[id] = true
		elif tile.terrain != "ocean" and Ops.landing_issue(_state, unit, id).is_empty():
			if _canvas.vision_visible.has(id) and Ops.hostile_land(_state, "player", tile): attacks[id] = true
			else: moves[id] = true
	_canvas.sea_targets = {"move":moves, "attack":attacks}
	_preview_sea_order(target_id)


func _danger_ids(path: Array) -> Array:
	# 本次状态下只评估本地可达海格与实际航路，拖动、悬停和换选不会重建全图。
	var unknown := []
	for id: String in path:
		if not _sea_risk.has(id) and _nav.hexById.get(id, {}).get("terrain") == "ocean":
			unknown.append(id)
	if not unknown.is_empty():
		var danger := Sea.dangers(_state, unknown, "player", _nav)
		for id: String in unknown: _sea_risk[id] = false
		for id: String in danger.danger: _sea_risk[id] = true
	return path.filter(func(id: String) -> bool: return _sea_risk.get(id, false))


func _on_escort(unit: Dictionary) -> bool:
	return unit.get("escorting", false) or unit.get("escortRouteId", "") != ""


func _assault_label(fleet: Dictionary) -> String:
	var penalty := roundi(GameConstants.AMPHIBIOUS_ATTACK_PENALTY * 100.0) - Sea.support(_state, fleet)
	return "抢滩无攻击惩罚" if penalty == 0 else "抢滩攻击 −%d%%" % penalty


func _preview_sea_order(hid: String) -> void:
	_clear_draft()
	_destination = ""
	var unit := _order_unit()
	var embarking := _sea_order == "embark"
	var title := "集结入海 · 租民船 %d 金" % TerritoryEngine.SEA_FARE if embarking else "%s · %d 支军团下船" % [unit.name, _landing_ids.size()]
	var detail := "选择相邻海格。确认后立即出海，取消不扣费。" if embarking else "点选相邻海岸。上岸后本月陆地机动归零，舰队不能再装载。"
	if hid.is_empty():
		_show_order(title, detail, "取消")
		return
	var tile: Dictionary = _canvas.hex_by_id[hid]
	var danger := false
	if embarking:
		var step := TerritoryEngine.colony_move(_state, tile, _canvas.hex_by_id, true)
		if tile.terrain != "ocean" or step.has("error"):
			_show_order(title, str(step.get("error", "请点选港口相邻的海格")), "取消")
			return
		detail = "预计损失 %d 人，余 %d 人%s。" % [step.loss, step.people, "，已不足以建点" if step.months == 0 else ""]
		var risks := Sea.dangers(_state, [hid], "player", _nav)
		danger = not risks.danger.is_empty()
		var escorted: bool = _state.get("fleets", []).any(func(f: Dictionary) -> bool: return f.ownerId == "player" and f.get("escorting", false))
		if danger:
			detail += " " + risks.risk + "。" + ("有舰队护航。" if escorted else "无护航可能退回或覆没。")
		else:
			detail += " " + ("军舰随行护航。" if escorted else "未护航。") + ("未发现敌舰。" if _canvas.vision_visible.has(hid) else "前方敌情未知。")
		if not unit.get("seaPlan", []).is_empty():
			detail += "\n" + ("确认后沿原航线继续，右键可改选首格。" if unit.seaPlan[0] == hid else "改选首格将取消原航线。")
		_order_accept.text = "确认出海"
	else:
		var issue := Ops.landing_issue(_state, unit, hid)
		if not issue.is_empty():
			_show_order(title, issue, "取消")
			return
		var troops := 0
		for id: String in _landing_ids:
			troops += int(GameConstants.lookup(_state.legions, id).size)
		danger = _canvas.vision_visible.has(hid) and Ops.hostile_land(_state, "player", tile)
		detail = "%d 人 · 上岸后本月陆地机动归零，舰队不能再装载。" % troops
		if danger:
			var relief := Sea.support(_state, unit)
			detail += " " + _assault_label(unit) + "，战败幸存者退回舰队。"
			if relief > 0: detail += " 舰炮已抵消 %d 个百分点。" % relief
		elif not _canvas.vision_visible.has(hid):
			detail += " 视野外敌情未知。"
		_order_accept.text = "确认抢滩" if danger else "确认下船"
	_destination = hid
	_canvas.draft_route = [unit.hexId, hid] if unit.hexId != hid else []
	_canvas.draft_danger = [hid] if danger else []
	_show_order(title + " → " + _target_label(hid), detail, "取消", true)


func focus_trade_block(hex_id: String, reason: String) -> void:
	if not _canvas.hex_by_id.has(hex_id): return
	clear_unit_selection()
	locate_hex(hex_id)
	_canvas.trade_block = hex_id
	_show_order("商路受阻", reason, "关闭")


func _preview_trade(path: Array, danger: Array, route_id: String, frame := true) -> void:
	if path.is_empty():
		_canvas.trade_preview.clear()
		_canvas.queue_redraw()
		return
	_canvas.trade_preview = {"id":route_id, "points":path, "danger":danger, "color":Color("#ffce62"), "draft":true}
	if frame:
		_canvas.frame_hexes(path.map(func(id: String): return _canvas.hex_by_id[id]))
	else:
		_canvas.queue_redraw()


func focus_sea_route(route_id: String) -> void:
	var route := GameConstants.lookup(_state.get("seaRoutes", []), route_id)
	if route.get("ownerId") != "player" or not _canvas.merchants_by_hex.has(route.hexId): return
	_select_fleet("")
	_route_id = route_id
	locate_hex(route.hexId)
	_route_id = ""


func _set_map_layer(layer: String) -> void:
	if _map_layer == layer:
		return
	_map_layer = layer
	_layer_select.select(_layer_select.get_item_index(MAP_LAYERS.map(func(d: Array) -> String: return d[0]).find(layer)))
	IronTheme.style_button(_layer_select, "default" if _map_layer == "political" else "selected", true)
	_rebuild_layer_legend()
	_refresh_all(false)
	map_layer_changed.emit(layer)


func get_layer_selector() -> Control:
	return _layer_select


# 看海时没有我方，撤掉只对玩家有意义的图层和地块详情栏（悬停提示够用）；世界要闻由观战台显示。
func use_observer_layout() -> void:
	# 看海保留数字键调速。共用视角菜单，快捷键加 Shift。
	var popup := _view_menu.get_popup()
	popup.set_item_text(0, "舆图    Shift+1")
	popup.set_item_text(1, "沙盘    Shift+2")
	_view_menu.tooltip_text = "Shift+2 进入沙盘，Shift+1 返回舆图。也可用滚轮缩放。\n数字键 1–5 调节看海速度。"
	for i in range(MAP_LAYERS.size()):
		if str((MAP_LAYERS[i] as Array)[0]) in ["control", "diplomacy", "supply"]:
			_layer_select.remove_item(_layer_select.get_item_index(i))
	_world_moves_button.hide()
	_map_drawer.hide()


func _switch_view(mode: String) -> void:
	# 全图中央常是海洋。从全图选近景时落在选中的国家或地块，滚轮仍以指针为锚点。
	if _state.get("observer", false) and mode in ["overview", "relief"] and is_equal_approx(_canvas.zoom_level, _canvas._world_zoom):
		_canvas.center_on_hex(_canvas.hex_by_id.get(_selected_hex_id, {}))
	_canvas.set_view_mode(mode)


func show_world() -> void:
	_canvas.clear_hover()
	_canvas.show_world()


# 看海镜头只跟随位置，不启用玩家选中和下令逻辑。
func frame_observed_fleet(hex_id: String, initial: bool) -> void:
	if not _state.get("observer", false) or not _canvas.hex_by_id.has(hex_id): return
	_selected_hex_id = hex_id
	_canvas.selected_hex_id = hex_id
	_canvas.clear_hover()
	var h: Dictionary = _canvas.hex_by_id[hex_id]
	if initial and not _canvas.lens.near_mode: _canvas.frame_hexes([h])
	else: _canvas.center_on_hex(h)


func frame_country(faction_id: String) -> void:
	var land: Array = _state.get("hexes", []).filter(func(h: Dictionary) -> bool: return h.ownerId == faction_id)
	if land.is_empty():
		return
	_selected_hex_id = str(GameConstants.lookup(_state.factions, faction_id).get("capitalHexId", land[0].id))
	_canvas.selected_hex_id = _selected_hex_id
	_canvas.clear_hover()
	if _state.get("observer", false) and _canvas.lens.near_mode and not _canvas.lens.flat_only:
		_canvas.center_on_hex(_canvas.hex_by_id.get(_selected_hex_id, land[0]))
	else:
		_canvas.frame_hexes(land)


func _rebuild_layer_legend() -> void:
	IronTheme.clear_children(_layer_legend)
	var entries: Array = []
	match _map_layer:
		"control":
			entries = [["低", CONTROL_LOW], ["中", CONTROL_MID], ["高", CONTROL_HIGH]]
		"race":
			for race_id in RACE_LAYER_COLORS.keys():
				entries.append([_race_label(str(race_id)), RACE_LAYER_COLORS[race_id]])
		"resource":
			for group in RESOURCE_LAYER_GROUPS:
				entries.append([str(group[0]), group[1]])
		"diplomacy":
			entries.append(["我方", IronTheme.BRONZE_BRIGHT])
			for rel in ["vassal", "allied", "friendly", "neutral", "tense", "hostile"]:
				entries.append([str(WorldLore.RELATION_LABELS.get(rel, rel)), RELATION_LAYER_COLORS[rel]])
			entries.append(["宣称", Color("#e8c45a")])
			entries.append(["被索要", Color("#e0604c")])
		"supply":
			for zone in SUPPLY_ZONES.values():
				entries.append([str(zone.name), zone.color])
	for entry in entries:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 3)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var swatch := ColorRect.new()
		swatch.color = entry[1]
		swatch.custom_minimum_size = Vector2(10, 10)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_child(swatch)
		var label := IronTheme.make_label(str(entry[0]), 11, IronTheme.INK_SECONDARY)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_child(label)
		_layer_legend.add_child(item)
	_layer_legend_panel.visible = not entries.is_empty()


static func _race_label(race_id: String) -> String:
	var lore: Variant = WorldLore.RACE_LORE.get(race_id, null)
	if lore is Dictionary:
		return str((lore as Dictionary).get("name", race_id))
	return str(RACE_FALLBACK_LABELS.get(race_id, race_id))


static func _control_color(control: int) -> Color:
	var t := clampf(float(control) / 100.0, 0.0, 1.0)
	if t < 0.5:
		return CONTROL_LOW.lerp(CONTROL_MID, t * 2.0)
	return CONTROL_MID.lerp(CONTROL_HIGH, (t - 0.5) * 2.0)


# 专题图层只用玩家已掌握的信息：未探索格在画布里直接跳过，归属与节点类型本就随迷雾显示。
func _build_layer_colors(hexes: Array, faction_by_id: Dictionary) -> Dictionary:
	var colors := {}
	if _map_layer in ["political", "terrain", "supply"]:
		return colors
	var player_race := str(_state.get("race", "human"))
	for h_var in hexes:
		var h: Dictionary = h_var
		if str(h.get("terrain", "ocean")) == "ocean":
			continue
		var hid := str(h.get("id", ""))
		var owner_v: Variant = h.get("ownerId", null)
		var owner := "" if owner_v == null else str(owner_v)
		var fac: Dictionary = faction_by_id.get(owner, {})
		var c: Variant = null
		match _map_layer:
			"control":
				if owner == "player":
					c = Color(_control_color(TerritoryEngine.control_of(h)), 0.74)
			"race":
				var race := player_race if owner == "player" else str(fac.get("race", ""))
				if RACE_LAYER_COLORS.has(race):
					c = Color(RACE_LAYER_COLORS[race], 0.74)
			"resource":
				var group: Variant = RESOURCE_GROUP_OF.get(str(h.get("nodeType", "none")), null)
				if group != null:
					c = Color((RESOURCE_LAYER_GROUPS[group] as Array)[1], 0.70)
			"diplomacy":
				if owner == "player":
					c = Color(IronTheme.BRONZE_BRIGHT, 0.66)
				elif owner == "raiders":
					c = Color(RELATION_LAYER_COLORS.hostile, 0.74)
				elif not fac.is_empty():
					c = Color(RELATION_LAYER_COLORS.get(str(fac.get("relation", "neutral")), RELATION_LAYER_COLORS.neutral), 0.74)
		colors[hid] = c if c != null else LAYER_DIM
	return colors


# 我方宣称（筹备中或已就绪）与进行中战争的割地目标；敌方对我方的割地目标标为「被索要」。
func _build_claim_marks() -> Dictionary:
	var marks := {}
	# 宣称地块数量少且关键，默认政治图层也显示，避免玩家不知道宣称了哪里。
	if _map_layer != "diplomacy" and _map_layer != "political":
		return marks
	for c_var in WarEngine.claims(_state):
		if c_var is Dictionary and str((c_var as Dictionary).get("kind", "")) == "conquest":
			var claim: Dictionary = c_var
			var fid := str(claim.get("factionId", ""))
			for target in claim.get("hexIds", []):
				var hid := str(target)
				var hex: Dictionary = _canvas.hex_by_id.get(hid, {})
				if not hex.is_empty() and str(hex.get("ownerId", "")) == fid:
					marks[hid] = "preparing" if int(claim.get("monthsLeft", 0)) > 0 else "claim"
	for w_var in WarEngine.wars(_state):
		if not w_var is Dictionary:
			continue
		var w: Dictionary = w_var
		var goal: Dictionary = w.get("goal", {}) if w.get("goal", {}) is Dictionary else {}
		if str(goal.get("kind", "")) != "conquest":
			continue
		var kind := ""
		if str(w.get("attackerId", "")) == "player":
			kind = "claim"
		elif str(w.get("defenderId", "")) == "player":
			kind = "threat"
		if kind.is_empty():
			continue
		for hid in goal.get("hexIds", []):
			marks[str(hid)] = kind
	return marks


func is_colony_selected() -> bool:
	return _colonists_active or _canvas.colony_marks.has(_selected_hex_id) and _active_legion_id.is_empty() and _active_scout_id.is_empty() and _active_fleet_id.is_empty()


func is_navy_selected() -> bool:
	return _canvas.fleets_by_hex.has(_selected_hex_id) or _canvas.trade_port_hex_ids.has(_selected_hex_id) \
			or _canvas.merchants_by_hex.has(_selected_hex_id) or _canvas.sea_sites.has(_selected_hex_id)


func manual_topic() -> String:
	if not _active_fleet_id.is_empty(): return "navy"
	if _colonists_active: return "colony"
	if not _active_legion_id.is_empty() or not _canvas.vision_visible.has(_selected_hex_id): return "march"
	var tile: Dictionary = _canvas.hex_by_id[_selected_hex_id]
	if tile.terrain == "ocean": return "navy"
	if tile.ownerId == null or tile.get("outpost") is Dictionary: return "frontier"
	if tile.ownerId != "player": return "battle" if tile.ownerId == "raiders" else "diplomacy"
	return "start" if _state.turn == 1 else "march"


func is_sea_selected() -> bool:
	var tile: Dictionary = _canvas.hex_by_id.get(_selected_hex_id, {})
	return tile.get("terrain") == "ocean" and (tile.get("explored", false) or _canvas.vision_visible.has(_selected_hex_id))


func _active_fleet() -> Dictionary:
	if _active_fleet_id.is_empty(): return {}
	var fleet := GameConstants.lookup(_state.get("fleets", []), _active_fleet_id)
	return fleet if fleet.get("ownerId") == "player" else {}


func _select_fleet(fleet_id: String) -> void:
	_active_fleet_id = fleet_id
	_active_scout_id = ""
	_active_legion_id = ""
	_selected_legion_ids.clear()
	_colonists_active = false


func focus_fleet(fleet_id: String) -> void:
	var fleet := GameConstants.lookup(_state.get("fleets", []), fleet_id)
	if fleet.get("ownerId") != "player": return
	_select_fleet(fleet_id)
	focus_hex(fleet.hexId)


func _select_colonists() -> void:
	_active_fleet_id = ""
	_active_legion_id = ""
	_selected_legion_ids.clear()
	_active_scout_id = ""
	_colonists_active = true


func _locate_colony() -> void:
	if _state.has("colonists"):
		_select_colonists()
	else:
		clear_unit_selection()
	focus_hex(_colony_target)


func _refresh_colonies(tiles: Dictionary) -> void:
	_canvas.colony_marks.clear()
	_canvas.colonist_steps.clear()
	_colony_target = ""
	var team: Dictionary = _state.get("colonists", {})
	for h: Dictionary in _state.hexes:
		if h.get("outpost") is Dictionary and h.outpost.get("ownerId") == "player" and h.outpost.has("colony"):
			_canvas.colony_marks[h.id] = str(h.outpost.monthsLeft)
			if _colony_target.is_empty() or h.outpost.monthsLeft < tiles[_colony_target].outpost.monthsLeft:
				_colony_target = h.id
	if not team.is_empty():
		_colony_target = team.hexId
		_canvas.colony_marks[team.hexId] = "殖"
		var status := "行军中" if not team.get("march", []).is_empty() else ("待命" if team.movesLeft > 0 else "已移动")
		_colony_button.text = "%s %d人 · %s" % ["民船" if tiles[team.hexId].terrain == "ocean" else "殖民队", team.people, status]
		_colony_button.tooltip_text = "定位并选中殖民队，右键相邻格移动"
		if _colonists_active:
			var here: Dictionary = tiles[team.hexId]
			for id in HexMapEngine.get_neighbor_ids(here.q, here.r):
				if tiles.has(id):
					_canvas.colonist_steps[id] = TerritoryEngine.colony_move(_state, tiles[id], tiles)
	elif not _colony_target.is_empty():
		_colony_button.text = "殖民据点 · 余%d月" % tiles[_colony_target].outpost.monthsLeft
		_colony_button.tooltip_text = "定位即将落成的据点"
	_colony_button.visible = not _colony_target.is_empty()
	IronTheme.style_button(_colony_button, "selected" if _colonists_active else "steel", true)


func _on_reset_view() -> void:
	if _state.get("observer", false):
		show_world()
		return
	_clear_return_view()
	_active_fleet_id = ""
	_colonists_active = false
	var focus := _get_default_focus_hex()
	if not focus.is_empty():
		var hid := str(focus.get("id", ""))
		_selected_hex_id = hid
		hex_selected.emit(hid)
	_refresh_selection(true)


func update_view(state: Dictionary, selected_hex_id: String, force_fit: bool = false) -> void:
	if is_instance_valid(_foreign_hex_menu):
		_foreign_hex_menu.hide()
	var first_time := _state.is_empty()
	var campaign_changed := first_time or int(_state.get("seed", -1)) != int(state.get("seed", -2)) or str(_state.get("manorName", "")) != str(state.get("manorName", ""))
	# 多支队伍同时跨月行军时，仅跟随当前选中的队伍。
	var follow := ""
	if not (campaign_changed or force_fit):
		var team: Dictionary = state.get("colonists", {})
		if not team.is_empty() and (_colonists_active or not _state.has("colonists")):
			if team.hexId != _state.get("colonists", {}).get("hexId"):
				_select_colonists()
				follow = team.hexId
		elif not _active_fleet_id.is_empty():
			var old := _active_fleet()
			var current := GameConstants.lookup(state.get("fleets", []), _active_fleet_id)
			if current.get("ownerId") != "player":
				_active_fleet_id = ""
			elif current.hexId != old.get("hexId") and old.get("hexId") == _selected_hex_id:
				follow = current.hexId
		elif not _active_scout_id.is_empty() or _selected_legion_ids.size() == 1:
			var key := "scouts" if not _active_scout_id.is_empty() else "legions"
			var id := _active_scout_id if key == "scouts" else _active_legion_id
			var old := GameConstants.lookup(_state.get(key, []), id)
			var current := GameConstants.lookup(state.get(key, []), id)
			if current.has("fleetId"):
				_select_fleet(current.fleetId)
			if not current.is_empty() and current.hexId != old.get("hexId") and old.get("hexId") == _selected_hex_id:
				follow = current.hexId
	_state = state
	if campaign_changed or force_fit:
		_hide_unit_reference()
		_clear_return_view()
		_colonists_active = false
		_active_fleet_id = ""
		_active_scout_id = ""
		_active_legion_id = ""
		_selected_legion_ids.clear()
	if not follow.is_empty():
		_selected_hex_id = follow
		hex_selected.emit(follow)
	elif not selected_hex_id.is_empty():
		_selected_hex_id = selected_hex_id
	_refresh_all(campaign_changed or force_fit)
	if not follow.is_empty():
		var here: Dictionary = _canvas.hex_by_id[follow]
		var pos := _canvas.world_to_screen(HexCanvas.hex_to_world(here.q, here.r))
		if not _canvas.focus_rect().grow(-HEX_SIZE * _canvas.zoom_level).has_point(pos):
			_canvas.center_on_hex(here)


func clear_unit_selection() -> void:
	_colonists_active = false
	_active_fleet_id = ""
	_active_legion_id = ""
	_active_scout_id = ""
	_selected_legion_ids.clear()
	if _canvas != null:
		_canvas.hover_routes = []
		_canvas.hover_badge_text = ""
	if not _state.is_empty():
		_refresh_selection()


func focus_hex(hex_id: String) -> void:
	if _state.is_empty() or _canvas == null:
		return
	var hex_var: Variant = _canvas.hex_by_id.get(hex_id)
	if typeof(hex_var) != TYPE_DICTIONARY:
		return
	_selected_hex_id = hex_id
	_canvas.clear_hover()
	_refresh_selection()
	_canvas.center_on_hex(hex_var as Dictionary)
	hex_selected.emit(hex_id)


# 从外交页、战报等处跳到地图，并留下返回入口。连续定位时仍回到最初的视角。
func locate_hex(hex_id: String) -> void:
	if not _canvas.hex_by_id.has(hex_id):
		return
	var origin := _canvas.capture_view() if _return_view.is_empty() else _return_view
	focus_hex(hex_id)
	_remember_view(origin, hex_id)


func _remember_view(origin: Dictionary, hex_id: String) -> void:
	_return_view = origin
	_return_target = hex_id
	_return_button.show()


func _go_back_view() -> void:
	var origin := _return_view
	_clear_return_view()
	if not origin.is_empty():
		_canvas.clear_hover()
		_canvas.restore_view(origin)


func _clear_return_view() -> void:
	_return_view = {}
	_return_target = ""
	_return_button.hide()


# 定位的地块仍在画面内，视为就近查看；移出画面则玩家已另去他处，不再保留返回点。
func _expire_return_view() -> void:
	if _return_view.is_empty():
		return
	var tile: Dictionary = _canvas.hex_by_id.get(_return_target, {})
	if tile.is_empty() or not _canvas.focus_rect().has_point(_canvas.world_to_screen(HexCanvas.hex_to_world(tile.q, tile.r))):
		_clear_return_view()


func _index_units() -> void:
	_player_legions.clear()
	_canvas.legions_by_hex = {}
	_canvas.player_legions_by_hex = {}
	_canvas.scouts_by_hex = {}
	_canvas.fleets_by_hex = {}
	_canvas.boats_by_hex = {}
	_canvas.merchants_by_hex = {}
	_canvas.sea_sites = {}
	for unit: Dictionary in _state.legions:
		# 新档乘员只随承运舰队出现；旧档无承运舰队的在海军团仍可完成本航次。
		if unit.has("fleetId"): continue
		if unit.ownerId == "player":
			_player_legions[unit.id] = unit
			_canvas.player_legions_by_hex.get_or_add(unit.hexId, []).append(unit)
		if unit.size > 0:
			_canvas.legions_by_hex.get_or_add(unit.hexId, []).append(unit)
	for scout: Dictionary in _state.get("scouts", []):
		_canvas.scouts_by_hex.get_or_add(scout.hexId, []).append(scout)
	for fleet: Dictionary in _state.get("fleets", []):
		if _nav.vision.visible.has(fleet.hexId):
			_canvas.fleets_by_hex.get_or_add(fleet.hexId, []).append(fleet)
			var port := str(fleet.get("blockadeHexId", ""))
			if _nav.vision.visible.has(port) and Sea.active(_state, fleet, _nav.hexById):
				_canvas.sea_sites.get_or_add(port, {})["blockade"] = true
	for route: Dictionary in _state.get("seaRoutes", []):
		if route.ownerId == "player" or _nav.vision.visible.has(route.hexId):
			_canvas.merchants_by_hex.get_or_add(route.hexId, []).append(route)
	var team: Dictionary = _state.get("colonists", {})
	if not team.is_empty() and _nav.hexById[team.hexId].terrain == "ocean":
		_canvas.boats_by_hex[team.hexId] = [{"ownerId":"player", "people":team.people}]
	for h: Dictionary in _state.hexes:
		if h.has("pirateLair") and _nav.vision.visible.has(h.id):
			_canvas.sea_sites.get_or_add(h.id, {})["lair"] = true
		if h.get("outpost") is Dictionary and h.outpost.has("voyage"):
			var trip: Dictionary = h.outpost.voyage
			if _nav.vision.visible.has(trip.hexId):
				_canvas.boats_by_hex.get_or_add(trip.hexId, []).append({"ownerId":h.outpost.ownerId, "people":trip.people})


func _get_selected_legions() -> Array:
	var out: Array = []
	# 维持军团原顺序，联军达到上限时按此顺序参战。
	for id in _player_legions:
		if _selected_legion_ids.has(id):
			out.append(_player_legions[id])
	return out


func _is_hex_hostile_for_player(hex: Dictionary) -> bool:
	if hex.is_empty() or str(hex.get("ownerId")).begins_with("caravan-"):
		return false
	var hid := str(hex.get("id", ""))
	var owner_v: Variant = hex.get("ownerId", null)
	if owner_v != null and str(owner_v) != "" and str(owner_v) != "player":
		return true
	return int(hex.get("garrisonPower", 0)) > 0 or _nav.hostileHexes.has(hid)


func _on_left_clicked(hid: String, shift_pressed: bool, vessel_id := "") -> void:
	if _planning:
		if _destination.is_empty():
			if not hid.is_empty():
				_preview_order(hid)
				return
			_close_order()
			return
		if hid == _destination:
			_confirm_order()
			return
		# 已画出草稿时左键点别处只退出预览，绝不静默改选或覆盖路线。
		_close_order()
		notice_requested.emit("已退出路线预览（未保存）")
		return
	if vessel_id.begins_with("merchant@"):
		focus_sea_route(vessel_id.trim_prefix("merchant@"))
		return
	_colonists_active = false
	var previous := _active_fleet_id
	_active_fleet_id = ""
	if hid.is_empty():
		_active_legion_id = ""
		_active_scout_id = ""
		_selected_legion_ids.clear()
		_refresh_selection()
		empty_map_clicked.emit()
		return
	var here: Array = _canvas.player_legions_by_hex.get(hid, [])
	var here_scouts: Array = _canvas.scouts_by_hex.get(hid, [])
	var fleets: Array = _canvas.fleets_by_hex.get(hid, []).filter(func(f: Dictionary) -> bool: return f.ownerId == "player")
	if vessel_id == "colonists" and _state.get("colonists", {}).get("hexId") == hid:
		_select_colonists()
	elif not fleets.is_empty() and (not vessel_id.is_empty() or here.is_empty()):
		var i := fleets.find_custom(func(f: Dictionary) -> bool: return f.id == previous)
		_select_fleet(fleets[(i + 1) % fleets.size()].id)
	elif here.is_empty() and _state.get("colonists", {}).get("hexId") == hid:
		_select_colonists()
	elif not here.is_empty():
		_active_scout_id = ""
		if shift_pressed:
			var first_id := str((here[0] as Dictionary).get("id", ""))
			if _selected_legion_ids.has(first_id):
				_selected_legion_ids.erase(first_id)
				if _active_legion_id == first_id:
					_active_legion_id = _selected_legion_ids[0] if not _selected_legion_ids.is_empty() else ""
			else:
				_selected_legion_ids.append(first_id)
				_active_legion_id = first_id
		else:
			var pick_id := str((here[0] as Dictionary).get("id", ""))
			if here.size() > 1:
				for i in range(here.size()):
					if str((here[i] as Dictionary).get("id", "")) == _active_legion_id:
						pick_id = str((here[(i + 1) % here.size()] as Dictionary).get("id", ""))
						break
			_active_legion_id = pick_id
			_selected_legion_ids = [pick_id]
	elif not here_scouts.is_empty():
		_active_legion_id = ""
		_selected_legion_ids.clear()
		_active_scout_id = str((here_scouts[0] as Dictionary).get("id", ""))
	else:
		_active_legion_id = ""
		_active_scout_id = ""
		_selected_legion_ids.clear()
	_selected_hex_id = hid
	hex_selected.emit(hid)
	_refresh_selection()


func _confirm_colony_move(hid: String, step: Dictionary) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "殖民队登陆" if step.landed else "殖民队人数不足"
	dialog.dialog_text = "继续前进将损失 %d 人，余 %d 人。" % [step.loss, step.people]
	if not _danger_ids([hid]).is_empty():
		dialog.title = "前方航段危险"
		dialog.dialog_text += "\n" + Sea.dangers(_state, [hid], "player", _nav).risk + "。建议先派战舰清除威胁。"
	if step.months == 0:
		dialog.dialog_text += "\n人数不足，无法建立据点。"
	if step.landed and not Navy.port(_state, hid, "player", _canvas.hex_by_id):
		dialog.dialog_text += "\n此地暂不能再次出海。"
	dialog.ok_button_text = "继续移动"
	dialog.cancel_button_text = "留在原地"
	add_child(dialog)
	dialog.confirmed.connect(func(): action_requested.emit({"type":"MOVE_COLONISTS", "targetHexId":hid}))
	dialog.visibility_changed.connect(func():
		if not dialog.visible: dialog.queue_free()
	)
	dialog.popup_centered()


func _needs_route(unit: Dictionary, tile: Dictionary) -> bool:
	if unit.is_empty() or tile.id == unit.hexId: return false
	if unit.has("ships"): return not _on_escort(unit)
	var far := HexMapEngine.hex_distance(_canvas.hex_by_id[unit.hexId], tile) > 1
	if _colonists_active:
		return unit.people >= TerritoryEngine.SETTLE_MIN and (far or unit.movesLeft == 0)
	if not _active_scout_id.is_empty():
		# 保留本月内的短途侦察指令，以及已知禁区的原始过境提示。
		return not _canvas.scout_reachable_ids.has(tile.id) and (not _canvas.vision_visible.has(tile.id) or HexMapEngine.can_scout_enter_hex(_state, tile))
	if tile.explored and str(tile.ownerId).begins_with("caravan-"): return false
	return far or HexMapEngine.legion_total_moves_left(unit) == 0


func _on_right_clicked(hid: String, viewport_position: Vector2, shift_pressed := false) -> void:
	if _state.is_empty() or _state.get("observer", false):
		return
	var target_h: Dictionary = _canvas.hex_by_id.get(hid, {})
	if target_h.is_empty():
		return
	if not _active_fleet_id.is_empty() and _on_escort(_active_fleet()) and _sea_order.is_empty():
		notice_requested.emit("护商舰队随商船同行，请先解除护商。" if _active_fleet().get("escortRouteId", "") != "" else "护航期间请选中殖民队下令，或先解除护航。")
		return
	if shift_pressed and _sea_order.is_empty() and not _order_unit().is_empty():
		_add_waypoint(hid)
		return
	if _planning:
		if not _destination.is_empty() and hid == _destination:
			_confirm_order()
		else:
			_preview_order(hid)
		return
	if not _active_fleet_id.is_empty():
		var fleet := _active_fleet()
		var from: Dictionary = _canvas.hex_by_id[fleet.hexId]
		if from.terrain == "ocean" and target_h.terrain != "ocean" and HexMapEngine.hex_distance(from, target_h) == 1 and not Navy.port(_state, hid, "player", _canvas.hex_by_id):
			var ids := _naval_controls.landing_ids()
			if ids.is_empty():
				notice_requested.emit("请先勾选要登陆的军团。军舰本身不能占地。")
			else:
				_begin_sea_order("land", ids, hid)
			return
		_preview_order(hid)
		return
	if _needs_route(_order_unit(), target_h):
		_preview_order(hid)
		return
	if _colonists_active:
		var step: Dictionary = _canvas.colonist_steps.get(hid, {})
		if step.has("error"):
			notice_requested.emit(step.error)
			return
		var no_port: bool = step.get("landed", false) and not Navy.port(_state, hid, "player", _canvas.hex_by_id)
		if not step.is_empty() and (no_port or not _danger_ids([hid]).is_empty() or step.get("months", 1) == 0 and _state.colonists.people >= TerritoryEngine.SETTLE_MIN):
			# 低于建点门槛仍允许返程，由玩家确认这一步损失。
			_confirm_colony_move(hid, step)
			return
		action_requested.emit({"type":"MOVE_COLONISTS", "targetHexId":hid})
		return
	if not _active_scout_id.is_empty():
		action_requested.emit({"type": "MOVE_SCOUT", "scoutId": _active_scout_id, "targetHexId": hid})
		return
	if str(target_h.ownerId).begins_with("caravan-") and target_h.explored:
		open_market.emit(target_h.ownerId)
		return
	var selected := _get_selected_legions()
	if selected.is_empty():
		_open_foreign_hex_menu(target_h, viewport_position)
		return
	var is_hostile := _is_hex_hostile_for_player(target_h)
	var adj_ready: Array[String] = []
	for l_var in selected:
		var l: Dictionary = l_var
		if int(l.get("size", 0)) <= 0 or HexMapEngine.legion_total_moves_left(l) <= 0:
			continue
		var lh: Dictionary = _canvas.hex_by_id.get(l.hexId, {})
		if not lh.is_empty() and HexMapEngine.hex_distance(lh, target_h) == 1:
			adj_ready.append(str(l.get("id", "")))
	if adj_ready.size() >= 2 and str(target_h.get("terrain", "")) != "ocean" and is_hostile:
		var cap := mini(adj_ready.size(), GameConstants.JOINT_ATTACK_MAX_LEGIONS)
		action_requested.emit({"type": "JOINT_ATTACK", "legionIds": adj_ready.slice(0, cap), "targetHexId": hid})
		return
	if selected.size() == 1:
		var only_l: Dictionary = selected[0]
		var only_h: Dictionary = _canvas.hex_by_id.get(only_l.hexId, {})
		if not only_h.is_empty() and HexMapEngine.hex_distance(only_h, target_h) == 1:
			action_requested.emit({"type": "MOVE_OR_ATTACK_LEGION", "legionId": str(only_l.get("id", "")), "targetHexId": hid})
			return
	var ids: Array[String] = []
	for l_var in selected:
		if int((l_var as Dictionary).get("size", 0)) > 0:
			ids.append(str((l_var as Dictionary).get("id", "")))
	if not ids.is_empty():
		action_requested.emit({"type": "MARCH_LEGIONS", "legionIds": ids, "targetHexId": hid})


func _build_foreign_hex_menu() -> void:
	_foreign_hex_menu = PopupMenu.new()
	_foreign_hex_menu.name = "ForeignHexContextMenu"
	_foreign_hex_menu.about_to_popup.connect(stop_camera_motion)
	_foreign_hex_menu.add_theme_font_override("font", IronTheme.get_font(false))
	_foreign_hex_menu.add_theme_font_size_override("font_size", IronTheme.native_font_size(IronTheme.TYPE_BODY))
	_foreign_hex_menu.add_theme_color_override("font_color", IronTheme.INK_PRIMARY)
	_foreign_hex_menu.add_theme_color_override("font_disabled_color", IronTheme.INK_SECONDARY)
	_foreign_hex_menu.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER_STRONG, 5, 1, 10, 7))
	_foreign_hex_menu.add_item("制造宣称", ContextAction.FABRICATE_CLAIM)
	_foreign_hex_menu.add_item("查看国家", ContextAction.INSPECT_COUNTRY)
	_foreign_hex_menu.id_pressed.connect(_on_foreign_hex_menu_item)
	add_child(_foreign_hex_menu)


func _inspectable_hex_faction(hex: Dictionary) -> String:
	var hid := str(hex.get("id", ""))
	if hid.is_empty() or str(hex.get("terrain", "ocean")) == "ocean":
		return ""
	if not bool(hex.get("explored", false)) and not _canvas.vision_visible.has(hid):
		return ""
	var owner: Variant = hex.get("ownerId")
	if owner == null or str(owner) in ["", "player", "raiders"]:
		return ""
	var fid := str(owner)
	var faction := GameConstants.lookup(_state.get("factions", []), fid)
	if faction.is_empty() or not bool(faction.get("alive", false)) or not bool(faction.get("discovered", true)):
		return ""
	return fid


# 已有筹备中的领土宣称时追加地块，否则新造宣称。
func _claim_option(fid: String, hid: String) -> Dictionary:
	var extending := not WarEngine.preparing_claim(_state, fid).is_empty()
	var check := WarEngine.check_extend_claim(_state, fid, [hid]) if extending else WarEngine.check_claim(_state, fid, "conquest", [hid])
	var label := "加入对%s的宣称" % WarEngine.name_of(_state, fid) if extending else "制造宣称"
	if not bool(check.ok):
		return {"ok": false, "text": "%s · %s" % [label, str(check.reason)], "tip": str(check.reason)}
	var cost := int(check.cost)
	if extending:
		return {"ok": true, "text": "%s（+%d 影响力）" % [label, cost], "tip": "筹备顺延 %d 个月，%d 个月后就绪" % [GameConstants.CLAIM_EXTEND_MONTHS, int(check.months)],
			"action": {"type": "EXTEND_CLAIM", "factionId": fid, "hexIds": [hid]}}
	return {"ok": true, "text": "%s（%d 影响力）" % [label, cost], "tip": "%d 个月后就绪，筹备期间可继续追加地块" % int(GameConstants.CLAIM_MONTHS.conquest),
		"action": {"type": "FABRICATE_CLAIM", "factionId": fid, "kind": "conquest", "hexIds": [hid]}}


func _open_foreign_hex_menu(hex: Dictionary, viewport_position: Vector2) -> void:
	var fid := _inspectable_hex_faction(hex)
	if fid.is_empty():
		return
	var hid := str(hex.id)
	var option := _claim_option(fid, hid)
	var claim_index := _foreign_hex_menu.get_item_index(ContextAction.FABRICATE_CLAIM)
	_foreign_hex_menu.set_item_text(claim_index, str(option.text))
	_foreign_hex_menu.set_item_disabled(claim_index, not bool(option.ok))
	_foreign_hex_menu.set_item_tooltip(claim_index, str(option.tip))
	_context_hex_id = hid
	_context_faction_id = fid
	_foreign_hex_menu.popup_on_parent(Rect2i(Vector2i(viewport_position), Vector2i.ONE))


func _on_foreign_hex_menu_item(id: int) -> void:
	var hid := _context_hex_id
	var fid := _context_faction_id
	_context_hex_id = ""
	_context_faction_id = ""
	var hex: Dictionary = _canvas.hex_by_id.get(hid, {})
	if fid.is_empty() or _inspectable_hex_faction(hex) != fid:
		return
	match id:
		ContextAction.FABRICATE_CLAIM:
			var option := _claim_option(fid, hid)
			if bool(option.ok):
				action_requested.emit(option.action)
		ContextAction.INSPECT_COUNTRY:
			country_inspect_requested.emit(fid)


func _build_tile_hover() -> void:
	_tile_hover_panel = PanelContainer.new()
	UiScaler.keep_minimum(_tile_hover_panel)
	_tile_hover_panel.name = "TileHoverPopup"
	_tile_hover_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tile_hover_panel.add_theme_stylebox_override("panel", IronTheme.make_box(Color(0.04, 0.071, 0.10, 0.96), Color(0.36, 0.55, 0.60, 0.93), 5, 1, 10, 7))
	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 4)
	_tile_hover_panel.add_child(body)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", 7)
	body.add_child(heading)
	_tile_hover_title = IronTheme.make_label("", 13, IronTheme.INK_PRIMARY, true)
	UiScaler.keep_minimum(_tile_hover_title)
	_tile_hover_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tile_hover_title.clip_text = true
	_tile_hover_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_tile_hover_title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	heading.add_child(_tile_hover_title)
	_tile_hover_ring = HOVER_PROGRESS_RING.new()
	heading.add_child(_tile_hover_ring)
	_tile_hover_summary = IronTheme.make_label("", 12, Color("#acc8d1"), false, true)
	_tile_hover_detail = IronTheme.make_label("", 11, IronTheme.INK_SECONDARY, false, true)
	for label: Label in [_tile_hover_summary, _tile_hover_detail]:
		UiScaler.keep_minimum(label)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(label)
	add_child(_tile_hover_panel)
	_tile_hover_panel.hide()


func _on_hover_changed(hid: String) -> void:
	_update_hover_preview()
	if _canvas != null:
		_canvas.queue_redraw()
	_clear_tile_hover()
	if hid.is_empty() or not is_visible_in_tree() or _tile_hover_panel == null:
		return
	_tile_hover_id = hid
	_tile_hover_ring.set("progress", 0.0)
	_show_tile_hover_phase(2)
	if not _tile_hover_panel.visible:
		return
	_tile_hover_tween = create_tween()
	_tile_hover_tween.tween_property(_tile_hover_ring, "progress", 1.0, TILE_HOVER_DETAIL_DELAY)
	_tile_hover_tween.tween_callback(_show_tile_hover_phase.bind(3))


func _clear_tile_hover() -> void:
	_tile_hover_id = ""
	_tile_hover_phase = 0
	if _tile_hover_panel != null:
		_tile_hover_panel.hide()
	if _tile_hover_tween != null and _tile_hover_tween.is_valid():
		_tile_hover_tween.kill()
	_tile_hover_tween = null
	if _tile_hover_ring != null:
		_tile_hover_ring.set("progress", 0.0)


func _show_tile_hover_phase(phase: int) -> void:
	if _tile_hover_id.is_empty() or _tile_hover_panel == null or not is_visible_in_tree():
		return
	var hex: Dictionary = _canvas.hex_by_id.get(_tile_hover_id, {})
	var info: Dictionary = TILE_HOVER_HELP.describe(hex, _canvas.vision_visible, _state.get("factions", []), {
		"move": _active_fleet_id.is_empty() and not _colonists_active and _canvas.reachable_move_ids.has(_tile_hover_id),
		"attack": _active_fleet_id.is_empty() and _canvas.reachable_attack_ids.has(_tile_hover_id),
		"scout": _canvas.scout_reachable_ids.has(_tile_hover_id),
	}, phase >= 3 and not _state.get("observer", false))
	if str(info.get("title", "")).is_empty():
		_clear_tile_hover()
		return
	_tile_hover_phase = phase
	_tile_hover_title.text = str(info.title)
	_tile_hover_summary.text = str(info.summary)
	_tile_hover_detail.text = str(info.detail)
	var note := _sea_note(_tile_hover_id)
	if not note.is_empty() and _canvas.lens.blend < 0.5 and not _planning and _canvas.art.sea.has_illustration(hex):
		var entry: Dictionary = SeaBook.Lore.ENTRIES[note.sprite]
		_tile_hover_summary.text = "%s · %s" % [note.region, entry.name]
		_tile_hover_detail.text = entry.story + "\n\n" + _tile_hover_detail.text
	if _canvas.vision_visible.has(_tile_hover_id) or _canvas.merchants_by_hex.has(_tile_hover_id):
		var marks := NavalMarkers.describe(_canvas, _tile_hover_id)
		if not marks.is_empty():
			_tile_hover_summary.text += "\n" + marks
	_tile_hover_summary.visible = phase >= 2 and not _tile_hover_summary.text.is_empty()
	_tile_hover_detail.visible = phase >= 3 and not _tile_hover_detail.text.is_empty()
	var width_limit := maxf(110.0, _canvas.focus_rect().size.x - 12.0)
	var want := IronTheme.px(218.0 if phase == 2 else 304.0)
	var width := minf(want, width_limit)
	_tile_hover_panel.custom_minimum_size.x = width
	var font := _tile_hover_title.get_theme_font("font")
	var title_width := font.get_string_size(_tile_hover_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _tile_hover_title.get_theme_font_size("font_size")).x + 2.0
	_tile_hover_title.custom_minimum_size.x = minf(title_width, width - IronTheme.px(45.0))
	# 先给自动换行的子标签正确宽度，再量高度；否则控件会按零宽换行。
	for line: Label in [_tile_hover_summary, _tile_hover_detail]:
		line.custom_minimum_size.x = width - IronTheme.px(20.0)
		line.size.x = line.custom_minimum_size.x
	_tile_hover_panel.size = Vector2(width, 0.0)
	_tile_hover_panel.show()
	_place_tile_hover.call_deferred()
	_fit_tile_hover.call_deferred(_tile_hover_id, phase, width)


func _fit_tile_hover(hid: String, phase: int, width: float) -> void:
	# 等待容器和文本换行结算，也避免上一地块的排版覆盖新提示。
	await get_tree().process_frame
	if _tile_hover_id != hid or _tile_hover_phase != phase or not _tile_hover_panel.visible:
		return
	_tile_hover_panel.size = Vector2(width, _tile_hover_panel.get_combined_minimum_size().y)
	_place_tile_hover()


func _place_tile_hover() -> void:
	if _tile_hover_phase == 0 or _tile_hover_panel == null or not _tile_hover_panel.visible:
		return
	var hex: Dictionary = _canvas.hex_by_id.get(_tile_hover_id, {})
	if hex.is_empty():
		return
	var bounds := _canvas.focus_rect().grow(-5.0)
	var center := _canvas.world_to_screen(HexCanvas.hex_to_world(int(hex.q), int(hex.r)))
	var gap := HEX_SIZE * _canvas.zoom_level + 8.0
	var panel_size := _tile_hover_panel.size
	# 先试地块两侧，再试上下。狭窄窗口选被浮窗遮挡最少的位置。
	var candidates: Array[Vector2] = [
		center + Vector2(gap, -16),
		center - Vector2(gap + panel_size.x, 16),
		center + Vector2(-panel_size.x * 0.5, gap),
		center - Vector2(panel_size.x * 0.5, gap + panel_size.y),
	]
	var obstacles: Array[Rect2] = []
	for card: Control in _hud_cards:
		if card.is_visible_in_tree():
			obstacles.append(Rect2(card.global_position - global_position, card.size).grow(4))
	var best := INF
	for origin: Vector2 in candidates:
		var rect := Rect2(origin.clamp(bounds.position, bounds.position.max(bounds.end - panel_size)), panel_size)
		var score := rect.get_area() if rect.has_point(center) else 0.0
		for obstacle: Rect2 in obstacles:
			score += rect.intersection(obstacle).get_area()
		if score < best:
			best = score
			_tile_hover_panel.position = rect.position
			if is_zero_approx(score): break


func _update_hover_preview() -> void:
	if _canvas == null or _state.is_empty():
		return
	var hid := _canvas.hovered_hex_id
	_canvas.hover_routes = []
	_canvas.hover_badge_text = ""
	if hid.is_empty() or (_planning and _sea_order.is_empty()):
		return
	var target_h: Dictionary = _canvas.hex_by_id.get(hid, {})
	# 迷雾中的预览不能借路线颜色或标签泄露实时敌情。
	if target_h.is_empty() or not _canvas.vision_visible.has(hid):
		return
	var unit := _order_unit()
	if not _sea_order.is_empty():
		var danger: bool = _canvas.sea_targets.attack.has(hid)
		if danger or _canvas.sea_targets.move.has(hid):
			if _sea_order == "breakout":
				_canvas.hover_badge_text = "确认突围"
			elif _sea_order == "land":
				_canvas.hover_badge_text = _assault_label(unit) if danger else "登陆"
			else:
				var rent := TerritoryEngine.colony_move(_state, target_h, _canvas.hex_by_id, true)
				_canvas.hover_badge_text = "%d金 · 余%d人%s" % [TerritoryEngine.SEA_FARE, rent.people, " · 危险" if danger else ""]
			_canvas.hover_badge_color = IronTheme.RUST_BRIGHT if danger else IronTheme.MOSS_BRIGHT
		return
	if unit.has("ships") and not _on_escort(unit) and unit.hexId != hid:
		if target_h.terrain != "ocean" and not Navy.port(_state, hid, "player", _canvas.hex_by_id):
			if HexMapEngine.hex_distance(_canvas.hex_by_id[unit.hexId], target_h) == 1:
				var issue := Ops.landing_issue(_state, unit, hid)
				var danger := _canvas.vision_visible.has(hid) and Ops.hostile_land(_state, "player", target_h)
				_canvas.hover_badge_text = issue if not issue.is_empty() else ("右键" + _assault_label(unit) if danger else "右键登陆")
				_canvas.hover_badge_color = IronTheme.RUST_BRIGHT if danger or not issue.is_empty() else IronTheme.MOSS_BRIGHT
			return
		var route := Ops.route(_state, unit, hid, [], _nav)
		if not route.has("error"):
			_canvas.hover_routes = [{"points":[unit.hexId] + route.path, "color":IronTheme.STEEL_BRIGHT, "danger":route.danger}]
			_canvas.hover_badge_text = "右键%s · %d 格%s" % ["入港" if target_h.terrain != "ocean" else "规划", route.path.size(), " · 危险" if not route.danger.is_empty() else ""]
			_canvas.hover_badge_color = IronTheme.RUST_BRIGHT if not route.danger.is_empty() else IronTheme.STEEL_BRIGHT
		else:
			_canvas.hover_badge_text = route.error
			_canvas.hover_badge_color = IronTheme.RUST_BRIGHT
		return
	if _needs_route(unit, target_h):
		var order := _order_action("PLAN_MARCH")
		var preview := TurnEngine.preview_march(_state, order.unitKind, order.unitId, hid, [], _nav)
		if preview.has("error"):
			_canvas.hover_badge_text = preview.error
			_canvas.hover_badge_color = IronTheme.RUST_BRIGHT
		else:
			var danger: Array = _danger_ids(preview.path) if _colonists_active else []
			_canvas.hover_routes = [{"points":[unit.hexId] + preview.path, "color":IronTheme.BRONZE_BRIGHT, "danger":danger}]
			_canvas.hover_badge_text = "右键规划 · %d 格" % preview.path.size()
			_canvas.hover_badge_color = IronTheme.BRONZE_BRIGHT
		return
	if _colonists_active:
		var step: Dictionary = _canvas.colonist_steps.get(hid, {})
		if step.is_empty(): return
		if step.has("error"):
			_canvas.hover_badge_text = step.error
			_canvas.hover_badge_color = IronTheme.RUST_BRIGHT
		else:
			var status := "人数不足" if step.months == 0 else ("航行中" if target_h.terrain == "ocean" else ("可建点 %d月" % step.months if target_h.ownerId == null else "己方领地"))
			_canvas.hover_badge_text = "−%d人 · 余%d · %s" % [step.loss, step.people, status]
			var danger := not _danger_ids([hid]).is_empty()
			if danger: _canvas.hover_badge_text += " · 危险"
			_canvas.hover_badge_color = IronTheme.RUST_BRIGHT if step.months == 0 or danger else IronTheme.MOSS_BRIGHT
		return
	if not _active_scout_id.is_empty():
		var act_sc := GameConstants.lookup(_state.get("scouts", []), _active_scout_id)
		if not act_sc.is_empty() and str(act_sc.get("hexId", "")) != hid:
			if not HexMapEngine.can_scout_enter_hex(_state, target_h):
				_canvas.hover_badge_text = "斥候不能渡海" if target_h.terrain == "ocean" else "需先签斥候过境协议"
				_canvas.hover_badge_color = IronTheme.RUST_BRIGHT
			else:
				var sc_reach: Dictionary = _canvas.scout_reachable_ids
				var sc_path := HexMapEngine.scout_path(_scout_routes, hid) if sc_reach.has(hid) else []
				if not sc_path.is_empty():
					var sc_pts: Array = [str(act_sc.get("hexId", ""))]
					sc_pts.append_array(sc_path)
					_canvas.hover_routes = [{"points": sc_pts, "color": Color("#5ad2e6")}]
					_canvas.hover_badge_text = "斥候探图 · 耗%d步" % int(sc_reach[hid])
					_canvas.hover_badge_color = Color("#5ad2e6")
			return
	var selected := _get_selected_legions()
	if selected.is_empty():
		return
	var is_hostile := _is_hex_hostile_for_player(target_h)
	var adj_ready: Array = []
	var max_months := 0
	var routes: Array = []
	for l_var in selected:
		var l: Dictionary = l_var
		if int(l.get("size", 0)) <= 0:
			continue
		var lhid := str(l.get("hexId", ""))
		if lhid == hid:
			continue
		var lh: Dictionary = _canvas.hex_by_id.get(lhid, {})
		if not lh.is_empty() and HexMapEngine.hex_distance(lh, target_h) == 1 and int(l.get("movesLeft", 0)) > 0:
			adj_ready.append(l)
		var path := HexMapEngine.find_march_path(_state, l, hid, _nav)
		if not path.is_empty():
			var pts: Array = [lhid]
			pts.append_array(path)
			routes.append({"points": pts, "color": Color("#e06c53") if is_hostile else Color("#9ae6b4")})
			var mob := maxi(1, int(l.get("mobility", 1)))
			var left := int(l.get("movesLeft", 0))
			var est := 1 if path.size() <= left else (1 + ceili(float(path.size() - left) / float(mob)))
			max_months = maxi(max_months, est)
	_canvas.hover_routes = routes
	if adj_ready.size() >= 2 and str(target_h.get("terrain", "")) != "ocean" and is_hostile:
		var dirs := {}
		var cnt := mini(adj_ready.size(), GameConstants.JOINT_ATTACK_MAX_LEGIONS)
		for i in range(cnt):
			dirs[str((adj_ready[i] as Dictionary).get("hexId", ""))] = true
		var f_pct := mini(20, maxi(0, dirs.size() - 1) * 10)
		_canvas.hover_badge_text = "⚔ %d路联军总攻%s" % [cnt, (" (+%d%%)" % f_pct) if f_pct > 0 else ""]
		_canvas.hover_badge_color = Color("#f08068")
	elif not routes.is_empty():
		if is_hostile:
			_canvas.hover_badge_text = "⚔ %s（%d月）" % ["强攻" if max_months == 1 else "远征", max_months]
			_canvas.hover_badge_color = Color("#f08068")
		else:
			_canvas.hover_badge_text = "行军 · %d月" % max_months if selected.size() == 1 else "联军集结 · %d月" % max_months
			_canvas.hover_badge_color = Color("#9ae6b4")


# 引导高亮复用舆图与沙盘当前投影，只在己方军团或可见的安全相邻地块上绘制。
func lesson_hex_rect(id: String) -> Rect2:
	if not is_visible_in_tree() or not _canvas.hex_by_id.has(id): return Rect2()
	var tile: Dictionary = _canvas.hex_by_id[id]
	var center := _canvas.world_to_screen(HexCanvas.hex_to_world(tile.q, tile.r))
	var radius := clampf(HEX_SIZE * _canvas.zoom_level * 0.78, IronTheme.px(16), IronTheme.px(68))
	var rect := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2).intersection(_canvas.focus_rect())
	rect.position += _canvas.global_position
	return rect


func lesson_move_rect() -> Rect2:
	var active: Dictionary = _player_legions.get(_active_legion_id, {})
	if active.is_empty():
		for army: Dictionary in _player_legions.values():
			if ActionPreview.is_ready_legion(army): return lesson_hex_rect(army.hexId)
		return Rect2()
	var start: Dictionary = _canvas.hex_by_id[active.hexId]
	for id: String in HexMapEngine.get_neighbor_ids(start.q, start.r):
		var tile: Dictionary = _canvas.hex_by_id.get(id, {})
		if tile.get("ownerId") == "player" and tile.get("occupierId") == null and tile.terrain != "ocean":
			return lesson_hex_rect(id)
	return Rect2()


func focus_legion(id: String, keep_group := false) -> void:
	if not _player_legions.has(id):
		return
	_active_scout_id = ""
	_active_fleet_id = ""
	_colonists_active = false
	_active_legion_id = id
	if not keep_group or not _selected_legion_ids.has(id):
		_selected_legion_ids = [id]
	focus_hex(_player_legions[id].hexId)


func cycle_ready_legion() -> void:
	var ready := _player_legions.values().filter(ActionPreview.is_ready_legion)
	if ready.is_empty():
		return
	var next_l: Dictionary = ready[0]
	for i in range(ready.size()):
		if str((ready[i] as Dictionary).get("id", "")) == _active_legion_id:
			next_l = ready[(i + 1) % ready.size()]
			break
	focus_legion(next_l.id)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _state.is_empty():
		return
	var foc := get_viewport().gui_get_focus_owner()
	if foc is LineEdit or foc is TextEdit:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_ESCAPE and _map_shortcuts_enabled():
				if not _order_unit().get("march", []).is_empty():
					action_requested.emit(_order_action("CANCEL_MARCH"))
					get_viewport().set_input_as_handled()
					return
				if _colonists_active or not _active_fleet_id.is_empty():
					clear_unit_selection()
					get_viewport().set_input_as_handled()
					return
				if _selected_legion_ids.size() > 1:
					_selected_legion_ids = [_active_legion_id] if not _active_legion_id.is_empty() else []
					_refresh_selection()
					get_viewport().set_input_as_handled()
				else:
					var act: Dictionary = _player_legions.get(_active_legion_id, {})
					if not act.is_empty() and act.get("marchTargetHexId", null) != null:
						action_requested.emit({"type": "CANCEL_MARCH", "legionIds": [_active_legion_id]})
						get_viewport().set_input_as_handled()


func _get_default_focus_hex() -> Dictionary:
	var hexes: Array = _state.get("hexes", [])
	for h in hexes:
		var d: Dictionary = h
		if str(d.get("ownerId", "")) == "player" and str(d.get("nodeType", "")) == "manor_seat":
			return d
	for h in hexes:
		var d: Dictionary = h
		if str(d.get("ownerId", "")) == "player":
			return d
	for h in hexes:
		var d: Dictionary = h
		if str(d.get("terrain", "")) != "ocean":
			return d
	return hexes[0] if hexes.size() > 0 else {}


# 游戏状态或图层变化才重建全图索引、岸线和绘制批次。
func _refresh_all(fit_camera: bool) -> void:
	if _state.is_empty() or _canvas == null:
		return
	_nav = HexMapEngine.build_nav_context(_state)
	_sea_risk.clear()
	_control_targets.clear()
	_index_units()
	var hexes: Array = _state.hexes
	var faction_by_id: Dictionary = _nav.factionById
	var is_observer := bool(_state.get("observer", false))
	var visible_hexes: Dictionary = _nav.vision.visible
	if _canvas.art == null and DisplayServer.get_name() != "headless":
		_canvas.art = HexCanvas.GREYFIR_ATLAS.new()
		_canvas.add_child(_canvas.art)
		_canvas.art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_canvas.company = HexCanvas.COMPANY.new()
		_canvas.add_child(_canvas.company)
	_canvas.map_seed = int(_state.get("seed", 0))
	_canvas.revision += 1
	_canvas.world_hexes = hexes
	_canvas.world_board_radius = int(_state.get("worldRadius", 0))
	_canvas.hex_by_id = _nav.hexById
	_canvas.faction_by_id = faction_by_id
	_canvas.vision_visible = visible_hexes
	_canvas.player_race = str(_state.get("race", "human"))
	_canvas.district_models.clear()
	_canvas.district_levels.clear()
	_regions = {} if is_observer else TerritoryEngine.enclaves(_state)
	_cut_off = {} if _regions.is_empty() else Sea.isolated(_state, _regions, _nav.hexById)
	_canvas.hub_ids = {}
	if not is_observer and _state.has("commerce"):
		for site in TurnEngine.Commerce.centers(_state): _canvas.hub_ids[site.id] = true

	var world_sig: int = (17 ^ hexes.size()) & 0x7fffffff
	var charted_water := {}
	for h in hexes:
		var hd: Dictionary = h
		var hid := str(hd.get("id", ""))
		world_sig = ((world_sig ^ (hash(hid) & 0x7fffffff)) * 16777619) & 0x7fffffff
		world_sig = ((world_sig ^ (hash(str(hd.get("terrain", ""))) & 0x7fffffff)) * 16777619) & 0x7fffffff
		if hd.terrain == "ocean":
			if hd.get("explored", false) or visible_hexes.has(hid):
				charted_water[Vector2i(hd.q, hd.r)] = hid
		elif hd.get("zone") == "islands":
			world_sig ^= hash("islands") & 0x7fffffff

	var coast_sig := world_sig
	if not is_observer:
		coast_sig = ((world_sig ^ 0x5f3759df) * 16777619) & 0x7fffffff
		for h_var in hexes:
			var hd: Dictionary = h_var
			var hid := str(hd.get("id", ""))
			# 探索与实时视野都会改变岸线可见性；看海全图常亮，无需扩展签名。
			var bits := (1 if bool(hd.get("explored", false)) else 0) | (2 if visible_hexes.has(hid) else 0)
			if bits == 1 and str(hd.ownerId).begins_with("caravan-"):
				bits |= 4
			coast_sig = ((coast_sig ^ bits) * 16777619) & 0x7fffffff
	var raid_targets := {}
	var raid_spawns := {}
	for w_var in _state.get("raidWarnings", []):
		if w_var is Dictionary:
			var w: Dictionary = w_var
			raid_targets[str(w.get("targetHexId", ""))] = true
			raid_spawns[str(w.get("spawnHexId", ""))] = true

	var trade_port_hex_ids := {}
	for tile: Dictionary in hexes:
		if not visible_hexes.has(tile.id) or tile.get("occupierId") != null: continue
		if tile.get("npcPort", false) or tile.get("colony") == "sea":
			trade_port_hex_ids[tile.id] = 1
		if tile.ownerId != "player":
			var buildings: Array[String] = []
			var levels: Array[int] = []
			const SITES := {"npcPort":"trade_port", "npcShipyard":"shipyard", "npcNavalAcademy":"naval_academy",
				"npcBattery":"coastal_battery", "npcLighthouse":"lighthouse"}
			for key: String in SITES:
				var level := int(tile.get(key, 0))
				if level > 0:
					buildings.append(SITES[key])
					levels.append(level)
			if tile.has("npcWorks"):
				buildings.append("in_progress")
				levels.append(0)
			if not buildings.is_empty():
				_canvas.district_models[tile.id] = buildings
				_canvas.district_levels[tile.id] = levels
	if not is_observer:
		for d_var in _state.get("districts", []):
			if d_var is Dictionary:
				var d: Dictionary = d_var
				var district_hex := str(d.hexId)
				var models: Array[String] = []
				var levels: Array[int] = []
				for building: Dictionary in d.get("buildings", []):
					var active := int(building.get("activeLevel", 0))
					levels.append(active)
					models.append(str(building.type) if active > 0 else "in_progress")
					if building.type == "trade_port" and active > 0 and Navy.port(_state, district_hex, "player", _canvas.hex_by_id):
						trade_port_hex_ids[district_hex] = active
				_canvas.district_models[district_hex] = models
				_canvas.district_levels[district_hex] = levels
	for id: String in _canvas.district_models:
		if not visible_hexes.has(id): continue
		var buildings: Array = _canvas.district_models[id]
		if "coastal_battery" in buildings: _canvas.sea_sites.get_or_add(id, {})["battery"] = true
		if "lighthouse" in buildings: _canvas.sea_sites.get_or_add(id, {})["beacon"] = true
		if "naval_academy" in buildings: _canvas.sea_sites.get_or_add(id, {})["academy"] = true

	if _canvas.art != null:
		_canvas.art.sea.prepare(_canvas, world_sig, charted_water)
	var next_supply_zones: Dictionary = SUPPLY_OVERLAY.build_zones(_state, visible_hexes) if _map_layer == "supply" else {}
	var next_layer_colors: Dictionary = _build_layer_colors(hexes, faction_by_id)
	_canvas.apply_surface_inputs(str(_state.get("season", "spring")), _map_layer, next_supply_zones, next_layer_colors, world_sig)
	_canvas.sync_coast_edges(coast_sig)
	_canvas.sync_fog(coast_sig)
	var batch_sig := world_sig
	for h_var in hexes:
		var hd: Dictionary = h_var
		var hid := str(hd.get("id", ""))
		var state_key := "%s|%s|%s|%s|%s|%s|%s" % [str(hd.get("ownerId", "")), str(hd.get("occupierId", "")), str(hd.get("districtId", "")), str(hd.get("nodeType", "")), str(hd.get("hasRoad", false)), str(hd.get("explored", false)), "1" if visible_hexes.has(hid) else "0"]
		batch_sig = ((batch_sig ^ (hash(state_key) & 0x7fffffff)) * 16777619) & 0x7fffffff
	var surface_key := "%s|%s|%s|%s" % [str(_state.get("season", "spring")), _map_layer, str(next_supply_zones), str(next_layer_colors)]
	batch_sig = ((batch_sig ^ (hash(surface_key) & 0x7fffffff)) * 16777619) & 0x7fffffff
	_canvas.sync_batches(batch_sig)
	_canvas.claim_marks = {} if is_observer else _build_claim_marks()
	_canvas.raid_target_ids = raid_targets
	_canvas.raid_spawn_ids = raid_spawns
	_canvas.trade_port_hex_ids = trade_port_hex_ids
	if not is_observer:
		_rebuild_legion_chips()
	_refresh_selection(fit_camera)
	if not is_observer:
		_rebuild_world_moves()


func _refresh_selection(fit_camera := false) -> void:
	if _nav.is_empty() or _canvas == null:
		return
	var hex_by_id: Dictionary = _nav.hexById
	var faction_by_id: Dictionary = _nav.factionById
	var is_observer := bool(_state.get("observer", false))
	var player_legions := _player_legions.values()

	# 清理已不存在的编组 ID（不自动默认选中，须由玩家显式选中）
	var valid_sel: Array[String] = []
	for sid in _selected_legion_ids:
		if _player_legions.has(sid) and not valid_sel.has(sid):
			valid_sel.append(sid)
	_selected_legion_ids = valid_sel

	var active_legion: Dictionary = {}
	if not _active_legion_id.is_empty() and _player_legions.has(_active_legion_id):
		active_legion = _player_legions[_active_legion_id]
	elif not _selected_legion_ids.is_empty():
		_active_legion_id = _selected_legion_ids[0]
		active_legion = _player_legions.get(_active_legion_id, {})
	else:
		_active_legion_id = ""

	var scouts_arr: Array = _state.get("scouts", [])
	var active_scout := GameConstants.lookup(scouts_arr, _active_scout_id)
	if active_scout.is_empty():
		_active_scout_id = ""

	# 解析当前选中地块
	var selected_hex: Dictionary = {}
	if not _selected_hex_id.is_empty() and hex_by_id.has(_selected_hex_id):
		selected_hex = hex_by_id[_selected_hex_id]
	else:
		selected_hex = _get_default_focus_hex()
		_selected_hex_id = str(selected_hex.get("id", ""))

	if is_observer:
		_colonists_active = false
		_colony_target = ""
		_canvas.colony_marks.clear()
		_canvas.colonist_steps.clear()
		if is_instance_valid(_colony_button):
			_colony_button.hide()
	else:
		if not active_legion.is_empty() or not active_scout.is_empty() or _state.get("colonists", {}).get("hexId") != _selected_hex_id:
			_colonists_active = false
		_refresh_colonies(hex_by_id)
	var fleet := _active_fleet()
	if is_observer or not active_legion.is_empty() or not active_scout.is_empty() or _colonists_active or fleet.get("hexId") != _selected_hex_id:
		_active_fleet_id = ""
		fleet = {}

	# 计算多步可达进驻/攻占格 & 斥候可达格（看海无我方单位，直接留空）
	var move_ids: Dictionary = {}
	var attack_ids: Dictionary = {}
	var scout_reach: Dictionary = {}
	if not is_observer:
		var reach := HexMapEngine.compute_reachable_hexes(_state, active_legion, _nav) if not active_legion.is_empty() else {"move": {}, "attack": {}}
		move_ids = reach.get("move", {})
		for id in _canvas.colonist_steps:
			var step: Dictionary = _canvas.colonist_steps[id]
			if not step.has("error") and (step.months > 0 or _state.colonists.people < TerritoryEngine.SETTLE_MIN): move_ids[id] = 1
		attack_ids = reach.get("attack", {})
		if not fleet.is_empty() and not _on_escort(fleet):
			move_ids = Ops.reachable(_state, fleet, _nav)
		if not fleet.is_empty() or _colonists_active:
			for id in _danger_ids(move_ids.keys()):
				move_ids.erase(id)
				attack_ids[id] = true
		if not active_scout.is_empty():
			_scout_routes = HexMapEngine.scout_routes(_state, active_scout, hex_by_id)
			scout_reach = _scout_routes.costs

	var active_ids_dict := {}
	for sid in _selected_legion_ids:
		active_ids_dict[sid] = true
	var planned_routes: Array = []
	if not is_observer:
		if _state.has("commerce"):
			var partner := str(selected_hex.get("ownerId",""))
			if selected_hex.get("explored",false) and _state.commerce.posts.get(partner,{}).get("hexId") == _selected_hex_id:
				var lane := TurnEngine.Commerce.route(_state,TurnEngine.Commerce.network(_state),partner)
				var segment := []
				for tile_id in lane.get("path",[]):
					if hex_by_id.get(tile_id,{}).get("explored",false):
						segment.append(tile_id)
					else:
						if segment.size() > 1: planned_routes.append({"points":segment,"color":Color("#f0c578")})
						segment = []
				if segment.size() > 1: planned_routes.append({"points":segment,"color":Color("#f0c578")})
		var moving := player_legions + scouts_arr
		if _state.has("colonists"): moving.append(_state.colonists)
		for flotilla: Dictionary in _state.get("fleets", []):
			if flotilla.ownerId == "player": moving.append(flotilla)
		for unit: Dictionary in moving:
			var path: Array = unit.get("march", [])
			if unit.has("seaPlan"): path = path + unit.seaPlan
			if path.is_empty() and unit.get("marchTargetHexId") != null:
				path = HexMapEngine.find_march_path(_state, unit, unit.marchTargetHexId, _nav)
			if not path.is_empty():
				var tint := Color("#63b3ed") if unit.has("units") else (Color("#8de1af") if unit.has("people") else Color("#5ad2e6"))
				var threat := _danger_ids(path) if unit.has("ships") or unit.has("people") else []
				planned_routes.append({"points":[unit.hexId] + path, "color":tint, "unit":unit, "danger":threat})

	for route: Dictionary in planned_routes:
		if route.has("unit"): route["marks"] = _month_marks(_march_stops(route.unit, route.points.slice(1)))
	_canvas.active_legion_ids = active_ids_dict
	_canvas.active_scout_id = _active_scout_id
	_canvas.active_fleet_id = _active_fleet_id
	_canvas.trade_preview = {}
	_canvas.reachable_move_ids = move_ids
	_canvas.reachable_attack_ids = attack_ids
	_canvas.scout_reachable_ids = scout_reach
	_canvas.planned_routes = planned_routes
	_canvas.selected_hex_id = _selected_hex_id
	_close_order()
	_update_hover_preview()
	if fit_camera:
		_canvas.reset_camera(selected_hex)
	else:
		_canvas.queue_redraw()

	if not is_observer:
		_rebuild_legion_toolbar(player_legions, active_legion)
		_sync_unit_selection()
		selection_changed.emit(_active_legion_id, _active_fleet_id)
	if _tile_hover_phase > 0:
		_show_tile_hover_phase(_tile_hover_phase)
	if is_observer:
		return
	_rebuild_drawer(selected_hex, active_legion, hex_by_id, faction_by_id, _canvas.legions_by_hex, attack_ids, _nav.vision)


func _rebuild_legion_toolbar(player_legions: Array, active_legion: Dictionary) -> void:
	IronTheme.clear_children(_legion_box)
	if player_legions.is_empty():
		if _state.legions.any(func(army: Dictionary) -> bool: return army.ownerId == "player" and army.has("fleetId")):
			_legion_box.add_child(IronTheme.make_label("军团已登船，请指挥承运舰队。", 11, IronTheme.INK_MUTED, false, true))
			return
		var btn := Button.new()
		btn.text = "前往组建军团"
		IronTheme.style_button(btn, "steel", true)
		btn.pressed.connect(func() -> void: jump_to_military.emit())
		_legion_box.add_child(btn)
		return

	var has_ready := player_legions.any(ActionPreview.is_ready_legion)
	var btn_next := Button.new()
	_next_legion_button = btn_next
	_update_shortcut_labels()
	btn_next.disabled = not has_ready
	IronTheme.style_button(btn_next, "moss" if has_ready else "default", true)
	btn_next.pressed.connect(cycle_ready_legion)
	_legion_box.add_child(btn_next)

	if not active_legion.is_empty():
		var org := int(active_legion.get("organization", 100))
		var forced := bool(active_legion.get("forcedMarch", false))
		var race_key := str(_state.get("race", "human"))
		var fm_cost := MilitaryEngine.get_forced_march_org_cost(race_key)
		var btn_fm := Button.new()
		btn_fm.text = "已急行军" if forced else "急行军 +%d" % GameConstants.FORCED_MARCH_BONUS_MOVES
		var has_size := int(active_legion.get("size", 0)) > 0
		btn_fm.disabled = forced or not has_size or org < GameConstants.FORCED_MARCH_MIN_ORG
		var org_tip := "当前组织度 %d%%\n" % org
		if forced:
			btn_fm.tooltip_text = org_tip + "本月已执行急行军，下月休整后恢复"
		elif org < GameConstants.FORCED_MARCH_MIN_ORG:
			btn_fm.tooltip_text = org_tip + "组织度不足 %d%%，无法急行军" % GameConstants.FORCED_MARCH_MIN_ORG
		else:
			btn_fm.tooltip_text = org_tip + "本月机动 +%d，组织度 -%d%%" % [GameConstants.FORCED_MARCH_BONUS_MOVES, fm_cost]
		IronTheme.style_button(btn_fm, "amber" if not forced else "default", true)
		var lid_fm := str(active_legion.get("id", ""))
		btn_fm.pressed.connect(func() -> void:
			action_requested.emit({"type": "FORCED_MARCH", "legionId": lid_fm})
		)
		_legion_box.add_child(btn_fm)

		if active_legion.get("marchTargetHexId", null) != null:
			var btn_cm := Button.new()
			btn_cm.text = "取消行军"
			IronTheme.style_button(btn_cm, "ghost", true)
			btn_cm.pressed.connect(func() -> void:
				action_requested.emit({"type": "CANCEL_MARCH", "legionIds": [lid_fm]})
			)
			_legion_box.add_child(btn_cm)
	else:
		_legion_box.add_child(IronTheme.make_label("点击地图兵棋或下方军团选中指挥", 11, IronTheme.INK_MUTED))

	if _selected_legion_ids.size() > 1:
		var btn_single := Button.new()
		btn_single.text = "退出编组 (%d)" % _selected_legion_ids.size()
		IronTheme.style_button(btn_single, "steel", true)
		btn_single.pressed.connect(func() -> void:
			_selected_legion_ids = [_active_legion_id] if not _active_legion_id.is_empty() else []
			_refresh_selection()
		)
		_legion_box.add_child(btn_single)


# 名单内容仅随游戏状态变化。选格时保留编队、改名和补员控件，只同步选中状态。
func _register_unit_chip(button: Button, id: String, idle: String, check: CheckBox = null) -> void:
	var selected := id == (_active_scout_id if check == null else _active_legion_id)
	IronTheme.style_button(button, "selected" if selected else idle, true)
	_unit_chips.append({"button":button, "check":check, "id":id, "idle":idle, "selected":selected})


func _sync_unit_selection() -> void:
	for entry in _unit_chips:
		var active := _active_fleet_id if entry.get("fleet", false) else _active_scout_id
		if entry.check != null:
			active = _active_legion_id
			entry.check.set_pressed_no_signal(_selected_legion_ids.has(entry.id))
		var selected: bool = entry.id == active
		if entry.selected == selected:
			continue
		entry.selected = selected
		var button: Button = entry.button
		if not selected:
			button.remove_theme_font_override("font")
			button.remove_theme_color_override("font_pressed_color")
		IronTheme.style_button(button, "selected" if selected else entry.idle, true)


func _rebuild_legion_chips() -> void:
	_unit_chips.clear()
	IronTheme.clear_children(_legion_chips_box)
	for fleet: Dictionary in _state.get("fleets", []):
		if fleet.ownerId != "player": continue
		var select := Button.new()
		select.name = "FleetChip"
		select.text = "%s · %d 艘 · 机动 %d/%d" % [fleet.name, fleet.ships.size(), fleet.movesLeft, Navy.speed(fleet)]
		select.clip_text = true
		select.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		select.tooltip_text = select.text + " · 点击定位"
		select.pressed.connect(focus_fleet.bind(fleet.id))
		_legion_chips_box.add_child(select)
		_register_unit_chip(select, fleet.id, "steel")
		_unit_chips.back()["fleet"] = true
		for army: Dictionary in Navy.passengers(_state, fleet):
			var passenger := IronTheme.make_label("%s · %d 人 · 搭乘%s" % [army.name, army.size, fleet.name], 11, IronTheme.INK_SECONDARY, false, true)
			_legion_chips_box.add_child(passenger)
	if _player_legions.is_empty() and _legion_chips_box.get_child_count() == 0:
		_legion_chips_box.add_child(IronTheme.make_label("尚无军团，可用上方按钮组建。", 11, IronTheme.INK_MUTED))
	for lid: String in _player_legions:
		var l: Dictionary = _player_legions[lid]
		var sz := int(l.get("size", 0))
		var mv := int(l.get("movesLeft", 0))
		var mob := int(l.get("mobility", 0))
		var extra_mv := maxi(0, int(l.get("domesticMovesLeft", 0))) + maxi(0, int(l.get("roadMovesLeft", 0)))
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 2)

		var chk := CheckBox.new()
		chk.tooltip_text = "勾选加入/移出联军编组（Shift+左键点击地图部队也可编组）"
		chk.toggled.connect(func(pressed: bool) -> void:
			if pressed:
				if not _selected_legion_ids.has(lid):
					_selected_legion_ids.append(lid)
				_active_legion_id = lid
				_active_scout_id = ""
			else:
				_selected_legion_ids.erase(lid)
				if _active_legion_id == lid:
					_active_legion_id = _selected_legion_ids[0] if not _selected_legion_ids.is_empty() else ""
			_refresh_selection()
		)
		chip.add_child(chk)

		var tag := ""
		if bool(l.get("isEmbarked", false)):
			tag += "⚓"
		elif MilitaryEngine.is_pure_air_legion(l):
			tag += "[空]"
		elif MilitaryEngine.has_air_units(l):
			tag += "[制空]"
		if l.get("marchTargetHexId", null) != null:
			tag += "»"
		var btn := Button.new()
		btn.text = ("%s%s %d人 (%d/%d+%d)" % [tag, str(l.get("name", "")), sz, mv, mob, extra_mv]) if extra_mv > 0 else ("%s%s %d人 (%d/%d)" % [tag, str(l.get("name", "")), sz, mv, mob])
		_register_unit_chip(btn, lid, "moss" if sz > 0 and mv + extra_mv > 0 else "default", chk)
		btn.pressed.connect(focus_legion.bind(lid, true))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.tooltip_text = btn.text + " · 点击定位"
		chip.add_child(btn)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _hud_style(IronTheme.BG_INSET, IronTheme.BORDER, 4, 5, 3))
		_legion_chips_box.add_child(card)
		var details := VBoxContainer.new()
		details.add_theme_constant_override("separation", 2)
		card.add_child(details)
		details.add_child(chip)
		_add_legion_composition(details, l)
		var replenish := CheckButton.new()
		replenish.name = "AutoReplenish"
		replenish.text = "自动补员"
		replenish.button_pressed = bool(l.get("autoReplenish", false))
		replenish.tooltip_text = "每月按设定人数上限补回编制内的损失。仅限未被占领的本土且未登船，照常消耗征募资源。"
		replenish.add_theme_font_size_override("font_size", IronTheme.scaled_font_size(12))
		replenish.toggled.connect(func(enabled: bool) -> void:
			action_requested.emit({"type": "SET_LEGION_AUTO_REPLENISH", "legionId": lid, "enabled": enabled})
		)
		details.add_child(replenish)
		_add_legion_replenish_limit(details, l)

	for sc_var in _state.get("scouts", []):
		if not (sc_var is Dictionary):
			continue
		var sc: Dictionary = sc_var
		var scid := str(sc.get("id", ""))
		var schid := str(sc.get("hexId", ""))
		var smv := int(sc.get("movesLeft", 0))
		var smob := int(sc.get("mobility", 6))
		var srest := int(sc.get("restMonthsLeft", 0))
		var sbtn := Button.new()
		sbtn.text = "[斥] %s (%s)" % [str(sc.get("name", "")), ("休整%d月" % srest) if srest > 0 else ("%d/%d" % [smv, smob])]
		if not sc.get("march", []).is_empty(): sbtn.text += " · 行军中"
		sbtn.clip_text = true
		sbtn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sbtn.tooltip_text = "斥候队（无作战能力 · 不可占地 · 视野%d格）" % int(sc.get("visionRadius", 3))
		_register_unit_chip(sbtn, scid, "steel" if smv > 0 and srest == 0 else "default")
		sbtn.pressed.connect(func() -> void:
			_active_legion_id = ""
			_active_fleet_id = ""
			_selected_legion_ids.clear()
			_active_scout_id = scid
			focus_hex(schid)
		)
		_legion_chips_box.add_child(sbtn)


func _add_legion_composition(card: VBoxContainer, legion: Dictionary) -> void:
	var caption := HBoxContainer.new()
	caption.add_theme_constant_override("separation", 4)
	card.add_child(caption)
	var heading := IronTheme.make_label("兵种构成", 11, IronTheme.INK_SECONDARY, true)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.add_child(heading)
	_add_legion_rename(card, caption, legion)
	var types := HFlowContainer.new()
	types.name = "LegionComposition"
	types.add_theme_constant_override("h_separation", 4)
	types.add_theme_constant_override("v_separation", 3)
	card.add_child(types)
	var units: Dictionary = legion.get("units", {})
	var race := str(_state.get("race", "human"))
	for unit_type: String in GameConstants.UNIT_TYPES:
		var count := int(units.get(unit_type, 0))
		if count <= 0:
			continue
		var unit: Dictionary = GameConstants.unit_def(unit_type, race)
		if not unit.is_empty():
			var badge := Button.new()
			badge.name = "UnitCount_" + unit_type
			badge.text = "%s ×%d" % [str(unit.get("name", unit_type)), count]
			badge.tooltip_text = "点击查看兵种用途与战斗属性"
			IronTheme.style_button(badge, "steel", true)
			badge.pressed.connect(_show_unit_reference.bind(legion, unit_type, badge))
			types.add_child(badge)
	if types.get_child_count() == 0:
		types.add_child(IronTheme.make_label("尚无兵员", 11, IronTheme.INK_MUTED))


func _build_unit_reference_popup() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	_unit_reference_overlay = Control.new()
	_unit_reference_overlay.name = "UnitReferenceOverlay"
	# CanvasLayer 会隔断主界面的主题继承，正文也要用项目的中文字体与后备字形。
	_unit_reference_overlay.theme = Theme.new()
	_unit_reference_overlay.theme.default_font = IronTheme.get_font()
	_unit_reference_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(_unit_reference_overlay)
	_unit_reference_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.025, 0.035, 0.58)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unit_reference_overlay.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unit_reference_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_unit_reference_panel = PanelContainer.new()
	_unit_reference_panel.name = "UnitReferencePopup"
	_unit_reference_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_unit_reference_panel.add_theme_stylebox_override("panel", IronTheme.make_box(Color("#111b24"), IronTheme.BRONZE_BORDER, 10, 1, 16, 13))
	center.add_child(_unit_reference_panel)
	_unit_reference_body = VBoxContainer.new()
	_unit_reference_body.add_theme_constant_override("separation", 8)
	_unit_reference_panel.add_child(_unit_reference_body)
	_unit_reference_overlay.hide()


func _sea_note(id: String) -> Dictionary:
	if _canvas.art == null or _map_layer not in ["political", "terrain"]: return {}
	return _canvas.art.sea.entry(id)


func _show_sea_book(item: Dictionary, source: Button) -> void:
	if _canvas.art == null: return
	var pages := _canvas.art.sea.discoveries()
	if not item.is_empty():
		pages[item.sprite] = item
	_prepare_reference(source, SeaBook.page_width(pages.size()))
	var book := SeaBook.new()
	_unit_reference_body.add_child(book)
	_unit_reference_overlay.show()
	book.open(pages, item, _hide_unit_reference, _locate_sea_note if _map_layer in ["political", "terrain"] else Callable())


func _locate_sea_note(id: String) -> void:
	if _sea_note(id).is_empty(): return
	_hide_unit_reference()
	var origin := _canvas.capture_view() if _return_view.is_empty() else _return_view
	# 只取景，不触发选格、下令或看海模式的国家切换。
	_canvas.frame_hexes([_canvas.hex_by_id[id]])
	_remember_view(origin, id)


func _prepare_reference(source: Button, width: float) -> void:
	_unit_reference_source = source
	_canvas.stop_motion()
	_clear_tile_hover()
	_canvas.clear_hover()
	_set_world_moves_open(false)
	IronTheme.clear_children(_unit_reference_body)
	var available := get_viewport_rect().size / IronTheme.ui_scale
	UiScaler.set_minimum(_unit_reference_panel, Vector2(minf(width, available.x - 28.0), 0))


func _show_unit_reference(legion: Dictionary, unit_type: String, source: Button) -> void:
	var info: Dictionary = UNIT_REFERENCE.describe(_state, legion, unit_type)
	if info.is_empty():
		return
	_prepare_reference(source, 444.0)
	var available := get_viewport_rect().size / IronTheme.ui_scale

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	_unit_reference_body.add_child(head)
	var image := TextureRect.new()
	image.name = "UnitReferencePortrait"
	image.texture = HexCanvas.COMPANY.portrait(unit_type, info.race)
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2.ONE * minf(82.0, available.y * 0.11)
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(image)
	var heading := IronTheme.make_label(str(info.name), 20, IronTheme.BRONZE_BRIGHT, true)
	heading.name = "UnitReferenceName"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(heading)
	var close := Button.new()
	close.name = "UnitReferenceClose"
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.text = "关闭"
	close.tooltip_text = "关闭兵种图鉴（Esc）"
	IronTheme.style_button(close, "ghost", true)
	close.pressed.connect(_hide_unit_reference)
	head.add_child(close)

	var context := "%s · %s现有 %d 人" % [str(info.domain), str(legion.get("name", "本军团")), int(info.count)]
	_unit_reference_body.add_child(IronTheme.make_label(context, 12, IronTheme.INK_SECONDARY))
	var role := IronTheme.make_label(str(info.role), 14, IronTheme.INK_PRIMARY, false, true)
	role.name = "UnitReferenceRole"
	_unit_reference_body.add_child(role)
	_unit_reference_body.add_child(HSeparator.new())
	_unit_reference_body.add_child(IronTheme.make_label("单兵基础属性", 12, IronTheme.INK_SECONDARY, true))
	var stats := HFlowContainer.new()
	stats.name = "UnitReferenceStats"
	stats.add_theme_constant_override("h_separation", 6)
	stats.add_theme_constant_override("v_separation", 4)
	_unit_reference_body.add_child(stats)
	stats.add_child(IronTheme.make_badge("攻击 %s" % str(info.attack), "rust"))
	stats.add_child(IronTheme.make_badge("防御 %s" % str(info.defense), "steel"))
	stats.add_child(IronTheme.make_badge("机动 %s" % str(info.speed), "moss"))

	var counters := PackedStringArray(info.get("counters", []))
	var threats := PackedStringArray(info.get("countered_by", []))
	if not counters.is_empty():
		_unit_reference_body.add_child(IronTheme.make_label("克制：%s" % "、".join(counters), 12, IronTheme.MOSS_BRIGHT, false, true))
	if not threats.is_empty():
		_unit_reference_body.add_child(IronTheme.make_label("需留意：%s" % "、".join(threats), 12, IronTheme.RUST_BRIGHT, false, true))
	var note := IronTheme.make_label(str(info.combat_note), 11, IronTheme.INK_SECONDARY, false, true)
	note.name = "UnitReferenceCombatNote"
	_unit_reference_body.add_child(note)
	_unit_reference_overlay.show()
	close.grab_focus()


func _hide_unit_reference() -> void:
	if _unit_reference_overlay == null:
		return
	_unit_reference_overlay.hide()
	if is_instance_valid(_unit_reference_source) and _unit_reference_source.is_visible_in_tree():
		_unit_reference_source.grab_focus()
	_unit_reference_source = null


func _add_legion_rename(card: VBoxContainer, caption: HBoxContainer, legion: Dictionary) -> void:
	var lid := str(legion.get("id", ""))
	var stored := str(legion.get("name", ""))
	var edit_btn := Button.new()
	edit_btn.name = "RenameLegion"
	edit_btn.text = "改名"
	edit_btn.tooltip_text = "修改此军团的名称"
	IronTheme.style_button(edit_btn, "ghost", true)
	caption.add_child(edit_btn)

	var edit_row := HBoxContainer.new()
	edit_row.name = "LegionRenameRow"
	edit_row.add_theme_constant_override("separation", 4)
	card.add_child(edit_row)
	edit_row.hide()
	var name_edit := LineEdit.new()
	name_edit.name = "LegionNameEdit"
	name_edit.placeholder_text = "输入新的军团名"
	name_edit.tooltip_text = "最多 %d 个字符，按 Enter 确定，Esc 取消" % TurnEngine.LEGION_NAME_MAX_LENGTH
	name_edit.max_length = TurnEngine.LEGION_NAME_MAX_LENGTH
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.add_theme_font_size_override("font_size", IronTheme.scaled_font_size(12))
	edit_row.add_child(name_edit)
	var confirm := Button.new()
	confirm.name = "ConfirmLegionRename"
	confirm.text = "确定"
	IronTheme.style_button(confirm, "moss", true)
	edit_row.add_child(confirm)
	var cancel := Button.new()
	cancel.name = "CancelLegionRename"
	cancel.text = "取消"
	IronTheme.style_button(cancel, "ghost", true)
	edit_row.add_child(cancel)

	edit_btn.pressed.connect(func() -> void:
		edit_row.visible = not edit_row.visible
		if edit_row.visible:
			name_edit.text = stored
			name_edit.grab_focus()
			name_edit.select_all()
			confirm.disabled = stored.strip_edges().is_empty()
	)
	cancel.pressed.connect(func() -> void:
		edit_row.hide()
		edit_btn.grab_focus()
	)
	name_edit.text_changed.connect(func(current: String) -> void:
		confirm.disabled = current.strip_edges().is_empty()
	)
	name_edit.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			name_edit.accept_event()
			edit_row.hide()
			edit_btn.grab_focus()
	)
	var confirm_name := func() -> void:
		var selected := name_edit.text.strip_edges()
		if selected.is_empty():
			return
		if selected == stored:
			edit_row.hide()
			edit_btn.grab_focus()
			return
		action_requested.emit({"type": "RENAME_LEGION", "legionId": lid, "name": selected})
	confirm.pressed.connect(confirm_name)
	name_edit.text_submitted.connect(func(_text: String) -> void: confirm_name.call())


func _add_legion_replenish_limit(card: VBoxContainer, legion: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	card.add_child(row)
	var hint := IronTheme.make_label("每月补员上限", 11, IronTheme.INK_SECONDARY)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(hint)
	var lid := str(legion.get("id", ""))
	var current := int(legion.get("autoReplenishLimit", TurnEngine.AUTO_REPLENISH_DEFAULT_LIMIT))
	var limit := SpinBox.new()
	limit.name = "LegionReplenishLimit"
	limit.custom_minimum_size.x = 70.0
	limit.min_value = 1.0
	limit.max_value = TurnEngine.AUTO_REPLENISH_MAX_LIMIT
	limit.step = 1.0
	limit.suffix = "人"
	limit.value = current
	limit.add_theme_font_size_override("font_size", IronTheme.scaled_font_size(12))
	limit.tooltip_text = "可设 1–%d 人。不会超过实缺人数，征募条件和可用资源也会影响实补人数。" % TurnEngine.AUTO_REPLENISH_MAX_LIMIT
	row.add_child(limit)
	var save := Button.new()
	save.name = "ApplyLegionReplenishLimit"
	save.text = "应用"
	save.tooltip_text = "应用此军团的月度补员上限"
	IronTheme.style_button(save, "ghost", true)
	row.add_child(save)
	save.pressed.connect(func() -> void:
		limit.apply()
		var selected := int(limit.value)
		if selected != current:
			action_requested.emit({"type": "SET_LEGION_REPLENISH_LIMIT", "legionId": lid, "limit": selected})
	)


func _supply_label(supply: Dictionary) -> String:
	var change := roundi((float(supply.mult) - 1.0) * 100.0)
	if change == 0:
		return "%s · 维护费基准" % str(supply.name)
	return "%s · 维护费 %s%d%%" % [str(supply.name), "+" if change > 0 else "−", absi(change)]


func _colony_controls(h: Dictionary, tiles: Dictionary) -> void:
	var team: Dictionary = _state.get("colonists", {})
	var kind: String = _regions.get(h.id, "")
	if not kind.is_empty():
		var extra := Sea.FREIGHT_LOSS if _cut_off.has(h.id) else 0
		var text := "%s · 运回损耗 %d%% · 控制目标 −%d" % ["海上飞地" if kind == "sea" else "陆上飞地", TerritoryEngine.ENCLAVE_LOSS[kind] + extra, TerritoryEngine.ENCLAVE_CONTROL[kind]]
		if extra > 0: text += "\n海运受封锁，损耗已增加 %d 个百分点。" % extra
		var info := IronTheme.make_label(text, 12, IronTheme.AMBER, false, true)
		info.tooltip_text = "从这里发起地区贸易，每件多付 %d 金。以己方陆地连通庄园后解除惩罚。" % TerritoryEngine.ENCLAVE_FREIGHT[kind]
		_drawer_body.add_child(info)
	if h.get("outpost") is Dictionary and h.outpost.get("ownerId") == "player" and h.outpost.has("colony"):
		var op: Dictionary = h.outpost
		_drawer_body.add_child(IronTheme.make_label("%d 人筹建殖民据点 · 余 %d 月%s" % [op.people, op.monthsLeft, " · 竣工开港" if op.colony == "sea" else ""], 13, IronTheme.MOSS_BRIGHT, true, true))
		_drawer_body.add_child(IronTheme.make_label("落成后才纳入版图，期间若被占领或出现敌军，筹建会失败。", 11, IronTheme.INK_SECONDARY, false, true))
	if team.is_empty():
		if h.ownerId != "player" or not kind.is_empty() or h.terrain == "ocean": return
		var why := TerritoryEngine.check_recruit(_state, h, _regions)
		var recruit := Button.new()
		recruit.name = "RecruitColonists"
		var cost := TerritoryEngine.COLONY_COST
		recruit.text = "招募殖民队 · %d 人\n%d金 %d粮 %d木" % [TerritoryEngine.SETTLERS, cost.gold, cost.food, cost.wood]
		recruit.tooltip_text = why if not why.is_empty() else "每月一格，陆地减 2 人，海上减 3 人。到港后可花 %d 金租船出海。" % TerritoryEngine.SEA_FARE
		recruit.disabled = not why.is_empty()
		IronTheme.style_button(recruit, "steel", true)
		recruit.pressed.connect(func(): action_requested.emit({"type":"RECRUIT_COLONISTS", "hexId":h.id}))
		_drawer_body.add_child(recruit)
		return
	if team.hexId != h.id: return
	if not _colonists_active:
		var select := Button.new()
		select.text = "选中殖民队 · %d 人" % team.people
		IronTheme.style_button(select, "steel", true)
		select.pressed.connect(_locate_colony)
		_drawer_body.add_child(select)
		return
	var site := TerritoryEngine.colony_site(_state, tiles)
	var tip := "右键移动" if team.movesLeft > 0 else "本月已移动"
	_drawer_body.add_child(IronTheme.make_label("殖民队 %d 人 · %s" % [team.people, tip], 13, IronTheme.BRONZE_BRIGHT, true, true))
	_drawer_body.add_child(IronTheme.make_label("每月一格。陆地减 2 人，海上减 3 人。至少 8 人才能建点，登陆后就地建点可开港。", 11, IronTheme.INK_SECONDARY, false, true))
	if site.has("error"):
		_drawer_body.add_child(IronTheme.make_label(site.error, 11, IronTheme.AMBER, false, true))
	else:
		var found := Button.new()
		found.name = "FoundColony"
		found.text = "建立殖民据点 · %d 个月%s" % [site.months, " · 自动开港" if site.kind == "sea" else ""]
		found.tooltip_text = "队员留下施工。落成前仍是无主地，须防范敌军进入。"
		IronTheme.style_button(found, "primary", true)
		found.pressed.connect(func(): action_requested.emit({"type":"FOUND_COLONY"}))
		_drawer_body.add_child(found)
	var disband := Button.new()
	disband.text = "解散殖民队"
	disband.tooltip_text = "物资不返还。只有在己方实控领土解散，幸存者才会回归。"
	IronTheme.style_button(disband, "ghost", true)
	disband.pressed.connect(func():
		if disband.text == "解散殖民队":
			disband.text = "确认解散 · " + ("%d 人归队" % team.people if h.ownerId == "player" and h.get("occupierId") == null else "全员离队")
		else:
			action_requested.emit({"type":"DISBAND_COLONISTS"})
	)
	_drawer_body.add_child(disband)


func _harbor_controls(tile: Dictionary, active_legion: Dictionary) -> void:
	var controls := NavalControls.new()
	_naval_controls = controls
	_drawer_body.add_child(controls)
	controls.order_requested.connect(action_requested.emit)
	controls.breakout_requested.connect(_preview_breakout)
	controls.fleet_selected.connect(focus_fleet)
	controls.trade_preview_requested.connect(_preview_trade)
	controls.route_selected.connect(focus_sea_route)
	controls.boarding_requested.connect(_begin_sea_order.bind("embark"))
	controls.landing_requested.connect(func(ids: Array) -> void: _begin_sea_order("land", ids))
	controls.sailing_requested.connect(_preview_order)
	controls.district_requested.connect(jump_to_district.emit)
	controls.present(_state, tile, _canvas.hex_by_id, _canvas.fleets_by_hex, active_legion, _active_fleet(), _colonists_active, _canvas.vision_visible, _route_id, _office_prefs)


func _add_resource_card(selected_hex: Dictionary, ntype: String) -> void:
	var nlore: Dictionary = WorldLore.NODE_LORE.get(ntype, {})
	var nyields := IronTheme.get_node_yields(ntype)
	var node_box := PanelContainer.new()
	node_box.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 4, 1, 8, 6))
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 4)
	node_box.add_child(nv)
	nv.add_child(IronTheme.make_label("资源点特性", 11, IronTheme.INK_MUTED))
	nv.add_child(IronTheme.make_label(str(nlore.get("name", ntype)), 13, IronTheme.BRONZE_BRIGHT, true))
	if ntype == "none" and (_colonists_active or (selected_hex.get("outpost") is Dictionary and selected_hex.outpost.has("colony"))):
		nv.add_child(IronTheme.make_label("在荒野建成殖民据点后，这里会成为村庄。渡海登陆后就地建点则会成为港口。", 11, IronTheme.INK_SECONDARY, false, true))
	elif nlore.has("flavor"):
		nv.add_child(IronTheme.make_label(str(nlore["flavor"]), 11, IronTheme.INK_SECONDARY, false, true))

	var yield_flow := HFlowContainer.new()
	yield_flow.add_theme_constant_override("h_separation", 4)
	yield_flow.add_theme_constant_override("v_separation", 4)
	for yk in nyields.keys():
		var yv := float(nyields[yk])
		if yv > 0.0:
			yield_flow.add_child(IronTheme.make_badge("+%d %s/月" % [int(round(yv)), IronTheme.res_short(str(yk))], "moss"))
	if ntype == "ancient_ruin":
		var ruin_txt := "遗迹已探索" if bool(selected_hex.get("ruinExplored", false)) else "进驻可探索遗物"
		yield_flow.add_child(IronTheme.make_badge(ruin_txt, "arcane"))
	if yield_flow.get_child_count() > 0:
		nv.add_child(yield_flow)
	else:
		yield_flow.free()
	_drawer_body.add_child(node_box)


func _add_district_stats(selected_hex: Dictionary, dist_id: String, vis_state: String) -> void:
	# 守军 & 领地区块双格
	var info_grid := GridContainer.new()
	info_grid.columns = 2
	info_grid.add_theme_constant_override("h_separation", 6)
	var g_box := PanelContainer.new()
	g_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g_box.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 4, 1, 8, 6))
	var gv := VBoxContainer.new()
	gv.add_child(IronTheme.make_label("守军战力", 11, IronTheme.INK_MUTED))
	gv.add_child(IronTheme.make_label("%d" % int(selected_hex.get("garrisonPower", 0)) if vis_state == "visible" else "未知", 14, IronTheme.INK_PRIMARY, true))
	g_box.add_child(gv)
	info_grid.add_child(g_box)

	var d_box := PanelContainer.new()
	d_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_box.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 4, 1, 8, 6))
	var dv := VBoxContainer.new()
	dv.add_child(IronTheme.make_label("领地区块", 11, IronTheme.INK_MUTED))
	var district: Dictionary = GameConstants.lookup(_state.districts, dist_id) if selected_hex.ownerId == "player" else {}
	var built := "已建 · %d槽" % district.maxBuildings if not district.is_empty() else "已建"
	dv.add_child(IronTheme.make_label(built if not dist_id.is_empty() else "未开辟", 13, IronTheme.BRONZE_BRIGHT if not dist_id.is_empty() else IronTheme.INK_SECONDARY, true))
	d_box.add_child(dv)
	info_grid.add_child(d_box)
	_drawer_body.add_child(info_grid)


func _rebuild_drawer(
	selected_hex: Dictionary,
	active_legion: Dictionary,
	hex_by_id: Dictionary,
	faction_by_id: Dictionary,
	legions_by_hex: Dictionary,
	attack_ids: Dictionary,
	vision: Dictionary = {}
) -> void:
	if _drawer_hex_id != _selected_hex_id:
		_drawer_hex_id = _selected_hex_id
		_office_prefs = {}
		(_drawer_body.get_parent() as ScrollContainer).scroll_vertical = 0
	IronTheme.clear_children(_drawer_body)
	_naval_controls = null
	if selected_hex.is_empty():
		_drawer_body.add_child(IronTheme.make_label("点击任意六边形地块查看资源特性、守军与战略指令。", 12, IronTheme.INK_MUTED, false, true))
		return

	var hid := str(selected_hex.get("id", ""))
	var terrain := str(selected_hex.get("terrain", "ocean"))
	var zone := str(selected_hex.get("zone", "ocean"))
	var vis_state := HexMapEngine.get_hex_visibility(selected_hex, vision) if not vision.is_empty() else "visible"
	var owner_id: Variant = selected_hex.get("ownerId", null)
	var is_player := owner_id != null and str(owner_id) == "player"
	var is_raider_camp := owner_id != null and str(owner_id) == "raiders"
	var owner_fac: Dictionary = {}
	if owner_id != null and not is_player and not is_raider_camp and faction_by_id.has(str(owner_id)):
		owner_fac = faction_by_id[str(owner_id)]

	if vis_state != "visible" and _canvas.merchants_by_hex.has(hid):
		# 外港只回报己方船位，不借此揭开港口、工事、驻军和外邦船只。
		_drawer_body.add_child(IronTheme.make_label("商船停靠外港", 15, IronTheme.INK_PRIMARY, true, true))
		_drawer_body.add_child(IronTheme.make_label("暂无岸上视野", 11, IronTheme.INK_MUTED))
		_harbor_controls(selected_hex, {})
		return
	if vis_state == "unexplored":
		var u_head := HBoxContainer.new()
		var u_title := IronTheme.make_label("未知迷雾地带", 15, IronTheme.INK_PRIMARY, true)
		u_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		u_head.add_child(u_title)
		u_head.add_child(IronTheme.make_badge("(%d,%d)" % [int(selected_hex.get("q", 0)), int(selected_hex.get("r", 0))]))
		_drawer_body.add_child(u_head)
		_drawer_body.add_child(IronTheme.make_badge("未探索区域 · 地形与敌情未知", "steel"))
		_drawer_body.add_child(IronTheme.make_label("派遣军团靠近，或让骠骑兵占军团三成以上（没有骑兵的种族改由空骑侦察），可提前探明此地迷雾；盲目踏入隐蔽地形可能遭遇伏击。", 11, IronTheme.INK_SECONDARY, false, true))
		if terrain != "ocean" and not active_legion.is_empty():
			var leg_hid := str(active_legion.get("hexId", ""))
			var leg_hex: Dictionary = hex_by_id.get(leg_hid, {})
			var dist_steps := HexMapEngine.hex_distance(leg_hex, selected_hex) if not leg_hex.is_empty() else 99
			var can_reach := int(active_legion.get("size", 0)) > 0 and HexMapEngine.legion_total_moves_left(active_legion) > 0 and dist_steps == 1
			var c_prev := ActionPreview.preview_combat(_state, str(active_legion.get("id", "")), hid, _nav)
			if not c_prev.is_empty():
				_drawer_body.add_child(_build_combat_preview_box(c_prev))
			var btn_exp_fog := Button.new()
			btn_exp_fog.text = "%s · 探路进军" % str(active_legion.get("name", ""))
			btn_exp_fog.disabled = not can_reach
			IronTheme.style_button(btn_exp_fog, "primary", false)
			var lid := str(active_legion.get("id", ""))
			btn_exp_fog.pressed.connect(func() -> void:
				action_requested.emit({"type": "MOVE_OR_ATTACK_LEGION", "legionId": lid, "targetHexId": hid})
			)
			_drawer_body.add_child(btn_exp_fog)
		return

	# 标题与坐标
	var head := HBoxContainer.new()
	var title_lbl := IronTheme.make_label(str(selected_hex.get("name", hid)), 15, IronTheme.INK_PRIMARY, true, true)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_lbl)
	head.add_child(IronTheme.make_badge("(%d,%d)" % [int(selected_hex.get("q", 0)), int(selected_hex.get("r", 0))]))
	_drawer_body.add_child(head)
	var primary := VBoxContainer.new()
	primary.add_theme_constant_override("separation", 4)
	_drawer_body.add_child(primary)
	if not owner_fac.is_empty() and owner_fac.get("discovered", false):
		var inspect := Button.new()
		inspect.text = "查看国家与外交 ›"
		IronTheme.style_button(inspect, "steel", true)
		inspect.pressed.connect(func() -> void: country_inspect_requested.emit(str(owner_id)))
		primary.add_child(inspect)
		if active_legion.is_empty():
			primary.add_child(IronTheme.make_label("取消队伍选择，右键此地查看宣称选项。", 11, IronTheme.INK_SECONDARY, false, true))
	if vis_state == "visible" and (is_navy_selected() or _canvas.fleets_by_hex.has(hid) or _colonists_active or _state.get("shipOrders", []).any(func(order: Dictionary) -> bool: return order.ownerId == "player" and order.hexId == hid)):
		_harbor_controls(selected_hex, active_legion)
	_colony_controls(selected_hex, hex_by_id)
	if str(owner_id).begins_with("caravan-"):
		_drawer_body.add_child(IronTheme.make_badge("中立行商 · 永久中立", "moss"))
		_drawer_body.add_child(IronTheme.make_label("只驻守本格，不扩张。各国共享有限货源，军团不可进攻。每季补充少量货物。", 13, IronTheme.INK_SECONDARY, false, true))
		var visit := Button.new()
		visit.text = "查看报价与商路"
		IronTheme.style_button(visit,"moss")
		visit.pressed.connect(func(): open_market.emit(str(owner_id)))
		_drawer_body.add_child(visit)
		return
	var deposit := HexMapEngine.strategic_resource(selected_hex)
	if deposit == "coal":
		_drawer_body.add_child(IronTheme.make_label("煤矿场 · 设区并研究采煤后可建矿", 12, IronTheme.MOSS_BRIGHT, false, true))
	elif deposit != "": _drawer_body.add_child(IronTheme.make_badge("当地资源 · "+IronTheme.res_name(deposit),"moss"))

	# 标签流
	var tags := HFlowContainer.new()
	tags.add_theme_constant_override("h_separation", 5)
	tags.add_theme_constant_override("v_separation", 4)
	tags.add_child(IronTheme.make_badge(str(WorldLore.CONTINENT_LABELS.get(zone, zone))))
	tags.add_child(IronTheme.make_badge(str(WorldLore.TERRAIN_LABELS.get(terrain, terrain))))
	if terrain != "ocean":
		var move_cost := int(GameConstants.TERRAIN_MOVE_COSTS.get(terrain, 1))
		tags.add_child(IronTheme.make_badge("移耗 %d" % move_cost, "steel"))
		var def_pct := int(MilitaryEngine.TERRAIN.get(terrain, 0))
		if def_pct > 0:
			tags.add_child(IronTheme.make_badge("地形防 +%d%%" % def_pct, "moss"))
	if is_player:
		tags.add_child(IronTheme.make_badge("我方领土", "bronze"))
	elif is_raider_camp:
		tags.add_child(IronTheme.make_badge("荒野游匪营寨", "rust"))
	elif not owner_fac.is_empty():
		var rel_key := str(owner_fac.get("relation", "neutral"))
		var rel_str := str(WorldLore.RELATION_LABELS.get(rel_key, rel_key))
		var fac_badge := IronTheme.make_badge("%s · %s" % [str(owner_fac.get("name", "")), rel_str], "default", Color(str(owner_fac.get("color", "#c89b54"))))
		var fac_id := str(owner_id)
		if WorldLore.FACTION_LORE.has(fac_id):
			fac_badge.tooltip_text = str(WorldLore.FACTION_LORE[fac_id])
		tags.add_child(fac_badge)
	elif terrain != "ocean":
		tags.add_child(IronTheme.make_badge("无主荒野"))
	if terrain != "ocean" and HexMapEngine.is_coastal_hex(selected_hex, hex_by_id):
		tags.add_child(IronTheme.make_badge("沿海"))
	if _canvas.hub_ids.has(hid): tags.add_child(IronTheme.make_badge("贸易中心","moss"))
	if _canvas.hub_ids.has(hid) or (not owner_fac.is_empty() and owner_fac.get("capitalHexId") == hid and owner_fac.get("discovered",false)):
		var market_button := Button.new()
		market_button.text = "查看地区市场"
		IronTheme.style_button(market_button,"moss",true)
		market_button.pressed.connect(func(): open_market.emit("" if is_player else str(owner_id)))
		tags.add_child(market_button)
	var tp_lv := int(_canvas.trade_port_hex_ids.get(hid, 0))
	if tp_lv > 0:
		tags.add_child(IronTheme.make_badge("殖民港" if selected_hex.get("colony") == "sea" else "贸易港 %d 级" % tp_lv, "bronze"))
	if vis_state == "visible" and int(selected_hex.get("npcShipyard", 0)) > 0:
		tags.add_child(IronTheme.make_badge("造船厂 %d 级" % int(selected_hex.npcShipyard), "steel"))
	if vis_state == "visible" and int(selected_hex.get("npcNavalAcademy", 0)) > 0:
		tags.add_child(IronTheme.make_badge("海军学院 %d 级" % int(selected_hex.npcNavalAcademy), "bronze"))
	if vis_state == "fog":
		tags.add_child(IronTheme.make_badge("战争迷雾 · 实时敌情未知", "amber"))
	var supply: Dictionary = SUPPLY_ZONES.get(_canvas.supply_zones.get(hid, ""), {})
	if not supply.is_empty():
		tags.add_child(IronTheme.make_badge("补给 · " + _supply_label(supply), "default", supply.color))
	_drawer_body.add_child(tags)

	var sea_note := _sea_note(hid)
	if not sea_note.is_empty():
		_drawer_body.add_child(SeaBook.card(sea_note, _show_sea_book))
	var t_sum := str(WorldLore.TERRAIN_SUMMARY.get(terrain, ""))
	if not t_sum.is_empty():
		_drawer_body.add_child(IronTheme.make_label(t_sum, 11, IronTheme.INK_SECONDARY, false, true))

	# 海上没有陆地的「无主荒野」与未开辟区块，仍保留真实资源点和军情。
	var ntype := str(selected_hex.get("nodeType", "none"))
	if terrain != "ocean" or ntype != "none":
		_add_resource_card(selected_hex, ntype)

	if not owner_fac.is_empty() and str(owner_fac.get("capitalHexId", "")) == hid:
		var fac_id := str(owner_id)
		if WorldLore.FACTION_LORE.has(fac_id):
			_drawer_body.add_child(IronTheme.make_label(str(WorldLore.FACTION_LORE[fac_id]), 11, IronTheme.INK_SECONDARY, false, true))

	var dist_id := str(selected_hex.get("districtId", "")) if selected_hex.get("districtId", null) != null else ""
	if terrain != "ocean" or not dist_id.is_empty() or (vis_state == "visible" and int(selected_hex.get("garrisonPower", 0)) > 0):
		_add_district_stats(selected_hex, dist_id, vis_state)

	# 战时占领
	var occ_v: Variant = selected_hex.get("occupierId", null)
	if occ_v != null:
		var occ_name := "我军" if str(occ_v) == "player" else str((faction_by_id.get(str(occ_v), {}) as Dictionary).get("name", "敌军"))
		var occ_badge := IronTheme.make_badge("被%s占领" % occ_name, "moss" if str(occ_v) == "player" else "rust")
		occ_badge.tooltip_text = "占领计入战争分数，归属待和谈兑现；被占领地块停止产出"
		_drawer_body.add_child(occ_badge)

	# 控制力（我方领土）/ 哨站（无主之地）
	if is_player and terrain != "ocean":
		if _control_targets.is_empty():
			_control_targets = TerritoryEngine.control_targets(_state, hex_by_id)
		var ct: Dictionary = _control_targets.get(hid, {})
		var cur_c := TerritoryEngine.control_of(selected_hex)
		var c_badge := IronTheme.make_badge("控制力 %d/100 · 趋向 %d" % [cur_c, int(ct.get("target", cur_c))], "moss" if cur_c >= 60 else ("amber" if cur_c >= GameConstants.CONTROL_LOW else "rust"))
		c_badge.tooltip_text = "基准（距最近区块）%d ＋ 驻军 %d ＋ 地方长官 %d ＋ 官道 %d － 超出帝国容量 %d － 飞地 %d\n控制力折算 ×%d%%；控制力达 %d 方可开辟区块" % [
			int(ct.get("base", 0)), int(ct.get("garrison", 0)), int(ct.get("governor", 0)), int(ct.get("road", 0)), -int(ct.get("overCapacity", 0)), -int(ct.get("isolation", 0)),
			roundi(TerritoryEngine.control_output_mult(selected_hex) * 100.0), GameConstants.CONTROL_MIN_FOR_DISTRICT]
		_drawer_body.add_child(c_badge)
		if bool(selected_hex.get("hasRoad", false)):
			var r_badge := IronTheme.make_badge("已通官道（控制 +%d · 移耗 1）" % GameConstants.ROAD_CONTROL_BONUS, "bronze")
			r_badge.tooltip_text = "我方部队在已通官道领土内步进仅耗 1 点机动，并享有额外内线加速"
			_drawer_body.add_child(r_badge)
		else:
			var r_chk := TerritoryEngine.check_road(_state, hid, hex_by_id)
			var btn_road := Button.new()
			btn_road.text = "修筑官道 · %d金 %d石 %d木" % [int(GameConstants.ROAD_BUILD_COST.gold), int(GameConstants.ROAD_BUILD_COST.stone), int(GameConstants.ROAD_BUILD_COST.wood)]
			btn_road.disabled = not bool(r_chk.get("ok", false))
			btn_road.tooltip_text = ("提升本地控制力目标 +%d，并加速我方部队过境" % GameConstants.ROAD_CONTROL_BONUS) if bool(r_chk.get("ok", false)) else str(r_chk.get("reason", ""))
			IronTheme.style_button(btn_road, "default", true)
			btn_road.pressed.connect(func() -> void: action_requested.emit({"type": "BUILD_ROAD", "hexId": hid}))
			_drawer_body.add_child(btn_road)
		var unrest := int(selected_hex.get("unrest", 0))
		if unrest > 0:
			var u_badge := IronTheme.make_badge("民怨 %d/%d" % [unrest, GameConstants.UNREST_OUTBREAK], "rust" if unrest >= GameConstants.UNREST_WARNING else "amber")
			u_badge.tooltip_text = "控制力低于 %d、超出帝国容量或治安低落时累积，控制力 ≥ %d 或驻军时消退；满值时连片地块起事独立" % [GameConstants.CONTROL_LOW, GameConstants.CONTROL_MIN_FOR_DISTRICT]
			_drawer_body.add_child(u_badge)
			var btn_pac := Button.new()
			btn_pac.text = "赈济安抚（%d 金 · %d 影响力）" % [GameConstants.PACIFY_UNREST_GOLD, GameConstants.PACIFY_UNREST_INFLUENCE]
			btn_pac.tooltip_text = "本格与相邻我方地块民怨 -%d" % GameConstants.PACIFY_UNREST_AMOUNT
			IronTheme.style_button(btn_pac, "default", false)
			btn_pac.pressed.connect(func() -> void: action_requested.emit({"type": "PACIFY_UNREST", "hexId": hid}))
			_drawer_body.add_child(btn_pac)
	elif owner_id == null and terrain != "ocean" and not _colonists_active and not (selected_hex.get("outpost") is Dictionary and selected_hex.outpost.has("colony")):
		var op: Variant = selected_hex.get("outpost", null)
		if op is Dictionary:
			var op_owner := str((op as Dictionary).get("ownerId", ""))
			var op_name := "我方" if op_owner == "player" else str((faction_by_id.get(op_owner, {}) as Dictionary).get("name", "他国"))
			primary.add_child(IronTheme.make_badge("%s哨站筹建中 · %d 月后落成" % [op_name, int((op as Dictionary).get("monthsLeft", 1))], "amber" if op_owner != "player" else "moss"))
		else:
			var chk := TerritoryEngine.check_outpost(_state, hid, "player", hex_by_id)
			var op_cost: Dictionary = chk.get("cost", {})
			var btn_op := Button.new()
			btn_op.text = "建立哨站（%d 金 · %d 影响力）" % [int(op_cost.get("gold", 0)), int(op_cost.get("influence", 0))]
			btn_op.disabled = not bool(chk.get("ok", false))
			btn_op.tooltip_text = "花费金币与影响力，下月将此无主地块纳入版图（初始控制力 %d）" % GameConstants.CONTROL_START_OUTPOST
			btn_op.name = "BuildOutpost"
			btn_op.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			IronTheme.style_button(btn_op, "primary", false)
			btn_op.pressed.connect(func() -> void: action_requested.emit({"type": "BUILD_OUTPOST", "hexId": hid}))
			primary.add_child(btn_op)
			var status := "并入后可巩固控制力，开辟区块。" if IronTheme.can_node_expand_district(ntype) else "只能扩张领土，荒野无法开辟区块。"
			if not chk.ok: status = str(chk.reason) + "。" + status
			primary.add_child(IronTheme.make_label(status, 12, IronTheme.INK_SECONDARY if chk.ok else IronTheme.AMBER_BRIGHT, false, true))

	# 驻扎军团（迷雾下隐藏敌军细节）
	var stationed: Array = legions_by_hex.get(hid, []) if vis_state == "visible" else []
	if stationed.size() > 0:
		var s_box := PanelContainer.new()
		s_box.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 4, 1, 8, 6))
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 4)
		sv.add_child(IronTheme.make_label("驻扎军团", 11, IronTheme.INK_MUTED))
		for l_var in stationed:
			var l: Dictionary = l_var
			var mine := str(l.get("ownerId", "")) == "player"
			var is_raider_u := str(l.get("ownerId", "")) == "raiders"
			var fname := ""
			if is_raider_u:
				fname = "（荒野游匪）"
			elif not mine and faction_by_id.has(str(l.get("ownerId", ""))):
				fname = "（%s）" % str((faction_by_id[str(l.get("ownerId", ""))] as Dictionary).get("shortName", ""))
			var row := HBoxContainer.new()
			var nlbl := IronTheme.make_label("%s%s" % [str(l.get("name", "")), fname], 12, IronTheme.BRONZE_BRIGHT if mine else IronTheme.RUST_BRIGHT, true, true)
			nlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(nlbl)
			row.add_child(IronTheme.make_label("%d人 攻%d/防%d" % [int(l.get("size", 0)), int(l.get("attack", 0)), int(l.get("defense", 0))], 11, IronTheme.INK_SECONDARY))
			sv.add_child(row)
		s_box.add_child(sv)
		_drawer_body.add_child(s_box)

	# 驻扎我方斥候队
	var local_scouts: Array = []
	for sc_var in _state.get("scouts", []):
		if sc_var is Dictionary and str((sc_var as Dictionary).get("hexId", "")) == hid:
			local_scouts.append(sc_var)
	if not local_scouts.is_empty():
		var sc_box := PanelContainer.new()
		sc_box.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.STEEL_BORDER, 4, 1, 8, 6))
		var scv := VBoxContainer.new()
		scv.add_theme_constant_override("separation", 4)
		scv.add_child(IronTheme.make_label("驻地斥候队（无作战能力 · 不可占地）", 11, IronTheme.STEEL_BRIGHT, true))
		for sc_item in local_scouts:
			var sc: Dictionary = sc_item
			var scid := str(sc.get("id", ""))
			var srow := HBoxContainer.new()
			srow.add_theme_constant_override("separation", 6)
			var slbl := IronTheme.make_label("%s · 机动%d/%d · 视野%d" % [str(sc.get("name", "")), int(sc.get("movesLeft", 0)), int(sc.get("mobility", 6)), int(sc.get("visionRadius", 3))], 11, IronTheme.INK_PRIMARY, false, true)
			slbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			srow.add_child(slbl)
			var b_dis := Button.new()
			b_dis.text = "遣散"
			IronTheme.style_button(b_dis, "ghost", true)
			b_dis.pressed.connect(func() -> void: action_requested.emit({"type": "DISBAND_SCOUT", "scoutId": scid}))
			srow.add_child(b_dis)
			scv.add_child(srow)
		sc_box.add_child(scv)
		_drawer_body.add_child(sc_box)

	if owner_id == "player" and terrain != "ocean" and EconomyEngine.has_building(_state, "tavern"):
		var cur_sc_cnt := (_state.get("scouts", []) as Array).size()
		var cap_sc := TurnEngine.get_scout_cap(_state)
		if cur_sc_cnt < cap_sc:
			var btn_rsc := Button.new()
			btn_rsc.text = "在此招募斥候 · %d金（%d/%d）" % [GameConstants.SCOUT_RECRUIT_GOLD, cur_sc_cnt, cap_sc]
			btn_rsc.disabled = float((_state.get("resources", {}) as Dictionary).get("gold", 0.0)) < float(GameConstants.SCOUT_RECRUIT_GOLD)
			IronTheme.style_button(btn_rsc, "steel", true)
			btn_rsc.pressed.connect(func() -> void: action_requested.emit({"type": "CREATE_SCOUT", "hexId": hid}))
			_drawer_body.add_child(btn_rsc)

	# 战略操作区
	if terrain == "ocean":
		if not active_legion.is_empty() and (bool(active_legion.get("isEmbarked", false)) or MilitaryEngine.is_pure_air_legion(active_legion)):
			var leg_hid_o := str(active_legion.get("hexId", ""))
			var leg_hex_o: Dictionary = hex_by_id.get(leg_hid_o, {})
			var dist_o := HexMapEngine.hex_distance(leg_hex_o, selected_hex) if not leg_hex_o.is_empty() else 99
			var can_sail := int(active_legion.get("size", 0)) > 0 and int(active_legion.get("movesLeft", 0)) > 0 and dist_o == 1
			_drawer_body.add_child(HSeparator.new())
			var btn_sail := Button.new()
			var is_air_fly := MilitaryEngine.is_pure_air_legion(active_legion)
			btn_sail.text = "%s · %s" % [str(active_legion.get("name", "")), "空军飞越" if is_air_fly else "舰队航行"]
			btn_sail.disabled = not can_sail
			IronTheme.style_button(btn_sail, "primary", false)
			var lid_o := str(active_legion.get("id", ""))
			btn_sail.pressed.connect(func() -> void:
				action_requested.emit({"type": "MOVE_OR_ATTACK_LEGION", "legionId": lid_o, "targetHexId": hid})
			)
			_drawer_body.add_child(btn_sail)
	elif terrain != "ocean":
		if not active_legion.is_empty():
			_drawer_body.add_child(HSeparator.new())
			var leg_hid := str(active_legion.get("hexId", ""))
			var leg_hex: Dictionary = hex_by_id.get(leg_hid, {})
			var dist_steps := HexMapEngine.hex_distance(leg_hex, selected_hex) if not leg_hex.is_empty() else 99
			var can_reach := int(active_legion.get("size", 0)) > 0 and HexMapEngine.legion_total_moves_left(active_legion) > 0 and dist_steps == 1
			var is_attack := attack_ids.has(hid)

			if leg_hid != hid and int(active_legion.get("size", 0)) > 0:
				var sel_legions := _get_selected_legions()
				var adj_ids: Array[String] = []
				for sl_var in sel_legions:
					var sl: Dictionary = sl_var
					if int(sl.get("size", 0)) > 0 and int(sl.get("movesLeft", 0)) > 0:
						var slh: Dictionary = hex_by_id.get(str(sl.get("hexId", "")), {})
						if not slh.is_empty() and HexMapEngine.hex_distance(slh, selected_hex) == 1:
							adj_ids.append(str(sl.get("id", "")))
				if vis_state == "visible" and adj_ids.size() >= 2 and _is_hex_hostile_for_player(selected_hex):
					var cap_ids := adj_ids.slice(0, mini(adj_ids.size(), GameConstants.JOINT_ATTACK_MAX_LEGIONS))
					var j_prev := ActionPreview.preview_joint_combat(_state, cap_ids, hid, _nav)
					if not j_prev.is_empty():
						_drawer_body.add_child(_build_combat_preview_box(j_prev))
					var btn_joint := Button.new()
					btn_joint.text = "发起联军总攻（%d 支）" % cap_ids.size()
					IronTheme.style_button(btn_joint, "danger", false)
					btn_joint.pressed.connect(func() -> void:
						action_requested.emit({"type": "JOINT_ATTACK", "legionIds": cap_ids, "targetHexId": hid})
					)
					_drawer_body.add_child(btn_joint)
				else:
					var c_prev := ActionPreview.preview_combat(_state, str(active_legion.get("id", "")), hid, _nav)
					if not c_prev.is_empty():
						_drawer_body.add_child(_build_combat_preview_box(c_prev))

			var btn_march := Button.new()
			btn_march.text = "%s · %s" % [str(active_legion.get("name", "")), "探路进军" if vis_state != "visible" else ("发起攻占" if is_attack else "行军进驻")]
			btn_march.disabled = not can_reach
			IronTheme.style_button(btn_march, "danger" if is_attack else "primary", false)
			var lid := str(active_legion.get("id", ""))
			btn_march.pressed.connect(func() -> void:
				action_requested.emit({
					"type": "MOVE_OR_ATTACK_LEGION",
					"legionId": lid,
					"targetHexId": hid,
				})
			)
			_drawer_body.add_child(btn_march)

			if dist_steps > 1 or _selected_legion_ids.size() > 1:
				var march_ids: Array[String] = []
				for sl_var in _get_selected_legions():
					if int((sl_var as Dictionary).get("size", 0)) > 0:
						march_ids.append(str((sl_var as Dictionary).get("id", "")))
				if not march_ids.is_empty():
					var btn_multi := Button.new()
					btn_multi.text = ("联合集结至此（%d 支）" % march_ids.size()) if march_ids.size() > 1 else "多步 / 跨月行军至此"
					IronTheme.style_button(btn_multi, "moss", false)
					btn_multi.pressed.connect(func() -> void:
						action_requested.emit({"type": "MARCH_LEGIONS", "legionIds": march_ids, "targetHexId": hid})
					)
					_drawer_body.add_child(btn_multi)

			if not can_reach and leg_hid != hid:
				var reason := ""
				if int(active_legion.get("size", 0)) <= 0:
					reason = "所选军团尚无兵员，请先前往「军团与人物」征募。"
				elif HexMapEngine.legion_total_moves_left(active_legion) <= 0:
					reason = "%s 本月机动力已耗尽，下月自动恢复。" % str(active_legion.get("name", ""))
				else:
					reason = "需位于相邻六边形格方可一步行军或进攻（当前距离 %d 格）。" % dist_steps
				_drawer_body.add_child(IronTheme.make_label(reason, 11, IronTheme.INK_MUTED, false, true))

		if is_player and not dist_id.is_empty():
			var btn_jump := Button.new()
			btn_jump.text = "前往建设此领地区块"
			IronTheme.style_button(btn_jump, "steel", false)
			btn_jump.pressed.connect(func() -> void: jump_to_district.emit(dist_id))
			btn_jump.name = "GoConstruction"
			primary.add_child(btn_jump)

		var stage_key := str(_state.get("stage", "manor_lord"))
		var max_districts := int((GameConstants.STAGE_DEFS.get(stage_key, {}) as Dictionary).get("maxDistricts", 3))
		var cur_districts := (_state.get("districts", []) as Array).size()
		if is_player and dist_id.is_empty() and IronTheme.can_node_expand_district(ntype):
			var name_input := LineEdit.new()
			name_input.placeholder_text = "区块名（默认：%s）" % str(selected_hex.get("name", ""))
			name_input.text = _custom_district_name
			name_input.max_length = 18
			name_input.text_changed.connect(func(t: String) -> void: _custom_district_name = t)
			primary.add_child(name_input)

			var btn_exp := Button.new()
			btn_exp.name = "FoundDistrict"
			btn_exp.text = "开辟为新领地区块 (%d/%d)" % [cur_districts, max_districts]
			var low_ctrl := TerritoryEngine.control_of(selected_hex) < GameConstants.CONTROL_MIN_FOR_DISTRICT
			btn_exp.disabled = cur_districts >= max_districts or low_ctrl or not EconomyEngine.has_resources(_state.resources, TurnEngine.DISTRICT_COST)
			btn_exp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			IronTheme.style_button(btn_exp, "primary", false)
			btn_exp.pressed.connect(func() -> void:
				var act := { "type": "EXPAND_DISTRICT", "hexId": hid }
				var trimmed := _custom_district_name.strip_edges()
				if not trimmed.is_empty():
					act["name"] = trimmed
				_custom_district_name = ""
				action_requested.emit(act)
			)
			primary.add_child(btn_exp)
			var hint := "已达当前爵位区块上限。" if cur_districts >= max_districts else LordPath.district_hint(_state, selected_hex)
			primary.add_child(IronTheme.make_label(hint, 12, IronTheme.AMBER if btn_exp.disabled else IronTheme.INK_BODY, false, true))
		elif is_player and dist_id.is_empty():
			primary.add_child(IronTheme.make_label("此地无法设区，优先选择良田、林地或矿场。", 12, IronTheme.INK_SECONDARY, false, true))
	primary.visible = primary.get_child_count() > 0


func _set_world_moves_open(open: bool) -> void:
	if _map_moves == null or _world_moves_button == null:
		return
	if open and world_history_requested.has_connections():
		_world_moves_button.set_pressed_no_signal(false)
		world_history_requested.emit()
		return
	_map_moves.visible = open
	_world_moves_button.set_pressed_no_signal(open)
	_set_world_moves_caption()
	if open:
		_rebuild_world_moves()
		_place_world_moves.call_deferred()


func _set_world_moves_caption() -> void:
	var count := (_state.get("lastWorldMoves", []) as Array).size()
	var arrow := "▴" if _map_moves.visible else "▾"
	if world_history_requested.has_connections(): arrow = "›"
	_world_moves_button.text = "动态 %d %s" % [count, arrow] if count > 0 else "动态 " + arrow


func _rebuild_world_moves() -> void:
	_set_world_moves_caption()
	if not _map_moves.visible:
		return
	var moves: Array = _state.get("lastWorldMoves", [])
	if _world_moves_revision == moves and _world_moves_box.get_child_count() > 0:
		return
	_world_moves_revision = moves.duplicate()
	IronTheme.clear_children(_world_moves_box)
	var head := IronTheme.make_label("本月世界势力动态", 13, IronTheme.BRONZE_BRIGHT, true)
	_world_moves_box.add_child(head)
	if moves.is_empty():
		_world_moves_box.add_child(IronTheme.make_label("本月暂无公开动向。", 12, IronTheme.INK_SECONDARY, false, true))
	else:
		for i in range(mini(moves.size(), 6)):
			_world_moves_box.add_child(IronTheme.make_label("• %s" % str(moves[i]), 12, IronTheme.INK_BODY, false, true))
	_place_world_moves.call_deferred()


func _place_world_moves() -> void:
	if _map_moves == null or not _map_moves.visible:
		return
	var width := clampf(_map_overlays.size.x * 0.56, 210.0, 360.0)
	_map_moves.custom_minimum_size.x = width
	for child: Control in _world_moves_box.get_children():
		child.custom_minimum_size.x = width - 24.0
		child.size.x = width - 24.0
	_map_moves.size = Vector2(width, 0.0)
	var button_rect := _world_moves_button.get_global_rect()
	var box_right := button_rect.end.x - global_position.x
	var box_top := button_rect.end.y - global_position.y + 6.0
	_map_moves.position = Vector2(maxf(8.0, box_right - width), box_top)
	await get_tree().process_frame
	if _map_moves.visible:
		_map_moves.size = Vector2(width, _map_moves.get_combined_minimum_size().y)


func has_cancelable_interaction() -> bool:
	if not is_visible_in_tree() or _state.is_empty():
		return false
	if _unit_reference_overlay != null and _unit_reference_overlay.visible:
		return true
	if _map_moves != null and _map_moves.is_visible_in_tree():
		return true
	if _planning or (_canvas != null and (not _canvas.trade_block.is_empty() or not _canvas.trade_preview.is_empty())):
		return true
	if _colonists_active or not _active_fleet_id.is_empty() or _selected_legion_ids.size() > 1:
		return true
	var unit := _order_unit()
	if not unit.get("march", []).is_empty():
		return true
	var act: Dictionary = _player_legions.get(_active_legion_id, {})
	return not act.is_empty() and act.get("marchTargetHexId", null) != null


func _map_shortcuts_enabled() -> bool:
	# The main desk disables its focus tree while a modal is open.
	var node: Node = self
	while node is Control:
		if (node as Control).focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED:
			return false
		node = node.get_parent()
	return true

func stop_camera_motion() -> void:
	_canvas.stop_motion()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode in HexCanvas.PAN_KEYS:
		if not event.pressed:
			_canvas.set_pan_key(event.keycode, false)
		elif event.echo and _canvas._held.has(event.keycode):
			get_viewport().set_input_as_handled()
			return
	if _unit_reference_overlay != null and _unit_reference_overlay.visible:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_hide_unit_reference()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not _unit_reference_panel.get_global_rect().has_point(event.position):
			_hide_unit_reference()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and is_visible_in_tree() and not _state.is_empty() and _map_shortcuts_enabled():
		var foc := get_viewport().gui_get_focus_owner()
		if foc is LineEdit or foc is TextEdit or event.ctrl_pressed or event.meta_pressed:
			return
		var observing := bool(_state.get("observer", false))
		if event.alt_pressed:
			if not observing and not event.shift_pressed and force_slot_requested.has_connections():
				for slot in MAP_USER_SETTINGS.QUICK_FORCE_COUNT:
					if int(_map_shortcuts["mapForce%d" % (slot + 1)]) == (KEY_MASK_ALT | event.keycode):
						force_slot_requested.emit(slot)
						get_viewport().set_input_as_handled()
						break
			return
		var overview_key: bool = event.keycode in [KEY_1, KEY_KP_1]
		var relief_key: bool = event.keycode in [KEY_2, KEY_KP_2]
		if event.shift_pressed:
			if observing and (overview_key or relief_key):
				_switch_view("overview" if overview_key else "relief")
				get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and (_planning or not _canvas.trade_block.is_empty()):
			_close_order()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and not _canvas.trade_preview.is_empty():
			_preview_trade([], [], "")
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_BACKSPACE and _planning and not _waypoints.is_empty():
			_undo_waypoint()
			get_viewport().set_input_as_handled()
			return
		if (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER) and _planning and not _destination.is_empty():
			_confirm_order()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == int(_map_shortcuts.mapZoomIn) or event.keycode == int(_map_shortcuts.mapZoomOut):
			_canvas.clear_hover()
			_canvas.glide_zoom(1.14 if event.keycode == int(_map_shortcuts.mapZoomIn) else 1.0 / 1.14)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == int(_map_shortcuts.mapResetView):
			_canvas.clear_hover()
			_on_reset_view()
			get_viewport().set_input_as_handled()
			return
		if not observing and event.keycode == int(_map_shortcuts.mapNextLegion):
			cycle_ready_legion()
			get_viewport().set_input_as_handled()
			return
		if not observing and event.keycode in HexCanvas.PAN_KEYS:
			_canvas.set_pan_key(event.keycode, true)
			get_viewport().set_input_as_handled()
			return
		if not observing and (overview_key or relief_key):
			_switch_view("overview" if overview_key else "relief")
			get_viewport().set_input_as_handled()
			return
		var modes := {KEY_F:"flat", KEY_C:"cloud", KEY_G:"grid"}
		if modes.has(event.keycode):
			_switch_view(modes[event.keycode])
			get_viewport().set_input_as_handled()
			return
	if _map_moves == null or not _map_moves.is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_set_world_moves_open(false)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not _map_moves.get_global_rect().has_point(event.position) and not _world_moves_button.get_global_rect().has_point(event.position):
			_set_world_moves_open(false)


func _build_combat_preview_box(prev: Dictionary) -> PanelContainer:
	var risk_lv := str(prev.get("riskLevel", "safe"))
	var badge_var := "moss" if risk_lv in ["safe", "low"] else ("amber" if risk_lv == "medium" else "rust")
	var bg := IronTheme.RUST_SUBTLE if risk_lv in ["high", "extreme"] else (IronTheme.AMBER_SUBTLE if risk_lv == "medium" else IronTheme.BG_INSET)
	var bd := IronTheme.RUST_BORDER if risk_lv in ["high", "extreme"] else (IronTheme.AMBER_BORDER if risk_lv == "medium" else IronTheme.BORDER_STRONG)

	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", IronTheme.make_box(bg, bd, 4, 1, 8, 7))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	box.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	var title := IronTheme.make_label("出征前预估", 11, IronTheme.INK_MUTED, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(IronTheme.make_badge(str(prev.get("winLabel", "")), badge_var))
	vb.add_child(head)

	if str(prev.get("kind", "")) == "battle":
		vb.add_child(IronTheme.make_label(
			"有效战力：攻方 %d vs 守方 %d" % [int(prev.get("expectedAttackPower", 0)), int(prev.get("expectedDefensePower", 0))],
			11,
			IronTheme.INK_PRIMARY,
			true
		))
		var lmin := int(prev.get("lossMin", 0))
		var lmax := int(prev.get("lossMax", 0))
		var loss_txt := ("预计我军伤亡：%d 人" % lmin) if lmin == lmax else ("预计我军伤亡：%d ~ %d 人" % [lmin, lmax])
		if bool(prev.get("wipeoutRisk", false)):
			loss_txt += "（含覆灭风险）"
		vb.add_child(IronTheme.make_label(loss_txt, 11, IronTheme.RUST_BRIGHT if bool(prev.get("wipeoutRisk", false)) else IronTheme.INK_BODY, false, true))

		var mod_notes: Array = prev.get("modNotes", [])
		var counter_notes: Array = prev.get("counterNotes", [])
		if not mod_notes.is_empty() or not counter_notes.is_empty():
			var tags := HFlowContainer.new()
			tags.add_theme_constant_override("h_separation", 4)
			tags.add_theme_constant_override("v_separation", 3)
			for m_var in mod_notes:
				tags.add_child(IronTheme.make_badge(str(m_var), "steel"))
			for c_var in counter_notes:
				var c_str := str(c_var)
				var is_good := c_str.begins_with("我方克制") or c_str.begins_with("我方地形优势") or c_str.begins_with("我方种族地形") or c_str.begins_with("敌方地形受阻") or c_str.begins_with("敌方种族地形不利") or c_str.begins_with("敌方急行军")
				tags.add_child(IronTheme.make_badge(c_str, "moss" if is_good else "rust"))
			vb.add_child(tags)

	var gains: Array = prev.get("gains", [])
	if not gains.is_empty():
		vb.add_child(IronTheme.make_label("占领收益：%s" % " · ".join(gains), 10, IronTheme.MOSS_BRIGHT, false, true))

	for r_var in prev.get("risks", []):
		vb.add_child(IronTheme.make_label("⚠ %s" % str(r_var), 10, IronTheme.RUST_BRIGHT, false, true))

	return box
