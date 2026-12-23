class_name ObserverEngine
extends RefCounted

# 看海：没有玩家领地的观战局。state.observer 为 true 时，月结只推演各国，全图常亮，除 END_MONTH 外不接受指令。

const C = preload("constants.gd")
const W = preload("war.gd")
const TR = preload("territory.gd")
const Brain = preload("npc_brain.gd")

const HISTORY_MONTHS := 120
const TIER_LABELS := {"tribe": "部族", "lord": "领主国", "duchy": "公国", "kingdom": "王国", "empire": "帝国"}


static func active(s: Dictionary) -> bool:
	return s.get("observer") is bool and s.observer


# 开局后撤去玩家势力：两块起始地变回无主村庄，其余世界保持该种子的原貌
static func release_player(s: Dictionary) -> void:
	s["observer"] = true
	for h in s.hexes:
		h.explored = true
		if h.ownerId == "player":
			h.ownerId = null
			h.districtId = null
			if h.nodeType == "manor_seat":
				h.nodeType = "village"
				h.name = "无主旧庄"
	s.legions = s.legions.filter(func(l): return l.ownerId != "player")
	for key in ["districts", "roster", "tavernCandidates", "scouts"]:
		s[key] = []
	s.population.merge({"civilians": 0, "military": 0}, true)
	for f in s.factions:
		f.discovered = true


# 月结前记下各国存亡与爵位，月结后据此写要闻
static func snapshot(s: Dictionary) -> Dictionary:
	var out := {}
	for f in s.factions:
		out[f.id] = {"alive": bool(f.alive), "tier": str(f.tier)}
	return out


static func headlines(s: Dictionary, before: Dictionary, pact_news: Array, war_notes: Dictionary) -> Array:
	var fallen: Array = []
	var risen: Array = []
	for f in s.factions:
		var old: Dictionary = before.get(f.id, {})
		if old.is_empty():
			continue
		if old.alive and not f.alive:
			fallen.append("%s覆灭" % f.name)
		elif f.alive and old.tier != f.tier:
			risen.append("%s晋为%s" % [f.name, TIER_LABELS.get(f.tier, f.tier)])
	return fallen + war_notes.urgent + war_notes.news + risen + pact_news


static func record(s: Dictionary, news: Array) -> void:
	s.chronicles.push_front({"id": "month-" + str(s.turn), "turn": s.turn, "year": s.year, "month": s.month, "season": s.season,
		"source": "deterministic", "ledger": {"net": {}, "worldChanges": news}, "headline": str(news[0]) if not news.is_empty() else "诸国相安无事", "body": "；".join(news)})
	if s.chronicles.size() > HISTORY_MONTHS:
		s.chronicles.resize(HISTORY_MONTHS)


# 存续各国，疆域大者在前，同疆域比兵力
static func ranking(s: Dictionary) -> Array:
	var lands := TR.owned_counts(s)
	var rows: Array = []
	for f in s.factions:
		if bool(f.alive):
			rows.append({"id": str(f.id), "name": str(f.name), "color": str(f.color), "land": int(lands.get(f.id, 0)), "power": int(f.powerRating)})
	rows.sort_custom(func(a, b):
		if a.land != b.land: return a.land > b.land
		return a.power > b.power if a.power != b.power else a.id < b.id)
	return rows


# 一国的近况，供界面展示
static func country(s: Dictionary, fid: String) -> Dictionary:
	var f := C.lookup(s.factions, fid)
	if f.is_empty() or not bool(f.alive):
		return {}
	var wars: Array = []
	for w in W.wars(s):
		var side := W.side_of(s, w, fid)
		if side.is_empty():
			continue
		var foe := W.name_of(s, str(w.defenderId if side == "attacker" else w.attackerId))
		if str(w.phase) == "play":
			wars.append("与%s对峙，%d 个月后见分晓" % [foe, int(w.monthsLeft)])
		else:
			var score := W.score_for(s, w, fid)
			wars.append("与%s交战第 %d 月，%s" % [foe, int(w.months) + 1, "占优" if score > 0 else ("失利" if score < 0 else "僵持")])
	var allies: Array = W.pacts_of(s, f).map(func(id): return W.name_of(s, str(id)))
	return {"faction": f, "tier": str(TIER_LABELS.get(f.tier, "")), "land": TR.owned_land_count(s, fid), "intent": Brain.intent_text(s, f), "wars": wars, "allies": allies}
