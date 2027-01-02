# VibeFocus 能力覆盖矩阵（T7）

日期：2027-01-02 · 任务：T7 把「主题 / 样式 / 配置项」三类能力 × 三通道（CLI / HTTP API / MCP）
的覆盖关系落盘为可核对矩阵，并验证每条能力至少一条通道可达、无缺口遗留。

## 1. 口径与定义

- **能力**：AI Agent 可调用的用户配置能力，分三类：
  1. **主题能力**（内置 10 套 + 用户自定义）：列表、校验、导出、报告、模板、创建、切换；
  2. **样式能力**（内置 6 套 + 用户自定义）：列表、校验、导出、报告、模板、创建、切换；
  3. **配置项能力**（`Sources/Api/AgentSettingsCatalog.swift` 的 `specs` 32 项可写 +
     `readonlyKeys` 26 项只读）：读全量现值、按目录写单键/批量。
- **三通道**：
  - **CLI**：`vibefocus-cli <子命令>`（`Sources/Support/AgentCLI.swift`、`AgentCLI+Router.swift`、
    `AgentCLI+Execution.swift`）。写/远程类经 `runViaAPI` 用 curl 打 `127.0.0.1:<port>` 的 HTTP 端点
    并带 `X-VibeFocus-Token`；模板/校验/导出/创建/列表有本地直读执行版本，加 `--remote` 改走 HTTP
    （模板 `--remote` 为 T4 新增：`POST /api/v1/bubble/{theme,style}/template`）。
  - **HTTP API**：`AgentApiEndpoint.all` 25 条（`Sources/Api/AgentApiCore.swift`，前缀 `/api/v1`），
    路由与处理器在 `Sources/Hook/ClaudeHookServer+API.swift`。
  - **MCP**：`MCPProtocol.tools` 25 个工具（`Sources/Api/MCPProtocol.swift`），每个工具以
    `method + " " + path` 1:1 映射一个 HTTP 端点（25 = 25，见 T5
    [`2027-01-02-bubble-three-channel-consistency.md`](2027-01-02-bubble-three-channel-consistency.md) §1）。
- **可达判定**：矩阵中该行的 CLI / HTTP / MCP 三列任一列标为「✓」即该能力可达；
  自动化校验（§8）断言每个能力行三列至少一个 ✓，且 32 个可写键、26 个只读键、
  7 类主题能力、7 类样式能力全部在矩阵中出现，无一行全空。
- **授权门**：设置写与所有 bubble 写类端点（`template`/`validate`/`export`/`create` 共 8 个 POST）受
  `AgentAccessPreferences.allowSettingsWrite` 门控（`ClaudeHookServer+API.swift:158` 的
  `handleSettingsWrite` 首行 guard；bubble 写类见同文件 `handleBubbleTemplate`（T4 新增）与
  `handleBubbleValidate` / `handleBubbleExport` / `handleBubbleCreate`，未授权均回
  `bubbleWriteDisabledResponse()`）。未授权时 HTTP 回 `403 settings_write_disabled`，
  CLI `AgentCLIExitCode.forbidden = 5`，MCP 结果 `isError: true` 且 payload
  `code == "settings_write_disabled"`。读类（GET `/settings`、GET `/bubble/themes`、
  GET `/bubble/styles`）不受 `allowSettingsWrite` 限制，仍受 `agentAccess.enabled` 总开关与
  token 校验约束。
- **CLI 退出码**（`AgentCLI+Execution.swift:8-25`、`resolve(transportFailed:httpStatus:)`）：
  0 成功 / 2 用法错误 / 3 App 不可达 / 4 未授权（401）/ 5 被禁（403）/ 6 操作失败（其余）。
- **配置项类型**（`AgentSettingValueKind`，`AgentSettingsCatalog.swift` 的 `normalize`）：
  `bool` / `int` / `double` / `option(cases:)` / `text(maxLength:)`；CLI 字符串值经
  `AgentCLIRouter.parseCLIValue`（`AgentCLI+Router.swift:402-408`）解析为 `true`/`false`/整数/
  小数/字符串，与 HTTP JSON body、MCP `arguments` 的 JSON 类型一致。

## 2. 三通道入口总览

| 通道 | 读配置（全量） | 写单键 | 写批量 | 主题/样式 10 能力端点 |
|---|---|---|---|---|
| CLI | `vibefocus-cli settings get`（GET `/api/v1/settings`） | `settings set --key K --value V`；快捷 `bubble theme set --id ID` / `bubble style set --id ID`（均 POST `/api/v1/settings`） | 无（逐键多次调用） | 本地 12 子命令 + `--remote` 11 变体（覆盖 10 端点） |
| HTTP API | GET `/api/v1/settings`（tier `.read`） | POST `/api/v1/settings`，body `{"key":K,"value":V}` | POST `/api/v1/settings`，body `{"updates":[{key,value},…]}`（1…50 项） | GET `/bubble/themes`、`/bubble/styles`；POST `theme|style` × `template|validate|export|create`（8 个 POST，共 10 端点） |
| MCP | `vibefocus_settings`（GET `/api/v1/settings`） | `vibefocus_settings_set{key,value}`（POST `/api/v1/settings`） | 经 `vibefocus_settings_set` 逐键（工具契约 required `["key","value"]`） | 10 个 `vibefocus_bubble_*` 工具 1:1 映射 10 端点；切换主题/样式走 `vibefocus_settings_set` 写 `bubble.theme`/`bubble.style` |

**POST `/api/v1/settings` 响应语义**（`ClaudeHookServer+API.swift:157-205`）：

- 未授权 → `403` `{"ok":false,"code":"settings_write_disabled"}`；
- body 缺失 `key`+`value` 或 `updates` 为空/超 50 项/形态非法 → `400 bad_request`；
- 逐项 `AgentSettingsCatalog.apply(key:raw:)`：目录外键 → `settings_key_unknown`；
  `readonlyKeys` 命中 → `settings_key_readonly`；类型/范围/开放集合校验失败 → `settings_value_invalid`；
- 整批全成功 → `200 applied`，单项结果行 `{key, ok, error?}`；出现只读键 → `403 rejected`；
  其余失败 → `400 rejected`；
- 写类额外受分发层写限流（429 `rate_limited`）。

**GET `/api/v1/settings` 的 `data` 段**（`AgentSettingsCatalog.readAll()`，唯一事实源）：

| 段 | 内容 | 对应可写键读回 |
|---|---|---|
| `writable` | 32 项 `{key,type,category,summary}` 目录 | 全部 32 键的类型/类别/说明 |
| `readonly` | 26 个只读键名 | 26 只读键名录 |
| `hook` | `triggerOnStop`/`triggerOnSessionEnd`/`autoRestoreOnPromptSubmit`/`notifyOnNotification` | `hook.*` 4 键 |
| `grid` | `rows`/`cols`/**`gap`**/`autoRestoreEnabled` | `grid.*` 4 键 |
| `sound` | `soundType`/`volume`/`quietHoursEnabled`/`quietStartHour`/`quietEndHour`/`minPlayIntervalSeconds` | `sound.*` 6 键 |
| `voice` | `mode`/`templateText`/`volume`/`speechRate`/`llmMaxChars` | `voice.*` 5 键 |
| `bubble` | `enabled`/`autoShowOnFocus`/`autoShowOnMoveToMain`/`autoHide`/`autoRestoreOnSubmit`/`submitOnEnter`/`historyLimit`/`theme`/`appearance`/`style` + 发现字段 `availableThemes`/`themeWarnings`/`availableStyles`/`styleWarnings`/`themeTokens`(47)/`styleTokens`(100)/`themeSchema`(47)/`styleSchema`(100)/`resolvedTheme`/`resolvedStyle`/`effectiveStyle`/`themeBinding` | `bubble.*` 10 键 |
| `overlayEnabled`（兼容保留）、**`overlayPosition`** | 浮层总开关与角标位置 | `overlay.enabled`、`overlay.position` |
| **`titleEditorEnabled`** | 标题编辑总开关 | `titleEditor.enabled` |

加粗三项为 T7 补齐的读回字段（§7）。

## 3. 主题能力矩阵（7 类 × 三通道）

| # | 能力 | CLI | HTTP API | MCP | 说明/锚点 |
|---|---|---|---|---|---|
| TH1 | 列出主题（内置 10 + 用户自定义） | ✓ `bubble theme list`（本地直读）／`bubble theme list --remote`（GET `/api/v1/bubble/themes`） | ✓ GET `/api/v1/bubble/themes` | ✓ `vibefocus_bubble_themes_list` | 三通道共用 `AgentBubbleApi.listThemes`（`count`/`fields` 47/`spec`/`themes[].quality`） |
| TH2 | 校验主题文档 | ✓ `bubble theme validate [--file\|--stdin]`（本地）／`--remote`（POST `/api/v1/bubble/theme/validate`） | ✓ POST `/api/v1/bubble/theme/validate` | ✓ `vibefocus_bubble_theme_validate` | 三通道共用 `AgentBubbleApi.validate(.theme)`；含 contrast 数组与 contrastWarnings |
| TH3 | 导出主题（含对比度段） | ✓ `bubble theme export [--id] [--file\|--stdin]`／`--remote`（POST `/api/v1/bubble/theme/export`） | ✓ POST `/api/v1/bubble/theme/export` | ✓ `vibefocus_bubble_theme_export` | 共用 `AgentBubbleApi.export`；`--remote` 无 id 走文档 record 注入 |
| TH4 | 主题设计质量报告（contrast aggregate） | ✓ `bubble theme report [--id] [--file\|--stdin]`／`bubble theme report --remote`（同 POST `/api/v1/bubble/theme/export`，body `{"report":true}`） | ✓ POST `/api/v1/bubble/theme/export`（body `report` 布尔，`ClaudeHookServer+API.swift:491`，与 export 同一端点） | ✓ `vibefocus_bubble_theme_export`（`arguments.report=true`） | 见 T2 文档；report 与 export 在 HTTP 层共用一个端点（T4/T5 记录 `remote 11 → 10 端点`，template 已为独立端点） |
| TH5 | 主题模板（可写骨架，3 套） | ✓ `bubble theme template`（本地直读）／`bubble theme template --remote`（POST `/api/v1/bubble/theme/template`） | ✓ POST `/api/v1/bubble/theme/template`（返回 `{"_readme":…,"themes":[3 套示例]}`；受 `allowSettingsWrite` 门控，未授权 403 `settings_write_disabled`） | ✓ `vibefocus_bubble_theme_template`（method `POST`，path `/api/v1/bubble/theme/template`） | T4 补齐：三通道同源 `InputBubbleSpecAuthoring.templateObject(kind: .theme)` / `AgentBubbleApi.template(kind: .theme)`，输出同构（`ocean` / `my-paper` / `ink-frame`，不额外加 `ok`/`kind` 键） |
| TH6 | 创建/保存用户主题（从内置或文档） | ✓ `bubble theme create --id ID [--from ID] [--set k=v…] [--file\|--stdin]`（本地写 `~/.vibefocus/bubble-themes.json`，0600）／`--remote`（POST `/api/v1/bubble/theme/create`） | ✓ POST `/api/v1/bubble/theme/create` | ✓ `vibefocus_bubble_theme_create` | 内置 id 冲突退 6；坏用户文件拒绝覆盖；`--remote` 注入 record 由 App 侧 `AgentBubbleApi.create` 落盘 |
| TH7 | 切换当前主题（生效） | ✓ `settings set --key bubble.theme --value ID` 或 `bubble theme set --id ID`（POST `/api/v1/settings`） | ✓ POST `/api/v1/settings`，body `{"key":"bubble.theme","value":"ID"}` | ✓ `vibefocus_settings_set{key:"bubble.theme", value:"ID"}` | 写入前 `AgentSettingsCatalog.apply` 先 `reloadUserThemes()` 再查内置+用户集合，未知 id → `settings_value_invalid`；受 `allowSettingsWrite` 门控 |

**覆盖率**：7 类主题能力三通道全 ✓（TH5 模板已由 T4 补齐 `POST /api/v1/bubble/theme/template` +
`vibefocus_bubble_theme_template` + `bubble theme template --remote`）。

## 4. 样式能力矩阵（7 类 × 三通道）

样式与主题正交（版式/留白/底栏/控件显隐/行距，见
[`2027-01-01-bubble-theme-style-framework.md`](2027-01-01-bubble-theme-style-framework.md)），
通道形态完全对称，仅路径/工具名 `style`、与样式能力对应：

| # | 能力 | CLI | HTTP API | MCP | 说明/锚点 |
|---|---|---|---|---|---|
| ST1 | 列出样式（内置 6 + 用户自定义） | ✓ `bubble style list`（本地直读）／`--remote`（GET `/api/v1/bubble/styles`） | ✓ GET `/api/v1/bubble/styles` | ✓ `vibefocus_bubble_styles_list` | 共用 `AgentBubbleApi.listStyles`（`count` 6 / `fields` 100） |
| ST2 | 校验样式文档 | ✓ `bubble style validate`（本地）／`--remote`（POST `/api/v1/bubble/style/validate`） | ✓ POST `/api/v1/bubble/style/validate` | ✓ `vibefocus_bubble_style_validate` | 共用 `AgentBubbleApi.validate(.style)`；无 contrast 段 |
| ST3 | 导出样式 | ✓ `bubble style export`／`--remote`（POST `/api/v1/bubble/style/export`） | ✓ POST `/api/v1/bubble/style/export` | ✓ `vibefocus_bubble_style_export` | 共用 `AgentBubbleApi.export` |
| ST4 | 样式报告（report 语义） | ✓ `bubble style export [--remote]`（样式无独立 report 子命令，`bubble style report` 属非法 argv，B10；本地 `bubble style export` 即输出全量条目） | ✓ POST `/api/v1/bubble/style/export`，body `{"report":true}` 回 `notice: "bubble style report 仅支持 theme；样式无颜色对比度审计"`（`AgentBubbleApi.swift:322`） | ✓ `vibefocus_bubble_style_export`（`arguments.report=true` 同上 notice） | 样式无对比度审计（T2 口径），report 语义并入 export |
| ST5 | 样式模板（可写骨架，2 套） | ✓ `bubble style template`（本地直读）／`bubble style template --remote`（POST `/api/v1/bubble/style/template`） | ✓ POST `/api/v1/bubble/style/template`（返回 `{"_readme":…,"styles":[2 套示例]}`；受 `allowSettingsWrite` 门控，未授权 403 `settings_write_disabled`） | ✓ `vibefocus_bubble_style_template`（method `POST`，path `/api/v1/bubble/style/template`） | T4 补齐：同 TH5，三通道同源 `InputBubbleSpecAuthoring.templateObject(kind: .style)` / `AgentBubbleApi.template(kind: .style)`，输出同构（`dense-hint` / `wide-relaxed`） |
| ST6 | 创建/保存用户样式 | ✓ `bubble style create --id ID [--from ID] [--set k=v…] [--file\|--stdin]`（本地写 `~/.vibefocus/bubble-styles.json`）／`--remote`（POST `/api/v1/bubble/style/create`） | ✓ POST `/api/v1/bubble/style/create` | ✓ `vibefocus_bubble_style_create` | 内置 id 冲突退 6；坏用户文件拒绝覆盖 |
| ST7 | 切换当前样式（生效） | ✓ `settings set --key bubble.style --value ID` 或 `bubble style set --id ID`（POST `/api/v1/settings`） | ✓ POST `/api/v1/settings` `{"key":"bubble.style","value":"ID"}` | ✓ `vibefocus_settings_set{key:"bubble.style", value:"ID"}` | `apply` 先 `reloadUserStyles()` 后查集合；未知 id → `settings_value_invalid`；受 `allowSettingsWrite` 门控 |

## 5. 配置项可写矩阵（32 项：读回路径 + 三通道写）

> 写通道三列均指向同一 `POST /api/v1/settings` 入口，区别仅在调用形态：
> CLI `settings set --key <key> --value <解析值>`；HTTP `{"key":…,"value":…}`（可 `updates` 批量）；
> MCP `vibefocus_settings_set{key,value}`。下表不再逐行重复命令串，统一标记 ✓ 并给出
> **读回字段**（`GET /api/v1/settings` 的 `data` 路径）与类型/范围（`AgentSettingsCatalog.specs`，行号见 §8）。
> 「读回字段」= 写后从 `readAll()` 可读到的现值字段；32 项全部有读回字段（T7 补齐 §7 三处缺口后）。

| # | 键 | 类别 | 类型/范围 | 读回字段（`readAll()` `data` 路径） | CLI | HTTP | MCP |
|---|---|---|---|---|---|---|---|
| 1 | `sound.type` | sound | option(`CompletionSoundType` cases) | `sound.soundType` | ✓ | ✓ | ✓ |
| 2 | `sound.volume` | sound | double 0…1 | `sound.volume` | ✓ | ✓ | ✓ |
| 3 | `sound.minPlayIntervalSeconds` | sound | int 0…600 | `sound.minPlayIntervalSeconds` | ✓ | ✓ | ✓ |
| 4 | `sound.quietHoursEnabled` | sound | bool | `sound.quietHoursEnabled` | ✓ | ✓ | ✓ |
| 5 | `sound.quietStartHour` | sound | int 0…23 | `sound.quietStartHour` | ✓ | ✓ | ✓ |
| 6 | `sound.quietEndHour` | sound | int 0…23 | `sound.quietEndHour` | ✓ | ✓ | ✓ |
| 7 | `voice.mode` | voice | option(`VoiceAnnouncementMode` cases) | `voice.mode` | ✓ | ✓ | ✓ |
| 8 | `voice.templateText` | voice | text 1…500 | `voice.templateText` | ✓ | ✓ | ✓ |
| 9 | `voice.volume` | voice | double 0…1 | `voice.volume` | ✓ | ✓ | ✓ |
| 10 | `voice.speechRate` | voice | int 100…300 | `voice.speechRate` | ✓ | ✓ | ✓ |
| 11 | `voice.llmMaxChars` | voice | int 10…100 | `voice.llmMaxChars` | ✓ | ✓ | ✓ |
| 12 | `bubble.enabled` | bubble | bool | `bubble.enabled` | ✓ | ✓ | ✓ |
| 13 | `bubble.autoShowOnFocus` | bubble | bool | `bubble.autoShowOnFocus` | ✓ | ✓ | ✓ |
| 14 | `bubble.autoShowOnMoveToMain` | bubble | bool | `bubble.autoShowOnMoveToMain` | ✓ | ✓ | ✓ |
| 15 | `bubble.autoHide` | bubble | bool | `bubble.autoHide` | ✓ | ✓ | ✓ |
| 16 | `bubble.autoRestoreOnSubmit` | bubble | bool | `bubble.autoRestoreOnSubmit` | ✓ | ✓ | ✓ |
| 17 | `bubble.submitOnEnter` | bubble | bool | `bubble.submitOnEnter` | ✓ | ✓ | ✓ |
| 18 | `bubble.historyLimit` | bubble | int 50…10000 | `bubble.historyLimit` | ✓ | ✓ | ✓ |
| 19 | `bubble.theme` | bubble | text 1…64（开放集合：内置 10 + 用户主题） | `bubble.theme`（`availableThemes`/`resolvedTheme`/`themeBinding` 佐证） | ✓（另 `bubble theme set`） | ✓ | ✓ |
| 20 | `bubble.appearance` | bubble | option `system`/`light`/`dark` | `bubble.appearance` | ✓ | ✓ | ✓ |
| 21 | `bubble.style` | bubble | text 1…64（开放集合：内置 6 + 用户样式） | `bubble.style`（`availableStyles`/`resolvedStyle`/`effectiveStyle` 佐证） | ✓（另 `bubble style set`） | ✓ | ✓ |
| 22 | `grid.rows` | grid | int 1…8 | `grid.rows` | ✓ | ✓ | ✓ |
| 23 | `grid.cols` | grid | int 1…8 | `grid.cols` | ✓ | ✓ | ✓ |
| 24 | `grid.gap` | grid | double 0…40 | `grid.gap`（T7 补齐） | ✓ | ✓ | ✓ |
| 25 | `grid.autoRestoreEnabled` | grid | bool | `grid.autoRestoreEnabled` | ✓ | ✓ | ✓ |
| 26 | `overlay.enabled` | overlay | bool | `overlayEnabled` | ✓ | ✓ | ✓ |
| 27 | `overlay.position` | overlay | option(`IndexPosition.allCases`: topLeft/topCenter/topRight/bottomLeft/bottomCenter/bottomRight) | `overlayPosition`（T7 补齐） | ✓ | ✓ | ✓ |
| 28 | `titleEditor.enabled` | title | bool | `titleEditorEnabled`（T7 补齐） | ✓ | ✓ | ✓ |
| 29 | `hook.triggerOnStop` | hook | bool | `hook.triggerOnStop` | ✓ | ✓ | ✓ |
| 30 | `hook.triggerOnSessionEnd` | hook | bool | `hook.triggerOnSessionEnd` | ✓ | ✓ | ✓ |
| 31 | `hook.autoRestoreOnPromptSubmit` | hook | bool | `hook.autoRestoreOnPromptSubmit` | ✓ | ✓ | ✓ |
| 32 | `hook.notifyOnNotification` | hook | bool | `hook.notifyOnNotification` | ✓ | ✓ | ✓ |

**分类计数**：sound 6 + voice 5 + bubble 10 + grid 4 + overlay 2 + title 1 + hook 4 = 32；
与 `AgentSettingsCatalog.specs` 的 32 条 `AgentSettingSpec` 一一对应（键唯一）。

## 6. 只读配置项（26 项：读得见、改不了）

只读键不在 `writable` 字典中；`GET /api/v1/settings` 的 `data.readonly` 列出全部 26 个键名
（只给名录，不给现值字段——现值本身属于「人属/安全/凭据/热键/授权」面，设计上不通过设置 API 回显）。
对只读键的写请求在任何通道都统一被 `AgentSettingsCatalog.apply` 拒绝：
`error = "settings_key_readonly"`；HTTP 回 `403`（批量含只读 → `403 rejected`），
MCP 工具结果 `isError: true`，CLI 退出码 `5`（forbidden）。矩阵三列均标「R（只读）」：
读可达（名录）+ 写被统一拒绝，无通道缺口。

| # | 只读键 | 面 | 读回（`data.readonly`） | CLI 写 | HTTP 写 | MCP 写 |
|---|---|---|---|---|---|---|
| 1 | `hotkey.main` | 热键 | ✓ | R→5 | R→403 | R→isError |
| 2 | `hotkey.bubble` | 热键 | ✓ | R→5 | R→403 | R→isError |
| 3 | `hotkey.layoutEnabled` | 热键 | ✓ | R→5 | R→403 | R→isError |
| 4 | `permissions.accessibility` | 授权 | ✓ | R→5 | R→403 | R→isError |
| 5 | `loginItem.enabled` | 登录项 | ✓ | R→5 | R→403 | R→isError |
| 6 | `yabai.integration` | 集成 | ✓ | R→5 | R→403 | R→isError |
| 7 | `yabai.saAvailable` | 集成 | ✓ | R→5 | R→403 | R→isError |
| 8 | `hook.enabled` | hook 服务 | ✓ | R→5 | R→403 | R→isError |
| 9 | `hook.port` | hook 服务 | ✓ | R→5 | R→403 | R→isError |
| 10 | `hook.token` | 凭据 | ✓ | R→5 | R→403 | R→isError |
| 11 | `hook.lanMode` | hook 服务 | ✓ | R→5 | R→403 | R→isError |
| 12 | `codex.installed` | 安装态 | ✓ | R→5 | R→403 | R→isError |
| 13 | `mcp.registeredClaude` | 安装态 | ✓ | R→5 | R→403 | R→isError |
| 14 | `mcp.registeredCodex` | 安装态 | ✓ | R→5 | R→403 | R→isError |
| 15 | `agentAccess.enabled` | 授权 | ✓ | R→5 | R→403 | R→isError |
| 16 | `agentAccess.allowWindowOps` | 授权 | ✓ | R→5 | R→403 | R→isError |
| 17 | `agentAccess.allowCreateWindows` | 授权 | ✓ | R→5 | R→403 | R→isError |
| 18 | `agentAccess.allowSettingsWrite` | 授权 | ✓ | R→5 | R→403 | R→isError |
| 19 | `bubble.hotKey` | 热键 | ✓ | R→5 | R→403 | R→isError |
| 20 | `bubble.width` | 几何 | ✓ | R→5 | R→403 | R→isError |
| 21 | `bubble.height` | 几何 | ✓ | R→5 | R→403 | R→isError |
| 22 | `titleEditor.hotKeyEnabled` | 热键 | ✓ | R→5 | R→403 | R→isError |
| 23 | `sound.customSoundPath` | 路径 | ✓ | R→5 | R→403 | R→isError |
| 24 | `voice.llmApiBase` | LLM 端点 | ✓ | R→5 | R→403 | R→isError |
| 25 | `voice.llmApiKey` | 凭据 | ✓ | R→5 | R→403 | R→isError |
| 26 | `voice.llmModel` | LLM 模型 | ✓ | R→5 | R→403 | R→isError |

> 口径：「R」= 只读（不在可写目录；写被统一拒绝）。与 T3/T4/T5 一致：
> `AgentSettingsCatalog.apply` 对目录外键优先判定 `readonlyKeys.contains(key)`，
> 返回 `settings_key_readonly`（而非 `settings_key_unknown`）。

## 7. readAll 读回缺口审计与 T7 修复

**审计方法**：把 `AgentSettingsCatalog.specs` 的 32 个可写键逐项映射到 `readAll()` 的 `data`
字段（§5「读回字段」列），检查「写成功后可经 GET `/api/v1/settings` 读回现值」。
T7 发现 3 项写后无读回字段，已在 `Sources/Api/AgentSettingsCatalog.swift` 补齐：

| 缺口键 | 修复前 `readAll()` | 修复后新增字段 | 兼容性 |
|---|---|---|---|
| `grid.gap` | `grid` 段只有 `rows`/`cols`/`autoRestoreEnabled` | `grid.gap = TerminalGridPreferences.gap` | 只增字段；既有 `grid.rows/cols/autoRestoreEnabled` 断言（Runner `RunnerAgentSettingsWriteTests` C 段、`RunnerBubbleAuthoringTests` t4）不受影响 |
| `overlay.position` | 只有 `overlayEnabled`（`preferences.isEnabled`），无位置现值 | 顶层 `overlayPosition = ScreenOverlayManager.shared.preferences.position.rawValue` | `overlayEnabled` 保留原键名；新增 `overlayPosition` 不冲突 |
| `titleEditor.enabled` | data 中完全没有该键现值 | 顶层 `titleEditorEnabled = TitleEditorPreferences.isEnabled` | 新增顶层键，不影响既有断言 |

**未改项**：其余 29 个可写键在 T7 之前已有读回字段（§5 第 1–23、25、26、29–32 行）；
`overlay.enabled` 读回键名沿用历史 `overlayEnabled`（非 `overlay.enabled` 风格，T7 未改以免破坏旧断言）。
`AgentSettingsCatalog.swift` 仍通过 `swiftc -parse`；`readAll()` 改动只是字典字面量新增 3 个
`[String: Any]` 条目，无类型/Schema 破坏性变更。

**修复锚点**（`Sources/Api/AgentSettingsCatalog.swift`）：
- `readAll()` 起于 183 行；`grid` 段 `gap` 新行在 238 行；`overlayPosition` 在 260 行；
  `titleEditorEnabled` 在 261 行；注释 257-258 行说明 T7 来源。

## 8. 自动化验证（四层落点）

| 层 | 文件 | 覆盖 |
|---|---|---|
| Python 行为测试（validate 第 1 件） | `scripts/test_capability_coverage_matrix.py` | 正则解析 `AgentSettingsCatalog.swift` 的 32 `specs` 键 + 26 `readonlyKeys`；解析本矩阵文档 §5/§6 表格，断言：32 可写键逐一出现且读回字段非空、26 只读键逐一出现、每可写行三通道至少 1 个 ✓、每只读行标 R、7+7 主题/样式能力行三通道至少 1 个 ✓ 且 TH5/ST5 三通道全 ✓（T4 补齐）、§7 三新字段名出现在源码 `readAll` 文本、`docs/README.md` 有本索引项、无「缺口遗留」字样残留且 §9 声明「无缺口遗留」、全文含 `allowSettingsWrite` / `settings_write_disabled` / `settings_key_readonly` / `parseCLIValue` / `vibefocus_settings_set` / `bubble.theme` / `bubble.style` 锚点 |
| Linux 一致性纯 Swift（validate 第 4 件 F 段） | `Tests/Linux/ConsistencyMain.swift` G 段 `auditSettingsChannel()` + `scripts/linux_cli_harness_tests.sh` F6 | G1 settings get/set 解析 → `GET`/`POST /api/v1/settings` 端点精确匹配（`apiEndpoint` 方法分流）；G2 `apiBody(settingsSet)` 的 `key/value` 与 `parseCLIValue` 布尔/整数/小数/字符串五态；G3 `bubbleThemeSet`/`bubbleStyleSet` 的 `apiBody` 固定 `bubble.theme`/`bubble.style`；G4 `bubble theme set --id` / `bubble style set --id` 解析；G5 MCP `vibefocus_settings`/`vibefocus_settings_set` 的 method/path/required/argKeys；G6 `AgentApiEndpoint.all` 含 GET+POST settings 且 25 条；G7 `AgentCLIRouter.usage` 含 `settings get`/`settings set --key`/`bubble theme set --id`/`bubble style set --id` 文案；G8 `POST /api/v1/settings` route 在 `ClaudeHookServer+API.swift` 存在（source 文本读取）；G9 十条 bubble 写类端点（含 `POST /bubble/{theme,style}/template`）以 `POST /bubble/*` 形式与 `vibefocus_bubble_*` 工具名一一对应（复用 T5 表） |
| Linux 纯逻辑（validate 第 3 件） | `Tests/Linux/PureLogicTests.swift` `t7CapabilityCoverageTests()` + `t3api` G 段 | `MCPProtocol.tools` 25 工具 / 10 个 bubble 工具与 25 端点 1:1；`vibefocus_settings_set` / `vibefocus_settings` 结构；`AgentBubbleApi` 列表/模板/校验/导出/创建五能力闭环；`template(kind:)` 输出 `_readme` + 3 套主题 / 2 套样式示例 id；内置主题 10 / 样式 6 目录；能力行可达（至少一通道）的纯逻辑等价断言 |
| Runner（macOS 门禁） | `Tests/Runner/RunnerBubbleAuthoringTests.swift` T4/T5/T7 块 + `Tests/Runner/RunnerAgentAccessTests.swift` + `Tests/Runner/RunnerAgentOnboardingTests.swift` + `Tests/Runner/RunnerAgentSettingsWriteTests.swift` C 段读回 | `readAll()["grid"]["gap"]` / `overlayPosition` / `titleEditorEnabled` 与偏好现值一致；`writable` 32、`readonly` 26、`overlayEnabled` 键保留；25 端点 / 25 工具 / 11 条 `--remote` / 10 个 bubble 工具 1:1；`bubble theme\|style template --remote` 解析与 apiEndpoint/apiBody；矩阵文档存在且含 32 键/26 键/§9 结论（`#filePath` 推导 repoRoot） |

## 9. 结论

- **覆盖**：主题 7 类 + 样式 7 类 + 配置项可写 32 + 配置项只读 26 = 全部能力在矩阵中列出；
  每行至少一条通道可达（写类与模板 TH5/ST5 均三通道全 ✓；T4 已把模板从 CLI 本地-only 补成
  `POST /api/v1/bubble/{theme,style}/template` + `vibefocus_bubble_{theme,style}_template` +
  `bubble theme|style template --remote` 三通道同源可达）。
- **无缺口遗留**：T7 审计发现的 3 处 `readAll` 读回缺口（`grid.gap`、`overlay.position`、
  `titleEditor.enabled`）已在本 commit 修复并由测试钉死；未发现任何能力三通道全不可达。
- **五件套面禁全绿（验收要求）**：`python3 -m unittest …`、`check_runner_registration.py`、
  `linux_pure_logic_tests.sh`、`linux_cli_harness_tests.sh`、`linux_cli_api_e2e_tests.sh` 五件
  均须全绿；记录见 §10。

## 10. 验收命令（T4 更新实测输出）

```
$ python3 -m unittest discover -s scripts -p 'test_*.py'
Ran 37 tests in 73.531s
OK
$ python3 scripts/check_runner_registration.py --root .
Runner domains: 390 defined, 430 call sites
All run*Tests definitions are registered.
$ bash scripts/linux_pure_logic_tests.sh
LinuxPureLogic: 1422 checks, 1422 passed, 0 failed
$ bash scripts/linux_cli_harness_tests.sh
linux_cli_harness_tests: 108 checks, 108 passed, 0 failed
$ bash scripts/linux_cli_api_e2e_tests.sh
linux_cli_api_e2e_tests: 63 checks, 63 passed, 0 failed
$ bash scripts/linux_cli_harness.sh --consistency
LinuxConsistency: 52 checks, 52 passed, 0 failed
```

> 实测时间 2027-01-03（T4 后复测：端点 25 / MCP 工具 25 / `--remote` 11 条 / TH5·ST5 三通道 ✓，
> Linux 会话，`/opt/swift/usr/bin/swiftc` 6.1.2）；macOS 专属门禁见 §11。

## 11. 遗留与后续

- 模板（TH5/ST5）已由 T4 暴露 `POST /api/v1/bubble/{theme,style}/template`（MCP
  `vibefocus_bubble_theme_template` / `vibefocus_bubble_style_template` + CLI
  `bubble theme|style template --remote`），与 `validate`/`export`/`create` 同受
  `allowSettingsWrite` 门控；三张表（§2/§3/§4）已同步，不再作为遗留。
- `overlayEnabled` 历史键名与 `overlay.position` 新增 `overlayPosition` 风格不统一；
  后续如统一需同时改 `RunnerAgentSettingsWriteTests` 与既有 `t4`/`t5` 断言，属破坏性变更，暂缓。
- macOS 门禁（`swift build` / `Tests/run_all_tests.sh` / `caffeinate -d swift run VibeFocusTestRunner`）
  需在 macOS 主机验证；Linux 侧仅 `swiftc -parse` 与上述五件套 + 纯逻辑/一致性通道。
