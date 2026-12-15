// ============================================================================
// 《黑铁领主：魔法世界》v2.0 外部 AI 史官服务
// Electron 走主进程 window.ironLordAPI.completeAi；浏览器安全直连 fetch
// 支持月度账本、多资源收支、疆域军团、爵位阶段与地图势力动态
// 任何失败、超时或格式异常均无缝降级为离线确定性编年史
// ============================================================================

import type { AiChroniclerConfig, BuildingType, GameState, ResourceKey, TurnLedger } from '../types/game';
import {
  MONTH_LABELS,
  NODE_LORE,
  RACE_LORE,
  RELATION_LABELS,
  RESOURCE_LORE,
  SEASON_LABELS,
  STAGE_LORE,
} from '../content/worldLore';

const STORAGE_KEY = 'black_iron_lord_ai_config';
const REQUEST_TIMEOUT_MS = 30000;
const TEST_TIMEOUT_MS = 18000;

export const DEFAULT_AI_CONFIG: AiChroniclerConfig = {
  enabled: false,
  baseUrl: 'https://api.deepseek.com/v1',
  apiKey: '',
  model: 'deepseek-chat',
  styleNote: '严肃厚重的黑铁时代奇幻史官笔法，凝练克制，180~260字',
};

const BUILDING_LABELS: Record<BuildingType, string> = {
  farm: '农场',
  lumber_camp: '伐木场',
  quarry: '采石场',
  iron_mine: '铁矿场',
  forge: '锻造厂',
  workshop: '工坊',
  alchemy_lab: '炼金室',
  housing: '民居',
  tavern: '酒馆',
  market: '市场',
  barracks: '兵营',
  archery_range: '靶场与马厩',
  city_wall: '城墙',
  arcane_spire: '法师塔/种族秘殿',
  manor_hall: '领主府邸',
  council_hall: '议事厅',
  royal_palace: '王宫',
  imperial_senate: '帝国枢密院',
};

const RESOURCE_KEYS: ResourceKey[] = [
  'gold',
  'food',
  'wood',
  'stone',
  'metal',
  'gems',
  'magicMaterials',
  'herbs',
  'tools',
  'weapons',
  'relics',
];

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null;
}

function normalizeConfig(raw: unknown): AiChroniclerConfig {
  const base: AiChroniclerConfig = { ...DEFAULT_AI_CONFIG };
  if (!isRecord(raw)) return base;
  return {
    enabled: typeof raw.enabled === 'boolean' ? raw.enabled : base.enabled,
    baseUrl: typeof raw.baseUrl === 'string' ? raw.baseUrl : base.baseUrl,
    apiKey: typeof raw.apiKey === 'string' ? raw.apiKey : base.apiKey,
    model: typeof raw.model === 'string' ? raw.model : base.model,
    styleNote: typeof raw.styleNote === 'string' ? raw.styleNote : base.styleNote,
  };
}

export function loadAiConfig(): AiChroniclerConfig {
  try {
    if (typeof localStorage === 'undefined') return { ...DEFAULT_AI_CONFIG };
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return { ...DEFAULT_AI_CONFIG };
    const parsed: unknown = JSON.parse(raw);
    return normalizeConfig(parsed);
  } catch {
    return { ...DEFAULT_AI_CONFIG };
  }
}

export function saveAiConfig(cfg: AiChroniclerConfig): void {
  try {
    if (typeof localStorage === 'undefined') return;
    localStorage.setItem(STORAGE_KEY, JSON.stringify(cfg));
  } catch {
    // 浏览器禁用存储或配额不足时静默失败，不影响离线编年史
  }
}

function truncateText(text: string, maxLength: number): string {
  const cleaned = text.replace(/\s+/g, ' ').trim();
  if (cleaned.length <= maxLength) return cleaned;
  return `${cleaned.slice(0, maxLength)}…`;
}

function describeError(err: unknown, timeoutText: string): string {
  const raw = err instanceof Error ? err.message : String(err);
  const lower = raw.toLowerCase();
  if (lower.includes('abort') || lower.includes('timeout') || raw.includes('超时')) {
    return timeoutText;
  }
  const trimmed = raw.trim();
  return trimmed ? truncateText(trimmed, 140) : '未知错误';
}

function withTimeout<T>(promise: Promise<T>, timeoutMs: number, timeoutText: string): Promise<T> {
  return new Promise<T>((resolve, reject) => {
    const timer: ReturnType<typeof setTimeout> = setTimeout(() => {
      reject(new Error(timeoutText));
    }, timeoutMs);
    promise.then(
      (value) => {
        clearTimeout(timer);
        resolve(value);
      },
      (err: unknown) => {
        clearTimeout(timer);
        reject(err instanceof Error ? err : new Error(String(err)));
      },
    );
  });
}

interface RawAiResult {
  ok: boolean;
  text?: string;
  error?: string;
}

function buildEndpoint(baseUrl: string): string {
  const trimmed = baseUrl.trim().replace(/\/+$/, '');
  if (!trimmed) return '';
  return trimmed.endsWith('/chat/completions') ? trimmed : `${trimmed}/chat/completions`;
}

function extractChatText(data: unknown): string | null {
  if (!isRecord(data)) return null;
  const choices = data.choices;
  if (!Array.isArray(choices) || choices.length === 0) return null;
  const first: unknown = choices[0];
  if (!isRecord(first)) return null;
  const message = first.message;
  if (!isRecord(message)) return null;
  const content = message.content;
  if (typeof content !== 'string') return null;
  const trimmed = content.trim();
  return trimmed.length > 0 ? trimmed : null;
}

interface BrowserCallParams {
  baseUrl: string;
  apiKey: string;
  model: string;
  systemPrompt: string;
  userPrompt: string;
  temperature: number;
  maxTokens: number;
  timeoutMs: number;
}

async function callViaBrowserFetch(params: BrowserCallParams): Promise<RawAiResult> {
  const endpoint = buildEndpoint(params.baseUrl);
  if (!/^https?:\/\//i.test(endpoint)) {
    return { ok: false, error: 'API Base URL 必须以 http:// 或 https:// 开头' };
  }
  const controller = new AbortController();
  const timer: ReturnType<typeof setTimeout> = setTimeout(() => controller.abort(), params.timeoutMs);
  try {
    const headers: Record<string, string> = { 'Content-Type': 'application/json' };
    if (params.apiKey) headers.Authorization = `Bearer ${params.apiKey}`;
    const response = await fetch(endpoint, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        model: params.model,
        messages: [
          { role: 'system', content: params.systemPrompt },
          { role: 'user', content: params.userPrompt },
        ],
        temperature: params.temperature,
        max_tokens: params.maxTokens,
      }),
      signal: controller.signal,
    });
    if (!response.ok) {
      const bodyText = await response.text().catch(() => '');
      const suffix = bodyText.trim() ? `：${truncateText(bodyText, 120)}` : '';
      return { ok: false, error: `HTTP ${response.status}${suffix}` };
    }
    const data: unknown = await response.json();
    const text = extractChatText(data);
    if (!text) return { ok: false, error: '接口返回内容为空' };
    return { ok: true, text };
  } catch (err) {
    return { ok: false, error: describeError(err, 'AI 请求超时') };
  } finally {
    clearTimeout(timer);
  }
}

async function completeAiRaw(
  config: AiChroniclerConfig,
  systemPrompt: string,
  userPrompt: string,
  options: { temperature?: number; maxTokens?: number; timeoutMs?: number } = {},
): Promise<RawAiResult> {
  const baseUrl = config.baseUrl.trim();
  const model = config.model.trim();
  if (!baseUrl || !model) {
    return { ok: false, error: 'AI 配置缺少 API Base URL 或模型名称' };
  }
  const temperature = options.temperature ?? 0.65;
  const maxTokens = options.maxTokens ?? 560;
  const timeoutMs = options.timeoutMs ?? REQUEST_TIMEOUT_MS;

  if (typeof window !== 'undefined' && window.ironLordAPI && typeof window.ironLordAPI.completeAi === 'function') {
    try {
      const payload = {
        baseUrl,
        apiKey: config.apiKey.trim(),
        model,
        systemPrompt,
        userPrompt,
        temperature,
        maxTokens,
      };
      const call = Promise.resolve(window.ironLordAPI.completeAi(payload));
      const result = await withTimeout(call, timeoutMs, 'AI 请求超时');
      if (result.ok && typeof result.text === 'string' && result.text.trim()) {
        return { ok: true, text: result.text.trim() };
      }
      const reason = typeof result.error === 'string' && result.error.trim() ? result.error.trim() : '';
      return { ok: false, error: reason || 'AI 接口未返回有效文本' };
    } catch (err) {
      return { ok: false, error: describeError(err, 'AI 请求超时') };
    }
  }

  return callViaBrowserFetch({
    baseUrl,
    apiKey: config.apiKey.trim(),
    model,
    systemPrompt,
    userPrompt,
    temperature,
    maxTokens,
    timeoutMs,
  });
}

function stripOuterQuotes(text: string): string {
  return text.replace(/^[“"']+|[”"']+$/g, '').trim();
}

function cleanupWrappedText(text: string): string {
  const trimmed = text.trim();
  const fence = trimmed.match(/^```(?:json|JSON)?\s*([\s\S]*?)\s*```$/);
  return fence ? fence[1].trim() : trimmed;
}

function parseAiChronicle(
  text: string,
  fallback: { headline: string; body: string },
): { headline: string; body: string } | null {
  const cleaned = cleanupWrappedText(text);
  if (!cleaned) return null;

  const jsonStart = cleaned.indexOf('{');
  const jsonEnd = cleaned.lastIndexOf('}');
  if (jsonStart >= 0 && jsonEnd > jsonStart) {
    const candidate = cleaned.slice(jsonStart, jsonEnd + 1);
    try {
      const parsed: unknown = JSON.parse(candidate);
      if (isRecord(parsed)) {
        const headline = typeof parsed.headline === 'string' ? stripOuterQuotes(parsed.headline) : '';
        const body = typeof parsed.body === 'string' ? stripOuterQuotes(parsed.body) : '';
        if (headline && body) return { headline, body };
        if (body) return { headline: headline || fallback.headline, body };
      }
    } catch {
      // JSON 解析失败则继续尝试“标题：/正文：”结构
    }
  }

  const lines = cleaned.split(/\r?\n/);
  let headline = '';
  let inBody = false;
  const bodyLines: string[] = [];
  for (const line of lines) {
    const trimmedLine = line.trim();
    if (!inBody) {
      const headlineMatch = trimmedLine.match(/^(?:标题|headline)\s*[:：]\s*(.+)$/i);
      if (headlineMatch) {
        headline = stripOuterQuotes(headlineMatch[1]);
        continue;
      }
      const bodyMatch = trimmedLine.match(/^(?:正文|body)\s*[:：]\s*(.*)$/i);
      if (bodyMatch) {
        inBody = true;
        const firstLine = bodyMatch[1].trim();
        if (firstLine) bodyLines.push(firstLine);
        continue;
      }
    } else if (trimmedLine) {
      bodyLines.push(trimmedLine);
    }
  }

  const body = stripOuterQuotes(bodyLines.join('\n'));
  if (!body) return null;
  const finalHeadline = headline || fallback.headline;
  if (!finalHeadline) return null;
  return { headline: finalHeadline, body };
}

function monthLabelOf(month: number): string {
  return MONTH_LABELS[month] ?? `${month}月`;
}

function buildStateAnchor(state: GameState, ledger: TurnLedger) {
  const districts = state.districts.map((district) => ({
    name: district.name,
    kind: district.kind,
    governorAssigned: district.governorId !== null,
    buildings: district.buildings.map((slot) => ({
      name: BUILDING_LABELS[slot.type],
      level: slot.level,
      activeLevel: slot.activeLevel,
      monthsLeft: slot.monthsLeft,
    })),
  }));

  const playerLegions = state.legions
    .filter((legion) => legion.ownerId === 'player')
    .map((legion) => ({
      name: legion.name,
      hexId: legion.hexId,
      isImperial: legion.isImperial,
      commanderId: legion.commanderId,
      size: legion.size,
      attack: legion.attack,
      defense: legion.defense,
      mobility: legion.mobility,
      movesLeft: legion.movesLeft,
      morale: legion.morale,
      upkeepGold: legion.upkeepGold,
      upkeepFood: legion.upkeepFood,
      upkeepMagic: legion.upkeepMagic,
      units: legion.units,
    }));

  const factions = state.factions
    .filter((faction) => faction.alive)
    .map((faction) => ({
      name: faction.name,
      shortName: faction.shortName,
      race: faction.race,
      tier: faction.tier,
      leaderName: faction.leaderName,
      relation: RELATION_LABELS[faction.relation],
      opinion: faction.opinion,
      atWarWithPlayer: faction.atWarWithPlayer,
      hasTradePact: faction.hasTradePact,
      hasAlliance: faction.hasAlliance,
      isVassalOfPlayer: faction.isVassalOfPlayer,
      vassalLoyalty: faction.vassalLoyalty,
      tributeGold: faction.tributeGold,
      powerRating: faction.powerRating,
      lastMoveNote: faction.lastMoveNote,
    }));

  const resources = RESOURCE_KEYS.map((key) => ({
    key,
    name: RESOURCE_LORE[key].name,
    value: state.resources[key],
  }));

  const ownedHexes = state.hexes.filter((hex) => hex.ownerId === 'player').length;
  const controlledNodes = state.hexes
    .filter((hex) => hex.ownerId === 'player' && hex.nodeType !== 'none')
    .map((hex) => `${hex.name}（${NODE_LORE[hex.nodeType].name}）`);

  return {
    calendar: {
      year: ledger.year,
      month: ledger.month,
      monthLabel: monthLabelOf(ledger.month),
      season: SEASON_LABELS[ledger.season],
      turn: ledger.turn,
    },
    realm: {
      manor: state.manorName,
      lord: state.lordName,
      race: RACE_LORE[state.race].name,
      stage: state.stage,
      stageTitle: STAGE_LORE[state.stage].title,
      reputation: state.reputation,
    },
    empire: {
      established: state.empire.established,
      establishedYear: state.empire.establishedYear,
      establishedMonth: state.empire.establishedMonth,
      empireName: state.empire.empireName,
      hasPrivyCouncil: state.empire.hasPrivyCouncil,
      imperialLegionCapBonus: state.empire.imperialLegionCapBonus,
      activeDecree: state.empire.activeDecree,
      hegemonyScore: state.empire.hegemonyScore,
      governors: state.empire.governors.map((governor) => ({
        districtId: governor.districtId,
        characterId: governor.characterId,
        policy: governor.policy,
        autonomy: governor.autonomy,
      })),
    },
    resources,
    population: {
      civilians: state.population.civilians,
      military: state.population.military,
      capacity: state.population.capacity,
      lastGrowth: state.population.lastGrowth,
      order: state.population.order,
      consecutiveShortageMonths: state.population.consecutiveShortageMonths,
      consecutiveDeficitMonths: state.population.consecutiveDeficitMonths,
    },
    territory: {
      ownedHexes,
      districtCount: state.districts.length,
      controlledNodes,
      districts,
    },
    legions: playerLegions,
    factions,
    ledger: {
      income: ledger.income,
      consumption: ledger.consumption,
      net: ledger.net,
      populationStart: ledger.populationStart,
      populationGrowth: ledger.populationGrowth,
      populationEnd: ledger.populationEnd,
      populationCap: ledger.populationCap,
      foodShortage: ledger.foodShortage,
      orderDelta: ledger.orderDelta,
      actionsTaken: ledger.actionsTaken,
      worldChanges: ledger.worldChanges,
      eventSummaries: ledger.eventSummaries,
      alerts: ledger.alerts,
    },
  };
}

export async function polishSeasonChronicle(
  state: GameState,
  ledger: TurnLedger,
  fallback: { headline: string; body: string },
  config: AiChroniclerConfig,
): Promise<{ headline: string; body: string; source: 'deterministic' | 'ai'; error?: string }> {
  if (!config.enabled || !config.baseUrl.trim() || !config.model.trim()) {
    return { ...fallback, source: 'deterministic' };
  }

  const styleNote = config.styleNote.trim() || DEFAULT_AI_CONFIG.styleNote;
  const stageTitle = STAGE_LORE[state.stage].title;
  const systemPrompt = [
    '你是《黑铁领主：魔法世界》第四纪元黑铁时代的皇家史官。',
    `写作风格：${styleNote}。`,
    '必须严格遵守以下铁律：',
    '1. 只能使用用户提供的【事实锚点】中的数字、人名、地名、爵位与事件，绝不编造或篡改任何数字；',
    '2. 用 2~4 句凝练考究的中文散文，总字数控制在 180~260 字，忠实反映当月气候、多资源收支盈亏、人口粮情与治安、疆域建筑与军团、当前爵位阶段（或帝国状态）以及地图上其他势力的动态；',
    '3. 保持严肃厚重的史诗基调，严禁色情或低俗描写；',
    '4. 只输出以下两种格式之一：纯 JSON {"headline":"标题","body":"正文"}，或清晰的两行结构“标题：...\\n正文：...”；不要输出任何额外解释。',
  ].join('\n');

  const anchor = buildStateAnchor(state, ledger);
  const eventLine = ledger.eventSummaries.length > 0 ? ledger.eventSummaries.join('；') : '无';
  const worldLine = ledger.worldChanges.length > 0 ? ledger.worldChanges.join('；') : '无';
  const userPrompt = [
    `【事实锚点】\n${JSON.stringify(anchor, null, 2)}`,
    `【本月事件摘要】${eventLine}`,
    `【列国势力动态】${worldLine}`,
    `【离线草稿（仅供改写参考，数字不可改）】\n标题：${fallback.headline}\n正文：${fallback.body}`,
    `请基于以上事实锚点，以皇家史官口吻改写本月编年史（当前爵位阶段：${stageTitle}，${monthLabelOf(ledger.month)}·${SEASON_LABELS[ledger.season]}季），输出 JSON 或“标题：...\\n正文：...”格式，180~260 字。`,
  ].join('\n\n');

  const result = await completeAiRaw(config, systemPrompt, userPrompt, {
    temperature: 0.7,
    maxTokens: 560,
    timeoutMs: REQUEST_TIMEOUT_MS,
  });

  if (!result.ok || !result.text) {
    const reason = truncateText(result.error || '未知错误', 100);
    return {
      headline: fallback.headline,
      body: fallback.body,
      source: 'deterministic',
      error: `AI 编年史调用失败（${reason}），已回退离线史官文本`,
    };
  }

  const parsed = parseAiChronicle(result.text, fallback);
  if (!parsed) {
    return {
      headline: fallback.headline,
      body: fallback.body,
      source: 'deterministic',
      error: 'AI 返回内容格式无法解析，已回退离线史官文本',
    };
  }

  return { headline: parsed.headline, body: parsed.body, source: 'ai' };
}

export async function testAiConnection(config: AiChroniclerConfig): Promise<{ ok: boolean; message: string }> {
  const baseUrl = config.baseUrl.trim();
  const model = config.model.trim();
  if (!baseUrl || !model) {
    return { ok: false, message: '请先填写 API Base URL 与模型名称' };
  }
  if (!/^https?:\/\//i.test(baseUrl)) {
    return { ok: false, message: 'API Base URL 必须以 http:// 或 https:// 开头' };
  }

  const startedAt = Date.now();
  const result = await completeAiRaw(
    config,
    '你是连通性测试助手，只回复指定短语，不输出任何其他内容。',
    '请只回复：连通正常',
    { temperature: 0, maxTokens: 24, timeoutMs: TEST_TIMEOUT_MS },
  );
  const latency = Math.max(0, Date.now() - startedAt);

  if (result.ok && result.text && result.text.trim()) {
    return {
      ok: true,
      message: `连接成功（${latency} ms，模型 ${model}）：${truncateText(result.text, 40)}`,
    };
  }
  const reason = truncateText(result.error || '未收到响应', 120);
  return { ok: false, message: `连接失败（${latency} ms）：${reason}` };
}
