# 让 Claude Code 自建 / 校验 / 应用气泡主题与样式（T4）

> 日期：2027-01-02
> 关联：`Sources/Support/AgentCLI.swift`、`Sources/Support/AgentCLI+Router.swift`、
> `Sources/Support/AgentCLI+Execution.swift`、`Sources/Bubble/InputBubbleSpecAuthoring.swift`、
> `Sources/Bubble/InputBubbleSpecReport.swift`、`Sources/Bubble/InputBubbleSpecChain.swift`、
> `Sources/Api/AgentOnboarding.swift`、`Sources/Api/AgentSettingsCatalog.swift`、
> `Tests/Linux/PureLogicTests.swift`、`Tests/Runner/RunnerBubbleThemeTests.swift`、
> `Tests/Runner/RunnerBubbleStyleTests.swift`、`Tests/Runner/RunnerAgentCliConfigAndBubbleFixTests.swift`
> 测试：`scripts/linux_cli_harness_tests.sh`（E 段）、`scripts/linux_cli_api_e2e_tests.sh`（C 段）、
> `scripts/test_linux_cli_harness.py`、`Tests/Linux/PureLogicTests.swift`（`t14BubbleAuthoringTests`）

## 1. 命令面（8 个本地子命令）

全部为**纯本地**命令（不访问 App HTTP API，App 未运行也能用），stdout 只放 JSON，stderr 放人类可读消息。
`bubble theme` 与 `bubble style` 两端完全对称：

| 子命令 | 作用 | 关键参数 |
| --- | --- | --- |
| `bubble theme template` / `bubble style template` | 输出可照抄的完整模板 JSON（即 `exampleJSON()`，可 `json.loads`） | 无 |
| `bubble theme list` / `bubble style list` | 现状：已解析条目 + 本次新增 `fields`（完整字段清单）与 `spec`（字段分类/类型/约束） | 无 |
| `bubble theme export` / `bubble style export` | 导出完整 token 清单 + 当前生效解析结果（主题：activeTheme 全字段；样式：activeStyle + effectiveStyle 组合结果） | 可选 `--id <id>`、`--file <path>`、`--stdin`；无参读本地用户文件 |
| `bubble theme validate` / `bubble style validate` | 结构化校验并返回 `errors`/`warnings`/`exitCode` | `--file <path>` / `--stdin` / 无参校验 `~/.vibefocus/bubble-*.json` |
| `bubble theme create` / `bubble style create` | 以 parent 继承 + `--set` 局部覆写或整条 JSON 写入用户文件 | `--from <parent> --set key=value`（可重复）、`--id <id>`、`--name <name>`、`--file <path>` / `--stdin` |

### 1.1 `--set key=value` 语法

- 值经 `InputBubbleSpecAuthoring.parseScalar`：`true`/`false` → Bool，整数 → Int，小数 → Double，其余 String。
- 点号嵌套键：
  - 主题：`background=#RRGGBB`、`background.light=#..` + `background.dark=#..`（颜色双槽）、
    `headingFontSizes.2=16`、`roleFonts.body.family=Menlo` / `roleFonts.body.size=14` / `roleFonts.body.weight=600`、
    `font.family=..` / `font.size=..` / `font.weight=..`（写进主题 `font` 子字典）、`style.<字段>=..`（写进内联 style 子文档）。
  - 样式：全部 100 个标量字段直接 `barHeight=24`；样式对象上的未知嵌套键原样写入并回 warning。
- 未知顶层键（非字段清单）→ 作为「原样保留的未知键」写入条目（并回一条 warning `未知字段（key），原样保留`），以贴合「保留未知键」契约。

### 1.2 退出码契约

| 退出码 | 含义 |
| --- | --- |
| 0 | 成功（`ok: true`）；validate 无 `errors`、仅 `warnings` 也算成功 |
| 2 | 用法错（Router `.invalid`，含未知子命令/缺参数/重复 `--id`/非法 `--set`） |
| 6 (`operationFailed`) | 校验失败（`errors` 非空）或写入失败（读文件失败、IO 错误、id 冲突等） |
| 3/4/5 | 仅 API 通道使用，本地命令不产生 |

`validate` 的 `errors` 与 `warnings` 映射（对共享解析器的告警字符串分类）：

- **errors**（硬错误，阻止写入）：
  - 非法 JSON（`.invalidJSON`）、顶层非数组/对象（`.topLevelInvalid`）、坏条目（`.badEntry`）、
    缺 id（`.missingID`）、重复 id（`.duplicateID`）、parent 成环（`.cycle`）、parent 缺失（`.missingParent`）、
    解析中断（`.unresolved`）；
  - 色值非法（`xxx.light 色值非法` / `xxx.dark 色值非法`）、未知 buttonStyle（`buttonStyle 未知`）。
  - 多候选 `parents` 里首选不可用但后备可用 → 只算 warning（解析仍成功）。
- **warnings**（宽容告警，写入成功并回显）：越界夹取、字体家族不可用、headingFontSizes 键非法、
  roleFonts 角色未知、gripOffsets 截断、version 非 1、未知键原样保留。

实现上：`InputBubbleSpecAuthoring.classify(warnings:)` 按前缀/子串分类，返回 `(errors, warnings)`。
注意：解析器在成环/缺 parent 时仍会产出 spec（回落 default），validate 必须依据告警判定 errors 而非看 spec 是否存在。

## 2. 实现改动点（文件 / 函数）

### 2.1 `Sources/Bubble/InputBubbleSpecAuthoring.swift`（新，纯逻辑，进 `pure_logic_files.txt`）

`enum InputBubbleSpecAuthoring`：

- `static func parseEntryObject(kind: Kind, data: Data) -> (object: [String: Any]?, error: String?)`：把 `--file/--stdin` 读到的 JSON 解析为单条目对象（主题接受单对象或 `{themes:[...]}` 单元素，样式接受单对象或 `{styles:[...]}` 单元素；其它形态报错；`--file/--stdin` 内容非法 JSON 报 `不是合法 JSON`）。
- `static func buildDocument(kind: Kind, id: String, name: String?, from: String?, sets: [String], baseObject: [String: Any]?, home: String) -> (object: [String: Any], errors: [String], warnings: [String])`：
  - 若 `from` 指定：从内置/用户/已有文件中取 parent 条目的「文档字段」（不做解析后回填；保留用户原 JSON 的可读性），缺省 parent 为 `cream`（主题）/`standard`（样式）；
  - `--set` 逐条应用（嵌套规则同上）；
  - `baseObject`（来自 `--file/--stdin`）优先作为文档字段底，再叠加 `--set`；`--id` 强制覆盖 `id`；
  - 产出可写 JSON 对象（未知键与 `parents`/`version`/`styleRef`/`style` 均原样保留）。
- `static func mergeIntoFile(existingData: Data?, topKey: String, entry: [String: Any]) -> (data: Data?, errors: [String])`：
  - 读原文件顶层 JSON；保留顶层未知键与其它条目对象（含其未知键），仅替换/追加同 id 条目；
  - 顶层非法（非对象/数组）→ 不静默丢弃：报 error 并拒绝写（避免覆盖用户坏文件）。
- `static func classify(kind: Kind, warnings: [String]) -> (errors: [String], warnings: [String])`。
- `static func templateObject(kind: Kind) -> [String: Any]`（解析 `exampleJSON()`）。

### 2.2 `Sources/Bubble/InputBubbleSpecReport.swift`（新，纯逻辑，进 `pure_logic_files.txt`）

`enum InputBubbleSpecReport`：构建「完整 token 清单 + 当前解析结果」的纯值快照，供：
- CLI `export` 输出；
- `AgentSettingsCatalog.readAll()` 的 `bubble` 段（`themeTokens`/`styleTokens`/`resolvedTheme`/`resolvedStyle`/`effectiveStyle` 等）；
- `Tests/Linux/PureLogicTests.swift` 直测。

- `static func themeEntry(_ spec: InputBubbleThemeSpec, home: String? = nil, rawData: Data? = nil) -> [String: Any]`（含 color 双槽 → `["light": "#", "dark": "#"]`、数值、buttonStyle、font、roleFonts、styleBinding 描述；非内置主题且提供 `rawData`/`home` 时回查用户文件原文，保留 `parent`/`parents`/`styleRef`/`styleParent`/内联 `style` 等文档字段）；
- `static func styleEntry(_ spec: InputBubbleStyleSpec) -> [String: Any]`（100 字段全量）；
- `static func fieldSchema(kind:) -> [String: Any]`（字段 → 类型/枚举/范围，硬编码源自值模型常量；与 schema properties 同集合）；
- `@MainActor static func exportPayload(kind: Kind, home: String, id: String? = nil, resolvedOverride: Any? = nil, effectiveOverride: Any? = nil, warnings: [String] = [], errors: [String] = []) -> [String: Any]`（`fields`/`spec`/`resolved`/样式 `effective`/`warnings`/`errors`/`exitCode`）。

### 2.3 `Sources/Support/AgentCLI.swift`

- `public struct AgentCLIBubbleWriteOptions: Equatable, Sendable`（id/name/from/sets/file/stdin）或各 case 关联值。
- `AgentCLICommand` 新增 8 case：
  `bubbleThemeCreate(id: String?, name: String?, from: String?, sets: [String], file: String?, stdin: Bool)`、
  `bubbleThemeValidate(file: String?, stdin: Bool)`、`bubbleThemeTemplate`、`bubbleThemeExport(id: String?, file: String?, stdin: Bool)`；
  样式 4 个对称。
- `apiEndpoint` 的本地 nil 分支、`apiBody` 的 `[:]` 分支同步登记。

### 2.4 `Sources/Support/AgentCLI+Router.swift`

- `usage` 增加 8 子命令与 `--from/--set/--id/--name/--file/--stdin` 说明。
- `parseBubble` / `parseBubbleStyle` 扩展：`template`（无参）、`validate`、`create`、`export` 参数解析；
  - 收集重复 `--set`，校验每项含 `=` 且键非空；`--file` 与 `--stdin` 互斥；未知 flag → `.invalid` 退 2；
  - `export` 允许无参。
- `--set` 值解析在 `InputBubbleSpecAuthoring.parseScalar`（见 2.1）。

### 2.5 `Sources/Support/AgentCLI+Execution.swift`

- `AgentCLI.run` switch 加 8 个本地 case（`OnMain` 包装，`@MainActor` 实现）：
  - `runBubbleTemplate(kind:)`：读 `exampleJSON()`；若 `JSONSerialization` 可解析则 `printJSON` 规范化输出；否则原样 print；
  - `runBubbleExport(kind:id:file:stdin:home:)`：先 `reloadUserThemes(home:)` / `reloadUserStyles(home:)`（读文件不依赖 App），再 `InputBubbleSpecReport.exportPayload`；
  - `runBubbleValidate(kind:file:stdin:home:)`：取输入（`--file` / `--stdin` / 用户文件），调 `parseUserThemes(data:)`/`parseUserStyles(data:)`，`classify`，输出 `{ok, kind, source, count, entries:[id...], errors, warnings, exitCode}`，有 errors 退 6；
  - `runBubbleCreate(kind:id:name:from:sets:file:stdin:home:)`：
    1. 校验 `id`（无 `--id` 时从 `--file/--stdin` 的 `id` 取；仍空 → error；id 不能是内置 id：主题 `knownThemeIDs`、样式 `knownStyleIDs` → error）；
    2. `buildDocument`；
    3. 预校验：把合并后的整份文件数据交给 `parseUserThemes(data:)`/`parseUserStyles(data:)`，classify；有 errors → 不写，输出 JSON 退 6；
    4. 原子写（`atomicWriteUserFile`）：确保 `~/.vibefocus` 目录存在（`createDirectory(withIntermediateDirectories:true)`，目录权限 0700 尽力）；
       临时文件 `path + ".tmp.<pid>.<uuid>"` 写 `0600` 后替换：macOS 用 `FileManager.replaceItemAt`（失败回退 `rename`）；
       Linux 上 `FileManager.replaceItemAt` 的 swift-corelibs 实现会先删目的文件再报错并把 tmp 回滚成旧内容，故 `#if os(Linux)` 直接 `rename(tmpPath, path)`（POSIX 原子替换）；之后 `setAttributes([.posixPermissions: 0o600])` 复核；
    5. 成功后触发 `reloadUserThemes(home:)`/`reloadUserStyles(home:)`（若运行在 App 主线程则同步缓存；不依赖 App 时不影响），输出 `{ok, kind, path, id, action: "created"|"updated", resolved: <spec 摘要>, warnings, errors, exitCode}`；
  - 所有 JSON `prettyPrinted, sortedKeys`，含 `warnings`/`errors`（始终数组）与 `exitCode` 字段（与进程退出码一致）。
- stdin 读取：`FileHandle.standardInput.readDataToEndOfFile()`；`--file` 支持 `~` 展开（`(path as NSString).expandingTildeInPath`），相对路径相对 cwd。

### 2.6 `Sources/Bubble/InputBubbleSpecChain.swift`

- `InputBubbleSpecFieldCatalog` 增加 `themeFieldSchema` / `styleFieldSchema`（或放 `InputBubbleSpecReport`），保持 `themeFields`/`styleFields` 与 schema 一致（47/100，不改字段数）。

### 2.7 `exampleJSON()` 扩展示例（T4 新字段覆盖）

- `InputBubbleThemeCatalog.exampleJSON()`：ocean 增加 `version: 1`、`parents: ["cream","paper"]`；my-paper 增加内联 `style: {"barHeight":24,"rowSpacing":4}` 与 `styleParent: "compact"` 示例；新增第三示例 `ink-frame` 演示 `styleRef: "dense-hint"`（引用样式 id）写法，`_readme` 说明 `styleRef`/`styleParent`/内联 `style` 规则。
- `InputBubbleStyleCatalog.exampleJSON()`：dense-hint 增加 `version: 1`、`parents: ["compact","standard"]`；`_readme` 补 `version/parents` 说明。
- 注意 `_readme` 是 JSON 字符串数组，输出仍为合法 JSON（Runner/脚本会 `json.loads`）。

### 2.8 `Sources/Api/AgentOnboarding.swift`（SKILL.md / 提示词）

- 命令行块补 8 子命令；
- 主题字段表补全 47 字段（含 `version`、`parents`、`styleRef`、`styleParent`、内联 `style`：引用 `Resources/schema/bubble-theme.schema.json` 与 `bubble theme list` 的 `fields`）；
- 样式字段表补 `version`、`parents`（并列出 100 字段可 `bubble style list` 查完整清单）；
- 「3 步创建流」：
  1. `bubble theme template`（看可照抄模板）→ 2. `bubble theme create --id my-ink --from cream --set accent=#1E7FC2 --set background.light=#FFFFFF --set background.dark=#101418`（或 `--file/--stdin`）→ 3. `bubble theme validate` 自检无 errors → `bubble theme set --id my-ink` 或 `settings set --key bubble.theme --value my-ink`；
- 保留既有断言关键词：`bubble-themes.json`、`bubble theme list`、`bubble theme set --id`、`parent`、`skill install`、`http://127.0.0.1:...`、`X-VibeFocus-Token:`。
- 文档保持 `byte` 级「可照抄」：代码块给完整示例与 JSON 片段。

### 2.9 `Sources/Api/AgentSettingsCatalog.swift`（settings / MCP 通道）

`readAll()` 的 `bubble` 段追加（不改 `specs.count == 32`、不加端点/工具，MCP `vibefocus_settings` 自动暴露）：

- `themeTokens: InputBubbleSpecFieldCatalog.themeFields`、`styleTokens: ...styleFields`；
- `themeSchema` / `styleSchema`（字段类型/约束）；
- `resolvedTheme: InputBubbleSpecReport.themeEntry(InputBubbleThemeCatalog.activeTheme(), home: NSHomeDirectory())`、
  `resolvedStyle: InputBubbleSpecReport.styleEntry(InputBubbleStyleCatalog.activeStyle())`、
  `effectiveStyle: InputBubbleSpecReport.styleEntry(InputBubbleStyleCatalog.effectiveActiveStyle())`、
  `themeBinding`（activeTheme.styleBinding 描述）；
- 保留 `availableThemes`/`availableStyles`/`themeWarnings`/`styleWarnings`。

注意：`AgentSettingsCatalog.swift` 不在 `pure_logic_files.txt`，其数据构造依赖 `@MainActor` 的目录；
Linux 侧通过 `InputBubbleSpecReport` 纯逻辑测试 + `linux_cli_api_e2e_tests.sh` 的 mock_app 断言
（mock 的 SETTINGS 增加 `themeTokens`/`resolvedTheme` 等键，MCP 工具回读断言存在）。

## 3. 边界情况

- `--file` 指向不存在/不可读文件 → error + 退 6；`--stdin` 空输入 → `invalidJSON` error。
- 用户文件不存在：create 新建 `{"themes":[...]}`/`{"styles":[...]}`；validate 无参 → `count=0`、`ok=true`、无 errors。
- 用户文件损坏（非 JSON）：create 拒绝写（不覆盖），validate 报 `invalidJSON` error 退 6。
- id 为内置 id（cream/standard 等）：create 拒绝（`id 与内置主题冲突` error 退 6），避免用户条目遮蔽内置。
- `--from` 指向不存在的 parent：validate 阶段即报 `missingParent` error，不写。
- 成环（a→b→a）：validate error，不写。
- 数值越界 / 未知 buttonStyle / 非法色：validate 分别归 warnings（越界）/errors（按钮/色值），按契约退 0 / 6。
- 并发写：临时文件带 pid+uuid，`replaceItemAt`/rename 原子替换；不满足时 fail-safe 保留原文件。
- 权限：目标文件 0600（新建与更新均 `setAttributes` 复核）。
- 未知键保留：顶层未知键、每条对象未知键、`--set` 未知字段写入后原样保留。
- 输出 JSON 始终含 `warnings`（数组，可为空）与 `errors`（数组，可为空）；`sortedKeys` 确定性输出。

## 4. 测试计划

1. `Tests/Linux/pure_logic_files.txt` 加入 `Sources/Bubble/InputBubbleSpecAuthoring.swift`、`Sources/Bubble/InputBubbleSpecReport.swift`。
2. `Tests/Linux/PureLogicTests.swift` 新增 `t14BubbleAuthoringTests()`：
   - classify：各类告警 → errors/warnings 分类矩阵；
   - `buildDocument`：`--from cream --set accent=#1E7FC2 --set background.light=.. --set background.dark=.. --set headingFontSizes.2=16 --set roleFonts.body.family=Menlo --set style.cornerRadius=8`；未知键保留；`--file/--stdin` 基础对象叠加 `--set`；id 校验；
   - `mergeIntoFile`：保留其它条目与顶层未知键、同 id 替换、顶层非法拒绝；
   - `InputBubbleSpecReport`：theme/style entry 与 token 清单字段集合 == `themeFields`/`styleFields`（47/100）；
   - `templateObject` / `templateEntries`：theme/style exampleJSON 含 `version`/`parents`/`styleRef`/`styleParent`/内联 `style`（新字段示例）。
3. `scripts/linux_cli_harness_tests.sh` 新增 E 段（E1… ）：
   - `bubble theme template` / `bubble style template` 输出合法 JSON 且含 `version`/`parents`（stdout 可 json.loads）；退 0；
   - `bubble theme list` / `bubble style list` 输出含 `fields` 长度 47/100；
   - `bubble theme create --id e2e-ink --from cream --set accent=#1E7FC2 --set background.light=#FFFFFF --set background.dark=#101418` → 退 0、JSON `ok:true`、写入文件存在、权限 0600、其它条目保留（预置已有条目+未知键）；
   - `bubble style create --id e2e-dense2 --from compact --set barHeight=24` → 退 0、0600、list 命中；
   - `--file` 与 `--stdin` 两种输入 + `--set` 叠加；
   - 未知键保留：预置用户文件含顶层未知键与条目未知键，create 另一 id 后仍存在；
   - `validate`：合法（无 errors 退 0）、非法 JSON（errors 非空退 6）、非法色（errors 含 `色值非法`）、越界（warnings 含 `越界` 退 0）、未知 buttonStyle（errors 含 `buttonStyle 未知` 退 6）、parent 缺失（errors 含 `parent` 退 6）、成环（errors 含 `成环` 退 6）；`--file` / `--stdin` / 无参 三源；
   - `export`：`ok:true`、`fields` 47/100、`resolved` 存在；
   - 用法错（缺 `--id`、非法 `--set`、未知 flag、`--file`+`--stdin`）退 2。
4. `scripts/linux_cli_api_e2e_tests.sh`：mock_app 的 `SETTINGS` 增加 `themeTokens`/`styleTokens`/`resolvedTheme`/`resolvedStyle` 等键；MCP `vibefocus_settings` 回读断言包含 `themeTokens` 47 项与 `resolvedTheme`；B2 在 T3 后改为 `len(d)==23`（新增 8 个 `vibefocus_bubble_*` 工具），并新增 D1–D14 气泡端点用例。
5. `scripts/test_linux_cli_harness.py` 追加 marker 断言（新子命令、`template`、`validate`、`buildDocument` 关键字在脚本中存在）。
6. Runner 新断言（登记在已有域或新 `Tests/Runner/RunnerBubbleAuthoringTests.swift` 并在 `Tests/Runner/main.swift` 登记）：
   - AgentCLI parse 矩阵（8 子命令、非法参数退 2 契约）；
   - 本地执行捕获 stdout（create/validate/template/export/`list.fields`）；
   - `AgentSettingsCatalog.readAll()` bubble 段 token 清单（47/100）与解析结果键；
   - `AgentOnboarding` 生成文案含新字段表/模板/3 步流关键词；
   - `exampleJSON()` 含 `version`/`parents`/`styleRef`/`style`。
   Linux 侧 `swiftc -parse` 语法检查（Runner 需 macOS 门禁实跑）。

## 5. 风险与回滚

- 风险：Router `usage`/参数误判影响既有 `bubble theme list/set` 断言 → 保留旧分支逐字行为，新增子命令走新函数；`AgentCLICommand` 新 case 必须同步 `apiEndpoint` nil 分支与 `apiBody` `[:]` 分支（编译期穷举保证）。
- 风险：`AgentSettingsCatalog.readAll()` 新增键体积大 → 只加结构化快照（不改变既有键语义、不增 specs/工具数）。
- 风险：Linux `FileManager.replaceItemAt` 的 swift-corelibs 实现会删目的文件后抛错并回滚 tmp → 已改为 `#if os(Linux)` 直接 `rename(tmpPath, path)`，harness E 段实测通过。
- 风险：Linux 未编译 `AgentSettingsCatalog.swift`（依赖 SoundManager/VoiceAnnouncementManager）→ 用纯逻辑 `InputBubbleSpecReport` + e2e mock 断言补位，Runner 侧真测 `readAll()`。
- 风险：`@MainActor` 本地执行在非主线程调用 → 沿用现有 `OnMain`（`DispatchQueue.main.sync` + `MainActor.assumeIsolated`）模式，与 `runBubbleThemeListOnMain` 一致。
- 回滚：改动集中在 AgentCLI 三文件 + Onboarding + SettingsCatalog + 两个新纯逻辑文件 + exampleJSON；`git revert` 单提交即可恢复。schema/字段数 47/100 不动，不触发既有 schema 一致性断言。

## 6. 文档落盘

- 本文档 `docs/design/2027-01-02-bubble-agent-cli-create-validate.md` + `docs/README.md` 索引补一行。
- 若 CHANGELOG 有 Unicode 水位，可在 T5 补记（本任务聚焦功能交付）。
