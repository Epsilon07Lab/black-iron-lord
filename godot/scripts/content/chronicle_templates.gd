class_name ChronicleTemplates
extends RefCounted

# ============================================================================
# 《黑铁领主》V0.3.0 离线确定性编年史与终局碑文
# 由 0.2.x 版本 1:1 移植（Godot 4.7.2-stable 标准版 GDScript）
# 完全确定性、零随机源，所有数字严格来自 TurnLedger 与 GameState
# ============================================================================

const CLIMATE_BY_SEASON: Dictionary = {
	"spring": "残雪初融，黑铁炉火在晨雾中次第点亮，田垄间浮起草木新气",
	"summer": "暑雨骤至，麦浪与工坊蒸汽在闷热里翻涌，远洋商船借风北上",
	"autumn": "长空高远，谷穗与锻锤声一同沉入暮色，粮车与矿车挤满官道",
	"winter": "朔风卷雪，炊烟与要塞烽燧在寒原上对峙，行军补给倍加艰难",
}

const RESOURCE_ORDER: Array = [
	"gold",
	"food",
	"wood",
	"stone",
	"ironOre",
	"metal",
	"manaCrystal",
	"magicMaterials",
	"herbs",
	"tools",
	"weapons",
	"relics",
	"coal", "horses", "steel", "parts", "mithril", "cores",
]

const ENDING_NAMES: Dictionary = {
	"world_hegemony_victory": "世界霸权胜利",
	"co_governance_victory": "共治秩序胜利",
	"nameless_defeat": "无名",
	"halt_defeat": "停止",
}

const ENDING_TITLE_PREFIX: Dictionary = {
	"world_hegemony_victory": "霸权临世",
	"co_governance_victory": "长明共治",
	"nameless_defeat": "风蚀无名",
	"halt_defeat": "绝嗣钟声",
}

const ENDING_TITLE_SUFFIX: Dictionary = {
	"world_hegemony_victory": "的黑铁统御终章",
	"co_governance_victory": "的共治终章",
	"nameless_defeat": "的湮灭终章",
	"halt_defeat": "的停止终章",
}

const ENDING_COMMENT: Dictionary = {
	"world_hegemony_victory": "史官不记颂歌，只记铁与火：以武力、法令与权谋登顶者，仍须让臣服者相信明日有粮可食。",
	"co_governance_victory": "以粮仓、信誉与盟约筑起的共治最难复刻，因为它要求每一次胜利都克制而体面。",
	"nameless_defeat": "失去军团与疆土者，连墓碑都由胜者代写；这就是黑铁时代最冷的注脚。",
	"halt_defeat": "再高的塔楼也抵不过血脉断绝的一夜，继承从来不是形式，而是王座的第二条腿。",
}

const RACE_COMMENT: Dictionary = {
	"human": "人类以制度与黑铁工业为骨，成败皆系于能否在列强环伺中守住自己的节奏。",
	"elf": "精灵的记忆比王座更长，森林记得每一次抉择的分量。",
	"giant": "巨人的誓言刻在寒铁与冰川上，强者之路从不宽恕犹豫。",
	"undead": "亡者的时间不以血肉计量，但史官仍以生者的四季为它记账。",
}


static func build_deterministic_chronicle(state: Dictionary, ledger: Dictionary) -> Dictionary:
	var month := int(float(ledger.get("month", state.get("month", 3))))
	var month_label := _month_label_of(month)
	var season_key := str(ledger.get("season", state.get("season", "spring")))
	var season_label := str(WorldLore.SEASON_LABELS.get(season_key, season_key))
	var race_key := str(state.get("race", "human"))
	var race_name := str((WorldLore.RACE_LORE.get(race_key, {}) as Dictionary).get("name", race_key))
	var stage_key := str(state.get("stage", "manor_lord"))
	var stage_title := str((WorldLore.STAGE_LORE.get(stage_key, {}) as Dictionary).get("title", stage_key))

	var summaries := _clean_list(ledger.get("eventSummaries", []), 70)
	var world_changes := _clean_list(ledger.get("worldChanges", []), 66)
	var alerts := _clean_list(ledger.get("alerts", []), 64)

	var theme := "月录"
	var net: Dictionary = ledger.get("net", {})
	if bool(ledger.get("foodShortage", false)):
		theme = "饥馑月录"
	elif _round1(_num(net, "gold")) < 0.0:
		theme = "赤字月录"
	elif summaries.size() > 0:
		theme = "风云月录"
	elif world_changes.size() > 0:
		theme = "列国月录"
	elif _num(ledger, "populationGrowth") > 0.0:
		theme = "蕃息月录"

	var year := int(float(ledger.get("year", state.get("year", 1952))))
	var turn := int(float(ledger.get("turn", 0)))
	var manor_name := str(state.get("manorName", ""))
	var lord_name := str(state.get("lordName", ""))

	var headline := "第四纪元 %d 年%s · %s%s" % [year, month_label, manor_name, theme]

	var climate := str(CLIMATE_BY_SEASON.get(season_key, ""))
	var opening := "第四纪元%d年%s（%s季），%s；%s领主%s治下的%s，以%s之位走完第%d月。" % [
		year, month_label, season_label, climate, race_name, lord_name, manor_name, stage_title, turn
	]

	var finance := "本月%s；%s，%s。" % [
		_describe_resource_net(ledger),
		_describe_population(ledger, state),
		_describe_order(ledger, state),
	]
	var territory := "%s。" % _describe_territory(state)

	var event_text := ""
	if summaries.size() > 0:
		var shown_summaries: Array = summaries.slice(0, mini(summaries.size(), 2))
		event_text = "本月要闻：%s。" % "；".join(shown_summaries)
	var world_text := ""
	if world_changes.size() > 0:
		var shown_world: Array = world_changes.slice(0, mini(world_changes.size(), 3))
		world_text = "列国动向：%s。" % "；".join(shown_world)
	var alert_text := ""
	if summaries.is_empty() and alerts.size() > 0:
		alert_text = "卷末附记：%s。" % str(alerts[0])
	var marginalia_text := _build_hidden_marginalia(state, ledger)

	return {
		"headline": headline,
		"body": opening + finance + territory + event_text + world_text + alert_text + marginalia_text,
	}


static func build_ending_epilogue(state: Dictionary, ending_type: String) -> Dictionary:
	var ending_name := str(ENDING_NAMES.get(ending_type, ending_type))
	var title_prefix := str(ENDING_TITLE_PREFIX.get(ending_type, ""))
	var title_suffix := str(ENDING_TITLE_SUFFIX.get(ending_type, ""))
	var manor_name := str(state.get("manorName", ""))
	var lord_name := str(state.get("lordName", ""))
	var title := "%s：%s%s" % [title_prefix, manor_name, title_suffix]

	var turn := int(float(state.get("turn", 0)))
	var year := int(float(state.get("year", 1952)))
	var month := int(float(state.get("month", 3)))
	var month_label := _month_label_of(month)
	var season_key := str(state.get("season", "spring"))
	var season_label := str(WorldLore.SEASON_LABELS.get(season_key, season_key))
	var race_key := str(state.get("race", "human"))
	var race_name := str((WorldLore.RACE_LORE.get(race_key, {}) as Dictionary).get("name", race_key))
	var stage_key := str(state.get("stage", "manor_lord"))
	var stage_title := str((WorldLore.STAGE_LORE.get(stage_key, {}) as Dictionary).get("title", stage_key))

	var population: Dictionary = state.get("population", {})
	var resources: Dictionary = state.get("resources", {})
	var total_population := int(_round_js(_num(population, "civilians") + _num(population, "military")))
	var gold := int(_round_js(_num(resources, "gold")))
	var food := int(_round_js(_num(resources, "food")))
	var relics := int(_round_js(_num(resources, "relics")))

	var owned_hexes := _count_owned_hexes(state)
	var districts: Array = state.get("districts", [])
	var active_buildings := _count_active_buildings(state)
	var player_legion_count := _count_player_legions(state)

	var vassal_count := 0
	var ally_count := 0
	var enemy_count := 0
	for faction in state.get("factions", []):
		var f: Dictionary = faction
		if not bool(f.get("alive", false)):
			continue
		var relation := str(f.get("relation", ""))
		if bool(f.get("isVassalOfPlayer", false)) or relation == "vassal":
			vassal_count += 1
		if bool(f.get("hasAlliance", false)) or relation == "allied":
			ally_count += 1
		if bool(f.get("atWarWithPlayer", false)):
			enemy_count += 1

	var roster: Array = state.get("roster", [])
	var roster_count := roster.size()
	var roster_text := "无在册名臣"
	if roster_count > 0:
		var roster_parts: Array[String] = []
		for i in range(mini(roster_count, 2)):
			var member: Dictionary = roster[i]
			roster_parts.append("%s（%s）" % [str(member.get("name", "")), str(member.get("title", ""))])
		roster_text = "、".join(roster_parts)
		if roster_count > 2:
			roster_text += "等 %d 人" % roster_count

	var heir: Dictionary = state.get("heir", {})
	var heir_text := "未登记合法继承人"
	if bool(heir.get("registered", false)):
		heir_text = "继承人%s（%s）已登记在册" % [str(heir.get("name", "")), str(heir.get("title", ""))]

	var empire: Dictionary = state.get("empire", {})
	var empire_text := "尚未称帝，仍以王国之制治世"
	if bool(empire.get("established", false)):
		var established_year := _coalesce_int(empire.get("establishedYear", null), year)
		var established_month := _coalesce_int(empire.get("establishedMonth", null), month)
		var empire_name := str(empire.get("empireName", ""))
		if empire_name.is_empty():
			empire_name = "帝国"
		var council_text := "已成" if bool(empire.get("hasPrivyCouncil", false)) else "未立"
		var governors: Array = empire.get("governors", [])
		var hegemony := int(_round_js(_num(empire, "hegemonyScore")))
		empire_text = "于第四纪元%d年%d月建立“%s”，枢密院%s、总督 %d 任、霸权进度 %d" % [
			established_year, established_month, empire_name, council_text, governors.size(), hegemony
		]

	var verdict := _build_ending_verdict(ending_type, lord_name, manor_name, turn, year, month)
	var monument := "%s领主%s起于%s之位，据 %d 格疆土、%d 处领地区块，终局之时治下 %d 人，金库 %d 金、粮食 %d 石、古代遗物 %d 件，投产建筑 %d 座、在编军团 %d 支。%s；在册人物：%s；%s。" % [
		race_name, lord_name, stage_title, owned_hexes, districts.size(), total_population,
		gold, food, relics, active_buildings, player_legion_count, empire_text, roster_text, heir_text
	]
	var reputation_text := _format_plain_number(_num(state, "reputation"))
	var ending_comment := str(ENDING_COMMENT.get(ending_type, ""))
	var race_comment := str(RACE_COMMENT.get(race_key, ""))
	var comment := "本局外交信誉 %s，存活盟友 %d 国、臣属 %d 国、交战敌对 %d 国；%s%s" % [
		reputation_text, ally_count, vassal_count, enemy_count, ending_comment, race_comment
	]
	var aftermath := _build_ending_aftermath(ending_type, manor_name)
	var addendum := _build_hidden_epilogue_addendum(state)

	var epilogue_lines: Array[String] = [
		"【终局定论】第四纪元%d年%s（%s季·第%d月），结局“%s”落定于%s。%s" % [
			year, month_label, season_label, turn, ending_name, manor_name, verdict
		],
		"【帝国与疆域碑铭】%s" % monument,
		"【动态历史评语】%s" % comment,
		"【世界余波】%s" % aftermath,
	]
	if not addendum.is_empty():
		epilogue_lines.append("【密档补遗】%s" % addendum)

	var epilogue := "\n".join(epilogue_lines)

	return {
		"title": title,
		"epilogue": epilogue,
	}


static func _round_js(value: float) -> float:
	# 与 JavaScript Math.round 对齐（半数向 +∞ 取整）
	return floor(value + 0.5)


static func _round1(value: float) -> float:
	return _round_js(value * 10.0) / 10.0


static func _num(source: Dictionary, key: String) -> float:
	var value: Variant = source.get(key, null)
	if typeof(value) == TYPE_NIL:
		return 0.0
	return float(value)


static func _coalesce_int(value: Variant, fallback: int) -> int:
	if typeof(value) == TYPE_NIL:
		return fallback
	return int(float(value))


static func _format_plain_number(value: float) -> String:
	if value == floor(value):
		return str(int(value))
	return str(value)


static func _format_abs(value: float) -> String:
	var abs_val := absf(value)
	if abs_val == floor(abs_val):
		return str(int(abs_val))
	var rounded := _round1(abs_val)
	if absf(rounded - abs_val) < 0.0001:
		return "%.1f" % rounded
	return "%.2f" % abs_val


static func _format_signed(value: float) -> String:
	if absf(value) < 0.005:
		return "0"
	var prefix := "+" if value > 0.0 else "-"
	return prefix + _format_abs(value)


static func clean_clause(text: String, max_length: int) -> String:
	var collapsed := _collapse_whitespace(text)
	var cleaned := collapsed.replace("。", "，")
	cleaned = _strip_trailing_clause_chars(cleaned)
	cleaned = cleaned.strip_edges()
	if cleaned.length() <= max_length:
		return cleaned
	return cleaned.substr(0, max_length) + "…"


static func _month_label_of(month: int) -> String:
	if WorldLore.MONTH_LABELS.has(month):
		return str(WorldLore.MONTH_LABELS[month])
	return "%d月" % month


static func _is_ws_char(ch: String) -> bool:
	if ch.is_empty():
		return false
	var code := ch.unicode_at(0)
	if code == 32 or (code >= 9 and code <= 13) or code == 160 or code == 5760:
		return true
	if code >= 8192 and code <= 8202:
		return true
	if code == 8232 or code == 8233 or code == 8239 or code == 8287 or code == 12288 or code == 65279:
		return true
	return false


static func _collapse_whitespace(text: String) -> String:
	var out := ""
	var in_ws := false
	for i in range(text.length()):
		var ch := text.substr(i, 1)
		if _is_ws_char(ch):
			if not in_ws:
				out += " "
				in_ws = true
		else:
			out += ch
			in_ws = false
	return out


static func _strip_trailing_clause_chars(text: String) -> String:
	var end := text.length()
	while end > 0:
		var ch := text.substr(end - 1, 1)
		if ch == "，" or ch == "；" or ch == ";" or ch == "、" or _is_ws_char(ch):
			end -= 1
		else:
			break
	return text.substr(0, end)


static func _clean_list(items: Variant, max_length: int) -> Array:
	var result: Array = []
	if typeof(items) != TYPE_ARRAY:
		return result
	for item in items:
		var cleaned := clean_clause(str(item), max_length)
		if not cleaned.is_empty():
			result.append(cleaned)
	return result


static func _describe_resource_net(ledger: Dictionary) -> String:
	var net: Dictionary = ledger.get("net", {})
	var entries: Array = []
	for order in range(RESOURCE_ORDER.size()):
		var key := str(RESOURCE_ORDER[order])
		var value := _round1(_num(net, key))
		if absf(value) >= 0.05:
			entries.append({
				"key": key,
				"order": order,
				"value": value,
			})

	if entries.is_empty():
		return "百业收支相抵，府库未见消长"

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var abs_a := absf(float(a.get("value", 0.0)))
		var abs_b := absf(float(b.get("value", 0.0)))
		if abs_a != abs_b:
			return abs_a > abs_b
		return int(a.get("order", 0)) < int(b.get("order", 0))
	)

	var shown_count := mini(entries.size(), 6)
	var parts: Array[String] = []
	for i in range(shown_count):
		var entry: Dictionary = entries[i]
		var key := str(entry.get("key", ""))
		var lore: Dictionary = WorldLore.RESOURCE_LORE.get(key, {})
		parts.append("%s %s %s" % [
			str(lore.get("name", key)),
			_format_signed(float(entry.get("value", 0.0))),
			str(lore.get("unit", "")),
		])
	var extra := ""
	if entries.size() > shown_count:
		extra = "，另涉 %d 项收支" % (entries.size() - shown_count)
	return "、".join(parts) + extra


static func _describe_population(ledger: Dictionary, state: Dictionary) -> String:
	var population: Dictionary = state.get("population", {})
	var start := int(_round_js(_num(ledger, "populationStart")))
	var end := int(_round_js(_num(ledger, "populationEnd")))
	var growth := _round1(_num(ledger, "populationGrowth"))
	var cap := int(_round_js(_num(ledger, "populationCap")))

	var growth_text := ""
	if growth > 0.0:
		growth_text = "人口由 %d 增至 %d（%s），容量 %d" % [start, end, _format_signed(growth), cap]
	elif growth < 0.0:
		growth_text = "人口由 %d 减至 %d（%s），容量 %d" % [start, end, _format_signed(growth), cap]
	else:
		growth_text = "人口维持 %d 人，容量 %d" % [end, cap]

	if bool(ledger.get("foodShortage", false)):
		var months := int(float(population.get("consecutiveShortageMonths", 0)))
		var suffix := "，已连续缺粮 %d 月" % months if months > 0 else ""
		return "%s，粮荒未解%s" % [growth_text, suffix]
	return "%s，仓廪足以养育新丁" % growth_text


static func _describe_order(ledger: Dictionary, state: Dictionary) -> String:
	var delta := _round1(_num(ledger, "orderDelta"))
	var population: Dictionary = state.get("population", {})
	var now := int(_round_js(_num(population, "order")))
	if absf(delta) < 0.05:
		return "治安持平，现为 %d" % now
	if delta > 0.0:
		return "治安回升 %s，现为 %d" % [_format_abs(delta), now]
	return "治安下滑 %s，现为 %d" % [_format_abs(delta), now]


static func _count_owned_hexes(state: Dictionary) -> int:
	var count := 0
	for hex in state.get("hexes", []):
		var h: Dictionary = hex
		if h.get("ownerId", null) == "player":
			count += 1
	return count


static func _count_active_buildings(state: Dictionary) -> int:
	var count := 0
	for district in state.get("districts", []):
		var d: Dictionary = district
		for slot in d.get("buildings", []):
			var s: Dictionary = slot
			if int(float(s.get("activeLevel", 0))) > 0:
				count += 1
	return count


static func _count_player_legions(state: Dictionary) -> int:
	var count := 0
	for legion in state.get("legions", []):
		var l: Dictionary = legion
		if l.get("ownerId", null) == "player":
			count += 1
	return count


static func _describe_territory(state: Dictionary) -> String:
	var owned_hexes := _count_owned_hexes(state)
	var districts: Array = state.get("districts", [])
	var active_buildings := 0
	var building := 0
	for district in districts:
		var d: Dictionary = district
		for slot in d.get("buildings", []):
			var s: Dictionary = slot
			if int(float(s.get("activeLevel", 0))) > 0:
				active_buildings += 1
			if int(float(s.get("monthsLeft", 0))) > 0:
				building += 1

	var player_legions: Array = []
	var total_troops := 0.0
	for legion in state.get("legions", []):
		var l: Dictionary = legion
		if l.get("ownerId", null) == "player":
			player_legions.append(l)
			total_troops += _num(l, "size")

	var building_text := "、在建工程 %d 处" % building if building > 0 else ""
	var empire: Dictionary = state.get("empire", {})
	var empire_text := ""
	if bool(empire.get("established", false)):
		var empire_name := str(empire.get("empireName", ""))
		if empire_name.is_empty():
			empire_name = "帝国"
		var hegemony := int(_round_js(_num(empire, "hegemonyScore")))
		empire_text = "；已建立“%s”，霸权进度 %d" % [empire_name, hegemony]

	return "疆域 %d 格、领地区块 %d 处、投产建筑 %d 座%s；在编军团 %d 支，总兵力 %d 人%s" % [
		owned_hexes,
		districts.size(),
		active_buildings,
		building_text,
		player_legions.size(),
		int(_round_js(total_troops)),
		empire_text,
	]


static func _build_ending_verdict(
	ending_type: String,
	lord_name: String,
	manor_name: String,
	turn: int,
	year: int,
	month: int,
) -> String:
	var month_label := _month_label_of(month)
	match ending_type:
		"world_hegemony_victory":
			return "第四纪元%d年%s（第%d月），%s以世界霸权之姿立于群雄之上，列强或臣服纳贡、或噤声观望，黑铁时代的权柄由%s一手重铸。本局终章记录已封存，永久解锁以终章核定名册为准。" % [
				year, month_label, turn, manor_name, lord_name
			]
		"co_governance_victory":
			return "第四纪元%d年%s（第%d月），%s以信义与盟约赢得共治之名，存续的王国级势力尽皆结盟、四境再无死敌，%s为黑铁时代留下了一段少见的长明秩序。本局终章记录已封存，永久解锁以终章核定名册为准。" % [
				year, month_label, turn, manor_name, lord_name
			]
		"nameless_defeat":
			return "第四纪元%d年%s（第%d月），%s军旗尽折、领地尽失，%s的名字被风沙掩入荒草，史官只能在残册上留下“无名”二字。本局终章记录已封存，永久解锁以终章核定名册为准。" % [
				year, month_label, turn, manor_name, lord_name
			]
		"halt_defeat":
			return "第四纪元%d年%s（第%d月），%s的生命骤然终止，而族中并无已登记的合法继承人；%s的钟声为绝嗣而鸣，黑铁史册在此戛然而止。本局终章记录已封存，永久解锁以终章核定名册为准。" % [
				year, month_label, turn, lord_name, manor_name
			]
	return ""


static func _build_ending_aftermath(ending_type: String, manor_name: String) -> String:
	match ending_type:
		"world_hegemony_victory":
			return "此后十至三十年，北大陆圣格里恩、凯里亚、精灵之森与弗利茨在帝国霸权阴影下重排座次，中部地峡死神联盟八国谨守纳贡之约；南大陆高地王国与夜之国转入自保，安纳拉群岛商路改悬帝国旗号，天空之城利维希德的龙翼仍俯瞰新秩序，直到下一次风起。"
		"co_governance_victory":
			return "此后十至三十年，北陆四国与死神联盟八国借商路与共治盟约渐成均衡，南陆高地与夜之国有限开放边市，安纳拉群岛香料船队穿梭于五海；利维希德的龙族使节降下云端观礼，黑铁时代迎来难得的休养。"
		"nameless_defeat":
			return "此后十至三十年，%s的旧地沦为列强与地方势力的缓冲带，北陆四国与死神联盟八国重新瓜分矿脉商路；南陆的裂谷与古墓阴影未散，利维希德的龙翼掠过废墟，不为任何陨落者停留。" % manor_name
		"halt_defeat":
			return "此后十至三十年，%s在绝嗣震荡中被亲族、邻邦与权臣分食，北陆四国与死神联盟八国另立代理人；南陆格局照旧，安纳拉商路依旧喧闹，利维希德冷眼旁观，黑铁史册翻过了这一页。" % manor_name
	return ""


static func _has_roster_id(state: Dictionary, char_id: String) -> bool:
	for mem_var in state.get("roster", []):
		if str((mem_var as Dictionary).get("id", "")) == char_id:
			return true
	return false


static func _has_active_building(state: Dictionary, btype: String) -> bool:
	for dist_var in state.get("districts", []):
		var dist: Dictionary = dist_var
		for slot_var in dist.get("buildings", []):
			var slot: Dictionary = slot_var
			if str(slot.get("type", "")) == btype and int(float(slot.get("activeLevel", 0))) > 0:
				return true
	return false


static func _build_hidden_marginalia(state: Dictionary, _ledger: Dictionary) -> String:
	var turn := int(float(state.get("turn", 1)))
	if turn < 4:
		return ""
	var seen_ids: Array = state.get("seenEventIds", [])
	var has_chain_end := false
	for flag_key in [
		"flag:chain_ring_true", "flag:chain_ring_burned", "flag:chain_ring_sold",
		"flag:chain_cult_purged", "flag:chain_cult_witch", "flag:chain_cult_sealed",
		"flag:chain_sage_revealed", "flag:chain_sage_guarded", "flag:chain_sage_forged",
		"flag:chain_dragon_covenant", "flag:chain_dragon_iron", "flag:chain_dragon_truth",
	]:
		if seen_ids.has(flag_key):
			has_chain_end = true
			break
	if has_chain_end:
		if turn % 2 != 0:
			return ""
	elif turn % 3 != 0:
		return ""

	var notes: Array[String] = []
	if seen_ids.has("flag:chain_dragon_covenant"):
		notes.append("当夜观星台录得银鳞掠云，太史另页记曰：百年前的白银灰约，今夜又多了一枚人族火漆")
	elif seen_ids.has("flag:chain_dragon_iron"):
		notes.append("黑铁礼炮的余烟散去后，云端再未降使；唯南陆红雾起落之时，高塔总能听见极远的龙吟")
	elif seen_ids.has("flag:chain_dragon_truth"):
		notes.append("封谷旧事与那枚龙鳞刻符一并锁入内库，史官奉旨只录其形、不录其名")

	if seen_ids.has("flag:chain_sage_revealed"):
		notes.append("新修的密阁里，古加兰镇钉与魔晶断层图并排悬于烛下，矿脉的每一声回响从此皆有簿可查")
	elif seen_ids.has("flag:chain_sage_forged"):
		notes.append("银钥熔入炉火之后，鼓风声更响了，只是再无人去量地下十丈的界碑")
	elif seen_ids.has("flag:iron_supremacy"):
		notes.append("矿井深处的风声近日带出一股潮湿铁锈味，老矿工却都按令闭口不言")

	if seen_ids.has("flag:chain_ring_true"):
		notes.append("半枚裂戒与断钥一同挂在军议厅壁上，老兵换岗时仍按旧帝国鼓点踏步")
	elif seen_ids.has("flag:chain_ring_burned"):
		notes.append("灰烬扫净之后，再无人提起所罗门旧约，唯弗利茨暗巷偶有黑袍客徘徊")

	if seen_ids.has("flag:dark_pact"):
		notes.append("内库添了无名金箱，庄东的苦修剑架却已空悬；井边打水的妇人总说夜里听见地底轻叩")
	elif seen_ids.has("flag:chain_cult_witch"):
		notes.append("逆纹银针压住了五指阵眼，账房新添的暗税条目连老账房也看不懂来处")

	if _has_roster_id(state, "tavern_general_orlando") and _has_roster_id(state, "evt_char_cedric_greyrose"):
		notes.append("烛火下有侍从瞥见，奥兰多将军与塞德里克男爵袖中各自露出的半枚裂戒，断口竟严丝合缝")

	var res: Dictionary = state.get("resources", {})
	if float(res.get("relics", 0)) >= 3.0 and _has_active_building(state, "arcane_spire"):
		notes.append("法师塔顶的校准仪近来常与库房遗物共振，夜半能听见古加兰式的低频蜂鸣")

	var empire: Dictionary = state.get("empire", {})
	if str(empire.get("activeDecree", "")) == "arcane_inquisition":
		notes.append("抑魔肃清令行于四境，档案官翻检旧卷，发觉其措辞竟与圣加兰黄昏前夜的禁魔诏书如出一辙")

	var explored_ruin := false
	var has_south_or_isthmus := false
	for h_var in state.get("hexes", []):
		var h: Dictionary = h_var
		if str(h.get("nodeType", "")) == "ancient_ruin" and bool(h.get("ruinExplored", false)):
			explored_ruin = true
		if h.get("ownerId", null) == "player" and str(h.get("zone", "")) in ["south_continent", "central_isthmus"]:
			has_south_or_isthmus = true

	if has_south_or_isthmus:
		notes.append("南风过境时带着裂谷铁锈气与诺瑟理旧道碑刻的传闻，边哨夜里多点了一盏苦艾灯")
	if _has_roster_id(state, "tavern_steward_elena") and explored_ruin:
		notes.append("钟楼檐角近日总歇着一只灰脚渡鸦，伊莲娜每次喂过谷粒，案头便多出一页炭粉拓片")

	if _has_roster_id(state, "egg_char_apxia"):
		notes.append("城垛晚风拂过阿普希娅垂落的大波浪白发，赤瞳映着黑铁炉火；远道寄来的旧历铜板边缘，APXS 又默默添了一行无人能懂的注释")
	if _has_roster_id(state, "egg_char_aleketr"):
		if seen_ids.has("flag:chain_dragon_covenant") or seen_ids.has("flag:chain_dragon_iron") or seen_ids.has("flag:chain_dragon_truth"):
			notes.append("利维希德龙使离去后，Aleketr 连夜补写了七十页观感，边角批注全是关于银鳞弧度与龙尾摆幅的考据")
		else:
			notes.append("Aleketr 近日又抱着单筒望远镜爬上钟楼顶，声称云层深处掠过一角银鳞，可惜仍未看清龙裔使节究竟梳着何种发髻")
	if _has_roster_id(state, "egg_char_yusang"):
		notes.append("工坊夜半灯火通明，御桑天陌上端着冷麦酒批阅蓝图，反重力、克劳德与法典机三尊构装体正为一段城防铭文的缩进争执不休，只盼魔能额度撑到天明")
	if _has_roster_id(state, "egg_char_suethekitten"):
		notes.append("哨塔外今晨又多了两只被烤鱼干拐来的蓬松白狐，Suethekitten 郑重将其编入斥候名册，并严禁任何人打扰它们午睡")
	if _has_roster_id(state, "egg_char_xiaolin"):
		if _has_roster_id(state, "egg_char_suethekitten"):
			notes.append("药房檐下，小凛替 Suethekitten 补好了被树枝挂破的斗篷，顺手把偷吃咸鱼的胖白狐拎出了伙房")
		else:
			notes.append("冬日暖阳洒在药房檐下，小凛盘腿给草药翻面，身后的雪白狐尾跟着风轻轻晃了两下")
	if _has_roster_id(state, "egg_char_four_spirits"):
		notes.append("书房案头四张小凳彻夜热闹：大肥鱼算着柴米，小克校着公文，哈基米在星图上画圈，龙娘则不紧不慢替大家写完了会议纪要")

	if notes.is_empty():
		return ""
	var chosen := notes[turn % notes.size()]
	return "卷末密注：%s。" % chosen


static func _build_hidden_epilogue_addendum(state: Dictionary) -> String:
	var seen_ids: Array = state.get("seenEventIds", [])
	var parts: Array[String] = []
	if seen_ids.has("flag:chain_ring_true"):
		parts.append("所罗门十二戒残章与断钥重归军阵，旧约余烬未熄")
	elif seen_ids.has("flag:chain_ring_burned"):
		parts.append("十二戒残章化作灰烬，黑铁新邦斩断了旧帝国的幽魂")
	elif seen_ids.has("flag:chain_ring_sold"):
		parts.append("裂戒秘卷流落匿名藏家之手，在黑市留下长久回响")

	if seen_ids.has("flag:chain_cult_purged"):
		parts.append("倒悬五指血祭坛被炮火踏平，邪祟暂伏地底")
	elif seen_ids.has("flag:chain_cult_witch"):
		parts.append("夜针魔女以逆纹封住阵眼，地下暗流随之改弦易辙")
	elif seen_ids.has("flag:dark_pact"):
		parts.append("子夜暗契曾换得一时资财，却也让黄昏守夜人拂袖绝交")

	if seen_ids.has("flag:chain_sage_revealed"):
		parts.append("隐秘贤者与新纪史官并肩而立，黑铁地脉与圣加兰断代终于有迹可循")
	elif seen_ids.has("flag:chain_sage_guarded"):
		parts.append("星图银钥沉入内库暗匣，黑铁炉火背后的真相只由少数人缄口守护")
	elif seen_ids.has("flag:chain_sage_forged"):
		parts.append("旧纪元银钥熔入鼓风炉，人族以铁与火宣告不再仰赖古史")

	if seen_ids.has("flag:chain_dragon_covenant"):
		parts.append("利维希德的银印落于帝国舆图，百年白银灰约在黑铁时代重续")
	elif seen_ids.has("flag:chain_dragon_iron"):
		parts.append("黑铁礼炮震彻云霄，地上君主以炮火回应了天空之城的凝视")
	elif seen_ids.has("flag:chain_dragon_truth"):
		parts.append("云端使节留下的龙鳞刻符与封谷秘录，成为后世学者争相破译的孤证")

	var egg_guests: Array[String] = []
	if _has_roster_id(state, "egg_char_apxia") or seen_ids.has("flag:egg_apxia") or seen_ids.has("flag:egg_apxs_met"):
		egg_guests.append("初火铸者 APXS 与白发赤瞳少女阿普希娅")
	if _has_roster_id(state, "egg_char_aleketr") or seen_ids.has("flag:egg_aleketr") or seen_ids.has("flag:egg_aleketr_met"):
		egg_guests.append("观龙奇客 Aleketr")
	if _has_roster_id(state, "egg_char_yusang") or seen_ids.has("flag:egg_yusang") or seen_ids.has("flag:egg_yusang_met"):
		egg_guests.append("驱策三尊自律构装体的御桑天陌上")
	if _has_roster_id(state, "egg_char_suethekitten") or seen_ids.has("flag:egg_suethekitten") or seen_ids.has("flag:egg_suethekitten_met"):
		egg_guests.append("携雪狐同行的 Suethekitten")
	if _has_roster_id(state, "egg_char_xiaolin") or seen_ids.has("flag:egg_xiaolin") or seen_ids.has("flag:egg_xiaolin_met"):
		egg_guests.append("雪狐巫女小凛")
	if _has_roster_id(state, "egg_char_four_spirits") or seen_ids.has("flag:egg_four_spirits") or seen_ids.has("flag:egg_four_spirits_met"):
		egg_guests.append("魔导并行智库四小只")
	if not egg_guests.is_empty():
		parts.append("另有%s曾在此邦留下足迹，成为史册边栏最令人会心的一笔" % "、".join(egg_guests))

	if parts.is_empty():
		return ""
	return "；".join(parts) + "。"
