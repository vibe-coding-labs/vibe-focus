# CLI 与 HTTP API 能力对齐：`--remote` 转发全部 bubble 端点（T4）

日期：2027-01-02 · 任务：T4 把 CLI 气泡能力接到 T3 的 8 个 HTTP 端点，使 CLI / HTTP / MCP 三通道能力对齐

## 背景

T3 在 App 侧注册了 8 个 `/api/v1/bubble/*` 端点与 8 个 `vibefocus_bubble_*` MCP 工具，
但 CLI 的 `bubble theme|style *` 仍是「本地读文件 + 纯逻辑」执行——AI Agent 若想「一份能力
三处调用」（CLI 脚本 / curl HTTP / MCP 工具），CLI 无法经 App 的 `AgentBubbleApi` 转发。
本任务给 CLI 增加 `--remote` 变体（保留原本地 9 个 case 不变），使 `bubble theme|style` 的
`list / validate / export / report / create` 都能经 `runViaAPI`（curl → 127.0.0.1）打到新端点。

## 1. 命令 → 端点映射（9 个 remote case → 8 个端点）

| CLI 命令（加 `--remote`） | 方法 + path | body 控制键 / record 注入 |
|---|---|---|
| `bubble theme list --remote` | GET `/api/v1/bubble/themes` | 空（无 body） |
| `bubble style list --remote` | GET `/api/v1/bubble/styles` | 空（无 body） |
| `bubble theme validate --remote [--file\|--stdin]` | POST `/api/v1/bubble/theme/validate` | `record` = 文件/stdin 的原始 JSON（对象或数组）；无输入则为空 body |
| `bubble style validate --remote [--file\|--stdin]` | POST `/api/v1/bubble/style/validate` | 同上 |
| `bubble theme export --remote [--id] [--file\|--stdin]` | POST `/api/v1/bubble/theme/export` | `id` 控制键；`--file/--stdin` 解析成单条 entry 进 `record` |
| `bubble theme report --remote [--id] [--file\|--stdin]` | POST `/api/v1/bubble/theme/export` | `report: true` + 可选 `id`；`--file/--stdin` 进 `record` |
| `bubble style export --remote [--id] [--file\|--stdin]` | POST `/api/v1/bubble/style/export` | 同 theme export 的 `id`/`record` 规则 |
| `bubble theme create --remote [--id] [--name] [--from] [--set k=v]… [--file\|--stdin]` | POST `/api/v1/bubble/theme/create` | `id`/`name`/`from`/`sets`（非空才放）；`--file/--stdin` 条目进 `record` |
| `bubble style create --remote …` | POST `/api/v1/bubble/style/create` | 同上（style 语义） |

- `bubble theme|style template` **不支持** `--remote`（纯本地只读产物，解析为 invalid 退 2）。
- `--remote` 只能出现一次；重复 `--remote`、`list` 多余参数、`--file` 与 `--stdin` 互斥等均退 2。
- `bubble theme report` / `bubble style report`：style 仍不支持 report（invalid 退 2），theme report
  在 `--remote` 下映射到 export 端点并带 `report: true`。

## 2. 代码改动点

### 2.1 `Sources/Support/AgentCLI.swift`（命令枚举 + 端点/body 映射）

- 在本地 `bubbleThemeValidate/Export/Report/Create`、`bubbleStyleTemplate/Validate/Export/Create`、
  `bubbleThemeTemplate` 之后新增 9 个 remote case：`remoteBubbleThemeList`、`remoteBubbleStyleList`、
  `remoteBubbleThemeValidate(file:stdin:)`、`remoteBubbleStyleValidate(file:stdin:)`、
  `remoteBubbleThemeExport(id:file:stdin:)`、`remoteBubbleThemeReport(id:file:stdin:)`、
  `remoteBubbleStyleExport(id:file:stdin:)`、`remoteBubbleThemeCreate(id:name:from:sets:file:stdin:)`、
  `remoteBubbleStyleCreate(id:name:from:sets:file:stdin:)`。
- `apiEndpoint`：remote 9 case 通过 `AgentApiEndpoint.match(method:path:)` 映射到 8 个端点
  （theme export/report 合并同端点）；原本地 9 case 仍 `nil`（本地执行）。
- `apiBody`：list/validate 返回空字典；export/report 按 `id`、`report` 组控制键；create 组
  `id`/`name`/`from`/`sets`（`sets` 为空不写）。`--file/--stdin` 的 `record` 不在 `apiBody`，
  而由执行期注入（见 2.3）。

### 2.2 `Sources/Support/AgentCLI+Router.swift`（解析）

- `parseBubble` / `parseBubbleStyle`：`list` 分 1 参（本地）与 `["list","--remote"]`（remote）两分支。
- `parseBubbleValidate` / `parseBubbleExport` / `parseBubbleCreate`：加 `remote` 布尔，
  遇到 `--remote` 判重后置位，返回值分流到 remote 变体；usage 文案全部补 `[--remote]`。
- 顶层 usage 新增 `bubble theme|style list --remote` 行与 `--remote` 语义说明（写类 403 映射
  退出码 5、`--file/--stdin` 在 CLI 侧读成 `record`）。

### 2.3 `Sources/Support/AgentCLI+Execution.swift`（执行与转发）

- `AgentCLI.run` 新增 9 个 remote case：两个 list 直接 `runViaAPI(command)`；其余 7 个进入新
  `runRemoteBubble(_:kind:mode:file:stdin:home:preferCFPreferences:)`。
- `RemoteRecordMode`：`.document`（validate）对 `--file/--stdin` 原始 JSON 用
  `JSONSerialization.jsonObject(options:[.fragmentsAllowed])` 校验，顶层须为对象/数组，整块塞进
  `body["record"]`；`.entry`（export/report/create）用 `InputBubbleSpecAuthoring.parseEntryObject`
  解析单条条目（接受单对象/`{themes|styles:[…]}` 单元素/`[…]` 单元素），塞进 `body["record"]`。
- 本地拦截：`--file` 路径先 `expandingTildeInPath`，不存在 → `printBubbleFailure` 退 6 不发请求；
  读失败/非法 JSON/多条目同样本地退 6 且不发请求；stdin 用 `FileHandle.standardInput.readDataToEndOfFile()`。
- `runViaAPI` 重构为两层：原签名转调 `runViaAPI(command, body: command.apiBody, …)`；新重载显式收
  `body`（空字典 → 不发 `-d`，否则 `JSONSerialization` 后 `-d <body>`），其余 curl 参数、状态码解析、
  `AgentCLIExitCode.resolve(httpStatus:)`（200→0 / 401→4 / 403→5 / 其他→6）与不可达→3 原样。

### 2.4 `Sources/Api/AgentOnboarding.swift`（SKILL 与 prompt 同源）

- 命令行段补 `[--remote]` 用法、`bubble theme|style list --remote` 行与 `--remote` 说明（8 端点同源、
  App 在运行、写类授权门 403 `settings_write_disabled` → 退出码 5）。
- 主题章节开头新增「三条通道同源（共用 AgentBubbleApi，行为一致）」段：8 个 HTTP 端点、8 个 MCP
  工具名，以及 CLI `--remote` 等价用法；schema 引用改为 `Resources/schema/bubble-theme.schema.json`。
- 样式章节补充 `Resources/schema/bubble-style.schema.json` 与 style 的 remote/HTTP/MCP 说明。

### 2.5 `Resources/schema/bubble-theme.schema.json` / `bubble-style.schema.json`

- 顶层新增 `"x-channels"`（位于 `x-framework` 之后）：`cli.local`（本地命令）、`cli.remote`
  （`--remote` 命令）、`cli.note`（`--file/--stdin` 解析成 record）、`http.endpoints` / `http.auth`
  （`X-VibeFocus-Token`，写类需授权 403 `settings_write_disabled`）、`mcp.tools`（4 个对应工具）。
- 只读 `properties` 的 `InputBubbleSpecFieldCatalog.schemaProperties` 不受影响；两个 JSON 均过
  `json.loads` 校验。

## 3. 三通道对照（同源 `AgentBubbleApi`）

| 能力 | CLI（本地） | CLI（`--remote`） | HTTP API | MCP 工具 |
|---|---|---|---|---|
| 列主题 | `bubble theme list` | `bubble theme list --remote` | `GET /api/v1/bubble/themes` | `vibefocus_bubble_themes_list` |
| 列样式 | `bubble style list` | `bubble style list --remote` | `GET /api/v1/bubble/styles` | `vibefocus_bubble_styles_list` |
| 校验主题 | `bubble theme validate [--file\|--stdin]` | `… validate --remote …` | `POST /api/v1/bubble/theme/validate` | `vibefocus_bubble_theme_validate` |
| 校验样式 | `bubble style validate …` | `… --remote …` | `POST /api/v1/bubble/style/validate` | `vibefocus_bubble_style_validate` |
| 导出主题 | `bubble theme export [--id]` | `… export --remote …` | `POST /api/v1/bubble/theme/export` | `vibefocus_bubble_theme_export` |
| 主题报告 | `bubble theme report [--id]` | `… report --remote …` | `POST /api/v1/bubble/theme/export`（`report:true`） | `vibefocus_bubble_theme_export`（`report:true`） |
| 导出样式 | `bubble style export [--id]` | `… export --remote …` | `POST /api/v1/bubble/style/export` | `vibefocus_bubble_style_export` |
| 自建主题 | `bubble theme create …` | `… create --remote …` | `POST /api/v1/bubble/theme/create` | `vibefocus_bubble_theme_create` |
| 自建样式 | `bubble style create …` | `… create --remote …` | `POST /api/v1/bubble/style/create` | `vibefocus_bubble_style_create` |

## 4. 退出码语义（CLI `--remote`）

| HTTP / 传输 | 退出码 | 说明 |
|---|---|---|
| 200 | 0 | 业务成功 |
| 400 validation_failed / 400 bad_request | 6 | stdout 打印响应 JSON（`ok:false`、`code`、`errors`） |
| 401 | 4 | token 不符（unauthorized） |
| 403 `settings_write_disabled` | 5 | 写类未开启「允许 Agent 修改设置」授权 |
| 其他 ≥400 | 6 | operationFailed |
| curl 失败 / App 未运行 | 3 | appUnreachable（stderr 提示，stdout 空） |
| 解析/本地文件错误 | 2 / 6 | 用法错误退 2；缺文件/坏 JSON/多条目退 6 且不发请求 |

## 5. 测试计划与证据

- **Runner（macOS 门禁，本机 Linux 只做语法/编译校验）**：
  - `Tests/Runner/RunnerBubbleAuthoringTests.swift`：T4-1 追加 remote 解析矩阵、`--remote --remote` /
    template `--remote` 等非法组合、9 remote case 的 `apiEndpoint` 精确映射与 `apiBody` 断言、usage
    含 `--remote`/8 端点/授权门提示；原本地断言保留。
  - `Tests/Runner/RunnerAgentOnboardingTests.swift`：追加 SKILL 含 `--remote` 命令、8 个 HTTP 端点、
    8 个 MCP 工具、`settings_write_disabled`、两份 schema 引用断言。
  - `Tests/Runner/RunnerAgentCLIWindowsListTests.swift`（F5b）、`RunnerBubbleStyleTests.swift`（style
    remote 解析/端点）追加 remote 断言。
- **Linux 纯逻辑** `Tests/Linux/PureLogicTests.swift`：t3F 追加 SKILL 子串（`bubble theme list --remote`、
  `/api/v1/bubble/themes`、`vibefocus_bubble_themes_list`、`settings_write_disabled`）。
- **`scripts/linux_cli_harness_tests.sh`**：A6 help 含 `--remote`；E9 追加 12 条 remote 非法组合退 2；
  E11 无运行中 App 退 3。
- **`scripts/linux_cli_api_e2e_tests.sh`**：D 之后新增 E 段 E1–E24：CLI `--remote` 走 curl 打到 mock：
  两个 list（count/fields）、validate `--stdin` 合法/非法（400→退 6）、空 body validate、export/report
  `--id`、style export、`--stdin` 条目 record 注入、create 成功 / 403→退 5 / 内置冲突 400→退 6 / record.id、
  `--file` 缺文件与坏 JSON 本地退 6 不发请求；收尾用 E 段新增 `requests.log` 核对 8 个端点全部被
  CLI→curl 实际打到且 method/path/body 精确匹配。
- **文档**：本文件 + `docs/README.md` design 段索引行。

## 6. 边界情况与风险 / 回滚

- **边界**：空输入 validate 发空 body（App 端 `validateRecordData` present=false → 校验用户文件）；
  `--file` 展开 `~`；`--file` 与 `--stdin` 互斥；重复 `--remote` 判非法；style `report` 仍 invalid；
  template 不支持 `--remote`；create 无 `--id` 时靠 `record.id`（App 接受）；stdin 管道环境下改用文件
  输入重定向测试以稳定采集退出码（e2e 脚本）。
- **风险**：本地 9 case 未改名/未改签名（旧 Runner 引用兼容）；remote 变体与本地变体是两套 case，
  调用方需显式 `--remote`，不存在「默认走网络」的静默行为改变。App 侧端点已在 T3 落地并有 403/429
  门控，本任务只改 CLI/SKILL/schema，不触碰 App 运行路径。
- **回滚点**：单 commit 可整体 `git revert`；无数据迁移、无 schema 破坏性变更（`x-channels` 为新增
  顶层扩展键）。
