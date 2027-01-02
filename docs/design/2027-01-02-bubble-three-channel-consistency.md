# 三通道一致性回归与收尾文档（T5）

日期：2027-01-02 · 任务：T5 用自动化测试钉死 CLI / HTTP API / MCP 三通道映射一致性，
并对全部内置主题 / 内置样式 / 模板做全量对比度审计回归

## 背景

T1–T4 依次完成了内置主题扩到 10 套、内置样式扩到 6 套、WCAG 对比度审计（T2）、
8 个 `/api/v1/bubble/*` HTTP 端点 + 8 个 `vibefocus_bubble_*` MCP 工具（T3）、
CLI `--remote` 把 9 个子命令对齐到同一组 8 个 bubble 端点（T4）。

三套事实源分散在三个文件（`AgentApiEndpoint.all`、`MCPProtocol.tools`、
`AgentCLIRouter.parse` + `AgentCLICommand.apiEndpoint`），此前只有各自单测，
没有一处断言把**三张表放在一起做双向集合比较**：新增端点只改 HTTP 表漏改 MCP 工具、
或漏给 CLI 入口，单测可能仍是绿的。T5 补齐这个回归，并顺手把全量主题/样式对比度
审计写成自动化断言（含 buttonLabel 口径，见 §3）。

## 1. 三通道映射总表（23 端点 ↔ 23 MCP 工具 ↔ CLI 命令）

**回归规则**：以下三个集合必须两两相等，且各自无重复、无 `/api/v1/` 前缀外的悬挂项：

| # | HTTP API（`AgentApiEndpoint.all`） | MCP 工具（`MCPProtocol.tools`，`method + " " + path` 键） | CLI 通道（`AgentCLIRouter.parse` → `apiEndpoint`） |
|---|---|---|---|
| 1 | GET `/api/v1/status` | `vibefocus_status` | `status` |
| 2 | GET `/api/v1/settings` | `vibefocus_settings` | `settings get` |
| 3 | POST `/api/v1/settings` | `vibefocus_settings_set` | `settings set --key k --value v`；`bubble theme set --id`；`bubble style set --id` |
| 4 | GET `/api/v1/windows` | `vibefocus_windows_list` | `windows list`（本地直读，`apiEndpoint == nil`，等价覆盖） |
| 5 | GET `/api/v1/sessions` | `vibefocus_sessions_list` | `sessions list`（本地直读，等价覆盖） |
| 6 | GET `/api/v1/snapshots` | `vibefocus_snapshots_list` | `snapshots list` |
| 7 | POST `/api/v1/windows/move-main` | `vibefocus_window_move_main` | `windows move-main --id` |
| 8 | POST `/api/v1/windows/float` | `vibefocus_window_float` | `windows float --id --on` |
| 9 | POST `/api/v1/windows/focus` | `vibefocus_window_focus` | `windows focus --id` |
| 10 | POST `/api/v1/windows/layout` | `vibefocus_window_layout` | `windows layout --preset` |
| 11 | POST `/api/v1/notify` | `vibefocus_notify` | `notify --text --title` |
| 12 | POST `/api/v1/space/switch` | `vibefocus_space_switch` | `space switch --space` |
| 13 | POST `/api/v1/grid/create` | `vibefocus_grid_create` | `grid create --rows --cols` |
| 14 | POST `/api/v1/snapshots/capture` | `vibefocus_snapshot_capture` | `snapshots capture --name` |
| 15 | POST `/api/v1/snapshots/restore` | `vibefocus_snapshot_restore` | `snapshots restore --id` |
| 16 | GET `/api/v1/bubble/themes` | `vibefocus_bubble_themes_list` | `bubble theme list --remote`（另 `bubble theme list` 本地直读同源） |
| 17 | GET `/api/v1/bubble/styles` | `vibefocus_bubble_styles_list` | `bubble style list --remote`（另 `bubble style list` 本地直读同源） |
| 18 | POST `/api/v1/bubble/theme/validate` | `vibefocus_bubble_theme_validate` | `bubble theme validate --remote`（另本地 validate 同源） |
| 19 | POST `/api/v1/bubble/style/validate` | `vibefocus_bubble_style_validate` | `bubble style validate --remote`（另本地 validate 同源） |
| 20 | POST `/api/v1/bubble/theme/export` | `vibefocus_bubble_theme_export` | `bubble theme export --remote`；`bubble theme report --remote`（共走该端点） |
| 21 | POST `/api/v1/bubble/style/export` | `vibefocus_bubble_style_export` | `bubble style export --remote` |
| 22 | POST `/api/v1/bubble/theme/create` | `vibefocus_bubble_theme_create` | `bubble theme create --remote` |
| 23 | POST `/api/v1/bubble/style/create` | `vibefocus_bubble_style_create` | `bubble style create --remote` |

**可达集等价**：旧 CLI 13 条命令端点 ∪ `--remote` 9 条端点（去重 8 个 bubble 端点）
∪ 本地直读覆盖的 2 个 GET（`windows list` / `sessions list`）= 全部 23 条
`AgentApiEndpoint.all`（无遗漏、无多余、无悬挂映射）。

- GET 共 7 条（status / settings / windows / sessions / snapshots / bubble themes / bubble styles），
  其余 16 条 POST。
- bubble 8 个 MCP 工具 `required` 全空（宽容文档契约：`record`/参数可省略）。
- 本地直读/本地执行 16 条命令（windows list、sessions list、bubble 本地子命令 11 条、help、
  skill list、mcp status）解析后 `apiEndpoint == nil`，不误吞为远程调用。
- `AgentCLIRouter.usage` 含 15 个关键子命令用法标记（含 `--remote 说明` 与 `list --remote`）。
- 非法 argv → `.invalid`、未知动词 → `.notOurs`（不误吞）。

## 2. 字段 Schema 一致性（47 / 100）

- `InputBubbleSpecFieldCatalog.themeFields` 47 个、`styleFields` 100 个；
  `InputBubbleSpecReport.fieldSchema(kind:)` 的键集与之一致。
- `Resources/schema/bubble-theme.schema.json` / `bubble-style.schema.json` 的
  `properties` 键集分别与 47 / 100 字段清单一致。
- 内置主题 10 套 id：`cream sakura midnight terminal paper mono contrast sunwarm forest morandi`；
  内置样式 6 套 id：`standard compact relaxed minimal wide dense`；`builtinsByID` 一致。
- 每套内置主题 `themeEntry` 各 47 字段；每套内置样式 `styleEntry` 各 100 字段
  （样式无 `contrast` 段）。

## 3. 全量对比度审计口径与实测

`InputBubbleThemeContrast.audit(spec)` 的 `lowPairs` / `lowCount` 同时计入**五件套面**
（`corePairNames`: text / dim / hint / accent / draftBadge 对 background 的亮/暗双槽）
与 **buttonLabel**（亮/暗双槽），各项 ratio < 3.0 即列入。`summary` 四档
（`AAA` / `AA` / `AA大字` / `偏低`）计数合计 12 = 五件套面亮暗 10 + buttonLabel 亮暗 2。
`grade` / `gradeLabel` 取 `grade(for: minCoreRatio)`（`minCoreRatio` 仅五件套面亮暗最小，
不含 buttonLabel；`minRatio` 含 buttonLabel）。

> 口径说明：T2 文档
> [`2027-01-02-bubble-theme-contrast-audit.md`](2027-01-02-bubble-theme-contrast-audit.md)
> §3 实测表的 `lowPairs` 列只列五件套面（cream 3 等），当时正文写「buttonLabel 不进入
> lowPairs 告警集」，但 `Sources/Bubble/InputBubbleThemeContrast.swift` 实现已把
> buttonLabel < 3.0 计入 `lowPairs`/`lowCount`（并在 `lowContrastWarnings` 中输出
> buttonLabel 条目）。T5 以代码实际输出为准，钉死 `lowCount` 实测表；两者数字差异即
> 来自 buttonLabel（如 cream 五件套 3 条 + 暗槽 buttonLabel 1 条 = 4）。

### 3.1 内置主题 10 套 `lowCount` 实测（含 buttonLabel）

| 主题 | lowCount | 低对比项（slot/name） |
|---|---|---|
| `cream` | 4 | light/dim=2.04，light/draftBadge=2.90，light/buttonLabel=2.19，dark/buttonLabel=1.79 |
| `sakura` | 4 | light/dim=2.43，light/draftBadge=2.81，light/buttonLabel=2.65，dark/buttonLabel=1.67 |
| `midnight` | 3 | light/dim=2.76，light/draftBadge=2.99，dark/buttonLabel=1.87 |
| `terminal` | 2 | light/buttonLabel=2.44，dark/buttonLabel=1.34 |
| `mono` | 2 | light/dim=2.73，dark/buttonLabel=1.87 |
| `paper` | 0 | — |
| `contrast` | 0 | — |
| `sunwarm` | 0 | — |
| `forest` | 0 | — |
| `morandi` | 0 | — |

- 10 套合计 `lowCount` = 15；`auditAll` 按 id 升序返回 10 套。
- 10 套亮/暗槽 `text` 对比度全部 ≥ 4.5（`minTextRatio >= 4.5`）。
- `lowContrastWarnings(for:)` 条数 == `lowCount` 且每条前缀「对比度偏低：」；
  经 `InputBubbleSpecAuthoring.classify` 归 `warnings` 不归 `errors`（不阻止保存/校验，exitCode 0）。

### 3.2 模板与样式

- 主题模板三套（`ocean` / `my-paper` / `ink-frame`，`InputBubbleThemeCatalog.exampleJSON()`）
  解析零 warnings、`lowCount` 全 0、`lowContrastWarnings` 空。
- 样式模板（`InputBubbleStyleCatalog.exampleJSON()`，2 套）解析零 warnings，无 `contrast` 段。
- 内置样式 6 套 `styleEntry` 各 100 字段且键集 == `styleFields`。
- 经 `AgentBubbleApi.validate` 单条 cream record（`{"themes":[{"id":"cream"}]}`）：
  `contrast[0].lowCount == 4`、`contrastWarnings.count == 4`，与 `audit(spec)` 一致。

## 4. 测试位置（五件套面）

| 位置 | 覆盖 |
|---|---|
| `Tests/Linux/ConsistencyMain.swift` + `scripts/linux_cli_harness.sh --consistency` | 43 checks：A1–A11 端点/MCP 表与 1:1、B1–B10 CLI 通道解析矩阵与可达集、C1–C5 schema/内置目录、D1–D10 全量审计、E1–E7 AgentBubbleApi 闭环；输出 `LinuxConsistency: 43 checks, 43 passed, 0 failed` 退 0（失败退 1） |
| `scripts/linux_cli_harness_tests.sh` F 段（F1–F5） | 跑 `--consistency`：退 0、汇总行 0 failed、无 `FAIL` 行、覆盖三通道（AgentApiEndpoint / MCPProtocol.tools / CLI）、覆盖对比度审计；总计 105 checks |
| `scripts/test_linux_cli_harness.py` | `ConsistencyMain.swift` 入 `STUB_FILES`；校验 `--consistency` / `ConsistencyMain.swift` / `linux_consistency` 与行为脚本 markers（`LinuxConsistency` / `三通道` / `对比度审计`） |
| `Tests/Linux/PureLogicTests.swift` `t5TriChannelAuditTests()` | 纯逻辑 34 条：10 套 lowCount 实测表、audit 结构、minCoreRatio/minTextRatio、summary 合计 12、classify、模板三套零低、样式模板、fieldSchema 47/100 与 schema properties、themeEntry/storeEntry 键集、AgentBubbleApi list/validate/export 闭环、auditAll 合计 15；总 1355 checks |
| `Tests/Runner/RunnerBubbleAuthoringTests.swift` T5 块 | Runner 端（macOS 门禁）断言三通道 23/23 双向集合、bubble 8:8、CLI 可达 23、remote 9→8、本地直读 16 条 nil、usage markers、fieldSchema/schema、10 主题 lowCount 实测、模板三套零低、AgentBubbleApi 闭环；Linux 上 `swiftc -parse` 通过 |

## 5. 验收记录（Linux 本机实测，2027-01-02）

```
$ python3 -m unittest discover -s scripts -p 'test_*.py'       # Ran 30 tests ... OK
$ python3 scripts/check_runner_registration.py --root .        # Runner domains: 390 defined, 430 call sites; All run*Tests definitions are registered.
$ bash scripts/linux_pure_logic_tests.sh                       # LinuxPureLogic: 1355 checks, 1355 passed, 0 failed
$ bash scripts/linux_cli_harness_tests.sh                      # linux_cli_harness_tests: 105 checks, 105 passed, 0 failed（含 F1–F5）
$ bash scripts/linux_cli_api_e2e_tests.sh                      # linux_cli_api_e2e_tests: 57 checks, 57 passed, 0 failed
$ bash scripts/linux_cli_harness.sh --consistency              # LinuxConsistency: 43 checks, 43 passed, 0 failed
```

- 全量 Swift `swift build` / `Tests/run_all_tests.sh` / macOS Runner 需 macOS 门禁（Linux 无 AppKit）。
- 回滚点：单 commit 可整体 `git revert`；无数据迁移，无 schema/行为破坏性变更（仅新增断言与文档）。

## 6. 遗留与后续

- T6（总纲）：主题设计准则文档与内置主题/样式持续设计迭代（覆盖全部内置资产）。
- T7（总纲）：能力覆盖矩阵（主题/样式/配置项 × CLI/HTTP API/MCP 三通道）落盘与验证。
- T2 文档 §2 关于「buttonLabel 不进入 lowPairs」的口径描述与实现不一致（实现已计入），
  已在 §3 注明；后续如需改回「buttonLabel 只进 minRatio/summary 不进告警」需同步更新
  本文件与 `t2/t5` 断言（cream 3 / sakura 4→3 / terminal 2→0 / mono 2→1…）。
