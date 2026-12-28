class_name CouncilAdvisors
extends RefCounted

## 顾问是教学角色，不进入封臣名册。只使用领主已经掌握的情报。
const TOPICS := {
	"gold_deficit":"budget", "food_shortage":"food", "raid_warning":"battle",
	"magic_shortage":"industry", "border_threat":"diplomacy", "npc_offer":"diplomacy",
	"factory_idle":"industry", "gear_shortage":"battle", "over_force_limit":"muster",
	"unregistered_heir":"heir", "stage_ready":"rank", "research_paused":"institute",
	"blockaded_port":"blockade", "unescorted":"colony", "idle_transport":"navy",
}
const NAMES := {
	"steward":"内政官 · 伊瑟", "general":"军务官 · 雷纳",
	"envoy":"外交官 · 洛汶", "admiral":"航海长 · 玛芮",
}


static func _known(f: Dictionary) -> bool:
	return f.alive and f.get("discovered", true)


static func _ships(s: Dictionary) -> bool:
	return s.get("fleets", []).any(func(f: Dictionary) -> bool: return f.ownerId == "player")


static func _routes(s: Dictionary) -> bool:
	return s.get("seaRoutes", []).any(func(r: Dictionary) -> bool: return r.ownerId == "player")


static func _port(s: Dictionary) -> bool:
	return EconomyEngine.has_building(s, "trade_port") or s.hexes.any(func(h: Dictionary) -> bool: return h.ownerId == "player" and h.get("colony") == "sea")


# 记录首遇的主题，保留到玩家主动翻阅。情况解除也能回顾当时涉及的规则。
static func topics(s: Dictionary, advice: Array) -> Array[String]:
	var result: Array[String] = []
	for item: Dictionary in advice:
		var id: String = TOPICS.get(item.id, "")
		if not id.is_empty() and not result.has(id): result.append(id)
	if WarEngine.is_busy(s, "player") or not s.claims.is_empty(): result.append("war")
	if not s.battleReports.is_empty(): result.append("battle")
	if not s.get("colonists", {}).is_empty(): result.append("colony")
	if _routes(s): result.append("sea_trade")
	if _ships(s) or _port(s): result.append("navy")
	if s.stage == "emperor": result.append("empire")
	elif s.stage != "manor_lord": result.append("rank")
	if TechEngine.has_tech(s, "academia"): result.append("institute")
	if EconomyEngine.has_building(s, "market"): result.append("market")
	if not s.factions.filter(_known).is_empty(): result.append("diplomacy")
	if TerritoryEngine.pending_outposts(s, "player") > 0: result.append("frontier")
	return result


static func _note(role: String, title: String, body: String, topic: String, link: String, target: Dictionary) -> Dictionary:
	return {"role":role, "title":title, "body":body, "topic":topic, "link":link, "target":target}


static func _priority(advice: Array, ids: Array, role: String, preface: String) -> Dictionary:
	for item: Dictionary in advice:
		if item.id in ids:
			return _note(role, item.title, preface + item.detail, TOPICS[item.id], "前往处理", item)
	return {}


static func _domestic(s: Dictionary, advice: Array) -> Dictionary:
	var alert := _priority(advice, ["food_shortage", "gold_deficit", "factory_idle", "magic_shortage", "unregistered_heir", "research_paused"], "steward", "请先处理这件事。")
	if not alert.is_empty(): return alert
	var net: Dictionary = s.previewLedger.net
	var account := "本月预计金币 %s，粮食 %s。" % [IronTheme.fmt_signed(net.gold), IronTheme.fmt_signed(net.food)]
	var tech := LordPath.research_target(s)
	if not tech.is_empty():
		return _note("steward", "让学者有事可做", account + "还有空闲的研究线。我建议先看「%s」的收益。" % TechEngine.tech_name(tech), "study", "查看研究", {"tab":"research","tech":tech})
	for kind: String in LordPath.plans(s):
		var build := LordPath.construction(s, kind)
		if not build.districtId.is_empty():
			return _note("steward", build.title, account + "区块尚有余力。" + build.detail, "build", "查看蓝图", build)
	return _note("steward", "给下个月留点余钱", account + "请先核对俸禄和维护，再拨款开工。", "budget", "查看国库", {"page":"resource","key":"gold"})


static func _army(s: Dictionary, advice: Array) -> Dictionary:
	var alert := _priority(advice, ["raid_warning", "gear_shortage", "over_force_limit"], "general", "出发前，先把后方稳住。")
	if not alert.is_empty(): return alert
	var size := MilitaryEngine.get_total_army_size(s)
	var force := MilitaryEngine.get_force_limit(s)
	var target: int = GameConstants.STAGE_DEFS[s.stage].get("nextRequirements", {}).get("minArmySize", 0)
	if size < target:
		return _note("general", "晋升还缺 %d 人" % (target - size), "现有 %d 人，动员软上限 %d。扩军前先算军饷，超编会提高负担。" % [size, force.softCap], "muster", "检阅军团", {"tab":"military","focus":"muster"})
	return _note("general", "整补后再进军", "麾下已有 %d 人。交战前先看组织度、补给和克制，给受损的队伍留出整补时间。" % size, "battle", "查看军团", {"tab":"military","focus":"legions"})


static func _envoy(s: Dictionary, advice: Array) -> Dictionary:
	var alert := _priority(advice, ["border_threat", "npc_offer", "stage_ready"], "envoy", "我已备好文书。")
	if not alert.is_empty(): return alert
	if WarEngine.is_busy(s, "player") or not s.claims.is_empty():
		return _note("envoy", "先弄清战争目标", "请核对宣称和盟友。优先守住目标地，在议和前看清战争分数和条款。", "war", "查看局势", {"tab":"empire"})
	var cap := TerritoryEngine.empire_capacity(s)
	var brief := "已接触 %d 个存续国家，疆域容量 %d/%d。" % [s.factions.filter(_known).size(), cap.used, cap.cap]
	if s.stage == "emperor":
		return _note("envoy", "霸权进度 %d%%" % s.empire.hegemonyScore, brief + "检查臣属忠诚和总督任命，稳住边疆。", "empire", "管理帝国", {"tab":"empire"})
	if cap.over > 0:
		return _note("envoy", "扩张已超过容量", brief + "先巩固控制、提高容量，免得影响力受损。", "rank", "检查领地", {"tab":"territory"})
	var goal := LordPath.objective(s, TurnEngine.can_advance_stage(s))
	if goal.get("id") == "frontier":
		return _note("envoy", goal.title, brief + goal.detail, "frontier", "前往边境", goal)
	return _note("envoy", "结盟前先通商", brief + "留意邻国的诉求和信誉，提前物色盟友。", "diplomacy", "查看列国", {"tab":"empire"})


static func _navy(s: Dictionary, advice: Array) -> Dictionary:
	var alert := _priority(advice, ["blockaded_port", "unescorted", "idle_transport"], "admiral", "海上有新消息。")
	if not alert.is_empty(): return alert
	if _routes(s):
		return _note("admiral", "守住海上商路", "沿航线查看已知威胁，调同格空载战舰护商，必要时在海盗出没的航段巡逻。", "sea_trade", "查看航线", {"tab":"military","focus":"navy"})
	if _port(s) or _ships(s):
		return _note("admiral", "准备远航", "检查船厂、船只耐久和运力。把军团与舰队调到同一港口，再安排登船。", "navy", "检阅舰队", {"tab":"military","focus":"navy"})
	return _note("admiral", "先找一段海岸", "将沿海资源点纳入版图，开辟区块，再建贸易港和造船厂。内陆领地可以稍后再考虑出海。", "navy", "查看贸易港", LordPath.construction(s, "trade_port"))


static func meeting(s: Dictionary) -> Array[Dictionary]:
	var advice := MonthBrief.advice(s)
	return [_domestic(s, advice), _army(s, advice), _envoy(s, advice), _navy(s, advice)]
