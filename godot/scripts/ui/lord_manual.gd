class_name LordManual
extends RefCounted

## 手册只索引当前族群可用的内容。章节、情境讲解与顾问共用同一条目和入口。
const C = preload("res://scripts/engine/constants.gd")
const CATEGORIES := ["全部", "入门", "进阶", "物资", "建筑", "科技", "兵种"]
const CHAPTERS := {
	"start":["入门", "第一月做什么", "先点顶部的金币和粮食，确认下月还能剩多少。到领地选一个区块开工，再到科技树安排研究。用军团在自家领地练习移动，最后推进下月。地图左下角的「领主之路」会追踪爵位条件。", "查看晋升条件", {"page":"path"}],
	"month":["入门", "月结、净额与首月报告", "每回合一个月。造价和招募费立即支付，顶栏预测之后的月结。先处理红色风险，再查看黄色提醒。军团待命和空槽可以保留。推进月份后，点顶栏「编年史」查看上月收支和工程成果。", "阅读上月报告", {"page":"report"}],
	"build":["入门", "区块、蓝图与建造力", "选区块后点「建筑蓝图」。开工要有空槽、物资和建造力。查看锁定条件可追溯科技或前置设施。建造力随月份恢复。工程在生产结算后交付，下一次月结才有新增产出。已有建筑可在上方升级。", "选址建设", {"tab":"territory","focus":"build"}],
	"budget":["入门", "国库亏空、人口与税收", "点击顶部金币查税收、商贸、俸禄和维护。若即将亏空，先暂停扩军，在财政页检查税率与平民人数。提高税负前看清治安等代价。住房使人口上限提高，征兵则会从平民中抽人。", "查财政与人口", {"tab":"territory","focus":"finance"}],
	"food":["入门", "缺粮与过冬", "看粮食库存能否抵消下月赤字。来不及等农场投产时，先检查市场能否买粮，暂停扩军。季节会影响收成，丰收时为冬季留余粮。亡灵的资源需求不同，以本族账本为准。", "核对粮食", {"page":"resource","key":"food"}],
	"study":["入门", "并行研究与规划路线", "社会、生产、军事三科可以同时研究，各科可再预排五项。选一个发展方向查看蓝框建议，点研究或规划后才执行。跨科前置由规划自动补入。切换研究会保留进度。", "打开科技树", {"tab":"research"}],
	"muster":["入门", "征兵、兵种与自动补员", "在军团编制选择单次人数，再点兵种旁的加号。Ctrl 和 Shift 可临时改为 5 或 10 人。缺少名额或钱粮时只能招到当前上限。当月新兵可用减号撤回，遣散老兵不退款。开启自动补员后，分清现有人数和补员目标。", "查看军团编制", {"tab":"military","focus":"muster"}],
	"march":["入门", "移动、行军与取消", "按住 WASD 或方向键移动地图，滚轮缩放。点右下角的部队或按 Alt+1 至 Alt+6 定位。左键选军团，右键点相邻己方陆地练习移动。长途行军先选「规划路线」，点终点核对抵达时间与损失，再按回车确认。左键点别处可退出预览。自动行军遇敌或受阻会停，选中队伍可停止行军。", "前往地图", {"tab":"map"}],
	"frontier":["入门", "从哨站到新区块", "点接壤的无主陆地，先查看守军和资源点。清除守军后建哨站，守住到并入。选可设区的资源点，驻军或修官道巩固控制。控制力达到 %d 后备齐%s，点「开辟区块」。普通荒野只能扩张领土。", "寻找地块", {"focus":"frontier"}],
	"heir":["入门", "酒馆、将领与继承人", "酒馆可招揽人才。到军团与人物查看候选人，在酒馆与继承中安排继承。若没有册封继承人，领主身故时王朝有覆灭危险。任命将领前核对能力与俸禄。", "查看继承人", {"tab":"military","focus":"tavern"}],
	"industry":["进阶", "产业链、缺料与停工", "铁矿提供矿石，冶炼厂制成金属，工坊和锻造厂再加工。点产业管理中的短缺项，逐级检查原料、工人和维护工具。缺料时先保上游。主动暂停或库存达标也会停工，恢复供给前检查生产计划。", "检查生产线", {"tab":"territory","focus":"industry"}],
	"institute":["进阶", "研究院与高阶科技", "先完成户籍登记和学术圈，给首都预留一个建筑槽，兴建研究院。研究院每升一级开放一层科技。若研究暂停，查看该科的条件提示，核对研究院等级与前置项目。识字率也会影响研究速度。", "定位学术圈", {"tab":"research","tech":"academia"}],
	"battle":["进阶", "战斗、克制与补给", "先查看地形和战前预估，比较组织度、兵种克制与装备供给。照顾侧翼和退路。装备短缺会让相关兵种战力逐月下降。战后打开「编年史」的「军事战报」核对伤亡，回到国内整补，再决定是否追击。", "查阅战报", {"focus":"chronicle"}],
	"diplomacy":["进阶", "初遇列国与边境危机", "侦察发现邻国后，点击其地块查看国家详情。先核对关系、边境要求和盟友，再决定赠礼、通商、签互不侵犯或结盟。收到使节提议要留意答复期限，增兵也能改变边境威胁。", "查看已知列国", {"tab":"empire"}],
	"war":["进阶", "宣称、战争与和谈", "先在国家详情选择战争目的与宣称目标，核算影响力。宣称就绪后递交宣战书，外交博弈期间整军。开战后优先控制目标地，查看战争分数和厌战。占领后仍须在和谈中落实条款。", "查看外交局势", {"tab":"empire"}],
	"market":["进阶", "市场、地区贸易与交易所", "临时短缺可查市场报价。地区贸易还要有可用商路，受阻时用「在地图上定位断点」排查。自动贸易会反复消耗库存或金币，先留军费和过冬粮。证券有涨跌风险，观察持仓和费用。", "查看市场", {"tab":"exchange"}],
	"rank":["进阶", "从地方领主到皇帝", "每次晋升都要同时满足领地、区块和军力等条件。地方领主开始为议事厅留地，随后准备王宫、信誉和盟友。称帝考察月金总收入。点领主之路逐项核对缺口，再去外交与帝国确认。", "查看晋升条件", {"page":"path"}],
	"navy":["进阶", "港口、造船与登船", "在沿海区块建贸易港或殖民港，再建造船厂。点地图上的港口订船。把舰队与军团调到同一港口，核对运力后登船。最慢的船决定航速，沉船上的士兵会阵亡。到岸后记得让军团登陆。", "查看舰队与港口", {"tab":"military","focus":"navy"}],
	"sea_trade":["进阶", "海上商路、海盗与护商", "在港口选择海路相通的本国港或已发现的通商国港口。每港可始发一条商路，往返各结算一次。遇到红色威胁航段，可派同格空载战舰护商，或在附近海域设置巡逻。", "查阅海上商路", {"tab":"military","focus":"navy"}],
	"blockade":["进阶", "封锁、突围与解围", "战时将至少两艘战舰编成一队，合计火力达到 5，驶至敌港邻海下令封锁。被封港口贸易收入减半，仍可造船、维修和登船。守方可以从港内突围，或从外海调兵解围。", "检阅舰队", {"tab":"military","focus":"navy"}],
	"colony":["进阶", "殖民队与海外飞地", "在本土招募殖民队，抵达己方港口后集结入海。航程中会损失人员，派战舰与殖民队同格护航。抵达无主且无守军的陆地时至少保留 8 人，登陆后就地建点可自动开港。", "查看地图", {"tab":"map"}],
	"empire":["进阶", "帝国治理与世界霸权", "称帝后任命枢密院成员和总督，核对法令的代价与地方控制。保住臣属忠诚，避免边境反叛。要取得世界霸权，所有仍存续的其他国家都须臣服。", "管理帝国", {"tab":"empire"}],
}


static func _entry(id: String, category: String, title: String, body: String, link: String, target: Dictionary) -> Dictionary:
	return {"id":id, "category":category, "title":title, "body":body, "link":link, "target":target}


static func _requirements(info: Dictionary) -> String:
	var needs: Array[String] = []
	if info.has("requiredStage"): needs.append(C.STAGE_DEFS[info.requiredStage].title)
	if info.has("requiredTech"): needs.append(TechEngine.tech_name(info.requiredTech))
	if info.has("requiredBuilding"): needs.append(C.BUILDING_DEFS[info.requiredBuilding].name)
	if info.get("requiresCoastal", false): needs.append("沿海")
	return "　条件包括" + "、".join(needs) if not needs.is_empty() else ""


static func entries(s: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in CHAPTERS:
		var row: Array = CHAPTERS[id]
		var text: String = row[2]
		if id == "frontier": text = text % [C.CONTROL_MIN_FOR_DISTRICT, IronTheme.format_cost(TurnEngine.DISTRICT_COST)]
		out.append(_entry(id, row[0], row[1], text, row[3], row[4]))
	for key: String in C.RESOURCE_KEYS:
		var lore: Dictionary = WorldLore.RESOURCE_LORE.get(key, {})
		var note := "%s　库存 %d，月净额 %s" % [lore.get("desc", ""), s.resources.get(key, 0), IronTheme.fmt_signed(s.previewLedger.net.get(key, 0))]
		out.append(_entry("res_" + key, "物资", IronTheme.res_name(key), note, "查看收支与来源", {"page":"resource","key":key}))
	for kind: String in C.BUILDING_DEFS:
		if C.race_lacks_building(s.race, kind): continue
		var info: Dictionary = C.BUILDING_DEFS[kind]
		var note := "%s。建造需%s，工期 %d 个月，每月维护 %d 金。%s" % [info.shortEffect, IronTheme.format_cost(info.cost), info.months, info.upkeepGold, _requirements(info)]
		out.append(_entry("building_" + kind, "建筑", info.name, note, "定位建筑蓝图", {"tab":"territory","focus":"build","kind":kind}))
	for id: String in TechEngine.ids_for(s.race):
		var info: Dictionary = C.TECH_DEFS[id]
		var benefit := "、".join(TechEngine.describe(id, s.race))
		var note := "%s　%s　%s" % [info.desc, benefit, "已掌握" if TechEngine.has_tech(s, id) else "所需研究点 %d" % TechEngine.cost(s, id)]
		out.append(_entry("tech_" + id, "科技", info.name, note, "定位科技", {"tab":"research","tech":id}))
	for kind: String in C.UNIT_TYPES:
		if C.race_lacks_unit(s.race, kind): continue
		var info := C.unit_def(kind, s.race)
		var targets: Array[String] = []
		for other: String in info.counters:
			targets.append(WorldLore.unit_name(other, s.race))
		var note := "攻 %d　防 %d　机动 %d　招募需%s。%s" % [info.attack, info.defense, info.mobility, IronTheme.format_cost(info.recruitCost), _requirements(info)]
		if not targets.is_empty(): note += "　克制" + "、".join(targets)
		out.append(_entry("unit_" + kind, "兵种", WorldLore.unit_name(kind, s.race), note, "查看军团编制", {"tab":"military","focus":"muster"}))
	return out
