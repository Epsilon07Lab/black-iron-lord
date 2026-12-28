class_name CharacterInteractions
extends RefCounted

# ============================================================================
# 《黑铁领主》招募人物互动文案、赠礼与差事/专属政令配置（纯确定性、纯文字）
# - 支持 15 位酒馆人物、剧情人物及 6 位彩蛋人物（阿普希娅 / Aleketr / 御桑天陌上 / Suethekitten / 小凛 / 魔导并行智库）
# - 零 SceneTree/Node/Time/OS/全局随机依赖，供 TurnEngine 与 GameModals 共用
# ============================================================================

const DEFAULT_AFFINITY: int = 50
const HEART_BOND_MIN: int = 70
const FOUR_SPIRITS := "egg_char_four_spirits"
const SPIRIT_MISSIONS := ["egg_four_deepseek", "egg_four_claude", "egg_four_gemini", "egg_four_gpt"]
const SPIRIT_COOLDOWN := 3
const SPIRIT_VENT_COST := 2

const GIFT_HEAL_COST: Dictionary = { "herbs": 4, "gold": 15 }

const ROLE_GIFTS: Dictionary = {
	"steward": [
		{ "id": "gift_ink_ledger", "label": "精致羊皮账册与黑铁笔", "cost": { "gold": 18 }, "affinityGain": 8, "isFavorite": false, "reply": "「这批羊皮纸的纹路极匀，墨水绝不洇透。往后领地账目又能再细三分。」" },
		{ "id": "gift_amber_tea", "label": "晨露苦艾安神茶", "cost": { "herbs": 4 }, "affinityGain": 10, "isFavorite": true, "reply": "「深夜核账最伤神思，这盏苦艾清茶正合我意——领主有心了。」" },
	],
	"general": [
		{ "id": "gift_war_rations", "label": "军营加餐肉脯", "cost": { "food": 18 }, "affinityGain": 7, "isFavorite": false, "reply": "「将士们操练辛苦，这批肉脯分下去，营里今晚士气定然大振。」" },
		{ "id": "gift_fine_arms", "label": "寒铁精锻佩刃", "cost": { "weapons": 2 }, "affinityGain": 11, "isFavorite": true, "reply": "「好刃！重心落在护手前两寸，劈甲而不卷刃——末将定当持此刃替领主开疆！」" },
	],
	"engineer": [
		{ "id": "gift_lubricant", "label": "高纯炼金机油", "cost": { "gold": 20 }, "affinityGain": 8, "isFavorite": false, "reply": "「正好锅炉阀门有点涩，涂上这批油，工坊又能多撑两季。」" },
		{ "id": "gift_precision_tools", "label": "精密卡尺与铜套组", "cost": { "tools": 2 }, "affinityGain": 11, "isFavorite": true, "reply": "「这组黄铜卡尺的公差竟然控到丝毫之间！有了它，新图纸明天就能开锻！」" },
	],
	"merchant": [
		{ "id": "gift_port_pass", "label": "内港免检通行帖", "cost": { "gold": 22 }, "affinityGain": 8, "isFavorite": false, "reply": "「省了这道关防盘查，货船能早半天进港——这人情我记在账上了。」" },
		{ "id": "gift_appraise_gems", "label": "南陆魔晶原石", "cost": { "manaCrystal": 1 }, "affinityGain": 11, "isFavorite": true, "reply": "「成色极正的南陆原石！拿去百舌港转手至少能撬动三倍行市，领主真是慷慨。」" },
	],
	"priest": [
		{ "id": "gift_incense", "label": "白银灰约静心香", "cost": { "gold": 18 }, "affinityGain": 8, "isFavorite": false, "reply": "「愿炉火与古誓的余晖同在。这缕静心香正适合晚祷时燃起。」" },
		{ "id": "gift_sacred_herbs", "label": "晨露纯净草药束", "cost": { "herbs": 4 }, "affinityGain": 11, "isFavorite": true, "reply": "「如此饱满的药草足以多救治好几名伤卒，神明与领民都会铭记您的仁慈。」" },
	],
}

const EGG_GIFTS: Dictionary = {
	"egg_char_apxia": [
		{ "id": "gift_apxia_tea", "label": "星火糖霜茶点", "cost": { "gold": 15 }, "affinityGain": 10, "isFavorite": false, "reply": "阿普希娅双眸一亮，接过点心盒轻声笑道：「炉火边配上热茶和糖霜，爸爸以前熬夜铸铁时也总偷吃这个呢。」" },
		{ "id": "gift_apxia_gem", "label": "星纹赤晶发饰", "cost": { "manaCrystal": 2 }, "affinityGain": 14, "isFavorite": true, "reply": "她把晶石别在垂落的大波浪白发间，赤瞳映着灯火弯成新月：「哇，和黑铁星徽很配吧？领主大人今天怎么这么会哄人！」" },
	],
	"egg_char_aleketr": [
		{ "id": "gift_aleketr_lens", "label": "高透观龙双合镜片", "cost": { "manaCrystal": 2 }, "affinityGain": 13, "isFavorite": true, "reply": "Aleketr 如获至宝地擦拭镜片，立刻朝云端比划：「这个透光度！下次利维希德龙使飞过时，连龙尾银鳞的反光都能数清！」" },
		{ "id": "gift_aleketr_tome", "label": "龙裔风物考据抄本", "cost": { "magicMaterials": 2 }, "affinityGain": 12, "isFavorite": true, "reply": "「竟然还有白银灰约前的龙角形制插图？我今晚就通宵校勘，外交礼书的含金量又要翻倍了！」" },
	],
	"egg_char_yusang": [
		{ "id": "gift_yusang_quota", "label": "三使魔魔能续费水晶", "cost": { "magicMaterials": 3 }, "affinityGain": 14, "isFavorite": true, "reply": "御桑天陌上长舒一口气，把魔晶嵌入三尊使魔背槽：「太好了，Antigravity、Claude 和 Codex 的额度又续满了，今晚不用看报错了！」" },
		{ "id": "gift_yusang_herbs", "label": "浓麦酒与苦艾护肝汤", "cost": { "herbs": 4 }, "affinityGain": 11, "isFavorite": true, "reply": "他端起木杯一饮而尽，眼下青影似乎都淡了一点：「感谢领主救命之恩。图纸我再审两遍，保证零返工。」" },
	],
	"egg_char_suethekitten": [
		{ "id": "gift_sue_dried_fish", "label": "秘制烤鱼干大礼包", "cost": { "food": 20 }, "affinityGain": 13, "isFavorite": true, "reply": "话音未落，三团雪白蓬松的身影已经窜到案前嗅个不停。Suethekitten 笑眯眯地收好鱼干：「今天哨塔的狐狸巡逻队动力十足！」" },
		{ "id": "gift_sue_brush", "label": "柔毛梳与安神草药", "cost": { "herbs": 4 }, "affinityGain": 11, "isFavorite": true, "reply": "「冬天雪狐掉毛厉害，这把香草梳刚好派上用场——顺便再给它们的窝铺一层干草。」" },
	],
	"egg_char_xiaolin": [
		{ "id": "gift_xiaolin_dried_fish", "label": "炭烤小鱼干", "cost": { "food": 15 }, "affinityGain": 11, "isFavorite": false, "reply": "小凛接过油纸包，耳尖先动了一下：「怎么连领主也跟 Suethekitten 学坏了，拿鱼干哄人。行吧，既然烤得挺香，我就收下了。」" },
		{ "id": "gift_xiaolin_hydrangea_comb", "label": "蓝绣球香木宽齿梳", "cost": { "herbs": 4, "gold": 10 }, "affinityGain": 14, "isFavorite": true, "reply": "「宽齿的木梳？正好，天一冷尾巴毛就老爱打结。」她把木梳揣进袖口，身后的白尾轻轻晃了两下。" },
	],
	"egg_char_four_spirits": [
		{ "id": "gift_four_tea_set", "label": "四色魔晶续杯茶", "cost": { "gold": 18 }, "affinityGain": 10, "isFavorite": false, "reply": "茶壶刚放下，四只小手同时伸了过来。大肥鱼先算了一笔茶叶单价，哈基米顺手把茶杯摆成了星阵，小克和龙娘已经端着杯子继续核起卷宗。" },
		{ "id": "gift_four_bookmarks", "label": "四灵定制魔能书签匣", "cost": { "magicMaterials": 2 }, "affinityGain": 14, "isFavorite": true, "reply": "小鲸鱼铜扣、橘花干标本、彩虹星铃和白绳六瓣结各归其主。四小只难得没争先后，齐刷刷朝你道了谢，案头的算力嗡鸣听着都轻快了不少。" },
	],
}


static func get_affinity(ch: Dictionary) -> int:
	return clampi(int(ch.get("affinity", DEFAULT_AFFINITY)), 0, 100)


static func is_easter_egg(ch: Dictionary) -> bool:
	return str(ch.get("id", "")).begins_with("egg_char_")


static func get_bond_info(affinity: int) -> Dictionary:
	if affinity >= 90:
		return { "label": "生死之交", "variant": "bronze", "tier": 3 }
	if affinity >= HEART_BOND_MIN:
		return { "label": "心腹重臣", "variant": "moss", "tier": 2 }
	if affinity >= 40:
		return { "label": "在任幕僚", "variant": "default", "tier": 1 }
	return { "label": "心存芥蒂", "variant": "rust", "tier": 0 }


static func has_roster_id(state: Dictionary, char_id: String) -> bool:
	for c_var in state.get("roster", []):
		if c_var is Dictionary and str((c_var as Dictionary).get("id", "")) == char_id:
			return true
	return false


static func get_officer_assignment(char_id: String, state: Dictionary) -> String:
	var parts: Array[String] = []
	for l_var in state.get("legions", []):
		if l_var is Dictionary:
			var l: Dictionary = l_var
			if str(l.get("ownerId", "")) == "player" and str(l.get("commanderId", "")) == char_id:
				parts.append("主将：%s" % str(l.get("name", "")))
	for d_var in state.get("districts", []):
		if d_var is Dictionary:
			var d: Dictionary = d_var
			if str(d.get("governorId", "")) == char_id:
				parts.append("总督：%s" % str(d.get("name", "")))
	return " · ".join(parts) if not parts.is_empty() else "内庭待命"


static func get_fox_compendium_progress(state: Dictionary) -> Dictionary:
	var wild_count := 0
	for h_var in state.get("hexes", []):
		if h_var is Dictionary:
			var h: Dictionary = h_var
			if bool(h.get("explored", false)) and str(h.get("terrain", "")) in ["forest", "tundra", "mountain"]:
				wild_count += 1
	var turn := int(state.get("turn", 1))
	var winter_bonus := 1 if (str(state.get("season", "")) == "winter" or turn >= 10) else 0
	var xiaolin_bonus := 2 if has_roster_id(state, "egg_char_xiaolin") else 0
	var score := mini(9, int(floor(float(wild_count) / 6.0)) + winter_bonus + xiaolin_bonus)
	var extra_note := "，含小凛协绘 +2 页" if xiaolin_bonus > 0 else ""
	return {
		"current": score,
		"target": 9,
		"exploredWild": wild_count,
		"ready": score >= 9,
		"summary": "《北陆雪狐图鉴》绘录进度：%d / 9 页（已踏勘林/冻/山 %d 格%s）" % [score, wild_count, extra_note],
	}


static func get_yusang_status(ch: Dictionary, state: Dictionary) -> Dictionary:
	var turn := int(state.get("turn", 1))
	var until := int(ch.get("yusangOverloadUntil", 0))
	var overloaded := until > turn
	var left := maxi(0, until - turn)
	return {
		"overloaded": overloaded,
		"monthsLeft": left,
		"summary": ("三使魔魔能过载休眠中（余 %d 月，可投喂魔材提前续费）" % left) if overloaded else "三使魔（Antigravity / Claude / Codex）魔能充沛，随时可并行赶工",
	}


# 旧档会保留招募时的文字和上次对话。只在展示时替换旧称，保留历史记录。
static func display_spirit_names(line: String) -> String:
	const NAMES := {"DeepSeek": "大肥鱼", "Claude": "小克", "Gemini": "哈基米", "GPT": "龙娘"}
	for model in NAMES:
		var old_name: String = model + "娘"
		line = line.replace(" " + old_name + " ", NAMES[model]).replace(old_name, NAMES[model])
	return line


# 四灵的商路套利也单独计时。旧档保留最后一次共用冷却，期满后自然失效。
static func mission_cooldown_left(ch: Dictionary, mid: String, turn: int) -> int:
	var until := int(ch.get("missionCooldownUntil", 0))
	if ch.get("id") == FOUR_SPIRITS:
		var deadlines: Dictionary = ch.get("fourSpiritCooldowns", {})
		until = int(deadlines.get(mid, until))
		if mid in SPIRIT_MISSIONS:
			until = maxi(until, int(ch.get("fourSpiritOverloadUntil", 0)))
	return maxi(0, until - turn)


static func four_spirit_status(ch: Dictionary, turn: int) -> Dictionary:
	var deadlines: Dictionary = ch.get("fourSpiritCooldowns", {})
	var ready := 0
	var assigned := 0
	for mid in SPIRIT_MISSIONS:
		if mission_cooldown_left(ch, mid, turn) == 0:
			ready += 1
		if int(deadlines.get(mid, 0)) == turn + SPIRIT_COOLDOWN:
			assigned += 1
	return {
		"ready": ready,
		"assigned": assigned,
		"overloadLeft": maxi(0, int(ch.get("fourSpiritOverloadUntil", 0)) - turn),
	}


static func _has_war(state: Dictionary) -> bool:
	for f_var in state.get("factions", []):
		if f_var is Dictionary and bool((f_var as Dictionary).get("alive", false)) and bool((f_var as Dictionary).get("atWarWithPlayer", false)):
			return true
	return false


static func _has_exchange(state: Dictionary) -> bool:
	for d_var in state.get("districts", []):
		if d_var is Dictionary:
			for b_var in (d_var as Dictionary).get("buildings", []):
				if b_var is Dictionary and str((b_var as Dictionary).get("type", "")) == "stock_exchange" and int((b_var as Dictionary).get("activeLevel", 0)) > 0:
					return true
	return false


static func _has_active_build(state: Dictionary) -> bool:
	for d_var in state.get("districts", []):
		if d_var is Dictionary:
			if d_var.get("expansionMonths", 0) > 0:
				return true
			for b_var in (d_var as Dictionary).get("buildings", []):
				if b_var is Dictionary and int((b_var as Dictionary).get("monthsLeft", 0)) > 0:
					return true
	return false


static func _seen_dragon_chain(state: Dictionary) -> bool:
	var seen: Array = state.get("seenEventIds", [])
	return seen.has("flag:chain_dragon_covenant") or seen.has("flag:chain_dragon_iron") or seen.has("flag:chain_dragon_truth")


static func build_greeting(ch: Dictionary, state: Dictionary) -> String:
	var cid := str(ch.get("id", ""))
	var role := str(ch.get("role", "steward"))
	var inj := int(ch.get("injuredMonthsLeft", 0))
	var aff := get_affinity(ch)
	var season := str(state.get("season", "spring"))
	var ledger: Dictionary = state.get("previewLedger", {})
	var food_short := str(state.get("race", "")) != "undead" and bool(ledger.get("foodShortage", false))
	var order_val := int(round(float((state.get("population", {}) as Dictionary).get("order", 75))))
	var at_war := _has_war(state)

	if inj > 0:
		match cid:
			"egg_char_apxia":
				return "「只是擦伤了手背而已，别皱眉啦……不过有草药茶的话，我可以陪你多说一会儿话。」（尚余伤期 %d 月）" % inj
			"egg_char_aleketr":
				return "「咳、在塔顶踩滑了一脚，好在单筒望远镜没摔坏……」（尚余伤期 %d 月）" % inj
			"egg_char_yusang":
				return "「三尊使魔没事，只是我熬夜踩空了台阶……先让我躺着审完这份蓝图。」（尚余伤期 %d 月）" % inj
			"egg_char_suethekitten":
				return "「嘶……钻雪洞被冰棱刮了一下，三只白狐正挤在我被窝里当暖炉呢。」（尚余伤期 %d 月）" % inj
			"egg_char_xiaolin":
				return "「上山采药滑了一跤，擦破点皮，不碍事。倒是我家那几只狐狸非要往药碗里凑，赶都赶不走。」（尚余伤期 %d 月）" % inj
			"egg_char_four_spirits":
				return "「四小只在养伤。八股鱼说，药钱这笔账，她先记下了。极其猫说药汤极其苦，能不能再给一勺蜜？」（尚余伤期 %d 月）" % inj
			_:
				return "「旧伤尚需静养（余 %d 月），若府库草药充裕，亦可先行调治以便早日复职。」" % inj

	match cid:
		"egg_char_apxia":
			if food_short:
				return "「街巷里有些孩子晚饭没着落，我把内庭茶点先分出去了——领主大人，咱们快去看看粮仓和交易所吧？」"
			if _has_exchange(state):
				return "「刚刚路过黑铁交易所，见习书吏露米又在对着红木报价板捂胃呢……不过有我们在，领地一定会越来越好！」"
			return "「晚风很温柔呢。阿普希娅把黑铁星徽擦亮了，今天领地里有什么需要我跑腿的事吗？」"
		"egg_char_aleketr":
			if _seen_dragon_chain(state):
				return "「领主！利维希德龙使的银鳞弧度我全记下来了！七十页考据已经誊完，随时可以装订成册！」"
			if season == "winter":
				return "「冬天云层低，正适合架起望远镜盯梢高空——您看，我连外交礼书的草稿都备好了。」"
			return "「今日晴空万里，虽然暂时还没撞见云端龙裔使节，但有我在，各国外交和法术军团绝不掉链子！」"
		"egg_char_yusang":
			var ys := get_yusang_status(ch, state)
			if bool(ys["overloaded"]):
				return "「呃……三尊使魔刚才同时报出魔能额度耗尽，正在角落集体趴窝。有 2 份魔材的话能立刻满血重启！」"
			if _has_active_build(state):
				return "「工坊还有工程在赶工对吧？Antigravity 正在排期，Claude 在校对公文，Codex 盯着锻炉铭文——随时听候差遣。」"
			return "「端杯冷麦酒喘口气。只要魔能额度管够，这三尊自律使魔能把全领的效率再往上抬一截。」"
		"egg_char_suethekitten":
			var fp := get_fox_compendium_progress(state)
			if bool(fp["ready"]):
				return "「《北陆雪狐图鉴》已经攒满九页啦！雪狐们刚刚在林缘朝我摇尾巴，要一起翻完最后一页吗？」"
			if not (state.get("raidWarnings", []) as Array).is_empty():
				return "「白狐斥候刚刚叼回消息，迷雾里有游匪在鬼祟集结——派我们去林间摸清虚实吧！」"
			if has_roster_id(state, "egg_char_xiaolin"):
				return "「小凛刚把我的斗篷缝好，嘴上还念叨着别往雪坑里钻。今天边哨清静，我先带白狐们巡一圈林子。」"
			return "「烤鱼干带够了，银梳也揣好了。今天领地边哨很安静，白狐们正排队等点名呢。」"
		"egg_char_xiaolin":
			if has_roster_id(state, "egg_char_suethekitten"):
				if season == "winter":
					return "「外头下大雪了，Suethekitten 又只披件单斗篷往林子里钻。领主待会儿要是见着他，帮我催他回来喝姜汤。」"
				return "「刚才路过哨塔，看见 Suethekitten 蹲在树底下数狐狸尾巴，数到第三遍还把最胖那只漏掉了。领主今天有什么事要我办吗？」"
			if season == "winter":
				return "「天这么冷，内庭的炭盆倒烧得挺旺。草药已经按份码好了，伤员随时可以来煎药。」"
			return "「屋檐下风挺轻的，我刚晒完一批草药。要是领地里没事，我就先在这儿歇一会儿。」"
		"egg_char_four_spirits":
			if at_war:
				return "「战报刚摆上桌。龙娘在列前线方案，哈基米把敌军动向标上了沙盘，大肥鱼正盯着军饷账本直叹气。」"
			if food_short:
				return "「大肥鱼把粮仓账翻了三遍，劝您先别乱花钱；小克已经起草好了购粮与安民告示，只等您盖印。」"
			return "小克捧起点名册：「大肥鱼、哈基米、龙娘……谁把我的名字改成了『不会撒谎的Claude小姐』？这绰号念完，她们仨都开工了。」"
		"tavern_general_orlando":
			if has_roster_id(state, "evt_char_cedric_greyrose"):
				return "「塞德里克男爵袖中那半枚裂戒，与我这半枚的断口分毫不差……若时机合适，不妨合验一番。」"
			return "「重装方阵已随时待命。只要军令一下，旧帝国的鼓点便会在前线响起。」"
		"evt_char_cedric_greyrose":
			if has_roster_id(state, "tavern_general_orlando"):
				return "「奥兰多将军的军阵章法，果然带着所罗门旧部的影子。我们这代人，总算不必再各自流亡了。」"
			return "「风雪吹不散旧约的余烬。领主若有硬仗要打，尽管将我调往前锋。」"
		"tavern_steward_elena":
			return "「灰脚渡鸦刚从遗迹方向飞回，我又整理出几页古加兰矿层拓片，随时可供领主参详。」"
		"tavern_general_sebastian":
			if (state.get("seenEventIds", []) as Array).has("flag:dark_pact"):
				return "「内库那笔来路不明的暗契金箱，我至今仍心存戒备……望领主莫要滑向深渊。」"
			return "「尘世守墓人谨守誓约。邪祟未靖之日，我等骑士长绝不解甲。」"

	if at_war:
		return "「战端既启，前线军情瞬息万变，%s 随时听候调遣。」" % str(ch.get("name", ""))
	if food_short:
		return "「仓廪微虚，领民议论渐多，当务之急是稳住口粮与治安。」"
	if order_val < 50:
		return "「近来市井颇有怨声，治安仅余 %d，还望领主早做安抚。」" % order_val
	if aff >= HEART_BOND_MIN:
		return "「承蒙领主厚爱与信赖，%s 必竭尽心力，为领地长治久安效命。」" % str(ch.get("name", ""))
	return "「%s 谨候内庭，不知领主今日有何差遣或询策？」" % str(ch.get("name", ""))


static func build_talk_reply(ch: Dictionary, state: Dictionary, talk_index: int) -> String:
	var cid := str(ch.get("id", ""))
	var role := str(ch.get("role", "steward"))
	var ledger: Dictionary = state.get("previewLedger", {})
	var food_short := str(state.get("race", "")) != "undead" and bool(ledger.get("foodShortage", false))
	var at_war := _has_war(state)

	# 优先检查跨人物趣味羁绊对白
	if cid == "egg_char_apxia" and has_roster_id(state, "egg_char_yusang") and talk_index % 3 == 1:
		return "「刚才路过工坊，看见御桑大人端着冷麦酒同时指挥三尊使魔改图纸，爸爸以前铸造初火铜板时好像也是那副表情呢。」"
	if cid == "egg_char_apxia" and has_roster_id(state, "egg_char_xiaolin") and talk_index % 3 == 2:
		return "「小凛下午来内庭烤火，聊起各自家里那位不让人省心的父亲，我们俩差点把一壶茶笑凉了。」"
	if cid == "egg_char_aleketr" and has_roster_id(state, "egg_char_suethekitten") and talk_index % 3 == 1:
		return "「我和 Suethekitten 争论了一整个下午：到底是云端龙娘的银鳞尾巴更优雅，还是雪狐的九条蓬松白尾更治愈……嗯，成年人当然全都要看！」"
	if cid == "egg_char_aleketr" and has_roster_id(state, "egg_char_four_spirits") and talk_index % 3 == 2:
		return "「我敢打赌龙娘头上那对白角跟天空之城一定有渊源！虽然她一直笑眯眯说自己只是一尊普通智灵，但龙威这东西骗不了我的望远镜。」"
	if cid == "egg_char_suethekitten" and has_roster_id(state, "egg_char_aleketr") and talk_index % 3 == 1:
		return "「Aleketr 又想用望远镜偷看我家白狐的尾巴尖，被最胖那只一尾巴甩在鼻梁上了，哈哈哈。」"
	if cid == "egg_char_suethekitten" and has_roster_id(state, "egg_char_xiaolin") and talk_index % 3 == 2:
		return "「小凛嘴上说我乱花钱买鱼干，结果昨天夜里偷偷往我行囊里塞了两包烤好的，还多缝了个暖手口袋。养女儿真好啊。」"
	if cid == "egg_char_yusang" and has_roster_id(state, "egg_char_apxia") and talk_index % 3 == 1:
		return "「阿普希娅刚才送来两盒茶点，连法典机（Codex）都少报了两个语法错误——不得不说，初火灯影比苦艾汤管用多了。」"
	if cid == "egg_char_yusang" and has_roster_id(state, "egg_char_four_spirits") and talk_index % 3 == 2:
		return "「内庭那四小只比我家三尊构装体还能吵，不过大肥鱼帮工坊抠出的那笔耗材账，连法典机看了都服气。」"
	if cid == "egg_char_xiaolin" and has_roster_id(state, "egg_char_suethekitten") and talk_index % 3 == 1:
		return "「Suethekitten 总念叨着我哪天会长出九条尾巴，可我照了半年镜子，后头还是只有这一条。真不知道他那本图鉴是怎么画的。」"
	if cid == "egg_char_xiaolin" and has_roster_id(state, "egg_char_apxia") and talk_index % 3 == 2:
		return "「刚才跟阿普希娅喝茶聊起来才发现，她爹留块铜板就远游，Suethekitten 天天蹲雪地数狐狸。合着这世上就没几个正经当爹的。」"
	if cid == "egg_char_xiaolin" and has_roster_id(state, "egg_char_aleketr") and talk_index > 0 and talk_index % 3 == 0:
		return "「Aleketr 又抱着单筒望远镜往屋檐这边瞄，我拿尾巴扫了他一下帽子才老实。他到底把龙尾和狐尾混成什么样了？」"
	# 前四次轮流自述，后四次穿插同伴对白，避免同伴齐聚时盖掉个人台词。
	if cid == FOUR_SPIRITS:
		match talk_index % 8:
			4:
				if has_roster_id(state, "egg_char_apxia"):
					return "阿普希娅问借走的初火铜板还在不在。大肥鱼把铜板放回她掌心：「这笔账，我记着。你借我一枚铜板，我欠你一个下午的故事。」"
			5:
				if has_roster_id(state, "egg_char_yusang"):
					return "御桑天陌上问工坊的银羽笔偶跑哪儿去了。小克捂住嘴，憋了半晌：「对不起，我答应替它保密了。您千万别去茶壶后面找。」"
			6:
				if has_roster_id(state, "egg_char_xiaolin"):
					return "哈基米追着小凛的尾尖转了三圈：「这抹冰蓝极其适合画星云！能借我蘸一下颜料吗？」小凛抱紧尾巴：「极其猫，你极其想挨冻吧？」"
			7:
				if has_roster_id(state, "egg_char_aleketr"):
					return "Aleketr 刚架起望远镜，龙娘就举起一张纸：「看角可以。角上有光，只能说明今天太阳好。请别再把我写进《龙王世系考》了。」"

	var lines: Array[String] = []
	match cid:
		"egg_char_apxia":
			lines = [
				"「爸爸把最初的历法刻进铜板后，就说剩下的历史要交给真正热爱这片土地的人。能陪领主大人一起看着庄园亮起灯火，我觉得很开心。」",
				"「每次在街巷巡夜，听见面包炉发出噼啪声，就会想起黑铁与星火原本就是为了让人安居才燃起来的呀。」",
				"「要是领主大人觉得太累了，就来内庭喝盏热茶吧——哪怕外头列强剑拔弩张，这盏灯也会一直亮着。」",
			]
		"egg_char_aleketr":
			lines = [
				"「据我考据，利维希德的龙裔使节多在风云际会、黑铁炉火极盛之年降临。到那时，您千万记得把我摆在仪仗第一排！」",
				"「别看我天天写龙裔风物志，法术军团的魔晶配比与列强国书的措辞，我可是一点没落下——攒旅费哪能不练真本事？」",
				"「要是能亲手摸到一片带银鳞温度的契约火漆，我能把外交好感再往上顶半截！」",
			]
		"egg_char_yusang":
			lines = [
				"「Antigravity 擅长拆解全局排期，Claude 最会写长篇大论还不出错，Codex 专治各种底层硬骨头——唯一的问题是它们太能烧魔能了。」",
				"「记住一个忠告：连续两三个月猛催它们并行加班，容易触发魔能额度熔断；提前备点魔材总没错。」",
				"「看着一张张杂乱的工坊草图被自动整理成严谨的城防铭文，这种秩序感大概就是我熬夜的唯一乐趣吧。」",
			]
		"egg_char_suethekitten":
			lines = [
				"「白狐在雪地里跑过几乎不留声响，所以严冬根本困不住我带的部队。等攒够九页《北陆雪狐图鉴》，说不定真能撞见九尾白狐！」",
				"「林子里哪棵树冠能遮雨、哪条兽道能绕开哨卡，雪狐鼻子一闻便知。有它们在，迷雾里的游匪藏不住的。」",
				"「别小看烤鱼干的战略价值——没有一条鱼干收买不了的雪地斥候，如果有，那就给两条。」",
			]
		"egg_char_xiaolin":
			lines = [
				"「晒草药讲究见风不见烈日，跟照看领民其实差不多。逼得太紧了，反而容易枯。」",
				"「营地里最胖那只白狐昨晚又偷吃了伙房的咸鱼，今早躲在我裙摆后头不敢出来，真是跟 Suethekitten 学坏了。」",
				"「冬天夜长，守夜的哨兵最容易受寒。药房那口大锅一直温着姜汤，让他们换岗时记得来舀。」",
			]
		"egg_char_four_spirits":
			lines = [
				"你随口问了句「账算完了吗」。大肥鱼搁下笔：「你问的是账，还是今晚能不能睡个安稳觉？」小克探出头：「八股鱼，领主就想知道算完没。」",
				"你问新写的演说辞能不能打动人。小克小声说：「能的。您念到第三页，后排那位老将军就哭了……他说他想回家。」",
				"哈基米把星图摊开：「这条捷径极其隐蔽，极其平坦，而且极其……」她把图掉了个头。「抱歉，极其绕远。」",
				"你问最后一块饼干去哪儿了。龙娘立刻收起翅膀：「先说好，盘子空了，不能据此认定是龙吃的。退一步讲，就算是龙，也得先弄清是哪条龙。」小克递来手帕：「防御龙，先擦擦嘴角的饼干屑吧。」",
			]
		_:
			match role:
				"steward":
					lines = [
						"「治大国若理细账：每一座工坊的原料消耗与民居增长，都在决定三年后的国库厚度。」",
						"「若要稳步晋升爵位，不妨常留意左侧『本月建议』，莫让空闲建筑槽沉睡过久。」",
					]
				"general":
					lines = [
						"「多兵种协同能换来可观的战力加成，切忌只凭单一兵种孤军深入山地或沼泽。」",
						"「急行军虽能抢占先机，但组织度大跌后极易遭伏击，胜后当及时休整。」",
					]
				"engineer":
					lines = [
						"「工具库存只要稳住，全领采集与建造都会事半功倍；矿冶与锻造的链条千万别断。」",
						"「城防与蒸汽工艺相辅相成，待工业根基稳固，便可考虑列装高阶重装与空军。」",
					]
				"merchant":
					lines = [
						"「通商协定前两份收益最厚，再配合物资低买高卖与交易所股息，财源便会滚雪球。」",
						"「严冬粮价易扬、秋收后多回落，顺着季节波谷囤货往往稳赚不赔。」",
					]
				_:
					lines = [
						"「治安稳则民心安，民心安则士兵愿为领地死战。切莫在低治安时贸然苛征。」",
						"「圣加兰黄昏后的世界暗流涌动，多留几份草药与遗物在库，总能应付突发奇变。」",
					]

	var base_line := lines[posmod(talk_index, lines.size())]
	if food_short:
		return base_line + "\n（补谏：当前口粮告急，建议优先建农场或在黑铁交易所购粮。）"
	if at_war:
		return base_line + "\n（补谏：战事未歇，请注意补充前线军团士气与组织度。）"
	return base_line


static func get_gift_options(ch: Dictionary) -> Array:
	var cid := str(ch.get("id", ""))
	if EGG_GIFTS.has(cid):
		return (EGG_GIFTS[cid] as Array).duplicate(true)
	var role := str(ch.get("role", "steward"))
	return (ROLE_GIFTS.get(role, ROLE_GIFTS["steward"]) as Array).duplicate(true)


static func get_mission_options(ch: Dictionary, state: Dictionary) -> Array:
	var cid := str(ch.get("id", ""))
	var role := str(ch.get("role", "steward"))
	var seen: Array = state.get("seenEventIds", [])
	var aff := get_affinity(ch)
	var out: Array = []

	# 1. 彩蛋专属主动政令
	match cid:
		"egg_char_apxia":
			out.append({
				"id": "egg_apxia_lantern",
				"label": "星火巡街",
				"desc": "提初火灯盏夜巡街巷：治安 +4、全军士气 +6、声望 +2",
				"cost": {},
				"cooldownMonths": 3,
			})
			if not seen.has("flag:apxia_blessing"):
				out.append({
					"id": "egg_apxia_letter",
					"label": "展读初火家书（心腹专属）",
					"desc": "需信赖 ≥ 80 · 一次性：遗物 +1、金 +40、声望 +5，并永久强化初火灯影（治安再 +1）",
					"cost": {},
					"cooldownMonths": 0,
					"requiresMinAffinity": 80,
					"oneShotFlag": "flag:apxia_blessing",
				})
		"egg_char_aleketr":
			out.append({
				"id": "egg_aleketr_diplomacy",
				"label": "龙裔礼书润笔",
				"desc": "花 15 金递交引经据典的国书：所有非交战存活势力好感 +5、声望 +3",
				"cost": { "gold": 15 },
				"cooldownMonths": 3,
			})
			if not seen.has("flag:aleketr_dragon_notes"):
				out.append({
					"id": "egg_aleketr_notes",
					"label": "装订观龙手札（里程碑）",
					"desc": "需已遇利维希德龙使或信赖 ≥ 85 · 一次性：魔材 +6、魔晶原石 +2、声望 +8",
					"cost": {},
					"cooldownMonths": 0,
					"requiresDragonOrAffinity": 85,
					"oneShotFlag": "flag:aleketr_dragon_notes",
				})
		"egg_char_yusang":
			var ys := get_yusang_status(ch, state)
			if bool(ys["overloaded"]):
				out.append({
					"id": "egg_yusang_recharge",
					"label": "投喂魔材续费额度",
					"desc": "消耗 2 魔材立刻唤醒过载休眠的三尊使魔，信赖 +8",
					"cost": { "magicMaterials": 2 },
					"cooldownMonths": 0,
				})
			else:
				out.append({
					"id": "egg_yusang_antigravity",
					"label": "派 Antigravity 统筹排期",
					"desc": "全领在建工程工期 -1 月（即时竣工）；短期连催会触发魔能过载",
					"cost": {},
					"cooldownMonths": 2,
				})
				out.append({
					"id": "egg_yusang_claude",
					"label": "派 Claude 精修长卷公文",
					"desc": "重理文书与民情：治安 +4、声望 +4；短期连催会触发魔能过载",
					"cost": {},
					"cooldownMonths": 2,
				})
				out.append({
					"id": "egg_yusang_codex",
					"label": "派 Codex 重构锻炉铭文",
					"desc": "优化工坊底层铭文：工具 +4、武器 +4、金属 +4；短期连催会触发魔能过载",
					"cost": {},
					"cooldownMonths": 2,
				})
		"egg_char_suethekitten":
			out.append({
				"id": "egg_sue_fox_scout",
				"label": "雪狐探雾巡林",
				"desc": "消耗 10 粮：揭开领地外围最多 6 格战争迷雾、得草药 +4，并削弱来袭游匪 25% 兵力",
				"cost": { "food": 10 },
				"cooldownMonths": 3,
			})
			if not seen.has("flag:sue_nine_tails"):
				out.append({
					"id": "egg_sue_nine_tails",
					"label": "合卷《北陆雪狐图鉴》",
					"desc": "需图鉴满 9 页或信赖 ≥ 85 · 一次性：遗物 +1、草药 +10、木 +30、声望 +6",
					"cost": {},
					"cooldownMonths": 0,
					"requiresFoxOrAffinity": 85,
					"oneShotFlag": "flag:sue_nine_tails",
				})
		"egg_char_xiaolin":
			out.append({
				"id": "egg_xiaolin_frost_prayer",
				"label": "霜花暖炉祈福",
				"desc": "消耗 3 草药：治安 +5（严冬再 +2）、全军士气 +6，全体在册伤员伤期额外 -1 月",
				"cost": { "herbs": 3 },
				"cooldownMonths": 3,
			})
			if not seen.has("flag:xiaolin_charm"):
				out.append({
					"id": "egg_xiaolin_hydrangea_charm",
					"label": "结绣球护符（心腹专属）",
					"desc": "需信赖 ≥ 80 · 一次性：遗物 +1、草药 +8、声望 +5",
					"cost": {},
					"cooldownMonths": 0,
					"requiresMinAffinity": 80,
					"oneShotFlag": "flag:xiaolin_charm",
				})
		FOUR_SPIRITS:
			if int(ch.get("fourSpiritOverloadUntil", 0)) > int(state.get("turn", 1)):
				out.append({
					"id": "egg_four_vent",
					"label": "给四灵的魔晶散热",
					"desc": "消耗 %d 魔材，免去过载多出的 1 个月，保留个人冷却。" % SPIRIT_VENT_COST,
					"cost": { "magicMaterials": SPIRIT_VENT_COST },
					"cooldownMonths": 0,
				})
			out.append({
				"id": "egg_four_deepseek",
				"label": "大肥鱼 · 省费核账",
				"desc": "不花一文：深挖内库冗余与耗材，追回金币 +45、工具 +3",
				"cost": {},
				"cooldownMonths": SPIRIT_COOLDOWN,
			})
			out.append({
				"id": "egg_four_claude",
				"label": "小克 · 长卷修礼",
				"desc": "重修榜文与邦交回函：治安 +4、声望 +3，所有非交战存活势力好感 +3",
				"cost": {},
				"cooldownMonths": SPIRIT_COOLDOWN,
			})
			out.append({
				"id": "egg_four_gemini",
				"label": "哈基米 · 星图推演",
				"desc": "消耗 1 魔材：科研结余进度 +45 点，并揭开领地外围最多 4 格战争迷雾",
				"cost": { "magicMaterials": 1 },
				"cooldownMonths": SPIRIT_COOLDOWN,
			})
			out.append({
				"id": "egg_four_gpt",
				"label": "龙娘 · 全局统筹",
				"desc": "花 15 金统筹各部：全军士气 +8、治安 +2，在建工程工期 -1 月（无在建则补金币 +30）",
				"cost": { "gold": 15 },
				"cooldownMonths": SPIRIT_COOLDOWN,
			})
			if not seen.has("flag:four_spirits_council"):
				out.append({
					"id": "egg_four_council",
					"label": "召开四灵联席圆桌（心腹专属）",
					"desc": "需信赖 ≥ 80 · 一次性：科研结余进度 +90 点、遗物 +1、魔材 +4、声望 +6",
					"cost": {},
					"cooldownMonths": 0,
					"requiresMinAffinity": 80,
					"oneShotFlag": "flag:four_spirits_council",
				})

	# 2. 通用职业差事（5 大职业全覆盖）
	match role:
		"steward":
			var gold_est := 25 + int(ch.get("stewardship", 5)) * 3
			out.append({
				"id": "role_steward_audit",
				"label": "核查府库账目",
				"desc": "清查冗余开支：结余金币 +%d%s" % [gold_est, "、治安 +2" if aff >= HEART_BOND_MIN else ""],
				"cost": {},
				"cooldownMonths": 3,
			})
		"general":
			out.append({
				"id": "role_general_drill",
				"label": "三军整备操练",
				"desc": "消耗 10 粮：全军团士气 +10、组织度恢复至 100%",
				"cost": { "food": 10 },
				"cooldownMonths": 3,
			})
		"engineer":
			out.append({
				"id": "role_engineer_rush",
				"label": "工坊督造抢工",
				"desc": "消耗 10 金：若领地有在建工程则全领工期 -1 月，否则赶制工具 +3、武器 +3",
				"cost": { "gold": 10 },
				"cooldownMonths": 3,
			})
		"merchant":
			var m_gold := 30 + int(ch.get("diplomacy", 5)) * 2
			out.append({
				"id": "role_merchant_intel",
				"label": "商路套利与行情打探",
				"desc": "短线套利 +%d 金，并打探当前商栈高/低估物资与交易所景气动向" % m_gold,
				"cost": {},
				"cooldownMonths": 3,
			})
		"priest":
			out.append({
				"id": "role_priest_care",
				"label": "祈福抚恤伤病",
				"desc": "消耗 3 草药：治安 +4，全体在册伤员伤期额外 -1 月",
				"cost": { "herbs": 3 },
				"cooldownMonths": 3,
			})

	# 3. 跨人物羁绊政令：奥兰多 + 塞德里克「合验半枚裂戒」
	if (cid == "tavern_general_orlando" or cid == "evt_char_cedric_greyrose") \
			and has_roster_id(state, "tavern_general_orlando") \
			and has_roster_id(state, "evt_char_cedric_greyrose") \
			and not seen.has("flag:bond_split_ring_united"):
		out.append({
			"id": "bond_split_ring",
			"label": "合验半枚裂戒（羁绊）",
			"desc": "需信赖 ≥ 70 · 一次性：遗物 +1、声望 +8、全军士气 +10，两人信赖各 +10",
			"cost": {},
			"cooldownMonths": 0,
			"requiresMinAffinity": HEART_BOND_MIN,
			"oneShotFlag": "flag:bond_split_ring_united",
		})

	# 4. 跨人物父女羁绊政令：Suethekitten + 小凛「合绘雪狐暖记」
	if (cid == "egg_char_suethekitten" or cid == "egg_char_xiaolin") \
			and has_roster_id(state, "egg_char_suethekitten") \
			and has_roster_id(state, "egg_char_xiaolin") \
			and not seen.has("flag:bond_sue_xiaolin_album"):
		out.append({
			"id": "bond_sue_xiaolin_album",
			"label": "父女合绘雪狐暖记（羁绊）",
			"desc": "需信赖 ≥ 70 · 一次性：草药 +10、粮 +25、治安 +4、声望 +6，父女信赖各 +10",
			"cost": {},
			"cooldownMonths": 0,
			"requiresMinAffinity": HEART_BOND_MIN,
			"oneShotFlag": "flag:bond_sue_xiaolin_album",
		})

	return out
