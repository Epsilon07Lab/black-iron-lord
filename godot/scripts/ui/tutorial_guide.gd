class_name TutorialGuide
extends Control

# ============================================================================
# 《黑铁领主》非阻塞交互式新手教程引导浮层
# - 12 步核心引导：界面总览 → 开局路线 → 地图开疆 → 地图图层 → 殖民队与飞地 → 情报战报 → 领地建设 → 黑铁交易所
#   → 军团与继承人 → 外交晋升 → 推进下月 → 启程
# - 支持目标控件高亮脉冲框、智能防遮挡定位、标题栏拖拽、收起胶囊与跳过
# - 独立持久化于 user://tutorial_config.json（原子写入，不改动 GameState）
# ============================================================================

signal navigate_tab_requested(tab_id: String)
signal tutorial_completed()
signal tutorial_dismissed()
signal guide_state_changed(is_open: bool)
signal overlay_changed

const DEFAULT_CONFIG_PATH := "user://tutorial_config.json"
const CARD_WIDTH := 408.0
const CHRONICLE_SAFE_RIGHT := 324.0
const NAV_SAFE_LEFT := 194.0

const TAB_LABELS: Dictionary = {
	"map": "六边形地图",
	"territory": "领地与建设",
	"exchange": "黑铁交易所",
	"military": "军团与人物",
	"empire": "外交与帝国",
}

const STEPS: Array[Dictionary] = [
	{
		"id": "overview",
		"badge": "基础界面",
		"title": "认识战略案台与月度节奏",
		"body": "本作采用「无行动点（AP）」的月度回合制，每回合即一个月。上方状态栏展示资源存量与下月预计净变动（绿增红减）；左栏切换地图、领地、交易所、军团与外交五大页签；右侧战役侧栏分为「地块详情」「军团编队」「军情与编年」三个页签。",
		"objective": "浏览顶部资源栏与左右两侧栏，随时点击「下一步」进入实战。",
		"tip": "鼠标悬停任意资源或徽章可查看详细说明与季节系数；两侧栏可用「收起」让出更大地图。",
		"required_tab": "",
		"target_key": "top_bar",
		"optional": true,
	},
	{
		"id": "opening_paths",
		"badge": "庄园第一年",
		"title": "开局任选：冶铁或开疆",
		"body": "【先冶铁】在有空槽的区块建矿井和冶炼厂。矿石不是金属；投产后还要留木材、工具和人手。\n【先开疆】建酒馆招斥候，先探附近无主地，再用庄园卫队清守军。选中地块建立哨站，下月才归你管。",
		"objective": "任选一个目标：月报出现自炼金属，或拿下第一块哨站领地。",
		"tip": "先看下月收支再花钱。出生点和事件各局不同，这两条不是限时任务。",
		"required_tab": "",
		"target_key": "end_month_btn",
		"optional": true,
	},
	{
		"id": "map_march",
		"badge": "地图开疆",
		"title": "兵棋位置、行军肃清与哨站开疆",
		"body": "开局聚焦庄园。滚轮向下看全世界，指向目标向上滚动放大，默认按 Home 回到本国。左键选我方兵棋，右键相邻格行军或进攻。选中军团、斥候或殖民队，点「规划路线」再选终点，可预览耗时和损失。确认后逐月自动前进，遇敌或受阻会停下提醒。",
		"objective": "左键选中我方庄园卫队兵棋，再右键相邻地块完成首次行军或肃清。",
		"tip": "按 Esc 退出预览。选中行军中的队伍可改道或停止。按 Tab 轮选待命军团，Shift+左键编组夹击。肃清守军后可在地块详情建立哨站，下月纳入版图。",
		"required_tab": "map",
		"target_key": "map_workspace",
		"optional": false,
	},
	{
		"id": "map_layers",
		"badge": "地图图层",
		"title": "地图图层与宣称标记",
		"body": "地图左上角的下拉框可切换七种图层：【政治】势力疆域；【地形】只看山川林泽；【控制力】我方各地统治是否稳固；【种族】各地统治者的种族；【资源】粮食、木石铁、金银魔晶与据点分布；【外交】各国对我方的态度；【补给】驻军维护费的本土/前沿/境外分区。专题图层在左下角附有图例。",
		"objective": "在地图左上角的下拉框中切换到任意一种专题图层（如「控制力」或「外交」）。",
		"tip": "金色斜纹「宣」为我方已宣称的地块，红色斜纹「索」为敌国在战争中索要的我方领土，政治与外交图层均会标出。地名随当地种族风格而定。",
		"required_tab": "map",
		"target_key": "map_layer_select",
		"optional": false,
	},
	{
		"id": "colonies",
		"badge": "殖民与飞地",
		"title": "带够人手，在远方建立据点",
		"body": "选中本土，在「地块详情」花 40 金、30 粮、20 木招募 30 名平民。右键相邻格移动，每月一格，走陆地损失 2 人，进入海格损失 3 人。点击地图上方的殖民队可找回队伍。",
		"objective": "找一处无主且无守军的陆地建点。剩 22 人以上需 3 个月，14 至 21 人需 5 个月，8 至 13 人需 7 个月。少于 8 人无法建点。",
		"tip": "登陆后就地建点，落成时自动开港。竣工前须防敌军。陆上、海上飞地运回物资分别损耗 25%、35%，连通庄园后恢复。此步可直接跳过。",
		"required_tab": "map",
		"target_key": "map_workspace",
		"optional": true,
	},
	{
		"id": "intel_reports",
		"badge": "情报战报",
		"title": "情报官军情与单场战报",
		"body": "右栏「军情与编年」页签上方为「情报官 · 本月军情」，按月记录与我方相关的交战与占领消息（可用 ◀ ▶ 回看历史月份），下方为「皇家史官编年史」收支账本与预警。每条军情支持一键「定位」至地图交战格，或点击「查看战报」展开各兵种伤亡、士气与地形/克制修正明细。",
		"objective": "在右栏「军情与编年」中点击任意军情的「查看战报」或「定位」。",
		"tip": "若尚未触发战事，可先回到上一步向相邻有守军的荒野格行军肃清；纯列强互打不会刷屏占用我方军情。",
		"required_tab": "",
		"target_key": "intel_panel",
		"optional": false,
	},
	{
		"id": "territory_build",
		"badge": "领地建设",
		"title": "领地建设与民生经济",
		"body": "每区初始 6 槽，每月可开工一次。新建、升级、扩建共用一个施工名额，工程结束前可去其他区块施工。国王用满槽位后可扩建至 8 槽，全国限扩 3 次，称帝后累计 6 次。拆楼返还 50% 木、石和金属。",
		"objective": "在「领地与建设」页签为庄园或村庄兴建/升级一座建筑。",
		"tip": "沿海省份可建「贸易港」增幅海贸并组建舰队出海；亡灵领地无需口粮消耗，缺物资时可到「黑铁交易所」应急买卖。",
		"required_tab": "territory",
		"target_key": "territory_workspace",
		"optional": false,
	},
	{
		"id": "exchange_market",
		"badge": "黑铁交易所",
		"title": "物资商栈、自动贸易与股市",
		"body": "在「证券与商栈」按行情买卖物资，也可设置月末自动买卖。找到中立行商后，切换到「地区市场与商路」购买煤炭等战略资源。建成贸易中心后可与其他国家交易。商路受阻时查看原因，已探明的断点可在地图上定位。",
		"objective": "前往「黑铁交易所」页签，看看物资行情与每月自动贸易委托。",
		"tip": "地区交易要看含运税的单价和剩余运力。从飞地发货或采购会产生接驳费。",
		"required_tab": "exchange",
		"target_key": "exchange_workspace",
		"optional": false,
	},
	{
		"id": "military_heir",
		"badge": "军团人物",
		"title": "军团编制、酒馆与继承人",
		"body": "在「军团与人物」页签可查看军团六维属性（人数/攻/防/机动/士气/维护）、组建新军团、招募兵种（需对应前置建筑）及酒馆奇才。请务必留意底部的「法定继承人」——若未册封且领主遇刺，将直接断嗣败亡。",
		"objective": "前往「军团与人物」页签，查看军团编制与合法继承人状态。",
		"tip": "可将闲置将领委任为军团指挥官，显著提升攻防与机动。",
		"required_tab": "military",
		"target_key": "military_workspace",
		"optional": false,
	},
	{
		"id": "empire_diplomacy",
		"badge": "外交晋升",
		"title": "爵位进阶与列强外交",
		"body": "在「外交与帝国」页签可追踪五阶段晋升（庄园领主→地方领主→大公→国王→皇帝）及各国动向。未选中军团、斥候或殖民队时，可在地图上右键他国地块制造宣称，也可在国家详情里查看并定位已宣称地块。政治与外交图层以金色斜纹「宣」标出这些地块；宣称就绪后可发难进入外交博弈，期满开战。加冕称帝后不会结束游戏，而是开启枢密院、帝国法令、行省总督与世界霸权新纪元！",
		"objective": "前往「外交与帝国」页签，查看爵位晋升条件与列强外交关系。",
		"tip": "赠礼改善关系后可缔结通商或同盟，降低多线受敌风险。",
		"required_tab": "empire",
		"target_key": "empire_workspace",
		"optional": false,
	},
	{
		"id": "end_month",
		"badge": "月度结算",
		"title": "推进下月与月度事件",
		"body": "当本月部署就绪，点击右上角「推进下月 ▶」即可结算资源收支、建筑工期、人口增长、军团机动恢复与列强动态，并生成一卷编年史与自动存档。点击月末提醒或左栏「本月建议」可依次定位待命军团、打开空闲区块的建筑蓝图。",
		"objective": "点击右上角「推进下月 ▶」，完成第一轮月度结算。",
		"tip": "严冬（12~2 月）军团机动 -1 且补给消耗 +35%，出征前注意季节。",
		"required_tab": "",
		"target_key": "end_month_btn",
		"optional": false,
	},
	{
		"id": "complete",
		"badge": "启程寄语",
		"title": "黑铁基业已启",
		"body": "您已掌握核心治国循环：地图开疆 → 查看图层 → 殖民拓展 → 查情报战报 → 区块建设 → 交易所调剂物资 → 扩军招贤 → 外交晋升 → 推进月度。之后可随时点击顶部「新手引导」按钮重温本指南，或在「存档/设置」中配置外部 AI 史官润色编年史。",
		"objective": "祝领主武运昌隆，统御第四纪元双大陆秩序！",
		"tip": "点击「完成引导」后新开局将不再自动弹出本窗口，仍可手动打开。",
		"required_tab": "",
		"target_key": "tutorial_btn",
		"optional": true,
	},
]

var _config_path: String = DEFAULT_CONFIG_PATH
var _config: Dictionary = {
	"completed": false,
	"dismissed": false,
	"autoShowOnNewGame": true,
}

var _target_provider: Callable = Callable()
var _active: bool = false
var _collapsed: bool = false
var _suppressed: bool = false
var _step_index: int = 0
var _active_tab: String = "map"
var _state: Dictionary = {}

var _visited_tabs: Dictionary = {}
var _completed_actions: Dictionary = {}
var _user_dragged_step: bool = false
var _dragging_card: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _reposition_queued: bool = false

var _pulse_time: float = 0.0
var _pulse_elapsed: float = 0.0

var _card: PanelContainer
var _card_header: PanelContainer
var _step_badge: PanelContainer
var _cat_badge: PanelContainer
var _progress_bar_box: HBoxContainer
var _title_lbl: Label
var _body_lbl: Label
var _obj_panel: PanelContainer
var _obj_lbl: Label
var _tip_lbl: Label
var _btn_prev: Button
var _btn_jump: Button
var _btn_next: Button

var _pill: PanelContainer
var _pill_expand_btn: Button


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)
	_load_config()


func _ready() -> void:
	_build_ui()
	for panel: Control in [_card, _pill]:
		panel.item_rect_changed.connect(overlay_changed.emit)
		panel.visibility_changed.connect(overlay_changed.emit)
	_sync_visibility()


func overlay_rect() -> Rect2:
	var panel := _pill if _collapsed else _card
	return panel.get_global_rect() if panel.is_visible_in_tree() else Rect2()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _active and not _suppressed and not _collapsed:
		_queue_reposition()


func set_config_path(path: String) -> void:
	var trimmed := path.strip_edges()
	if trimmed.is_empty():
		return
	_config_path = trimmed
	_load_config()


func set_target_provider(provider: Callable) -> void:
	_target_provider = provider


func should_auto_start() -> bool:
	return (
		bool(_config.get("autoShowOnNewGame", true))
		and not bool(_config.get("completed", false))
		and not bool(_config.get("dismissed", false))
	)


func is_guide_open() -> bool:
	return _active


func is_collapsed() -> bool:
	return _collapsed


func start_guide(state: Dictionary, active_tab: String, reset_progress: bool = true) -> void:
	_state = state
	_active_tab = active_tab
	if reset_progress:
		_step_index = 0
		_visited_tabs.clear()
		_completed_actions.clear()
	if not active_tab.is_empty():
		_visited_tabs[active_tab] = true
	_active = true
	_collapsed = false
	_user_dragged_step = false
	_refresh_card()
	_sync_visibility()
	_queue_reposition()
	guide_state_changed.emit(true)


func toggle_from_toolbar(state: Dictionary, active_tab: String) -> void:
	_state = state
	_active_tab = active_tab
	if not _active:
		var should_reset := bool(_config.get("completed", false)) or _step_index >= STEPS.size() - 1
		start_guide(state, active_tab, should_reset)
		return
	if _collapsed:
		_collapsed = false
		_refresh_card()
		_sync_visibility()
		_queue_reposition()
		guide_state_changed.emit(true)
		return
	close_without_saving()


func close_without_saving() -> void:
	var was_open := _active
	_active = false
	_collapsed = false
	_dragging_card = false
	_sync_visibility()
	if was_open:
		guide_state_changed.emit(false)


func set_suppressed(suppressed: bool) -> void:
	if _suppressed == suppressed:
		return
	_suppressed = suppressed
	_sync_visibility()
	if _active and not _suppressed and not _collapsed:
		_queue_reposition()


func sync_state(state: Dictionary, active_tab: String) -> void:
	_state = state
	_active_tab = active_tab
	if not _active:
		return
	_refresh_card()
	if not _suppressed and not _collapsed:
		_queue_reposition()
	queue_redraw()


func on_tab_changed(tab: String, state: Dictionary) -> void:
	_active_tab = tab
	_state = state
	if not tab.is_empty() and _active:
		_visited_tabs[tab] = true
	if not _active:
		return
	_user_dragged_step = false
	_refresh_card()
	if not _suppressed and not _collapsed:
		_queue_reposition()
	queue_redraw()


func on_action_succeeded(action_type: String, state: Dictionary, active_tab: String) -> void:
	_state = state
	_active_tab = active_tab
	if _active and not action_type.is_empty():
		_completed_actions[action_type] = true
	if not _active:
		return
	_refresh_card()
	if not _suppressed and not _collapsed:
		_queue_reposition()
	queue_redraw()


# ── 配置读写（原子写入 + 坏 JSON 安全回退） ─────────────────────────────────

func _default_config() -> Dictionary:
	return {
		"completed": false,
		"dismissed": false,
		"autoShowOnNewGame": true,
	}


func _to_abs(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


func _load_config() -> void:
	_config = _default_config()
	var abs_path := _to_abs(_config_path)
	if not FileAccess.file_exists(abs_path):
		return
	var file := FileAccess.open(abs_path, FileAccess.READ)
	if file == null:
		return
	var raw := file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(raw) != OK or not (parser.data is Dictionary):
		return
	var parsed: Dictionary = parser.data
	_config["completed"] = bool(parsed.get("completed", false))
	_config["dismissed"] = bool(parsed.get("dismissed", false))
	_config["autoShowOnNewGame"] = bool(parsed.get("autoShowOnNewGame", true))


func _save_config() -> bool:
	var abs_path := _to_abs(_config_path)
	var parent := abs_path.get_base_dir()
	if not parent.is_empty():
		var mk_err := DirAccess.make_dir_recursive_absolute(parent)
		if mk_err != OK and not DirAccess.dir_exists_absolute(parent):
			return false
	var tmp_path := "%s.tmp" % abs_path
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_string(JSON.stringify(_config, "", false, true))
	file.flush()
	var write_err := file.get_error()
	file.close()
	if not written or write_err != OK:
		DirAccess.remove_absolute(tmp_path)
		return false
	var rename_err := DirAccess.rename_absolute(tmp_path, abs_path)
	if rename_err != OK:
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)
			rename_err = DirAccess.rename_absolute(tmp_path, abs_path)
	if rename_err != OK:
		DirAccess.remove_absolute(tmp_path)
		return false
	return true


# ── UI 构建 ──────────────────────────────────────────────────────────────────

func _build_ui() -> void:
	# 主引导浮层卡片
	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	_card.size = Vector2(CARD_WIDTH, 280)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, IronTheme.BRONZE_BRIGHT, 6, 2, 14, 12))
	add_child(_card)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 9)
	_card.add_child(root)

	# 顶部可拖拽标题条
	_card_header = PanelContainer.new()
	_card_header.mouse_filter = Control.MOUSE_FILTER_STOP
	_card_header.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_card_header.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_ELEVATED, IronTheme.BORDER_STRONG, 4, 1, 8, 6))
	_card_header.gui_input.connect(_on_header_gui_input)
	root.add_child(_card_header)

	var hh := HBoxContainer.new()
	hh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hh.add_theme_constant_override("separation", 6)
	_card_header.add_child(hh)

	_step_badge = IronTheme.make_badge("新手引导 · 1/8", "bronze")
	_step_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hh.add_child(_step_badge)

	_cat_badge = IronTheme.make_badge("基础界面", "steel")
	_cat_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hh.add_child(_cat_badge)

	var h_spacer := Control.new()
	h_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hh.add_child(h_spacer)

	var btn_collapse := Button.new()
	btn_collapse.text = "收起"
	IronTheme.style_button(btn_collapse, "ghost", true)
	btn_collapse.pressed.connect(_on_collapse_pressed)
	hh.add_child(btn_collapse)

	var btn_skip := Button.new()
	btn_skip.text = "跳过"
	IronTheme.style_button(btn_skip, "ghost", true)
	btn_skip.pressed.connect(_on_dismiss_pressed)
	hh.add_child(btn_skip)

	# 7 段进度条
	_progress_bar_box = HBoxContainer.new()
	_progress_bar_box.add_theme_constant_override("separation", 4)
	root.add_child(_progress_bar_box)

	# 标题与正文
	_title_lbl = IronTheme.make_label("", 16, IronTheme.BRONZE_BRIGHT, true, true)
	root.add_child(_title_lbl)

	_body_lbl = IronTheme.make_label("", 12, IronTheme.INK_BODY, false, true)
	root.add_child(_body_lbl)

	# 目标盒
	_obj_panel = PanelContainer.new()
	_obj_panel.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PARCHMENT, IronTheme.BRONZE_BORDER, 4, 1, 10, 7))
	_obj_lbl = IronTheme.make_label("", 12, IronTheme.INK_PRIMARY, true, true)
	_obj_panel.add_child(_obj_lbl)
	root.add_child(_obj_panel)

	# 提示小字
	_tip_lbl = IronTheme.make_label("", 11, IronTheme.INK_SECONDARY, false, true)
	root.add_child(_tip_lbl)

	root.add_child(HSeparator.new())

	# 底部操作按钮
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	root.add_child(foot)

	_btn_prev = Button.new()
	_btn_prev.text = "◀ 上一步"
	IronTheme.style_button(_btn_prev, "default", true)
	_btn_prev.pressed.connect(_on_prev_pressed)
	foot.add_child(_btn_prev)

	_btn_jump = Button.new()
	_btn_jump.text = "前往页签"
	IronTheme.style_button(_btn_jump, "steel", true)
	_btn_jump.pressed.connect(_on_jump_pressed)
	foot.add_child(_btn_jump)

	var f_spacer := Control.new()
	f_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(f_spacer)

	_btn_next = Button.new()
	_btn_next.text = "下一步 ▶"
	IronTheme.style_button(_btn_next, "primary", true)
	_btn_next.pressed.connect(_on_next_pressed)
	foot.add_child(_btn_next)

	# 收起态胶囊
	_pill = PanelContainer.new()
	_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	_pill.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_ELEVATED, IronTheme.BRONZE_BORDER, 6, 1, 10, 6))
	add_child(_pill)

	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 6)
	_pill.add_child(ph)

	_pill_expand_btn = Button.new()
	_pill_expand_btn.text = "新手引导 (1/8) · 展开 ▲"
	IronTheme.style_button(_pill_expand_btn, "steel", true)
	_pill_expand_btn.pressed.connect(_on_expand_pressed)
	ph.add_child(_pill_expand_btn)

	var pill_close := Button.new()
	pill_close.text = "关闭"
	IronTheme.style_button(pill_close, "ghost", true)
	pill_close.pressed.connect(close_without_saving)
	ph.add_child(pill_close)


# ── 步骤内容与目标判定 ────────────────────────────────────────────────────────

func _is_step_done(step: Dictionary) -> bool:
	var sid := str(step.get("id", ""))
	if bool(step.get("optional", false)):
		return true
	match sid:
		"map_march":
			if bool(_completed_actions.get("MOVE_OR_ATTACK_LEGION", false)) or bool(_completed_actions.get("MARCH_LEGIONS", false)) or bool(_completed_actions.get("PLAN_MARCH", false)) or bool(_completed_actions.get("JOINT_ATTACK", false)):
				return true
			var owned := 0
			for h_var in _state.get("hexes", []):
				if str((h_var as Dictionary).get("ownerId", "")) == "player":
					owned += 1
			return owned > 2
		"map_layers":
			return bool(_completed_actions.get("CHANGE_MAP_LAYER", false))
		"exchange_market":
			return bool(_visited_tabs.get("exchange", false))
		"intel_reports":
			return bool(_completed_actions.get("VIEW_BATTLE_REPORT", false)) or bool(_completed_actions.get("LOCATE_BATTLE_REPORT", false))
		"territory_build":
			if bool(_completed_actions.get("BUILD_BUILDING", false)) or bool(_completed_actions.get("UPGRADE_BUILDING", false)):
				return true
			var total_b := 0
			for d_var in _state.get("districts", []):
				var b_arr: Array = (d_var as Dictionary).get("buildings", [])
				total_b += b_arr.size()
				for b_var in b_arr:
					if int((b_var as Dictionary).get("monthsLeft", 0)) > 0:
						return true
			return total_b > 3
		"military_heir":
			if bool(_visited_tabs.get("military", false)):
				return true
			for act_k in ["CREATE_LEGION", "RECRUIT_UNITS", "HIRE_CHARACTER", "REGISTER_HEIR", "ASSIGN_COMMANDER"]:
				if bool(_completed_actions.get(act_k, false)):
					return true
			return false
		"empire_diplomacy":
			if bool(_visited_tabs.get("empire", false)):
				return true
			return bool(_completed_actions.get("DIPLOMACY_ACTION", false)) or bool(_completed_actions.get("ADVANCE_STAGE", false))
		"end_month":
			return bool(_completed_actions.get("END_MONTH", false)) or int(_state.get("turn", 1)) >= 2
	return false


func _set_badge_text(badge: PanelContainer, text: String) -> void:
	for ch in badge.get_children():
		if ch is Label:
			(ch as Label).text = text
			return


func _refresh_card() -> void:
	if _card == null or STEPS.is_empty():
		return
	_step_index = clampi(_step_index, 0, STEPS.size() - 1)
	var step: Dictionary = STEPS[_step_index]
	var total := STEPS.size()

	_set_badge_text(_step_badge, "新手引导 · 第 %d/%d 步" % [_step_index + 1, total])
	_set_badge_text(_cat_badge, str(step.get("badge", "")))
	_pill_expand_btn.text = "新手引导 (%d/%d) · 展开 ▲" % [_step_index + 1, total]

	IronTheme.clear_children(_progress_bar_box)
	for i in range(total):
		var seg := ColorRect.new()
		seg.custom_minimum_size = Vector2(0, 4)
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if i < _step_index:
			seg.color = IronTheme.MOSS
		elif i == _step_index:
			seg.color = IronTheme.BRONZE_BRIGHT
		else:
			seg.color = IronTheme.BORDER_STRONG
		_progress_bar_box.add_child(seg)

	_title_lbl.text = str(step.get("title", ""))
	_body_lbl.text = str(step.get("body", ""))
	_tip_lbl.text = "提示：" + str(step.get("tip", ""))

	var is_optional := bool(step.get("optional", false))
	var done := _is_step_done(step)
	var obj_text := str(step.get("objective", ""))
	if is_optional:
		_obj_panel.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PARCHMENT, IronTheme.BRONZE_BORDER, 4, 1, 10, 7))
		_obj_lbl.add_theme_color_override("font_color", IronTheme.INK_PRIMARY)
		_obj_lbl.text = "要点：" + obj_text
	elif done:
		_obj_panel.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.MOSS_SUBTLE, IronTheme.MOSS_BORDER, 4, 1, 10, 7))
		_obj_lbl.add_theme_color_override("font_color", IronTheme.MOSS_BRIGHT)
		_obj_lbl.text = "✓ 已达成：" + obj_text
	else:
		_obj_panel.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PARCHMENT, IronTheme.BRONZE_BORDER, 4, 1, 10, 7))
		_obj_lbl.add_theme_color_override("font_color", IronTheme.INK_PRIMARY)
		_obj_lbl.text = "○ 目标：" + obj_text

	_btn_prev.disabled = _step_index == 0
	var req_tab := str(step.get("required_tab", ""))
	var need_jump := not req_tab.is_empty() and _active_tab != req_tab
	_btn_jump.visible = need_jump
	if need_jump:
		_btn_jump.text = "前往「%s」" % str(TAB_LABELS.get(req_tab, req_tab))

	_btn_next.text = "完成引导 ✓" if _step_index >= total - 1 else "下一步 ▶"


func _sync_visibility() -> void:
	var should_show := _active and not _suppressed
	visible = should_show
	if _card != null:
		_card.visible = should_show and not _collapsed
	if _pill != null:
		_pill.visible = should_show and _collapsed
	var run_pulse := should_show and not _collapsed
	set_process(run_pulse)
	if not run_pulse:
		_pulse_elapsed = 0.0
	queue_redraw()


# ── 高亮目标与智能定位 ────────────────────────────────────────────────────────

func _effective_target_key() -> String:
	if _step_index < 0 or _step_index >= STEPS.size():
		return ""
	var step: Dictionary = STEPS[_step_index]
	var req_tab := str(step.get("required_tab", ""))
	if not req_tab.is_empty() and _active_tab != req_tab:
		return "nav_" + req_tab
	return str(step.get("target_key", ""))


func _resolve_target_control() -> Control:
	if not _target_provider.is_valid():
		return null
	var key := _effective_target_key()
	if key.is_empty():
		return null
	var ctrl_var: Variant = _target_provider.call(key)
	if ctrl_var is Control:
		var ctrl := ctrl_var as Control
		if is_instance_valid(ctrl) and ctrl.is_visible_in_tree():
			return ctrl
	return null


func _queue_reposition() -> void:
	if _reposition_queued:
		return
	_reposition_queued = true
	_reposition_card.call_deferred()


func _reposition_card() -> void:
	_reposition_queued = false
	if not _active or _suppressed or _card == null or _pill == null:
		return
	var vp := size
	if vp.x < 100.0 or vp.y < 100.0:
		return

	# 收起态胶囊固定在中央工作区左下角
	_pill.reset_size()
	var pill_sz := _pill.get_combined_minimum_size()
	_pill.position = Vector2(NAV_SAFE_LEFT + 12.0, maxf(16.0, vp.y - pill_sz.y - 16.0))

	if _collapsed:
		return

	_card.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	_prime_wrap_widths()
	_card.reset_size()
	var card_sz := Vector2(CARD_WIDTH, maxf(220.0, _card.get_combined_minimum_size().y))
	_card.size = card_sz

	if _user_dragged_step:
		_card.position = _clamp_card_pos(_card.position, card_sz, vp)
		return

	var key := _effective_target_key()
	var safe_right := maxf(NAV_SAFE_LEFT + card_sz.x + 12.0, vp.x - CHRONICLE_SAFE_RIGHT)
	var pos := Vector2(NAV_SAFE_LEFT + 14.0, vp.y - card_sz.y - 18.0)

	if key in ["top_bar", "end_month_btn", "tutorial_btn"]:
		pos = Vector2(safe_right - card_sz.x - 14.0, 96.0)
	elif key == "intel_panel":
		pos = Vector2(safe_right - card_sz.x - 14.0, 104.0)
	elif key.begins_with("nav_"):
		var target := _resolve_target_control()
		var ty := 120.0
		if target != null:
			ty = target.get_global_rect().position.y
		pos = Vector2(NAV_SAFE_LEFT + 12.0, ty)
	elif key == "map_workspace":
		pos = Vector2(NAV_SAFE_LEFT + 14.0, vp.y - card_sz.y - 18.0)
	else:
		pos = Vector2(safe_right - card_sz.x - 14.0, vp.y - card_sz.y - 18.0)

	_card.position = _clamp_card_pos(pos, card_sz, vp)


# 自动换行的 Label 按自身当前宽度计算最小高度。卡片首次弹出时尚未排版，宽度为 0，
# 会逐字换行把卡片撑到数千像素高；测量前先按卡片内宽给它们定宽。
func _prime_wrap_widths() -> void:
	var inner_w := CARD_WIDTH - _card.get_theme_stylebox("panel").get_minimum_size().x
	var obj_w := inner_w - _obj_panel.get_theme_stylebox("panel").get_minimum_size().x
	for pair: Array in [[_title_lbl, inner_w], [_body_lbl, inner_w], [_tip_lbl, inner_w], [_obj_lbl, obj_w]]:
		var lbl: Label = pair[0]
		lbl.size = Vector2(float(pair[1]), lbl.size.y)
		# Label 改宽度时不会主动刷新最小尺寸缓存，需手动通知父容器重算。
		lbl.update_minimum_size()


func _clamp_card_pos(pos: Vector2, card_sz: Vector2, vp: Vector2) -> Vector2:
	var max_x := maxf(12.0, vp.x - card_sz.x - 12.0)
	var max_y := maxf(12.0, vp.y - card_sz.y - 12.0)
	return Vector2(clampf(pos.x, 12.0, max_x), clampf(pos.y, 12.0, max_y))


func _process(delta: float) -> void:
	if not visible or not _active or _collapsed or _suppressed:
		return
	_pulse_elapsed += delta
	if _pulse_elapsed >= 0.033:
		_pulse_time += _pulse_elapsed
		_pulse_elapsed = 0.0
		queue_redraw()


func _draw() -> void:
	if not visible or not _active or _collapsed or _suppressed:
		return
	var target := _resolve_target_control()
	if target == null:
		return
	var grect := target.get_global_rect()
	if grect.size.x <= 2.0 or grect.size.y <= 2.0:
		return

	var local_pos := grect.position - global_position
	var rect := Rect2(local_pos, grect.size).grow(4.0)
	var pulse := 0.5 + 0.5 * sin(_pulse_time * 3.6)

	var glow_rect := rect.grow(3.0 + pulse * 2.0)
	draw_rect(glow_rect, Color(0.867, 0.706, 0.427, 0.14 + 0.14 * pulse), false, 4.0)
	draw_rect(rect, Color(0.92, 0.76, 0.46, 0.72 + 0.25 * pulse), false, 2.0)

	# 四角锻铁角标
	var c := Color("#ffdf99")
	var arm := minf(12.0, minf(rect.size.x, rect.size.y) * 0.28)
	var tl := rect.position
	var tr := Vector2(rect.end.x, rect.position.y)
	var bl := Vector2(rect.position.x, rect.end.y)
	var br := rect.end
	draw_line(tl, tl + Vector2(arm, 0), c, 2.5)
	draw_line(tl, tl + Vector2(0, arm), c, 2.5)
	draw_line(tr, tr + Vector2(-arm, 0), c, 2.5)
	draw_line(tr, tr + Vector2(0, arm), c, 2.5)
	draw_line(bl, bl + Vector2(arm, 0), c, 2.5)
	draw_line(bl, bl + Vector2(0, -arm), c, 2.5)
	draw_line(br, br + Vector2(-arm, 0), c, 2.5)
	draw_line(br, br + Vector2(0, -arm), c, 2.5)


# ── 交互回调 ──────────────────────────────────────────────────────────────────

func _on_header_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging_card = true
				_drag_offset = get_global_mouse_position() - _card.global_position
			else:
				_dragging_card = false
	elif event is InputEventMouseMotion and _dragging_card:
		_user_dragged_step = true
		var next_pos := get_global_mouse_position() - _drag_offset - global_position
		_card.position = _clamp_card_pos(next_pos, _card.size, size)


func _on_prev_pressed() -> void:
	if _step_index > 0:
		_step_index -= 1
		_user_dragged_step = false
		_refresh_card()
		_queue_reposition()
		queue_redraw()


func _on_next_pressed() -> void:
	if _step_index >= STEPS.size() - 1:
		_config["completed"] = true
		_config["autoShowOnNewGame"] = false
		_save_config()
		_active = false
		_collapsed = false
		_sync_visibility()
		guide_state_changed.emit(false)
		tutorial_completed.emit()
		return
	_step_index += 1
	_user_dragged_step = false
	_refresh_card()
	_queue_reposition()
	queue_redraw()


func _on_jump_pressed() -> void:
	if _step_index < 0 or _step_index >= STEPS.size():
		return
	var req_tab := str(STEPS[_step_index].get("required_tab", ""))
	if not req_tab.is_empty():
		navigate_tab_requested.emit(req_tab)


func _on_collapse_pressed() -> void:
	_collapsed = true
	_dragging_card = false
	_sync_visibility()
	_queue_reposition()


func _on_expand_pressed() -> void:
	_collapsed = false
	_refresh_card()
	_sync_visibility()
	_queue_reposition()


func _on_dismiss_pressed() -> void:
	_config["dismissed"] = true
	_config["autoShowOnNewGame"] = false
	_save_config()
	_active = false
	_collapsed = false
	_dragging_card = false
	_sync_visibility()
	guide_state_changed.emit(false)
	tutorial_dismissed.emit()
