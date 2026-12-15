// ============================================================================
// 《黑铁领主：魔法世界》v2.0 大世界世界观文案库
// 严格对齐 战略经营世界书_产出/（第四纪元 1952 年起·黑铁时代）
// 以及 src/types/game.ts v2.0 类型契约
// ============================================================================

import type {
  BuildingCategory,
  ContinentZone,
  HexTerrain,
  RaceId,
  RelationLevel,
  ResourceKey,
  ResourceNodeType,
  Season,
  StageId,
  UnitType,
} from '../types/game';

export interface RaceLore {
  id: RaceId;
  name: string;
  subtitle: string;
  summary: string;
  strengths: string[];
  weaknesses: string[];
  defaultManor: string;
  defaultLord: string;
  defaultHeir: string;
  specialUnitName: string;
  specialUnitDesc: string;
}

export const RACE_LORE: Record<RaceId, RaceLore> = {
  human: {
    id: 'human',
    name: '人类',
    subtitle: '圣格里恩的封建子民 · 黑铁工业的先驱',
    summary:
      '人类寿命短暂却善建制度，聚居圣格里恩东南平原与沿海城邦。从以续亚的秩序之塔到弗利茨的飞艇工坊，他们以栓动步枪、抑魔矿石与加兰语行政体系把第四纪元推入黑铁时代；农商工税均衡，兵种与制度兼容并蓄，唯独血肉之躯难敌长寿种族的积累。',
    strengths: [
      '全岗位劳效均衡，拓荒、补员与填补新建区块最快',
      '商业收益 +15%，农商工税底盘稳固',
      '兵种树最全，最擅规模列装栓动步枪、猎魔武装与禁魔护甲',
    ],
    weaknesses: [
      '个体寿命与体魄平庸，核心名臣易衰老更替',
      '正面肉搏巨兽种族战损偏高，需借工业与外交换取优势',
    ],
    defaultManor: '灰杉庄园',
    defaultLord: '阿德里安',
    defaultHeir: '埃德蒙',
    specialUnitName: '黑铁线列步枪团',
    specialUnitDesc:
      '列装栓动步枪与抑魔弹头的近代线列步兵团，齐射火力冠绝北陆；据守要塞或结成横阵时，足以令重甲与施法者止步。',
  },
  elf: {
    id: 'elf',
    name: '精灵',
    subtitle: '精灵之森的月影守望者 · 长寿精锐与自然魔法',
    summary:
      '精灵之森不临海，以长老院与树精共生维系千年林海；海雅娜的永恒古树、晨露城的草药温室与月坠湖的水镜回廊，皆是圣加兰黄昏后残存的自然奇迹。精灵繁衍极慢，却拥有漫长寿命与精锐弓手、战争古树；农林、草药与魔导岗位劳效卓绝，森林地形中单兵战力冠绝诸族，唯重工与火器薄弱。',
    strengths: [
      '农林、草药与魔导岗位劳效 1.35，其余岗位 1.15',
      '寿命约 450 年，单兵战力 1.35，森林地形额外 +25%',
      '战争古树与月影秘术可构筑低损森林防线',
    ],
    weaknesses: [
      '人口增长缓慢，经不起消耗战',
      '无出海口、轻重工业薄弱，开阔平原惧空艇炮火与重甲冲锋',
      '与凯里亚巨人有领土血仇，外交破冰成本极高',
    ],
    defaultManor: '晨露庄园',
    defaultLord: '瑟兰妮尔·月语',
    defaultHeir: '艾拉瑞尔·月语',
    specialUnitName: '战争古树',
    specialUnitDesc:
      '由树精与古木共生唤醒的活体战争堡垒，根须缠足、枝干为盾，可在森林与丘陵中缓缓推进，承受炮火并碾碎步阵。',
  },
  giant: {
    id: 'giant',
    name: '巨人',
    subtitle: '凯里亚冰原的泰坦后裔 · 少而强的重工霸主',
    summary:
      '凯里亚帝国盘踞北部寒岭，冰霜议会以强者为尊，泰坦巨人战士与泰坦傀儡令北陆诸国不敢北望。巨人身高四米、寿逾两百载，矿林、工业与重锻劳效三倍于人，粮耗却高达 2.5 倍；人口稀少、补员昂贵，若能以采矿与重锻撑起黑铁军备，少量巨人战士便足以撕开常备步阵。',
    strengths: [
      '矿、林、工业与重锻劳效 3.0，重工产能冠绝大陆',
      '单兵战力 4.0，免极寒损耗，少量战士即可破常备步阵',
      '矿业与工业组合物资额外 +30%，寒铁与巨人红酒利厚',
    ],
    weaknesses: [
      '纯巨人容量仅 25%，增长 0.5%/季，征募补员成本三倍',
      '粮耗 2.5 倍且农商平庸，缺粮与远征补给压力大',
      '极端排外易招联合封锁，连败可能引发氏族夺权',
    ],
    defaultManor: '霜锤庄园',
    defaultLord: '卡萨尔·霜锤',
    defaultHeir: '托尔格林·霜锤',
    specialUnitName: '泰坦巨人战士',
    specialUnitDesc:
      '身披寒铁重甲、手持攻城巨锤的巨人精锐，冲阵时如移动山岳；少量便可撕开步阵、徒手破城，却不耐久战与缺粮之苦。',
  },
  undead: {
    id: 'undead',
    name: '亡灵',
    subtitle: '高地王国的生死共处者 · 免粮不死的死灵军团',
    summary:
      '南大陆西部高原的高地王国由亡灵贵族封建统治，诺瑟理的离去之地生者集市与亡灵塔并立，苍白之手军团免粮且难溃散。普通亡灵不食五谷、劳效 0.7，战后可取阵亡者转化兵员；然而自然增长为零，必须依托墓园与魂火补充人口，且畏惧成建制光耀净化。',
    strengths: [
      '全员免粮，亡灵兵常规军费再减 40%',
      '免疫常规士气崩溃、中毒与疲劳，战后可转化阵亡者补充兵员',
      '高阶亡灵具神圣反抗，受光耀伤害时反噬来源双倍暗蚀',
    ],
    weaknesses: [
      '自然增长为零，须靠转化墓园、魂石与战后收割补充人口',
      '普通亡灵劳效 0.7、战力 0.7，受光耀与净化伤害 +50%',
      '外交受文化偏见排斥，死灵主将阵亡则低阶亡灵战力腰斩',
    ],
    defaultManor: '寂语庄园',
    defaultLord: '莫德雷德·艾格斯',
    defaultHeir: '奈瑟斯·灰烬',
    specialUnitName: '苍白之手',
    specialUnitDesc:
      '高地王国的王牌死灵军团，白骨骑士与高阶亡灵结阵而行，免疫常规士气崩溃；只要主将尚在，便能在箭雨与炮火中持续推进。',
  },
};

export const RESOURCE_LORE: Record<
  ResourceKey,
  {
    name: string;
    shortName: string;
    unit: string;
    category: 'currency' | 'basic' | 'industrial' | 'special';
    desc: string;
  }
> = {
  gold: {
    name: '金币',
    shortName: '金',
    unit: '枚',
    category: 'currency',
    desc: '黑铁时代的硬通货，用于建设、征募、雇佣、市场采购与维持军饷。',
  },
  food: {
    name: '粮食',
    shortName: '粮',
    unit: '石',
    category: 'basic',
    desc: '领民与军团的口粮，春耕秋收各有增幅，严冬与缺粮将直接动摇治安与人口。',
  },
  wood: {
    name: '木材',
    shortName: '木',
    unit: '方',
    category: 'basic',
    desc: '营造屋舍、工坊与城防的基础材料，密林与伐木建筑可稳定供给。',
  },
  stone: {
    name: '石料',
    shortName: '石',
    unit: '方',
    category: 'basic',
    desc: '砌筑城墙、府邸与要塞的基石，采石场与山地矿脉出产最丰。',
  },
  metal: {
    name: '金属',
    shortName: '铁',
    unit: '锭',
    category: 'industrial',
    desc: '铁矿与银矿冶炼所得的铁、铜与寒铁，是锻造厂生产武器与重甲的根本。',
  },
  gems: {
    name: '宝石',
    shortName: '宝',
    unit: '颗',
    category: 'special',
    desc: '香料庄园、港口与市场流通的贵重商品，可换取重金并支撑跨海贸易。',
  },
  magicMaterials: {
    name: '魔法材料',
    shortName: '魔材',
    unit: '份',
    category: 'special',
    desc: '魔晶矿与秘境所得的精纯魔能结晶，用于法师塔、魔法兵军团与炼金室。',
  },
  herbs: {
    name: '草药',
    shortName: '药',
    unit: '捆',
    category: 'special',
    desc: '密林与草药田采集的药草，炼金室借此提产药剂并调养伤者。',
  },
  tools: {
    name: '工具',
    shortName: '具',
    unit: '套',
    category: 'industrial',
    desc: '工坊打磨的工匠器具，可提升矿林采集与营建效率，亦是开辟新区的必备。',
  },
  weapons: {
    name: '武器',
    shortName: '兵',
    unit: '批',
    category: 'industrial',
    desc: '锻造厂出产的枪械、弩机与寒铁兵器，用于征募、换装与军团出征。',
  },
  relics: {
    name: '古代遗物',
    shortName: '遗',
    unit: '件',
    category: 'special',
    desc: '圣加兰与古艾格斯时代遗留的奇物，可换取列强敬意、镇压邪祟或稳固帝国霸权。',
  },
};

export const SEASON_LABELS: Record<Season, string> = {
  spring: '春',
  summer: '夏',
  autumn: '秋',
  winter: '冬',
};

export const MONTH_LABELS: Record<number, string> = {
  1: '一月·凛冬',
  2: '二月·残冬',
  3: '三月·初春',
  4: '四月·仲春',
  5: '五月·暮春',
  6: '六月·初夏',
  7: '七月·盛夏',
  8: '八月·季夏',
  9: '九月·金秋',
  10: '十月·深秋',
  11: '十一月·初冬',
  12: '十二月·严冬',
};

export const STAGE_LORE: Record<
  StageId,
  { title: string; badge: string; desc: string; unlocks: string[] }
> = {
  manor_lord: {
    title: '庄园领主',
    badge: 'I',
    desc: '守着一处庄园与一座附庸村庄，在列强夹缝间开垦荒地、收拢流民、探索近郊资源点，迈出黑铁时代的第一步。',
    unlocks: [
      '庄园与村庄基础区块建设',
      '农田、伐木场、采石场与铁矿等基础资源点经营',
      '酒馆招募与小型私人武装编制',
      '周边无主资源点的探索与占领',
    ],
  },
  regional_lord: {
    title: '地方领主',
    badge: 'II',
    desc: '辖下已有多个村庄、矿场与贸易点，拥有独立军团与地方行政，开始在地方诸侯与王国官吏之间周旋博弈。',
    unlocks: [
      '议事厅与地方行政机构',
      '炼金室、法师塔等进阶建筑',
      '多军团编制与军团将领委任',
      '与地方诸侯、商会的通商与外交',
    ],
  },
  duke: {
    title: '大公 / 公爵',
    badge: 'III',
    desc: '坐拥多座城镇与要塞，建立完整行政体系，可与国家级势力分庭抗礼，并以联姻、会盟与兵威号令一方诸侯。',
    unlocks: [
      '王宫建设前置与公爵级行政体系',
      '多城镇、要塞与资源点的统筹治理',
      '高级兵种、重装军团与大型会战',
      '与列强及诸侯的会盟、联姻与博弈',
    ],
  },
  king: {
    title: '国王',
    badge: 'IV',
    desc: '正式建立独立王国，定都称制，拥有国家军队与完整外交权；既可守王国旧制，也可积蓄力量迈向帝国。',
    unlocks: [
      '王宫与王国级行政体系',
      '独立国家军队与完整外交宣战权',
      '王国级盟友、条约与诸侯册封',
      '建立帝国的资格与前置条件',
    ],
  },
  emperor: {
    title: '皇帝',
    badge: 'V',
    desc: '超越王国的真正统治结构：以枢密院总揽国政，以总督治理广土，以臣属国纳贡输血，以帝国军团与帝国法令推进世界霸权。',
    unlocks: [
      '帝国枢密院等帝国级行政机构',
      '总督委任与地方自治',
      '臣属国管理与纳贡博弈',
      '帝国级军团编制与五项帝国法令',
      '世界霸权外交与统一进度',
    ],
  },
};

export const BUILDING_CATEGORY_LABELS: Record<BuildingCategory, string> = {
  economy: '经济',
  industry: '工业',
  civic: '民生',
  military: '军事',
  politics: '政治',
};

export const CONTINENT_LABELS: Record<ContinentZone, string> = {
  north_continent: '北大陆',
  central_isthmus: '中部地峡',
  south_continent: '南大陆',
  islands: '安纳拉群岛',
  ocean: '五海',
};

export const TERRAIN_LABELS: Record<HexTerrain, string> = {
  ocean: '海洋',
  plains: '平原',
  forest: '森林',
  hills: '丘陵',
  mountain: '山脉',
  tundra: '冻原',
  swamp: '沼泽',
  desert: '荒漠',
};

export const NODE_LORE: Record<ResourceNodeType, { name: string; flavor: string }> = {
  none: {
    name: '无主荒野',
    flavor: '未经勘明的荒野与海疆，唯有风、野兽与旧日传说在此留下足迹。',
  },
  manor_seat: {
    name: '庄园核心',
    flavor: '石墙与尖顶围起的领主府邸，炉火、粮仓与旗帜在此扎根，是一方基业的起点。',
  },
  village: {
    name: '村庄',
    flavor: '炊烟与鸡鸣聚成的村落，耕田纳粮、生育人口，是领地最朴素的根脉。',
  },
  farmland: {
    name: '良田',
    flavor: '黑土肥沃、沟渠纵横的成片田地，春种秋收，一季丰年可养活一整个庄园。',
  },
  forest_grove: {
    name: '密林',
    flavor: '古木参天的密林深处，既有上好的栋梁之材，也藏着草药、猎场与林间精怪的低语。',
  },
  iron_mine: {
    name: '铁矿场',
    flavor: '裸露在外的暗红矿脉，炉火一燃便化为寒铁与刀剑；谁握住铁矿，谁便握住黑铁时代的脊梁。',
  },
  stone_quarry: {
    name: '采石场',
    flavor: '层理分明的灰白岩壁，凿出的条石将垒成城墙、要塞与王宫的基座。',
  },
  gold_mine: {
    name: '金矿场',
    flavor: '溪床与岩缝间闪烁的砂金，直接铸成金币流入金库，也最容易引来贪婪的目光。',
  },
  silver_mine: {
    name: '银矿场',
    flavor: '银脉与铅铁伴生，既出白银通货，也供少量金属；矿道幽深，常藏意外之喜与隐患。',
  },
  mana_crystal: {
    name: '魔晶矿',
    flavor: '冷却的岩层里生长着湛蓝魔晶，是法师塔、炼金室与魔法兵军团的命脉所在。',
  },
  spice_estate: {
    name: '香料庄园',
    flavor: '海风与暖阳滋养的香料种植园，豆蔻、胡椒与香脂由此装船，换来宝石与金币的厚利。',
  },
  ancient_ruin: {
    name: '古代遗迹',
    flavor: '被藤蔓与流沙掩埋的圣加兰或古艾格斯遗迹，符文石门后沉睡着遗物、秘法与不欢迎访客的守卫。',
  },
  fortress: {
    name: '军事要塞',
    flavor: '扼守要道的石砌堡垒，箭楼与炮位俯瞰四野，是驻军、屯粮与威慑边境的钉子。',
  },
  port: {
    name: '港口',
    flavor: '桅杆林立的港湾，吞吐南北跨洋商船与香料宝石，既是财富之门，也是五海势力的角力场。',
  },
  city: {
    name: '大型城镇 / 王都',
    flavor: '街巷纵横、钟楼高耸的城镇，百业辐辏、人烟阜盛；王都更是一国权柄与荣耀的象征。',
  },
};

export const UNIT_LORE: Record<UnitType, { name: string; role: string; desc: string }> = {
  light_infantry: {
    name: '轻步兵',
    role: '基础作战',
    desc: '装备轻便、训练成军迅速的基础步卒，攻守均衡且维护低廉，是军团规模与战线的骨架。',
  },
  heavy_infantry: {
    name: '重步兵',
    role: '强化战力',
    desc: '披挂重甲与鸢盾的正面步卒，结阵推进时压制轻步兵与弓弩兵，但机动迟缓、维护不菲。',
  },
  spearman: {
    name: '枪兵',
    role: '防御反骑',
    desc: '长枪如林、专破骑阵的防御兵种，据守隘口或依托城防时可令骑兵折戟，却惧远程齐射。',
  },
  cavalry: {
    name: '骑兵',
    role: '机动突击',
    desc: '高机动突击与追击兵种，可越过漫长距离咬住敌军侧翼与溃兵，但对枪阵与坚城束手。',
  },
  archer: {
    name: '弓弩兵',
    role: '远程输出',
    desc: '以强弩与长弓倾泻箭雨，对无盾步兵效果显著；近身脆弱，需要步阵与城防遮蔽。',
  },
  heavy_armor: {
    name: '重装兵',
    role: '正面突破',
    desc: '厚甲重械、耗资甚巨的破阵主力，正面冲垮步骑防线，对魔法与持久战则需谨慎。',
  },
  mage: {
    name: '魔法兵',
    role: '特殊作战',
    desc: '掌控防护、咒法与塑能的远程魔法军团，可压制重装并辅助友军，然耗魔材且畏禁魔武装。',
  },
  special: {
    name: '特殊兵种',
    role: '种族特色',
    desc: '随种族血脉、法师塔/种族秘殿与爵位阶段解锁的王牌兵种，数量有限却足以左右战局。',
  },
};

export const RELATION_LABELS: Record<RelationLevel, string> = {
  hostile: '敌对',
  tense: '紧张',
  neutral: '中立',
  friendly: '友善',
  allied: '盟友',
  vassal: '臣属',
};
