import {
  BookOpen,
  Feather,
  Sparkles,
  Loader2,
  AlertCircle,
  ChevronRight,
  Globe,
} from 'lucide-react';
import type { AiChroniclerConfig, ChronicleEntry, GameState, ResourceKey } from '../types/game';
import { RESOURCE_LORE, SEASON_LABELS } from '../content/worldLore';

interface ChroniclePaneProps {
  state: GameState;
  aiConfig: AiChroniclerConfig;
  polishingIds: ReadonlySet<string>;
  onPolishEntry: (entry: ChronicleEntry) => void;
}

const PREVIEW_KEYS: ResourceKey[] = ['gold', 'food', 'wood', 'stone', 'metal', 'weapons'];

function fmtSigned(n: number): string {
  const r = Math.round(n);
  return r > 0 ? `+${r}` : `${r}`;
}

function signedCls(n: number): string {
  const r = Math.round(n);
  if (r > 0) return 'delta-pos';
  if (r < 0) return 'delta-neg';
  return 'delta-zero';
}

export function ChroniclePane({
  state,
  aiConfig,
  polishingIds,
  onPolishEntry,
}: ChroniclePaneProps) {
  const { previewLedger, turnActions, chronicles, lastWorldMoves } = state;

  return (
    <aside className="chronicle-rail" aria-label="皇家史官编年史与本月流水">
      <section className="chronicle-preview">
        <div className="chronicle-section-title">
          <span>本月预计流水</span>
          <span className="badge tabular-nums">
            {state.year}年{state.month}月 · 第{state.turn}月
          </span>
        </div>

        <div className="preview-grid tabular-nums">
          {PREVIEW_KEYS.map((key) => {
            const net = previewLedger.net[key] ?? 0;
            return (
              <div key={key} className="preview-item">
                <span>{RESOURCE_LORE[key].shortName}净额</span>
                <strong className={signedCls(net)}>{fmtSigned(net)}</strong>
              </div>
            );
          })}
          <div className="preview-item">
            <span>人口净增</span>
            <strong className={signedCls(previewLedger.populationGrowth)}>
              {fmtSigned(previewLedger.populationGrowth)}/月
            </strong>
          </div>
          <div className="preview-item">
            <span>治安变动</span>
            <strong className={signedCls(previewLedger.orderDelta)}>
              {fmtSigned(previewLedger.orderDelta)}
            </strong>
          </div>
        </div>

        {previewLedger.alerts.length > 0 && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
            {previewLedger.alerts.map((alert) => (
              <span
                key={alert}
                className="turn-action-line delta-neg"
                style={{ fontWeight: 500 }}
              >
                <AlertCircle size={11} style={{ flexShrink: 0, marginTop: 2 }} />
                <span>{alert}</span>
              </span>
            ))}
          </div>
        )}

        <div className="turn-actions-log" aria-label="本月已执行政令">
          {turnActions.length === 0 ? (
            <span className="turn-action-line" style={{ color: 'var(--ink-muted)' }}>
              本月尚未颁布政令，可在地图与各署自由调度。
            </span>
          ) : (
            turnActions.map((act, idx) => (
              <span key={`${idx}-${act}`} className="turn-action-line">
                <ChevronRight size={10} style={{ flexShrink: 0, marginTop: 3 }} />
                <span>{act}</span>
              </span>
            ))
          )}
        </div>

        {lastWorldMoves.length > 0 && (
          <div className="turn-actions-log" aria-label="世界列强最新动向">
            <span className="turn-action-line" style={{ color: 'var(--bronze-bright)', fontWeight: 600 }}>
              <Globe size={10} style={{ flexShrink: 0, marginTop: 3 }} />
              <span>上月列强动向</span>
            </span>
            {lastWorldMoves.slice(0, 3).map((mv, idx) => (
              <span key={`${idx}-${mv}`} className="turn-action-line">
                <span>· {mv}</span>
              </span>
            ))}
          </div>
        )}
      </section>

      <div className="chronicle-feed-head">
        <span className="chronicle-section-title" style={{ gap: 6 }}>
          <BookOpen size={13} className="metric-icon" />
          <span>皇家史官编年史</span>
        </span>
        <span className="section-heading-note tabular-nums">
          共 {chronicles.length} 卷
        </span>
      </div>

      <div className="chronicle-feed">
        {chronicles.length === 0 ? (
          <div className="empty-state" style={{ margin: 12 }}>
            初登领地，史卷待启。点击「进入下月」后，皇家史官将在此录下第一卷月度纪事。
          </div>
        ) : (
          chronicles.map((entry) => {
            const isPolishing = polishingIds.has(entry.id);
            const showPolishBtn =
              aiConfig.enabled && entry.source === 'deterministic';

            return (
              <article key={entry.id} className="chronicle-entry">
                <div className="chronicle-meta tabular-nums">
                  <span>
                    第 {entry.turn} 月 · {entry.year}年{entry.month}月（{SEASON_LABELS[entry.season]}）
                  </span>
                  {entry.source === 'ai' ? (
                    <span className="badge badge-bronze">
                      <Sparkles size={10} />
                      <span>AI 润色</span>
                    </span>
                  ) : (
                    <span className="badge">
                      <Feather size={10} />
                      <span>离线史官</span>
                    </span>
                  )}
                </div>

                <h3 className="chronicle-headline">{entry.headline}</h3>
                <p className="chronicle-body">{entry.body}</p>

                <div className="chronicle-foot tabular-nums">
                  <span>
                    金 {fmtSigned(entry.ledger.net.gold)} · 粮{' '}
                    {fmtSigned(entry.ledger.net.food)} · 人口{' '}
                    {fmtSigned(entry.ledger.populationGrowth)}
                  </span>

                  {showPolishBtn && (
                    <button
                      type="button"
                      className="btn btn-xs"
                      disabled={isPolishing}
                      onClick={() => onPolishEntry(entry)}
                      title="使用已配置的外部 AI 接口润色本月编年史"
                    >
                      {isPolishing ? (
                        <>
                          <Loader2 size={11} className="spin" />
                          <span>润色中</span>
                        </>
                      ) : (
                        <>
                          <Sparkles size={11} />
                          <span>AI 润色</span>
                        </>
                      )}
                    </button>
                  )}
                </div>
              </article>
            );
          })
        )}
      </div>
    </aside>
  );
}
