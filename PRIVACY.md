# 隐私说明

《黑铁领主》是一款**离线优先的本地桌面大战略游戏**。本文件说明游戏运行过程中涉及的数据边界。

## 本地数据与存档

- **无遥测、无账号、无作者后端**：游戏不收集任何玩家行为数据，不接入统计埋点，也没有开发者服务器。
- **游戏存档全量保存在玩家本机**：
  - Godot 原生桌面端（含独立 `.exe` 与源码运行）：保存在 Godot 应用数据目录 `user://saves/<slotId>.json`（Windows 下通常位于 `%APPDATA%\Godot\app_userdata\黑铁领主\saves\`）。

## 可选外部 AI 史官接口

- 外部 AI 史官润色功能**默认关闭**，完全使用本地离线模板生成编年史。
- 仅当玩家在「设置」中主动开启并填写自己的 API Base URL、API Key 与模型名后，游戏才会在月度结算或点击「测试连接」时通过 Godot 原生 `HTTPRequest` 直接向玩家填写的接口地址发出请求，不经过任何第三方中转。
- 请求内容仅包含当月游戏内的事实锚点摘要（时间、气候、资源收支、领地、军团、势力动态与离线草稿），不包含本机系统信息。
- **API Key 存储与系统级隔离**：`user://ai_config.json` **不再存放任何明文 `apiKey`**（仅保存 `enabled`、`baseUrl`、`model`、`styleNote`、`keyStorageMode`）。默认采用**仅本次会话内存保存**（关闭游戏即清除，不落盘）；Windows 玩家可按需在设置中切换为**系统级加密保存（Windows DPAPI，`DataProtectionScope.CurrentUser`）**，密文单独存放在 `user://ai_key.dpapi`，仅当前 Windows 登录用户可解密；亦支持通过环境变量 `BLACK_IRON_LORD_AI_API_KEY` 注入。若检测到旧版 `user://ai_config.json` 仍含明文 `apiKey`，启动读取时会自动将明文转入本次会话内存并立即重写磁盘配置以彻底抹除明文。请勿在提交 Bug 报告或截图时附上真实 Key。
- 你所选用的第三方模型服务商如何处理请求数据，适用该服务商自身的隐私政策。
