# 发布前审计：单元测试覆盖率与整体架构（2026-12-28，第四十六轮 T1；末次水位刷新：2027-01-01 第五十轮 T4）

> 目标：面向外部发布前的代码质量盘点——先量化覆盖率与架构现状，再按审计清单做重构与补齐。
> 本报告所有数字均可在仓库根目录用给定命令复核；后续 T2/T3/T4 的改动会同步刷新本节。
> 历史轮次各节保留当时的数字作为里程碑记录；**当前水位以 §1 / §2 与 §12（第五十轮）为准**。

## 1. 当前覆盖率水位

### 1.1 macOS CI 全量口径（最近可用基线）

- 来源：CI run `52129922495`（main 上覆盖全量采集，artifact `coverage-report` / `coverage.lcov`）。
  注：随后 2026-12-28 触发的 run `52174871794` 因 GitHub macOS runner 容量约束失败（非代码原因）。
- Sources **246 个文件**：行 **31569 / 34360 = 91.88%**，函数 **4162 / 5013 = 83.02%**；
  0 个 0% 覆盖文件；未覆盖 **2791 行 / 123 文件**。
- 按模块行覆盖：Settings 83.93%、Window 91.11%、App 83.26%、Hook 94.93%、Support 94.45%、
  Bubble 96.08%、HotKey 86.75%、Space 92.41%、Overlay 91.42%、TitleEditor 83.43%、
  TerminalGrid 94.66%、Api 99.48%、SessionRestore 99.70%、Toggle 99.89%、
  Layout 100.00%、Screen 100.00%。
- 未覆盖最大文件（`missed_lines.py` / `coverage_report.py --top`）：
  `SettingsView+InputBubbleSection` 138、`AppDelegate.swift` 133、`CrashSignalHandler` 104、
  `SettingsView+ClaudeHookSection` 81、`LANSettingsView` 73、`SpaceController+SARecoveryAdmin` 68、
  `AppDelegate+Menu` 67、`SettingsView+AgentAccessSection` 67、`AgentCLI` 67、
  `WindowManager+MoveWindow` 62、`WindowManager` 62、`HotKeyManager` 58、
  `HookEventHandler+SessionStart` 52、`ScreenIndexPreferences` 49、`WindowManager+Layout` 49 等。
  归因结构：Settings UI 渲染树（C6）833 行、Window 390、App 335、Hook 237、Support 203、
  Bubble 174、HotKey 145、Space 144、Overlay 111、TitleEditor 111、TerminalGrid 99。

复核命令：
```bash
python3 scripts/coverage_report.py /path/to/coverage.lcov --root . --top 30
python3 scripts/missed_lines.py /path/to/coverage.lcov --root . --json /tmp/missed.json
# CI 全量采集：gh workflow run coverage-verify.yml --ref main
```

### 1.2 Linux 纯逻辑通道口径（本机快速反馈层）

- 清单 `Tests/Linux/pure_logic_files.txt` **101 个源文件**（全仓 268 个 Sources Swift 文件）。
- `bash scripts/linux_pure_logic_coverage.sh`：行 **7443 / 7464 = 99.72%**，
  函数 **1144 / 1225 = 93.39%**，0 个 0% 文件，未覆盖 **21 行 / 9 文件**（全部为 C5 防御兜底/穷举臂，见 §12.3 与 `docs/coverage-exemption-ledger.md` 第五十轮）。
- `bash scripts/linux_pure_logic_tests.sh`：**853 checks 全过**。
- CLI 端到端通道：`bash scripts/linux_cli_harness_tests.sh` **27 checks 全过**；
  `bash scripts/linux_cli_api_e2e_tests.sh` **13 checks 全过**。

```bash
bash scripts/linux_pure_logic_tests.sh
bash scripts/linux_pure_logic_coverage.sh
python3 scripts/coverage_report.py .build-linux-pure/coverage.lcov --root . --top 20
python3 scripts/missed_lines.py .build-linux-pure/coverage.lcov --root . --lines
bash scripts/linux_cli_harness_tests.sh
bash scripts/linux_cli_api_e2e_tests.sh
```

## 2. 单元测试体系盘点

| 层 | 位置 | 规模 | 运行方式 | 本机 Linux 可用 |
|---|---|---|---|---|
| Runner 主断言基线 | `Tests/Runner/`（245 个域文件 + main.swift 839 行） | 389 域 / 429 调用点 / 6746 `check(` 调用 | macOS `swift run VibeFocusTestRunner`；CI `coverage-verify.yml` | ❌（需 macOS 工具链，语法/登记用 `swiftc -parse` + `check_runner_registration.py`） |
| Standalone 脚本测试 | `Tests/Standalone/`（9 文件） | ArchitectureConformance 17 checks（R1–R14，本机 Linux 可编跑）；其余多数可编（RestoreGuard 依赖 CoreGraphics 仅 macOS） | `bash Tests/run_all_tests.sh` | 部分 ✅ |
| Linux 纯逻辑直测 | `Tests/Linux/`（PureLogicTests.swift 853 checks） | 101 源文件 + 平台垫片/HostStubs；另有 CLI harness 27 checks + API E2E 13 checks | `bash scripts/linux_pure_logic_tests.sh` | ✅ |
| Python 工具测试 | `scripts/test_*.py`（30 tests） | 覆盖率解析/脚本行为/注册检查 | `python3 -m unittest discover -s scripts -p 'test_*.py'` | ✅ |
| Swift Testing / XCTest 套件 | `Tests/XCTest/`（72 文件，均 `import Testing`） | 依赖 Xcode Testing 运行时 | `swift test`（完整 Xcode） | ❌（CLT 无运行时，现状保留） |

复核命令：
```bash
python3 scripts/check_runner_registration.py --root .
python3 -m unittest discover -s scripts -p 'test_*.py'
swiftc -parse Tests/Standalone/ArchitectureConformanceTests.swift
```

## 3. 架构现状与热点

- Sources 共 **252 个 Swift 文件 / 52148 行**，按模块：Bubble 21 文件 7050 行、Hook 33 文件 6815 行、
  Settings 33 文件 6235 行、Support 35 文件 6203 行、Window 25 文件 6406 行、App 20 文件 3344 行、
  Space 15 文件 2962 行、TerminalGrid 14 文件 2817 行、Overlay 11 文件 2183 行、SessionRestore 10 文件 1997 行、
  TitleEditor 5 文件 950 行、Toggle 8 文件 1562 行、HotKey 6 文件 1530 行、Api 6 文件 1266 行等。
- **>300 行的文件 50 个**（贡献指南建议 >300 行评估拆分）。TOP 15：
  InputBubbleController 765、WindowManager+MoveWindow 764、InputBubbleLogic 621、
  ToggleEngine+Restore+Stages 592、AgentCLI 570、InputBubbleViews 558、SettingsView+InputBubbleSection 549、
  Doctor 539、RemoteSpoolDrain 506、InputBubbleHistoryPanel 500、InputBubbleAutoShow 481、
  InputBubbleTheme 479、MarkdownLiveRenderPlan 476、HotKeyManager 466、InputBubbleThemeCatalog 461。
  Linux 可编清单里 >300 行的 5 个：HookScriptGenerator 371、HookInstaller 359、CodexHookInstaller 327、
  ClaudeHookPreferences 316、InputBubbleHistoryStore 313（T3 可做职责拆分候选）。
- 架构守护（`Tests/Standalone/ArchitectureConformanceTests.swift`）11 条规则 R1–R11 全零违例，
  覆盖 float/relayout 单出口、AX 帧写、查询缓存失效、管线/执行器唯一入口、显示器索引精确解析；
  缺失项：R6（历史编号留空）、**转义函数无单出口规则**（见下）。
- **重复实现热点（T2 收敛目标）**：
  - POSIX 单引号转义 3 份：`TerminalAutomationScript.shellQuoted`、`SessionCommandBuilder.shellQuoted`、
    `String.sanitizedForShell`（均 `'` → `'\''` 包裹）；
  - AppleScript 反斜杠/双引号转义 5 处内联：`TerminalAutomationScript.appleScriptEscaped`、
    `TitleEditorService.escapingAppleScriptString`、`WindowManager+TerminalContext+iTerm2` 两处、
    `SpaceController+SARecoveryAdmin.makeAdminShellScript`；
  - 其余重复同名函数经扫描多为不同命名空间（不同 enum 的 `decide`/`merge`/`parse`），非同一语义副本。
  - **T2 已收敛（2026-12-29）**：新增 `Sources/Support/ScriptEscaping.swift`（`shellQuoted` /
    `appleScriptQuoted` 唯一出口，纳入 Linux 清单第 82 个文件）；8 处旧入口全部改薄委托
    （TerminalAutomationScript.appleScriptEscaped/shellQuoted、SessionCommandBuilder.shellQuoted、
    String.sanitizedForShell、TitleEditorService.escapingAppleScriptString、
    WindowManager+TerminalContext+iTerm2 两处、SpaceController+SARecoveryAdmin.makeAdminShellScript）；
    ArchitectureConformanceTests 增 R12/R13 守护规则 + 4 条自测（11→15 checks 全过）；
    Linux 通道新增 `t4ScriptEscapingRegressions`（17 checks，577 全过）。

复核命令：
```bash
find Sources -name '*.swift' -exec wc -l {} + | awk '$1>300 && $2!="总计"' | sort -rn | head -30
grep -rn "replacingOccurrences(of: \"\\\\\\\\\"" Sources --include='*.swift'
swiftc -o /tmp/arch Tests/Standalone/ArchitectureConformanceTests.swift && /tmp/arch && rm /tmp/arch
```

## 4. 发布前风险清单（按优先级）

1. **文档误导（T4）**：`CONTRIBUTING.md` 仍写 `swift test` 作为必过命令（CLT 无 XCTest 运行时，
   实际主基线是 `swift run VibeFocusTestRunner` + `bash Tests/run_all_tests.sh`）；README 未列
   Linux 纯逻辑通道与 `Tests/Runner/` 的 388 域规模；CHANGELOG 的 Unreleased 已含主题/样式但
   未记录本轮 6 处修复与第四十六轮审计。
2. **转义逻辑漂移风险（T2）**：5+3 份副本随未来改动任一漏改即注入/断裂语义漂移；收敛单出口并加
   R12/R13 架构守护规则。
3. **超大文件可维护性（T3 评估）**：50 个 >300 行文件，Linux 可编的 5 个为可候选；拆分必须
   职责边界（类型/IO/编排/纯函数）且有测试锁。
4. **macOS CI 全量覆盖率非硬门禁**：`VIBEFOCUS_COVERAGE_MIN` 默认 0，仅报告；发布前建议用
   基线 ratchet（`--baseline docs/coverage-baseline.tsv`）确认不回退。
5. **遗留远端分支**：`origin/test/*` 5 条未合并分支（2026-12-02 旧测试缝提交，其改动已以不同
   提交进入 main，或为当时未合入的旧方案）——不影响 main，但发布前应确认是否需要归档清理。
6. **死代码/零引用**：粗扫未发现单引用 static 函数异常；T3 做一次系统化符号引用核对后归因。


## 5. T3 死代码与重复符号系统扫描（第四十六轮 T3）

复核命令：以下扫描脚本用 `scripts/check_runner_registration.py` 同风格做静态文本扫描
（全仓 `Sources/**/*.swift` 声明 vs `Sources+Tests` 全语料引用计数）：

1. **零引用 `static func`**：658 个唯一静态函数，**0 个零引用**（每个声明至少有一处调用/测试引用）。
2. **零引用顶层 `func`**：43 个顶层函数，**0 个零引用**。
3. **零引用类型**：366 个类型，1 个仅声明处命中 = `VibeFocusApp`（`Sources/AppEntry/AppEntry.swift:7`），
   系 `@main` App 入口由 SwiftUI 运行时启动，**保留**（非死代码）。
4. **小型静态函数体重复扫描**（≤8 行函数体逐字符归一化对比）：
   - `ScriptEscaping.shellQuoted` 薄委托两份（`SessionCommandBuilder.swift:15` / `TerminalAutomationScript.swift:152`）——
     第四十六轮 T2 有意保留的公开入口薄委托，**保留**；
   - `CoordinateKit.cocoaPoint`/`quartzPoint` 与 `cocoaRect`/`quartzRect`——互逆坐标变换公式同形但方向不同，**保留**；
   - `nonEmpty(_:)` 私有 helper 两份（`InputBubbleStyle.swift:226` / `InputBubbleTheme.swift:474`）——文件私有，无行为
     漂移风险；可后续任务收敛到共享工具（暂不改，避免无关改动）；
   - `clampedUserPort(_:defaultValue:)` 两份（`SoundPreferencesModels.swift:88` 无默认值参数 /
     `ClaudeHookPreferences.swift:245` 默认 `defaultPort`）——语义相同但分属 App 偏好与 Hook 偏好两个命名空间，
     且 Runner 有独立断言锁定，**保留**；如需收敛可在后续 rounds 统一到 `ScriptEscaping` 同级的纯工具 enum。
5. **文档与代码漂移**：见 T4（CONTRIBUTING 的 `swift test` 误导、README 测试体系五层、CHANGELOG 本轮修复记录）。

**结论**：全仓无零引用死代码需要删除；疑似重复 3 组均有明确保留理由（薄委托/互逆公式/文件私有 helper）。


## 6. T4 发布前门禁与文档一致性（第四十六轮 T4）

- **ArchitectureConformanceTests**：15 checks 全过（R1–R13 共 13 条规则 + 扫描文件数检查 +
  零违例检查；R12/R13 为第四十六轮 T2 新增的转义单出口规则，自测 4 条在
  `Tests/Standalone/ArchitectureConformanceTests.swift:220-231`）。
- **CONTRIBUTING.md**：移除把 `swift test` 当必过命令的误导（CLT 无 XCTest 运行时），
  改为真实五层门禁：`swift build` 零警告 / `bash Tests/run_all_tests.sh` /
  `swift run VibeFocusTestRunner`（388 域）/ `python3 -m unittest discover -s scripts -p 'test_*.py'`（26 tests）/
  `bash scripts/linux_pure_logic_tests.sh`（577 checks）；Pull Request Process 第 4 步同步更新。
- **README.md / README.zh-CN.md**：开发段补 Python 工具单测与 Linux 纯逻辑通道命令（含
  `linux_pure_logic_coverage.sh`），并写明五层测试体系（Runner 388 域 / Standalone 契约与架构守护 /
  Linux 82 源文件 / scripts 工具单测 / XCTest 仅完整 Xcode）。
- **CHANGELOG.md Unreleased**：Fixed 段新增第四十五轮 6 处真缺陷修复与 T2 转义收敛、
  R12/R13 守护、两个新 Runner 回归域的记录。


## 7. T1（第四十七轮）：>300 行 Linux 可编文件按职责机械拆分

> 原则（docs/robustness-roadmap.md）：机械搬移、零行为变更；每步后 Linux 577 checks + 架构守护
> 15 checks 全绿；新文件一并纳入 `Tests/Linux/pure_logic_files.txt` 保持 99.34% 覆盖率不回落。

| 原文件（行数） | 拆出文件 | 职责边界 | 结果行数 |
|---|---|---|---|
| `Sources/Bubble/InputBubbleHistoryStore.swift` (313) | `InputBubbleHistoryModels.swift` | 数据模型（Status/Entry）+ 纯过滤/翻阅规则（Filter）与 @MainActor 持久化 store 解耦 | 223 + 100 |
| `Sources/Hook/HookScriptGenerator.swift` (371) | `HookHooksJSONGenerator.swift` | bash 脚本模板 vs hooks JSON 字典生成 | 276 + 101 |
| `Sources/Hook/HookInstaller.swift` (359) | `HookHelperFiles.swift` / `ProjectHookInstaller.swift` | 辅助脚本与 hook-config 写入 / settings.json 集成 vs 项目级公开 CLI 门面 | 230 + 120 + 17 |
| `Sources/Hook/CodexHookInstaller.swift` (327) | `CodexHookDocumentTransforms.swift` | 装机/卸载 IO 壳 vs 纯文档变换（installedDocument/uninstalledDocument/mergedHooks/cleanVibeFocusHooks） | 234 + 99 |
| `Sources/Hook/ClaudeHookPreferences.swift` (316) | `ClaudeHookPreferences+Endpoint.swift` | 偏好存储 vs 端点 URL/端口钳制纯函数 | 293 + 29 |

- Linux 清单 82 → **88 个源文件**；行覆盖 **6143/6184 = 99.34%**（函数覆盖率见 `coverage_report.py` 输出）；
- Linux 可编清单中已无 >300 行文件（拆分前 5 个）。
- 第二次拆分（非 Linux 清单，AppKit/SQLite3 依赖）：
  - `Sources/Support/Doctor.swift` 539 → `Doctor.swift` 286 + `Doctor+Entry.swift` 56
    （VibeFocusDoctor 公开入口 + DoctorPaths）+ `Doctor+Reports.swift` 211（报告纯逻辑段 + IO 辅助，
    原 private static helper 改 internal static 供 extension 文件共用）；
  - `Sources/Support/AgentCLI.swift` 570 → `AgentCLI.swift` 106（命令模型）+ `AgentCLI+Router.swift` 217
    （参数解析纯函数）+ `AgentCLI+Execution.swift` 254（退出码/连接配置/执行器）。
- 全仓 >300 行源文件：50 → **43 个**（第四十六轮审计基线 50 个；`MessageViews.swift` 等下轮继续）。


## 8. T2（第四十七轮）：重复 helper 收敛到 TextNormalization

> 第四十七轮总览：第四十六轮 50 个 >300 行源文件 → 本轮拆 7 个（Doctor/AgentCLI 等）后 **43 个**；
> Linux 纯逻辑清单 82 → **89 个源文件**（581 checks 全过），架构守护 R1–R14 共 **17 checks**；
> 修复 3 处 `terminationHandler` 在 `run()` 之后安装的竞态（ShellRunner 上一轮，YabaiClient +
> RemoteSpoolDrain 本轮，Linux t3H 断言 3 连跑复现 1 次后根治）。

- 新增 `Sources/Support/TextNormalization.swift`（`nonEmpty(_:)` + `clampedUserPort(_:defaultValue:)`
  唯一出口，纳入 Linux 清单第 89 个文件）；
- 旧入口全部改薄委托（调用方零改动）：`InputBubbleStyle.swift:226` / `InputBubbleTheme.swift:474`
  的私有 `nonEmpty`；`SoundPreferencesModels.swift:88` 与 `ClaudeHookPreferences+Endpoint.swift:22`
  的 `clampedUserPort`；
- `ArchitectureConformanceTests` 新增 R14 端口钳制公式规则 + 2 条自测（15→17 checks，零违例）；
- Linux 通道新增 `t4TextNormalizationRegressions`（3 checks，581 全过）。


## 8. 第四十八轮（2026-12-30）：气泡主题/样式现状审计 + AI 配置闭环

### 8.1 气泡主题/样式能力矩阵（T1 调研）

| 能力 | 事实源 | 状态 |
|---|---|---|
| 内置主题 10 套（cream/sakura/midnight/terminal/paper/mono + contrast/sunwarm/forest/morandi） | `InputBubbleThemeCatalog.builtins` | ✓ 已实现 |
| 内置版式样式 6 套（standard/compact/relaxed/minimal/wide/dense） | `InputBubbleStyleCatalog.builtins` | ✓ 已实现 |
| 自定义主题文件 ~/.vibefocus/bubble-themes.json（数组/{"themes":[]}/单对象，parent 继承、告警、钳制） | `InputBubbleThemeCatalog.parseUserThemes` | ✓ 已实现 |
| 自定义样式文件 ~/.vibefocus/bubble-styles.json | `InputBubbleStyleCatalog.parseUserStyles` | ✓ 已实现 |
| 设置页主题/样式选择器 + 刷新自定义 + 预览 | `SettingsView+InputBubbleSection.swift:163-260` | ✓ 已实现 |
| 外观策略 system/light/dark | `ThemeAppearanceOverride + InputBubblePreferences.appearanceOverride` | ✓ 已实现 |
| Agent 设置白名单 bubble.theme / bubble.style / bubble.appearance | `AgentSettingsCatalog.swift:142-145,304-325` | ✓ 已实现 |
| CLI bubble theme list / set --id；bubble style list / set --id | `AgentCLI.swift / AgentCLI+Router.swift:156-193` | ✓ 已实现 |
| SKILL.md 指引 AI 写 bubble-themes.json / bubble-styles.json 并启用 | `AgentOnboarding.swift:46-70` | ✓ 已实现 |
| 模板落盘 bubble-themes.example.json / bubble-styles.example.json | `Catalog.writeExampleIfDirectoryExists` | ✓ 已实现 |
| 缺口 1：CLI list 在用户文件不存在时误报告警 | `AgentCLI+Execution.swift:130-132 / 162-164` | 缺陷（T1 修） |
| 缺口 2：SKILL 仅装 Claude (~/.claude/skills)，未覆盖 Codex (~/.codex/skills) | `AgentOnboarding.swift:14-20` | 缺陷（T2 修） |
| 缺口 3：CLI 无 help / skill / mcp 配置命令，AI 只能靠 Setting 页点按钮 | `AgentCLIRouter.swift:39-42` | 缺陷（T2 修） |

### 8.2 T1 缺陷修复：CLI bubble list 缺失文件误报 invalid JSON

- **复现**（最小程序实测）：`/tmp/definitely-no-bubble-themes-*.json` 不存在 → `Data(contentsOf:)` 抛错
  → `?? Data()` 得 0 字节 → `JSONSerialization.jsonObject(with: Data())` 返回 nil → 误命中「不是合法 JSON」
  分支，输出告警 `bubble-themes.json 不是合法 JSON，已忽略全部自定义主题`。CLI 的
  `runBubbleThemeList`（`AgentCLI+Execution.swift:130-132`）与 `runBubbleStyleList`（`:162-164`）都这么写；
  SKILL 明确让 AI 看 warnings 自检文件——未写自定义文件的 AI 反而看到「文件坏了」的假告警。
- **修复**：在 `InputBubbleThemeCatalog.parseUserThemesFile(home:)` / `InputBubbleStyleCatalog.parseUserStylesFile(home:)`
  做「文件不存在 → ([:], []) 零告警；存在则按内容解析（损坏仍告警）」；CLI list 改调用它。
- **回归断言**（Runner 新域 `RunnerAgentCliConfigAndBubbleFixTests`）：
  1. 缺失文件 → 零告警（主题/样式两侧）；
  2. 损坏 JSON → 仍产出「不是合法 JSON」告警；
  3. 合法自定义文件 → 正常解析并保留用户主题/样式行；
  4. `AgentCLI.run(.bubbleThemeList/.bubbleStyleList)` 退出码 0。

### 8.3 T2：AI 配置闭环（CLI help / skill / mcp + Codex 技能目标）

- `AgentOnboarding` 新增 `SkillHost`（claude/codex），路径分别为 `~/.claude/skills/vibefocus/SKILL.md`
  与 `~/.codex/skills/vibefocus/SKILL.md`；保留旧签名 `installSkill(home:port:token:)` 默认 Claude（薄委托），
  新增 host 参数变体；SKILL 正文补 `help` / `skill` / `mcp` 命令与宿主说明。
- `AgentCLICommand` 增加：`help`、`skillList`、`skillInstall(host:)`、`skillUninstall(host:)`、
  `mcpStatus`、`mcpRegister(host:)`、`mcpUnregister(host:)`（全部本地执行，不走 curl）；`AgentCLIRouter`
  新增 `help`/`skill`/`mcp` 顶层动词及 `--host claude|codex|both` 解析；`.usage` 同步更新。
- Linux 通道（`AgentOnboarding` 已在清单）新增双宿主 skill 安装/幂等/卸载/0600 断言；Runner 新域测试 CLI
  解析矩阵、usage 覆盖、本地执行返回码与 JSON。
- 落地位置：`Sources/Api/AgentOnboarding.swift`（`AgentSkillHost` claude/codex、
  `AgentSkillHostSelection`、`skillDirectory/skillFilePath/installSkill/uninstallSkill/isSkillInstalled`
  均加 `host:` 参数默认 `.claude` 保旧调用）；`Sources/Support/AgentCLI.swift`（新增 7 个本地命令）、
  `AgentCLI+Router.swift`（`help`/`skill`/`mcp` 动词、`parseHostSelection`、usage）、
  `AgentCLI+Execution.swift`（`runSkill*/runMcp*/help`）；
  `Tests/Linux/PureLogicTests.swift` `t5SkillHostTests` 10 checks（Linux 591 全过）；
  `Tests/Runner/RunnerAgentCliConfigAndBubbleFixTests.swift` R48-T2 块（CLI 解析矩阵 + 本地执行捕获 stdout）。


## 9. T3（第四十八轮）：气泡主题/逻辑超大文件机械拆分

- 原则：逐字搬移、零行为变更；每步后 ArchitectureConformanceTests（17 checks）、
  `linux_pure_logic_tests.sh`（591 checks）与 Runner 登记全绿。
- `Sources/Bubble/InputBubbleTheme.swift` 477 → `InputBubbleTheme.swift` 209（值模型：
  ThemeHexColor/ThemeColorPair/ThemeFontRole/ThemeFontSpec/BubbleButtonStyle/InputBubbleThemeSpec）+
  `InputBubbleThemeDocument.swift` 274（ThemeAppearanceOverride + BubbleThemeDocument /
  ThemeColorDocument / ThemeFontDocument + InputBubbleThemeResolver）。
- `Sources/Bubble/InputBubbleThemeCatalog.swift` 474 → `InputBubbleThemeCatalog.swift` 279
  （hex 助手/文件路径/内置 10 主题/缓存/字体家族可用性）+ `InputBubbleThemeCatalog+UserFiles.swift` 203
  （reloadUserThemes/parseUserThemes/parseUserThemesFile/生效主题/exampleJSON；decodeDocuments/indented
  由 private 改 internal 供 extension 跨文件调用）。
- `Sources/Bubble/InputBubbleLogic.swift` 621 → `InputBubbleLogic.swift` 237（决策计划）+
  `InputBubbleLogic+Layout.swift` 159（InputBubbleLayout 几何与跟随定位）+
  `InputBubbleLogic+Plans.swift` 235（语音/失焦/休眠/粘贴落地/激活/前台身份/面板构建计划）。
- 全仓 >300 行源文件：43 → 41（第四十七轮基线 43）。


## 10. T4（第四十八轮）：Linux 下真实 Sources 的 CLI 端到端实测（新通道）

> 背景：本机为 Linux，Swift 工具链在 `/opt/swift/usr/bin`（已 symlink 到 `~/.local/bin/swift*`）。
> 全包 `swift build` 在 Linux 因 GCDWebServer(`Foundation.h`)/AppKit 不可编；新增**可执行 CLI
> 镜像通道**用真实 Sources 编译出与 AppEntry 同构的 CLI 入口，跑整条命令链路。

### 10.1 修复（Linux 编译暴露的 2 个真问题）

1. `AgentSkillHost` / `AgentSkillHostSelection` 原为 internal，而 `public enum AgentCLICommand`
   的关联值引用它们 → Swift 报 `enum case in a public enum uses an internal type`；改为 `public`
   （`Sources/Api/AgentOnboarding.swift:11/32`，属性与函数补 public）。
2. T3 拆分后 `InputBubbleThemeCatalog+UserFiles.swift` 跨文件访问 `cachedUserThemes/cachedUserWarnings/
   decodeDocuments` 仍是 `private` → `swiftc` 报 `inaccessible due to 'private' protection level`；
   去 private 改 internal（`Sources/Bubble/InputBubbleThemeCatalog.swift:231/232/255`）。
   （此前只跑了 `swiftc -parse`，它不查可见性；本轮真实编译才发现。）
3. 新增注入缝 `VIBEFOCUS_MCP_BINARY`（`Sources/Api/MCPRegistration.swift mcpBinaryPath`，对齐
   `VIBEFOCUS_YABAI_PATH` 模式）：Linux harness 无 App bundle 内桥二进制 → mcp register 可真实
   走写入链路；生产不设该变量行为不变；Linux `t5McpBinaryEnvSeam` 2 checks 锁定。

### 10.2 新增可执行通道与脚本

- `Tests/Linux/CliStubs.swift`（AppKit/Carbon/CoreGraphics 最小桩：NSFont/NSColor/NSEvent/
  NSApplication/NSParagraphStyle/CGWindowListOption/键码常量）、`Tests/Linux/CliMain.swift`（@main
  入口，与 AppEntry CLI 分发同构，加 `VIBEFOCUS_CLI_HOME` 隔离缝）、`Tests/Linux/shims/
  ApplicationServicesShim.swift` 与 `CarbonShim.swift` 模块垫片。
- `scripts/linux_cli_harness.sh [--build-only] [-- args...]`：编译 102 个真身源文件（纯逻辑清单 +
  AgentApiCore/AgentCLI 三件/CGWindowEntry/LayoutAction/HotKeyConfiguration/主题与样式目录）为
  `.build-linux-pure/linux_cli_harness` 并运行。
- `scripts/linux_cli_harness_tests.sh`：27 条端到端断言（`linux_cli_harness_tests: 27 checks, 27 passed`）：
  - A：help 用法/退 0、非法 `--host` 退 2 + 用法提示、未知动词 `notOurs`、sessions list 空表；
  - B：skill 双宿主初始未装 → install 两宿主 SKILL.md 落盘 0600（frontmatter 与新命令）→ list
    installed=true → 重装 changed=false 幂等 → uninstall 清空两宿主目录（空目录摘除）→ 再卸载幂等；
  - C：mcp register 两宿主写 `~/.claude.json` 的 `mcpServers.vibefocus.command` 与
    `~/.codex/config.toml` 标记块 → status registered=true → 重注册 changed=false → unregister
    摘除两处；损坏/幂等已含；
  - D：bubble theme/style list 缺失文件 → 6 主题/4 样式零告警；合法自定义 JSON → 7/5 + 自定义条目；
    损坏/顶层非对象 → 告警保留。


### 10.3 T2 细化：断言补齐与文档对账

- Linux 纯逻辑新增 2 checks（`Tests/Linux/PureLogicTests.swift t5SkillHostTests`）：
  `generatePrompt` 与 `generateSKILLMarkdown` 携带新命令段与 `--host` 说明；
  旧默认 `host=.claude` 调用路径不变（`skillDirectory/skillFilePath` 缺省仍是 `.claude/skills/vibefocus`）。
  Linux 通道 **593 → 595 checks 全过**。
- 新增 `scripts/test_linux_cli_harness.py`（3 tests）守卫 harness 脚本、桩/垫片文件存在、
  13 个真身源文件在编译清单内、行为脚本包含关键链路断言标记。Python 工具测试 26 → 29 tests。
- 端到端实测摘要（`bash scripts/linux_cli_harness_tests.sh` → 27 checks 27 passed）：
  help 用法退 0；非法 `--host` 退 2；skill 双宿主 `.claude/skills/vibefocus/SKILL.md` /
  `.codex/skills/vibefocus/SKILL.md` 落盘权限 0600、重装 `changed=false`、卸载清空目录；
  mcp 两宿主写入（`~/.claude.json` mcpServers.vibefocus.command、`~/.codex/config.toml`
  标记块）→ status registered=true → 重注册幂等 → unregister 两处摘除；bubble theme/style
  list 缺失零告警 / 合法自定义命中 / 损坏如实告警。
- `/opt/swift/usr/bin/swift*` 已 symlink 到 `~/.local/bin/`（本机 PATH 直接可用）。


## 11. Linux 可编译 / 可运行边界（第四十八轮 T5 结论）

> 问题：vibe-focus 能在 Linux 下编译起来、跑起来吗？

### 11.1 结论（一句话）

**不能整包构建（macOS AppKit/SwiftUI 产品），但可用的「外部能力层」大部分可以在 Linux 真实编译并运行**：
CLI（含 help/skill/mcp 自配置、bubble theme/style list、settings/notify 等 API 转发）与
MCP stdio 桥（initialize/tools/list/tools/call）都已在 Linux 用真实 Sources 编译成可执行文件并端到端跑通；
完整 App（窗口管理/气泡 UI/设置窗）仅限 macOS。

### 11.2 量化：268 个 Swift 文件的可移植面

按 `^import` 分类（无 AppKit/SwiftUI/Cocoa/Carbon/ApplicationServices/UserNotifications/
ServiceManagement/QuartzCore/UniformTypeIdentifiers/Combine/GCDWebServer/CoreFoundation 依赖计可移植）：

- **可移植（Linux 可编）**：124 个文件 / **18,429 行**（占全仓 52,516 行的 35%）；
- **macOS 专有**：144 个文件：`AppKit` 109、`SwiftUI` 46、`ApplicationServices` 24、`Carbon` 14、
  `Cocoa` 9、`UniformTypeIdentifiers` 7、`CoreFoundation` 4、`Combine` 3、`ServiceManagement` 1、
  `UserNotifications` 1、`QuartzCore` 1、`GCDWebServer`（依赖 Foundation.h Objective-C，Linux 无法编）。
- 可移植面按模块：Support 4,119 行、Hook 4,582、TerminalGrid 1,475、SessionRestore 1,159、
  Space 1,156、Window 1,120、App 1,044、Bubble 1,002、Api 1,329（全部）、Overlay 265、Toggle 335、
  TitleEditor 301、Layout 174、Screen 127、HotKey 100、Settings 67。
- 复核命令：
  ```bash
  python3 - <<'PY'
  import glob,re
  mac={'AppKit','SwiftUI','Cocoa','Carbon','ApplicationServices','UserNotifications','ServiceManagement','QuartzCore','UniformTypeIdentifiers','Combine','GCDWebServer','CoreFoundation'}
  ok=tot=0
  for f in glob.glob('Sources/**/*.swift',recursive=True):
      t=open(f).read(); n=len(t.splitlines()); tot+=n
      if not (set(re.findall(r'^import\s+(\w+)',t,re.M)) & mac): ok+=n
  print(ok,tot)
  PY
  ```

### 11.3 已在 Linux 实测跑通的链路（本机 `/opt/swift` 6.1.2 真实编译）

| 链路 | 可执行 | 实测 |
|---|---|---|
| CLI help / skill（Claude+Codex）/ mcp / bubble theme·style list | `.build-linux-pure/linux_cli_harness`（102 真身源文件） | `scripts/linux_cli_harness_tests.sh` **27/27** |
| CLI 转发 App 命令 API（settings get/set、bubble theme/style set、401→4、不可达→3） | 同上 + 本地 127.0.0.1 模拟服务器 | `scripts/linux_cli_api_e2e_tests.sh` A1–A8 全过 |
| MCP stdio 桥（真实 `MCPProtocol` 源，initialize/tools/list/tools/call 真打 curl） | `.build-linux-pure/linux_mcp_harness` | 同上 B1–B5 全过 |
| 纯逻辑内核（81→89+ 源文件；第五十轮后 101 源文件） | `.build-linux-pure/linux_pure_logic_tests` | **853 checks**（本节为第四十八轮快照，当前水位见 §1.2 / §12） |

### 11.4 不能在 Linux 运行的部分（根因与边界）

- AppKit/SwiftUI 视图与窗口管理（109+46 文件）：Linux 无 WindowServer/NSWindow/NSApp；
- AX API（ApplicationServices 24 文件）、Carbon 全局热键（14 文件）、UserNotifications/ServiceManagement/QuartzCore；
- GCDWebServer（`/claude/hook` 监听）: Objective-C 依赖 `Foundation/Foundation.h` 头，Linux 不能编
  （CLI 的 API 路径仍用 curl 已验证；hook server 本身需 macOS 或换实现）；
- 真实 yabai/AX 行为：Linux 无 yabai 与 WindowServer。

因此「本地实际运行」的可运行入口为：
```bash
bash scripts/linux_cli_harness.sh --build-only   # CLI
bash scripts/linux_cli_harness.sh --mcp          # MCP stdio 桥
bash scripts/linux_cli_harness_tests.sh          # CLI E2E 27 断言
bash scripts/linux_cli_api_e2e_tests.sh          # CLI 转发 + MCP E2E 13 断言
bash scripts/linux_pure_logic_tests.sh           # 853 纯逻辑断言（第四十八轮快照为 595，当前水位见 §12）
```


### 11.5 T2 实测：本地模拟 App 服务器 + MCP stdio 桥（已完成）

- `scripts/linux_cli_api_e2e_tests.sh`：Python `http.server.ThreadingHTTPServer` 只绑 `127.0.0.1` 临时端口，
  校验 `X-VibeFocus-Token` 并记录请求；驱动 `.build-linux-pure/linux_cli_harness` 真 curl 转发
  （`settings get`、`bubble theme set --id sakura`、`bubble style set --id compact`、错误 token→401→退出码 4、
  不可达端口→退出码 3），并驱动 `.build-linux-pure/linux_mcp_harness`（真实 `MCPProtocol` 源 + MCPBridge 同构壳）
  跑 `initialize` / `tools/list`（15 工具）/ `tools/call`（`vibefocus_settings` 回读、`vibefocus_settings_set`
  `bubble.style=relaxed` 写穿、必填缺失 `isError:true`）。
- 实测结果：`linux_cli_api_e2e_tests: 13 checks, 13 passed, 0 failed`。
- 结论：Linux 下 **CLI 转发与 MCP stdio 这两条外部能力通道可完整运行**（真 curl + 真 MCPProtocol），
  完整 App（AppKit UI/AX/yabai/GCDWebServer）仍需 macOS。


## 12. 第五十轮（2026-12-30 ~ 2027-01-01）：T1–T4 Linux 纯逻辑残量收口与水位刷新

> 目标链条：T1 RemoteSpoolDrainer 剩余臂 + 2 处真缺陷修复 → T2 可移植源文件扩容 6 个 →
> T3 剩余可达臂补齐 + C5 豁免归因 → T4 刷新文档与 CHANGELOG 水位。所有数字用本节命令实测。

### 12.1 T1：RemoteSpoolDrainer 剩余臂补齐与 2 处真缺陷修复

- 缺陷 1（`0c140b7`）：`HookEventHandler+Notification.makeNotificationContent` 收到空/空白
  `cwd` 时，`URL(fileURLWithPath: "").lastPathComponent` 取到进程当前目录名（Linux 实测
  `"vibe-focus"`），标题误变「Claude 等待输入 · vibe-focus」；改为先 trim，空串按未提供 cwd
  处理。回归：Linux `t6NotificationTests` 6 断言（内容构造三态 + 通知开关/投递失败三臂）。
- 缺陷 2（`5122f06`）：`RemoteSpoolDrainer.runProcess` 用 `readabilityHandler` 攒管道块，Linux
  corelibs 下 70KB 输出 12 连跑实测偶发 `count=24576`（3×8KB 块后 handler 不再回调）导致
  截断；改为 ShellRunner 同款并发 `readDataToEndOfFile` 读线程 + `DispatchGroup` 1s EOF 兜底。
  回归：Linux 大输出 70KB + 12 连跑无截断；Runner `R48-T2b` 2 断言。
- 覆盖臂（`503cf33`）：`applyPreferences` timer 创建/幂等/invalidate、轮询 2s 触发、`drainNow`、
  `replayDeferred`/`finishDrain` 透传 `X-VibeFocus-Token` 头、`startDrain` result nil → 二次
  `muxResetArguments(-O exit)`、`runProcess` 退出后管道 grace 判决（抽 `collectDrainedResult`
  直测）。新增观测缝 `isPolling` / `drainWithinGrace`。断言 652 → 671（+19），
  `RemoteSpoolDrain.swift` 未覆盖行 31 → 0。

### 12.2 T2：Linux 可移植源文件扩容 6 个（`c69106f`）

- 新纳入清单（89 → 95 → 后经 7 个已入清单文件累计 101）：
  `TerminalAutomationScript.swift`、`PaneEnumeration.swift`、`SoundPreferencesModels.swift`、
  `ProjectSoundResolver.swift`、`TerminalGridStore.swift`、`SessionRestoreStore.swift`；
  仅补最小桩（`HostStubs.swift` +30 行、`PlatformShims.swift` +18 行）。
- 断言 671 → 842（+171），全部纯逻辑直测。

### 12.3 T3：剩余未覆盖臂收口（`4cd5c73` + `c3cd305`）

- 可达臂 +11 断言（842 → 853，`t10ResidualCoverageArms`）：
  - `SessionActivityTracker` 冷启动回灌 + prune + persistAsync 后台写回（注入缝
    `storeURLOverride` / `isPersistableOverride` / `makeForTesting()`）；
  - `YabaiClient` 候选命中+缓存 / `findViaBashWhich` 命中 / 两处 `Process.run` 抛错 catch
    （注入缝 `candidatesOverride` / `bashPathOverride` / `resetPathCacheForTesting()`）；
  - `FloatSettle` 默认 sleep/pollSleep 闭包；`AXSelfHeal.spawnRelaunchWatcher` catch
    （`bashPathOverride`）；`PerfMonitor` 周期快照闭包体（`snapshotInterval` 改 var 默认 300s /
    `snapshotPathOverride` / `scheduleSnapshotForTesting(interval:)`）。
  - 所有注入缝生产默认零变更（override 恒 nil / 路径字面量原样），仅测试用。
- 剩余 **21 行 / 9 文件** 全部为 C5 防御兜底/穷举臂（源码旁 `// C5 不可达豁免（…第五十轮）`
  注释 + 台账归因）：
  `HookHooksJSONGenerator` 69,70,84,100；`HookHelperFiles` 47,48,86；
  `CrashContextRecorder+IO` 117,118,204；`MCPRegistration` 208,234；
  `CodexHookInstaller` 186,225；`HookInstaller` 148,218；
  `SessionRestoreStore` 97,98；`TerminalGridStore` 143,144；`FrameWriteExecutor` 211。
- T4 复核时发现 C5 注释写法两处会扰动口径：16 处注释曾误写成 `// // …`，且注释独占行会被
  llvm-cov 计入可执行行（`FrameWriteExecutor` 的 `.writeFailed` 臂注释把 211 拆成 2 行导致
  多算 1 行未覆盖）。已统一为单 `//` 并把 `FrameWriteExecutor` 的注释放到 `convergedRounds = attempt`
  行尾，未覆盖行回到 21 行、口径可复现。

### 12.4 第五十轮实测水位（2026-12-30 ~ 2027-01-01）

| 指标 | 实测值 | 复核命令 |
|---|---|---|
| Linux 纯逻辑清单 | 101 源文件 | `grep -v '^#' Tests/Linux/pure_logic_files.txt \| grep -c .` |
| 行覆盖 | **7443 / 7464 = 99.72%** | `bash scripts/linux_pure_logic_coverage.sh` |
| 函数覆盖 | **1144 / 1225 = 93.39%** | 同上 `coverage_report.py` |
| 未覆盖行 | 9 文件 21 行（全 C5） | `python3 scripts/missed_lines.py .build-linux-pure/coverage.lcov --root . --lines` |
| Linux 纯逻辑断言 | **853 checks**（853 passed, 0 failed） | `bash scripts/linux_pure_logic_tests.sh` |
| CLI harness | **27 checks** 全过 | `bash scripts/linux_cli_harness_tests.sh` |
| CLI API E2E + MCP | **13 checks** 全过 | `bash scripts/linux_cli_api_e2e_tests.sh` |
| Python 工具单测 | **30 tests** OK | `python3 -m unittest discover -s scripts -p 'test_*.py'` |
| Runner 登记 | **389 domains / 429 call sites** | `python3 scripts/check_runner_registration.py --root .` |
| 架构守护 | **17 checks**（R1–R14） | `swift Tests/Standalone/ArchitectureConformanceTests.swift`（Linux 实测 17/17） |
| Sources 规模 | 268 文件 / 52599 行；>300 行 41 个 | `find Sources -name '*.swift' \| wc -l`；`find Sources -name '*.swift' -exec cat {} + \| wc -l` |

macOS CI 全量口径（§1.1，run `52129922495`：行 91.88% / 函数 83.02%）本轮未重新采集
（需 macOS runner，`coverage-verify.yml`），保留为最近可用基线；Linux 纯逻辑通道本轮新增的
6 个真身源文件与注入缝生产默认零变更，不影响既有 CI 全量语句归属。
