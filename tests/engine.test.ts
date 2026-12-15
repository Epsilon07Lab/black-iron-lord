import { describe, expect, it } from 'vitest';
import type { GameState, PlayerAction, RaceId, UnitType, BuildingType, ResourceKey } from '../src/types/game';
import {
  createNewGame,
  dispatchAction,
  serializeGameState,
  deserializeGameState,
  BUILDING_DEFS,
  EMPTY_RESOURCES,
  UNIT_DEFS,
  SEASON_EFFECTS,
  IMPERIAL_DECREES,
  STAGE_DEFS,
  NODE_YIELD_DEFS,
  RESOURCE_MARKET_PRICES,
  hexDistance,
  getHexNeighbors,
  computeMonthPreview,
  calculateDistrictBonuses,
  canAdvanceStage,
  recomputeLegionStats,
  resolveLegionCombat,
  simulateNpcFactionsMonth,
  getSeasonByMonth,
  canAfford,
  addResources,
  payResources,
} from '../src/engine';
import { composition, sizeOf } from '../src/engine/military';
function game(race: RaceId = 'human', seed = 42) {
  return createNewGame({ race, seed, manorName: '星河', lordName: '山岚', registerHeir: false, heirName: '' });
}
function run(s: GameState, a: PlayerAction) {
  const result = dispatchAction(s, a);
  if (!result.ok) throw Error(a.type + ' ' + result.error);
  return result.state;
}
function fail(s: GameState, a: PlayerAction) {
  const before = serializeGameState(s);
  const result = dispatchAction(s, a);
  expect(result.ok).toBe(false);
  expect(result.state).toBe(s);
  expect(serializeGameState(s)).toBe(before);
}
function month(s: GameState) {
  return run(s, { type: 'END_MONTH' });
}
function build(s: GameState, buildingType: BuildingType, districtId = 'manor') {
  return run(s, { type: 'BUILD_BUILDING', buildingType, districtId });
}
function move(s: GameState, targetHexId: string) {
  return run(s, { type: 'MOVE_OR_ATTACK_LEGION', legionId: 'private', targetHexId });
}
function rich(s = game()) {
  for (const k of Object.keys(s.resources) as ResourceKey[]) s.resources[k] = 10000;
  return s;
}
function emperor() {
  const s = rich();
  s.stage = 'emperor';
  s.empire.established = true;
  return s;
}
function active(s: GameState, type: BuildingType, district = 0) {
  s.districts[district].buildings.push({ type, level: 1, activeLevel: 1, monthsLeft: 0, id: 'test-' + type });
}
describe('开局与月历', () => {
  it.each(['human', 'elf', 'giant', 'undead'] as const)('%s 从小庄园和村庄开始', (race) => {
    const s = game(race);
    expect(s).toMatchObject({
      version: 2,
      year: 1952,
      month: 3,
      turn: 1,
      stage: 'manor_lord',
      population: { civilians: race === 'giant' ? 40 : 120, military: 40 },
    });
    expect(s.districts.map((d) => d.buildings.map((b) => b.type))).toEqual([['manor_hall', 'housing'], ['farm']]);
    expect(s.legions[0].units).toMatchObject({ light_infantry: 30, archer: 10 });
    expect(s.hexes.filter((h) => h.ownerId === 'player')).toHaveLength(2);
    expect(s.previewLedger.populationGrowth).toBe(7);
    expect(s).not.toHaveProperty('ap');
  });
  it('十二个月跨年、季节修正、机动重置和史书日期', () => {
    let s = game();
    const seasons = [
      'winter',
      'winter',
      'spring',
      'spring',
      'spring',
      'summer',
      'summer',
      'summer',
      'autumn',
      'autumn',
      'autumn',
      'winter',
    ];
    const base = s.legions[0];
    for (let i = 0; i < 12; i++) {
      expect(s.season).toBe(seasons[s.month - 1]);
      expect(getSeasonByMonth(s.month)).toBe(s.season);
      expect(s.legions[0].mobility).toBe(base.mobility - (s.season === 'winter' ? 1 : 0));
      expect(s.legions[0].upkeepFood).toBe(Math.ceil(base.upkeepFood * SEASON_EFFECTS[s.season].supplyCostMult));
      s.pendingEvent = null;
      const preview = computeMonthPreview(s);
      s.legions[0].movesLeft = 0;
      s = month(s);
      expect(s.legions.every((l) => l.movesLeft === l.mobility)).toBe(true);
      expect(s.chronicles[0].ledger.net).toEqual(preview.net);
      expect(s.chronicles[0].month).toEqual(preview.month);
      expect(s.chronicles[0].body.length).toBeGreaterThan(20);
    }
    expect(s).toMatchObject({ year: 1953, month: 3, turn: 13 });
    expect(s.chronicles).toHaveLength(12);
  });
  it('万物收成与贸易随季节变化，亡灵免粮并减军饷', () => {
    const s = game();
    s.resources.tools = 0;
    for (const season of ['spring', 'summer', 'autumn', 'winter'] as const) {
      s.season = season;
      expect(computeMonthPreview(s).income.food).toBe(Math.round(64 * SEASON_EFFECTS[season].foodMult));
    }
    expect(game('undead').previewLedger.consumption.food).toBe(0);
    expect(game('undead').legions[0].upkeepGold).toBeLessThan(game().legions[0].upkeepGold);
    expect(game('elf').legions[0].attack).toBeGreaterThan(game().legions[0].attack);
    expect(game('giant').legions[0].defense).toBeGreaterThan(game().legions[0].defense);
  });
});
describe('区块、工业和人口', () => {
  it('十八种建筑五类；单月连建补兵行军，六槽封顶并可拆除改建', () => {
    expect(Object.keys(BUILDING_DEFS)).toHaveLength(18);
    expect(new Set(Object.values(BUILDING_DEFS).map((b) => b.category)).size).toBe(5);
    let s = game();
    for (const type of ['forge', 'housing', 'workshop', 'barracks'] as const) s = build(s, type);
    fail(s, { type: 'BUILD_BUILDING', buildingType: 'farm', districtId: 'manor' });
    fail(s, { type: 'DEMOLISH_BUILDING', districtId: 'manor', buildingId: 'manor_hall' });
    const before = { ...s.resources };
    s = run(s, { type: 'DEMOLISH_BUILDING', districtId: 'manor', buildingId: s.districts[0].buildings[2].id });
    expect(s.resources).toMatchObject({
      gold: before.gold,
      wood: before.wood + 6,
      stone: before.stone + 8,
      metal: before.metal + 3,
    });
    s = build(s, 'farm');
    for (let i = 0; i < 4; i++)
      s = run(s, { type: 'RECRUIT_UNITS', unitType: 'light_infantry', count: 5, legionId: 'private' });
    for (let i = 0; i < 3; i++) s = move(s, s.districts[(i + 1) % 2].hexId);
    expect(s.legions[0]).toMatchObject({ size: 60, movesLeft: 0 });
    expect(s.turn).toBe(1);
    fail(s, { type: 'MOVE_OR_ATTACK_LEGION', legionId: 'private', targetHexId: s.districts[0].hexId });
  });
  it('民居稳定增员，升级期间旧级继续工作，三级容量与增长同步', () => {
    let s = game();
    expect(s.population.capacity).toBe(200);
    s = month(s);
    expect(s.population.civilians).toBe(127);
    const upgrade = { type: 'UPGRADE_BUILDING', districtId: 'manor', buildingId: 'housing' } as const;
    s = run(s, upgrade);
    expect(s.previewLedger.populationGrowth).toBe(7);
    fail(s, upgrade);
    s.pendingEvent = null;
    s = month(s);
    expect(s.population.capacity).toBe(235);
    expect(s.previewLedger.populationGrowth).toBe(11);
    s = run(s, upgrade);
    for (let i = 0; i < 2; i++) {
      s.pendingEvent = null;
      s = month(s);
    }
    expect(s.population.capacity).toBe(280);
    expect(s.previewLedger.populationGrowth).toBe(16);
    fail(s, upgrade);
    s.population.civilians = 279;
    expect(computeMonthPreview(s).populationGrowth).toBe(1);
    s.resources.food = 0;
    s.districts[1].buildings = [];
    expect(computeMonthPreview(s).populationGrowth).toBeLessThan(0);
  });
  it('新建民居次月才贡献五人，拆除后增量取消', () => {
    let s = month(build(game(), 'housing'));
    expect(s.population.lastGrowth).toBe(7);
    expect(s.previewLedger.populationGrowth).toBe(12);
    s = run(s, { type: 'DEMOLISH_BUILDING', districtId: 'manor', buildingId: s.districts[0].buildings[2].id });
    expect(s.previewLedger.populationGrowth).toBe(7);
  });
  it('加工按批扣原料，不透支金属；工具提升采集，炼药恢复军心', () => {
    let s = game();
    for (const b of ['forge', 'workshop', 'alchemy_lab', 'market'] as const) s = build(s, b);
    s = month(s);
    const ledger = s.previewLedger;
    expect(ledger.consumption).toMatchObject({ wood: 5, metal: 8, magicMaterials: 2, herbs: 4, gems: 2 });
    expect(ledger.income).toMatchObject({ tools: 5, weapons: 6 });
    const before = s.resources.tools;
    s.pendingEvent = null;
    s = month(s);
    expect(s.resources.tools).toBe(before + 5);
    expect(s.legions[0].morale).toBe(84);
    const food = s.previewLedger.income.food;
    s.resources.tools = 0;
    s.resources.metal = 5;
    const scarce = computeMonthPreview(s);
    expect(scarce.income.food).toBeLessThan(food);
    expect(scarce.income).toMatchObject({ weapons: 6, tools: 0 });
    expect(scarce.consumption.metal).toBe(5);
    expect(scarce.alerts.join()).toContain('工坊');
  });
  it('十一种资源、自由交易、余额及非法数量校验', () => {
    const s = game();
    expect(Object.keys(EMPTY_RESOURCES)).toHaveLength(11);
    const res = addResources({ ...EMPTY_RESOURCES }, { food: 2 });
    expect(canAfford(res, { food: 3 })).toBe(false);
    expect(payResources(res, { food: 2 })).toEqual(EMPTY_RESOURCES);
    const buy = { type: 'MARKET_TRADE', resource: 'metal', mode: 'buy', amount: 3 } as const;
    const bought = run(s, buy);
    expect(bought.resources.gold).toBe(s.resources.gold - 3 * RESOURCE_MARKET_PRICES.metal);
    expect(run(bought, { ...buy, mode: 'sell' }).resources.metal).toBe(s.resources.metal);
    for (const amount of [-2, 0, 1.2, Infinity, NaN, 99999]) fail(s, { ...buy, amount });
  });
});
describe('蜂窝疆域和势力', () => {
  it('14×16 世界、南北陆桥及东侧岛链全连通，地区视野在核心周围', () => {
    const s = game(),
      land = s.hexes.filter((h) => h.terrain !== 'ocean');
    expect(s.hexes).toHaveLength(224);
    expect(land.length).toBeGreaterThanOrEqual(75);
    expect(land.length).toBeLessThanOrEqual(95);
    expect(new Set(land.map((h) => h.zone)).size).toBe(4);
    const seen = new Set([s.districts[0].hexId]);
    for (const id of seen) for (const h of getHexNeighbors(land, id)) seen.add(h.id);
    expect(seen.size).toBe(land.length);
    const start = land.find((h) => h.id === s.districts[0].hexId)!;
    const near = getHexNeighbors(s.hexes, start.id);
    expect(near).toHaveLength(6);
    expect(near.every((h) => hexDistance(h, start) === 1 && h.explored)).toBe(true);
    expect(near.filter((h) => !h.ownerId)).toHaveLength(5);
    expect(s.factions).toHaveLength(8);
    expect(land.some((h) => !h.explored)).toBe(true);
  });
  it('占矿、开新区、领地上限与遗迹只探索一次', () => {
    let s = game();
    const near = getHexNeighbors(s.hexes, s.legions[0].hexId);
    const mine = near.find((h) => h.nodeType === 'iron_mine')!;
    const expand = { type: 'EXPAND_DISTRICT', hexId: mine.id } as const;
    fail(s, expand);
    fail(s, { type: 'MOVE_OR_ATTACK_LEGION', legionId: 'private', targetHexId: s.factions[0].capitalHexId });
    s = move(s, mine.id);
    expect(s.previewLedger.income.metal).toBeGreaterThanOrEqual(NODE_YIELD_DEFS.iron_mine.yields.metal!);
    s = run(s, expand);
    fail(s, expand);
    expect(s.districts.length).toBe(STAGE_DEFS.manor_lord.maxDistricts);
    const other = getHexNeighbors(s.hexes, mine.id).find((h) => h.nodeType === 'forest_grove')!;
    s = move(s, other.id);
    fail(s, { ...expand, hexId: other.id });
    const ruin = near.find((h) => h.nodeType === 'ancient_ruin')!;
    s = move(game(), ruin.id);
    s = move(move(s, s.districts[0].hexId), ruin.id);
    expect(s.resources.relics).toBe(1);
  });
  it('NPC逐月调兵扩张，招募、贸易使节及战时向玩家推进', () => {
    let s = game();
    const capital = s.factions[3].capitalHexId;
    s = run(s, { type: 'DIPLOMACY_ACTION', kind: 'declare_war', factionId: 'fritz' });
    const npc = simulateNpcFactionsMonth(s, () => 0.3);
    expect(npc.legions.find((l) => l.ownerId === 'fritz')?.hexId).not.toBe(capital);
    expect(npc.factions.some((f) => f.lastMoveNote.includes('遣使'))).toBe(true);
    expect(npc.factions.some((f) => f.powerRating > 50)).toBe(true);
    expect(s.factions[3].powerRating).toBe(50);
    s = run(s, { type: 'DIPLOMACY_ACTION', kind: 'make_peace', factionId: 'fritz' });
    for (let i = 0; i < 16; i++) {
      const before = s.legions.map((l) => l.hexId);
      s.pendingEvent = null;
      s = month(s);
      expect(s.legions.map((l) => l.hexId)).not.toEqual(before);
      expect(s.lastWorldMoves.length).toBeGreaterThanOrEqual(2);
      expect(s.lastWorldMoves.length).toBeLessThanOrEqual(5);
      expect(s.chronicles[0].ledger.worldChanges).toEqual(s.lastWorldMoves);
    }
  });
});
describe('军团和会战', () => {
  it('八兵种解锁、六维、将领、维护、遣散和最低机动', () => {
    let s = emperor();
    for (const type of ['barracks', 'archery_range', 'arcane_spire', 'tavern'] as const) active(s, type);
    s = run(s, { type: 'CREATE_LEGION', name: '近卫', hexId: s.districts[0].hexId, isImperial: true });
    const legionId = s.legions.at(-1)!.id;
    expect(Object.keys(UNIT_DEFS)).toHaveLength(8);
    for (const unitType of Object.keys(UNIT_DEFS) as UnitType[]) {
      s = run(s, { type: 'RECRUIT_UNITS', legionId, count: 5, unitType });
      for (const target of UNIT_DEFS[unitType].counters) expect(UNIT_DEFS[target].counteredBy).toContain(unitType);
    }
    const army = s.legions.at(-1)!;
    expect(army).toMatchObject({ size: 40, mobility: 1, morale: 80 });
    expect(
      Math.min(army.attack, army.defense, army.upkeepGold, army.upkeepFood, army.upkeepMagic),
    ).toBeGreaterThan(0);
    expect(recomputeLegionStats(army, { ...s, season: 'winter' }).mobility).toBe(1);
    const characterId = s.tavernCandidates[0].id;
    s = run(s, { type: 'HIRE_CHARACTER', characterId });
    s = run(s, { type: 'ASSIGN_COMMANDER', characterId, legionId });
    expect(s.legions.at(-1)!.attack).toBeGreaterThan(army.attack);
    fail(s, { type: 'ASSIGN_GOVERNOR', characterId, districtId: 'manor' });
    s = run(s, { type: 'DISBAND_UNITS', legionId, unitType: 'special', count: 5 });
    expect(s.population.military).toBe(75);
  });
  it('相克比例改变胜负，防御工事、士气和追击影响双方伤亡', () => {
    const s = game();
    const fight = (attacker: UnitType, defender: UnitType, power: number, wall = 0, morale = 80) => {
      const l = recomputeLegionStats({ ...s.legions[0], units: composition({ [attacker]: 40 }), morale }, s);
      return resolveLegionCombat(l, composition({ [defender]: 40 }), power, wall, null, null, 'spring', () => 0.5);
    };
    const win = fight('spearman', 'cavalry', 200);
    expect(win.won).toBe(true);
    expect(fight('spearman', 'light_infantry', 200).won).toBe(false);
    expect(fight('spearman', 'cavalry', 200, 80).won).toBe(false);
    expect(fight('spearman', 'cavalry', 200, 0, 5).won).toBe(false);
    expect(win.attackerMoraleDelta).toBeGreaterThan(0);
    expect(sizeOf(win.attackerLosses)).toBeGreaterThan(0);
    expect(sizeOf(fight('cavalry', 'archer', 180).defenderLosses)).toBeGreaterThan(
      sizeOf(fight('heavy_infantry', 'archer', 180).defenderLosses),
    );
    expect(fight('mage', 'heavy_armor', 400).won).toBe(true);
  });
  it('未满足前置条件时不扣费，不允许操纵外邦军团', () => {
    const s = game();
    fail(s, { type: 'RECRUIT_UNITS', unitType: 'special', count: 1, legionId: 'private' });
    fail(s, { type: 'BUILD_BUILDING', buildingType: 'council_hall', districtId: 'manor' });
    fail(s, { type: 'CREATE_LEGION', hexId: s.districts[0].hexId, name: '近卫', isImperial: true });
    fail(s, { type: 'MOVE_OR_ATTACK_LEGION', legionId: s.legions[1].id, targetHexId: s.legions[0].hexId });
  });
});

describe('爵位、帝国和外交', () => {
  it('从庄园逐阶校验兵力、领地、建筑、贸易、信誉与盟友，称帝后按月继续', () => {
    let s = rich();
    const advance = { type: 'ADVANCE_STAGE', empireName: '黑铁帝国' } as const;
    const thresholds = [
      [4, 3, 60, 0],
      [8, 4, 160, 0],
      [14, 6, 320, 10],
      [22, 8, 550, 30],
    ];
    const titles = ['regional_lord', 'duke', 'king', 'emperor'];
    for (const [i, [tiles, districts, army, reputation]] of thresholds.entries()) {
      expect(canAdvanceStage(s).ok).toBe(false);
      fail(s, advance);
      const owned = s.hexes.filter((h) => h.ownerId === 'player');
      for (const h of s.hexes.filter((h) => h.terrain !== 'ocean' && !h.ownerId).slice(0, tiles - owned.length)) {
        h.ownerId = 'player';
        owned.push(h);
      }
      for (const h of owned.filter((h) => !h.districtId).slice(0, districts - s.districts.length)) {
        s = run(s, { type: 'EXPAND_DISTRICT', hexId: h.id });
      }
      s.reputation = reputation;
      s.legions[0].units.light_infantry = Math.min(army, 400) - 10;
      if (i === 1) active(s, 'council_hall');
      if (i === 2) active(s, 'royal_palace');
      if (i === 3) {
        s = run(s, { type: 'CREATE_LEGION', name: '北军', hexId: s.districts[0].hexId });
        s.legions.at(-1)!.units.light_infantry = 150;
        expect(canAdvanceStage(s).missing.join()).toContain('盟友');
        const factionId = 'kyria';
        for (let j = 0; j < 3; j++) s = run(s, { type: 'DIPLOMACY_ACTION', factionId, kind: 'improve' });
        const before = s.previewLedger.income.gold;
        s = run(s, { type: 'DIPLOMACY_ACTION', factionId, kind: 'trade' });
        expect(s.previewLedger.income.gold).toBeGreaterThan(before);
        s = run(s, { type: 'DIPLOMACY_ACTION', factionId, kind: 'alliance' });
        const poor = structuredClone(s);
        for (const h of poor.hexes) if (h.ownerId === 'player') h.nodeType = 'farmland';
        expect(canAdvanceStage(poor).missing.join()).toContain('月金收入');
        const missing = structuredClone(s);
        missing.districts[0].buildings = missing.districts[0].buildings.filter((b) => b.type !== 'council_hall');
        expect(canAdvanceStage(missing).missing.join()).toContain('议事厅');
      }
      expect(canAdvanceStage(s).ok).toBe(true);
      s = run(s, advance);
      expect(s.stage).toBe(titles[i]);
    }
    expect(s.empire).toMatchObject({
      established: true,
      empireName: '黑铁帝国',
      establishedMonth: 3,
      establishedYear: 1952,
    });
    expect(s.ending).toBeNull();
    expect(canAdvanceStage(s).nextStage).toBeNull();
    s = run(s, { type: 'BUILD_PRIVY_COUNCIL' });
    fail(s, { type: 'BUILD_PRIVY_COUNCIL' });
    for (let i = 0; i < 3; i++) {
      s.pendingEvent = null;
      s = month(s);
    }
    expect(s.empire.hasPrivyCouncil).toBe(true);
    expect(s.turn).toBe(4);
    expect(s.ending).toBeNull();
  });
  it('总督自治、五项法令、进贡、征兵、安抚和整合', () => {
    let s = emperor();
    const characterId = s.tavernCandidates[0].id;
    s.roster.push(s.tavernCandidates.shift()!);
    active(s, 'forge');
    active(s, 'arcane_spire');
    s.hexes.find((h) => h.ownerId === 'player' && h.nodeType === 'village')!.nodeType = 'mana_crystal';
    const baseline = computeMonthPreview(s);
    s = run(s, { type: 'ASSIGN_GOVERNOR', districtId: 'manor', characterId, policy: 'tax_focus' });
    expect(s.previewLedger.income.gold).toBeGreaterThan(baseline.income.gold);
    expect(s.empire.governors[0].autonomy).toBeGreaterThan(0);
    s = run(s, { type: 'ASSIGN_GOVERNOR', districtId: 'manor', characterId, policy: 'frontier_defense' });
    expect(calculateDistrictBonuses(s).defenseByHex[s.districts[0].hexId]).toBeGreaterThan(25);
    expect(Object.keys(IMPERIAL_DECREES)).toHaveLength(5);
    const decree = (decree: keyof typeof IMPERIAL_DECREES | null) =>
      run(s, { type: 'SET_IMPERIAL_DECREE', decree });
    expect(decree('pax_cultivation').previewLedger.income.food).toBeGreaterThan(baseline.income.food);
    expect(decree('iron_mobilization').previewLedger.income.weapons).toBeGreaterThan(baseline.income.weapons);
    expect(decree('iron_mobilization').legions[0].attack).toBeGreaterThan(s.legions[0].attack);
    expect(decree('mercantile_charter').previewLedger.income.gold).toBeGreaterThan(baseline.income.gold);
    expect(decree('arcane_inquisition').previewLedger.income.magicMaterials).toBeGreaterThan(
      baseline.income.magicMaterials,
    );
    const factionId = 'kyria';
    s.legions[0].units.light_infantry = 180;
    s = run(s, { type: 'DIPLOMACY_ACTION', factionId, kind: 'demand_vassal' });
    const tribute = s.previewLedger.income.gold;
    s = decree('vassal_levy');
    expect(s.previewLedger.income.gold).toBe(tribute + 10);
    s = month(s);
    expect(s.factions.find((f) => f.id === factionId)?.vassalLoyalty).toBe(58);
    const vassal = { type: 'VASSAL_ACTION', factionId, mode: 'integrate' } as const;
    fail(s, vassal);
    s = run(s, { ...vassal, mode: 'levy_troops' });
    expect(s.population.military).toBe(210);
    for (let i = 0; i < 2; i++) s = run(s, { ...vassal, mode: 'pacify' });
    s = run(s, vassal);
    expect(s.hexes.some((h) => h.ownerId === factionId)).toBe(false);
    expect(s.factions.find((f) => f.id === factionId)?.alive).toBe(false);
  });
});
describe('事件、结局与存档', () => {
  it('月度事件由种子重放，待决定时不可跳月，结算写入史书', () => {
    let s = game();
    for (let i = 0; i < 10 && !s.pendingEvent; i++) s = month(s);
    expect(s.pendingEvent).not.toBeNull();
    const event = s.pendingEvent!;
    fail(s, { type: 'END_MONTH' });
    fail(s, { type: 'RESOLVE_EVENT', choiceId: 'missing' });
    s = rich(s);
    const choice = event.choices.find((c) => !c.requiresMinArmySize)!;
    s = run(s, { type: 'RESOLVE_EVENT', choiceId: choice.id });
    expect(s.seenEventIds).toContain(event.id);
    expect(month(s).chronicles[0].ledger.eventSummaries.join()).toContain(choice.outcome.summaryText);
  });
  it('遇刺时有继承人则交接，无继承人则断嗣', () => {
    const s = game();
    s.pendingEvent = {
      id: 'risk',
      title: '遇刺',
      category: 'politics',
      description: '',
      seasonTag: '',
      choices: [
        {
          id: 'c',
          label: '',
          hint: '',
          cost: { gold: 20 },
          outcome: { assassinationRisk: 1, summaryText: '领主遇刺' },
        },
      ],
    };
    const resolve = { type: 'RESOLVE_EVENT', choiceId: 'c' } as const;
    expect(run(s, resolve).ending?.type).toBe('halt_defeat');
    const heir = run(s, { type: 'REGISTER_HEIR', name: '阿云', title: '少主' });
    const next = run(heir, resolve);
    expect(next.ending).toBeNull();
    expect(next.lordName).toBe('阿云');
    expect(next.resources.gold).toBe(s.resources.gold - 20);
    expect(next.heir.registered).toBe(false);
  });
  it('霸权、共治、完全覆灭分别结算，单纯建帝和百月不触发', () => {
    const empire = emperor();
    empire.turn = 101;
    expect(month(empire).ending).toBeNull();
    for (const f of empire.factions) {
      f.isVassalOfPlayer = true;
      f.vassalLoyalty = 90;
    }
    const victory = month(empire);
    expect(victory.ending?.type).toBe('world_hegemony_victory');
    fail(victory, { type: 'END_MONTH' });
    const king = game();
    king.stage = 'king';
    for (const f of king.factions) if (f.tier === 'kingdom') f.hasAlliance = true;
    expect(month(king).ending?.type).toBe('co_governance_victory');
    const lost = game();
    for (const h of lost.hexes)
      if (h.ownerId === 'player') {
        h.ownerId = null;
        h.districtId = null;
      }
    lost.districts = [];
    lost.legions = lost.legions.filter((l) => l.ownerId !== 'player');
    expect(month(lost).ending?.type).toBe('nameless_defeat');
  });
  it('v2 完整读档、状态不可变和确定性回放，拒绝错误版本与残缺资源', () => {
    const s = game(),
      raw = serializeGameState(s);
    const loaded = deserializeGameState(raw);
    expect(loaded).toEqual(s);
    expect(month(loaded)).toEqual(month(s));
    expect(serializeGameState(s)).toBe(raw);
    expect(() => deserializeGameState(JSON.stringify({ ...s, version: 1 }))).toThrow();
    expect(() => deserializeGameState(JSON.stringify({ ...s, resources: { food: 0 } }))).toThrow();
  });
});

describe('边境战事和长期存续', () => {
  it('玩家实际征募、夺点、扩区并晋升，无须改写状态', () => {
    let s = game();
    s = run(s, { type: 'RECRUIT_UNITS', unitType: 'light_infantry', legionId: 'private', count: 30 });
    const forest = getHexNeighbors(s.hexes, s.legions[0].hexId).find((h) => h.nodeType === 'forest_grove')!;
    s = move(s, forest.id);
    s = run(s, { type: 'EXPAND_DISTRICT', hexId: forest.id });
    const mine = getHexNeighbors(s.hexes, forest.id).find((h) => h.nodeType === 'iron_mine')!;
    s = move(s, mine.id);
    expect(run(s, { type: 'ADVANCE_STAGE' }).stage).toBe('regional_lord');
  });
  it('敌军攻下庄园，清除区块和总督，保留其他区块', () => {
    let s = emperor();
    const c = s.tavernCandidates.shift()!;
    s.roster.push(c);
    s = run(s, { type: 'ASSIGN_GOVERNOR', districtId: 'manor', characterId: c.id });
    const target = s.districts[0].hexId;
    const f = s.factions[0],
      l = s.legions.find((l) => l.ownerId === f.id)!;
    const frontier = getHexNeighbors(s.hexes, target).find((h) => h.nodeType === 'stone_quarry')!;
    frontier.ownerId = f.id;
    l.hexId = frontier.id;
    l.units.heavy_armor = 350;
    f.atWarWithPlayer = true;
    s = month(s);
    expect(s.hexes.find((h) => h.id === target)).toMatchObject({ ownerId: f.id, districtId: null });
    expect(s.districts.map((d) => d.id)).toEqual(['village']);
    expect(s.empire.governors).toEqual([]);
    expect(s.ending).toBeNull();
    expect(s.lastWorldMoves.join()).toContain('占领星河');
    expect(deserializeGameState(serializeGameState(s))).toEqual(s);
  });
  it('连续模拟十年，无百月截断、负库存或游离军团', () => {
    let s = game('elf', 75);
    for (let i = 0; i < 120; i++) {
      if (s.pendingEvent) {
        const choice = s.pendingEvent.choices.find(
          (c) => (c.requiresMinArmySize ?? 0) <= s.population.military && canAfford(s.resources, c.cost ?? {}),
        )!;
        if (choice.outcome.assassinationRisk) s = run(s, { type: 'REGISTER_HEIR', name: '新月', title: '少主' });
        s = run(s, { type: 'RESOLVE_EVENT', choiceId: choice.id });
      }
      s = month(s);
      expect(s.ending).toBeNull();
      expect(Object.values(s.resources).every((n) => Number.isSafeInteger(n) && n >= 0)).toBe(true);
      for (const l of s.legions) {
        expect(l.size).toBe(sizeOf(l.units));
        expect(s.hexes.find((h) => h.id === l.hexId)?.ownerId).toBe(l.ownerId);
      }
    }
    expect(s.turn).toBe(121);
    expect(s.year).toBe(1962);
  });
});
