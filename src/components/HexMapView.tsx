import { useMemo, useState } from 'react';
import {
  Map as MapIcon,
  Globe,
  Compass,
  Swords,
  Footprints,
  PlusSquare,
  ZoomIn,
  ZoomOut,
  Crosshair,
  Building2,
  Shield,
  Sparkles,
  ScrollText,
} from 'lucide-react';
import type {
  FactionState,
  GameState,
  HexTerrain,
  HexTile,
  Legion,
  PlayerAction,
  ResourceKey,
  ResourceNodeType,
} from '../types/game';
import {
  NODE_YIELD_DEFS,
  STAGE_DEFS,
  getHexNeighbors,
  hexDistance,
} from '../engine';
import {
  CONTINENT_LABELS,
  NODE_LORE,
  RELATION_LABELS,
  RESOURCE_LORE,
  TERRAIN_LABELS,
} from '../content/worldLore';

interface HexMapViewProps {
  state: GameState;
  selectedHexId: string | null;
  onSelectHex: (hexId: string) => void;
  onAction: (action: PlayerAction) => void;
  onJumpToDistrict: (districtId: string) => void;
  onJumpToMilitary: () => void;
}

type MapMode = 'regional' | 'world';

const HEX_SIZE = 32;
const SQRT3 = Math.sqrt(3);

function hexToPixel(q: number, r: number): { x: number; y: number } {
  return {
    x: HEX_SIZE * SQRT3 * (q + r / 2),
    y: HEX_SIZE * 1.5 * r,
  };
}

function hexPolygonPoints(cx: number, cy: number, radius: number): string {
  const pts: string[] = [];
  for (let i = 0; i < 6; i++) {
    const angleRad = ((60 * i - 30) * Math.PI) / 180;
    const px = cx + radius * Math.cos(angleRad);
    const py = cy + radius * Math.sin(angleRad);
    pts.push(`${px.toFixed(1)},${py.toFixed(1)}`);
  }
  return pts.join(' ');
}

const TERRAIN_FILL_VAR: Record<HexTerrain, string> = {
  ocean: 'var(--hex-ocean)',
  plains: 'var(--hex-plains)',
  forest: 'var(--hex-forest)',
  hills: 'var(--hex-hills)',
  mountain: 'var(--hex-mountain)',
  tundra: 'var(--hex-tundra)',
  swamp: 'var(--hex-swamp)',
  desert: 'var(--hex-desert)',
};

const NODE_SHORT_TAG: Record<ResourceNodeType, string> = {
  none: '',
  manor_seat: '庄园',
  village: '村庄',
  farmland: '良田',
  forest_grove: '密林',
  iron_mine: '铁矿',
  stone_quarry: '采石',
  gold_mine: '金矿',
  silver_mine: '银矿',
  mana_crystal: '魔晶',
  spice_estate: '香料',
  ancient_ruin: '遗迹',
  fortress: '要塞',
  port: '港口',
  city: '城镇',
};

export function HexMapView({
  state,
  selectedHexId,
  onSelectHex,
  onAction,
  onJumpToDistrict,
  onJumpToMilitary,
}: HexMapViewProps) {
  const [mapMode, setMapMode] = useState<MapMode>('regional');
  const [zoom, setZoom] = useState<number>(1);
  const [activeLegionId, setActiveLegionId] = useState<string>('');
  const [customDistrictName, setCustomDistrictName] = useState<string>('');

  const factionById = useMemo(() => {
    const map = new Map<string, FactionState>();
    for (const f of state.factions) map.set(f.id, f);
    return map;
  }, [state.factions]);

  const hexById = useMemo(() => {
    const map = new Map<string, HexTile>();
    for (const h of state.hexes) map.set(h.id, h);
    return map;
  }, [state.hexes]);

  const legionsByHex = useMemo(() => {
    const map = new Map<string, Legion[]>();
    for (const l of state.legions) {
      if (l.size <= 0) continue;
      const list = map.get(l.hexId) ?? [];
      list.push(l);
      map.set(l.hexId, list);
    }
    return map;
  }, [state.legions]);

  const playerLegions = useMemo(
    () => state.legions.filter((l) => l.ownerId === 'player'),
    [state.legions],
  );

  const activeLegion = useMemo(() => {
    const found = playerLegions.find((l) => l.id === activeLegionId);
    if (found) return found;
    return playerLegions.find((l) => l.movesLeft > 0) ?? playerLegions[0] ?? null;
  }, [activeLegionId, playerLegions]);

  const defaultFocusHex = useMemo(() => {
    return (
      state.hexes.find((h) => h.ownerId === 'player' && h.nodeType === 'manor_seat') ??
      state.hexes.find((h) => h.ownerId === 'player') ??
      state.hexes.find((h) => h.terrain !== 'ocean') ??
      state.hexes[0] ??
      null
    );
  }, [state.hexes]);

  const selectedHex = useMemo(() => {
    if (selectedHexId && hexById.has(selectedHexId)) {
      return hexById.get(selectedHexId) ?? null;
    }
    return defaultFocusHex;
  }, [defaultFocusHex, hexById, selectedHexId]);

  const visibleHexes = useMemo(() => {
    if (mapMode === 'world') return state.hexes;
    const anchorHexes = state.hexes.filter(
      (h) =>
        h.ownerId === 'player' ||
        playerLegions.some((l) => l.hexId === h.id),
    );
    if (anchorHexes.length === 0) return state.hexes;
    const filtered = state.hexes.filter((h) => {
      if (h.explored || h.ownerId === 'player') return true;
      return anchorHexes.some((a) => hexDistance(a, h) <= 3);
    });
    return filtered.length > 0 ? filtered : state.hexes;
  }, [mapMode, playerLegions, state.hexes]);

  const { reachableMoveIds, reachableAttackIds } = useMemo(() => {
    const moveSet = new Set<string>();
    const attackSet = new Set<string>();
    if (!activeLegion || activeLegion.movesLeft <= 0 || activeLegion.size <= 0) {
      return { reachableMoveIds: moveSet, reachableAttackIds: attackSet };
    }
    const neighbors = getHexNeighbors(state.hexes, activeLegion.hexId);
    for (const n of neighbors) {
      if (n.terrain === 'ocean') continue;
      const enemiesHere = (legionsByHex.get(n.id) ?? []).some(
        (l) => l.ownerId !== 'player' && l.size > 0,
      );
      const isHostileTarget =
        (n.ownerId !== null && n.ownerId !== 'player') ||
        n.garrisonPower > 0 ||
        enemiesHere;
      if (isHostileTarget) {
        attackSet.add(n.id);
      } else {
        moveSet.add(n.id);
      }
    }
    return { reachableMoveIds: moveSet, reachableAttackIds: attackSet };
  }, [activeLegion, legionsByHex, state.hexes]);

  const viewBoxStr = useMemo(() => {
    if (visibleHexes.length === 0) return '0 0 800 500';
    let minX = Infinity;
    let maxX = -Infinity;
    let minY = Infinity;
    let maxY = -Infinity;
    for (const h of visibleHexes) {
      const { x, y } = hexToPixel(h.q, h.r);
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
    const pad = HEX_SIZE * 1.45;
    const baseW = maxX - minX + pad * 2;
    const baseH = maxY - minY + pad * 2;
    const cx = (minX + maxX) / 2;
    const cy = (minY + maxY) / 2;
    const w = baseW / zoom;
    const h = baseH / zoom;
    return `${(cx - w / 2).toFixed(1)} ${(cy - h / 2).toFixed(1)} ${w.toFixed(1)} ${h.toFixed(1)}`;
  }, [visibleHexes, zoom]);

  const activeLegionHex = activeLegion ? hexById.get(activeLegion.hexId) ?? null : null;
  const canActiveLegionReachSelected = Boolean(
    activeLegion &&
      activeLegion.size > 0 &&
      activeLegion.movesLeft > 0 &&
      selectedHex &&
      selectedHex.terrain !== 'ocean' &&
      activeLegionHex &&
      hexDistance(activeLegionHex, selectedHex) === 1,
  );

  const selectedOwnerFaction =
    selectedHex?.ownerId && selectedHex.ownerId !== 'player'
      ? factionById.get(selectedHex.ownerId) ?? null
      : null;

  const selectedLegions = selectedHex ? legionsByHex.get(selectedHex.id) ?? [] : [];
  const selectedNodeDef = selectedHex ? NODE_YIELD_DEFS[selectedHex.nodeType] : null;
  const selectedNodeLore = selectedHex ? NODE_LORE[selectedHex.nodeType] : null;
  const maxDistricts = STAGE_DEFS[state.stage].maxDistricts;
  const canExpandSelected = Boolean(
    selectedHex &&
      selectedHex.ownerId === 'player' &&
      !selectedHex.districtId &&
      selectedHex.terrain !== 'ocean' &&
      selectedNodeDef?.canExpandDistrict &&
      state.districts.length < maxDistricts,
  );

  const selectedIsAttack = Boolean(
    selectedHex && reachableAttackIds.has(selectedHex.id),
  );

  const handleMarchOrAttack = () => {
    if (!activeLegion || !selectedHex) return;
    onAction({
      type: 'MOVE_OR_ATTACK_LEGION',
      legionId: activeLegion.id,
      targetHexId: selectedHex.id,
    });
  };

  const handleExpandDistrict = () => {
    if (!selectedHex) return;
    const trimmed = customDistrictName.trim();
    onAction({
      type: 'EXPAND_DISTRICT',
      hexId: selectedHex.id,
      ...(trimmed ? { name: trimmed } : {}),
    });
    setCustomDistrictName('');
  };

  return (
    <div className="hexmap-shell">
      <div className="hexmap-toolbar">
        <div className="hexmap-toolbar-group">
          <div className="segmented-toggle" role="tablist" aria-label="地图层级切换">
            <button
              type="button"
              role="tab"
              aria-selected={mapMode === 'regional'}
              className={`segmented-btn ${mapMode === 'regional' ? 'is-active' : ''}`}
              onClick={() => {
                setMapMode('regional');
                setZoom(1);
              }}
            >
              <Compass size={13} />
              <span>地区地图</span>
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={mapMode === 'world'}
              className={`segmented-btn ${mapMode === 'world' ? 'is-active' : ''}`}
              onClick={() => {
                setMapMode('world');
                setZoom(1);
              }}
            >
              <Globe size={13} />
              <span>世界地图</span>
            </button>
          </div>

          <button
            type="button"
            className="btn btn-xs"
            onClick={() => setZoom((z) => Math.min(1.6, +(z + 0.15).toFixed(2)))}
            title="放大地图"
            aria-label="放大地图"
          >
            <ZoomIn size={13} />
          </button>
          <button
            type="button"
            className="btn btn-xs"
            onClick={() => setZoom((z) => Math.max(0.85, +(z - 0.15).toFixed(2)))}
            title="缩小地图"
            aria-label="缩小地图"
          >
            <ZoomOut size={13} />
          </button>
          <button
            type="button"
            className="btn btn-xs"
            onClick={() => {
              setZoom(1);
              if (defaultFocusHex) onSelectHex(defaultFocusHex.id);
            }}
            title="回到领地核心"
          >
            <Crosshair size={12} />
            <span>领地中心</span>
          </button>
        </div>

        <div className="hexmap-toolbar-group">
          <span className="field-label" style={{ whiteSpace: 'nowrap' }}>
            指挥军团：
          </span>
          {playerLegions.length === 0 ? (
            <button
              type="button"
              className="btn btn-xs btn-steel"
              onClick={onJumpToMilitary}
            >
              <Swords size={12} />
              <span>前往组建军团</span>
            </button>
          ) : (
            <>
              <select
                className="field-select tabular-nums"
                style={{ width: 'auto', minWidth: 160, padding: '3px 8px' }}
                value={activeLegion?.id ?? ''}
                onChange={(e) => setActiveLegionId(e.target.value)}
                aria-label="选择执行行军或攻占的我方军团"
              >
                {playerLegions.map((l) => (
                  <option key={l.id} value={l.id}>
                    {l.name}（{l.size}人 · 机动 {l.movesLeft}/{l.mobility}）
                  </option>
                ))}
              </select>
              {activeLegion && (
                <button
                  type="button"
                  className="btn btn-xs"
                  onClick={() => onSelectHex(activeLegion.hexId)}
                  title="选中当前军团所在格"
                >
                  <Footprints size={12} />
                  <span>定位</span>
                </button>
              )}
            </>
          )}
        </div>
      </div>

      <div className="hexmap-workspace">
        <div className="hexmap-canvas-wrap">
          <svg
            className="hexmap-svg"
            viewBox={viewBoxStr}
            preserveAspectRatio="xMidYMid meet"
            role="img"
            aria-label={
              mapMode === 'regional'
                ? '蜂窝六边形地区战略地图'
                : '蜂窝六边形双大陆世界地图'
            }
          >
            {visibleHexes.map((hex) => {
              const { x, y } = hexToPixel(hex.q, hex.r);
              const isOcean = hex.terrain === 'ocean';
              const isSelected = selectedHex?.id === hex.id;
              const isPlayer = hex.ownerId === 'player';
              const ownerFaction =
                hex.ownerId && !isPlayer ? factionById.get(hex.ownerId) : null;
              const isMoveTarget = reachableMoveIds.has(hex.id);
              const isAttackTarget = reachableAttackIds.has(hex.id);
              const stationed = legionsByHex.get(hex.id) ?? [];
              const playerUnitHere = stationed.find((l) => l.ownerId === 'player');
              const enemyUnitHere = stationed.find((l) => l.ownerId !== 'player');
              const nodeTag = NODE_SHORT_TAG[hex.nodeType];

              let strokeColor = isOcean
                ? 'var(--hex-ocean-stroke)'
                : 'var(--hex-land-stroke)';
              let strokeWidth = isOcean ? 0.8 : 1.25;
              let strokeDasharray: string | undefined;

              if (isPlayer) {
                strokeColor = 'var(--hex-player-stroke)';
                strokeWidth = 2;
              } else if (ownerFaction) {
                strokeColor = ownerFaction.color;
                strokeWidth = 1.8;
              }

              if (isMoveTarget) {
                strokeColor = 'var(--hex-reachable-stroke)';
                strokeWidth = 2.4;
                strokeDasharray = '4 2';
              } else if (isAttackTarget) {
                strokeColor = 'var(--hex-attack-stroke)';
                strokeWidth = 2.5;
                strokeDasharray = '4 2';
              }

              if (isSelected) {
                strokeColor = 'var(--hex-selected-stroke)';
                strokeWidth = 3;
                strokeDasharray = undefined;
              }

              return (
                <g
                  key={hex.id}
                  className="hex-cell"
                  onClick={() => onSelectHex(hex.id)}
                >
                  <title>
                    {hex.name}（{TERRAIN_LABELS[hex.terrain]}
                    {nodeTag ? ` · ${nodeTag}` : ''}
                    {isPlayer
                      ? ' · 我方领地'
                      : ownerFaction
                        ? ` · ${ownerFaction.name}`
                        : ''}
                    ）
                  </title>

                  <polygon
                    className="hex-poly"
                    points={hexPolygonPoints(x, y, HEX_SIZE - 1.1)}
                    fill={TERRAIN_FILL_VAR[hex.terrain]}
                    stroke={strokeColor}
                    strokeWidth={strokeWidth}
                    strokeDasharray={strokeDasharray}
                  />

                  {/* 势力领土微透明着色层 */}
                  {!isOcean && isPlayer && (
                    <polygon
                      points={hexPolygonPoints(x, y, HEX_SIZE - 3.6)}
                      fill="var(--hex-player-tint)"
                      pointerEvents="none"
                    />
                  )}
                  {!isOcean && ownerFaction && (
                    <polygon
                      points={hexPolygonPoints(x, y, HEX_SIZE - 3.6)}
                      fill={ownerFaction.color}
                      fillOpacity={0.22}
                      pointerEvents="none"
                    />
                  )}

                  {/* 已建领地区块内框标识 */}
                  {hex.districtId && (
                    <polygon
                      points={hexPolygonPoints(x, y, HEX_SIZE - 6.5)}
                      fill="none"
                      stroke="var(--bronze-bright)"
                      strokeWidth={1.1}
                      strokeDasharray="2 2"
                      pointerEvents="none"
                    />
                  )}

                  {/* 资源点文字标签 */}
                  {!isOcean && nodeTag && (
                    <text
                      x={x}
                      y={stationed.length > 0 ? y - 9 : y - 2}
                      fontSize={mapMode === 'world' ? 8.5 : 10}
                      fontWeight={hex.nodeType === 'manor_seat' || hex.nodeType === 'city' ? 700 : 600}
                      className="hex-cell-label"
                    >
                      {nodeTag}
                    </text>
                  )}

                  {/* 地区模式下显示简短地名或守军 */}
                  {!isOcean && mapMode === 'regional' && stationed.length === 0 && (
                    <text
                      x={x}
                      y={nodeTag ? y + 10 : y}
                      fontSize={8}
                      className="hex-cell-sub"
                    >
                      {hex.garrisonPower > 0
                        ? `守${hex.garrisonPower}`
                        : hex.name.slice(0, 4)}
                    </text>
                  )}

                  {/* 军团棋子徽标 */}
                  {playerUnitHere && (
                    <g pointerEvents="none">
                      <rect
                        x={x - 16}
                        y={y + 1}
                        width={32}
                        height={14}
                        rx={3}
                        fill="var(--bronze)"
                        stroke="var(--ink-inverse)"
                        strokeWidth={1}
                      />
                      <text
                        x={x}
                        y={y + 8.5}
                        fontSize={8.5}
                        fontWeight={700}
                        fill="var(--ink-inverse)"
                        textAnchor="middle"
                        dominantBaseline="central"
                      >
                        {playerUnitHere.size}
                      </text>
                    </g>
                  )}

                  {!playerUnitHere && enemyUnitHere && (
                    <g pointerEvents="none">
                      <rect
                        x={x - 16}
                        y={y + 1}
                        width={32}
                        height={14}
                        rx={3}
                        fill={
                          factionById.get(enemyUnitHere.ownerId)?.color ?? 'var(--rust)'
                        }
                        stroke="var(--bg-void)"
                        strokeWidth={1}
                      />
                      <text
                        x={x}
                        y={y + 8.5}
                        fontSize={8.5}
                        fontWeight={700}
                        fill="var(--ink-primary)"
                        textAnchor="middle"
                        dominantBaseline="central"
                      >
                        {enemyUnitHere.size}
                      </text>
                    </g>
                  )}
                </g>
              );
            })}
          </svg>

          <div className="hexmap-legend">
            <span className="legend-item">
              <span
                className="legend-dot"
                style={{ backgroundColor: 'var(--bronze)', borderColor: 'var(--bronze-bright)' }}
              />
              <span>我方领土/军团</span>
            </span>
            <span className="legend-item">
              <span
                className="legend-dot"
                style={{ backgroundColor: 'transparent', borderColor: 'var(--hex-reachable-stroke)' }}
              />
              <span>可一步进驻</span>
            </span>
            <span className="legend-item">
              <span
                className="legend-dot"
                style={{ backgroundColor: 'transparent', borderColor: 'var(--hex-attack-stroke)' }}
              />
              <span>可发起攻占</span>
            </span>
            <span className="legend-item">
              <span
                className="legend-dot"
                style={{ backgroundColor: 'var(--hex-ocean)' }}
              />
              <span>五海</span>
            </span>
            {state.factions
              .filter((f) => f.alive)
              .slice(0, 5)
              .map((f) => (
                <span key={f.id} className="legend-item">
                  <span
                    className="legend-dot"
                    style={{ backgroundColor: f.color }}
                  />
                  <span>{f.shortName}</span>
                </span>
              ))}
          </div>
        </div>

        <aside className="hexmap-drawer" aria-label="六边形地块详情与战略指令">
          {selectedHex ? (
            <>
              <div className="hexmap-drawer-head">
                <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 6 }}>
                  <span className="hexmap-drawer-title">{selectedHex.name}</span>
                  <span className="badge tabular-nums">
                    ({selectedHex.q},{selectedHex.r})
                  </span>
                </div>
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5 }}>
                  <span className="badge">{CONTINENT_LABELS[selectedHex.zone]}</span>
                  <span className="badge">{TERRAIN_LABELS[selectedHex.terrain]}</span>
                  {selectedHex.ownerId === 'player' ? (
                    <span className="badge badge-bronze">我方领土</span>
                  ) : selectedOwnerFaction ? (
                    <span
                      className="badge"
                      style={{ borderColor: selectedOwnerFaction.color }}
                    >
                      {selectedOwnerFaction.name} · {RELATION_LABELS[selectedOwnerFaction.relation]}
                    </span>
                  ) : selectedHex.terrain !== 'ocean' ? (
                    <span className="badge">无主荒野</span>
                  ) : null}
                </div>
              </div>

              <div className="hexmap-drawer-body">
                {selectedNodeDef && selectedNodeLore && (
                  <div className="hex-info-box">
                    <span className="hex-info-key">资源点特性</span>
                    <span className="hex-info-val">{selectedNodeLore.name}</span>
                    <span style={{ fontSize: 11, color: 'var(--ink-secondary)' }}>
                      {selectedNodeLore.flavor}
                    </span>
                    <div style={{ display: 'flex', flexWrap: 'wrap', gap: 4, marginTop: 4 }}>
                      {(
                        Object.entries(selectedNodeDef.yields) as Array<
                          [ResourceKey, number | undefined]
                        >
                      )
                        .filter(([, v]) => (v ?? 0) > 0)
                        .map(([k, v]) => (
                          <span key={k} className="badge badge-moss tabular-nums">
                            +{v} {RESOURCE_LORE[k].shortName}/月
                          </span>
                        ))}
                      {selectedHex.nodeType === 'ancient_ruin' && (
                        <span className="badge badge-arcane">
                          <Sparkles size={10} />
                          <span>{selectedHex.ruinExplored ? '遗迹已探索' : '进驻可探索遗物'}</span>
                        </span>
                      )}
                    </div>
                  </div>
                )}

                <div className="hex-info-grid tabular-nums">
                  <div className="hex-info-box">
                    <span className="hex-info-key">常驻守军战力</span>
                    <span className="hex-info-val">
                      <Shield size={11} style={{ marginRight: 3, verticalAlign: '-1px' }} />
                      {selectedHex.garrisonPower}
                    </span>
                  </div>
                  <div className="hex-info-box">
                    <span className="hex-info-key">领地区块</span>
                    <span className="hex-info-val">
                      {selectedHex.districtId ? '已开辟（6槽）' : '未开辟'}
                    </span>
                  </div>
                </div>

                {selectedLegions.length > 0 && (
                  <div className="hex-info-box">
                    <span className="hex-info-key">驻扎军团</span>
                    {selectedLegions.map((l) => {
                      const isMine = l.ownerId === 'player';
                      const fac = !isMine ? factionById.get(l.ownerId) : null;
                      return (
                        <div
                          key={l.id}
                          style={{
                            display: 'flex',
                            alignItems: 'center',
                            justifyContent: 'space-between',
                            fontSize: 11.5,
                            marginTop: 3,
                          }}
                        >
                          <span style={{ color: isMine ? 'var(--bronze-bright)' : 'var(--rust-bright)', fontWeight: 600 }}>
                            {l.name}
                            {fac ? `（${fac.shortName}）` : ''}
                          </span>
                          <span className="tabular-nums">
                            {l.size}人 · 攻{l.attack}/防{l.defense}
                          </span>
                        </div>
                      );
                    })}
                  </div>
                )}

                {/* 战略操作区 */}
                {selectedHex.terrain !== 'ocean' && (
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 7, paddingTop: 4, borderTop: '1px solid var(--border)' }}>
                    {activeLegion && (
                      <button
                        type="button"
                        className={`btn btn-sm ${selectedIsAttack ? 'btn-danger' : 'btn-primary'}`}
                        disabled={!canActiveLegionReachSelected}
                        onClick={handleMarchOrAttack}
                      >
                        {selectedIsAttack ? <Swords size={13} /> : <Footprints size={13} />}
                        <span>
                          {selectedIsAttack
                            ? `${activeLegion.name} · 发起攻占`
                            : `${activeLegion.name} · 行军进驻`}
                        </span>
                      </button>
                    )}

                    {activeLegion && !canActiveLegionReachSelected && activeLegionHex?.id !== selectedHex.id && (
                      <span style={{ fontSize: 11, color: 'var(--ink-muted)' }}>
                        {activeLegion.size <= 0
                          ? '所选军团尚无兵员，请先前往「军团与人物」征募。'
                          : activeLegion.movesLeft <= 0
                            ? `${activeLegion.name} 本月机动力已耗尽，下月自动恢复。`
                            : `需位于相邻六边形格方可一步行军或进攻（当前距离 ${activeLegionHex ? hexDistance(activeLegionHex, selectedHex) : '?'} 格）。`}
                      </span>
                    )}

                    {selectedHex.ownerId === 'player' && selectedHex.districtId && (
                      <button
                        type="button"
                        className="btn btn-sm btn-steel"
                        onClick={() => onJumpToDistrict(selectedHex.districtId!)}
                      >
                        <Building2 size={13} />
                        <span>前往建设此领地区块</span>
                      </button>
                    )}

                    {selectedHex.ownerId === 'player' &&
                      !selectedHex.districtId &&
                      selectedNodeDef?.canExpandDistrict && (
                        <div style={{ display: 'flex', flexDirection: 'column', gap: 5 }}>
                          <input
                            className="field-input"
                            type="text"
                            maxLength={18}
                            value={customDistrictName}
                            onChange={(e) => setCustomDistrictName(e.target.value)}
                            placeholder={`区块名（默认：${selectedHex.name}）`}
                            aria-label="新开辟领地区块名称"
                          />
                          <button
                            type="button"
                            className="btn btn-sm btn-moss"
                            disabled={!canExpandSelected}
                            onClick={handleExpandDistrict}
                          >
                            <PlusSquare size={13} />
                            <span>
                              开辟为新领地区块 ({state.districts.length}/{maxDistricts})
                            </span>
                          </button>
                          {state.districts.length >= maxDistricts && (
                            <span style={{ fontSize: 11, color: 'var(--amber)' }}>
                              已达当前爵位区块上限，晋升下一阶段可解锁更多区块。
                            </span>
                          )}
                        </div>
                      )}
                  </div>
                )}
              </div>
            </>
          ) : (
            <div className="empty-state" style={{ margin: 12 }}>
              <MapIcon size={18} style={{ marginBottom: 4 }} />
              <p>点击任意六边形地块查看资源特性、守军与战略指令。</p>
            </div>
          )}
        </aside>
      </div>

      <section className="world-moves-bar" aria-label="本月世界势力动态">
        <span className="world-moves-head">
          <ScrollText size={12} />
          <span>本月世界势力动态</span>
        </span>
        {state.lastWorldMoves.length === 0 ? (
          <span className="world-move-line">
            第四纪元 1952 初春局势暂稳，列强正整军备战；进入下月后将实时呈报诸国扩张与征伐动向。
          </span>
        ) : (
          state.lastWorldMoves.map((note, idx) => (
            <span key={`${idx}-${note}`} className="world-move-line">
              <span>•</span>
              <span>{note}</span>
            </span>
          ))
        )}
      </section>
    </div>
  );
}
