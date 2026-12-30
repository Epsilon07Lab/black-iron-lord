extends RefCounted
## 航船只读取实时可见的索引。远景画旗号与舰数，近景和沙盘共用代表船的挑选。
const Illustration = preload("res://scripts/map/ship_illustration.gd")
const Navy = preload("res://scripts/engine/navy.gd")
const PRIORITY := ["ironclad", "steam_gunboat", "royal", "silvermoon", "wavebreaker", "ghost", "heavy", "ballista", "galley",
	"large_transport", "transport", "supply", "fireship", "sloop"]
const FRIENDLY := Color("#18434e")
const CIVILIAN := Color("#257061")
const MERCHANT := Color("#915a1c")
const PIRATE := Color("#312638")
const ENEMY := Color("#922c1b")


static func representatives(fleets: Array, boats: Array, docked: bool, merchants: Array = []) -> Array:
	# 一个地块最多摆三艘。优先展示同格民船、商船和各队主力，余位补运输舰或僚舰。
	var ships := []
	if not boats.is_empty():
		ships.append({"type":"civilian", "ownerId":boats[0].ownerId, "id":"colonists"})
	if not merchants.is_empty() and (not docked or fleets.is_empty()):
		ships.append({"type":"merchant", "ownerId":merchants[0].ownerId, "id":merchants[0].id})
	var limit := 1 if docked else 3
	var companions := []
	for fleet: Dictionary in fleets:
		var types := []
		for ship: Dictionary in fleet.ships: types.append(ship.type)
		if types.is_empty(): continue
		var main := _pick(types, PRIORITY)
		ships.append({"type":main, "ownerId":fleet.ownerId, "id":fleet.id})
		if ships.size() >= limit: return ships
		# 每次取走一艘真实舰船。同类舰只有确实存在第二艘时才重复绘制。
		if not types.is_empty():
			var support := _pick(types, ["supply", "large_transport", "fireship", "transport"], [main])
			companions.append({"type":support, "ownerId":fleet.ownerId, "id":fleet.id})
			if fleet.ships.size() >= 4:
				var third := _pick(types, PRIORITY, [main, support])
				companions.append({"type":third, "ownerId":fleet.ownerId, "id":fleet.id})
	return ships + companions.slice(0, limit - ships.size())


static func _pick(types: Array, priority: Array, chosen: Array = []) -> String:
	for kind in priority:
		if kind not in chosen and types.has(kind):
			types.erase(kind)
			return kind
	for i in types.size():
		if types[i] not in chosen: return types.pop_at(i)
	return types.pop_front()


static func _owner(canvas, owner_id: String) -> String:
	if owner_id == "player": return "我方"
	return str(canvas.faction_by_id.get(owner_id, {}).get("shortName", "海盗"))


static func crowded_port(canvas, id: String) -> bool:
	return canvas.district_models.get(id, []).size() > 3


static func berth(canvas, tile: Dictionary) -> Vector2:
	# 港口仍属陆格。把停靠船模摆在最近的岸线上，避开居中的城堡与驻军。
	var center: Vector2 = canvas.hex_to_world(tile.q, tile.r)
	var fallback := Vector2(-0.46, 0.32)
	for id: String in HexMapEngine.get_neighbor_ids(tile.q, tile.r):
		var neighbor: Dictionary = canvas.hex_by_id.get(id, {})
		if neighbor.get("terrain") == "ocean":
			var direction: Vector2 = canvas.hex_to_world(neighbor.q, neighbor.r) - center
			if canvas.fleets_by_hex.has(id) or canvas.boats_by_hex.has(id) or canvas.merchants_by_hex.has(id):
				fallback = direction.normalized() * 0.61
				continue
			# 朝北的两条斜岸靠近灯塔，船位贴着岸线，中心仍在本格的点选范围内。
			if direction.y < 0.0 and crowded_port(canvas, tile.id):
				return Vector2(0.33 * signf(direction.x), -0.79)
			return direction.normalized() * 0.82
	return fallback


static func describe(canvas, id: String) -> String:
	var lines: PackedStringArray = []
	for fleet: Dictionary in canvas.fleets_by_hex.get(id, []):
		var detail := "%s · %s · %d 艘" % [_owner(canvas, fleet.ownerId), fleet.name, fleet.ships.size()]
		if fleet.has("blockadeHexId"): detail += " · 封锁"
		elif fleet.get("patrolling", false): detail += " · 巡逻"
		elif fleet.has("escortRouteId"): detail += " · 护商"
		elif fleet.get("escorting", false): detail += " · 护航"
		elif fleet.ships.any(func(s: Dictionary) -> bool: return not s.cargo.is_empty()): detail += " · 运兵"
		if fleet.ownerId == "player" and fleet.get("tactic") == "fire_attack": detail += " · 火攻"
		lines.append(detail)
		var types := {}
		for ship: Dictionary in fleet.ships:
			types[ship.type] = types.get(ship.type, 0) + 1
		var breakdown: PackedStringArray = []
		for type: String in types:
			breakdown.append("%s×%d" % [Navy.SHIPS[type].name, types[type]])
		lines.append("  " + " · ".join(breakdown))
	for boat: Dictionary in canvas.boats_by_hex.get(id, []):
		lines.append("%s民船 · %d 人" % [_owner(canvas, boat.ownerId), boat.people])
	for ship: Dictionary in canvas.merchants_by_hex.get(id, []):
		lines.append("%s商船 · 货值 %d 金" % [_owner(canvas, ship.ownerId), 0 if ship.plundered else ship.value])
	var site: Dictionary = canvas.sea_sites.get(id, {})
	if site.has("blockade"): lines.append("港口遭封锁")
	if site.has("lair"): lines.append("海盗巢穴 · " + canvas.hex_by_id[id].pirateLair.name)
	if site.has("battery"): lines.append("海岸炮台 · 覆盖邻海")
	if site.has("beacon"): lines.append("灯塔 · 扩展海域视野")
	if site.has("academy"): lines.append("海军学院 · 培养将领")
	return "\n".join(lines)


static func appearance(ship: Dictionary) -> String:
	# 只替换代表船的画面，舰种仍用于编队优先级、战斗和悬停信息。
	if ship.ownerId == "pirates" and ship.type in ["sloop", "galley"]:
		return "pirate_" + ship.type
	return ship.type


static func _draw_ships(canvas, center: Vector2, radius: float, ships: Array) -> void:
	var scale := 1.14 if ships.size() == 1 else (0.83 if ships.size() == 2 else 0.65)
	var poses := [Vector2.ZERO] if ships.size() == 1 else [Vector2(-0.36, -0.11), Vector2(0.36, -0.05), Vector2(0, 0.24)]
	for i in ships.size():
		var ship: Dictionary = ships[i]
		var point: Vector2 = center + poses[i] * radius
		var span := radius * scale * 0.91
		if ship.type == "civilian": span *= 0.85
		elif ship.type == "sloop": span *= 0.92
		Illustration.paint(canvas, appearance(ship), point, span)


static func _flag_scale(radius: float) -> float:
	var k := minf(IronTheme.ui_scale, maxf(0.68, radius / 48.0))
	return k * 0.77 if radius < IronTheme.px(9.0) else k


static func _pennant(canvas, font: Font, point: Vector2, radius: float, id: String, unit_id: String, label: String, field: Color, active: bool) -> void:
	var k := _flag_scale(radius)
	var px := maxi(8, roundi(13 * k))
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var size := Vector2(w + 14.0 * k, 19.0 * k)
	var rect := Rect2((point - size * 0.5).round(), size)
	canvas.naval_badges[rect] = {"hexId":id, "unitId":unit_id}
	var notch := Vector2(-3.5 * k, size.y * 0.5)
	var p := rect.position
	var end := rect.end
	var shape := PackedVector2Array([p, Vector2(end.x, p.y), Vector2(end.x, p.y) + notch, end, Vector2(p.x, end.y)])
	canvas.draw_colored_polygon(shape, field)
	shape.append(p)
	canvas.draw_polyline(shape, Color("#ffdb7c") if active else Color("#ebcc91"), maxf(1, (2.3 if active else 1.1) * k), true)
	var baseline := rect.get_center() + Vector2(-1.0 * k, px * 0.37)
	canvas._draw_centered_text(font, baseline, label, px, Color("#fff4ce"))


static func _fleet_label(canvas, fleets: Array, docked: bool) -> Array:
	var lead: Dictionary = fleets[0]
	var count := 0
	for f: Dictionary in fleets:
		count += f.ships.size()
		if f.id == canvas.active_fleet_id or (lead.ownerId != "player" and f.ownerId == "player"):
			lead = f
	var mark := "泊" if docked else "舰"
	var field := FRIENDLY if lead.ownerId == "player" else Color(str(canvas.faction_by_id.get(lead.ownerId, {}).get("color", "#963426"))).darkened(0.36)
	if lead.ownerId == "pirates":
		mark = "盗"
		field = PIRATE
	elif lead.has("blockadeHexId"):
		mark = "封"
	elif lead.get("patrolling", false):
		mark = "巡"
	elif lead.has("escortRouteId") or lead.get("escorting", false):
		mark = "护"
	elif lead.ownerId == "player" and lead.get("tactic") == "fire_attack":
		mark = "火"
	elif lead.ships.any(func(s: Dictionary) -> bool: return not s.cargo.is_empty()):
		mark = "运"
	return [lead.id, mark + str(count), field, lead.id == canvas.active_fleet_id]


static func _orders(canvas, radius: float, center: Vector2, id: String, fleets: Array) -> void:
	for fleet: Dictionary in fleets:
		var tint := Color("#59d0ca") if fleet.ownerId == "player" else Color("#fa795c")
		var port := str(fleet.get("blockadeHexId", ""))
		if canvas.vision_visible.has(port):
			var h: Dictionary = canvas.hex_by_id[port]
			var end: Vector2 = canvas.world_to_screen(canvas.hex_to_world(h.q, h.r))
			canvas.draw_dashed_line(center, end, Color("#ffe29e"), 2.1, 6.0, true)
			var joint := center.lerp(end, 0.5)
			var side := (end - center).normalized().orthogonal() * minf(radius * 0.20, IronTheme.px(13.0))
			canvas.draw_line(joint - side, joint + side, Color("#391513"), 6.0, true)
			canvas.draw_line(joint - side, joint + side, Color("#f44e33"), 3.0, true)
		if not fleet.get("patrolling", false) or (fleet.id != canvas.active_fleet_id and id != canvas.hovered_hex_id): continue
		var here: Dictionary = canvas.hex_by_id[id]
		for adjacent: String in HexMapEngine.get_neighbor_ids(here.q, here.r):
			var sea: Dictionary = canvas.hex_by_id.get(adjacent, {})
			if sea.get("terrain") != "ocean" or not canvas.vision_visible.has(adjacent): continue
			var point: Vector2 = canvas.world_to_screen(canvas.hex_to_world(sea.q, sea.r))
			var area: PackedVector2Array = canvas._screen_hex(point, radius * 0.83)
			canvas.draw_colored_polygon(area, Color(tint, 0.14))
			area.append(area[0])
			canvas.draw_polyline(area, Color(tint, 0.75), 1.5, true)


static func _draw_at(canvas, font: Font, radius: float, relief: bool, id: String) -> void:
	var tile: Dictionary = canvas.hex_by_id[id]
	var center: Vector2 = canvas.world_to_screen(canvas.hex_to_world(tile.q, tile.r))
	if not Rect2(Vector2.ZERO, canvas.size).grow(radius * 1.9).has_point(center): return
	var fleets: Array = canvas.fleets_by_hex.get(id, [])
	var boats: Array = canvas.boats_by_hex.get(id, [])
	var merchants: Array = canvas.merchants_by_hex.get(id, [])
	if not canvas.vision_visible.has(id):
		if not merchants.is_empty():
			_pennant(canvas, font, center, radius, id, "merchant@" + str(merchants[0].id), "商%d" % merchants.size(), MERCHANT, id == canvas.selected_hex_id)
		return
	var docked: bool = tile.terrain != "ocean"
	var nearby := radius >= IronTheme.px(23)
	var vertical: float = radius * canvas.lens.vertical_scale()
	var site: Dictionary = canvas.sea_sites.get(id, {})
	var occupied := not (fleets.is_empty() and boats.is_empty() and merchants.is_empty())
	_orders(canvas, radius, center, id, fleets)
	if occupied and nearby and (not relief or canvas.lens.blend < 0.5):
		var with_army: bool = canvas.legions_by_hex.has(id)
		var offset := Vector2(-0.38, 0.29) if with_army else Vector2(0, -0.10)
		var size := 0.65 if with_army else 1.0
		if docked:
			offset = berth(canvas, tile)
			size = 0.36 if crowded_port(canvas, id) else 0.49
		_draw_ships(canvas, center + offset * Vector2(radius, vertical), radius * size, representatives(fleets, boats, docked, merchants))
	var flags := []
	if not fleets.is_empty(): flags.append(_fleet_label(canvas, fleets, docked))
	if not boats.is_empty():
		var people := 0
		var own := false
		for boat: Dictionary in boats:
			people += int(boat.people)
			own = own or boat.ownerId == "player"
		flags.append(["colonists" if own else "", "民%d" % people, CIVILIAN, own and canvas.selected_hex_id == id and canvas.active_fleet_id.is_empty()])
	if not merchants.is_empty():
		var route_id := ""
		for ship: Dictionary in merchants:
			if ship.ownerId == "player":
				route_id = ship.id
				if ship.id == canvas.trade_preview.get("id"): break
		var ref := "merchant@" + route_id if not route_id.is_empty() else ""
		flags.append([ref, "商%d" % merchants.size(), MERCHANT, not ref.is_empty() and canvas.trade_preview.get("id") == route_id])
	if site.has("lair"):
		var point := center - Vector2(0, vertical * 0.57) if occupied or nearby else center
		_pennant(canvas, font, point, radius, id, "", "盗巢" if nearby else "巢", PIRATE, false)
	if site.has("blockade") or site.has("battery") or site.has("beacon") or site.has("academy"):
		var label := "被封" if site.has("blockade") else ("炮" if site.has("battery") else "") + ("灯" if site.has("beacon") else "") + ("院" if site.has("academy") else "")
		var point := center + Vector2(-0.51 * radius, -0.52 * vertical)
		# 港区展开时让出左后排的灯塔，点击范围随旗标一起移动。
		if radius >= IronTheme.px(78) and crowded_port(canvas, id):
			point = center + Vector2(-0.65 * radius, -0.62 * vertical)
		var color := ENEMY if site.has("blockade") else Color("#57523d")
		_pennant(canvas, font, point, radius, id, "", label, color, false)
	var badge := center
	if docked: badge += Vector2(0.39 * radius, -0.41 * vertical)
	elif nearby: badge.y += (0.69 if relief else 0.57) * vertical
	var gap := Vector2(minf(radius * 0.84, IronTheme.px(51.0)), 0)
	if docked or radius < IronTheme.px(36 if flags.size() <= 2 else 58):
		gap = Vector2(0, ceilf(21.0 * _flag_scale(radius)))
		if not docked and flags.size() > 1: badge.y = center.y
	for i in flags.size():
		var parts: Array = flags[i]
		var p := badge + (i - (flags.size() - 1) * 0.5) * gap
		_pennant(canvas, font, p, radius, id, parts[0], parts[1], parts[2], parts[3])


static func draw(canvas, font: Font, radius: float, relief: bool) -> void:
	var marks: Dictionary = canvas.fleets_by_hex.merged(canvas.boats_by_hex)
	marks.merge(canvas.merchants_by_hex)
	marks.merge(canvas.sea_sites)
	for id: String in marks:
		_draw_at(canvas, font, radius, relief, id)
