import type { FactionState, HexTile, RaceId, ResourceNodeType } from '../types/game';
import { NODE_YIELD_DEFS } from './constants';
import { newLegion, recomputeLegionStats } from './military';

type Point = { q: number; r: number };
export function hexDistance(a: Point, b: Point) {
  const q = a.q - b.q,
    r = a.r - b.r;
  return Math.max(Math.abs(q), Math.abs(r), Math.abs(q + r));
}
export function getHexNeighbors(hexes: HexTile[], hexId: string) {
  const center = hexes.find((h) => h.id === hexId);
  return center ? hexes.filter((h) => hexDistance(center, h) === 1) : [];
}
export function reveal(hexes: HexTile[], center: Point, radius = 2) {
  for (const h of hexes) if (hexDistance(center, h) <= radius) h.explored = true;
}
// 奇数行右移半格。东侧岛链在浅滩相邻，可沿六边形逐岛行军。
const coastline = [
  '...NNNN..NN...',
  '.NNNNNNNNNN...',
  '.NNNNNNNNN....',
  '..NNNNNNNN....',
  '..NNNNNNN.....',
  '...NNNN.N..I..',
  '....CC...III..',
  '.....CC.I.I...',
  '......CSS.....',
  '......SSSSSS..',
  '......SSSSSSS.',
  '......SSSSSS..',
  '.......SSSS...',
  '......SSSS....',
  '.......SS.....',
  '......SS......',
];
const zones = {
  N: 'north_continent',
  C: 'central_isthmus',
  S: 'south_continent',
  I: 'islands',
  '.': 'ocean',
} as const;
const seats: [
  string,
  string,
  string,
  string,
  FactionState['race'],
  FactionState['tier'],
  string,
  FactionState['personality'],
  number,
  number,
][] = [
  ['green', '圣格里恩', '圣格', '#d2a33a', 'human', 'kingdom', '奥德里克', 'zealot', 9, 1],
  ['kyria', '凯里亚', '凯里', '#3876ae', 'human', 'duchy', '莉迪娅', 'mercantile', 1, 1],
  ['sylvan', '精灵之森', '林庭', '#369568', 'elf', 'kingdom', '艾岚', 'defensive', 8, 4],
  ['fritz', '弗利茨', '弗利', '#975336', 'human', 'lord', '弗雷德', 'expansionist', 3, 0],
  ['death', '死神联盟', '死盟', '#84649c', 'undead', 'duchy', '莫洛', 'expansionist', 6, 7],
  ['highland', '南境高地', '高地', '#ad7847', 'giant', 'kingdom', '岩心', 'defensive', 7, 14],
  ['night', '夜之国', '夜国', '#963c64', 'vampire', 'kingdom', '维拉', 'diplomatic', 11, 10],
  ['isles', '安纳拉海商', '海商', '#298e96', 'goblin', 'tribe', '金帆', 'mercantile', 11, 5],
];
const nodes: ResourceNodeType[] = [
  'forest_grove',
  'farmland',
  'iron_mine',
  'village',
  'gold_mine',
  'stone_quarry',
  'silver_mine',
  'mana_crystal',
  'spice_estate',
  'ancient_ruin',
  'fortress',
  'port',
  'city',
];
function terrain(type: ResourceNodeType, r: number): HexTile['terrain'] {
  if (r === 0 || r === 15) return 'tundra';
  switch (type) {
    case 'forest_grove':
      return 'forest';
    case 'stone_quarry':
    case 'iron_mine':
      return 'mountain';
    case 'silver_mine':
    case 'gold_mine':
    case 'fortress':
      return 'hills';
    case 'ancient_ruin':
      return 'desert';
    case 'mana_crystal':
      return 'swamp';
    default:
      return 'plains';
  }
}
export function generateWorldHexMap(race: RaceId, manorName: string, roll: () => number) {
  const hexes: HexTile[] = [];
  const idAt = (x: number, r: number) => x - Math.floor(r / 2) + ',' + r;
  for (const [r, row] of coastline.entries())
    for (const [x, mark] of [...row].entries()) {
      const zone = zones[mark as keyof typeof zones],
        sea = zone === 'ocean';
      let nodeType: ResourceNodeType = sea
        ? 'none'
        : nodes[Math.min(nodes.length - 1, Math.floor(roll() * nodes.length))];
      if (nodeType === 'port') {
        const dx = r % 2;
        const coast = [
          [x - 1, r],
          [x + 1, r],
          [x + dx - 1, r - 1],
          [x + dx, r - 1],
          [x + dx - 1, r + 1],
          [x + dx, r + 1],
        ];
        if (!coast.some(([col, row]) => (coastline[row]?.[col] ?? '.') === '.')) nodeType = 'farmland';
      }
      hexes.push({
        id: idAt(x, r),
        q: x - Math.floor(r / 2),
        r,
        name: sea ? '外海' : NODE_YIELD_DEFS[nodeType].name + '·' + (x + 1) + '-' + (r + 1),
        zone,
        terrain: sea ? 'ocean' : terrain(nodeType, r),
        nodeType,
        ownerId: null,
        explored: false,
        garrisonPower: NODE_YIELD_DEFS[nodeType].baseGarrison,
        districtId: null,
      });
    }
  function place(
    x: number,
    r: number,
    nodeType: ResourceNodeType,
    name: string,
    ownerId: string | null,
    garrisonPower = NODE_YIELD_DEFS[nodeType].baseGarrison,
  ) {
    const h = hexes.find((h) => h.id === idAt(x, r))!;
    Object.assign(h, { nodeType, name, ownerId, garrisonPower, terrain: terrain(nodeType, r) });
    return h;
  }
  const start = place(4, 3, 'manor_seat', manorName, 'player', 0);
  const village = place(5, 3, 'village', '溪畔村', 'player', 0);
  reveal(hexes, start);
  reveal(hexes, village);
  const frontier: [number, number, ResourceNodeType][] = [
    [4, 2, 'forest_grove'],
    [5, 2, 'iron_mine'],
    [6, 2, 'gold_mine'],
    [3, 3, 'stone_quarry'],
    [6, 3, 'mana_crystal'],
    [4, 4, 'spice_estate'],
    [5, 4, 'ancient_ruin'],
  ];
  for (const [x, y, type] of frontier)
    place(x, y, type, NODE_YIELD_DEFS[type].name, null, Math.min(20, NODE_YIELD_DEFS[type].baseGarrison));
  // 固定南陆战略要地，保证任何种子均可获得各类资源点。
  place(8, 10, 'silver_mine', '银脊矿场', null);
  place(9, 11, 'farmland', '南境沃土', null);
  place(7, 9, 'fortress', '地峡南关', null);
  const factions: FactionState[] = seats.map(
    ([id, name, shortName, color, race, tier, leaderName, personality, x, y]) => {
      const capital = place(x, y, id === 'isles' ? 'port' : 'city', name + '首府', id);
      const friendly = personality === 'mercantile';
      return {
        id,
        name,
        shortName,
        color,
        race,
        tier,
        leaderName,
        personality,
        capitalHexId: capital.id,
        alive: true,
        relation: friendly ? 'friendly' : id === 'death' ? 'tense' : 'neutral',
        opinion: friendly ? 25 : id === 'death' ? -25 : 0,
        atWarWithPlayer: false,
        hasTradePact: false,
        hasAlliance: false,
        isVassalOfPlayer: false,
        vassalLoyalty: 0,
        tributeGold: 0,
        treasury: 120,
        powerRating: 50,
        lastMoveNote: '整备守军',
      };
    },
  );
  const initialEnemyLegions = factions.map((f) => {
    const army = newLegion('army-' + f.id, f.shortName + '卫队', f.id, f.capitalHexId, {
      light_infantry: 30,
      archer: 10,
      spearman: 10,
    });
    const stats = recomputeLegionStats(army, {
      race,
      season: 'spring',
      factions,
      roster: [],
      empire: { activeDecree: null },
    });
    return { ...stats, movesLeft: stats.mobility };
  });
  return { hexes, playerStartHexId: start.id, playerVillageHexId: village.id, factions, initialEnemyLegions };
}
