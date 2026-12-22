# 《黑铁领主》Mod 制作指南（V0.3.1）

V0.3.1 内置零外部依赖的轻量本地 Mod 底层接口 `ModManager`（`godot/scripts/services/mod_manager.gd`），
支持 Mod 扫描、启停与覆盖文件收集。本指南面向希望制作本地 Mod 的玩家与协作者。

---

## 1. Mod 存放目录

游戏会扫描两处 `mods/` 目录：

| 位置 | 路径 | 来源标记 | 说明 |
|---|---|---|---|
| 用户 Mod 主目录 | `user://mods/` | `user` | 可写主目录，推荐所有自制 Mod 放这里 |
| 游戏同级目录 | 可执行文件所在目录的 `mods/`；编辑器/项目运行时为项目根目录 `godot/mods/` | `local` | 只读兼容，适合随包分发的 Mod |

> 两块目录出现相同 `mod.id` 时，`user://mods/` 优先，重复项会被标记为无效并提示「Mod ID 重复」。

每个 Mod 必须是 `mods/` 下的一个独立子目录，且子目录内必须包含 `mod.json`：

```
mods/
└── my_first_mod/
    ├── mod.json                 # 必需：Mod 清单
    ├── README.txt               # 建议：说明与致谢
    ├── lore_override.json       # 可选：世界观/文本覆盖（顶层 JSON 对象）
    ├── events_override.json     # 可选：追加事件（顶层 JSON 数组）
    └── balance_override.json    # 可选：数值/规则覆盖（顶层 JSON 对象）
```

`user://` 在本机的真实路径可在游戏内「模组」界面查看，或通过
`ModManager.new().get_user_mods_dir()` 获取（返回系统绝对路径，可直接用于打开文件夹）。
常见位置：

- Windows：`%APPDATA%\Godot\app_userdata\黑铁领主\mods\`
- macOS：`~/Library/Application Support/Godot/app_userdata/黑铁领主/mods/`
- Linux：`~/.local/share/godot/app_userdata/黑铁领主/mods/`

---

## 2. `mod.json` 格式

```json
{
  "id": "my_first_mod",
  "name": "我的第一个 Mod",
  "version": "0.1.0",
  "author": "你的名字",
  "description": "一句话介绍这个 Mod 做了什么。",
  "minGameVersion": "0.3.1",
  "hooks": ["balance"]
}
```

字段说明：

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` | String | 是 | 唯一标识，**必须匹配正则 `^[a-zA-Z0-9_-]{1,48}$`**（仅字母、数字、下划线、连字符，1~48 位）。用于防止路径穿越，不合法会被标记为无效。 |
| `name` | String | 建议 | 显示名称，缺省回退为 `id`。 |
| `version` | String | 建议 | Mod 版本号，缺省 `"0.0.0"`。 |
| `author` | String | 否 | 作者署名。 |
| `description` | String | 否 | 简介文本。 |
| `minGameVersion` | String | 否 | 目标最低游戏版本，例如 `"0.3.1"`。 |
| `hooks` | Array[String] | 否 | 声明使用的钩子标签，允许值见下一节；省略等同于空数组，出现未知标签会被判为无效。 |

清单解析规则：

- 缺失 `mod.json`、JSON 语法错误、顶层不是对象、`id` 非法或 `hooks` 含未知标签时，
  该 Mod 只会被标记 `valid = false` 并在 `error` 字段说明原因，**不会导致游戏崩溃**，也不会被启用。
- 建议 `id` 与目录名保持一致，便于管理与排错。

---

## 3. 支持的钩子（hooks）

当前允许的 hook 标签：

| 标签 | 对应可选文件 | 文件顶层类型 | 用途 |
|---|---|---|---|
| `lore` | `lore_override.json` | JSON 对象 | 覆盖世界观、种族、事件文本等字典设定 |
| `events` | `events_override.json` | JSON 数组 | 向事件池追加自定义事件条目 |
| `balance` | `balance_override.json` | JSON 对象 | 覆盖数值、市场价、季节系数等平衡项 |
| `ui_theme` | （预留） | — | 预留的界面主题声明，当前版本仅作标记 |

`hooks` 用于声明 Mod 的意图与兼容性；覆盖文件均为可选，文件不存在会被静默跳过。

### 覆盖文件的合并规则

游戏层通过

```gdscript
var overrides := ModManager.new().collect_active_overrides()
```

合并所有「合法且已启用」的 Mod 覆盖文件，返回固定结构：

```gdscript
{
  "lore": {},             # Dictionary：按启用顺序深度合并
  "events": [],           # Array：按启用顺序依次追加
  "balance": {},          # Dictionary：按启用顺序深度合并
  "activeModIds": [],     # Array[String]：所有合法且已启用的 Mod id
  "warnings": [],         # Array[String]：坏 JSON / 类型错误等警告
}
```

- **深度合并**：对象内嵌套的 JSON 对象会递归合并，普通值与数组由后加载的 Mod 整体覆盖先加载的 Mod。
- **顺序**：按 `user://mods_config.json` 中保存的 `order` 顺序合并；未记录的新 Mod 按 `id` 字母序排在后面。
- **容错**：某个覆盖文件 JSON 解析失败或顶层类型不符时，只跳过该文件并在 `warnings` 中记录一行说明，
  其余 Mod 继续合并，绝不崩溃。

覆盖文件示例（`balance_override.json`）：

```json
{
  "resourceMarketPrices": {
    "food": 3,
    "wood": 4,
    "stone": 5,
    "metal": 7
  },
  "startingResources": {
    "gold": 1250
  },
  "seasonEffects": {
    "winter": {
      "foodMult": 0.85
    }
  }
}
```

覆盖文件示例（`events_override.json`）：

```json
[
  {
    "id": "my_mod_event_1",
    "title": "边陲的传闻",
    "body": "商队带来了北境异动的消息……"
  }
]
```

> 说明：V0.6 起，`balance`、`events`、`lore` 覆盖会在**启动游戏、模组管理器启停切换、开局时**实时生效，停用后自动无损还原原版数据：
> - `balance_override.json` 支持顶层键：`resourceMarketPrices`、`startingResources`、`seasonEffects`、`raceModifiers`、`buildingDefs`、`nodeYields`、`unitDefs`、`techDefs`（科技的 `cost`、`tier`、`requires`、`effects` 等，不能新增科技）、`raceUnitVariants`（各族兵种名称，以及专属空军的数值）、`terrainUnitModifiers`、`stageDefs`、`taxLevels`（类型不匹配或未知键仅记警告并跳过）。
> - `events_override.json` 同时兼容上方简写格式与 `godot/data/events.json` 同款完整格式（`{ "pool": "regular"|"hidden"|"easter_egg", "minTurn": 2, "event": { "id", "title", "choices": [...] } }`），若 `event.id` 与内置事件一致则替换原条目，否则追加到事件池。
> - `lore_override.json` 支持顶层键：`raceLore`、`resourceLore`、`seasonLabels`、`monthLabels`（可用 `"1"`~`"12"` 覆盖月份名）、`stageLore`、`buildingCategoryLabels`、`continentLabels`、`terrainLabels`、`nodeLore`、`unitLore`、`relationLabels`、`factionLore`、`buildingLore`、`decreeLore`。

---

## 4. 启停状态与持久化

- 启用列表与顺序保存在 `user://mods_config.json`：

```json
{
  "enabled": ["sample_iron_chronicle"],
  "order": ["sample_iron_chronicle", "my_first_mod"]
}
```

- 写入采用 `.tmp` 临时文件 + 原子重命名的落盘方式；配置文件损坏时会安全回退为空配置，不影响启动。
- 启停接口：

```gdscript
var manager := ModManager.new()
var mods := manager.scan_mods()                      # 返回标准化 Mod 列表
var res := manager.set_mod_enabled("my_first_mod", true)  # { ok, error, mods }
var active := manager.get_enabled_mods()             # 所有 valid && enabled 的 Mod
```

`scan_mods()` 返回的每项固定含键：
`id`、`name`、`version`、`author`、`description`、`minGameVersion`、`hooks`、`path`、`source`（`"user"` / `"local"`）、`enabled`、`valid`、`error`。

---

## 5. 在游戏内一键生成示例 Mod 并启用

1. 启动《黑铁领主》，在主菜单点击「**模组**」进入 Mod 管理界面。
2. 点击「**生成示例 Mod**」，游戏会在 `user://mods/sample_iron_chronicle/` 下创建：
   - `mod.json`（id 为 `sample_iron_chronicle`，hooks 为 `["balance"]`）
   - `README.txt`（可读的中文使用说明）
   - `balance_override.json`（完整可读的覆盖数据示例）
3. 在 Mod 列表中勾选/点击启用「**铁血编年史·示例扩展**」，状态立即写入 `user://mods_config.json`。
4. 之后可随时在列表中停用；启用状态下点击「**打开 Mod 目录**」可直接定位到 `user://mods/`。
5. 复制示例目录并改名，替换 `mod.json` 中的 `id` 即可作为你自己的 Mod 起点。

---

## 6. 制作与排错清单

1. 确认目录结构为 `user://mods/<目录名>/mod.json`，文件名大小写一致。
2. 用 UTF-8 保存 JSON，避免中文引号、尾随逗号等语法错误。
3. 检查 `id` 只含字母/数字/下划线/连字符且不超过 48 位。
4. 检查 `hooks` 只使用 `lore`、`events`、`balance`、`ui_theme`。
5. 覆盖文件顶层类型必须正确：`lore_override.json` 与 `balance_override.json` 是对象，`events_override.json` 是数组。
6. 若 Mod 未出现在列表或无法启用，查看列表中的错误提示；坏文件只会标记无效或写入 `warnings`，不会破坏存档或导致崩溃。
7. 卸载 Mod：在界面中停用后删除其目录即可。
