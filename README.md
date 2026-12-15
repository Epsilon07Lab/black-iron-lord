# 黑铁领主

> **当前版本：`V0.3.0`（`0.3.0`）**

一款以奇幻黑铁时代（第四纪元 1952）为背景的**蜂窝六边形地图文字模拟经营与大战略桌面游戏**，现已完成 **Godot 4.7.2-stable 标准版（GDScript）** 原生桌面端并行迁移（同时保留 React 19 + TypeScript + Vite 桌面版以供对照验证），支持离线确定性引擎与可选外部 OpenAI 兼容 AI 史官战报润色。

> **声明：本项目由多模型 AI 团队全流程纯 AI 协作完成**（从规则重构、架构契约、核心大战略引擎、世界观与事件文案、交互式六边形地图前端 UI、桌面宿主到自动化回归测试均由 AI 编写与联调）。

## 参与制作的 AI 模型与分工

本项目通过 **Google Antigravity + Orca** 多模型协同工作流完成：

| 参与模型 | 调度通道 | 负责模块 |
| :--- | :--- | :--- |
| **Gemini 4 Neon (High)** | Google Antigravity（主控与子代理） | 需求拆解、全局 TypeScript 类型契约、Node/Electron 桌面宿主、交互式 SVG 蜂窝六边形地图与全套前端 UI/UX、联调与验收 |
| **GPT-6.3-Astra (High)** | Codex（via Orca） | 核心确定性大战略引擎（六边形世界/地区地图生成、11 项资源与加工经济、8 兵种六维军团与克制、NPC 势力月度演化、五阶段与帝国治理体系）、Vitest 确定性引擎回归测试与跨家族代码审查 |
| **DeepSeek-V4.1-Flash-1214** | DeepSeek Harness（via Orca） | 黑铁时代世界观地理志、30 个月度/帝国专属事件库、15 位将领总督名录、离线皇家史官模板与外部 AI 史官润色接口 |

---

## 核心特性（V0.3.0）

- **蜂窝六边形世界/地区双层地图**：14×16 美洲轮廓双大陆与群岛蜂窝地图（89 连通陆地格），支持「地区地图 ↔ 世界地图」切换、缩放与点击互动；内置 13 类差异化资源点（铁矿、金矿、银矿、魔晶矿、香料庄园、村庄、良田、密林、采石场、港口、要塞、古代遗迹、城镇）。
- **月度回合制 + 无 AP 限制**：1 回合 = 1 个月（一年 12 个月，春夏耕种、秋季丰收、严冬不利征战与补给消耗上升）；彻底移除行动点束缚，由资源、人力与军团机动力驱动决策。
- **11 项细分资源与工业加工**：金币、粮食、木材、石料、金属、宝石、魔法材料、草药、工具、武器、古代遗物；支持锻造厂/工坊/炼金室原料加工与领地市场自由买卖。
- **向外扩张区块 + 6 槽五大类可拆改建筑**：可不断开辟新领地区块，单区块支持最多 6 座建筑（经济/工业/民生/军事/政治五大类共 18 种建筑，带解锁条件），支持升级（2/3 级）与随时拆除改建（返还 50% 木/石/金属）；民居每月稳定提供 `+5 / +9 / +14` 人口自然增长。
- **8 大兵种六维军团制与动态 NPC 势力**：完整记录每支军团的 `人数 / 攻击 / 防御 / 机动 / 士气 / 维护`，涵盖轻步兵、重步兵、枪兵、骑兵、弓弩兵、重装兵、魔法兵与种族特殊兵种 8 大克制体系及将领委任；8 大 NPC 势力每回合在六边形地图上自主扩地、调兵与交战。
- **五阶段进阶 + 完整帝国统治体系**：`庄园领主 → 地方领主 → 大公/公爵 → 国王 → 皇帝`；**建立帝国是重大纪元节点而非游戏结束**，称帝后解锁帝国枢密院、总督与地方自治、臣属国家管理、帝国级军团、5 项帝国法令与世界霸权外交。
- **离线确定性史官 + 可选外部 AI 战报润色**：默认纯离线零 API 费用运行；可在设置中配置任意 OpenAI 兼容接口（由本地 Node 宿主代理转发，无 CORS 限制），实时生成黑铁时代史官战报，异常时无缝降级回离线模板。

---

## 本地运行与开发

### 方式一：Godot 4.7.2-stable 标准版原生桌面端（推荐）

全队统一锁定 **`Godot 4.7.2-stable` 标准版（Standard / GDScript，无需 .NET SDK）**：
- 官方下载地址：https://github.com/godotengine/godot/releases/tag/4.7.2-stable （选择 `Godot_v4.7.2-stable_win64.exe.zip`）
- 解压到 `%LOCALAPPDATA%\Programs\Godot\4.7.2-stable\`（或将可执行文件路径写入环境变量 `GODOT_BIN`）后，直接双击 **`启动黑铁领主_Godot版.bat`**，或在 Godot 编辑器中导入 `godot/project.godot` 按 `F5` 运行。

```bash
# Godot headless 引擎回归测试（不弹窗）
Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/run_engine_tests.gd
```

### 方式二：Web / Node 桌面版（V0.2 兼容基线）

需要 **Node.js 20+** 与 **pnpm**（Windows 桌面独立窗口依赖系统内置 Edge 或 Chrome）。

```bash
# 1. 安装依赖
pnpm install

# 2. 编译并启动独立无框桌面窗口（Windows/通用）
pnpm run dev:desktop

# 或在 Windows 上直接双击：启动黑铁领主.bat
```

### 常用开发命令

```bash
pnpm run dev:vite     # 启动浏览器开发预览（http://localhost:5173）
pnpm run typecheck    # 严格 TypeScript 全仓类型校验
pnpm run test         # 运行 Vitest 确定性引擎回归测试
pnpm run build        # 编译前端与 Electron 主进程
```

---

## 目录结构

```text
├── godot/          # Godot 4.7.2-stable 标准版（GDScript）原生工程
│   ├── CONTRACT.md # Godot 跨模块接口与 version=2 存档契约
│   ├── scenes/     # 主场景入口（main.tscn）
│   ├── scripts/    # 确定性引擎（engine/）、世界观与事件（content/）、2D 六边形地图（map/）、战略 UI（ui/）、存档与 AI 史官（services/）
│   └── tests/      # Godot headless 确定性引擎回归测试（含 120 个月对拍）
├── desktop/        # Node 原生桌面宿主（本地原子存档、AI 代理与无框桌面窗口启动）
├── electron/       # Electron 主进程与预加载桥接源码
├── src/
│   ├── types/      # 全局严格 TypeScript 数据契约
│   ├── engine/     # 确定性大战略规则引擎（六边形地图、经济、军事、NPC 势力、回合结算）
│   ├── content/    # 黑铁时代世界观地理志、30 个月度/帝国事件库、15 位将领与离线史官模板
│   ├── services/   # 本地多槽存档与外部 AI 史官润色服务
│   ├── components/ # 交互式六边形地图、领地建设、军团人物、帝国与外交桌面 UI
│   └── styles/     # Design Tokens 与指挥台样式表
└── tests/          # Vitest 引擎回归测试（含 120 个月长程模拟）
```

---

## 项目文档

- [HANDOFF.md](./HANDOFF.md) — 开发者交接文档（三端运行方式、双宿主契约、目录职责与技术记录）
- [docs/ROADMAP.md](./docs/ROADMAP.md) — 定位原则、版本规划与玩家向已知限制
- [CHANGELOG.md](./CHANGELOG.md) — 玩家可见更新日志
- [AGENTS.md](./AGENTS.md) — 协作者与 AI Agent 工程约定
- [PRIVACY.md](./PRIVACY.md) / [SECURITY.md](./SECURITY.md) — 隐私边界与安全策略

---

## 开源协议

本项目基于 [MIT License](./LICENSE) 开源。
