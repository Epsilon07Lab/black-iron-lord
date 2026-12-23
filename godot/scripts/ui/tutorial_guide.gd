class_name TutorialGuide
extends Control

# ============================================================================
# 《黑铁领主》非阻塞交互式新手教程引导浮层
# - 前 7 步走完第一个月：界面 → 建造 → 科技 → 招兵 → 行军 → 推进下月 → 战报
# - 后 6 步为进阶内容：将领、贸易、外交、图层、殖民、第一年目标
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
	"research": "科技与研究",
	"exchange": "黑铁交易所",
	"military": "军团与人物",
	"empire": "外交与帝国",
}

const STEPS: Array[Dictionary] = [
	{
		"id": "overview",
		"badge": "基础界面",
		"title": "先认识界面",
		"body": "每回合是一个月，没有行动点限制。上方是物资和下月预计增减，左栏切换六个页面，右栏查看地块、军团和军情。接下来带你走完第一个月：建造、选科技、招兵、行军、推进下月。",
		"objective": "看一眼顶部物资和左栏，然后点「下一步」。",
		"tip": "鼠标停在物资或按钮上会显示详细说明。本窗口可以拖动，也可以收起。",
		"required_tab": "",
		"target_key": "top_bar",
		"optional": true,
	},
	{
		"id": "territory_build",
		"badge": "领地建设",
		"title": "先盖一座建筑",
		"body": "每区起初有 6 个建筑槽。全国共享建造力，开局每月恢复 6 点，最多存 12 点。新建、升级和扩建在开工时扣除，同一区块也能同时施工。",
		"objective": "在庄园或村庄新建、升级一座建筑。",
		"tip": "拿不准就先建伐木场或矿井。拆除返还 50% 木、石和金属。国王以后可以扩建到 8 个槽。",
		"required_tab": "territory",
		"target_key": "territory_workspace",
		"optional": false,
	},
	{
		"id": "research",
		"badge": "科技研究",
		"title": "选一项科技开始研究",
		"body": "科技解锁高级建筑和兵种，并带来长期加成。开局可以研究基础科技，研究「户籍登记」和「学术圈」后，就能在首都建研究院，逐级开放更高阶的科技。",
		"objective": "在科技树上点任意一张卡片的「研究」。",
		"tip": "社会、生产、军事可各研究一项。规划目标时会自动排入前置科技，每科可预排 5 项。改研保留进度。",
		"required_tab": "research",
		"target_key": "research_workspace",
		"optional": false,
	},
	{
		"id": "recruit",
		"badge": "招募兵团",
		"title": "一次招募一批士兵",
		"body": "点加号招 1 人，点减号减 1 人。不用一个个点：\n【按住 Ctrl】每次 5 人\n【按住 Shift】每次 10 人\n【Ctrl + Shift】点加号一次招满\n标题行的加号会招本类的默认兵种，点「默认」可以更换。",
		"objective": "按住 Shift，点一下步兵里第一个兵种的加号，一次招 10 人。",
		"tip": "招多了也不要紧，当月新招的兵减回去全额退款。人手、钱粮或编制不够时，会按能招的最多人数招募。",
		"required_tab": "military",
		"target_key": "muster",
		"optional": false,
	},
	{
		"id": "map_march",
		"badge": "行军开疆",
		"title": "派庄园卫队走出第一步",
		"body": "左键选中我方兵棋，再右键相邻地块，就能行军或进攻。路远时点「规划路线」选终点，之后每月自动前进，遇敌或受阻会停下提醒。规划时按住 Shift 右键可依次加入途经点，Backspace 撤销上一个。滚轮缩放地图，按 Home 回到本国。",
		"objective": "左键选中庄园卫队，右键相邻地块完成一次行军。",
		"tip": "按 Tab 轮选待命军团，按 Esc 退出预览。肃清守军后可在地块详情建立哨站，下月纳入版图。",
		"required_tab": "map",
		"target_key": "map_workspace",
		"optional": false,
	},
	{
		"id": "end_month",
		"badge": "月度结算",
		"title": "推进到下个月",
		"body": "点右上角「推进下月」，结算收支、工期、研究和各国动向，并自动存档。有事没处理时会先提醒，点提醒可以直接跳过去。",
		"objective": "点击右上角「推进下月」，完成第一个月。",
		"tip": "左栏「本月建议」会列出还能做的事。冬季军团机动 -1，补给消耗 +35%。",
		"required_tab": "",
		"target_key": "end_month_btn",
		"optional": false,
	},
	{
		"id": "intel_reports",
		"badge": "情报战报",
		"title": "查看军情和战报",
		"body": "右栏上方按月记录与你有关的战事，点「查看战报」可以看伤亡和克制明细。下方的编年史记录每月收支，旧月份点「展开」再读。",
		"objective": "有战事时，点「查看战报」或「定位」。没有战事可以直接下一步。",
		"tip": "基础流程到这里就结束了。后面是进阶内容，可以现在看，也可以点「跳过」，之后从顶部「新手引导」重开。",
		"required_tab": "",
		"target_key": "intel_panel",
		"optional": true,
	},
	{
		"id": "military_heir",
		"badge": "进阶 · 将领",
		"title": "任命将领，确认继承人",
		"body": "「酒馆与继承」里可以招募将领、总督和学者，再到军团标题右侧任命主将。领主遇刺时，由合法继承人接位。没有继承人就会直接败亡。",
		"objective": "打开「酒馆与继承」，确认已经册封继承人。",
		"tip": "将领能提高军团的攻防。开局勾选过预册封，就已经有继承人。",
		"required_tab": "military",
		"target_key": "military_workspace",
		"optional": true,
	},
	{
		"id": "exchange_market",
		"badge": "进阶 · 贸易",
		"title": "买卖物资与股市",
		"body": "在「证券与商栈」按行情买卖物资，也可设置月末自动买卖。找到中立行商后，切换到「地区市场与商路」购买煤炭等战略资源。建成贸易中心后可与其他国家交易。商路受阻时查看原因，已探明的断点可在地图上定位。",
		"objective": "前往「黑铁交易所」页签，看看物资行情与每月自动贸易委托。",
		"tip": "地区交易要看含运税的单价和剩余运力。从飞地发货或采购会产生接驳费。",
		"required_tab": "exchange",
		"target_key": "exchange_workspace",
		"optional": false,
	},
	{
		"id": "empire_diplomacy",
		"badge": "进阶 · 外交",
		"title": "爵位进阶与列强外交",
		"body": "在「外交与帝国」页签可追踪五阶段晋升（庄园领主→地方领主→大公→国王→皇帝）及各国动向。未选中军团、斥候或殖民队时，可在地图上右键他国地块制造宣称，筹备期间还能继续右键追加；国家详情里可定位或撤回已宣称地块。地图以金色虚线标出筹备中的地块，就绪后改为斜纹；宣称就绪后可发难进入外交博弈，期满开战。加冕称帝后不会结束游戏，而是开启枢密院、帝国法令、行省总督与世界霸权新纪元！",
		"objective": "前往「外交与帝国」页签，查看爵位晋升条件与列强外交关系。",
		"tip": "赠礼改善关系后可缔结通商或同盟，降低多线受敌风险。",
		"required_tab": "empire",
		"target_key": "empire_workspace",
		"optional": false,
	},
	{
		"id": "map_layers",
		"badge": "进阶 · 图层",
		"title": "地图图层与宣称标记",
		"body": "地图左上角的下拉框可切换七种图层：【政治】势力疆域；【地形】只看山川林泽；【控制力】我方各地统治是否稳固；【种族】各地统治者的种族；【资源】粮食、木石铁、金银魔晶与据点分布；【外交】各国对我方的态度；【补给】驻军维护费的本土/前沿/境外分区。专题图层在左下角附有图例。",
		"objective": "在地图左上角的下拉框中切换到任意一种专题图层（如「控制力」或「外交」）。",
		"tip": "金色「宣」为我方宣称的地块，虚线表示筹备中，斜纹表示已就绪；红色斜纹「索」为敌国在战争中索要的我方领土，政治与外交图层均会标出。地名随当地种族风格而定。",
		"required_tab": "map",
		"target_key": "map_layer_select",
		"optional": false,
	},
	{
		"id": "colonies",
		"badge": "进阶 · 殖民",
		"title": "带够人手，在远方建立据点",
		"body": "选中本土，在「地块详情」花 40 金、30 粮、20 木招募 30 名平民。右键相邻格移动，每月一格，走陆地损失 2 人，进入海格损失 3 人。点击地图上方的殖民队可找回队伍。",
		"objective": "找一处无主且无守军的陆地建点。剩 22 人以上需 3 个月，14 至 21 人需 5 个月，8 至 13 人需 7 个月。少于 8 人无法建点。",
		"tip": "登陆后就地建点，落成时自动开港。竣工前须防敌军。陆上、海上飞地运回物资分别损耗 25%、35%，连通庄园后恢复。此步可直接跳过。",
		"required_tab": "map",
		"target_key": "map_workspace",
		"optional": true,
	},
	{
		"id": "complete",
		"badge": "第一年目标",
		"title": "接下来：冶铁或开疆",
		"body": "【先冶铁】建矿井和冶炼厂，把矿石炼成金属，同时留够木材、工具和人手。\n【先开疆】建酒馆招斥候，探明附近的无主地，再派卫队清守军、建哨站。\n两条路都可以走，不限时间。",
		"objective": "任选一个目标：炼出第一批金属，或拿下第一块哨站领地。",
		"tip": "花钱前先看下月收支。随时可以点顶部「新手引导」重看，新开局不会再自动弹出。",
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


func on_action_succeeded(action_type: String, state: Dictionary, active_tab: String, count: int = 0) -> void:
	_state = state
	_active_tab = active_tab
	if _active and not action_type.is_empty():
		_completed_actions[action_type] = true
		if action_type == "RECRUIT_UNITS" and count >= 5: _completed_actions["RECRUIT_BATCH"] = true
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

	_step_badge = IronTheme.make_badge("新手引导 · 1/13", "bronze")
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

	# 分段进度条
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
	_pill_expand_btn.text = "新手引导 (1/13) · 展开 ▲"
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
		"research":
			return not str((_state.get("tech", {}) as Dictionary).get("current", "")).is_empty()
		"recruit":
			return bool(_completed_actions.get("RECRUIT_BATCH", false))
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
	_pill.position = Vector2(IronTheme.px(NAV_SAFE_LEFT + 12.0), maxf(IronTheme.px(16.0), vp.y - pill_sz.y - IronTheme.px(16.0)))

	if _collapsed:
		return

	UiScaler.set_minimum(_card, Vector2(CARD_WIDTH, 0))
	_prime_wrap_widths()
	_card.reset_size()
	var card_sz := Vector2(IronTheme.px(CARD_WIDTH), maxf(IronTheme.px(220.0), _card.get_combined_minimum_size().y))
	_card.size = card_sz

	if _user_dragged_step:
		_card.position = _clamp_card_pos(_card.position, card_sz, vp)
		return

	var key := _effective_target_key()
	var safe_right := maxf(IronTheme.px(NAV_SAFE_LEFT + 12.0) + card_sz.x, vp.x - IronTheme.px(CHRONICLE_SAFE_RIGHT))
	var pos := Vector2(IronTheme.px(NAV_SAFE_LEFT + 14.0), vp.y - card_sz.y - IronTheme.px(18.0))

	if key in ["top_bar", "end_month_btn", "tutorial_btn"]:
		pos = Vector2(safe_right - card_sz.x - IronTheme.px(14.0), IronTheme.px(96.0))
	elif key == "intel_panel":
		pos = Vector2(safe_right - card_sz.x - IronTheme.px(14.0), IronTheme.px(104.0))
	elif key.begins_with("nav_"):
		var target := _resolve_target_control()
		var ty := IronTheme.px(120.0)
		if target != null:
			ty = target.get_global_rect().position.y
		pos = Vector2(IronTheme.px(NAV_SAFE_LEFT + 12.0), ty)
	elif key == "map_workspace":
		pos = Vector2(IronTheme.px(NAV_SAFE_LEFT + 14.0), vp.y - card_sz.y - IronTheme.px(18.0))
	else:
		pos = Vector2(safe_right - card_sz.x - IronTheme.px(14.0), vp.y - card_sz.y - IronTheme.px(18.0))

	_card.position = _clamp_card_pos(pos, card_sz, vp)


# 自动换行的 Label 按自身当前宽度计算最小高度。卡片首次弹出时尚未排版，宽度为 0，
# 会逐字换行把卡片撑到数千像素高；测量前先按卡片内宽给它们定宽。
func _prime_wrap_widths() -> void:
	var inner_w := IronTheme.px(CARD_WIDTH) - _card.get_theme_stylebox("panel").get_minimum_size().x
	var obj_w := inner_w - _obj_panel.get_theme_stylebox("panel").get_minimum_size().x
	for pair: Array in [[_title_lbl, inner_w], [_body_lbl, inner_w], [_tip_lbl, inner_w], [_obj_lbl, obj_w]]:
		var lbl: Label = pair[0]
		lbl.size = Vector2(float(pair[1]), lbl.size.y)
		# Label 改宽度时不会主动刷新最小尺寸缓存，需手动通知父容器重算。
		lbl.update_minimum_size()


func _clamp_card_pos(pos: Vector2, card_sz: Vector2, vp: Vector2) -> Vector2:
	var edge := IronTheme.px(12.0)
	return Vector2(clampf(pos.x, edge, maxf(edge, vp.x - card_sz.x - edge)), clampf(pos.y, edge, maxf(edge, vp.y - card_sz.y - edge)))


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
