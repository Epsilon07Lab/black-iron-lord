class_name CampaignLessons
extends RefCounted

# 新手路线。所有目标都能稍后返回；主线不以浏览过页面或成功规划远期路线作为实际操作。
const IDS := ["welcome", "build", "research", "recruit", "move", "month", "review", "outpost", "district", "promote"]
const LABELS := ["初登领地", "开工建设", "首项研究", "扩充卫队", "调动军团", "推进下月", "阅读月报", "建立哨站", "开辟区块", "晋升爵位"]


static func _card(title: String, task: String, why: String, destination: Dictionary, jump: String, target: String) -> Dictionary:
	return {"title":title, "task":task, "why":why, "destination":destination, "jump":jump, "target":target}


static func describe(id: String, s: Dictionary) -> Dictionary:
	match id:
		"welcome":
			return _card("从庄园到地方领主", "每回合一个月。先看顶部钱粮和每月增减，再看左上方的「本月建议」。", "没有行动点限制。领主之路会追踪爵位条件，手册可随时查阅。拖动标题可移动这张卡。", {"page":"path"}, "查看目标", "path")
		"build":
			var kind := "lumber_camp"
			if LordPath.building_site(s, kind).is_empty():
				for candidate: String in LordPath.plans(s):
					if not LordPath.building_site(s, candidate).is_empty():
						kind = candidate
						break
			var build := LordPath.construction(s, kind)
			var info: Dictionary = GameConstants.BUILDING_DEFS[kind]
			var task := "建议先建%s，也可新建或升级其他建筑。" % info.name
			if build.districtId.is_empty(): task = "暂时无法开工。可升级已有建筑、补充材料，或推进月份恢复建造力。"
			return _card("让庄园开始生产", task, "%s。开工即扣物资与建造力。先结算生产，再竣工，新建筑下次结算才会贡献产量。" % info.shortEffect, build, "找建筑", "Build_" + kind)
		"research":
			var tech := LordPath.research_target(s)
			var task := "选择一项可研究的科技。" if tech.is_empty() else "点击「%s」的研究按钮，或任选一项可用科技。" % TechEngine.tech_name(tech)
			return _card("开始第一项研究", task, "社会、生产、军事各有一条独立研究线。建议三科都安排研究。科技树可以拖动，规划路线会补齐前置。", {"tab":"research", "tech":tech}, "找科技", "research")
		"recruit":
			var unit := GameConstants.unit_def("light_infantry", s.race)
			return _card("批量招募士兵", "选择单次 5 或 10 人，再点%s的「＋」。一次招满 5 人即可。" % unit.name, "按住 Ctrl 招 5 人、Shift 招 10 人。征兵减少平民，增加军费。当月新兵可用减号撤回，全额退款。", {"tab":"military", "focus":"muster"}, "去招募", "muster")
		"move":
			return _card("让卫队走一步", "左键选中己方兵棋，右键相邻的己方陆地，完成实际移动。", "先在境内练习。行军消耗机动，越境可能遭遇伏击。规划路线后要等队伍真正移动才算完成。", {"tab":"map", "focus":"move"}, "定位军团", "move")
		"month":
			return _card("让时间前进一个月", "查看钱粮净额，再点击右上角的下月按钮。军团待命和空槽可以保留。", "结算会推进建设、研究与各国行动，并自动存档。有风险可先跳转处理，事件需要你亲自决定。", {}, "", "end_month_btn")
		"review":
			if s.chronicles.is_empty():
				return _card("等待第一份月报", "先推进一个月，月报才会生成。", "月报列出真实结算。上方的净额预测则会随新决策变化。", {}, "", "end_month_btn")
			return _card("回顾本月的成果", "查看月报，区分已经入库的产量与刚竣工的建筑。", "点顶栏「编年史」，可在「军事战报」定位战场，在「财政月报」按月查账。", {"page":"report"}, "读月报", "report")
		"outpost", "district":
			var site := LordPath.frontier(s)
			var title := "取得第一块新领土" if id == "outpost" else "把领土变成区块"
			var why := "进军不等于取得领土。选择相邻无主陆地，先清守军，再建哨站。优先有资源点、可设区的地块。"
			if id == "district":
				why = "领土并入后仍需巩固控制力。达到 %d 后，备齐%s，在地块详情开辟区块。普通荒野无法设区。" % [GameConstants.CONTROL_MIN_FOR_DISTRICT, IronTheme.format_cost(TurnEngine.DISTRICT_COST)]
			return _card(title, site.title + "。 " + site.detail, why, site, "定位地块" if site.has("hexId") else "去地图", site.focus)
		"promote":
			if s.stage != "manor_lord":
				return _card("领主之路 · 晋升成功", "", "进阶实战会核对当下的战役进度，已达成的条件会自动勾选。你还可以从手册重新打开它。", {"page":"practice"}, "进阶实战", "")
			var advance := TurnEngine.can_advance_stage(s)
			var why := "晋升可提高区块和军团上限。左下角的「领主之路」追踪下一爵位，手册收录后续发展路线和顾问建议。"
			if advance.ready:
				return _card("晋升地方领主", "条件已齐，到「外交与帝国」确认晋升。", why, {"tab":"empire"}, "去晋升", "promote")
			var goal := LordPath.objective(s, advance)
			return _card("晋升地方领主", goal.title + "。 " + goal.detail, why, {"page":"path"}, "领主之路", "path")
	return {}


static func feedback(id: String, s: Dictionary) -> String:
	match id:
		"build": return "工程已经安排。到区块的建筑槽查看剩余工期和投产收益。"
		"research": return "已有研究成果或在研项目。每月结算后，科技树顶部会更新进度。"
		"recruit": return "已完成批量征兵。全军现有 %d 人，记得在顶栏核对新的钱粮净额。" % MilitaryEngine.get_total_army_size(s)
		"move": return "军团已抵达。点右下角「编队」查看剩余机动和驻地。"
		"month": return "已经进入 %d 年 %d 月。下月预测已更新，上月结果可以在月报里查到。" % [s.year, s.month]
		"review": return "已查看月报。想再看时，从编年史或手册打开「上月报告」。"
		"outpost": return "哨站正在筹建，守到下个月再检查控制力。" if TerritoryEngine.pending_outposts(s, "player") else "版图已扩大。接下来挑一块能设区的资源地。"
		"district": return "现在已有 %d 个区块。新地可以建造了，回到领主之路核对剩余晋升条件。" % s.districts.size()
		"promote": return "你已成为%s。可以继续挑战下一项目标，或向顾问请教贸易、海军与外交。" % GameConstants.STAGE_DEFS[s.stage].title
	return ""


static func achieved(id: String, s: Dictionary, actions: Dictionary) -> bool:
	match id:
		"welcome": return true
		"build":
			return actions.has("build") or s.districts.any(func(d: Dictionary) -> bool:
				return d.buildings.any(func(b: Dictionary) -> bool: return b.level > 1 or b.type not in ["farm", "manor_hall", "housing"]))
		"research": return not TechEngine.active(s.tech).is_empty() or not s.tech.known.is_empty()
		"recruit", "move", "review": return actions.has(id)
		"month": return s.turn > 1
		"outpost": return actions.has("outpost") or TerritoryEngine.pending_outposts(s, "player") > 0 or TerritoryEngine.owned_land_count(s, "player") > 2
		"district": return s.districts.size() > 2
		"promote": return s.stage != "manor_lord"
	return false


static func record(actions: Dictionary, before: Dictionary, after: Dictionary, action: Dictionary) -> void:
	match action.type:
		"BUILD_BUILDING", "UPGRADE_BUILDING": actions.build = true
		"RECRUIT_UNITS":
			if int(action.count) >= 5: actions.recruit = true
		"BUILD_OUTPOST": actions.outpost = true
		"MOVE_OR_ATTACK_LEGION", "MARCH_LEGIONS", "PLAN_MARCH", "JOINT_ATTACK", "END_MONTH":
			for army: Dictionary in after.legions:
				if army.ownerId != "player": continue
				var previous := GameConstants.lookup(before.legions, army.id)
				if not previous.is_empty() and army.hexId != previous.hexId:
					actions.move = true
					return
