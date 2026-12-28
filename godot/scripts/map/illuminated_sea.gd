extends Node2D
## 舆图的海兽和海景。地理决定落点，探索决定见闻，舰船和航线只影响当前绘制。
const Layout = preload("res://scripts/map/sea_chart_layout.gd")
const Art = preload("res://scripts/map/sea_chart_art.gd")
const SHEET = Art.MARITIME
const SMALL_SPAN := 1.25

var marks := {}
var _plan := {}
var _world_key := []
var _charted := {}
var _overlap := {}
var _route_tiles := {}
var motion_enabled := true:
	set(value):
		motion_enabled = value
		_glints.visible = value
var _glints := preload("res://scripts/map/sea_chart_motion.gd").new()


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	add_child(_glints)


# 详情栏在首帧绘制前就会建立，故在状态刷新时同步，不能在 _draw 中首次选址。
func prepare(canvas, geography: int, water: Dictionary) -> void:
	var key := [canvas.map_seed, geography]
	if key != _world_key:
		_world_key = key
		_plan = Layout.build(canvas.map_seed, canvas.world_hexes)
	var occupied: Dictionary = canvas.fleets_by_hex.merged(canvas.boats_by_hex)
	occupied.merge(canvas.sea_sites)
	update_chart(canvas, water, occupied)


func update_chart(canvas, water: Dictionary, vessels: Dictionary = {}) -> void:
	var next := {}
	_charted.clear()
	_overlap.clear()
	for qr: Vector2i in _plan:
		var id: String = water.get(qr, "")
		if id.is_empty(): continue
		var item: Dictionary = _plan[qr]
		_charted[id] = item.merged({"id": id})
		if _occupied(canvas, id, vessels): continue
		var span: float = item.span
		# 刚发现格心时只落小印，周围一圈都是已知空水域才铺开大图。
		if span > SMALL_SPAN:
			for step: Vector2i in Layout.STEPS:
				var other: String = water.get(qr + step, "")
				if other.is_empty() or _occupied(canvas, other, vessels):
					span = SMALL_SPAN
					break
			if span > SMALL_SPAN:
				for step: Vector2i in Layout.STEPS:
					_overlap[water[qr + step]] = id
		var center := Vector2((qr.x + qr.y * 0.5) * sqrt(3.0), qr.y * 1.5)
		var src := Art.region(item.sprite)
		var extent := src.size * (span / maxf(src.size.x, src.size.y))
		next[qr] = {"id": id, "sprite": item.sprite, "span": span, "src": src,
			"rect": Rect2(center - extent * 0.5, extent), "phase": hash([canvas.map_seed, qr, "tide"]) % 1000 / 1000.0}
	if marks != next:
		marks = next
		queue_redraw()


func _occupied(canvas, id: String, vessels: Dictionary) -> bool:
	# 在视野外仍显示己方商船旗号。其余的舰船、驻军和设施只在实时视野内避让。
	return canvas.merchants_by_hex.has(id) or (canvas.vision_visible.has(id) and (canvas.legions_by_hex.has(id) or vessels.has(id)))


func has_illustration(tile: Dictionary) -> bool:
	return marks.has(Vector2i(tile.q, tile.r)) and not _route_tiles.has(tile.id)


# 见闻来自已探索地块，船只经过时仍可查阅。不能用单位遮挡推知迷雾中的敌情。
func entry(id: String) -> Dictionary:
	return _charted.get(id, {})


func discoveries() -> Dictionary:
	var entries := {}
	for item: Dictionary in _charted.values():
		entries.get_or_add(item.sprite, item)
	return entries


func sync_view(canvas, projection: Transform2D, radius: float) -> void:
	transform = projection.scaled_local(Vector2.ONE * radius)
	modulate.a = 1.0 - canvas.lens.blend
	# 预览航线不会更新地块 revision，逐次取当前路径，经过的插画退到线后。
	var routes := {}
	for line: Dictionary in canvas.planned_routes + canvas.hover_routes:
		for id in line.points: routes[id] = true
	for id in canvas.draft_route: routes[id] = true
	if canvas.draft_route.is_empty():
		for id in canvas.trade_preview.get("points", []): routes[id] = true
	for action: Dictionary in canvas.sea_targets.values(): routes.merge(action)
	# 大图还占用邻格的一部分，航线擦过边缘时一并淡化。
	for id in routes.keys():
		if _overlap.has(id): routes[_overlap[id]] = true
	if routes != _route_tiles:
		_route_tiles = routes
		queue_redraw()
	_glints.sync(marks, routes, transform, canvas.size, canvas.lens.blend)


func _draw() -> void:
	for mark: Dictionary in marks.values():
		var alpha := 0.18 if _route_tiles.has(mark.id) else 0.95
		draw_texture_rect_region(Art.sheet(mark.sprite), mark.rect, mark.src, Color(1.0, 0.98, 0.91, alpha))
