import type { GameState, RaceId, SaveSlotSummary, StageId } from '../types/game';
import { deserializeGameState } from '../engine';

const LOCAL_SAVE_PREFIX = 'black_iron_lord_v2_save_';
const SLOT_IDS = ['autosave', 'slot_1', 'slot_2', 'slot_3', 'slot_4'] as const;
const VALID_RACES = new Set<RaceId>(['human', 'elf', 'giant', 'undead']);
const VALID_STAGES = new Set<StageId>(['manor_lord', 'regional_lord', 'duke', 'king', 'emperor']);

export type SaveSlotId = (typeof SLOT_IDS)[number];
export const SAVE_SLOTS: readonly SaveSlotId[] = SLOT_IDS;

interface WrappedSave {
  savedAt: number;
  state: GameState;
}

function extractValidState(raw: string): { state: GameState; savedAt: number | null } | null {
  try {
    const parsed = JSON.parse(raw) as Partial<WrappedSave> | GameState;
    const candidate =
      parsed && typeof parsed === 'object' && 'state' in parsed && parsed.state
        ? parsed.state
        : parsed;
    const validated = deserializeGameState(JSON.stringify(candidate));
    if (!validated || validated.version !== 2) return null;
    if (!VALID_RACES.has(validated.race) || !VALID_STAGES.has(validated.stage)) return null;
    if (
      !validated.manorName ||
      !validated.lordName ||
      !validated.resources ||
      !validated.population ||
      !Array.isArray(validated.hexes) ||
      !Array.isArray(validated.districts)
    ) {
      return null;
    }
    const savedAt =
      parsed && typeof parsed === 'object' && 'savedAt' in parsed && typeof parsed.savedAt === 'number'
        ? parsed.savedAt
        : null;
    return { state: validated, savedAt };
  } catch {
    return null;
  }
}

function parseSummary(slotId: string, raw: string, fallbackTime: number): SaveSlotSummary | null {
  const extracted = extractValidState(raw);
  if (!extracted) return null;
  const { state, savedAt } = extracted;
  return {
    slotId,
    manorName: state.manorName,
    lordName: state.lordName,
    race: state.race,
    stage: state.stage,
    turn: state.turn,
    year: state.year,
    month: state.month,
    updatedAt: savedAt ?? fallbackTime,
  };
}

export async function listSaveSlots(): Promise<SaveSlotSummary[]> {
  if (window.ironLordAPI?.isElectron) {
    const rows = await window.ironLordAPI.listSaves();
    return rows
      .map((r) => parseSummary(r.slotId, r.raw, r.updatedAt))
      .filter((x): x is SaveSlotSummary => x !== null);
  }
  const results: SaveSlotSummary[] = [];
  for (const slotId of SLOT_IDS) {
    const raw = localStorage.getItem(`${LOCAL_SAVE_PREFIX}${slotId}`);
    if (!raw) continue;
    const summary = parseSummary(slotId, raw, Date.now());
    if (summary) results.push(summary);
  }
  return results.sort((a, b) => b.updatedAt - a.updatedAt);
}

export async function saveGameToSlot(slotId: string, state: GameState): Promise<void> {
  const payload: WrappedSave = { savedAt: Date.now(), state };
  const raw = JSON.stringify(payload, null, 2);
  if (window.ironLordAPI?.isElectron) {
    await window.ironLordAPI.writeSave(slotId, raw);
    return;
  }
  localStorage.setItem(`${LOCAL_SAVE_PREFIX}${slotId}`, raw);
}

export async function loadGameFromSlot(slotId: string): Promise<GameState | null> {
  let raw: string | null = null;
  if (window.ironLordAPI?.isElectron) {
    const res = await window.ironLordAPI.readSave(slotId);
    raw = res.ok ? res.raw : null;
  } else {
    raw = localStorage.getItem(`${LOCAL_SAVE_PREFIX}${slotId}`);
  }
  if (!raw) return null;
  const extracted = extractValidState(raw);
  return extracted ? extracted.state : null;
}

export async function deleteSaveSlot(slotId: string): Promise<void> {
  if (window.ironLordAPI?.isElectron) {
    await window.ironLordAPI.deleteSave(slotId);
    return;
  }
  localStorage.removeItem(`${LOCAL_SAVE_PREFIX}${slotId}`);
}
