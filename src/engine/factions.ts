import type { FactionState, GameState, HexTile, Legion } from '../types/game';
import { calculateDistrictBonuses } from './economy';
import { getHexNeighbors } from './hexMap';
import {
  applyLosses,
  commander,
  newLegion,
  recomputeLegionStats,
  resolveLegionCombat,
  terrainDefense,
} from './military';

export function updateRelation(f: FactionState) {
  f.opinion = Math.min(100, Math.max(-100, f.opinion));
  f.vassalLoyalty = Math.min(100, Math.max(0, f.vassalLoyalty));
  f.relation = f.isVassalOfPlayer
    ? 'vassal'
    : f.hasAlliance
      ? 'allied'
      : f.atWarWithPlayer
        ? 'hostile'
        : f.opinion >= 20
          ? 'friendly'
          : f.opinion < 0
            ? 'tense'
            : 'neutral';
}
export function checkTerritories(s: GameState) {
  for (const f of s.factions) {
    if (!f.alive) continue;
    const holdings = s.hexes.filter((h) => h.ownerId === f.id);
    if (!holdings.length) {
      f.alive = false;
      f.atWarWithPlayer = f.hasAlliance = f.isVassalOfPlayer = f.hasTradePact = false;
      s.legions = s.legions.filter((l) => l.ownerId !== f.id);
      f.powerRating = 0;
    } else if (!holdings.some((h) => h.id === f.capitalHexId)) f.capitalHexId = holdings[0].id;
  }
}
// 玩家与电脑共用战斗和撤退规则。防守方若失去最后一格，余部随之解散。
export function invade(s: GameState, army: Legion, target: HexTile, roll: () => number) {
  const defenders = s.legions.filter((l) => l.hexId === target.id && l.ownerId !== army.ownerId && l.size);
  const local = target.ownerId === 'player' ? (calculateDistrictBonuses(s).defenseByHex[target.id] ?? 0) : 0;
  const bonus = terrainDefense(target) + local;
  const reports: string[] = [];
  const previous = target.ownerId;
  for (const enemy of defenders.length ? defenders : [null]) {
    if (!enemy && !target.garrisonPower && !local) break;
    const general = enemy ? commander(enemy, s) : null;
    const ward =
      enemy?.ownerId === 'player' && army.units.mage && s.empire.activeDecree === 'arcane_inquisition' ? 1.2 : 1;
    const strength = enemy
      ? ((0.7 * enemy.defense * ward + 0.3 * enemy.attack) * (0.5 + enemy.morale / 160)) /
        (1 + (general?.command ?? 0) * 0.035)
      : 0;
    const battle = resolveLegionCombat(
      army,
      enemy?.units ?? null,
      strength,
      bonus + target.garrisonPower,
      commander(army, s),
      general,
      s.season,
      roll,
    );
    reports.push(battle.summary);
    applyLosses(army, battle.attackerLosses, battle.attackerMoraleDelta);
    if (enemy) {
      applyLosses(enemy, battle.defenderLosses, battle.defenderMoraleDelta);
      if (battle.won) {
        const retreat =
          getHexNeighbors(s.hexes, target.id).find((h) => h.ownerId === enemy.ownerId) ??
          s.hexes.find((h) => h.ownerId === enemy.ownerId && h.id !== target.id);
        if (retreat) {
          enemy.hexId = retreat.id;
          Object.assign(enemy, recomputeLegionStats(enemy, s));
        } else enemy.size = 0;
      }
    }
    s.legions = s.legions.filter((l) => (l !== army && l !== enemy) || l.size > 0);
    if (!battle.won) {
      if (enemy) Object.assign(enemy, recomputeLegionStats(enemy, s));
      return { won: false, summary: reports.join('；') };
    }
    Object.assign(army, recomputeLegionStats(army, s));
    target.garrisonPower = 0;
  }
  if (previous === 'player') {
    s.legions = s.legions.filter((l) => l.hexId !== target.id || l.ownerId !== 'player' || l.size > 0);
    target.districtId = null;
  }
  army.hexId = target.id;
  target.ownerId = army.ownerId;
  target.garrisonPower = 0;
  checkTerritories(s);
  reports.push(army.name + '占领' + target.name);
  return { won: true, summary: reports.join('；') };
}

// 广度优先寻找最近可达边界，返回本月向该目标迈出的第一步。
function firstStep(s: GameState, l: Legion, goal: (h: HexTile) => boolean, pass: (h: HexTile) => boolean) {
  const queue: { id: string; first?: HexTile }[] = [{ id: l.hexId }];
  const seen = new Set([l.hexId]);
  for (const current of queue) {
    for (const h of getHexNeighbors(s.hexes, current.id)) {
      if (seen.has(h.id) || h.terrain === 'ocean') continue;
      seen.add(h.id);
      if (goal(h)) return current.first ?? h;
      if (pass(h)) queue.push({ id: h.id, first: current.first ?? h });
    }
  }
}
export function simulateNpcFactionsMonth(state: GameState, roll: () => number) {
  const s = {
    ...state,
    ...structuredClone({ hexes: state.hexes, factions: state.factions, legions: state.legions }),
  };
  const news: string[] = [],
    urgent: string[] = [];
  const imperial = s.empire.activeDecree;
  const alchemy = calculateDistrictBonuses(s).alchemy > 0;
  for (const f of s.factions) {
    if (!f.alive) continue;
    const territory = s.hexes.filter((h) => h.ownerId === f.id);
    if (!territory.length) continue;
    f.treasury += 12 + territory.length * 4;
    if (imperial === 'mercantile_charter') f.opinion++;
    if (imperial === 'vassal_levy' && f.isVassalOfPlayer) {
      f.vassalLoyalty -= 2;
      if (f.vassalLoyalty <= 0) {
        f.isVassalOfPlayer = f.hasAlliance = f.hasTradePact = false;
        f.atWarWithPlayer = true;
        f.tributeGold = 0;
        urgent.push(f.name + '拒绝纳贡，举兵反叛');
      }
    }
    updateRelation(f);
    let l = s.legions.find((l) => l.ownerId === f.id);
    if (!l) {
      l = newLegion('army-' + f.id, f.shortName + '新军', f.id, f.capitalHexId, { light_infantry: 18 });
      s.legions.push(l);
    }
    const recruits = Math.max(
      0,
      Math.min(4 + Math.floor(roll() * 5), Math.floor(f.treasury / 2), 120 + territory.length * 10 - l.size),
    );
    l.units[roll() < 0.5 ? 'spearman' : 'light_infantry'] += recruits;
    f.treasury -= recruits * 2;
    Object.assign(l, recomputeLegionStats(l, s));
    const own = (h: HexTile) => h.ownerId === f.id;
    const neutral = (h: HexTile) => h.ownerId === null;
    const rival = (h: HexTile) => !!h.ownerId && !own(h) && h.ownerId !== 'player';
    let step = f.atWarWithPlayer
      ? firstStep(
          s,
          l,
          (h) => h.ownerId === 'player',
          (h) => own(h) || neutral(h),
        )
      : undefined;
    // 边界被第三国封死时，敌军仍会沿通向玩家的最短陆路发动攻势。
    if (!step && f.atWarWithPlayer)
      step = firstStep(
        s,
        l,
        (h) => h.ownerId === 'player',
        () => true,
      );
    if (!step && f.personality === 'expansionist' && roll() < 0.2) step = firstStep(s, l, rival, own);
    step ??= firstStep(s, l, neutral, own);
    if (!step && roll() < 0.55) step = firstStep(s, l, rival, own);
    const patrol = getHexNeighbors(s.hexes, l.hexId).filter(own);
    step ??= patrol[Math.floor(roll() * patrol.length)];
    if (step && !own(step)) {
      const rivalName = s.factions.find((other) => other.id === step.ownerId)?.shortName;
      const result = invade(s, l, step, roll);
      f.lastMoveNote = (rivalName ? '与' + rivalName + '交锋，' : '') + result.summary;
    } else {
      if (step) l.hexId = step.id;
      f.lastMoveNote = step ? '向' + step.name + '调防' : '在首府补充' + recruits + '名士兵';
    }
    if (!f.atWarWithPlayer && f.opinion >= 20 && roll() < 0.5) {
      f.opinion = Math.min(100, f.opinion + 1);
      f.lastMoveNote += f.hasTradePact ? '，商队如期抵达' : '，遣使商议通商';
    }
    const note = f.name + '：' + f.lastMoveNote;
    if (f.atWarWithPlayer) urgent.push(note);
    else news.push(note);
  }
  s.legions = s.legions.map((l) => recomputeLegionStats(l, s, alchemy));
  for (const f of s.factions)
    f.powerRating = s.legions.filter((l) => l.ownerId === f.id).reduce((sum, l) => sum + l.size, 0);
  // 轮换常规消息，优先展示边境战事。
  const offset = s.turn % Math.max(1, news.length);
  const worldChanges = [...urgent, ...news.slice(offset), ...news.slice(0, offset)].slice(0, 5);
  if (worldChanges.length < 2)
    worldChanges.push('各地驻军换防，尚有' + s.factions.filter((f) => f.alive).length + '个外邦存续');
  if (worldChanges.length < 2) worldChanges.push('诸国皆已降服，边境战事平息');
  return { hexes: s.hexes, factions: s.factions, legions: s.legions, worldChanges };
}
