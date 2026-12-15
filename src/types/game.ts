// ============================================================================
// 《黑铁领主：魔法世界》v2.0 大战略桌面版 核心类型契约（Single Source of Truth）
// 1回合=1个月｜无AP限制｜蜂窝六边形世界/地区双层地图｜细分多资源｜5大类6槽可拆建筑
// 8兵种六维军团制｜5阶段进阶与完整帝国统治结构｜AI势力每回合动态演化
// ============================================================================

export type RaceId = 'human' | 'elf' | 'giant' | 'undead';

export type Season = 'spring' | 'summer' | 'autumn' | 'winter';

export type ResourceKey =
  | 'gold'
  | 'food'
  | 'wood'
  | 'stone'
  | 'metal'
  | 'gems'
  | 'magicMaterials'
  | 'herbs'
  | 'tools'
  | 'weapons'
  | 'relics';

export type Resources = Record<ResourceKey, number>;

export type PartialResources = Partial<Resources>;

// ── 五阶段发展与帝国统治 ───────────────────────────────────────────────────────
export type StageId =
  | 'manor_lord'     // 1. 庄园领主（起始）
  | 'regional_lord'  // 2. 地方领主
  | 'duke'           // 3. 大公 / 公爵
  | 'king'           // 4. 国王
  | 'emperor';       // 5. 皇帝（建立帝国，重大节点而非结束）

export type ImperialDecreeId =
  | 'pax_cultivation'   // 垦殖安民令：粮食+20%、人口增长+25%、治安+2/月
  | 'iron_mobilization' // 黑铁总动员：武器+25%、军团攻击+12%、维护金币-10%
  | 'mercantile_charter'// 帝国通商敕令：金币与宝石产出+25%、外交好感+1/月
  | 'arcane_inquisition'// 抑魔肃清令：魔法材料+20%、对抗危机与魔法兵防御+20%
  | 'vassal_levy';      // 诸侯纳贡令：臣属国贡赋+40%、臣属忠诚-2/月

export type GovernorPolicy = 'balanced' | 'tax_focus' | 'growth_focus' | 'frontier_defense';

export interface GovernorAssignment {
  id: string;
  characterId: string;
  districtId: string;
  policy: GovernorPolicy;
  autonomy: number; // 0..100
}

export interface EmpireState {
  established: boolean;
  establishedYear: number | null;
  establishedMonth: number | null;
  empireName: string;
  /** 帝国级行政机构（解锁后降低大规模领土管理惩罚） */
  hasPrivyCouncil: boolean;
  /** 帝国级军团上限加成 */
  imperialLegionCapBonus: number;
  activeDecree: ImperialDecreeId | null;
  governors: GovernorAssignment[];
  /** 已建立帝国后可继续推进世界霸权统一进度 0..100 */
  hegemonyScore: number;
}

// ── 五大类建筑（每区块最多 6 个建筑，可建造、升级、拆除改建） ───────────────────
export type BuildingCategory = 'economy' | 'industry' | 'civic' | 'military' | 'politics';

export type BuildingType =
  // 经济
  | 'farm'
  | 'lumber_camp'
  | 'quarry'
  | 'iron_mine'
  // 工业
  | 'forge'          // 锻造厂（消耗金属产武器）
  | 'workshop'       // 工坊（消耗木材+金属产工具）
  | 'alchemy_lab'    // 炼金室（消耗草药+魔材提产与治疗）
  // 民生
  | 'housing'        // 民居（每座1级每月稳定+5人口并扩容）
  | 'tavern'         // 酒馆（招募将领/官员+少量金币）
  | 'market'         // 市场（交易宝石商品生金）
  // 军事
  | 'barracks'       // 兵营（招募步兵/枪兵/重装）
  | 'archery_range'  // 靶场与马厩（招募弓弩/骑兵）
  | 'city_wall'      // 城墙（提升区块防御与治安）
  | 'arcane_spire'   // 法师塔/种族秘殿（招募魔法兵与种族特兵）
  // 政治
  | 'manor_hall'     // 领主府邸（主建筑）
  | 'council_hall'   // 议事厅（大公/行政前置）
  | 'royal_palace'   // 王宫（国王/帝国行政前置）
  | 'imperial_senate'; // 帝国枢密院（建帝解锁）

export interface BuildingSlot {
  id: string;
  type: BuildingType;
  level: 1 | 2 | 3;
  /** 剩余建设/升级月数，0 表示已投产 */
  monthsLeft: number;
  /** 投产等级（升级期间保留旧级） */
  activeLevel: 0 | 1 | 2 | 3;
}

export interface TerritoryDistrict {
  id: string;
  name: string;
  /** 关联的六边形格子 ID */
  hexId: string;
  kind: 'manor' | 'village' | 'town' | 'fortress' | 'capital';
  /** 单一区块最大支持 6 个建筑 */
  maxBuildings: 6;
  buildings: BuildingSlot[];
  /** 委任总督 ID（帝国/大公阶段可用） */
  governorId: string | null;
}

// ── 蜂窝六边形世界地图与地区地图（美洲式南北大陆 + 中部地峡 + 群岛） ─────────────
export type ContinentZone = 'north_continent' | 'central_isthmus' | 'south_continent' | 'islands' | 'ocean';

export type HexTerrain =
  | 'ocean'
  | 'plains'
  | 'forest'
  | 'hills'
  | 'mountain'
  | 'tundra'
  | 'swamp'
  | 'desert';

export type ResourceNodeType =
  | 'none'
  | 'manor_seat'     // 庄园核心
  | 'village'        // 村庄（产粮食+人口）
  | 'farmland'       // 良田（高粮食）
  | 'forest_grove'   // 密林（木材+草药）
  | 'iron_mine'      // 铁矿场（高金属+石料）
  | 'stone_quarry'   // 采石场（高石料）
  | 'gold_mine'      // 金矿场（直接产金币）
  | 'silver_mine'    // 银矿场（少量产金币+金属）
  | 'mana_crystal'   // 魔晶矿（产魔法材料）
  | 'spice_estate'   // 香料庄园（产宝石商品+金币）
  | 'ancient_ruin'   // 古代遗迹（探索得遗物/魔材）
  | 'fortress'       // 军事要塞（高防+驻军）
  | 'port'           // 港口（金币+宝石贸易）
  | 'city';          // 大型城镇/王都

export interface HexTile {
  id: string; // "q,r"
  q: number;
  r: number;
  name: string;
  zone: ContinentZone;
  terrain: HexTerrain;
  nodeType: ResourceNodeType;
  /** null 表示海洋或无主荒野，'player' 为玩家，其余为 NPC 势力 ID */
  ownerId: string | null;
  /** 是否处于玩家核心地区视野（地区地图优先聚焦） */
  explored: boolean;
  /** 格子常驻守军战力（0 表示无守军） */
  garrisonPower: number;
  /** 是否已被玩家开辟为可建 6 建筑的领地区块 */
  districtId: string | null;
  /** 遗迹是否已被探索 */
  ruinExplored?: boolean;
}

// ── 8 大兵种与六维军团制 ───────────────────────────────────────────────────────
export type UnitType =
  | 'light_infantry' // 轻步兵：均衡、便宜
  | 'heavy_infantry' // 重步兵：克制轻步兵与弓弩兵
  | 'spearman'       // 枪兵：防御反骑，克制骑兵
  | 'cavalry'        // 骑兵：高机动突击与追击
  | 'archer'         // 弓弩兵：远程输出，对步兵有效
  | 'heavy_armor'    // 重装兵：正面突破，高防御、高维护
  | 'mage'           // 魔法兵：远程魔法与辅助
  | 'special';       // 特殊兵种：种族特色（随种族与建筑/阶段解锁）

export type UnitComposition = Record<UnitType, number>;

export interface Legion {
  id: string;
  name: string;
  ownerId: string; // 'player' 或 NPC 势力 ID
  hexId: string;
  isImperial: boolean; // 帝国级军团（高编制上限+属性加成）
  commanderId: string | null;
  units: UnitComposition;
  /** 六维汇总数值（随编制/将领/士气/季节实时重算） */
  size: number;        // 人数（军团规模）
  attack: number;      // 攻击
  defense: number;     // 防御
  mobility: number;    // 机动（决定行动与追击，每月最大移动格数）
  movesLeft: number;   // 本月剩余可移动格数
  morale: number;      // 士气 0..100
  upkeepGold: number;  // 每月金币维护
  upkeepFood: number;  // 每月粮食维护
  upkeepMagic: number; // 每月魔法材料维护（魔法兵/特兵）
}

// ── NPC 势力与外交/臣属体系 ────────────────────────────────────────────────────
export type RelationLevel = 'hostile' | 'tense' | 'neutral' | 'friendly' | 'allied' | 'vassal';

export interface FactionState {
  id: string;
  name: string;
  shortName: string;
  color: string;
  race: RaceId | 'vampire' | 'dragon' | 'goblin' | 'bandit';
  tier: 'tribe' | 'lord' | 'duchy' | 'kingdom' | 'empire';
  leaderName: string;
  personality: 'expansionist' | 'mercantile' | 'defensive' | 'zealot' | 'diplomatic';
  capitalHexId: string;
  alive: boolean;
  relation: RelationLevel;
  opinion: number; // -100..+100
  atWarWithPlayer: boolean;
  hasTradePact: boolean;
  hasAlliance: boolean;
  isVassalOfPlayer: boolean;
  vassalLoyalty: number; // 0..100
  tributeGold: number;
  treasury: number;
  powerRating: number;
  lastMoveNote: string;
}

// ── 人物（将领 / 官员 / 总督） ─────────────────────────────────────────────────
export interface CharacterProfile {
  id: string;
  name: string;
  title: string;
  race: RaceId | 'goblin' | 'vampire';
  role: 'steward' | 'general' | 'engineer' | 'merchant' | 'priest';
  command: number;     // 统率/军事 1..10
  stewardship: number; // 内政 1..10
  diplomacy: number;   // 外交 1..10
  upkeepGold: number;
  hireCostGold: number;
  injuredMonthsLeft: number;
  bio: string;
  trait: string;
}

export interface HeirState {
  registered: boolean;
  name: string;
  title: string;
}

// ── 事件与月度账本 ─────────────────────────────────────────────────────────────
export interface EventChoiceOutcome {
  resourceDelta?: PartialResources;
  civiliansDelta?: number;
  orderDelta?: number;
  moraleDelta?: number;
  reputationDelta?: number;
  factionId?: string;
  opinionDelta?: number;
  assassinationRisk?: number; // 0..1
  grantCharacter?: CharacterProfile;
  summaryText: string;
}

export interface EventChoice {
  id: string;
  label: string;
  hint: string;
  cost?: PartialResources;
  requiresMinArmySize?: number;
  outcome: EventChoiceOutcome;
}

export interface GameEvent {
  id: string;
  category: 'economy' | 'military' | 'politics' | 'diplomacy' | 'empire' | 'world';
  title: string;
  seasonTag: string;
  description: string;
  choices: EventChoice[];
}

export interface TurnLedger {
  turn: number; // 1..N（月度回合）
  year: number;
  month: number; // 1..12
  season: Season;
  income: Resources;
  consumption: Resources;
  net: Resources;
  populationStart: number;
  populationGrowth: number;
  populationEnd: number;
  populationCap: number;
  foodShortage: boolean;
  orderDelta: number;
  actionsTaken: string[];
  worldChanges: string[];
  eventSummaries: string[];
  alerts: string[];
}

export interface ChronicleEntry {
  id: string;
  turn: number;
  year: number;
  month: number;
  season: Season;
  headline: string;
  body: string;
  source: 'deterministic' | 'ai';
  ledger: TurnLedger;
}

export interface AiChroniclerConfig {
  enabled: boolean;
  baseUrl: string;
  apiKey: string;
  model: string;
  styleNote: string;
}

export interface NewGameConfig {
  race: RaceId;
  manorName: string;
  lordName: string;
  registerHeir: boolean;
  heirName: string;
  seed?: number;
}

export type EndingType =
  | 'world_hegemony_victory' // 建立帝国并达成世界霸权（臣服/统一全图核心势力）
  | 'co_governance_victory'  // 共治秩序胜利（与全部存活王国级势力深度结盟且零敌对）
  | 'nameless_defeat'        // 无名（失去全部领地且军团覆灭）
  | 'halt_defeat';           // 停止（领主确认身亡且无合法继承人）

export interface PopulationState {
  civilians: number;
  military: number;
  capacity: number;
  /** 上月人口净增 */
  lastGrowth: number;
  /** 治安 0..100 */
  order: number;
  consecutiveShortageMonths: number;
  consecutiveDeficitMonths: number;
}

export interface GameState {
  version: 2;
  seed: number;
  rngState: number;
  turn: number;   // 第几回合（每月 +1，无硬性 100 回合截断，可畅玩帝国时代）
  year: number;   // 第四纪元 1952 年起
  month: number;  // 1..12，开局 1952年3月（初春）
  season: Season;
  race: RaceId;
  manorName: string;
  lordName: string;
  stage: StageId;
  empire: EmpireState;
  resources: Resources;
  reputation: number; // -100..+100
  heir: HeirState;
  population: PopulationState;
  /** 蜂窝六边形全图（包含世界地图全部格子与地区焦点） */
  hexes: HexTile[];
  /** 玩家已开辟的全部领地区块（初始 2 个：小型庄园 + 附庸村庄，可向外扩张不断增加） */
  districts: TerritoryDistrict[];
  /** 玩家与 NPC 的全部军团 */
  legions: Legion[];
  /** 世界各大 NPC 势力（每回合动态演化） */
  factions: FactionState[];
  roster: CharacterProfile[];
  tavernCandidates: CharacterProfile[];
  pendingEvent: GameEvent | null;
  turnActions: string[];
  lastWorldMoves: string[];
  seenEventIds: string[];
  chronicles: ChronicleEntry[];
  previewLedger: TurnLedger;
  ending: {
    type: EndingType;
    title: string;
    epilogue: string;
    turn: number;
    year: number;
    month: number;
  } | null;
}

export interface SaveSlotSummary {
  slotId: string;
  manorName: string;
  lordName: string;
  race: RaceId;
  stage: StageId;
  turn: number;
  year: number;
  month: number;
  updatedAt: number;
}

// ── 无 AP 限制全指令集 ────────────────────────────────────────────────────────
export type PlayerAction =
  // 领地区块与建筑（建造/升级/拆除改建/向外开辟新区块）
  | { type: 'BUILD_BUILDING'; districtId: string; buildingType: BuildingType }
  | { type: 'UPGRADE_BUILDING'; districtId: string; buildingId: string }
  | { type: 'DEMOLISH_BUILDING'; districtId: string; buildingId: string }
  | { type: 'EXPAND_DISTRICT'; hexId: string; name?: string }
  // 军团编制、将领与六边形地图征战
  | { type: 'CREATE_LEGION'; name: string; hexId: string; isImperial?: boolean }
  | { type: 'RECRUIT_UNITS'; legionId: string; unitType: UnitType; count: number }
  | { type: 'DISBAND_UNITS'; legionId: string; unitType: UnitType; count: number }
  | { type: 'ASSIGN_COMMANDER'; legionId: string; characterId: string | null }
  | { type: 'MOVE_OR_ATTACK_LEGION'; legionId: string; targetHexId: string }
  // 人物与继承
  | { type: 'HIRE_CHARACTER'; characterId: string }
  | { type: 'REGISTER_HEIR'; name: string; title: string }
  // 五阶段晋升与帝国统治机构
  | { type: 'ADVANCE_STAGE'; empireName?: string }
  | { type: 'SET_IMPERIAL_DECREE'; decree: ImperialDecreeId | null }
  | { type: 'ASSIGN_GOVERNOR'; districtId: string; characterId: string | null; policy?: GovernorPolicy }
  | { type: 'BUILD_PRIVY_COUNCIL' }
  | { type: 'VASSAL_ACTION'; factionId: string; mode: 'pacify' | 'levy_troops' | 'integrate' }
  // 外交博弈
  | { type: 'DIPLOMACY_ACTION'; factionId: string; kind: 'improve' | 'trade' | 'alliance' | 'demand_vassal' | 'declare_war' | 'make_peace' }
  // 市场交易（自由变现/采购紧缺物资）
  | { type: 'MARKET_TRADE'; resource: Exclude<ResourceKey, 'gold' | 'relics'>; mode: 'buy' | 'sell'; amount: number }
  // 事件决断与月度推进
  | { type: 'RESOLVE_EVENT'; choiceId: string }
  | { type: 'END_MONTH' };

export interface ActionResult {
  ok: boolean;
  error?: string;
  state: GameState;
  notice?: string;
}

declare global {
  interface Window {
    ironLordAPI?: {
      isElectron: true;
      listSaves: () => Promise<Array<{ slotId: string; raw: string; updatedAt: number }>>;
      writeSave: (slotId: string, rawJson: string) => Promise<{ ok: boolean }>;
      readSave: (slotId: string) => Promise<{ ok: boolean; raw: string | null }>;
      deleteSave: (slotId: string) => Promise<{ ok: boolean }>;
      completeAi: (payload: {
        baseUrl: string;
        apiKey: string;
        model: string;
        systemPrompt: string;
        userPrompt: string;
        temperature?: number;
        maxTokens?: number;
      }) => Promise<{ ok: boolean; text?: string; error?: string }>;
    };
  }
}
