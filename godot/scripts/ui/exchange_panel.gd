class_name ExchangePanel
extends VBoxContainer

# ============================================================================
# 黑铁交易所页签：股市行情（列表 + 涨跌走势图 + 买卖）与物资商栈
# ============================================================================

signal action_requested(action: Dictionary)
signal jump_to_territory()

const TRADABLE_RESOURCES: Array[String] = [
	"food", "wood", "stone", "metal", "gems", "magicMaterials", "herbs", "tools", "weapons",
]

var _state: Dictionary = {}
var _selected_stock: String = ""
var _trade_qty: int = 10
var _content: VBoxContainer


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	scroll.add_child(_content)


func update_view(state: Dictionary) -> void:
	_state = state
	if not GameConstants.STOCK_DEFS.has(_selected_stock):
		_selected_stock = str(GameConstants.STOCK_ORDER[0])
	_rebuild()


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
	header.add_child(IronTheme.make_badge("国库 %d 金" % gold, "bronze"))
	_content.add_child(header)

	var motto_box := PanelContainer.new()
	motto_box.add_theme_stylebox_override("panel", IronTheme.make_box(IronTheme.BG_INSET, IronTheme.BRONZE_BORDER, 4, 1, 10, 6))
	motto_box.add_child(IronTheme.make_label("「老实赚钱，很枯燥吧。」 —— 黑铁交易所大厅铜牌铭文", 12, IronTheme.BRONZE_BRIGHT, false, true))
	_content.add_child(motto_box)

	_content.add_child(_build_portfolio_summary())

	_content.add_child(_build_stock_section(ex_lv, gold))
	_content.add_child(_build_company_section(ex_lv, gold))
	_content.add_child(_build_market_section(gold))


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
	var status := IronTheme.make_badge(("Lv.%d 营业中 · 卖出印花税 %d%%" % [ex_lv, fee_pct]) if ex_lv > 0 else "未建成", "moss" if ex_lv > 0 else "rust")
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

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 10)
	body.add_child(cols)

	var list := VBoxContainer.new()
	list.custom_minimum_size = Vector2(270, 0)
	list.add_theme_constant_override("separation", 4)
	cols.add_child(list)
	for sid_var in GameConstants.STOCK_ORDER:
		list.add_child(_build_stock_row(str(sid_var)))

	var div_info := EconomyEngine.compute_quarterly_dividends(_state)
	var div_txt := "本月季末，推进下月时派发股息（预计 %d 金）" % int(div_info.total) if bool(div_info.isQuarterEnd) else "3/6/9/12 月末按持仓派发约 2.5%% 景气分红（预计 %d 金）" % int(div_info.total)
	list.add_child(IronTheme.make_label(div_txt, 10, IronTheme.INK_MUTED, false, true))

	cols.add_child(_build_stock_detail(_selected_stock, ex_lv, gold))
	return sec["panel"]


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

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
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

	var info := "本月动因：%s" % str(st.get("note", "盘面随市微调"))
	if shares > 0:
		info = "持 %d 股 · 均价 %d 金 · 浮盈 %s 金 ｜ %s" % [shares, avg_cost, IronTheme.fmt_signed(float((price - avg_cost) * shares)), info]
	box.add_child(IronTheme.make_label(info, 11, IronTheme.INK_BODY, false, true))

	# 交易行：自选股数 + 买入/卖出，另留一键清仓
	var trade := HBoxContainer.new()
	trade.add_theme_constant_override("separation", 6)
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
	b_all.pressed.connect(func() -> void: action_requested.emit({"type": "TRADE_STOCK", "stockId": sid, "mode": "sell", "shares": shares}))
	trade.add_child(b_all)

	var refresh := func(v: float) -> void:
		var n := int(v)
		_trade_qty = n
		var qb := EconomyEngine.quote_stock_trade(_state, sid, "buy", n)
		var cost := int(qb.get("netGold", 999999))
		b_buy.text = "买入 · %d金" % cost
		b_buy.disabled = ex_lv <= 0 or shares + n > GameConstants.STOCK_MAX_SHARES or gold < cost
		b_buy.tooltip_text = "买入 %d 股，股价 %d→%d 金（单只上限 %d 股）" % [n, int(qb.get("startPrice", price)), int(qb.get("endPrice", price)), GameConstants.STOCK_MAX_SHARES]
		var qs := EconomyEngine.quote_stock_trade(_state, sid, "sell", n)
		b_sell.text = "卖出 · 得%d金" % int(qs.get("netGold", 0)) if shares >= n else "卖出"
		b_sell.disabled = ex_lv <= 0 or shares < n
		b_sell.tooltip_text = "卖出 %d 股，扣印花税 %d 金" % [n, int(qs.get("feeGold", 0))] if shares >= n else "持股不足 %d 股" % n
	refresh.call(qty.value)
	qty.value_changed.connect(refresh)
	b_buy.pressed.connect(func() -> void: action_requested.emit({"type": "TRADE_STOCK", "stockId": sid, "mode": "buy", "shares": int(qty.value)}))
	b_sell.pressed.connect(func() -> void: action_requested.emit({"type": "TRADE_STOCK", "stockId": sid, "mode": "sell", "shares": int(qty.value)}))
	return box


func _build_company_section(ex_lv: int, gold: int) -> PanelContainer:
	var companies: Array = _state.get("companies", []) if _state.get("companies", []) is Array else []
	var sec := IronTheme.make_section("我的公司", IronTheme.make_badge("%d / %d 行业" % [companies.size(), GameConstants.COMPANY_SECTOR_ORDER.size()], "bronze"))
	var body: VBoxContainer = sec["body"]
	if ex_lv <= 0:
		body.add_child(IronTheme.make_label("交易所开市后可创办公司：每个行业一家，利润随你该行业建筑的等级与同行业股价浮动。", 11, IronTheme.INK_MUTED, false, true))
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

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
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
	b_found.text = "创办 · %d金" % GameConstants.COMPANY_FOUND_COST
	b_found.disabled = gold < GameConstants.COMPANY_FOUND_COST
	IronTheme.style_button(b_found, "moss", true)
	row.add_child(b_found)
	var on_pick := func(idx: int) -> void:
		var sec_id := str(pick.get_item_metadata(idx))
		var sdef: Dictionary = GameConstants.COMPANY_SECTORS[sec_id]
		var est := EconomyEngine.company_profit(_state, {"sector": sec_id})
		preview.text = "预计月利 %d 金" % est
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


func _build_company_row(c: Dictionary, gold: int) -> HBoxContainer:
	var cid := str(c.get("id", ""))
	var sdef: Dictionary = GameConstants.COMPANY_SECTORS.get(str(c.get("sector", "")), {})
	var listed := bool(c.get("listed", false))
	var pub := int(c.get("publicPct", 0))
	var price := int(c.get("price", 1))
	var profit := EconomyEngine.company_profit(_state, c)
	var mine := roundi(float(profit) * float(100 - pub) / 100.0)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 1)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	top.add_child(IronTheme.make_label(str(c.get("name", "")), 13, IronTheme.INK_PRIMARY, true))
	top.add_child(IronTheme.make_badge(str(sdef.get("name", "")), "steel"))
	top.add_child(IronTheme.make_badge(("上市 · 公众 %d%%" % pub) if listed else "私营", "moss" if listed else "default"))
	info.add_child(top)
	var line := "月利 %d 金 · 归你 %d 金" % [profit, mine]
	line += (" · 市值 %d 金（%s%%）" % [price, IronTheme.fmt_signed(float(int(c.get("changePct", 0))))]) if listed else " · 估值约 %d 金" % price
	info.add_child(IronTheme.make_label(line, 11, IronTheme.INK_BODY))
	row.add_child(info)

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
		for pct_var in GameConstants.COMPANY_IPO_PCTS:
			var pct := int(pct_var)
			var raise := roundi(float(pct * price) * float(100 - GameConstants.COMPANY_FEE_PCT) / 10000.0)
			var b_ipo := Button.new()
			b_ipo.text = "上市卖%d%% · 得%d金" % [pct, raise]
			b_ipo.tooltip_text = "出售 %d%% 股份一次募得 %d 金；此后公众分走 %d%% 月利，股价按利润与行业行情涨跌" % [pct, raise, pct]
			IronTheme.style_button(b_ipo, "default", true)
			b_ipo.pressed.connect(func() -> void: action_requested.emit({"type": "IPO_COMPANY", "companyId": cid, "pct": pct}))
			row.add_child(b_ipo)
	return row


func _build_market_section(gold: int) -> PanelContainer:
	var depth_pct := roundi((1.0 - EconomyEngine.get_market_depth_factor(_state)) * 100.0)
	var sec := IronTheme.make_section("物资商栈", IronTheme.make_badge(("通商稳价 · 波动 -%d%%" % depth_pct) if depth_pct > 0 else "买涨卖跌 · 月末回归均价"))
	var body: VBoxContainer = sec["body"]
	var resources: Dictionary = _state.get("resources", {})
	var market_map: Dictionary = _state.get("market", {}) if _state.get("market", {}) is Dictionary else {}

	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	body.add_child(grid)
	for h in ["物资", "行情", "库存", "", "", "", ""]:
		grid.add_child(IronTheme.make_label(h, 10, IronTheme.INK_MUTED))

	for res_key in TRADABLE_RESOURCES:
		var m_idx := int(market_map.get(res_key, 100))
		var stock := int(floor(float(resources.get(res_key, 0.0))))
		var nl := IronTheme.make_label(IronTheme.res_name(res_key), 12, IronTheme.INK_PRIMARY, true)
		nl.custom_minimum_size = Vector2(72, 0)
		grid.add_child(nl)
		var idx_col := IronTheme.MOSS_BRIGHT if m_idx >= 112 else (IronTheme.RUST_BRIGHT if m_idx <= 88 else IronTheme.INK_SECONDARY)
		var idx_txt := ("%d%% 紧俏" % m_idx) if m_idx >= 112 else (("%d%% 滞销" % m_idx) if m_idx <= 88 else "%d%%" % m_idx)
		var il := IronTheme.make_label(idx_txt, 11, idx_col)
		il.custom_minimum_size = Vector2(64, 0)
		grid.add_child(il)
		var sl := IronTheme.make_label(str(stock), 11, IronTheme.INK_BODY)
		sl.custom_minimum_size = Vector2(44, 0)
		grid.add_child(sl)
		for spec in [["buy", 10], ["buy", 50], ["sell", 10], ["sell", 50]]:
			var mode := str(spec[0])
			var amt := int(spec[1])
			var q := EconomyEngine.quote_market_trade(_state, res_key, mode, amt)
			var total := int(q.get("totalGold", 0))
			var b := Button.new()
			b.text = ("买%d · %d金" if mode == "buy" else "卖%d · %d金") % [amt, total]
			b.disabled = gold < total if mode == "buy" else stock < amt
			b.tooltip_text = "行情 %d%% → %d%%" % [int(q.get("startIndex", m_idx)), int(q.get("endIndex", m_idx))]
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			IronTheme.style_button(b, "moss" if mode == "buy" else "default", true)
			b.pressed.connect(func() -> void: action_requested.emit({"type": "MARKET_TRADE", "resource": res_key, "mode": mode, "amount": amt}))
			grid.add_child(b)
	return sec["panel"]
