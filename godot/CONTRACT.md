# 《黑铁领主》Godot 4.7.2-stable 标准版（GDScript）跨模块接口契约（Single Source of Truth）

所有并行 Worker（引擎 / 内容 / UI 与服务）必须严格遵守本文档的 `class_name`、方法签名与 Dictionary 键名。
本契约中 `GameState` 的当前版本为 `version: 6`。只读取当前版本的存档，其他版本不迁移，存档列表标为「版本过旧，无法读取」并保留原文件。

---

## 1. 通用编码纪律（Godot 4.7.2-stable GDScript）

1. **禁止使用任何第三方插件**，全部使用 Godot 4.7.2 标准版内置类。
2. **禁止在 `scripts/engine/` 和 `scripts/content/` 中依赖 SceneTree、Node、Input、Time、OS 或 `randf()`/`randi()`**：
   - 所有随机性必须走状态内的线性同余 `rngState`（确定性同 seed 可复现）。
   - 所有引擎与内容类均继承 `RefCounted`，使用 `static func` 提供纯函数/常量接口。
3. **JSON 键名严格保持 camelCase**（与 0.2.x 存档格式一致）：
   - 资源键：`gold`, `food`, `wood`, `stone`, `ironOre`, `metal`, `manaCrystal`, `magicMaterials`, `herbs`, `tools`, `weapons`, `relics`, `coal`, `horses`, `steel`, `parts`, `mithril`, `cores`（一产原料 `ironOre` / `manaCrystal` 须经冶炼厂、魔能精炼坊加工为 `metal` / `magicMaterials`）
   - `GameState` 顶层键：`version` (int = 6), `seed`, `rngState`, `worldSize` (`"small"` | `"medium"` | `"large"` | `"huge"`), `turn`, `year`, `month`, `season`, `race`, `manorName`, `lordName`, `stage`, `influence`（影响力整数，`0 ~ 50 + 25×爵位序号`，建立哨站等消耗）, `empire`, `resources`, `commerce`（见地区市场接口）, `market`（10 项可交易物资动态行情指数 `40~200`）, `autoTrades`（每月固定自动买卖委托 `{ "<res>": { "mode": "buy"|"sell", "amount": int } }`）, `stocks`（5 只行业股票行情与持仓，每只含 `history` 近 24 个月月末收盘价整数数组、由旧到新）, `exchange`（交易所全局状态：`sentiment` 市场情绪 −100~100、`crashCooldown`、`creditBanUntil` 破产后禁止创办公司至该回合、`marginDebt` 融资负债、`orders` 各股月末条件委托 `{ "<stockId>": { "takeProfit", "stopLoss", "dca" } }`、`monthTrades` / `lastMonthTrades` 本月与上月手动净成交股数）, `companies`（玩家公司数组，每行业至多一家，元素含 `id`=`co-<sector>`、`sector`、`name`、`foundedTurn`、`listed`、`publicPct`（0~49）、`capital`（净资产：实缴出资与增资之和减累计亏损，≤0 即破产）、`fundedLevels`（已注资并入公司的本行业建筑等级）、`price`（公司估值，金；出售或回购 p% 股份按 `price × p / 100` 计价）、`prevPrice`、`changePct`、`history`、`profit`（上月税前利润，可为负）、`payoutPct`（分红比例 0/50/100）、`quarterProfit`（本季累计税后利润）、可选 `reportedProfit`（上季月均税后利润，首份季报后出现）、`foreignHolders`（外国势力持股 `{ "<factionId>": pct }`，合计不超过 `publicPct`））, `taxPolicy`（`level` + `warTax`）, `reputation`, `heir`, `population`, `hexes`（我方地块可含 `control` 控制力 `0~100`，缺失视为 `100`；可含 `hasRoad` 官道标记，缺失视为 `false`；无主地块可含 `outpost` = `{ "ownerId", "monthsLeft" }` 筹建中的哨站，缺失或 `null` 视为无；战时可含 `occupierId` 占领方 id，归属待和谈兑现、被占地块停止产出，缺失视为未被占领；我方非区块地块可含 `unrest` 民怨 `0~100`，缺失视为 `0`）, `districts`, `fleets`, `shipOrders`, `navySerial`, `admirals`, `seaRoutes`（见[港口、舰队与运输](#港口舰队与运输)）, `legions`（可含 `domesticMovesLeft` / `roadMovesLeft` 境内/官道内线机动，缺失视为 `0`）, `factions`（含 `discovered`, `contacted`, `hasScoutTransit`, `nonAggressionMonths`；NPC 扩张另写入 `influence` 与 `expandTargetHexId`，缺失分别视为 `10` / `null`；晋升后写入 `tierSince`（回合），停战期内含 `truces` = `{ "<对方 id>": 到期回合 }`，均可缺失；决策写入 `plan` = `{goal: expand|conquer|defend|develop, target, since, threat?}`、`pacts` = `{ "<盟友 id>": 到期回合 }`、`development`（国力等级）、`offerTurn`，均可缺失；叛乱生成的势力 id 为 `rebel-<回合>-<序号>`，另含 `isRebel`、`rebelOf`，独立成功后 `isRebel` 置 `false`；`atWarWithPlayer` 由 `wars` 派生同步；附庸另有 `vassalContract` 契约对象）, `wars`（战争与外交博弈数组，元素含 `id`, `attackerId`, `defenderId`（`"player"` 或势力 id）, `goal` = `{ "kind": "conquest" | "vassalize" | "independence" | "reparations", "hexIds": Array }`, `phase` (`"play"` 外交博弈 | `"war"` 交战), `monthsLeft`（博弈剩余月数）, `months`（已战月数）, `battleScore`（会战累积，进攻方视角 ±30）, `score`（进攻方视角战争分数 −100~100）, `startTurn`）, `claims`（玩家筹备中的宣称，元素含 `id`, `factionId`, `kind` (`"conquest"` | `"vassalize"`), `hexIds`, `monthsLeft`；`0` 即就绪）, `roster`, `tavernCandidates`, `scouts`（酒馆招募的斥候队数组）, `pendingEnvoys`（在途特使队列，下月回奏）, `magicPurchasedThisMonth`（本月已在物资商栈购入的魔材数，月结清零）, `pendingEvent`, `turnActions`, `lastWorldMoves`, `seenEventIds`, `chronicles`, `previewLedger`, `ending`, `battleReports`, `raidWarnings`
4. **不可变性**：`TurnEngine.dispatch_action(state, action)` 在校验失败（`ok == false`）时不得修改调用方传入的 `state`；成功时应先 `state.duplicate(true)` 再变更并返回新状态。
5. **浮点数与整数**：JSON 反序列化后 Godot 会将数字解析为 `float`，比较/索引前注意 `int(...)` 转换；避免 GDScript 隐式整数除法警告（需要小数除法时用 `float(a) / float(b)`）。
6. **契约变更须先确认**：修改本文档中的 `class_name`、方法签名或 JSON 键名前，须先与协作者确认，并将契约变更与对应实现放在同一 PR；各模块只改自己负责的目录。

---

## 2. 内容模块接口（`godot/scripts/content/`）

### 2.1 `res://scripts/content/world_lore.gd` -> `class_name WorldLore extends RefCounted`
静态方法或常量：
- `const RACE_LORE: Dictionary` — 键 `'human' | 'elf' | 'giant' | 'undead'`，每项含：`id`, `name`, `subtitle`, `summary`, `strengths` (Array), `weaknesses` (Array), `defaultManor`, `defaultLord`, `defaultHeir`, `specialUnitName`, `specialUnitDesc`
- `const RESOURCE_LORE: Dictionary` — 18 项资源，每项含：`name`, `short`, `desc`
- `const SEASON_LABELS: Dictionary` — `'spring' | 'summer' | 'autumn' | 'winter'` -> 中文季节名
- `const MONTH_LABELS: Dictionary` — `1..12` (int 键) -> 中文月份名（如 `1: "一月·严冬"` 等）
- `const STAGE_LORE: Dictionary` — 5 阶段，每项含：`title`, `badge`, `desc`, `unlocks` (Array)
- `const BUILDING_CATEGORY_LABELS: Dictionary` — 5 分类中文名
- `const CONTINENT_LABELS: Dictionary` — 5 大陆区域中文名
- `const TERRAIN_LABELS: Dictionary` — 8 地形中文名
- `const NODE_LORE: Dictionary` — 15 类资源点，每项含：`name`, `flavor`
- `const UNIT_LORE: Dictionary` — 22 兵种，每项含：`name`（通用名）、`role`, `desc`；`static func unit_name(unit_type: String, race: String = "") -> String` 按种族取显示名，Mod 改过的文案优先
- `const RACE_AIR_UNIT_LORE: Dictionary` — 四族专属空军的 `role` 与 `trait` 说明（名称与数值见 `GameConstants.RACE_UNIT_VARIANTS`）
- `const RELATION_LABELS: Dictionary` — 6 外交关系中文名
- `const FACTION_LORE: Dictionary` — 8 大初始势力暗史密注（键为势力 ID）
- `const BUILDING_LORE: Dictionary` — 23 种建筑风味注脚（键与 `GameConstants.BUILDING_DEFS` 一致）
- `const DECREE_LORE: Dictionary` — 5 项帝国法令历史渊源注脚（键与 `GameConstants.IMPERIAL_DECREES` 一致）

### 2.2 `res://scripts/content/events_data.gd` -> `class_name EventsData extends RefCounted`
- `static func get_tavern_character_pool() -> Array` — 返回 15 位 `CharacterProfile` 字典副本（键：`id`, `name`, `title`, `race`, `role`, `command`, `stewardship`, `diplomacy`, `upkeepGold`, `hireCostGold`, `injuredMonthsLeft`, `bio`, `trait`）
- `static func get_event_library() -> Array` — 返回全部 30 个事件定义字典
- `static func get_hidden_event_library() -> Array` — 返回全部隐藏剧情链事件定义字典
- `static func get_easter_egg_event_library() -> Array` — 返回开发组彩蛋事件定义字典
- `static func pick_month_event(state: Dictionary, roll_fn: Callable) -> Variant` — 确定性月度事件抽取（`turn <= 1` 固定返回 `null`；从第 2 月起约 45% 概率触发；按「起名暗号彩蛋 → 主线隐藏剧情链 → 低概率自然邂逅彩蛋 → 常规 30 事件池」四层确定性优先抽取；返回 `GameEvent` Dictionary 或 `null`）
- 注：`TurnEngine._resolve` 支持 `outcome.storyFlag`（以 `"flag:..."` 写入 `seenEventIds`）与可选 `outcome.removeCharacterId`（清理在册人物及军团/总督任职）

### 2.3 `res://scripts/content/chronicle_templates.gd` -> `class_name ChronicleTemplates extends RefCounted`
- `static func build_deterministic_chronicle(state: Dictionary, ledger: Dictionary) -> Dictionary` — 返回 `{ "headline": String, "body": String }`
- `static func build_ending_epilogue(state: Dictionary, ending_type: String) -> Dictionary` — 返回 `{ "title": String, "epilogue": String }`

### 2.4 `res://scripts/content/battle_report_lore.gd` -> `class_name BattleReportLore extends RefCounted`
- 情报官军情与单场战报的确定性文案函数：`summary_line`, `outcome_badge`, `outcome_title`, `attacker_loss_line`, `defender_loss_lines`, `ownership_line`, `unit_loss_text`, `morale_text`, `modifier_lines`, `engagement_power_line`, `engagement_heading` — 只格式化 `battleReports` 快照中的事实，不虚构败因。

### 2.5 `res://scripts/content/character_interactions.gd` -> `class_name CharacterInteractions extends RefCounted`
- 招募人物纯文字互动配置与确定性对白生成：`get_affinity`, `get_bond_info`, `is_easter_egg`, `get_officer_assignment`, `get_fox_compendium_progress`, `get_yusang_status`, `build_greeting`, `build_talk_reply`, `get_gift_options`, `get_mission_options`。

---

## 3. 引擎模块接口（`godot/scripts/engine/`）

### 3.1 `res://scripts/engine/constants.gd` -> `class_name GameConstants extends RefCounted`
- `const RESOURCE_KEYS: Array` — 18 资源键顺序数组
- `const INDUSTRY_WORKERS_PER_LEVEL: int = 10`、`const INDUSTRY_TOOL_UPKEEP: int = 1` — 工业类加工建筑（含 `consumes`）每级占用领民数与每月工具维护（工坊自身免工具维护；市场等商业建筑不受此限）
- `const UNIT_TYPES: Array` — 22 兵种键顺序数组。分组见 `FOOT_UNITS`（步兵）、`LINE_UNITS`（步兵线）、`HORSE_UNITS`（骑兵）、`GUN_UNITS`（火炮）、`SCREEN_UNITS`（掩护兵）和 `AIR_UNIT_TYPES`
- `RACE_LACKING_UNITS` / `RACE_LACKING_BUILDINGS` 列出各族不能招募的兵种与用不上的建筑，用 `race_lacks_unit(race, unit)` / `race_lacks_building(race, kind)` 查询；`REEQUIP_PATHS` 为换装路线
- `const AIR_UNIT_TYPES: Array`、`const AIR_SUPERIORITY_BONUS: float`、`const AIRSHIP_SIEGE_BREAK_MAX: float`
- `const STAGE_ORDER: Array` — `["manor_lord", "regional_lord", "duke", "king", "emperor"]`
- `const WORLD_SIZE_ORDER: Array`、`const WORLD_SIZE_DEFS: Dictionary`（`small` / `medium` / `large` / `huge` 四档规模与势力数）、`const EXTRA_SEATS: Array`（超大世界额外 2 势力）
- `const SEASON_EFFECTS: Dictionary` — 含 `name`, `foodMult`, `buildSpeedBonus`, `tradeMult`, `mobilityPenalty`, `supplyCostMult`, `summary`
- `const RESOURCE_MARKET_PRICES: Dictionary`、`const TRADABLE_RESOURCES: Array`、`const MARKET_MIN_INDEX: int = 40`、`const MARKET_MAX_INDEX: int = 200`、`const MARKET_IMPACT_PER_10: Dictionary`、`const MARKET_ACCESS_TIERS: Dictionary`（物资 → 开放门槛：`0` 须有市场，`1~3` 须黑铁交易所对应等级）、`const MAGIC_BUY_BUILDINGS: Array`（购入魔材的持证建筑）、`const MAGIC_BUY_QUOTA_PER_LEVEL: int = 5`
- 疆域治理常量：`INFLUENCE_START`、`INFLUENCE_STAGE_INCOME`、`INFLUENCE_BUILDING_INCOME`、`INFLUENCE_CAP_BASE`、`INFLUENCE_CAP_PER_STAGE`、`OUTPOST_*`（基础/每格金币、基础影响力、每若干格加价、工期、同时筹建上限）、`EMPIRE_CAPACITY`、`CAPACITY_BUILDING_BONUS`、`CAPACITY_PER_GOVERNOR`、`GOVERNOR_CAPS`、`ADMIN_GOLD_PER_OVER_HEX`、`CONTROL_*`（距行政中心基准表、各来源初始值、驻军/长官加成、超额惩罚上限、月升降速度、开辟区块门槛 `50`、低控制力线 `30`）、`NPC_CAPACITY_BY_TIER`、`NPC_INFLUENCE_INCOME`、`NPC_INFLUENCE_CAP`
- `const RACE_MODIFIERS: Dictionary`
- `const RACE_TERRAIN_MODIFIERS: Dictionary` — 四大种族在各地形上的攻防适应倍率
- `const TERRAIN_UNIT_MODIFIERS: Dictionary` — 7 种陆地地形的兵种克制倍率
- `const TERRAIN_PURSUIT_MULT: Dictionary` — 各地形对骑兵追击伤亡加成的系数
- `const FORCED_MARCH_BONUS_MOVES: int = 2`、`const FORCED_MARCH_DEFAULT_ORG_COST: int = 35`、`const FORCED_MARCH_MIN_ORG: int = 20`、`const FORCED_MARCH_AMBUSH_PENALTY: float = 0.30`、`const FORCED_MARCH_DEFENSE_PENALTY: float = 0.20`、`const JOINT_ATTACK_MAX_LEGIONS: int = 3`、`const JOINT_FLANK_BONUS_PER_DIR: float = 0.10`、`const JOINT_FLANK_BONUS_MAX: float = 0.20`、`const UPKEEP_SUPPLY_DOMESTIC_MULT: float = 0.80`、`const UPKEEP_SUPPLY_FRONTIER_MULT: float = 1.00`、`const UPKEEP_SUPPLY_FOREIGN_MULT: float = 1.40`、`const ROAD_BUILD_COST: Dictionary`、`const ROAD_CONTROL_BONUS: int = 12`、`const DOMESTIC_MOVE_BONUS: int = 1`、`const ROAD_MOVE_BONUS: int = 2`
- `const BUILDING_DEFS: Dictionary` — 建筑完整定义（含 `stock_exchange` 黑铁交易所、`trade_port` 贸易港、`shipyard` 造船厂、`naval_academy` 海军学院、`griffin_aerie` 魔兽苑、`smelter` 冶炼厂、`mana_refinery` 魔能精炼坊）
- `const STOCK_ORDER: Array`、`const STOCK_MAX_SHARES: int = 200`、`const STOCK_HISTORY_MONTHS: int = 24`、`const STOCK_DEFS: Dictionary`（含 `cycleMonths` / `cycleOffset` / `cycleAmp` 行业景气周期参数）、`const COMPANY_SECTOR_ORDER: Array`、`const COMPANY_SECTORS: Dictionary`（行业 → 绑定建筑与同行业股票）、`const COMPANY_FOUND_COST: int = 150`、`const COMPANY_FOUND_COST_PER_LEVEL: int = 60`（创办出资 = 150 + 60 × 本行业建筑投产等级；增资每级同价）、`const COMPANY_PREMIUM_BASE: int = 10`、`const COMPANY_PREMIUM_PER_LEVEL: int = 7`、`const COMPANY_OVERHEAD_BASE: int = 10`、`const COMPANY_OVERHEAD_PER_LEVEL: int = 3`、`const COMPANY_RAMP_MONTHS: int = 4`、`const COMPANY_LOSS_VALUE_MONTHS: int = 6`、`const COMPANY_TAX_PCT: int = 20`（× 税率档 `taxMult`）、`const COMPANY_PAYOUT_OPTIONS: Array = [0, 50, 100]`、`const COMPANY_REPORT_SURPRISE_PCT: int = 15`、`const COMPANY_BANKRUPT_REPUTATION: int = 8`、`const COMPANY_BANKRUPT_ORDER: int = 5`、`const COMPANY_BANKRUPT_BAN_MONTHS: int = 12`、`const FOREIGN_STAKE_STEP: int = 5`、`const FOREIGN_STAKE_MAX: int = 20`、`const FOREIGN_MIN_OPINION: int = 10`、`const STOCK_SENTIMENT_PCT: float = 0.08`、`const STOCK_BULL_LINE: int = 30`、`const STOCK_BUBBLE_LINE: int = 50`、`const STOCK_CRASH_COOLDOWN: int = 12`、`const MARGIN_LTV_PCT: int = 50`、`const MARGIN_CALL_PCT: int = 70`、`const MARGIN_INTEREST_PCT_BY_LEVEL: Dictionary`、`const INSIDER_PUSH_MIN: float = 5.0`、`const INSIDER_BASE_RISK: float = 0.2`、`const INSIDER_REPUTATION: int = 6`、`const INSIDER_FINE_PCT: int = 30`、`static func default_exchange() -> Dictionary`、`const COMPANY_CAPS_BY_STAGE: Dictionary`（各爵位公司上限 1/1/2/2/3）、`const COMPANY_IPO_PCTS: Array = [25, 49]`、`const COMPANY_MAX_PUBLIC_PCT: int = 49`、`const COMPANY_TRADE_STEP_PCT: int = 5`、`const COMPANY_FEE_PCT: int = 5`、`const COMPANY_PE_RAMP_PER_MONTH: int = 3`、`const COMPANY_PE_MAX_MONTHS: int = 36`、`const COMPANY_IPO_MIN_MONTHS: int = 6`（经营满 6 个月方可 `IPO_COMPANY`）、- `const TAX_LEVEL_ORDER: Array`、`const TAX_LEVELS: Dictionary`、`const SCOUT_RECRUIT_GOLD: int`、`const SCOUT_UPKEEP_GOLD: int`、`const SCOUT_BASE_MOBILITY: int`、`const SCOUT_VISION_RADIUS: int`、`const SCOUT_CAPS_BY_STAGE: Dictionary`、`const ENVOY_CAPS_BY_STAGE: Dictionary`、`const RACE_DIPLOMACY_MATRIX: Dictionary`、`const ENVOY_RACE_META: Dictionary`、`static func get_preferred_gift(faction: Dictionary) -> Dictionary`
- `const UNIT_DEFS: Dictionary` — 22 兵种完整定义（含克制、成本、`requiredTech` 与 `requiredBuilding`）
- `const RACE_UNIT_VARIANTS: Dictionary` — 种族 → 兵种键 → 覆盖字段（`name`、攻防、维护、`recruitCost`、`counters`、`archeryScaled`）。通用兵种只覆盖 `name`（巨人的 `horse_gun` 另改花费），强弱差异写在 `RACE_MODIFIERS`；专属空军（`griffin_rider`）覆盖数值；`static func unit_def(unit_type: String, race: String = "") -> Dictionary` 返回按种族合并后的兵种定义（无变体时为 `UNIT_DEFS` 原条目，只读），征募、军团属性、交战克制与预览均经此取值
- `const NODE_YIELDS: Dictionary` — 资源点产出定义
- `const STAGE_DEFS: Dictionary` — 5 阶段定义（`maxLegions`, `maxDistricts`, `nextRequirements` 等）
- `const IMPERIAL_DECREES: Dictionary` — 5 项帝国法令
- `static func get_season_by_month(month: int) -> String`
- `static func empty_resources() -> Dictionary`
- `static func empty_units() -> Dictionary`
- `static func default_market() -> Dictionary`、`static func default_stocks() -> Dictionary`、`static func default_tax_policy() -> Dictionary`、`static func default_vassal_contract() -> Dictionary`、`static func sanitize_vassal_contract(raw: Variant) -> Dictionary`、`const VASSAL_GOLD_TRIBUTE_RATES: Dictionary`、`const VASSAL_TRIBUTE_RATES: Dictionary`、`const VASSAL_MILITARY_OBLIGATIONS: Dictionary`、`const VASSAL_AUTONOMY_LEVELS: Dictionary`、`const VASSAL_RESOURCE_FOCUS_KEYS: Array`、`const VASSAL_BASE_RESOURCE_POOL: Dictionary`、`const AUTO_TRADE_MAX_AMOUNT: int = 100`

### 3.2 `res://scripts/engine/hex_map.gd` -> `class_name HexMapEngine extends RefCounted`
- 新地图半径来自 `GameConstants.WORLD_SIZE_DEFS`，读档沿用存档地图。旧接口 `MAP_COLS = 30`、`MAP_ROWS = 34` 保留原值，不用于推算棋盘尺寸。
- `index_hexes(hexes: Array)` 按地块 ID 建索引。`build_nav_context(state: Dictionary)` 返回地块和势力索引、敌军所在格与当前视野，仅供同一状态下的查询复用，不序列化。
- `reveal(hexes, center, radius = 2, index = {})` 标记已探索地块，沿路线连续揭图时可传入本次状态的地块索引。
- `scout_routes(state, scout, index)` 返回本月可达格的消耗表 `costs` 和前驱表 `parent`。`scout_path(routes, target)` 返回不含起点的路线，独立查询 `find_scout_path` 仍可跨月。
- `static func hex_id(q: int, r: int) -> String`
- `static func hex_distance(a: Dictionary, b: Dictionary) -> int`
- `static func get_neighbor_ids(q: int, r: int) -> Array`
- `static func is_coastal_hex(hex: Dictionary, hexes_or_index) -> bool`、`static func has_sea_route(hexes: Array, from_hex_id: String, to_hex_id: String) -> bool`
- `static func is_domestic_hex(hex: Dictionary, owner_id: String = "player") -> bool`、`static func legion_total_moves_left(legion: Dictionary) -> int`、`static func consume_step_budget(m: int, d: int, r: int, hex: Dictionary, legion: Dictionary, is_start_full: bool) -> Dictionary`
- `static func get_step_move_cost(hex: Dictionary, legion: Dictionary = {}) -> int`、`static func can_legion_enter_step(legion: Dictionary, hex: Dictionary) -> bool` — 11 种地形（新增 `farmland` / `basin` / `urban`）的步进移动消耗（`plains`/`farmland`/`urban`/舰队 `ocean`=1，`forest`/`hills`/`basin`/`swamp`/`desert`/`tundra`=2，`mountain`=3；己方无路领土 -1 最低 1、己方官道恒为 1），满机动时允许迈入任意相邻 1 格；境内/官道内线机动仅限进入己方领土/官道使用
- `static func find_march_path(state: Dictionary, legion: Dictionary, target_hex_id: String, ctx: Dictionary = {}) -> Array`、`static func compute_reachable_hexes(state: Dictionary, legion: Dictionary, ctx: Dictionary = {}) -> Dictionary` — 基于地形移耗的 Dijkstra 寻路与可达范围计算。迷雾中的伏兵不改变可达提示，只有可见目标才标为攻击
- `generate_seeded(race, manor_name, random, world_size = "medium", ai_faction_cap = 0)` 用给定随机状态生成新局。以下兼容入口使用固定种子 42。
- `static func generate_world_hexes(race: String, manor_name: String, world_size: String = "medium") -> Dictionary` — 返回 `{ "hexes": Array, "playerStartHexId": String, "secondHexId": String, "factionCapitals": Dictionary, "worldSize": String, "radius": int, "cols": int, "rows": int }`（按 `world_size` 生成确定性双大陆与海岛蜂窝六边形地图，保证玩家周边分散的一产与沿海渔村，旧档沿用原地图）
- 新档的 `worldRadius` 等于棋盘轴坐标半径，合法地块满足 `max(|q|, |r|, |q+r|) ≤ worldRadius`。生成结果的 `cols` / `rows` 表示包围盒，不等于实际格数。
- `static func compute_player_vision(state: Dictionary, index: Dictionary = {}) -> Dictionary`、`static func get_hex_visibility(hex: Dictionary, vision: Dictionary) -> String`、`static func is_scout_legion(legion: Dictionary, state: Dictionary) -> bool`、`static func can_scout_enter_hex(state: Dictionary, hex: Dictionary) -> bool`、`static func compute_scout_reachable(state: Dictionary, scout: Dictionary) -> Dictionary`、`static func find_scout_path(state: Dictionary, scout: Dictionary, target_hex_id: String) -> Array` — 三态战争迷雾、斥候通行与寻路计算

### 3.3 `res://scripts/engine/economy.gd` -> `class_name EconomyEngine extends RefCounted`
- `SET_PRODUCTION` 采用 `districtId`、`buildingId`、`mode`（`normal` / `limited` / `paused`）、`priority`（0 至 2，越大越先分料）和 `low`、`high`（0 ≤ 下限 < 上限 ≤ 999999）。仅已投产的加工建筑可设。建筑可选字段 `production` 记录计划，缺省正常、常规优先级。限产在月初库存达到上限后停产，降至下限复工，`holding` 只在月结更新。暂停或限产待机的工业建筑按四分之一维护费向上取整。市场直接产生每级 16 金的基础商业税，不参与生产计划。
- `static func production_outlook(state: Dictionary) -> Dictionary` 返回当月 `ledger`、`workers`、`lines`、`fullDemand`，并按资源提供未来 12 个月内首次缺料停工的 `firstStop`（`offset` 从 0 起算）及 9 月至次年 2 月的 `winter` 粮食余缺。计入季节、人口和在建建筑，按现有政策与军队推演，忽略跨月贸易订单、事件和战损。
- `static func has_resources(current: Dictionary, cost: Dictionary) -> bool`
- `static func spend_resources(current: Dictionary, cost: Dictionary) -> Dictionary`
- `static func add_resources(current: Dictionary, delta: Dictionary) -> Dictionary`
- `static func compute_preview_ledger(state: Dictionary) -> Dictionary` — 返回完整 `TurnLedger` Dictionary（民居 `+5/+9/+14` 人口自然增长、18 项资源收支与工业加工、季节系数、总督与帝国法令加成、通商协定递减收益、`vassalResources` 附庸物资进贡与 `goldBreakdown` 收支明细（`expenses` 含 `interest` 融资利息）；另含 `influence`（`TerritoryEngine.influence_breakdown`）、`capacity`（`{ "cap", "used", "over" }`）与 `lowControlHexes`；地块与建筑产出乘以控制力系数 `0.3 + 0.7 × control / 100`，行政金按超出帝国容量的地块计）
- `static func get_vassal_resource_pool(state: Dictionary, faction: Dictionary) -> Dictionary`、`static func compute_vassal_tribute_for(state: Dictionary, faction: Dictionary) -> Dictionary`、`static func compute_vassal_resource_tribute(state: Dictionary) -> Dictionary`、`static func preview_auto_trades(state: Dictionary) -> Dictionary`
- `preview_auto_trades` 使用当前经营账本试算，返回 `estGoldDelta` 和 `items`。每项的 `requested` 是委托量，`amount` 是预计成交量，`estGold` 是成交金额绝对值，`reason` 说明未足额成交原因。实际月结由 `settle_auto_trades` 在经营收支入账后执行。
- `static func get_market_depth_factor(state: Dictionary) -> float`、`static func get_market_equilibrium(state: Dictionary, res_key: String) -> int`、`static func quote_market_trade(state: Dictionary, res_key: String, mode: String, amount: int) -> Dictionary`、`static func step_market_month(state: Dictionary) -> void`、`static func compute_trade_pact_details(state: Dictionary) -> Dictionary`
- `static func get_total_trade_port_levels(state: Dictionary) -> int`、`static func get_subject_attitude(order_val: int) -> Dictionary`、`static func get_stock_exchange_level(state: Dictionary) -> int`、`static func get_best_building_level(state: Dictionary, kinds: Array) -> int`、`static func get_magic_buy_quota_left(state: Dictionary) -> int`、`static func get_market_trade_access(state: Dictionary, res_key: String, mode: String) -> Dictionary`（返回 `ok`、`reason`，魔材购入可用时另含 `quotaLeft`；`MARKET_TRADE` 与商栈界面共用）、`static func get_stock_fee_rate(state: Dictionary) -> float`、`static func quote_stock_trade(state: Dictionary, stock_id: String, mode: String, shares: int) -> Dictionary`、`static func compute_quarterly_dividends(state: Dictionary) -> Dictionary`、`static func step_stocks_month(state: Dictionary, ledger_data: Dictionary) -> Array`（更新市场情绪与崩盘、各股涨跌、内幕交易核查，再执行条件委托与融资强平；返回月报提示）、`static func market_noise(state: Dictionary, salt: int) -> float`（种子 + 回合派生的确定性噪声，不推进 `rngState`）、`static func get_exchange(state: Dictionary) -> Dictionary`、`static func stock_holdings_value(state: Dictionary) -> int`、`static func margin_interest_pct(state: Dictionary) -> float`、`static func margin_interest(state: Dictionary) -> int`、`static func margin_capacity(state: Dictionary) -> int`、`static func apply_stock_trade(state: Dictionary, sid: String, mode: String, sh: int) -> Dictionary`（`TRADE_STOCK`、条件委托与强平共用）、`static func company_finance(state: Dictionary, company: Dictionary, bonuses: Dictionary = {}, steady: bool = false) -> Dictionary`（营收 = 划转的本行业已注资建筑金币产出 + 商业化收益 × 行情 × 爬坡；成本 = 划转维护费 + 管理费；返回 `profit` 等明细）、`static func company_profit(state: Dictionary, company: Dictionary, bonuses: Dictionary = {}) -> int`（可为负）、`static func company_unfunded_levels(state: Dictionary, company: Dictionary) -> int`、`static func company_sector_levels(state: Dictionary, sector: String) -> int`、`static func company_found_cost(state: Dictionary, sector: String) -> int`、`static func get_company_cap(state: Dictionary) -> int`、`static func company_age_months(state: Dictionary, company: Dictionary) -> int`、`static func company_fair_price(state: Dictionary, company: Dictionary, extra_months: int = 0, bonuses: Dictionary = {}) -> int`（`capital` + 月利 × min(36, 3 × 经营月数)；亏损时按至多 6 个月亏损折价）、`static func company_player_income(state: Dictionary, bonuses: Dictionary = {}) -> Dictionary`（`total` = 企业所得税 + 你按持股分得的派发利润；条目含 `tax`、`netProfit`、`dividend`、`retained`；另返回 `transferBuildingGold`、`transferIndustryGold`、`transferUpkeep`，账本从国库建筑收支中扣除）、`static func step_companies_month(state: Dictionary, ledger_data: Dictionary = {}) -> Array`（留存利润计入、亏损冲减 `capital`，耗尽即破产：声望 −8、已上市治安 −5、`creditBanUntil` 禁办 12 个月；季末发布季报；外国势力认购或交战撤资；返回月报提示）

### 3.4 `res://scripts/engine/military.gd` -> `class_name MilitaryEngine extends RefCounted`
- `static func get_legion_capacity(legion: Dictionary, state: Dictionary) -> int` — 单军团动态编制（常规 140 / 帝国 240 + 指挥官统率×15）
- `static func get_force_limit(state: Dictionary) -> Dictionary` — 全军软上限与 125% 硬上限、超编维护倍率与治安惩罚
- `static func get_supply_zone(legion: Dictionary, state: Dictionary) -> Dictionary` — 军团所在补给区（`domestic` 本土 0.80 / `frontier` 前沿与友境 1.00 / `foreign` 敌境与海上 1.40）
- `static func recalculate_legion(legion: Dictionary, state: Dictionary) -> Dictionary` — 重算六维属性（`size`, `attack`, `defense`, `mobility`, `morale`, `organization`, `forcedMarch`, `domesticMovesLeft`, `roadMovesLeft`, `upkeepGold`, `upkeepFood`, `upkeepMagic`）
- `static func is_air_unit(unit_type: String) -> bool`、`static func air_unit_count(legion_or_units: Dictionary) -> int`、`static func has_air_units(legion_or_units: Dictionary) -> bool`、`static func is_pure_air_legion(legion_or_units: Dictionary) -> bool` — 空军编制与纯空判定
- `static func terrain_unit_summary(units: Dictionary, terrain: String) -> Dictionary`、`static func get_unit_terrain_profile(unit_type: String) -> Dictionary`、`static func combined_arms_summary(units: Dictionary) -> Dictionary`
- `static func org_combat_mult(org: int) -> float`、`static func race_terrain_mult(race: String, terrain: String) -> float`、`static func get_forced_march_org_cost(race: String) -> int`
- `static func resolve_combat(attacker: Dictionary, defender: Dictionary, terrain: String, defender_bonus: float, roll_fn: Callable) -> Dictionary` — 按 `attacker.race` / `defender.race` 取种族兵种变体，结果含 `attackerRace` / `defenderRace`；`static func counter_summary(attacker_units: Dictionary, defender_units: Dictionary, attacker_race: String = "", defender_race: String = "") -> Dictionary`
- `static func gun_screen_summary(units: Dictionary, race: String = "") -> Dictionary` — 火炮掩护：每门火炮需两名 `SCREEN_UNITS` 掩护，不足时折损火炮自身的攻防贡献，返回 `screen`（0~1）、`attackMult`、`defenseMult`
- `static func combat_losses(units: Dictionary, rate: float) -> Dictionary` — 会战伤亡按兵种权重分配，总数恒为 `roundi(人数 × rate)`；海难等非会战减员仍用平摊的 `_losses`
- `static func battle_org_loss(units: Dictionary, losses: Dictionary) -> int` — 会战组织度损失；`resolve_combat` 结果含 `attackerOrgLoss` / `defenderOrgLoss` 与 `attackerScreenPct` / `defenderScreenPct`，由调用方经 `apply_losses(army, losses, delta, org_loss)` 落账
- `static func build_joint_attacker(legions: Array, state: Dictionary, alchemy: bool, target_hex: Dictionary = {}) -> Dictionary`、`static func distribute_joint_losses(legions: Array, total_losses: Dictionary) -> Array`

### 3.5 `res://scripts/engine/factions.gd` -> `class_name FactionsEngine extends RefCounted`
- `static func create_initial_factions(faction_capitals: Dictionary, player_race: String = "human") -> Array` — 按随机地图实际落点的 `faction_capitals` 创建初始 NPC 势力（6~12 国）
- `static func create_initial_npc_legions(factions: Array, hexes: Array) -> Array`
- `static func step_factions_month(state: Dictionary, roll_fn: Callable) -> Array` — 返回本月世界势力动态字符串数组 `worldChanges`，并原地更新传入的（已克隆）`state`
- `static func invade(s, army, target, roll, ambushed: bool = false, amphibious: bool = false)` — 玩家进攻与 NPC 月度行动的唯一交战汇合点；涉及玩家的交战/占领在此向 `state.battleReports` 追加一条快照（纯 NPC 互打不记录，不额外消耗随机数）
- `static func invade_joint(s: Dictionary, attackers: Array, target: Dictionary, roll: Callable, ambushed: bool = false) -> Dictionary` — 多支己方军团联合总攻结算与分摊伤亡
- `GameState.battleReports` 每条记录字段：`id`, `turn`, `year`, `month`, `hexId`, `hexName`, `terrain`, `kind` (`"battle"` | `"occupation"`), `playerInvolved`, `attacker` (`ownerId`, `ownerName`, `legionId`, `legionName`, `isPlayer`, `startUnits`, `startSize`, `losses`, `lossTotal`, `moraleBefore`, `moraleAfter`, `moraleDelta`, `survived`), `defenders`（元素含 `type` (`"legion"` | `"garrison"`), `ownerId`, `ownerName`, `isPlayer`, `legionId`, `legionName`, `startUnits`, `startSize`, `losses`, `lossTotal`, `moraleBefore`, `moraleAfter`, `moraleDelta`, `destroyed`, `retreated`, `defeated`）, `attackerWon`, `occupied`, `ownerBefore`, `ownerBeforeName`, `ownerAfter`, `ownerAfterName`, `engagements`（元素含 `defenderType`, `defenderLegionId`, `defenderName`, `won`, `attackPower`, `defensePower`, `modifiers`——含地形/要塞/本地防御/守备/法抗/伏击、`attackerCounter`/`defenderCounter`（支持正负双向克制）、`attackerTerrain`/`defenderTerrain`、`attackerRaceTerrain`/`defenderRaceTerrain`、`attackerSynergy`/`defenderSynergy`、`attackerOrg`/`defenderOrg`、`defenderForcedMarch` 及 `attackerPursuit`/`defenderPursuit`）

#### 地区市场接口 `res://scripts/engine/commerce.gd`

- `HexMapEngine.strategic_resource(hex)` 返回产地资源键或空串。可选 `deposit` 为 `coal`、`horses` 或 `mithril`。
- `commerce` 保存 `posts`（国别或行商 ID 对应的货栈）、`orders`、`used`（本月运力与商栈采购）、`primary`（主站地格 ID）、`leader`、`members`（玩家以外的联盟成员）及最近月报 `reports`。中立商站的 `ownerId` 以 `caravan-` 开头，不写入常规势力数组，不影响霸权与胜利。探索后可交易。
- `TurnEngine.Commerce.network(state)` 返回临时路网，`route(state, network, partner)` 取得有效路径或错误，`quote(state, partner, resource, mode, route)` 返回 `price`、`fees`、`unit` 和 `max`。操作均走 `dispatch_action`，调用端不指定成交价。
- `REGIONAL_TRADE` 传 `partner`、`resource`、`mode`（buy / sell）、正整数 `amount`。月末 `REGIONAL_ORDER` 另传整数 `low`、`high`、`maxPrice`、`minPrice`、`budget`。每品种一单，`mode=cancel` 只需指定品种。采购时可设 `contract=true`，签约后保留 `fixed` 货价及 `term` 剩余月数。先结算本地自动贸易，再结算地区合同、普通订单与电脑采购，随后清空当月运力。
- `MARKET_HUB` 的 `partner` 为主站地格 ID。`MARKET_UNION` 的 `mode` 为 found / invite / remove / join / leave，涉及外方时传 `partner` 势力 ID。
- `res://tests/verify_industry_campaigns.gd` 在四族、两种子下对照不出口与固定卖粮，逐月核对单格中立站，并在第 60 月读档。固定策略不扩张，不评估胜利路线。

### 3.6 `res://scripts/engine/turn_engine.gd` -> `class_name TurnEngine extends RefCounted`
- `construction_power(state)` 返回 `{current, monthly, cap}`。顶层 `constructionPower` 为非负整数。每月按爵位恢复 6/9/12/16/20，上限为两个月。开局和缺字段的 v6 存档从一个月额度开始。
- `construction_cost(kind, level = 1)` 按目标等级计算。新建耗 2/3/4/6/8 点，二级和三级分别取基础值的 75% 和 125% 向上取整。第七和第八槽消耗 8 和 12 点。开工一次性扣除，拆除和催工不退。
- `district_work(state, district)` 只列出工程。同区可并行。用 `construction_lock(state, district, cost)` 检查占领与余额，用 `building_lock(state, district, kind)` 检查新建全部条件。`EXPAND_BUILDING_SLOTS` 传 `districtId`，持久化 `maxBuildings`（6–8）和可选 `expansionMonths`。读档移除旧 `startedTurn`。
- `expansion_lock(state, district)` 返回扩建限制，空串表示可用。`expansion_quota(state)` 返回全国 `used`、`pending` 与 `limit`。开工预占额度，暂时被占领时工程暂停，永久失地时归还额度，不退款。
- `static func create_new_game(config: Dictionary) -> Dictionary` — `config` 含 `race`, `manorName`, `lordName`, `registerHeir`, `heirName`, 可选 `seed`, 可选 `worldSize`, 可选 `observer`（`true` 时生成没有玩家的看海世界）
- `static func dispatch_action(state: Dictionary, action: Dictionary) -> Dictionary` — 返回 `{ "ok": bool, "state": Dictionary, "error": String, "notice": String }`，支持 `PlayerAction`（含 `RECRUIT_COLONISTS`、`MOVE_COLONISTS`、`FOUND_COLONY`、`DISBAND_COLONISTS`、 `EXPAND_BUILDING_SLOTS`、`SET_PRODUCTION`、`REGIONAL_TRADE`、`REGIONAL_ORDER`、`MARKET_HUB`、`MARKET_UNION`、 `SET_AUTO_TRADE`、`BUILD_ROAD`、`FABRICATE_CLAIM`、`EXTEND_CLAIM`、`WITHDRAW_CLAIM`、`PRESS_CLAIM`、`PEACE_DEAL`、`PACIFY_UNREST`、`BUILD_OUTPOST`、`CREATE_SCOUT`、`DISBAND_SCOUT`、`MOVE_SCOUT`、`CHARACTER_INTERACT`、`MARCH_LEGIONS`、`PLAN_MARCH`、`CANCEL_MARCH`、`JOINT_ATTACK`、[海军指令](#港口舰队与运输)、`FORCED_MARCH`、`TRADE_STOCK`、`REQUEST_LEVERAGE`、`SET_TAX_POLICY`、`FOUND_COMPANY`、`IPO_COMPANY`、`TRADE_COMPANY`、`EXPAND_COMPANY`、`SET_COMPANY_PAYOUT`、`SET_STOCK_ORDER`、`MARGIN_LOAN`，`type` 字符串与字段名以 `turn_engine.gd` 实现为准）
- `static func can_advance_stage(state: Dictionary) -> Dictionary` — 返回 `{ "ready": bool, "nextStage": Variant, "checks": Array }`
- `TurnEngine.DISTRICT_COST` 是开辟区块时引擎和界面共用的只读费用表。
- `static func serialize_game_state(state: Dictionary) -> String`
- `CHARACTER_INTERACT` 的四灵差事沿用 `kind = "mission"`。名册中的 `egg_char_four_spirits` 可含 `fourSpiritCooldowns`（差事 ID 到可再次执行的回合号，含商路套利）与 `fourSpiritOverloadUntil`（四项点名额外锁定至该回合开始）。未记录的差事沿用旧档 `missionCooldownUntil`，缺失视为 0。散热 `egg_four_vent` 只移除过载，保留各差事的原到期回合。联席圆桌仍以一次性事件标记判定。
- `static func deserialize_game_state(raw_json: String) -> Variant` — 校验合法性（`version` 必须为 `6` 且关键字段齐全），非法返回 `null`；`static func is_outdated_save(raw_json: String) -> bool` 判断是否为其他版本的存档

### 3.10 `res://scripts/engine/tech.gd` -> `class_name TechEngine extends RefCounted`
- `GameState.tech` 为 `{ "known": [科技 id], "current": id 或 "", "progress": { id: 已投入点数 }, "carry": 结余点数 }`；`districts[].literacy` 为 0～100 的整数。电脑国家的 `factions[].tech` 结构相同。未知科技 id 在读档时忽略
- 玩家科技可选字段 `parallel` 记录其余学科的在研 ID。TechEngine.active(tech) 返回最近选择在前的全部项目，各学科至多一项。每项独立获得当月研究点，结余仅供最近选择的项目使用。同类切换保留进度。
- 科技定义在 `GameConstants.TECH_DEFS`：`name`、`page`（`social` / `production` / `military`）、`tier`（0～3，即所需研究院等级）、`cost`、`requires`、`effects`、`tag`（种族研究系数）、`desc`。建筑与兵种以 `requiredTech` 指向所需科技
- `SET_RESEARCH` 传 `tech` 和可选 `mode`。默认 `start` 切换本学科，`plan` 将缺少的前置和目标按依赖顺序加入各科，`cancel` 撤下单项。切换或取消保留进度。可选的 `tech.queues` 以学科为键，每科最多 5 项，不含在研。超限整条拒绝。
- 月初及月末按队列顺序接续首个符合条件的项目，跳过缺前置或研究院的项目。每项独立获得 15/25/40/60 点再计识字率和种族修正。月末接续下月才计点，完成项目的溢出合并到 `carry`，只交给一个 `current`。
- `TechEngine.applies(id, race)` 判断科技对该族是否有用，`requires_for(id, race)` 返回跳过无用科技后的实际前置，`cost(state, id)` 返回扣除学术交流折扣后的费用
- `TechEngine.unlocks(id)` 返回 `{buildings, units, ships}`。`TechEngine.describe` 和科技树搜索包含解锁的舰名。
- `REEQUIP_UNITS` 传 `legionId`、`unitType`、`toType`、`count`。须在本国补给区内，补交招募花费差价，当月机动清零，组织度 -30（同月只扣一次，记于军团可选字段 `reequipTurn`）
- `UNIT_DEFS[...].upkeepGoods` 为每人每月的装备消耗。`MilitaryEngine.gear_need(armies, race)` 合计取整，`E.ledger().gear` 返回 `{need, paidPct}`，月结由 `M.step_gear(owner, paid_pct)` 更新可选字段 `gear`（物资 → 供应率 0～99，缺省为足额；玩家存于顶层，电脑国家存于各自势力）。`gear_mult_of` 给出 0.7～1.0 的攻防系数。
- `SET_DEFAULT_UNIT` 传 `category`（`UNIT_CATEGORIES` 的键）和 `unitType`，存于可选顶层字段 `defaultUnits`；读取用 `TurnEngine.default_unit(s, category)`。
- `SET_REPLENISH_TARGET` 传 `legionId`、`unitType`、`count`。须已开启自动补员，不低于现有人数，合计不超过军团编制。
- MilitaryEngine.unit_limit(s, u) 返回全国现役数 current、上限 cap、余量 free。民兵返回空字典。按所需建筑的投产等级累加 30、50、80，排除被占区块。征募、自动补员与换装统一检查。
- TurnEngine.national_building_lock(s, info) 按类型检查全国在建与已建的政治建筑、酒馆和研究院。
- 可选顶层字段 `muster`（`军团id|兵种` → `{net, fresh, line}`）记录当月征募，月结清除。`DISBAND_UNITS` 对其中的新兵全额退款；`TurnEngine.refundable`、`max_recruit` 供界面查询。
- `static func bonus(s, key) -> int`、`pct(s, key) -> float` — 国家加成的唯一读取入口，键名见 `EFFECT_TEXT`
- `static func missing_path(s, id) -> Array` — 研究该科技前还缺的全部前置，科技树用它高亮路线
- `static func missing_tech(s, def) -> String`、`research_lock(s, id) -> String` — 空串表示已解锁 / 可以研究
- `static func institute_level(s) -> int`、`capital_district(s) -> Dictionary`、`points(s, id) -> Dictionary`、`months_left(s, id) -> int`、`literacy_target(s, district) -> int`
- `static func step_month(s) -> Array[String]` — 月结时推进识字率与研究，返回完成通知；研究院被占领或失去时高阶研究暂停

### 3.8 `res://scripts/engine/territory.gd` -> `class_name TerritoryEngine extends RefCounted`
- 疆域治理的纯确定性规则（不消耗随机数）：
  - 帝国容量与影响力：`static func empire_capacity(s: Dictionary) -> Dictionary`（`cap`, `used`, `over`）、`static func governor_cap(s: Dictionary) -> int`、`static func influence_cap(s: Dictionary) -> int`、`static func influence_breakdown(s: Dictionary) -> Dictionary`（`income`, `upkeep`, `net`, `cap`, `items`）、`static func apply_influence_month(s: Dictionary) -> void`
  - 哨站与官道：`static func check_road(s: Dictionary, hex_id: String, index: Dictionary = {}) -> Dictionary`（`ok`, `reason`, `cost`）、`static func outpost_cost(s: Dictionary, owner_id: String, owned := -1) -> Dictionary`（`gold`, `influence`）、`static func check_outpost(s: Dictionary, hex_id: String, owner_id: String = "player", index: Dictionary = {}, colony := false) -> Dictionary`（`ok`, `reason`, `cost`；玩家与 NPC 共用）、`static func place_outpost(s: Dictionary, h: Dictionary, owner_id: String, months := C.OUTPOST_MONTHS) -> void`、`static func step_outposts_month(s: Dictionary) -> Array`
  - 控制力：`static func control_of(h: Dictionary) -> int`、`static func control_output_mult(h: Dictionary) -> float`、`static func control_targets(s: Dictionary, index: Dictionary = {}) -> Dictionary`（地块 id → `target`, `base`, `garrison`, `governor`, `overCapacity`）、`static func step_control_month(s: Dictionary) -> void`、`static func count_low_control(s: Dictionary) -> int`
  - NPC 扩张：`static func score_expansion_hex(f: Dictionary, h: Dictionary, own_neighbors: int) -> float`、`static func npc_expansion_candidates(s: Dictionary, f: Dictionary, index: Dictionary) -> Array`、`static func step_npc_expansion(s: Dictionary, f: Dictionary, index: Dictionary, counts: Dictionary = {}, budget: Dictionary = {}) -> String`（`budget` 回填 `saving` 预留金币与 `overseas`）、`static func sea_reach(s: Dictionary, fid: String, index: Dictionary) -> Dictionary`（海岸 id 到海路格数）、`static func overseas_site(s: Dictionary, f: Dictionary, index: Dictionary, islands_only := false) -> Dictionary`（`hex`, `sea`，没有则为空）、`static func owned_counts(s: Dictionary) -> Dictionary`、`static func step_npc_promotion(s: Dictionary, f: Dictionary) -> String`
- 规则要点：军团进入无主地块或游匪营寨只肃清守军、不改变归属；`BUILD_OUTPOST`（`hexId`）须相邻己方领土、已肃清守军且无他方军队，下月落成并获初始控制力 `25`；攻占他国地块初始控制力 `10`，整合臣属 `40`；`EXPAND_DISTRICT` 须控制力 ≥ `50`；`ASSIGN_GOVERNOR` 自地方领主起开放，人数受 `GOVERNOR_CAPS` 限制

#### 行军与定位

- `TurnEngine.preview_march(s, kind, id, target, via := [], ctx := {})` 返回 `path`（不含起点）、`months`（含当月）、`stops`（各月月末位置 `{hexId, months}`，末项为终点，与 `months` 一致）、`people`（殖民队预计余员）和 `uncertain`（途经视野外），失败返回 `error`。预览不改变状态，可传入同一状态的 `build_nav_context` 结果。
- `via` 是按次序经过的地块 ID 数组。各段拼成一条不重复经过任何格子的路线，走不通时 `error` 指明第几段。已保存的路线用 `March.stops(s, kind, unit, path, tiles)` 推算月末位置。
- `March.terrain_notes(s, army, path, tiles, visible)` 按会战的兵种与种族系数列出沿途陆地地形的修正，未探明的格子只计入 `unknown`。
- `PLAN_MARCH` 使用 `unitKind`（`legion`、`scout` 或 `colonists`）、`unitId`（殖民队固定 `colonists`）、`targetHexId` 和可选的 `viaHexIds`。途经点只用于生成 `march`，不写入存档。`CANCEL_MARCH` 使用前两个参数。军团仍可使用旧的 `legionIds` 批量指令。
- 队伍可选字段 `march` 保存未走完的相邻格 ID 数组。只有 `marchTargetHexId` 时在下月重新规划。下令当月即开始，之后每月恢复机动后沿原路线逐格前进。遇敌、受阻、被调离时清除计划，抵达后不自动战斗或建点。月初通知记录在上月 `ledger.marchNotices` 与 `actionsTaken`。
- 外交页宣称、战报和商路断点通过 `HexMapView.locate_hex(hex_id)` 定位，并显示返回原视角的入口。连续定位保留最初的视角，所定位的地块移出画面、复位、读档或新开局时清除。普通选中居中仍用 `focus_hex`。
- `GameModals.end_month_jump_requested(reminder)` 传递整条提醒。建议卡、管理页和弹窗共用定位逻辑，待命军团按 `ActionPreview.is_ready_legion` 筛选，空闲区块使用 `districtIds` 顺序。
- 领地页和军团页点击锁定提示时发出 `tech_requested(tech_id)`，主场景切到科技页并调用 `TechPanel.focus_tech(id)`。
- 玩家商路失败且断点可见时，`Commerce.route` 可返回 `blockedHexId` 和 `error`。交易所发出 `trade_block_requested(hex_id, reason)`，主场景切换地图并调用 `focus_trade_block`。

#### 港口、舰队与运输

- `Navy.port(s, hex_id, owner_id := "player", tiles := {})` 只认己方拥有、实控、临海的已投产贸易港或已建成的 `colony == "sea"`。停泊时舰队与港口共用陆地 `hexId`。邻接海格不算入港。`Navy.yard` 同参，返回可用造船厂等级，缺省为 0。
- `BUILD_SHIP` 传 `hexId`、`shipType`。`Navy.SHIPS` 统一记录舰种、物资、船厂等级和附加要求。`Navy.catalog(s, owner_id)` 返回通用舰种与本族战舰，`Navy.build_issue` 另检查本港设施、科技、订单和预算。开工扣料。每个本国港口同时只接一个订单，`shipOrders[]` 记录 `ownerId`、`hexId`、`type`、`monthsLeft`。失去控制就暂停，恢复后续造。完工时新建单舰舰队。舰队与舰船的唯一编号共用递增的 `navySerial`。
- `fleets[]` 含 `id`、`ownerId`、`name`、`hexId`、`ships`、`movesLeft`、`march`、`tactic` 以及可选的 `admiralId`、`fogTurn`、`unpaid`、`escorting`、`assaultTurn`、`unloadedTurn`。每艘船含 `id`、`type`、`hp`（1–100）和 `cargo`（军团 ID → 兵种 → 正整数人数）。每艘船的乘员有独立清单，沉没时全部阵亡，其他船的空位不参与结算。军团在各船上的分兵种人数之和必须与 `units` 一致。
- `Navy.weight(unit_type, race)` 返回单兵运力。普通步兵、弓弩兵、法师和人类线列步枪团占 1，重装兵占 2，骠骑兵和龙骑兵占 3，胸甲骑兵、枪骑兵和随船空军占 4，火炮、符文魔像和其余种族特种兵占 8。纯空军仍能独立飞行。`load_cost(s, legion)`、`capacity(fleet)`、`used(s, fleet)` 分别查询军团需求、舰队总量与已用运力。
- `RENAME_FLEET` 传 `fleetId`、`name`。`TRANSFER_SHIPS` 传 `fleetId`、`shipIds`，另传同港 `targetFleetId` 表示调拨，省略或空串表示拆队。全队并入时乘员随船，部分调拨须能将乘员全部留在原队。改编不刷新机动或卸载、抢滩次数。航速由最慢舰船决定。
- `REPAIR_FLEET` 传 `fleetId`，限有造船厂的港口。单舰费用为造价金币乘损伤比例的一半，逐舰向上取整。月费记入 `goldBreakdown.expenses.navy`。欠费时暂停维修，战斗火力减 25%。
- 港口失守时，停泊舰队携乘员撤向相邻的安全海格。退路被封时乘员被俘，船只以原编号和耐久移交占领方，编入新舰队并耗尽当月机动。接管方无法入港且没有安全海格时弃置船只。
- `SPLIT_AT_PORT` 传 `legionId`、`unitType`、`count`，可指定同港 `targetLegionId`，否则新组分队。`BOARD_FLEET` 传 `legionId`、`fleetId`，允许陆军机动耗尽时登船。军团写入 `fleetId`、`isEmbarked=true` 和原机动 `boardMoves`，清空陆路计划。离港前可用 `CANCEL_BOARD` 传 `legionId` 恢复机动。登船后军团仍承担维护，位置和视野跟随舰队，暂停独立作战和补员。
- `SAIL_FLEET` 传 `fleetId`、`targetHexId` 和可选的海格数组 `waypoints`，立即逐格航行，余程保存为 `march`。`CANCEL_SAIL` 传 `fleetId`。`NavalOps.route(s, fleet, target_hex_id, via, ctx)` 只读返回 `path`、`danger`、`risk` 或 `error`，`reachable(s, fleet, ctx)` 返回当月可达格与步数。航段只能经过海格，终点可为己方有效港口。
- `FLEET_TACTIC` 传 `fleetId` 和 `tactic`（`balanced`、`ranged`、`boarding`、`protect`、`evade`、`fire_attack`）。同格交战使用 `NavalBattle.resolve`。战报 `kind="naval"` 含 `summary`、`phases`、`evaded`，双方分别记录战前后舰数与运力、`damage`、`sunk`、分兵种伤亡、各军团 `passengers` 和撤退地点。视野外的敌舰不在航线预警中出现。
- `LAND_FLEET` 传 `fleetId`、`targetHexId` 和可选的 `legionIds`，空数组表示全部。停泊时卸载至本港，海上只能登陆相邻合法海岸。敌前登陆须通过外交检查，每队每月限一次，原有 10% 抢滩攻击惩罚可由本队舰炮抵消。满耐久蒸汽炮舰、重型战舰、弩炮战舰分别抵消 8、6、4 个百分点，按耐久及欠饷折算，最多抵消全部惩罚。战报分别给出剩余惩罚 `amphibious` 与抵消量 `naval_support`，战败者在原舰减员。登陆的军团记录 `landedTurn`，当月陆地机动归零，舰队保留余下机动，当月不能再装载。
- 电脑国家用 `npcPort`、`npcShipyard` 和 `npcWorks` 记录海岸设施，舰队用 `npcHome`、`npcLanding`、`npcGuard` 记录母港、登陆目标和防守海岸。移民航次保存在目标地块的 `outpost.voyage` 中，含 `hexId`、`people`、`march` 和可选的 `previousHexId`、`stoppedTurn`。移民到岸后再进行建设。
- v6 旧档在内存中补齐海军字段。原本在陆地集结的旧军团解除登船。海上旧军团用 `legacyVoyage` 延续当前航次，上岸后清除，不产生永久舰船。原 `EMBARK_FLEET` 和 `PORT_TRANSFER` 返回失败，保留原状态。

#### 黑铁巨舰

- 造船厂一级可造 `sloop`、`galley`、`transport`，二级增加 `ballista`、`supply`，三级增加 `heavy`。本港投产的海军学院额外开放一级 `fireship`、二级 `large_transport`（运力 280）和二级本族战舰。只限制本国订单，缴获的异族战舰可继续使用。
- 工业舰不需要学院。四族三级船厂凭 `black_iron_armor` 造 `ironclad`，来袭伤害额外降低 20%，含岸炮。凭 `steam_power` 造 `steam_gunboat`，强化远射和舰炮支援。两条科技路线可同时发展。
- 人类 `royal` 与其他武装舰同队时，全队远射增伤 15%，不叠加。精灵 `silvermoon` 视野 4、航速 6。巨人 `wavebreaker` 加强接舷并使突破率提高 20 个百分点。亡灵 `ghost` 使舰队免受雾中减速。冬季或参战方的 `fogTurn` 等于当前回合时，幽灵舰所在编队侦察加 3，该舰远射增伤 50%。
- 仅 `supply` 持有整数 `stores`，初始 4，调拨和缴获保留余量。海上过月时，每舰最多消耗 1 份，修补本队耐久最低的一艘，最多恢复 12 点，上限 85。己方未封锁港口过月补满，欠饷时停用。舰队展示用 `Navy.supply_status(fleet)`。
- `fire_attack` 需要火攻船与其他武装舰同队。成功避战不消耗。实际交火时在远射前按先手顺序各自复核，发射己方耐久最高的一艘火攻船，计入自损并恢复均衡。火攻船不能载兵。战败撤退、港口失守撤离、拆分或沉船导致条件失效时撤销指令。
- `naval_academy` 仅可在有投产船厂的区块修建，电脑用 `npcNavalAcademy` 表示投产等级。升级时沿用已投产等级。学院存在时不能拆船厂，有依赖学院的订单时不能拆学院。全国有效等级之和为培养名额，失去学院保留原将领。
- `TRAIN_ADMIRAL` 传 `hexId` 和 `specialty`，在本国学院花 45 金培养一人，初始经验为本港学院等级减一。`admirals[]` 保存 `{id, ownerId, name, specialty, xp}`，旧档缺省为空。仅实际交火的海战提供经验，胜 2 败 1，3 点升二级，8 点升三级封顶。`gunnery` 增强远射，`boarding` 增强接舷，三级加成依次为 10%、15%、20%。`guard` 降低全队所受伤害，依次为 8%、12%、16%。
- `ASSIGN_ADMIRAL` 传 `fleetId`、`admiralId`，`RELIEVE_ADMIRAL` 传 `fleetId`。任免限本国停港舰队。`fleet.admiralId` 单向引用同国名册中的唯一将领，`NavalAcademy.current(s, f)`、`fleet_of(s, admiral_id)` 查找在任关系。拆分时原将领留队，整队并入时接收方优先，落选者、舰队覆没或被俘者归队待命。陆军将领和逐船乘员独立结算。

#### 海上霸权

- `SeaControl.blocked(s, hex_id, owner_id := "player")` 查询该国实控港是否遭封锁，`embargoes(s, owner_id, tiles := {})` 按港去重，传空国名取所有受阻港口。`Navy.port` 仍表示港口可用作本国基地。船厂开工、维修、登船和卸载不受影响。
- `BLOCKADE_PORT` 传 `fleetId`、`targetHexId`，仅可从相邻海格封锁交战国实控港。至少 2 艘武装船，合计基础火力至少 5。指令清空航线、耗尽机动并设 `blockadeHexId`。`LIFT_BLOCKADE` 只传 `fleetId`。离场、战败、停战、港口失效或舰船数量和火力不足都会解封。
- `BREAK_BLOCKADE` 传港内武装舰队 `fleetId` 与封锁方 `targetFleetId`，进入该敌舰所在海格并优先与其接战。外海援军可用 `SAIL_FLEET` 直接驶入封锁海格。封锁只阻断相应港口的普通航行、商船进出、地区贸易转海路与新租民船，其他通航港和陆路保持开放。
- `PATROL_FLEET` 传 `fleetId` 切换巡逻。武装舰队在海上启用后耗尽本月机动，`patrolling` 持续到取消、离开、战败或失去火力。`interceptTurn` 限制每月最多一次主动前往邻格拦截，同格遭遇仍正常结算。巡逻、封锁、护商和护送殖民队互斥。遇敌先处理军舰，再由战后留在同格的战舰拦截民船。
- `OPEN_SEA_ROUTE` 传 `fromHexId`、`toHexId`。始发港必须为己方，外港需要探索并与港主通商。每港最多始发一条航线，国内同一对港口不得反向重复。用 `SeaTrade.candidates` 预览航程、单程货值、已知危险海格 `danger` 和原因 `risk`。`CLOSE_SEA_ROUTE` 传 `routeId` 停运，取消在途货物，同时解除护商。
- `seaRoutes[]` 每条代表一艘往返的商船，含 `id`、`ownerId`、`toOwnerId`、`fromHexId`、`toHexId`、含两港的 `path`、当前 `hexId`、`value`、`direction`（1 去程，−1 返程）、`lastTurn` 和 `plundered`。每月推进一格，单程按最多 12 步计价，每步内贸 3 金、外贸 5 金。货物每程只能被劫一次，失货不再付款，非海盗的抢夺方取得一半货值、向下取整。港口易手、占领或失去通商条件会关闭航线。
- `ESCORT_MERCHANT` 传 `fleetId` 和 `routeId`，同格空载武装舰队切换 `escortRouteId`。每船至多一队护航，随商船移动，停靠外港时在相邻的航线海格等候。商船仅提供所在海格视野，靠泊外港不会揭开陆地迷雾。
- `coastal_battery` 和 `lighthouse` 走沿海建筑的建造、升级与维护流程。每座炮台用 `batteryTurn` 限制每月一发，命中相邻海格单艘敌船，三级分别损伤 14、22、30。击沉按货单结算，战报为 `kind="naval"`、`battery=true`。灯塔揭开 3、4、5 格内的海面，范围内本国舰船免疫浓雾减速。电脑用 `npcBattery` 和 `npcLighthouse` 表示投产等级，舰队用 `npcBlockade` 和 `npcWatchUntil` 记录封锁目的地和任务期限。
- `piracyReady` 保证新局或旧档只布置一次巢穴，按地图尺寸布置 2 至 5 个 `hex.pirateLair = {name, nextTurn}`。海盗舰队用 `ownerId="pirates"` 和 `pirateBaseHexId`，对各国敌对，不属于正常外交势力。`RAID_PIRATE_BASE` 传 `fleetId` 和 `targetHexId`，战舰清空同格敌军后可清剿，奖励 35 金。已出海的海盗仍存在，母巢引用清为空字符串。
- 账本 `seaSupply.ports` 列出被封港名，港口节点金币、贸易港金币和该港通商加成各减半。`seaSupply.freight` 按陆上、海外、断航三组列出 `names`、`basePct` 与 `blockadePct`。仅原本能通往本土、当前所有海路都被切断的海外飞地额外损耗 20 个百分点。
- `seaTradeLedger = {turn, earned, lost, plunder}` 按当回合记录抵港收入、被劫货值和缴获实收。收入在抵港或截获时入库，月结 `ledger.seaTrade` 汇总归档，`goldBreakdown.income.seaTrade` 仅计实收，不再次发钱。维护先结，货款后到，欠饷时的 `shortfall` 记在当月海运明细。旧档补空商路，不改变已有船只和随机数状态。

#### 殖民队与飞地

- `RECRUIT_COLONISTS` 传本土地块 `hexId`。同时最多一支在途队伍，扣 30 平民、40 金、30 粮和 20 木。缺少可选的 `colonists` 表示没有队伍。该对象含 `hexId`、`people`、`movesLeft` 和 `landed`。
- 规划跨海路线时，`preview_march` 可返回 `portName`、`fare` 和 `seaRisk`。抵港待命时把余程保存到 `seaPlan`。`EMBARK_COLONISTS` 传相邻海格 `targetHexId`，确认并移动成功才扣一次 5 金。选择原首格会恢复后续行程，改选则取消原计划。
- `MOVE_COLONISTS` 传 `targetHexId`，只用于陆上行走、海上续航和靠岸。每月相邻一格，进入海格损失 3 人，进入陆格损失 2 人。不可经过他国、占领区或有敌军的陆格。`DISBAND_COLONISTS` 仅在己方实控领土返还幸存人口，物资不退。
- `ESCORT_COLONISTS` 传 `fleetId`，切换同格武装舰队的护航状态。民船不占军用运力，遇敌时护卫先战。危险未解除时额外损失 3 人并退回安全的 `previousHexId`，无法撤退则覆没。上岸后民船离开，护航自动解除。
- `FOUND_COLONY` 在当前无主陆格消耗队伍，沿用哨站的守军检查、并发上限和月结失败条件。22 人起需 3 月，14 至 21 人需 5 月，8 至 13 人需 7 月，少于 8 人无法建点。筹建期间 `outpost` 加记 `people` 和 `colony`。落成才转移归属并将幸存者计入平民。地块保留 `colony`（`land` 或登陆后就地建港的 `sea`）。荒野转村庄或港口，已有特产保留。
- `TerritoryEngine.enclaves(s)` 按实控陆地连通分组，返回飞地格编号到 `land` / `sea` 的映射。有殖民港的飞地整片按海上飞地计算。陆上与海上飞地的产出运回损耗分别为 25% 和 35%，控制力目标分别减 10 和 15，从当地贸易中心发起的地区交易每件加收 1 和 2 金（`lane.enclaveFee`）。接通本土自动解除。

### 3.9 `res://scripts/engine/war.gd` -> `class_name WarEngine extends RefCounted`
- 战争、附庸与叛乱规则（随机数只经传入的 `roll_fn`）：
  - 查询：`static func player_rank(s) -> int`、`static func tier_rank(f) -> int`（`WAR_TIER_RANK`）、`static func controller_of(h: Dictionary) -> String`（被占领时为占领方）、`static func player_war_with(s, fid: String) -> Dictionary`、`static func enemies_of(s, id: String) -> Dictionary`、`static func at_war(s, a: String, b: String) -> bool`、`static func side_ids(s, war, side: String) -> Array`（玩家一方含非免役附庸）、`static func vassal_contract_of(f: Dictionary) -> Dictionary`、`static func vassal_contract_summary(f: Dictionary) -> Dictionary`、`static func vassal_monthly_loyalty_delta(s: Dictionary, f: Dictionary) -> Dictionary`、`static func update_relation(f) -> void`、`static func sync_flags(s) -> void`、`static func eliminate(s, f) -> void`
  - 战争分数：`static func war_score(s, war) -> int`（进攻方视角）、`static func score_for(s, war, id: String) -> int`、`static func goal_need(war) -> int`、`static func defender_need(war) -> int`、`static func record_battle(s, attacker_id, defender_id, attacker_won) -> void`、`static func on_capture(s, army_owner: String, target: Dictionary) -> String`（返回「肃清 / 占领 / 收复」）
  - 防御同盟：`static func pact_left(s, a, b) -> int`、`pacts_of(s, f) -> Array`、`sign_pact(s, a, b)`、`defenders_of(s, target, attacker) -> Array`（会随守方参战的盟友）、`guard_power(s, target, attacker) -> float`、`ally_war_with(s, fid) -> Dictionary`；战争可含 `allies`（守方盟友 id 数组）
  - 电脑国家决策（`NpcBrain`）：`static func step_month(s, roll_fn) -> Array`、`offers(s) -> Array`、`respond(s, fid, accept) -> Dictionary`、`intent_text(s, f) -> String`、`clean_saved(s) -> void`；顶层 `npcOffers` 元素为 `{factionId, kind: trade|non_aggression|alliance, expires}`，指令 `RESPOND_OFFER`（`factionId`, `accept`）
  - 开局选项：`npcTolerance`、`npcExpansion`（`low` / `high`，标准档不写入），由 `GameDifficulty.tolerance(s)`、`expansion(s)` 读取
  - 边境局势：`static func border_threats(s) -> Array`（只读，元素含 `factionId`, `name`, `level`（`war` / `danger` / `watch`）, `reason`, `power`, `playerPower`，不含未探明国家）、`static func truce_left(s, a, b) -> int`、`static func step_border_friction(s, borders := {}) -> void`
  - 宣称与和谈：`static func claim_cost(f, kind, n) -> int`、`static func conquest_candidates(s, attacker_id, fid, index := {}) -> Array`、`static func check_claim(s, fid, kind, hex_ids: Array) -> Dictionary`、`static func fabricate_claim(...)`、`static func claimable_hexes(s, fid) -> Array`（玩家可宣称的地块，接壤在前；电脑国家可补选 `NpcNavy.conquest_coasts` 返回的近海目标）、`static func preparing_claim(s, fid) -> Dictionary`、`static func check_extend_claim(s, fid, hex_ids: Array) -> Dictionary`、`static func extend_claim(s, fid, chk) -> String`、`static func withdraw_claim_hex(s, fid, hid) -> String`（失败为空串）、`static func ready_claim(s, fid) -> Dictionary`、`static func start_war(s, attacker, defender, goal: Dictionary, play_months: int) -> Dictionary`、`static func goal_text(s, war) -> String`、`static func check_peace(s, fid, mode) -> Dictionary`、`static func make_peace(s, war, mode) -> String`、`static func apply_outcome(s, war, winner_side) -> String`
  - 月结：`static func ensure_war_records(s) -> void`、`static func step_wars_month(s, roll_fn) -> Dictionary`（`urgent`, `news`）、`static func step_vassals_month(s) -> Array`、`static func step_unrest_month(s, roll_fn) -> Array`、`static func spawn_rebels(s, overlord, hex_ids) -> Dictionary`、`static func start_independence(s, f, overlord) -> Dictionary`、`static func pacify_unrest(s, hex_id) -> Dictionary`、`static func unrest_delta(s, h, over_capacity) -> int`
- 规则要点：`FABRICATE_CLAIM`（`factionId`, `kind`, 可选 `hexIds` 1~5 块距我方领土 3 格内的非首府地块，非接壤者单块费用翻倍）花影响力，领土 2 月、附庸战 3 月就绪（附庸战须爵位序号高于对方阶位）；`EXTEND_CLAIM`（`factionId`, `hexIds`）向筹备中的领土宣称追加地块，只收每块费用，每次顺延 1 个月；`WITHDRAW_CLAIM`（`factionId`, `hexId`）逐块撤回领土宣称，不退影响力，全部撤回后宣称作废；`PRESS_CLAIM`（`factionId`）消耗就绪宣称进入 2 个月外交博弈，期间不可越境，期满 NPC 可能让步（兑现目标），否则开战；交战中攻下敌方地块只写入 `occupierId`；`PEACE_DEAL`（`factionId`, `mode` = `enforce` | `white_peace` | `concede`）按战争分数兑现、白和或认输，博弈期只能 `concede`（进攻方退让扣信誉，防守方让步即接受目标）；NPC 只与交战方作战，按性格对接壤弱邻或海路可达的其他电脑国家发难；附庸忠诚随宗主实力与好感月度涨落，归零发动独立战争；`PACIFY_UNREST`（`hexId`）花金币与影响力压低本格及相邻民怨，民怨满值的连片地块起事为新势力并发动独立战争；`DIPLOMACY_ACTION` 不再接受 `declare_war` / `make_peace`，`demand_vassal` 须爵位高于对方阶位、好感 ≥ 50 且兵力达 1.5 倍；`VASSAL_ACTION` 不再要求称帝，`integrate` 须国王起并受契约自治权限与门槛约束；`VASSAL_ACTION` 支持 `mode: "set_contract"`（及兼容别名 `"set_tribute"`）调整金币贡赋、物资征贡、进贡偏向、军事义务与自治权限，越宽松月度忠诚与好感越容易上升，收紧契约将立刻扣除忠诚与好感并压低月度增长

### 3.11 `res://scripts/engine/observer.gd` -> `class_name ObserverEngine extends RefCounted`
- 顶层可选键 `observer: true` 表示看海世界：无玩家领地与军团，`compute_player_vision` 返回全图，`dispatch_action` 只接受 `END_MONTH`
- 只读查询：`static func active(s) -> bool`、`ranking(s) -> Array`（存续国家按疆域排序，元素含 `id`, `name`, `color`, `land`, `power`）、`country(s, fid) -> Dictionary`（`faction`, `tier`, `land`, `intent`, `wars`, `allies`）
- 引擎内部：`release_player(s)`、`snapshot(s)`、`headlines(...)`、`record(s, news)`，快照返回 `{factions, sea}`，其中 `sea.targets` 按舰队记录在途封锁目标，`sea.closed` 按港口记录现有封锁。开赴封锁、封港、解围、海战和登陆等要闻写入 `chronicles[].ledger.worldChanges`。看海局战报和编年史保留最近 `HISTORY_MONTHS` 个月，追踪舰队、海盗或商船的镜头选择不写入存档。

### 3.7 `res://scripts/engine/action_preview.gd` -> `class_name ActionPreview extends RefCounted`
- 纯确定性操作前预估与月结提醒（零 SceneTree/Node/随机源依赖，不修改传入 `state`）：
  - `static func preview_building(state: Dictionary, district_id: String, building_type: String, mode: String = "build", building_id: String = "") -> Dictionary`
  - `static func preview_recruit(state: Dictionary, legion_id: String, unit_type: String, count: int) -> Dictionary`
  - `static func preview_combat(state: Dictionary, legion_id: String, target_hex_id: String, nav: Dictionary = {}) -> Dictionary`
  - `static func preview_joint_combat(state: Dictionary, legion_ids: Array, target_hex_id: String, nav: Dictionary = {}) -> Dictionary`
  - `static func collect_end_month_reminders(state: Dictionary) -> Array`

---

## 4. 服务与 UI 模块接口（`godot/scripts/services/`, `godot/scripts/map/`, `godot/scripts/ui/`, `godot/scripts/main.gd`）

### 4.1 `res://scripts/services/save_manager.gd` -> `class_name SaveManager extends RefCounted`
- 槽位白名单：`["autosave", "slot_1", "slot_2", "slot_3", "slot_4", "slot_5", "slot_6", "slot_7", "slot_8", "slot_9"]`（共 10 个槽位，`SLOTS_PER_PAGE = 5` 分两页展示）
- 存档目录：`user://saves/`，原子写入（`.tmp` -> `DirAccess.rename_absolute`），包装格式 `{ "savedAt": int, "state": GameState }`（同时兼容读取裸 `GameState`）
- 方法：`list_save_slots() -> Array`、`save_game(slot_id: String, state: Dictionary) -> Dictionary`、`load_game(slot_id: String) -> Variant`、`delete_save(slot_id: String) -> bool`、`static func page_count() -> int`、`static func slots_for_page(page_index: int) -> Array[String]`
- `load_snapshot(slot_id: String) -> Dictionary` 返回校验后的 `{savedAt, state}`，非法槽位、损坏或不兼容存档返回空字典。`load_game` 仍只返回状态或 `null`。

### 4.2 `res://scripts/services/ai_chronicler.gd` -> `class_name AiChronicler extends Node`
- 信号：`chronicle_polished(request_id: int, entry_id: String, result: Dictionary)`、`connection_tested(ok: bool, message: String)`
- 配置持久化：`user://ai_config.json` 仅保存非敏感字段（`enabled`, `baseUrl`, `model`, `styleNote`, `keyStorageMode`），**严禁写入明文 `apiKey`**
- 密钥隔离策略：默认 `"session"`（仅本次会话内存有效，退出即清除）；Windows 可选 `"os_protected"`（通过 `OS.execute_with_pipe` 调用 Windows DPAPI `DataProtectionScope.CurrentUser` 加密存放至 `user://ai_key.dpapi`）；亦支持环境变量 `BLACK_IRON_LORD_AI_API_KEY` 兜底；读取旧版含明文 `apiKey` 的配置时自动导入本次会话内存并原子重写清除磁盘明文
- 安全接口：`clear_api_key() -> Dictionary`、`get_security_meta() -> Dictionary`、`static func is_os_protected_supported() -> bool`
- 内置 `HTTPRequest`（35 秒超时），仅允许 `http://` / `https://`，调用 `/chat/completions`，异常/超时/解析失败无缝降级回离线模板，并以 `session_epoch` + `request_id` 防止跨档/重开串档。

### 4.3 `res://scripts/services/mod_manager.gd` -> `class_name ModManager extends RefCounted`
轻量本地 Mod 扫描、启停与安全覆盖钩子接口（V0.3.1 新增，零外部依赖）：
- 扫描目录：优先 `user://mods/`（可写主目录）以及可执行文件/项目同级 `mods/` 目录（只读兼容）
- 每个 Mod 子目录需含 `mod.json`：`{ "id": String, "name": String, "version": String, "author": String, "description": String, "minGameVersion": String, "hooks": Array[String] }`（允许的 hook 标签：`"lore"`, `"events"`, `"balance"`, `"ui_theme"`）
- 启停与顺序持久化：`user://mods_config.json`（`{ "enabled": Array[String], "order": Array[String] }`，原子 `.tmp` 重命名写入）
- 必须实现的实例方法（签名固定）：
  - `get_user_mods_dir() -> String`：确保 `user://mods/` 存在并返回操作系统的真实绝对路径（可直接传入 `OS.shell_open(...)` 打开）
  - `scan_mods() -> Array`：扫描所有 Mod 目录并返回标准化 Dictionary 数组，每项固定含键：`id`, `name`, `version`, `author`, `description`, `minGameVersion`, `hooks` (Array), `path` (String), `source` (`"user"` | `"local"`), `enabled` (bool), `valid` (bool), `error` (String)
  - `set_mod_enabled(mod_id: String, enabled: bool) -> Dictionary`：返回 `{ "ok": bool, "error": String, "mods": Array }`
  - `get_enabled_mods() -> Array`：返回所有 `valid == true` 且 `enabled == true` 的 Mod 字典数组
  - `create_sample_mod() -> Dictionary`：在 `user://mods/sample_iron_chronicle/` 生成完整可运行的示例 Mod（含 `mod.json`、`README.txt` 与可选 `balance_override.json`），返回 `{ "ok": bool, "path": String, "error": String, "mods": Array }`
  - `collect_active_overrides() -> Dictionary`：合并所有已启用且合法 Mod 的可选 JSON 覆盖文件（`lore_override.json` / `events_override.json` / `balance_override.json`），单个坏 JSON 仅记录在 `warnings` 中绝不崩溃，返回 `{ "lore": Dictionary, "events": Array, "balance": Dictionary, "activeModIds": Array, "warnings": Array }`
- 运行时覆盖生效契约（`main.gd` 在启动、Mod 启停切换、开局时同步调用，可随时无损重置回原版基准）：
  - `GameConstants.apply_balance_overrides(balance: Dictionary)` / `reset_balance_overrides()`：支持 `resourceMarketPrices`、`startingResources`、`seasonEffects`、`raceModifiers`、`buildingDefs`、`nodeYields`、`unitDefs`、`terrainUnitModifiers`、`stageDefs`、`taxLevels`（含类型校验、未知键告警与关键数值下限夹紧）。
  - `EventsData` 与 `res://data/events.json`：内置 30 条常规 + 12 条隐藏 + 4 条彩蛋事件统一存放于 `res://data/events.json`（顶层 JSON 数组，每项含 `"pool": "regular"|"hidden"|"easter_egg"`）；`EventsData.apply_mod_overrides(events: Array)` / `reset_mod_overrides()` 同时兼容完整 `{ "pool"?, "event": { "id", "title", "choices", ... } }` 与简写 `{ "id", "title", "body"?, "choices"? }`，按 `event.id` 替换或追加到目标事件池。
  - `WorldLore.apply_lore_overrides(lore: Dictionary)` / `reset_lore_overrides()`：支持 `raceLore`、`resourceLore`、`seasonLabels`、`monthLabels`、`stageLore`、`buildingCategoryLabels`、`continentLabels`、`terrainLabels`、`nodeLore`、`unitLore`、`relationLabels`、`factionLore`、`buildingLore`、`decreeLore`（同时兼容 UPPER_SNAKE_CASE）。

### 4.4 `res://scripts/services/user_settings.gd` -> `class_name UserSettings extends RefCounted`
- 持久化路径：`user://user_settings.json`（`.tmp` + `DirAccess.rename_absolute` 原子写入）
- 字段：`windowMode` (`"windowed"` | `"borderless"` | `"fullscreen"`), `resolution` (`"1280x720"` | `"1360x860"` | `"1600x900"` | `"1920x1080"` | `"2560x1440"` | `"3840x2160"`), `autoUiScale`（默认开启），`uiScale`（通用档 0.9、1.0、1.1、1.25、1.5，macOS 另有 1.75、2.0、2.25、2.5）, `fontSize` (`"small"` | `"normal"` | `"large"`), `masterVolume`, `bgmVolume`, `ambientVolume`, `sfxVolume` (`0.0..1.0`), `muted` (bool)
- `sidebars` 保留原有开关，`mapLabels` 默认为 false。战役用 `rightMode = "show"` 表示固定地块详情，旧值 `"hide"` 在主场景初始化时映射为关闭 `rightDetails`。
- `mapShortcuts` 在原四项键位上增补 `mapForce1` 至 `mapForce6`，按 `KEY_MASK_ALT | keycode` 编码。旧配置缺项按默认值补齐，重复键只与同一修饰键组互换。
- 方法：`static func default_settings() -> Dictionary`、`static func sanitize_settings(raw: Variant) -> Dictionary`、`load_settings() -> Dictionary`、`save_settings(raw: Dictionary) -> Dictionary`、`static func apply_display_settings(window: Window, settings: Dictionary) -> void`
- `static func apply_display_scale(window, settings) -> float`：窗口固定 1:1 输出（`content_scale_factor` 恒为 1.0），返回当前窗口的界面倍率。macOS 自动档考虑当前屏幕的 Retina 倍率，手动档与自动档均按 960 × 600 的布局基准限制放大。

### 4.4.1 界面缩放与主题（`ui_scaler.gd`、`theme_builder.gd`、`month_brief.gd`）
- `IronTheme.ui_scale` 为当前界面倍率。搭建控件时一律写 100% 基准值，`UiScaler` 在绘制前按倍率放大字号、边距、样式和最小尺寸，重复调用不会叠加。
- 自绘、`position` / `offset` 和宽度阈值用 `IronTheme.px(value)`；自绘文字用 `IronTheme.native_font_size(base)`。控件进树后再改最小尺寸用 `UiScaler.set_minimum(control, base)`；已按实际像素计算的用 `UiScaler.keep_minimum(control)`。
- 阅读区用 `IronTheme.make_paper()` 搭好内容，再调用 `IronTheme.to_paper(node)` 换成纸面配色。警告用 `IronTheme.make_alert(text, severity)`，对齐的数字用 `IronTheme.make_number()`。
- `MonthBrief.advice(state)` 返回按紧急程度排序并合并同类的月度待办，建议卡、管理页与推进确认共用。`MonthBrief.shortages(state)` 返回顶栏的紧缺物资，`MonthBrief.developments(ledger)` 提取月报和要闻共用的竣工、研究及发展消息。以上均只读。

### 4.5 `res://scripts/services/audio_manager.gd` -> `class_name AudioManager extends Node`
- 总线结构：`Master` 下动态挂载 `BGM`、`Ambient`、`SFX` 三条总线
- 资源加载优先级：`user://audio/<rel_path>`（外部热替换优先） -> `res://assets/audio/<rel_path>`（内置资源） -> 极轻量内存 PCM 兜底（短 SFX）
- 公开方法沿用 `apply_settings(settings: Dictionary)`、`set_season(season: String)`（四季键或空串）、`play_sfx(sfx_id: String)`。
- `set_music_context(context: String, cue := "", reset := false)` 接受 `DynamicScore.PLAYLISTS` 的场景键，兼容 `title`、`campaign` 和空串停播。`cue` 为短时插曲，`reset` 用于开局、读档时取消旧插曲。`music_changed(title: String)` 通知 `GameModals.set_now_playing` 更新署名页。
- `DynamicScore.context_for(state, faction_id, at_sea, reading)` 判定持续场景，`action_cue(before, after, action)` 只在战役操作成功后调用。选曲不改游戏状态或 `rngState`。

### 4.6 `res://scripts/main.gd`
- 战役从 `HexMapView.is_sea_selected()` 判断已知海格，看海从 `ObserverDesk.followed` 与 `watching_ship()` 读取视角。换月和 `focus_changed` 都会更新配乐。季节环境音由 `set_season` 独立更新。
- 启动加载 `UserSettings` 并应用显示/缩放/字号/音频设置，进入 `TitleScreen`（先展示庄严大气的主菜单入口：**开始游戏 / 看海 / 设置 / 模组** 等选项；点击「看海」只选世界与势力规则，开局或读取看海存档后进入 `ObserverDesk`（`open(state)`、`close()`、`watch(fid)`、`watch_random()`、`set_speed(index)`），此时不写自动档案；点击「开始游戏」进入「择族启封 & 历史档案」二级界面并可随时返回主菜单；点击「设置」打开全局系统设置弹窗；点击「模组」打开 Mod 管理弹窗）
- 开局/读档进入战略案台：
  - 顶部 `TopBar` 常显各项物资。点击指标发出 `council_requested(page, key)` 或 `overview_requested(tab)`，点击编年史发出 `journal_requested`。
  - `CampaignHud` 管理地图页的建议、领主之路和详情浮窗，`navigate(target)` 沿用手册跳转协议。管理页仍使用文字导航，包含领地、科技、交易所、军团与帝国。
  - `HexMapView` 通过 `attach_details_to` 和 `attach_legions_to` 将详情和编队交给浮窗。点选地块发出 `hex_selected`，点空白发出 `empty_map_clicked`。地图用 WASD、方向键或鼠标拖动平移，滚轮平滑缩放。自定义按键优先，输入框、弹窗和失焦时停止镜头移动。
  - `CampaignForces` 先列玩家未登船军团，再列玩家舰队。折叠不改变编号。`force_slot_requested(index)` 使用从零开始的下标，通过 `focus_legion` 或 `focus_fleet` 定位，不下达指令。
  - `CampaignJournal` 使用 `GameModals.show_council` 按需显示要闻、`ChroniclePanel`、`IntelligencePanel`、世界动态和财政月报。`world_history_requested` 直达世界动态，`page_changed` 通知主场景更新本次战役的未读计数。
  - `GameModals` 包含单场战报弹窗（首屏胜负/双方总损失/领地归属，展开显示兵种损失、士气变化、有效战力对比与含兵种克制在内的实际生效修正）
  - 弹窗：`EventModal`、`EndMonthConfirmModal`（推进下月前未处理事项与风险确认）、`SettingsModal`（显示与视听、按键、AI 史官、配乐署名）、`EndingModal`

### 4.7 战役引导与手册

- `LordPath.objective(state, promotion)`、`frontier(state)` 和 `practice(state, course)`、`LordManual.entries(state)`、`CouncilAdvisors.meeting(state)` 只读取状态。目标用 `page` 与可选的 `key` 打开阅读窗，或用 `tab`、`focus` 和业务对象 ID 定位现有操作页。导航不发出付费指令。
- `CouncilDesk.navigate(target)` 由主场景处理。`GameModals.show_council(build)` 与 `hide_council()` 共用弹窗层，打开时暂停高亮。地图投影来自 `HexMapView.lesson_hex_rect(id)` 和 `lesson_move_rect()`。
- `TutorialGuide.record_action(before, after, action)` 仅接收成功的行动。`checkpoint(slot, stamp)` 和 `restore(state, slot, stamp)` 将章节、操作记录和情境提示存入本机 `user://tutorial_config.json` 的 `slots`，只接受匹配的槽位及正数 `savedAt`。自动档未发生后续行动时可同步纯界面进度，手动档保留当时记录。看海不启动引导。
- `MonthBrief.change(before, after)` 返回本次月结前后的资源、人口、军力数值对，运行时保存最近一份。`MonthBrief.resource_usage(state, key, lines)` 供物资详情和产业页说明来源与用途。旧存档无需迁移。
