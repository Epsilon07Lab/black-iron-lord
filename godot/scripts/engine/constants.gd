class_name GameConstants
extends RefCounted

const STRATEGIC_RESOURCES: Array = ["coal", "horses", "steel", "parts", "mithril", "cores"]

const RESOURCE_KEYS: Array = [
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
	"relics"
] + STRATEGIC_RESOURCES

const UNIT_TYPES: Array = [
	"light_infantry",
	"heavy_infantry",
	"spearman",
	"volley_infantry",
	"jager",
	"trench_grenadier",
	"heavy_armor",
	"cavalry",
	"dragoon",
	"knight",
	"lancer",
	"archer",
	"mage",
	"field_gun",
	"horse_gun",
	"canister_gun",
	"artillery",
	"special",
	"griffin_rider",
	"golem",
	"steam_airship",
	"arcane_airship"
]

const AIR_UNIT_TYPES: Array = ["griffin_rider", "steam_airship", "arcane_airship"]
const AIR_SUPERIORITY_BONUS: float = 0.10
# 步炮协同：步兵扛伤亡、稳组织度，火炮须有掩护兵才能发挥全部战力
const FOOT_UNITS: Array = ["light_infantry", "heavy_infantry", "spearman", "volley_infantry", "jager", "trench_grenadier"]
const LINE_UNITS: Array = ["light_infantry", "volley_infantry", "jager", "trench_grenadier"]
const SCREEN_UNITS: Array = FOOT_UNITS + ["heavy_armor", "golem"]
const GUN_UNITS: Array = ["field_gun", "horse_gun", "canister_gun", "artillery"]
const HORSE_UNITS: Array = ["cavalry", "dragoon", "knight", "lancer"]
# 追击能力，以骠骑兵为 1；空骑另按自身系数计
# 兵种攻击系数取 RACE_MODIFIERS 的哪一项；魔法兵另乘 magic
const RACE_ATTACK_KEYS: Dictionary = {"archer":"archery", "special":"magic", "mage":"mage", "jager":"jager",
	"volley_infantry":"firearm", "dragoon":"firearm", "cavalry":"horse", "knight":"horse", "lancer":"horse",
	"field_gun":"gun", "horse_gun":"gun", "canister_gun":"gun", "artillery":"gun"}
const PURSUIT_WEIGHTS: Dictionary = {"cavalry":1.0, "dragoon":0.5, "knight":0.5, "lancer":1.0}
# 各族不能招募的兵种，以及因此用不上的建筑
const RACE_LACKING_UNITS: Dictionary = {
	"elf": ["knight", "canister_gun", "artillery"],
	"giant": ["cavalry", "dragoon", "knight", "lancer", "jager"],
	"undead": ["jager", "dragoon"]
}
const RACE_LACKING_BUILDINGS: Dictionary = {"giant": ["stud_farm", "stable", "academy"]}
# 招募界面的兵种大类，每类可设一个默认招募的兵种
const UNIT_CATEGORIES: Dictionary = {
	"infantry": ["light_infantry", "heavy_infantry", "spearman", "volley_infantry", "jager", "trench_grenadier", "heavy_armor"],
	"cavalry": HORSE_UNITS,
	"artillery": GUN_UNITS,
	"ranged": ["archer", "mage"],
	"elite": ["special", "griffin_rider", "golem", "steam_airship", "arcane_airship"]
}
# 装备维护（upkeepGoods，每人每月）：供应率每月最多变动一档，完全断供时战力最多降三成
const GEAR_LABELS: Dictionary = {"weapons":"武器", "metal":"金属", "horses":"军马", "steel":"钢材", "parts":"机械零件", "coal":"煤炭"}
const GEAR_STEP_PCT: int = 35
const GEAR_MAX_PENALTY: float = 0.3
# 换装：旧型号可改编成的新型号，补交两者招募花费的差价
const REEQUIP_PATHS: Dictionary = {
	"light_infantry": ["volley_infantry"],
	"heavy_infantry": ["volley_infantry"],
	"spearman": ["volley_infantry"],
	"volley_infantry": ["jager", "trench_grenadier"],
	"cavalry": ["dragoon", "lancer"],
	"field_gun": ["horse_gun", "canister_gun", "artillery"],
	"horse_gun": ["canister_gun", "artillery"],
	"canister_gun": ["artillery"]
}
const REEQUIP_ORG_COST: int = 30
const GUN_FULL_SCREEN_RATIO: float = 2.0
const GUN_UNSCREENED_MULT: float = 0.6
const LOSS_WEIGHT_LINE: float = 1.5
const LOSS_WEIGHT_SCREEN: float = 1.3
const LOSS_WEIGHT_GUN_SCREENED: float = 0.5
const BATTLE_ORG_LOSS_MIN: float = 10.0
const BATTLE_ORG_LOSS_MAX: float = 25.0
const BATTLE_ORG_FOOT_REDUCTION: float = 0.4
# 飞艇与破城重炮削弱工事，共用上限
const SIEGE_BREAK_UNITS: Array = ["steam_airship", "arcane_airship", "artillery"]
const AIRSHIP_SIEGE_BREAK_MAX: float = 0.35

const WORLD_SIZE_ORDER: Array = ["small", "medium", "large", "huge"]
const WORLD_SIZE_DEFS: Dictionary = {
	"small":  {"id": "small",  "name": "小型", "cols": 27, "rows": 27, "radius": 13, "tileCount": 547, "factions": 6,  "islands": 1, "desc": "547 格 · 最多 6 势力 · 紧凑快节奏"},
	"medium": {"id": "medium", "name": "中型", "cols": 37, "rows": 37, "radius": 18, "tileCount": 1027, "factions": 8,  "islands": 2, "desc": "1027 格 · 最多 8 势力 · 标准均衡格局"},
	"large":  {"id": "large",  "name": "大型", "cols": 47, "rows": 47, "radius": 23, "tileCount": 1657, "factions": 10, "islands": 2, "desc": "1657 格 · 最多 10 势力 · 完整双陆列强"},
	"huge":   {"id": "huge",   "name": "超大", "cols": 55, "rows": 55, "radius": 27, "tileCount": 2269, "factions": 12, "islands": 3, "desc": "2269 格 · 最多 12 势力 · 史诗广袤疆域"},
}

const STAGE_ORDER: Array = [
	"manor_lord",
	"regional_lord",
	"duke",
	"king",
	"emperor"
]

const _BASE_SEASON_EFFECTS: Dictionary = {
	"spring": {"name":"春","foodMult":1.15,"buildSpeedBonus":0,"tradeMult":1.0,"mobilityPenalty":0,"supplyCostMult":1.0,"summary":"耕种兴作，粮食增加15%"},
	"summer": {"name":"夏","foodMult":1.1,"buildSpeedBonus":0,"tradeMult":1.05,"mobilityPenalty":0,"supplyCostMult":1.0,"summary":"盛夏畅行，贸易增加5%"},
	"autumn": {"name":"秋","foodMult":1.35,"buildSpeedBonus":0,"tradeMult":1.15,"mobilityPenalty":0,"supplyCostMult":1.0,"summary":"秋收丰稔，粮食增加35%，贸易增加15%"},
	"winter": {"name":"冬","foodMult":0.65,"buildSpeedBonus":0,"tradeMult":1.0,"mobilityPenalty":1,"supplyCostMult":1.35,"summary":"严冬难战，机动减少1，补给增加35%"}
}

const EMPTY_RESOURCES: Dictionary = {
	"gold": 0,
	"food": 0,
	"wood": 0,
	"stone": 0,
	"ironOre": 0,
	"metal": 0,
	"manaCrystal": 0,
	"magicMaterials": 0,
	"herbs": 0,
	"tools": 0,
	"weapons": 0,
	"relics": 0,
	"coal": 0,
	"horses": 0,
	"steel": 0,
	"parts": 0,
	"mithril": 0,
	"cores": 0
}

const _BASE_STARTING_RESOURCES: Dictionary = {
	"gold": 260,
	"food": 180,
	"wood": 100,
	"stone": 80,
	"ironOre": 12,
	"metal": 32,
	"manaCrystal": 4,
	"magicMaterials": 8,
	"herbs": 20,
	"tools": 4,
	"weapons": 20,
	"relics": 0,
	"coal": 0,
	"horses": 0,
	"steel": 0,
	"parts": 0,
	"mithril": 0,
	"cores": 0
}

const _BASE_RESOURCE_MARKET_PRICES: Dictionary = {
	"gold": 1,
	"food": 2,
	"wood": 3,
	"stone": 3,
	"ironOre": 2,
	"metal": 5,
	"manaCrystal": 5,
	"magicMaterials": 10,
	"herbs": 4,
	"tools": 9,
	"weapons": 10,
	"relics": 0,
	"coal": 3,
	"horses": 12,
	"steel": 18,
	"parts": 35,
	"mithril": 80,
	"cores": 120
}

const TRADABLE_RESOURCES: Array = [
	"food",
	"wood",
	"stone",
	"ironOre",
	"metal",
	"manaCrystal",
	"magicMaterials",
	"herbs",
	"tools",
	"weapons"
]

const MARKET_MIN_INDEX: int = 40
const MARKET_MAX_INDEX: int = 200
# 物资商栈分级开放：0 = 须有「市场」，1~3 = 须「黑铁交易所」达到对应等级（一产原料先开放，二产成品逐级开放）
const MARKET_ACCESS_TIERS: Dictionary = {
	"food": 0,
	"wood": 0,
	"stone": 0,
	"herbs": 0,
	"ironOre": 0,
	"manaCrystal": 1,
	"metal": 1,
	"tools": 1,
	"weapons": 1,
	"magicMaterials": 3
}
# 购入魔材另须持证建筑；每月限购 = 持证建筑最高等级 × 每级额度
const MAGIC_BUY_BUILDINGS: Array = ["arcane_spire", "alchemy_lab"]
const MAGIC_BUY_QUOTA_PER_LEVEL: int = 5

const MARKET_IMPACT_PER_10: Dictionary = {
	"food": 4,
	"wood": 4,
	"stone": 4,
	"herbs": 5,
	"ironOre": 4,
	"manaCrystal": 8,
	"metal": 6,
	"tools": 7,
	"weapons": 7,
	"magicMaterials": 12
}

# firearm 火枪、gun 火炮、jager 猎兵、horse 骑兵、mage 魔法兵：只乘对应兵种的攻击（龙骑兵算火枪）
# footPursuit 步兵追击折算；horseCounter 骑兵对该族克制效果的倍率
const _BASE_RACE_MODIFIERS: Dictionary = {
	"human": {"trade":1.2,"forest":1.0,"mining":1.0,"attack":1.0,"defense":1.0,"archery":1.0,"magic":1.0,"food":1.0,"pay":1.0,"forcedMarchCost":25,"orgRecovery":30,"firearm":1.1,"gun":1.1,"jager":1.0,"horse":1.0,"mage":0.9,"footPursuit":0.0,"horseCounter":1.0},
	"elf": {"trade":1.0,"forest":1.3,"mining":0.9,"attack":1.0,"defense":0.92,"archery":1.3,"magic":1.25,"food":1.0,"pay":1.0,"forcedMarchCost":30,"orgRecovery":25,"firearm":0.85,"gun":0.85,"jager":1.15,"horse":1.0,"mage":1.0,"footPursuit":0.0,"horseCounter":1.0},
	"giant": {"trade":0.9,"forest":1.0,"mining":1.4,"attack":1.45,"defense":1.45,"archery":0.9,"magic":0.85,"food":1.4,"pay":1.0,"forcedMarchCost":45,"orgRecovery":20,"firearm":1.0,"gun":1.0,"jager":1.0,"horse":1.0,"mage":1.0,"footPursuit":0.4,"horseCounter":0.5},
	"undead": {"trade":0.85,"forest":1.0,"mining":1.0,"attack":0.9,"defense":0.9,"archery":0.95,"magic":1.1,"food":0.0,"pay":0.6,"forcedMarchCost":20,"orgRecovery":18,"firearm":1.0,"gun":1.0,"jager":1.0,"horse":1.15,"mage":1.0,"footPursuit":0.0,"horseCounter":1.0}
}

const RACE_TERRAIN_MODIFIERS: Dictionary = {
	"human": {"farmland": 1.05, "urban": 1.10},
	"elf": {"forest": 1.20, "plains": 0.90, "urban": 0.90},
	"giant": {"mountain": 1.15, "hills": 1.15, "tundra": 1.15, "basin": 1.10, "swamp": 0.85},
	"undead": {"swamp": 1.15, "desert": 0.90}
}

const TERRAIN_MOVE_COSTS: Dictionary = {
	"ocean": 1,
	"plains": 1,
	"farmland": 1,
	"urban": 1,
	"forest": 2,
	"hills": 2,
	"basin": 2,
	"swamp": 2,
	"desert": 2,
	"tundra": 2,
	"mountain": 3,
}

const TERRAIN_ECON_BONUSES: Dictionary = {
	"farmland": {"foodMult": 1.15, "popGrowthBonus": 2},
	"basin": {"foodMult": 1.08, "popGrowthBonus": 1},
	"urban": {"goldBonus": 8, "popCapBonus": 40},
}

const FORCED_MARCH_BONUS_MOVES: int = 2
const FORCED_MARCH_DEFAULT_ORG_COST: int = 35
const FORCED_MARCH_MIN_ORG: int = 20
const FORCED_MARCH_AMBUSH_PENALTY: float = 0.30
const FORCED_MARCH_DEFENSE_PENALTY: float = 0.20

# 部队补给区维护倍率（仅作用于金币与粮食，魔材维持 1.0）
const UPKEEP_SUPPLY_DOMESTIC_MULT: float = 0.80
const UPKEEP_SUPPLY_FRONTIER_MULT: float = 1.00
const UPKEEP_SUPPLY_FOREIGN_MULT: float = 1.40

# 国内官道与内线机动
const ROAD_BUILD_COST: Dictionary = {"gold": 20, "stone": 12, "wood": 6}
const ROAD_CONTROL_BONUS: int = 12
const DOMESTIC_MOVE_BONUS: int = 1
const ROAD_MOVE_BONUS: int = 2

const AMPHIBIOUS_ATTACK_PENALTY: float = 0.10
const JOINT_ATTACK_MAX_LEGIONS: int = 3
const JOINT_FLANK_BONUS_PER_DIR: float = 0.10
const JOINT_FLANK_BONUS_MAX: float = 0.20

const HOUSING_LEVELS: Array = [
	{"cap":0,"growth":0},
	{"cap":40,"growth":5},
	{"cap":75,"growth":9},
	{"cap":120,"growth":14}
]

const _BASE_BUILDING_DEFS: Dictionary = {
	"farm": {"type":"farm","category":"economy","name":"农场","cost":{"gold":20,"wood":10,"stone":4},"produces":{"food":40},"shortEffect":"受季节影响产粮","upgradeMult2":1.5,"upgradeMult3":2,"months":1,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord"},
	"lumber_camp": {"type":"lumber_camp","category":"economy","name":"伐木场","cost":{"gold":20,"wood":6},"produces":{"wood":18,"herbs":2},"shortEffect":"采木与草药","upgradeMult2":1.5,"upgradeMult3":2,"months":1,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord"},
	"quarry": {"type":"quarry","category":"economy","name":"采石场","cost":{"gold":24,"wood":12},"produces":{"stone":16},"shortEffect":"开采石料","upgradeMult2":1.5,"upgradeMult3":2,"months":1,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord"},
	"iron_mine": {"type":"iron_mine","category":"economy","name":"矿场","cost":{"gold":35,"wood":14,"stone":10},"produces":{"ironOre":10,"stone":3},"shortEffect":"开采铁矿石","upgradeMult2":1.5,"upgradeMult3":2,"months":1,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord"},
	"smelter": {"type":"smelter","category":"industry","name":"冶炼厂","cost":{"gold":38,"wood":10,"stone":18},"produces":{"metal":5},"shortEffect":"铁矿石与木炭冶炼金属","upgradeMult2":1.5,"upgradeMult3":2,"months":1,"upkeepGold":3,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","consumes":{"ironOre":10,"wood":5}},
	"forge": {"type":"forge","category":"industry","name":"锻造厂","cost":{"gold":40,"wood":12,"stone":16,"metal":6},"produces":{"weapons":6},"shortEffect":"金属锻造武器","upgradeMult2":1.5,"upgradeMult3":2,"months":1,"upkeepGold":4,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","consumes":{"metal":5}},
	"workshop": {"type":"workshop","category":"industry","name":"工坊","cost":{"gold":32,"wood":14,"stone":6,"metal":4},"produces":{"tools":5},"shortEffect":"木材与金属制工具","upgradeMult2":1.5,"upgradeMult3":2,"months":1,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","consumes":{"wood":5,"metal":3}},
	"alchemy_lab": {"type":"alchemy_lab","category":"industry","name":"炼金室","cost":{"gold":50,"wood":10,"stone":10,"magicMaterials":4,"herbs":6},"produces":{"gold":28},"shortEffect":"炼药获金，恢复士气、增强魔能","upgradeMult2":1.5,"upgradeMult3":2,"months":1,"upkeepGold":4,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiredTech":"alchemy","consumes":{"herbs":4,"magicMaterials":2}},
	"mana_refinery": {"type":"mana_refinery","category":"industry","name":"魔能精炼坊","cost":{"gold":60,"wood":10,"stone":16,"manaCrystal":6},"produces":{"magicMaterials":3},"shortEffect":"魔晶原石与草药精炼魔材","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":4,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","consumes":{"manaCrystal":6,"herbs":3}},
	"coal_mine": {"type":"coal_mine","category":"economy","name":"煤矿","cost":{"gold":45,"wood":14,"stone":20},"produces":{"coal":12},"shortEffect":"仅煤层可建，供应高炉与动力站","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiredTech":"coal_mining","uniquePerDistrict":true,"deposit":"coal"},
	"stud_farm": {"type":"stud_farm","category":"economy","name":"牧马场","cost":{"gold":45,"wood":24,"food":40},"produces":{"horses":4},"shortEffect":"仅牧草地可建，培育军马","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiredTech":"horse_breeding","uniquePerDistrict":true,"deposit":"horses"},
	"trade_center": {"type":"trade_center","category":"civic","name":"贸易中心","cost":{"gold":110,"wood":30,"stone":28,"metal":8},"produces":{},"shortEffect":"开辟跨国商路，扩展贸易运力","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":4,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiredTech":"trade_contracts","uniquePerDistrict":true,"requiredBuilding":"market"},
	"academy": {"type":"academy","category":"military","name":"军事学院","cost":{"gold":140,"wood":24,"stone":35,"metal":12},"produces":{},"shortEffect":"训练枪骑兵","upgradeMult2":1.5,"upgradeMult3":2,"months":3,"upkeepGold":5,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiredTech":"general_staff","uniquePerDistrict":true,"requiredBuilding":"barracks"},
	"steelworks": {"type":"steelworks","category":"industry","name":"高炉钢厂","cost":{"gold":90,"wood":25,"stone":30,"metal":10},"produces":{"steel":5},"shortEffect":"煤炭与铁矿石炼钢","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":5,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiredTech":"blast_furnace","uniquePerDistrict":true,"consumes":{"ironOre":10,"coal":6}},
	"machine_works": {"type":"machine_works","category":"industry","name":"机械工厂","cost":{"gold":120,"wood":20,"stone":30,"steel":8},"produces":{"parts":3},"shortEffect":"制造机械零件，解锁重炮","upgradeMult2":1.5,"upgradeMult3":2,"months":3,"upkeepGold":6,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiredTech":"mechanics","uniquePerDistrict":true,"consumes":{"steel":3,"metal":3}},
	"steam_plant": {"type":"steam_plant","category":"industry","name":"蒸汽动力站","cost":{"gold":135,"steel":12,"stone":30,"parts":6},"produces":{},"shortEffect":"本区农场、伐木、采石、采铁增产，断煤保留原产能","upgradeMult2":1.5,"upgradeMult3":2,"months":3,"upkeepGold":6,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiredTech":"steam_power","uniquePerDistrict":true,"consumes":{"coal":5}},
	"mithril_foundry": {"type":"mithril_foundry","category":"industry","name":"魔金冶炼厂","cost":{"gold":120,"stone":24,"metal":16,"magicMaterials":6},"produces":{"mithril":2},"shortEffect":"仅魔金矿脉可建，提炼魔金","upgradeMult2":1.5,"upgradeMult3":2,"months":3,"upkeepGold":6,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiredTech":"mithril_smelting","uniquePerDistrict":true,"deposit":"mithril","consumes":{"metal":4,"magicMaterials":3}},
	"rune_works": {"type":"rune_works","category":"industry","name":"符文工坊","cost":{"gold":120,"stone":24,"metal":12,"magicMaterials":10},"produces":{"cores":2},"shortEffect":"刻印魔导核心，组装魔像和魔导飞艇","upgradeMult2":1.5,"upgradeMult3":2,"months":3,"upkeepGold":5,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiredTech":"rune_carving","uniquePerDistrict":true,"consumes":{"mithril":2,"magicMaterials":3}},
	"harvest_circle": {"type":"harvest_circle","category":"industry","name":"丰饶法阵","cost":{"gold":65,"stone":20,"magicMaterials":6},"produces":{"food":55},"shortEffect":"消耗魔材催熟粮食","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":3,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiredTech":"alchemy","uniquePerDistrict":true,"consumes":{"magicMaterials":2}},
	"housing": {"type":"housing","category":"civic","name":"民居","cost":{"gold":16,"wood":10,"stone":6},"produces":{},"shortEffect":"每月增员5/9/14，扩容40/75/120","upgradeMult2":1.5,"upgradeMult3":2,"months":1,"upkeepGold":1,"popCapBonus":40,"popGrowthPerMonth":5,"defenseBonus":0,"requiredStage":"manor_lord"},
	"tavern": {"type":"tavern","category":"civic","name":"酒馆","cost":{"gold":28,"wood":14,"stone":6},"produces":{"gold":10},"shortEffect":"延揽人才","upgradeMult2":1.5,"upgradeMult3":2,"months":1,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","uniquePerDistrict":true},
	"market": {"type":"market","category":"civic","name":"市场","cost":{"gold":35,"wood":12,"stone":10},"produces":{"gold":16},"shortEffect":"每级征收16金商业税，开放基础物资交易","upgradeMult2":1.5,"upgradeMult3":2,"months":1,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord"},
	"stock_exchange": {"type":"stock_exchange","category":"civic","name":"黑铁交易所","cost":{"gold":90,"wood":24,"stone":24,"metal":8},"produces":{"gold":12},"shortEffect":"解锁股市交易，升级降印花税并增印花收益","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":4,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiredTech":"securities","requiredBuilding":"market","uniquePerDistrict":true},
	"institute": {"type":"institute","category":"civic","name":"研究院","cost":{"gold":100,"wood":20,"stone":30,"tools":2},"produces":{},"shortEffect":"首都限建一座。提高研究速度，每升一级开放一层科技","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":5,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiredTech":"academia","uniquePerDistrict":true},
	"trade_port": {"type":"trade_port","category":"civic","name":"贸易港","cost":{"gold":45,"wood":26,"stone":16},"produces":{"gold":38},"shortEffect":"沿海开港，增加海贸收入，可停靠军舰、登船和租用民船","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":3,"popCapBonus":20,"popGrowthPerMonth":0,"defenseBonus":12,"requiredStage":"manor_lord","requiresCoastal":true,"uniquePerDistrict":true},
	"shipyard": {"type":"shipyard","category":"military","name":"造船厂","cost":{"gold":60,"wood":35,"stone":15},"produces":{},"shortEffect":"本港建造、修理军舰。二级解锁弩炮战舰，三级解锁重型战舰","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":0,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiresCoastal":true,"uniquePerDistrict":true},
	"naval_academy": {"type":"naval_academy","category":"military","name":"海军学院","cost":{"gold":80,"wood":24,"stone":18},"produces":{},"shortEffect":"需本港船厂。每级可培养一位将领，解锁火攻船、大型运输舰和本族战舰","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiresCoastal":true,"uniquePerDistrict":true},
	"coastal_battery": {"type":"coastal_battery","category":"military","name":"海岸炮台","cost":{"gold":60,"wood":18,"stone":30,"metal":8},"produces":{},"shortEffect":"每月炮击一艘相邻海格的敌船，按等级造成 14、22、30 点耐久损伤","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiresCoastal":true,"uniquePerDistrict":true},
	"lighthouse": {"type":"lighthouse","category":"civic","name":"灯塔","cost":{"gold":35,"wood":16,"stone":18},"produces":{},"shortEffect":"照亮周围 3、4、5 格海域。灯光范围内的己方舰队免受浓雾减速","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":1,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiresCoastal":true,"uniquePerDistrict":true},
	"barracks": {"type":"barracks","category":"military","name":"兵营","cost":{"gold":30,"wood":16,"stone":8},"produces":{},"shortEffect":"训练步兵、枪兵与重装兵","upgradeMult2":1.5,"upgradeMult3":2,"months":1,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":8,"requiredStage":"manor_lord","uniquePerDistrict":true},
	"archery_range": {"type":"archery_range","category":"military","name":"靶场","cost":{"gold":26,"wood":18,"stone":6},"produces":{},"shortEffect":"训练弓弩兵","upgradeMult2":1.5,"upgradeMult3":2,"months":1,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","uniquePerDistrict":true},
	"stable": {"type":"stable","category":"military","name":"马厩","cost":{"gold":36,"wood":18,"stone":6},"produces":{},"shortEffect":"训练骠骑兵、龙骑兵和胸甲骑兵","upgradeMult2":1.5,"upgradeMult3":2,"months":1,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","uniquePerDistrict":true},
	"city_wall": {"type":"city_wall","category":"military","name":"城墙","cost":{"gold":50,"wood":12,"stone":35},"produces":{},"shortEffect":"加强防御和治安","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":85,"requiredStage":"manor_lord","uniquePerDistrict":true},
	"arcane_spire": {"type":"arcane_spire","category":"military","name":"法师塔","cost":{"gold":80,"stone":28,"magicMaterials":10},"produces":{},"shortEffect":"训练魔法兵与种族特兵","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":25,"requiredStage":"manor_lord","requiredTech":"arcane_studies","uniquePerDistrict":true},
	"griffin_aerie": {"type":"griffin_aerie","category":"military","name":"魔兽苑","cost":{"gold":120,"wood":20,"stone":30,"magicMaterials":12},"produces":{},"shortEffect":"研究魔能驯化，解锁狮鹫骑兵等魔法生物","upgradeMult2":1.5,"upgradeMult3":2,"months":3,"upkeepGold":5,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"manor_lord","requiredTech":"beast_taming","requiredBuilding":"arcane_spire","uniquePerDistrict":true},
	"manor_hall": {"type":"manor_hall","category":"politics","name":"领主府邸","cost":{"gold":65,"wood":30,"stone":24},"produces":{"gold":25},"shortEffect":"征税、招募征召民兵","upgradeMult2":1.5,"upgradeMult3":2,"months":1,"upkeepGold":2,"popCapBonus":100,"popGrowthPerMonth":0,"defenseBonus":25,"requiredStage":"manor_lord","uniquePerDistrict":true},
	"council_hall": {"type":"council_hall","category":"politics","name":"议事厅","cost":{"gold":100,"wood":35,"stone":35},"produces":{"gold":22},"shortEffect":"建立公国行政体系","upgradeMult2":1.5,"upgradeMult3":2,"months":2,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"regional_lord","uniquePerDistrict":true},
	"royal_palace": {"type":"royal_palace","category":"politics","name":"王宫","cost":{"gold":200,"wood":50,"stone":70,"metal":20},"produces":{"gold":50},"shortEffect":"确立王都","upgradeMult2":1.5,"upgradeMult3":2,"months":3,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"duke","requiredBuilding":"council_hall","uniquePerDistrict":true},
	"imperial_senate": {"type":"imperial_senate","category":"politics","name":"帝国枢密院","cost":{"gold":300,"wood":60,"stone":80,"metal":30},"produces":{"gold":60},"shortEffect":"减免辽阔疆域的行政开支","upgradeMult2":1.5,"upgradeMult3":2,"months":3,"upkeepGold":2,"popCapBonus":0,"popGrowthPerMonth":0,"defenseBonus":0,"requiredStage":"emperor","requiresEmpire":true,"uniquePerDistrict":true}
}

const _BASE_NODE_YIELDS: Dictionary = {
	"none": {"name":"荒野","yields":{},"baseGarrison":0,"canExpandDistrict":false},
	"manor_seat": {"name":"庄园","yields":{"gold":14,"wood":6,"stone":5},"baseGarrison":0,"canExpandDistrict":true},
	"village": {"name":"村庄","yields":{"food":24,"gold":6},"baseGarrison":12,"canExpandDistrict":true},
	"farmland": {"name":"良田","yields":{"food":48},"baseGarrison":0,"canExpandDistrict":true},
	"forest_grove": {"name":"密林","yields":{"wood":24,"herbs":6},"baseGarrison":0,"canExpandDistrict":true},
	"iron_mine": {"name":"铁矿场","yields":{"ironOre":16,"stone":6},"baseGarrison":25,"canExpandDistrict":true},
	"stone_quarry": {"name":"采石场","yields":{"stone":24},"baseGarrison":0,"canExpandDistrict":true},
	"gold_mine": {"name":"金矿场","yields":{"gold":42},"baseGarrison":40,"canExpandDistrict":true},
	"silver_mine": {"name":"银矿场","yields":{"gold":18,"ironOre":5},"baseGarrison":18,"canExpandDistrict":true},
	"mana_crystal": {"name":"魔晶矿","yields":{"manaCrystal":10},"baseGarrison":32,"canExpandDistrict":true},
	"spice_estate": {"name":"香料庄园","yields":{"gold":40},"baseGarrison":15,"canExpandDistrict":true},
	"ancient_ruin": {"name":"古代遗迹","yields":{},"baseGarrison":30,"canExpandDistrict":true},
	"fortress": {"name":"军事要塞","yields":{},"baseGarrison":110,"canExpandDistrict":true},
	"port": {"name":"港口","yields":{"gold":50},"baseGarrison":40,"canExpandDistrict":true},
	"city": {"name":"王都","yields":{"gold":50,"food":22},"baseGarrison":80,"canExpandDistrict":true}
}

const _BASE_UNIT_DEFS: Dictionary = {
	"light_infantry": {"type":"light_infantry","name":"征召民兵","attack":3,"defense":3,"mobility":3,"upkeepGold":0.2,"upkeepFood":0.2,"upkeepMagic":0,"upkeepGoods":{},"recruitCost":{"gold":2,"food":1},"counters":["spearman"],"counteredBy":["heavy_infantry","volley_infantry","knight","archer","canister_gun","griffin_rider"],"requiredBuilding":"manor_hall","requiredStage":"manor_lord"},
	"heavy_infantry": {"type":"heavy_infantry","name":"重步兵","attack":5,"defense":6,"mobility":2,"upkeepGold":0.35,"upkeepFood":0.25,"upkeepMagic":0,"upkeepGoods":{"weapons":0.01},"recruitCost":{"gold":4,"weapons":1},"counters":["light_infantry","archer"],"counteredBy":["volley_infantry","heavy_armor","mage","field_gun","horse_gun","canister_gun","golem","steam_airship"],"requiredBuilding":"barracks","requiredStage":"manor_lord"},
	"spearman": {"type":"spearman","name":"枪兵","attack":3,"defense":5,"mobility":2,"upkeepGold":0.25,"upkeepFood":0.2,"upkeepMagic":0,"upkeepGoods":{},"recruitCost":{"gold":3,"wood":1},"counters":["cavalry","special","knight","lancer"],"counteredBy":["light_infantry","volley_infantry","archer","horse_gun","canister_gun","artillery","steam_airship","arcane_airship"],"requiredBuilding":"barracks","requiredStage":"manor_lord"},
	"volley_infantry": {"type":"volley_infantry","name":"排枪步兵","attack":7,"defense":6,"mobility":2,"upkeepGold":0.45,"upkeepFood":0.25,"upkeepMagic":0,"upkeepGoods":{"weapons":0.02},"recruitCost":{"gold":6,"weapons":1},"counters":["light_infantry","heavy_infantry","spearman"],"counteredBy":["field_gun","canister_gun"],"requiredBuilding":"barracks","requiredStage":"manor_lord","requiredTech":"volley_fire"},
	"jager": {"type":"jager","name":"猎兵","attack":8,"defense":5,"mobility":3,"upkeepGold":0.5,"upkeepFood":0.25,"upkeepMagic":0,"upkeepGoods":{"weapons":0.02},"recruitCost":{"gold":8,"weapons":1},"counters":["archer","field_gun","horse_gun","canister_gun","artillery"],"counteredBy":["knight","lancer","canister_gun"],"requiredBuilding":"barracks","requiredStage":"manor_lord","requiredTech":"jager_tactics"},
	"trench_grenadier": {"type":"trench_grenadier","name":"堑壕掷弹兵","attack":8,"defense":11,"mobility":2,"upkeepGold":0.75,"upkeepFood":0.35,"upkeepMagic":0,"upkeepGoods":{"weapons":0.04,"steel":0.01},"recruitCost":{"gold":11,"weapons":2,"steel":1},"counters":["cavalry","dragoon","knight","lancer"],"counteredBy":["mage","artillery"],"requiredBuilding":"barracks","requiredStage":"manor_lord","requiredTech":"entrenchment"},
	"heavy_armor": {"type":"heavy_armor","name":"重装兵","attack":8,"defense":9,"mobility":1,"upkeepGold":0.75,"upkeepFood":0.45,"upkeepMagic":0,"upkeepGoods":{"weapons":0.02,"metal":0.02},"recruitCost":{"gold":8,"metal":2,"weapons":2},"counters":["heavy_infantry","cavalry","dragoon","knight"],"counteredBy":["mage","artillery","special","steam_airship","arcane_airship"],"requiredBuilding":"barracks","requiredStage":"manor_lord","requiredTech":"blast_furnace"},
	"cavalry": {"type":"cavalry","name":"骠骑兵","attack":6,"defense":4,"mobility":4,"upkeepGold":0.5,"upkeepFood":0.4,"upkeepMagic":0,"upkeepGoods":{"horses":0.01},"recruitCost":{"gold":5,"horses":1},"counters":["archer","mage","field_gun","horse_gun","canister_gun","artillery"],"counteredBy":["spearman","trench_grenadier","heavy_armor","dragoon","lancer","griffin_rider"],"requiredBuilding":"stable","requiredStage":"manor_lord","requiredTech":"standing_army"},
	"dragoon": {"type":"dragoon","name":"龙骑兵","attack":8,"defense":6,"mobility":3,"upkeepGold":0.65,"upkeepFood":0.45,"upkeepMagic":0,"upkeepGoods":{"weapons":0.01,"horses":0.01},"recruitCost":{"gold":8,"weapons":1,"horses":1},"counters":["cavalry","archer"],"counteredBy":["trench_grenadier","heavy_armor","lancer"],"requiredBuilding":"stable","requiredStage":"manor_lord","requiredTech":"volley_fire"},
	"knight": {"type":"knight","name":"胸甲骑兵","attack":10,"defense":9,"mobility":3,"upkeepGold":1.0,"upkeepFood":0.6,"upkeepMagic":0,"upkeepGoods":{"weapons":0.02,"horses":0.01},"recruitCost":{"gold":12,"horses":1,"weapons":2,"metal":2},"counters":["archer","light_infantry","jager"],"counteredBy":["spearman","trench_grenadier","heavy_armor","lancer","golem"],"requiredBuilding":"stable","requiredStage":"manor_lord","requiredTech":"volley_fire"},
	"lancer": {"type":"lancer","name":"枪骑兵","attack":11,"defense":6,"mobility":4,"upkeepGold":0.85,"upkeepFood":0.5,"upkeepMagic":0,"upkeepGoods":{"weapons":0.02,"horses":0.01},"recruitCost":{"gold":11,"weapons":1,"horses":1},"counters":["cavalry","dragoon","knight","jager"],"counteredBy":["spearman","trench_grenadier","archer"],"requiredBuilding":"academy","requiredStage":"manor_lord","requiredTech":"general_staff"},
	"archer": {"type":"archer","name":"弓弩兵","attack":5,"defense":2,"mobility":3,"upkeepGold":0.25,"upkeepFood":0.2,"upkeepMagic":0,"upkeepGoods":{},"recruitCost":{"gold":3,"wood":1},"counters":["light_infantry","spearman","special","lancer","griffin_rider","steam_airship"],"counteredBy":["heavy_infantry","jager","cavalry","dragoon","knight"],"requiredBuilding":"archery_range","requiredStage":"manor_lord"},
	"mage": {"type":"mage","name":"魔法兵","attack":10,"defense":2,"mobility":2,"upkeepGold":0.6,"upkeepFood":0.2,"upkeepMagic":0.15,"upkeepGoods":{},"recruitCost":{"gold":8,"magicMaterials":2},"counters":["heavy_armor","heavy_infantry","trench_grenadier","griffin_rider","steam_airship","golem","arcane_airship"],"counteredBy":["cavalry","special"],"requiredBuilding":"arcane_spire","requiredStage":"manor_lord","requiredTech":"arcane_studies"},
	"field_gun": {"type":"field_gun","name":"野战炮","attack":9,"defense":3,"mobility":2,"upkeepGold":0.8,"upkeepFood":0.25,"upkeepMagic":0,"upkeepGoods":{"metal":0.04},"recruitCost":{"gold":9,"metal":3},"counters":["heavy_infantry","volley_infantry"],"counteredBy":["jager","cavalry","griffin_rider","arcane_airship"],"requiredBuilding":"forge","requiredStage":"manor_lord","requiredTech":"cannon_casting"},
	"horse_gun": {"type":"horse_gun","name":"驮载骑炮","attack":11,"defense":3,"mobility":3,"upkeepGold":1.0,"upkeepFood":0.35,"upkeepMagic":0,"upkeepGoods":{"metal":0.04,"horses":0.01},"recruitCost":{"gold":13,"metal":3,"horses":1},"counters":["heavy_infantry","spearman"],"counteredBy":["jager","cavalry","griffin_rider","arcane_airship"],"requiredBuilding":"forge","requiredStage":"manor_lord","requiredTech":"light_carriage"},
	"canister_gun": {"type":"canister_gun","name":"霰雨炮","attack":14,"defense":4,"mobility":2,"upkeepGold":1.2,"upkeepFood":0.35,"upkeepMagic":0,"upkeepGoods":{"steel":0.04},"recruitCost":{"gold":15,"steel":3},"counters":["light_infantry","heavy_infantry","spearman","volley_infantry","jager"],"counteredBy":["jager","cavalry","griffin_rider","arcane_airship"],"requiredBuilding":"steelworks","requiredStage":"manor_lord","requiredTech":"canister_shot"},
	"artillery": {"type":"artillery","name":"破城重炮","attack":16,"defense":5,"mobility":1,"upkeepGold":1.4,"upkeepFood":0.4,"upkeepMagic":0,"upkeepGoods":{"steel":0.06,"parts":0.02},"recruitCost":{"gold":16,"steel":3,"parts":1},"counters":["heavy_armor","spearman","golem","trench_grenadier"],"counteredBy":["jager","cavalry","griffin_rider","arcane_airship"],"requiredBuilding":"machine_works","requiredStage":"manor_lord","requiredTech":"siege_shell"},
	"special": {"type":"special","name":"种族近卫","attack":11,"defense":8,"mobility":3,"upkeepGold":0.85,"upkeepFood":0.3,"upkeepMagic":0.2,"upkeepGoods":{"weapons":0.02},"recruitCost":{"gold":12,"magicMaterials":2,"weapons":2},"counters":["heavy_armor","mage"],"counteredBy":["spearman","archer"],"requiredBuilding":"arcane_spire","requiredStage":"manor_lord","requiredTech":"general_staff"},
	"griffin_rider": {"type":"griffin_rider","name":"狮鹫骑兵","domain":"air","attack":8,"defense":5,"mobility":4,"upkeepGold":1.0,"upkeepFood":0.35,"upkeepMagic":0.25,"upkeepGoods":{},"recruitCost":{"gold":18,"food":2,"magicMaterials":3},"counters":["steam_airship","cavalry","light_infantry","field_gun","horse_gun","canister_gun","artillery","arcane_airship"],"counteredBy":["archer","mage"],"requiredBuilding":"griffin_aerie","requiredStage":"manor_lord","requiredTech":"beast_taming"},
	"golem": {"type":"golem","name":"符文魔像","attack":11,"defense":14,"mobility":1,"upkeepGold":1.2,"upkeepFood":0,"upkeepMagic":0.5,"upkeepGoods":{},"recruitCost":{"gold":18,"stone":6,"cores":1},"counters":["knight","heavy_infantry"],"counteredBy":["mage","artillery"],"requiredBuilding":"rune_works","requiredStage":"manor_lord","requiredTech":"rune_carving"},
	"steam_airship": {"type":"steam_airship","name":"黑铁蒸汽飞艇","domain":"air","attack":13,"defense":7,"mobility":2,"upkeepGold":1.1,"upkeepFood":0.2,"upkeepMagic":0.1,"upkeepGoods":{"coal":0.1,"parts":0.01},"recruitCost":{"gold":14,"metal":3,"weapons":2,"tools":1},"counters":["heavy_armor","heavy_infantry","spearman"],"counteredBy":["archer","mage","griffin_rider"],"requiredBuilding":"workshop","requiredStage":"manor_lord","requiredTech":"mechanics"},
	"arcane_airship": {"type":"arcane_airship","name":"魔导飞艇","domain":"air","attack":17,"defense":10,"mobility":3,"upkeepGold":1.8,"upkeepFood":0.2,"upkeepMagic":0.4,"upkeepGoods":{"steel":0.02,"parts":0.02},"recruitCost":{"gold":22,"steel":2,"parts":1,"cores":1},"counters":["heavy_armor","spearman","field_gun","horse_gun","canister_gun","artillery"],"counteredBy":["mage","griffin_rider"],"requiredBuilding":"rune_works","requiredStage":"manor_lord","requiredTech":"arcane_aviation"}
}

# 种族兵种变体：按所属势力的种族覆盖同一兵种键的名称等字段（不新增存档键）。通用兵种四族数值相同，只换名称；
# 强弱差异写在 RACE_MODIFIERS。
# 狮鹫槽位即四族专属空军；archeryScaled 为真时攻击吃种族弓术倍率。各族惧怕弓弩兵与魔法兵不变。
const _BASE_RACE_UNIT_VARIANTS: Dictionary = {
	"human": {
		"heavy_infantry": {"name":"披甲剑士"},
		"spearman": {"name":"长枪卫兵"},
		"archer": {"name":"边境弩手"},
		"mage": {"name":"战争术士"},
		"special": {"name":"黑铁线列步枪团"},
		"griffin_rider": {"name":"狮鹫骑兵","attack":8,"defense":6,"upkeepGold":1.0,"upkeepFood":0.35,"upkeepMagic":0.25,"recruitCost":{"gold":18,"food":2,"magicMaterials":3},"counters":["griffin_rider","steam_airship","cavalry","light_infantry"],"archeryScaled":false}},
	"elf": {
		"light_infantry": {"name":"林间剑舞者"},
		"heavy_infantry": {"name":"林誓熊卫"},
		"spearman": {"name":"荆棘树卫"},
		"volley_infantry": {"name":"晨露铳卫"},
		"jager": {"name":"月影游猎"},
		"trench_grenadier": {"name":"根垒守军"},
		"heavy_armor": {"name":"银橡重卫"},
		"cavalry": {"name":"巡林鹿骑"},
		"dragoon": {"name":"林风弩骑"},
		"lancer": {"name":"星枝枪骑"},
		"archer": {"name":"银叶长弓手"},
		"mage": {"name":"月坠咏者"},
		"field_gun": {"name":"藤架野炮"},
		"horse_gun": {"name":"鹿驮轻炮"},
		"special": {"name":"巡岭古木"},
		"griffin_rider": {"name":"月影风隼","attack":7,"defense":4,"upkeepGold":0.9,"upkeepFood":0.3,"upkeepMagic":0.2,"recruitCost":{"gold":16,"food":2,"magicMaterials":3},"counters":["mage","steam_airship","light_infantry"],"archeryScaled":true}},
	"giant": {
		"light_infantry": {"name":"霜原新丁"},
		"heavy_infantry": {"name":"重锤勇士"},
		"spearman": {"name":"巨盾角斗士"},
		"volley_infantry": {"name":"裂石铳手"},
		"trench_grenadier": {"name":"冰壕掷弹手"},
		"heavy_armor": {"name":"寒铁重卫"},
		"archer": {"name":"寒铁投矛手"},
		"mage": {"name":"霜语祭司"},
		"field_gun": {"name":"霜锤野炮"},
		"horse_gun": {"name":"肩扛炮","upkeepGoods":{"metal":0.04},"recruitCost":{"gold":13,"metal":3}},
		"canister_gun": {"name":"冰霰炮"},
		"artillery": {"name":"裂山重炮"},
		"special": {"name":"泰坦巨人战士"},
		"griffin_rider": {"name":"雪鸮猎骑","attack":9,"defense":6,"upkeepGold":1.0,"upkeepFood":0.6,"upkeepMagic":0.25,"recruitCost":{"gold":20,"food":4,"magicMaterials":3},"counters":["heavy_infantry","spearman","light_infantry"],"archeryScaled":false}},
	"undead": {
		"light_infantry": {"name":"骸骨战士"},
		"heavy_infantry": {"name":"缝骸巨仆"},
		"spearman": {"name":"骨棘守卫"},
		"volley_infantry": {"name":"亡者排枪队"},
		"trench_grenadier": {"name":"墓壕掷弹兵"},
		"heavy_armor": {"name":"棺甲重卫"},
		"cavalry": {"name":"白骨骑兵"},
		"knight": {"name":"墓誓骑士"},
		"lancer": {"name":"骨枪骑兵"},
		"archer": {"name":"骸骨弓手"},
		"mage": {"name":"亡灵塔咒师"},
		"field_gun": {"name":"骨架野炮"},
		"horse_gun": {"name":"骨马骑炮"},
		"canister_gun": {"name":"骨霰炮"},
		"artillery": {"name":"丧钟重炮"},
		"special": {"name":"苍白之手"},
		"griffin_rider": {"name":"幽魂蝠骑","attack":6,"defense":4,"upkeepGold":0.6,"upkeepFood":0.35,"upkeepMagic":0.15,"recruitCost":{"gold":12,"magicMaterials":3},"counters":["cavalry","spearman","light_infantry"],"archeryScaled":false}}
}

const _BASE_TERRAIN_UNIT_MODIFIERS: Dictionary = {
	"plains": {"cavalry": 1.25, "dragoon": 1.12, "knight": 1.25, "lancer": 1.25},
	"farmland": {"cavalry": 1.25, "dragoon": 1.12, "knight": 1.25, "lancer": 1.25},
	"forest": {"light_infantry": 1.20, "archer": 1.20, "cavalry": 0.70, "heavy_armor": 0.85, "jager": 1.25, "volley_infantry": 0.90, "dragoon": 0.85, "knight": 0.65, "lancer": 0.70},
	"hills": {"archer": 1.20, "spearman": 1.15, "heavy_infantry": 1.10, "cavalry": 0.80, "jager": 1.15, "trench_grenadier": 1.15, "dragoon": 0.90, "knight": 0.75, "lancer": 0.80},
	"basin": {"spearman": 1.15, "heavy_infantry": 1.15, "archer": 1.10, "cavalry": 0.85, "trench_grenadier": 1.15, "dragoon": 0.92, "knight": 0.85, "lancer": 0.85},
	"mountain": {"light_infantry": 1.20, "spearman": 1.20, "heavy_infantry": 1.15, "cavalry": 0.60, "heavy_armor": 0.75, "jager": 1.25, "trench_grenadier": 1.20, "dragoon": 0.80, "knight": 0.55, "lancer": 0.60},
	"swamp": {"mage": 1.20, "light_infantry": 1.15, "cavalry": 0.60, "heavy_armor": 0.65, "heavy_infantry": 0.85, "jager": 1.15, "volley_infantry": 0.90, "trench_grenadier": 0.85, "dragoon": 0.80, "knight": 0.55, "lancer": 0.60},
	"desert": {"mage": 1.15, "light_infantry": 1.10, "archer": 1.10, "heavy_armor": 0.80, "cavalry": 0.85, "jager": 1.05, "dragoon": 0.92, "knight": 0.80, "lancer": 0.85},
	"tundra": {"heavy_infantry": 1.10, "spearman": 1.10, "special": 1.10, "cavalry": 0.75, "mage": 0.90, "trench_grenadier": 1.10, "dragoon": 0.87, "knight": 0.75, "lancer": 0.75},
	"urban": {"heavy_infantry": 1.20, "spearman": 1.15, "light_infantry": 1.10, "cavalry": 0.65, "archer": 0.90, "volley_infantry": 1.10, "trench_grenadier": 1.25, "dragoon": 0.85, "knight": 0.60, "lancer": 0.65}
}

const TERRAIN_PURSUIT_MULT: Dictionary = {
	"plains": 1.0,
	"farmland": 1.0,
	"hills": 0.5,
	"basin": 0.4,
	"desert": 0.5,
	"tundra": 0.5,
	"forest": 0.25,
	"urban": 0.15,
	"mountain": 0.0,
	"swamp": 0.0
}

const _BASE_STAGE_DEFS: Dictionary = {
	"manor_lord": {"id":"manor_lord","title":"庄园领主","order":1,"maxLegions":2,"maxDistricts":3,"nextRequirements":{"minHexes":4,"minDistricts":3,"minGoldIncome":0,"minArmySize":60}},
	"regional_lord": {"id":"regional_lord","title":"地方领主","order":2,"maxLegions":4,"maxDistricts":5,"nextRequirements":{"minHexes":8,"minDistricts":4,"minGoldIncome":0,"minArmySize":160,"requiredBuilding":"council_hall"}},
	"duke": {"id":"duke","title":"大公","order":3,"maxLegions":6,"maxDistricts":7,"nextRequirements":{"minHexes":14,"minDistricts":6,"minGoldIncome":0,"minArmySize":320,"requiredBuilding":"royal_palace","minReputation":10}},
	"king": {"id":"king","title":"国王","order":4,"maxLegions":9,"maxDistricts":10,"nextRequirements":{"minHexes":22,"minDistricts":8,"minGoldIncome":180,"minArmySize":550,"requiredBuilding":"royal_palace","minReputation":30,"minAlliesOrVassals":1}},
	"emperor": {"id":"emperor","title":"皇帝","order":5,"maxLegions":12,"maxDistricts":100}
}

# 影响力：哨站占地与（后续）战争目标共用的外交政治点数
const INFLUENCE_START: int = 15
const INFLUENCE_STAGE_INCOME: Dictionary = {"manor_lord": 2, "regional_lord": 3, "duke": 4, "king": 5, "emperor": 6}
const INFLUENCE_BUILDING_INCOME: Dictionary = {"manor_hall": 1, "council_hall": 2, "royal_palace": 3, "imperial_senate": 4}
const INFLUENCE_CAP_BASE: int = 50
const INFLUENCE_CAP_PER_STAGE: int = 25

# 哨站：花费金币与影响力把相邻、已肃清守军的无主地块纳入版图（地块越多越贵）
const OUTPOST_BASE_GOLD: int = 25
const OUTPOST_GOLD_PER_HEX: int = 3
const OUTPOST_BASE_INFLUENCE: int = 6
const OUTPOST_HEXES_PER_INFLUENCE: int = 3
const OUTPOST_MONTHS: int = 1
const OUTPOST_CONCURRENT: Dictionary = {"manor_lord": 1, "regional_lord": 2, "duke": 2, "king": 3, "emperor": 3}

# 帝国容量：按爵位封顶的可有效治理地块数，超出后全境控制力下滑并加收影响力与行政金
const EMPIRE_CAPACITY: Dictionary = {"manor_lord": 6, "regional_lord": 12, "duke": 20, "king": 30, "emperor": 45}
const CAPACITY_BUILDING_BONUS: Dictionary = {"council_hall": 3, "royal_palace": 4, "imperial_senate": 6}
const CAPACITY_PER_GOVERNOR: int = 2
const GOVERNOR_CAPS: Dictionary = {"manor_lord": 0, "regional_lord": 1, "duke": 2, "king": 4, "emperor": 10}
const ADMIN_GOLD_PER_OVER_HEX: int = 6

# 控制力（每格 0~100）：按距行政中心（区块）距离定基准，驻军、地方长官抬升，帝国容量超额压低
const CONTROL_BY_ADMIN_DISTANCE: Array = [100, 85, 70, 55, 40, 30]
const CONTROL_START_OUTPOST: int = 25
const CONTROL_START_CONQUERED: int = 10
const CONTROL_START_INTEGRATED: int = 40
const CONTROL_GARRISON_MAX: int = 25
const CONTROL_GOVERNOR_BASE: int = 10
const CONTROL_GOVERNOR_MAX: int = 25
const CONTROL_GOVERNOR_RADIUS: int = 2
const CONTROL_OVERCAP_MAX_PENALTY: int = 50
const CONTROL_RISE_PER_MONTH: int = 6
const CONTROL_FALL_PER_MONTH: int = 8
const CONTROL_MIN_FOR_DISTRICT: int = 50
const CONTROL_LOW: int = 30

# NPC 扩张：同样走哨站规则，按阶位设疆域软上限与影响力月入
const NPC_CAPACITY_BY_TIER: Dictionary = {"tribe": 12, "lord": 12, "duchy": 22, "kingdom": 36, "empire": 55}
const NPC_INFLUENCE_INCOME: Dictionary = {"tribe": 2, "lord": 2, "duchy": 3, "kingdom": 4, "empire": 5}
const NPC_INFLUENCE_CAP: int = 60
const NPC_OUTPOST_CONCURRENT: Dictionary = {"tribe": 1, "lord": 1, "duchy": 1, "kingdom": 2, "empire": 2}
# 扩张时偏向最近的他国领土，每近一格加分；超出范围不加分
const NPC_FRONTIER_PULL: Dictionary = {"expansionist": 2.5, "zealot": 2.0, "mercantile": 1.0, "diplomatic": 0.8, "defensive": 0.4}
const NPC_FRONTIER_RANGE: int = 10
# 跨海建据点：距离影响选址和影响力消耗，民船按航次收租、每月一格。
const NPC_SEA_INFLUENCE_PER_HEX: int = 2
const NPC_SEA_SCORE_PER_HEX: float = 2.0
# 家门口仍有空地的王国与帝国，每隔这些月才考虑一次外岛，并在随后几个月专心攒影响力，太远的不去
const NPC_SEA_VENTURE_EVERY: int = 24
const NPC_SEA_VENTURE_WINDOW: int = 6
const NPC_SEA_VENTURE_RANGE: int = 8
const NPC_SEA_VENTURE_START_TURN: int = 24

# NPC 晋升：疆域、兵力、国库与年代都达标后升一级并支付 cost，附庸与叛军不晋升
const NPC_PROMOTION: Dictionary = {
	"tribe": {"to": "duchy", "land": 10, "power": 90, "cost": 120, "turn": 24},
	"lord": {"to": "duchy", "land": 10, "power": 90, "cost": 120, "turn": 24},
	"duchy": {"to": "kingdom", "land": 18, "power": 200, "cost": 220, "turn": 48},
	"kingdom": {"to": "empire", "land": 32, "power": 450, "cost": 400, "turn": 84},
}
const NPC_PROMOTION_COOLDOWN: int = 24
const NPC_MAX_EMPIRES: int = 3

# 产业链：加工建筑（含 consumes）每级占用工人，并按月消耗工具作维护（工坊自身除外）
const INDUSTRY_WORKERS_PER_LEVEL: int = 10
const INDUSTRY_TOOL_UPKEEP: int = 1

# 战争目标：先花影响力制造宣称，再经外交博弈（双方调兵）开战；占领累积战争分数，和谈时兑现
const WAR_TIER_RANK: Dictionary = {"tribe": 2, "lord": 2, "duchy": 3, "kingdom": 4, "empire": 5}
const CLAIM_CONQUEST_BASE: int = 10
const CLAIM_CONQUEST_PER_HEX: int = 6
const CLAIM_CONQUEST_MAX_HEXES: int = 5
# 距我方边境 2~3 格的地块也可宣称，单块费用翻倍；每次追加地块使筹备顺延
const CLAIM_REMOTE_RANGE: int = 3
const CLAIM_REMOTE_MULT: int = 2
const CLAIM_EXTEND_MONTHS: int = 1
const CLAIM_VASSAL_BASE: int = 15
const CLAIM_VASSAL_PER_RANK: int = 8
const CLAIM_MONTHS: Dictionary = {"conquest": 2, "vassalize": 3}
const CLAIM_OPINION_HIT: int = 10
const PLAY_MONTHS: int = 2
const PLAY_MONTHS_NPC: int = 1
const PLAY_OPINION_HIT: int = 30
const PLAY_BACK_DOWN_REPUTATION: int = 5
const WAR_SCORE_GOAL_HEX: int = 15
const WAR_SCORE_CAPITAL: int = 25
const WAR_SCORE_OTHER_HEX: int = 5
const WAR_SCORE_BATTLE: int = 3
const WAR_SCORE_BATTLE_CAP: int = 30
const WAR_GOAL_NEED: Dictionary = {"vassalize": 50, "independence": 40, "reparations": 20}
const WAR_REPARATIONS_GOLD: int = 60
const WAR_WHITE_PEACE_MONTHS: int = 6
const WAR_EXHAUSTION_MONTHS: int = 12
const NPC_WAR_CHANCE: Dictionary = {"expansionist": 0.08, "zealot": 0.06, "mercantile": 0.02, "diplomatic": 0.01, "defensive": 0.0}
# 宣战所需的兵力比。各国兵力常顶到同一上限，好战者须敢于在势均力敌时出手
const NPC_WAR_POWER_RATIO: Dictionary = {"expansionist": 0.85, "zealot": 0.9, "mercantile": 1.1, "diplomatic": 1.2, "defensive": 1.2}
# 对方正与别国交战时，按此比例折算其兵力
const NPC_WAR_BUSY_TARGET_MULT: float = 0.7
# 好战国家筹建哨站时留出的影响力，够提出一块地的要求
const NPC_WAR_INFLUENCE_RESERVE: Dictionary = {"expansionist": 16, "zealot": 16}
const NPC_WAR_START_TURN: int = 12
# 当前方略对宣战概率的倍率；图谋某国时另留更多影响力
const NPC_WAR_GOAL_MULT: Dictionary = {"conquer": 3.5, "expand": 0.6, "develop": 0.4, "defend": 0.4}
const NPC_WAR_PLAN_RESERVE: int = 22
# 估算对手兵力时，其盟友按此比例计入
const NPC_WAR_ALLY_WEIGHT: float = 0.6
# 对玩家宣战另有缓冲，且同一时间最多一国主动向玩家发难；博弈期比 NPC 互战多一个月
const NPC_WAR_ON_PLAYER_START_TURN: int = 18
const PLAY_MONTHS_NPC_VS_PLAYER: int = 2
# 接壤越长越容易起争端
const NPC_WAR_CHANCE_PER_BORDER: float = 0.004
const NPC_WAR_CHANCE_BORDER_MAX: float = 0.04
# 兵力达到对方的这一倍数时，一次索要三块地
const NPC_WAR_GREED_RATIO: float = 2.0
const NPC_TRUCE_MONTHS: int = 24
# 边境摩擦：与玩家接壤的好战国家每隔若干个月降好感，幅度与下限见 GameDifficulty.TOLERANCE
const NPC_BORDER_FRICTION_EVERY: int = 1
const NPC_CONCEDE_POWER_RATIO: float = 2.0

# 电脑国家决策（npc_brain.gd）：各方略的性格偏好，每隔几个月重估一次
const NPC_PLAN_EVERY: int = 6
const NPC_GOAL_TASTE: Dictionary = {
	"expansionist": {"expand": 1.2, "conquer": 1.3, "defend": 0.7, "develop": 0.7},
	"zealot": {"expand": 1.0, "conquer": 1.2, "defend": 0.8, "develop": 0.8},
	"mercantile": {"expand": 1.0, "conquer": 0.6, "defend": 1.0, "develop": 1.3},
	"diplomatic": {"expand": 0.9, "conquer": 0.4, "defend": 1.1, "develop": 1.2},
	"defensive": {"expand": 0.8, "conquer": 0.0, "defend": 1.3, "develop": 1.1},
}
const NPC_DEVELOP_BASE: float = 25.0
# 兵力加疆域折算后达到其余各方均值的这一倍数，视为一家独大
const NPC_HEGEMON_RATIO: float = 1.8
const NPC_HEGEMON_LAND_WEIGHT: int = 8
const NPC_PACT_MONTHS: int = 36
const NPC_PACT_MAX: int = 2
const NPC_PACT_MIN_SCORE: int = 30
const NPC_THREAT_ALERT: float = 28.0
# 国力等级：每级国库收入 +5%、每支军团编制 +15
const NPC_DEVELOPMENT_CAP: Dictionary = {"tribe": 2, "lord": 2, "duchy": 4, "kingdom": 6, "empire": 8}
const NPC_DEVELOPMENT_BASE_COST: int = 120
const NPC_DEVELOPMENT_STEP_COST: int = 60
const NPC_DEVELOPMENT_INCOME: float = 0.05
const NPC_DEVELOPMENT_LEGION_CAP: int = 15
const NPC_TREASURY_FLOOR: int = 60
const NPC_FORT_COST: int = 50
const NPC_FORT_STEP: int = 20
const NPC_FORT_MAX: int = 40
# 向玩家提议：同时最多一份，过期作废
const NPC_OFFER_START_TURN: int = 8
const NPC_OFFER_CHANCE: float = 0.15
const NPC_OFFER_COOLDOWN: int = 18
const NPC_OFFER_MONTHS: int = 3
const NPC_OFFER_ACCEPT_OPINION: int = 5
const NPC_OFFER_DECLINE_OPINION: int = 2

# 附庸：爵位高于对方阶位即可劝降或发动附庸战
const VASSAL_DEMAND_OPINION: int = 50
const VASSAL_DEMAND_POWER_RATIO: float = 1.5
const VASSAL_START_LOYALTY: int = 50
const VASSAL_START_TRIBUTE: int = 20
const VASSAL_GOLD_TRIBUTE_RATES: Dictionary = {
	"exempt": {"label": "免税", "mult": 0.0, "loyaltyDelta": 2, "strictness": -2},
	"light": {"label": "轻税", "mult": 0.5, "loyaltyDelta": 1, "strictness": -1},
	"normal": {"label": "常税", "mult": 1.0, "loyaltyDelta": 0, "strictness": 0},
	"heavy": {"label": "重税", "mult": 1.6, "loyaltyDelta": -2, "strictness": 2},
}
const VASSAL_TRIBUTE_RATES: Dictionary = {
	"none": {"label": "免征", "ratio": 0.0, "loyaltyDelta": 0, "strictness": 0},
	"light": {"label": "轻征", "ratio": 0.25, "loyaltyDelta": -1, "strictness": 1},
	"heavy": {"label": "重征", "ratio": 0.50, "loyaltyDelta": -3, "strictness": 3},
}
const VASSAL_MILITARY_OBLIGATIONS: Dictionary = {
	"exempt": {"label": "免役", "loyaltyDelta": 1, "strictness": -1, "joinWars": false, "levyCount": 0, "levyLoyaltyCost": 0, "levyMinLoyalty": 100},
	"standard": {"label": "常役", "loyaltyDelta": 0, "strictness": 0, "joinWars": true, "levyCount": 20, "levyLoyaltyCost": 15, "levyMinLoyalty": 30},
	"strict": {"label": "严役", "loyaltyDelta": -2, "strictness": 2, "joinWars": true, "levyCount": 35, "levyLoyaltyCost": 10, "levyMinLoyalty": 20},
}
const VASSAL_AUTONOMY_LEVELS: Dictionary = {
	"charter": {"label": "高度自治", "loyaltyDelta": 2, "opinionDelta": 1, "strictness": -2, "allowIntegrate": false, "integrateMinLoyalty": 100, "integrateGold": 200},
	"standard": {"label": "常规统辖", "loyaltyDelta": 0, "opinionDelta": 0, "strictness": 0, "allowIntegrate": true, "integrateMinLoyalty": 80, "integrateGold": 200},
	"centralized": {"label": "强力集权", "loyaltyDelta": -2, "opinionDelta": -1, "strictness": 2, "allowIntegrate": true, "integrateMinLoyalty": 65, "integrateGold": 150},
}
const VASSAL_RESOURCE_FOCUS_KEYS: Array = ["all", "food", "wood", "stone", "iron", "magicMaterials"]
const VASSAL_BASE_RESOURCE_POOL: Dictionary = {
	"tribe": {"food": 4, "wood": 3, "stone": 1, "iron": 1, "magicMaterials": 0},
	"lord": {"food": 4, "wood": 3, "stone": 2, "iron": 1, "magicMaterials": 0},
	"duchy": {"food": 6, "wood": 5, "stone": 3, "iron": 2, "magicMaterials": 1},
	"kingdom": {"food": 8, "wood": 6, "stone": 4, "iron": 3, "magicMaterials": 1},
	"empire": {"food": 10, "wood": 8, "stone": 5, "iron": 4, "magicMaterials": 2},
}
const AUTO_TRADE_MAX_AMOUNT: int = 100

# 民怨与叛乱：低控制力地块累积民怨，满值时连片地块起事成为新势力并发动独立战争
const UNREST_WARNING: int = 60
const UNREST_CLUSTER: int = 70
const UNREST_OUTBREAK: int = 100
const REBEL_MAX: int = 3
const REBEL_CLUSTER_MAX: int = 4
const PACIFY_UNREST_GOLD: int = 30
const PACIFY_UNREST_INFLUENCE: int = 8
const PACIFY_UNREST_AMOUNT: int = 30
const NPC_REBEL_OVERCAP: float = 1.25
const NPC_REBEL_CHANCE: float = 0.04
const REBEL_COLORS: Array = ["#b0413e", "#9a6a2f", "#7a5a8c", "#4f7a6a", "#8c3f5c", "#6b6f2a"]

const IMPERIAL_DECREES: Dictionary = {
	"pax_cultivation": {"id":"pax_cultivation","name":"垦殖安民令","summary":"粮食+20%，增长+25%，治安+2/月"},
	"iron_mobilization": {"id":"iron_mobilization","name":"黑铁总动员","summary":"武器+25%，军团攻击+12%，军饷-10%"},
	"mercantile_charter": {"id":"mercantile_charter","name":"帝国通商敕令","summary":"金币+25%，外交好感+1/月"},
	"arcane_inquisition": {"id":"arcane_inquisition","name":"抑魔肃清令","summary":"魔材+20%，抵御危机与魔法兵防御+20%"},
	"vassal_levy": {"id":"vassal_levy","name":"诸侯纳贡令","summary":"贡赋+40%，臣属忠诚-2/月"}
}

const SEATS: Array = [
	["green","圣格里恩","圣格","#d2a33a","human","kingdom","奥德里克","zealot",13,4],
	["kyria","凯里亚","凯里","#3876ae","human","duchy","莉迪娅","mercantile",2,8],
	["sylvan","精灵之森","林庭","#369568","elf","kingdom","艾岚","defensive",11,9],
	["fritz","弗利茨","弗利","#975336","human","lord","弗雷德","expansionist",7,1],
	["death","死神联盟","死盟","#84649c","undead","duchy","莫洛","expansionist",12,16],
	["highland","南境高地","高地","#ad7847","giant","kingdom","岩心","defensive",9,28],
	["night","夜之国","夜国","#963c64","vampire","kingdom","维拉","diplomatic",18,24],
	["isles","安纳拉海商","海商","#298e96","goblin","tribe","金帆","mercantile",24,13],
	["iron_crown","铁冕帝国","铁冕","#b83b2a","human","empire","奥古斯都","expansionist",20,6],
	["aurelia","辉金帝国","辉金","#d49b2a","human","empire","塞勒涅","diplomatic",16,30]
]

const EXTRA_SEATS: Array = [
	["frost_clan","霜刃部族","霜刃","#5a87a8","giant","tribe","斯卡德","expansionist",0,0],
	["sand_league","炽沙商盟","炽沙","#c78636","goblin","duchy","萨利姆","mercantile",0,0],
]

const STOCK_ORDER: Array = [
	"iron_arms",
	"grain_guild",
	"maritime_trade",
	"arcane_spire_co",
	"iron_mining"
]

const STOCK_MAX_SHARES: int = 200
const STOCK_HISTORY_MONTHS: int = 24

const STOCK_DEFS: Dictionary = {
	"iron_arms": {"id":"iron_arms","name":"弗利茨黑铁军工","sector":"军工","basePrice":40,"minPrice":14,"maxPrice":120,"cycleMonths":11,"cycleOffset":0,"cycleAmp":4,"desc":"承接列强战备与黑铁军械订单，战火愈烈行情愈高。"},
	"grain_guild": {"id":"grain_guild","name":"丰穗粮商会","sector":"农粮","basePrice":25,"minPrice":9,"maxPrice":75,"cycleMonths":9,"cycleOffset":3,"cycleAmp":3,"desc":"掌控双陆谷仓与粮道，严冬缺粮时走强、秋收丰稔时回落。"},
	"maritime_trade": {"id":"maritime_trade","name":"百舌海商联合","sector":"商贸","basePrice":35,"minPrice":12,"maxPrice":105,"cycleMonths":10,"cycleOffset":5,"cycleAmp":5,"desc":"仰赖多国通商与和平商路，最惧宣战断商与战争苛税。"},
	"arcane_spire_co": {"id":"arcane_spire_co","name":"星辉魔导行会","sector":"魔导","basePrice":55,"minPrice":20,"maxPrice":165,"cycleMonths":13,"cycleOffset":7,"cycleAmp":6,"desc":"主营魔晶法器与秘术工坊，受抑魔肃清令与魔材短缺压制。"},
	"iron_mining": {"id":"iron_mining","name":"寒铁矿业托拉斯","sector":"矿建","basePrice":30,"minPrice":11,"maxPrice":90,"cycleMonths":8,"cycleOffset":2,"cycleAmp":4,"desc":"专营采矿冶铁与大型土木基建，拓荒扩建潮中持续受益。"}
}

const COMPANY_SECTOR_ORDER: Array = ["arms", "grain", "trade", "arcane", "mining"]

# 玩家公司：按行业绑定领地建筑与同行业股票（行情系数取该股票现价 / 基准价）
const COMPANY_SECTORS: Dictionary = {
	"arms": {"id":"arms","name":"军工","stockId":"iron_arms","buildings":["barracks","forge","archery_range","stable","city_wall"]},
	"grain": {"id":"grain","name":"农粮","stockId":"grain_guild","buildings":["farm"]},
	"trade": {"id":"trade","name":"商贸","stockId":"maritime_trade","buildings":["market","tavern","stock_exchange","trade_port"]},
	"arcane": {"id":"arcane","name":"魔导","stockId":"arcane_spire_co","buildings":["alchemy_lab","mana_refinery","arcane_spire","griffin_aerie"]},
	"mining": {"id":"mining","name":"矿建","stockId":"iron_mining","buildings":["iron_mine","smelter","quarry","lumber_camp","workshop"]}
}

# 创办成本 = 基础 + 每级 × 本行业建筑投产等级之和（公司接手这些产业，须按资产规模出资）
const COMPANY_FOUND_COST: int = 150
const COMPANY_FOUND_COST_PER_LEVEL: int = 60
# 公司经营：营收 = 划转的本行业建筑金币产出 + 商业化收益（(基础 + 每级) × 行情 × 爬坡）；
# 成本 = 划转的本行业建筑维护费 + 管理费（基础 + 每级）。新公司商业化收益在头几个月线性爬坡
const COMPANY_PREMIUM_BASE: int = 10
const COMPANY_PREMIUM_PER_LEVEL: int = 7
const COMPANY_OVERHEAD_BASE: int = 10
const COMPANY_OVERHEAD_PER_LEVEL: int = 3
const COMPANY_RAMP_MONTHS: int = 4
# 亏损公司估值 = 净资产 + 月亏损 × 至多 6 个月
const COMPANY_LOSS_VALUE_MONTHS: int = 6
# 企业所得税：盈利 × 20% × 当前税率档倍数，全额（含公众股东那份利润）缴入国库
const COMPANY_TAX_PCT: int = 20
# 分红政策：税后利润按比例派发给股东，其余留存转入公司净资产
const COMPANY_PAYOUT_OPTIONS: Array = [0, 50, 100]
# 季报：季度利润偏离上季水平 ±15% 视为超预期 / 不及预期，股价 +8% / -10%
const COMPANY_REPORT_SURPRISE_PCT: int = 15
# 破产后果：声望 -8，已上市另扣治安 5，交易所信用受损 12 个月内不得创办公司
const COMPANY_BANKRUPT_REPUTATION: int = 8
const COMPANY_BANKRUPT_ORDER: int = 5
const COMPANY_BANKRUPT_BAN_MONTHS: int = 12
# 外国势力持股：好感 ≥10 且未交战的已接触势力，每月有机会认购盈利上市公司 5% 流通股，单家至多 20%
const FOREIGN_STAKE_STEP: int = 5
const FOREIGN_STAKE_MAX: int = 20
const FOREIGN_MIN_OPINION: int = 10
# 各爵位可同时经营的公司数
const COMPANY_CAPS_BY_STAGE: Dictionary = {
	"manor_lord": 1,
	"regional_lord": 1,
	"duke": 2,
	"king": 2,
	"emperor": 3,
}
const COMPANY_IPO_PCTS: Array = [25, 49]
const COMPANY_MAX_PUBLIC_PCT: int = 49
const COMPANY_TRADE_STEP_PCT: int = 5
const COMPANY_FEE_PCT: int = 5
# 估值 = 实缴资本 + 月利 × 市盈倍数；倍数随经营月数爬升（每月 +RAMP，封顶 MAX），新公司只值本金
const COMPANY_PE_RAMP_PER_MONTH: int = 3
const COMPANY_PE_MAX_MONTHS: int = 36
const COMPANY_IPO_MIN_MONTHS: int = 6

const TAX_LEVEL_ORDER: Array = ["low", "normal", "high", "extortion"]

const SCOUT_RECRUIT_GOLD: int = 30
const SCOUT_UPKEEP_GOLD: int = 2
const SCOUT_BASE_MOBILITY: int = 6
const SCOUT_VISION_RADIUS: int = 3
const SCOUT_CAPS_BY_STAGE: Dictionary = {
	"manor_lord": 1,
	"regional_lord": 2,
	"duke": 2,
	"king": 3,
	"emperor": 3,
}

const ENVOY_CAPS_BY_STAGE: Dictionary = {
	"manor_lord": 1,
	"regional_lord": 2,
	"duke": 3,
	"king": 4,
	"emperor": 5,
}
const ENVOY_ESTABLISH_GOLD: int = 20
const ENVOY_TRANSIT_GOLD: int = 15
const ENVOY_MAP_EXCHANGE_GOLD: int = 25
const ENVOY_NAP_GOLD: int = 20
const ENVOY_NAP_MONTHS: int = 12

const RACE_DIPLOMACY_MATRIX: Dictionary = {
	"human": {"human": 15, "elf": 5, "giant": 0, "undead": -15, "vampire": -10, "goblin": 10},
	"elf": {"human": 5, "elf": 20, "giant": -20, "undead": -15, "vampire": -5, "goblin": 0},
	"giant": {"human": -5, "elf": -20, "giant": 20, "undead": -10, "vampire": -5, "goblin": 5},
	"undead": {"human": -20, "elf": -15, "giant": -10, "undead": 20, "vampire": 10, "goblin": 0},
}

const ENVOY_RACE_META: Dictionary = {
	"human": {"name": "人类", "summary": "稳健务实：建交好感 +8，后续改善/条约额外 +4"},
	"elf": {"name": "精灵", "summary": "古约雅礼：建交声望 +3、好感 +6；对精灵/外交型 +12，对巨人 -8"},
	"giant": {"name": "巨人", "summary": "铁血直率：建交好感 +5；对巨人/扩张/狂热型 +12，对精灵 -8"},
	"undead": {"name": "亡灵", "summary": "生死仪典：建交免礼金；对亡灵/血裔 +18，对圣格里恩/狂热型 -10"},
	"goblin": {"name": "地精", "summary": "百舌门路：建交礼金减半（10金）；对地精/重商型 +15 并带回 25 金"},
}

const FACTION_PREFERRED_GIFTS: Dictionary = {
	"byId": {
		"kyria": {"resource": "manaCrystal", "amount": 4, "label": "魔晶原石×4"},
		"aurelia": {"resource": "manaCrystal", "amount": 4, "label": "魔晶原石×4"},
	},
	"byRace": {
		"human": {"resource": "weapons", "amount": 4, "label": "武器×4"},
		"elf": {"resource": "herbs", "amount": 8, "label": "草药×8"},
		"giant": {"resource": "food", "amount": 35, "label": "粮食×35"},
		"undead": {"resource": "magicMaterials", "amount": 3, "label": "魔材×3"},
		"vampire": {"resource": "manaCrystal", "amount": 4, "label": "魔晶原石×4"},
		"goblin": {"resource": "tools", "amount": 4, "label": "工具×4"},
	},
}

const _BASE_TAX_LEVELS: Dictionary = {
	"low": {"id":"low","name":"轻徭薄赋","taxMult":0.80,"orderDelta":3,"growthMult":1.10,"vassalLoyaltyDelta":0,"summary":"税收 -20%，治安 +3/月，人口增长 +10%"},
	"normal": {"id":"normal","name":"常规税率","taxMult":1.00,"orderDelta":0,"growthMult":1.00,"vassalLoyaltyDelta":0,"summary":"标准赋税与民心平衡"},
	"high": {"id":"high","name":"重税征敛","taxMult":1.25,"orderDelta":-3,"growthMult":0.90,"vassalLoyaltyDelta":0,"summary":"税收 +25%，治安 -3/月，人口增长 -10%"},
	"extortion": {"id":"extortion","name":"苛捐杂税","taxMult":1.50,"orderDelta":-6,"growthMult":0.75,"vassalLoyaltyDelta":-1,"summary":"税收 +50%，治安 -6/月，增长 -25%，臣属忠诚 -1/月"}
}

# ---------------- 科技 ----------------
# 层级 0 无需研究院，1～3 需要同级研究院。effects 为国家加成，由 TechEngine.bonus() 汇总，键名见 TechEngine.EFFECT_TEXT。
# 建筑与兵种以 requiredTech 指向所需科技。某族用不上的科技会被跳过，见 TechEngine.applies。
const TECH_PAGES: Array[String] = ["social", "production", "military"]
const RESEARCH_BASE: int = 15
const RESEARCH_INSTITUTE_BONUS: Array[int] = [0, 10, 25, 45]
const RESEARCH_LITERACY_PCT: int = 20
const LITERACY_BASE: int = 10
const LITERACY_PER_HOUSING: int = 10
const LITERACY_INSTITUTE: int = 20
const LITERACY_CAP_BASE: int = 30
# 学术交流：学会学术圈后，每个通商、结盟或臣属国家已掌握的科技，费用降低
const EXCHANGE_PCT_PER_NATION: int = 10
const EXCHANGE_PCT_MAX: int = 30
# 电脑国家的研究：每月点数、虚拟研究院等级随年代提升的月份、开局科技
const NPC_RESEARCH_POINTS: Dictionary = {"empire":28, "kingdom":22, "duchy":15}
const NPC_RESEARCH_POINTS_DEFAULT: int = 12
const NPC_GEAR_COST_MULT: float = 0.5
const NPC_REEQUIP_PER_MONTH: int = 6
const NPC_INSTITUTE_TURNS: Dictionary = {"empire":[1, 36, 72], "kingdom":[1, 36]}
const NPC_START_TECHS: Dictionary = {
	"duchy": ["household_registry", "militia_drill"],
	"kingdom": ["household_registry", "trade_contracts", "academia", "crop_rotation", "coal_mining", "alchemy", "militia_drill", "conscription", "standing_army"],
	"empire": ["household_registry", "trade_contracts", "academia", "crop_rotation", "coal_mining", "alchemy", "militia_drill", "conscription", "standing_army", "volley_fire"]
}
# 不同性格对各类科技的偏好
const NPC_RESEARCH_TASTE: Dictionary = {
	"expansionist": {"military":3.0, "production":1.5, "social":1.0},
	"zealot": {"military":3.0, "production":1.5, "social":1.0},
	"mercantile": {"military":1.0, "production":1.5, "social":3.0}
}
# 按科技 tag 取种族研究系数，未列出的为 1
const RACE_RESEARCH: Dictionary = {
	"elf": {"magic":1.2,"steam":0.8},
	"giant": {"steam":1.2,"social":0.85},
	"undead": {"magic":1.1,"social":0.9}
}
const _BASE_TECH_DEFS: Dictionary = {
	"household_registry": {"name":"户籍登记","page":"social","tier":0,"cost":15,"requires":[],"effects":{"capacity":1},"tag":"social","desc":"逐户造册，赋役与田界第一次有据可查。"},
	"trade_contracts": {"name":"商路契约","page":"social","tier":0,"cost":25,"requires":[],"effects":{},"tag":"social","desc":"统一契约与度量，让远方商队愿意常驻。"},
	"academia": {"name":"学术圈","page":"social","tier":0,"cost":30,"requires":["household_registry"],"effects":{},"tag":"social","desc":"各自闭门造车的学者开始通信、辩难、合著，研究从此成为一门事业。"},
	"homestead_plots": {"name":"宅地丈量","page":"social","tier":0,"cost":20,"requires":[],"effects":{"housingCap":5},"tag":"social","desc":"划清宅地与巷道的界线，院里便能多安置一户人家。"},
	"market_stalls": {"name":"集市摊籍","page":"social","tier":0,"cost":20,"requires":[],"effects":{"marketGoldPct":10},"tag":"social","desc":"给摊位编号，收市前按册收取摊租。"},
	"civil_service": {"name":"文官制度","page":"social","tier":1,"cost":60,"requires":["academia"],"effects":{"controlRise":1},"tag":"social","desc":"以考核取代世袭，政令得以抵达边境村落。"},
	"public_education": {"name":"识字教育","page":"social","tier":1,"cost":65,"requires":["academia"],"effects":{"literacyCap":30,"literacyTarget":10},"tag":"social","desc":"村塾教孩童读写，也教他们质疑。"},
	"securities": {"name":"证券交易","page":"social","tier":1,"cost":55,"requires":["trade_contracts"],"effects":{},"tag":"social","desc":"把矿山与商船拆成一张张可以转手的纸。"},
	"customs_union": {"name":"关税互惠","page":"social","tier":1,"cost":60,"requires":["trade_contracts"],"effects":{"tradePactPct":12},"tag":"social","desc":"两国约定沿途只收一次关税，商队从此多跑一趟。"},
	"harbor_pilotage": {"name":"港口引航","page":"social","tier":1,"cost":50,"requires":["market_stalls"],"effects":{"portGoldPct":10},"tag":"social","desc":"渔夫登船引航，满载的大船也敢趁夜入港。"},
	"local_autonomy": {"name":"地方自治","page":"social","tier":2,"cost":130,"requires":["civil_service"],"effects":{"governorCap":1,"capacity":2,"governorGoldPct":-5},"tag":"social","desc":"放权给行省，也让出一部分税收。"},
	"public_health": {"name":"公共卫生","page":"social","tier":2,"cost":140,"requires":["public_education"],"effects":{"popGrowthPct":10},"tag":"social","desc":"清洁水源与隔离病坊，挽回的人命多过任何神迹。"},
	"company_law": {"name":"公司法","page":"social","tier":2,"cost":150,"requires":["securities"],"effects":{"companyCap":1},"tag":"social","desc":"有限责任让更多人敢于下注。"},
	"clearing_house": {"name":"票据清算","page":"social","tier":2,"cost":130,"requires":["customs_union","harbor_pilotage"],"effects":{"marketImpactPct":-15},"tag":"social","desc":"商行先抵销彼此的买卖，再到市面上补足差额。"},
	"lending_library": {"name":"巡回书库","page":"social","tier":2,"cost":120,"requires":["public_education"],"effects":{"literacyTarget":10},"tag":"social","desc":"驿车将书箱送往偏远村落，再带回借书人的抄本。"},
	"labor_law": {"name":"劳工法","page":"social","tier":3,"cost":270,"requires":["public_health","company_law"],"effects":{"unrest":-2,"literacyCap":20,"industryWorkers":2},"tag":"social","desc":"限定工时，工厂因此需要更多人手。"},
	"provincial_councils": {"name":"行省议会","page":"social","tier":3,"cost":260,"requires":["local_autonomy"],"effects":{"governorCap":1},"tag":"social","desc":"议员代为审议地方法案，王庭得以再委派一位总督。"},
	"cadastral_atlas": {"name":"全国地籍图","page":"social","tier":3,"cost":250,"requires":["local_autonomy","lending_library"],"effects":{"capacity":2},"tag":"social","desc":"各郡按同一比例绘图，边境的田界也能在王都核对。"},
	"public_petitions": {"name":"请愿法庭","page":"social","tier":3,"cost":240,"requires":["lending_library","public_health"],"effects":{"unrest":-1},"tag":"social","desc":"法庭定期受理联名诉状，地方纠纷可以公开裁决。"},
	"joint_ventures": {"name":"联营商社","page":"social","tier":3,"cost":270,"requires":["company_law","clearing_house"],"effects":{"companyPremiumPct":15},"tag":"social","desc":"各家商社共用货栈与销路，把生意做到更远的地方。"},
	"crop_rotation": {"name":"轮作","page":"production","tier":0,"cost":15,"requires":[],"effects":{"farmFoodPct":5},"tag":"","desc":"让土地轮流休息，收成反而更多。"},
	"coal_mining": {"name":"采煤","page":"production","tier":0,"cost":25,"requires":[],"effects":{},"tag":"steam","desc":"将标有煤矿的采石场或银矿场设为区块，即可建造煤矿，供应高炉与动力站。"},
	"alchemy": {"name":"炼金术","page":"production","tier":0,"cost":30,"requires":[],"effects":{},"tag":"magic","desc":"从秘传手稿里整理出可以重复的配方。"},
	"forest_rotation": {"name":"林地轮伐","page":"production","tier":0,"cost":20,"requires":[],"effects":{"lumberYieldPct":10},"tag":"","desc":"分片采伐，留下树荫供药草与幼苗生长。"},
	"stone_splitting": {"name":"楔石法","page":"production","tier":0,"cost":20,"requires":[],"effects":{"quarryYieldPct":10},"tag":"","desc":"沿岩脉凿孔打楔，整块石料便能顺势剥离。"},
	"horse_breeding": {"name":"牧马","page":"production","tier":1,"cost":50,"requires":["crop_rotation"],"effects":{},"tag":"","desc":"以饲草养育良种，骑兵与炮队都离不开它。"},
	"blast_furnace": {"name":"高炉炼钢","page":"production","tier":1,"cost":65,"requires":["coal_mining"],"effects":{},"tag":"steam","desc":"鼓风与焦炭，让铁变成钢。"},
	"mithril_smelting": {"name":"魔金冶炼","page":"production","tier":1,"cost":70,"requires":["alchemy"],"effects":{},"tag":"magic","desc":"在魔力潮汐的低谷，魔金才肯熔化。"},
	"arcane_studies": {"name":"奥术研习","page":"production","tier":1,"cost":75,"requires":["alchemy"],"effects":{},"tag":"magic","desc":"把施法拆成可以传授的课程。"},
	"ore_sorting": {"name":"矿石分选","page":"production","tier":1,"cost":55,"requires":["stone_splitting"],"effects":{"ironYieldPct":12},"tag":"","desc":"矿工在井口分拣矿车，矿砂与碎石各有去处。"},
	"mechanics": {"name":"机械制造","page":"production","tier":2,"cost":140,"requires":["blast_furnace"],"effects":{},"tag":"steam","desc":"标准零件让机器可以修理，也可以量产。"},
	"rune_carving": {"name":"符文刻印","page":"production","tier":2,"cost":145,"requires":["mithril_smelting"],"effects":{},"tag":"magic","desc":"在魔金上刻下能自行运转的指令。"},
	"beast_taming": {"name":"魔能驯化","page":"production","tier":2,"cost":150,"requires":["arcane_studies"],"effects":{},"tag":"magic","desc":"以魔力共鸣取代锁链，与天空的猛兽结盟。"},
	"heat_recovery": {"name":"余热冶炼","page":"production","tier":2,"cost":130,"requires":["ore_sorting","blast_furnace"],"effects":{"smelterMetal":1},"tag":"steam","desc":"把炉气引回进风口，趁炉温未散多炼一锭。"},
	"crystal_recovery": {"name":"残晶回收","page":"production","tier":2,"cost":120,"requires":["mithril_smelting"],"effects":{"refineryCrystal":-1},"tag":"magic","desc":"将精炼留下的碎晶重新聚合，送回下一炉。"},
	"black_iron_armor": {"name":"黑铁装甲","page":"production","tier":2,"cost":145,"requires":["blast_furnace"],"effects":{},"tag":"steam","desc":"将高炉钢锻成弧形装甲带，沿水线铆接成重甲，保护铁甲舰抵御敌炮。"},
	"steam_power": {"name":"蒸汽动力","page":"production","tier":3,"cost":260,"requires":["mechanics"],"effects":{},"tag":"steam","desc":"一座锅炉带动整片田野与矿坑。"},
	"arcane_aviation": {"name":"魔导航空","page":"production","tier":3,"cost":300,"requires":["mechanics","rune_carving"],"effects":{},"tag":"","desc":"齿轮负责推进，符文负责不坠落。"},
	"pit_drainage": {"name":"深井排水","page":"production","tier":3,"cost":240,"requires":["heat_recovery"],"effects":{"coalYieldPct":20},"tag":"steam","desc":"往复水泵昼夜不停，旧矿井露出更深的煤层。"},
	"assembly_line": {"name":"流水作业","page":"production","tier":3,"cost":280,"requires":["mechanics"],"effects":{"industryWorkers":-1},"tag":"steam","desc":"工件沿轨道移到下一道工序，省下车间里搬运的人手。"},
	"seasonal_runes": {"name":"四季符阵","page":"production","tier":3,"cost":260,"requires":["crystal_recovery","rune_carving"],"effects":{"circleFood":12},"tag":"magic","desc":"按物候更换阵纹，法阵中的作物便能错峰收割。"},
	"militia_drill": {"name":"民兵操练","page":"military","tier":0,"cost":15,"requires":[],"effects":{"militiaOrgPct":-10},"tag":"","desc":"农闲列队，战时便不至于一哄而散。"},
	"conscription": {"name":"征兵制","page":"military","tier":0,"cost":25,"requires":[],"effects":{"forceLimitPct":10,"popGrowthPct":-5},"tag":"","desc":"按户出丁，田里从此少了年轻人。"},
	"shield_wall": {"name":"盾墙","page":"military","tier":0,"cost":20,"requires":[],"effects":{"footDefensePct":5},"tag":"","desc":"盾缘彼此搭接，后排抵住前排的肩背。"},
	"range_drill": {"name":"校射","page":"military","tier":0,"cost":20,"requires":[],"effects":{"archerAttackPct":6},"tag":"","desc":"在靶场立起测距桩，让每一轮齐射都能修正落点。"},
	"field_rations": {"name":"行军干粮","page":"military","tier":0,"cost":25,"requires":[],"effects":{"armyFoodPct":-8},"tag":"","desc":"烘干的薄饼按日分装，减少辎重途中霉坏的粮食。"},
	"standing_army": {"name":"常备军","page":"military","tier":1,"cost":55,"requires":["conscription"],"effects":{"armyGoldPct":-5},"tag":"","desc":"常年在营、按月发饷，军需从此有账可查。"},
	"volley_fire": {"name":"排枪齐射","page":"military","tier":1,"cost":60,"requires":["militia_drill"],"effects":{},"tag":"","desc":"三列轮放，让火枪不再是一次性的赌注。"},
	"cannon_casting": {"name":"铸炮术","page":"military","tier":1,"cost":70,"requires":["militia_drill"],"effects":{},"tag":"steam","desc":"铸钟匠改铸炮管，教堂从此安静了许多。"},
	"bastions": {"name":"棱堡","page":"military","tier":1,"cost":65,"requires":["shield_wall"],"effects":{"wallDefense":15},"tag":"","desc":"城墙向外突出，一段墙下的死角正好落入邻堡的射界。"},
	"line_advance": {"name":"步阵推进","page":"military","tier":1,"cost":60,"requires":["militia_drill"],"effects":{"footAttackPct":5},"tag":"","desc":"依鼓点交替前进，让整排步兵在同一刻接敌。"},
	"jager_tactics": {"name":"猎兵战术","page":"military","tier":2,"cost":125,"requires":["volley_fire"],"effects":{},"tag":"","desc":"散开、瞄准、换位，林地成了最好的掩体。"},
	"light_carriage": {"name":"机动炮架","page":"military","tier":2,"cost":140,"requires":["cannon_casting","horse_breeding"],"effects":{},"tag":"steam","desc":"减重的炮架，让火炮跟得上行军的脚步。"},
	"general_staff": {"name":"参谋部","page":"military","tier":2,"cost":155,"requires":["standing_army"],"effects":{"orgRecovery":5},"tag":"","desc":"地图、时刻表与预案，比勇气更可靠。"},
	"ballistics": {"name":"弹道测算","page":"military","tier":2,"cost":140,"requires":["cannon_casting"],"effects":{"gunAttackPct":8},"tag":"steam","desc":"记录装药量、仰角与落点，编成炮手随身携带的射表。"},
	"spell_volley": {"name":"法术合击","page":"military","tier":2,"cost":130,"requires":["line_advance","arcane_studies"],"effects":{"mageAttackPct":8},"tag":"magic","desc":"法师循旗号轮流引导，让数道法术同时落在一点。"},
	"entrenchment": {"name":"堑壕工事","page":"military","tier":3,"cost":250,"requires":["jager_tactics"],"effects":{},"tag":"","desc":"铁锹救下的人，不比盾牌少。"},
	"canister_shot": {"name":"霰雨弹","page":"military","tier":3,"cost":240,"requires":["light_carriage","blast_furnace"],"effects":{},"tag":"steam","desc":"薄壳里装满弹丸，出膛便是一场铁雨。"},
	"siege_shell": {"name":"破城弹","page":"military","tier":3,"cost":280,"requires":["light_carriage","mechanics"],"effects":{},"tag":"steam","desc":"延时引信，让城墙从内部崩开。"},
	"aerial_escort": {"name":"空中护航","page":"military","tier":3,"cost":260,"requires":["general_staff","beast_taming"],"effects":{"airDefensePct":10},"tag":"","desc":"编队轮流警戒上空与侧翼，给受袭的同伴留下回旋余地。"},
	"palace_guard": {"name":"近卫轮值","page":"military","tier":3,"cost":240,"requires":["general_staff"],"effects":{"guardDefensePct":10},"tag":"","desc":"近卫分队轮流守护军旗，疲惫的队伍得以退到阵后整备。"}
}

static var SEASON_EFFECTS: Dictionary = _BASE_SEASON_EFFECTS.duplicate(true)
static var STARTING_RESOURCES: Dictionary = _BASE_STARTING_RESOURCES.duplicate(true)
static var RESOURCE_MARKET_PRICES: Dictionary = _BASE_RESOURCE_MARKET_PRICES.duplicate(true)
static var RACE_MODIFIERS: Dictionary = _BASE_RACE_MODIFIERS.duplicate(true)
static var BUILDING_DEFS: Dictionary = _BASE_BUILDING_DEFS.duplicate(true)
static var NODE_YIELDS: Dictionary = _BASE_NODE_YIELDS.duplicate(true)
static var UNIT_DEFS: Dictionary = _BASE_UNIT_DEFS.duplicate(true)
static var TECH_DEFS: Dictionary = _BASE_TECH_DEFS.duplicate(true)
static var RACE_UNIT_VARIANTS: Dictionary = _BASE_RACE_UNIT_VARIANTS.duplicate(true)
static var TERRAIN_UNIT_MODIFIERS: Dictionary = _BASE_TERRAIN_UNIT_MODIFIERS.duplicate(true)
static var STAGE_DEFS: Dictionary = _BASE_STAGE_DEFS.duplicate(true)
static var TAX_LEVELS: Dictionary = _BASE_TAX_LEVELS.duplicate(true)


static func get_season_by_month(month: int) -> String:
	if month < 1 or month > 12: return ""
	if month < 3 or month == 12: return "winter"
	if month < 6: return "spring"
	return "summer" if month < 9 else "autumn"

static func empty_resources() -> Dictionary:
	return EMPTY_RESOURCES.duplicate()

static func empty_units() -> Dictionary:
	var units = {}
	for k in UNIT_TYPES: units[k] = 0
	return units

static func default_vassal_contract() -> Dictionary:
	return {
		"goldTribute": "normal",
		"resourceTribute": "none",
		"resourceFocus": "all",
		"militaryObligation": "standard",
		"autonomy": "standard",
	}

static func sanitize_vassal_contract(raw: Variant) -> Dictionary:
	var out := default_vassal_contract()
	if not (raw is Dictionary):
		return out
	var d: Dictionary = raw
	var gt := str(d.get("goldTribute", "normal"))
	if VASSAL_GOLD_TRIBUTE_RATES.has(gt):
		out["goldTribute"] = gt
	var rt := str(d.get("resourceTribute", "none"))
	if VASSAL_TRIBUTE_RATES.has(rt):
		out["resourceTribute"] = rt
	var rf := str(d.get("resourceFocus", "all"))
	if VASSAL_RESOURCE_FOCUS_KEYS.has(rf):
		out["resourceFocus"] = rf
	var mo := str(d.get("militaryObligation", "standard"))
	if VASSAL_MILITARY_OBLIGATIONS.has(mo):
		out["militaryObligation"] = mo
	var au := str(d.get("autonomy", "standard"))
	if VASSAL_AUTONOMY_LEVELS.has(au):
		out["autonomy"] = au
	return out

# 按种族取兵种定义（只读）：有种族变体时返回合并结果，否则返回 UNIT_DEFS 原条目；未知兵种返回空字典
static var _unit_def_cache: Dictionary = {}

static func unit_def(unit_type: String, race: String = "") -> Dictionary:
	var by_race: Dictionary = _unit_def_cache.get_or_add(race, {})
	if by_race.has(unit_type): return by_race[unit_type]
	var base: Dictionary = UNIT_DEFS.get(unit_type, {})
	if base.is_empty(): return base
	var variant: Dictionary = (RACE_UNIT_VARIANTS.get(race, {}) as Dictionary).get(unit_type, {})
	by_race[unit_type] = base if variant.is_empty() else base.merged(variant, true)
	return by_race[unit_type]

static func race_lacks_unit(race: String, unit_type: String) -> bool:
	return unit_type in RACE_LACKING_UNITS.get(race, [])

static func race_lacks_building(race: String, kind: String) -> bool:
	return kind in RACE_LACKING_BUILDINGS.get(race, [])

static func default_market() -> Dictionary:
	var m := {}
	for k in TRADABLE_RESOURCES:
		m[k] = 100
	return m

# 交易所全局状态：市场情绪（-100 熊 ~ 100 牛）、崩盘冷却、破产禁入、融资负债、条件委托与近两月手动成交（内幕交易核查）
const STOCK_SENTIMENT_PCT: float = 0.08
const STOCK_BULL_LINE: int = 30
const STOCK_BUBBLE_LINE: int = 50
const STOCK_CRASH_COOLDOWN: int = 12
const MARGIN_LTV_PCT: int = 50
const MARGIN_CALL_PCT: int = 70
const MARGIN_INTEREST_PCT_BY_LEVEL: Dictionary = {1: 2.0, 2: 1.5, 3: 1.0}
const INSIDER_PUSH_MIN: float = 5.0
const INSIDER_BASE_RISK: float = 0.2
const INSIDER_REPUTATION: int = 6
const INSIDER_FINE_PCT: int = 30

static func default_exchange() -> Dictionary:
	return {"sentiment": 0, "crashCooldown": 0, "creditBanUntil": 0, "marginDebt": 0, "orders": {}, "monthTrades": {}, "lastMonthTrades": {}}

static func default_stocks() -> Dictionary:
	var s := {}
	for k in STOCK_ORDER:
		var def: Dictionary = STOCK_DEFS[k]
		var bp := int(def.basePrice)
		s[k] = {
			"price": bp,
			"prevPrice": bp,
			"shares": 0,
			"avgCost": 0,
			"changePct": 0,
			"note": "初登牌价，交投平稳",
			"dividendEligible": true,
			"history": []
		}
	return s

static func default_tax_policy() -> Dictionary:
	return {"level": "normal", "warTax": false}


static func get_preferred_gift(faction: Dictionary) -> Dictionary:
	var fid := str(faction.get("id", ""))
	var by_id: Dictionary = FACTION_PREFERRED_GIFTS.get("byId", {})
	if by_id.has(fid):
		return (by_id[fid] as Dictionary).duplicate()
	var race := str(faction.get("race", "human"))
	var by_race: Dictionary = FACTION_PREFERRED_GIFTS.get("byRace", {})
	return (by_race.get(race, by_race["human"]) as Dictionary).duplicate()

static func roll(state: Dictionary) -> float:
	state.rngState = (1664525 * int(state.rngState) + 1013904223) & 0xFFFFFFFF
	return state.rngState / 4294967296.0

static func lookup(items: Array, value, key = "id") -> Dictionary:
	for item in items:
		if item[key] == value: return item
	return {}


static func reset_balance_overrides() -> void:
	SEASON_EFFECTS = _BASE_SEASON_EFFECTS.duplicate(true)
	STARTING_RESOURCES = _BASE_STARTING_RESOURCES.duplicate(true)
	RESOURCE_MARKET_PRICES = _BASE_RESOURCE_MARKET_PRICES.duplicate(true)
	RACE_MODIFIERS = _BASE_RACE_MODIFIERS.duplicate(true)
	BUILDING_DEFS = _BASE_BUILDING_DEFS.duplicate(true)
	NODE_YIELDS = _BASE_NODE_YIELDS.duplicate(true)
	UNIT_DEFS = _BASE_UNIT_DEFS.duplicate(true)
	TECH_DEFS = _BASE_TECH_DEFS.duplicate(true)
	RACE_UNIT_VARIANTS = _BASE_RACE_UNIT_VARIANTS.duplicate(true)
	TERRAIN_UNIT_MODIFIERS = _BASE_TERRAIN_UNIT_MODIFIERS.duplicate(true)
	STAGE_DEFS = _BASE_STAGE_DEFS.duplicate(true)
	TAX_LEVELS = _BASE_TAX_LEVELS.duplicate(true)
	_unit_def_cache = {}


static func _merge_balance_dict(
	target: Dictionary,
	incoming: Dictionary,
	path: String,
	warnings: Array,
	allow_new_numeric_keys: bool = false
) -> bool:
	var changed := false
	for k in incoming.keys():
		var key_str := str(k)
		var val: Variant = incoming[k]
		if not target.has(key_str):
			if allow_new_numeric_keys:
				if typeof(val) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(val)):
					target[key_str] = int(val) if typeof(val) == TYPE_INT else float(val)
					changed = true
				else:
					warnings.append("balance.%s.%s 必须是数字，已跳过" % [path, key_str])
			else:
				warnings.append("balance.%s 含未知字段 %s，已跳过" % [path, key_str])
			continue

		var cur: Variant = target[key_str]
		var cur_t := typeof(cur)
		var val_t := typeof(val)
		if cur_t == TYPE_DICTIONARY:
			if val_t != TYPE_DICTIONARY:
				warnings.append("balance.%s.%s 必须是对象，已跳过" % [path, key_str])
				continue
			var allow_sub := key_str in ["cost", "produces", "consumes", "yields", "recruitCost", "upkeepGoods", "effects"] or path == "terrainUnitModifiers"
			if _merge_balance_dict(cur as Dictionary, val as Dictionary, "%s.%s" % [path, key_str], warnings, allow_sub):
				changed = true
		elif cur_t == TYPE_INT:
			if val_t in [TYPE_INT, TYPE_FLOAT] and is_finite(float(val)):
				target[key_str] = int(round(float(val)))
				changed = true
			else:
				warnings.append("balance.%s.%s 必须是整数，已跳过" % [path, key_str])
		elif cur_t == TYPE_FLOAT:
			if val_t in [TYPE_INT, TYPE_FLOAT] and is_finite(float(val)):
				target[key_str] = float(val)
				changed = true
			else:
				warnings.append("balance.%s.%s 必须是数字，已跳过" % [path, key_str])
		elif cur_t == val_t:
			target[key_str] = val.duplicate(true) if val is Array else val
			changed = true
		else:
			warnings.append("balance.%s.%s 类型不匹配，已跳过" % [path, key_str])
	return changed


static func _clamp_balance_tables() -> void:
	for k in STARTING_RESOURCES.keys():
		STARTING_RESOURCES[k] = maxi(0, int(STARTING_RESOURCES[k]))
	for k in RESOURCE_MARKET_PRICES.keys():
		RESOURCE_MARKET_PRICES[k] = maxi(0, int(RESOURCE_MARKET_PRICES[k]))
	for sk in SEASON_EFFECTS.keys():
		var se: Dictionary = SEASON_EFFECTS[sk]
		se["foodMult"] = maxf(0.05, float(se.get("foodMult", 1.0)))
		se["tradeMult"] = maxf(0.05, float(se.get("tradeMult", 1.0)))
		se["supplyCostMult"] = maxf(0.05, float(se.get("supplyCostMult", 1.0)))
		se["mobilityPenalty"] = maxi(0, int(se.get("mobilityPenalty", 0)))
	for bk in BUILDING_DEFS.keys():
		var bd: Dictionary = BUILDING_DEFS[bk]
		bd["months"] = maxi(1, int(bd.get("months", 1)))
		bd["upkeepGold"] = maxi(0, int(bd.get("upkeepGold", 0)))
	for uk in UNIT_DEFS.keys():
		var ud: Dictionary = UNIT_DEFS[uk]
		ud["attack"] = maxi(1, int(ud.get("attack", 1)))
		ud["defense"] = maxi(1, int(ud.get("defense", 1)))
		ud["mobility"] = maxi(1, int(ud.get("mobility", 1)))
	for tk in TECH_DEFS.keys():
		var td: Dictionary = TECH_DEFS[tk]
		td["cost"] = maxi(1, int(td.cost))
		td["tier"] = clampi(int(td.tier), 0, 3)
		if td.page not in TECH_PAGES: td["page"] = _BASE_TECH_DEFS[tk].page
		td["requires"] = td.requires.filter(func(id): return id is String and id != tk and TECH_DEFS.has(id))
	# 指向不存在科技的解锁条件会永远锁死，退回原版设定。
	for pair in [[BUILDING_DEFS, _BASE_BUILDING_DEFS], [UNIT_DEFS, _BASE_UNIT_DEFS]]:
		for key in pair[0]:
			var need := str(pair[0][key].get("requiredTech", ""))
			if not need.is_empty() and not TECH_DEFS.has(need): pair[0][key]["requiredTech"] = pair[1][key].requiredTech
	for rk in RACE_UNIT_VARIANTS.keys():
		for vk in (RACE_UNIT_VARIANTS[rk] as Dictionary).keys():
			var vd: Dictionary = RACE_UNIT_VARIANTS[rk][vk]
			for stat in ["attack", "defense"]:
				if vd.has(stat): vd[stat] = maxi(1, int(vd[stat]))


static func apply_balance_overrides(balance: Dictionary) -> Dictionary:
	reset_balance_overrides()
	if balance.is_empty():
		return { "appliedKeys": [], "warnings": [] }

	var key_map: Dictionary = {
		"resourceMarketPrices": RESOURCE_MARKET_PRICES,
		"RESOURCE_MARKET_PRICES": RESOURCE_MARKET_PRICES,
		"startingResources": STARTING_RESOURCES,
		"STARTING_RESOURCES": STARTING_RESOURCES,
		"seasonEffects": SEASON_EFFECTS,
		"SEASON_EFFECTS": SEASON_EFFECTS,
		"raceModifiers": RACE_MODIFIERS,
		"RACE_MODIFIERS": RACE_MODIFIERS,
		"buildingDefs": BUILDING_DEFS,
		"BUILDING_DEFS": BUILDING_DEFS,
		"nodeYields": NODE_YIELDS,
		"NODE_YIELDS": NODE_YIELDS,
		"unitDefs": UNIT_DEFS,
		"UNIT_DEFS": UNIT_DEFS,
		"techDefs": TECH_DEFS,
		"TECH_DEFS": TECH_DEFS,
		"raceUnitVariants": RACE_UNIT_VARIANTS,
		"RACE_UNIT_VARIANTS": RACE_UNIT_VARIANTS,
		"terrainUnitModifiers": TERRAIN_UNIT_MODIFIERS,
		"TERRAIN_UNIT_MODIFIERS": TERRAIN_UNIT_MODIFIERS,
		"stageDefs": STAGE_DEFS,
		"STAGE_DEFS": STAGE_DEFS,
		"taxLevels": TAX_LEVELS,
		"TAX_LEVELS": TAX_LEVELS,
	}
	var applied_keys: Array = []
	var warnings: Array = []
	for raw_k in balance.keys():
		var k_str := str(raw_k)
		if not key_map.has(k_str):
			warnings.append("balance.%s 为不支持的覆盖键，已跳过" % k_str)
			continue
		var incoming_v: Variant = balance[raw_k]
		if typeof(incoming_v) != TYPE_DICTIONARY:
			warnings.append("balance.%s 必须是 JSON 对象，已跳过" % k_str)
			continue
		var target_dict: Dictionary = key_map[k_str]
		if _merge_balance_dict(target_dict, incoming_v as Dictionary, k_str, warnings, false):
			if not applied_keys.has(k_str):
				applied_keys.append(k_str)
	_clamp_balance_tables()
	_unit_def_cache = {}
	return { "appliedKeys": applied_keys, "warnings": warnings }
