# 《黑铁领主》开发者交接文档

> 给新加入的协作者与 AI Agent：这份文档覆盖**项目定位、Godot 4.7.2-stable 运行与导出方式、代码分层、引擎/存档/AI 契约、本地验证方法、常见坑位与本版技术记录**。
> 本地 AI 助手配置见 [README.md](README.md#项目文档)，后续规划与玩家向限制见 [docs/ROADMAP.md](docs/ROADMAP.md)。

---

## 1. 这是什么

《黑铁领主》（Black Iron Lord）是一款基于 **Godot 4.7.2-stable 标准版（GDScript）** 打造的**蜂窝六边形地图文字模拟经营与大战略桌面游戏**：

- **核心玩法**　每回合一个月，无行动点限制。在四档六边形世界中扩建领地、发展产业、组织军团、探索行商据点并建立共同市场，从庄园领主晋升至皇帝。
- **离线确定性引擎**：核心规则全部在 `godot/scripts/engine/` 纯 GDScript 确定性引擎运行，零联网即可完整游玩。
- **可选外部 AI 史官**：玩家可在设置中配置任意 OpenAI 兼容接口（`/chat/completions`），通过 Godot 原生 `HTTPRequest` 异步润色月度编年史战报；任何网络异常、超时或格式错误均无缝回退到离线模板。

---

## 2. 快速开始与运行/导出方式

环境要求：**Godot 4.7.2-stable 标准版**（无需 `.NET SDK`，无需 Node.js 运行游戏；仅运行发版说明校验脚本需要 Node.js 20+）。

- 官方下载：https://github.com/godotengine/godot/releases/tag/4.7.2-stable （选择 `Godot_v4.7.2-stable_win64.exe.zip`）
- 推荐解压目录：`%LOCALAPPDATA%\Programs\Godot\4.7.2-stable\`（或设置环境变量 `GODOT_BIN`）

| 模式 | 启动方式 | 适用场景 | 存档位置 | AI 接口调用方式 |
| :--- | :--- | :--- | :--- | :--- |
| **独立单文件 `.exe`** | 双击 `exports/BlackIronLord.exe` 或运行 `启动黑铁领主.bat --export` | 玩家直接分发、零依赖游玩 | `user://saves/<slotId>.json` | Godot 原生 `HTTPRequest`（无 CORS 限制，35 秒超时） |
| **源码直跑 / 编辑器调试** | 双击 `启动黑铁领主.bat`，或在 Godot 4.7.2 编辑器打开 `godot/project.godot` 按 `F5` | 日常开发、修改场景与 GDScript | `user://saves/<slotId>.json` | Godot 原生 `HTTPRequest`（无 CORS 限制，35 秒超时） |

### macOS 本地验证

在仓库根目录创建 `exports/` 后，可用 `"$HOME/Applications/Godot.app/Contents/MacOS/Godot" --headless --path godot --export-pack macOS ../exports/BlackIronLord.pck` 生成资源包，再用同一引擎加 `--main-pack exports/BlackIronLord.pck` 运行。独立应用需另备 4.7.2 对应的 macOS 模板。预设选择通用架构和高清显示，关闭签名和公证。资源包通过验证不代表独立应用可以直接分发。

### 导出独立 Windows 单文件 `.exe`

安装 `Godot_v4.7.2-stable_export_templates.tpz` 中的 Windows 导出模板到 `%APPDATA%\Godot\export_templates\4.7.2.stable\` 后执行：

```powershell
& "$env:LOCALAPPDATA\Programs\Godot\4.7.2-stable\Godot_v4.7.2-stable_win64_console.exe" --headless --path godot --export-release "Windows Desktop" "../exports/BlackIronLord.exe"
```

> **主分支检查**　[Checks](.github/workflows/checks.yml) 仅在面向 `main` 的 PR 上自动运行，合入后不再重复运行。纯文档、许可声明、仓库模板或仅改 Windows 导出版权行的 PR 只做文件判断。涉及游戏代码、资源、其他导出设置或工作流时运行完整检查。在 Actions 中手动运行 Checks 仍会执行全套检查。

> **CI 自动发版**：推送 `vX.Y.Z` 格式标签后，[`.github/workflows/release.yml`](.github/workflows/release.yml) 会自动执行必要检查、导出 `BlackIronLord-vX.Y.Z-win64.exe` 与 `SHA256SUMS.txt` 并直接正式发布 GitHub Release，同时发送飞书发版通知。

---

## 3. 目录与模块职责

```text
black-iron-lord/
├── godot/
│   ├── project.godot                  # Godot 4.7.2-stable 工程配置与应用版本号（config/version）
│   ├── export_presets.cfg             # Windows 单文件和 macOS 通用应用导出预设
│   ├── CONTRACT.md                    # 跨模块 class_name、静态方法签名与 JSON 键名契约
│   ├── icon.svg                       # 应用图标
│   ├── scenes/
│   │   └── main.tscn                  # 根场景入口（挂载 res://scripts/main.gd）
│   ├── assets/
│   │   ├── textures/                  # 256×256 无缝地形/羊皮纸/迷雾/海浪贴图与 LICENSES.txt
│   │   └── audio/                     # bgm/、ambient/（四季）.ogg、sfx/*.wav 与 LICENSES.txt
│   ├── scripts/
│   │   ├── main.gd                    # 顶层场景控制器（标题页、战役指挥台、弹窗、服务调度）
│   │   ├── engine/                    # 纯确定性规则引擎（零 SceneTree/UI 依赖）
│   │   │   ├── constants.gd           # GameConstants：季节、资源、建筑、兵种、阶段、法令、种族常量
│   │   │   ├── hex_map.gd             # HexMapEngine：大小六边形棋盘、地图生成、视野与寻路
│   │   │   ├── economy.gd             # EconomyEngine：区块产出、民居人口增长、加工与月度预览账本
│   │   │   ├── military.gd            # MilitaryEngine：六维军团属性重算、兵种克制、步炮协同与战斗结算
│   │   │   ├── navy.gd                # Navy 港口、船厂、运力与逐船乘员
│   │   │   ├── naval_academy.gd       # NavalAcademy 海军学院、将领任免和战后晋级
│   │   │   ├── naval_ops.gd           # NavalOps 航线、护航、登陆和弃港
│   │   │   ├── naval_battle.gd        # NavalBattle 海上遭遇、船体损伤和战报
│   │   │   ├── naval_save.gd          # 海军存档校验和旧航次兼容
│   │   │   ├── sea_control.gd         # SeaControl 封锁、巡逻、灯塔、岸炮与舰炮
│   │   │   ├── sea_trade.gd           # SeaTrade 商路、护商、截获和货款
│   │   │   ├── piracy.gd              # Piracy 海盗巢穴、出航、选敌与清剿
│   │   │   ├── npc_navy.gd            # NpcNavy 建设军港、备舰、护港、远征与封锁
│   │   │   ├── tech.gd                # TechEngine：研究推进、研究院、识字率、学术交流与 AI 选题
│   │   │   ├── march.gd               # TurnEngine.March：跨月行军、途经点与中止条件
│   │   │   ├── commerce.gd            # 地区贸易、枢纽与共同市场
│   │   │   ├── factions.gd            # FactionsEngine：NPC 势力月度扩地、征兵与交战演化
│   │   │   ├── territory.gd           # TerritoryEngine：影响力、哨站占地、帝国容量、每格控制力与 NPC 打分扩张
│   │   │   ├── npc_brain.gd           # NpcBrain：电脑国家的方略、防御同盟、国库与遣使
│   │   │   ├── observer.gd            # ObserverEngine：看海的无玩家世界、要闻与列国榜
│   │   │   ├── war.gd                 # WarEngine：宣称与外交博弈、占领与战争分数、和谈兑现、附庸忠诚、民怨与叛乱独立
│   │   │   ├── turn_engine.gd         # TurnEngine：create_new_game、dispatch_action、序列化
│   │   │   └── action_preview.gd      # ActionPreview：建造/征兵/出征前纯确定性收益风险预估与月结提醒
│   │   ├── content/                   # 世界观、事件与离线史官模板
│   │   │   ├── world_lore.gd          # WorldLore：第四纪元世界观与各维度中文文案字典
│   │   │   ├── events_data.gd         # EventsData：酒馆人物池、月度/帝国事件库与确定性抽取
│   │   │   ├── chronicle_templates.gd # ChronicleTemplates：离线确定性皇家史官与 4 结局碑文
│   │   │   └── battle_report_lore.gd  # BattleReportLore：情报官军情与单场战报的确定性文案
│   │   ├── map/
│   │   │   ├── naval_controls.gd      # 港口、舰队和民船指令
│   │   │   ├── naval_office.gd        # 港内选船、下单、训练及任免将领
│   │   │   ├── ship_illustration.gd   # 舰种图鉴与舆图共用的舰船图形
│   │   │   ├── merchant_controls.gd   # 商船、选港、预览与护商
│   │   │   ├── naval_widgets.gd       # 海军抽屉共用控件
│   │   │   ├── naval_markers.gd       # 舰旗、舰数与任务标记
│   │   │   ├── naval_miniatures.gd    # 沙盘船模
│   │   │   └── hex_map_view.gd        # HexMapView：彩绘舆图与 3D 沙盘共用尖顶六角坐标（平移/本国近景至世界全览的连续缩放）
│   │   ├── ui/                        # 铸铁青铜与羊皮纸战略案台 UI 组件
│   │   │   ├── theme_builder.gd       # IronTheme：SystemFont 中文回退与全局 StyleBoxFlat 主题
│   │   │   ├── title_screen.gd        # TitleScreen：新开局向导与存档读取
│   │   │   ├── observer_desk.gd       # ObserverDesk：看海观战台（调速、随机看国家、要闻）
│   │   │   ├── tutorial_guide.gd      # TutorialGuide 章节、目标高亮、折叠与本机学习进度
│   │   │   ├── campaign_hud.gd        # CampaignHud 建议、晋升与地块详情浮窗
│   │   │   ├── campaign_forces.gd     # CampaignForces 军团与舰队分组定位
│   │   │   ├── campaign_journal.gd    # CampaignJournal 要闻、史卷、战报、世界动态和财政月报
│   │   │   ├── campaign_lessons.gd    # CampaignLessons 新手任务、完成条件和操作反馈
│   │   │   ├── lord_path.gd           # LordPath 晋升缺口、可见边境、建设选址和进阶实战
│   │   │   ├── council_desk.gd        # CouncilDesk 物资、月报、手册、顾问和实战共用阅读窗
│   │   │   ├── lord_manual.gd         # LordManual 规则章节、族群适用的建筑科技兵种索引
│   │   │   ├── council_advisors.gd    # CouncilAdvisors 四位教学顾问与首遇讲解
│   │   │   ├── top_bar.gd             # TopBar：年月季节、资源净值与推进下月
│   │   │   ├── territory_panel.gd     # TerritoryPanel：国库与税政、区块切换、并行施工与槽位扩建
│   │   │   ├── tech_panel.gd          # TechPanel：竖向科技树、研究队列、搜索与跳转
│   │   │   ├── exchange_panel.gd      # ExchangePanel：黑铁交易所页签（股市行情、买卖与物资商栈）
│   │   │   ├── stock_chart.gd         # StockChart：股价涨跌折线图（近 24 月走势、基准价/均价线、悬停读数）
│   │   │   ├── military_panel.gd      # MilitaryPanel：六维军团、分类征募与换装、酒馆与继承人
│   │   │   ├── empire_panel.gd        # EmpirePanel：5 阶段晋升、帝国枢密院/法令/总督/臣属与外交
│   │   │   ├── intelligence_panel.gd  # IntelligencePanel：情报官 · 本月军情（按月回看、定位与战报入口）
│   │   │   ├── chronicle_panel.gd     # ChroniclePanel 历史卷宗与月度流水
│   │   │   └── modals.gd              # GameModals：事件决断、设置（存档+AI）、单场战报、结局弹窗
│   │   └── services/
│   │       ├── save_manager.gd        # SaveManager：user://saves/ 原子落盘读写删（只读当前存档版本）
│   │       ├── ai_chronicler.gd       # AiChronicler：HTTPRequest 异步润色、事实锚点与防串档校验
│   │       ├── mod_manager.gd         # ModManager：本地 Mod 扫描、启停持久化、示例生成与安全覆盖钩子
│   │       ├── user_settings.gd       # UserSettings：user://user_settings.json 显示/缩放/字号/音量原子持久化
│   │       └── audio_manager.gd       # AudioManager：Master→BGM/Ambient/SFX 总线、四季交叉淡化与外部热替换
│   └── tests/
│       └── run_engine_tests.gd        # Godot headless 确定性引擎回归测试（含 120 个月模拟）
├── tools/
│   └── check-release-notes.mjs        # CHANGELOG 与 godot/project.godot 版本号一致性校验
├── 启动黑铁领主.bat                   # Windows 一键启动脚本，默认优先运行源码
└── docs/ROADMAP.md                    # 版本规划与玩家向限制
```

---

## 4. 核心架构契约

详细签名见 [godot/CONTRACT.md](godot/CONTRACT.md)，核心红线如下：

### 4.1 确定性引擎契约（`godot/scripts/engine/`）

- 所有玩家操作统一通过 `TurnEngine.dispatch_action(state, action)` 执行，返回 `{ "ok", "state", "error", "notice" }`。
- 校验失败时（`ok == false`）**不得修改原 `state`**；成功时先 `state.duplicate(true)` 再变更。
- 随机数统一走状态内 32 位线性同余 `rngState`（`& 0xFFFFFFFF` 掩码），严禁在引擎层调用 `randf()`/`randi()` 或系统时间。
- 玩家进攻与 NPC 月度行动在 `FactionsEngine.invade` 汇合；涉及玩家的交战/占领在此一次性快照写入 `GameState.battleReports`（纯 NPC 互打不记录，不消耗额外随机数），旧档缺失该字段时按空历史载入。

### 4.2 存档校验契约（`godot/scripts/services/save_manager.gd`）

- 存档槽位只接受 [CONTRACT.md](godot/CONTRACT.md) §4.1 中的固定白名单。列出槽位和读档共用 `TurnEngine.deserialize_save`，一次解析即可取得状态和保存时间。
- 写入采用 `.tmp` 临时文件 + `DirAccess.rename_absolute` 原子落盘，包装格式 `{ "savedAt", "state" }`（兼容裸 `GameState`）。
- `GameState.version` 以 `TurnEngine.SAVE_VERSION` 为准，只接受当前版本，与 `godot/project.godot` 的 `config/version` 独立演化。

### 4.3 AI 史官契约（`godot/scripts/services/ai_chronicler.gd`）

- 仅接受 `http://` / `https://` 地址，请求 `/chat/completions`，超时 35 秒，配置保存在 `user://ai_config.json`。
- 响应仅接受合法 JSON（`{"headline","body"}`）或 `标题：...\n正文：...` 两行结构；解析失败、超时或异常时无缝回退离线模板，且以 `session_epoch` + `request_id` 防止读档/新开局串档覆盖。

---

## 5. 本地验证与正式测试命令

修改代码后按顺序执行以下检查（不要在文档中硬编码具体用例数量，以命令实际输出为准）。测试只覆盖必要项目（核心规则、主场景加载与实际回归问题），不为低概率边缘情形专门新增测试：

```powershell
$godot = "$env:LOCALAPPDATA\Programs\Godot\4.7.2-stable\Godot_v4.7.2-stable_win64_console.exe"

# 1. 导入工程与校验全部 GDScript 全局类与语法
& $godot --headless --import --path godot

# 2. 运行确定性引擎回归测试
& $godot --headless --path godot --script res://tests/run_engine_tests.gd

# 3. 校验主场景无错加载
& $godot --headless --path godot --quit

# 4. 本地校验时传入本轮第一次进位的版本，正式推送到 GitHub 前保持不变
node tools/check-release-notes.mjs 0.17.1
```

---

## 6. 已知技术坑位

1. **首次 headless 类缓存**：全新克隆仓库后若直接跑 `--script` 而不先跑 `--headless --import`，可能提示找不到全局 `class_name`；请先执行一次 `--import` 生成 `.godot/` 本地缓存（已加入 `.gitignore`）。
2. **GDScript JSON 数字类型**：`JSON.parse_string()` 反序列化后数字为 `float`，比较、下标索引与字典整数键（如月份 `1..12`）务必显式 `int(...)`。
3. **跨小版本编辑器冲突**：团队务必统一使用 `Godot 4.7.2-stable` 标准版，避免高/低版本打开工程自动改写 `.tscn` 与 `project.godot`。
4. **导出产物与本地存档**：`exports/`、`godot/.godot/` 与 `saves/` 均在 `.gitignore` 中忽略，切勿用 `git add -f` 误提交到仓库。

---

## 7. 本版技术记录（0.17.1）

- **战役布局**　地图铺在案台下，导航、资源栏和各浮窗仅在自身范围接收鼠标。地图保留工具条、路线和图例，地块详情、军团编队挂到 `CampaignHud`，复用原有指令。管理页保留文字导航与完整待办。
- **地图操作**　`HexCanvas` 按帧处理平移、惯性和以指针为中心的连续滚轮缩放。手势缩放和程序定位保留直接控制。战役近景横向约 7.55 格，独立地图和看海沿用原取景。
- **编年史与设置**　`CampaignJournal` 通过现有阅读窗按需生成各页，单场战报关闭后返回原月份。布局和定位键沿用本机设置，未读数、建议卡位置及临时折叠状态不写战役存档。接口见 [CONTRACT.md](godot/CONTRACT.md)。
- **地图美术**　`illuminated_company.gd` 的兵种表同时决定舆图插画与沙盘兵模。`border_estates.gd` 管理地精、血族的聚落和港区图集，只在当前可见时取对应阵营的图。新增模型在 `envoys.glb`，月影风隼、煤矿与矿产节点沿用 `gilded.glb` 和 `provinces.glb` 里的原有键。模型用 Blender 5.2 制作，沿用顶点色和动态遮罩。
- **事件和图标**　`court_art.gd` 为内置事件按编号指定插画，模组可沿用分类图。新增的 `court_petitions.png` 为三列三行，`court_omens.png` 为两列三行。新图集和军力图标由 OpenAI 图像生成工具制作。`verify_campaign_relief.gd` 检查图集边界、沙盘模型和事件映射。
- **桌面验收**　`verify_map_controls_and_roster.gd` 使用路径含 `black-iron-map-controls-` 的隔离目录，可用 `BLACK_IRON_MAP_ART` 指定截图路径。搭配 `verify_regional_closeup_and_units.gd` 验证地图取景、行军和编队，`verify_lords_path.gd -- --small --large-text` 验证小窗口大字号的引导。

## 8. 历史技术记录

### 0.17.0

- **领主之路**　`LordPath` 从现有晋升条件、地块视野和开工检查生成可跳转目标。`CampaignLessons` 按实际成功的动作和战役状态判定任务，行军要发生位移。种子 42 的推荐开局沿用普通地图生成与经济规则。
- **引导与月报**　引导进度和顾问已读记录按槽位、保存时间写入独立配置。首次月报在事件决断之后打开，读档后用历史账本回顾。对外接口见 [CONTRACT.md](godot/CONTRACT.md)。
- **界面**　领地分为区块建设、产业管理、财政与人口。科研方向显示所缺前置，不自动排队。单次招募选项只影响征兵加号。手册和顾问完全离线，六条实战路线按当前战役计算完成情况。
- **桌面验收**　`verify_lords_path.gd` 使用路径含 `black-iron-lords-path-test-` 的全新隔离用户目录。可在 `--` 后加 `--small --large-text` 验证小窗口与大字号，加 `--shots` 把过程截图存入隔离的 `user://`。

- **四灵差事**　`CharacterInteractions.mission_cooldown_left` 供引擎和内庭按钮共用，`four_spirit_status` 供名册、召见和过载判定共用。按成功派差的到期回合计算本月点名数，不在月结中递减计数。商路套利单独计时，圆桌和散热不占点名次数。
- **人物与存档**　四灵与小凛沿用事件招募、人物互动及独立头像路径。四灵存档字段和旧档处理见 [CONTRACT.md](godot/CONTRACT.md)。`run_engine_tests.gd` 的人物互动用例覆盖同月并行、错月恢复、散热、失败不扣费和读档。

### 0.16.3

- **场景判定**　`dynamic_score.gd` 只读战役状态。终局和特定事件优先，其后依次看本国交战、远航、编年史、寒冬和族群。看海按正在关注的国家和船只选曲。战役只检查本次成功操作新增的战报。配乐使用独立随机数，不写入存档。
- **播放与替换**　`audio_manager.gd` 按需载入 MP3，双播放器交叉淡化，淡出后释放录音。首次进入场景先播代表曲，余曲随机轮播。经营、阅读和探索能接续被打断的进度，切档时清空。加冕、设宴和战后插曲结束后按最新场景选曲。原主题曲、四季环境音和短音效保留，覆盖规则见[音频清单](godot/assets/audio/LICENSES.txt)。
- **署名与打包**　「设置 → 配乐署名」从曲目表读取曲名和来源，监听 `music_changed` 更新当前曲目。Windows 和 macOS 预设随包带上音频清单。MP3 采用独立的 CC BY 4.0 许可。
- **验证**　用 `--headless --path godot --script res://tests/run_dynamic_score_tests.gd` 检查场景优先级、随机轮播和音频资源。隔离目录实窗运行 `verify_system_menu.gd` 检查署名入口与链接，`verify_observer_mode.gd` 检查看海、换国和读档。

### 0.16.2

- **海图排版**　`sea_chart_layout.gd` 仅从世界种子、海陆形状、纬度和群岛标记分配图样。`illuminated_sea.gd` 缓存落点，再按已探索水域、实时船位和航线决定可见范围。海图不消耗 `rngState`，不改海军规则或存档。
- **图集与动效**　`sea_chart_art.gd` 和 `sea_chart_lore.gd` 共用图样编号。四张 `tide_*.png` 用于新增海兽、生灵和海景，旧图从 `maritime.png` 取。近景动效由 `sea_chart_motion.gd` 单独重绘，开关随地图界面保留。
- **见闻**　`sea_chart_book.gd` 从已探明海格按图样去重，复用兵种图鉴弹窗。定位只移动镜头，沿用返回原视角按钮。独立画布层显式指定中文字体，Mac 加入简体后备字形。
- **验证**　实窗运行 `verify_sea_chart.gd`，在 `--` 后可传截图目录。设 `BLACK_IRON_CHART_RETINA=1` 检查 2560 × 1440、200% 的布局。用种子 75 的小型战役检查海马和迷雾，超大看海检查传说、航线避让和定位。

### 0.16.1

- **高清屏**　造船厂插画、建筑图标和兵种头像按基准尺寸交给 UiScaler。图鉴弹窗复用时通过 UiScaler.set_minimum 更新宽度。
- **海图**　同格船只纵向排列时，间距跟随旗标实际倍率。Mac 舰队说明提供点选与辅助点按两条路径。
- **验证**　用隔离的 HOME 运行 verify_native_qhd_ui.gd 和 verify_regional_closeup_and_units.gd，目录名分别包含 black-iron-qhd-test- 和 black-iron-regional-test-。实窗运行 verify_naval_map.gd 时设置 BLACK_IRON_NAVAL_RETINA=1 可在 2560 × 1440、200% 下检查船厂和远景护航旗标。

### 0.16.0

- **官道与地貌**　`RoadNetwork.build` 仍负责选线。政治图和地形图在乡径与山林之间绘制 `RoadArt`，`road_ink.gdshader` 按世界坐标采样纸纹、路肩、车辙和栈板。专题层另画细线。山林、田景与驿站按格内曲线留出通道，沙盘沿用这些落点。远近景共用路网，缩放和平移验证见 `verify_map_zoom_batches.gd`。
- **领地与沙盘**　`illuminated_districts.gd` 为舆图区块、建筑槽和蓝图共用取图区域，`district_levels` 与 `district_models` 按地块和槽位对齐。沙盘从 Blender 导出的 `admiralty.glb` 读取常规舰船和海防设施，`provinces.glb` 提供族群建筑、聚落、矿藏、马场、哨站及升级饰件。按当前归属和已投产等级布景，普通哨站与殖民队分开显示。
- **二维插画**　`illuminated_company.gd` 供军团和兵种图鉴共用，魔像和两种飞艇沿用跨族共用造型。`greyfir_landscape.gd` 从 `prospects.png` 选取节点、战略产地、特殊地貌、盗巢与哨站，后两项仅在实时可见时显示。新透明图集与人物场景画均由 OpenAI 图像生成工具制作。
- **人物与界面**　`court_art.gd` 按具名人物、种族、职务或海军专长选择肖像，事件与战报按主题选景，顶栏与科技树按键取图。图集索引仅供显示，不写存档。建筑和兵种覆盖见 `verify_campaign_relief.gd`，科技图标见 `verify_tech_tree.gd`。
- **舰船美术**　船厂和舆图共用 `ship_illustration.gd` 中的取图区域。`assets/illuminated/fleet_sails.png` 和 `fleet_iron.png` 为 OpenAI 图像生成工具制作的透明图集，包含 14 种军舰、民船、商船和两种海盗船。`NavalMarkers.appearance` 仅为海盗船选择黑帆外观，沙盘加载 Blender 制作的 `assets/greyfir/pirates.glb`，战斗与存档仍使用原舰种。
- **地图缩放**　军团和行旅插画跟随政治、地形图的细节分级。全图、远景和专题层的紧凑军团标记不再载入旧棋座。战役与看海的跨级缩放见 `verify_map_zoom_batches.gd`。
- **四族兵模**　沙盘在载入 `gilded.glb` 时一同载入 `assets/greyfir/retinues.glb`。新增的 41 个网格按 `unit_<兵种>_<种族>` 命名，沿用原有的顶点色、材质编码、旗帜权重和金座。查看战役和看海时均由 `relief_layout.gd` 选择模型。`verify_campaign_relief.gd` 按四族兵种表检查陆上和海上造型。
- **造船与运输**　军用航线改由独立舰队执行。港内装载先保留已有乘员的位置，空舱不足时才在本队内重排。单个骑兵、火炮或其他单位不能跨船拆分。沉船直接按该船货单扣兵，抢滩受损后只从原货单减员。字段与指令见[海军契约](godot/CONTRACT.md#港口舰队与运输)。
- **战斗与外交**　入海按岸炮、指定突围目标、巡逻与同格交战、留场舰队截击民船的顺序结算。巡逻主动出击和单座岸炮各每月最多一次。战败、停战、任务失效后清理封锁。外交博弈转入战争或附庸参战时复查同格接触。港口失守优先撤至相邻安全海格，陆地败军无法凭空渡海。
- **商路与海防**　每条航线管理一艘往返商船。同格护商舰随船移动，在外国港外接应。商船在海上只提供本格视野。货款和战利品按实际发生入库，月报汇总，跨月续航收益记在新月。封锁同步影响地区贸易、殖民队和跨海补给。备选港仍与本土连通时保留基础损耗。规则和动作见[海上霸权契约](godot/CONTRACT.md#海上霸权)。
- **黑铁巨舰**　造价、工期、运力和解锁条件统一查 `Navy.SHIPS`。舆图与沙盘共用代表舰选择逻辑。海军将领只从舰队引用，战后按实际指挥关系结算经验。补给跟船走，火攻在远射前执行，战术和损失写入海战经过。培养、改编、科技与存档字段见[黑铁巨舰契约](godot/CONTRACT.md#黑铁巨舰)。
- **电脑国家**　沿用国库预算抽象建材支出，船期、维护、载荷和行动与玩家共用规则。远程任务优先补给，封锁和突围可预备火攻，商路只单独拆出常规战舰。看海选中舰队可查看舰种、将领和补给。小地图种子 110、高扩张意愿可观察海战，种子 17 同一配置可观察破浪舰和幽灵舰。
- **存读档**　沿用 v6。缺少海军字段的旧档补空舰队、订单和将领名册，海上旧军团保留一次靠岸机会，旧民船继续原航次。早期存档补空商路，按地形布置海盗巢穴，保留在途部队与随机数状态。读档同时检查货单、战报、任务互斥、商路、将领归属、火攻编队和补给余量。
- **验证**　完整回归见第 5 节。海军可运行 `run_navy_tests.gd`、`run_naval_ops_tests.gd`、`run_npc_navy_tests.gd`、`run_sea_control_tests.gd`、`run_piracy_tests.gd`、`run_sea_trade_tests.gd`、`run_dreadnought_tests.gd`、`run_dreadnought_battle_tests.gd` 和 `run_npc_dreadnought_tests.gd`。实窗运行 `verify_naval_map.gd`、`verify_sea_control_map.gd` 与 `verify_dreadnought_map.gd`，可在 `--` 后传入截图目录。科技树用 `verify_tech_tree.gd` 验证。固定种子回放包含舰队、将领与商路。正常开局试用步骤见 [README](README.md#试用黑铁巨舰)。

### 0.15.0

- **图集与海岸**　`assets/illuminated/` 的山岭、林木、聚落、海图、兵模、农田、行旅、庄园与四季插画由 OpenAI 图像生成工具制作，采用 4 × 4 透明图集，角花为 2 × 2。`greyfir_atlas.gd` 分别以 11、12 编码海洋和未知格。海岸与浪线随世界移动，角花固定在地图边缘。`illuminated_sea.gd` 只在周围一圈均为已知且无可见驻军的水域布置大图案。
- **田野与乡径**　地形纹理的 B、A 通道记录耕地权重和邻近已知聚落的农田。`greyfir_ground.gdshader` 按世界坐标绘制条田、垄线与木栏。`country_lanes.gd` 在已知陆地上搜索最多三步，去重后绘制小径和村舍，沿用官道的通行与补给规则。
- **四季布景**　`greyfir_landscape.gd` 缓存相邻地形，沿山脊和林缘布置岩峰、草坡和林木。轴坐标和种子按模 13 分配十二种田景和一个建筑组，揭雾和换季保持田景位置。官道和可见单位所在格缩小主景，秋季按田景分配收割人物。两种视角共用山林与田景落点。
- **军团与行旅**　`illuminated_company.gd` 优先展示已选军团，同优先级取人数最多者，主力兵种按人数和 `UNIT_TYPES` 顺序判定。沙盘与插画共用兵种选择，沙盘分开摆放同格军团，按种族和所属阵营选择造型和旗色。斥候、行商与殖民队在远景和专题层保留原标记。
- **立体模型**　`assets/greyfir/gilded.glb` 收录 Blender 制作的军团、行旅、聚落、区块建筑、山林与农田模型。网格名对应 `relief_layout.gd` 的布景键。顶点色保存颜料，UV 两个分量分别编码材质类别与动态权重，`gilded_pigment.gdshader` 读取实例旗色和季节。`relief_stage.gd` 按实时视野缓存落点，同类网格合并为 MultiMesh。布景不消耗战役随机数，不写入存档。
- **看海视角**　`ObserverDesk` 和战役共用 `HexMapView` 的舆图、兵模与沙盘。看海用 Shift+1/2 切换视角，1–5 调速，Home 返回全图。近景换国保持沙盘并对准首都。全视野跳过雾图，沙盘完全展开后隐藏平面山林。地表、插画和立体模型共用 `relief_lens.gd` 的渐变半径。
- **战争迷雾与国色**　`war_fog.gd` 按探索和视野变化缓存世界坐标雾图，只向着色器传入格子存在、已探索与清晰三个标志。已知行商据点沿用常亮规则。地表仅对已知格混合地形、岸线与政治着色。专题图保留格心色，三格在共享顶点混色。雾层位于地表与行动提示之间，不参与视野计算。
- **验证**　窗口运行 `verify_campaign_relief.gd` 检查模型覆盖、雾层过渡、海图、田界、季节、兵模与视角切换。`verify_observer_mode.gd` 覆盖全视野、调速、近景换国和存读档。`verify_map_zoom_batches.gd`、`verify_regional_closeup_and_units.gd` 与 `verify_map_controls_and_roster.gd` 覆盖缩放、图层和军团操作。官道规则另见 `run_road_network_tests.gd`。

### 0.14.1

- **战役布景**　`greyfir_landscape.gd` 以战役种子和轴坐标初始化局部随机序列，连续噪声控制疏密。山脊走向只依赖已探索的相邻山地与丘陵。镜头变换复用布景，视野变化时更新缓存。
- **彩绘插画**　`assets/greyfir/` 下的 woodland、heights、meadow 是使用 OpenAI 图像生成工具制作的透明图集，每张 6 列 4 行。底图保留相邻地表混合，插画按图集合批，随云缘淡出。雾中的已探索地块保留插画。
- **立体沙盘**　`relief_stage.gd` 按视口和实时视野组织 MultiMesh，复用山林落点，并从山峰派生岩峰和草坡。磨坊网格排除了远处的孤立树干。视角和装饰均不写入 v6 存档。
- **验证**　用有窗口的 Godot 运行 `res://tests/verify_campaign_relief.gd` 与 `res://tests/verify_map_zoom_batches.gd`，检查视野、山林一致性、图层、军团和缩放。

### 0.14.0

- **彩绘地表**　战役政治与地形图层使用 Greyfir 的原图取样。灰杉河谷的固定布局不参与世界生成。灰杉地表着色器根据世界坐标混合相邻三个格心的纹理，未知格不提供地形数据。道路、海岸、疆界和战争迷雾仍由战役绘制。
- **地图投影**　`HexCanvas._projection` 同时用于合批、反向选格和正交相机。镜头参考倍率根据可用区域计算，过渡时围绕缩放锚点补偿平移。看海保留原镜头与速度键。
- **模型与军团**　`assets/greyfir/miniatures.glb` 从制作组灰杉河谷演示的模型拆出单树、山峰、城镇、磨坊和四种兵棋。按地形、节点、实时视野和驻军更新，兵棋外观区分我方与非我方及弓手占多数的军团。专题图层保持原着色。
- **验证**　使用有窗口的 Godot 运行 `res://tests/verify_campaign_relief.gd` 检查超大地图、反向缩放、图层、视野、军团位置与状态不变性。继续用 `verify_map_zoom_batches.gd` 验证同一镜头下的缓存一致性。
- **兼容性**　沿用 v6 存档，镜头与显示开关不写入战役。没有增加插件或运行时外部文件。

### 0.13.2

- **地图刷新**　收到游戏状态或切换图层时，`HexMapView._refresh_all` 重建导航索引、视野与地表。选格和编组只调用 `_refresh_selection`，复用控制力结果和军团列表，仅同步勾选与高亮。即使字典引用没变，外部修改地图后也须调用 `update_view`。
- **迷雾与寻路**　行动范围只将当前可见的敌军与守备列为攻击目标，进入迷雾时仍按实际敌情判定伏击。斥候用一次搜索得到消耗和前驱表，悬停直接回溯。行军预览复用当前视野，沿路揭图按坐标索引查询。单军团与联军预览共用战斗推演，保留各自的编成与战损重算规则。
- **贸易**　`EconomyEngine.settle_auto_trades` 按物资顺序执行委托。预估只复制资源、市场和商栈用量，先计入经营净额，再按相同规则试算。
- **月结与指令**　无跨月命令时跳过自动行军及其后的重复刷新。领地、斥候、市场、股票和公司指令从 `_act` 分出，仍由 `dispatch_action` 统一复制状态、校验和刷新。
- **兼容性**　沿用 v6 存档。教程仍读取旧配置的 `completed`，开局默认值沿用有无存档的判断。未使用的旧配置字段无需迁移。

### 0.13.1

- **触控板**　macOS 的地图使用 `InputEventMagnifyGesture` 和 `InputEventPanGesture`。科技树接收双指平移。普通列表沿用 `ScrollContainer`，避免重复滚动。
- **Retina**　根据窗口所在屏幕计算自动倍率，保留原生像素输出。手动档位和窗口空间限制见 [UserSettings 契约](godot/CONTRACT.md)。在 macOS 上验证时，可将 `HOME` 指向临时目录隔离用户数据。
- **兼容性**　沿用 v6 存档和现有设置字段。Windows 导出预设只同步文件和产品版本号。

### 0.13.0

- **渡海建据点**　`TerritoryEngine.step_npc_expansion` 在陆上没有候选地时改用 `overseas_site` 选址，海路长度由 `sea_reach` 从本国海岸逐格推算。加价、工期与选址扣分见 `NPC_SEA_*` 常量。只选无守军的海岸，登陆后沿用原有的相邻扩张。
- **外岛远征**　方略为扩张的王国与帝国每 `NPC_SEA_VENTURE_EVERY` 个月有一段远征期，期间暂停就近占地以积攒影响力，只去 `zone` 为 `islands` 且尚未立足的外岛。
- **渡海调防**　`FactionsEngine._ferries` 在领土不连通时生成各片之间的航线，`_seek` 把它当作相邻格。每次渡海用一个月并花 `PORT_TRANSFER_GOLD_COST`，只能在本国实控海岸间往来，不能直接登陆他国。
- **攒钱**　`budget.saving` 是本月为据点预留的金币，和平时征兵与换装不得动用。`budget` 只在月结内传递，不进存档。
- **未做**　宣战与边境仍只认陆地相邻，隔海不会开战。道路对电脑国家仍无作用。
- **存档**　沿用 v6。120 个月回放校验值已随电脑国家行为更新。

### 0.12.0

- **行军途经点**　`PLAN_MARCH` 接受 `viaHexIds`，`MarchEngine._route` 把各段拼成一条不重复经过任何格子的 `march`，不新增存档字段。月末位置与预计抵达时间同源，只供显示。
- **返回视角**　从面板跳到地图用 `HexMapView.locate_hex`，它会记下原视角。地图内部移动镜头仍用 `focus_hex`。目标移出画面、复位、读档或新开局时清除返回点。
- **宣称**　新增 `EXTEND_CLAIM` 与 `WITHDRAW_CLAIM`，指令共 66 种。追加只收单块费用并顺延 1 个月，撤回不退影响力。非接壤宣称只对玩家开放，电脑国家的索地范围不变。
- **原生缩放**　`content_scale_factor` 固定为 1，`UiScaler` 按 `IronTheme.ui_scale` 放大字号、边距和最小尺寸。界面代码只写 100% 时的数值，自绘与位置用 `IronTheme.px()`，改已显示控件的最小尺寸用 `UiScaler.set_minimum()`。
- **地图标记**　画布内有像素上下限的标记和文字用 `_mark_px`、`_text_px`，新增标记时沿用，否则在 2K、4K 下偏小。描边线宽与地块悬停卡宽度尚未随倍率放大。
- **本月建议**　`MonthBrief` 汇总并排序待办，左栏与推进确认共用。
- **存档**　沿用 v6。
- **验证**　主场景加载时会把窗口居中，模拟点击的界面测试须在其后移出屏幕，否则真实鼠标会打断点击。

### 0.11.1

- **地图合批**　`HexCanvas._build_batches` 把静态地图按世界坐标合成三角形与描边批次，平移时复用。外观输入汇总为 `_refresh_all` 里的 `batch_sig`，新增影响地图外观的字段时要一并加入，否则画面不更新。
- **缩放分档**　`_batch_tiers` 按 `ATLAS_DETAIL_ZOOM` 分远景、近景各存一套，首次用到才建立。合批里不要写入当时的 `zoom_level`：线宽由 `_stroke_width` 在绘制时换算，国界内缩由 `_sync_borders` 随缩放重算。
- **可见范围**　描边按 `STROKE_CHUNK` 分块，`_draw_strokes` 只提交镜头内的块，再按样式合并。抗锯齿线段的顶点开销远高于填充，新增线条时沿用 `StrokeBatch2D`。
- **描边与叠放**　描边先换算到屏幕坐标再画，不要套用缩放变换，否则羽化边缘随缩放变宽，近景线条发糊。同类图形合批后按批次叠放，雪顶、地块高光、袭警标记因此各自单独成批或排队，画在轮廓线或迷雾之上。
- **官道走向**　`RoadNetwork.build` 只供显示，不影响行军与运力。相邻官道格之间若有不超过 4 段的更优绕行，就省去直连，成片修路才不会画成三角网。权重只由地块坐标和类型决定，新修一格时旧路不会乱跳。
- **官道绘制**　`RoadArt.paint` 把路段写入 `roads` 与 `stroke_roads` 两个批次，紧接 `stroke_common` 绘制，在迷雾、国界、地名和棋子之下。普通断头路在格心前淡出，孤立一格画一小段。有官道的山地格由 `_landmark_road_shift` 让开山体，迷雾改铺满整格。三角形批次不做可见范围裁剪，增加路面细节会拖慢所有缩放档位，150 格官道时重建约多 15 至 30 毫秒。
- **看海月结**　`_observer_month` 末尾改用 `_refresh_observer`，只刷新各国推演要用的字段。
- **验证**　`tests/verify_map_zoom_batches.gd` 对比缩放、平移后的画面与强制重建的画面，须在有窗口的环境运行。`tests/run_road_network_tests.gd` 覆盖官道走向规则，可无窗口运行。

### 0.11.0

- **看海月结**　`create_new_game` 收到 `config.observer` 后，由 `ObserverEngine.release_player` 清掉玩家领地、军团和关系，写入 `observer: true`。`END_MONTH` 改走 `TurnEngine._observer_month`，只推演各国，次序与 `_month` 一致。改动玩家月结的次序时要同步两处。其他指令一律拒绝。
- **观战台**　`ObserverDesk` 自带一份 `HexMapView`，与指挥台互斥显示。月结在 `WorkerThreadPool` 计算，同时最多一个任务，换档和退出时先等它结束。
- **重绘**　超大地图整张重画约需 140 毫秒，所以极速推演时地图最多每 `MAP_SECONDS` 画一次，日期和榜单仍逐月更新。
- **存档**　沿用 v6，`observer` 可缺省，不是 `true` 时读档丢弃。看海不写自动档案，以免覆盖战役。编年史最多留 `ObserverEngine.HISTORY_MONTHS` 条。
- **验证**　`tests/run_observer_tests.gd` 覆盖规则，`tests/verify_observer_mode.gd` 覆盖界面流程，后者须用目录名含 `black-iron-observer-` 的全新 `APPDATA`。普通战役 40 个月的状态与 0.10.4 逐字节一致。

### 0.10.4

- **决策模块**　`NpcBrain.step_month`（`npc_brain.gd`）在 `step_factions_month` 之前运行，只决定意图，占地、宣战、行军仍由 territory、war、factions 执行。方略写入 `factions[].plan`，按 `NPC_GOAL_TASTE` 性格权重打分，每 `NPC_PLAN_EVERY` 个月或对手失效时重估，不用随机数。
- **防御同盟**　`factions[].pacts` 双方各记一份。开战时 `start_war` 把盟友写入 `war.allies`，`side_ids` 据此让盟友加入守方，敌对关系、战争分数、停战和占领归还都随之生效。与敌方盟友的战争须向主导国议和。
- **国库**　先留 `NPC_TREASURY_FLOOR` 和晋升费用，余款筑防（己方地块的 `garrisonPower`，易主时清零）或提升 `development`。
- **遣使**　`npcOffers` 同时最多一份，`RESPOND_OFFER` 答复。指令共 64 种。
- **开局选项**　`npcTolerance` 与 `npcExpansion`，标准档不写入存档，数值见 `GameDifficulty.TOLERANCE` 和 `EXPANSION`。
- **行军**　`_seek` 用半径 2 格内友军合力判断能否进攻。集结地块由 `_border_posts` 一次算出，不要改回逐军团搜索边境，否则月结明显变慢。
- **存档**　沿用 v6，新字段都可缺省，损坏时由 `NpcBrain.clean_saved` 丢弃。
- **验证**　`tests/run_npc_brain_tests.gd` 覆盖以上规则。标准档 8 局各 120 个月，每局 2 至 10 场战争，无国家灭亡。`simulate_world.gd` 可在月数后加容忍度和扩张意愿两个参数。

```powershell
& $godot --headless --path godot --script res://tests/simulate_world.gd -- human 1 large 120 standard high
```

### 0.10.3

- **晋升与扩张**　`TerritoryEngine.step_npc_promotion` 按 `NPC_PROMOTION` 检查疆域、兵力、国库和年代，写入 `tierSince`。候选地加上 `NPC_FRONTIER_PULL` 边境引力，在建哨站计入疆域上限。好战国家按 `NPC_WAR_INFLUENCE_RESERVE` 留出索地用的影响力。
- **宣战**　`WarEngine.claim_block` 是唯一的索地条件判断，`_npc_declare` 与界面用的 `border_threats` 共用。兵力门槛 `NPC_WAR_POWER_RATIO` 按性格区分，因为各国兵力常顶到同一上限。停战记在 `factions[].truces`，只约束电脑国家。
- **月结**　`FactionsEngine` 按需计算邻格，地块按所有者分组，区块加成只算一次。纯重构阶段逐月比对 540 次，状态与旧版一致。
- **存档**　沿用 v6，`truces` 与 `tierSince` 缺失时按没有处理。
- **平衡工具**　`tests/simulate_world.gd` 每个进程模拟一局，可并行多个种子。调整后 8 局各 120 个月，每局 3 至 8 场战争，无国家灭亡。边境摩擦每月 1 点，不设防的玩家与好战国家接壤后约 4 至 5 年首次被索地。`tests/run_npc_dynamics_tests.gd` 覆盖上述规则。

### 0.10.2

- **科技树输入**　TechPanel 区分左键单击和拖动。拖动画布时可同时改变横纵位置，松手不触发卡片或按钮的点击操作。滚轮只改变纵向位置。
- **布局**　拉大科技卡片间距，平移范围限于中央科技树。顶部研究队列、分类、搜索框与底部详情保持固定。

### 0.10.1

- **施工**　TurnEngine.construction_power 和 construction_cost 统一计算全国余额、恢复、上限及工程耗点。区块可并行开工，同一座在建建筑不能重复升级。领地、枢密院入口和月末提示共用引擎限制。
- **存档**　继续使用 v6。缺少 constructionPower 时补当前爵位一个月的额度，移除旧 startedTurn，保留在建项目。玩家 tech.queues 可选，各科最多预排五项。
- **科研**　60 项科技沿用三级研究院。TechEngine 按学科并行研究，月初统一定价，结余只分配一次。月初与结算后选取各科首个可研项目，月末接续的项目下月计点。规划超限时整条退回，取消保留进度。电脑国家仍逐项研究。
- **平衡**　新增科技效果由 TechEngine.bonus 汇总，产业配方走 EconomyEngine.tech_recipe，兵种攻防和军粮按军团所属国计算。爵位是建造力恢复量的唯一来源。试算假设见 [科技树设计](docs/TECH_TREE.md)。
- **征兵**　MilitaryEngine.unit_limit 按未被占领的区块及投产等级累加。全国现役人数包含外出军团，超额时保留现役，暂停新增。旧靶场沿用原槽位和等级，普通骑兵需另建马厩。
- **建筑与地图**　政治建筑、酒馆与研究院共用全国限建检查。原有重复建筑保留。新局在近郊采石场设置煤层，原地图沿用已有矿藏。
- **经济与读档**　沿用 v6。读入含宝石的旧档时按原基准价折现，清理订单、货栈记录和旧市场生产计划，待处理事件改用魔晶原石。
- **桌面界面**　合入 #32 的 2K 字体、Esc 系统菜单与 Style B 图标，军团页显示全国名额。TechPanel 加大卡片间距，滚动区域支持从搜索结果、研究队列和前置链接定位选中项。

### 0.9.0

- **研究**　`TechEngine` 负责研究推进、总院等级、识字率、学术交流和 AI 选题。建造和招募统一用 `missing_tech` 判断解锁，规则见 [科技树设计](docs/TECH_TREE.md)。
- **兵种**　通用兵种共用基础数值，种族只提供名称、增减益和缺失名单，见 [四族兵种表](docs/RACE_UNITS.md)。AI 与玩家受同样的科技限制。
- **战斗与维护**　火炮掩护、伤亡权重和交战组织度损失在 `MilitaryEngine` 结算。装备消耗记入月度账本，AI 没有物资库存，按市价一半折成金币支付。
- **存档**　格式升到 v6 并删除旧迁移代码。旧档在列表中标明无法读取，文件保留。
- **界面**　`IronTheme` 统一收敛描边、标签和禁用按钮，最小字号 11。`TechPanel` 按层级和连线深度排布节点。征兵区每行只留名称、攻防、人数和加减号。自动贸易改用下拉框。
- **新手引导**　前 7 步走完第一个月，后 6 步为进阶内容。招募步骤在单次招募 5 人以上时达成，由 `on_action_succeeded` 的 `count` 参数判断。
- **验证**　运行引擎回归和全部界面检查，新增 `verify_tech_tree.gd` 覆盖科技树布局、搜索与跳转。用隔离数据目录验证源码和 Windows 导出程序启动。

### 0.8.1

- **交互优化**　战役地图统一使用完整地块集，镜头从本国庄园近景连续缩放到世界全景。按实际地块边界和侧栏之间的可用区域计算缩放下限，兼容没有 `worldRadius` 的旧档。
- **选择与定位**　普通点选仅更新选中地块。军团、军情和宣称定位通过 `focus_hex` 居中并拉近目标。复位和缩放沿用玩家的自定义按键。
- **行军与商路**　路线预览与执行共用通行判定，月度结算按确认的路线逐步推进，手动移动会解除原计划。交易所仅在所有候选商路失败时诊断断点。月末弹窗、侧栏建议和下一支军团共用待命判定。
- **殖民地发展**　殖民队与在建据点接入视野、月结和存档校验，沿用 v4 兼容字段。殖民港支持海运、组建舰队及港口调遣。飞地判定供产出、控制力、商路和地块详情共用，规则见 [疆域契约](godot/CONTRACT.md)。
- **首次引导**　标题页根据全部可读存档（含自动档）设置教程默认值，允许手动覆盖。教程增加可跳过的殖民步骤。
- **验证**　用 `verify_regional_closeup_and_units.gd` 验证滚轮缩放、边缘地块点选、窗口适配和殖民队操作，用 `verify_map_controls_and_roster.gd` 验证提醒跳转、工具栏、复位与自定义按键，另用 `verify_trade_blocks.gd` 检查商路诊断。

### 0.8.0

- **领地与产业**　区块分别记录当月开工名额和扩建槽位。加工厂按分配优先级和库存目标运转，产业总览推演未来十二个月的原料短缺。
- **市场**　贸易中心连接国家市场和单格中立行商。现货、定价合同及月末订单共用路线运力。贸易联盟由创建国主导，成员各自结算库存和财政。
- **开局与存档**　留空进入开局页或清空输入时生成预览种子，改变世界尺寸时沿用。存档分两页，每页五槽，沿用原有槽位编号并增加 slot_5 至 slot_9。
- **验证与交付**　运行引擎回归、verify_opening_window_scale.gd、verify_map_controls_and_roster.gd，并用启动脚本分别验证源码和 Windows 导出。每轮开发按[开发收尾约定](docs/DEVELOPMENT_0_8.md#开发收尾约定)同步版本，只留最新版。

### 0.7.3

- **地图与存档**：新世界按轴坐标的六边形半径生成，`worldRadius` 写入新档；读取旧档不重建地块。新版本种子在本版本内保持确定，预览与实际开局共用生成器。
- **显示与操控**：地区图三圈近景，世界图完整取景；缩放、复位和下一待命军团可改键。原生 2K/4K 分辨率与 UI 密度独立。开局页重新排版字体和控件，不叠加整页缩放。
- **补员、难度与月结**：编队改名只改变名称；自动补员按现有征募约束扣费并记入月报，旧档默认关闭。难度调节独立 AI 的常规月收入，不直接改战力。自动贸易结构化执行结果同时保留原版经济规则。
- **地图图层与兵棋**　`HexMapView` 支持七种图层，`HexCanvas` 按军团与地块选择底座并叠加势力环和饰圈，远景半径低于 14 像素时跳过底座绘制。
- **领土宣称**　地图右键复用 `FABRICATE_CLAIM`，国家详情支持定位已探明的目标。发难前由 `WarEngine.check_press_claim` 复核归属，全部失效时可重新付费制造宣称。
- **Windows 启动**　源码缺少脚本类缓存或导入目录时，启动脚本先同步导入资源。`--verify-startup` 使用隔离的用户目录。
- **验收**　运行引擎回归、`verify_world_hex_outline.gd` 和 `verify_foreign_hex_diplomacy.gd`。Windows 下用隔离目录验证地图近景、外交操作、兵种图鉴与自定义键。基准的可比边界见 [性能回归](docs/PERFORMANCE.md)。

### 0.7.2

- **公司经营重做**：`EconomyEngine.company_finance` 按本行业建筑实际运转等级核算：`calculate_district_bonuses` 新增按类型统计的 `typeLevels` / `typeBuildingGold` / `typeIndustryGold` / `typeUpkeep`，已注资（`fundedLevels`）部分的金币产出与维护费从国库划入公司，另计商业化收益（`(10 + 7×级) × 行情 × 爬坡`）与管理费（`10 + 3×级`），消除重复计算；创办出资 `150 + 60×级`，爵位上限 `COMPANY_CAPS_BY_STAGE`（1/1/2/2/3），估值 `capital + 税后月利 × min(36, 3×经营月)`，满 6 个月且盈利方可上市。
- **税、分红、季报、破产与外资**：企业税 `20% × taxMult` 全额入库；`payoutPct`（0/50/100）决定派发与留存；季末对比 `reportedProfit` 发布季报；`capital` 耗尽即破产（声望 −8、上市治安 −5、`exchange.creditBanUntil` 禁办 12 月）；`foreignHolders` 由好感 ≥10 的势力认购、交战撤资。新增指令 `EXPAND_COMPANY`、`SET_COMPANY_PAYOUT`。
- **股市深化**：新增顶层 `exchange`（情绪、崩盘冷却、融资负债、条件委托、近两月手动成交）；`step_stocks_month` 改为返回月报提示，情绪随 30 月周期与时局冲击变动并带动各股，过热或恐慌触发崩盘；内幕交易核查、条件委托（`SET_STOCK_ORDER`）与融资强平（`MARGIN_LOAN`，利息计入 `goldBreakdown.expenses.interest`）。股市随机性统一用 `market_noise`（种子 + 回合派生）而不推进 `rngState`。
- **测试**：回归测试达 `1277 checks, 0 failures, 47 action types`；120 月回放基线重定，经核对关闭情绪并剔除 `exchange` 与 `interest` 后与旧基线一致。

### 0.7.1

- **真随机四档世界与魔材节奏**：`constants.gd` 新增 `WORLD_SIZE_ORDER` / `WORLD_SIZE_DEFS`（`small`/`medium`/`large`/`huge`）与 `EXTRA_SEATS`；`HexMapEngine.generate_world_hexes` 基于确定性随机种子生成双大陆群岛与各异势力布局，保证玩家周边分散刷新（两两距离 ≥ 2）的一产节点并缩减野外商业镇权重；`mana_refinery` 不再前置绑定 `alchemy_lab`，`alchemy_lab` 前移至地方领主，`manaCrystal` 于交易所 1 级开放。
- **补给区维护与国内官道**：`MilitaryEngine.get_supply_zone` 划分 `domestic`（0.80）/ `frontier`（1.00）/ `foreign`（1.40）三档金币与粮草维护倍率；`TerritoryEngine.check_road` 与 `BUILD_ROAD` 支持国内修筑官道（控制力目标 `+12`）；`HexMapEngine` 与 `TurnEngine` 新增 `domesticMovesLeft`（`+1`）与 `roadMovesLeft`（`+2`）内线机动（禁止借内线加成跨出境）。
- **附庸契约、资源进贡与自动贸易**：`WarEngine` 与 `TurnEngine` 实现四维附庸契约（金币贡赋、物资征贡、军事义务、自治权限，含收紧契约立即扣忠诚/好感及月度增减）与 `EconomyEngine` 附庸物资进贡池（汇入 `ledger.vassalResources`）；新增第 43 种指令 `SET_AUTO_TRADE` 与月末 `_step_auto_trades`，旧档自动补齐 `worldSize`、`autoTrades` 与 `vassalContract`；回归测试达 `1236 checks, 0 failures, 43 action types`。

### 0.7.0

- **魔法线收紧**：`constants.gd` 新增魔兽苑 `griffin_aerie`（狮鹫前置），`MARKET_ACCESS_TIERS` 按市场 / 交易所 1~3 级分级开放物资商栈，`MAGIC_BUY_BUILDINGS` 限定法师塔或炼金室按等级每月限购魔材，存档新增 `magicPurchasedThisMonth`。
- **疆域治理**：新增 `TerritoryEngine`（`territory.gd`）：独立影响力收支、`BUILD_OUTPOST` 哨站占地、帝国容量与超额惩罚、每格 `control` 控制力（产出系数 `0.3 + 0.7 × control / 100`）、地方长官自地方领主开放；NPC 改为按性格打分并走同一哨站规则扩张。
- **战争目标与附庸叛乱**：新增 `WarEngine`（`war.gd`）与 `FABRICATE_CLAIM` / `PRESS_CLAIM` / `PEACE_DEAL` / `PACIFY_UNREST`（共 41 种指令）；`GameState.version` 升至 `3`，新增 `wars`、`claims`、地块 `occupierId` 与 `unrest`，v2 旧档的交战状态迁移为「索要赔款」战争；`atWarWithPlayer` 改由 `wars` 派生同步，NPC 只与交战方作战；叛乱势力以 `rebel-<回合>-<序号>` 动态生成。
- **测试**：回归测试新增疆域治理与战争目标套件，120 月回放基线随规则更新。

### 0.6.3

- **窄屏响应式布局**：`user_settings.gd` 设置窗口最小尺寸钳制；`top_bar.gd` 与 `main.gd` 支持右栏折叠及三档断点重排；`military_panel.gd`、`territory_panel.gd`、`exchange_panel.gd`、`empire_panel.gd`、`hex_map_view.gd`、`modals.gd` 启用横向滚动与弹窗尺寸钳制。
- **封臣文字互动**：新增 `CharacterInteractions` 与 `CHARACTER_INTERACT`（`talk`/`gift`/`mission`/`heal`/`dismiss`），采用惰性字段初始化以保持既定重放哈希，覆盖彩蛋角色专属能力与双人羁绊。
- **酒馆斥候与特使外交**：`constants.gd`、`hex_map.gd`、`factions.gd`、`economy.gd`、`turn_engine.gd` 实现 `CREATE_SCOUT`/`DISBAND_SCOUT`/`MOVE_SCOUT`、势力发现解锁外交、种族好感矩阵、特使上限与下月结算、过境/换图/互不侵犯条约及赔款议和。

### 0.6.1

- **月结待办弹窗**：`GameModals._build_end_month_modal` 中提醒标题 `Label` 设为 `SIZE_EXPAND_FILL`，修复开启自动换行后在 `HBoxContainer` 内宽度为 0、逐字竖排的问题；确认按钮改为加入场景树后 `call_deferred("grab_focus")`，消除 `!is_inside_tree()` 报错。
- **版本与时间显示**：`TitleScreen` 页脚版本号读取 `application/config/version`；`IronTheme.format_timestamp_ms` 按 `Time.get_time_zone_from_system().bias` 将 UTC 存档时间戳换算为本地时间（仅界面层，引擎与存档格式不变）。

### 0.6.0

- **交易所页签与股价历史**：新增 `ExchangePanel`（股市 + 我的公司 + 物资商栈）与 `StockChart`（迷你走势线 / 完整走势图）；`GameState.stocks.<id>.history` 记录近 `STOCK_HISTORY_MONTHS`（24）个月月末收盘价，旧档以 `prevPrice` 补齐；`STOCK_DEFS` 新增 `cycleMonths/cycleOffset/cycleAmp` 三角波行业景气周期及海商冬夏、矿业开春季节项，不消耗 `rngState`。
- **玩家公司**：`GameState.companies` 每行业至多一家；`TurnEngine` 新增 `FOUND_COMPANY`、`IPO_COMPANY`、`TRADE_COMPANY`（共 26 种指令）；`EconomyEngine.company_profit` = `(6 + 5 × 本行业建筑投产等级) × 同行业股价/基准价（0.6~1.6）`，`company_fair_price` 估值 = `创办成本 × 2 + 月利 × 36`，上市后月末股价向估值回归并跟随同行业股票涨跌；玩家所得计入 `goldBreakdown.income.companies` 与 `companyItems`。
- **地图扩大与国界线**：`HexMapEngine.COAST` 扩为 24 行 × 20 列（陆地约 203 格），首都与固定资源点重新布置，玩家起点保持轴坐标 `3,3`；旧档沿用存档内地图。`HexCanvas._draw_borders` 仅在归属变化的边上绘制势力色粗线，我方领土加粗并绘制小旗，行动可达高亮内缩；地区视图半径缩为 2 并在玩家未手动平移前随画布尺寸重新取景。
- **界面精简**：左栏「本月建议」复用 `ActionPreview.collect_end_month_reminders`；新增 `selected` 按钮变体区分状态与操作；领地/军团/外交/地图工具栏与右栏「本月动态」去重折叠；Toast 改为底部居中、最多 3 张、同文去重并淡出。
- **测试**：120 个月回放校验值重定基线（剔除 `companies` 后与仅扩图版本一致），开局 LCG 固定值与事件种子随扩图更新，新增股价历史、景气周期与公司创办/上市/回购断言。

### 0.5.1

- **兵种互克闭环、地形克制与混编协同**：`GameConstants.UNIT_DEFS` 补全 8 兵种严格对称互克，新增 `TERRAIN_UNIT_MODIFIERS` 与 `TERRAIN_PURSUIT_MULT`；`MilitaryEngine._advantage` 升级为双向克制（`0.70 ~ 1.50`），新增 `terrain_unit_summary`、`get_unit_terrain_profile` 与 `combined_arms_summary`（`>=10%` 占比兵种达 2/3+ 种获 `+5%/+10%` 协同），骑兵仅在平原占优且山地/沼泽追击归零，同步接入 `FactionsEngine` 战报、`BattleReportLore`、`ActionPreview`、`HexMapView` 与 `MilitaryPanel`。
- **四大种族长短板与组织度急行军**：`RACE_MODIFIERS` 与 `RACE_TERRAIN_MODIFIERS` 补全人类/精灵/巨人/亡灵差异化短板与地形适应；军团新增 `organization`（`0~100`）与 `forcedMarch`，`TurnEngine` 新增 `FORCED_MARCH` 指令（本月机动 `+2`，扣除种族对应组织度，当月迷雾遇伏惩罚升至 `-30%`、遭袭野战防御 `-20%`，未急行军时月末按种族/季节/区块休整恢复）。
- **动态物价、通商递减与金币明细**：`GameState.market` 记录 9 种可交易物资动态指数（`40~200`），`EconomyEngine.quote_market_trade` 按区间均价买涨卖跌、`step_market_month` 月度向季节/战时均衡价回归，`get_market_depth_factor` 按通商协定数减缓波动（最多 `-40%`）；`compute_trade_pact_details` 实装通商收益递减（1–2 份 100%、3–4 份 75%、5 份+ 50%），`TurnLedger.goldBreakdown` 提供全整数分项收支对账并展示于 `TopBar`、`ChroniclePanel`、`TerritoryPanel` 与 `EmpirePanel`。
- **黑铁交易所股市与税政/战争税**：`BUILDING_DEFS` 新增第 19 种建筑 `stock_exchange`（地方领主 + 市场解锁），`GameState.stocks` 维护 5 只行为驱动股票（波段买卖含滑点与 `2%~5%` 卖出印花税 + 季末景气分红）；`GameState.taxPolicy` 支持 4 档税率与战时 `warTax`，联动 `get_subject_attitude` 5 档臣民态度（影响税收效率、军团士气、苛税降臣属忠诚与低治安民变袭警）；`TurnEngine` 扩展至 23 种指令并保持 `GameState.version == 2` 旧档全字段兼容。

### 0.5.0

- **地形与战争迷雾美术升级**：在 `godot/assets/textures/` 引入 CC0 1.0 蓝噪点 `terrain_grain.png` 及脚本生成的无缝 `parchment_grain.png`、`fog_cloud.png`、`ocean_waves.png`；`HexCanvas` 按世界坐标 UV 平铺纹理，绘制 8 种地形古海图细节、陆海邻接海岸线、资源点微徽记及三态战争迷雾层次，保持零额外随机源消耗。
- **四通道音频系统**：新增 `godot/scripts/services/audio_manager.gd`（`AudioManager`），动态创建 `Master -> BGM / Ambient / SFX` 总线，支持标题/战役主题曲与四季环境音双通道交叉淡化无缝循环、全局按钮防抖点击音与 20 种操作/战事音效，并优先加载 `user://audio/` 同名外部替换文件。
- **显示、缩放、字号与音量设置**：新增 `godot/scripts/services/user_settings.gd`（`UserSettings`），原子持久化至 `user://user_settings.json`；`IronTheme` 新增 `_font_size_delta` 与 `apply_font_size_recursive` 实时刷新字号及 `HSlider` 样式；`GameModals` 新增「显示与视听」页签，支持实时音量预览、关闭回滚与窗口/缩放/字号即时生效。

### 0.4.1

- **纯确定性预估引擎**：新增 `godot/scripts/engine/action_preview.gd`（`ActionPreview`），提供 `preview_building`、`preview_recruit`、`preview_combat` 与 `collect_end_month_reminders`，严格只读输入状态且零随机源消耗，并在 `territory_panel.gd`、`military_panel.gd` 与 `hex_map_view.gd` 实时展示收益与风险。
- **月结未处理事项确认**：在 `GameModals` 新增 `EndMonthConfirmModal`，配合 `TopBar` 风险计数徽标与 `main.gd` 的 `_skip_end_month_info_reminders` 会话开关，实现推进下月前的分级预警（高危风险 / 重要提醒 / 常规待办）与一键跳转。
- **兵种克制与追击战报快照**：`MilitaryEngine.resolve_combat` 补充 `counter_summary` 与克制/追击/伏击倍率返回；`FactionsEngine.invade` 在交战前快照兵种并在 `_battle_modifiers` 记录整数百分比的 `attackerCounter` / `defenderCounter` / `attackerPursuit` / `defenderPursuit` / `ambush`；`BattleReportLore` 与战报弹窗补充有效战力对比、克制明细与 `raid` 劫掠战报展示，保持 `GameState.version == 2` 与旧档缺失 `battleReports` / `raidWarnings` 平滑兼容。
- **部队容量软上限、三态战争迷雾与偷袭**：`MilitaryEngine` 新增 `get_force_limit`（软上限 + 125% 硬上限，超编军费倍增与治安惩罚）及 `get_legion_capacity`（统率加成）；`HexMapEngine.compute_player_vision` 实现 `visible`/`fog`/`unexplored` 三态视野与密林/山地/沼泽隐蔽破雾；`FactionsEngine` 加强中后期 NPC 多兵种与大国双军团绕后，并实装迷雾伏击、敌对势力边境奇袭及带 1 回合预警（`raidWarnings`）的荒野游匪军团。

### 0.4.0

- **交互式新手教程引导**：新增 `godot/scripts/ui/tutorial_guide.gd`（8 步非阻塞引导浮层、脉冲目标高亮、页签跳转、标题栏拖拽、收起胶囊与弹窗抑制），并在 `top_bar.gd`、`title_screen.gd` 与 `main.gd` 接入开关及生命周期回调；状态独立持久化于 `user://tutorial_config.json`（`.tmp` 原子写入）。
- **情报官军情与单场战报**：新增 `battle_report_lore.gd`、`intelligence_panel.gd` 及 `modals.gd` 单场战报弹窗，在 `FactionsEngine.invade` 统一快照记录玩家交战/占领战报至 `GameState.battleReports`（旧档缺失按空历史兼容，不改动 `version: 2` 与 120 个月重放）。
- **世界观暗史、隐藏剧情链与彩蛋**：扩充 `world_lore.gd` 势力/建筑/法令注脚、`events_data.gd` 四层确定性事件抽取与开发组彩蛋角色（附专属经济/军事/外交/基建能力）及 `chronicle_templates.gd` 卷末密注与密档补遗。
- **路线图与自动发版**：更新 `docs/ROADMAP.md` 的 1.0 目标与里程碑，并将 `.github/workflows/release.yml` 改为推送 `vX.Y.Z` 标签后直接正式发布 GitHub Release 并发送飞书通知；通过 Godot 4.7.2-stable headless 导入、回归测试、主场景加载与 `check-release-notes.mjs 0.4.0` 校验。
