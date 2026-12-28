class_name ObserverDesk
extends Control

# 看海观战台：全图常亮，自动逐月推演。顶部调速，左侧列国榜，右侧所看国家与世界要闻。
# 月结在工作线程计算，大地图上也不卡住镜头；同一时刻最多一个任务。

signal state_changed(state: Dictionary)
signal focus_changed()
signal menu_requested()
signal notice_requested(message: String)

# 每月间隔秒数；0 表示算完就走
const SPEEDS := [6.0, 3.0, 1.5, 0.7, 0.0]
const TOUR_SECONDS := 12.0
# 重画整张大地图要一百多毫秒，极速推演时隔半秒画一次，镜头才跟手
const MAP_SECONDS := 0.5
const NEWS_LINES := 60
const LEFT_WIDTH := 190.0
const RIGHT_WIDTH := 290.0

var state: Dictionary = {}
var speed := 2
var playing := false
# 打开弹窗时由主场景置位，暂停计时但不改变播放状态
var suspended := false
var followed := ""

var _map: HexMapView
var _frame: VBoxContainer
var _top: PanelContainer
var _left: PanelContainer
var _right: PanelContainer
var _date: Label
var _play: Button
var _step: Button
var _slider: HSlider
var _speed_label: Label
var _tour: Button
var _rows_box: VBoxContainer
var _rows: Dictionary = {}
var _country_scroll: ScrollContainer
var _country_box: VBoxContainer
var _fleet_choice: OptionButton
var _watched_fleet := ""
var _watched_hex := ""
var _news_box: VBoxContainer
var _elapsed := 0.0
var _toured := 0.0
var _map_age := 0.0
var _map_stale := false
var _panel_age := 0.0
var _panel_stale := false
var _task := -1
var _result: Dictionary = {}
var _bag: Array = []
var _rng := RandomNumberGenerator.new()
var _country_pool: Array[Label] = []
var _news_pool: Array[Label] = []
var _news_lines: Array = []
var _hex_owner: Dictionary = {}
var _hex_owner_state: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()
	_build_ui()
	hide()


func _build_ui() -> void:
	_map = HexMapView.new()
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_map)
	_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map.use_observer_layout()
	_map.hex_selected.connect(_on_hex_selected)

	var root := VBoxContainer.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("separation", 7)
	add_child(root)
	_frame = root

	_top = _panel()
	root.add_child(_top)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	_top.add_child(bar)
	_date = IronTheme.make_label("", 15, IronTheme.BRONZE_BRIGHT, true)
	_date.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_date)
	_play = _button(bar, "", "primary", "开始或暂停推演（空格）", toggle_play)
	_play.custom_minimum_size.x = 92
	_step = _button(bar, "下一月", "ghost", "暂停时只推演一个月", _start_month)
	_slider = HSlider.new()
	_slider.name = "ObserverSpeed"
	_slider.min_value = 0
	_slider.max_value = SPEEDS.size() - 1
	_slider.step = 1
	_slider.tick_count = SPEEDS.size()
	_slider.ticks_on_borders = true
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.custom_minimum_size.x = 130
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.tooltip_text = "每个月停留多久，越靠右越快（数字键 1–5）"
	_slider.value_changed.connect(func(value: float) -> void: set_speed(int(value)))
	bar.add_child(_slider)
	_speed_label = IronTheme.make_label("", 12, IronTheme.INK_SECONDARY)
	_speed_label.custom_minimum_size.x = 78
	bar.add_child(_speed_label)
	bar.add_child(VSeparator.new())
	_button(bar, "随机一国", "default", "随机跳到一个国家，看完一轮前不重复（R）", watch_random)
	_tour = _button(bar, "自动巡游", "ghost", "推演时每 %d 秒随机换一个国家" % int(TOUR_SECONDS), Callable())
	_tour.toggle_mode = true
	_tour.toggled.connect(_set_tour)
	_button(bar, "全图", "ghost", "回到世界全景（Home）", func() -> void:
		_follow_ship("")
		_map.show_world()
	)
	_button(bar, "菜单 (Esc)", "default", "存档、设置与返回主菜单", func() -> void: menu_requested.emit())

	var body := HBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	_left = _panel()
	_left.custom_minimum_size.x = LEFT_WIDTH
	_left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(_left)
	var ranks := VBoxContainer.new()
	ranks.add_theme_constant_override("separation", 2)
	_left.add_child(ranks)
	var caption := IronTheme.make_label("列国 · 疆域格数", 12, IronTheme.INK_SECONDARY)
	ranks.add_child(caption)
	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 1)
	ranks.add_child(_rows_box)

	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(gap)

	_right = _panel()
	_right.custom_minimum_size.x = RIGHT_WIDTH
	body.add_child(_right)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 9)
	_right.add_child(side)
	_country_scroll = ScrollContainer.new()
	_country_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(_country_scroll)
	_country_box = VBoxContainer.new()
	_country_box.add_theme_constant_override("separation", 5)
	_country_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_country_scroll.add_child(_country_box)
	_country_box.minimum_size_changed.connect(_fit_country)
	_right.resized.connect(_fit_country)
	_fleet_choice = OptionButton.new()
	_fleet_choice.name = "ObserverFleet"
	_fleet_choice.fit_to_longest_item = false
	_fleet_choice.clip_text = true
	_fleet_choice.tooltip_text = "追踪本国舰队、商船或海盗，直到取消或改看其他国家"
	_fleet_choice.item_selected.connect(func(i: int) -> void: _follow_ship(str(_fleet_choice.get_item_metadata(i))))
	IronTheme.style_button(_fleet_choice, "steel", true)
	side.add_child(_fleet_choice)
	side.add_child(HSeparator.new())
	side.add_child(IronTheme.make_label("世界要闻", 13, IronTheme.BRONZE_BRIGHT, true))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	_news_box = VBoxContainer.new()
	_news_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_news_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_news_box)

	_top.resized.connect(_sync_insets)
	resized.connect(_sync_insets)
	refresh_scale()
	set_speed(speed)
	_sync_play()


# 界面倍率变化后由主场景调用；控件本身由 UiScaler 放大，这里只处理外边距和地图安全区。
func refresh_scale() -> void:
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(IronTheme.px(7)))
	_sync_insets()


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", IronTheme.make_box(Color(IronTheme.BG_PANEL, 0.88), Color(IronTheme.BORDER_STRONG, 0.7), 5, 1, 10, 8))
	return panel


func _button(parent: Container, caption: String, variant: String, tip: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	IronTheme.style_button(button, variant)
	if action.is_valid():
		button.pressed.connect(action)
	parent.add_child(button)
	return button


# 多支舰队和商路可滚动查看，始终为追踪选择与世界要闻留出空间。
func _fit_country() -> void:
	_country_scroll.custom_minimum_size.y = minf(_country_box.get_combined_minimum_size().y, _right.size.y * 0.55)


func _sync_insets() -> void:
	_map.set_hud_insets(IronTheme.px(LEFT_WIDTH + 14.0), _top.size.y + IronTheme.px(14.0), IronTheme.px(RIGHT_WIDTH + 14.0), IronTheme.px(7.0))


func set_map_shortcuts(bindings: Dictionary) -> void:
	_map.set_map_shortcuts(bindings)


# 进入一局观战：先看世界全景，随后由玩家或巡游挑选国家
func open(next: Dictionary) -> void:
	close()
	state = next
	_bag.clear()
	for row: Dictionary in _rows.values():
		row.button.queue_free()
	_rows.clear()
	followed = str(ObserverEngine.ranking(state)[0].id)
	_rebuild_hex_owner()
	show()
	_sync_insets()
	_map.update_view(state, str(GameConstants.lookup(state.factions, followed).capitalHexId), true)
	_map.show_world()
	_refresh_panels()
	set_playing(true)


# 离开或换档前必须收回线程任务，结果作废
func close() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_result = {}
	_map_stale = false
	_panel_stale = false
	_panel_age = 0.0
	set_playing(false)
	_elapsed = 0.0
	_toured = 0.0
	_watched_fleet = ""
	_watched_hex = ""
	state = {}
	_invalidate_hex_owner()
	hide()


func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func set_speed(index: int) -> void:
	speed = clampi(index, 0, SPEEDS.size() - 1)
	_slider.set_value_no_signal(speed)
	_speed_label.text = "极速" if is_zero_approx(SPEEDS[speed]) else "每月 %s 秒" % str(SPEEDS[speed]).trim_suffix(".0")
	if not state.is_empty() and not is_zero_approx(SPEEDS[speed]):
		_refresh_panels()


func toggle_play() -> void:
	set_playing(not playing)


func set_playing(on: bool) -> void:
	playing = on
	_sync_play()
	if _panel_stale and not state.is_empty():
		_refresh_panels()


func _sync_play() -> void:
	_play.text = "暂停" if playing else "继续"
	_step.disabled = playing


func _process(delta: float) -> void:
	if state.is_empty():
		return
	if _task != -1 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_finish_month()
	_map_age += delta
	_panel_age += delta
	if _map_stale and (_map_age >= MAP_SECONDS or not playing):
		_map_stale = false
		_map_age = 0.0
		_map.update_view(state, "")
		_track_ship()
	if _panel_stale and (_panel_age >= MAP_SECONDS or not playing or suspended):
		_refresh_panels()
	if not playing or suspended:
		return
	_elapsed += delta
	if _tour.button_pressed:
		_toured += delta
		if _toured >= TOUR_SECONDS:
			watch_random()
	if _task == -1 and _elapsed >= SPEEDS[speed]:
		_start_month()


func _start_month() -> void:
	if _task != -1 or state.is_empty():
		return
	_elapsed = 0.0
	_task = WorkerThreadPool.add_task(_compute_month.bind(state))


func _compute_month(from: Dictionary) -> void:
	_result = TurnEngine.dispatch_action(from, {"type": "END_MONTH"})


func _finish_month() -> void:
	if not bool(_result.get("ok", false)):
		set_playing(false)
		notice_requested.emit("推演中断：%s" % str(_result.get("error", "")))
		return
	state = _result.state
	_result = {}
	_invalidate_hex_owner()
	if GameConstants.lookup(state.factions, followed).get("alive", false) != true:
		followed = str(ObserverEngine.ranking(state)[0].id)
	_map_stale = true
	var alive_count := 0
	for f: Dictionary in state.factions:
		if bool(f.get("alive", false)):
			alive_count += 1
	# 极速推演按月结每帧刷新右侧面板太重，攒到 MAP_SECONDS 或暂停/结束再刷
	if is_zero_approx(SPEEDS[speed]) and playing and not suspended:
		_panel_stale = true
	else:
		_refresh_panels()
	state_changed.emit(state)
	if playing and alive_count == 1:
		set_playing(false)
		notice_requested.emit("天下归一，只剩%s。可以继续推演，或另开一个世界。" % ObserverEngine.ranking(state)[0].name)


# 洗牌抽取：每个存续国家都看过一遍后才重新洗牌
func watch_random() -> void:
	var alive: Array = ObserverEngine.ranking(state).map(func(row): return row.id)
	_bag = _bag.filter(func(id): return id in alive and id != followed)
	if _bag.is_empty():
		_bag = alive.filter(func(id): return id != followed)
	if _bag.is_empty():
		_bag = alive
	watch(str(_bag.pop_at(_rng.randi_range(0, _bag.size() - 1))))


func watch(faction_id: String) -> void:
	_follow_ship("")
	followed = faction_id
	_bag.erase(faction_id)
	_toured = 0.0
	_map.frame_country(faction_id)
	_refresh_panels()
	focus_changed.emit()


func _set_tour(on: bool) -> void:
	_toured = 0.0
	IronTheme.style_button(_tour, "selected" if on else "ghost")
	if on:
		watch_random()


func _on_hex_selected(hex_id: String) -> void:
	if hex_id != _watched_hex: _follow_ship("")
	# 点到某国疆域就看该国，不移动镜头；归属表随 state 换月失效，点到时才重建
	if not is_same(_hex_owner_state, state):
		_rebuild_hex_owner()
	var owner_id := str(_hex_owner.get(hex_id, ""))
	if owner_id != followed and GameConstants.lookup(state.get("factions", []), owner_id).get("alive", false):
		followed = owner_id
		_bag.erase(owner_id)
		_toured = 0.0
		_refresh_panels()
		focus_changed.emit()


func watching_ship() -> bool:
	return not _watched_fleet.is_empty()


func _follow_ship(id: String) -> void:
	var changed := _watched_fleet != id
	_watched_fleet = id
	_watched_hex = ""
	if changed:
		_refresh_country()
		focus_changed.emit()
	if id.is_empty():
		if _fleet_choice.item_count > 0: _fleet_choice.select(0)
		return
	_tour.button_pressed = false
	_track_ship()


func _track_ship() -> void:
	if _watched_fleet.is_empty(): return
	var fleet := GameConstants.lookup(state.fleets, _watched_fleet)
	if fleet.is_empty(): fleet = GameConstants.lookup(state.get("seaRoutes", []), _watched_fleet)
	if fleet.get("ownerId") not in [followed, "pirates"]:
		_follow_ship("")
		return
	if fleet.hexId != _watched_hex:
		_map.frame_observed_fleet(fleet.hexId, _watched_hex.is_empty())
		_watched_hex = fleet.hexId


func _rebuild_hex_owner() -> void:
	_hex_owner.clear()
	for hex: Dictionary in state.get("hexes", []):
		var owner: Variant = hex.get("ownerId", null)
		_hex_owner[hex.get("id")] = "" if owner == null else str(owner)
	for fleet: Dictionary in state.get("fleets", []):
		if _hex_owner.get(fleet.hexId) == "": _hex_owner[fleet.hexId] = fleet.ownerId
	_hex_owner_state = state


func _invalidate_hex_owner() -> void:
	_hex_owner.clear()
	_hex_owner_state = {}


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not is_visible_in_tree() or suspended or not key.pressed or key.echo or key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return
	match key.keycode:
		KEY_SPACE: toggle_play()
		KEY_R: watch_random()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5: set_speed(key.keycode - KEY_1)
		_: return
	get_viewport().set_input_as_handled()


func _refresh_panels() -> void:
	_panel_age = 0.0
	_panel_stale = false
	_date.text = "看海 · 第四纪元 %d年%d月 · %s" % [int(state.year), int(state.month), str(WorldLore.SEASON_LABELS.get(state.season, ""))]
	_date.tooltip_text = "已推演 %d 个月，世界种子 %d" % [int(state.turn) - 1, int(state.seed)]
	_refresh_ranking()
	_refresh_country()
	_refresh_news()


# 行按国家复用，快速推演时仍能稳定点击
func _refresh_ranking() -> void:
	var ranking := ObserverEngine.ranking(state)
	var alive := {}
	for i in ranking.size():
		var entry: Dictionary = ranking[i]
		alive[entry.id] = true
		if not _rows.has(entry.id):
			_rows[entry.id] = _make_row(entry)
		var row: Dictionary = _rows[entry.id]
		_rows_box.move_child(row.button, i)
		row.land.text = str(entry.land)
		row.button.tooltip_text = "%s：疆域 %d 格，兵力 %d" % [entry.name, entry.land, entry.power]
		var watched: bool = entry.id == followed
		if row.watched != watched:
			row.watched = watched
			IronTheme.style_button(row.button, "selected" if watched else "ghost", true)
	for id in _rows.keys():
		if not alive.has(id):
			_rows[id].button.queue_free()
			_rows.erase(id)


func _make_row(entry: Dictionary) -> Dictionary:
	var button := Button.new()
	button.name = "Country_" + entry.id
	button.custom_minimum_size.y = 28
	button.focus_mode = Control.FOCUS_NONE
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	IronTheme.style_button(button, "ghost", true)
	button.pressed.connect(watch.bind(entry.id))
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 7)
	button.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(IronTheme.px(6)))
	var swatch := ColorRect.new()
	swatch.color = Color(entry.color)
	swatch.custom_minimum_size = Vector2(10, 10)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(swatch)
	var title := IronTheme.make_label(entry.name, 12, IronTheme.INK_PRIMARY)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	var land := IronTheme.make_label("", 12, IronTheme.INK_SECONDARY)
	for label: Label in [title, land]:
		label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(label)
	_rows_box.add_child(button)
	return {"button": button, "land": land, "watched": false}


# 右侧两个面板也按索引复用 Label，避免极速推演每月重建几十条自动换行节点
func _pool_label(pool: Array[Label], parent: Container, index: int) -> Label:
	if index < pool.size():
		return pool[index]
	var lbl := Label.new()
	parent.add_child(lbl)
	pool.append(lbl)
	return lbl


# 仅在实际变化时改 text / 主题覆盖，减少无谓的布局与字形缓存失效
func _prep_label(lbl: Label, text: String, base_size: int, color: Color, bold: bool, wrap: bool) -> void:
	if lbl.text != text:
		lbl.text = text
	if not lbl.has_meta("_iron_base_font_size") or int(lbl.get_meta("_iron_base_font_size")) != base_size:
		lbl.set_meta("_iron_base_font_size", base_size)
		lbl.add_theme_font_size_override("font_size", IronTheme.scaled_font_size(base_size))
	if not lbl.has_meta("_obs_color") or lbl.get_meta("_obs_color") != color:
		lbl.set_meta("_obs_color", color)
		lbl.add_theme_color_override("font_color", color)
	if not lbl.has_meta("_obs_bold") or bool(lbl.get_meta("_obs_bold")) != bold:
		lbl.set_meta("_obs_bold", bold)
		if bold:
			lbl.add_theme_font_override("font", IronTheme.get_font(true))
		else:
			lbl.remove_theme_font_override("font")
	if not lbl.has_meta("_obs_wrap") or bool(lbl.get_meta("_obs_wrap")) != wrap:
		lbl.set_meta("_obs_wrap", wrap)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF


func _set_pool_label(pool: Array[Label], parent: Container, index: int, text: String, base_size: int, color: Color, bold: bool, wrap: bool) -> Label:
	var lbl := _pool_label(pool, parent, index)
	if not lbl.visible:
		lbl.visible = true
	_prep_label(lbl, text, base_size, color, bold, wrap)
	return lbl


func _hide_pool_from(pool: Array[Label], start: int) -> void:
	for i in range(start, pool.size()):
		if pool[i].visible:
			pool[i].visible = false


func _fleet_detail(fleet: Dictionary) -> String:
	var counts := {}
	for ship: Dictionary in fleet.ships:
		counts[ship.type] = int(counts.get(ship.type, 0)) + 1
	var names: Array[String] = []
	for kind: String in counts:
		names.append(str(Navy.SHIPS[kind].name) + (" × %d" % counts[kind] if counts[kind] > 1 else ""))
	var lines: Array[String] = ["、".join(names)]
	var officer := NavalAcademy.current(state, fleet)
	if not officer.is_empty(): lines.append(NavalAcademy.describe(officer))
	var stores := Navy.supply_status(fleet)
	if not stores.is_empty(): lines.append(stores)
	return "\n".join(lines)


func _refresh_country() -> void:
	var info := ObserverEngine.country(state, followed)
	var n := 0
	var fleets: Array = state.fleets.filter(func(f): return f.ownerId == followed)
	var routes: Array = state.get("seaRoutes", []).filter(func(r): return r.ownerId == followed)
	var ships: Array = fleets + routes + state.fleets.filter(func(f): return f.ownerId == "pirates")
	_fleet_choice.visible = not ships.is_empty()
	# 只在编队改变时重建选单，推演中展开的选单不被月度刷新打断。
	var ids := ships.map(func(f): return f.id)
	if _fleet_choice.get_meta("ids", []) != ids:
		_fleet_choice.set_meta("ids", ids)
		_fleet_choice.clear()
		_fleet_choice.add_item("选择追踪舰船")
		_fleet_choice.set_item_metadata(0, "")
		for fleet: Dictionary in ships:
			var title := str(fleet.get("name", ""))
			if fleet.has("fromHexId"):
				title = "商船 · %s ↔ %s" % [GameConstants.lookup(state.hexes, fleet.fromHexId).name, GameConstants.lookup(state.hexes, fleet.toHexId).name]
			_fleet_choice.add_item(title)
			_fleet_choice.set_item_metadata(_fleet_choice.item_count - 1, fleet.id)
		_fleet_choice.select(ids.find(_watched_fleet) + 1)
	if not info.is_empty():
		var f: Dictionary = info.faction
		var title := _set_pool_label(_country_pool, _country_box, n, str(f.name), 17, Color(str(f.color)).lightened(0.25), true, false)
		n += 1
		if title.name != "WatchedCountry":
			title.name = "WatchedCountry"
		title.mouse_filter = Control.MOUSE_FILTER_PASS
		var lore := str(WorldLore.FACTION_LORE.get(followed, ""))
		if title.tooltip_text != lore:
			title.tooltip_text = lore
		_set_pool_label(_country_pool, _country_box, n, "%s · %s · 统治者 %s" % [info.tier, HexMapView._race_label(str(f.race)), str(f.get("leaderName", "不详"))], 12, IronTheme.INK_SECONDARY, false, true)
		n += 1
		_set_pool_label(_country_pool, _country_box, n, "疆域 %d　兵力 %d　国库 %d" % [info.land, int(f.powerRating), int(f.treasury)], 13, IronTheme.INK_PRIMARY, true, true)
		n += 1
		for id: String in SeaControl.embargoes(state, followed):
			_set_pool_label(_country_pool, _country_box, n, "%s被封锁，贸易减半" % GameConstants.lookup(state.hexes, id).name, 12, IronTheme.RUST_BRIGHT, true, true)
			n += 1
		for r: Dictionary in routes:
			var voyage := "%s ↔ %s · %d 金\n%s" % [GameConstants.lookup(state.hexes, r.fromHexId).name, GameConstants.lookup(state.hexes, r.toHexId).name, r.value, SeaTrade.status(state, r)]
			_set_pool_label(_country_pool, _country_box, n, voyage, 12, IronTheme.MOSS_BRIGHT, false, true)
			n += 1
		for fleet: Dictionary in fleets:
			var location := GameConstants.lookup(state.hexes, fleet.hexId)
			var landing := GameConstants.lookup(state.hexes, fleet.get("npcLanding"))
			var course := " · 目的地 " + str(landing.name) if not landing.is_empty() else (" · 返航" if fleet.has("npcHome") else "")
			if fleet.has("npcGuard"): course = " · 守卫" + str(GameConstants.lookup(state.hexes, fleet.npcGuard).name)
			if fleet.has("blockadeHexId"): course = " · 封锁" + str(GameConstants.lookup(state.hexes, fleet.blockadeHexId).name)
			elif fleet.has("npcBlockade") and not fleet.has("npcWatchUntil"): course = " · 开往" + str(GameConstants.lookup(state.hexes, fleet.npcBlockade).name) + "封锁"
			elif fleet.get("patrolling", false): course = " · 巡逻"
			elif fleet.has("escortRouteId"): course = " · 护商"
			var text := "%s · %d 艘 · %s%s\n运力 %d/%d" % [fleet.name, fleet.ships.size(), location.name, course, Navy.used(state, fleet), Navy.capacity(fleet)]
			if fleet.id == _watched_fleet: text += "\n" + _fleet_detail(fleet)
			_set_pool_label(_country_pool, _country_box, n, text, 12, IronTheme.BRONZE_BRIGHT, false, true)
			n += 1
		if not info.intent.is_empty():
			_set_pool_label(_country_pool, _country_box, n, "当前方略：%s" % info.intent, 12, IronTheme.INK_BODY, false, true)
			n += 1
		for war in info.wars:
			_set_pool_label(_country_pool, _country_box, n, str(war), 12, IronTheme.RUST_BRIGHT, false, true)
			n += 1
		if not info.allies.is_empty():
			_set_pool_label(_country_pool, _country_box, n, "盟友：%s" % "、".join(info.allies), 12, IronTheme.MOSS_BRIGHT, false, true)
			n += 1
	_hide_pool_from(_country_pool, n)


func _refresh_news() -> void:
	var lines: Array = []
	var left := NEWS_LINES
	for entry: Dictionary in state.chronicles:
		var news: Array = entry.ledger.get("worldChanges", [])
		if news.is_empty():
			continue
		var fresh := int(entry.turn) == int(state.turn) - 1
		lines.append(["%d年%d月" % [int(entry.year), int(entry.month)], 11, IronTheme.INK_MUTED, false, false])
		for text in news:
			lines.append([str(text), 12, IronTheme.INK_PRIMARY if fresh else IronTheme.INK_SECONDARY, false, true])
			left -= 1
		if left <= 0:
			break
	if lines.is_empty():
		lines.append(["各国正在整军开拓，尚无大事。", 12, IronTheme.INK_SECONDARY, false, true])
	# 摘要、顺序与颜色状态全一致时跳过节点更新
	if lines == _news_lines:
		return
	_news_lines = lines
	for i in lines.size():
		var line: Array = lines[i]
		_set_pool_label(_news_pool, _news_box, i, str(line[0]), int(line[1]), line[2], bool(line[3]), bool(line[4]))
	_hide_pool_from(_news_pool, lines.size())
