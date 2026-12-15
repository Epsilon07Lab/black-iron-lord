# 黑铁领主

> **当前版本：`V0.3.1`（`0.3.1`）**

一款以奇幻黑铁时代（第四纪元 1952）为背景的**蜂窝六边形地图文字模拟经营与大战略桌面游戏**，基于 **Godot 4.7.2-stable 标准版（GDScript）** 原生构建，支持独立单文件 Windows `.exe` 分发、纯离线确定性规则引擎与可选外部 OpenAI 兼容 AI 史官战报润色。

> **声明：本项目由多模型 AI 团队全流程纯 AI 协作完成**（从规则设计、跨模块契约、核心大战略引擎、世界观与事件文案、原生 2D 蜂窝六边形地图与战略 UI 到自动化回归测试均由 AI 编写与联调）。

## 参与制作的 AI 模型与分工

本项目通过 **Google Antigravity + Orca** 多模型协同工作流完成：

| 参与模型 | 调度通道 | 负责模块 |
| :--- | :--- | :--- |
| **Gemini 4 Neon (High)** | Google Antigravity（主控与子代理） | 架构设计与跨模块契约、Godot 4 工程骨架与导出预设、原生 2D 蜂窝六边形交互地图、铸铁青铜全套 UI/UX、原生存档与异步 AI 史官、联调与验收 |
| **GPT-6.3-Astra (High)** | Codex（via Orca） | Godot 4 纯 GDScript 确定性大战略引擎（双大陆地图生成、11 项资源与加工经济、8 兵种六维军团与克制、NPC 势力月度演化、五阶段与帝国治理体系）与 headless 回归测试 |
| **DeepSeek-V4.1-Flash-1214** | DeepSeek Harness（via Orca） | 黑铁时代世界观地理志、30 个月度/帝国专属事件库、15 位将领总督名录与离线皇家史官模板 |

---

## 核心特性（V0.3.1）

- **Godot 4.7.2 原生桌面体验**：告别浏览器内核与环境依赖，支持直接导出单个独立 `BlackIronLord.exe`，内置 `SystemFont` 中文铸铁青铜指挥台主题。
- **原生 2D 蜂窝六边形世界/地区双层地图**：14×16 美洲轮廓双大陆与群岛蜂窝地图，支持鼠标拖拽平移、滚轮缩放、「地区地图 ↔ 世界地图」切换与点击互动；内置 13 类差异化资源点。
- **月度回合制 + 无 AP 限制**：1 回合 = 1 个月（一年 12 个月，春夏耕种、秋季丰收、严冬不利征战与补给消耗上升）；彻底移除行动点束缚，由资源、人力与军团机动力驱动决策。
- **11 项细分资源与工业加工**：金币、粮食、木材、石料、金属、宝石、魔法材料、草药、工具、武器、古代遗物；支持锻造厂/工坊/炼金室原料加工与领地市场自由买卖。
- **向外扩张区块 + 6 槽五大类可拆改建筑**：可不断开辟新领地区块，单区块支持最多 6 座建筑（经济/工业/民生/军事/政治五大类共 18 种建筑，带解锁条件），支持升级（2/3 级）与随时拆除改建（返还 50% 木/石/金属）；民居每月稳定提供 `+5 / +9 / +14` 人口自然增长。
- **8 大兵种六维军团制与动态 NPC 势力**：完整记录每支军团的 `人数 / 攻击 / 防御 / 机动 / 士气 / 维护`，涵盖轻步兵、重步兵、枪兵、骑兵、弓弩兵、重装兵、魔法兵与种族特殊兵种 8 大克制体系及将领委任；8 大 NPC 势力每回合在六边形地图上自主扩地、调兵与交战。
- **五阶段进阶 + 完整帝国统治体系**：`庄园领主 → 地方领主 → 大公/公爵 → 国王 → 皇帝`；**建立帝国是重大纪元节点而非游戏结束**，称帝后解锁帝国枢密院、总督与地方自治、臣属国家管理、帝国级军团、5 项帝国法令与世界霸权外交。
- **离线确定性史官 + 可选外部 AI 战报润色**：默认纯离线零 API 费用运行；可在设置中配置任意 OpenAI 兼容接口（由 Godot 原生 `HTTPRequest` 直连，无 CORS 限制），实时生成黑铁时代史官战报，异常时无缝降级回离线模板。

---

## 本地运行与开发

全队统一锁定 **`Godot 4.7.2-stable` 标准版（Standard / GDScript，无需 .NET SDK）**：

1. 从官方 Release 下载 `Godot_v4.7.2-stable_win64.exe.zip`：https://github.com/godotengine/godot/releases/tag/4.7.2-stable
2. 解压至 `%LOCALAPPDATA%\Programs\Godot\4.7.2-stable\`（或设置环境变量 `GODOT_BIN`）
3. 直接双击 **`启动黑铁领主.bat`**（如已导出 `exports\BlackIronLord.exe` 会自动优先拉起独立 `.exe`），或在 Godot 编辑器中导入 `godot/project.godot` 按 `F5` 运行。

### 常用开发与验证命令

```powershell
$godot = "$env:LOCALAPPDATA\Programs\Godot\4.7.2-stable\Godot_v4.7.2-stable_win64_console.exe"

# 校验脚本并运行确定性引擎回归测试
& $godot --headless --import --path godot
& $godot --headless --path godot --script res://tests/run_engine_tests.gd

# 导出独立单文件 Windows .exe（需先安装 4.7.2 Windows 导出模板）
& $godot --headless --path godot --export-release "Windows Desktop" "../exports/BlackIronLord.exe"
```

---

## 目录结构

```text
├── godot/                    # Godot 4.7.2-stable 标准版原生工程
│   ├── project.godot         # 工程配置与版本号
│   ├── export_presets.cfg    # Windows 单文件 .exe 导出预设
│   ├── CONTRACT.md           # 跨模块接口与存档契约
│   ├── scenes/               # 主场景（main.tscn）
│   ├── scripts/              # engine/（核心规则）、content/（世界观事件）、map/（2D 六边形地图）、ui/（指挥台界面）、services/（存档与 AI 史官）
│   └── tests/                # Godot headless 确定性引擎回归测试
├── tools/                    # 发版说明与版本号一致性校验脚本
├── docs/                     # 路线图与历史归档
└── 启动黑铁领主.bat          # Windows 一键启动入口
```

---

## 项目文档

- [HANDOFF.md](./HANDOFF.md) — 开发者交接文档（运行与导出方式、模块职责、架构契约与本版技术记录）
- [docs/ROADMAP.md](./docs/ROADMAP.md) — 定位原则、版本规划与玩家向已知限制
- [docs/MODDING.md](./docs/MODDING.md) — 本地 Mod 制作与接入指南
- [CHANGELOG.md](./CHANGELOG.md) — 玩家可见更新日志
- [PRIVACY.md](./PRIVACY.md) / [SECURITY.md](./SECURITY.md) — 隐私边界与安全策略

每位协作者在本地维护自己的 AI 助手指令。Git 默认忽略 `AGENT.md`、`AGENTS.md` 和 `CLAUDE.md`，请勿强制提交。已有克隆首次同步此变更前，请把需要保留的指令文件备份到仓库外，同步后再放回原处。

---

## 开源协议

本项目基于 [MIT License](./LICENSE) 开源。
