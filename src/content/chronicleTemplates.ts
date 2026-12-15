// ============================================================================
// 《黑铁领主：魔法世界》v2.0 离线确定性编年史与终局碑文
// 完全确定性、零随机源，所有数字严格来自 v2.0 TurnLedger 与 GameState
// ============================================================================

import type { EndingType, GameState, RaceId, ResourceKey, Season, TurnLedger } from '../types/game';
import { MONTH_LABELS, RACE_LORE, RESOURCE_LORE, SEASON_LABELS, STAGE_LORE } from './worldLore';

const CLIMATE_BY_SEASON: Record<Season, string> = {
  spring: '残雪初融，黑铁炉火在晨雾中次第点亮，田垄间浮起草木新气',
  summer: '暑雨骤至，麦浪与工坊蒸汽在闷热里翻涌，远洋商船借风北上',
  autumn: '长空高远，谷穗与锻锤声一同沉入暮色，粮车与矿车挤满官道',
  winter: '朔风卷雪，炊烟与要塞烽燧在寒原上对峙，行军补给倍加艰难',
};

const RESOURCE_ORDER: ResourceKey[] = [
  'gold',
  'food',
  'wood',
  'stone',
  'metal',
  'gems',
  'magicMaterials',
  'herbs',
  'tools',
  'weapons',
  'relics',
];

function round1(value: number): number {
  return Math.round(value * 10) / 10;
}

function formatAbs(value: number): string {
  const abs = Math.abs(value);
  if (Number.isInteger(abs)) return String(abs);
  const rounded = round1(abs);
  if (Math.abs(rounded - abs) < 0.0001) return rounded.toFixed(1);
  return abs.toFixed(2);
}

function formatSigned(value: number): string {
  if (Math.abs(value) < 0.005) return '0';
  return `${value > 0 ? '+' : '-'}${formatAbs(value)}`;
}

function cleanClause(text: string, maxLength: number): string {
  const cleaned = text
    .replace(/\s+/g, ' ')
    .replace(/。/g, '，')
    .replace(/[，；;、\s]+$/g, '')
    .trim();
  if (cleaned.length <= maxLength) return cleaned;
  return `${cleaned.slice(0, maxLength)}…`;
}

function monthLabelOf(month: number): string {
  return MONTH_LABELS[month] ?? `${month}月`;
}

function describeResourceNet(ledger: TurnLedger): string {
  const entries = RESOURCE_ORDER.map((key, order) => ({
    key,
    order,
    value: round1(ledger.net[key] ?? 0),
  })).filter((entry) => Math.abs(entry.value) >= 0.05);

  if (entries.length === 0) return '百业收支相抵，府库未见消长';

  entries.sort((a, b) => {
    const diff = Math.abs(b.value) - Math.abs(a.value);
    return diff !== 0 ? diff : a.order - b.order;
  });
  const shown = entries.slice(0, 6);
  const parts = shown.map((entry) => {
    const lore = RESOURCE_LORE[entry.key];
    return `${lore.name} ${formatSigned(entry.value)} ${lore.unit}`;
  });
  const extra = entries.length > shown.length ? `，另涉 ${entries.length - shown.length} 项收支` : '';
  return `${parts.join('、')}${extra}`;
}

function describePopulation(ledger: TurnLedger, state: GameState): string {
  const start = Math.round(ledger.populationStart);
  const end = Math.round(ledger.populationEnd);
  const growth = round1(ledger.populationGrowth);
  const cap = Math.round(ledger.populationCap);
  const growthText =
    growth > 0
      ? `人口由 ${start} 增至 ${end}（${formatSigned(growth)}），容量 ${cap}`
      : growth < 0
        ? `人口由 ${start} 减至 ${end}（${formatSigned(growth)}），容量 ${cap}`
        : `人口维持 ${end} 人，容量 ${cap}`;
  if (ledger.foodShortage) {
    const months = state.population.consecutiveShortageMonths;
    const suffix = months > 0 ? `，已连续缺粮 ${months} 月` : '';
    return `${growthText}，粮荒未解${suffix}`;
  }
  return `${growthText}，仓廪足以养育新丁`;
}

function describeOrder(ledger: TurnLedger, state: GameState): string {
  const delta = round1(ledger.orderDelta);
  const now = Math.round(state.population.order);
  if (Math.abs(delta) < 0.05) return `治安持平，现为 ${now}`;
  if (delta > 0) return `治安回升 ${formatAbs(delta)}，现为 ${now}`;
  return `治安下滑 ${formatAbs(delta)}，现为 ${now}`;
}

function describeTerritory(state: GameState): string {
  const ownedHexes = state.hexes.filter((hex) => hex.ownerId === 'player').length;
  const districts = state.districts.length;
  let activeBuildings = 0;
  let building = 0;
  for (const district of state.districts) {
    for (const slot of district.buildings) {
      if (slot.activeLevel > 0) activeBuildings += 1;
      if (slot.monthsLeft > 0) building += 1;
    }
  }
  const playerLegions = state.legions.filter((legion) => legion.ownerId === 'player');
  const totalTroops = playerLegions.reduce((sum, legion) => sum + legion.size, 0);
  const buildingText = building > 0 ? `、在建工程 ${building} 处` : '';
  const empireText = state.empire.established
    ? `；已建立“${state.empire.empireName || '帝国'}”，霸权进度 ${Math.round(state.empire.hegemonyScore)}`
    : '';
  return `疆域 ${ownedHexes} 格、领地区块 ${districts} 处、投产建筑 ${activeBuildings} 座${buildingText}；在编军团 ${playerLegions.length} 支，总兵力 ${Math.round(totalTroops)} 人${empireText}`;
}

function buildEndingVerdict(
  endingType: EndingType,
  lordName: string,
  manorName: string,
  turn: number,
  year: number,
  month: number,
): string {
  switch (endingType) {
    case 'world_hegemony_victory':
      return `第四纪元${year}年${monthLabelOf(month)}（第${turn}月），${manorName}以世界霸权之姿立于群雄之上，列强或臣服纳贡、或噤声观望，黑铁时代的权柄由${lordName}一手重铸。本局终章记录已封存，永久解锁以终章核定名册为准。`;
    case 'co_governance_victory':
      return `第四纪元${year}年${monthLabelOf(month)}（第${turn}月），${manorName}以信义与盟约赢得共治之名，存续的王国级势力尽皆结盟、四境再无死敌，${lordName}为黑铁时代留下了一段少见的长明秩序。本局终章记录已封存，永久解锁以终章核定名册为准。`;
    case 'nameless_defeat':
      return `第四纪元${year}年${monthLabelOf(month)}（第${turn}月），${manorName}军旗尽折、领地尽失，${lordName}的名字被风沙掩入荒草，史官只能在残册上留下“无名”二字。本局终章记录已封存，永久解锁以终章核定名册为准。`;
    case 'halt_defeat':
      return `第四纪元${year}年${monthLabelOf(month)}（第${turn}月），${lordName}的生命骤然终止，而族中并无已登记的合法继承人；${manorName}的钟声为绝嗣而鸣，黑铁史册在此戛然而止。本局终章记录已封存，永久解锁以终章核定名册为准。`;
  }
}

const ENDING_NAMES: Record<EndingType, string> = {
  world_hegemony_victory: '世界霸权胜利',
  co_governance_victory: '共治秩序胜利',
  nameless_defeat: '无名',
  halt_defeat: '停止',
};

const ENDING_TITLE_PREFIX: Record<EndingType, string> = {
  world_hegemony_victory: '霸权临世',
  co_governance_victory: '长明共治',
  nameless_defeat: '风蚀无名',
  halt_defeat: '绝嗣钟声',
};

const ENDING_TITLE_SUFFIX: Record<EndingType, string> = {
  world_hegemony_victory: '的黑铁统御终章',
  co_governance_victory: '的共治终章',
  nameless_defeat: '的湮灭终章',
  halt_defeat: '的停止终章',
};

const ENDING_COMMENT: Record<EndingType, string> = {
  world_hegemony_victory:
    '史官不记颂歌，只记铁与火：以武力、法令与权谋登顶者，仍须让臣服者相信明日有粮可食。',
  co_governance_victory:
    '以粮仓、信誉与盟约筑起的共治最难复刻，因为它要求每一次胜利都克制而体面。',
  nameless_defeat:
    '失去军团与疆土者，连墓碑都由胜者代写；这就是黑铁时代最冷的注脚。',
  halt_defeat:
    '再高的塔楼也抵不过血脉断绝的一夜，继承从来不是形式，而是王座的第二条腿。',
};

const RACE_COMMENT: Record<RaceId, string> = {
  human: '人类以制度与黑铁工业为骨，成败皆系于能否在列强环伺中守住自己的节奏。',
  elf: '精灵的记忆比王座更长，森林记得每一次抉择的分量。',
  giant: '巨人的誓言刻在寒铁与冰川上，强者之路从不宽恕犹豫。',
  undead: '亡者的时间不以血肉计量，但史官仍以生者的四季为它记账。',
};

function buildEndingAftermath(endingType: EndingType, manorName: string): string {
  switch (endingType) {
    case 'world_hegemony_victory':
      return '此后十至三十年，北大陆圣格里恩、凯里亚、精灵之森与弗利茨在帝国霸权阴影下重排座次，中部地峡死神联盟八国谨守纳贡之约；南大陆高地王国与夜之国转入自保，安纳拉群岛商路改悬帝国旗号，天空之城利维希德的龙翼仍俯瞰新秩序，直到下一次风起。';
    case 'co_governance_victory':
      return '此后十至三十年，北陆四国与死神联盟八国借商路与共治盟约渐成均衡，南陆高地与夜之国有限开放边市，安纳拉群岛香料船队穿梭于五海；利维希德的龙族使节降下云端观礼，黑铁时代迎来难得的休养。';
    case 'nameless_defeat':
      return `此后十至三十年，${manorName}的旧地沦为列强与地方势力的缓冲带，北陆四国与死神联盟八国重新瓜分矿脉商路；南陆的裂谷与古墓阴影未散，利维希德的龙翼掠过废墟，不为任何陨落者停留。`;
    case 'halt_defeat':
      return `此后十至三十年，${manorName}在绝嗣震荡中被亲族、邻邦与权臣分食，北陆四国与死神联盟八国另立代理人；南陆格局照旧，安纳拉商路依旧喧闹，利维希德冷眼旁观，黑铁史册翻过了这一页。`;
  }
}

function countActiveBuildings(state: GameState): number {
  let count = 0;
  for (const district of state.districts) {
    for (const slot of district.buildings) {
      if (slot.activeLevel > 0) count += 1;
    }
  }
  return count;
}

export function buildDeterministicChronicle(
  state: GameState,
  ledger: TurnLedger,
): { headline: string; body: string } {
  const monthLabel = monthLabelOf(ledger.month);
  const seasonLabel = SEASON_LABELS[ledger.season];
  const raceName = RACE_LORE[state.race].name;
  const stageTitle = STAGE_LORE[state.stage].title;

  const summaries = ledger.eventSummaries
    .map((item) => cleanClause(item, 70))
    .filter((item) => item.length > 0);
  const worldChanges = ledger.worldChanges
    .map((item) => cleanClause(item, 66))
    .filter((item) => item.length > 0);
  const alerts = ledger.alerts
    .map((item) => cleanClause(item, 64))
    .filter((item) => item.length > 0);

  let theme = '月录';
  if (ledger.foodShortage) theme = '饥馑月录';
  else if (round1(ledger.net.gold ?? 0) < 0) theme = '赤字月录';
  else if (summaries.length > 0) theme = '风云月录';
  else if (worldChanges.length > 0) theme = '列国月录';
  else if (ledger.populationGrowth > 0) theme = '蕃息月录';

  const headline = `第四纪元 ${ledger.year} 年${monthLabel} · ${state.manorName}${theme}`;

  const opening = `第四纪元${ledger.year}年${monthLabel}（${seasonLabel}季），${CLIMATE_BY_SEASON[ledger.season]}；${raceName}领主${state.lordName}治下的${state.manorName}，以${stageTitle}之位走完第${ledger.turn}月。`;

  const finance = `本月${describeResourceNet(ledger)}；${describePopulation(ledger, state)}，${describeOrder(ledger, state)}。`;
  const territory = `${describeTerritory(state)}。`;

  const eventText = summaries.length > 0 ? `本月要闻：${summaries.slice(0, 2).join('；')}。` : '';
  const worldText =
    worldChanges.length > 0
      ? `列国动向：${worldChanges.slice(0, 3).join('；')}。`
      : '';
  const alertText = summaries.length === 0 && alerts.length > 0 ? `卷末附记：${alerts[0]}。` : '';

  return {
    headline,
    body: `${opening}${finance}${territory}${eventText}${worldText}${alertText}`,
  };
}

export function buildEndingEpilogue(
  state: GameState,
  endingType: EndingType,
): { title: string; epilogue: string } {
  const endingName = ENDING_NAMES[endingType];
  const title = `${ENDING_TITLE_PREFIX[endingType]}：${state.manorName}${ENDING_TITLE_SUFFIX[endingType]}`;
  const monthLabel = monthLabelOf(state.month);
  const seasonLabel = SEASON_LABELS[state.season];
  const raceName = RACE_LORE[state.race].name;
  const totalPopulation = Math.round(state.population.civilians + state.population.military);
  const gold = Math.round(state.resources.gold);
  const food = Math.round(state.resources.food);
  const relics = Math.round(state.resources.relics);
  const ownedHexes = state.hexes.filter((hex) => hex.ownerId === 'player').length;
  const activeBuildings = countActiveBuildings(state);
  const playerLegions = state.legions.filter((legion) => legion.ownerId === 'player');
  const vassalCount = state.factions.filter(
    (faction) => faction.alive && (faction.isVassalOfPlayer || faction.relation === 'vassal'),
  ).length;
  const allyCount = state.factions.filter(
    (faction) => faction.alive && (faction.hasAlliance || faction.relation === 'allied'),
  ).length;
  const enemyCount = state.factions.filter(
    (faction) => faction.alive && faction.atWarWithPlayer,
  ).length;

  const rosterCount = state.roster.length;
  const rosterText =
    rosterCount > 0
      ? `${state.roster
          .slice(0, 2)
          .map((member) => `${member.name}（${member.title}）`)
          .join('、')}${rosterCount > 2 ? `等 ${rosterCount} 人` : ''}`
      : '无在册名臣';
  const heirText = state.heir.registered
    ? `继承人${state.heir.name}（${state.heir.title}）已登记在册`
    : '未登记合法继承人';
  const empireText = state.empire.established
    ? `于第四纪元${state.empire.establishedYear ?? state.year}年${state.empire.establishedMonth ?? state.month}月建立“${state.empire.empireName || '帝国'}”，枢密院${state.empire.hasPrivyCouncil ? '已成' : '未立'}、总督 ${state.empire.governors.length} 任、霸权进度 ${Math.round(state.empire.hegemonyScore)}`
    : '尚未称帝，仍以王国之制治世';

  const verdict = buildEndingVerdict(
    endingType,
    state.lordName,
    state.manorName,
    state.turn,
    state.year,
    state.month,
  );
  const monument = `${raceName}领主${state.lordName}起于${STAGE_LORE[state.stage].title}之位，据 ${ownedHexes} 格疆土、${state.districts.length} 处领地区块，终局之时治下 ${totalPopulation} 人，金库 ${gold} 金、粮食 ${food} 石、古代遗物 ${relics} 件，投产建筑 ${activeBuildings} 座、在编军团 ${playerLegions.length} 支。${empireText}；在册人物：${rosterText}；${heirText}。`;
  const comment = `本局外交信誉 ${state.reputation}，存活盟友 ${allyCount} 国、臣属 ${vassalCount} 国、交战敌对 ${enemyCount} 国；${ENDING_COMMENT[endingType]}${RACE_COMMENT[state.race]}`;
  const aftermath = buildEndingAftermath(endingType, state.manorName);

  const epilogue = [
    `【终局定论】第四纪元${state.year}年${monthLabel}（${seasonLabel}季·第${state.turn}月），结局“${endingName}”落定于${state.manorName}。${verdict}`,
    `【帝国与疆域碑铭】${monument}`,
    `【动态历史评语】${comment}`,
    `【世界余波】${aftermath}`,
  ].join('\n');

  return { title, epilogue };
}
