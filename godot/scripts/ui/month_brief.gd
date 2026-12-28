class_name MonthBrief
extends RefCounted

# 顶栏、左栏与月末确认共用的月度摘要。只读取状态，不参与结算。

const SCARCE_MONTHS := 3
# 同级提醒的先后：先是会立刻造成损失的，再是停摆和到期的，最后是可以慢慢处理的。
const URGENCY: Array[String] = [
	"food_shortage", "gold_deficit", "raid_warning", "magic_shortage", "border_threat", "blockaded_port", "unescorted",
	"factory_idle", "gear_shortage", "over_force_limit", "research_paused", "no_research",
	"unregistered_heir", "stage_ready", "npc_offer", "unused_mobility", "idle_transport", "idle_build_slot",
]
const SEVERITY_RANK: Dictionary = {"danger": 0, "warning": 1, "info": 2}


# 按紧急程度排好的待办，同类合并为一条。保留首条的跳转信息，明细逐行写进 detail。
static func advice(state: Dictionary) -> Array:
	var merged: Array = []
	var by_id := {}
	for item: Dictionary in ActionPreview.collect_end_month_reminders(state):
		var id := str(item.id)
		if not by_id.has(id):
			by_id[id] = {"item": item.duplicate(), "count": 0, "lines": []}
			merged.append(by_id[id].item)
		var group: Dictionary = by_id[id]
		group.count += 1
		group.lines.append("%s：%s" % [item.title, item.detail])
	for id: String in by_id:
		var group: Dictionary = by_id[id]
		if group.count > 1:
			group.item.detail = "\n".join(group.lines)
			match id:
				"npc_offer": group.item.title = "%d 国使节正等候答复" % group.count
				"research_paused": group.item.title = "%d 项研究暂停" % group.count
				"idle_transport": group.item.title = "%d 支舰队有闲置运输舰" % group.count
				"blockaded_port": group.item.title = "%d 座港口遭到封锁" % group.count
				_: group.item.title = "%s，共 %d 项" % [group.item.title, group.count]
	if by_id.has("factory_idle"):
		_describe_idle_factories(by_id.factory_idle.item, state)
	merged.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _rank(a) < _rank(b))
	return merged


static func _rank(item: Dictionary) -> int:
	var order := URGENCY.find(str(item.id))
	return int(SEVERITY_RANK.get(str(item.get("severity", "info")), 2)) * 100 + (order if order >= 0 else URGENCY.size())


# 把逐厂停工合成一条，例如「3 座工坊停工 · 缺煤、工具」。
static func _describe_idle_factories(item: Dictionary, state: Dictionary) -> void:
	var stalled: Array[String] = []
	var missing: Array[String] = []
	var short_handed := false
	for line: Dictionary in EconomyEngine.calculate_district_bonuses(state).lines:
		if line.running >= line.level or line.plan.get("mode") == "paused" or line.reason == "库存达标":
			continue
		var lacks: Array = line.missing.map(func(k: String) -> String: return IronTheme.res_name(k))
		for label: String in lacks:
			if not missing.has(label): missing.append(label)
		short_handed = short_handed or line.missing.is_empty()
		stalled.append("%s：%s（%d/%d 级运转）" % [line.name, "缺" + "、".join(lacks) if not lacks.is_empty() else line.reason, line.running, line.level])
	if stalled.is_empty():
		return
	var cause := "缺" + "、".join(missing.slice(0, 3)) if not missing.is_empty() else ""
	if short_handed:
		cause += ("，" if not cause.is_empty() else "") + "人手不足"
	item.title = "%d 座工坊停工 · %s" % [stalled.size(), cause]
	item.detail = "\n".join(stalled) + "\n可在领地页补充原料或调整生产。"


# 本月紧缺物资：工坊缺料，或照当前消耗三个月内见底。金币、粮食在顶栏常驻，不在此列。
static func shortages(state: Dictionary) -> Array:
	var resources: Dictionary = state.get("resources", {})
	var ledger: Dictionary = state.get("previewLedger", {})
	var net_map: Dictionary = ledger.get("net", {})
	var users := {}
	for line: Dictionary in EconomyEngine.calculate_district_bonuses(state).lines:
		for key: String in line.missing:
			if not users.has(key): users[key] = []
			users[key].append(str(line.name))
	var out: Array = []
	for key: String in GameConstants.RESOURCE_KEYS:
		if key in ["gold", "food"]:
			continue
		var stock := float(resources.get(key, 0))
		var left := months_left(stock, float(net_map.get(key, 0)))
		if users.has(key) or left <= SCARCE_MONTHS:
			out.append({"key": key, "stock": floori(stock), "months": left, "users": users.get(key, [])})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.users.is_empty() != b.users.is_empty(): return not a.users.is_empty()
		return a.months < b.months if a.months != b.months else a.users.size() > b.users.size())
	return out


# 按当前月净值还能支撑几个月；不减少时返回一个很大的数。
static func months_left(stock: float, net: float) -> int:
	return floori(stock / -net) if net <= -0.5 else 9999


static func resource_tooltip(state: Dictionary, key: String, users: Array = []) -> String:
	var ledger: Dictionary = state.get("previewLedger", {})
	var stock := float((state.get("resources", {}) as Dictionary).get(key, 0))
	var net := float((ledger.get("net", {}) as Dictionary).get(key, 0))
	var lines: Array[String] = ["%s　库存 %d" % [IronTheme.res_name(key), floori(stock)]]
	lines.append("预计下月 %s（收入 %d，消耗 %d）" % [
		IronTheme.fmt_signed(net),
		roundi(float((ledger.get("income", {}) as Dictionary).get(key, 0))),
		roundi(float((ledger.get("consumption", {}) as Dictionary).get(key, 0))),
	])
	var left := months_left(stock, net)
	if left == 0: lines.append("照此消耗，下月就会用尽")
	elif left < 100: lines.append("照此消耗，约 %d 个月后用尽" % left)
	if not users.is_empty(): lines.append("因缺料停工：%s" % "、".join(users))
	if key == "gold":
		var parts := IronTheme.format_gold_breakdown_tooltip(ledger)
		if not parts.is_empty(): lines.append("\n" + parts)
	var desc := str((WorldLore.RESOURCE_LORE.get(key, {}) as Dictionary).get("desc", ""))
	if not desc.is_empty(): lines.append(desc)
	return "\n".join(lines)
