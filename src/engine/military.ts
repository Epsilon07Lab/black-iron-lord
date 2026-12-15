import type {
  CharacterProfile,
  GameState,
  Legion,
  Season,
  UnitComposition,
  UnitType,
  HexTile,
} from '../types/game';
import { RACE_MODIFIERS, SEASON_EFFECTS, UNIT_DEFS } from './constants';

export const UNIT_TYPES = Object.keys(UNIT_DEFS) as UnitType[];
export function composition(units: Partial<UnitComposition> = {}): UnitComposition {
  return {
    light_infantry: 0,
    heavy_infantry: 0,
    spearman: 0,
    cavalry: 0,
    archer: 0,
    heavy_armor: 0,
    mage: 0,
    special: 0,
    ...units,
  };
}
export function sizeOf(units: UnitComposition) {
  return UNIT_TYPES.reduce((n, k) => n + units[k], 0);
}
export function newLegion(
  id: string,
  name: string,
  ownerId: string,
  hexId: string,
  units: Partial<UnitComposition>,
  isImperial = false,
): Legion {
  return {
    id,
    name,
    ownerId,
    hexId,
    isImperial,
    units: composition(units),
    commanderId: null,
    size: 0,
    attack: 0,
    defense: 0,
    mobility: 0,
    movesLeft: 0,
    morale: 80,
    upkeepGold: 0,
    upkeepFood: 0,
    upkeepMagic: 0,
  };
}
export function commander(l: Legion, state: GameState) {
  return state.roster.find((c) => c.id === l.commanderId && !c.injuredMonthsLeft) ?? null;
}
function leadership(c: CharacterProfile | null) {
  return 1 + (c?.command ?? 0) * 0.035;
}
export function recomputeLegionStats(
  legion: Legion,
  state: Pick<GameState, 'race' | 'season' | 'factions' | 'roster'> & {
    empire: Pick<GameState['empire'], 'activeDecree'>;
    previewLedger?: GameState['previewLedger'];
  },
  alchemy = (state.previewLedger?.consumption?.herbs ?? 0) > 0,
): Legion {
  const player = legion.ownerId === 'player';
  const race = player ? state.race : state.factions.find((f) => f.id === legion.ownerId)?.race;
  const mod = RACE_MODIFIERS[race === 'giant' || race === 'elf' || race === 'undead' ? race : 'human'];
  const decree = player ? state.empire.activeDecree : null;
  const general = state.roster.find((c) => c.id === legion.commanderId && !c.injuredMonthsLeft);
  const season = SEASON_EFFECTS[state.season];
  let atk = 0,
    def = 0,
    speed = 4,
    gold = 0,
    food = 0,
    magic = 0;
  const size = sizeOf(legion.units);
  for (const k of UNIT_TYPES) {
    const count = legion.units[k],
      u = UNIT_DEFS[k];
    if (!count) continue;
    const arcane = k === 'mage' || k === 'special';
    atk +=
      count * u.attack * (k === 'archer' ? mod.archery : arcane ? mod.magic * (alchemy && player ? 1.15 : 1) : 1);
    def += count * u.defense;
    speed = Math.min(speed, u.mobility);
    gold += count * u.upkeepGold;
    food += count * u.upkeepFood;
    magic += count * u.upkeepMagic;
  }
  const bonus = leadership(general ?? null) * (legion.isImperial ? 1.2 : 1);
  const mobility = size ? Math.max(1, speed - season.mobilityPenalty) : 0;
  const upkeep = (v: number) => Math.max(0, Math.ceil(v * season.supplyCostMult - 1e-9));
  return {
    ...legion,
    size,
    attack: Math.round(atk * bonus * mod.attack * (decree === 'iron_mobilization' ? 1.12 : 1)),
    defense: Math.round(def * bonus * mod.defense),
    mobility,
    movesLeft: Math.min(legion.movesLeft, mobility),
    upkeepGold: upkeep(gold * mod.pay * (decree === 'iron_mobilization' ? 0.9 : 1)),
    upkeepFood: upkeep(food * mod.food),
    upkeepMagic: upkeep(magic),
  };
}
export function terrainDefense(h: HexTile) {
  return (
    (h.nodeType === 'fortress' ? 60 : 0) +
    { mountain: 40, hills: 15, forest: 10, swamp: 10, plains: 0, tundra: 5, desert: 0, ocean: 0 }[h.terrain]
  );
}
// 两军中相克兵种相遇的比例，避免一名枪兵克制整支骑兵军团。
function advantage(a: UnitComposition, b: UnitComposition) {
  let pairs = 0;
  for (const k of UNIT_TYPES) for (const target of UNIT_DEFS[k].counters) pairs += a[k] * b[target];
  return 1 + (0.65 * pairs) / Math.max(1, sizeOf(a) * sizeOf(b));
}
function casualties(units: UnitComposition, rate: number) {
  const losses = composition();
  // 累积取整，使小编制混编部队的总伤亡与整军一致。
  let total = 0;
  for (const k of UNIT_TYPES) {
    losses[k] = Math.round((total + units[k]) * rate) - Math.round(total * rate);
    total += units[k];
  }
  return losses;
}
export function applyLosses(l: Legion, losses: UnitComposition, moraleDelta: number) {
  for (const k of UNIT_TYPES) l.units[k] -= losses[k];
  l.size = sizeOf(l.units);
  l.morale = Math.max(0, Math.min(100, l.morale + moraleDelta));
}
export function resolveLegionCombat(
  attacker: Legion,
  defenderUnits: UnitComposition | null,
  defenderPower: number,
  defenderDefenseBonus: number,
  attackerCommander: CharacterProfile | null,
  defenderCommander: CharacterProfile | null,
  season: Season,
  roll: () => number,
) {
  const defenders = defenderUnits ?? composition();
  const combatNoise = () => 0.92 + 0.16 * roll();
  // 已委任的将领在军团面板中计入统率，此处仅为临时带兵者额外计算。
  const command =
    attacker.commanderId && attacker.commanderId === attackerCommander?.id ? 1 : leadership(attackerCommander);
  const attackPower =
    (0.7 * attacker.attack + 0.3 * attacker.defense) *
    command *
    (0.5 + attacker.morale / 160) *
    advantage(attacker.units, defenders) *
    combatNoise();
  const baseDefense =
    defenderPower ||
    UNIT_TYPES.reduce((n, k) => n + defenders[k] * (UNIT_DEFS[k].defense * 0.7 + UNIT_DEFS[k].attack * 0.3), 0);
  const defensePower =
    (baseDefense * leadership(defenderCommander) * advantage(defenders, attacker.units) + defenderDefenseBonus) *
    combatNoise();
  const won = attacker.size > 0 && attackPower > defensePower;
  const share = attackPower / Math.max(1, attackPower + defensePower);
  const pursuit = (units: UnitComposition, speed: number) =>
    (units.cavalry / Math.max(1, sizeOf(units))) * speed * 0.07;
  const enemySpeed = Math.max(
    1,
    Math.min(4, ...UNIT_TYPES.filter((k) => defenders[k]).map((k) => UNIT_DEFS[k].mobility)) -
      SEASON_EFFECTS[season].mobilityPenalty,
  );
  const attackerLosses = casualties(
    attacker.units,
    Math.min(1, (1 - share) * (won ? 0.48 : 1.05) + (won ? 0 : pursuit(defenders, enemySpeed))),
  );
  const defenderLosses = casualties(
    defenders,
    Math.min(1, share * (won ? 1.05 : 0.48) + (won ? pursuit(attacker.units, attacker.mobility) : 0)),
  );
  const summary =
    attacker.name +
    (won ? '获胜' : '败退') +
    '，我军损失' +
    sizeOf(attackerLosses) +
    (defenderUnits ? '，敌军损失' + sizeOf(defenderLosses) : won ? '，守军溃散' : '，守军坚守');
  return {
    won,
    attackPower,
    defensePower,
    attackerLosses,
    defenderLosses,
    attackerMoraleDelta: won ? 8 : -18,
    defenderMoraleDelta: won ? -18 : 8,
    summary,
  };
}
