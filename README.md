# 黑铁领主 · Black Iron Lord

> 以奇幻黑铁时代（第四纪元 1952）为背景的蜂窝六边形地图文字模拟经营与大战略桌面游戏。

![Godot](https://img.shields.io/badge/Godot-4.7.2-478cbf?logo=godotengine&logoColor=white)
![GDScript](https://img.shields.io/badge/GDScript-478cbf)
![MIT](https://img.shields.io/badge/license-MIT-green)

> 当前版本：`0.6.1` · 更新日志见 [CHANGELOG.md](./CHANGELOG.md)

## 核心特性

- **原生桌面体验**：基于 Godot 4.7.2-stable（GDScript）构建，支持导出单文件 Windows `.exe`，零浏览器与运行环境依赖。
- **双层六边形地图**：20×24 双大陆与群岛蜂窝地图，支持平移缩放、地区/世界视图切换与 13 类资源点互动。
- **月度大战略与经济**：1 回合 = 1 个月（四季影响耕种与补给），无 AP 限制；含 11 项资源加工贸易与单区块 6 槽 18 种可拆改建筑。
- **六维军团与动态势力**：8 大兵种克制体系与将领委任，8 大 NPC 势力每回合在地图上自主扩张、调兵与交战。
- **五阶段帝国治理**：`庄园领主 → 地方领主 → 大公/公爵 → 国王 → 皇帝`，称帝后解锁枢密院、总督自治、臣属国、帝国法令与霸权外交。
- **离线史官与可选润色**：默认纯离线零费用运行，可选接入任意 OpenAI 兼容接口生成战报，异常时自动回退离线模板。

## 快速开始

1. 前往 [Releases](https://github.com/Epsilon07Lab/black-iron-lord/releases) 下载最新版本的 `BlackIronLord-v<版本号>-win64.exe`（Windows 64 位独立单文件，无需安装 Godot 或其他运行环境）。
2. 双击直接运行；首次运行如遇 Windows SmartScreen 提示，点击「更多信息 → 仍要运行」即可。

### 源码运行与开发

1. 下载 [`Godot 4.7.2-stable` 标准版（GDScript，无需 .NET SDK）](https://github.com/godotengine/godot/releases/tag/4.7.2-stable)，解压至 `%LOCALAPPDATA%\Programs\Godot\4.7.2-stable\`（或配置环境变量 `GODOT_BIN`）。
2. 双击 `启动黑铁领主.bat` 启动（若已导出 `exports\BlackIronLord.exe` 将自动优先运行），或在 Godot 编辑器打开 `godot/project.godot` 按 `F5`。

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
- Mod 制作：[docs/MODDING.md](./docs/MODDING.md)
- 隐私与安全：[PRIVACY.md](./PRIVACY.md) · [SECURITY.md](./SECURITY.md)
- 问题反馈：[提交 Issue](https://github.com/Epsilon07Lab/black-iron-lord/issues)

## 开源协议

基于 [MIT License](./LICENSE) 开源。
