class_name NavalAcademy
extends RefCounted

# 一名将领只在本国名册中登记一次。舰队持有将领编号，沉没或被俘解编后将领自动待命。
const C = preload("constants.gd")
const N = preload("navy.gd")
const TRAIN_COST := 45
const SPECIALTIES := {
	"gunnery":{"name":"炮术", "desc":"全队远射伤害提升 10% / 15% / 20%"},
	"boarding":{"name":"接舷", "desc":"全队接舷伤害提升 10% / 15% / 20%"},
	"guard":{"name":"护卫", "desc":"全队所受伤害降低 8% / 12% / 16%"},
}
const NAMES := {
	"human":["艾琳·金锚", "海因里希", "奥蕾莉亚", "卡斯帕", "莱昂·西岬", "索菲亚"],
	"elf":["伊露恩", "微澜", "霜弦", "洛萨林", "银叶", "羽潮"],
	"giant":["赫格·巨石", "裂礁者", "铸潮", "奥铎", "风暴之眼", "斯卡恩"],
	"undead":["沉钟", "残烛", "乌鸦夫人", "骨灯", "鸦影", "雾渡者"],
}


static func level(s: Dictionary, hex_id: String, owner_id := "player", tiles: Dictionary = {}) -> int:
	var h: Dictionary = C.lookup(s.hexes, hex_id) if tiles.is_empty() else tiles.get(hex_id, {})
	if h.get("ownerId") != owner_id or h.get("occupierId") != null: return 0
	var rank := 0
	if owner_id == "player":
		var d := C.lookup(s.districts, h.get("districtId"))
		rank = int(C.lookup(d.get("buildings", []), "naval_academy", "type").get("activeLevel", 0))
	else:
		rank = int(h.get("npcNavalAcademy", 0))
	return rank if rank > 0 and N.yard(s, hex_id, owner_id, tiles) > 0 else 0


static func capacity(s: Dictionary, owner_id := "player") -> int:
	var total := 0
	for h: Dictionary in s.hexes:
		if h.ownerId != owner_id: continue
		if owner_id == "player" and h.get("districtId") == null: continue
		if owner_id != "player" and not h.has("npcNavalAcademy"): continue
		total += level(s, h.id, owner_id)
	return total


static func roster(s: Dictionary, owner_id := "player") -> Array:
	return s.get("admirals", []).filter(func(officer): return officer.ownerId == owner_id)


static func fleet_of(s: Dictionary, admiral_id: String) -> Dictionary:
	if admiral_id.is_empty(): return {}
	for f: Dictionary in s.get("fleets", []):
		if f.get("admiralId") == admiral_id: return f
	return {}


static func current(s: Dictionary, f: Dictionary) -> Dictionary:
	if not f.has("admiralId"): return {}
	return C.lookup(s.get("admirals", []), f.admiralId)


static func rank_of(officer: Dictionary) -> int:
	return 3 if officer.xp >= 8 else (2 if officer.xp >= 3 else 1)


static func _percent(officer: Dictionary) -> int:
	return (rank_of(officer) + 1) * (4 if officer.specialty == "guard" else 5)


static func bonus(s: Dictionary, f: Dictionary, specialty: String) -> int:
	var officer := current(s, f)
	return _percent(officer) if officer.get("specialty") == specialty else 0


static func describe(officer: Dictionary) -> String:
	var rank := rank_of(officer)
	var progress := "满级" if rank == 3 else "经验 %d/%d" % [officer.xp, 3 if rank == 1 else 8]
	var effect := {"gunnery":"远射 +", "boarding":"接舷 +", "guard":"受伤 −"}
	return "%s · %d 级%s · %s%d%% · %s" % [officer.name, rank, SPECIALTIES[officer.specialty].name, effect[officer.specialty], _percent(officer), progress]


static func after_battle(s: Dictionary, f: Dictionary, won: bool) -> String:
	var officer := current(s, f)
	if officer.is_empty(): return ""
	var old := rank_of(officer)
	var gain := mini(8 - int(officer.xp), 2 if won else 1)
	officer.xp += gain
	var line := "%s的将领%s" % [f.name, officer.name]
	if gain > 0: line += "获得 %d 经验" % gain
	if rank_of(officer) > old: line += "，晋升 %d 级" % rank_of(officer)
	if f.ships.is_empty(): line += "，舰队覆没后归队待命"
	return line if gain > 0 or f.ships.is_empty() else ""


static func issue(s: Dictionary, a: Dictionary, owner_id := "player") -> String:
	if a.get("type") == "TRAIN_ADMIRAL":
		if not SPECIALTIES.has(a.get("specialty")): return "请选择将领专长"
		if level(s, str(a.get("hexId", "")), owner_id) == 0: return "请在己方实控的海军学院培养将领"
		if roster(s, owner_id).size() >= capacity(s, owner_id): return "培养名额已满，请升级或增建海军学院"
		if N._gold(s, owner_id) < TRAIN_COST: return "培养海军将领需要 %d 金" % TRAIN_COST
		return ""
	var f := C.lookup(s.get("fleets", []), a.get("fleetId"))
	if f.get("ownerId") != owner_id: return "请选择己方舰队"
	if not N.port(s, f.hexId, owner_id): return "须停靠己方港口才能任免海军将领"
	if a.get("type") == "RELIEVE_ADMIRAL":
		return "" if f.has("admiralId") else "本舰队尚未任命将领"
	if a.get("type") != "ASSIGN_ADMIRAL": return "未知海军将领指令"
	var officer := C.lookup(s.get("admirals", []), a.get("admiralId"))
	if officer.get("ownerId") != owner_id: return "请选择本国的海军将领"
	if f.has("admiralId"): return "请先卸任本舰队的将领"
	var other := fleet_of(s, officer.id)
	if not other.is_empty(): return "%s正在指挥%s，请先卸任" % [officer.name, other.name]
	return ""


# 同族海军可能在同一场战报中出现，按现有名册顺序避开重名，不额外消耗随机数。
static func _next_name(s: Dictionary, owner_id: String) -> String:
	var names: Array = NAMES.get(N._race(s, owner_id), NAMES.human)
	var used := {}
	for officer in s.get("admirals", []): used[officer.name] = true
	var index := 0
	var label: String = names[0]
	while used.has(label):
		index += 1
		label = names[index % names.size()]
		if index >= names.size(): label += "·" + str(index + 1)
	return label


static func act(s: Dictionary, a: Dictionary, owner_id := "player") -> Variant:
	var reason := issue(s, a, owner_id)
	if not reason.is_empty(): return {"error":reason}
	if a.type == "TRAIN_ADMIRAL":
		var number := roster(s, owner_id).size() + 1
		var label := _next_name(s, owner_id)
		var xp := level(s, a.hexId, owner_id) - 1
		var officer := {"id":"admiral-%s-%d" % [owner_id, number], "name":label, "ownerId":owner_id, "specialty":a.specialty, "xp":xp}
		N._spend(s, owner_id, {"gold":TRAIN_COST})
		s.get_or_add("admirals", []).append(officer)
		return "%s海军学院培养了%s将领%s，花费 %d 金" % [C.lookup(s.hexes, a.hexId).name, SPECIALTIES[a.specialty].name, label, TRAIN_COST]
	var f := C.lookup(s.fleets, a.fleetId)
	if a.type == "RELIEVE_ADMIRAL":
		var label: String = current(s, f).name
		f.erase("admiralId")
		return "%s卸任%s指挥，归队待命" % [label, f.name]
	f["admiralId"] = a.admiralId
	return "%s开始指挥%s" % [current(s, f).name, f.name]
