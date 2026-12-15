import { useCallback, useEffect, useRef, useState } from 'react';
import {
  Map as MapIcon,
  Building2,
  Swords,
  Crown,
  AlertCircle,
  CheckCircle2,
  Info,
} from 'lucide-react';
import type {
  AiChroniclerConfig,
  ChronicleEntry,
  GameState,
  NewGameConfig,
  PlayerAction,
  SaveSlotSummary,
} from './types/game';
import { canAdvanceStage, createNewGame, dispatchAction } from './engine';
import {
  deleteSaveSlot,
  listSaveSlots,
  loadGameFromSlot,
  saveGameToSlot,
} from './services/storage';
import {
  loadAiConfig,
  polishSeasonChronicle,
  saveAiConfig,
} from './services/aiChronicler';
import { RACE_LORE, STAGE_LORE } from './content/worldLore';
import { TitleScreen } from './components/TitleScreen';
import { TopBar } from './components/TopBar';
import { HexMapView } from './components/HexMapView';
import { TerritoryView } from './components/TerritoryView';
import { MilitaryView } from './components/MilitaryView';
import { EmpireDiplomacyView } from './components/EmpireDiplomacyView';
import { ChroniclePane } from './components/ChroniclePane';
import { EventModal } from './components/EventModal';
import { SettingsModal } from './components/SettingsModal';
import { EndingModal } from './components/EndingModal';

type DeskTab = 'map' | 'territory' | 'military' | 'empire';

interface ToastItem {
  id: number;
  kind: 'info' | 'success' | 'error';
  message: string;
}

function isStageAdvanceReady(result: unknown): boolean {
  if (typeof result === 'boolean') return result;
  if (result && typeof result === 'object') {
    const obj = result as Record<string, unknown>;
    if (typeof obj.canAdvance === 'boolean') return obj.canAdvance;
    if (typeof obj.ok === 'boolean') return obj.ok;
    if (typeof obj.eligible === 'boolean') return obj.eligible;
  }
  return false;
}

export function App() {
  const [gameState, setGameState] = useState<GameState | null>(null);
  const [lastConfig, setLastConfig] = useState<NewGameConfig | null>(null);
  const [activeTab, setActiveTab] = useState<DeskTab>('map');
  const [selectedHexId, setSelectedHexId] = useState<string | null>(null);
  const [selectedDistrictId, setSelectedDistrictId] = useState<string | null>(null);
  const [saves, setSaves] = useState<SaveSlotSummary[]>([]);
  const [aiConfig, setAiConfig] = useState<AiChroniclerConfig>(() => loadAiConfig());
  const [settingsOpen, setSettingsOpen] = useState<boolean>(false);
  const [settingsInitialTab, setSettingsInitialTab] = useState<'saves' | 'ai'>('saves');
  const [polishingIds, setPolishingIds] = useState<Set<string>>(() => new Set());
  const [toasts, setToasts] = useState<ToastItem[]>([]);

  const toastSeqRef = useRef<number>(1);
  const sessionTokenRef = useRef<number>(1);
  const gameStateRef = useRef<GameState | null>(null);
  gameStateRef.current = gameState;

  const pushToast = useCallback((kind: ToastItem['kind'], message: string) => {
    const id = toastSeqRef.current++;
    setToasts((prev) => [...prev.slice(-3), { id, kind, message }]);
    window.setTimeout(() => {
      setToasts((prev) => prev.filter((item) => item.id !== id));
    }, 3600);
  }, []);

  const refreshSaves = useCallback(async () => {
    try {
      const list = await listSaveSlots();
      setSaves(list);
    } catch {
      // 忽略首次读取失败
    }
  }, []);

  useEffect(() => {
    void refreshSaves();
  }, [refreshSaves]);

  const runAiPolish = useCallback(
    async (
      snapshot: GameState,
      entry: ChronicleEntry,
      cfg: AiChroniclerConfig,
      manualTrigger: boolean,
      requestSessionToken: number,
    ) => {
      if (!cfg.enabled) {
        if (manualTrigger) {
          pushToast('info', '请先在「存档/史官」中开启并配置外部 AI 史官接口。');
        }
        return;
      }

      setPolishingIds((prev) => {
        const next = new Set(prev);
        next.add(entry.id);
        return next;
      });

      try {
        const res = await polishSeasonChronicle(
          snapshot,
          entry.ledger,
          { headline: entry.headline, body: entry.body },
          cfg,
        );

        if (sessionTokenRef.current !== requestSessionToken) {
          return;
        }

        if (res.source === 'ai') {
          const current = gameStateRef.current;
          if (!current) return;
          const nextChronicles = current.chronicles.map((item) =>
            item.id === entry.id
              ? {
                  ...item,
                  headline: res.headline,
                  body: res.body,
                  source: 'ai' as const,
                }
              : item,
          );
          const nextState: GameState = { ...current, chronicles: nextChronicles };
          gameStateRef.current = nextState;
          setGameState(nextState);
          void saveGameToSlot('autosave', nextState).then(refreshSaves);
          if (manualTrigger) {
            pushToast('success', `第 ${entry.turn} 月编年史已完成 AI 润色。`);
          }
        } else if (res.error) {
          pushToast('info', `AI 史官润色未完成（已保留离线史官记录）：${res.error}`);
        }
      } catch (err) {
        if (sessionTokenRef.current === requestSessionToken) {
          const msg = err instanceof Error ? err.message : '未知错误';
          pushToast('info', `AI 史官连接异常，已保留离线编年史：${msg}`);
        }
      } finally {
        setPolishingIds((prev) => {
          const next = new Set(prev);
          next.delete(entry.id);
          return next;
        });
      }
    },
    [pushToast, refreshSaves],
  );

  const handleStartGame = useCallback(
    (config: NewGameConfig) => {
      sessionTokenRef.current += 1;
      setPolishingIds(new Set());
      const created = createNewGame(config);
      setLastConfig(config);
      gameStateRef.current = created;
      setGameState(created);
      const startHex = created.hexes.find(
        (h) => h.ownerId === 'player' && h.nodeType === 'manor_seat',
      );
      setSelectedHexId(startHex?.id ?? null);
      setSelectedDistrictId(created.districts[0]?.id ?? null);
      setActiveTab('map');
      pushToast(
        'success',
        `${created.manorName} 建领敕令生效，第四纪元 ${created.year}年${created.month}月启程。`,
      );
      void saveGameToSlot('autosave', created).then(refreshSaves);
    },
    [pushToast, refreshSaves],
  );

  const handleAction = useCallback(
    (action: PlayerAction) => {
      const current = gameStateRef.current;
      if (!current) return;
      const activeSessionToken = sessionTokenRef.current;
      const prevTopChronicleId = current.chronicles[0]?.id ?? null;
      const result = dispatchAction(current, action);

      if (!result.ok) {
        pushToast('error', result.error ?? '该政令当前无法执行。');
        return;
      }

      gameStateRef.current = result.state;
      setGameState(result.state);
      if (result.notice) {
        pushToast('info', result.notice);
      }

      if (action.type === 'EXPAND_DISTRICT') {
        const newlyAdded = result.state.districts.find(
          (d) => d.hexId === action.hexId,
        );
        if (newlyAdded) setSelectedDistrictId(newlyAdded.id);
      }

      const shouldAutosave =
        action.type === 'END_MONTH' ||
        action.type === 'RESOLVE_EVENT' ||
        action.type === 'ADVANCE_STAGE' ||
        result.state.ending !== null;

      if (shouldAutosave) {
        void saveGameToSlot('autosave', result.state)
          .then(refreshSaves)
          .catch(() => {
            pushToast('error', '自动存档写入失败，请稍后手动备份。');
          });
      }

      if (action.type === 'END_MONTH') {
        const latest = result.state.chronicles[0];
        if (
          aiConfig.enabled &&
          latest &&
          latest.id !== prevTopChronicleId &&
          latest.source === 'deterministic'
        ) {
          void runAiPolish(result.state, latest, aiConfig, false, activeSessionToken);
        }
      }
    },
    [aiConfig, pushToast, refreshSaves, runAiPolish],
  );

  const handleManualPolish = useCallback(
    (entry: ChronicleEntry) => {
      const current = gameStateRef.current;
      if (!current) return;
      void runAiPolish(current, entry, aiConfig, true, sessionTokenRef.current);
    },
    [aiConfig, runAiPolish],
  );

  const handleSaveToSlot = useCallback(
    async (slotId: string) => {
      const current = gameStateRef.current;
      if (!current) return;
      try {
        await saveGameToSlot(slotId, current);
        await refreshSaves();
        pushToast('success', '当前领地档案已保存。');
      } catch {
        pushToast('error', '写入存档失败。');
      }
    },
    [pushToast, refreshSaves],
  );

  const handleLoadFromSlot = useCallback(
    async (slotId: string) => {
      try {
        const loaded = await loadGameFromSlot(slotId);
        if (!loaded) {
          pushToast('error', '存档文件损坏或不存在。');
          return;
        }
        sessionTokenRef.current += 1;
        setPolishingIds(new Set());
        gameStateRef.current = loaded;
        setGameState(loaded);
        setSettingsOpen(false);
        const startHex = loaded.hexes.find(
          (h) => h.ownerId === 'player' && h.nodeType === 'manor_seat',
        );
        setSelectedHexId(startHex?.id ?? null);
        setSelectedDistrictId(loaded.districts[0]?.id ?? null);
        setActiveTab('map');
        pushToast(
          'success',
          `已载入档案：${loaded.manorName}（${loaded.year}年${loaded.month}月 · 第 ${loaded.turn} 月）。`,
        );
      } catch {
        pushToast('error', '读取存档失败。');
      }
    },
    [pushToast],
  );

  const handleDeleteSlot = useCallback(
    async (slotId: string) => {
      try {
        await deleteSaveSlot(slotId);
        await refreshSaves();
        pushToast('info', '存档已删除。');
      } catch {
        pushToast('error', '删除存档失败。');
      }
    },
    [pushToast, refreshSaves],
  );

  const handleUpdateAiConfig = useCallback(
    (next: AiChroniclerConfig) => {
      saveAiConfig(next);
      setAiConfig(next);
      pushToast(
        'success',
        next.enabled
          ? '外部 AI 史官配置已保存并启用。'
          : 'AI 史官配置已保存（当前为离线史官模式）。',
      );
    },
    [pushToast],
  );

  const handleReturnToTitle = useCallback(() => {
    sessionTokenRef.current += 1;
    setPolishingIds(new Set());
    setSettingsOpen(false);
    gameStateRef.current = null;
    setGameState(null);
    void refreshSaves();
  }, [refreshSaves]);

  const handleStartFreshCampaign = useCallback(() => {
    if (lastConfig) {
      const { seed: _oldSeed, ...rest } = lastConfig;
      void _oldSeed;
      handleStartGame({ ...rest, seed: Date.now() & 0x7fffffff });
      return;
    }
    handleReturnToTitle();
  }, [handleReturnToTitle, handleStartGame, lastConfig]);

  const openSettings = (tab: 'saves' | 'ai') => {
    setSettingsInitialTab(tab);
    setSettingsOpen(true);
    void refreshSaves();
  };

  if (!gameState) {
    return (
      <>
        <TitleScreen
          saves={saves}
          onStartGame={handleStartGame}
          onLoadSave={(slotId) => void handleLoadFromSlot(slotId)}
          onDeleteSave={(slotId) => void handleDeleteSlot(slotId)}
          onOpenAiSettings={() => openSettings('ai')}
        />

        {settingsOpen && (
          <SettingsModal
            initialTab={settingsInitialTab}
            currentGame={null}
            saves={saves}
            aiConfig={aiConfig}
            onClose={() => setSettingsOpen(false)}
            onSaveToSlot={(slotId) => void handleSaveToSlot(slotId)}
            onLoadFromSlot={(slotId) => void handleLoadFromSlot(slotId)}
            onDeleteSlot={(slotId) => void handleDeleteSlot(slotId)}
            onReturnToTitle={handleReturnToTitle}
            onUpdateAiConfig={handleUpdateAiConfig}
          />
        )}

        <ToastStack toasts={toasts} />
      </>
    );
  }

  const ownedHexCount = gameState.hexes.filter((h) => h.ownerId === 'player').length;
  const playerLegions = gameState.legions.filter((l) => l.ownerId === 'player');
  const totalArmy = playerLegions.reduce((s, l) => s + l.size, 0);
  const isFoodShortage =
    gameState.race !== 'undead' && gameState.previewLedger.foodShortage;
  const stageAdvanceReady =
    gameState.stage !== 'emperor' &&
    isStageAdvanceReady(canAdvanceStage(gameState) as unknown);

  return (
    <div className="desk-shell">
      <TopBar
        state={gameState}
        aiConfig={aiConfig}
        onEndMonth={() => handleAction({ type: 'END_MONTH' })}
        onOpenSettings={() => openSettings('saves')}
      />

      <div className="desk-body">
        <nav className="nav-rail" aria-label="领地战略导航">
          <div className="nav-list">
            <button
              type="button"
              className={`nav-item ${activeTab === 'map' ? 'is-active' : ''}`}
              onClick={() => setActiveTab('map')}
            >
              <span className="nav-item-main">
                <MapIcon size={15} />
                <span>六边形地图</span>
              </span>
              <span className="nav-item-count tabular-nums">{ownedHexCount}格</span>
            </button>

            <button
              type="button"
              className={`nav-item ${activeTab === 'territory' ? 'is-active' : ''}`}
              onClick={() => setActiveTab('territory')}
            >
              <span className="nav-item-main">
                <Building2 size={15} />
                <span>领地与建设</span>
              </span>
              {isFoodShortage ? (
                <span className="badge badge-rust">缺粮</span>
              ) : (
                <span className="nav-item-count tabular-nums">
                  {gameState.districts.length}区
                </span>
              )}
            </button>

            <button
              type="button"
              className={`nav-item ${activeTab === 'military' ? 'is-active' : ''}`}
              onClick={() => setActiveTab('military')}
            >
              <span className="nav-item-main">
                <Swords size={15} />
                <span>军团与人物</span>
              </span>
              <span className="nav-item-count tabular-nums">{totalArmy}</span>
            </button>

            <button
              type="button"
              className={`nav-item ${activeTab === 'empire' ? 'is-active' : ''}`}
              onClick={() => setActiveTab('empire')}
            >
              <span className="nav-item-main">
                <Crown size={15} />
                <span>外交与帝国</span>
              </span>
              {stageAdvanceReady ? (
                <span className="badge badge-bronze">可晋升</span>
              ) : gameState.empire.established ? (
                <span className="badge badge-arcane">帝国</span>
              ) : (
                <span className="nav-item-count">
                  {STAGE_LORE[gameState.stage].badge}
                </span>
              )}
            </button>
          </div>

          <div className="nav-summary tabular-nums" aria-label="领地战略简报">
            {gameState.empire.established && (
              <div className="nav-stat-block">
                <div className="nav-stat-row">
                  <span>世界霸权</span>
                  <strong>{gameState.empire.hegemonyScore}%</strong>
                </div>
                <div className="progress-track">
                  <div
                    className="progress-fill"
                    style={{
                      width: `${Math.min(100, Math.max(0, gameState.empire.hegemonyScore))}%`,
                    }}
                  />
                </div>
              </div>
            )}

            <div className="nav-stat-block">
              <div className="nav-stat-row">
                <span>外交信誉</span>
                <strong>
                  {gameState.reputation >= 0
                    ? `+${gameState.reputation}`
                    : gameState.reputation}
                </strong>
              </div>
              <div className="progress-track">
                <div
                  className={`progress-fill ${
                    gameState.reputation >= 0 ? 'is-moss' : 'is-rust'
                  }`}
                  style={{
                    width: `${Math.min(100, Math.max(0, (gameState.reputation + 100) / 2))}%`,
                  }}
                />
              </div>
            </div>

            <div className="nav-stat-row">
              <span>领土 / 区块</span>
              <strong>
                {ownedHexCount} 格 / {gameState.districts.length} 区
              </strong>
            </div>

            <div className="nav-stat-row">
              <span>现役军团</span>
              <strong>
                {playerLegions.length} 支（{totalArmy}人）
              </strong>
            </div>

            <div className="nav-stat-row">
              <span>存活列强</span>
              <strong>
                {gameState.factions.filter((f) => f.alive).length} 国
              </strong>
            </div>

            <div className="nav-lord-foot">
              <span
                style={{
                  color: 'var(--ink-secondary)',
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: 4,
                }}
              >
                <Crown size={11} />
                <span>
                  {gameState.lordName} · {RACE_LORE[gameState.race].name}
                </span>
              </span>
              <span>爵位：{STAGE_LORE[gameState.stage].title}</span>
              <span>
                继承人：
                {gameState.heir.registered ? gameState.heir.name : '未册封（高危）'}
              </span>
            </div>
          </div>
        </nav>

        <main className={`center-stage ${activeTab === 'map' ? 'is-map-mode' : ''}`}>
          {activeTab === 'map' && (
            <HexMapView
              state={gameState}
              selectedHexId={selectedHexId}
              onSelectHex={setSelectedHexId}
              onAction={handleAction}
              onJumpToDistrict={(districtId) => {
                setSelectedDistrictId(districtId);
                setActiveTab('territory');
              }}
              onJumpToMilitary={() => setActiveTab('military')}
            />
          )}

          {activeTab === 'territory' && (
            <TerritoryView
              state={gameState}
              selectedDistrictId={selectedDistrictId}
              onSelectDistrict={setSelectedDistrictId}
              onAction={handleAction}
              onJumpToMap={() => setActiveTab('map')}
              onJumpToEmpire={() => setActiveTab('empire')}
            />
          )}

          {activeTab === 'military' && (
            <MilitaryView
              state={gameState}
              onAction={handleAction}
              onLocateHex={(hexId) => {
                setSelectedHexId(hexId);
                setActiveTab('map');
              }}
            />
          )}

          {activeTab === 'empire' && (
            <EmpireDiplomacyView state={gameState} onAction={handleAction} />
          )}
        </main>

        <ChroniclePane
          state={gameState}
          aiConfig={aiConfig}
          polishingIds={polishingIds}
          onPolishEntry={handleManualPolish}
        />
      </div>

      {gameState.pendingEvent && !gameState.ending && (
        <EventModal
          event={gameState.pendingEvent}
          state={gameState}
          onChoose={(choiceId) =>
            handleAction({ type: 'RESOLVE_EVENT', choiceId })
          }
        />
      )}

      {gameState.ending && (
        <EndingModal
          state={gameState}
          onReturnToTitle={handleReturnToTitle}
          onStartFreshCampaign={handleStartFreshCampaign}
        />
      )}

      {settingsOpen && (
        <SettingsModal
          initialTab={settingsInitialTab}
          currentGame={gameState}
          saves={saves}
          aiConfig={aiConfig}
          onClose={() => setSettingsOpen(false)}
          onSaveToSlot={(slotId) => void handleSaveToSlot(slotId)}
          onLoadFromSlot={(slotId) => void handleLoadFromSlot(slotId)}
          onDeleteSlot={(slotId) => void handleDeleteSlot(slotId)}
          onReturnToTitle={handleReturnToTitle}
          onUpdateAiConfig={handleUpdateAiConfig}
        />
      )}

      <ToastStack toasts={toasts} />
    </div>
  );
}

function ToastStack({ toasts }: { toasts: ToastItem[] }) {
  if (toasts.length === 0) return null;
  return (
    <div className="toast-stack" aria-live="polite" aria-atomic="true">
      {toasts.map((toast) => (
        <div key={toast.id} className={`toast-item is-${toast.kind}`}>
          {toast.kind === 'error' ? (
            <AlertCircle size={14} className="metric-icon is-rust" />
          ) : toast.kind === 'success' ? (
            <CheckCircle2 size={14} className="metric-icon is-moss" />
          ) : (
            <Info size={14} className="metric-icon" />
          )}
          <span>{toast.message}</span>
        </div>
      ))}
    </div>
  );
}
