class_name EventsData
extends RefCounted

# ============================================================================
# 《黑铁领主》V0.3.0 酒馆人物池与月度事件库
# 由 0.2.x 版本 1:1 移植（Godot 4.7.2-stable 标准版 GDScript）
# - TAVERN_CHARACTER_POOL：15 位可招募人物（三维 1~10 档）
# - EVENT_LIBRARY：30 个月度大战略事件（花费一律走 cost 字段）
# - pick_month_event：纯确定性 roll_fn 驱动，零随机源
# ============================================================================

const STAGE_ORDER: Dictionary = {
	"manor_lord": 0,
	"regional_lord": 1,
	"duke": 2,
	"king": 3,
	"emperor": 4,
}

const TAVERN_CHARACTER_POOL: Array = [
  {
    "id": "tavern_steward_aldwyn",
    "name": "阿尔德温·灰笔",
    "title": "落魄账房",
    "race": "human",
    "role": "steward",
    "command": 2,
    "stewardship": 8,
    "diplomacy": 5,
    "upkeepGold": 6,
    "hireCostGold": 70,
    "injuredMonthsLeft": 0,
    "bio": "曾在以续亚钟楼区替商行理账二十年，因不肯替权贵做假账而流落边地。一支秃笔、半册旧账簿，便能将庄园钱粮理得井井有条。",
    "trait": "精打细算：内政调度沉稳，账目少有冗余开支"
  },
  {
    "id": "tavern_steward_lissel",
    "name": "莉瑟尔·晨露",
    "title": "林间执事",
    "race": "elf",
    "role": "steward",
    "command": 2,
    "stewardship": 9,
    "diplomacy": 6,
    "upkeepGold": 8,
    "hireCostGold": 95,
    "injuredMonthsLeft": 0,
    "bio": "出身晨露城草药世家，因厌倦长老院无休止的争论而离林游历。她熟悉加兰语公文与林木账册，温声细语间便把一季农桑安排停当。",
    "trait": "长青之才：政务与资源调度细密，历数十年而不倦"
  },
  {
    "id": "tavern_steward_elena",
    "name": "伊莲娜·灰袍",
    "title": "隐秘贤者大档案师",
    "race": "elf",
    "role": "steward",
    "command": 3,
    "stewardship": 8,
    "diplomacy": 9,
    "upkeepGold": 12,
    "hireCostGold": 140,
    "injuredMonthsLeft": 0,
    "bio": "半精灵血统的隐秘贤者学者，专精古加兰语与位面记录。她带着一箱誊抄古卷与古加兰矿层、魔晶断层的拓片而来，既为领地整理典籍，也在暗中观察这位领主是否值得托付知识。",
    "trait": "博闻强识：遗物研究收益见涨，外交情报与典籍整理俱佳"
  },
  {
    "id": "tavern_steward_margaret",
    "name": "玛蒂尔达·铁蔷薇",
    "title": "摄政女总督",
    "race": "human",
    "role": "steward",
    "command": 4,
    "stewardship": 10,
    "diplomacy": 9,
    "upkeepGold": 15,
    "hireCostGold": 175,
    "injuredMonthsLeft": 0,
    "bio": "圣格里恩西南荒郡的前摄政官，三十岁便独力撑起三城赋税与赈济。她熟悉帝国式行省账法，也懂得如何在诸侯之间留足体面。",
    "trait": "总督之才：辖区产出与臣属忠诚俱稳，最擅理顺广土政务"
  },
  {
    "id": "tavern_general_walter",
    "name": "瓦尔特·所罗门",
    "title": "所罗门流亡军尉",
    "race": "human",
    "role": "general",
    "command": 9,
    "stewardship": 6,
    "diplomacy": 6,
    "upkeepGold": 13,
    "hireCostGold": 145,
    "injuredMonthsLeft": 0,
    "bio": "所罗门末裔，其族先祖曾执掌圣加兰十二契约戒中的军阵裂戒。因拒绝铁血十字会的邪祭而遭追猎，他隐姓埋名出没于塔诺与玛格萨酒馆，志在以军功重振家声。",
    "trait": "家传兵法：统兵严整，攻坚与步兵操练极有章法"
  },
  {
    "id": "tavern_general_grigor",
    "name": "格里高利·铁疤",
    "title": "玛格萨老兵",
    "race": "human",
    "role": "general",
    "command": 8,
    "stewardship": 4,
    "diplomacy": 4,
    "upkeepGold": 7,
    "hireCostGold": 78,
    "injuredMonthsLeft": 0,
    "bio": "在玛格萨黑市与魔兽潮里摸爬滚打三十年的老佣兵，左脸一道旧疤从眉骨拉到下颌。他知道哪条林道藏着盗匪，也知道如何让新兵在头一仗活下来。",
    "trait": "黑市宿将：熟悉盗匪与魔兽战法，佣兵中人脉极广"
  },
  {
    "id": "tavern_general_sebastian",
    "name": "塞巴斯蒂安",
    "title": "黄昏修道院苦修骑士长",
    "race": "human",
    "role": "general",
    "command": 9,
    "stewardship": 5,
    "diplomacy": 5,
    "upkeepGold": 14,
    "hireCostGold": 150,
    "injuredMonthsLeft": 0,
    "bio": "身披素灰斗篷的黄昏修道院骑士长，自圣加兰黄昏后便谨守“尘世守墓人”的旧誓。他追剿邪教与污染多年，若发现领主与拜血教或魔女家族勾结，会当即反目离去。",
    "trait": "铁血净世：擅清剿邪教与净化污染，对邪祟绝不留情"
  },
  {
    "id": "tavern_general_orlando",
    "name": "奥兰多·所罗门",
    "title": "裂戒流亡贵族",
    "race": "human",
    "role": "general",
    "command": 10,
    "stewardship": 5,
    "diplomacy": 7,
    "upkeepGold": 16,
    "hireCostGold": 190,
    "injuredMonthsLeft": 0,
    "bio": "所罗门旧部后裔，带着半枚圣加兰十二契约戒的残片与一身旧帝国军阵学问辗转列国——传说另一半随帝党散落弗利茨。他既能指挥重装突破，也懂得在战前以旧族名望为大军借道。",
    "trait": "裂戒将星：三军统率冠绝一时，擅以少数精兵撬动大战局"
  },
  {
    "id": "tavern_engineer_grim",
    "name": "格里姆·齿轮扳手",
    "title": "地精大工程师",
    "race": "goblin",
    "role": "engineer",
    "command": 5,
    "stewardship": 8,
    "diplomacy": 5,
    "upkeepGold": 12,
    "hireCostGold": 140,
    "injuredMonthsLeft": 0,
    "bio": "原赫利阿城首席技师，因坚持把实验锅炉装进议会大厅而被礼貌地请出实验室。他嗅着机油味就能判断蒸汽管路哪里漏气，对工业区的维护账目更是锱铢必较。",
    "trait": "蒸汽狂热：工业区运营维护费大减，军工物资产出见涨"
  },
  {
    "id": "tavern_engineer_borin",
    "name": "博林·黑砧",
    "title": "寒铁重锻师",
    "race": "giant",
    "role": "engineer",
    "command": 7,
    "stewardship": 7,
    "diplomacy": 2,
    "upkeepGold": 11,
    "hireCostGold": 110,
    "injuredMonthsLeft": 0,
    "bio": "巨人王庭南迁高地后，从寒骨城旧炉旁出走的巨人匠师，嫌冰霜议会的监工不懂淬火火候。他抡起锻造锤时像在敲打一座山，矿冶与要塞营造的手艺在南北大陆都排得上号。",
    "trait": "巨匠之手：擅长矿冶与要塞营造，锻炉前从不知疲倦"
  },
  {
    "id": "tavern_merchant_viktor",
    "name": "维克托·银秤",
    "title": "百舌港行商",
    "race": "human",
    "role": "merchant",
    "command": 3,
    "stewardship": 8,
    "diplomacy": 9,
    "upkeepGold": 9,
    "hireCostGold": 100,
    "injuredMonthsLeft": 0,
    "bio": "百舌港水下贸易区的老行商，袖中藏着七种族的名帖与三本不同语言的账簿。他深知哪条商路关税最轻，也深知什么时候该把一枚银币掰成两半花。",
    "trait": "八面玲珑：通晓跨族商路与关税门道，擅长低买高卖"
  },
  {
    "id": "tavern_merchant_nix",
    "name": "尼克丝·铜指",
    "title": "地精商会掮客",
    "race": "goblin",
    "role": "merchant",
    "command": 2,
    "stewardship": 5,
    "diplomacy": 7,
    "upkeepGold": 4,
    "hireCostGold": 42,
    "injuredMonthsLeft": 0,
    "bio": "地精商会里最不起眼的小掮客，却能打听到大商会都迟一步的消息。她收价不高、胃口不大，愿意替领地跑些不太见光的商路。",
    "trait": "铜板嗅觉：消息灵通，肯替庄园跑灰色买卖"
  },
  {
    "id": "tavern_priest_avril",
    "name": "艾薇尔·露叶",
    "title": "晨露城精灵药师",
    "race": "elf",
    "role": "priest",
    "command": 1,
    "stewardship": 7,
    "diplomacy": 6,
    "upkeepGold": 7,
    "hireCostGold": 82,
    "injuredMonthsLeft": 0,
    "bio": "在晨露城树冠温室与草药田里长大的精灵药师，能辨草叶晨露的细微药性。她为伤病者调制药剂，也为领民祈念大地母神的生机。",
    "trait": "百草回春：擅疗伤制药与净化，能安抚伤病者的恐惧"
  },
  {
    "id": "tavern_priest_oswin",
    "name": "奥斯温·灰烬",
    "title": "高地亡语执事",
    "race": "undead",
    "role": "priest",
    "command": 4,
    "stewardship": 6,
    "diplomacy": 4,
    "upkeepGold": 5,
    "hireCostGold": 55,
    "injuredMonthsLeft": 0,
    "bio": "来自诺瑟理旧高地的一位亡语执事——早在亡灵诸邦北徙中部地峡之前，他便已守在墓园边，生前是牧羊人，死后仍保留着对待亡者与生者同样的耐心。他熟悉魂火仪典与净化祷文，身上总带着骨灰与苦艾的气味。",
    "trait": "生死双礼：通晓亡灵仪典与净化法术，能安抚生者与死者"
  },
  {
    "id": "tavern_priest_scarlet",
    "name": "贝亚特丽丝·绯袍",
    "title": "黄昏修道院红衣祭司",
    "race": "human",
    "role": "priest",
    "command": 3,
    "stewardship": 6,
    "diplomacy": 10,
    "upkeepGold": 13,
    "hireCostGold": 155,
    "injuredMonthsLeft": 0,
    "bio": "黄昏修道院少数获准披绯红祭袍的高阶祭司，谨守圣加兰黄昏后的守夜旧约，常年在列强宫廷间斡旋调停。她言辞温和却寸步不让，对邪教渗透与魔女阴谋有着近乎本能的警觉。",
    "trait": "红衣调停：外交斡旋与危机预警俱佳，能安抚诸侯与信众"
  }
]

const EVENTS_DATA_PATH := "res://data/events.json"

static var _loaded: bool = false
static var _base_regular_events: Array = []
static var _base_hidden_events: Array = []
static var _base_easter_egg_events: Array = []
static var _mod_applied: bool = false
static var _active_regular_events: Array = []
static var _active_hidden_events: Array = []
static var _active_easter_egg_events: Array = []


static func _normalize_json_numbers(v: Variant) -> Variant:
	var t := typeof(v)
	if t == TYPE_FLOAT:
		var f := float(v)
		if is_finite(f) and f == floor(f) and absf(f) <= 9007199254740991.0:
			return int(f)
		return f
	if t == TYPE_ARRAY:
		var src: Array = v
		var out: Array = []
		for item in src:
			out.append(_normalize_json_numbers(item))
		return out
	if t == TYPE_DICTIONARY:
		var src_d: Dictionary = v
		var out_d: Dictionary = {}
		for k in src_d.keys():
			out_d[k] = _normalize_json_numbers(src_d[k])
		return out_d
	return v


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_base_regular_events = []
	_base_hidden_events = []
	_base_easter_egg_events = []
	if not FileAccess.file_exists(EVENTS_DATA_PATH):
		push_error("EventsData: missing %s" % EVENTS_DATA_PATH)
		return
	var file := FileAccess.open(EVENTS_DATA_PATH, FileAccess.READ)
	if file == null:
		push_error("EventsData: failed to open %s" % EVENTS_DATA_PATH)
		return
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_ARRAY:
		push_error("EventsData: invalid JSON in %s" % EVENTS_DATA_PATH)
		return
	var raw_arr: Array = _normalize_json_numbers(json.data)
	for item_v in raw_arr:
		if typeof(item_v) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = (item_v as Dictionary).duplicate(true)
		var pool_name := str(entry.get("pool", "regular"))
		entry.erase("pool")
		match pool_name:
			"hidden":
				_base_hidden_events.append(entry)
			"easter_egg":
				_base_easter_egg_events.append(entry)
			_:
				_base_regular_events.append(entry)


static func _active_pool(pool_name: String) -> Array:
	_ensure_loaded()
	if _mod_applied:
		match pool_name:
			"hidden":
				return _active_hidden_events
			"easter_egg":
				return _active_easter_egg_events
			_:
				return _active_regular_events
	match pool_name:
		"hidden":
			return _base_hidden_events
		"easter_egg":
			return _base_easter_egg_events
		_:
			return _base_regular_events


static func reset_mod_overrides() -> void:
	_ensure_loaded()
	_mod_applied = false
	_active_regular_events = []
	_active_hidden_events = []
	_active_easter_egg_events = []


static func _normalize_mod_event_entry(raw_v: Variant, idx: int) -> Dictionary:
	if typeof(raw_v) != TYPE_DICTIONARY:
		return { "ok": false, "error": "events_override 第 %d 项必须是对象" % (idx + 1) }
	var raw: Dictionary = (_normalize_json_numbers(raw_v) as Dictionary).duplicate(true)
	var pool_name := str(raw.get("pool", "regular")).strip_edges()
	if pool_name not in ["regular", "hidden", "easter_egg"]:
		return { "ok": false, "error": "events_override 第 %d 项 pool 非法：%s" % [idx + 1, pool_name] }

	var entry: Dictionary = {}
	if raw.has("event") and typeof(raw["event"]) == TYPE_DICTIONARY:
		entry = raw.duplicate(true)
		entry.erase("pool")
	else:
		var short_id := str(raw.get("id", "")).strip_edges()
		var short_title := str(raw.get("title", "")).strip_edges()
		if short_id.is_empty() or short_title.is_empty():
			return { "ok": false, "error": "events_override 第 %d 项缺少 event 对象或简写 id/title" % (idx + 1) }
		var desc := str(raw.get("description", raw.get("body", "")))
		var raw_choices: Variant = raw.get("choices", null)
		var choices_arr: Array = []
		if typeof(raw_choices) == TYPE_ARRAY and not (raw_choices as Array).is_empty():
			choices_arr = (raw_choices as Array).duplicate(true)
		else:
			choices_arr = [{
				"id": "ack",
				"label": "知悉此事",
				"hint": "记入领地编年史",
				"effects": {},
				"chronicle": "%s：%s" % [short_title, desc if not desc.is_empty() else "边陲传闻已记入档案。"],
			}]
		var evt_obj := {
			"id": short_id,
			"category": str(raw.get("category", "world")),
			"title": short_title,
			"seasonTag": str(raw.get("seasonTag", "Mod")),
			"description": desc,
			"choices": choices_arr,
		}
		entry = {
			"minTurn": int(raw.get("minTurn", 2)),
			"repeatable": bool(raw.get("repeatable", false)),
			"event": evt_obj,
		}
		if raw.has("minStage"):
			entry["minStage"] = str(raw["minStage"])
		if raw.has("season"):
			entry["season"] = str(raw["season"])
		if raw.has("requiresEmpire"):
			entry["requiresEmpire"] = bool(raw["requiresEmpire"])

	var evt_v: Variant = entry.get("event", null)
	if typeof(evt_v) != TYPE_DICTIONARY:
		return { "ok": false, "error": "events_override 第 %d 项缺少有效 event 对象" % (idx + 1) }
	var evt: Dictionary = evt_v
	var evt_id := str(evt.get("id", "")).strip_edges()
	var evt_title := str(evt.get("title", "")).strip_edges()
	var choices_v: Variant = evt.get("choices", null)
	if evt_id.is_empty() or evt_title.is_empty() or typeof(choices_v) != TYPE_ARRAY or (choices_v as Array).is_empty():
		return { "ok": false, "error": "events_override 第 %d 项（%s）需包含 id、title 与至少 1 个 choice" % [idx + 1, evt_id] }
	for ch_v in (choices_v as Array):
		if typeof(ch_v) != TYPE_DICTIONARY:
			return { "ok": false, "error": "events_override 第 %d 项（%s）choice 必须是对象" % [idx + 1, evt_id] }
		var ch: Dictionary = ch_v
		if str(ch.get("id", "")).strip_edges().is_empty() or str(ch.get("label", "")).strip_edges().is_empty():
			return { "ok": false, "error": "events_override 第 %d 项（%s）存在缺少 id 或 label 的 choice" % [idx + 1, evt_id] }
	return { "ok": true, "pool": pool_name, "entry": entry, "id": evt_id }


static func apply_mod_overrides(mod_events: Array) -> Dictionary:
	_ensure_loaded()
	if mod_events.is_empty():
		reset_mod_overrides()
		return { "applied": 0, "replaced": 0, "warnings": [] }
	_active_regular_events = _base_regular_events.duplicate(true)
	_active_hidden_events = _base_hidden_events.duplicate(true)
	_active_easter_egg_events = _base_easter_egg_events.duplicate(true)
	_mod_applied = true

	var applied := 0
	var replaced := 0
	var warnings: Array = []
	for i in range(mod_events.size()):
		var res := _normalize_mod_event_entry(mod_events[i], i)
		if not bool(res.get("ok", false)):
			warnings.append(str(res.get("error", "无效事件条目")))
			continue
		var pool_name := str(res["pool"])
		var entry: Dictionary = res["entry"]
		var evt_id := str(res["id"])
		var target_pool: Array = _active_regular_events
		if pool_name == "hidden":
			target_pool = _active_hidden_events
		elif pool_name == "easter_egg":
			target_pool = _active_easter_egg_events

		var found_idx := -1
		for j in range(target_pool.size()):
			var existing_evt: Dictionary = (target_pool[j] as Dictionary).get("event", {})
			if str(existing_evt.get("id", "")) == evt_id:
				found_idx = j
				break
		if found_idx >= 0:
			target_pool[found_idx] = entry
			replaced += 1
		else:
			target_pool.append(entry)
			applied += 1
	return { "applied": applied, "replaced": replaced, "warnings": warnings }


static func get_tavern_character_pool() -> Array:
	return TAVERN_CHARACTER_POOL.duplicate(true)


static func get_event_library() -> Array:
	return _active_pool("regular").duplicate(true)


static func get_hidden_event_library() -> Array:
	return _active_pool("hidden").duplicate(true)


static func get_easter_egg_event_library() -> Array:
	return _active_pool("easter_egg").duplicate(true)


static func find_event_by_id(event_id: String) -> Variant:
	for pool_name in ["regular", "hidden", "easter_egg"]:
		for entry_v in _active_pool(pool_name):
			if not (entry_v is Dictionary):
				continue
			var evt_v: Variant = (entry_v as Dictionary).get("event", null)
			if evt_v is Dictionary and str((evt_v as Dictionary).get("id", "")) == event_id:
				return (evt_v as Dictionary).duplicate(true)
	return null


static func _has_active_building(state: Dictionary, btype: String) -> bool:
	for dist_var in state.get("districts", []):
		var dist: Dictionary = dist_var
		for slot_var in dist.get("buildings", []):
			var slot: Dictionary = slot_var
			if str(slot.get("type", "")) == btype and int(float(slot.get("activeLevel", 0))) > 0:
				return true
	return false


static func _has_roster_member(state: Dictionary, char_id: String) -> bool:
	for mem_var in state.get("roster", []):
		if str((mem_var as Dictionary).get("id", "")) == char_id:
			return true
	return false


static func _matches_conditions(
	cond: Dictionary,
	state: Dictionary,
	stage_rank: int,
	empire_established: bool,
	seen_ids: Array
) -> bool:
	var turn := int(float(state.get("turn", 1)))
	if int(cond.get("minTurn", 0)) > turn:
		return false
	if cond.has("minStage") and stage_rank < int(STAGE_ORDER.get(str(cond["minStage"]), 0)):
		return false
	if bool(cond.get("requiresEmpire", false)) and not empire_established:
		return false

	if cond.has("requiresSeenAll"):
		for req_id in cond["requiresSeenAll"]:
			if not seen_ids.has(str(req_id)):
				return false

	if cond.has("requiresSeenAny"):
		var any_seen := false
		for req_id in cond["requiresSeenAny"]:
			if seen_ids.has(str(req_id)):
				any_seen = true
				break
		if not any_seen:
			return false

	if cond.has("requiresAnyRosterId"):
		var any_roster := false
		for cid in cond["requiresAnyRosterId"]:
			if _has_roster_member(state, str(cid)):
				any_roster = true
				break
		if not any_roster:
			return false

	if cond.has("requiresAnyBuilding"):
		var any_bldg := false
		for btype in cond["requiresAnyBuilding"]:
			if _has_active_building(state, str(btype)):
				any_bldg = true
				break
		if not any_bldg:
			return false

	if cond.has("requiresAllBuildingGroups"):
		for group_var in cond["requiresAllBuildingGroups"]:
			var group_ok := false
			for btype in (group_var as Array):
				if _has_active_building(state, str(btype)):
					group_ok = true
					break
			if not group_ok:
				return false

	var res: Dictionary = state.get("resources", {})
	if cond.has("requiresMinRelics") and float(res.get("relics", 0)) < float(cond["requiresMinRelics"]):
		return false
	if cond.has("requiresMinHerbs") and float(res.get("herbs", 0)) < float(cond["requiresMinHerbs"]):
		return false

	if cond.has("requiresMinOwnedHexes"):
		var owned := 0
		for h_var in state.get("hexes", []):
			if (h_var as Dictionary).get("ownerId", null) == "player":
				owned += 1
		if owned < int(cond["requiresMinOwnedHexes"]):
			return false

	if bool(cond.get("requiresAnyExploredRuin", false)):
		var has_ruin := false
		for h_var in state.get("hexes", []):
			var h: Dictionary = h_var
			if str(h.get("nodeType", "")) == "ancient_ruin" and bool(h.get("ruinExplored", false)):
				has_ruin = true
				break
		if not has_ruin:
			return false

	if cond.has("requiresAnyZoneOwned"):
		var target_zones: Array = cond["requiresAnyZoneOwned"]
		var zone_ok := false
		for h_var in state.get("hexes", []):
			var h: Dictionary = h_var
			if h.get("ownerId", null) == "player" and target_zones.has(str(h.get("zone", ""))):
				zone_ok = true
				break
		if not zone_ok:
			return false

	if cond.has("requiresAnyRace"):
		var race_key := str(state.get("race", "human"))
		if not (cond["requiresAnyRace"] as Array).has(race_key):
			return false

	if cond.has("requiresAnySeason"):
		var season_key := str(state.get("season", ""))
		if not (cond["requiresAnySeason"] as Array).has(season_key):
			return false

	if cond.has("anyConditionGroup"):
		var any_group := false
		for sub_var in cond["anyConditionGroup"]:
			if _matches_conditions(sub_var as Dictionary, state, stage_rank, empire_established, seen_ids):
				any_group = true
				break
		if not any_group:
			return false

	return true


static func _matches_name_triggers(keywords: Array, state: Dictionary) -> bool:
	var haystacks: Array[String] = [
		str(state.get("lordName", "")).to_lower(),
		str(state.get("manorName", "")).to_lower(),
		str((state.get("heir", {}) as Dictionary).get("name", "")).to_lower(),
	]
	for leg_var in state.get("legions", []):
		var leg: Dictionary = leg_var
		if str(leg.get("ownerId", "")) == "player":
			haystacks.append(str(leg.get("name", "")).to_lower())
	for kw in keywords:
		var needle := str(kw).to_lower()
		if needle.is_empty():
			continue
		for hay in haystacks:
			if hay.find(needle) >= 0:
				return true
	return false


static func _pick_from_pool(pool: Array, roll_fn: Callable) -> Dictionary:
	var pick_roll := float(roll_fn.call())
	var bounded_roll := 0.0
	if is_finite(pick_roll):
		bounded_roll = clampf(pick_roll, 0.0, 0.999999)
	var index := int(floor(bounded_roll * float(pool.size())))
	if index < 0:
		index = 0
	if index >= pool.size():
		index = pool.size() - 1
	return (pool[index] as Dictionary).duplicate(true)


static func pick_month_event(state: Dictionary, roll_fn: Callable) -> Variant:
	var turn := int(float(state.get("turn", 1)))
	if turn <= 1:
		return null
	var trigger := float(roll_fn.call())
	if trigger >= 0.45:
		return null

	var stage_key := str(state.get("stage", "manor_lord"))
	var stage_rank := int(STAGE_ORDER.get(stage_key, 0))
	var empire: Dictionary = state.get("empire", {})
	var empire_established := bool(empire.get("established", false))
	var season_key := str(state.get("season", ""))
	var seen_ids: Array = state.get("seenEventIds", [])

	# 层 1：起名暗号直通彩蛋（turn >= 4）
	if turn >= 4:
		var egg_named: Array = []
		for e_entry in _active_pool("easter_egg"):
			var e_def: Dictionary = e_entry
			var e_evt: Dictionary = e_def.get("event", {})
			var e_id := str(e_evt.get("id", ""))
			if seen_ids.has(e_id):
				continue
			if _matches_name_triggers(e_def.get("nameTriggers", []), state):
				egg_named.append(e_evt)
		if not egg_named.is_empty():
			return _pick_from_pool(egg_named, roll_fn)

	# 层 2：主线隐藏暗史剧情链
	var eligible_hidden: Array = []
	for h_entry in _active_pool("hidden"):
		var h_def: Dictionary = h_entry
		var h_evt: Dictionary = h_def.get("event", {})
		var h_id := str(h_evt.get("id", ""))
		if seen_ids.has(h_id):
			continue
		if h_def.has("season") and str(h_def["season"]) != season_key:
			continue
		if _matches_conditions(h_def, state, stage_rank, empire_established, seen_ids):
			eligible_hidden.append(h_evt)

	if not eligible_hidden.is_empty():
		return _pick_from_pool(eligible_hidden, roll_fn)

	# 层 3：自然建筑/行为低概率邂逅彩蛋（复用 trigger < 0.14，不额外消耗 roll_fn）
	if trigger < 0.14:
		var egg_natural: Array = []
		for e_entry in _active_pool("easter_egg"):
			var e_def: Dictionary = e_entry
			var e_evt: Dictionary = e_def.get("event", {})
			var e_id := str(e_evt.get("id", ""))
			if seen_ids.has(e_id):
				continue
			var nat_cond: Dictionary = e_def.get("naturalConditions", {})
			if _matches_conditions(nat_cond, state, stage_rank, empire_established, seen_ids):
				egg_natural.append(e_evt)
		if not egg_natural.is_empty():
			return _pick_from_pool(egg_natural, roll_fn)

	# 层 4：常规 30 个事件池

	var eligible: Array = []
	for entry in _active_pool("regular"):
		var def: Dictionary = entry
		if int(def.get("minTurn", 0)) > turn:
			continue
		if def.has("minStage") and stage_rank < int(STAGE_ORDER.get(str(def["minStage"]), 0)):
			continue
		if bool(def.get("requiresEmpire", false)) and not empire_established:
			continue
		if def.has("season") and str(def["season"]) != season_key:
			continue
		var evt: Dictionary = def.get("event", {})
		var evt_id := str(evt.get("id", ""))
		if not bool(def.get("repeatable", false)) and seen_ids.has(evt_id):
			continue
		eligible.append(evt)

	if eligible.is_empty():
		return null
	return _pick_from_pool(eligible, roll_fn)
