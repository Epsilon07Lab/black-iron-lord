import { useMemo, useState } from 'react';
import {
  Building2,
  Plus,
  ArrowUpCircle,
  Trash2,
  Hammer,
  Coins,
  Users,
  Shield,
  Lock,
  Compass,
  Store,
  UserCheck,
  X,
  AlertTriangle,
} from 'lucide-react';
import type {
  BuildingCategory,
  BuildingSlot,
  BuildingType,
  GameState,
  PartialResources,
  PlayerAction,
  ResourceKey,
} from '../types/game';
import {
  BUILDING_DEFS,
  NODE_YIELD_DEFS,
  RESOURCE_MARKET_PRICES,
  STAGE_DEFS,
} from '../engine';
import {
  BUILDING_CATEGORY_LABELS,
  NODE_LORE,
  RESOURCE_LORE,
  STAGE_LORE,
} from '../content/worldLore';

interface TerritoryViewProps {
  state: GameState;
  selectedDistrictId: string | null;
  onSelectDistrict: (districtId: string) => void;
  onAction: (action: PlayerAction) => void;
  onJumpToMap: () => void;
  onJumpToEmpire: () => void;
}

const DISTRICT_KIND_LABELS: Record<
  'manor' | 'village' | 'town' | 'fortress' | 'capital',
  string
> = {
  manor: '核心庄园',
  village: '附庸村庄',
  town: '领地城镇',
  fortress: '边防要塞',
  capital: '王都核心',
};

const CATEGORIES: Array<BuildingCategory | 'all'> = [
  'all',
  'economy',
  'industry',
  'civic',
  'military',
  'politics',
];

const TRADABLE_RESOURCES: Array<Exclude<ResourceKey, 'gold' | 'relics'>> = [
  'food',
  'wood',
  'stone',
  'metal',
  'gems',
  'magicMaterials',
  'herbs',
  'tools',
  'weapons',
];

function getMarketUnitPrices(entry: unknown): { buy: number; sellPer10: number; sellPer50: number } {
  const base =
    typeof entry === 'number'
      ? entry
      : entry && typeof entry === 'object' && typeof (entry as Record<string, unknown>).buy === 'number'
        ? ((entry as Record<string, unknown>).buy as number)
        : 2;
  return {
    buy: base,
    sellPer10: Math.floor(base * 0.75 * 10),
    sellPer50: Math.floor(base * 0.75 * 50),
  };
}

function formatResourceList(res: PartialResources | undefined, mult = 1): string {
  if (!res) return '无';
  const parts: string[] = [];
  for (const [k, raw] of Object.entries(res) as Array<[ResourceKey, number | undefined]>) {
    const val = Math.ceil((raw ?? 0) * mult);
    if (val > 0) {
      parts.push(`${val}${RESOURCE_LORE[k].shortName}`);
    }
  }
  return parts.length > 0 ? parts.join(' · ') : '无';
}

function canAffordCost(state: GameState, cost: PartialResources, mult = 1): boolean {
  for (const [k, raw] of Object.entries(cost) as Array<[ResourceKey, number | undefined]>) {
    const need = Math.ceil((raw ?? 0) * mult);
    if (need > 0 && state.resources[k] < need) return false;
  }
  return true;
}

export function TerritoryView({
  state,
  selectedDistrictId,
  onSelectDistrict,
  onAction,
  onJumpToMap,
  onJumpToEmpire,
}: TerritoryViewProps) {
  const [drawerOpen, setDrawerOpen] = useState<boolean>(false);
  const [categoryFilter, setCategoryFilter] = useState<BuildingCategory | 'all'>('all');
  const [confirmDemolishId, setConfirmDemolishId] = useState<string | null>(null);

  const activeDistrict = useMemo(() => {
    const found = state.districts.find((d) => d.id === selectedDistrictId);
    return found ?? state.districts[0] ?? null;
  }, [selectedDistrictId, state.districts]);

  const linkedHex = useMemo(() => {
    if (!activeDistrict) return null;
    return state.hexes.find((h) => h.id === activeDistrict.hexId) ?? null;
  }, [activeDistrict, state.hexes]);

  const builtBuildingTypesAcrossRealm = useMemo(() => {
    const set = new Set<BuildingType>();
    for (const d of state.districts) {
      for (const b of d.buildings) {
        if (b.activeLevel > 0 || b.monthsLeft === 0) {
          set.add(b.type);
        }
      }
    }
    return set;
  }, [state.districts]);

  const totalManorHalls = useMemo(() => {
    let count = 0;
    for (const d of state.districts) {
      for (const b of d.buildings) {
        if (b.type === 'manor_hall') count += 1;
      }
    }
    return count;
  }, [state.districts]);

  const currentStageOrder = STAGE_DEFS[state.stage].order;
  const maxDistricts = STAGE_DEFS[state.stage].maxDistricts;
  const totalPop = state.population.civilians + state.population.military;
  const governorChar = activeDistrict?.governorId
    ? state.roster.find((c) => c.id === activeDistrict.governorId) ?? null
    : null;

  const blueprintList = useMemo(() => {
    const all = Object.values(BUILDING_DEFS);
    if (categoryFilter === 'all') return all;
    return all.filter((def) => def.category === categoryFilter);
  }, [categoryFilter]);

  const emptySlotCount = activeDistrict
    ? Math.max(0, activeDistrict.maxBuildings - activeDistrict.buildings.length)
    : 0;

  return (
    <>
      <header className="view-header">
        <div>
          <h2>
            <Building2 size={16} className="metric-icon" />
            <span>领地建设与民生市场</span>
          </h2>
          <p className="view-header-sub">
            每座领地区块容纳 6 槽建筑，可自由建造、升级至 3 级或拆除改建（返还 50% 木/石/金属）
          </p>
        </div>
        <button type="button" className="btn btn-sm btn-steel" onClick={onJumpToMap}>
          <Compass size={13} />
          <span>前往地图开辟新区块</span>
        </button>
      </header>

      <section className="kpi-strip tabular-nums" aria-label="领地综合概览">
        <div className="kpi-cell">
          <span className="kpi-label">已开辟领地区块</span>
          <span className="kpi-value">
            {state.districts.length} / {maxDistricts}
          </span>
          <span className="kpi-note">
            总建筑 {state.districts.reduce((s, d) => s + d.buildings.length, 0)} /{' '}
            {state.districts.length * 6} 槽
          </span>
        </div>
        <div className="kpi-cell">
          <span className="kpi-label">领地总人口 / 容量</span>
          <span className="kpi-value">
            {totalPop} / {state.population.capacity}
          </span>
          <span className="kpi-note">
            平民 {state.population.civilians} · 军人 {state.population.military}
          </span>
        </div>
        <div className="kpi-cell">
          <span className="kpi-label">每月人口净增长</span>
          <span
            className={`kpi-value ${
              state.previewLedger.populationGrowth > 0
                ? 'delta-pos'
                : state.previewLedger.populationGrowth < 0
                  ? 'delta-neg'
                  : ''
            }`}
          >
            {state.previewLedger.populationGrowth >= 0
              ? `+${state.previewLedger.populationGrowth}`
              : state.previewLedger.populationGrowth}
            /月
          </span>
          <span className="kpi-note">每座 1 级民居稳定提供 +5/月 人口</span>
        </div>
        <div className="kpi-cell">
          <span className="kpi-label">领地治安与粮情</span>
          <span className="kpi-value">
            {Math.round(state.population.order)} / 100
          </span>
          <span className="kpi-note">
            {state.previewLedger.foodShortage && state.race !== 'undead' ? (
              <span className="delta-neg">口粮告急，请建农田或市场购粮</span>
            ) : (
              '粮草供应平稳'
            )}
          </span>
        </div>
      </section>

      {/* 多领地区块切换标签 */}
      <div className="district-tabs" role="tablist" aria-label="切换领地区块">
        {state.districts.map((dist) => {
          const isActive = dist.id === activeDistrict?.id;
          const gov = dist.governorId
            ? state.roster.find((c) => c.id === dist.governorId)
            : null;
          return (
            <button
              key={dist.id}
              type="button"
              role="tab"
              aria-selected={isActive}
              className={`district-tab ${isActive ? 'is-active' : ''}`}
              onClick={() => {
                onSelectDistrict(dist.id);
                setConfirmDemolishId(null);
              }}
            >
              <span style={{ fontWeight: 600 }}>{dist.name}</span>
              <span className="badge">{DISTRICT_KIND_LABELS[dist.kind]}</span>
              <span className="badge badge-bronze tabular-nums">
                {dist.buildings.length}/{dist.maxBuildings}
              </span>
              {gov && (
                <span className="badge badge-moss">
                  <UserCheck size={10} />
                  <span>{gov.name}</span>
                </span>
              )}
            </button>
          );
        })}
      </div>

      {/* 当前选中区块的 6 槽建筑网格 */}
      {activeDistrict && (
        <section className="flat-section">
          <div className="flat-section-head">
            <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
              <h3>
                <Hammer size={14} className="metric-icon" />
                <span>{activeDistrict.name}</span>
              </h3>
              <span className="badge badge-bronze tabular-nums">
                建筑槽 {activeDistrict.buildings.length} / {activeDistrict.maxBuildings}
              </span>
              {linkedHex && (
                <span className="badge">
                  地块：{NODE_LORE[linkedHex.nodeType].name}（
                  {formatResourceList(NODE_YIELD_DEFS[linkedHex.nodeType].yields)}/月）
                </span>
              )}
            </div>
            <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
              <span className="badge badge-steel">
                <UserCheck size={11} />
                <span>总督：{governorChar ? governorChar.name : '领主直辖'}</span>
              </span>
              <button
                type="button"
                className="btn btn-xs"
                onClick={onJumpToEmpire}
              >
                委任总督
              </button>
            </div>
          </div>

          <div className="flat-section-body">
            <div className="slots-grid-6">
              {activeDistrict.buildings.map((slot: BuildingSlot) => {
                const def = BUILDING_DEFS[slot.type];
                const isWorking = slot.monthsLeft > 0;
                const nextLevel = slot.level < 3 ? ((slot.level + 1) as 2 | 3) : null;
                const upgradeMult = nextLevel === 2 ? def.upgradeMult2 : def.upgradeMult3;
                const canUpgrade =
                  !isWorking &&
                  nextLevel !== null &&
                  canAffordCost(state, def.cost, upgradeMult);
                const isLastManorHall =
                  slot.type === 'manor_hall' && totalManorHalls <= 1;
                const isConfirming = confirmDemolishId === slot.id;

                return (
                  <article
                    key={slot.id}
                    className={`building-slot-card ${isWorking ? 'is-building' : ''}`}
                  >
                    <div>
                      <div className="slot-top">
                        <div className="slot-identity">
                          <span className="slot-name">{def.name}</span>
                          <span className="badge badge-bronze tabular-nums">
                            Lv.{slot.level}
                          </span>
                        </div>
                        <span className="badge">
                          {BUILDING_CATEGORY_LABELS[def.category]}
                        </span>
                      </div>

                      <div className="slot-metrics tabular-nums" style={{ marginTop: 6 }}>
                        {isWorking && (
                          <span className="badge badge-amber" style={{ alignSelf: 'flex-start' }}>
                            {slot.activeLevel === 0 ? '建造中' : `扩建中（现按Lv.${slot.activeLevel}运作）`} · 余{' '}
                            {slot.monthsLeft} 月
                          </span>
                        )}
                        {Object.keys(def.produces).length > 0 && (
                          <span className="delta-pos">
                            产出：{formatResourceList(def.produces, Math.max(1, slot.activeLevel || slot.level))}/月
                          </span>
                        )}
                        {def.consumes && Object.keys(def.consumes).length > 0 && (
                          <span style={{ color: 'var(--amber)' }}>
                            加工消耗：{formatResourceList(def.consumes, Math.max(1, slot.activeLevel || slot.level))}/月
                          </span>
                        )}
                        {(def.popGrowthPerMonth > 0 || def.popCapBonus > 0) && (
                          <span style={{ color: 'var(--moss-bright)' }}>
                            <Users size={11} style={{ verticalAlign: '-1px', marginRight: 3 }} />
                            {def.popGrowthPerMonth > 0 ? `+${def.popGrowthPerMonth}人口/月 · ` : ''}
                            容量+{def.popCapBonus}
                          </span>
                        )}
                        {def.defenseBonus > 0 && (
                          <span style={{ color: 'var(--steel-bright)' }}>
                            <Shield size={11} style={{ verticalAlign: '-1px', marginRight: 3 }} />
                            防御 +{def.defenseBonus}
                          </span>
                        )}
                        <span style={{ color: 'var(--ink-muted)' }}>
                          维护：{def.upkeepGold}金/月
                        </span>
                      </div>
                    </div>

                    <div className="slot-actions">
                      {isConfirming ? (
                        <>
                          <span style={{ fontSize: 11, color: 'var(--rust-bright)', width: '100%' }}>
                            <AlertTriangle size={11} style={{ verticalAlign: '-1px', marginRight: 3 }} />
                            确认拆除？返还 50% 木/石/金属
                          </span>
                          <button
                            type="button"
                            className="btn btn-xs btn-danger"
                            onClick={() => {
                              onAction({
                                type: 'DEMOLISH_BUILDING',
                                districtId: activeDistrict.id,
                                buildingId: slot.id,
                              });
                              setConfirmDemolishId(null);
                            }}
                          >
                            确认拆除
                          </button>
                          <button
                            type="button"
                            className="btn btn-xs"
                            onClick={() => setConfirmDemolishId(null)}
                          >
                            取消
                          </button>
                        </>
                      ) : (
                        <>
                          {nextLevel !== null && (
                            <button
                              type="button"
                              className="btn btn-xs btn-primary"
                              disabled={!canUpgrade}
                              onClick={() =>
                                onAction({
                                  type: 'UPGRADE_BUILDING',
                                  districtId: activeDistrict.id,
                                  buildingId: slot.id,
                                })
                              }
                              title={`升级至 Lv.${nextLevel} 造价：${formatResourceList(def.cost, upgradeMult)}`}
                            >
                              <ArrowUpCircle size={12} />
                              <span>升至 Lv.{nextLevel}</span>
                            </button>
                          )}
                          <button
                            type="button"
                            className="btn btn-xs btn-danger"
                            disabled={isLastManorHall}
                            onClick={() => setConfirmDemolishId(slot.id)}
                            title={
                              isLastManorHall
                                ? '全领地最后一座核心领主府邸不可拆除'
                                : '拆除建筑并返还 50% 木材/石料/金属'
                            }
                          >
                            <Trash2 size={12} />
                            <span>拆除</span>
                          </button>
                        </>
                      )}
                    </div>
                  </article>
                );
              })}

              {Array.from({ length: emptySlotCount }).map((_, idx) => (
                <button
                  key={`empty-${idx}`}
                  type="button"
                  className={`slot-empty-btn ${drawerOpen ? 'is-active' : ''}`}
                  onClick={() => setDrawerOpen(true)}
                >
                  <Plus size={18} />
                  <span>空建筑槽 · 点击展开蓝图建造</span>
                </button>
              ))}
            </div>
          </div>
        </section>
      )}

      {/* 五大类建筑蓝图抽屉 */}
      {activeDistrict && drawerOpen && (
        <section className="build-drawer" aria-label="五大类建筑蓝图">
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8, flexWrap: 'wrap' }}>
            <h3 style={{ fontSize: 14, display: 'inline-flex', alignItems: 'center', gap: 6 }}>
              <Hammer size={14} className="metric-icon" />
              <span>在「{activeDistrict.name}」兴建新建筑</span>
            </h3>
            <button
              type="button"
              className="btn btn-xs btn-ghost"
              onClick={() => setDrawerOpen(false)}
              aria-label="收起建筑蓝图"
            >
              <X size={14} />
              <span>收起蓝图</span>
            </button>
          </div>

          <div className="category-filter-row" role="tablist" aria-label="按建筑类别筛选">
            {CATEGORIES.map((cat) => (
              <button
                key={cat}
                type="button"
                role="tab"
                aria-selected={categoryFilter === cat}
                className={`btn btn-xs ${categoryFilter === cat ? 'btn-primary' : ''}`}
                onClick={() => setCategoryFilter(cat)}
              >
                {cat === 'all' ? '全部 18 种建筑' : BUILDING_CATEGORY_LABELS[cat]}
              </button>
            ))}
          </div>

          <div className="build-catalog">
            {blueprintList.map((def) => {
              const stageLocked = currentStageOrder < STAGE_DEFS[def.requiredStage].order;
              const empireLocked = Boolean(def.requiresEmpire && !state.empire.established);
              const reqBldgMissing = Boolean(
                def.requiredBuilding && !builtBuildingTypesAcrossRealm.has(def.requiredBuilding),
              );
              const duplicateUnique = Boolean(
                def.uniquePerDistrict &&
                  activeDistrict.buildings.some((b) => b.type === def.type),
              );
              const slotsFull = activeDistrict.buildings.length >= activeDistrict.maxBuildings;
              const affordable = canAffordCost(state, def.cost);

              let lockReason: string | null = null;
              if (empireLocked) lockReason = '需建立帝国';
              else if (stageLocked) lockReason = `需阶段：${STAGE_LORE[def.requiredStage].title}`;
              else if (reqBldgMissing && def.requiredBuilding)
                lockReason = `需前置：${BUILDING_DEFS[def.requiredBuilding].name}`;
              else if (duplicateUnique) lockReason = '每区块限建 1 座';
              else if (slotsFull) lockReason = '当前区块 6 槽已满';

              const isLocked = lockReason !== null;

              return (
                <div
                  key={def.type}
                  className={`build-option ${isLocked ? 'is-locked' : ''}`}
                >
                  <div>
                    <div className="build-option-head">
                      <span className="build-option-title">{def.name}</span>
                      <span className="badge">{BUILDING_CATEGORY_LABELS[def.category]}</span>
                    </div>
                    <p className="build-option-desc" style={{ marginTop: 4 }}>
                      {def.shortEffect}
                    </p>
                  </div>

                  <div className="build-option-stats tabular-nums">
                    <span>造价：{formatResourceList(def.cost)}</span>
                    <span>
                      工期：{def.months} 月 · 维护：{def.upkeepGold}金/月
                    </span>
                    {def.type === 'housing' && (
                      <span className="delta-pos">
                        民居特产：+{def.popGrowthPerMonth} 人口/月 · 容量+{def.popCapBonus}
                      </span>
                    )}
                    {def.consumes && Object.keys(def.consumes).length > 0 && (
                      <span style={{ color: 'var(--amber)' }}>
                        原料消耗：{formatResourceList(def.consumes)}/月
                      </span>
                    )}
                  </div>

                  <div className="build-option-foot">
                    {lockReason ? (
                      <span className="badge badge-rust">
                        <Lock size={10} />
                        <span>{lockReason}</span>
                      </span>
                    ) : (
                      <span className="badge badge-moss">可兴建</span>
                    )}

                    <button
                      type="button"
                      className="btn btn-xs btn-primary"
                      disabled={isLocked || !affordable}
                      onClick={() => {
                        onAction({
                          type: 'BUILD_BUILDING',
                          districtId: activeDistrict.id,
                          buildingType: def.type,
                        });
                      }}
                    >
                      <Plus size={12} />
                      <span>{affordable ? '兴建' : '资源不足'}</span>
                    </button>
                  </div>
                </div>
              );
            })}
          </div>
        </section>
      )}

      {/* 领地市场买卖行 */}
      <section className="flat-section" aria-label="领地市场自由买卖行">
        <div className="flat-section-head">
          <h3>
            <Store size={14} className="metric-icon" />
            <span>领地商栈与物资买卖行</span>
          </h3>
          <span className="badge badge-bronze tabular-nums">
            <Coins size={11} />
            <span>国库金币：{Math.floor(state.resources.gold)}</span>
          </span>
        </div>

        <div className="flat-section-body">
          <div className="market-grid tabular-nums">
            {TRADABLE_RESOURCES.map((resKey) => {
              const lore = RESOURCE_LORE[resKey];
              const prices = getMarketUnitPrices(
                (RESOURCE_MARKET_PRICES as Record<string, unknown>)[resKey],
              );
              const stock = Math.floor(state.resources[resKey]);
              return (
                <div key={resKey} className="market-item">
                  <div className="market-item-top">
                    <span style={{ fontWeight: 600, color: 'var(--ink-primary)' }}>
                      {lore.name}
                    </span>
                    <span className="badge">存 {stock}</span>
                  </div>
                  <div style={{ fontSize: 11, color: 'var(--ink-muted)' }}>
                    买10耗 {prices.buy * 10}金 · 卖10得 {prices.sellPer10}金
                  </div>
                  <div className="market-item-actions">
                    <div style={{ display: 'flex', gap: 4 }}>
                      <button
                        type="button"
                        className="btn btn-xs btn-moss"
                        disabled={state.resources.gold < prices.buy * 10}
                        onClick={() =>
                          onAction({
                            type: 'MARKET_TRADE',
                            resource: resKey,
                            mode: 'buy',
                            amount: 10,
                          })
                        }
                      >
                        买10
                      </button>
                      <button
                        type="button"
                        className="btn btn-xs btn-moss"
                        disabled={state.resources.gold < prices.buy * 50}
                        onClick={() =>
                          onAction({
                            type: 'MARKET_TRADE',
                            resource: resKey,
                            mode: 'buy',
                            amount: 50,
                          })
                        }
                      >
                        买50
                      </button>
                    </div>
                    <div style={{ display: 'flex', gap: 4 }}>
                      <button
                        type="button"
                        className="btn btn-xs"
                        disabled={stock < 10}
                        onClick={() =>
                          onAction({
                            type: 'MARKET_TRADE',
                            resource: resKey,
                            mode: 'sell',
                            amount: 10,
                          })
                        }
                      >
                        卖10
                      </button>
                      <button
                        type="button"
                        className="btn btn-xs"
                        disabled={stock < 50}
                        onClick={() =>
                          onAction({
                            type: 'MARKET_TRADE',
                            resource: resKey,
                            mode: 'sell',
                            amount: 50,
                          })
                        }
                      >
                        卖50
                      </button>
                    </div>
                  </div>
                </div>
              );
            })}
          </div>
        </div>
      </section>
    </>
  );
}
