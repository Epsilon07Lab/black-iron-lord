import { useState } from 'react';
import {
  Crown,
  FolderOpen,
  Trash2,
  ScrollText,
  Shield,
  Swords,
  Play,
  Sparkles,
} from 'lucide-react';
import type { NewGameConfig, RaceId, SaveSlotSummary } from '../types/game';
import { getSeasonByMonth } from '../engine';
import { RACE_LORE, SEASON_LABELS, STAGE_LORE } from '../content/worldLore';

interface TitleScreenProps {
  saves: SaveSlotSummary[];
  onStartGame: (config: NewGameConfig) => void;
  onLoadSave: (slotId: string) => void;
  onDeleteSave: (slotId: string) => void;
  onOpenAiSettings: () => void;
}

const RACE_ORDER: RaceId[] = ['human', 'elf', 'giant', 'undead'];

function formatTimestamp(ts: number): string {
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

function slotDisplayName(slotId: string): string {
  if (slotId === 'autosave') return '自动档案';
  const match = /^slot_(\d+)$/.exec(slotId);
  return match ? `档案槽 ${match[1]}` : slotId;
}

export function TitleScreen({
  saves,
  onStartGame,
  onLoadSave,
  onDeleteSave,
  onOpenAiSettings,
}: TitleScreenProps) {
  const [race, setRace] = useState<RaceId>('human');
  const [manorName, setManorName] = useState<string>(RACE_LORE.human.defaultManor);
  const [lordName, setLordName] = useState<string>(RACE_LORE.human.defaultLord);
  const [registerHeir, setRegisterHeir] = useState<boolean>(true);
  const [heirName, setHeirName] = useState<string>(RACE_LORE.human.defaultHeir);
  const [customEdited, setCustomEdited] = useState<{
    manor: boolean;
    lord: boolean;
    heir: boolean;
  }>({ manor: false, lord: false, heir: false });

  const handleSelectRace = (nextRace: RaceId) => {
    setRace(nextRace);
    const lore = RACE_LORE[nextRace];
    if (!customEdited.manor) setManorName(lore.defaultManor);
    if (!customEdited.lord) setLordName(lore.defaultLord);
    if (!customEdited.heir) setHeirName(lore.defaultHeir);
  };

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    const lore = RACE_LORE[race];
    onStartGame({
      race,
      manorName: manorName.trim() || lore.defaultManor,
      lordName: lordName.trim() || lore.defaultLord,
      registerHeir,
      heirName: registerHeir ? heirName.trim() || lore.defaultHeir : '',
      seed: (Date.now() ^ Math.floor(Math.random() * 0x7fffffff)) & 0x7fffffff,
    });
  };

  return (
    <div className="title-screen">
      <header className="title-banner">
        <div className="title-brand">
          <div className="title-emblem" aria-hidden="true">
            <Crown size={22} />
          </div>
          <div>
            <h1>黑铁领主：魔法世界 · 大战略版</h1>
            <p className="title-subtitle">
              第四纪元 1952 · 蜂窝六边形双大陆推演 · 五阶段爵位晋升与完整帝国统治
            </p>
          </div>
        </div>
        <button type="button" className="btn btn-sm" onClick={onOpenAiSettings}>
          <ScrollText size={14} />
          <span>AI 史官设置</span>
        </button>
      </header>

      <main className="title-workspace">
        <section className="title-setup-pane" aria-label="开局建领配置">
          <div className="section-heading">
            <h2>
              <Shield size={16} />
              <span>择族启封 · 奠定领主基业</span>
            </h2>
            <span className="section-heading-note">
              1 回合 = 1 个月 · 由资源、人力与军团机动决定调度 · 庄园与附庸村庄双区块起步
            </span>
          </div>

          <div className="race-grid" role="radiogroup" aria-label="可选种族">
            {RACE_ORDER.map((id) => {
              const lore = RACE_LORE[id];
              const isSelected = race === id;
              return (
                <button
                  key={id}
                  type="button"
                  role="radio"
                  aria-checked={isSelected}
                  className={`race-option ${isSelected ? 'is-selected' : ''}`}
                  onClick={() => handleSelectRace(id)}
                >
                  <div className="race-option-head">
                    <span className="race-option-name">{lore.name}</span>
                    <span className="race-option-sub">{lore.subtitle}</span>
                  </div>
                  <p className="race-option-summary">{lore.summary}</p>
                  <div className="race-traits-row">
                    {lore.strengths.slice(0, 2).map((s) => (
                      <span key={s} className="badge badge-moss">
                        {s}
                      </span>
                    ))}
                    {lore.weaknesses.slice(0, 1).map((w) => (
                      <span key={w} className="badge badge-rust">
                        {w}
                      </span>
                    ))}
                  </div>
                  <div className="race-stats-strip">
                    <span className="badge badge-arcane">
                      <Swords size={10} />
                      <span>特兵：{lore.specialUnitName}</span>
                    </span>
                    <span>{lore.specialUnitDesc}</span>
                  </div>
                </button>
              );
            })}
          </div>

          <form onSubmit={handleSubmit} className="campaign-form-grid">
            <div className="field-group">
              <label className="field-label" htmlFor="input-manor-name">
                领地名号
              </label>
              <input
                id="input-manor-name"
                className="field-input"
                type="text"
                maxLength={28}
                value={manorName}
                onChange={(e) => {
                  setManorName(e.target.value);
                  setCustomEdited((prev) => ({ ...prev, manor: true }));
                }}
                placeholder={RACE_LORE[race].defaultManor}
              />
            </div>

            <div className="field-group">
              <label className="field-label" htmlFor="input-lord-name">
                初代领主名讳
              </label>
              <input
                id="input-lord-name"
                className="field-input"
                type="text"
                maxLength={24}
                value={lordName}
                onChange={(e) => {
                  setLordName(e.target.value);
                  setCustomEdited((prev) => ({ ...prev, lord: true }));
                }}
                placeholder={RACE_LORE[race].defaultLord}
              />
            </div>

            <div className="heir-toggle-row">
              <label className="checkbox-label">
                <input
                  type="checkbox"
                  checked={registerHeir}
                  onChange={(e) => setRegisterHeir(e.target.checked)}
                />
                <span>开局预册封合法继承人（防刺杀断嗣）</span>
              </label>
              {registerHeir && (
                <input
                  className="field-input"
                  type="text"
                  maxLength={24}
                  value={heirName}
                  onChange={(e) => {
                    setHeirName(e.target.value);
                    setCustomEdited((prev) => ({ ...prev, heir: true }));
                  }}
                  placeholder={RACE_LORE[race].defaultHeir}
                  aria-label="继承人姓名"
                />
              )}
            </div>

            <div className="title-launch-bar" style={{ gridColumn: '1 / -1' }}>
              <span className="title-launch-hint">
                <Sparkles size={12} style={{ verticalAlign: '-1px', marginRight: 4 }} />
                起于庄园领主，历经地方领主、大公、国王直至加冕称帝，统御双大陆秩序
              </span>
              <button type="submit" className="btn btn-primary">
                <Play size={14} />
                <span>颁布建领敕令 · 1952年3月启程</span>
              </button>
            </div>
          </form>
        </section>

        <aside className="title-saves-pane" aria-label="本地存档槽">
          <div className="section-heading">
            <h2>
              <FolderOpen size={16} />
              <span>本地历史档案</span>
            </h2>
            <span className="section-heading-note tabular-nums">{saves.length} / 5 槽</span>
          </div>

          {saves.length === 0 ? (
            <div className="empty-state">
              <p>案头尚无存卷。</p>
              <p style={{ marginTop: 6 }}>
                请在左侧择族建领，于第四纪元 1952 年初春展开大战略征途。
              </p>
            </div>
          ) : (
            <div className="save-list">
              {saves.map((slot) => {
                const season = getSeasonByMonth(slot.month);
                const stageTitle = STAGE_LORE[slot.stage]?.title ?? slot.stage;
                return (
                  <div key={slot.slotId} className="save-row">
                    <div className="save-row-meta">
                      <div className="save-row-title">
                        <span>{slot.manorName}</span>
                        <span className="badge badge-bronze">{slotDisplayName(slot.slotId)}</span>
                        <span className="badge badge-steel">{stageTitle}</span>
                      </div>
                      <div className="save-row-sub tabular-nums">
                        {RACE_LORE[slot.race]?.name ?? '未知种族'} · {slot.lordName} · 第四纪元{' '}
                        {slot.year}年{slot.month}月（{SEASON_LABELS[season]} · 第 {slot.turn} 月）
                      </div>
                      <div className="save-row-time tabular-nums">
                        保存于 {formatTimestamp(slot.updatedAt)}
                      </div>
                    </div>
                    <div className="save-row-actions">
                      <button
                        type="button"
                        className="btn btn-sm btn-primary"
                        onClick={() => onLoadSave(slot.slotId)}
                      >
                        读取
                      </button>
                      <button
                        type="button"
                        className="btn btn-sm btn-danger"
                        onClick={() => onDeleteSave(slot.slotId)}
                        title="删除此存档"
                        aria-label={`删除${slotDisplayName(slot.slotId)}`}
                      >
                        <Trash2 size={13} />
                      </button>
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </aside>
      </main>
    </div>
  );
}
