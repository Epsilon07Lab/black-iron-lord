import { useMemo, useState } from 'react';
import {
  Crown,
  Landmark,
  ScrollText,
  Handshake,
  Swords,
  Shield,
  CheckCircle2,
  Circle,
  Sparkles,
  Users,
  Globe,
  Coins,
  Scale,
} from 'lucide-react';
import type {
  FactionState,
  GameState,
  GovernorPolicy,
  ImperialDecreeId,
  PlayerAction,
  StageId,
} from '../types/game';
import {
  IMPERIAL_DECREES,
  STAGE_DEFS,
  canAdvanceStage,
} from '../engine';
import { RELATION_LABELS, STAGE_LORE } from '../content/worldLore';

interface EmpireDiplomacyViewProps {
  state: GameState;
  onAction: (action: PlayerAction) => void;
}

const STAGE_ORDER: StageId[] = [
  'manor_lord',
  'regional_lord',
  'duke',
  'king',
  'emperor',
];

const DECREE_ORDER: ImperialDecreeId[] = [
  'pax_cultivation',
  'iron_mobilization',
  'mercantile_charter',
  'arcane_inquisition',
  'vassal_levy',
];

const GOVERNOR_POLICY_LABELS: Record<GovernorPolicy, string> = {
  balanced: '均衡治理',
  tax_focus: '重税聚财',
  growth_focus: '休养生息',
  frontier_defense: '边防戒备',
};

const PERSONALITY_LABELS: Record<FactionState['personality'], string> = {
  expansionist: '扩张主义',
  mercantile: '重商主义',
  defensive: '守成固土',
  zealot: '铁血狂热',
  diplomatic: '纵横外交',
};

const TIER_LABELS: Record<FactionState['tier'], string> = {
  tribe: '部族',
  lord: '领主',
  duchy: '公国',
  kingdom: '王国',
  empire: '帝国',
};

const IMPERIAL_PRIVILEGES_PREVIEW = [
  {
    title: '帝国枢密院',
    desc: '统合辽阔疆域行政中枢，大幅缓解跨大陆大规模领土治理惩罚。',
  },
  {
    title: '五项帝国法令',
    desc: '实时颁布或切换垦殖、黑铁总动员、通商敕令、抑魔肃清或诸侯纳贡令。',
  },
  {
    title: '行省总督与地方自治',
    desc: '为各领地区块委任封臣总督，灵活设定重税、民生或边防治理方针。',
  },
  {
    title: '臣属国管理与整合',
    desc: '收取月度诸侯贡赋，执行安抚、征召附庸军或逐步吞并整合。',
  },
  {
    title: '帝国级近卫军团',
    desc: '提升军团编制上限并可组建高编制、高属性加成的帝国级王牌军团。',
  },
  {
    title: '世界霸权征途',
    desc: '称帝并非终局！开启帝国纪元专属事件链与双大陆霸权统一进程。',
  },
];

export function EmpireDiplomacyView({ state, onAction }: EmpireDiplomacyViewProps) {
  const [empireNameDraft, setEmpireNameDraft] = useState<string>(
    state.empire.empireName || `${state.manorName}帝国`,
  );

  const currentStageIndex = STAGE_ORDER.indexOf(state.stage);
  const nextStageId: StageId | null =
    currentStageIndex >= 0 && currentStageIndex < STAGE_ORDER.length - 1
      ? STAGE_ORDER[currentStageIndex + 1]
      : null;

  const advanceInfo = canAdvanceStage(state);
  const requirementItems = advanceInfo.requirements.map((item) => ({
    label: item.label,
    current: `${Math.round(item.current)}`,
    target: `${item.required}`,
    met: item.met,
  }));
  const readyToAdvance = nextStageId !== null && advanceInfo.ok;

  const stageDef = STAGE_DEFS[state.stage];
  const aliveFactions = useMemo(
    () => state.factions.filter((f) => f.alive),
    [state.factions],
  );
  const vassalFactions = useMemo(
    () => aliveFactions.filter((f) => f.isVassalOfPlayer),
    [aliveFactions],
  );
  const hexCountByFaction = useMemo(() => {
    const map = new Map<string, number>();
    for (const h of state.hexes) {
      if (h.ownerId) map.set(h.ownerId, (map.get(h.ownerId) ?? 0) + 1);
    }
    return map;
  }, [state.hexes]);

  const governorByDistrict = useMemo(() => {
    const map = new Map(state.empire.governors.map((g) => [g.districtId, g]));
    return map;
  }, [state.empire.governors]);

  const canAssignGovernors =
    state.empire.established || STAGE_DEFS[state.stage].order >= STAGE_DEFS.duke.order;

  return (
    <>
      <header className="view-header">
        <div>
          <h2>
            <Crown size={16} className="metric-icon" />
            <span>爵位进阶、帝国枢密院与列强外交</span>
          </h2>
          <p className="view-header-sub">
            从庄园领主晋升至皇帝，统御双大陆列强 · 建立帝国将开启全新的帝国统治纪元
          </p>
        </div>
        <span className="badge badge-bronze tabular-nums">
          外交信誉 {state.reputation >= 0 ? `+${state.reputation}` : state.reputation}
        </span>
      </header>

      {/* 五阶段爵位发展进度 */}
      <section className="flat-section" aria-label="五阶段爵位发展路径">
        <div className="flat-section-head">
          <h3>
            <Scale size={14} className="metric-icon" />
            <span>五阶段爵位进阶体系</span>
          </h3>
          <span className="badge badge-bronze">
            当前：{STAGE_LORE[state.stage].title}（区块上限 {stageDef.maxDistricts} · 军团上限{' '}
            {stageDef.maxLegions + state.empire.imperialLegionCapBonus}）
          </span>
        </div>

        <div className="flat-section-body">
          <div className="stage-stepper">
            {STAGE_ORDER.map((id, idx) => {
              const lore = STAGE_LORE[id];
              const isDone = idx < currentStageIndex;
              const isCurrent = idx === currentStageIndex;
              return (
                <div
                  key={id}
                  className={`stage-node ${isDone ? 'is-done' : ''} ${
                    isCurrent ? 'is-current' : ''
                  }`}
                >
                  <span className="stage-node-step tabular-nums">
                    第 {idx + 1} 阶段 {isDone ? '· 已达' : isCurrent ? '· 当前' : ''}
                  </span>
                  <span className="stage-node-title">{lore.title}</span>
                  <span style={{ fontSize: 10.5, color: 'var(--ink-secondary)' }}>
                    {lore.badge}
                  </span>
                </div>
              );
            })}
          </div>

          {nextStageId ? (
            <div style={{ display: 'flex', flexDirection: 'column', gap: 9, paddingTop: 4 }}>
              <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', flexWrap: 'wrap', gap: 8 }}>
                <span style={{ fontSize: 12.5, fontWeight: 600, color: 'var(--ink-primary)' }}>
                  晋升下一阶段「{STAGE_LORE[nextStageId].title}」达标条件：
                </span>
                {nextStageId === 'emperor' && (
                  <span className="badge badge-arcane">
                    <Sparkles size={10} />
                    <span>建立帝国是重大新纪元里程碑，不会结束游戏！</span>
                  </span>
                )}
              </div>

              <div className="req-checklist tabular-nums">
                {requirementItems.map((item) => (
                  <div
                    key={item.label}
                    className={`req-item ${item.met ? 'is-met' : ''}`}
                  >
                    <span style={{ display: 'inline-flex', alignItems: 'center', gap: 5 }}>
                      {item.met ? <CheckCircle2 size={13} /> : <Circle size={13} />}
                      <span>{item.label}</span>
                    </span>
                    <span style={{ fontWeight: 600 }}>
                      {item.current} / {item.target}
                    </span>
                  </div>
                ))}
              </div>

              <div
                style={{
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'space-between',
                  gap: 10,
                  flexWrap: 'wrap',
                  paddingTop: 4,
                  borderTop: '1px solid var(--border-subtle)',
                }}
              >
                {nextStageId === 'emperor' ? (
                  <div style={{ display: 'flex', alignItems: 'center', gap: 8, flex: 1, minWidth: 220 }}>
                    <label className="field-label" htmlFor="input-empire-name" style={{ whiteSpace: 'nowrap' }}>
                      帝国国号：
                    </label>
                    <input
                      id="input-empire-name"
                      className="field-input"
                      style={{ maxWidth: 220 }}
                      type="text"
                      maxLength={24}
                      value={empireNameDraft}
                      onChange={(e) => setEmpireNameDraft(e.target.value)}
                      placeholder={`${state.manorName}帝国`}
                    />
                  </div>
                ) : (
                  <span style={{ fontSize: 11.5, color: 'var(--ink-secondary)' }}>
                    晋升解锁：{STAGE_LORE[nextStageId].unlocks.join(' · ')}
                  </span>
                )}

                <button
                  type="button"
                  className="btn btn-primary"
                  disabled={!readyToAdvance}
                  onClick={() =>
                    onAction({
                      type: 'ADVANCE_STAGE',
                      ...(nextStageId === 'emperor'
                        ? {
                            empireName:
                              empireNameDraft.trim() || `${state.manorName}帝国`,
                          }
                        : {}),
                    })
                  }
                >
                  <Crown size={14} />
                  <span>
                    {nextStageId === 'emperor'
                      ? '加冕称帝 · 建立帝国'
                      : `晋升为 ${STAGE_LORE[nextStageId].title}`}
                  </span>
                </button>
              </div>
            </div>
          ) : (
            <div className="hex-info-box" style={{ borderColor: 'var(--bronze-border)' }}>
              <span className="hex-info-val" style={{ color: 'var(--bronze-bright)' }}>
                帝国纪元已启 · {state.empire.empireName}
              </span>
              <span style={{ fontSize: 11.5, color: 'var(--ink-secondary)' }}>
                建国于第四纪元 {state.empire.establishedYear}年{state.empire.establishedMonth}月。
                继续统御臣属、颁布帝国法令、征伐或结盟列强，迈向世界霸权或列强共治！
              </span>
            </div>
          )}
        </div>
      </section>

      {/* 帝国统治中枢（未建帝预览 6 大特权，建帝后全面解锁） */}
      <section className="flat-section" aria-label="帝国统治中枢">
        <div className="flat-section-head">
          <h3>
            <Landmark size={14} className="metric-icon" />
            <span>
              {state.empire.established
                ? `${state.empire.empireName} · 帝国统治中枢`
                : '帝国统治体制预览（称帝后全面解锁）'}
            </span>
          </h3>
          {state.empire.established ? (
            <span className="badge badge-bronze tabular-nums">
              世界霸权进度 {state.empire.hegemonyScore}%
            </span>
          ) : (
            <span className="badge">尚未称帝</span>
          )}
        </div>

        <div className="flat-section-body">
          {!state.empire.established ? (
            <>
              <div className="privilege-preview-grid">
                {IMPERIAL_PRIVILEGES_PREVIEW.map((priv) => (
                  <div key={priv.title} className="privilege-card">
                    <span style={{ fontWeight: 600, fontSize: 12.5, color: 'var(--bronze-bright)' }}>
                      {priv.title}
                    </span>
                    <span style={{ fontSize: 11, color: 'var(--ink-secondary)', lineHeight: 1.45 }}>
                      {priv.desc}
                    </span>
                  </div>
                ))}
              </div>
              {canAssignGovernors && (
                <div style={{ paddingTop: 6, borderTop: '1px solid var(--border-subtle)' }}>
                  <div className="field-label" style={{ marginBottom: 6 }}>
                    <Users size={11} style={{ verticalAlign: '-1px', marginRight: 4 }} />
                    总督委任（大公阶段已提前开放）
                  </div>
                  <div className="governor-table">
                    {state.districts.map((dist) => {
                      const assign = governorByDistrict.get(dist.id);
                      const currentPolicy: GovernorPolicy = assign?.policy ?? 'balanced';
                      return (
                        <div key={dist.id} className="governor-row">
                          <span style={{ fontWeight: 600 }}>{dist.name}</span>
                          <select
                            className="field-select"
                            value={dist.governorId ?? ''}
                            onChange={(e) =>
                              onAction({
                                type: 'ASSIGN_GOVERNOR',
                                districtId: dist.id,
                                characterId: e.target.value || null,
                                policy: currentPolicy,
                              })
                            }
                            aria-label={`为${dist.name}委任总督`}
                          >
                            <option value="">领主直辖（无总督）</option>
                            {state.roster.map((c) => (
                              <option key={c.id} value={c.id}>
                                {c.name}（内政{c.stewardship} · 统率{c.command}）
                              </option>
                            ))}
                          </select>
                          <select
                            className="field-select"
                            disabled={!dist.governorId}
                            value={currentPolicy}
                            onChange={(e) =>
                              onAction({
                                type: 'ASSIGN_GOVERNOR',
                                districtId: dist.id,
                                characterId: dist.governorId,
                                policy: e.target.value as GovernorPolicy,
                              })
                            }
                            aria-label={`${dist.name}总督治理方针`}
                          >
                            {(
                              Object.entries(GOVERNOR_POLICY_LABELS) as Array<
                                [GovernorPolicy, string]
                              >
                            ).map(([k, label]) => (
                              <option key={k} value={k}>
                                {label}
                              </option>
                            ))}
                          </select>
                          <span className="badge tabular-nums">
                            自治 {assign ? `${assign.autonomy}%` : '0%'}
                          </span>
                        </div>
                      );
                    })}
                  </div>
                </div>
              )}
            </>
          ) : (
            <>
              {/* 霸权进度与枢密院 */}
              <div
                style={{
                  display: 'grid',
                  gridTemplateColumns: 'minmax(0, 1.3fr) minmax(0, 1fr)',
                  gap: 10,
                  alignItems: 'center',
                }}
              >
                <div className="hex-info-box">
                  <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 12 }}>
                    <span style={{ color: 'var(--ink-secondary)' }}>世界霸权统一进度</span>
                    <strong className="tabular-nums">{state.empire.hegemonyScore}%</strong>
                  </div>
                  <div className="progress-track" style={{ marginTop: 4 }}>
                    <div
                      className="progress-fill"
                      style={{
                        width: `${Math.min(100, Math.max(0, state.empire.hegemonyScore))}%`,
                      }}
                    />
                  </div>
                </div>

                <div
                  className="hex-info-box"
                  style={{
                    flexDirection: 'row',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    gap: 8,
                  }}
                >
                  <div>
                    <span className="hex-info-key">帝国枢密院</span>
                    <span className="hex-info-val">
                      {state.empire.hasPrivyCouncil ? '已落成运转' : '尚未兴建'}
                    </span>
                  </div>
                  {!state.empire.hasPrivyCouncil && (
                    <button
                      type="button"
                      className="btn btn-xs btn-primary"
                      onClick={() => onAction({ type: 'BUILD_PRIVY_COUNCIL' })}
                    >
                      <Landmark size={12} />
                      <span>兴建枢密院</span>
                    </button>
                  )}
                </div>
              </div>

              {/* 帝国法令 5 选 1 */}
              <div>
                <div
                  style={{
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    marginBottom: 6,
                  }}
                >
                  <span className="field-label">
                    <ScrollText size={11} style={{ verticalAlign: '-1px', marginRight: 4 }} />
                    帝国法令（五选一实时颁布/切换）
                  </span>
                  {state.empire.activeDecree && (
                    <button
                      type="button"
                      className="btn btn-xs btn-ghost"
                      onClick={() =>
                        onAction({ type: 'SET_IMPERIAL_DECREE', decree: null })
                      }
                    >
                      撤回当前法令
                    </button>
                  )}
                </div>
                <div className="decree-grid">
                  {DECREE_ORDER.map((dId) => {
                    const info = IMPERIAL_DECREES[dId];
                    const isActive = state.empire.activeDecree === dId;
                    return (
                      <button
                        key={dId}
                        type="button"
                        className={`decree-card ${isActive ? 'is-active' : ''}`}
                        onClick={() =>
                          onAction({ type: 'SET_IMPERIAL_DECREE', decree: dId })
                        }
                      >
                        <div style={{ display: 'flex', justifyContent: 'space-between', gap: 6 }}>
                          <span style={{ fontWeight: 600, fontSize: 12.5, color: 'var(--ink-primary)' }}>
                            {info.name}
                          </span>
                          {isActive && <span className="badge badge-bronze">生效中</span>}
                        </div>
                        <span style={{ fontSize: 11, color: 'var(--ink-secondary)', lineHeight: 1.4 }}>
                          {info.summary}
                        </span>
                      </button>
                    );
                  })}
                </div>
              </div>

              {/* 行省总督与地方自治 */}
              <div>
                <div className="field-label" style={{ marginBottom: 6 }}>
                  <Users size={11} style={{ verticalAlign: '-1px', marginRight: 4 }} />
                  行省总督与地方治理方针
                </div>
                <div className="governor-table">
                  {state.districts.map((dist) => {
                    const assign = governorByDistrict.get(dist.id);
                    const currentPolicy: GovernorPolicy = assign?.policy ?? 'balanced';
                    return (
                      <div key={dist.id} className="governor-row">
                        <span style={{ fontWeight: 600 }}>{dist.name}</span>
                        <select
                          className="field-select"
                          value={dist.governorId ?? ''}
                          onChange={(e) =>
                            onAction({
                              type: 'ASSIGN_GOVERNOR',
                              districtId: dist.id,
                              characterId: e.target.value || null,
                              policy: currentPolicy,
                            })
                          }
                          aria-label={`为${dist.name}委任总督`}
                        >
                          <option value="">皇帝直辖（无总督）</option>
                          {state.roster.map((c) => (
                            <option key={c.id} value={c.id}>
                              {c.name}（内政{c.stewardship} · 统率{c.command}）
                            </option>
                          ))}
                        </select>
                        <select
                          className="field-select"
                          disabled={!dist.governorId}
                          value={currentPolicy}
                          onChange={(e) =>
                            onAction({
                              type: 'ASSIGN_GOVERNOR',
                              districtId: dist.id,
                              characterId: dist.governorId,
                              policy: e.target.value as GovernorPolicy,
                            })
                          }
                          aria-label={`${dist.name}治理方针`}
                        >
                          {(
                            Object.entries(GOVERNOR_POLICY_LABELS) as Array<
                              [GovernorPolicy, string]
                            >
                          ).map(([k, label]) => (
                            <option key={k} value={k}>
                              {label}
                            </option>
                          ))}
                        </select>
                        <span className="badge tabular-nums">
                          自治 {assign ? `${assign.autonomy}%` : '0%'}
                        </span>
                      </div>
                    );
                  })}
                </div>
              </div>

              {/* 臣属国家管理 */}
              <div>
                <div className="field-label" style={{ marginBottom: 6 }}>
                  <Crown size={11} style={{ verticalAlign: '-1px', marginRight: 4 }} />
                  臣属诸侯国管理（{vassalFactions.length} 国）
                </div>
                {vassalFactions.length === 0 ? (
                  <div className="empty-state" style={{ padding: 12 }}>
                    当前尚无臣属国。可通过外交「劝降纳贡」或军事威慑令周边诸国俯首称臣。
                  </div>
                ) : (
                  <div className="faction-list">
                    {vassalFactions.map((v) => (
                      <div key={v.id} className="faction-card is-vassal">
                        <div className="faction-top">
                          <div className="faction-identity">
                            <span
                              className="faction-swatch"
                              style={{ backgroundColor: v.color }}
                            />
                            <strong style={{ fontSize: 13 }}>{v.name}</strong>
                            <span className="badge badge-bronze tabular-nums">
                              月贡 +{v.tributeGold} 金
                            </span>
                            <span
                              className={`badge tabular-nums ${
                                v.vassalLoyalty < 40 ? 'badge-rust' : 'badge-moss'
                              }`}
                            >
                              忠诚度 {Math.round(v.vassalLoyalty)}%
                            </span>
                          </div>
                          <div className="faction-actions">
                            <button
                              type="button"
                              className="btn btn-xs btn-moss"
                              onClick={() =>
                                onAction({
                                  type: 'VASSAL_ACTION',
                                  factionId: v.id,
                                  mode: 'pacify',
                                })
                              }
                            >
                              安抚赏赐
                            </button>
                            <button
                              type="button"
                              className="btn btn-xs btn-steel"
                              onClick={() =>
                                onAction({
                                  type: 'VASSAL_ACTION',
                                  factionId: v.id,
                                  mode: 'levy_troops',
                                })
                              }
                            >
                              征召附庸军
                            </button>
                            <button
                              type="button"
                              className="btn btn-xs btn-arcane"
                              onClick={() =>
                                onAction({
                                  type: 'VASSAL_ACTION',
                                  factionId: v.id,
                                  mode: 'integrate',
                                })
                              }
                            >
                              整合吞并
                            </button>
                          </div>
                        </div>
                      </div>
                    ))}
                  </div>
                )}
              </div>
            </>
          )}
        </div>
      </section>

      {/* 世界列强外交列表 */}
      <section className="flat-section" aria-label="世界列强外交格局">
        <div className="flat-section-head">
          <h3>
            <Globe size={14} className="metric-icon" />
            <span>世界列强与诸侯外交</span>
          </h3>
          <span className="badge tabular-nums">
            存活势力 {aliveFactions.length} / {state.factions.length}
          </span>
        </div>

        <div className="flat-section-body">
          {aliveFactions.length === 0 ? (
            <div className="empty-state">双大陆已无敌对或独立列强，唯余我方旗帜。</div>
          ) : (
            <div className="faction-list">
              {aliveFactions.map((fac) => {
                const facHexCount = hexCountByFaction.get(fac.id) ?? 0;
                const relationBadgeCls =
                  fac.relation === 'hostile'
                    ? 'badge-rust'
                    : fac.relation === 'tense'
                      ? 'badge-amber'
                      : fac.relation === 'allied' || fac.relation === 'friendly'
                        ? 'badge-moss'
                        : fac.relation === 'vassal'
                          ? 'badge-bronze'
                          : '';

                return (
                  <article
                    key={fac.id}
                    className={`faction-card ${
                      fac.atWarWithPlayer
                        ? 'is-war'
                        : fac.isVassalOfPlayer
                          ? 'is-vassal'
                          : ''
                    }`}
                  >
                    <div className="faction-top">
                      <div className="faction-identity">
                        <span
                          className="faction-swatch"
                          style={{ backgroundColor: fac.color }}
                        />
                        <span style={{ fontFamily: 'var(--font-serif)', fontWeight: 600, fontSize: 13.5, color: 'var(--ink-primary)' }}>
                          {fac.name}
                        </span>
                        <span className="badge">{TIER_LABELS[fac.tier]}</span>
                        <span className="badge">{PERSONALITY_LABELS[fac.personality]}</span>
                        <span className={`badge ${relationBadgeCls} tabular-nums`}>
                          {RELATION_LABELS[fac.relation]} ({fac.opinion >= 0 ? `+${fac.opinion}` : fac.opinion})
                        </span>
                        {fac.atWarWithPlayer && (
                          <span className="badge badge-rust">
                            <Swords size={10} />
                            <span>交战中</span>
                          </span>
                        )}
                        {fac.hasTradePact && (
                          <span className="badge badge-bronze">
                            <Coins size={10} />
                            <span>通商协定</span>
                          </span>
                        )}
                        {fac.hasAlliance && (
                          <span className="badge badge-moss">
                            <Handshake size={10} />
                            <span>同盟</span>
                          </span>
                        )}
                        {fac.isVassalOfPlayer && (
                          <span className="badge badge-bronze">
                            <Crown size={10} />
                            <span>臣属国</span>
                          </span>
                        )}
                      </div>

                      <div className="tabular-nums" style={{ fontSize: 11.5, color: 'var(--ink-secondary)' }}>
                        执政：{fac.leaderName} · 疆域 {facHexCount} 格 · 综合实力{' '}
                        <strong style={{ color: 'var(--ink-primary)' }}>{fac.powerRating}</strong>
                      </div>
                    </div>

                    {fac.lastMoveNote && (
                      <div style={{ fontSize: 11.5, color: 'var(--ink-muted)' }}>
                        最新动向：{fac.lastMoveNote}
                      </div>
                    )}

                    <div className="faction-actions">
                      {fac.atWarWithPlayer ? (
                        <button
                          type="button"
                          className="btn btn-xs btn-moss"
                          onClick={() =>
                            onAction({
                              type: 'DIPLOMACY_ACTION',
                              factionId: fac.id,
                              kind: 'make_peace',
                            })
                          }
                        >
                          <Shield size={11} />
                          <span>议和停战</span>
                        </button>
                      ) : !fac.isVassalOfPlayer ? (
                        <>
                          <button
                            type="button"
                            className="btn btn-xs"
                            onClick={() =>
                              onAction({
                                type: 'DIPLOMACY_ACTION',
                                factionId: fac.id,
                                kind: 'improve',
                              })
                            }
                          >
                            改善关系
                          </button>
                          {!fac.hasTradePact && (
                            <button
                              type="button"
                              className="btn btn-xs btn-steel"
                              onClick={() =>
                                onAction({
                                  type: 'DIPLOMACY_ACTION',
                                  factionId: fac.id,
                                  kind: 'trade',
                                })
                              }
                            >
                              贸易协定
                            </button>
                          )}
                          {!fac.hasAlliance && (
                            <button
                              type="button"
                              className="btn btn-xs btn-moss"
                              onClick={() =>
                                onAction({
                                  type: 'DIPLOMACY_ACTION',
                                  factionId: fac.id,
                                  kind: 'alliance',
                                })
                              }
                            >
                              缔结同盟
                            </button>
                          )}
                          <button
                            type="button"
                            className="btn btn-xs btn-arcane"
                            onClick={() =>
                              onAction({
                                type: 'DIPLOMACY_ACTION',
                                factionId: fac.id,
                                kind: 'demand_vassal',
                              })
                            }
                          >
                            劝降纳贡
                          </button>
                          <button
                            type="button"
                            className="btn btn-xs btn-danger"
                            onClick={() =>
                              onAction({
                                type: 'DIPLOMACY_ACTION',
                                factionId: fac.id,
                                kind: 'declare_war',
                              })
                            }
                          >
                            正式宣战
                          </button>
                        </>
                      ) : (
                        <span style={{ fontSize: 11, color: 'var(--bronze)' }}>
                          该国已向我方称臣纳贡，请在上方帝国中枢管理臣属事务。
                        </span>
                      )}
                    </div>
                  </article>
                );
              })}
            </div>
          )}
        </div>
      </section>
    </>
  );
}
