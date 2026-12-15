# 《黑铁领主》开发者交接文档

> 给新加入的协作者与 AI Agent：这份文档覆盖**项目定位、三端运行方式、代码分层、双宿主与存档契约、本地验证方法、常见坑位与本版技术记录**。
> 协作规则、版本号与发版流程见 [AGENTS.md](AGENTS.md)；后续规划与玩家向限制见 [docs/ROADMAP.md](docs/ROADMAP.md)。

---

## 1. 这是什么

《黑铁领主》（Black Iron Lord）是一款以奇幻黑铁时代（第四纪元 1952 起）为背景的**蜂窝六边形地图文字模拟经营与大战略桌面游戏**：

- **核心玩法**：1 回合 = 1 个月、无 AP 行动点限制；围绕 14×16 双大陆蜂窝六边形地图、11 项细分资源、5 大类 18 种可拆改建筑、8 大兵种六维军团、8 大动态 NPC 势力，以及从「庄园领主」到「皇帝」的五阶段帝国治理体系展开。
- **离线确定性引擎**：游戏核心规则全部在本地确定性引擎（`src/engine/`）运行，零联网即可完整游玩。
- **可选外部 AI 史官**：玩家可在设置中配置任意 OpenAI 兼容接口（`/chat/completions`）润色月度编年史战报；任何网络异常或格式错误均无缝回退到离线模板。

---

## 2. 快速开始与三端运行方式

环境要求：**Node.js 20+** 与 **pnpm**。

```bash
pnpm install
```

本项目支持三种运行方式：

| 模式 | 启动命令 | 适用场景 | 存档位置 | AI 接口调用方式 |
| :--- | :--- | :--- | :--- | :--- |
| **Node 无框桌面窗口（推荐）** | `pnpm run dev:desktop`（或双击 `启动黑铁领主.bat` → `desktop/launch-silent.vbs`） | Windows 日常游玩与桌面端联调（调用本机 Edge / Chrome `--app=` 窗口） | 项目根目录 `saves/<slotId>.json` | 本地 Node HTTP 代理（无 CORS 限制） |
| **Electron 桌面端** | `pnpm run start` / `pnpm run pack:win` | 独立桌面打包发布 | 系统 `app.getPath('userData')/saves/<slotId>.json` | Electron 主进程 `ipcMain` 代理（无 CORS 限制） |
| **浏览器开发预览** | `pnpm run dev:vite` | 快速开发 UI（`http://localhost:5173`） | 浏览器 `localStorage`（`black_iron_lord_v2_save_*`） | 浏览器直接 `fetch`（受目标 API 的 CORS 策略限制） |

---

## 3. 目录与模块职责

```text
black-iron-lord/
├── desktop/
│   ├── server.mjs               # Node 本地桌面宿主（静态托管、Token 鉴权、/api/saves、/api/ai/complete、--self-test）
│   └── launch-silent.vbs        # Windows 静默启动脚本（由 启动黑铁领主.bat 调用）
├── electron/
│   ├── main.ts                  # Electron 主进程（窗口安全配置、assertTrustedSender、saves:* 与 ai:complete IPC）
│   └── preload.ts               # contextBridge 暴露 window.ironLordAPI
├── src/
│   ├── types/game.ts            # 全局唯一类型契约（GameState、PlayerAction、Window.ironLordAPI 等）
│   ├── engine/
│   │   ├── constants.ts         # 季节、建筑、兵种、阶段、法令、种族、资源点常量表
│   │   ├── hexMap.ts            # 六边形坐标、邻接/距离与双大陆地图生成
│   │   ├── economy.ts           # 区块加成、月度预览账本与资源扣减
│   │   ├── military.ts          # 六维军团属性重算、兵种克制与战斗结算
│   │   ├── factions.ts          # NPC 势力月度自主扩地、征兵与交战演化
│   │   ├── turn.ts              # createNewGame、dispatchAction 状态机、月度结算与序列化
│   │   └── index.ts             # 引擎统一导出门面
│   ├── content/
│   │   ├── worldLore.ts         # 第四纪元世界观地理志与名称常量
│   │   ├── events.ts            # 月度/帝国事件库与酒馆将领池
│   │   └── chronicleTemplates.ts# 离线确定性皇家史官与结局尾声模板
│   ├── services/
│   │   ├── storage.ts           # 多槽存档读写门面（优先 window.ironLordAPI，降级 localStorage）
│   │   └── aiChronicler.ts      # AI 史官配置、事实锚点构建、超时控制与离线回退
│   ├── components/              # React 19 UI（六边形地图、领地、军团、外交、事件、设置、编年史等）
│   └── styles/                  # Design Tokens 与全局样式
├── tests/
│   └── engine.test.ts           # Vitest 确定性引擎回归测试（含 120 个月长程模拟）
├── tools/
│   └── check-release-notes.mjs  # CHANGELOG 与版本号一致性校验脚本
├── package.json                 # 应用版本号（version）与脚本入口
├── tsconfig.json                # 前端与测试 TS 配置
└── tsconfig.electron.json       # Electron 主进程/预加载 TS 配置
```

---

## 4. 核心架构契约

### 4.1 双桌面宿主契约（`window.ironLordAPI`）

`desktop/server.mjs` 与 `electron/main.ts` + `electron/preload.ts` 必须对前端暴露完全一致的 `window.ironLordAPI` 接口（类型声明在 `src/types/game.ts`）：

- `isElectron: true`（在 Node 桌面模式中也设为 `true`，供 `storage.ts` 与 `aiChronicler.ts` 统一走宿主代理）
- `listSaves()` / `writeSave(slotId, rawJson)` / `readSave(slotId)` / `deleteSave(slotId)`
- `completeAi(payload)`

**共同约束**：
- 存档槽位白名单固定为 `autosave`、`slot_1`、`slot_2`、`slot_3`、`slot_4`，宿主层正则校验 `SAVE_SLOT_PATTERN = /^[a-zA-Z0-9_-]{1,32}$/`。
- 写删操作必须通过 `slotWriteQueues` 按槽位串行排队，并使用 `.tmp` 临时文件 + `fs.rename` 原子落盘。
- `completeAi` 仅接受 `http://` / `https://` 地址，请求 `/chat/completions`，超时 35 秒。

### 4.2 确定性引擎契约（`src/engine/`）

- 所有玩家操作统一通过 `dispatchAction(state, action)` 执行，返回 `ActionResult { ok, state, error?, notice? }`。
- 校验失败时（`ok: false`）**不得修改原 `state`**。
- 随机数统一走状态内的线性同余 `rngState`（不可在引擎内直接调用 `Math.random()` 或依赖系统时间），保证同 `seed` 下可复现、可回归测试。

### 4.3 存档校验契约（`src/services/storage.ts`）

- 存档包装结构为 `{ savedAt: number, state: GameState }`（也兼容裸 `GameState`），读取时经 `deserializeGameState` 与必填字段校验。
- `GameState.version` 当前固定为 `2`，与 `package.json` 的应用版本号独立演化。

### 4.4 AI 史官契约（`src/services/aiChronicler.ts`）

- 发送给模型的上下文由 `buildStateAnchor(state, ledger)` 构造，明确约束模型不得编造或篡改事实锚点中的数字。
- 响应仅接受合法 JSON（`{"headline","body"}`）或 `标题：...\n正文：...` 两行结构；解析失败、超时或返回空文本时，必须回退到 `fallback` 离线文本。

---

## 5. 本地验证与正式测试命令

修改代码后按顺序执行以下检查（不要在文档中硬编码具体用例数量，以命令实际输出为准）：

```bash
# 1. 全仓严格 TypeScript 类型校验（覆盖前端 + 测试 + Electron）
pnpm run typecheck

# 2. 确定性引擎回归测试
pnpm run test

# 3. 编译前端产物与 Electron 主进程
pnpm run build

# 4. Node 桌面宿主自检（需在 build 后执行，验证本地服务与注入桥接脚本）
node desktop/server.mjs --self-test

# 5. 发版前校验 CHANGELOG 与版本号同步
node tools/check-release-notes.mjs
```

---

## 6. 已知技术坑位

1. **双宿主漂移**：仅改 `electron/main.ts` 而漏改 `desktop/server.mjs`（或反之），会导致双击 `.bat` 与 Electron 打包版行为不一致。
2. **自检依赖构建产物**：`node desktop/server.mjs --self-test` 读取 `dist/index.html`；若未先执行 `pnpm run build`（或 `build:vite`），会返回 404 导致自检失败。
3. **浏览器预览的 CORS 限制**：`pnpm run dev:vite` 下没有本地宿主代理，调用未开放浏览器跨域头的第三方 AI 接口会被浏览器拦截，属预期差异；验证 AI 联调请使用 `pnpm run dev:desktop`。
4. **存档与配置残留**：Node 桌面模式会在仓库根生成 `saves/` 与 `.desktop-profile/`（已在 `.gitignore` 忽略），提交前注意不要用 `git add -f` 误纳入。

---

## 7. 本版技术记录（0.2.0）

- **V0.2 基线**：完成 React 19 + TypeScript + Vite 前端、14×16 双大陆蜂窝六边形地图、11 项细分资源与 18 种建筑、8 兵种六维军团与 8 大 NPC 势力月度演化、五阶段帝国治理体系，以及 Node/Electron 双桌面宿主。
- **工程规范化基线**：建立 `AGENTS.md` / `CLAUDE.md` / `HANDOFF.md` / `docs/ROADMAP.md` / `CHANGELOG.md` / `PRIVACY.md` / `SECURITY.md` 文档体系，补充 `tools/check-release-notes.mjs` 校验脚本、GitHub Issue 模板与 CI 常规检查流水线。
