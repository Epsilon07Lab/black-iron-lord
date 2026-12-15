import { Award, ShieldAlert, Home, RotateCcw } from 'lucide-react';
import type { EndingType, GameState } from '../types/game';
import { getSeasonByMonth } from '../engine';
import { RACE_LORE, SEASON_LABELS, STAGE_LORE } from '../content/worldLore';

interface EndingModalProps {
  state: GameState;
  onReturnToTitle: () => void;
  onStartFreshCampaign: () => void;
}

const VICTORY_TYPES: ReadonlySet<EndingType> = new Set([
  'world_hegemony_victory',
  'co_governance_victory',
]);

const ENDING_LABELS: Record<EndingType, string> = {
  world_hegemony_victory: '世界霸权统御胜利',
  co_governance_victory: '列强共治秩序胜利',
  nameless_defeat: '无名倾覆终局',
  halt_defeat: '断嗣停止终局',
};

export function EndingModal({
  state,
  onReturnToTitle,
  onStartFreshCampaign,
}: EndingModalProps) {
  const { ending } = state;
  if (!ending) return null;

  const isVictory = VICTORY_TYPES.has(ending.type);
  const season = getSeasonByMonth(ending.month);
  const totalPop = state.population.civilians + state.population.military;
  const ownedHexCount = state.hexes.filter((h) => h.ownerId === 'player').length;
  const realmTitle =
    state.empire.established && state.empire.empireName
      ? state.empire.empireName
      : state.manorName;

  const paragraphs = ending.epilogue
    .split(/\n{2,}/)
    .map((p) => p.trim())
    .filter(Boolean);

  return (
    <div
      className="modal-backdrop"
      role="dialog"
      aria-modal="true"
      aria-labelledby="ending-modal-title"
    >
      <div className="modal-panel is-wide">
        <header className={`ending-banner ${isVictory ? '' : 'is-defeat'}`}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 7, flexWrap: 'wrap' }}>
            <span className={`badge ${isVictory ? 'badge-bronze' : 'badge-rust'}`}>
              {isVictory ? <Award size={12} /> : <ShieldAlert size={12} />}
              <span>{ENDING_LABELS[ending.type]}</span>
            </span>
            <span className="badge tabular-nums">
              第四纪元 {ending.year}年{ending.month}月（{SEASON_LABELS[season]}）· 历经{' '}
              {ending.turn} 月
            </span>
          </div>
          <h2 id="ending-modal-title" style={{ fontSize: 19, marginTop: 4 }}>
            {ending.title}
          </h2>
          <p className="title-subtitle">
            {realmTitle} · {RACE_LORE[state.race].name} · {state.lordName}（
            {STAGE_LORE[state.stage].title}）
          </p>
        </header>

        <div className="modal-body">
          <div className="ending-stats-grid tabular-nums" aria-label="终局核心战绩">
            <div className="ending-stat">
              <div className="kpi-label">统御月数</div>
              <div className="kpi-value">{ending.turn} 月</div>
            </div>
            <div className="ending-stat">
              <div className="kpi-label">掌控领土</div>
              <div className="kpi-value">
                {ownedHexCount} 格 / {state.districts.length} 区块
              </div>
            </div>
            <div className="ending-stat">
              <div className="kpi-label">终局人口</div>
              <div className="kpi-value">{totalPop}</div>
            </div>
            <div className="ending-stat">
              <div className="kpi-label">霸权 / 信誉</div>
              <div className="kpi-value">
                {state.empire.hegemonyScore}% ·{' '}
                {state.reputation >= 0 ? `+${state.reputation}` : state.reputation}
              </div>
            </div>
          </div>

          <div className="ending-epilogue">
            {paragraphs.map((para, idx) => (
              <div key={idx} className="ending-paragraph">
                {para}
              </div>
            ))}
          </div>
        </div>

        <footer className="modal-footer">
          <button type="button" className="btn btn-sm" onClick={onReturnToTitle}>
            <Home size={14} />
            <span>返回标题与存档</span>
          </button>
          <button
            type="button"
            className="btn btn-sm btn-primary"
            onClick={onStartFreshCampaign}
          >
            <RotateCcw size={14} />
            <span>开启新局</span>
          </button>
        </footer>
      </div>
    </div>
  );
}
