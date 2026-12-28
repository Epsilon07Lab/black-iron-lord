class_name TechPanel
extends VBoxContainer

# 科技与研究：顶部为当前研究、分页与搜索，中部为竖向科技树，底部为选中科技的详情。

signal action_requested(action: Dictionary)
signal institute_requested

const PAGE_LABELS := TechEngine.PAGE_LABELS
const Art = preload("res://scripts/ui/court_art.gd")
const MAC_TRACKPAD = preload("res://scripts/platform/macos/trackpad.gd")
const TIER_NUMERALS: Array[String] = ["", "一", "二", "三"]
const GUTTER := 88.0
const GAP_X := 40.0
const GAP_Y := 72.0
const CARD_MIN := 256.0
const DRAG_THRESHOLD := 6.0
const WHEEL_STEP := 64.0
const CARD_MAX := 300.0
const END_MARGIN := 20.0

var _state: Dictionary = {}
var _page := "social"
var _selected := ""
# 方向只推荐路线。点击研究或规划按钮后才会改变真实队列。
const PATHS := {
	"自主研究":[],
	"农业与人口":["crop_rotation","homestead_plots","public_health","seasonal_runes"],
	"工业冶炼":["coal_mining","ore_sorting","blast_furnace","steam_power"],
	"军事扩张":["militia_drill","conscription","standing_army","general_staff"],
	"贸易经济":["trade_contracts","market_stalls","customs_union","clearing_house"],
	"海上发展":["harbor_pilotage","black_iron_armor","steam_power"],
}
var _direction: OptionButton
var _path: Array[String] = []
var _query := ""
var _hits: Array = []
var _layouts: Dictionary = {}
var _summary: VBoxContainer
var _tabs: HBoxContainer
var _search: LineEdit
var _search_note: Label
var _scroll: ScrollContainer
var _canvas: TreeCanvas
var _detail: PanelContainer
var _pan_source: Control
var _pan_start := Vector2.ZERO
var _pan_last := Vector2.ZERO
var _panning := false
var _scroll_revision := 0


static func _min_card_width() -> float:
	return maxf(CARD_MIN, 20.0 * IronTheme.scaled_font_size(12))


static func preferred_width() -> float:
	# 自动侧栏至少给画布留出四列，其他列可以拖入视野。返回 100% 时的宽度。
	return GUTTER + 4 * _min_card_width() + 3 * GAP_X + END_MARGIN


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)


func _ready() -> void:
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER_STRONG, 6, 1, 16, 11))
	add_child(top)
	_summary = VBoxContainer.new()
	_summary.add_theme_constant_override("separation", 7)
	top.add_child(_summary)

	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 12)
	bar.add_theme_constant_override("v_separation", 6)
	add_child(bar)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 10)
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_tabs)
	var finder := HBoxContainer.new()
	finder.add_theme_constant_override("separation", 6)
	bar.add_child(finder)
	_search_note = IronTheme.make_label("", 11, IronTheme.INK_MUTED)
	finder.add_child(_search_note)
	_search = LineEdit.new()
	_search.name = "Search"
	_search.placeholder_text = "搜索科技、建筑或兵种"
	_search.tooltip_text = "例如输入「重炮」。按回车跳到下一个结果。"
	_search.custom_minimum_size = Vector2(224, 34)
	_search.clear_button_enabled = true
	_search.keep_editing_on_text_submit = true
	_search.text_changed.connect(_on_search_changed)
	_search.text_submitted.connect(func(_text: String) -> void: _next_hit())
	finder.add_child(_search)
	_direction = OptionButton.new()
	_direction.name = "DevelopmentPath"
	for caption: String in PATHS: _direction.add_item(caption)
	_direction.tooltip_text = "选择发展方向，蓝色标出推荐科技与前置。不会替你开始或取消研究。"
	_direction.item_selected.connect(_choose_direction)
	bar.add_child(_direction)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.resized.connect(_on_tree_resized)
	if OS.get_name() == "macOS":
		_scroll.gui_input.connect(_on_tree_gesture)
	add_child(_scroll)
	_canvas = TreeCanvas.new()
	_canvas.name = "Tree"
	UiScaler.keep_minimum(_canvas)
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_scroll.add_child(_canvas)
	_bind_canvas_input(_canvas)
	for bar_node in [_scroll.get_h_scroll_bar(), _scroll.get_v_scroll_bar()]:
		bar_node.gui_input.connect(_on_tree_wheel)
	visibility_changed.connect(_end_pan)
	get_window().focus_exited.connect(_end_pan)

	_detail = PanelContainer.new()
	_detail.name = "Detail"
	_detail.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER_STRONG, 6, 1, 16, 11))
	add_child(_detail)
	_rebuild()


# 画布、科技卡片及卡片内的按钮共用同一套手势判定。顶部和详情区仍使用原生按钮。
func _bind_canvas_input(control: Control) -> void:
	if control is Button:
		# 鼠标按下时还不知道是点击还是拖动。键盘激活仍由 Button 处理。
		control.button_mask = 0
		control.focus_entered.connect(_on_canvas_focus.bind(control))
		control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	control.gui_input.connect(_on_canvas_input.bind(control))


func _on_canvas_focus(control: Control) -> void:
	# 按下鼠标也会取得焦点。等本次输入分发完，仅让键盘导航自动滚动。
	var revision := _scroll_revision
	await get_tree().process_frame
	if revision == _scroll_revision and _pan_source == null and is_instance_valid(control) and control.has_focus():
		_scroll.ensure_control_visible(control)


func _on_tree_gesture(event: InputEvent) -> void:
	if not event is InputEventPanGesture: return
	# 卡片与按钮的手势会冒泡到这里。按屏幕位移平移，避免原生滚动再按页长放大。
	accept_event()
	_scroll_revision += 1
	_end_pan()
	var movement := MAC_TRACKPAD.scroll_pixels(event.delta, get_window())
	_scroll.get_h_scroll_bar().value += movement.x
	_scroll.get_v_scroll_bar().value += movement.y


func _on_tree_wheel(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.is_pressed(): return
	var wheel := event as InputEventMouseButton
	if wheel.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]: return
	# 吞掉横向滚轮，并阻止 ScrollContainer 把 Shift + 滚轮转换为横滚。
	accept_event()
	if wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_scroll_revision += 1
		var direction := -1 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else 1
		var step := roundi(IronTheme.px(WHEEL_STEP) * (wheel.factor if wheel.factor > 0.0 else 1.0))
		_scroll.scroll_vertical += direction * maxi(1, step)


func _on_canvas_input(event: InputEvent, source: Control) -> void:
	if event is InputEventMouseMotion and source == _pan_source:
		if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_end_pan()
			return
		_pan_to(event.global_position)
		accept_event()
	elif event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT:
			_on_tree_wheel(event)
			return
		accept_event()
		if event.pressed:
			_end_pan()
			_scroll_revision += 1
			_pan_source = source
			_pan_start = event.global_position
			_pan_last = _pan_start
		elif source == _pan_source:
			_pan_to(event.global_position)
			var clicked: bool = not _panning and not event.canceled and source.get_global_rect().has_point(event.global_position)
			clicked = clicked and _scroll.get_global_rect().has_point(event.global_position)
			_end_pan()
			if clicked and source is Button and not source.disabled:
				source.pressed.emit()


func _pan_to(pointer: Vector2) -> void:
	if not _panning:
		if pointer.distance_to(_pan_start) < DRAG_THRESHOLD: return
		_panning = true
		_pan_source.mouse_default_cursor_shape = Control.CURSOR_MOVE
	# 按相邻位置的差量移动，碰到边界时反向拖动也能立即响应。
	var movement := Vector2i(pointer.round() - _pan_last.round())
	_scroll.scroll_horizontal -= movement.x
	_scroll.scroll_vertical -= movement.y
	_pan_last = pointer


func _end_pan() -> void:
	if is_instance_valid(_pan_source):
		_pan_source.mouse_default_cursor_shape = Control.CURSOR_DRAG if _pan_source == _canvas else Control.CURSOR_POINTING_HAND
	_pan_source = null
	_panning = false


func update_view(state: Dictionary) -> void:
	_state = state
	if is_node_ready(): _rebuild()


# 翻到并选中某项科技，供建筑与兵种的锁定提示跳转
func focus_tech(id: String) -> void:
	if not is_node_ready() or _state.is_empty() or not TechEngine.ids_for(str(_state.race)).has(id): return
	if not _query.is_empty() and not _hits.has(id):
		_search.clear()
		_query = ""
	_selected = id
	_page = GameConstants.TECH_DEFS[id].page
	_rebuild()
	_reveal_selection(true)


func _prepare_path() -> void:
	_path.clear()
	var ids: Array = PATHS[_direction.get_item_text(_direction.selected)]
	for id: String in ids:
		if not TechEngine.applies(id, _state.race): continue
		if int(GameConstants.TECH_DEFS[id].tier) > TechEngine.institute_level(_state):
			for step: String in TechEngine.missing_path(_state, "academia"):
				if not _path.has(step): _path.append(step)
		for step: String in TechEngine.missing_path(_state, id):
			if not _path.has(step): _path.append(step)


func _choose_direction(index: int) -> void:
	_direction.select(index)
	_search.clear()
	_query = ""
	_prepare_path()
	var next := _path.filter(func(id: String) -> bool: return not TechEngine.planned(_state.tech, id))
	if next.is_empty(): _rebuild()
	else: focus_tech(next[0])


func reset_direction() -> void:
	_direction.select(0)
	_path.clear()
	_search.clear()
	_query = ""
	_selected = ""


func _on_tree_resized() -> void:
	if _canvas == null or _canvas.cards.is_empty(): return
	# 展开侧栏和调整窗口时保留现有按钮，避免一次点击跨帧时丢失焦点。
	_arrange_cards()
	_reveal_selection(false)


func _reveal_selection(center: bool) -> void:
	# 等待布局期间如果玩家已自行平移，就不再抢回焦点。
	var revision := _scroll_revision
	await get_tree().process_frame
	await get_tree().process_frame
	var card: Control = _canvas.cards.get(_selected)
	if card == null or not is_visible_in_tree() or revision != _scroll_revision or _pan_source != null: return
	if not center:
		# 按画布坐标计算。同一帧内刚滚动过时，卡片的全局坐标还没更新。
		var span := Vector2(_scroll.get_h_scroll_bar().page, _scroll.get_v_scroll_bar().page)
		_scroll.scroll_vertical = int(clampf(_scroll.scroll_vertical, minf(card.position.y, card.position.y + card.size.y - span.y), card.position.y))
		_scroll.scroll_horizontal = int(clampf(_scroll.scroll_horizontal, minf(card.position.x, card.position.x + card.size.x - span.x), card.position.x))
		return
	_scroll.scroll_vertical = int(card.position.y + card.size.y / 2.0 - _scroll.size.y / 2.0)
	_scroll.scroll_horizontal = int(card.position.x + card.size.x / 2.0 - _scroll.size.x / 2.0)


func _rebuild() -> void:
	if _state.is_empty() or not _state.has("tech"): return
	var ids := TechEngine.ids_for(str(_state.race))
	if not ids.has(_selected):
		var ready := TechEngine.available(_state)
		_selected = str(_state.tech.current) if ids.has(_state.tech.current) else (str(ready[0]) if not ready.is_empty() else str(ids[0]))
		_page = GameConstants.TECH_DEFS[_selected].page
	_prepare_path()
	_hits = search(_query, str(_state.race))
	_rebuild_summary()
	_rebuild_tabs(ids)
	_rebuild_tree()
	_rebuild_detail()


# ---------------- 布局 ----------------

# 每页按「层级、层内先后」分行，每项占一格。返回 {columns, rows:[层级], cells:{id:Vector2i(列, 行)}, edges:[[前置, 科技]]}。
# 从定义顺序出发，反复交换两列中连续几行的格子，直到连线不再变短、变少交叉。
static func layout(page: String, race: String) -> Dictionary:
	var ids := TechEngine.ids_for(race).filter(func(id): return GameConstants.TECH_DEFS[id].page == page)
	var depth := {}
	for id in ids: _depth(id, race, depth)
	var keys := []
	for id in ids:
		var key := Vector2i(int(GameConstants.TECH_DEFS[id].tier), depth[id])
		if not keys.has(key): keys.append(key)
	keys.sort()
	var grid: Array = []
	var width := 1
	for key in keys:
		var row := ids.filter(func(id): return int(GameConstants.TECH_DEFS[id].tier) == key.x and depth[id] == key.y)
		grid.append(row)
		width = maxi(width, row.size())
	for row in grid:
		while row.size() < width: row.append("")
	var edges := []
	for id in ids:
		for need in TechEngine.requires_for(id, race):
			if ids.has(need): edges.append([need, id])
	var best := _tangle(grid, edges)
	for _pass in 20:
		var improved := false
		for a in width:
			for b in range(a + 1, width):
				for top in grid.size():
					for bottom in range(top, grid.size()):
						_swap(grid, top, bottom, a, b)
						var score := _tangle(grid, edges)
						if score < best:
							best = score
							improved = true
						else:
							_swap(grid, top, bottom, a, b)
		if not improved: break
	return {"columns":width, "rows":keys.map(func(k): return k.x), "cells":_cells(grid), "edges":edges}


static func _depth(id: String, race: String, memo: Dictionary) -> int:
	if memo.has(id): return memo[id]
	memo[id] = 0
	var info: Dictionary = GameConstants.TECH_DEFS[id]
	for need in TechEngine.requires_for(id, race):
		var other: Dictionary = GameConstants.TECH_DEFS[need]
		if other.page == info.page and other.tier == info.tier: memo[id] = maxi(memo[id], _depth(need, race, memo) + 1)
	return memo[id]


static func _swap(grid: Array, top: int, bottom: int, a: int, b: int) -> void:
	for row in grid.slice(top, bottom + 1):
		var held: String = row[a]
		row[a] = row[b]
		row[b] = held


static func _cells(grid: Array) -> Dictionary:
	var cells := {}
	for r in grid.size():
		for c in grid[r].size():
			if not grid[r][c].is_empty(): cells[grid[r][c]] = Vector2i(c, r)
	return cells


static func _tangle(grid: Array, edges: Array) -> int:
	var cells := _cells(grid)
	var score := 0
	for i in edges.size():
		var a: Vector2i = cells[edges[i][0]]
		var b: Vector2i = cells[edges[i][1]]
		score += absi(a.x - b.x) * 4
		if not _lane_free(cells, a.x, a.y, b.y) and not _lane_free(cells, b.x, a.y, b.y): score += 60
		for j in i:
			var c: Vector2i = cells[edges[j][0]]
			var d: Vector2i = cells[edges[j][1]]
			if a.y < d.y and c.y < b.y and signi(a.x - c.x) * signi(b.x - d.x) < 0: score += 20
	return score


static func _lane_free(cells: Dictionary, column: int, from_row: int, to_row: int) -> bool:
	for cell: Vector2i in cells.values():
		if cell.x == column and cell.y > from_row and cell.y < to_row: return false
	return true


func _page_layout() -> Dictionary:
	var key := "%s|%s|%d" % [_page, _state.race, GameConstants.TECH_DEFS.hash()]
	if not _layouts.has(key): _layouts[key] = layout(_page, str(_state.race))
	return _layouts[key]


# ---------------- 搜索 ----------------

# 按科技名、说明、效果和解锁的建筑或兵种查找，名称命中的排在前面
static func search(query: String, race: String) -> Array:
	var word := query.strip_edges().to_lower()
	if word.is_empty(): return []
	var by_name := []
	var by_text := []
	for id in TechEngine.ids_for(race):
		var info: Dictionary = GameConstants.TECH_DEFS[id]
		if word in str(info.name).to_lower():
			by_name.append(id)
			continue
		var text: String = str(info.desc) + " ".join(TechEngine.describe(id, race))
		for kind in TechEngine.unlocks(id).units:
			# 各族另有称呼，通用名也能搜到
			if not GameConstants.race_lacks_unit(race, kind): text += " " + str(GameConstants.UNIT_DEFS[kind].name)
		if word in text.to_lower(): by_text.append(id)
	return by_name + by_text


func _on_search_changed(text: String) -> void:
	_query = text
	_hits = search(text, str(_state.race)) if not _state.is_empty() else []
	if _hits.is_empty(): _rebuild()
	else: focus_tech(_hits[0])


func _next_hit() -> void:
	if not _hits.is_empty(): focus_tech(_hits[(_hits.find(_selected) + 1) % _hits.size()])


# ---------------- 顶部 ----------------

func _rebuild_summary() -> void:
	IronTheme.clear_children(_summary)
	var tech: Dictionary = _state.tech
	var active := TechEngine.active(tech)
	var current: String = tech.current
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	_summary.add_child(line)
	var available := TechEngine.available(_state)
	for page: String in GameConstants.TECH_PAGES:
		var in_progress := active.filter(func(id): return GameConstants.TECH_DEFS[id].page == page)
		var queue := TechEngine.queue_for(tech, page)
		var id := ""
		var status := ""
		var note := ""
		var tone := IronTheme.INK_PRIMARY
		if not in_progress.is_empty():
			id = in_progress[0]
			var paused := TechEngine.research_lock(_state, id)
			var eta := "%d月" % TechEngine.months_left(_state, id) if paused.is_empty() else "暂停"
			status = "%s · %s" % [TechEngine.tech_name(id), eta]
			note = "%s · %d/%d · %s" % [TechEngine.tech_name(id), tech.progress.get(id, 0), TechEngine.cost(_state, id), paused if not paused.is_empty() else "每月%d点" % TechEngine.points(_state, id).total]
			if not paused.is_empty(): tone = IronTheme.RUST_BRIGHT
		elif not queue.is_empty():
			id = queue[0]
			status = "等待条件 ›"
			note = TechEngine.tech_name(id) + " · " + TechEngine.research_lock(_state, id)
			tone = IronTheme.AMBER_BRIGHT
		else:
			for candidate: String in _path + available:
				if GameConstants.TECH_DEFS[candidate].page == page and candidate in available:
					id = candidate
					break
			status = "可选研究 ›" if not id.is_empty() else "暂无可研"
			note = "定位「%s」，点击研究才会开工。" % TechEngine.tech_name(id) if not id.is_empty() else "查看前置与研究院条件"
			tone = IronTheme.BRONZE_BRIGHT if not id.is_empty() else IronTheme.INK_MUTED
		var link := _tech_link(id, "%s　%s" % [PAGE_LABELS[page], status])
		link.name = "Study_" + page
		link.clip_text = true
		link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		link.tooltip_text = note
		link.disabled = id.is_empty()
		link.add_theme_color_override("font_color", tone)
		line.add_child(link)
	var speed := TechEngine.points(_state, current)
	var level := TechEngine.institute_level(_state)
	var hint := "研究院 %d 级" % level
	if level == 0: hint = "尚无研究院，" + ("可在首都区块兴建" if TechEngine.has_tech(_state, "academia") else "先研究「学术圈」")
	elif level < 3: hint += "，升到 %d 级开放下一层" % (level + 1)
	var rate := "每月 %d 点" % speed.total if active.size() <= 1 else "各项独立计点"
	if _direction.selected > 0:
		var titles := _path.map(func(id: String) -> String: return TechEngine.tech_name(id))
		var route := " → ".join(titles)
		var hint_text := "该方向已掌握" if route.is_empty() else "蓝框为推荐路线 · " + route
		var path_label := IronTheme.make_label(hint_text, 12, IronTheme.STEEL_BRIGHT)
		path_label.tooltip_text = hint_text
		_clip(path_label)
		_summary.add_child(path_label)
	var controls := "双指滑动或左键拖动画布" if OS.get_name() == "macOS" else "左键拖动画布 · 滚轮上下滚动"
	var info := IronTheme.make_label("并行 %d/3 · %s · 识字率 %d%% · %s　　%s" % [active.size(), rate, roundi(speed.literacy), hint, controls], 11, IronTheme.INK_SECONDARY, false, true)
	info.mouse_filter = Control.MOUSE_FILTER_STOP
	info.tooltip_text = "每月 %d 点 = （基础 %d + 研究院 %d）×（1 + 识字率加成 %.1f%%）%s\n识字率上限 %d%%" % [speed.total, speed.base, speed.institute, speed.literacyPct,
		"" if is_equal_approx(speed.raceMult, 1.0) else " × 种族 %d%%" % roundi(speed.raceMult * 100.0), GameConstants.LITERACY_CAP_BASE + TechEngine.bonus(_state, "literacyCap")]
	_summary.add_child(info)
	_rebuild_queue()


func _rebuild_queue() -> void:
	var queue := TechEngine.queue_for(_state.tech, _page)
	if queue.is_empty(): return
	var row := HBoxContainer.new()
	row.name = "Queue"
	row.add_theme_constant_override("separation", 10)
	_summary.add_child(row)
	var label := IronTheme.make_label("%s预排 %d/%d" % [PAGE_LABELS[_page], queue.size(), TechEngine.QUEUE_LIMIT], 11, IronTheme.INK_SECONDARY)
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.tooltip_text = "按顺序开始首个满足条件的项目。点击项目查看详情或取消。"
	row.add_child(label)
	for i in queue.size():
		var id: String = queue[i]
		var reason := TechEngine.research_lock(_state, id)
		var link := _tech_link(id, "%d %s" % [i + 1, TechEngine.tech_name(id)])
		link.name = "Queue_" + id
		link.clip_text = true
		link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		link.tooltip_text = "%s · %s" % [TechEngine.tech_name(id), "等待本学科空闲" if reason.is_empty() else reason]
		if not reason.is_empty(): link.add_theme_color_override("font_color", IronTheme.AMBER)
		row.add_child(link)


func _rebuild_tabs(ids: Array) -> void:
	IronTheme.clear_children(_tabs)
	for page: String in GameConstants.TECH_PAGES:
		var mine := ids.filter(func(id): return GameConstants.TECH_DEFS[id].page == page)
		var btn := Button.new()
		btn.name = "Page_" + page
		btn.text = "%s  %d/%d" % [PAGE_LABELS[page], mine.filter(func(id): return TechEngine.has_tech(_state, id)).size(), mine.size()]
		var queue := TechEngine.queue_for(_state.tech, page)
		if not queue.is_empty(): btn.text += "  排%d" % queue.size()
		var found := _hits.filter(func(id): return mine.has(id)).size()
		if found > 0: btn.text += "  · 找到 %d" % found
		IronTheme.style_button(btn, "nav_active" if page == _page else "nav")
		btn.custom_minimum_size = Vector2(104, 34)
		btn.pressed.connect(func() -> void:
			if page != _page:
				var active := TechEngine.active(_state.tech).filter(func(id): return mine.has(id))
				_selected = str(active[0] if not active.is_empty() else queue[0] if not queue.is_empty() else mine[0])
			_page = page
			_scroll.scroll_vertical = 0
			_scroll.scroll_horizontal = 0
			_rebuild()
			_reveal_selection(false))
		_tabs.add_child(btn)
	_search_note.text = "" if _query.strip_edges().is_empty() else "无匹配" if _hits.is_empty() else "%d / %d" % [_hits.find(_selected) + 1, _hits.size()]


# ---------------- 科技树 ----------------

func _rebuild_tree() -> void:
	if _state.is_empty() or not _state.has("tech"): return
	var owner_focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var refocus := owner_focus != null and _canvas.is_ancestor_of(owner_focus)
	var plan := _page_layout()
	_end_pan()
	IronTheme.clear_children(_canvas)
	_canvas.cards = {}
	_canvas.plan = plan
	_canvas.institute = TechEngine.institute_level(_state)
	_canvas.known = TechEngine.known(_state)
	_canvas.route = TechEngine.missing_path(_state, _selected)
	for id: String in plan.cells:
		var card := _make_card(id)
		_canvas.add_child(card)
		_canvas.cards[id] = card
	_arrange_cards()
	if refocus and _canvas.cards.has(_selected): _canvas.cards[_selected].grab_focus()


func _arrange_cards() -> void:
	var plan := _canvas.plan
	# 让常用宽屏下的五列也能横向拖动，边缘留半张卡片提示后续内容。
	var columns: int = plan.columns
	var visible_columns := 4.5 if columns >= 5 else float(columns)
	var width := (_scroll.size.x / IronTheme.ui_scale - GUTTER - END_MARGIN + GAP_X) / visible_columns - GAP_X
	var font := IronTheme.get_font()
	var height := ceilf(font.get_height(IronTheme.native_font_size(IronTheme.TYPE_TITLE)) + font.get_height(IronTheme.native_font_size(IronTheme.TYPE_BODY)) * 3.0 + IronTheme.px(48.0))
	var card_size := Vector2(IronTheme.px(clampf(floorf(width), _min_card_width(), maxf(CARD_MAX, _min_card_width()))), height)
	_canvas.card_size = card_size
	for id in _canvas.cards:
		var card: Control = _canvas.cards[id]
		card.position = _canvas.cell_position(plan.cells[id])
		card.size = card_size
	_canvas.custom_minimum_size = _canvas.cell_position(Vector2i(plan.columns - 1, plan.rows.size() - 1)) + card_size + Vector2(IronTheme.px(24), IronTheme.px(GAP_Y / 2.0))
	_canvas.queue_redraw()


func _make_card(id: String) -> Button:
	var info: Dictionary = GameConstants.TECH_DEFS[id]
	var race := str(_state.race)
	var done := TechEngine.has_tech(_state, id)
	var active: bool = TechEngine.active(_state.tech).has(id)
	var ready := TechEngine.research_lock(_state, id).is_empty()
	var missing := TechEngine.requires_for(id, race).filter(func(need): return not TechEngine.has_tech(_state, need))
	var tone := IronTheme.MOSS_BRIGHT if done else IronTheme.BRONZE_BRIGHT if ready else IronTheme.RUST_BRIGHT if active else IronTheme.INK_MUTED
	var card := TechCard.new()
	card.name = "Tech_" + id
	card.tooltip_text = str(info.desc) + "\n" + gains_text(id, race)
	card.tone = tone
	card.share = float(_state.tech.progress.get(id, 0)) / float(TechEngine.cost(_state, id)) if not done else 0.0
	var fill := IronTheme.BRONZE_SUBTLE.blend(Color(IronTheme.BG_ELEVATED, 0.6)) if active else IronTheme.BG_ELEVATED if done or ready else IronTheme.BG_INSET
	if id == _selected: fill = fill.blend(IronTheme.BRONZE_SUBTLE)
	var edge := IronTheme.BRONZE_BRIGHT if id == _selected else IronTheme.MOSS_BORDER if done else IronTheme.BRONZE_BORDER if ready else IronTheme.BORDER_STRONG
	if id in _path:
		card.tooltip_text = "推荐路线 · " + card.tooltip_text
		if id != _selected: edge = IronTheme.STEEL_BRIGHT
	card.add_theme_stylebox_override("normal", IronTheme.make_box(fill, edge, 5, 2 if id == _selected else 1, 0, 0))
	card.add_theme_stylebox_override("hover", IronTheme.make_box(IronTheme.BG_HOVER, IronTheme.BRONZE, 5, 2 if id == _selected else 1, 0, 0))
	card.add_theme_stylebox_override("pressed", card.get_theme_stylebox("hover"))
	card.add_theme_stylebox_override("focus", IronTheme.make_box(Color.TRANSPARENT, IronTheme.INK_PRIMARY, 5, 1, 0, 0))
	if not _query.strip_edges().is_empty() and not _hits.has(id): card.modulate.a = 0.35
	card.pressed.connect(func() -> void:
		_selected = id
		_rebuild()
		_reveal_selection(false))

	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]: pad.add_theme_constant_override("margin_" + side, {"left":16, "top":12, "right":14, "bottom":12}[side])
	card.add_child(pad)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	pad.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 9)
	box.add_child(head)
	var crest := Art.tech(id, 23)
	if crest != null:
		head.add_child(crest)
	else:
		# 自定义科技继续使用原本按解锁内容绘制的标志。
		var glyph := TechGlyph.new()
		glyph.kind = glyph_kind(id, race)
		glyph.tone = tone
		head.add_child(glyph)
	var title := IronTheme.make_label(str(info.name), 16, IronTheme.INK_PRIMARY if done or ready or active or id == _selected else IronTheme.INK_BODY, true)
	_clip(title)
	head.add_child(title)
	var gains := IronTheme.make_label(gains_text(id, race), 13, IronTheme.INK_BODY if done or ready or active else IronTheme.INK_SECONDARY, false, true)
	gains.max_lines_visible = 2
	gains.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	gains.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(gains)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 4)
	box.add_child(foot)
	var status := "已掌握"
	var position_in_queue := TechEngine.queue_for(_state.tech, info.page).find(id)
	if active: status = "研究中 · %d 月" % TechEngine.months_left(_state, id) if ready else "研究暂停"
	elif position_in_queue >= 0:
		status = "预排 %d" % (position_in_queue + 1)
		if not ready: card.tooltip_text += "\n" + TechEngine.research_lock(_state, id)
	elif ready: status = "约 %d 个月" % TechEngine.months_left(_state, id)
	elif not missing.is_empty(): status = "缺前置"
	elif not done: status = "需%s级研究院" % TIER_NUMERALS[int(info.tier)]
	var status_label := IronTheme.make_label(status, 12, tone)
	_clip(status_label)
	foot.add_child(status_label)
	_ignore_mouse(pad)
	# 跨页前置不画长线，用可点的标签代替
	var abroad := missing.filter(func(need): return GameConstants.TECH_DEFS[need].page != info.page)
	if not abroad.is_empty():
		var caption := "%s·%s ›" % [PAGE_LABELS[GameConstants.TECH_DEFS[abroad[0]].page], TechEngine.tech_name(abroad[0])]
		var tag := _tech_link(abroad[0], caption)
		tag.tooltip_text = caption
		tag.name = "Abroad"
		_bind_canvas_input(tag)
		foot.add_child(tag)
	elif ready and not active:
		var research := _research_button(id)
		_bind_canvas_input(research)
		foot.add_child(research)
	_bind_canvas_input(card)
	return card


func _clip(label: Label) -> void:
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _ignore_mouse(node: Node) -> void:
	if node is Control: node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children(): _ignore_mouse(child)


static func gains_text(id: String, race: String) -> String:
	var gains := TechEngine.describe(id, race)
	if id == "academia": gains.append("建成后开放高阶科技")
	return "；".join(gains) if not gains.is_empty() else "后续科技的基础"


static func glyph_kind(id: String, race: String) -> String:
	var open := TechEngine.unlocks(id)
	if not open.ships.is_empty() or open.units.any(func(k): return not GameConstants.race_lacks_unit(race, k)): return "unit"
	if id == "academia" or open.buildings.any(func(k): return not GameConstants.race_lacks_building(race, k)): return "building"
	return "policy"


func _research_button(id: String) -> Button:
	var btn := Button.new()
	btn.name = "Research"
	btn.text = "继续" if int(_state.tech.progress.get(id, 0)) > 0 else "研究"
	btn.tooltip_text = "研究「%s」。同类项目暂停并保留进度，其他学科同时推进" % TechEngine.tech_name(id)
	IronTheme.style_button(btn, "moss", true)
	btn.custom_minimum_size.x = 58
	btn.pressed.connect(func() -> void:
		_selected = id
		action_requested.emit({"type":"SET_RESEARCH", "tech":id}))
	return btn


func _plan_button(id: String, mode: String, caption: String) -> Button:
	var btn := Button.new()
	btn.name = "Plan" if mode == "plan" else "Cancel"
	btn.text = caption
	if mode == "plan":
		btn.tooltip_text = "连同未掌握的前置一起安排，空闲学科立即开工。每科可预排 %d 项，条件不足时自动等候。" % TechEngine.QUEUE_LIMIT
	else:
		btn.tooltip_text = "只移除「%s」，已投入点数保留。依赖它的项目将等待前置。" % TechEngine.tech_name(id)
	IronTheme.style_button(btn, "nav" if mode == "plan" else "ghost", true)
	btn.pressed.connect(func() -> void: action_requested.emit({"type":"SET_RESEARCH", "tech":id, "mode":mode}))
	return btn


func _tech_link(id: String, text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.tooltip_text = "查看「%s」" % TechEngine.tech_name(id)
	IronTheme.style_button(btn, "ghost", true)
	for state_name in ["normal", "hover", "pressed"]:
		var slim: StyleBoxFlat = btn.get_theme_stylebox(state_name)
		slim.set_content_margin_all(3)
		slim.content_margin_left = 4
		slim.content_margin_right = 4
	btn.add_theme_color_override("font_color", IronTheme.STEEL_BRIGHT)
	btn.pressed.connect(func() -> void: focus_tech(id))
	return btn


# ---------------- 底部详情 ----------------

func _rebuild_detail() -> void:
	IronTheme.clear_children(_detail)
	var id := _selected
	var race := str(_state.race)
	var info: Dictionary = GameConstants.TECH_DEFS[id]
	var done := TechEngine.has_tech(_state, id)
	var reason := TechEngine.research_lock(_state, id)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	_detail.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	var crest := Art.tech(id, 30)
	if crest != null:
		head.add_child(crest)
	head.add_child(IronTheme.make_label(str(info.name), 17, IronTheme.BRONZE_BRIGHT, true))
	var desc := IronTheme.make_label(str(info.desc), 11, IronTheme.INK_SECONDARY)
	desc.name = "Desc"
	desc.tooltip_text = desc.text
	_clip(desc)
	head.add_child(desc)
	var route := TechEngine.missing_path(_state, id)
	if done: head.add_child(IronTheme.make_badge("已掌握", "moss"))
	else:
		var planned := TechEngine.planned(_state.tech, id)
		if TechEngine.active(_state.tech).has(id):
			head.add_child(IronTheme.make_badge("研究中" if reason.is_empty() else "暂停", "amber" if reason.is_empty() else "rust"))
		elif reason.is_empty():
			head.add_child(_research_button(id))
		if planned:
			if route.any(func(k): return not TechEngine.planned(_state.tech, k)):
				head.add_child(_plan_button(id, "plan", "补齐前置"))
			head.add_child(_plan_button(id, "cancel", "取消研究" if TechEngine.active(_state.tech).has(id) else "移出队列"))
		elif not reason.is_empty() or TechEngine.active(_state.tech).any(func(k): return GameConstants.TECH_DEFS[k].page == info.page):
			head.add_child(_plan_button(id, "plan", "规划路线" if route.size() > 1 else "加入队列"))
	var gains := IronTheme.make_label(gains_text(id, race), 14, IronTheme.INK_BODY, false, true)
	gains.name = "Gains"
	box.add_child(gains)
	if not done:
		var cut := TechEngine.exchange_pct(_state, id)
		var spent := int(_state.tech.progress.get(id, 0))
		var text := "费用 %d 点" % TechEngine.cost(_state, id)
		if cut > 0: text += "（学术交流 -%d%%）" % cut
		if spent > 0: text += " · 已投入 %d" % spent
		var months := 0
		for step in route: months += TechEngine.months_left(_state, step)
		if route.size() > 1: text += " · 连同前置共 %d 项，逐项研究约 %d 个月" % [route.size(), months]
		else: text += " · 约 %d 个月" % months
		var need_level := 0
		for step in route: need_level = maxi(need_level, int(GameConstants.TECH_DEFS[step].tier))
		if need_level > TechEngine.institute_level(_state): text += " · 需%s级研究院" % TIER_NUMERALS[need_level]
		if TechEngine.queue_for(_state.tech, info.page).has(id):
			text += " · 等待本学科空闲" if reason.is_empty() else " · " + reason if reason.begins_with("需要先研究") else " · 等待升级"
		var cost_label := IronTheme.make_label(text, 13, IronTheme.INK_SECONDARY, false, true)
		cost_label.name = "Cost"
		box.add_child(cost_label)
	var links := HFlowContainer.new()
	links.add_theme_constant_override("h_separation", 10)
	box.add_child(links)
	var needs := TechEngine.requires_for(id, race)
	if not done and int(info.tier) > TechEngine.institute_level(_state):
		if TechEngine.has_tech(_state, "academia"):
			var facility := Button.new()
			facility.name = "LocateInstitute"
			facility.text = "首都研究院 ›"
			facility.tooltip_text = "定位首都已有的研究院，尚未开工时查看蓝图"
			IronTheme.style_button(facility, "steel", true)
			facility.pressed.connect(institute_requested.emit)
			links.add_child(facility)
		elif not needs.has("academia"):
			links.add_child(_tech_link("academia", "开办研究院 · 学术圈 ›"))
	_add_links(links, "前置", needs)
	_add_links(links, "后续", TechEngine.ids_for(race).filter(func(k): return TechEngine.requires_for(k, race).has(id)))


func _add_links(row: HFlowContainer, caption: String, ids: Array) -> void:
	row.add_child(IronTheme.make_label("%s：%s" % [caption, "无" if ids.is_empty() else ""], 11, IronTheme.INK_MUTED))
	for id: String in ids:
		var page: String = GameConstants.TECH_DEFS[id].page
		var link := _tech_link(id, ("" if page == GameConstants.TECH_DEFS[_selected].page else PAGE_LABELS[page] + "·") + TechEngine.tech_name(id) + (" ✓" if TechEngine.has_tech(_state, id) else ""))
		link.name = "Link_" + id
		row.add_child(link)


# ---------------- 绘制 ----------------

# 卡片左侧色条表示状态，底边细条表示研究进度
class TechCard extends Button:
	var tone := Color.WHITE
	var share := 0.0

	func _draw() -> void:
		var u := IronTheme.ui_scale
		draw_rect(Rect2(roundf(3 * u), roundf(10 * u), roundf(3 * u), size.y - roundf(20 * u)), tone)
		if share > 0.0:
			var track := Rect2(roundf(12 * u), size.y - roundf(5 * u), size.x - roundf(20 * u), roundf(2 * u))
			draw_rect(track, IronTheme.BORDER_STRONG)
			track.size.x *= minf(share, 1.0)
			draw_rect(track, IronTheme.BRONZE_BRIGHT)


# 图标：房屋为建筑，盾牌为兵种，卷轴为国家加成
class TechGlyph extends Control:
	var kind := "policy"
	var tone := Color.WHITE

	func _init() -> void:
		custom_minimum_size = Vector2(16, 16)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * size.x / 16.0)
		match kind:
			"building":
				draw_polyline([Vector2(1, 8), Vector2(8, 2), Vector2(15, 8)], tone, 1.6, true)
				draw_polyline([Vector2(3, 8), Vector2(3, 14), Vector2(13, 14), Vector2(13, 8)], tone, 1.6, true)
				draw_line(Vector2(8, 14), Vector2(8, 10), tone, 2.0)
			"unit":
				draw_polyline([Vector2(2, 3), Vector2(14, 3), Vector2(13, 10), Vector2(8, 15), Vector2(3, 10), Vector2(2, 3)], tone, 1.6, true)
				draw_line(Vector2(8, 3), Vector2(8, 14), tone, 1.2)
				draw_line(Vector2(3, 7), Vector2(13, 7), tone, 1.2)
			_:
				draw_polyline([Vector2(3, 2), Vector2(13, 2), Vector2(13, 14), Vector2(3, 14), Vector2(3, 2)], tone, 1.6, true)
				for y in [5.5, 8.0, 10.5]: draw_line(Vector2(5.5, y), Vector2(10.5, y), tone, 1.0)


# 画布：先画分层底色与横线，再画前置连线，卡片是子节点，盖在线上
class TreeCanvas extends Control:
	var plan: Dictionary = {}
	var cards: Dictionary = {}
	var card_size := Vector2(200, 100)
	var institute := 0
	var known: Array = []
	var route: Array = []

	func cell_position(cell: Vector2i) -> Vector2:
		return Vector2(IronTheme.px(GUTTER) + cell.x * (card_size.x + IronTheme.px(GAP_X)), IronTheme.px(GAP_Y / 2.0) + cell.y * (card_size.y + IronTheme.px(GAP_Y)))

	# 折线：能沿前置所在列直下就在子科技上方拐弯，否则在前置下方先拐弯
	func edge_points(from: String, to: String) -> PackedVector2Array:
		var a: Vector2i = plan.cells[from]
		var b: Vector2i = plan.cells[to]
		var start := cell_position(a) + Vector2(card_size.x / 2.0, card_size.y)
		var end := cell_position(b) + Vector2(card_size.x / 2.0, 0)
		if a.x == b.x: return [start, end]
		# 同一间隙里不同前置的横线错开，免得看成一条
		var shift := IronTheme.px(float(a.x % 5) * 8.0)
		var lead := IronTheme.px(20.0)
		var bend := end.y - lead - shift if TechPanel._lane_free(plan.cells, a.x, a.y, b.y) else start.y + lead + shift
		return [start, Vector2(start.x, bend), Vector2(end.x, bend), end]

	func _draw() -> void:
		if plan.is_empty(): return
		var full := maxf(size.x, custom_minimum_size.x)
		var font := IronTheme.get_font(true)
		var small := IronTheme.get_font()
		var r := 0
		while r < plan.rows.size():
			var tier: int = plan.rows[r]
			var last := r
			while last + 1 < plan.rows.size() and plan.rows[last + 1] == tier: last += 1
			var top := cell_position(Vector2i(0, r)).y - IronTheme.px(GAP_Y / 2.0)
			var bottom := cell_position(Vector2i(0, last)).y + card_size.y + IronTheme.px(GAP_Y / 2.0)
			var open := institute >= tier
			if not open: draw_rect(Rect2(0, top, full, bottom - top), Color(IronTheme.BG_VOID, 0.55))
			if r > 0: draw_line(Vector2(0, top), Vector2(full, top), IronTheme.BRONZE_DIM if open else IronTheme.BORDER_STRONG, 1.0)
			var middle := (top + bottom) / 2.0
			var lines := ["基础科技", "无需研究院"] if tier == 0 else ["%s级" % TIER_NUMERALS[tier], "研究院", "已开放" if open else "未达到"]
			for i in lines.size():
				var px := IronTheme.native_font_size(IronTheme.TYPE_SECONDARY)
				draw_string(font if i == 0 else small, Vector2(2, middle + (i - (lines.size() - 1) / 2.0) * (px + IronTheme.px(6.0)) + px * 0.4), lines[i],
					HORIZONTAL_ALIGNMENT_CENTER, IronTheme.px(GUTTER - 10.0), px, (IronTheme.BRONZE_BRIGHT if i == 0 else IronTheme.INK_SECONDARY) if open else IronTheme.INK_MUTED)
			r = last + 1
		# 高亮的路线最后画，不被普通连线盖住
		for bright in [false, true]:
			for edge in plan.edges:
				var on_route: bool = route.has(edge[1]) and route.size() > 0
				if on_route != bright: continue
				var tone := IronTheme.BRONZE_BRIGHT if on_route else IronTheme.MOSS_BORDER if known.has(edge[0]) else IronTheme.BORDER_STRONG
				var points := edge_points(edge[0], edge[1])
				draw_polyline(points, tone, (2.5 if on_route else 1.5) * IronTheme.ui_scale)
				var tip := points[points.size() - 1]
				draw_colored_polygon([tip, tip + Vector2(-4, -6) * IronTheme.ui_scale, tip + Vector2(4, -6) * IronTheme.ui_scale], tone)
