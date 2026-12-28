extends Control

# ============================================================================
# 《黑铁领主》V0.3.1 主场景根控制器（挂载于 res://scenes/main.tscn）
# - 协调 TitleScreen、战略指挥台（TopBar + 左导航 + 5 工作区 + ChroniclePanel）
# - 协调 GameModals、SaveManager、AiChronicler 与 Toast 消息流
# ============================================================================

const MOD_SCRIPT := "res://scripts/services/mod_manager.gd"
var _mods: RefCounted
var _active_mod_summary: Dictionary = {}
var _save_manager: SaveManager
var _ai_chronicler: AiChronicler
var _user_settings: UserSettings
var _ui_scaler: UiScaler
var _settings_data: Dictionary = {}
var _audio_manager: AudioManager

var _game_state: Variant = null
var _last_config: Dictionary = {}
var _active_tab: String = "map"
var _selected_hex_id: String = ""
var _selected_district_id: String = ""
var _polishing_ids: Dictionary = {}

var _title_screen: TitleScreen
var _observer_desk: ObserverDesk
var _desk_root: VBoxContainer
var _desk_body: HBoxContainer
var _desk_center: MarginContainer
var _map_hud_active := false
var _map_insets_pending := false
var _display_density_pending := false
var _hud_original_panels: Dictionary = {}
var _hud_glass_panels: Dictionary = {}
var _top_bar: TopBar
var _nav_rail: PanelContainer
var _nav_buttons_box: VBoxContainer
var _nav_summary_box: VBoxContainer
var _nav_advice_box: VBoxContainer
var _nav_advice_divider: HSeparator
var _nav_summary_divider: HSeparator
var _hex_map_view: HexMapView
var _territory_panel: TerritoryPanel
var _tech_panel: TechPanel
var _exchange_panel: ExchangePanel
var _military_panel: MilitaryPanel
var _empire_panel: EmpirePanel
var _right_rail: TabContainer
var _right_stack: VBoxContainer
var _right_header: PanelContainer
var _right_reports: VBoxContainer
var _right_reports_empty: Label
var _right_details: VBoxContainer
var _right_armies: VBoxContainer
const RIGHT_TAB_DETAILS := 0
const RIGHT_TAB_ARMIES := 1
const RIGHT_TAB_REPORTS := 2
var _right_map_tab := RIGHT_TAB_DETAILS
var _switching_right_tab := false
var _sidebar_prefs: Dictionary = {}
var _intel_panel: IntelligencePanel
var _chronicle_panel: ChroniclePanel
var _modals: GameModals
var _tutorial_guide: TutorialGuide
var _last_month_change := {}
var _first_report_due := false
var _practice_key := "school"
var _revealed_tab := -1
var _right_was_closed := false
var _nav_buttons_by_id: Dictionary = {}
var _toast_stack: VBoxContainer
const TOAST_WIDTH: float = 460.0
const TOAST_MAX: int = 3
var _skip_end_month_info_reminders: bool = false


func _ready() -> void:
	_user_settings = UserSettings.new()
	_settings_data = _user_settings.load_settings()
	_sidebar_prefs = UserSettings.sanitize_sidebars(_settings_data.get("sidebars"))
	IronTheme.set_font_size_preset(str(_settings_data.get("fontSize", "normal")))
	UserSettings.apply_display_settings(get_window(), _settings_data)
	IronTheme.ui_scale = UserSettings.apply_display_scale(get_window(), _settings_data)
	_ui_scaler = UiScaler.new()
	_ui_scaler.attach(self)
	get_window().size_changed.connect(_queue_display_density)
	if OS.get_name() == "macOS" and DisplayServer.get_name() != "headless":
		get_window().dpi_changed.connect(_queue_display_density)
		# Godot 4.7 在 Mac 上跨屏拖窗不一定改变窗口尺寸或发送 DPI 信号。
		# 自动档低频核对当前屏幕，仅在实际倍率变化时重排。
		var monitor := Timer.new()
		monitor.wait_time = 0.5
		monitor.timeout.connect(func() -> void:
			if _settings_data.get("autoUiScale", true):
				_queue_display_density()
		)
		add_child(monitor)
		monitor.start()

	_audio_manager = AudioManager.new()
	add_child(_audio_manager)
	_audio_manager.apply_settings(_settings_data)

	_save_manager = SaveManager.new()
	_ai_chronicler = AiChronicler.new()
	add_child(_ai_chronicler)
	_ai_chronicler.chronicle_polished.connect(_on_ai_chronicle_polished)
	_ai_chronicler.connection_tested.connect(_on_ai_connection_tested)

	_apply_active_mod_overrides()
	_build_root_layout()
	_ui_scaler.excluded = _title_screen.native_subtrees()
	_ui_scaler.refresh()
	_apply_sidebar_content()
	_apply_responsive_layout()
	_modals.set_mod_apply_summary(_active_mod_summary)
	_refresh_saves()
	_sync_screen_visibility()


func _build_root_layout() -> void:
	# 背景底板
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_DESK, IronTheme.BORDER_SUBTLE, 0, 0, 0, 0))
	add_child(bg)

	# 1. 标题页
	_title_screen = TitleScreen.new()
	_title_screen.start_game_requested.connect(_on_start_game)
	_title_screen.load_save_requested.connect(_on_load_from_slot, CONNECT_DEFERRED)
	_title_screen.delete_save_requested.connect(_on_delete_slot, CONNECT_DEFERRED)
	_title_screen.open_ai_settings_requested.connect(func() -> void: _open_settings("ai"))
	_title_screen.open_mods_requested.connect(func():
		_apply_active_mod_overrides()
		_modals.show_mods(_get_mod_manager)
	)
	add_child(_title_screen)

	# 2. 战略指挥台
	_desk_root = VBoxContainer.new()
	_desk_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_desk_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desk_root.add_theme_constant_override("separation", 0)
	add_child(_desk_root)

	_top_bar = TopBar.new()
	_top_bar.end_month_requested.connect(_on_end_month_requested)
	_top_bar.open_menu_requested.connect(_open_system_menu)
	_top_bar.tutorial_requested.connect(_on_toggle_tutorial)
	_top_bar.council_requested.connect(func(page: String, key: String) -> void:
		_open_council(page, _current_topic() if page == "manual" and key.is_empty() else key)
	)
	_top_bar.overview_requested.connect(func(tab: String) -> void:
		_follow_guidance({"tab":tab, "focus":{"territory":"finance", "military":"legions"}.get(tab, "")})
	)
	_top_bar.toggle_left_rail_requested.connect(_on_toggle_left_rail)
	_top_bar.toggle_right_rail_requested.connect(_on_toggle_right_rail)
	_desk_root.add_child(_top_bar)

	_desk_body = HBoxContainer.new()
	var desk_body := _desk_body
	desk_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desk_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desk_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desk_body.add_theme_constant_override("separation", 0)
	_desk_root.add_child(desk_body)

	# 左侧导航与简报栏
	_nav_rail = PanelContainer.new()
	_nav_rail.custom_minimum_size = Vector2(182, 0)
	_nav_rail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_nav_rail.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER, 0, 0, 8, 10))
	_left_slide_slot = _sidebar_slot(_nav_rail, true)
	desk_body.add_child(_left_slide_slot)

	var nav_scroll := ScrollContainer.new()
	nav_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	nav_scroll.follow_focus = true
	_nav_rail.add_child(nav_scroll)
	var nav_v := VBoxContainer.new()
	nav_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nav_v.add_theme_constant_override("separation", 7)
	nav_scroll.add_child(nav_v)
	nav_v.add_child(_make_sidebar_controls(true))

	_nav_buttons_box = VBoxContainer.new()
	_nav_buttons_box.add_theme_constant_override("separation", 5)
	nav_v.add_child(_nav_buttons_box)

	_nav_summary_divider = HSeparator.new()
	nav_v.add_child(_nav_summary_divider)

	_nav_summary_box = VBoxContainer.new()
	_nav_summary_box.add_theme_constant_override("separation", 5)
	nav_v.add_child(_nav_summary_box)

	_nav_advice_divider = HSeparator.new()
	nav_v.add_child(_nav_advice_divider)

	# 本月建议：把推进下月前的提醒常驻出来，告诉玩家下一步点哪里
	_nav_advice_box = VBoxContainer.new()
	_nav_advice_box.add_theme_constant_override("separation", 6)
	nav_v.add_child(_nav_advice_box)

	# 中央主工作区
	_desk_center = MarginContainer.new()
	var center_margin := _desk_center
	center_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_margin.add_theme_constant_override("margin_left", 10)
	center_margin.add_theme_constant_override("margin_right", 10)
	center_margin.add_theme_constant_override("margin_top", 8)
	center_margin.add_theme_constant_override("margin_bottom", 8)
	desk_body.add_child(center_margin)

	_hex_map_view = HexMapView.new()
	_hex_map_view.hex_selected.connect(_on_map_hex_selected)
	_hex_map_view.country_inspect_requested.connect(_on_country_inspect_requested)
	_hex_map_view.action_requested.connect(_dispatch_player_action)
	_hex_map_view.notice_requested.connect(func(message: String) -> void: _push_toast("info", message))
	_hex_map_view.jump_to_district.connect(func(did: String) -> void:
		_selected_district_id = did
		_territory_panel.open_section("build")
		_set_active_tab("territory")
	)
	_hex_map_view.jump_to_military.connect(func() -> void: _set_active_tab("military"))
	if _hex_map_view.has_method("set_hud_insets"):
		# 地图与指挥台平级；鼠标经过 HUD 的空白容器时仍能操作底层地图。
		_hex_map_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_hex_map_view)
		move_child(_hex_map_view, _desk_root.get_index())
		_hex_map_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_hex_map_view.hide()
	else:
		center_margin.add_child(_hex_map_view)

	_hex_map_view.call("set_map_shortcuts", _settings_data.get("mapShortcuts", {}))

	_territory_panel = TerritoryPanel.new()
	_territory_panel.action_requested.connect(_dispatch_player_action)
	_territory_panel.district_selected.connect(func(did: String) -> void: _selected_district_id = did)
	_territory_panel.jump_to_map.connect(func() -> void: _set_active_tab("map"))
	_territory_panel.jump_to_empire.connect(func() -> void: _set_active_tab("empire"))
	_territory_panel.tech_requested.connect(_open_tech)
	center_margin.add_child(_territory_panel)

	_tech_panel = TechPanel.new()
	_tech_panel.action_requested.connect(_dispatch_player_action)
	_tech_panel.institute_requested.connect(_open_institute)
	center_margin.add_child(_tech_panel)

	_exchange_panel = ExchangePanel.new()
	_hex_map_view.open_market.connect(func(partner: String):
		_exchange_panel.open_market(partner)
		_set_active_tab("exchange"))
	_exchange_panel.trade_block_requested.connect(func(hid: String, reason: String) -> void:
		_set_active_tab("map")
		_hex_map_view.focus_trade_block(hid, reason)
	)
	_exchange_panel.action_requested.connect(_dispatch_player_action)
	_exchange_panel.jump_to_territory.connect(func() -> void: _set_active_tab("territory"))
	center_margin.add_child(_exchange_panel)

	_military_panel = MilitaryPanel.new()
	_military_panel.action_requested.connect(_dispatch_player_action)
	_military_panel.locate_hex_requested.connect(func(hid: String) -> void:
		_set_active_tab("map")
		_hex_map_view.locate_hex(hid)
	)
	_military_panel.locate_fleet_requested.connect(func(fid: String) -> void:
		_set_active_tab("map")
		_hex_map_view.focus_fleet(fid)
	)
	_military_panel.locate_sea_route_requested.connect(func(rid: String) -> void:
		_set_active_tab("map")
		_hex_map_view.focus_sea_route(rid)
	)
	_military_panel.character_interact_requested.connect(func(cid: String) -> void:
		if _game_state != null:
			_modals.show_character(cid, _game_state as Dictionary)
	)
	_military_panel.tech_requested.connect(_open_tech)
	center_margin.add_child(_military_panel)

	_empire_panel = EmpirePanel.new()
	_empire_panel.action_requested.connect(_dispatch_player_action)
	_empire_panel.claim_location_requested.connect(_on_claim_location_requested)
	center_margin.add_child(_empire_panel)

	# 地块、军团编队和情报使用同一个右栏。
	_right_stack = VBoxContainer.new()
	_right_stack.custom_minimum_size = Vector2(308, 0)
	_right_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_stack.add_theme_constant_override("separation", 5)
	_right_slide_slot = _sidebar_slot(_right_stack, false)
	desk_body.add_child(_right_slide_slot)
	_left_edge_button = _make_edge_button(true)
	_right_edge_button = _make_edge_button(false)
	_right_header = PanelContainer.new()
	_right_header.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER, 5, 0, 7, 5))
	_right_header.add_child(_make_sidebar_controls(false))
	_right_stack.add_child(_right_header)
	_right_rail = TabContainer.new()
	_right_rail.mouse_filter = Control.MOUSE_FILTER_STOP
	_right_rail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_rail.add_theme_stylebox_override("panel", IronTheme.make_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 4, 0, 0, 0))
	_right_rail.add_theme_stylebox_override("tabbar_background", IronTheme.make_box(Color(IronTheme.BG_PANEL, 0.86), Color.TRANSPARENT, 5, 0, 4, 3))
	_right_rail.add_theme_stylebox_override("tab_selected", _tab_box(IronTheme.BRONZE_SUBTLE, IronTheme.BRONZE_BRIGHT))
	_right_rail.add_theme_stylebox_override("tab_unselected", _tab_box(Color.TRANSPARENT, Color.TRANSPARENT))
	_right_stack.add_child(_right_rail)
	_right_details = VBoxContainer.new()
	_right_details.name = "地块详情"
	_right_details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_rail.add_child(_right_details)
	_hex_map_view.attach_details_to(_right_details)
	_right_armies = VBoxContainer.new()
	_right_armies.name = "军团编队"
	_right_armies.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_rail.add_child(_right_armies)
	_hex_map_view.call("attach_legions_to", _right_armies)
	_right_reports = VBoxContainer.new()
	_right_reports.name = "军情与编年"
	_right_reports.add_theme_constant_override("separation", 8)
	_right_rail.add_child(_right_reports)
	_right_rail.tab_changed.connect(_on_right_tab_changed)

	_intel_panel = IntelligencePanel.new()
	_intel_panel.locate_requested.connect(_on_intel_locate)
	_intel_panel.view_report_requested.connect(func(report: Dictionary) -> void:
		_modals.show_battle_report(report)
	)
	_right_reports.add_child(_intel_panel)

	_chronicle_panel = ChroniclePanel.new()
	_chronicle_panel.report_requested.connect(func() -> void: _open_council("report"))
	_chronicle_panel.visibility_changed.connect(_sync_music, CONNECT_DEFERRED)
	_chronicle_panel.polish_entry_requested.connect(_on_manual_polish_entry)
	_right_reports.add_child(_chronicle_panel)
	_right_reports_empty = IronTheme.make_label("军情与编年史已隐藏，可用右栏「设置」恢复。", 12, IronTheme.INK_SECONDARY, false, true)
	_right_reports.add_child(_right_reports_empty)

	_top_bar.resized.connect(_queue_map_hud_insets)
	_top_bar.resized.connect(_position_sidebar_edges)
	_nav_rail.resized.connect(_queue_map_hud_insets)
	_nav_rail.visibility_changed.connect(_queue_map_hud_insets)
	_right_stack.resized.connect(_queue_map_hud_insets)
	_right_stack.visibility_changed.connect(_queue_map_hud_insets)

	_observer_desk = ObserverDesk.new()
	_observer_desk.state_changed.connect(_on_observer_month)
	_observer_desk.focus_changed.connect(_sync_music)
	_observer_desk.menu_requested.connect(_open_system_menu)
	_observer_desk.notice_requested.connect(func(message: String) -> void: _push_toast("info", message))
	add_child(_observer_desk)
	_observer_desk.set_map_shortcuts(_settings_data.get("mapShortcuts", {}))

	# 3. 新手教程引导浮层（位于指挥台之上、弹窗之下）
	_tutorial_guide = TutorialGuide.new()
	_tutorial_guide.set_target_provider(_resolve_tutorial_target)
	_tutorial_guide.navigate_requested.connect(_follow_guidance)
	_tutorial_guide.tutorial_completed.connect(func() -> void:
		_push_toast("success", "新手教程引导已完成，祝领主武运昌隆！")
	)
	_tutorial_guide.tutorial_dismissed.connect(func() -> void:
		_push_toast("info", "已退出引导。点击顶部「引导」可继续，点章节名可换课。")
	)
	_tutorial_guide.guide_state_changed.connect(func(is_open: bool) -> void:
		_top_bar.set_tutorial_active(is_open)
	)
	add_child(_tutorial_guide)

	# 4. 弹窗浮层
	_modals = GameModals.new()
	_audio_manager.music_changed.connect(_modals.set_now_playing)
	_modals.event_choice_selected.connect(func(cid: String) -> void:
		_dispatch_player_action({ "type": "RESOLVE_EVENT", "choiceId": cid })
	)
	_modals.save_to_slot_requested.connect(_on_save_to_slot, CONNECT_DEFERRED)
	_modals.delete_slot_requested.connect(_on_delete_slot, CONNECT_DEFERRED)
	_modals.load_slot_requested.connect(_on_load_from_slot, CONNECT_DEFERRED)
	_modals.return_to_title_requested.connect(_on_return_to_title)
	_modals.return_to_title_confirmed.connect(func(save_first: bool) -> void: _on_leave_confirmed(save_first, "title"))
	_modals.quit_confirmed.connect(func(save_first: bool) -> void: _on_leave_confirmed(save_first, "quit"))
	_modals.start_fresh_campaign_requested.connect(_on_start_fresh_campaign)
	_modals.ai_config_saved.connect(_on_ai_config_saved)
	_modals.ai_key_cleared.connect(_on_ai_key_cleared)
	_modals.ai_connection_test_requested.connect(func(cfg: Dictionary) -> void: _ai_chronicler.test_connection(cfg))
	_modals.user_settings_previewed.connect(func(cfg: Dictionary) -> void:
		if _audio_manager != null:
			_audio_manager.apply_settings(cfg)
	)
	_modals.user_settings_saved.connect(_on_user_settings_saved)
	_modals.sfx_test_requested.connect(func() -> void:
		if _audio_manager != null:
			_audio_manager.play_sfx("recruit")
	)
	_modals.end_month_confirmed.connect(func(skip_info: bool) -> void:
		_skip_end_month_info_reminders = skip_info
		_dispatch_player_action({ "type": "END_MONTH" })
	)
	_modals.end_month_jump_requested.connect(_follow_guidance)
	_modals.mods_changed.connect(_on_mods_changed)
	_modals.character_action_requested.connect(_dispatch_player_action)
	_modals.visibility_changed.connect(func():
		var behavior := Control.FOCUS_BEHAVIOR_DISABLED if _modals.visible else Control.FOCUS_BEHAVIOR_INHERITED
		_title_screen.focus_behavior_recursive = behavior
		_desk_root.focus_behavior_recursive = behavior
		_hex_map_view.focus_behavior_recursive = behavior
		_observer_desk.focus_behavior_recursive = behavior
		_observer_desk.suspended = _modals.visible
		if _toast_stack != null:
			_toast_stack.visible = not _modals.is_council_open()
		if _tutorial_guide != null:
			_tutorial_guide.set_suppressed(_modals.visible)
	)
	add_child(_modals)

	# 4. 底部居中 Toast 提示容器：落在中央工作区下沿，不遮挡右栏编年史
	_toast_stack = VBoxContainer.new()
	_toast_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_stack.add_theme_constant_override("separation", 4)
	_toast_stack.anchor_left = 0.5
	_toast_stack.anchor_right = 0.5
	_toast_stack.anchor_top = 1.0
	_toast_stack.anchor_bottom = 1.0
	_toast_stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toast_stack.alignment = BoxContainer.ALIGNMENT_END
	add_child(_toast_stack)
	_tutorial_guide.overlay_changed.connect(_position_toasts)
	_toast_stack.minimum_size_changed.connect(_position_toasts)
	resized.connect(_position_toasts)


# 选中的页签只在下沿留一道铜线。
func _tab_box(fill: Color, line: Color) -> StyleBoxFlat:
	var box := IronTheme.make_box(fill, line, 0, 0, 7, 6)
	box.border_width_bottom = 2
	return box


func _position_toasts() -> void:
	# 教程卡片可拖动，通知在遮住按钮时才移到顶部工具条下方。
	var height := _toast_stack.get_combined_minimum_size().y
	var width := IronTheme.px(TOAST_WIDTH)
	var margin := IronTheme.px(16.0)
	_toast_stack.offset_left = -width * 0.5
	_toast_stack.offset_right = width * 0.5
	var bottom := Rect2((size.x - width) * 0.5, size.y - height - margin, width, height)
	var above := bottom.intersects(_tutorial_guide.overlay_rect())
	# 科技详情与操作固定在底部，短暂通知放在顶部资源栏区域。
	var in_research := _active_tab == "research" and _game_state != null
	above = above or in_research
	var anchor := 0.0 if above else 1.0
	var edge := _top_bar.get_global_rect().end.y + IronTheme.px(10.0) if above else -margin
	if in_research: edge = IronTheme.px(8.0)
	_toast_stack.anchor_top = anchor
	_toast_stack.anchor_bottom = anchor
	_toast_stack.grow_vertical = Control.GROW_DIRECTION_END if above else Control.GROW_DIRECTION_BEGIN
	_toast_stack.offset_top = edge
	_toast_stack.offset_bottom = edge


func _push_toast(kind: String, message: String) -> void:
	if _toast_stack == null or message.strip_edges().is_empty():
		return
	# 同一条提示连发时只保留一张，最多同时显示 3 张
	for c in _toast_stack.get_children():
		if c.has_meta("msg") and str(c.get_meta("msg")) == message:
			_toast_stack.remove_child(c)
			c.queue_free()
	while _toast_stack.get_child_count() >= TOAST_MAX:
		var oldest := _toast_stack.get_child(0)
		_toast_stack.remove_child(oldest)
		oldest.queue_free()

	var bg := IronTheme.BG_ELEVATED
	var bd := IronTheme.BRONZE_BORDER
	var fg := IronTheme.INK_PRIMARY
	if kind == "error":
		bg = Color(0.24, 0.11, 0.10, 0.96)
		bd = IronTheme.RUST_BRIGHT
		fg = IronTheme.RUST_BRIGHT
	elif kind == "success":
		bg = Color(0.11, 0.21, 0.13, 0.96)
		bd = IronTheme.MOSS_BRIGHT
		fg = IronTheme.MOSS_BRIGHT

	var card := PanelContainer.new()
	card.set_meta("msg", message)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", IronTheme.make_box(bg, bd, 5, 1, 12, 7))
	var lbl := IronTheme.make_label(message, 12, fg, false, true)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(lbl)
	_toast_stack.add_child(card)

	var hold := 3.6 if kind != "error" else 5.0
	var tw := card.create_tween()
	tw.tween_interval(hold)
	tw.tween_property(card, "modulate:a", 0.0, 0.4)
	tw.tween_callback(card.queue_free)


func _refresh_saves() -> void:
	var saves := _save_manager.list_save_slots()
	if _game_state == null:
		_title_screen.set_tutorial_default(saves.is_empty())
		_title_screen.set_saves(saves)
	if _modals.visible:
		_modals.refresh_saves(saves)


func _autosave() -> bool:
	# 自动档案只属于战役，看海不得覆盖
	if _is_observing():
		return true
	var result := _save_manager.save_game("autosave", _game_state)
	if not result.ok:
		_push_toast("error", "自动存档写入失败：%s" % result.error)
		return false
	_tutorial_guide.checkpoint("autosave", result.savedAt)
	return true


func _is_observing() -> bool:
	return _game_state is Dictionary and ObserverEngine.active(_game_state)


func _enter_observer() -> void:
	_title_screen.hide()
	_desk_root.hide()
	_set_map_hud_visible(false)
	_observer_desk.open(_game_state)
	_audio_manager.set_season(str(_game_state.season))
	_sync_music("", true)


func _on_observer_month(state: Dictionary) -> void:
	_game_state = state
	_audio_manager.set_season(str(state.season))
	_sync_music()


func _sync_music(cue := "", reset := false) -> void:
	if _game_state == null:
		_audio_manager.set_music_context("title")
		return
	var observing := _is_observing()
	var faction_id := _observer_desk.followed if observing else "player"
	var at_sea := _observer_desk.watching_ship() if observing else _active_tab == "map" and _hex_map_view.is_sea_selected()
	var reading := not observing and _active_tab == "map" and _chronicle_panel.is_visible_in_tree()
	var context := DynamicScore.context_for(_game_state, faction_id, at_sea, reading)
	_audio_manager.set_music_context(context, cue, reset)


func _sync_screen_visibility() -> void:
	if _is_observing():
		_enter_observer()
		return
	_observer_desk.close()
	var in_game := _game_state != null
	_title_screen.visible = not in_game
	_desk_root.visible = in_game
	if not in_game:
		_set_map_hud_visible(false)
	if in_game:
		_refresh_desk(true)
		_audio_manager.set_season(str(_game_state.season))
	else:
		_audio_manager.set_season("")
	_sync_music("", true)


func _set_active_tab(tab: String) -> void:
	if _revealed_tab >= 0 and tab != _active_tab:
		_restore_sidebar()
	_active_tab = tab
	_refresh_desk(false)
	_sync_music()


func _open_tech(tech_id: String) -> void:
	_set_active_tab("research")
	_tech_panel.focus_tech(tech_id)


func _open_institute() -> void:
	var district := TechEngine.capital_district(_game_state)
	if district.is_empty(): return
	var institute := GameConstants.lookup(district.buildings, "institute", "type")
	if institute.is_empty():
		_follow_guidance({"tab":"territory", "districtId":district.id, "focus":"build", "kind":"institute"})
	else:
		_follow_guidance({"tab":"territory", "districtId":district.id})
		_territory_panel.focus_facility(institute.id)


func _refresh_desk(force_map_fit: bool, suggestions: Variant = null) -> void:
	if _game_state == null or _is_observing():
		return
	var st: Dictionary = _game_state
	var ai_enabled := bool(_ai_chronicler.config.get("enabled", false))

	var advice: Array = suggestions if suggestions is Array else MonthBrief.advice(st)
	_top_bar.update_view(st, ai_enabled, advice)
	_rebuild_nav_rail(st, advice)

	_set_map_hud_visible(_active_tab == "map")
	_territory_panel.visible = _active_tab == "territory"
	if _tech_panel.visible != (_active_tab == "research"):
		_tech_panel.visible = _active_tab == "research"
		_apply_responsive_layout()
		_position_toasts()
	_exchange_panel.visible = _active_tab == "exchange"
	_military_panel.visible = _active_tab == "military"
	_empire_panel.visible = _active_tab == "empire"

	match _active_tab:
		"map":
			_hex_map_view.update_view(st, _selected_hex_id, force_map_fit)
		"territory":
			_territory_panel.update_view(st, _selected_district_id)
		"research":
			_tech_panel.update_view(st)
		"exchange":
			_exchange_panel.update_view(st)
		"military":
			_military_panel.update_view(st)
		"empire":
			_empire_panel.update_view(st)

	_intel_panel.refresh(st)
	_chronicle_panel.update_view(st, ai_enabled, _polishing_ids)

	# 同步事件与终局弹窗
	var ending_var: Variant = st.get("ending", null)
	var pending_ev: Variant = st.get("pendingEvent", null)
	if typeof(ending_var) == TYPE_DICTIONARY:
		_modals.hide_event()
		_modals.show_ending(st)
	elif typeof(pending_ev) == TYPE_DICTIONARY:
		_modals.hide_ending()
		_modals.show_event(pending_ev as Dictionary, st)
	else:
		_modals.hide_event()
		_modals.hide_ending()

	if _modals.is_character_open():
		_modals.refresh_character(st)

	if _tutorial_guide != null:
		_tutorial_guide.sync_state(st)


func _set_map_hud_visible(show_map: bool) -> void:
	if _hex_map_view == null:
		return
	_hex_map_view.visible = show_map
	_sync_right_tabs(show_map)
	var floating := show_map and _hex_map_view.get_parent() == self
	if _map_hud_active != floating:
		_map_hud_active = floating
		_layout_desk_edges()
		var gap := 7 if floating else 0
		_desk_root.add_theme_constant_override("separation", gap)
		_desk_body.add_theme_constant_override("separation", gap)
		_style_map_hud_panel(_top_bar, 0.76)
		_style_map_hud_panel(_nav_rail, 0.74)
		_style_map_hud_panel(_right_header, 0.76)
		_style_map_hud_panel(_intel_panel, 0.80)
		_style_map_hud_panel(_chronicle_panel, 0.80)
	_position_sidebar_edges()
	if floating:
		_queue_map_hud_insets()


func _layout_desk_edges() -> void:
	var gap := IronTheme.px(7.0) if _map_hud_active else 0.0
	_desk_root.offset_left = gap
	_desk_root.offset_top = gap
	_desk_root.offset_right = -gap
	_desk_root.offset_bottom = -gap


func _on_map_hex_selected(hid: String) -> void:
	_selected_hex_id = hid
	# 在编队时定位军团或选图格不抢走编队页，方便连续调度。
	if _active_tab == "map" and (_right_map_tab != RIGHT_TAB_ARMIES or _hex_map_view.is_colony_selected() or _hex_map_view.is_navy_selected()) and not hid.is_empty() and not _right_rail.is_tab_hidden(RIGHT_TAB_DETAILS):
		_right_rail.current_tab = RIGHT_TAB_DETAILS
	_sync_music()


func _on_country_inspect_requested(faction_id: String) -> void:
	if _game_state == null or faction_id.is_empty():
		return
	_set_active_tab("empire")
	_empire_panel.open_country(faction_id)


func _on_claim_location_requested(hex_id: String) -> void:
	if _game_state == null or hex_id.is_empty():
		return
	var state: Dictionary = _game_state
	var hex := GameConstants.lookup(state.get("hexes", []), hex_id)
	if hex.is_empty() or HexMapEngine.get_hex_visibility(hex, HexMapEngine.compute_player_vision(state)) == "unexplored":
		return
	_set_active_tab("map")
	_hex_map_view.locate_hex(hex_id)


func _on_right_tab_changed(tab: int) -> void:
	if not _switching_right_tab and _active_tab == "map":
		if _revealed_tab >= 0: _revealed_tab = tab
		else: _right_map_tab = tab


func _sync_right_tabs(show_map: bool) -> void:
	if _right_rail == null:
		return
	_switching_right_tab = true
	var details_available := show_map and (_revealed_tab == RIGHT_TAB_DETAILS or bool(_sidebar_prefs.get("rightDetails", true)))
	var armies_available := show_map and bool(_sidebar_prefs.get("rightArmies", true))
	var selected := _right_map_tab if show_map else RIGHT_TAB_REPORTS
	if show_map and _revealed_tab >= 0: selected = _revealed_tab
	if (selected == RIGHT_TAB_DETAILS and not details_available) or (selected == RIGHT_TAB_ARMIES and not armies_available):
		selected = RIGHT_TAB_DETAILS if details_available else (RIGHT_TAB_ARMIES if armies_available else RIGHT_TAB_REPORTS)
	_right_rail.set_tab_hidden(RIGHT_TAB_DETAILS, not details_available)
	_right_rail.set_tab_hidden(RIGHT_TAB_ARMIES, not armies_available)
	_right_rail.tabs_visible = details_available or armies_available
	_right_rail.current_tab = selected
	if show_map and _revealed_tab < 0:
		_right_map_tab = selected
	_switching_right_tab = false


func _style_map_hud_panel(panel: PanelContainer, opacity: float) -> void:
	if not _hud_original_panels.has(panel):
		var original := UiScaler.base_stylebox(panel, &"panel") as StyleBoxFlat
		if original == null:
			return
		_hud_original_panels[panel] = original
		var glass := original.duplicate() as StyleBoxFlat
		glass.bg_color = Color(original.bg_color, opacity)
		glass.border_color = Color(IronTheme.BORDER_STRONG, 0.70)
		glass.set_corner_radius_all(5)
		glass.shadow_color = Color(0.0, 0.0, 0.0, 0.40)
		glass.shadow_size = 5
		glass.shadow_offset = Vector2(0.0, 3.0)
		_hud_glass_panels[panel] = glass
	var selected: StyleBox = _hud_glass_panels[panel] if _map_hud_active else _hud_original_panels[panel]
	panel.add_theme_stylebox_override("panel", selected)


func _queue_map_hud_insets() -> void:
	if not _map_hud_active or _map_insets_pending:
		return
	_map_insets_pending = true
	_sync_map_hud_insets.call_deferred()


func _sync_map_hud_insets() -> void:
	_map_insets_pending = false
	if not _map_hud_active or not _hex_map_view.is_visible_in_tree():
		return
	var map_rect := _hex_map_view.get_global_rect()
	if map_rect.size.x <= 0.0 or map_rect.size.y <= 0.0:
		return
	var gutter := IronTheme.px(7.0)
	var left := gutter
	if _left_slide_slot.is_visible_in_tree():
		left = maxf(gutter, _left_slide_slot.get_global_rect().end.x - map_rect.position.x + gutter)
	var top := maxf(gutter, _top_bar.get_global_rect().end.y - map_rect.position.y + gutter)
	var right := gutter
	if _right_slide_slot.is_visible_in_tree():
		right = maxf(gutter, map_rect.end.x - _right_slide_slot.get_global_rect().position.x + gutter)
	# 这些是控件与镜头的安全区，不是画布裁边。
	_hex_map_view.call("set_hud_insets", left, top, right, gutter)


func _rebuild_nav_rail(st: Dictionary, advice: Array) -> void:
	IronTheme.clear_children(_nav_buttons_box)
	IronTheme.clear_children(_nav_summary_box)
	_nav_buttons_by_id.clear()
	var owned_hexes := 0
	for h_var in st.get("hexes", []):
		if str((h_var as Dictionary).get("ownerId", "")) == "player":
			owned_hexes += 1

	var total_army := 0
	for l_var in st.get("legions", []):
		var l: Dictionary = l_var
		if str(l.get("ownerId", "")) == "player":
			total_army += int(l.get("size", 0))

	var districts_cnt := (st.get("districts", []) as Array).size()
	var food_shortage := str(st.get("race", "")) != "undead" and bool((st.get("previewLedger", {}) as Dictionary).get("foodShortage", false))
	var stage_key := str(st.get("stage", "manor_lord"))
	var empire: Dictionary = st.get("empire", {})
	var empire_est := bool(empire.get("established", false))
	var adv_info: Dictionary = TurnEngine.can_advance_stage(st)
	var stage_ready := stage_key != "emperor" and bool(adv_info.get("ready", adv_info.get("ok", false)))
	var stage_badge := str((WorldLore.STAGE_LORE.get(stage_key, {}) as Dictionary).get("badge", ""))

	var nav_items: Array = [
		{ "id": "map", "label": "六边形地图", "tail": "%d格" % owned_hexes },
		{ "id": "territory", "label": "领地与建设", "tail": "缺粮!" if food_shortage else ("%d区" % districts_cnt) },
		{ "id": "research", "label": "科技与研究", "tail": _research_nav_tail(st) },
		{ "id": "exchange", "label": "黑铁交易所", "tail": _exchange_nav_tail(st) },
		{ "id": "military", "label": "军团与人物", "tail": "%d人" % total_army },
		{ "id": "empire", "label": "外交与帝国", "tail": "可晋升" if stage_ready else ("帝国" if empire_est else stage_badge) },
	]
	for item in nav_items:
		var nid := str(item["id"])
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = str(item["label"])
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.tooltip_text = "%s：%s" % [item["label"], item["tail"]]
		var tail := IronTheme.make_label(str(item["tail"]), 11, IronTheme.BRONZE_BRIGHT if _active_tab == nid else IronTheme.INK_MUTED)
		tail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tail.offset_right = -IronTheme.px(10)
		tail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(tail)
		# 导航栏太窄时省去尾标，免得压住名称
		var fit_tail := func() -> void: tail.visible = btn.size.x >= btn.get_theme_font("font").get_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, btn.get_theme_font_size("font_size")).x + tail.get_combined_minimum_size().x + IronTheme.px(28)
		btn.resized.connect(fit_tail)
		tail.minimum_size_changed.connect(fit_tail)
		IronTheme.style_button(btn, "nav_active" if _active_tab == nid else "nav", false)
		btn.pressed.connect(func() -> void: _set_active_tab(nid))
		_nav_buttons_box.add_child(btn)
		_nav_buttons_by_id[nid] = btn

	_rebuild_nav_advice(st, adv_info, advice)
	# 左侧底部领地战略简报
	var mission := Button.new()
	mission.name = "LordPath"
	mission.text = "领主之路 ›" if not empire_est else "帝国之路 ›"
	mission.tooltip_text = "查看晋升条件和推荐行动"
	mission.pressed.connect(func() -> void: _open_council("path"))
	IronTheme.style_button(mission, "amber", true)
	_nav_summary_box.add_child(mission)
	if adv_info.nextStage:
		var goals: Array[String] = []
		for check: Dictionary in adv_info.checks:
			if not check.met: goals.append("%s %d/%d" % [check.label, check.current, check.required])
		var caption := "可晋升" if goals.is_empty() else "晋升"
		var progress := IronTheme.make_label(caption + str(GameConstants.STAGE_DEFS[adv_info.nextStage].title), 12, IronTheme.BRONZE_BRIGHT, true, true)
		_nav_summary_box.add_child(progress)
		if not goals.is_empty():
			var summary := HFlowContainer.new()
			summary.add_theme_constant_override("h_separation", 8)
			summary.add_theme_constant_override("v_separation", 1)
			for goal: String in goals:
				summary.add_child(IronTheme.make_label(goal, 12, IronTheme.INK_BODY))
			_nav_summary_box.add_child(summary)
	if empire_est:
		var hscore := int(empire.get("hegemonyScore", 0))
		_nav_summary_box.add_child(IronTheme.make_label("世界霸权：%d%%" % hscore, 11, IronTheme.BRONZE_BRIGHT, true))
		var hbar := ProgressBar.new()
		hbar.custom_minimum_size = Vector2(0, 8)
		hbar.min_value = 0.0
		hbar.max_value = 100.0
		hbar.value = clampf(float(hscore), 0.0, 100.0)
		hbar.show_percentage = false
		_nav_summary_box.add_child(hbar)

	var race_k := str(st.get("race", "human"))
	var heir: Dictionary = st.get("heir", {})
	_nav_summary_box.add_child(IronTheme.make_label("%s · %s" % [str(st.get("lordName", "")), str((WorldLore.RACE_LORE.get(race_k, {}) as Dictionary).get("name", race_k))], 11, IronTheme.INK_PRIMARY, true, true))
	var heir_txt := str(heir.get("name", "")) if bool(heir.get("registered", false)) else "未册封（高危）"
	_nav_summary_box.add_child(IronTheme.make_label("继承人：%s" % heir_txt, 11, IronTheme.MOSS_BRIGHT if bool(heir.get("registered", false)) else IronTheme.RUST_BRIGHT, false, true))


func _research_nav_tail(st: Dictionary) -> String:
	var tech: Dictionary = st.get("tech", {})
	var id := str(tech.get("current", ""))
	if id.is_empty() and tech.has("queues"): return "等待条件"
	if id.is_empty(): return "%d项" % (tech.get("known", []) as Array).size() if TechEngine.available(st).is_empty() else "待选定"
	var active := TechEngine.active(tech)
	if active.size() > 1:
		var running := active.filter(func(k): return TechEngine.research_lock(st, k).is_empty())
		return "%d项在研" % running.size() if not running.is_empty() else "暂停"
	return "余%d月" % TechEngine.months_left(st, id) if TechEngine.research_lock(st, id).is_empty() else "暂停"


func _current_topic() -> String:
	match _active_tab:
		"territory": return _territory_panel.manual_topic()
		"research": return "study"
		"military": return _military_panel.manual_topic()
		"empire": return "empire" if _game_state.stage == "emperor" else "diplomacy"
		"exchange": return "market"
	return _hex_map_view.manual_topic()


func _open_council(page: String, key := "") -> void:
	if _game_state == null or _is_observing(): return
	if page == "report": _tutorial_guide.report_read()
	if page == "practice":
		if LordPath.PRACTICE.has(key): _practice_key = key
		key = _practice_key
	_modals.show_council(func(host: Control) -> void:
		var desk := CouncilDesk.new()
		host.add_child(desk)
		desk.closed.connect(_modals.hide_council)
		desk.navigate.connect(func(target: Dictionary) -> void:
			_modals.hide_council()
			_follow_guidance(target)
		)
		desk.chapter_read.connect(func(id: String) -> void:
			var pending := id in _tutorial_guide.pending_topics()
			_tutorial_guide.read_topic(id)
			if pending: _rebuild_nav_rail(_game_state, MonthBrief.advice(_game_state))
		)
		desk.hints_changed.connect(func(enabled: bool) -> void:
			_tutorial_guide.set_hints(_game_state, enabled)
			_rebuild_nav_rail(_game_state, MonthBrief.advice(_game_state))
		)
		desk.open(_game_state, page, key, _last_month_change, _tutorial_guide.pending_topics(), _tutorial_guide.hints_enabled)
	)


func _follow_guidance(target: Dictionary) -> void:
	if _game_state == null or _is_observing(): return
	if target.has("page"):
		_open_council(target.page, target.get("key", ""))
		return
	var tab: String = target.get("tab", "")
	var focus: String = target.get("focus", "")
	if focus == "frontier":
		_follow_guidance(LordPath.frontier(_game_state))
		return
	if focus == "chronicle":
		_reveal_right_tab(RIGHT_TAB_REPORTS)
		return
	if tab.is_empty(): return
	if target.has("districtIds") or target.has("fleetId") or target.get("id") == "unused_mobility":
		_jump_to_reminder(target)
		return
	if tab == "territory":
		if focus == "build" and target.has("kind") and not target.has("districtId"):
			target = LordPath.construction(_game_state, target.kind)
		if not str(target.get("districtId", "")).is_empty(): _selected_district_id = target.districtId
		if focus == "build": _territory_panel.prepare_construction_focus(target.get("kind", ""))
		else: _territory_panel.open_section(focus, target.get("resource", ""))
	elif tab == "exchange" and target.has("resource"):
		_exchange_panel.focus_resource(target.resource)
	elif tab == "empire":
		_empire_panel.reset_country_navigation()
	_set_active_tab(tab)
	if tab == "military" and not focus.is_empty():
		_military_panel.focus_section(focus)
	elif tab == "research" and target.has("tech"):
		_tech_panel.focus_tech(target.tech)
	elif tab == "map" and focus in ["move", "explore"]:
		_hex_map_view.cycle_ready_legion()
	elif tab == "map" and target.has("hexId"):
		_hex_map_view.clear_unit_selection()
		_hex_map_view.locate_hex(target.hexId)
		_reveal_right_tab(RIGHT_TAB_DETAILS)
	if target.has("detail") and not str(target.detail).is_empty() and not _tutorial_guide.is_guiding():
		_push_toast("info", target.detail)


# 导航时临时打开侧栏。离开页面恢复玩家设置，不写设置文件。
func _reveal_right_tab(tab: int) -> void:
	if _revealed_tab < 0:
		_right_was_closed = float(_slide_targets.get(_right_slide_slot, 0.0)) <= 0.0
	_revealed_tab = tab
	_apply_sidebar_content()
	_apply_responsive_layout()


func _restore_sidebar() -> void:
	_revealed_tab = -1
	_right_was_closed = false
	_apply_sidebar_content()
	_apply_responsive_layout()


func _jump_to_reminder(reminder: Dictionary) -> void:
	var tab := str(reminder.get("tab", ""))
	if tab.is_empty():
		return
	var available: Array = reminder.get("districtIds", [])
	if not available.is_empty():
		var current := available.find(_selected_district_id) if _active_tab == "territory" else -1
		_selected_district_id = available[(current + 1) % available.size()]
		_territory_panel.prepare_construction_focus()
	_set_active_tab(tab)
	if reminder.id == "unused_mobility":
		_hex_map_view.cycle_ready_legion()
	elif reminder.has("fleetId"):
		_hex_map_view.focus_fleet(reminder.fleetId)
	elif reminder.has("hexId"):
		_hex_map_view.locate_hex(reminder.hexId)


func _rebuild_nav_advice(st: Dictionary, promotion: Dictionary, advice: Array) -> void:
	IronTheme.clear_children(_nav_advice_box)
	var header := HBoxContainer.new()
	_nav_advice_box.add_child(header)
	var label := IronTheme.make_label("本月建议", IronTheme.TYPE_HEADING, IronTheme.BRONZE_BRIGHT, true)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(label)
	var ask := Button.new()
	ask.name = "CouncilAdvice"
	var topics := _tutorial_guide.pending_topics()
	ask.text = "顾问 ›" if topics.is_empty() else "顾问 · %d" % topics.size()
	ask.tooltip_text = "请教四位顾问" if topics.is_empty() else "新情况 · " + str(LordManual.CHAPTERS[topics.front()][1])
	IronTheme.style_button(ask, "ghost" if topics.is_empty() else "amber", true)
	ask.pressed.connect(_open_council.bind("advisors"))
	header.add_child(ask)
	var items := advice.duplicate()
	var goal := LordPath.objective(st, promotion)
	if not goal.is_empty() and not promotion.ready:
		goal["severity"] = "goal"
		var optional := items.find_custom(func(item: Dictionary) -> bool: return item.severity == "info")
		items.insert(optional if optional >= 0 else items.size(), goal)
	if items.is_empty():
		_nav_advice_box.add_child(IronTheme.make_label("诸事妥当，可以推进下月。", IronTheme.TYPE_SECONDARY, IronTheme.MOSS_BRIGHT, false, true))
		return
	var previous := ""
	for r: Dictionary in items:
		var group := "可选 · 可留到下月" if r.severity == "info" else ("发展" if r.severity == "goal" else ("紧急" if r.severity == "danger" else "关注"))
		if previous != group:
			var shade := IronTheme.BRONZE_BRIGHT if group == "发展" else IronTheme.INK_SECONDARY
			_nav_advice_box.add_child(IronTheme.make_label(group, 11, shade, true, true))
			previous = group
		var severity := str(r.get("severity", "info"))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		var glyph := IronTheme.SeverityGlyph.new()
		glyph.severity = "info" if severity == "goal" else severity
		glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(glyph)
		var btn := Button.new()
		btn.text = "%s ›" % str(r.get("title", ""))
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.tooltip_text = str(r.get("detail", ""))
		IronTheme.style_button(btn, "ghost", true)
		btn.add_theme_color_override("font_color", IronTheme.BRONZE_BRIGHT if severity == "goal" else (IronTheme.severity_color(severity) if severity != "info" else IronTheme.INK_BODY))
		btn.pressed.connect(_follow_guidance.bind(r))
		row.add_child(btn)
		_nav_advice_box.add_child(row)


func _notify_stock_month(prev: Dictionary, next: Dictionary) -> void:
	# 月末行情播报：持仓或交易所已开市时，提示大幅涨跌与分红到账
	if EconomyEngine.get_stock_exchange_level(next) <= 0:
		return
	var next_stocks: Dictionary = next.get("stocks", {}) if next.get("stocks", {}) is Dictionary else {}
	var moves: Array[String] = []
	for sid_var in GameConstants.STOCK_ORDER:
		var sid := str(sid_var)
		var st: Variant = next_stocks.get(sid, {})
		if not (st is Dictionary):
			continue
		var chg := int((st as Dictionary).get("changePct", 0))
		if absi(chg) >= 10:
			moves.append("%s %s%%" % [str((GameConstants.STOCK_DEFS[sid] as Dictionary).name), IronTheme.fmt_signed(float(chg))])
	var gb: Dictionary = (prev.get("previewLedger", {}) as Dictionary).get("goldBreakdown", {})
	var div_g := int((gb.get("income", {}) as Dictionary).get("dividends", 0))
	var parts: Array[String] = []
	if not moves.is_empty():
		parts.append("大幅波动：" + "、".join(moves))
	if div_g > 0:
		parts.append("季末分红到账 %d 金" % div_g)
	if not parts.is_empty():
		_push_toast("info", "交易所 · " + "；".join(parts))


func _exchange_nav_tail(st: Dictionary) -> String:
	if EconomyEngine.get_stock_exchange_level(st) <= 0:
		return "地区贸易"
	var value := 0
	var stocks: Dictionary = st.get("stocks", {}) if st.get("stocks", {}) is Dictionary else {}
	for sid in stocks:
		var sv: Variant = stocks[sid]
		if sv is Dictionary:
			value += int((sv as Dictionary).get("shares", 0)) * int((sv as Dictionary).get("price", 0))
	return "市值%d" % value if value > 0 else "开市"


func _get_mod_manager() -> RefCounted:
	if _mods != null:
		return _mods
	if not ResourceLoader.exists(MOD_SCRIPT):
		return null
	var service := ResourceLoader.load(MOD_SCRIPT) as Script
	if service == null or not service.can_instantiate():
		return null
	var instance: RefCounted = service.new()
	for method in ["scan_mods","set_mod_enabled","get_enabled_mods","get_user_mods_dir","create_sample_mod","collect_active_overrides"]:
		if not instance.has_method(method):
			return null
	_mods = instance
	return _mods


func _apply_active_mod_overrides() -> Dictionary:
	var manager := _get_mod_manager()
	if manager == null:
		GameConstants.reset_balance_overrides()
		EventsData.reset_mod_overrides()
		WorldLore.reset_lore_overrides()
		_active_mod_summary = {
			"available": false,
			"activeModIds": [],
			"balanceKeys": [],
			"eventsApplied": 0,
			"eventsReplaced": 0,
			"loreKeys": [],
			"collectWarnings": [],
			"applyWarnings": [],
		}
		if _modals != null:
			_modals.set_mod_apply_summary(_active_mod_summary)
		return _active_mod_summary

	var overrides_v: Variant = manager.call("collect_active_overrides")
	var overrides: Dictionary = overrides_v if overrides_v is Dictionary else {}
	var balance_res: Dictionary = GameConstants.apply_balance_overrides(overrides.get("balance", {}) as Dictionary)
	var events_res: Dictionary = EventsData.apply_mod_overrides(overrides.get("events", []) as Array)
	var lore_res: Dictionary = WorldLore.apply_lore_overrides(overrides.get("lore", {}) as Dictionary)

	var apply_warnings: Array = []
	apply_warnings.append_array(balance_res.get("warnings", []) as Array)
	apply_warnings.append_array(events_res.get("warnings", []) as Array)
	apply_warnings.append_array(lore_res.get("warnings", []) as Array)

	_active_mod_summary = {
		"available": true,
		"activeModIds": (overrides.get("activeModIds", []) as Array).duplicate(),
		"balanceKeys": (balance_res.get("appliedKeys", []) as Array).duplicate(),
		"eventsApplied": int(events_res.get("applied", 0)),
		"eventsReplaced": int(events_res.get("replaced", 0)),
		"loreKeys": (lore_res.get("appliedKeys", []) as Array).duplicate(),
		"collectWarnings": (overrides.get("warnings", []) as Array).duplicate(),
		"applyWarnings": apply_warnings,
	}
	if _modals != null:
		_modals.set_mod_apply_summary(_active_mod_summary)
	return _active_mod_summary


func _on_mods_changed() -> void:
	var summary := _apply_active_mod_overrides()
	if _game_state != null:
		_refresh_desk(false)
	var mod_count := (summary.get("activeModIds", []) as Array).size()
	var warn_count := (summary.get("collectWarnings", []) as Array).size() + (summary.get("applyWarnings", []) as Array).size()
	if warn_count > 0:
		_push_toast("info", "Mod 覆盖已重新加载（启用 %d 个，%d 条警告）。" % [mod_count, warn_count])
	else:
		_push_toast("success", "Mod 覆盖已实时生效（当前启用 %d 个）。" % mod_count)


func _on_start_game(config: Dictionary) -> void:
	_ai_chronicler.bump_session_epoch()
	_polishing_ids.clear()
	_last_config = config.duplicate(true)
	_skip_end_month_info_reminders = false

	var mod_summary := _apply_active_mod_overrides()
	var mod_status := "Mod 服务暂不可用"
	if bool(mod_summary.get("available", false)):
		var active_ids: Array = mod_summary.get("activeModIds", [])
		var warn_total := (mod_summary.get("collectWarnings", []) as Array).size() + (mod_summary.get("applyWarnings", []) as Array).size()
		mod_status = "已启用 %d 个 Mod" % active_ids.size()
		if active_ids.size() > 0:
			var b_cnt := (mod_summary.get("balanceKeys", []) as Array).size()
			var e_cnt := int(mod_summary.get("eventsApplied", 0)) + int(mod_summary.get("eventsReplaced", 0))
			var l_cnt := (mod_summary.get("loreKeys", []) as Array).size()
			mod_status += "（生效 数值%d/事件%d/文案%d）" % [b_cnt, e_cnt, l_cnt]
		if warn_total > 0:
			mod_status += "，%d 条警告，请查看模组管理器" % warn_total

	var enable_tutorial := bool(config.enableTutorial) if config.has("enableTutorial") else _save_manager.list_save_slots().is_empty()
	var engine_config := config.duplicate(true)
	engine_config.erase("enableTutorial")

	var created: Dictionary = TurnEngine.create_new_game(engine_config)
	_game_state = created
	_empire_panel.reset_country_navigation()
	_selected_hex_id = _find_start_hex_id(created)
	var dists: Array = created.get("districts", [])
	_selected_district_id = str((dists[0] as Dictionary).get("id", "")) if dists.size() > 0 else ""
	_active_tab = "map"
	if _hex_map_view != null:
		_hex_map_view.clear_unit_selection()
	_intel_panel.reset_for_state(created)
	_modals.hide_settings()
	_modals.hide_ending()
	_modals.hide_event()
	_modals.hide_battle_report()
	_modals.hide_end_month_confirm()
	_modals.hide_character()

	_reset_campaign_ui()
	_tutorial_guide.start_guide(created, enable_tutorial and not _is_observing())
	_autosave()
	_sync_screen_visibility()
	if _is_observing():
		_tutorial_guide.close_without_saving()
		_push_toast("info", "空格暂停，R 随机看一国，数字键 1–5 调速。")
		return
	if enable_tutorial and mod_status == "已启用 0 个 Mod": return
	_push_toast("success", "%s 建领敕令生效，第四纪元 %d年%d月启程。%s" % [
		str(created.get("manorName", "")),
		int(created.get("year", 1952)),
		int(created.get("month", 3)),
		mod_status,
	])


func _find_start_hex_id(state: Dictionary) -> String:
	for h_var in state.get("hexes", []):
		var h: Dictionary = h_var
		if str(h.get("ownerId", "")) == "player" and str(h.get("nodeType", "")) == "manor_seat":
			return str(h.get("id", ""))
	for h_var in state.get("hexes", []):
		var h: Dictionary = h_var
		if str(h.get("ownerId", "")) == "player":
			return str(h.get("id", ""))
	return ""


func _movement_warning(message: String) -> bool:
	return message.begins_with("行军中止") or "航线中止" in message or "民船遭" in message or "遇到风暴" in message or "抢滩失利" in message or "登陆部队覆没" in message or "仍被封锁" in message


func _notify_sea_month(before: Dictionary, after: Dictionary, book: Dictionary) -> void:
	var closed := SeaControl.embargoes(before, "player")
	var now := SeaControl.embargoes(after, "player")
	for id: String in now:
		if not closed.has(id):
			_push_toast("error", "%s遭到封锁，港口贸易减半。可派战舰突围或从外海解围。" % GameConstants.lookup(after.hexes, id).name)
	for id: String in closed:
		if not now.has(id) and Navy.port(after, id):
			_push_toast("success", "%s封锁解除，恢复通航。" % GameConstants.lookup(after.hexes, id).name)
	var cargo: Dictionary = book.get("seaTrade", {})
	if cargo.get("earned", 0) > 0:
		_push_toast("success", "商船抵港，本月货款 %d 金到账。" % cargo.earned)
	if cargo.get("lost", 0) > 0:
		_push_toast("error", "商船遭劫，损失货物 %d 金。可在「舰队与港口」定位商船并安排护航。" % cargo.lost)


func _dispatch_player_action(action: Dictionary) -> void:
	if _game_state == null:
		return
	var current: Dictionary = _game_state
	var prev_chronicles: Array = current.get("chronicles", [])
	var prev_top_id := str((prev_chronicles[0] as Dictionary).get("id", "")) if prev_chronicles.size() > 0 else ""
	var prev_reports: Array = current.get("battleReports", []) if current.get("battleReports", []) is Array else []
	var prev_report_count := prev_reports.size()

	var result: Dictionary = TurnEngine.dispatch_action(current, action)
	if not bool(result.get("ok", false)):
		var err_msg := str(result.get("error", ""))
		_push_toast("error", err_msg if not err_msg.is_empty() else "该政令当前无法执行。")
		if _audio_manager != null:
			_audio_manager.play_sfx("ui_error")
		return

	var next_state: Dictionary = result["state"]
	_game_state = next_state
	var act_type := str(action.get("type", ""))
	var notice := str(result.get("notice", ""))
	if act_type == "END_MONTH":
		for card in _toast_stack.get_children():
			if card.has_meta("march_order"):
				_toast_stack.remove_child(card)
				card.queue_free()
	# 征募、补员目标和选定科技在面板上即时可见，不弹提示
	if not notice.is_empty() and act_type not in ["RECRUIT_UNITS", "DISBAND_UNITS", "SET_REPLENISH_TARGET", "SET_DEFAULT_UNIT", "SET_RESEARCH"]:
		_push_toast("error" if _movement_warning(notice) else "info", notice)
		if act_type in ["PLAN_MARCH", "MARCH_LEGIONS"]:
			_toast_stack.get_child(-1).set_meta("march_order", true)

	if act_type == "END_MONTH":
		var ledger: Dictionary = next_state.chronicles[0].ledger
		_notify_sea_month(current, next_state, ledger)
		var march_notices: Array = ledger.get("marchNotices", [])
		for note in ledger.actionsTaken:
			if note in march_notices: continue
			if "殖民据点" in str(note) and ("落成" in str(note) or "作废" in str(note)):
				_push_toast("error" if "作废" in str(note) else "success", str(note))
			elif str(note).begins_with("研究完成：") or "已下水" in str(note):
				_push_toast("success", str(note))
			elif "退路被封" in str(note) or "民船遭" in str(note) or "携所载部队撤至" in str(note):
				_push_toast("error", str(note))
		_notify_stock_month(current, next_state)
		var stops: Array[String] = []
		var contacts: Array[String] = []
		var arrivals: Array[String] = []
		for message: String in march_notices:
			if _movement_warning(message): stops.append(message)
			elif "海战 · " in message: contacts.append(message)
			else: arrivals.append(message)
		# 分组显示，以免多支队伍同月抵达时挤掉中止原因。
		if not arrivals.is_empty(): _push_toast("success", "\n".join(arrivals))
		if not contacts.is_empty(): _push_toast("info", "\n".join(contacts))
		if not stops.is_empty(): _push_toast("error", "\n".join(stops))
	var next_reports: Array = next_state.get("battleReports", []) if next_state.get("battleReports", []) is Array else []
	_play_action_sfx(act_type, action, current, next_state, prev_report_count, next_reports)
	if next_reports.size() > prev_report_count:
		var newest: Dictionary = next_reports[next_reports.size() - 1]
		_intel_panel.focus_month(int(newest.get("year", next_state.get("year", 1952))), int(newest.get("month", next_state.get("month", 3))))
	elif act_type == "END_MONTH":
		_intel_panel.focus_month(int(current.get("year", next_state.get("year", 1952))), int(current.get("month", next_state.get("month", 3))))
	if act_type == "EXPAND_DISTRICT":
		var target_hid := str(action.get("hexId", ""))
		for d_var in next_state.get("districts", []):
			var d: Dictionary = d_var
			if str(d.get("hexId", "")) == target_hid:
				_selected_district_id = str(d.get("id", ""))
				break

	_tutorial_guide.record_action(current, next_state, action)
	var suggestions := MonthBrief.advice(next_state)
	_tutorial_guide.discover_topics(next_state, suggestions)
	if act_type == "END_MONTH":
		_last_month_change = MonthBrief.change(current, next_state)
		_first_report_due = current.turn == 1 and _tutorial_guide.is_guiding()
	var should_autosave := (
		act_type == "END_MONTH"
		or act_type == "RESOLVE_EVENT"
		or act_type == "ADVANCE_STAGE"
		or next_state.get("ending", null) != null
	)
	if should_autosave:
		_autosave()

	_refresh_desk(false, suggestions)
	_sync_music(DynamicScore.action_cue(current, next_state, action))
	if _first_report_due and not _modals.has_active_modal():
		_first_report_due = false
		_open_council("report")

	# 若推进月份并启用了 AI 史官，异步润色最新一卷离线编年史
	if act_type == "END_MONTH" and bool(_ai_chronicler.config.get("enabled", false)):
		var next_chrons: Array = next_state.get("chronicles", [])
		if next_chrons.size() > 0:
			var latest: Dictionary = next_chrons[0]
			var lid := str(latest.get("id", ""))
			if lid != prev_top_id and str(latest.get("source", "")) == "deterministic":
				_polishing_ids[lid] = true
				_chronicle_panel.update_view(next_state, true, _polishing_ids)
				_ai_chronicler.request_polish(next_state, latest)


func _on_intel_locate(hex_id: String) -> void:
	_selected_hex_id = hex_id
	_set_active_tab("map")
	_hex_map_view.locate_hex(hex_id)


func _on_manual_polish_entry(entry: Dictionary) -> void:
	if _game_state == null:
		return
	if not bool(_ai_chronicler.config.get("enabled", false)):
		_push_toast("info", "请先在「菜单 → 系统设置 → 外部 AI 史官接口」中开启并配置外部 AI 史官。")
		return
	var eid := str(entry.get("id", ""))
	_polishing_ids[eid] = true
	_chronicle_panel.update_view(_game_state as Dictionary, true, _polishing_ids)
	_ai_chronicler.request_polish(_game_state as Dictionary, entry)


func _on_ai_chronicle_polished(_request_id: int, entry_id: String, result: Dictionary) -> void:
	_polishing_ids.erase(entry_id)
	if _game_state == null:
		return
	var st: Dictionary = _game_state
	if str(result.get("source", "")) == "ai":
		var updated := false
		var chrons: Array = st.get("chronicles", [])
		for i in range(chrons.size()):
			var item: Dictionary = chrons[i]
			if str(item.get("id", "")) == entry_id:
				item["headline"] = str(result.get("headline", item.get("headline", "")))
				item["body"] = str(result.get("body", item.get("body", "")))
				item["source"] = "ai"
				chrons[i] = item
				updated = true
				break
		if updated:
			_autosave()
			if _modals.visible:
				_refresh_saves()
			_push_toast("success", "皇家编年史已完成外部 AI 润色。")
	elif result.has("error") and not str(result["error"]).is_empty():
		_push_toast("info", str(result["error"]))

	_chronicle_panel.update_view(st, bool(_ai_chronicler.config.get("enabled", false)), _polishing_ids)


func _on_ai_connection_tested(ok: bool, message: String) -> void:
	_modals.set_ai_test_result(ok, message)


func _open_settings(tab: String, save_mode: String = "save") -> void:
	var saves := _save_manager.list_save_slots() if _game_state != null else []
	if tab == "saves":
		_modals.show_save_slots(save_mode, _game_state, saves, _ai_chronicler.config, _settings_data, _ai_chronicler.get_security_meta())
	else:
		_modals.show_settings(tab, _game_state, saves, _ai_chronicler.config, _settings_data, _ai_chronicler.get_security_meta())


func _open_system_menu() -> void:
	if _game_state == null:
		return
	var saves := _save_manager.list_save_slots()
	_modals.show_system_menu(_game_state, saves, _ai_chronicler.config, _settings_data, _ai_chronicler.get_security_meta())


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo or ke.keycode != KEY_ESCAPE:
		return
	if _game_state == null or _modals == null or _modals.has_active_modal():
		return
	var foc := get_viewport().gui_get_focus_owner()
	if foc is LineEdit or foc is TextEdit:
		return
	if _hex_map_view != null and _hex_map_view.has_cancelable_interaction():
		return
	_open_system_menu()
	get_viewport().set_input_as_handled()


func _on_leave_confirmed(save_first: bool, target: String) -> void:
	if _game_state == null:
		return
	if save_first and not _autosave():
		_push_toast("info", "自动档案未写入，已取消离开。")
		return
	if target == "quit":
		get_tree().quit()
	else:
		_on_return_to_title()


func _queue_display_density() -> void:
	if _display_density_pending:
		return
	_display_density_pending = true
	_update_display_density.call_deferred()


func _update_display_density() -> void:
	_display_density_pending = false
	if is_inside_tree():
		_sync_ui_scale(false)


# 倍率只有几档，拖动窗口时通常不变。变化时从基准值重算整棵界面，再让各页按新尺寸排版。
func _sync_ui_scale(force: bool) -> void:
	var next := UserSettings.apply_display_scale(get_window(), _settings_data)
	if not force and is_equal_approx(next, IronTheme.ui_scale):
		return
	IronTheme.ui_scale = next
	_ui_scaler.refresh()
	_title_screen.refresh_opening_fonts()
	_layout_desk_edges()
	_modals.refresh_scale()
	_observer_desk.refresh_scale()
	_apply_responsive_layout()
	_position_toasts()
	if _game_state != null:
		_refresh_desk(false)


func _on_user_settings_saved(next_cfg: Dictionary) -> void:
	var full_cfg := next_cfg.duplicate(true)
	full_cfg["sidebars"] = _sidebar_prefs.duplicate(true)
	var res := _user_settings.save_settings(full_cfg)
	if not bool(res.get("ok", false)):
		_push_toast("error", "写入游戏设置失败：%s" % str(res.get("error", "")))
		return
	var saved: Dictionary = res["settings"]
	var window_changed := false
	for key in ["windowMode", "resolution"]:
		window_changed = window_changed or saved.get(key) != _settings_data.get(key)
	var density_changed: bool = saved.get("uiScale") != _settings_data.get("uiScale") or saved.get("autoUiScale") != _settings_data.get("autoUiScale")
	var font_changed: bool = saved.get("fontSize") != _settings_data.get("fontSize")
	_settings_data = saved
	_hex_map_view.call("set_map_shortcuts", _settings_data.get("mapShortcuts", {}))
	_observer_desk.set_map_shortcuts(_settings_data.get("mapShortcuts", {}))
	if font_changed:
		IronTheme.set_font_size_preset(str(_settings_data.get("fontSize", "normal")))
	if window_changed:
		UserSettings.apply_display_settings(get_window(), _settings_data)
	if window_changed or density_changed or font_changed:
		_sync_ui_scale(true)
	if _audio_manager != null:
		_audio_manager.apply_settings(_settings_data)
	if _game_state != null:
		_refresh_desk(false)
	_push_toast("success", "游戏设置已保存并生效。")


func _play_action_sfx(
	act_type: String,
	action: Dictionary,
	prev_state: Dictionary,
	next_state: Dictionary,
	prev_report_count: int,
	next_reports: Array
) -> void:
	if _audio_manager == null:
		return
	var has_new_report := next_reports.size() > prev_report_count
	var newest_kind := ""
	if has_new_report:
		newest_kind = str((next_reports[next_reports.size() - 1] as Dictionary).get("kind", ""))

	match act_type:
		"BUILD_BUILDING", "BUILD_PRIVY_COUNCIL", "UPGRADE_BUILDING", "DEMOLISH_BUILDING", "EXPAND_BUILDING_SLOTS", "EXPAND_DISTRICT", "BUILD_OUTPOST", "BUILD_SHIP", "REPAIR_FLEET":
			_audio_manager.play_sfx("build")
		"CREATE_LEGION", "RECRUIT_UNITS", "DISBAND_UNITS", "REEQUIP_UNITS", "ASSIGN_COMMANDER", "HIRE_CHARACTER", "CREATE_SCOUT":
			_audio_manager.play_sfx("recruit")
		"DISBAND_SCOUT":
			_audio_manager.play_sfx("ui_click")
		"MOVE_OR_ATTACK_LEGION", "FORCED_MARCH", "MARCH_LEGIONS", "PLAN_MARCH", "JOINT_ATTACK", "SAIL_FLEET", "LAND_FLEET", "MOVE_SCOUT", "MOVE_COLONISTS", "EMBARK_COLONISTS", "BREAK_BLOCKADE", "RAID_PIRATE_BASE":
			if has_new_report and newest_kind in ["battle", "naval"]:
				_audio_manager.play_sfx("battle")
			else:
				_audio_manager.play_sfx("march")
		"BOARD_FLEET", "CANCEL_BOARD", "ESCORT_COLONISTS", "CANCEL_SAIL", "CANCEL_MARCH", "ESCORT_MERCHANT", "BLOCKADE_PORT", "LIFT_BLOCKADE", "PATROL_FLEET":
			_audio_manager.play_sfx("march")
		"MARKET_TRADE", "TRADE_STOCK", "OPEN_SEA_ROUTE", "CLOSE_SEA_ROUTE":
			_audio_manager.play_sfx("coin")
		"ADVANCE_STAGE":
			_audio_manager.play_sfx("fanfare")
		"PRESS_CLAIM":
			_audio_manager.play_sfx("battle")
		"DIPLOMACY_ACTION", "FABRICATE_CLAIM", "EXTEND_CLAIM", "WITHDRAW_CLAIM", "PEACE_DEAL", "RESPOND_OFFER":
			_audio_manager.play_sfx("event")
		"PACIFY_UNREST":
			_audio_manager.play_sfx("coin")
		"VASSAL_ACTION", "REGISTER_HEIR", "SET_IMPERIAL_DECREE", "ASSIGN_GOVERNOR", "RESOLVE_EVENT", "SET_TAX_POLICY":
			_audio_manager.play_sfx("event")
		"CHARACTER_INTERACT":
			_audio_manager.play_sfx("coin" if str(action.get("kind", "")) == "gift" else "event")
		"END_MONTH":
			_audio_manager.set_season(str(next_state.get("season", "spring")))
			var ending_var: Variant = next_state.get("ending", null)
			if ending_var is Dictionary:
				var etype := str((ending_var as Dictionary).get("type", ""))
				if etype == "world_hegemony_victory" or etype == "co_governance_victory":
					_audio_manager.play_sfx("victory")
				else:
					_audio_manager.play_sfx("defeat")
			elif has_new_report and newest_kind in ["battle", "raid", "naval"]:
				_audio_manager.play_sfx("battle")
			elif prev_state.get("pendingEvent", null) == null and next_state.get("pendingEvent", null) is Dictionary:
				_audio_manager.play_sfx("event")
			else:
				_audio_manager.play_sfx("turn_end")


func _on_save_to_slot(slot_id: String) -> void:
	if _game_state == null:
		return
	var res := _save_manager.save_game(slot_id, _game_state as Dictionary)
	if bool(res.get("ok", false)):
		if not _is_observing(): _tutorial_guide.checkpoint(slot_id, res.savedAt)
		_refresh_saves()
		_push_toast("success", "当前领地档案已保存至 %s。" % IronTheme.slot_display_name(slot_id, false))
	else:
		_push_toast("error", "写入存档失败：%s" % str(res.get("error", "")))


func _on_load_from_slot(slot_id: String) -> void:
	var snapshot := _save_manager.load_snapshot(slot_id)
	var loaded: Variant = snapshot.get("state")
	if typeof(loaded) != TYPE_DICTIONARY:
		_push_toast("error", "存档版本过旧，无法读取，请开始新游戏。" if _save_manager.is_outdated(slot_id) else "存档文件损坏或不存在。")
		return
	var st: Dictionary = loaded
	_ai_chronicler.bump_session_epoch()
	_polishing_ids.clear()
	_skip_end_month_info_reminders = false
	_game_state = st
	_empire_panel.reset_country_navigation()
	_selected_hex_id = _find_start_hex_id(st)
	var dists: Array = st.get("districts", [])
	_selected_district_id = str((dists[0] as Dictionary).get("id", "")) if dists.size() > 0 else ""
	_active_tab = "map"
	if _hex_map_view != null:
		_hex_map_view.clear_unit_selection()
	_intel_panel.reset_for_state(st)
	_modals.hide_settings()
	_modals.hide_battle_report()
	_modals.hide_end_month_confirm()
	_modals.hide_character()
	_reset_campaign_ui()
	_tutorial_guide.restore(st, slot_id, int(snapshot.savedAt))
	_first_report_due = _tutorial_guide.needs_first_report() and not _is_observing()
	_sync_screen_visibility()
	if _first_report_due and not _modals.has_active_modal():
		_first_report_due = false
		_open_council("report")
	_push_toast("success", "已载入档案：%s（%d年%d月 · 第 %d 月）。" % [
		str(st.get("manorName", "")),
		int(st.get("year", 1952)),
		int(st.get("month", 3)),
		int(st.get("turn", 1)),
	])


func _on_delete_slot(slot_id: String) -> void:
	var deleted := _save_manager.delete_save(slot_id)
	var reason := _save_manager.get_last_error()
	_refresh_saves()
	if deleted:
		_push_toast("info", "%s已删除。" % IronTheme.slot_display_name(slot_id))
	else:
		_push_toast("error", "删除失败 · %s" % reason)


func _on_ai_config_saved(next_cfg: Dictionary) -> void:
	var saved := _ai_chronicler.save_config(next_cfg)
	if saved.is_empty():
		_push_toast("error", "无法写入 AI 史官配置。")
		return
	_modals.refresh_ai_state(_ai_chronicler.config, _ai_chronicler.get_security_meta())
	if not _ai_chronicler.last_save_warning.is_empty():
		_push_toast("info", _ai_chronicler.last_save_warning)
	elif bool(saved.get("enabled", false)):
		var mode_txt := "Windows DPAPI 加密保存" if str(saved.get("keyStorageMode", "session")) == "os_protected" else "仅本次会话内存有效"
		_push_toast("success", "外部 AI 史官配置已保存并启用（API Key %s）。" % mode_txt)
	else:
		_push_toast("success", "AI 史官配置已保存（当前为离线史官模式）。")
	if _game_state != null:
		_refresh_desk(false)


func _on_ai_key_cleared() -> void:
	_ai_chronicler.clear_api_key()
	_modals.refresh_ai_state(_ai_chronicler.config, _ai_chronicler.get_security_meta())
	_push_toast("info", "已清除内存与本地隔离存储中的 API Key。")


func _reset_campaign_ui() -> void:
	_modals.hide_council()
	_last_month_change.clear()
	_first_report_due = false
	_practice_key = "school"
	if _revealed_tab >= 0: _restore_sidebar()
	_territory_panel.open_section("build")
	_tech_panel.reset_direction()
	_military_panel.reset_section()


func _on_return_to_title() -> void:
	_modals.hide_council()
	_ai_chronicler.bump_session_epoch()
	_polishing_ids.clear()
	_modals.hide_settings()
	_modals.hide_event()
	_modals.hide_ending()
	_modals.hide_battle_report()
	_modals.hide_end_month_confirm()
	_modals.hide_character()
	_skip_end_month_info_reminders = false
	_game_state = null
	if _tutorial_guide != null:
		_tutorial_guide.close_without_saving()
	_title_screen.show_menu()
	_refresh_saves()
	_sync_screen_visibility()


func _on_end_month_requested() -> void:
	if _game_state == null:
		return
	var st: Dictionary = _game_state
	if st.get("ending", null) != null:
		return
	if st.get("pendingEvent", null) != null:
		_dispatch_player_action({ "type": "END_MONTH" })
		return
	var reminders := MonthBrief.advice(st)
	if _skip_end_month_info_reminders:
		reminders = reminders.filter(func(r): return str((r as Dictionary).get("severity", "info")) != "info")
	if not reminders.is_empty():
		_modals.show_end_month_confirm(reminders, _skip_end_month_info_reminders)
		return
	_dispatch_player_action({ "type": "END_MONTH" })


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_node_ready():
		_apply_responsive_layout()


var _left_slide_slot: Control
var _right_slide_slot: Control
var _left_edge_button: Button
var _right_edge_button: Button
var _slide_targets: Dictionary = {}
var _slide_tweens: Dictionary = {}

func _sidebar_slot(rail: Control, left: bool) -> Control:
	var slot := Control.new()
	slot.clip_contents = true
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiScaler.keep_minimum(slot)
	slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slot.add_child(rail)
	rail.anchor_bottom = 1.0
	slot.resized.connect(func() -> void:
		if left:
			var width := rail.size.x
			rail.offset_left = slot.size.x - width
			rail.offset_right = slot.size.x
		_queue_map_hud_insets()
	)
	return slot


func _make_edge_button(left: bool) -> Button:
	var button := Button.new()
	button.text = "›" if left else "‹"
	button.tooltip_text = "展开左侧栏" if left else "展开右侧栏"
	IronTheme.style_button(button, "steel", true)
	add_child(button)
	button.hide()
	button.resized.connect(_position_sidebar_edges)
	button.pressed.connect(_on_toggle_left_rail if left else _on_toggle_right_rail)
	return button


func _sidebar_slide_width(width: float, slot: Control) -> void:
	slot.custom_minimum_size.x = width


func _slide_sidebar(slot: Control, rail: Control, opened: bool, left: bool) -> void:
	var width := rail.get_combined_minimum_size().x
	rail.offset_left = slot.size.x - width if left else 0.0
	rail.offset_right = rail.offset_left + width
	var target := width if opened else 0.0
	if is_equal_approx(float(_slide_targets.get(slot, -1)), target):
		return
	var initial := not _slide_targets.has(slot)
	_slide_targets[slot] = target
	var prior: Tween = _slide_tweens.get(slot)
	if prior != null and prior.is_valid():
		prior.kill()
	var edge := _left_edge_button if left else _right_edge_button
	edge.hide()
	if initial or not _desk_root.is_visible_in_tree() or (_active_tab == "research" and not left and _sidebar_prefs.rightMode == "auto"):
		slot.custom_minimum_size.x = target
		slot.visible = opened
		rail.visible = opened
		_position_sidebar_edges()
		return
	slot.show()
	rail.show()
	var motion := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide_tweens[slot] = motion
	motion.tween_method(_sidebar_slide_width.bind(slot), slot.custom_minimum_size.x, target, 0.24)
	motion.tween_callback(func() -> void:
		rail.visible = opened
		slot.visible = opened
		_position_sidebar_edges()
		_queue_map_hud_insets()
	)


func _position_sidebar_edges() -> void:
	if _left_edge_button == null or _right_edge_button == null:
		return
	var y := _top_bar.position.y + _top_bar.size.y + IronTheme.px(102.0)
	_left_edge_button.position = Vector2(IronTheme.px(3.0), y)
	_right_edge_button.position = Vector2(size.x - _right_edge_button.size.x - IronTheme.px(3.0), y)
	_left_edge_button.visible = _map_hud_active and not _left_slide_slot.visible
	_right_edge_button.visible = _map_hud_active and not _right_slide_slot.visible


func _make_sidebar_controls(for_left: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	var title := IronTheme.make_label("总览" if for_left else "战役侧栏", 11, IronTheme.INK_SECONDARY, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var options := MenuButton.new()
	options.name = "SidebarSettings"
	options.text = "设置"
	options.tooltip_text = "设置左侧显示项目和宽度" if for_left else "设置右侧显示项目和宽度"
	IronTheme.style_button(options, "ghost", true)
	options.about_to_popup.connect(_fill_sidebar_menu.bind(options, for_left))
	options.get_popup().id_pressed.connect(_on_sidebar_menu_item.bind(for_left))
	row.add_child(options)
	var collapse := Button.new()
	collapse.name = "HideSidebar"
	collapse.text = "收起"
	collapse.tooltip_text = "收起左侧栏；用顶栏「左栏」恢复" if for_left else "收起右侧栏；用顶栏「右栏」恢复"
	IronTheme.style_button(collapse, "ghost", true)
	if for_left:
		collapse.pressed.connect(_on_toggle_left_rail)
	else:
		collapse.pressed.connect(_on_toggle_right_rail)
	row.add_child(collapse)
	return row


func _fill_sidebar_menu(source: MenuButton, for_left: bool) -> void:
	var popup := source.get_popup()
	popup.clear()
	if for_left:
		_add_sidebar_option(popup, 1, "本月建议", "leftAdvice")
		_add_sidebar_option(popup, 2, "领主简报", "leftSummary")
		_add_sidebar_option(popup, 3, "紧凑宽度", "leftCompact")
	else:
		_add_sidebar_option(popup, 1, "地块详情", "rightDetails")
		_add_sidebar_option(popup, 2, "情报官军情", "rightIntel")
		_add_sidebar_option(popup, 3, "皇家史官编年史", "rightChronicle")
		_add_sidebar_option(popup, 4, "紧凑宽度", "rightCompact")
		_add_sidebar_option(popup, 5, "军团编队", "rightArmies")
		popup.add_separator()
		popup.add_item("按窗口宽度自动显示", 8)
	popup.add_separator()
	popup.add_item("恢复此栏默认设置", 9)


func _add_sidebar_option(popup: PopupMenu, id: int, label: String, key: String) -> void:
	popup.add_check_item(label, id)
	popup.set_item_checked(popup.get_item_index(id), bool(_sidebar_prefs.get(key, false)))


func _on_sidebar_menu_item(id: int, for_left: bool) -> void:
	var keys := ["leftAdvice", "leftSummary", "leftCompact"] if for_left else ["rightDetails", "rightIntel", "rightChronicle", "rightCompact", "rightArmies"]
	if id == 9:
		var defaults := UserSettings.sanitize_sidebars({})
		for key: String in keys:
			_sidebar_prefs[key] = defaults[key]
		if for_left:
			_sidebar_prefs["leftVisible"] = true
		else:
			_sidebar_prefs["rightMode"] = "auto"
	elif id == 8 and not for_left:
		_sidebar_prefs["rightMode"] = "auto"
	elif id >= 1 and id <= keys.size():
		var key: String = keys[id - 1]
		_sidebar_prefs[key] = not bool(_sidebar_prefs.get(key, false))
	else:
		return
	if not for_left: _revealed_tab = -1
	_save_sidebar_prefs()


func _apply_sidebar_content() -> void:
	if _nav_advice_box == null or _intel_panel == null:
		return
	var show_advice := bool(_sidebar_prefs.get("leftAdvice", true))
	var show_summary := bool(_sidebar_prefs.get("leftSummary", true))
	_nav_advice_box.visible = show_advice
	_nav_advice_divider.visible = show_advice
	_nav_summary_box.visible = show_summary
	_nav_summary_divider.visible = show_summary
	_intel_panel.visible = bool(_sidebar_prefs.get("rightIntel", true))
	_chronicle_panel.visible = _revealed_tab == RIGHT_TAB_REPORTS or bool(_sidebar_prefs.get("rightChronicle", true))
	_right_reports_empty.visible = not _intel_panel.visible and not _chronicle_panel.visible
	_sync_right_tabs(_game_state != null and _active_tab == "map")


func _save_sidebar_prefs() -> void:
	_sidebar_prefs = UserSettings.sanitize_sidebars(_sidebar_prefs)
	_apply_sidebar_content()
	_apply_responsive_layout()
	var next := _settings_data.duplicate(true)
	next["sidebars"] = _sidebar_prefs.duplicate(true)
	var result := _user_settings.save_settings(next)
	if bool(result.get("ok", false)):
		_settings_data = result.settings
	else:
		_push_toast("error", "侧栏设置未能保存，但本次游戏已生效。")


func _on_toggle_left_rail() -> void:
	_sidebar_prefs["leftVisible"] = not bool(_sidebar_prefs.get("leftVisible", true))
	_save_sidebar_prefs()


func _on_toggle_right_rail() -> void:
	if _right_stack == null:
		return
	if _revealed_tab >= 0 and _right_was_closed:
		_restore_sidebar()
		return
	_revealed_tab = -1
	_sidebar_prefs["rightMode"] = "hide" if float(_slide_targets.get(_right_slide_slot, 0.0)) > 0.0 else "show"
	_save_sidebar_prefs()


func _apply_responsive_layout() -> void:
	if _nav_rail == null or _right_rail == null or _top_bar == null:
		return
	var w := size.x
	if w <= 0.0:
		w = get_viewport_rect().size.x
	if w <= 0.0:
		return
	# 断点和栏宽都按 100% 时的尺寸书写，窗口宽度先换算到同一尺度。
	w /= IronTheme.ui_scale
	_ui_scaler.flush()
	var standard_left := 182.0 if w >= 1340.0 else (158.0 if w >= 1120.0 else 144.0)
	var standard_right := 308.0 if w >= 1340.0 else (252.0 if w >= 1120.0 else 236.0)
	var left_width := 132.0 if bool(_sidebar_prefs.get("leftCompact", false)) else standard_left
	UiScaler.set_minimum(_nav_rail, Vector2(left_width, 0))
	var right_width := 224.0 if bool(_sidebar_prefs.get("rightCompact", false)) else standard_right
	UiScaler.set_minimum(_right_stack, Vector2(right_width, 0))

	var right_mode := str(_sidebar_prefs.get("rightMode", "auto"))
	var show_left := bool(_sidebar_prefs.get("leftVisible", true))
	# 只在自动模式下为科技画布留出浏览空间，离开页面后恢复战役侧栏。
	var threshold := 1120.0
	if _active_tab == "research":
		threshold = TechPanel.preferred_width() + 20.0 + right_width
		if show_left: threshold += left_width
	var show_right := _revealed_tab >= 0 or right_mode == "show" or (right_mode == "auto" and w >= threshold)
	_slide_sidebar(_left_slide_slot, _nav_rail, show_left, true)
	_slide_sidebar(_right_slide_slot, _right_stack, show_right, false)
	_position_sidebar_edges()
	_top_bar.set_left_rail_open(show_left)
	_top_bar.set_right_rail_open(show_right)
	_top_bar.set_compact_mode(w < 1240.0)
	_queue_map_hud_insets()


func _on_toggle_tutorial() -> void:
	if _game_state == null or _tutorial_guide == null:
		return
	_tutorial_guide.toggle_from_toolbar(_game_state as Dictionary)


func _resolve_tutorial_target(key: String, destination: Dictionary) -> Variant:
	var tab: String = destination.get("tab", "")
	if not tab.is_empty() and tab != _active_tab: return _nav_buttons_by_id.get(tab)
	match key:
		"path": return _nav_summary_box.find_child("LordPath", true, false)
		"promote": return _empire_panel.find_child("AdvanceStage", true, false)
		"muster": return _military_panel.lesson_recruit_target()
		"research":
			var card := _tech_panel.find_child("Tech_" + str(destination.get("tech", "")), true, false)
			return card.find_child("Research", true, false) if card != null else null
		"move": return _hex_map_view.lesson_move_rect()
		"report": return _chronicle_panel.find_child("MonthReport", true, false)
		"end_month_btn": return _top_bar.get_end_month_button()
		"outpost", "district", "pending":
			if key == "pending": return _top_bar.get_end_month_button()
			if destination.hexId == _selected_hex_id:
				var button := _right_details.find_child("BuildOutpost" if key == "outpost" else "FoundDistrict", true, false) as Button
				if button != null and button.is_visible_in_tree() and not button.disabled: return button
				if key == "district": return _top_bar.get_end_month_button()
			return _hex_map_view.lesson_hex_rect(destination.hexId)
	if key.begins_with("Build_"): return _territory_panel.find_child(key, true, false)
	return null


func _on_start_fresh_campaign() -> void:
	if not _last_config.is_empty():
		var fresh := _last_config.duplicate(true)
		fresh["seed"] = (int(Time.get_unix_time_from_system()) ^ int(Time.get_ticks_usec())) & 0x7fffffff
		_on_start_game(fresh)
	else:
		_on_return_to_title()
