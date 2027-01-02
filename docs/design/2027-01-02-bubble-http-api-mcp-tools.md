# 气泡主题/样式能力暴露为 HTTP API 与 MCP 工具（T3）

日期：2027-01-02 · 任务：T3 把气泡主题/版式样式的「列表 · 校验 · 导出 · 自建」暴露给 AI Agent

## 背景

T4（CLI 8 子命令）与 T2（对比度审计）已有纯逻辑能力层，但只落在 CLI 本地执行路径；
AI Agent 走 HTTP API（curl 127.0.0.1）或 MCP（Claude Code 工具调用）时打不到这些能力。
本任务在 `AgentApiEndpoint.all` 注册 8 个 `/api/v1/bubble/*` 端点、在 `MCPProtocol.tools`
1:1 注册 8 个 `vibefocus_bubble_*` 工具，HTTP 与 MCP 共用同一个纯逻辑实现 `AgentBubbleApi`。

## 1. 端点与 MCP 工具（1:1 映射）

| 方法 | path | MCP 工具 | 授权门 | 限流 |
|---|---|---|---|---|
| GET | `/api/v1/bubble/themes` | `vibefocus_bubble_themes_list` | tier `.read`（L0 读） | 无 |
| GET | `/api/v1/bubble/styles` | `vibefocus_bubble_styles_list` | tier `.read`（L0 读） | 无 |
| POST | `/api/v1/bubble/theme/validate` | `vibefocus_bubble_theme_validate` | `allowSettingsWrite` | 写限流 |
| POST | `/api/v1/bubble/style/validate` | `vibefocus_bubble_style_validate` | `allowSettingsWrite` | 写限流 |
| POST | `/api/v1/bubble/theme/export` | `vibefocus_bubble_theme_export` | `allowSettingsWrite` | 写限流 |
| POST | `/api/v1/bubble/style/export` | `vibefocus_bubble_style_export` | `allowSettingsWrite` | 写限流 |
| POST | `/api/v1/bubble/theme/create` | `vibefocus_bubble_theme_create` | `allowSettingsWrite` | 写限流 |
| POST | `/api/v1/bubble/style/create` | `vibefocus_bubble_style_create` | `allowSettingsWrite` | 写限流 |

- `Sources/Api/AgentApiCore.swift:121-128`：端点注册（总计 23 端点：7 GET + 16 POST）。
- `Sources/Api/MCPProtocol.swift:69-103`：8 个 Tool 定义，`name/method/path` 1:1，`required`
  全空（参数均可省略：validate 省略 record = 校验用户文件；export 省略 id = 当前生效；
  create 用 id/from/sets 或 record 底稿）。
- `Sources/Hook/ClaudeHookServer+API.swift:123-142`：switch 分支；`:437-527` 壳层 helper。

## 2. 请求参数与语义（`AgentBubbleRequestDecoder`，`Sources/Api/AgentBubbleApi.swift:442`）

- **validate**（`record` 或 `document`，显式优先；两者都无则整个 body 视为文档；
  body 为 `{}` 或 null → 校验 `~/.vibefocus/bubble-themes.json` / `bubble-styles.json`，
  文件不存在回 `ok:true count:0 exitCode:0`）。
- **export**：控制键 `id`、`report`；其余顶层键（或显式 `record`）作为试算条目（不落盘）。
- **create**：控制键 `id`、`name`、`from`、`sets`（字符串数组 `key=value`）；其余顶层键
  （或显式 `record`）作为底稿；`record` 中的 `id` 在缺省 `id` 参数时生效。
- MCP `handleToolCall` 按 `argKeys` 白名单过滤参数，未登记键清零（如 `extra` 不进 body）。

## 3. 响应语义

- 业务成功：`200 {"ok":true,"code":"ok","message":"","data":<payload>}`（`AgentApiResponseBuilder` 信封）。
- 校验/导出/创建的业务拒绝（payload `ok=false`、`errors` 非空或 create 400）：
  `400 validation_failed`，`message=errors.first`，`data=payload`（含 `errors/warnings/entries/exitCode`）。
- 参数形态非法（如 `sets` 非字符串数组、`id` 非字符串）：`400 bad_request`。
- 写类未授权（`allowSettingsWrite == false`，6 个 POST）：先于解码返回
  `403 settings_write_disabled`（「允许 Agent 修改设置」开关未开启（设置页 Agent 接入））。
- POST 自动走 `AgentWriteRateLimiter.registerWrite()`，超限 `429 rate_limited`。
- 鉴权链沿用 `handleAgentAPIRequest`：loopback(403 loopback_only) → token(401 unauthorized)
  → 路由(404 not_found) → tier 门 → 写限流 → JSON 解析 → switch。

## 4. 纯逻辑层 `AgentBubbleApi`（`Sources/Api/AgentBubbleApi.swift`）

- `listThemes/listStyles(home:)`：`{count, themes|styles, fields(47/100), spec, warnings?}`；
  内置 + 用户文件条目；theme 行带 `quality`（T2 审计元数据），style 行带 `parent`。
- `validate(kind:source:data:home:pathShown:)`：theme 走 `parseUserThemes` + `auditAll`
  + `lowContrastWarnings`；style 走 `parseUserStyles`；硬错分类（`classify`）→ `exitCode`
  0/6（字面量，不依赖 CLI 层）。
- `validateUserFile(kind:source:home:)`：无文件 → 空文档 ok。
- `export(kind:id:recordData:report:home:)`：先 `reloadUser*` 缓存重载；record 试算不落盘；
  theme 给 `contrast` 段（`report:true` 时带 `report` 标记）；style 给 `effective` +
  `notice`（样式无颜色对比度审计）。
- `create(Kind)`：`buildDocument` → 读 existing 判定 `created/updated` → merge → parse
  resolved → `classify` → 0600 原子写（tmp 0600 → rename → 0600 复核）→ reload；返回
  `CreateResult { statusCode, payload }`，内置 id 冲突 400、缺 id 400、非法 `sets` 400。

## 5. 测试覆盖

- `Tests/Linux/PureLogicTests.swift`（`t3BubbleApiTests`，约 :9201）：Decoder 边界、list
  count/fields、validate 合法/非法/低对比/parser 缺失、validateUserFile 有/无文件、export
  theme/style/record 不落盘/不存在 id、create created/updated/冲突/缺 id/非法 sets/0600、
  MCP 23 工具 1:1 与白名单过滤（spy 调 `handleToolCall`）。
- `Tests/Runner/RunnerAgentAccessTests.swift`：23 端点计数、8 条 bubble 路由（GET L0、POST
  tier read）、8 个工具注册与 path 无重复、required 全空、spy 白名单（需 macOS 门禁跑 Runner）。
- `Tests/Runner/RunnerAgentAPIDispatchTests.swift` §7：allowSettingsWrite=false 时 6 POST
  → 403 `settings_write_disabled`、GET 列表 200；开写后 validate 非法色 400 / 合法 200 /
  空 body 走用户文件、export contrast、create created/updated/0600/冲突 400、`sets` 非法 400。
- `scripts/linux_cli_api_e2e_tests.sh` D1–D14：MCP 工具经真实 curl 打到 mock App，8 端点
  请求日志全命中、参数白名单透传、403/400 分支；B2 工具数 15→23。
- `scripts/test_linux_cli_harness.py` markers：新增 `vibefocus_bubble_*`、`/api/v1/bubble/themes`、
  `settings_write_disabled`。
- 五件套面（Linux）：`python3 -m unittest discover -s scripts -p 'test_*.py'`、
  `check_runner_registration.py`、`linux_pure_logic_tests.sh`、`linux_cli_harness_tests.sh`、
  `linux_cli_api_e2e_tests.sh` 全绿；Swift 全量 Runner 需 macOS 门禁（Linux 无 AppKit）。

## 6. 遗留与后续

- T4（下一任务）：CLI `bubble theme|style list --remote`、`export/validate/create` 经
  `runViaAPI` 转发走新端点，SKILL 文案与 Resources/schema 同步。
- T5：三通道（CLI/HTTP API/MCP）一致性回归与收尾文档。
- HTTP 壳（`ClaudeHookServer+API.swift`）在 Linux 仅 `swiftc -parse` + Runner 断言 +
  e2e mock 间接验证，实际 NSApp 集成待 macOS 门禁。
