extends RefCounted

const C = preload("res://scripts/engine/constants.gd")
const M = preload("res://scripts/engine/military.gd")

const ROLES := {
	"knight": "机动重骑，善于冲破弓弩阵地，怕枪阵。",
	"artillery": "炮管能破重甲，转移阵地缓慢，需提防骑兵突袭。",
	"golem": "魔导核心驱动的石像，依赖魔材补给，防御高但移动缓慢。",
	"arcane_airship": "空中炮台，补充损失需要钢材、机械零件和魔导核心。",
	"light_infantry": "低成本的常备兵，适合早期扩充兵力。能压制枪兵，但遇到重步兵或远程火力会吃亏。",
	"heavy_infantry": "正面作战的重步兵，擅长对付轻步兵和弓弩兵；防御较高，但会拖慢轻快编队。",
	"spearman": "反骑兵的防线兵种，适合对付骑兵、近卫；单独遇到轻步兵和弓弩兵时不占优。",
	"cavalry": "高机动的突击兵种，擅长冲击弓弩兵和魔法兵；面对枪兵或重装兵要谨慎。",
	"archer": "远程支援，适合打击轻步兵、枪兵，也能压制部分空军；被骑兵冲击时较脆弱。",
	"heavy_armor": "高防护的重装前排，擅长对付重步兵和骑兵，但机动低，容易被魔法兵或近卫克制。",
	"mage": "以高基础攻击提供魔法输出，能对付重装、重步兵和飞行单位；自身防御低。",
	"special": "高基础攻防的精锐，擅长对付重装兵或魔法兵；枪兵和弓弩兵仍能牵制它。",
	"griffin_rider": "高机动的空战单位，适合编入空军；具体克制对象随种族变化，以本页列表为准。",
	"steam_airship": "以高基础攻击和防御支援空战，能压制重装兵、重步兵和枪兵；机动低于多数飞行骑兵。",
}


static func describe(state: Dictionary, legion: Dictionary, unit_type: String) -> Dictionary:
	var race := str(state.get("race", "human"))
	var owner_id := str(legion.get("ownerId", "player"))
	if owner_id != "player":
		var faction := C.lookup(state.get("factions", []), owner_id)
		race = str(faction.get("race", "human"))
	var def := C.unit_def(unit_type, race)
	if def.is_empty():
		return {}
	return {
		"name": str(def.name),
		"role": str(ROLES.get(unit_type, "")),
		"count": maxi(0, int(legion.get("units", {}).get(unit_type, 0))),
		"attack": def.attack,
		"defense": def.defense,
		"speed": def.mobility,
		"domain": "空中" if M.is_air_unit(unit_type) else "陆地",
		"counters": _unit_names(def.get("counters", [])),
		"countered_by": _unit_names(def.get("counteredBy", [])),
		"combat_note": "这里是当前种族兵种的单兵基础值，不是该军团的战斗力。实际表现还取决于军团编成、指挥官、种族加成、战场地形、士气、组织度和敌方编制；克制不代表必胜。",
	}


static func _unit_names(ids: Array) -> Array[String]:
	var names: Array[String] = []
	# Enemy race is unknown for a reference card; use shared archetype names.
	for id: String in ids:
		var entry := C.unit_def(id)
		if not entry.is_empty():
			names.append(str(entry.name))
	return names
