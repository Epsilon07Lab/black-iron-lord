class_name TechPanel
extends VBoxContainer

# 科技与研究：顶部为当前研究、分页与搜索，中部为竖向科技树，底部为选中科技的详情。

signal action_requested(action: Dictionary)

const PAGE_LABELS := {"social":"社会", "production":"生产", "military":"军事"}
const TIER_NUMERALS: Array[String] = ["", "一", "二", "三"]
const GUTTER := 74.0
const GAP_X := 14.0
const GAP_Y := 36.0
const CARD_MIN := 164.0
const CARD_MAX := 250.0

var _state: Dictionary = {}
var _page := "social"
var _selected := ""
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


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)


func _ready() -> void:
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER_STRONG, 5, 1, 12, 8))
	add_child(top)
	_summary = VBoxContainer.new()
	_summary.add_theme_constant_override("separation", 4)
	top.add_child(_summary)

	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 12)
	bar.add_theme_constant_override("v_separation", 6)
	add_child(bar)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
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
	_search.custom_minimum_size = Vector2(190, 0)
	_search.clear_button_enabled = true
	_search.keep_editing_on_text_submit = true
	_search.text_changed.connect(_on_search_changed)
	_search.text_submitted.connect(func(_text: String) -> void: _next_hit())
	finder.add_child(_search)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.resized.connect(_rebuild_tree)
	add_child(_scroll)
	_canvas = TreeCanvas.new()
	_canvas.name = "Tree"
	_scroll.add_child(_canvas)

	_detail = PanelContainer.new()
	_detail.name = "Detail"
	_detail.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER_STRONG, 5, 1, 12, 8))
	add_child(_detail)
	_rebuild()


func update_view(state: Dictionary) -> void:
	_state = state
	if is_node_ready(): _rebuild()


# 翻到并选中某项科技，供建筑与兵种的锁定提示跳转
func focus_tech(id: String) -> void:
	if not is_node_ready() or _state.is_empty() or not TechEngine.ids_for(str(_state.race)).has(id): return
	_selected = id
	_page = GameConstants.TECH_DEFS[id].page
	_rebuild()
	# 滚动范围要等容器完成排版后才更新
	await get_tree().process_frame
	await get_tree().process_frame
	var card: Control = _canvas.cards.get(_selected)
	if card == null: return
	_scroll.scroll_vertical = int(card.position.y + card.size.y / 2.0 - _scroll.size.y / 2.0)
	_scroll.scroll_horizontal = int(card.position.x + card.size.x / 2.0 - _scroll.size.x / 2.0)


func _rebuild() -> void:
	if _state.is_empty() or not _state.has("tech"): return
	var ids := TechEngine.ids_for(str(_state.race))
	if not ids.has(_selected):
		var ready := TechEngine.available(_state)
		_selected = str(_state.tech.current) if ids.has(_state.tech.current) else (str(ready[0]) if not ready.is_empty() else str(ids[0]))
		_page = GameConstants.TECH_DEFS[_selected].page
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
	var current: String = tech.current
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	_summary.add_child(line)
	if current.is_empty():
		var all_done := TechEngine.ids_for(str(_state.race)).all(func(id): return TechEngine.has_tech(_state, id))
		line.add_child(IronTheme.make_label("全部科技均已掌握。" if all_done else "尚未选定科技，本月研究点不会保留。", 13, IronTheme.AMBER, true))
	else:
		var reason := TechEngine.research_lock(_state, current)
		var link := _tech_link(current, "正在研究：%s（%s）" % [TechEngine.tech_name(current), "约 %d 个月" % TechEngine.months_left(_state, current) if reason.is_empty() else "暂停，" + reason])
		link.name = "Current"
		link.add_theme_color_override("font_color", IronTheme.INK_PRIMARY if reason.is_empty() else IronTheme.RUST_BRIGHT)
		line.add_child(link)
		var price := TechEngine.cost(_state, current)
		var spent := int(tech.progress.get(current, 0))
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(80, 10)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = float(price)
		bar.value = float(spent)
		bar.show_percentage = false
		line.add_child(bar)
		line.add_child(IronTheme.make_label("%d / %d" % [spent, price], 11, IronTheme.INK_SECONDARY))
	var speed := TechEngine.points(_state, current)
	var level := TechEngine.institute_level(_state)
	var hint := "研究院 %d 级" % level
	if level == 0: hint = "尚无研究院，" + ("可在首都区块兴建" if TechEngine.has_tech(_state, "academia") else "先研究「学术圈」")
	elif level < 3: hint += "，升到 %d 级开放下一层" % (level + 1)
	var info := IronTheme.make_label("每月 %d 点 · 平均识字率 %d%% · %s" % [speed.total, roundi(speed.literacy), hint], 11, IronTheme.INK_SECONDARY, false, true)
	info.mouse_filter = Control.MOUSE_FILTER_STOP
	info.tooltip_text = "每月 %d 点 = （基础 %d + 研究院 %d）×（1 + 识字率加成 %.1f%%）%s\n识字率上限 %d%%" % [speed.total, speed.base, speed.institute, speed.literacyPct,
		"" if is_equal_approx(speed.raceMult, 1.0) else " × 种族 %d%%" % roundi(speed.raceMult * 100.0), GameConstants.LITERACY_CAP_BASE + TechEngine.bonus(_state, "literacyCap")]
	_summary.add_child(info)


func _rebuild_tabs(ids: Array) -> void:
	IronTheme.clear_children(_tabs)
	for page: String in GameConstants.TECH_PAGES:
		var mine := ids.filter(func(id): return GameConstants.TECH_DEFS[id].page == page)
		var btn := Button.new()
		btn.name = "Page_" + page
		btn.text = "%s  %d/%d" % [PAGE_LABELS[page], mine.filter(func(id): return TechEngine.has_tech(_state, id)).size(), mine.size()]
		var found := _hits.filter(func(id): return mine.has(id)).size()
		if found > 0: btn.text += "  · 找到 %d" % found
		IronTheme.style_button(btn, "nav_active" if page == _page else "nav", true)
		btn.pressed.connect(func() -> void:
			_page = page
			_scroll.scroll_vertical = 0
			_rebuild())
		_tabs.add_child(btn)
	_search_note.text = "" if _query.strip_edges().is_empty() else "无匹配" if _hits.is_empty() else "%d / %d" % [_hits.find(_selected) + 1, _hits.size()]


# ---------------- 科技树 ----------------

func _rebuild_tree() -> void:
	if _state.is_empty() or not _state.has("tech"): return
	var owner_focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var refocus := owner_focus != null and _canvas.is_ancestor_of(owner_focus)
	var plan := _page_layout()
	var line_height := func(px: int) -> float: return IronTheme.get_font().get_height(IronTheme.scaled_font_size(px))
	var card_size := Vector2(clampf(floorf((_scroll.size.x - GUTTER - 10.0) / float(plan.columns)) - GAP_X, CARD_MIN, CARD_MAX),
		ceilf(line_height.call(13) + line_height.call(11) * 2.0 + line_height.call(12) + 30.0))
	IronTheme.clear_children(_canvas)
	_canvas.cards = {}
	_canvas.plan = plan
	_canvas.card_size = card_size
	_canvas.institute = TechEngine.institute_level(_state)
	_canvas.known = TechEngine.known(_state)
	_canvas.route = TechEngine.missing_path(_state, _selected)
	for id: String in plan.cells:
		var card := _make_card(id)
		card.position = _canvas.cell_position(plan.cells[id])
		card.size = card_size
		_canvas.add_child(card)
		_canvas.cards[id] = card
	_canvas.custom_minimum_size = _canvas.cell_position(Vector2i(plan.columns - 1, plan.rows.size() - 1)) + card_size + Vector2(6, 16)
	_canvas.queue_redraw()
	if refocus and _canvas.cards.has(_selected): _canvas.cards[_selected].grab_focus()


func _make_card(id: String) -> Button:
	var info: Dictionary = GameConstants.TECH_DEFS[id]
	var race := str(_state.race)
	var done := TechEngine.has_tech(_state, id)
	var active: bool = _state.tech.current == id
	var ready := TechEngine.research_lock(_state, id).is_empty()
	var missing := TechEngine.requires_for(id, race).filter(func(need): return not TechEngine.has_tech(_state, need))
	var tone := IronTheme.MOSS_BRIGHT if done else IronTheme.BRONZE_BRIGHT if ready else IronTheme.RUST_BRIGHT if active else IronTheme.INK_MUTED
	var card := TechCard.new()
	card.name = "Tech_" + id
	card.tooltip_text = str(info.desc)
	card.tone = tone
	card.share = float(_state.tech.progress.get(id, 0)) / float(TechEngine.cost(_state, id)) if not done else 0.0
	var fill := IronTheme.BRONZE_SUBTLE.blend(Color(IronTheme.BG_ELEVATED, 0.6)) if active else IronTheme.BG_ELEVATED if done or ready else IronTheme.BG_INSET
	var edge := IronTheme.BRONZE_BRIGHT if id == _selected else IronTheme.MOSS_BORDER if done else IronTheme.BRONZE_BORDER if ready else IronTheme.BORDER_STRONG
	card.add_theme_stylebox_override("normal", IronTheme.make_box(fill, edge, 5, 2 if id == _selected else 1, 0, 0))
	card.add_theme_stylebox_override("hover", IronTheme.make_box(IronTheme.BG_HOVER, IronTheme.BRONZE, 5, 2 if id == _selected else 1, 0, 0))
	card.add_theme_stylebox_override("pressed", card.get_theme_stylebox("hover"))
	card.add_theme_stylebox_override("focus", IronTheme.make_box(Color.TRANSPARENT, IronTheme.INK_PRIMARY, 5, 1, 0, 0))
	if not _query.strip_edges().is_empty() and not _hits.has(id): card.modulate.a = 0.35
	card.pressed.connect(func() -> void:
		_selected = id
		_rebuild())

	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]: pad.add_theme_constant_override("margin_" + side, {"left":12, "top":6, "right":8, "bottom":7}[side])
	card.add_child(pad)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	pad.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	box.add_child(head)
	var glyph := TechGlyph.new()
	glyph.kind = glyph_kind(id, race)
	glyph.tone = tone
	head.add_child(glyph)
	var title := IronTheme.make_label(str(info.name), 13, IronTheme.INK_PRIMARY if done or ready or active else IronTheme.INK_SECONDARY, true)
	_clip(title)
	head.add_child(title)
	var gains := IronTheme.make_label(gains_text(id, race), 11, IronTheme.INK_BODY if done or ready or active else IronTheme.INK_MUTED, false, true)
	gains.max_lines_visible = 2
	gains.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	gains.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(gains)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 4)
	box.add_child(foot)
	var status := "已掌握"
	if active: status = "研究中 · %d 月" % TechEngine.months_left(_state, id) if ready else "研究暂停"
	elif ready: status = "约 %d 个月" % TechEngine.months_left(_state, id)
	elif not missing.is_empty(): status = "缺前置"
	elif not done: status = "需%s级研究院" % TIER_NUMERALS[int(info.tier)]
	var status_label := IronTheme.make_label(status, 11, tone)
	_clip(status_label)
	foot.add_child(status_label)
	_ignore_mouse(pad)
	# 跨页前置不画长线，用可点的标签代替
	var abroad := missing.filter(func(need): return GameConstants.TECH_DEFS[need].page != info.page)
	if not abroad.is_empty():
		var tag := _tech_link(abroad[0], "%s·%s ›" % [PAGE_LABELS[GameConstants.TECH_DEFS[abroad[0]].page], TechEngine.tech_name(abroad[0])])
		tag.name = "Abroad"
		foot.add_child(tag)
	elif ready and not active:
		foot.add_child(_research_button(id))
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
	if open.units.any(func(k): return not GameConstants.race_lacks_unit(race, k)): return "unit"
	if id == "academia" or open.buildings.any(func(k): return not GameConstants.race_lacks_building(race, k)): return "building"
	return "policy"


func _research_button(id: String) -> Button:
	var btn := Button.new()
	btn.name = "Research"
	btn.text = "继续" if int(_state.tech.progress.get(id, 0)) > 0 else "研究"
	btn.tooltip_text = "改为研究「%s」，其他科技的进度会保留" % TechEngine.tech_name(id)
	IronTheme.style_button(btn, "moss", true)
	for state_name in ["normal", "hover", "pressed"]:
		var slim: StyleBoxFlat = btn.get_theme_stylebox(state_name)
		slim.content_margin_top = 1
		slim.content_margin_bottom = 1
	btn.pressed.connect(func() -> void:
		_selected = id
		action_requested.emit({"type":"SET_RESEARCH", "tech":id}))
	return btn


func _tech_link(id: String, text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.tooltip_text = "查看「%s」" % TechEngine.tech_name(id)
	IronTheme.style_button(btn, "ghost", true)
	for state_name in ["normal", "hover", "pressed"]:
		var slim: StyleBoxFlat = btn.get_theme_stylebox(state_name)
		slim.set_content_margin_all(1)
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
	box.add_theme_constant_override("separation", 3)
	_detail.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	head.add_child(IronTheme.make_label(str(info.name), 14, IronTheme.BRONZE_BRIGHT, true))
	var desc := IronTheme.make_label(str(info.desc), 11, IronTheme.INK_SECONDARY)
	desc.name = "Desc"
	_clip(desc)
	head.add_child(desc)
	var route := TechEngine.missing_path(_state, id)
	if done: head.add_child(IronTheme.make_badge("已掌握", "moss"))
	elif _state.tech.current == id: head.add_child(IronTheme.make_badge("研究中" if reason.is_empty() else "暂停", "amber" if reason.is_empty() else "rust"))
	elif reason.is_empty(): head.add_child(_research_button(id))
	else:
		# 前置未齐时，直接从路线上第一项能研究的开始
		var first: Array = route.filter(func(k): return k != id and k != _state.tech.current and TechEngine.research_lock(_state, k).is_empty())
		if not first.is_empty() and not route.has(_state.tech.current):
			var start := _research_button(first[0])
			start.name = "ResearchFirst"
			start.text = "先研究「%s」" % TechEngine.tech_name(first[0])
			head.add_child(start)
	var gains := IronTheme.make_label(gains_text(id, race), 12, IronTheme.INK_BODY, false, true)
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
		if route.size() > 1: text += " · 连同前置共 %d 项，按现在的速度约 %d 个月" % [route.size(), months]
		else: text += " · 约 %d 个月" % months
		var need_level := 0
		for step in route: need_level = maxi(need_level, int(GameConstants.TECH_DEFS[step].tier))
		if need_level > TechEngine.institute_level(_state): text += " · 需%s级研究院" % TIER_NUMERALS[need_level]
		var cost_label := IronTheme.make_label(text, 11, IronTheme.INK_SECONDARY, false, true)
		cost_label.name = "Cost"
		box.add_child(cost_label)
	var links := HFlowContainer.new()
	links.add_theme_constant_override("h_separation", 4)
	box.add_child(links)
	var needs := TechEngine.requires_for(id, race)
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
		draw_rect(Rect2(3, 6, 3, size.y - 12), tone)
		if share > 0.0:
			draw_rect(Rect2(12, size.y - 5, size.x - 20, 2), IronTheme.BORDER_STRONG)
			draw_rect(Rect2(12, size.y - 5, (size.x - 20) * minf(share, 1.0), 2), IronTheme.BRONZE_BRIGHT)


# 图标：房屋为建筑，盾牌为兵种，卷轴为国家加成
class TechGlyph extends Control:
	var kind := "policy"
	var tone := Color.WHITE

	func _init() -> void:
		custom_minimum_size = Vector2(16, 16)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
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
		return Vector2(GUTTER + cell.x * (card_size.x + GAP_X), GAP_Y / 2.0 + cell.y * (card_size.y + GAP_Y))

	# 折线：能沿前置所在列直下就在子科技上方拐弯，否则在前置下方先拐弯
	func edge_points(from: String, to: String) -> PackedVector2Array:
		var a: Vector2i = plan.cells[from]
		var b: Vector2i = plan.cells[to]
		var start := cell_position(a) + Vector2(card_size.x / 2.0, card_size.y)
		var end := cell_position(b) + Vector2(card_size.x / 2.0, 0)
		if a.x == b.x: return [start, end]
		# 同一间隙里不同前置的横线错开，免得看成一条
		var shift := float(a.x % 4) * 5.0
		var bend := end.y - 10.0 - shift if TechPanel._lane_free(plan.cells, a.x, a.y, b.y) else start.y + 10.0 + shift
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
			var top := cell_position(Vector2i(0, r)).y - GAP_Y / 2.0
			var bottom := cell_position(Vector2i(0, last)).y + card_size.y + GAP_Y / 2.0
			var open := institute >= tier
			if not open: draw_rect(Rect2(0, top, full, bottom - top), Color(IronTheme.BG_VOID, 0.55))
			if r > 0: draw_line(Vector2(0, top), Vector2(full, top), IronTheme.BRONZE_DIM if open else IronTheme.BORDER_STRONG, 1.0)
			var middle := (top + bottom) / 2.0
			var lines := ["基础科技", "无需研究院"] if tier == 0 else ["%s级" % TIER_NUMERALS[tier], "研究院", "已开放" if open else "未达到"]
			for i in lines.size():
				var px := IronTheme.scaled_font_size(12 if i == 0 else 10)
				draw_string(font if i == 0 else small, Vector2(2, middle + (i - (lines.size() - 1) / 2.0) * (px + 6.0) + px * 0.4), lines[i],
					HORIZONTAL_ALIGNMENT_CENTER, GUTTER - 10.0, px, (IronTheme.BRONZE_BRIGHT if i == 0 else IronTheme.INK_SECONDARY) if open else IronTheme.INK_MUTED)
			r = last + 1
		# 高亮的路线最后画，不被普通连线盖住
		for bright in [false, true]:
			for edge in plan.edges:
				var on_route: bool = route.has(edge[1]) and route.size() > 0
				if on_route != bright: continue
				var tone := IronTheme.BRONZE_BRIGHT if on_route else IronTheme.MOSS_BORDER if known.has(edge[0]) else IronTheme.BORDER_STRONG
				var points := edge_points(edge[0], edge[1])
				draw_polyline(points, tone, 2.5 if on_route else 1.5)
				var tip := points[points.size() - 1]
				draw_colored_polygon([tip, tip + Vector2(-4, -6), tip + Vector2(4, -6)], tone)
