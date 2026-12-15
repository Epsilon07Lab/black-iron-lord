import { useState } from 'react';
import {
  Calendar,
  Coins,
  Wheat,
  Trees,
  Mountain,
  Hammer,
  Gem,
  Sparkles,
  Leaf,
  Wrench,
  Swords,
  Landmark,
  Users,
  Shield,
  Crown,
  FolderOpen,
  ChevronRight,
  ChevronDown,
  ChevronUp,
  Snowflake,
  Sun,
  Flower2,
  AlertTriangle,
} from 'lucide-react';
import type { AiChroniclerConfig, GameState, ResourceKey, Season } from '../types/game';
import { IMPERIAL_DECREES, SEASON_EFFECTS } from '../engine';
import {
  MONTH_LABELS,
  RESOURCE_LORE,
  SEASON_LABELS,
  STAGE_LORE,
} from '../content/worldLore';

interface TopBarProps {
  state: GameState;
  aiConfig: AiChroniclerConfig;
  onEndMonth: () => void;
  onOpenSettings: () => void;
}

const PRIMARY_RESOURCES: ResourceKey[] = ['gold', 'food', 'wood', 'stone', 'metal'];
const SECONDARY_RESOURCES: ResourceKey[] = [
  'gems',
  'magicMaterials',
  'herbs',
  'tools',
  'weapons',
  'relics',
];

function fmtSigned(n: number): string {
  const r = Math.round(n);
  return r > 0 ? `+${r}` : `${r}`;
}

function deltaCls(n: number): string {
  const r = Math.round(n);
  if (r > 0) return 'delta-pos';
  if (r < 0) return 'delta-neg';
  return 'delta-zero';
}

function SeasonIcon({ season }: { season: Season }) {
  switch (season) {
    case 'spring':
      return <Flower2 size={11} />;
    case 'summer':
      return <Sun size={11} />;
    case 'autumn':
      return <Leaf size={11} />;
    case 'winter':
      return <Snowflake size={11} />;
  }
}

function ResourceIcon({ k }: { k: ResourceKey }) {
  switch (k) {
    case 'gold':
      return <Coins size={13} className="metric-icon" />;
    case 'food':
      return <Wheat size={13} className="metric-icon is-moss" />;
    case 'wood':
      return <Trees size={13} className="metric-icon is-moss" />;
    case 'stone':
      return <Mountain size={13} className="metric-icon is-steel" />;
    case 'metal':
      return <Hammer size={13} className="metric-icon is-steel" />;
    case 'gems':
      return <Gem size={12} className="metric-icon" />;
    case 'magicMaterials':
      return <Sparkles size={12} className="metric-icon is-arcane" />;
    case 'herbs':
      return <Leaf size={12} className="metric-icon is-moss" />;
    case 'tools':
      return <Wrench size={12} className="metric-icon is-steel" />;
    case 'weapons':
      return <Swords size={12} className="metric-icon is-rust" />;
    case 'relics':
      return <Landmark size={12} className="metric-icon" />;
  }
}

export function TopBar({
  state,
  aiConfig,
  onEndMonth,
  onOpenSettings,
}: TopBarProps) {
  const [showSecondary, setShowSecondary] = useState<boolean>(true);
  const { resources, previewLedger, population, season, stage, empire } = state;

  const totalPop = population.civilians + population.military;
  const stageLore = STAGE_LORE[stage];
  const seasonEffect = SEASON_EFFECTS[season];
  const monthLabel = MONTH_LABELS[state.month] ?? `${state.month}月`;
  const realmTitle = empire.established && empire.empireName ? empire.empireName : state.manorName;
  const decreeInfo = empire.activeDecree ? IMPERIAL_DECREES[empire.activeDecree] : null;
  const endMonthDisabled = Boolean(state.pendingEvent || state.ending);

  return (
    <header className="topbar-wrap" aria-label="领地资源与月度历法顶栏">
      <div className="topbar-primary">
        <div className="topbar-left">
          <div className="topbar-realm">
            <div className="topbar-manor-row">
              <span className="topbar-manor-name" title={realmTitle}>
                {realmTitle}
              </span>
              <span
                className={`badge ${stage === 'emperor' ? 'badge-bronze' : 'badge-steel'}`}
                title={stageLore.desc}
              >
                <Crown size={10} />
                <span>{stageLore.title}</span>
              </span>
            </div>
            <div className="topbar-calendar-row tabular-nums">
              <Calendar size={11} />
              <span title={monthLabel}>
                第四纪元 {state.year}年 {state.month}月 · {SEASON_LABELS[season]}
              </span>
              <span
                className={`season-pill is-${season}`}
                title={`${seasonEffect.name}：${seasonEffect.summary}（粮产×${seasonEffect.foodMult}，商贸×${seasonEffect.tradeMult}${seasonEffect.mobilityPenalty > 0 ? `，行军机动-${seasonEffect.mobilityPenalty}` : ''}${seasonEffect.supplyCostMult > 1 ? `，补给×${seasonEffect.supplyCostMult}` : ''}）`}
              >
                <SeasonIcon season={season} />
                <span>{seasonEffect.name}</span>
              </span>
            </div>
          </div>
        </div>

        <div className="topbar-metrics tabular-nums" aria-label="核心资源与人口">
          {PRIMARY_RESOURCES.map((key) => {
            const lore = RESOURCE_LORE[key];
            const net = previewLedger.net[key] ?? 0;
            return (
              <div
                key={key}
                className="metric-chip"
                title={`${lore.name}：${lore.desc}（下月预计净变动 ${fmtSigned(net)}）`}
              >
                <ResourceIcon k={key} />
                <div className="metric-stack">
                  <span className="metric-label">{lore.shortName}</span>
                  <span className="metric-value">
                    <span>{Math.floor(resources[key])}</span>
                    <span className={`metric-delta ${deltaCls(net)}`}>
                      {fmtSigned(net)}
                    </span>
                  </span>
                </div>
              </div>
            );
          })}

          <div
            className="metric-chip"
            title={`总人口 ${totalPop}（平民 ${population.civilians} / 军人 ${population.military}），上限 ${population.capacity}；预计下月净增 ${fmtSigned(previewLedger.populationGrowth)} 人`}
          >
            <Users size={13} className="metric-icon is-moss" />
            <div className="metric-stack">
              <span className="metric-label">人口 / 上限</span>
              <span className="metric-value">
                <span>
                  {totalPop}/{population.capacity}
                </span>
                <span className={`metric-delta ${deltaCls(previewLedger.populationGrowth)}`}>
                  {fmtSigned(previewLedger.populationGrowth)}/月
                </span>
              </span>
            </div>
          </div>

          <div
            className="metric-chip"
            title={`领地治安 ${population.order}/100（下月预计 ${fmtSigned(previewLedger.orderDelta)}）`}
          >
            <Shield
              size={13}
              className={`metric-icon ${population.order < 40 ? 'is-rust' : 'is-steel'}`}
            />
            <div className="metric-stack">
              <span className="metric-label">治安</span>
              <span className="metric-value">
                <span>{Math.round(population.order)}</span>
                {previewLedger.orderDelta !== 0 && (
                  <span className={`metric-delta ${deltaCls(previewLedger.orderDelta)}`}>
                    {fmtSigned(previewLedger.orderDelta)}
                  </span>
                )}
              </span>
            </div>
          </div>
        </div>

        <div className="topbar-right">
          <button
            type="button"
            className="btn btn-xs btn-ghost"
            onClick={() => setShowSecondary((prev) => !prev)}
            title={showSecondary ? '折叠次级物资栏' : '展开全部次级与工业物资'}
            aria-expanded={showSecondary}
          >
            <span>物资栏</span>
            {showSecondary ? <ChevronUp size={12} /> : <ChevronDown size={12} />}
          </button>

          <button
            type="button"
            className="btn btn-sm"
            onClick={onOpenSettings}
            title="管理本地存档与外部 AI 史官接口"
          >
            <FolderOpen size={13} />
            <span>存档/史官</span>
            {aiConfig.enabled && <span className="ai-status-dot" title="外部 AI 史官已启用" />}
          </button>

          <button
            type="button"
            className="btn btn-primary"
            disabled={endMonthDisabled}
            onClick={onEndMonth}
            title={
              state.pendingEvent
                ? '请先处理当前弹出的月度事件'
                : '结算本月收支、建筑工期、人口增长、军团机动与列强动态'
            }
          >
            <span>进入下月</span>
            <ChevronRight size={14} />
          </button>
        </div>
      </div>

      {showSecondary && (
        <div className="topbar-secondary tabular-nums" aria-label="细分工业与特种物资">
          <div className="secondary-res-list">
            {SECONDARY_RESOURCES.map((key) => {
              const lore = RESOURCE_LORE[key];
              const net = previewLedger.net[key] ?? 0;
              return (
                <span
                  key={key}
                  className="secondary-res-item"
                  title={`${lore.name}：${lore.desc}`}
                >
                  <ResourceIcon k={key} />
                  <span>{lore.shortName}</span>
                  <strong>{Math.floor(resources[key])}</strong>
                  <span className={deltaCls(net)}>({fmtSigned(net)})</span>
                </span>
              );
            })}
          </div>

          <div className="topbar-secondary-tags">
            {previewLedger.foodShortage && state.race !== 'undead' && (
              <span className="badge badge-rust" title="本月预计口粮不足，将影响人口增长与治安">
                <AlertTriangle size={10} />
                <span>粮荒预警</span>
              </span>
            )}
            {decreeInfo && (
              <span className="badge badge-arcane" title={decreeInfo.summary}>
                <Crown size={10} />
                <span>法令：{decreeInfo.name}</span>
              </span>
            )}
            <span className="badge" title={seasonEffect.summary}>
              第 {state.turn} 月
            </span>
          </div>
        </div>
      )}
    </header>
  );
}
