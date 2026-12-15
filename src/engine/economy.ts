import type { GameState, Resources, PartialResources, ResourceKey, TurnLedger, BuildingType } from '../types/game';
import {
  BUILDING_DEFS,
  EMPTY_RESOURCES,
  HOUSING_LEVELS,
  NODE_YIELD_DEFS,
  RACE_MODIFIERS,
  SEASON_EFFECTS,
} from './constants';
import { recomputeLegionStats } from './military';

export const RESOURCE_KEYS = Object.keys(EMPTY_RESOURCES) as ResourceKey[];
export function canAfford(res: Resources, cost: PartialResources) {
  return RESOURCE_KEYS.every(
    (k) => Number.isFinite(cost[k] ?? 0) && (cost[k] ?? 0) >= 0 && res[k] >= (cost[k] ?? 0),
  );
}
export function addResources(res: Resources, delta: PartialResources, factor = 1) {
  for (const k of RESOURCE_KEYS) res[k] += (delta[k] ?? 0) * factor;
  return res;
}
export function payResources(res: Resources, cost: PartialResources) {
  if (!canAfford(res, cost)) throw new RangeError('资源不足');
  return addResources(res, cost, -1);
}
export function scaled(cost: PartialResources, mult: number) {
  const result = addResources({ ...EMPTY_RESOURCES }, cost, mult);
  for (const k of RESOURCE_KEYS) result[k] = Math.ceil(result[k]);
  return result;
}
export function hasBuilding(s: GameState, type: BuildingType) {
  return s.districts.some((d) => d.buildings.some((b) => b.type === type && b.activeLevel > 0));
}
type EconomyState = Omit<GameState, 'previewLedger'>;
export function calculateDistrictBonuses(s: EconomyState) {
  const income = { ...EMPTY_RESOURCES },
    consumption = { ...EMPTY_RESOURCES };
  const season = SEASON_EFFECTS[s.season],
    race = RACE_MODIFIERS[s.race],
    decree = s.empire.activeDecree;
  const defenseByHex: Record<string, number> = {};
  const alerts: string[] = [];
  const factories: { type: BuildingType; level: number; tax: number }[] = [];
  let populationCap = 0,
    populationGrowth = 0,
    orderDelta = 0,
    alchemy = 0;
  const tools = 1 + Math.min(0.25, s.resources.tools * 0.01);
  function produce(output: PartialResources, factor: number, tax = 1, collect = false) {
    for (const k of RESOURCE_KEYS) {
      const amount = output[k];
      if (!amount) continue;
      let mult = factor;
      if (k === 'gold' || k === 'gems')
        mult *= tax * season.tradeMult * race.trade * (decree === 'mercantile_charter' ? 1.25 : 1);
      if (k === 'food') mult *= season.foodMult * (decree === 'pax_cultivation' ? 1.2 : 1);
      if (k === 'magicMaterials' && decree === 'arcane_inquisition') mult *= 1.2;
      if (k === 'weapons' && decree === 'iron_mobilization') mult *= 1.25;
      if (collect) {
        if (k === 'wood' || k === 'herbs') mult *= race.forest;
        if (k === 'stone' || k === 'metal') mult *= race.mining;
        if (k !== 'gold') mult *= tools;
      }
      income[k] += amount * mult;
    }
  }
  for (const h of s.hexes) {
    if (h.ownerId !== 'player') continue;
    const district = s.districts.find((d) => d.hexId === h.id);
    const gov = district && s.empire.governors.find((g) => g.districtId === district.id);
    const official = gov && s.roster.find((c) => c.id === gov.characterId && !c.injuredMonthsLeft);
    const skill = official && gov ? (official.stewardship + gov.autonomy / 10) / 50 : 0;
    const tax = 1 + skill * (gov?.policy === 'tax_focus' ? 2 : 1);
    const growth = 1 + skill * (gov?.policy === 'growth_focus' ? 2 : 1);
    defenseByHex[h.id] = Math.round(skill * (gov?.policy === 'frontier_defense' ? 250 : 50));
    produce(NODE_YIELD_DEFS[h.nodeType].yields, 1, tax, true);
    if (h.nodeType === 'village' || h.nodeType === 'city') {
      populationCap += h.nodeType === 'city' ? 120 : 60;
      populationGrowth += 2 * growth;
    }
    for (const b of district?.buildings ?? []) {
      const level = b.activeLevel;
      if (!level) continue;
      const def = BUILDING_DEFS[b.type];
      defenseByHex[h.id] += def.defenseBonus * level;
      consumption.gold += def.upkeepGold * level;
      if (b.type === 'city_wall') orderDelta += level;
      if (b.type === 'housing') {
        populationCap += HOUSING_LEVELS[level].cap;
        populationGrowth += HOUSING_LEVELS[level].growth * growth;
      } else populationCap += def.popCapBonus * level;
      if (def.consumes) factories.push({ type: b.type, level, tax });
      else produce(def.produces, level, tax, def.category === 'economy');
    }
  }
  // 先入库本月采集物，再逐批扣除原料，多个工厂不能重复使用同一份库存。
  const available = addResources({ ...s.resources }, income);
  for (const k of RESOURCE_KEYS) available[k] = Math.round(available[k]);
  for (const { type, level, tax } of factories) {
    const def = BUILDING_DEFS[type],
      cost = def.consumes!;
    for (let i = 0; i < level; i++) {
      if (!canAfford(available, cost)) {
        alerts.push(def.name + '原料不足，部分或全部停工');
        break;
      }
      payResources(available, cost);
      addResources(consumption, cost);
      produce(def.produces, 1, tax);
      if (type === 'alchemy_lab') alchemy++;
    }
  }
  if (decree === 'pax_cultivation') {
    populationGrowth *= 1.25;
    orderDelta += 2;
  }
  return {
    income,
    consumption,
    populationCap,
    populationGrowth: Math.round(populationGrowth),
    orderDelta,
    defenseByHex,
    alchemy,
    alerts,
  };
}
export function computeMonthPreview(s: EconomyState, districtBonuses = calculateDistrictBonuses(s)): TurnLedger {
  const {
    income,
    consumption,
    populationCap,
    populationGrowth: growth,
    orderDelta,
    alerts,
    alchemy,
  } = districtBonuses;
  const race = RACE_MODIFIERS[s.race],
    decree = s.empire.activeDecree;
  const populationStart = s.population.civilians;
  consumption.food += Math.ceil(populationStart * 0.2 * race.food);
  for (const f of s.factions) {
    if (!f.alive || f.atWarWithPlayer) continue;
    if (f.hasTradePact)
      income.gold +=
        15 * SEASON_EFFECTS[s.season].tradeMult * race.trade * (decree === 'mercantile_charter' ? 1.25 : 1);
    if (f.isVassalOfPlayer) income.gold += f.tributeGold * (decree === 'vassal_levy' ? 1.4 : 1);
  }
  for (const c of s.roster) consumption.gold += c.upkeepGold;
  consumption.gold +=
    Math.max(0, s.hexes.filter((h) => h.ownerId === 'player').length - 10) * (s.empire.hasPrivyCouncil ? 1 : 3);
  for (const l of s.legions) {
    if (l.ownerId !== 'player') continue;
    const stats = recomputeLegionStats(l, s, alchemy > 0);
    consumption.gold += stats.upkeepGold;
    consumption.food += stats.upkeepFood;
    consumption.magicMaterials += stats.upkeepMagic;
  }
  const net = { ...EMPTY_RESOURCES };
  for (const k of RESOURCE_KEYS) {
    income[k] = Math.round(income[k]);
    net[k] = income[k] - consumption[k];
  }
  const foodShortage = s.resources.food + net.food < 0;
  const deficit = s.resources.gold + net.gold < 0;
  if (foodShortage) alerts.push('缺粮，人口流失');
  if (deficit) alerts.push('国库亏空，军心动摇');
  if (s.resources.magicMaterials + net.magicMaterials < 0) alerts.push('魔材短缺，魔法部队士气受损');
  const populationGrowth = foodShortage
    ? Math.trunc(populationStart * 0.97) - populationStart
    : Math.min(growth, Math.max(0, populationCap - populationStart));
  return {
    turn: s.turn,
    year: s.year,
    month: s.month,
    season: s.season,
    income,
    consumption,
    net,
    populationStart,
    populationGrowth,
    populationEnd: populationStart + populationGrowth,
    populationCap,
    foodShortage,
    orderDelta: orderDelta - (foodShortage ? 6 : 0) - (deficit ? 3 : 0),
    actionsTaken: [...s.turnActions],
    worldChanges: [],
    eventSummaries: s.turnActions.filter((a) => a.startsWith('事件：')),
    alerts,
  };
}
