# 给 AI Agent 和协作者的约定

动手前先读 [HANDOFF.md](HANDOFF.md)：Godot 4.7.2-stable 架构、模块契约、运行与导出方法、调试与发版流程都在里面。下面是每次改代码和协作都要遵守的规则。

## 改代码

- **统一引擎版本锁定**：全队统一使用 **`Godot 4.7.2-stable` 标准版（Standard / GDScript，不含 .NET/C#）** 与 `GL Compatibility` 渲染后端，避免不同小版本反复改写 `.tscn` / `project.godot` 引发无意义冲突。
- **跨模块契约红线**：引擎（`godot/scripts/engine/`）、内容（`godot/scripts/content/`）、地图/UI 与服务层（`godot/scripts/map/`、`ui/`、`services/`）之间的 `class_name`、方法签名与 `GameState` camelCase JSON 键名以 [godot/CONTRACT.md](godot/CONTRACT.md) 为单一真相源。
- **确定性引擎边界**：`godot/scripts/engine/` 与 `godot/scripts/content/` 保持纯逻辑（继承 `RefCounted`），严禁依赖 `SceneTree` / `Node` / `Input` / `Time` / `OS` 或 `randf()` / `randi()`，所有随机必须走状态内 `rngState`；任何规则、经济、军事、外交或回合结算改动，都必须在 `godot/tests/run_engine_tests.gd` 补充或更新回归断言。
- **应用版本号 vs 存档结构版本号**：
  - 应用版本号以 `godot/project.godot` 的 `config/version` 为准，并与 `README.md` 顶部版本标注保持一致（遵循下文「版本号规则」）。
  - `GameState.version`（当前为 `2`）是**存档结构版本号**，不要与应用版本号混淆；若修改存档结构导致不兼容，必须提供迁移逻辑或明确拦截旧存档。
- **AI 史官降级原则**：`godot/scripts/services/ai_chronicler.gd` 是可选异步润色层；任何网络失败、超时（35 秒）或格式异常都必须无缝回退到离线确定性模板，绝不能阻塞月度回合推进，也不得篡改事实锚点中的数值，并通过 `session_epoch` 防止跨档串档。
- **每次改动后的最低验证门禁**：
  - `Godot_v4.7.2-stable_win64_console.exe --headless --import --path godot`
  - `Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/run_engine_tests.gd`
  - `Godot_v4.7.2-stable_win64_console.exe --headless --path godot --quit`

## 提交与推送

本地可以慢慢做，分多个小 commit 都可以；**不要做一点推一点**。一个任务的**全部要求**做完、测完，先停下来汇报并得到明确同意后再推送或提 PR：

1. 把本次任务的全部要求做完，工作树无未提交残留；同一功能的琐碎 fixup 可在推送前整理。
2. 跑完 [HANDOFF.md](HANDOFF.md) §5 的离线检查：
   - Godot headless 导入无 parse error / 警告
   - `res://tests/run_engine_tests.gd` 全部断言通过且退出码为 `0`
   - `res://scenes/main.tscn` headless 加载退出码为 `0`
   - 若准备发版：`node tools/check-release-notes.mjs <版本号>` 通过
   - 若改动界面、六边形地图交互或导出配置：在真实桌面窗口中实际运行并检查一遍主要流程
3. `git fetch origin && git rebase origin/main`（或在协作分支上与 `origin/main` 同步），不要擅自 force push。
4. `git diff --check`、`git status`、`git log origin/main..HEAD` 自审：确认没有 API Key、测试存档、`saves/`、`godot/.godot/`、`exports/` 或无关文件混入。
5. 提交邮箱使用 GitHub noreply 邮箱（`<ID>+<用户名>@users.noreply.github.com`），不要把个人邮箱写进提交记录。
6. **停下来汇报并询问，不要自己 push**。汇报写清：改了什么、跑了哪些检查与实际输出、哪些未实机测、建议的版本号和 CHANGELOG 摘要；协作开发时优先推到特性分支并开 PR 供团队审阅。

## 文档（单一事实来源）

一个事实只写一遍，其它地方只放链接。改文档前先看这张表：

| 事实 | 唯一主人 |
|---|---|
| 版本号规则、发版说明规范、提交与推送流程 | 本文件 |
| 接下来做什么、优先级、版本规划、玩家向已知限制 | [docs/ROADMAP.md](docs/ROADMAP.md) |
| 架构、运行与导出方式、引擎/存档契约、踩坑、本版技术记录 | [HANDOFF.md](HANDOFF.md) |
| Godot 跨模块 `class_name`、方法签名与 JSON 键名契约 | [godot/CONTRACT.md](godot/CONTRACT.md) |
| 本地存档与外部 AI 接口的数据/密钥隐私边界 | [PRIVACY.md](PRIVACY.md) |
| 安全漏洞报告渠道与现有防护机制 | [SECURITY.md](SECURITY.md) |
| 每个版本的玩家可见变更 | [CHANGELOG.md](CHANGELOG.md) |

- **不要在文档里写会过期的数字**（用例条数、文件个数、代码行数）：写命令，让协作者看实际输出。
- 一次性记录（审计报告、评估、验证流水、已完成的实施计划）放 [docs/archive/](docs/archive/README.md)，并在该目录 `README.md` 登记一行；其余主文档只写现状。

---

## 版本号规则

在项目明确决定发布 **1.0 正式版**之前，一律使用 `0.x.y`，不要自行升到 `1.0.0`。

- 新功能、较大玩法或架构改动：升中间位，末位归零（`0.2.0` → `0.3.0`）
- 只修 bug、数值微调、文案或文档补正：升末位（`0.3.0` → `0.3.1`）
- 中间位不封顶：`0.9.x` 之后是 `0.10.0`、`0.11.0`……，不是 `1.0.0`
- `1.0.0` 只在团队明确约定玩法与存档格式长期稳定后启用

## 发版说明（CHANGELOG → Release 页面）

`CHANGELOG.md` 里 `## <版本号> — <标题>` 这一节将作为 GitHub Release 说明，必须遵守：

1. 每版 **3–6 条**，每条以 `- ` 开头，**一句话、不超过 90 字**，**不许有子项**（不缩进、不嵌套、不写段落）
2. **只写玩家能直接感知到的变化**（新玩法、新系统、界面改进、修复了什么体验问题），不写内部实现
3. 内部重构、类型调整、测试、CI、文件名、函数名一律不写进发版说明：写进 [HANDOFF.md](HANDOFF.md) 的「本版技术记录」或 commit message
4. 一次发版只写这一版，不把多个版本的改动攒在一起

写完后运行校验脚本自查：

```bash
node tools/check-release-notes.mjs <版本号>
```

## 本版技术记录

每次发版时，把实现细节、架构取舍、内部重构、测试变化写进 [HANDOFF.md](HANDOFF.md) 的「本版技术记录」一节（整节替换成该版内容；历史版本变更看 git log 与 commit message）。
