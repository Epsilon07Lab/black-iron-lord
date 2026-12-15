import { useMemo, useState } from 'react';
import {
  Swords,
  Shield,
  Users,
  Plus,
  Minus,
  MapPin,
  Crown,
  UserPlus,
  ScrollText,
  Lock,
  ChevronDown,
  ChevronUp,
  AlertTriangle,
} from 'lucide-react';
import type {
  BuildingType,
  CharacterProfile,
  GameState,
  Legion,
  PartialResources,
  PlayerAction,
  ResourceKey,
  UnitType,
} from '../types/game';
import { BUILDING_DEFS, STAGE_DEFS, UNIT_DEFS } from '../engine';
import {
  RACE_LORE,
  RESOURCE_LORE,
  STAGE_LORE,
  UNIT_LORE,
} from '../content/worldLore';

interface MilitaryViewProps {
  state: GameState;
  onAction: (action: PlayerAction) => void;
  onLocateHex: (hexId: string) => void;
}

const UNIT_ORDER: UnitType[] = [
  'light_infantry',
  'heavy_infantry',
  'spearman',
  'cavalry',
  'archer',
  'heavy_armor',
  'mage',
  'special',
];

const ROLE_LABELS: Record<CharacterProfile['role'], string> = {
  steward: '内政官',
  general: '统帅将领',
  engineer: '工坊技师',
  merchant: '行会巨贾',
  priest: '神职祭司',
};

function formatCost(cost: PartialResources, batch: number): string {
  const parts: string[] = [];
  for (const [k, raw] of Object.entries(cost) as Array<[ResourceKey, number | undefined]>) {
    const val = Math.ceil((raw ?? 0) * batch);
    if (val > 0) parts.push(`${val}${RESOURCE_LORE[k].shortName}`);
  }
  return parts.length > 0 ? parts.join(' ') : '无';
}

function canAffordBatch(state: GameState, cost: PartialResources, batch: number): boolean {
  for (const [k, raw] of Object.entries(cost) as Array<[ResourceKey, number | undefined]>) {
    const need = Math.ceil((raw ?? 0) * batch);
    if (need > 0 && state.resources[k] < need) return false;
  }
  return true;
}

export function MilitaryView({ state, onAction, onLocateHex }: MilitaryViewProps) {
  const playerLegions = useMemo(
    () => state.legions.filter((l) => l.ownerId === 'player'),
    [state.legions],
  );
  const ownedLandHexes = useMemo(
    () => state.hexes.filter((h) => h.ownerId === 'player' && h.terrain !== 'ocean'),
    [state.hexes],
  );
  const hexById = useMemo(
    () => new Map(state.hexes.map((h) => [h.id, h])),
    [state.hexes],
  );

  const [newLegionName, setNewLegionName] = useState<string>('');
  const [rallyHexId, setRallyHexId] = useState<string>('');
  const [createImperial, setCreateImperial] = useState<boolean>(false);
  const [expandedLegionIds, setExpandedLegionIds] = useState<Record<string, boolean>>({});
  const [heirNameDraft, setHeirNameDraft] = useState<string>(state.heir.name || '');
  const [heirTitleDraft, setHeirTitleDraft] = useState<string>(
    state.heir.title || '领地继承人',
  );

  const builtBuildings = useMemo(() => {
    const set = new Set<BuildingType>();
    for (const d of state.districts) {
      for (const b of d.buildings) {
        if (b.activeLevel > 0 || b.monthsLeft === 0) set.add(b.type);
      }
    }
    return set;
  }, [state.districts]);

  const maxLegions =
    STAGE_DEFS[state.stage].maxLegions + state.empire.imperialLegionCapBonus;
  const currentStageOrder = STAGE_DEFS[state.stage].order;

  const totalSoldiers = playerLegions.reduce((s, l) => s + l.size, 0);
  const totalAttack = playerLegions.reduce((s, l) => s + l.attack, 0);
  const totalDefense = playerLegions.reduce((s, l) => s + l.defense, 0);
  const totalUpkeepGold = playerLegions.reduce((s, l) => s + l.upkeepGold, 0);
  const totalUpkeepFood = playerLegions.reduce((s, l) => s + l.upkeepFood, 0);
  const totalUpkeepMagic = playerLegions.reduce((s, l) => s + l.upkeepMagic, 0);

  const effectiveRallyHexId =
    ownedLandHexes.find((h) => h.id === rallyHexId)?.id ??
    ownedLandHexes[0]?.id ??
    '';

  const getUnitDisplayName = (unitType: UnitType): string => {
    if (unitType === 'special') {
      return RACE_LORE[state.race].specialUnitName;
    }
    return UNIT_LORE[unitType]?.name ?? UNIT_DEFS[unitType].name;
  };

  const isLegionExpanded = (legion: Legion, index: number): boolean => {
    const explicit = expandedLegionIds[legion.id];
    if (typeof explicit === 'boolean') return explicit;
    return index === 0;
  };

  const handleCreateLegion = (e: React.FormEvent) => {
    e.preventDefault();
    if (!effectiveRallyHexId) return;
    const defaultName =
      createImperial && state.empire.established
        ? `帝国第${playerLegions.length + 1}近卫军团`
        : `黑铁第${playerLegions.length + 1}军团`;
    onAction({
      type: 'CREATE_LEGION',
      name: newLegionName.trim() || defaultName,
      hexId: effectiveRallyHexId,
      isImperial: Boolean(createImperial && state.empire.established),
    });
    setNewLegionName('');
  };

  const handleRegisterHeir = (e: React.FormEvent) => {
    e.preventDefault();
    const n = heirNameDraft.trim();
    if (!n) return;
    onAction({
      type: 'REGISTER_HEIR',
      name: n,
      title: heirTitleDraft.trim() || '合法继承人',
    });
  };

  const commanderAssignmentMap = useMemo(() => {
    const map = new Map<string, string>();
    for (const l of playerLegions) {
      if (l.commanderId) map.set(l.commanderId, l.name);
    }
    return map;
  }, [playerLegions]);

  return (
    <>
      <header className="view-header">
        <div>
          <h2>
            <Swords size={16} className="metric-icon" />
            <span>军团编制、八大兵种与人物册封</span>
          </h2>
          <p className="view-header-sub">
            六维军团制（人数/攻击/防御/机动/士气/维护）与 8 大兵种克制体系 · 严冬行军机动 -1、补给 +35%
          </p>
        </div>
        <span className="badge badge-bronze tabular-nums">
          军团编制 {playerLegions.length} / {maxLegions}
        </span>
      </header>

      <section className="kpi-strip tabular-nums" aria-label="全军综合战力">
        <div className="kpi-cell">
          <span className="kpi-label">现役军团 / 上限</span>
          <span className="kpi-value">
            {playerLegions.length} / {maxLegions}
          </span>
          <span className="kpi-note">
            {state.empire.established
              ? `含帝国加成 +${state.empire.imperialLegionCapBonus}`
              : '晋升爵位可扩编军团上限'}
          </span>
        </div>
        <div className="kpi-cell">
          <span className="kpi-label">总在编兵员</span>
          <span className="kpi-value">{totalSoldiers} 人</span>
          <span className="kpi-note">待征平民：{state.population.civilians} 人</span>
        </div>
        <div className="kpi-cell">
          <span className="kpi-label">全军综合攻 / 防</span>
          <span className="kpi-value">
            {totalAttack} / {totalDefense}
          </span>
          <span className="kpi-note">受兵种克制、将领统率与士气修正</span>
        </div>
        <div className="kpi-cell">
          <span className="kpi-label">每月军费维护</span>
          <span className="kpi-value">
            {totalUpkeepGold}金 · {totalUpkeepFood}粮
          </span>
          <span className="kpi-note">
            {totalUpkeepMagic > 0 ? `魔法材料消耗 ${totalUpkeepMagic}/月` : '无魔法兵维护消耗'}
          </span>
        </div>
      </section>

      {/* 组建新军团 */}
      <section className="flat-section" aria-label="组建新军团">
        <div className="flat-section-head">
          <h3>
            <Plus size={14} className="metric-icon" />
            <span>组建新军团</span>
          </h3>
          <span className="section-heading-note">
            新建军团后可自由混编 8 大兵种并指派将领，再前往六边形地图出征
          </span>
        </div>
        <div className="flat-section-body">
          <form onSubmit={handleCreateLegion} className="legion-create-bar">
            <div className="field-group">
              <label className="field-label" htmlFor="input-legion-name">
                军团番号
              </label>
              <input
                id="input-legion-name"
                className="field-input"
                type="text"
                maxLength={22}
                value={newLegionName}
                onChange={(e) => setNewLegionName(e.target.value)}
                placeholder={`黑铁第${playerLegions.length + 1}军团`}
              />
            </div>

            <div className="field-group">
              <label className="field-label" htmlFor="select-rally-hex">
                集结领地格
              </label>
              <select
                id="select-rally-hex"
                className="field-select"
                value={effectiveRallyHexId}
                onChange={(e) => setRallyHexId(e.target.value)}
              >
                {ownedLandHexes.map((h) => (
                  <option key={h.id} value={h.id}>
                    {h.name} ({h.q},{h.r})
                  </option>
                ))}
              </select>
            </div>

            <label
              className="checkbox-label"
              style={{
                paddingBottom: 6,
                opacity: state.empire.established ? 1 : 0.5,
              }}
              title={
                state.empire.established
                  ? '帝国级军团享有高编制上限与额外攻防加成'
                  : '建立帝国后解锁帝国级军团'
              }
            >
              <input
                type="checkbox"
                disabled={!state.empire.established}
                checked={createImperial && state.empire.established}
                onChange={(e) => setCreateImperial(e.target.checked)}
              />
              <span>帝国级军团</span>
            </label>

            <button
              type="submit"
              className="btn btn-primary"
              disabled={playerLegions.length >= maxLegions || !effectiveRallyHexId}
            >
              <Swords size={13} />
              <span>组建军团</span>
            </button>
          </form>
        </div>
      </section>

      {/* 现役军团六维卡片列表 */}
      <section className="legion-list" aria-label="现役军团与八大兵种征募">
        {playerLegions.length === 0 ? (
          <div className="empty-state">
            当前尚无常备军团，请在上方组建第一支军团并征募兵员。
          </div>
        ) : (
          playerLegions.map((legion, idx) => {
            const hex = hexById.get(legion.hexId);
            const expanded = isLegionExpanded(legion, idx);

            return (
              <article
                key={legion.id}
                className={`legion-card ${legion.isImperial ? 'is-imperial' : ''}`}
              >
                <div className="legion-card-head">
                  <div style={{ display: 'flex', alignItems: 'center', gap: 7, flexWrap: 'wrap' }}>
                    <h3 style={{ fontSize: 14.5 }}>{legion.name}</h3>
                    {legion.isImperial && (
                      <span className="badge badge-bronze">
                        <Crown size={10} />
                        <span>帝国级军团</span>
                      </span>
                    )}
                    <button
                      type="button"
                      className="btn btn-xs"
                      onClick={() => onLocateHex(legion.hexId)}
                      title="跳转至地图查看该军团驻地"
                    >
                      <MapPin size={11} />
                      <span>{hex ? hex.name : legion.hexId}</span>
                    </button>
                  </div>

                  <div style={{ display: 'flex', alignItems: 'center', gap: 7, flexWrap: 'wrap' }}>
                    <select
                      className="field-select"
                      style={{ width: 'auto', minWidth: 165, padding: '3px 8px' }}
                      value={legion.commanderId ?? ''}
                      onChange={(e) =>
                        onAction({
                          type: 'ASSIGN_COMMANDER',
                          legionId: legion.id,
                          characterId: e.target.value || null,
                        })
                      }
                      aria-label={`为${legion.name}指派将领`}
                    >
                      <option value="">无主将（默认校尉）</option>
                      {state.roster.map((char) => {
                        const assignedElsewhere =
                          commanderAssignmentMap.get(char.id) &&
                          commanderAssignmentMap.get(char.id) !== legion.name;
                        return (
                          <option
                            key={char.id}
                            value={char.id}
                            disabled={char.injuredMonthsLeft > 0}
                          >
                            {char.name} · 统率{char.command}
                            {char.injuredMonthsLeft > 0
                              ? `（负伤${char.injuredMonthsLeft}月）`
                              : assignedElsewhere
                                ? `（现领${assignedElsewhere}）`
                                : ''}
                          </option>
                        );
                      })}
                    </select>

                    <button
                      type="button"
                      className="btn btn-xs"
                      onClick={() =>
                        setExpandedLegionIds((prev) => ({
                          ...prev,
                          [legion.id]: !expanded,
                        }))
                      }
                    >
                      <span>{expanded ? '收起8兵种' : '征募/调整兵种'}</span>
                      {expanded ? <ChevronUp size={12} /> : <ChevronDown size={12} />}
                    </button>
                  </div>
                </div>

                {/* 六维核心数据条 */}
                <div className="legion-six-stats tabular-nums">
                  <div className="legion-stat-cell">
                    <span className="legion-stat-label">人数</span>
                    <span className="legion-stat-val">{legion.size}</span>
                  </div>
                  <div className="legion-stat-cell">
                    <span className="legion-stat-label">攻击</span>
                    <span className="legion-stat-val">{legion.attack}</span>
                  </div>
                  <div className="legion-stat-cell">
                    <span className="legion-stat-label">防御</span>
                    <span className="legion-stat-val">{legion.defense}</span>
                  </div>
                  <div className="legion-stat-cell">
                    <span className="legion-stat-label">机动（余/上限）</span>
                    <span className="legion-stat-val">
                      {legion.movesLeft} / {legion.mobility}
                    </span>
                  </div>
                  <div className="legion-stat-cell">
                    <span className="legion-stat-label">士气</span>
                    <span
                      className={`legion-stat-val ${
                        legion.morale < 45 ? 'delta-neg' : 'delta-pos'
                      }`}
                    >
                      {Math.round(legion.morale)}%
                    </span>
                  </div>
                  <div className="legion-stat-cell">
                    <span className="legion-stat-label">月维护</span>
                    <span className="legion-stat-val">
                      {legion.upkeepGold}金 {legion.upkeepFood}粮
                      {legion.upkeepMagic > 0 ? ` ${legion.upkeepMagic}魔` : ''}
                    </span>
                  </div>
                </div>

                {/* 8 大兵种编制与征募面板 */}
                {expanded && (
                  <div className="unit-roster-grid tabular-nums">
                    {UNIT_ORDER.map((uType) => {
                      const def = UNIT_DEFS[uType];
                      const lore = UNIT_LORE[uType];
                      const count = legion.units[uType] ?? 0;
                      const stageLocked =
                        currentStageOrder < STAGE_DEFS[def.requiredStage].order;
                      const bldgLocked = !builtBuildings.has(def.requiredBuilding);
                      const isLocked = stageLocked || bldgLocked;
                      const canRecruit10 =
                        !isLocked &&
                        state.population.civilians >= 10 &&
                        canAffordBatch(state, def.recruitCost, 10);
                      const canRecruit30 =
                        !isLocked &&
                        state.population.civilians >= 30 &&
                        canAffordBatch(state, def.recruitCost, 30);

                      return (
                        <div
                          key={uType}
                          className={`unit-row-card ${isLocked ? 'is-locked' : ''}`}
                        >
                          <div className="unit-row-top">
                            <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                              <span style={{ fontWeight: 600, color: 'var(--ink-primary)' }}>
                                {getUnitDisplayName(uType)}
                              </span>
                              <span className="badge">{lore.role}</span>
                            </div>
                            <span className="badge badge-bronze">现编 {count} 人</span>
                          </div>

                          <div style={{ fontSize: 11, color: 'var(--ink-secondary)' }}>
                            攻 {def.attack} · 防 {def.defense} · 机动 {def.mobility} · 维护/10人：
                            {Math.round(def.upkeepGold * 10)}金/{Math.round(def.upkeepFood * 10)}粮
                            {def.upkeepMagic > 0
                              ? `/${(def.upkeepMagic * 10).toFixed(1)}魔`
                              : ''}
                          </div>

                          <div className="unit-row-counters">
                            {def.counters.length > 0 && (
                              <span className="badge badge-moss">
                                克制：
                                {def.counters.map((c) => getUnitDisplayName(c)).join('、')}
                              </span>
                            )}
                            {def.counteredBy.length > 0 && (
                              <span className="badge badge-rust">
                                被克：
                                {def.counteredBy.map((c) => getUnitDisplayName(c)).join('、')}
                              </span>
                            )}
                          </div>

                          <div className="unit-row-foot">
                            <div style={{ fontSize: 11, color: 'var(--ink-muted)' }}>
                              {isLocked ? (
                                <span className="badge badge-rust">
                                  <Lock size={10} />
                                  <span>
                                    {stageLocked
                                      ? `需${STAGE_LORE[def.requiredStage].title}`
                                      : `需建${BUILDING_DEFS[def.requiredBuilding].name}`}
                                  </span>
                                </span>
                              ) : (
                                <span>10人造价：{formatCost(def.recruitCost, 10)}</span>
                              )}
                            </div>

                            <div style={{ display: 'flex', alignItems: 'center', gap: 4 }}>
                              <button
                                type="button"
                                className="btn btn-xs btn-primary"
                                disabled={!canRecruit10}
                                onClick={() =>
                                  onAction({
                                    type: 'RECRUIT_UNITS',
                                    legionId: legion.id,
                                    unitType: uType,
                                    count: 10,
                                  })
                                }
                              >
                                <Plus size={11} />
                                <span>10</span>
                              </button>
                              <button
                                type="button"
                                className="btn btn-xs btn-moss"
                                disabled={!canRecruit30}
                                onClick={() =>
                                  onAction({
                                    type: 'RECRUIT_UNITS',
                                    legionId: legion.id,
                                    unitType: uType,
                                    count: 30,
                                  })
                                }
                              >
                                <Plus size={11} />
                                <span>30</span>
                              </button>
                              <button
                                type="button"
                                className="btn btn-xs"
                                disabled={count <= 0}
                                onClick={() =>
                                  onAction({
                                    type: 'DISBAND_UNITS',
                                    legionId: legion.id,
                                    unitType: uType,
                                    count: Math.min(10, count),
                                  })
                                }
                                title="裁撤 10 名兵员归为平民"
                              >
                                <Minus size={11} />
                                <span>裁</span>
                              </button>
                            </div>
                          </div>
                        </div>
                      );
                    })}
                  </div>
                )}
              </article>
            );
          })
        )}
      </section>

      {/* 下部两栏：酒馆招募 & 封臣名录 / 合法继承人 */}
      <div className="military-lower-grid">
        <section className="flat-section" aria-label="酒馆人物招募与在任封臣">
          <div className="flat-section-head">
            <h3>
              <UserPlus size={14} className="metric-icon" />
              <span>酒馆人物招募</span>
            </h3>
            <span className="badge tabular-nums">
              在任封臣 {state.roster.length} 人
            </span>
          </div>
          <div className="flat-section-body">
            {state.tavernCandidates.length === 0 ? (
              <div className="empty-state">
                本月酒馆暂无候任奇才，建有酒馆后下月将有新将领、总督与学者来投。
              </div>
            ) : (
              <div className="character-list">
                {state.tavernCandidates.map((cand) => (
                  <div key={cand.id} className="character-row">
                    <div className="character-head">
                      <div style={{ display: 'flex', alignItems: 'center', gap: 6, flexWrap: 'wrap' }}>
                        <span className="character-name">{cand.name}</span>
                        <span className="badge">{cand.title}</span>
                        <span className="badge badge-steel">{ROLE_LABELS[cand.role]}</span>
                      </div>
                      <button
                        type="button"
                        className="btn btn-xs btn-primary tabular-nums"
                        disabled={state.resources.gold < cand.hireCostGold}
                        onClick={() =>
                          onAction({ type: 'HIRE_CHARACTER', characterId: cand.id })
                        }
                      >
                        招募 · {cand.hireCostGold}金
                      </button>
                    </div>
                    <div className="tabular-nums" style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
                      <span className="badge badge-rust">统率 {cand.command}</span>
                      <span className="badge badge-moss">内政 {cand.stewardship}</span>
                      <span className="badge badge-bronze">外交 {cand.diplomacy}</span>
                      <span className="badge">特质：{cand.trait}</span>
                      <span className="badge">俸禄 {cand.upkeepGold}金/月</span>
                    </div>
                    <p className="character-bio">{cand.bio}</p>
                  </div>
                ))}
              </div>
            )}

            {state.roster.length > 0 && (
              <div style={{ borderTop: '1px solid var(--border)', paddingTop: 8 }}>
                <div className="field-label" style={{ marginBottom: 4 }}>
                  <Users size={11} style={{ verticalAlign: '-1px', marginRight: 4 }} />
                  已效忠领地的将领与官员
                </div>
                <div className="character-list">
                  {state.roster.map((c) => (
                    <div key={c.id} className="character-row">
                      <div className="character-head">
                        <span className="character-name">
                          {c.name} · {c.title}
                        </span>
                        <div className="tabular-nums" style={{ display: 'flex', gap: 4 }}>
                          <span className="badge">统{c.command}</span>
                          <span className="badge">政{c.stewardship}</span>
                          <span className="badge">交{c.diplomacy}</span>
                          {c.injuredMonthsLeft > 0 && (
                            <span className="badge badge-rust">伤{c.injuredMonthsLeft}月</span>
                          )}
                        </div>
                      </div>
                      <span className="character-bio">
                        特质：{c.trait} · 月俸 {c.upkeepGold}金
                      </span>
                    </div>
                  ))}
                </div>
              </div>
            )}
          </div>
        </section>

        <section className="flat-section" aria-label="合法继承人册封">
          <div className="flat-section-head">
            <h3>
              <ScrollText size={14} className="metric-icon" />
              <span>血脉与合法继承人</span>
            </h3>
            {state.heir.registered ? (
              <span className="badge badge-moss">已册封</span>
            ) : (
              <span className="badge badge-rust">
                <AlertTriangle size={10} />
                <span>未册封（高危）</span>
              </span>
            )}
          </div>
          <div className="flat-section-body">
            {state.heir.registered ? (
              <div className="hex-info-box">
                <span className="hex-info-key">当前合法继承人</span>
                <span className="hex-info-val">
                  {state.heir.name} · {state.heir.title}
                </span>
                <span style={{ fontSize: 11, color: 'var(--ink-secondary)', marginTop: 3 }}>
                  若领主在暗杀或乱局中不幸身亡，合法继承人将接掌领地与军权，避免触发「停止」败局。
                </span>
              </div>
            ) : (
              <div
                style={{
                  padding: '8px 10px',
                  borderRadius: 'var(--radius-sm)',
                  border: '1px solid var(--rust-border)',
                  backgroundColor: 'var(--rust-subtle)',
                  color: 'var(--rust-bright)',
                  fontSize: 11.5,
                }}
              >
                <Shield size={12} style={{ verticalAlign: '-2px', marginRight: 5 }} />
                尚未册封合法继承人！一旦遭遇暗杀危机确认身亡，将直接导致断嗣终局。
              </div>
            )}

            <form onSubmit={handleRegisterHeir} className="heir-form">
              <div className="field-group">
                <label className="field-label" htmlFor="input-heir-name">
                  继承人名讳
                </label>
                <input
                  id="input-heir-name"
                  className="field-input"
                  type="text"
                  maxLength={22}
                  value={heirNameDraft}
                  onChange={(e) => setHeirNameDraft(e.target.value)}
                  placeholder="输入继承人姓名"
                />
              </div>
              <div className="field-group">
                <label className="field-label" htmlFor="input-heir-title">
                  册封头衔
                </label>
                <input
                  id="input-heir-title"
                  className="field-input"
                  type="text"
                  maxLength={18}
                  value={heirTitleDraft}
                  onChange={(e) => setHeirTitleDraft(e.target.value)}
                  placeholder="王储 / 领地继承人"
                />
              </div>
              <button
                type="submit"
                className="btn btn-primary"
                disabled={!heirNameDraft.trim()}
              >
                {state.heir.registered ? '更易册封' : '颁布册封'}
              </button>
            </form>
          </div>
        </section>
      </div>
    </>
  );
}
