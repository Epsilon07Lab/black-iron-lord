import { useState } from 'react';
import {
  X,
  FolderOpen,
  Sparkles,
  Save,
  Trash2,
  Eye,
  EyeOff,
  Loader2,
  CheckCircle2,
  AlertCircle,
  Home,
} from 'lucide-react';
import type { AiChroniclerConfig, GameState, SaveSlotSummary } from '../types/game';
import { getSeasonByMonth } from '../engine';
import { SAVE_SLOTS } from '../services/storage';
import { testAiConnection } from '../services/aiChronicler';
import { RACE_LORE, SEASON_LABELS, STAGE_LORE } from '../content/worldLore';

interface SettingsModalProps {
  initialTab: 'saves' | 'ai';
  currentGame: GameState | null;
  saves: SaveSlotSummary[];
  aiConfig: AiChroniclerConfig;
  onClose: () => void;
  onSaveToSlot: (slotId: string) => void;
  onLoadFromSlot: (slotId: string) => void;
  onDeleteSlot: (slotId: string) => void;
  onReturnToTitle: () => void;
  onUpdateAiConfig: (next: AiChroniclerConfig) => void;
}

function slotLabel(slotId: string): string {
  if (slotId === 'autosave') return '自动档案（每月结束自动保存）';
  const match = /^slot_(\d+)$/.exec(slotId);
  return match ? `手动档案槽 ${match[1]}` : slotId;
}

function fmtDate(ts: number): string {
  try {
    return new Date(ts).toLocaleString('zh-CN', {
      month: '2-digit',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
    });
  } catch {
    return '';
  }
}

export function SettingsModal({
  initialTab,
  currentGame,
  saves,
  aiConfig,
  onClose,
  onSaveToSlot,
  onLoadFromSlot,
  onDeleteSlot,
  onReturnToTitle,
  onUpdateAiConfig,
}: SettingsModalProps) {
  const [tab, setTab] = useState<'saves' | 'ai'>(initialTab);
  const [draftAi, setDraftAi] = useState<AiChroniclerConfig>(aiConfig);
  const [showKey, setShowKey] = useState<boolean>(false);
  const [testing, setTesting] = useState<boolean>(false);
  const [testResult, setTestResult] = useState<{
    ok: boolean;
    message: string;
  } | null>(null);

  const summaryBySlot = new Map(saves.map((s) => [s.slotId, s]));

  const handleTestAi = async () => {
    setTesting(true);
    setTestResult(null);
    try {
      const res = await testAiConnection(draftAi);
      setTestResult(res);
    } catch (err) {
      setTestResult({
        ok: false,
        message: err instanceof Error ? err.message : '连接测试失败',
      });
    } finally {
      setTesting(false);
    }
  };

  const handleSaveAi = (e: React.FormEvent) => {
    e.preventDefault();
    onUpdateAiConfig({
      ...draftAi,
      baseUrl: draftAi.baseUrl.trim(),
      model: draftAi.model.trim(),
      apiKey: draftAi.apiKey.trim(),
      styleNote: draftAi.styleNote.trim(),
    });
  };

  return (
    <div
      className="modal-backdrop"
      role="dialog"
      aria-modal="true"
      aria-labelledby="settings-modal-title"
    >
      <div className="modal-panel is-wide">
        <header className="modal-header">
          <div className="modal-header-title">
            <h2 id="settings-modal-title">档案室与外部 AI 史官配置</h2>
          </div>
          <button
            type="button"
            className="btn btn-xs btn-ghost"
            onClick={onClose}
            aria-label="关闭窗口"
          >
            <X size={16} />
          </button>
        </header>

        <div className="modal-tabs" role="tablist">
          <button
            type="button"
            role="tab"
            aria-selected={tab === 'saves'}
            className={`modal-tab ${tab === 'saves' ? 'is-active' : ''}`}
            onClick={() => setTab('saves')}
          >
            <FolderOpen size={14} />
            <span>本地存档管理</span>
          </button>
          <button
            type="button"
            role="tab"
            aria-selected={tab === 'ai'}
            className={`modal-tab ${tab === 'ai' ? 'is-active' : ''}`}
            onClick={() => setTab('ai')}
          >
            <Sparkles size={14} />
            <span>外部 AI 史官接口</span>
          </button>
        </div>

        <div className="modal-body">
          {tab === 'saves' ? (
            <>
              <div className="save-list">
                {SAVE_SLOTS.map((slotId) => {
                  const summary = summaryBySlot.get(slotId);
                  const isAuto = slotId === 'autosave';
                  const season = summary ? getSeasonByMonth(summary.month) : null;

                  return (
                    <div key={slotId} className="save-row">
                      <div className="save-row-meta">
                        <div className="save-row-title">
                          <span>{slotLabel(slotId)}</span>
                          {summary ? (
                            <>
                              <span className="badge badge-bronze">{summary.manorName}</span>
                              <span className="badge badge-steel">
                                {STAGE_LORE[summary.stage]?.title ?? summary.stage}
                              </span>
                            </>
                          ) : (
                            <span className="badge">空槽位</span>
                          )}
                        </div>
                        {summary && season ? (
                          <>
                            <span className="save-row-sub tabular-nums">
                              {RACE_LORE[summary.race].name} · {summary.lordName} · 第四纪元{' '}
                              {summary.year}年{summary.month}月（{SEASON_LABELS[season]} · 第{' '}
                              {summary.turn} 月）
                            </span>
                            <span className="save-row-time tabular-nums">
                              保存于 {fmtDate(summary.updatedAt)}
                            </span>
                          </>
                        ) : (
                          <span className="save-row-sub">此槽位尚未写入领地档案。</span>
                        )}
                      </div>

                      <div className="save-row-actions">
                        {currentGame && !isAuto && (
                          <button
                            type="button"
                            className="btn btn-xs btn-primary"
                            onClick={() => onSaveToSlot(slotId)}
                          >
                            <Save size={12} />
                            <span>{summary ? '覆盖保存' : '保存至此'}</span>
                          </button>
                        )}
                        {summary && (
                          <>
                            <button
                              type="button"
                              className="btn btn-xs"
                              onClick={() => onLoadFromSlot(slotId)}
                            >
                              读取
                            </button>
                            <button
                              type="button"
                              className="btn btn-xs btn-danger"
                              onClick={() => onDeleteSlot(slotId)}
                              aria-label={`删除${slotLabel(slotId)}`}
                            >
                              <Trash2 size={12} />
                            </button>
                          </>
                        )}
                      </div>
                    </div>
                  );
                })}
              </div>

              {currentGame && (
                <div
                  style={{
                    display: 'flex',
                    justifyContent: 'space-between',
                    alignItems: 'center',
                    paddingTop: 6,
                  }}
                >
                  <span className="section-heading-note">
                    每月结算、事件决断与爵位晋升均会自动更新至「自动档案」。
                  </span>
                  <button
                    type="button"
                    className="btn btn-sm btn-danger"
                    onClick={onReturnToTitle}
                  >
                    <Home size={13} />
                    <span>返回标题页</span>
                  </button>
                </div>
              )}
            </>
          ) : (
            <form onSubmit={handleSaveAi} className="ai-form-grid">
              <div className="heir-toggle-row ai-form-full">
                <label className="checkbox-label">
                  <input
                    type="checkbox"
                    checked={draftAi.enabled}
                    onChange={(e) =>
                      setDraftAi((prev) => ({ ...prev, enabled: e.target.checked }))
                    }
                  />
                  <span>启用外部 OpenAI 兼容 AI 史官（月末异步润色，失败自动回退离线史官）</span>
                </label>
              </div>

              <div className="field-group ai-form-full">
                <label className="field-label" htmlFor="ai-base-url">
                  API Base URL（OpenAI 兼容端点）
                </label>
                <input
                  id="ai-base-url"
                  className="field-input"
                  type="url"
                  value={draftAi.baseUrl}
                  onChange={(e) =>
                    setDraftAi((prev) => ({ ...prev, baseUrl: e.target.value }))
                  }
                  placeholder="https://api.deepseek.com/v1"
                />
              </div>

              <div className="field-group">
                <label className="field-label" htmlFor="ai-api-key">
                  API Key
                </label>
                <div className="password-row">
                  <input
                    id="ai-api-key"
                    className="field-input"
                    type={showKey ? 'text' : 'password'}
                    value={draftAi.apiKey}
                    onChange={(e) =>
                      setDraftAi((prev) => ({ ...prev, apiKey: e.target.value }))
                    }
                    placeholder="sk-..."
                    autoComplete="off"
                  />
                  <button
                    type="button"
                    className="btn btn-sm"
                    onClick={() => setShowKey((prev) => !prev)}
                    aria-label={showKey ? '隐藏密钥' : '显示密钥'}
                  >
                    {showKey ? <EyeOff size={14} /> : <Eye size={14} />}
                  </button>
                </div>
              </div>

              <div className="field-group">
                <label className="field-label" htmlFor="ai-model">
                  模型名称（Model）
                </label>
                <input
                  id="ai-model"
                  className="field-input"
                  type="text"
                  value={draftAi.model}
                  onChange={(e) =>
                    setDraftAi((prev) => ({ ...prev, model: e.target.value }))
                  }
                  placeholder="deepseek-chat"
                />
              </div>

              <div className="field-group ai-form-full">
                <label className="field-label" htmlFor="ai-style-note">
                  史官文风备注
                </label>
                <textarea
                  id="ai-style-note"
                  className="field-textarea"
                  value={draftAi.styleNote}
                  onChange={(e) =>
                    setDraftAi((prev) => ({ ...prev, styleNote: e.target.value }))
                  }
                  placeholder="严肃厚重的黑铁时代奇幻史官笔法，凝练克制，180~260字"
                />
              </div>

              {testResult && (
                <div
                  className="ai-form-full"
                  style={{
                    display: 'flex',
                    alignItems: 'center',
                    gap: 8,
                    padding: '8px 10px',
                    borderRadius: 'var(--radius-sm)',
                    border: `1px solid ${testResult.ok ? 'var(--moss-border)' : 'var(--rust-border)'}`,
                    backgroundColor: testResult.ok ? 'var(--moss-subtle)' : 'var(--rust-subtle)',
                    color: testResult.ok ? 'var(--moss-bright)' : 'var(--rust-bright)',
                    fontSize: 12,
                  }}
                >
                  {testResult.ok ? <CheckCircle2 size={15} /> : <AlertCircle size={15} />}
                  <span>{testResult.message}</span>
                </div>
              )}

              <div
                className="ai-form-full"
                style={{
                  display: 'flex',
                  justifyContent: 'space-between',
                  alignItems: 'center',
                  paddingTop: 4,
                }}
              >
                <button
                  type="button"
                  className="btn btn-sm"
                  disabled={testing || !draftAi.baseUrl.trim() || !draftAi.model.trim()}
                  onClick={handleTestAi}
                >
                  {testing ? (
                    <>
                      <Loader2 size={13} className="spin" />
                      <span>测试连通中...</span>
                    </>
                  ) : (
                    <span>测试连接</span>
                  )}
                </button>
                <button type="submit" className="btn btn-sm btn-primary">
                  <Save size={13} />
                  <span>保存配置</span>
                </button>
              </div>
            </form>
          )}
        </div>

        <footer className="modal-footer">
          <button type="button" className="btn btn-sm" onClick={onClose}>
            关闭
          </button>
        </footer>
      </div>
    </div>
  );
}
