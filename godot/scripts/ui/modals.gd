class_name GameModals
extends Control

const Art = preload("res://scripts/ui/court_art.gd")

# ============================================================================
# 《黑铁领主》V0.3.1 全局弹窗控制器
# - EventModal：月度事件决断弹窗（含资源花费与兵力前置校验）
# - SettingsModal：分页存档保存/删除 + AI 史官配置与联通测试
# - EndingModal：4 结局碑文、核心战绩与重新开局/返回标题
# ============================================================================

signal event_choice_selected(choice_id: String)
signal save_to_slot_requested(slot_id: String)
signal load_slot_requested(slot_id: String)
signal delete_slot_requested(slot_id: String)
signal return_to_title_requested()
signal return_to_title_confirmed(save_first: bool)
signal quit_confirmed(save_first: bool)
signal start_fresh_campaign_requested()
signal ai_config_saved(config: Dictionary)
signal ai_connection_test_requested(config: Dictionary)
signal user_settings_previewed(settings: Dictionary)
signal user_settings_saved(settings: Dictionary)
signal sfx_test_requested()
signal settings_closed()
signal end_month_confirmed(skip_info: bool)
signal end_month_jump_requested(reminder: Dictionary)
signal mods_changed()
signal ai_key_cleared()
signal character_action_requested(action: Dictionary)

const EVENT_CATEGORY_META: Dictionary = {
	"economy": { "label": "经济与商贸", "variant": "bronze" },
	"military": { "label": "军务战报", "variant": "steel" },
	"politics": { "label": "政局暗流", "variant": "amber" },
	"diplomacy": { "label": "列强外交", "variant": "moss" },
	"empire": { "label": "帝国政务", "variant": "arcane" },
	"world": { "label": "世界浪潮", "variant": "rust" },
}

const ENDING_LABELS: Dictionary = {
	"world_hegemony_victory": "世界霸权统御胜利",
	"co_governance_victory": "列强共治秩序胜利",
	"nameless_defeat": "无名倾覆终局",
	"halt_defeat": "断嗣停止终局",
}

var _mods_open := false
var _provider: Callable
var _manager: RefCounted
var _mod_scroll: ScrollContainer
var _mod_message := ""
var _mod_failed := false
var _mod_apply_summary: Dictionary = {}
var _scrim: ColorRect
var _center: CenterContainer
var _host_box: PanelContainer

var _active_event: Variant = null
var _event_state: Dictionary = {}
var _battle_report: Variant = null
var _battle_expanded: bool = false
var _ending_state: Variant = null
var _settings_open: bool = false
var _settings_tab: String = "display"
var _now_playing := ""
var _music_label: Label
var _settings_game: Variant = null
var _settings_return_to_menu: bool = false
var _system_menu_open: bool = false
var _save_slots_open: bool = false
var _save_mode: String = "save"
var _pending_load_slot: String = ""
var _exit_confirm_mode: String = ""
var _saves: Array = []
var _saves_page: int = 0
var _ai_draft: Dictionary = {}
var _ai_security_meta: Dictionary = {}
var _show_api_key: bool = false
var _ai_testing: bool = false
var _ai_test_result: Variant = null
var _user_settings_saved: Dictionary = {}
var _user_settings_draft: Dictionary = {}
var _end_month_open: bool = false
var _council: Callable
var _end_month_reminders: Array = []
var _end_month_skip_info: bool = false
var _char_modal_id: String = ""
var _char_modal_state: Dictionary = {}
var _char_confirm_dismiss: bool = false
var _target_modal_size: Vector2 = Vector2(640, 420)


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	_scrim = ColorRect.new()
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.color = IronTheme.BG_SCRIM
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_scrim)

	_center = CenterContainer.new()
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_center)

	_host_box = PanelContainer.new()
	UiScaler.keep_minimum(_host_box)
	_use_iron_frame()
	_center.add_child(_host_box)


func show_council(build: Callable) -> void:
	_council = build
	_render_active()


func hide_council() -> void:
	if not _council.is_valid(): return
	_council = Callable()
	_render_active()


func is_council_open() -> bool:
	return _council.is_valid()


func has_active_modal() -> bool:
	if _council.is_valid(): return true
	return _mods_open or _settings_open or _system_menu_open or _save_slots_open or not _exit_confirm_mode.is_empty() or _end_month_open or not _char_modal_id.is_empty() or _battle_report != null or _ending_state != null or _active_event != null


func show_character(char_id: String, state: Dictionary) -> void:
	_char_modal_id = char_id
	_char_modal_state = state
	_char_confirm_dismiss = false
	_render_active()


func refresh_character(state: Dictionary) -> void:
	if _char_modal_id.is_empty():
		return
	_char_modal_state = state
	var found := false
	for c_var in state.get("roster", []):
		if c_var is Dictionary and str((c_var as Dictionary).get("id", "")) == _char_modal_id:
			found = true
			break
	if not found:
		hide_character()
		return
	_render_active()


func hide_character() -> void:
	_char_modal_id = ""
	_char_modal_state = {}
	_char_confirm_dismiss = false
	_render_active()


func is_character_open() -> bool:
	return not _char_modal_id.is_empty()


func show_event(event_data: Dictionary, state: Dictionary) -> void:
	_active_event = event_data
	_event_state = state
	_render_active()


func hide_event() -> void:
	_active_event = null
	_event_state = {}
	_render_active()


func show_battle_report(report: Dictionary) -> void:
	_battle_report = report.duplicate(true)
	_battle_expanded = false
	_render_active()


func hide_battle_report() -> void:
	_battle_report = null
	_battle_expanded = false
	_render_active()


func show_ending(state: Dictionary) -> void:
	_ending_state = state
	_render_active()


func hide_ending() -> void:
	_ending_state = null
	_render_active()


func show_system_menu(current_game: Variant, saves: Array, ai_config: Dictionary, user_settings: Dictionary = {}, ai_security_meta: Dictionary = {}) -> void:
	_map_key_capture = ""
	_system_menu_open = true
	_settings_open = false
	_save_slots_open = false
	_exit_confirm_mode = ""
	_pending_load_slot = ""
	_settings_game = current_game if current_game is Dictionary and not current_game.is_empty() else null
	_saves = saves
	_saves_page = 0
	_ai_draft = ai_config.duplicate(true)
	_ai_security_meta = ai_security_meta.duplicate(true)
	_user_settings_saved = UserSettings.sanitize_settings(user_settings)
	_user_settings_draft = _user_settings_saved.duplicate(true)
	_render_active()


func hide_system_menu() -> void:
	_system_menu_open = false
	_exit_confirm_mode = ""
	_pending_load_slot = ""
	_render_active()


func show_save_slots(mode: String, current_game: Variant, saves: Array, ai_config: Dictionary = {}, user_settings: Dictionary = {}, ai_security_meta: Dictionary = {}) -> void:
	_map_key_capture = ""
	_save_mode = mode if mode in ["save", "load"] else "save"
	_save_slots_open = true
	_system_menu_open = false
	_settings_open = false
	_exit_confirm_mode = ""
	_pending_load_slot = ""
	_settings_game = current_game if current_game is Dictionary and not current_game.is_empty() else null
	_saves = saves
	_saves_page = 0
	_ai_draft = ai_config.duplicate(true)
	_ai_security_meta = ai_security_meta.duplicate(true)
	_user_settings_saved = UserSettings.sanitize_settings(user_settings)
	_user_settings_draft = _user_settings_saved.duplicate(true)
	_render_active()


func show_settings(initial_tab: String, current_game: Variant, saves: Array, ai_config: Dictionary, user_settings: Dictionary = {}, ai_security_meta: Dictionary = {}, return_to_menu: bool = false) -> void:
	_map_key_capture = ""
	_settings_open = true
	_system_menu_open = false
	_save_slots_open = false
	_exit_confirm_mode = ""
	_settings_game = current_game if current_game is Dictionary and not current_game.is_empty() else null
	_settings_return_to_menu = return_to_menu and _settings_game != null
	_settings_tab = initial_tab if initial_tab in ["display", "shortcuts", "ai", "music"] else "display"
	_saves = saves
	_saves_page = 0
	_ai_draft = ai_config.duplicate(true)
	_ai_security_meta = ai_security_meta.duplicate(true)
	_ai_testing = false
	_ai_test_result = null
	_user_settings_saved = UserSettings.sanitize_settings(user_settings)
	_user_settings_draft = _user_settings_saved.duplicate(true)
	_render_active()


func refresh_ai_state(ai_config: Dictionary, ai_security_meta: Dictionary) -> void:
	_ai_draft = ai_config.duplicate(true)
	_ai_security_meta = ai_security_meta.duplicate(true)
	if _settings_open and _settings_tab == "ai":
		_render_active()


func refresh_saves(saves: Array) -> void:
	_saves = saves
	if _save_slots_open:
		_refresh_save_tab.call_deferred()


func _refresh_save_tab() -> void:
	if _save_slots_open:
		_render_active()


func set_ai_test_result(ok: bool, message: String) -> void:
	_ai_testing = false
	_ai_test_result = { "ok": ok, "message": message }
	if _settings_open and _settings_tab == "ai":
		_render_active()


func hide_settings() -> void:
	var was_open := _settings_open
	_map_key_capture = ""
	_settings_open = false
	_system_menu_open = false
	_save_slots_open = false
	_exit_confirm_mode = ""
	_pending_load_slot = ""
	_settings_return_to_menu = false
	_ai_testing = false
	if was_open and not _user_settings_saved.is_empty():
		user_settings_previewed.emit(_user_settings_saved.duplicate(true))
	_render_active()


func show_end_month_confirm(reminders: Array, skip_info_default: bool = false) -> void:
	_end_month_open = true
	_end_month_reminders = reminders.duplicate(true)
	_end_month_skip_info = skip_info_default
	_render_active()


func hide_end_month_confirm() -> void:
	_end_month_open = false
	_end_month_reminders = []
	_render_active()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _host_box != null and visible:
		_apply_host_size(_target_modal_size.x, _target_modal_size.y)


func _apply_host_size(target_w: float, target_h: float) -> void:
	_target_modal_size = Vector2(target_w, target_h)
	if _host_box == null:
		return
	# 弹窗尺寸按 100% 书写，在这里换算成实际像素并限制在窗口内。
	var wanted := Vector2(IronTheme.px(target_w), IronTheme.px(target_h))
	var vp := get_viewport_rect().size
	if vp.x > 0.0 and vp.y > 0.0:
		var margin := IronTheme.px(36.0)
		wanted.x = minf(wanted.x, maxf(360.0, vp.x - margin))
		wanted.y = minf(wanted.y, maxf(280.0, vp.y - margin))
	_host_box.custom_minimum_size = wanted


# 界面倍率变化后由主场景调用，已打开的弹窗按新倍率重新定尺寸。
func refresh_scale() -> void:
	if visible:
		_apply_host_size(_target_modal_size.x, _target_modal_size.y)
		if _settings_open and OS.get_name() == "macOS":
			_refresh_display_status(_host_box.find_child("DisplayRenderStatus", true, false) as Label)


func _use_iron_frame() -> void:
	_host_box.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER_STRONG, 6, 1, 18, 15))


# 战报、事件和结局是阅读内容，用浅色纸面。
func _use_paper_frame() -> void:
	_host_box.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.PAPER, IronTheme.PAPER_EDGE, 3, 1, 22, 18))


func _render_active() -> void:
	if _host_box == null:
		return
	IronTheme.clear_children(_host_box)

	if _mods_open:
		visible = true
		_apply_host_size(800, 580)
		_use_iron_frame()
		_build_mods()
	elif not _exit_confirm_mode.is_empty():
		visible = true
		_apply_host_size(460, 200)
		_use_iron_frame()
		_build_exit_confirm_modal()
	elif _system_menu_open:
		visible = true
		_apply_host_size(360, 480)
		_host_box.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		_build_system_menu_modal()
	elif _save_slots_open:
		visible = true
		_apply_host_size(720, 520)
		_use_iron_frame()
		_build_save_slots_modal()
	elif _settings_open:
		visible = true
		_apply_host_size(720, 520)
		_use_iron_frame()
		_build_settings_modal()
	elif _end_month_open:
		visible = true
		_apply_host_size(640, 420)
		_use_iron_frame()
		_build_end_month_modal()
	elif not _char_modal_id.is_empty():
		visible = true
		_apply_host_size(680, 540)
		_use_iron_frame()
		_build_character_modal()
	elif _battle_report != null:
		visible = true
		_apply_host_size(680, 560 if _battle_expanded else 400)
		_use_paper_frame()
		_build_battle_report_modal(_battle_report as Dictionary)
		IronTheme.to_paper(_host_box)
	elif _ending_state != null:
		visible = true
		_apply_host_size(720, 480)
		_use_paper_frame()
		_build_ending_modal(_ending_state as Dictionary)
		IronTheme.to_paper(_host_box)
	elif _active_event != null:
		visible = true
		_apply_host_size(640, 460)
		_use_paper_frame()
		_build_event_modal(_active_event as Dictionary, _event_state)
		IronTheme.to_paper(_host_box)
	elif _council.is_valid():
		visible = true
		_apply_host_size(680, 500)
		_use_iron_frame()
		_council.call(_host_box)
	else:
		visible = false


# ── EventModal ───────────────────────────────────────────────────────────────
func _build_event_modal(ev: Dictionary, state: Dictionary) -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_host_box.add_child(root)

	var cat := str(ev.get("category", "world"))
	var meta: Dictionary = EVENT_CATEGORY_META.get(cat, { "label": "领地事件", "variant": "bronze" })

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	root.add_child(head)
	head.add_child(Art.event_scene(ev))
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_theme_constant_override("separation", 8)
	head.add_child(heading)
	var tag_row := HBoxContainer.new()
	tag_row.add_theme_constant_override("separation", 6)
	tag_row.add_child(IronTheme.make_badge(str(meta["label"]), str(meta["variant"])))
	tag_row.add_child(IronTheme.make_badge(str(ev.get("seasonTag", ""))))
	heading.add_child(tag_row)

	heading.add_child(IronTheme.make_label(str(ev.get("title", "月度事件")), 18, IronTheme.BRONZE_BRIGHT, true, true))
	root.add_child(HSeparator.new())

	var desc_panel := PanelContainer.new()
	desc_panel.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PARCHMENT, IronTheme.BORDER, 5, 1, 12, 10))
	var description := str(ev.get("description", ""))
	if ev.get("id") == "egg_four_spirits_council":
		description = CharacterInteractions.display_spirit_names(description)
	desc_panel.add_child(IronTheme.make_label(description, 13, IronTheme.INK_BODY, false, true))
	root.add_child(desc_panel)

	var army_size := MilitaryEngine.get_total_army_size(state, "player")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 220)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var choices_v := VBoxContainer.new()
	choices_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices_v.add_theme_constant_override("separation", 8)
	scroll.add_child(choices_v)

	for c_var in ev.get("choices", []):
		var ch: Dictionary = c_var
		var cid := str(ch.get("id", ""))
		var cost: Dictionary = ch.get("cost", {}) if (ch.has("cost") and typeof(ch["cost"]) == TYPE_DICTIONARY) else {}
		var req_army := int(ch.get("requiresMinArmySize", 0))
		var block_reason := _get_choice_block_reason(cost, req_army, state, army_size)
		var disabled := not block_reason.is_empty()

		var c_panel := PanelContainer.new()
		c_panel.add_theme_stylebox_override("panel", IronTheme.make_box(
			IronTheme.BG_VOID if disabled else IronTheme.BG_INSET,
			IronTheme.BORDER_SUBTLE if disabled else IronTheme.BORDER_STRONG,
			5,
			1,
			10,
			8
		))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		c_panel.add_child(cv)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		var lbl := IronTheme.make_label(str(ch.get("label", "")), 13, IronTheme.INK_MUTED if disabled else IronTheme.INK_PRIMARY, true, true)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(lbl)

		var btn := Button.new()
		btn.text = "决断"
		btn.disabled = disabled
		IronTheme.style_button(btn, "primary", true)
		btn.pressed.connect(func() -> void: event_choice_selected.emit(cid))
		top.add_child(btn)
		cv.add_child(top)

		var req_flow := HFlowContainer.new()
		req_flow.add_theme_constant_override("h_separation", 5)
		for rk in cost.keys():
			var need := float(cost[rk])
			if need > 0.0:
				req_flow.add_child(IronTheme.make_badge("耗 %d %s" % [int(ceil(need)), IronTheme.res_short(str(rk))], "bronze"))
		if req_army > 0:
			req_flow.add_child(IronTheme.make_badge("需军力 ≥ %d" % req_army, "steel"))
		if disabled:
			req_flow.add_child(IronTheme.make_badge(block_reason, "rust"))
		if req_flow.get_child_count() > 0:
			cv.add_child(req_flow)
		else:
			req_flow.free()

		cv.add_child(IronTheme.make_label(str(ch.get("hint", "")), 11, IronTheme.INK_SECONDARY, false, true))
		choices_v.add_child(c_panel)


func _get_choice_block_reason(cost: Dictionary, req_army: int, state: Dictionary, army_size: int) -> String:
	var resources: Dictionary = state.get("resources", {})
	for rk in cost.keys():
		var need := float(cost[rk])
		if need > 0.0 and float(resources.get(rk, 0.0)) < need:
			return "%s不足（需 %d）" % [IronTheme.res_short(str(rk)), int(ceil(need))]
	if req_army > 0 and army_size < req_army:
		return "兵力不足（需 %d 人，当前 %d 人）" % [req_army, army_size]
	return ""


# ── BattleReportModal ────────────────────────────────────────────────────────
func _build_battle_report_modal(report: Dictionary) -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	_host_box.add_child(root)

	var head := HBoxContainer.new()
	var r_kind := str(report.get("kind", "battle"))
	head.add_theme_constant_override("separation", 12)
	head.add_child(Art.scene(Art.REPORTS.get(r_kind, Art.Scene.BATTLE), 108))
	var modal_title := "占领消息 · %s" % str(report.get("hexName", "")) if r_kind == "occupation" else ("边境袭警战报 · %s" % BattleReportLore.outcome_title(report) if r_kind == "raid" else "战报 · %s" % BattleReportLore.outcome_title(report))
	var title := IronTheme.make_label(modal_title, 17, IronTheme.BRONZE_BRIGHT, true, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var btn_x := Button.new()
	btn_x.text = "关闭 ✕"
	btn_x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	IronTheme.style_button(btn_x, "ghost", true)
	btn_x.pressed.connect(hide_battle_report)
	head.add_child(btn_x)
	root.add_child(head)
	btn_x.grab_focus()

	var tags := HFlowContainer.new()
	tags.add_theme_constant_override("h_separation", 6)
	var badge_info := BattleReportLore.outcome_badge(report)
	tags.add_child(IronTheme.make_badge(str(badge_info["text"]), str(badge_info["variant"])))
	if str(report.get("kind", "battle")) == "occupation":
		tags.add_child(IronTheme.make_badge("占领消息", "steel"))
	tags.add_child(IronTheme.make_badge("%d年%d月 · 第 %d 月" % [
		int(report.get("year", 1952)),
		int(report.get("month", 3)),
		int(report.get("turn", 1)),
	]))
	tags.add_child(IronTheme.make_badge(str(report.get("hexName", "")), "bronze"))
	var t_key := str(report.get("terrain", ""))
	if not t_key.is_empty():
		tags.add_child(IronTheme.make_badge(str(WorldLore.TERRAIN_LABELS.get(t_key, t_key)), "steel"))
	root.add_child(tags)
	root.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)

	var summary := PanelContainer.new()
	summary.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PARCHMENT, IronTheme.BRONZE_BORDER, 5, 1, 12, 10))
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 7)
	summary.add_child(sv)
	sv.add_child(_battle_field("战果", BattleReportLore.outcome_title(report), IronTheme.INK_PRIMARY))
	if r_kind == "naval":
		for side: Dictionary in [report.attacker, report.defenders[0]]:
			if side.get("type") == "battery":
				sv.add_child(_battle_field(side.legionName, str(report.summary)))
				continue
			sv.add_child(_battle_field(side.legionName, BattleReportLore.naval_losses(side)))
	elif r_kind == "raid":
		sv.add_child(_battle_field("战况详情", BattleReportLore.summary_line(report)))
	else:
		sv.add_child(_battle_field("攻方总损失", BattleReportLore.attacker_loss_line(report)))
		sv.add_child(_battle_field("守方总损失", "\n".join(BattleReportLore.defender_loss_lines(report))))
	if r_kind != "naval": sv.add_child(_battle_field("领地归属", BattleReportLore.ownership_line(report)))
	body.add_child(summary)

	var btn_toggle := Button.new()
	btn_toggle.text = "收起明细 ▴" if _battle_expanded else "展开明细 ▾"
	IronTheme.style_button(btn_toggle, "default", true)
	btn_toggle.pressed.connect(func() -> void:
		_battle_expanded = not _battle_expanded
		_render_active()
	)
	body.add_child(btn_toggle)

	if not _battle_expanded:
		return

	var detail := PanelContainer.new()
	detail.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BORDER, 5, 1, 12, 10))
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 9)
	detail.add_child(dv)
	body.add_child(detail)

	if r_kind == "naval":
		dv.add_child(_battle_detail_block("交战经过", report.phases))
		for side: Dictionary in [report.attacker, report.defenders[0]]:
			if side.get("type") == "battery": continue
			var lines := [
				"%s · 船体共损伤 %d 点%s" % [NavalOps.TACTICS[side.tactic], side.damage, " · 欠费，火力降低 25%" if side.unpaid else ""],
				"舰数 %d → %d · 运力 %d → %d" % [side.shipsBefore, side.shipsAfter, side.capacityBefore, side.capacityAfter],
				"随军 %d 人 · %s" % [side.startSize, BattleReportLore.unit_loss_text(side)]
			]
			for army: Dictionary in side.passengers:
				lines.append("%s · 阵亡 %d 人，余 %d 人" % [army.name, army.before - army.remaining, army.remaining])
			dv.add_child(_battle_detail_block("%s · %s" % [side.ownerName, side.legionName], lines))
		return

	var attacker: Dictionary = report.get("attacker", {})
	var att_size := int(attacker.get("startSize", 0))
	var att_remain := maxi(0, att_size - int(attacker.get("lossTotal", 0)))
	var att_status := "全军覆没" if (not bool(attacker.get("survived", true)) and att_size > 0) else "余部 %d 人" % att_remain
	var att_lines: Array = [
		"参战兵力：%d 人" % att_size,
		"各兵种损失：%s" % BattleReportLore.unit_loss_text(attacker),
		"士气变化：%s" % BattleReportLore.morale_text(attacker),
		"战后状态：%s" % att_status,
	]
	if bool(attacker.get("isJoint", false)) and attacker.get("participatingLegions", []) is Array:
		for p_var in attacker.get("participatingLegions", []):
			if p_var is Dictionary:
				var p: Dictionary = p_var
				var p_st := "余%d" % maxi(0, int(p.get("startSize", 0)) - int(p.get("lossTotal", 0))) if bool(p.get("survived", true)) else "覆灭"
				att_lines.append("  · %s：%d人（损%d，%s）" % [str(p.get("legionName", "")), int(p.get("startSize", 0)), int(p.get("lossTotal", 0)), p_st])
	dv.add_child(_battle_detail_block("攻方军团 · %s（%s）" % [
		str(attacker.get("legionName", "")),
		str(attacker.get("ownerName", "")),
	], att_lines))

	var defenders: Array = report.get("defenders", [])
	if defenders.is_empty():
		dv.add_child(_battle_detail_block("守方", ["无守方，未发生交锋。"]))
	else:
		for d_var in defenders:
			var d: Dictionary = d_var
			if str(d.get("type", "")) == "garrison":
				var g_status := "溃散" if bool(d.get("destroyed", false)) else "坚守"
				dv.add_child(_battle_detail_block("守方 · 本地守军（%s）" % str(d.get("ownerName", "")), [
					"编制：本地守军（无野战编制）",
					"兵力与伤亡：无野战编制，不计入野战伤亡",
					"战况：%s" % g_status,
				]))
			else:
				var d_size := int(d.get("startSize", 0))
				var d_remain := maxi(0, d_size - int(d.get("lossTotal", 0)))
				var d_status := "守住阵地"
				if bool(d.get("destroyed", false)):
					d_status = "覆灭"
				elif bool(d.get("retreated", false)):
					d_status = "败退"
				dv.add_child(_battle_detail_block("守方军团 · %s（%s）" % [
					str(d.get("legionName", "")),
					str(d.get("ownerName", "")),
				], [
					"参战兵力：%d 人" % d_size,
					"各兵种损失：%s" % BattleReportLore.unit_loss_text(d),
					"士气变化：%s" % BattleReportLore.morale_text(d),
					"战后状态：%s（余 %d 人）" % [d_status, d_remain],
				]))

	dv.add_child(HSeparator.new())
	dv.add_child(IronTheme.make_label("本次实际生效的修正", 13, IronTheme.BRONZE_BRIGHT, true))
	var engagements: Array = report.get("engagements", [])
	if engagements.is_empty():
		dv.add_child(IronTheme.make_label("未发生交锋，无生效修正。", 12, IronTheme.INK_SECONDARY, false, true))
	else:
		for i in range(engagements.size()):
			var eng: Dictionary = engagements[i]
			dv.add_child(IronTheme.make_label(BattleReportLore.engagement_heading(eng, i), 12, IronTheme.INK_PRIMARY, true, true))
			dv.add_child(IronTheme.make_label(BattleReportLore.engagement_power_line(eng), 12, IronTheme.BRONZE_BRIGHT, false, true))
			for line in BattleReportLore.modifier_lines(eng):
				dv.add_child(IronTheme.make_label("· %s" % str(line), 12, IronTheme.INK_BODY, false, true))


func _battle_field(key: String, value: String, value_color: Color = IronTheme.INK_BODY) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.add_child(IronTheme.make_label(key, 11, IronTheme.INK_MUTED))
	box.add_child(IronTheme.make_label(value, 13, value_color, false, true))
	return box


func _battle_detail_block(title: String, lines: Array) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.add_child(IronTheme.make_label(title, 12, IronTheme.BRONZE_BRIGHT, true, true))
	for line in lines:
		box.add_child(IronTheme.make_label(str(line), 12, IronTheme.INK_BODY, false, true))
	return box


# ── SystemMenu / ExitConfirm / SaveSlots ─────────────────────────────────────
func _build_system_menu_modal() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 0)
	_host_box.add_child(root)

	var btn_resume := Button.new()
	btn_resume.name = "SystemMenuResume"
	btn_resume.text = "返回游戏"
	btn_resume.custom_minimum_size = Vector2(0, 54)
	btn_resume.add_theme_font_override("font", IronTheme.get_font(true))
	btn_resume.set_meta("_iron_base_font_size", IronTheme.TYPE_TITLE)
	btn_resume.add_theme_font_size_override("font_size", IronTheme.scaled_font_size(IronTheme.TYPE_TITLE))
	btn_resume.add_theme_stylebox_override("normal", IronTheme.make_box(IronTheme.BG_ELEVATED, IronTheme.BRONZE_BRIGHT, 5, 2, 16, 10))
	btn_resume.add_theme_stylebox_override("hover", IronTheme.make_box(IronTheme.BRONZE_SUBTLE, IronTheme.BRONZE_BRIGHT, 5, 2, 16, 10))
	btn_resume.add_theme_stylebox_override("pressed", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BRONZE, 5, 2, 16, 10))
	btn_resume.add_theme_stylebox_override("focus", IronTheme.make_box(Color.TRANSPARENT, IronTheme.INK_PRIMARY, 5, 1, 16, 10))
	btn_resume.add_theme_color_override("font_color", IronTheme.BRONZE_BRIGHT)
	btn_resume.add_theme_color_override("font_hover_color", IronTheme.INK_PRIMARY)
	btn_resume.add_theme_color_override("font_pressed_color", IronTheme.BRONZE_BRIGHT)
	btn_resume.pressed.connect(hide_system_menu)
	root.add_child(btn_resume)

	var top_gap := Control.new()
	top_gap.custom_minimum_size = Vector2(0, 18)
	root.add_child(top_gap)

	var group := PanelContainer.new()
	group.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BORDER_STRONG, 6, 1, 10, 10))
	var group_v := VBoxContainer.new()
	group_v.add_theme_constant_override("separation", 7)
	group.add_child(group_v)
	root.add_child(group)
	_system_menu_button(group_v, "SystemMenuSave", "保存游戏", func() -> void:
		show_save_slots("save", _settings_game, _saves, _ai_draft, _user_settings_saved, _ai_security_meta)
	)
	_system_menu_button(group_v, "SystemMenuLoad", "载入游戏", func() -> void:
		show_save_slots("load", _settings_game, _saves, _ai_draft, _user_settings_saved, _ai_security_meta)
	)
	_system_menu_button(group_v, "SystemMenuSettings", "系统设置", func() -> void:
		show_settings("display", _settings_game, _saves, _ai_draft, _user_settings_saved, _ai_security_meta, true)
	)
	_system_menu_button(group_v, "SystemMenuReturnTitle", "返回主菜单", func() -> void:
		_exit_confirm_mode = "title"
		_render_active()
	)

	var bottom_gap := Control.new()
	bottom_gap.custom_minimum_size = Vector2(0, 20)
	root.add_child(bottom_gap)

	var quit_center := CenterContainer.new()
	var btn_quit := Button.new()
	btn_quit.name = "SystemMenuQuit"
	btn_quit.text = "退出游戏"
	btn_quit.custom_minimum_size = Vector2(190, 42)
	IronTheme.style_button(btn_quit, "danger", false)
	btn_quit.pressed.connect(func() -> void:
		_exit_confirm_mode = "quit"
		_render_active()
	)
	quit_center.add_child(btn_quit)
	root.add_child(quit_center)
	btn_resume.grab_focus()


func _system_menu_button(parent: Container, btn_name: String, caption: String, action: Callable) -> void:
	var btn := Button.new()
	btn.name = btn_name
	btn.text = caption
	btn.custom_minimum_size = Vector2(0, 42)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	IronTheme.style_button(btn, "default", false)
	btn.pressed.connect(action)
	parent.add_child(btn)


func _build_exit_confirm_modal() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	_host_box.add_child(root)
	var is_quit := _exit_confirm_mode == "quit"
	var target := "退出" if is_quit else "返回"
	root.add_child(IronTheme.make_label("退出游戏" if is_quit else "返回主菜单", 17, IronTheme.BRONZE_BRIGHT, true))
	var observing: bool = _settings_game is Dictionary and _settings_game.get("observer", false)
	root.add_child(IronTheme.make_label(
		"看海不会写入自动档案，以免覆盖你的战役。\n想留下这个世界，请先取消，再到系统菜单里保存到手动槽位。" if observing else
		"当前月份尚未推进回合，未结算的调整仅保存在内存中。\n可先写入自动档案再%s，或直接%s。" % [target, target],
		12,
		IronTheme.INK_BODY,
		false,
		true
	))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(spacer)
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 8)
	var btn_save := Button.new()
	btn_save.name = "ExitConfirmSave"
	btn_save.text = "保存至自动档案并%s" % target
	btn_save.visible = not observing
	IronTheme.style_button(btn_save, "primary", false)
	btn_save.pressed.connect(func() -> void:
		var save_first := true
		if is_quit:
			quit_confirmed.emit(save_first)
		else:
			return_to_title_confirmed.emit(save_first)
	)
	acts.add_child(btn_save)
	var btn_direct := Button.new()
	btn_direct.name = "ExitConfirmDirect"
	btn_direct.text = "直接%s" % target
	IronTheme.style_button(btn_direct, "danger", false)
	btn_direct.pressed.connect(func() -> void:
		var save_first := false
		if is_quit:
			quit_confirmed.emit(save_first)
		else:
			return_to_title_confirmed.emit(save_first)
	)
	acts.add_child(btn_direct)
	var btn_cancel := Button.new()
	btn_cancel.name = "ExitConfirmCancel"
	btn_cancel.text = "取消"
	IronTheme.style_button(btn_cancel, "ghost", false)
	btn_cancel.pressed.connect(func() -> void:
		_exit_confirm_mode = ""
		_render_active()
	)
	acts.add_child(btn_cancel)
	root.add_child(acts)
	btn_cancel.grab_focus()


func _build_save_slots_modal() -> void:
	_map_key_capture = ""
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_host_box.add_child(root)
	var head := HBoxContainer.new()
	var title := IronTheme.make_label("保存游戏" if _save_mode == "save" else "载入游戏", 17, IronTheme.BRONZE_BRIGHT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var btn_back := Button.new()
	btn_back.name = "SaveSlotsBack"
	btn_back.text = "返回菜单" if _settings_game != null else "关闭 ✕"
	IronTheme.style_button(btn_back, "ghost", true)
	btn_back.pressed.connect(_leave_save_slots)
	head.add_child(btn_back)
	root.add_child(head)
	root.add_child(IronTheme.make_label(
		"选择槽位保存当前领地档案。" if _save_mode == "save" else "选择要载入的档案；读取前会二次确认，当前未保存进度将被替换。",
		12,
		IronTheme.INK_SECONDARY,
		false,
		true
	))
	root.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	_build_saves_tab(body)
	btn_back.grab_focus()


func _leave_save_slots() -> void:
	_pending_load_slot = ""
	if _settings_game != null:
		_save_slots_open = false
		_system_menu_open = true
		_render_active()
	else:
		hide_settings()
		settings_closed.emit()


# ── SettingsModal ────────────────────────────────────────────────────────────
func _build_settings_modal() -> void:
	_map_key_capture = ""
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_host_box.add_child(root)

	# 标题栏
	var head := HBoxContainer.new()
	var title := IronTheme.make_label("系统设置" if _settings_game != null else "系统设置  ·  显示、音频与 AI 史官", 17, IronTheme.BRONZE_BRIGHT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var btn_x := Button.new()
	btn_x.text = "返回菜单" if _settings_return_to_menu else "关闭 ✕"
	IronTheme.style_button(btn_x, "ghost", true)
	btn_x.pressed.connect(func() -> void:
		if _settings_return_to_menu:
			_back_to_system_menu()
		else:
			hide_settings()
			settings_closed.emit()
	)
	head.add_child(btn_x)
	root.add_child(head)
	btn_x.grab_focus()

	# 页签切换
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	var b_disp := Button.new()
	b_disp.text = "显示与视听"
	IronTheme.style_button(b_disp, "selected" if _settings_tab == "display" else "ghost", false)
	b_disp.pressed.connect(func() -> void:
		_settings_tab = "display"
		_render_active.call_deferred()
	)
	tabs.add_child(b_disp)

	var b_keys := Button.new()
	b_keys.name = "ShortcutSettingsTab"
	b_keys.text = "按键"
	IronTheme.style_button(b_keys, "selected" if _settings_tab == "shortcuts" else "ghost", false)
	b_keys.pressed.connect(func() -> void:
		_settings_tab = "shortcuts"
		_render_active.call_deferred()
	)
	tabs.add_child(b_keys)

	var b_ai := Button.new()
	b_ai.text = "外部 AI 史官接口"
	IronTheme.style_button(b_ai, "selected" if _settings_tab == "ai" else "ghost", false)
	b_ai.pressed.connect(func() -> void:
		_settings_tab = "ai"
		_render_active.call_deferred()
	)
	tabs.add_child(b_ai)

	var b_music := Button.new()
	b_music.text = "配乐署名"
	IronTheme.style_button(b_music, "selected" if _settings_tab == "music" else "ghost", false)
	b_music.pressed.connect(func() -> void:
		_settings_tab = "music"
		_render_active.call_deferred()
	)
	tabs.add_child(b_music)
	root.add_child(tabs)
	root.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)

	if _settings_tab == "display":
		_build_display_audio_tab(body)
	elif _settings_tab == "shortcuts":
		_build_shortcuts_tab(body)
	elif _settings_tab == "music":
		_build_music_credits(body)
	else:
		_build_ai_tab(body)


func set_now_playing(title: String) -> void:
	_now_playing = title
	if is_instance_valid(_music_label):
		_music_label.text = "正在播放  ·  " + title if not title.is_empty() else ""


func _music_link(caption: String, url: String) -> LinkButton:
	var link := LinkButton.new()
	link.text = caption
	link.uri = url
	link.tooltip_text = "在浏览器中打开 " + url
	link.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	link.add_theme_font_override("font", IronTheme.get_font())
	link.set_meta("_iron_base_font_size", 13)
	link.add_theme_font_size_override("font_size", IronTheme.scaled_font_size(13))
	link.add_theme_color_override("font_color", IronTheme.BRONZE_BRIGHT)
	link.add_theme_color_override("font_hover_color", IronTheme.INK_PRIMARY)
	return link


func _build_music_credits(body: VBoxContainer) -> void:
	_music_label = IronTheme.make_label("", 12, IronTheme.MOSS_BRIGHT, true)
	set_now_playing(_now_playing)
	var credits := IronTheme.make_section("© Kevin MacLeod  ·  incompetech.com", _music_label)
	body.add_child(credits.panel)
	var list := GridContainer.new()
	list.columns = 3
	list.add_theme_constant_override("h_separation", 20)
	list.add_theme_constant_override("v_separation", 10)
	credits.body.add_child(list)
	var number := 1
	for track: Dictionary in DynamicScore.TRACKS.values():
		list.add_child(IronTheme.make_number("%02d" % number, 12, IronTheme.INK_SECONDARY))
		var title := _music_link(track.title, "https://incompetech.com/music/royalty-free/index.html?isrc=" + track.isrc)
		title.size_flags_horizontal = Control.SIZE_EXPAND
		list.add_child(title)
		var scene := IronTheme.make_label(track.scene, 12, IronTheme.INK_BODY)
		scene.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_child(scene)
		number += 1
	credits.body.add_child(HSeparator.new())
	credits.body.add_child(_music_link("Creative Commons 署名 4.0 国际（CC BY 4.0）", "https://creativecommons.org/licenses/by/4.0/"))
	credits.body.add_child(IronTheme.make_label("点击曲名可查看原作。七首录音均保留原文件，游戏播放时按场景选段、调节音量并交叉淡化。", 12, IronTheme.INK_SECONDARY, false, true))


func _back_to_system_menu() -> void:
	var was_open := _settings_open
	_map_key_capture = ""
	_settings_open = false
	_settings_return_to_menu = false
	_ai_testing = false
	if was_open and not _user_settings_saved.is_empty():
		user_settings_previewed.emit(_user_settings_saved.duplicate(true))
	_system_menu_open = _settings_game != null
	_render_active()


const MAP_SHORTCUT_ACTIONS := {
	"mapZoomIn": "放大地图",
	"mapZoomOut": "缩小地图",
	"mapResetView": "复位地图",
	"mapNextLegion": "下一待命军团",
}
var _map_key_capture := ""
var _map_swallowed_key := 0
var _map_shortcut_buttons: Dictionary = {}
var _map_shortcut_status: Label


func _build_shortcuts_tab(body: VBoxContainer) -> void:
	_map_shortcut_buttons.clear()
	body.add_child(IronTheme.make_label("自定义按键", 16, IronTheme.BRONZE_BRIGHT, true))
	body.add_child(IronTheme.make_label("WASD 或方向键平移地图，滚轮缩放。点击键位后按新键，重复键位会互换，Esc 取消。", 12, IronTheme.INK_SECONDARY, false, true))
	var slots := GridContainer.new()
	slots.columns = 2
	slots.add_theme_constant_override("h_separation", 18)
	for action: String in UserSettings.default_map_shortcuts():
		var quick := action.begins_with("mapForce")
		if quick and not slots.is_inside_tree():
			body.add_child(IronTheme.make_label("部队定位 · 先排军团，再排舰队。改键时自动保留 Alt。", 12, IronTheme.BRONZE_BRIGHT, false, true))
			body.add_child(slots)
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var label := "部队 " + action.trim_prefix("mapForce") if quick else str(MAP_SHORTCUT_ACTIONS[action])
		var title := IronTheme.make_label(label, 13, IronTheme.INK_PRIMARY)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)
		var key_button := Button.new()
		key_button.name = "Shortcut_" + action
		key_button.custom_minimum_size.x = 120.0
		key_button.tooltip_text = "点击后按下想绑定的键"
		IronTheme.style_button(key_button, "default", true)
		key_button.pressed.connect(_begin_map_key_capture.bind(action))
		row.add_child(key_button)
		if quick: slots.add_child(row)
		else: body.add_child(row)
		_map_shortcut_buttons[action] = key_button

	_map_shortcut_status = IronTheme.make_label("", 12, IronTheme.INK_SECONDARY, false, true)
	_map_shortcut_status.name = "MapShortcutStatus"
	body.add_child(_map_shortcut_status)
	_update_map_shortcut_buttons()

	var actions := HBoxContainer.new()
	var reset := Button.new()
	reset.name = "ResetMapShortcuts"
	reset.text = "恢复默认按键"
	IronTheme.style_button(reset, "ghost", false)
	reset.pressed.connect(func() -> void:
		_map_key_capture = ""
		_user_settings_draft["mapShortcuts"] = UserSettings.default_map_shortcuts()
		_update_map_shortcut_buttons("已恢复默认按键。应用并保存后生效。")
	)
	actions.add_child(reset)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	var save := Button.new()
	save.name = "SaveMapShortcuts"
	save.text = "应用并保存"
	IronTheme.style_button(save, "primary", false)
	save.pressed.connect(func() -> void:
		_map_key_capture = ""
		_user_settings_saved = UserSettings.sanitize_settings(_user_settings_draft)
		_user_settings_draft = _user_settings_saved.duplicate(true)
		_update_map_shortcut_buttons()
		user_settings_saved.emit(_user_settings_saved.duplicate(true))
	)
	actions.add_child(save)
	body.add_child(actions)


func _begin_map_key_capture(action: String) -> void:
	_map_key_capture = action
	_update_map_shortcut_buttons("按下要绑定的键，或按 Esc 取消。")


func _update_map_shortcut_buttons(message := "") -> void:
	var bindings := UserSettings.sanitize_map_shortcuts(_user_settings_draft.get("mapShortcuts"))
	for action: String in _map_shortcut_buttons:
		var button: Button = _map_shortcut_buttons[action]
		button.text = "等待按键…" if action == _map_key_capture else UserSettings.map_shortcut_label(int(bindings[action]))
	if is_instance_valid(_map_shortcut_status):
		_map_shortcut_status.text = message


func _handle_map_key_capture(event: InputEventKey) -> bool:
	var code := int(event.keycode)
	if _map_swallowed_key != 0 and code == _map_swallowed_key:
		if not event.pressed:
			_map_swallowed_key = 0
		elif not event.echo:
			# Focus changes can discard the previous release event.
			_map_swallowed_key = 0
		if not event.pressed or event.echo:
			return true
	if not _settings_open or _settings_tab != "shortcuts" or _map_key_capture.is_empty() or _mods_open or _end_month_open:
		return false
	if not event.pressed or event.echo:
		return true
	if code == KEY_ESCAPE:
		_map_swallowed_key = code
		_map_key_capture = ""
		_update_map_shortcut_buttons("已取消，键位未修改。")
		return true
	var quick := _map_key_capture.begins_with("mapForce")
	if event.ctrl_pressed or (event.alt_pressed and not quick) or event.meta_pressed or event.shift_pressed or not UserSettings.is_bindable_map_key(code):
		_update_map_shortcut_buttons("请选择一个不带组合键的可用按键，或按 Esc 取消。")
		return true
	var bindings := UserSettings.sanitize_map_shortcuts(_user_settings_draft.get("mapShortcuts"))
	var action := _map_key_capture
	_map_swallowed_key = code
	if quick: code |= KEY_MASK_ALT
	var old_key := int(bindings[action])
	var message := "键位已修改。应用并保存后生效。"
	if old_key == code:
		message = "键位未修改。"
	else:
		for other: String in bindings:
			if other != action and int(bindings[other]) == code:
				bindings[other] = old_key
				var caption := "部队 " + other.trim_prefix("mapForce") if quick else str(MAP_SHORTCUT_ACTIONS[other])
				message = "已与「%s」互换按键。应用并保存后生效。" % caption
				break
		bindings[action] = code
		_user_settings_draft["mapShortcuts"] = bindings
	_map_key_capture = ""
	_update_map_shortcut_buttons(message)
	return true

func _select_save_page(page: int) -> void:
	_saves_page = page
	_refresh_save_tab.call_deferred()


func _build_saves_tab(body: VBoxContainer) -> void:
	var summary_by_slot: Dictionary = {}
	for s_var in _saves:
		var s: Dictionary = s_var
		summary_by_slot[str(s.get("slotId", ""))] = s

	var in_game: bool = _settings_game is Dictionary and not _settings_game.is_empty()
	_saves_page = clampi(_saves_page, 0, SaveManager.page_count() - 1)
	var caption := "%s · 本地档案（已用 %d / %d 槽）" % [
		"保存" if _save_mode == "save" else "载入",
		summary_by_slot.size(),
		SaveManager.SLOT_IDS.size(),
	]
	body.add_child(IronTheme.make_save_pager(caption, summary_by_slot, _saves_page, _select_save_page))

	for slot_id in SaveManager.slots_for_page(_saves_page):
		var has_summary := summary_by_slot.has(slot_id)
		var summary: Dictionary = summary_by_slot.get(slot_id, {})
		var is_auto := slot_id == "autosave"
		var can_read := has_summary and not summary.has("outdated")

		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, Color.TRANSPARENT, 5, 0, 12, 9))
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 8)
		row.add_child(rh)

		var meta := VBoxContainer.new()
		meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta.add_theme_constant_override("separation", 3)

		var tline := HFlowContainer.new()
		tline.add_theme_constant_override("h_separation", 5)
		tline.add_child(IronTheme.make_label(IronTheme.slot_display_name(slot_id, true), 12, IronTheme.INK_PRIMARY, true))
		if has_summary:
			tline.add_child(IronTheme.make_label(str(summary.get("manorName", "")), 12, IronTheme.BRONZE_BRIGHT, true))
			var st_k := str(summary.get("stage", "manor_lord"))
			if not summary.get("observer", false):
				tline.add_child(IronTheme.make_label(str((WorldLore.STAGE_LORE.get(st_k, {}) as Dictionary).get("title", st_k)), 12, IronTheme.INK_SECONDARY))
			if summary.has("outdated"): tline.add_child(IronTheme.make_badge("版本过旧，无法读取", "rust"))
		else:
			tline.add_child(IronTheme.make_label("空槽位", 12, IronTheme.INK_MUTED))
		meta.add_child(tline)

		if has_summary:
			var m_num := int(summary.get("month", 3))
			var season_k := GameConstants.get_season_by_month(clampi(m_num, 1, 12))
			var r_k := str(summary.get("race", "human"))
			meta.add_child(IronTheme.make_label(
				"%s · %s · 第四纪元 %d年%d月（%s · 第 %d 月） · 保存于 %s" % [
					str((WorldLore.RACE_LORE.get(r_k, {}) as Dictionary).get("name", r_k)),
					str(summary.get("lordName", "")),
					int(summary.get("year", 1952)),
					m_num,
					str(WorldLore.SEASON_LABELS.get(season_k, season_k)),
					int(summary.get("turn", 1)),
					IronTheme.format_timestamp_ms(int(summary.get("updatedAt", 0))),
				],
				11,
				IronTheme.INK_SECONDARY,
				false,
				true
			))
		else:
			meta.add_child(IronTheme.make_label("此槽位尚未写入领地档案。", 11, IronTheme.INK_MUTED))
		rh.add_child(meta)

		var acts := HBoxContainer.new()
		acts.add_theme_constant_override("separation", 5)
		if _pending_load_slot == slot_id:
			var warn := IronTheme.make_label("读取将替换当前未保存进度", 12, IronTheme.RUST_BRIGHT, true)
			acts.add_child(warn)
			var btn_confirm := Button.new()
			btn_confirm.name = "ConfirmLoadSlot"
			btn_confirm.text = "确认读取"
			IronTheme.style_button(btn_confirm, "primary", true)
			btn_confirm.pressed.connect(func() -> void:
				_pending_load_slot = ""
				load_slot_requested.emit(slot_id)
			)
			acts.add_child(btn_confirm)
			var btn_cancel_load := Button.new()
			btn_cancel_load.text = "取消"
			IronTheme.style_button(btn_cancel_load, "ghost", true)
			btn_cancel_load.pressed.connect(func() -> void:
				_pending_load_slot = ""
				_render_active.call_deferred()
			)
			acts.add_child(btn_cancel_load)
		else:
			if can_read:
				var btn_load := Button.new()
				btn_load.name = "LoadSlot_" + slot_id
				btn_load.text = "读取"
				IronTheme.style_button(btn_load, "primary" if _save_mode == "load" else "default", true)
				btn_load.pressed.connect(func() -> void:
					_pending_load_slot = slot_id
					_render_active.call_deferred()
				)
				acts.add_child(btn_load)
			if in_game and not is_auto and _save_mode == "save":
				var btn_save := Button.new()
				btn_save.text = "覆盖保存" if has_summary else "保存至此"
				IronTheme.style_button(btn_save, "moss", true)
				btn_save.pressed.connect(save_to_slot_requested.emit.bind(slot_id))
				acts.add_child(btn_save)
			if has_summary:
				var btn_del := Button.new()
				btn_del.text = "删除"
				IronTheme.style_button(btn_del, "danger_quiet", true)
				btn_del.pressed.connect(delete_slot_requested.emit.bind(slot_id))
				acts.add_child(btn_del)
		rh.add_child(acts)
		body.add_child(row)

	if in_game:
		body.add_child(HSeparator.new())
		body.add_child(IronTheme.make_label("看海不写入「自动档案」，以免覆盖你的战役。想留下这个世界，请保存到手动槽位。" if _settings_game.get("observer", false) else "每月结算、事件决断与爵位晋升均会自动更新至「自动档案」；返回主菜单或退出游戏前会再次确认。", 11, IronTheme.INK_MUTED, false, true))


func _build_ai_tab(body: VBoxContainer) -> void:
	var chk := CheckBox.new()
	chk.text = "启用外部 OpenAI 兼容 AI 史官（月末异步润色，失败自动回退离线史官）"
	chk.button_pressed = bool(_ai_draft.get("enabled", false))
	chk.toggled.connect(func(p: bool) -> void: _ai_draft["enabled"] = p)
	body.add_child(chk)

	body.add_child(IronTheme.make_label("API Base URL（仅允许 http:// 或 https://）", 12, IronTheme.INK_SECONDARY))
	var url_in := LineEdit.new()
	url_in.text = str(_ai_draft.get("baseUrl", "https://api.deepseek.com/v1"))
	url_in.placeholder_text = "https://api.deepseek.com/v1"
	url_in.text_changed.connect(func(t: String) -> void: _ai_draft["baseUrl"] = t)
	body.add_child(url_in)

	var mid_grid := GridContainer.new()
	mid_grid.columns = 2
	mid_grid.add_theme_constant_override("h_separation", 10)
	body.add_child(mid_grid)

	var key_col := VBoxContainer.new()
	key_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key_col.add_child(IronTheme.make_label("API Key", 12, IronTheme.INK_SECONDARY))
	var key_row := HBoxContainer.new()
	key_row.add_theme_constant_override("separation", 4)
	var key_in := LineEdit.new()
	key_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key_in.secret = not _show_api_key
	key_in.text = str(_ai_draft.get("apiKey", ""))
	key_in.placeholder_text = "sk-..."
	key_in.text_changed.connect(func(t: String) -> void: _ai_draft["apiKey"] = t)
	key_row.add_child(key_in)
	var btn_eye := Button.new()
	btn_eye.text = "隐藏" if _show_api_key else "显示"
	IronTheme.style_button(btn_eye, "default", true)
	btn_eye.pressed.connect(func() -> void:
		_show_api_key = not _show_api_key
		_render_active()
	)
	key_row.add_child(btn_eye)
	var btn_clear_key := Button.new()
	btn_clear_key.text = "清除"
	IronTheme.style_button(btn_clear_key, "danger", true)
	btn_clear_key.pressed.connect(func() -> void:
		_ai_draft["apiKey"] = ""
		ai_key_cleared.emit()
	)
	key_row.add_child(btn_clear_key)
	key_col.add_child(key_row)
	mid_grid.add_child(key_col)

	var mod_col := VBoxContainer.new()
	mod_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mod_col.add_child(IronTheme.make_label("模型名称（Model）", 12, IronTheme.INK_SECONDARY))
	var mod_in := LineEdit.new()
	mod_in.text = str(_ai_draft.get("model", "deepseek-chat"))
	mod_in.placeholder_text = "deepseek-chat"
	mod_in.text_changed.connect(func(t: String) -> void: _ai_draft["model"] = t)
	mod_col.add_child(mod_in)
	mid_grid.add_child(mod_col)

	var sec_col := VBoxContainer.new()
	sec_col.add_theme_constant_override("separation", 4)
	sec_col.add_child(IronTheme.make_label("API Key 存储安全方式（严禁明文写入 ai_config.json）", 12, IronTheme.INK_SECONDARY))
	var mode_opt := OptionButton.new()
	mode_opt.add_item("仅本次会话保存（推荐，不落盘，退出即清除）", 0)
	var os_supported := bool(_ai_security_meta.get("osProtectedSupported", false))
	if os_supported:
		mode_opt.add_item("本机系统加密保存（Windows DPAPI，仅当前用户可解密）", 1)
	var cur_mode := str(_ai_draft.get("keyStorageMode", "session"))
	mode_opt.selected = 1 if (os_supported and cur_mode == "os_protected") else 0
	mode_opt.item_selected.connect(func(idx: int) -> void:
		_ai_draft["keyStorageMode"] = "os_protected" if (os_supported and idx == 1) else "session"
	)
	sec_col.add_child(mode_opt)

	var src := str(_ai_security_meta.get("apiKeySource", "none"))
	var migrated := bool(_ai_security_meta.get("migratedLegacyPlaintext", false))
	var sec_note := "当前状态：未填写密钥（支持设置环境变量 BLACK_IRON_LORD_AI_API_KEY）。"
	var sec_bg := IronTheme.BG_ELEVATED
	var sec_bd := IronTheme.BORDER_STRONG
	var sec_fg := IronTheme.INK_SECONDARY
	if migrated:
		sec_note = "安全迁移提示：已自动从旧版 ai_config.json 中清除明文 API Key，当前密钥仅在本次会话内存中有效。"
		sec_bg = IronTheme.MOSS_SUBTLE
		sec_bd = IronTheme.MOSS_BORDER
		sec_fg = IronTheme.MOSS_BRIGHT
	elif src == "os_protected":
		sec_note = "当前状态：密钥已通过 Windows DPAPI（CurrentUser）加密隔离存放于 user://ai_key.dpapi。"
		sec_bg = IronTheme.MOSS_SUBTLE
		sec_bd = IronTheme.MOSS_BORDER
		sec_fg = IronTheme.MOSS_BRIGHT
	elif src == "env":
		sec_note = "当前状态：密钥来自系统环境变量 BLACK_IRON_LORD_AI_API_KEY（不落盘）。"
	elif src == "session":
		sec_note = "当前状态：密钥仅存于本次会话内存，关闭游戏后自动清除，不会写入磁盘。"
	var sec_box := PanelContainer.new()
	sec_box.add_theme_stylebox_override("panel", IronTheme.make_box(sec_bg, sec_bd, 4, 1, 10, 6))
	sec_box.add_child(IronTheme.make_label(sec_note, 11, sec_fg, false, true))
	sec_col.add_child(sec_box)
	body.add_child(sec_col)

	body.add_child(IronTheme.make_label("史官文风备注", 12, IronTheme.INK_SECONDARY))
	var style_in := TextEdit.new()
	style_in.custom_minimum_size = Vector2(0, 74)
	style_in.text = str(_ai_draft.get("styleNote", ""))
	style_in.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	style_in.text_changed.connect(func() -> void: _ai_draft["styleNote"] = style_in.text)
	body.add_child(style_in)

	if _ai_test_result != null:
		var tr: Dictionary = _ai_test_result
		var ok := bool(tr.get("ok", false))
		var res_box := PanelContainer.new()
		res_box.add_theme_stylebox_override("panel", IronTheme.make_box(
			IronTheme.MOSS_SUBTLE if ok else IronTheme.RUST_SUBTLE,
			IronTheme.MOSS_BORDER if ok else IronTheme.RUST_BORDER,
			4,
			1,
			10,
			7
		))
		res_box.add_child(IronTheme.make_label(str(tr.get("message", "")), 12, IronTheme.MOSS_BRIGHT if ok else IronTheme.RUST_BRIGHT, false, true))
		body.add_child(res_box)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	var btn_test := Button.new()
	btn_test.text = "测试连通中..." if _ai_testing else "测试连接"
	btn_test.disabled = _ai_testing
	IronTheme.style_button(btn_test, "default", false)
	btn_test.pressed.connect(func() -> void:
		_ai_testing = true
		_ai_test_result = null
		_render_active()
		ai_connection_test_requested.emit(_ai_draft.duplicate(true))
	)
	btn_row.add_child(btn_test)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.add_child(sp)

	var btn_save_ai := Button.new()
	btn_save_ai.text = "保存配置"
	IronTheme.style_button(btn_save_ai, "primary", false)
	btn_save_ai.pressed.connect(func() -> void:
		ai_config_saved.emit(_ai_draft.duplicate(true))
	)
	btn_row.add_child(btn_save_ai)
	body.add_child(btn_row)


func _build_display_audio_tab(body: VBoxContainer) -> void:
	var disp_sec := IronTheme.make_section("画面与界面显示")
	var disp_body: VBoxContainer = disp_sec["body"]
	body.add_child(disp_sec["panel"])

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	disp_body.add_child(grid)

	# 窗口模式
	var wm_col := VBoxContainer.new()
	wm_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wm_col.add_child(IronTheme.make_label("显示模式", 12, IronTheme.INK_SECONDARY))
	var wm_opt := OptionButton.new()
	wm_opt.name = "DisplayWindowMode"
	var cur_wm := str(_user_settings_draft.get("windowMode", "windowed"))
	for i in range(UserSettings.WINDOW_MODES.size()):
		var mode_k: String = UserSettings.WINDOW_MODES[i]
		wm_opt.add_item(str(UserSettings.WINDOW_MODE_LABELS.get(mode_k, mode_k)), i)
		if mode_k == cur_wm:
			wm_opt.select(i)
	wm_col.add_child(wm_opt)
	grid.add_child(wm_col)

	# 窗口分辨率
	var res_col := VBoxContainer.new()
	res_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	res_col.add_child(IronTheme.make_label("窗口分辨率（仅窗口模式生效）", 12, IronTheme.INK_SECONDARY))
	var res_opt := OptionButton.new()
	res_opt.name = "DisplayResolution"
	var cur_res := str(_user_settings_draft.get("resolution", "1360x860"))
	for i in range(UserSettings.RESOLUTIONS.size()):
		var r_str: String = UserSettings.RESOLUTIONS[i]
		var suffix := "（2K/QHD）" if r_str == "2560x1440" else ("（4K/UHD）" if r_str == "3840x2160" else "")
		res_opt.add_item(r_str.replace("x", " × ") + suffix, i)
		if r_str == cur_res:
			res_opt.select(i)
	res_opt.disabled = cur_wm != "windowed"
	res_opt.item_selected.connect(func(idx: int) -> void:
		_user_settings_draft["resolution"] = UserSettings.RESOLUTIONS[idx]
	)
	wm_opt.item_selected.connect(func(idx: int) -> void:
		var next_wm: String = UserSettings.WINDOW_MODES[idx]
		_user_settings_draft["windowMode"] = next_wm
		res_opt.disabled = next_wm != "windowed"
	)
	res_col.add_child(res_opt)
	grid.add_child(res_col)

	# 界面缩放
	var scale_col := VBoxContainer.new()
	scale_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scale_col.add_child(IronTheme.make_label("界面整体缩放", 12, IronTheme.INK_SECONDARY))
	var scale_opt := OptionButton.new()
	scale_opt.name = "DisplayUIScale"
	scale_opt.add_item("自动（随屏幕与窗口）" if OS.get_name() == "macOS" else "自动（随窗口分辨率）", 0)
	var auto_scale := bool(_user_settings_draft.get("autoUiScale", UserSettings.default_settings().get("autoUiScale", false)))
	var cur_scale := float(_user_settings_draft.get("uiScale", 1.0))
	var scales := UserSettings.ui_scales()
	for i in range(scales.size()):
		var sc: float = scales[i]
		scale_opt.add_item("%d%%" % int(round(sc * 100.0)), i + 1)
		if not auto_scale and absf(sc - cur_scale) < 0.02:
			scale_opt.select(i + 1)
	if auto_scale:
		scale_opt.select(0)
	scale_opt.item_selected.connect(func(idx: int) -> void:
		_user_settings_draft["autoUiScale"] = idx == 0
		if idx > 0:
			_user_settings_draft["uiScale"] = scales[idx - 1]
	)
	scale_col.add_child(scale_opt)
	grid.add_child(scale_col)

	# 字体大小
	var font_col := VBoxContainer.new()
	font_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	font_col.add_child(IronTheme.make_label("正文字体大小", 12, IronTheme.INK_SECONDARY))
	var font_opt := OptionButton.new()
	var cur_fs := str(_user_settings_draft.get("fontSize", "normal"))
	for i in range(UserSettings.FONT_SIZES.size()):
		var fk: String = UserSettings.FONT_SIZES[i]
		font_opt.add_item(str(UserSettings.FONT_SIZE_LABELS.get(fk, fk)), i)
		if fk == cur_fs:
			font_opt.select(i)
	font_opt.item_selected.connect(func(idx: int) -> void:
		_user_settings_draft["fontSize"] = UserSettings.FONT_SIZES[idx]
	)
	font_col.add_child(font_opt)
	grid.add_child(font_col)

	var display_status := IronTheme.make_label("", 12, IronTheme.INK_SECONDARY, false, true)
	display_status.name = "DisplayRenderStatus"
	disp_body.add_child(display_status)
	var display_window := get_window()
	var refresh_display_status := _refresh_display_status.bind(display_status)
	refresh_display_status.call()
	display_window.size_changed.connect(refresh_display_status)
	display_status.tree_exiting.connect(func() -> void:
		if is_instance_valid(display_window) and display_window.size_changed.is_connected(refresh_display_status):
			display_window.size_changed.disconnect(refresh_display_status)
	)
	disp_body.add_child(IronTheme.make_label("无边框与独占全屏跟随系统的显示分辨率。窗口较小时会限制界面放大，避免内容被裁切。", 11, IronTheme.INK_SECONDARY, false, true))

	# 音频与音量区
	var aud_sec := IronTheme.make_section("音频与音量控制")
	var aud_body: VBoxContainer = aud_sec["body"]
	body.add_child(aud_sec["panel"])

	var mute_chk := CheckBox.new()
	mute_chk.text = "全局静音（关闭全部配乐、四季环境音与音效）"
	mute_chk.button_pressed = bool(_user_settings_draft.get("muted", false))
	mute_chk.toggled.connect(func(pressed: bool) -> void:
		_user_settings_draft["muted"] = pressed
		user_settings_previewed.emit(_user_settings_draft.duplicate(true))
	)
	aud_body.add_child(mute_chk)

	var sliders_spec := [
		{ "key": "masterVolume", "label": "主音量" },
		{ "key": "bgmVolume", "label": "动态配乐（BGM）" },
		{ "key": "ambientVolume", "label": "四季环境音" },
		{ "key": "sfxVolume", "label": "界面与战斗音效" },
	]
	for spec_var in sliders_spec:
		var spec: Dictionary = spec_var
		var key := str(spec["key"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var lbl := IronTheme.make_label(str(spec["label"]), 12, IronTheme.INK_BODY)
		lbl.custom_minimum_size = Vector2(140, 0)
		row.add_child(lbl)

		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 100.0
		slider.step = 1.0
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cur_pct := int(round(float(_user_settings_draft.get(key, 0.8)) * 100.0))
		slider.value = float(cur_pct)
		row.add_child(slider)

		var val_lbl := IronTheme.make_label("%d%%" % cur_pct, 12, IronTheme.BRONZE_BRIGHT, true)
		val_lbl.custom_minimum_size = Vector2(46, 0)
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(val_lbl)

		slider.value_changed.connect(func(v: float) -> void:
			var pct := int(round(v))
			val_lbl.text = "%d%%" % pct
			_user_settings_draft[key] = clampf(v / 100.0, 0.0, 1.0)
			user_settings_previewed.emit(_user_settings_draft.duplicate(true))
		)
		aud_body.add_child(row)

	var audio_hint := IronTheme.make_label("在 user://audio/ 下按原目录放置同名 .mp3、.ogg 或 .wav 文件即可替换内置音频。", 11, IronTheme.INK_MUTED, false, true)
	aud_body.add_child(audio_hint)

	# 底部操作行
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 8)
	var btn_test_sfx := Button.new()
	btn_test_sfx.text = "试听音效"
	IronTheme.style_button(btn_test_sfx, "default", false)
	btn_test_sfx.pressed.connect(func() -> void: sfx_test_requested.emit())
	act_row.add_child(btn_test_sfx)

	var btn_reset := Button.new()
	btn_reset.text = "恢复默认"
	IronTheme.style_button(btn_reset, "ghost", false)
	btn_reset.pressed.connect(func() -> void:
		_user_settings_draft = UserSettings.default_settings()
		user_settings_previewed.emit(_user_settings_draft.duplicate(true))
		_render_active.call_deferred()
	)
	act_row.add_child(btn_reset)

	var sp_act := Control.new()
	sp_act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_row.add_child(sp_act)

	var btn_apply := Button.new()
	btn_apply.name = "ApplyDisplaySettings"
	btn_apply.text = "应用并保存"
	IronTheme.style_button(btn_apply, "primary", false)
	btn_apply.pressed.connect(func() -> void:
		_user_settings_saved = UserSettings.sanitize_settings(_user_settings_draft)
		_user_settings_draft = _user_settings_saved.duplicate(true)
		user_settings_saved.emit(_user_settings_saved.duplicate(true))
		refresh_display_status.call_deferred()
	)
	act_row.add_child(btn_apply)
	body.add_child(act_row)


# ── EndingModal ──────────────────────────────────────────────────────────────
func _refresh_display_status(caption: Label) -> void:
	if not is_instance_valid(caption) or not is_inside_tree():
		return
	var window := get_window()
	caption.text = "当前画面：%d × %d  ·  实际界面缩放：%d%%" % [window.size.x, window.size.y, roundi(IronTheme.ui_scale * 100.0)]


func _build_ending_modal(state: Dictionary) -> void:
	var ending_var: Variant = state.get("ending", null)
	if typeof(ending_var) != TYPE_DICTIONARY:
		return
	var ending: Dictionary = ending_var
	var etype := str(ending.get("type", "nameless_defeat"))
	var is_victory := etype == "world_hegemony_victory" or etype == "co_governance_victory"
	var emonth := int(ending.get("month", state.get("month", 3)))
	var season_k := GameConstants.get_season_by_month(clampi(emonth, 1, 12))
	var empire: Dictionary = state.get("empire", {})
	var realm_title := str(empire.get("empireName", "")) if (bool(empire.get("established", false)) and not str(empire.get("empireName", "")).is_empty()) else str(state.get("manorName", ""))
	var race_k := str(state.get("race", "human"))
	var stage_k := str(state.get("stage", "manor_lord"))

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_host_box.add_child(root)

	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", IronTheme.make_box(
		IronTheme.BRONZE_SUBTLE if is_victory else IronTheme.RUST_SUBTLE,
		IronTheme.BRONZE_BORDER if is_victory else IronTheme.RUST_BORDER,
		5,
		1,
		12,
		10
	))
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 5)
	var btags := HFlowContainer.new()
	btags.add_theme_constant_override("h_separation", 6)
	btags.add_child(IronTheme.make_badge(str(ENDING_LABELS.get(etype, etype)), "bronze" if is_victory else "rust"))
	btags.add_child(IronTheme.make_badge("第四纪元 %d年%d月（%s）· 历经 %d 月" % [
		int(ending.get("year", 1952)),
		emonth,
		str(WorldLore.SEASON_LABELS.get(season_k, season_k)),
		int(ending.get("turn", 1)),
	]))
	bv.add_child(btags)
	bv.add_child(IronTheme.make_label(str(ending.get("title", "纪元终章")), 20, IronTheme.BRONZE_BRIGHT if is_victory else IronTheme.RUST_BRIGHT, true, true))
	bv.add_child(IronTheme.make_label("%s · %s · %s（%s）" % [
		realm_title,
		str((WorldLore.RACE_LORE.get(race_k, {}) as Dictionary).get("name", race_k)),
		str(state.get("lordName", "")),
		str((WorldLore.STAGE_LORE.get(stage_k, {}) as Dictionary).get("title", stage_k)),
	], 12, IronTheme.INK_SECONDARY))
	banner.add_child(bv)
	root.add_child(banner)

	# 四格终局战绩
	var owned_hexes := 0
	for h_var in state.get("hexes", []):
		if str((h_var as Dictionary).get("ownerId", "")) == "player":
			owned_hexes += 1
	var pop: Dictionary = state.get("population", {})
	var total_pop := int(pop.get("civilians", 0)) + int(pop.get("military", 0))

	var sgrid := GridContainer.new()
	sgrid.columns = 4
	sgrid.add_theme_constant_override("h_separation", 8)
	sgrid.add_child(_make_end_stat("统御月数", "%d 月" % int(ending.get("turn", 1))))
	sgrid.add_child(_make_end_stat("掌控领土", "%d 格 / %d 区" % [owned_hexes, (state.get("districts", []) as Array).size()]))
	sgrid.add_child(_make_end_stat("终局人口", "%d" % total_pop))
	sgrid.add_child(_make_end_stat("霸权 / 信誉", "%d%% · %s" % [int(empire.get("hegemonyScore", 0)), IronTheme.fmt_signed(float(state.get("reputation", 0)))]))
	root.add_child(sgrid)

	# 碑文正文
	var ep_scroll := ScrollContainer.new()
	ep_scroll.custom_minimum_size = Vector2(0, 170)
	ep_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ep_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(ep_scroll)

	var ep_panel := PanelContainer.new()
	ep_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ep_panel.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PARCHMENT, IronTheme.BORDER, 5, 1, 14, 12))
	ep_scroll.add_child(ep_panel)

	var ep_v := VBoxContainer.new()
	ep_v.add_theme_constant_override("separation", 8)
	ep_panel.add_child(ep_v)
	var ep_raw := str(ending.get("epilogue", ""))
	for para in ep_raw.split("\n\n", false):
		var trimmed := para.strip_edges()
		if not trimmed.is_empty():
			ep_v.add_child(IronTheme.make_label(trimmed, 13, IronTheme.INK_BODY, false, true))

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)

	var btn_title := Button.new()
	btn_title.text = "返回标题与存档"
	IronTheme.style_button(btn_title, "default", false)
	btn_title.pressed.connect(func() -> void: return_to_title_requested.emit())
	foot.add_child(btn_title)

	var btn_new := Button.new()
	btn_new.text = "开启新局"
	IronTheme.style_button(btn_new, "primary", false)
	btn_new.pressed.connect(func() -> void: start_fresh_campaign_requested.emit())
	foot.add_child(btn_new)
	root.add_child(foot)


func _make_end_stat(title: String, val: String) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, Color.TRANSPARENT, 4, 0, 12, 7))
	var vb := VBoxContainer.new()
	vb.add_child(IronTheme.make_label(title, 10, IronTheme.INK_MUTED))
	vb.add_child(IronTheme.make_label(val, 14, IronTheme.INK_PRIMARY, true))
	pc.add_child(vb)
	return pc


func _input(event: InputEvent) -> void:
	if event is InputEventKey and _handle_map_key_capture(event as InputEventKey):
		get_viewport().set_input_as_handled()
		return
	if not event.is_action_pressed("ui_cancel"):
		return
	if _battle_report != null and _council.is_valid():
		get_viewport().set_input_as_handled()
		hide_battle_report()
		return
	if _council.is_valid() and (_host_box.has_node("CouncilDesk") or _host_box.has_node("CampaignJournal")):
		get_viewport().set_input_as_handled()
		hide_council()
		return
	if _mods_open:
		get_viewport().set_input_as_handled()
		_close_mods()
		return
	if _end_month_open:
		get_viewport().set_input_as_handled()
		hide_end_month_confirm()
		return
	if not _exit_confirm_mode.is_empty():
		get_viewport().set_input_as_handled()
		_exit_confirm_mode = ""
		_render_active()
		return
	if not _pending_load_slot.is_empty():
		get_viewport().set_input_as_handled()
		_pending_load_slot = ""
		_render_active()
		return
	if _system_menu_open:
		get_viewport().set_input_as_handled()
		hide_system_menu()
		return
	if _save_slots_open:
		get_viewport().set_input_as_handled()
		_leave_save_slots()
		return
	if _settings_open:
		get_viewport().set_input_as_handled()
		if _settings_return_to_menu:
			_back_to_system_menu()
		else:
			hide_settings()
			settings_closed.emit()


func show_mods(provider: Callable) -> void:
	_provider = provider
	_mods_open = true
	_mod_message = ""
	_mod_failed = false
	_render_active()


func _close_mods() -> void:
	_mods_open = false
	_mod_scroll = null
	_render_active()


func _mod_button(row: Container, caption: String, action: Callable, style := "default") -> Button:
	var button := Button.new()
	button.text = caption
	IronTheme.style_button(button,style)
	button.pressed.connect(action)
	row.add_child(button)
	return button


func set_mod_apply_summary(summary: Dictionary) -> void:
	_mod_apply_summary = summary.duplicate(true)
	if _mods_open:
		_render_active()


func _mod_action(method: String, args: Array, success: String) -> void:
	var result: Dictionary = _manager.callv(method,args)
	_mod_failed = not result.get("ok",false)
	_mod_message = str(result.get("error","操作失败")) if _mod_failed else success
	if not _mod_failed:
		mods_changed.emit()
	var offset := _mod_scroll.scroll_vertical
	_render_active()
	_mod_scroll.set_deferred("scroll_vertical",offset)


func _open_mod_dir() -> void:
	var path := str(_manager.call("get_user_mods_dir"))
	if path.is_empty() or OS.shell_open(path) != OK:
		_mod_failed = true
		_mod_message = "无法打开目录，请检查 user://mods/ 的访问权限。"
		_render_active()


func _build_mods() -> void:
	_manager = _provider.call()
	var mods: Array = _manager.call("scan_mods") if _manager else []
	var active: Dictionary = _manager.call("collect_active_overrides") if _manager else {}
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation",12)
	_host_box.add_child(root)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation",14)
	root.add_child(head)
	head.add_child(IronTheme.make_label("模组管理器",21,IronTheme.BRONZE_BRIGHT,true))
	head.add_child(IronTheme.make_badge("已启用 %d / %d" % [active.get("activeModIds",[]).size(),mods.size()],"bronze"))
	var b_cnt := (_mod_apply_summary.get("balanceKeys", []) as Array).size()
	var e_cnt := int(_mod_apply_summary.get("eventsApplied", 0)) + int(_mod_apply_summary.get("eventsReplaced", 0))
	var l_cnt := (_mod_apply_summary.get("loreKeys", []) as Array).size()
	if b_cnt + e_cnt + l_cnt > 0:
		head.add_child(IronTheme.make_badge("已生效：数值 %d · 事件 %d · 文案 %d" % [b_cnt, e_cnt, l_cnt], "moss"))
	head.add_spacer(false)
	_mod_button(head,"关闭",_close_mods,"ghost").grab_focus()
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation",10)
	root.add_child(bar)
	_mod_button(bar,"打开 Mod 目录",_open_mod_dir).disabled = _manager == null
	_mod_button(bar,"生成示例 Mod",_mod_action.bind("create_sample_mod",[],"示例已生成，请在列表中查看。"),"primary").disabled = _manager == null
	_mod_button(bar,"重新扫描",func():
		_mod_message = "已重新扫描本地目录并同步覆盖。"
		_mod_failed = false
		mods_changed.emit()
		_render_active()
	)
	if not _mod_message.is_empty():
		root.add_child(IronTheme.make_label(_mod_message,13,IronTheme.RUST_BRIGHT if _mod_failed else IronTheme.MOSS_BRIGHT,false,true))
	root.add_child(HSeparator.new())
	_mod_scroll = ScrollContainer.new()
	_mod_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_mod_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(_mod_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.size_flags_vertical = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",9)
	_mod_scroll.add_child(list)
	for warning in active.get("warnings",[]):
		list.add_child(IronTheme.make_label("覆盖文件警告 · "+str(warning),13,IronTheme.RUST_BRIGHT,false,true))
	for apply_warn in _mod_apply_summary.get("applyWarnings", []):
		list.add_child(IronTheme.make_label("覆盖应用警告 · " + str(apply_warn), 13, IronTheme.RUST_BRIGHT, false, true))
	if mods.is_empty():
		list.alignment = BoxContainer.ALIGNMENT_CENTER
		var empty := IronTheme.make_label("尚未发现模组" if _manager else "模组服务尚未就绪",19,IronTheme.BRONZE_BRIGHT,true)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(empty)
		var note := IronTheme.make_label("生成示例，或将模组文件夹放入 Mod 目录后重新扫描。" if _manager else "服务安装完成后，请点击「重新扫描」。",14,IronTheme.INK_SECONDARY)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(note)
	for item in mods:
		_add_mod_row(list,item)
	var guide := IronTheme.make_section("JSON 接入   ·   user://mods/<id>/mod.json")
	root.add_child(guide.panel)
	guide.body.add_child(IronTheme.make_label('{"id":"annals","name":"编年史","version":"1.0","author":"A","description":"纪事","minGameVersion":"0.3.1","hooks":["lore"]}',12,IronTheme.INK_BODY,false,true))
	guide.body.add_child(IronTheme.make_label("Hook 可选 lore、events、balance、ui_theme。前三项可在同目录提供对应的 <hook>_override.json。",12,IronTheme.INK_SECONDARY,false,true))


func _add_mod_row(list: VBoxContainer, item: Dictionary) -> void:
	var valid := bool(item.valid)
	var enabled := valid and bool(item.enabled)
	var card := PanelContainer.new()
	var rim := IronTheme.RUST_BORDER if not valid else (IronTheme.BRONZE_BORDER if enabled else IronTheme.BORDER_STRONG)
	card.add_theme_stylebox_override("panel",IronTheme.make_box(IronTheme.BG_ELEVATED,rim,3,1,14,12))
	card.tooltip_text = str(item.path)
	list.add_child(card)
	var col := VBoxContainer.new()
	card.add_child(col)
	var row := HBoxContainer.new()
	col.add_child(row)
	var title := IronTheme.make_label(str(item.name),16,IronTheme.INK_PRIMARY,true,true)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(title)
	var toggle := CheckButton.new()
	toggle.text = "损坏" if not valid else ("已启用" if enabled else "已停用")
	toggle.disabled = not valid
	toggle.button_pressed = enabled
	toggle.toggled.connect(func(value: bool):
		_mod_action("set_mod_enabled",[item.id,value],"模组启用状态已保存。")
	)
	row.add_child(toggle)
	col.add_child(IronTheme.make_label("版本 %s   /   %s   ·   %s   ·   %s" % [item.version,item.author,item.id,"用户目录" if item.source=="user" else "本地目录"],12,IronTheme.INK_SECONDARY,false,true))
	if not str(item.description).is_empty():
		col.add_child(IronTheme.make_label(str(item.description),13,IronTheme.INK_BODY,false,true))
	if not valid:
		col.add_child(IronTheme.make_label("无法启用 · "+str(item.error),13,IronTheme.RUST_BRIGHT,false,true))
	var hooks := HFlowContainer.new()
	col.add_child(hooks)
	for hook in item.hooks:
		hooks.add_child(IronTheme.make_badge(str(hook),"steel"))


# ── EndMonthConfirmModal ──────────────────────────────────────────────────────
func _build_end_month_modal() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_host_box.add_child(root)

	var head := HBoxContainer.new()
	var title := IronTheme.make_label("推进下月前，还有这些事", 17, IronTheme.BRONZE_BRIGHT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var btn_x := Button.new()
	btn_x.text = "取消 ✕"
	IronTheme.style_button(btn_x, "ghost", true)
	btn_x.pressed.connect(hide_end_month_confirm)
	head.add_child(btn_x)
	root.add_child(head)

	root.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 210)
	root.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 7)
	scroll.add_child(list)

	var tab_labels := {
		"map": "前往地图",
		"territory": "前往领地",
		"exchange": "前往交易所",
		"military": "前往军团",
		"research": "前往科技",
		"empire": "前往帝国",
	}

	for item_var in _end_month_reminders:
		var item: Dictionary = item_var
		var sev := str(item.get("severity", "info"))
		if list.get_child_count() > 0:
			list.add_child(HSeparator.new())
		var ch := HBoxContainer.new()
		ch.add_theme_constant_override("separation", 10)

		var cv := VBoxContainer.new()
		cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cv.add_theme_constant_override("separation", 3)
		var top_r := HBoxContainer.new()
		top_r.add_theme_constant_override("separation", 7)
		var glyph := IronTheme.SeverityGlyph.new()
		glyph.severity = sev
		glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_r.add_child(glyph)
		var title_lbl := IronTheme.make_label(str(item.get("title", "")), IronTheme.TYPE_HEADING, IronTheme.INK_PRIMARY if sev == "info" else IronTheme.severity_color(sev), true, true)
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_r.add_child(title_lbl)
		cv.add_child(top_r)
		cv.add_child(IronTheme.make_label(str(item.get("detail", "")), IronTheme.TYPE_SECONDARY, IronTheme.INK_SECONDARY, false, true))
		ch.add_child(cv)

		var tab_id := str(item.get("tab", ""))
		if not tab_id.is_empty():
			var btn_go := Button.new()
			btn_go.text = str(tab_labels.get(tab_id, "前往处理"))
			match item.get("id"):
				"unused_mobility": btn_go.text = "定位军团"
				"idle_build_slot": btn_go.text = "打开建筑蓝图"
			btn_go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			IronTheme.style_button(btn_go, "default", true)
			btn_go.pressed.connect(func() -> void:
				hide_end_month_confirm()
				end_month_jump_requested.emit(item)
			)
			ch.add_child(btn_go)

		list.add_child(ch)

	root.add_child(HSeparator.new())
	var skip_chk := CheckBox.new()
	skip_chk.text = "本局忽略常规待办（仍提醒缺粮、亏空、魔材不足等风险）"
	skip_chk.button_pressed = _end_month_skip_info
	skip_chk.toggled.connect(func(p: bool) -> void: _end_month_skip_info = p)
	root.add_child(skip_chk)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)

	var btn_cancel := Button.new()
	btn_cancel.text = "取消返回"
	IronTheme.style_button(btn_cancel, "default", false)
	btn_cancel.pressed.connect(hide_end_month_confirm)
	foot.add_child(btn_cancel)

	var btn_confirm := Button.new()
	btn_confirm.text = "确认推进下月 ▶"
	IronTheme.style_button(btn_confirm, "primary", false)
	btn_confirm.pressed.connect(func() -> void:
		var skip := _end_month_skip_info
		hide_end_month_confirm()
		end_month_confirmed.emit(skip)
	)
	foot.add_child(btn_confirm)
	root.add_child(foot)
	btn_confirm.call_deferred("grab_focus")


# ── CharacterModal（纯文字内庭召见）────────────────────────────────────────────
func _build_character_modal() -> void:
	var roster: Array = _char_modal_state.get("roster", [])
	var ch := {}
	for c_var in roster:
		if c_var is Dictionary and str((c_var as Dictionary).get("id", "")) == _char_modal_id:
			ch = c_var as Dictionary
			break
	if ch.is_empty():
		hide_character()
		return

	var cid := str(ch.get("id", ""))
	var role_key := str(ch.get("role", "steward"))
	var role_lbl := str(MilitaryPanel.ROLE_LABELS.get(role_key, "封臣"))
	var is_egg := CharacterInteractions.is_easter_egg(ch)
	var aff := CharacterInteractions.get_affinity(ch)
	var bond := CharacterInteractions.get_bond_info(aff)
	var inj := int(ch.get("injuredMonthsLeft", 0))
	var turn := int(_char_modal_state.get("turn", 1))
	var duty := CharacterInteractions.get_officer_assignment(cid, _char_modal_state)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	_host_box.add_child(root)

	# 顶栏：姓名 · 头衔 + 徽章 + 关闭按钮
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.add_child(Art.character(ch, 72))
	var title_lbl := IronTheme.make_label("%s · %s" % [str(ch.get("name", "")), str(ch.get("title", ""))], 17, IronTheme.BRONZE_BRIGHT, true, true)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_lbl)
	head.add_child(IronTheme.make_badge(role_lbl, "steel"))
	if is_egg:
		head.add_child(IronTheme.make_badge("隐世奇才", "arcane"))
	var btn_close := Button.new()
	btn_close.text = "关闭 ✕"
	btn_close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	IronTheme.style_button(btn_close, "ghost", true)
	btn_close.pressed.connect(hide_character)
	head.add_child(btn_close)
	root.add_child(head)

	# 属性与信赖摘要行
	var stat_flow := HFlowContainer.new()
	stat_flow.add_theme_constant_override("h_separation", 14)
	stat_flow.add_theme_constant_override("v_separation", 4)
	for fact in ["统率 %d" % int(ch.get("command", 0)), "内政 %d" % int(ch.get("stewardship", 0)), "外交 %d" % int(ch.get("diplomacy", 0))]:
		stat_flow.add_child(IronTheme.make_label(fact, 13, IronTheme.INK_PRIMARY, true))
	stat_flow.add_child(IronTheme.make_label("俸 %d 金/月 · %s" % [int(ch.get("upkeepGold", 0)), duty], 12, IronTheme.INK_SECONDARY))
	var aff_badge := IronTheme.make_badge("信赖 %d/100 · %s" % [aff, str(bond["label"])], str(bond["variant"]))
	aff_badge.tooltip_text = "信赖达到 70 晋升心腹重臣：任军团主将额外 +5% 战力，任行省总督额外提升政绩"
	stat_flow.add_child(aff_badge)
	if inj > 0:
		stat_flow.add_child(IronTheme.make_badge("负伤余 %d 月" % inj, "rust"))
	root.add_child(stat_flow)

	# 滚动主体
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.custom_minimum_size = Vector2(0, 260)
	root.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)

	# 档案与特质（纯文字）
	var bio_box := PanelContainer.new()
	bio_box.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, Color.TRANSPARENT, 5, 0, 12, 9))
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 4)
	var bio := str(ch.get("bio", ""))
	if cid == CharacterInteractions.FOUR_SPIRITS:
		bio = CharacterInteractions.display_spirit_names(bio)
	if not bio.is_empty():
		bv.add_child(IronTheme.make_label(bio, 12, IronTheme.INK_BODY, false, true))
	var trait_str := str(ch.get("trait", ""))
	if not trait_str.is_empty():
		bv.add_child(IronTheme.make_label("特质：%s" % trait_str, 11, IronTheme.BRONZE_BRIGHT, false, true))
	if cid == "egg_char_suethekitten":
		var fp := CharacterInteractions.get_fox_compendium_progress(_char_modal_state)
		bv.add_child(IronTheme.make_label(str(fp["summary"]), 11, IronTheme.MOSS_BRIGHT if bool(fp["ready"]) else IronTheme.INK_SECONDARY, false, true))
	elif cid == "egg_char_xiaolin":
		var has_sue := CharacterInteractions.has_roster_id(_char_modal_state, "egg_char_suethekitten")
		var bond_txt := "父女同庭：养父 Suethekitten 在册，《北陆雪狐图鉴》绘录进度 +2 页" if has_sue else "寻父牵挂：若养父 Suethekitten 同入内庭，可解锁父女羁绊政令"
		bv.add_child(IronTheme.make_label(bond_txt, 11, IronTheme.MOSS_BRIGHT if has_sue else IronTheme.INK_SECONDARY, false, true))
	elif cid == CharacterInteractions.FOUR_SPIRITS:
		bv.add_child(IronTheme.make_label("点名后各自冷却 %d 个月。同月派满四人会触发魔能过载，全员多休 1 个月。商路套利和圆桌另计。" % CharacterInteractions.SPIRIT_COOLDOWN, 11, IronTheme.INK_SECONDARY, false, true))
	elif cid == "egg_char_yusang":
		var ys := CharacterInteractions.get_yusang_status(ch, _char_modal_state)
		bv.add_child(IronTheme.make_label(str(ys["summary"]), 11, IronTheme.RUST_BRIGHT if bool(ys["overloaded"]) else IronTheme.MOSS_BRIGHT, false, true))
	bio_box.add_child(bv)
	body.add_child(bio_box)

	# 内庭对白框
	var quote_box := PanelContainer.new()
	quote_box.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PARCHMENT, Color.TRANSPARENT, 5, 0, 12, 9))
	var qv := VBoxContainer.new()
	qv.add_theme_constant_override("separation", 3)
	qv.add_child(IronTheme.make_label("内庭对白", 11, IronTheme.BRONZE_BRIGHT, true))
	var dialogue := CharacterInteractions.display_spirit_names(str(ch.get("lastDialogue", "")))
	if dialogue.is_empty():
		dialogue = CharacterInteractions.build_greeting(ch, _char_modal_state)
	qv.add_child(IronTheme.make_label(dialogue, 12, IronTheme.INK_PRIMARY, false, true))
	quote_box.add_child(qv)
	body.add_child(quote_box)

	# 1. 询策闲谈 + 疗伤
	var talk_row := HFlowContainer.new()
	talk_row.add_theme_constant_override("h_separation", 8)
	talk_row.add_theme_constant_override("v_separation", 6)
	var talked_this_turn := int(ch.get("lastTalkTurn", 0)) >= turn
	var btn_talk := Button.new()
	btn_talk.text = "本月已叙话" if talked_this_turn else "询策闲谈（信赖 +4）"
	btn_talk.disabled = talked_this_turn
	IronTheme.style_button(btn_talk, "primary" if not talked_this_turn else "default", true)
	btn_talk.pressed.connect(func() -> void:
		character_action_requested.emit({ "type": "CHARACTER_INTERACT", "characterId": cid, "kind": "talk" })
	)
	talk_row.add_child(btn_talk)

	if inj > 0:
		var can_heal := IronTheme.can_afford(_char_modal_state, CharacterInteractions.GIFT_HEAL_COST)
		var btn_heal := Button.new()
		btn_heal.text = "赐药疗伤（4药·15金，伤期 -2 月）"
		btn_heal.disabled = not can_heal
		IronTheme.style_button(btn_heal, "moss", true)
		btn_heal.pressed.connect(func() -> void:
			character_action_requested.emit({ "type": "CHARACTER_INTERACT", "characterId": cid, "kind": "heal" })
		)
		talk_row.add_child(btn_heal)
	body.add_child(talk_row)

	# 2. 赏赐赠礼
	var gifted_this_turn := int(ch.get("lastGiftTurn", 0)) >= turn
	body.add_child(IronTheme.make_label("赏赐赠礼%s" % ("（本月已赠）" if gifted_this_turn else ""), 12, IronTheme.BRONZE_BRIGHT, true))
	var gift_flow := HFlowContainer.new()
	gift_flow.add_theme_constant_override("h_separation", 6)
	gift_flow.add_theme_constant_override("v_separation", 6)
	for g_var in CharacterInteractions.get_gift_options(ch):
		var g: Dictionary = g_var
		var gid := str(g.get("id", ""))
		var gcost: Dictionary = g.get("cost", {})
		var star := "★ " if bool(g.get("isFavorite", false)) else ""
		var btn_g := Button.new()
		btn_g.text = "%s%s（%s · 信赖 +%d）" % [star, str(g.get("label", "")), IronTheme.format_cost(gcost), int(g.get("affinityGain", 8))]
		btn_g.disabled = gifted_this_turn or not IronTheme.can_afford(_char_modal_state, gcost)
		IronTheme.style_button(btn_g, "moss" if bool(g.get("isFavorite", false)) else "default", true)
		btn_g.pressed.connect(func() -> void:
			character_action_requested.emit({ "type": "CHARACTER_INTERACT", "characterId": cid, "kind": "gift", "giftId": gid })
		)
		gift_flow.add_child(btn_g)
	body.add_child(gift_flow)

	# 3. 差事与专属政令
	var is_four := cid == CharacterInteractions.FOUR_SPIRITS
	var heading := "差事与专属政令"
	var warn_overload := false
	if is_four:
		var spirits := CharacterInteractions.four_spirit_status(ch, turn)
		heading += "　·　本月已点名 %d/4" % spirits.assigned
		if spirits.overloadLeft > 0:
			heading += "　·　魔能过载，%d 个月后恢复" % spirits.overloadLeft
		elif spirits.assigned == 3 and spirits.ready == 1:
			warn_overload = true
			heading += "　·　再点名一人，全员冷却延长 1 个月"
	else:
		var shared_left := maxi(0, int(ch.get("missionCooldownUntil", 0)) - turn)
		if shared_left > 0:
			heading += "（冷却中，余 %d 月）" % shared_left
	body.add_child(IronTheme.make_label(heading, 12, IronTheme.RUST_BRIGHT if warn_overload else IronTheme.BRONZE_BRIGHT, true, true))
	var seen_evts: Array = _char_modal_state.get("seenEventIds", [])
	for m_var in CharacterInteractions.get_mission_options(ch, _char_modal_state):
		var m: Dictionary = m_var
		var mid := str(m.get("id", ""))
		var mcost: Dictionary = m.get("cost", {})
		var cd_len := int(m.get("cooldownMonths", 0))
		var cd_left := CharacterInteractions.mission_cooldown_left(ch, mid, turn)
		var locked_reason := ""
		if inj > 0 and mid != "egg_yusang_recharge":
			locked_reason = "负伤静养中"
		elif cd_len > 0 and cd_left > 0:
			locked_reason = "冷却余 %d 月" % cd_left
		elif m.has("requiresMinAffinity") and aff < int(m["requiresMinAffinity"]):
			locked_reason = "需信赖 %d" % int(m["requiresMinAffinity"])
		elif m.has("requiresDragonOrAffinity"):
			var met_dr := seen_evts.has("flag:chain_dragon_covenant") or seen_evts.has("flag:chain_dragon_iron") or seen_evts.has("flag:chain_dragon_truth")
			if not met_dr and aff < int(m["requiresDragonOrAffinity"]):
				locked_reason = "需遇龙使或信赖 %d" % int(m["requiresDragonOrAffinity"])
		elif m.has("requiresFoxOrAffinity"):
			var fp2 := CharacterInteractions.get_fox_compendium_progress(_char_modal_state)
			if not bool(fp2["ready"]) and aff < int(m["requiresFoxOrAffinity"]):
				locked_reason = "需图鉴9页或信赖 %d" % int(m["requiresFoxOrAffinity"])
		elif not IronTheme.can_afford(_char_modal_state, mcost):
			locked_reason = "资源不足"

		var mcard := PanelContainer.new()
		mcard.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, Color.TRANSPARENT, 4, 0, 12, 7))
		var mh := HBoxContainer.new()
		mh.add_theme_constant_override("separation", 8)
		mcard.add_child(mh)
		var mv := VBoxContainer.new()
		mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mv.add_theme_constant_override("separation", 2)
		mv.add_child(IronTheme.make_label(str(m.get("label", "")), 12, IronTheme.INK_PRIMARY, true, true))
		mv.add_child(IronTheme.make_label(str(m.get("desc", "")), 11, IronTheme.INK_SECONDARY, false, true))
		mh.add_child(mv)

		var btn_m := Button.new()
		btn_m.text = locked_reason if not locked_reason.is_empty() else "颁行"
		if locked_reason.is_empty() and mid in CharacterInteractions.SPIRIT_MISSIONS:
			btn_m.text = "点名（将过载）" if warn_overload else "点名"
		btn_m.disabled = not locked_reason.is_empty()
		btn_m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		IronTheme.style_button(btn_m, "bronze" if locked_reason.is_empty() else "default", true)
		btn_m.pressed.connect(func() -> void:
			character_action_requested.emit({ "type": "CHARACTER_INTERACT", "characterId": cid, "kind": "mission", "missionId": mid })
		)
		mh.add_child(btn_m)
		body.add_child(mcard)

	# 底部：礼送离任
	root.add_child(HSeparator.new())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	if _char_confirm_dismiss:
		var warning := IronTheme.make_label("确认礼送%s离任？将解除其军团与总督职务。" % str(ch.get("name", "")), 11, IronTheme.RUST_BRIGHT, false, true)
		warning.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(warning)
		var b_ok := Button.new()
		b_ok.text = "确认离任"
		IronTheme.style_button(b_ok, "danger", true)
		b_ok.pressed.connect(func() -> void:
			_char_confirm_dismiss = false
			character_action_requested.emit({ "type": "CHARACTER_INTERACT", "characterId": cid, "kind": "dismiss" })
		)
		foot.add_child(b_ok)
		var b_no := Button.new()
		b_no.text = "取消"
		IronTheme.style_button(b_no, "default", true)
		b_no.pressed.connect(func() -> void:
			_char_confirm_dismiss = false
			_render_active()
		)
		foot.add_child(b_no)
	else:
		var sp_f := Control.new()
		sp_f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(sp_f)
		var btn_dis := Button.new()
		btn_dis.text = "礼送离任"
		IronTheme.style_button(btn_dis, "ghost", true)
		btn_dis.pressed.connect(func() -> void:
			_char_confirm_dismiss = true
			_render_active()
		)
		foot.add_child(btn_dis)
	root.add_child(foot)
