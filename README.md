# 黑铁领主 · Black Iron Lord

> 以奇幻黑铁时代（第四纪元 1952）为背景的蜂窝六边形地图文字模拟经营与大战略桌面游戏。

![Godot](https://img.shields.io/badge/Godot-4.7.2-478cbf?logo=godotengine&logoColor=white)
![GDScript](https://img.shields.io/badge/GDScript-478cbf)
[![License: MITNC-1.0](https://img.shields.io/badge/License-MITNC--1.0-red.svg)](./LICENSE)

> 当前版本：`0.15.0` · 更新日志见 [CHANGELOG.md](./CHANGELOG.md)

## 核心特性

- **原生桌面体验**：基于 Godot 4.7.2-stable（GDScript）构建，支持导出单文件 Windows `.exe`，零浏览器与运行环境依赖。
- **自动行军**　选中一支军团、斥候或殖民队，点击「规划路线」后选终点，查看抵达时间和损失，点击「确认行军」、再次右键目的地或按回车确认。左键点击别处会退出预览。确认后队伍每月自动前进，遇敌或受阻时停止并提示。选中队伍可以更改路线或停止行军。
- **快速定位**　在「本月建议」或月末弹窗点击待命军团、空闲区块可依次定位处理。在交易所点击「在地图上定位断点」，查看商路受阻的位置和原因。
- **殖民与飞地**　在本土地块详情招募殖民队，右键相邻格移动。每月一格，进入陆地损失 2 人，进入海格损失 3 人。到达无主且无守军的陆地后可建立据点，登陆后就地建点会自动开港。新手教程在没有存档时默认勾选。
- **泥金舆图与立体沙盘**　在战役或看海的政治、地形图层滚轮拉近，可看清金座兵模、城堡、山林和四季田野。拉远返回彩绘舆图。也可打开「视角」菜单，按 F 切换纯 2D、C 切换过渡云、G 切换地图格线。战役中按 1 返回舆图、2 进入沙盘，自定义地图按键优先。
- **战役视野**　可见区域清晰明亮，离开视野的旧地蒙上薄雾，未探索的地块保留空白。雾气随地形渐变，选格、行军提示和人数牌仍显示在雾层之上。
- **六边形战役地图**　开局聚焦本国庄园。向下滚动鼠标滚轮可查看整个世界，指向目标向上滚动即可放大，默认按 Home 返回本国。四档世界和旧档地图均支持七种图层与自定义地图按键。
- **月度大战略与经济**　每回合推进一个月，四季影响耕种与补给。可扩建领地、调度产业链，通过贸易中心向中立行商和其他国家采购稀缺物资。
- **开局与存档**　留空随机换种，开局沿用预览种子。共十个存档位，包含一个自动档和九个手动档。
- **建造力**　全国共享，开局有 6 点，每月按爵位恢复 6、9、12、16、20 点，最多储存两个月。同一区块可同时新建、升级和扩建，开工扣除资源和建造力，拆除或催工不返还建造力。
- **科技与研究**　60 项科技分为社会、生产、军事三科。按住鼠标左键可向任意方向拖动科技树，滚轮只上下滚动。搜索或点击队列中的项目可定位到对应科技。每科可在研究一项的同时预排五项，规划路线会补齐跨科前置。切换或取消保留进度。研究学术圈后可在首都建研究院，逐级开放更高阶科技。
- **军事建设**　靶场训练弓弩兵，马厩训练常规骑兵。每座训练设施按等级为对应的各兵种分别提供 30、50、80 个名额，跨区块累加。征召民兵沿用人口和动员限制。
- **有谋略的列强**　每个电脑国家都会评估局势，选定扩张、征服、戒备或休养，并结盟、筑防、主动向你遣使。开局可调整它们对你的容忍度和扩张意愿。
- **会成长的列强**　电脑国家会朝邻国方向扩张，条件达标后晋为公国、王国或帝国，接壤后争夺边境，本岛占满时会渡海另辟疆土。它们可能向你索地时，外交页和月末提醒会预警。
- **看海**　主菜单点「看海」即可旁观一个没有玩家的世界。全图常亮，按 Shift+2 拉近到沙盘，Shift+1 返回舆图，Home 回到全图。在沙盘中点击列国榜、按 R 随机换国或开启自动巡游，会保持近景并对准新首都。数字键 1–5 调速，空格暂停或继续，也可暂停后逐月推进。
- **军团与动态势力**：22 种兵种按种族分出强弱，支持步炮协同、换装、装备维护、联军编组、自动补员与将领委任；开局可调初始 AI 势力上限和国库难度。
- **五阶段帝国治理**：`庄园领主 → 地方领主 → 大公/公爵 → 国王 → 皇帝`，称帝后解锁枢密院、总督自治、臣属国、帝国法令与霸权外交。
- **离线史官与可选润色**：默认纯离线零费用运行，可选接入任意 OpenAI 兼容接口生成战报，异常时自动回退离线模板。

## 快速开始

1. 前往 [Releases](https://github.com/Epsilon07Lab/black-iron-lord/releases) 下载最新版本的 `BlackIronLord-v<版本号>-win64.exe`（Windows 64 位独立单文件，无需安装 Godot 或其他运行环境）。
2. 双击直接运行；首次运行如遇 Windows SmartScreen 提示，点击「更多信息 → 仍要运行」即可。

### 在 Mac 上运行源码

使用 Godot 4.7.2 标准版打开 `godot/project.godot`，按 F5 运行。也可在仓库根目录用终端启动（下例假设 Godot 装在个人应用程序目录）。

```sh
"$HOME/Applications/Godot.app/Contents/MacOS/Godot" --headless --path godot --import
"$HOME/Applications/Godot.app/Contents/MacOS/Godot" --path godot
```

- 在地图上双指张开放大，捏合缩小，缩放以指针所在位置为中心。双指滑动可平移地图或科技树。使用鼠标时仍可滚轮缩放地图、按住拖动。
- 在「设置 → 显示与视听 → 界面整体缩放」选择自动，Retina 屏幕上的 2560 × 1440 窗口会使用 200% 缩放。也可手动选择最高 250%，实际倍率受窗口可用空间限制。旧设置里已选手动档的玩家可切回自动。

### 在 Windows 上运行源码与开发

1. 下载 [`Godot 4.7.2-stable` 标准版（GDScript，无需 .NET SDK）](https://github.com/godotengine/godot/releases/tag/4.7.2-stable)，解压至 `%LOCALAPPDATA%\Programs\Godot\4.7.2-stable\`（或配置环境变量 `GODOT_BIN`）。
2. 双击 `启动黑铁领主.bat` 运行源码，首次启动会自动导入资源。也可在 Godot 编辑器打开 `godot/project.godot` 按 `F5`。要运行已导出的程序，请双击 `exports\BlackIronLord.exe`。

```powershell
$godot = "$env:LOCALAPPDATA\Programs\Godot\4.7.2-stable\Godot_v4.7.2-stable_win64_console.exe"

# 校验脚本并运行回归测试
& $godot --headless --import --path godot
& $godot --headless --path godot --script res://tests/run_engine_tests.gd

# 导出单文件 Windows .exe（需先安装 4.7.2 Windows 导出模板）
& $godot --headless --path godot --export-release "Windows Desktop" "../exports/BlackIronLord.exe"
```

## 项目结构

```text
├── godot/              # Godot 4.7.2 原生工程（scenes / scripts / tests / CONTRACT.md）
├── docs/               # 路线图、Mod 指南与历史归档
├── tools/              # 发版与版本号校验脚本
└── 启动黑铁领主.bat    # Windows 一键启动脚本
```

## 文档与参与

- 开发者交接：[HANDOFF.md](./HANDOFF.md)
- 路线图：[docs/ROADMAP.md](./docs/ROADMAP.md)
- 科技树与研究院设计：[docs/TECH_TREE.md](./docs/TECH_TREE.md)
- 四族兵种表：[docs/RACE_UNITS.md](./docs/RACE_UNITS.md)
- Mod 制作：[docs/MODDING.md](./docs/MODDING.md)
- 性能测量：[docs/PERFORMANCE.md](./docs/PERFORMANCE.md)
- 外交重做设计：[docs/DIPLOMACY_REWORK.md](./docs/DIPLOMACY_REWORK.md)
- 隐私与安全：[PRIVACY.md](./PRIVACY.md) · [SECURITY.md](./SECURITY.md)
- 问题反馈：[提交 Issue](https://github.com/Epsilon07Lab/black-iron-lord/issues)

## 许可协议

本项目采用 [MIT + NO CLAUDE License（MITNC-1.0）](./LICENSE)。独立第三方可按条款使用、修改、分发和商用。第 2 条排除 Anthropic, PBC 及其中列明的关联方、代表和系统。再分发和衍生作品须保留该限制。

项目源码可查阅。该许可不符合 [OSI 开源定义第 5 条](https://opensource.org/osd)。此前按 MIT 许可发布的版本及另有许可的内容见[历史许可与第三方声明](./NOTICE.md)。
