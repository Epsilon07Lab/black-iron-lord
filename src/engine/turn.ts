import type {
  ActionResult,
  BuildingSlot,
  BuildingType,
  EndingType,
  GameState,
  NewGameConfig,
  PartialResources,
  PlayerAction,
  StageId,
} from '../types/game';
import { pickMonthEvent, TAVERN_CHARACTER_POOL } from '../content/events';
import { buildDeterministicChronicle, buildEndingEpilogue } from '../content/chronicleTemplates';
import {
  BUILDING_DEFS,
  EMPTY_RESOURCES,
  getSeasonByMonth,
  IMPERIAL_DECREES,
  NODE_YIELD_DEFS,
  RACE_MODIFIERS,
  RESOURCE_MARKET_PRICES,
  SEASON_EFFECTS,
  STAGE_DEFS,
  UNIT_DEFS,
} from './constants';
import {
  addResources,
  calculateDistrictBonuses,
  canAfford,
  computeMonthPreview,
  hasBuilding,
  payResources,
  RESOURCE_KEYS,
  scaled,
} from './economy';
import { generateWorldHexMap, hexDistance, reveal } from './hexMap';
import { newLegion, recomputeLegionStats, sizeOf, UNIT_TYPES } from './military';
import { checkTerritories, invade, simulateNpcFactionsMonth, updateRelation } from './factions';

class InvalidAction extends Error {}
function requireThat(condition: unknown, message: string): asserts condition {
  if (!condition) throw new InvalidAction(message);
}
function spend(s: GameState, cost: PartialResources) {
  requireThat(canAfford(s.resources, cost), '资源不足');
  payResources(s.resources, cost);
}
function clamp(n: number, min = 0) {
  return Math.max(min, Math.min(100, n));
}
function rng(state: { rngState: number }) {
  return () => {
    state.rngState = (Math.imul(1664525, state.rngState) + 1013904223) >>> 0;
    return state.rngState / 4294967296;
  };
}
function nextId(prefix: string, entries: { id: string }[]) {
  let index = entries.length + 1;
  while (entries.some((e) => e.id === prefix + index)) index++;
  return prefix + index;
}
function refreshTavern(s: GameState) {
  const pool = TAVERN_CHARACTER_POOL.filter((c) => !s.roster.some((r) => r.id === c.id));
  const roll = rng(s);
  s.tavernCandidates = [];
  for (let i = 0; i < 3 && pool.length; i++)
    s.tavernCandidates.push(structuredClone(pool.splice(Math.floor(roll() * pool.length), 1)[0]));
}
function playerArmies(s: GameState) {
  return s.legions.filter((l) => l.ownerId === 'player');
}
function armySize(s: GameState) {
  return playerArmies(s).reduce((n, l) => n + sizeOf(l.units), 0);
}
function refresh(s: GameState, resetMoves = false) {
  s.districts = s.districts.filter((d) => s.hexes.some((h) => h.id === d.hexId && h.ownerId === 'player'));
  s.empire.governors = s.empire.governors.filter((g) => s.districts.some((d) => d.id === g.districtId));
  s.empire.hasPrivyCouncil = hasBuilding(s, 'imperial_senate');
  const bonuses = calculateDistrictBonuses(s);
  s.legions = s.legions.map((l) => {
    const stats = recomputeLegionStats(l, s, bonuses.alchemy > 0);
    if (resetMoves) stats.movesLeft = stats.mobility;
    return stats;
  });
  s.population.military = armySize(s);
  s.reputation = clamp(s.reputation, -100);
  s.population.order = clamp(s.population.order);
  s.population.civilians = Math.max(0, s.population.civilians);
  for (const f of s.factions) updateRelation(f);
  const free = s.factions.filter((f) => f.alive && !f.isVassalOfPlayer).length;
  s.empire.hegemonyScore = s.empire.established
    ? Math.floor(100 * (1 - free / Math.max(1, s.factions.length)))
    : 0;
  s.previewLedger = computeMonthPreview(s, bonuses);
  s.population.capacity = s.previewLedger.populationCap;
}
export function createNewGame(config: NewGameConfig): GameState {
  const seed = (config.seed ?? Date.now()) >>> 0;
  const random = { rngState: seed };
  const manorName = config.manorName.trim() || '黑铁庄园';
  const {
    hexes,
    playerStartHexId: start,
    playerVillageHexId: village,
    factions,
    initialEnemyLegions,
  } = generateWorldHexMap(config.race, manorName, rng(random));
  hexes.find((h) => h.id === start)!.districtId = 'manor';
  hexes.find((h) => h.id === village)!.districtId = 'village';
  const active = (type: BuildingType): BuildingSlot => ({
    id: type,
    type,
    level: 1,
    monthsLeft: 0,
    activeLevel: 1,
  });
  const initial: Omit<GameState, 'previewLedger'> = {
    version: 2,
    seed,
    ...random,
    turn: 1,
    year: 1952,
    month: 3,
    season: 'spring',
    race: config.race,
    manorName,
    lordName: config.lordName.trim() || '黑铁领主',
    stage: 'manor_lord',
    empire: {
      established: false,
      establishedYear: null,
      establishedMonth: null,
      empireName: '',
      hasPrivyCouncil: false,
      imperialLegionCapBonus: 0,
      activeDecree: null,
      governors: [],
      hegemonyScore: 0,
    },
    resources: {
      ...EMPTY_RESOURCES,
      gold: 260,
      food: 180,
      wood: 100,
      stone: 80,
      metal: 32,
      gems: 6,
      magicMaterials: 16,
      herbs: 20,
      tools: 4,
      weapons: 20,
    },
    reputation: 0,
    heir: {
      registered: config.registerHeir,
      name: config.registerHeir ? config.heirName.trim() || '少领主' : '',
      title: '法定继承人',
    },
    population: {
      civilians: config.race === 'giant' ? 40 : 120,
      military: 40,
      capacity: 200,
      lastGrowth: 0,
      order: 75,
      consecutiveShortageMonths: 0,
      consecutiveDeficitMonths: 0,
    },
    hexes,
    factions,
    districts: [
      {
        id: 'manor',
        name: manorName,
        hexId: start,
        kind: 'manor',
        maxBuildings: 6,
        buildings: [active('manor_hall'), active('housing')],
        governorId: null,
      },
      {
        id: 'village',
        name: '溪畔村',
        hexId: village,
        kind: 'village',
        maxBuildings: 6,
        buildings: [active('farm')],
        governorId: null,
      },
    ],
    legions: [
      newLegion('private', '庄园卫队', 'player', start, { light_infantry: 30, archer: 10 }),
      ...initialEnemyLegions,
    ],
    roster: [],
    tavernCandidates: [],
    pendingEvent: null,
    turnActions: [],
    lastWorldMoves: [],
    seenEventIds: [],
    chronicles: [],
    ending: null,
  };
  const s = { ...initial, previewLedger: computeMonthPreview(initial) };
  refreshTavern(s);
  refresh(s, true);
  return s;
}
export function canAdvanceStage(s: GameState) {
  const current = STAGE_DEFS[s.stage],
    r = current.nextRequirements;
  const nextStage = Object.values(STAGE_DEFS).find((d) => d.order === current.order + 1)?.id ?? null;
  const requirements: { label: string; current: number; required: number; met: boolean }[] = [];
  function check(label: string, current: number, required: number) {
    requirements.push({ label, current, required, met: current >= required });
  }
  if (r) {
    check('领地', s.hexes.filter((h) => h.ownerId === 'player').length, r.minHexes);
    check('区块', s.districts.length, r.minDistricts);
    check('军力', armySize(s), r.minArmySize);
    if (r.minGoldIncome) check('月金收入', computeMonthPreview(s).income.gold, r.minGoldIncome);
    if (r.minReputation) check('信誉', s.reputation, r.minReputation);
    if (r.minAlliesOrVassals)
      check(
        '盟友或臣属',
        s.factions.filter((f) => f.alive && (f.hasAlliance || f.isVassalOfPlayer)).length,
        r.minAlliesOrVassals,
      );
    if (r.requiredBuilding)
      check(BUILDING_DEFS[r.requiredBuilding].name, Number(hasBuilding(s, r.requiredBuilding)), 1);
    if (nextStage === 'emperor') check('议事厅', Number(hasBuilding(s, 'council_hall')), 1);
  }
  const missing = requirements.filter((c) => !c.met).map((c) => c.label + ' ' + c.current + '/' + c.required);
  if (!nextStage) missing.push('已达最高阶段');
  return { ok: !missing.length, nextStage, requirements, missing };
}
function atLeast(s: GameState, stage: StageId) {
  return STAGE_DEFS[s.stage].order >= STAGE_DEFS[stage].order;
}
export function getUpgradeCost(type: BuildingType, targetLevel: 2 | 3) {
  const def = BUILDING_DEFS[type];
  return scaled(def.cost, targetLevel === 2 ? def.upgradeMult2 : def.upgradeMult3);
}
function build(s: GameState, districtId: string, type: BuildingType) {
  const d = s.districts.find((d) => d.id === districtId);
  requireThat(d && d.buildings.length < 6, '区块不存在或六个槽位已满');
  const b = BUILDING_DEFS[type];
  requireThat(b && atLeast(s, b.requiredStage) && (!b.requiresEmpire || s.empire.established), '爵位不足');
  requireThat(!b.requiredBuilding || hasBuilding(s, b.requiredBuilding), '前置建筑尚未投产');
  requireThat(!b.uniquePerDistrict || !d.buildings.some((slot) => slot.type === type), '本区块已有该建筑');
  if (type === 'imperial_senate')
    requireThat(!s.districts.some((d) => d.buildings.some((b) => b.type === type)), '枢密院已存在或在建');
  spend(s, b.cost);
  d.buildings.push({
    id: nextId(
      'slot-',
      s.districts.flatMap((d) => d.buildings),
    ),
    type,
    monthsLeft: b.months,
    level: 1,
    activeLevel: 0,
  });
  return d.name + '开建' + b.name;
}
function capacity(imperial: boolean) {
  return imperial ? 1000 : 400;
}
function availableOfficer(s: GameState, id: string) {
  const c = s.roster.find((c) => c.id === id);
  requireThat(c && !c.injuredMonthsLeft, '人物不在任或仍在养伤');
  requireThat(
    !s.legions.some((l) => l.commanderId === id) && !s.empire.governors.some((g) => g.characterId === id),
    '人物已任职',
  );
}
function act(s: GameState, a: Exclude<PlayerAction, { type: 'END_MONTH' }>): string {
  const stage = STAGE_DEFS[s.stage];
  const imperial = s.empire.established;
  switch (a.type) {
    case 'BUILD_BUILDING':
      return build(s, a.districtId, a.buildingType);
    case 'BUILD_PRIVY_COUNCIL': {
      const d =
        s.districts.find((d) => d.buildings.length < 6 && d.buildings.some((b) => b.type === 'royal_palace')) ??
        s.districts.find((d) => d.buildings.length < 6);
      requireThat(d, '无空余槽位');
      return build(s, d.id, 'imperial_senate');
    }
    case 'UPGRADE_BUILDING':
    case 'DEMOLISH_BUILDING': {
      const d = s.districts.find((d) => d.id === a.districtId),
        b = d?.buildings.find((b) => b.id === a.buildingId);
      requireThat(d && b, '建筑不存在');
      const def = BUILDING_DEFS[b.type];
      if (a.type === 'UPGRADE_BUILDING') {
        requireThat(!b.monthsLeft && b.level < 3, '建筑在施工或已满级');
        const level = b.level === 1 ? 2 : 3;
        spend(s, getUpgradeCost(b.type, level));
        b.level = level;
        b.monthsLeft = def.months + level - 2;
        return '升级' + def.name;
      }
      if (b.type === 'manor_hall' && b.activeLevel)
        requireThat(
          s.districts.some((d) => d.buildings.some((x) => x !== b && x.type === 'manor_hall' && x.activeLevel)),
          '须保留最后一座已投产府邸',
        );
      const invested = addResources({ ...EMPTY_RESOURCES }, def.cost);
      if (b.level >= 2) addResources(invested, getUpgradeCost(b.type, 2));
      if (b.level === 3) addResources(invested, getUpgradeCost(b.type, 3));
      for (const k of ['wood', 'stone', 'metal'] as const) s.resources[k] += Math.floor(invested[k] / 2);
      d.buildings = d.buildings.filter((x) => x !== b);
      return '拆除' + def.name + '，回收半数木材、石料和金属';
    }
    case 'EXPAND_DISTRICT': {
      const h = s.hexes.find((h) => h.id === a.hexId);
      requireThat(
        h &&
          h.ownerId === 'player' &&
          !h.districtId &&
          h.terrain !== 'ocean' &&
          NODE_YIELD_DEFS[h.nodeType].canExpandDistrict,
        '须选择已控制且未建区的陆地',
      );
      requireThat(s.districts.length < stage.maxDistricts, '区块已达爵位上限');
      spend(s, { gold: 40, wood: 15, stone: 10 });
      h.districtId = 'district-' + h.id;
      s.districts.push({
        id: h.districtId,
        name: a.name?.trim() || h.name,
        hexId: h.id,
        kind: h.nodeType === 'fortress' ? 'fortress' : h.nodeType === 'village' ? 'village' : 'town',
        maxBuildings: 6,
        buildings: [],
        governorId: null,
      });
      return '开辟新区块：' + h.name;
    }
    case 'CREATE_LEGION': {
      requireThat(
        s.hexes.some((h) => h.id === a.hexId && h.ownerId === 'player'),
        '须在己方领地组建军团',
      );
      requireThat(!a.isImperial || imperial, '尚未建立帝国');
      requireThat(playerArmies(s).length < stage.maxLegions + s.empire.imperialLegionCapBonus, '军团数量已满');
      const l = newLegion(
        nextId('legion-', s.legions),
        a.name.trim() || '新军',
        'player',
        a.hexId,
        {},
        !!a.isImperial,
      );
      s.legions.push(l);
      return '组建' + l.name;
    }
    case 'RECRUIT_UNITS':
    case 'DISBAND_UNITS':
    case 'ASSIGN_COMMANDER':
    case 'MOVE_OR_ATTACK_LEGION': {
      const l = playerArmies(s).find((l) => l.id === a.legionId);
      requireThat(l, '军团不存在');
      if (a.type === 'ASSIGN_COMMANDER') {
        if (a.characterId && a.characterId !== l.commanderId) availableOfficer(s, a.characterId);
        l.commanderId = a.characterId;
        return l.name + '调整指挥官';
      }
      if (a.type === 'MOVE_OR_ATTACK_LEGION') {
        const from = s.hexes.find((h) => h.id === l.hexId),
          h = s.hexes.find((h) => h.id === a.targetHexId);
        requireThat(l.size && l.movesLeft > 0, '军团无人或机动不足');
        requireThat(from && h && hexDistance(from, h) === 1 && h.terrain !== 'ocean', '请选择相邻陆地');
        const enemy = s.factions.find((f) => f.id === h.ownerId);
        requireThat(!enemy || enemy.atWarWithPlayer, '请先向该势力宣战');
        l.movesLeft--;
        reveal(s.hexes, h);
        let report = '进驻' + h.name;
        if (h.ownerId !== 'player') {
          const result = invade(s, l, h, rng(s));
          if (!result.won) return result.summary;
          report = result.summary;
          s.reputation += enemy ? 3 : 1;
        } else l.hexId = h.id;
        if (h.nodeType === 'ancient_ruin' && !h.ruinExplored) {
          h.ruinExplored = true;
          s.resources.relics++;
          s.resources.magicMaterials += 6;
          report += '，发现古代遗物与魔法材料';
        }
        return report;
      }
      const def = UNIT_DEFS[a.unitType];
      requireThat(def && Number.isSafeInteger(a.count) && a.count > 0, '人数必须是正整数');
      if (a.type === 'DISBAND_UNITS') {
        requireThat(l.units[a.unitType] >= a.count, '兵力不足');
        l.units[a.unitType] -= a.count;
        s.population.civilians += a.count;
        if (!sizeOf(l.units)) s.legions = s.legions.filter((x) => x !== l);
        return '遣散' + a.count + '名' + def.name;
      }
      requireThat(
        s.population.civilians >= a.count && l.size + a.count <= capacity(l.isImperial),
        '人口不足或超出编制',
      );
      requireThat(
        atLeast(s, def.requiredStage) &&
          (hasBuilding(s, def.requiredBuilding) ||
            (a.unitType === 'light_infantry' && hasBuilding(s, 'barracks'))),
        '缺少征募建筑或爵位不足',
      );
      spend(s, scaled(def.recruitCost, a.count));
      l.units[a.unitType] += a.count;
      s.population.civilians -= a.count;
      if (!l.size) l.movesLeft = 4;
      return '招募' + a.count + '名' + def.name;
    }
    case 'HIRE_CHARACTER': {
      const c = s.tavernCandidates.find((c) => c.id === a.characterId);
      requireThat(c && hasBuilding(s, 'tavern'), '须先建酒馆并选择在场人物');
      spend(s, { gold: c.hireCostGold });
      s.roster.push(c);
      s.tavernCandidates = s.tavernCandidates.filter((x) => x !== c);
      return '聘用' + c.name;
    }
    case 'REGISTER_HEIR': {
      requireThat(a.name.trim(), '继承人姓名不能为空');
      s.heir = { registered: true, name: a.name.trim(), title: a.title.trim() || '法定继承人' };
      return '指定继承人' + s.heir.name;
    }
    case 'ADVANCE_STAGE': {
      const { ok, nextStage, missing } = canAdvanceStage(s);
      requireThat(ok && nextStage, missing.join('、'));
      s.stage = nextStage;
      if (nextStage === 'king') {
        const capital = s.districts.find((d) =>
          d.buildings.some((b) => b.type === 'royal_palace' && b.activeLevel),
        );
        if (capital) capital.kind = 'capital';
      }
      if (nextStage === 'emperor') {
        Object.assign(s.empire, {
          established: true,
          establishedYear: s.year,
          establishedMonth: s.month,
          empireName: a.empireName?.trim() || s.manorName + '帝国',
          imperialLegionCapBonus: 4,
        });
        return '建立' + s.empire.empireName + '，解锁枢密院、总督、臣属治理、帝国军团、法令与世界霸权外交';
      }
      return '晋升为' + STAGE_DEFS[nextStage].title;
    }
    case 'SET_IMPERIAL_DECREE': {
      requireThat(imperial && (!a.decree || Object.hasOwn(IMPERIAL_DECREES, a.decree)), '帝国法令不可用');
      s.empire.activeDecree = a.decree;
      return a.decree ? '颁布' + IMPERIAL_DECREES[a.decree].name : '废止法令';
    }
    case 'ASSIGN_GOVERNOR': {
      const d = s.districts.find((d) => d.id === a.districtId);
      requireThat(imperial && d, '帝国尚未建立或区块不存在');
      s.empire.governors = s.empire.governors.filter((g) => g.districtId !== d.id);
      d.governorId = a.characterId;
      if (a.characterId) {
        availableOfficer(s, a.characterId);
        s.empire.governors.push({
          id: 'gov-' + d.id,
          districtId: d.id,
          characterId: a.characterId,
          policy: a.policy ?? 'balanced',
          autonomy: a.policy === 'growth_focus' ? 70 : 40,
        });
      }
      return d.name + '调整总督任命';
    }
    case 'MARKET_TRADE': {
      const price = RESOURCE_MARKET_PRICES[a.resource];
      requireThat(
        Number.isSafeInteger(a.amount) && a.amount > 0 && price > 1 && Number.isSafeInteger(price * a.amount),
        '交易数量或品类无效',
      );
      if (a.mode === 'buy') {
        spend(s, { gold: price * a.amount });
        s.resources[a.resource] += a.amount;
      } else {
        spend(s, { [a.resource]: a.amount });
        s.resources.gold += Math.floor(price * 0.75 * a.amount);
      }
      return '市场交易完成';
    }
    case 'DIPLOMACY_ACTION':
    case 'VASSAL_ACTION':
      return diplomacy(s, a);
    case 'RESOLVE_EVENT':
      return resolveEvent(s, a.choiceId);
  }
}

function diplomacy(s: GameState, a: Extract<PlayerAction, { type: 'DIPLOMACY_ACTION' | 'VASSAL_ACTION' }>) {
  const f = s.factions.find((f) => f.id === a.factionId && f.alive);
  requireThat(f, '势力已不存在');
  if (a.type === 'VASSAL_ACTION') {
    requireThat(s.empire.established && f.isVassalOfPlayer, '须先建立帝国并收为臣属');
    switch (a.mode) {
      case 'pacify':
        spend(s, { gold: 50 });
        f.vassalLoyalty += 20;
        return '安抚' + f.name;
      case 'levy_troops': {
        const l = playerArmies(s).find((l) => l.size + 20 <= capacity(l.isImperial));
        requireThat(l && f.vassalLoyalty >= 30, '军团编制或忠诚不足');
        l.units.light_infantry += 20;
        f.vassalLoyalty -= 15;
        return f.name + '征调二十人入伍';
      }
      case 'integrate':
        requireThat(f.vassalLoyalty >= 80, '忠诚须达到80');
        spend(s, { gold: 200 });
        for (const h of s.hexes)
          if (h.ownerId === f.id) {
            h.ownerId = 'player';
            reveal(s.hexes, h);
          }
        checkTerritories(s);
        return '整合' + f.name;
    }
  }
  requireThat(!f.isVassalOfPlayer || a.kind === 'improve' || a.kind === 'trade', '请使用臣属管理');
  if (f.atWarWithPlayer) requireThat(a.kind === 'make_peace', '交战中须先议和');
  switch (a.kind) {
    case 'improve':
      requireThat(f.opinion < 100, '好感已满');
      spend(s, { gold: 30 });
      f.opinion += 15 + Math.max(0, ...s.roster.filter((c) => !c.injuredMonthsLeft).map((c) => c.diplomacy));
      return '向' + f.name + '赠礼';
    case 'trade':
      requireThat(!f.hasTradePact && f.opinion >= 20, '已有贸易协定或好感低于20');
      f.hasTradePact = true;
      s.reputation += 3;
      return '与' + f.name + '通商';
    case 'alliance':
      requireThat(!f.hasAlliance && f.opinion >= 60, '已有同盟或好感低于60');
      f.hasAlliance = true;
      s.reputation += 6;
      return '与' + f.name + '结盟';
    case 'demand_vassal':
      requireThat(
        s.empire.established && (f.opinion >= 60 || armySize(s) >= 2 * f.powerRating),
        '须建立帝国且好感达到60或兵力达对方两倍',
      );
      f.hasAlliance = false;
      f.isVassalOfPlayer = true;
      f.vassalLoyalty = 60;
      f.tributeGold = 25;
      return f.name + '宣誓臣服';
    case 'declare_war':
      f.hasTradePact = f.hasAlliance = false;
      f.atWarWithPlayer = true;
      f.opinion = -80;
      s.reputation -= 5;
      return '向' + f.name + '宣战';
    case 'make_peace':
      requireThat(f.atWarWithPlayer, '双方未交战');
      spend(s, { gold: 50 });
      f.atWarWithPlayer = false;
      f.opinion = -15;
      return '与' + f.name + '议和';
  }
}
function finish(s: GameState, type: EndingType) {
  s.ending = { type, turn: s.turn, year: s.year, month: s.month, ...buildEndingEpilogue(s, type) };
}
function resolveEvent(s: GameState, id: string) {
  const event = s.pendingEvent,
    choice = event?.choices.find((c) => c.id === id);
  requireThat(choice && event && armySize(s) >= (choice.requiresMinArmySize ?? 0), '选项无效或军力不足');
  spend(s, choice.cost ?? {});
  const o = choice.outcome;
  addResources(s.resources, o.resourceDelta ?? {});
  for (const k of RESOURCE_KEYS) s.resources[k] = Math.max(0, s.resources[k]);
  s.population.civilians += o.civiliansDelta ?? 0;
  s.population.order += o.orderDelta ?? 0;
  s.reputation += o.reputationDelta ?? 0;
  for (const l of playerArmies(s)) l.morale = clamp(l.morale + (o.moraleDelta ?? 0));
  const f = s.factions.find((f) => f.id === o.factionId);
  if (f) f.opinion += o.opinionDelta ?? 0;
  if (o.grantCharacter && !s.roster.some((c) => c.id === o.grantCharacter?.id)) {
    s.roster.push(structuredClone(o.grantCharacter));
    s.tavernCandidates = s.tavernCandidates.filter((c) => c.id !== o.grantCharacter?.id);
  }
  s.pendingEvent = null;
  if (!s.seenEventIds.includes(event.id)) s.seenEventIds.push(event.id);
  let message = '事件：' + event.title + '，' + o.summaryText;
  const risk = (o.assassinationRisk ?? 0) * (s.empire.activeDecree === 'arcane_inquisition' ? 0.8 : 1);
  if (risk && rng(s)() < risk) {
    if (!s.heir.registered) finish(s, 'halt_defeat');
    else {
      s.lordName = s.heir.name;
      s.heir = { name: '', title: '', registered: false };
      message += '，领主遇刺，' + s.lordName + '继位';
    }
  }
  return message;
}
function eligible(s: GameState) {
  return (
    !s.pendingEvent ||
    s.pendingEvent.choices.some(
      (c) => armySize(s) >= (c.requiresMinArmySize ?? 0) && canAfford(s.resources, c.cost ?? {}),
    )
  );
}
function checkEnding(s: GameState) {
  const alive = s.factions.filter((f) => f.alive);
  const crowns = alive.filter((f) => f.tier === 'kingdom' || f.tier === 'empire');
  if (!armySize(s) && !s.hexes.some((h) => h.ownerId === 'player')) finish(s, 'nameless_defeat');
  else if (s.empire.established && alive.every((f) => f.isVassalOfPlayer)) finish(s, 'world_hegemony_victory');
  else if (
    atLeast(s, 'king') &&
    crowns.length &&
    crowns.every((f) => f.hasAlliance) &&
    alive.every((f) => !f.atWarWithPlayer)
  )
    finish(s, 'co_governance_victory');
}
function endMonth(s: GameState) {
  requireThat(!s.pendingEvent, '请先决断月度事件');
  const bonuses = calculateDistrictBonuses(s);
  const ledger = computeMonthPreview(s, bonuses),
    p = s.population;
  const deficit = s.resources.gold + ledger.net.gold < 0,
    arcaneShort = s.resources.magicMaterials + ledger.net.magicMaterials < 0;
  const labs = bonuses.alchemy;
  addResources(s.resources, ledger.net);
  for (const k of RESOURCE_KEYS) s.resources[k] = Math.max(0, s.resources[k]);
  p.civilians = ledger.populationEnd;
  p.lastGrowth = ledger.populationGrowth;
  p.order = clamp(p.order + ledger.orderDelta);
  p.consecutiveShortageMonths = ledger.foodShortage ? p.consecutiveShortageMonths + 1 : 0;
  p.consecutiveDeficitMonths = deficit ? p.consecutiveDeficitMonths + 1 : 0;
  for (const c of s.roster) c.injuredMonthsLeft = Math.max(0, c.injuredMonthsLeft - 1 - (labs ? 1 : 0));
  for (const l of playerArmies(s)) {
    const penalty =
      (deficit ? 10 : 0) +
      (ledger.foodShortage ? 12 : 0) +
      (arcaneShort && (l.units.mage || l.units.special) ? 15 : 0);
    l.morale = clamp(l.morale + Math.min(10, labs * 4) - penalty);
  }
  const npc = simulateNpcFactionsMonth(s, rng(s));
  s.hexes = npc.hexes;
  s.factions = npc.factions;
  s.legions = npc.legions;
  s.lastWorldMoves = npc.worldChanges;
  ledger.worldChanges = [...npc.worldChanges];
  for (const d of s.districts) {
    if (!s.hexes.some((h) => h.id === d.hexId && h.ownerId === 'player')) continue;
    for (const b of d.buildings)
      if (b.monthsLeft) {
        b.monthsLeft = Math.max(0, b.monthsLeft - 1 - SEASON_EFFECTS[s.season].buildSpeedBonus);
        if (!b.monthsLeft) {
          b.activeLevel = b.level;
          ledger.actionsTaken.push(d.name + '的' + BUILDING_DEFS[b.type].name + '竣工');
        }
      }
  }
  refresh(s);
  s.chronicles.unshift({
    id: 'month-' + s.turn,
    turn: s.turn,
    year: s.year,
    month: s.month,
    season: s.season,
    source: 'deterministic',
    ledger,
    ...buildDeterministicChronicle(s, ledger),
  });
  checkEnding(s);
  if (s.ending) return;
  s.turn++;
  s.turnActions = [];
  if (++s.month > 12) {
    s.month = 1;
    s.year++;
  }
  s.season = getSeasonByMonth(s.month);
  refreshTavern(s);
  refresh(s, true);
  s.pendingEvent = structuredClone(pickMonthEvent(s, rng(s)));
  if (!eligible(s)) s.pendingEvent = null;
}
export function dispatchAction(state: GameState, action: PlayerAction): ActionResult {
  if (state.ending) return { ok: false, state, error: '本局已结束' };
  // 旧编年史只读共享，失败的指令不改变原状态和随机序列。
  const s = { ...structuredClone({ ...state, chronicles: [] }), chronicles: [...state.chronicles] };
  try {
    if (action.type === 'END_MONTH') {
      endMonth(s);
      return { ok: true, state: s, notice: s.ending?.title ?? s.chronicles[0].headline };
    }
    const notice = act(s, action);
    requireThat(eligible(s), '请保留至少一个可用的事件选项');
    s.turnActions.push(notice);
    refresh(s);
    if (!s.ending && !s.population.military && !s.hexes.some((h) => h.ownerId === 'player'))
      finish(s, 'nameless_defeat');
    return { ok: true, state: s, notice: s.ending?.title ?? notice };
  } catch (e) {
    if (e instanceof InvalidAction) return { ok: false, state, error: e.message };
    throw e;
  }
}
export function serializeGameState(s: GameState) {
  return JSON.stringify(s);
}
export function deserializeGameState(raw: string): GameState {
  const parsed = JSON.parse(raw);
  const s: GameState = parsed?.state ?? parsed;
  const validCount = (n: number) => Number.isSafeInteger(n) && n >= 0;
  if (
    s?.version !== 2 ||
    !Object.hasOwn(RACE_MODIFIERS, s.race) ||
    !Object.hasOwn(STAGE_DEFS, s.stage) ||
    !validCount(s.turn) ||
    !s.turn ||
    !validCount(s.year) ||
    !validCount(s.rngState) ||
    !validCount(s.month) ||
    s.month < 1 ||
    s.month > 12 ||
    s.season !== getSeasonByMonth(s.month) ||
    !s.empire ||
    !s.population ||
    !s.resources ||
    !s.heir ||
    !s.previewLedger ||
    !RESOURCE_KEYS.every((k) => validCount(s.resources[k])) ||
    ![
      s.hexes,
      s.districts,
      s.legions,
      s.factions,
      s.roster,
      s.tavernCandidates,
      s.turnActions,
      s.chronicles,
      s.lastWorldMoves,
      s.seenEventIds,
      s.empire.governors,
    ].every(Array.isArray) ||
    !s.hexes.length ||
    s.hexes.some((h) => !h || h.id !== h.q + ',' + h.r || !Object.hasOwn(NODE_YIELD_DEFS, h.nodeType)) ||
    s.districts.some(
      (d) =>
        !d ||
        d.maxBuildings !== 6 ||
        !Array.isArray(d.buildings) ||
        d.buildings.length > 6 ||
        !s.hexes.some((h) => h.id === d.hexId && h.districtId === d.id && h.ownerId === 'player') ||
        d.buildings.some(
          (b) =>
            !b ||
            !Object.hasOwn(BUILDING_DEFS, b.type) ||
            ![1, 2, 3].includes(b.level) ||
            !validCount(b.monthsLeft) ||
            !validCount(b.activeLevel) ||
            b.activeLevel > b.level,
        ),
    ) ||
    s.legions.some(
      (l) =>
        !l?.units ||
        !UNIT_TYPES.every((k) => validCount(l.units[k])) ||
        !s.hexes.some((h) => h.id === l.hexId && h.terrain !== 'ocean'),
    )
  ) {
    throw new Error('存档格式不正确或版本不受支持');
  }
  return s;
}
