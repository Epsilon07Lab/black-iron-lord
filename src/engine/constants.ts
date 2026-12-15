import type {
  BuildingCategory,
  BuildingType,
  ImperialDecreeId,
  PartialResources,
  RaceId,
  Resources,
  ResourceNodeType,
  Season,
  StageId,
  UnitType,
} from '../types/game';

export function getSeasonByMonth(month: number): Season {
  if (!Number.isInteger(month) || month < 1 || month > 12) throw new RangeError('月份应为1至12');
  return month < 3 || month === 12 ? 'winter' : month < 6 ? 'spring' : month < 9 ? 'summer' : 'autumn';
}
export const SEASON_EFFECTS = {
  spring: {
    name: '春',
    foodMult: 1.15,
    buildSpeedBonus: 0,
    tradeMult: 1,
    mobilityPenalty: 0,
    supplyCostMult: 1,
    summary: '耕种兴作，粮食增加15%',
  },
  summer: {
    name: '夏',
    foodMult: 1.1,
    buildSpeedBonus: 0,
    tradeMult: 1.05,
    mobilityPenalty: 0,
    supplyCostMult: 1,
    summary: '盛夏畅行，贸易增加5%',
  },
  autumn: {
    name: '秋',
    foodMult: 1.35,
    buildSpeedBonus: 0,
    tradeMult: 1.15,
    mobilityPenalty: 0,
    supplyCostMult: 1,
    summary: '秋收丰稔，粮食增加35%，贸易增加15%',
  },
  winter: {
    name: '冬',
    foodMult: 0.65,
    buildSpeedBonus: 0,
    tradeMult: 1,
    mobilityPenalty: 1,
    supplyCostMult: 1.35,
    summary: '严冬难战，机动减少1，补给增加35%',
  },
};
export const EMPTY_RESOURCES: Resources = {
  gold: 0,
  food: 0,
  wood: 0,
  stone: 0,
  metal: 0,
  gems: 0,
  magicMaterials: 0,
  herbs: 0,
  tools: 0,
  weapons: 0,
  relics: 0,
};
export const RESOURCE_MARKET_PRICES: Resources = {
  gold: 1,
  food: 2,
  wood: 3,
  stone: 3,
  metal: 5,
  gems: 12,
  magicMaterials: 10,
  herbs: 4,
  tools: 9,
  weapons: 10,
  relics: 0,
};
export const RACE_MODIFIERS: Record<
  RaceId,
  {
    trade: number;
    forest: number;
    mining: number;
    attack: number;
    defense: number;
    archery: number;
    magic: number;
    food: number;
    pay: number;
  }
> = {
  human: { trade: 1.2, forest: 1, mining: 1, attack: 1, defense: 1, archery: 1, magic: 1, food: 1, pay: 1 },
  elf: { trade: 1, forest: 1.3, mining: 1, attack: 1, defense: 1, archery: 1.3, magic: 1.25, food: 1, pay: 1 },
  giant: {
    trade: 1,
    forest: 1,
    mining: 1.4,
    attack: 1.45,
    defense: 1.45,
    archery: 1,
    magic: 1,
    food: 1.4,
    pay: 1,
  },
  undead: { trade: 1, forest: 1, mining: 1, attack: 1, defense: 1, archery: 1, magic: 1, food: 0, pay: 0.6 },
};
interface BuildingDef {
  type: BuildingType;
  category: BuildingCategory;
  name: string;
  cost: PartialResources;
  upgradeMult2: number;
  upgradeMult3: number;
  months: number;
  upkeepGold: number;
  produces: PartialResources;
  consumes?: PartialResources;
  popCapBonus: number;
  popGrowthPerMonth: number;
  defenseBonus: number;
  requiredStage: StageId;
  requiredBuilding?: BuildingType;
  requiresEmpire?: boolean;
  uniquePerDistrict?: boolean;
  shortEffect: string;
}
function building(
  type: BuildingType,
  category: BuildingCategory,
  name: string,
  cost: PartialResources,
  produces: PartialResources,
  shortEffect: string,
  opts: Partial<BuildingDef> = {},
): BuildingDef {
  return {
    type,
    category,
    name,
    cost,
    produces,
    shortEffect,
    upgradeMult2: 1.5,
    upgradeMult3: 2,
    months: 1,
    upkeepGold: 2,
    popCapBonus: 0,
    popGrowthPerMonth: 0,
    defenseBonus: 0,
    requiredStage: 'manor_lord',
    ...opts,
  };
}
export const HOUSING_LEVELS = [
  { cap: 0, growth: 0 },
  { cap: 40, growth: 5 },
  { cap: 75, growth: 9 },
  { cap: 120, growth: 14 },
];
export const BUILDING_DEFS: Record<BuildingType, BuildingDef> = {
  farm: building('farm', 'economy', '农场', { gold: 20, wood: 10, stone: 4 }, { food: 40 }, '受季节影响产粮'),
  lumber_camp: building(
    'lumber_camp',
    'economy',
    '伐木场',
    { gold: 20, wood: 6 },
    { wood: 18, herbs: 2 },
    '采木与草药',
  ),
  quarry: building('quarry', 'economy', '采石场', { gold: 24, wood: 12 }, { stone: 16 }, '开采石料'),
  iron_mine: building(
    'iron_mine',
    'economy',
    '矿场',
    { gold: 35, wood: 14, stone: 10 },
    { metal: 10, stone: 3 },
    '冶炼金属',
  ),
  forge: building(
    'forge',
    'industry',
    '锻造厂',
    { gold: 40, wood: 12, stone: 16, metal: 6 },
    { weapons: 6 },
    '金属锻造武器',
    { consumes: { metal: 5 }, upkeepGold: 4 },
  ),
  workshop: building(
    'workshop',
    'industry',
    '工坊',
    { gold: 32, wood: 14, stone: 6, metal: 4 },
    { tools: 5 },
    '木材与金属制工具',
    { consumes: { wood: 5, metal: 3 } },
  ),
  alchemy_lab: building(
    'alchemy_lab',
    'industry',
    '炼金室',
    { gold: 50, wood: 10, stone: 10, magicMaterials: 4, herbs: 6 },
    { gold: 28 },
    '炼药获金，恢复士气、增强魔能',
    { consumes: { herbs: 4, magicMaterials: 2 }, upkeepGold: 4 },
  ),
  housing: building(
    'housing',
    'civic',
    '民居',
    { gold: 16, wood: 10, stone: 6 },
    {},
    '每月增员5/9/14，扩容40/75/120',
    { popCapBonus: 40, popGrowthPerMonth: 5, upkeepGold: 1 },
  ),
  tavern: building('tavern', 'civic', '酒馆', { gold: 28, wood: 14, stone: 6 }, { gold: 10 }, '延揽人才', {
    uniquePerDistrict: true,
  }),
  market: building('market', 'civic', '市场', { gold: 35, wood: 12, stone: 10 }, { gold: 36 }, '出售宝石商品', {
    consumes: { gems: 2 },
  }),
  barracks: building(
    'barracks',
    'military',
    '兵营',
    { gold: 30, wood: 16, stone: 8 },
    {},
    '训练步兵、枪兵与重装兵',
    { defenseBonus: 8, uniquePerDistrict: true },
  ),
  archery_range: building(
    'archery_range',
    'military',
    '靶场与马厩',
    { gold: 36, wood: 18, stone: 6 },
    {},
    '训练弓弩兵、骑兵',
    { uniquePerDistrict: true },
  ),
  city_wall: building('city_wall', 'military', '城墙', { gold: 50, wood: 12, stone: 35 }, {}, '加强防御和治安', {
    defenseBonus: 85,
    months: 2,
    uniquePerDistrict: true,
  }),
  arcane_spire: building(
    'arcane_spire',
    'military',
    '法师塔',
    { gold: 80, stone: 28, magicMaterials: 10 },
    {},
    '训练魔法兵与种族特兵',
    { requiredStage: 'regional_lord', months: 2, defenseBonus: 25, uniquePerDistrict: true },
  ),
  manor_hall: building(
    'manor_hall',
    'politics',
    '领主府邸',
    { gold: 65, wood: 30, stone: 24 },
    { gold: 25 },
    '征税、招募轻步兵',
    { popCapBonus: 100, defenseBonus: 25, uniquePerDistrict: true },
  ),
  council_hall: building(
    'council_hall',
    'politics',
    '议事厅',
    { gold: 100, wood: 35, stone: 35 },
    { gold: 22 },
    '建立公国行政体系',
    { requiredStage: 'regional_lord', months: 2, uniquePerDistrict: true },
  ),
  royal_palace: building(
    'royal_palace',
    'politics',
    '王宫',
    { gold: 200, wood: 50, stone: 70, metal: 20 },
    { gold: 50 },
    '确立王都',
    { requiredStage: 'duke', requiredBuilding: 'council_hall', months: 3, uniquePerDistrict: true },
  ),
  imperial_senate: building(
    'imperial_senate',
    'politics',
    '帝国枢密院',
    { gold: 300, wood: 60, stone: 80, metal: 30 },
    { gold: 60 },
    '减免辽阔疆域的行政开支',
    { requiredStage: 'emperor', requiresEmpire: true, months: 3, uniquePerDistrict: true },
  ),
};

function node(name: string, yields: PartialResources, baseGarrison = 0, canExpandDistrict = true) {
  return { name, yields, baseGarrison, canExpandDistrict };
}
export const NODE_YIELD_DEFS: Record<ResourceNodeType, ReturnType<typeof node>> = {
  none: node('荒野', {}, 0, false),
  manor_seat: node('庄园', { gold: 14, wood: 6, stone: 5 }),
  village: node('村庄', { food: 24, gold: 6 }, 12),
  farmland: node('良田', { food: 48 }),
  forest_grove: node('密林', { wood: 24, herbs: 6 }),
  iron_mine: node('铁矿场', { metal: 16, stone: 6 }, 25),
  stone_quarry: node('采石场', { stone: 24 }),
  gold_mine: node('金矿场', { gold: 42 }, 40),
  silver_mine: node('银矿场', { gold: 18, metal: 5 }, 18),
  mana_crystal: node('魔晶矿', { magicMaterials: 10 }, 32),
  spice_estate: node('香料庄园', { gems: 5, gold: 10 }, 15),
  ancient_ruin: node('古代遗迹', {}, 30),
  fortress: node('军事要塞', {}, 110),
  port: node('港口', { gold: 26, gems: 4 }, 40),
  city: node('王都', { gold: 38, food: 22, gems: 2 }, 80),
};
interface UnitDef {
  type: UnitType;
  name: string;
  attack: number;
  defense: number;
  mobility: number;
  upkeepGold: number;
  upkeepFood: number;
  upkeepMagic: number;
  recruitCost: PartialResources;
  counters: UnitType[];
  counteredBy: UnitType[];
  requiredBuilding: BuildingType;
  requiredStage: StageId;
}
function unit(
  type: UnitType,
  name: string,
  attack: number,
  defense: number,
  mobility: number,
  upkeepGold: number,
  upkeepFood: number,
  upkeepMagic: number,
  recruitCost: PartialResources,
  counters: UnitType[],
  requiredBuilding: BuildingType,
  requiredStage: StageId = 'manor_lord',
): UnitDef {
  return {
    type,
    name,
    attack,
    defense,
    mobility,
    upkeepGold,
    upkeepFood,
    upkeepMagic,
    recruitCost,
    counters,
    counteredBy: [],
    requiredBuilding,
    requiredStage,
  };
}
export const UNIT_DEFS: Record<UnitType, UnitDef> = {
  light_infantry: unit('light_infantry', '轻步兵', 3, 3, 3, 0.2, 0.2, 0, { gold: 2, food: 1 }, [], 'manor_hall'),
  heavy_infantry: unit(
    'heavy_infantry',
    '重步兵',
    5,
    6,
    2,
    0.35,
    0.25,
    0,
    { gold: 4, weapons: 1 },
    ['light_infantry', 'archer'],
    'barracks',
  ),
  spearman: unit('spearman', '枪兵', 3, 5, 2, 0.25, 0.2, 0, { gold: 3, wood: 1 }, ['cavalry'], 'barracks'),
  cavalry: unit(
    'cavalry',
    '骑兵',
    6,
    4,
    4,
    0.5,
    0.4,
    0,
    { gold: 6, weapons: 1 },
    ['archer', 'mage'],
    'archery_range',
    'regional_lord',
  ),
  archer: unit(
    'archer',
    '弓弩兵',
    5,
    2,
    3,
    0.25,
    0.2,
    0,
    { gold: 3, wood: 1 },
    ['light_infantry', 'spearman'],
    'archery_range',
  ),
  heavy_armor: unit(
    'heavy_armor',
    '重装兵',
    8,
    9,
    1,
    0.75,
    0.45,
    0,
    { gold: 8, metal: 2, weapons: 2 },
    ['heavy_infantry', 'spearman'],
    'barracks',
    'duke',
  ),
  mage: unit(
    'mage',
    '魔法兵',
    10,
    2,
    2,
    0.6,
    0.2,
    0.15,
    { gold: 8, magicMaterials: 2 },
    ['heavy_armor'],
    'arcane_spire',
    'regional_lord',
  ),
  special: unit(
    'special',
    '种族近卫',
    11,
    8,
    3,
    0.85,
    0.3,
    0.2,
    { gold: 12, magicMaterials: 2, weapons: 2 },
    ['mage', 'heavy_infantry'],
    'arcane_spire',
    'duke',
  ),
};
for (const def of Object.values(UNIT_DEFS))
  for (const target of def.counters) UNIT_DEFS[target].counteredBy.push(def.type);

interface StageDef {
  id: StageId;
  title: string;
  order: number;
  maxLegions: number;
  maxDistricts: number;
  nextRequirements?: {
    minHexes: number;
    minDistricts: number;
    minGoldIncome: number;
    minArmySize: number;
    requiredBuilding?: BuildingType;
    minReputation?: number;
    minAlliesOrVassals?: number;
  };
}
export const STAGE_DEFS: Record<StageId, StageDef> = {
  manor_lord: {
    id: 'manor_lord',
    title: '庄园领主',
    order: 1,
    maxLegions: 2,
    maxDistricts: 3,
    nextRequirements: { minHexes: 4, minDistricts: 3, minGoldIncome: 0, minArmySize: 60 },
  },
  regional_lord: {
    id: 'regional_lord',
    title: '地方领主',
    order: 2,
    maxLegions: 4,
    maxDistricts: 5,
    nextRequirements: {
      minHexes: 8,
      minDistricts: 4,
      minGoldIncome: 0,
      minArmySize: 160,
      requiredBuilding: 'council_hall',
    },
  },
  duke: {
    id: 'duke',
    title: '大公',
    order: 3,
    maxLegions: 6,
    maxDistricts: 7,
    nextRequirements: {
      minHexes: 14,
      minDistricts: 6,
      minGoldIncome: 0,
      minArmySize: 320,
      requiredBuilding: 'royal_palace',
      minReputation: 10,
    },
  },
  king: {
    id: 'king',
    title: '国王',
    order: 4,
    maxLegions: 9,
    maxDistricts: 10,
    nextRequirements: {
      minHexes: 22,
      minDistricts: 8,
      minGoldIncome: 180,
      minArmySize: 550,
      requiredBuilding: 'royal_palace',
      minReputation: 30,
      minAlliesOrVassals: 1,
    },
  },
  emperor: { id: 'emperor', title: '皇帝', order: 5, maxLegions: 12, maxDistricts: 100 },
};
export const IMPERIAL_DECREES: Record<ImperialDecreeId, { id: ImperialDecreeId; name: string; summary: string }> =
  {
    pax_cultivation: { id: 'pax_cultivation', name: '垦殖安民令', summary: '粮食+20%，增长+25%，治安+2/月' },
    iron_mobilization: {
      id: 'iron_mobilization',
      name: '黑铁总动员',
      summary: '武器+25%，军团攻击+12%，军饷-10%',
    },
    mercantile_charter: {
      id: 'mercantile_charter',
      name: '帝国通商敕令',
      summary: '金币与宝石+25%，外交好感+1/月',
    },
    arcane_inquisition: {
      id: 'arcane_inquisition',
      name: '抑魔肃清令',
      summary: '魔材+20%，抵御危机与魔法兵防御+20%',
    },
    vassal_levy: { id: 'vassal_levy', name: '诸侯纳贡令', summary: '贡赋+40%，臣属忠诚-2/月' },
  };
