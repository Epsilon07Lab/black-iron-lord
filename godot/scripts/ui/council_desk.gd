class_name CouncilDesk
extends VBoxContainer

## 领主之路、物资详情与月报共用同一阅读窗。只发出跳转请求，所有费用仍由玩家在原页面确认。
signal navigate(target: Dictionary)
signal closed
signal chapter_read(id: String)
signal hints_changed(enabled: bool)

const Art = preload("res://scripts/ui/court_art.gd")
const PAGE_SIZE := 12

var _state: Dictionary
var _title: Label
var _body: VBoxContainer
var _scroll: ScrollContainer
var _footer: HFlowContainer
var _catalog: Array[Dictionary] = []
var _search: LineEdit
var _category: OptionButton
var _count: Label
var _selected := ""
var _limit := PAGE_SIZE


func open(state: Dictionary, page: String, key := "", month_change := {}, topics: Array[String] = [], hints := false) -> void:
	name = "CouncilDesk"
	_state = state
	add_theme_constant_override("separation", 10)
	var header := HBoxContainer.new()
	add_child(header)
	_title = IronTheme.make_label("", 18, IronTheme.BRONZE_BRIGHT, true, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var close := Button.new()
	close.text = "关闭  Esc"
	IronTheme.style_button(close, "ghost", true)
	close.pressed.connect(closed.emit)
	header.add_child(close)
	add_child(HSeparator.new())
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 9)
	_scroll.add_child(_body)
	_footer = HFlowContainer.new()
	_footer.add_theme_constant_override("h_separation", 8)
	add_child(_footer)
	match page:
		"path": _path()
		"resource": _resource(key)
		"report": _report(month_change)
		"manual": _manual(key)
		"practice": _practice(key)
		"advisors": _advisors(topics, hints)


func _text(content: String, color := IronTheme.INK_BODY) -> void:
	_body.add_child(IronTheme.make_label(content, 13, color, false, true))


func _heading(content: String) -> void:
	_body.add_child(IronTheme.make_label(content, 14, IronTheme.BRONZE_BRIGHT, true, true))


func _link(caption: String, target: Dictionary, primary := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.tooltip_text = target.get("detail", "")
	IronTheme.style_button(button, "primary" if primary else "steel", false)
	button.pressed.connect(func() -> void: navigate.emit(target))
	_footer.add_child(button)
	return button


func _manual(key: String) -> void:
	_title.text = "领主手册"
	_catalog = LordManual.entries(_state)
	var tools := HBoxContainer.new()
	add_child(tools)
	move_child(tools, _scroll.get_index())
	_search = LineEdit.new()
	_search.name = "ManualSearch"
	_search.placeholder_text = "查规则、蓝图、兵种或科技效果"
	_search.clear_button_enabled = true
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_text: String) -> void: _filter())
	tools.add_child(_search)
	_category = OptionButton.new()
	_category.name = "ManualCategory"
	for label: String in LordManual.CATEGORIES: _category.add_item(label)
	_category.item_selected.connect(func(_at: int) -> void: _filter())
	tools.add_child(_category)
	_count = IronTheme.make_label("", 12, IronTheme.INK_SECONDARY)
	tools.add_child(_count)
	_link("请教顾问", {"page":"advisors"}, true).name = "AskAdvisors"
	_link("进阶实战", {"page":"practice"}).name = "Practice"
	_link("领主之路", {"page":"path"})
	_link("上月报告", {"page":"report"}).disabled = _state.chronicles.is_empty()
	_selected = key
	_show_results()


func _filter() -> void:
	_selected = ""
	_limit = PAGE_SIZE
	_scroll.scroll_vertical = 0
	_show_results()


func _show_results() -> void:
	IronTheme.clear_children(_body)
	var term := _search.text.strip_edges().to_lower()
	var group: String = LordManual.CATEGORIES[_category.selected]
	var matches: Array[Dictionary] = []
	var related: Array[Dictionary] = []
	for item in _catalog:
		if group != "全部" and item.category != group: continue
		if item.id == _selected: matches.push_front(item)
		elif term.is_empty() or term in str(item.title).to_lower(): matches.append(item)
		elif term in (str(item.body) + str(item.category)).to_lower(): related.append(item)
	matches.append_array(related)
	_count.text = "%d 条" % matches.size()
	if matches.is_empty():
		_text("没有找到匹配条目。换个短词试试，或清除分类和关键词。")
		_inline(_body, "重置筛选", func() -> void:
			_search.clear()
			_category.select(0)
			_filter()
		)
		return
	for i in mini(_limit, matches.size()):
		var item := matches[i]
		var expanded: bool = item.id == _selected
		var heading := "%s　%s · %s" % ["▾" if expanded else "›", item.category, item.title]
		var btn := _inline(_body, heading, _select.bind(item.id), "selected" if expanded else "ghost")
		btn.name = "Entry_" + item.id
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if expanded:
			_text(item.body)
			var action := _inline(_body, item.link + " ›", navigate.emit.bind(item.target), "steel")
			action.name = "OpenEntry"
			action.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			_body.add_child(HSeparator.new())
			if LordManual.CHAPTERS.has(item.id): chapter_read.emit(item.id)
	if matches.size() > _limit:
		_inline(_body, "更多条目 ↓", func() -> void:
			_limit += PAGE_SIZE
			_show_results()
		)


func _select(id: String) -> void:
	_selected = "" if id == _selected else id
	_scroll.scroll_vertical = 0
	_show_results()


func _inline(parent: Control, caption: String, action: Callable, style := "steel") -> Button:
	var button := Button.new()
	button.text = caption
	IronTheme.style_button(button, style, true)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _advisors(topics: Array[String], hints: bool) -> void:
	_title.text = "顾问议事厅 · %d年%d月" % [_state.year, _state.month]
	if not topics.is_empty():
		_heading("新遇到的情况 · 点开后可在手册回顾")
		var links := HFlowContainer.new()
		_body.add_child(links)
		for id in topics:
			var topic := _inline(links, LordManual.CHAPTERS[id][1], navigate.emit.bind({"page":"manual","key":id}), "amber")
			topic.name = "Topic_" + id
	for note: Dictionary in CouncilAdvisors.meeting(_state):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_body.add_child(row)
		var portrait: TextureRect
		if note.role == "general":
			portrait = Art.character({"race":_state.race,"role":"general"}, 52)
		elif note.role == "admiral":
			portrait = Art.court(_state.race, false, 52)
			portrait.texture = Art.admiral(_state.race, "gunnery")
		else:
			portrait = Art.court(_state.race, note.role == "envoy", 52)
		portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(portrait)
		var card := VBoxContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(card)
		card.add_child(IronTheme.make_label(CouncilAdvisors.NAMES[note.role] + "　" + note.title, 14, IronTheme.BRONZE_BRIGHT, true, true))
		card.add_child(IronTheme.make_label(note.body, 13, IronTheme.INK_BODY, false, true))
		var actions := HFlowContainer.new()
		card.add_child(actions)
		_inline(actions, note.link + " ›", navigate.emit.bind(note.target)).name = "Advice_" + note.role
		_inline(actions, "了解规则", navigate.emit.bind({"page":"manual","key":note.topic}), "ghost")
		_body.add_child(HSeparator.new())
	var toggle := CheckBox.new()
	toggle.name = "ContextHints"
	toggle.text = "提示新情况"
	toggle.tooltip_text = "在本局左栏标出首次遇到的情况。阅读后不再提示，随游戏存档保存在本机。"
	toggle.button_pressed = hints
	toggle.toggled.connect(func(enabled: bool) -> void:
		hints_changed.emit(enabled)
		navigate.emit({"page":"advisors"})
	)
	_footer.add_child(toggle)
	_link("进阶实战", {"page":"practice"}, true).name = "Practice"
	_link("手册目录", {"page":"manual"})
	_link("领主之路", {"page":"path"})


func _practice(key: String) -> void:
	var course: Array = LordPath.PRACTICE[key]
	_title.text = "进阶实战 · " + str(course[0])
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 6)
	_body.add_child(tabs)
	for id: String in LordPath.PRACTICE:
		var link := navigate.emit.bind({"page":"practice","key":id})
		var tab := _inline(tabs, LordPath.PRACTICE[id][0], link, "selected" if key == id else "steel")
		tab.name = "Practice_" + id
	_text(course[2], IronTheme.INK_SECONDARY)
	var steps := LordPath.practice(_state, key)
	var next := {}
	var done := 0
	for task: Dictionary in steps:
		var prefix := "○　"
		var tone := IronTheme.INK_SECONDARY
		if task.met:
			done += 1
			prefix = "✓　"
			tone = IronTheme.MOSS_BRIGHT
		elif next.is_empty():
			next = task
			prefix = "›　"
			tone = IronTheme.BRONZE_BRIGHT
		_text(prefix + task.title, tone)
	_body.add_child(HSeparator.new())
	if not next.is_empty():
		_heading("下一步 · " + str(next.title))
		_text(next.detail)
		_link(next.link, next.target, true).name = "PracticeNext"
	else:
		_heading("全部达成！可以试试其他路线。")
	_text("当前达成 %d/%d，按领地现状统计。全部练习都可以自由选择。" % [done, steps.size()], IronTheme.INK_MUTED)
	_link("查阅规则", {"page":"manual","key":course[1]})
	_link("请教顾问", {"page":"advisors"})


func _path() -> void:
	var info := TurnEngine.can_advance_stage(_state)
	if not info.nextStage:
		_title.text = "帝国之路 · 世界霸权"
		_text("霸权进度 %d%%。管理枢密院、法令与行省，留意疆域容量和地方控制力。" % int(_state.empire.get("hegemonyScore", 0)))
	else:
		_title.text = "领主之路 · 晋升" + str(GameConstants.STAGE_DEFS[info.nextStage].title)
		_text("按自己的节奏发展。满足全部条件后，在「外交与帝国」确认晋升。", IronTheme.INK_SECONDARY)
		for check: Dictionary in info.checks:
			var line := HBoxContainer.new()
			_body.add_child(line)
			var label := IronTheme.make_label(("已满足　" if check.met else "还需努力　") + str(check.label), 13, IronTheme.MOSS_BRIGHT if check.met else IronTheme.INK_PRIMARY, true)
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(label)
			var bar := ProgressBar.new()
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(174, 9)
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bar.max_value = maxf(1.0, float(check.required))
			bar.value = check.current
			bar.add_theme_stylebox_override("background", IronTheme.make_box(IronTheme.BG_DESK, Color.TRANSPARENT, 3, 0))
			bar.add_theme_stylebox_override("fill", IronTheme.make_box(IronTheme.MOSS if check.met else IronTheme.BRONZE_BRIGHT, Color.TRANSPARENT, 3, 0))
			line.add_child(bar)
			var count := IronTheme.make_number("%d / %d" % [check.current, check.required])
			count.custom_minimum_size.x = 96
			line.add_child(count)
		_body.add_child(HSeparator.new())
		var goal := LordPath.objective(_state, info)
		if not goal.is_empty():
			_heading(goal.title)
			_text(goal.detail)
			_link("前往处理", goal, true)
		if not info.ready:
			_text("哨站让土地并入版图。选择有资源点的领地，等控制力达标后再开辟区块，才能建造建筑。", IronTheme.INK_SECONDARY)
	var capacity := TerritoryEngine.empire_capacity(_state)
	var influence: Dictionary = _state.previewLedger.influence
	_heading("疆域 %d/%d　影响力 %d/%d" % [capacity.used, capacity.cap, _state.influence, influence.cap])
	_text("下月影响力 %s。超过疆域容量会使控制力下降并增加行政开支。晋升、建设政治建筑或任命地方长官可以提高容量。" % IronTheme.fmt_signed(influence.net), IronTheme.AMBER if capacity.over else IronTheme.INK_SECONDARY)
	if not info.ready: _link("外交与帝国", {"tab":"empire"})
	_link("进阶实战", {"page":"practice"})


func _report(change: Dictionary) -> void:
	if _state.chronicles.is_empty():
		_title.text = "月报尚未生成"
		_text("推进第一个月后可查看国库、人口、军队与建设成果。")
		return
	var entry: Dictionary = _state.chronicles[0]
	var ledger: Dictionary = entry.ledger
	_title.text = "%s · %d年%d月" % ["首月报告" if entry.turn == 1 else "领地月报", entry.year, entry.month]
	if change.is_empty():
		_heading("账本净额")
		_text("读档后按历史账本显示。不含库存下限调整和部分月末交易。", IronTheme.INK_SECONDARY)
		_text("　".join(_ledger_values(ledger.net)))
	else:
		_heading("月结前后 · 不含本月已支付的开工费与征兵费")
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 18)
		grid.add_theme_constant_override("v_separation", 3)
		_body.add_child(grid)
		for key: String in change:
			var pair: Array = change[key]
			if pair[0] == pair[1] and key not in ["gold", "food", "population", "army"]: continue
			var label: String = {"population":"总人口", "army":"军力"}.get(key, IronTheme.res_name(key))
			var delta := int(pair[1]) - int(pair[0])
			var item := IronTheme.make_label(label, 13, IronTheme.INK_PRIMARY, true)
			item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(item)
			grid.add_child(IronTheme.make_number("%d  →  %d" % pair))
			grid.add_child(IronTheme.make_number(IronTheme.fmt_signed(delta), 13, IronTheme.delta_color(delta), true))
	var outcomes: Array[String] = []
	var completed := false
	for line: String in ledger.get("actionsTaken", []):
		if "竣工" in line: completed = true
		if "竣工" in line or "研究完成" in line or "哨站" in line or "纳入" in line or "落成" in line or "下水" in line:
			outcomes.append(line)
	if not outcomes.is_empty():
		_heading("建设与发展")
		_text("\n".join(outcomes))
	if completed: _text("这次先结算生产，再交付工程。新建筑从下一次月结起参与生产，请查看顶栏预测。", IronTheme.INK_SECONDARY)
	var items := MonthBrief.advice(_state)
	var next := LordPath.objective(_state, TurnEngine.can_advance_stage(_state))
	if not items.is_empty() and items[0].severity != "info": next = items[0]
	if not next.is_empty():
		_heading("本月建议 · " + str(next.title))
		_text(next.detail)
		_link("前往处理", next)
	_link("军情与编年", {"focus":"chronicle"})
	var proceed := Button.new()
	proceed.text = "继续执政"
	IronTheme.style_button(proceed, "primary", false)
	proceed.pressed.connect(closed.emit)
	_footer.add_child(proceed)


func _ledger_values(net: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	for key: String in GameConstants.RESOURCE_KEYS:
		if net.get(key, 0) != 0 or key in ["gold", "food"]:
			lines.append("%s %s" % [IronTheme.res_name(key), IronTheme.fmt_signed(net.get(key, 0))])
	return lines


func _resource(key: String) -> void:
	_title.text = "国库账目 · " + IronTheme.res_name(key)
	var ledger: Dictionary = _state.previewLedger
	var net := float(ledger.net.get(key, 0))
	var stock := float(_state.resources.get(key, 0))
	_heading("现有 %d　　下月净额 %s" % [floori(stock), IronTheme.fmt_signed(net)])
	_text("预计产入 %d　　预计消耗 %d" % [roundi(ledger.income.get(key, 0)), roundi(ledger.consumption.get(key, 0))])
	var months := MonthBrief.months_left(stock, net)
	if months < 100:
		_text("按当前消耗，下次结算将用尽。" if months == 0 else "按当前消耗，库存约能维持 %d 个月。" % months, IronTheme.AMBER_BRIGHT)
	if key == "gold":
		_text(IronTheme.format_gold_breakdown_tooltip(ledger))
		_link("财政与人口", {"tab":"territory", "focus":"finance"}, true)
	else:
		var uses := MonthBrief.resource_usage(_state, key, EconomyEngine.calculate_district_bonuses(_state).lines)
		if not uses.is_empty():
			_heading("相关建筑、部队与贸易")
			_text("\n".join(uses))
	var desc: String = WorldLore.RESOURCE_LORE.get(key, {}).get("desc", "")
	if not desc.is_empty(): _text(desc, IronTheme.INK_SECONDARY)
	if LordPath.SUPPLIERS.has(key) and not GameConstants.race_lacks_building(_state.race, LordPath.SUPPLIERS[key]):
		var build := LordPath.construction(_state, LordPath.SUPPLIERS[key])
		_link(build.title, build, true)
	if key != "gold":
		_link("产业管理", {"tab":"territory", "focus":"industry", "resource":key})
	if key in GameConstants.TRADABLE_RESOURCES or key in GameConstants.STRATEGIC_RESOURCES:
		_link("查看市场", {"tab":"exchange", "resource":key})
