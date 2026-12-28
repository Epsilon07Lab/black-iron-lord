class_name DynamicScore
extends RefCounted

## 配乐只读取当前视角可知的局势。抽曲独立于战役和看海巡游的随机序列。
## db 按原录音的平均电平调平。outro 是提前接入下一首的秒数，包含各曲长短不同的弱尾音。
const TRACKS := {
	"angevin": {"title": "Angevin", "isrc": "USUAN1200110", "db": -6.0, "outro": 6.0, "scene": "主菜单 · 加冕"},
	"lord_of_the_land": {"title": "Lord of the Land", "isrc": "USUAN1400022", "db": 1.0, "outro": 9.0, "scene": "大地图 · 领地经营"},
	"teller_of_the_tales": {"title": "Teller of the Tales", "isrc": "USUAN1400020", "db": 1.0, "outro": 14.0, "scene": "日常政务 · 编年史"},
	"skye_cuillin": {"title": "Skye Cuillin", "isrc": "USUAN1100346", "db": -8.0, "outro": 13.0, "scene": "精灵 · 远洋探索"},
	"five_armies": {"title": "Five Armies", "isrc": "USUAN1100875", "db": -10.0, "outro": 10.0, "scene": "交战 · 帝国争霸"},
	"moorland": {"title": "Moorland", "isrc": "USUAN1200106", "db": -2.0, "outro": 12.0, "scene": "寒冬 · 巨人 · 亡灵 · 战争余波"},
	"master_of_the_feast": {"title": "Master of the Feast", "isrc": "USUAN1400019", "db": -5.0, "outro": 10.0, "scene": "丰收 · 宴会 · 凯旋"},
}

# 进入场景先点题，余曲无放回随机抽取。下一轮连首曲一起洗牌。
const PLAYLISTS := {
	"title": ["angevin"],
	"campaign": ["lord_of_the_land", "teller_of_the_tales", "angevin"],
	"elf": ["skye_cuillin", "teller_of_the_tales", "lord_of_the_land"],
	"giant": ["moorland", "skye_cuillin", "lord_of_the_land"],
	"undead": ["moorland", "angevin", "teller_of_the_tales"],
	"winter": ["moorland", "skye_cuillin", "teller_of_the_tales"],
	"chronicle": ["teller_of_the_tales", "lord_of_the_land", "angevin"],
	"sea": ["skye_cuillin", "moorland", "teller_of_the_tales"],
	"war": ["five_armies", "moorland", "angevin"],
	"coronation": ["angevin"],
	"feast": ["master_of_the_feast"],
	"aftermath": ["moorland"],
	"victory": ["master_of_the_feast", "angevin"],
	"defeat": ["moorland"],
}

var _rng := RandomNumberGenerator.new()
var _remaining: Array[String] = []
var _context := ""
var _paused := {}
var start_at := 0.0


## 返回经营、探索或阅读时接着播放，并保留本轮尚未抽到的曲目。只记进度，不持有录音。
func remember(track: String, position: float, rotate_at: float) -> void:
	if _context in ["campaign", "elf", "giant", "undead", "winter", "sea", "chronicle"] and position + 10.0 < rotate_at:
		_paused[_context] = {"track": track, "position": position, "remaining": _remaining.duplicate()}


func draw(context: String, previous: String) -> String:
	start_at = 0.0
	if context != _context:
		_context = context
		if _paused.has(context):
			var saved: Dictionary = _paused[context]
			_paused.erase(context)
			_remaining = saved.remaining
			start_at = saved.position
			return saved.track
		_remaining.assign(PLAYLISTS[context])
		return _remaining.pop_front()
	if _remaining.is_empty():
		_remaining.assign(PLAYLISTS[context])
	var index := _rng.randi_range(0, _remaining.size() - 1)
	if _remaining.size() > 1 and _remaining[index] == previous:
		index = (index + _rng.randi_range(1, _remaining.size() - 1)) % _remaining.size()
	return _remaining.pop_at(index)


static func context_for(state: Dictionary, faction_id: String, at_sea: bool, reading: bool) -> String:
	if state.get("ending") is Dictionary:
		return "victory" if state.ending.get("type") in ["world_hegemony_victory", "co_governance_victory"] else "defeat"
	if state.get("pendingEvent") is Dictionary:
		match state.pendingEvent.id:
			"evt_autumn_harvest", "evt_empire_legion_triumph":
				return "feast"
			"evt_king_recognition":
				return "coronation"
	if not WarEngine.enemies_of(state, faction_id).is_empty():
		return "war"
	if at_sea:
		return "sea"
	if reading:
		return "chronicle"
	if state.get("season") == "winter":
		return "winter"
	var country := state if faction_id == "player" else GameConstants.lookup(state.factions, faction_id)
	var race: String = country.get("race", "human")
	return race if race in ["elf", "giant", "undead"] else "campaign"


## 只在成功下令时检查新增战报和庆典，读档或重绘界面不会重播往事。
static func action_cue(before: Dictionary, after: Dictionary, action: Dictionary) -> String:
	if action.type == "ADVANCE_STAGE":
		return "coronation" if after.stage in ["king", "emperor"] else "feast"
	if action.type == "RESOLVE_EVENT":
		var choice := str(action.choiceId)
		if choice in ["harvest_festival", "host_feast", "toast_aleketr"] or choice.ends_with("_feast"):
			return "feast"
	var reports: Array = after.get("battleReports", [])
	for i in range(reports.size() - 1, before.get("battleReports", []).size() - 1, -1):
		var report: Dictionary = reports[i]
		if report.kind not in ["battle", "naval", "raid"] or not report.playerInvolved:
			continue
		if report.get("battery", false) or report.get("evaded", false):
			continue
		var won: bool = report.attacker.isPlayer == report.attackerWon
		return "war" if won else "aftermath"
	if not WarEngine.enemies_of(before, "player").is_empty() and WarEngine.enemies_of(after, "player").is_empty():
		return "aftermath"
	return ""
