class_name ExchangePanel
extends VBoxContainer

# ============================================================================
# 黑铁交易所页签：股市行情（列表 + 涨跌走势图 + 买卖）与物资商栈
# ============================================================================

signal action_requested(action: Dictionary)
signal jump_to_territory()
signal trade_block_requested(hex_id: String, reason: String)

const TRADABLE_RESOURCES = GameConstants.TRADABLE_RESOURCES

const TOXIC_SLOGANS: Array[String] = [
	"温馨提示：本交易所不提供晨露城草药胃药报销服务。",
	"相信的心就是你的魔导（指套牢后盼望回本）。",
	"别人恐惧我贪婪，别人套牢我……我也套牢。",
	"红木报价板不会骗人，骗你的是你自己的手。",
	"只要还没点下卖出，账面亏损就只是墨水数字。",
	"钟楼顶上的北风有点喧嚣呢——不如先回领地看看农田？",
]


const LUMI_PORTRAIT_PATHS: Dictionary = {
	"happy": "res://assets/portraits/lumi_happy.png",
	"despair": "res://assets/portraits/lumi_despair.png",
	"tired": "res://assets/portraits/lumi_tired.png",
}

var _lumi_tex_cache: Dictionary = {}
var _clerk_portrait_expanded: bool = false

var _state: Dictionary = {}
var _selected_stock: String = ""
var _trade_qty: int = 10
var _regional := false
var _partner := ""
var _goods := "coal"
var _lots := 1
const Trade = preload("../engine/commerce.gd")
var _is_narrow: bool = false
var _content: VBoxContainer

var _ui_campaign_key: String = ""
var _ui_last_turn: int = 0
var _pending_allin_sid: String = ""
var _pending_allin_shares: int = 0
var _pending_allin_cost: int = 0
var _last_trade_watch: Dictionary = {}
var _reverse_streak: int = 0
var _reverse_badge_unlocked: bool = false
var _diamond_hands_badge: bool = false
var _milestone_2000_badge: bool = false
var _realized_pnl: int = 0


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(scroll)

	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	scroll.add_child(_content)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_node_ready():
		var next_narrow := size.x > 0.0 and size.x < IronTheme.px(720.0)
		if next_narrow != _is_narrow:
			_is_narrow = next_narrow
			if not _state.is_empty():
				_rebuild()


func update_view(state: Dictionary) -> void:
	_state = state
	if not GameConstants.STOCK_DEFS.has(_selected_stock):
		_selected_stock = str(GameConstants.STOCK_ORDER[0])
	_update_easter_egg_trackers(state)
	_rebuild()


func _update_easter_egg_trackers(state: Dictionary) -> void:
	if state.is_empty():
		return
	var camp_key := "%d:%s" % [int(state.get("seed", 0)), str(state.get("manorName", ""))]
	var cur_turn := int(state.get("turn", 1))
	if camp_key != _ui_campaign_key or cur_turn < _ui_last_turn:
		_ui_campaign_key = camp_key
		_ui_last_turn = cur_turn
		_pending_allin_sid = ""
		_last_trade_watch.clear()
		_reverse_streak = 0
		_reverse_badge_unlocked = false
		_diamond_hands_badge = false
		_milestone_2000_badge = false
		_realized_pnl = 0

	var total_unrealized := 0
	for sid_var in GameConstants.STOCK_ORDER:
		var sid := str(sid_var)
		var st := _stock_state(sid)
		var sh := int(st.get("shares", 0))
		var price := int(st.get("price", 0))
		var avg_cost := int(st.get("avgCost", 0))
		if sh > 0 and avg_cost > 0:
			var pnl := (price - avg_cost) * sh
			total_unrealized += pnl
			if cur_turn > _ui_last_turn and float(price - avg_cost) / float(avg_cost) <= -0.40:
				_diamond_hands_badge = true
	if total_unrealized >= 2000 or (_realized_pnl + total_unrealized) >= 2000:
		_milestone_2000_badge = true

	if cur_turn > _ui_last_turn and not _last_trade_watch.is_empty():
		for wid_var in _last_trade_watch.keys():
			var wid := str(wid_var)
			var w: Dictionary = _last_trade_watch[wid]
			if int(w.get("turn", 0)) >= cur_turn:
				continue
			var cur_p := int(_stock_state(wid).get("price", 0))
			var old_p := int(w.get("price", 0))
			var wmode := str(w.get("mode", ""))
			var is_reverse := (wmode == "buy" and cur_p < old_p) or (wmode == "sell" and cur_p > old_p)
			if is_reverse:
				_reverse_streak += 1
				if _reverse_streak >= 3:
					_reverse_badge_unlocked = true
			else:
				_reverse_streak = 0
			_last_trade_watch.erase(wid)
	_ui_last_turn = cur_turn


func _record_trade_action(sid: String, mode: String, shares: int) -> void:
	var st := _stock_state(sid)
	var cur_p := int(st.get("price", 0))
	var avg_cost := int(st.get("avgCost", 0))
	if mode == "sell" and avg_cost > 0:
		_realized_pnl += (cur_p - avg_cost) * shares
		if _realized_pnl >= 2000:
			_milestone_2000_badge = true
	_last_trade_watch[sid] = {"mode": mode, "turn": int(_state.get("turn", 1)), "price": cur_p}
	_pending_allin_sid = ""


func _rebuild() -> void:
	if _content == null or _state.is_empty():
		return
	IronTheme.clear_children(_content)

	var gold := int(floor(float((_state.get("resources", {}) as Dictionary).get("gold", 0.0))))
	var ex_lv := EconomyEngine.get_stock_exchange_level(_state)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	var title := IronTheme.make_label("黑铁交易所", 16, IronTheme.INK_PRIMARY, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(IronTheme.make_label("国库 %d 金" % gold, 13, IronTheme.BRONZE_BRIGHT, true))
	var switch := _market_button("证券与商栈" if _regional else "地区市场与商路",func():
		_regional = not _regional
		(get_child(0) as ScrollContainer).scroll_vertical = 0
		_rebuild(), "bronze")
	header.add_child(switch)
	_content.add_child(header)
	if _regional:
		_regional_view()
		return

	var motto_box := PanelContainer.new()
	motto_box.add_theme_stylebox_override("panel", IronTheme.make_box(Color.TRANSPARENT, Color.TRANSPARENT, 4, 0, 0, 0))
	motto_box.add_child(IronTheme.make_label("「老实赚钱，很枯燥吧。」 —— 黑铁交易所大厅铜牌铭文", 12, IronTheme.INK_SECONDARY, false, true))
	_content.add_child(motto_box)

	_content.add_child(_build_clerk_card())
	_content.add_child(_build_portfolio_summary())

	_content.add_child(_build_stock_section(ex_lv, gold))
	_content.add_child(_build_company_section(ex_lv, gold))
	_content.add_child(_build_market_section(gold))


func _load_lumi_texture(mood: String) -> Texture2D:
	if _lumi_tex_cache.has(mood):
		return _lumi_tex_cache[mood] as Texture2D
	var path := str(LUMI_PORTRAIT_PATHS.get(mood, LUMI_PORTRAIT_PATHS["happy"]))
	if ResourceLoader.exists(path):
		var tex := ResourceLoader.load(path) as Texture2D
		if tex != null:
			_lumi_tex_cache[mood] = tex
			return tex
	return null


func _build_clerk_card() -> PanelContainer:
	var total_cost := 0
	var total_val := 0
	for sid_var in GameConstants.STOCK_ORDER:
		var st := _stock_state(str(sid_var))
		var sh := int(st.get("shares", 0))
		if sh > 0:
			total_cost += sh * int(st.get("avgCost", 0))
			total_val += sh * int(st.get("price", 0))
	var pnl := total_val - total_cost
	var loss_pct := (float(pnl) / float(total_cost)) if total_cost > 0 else 0.0
	var sel_chg := int(_stock_state(_selected_stock).get("changePct", 0))
	var hour := int(Time.get_datetime_dict_from_system().get("hour", 12))

	var mood := "happy"
	var line := "今天也是风平浪静的黑铁交易所呢！领主大人要不要再多建几手仓？赚了就能买下整条商街哦！"
	var tag := "元气值班"
	if hour >= 2 and hour < 4:
		mood = "tired"
		tag = "深夜盯盘"
		line = "这么晚了还在盯红木报价板吗？领主大人快去歇息吧，反正天亮开盘可能就……"
	elif (total_cost > 0 and loss_pct <= -0.45) or sel_chg <= -18:
		mood = "despair"
		tag = "胃痛告警"
		line = "诶……？刚才国库里还在的金币，怎么一眨眼就蒸发了？哈哈……我的胃好痛……今天钟楼顶上的北风有点喧嚣呢。"
	elif total_cost > 0 and loss_pct <= -0.25:
		mood = "happy"
		tag = "阿Q精神"
		line = "只要领主大人不点下【卖出】，账面上的亏损就只是羊皮纸上的墨水数字，根本不算亏！"
	elif _milestone_2000_badge or pnl >= 2000:
		mood = "happy"
		tag = "两千金执念"
		line = "终于……赚回这 2,000 金了吗？现在落袋为安的话，领地就能安稳度冬哦。（但领主大人真的会收手吗？）"
	elif sel_chg < 0:
		mood = "happy"
		tag = "技术回调"
		line = "别慌别慌，这只是健康的技术性回调！你看这根走势线，下个月马上就要 V 型反转了！"
	elif _reverse_badge_unlocked:
		mood = "despair"
		tag = "反向明灯"
		line = "领主大人该不会是传说中的双陆反向明灯吧？下次买卖前能先悄悄告诉我一声吗……"

	var card := PanelContainer.new()
	var bd := IronTheme.RUST_BORDER if mood == "despair" else IronTheme.BORDER_SUBTLE
	card.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_PANEL, bd, 4, 1, 10, 8))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	v.add_child(top)
	var portrait_px := 220 if _clerk_portrait_expanded else 96
	var frame_bd := IronTheme.RUST_BRIGHT if mood == "despair" else IronTheme.BRONZE_BORDER
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(portrait_px, portrait_px)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.add_theme_stylebox_override("panel", IronTheme.make_box(Color("#12161d"), frame_bd, 4, 2, 2, 2))
	var tex_rect := TextureRect.new()
	tex_rect.custom_minimum_size = Vector2(portrait_px - 6, portrait_px - 6)
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex_rect.texture = _load_lumi_texture(mood)
	frame.add_child(tex_rect)
	top.add_child(frame)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 4)
	top.add_child(text_col)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	title_row.add_child(IronTheme.make_label("见习书吏 · 露米", 13, IronTheme.BRONZE_BRIGHT, true))
	title_row.add_child(IronTheme.make_badge(tag, "rust" if mood == "despair" else ("steel" if mood == "tired" else "moss")))
	var sp_t := Control.new()
	sp_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(sp_t)
	var btn_zoom := Button.new()
	btn_zoom.text = "收起立绘" if _clerk_portrait_expanded else "放大立绘"
	IronTheme.style_button(btn_zoom, "ghost", true)
	btn_zoom.pressed.connect(func() -> void:
		_clerk_portrait_expanded = not _clerk_portrait_expanded
		_rebuild()
	)
	title_row.add_child(btn_zoom)
	text_col.add_child(title_row)
	text_col.add_child(IronTheme.make_label("「%s」" % line, 12, IronTheme.INK_BODY, false, true))

	if _diamond_hands_badge or _reverse_badge_unlocked or _milestone_2000_badge:
		var badges := HFlowContainer.new()
		badges.add_theme_constant_override("h_separation", 6)
		badges.add_theme_constant_override("v_separation", 4)
		if _diamond_hands_badge:
			var b1 := IronTheme.make_badge("【只要不平仓就不算亏】· 赠苦艾胃药×1", "amber")
			b1.tooltip_text = "单只股票浮亏超 40% 仍死扛跨月。附赠：晨露城强效苦艾胃药（纯收藏，无实际疗效）。"
			badges.add_child(b1)
		if _reverse_badge_unlocked:
			var b2 := IronTheme.make_badge("【双陆反向明灯】", "rust")
			b2.tooltip_text = "连续 3 次刚买就跌或刚卖就涨，已获露米重点反向盯梢。"
			badges.add_child(b2)
		if _milestone_2000_badge:
			var b3 := IronTheme.make_badge("【2,000 金的执念】", "bronze")
			b3.tooltip_text = "股市盈利曾突破 2,000 金。现在收手的话，一切就都结束了哦。"
			badges.add_child(b3)
		v.add_child(badges)
	return card


func _build_portfolio_summary() -> Label:
	var value := 0
	var cost := 0
	var held := 0
	for sid_var in GameConstants.STOCK_ORDER:
		var st := _stock_state(str(sid_var))
		var sh := int(st.get("shares", 0))
		if sh <= 0:
			continue
		held += 1
		value += sh * int(st.get("price", 0))
		cost += sh * int(st.get("avgCost", 0))
	var month := int(_state.get("month", 3))
	var next_q := month + posmod(3 - month % 3, 3)
	var div_total := int(EconomyEngine.compute_quarterly_dividends(_state).total)
	if held == 0:
		return IronTheme.make_label("尚未持股。股价按月随战事、季节与行业景气涨跌，季末（3/6/9/12 月）按持仓派发分红。", 11, IronTheme.INK_SECONDARY, false, true)
	var pnl := value - cost
	var txt := "持有 %d 只 · 市值 %d 金 · 浮盈 %s 金 · %d月末预计分红 %d 金" % [held, value, IronTheme.fmt_signed(float(pnl)), next_q, div_total]
	return IronTheme.make_label(txt, 12, IronTheme.delta_color(float(pnl)), true, true)


func _stock_state(sid: String) -> Dictionary:
	var stocks: Dictionary = _state.get("stocks", {}) if _state.get("stocks", {}) is Dictionary else {}
	return stocks.get(sid, {}) if stocks.get(sid, {}) is Dictionary else {}


func _stock_series(sid: String) -> Array:
	var st := _stock_state(sid)
	var sdef: Dictionary = GameConstants.STOCK_DEFS[sid]
	var series: Array = (st.get("history", []) as Array).duplicate() if st.get("history", []) is Array else []
	series.append(int(st.get("price", sdef.basePrice)))
	return series


func _build_stock_section(ex_lv: int, gold: int) -> PanelContainer:
	var fee_pct := roundi(EconomyEngine.get_stock_fee_rate(_state) * 100.0)
	var status := IronTheme.make_badge(("%d 级，营业中 · 卖出印花税 %d%%" % [ex_lv, fee_pct]) if ex_lv > 0 else "未建成", "moss" if ex_lv > 0 else "rust")
	var sec := IronTheme.make_section("股市行情", status)
	var body: VBoxContainer = sec["body"]

	if ex_lv <= 0:
		var hint := HBoxContainer.new()
		hint.add_theme_constant_override("separation", 8)
		var hl := IronTheme.make_label("尚未开市：晋升地方领主并建成市场后，可在领地建造「黑铁交易所」。开市前可先观察行情。", 11, IronTheme.AMBER, false, true)
		hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hint.add_child(hl)
		var jb := Button.new()
		jb.text = "前往领地建设"
		IronTheme.style_button(jb, "steel", true)
		jb.pressed.connect(func() -> void: jump_to_territory.emit())
		hint.add_child(jb)
		body.add_child(hint)

	var cols: BoxContainer = VBoxContainer.new() if _is_narrow else HBoxContainer.new()
	cols.add_theme_constant_override("separation", 10)
	body.add_child(cols)

	var list := VBoxContainer.new()
	list.custom_minimum_size = Vector2.ZERO if _is_narrow else Vector2(240, 0)
	list.add_theme_constant_override("separation", 4)
	cols.add_child(list)
	for sid_var in GameConstants.STOCK_ORDER:
		list.add_child(_build_stock_row(str(sid_var)))

	var div_info := EconomyEngine.compute_quarterly_dividends(_state)
	list.add_child(_build_market_mood())
	if ex_lv > 0:
		list.add_child(_build_margin_box(gold))
	var div_txt := "本月季末，推进下月时派发股息（预计 %d 金）" % int(div_info.total) if bool(div_info.isQuarterEnd) else "3/6/9/12 月末按持仓派发约 2.5%% 景气分红（预计 %d 金）" % int(div_info.total)
	list.add_child(IronTheme.make_label(div_txt, 10, IronTheme.INK_MUTED, false, true))

	cols.add_child(_build_stock_detail(_selected_stock, ex_lv, gold))
	return sec["panel"]


func _exchange() -> Dictionary:
	return _state.get("exchange", {}) if _state.get("exchange", {}) is Dictionary else {}


func _build_market_mood() -> Label:
	var ex := _exchange()
	var sent := int(ex.get("sentiment", 0))
	var mood := "震荡"
	var col := IronTheme.INK_SECONDARY
	if sent >= GameConstants.STOCK_BULL_LINE:
		mood = "牛市"
		col = IronTheme.MOSS
	elif sent <= -GameConstants.STOCK_BULL_LINE:
		mood = "熊市"
		col = IronTheme.RUST_BRIGHT
	var txt := "市场大势：%s（情绪 %s）" % [mood, IronTheme.fmt_signed(float(sent))]
	if sent >= GameConstants.STOCK_BUBBLE_LINE:
		txt += " · 过热，谨防崩盘"
	if int(ex.get("crashCooldown", 0)) > 0:
		txt += " · 崩盘余波 %d 月" % int(ex.crashCooldown)
	var lbl := IronTheme.make_label(txt, 11, col, true, true)
	lbl.tooltip_text = "情绪每月向全市场周期回归，受宣战、议和、缺粮、通商、兴建与税率影响；每点情绪使各股月涨跌 ±%.2f%%。情绪 ≥%d 时可能泡沫破裂，≤-70 时恐慌崩盘。" % [GameConstants.STOCK_SENTIMENT_PCT, GameConstants.STOCK_BUBBLE_LINE]
	lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	return lbl


func _build_margin_box(gold: int) -> VBoxContainer:
	var ex := _exchange()
	var debt := int(ex.get("marginDebt", 0))
	var value := EconomyEngine.stock_holdings_value(_state)
	var room := EconomyEngine.margin_capacity(_state)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var info := "融资：负债 %d 金 · 持仓市值 %d 金 · 还可借 %d 金 · 月息 %s%%" % [debt, value, room, str(EconomyEngine.margin_interest_pct(_state))]
	var warn := debt > 0 and float(debt) > float(value) * float(GameConstants.MARGIN_LTV_PCT) / 100.0
	var lbl := IronTheme.make_label(info, 10, IronTheme.RUST_BRIGHT if warn else IronTheme.INK_MUTED, false, true)
	lbl.tooltip_text = "以股票持仓作押，最多借到持仓市值的 %d%%；负债超过市值 %d%% 时月末强制平仓偿债。利息每月计入支出。" % [GameConstants.MARGIN_LTV_PCT, GameConstants.MARGIN_CALL_PCT]
	lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_child(lbl)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 4)
	var amt := SpinBox.new()
	amt.min_value = 10
	amt.max_value = maxi(10, maxi(room, debt))
	amt.step = 10
	amt.value = clampi(100, 10, int(amt.max_value))
	amt.custom_minimum_size = Vector2(80, 0)
	row.add_child(amt)
	var b_borrow := Button.new()
	b_borrow.text = "融资借入"
	b_borrow.disabled = room < 10
	IronTheme.style_button(b_borrow, "danger", true)
	b_borrow.pressed.connect(func() -> void: action_requested.emit({"type": "MARGIN_LOAN", "mode": "borrow", "amount": mini(int(amt.value), room)}))
	row.add_child(b_borrow)
	var b_repay := Button.new()
	b_repay.text = "偿还"
	b_repay.disabled = debt <= 0 or gold <= 0
	IronTheme.style_button(b_repay, "ghost", true)
	b_repay.pressed.connect(func() -> void: action_requested.emit({"type": "MARGIN_LOAN", "mode": "repay", "amount": mini(int(amt.value), mini(debt, gold))}))
	row.add_child(b_repay)
	box.add_child(row)
	return box


func _build_order_row(sid: String, price: int, ex_lv: int) -> VBoxContainer:
	var o: Dictionary = (_exchange().get("orders", {}) as Dictionary).get(sid, {}) if _exchange().get("orders", {}) is Dictionary else {}
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var cur := "月末委托：未设置"
	if not o.is_empty():
		var parts: Array = []
		if int(o.get("takeProfit", 0)) > 0: parts.append("止盈 ≥%d" % int(o.takeProfit))
		if int(o.get("stopLoss", 0)) > 0: parts.append("止损 ≤%d" % int(o.stopLoss))
		if int(o.get("dca", 0)) > 0: parts.append("每月定投 %d 股" % int(o.dca))
		cur = "月末委托：" + "、".join(parts)
	box.add_child(IronTheme.make_label(cur, 10, IronTheme.INK_SECONDARY))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 4)
	row.add_theme_constant_override("v_separation", 3)
	var mk := func(label: String, val: int, lo: int, hi: int) -> SpinBox:
		row.add_child(IronTheme.make_label(label, 10, IronTheme.INK_MUTED))
		var sb := SpinBox.new()
		sb.min_value = lo
		sb.max_value = hi
		sb.step = 1
		sb.value = clampi(val, lo, hi)
		sb.custom_minimum_size = Vector2(70, 0)
		row.add_child(sb)
		return sb
	var sdef: Dictionary = GameConstants.STOCK_DEFS[sid]
	var tp: SpinBox = mk.call("止盈价", int(o.get("takeProfit", 0)), 0, int(sdef.maxPrice))
	var sl: SpinBox = mk.call("止损价", int(o.get("stopLoss", 0)), 0, maxi(0, price - 1))
	var dca: SpinBox = mk.call("定投股/月", int(o.get("dca", 0)), 0, GameConstants.STOCK_MAX_SHARES)
	var b_set := Button.new()
	b_set.text = "设置委托"
	b_set.disabled = ex_lv <= 0
	b_set.tooltip_text = "月末收盘后执行：涨到止盈价或跌到止损价即清仓（0 表示不设），定投每月按收盘价买入；全为 0 即撤销"
	IronTheme.style_button(b_set, "steel", true)
	b_set.pressed.connect(func() -> void: action_requested.emit({"type": "SET_STOCK_ORDER", "stockId": sid, "takeProfit": int(tp.value), "stopLoss": int(sl.value), "dca": int(dca.value)}))
	row.add_child(b_set)
	box.add_child(row)
	return box


func _build_stock_row(sid: String) -> Button:
	var sdef: Dictionary = GameConstants.STOCK_DEFS[sid]
	var st := _stock_state(sid)
	var price := int(st.get("price", sdef.basePrice))
	var chg := int(st.get("changePct", 0))
	var shares := int(st.get("shares", 0))

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 46)
	btn.toggle_mode = true
	btn.button_pressed = sid == _selected_stock
	IronTheme.style_button(btn, "nav_active" if sid == _selected_stock else "nav", false)
	btn.pressed.connect(func() -> void:
		_selected_stock = sid
		_rebuild()
	)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(row)

	var name_box := VBoxContainer.new()
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.alignment = BoxContainer.ALIGNMENT_CENTER
	name_box.add_theme_constant_override("separation", 0)
	name_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_box.add_child(IronTheme.make_label(str(sdef.name), 12, IronTheme.INK_PRIMARY, true))
	name_box.add_child(IronTheme.make_label(("%s · 持 %d 股" % [str(sdef.sector), shares]) if shares > 0 else str(sdef.sector), 10, IronTheme.INK_MUTED))
	row.add_child(name_box)

	var spark := StockChart.new()
	spark.compact = true
	spark.custom_minimum_size = Vector2(56, 26)
	spark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	spark.set_data(_stock_series(sid), int(sdef.basePrice))
	row.add_child(spark)

	var price_box := VBoxContainer.new()
	price_box.custom_minimum_size = Vector2(52, 0)
	price_box.alignment = BoxContainer.ALIGNMENT_CENTER
	price_box.add_theme_constant_override("separation", 0)
	price_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pl := IronTheme.make_label("%d" % price, 13, IronTheme.INK_PRIMARY, true)
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price_box.add_child(pl)
	var cl := IronTheme.make_label("%s%%" % IronTheme.fmt_signed(float(chg)), 10, IronTheme.delta_color(float(chg)))
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price_box.add_child(cl)
	row.add_child(price_box)
	return btn


func _build_stock_detail(sid: String, ex_lv: int, gold: int) -> VBoxContainer:
	var sdef: Dictionary = GameConstants.STOCK_DEFS[sid]
	var st := _stock_state(sid)
	var price := int(st.get("price", sdef.basePrice))
	var chg := int(st.get("changePct", 0))
	var shares := int(st.get("shares", 0))
	var avg_cost := int(st.get("avgCost", 0))
	var eligible := bool(st.get("dividendEligible", true)) and price >= int(sdef.basePrice)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)

	var head := HFlowContainer.new()
	head.add_theme_constant_override("h_separation", 6)
	head.add_theme_constant_override("v_separation", 4)
	var nl := IronTheme.make_label("%s（%s）" % [str(sdef.name), str(sdef.sector)], 14, IronTheme.INK_PRIMARY, true)
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(nl)
	head.add_child(IronTheme.make_badge("%d 金  %s%%" % [price, IronTheme.fmt_signed(float(chg))], "moss" if chg > 0 else ("rust" if chg < 0 else "default")))
	head.add_child(IronTheme.make_badge("景气分红" if eligible else "停发分红", "moss" if eligible else "default"))
	box.add_child(head)
	box.add_child(IronTheme.make_label(str(sdef.desc), 11, IronTheme.INK_SECONDARY, false, true))

	var chart := StockChart.new()
	chart.custom_minimum_size = Vector2(0, 200)
	chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart.set_data(_stock_series(sid), int(sdef.basePrice), avg_cost if shares > 0 else 0, int(_state.get("year", 1952)), int(_state.get("month", 3)))
	box.add_child(chart)

	var slogan_idx := (int(_state.get("year", 1952)) * 12 + int(_state.get("month", 3)) + GameConstants.STOCK_ORDER.find(sid)) % TOXIC_SLOGANS.size()
	box.add_child(IronTheme.make_label("※ %s" % TOXIC_SLOGANS[slogan_idx], 10, IronTheme.INK_MUTED, false, true))

	var info := "本月动因：%s" % str(st.get("note", "盘面随市微调"))
	if shares > 0:
		info = "持 %d 股 · 均价 %d 金 · 浮盈 %s 金 ｜ %s" % [shares, avg_cost, IronTheme.fmt_signed(float((price - avg_cost) * shares)), info]
	box.add_child(IronTheme.make_label(info, 11, IronTheme.INK_BODY, false, true))

	# 交易行：自选股数 + 买入/卖出，另留一键清仓
	var trade := HFlowContainer.new()
	trade.add_theme_constant_override("h_separation", 6)
	trade.add_theme_constant_override("v_separation", 4)
	box.add_child(trade)
	trade.add_child(IronTheme.make_label("股数", 11, IronTheme.INK_SECONDARY))
	var qty := SpinBox.new()
	qty.min_value = 1
	qty.max_value = GameConstants.STOCK_MAX_SHARES
	qty.step = 1
	qty.value = clampi(_trade_qty, 1, GameConstants.STOCK_MAX_SHARES)
	qty.custom_minimum_size = Vector2(86, 0)
	trade.add_child(qty)
	var b_buy := Button.new()
	IronTheme.style_button(b_buy, "moss", true)
	trade.add_child(b_buy)
	var b_sell := Button.new()
	IronTheme.style_button(b_sell, "default", true)
	trade.add_child(b_sell)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trade.add_child(sp)
	var b_all := Button.new()
	var q_all := EconomyEngine.quote_stock_trade(_state, sid, "sell", maxi(1, shares))
	b_all.text = ("清仓 · 得%d金" % int(q_all.get("netGold", 0))) if shares > 0 else "清仓"
	b_all.disabled = ex_lv <= 0 or shares <= 0
	b_all.tooltip_text = "卖出全部 %d 股，扣印花税 %d 金" % [shares, int(q_all.get("feeGold", 0))]
	IronTheme.style_button(b_all, "ghost", true)
	b_all.pressed.connect(func() -> void:
		_record_trade_action(sid, "sell", shares)
		action_requested.emit({"type": "TRADE_STOCK", "stockId": sid, "mode": "sell", "shares": shares})
	)
	trade.add_child(b_all)

	var seen_evts: Array = _state.get("seenEventIds", []) if _state.get("seenEventIds", []) is Array else []
	var lev_used := seen_evts.has("evt_exchange_leverage_temptation")
	var b_lev := Button.new()
	b_lev.text = "杠杆已受限" if lev_used else "申请黑铁杠杆"
	b_lev.disabled = ex_lv <= 0 or lev_used
	b_lev.tooltip_text = "本局已触发百舌港钱庄高杠杆风控审查" if lev_used else "向百舌港钱庄申请十倍黑铁杠杆重仓搏一把"
	IronTheme.style_button(b_lev, "danger" if not lev_used else "ghost", true)
	b_lev.pressed.connect(func() -> void: action_requested.emit({"type": "REQUEST_LEVERAGE"}))
	trade.add_child(b_lev)
	box.add_child(_build_order_row(sid, price, ex_lv))
	box.add_child(IronTheme.make_label("※ 交易所监察：买卖后两个月内亲自推出利好（利空）该行业的举措，可能被认定为内幕交易，罚没并损声望。", 10, IronTheme.INK_MUTED, false, true))

	var refresh := func(v: float) -> void:
		var n := int(v)
		_trade_qty = n
		var qb := EconomyEngine.quote_stock_trade(_state, sid, "buy", n)
		var cost := int(qb.get("netGold", 999999))
		var is_allin := gold > 0 and cost >= maxi(1, int(floor(float(gold) * 0.80))) and gold >= cost
		b_buy.text = ("赌上国库 · %d金" % cost) if is_allin else ("买入 · %d金" % cost)
		b_buy.disabled = ex_lv <= 0 or shares + n > GameConstants.STOCK_MAX_SHARES or gold < cost
		if gold < cost:
			b_buy.tooltip_text = "国库保证金已经见底了哦，要先征税、卖点物资，还是去领地多修两座市场？"
		else:
			b_buy.tooltip_text = "买入 %d 股，股价 %d→%d 金（单只上限 %d 股）" % [n, int(qb.get("startPrice", price)), int(qb.get("endPrice", price)), GameConstants.STOCK_MAX_SHARES]
		var qs := EconomyEngine.quote_stock_trade(_state, sid, "sell", n)
		b_sell.text = "卖出 · 得%d金" % int(qs.get("netGold", 0)) if shares >= n else "卖出"
		b_sell.disabled = ex_lv <= 0 or shares < n
		b_sell.tooltip_text = "卖出 %d 股，扣印花税 %d 金" % [n, int(qs.get("feeGold", 0))] if shares >= n else "持股不足 %d 股" % n
	refresh.call(qty.value)
	qty.value_changed.connect(refresh)
	b_buy.pressed.connect(func() -> void:
		var n := int(qty.value)
		var qb := EconomyEngine.quote_stock_trade(_state, sid, "buy", n)
		var cost := int(qb.get("netGold", 999999))
		if gold > 0 and cost >= maxi(1, int(floor(float(gold) * 0.80))) and _pending_allin_sid != sid:
			_pending_allin_sid = sid
			_pending_allin_shares = n
			_pending_allin_cost = cost
			_rebuild()
			return
		_record_trade_action(sid, "buy", n)
		action_requested.emit({"type": "TRADE_STOCK", "stockId": sid, "mode": "buy", "shares": n})
	)
	b_sell.pressed.connect(func() -> void:
		var n := int(qty.value)
		_record_trade_action(sid, "sell", n)
		action_requested.emit({"type": "TRADE_STOCK", "stockId": sid, "mode": "sell", "shares": n})
	)

	if _pending_allin_sid == sid:
		var warn_box := PanelContainer.new()
		warn_box.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.RUST_SUBTLE, IronTheme.RUST_BORDER, 4, 1, 10, 6))
		var wr := HBoxContainer.new()
		wr.add_theme_constant_override("separation", 8)
		warn_box.add_child(wr)
		var wl := IronTheme.make_label("真的要全仓压上 %d 股（%d 金）吗？露米：「心跳已经开始加速了呢……本交易所不提供胃药报销服务。」" % [_pending_allin_shares, _pending_allin_cost], 11, IronTheme.RUST_BRIGHT, false, true)
		wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wr.add_child(wl)
		var b_go := Button.new()
		b_go.text = "赌上未来，确认建仓！"
		IronTheme.style_button(b_go, "danger", true)
		b_go.pressed.connect(func() -> void:
			var sh_go := _pending_allin_shares
			_record_trade_action(sid, "buy", sh_go)
			action_requested.emit({"type": "TRADE_STOCK", "stockId": sid, "mode": "buy", "shares": sh_go})
		)
		wr.add_child(b_go)
		var b_cancel := Button.new()
		b_cancel.text = "冷静一下"
		IronTheme.style_button(b_cancel, "ghost", true)
		b_cancel.pressed.connect(func() -> void:
			_pending_allin_sid = ""
			_rebuild()
		)
		wr.add_child(b_cancel)
		box.add_child(warn_box)
	return box


func _build_company_section(ex_lv: int, gold: int) -> PanelContainer:
	var companies: Array = _state.get("companies", []) if _state.get("companies", []) is Array else []
	var cap := EconomyEngine.get_company_cap(_state)
	var sec := IronTheme.make_section("我的公司", IronTheme.make_label("%d / %d 家" % [companies.size(), cap], 12, IronTheme.INK_SECONDARY))
	var body: VBoxContainer = sec["body"]
	if ex_lv <= 0:
		body.add_child(IronTheme.make_label("交易所开市后可创办公司：每个行业一家，出资按该行业建筑规模计，利润随建筑等级与同行业股价浮动。", 11, IronTheme.INK_MUTED, false, true))
		return sec["panel"]

	for c_var in companies:
		if c_var is Dictionary:
			body.add_child(_build_company_row(c_var as Dictionary, gold))

	var open_secs: Array = []
	var founded := {}
	for c_var in companies:
		if c_var is Dictionary:
			founded[str((c_var as Dictionary).get("sector", ""))] = true
	for sec_id in GameConstants.COMPANY_SECTOR_ORDER:
		if not founded.has(str(sec_id)):
			open_secs.append(str(sec_id))
	if open_secs.is_empty():
		return sec["panel"]
	var ban_left := int(_exchange().get("creditBanUntil", 0)) - int(_state.get("turn", 1))
	if ban_left > 0:
		body.add_child(IronTheme.make_label("旗下公司破产，交易所信用受损：还需 %d 个月方可再创办公司。" % ban_left, 11, IronTheme.RUST_BRIGHT, false, true))
		return sec["panel"]
	if companies.size() >= cap:
		body.add_child(IronTheme.make_label("当前爵位最多经营 %d 家公司，晋爵后可再创办（公爵 2 家，皇帝 3 家）。" % cap, 11, IronTheme.INK_MUTED, false, true))
		return sec["panel"]

	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 4)
	row.add_child(IronTheme.make_label("创办新公司", 12, IronTheme.INK_SECONDARY, true))
	var pick := OptionButton.new()
	for sec_id in open_secs:
		var sdef: Dictionary = GameConstants.COMPANY_SECTORS[sec_id]
		pick.add_item("%s行业" % str(sdef.name))
		pick.set_item_metadata(pick.item_count - 1, sec_id)
	row.add_child(pick)
	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "公司名（可留空）"
	name_edit.max_length = 12
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_edit)
	var preview := IronTheme.make_label("", 11, IronTheme.INK_MUTED)
	row.add_child(preview)
	var b_found := Button.new()
	IronTheme.style_button(b_found, "moss", true)
	row.add_child(b_found)
	var on_pick := func(idx: int) -> void:
		var sec_id := str(pick.get_item_metadata(idx))
		var sdef: Dictionary = GameConstants.COMPANY_SECTORS[sec_id]
		var est_fin := EconomyEngine.company_finance(_state, {"sector": sec_id}, {}, true)
		var gain := int(est_fin.premium) - int(est_fin.overhead)
		var cost := EconomyEngine.company_found_cost(_state, sec_id)
		preview.text = "成熟期月利约 %d 金（较国库自营 %s 金/月）· 头 %d 个月爬坡" % [int(est_fin.profit), IronTheme.fmt_signed(float(gain)), GameConstants.COMPANY_RAMP_MONTHS]
		b_found.text = "创办 · %d金" % cost
		b_found.disabled = gold < cost
		b_found.tooltip_text = "出资 = %d 基础 + %d × 本行业建筑投产等级（%d 级）\n公司接手这些建筑的金币产出与维护费，另得商业化收益、付管理费；%s" % [GameConstants.COMPANY_FOUND_COST, GameConstants.COMPANY_FOUND_COST_PER_LEVEL, EconomyEngine.company_sector_levels(_state, sec_id), ("回本约 %d 个月" % ceili(float(cost) / float(gain))) if gain > 0 else "行情低迷时可能入不敷出"]
		var bnames: Array = []
		for bt in sdef.buildings:
			bnames.append(str((GameConstants.BUILDING_DEFS.get(bt, {}) as Dictionary).get("name", bt)))
		pick.tooltip_text = "利润来源：%s 的投产等级；行情跟随「%s」股价" % ["、".join(bnames), str(GameConstants.STOCK_DEFS[str(sdef.stockId)].name)]
	on_pick.call(0)
	pick.item_selected.connect(on_pick)
	b_found.pressed.connect(func() -> void:
		action_requested.emit({"type": "FOUND_COMPANY", "sector": str(pick.get_item_metadata(pick.selected)), "name": name_edit.text.strip_edges()}))
	body.add_child(row)
	return sec["panel"]


func _build_company_row(c: Dictionary, gold: int) -> BoxContainer:
	var cid := str(c.get("id", ""))
	var sdef: Dictionary = GameConstants.COMPANY_SECTORS.get(str(c.get("sector", "")), {})
	var listed := bool(c.get("listed", false))
	var pub := int(c.get("publicPct", 0))
	var price := int(c.get("price", 1))
	var fin := EconomyEngine.company_finance(_state, c)
	var profit := int(fin.profit)
	var mine := roundi(float(maxi(0, profit)) * float(100 - pub) / 100.0)
	var capital := int(c.get("capital", GameConstants.COMPANY_FOUND_COST))

	var row: BoxContainer = VBoxContainer.new() if _is_narrow else HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 1)
	if not _is_narrow:
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", 6)
	top.add_theme_constant_override("v_separation", 3)
	top.add_child(IronTheme.make_label(str(c.get("name", "")), 13, IronTheme.INK_PRIMARY, true))
	top.add_child(IronTheme.make_badge(str(sdef.get("name", "")), "steel"))
	top.add_child(IronTheme.make_badge(("上市 · 公众 %d%%" % pub) if listed else "私营", "moss" if listed else "default"))
	info.add_child(top)
	var line := ("月利 %d 金 · 归你 %d 金" % [profit, mine]) if profit >= 0 else ("月亏 %d 金 · 由公司净资产承担" % -profit)
	line += (" · 市值 %d 金（%s%%）" % [price, IronTheme.fmt_signed(float(int(c.get("changePct", 0))))]) if listed else " · 估值约 %d 金 · 已经营 %d 月" % [price, EconomyEngine.company_age_months(_state, c)]
	var line_lbl := IronTheme.make_label(line, 11, IronTheme.INK_BODY if profit >= 0 else IronTheme.RUST_BRIGHT)
	line_lbl.tooltip_text = "营收 %d = 划转建筑金币 %d + 商业化收益 %d（爬坡 %d%%）\n成本 %d = 划转建筑维护 %d + 管理费 %d\n已注资产业 %d 级；划转部分不再计入国库建筑收入与维护" % [
		int(fin.revenue), int(fin.transferBuildingGold) + int(fin.transferIndustryGold), int(fin.premium), int(fin.rampPct),
		int(fin.cost), int(fin.transferUpkeep), int(fin.overhead), int(fin.fundedLevels)]
	line_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	info.add_child(line_lbl)
	info.add_child(IronTheme.make_label("营收 %d · 成本 %d · 企业税 %d · 净资产 %d 金%s" % [int(fin.revenue), int(fin.cost), int(fin.tax), capital, (" · 爬坡 %d%%" % int(fin.rampPct)) if int(fin.rampPct) < 100 else ""], 10, IronTheme.INK_MUTED))
	var extra: Array = []
	if c.has("reportedProfit"):
		extra.append("上季月均税后利润 %d 金" % int(c.reportedProfit))
	var fh: Dictionary = c.get("foreignHolders", {}) if c.get("foreignHolders", {}) is Dictionary else {}
	if not fh.is_empty():
		var hs: Array = []
		for fid in fh.keys():
			hs.append("%s %d%%" % [str(GameConstants.lookup(_state.get("factions", []), str(fid)).get("name", fid)), int(fh[fid])])
		extra.append("外资：" + "、".join(hs))
	if not extra.is_empty():
		info.add_child(IronTheme.make_label(" · ".join(extra), 10, IronTheme.INK_MUTED, false, true))
	row.add_child(info)

	var payout_pick := OptionButton.new()
	for po in GameConstants.COMPANY_PAYOUT_OPTIONS:
		payout_pick.add_item("分红 %d%%" % int(po))
		payout_pick.set_item_metadata(payout_pick.item_count - 1, int(po))
		if int(po) == int(c.get("payoutPct", 100)):
			payout_pick.select(payout_pick.item_count - 1)
	payout_pick.tooltip_text = "税后利润按此比例派发给股东（你按持股分得），其余留存转入公司净资产：抗亏损、抬估值"
	payout_pick.item_selected.connect(func(idx: int) -> void: action_requested.emit({"type": "SET_COMPANY_PAYOUT", "companyId": cid, "pct": int(payout_pick.get_item_metadata(idx))}))
	row.add_child(payout_pick)

	var unfunded := EconomyEngine.company_unfunded_levels(_state, c)
	if unfunded > 0:
		var add_total := GameConstants.COMPANY_FOUND_COST_PER_LEVEL * unfunded
		var add_cost := roundi(float(add_total) * float(100 - pub) / 100.0)
		var b_add := Button.new()
		b_add.text = "增资 +%d级 · %d金" % [unfunded, add_cost]
		b_add.disabled = gold < add_cost
		b_add.tooltip_text = "本行业新增 %d 级建筑尚未并入公司（其收益与维护仍归国库）；按每级 %d 金注资并入%s" % [unfunded, GameConstants.COMPANY_FOUND_COST_PER_LEVEL, "，公众股东按持股认缴其余" if pub > 0 else ""]
		IronTheme.style_button(b_add, "moss", true)
		b_add.pressed.connect(func() -> void: action_requested.emit({"type": "EXPAND_COMPANY", "companyId": cid}))
		row.add_child(b_add)

	if listed:
		var series: Array = (c.get("history", []) as Array).duplicate() if c.get("history", []) is Array else []
		series.append(price)
		var spark := StockChart.new()
		spark.compact = true
		spark.custom_minimum_size = Vector2(90, 30)
		spark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spark.set_data(series, 0, 0, int(_state.get("year", 1952)), int(_state.get("month", 3)))
		row.add_child(spark)
		var step := GameConstants.COMPANY_TRADE_STEP_PCT
		var fee := GameConstants.COMPANY_FEE_PCT
		var b_sell := Button.new()
		var sell_gain := roundi(float(step * price) * float(100 - fee) / 10000.0)
		b_sell.text = "增发%d%% · 得%d金" % [step, sell_gain]
		b_sell.disabled = pub + step > GameConstants.COMPANY_MAX_PUBLIC_PCT
		b_sell.tooltip_text = "再卖出 %d%% 股份；公众持股上限 %d%%，你始终控股" % [step, GameConstants.COMPANY_MAX_PUBLIC_PCT]
		IronTheme.style_button(b_sell, "default", true)
		b_sell.pressed.connect(func() -> void: action_requested.emit({"type": "TRADE_COMPANY", "companyId": cid, "mode": "sell", "pct": step}))
		row.add_child(b_sell)
		var bb := mini(step, pub)
		var bb_cost := roundi(float(bb * price) * float(100 + fee) / 10000.0)
		var b_buy := Button.new()
		b_buy.text = "回购%d%% · %d金" % [bb, bb_cost]
		b_buy.disabled = gold < bb_cost
		b_buy.tooltip_text = "从公众手中买回股份；全数回购后公司退市转为私营"
		IronTheme.style_button(b_buy, "ghost", true)
		b_buy.pressed.connect(func() -> void: action_requested.emit({"type": "TRADE_COMPANY", "companyId": cid, "mode": "buyback", "pct": bb}))
		row.add_child(b_buy)
	else:
		var wait := GameConstants.COMPANY_IPO_MIN_MONTHS - EconomyEngine.company_age_months(_state, c)
		for pct_var in GameConstants.COMPANY_IPO_PCTS:
			var pct := int(pct_var)
			var raise := roundi(float(pct * price) * float(100 - GameConstants.COMPANY_FEE_PCT) / 10000.0)
			var b_ipo := Button.new()
			b_ipo.text = "上市卖%d%% · 得%d金" % [pct, raise]
			b_ipo.tooltip_text = "出售 %d%% 股份一次募得 %d 金；此后公众分走 %d%% 月利，股价按利润与行业行情涨跌" % [pct, raise, pct]
			if wait > 0:
				b_ipo.disabled = true
				b_ipo.tooltip_text = "须经营满 %d 个月方可上市（还差 %d 个月）；估值随盈利记录逐月上升" % [GameConstants.COMPANY_IPO_MIN_MONTHS, wait]
			IronTheme.style_button(b_ipo, "default", true)
			b_ipo.pressed.connect(func() -> void: action_requested.emit({"type": "IPO_COMPANY", "companyId": cid, "pct": pct}))
			row.add_child(b_ipo)
	return row


func _build_market_section(gold: int) -> PanelContainer:
	var depth_pct := roundi((1.0 - EconomyEngine.get_market_depth_factor(_state)) * 100.0)
	var sec := IronTheme.make_section("物资商栈", IronTheme.make_label(("通商稳价 · 波动 -%d%%" % depth_pct) if depth_pct > 0 else "买涨卖跌 · 月末回归均价", 12, IronTheme.INK_SECONDARY))
	var body: VBoxContainer = sec["body"]
	var resources: Dictionary = _state.get("resources", {})
	var market_map: Dictionary = _state.get("market", {}) if _state.get("market", {}) is Dictionary else {}
	body.add_child(IronTheme.make_label("分级开市：粮木石草与铁矿石须有市场；金属·工具·武器与魔晶原石须交易所 1 级，魔材 3 级。购入魔材另需法师塔或炼金室，每级每月限购 %d。" % GameConstants.MAGIC_BUY_QUOTA_PER_LEVEL, 10, IronTheme.INK_MUTED, false, true))

	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	body.add_child(grid)
	for h in ["物资", "行情", "持有", "余货", "", "", "", ""]:
		var head := IronTheme.make_label(h, 11, IronTheme.INK_MUTED)
		if h != "物资": head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(head)

	for res_key in TRADABLE_RESOURCES:
		var m_idx := int(market_map.get(res_key, 100))
		var stock := int(floor(float(resources.get(res_key, 0.0))))
		var nl := IronTheme.make_label(IronTheme.res_name(res_key), 12, IronTheme.INK_PRIMARY, true)
		nl.name = "Market_" + str(res_key)
		nl.custom_minimum_size = Vector2(56 if _is_narrow else 72, 0)
		grid.add_child(nl)
		var idx_col := IronTheme.MOSS_BRIGHT if m_idx >= 112 else (IronTheme.RUST_BRIGHT if m_idx <= 88 else IronTheme.INK_SECONDARY)
		var idx_txt := ("紧俏 %d%%" % m_idx) if m_idx >= 112 else (("滞销 %d%%" % m_idx) if m_idx <= 88 else "%d%%" % m_idx)
		var il := IronTheme.make_number(idx_txt, 12, idx_col)
		il.custom_minimum_size = Vector2(54 if _is_narrow else 64, 0)
		grid.add_child(il)
		for amount: int in [stock, EconomyEngine.local_supply(_state, res_key)]:
			var held := IronTheme.make_number(str(amount), 12, IronTheme.INK_MUTED if amount == 0 else IronTheme.INK_BODY)
			held.custom_minimum_size = Vector2(36 if _is_narrow else 44, 0)
			grid.add_child(held)
		for spec in [["buy", 10], ["buy", 50], ["sell", 10], ["sell", 50]]:
			var mode := str(spec[0])
			var amt := int(spec[1])
			var q := EconomyEngine.quote_market_trade(_state, res_key, mode, amt)
			var total := int(q.get("totalGold", 0))
			var access := EconomyEngine.get_market_trade_access(_state, res_key, mode)
			var b := Button.new()
			b.text = ("买%d · %d金" if mode == "buy" else "卖%d · %d金") % [amt, total]
			b.disabled = (gold < total or amt > EconomyEngine.local_supply(_state,res_key)) if mode == "buy" else stock < amt
			b.tooltip_text = "行情 %d%% → %d%%" % [int(q.get("startIndex", m_idx)), int(q.get("endIndex", m_idx))]
			if not bool(access.get("ok", false)):
				b.disabled = true
				b.tooltip_text = str(access.get("reason", ""))
			elif access.has("quotaLeft"):
				b.tooltip_text += "\n本月魔材采购余额 %d" % int(access.quotaLeft)
				if amt > int(access.quotaLeft):
					b.disabled = true
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			IronTheme.style_button(b, "moss" if mode == "buy" else "default", true)
			b.pressed.connect(func() -> void: action_requested.emit({"type": "MARKET_TRADE", "resource": res_key, "mode": mode, "amount": amt}))
			grid.add_child(b)

	var auto_preview := EconomyEngine.preview_auto_trades(_state)
	var auto_items: Array = auto_preview.items
	var est_gold := int(auto_preview.estGoldDelta)
	var auto_hdr := HBoxContainer.new()
	auto_hdr.add_theme_constant_override("separation", 8)
	auto_hdr.add_child(IronTheme.make_label("每月自动贸易", 12, IronTheme.BRONZE_BRIGHT, true))
	var badge_txt := ("预计月净金 %+d · %d 项委托" % [est_gold, auto_items.size()]) if not auto_items.is_empty() else "未设常驻委托"
	var forecast := IronTheme.make_label(badge_txt, 12, IronTheme.INK_BODY if not auto_items.is_empty() else IronTheme.INK_MUTED)
	var details: Array[String] = []
	for item: Dictionary in auto_items:
		var label := "买入" if item.mode == "buy" else "卖出"
		var amount := -int(item.estGold) if item.mode == "buy" else int(item.estGold)
		var reason := " · " + str(item.reason) if not item.reason.is_empty() else ""
		details.append("%s%s %d/%d · %+d 金%s" % [label, IronTheme.res_name(item.resource), item.amount, item.requested, amount, reason])
	forecast.mouse_filter = Control.MOUSE_FILTER_PASS
	forecast.tooltip_text = "\n".join(details)
	auto_hdr.add_child(forecast)
	body.add_child(auto_hdr)
	body.add_child(IronTheme.make_label("月末按当时市场实时行情自动执行；国库不足时跳过买入，库存不足时按现有库存卖出。", 10, IronTheme.INK_MUTED, false, true))

	var orders_var: Variant = _state.get("autoTrades", {})
	var orders: Dictionary = orders_var if orders_var is Dictionary else {}
	# 每种物资一个下拉框，代替原先每行七个按钮
	var auto_grid := GridContainer.new()
	auto_grid.name = "AutoTrades"
	auto_grid.columns = 2 if _is_narrow else 4
	auto_grid.add_theme_constant_override("h_separation", 10)
	auto_grid.add_theme_constant_override("v_separation", 6)
	body.add_child(auto_grid)
	for res_key in TRADABLE_RESOURCES:
		var ov: Variant = orders.get(res_key, null)
		var cur_mode := str((ov as Dictionary).get("mode", "")) if ov is Dictionary else ""
		var cur_amt := int((ov as Dictionary).get("amount", 0)) if ov is Dictionary else 0
		var active := cur_amt > 0
		var anl := IronTheme.make_label(IronTheme.res_name(res_key), 12, IronTheme.INK_PRIMARY if active else IronTheme.INK_SECONDARY, active)
		anl.custom_minimum_size = Vector2(66, 0)
		auto_grid.add_child(anl)
		var pick := OptionButton.new()
		pick.name = "Auto_" + res_key
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		IronTheme.style_button(pick, "selected" if active else "default", true)
		pick.add_item("不自动交易")
		var choices: Array = [["none", 0]]
		var specs: Array = [["buy", 10], ["buy", 25], ["buy", 50], ["sell", 10], ["sell", 25], ["sell", 50]]
		if active and not specs.any(func(x: Array) -> bool: return x[0] == cur_mode and x[1] == cur_amt): specs.append([cur_mode, cur_amt])
		var reasons: Array[String] = []
		for spec: Array in specs:
			var access := EconomyEngine.get_market_trade_access(_state, res_key, spec[0])
			pick.add_item("每月%s %d" % ["买入" if spec[0] == "buy" else "卖出", spec[1]])
			choices.append(spec)
			var at := pick.item_count - 1
			if spec[0] == cur_mode and spec[1] == cur_amt: pick.select(at)
			elif not bool(access.get("ok", false)):
				pick.set_item_disabled(at, true)
				var why := str(access.get("reason", ""))
				if not reasons.has(why): reasons.append(why)
		pick.disabled = not active and range(1, pick.item_count).all(func(at: int) -> bool: return pick.is_item_disabled(at))
		pick.tooltip_text = "\n".join(reasons) if not reasons.is_empty() else "设定每月自动买卖的数量"
		pick.item_selected.connect(func(at: int) -> void: action_requested.emit({"type": "SET_AUTO_TRADE", "resource": res_key, "mode": choices[at][0], "amount": choices[at][1]}))
		auto_grid.add_child(pick)
	return sec["panel"]

func focus_resource(key: String) -> void:
	_regional = key not in TRADABLE_RESOURCES
	if _regional and key in Trade.GOODS: _goods = key
	var scroll := get_child(0) as ScrollContainer
	scroll.scroll_vertical = 0
	await get_tree().process_frame
	await get_tree().process_frame
	var target := find_child("Market_" + key, true, false) as Control
	if target != null: scroll.ensure_control_visible(target)


func open_market(partner: String) -> void:
	_partner = partner
	_regional = true
	(get_child(0) as ScrollContainer).scroll_vertical = 0

func _market_button(caption: String, callback: Callable, variant := "default") -> Button:
	var b := Button.new()
	b.text = caption
	IronTheme.style_button(b, variant, true)
	b.pressed.connect(callback)
	return b

func _market_action(body: Control, caption: String, a: Dictionary, variant := "default") -> Button:
	var b := _market_button(caption,func(): action_requested.emit(a),variant)
	body.add_child(b)
	return b

func _trade_note(parent: Control, line: String, color := IronTheme.INK_SECONDARY) -> void:
	parent.add_child(IronTheme.make_label(line,13,color,false,true))

func _regional_view() -> void:
	var c: Dictionary = _state.commerce
	var net := Trade.network(_state)
	var ids := []
	for id in c.posts:
		if Trade.known(_state,id): ids.append(id)
	if _partner not in ids: _partner = "" if ids.is_empty() else ids.front()
	var union := str(c.leader)
	var section := IronTheme.make_section("国家市场" if union == "" else "共同市场 · "+Trade.title(_state,union)+" 主导",IronTheme.make_label("已发现 %d 处" % ids.size(), 12, IronTheme.INK_SECONDARY))
	_content.add_child(section.panel)
	var body: VBoxContainer = section.body
	if net.sites.is_empty():
		_trade_note(body,"派斥候探明地图上的「商」字据点，即可向行商买卖。晋升地方领主后，建成市场与贸易中心可开通国家商路。")
	else:
		var hubs := HFlowContainer.new()
		body.add_child(hubs)
		for site in net.sites:
			var primary: bool = site == net.sites[0]
			_market_action(hubs,("%s%s · 余 %d/%d" % ["主站 " if primary else "",site.name,site.cap-int(c.used.get(site.id,0)),site.cap]),{"type":"MARKET_HUB","partner":site.id}).disabled = primary
		_trade_note(body,"优先从主站出发，断路时改走其他站。可点击分站迁移主站。")
	for resource in c.orders:
		var order: Dictionary = c.orders[resource]
		var summary := HBoxContainer.new()
		body.add_child(summary)
		var term := " · 合同余 %d 月，货价 %d" % [order.term,order.fixed] if order.has("term") else ""
		summary.add_child(IronTheme.make_label("%s · %s%s ×%d%s" % [Trade.title(_state,order.partner),"采购" if order.mode == "buy" else "出口",IronTheme.res_name(resource),order.amount,term],12,IronTheme.BRONZE_BRIGHT))
		_market_action(summary,"撤单",{"type":"REGIONAL_ORDER","resource":resource,"mode":"cancel"})
	var tabs := HFlowContainer.new()
	body.add_child(tabs)
	for id in ids:
		var tab := _market_button(("行商  " if c.posts[id].neutral else "盟  " if id in c.members else "") + Trade.title(_state,id),func():
			_partner = id
			_rebuild(),"moss" if id == _partner else "default")
		tabs.add_child(tab)
	if _partner != "":
		var lane := Trade.route(_state,net,_partner)
		if lane.has("error"):
			_trade_note(body,lane.error,IronTheme.AMBER)
			if lane.has("blockedHexId"):
				var locate := _market_button("在地图上定位断点",trade_block_requested.emit.bind(lane.blockedHexId,lane.error),"bronze")
				locate.name = "LocateTradeBlock"
				locate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				body.add_child(locate)
		else:
			if lane.enclaveFee > 0:
				_trade_note(body,"飞地接驳费每件 %d 金，已计入运税。打通至庄园的陆路可免除。" % lane.enclaveFee,IronTheme.AMBER)
			_trade_note(body,"%s  →  %s    ·    %s  %d 格    ·    余 %d 运力    ·    过境 %d 国" % [lane.from,Trade.title(_state,_partner),"海运" if lane.sea else "陆路",lane.path.size()-1,lane.left,lane.transit.size()],IronTheme.BRONZE_BRIGHT)
			_goods_view(lane)
	var bloc := IronTheme.make_section("贸易联盟",IronTheme.make_label("内部免税 · 主导国收 1%", 12, IronTheme.INK_SECONDARY))
	_content.add_child(bloc.panel)
	var actions := HFlowContainer.new()
	bloc.body.add_child(actions)
	if union == "":
		_market_action(actions,"创建联盟",{"type":"MARKET_UNION","mode":"found"}).disabled = net.sites.is_empty() or _state.stage not in ["king","emperor"]
	else:
		_market_action(actions,"解散联盟" if union == "player" else "退出联盟",{"type":"MARKET_UNION","mode":"leave"})
	for id in ids:
		if c.posts[id].neutral: continue
		var f := GameConstants.lookup(_state.factions,id)
		if union == "" and f.tier not in ["kingdom","empire"]: continue
		if union not in ["","player"]: continue
		var mode := "remove" if id in c.members else "invite" if union == "player" else "join"
		var btn := _market_action(actions,{"remove":"移出","invite":"邀请","join":"加入"}[mode]+str(f.shortName),{"type":"MARKET_UNION","mode":mode,"partner":id})
		btn.disabled = mode != "remove" and (net.sites.is_empty() or f.atWarWithPlayer or not (f.hasTradePact or f.hasAlliance or f.isVassalOfPlayer))
	_trade_note(bloc.body,"国王可在贸易中心创建联盟。与对方通商、结盟或签订附庸契约后，可加入其市场或邀请入盟。成员共享行情，货物按实际商路交付。")
	for line in c.reports: _trade_note(bloc.body,str(line))

func _goods_view(lane: Dictionary) -> void:
	var p: Dictionary = _state.commerce.posts[_partner]
	var section := IronTheme.make_section(Trade.title(_state,_partner)+" · 现货", IronTheme.make_label("各国共享库存" if p.neutral else "国家贸易中心", 12, IronTheme.INK_SECONDARY))
	_content.add_child(section.panel)
	var body: VBoxContainer = section.body
	var items := HFlowContainer.new()
	body.add_child(items)
	for k in Trade.GOODS:
		var b := _market_button(IronTheme.res_name(k)+"  "+str(p.stock[k]),func():
			_goods = k
			_rebuild(),"bronze" if k == _goods else "default")
		b.name = "Market_" + str(k)
		items.add_child(b)
	var k := _goods
	var buy := Trade.quote(_state,_partner,k,"buy",lane)
	var sell := Trade.quote(_state,_partner,k,"sell",lane)
	_trade_note(body,"%s   ·   我方库存 %d    行情 %d%%    货价 %d 金    运税 %d 金（含关税 %d）    占用 %d 运力 / 件" % [IronTheme.res_name(k),_state.resources[k],buy.index,buy.price,buy.fees,buy.tariff,buy.weight],IronTheme.BRONZE_BRIGHT)
	var bar := HFlowContainer.new()
	body.add_child(bar)
	for n in [1,5,10,20]:
		bar.add_child(_market_button("×%d" % n,func():
			_lots = n
			_rebuild(),"bronze" if _lots == n else "default"))
	for mode in ["buy","sell"]:
		var q: Dictionary = buy if mode == "buy" else sell
		var label := "购入" if mode == "buy" else "售出"
		var text := "%s %d 金 · 最多 %d" % [label,maxi(0,q.unit)*_lots,q.max] if q.unit > 0 else "运税高于货价"
		_market_action(bar,text,{"type":"REGIONAL_TRADE","partner":_partner,"resource":k,"mode":mode,"amount":_lots},"moss" if mode == "buy" else "default").disabled = q.max < _lots
	var o: Dictionary = _state.commerce.orders.get(k,{})
	var order := IronTheme.make_section("月末订单 · "+IronTheme.res_name(k),IronTheme.make_label("下月可用", 12, IronTheme.INK_SECONDARY))
	_content.add_child(order.panel)
	if not o.is_empty():
		_trade_note(order.body,"执行中 · %s  %s  每月最多 %d 件" % [Trade.title(_state,o.partner),"采购" if o.mode == "buy" else "出口",o.amount],IronTheme.AMBER)
	var fields := HFlowContainer.new()
	order.body.add_child(fields)
	var values := {}
	for field in [["low","补货线",5],["high","目标库存",20],["maxPrice","最高买价",buy.unit],["minPrice","最低卖价",1],["budget","月预算",100],["amount","月限量",10]]:
		var box := VBoxContainer.new()
		fields.add_child(box)
		box.add_child(IronTheme.make_label(field[1],12,IronTheme.INK_SECONDARY))
		var input := SpinBox.new()
		input.max_value = 99999
		input.value = o.get(field[0],field[2])
		input.custom_minimum_size.x = 88
		box.add_child(input)
		values[field[0]] = input
	_trade_note(order.body,"低于补货线时买至目标，或只售出超出目标的部分。同一物资保留一笔订单。")
	var row := HFlowContainer.new()
	order.body.add_child(row)
	for mode in ["buy","sell","contract"]:
		if mode == "contract" and not (buy.member or GameConstants.lookup(_state.factions,_partner).get("hasTradePact",false)): continue
		row.add_child(_market_button({"buy":"自动采购","sell":"自动出口","contract":"签约 12 月 · 每月定量优先购入"}[mode],func():
			var a := {"type":"REGIONAL_ORDER","mode":"buy" if mode == "contract" else mode,"contract":mode == "contract","resource":k,"partner":_partner}
			for key in values: a[key] = int(values[key].value)
			action_requested.emit(a)))
