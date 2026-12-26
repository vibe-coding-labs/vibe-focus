# UI 逻辑怎么测：三层拆分与四种测试模式（2026-12-02）

> 结论先说：**不需要真的打开窗口、移动窗口、切屏才能测 UI 逻辑。**
> 本仓库把「窗口在主屏/副屏之间怎么走」拆成三层——纯几何/纯决策、注入缝后的执行编排、
> 真机物理生效——前两层在无窗口环境里做穷尽断言，第三层交给真机 E2E 通道。
> 跨屏切换这类高频回归，正是靠前两层的密度把问题挡在合入之前。

## 1. 为什么不能直接驱动真实 UI

直接调 `NSWindow`/AX/yabai 做 UI 测试有三个硬问题：

1. **不确定性**：窗口管理器、动画、焦点、显示器休眠都会让结果抖动；
2. **环境依赖**：CLT-only 环境没有 XCTest/Testing 运行时，CI 也没有用户的副屏拓扑；
3. **不可断言**：真实窗口只会给你「最终在不在主屏」，看不到「先 resize 还是先 move」
   「失败后有没有回滚」这类中间契约——而这些恰恰是 bug 的来源。

所以仓库的做法不是「模拟 UI」，而是**把 UI 行为里的非 UI 事实抽出来，测事实**。

## 2. 三层拆分

| 层 | 内容 | 测试方式 | 代表文件 |
|---|---|---|---|
| L1 纯几何/纯决策 | 帧归属、坐标换算、写序、restore 路由、回滚决策 | 直接调用纯函数，穷尽输入 | `ScreenGeometry`、`CoordinateKit`、`FrameConvergence`、`WindowManager+Toggle+Decision`、`MoveRollbackPlan` |
| L2 执行编排 | 阶段顺序、提前返回、float/apply/post-check、补发、回滚落笔 | 注入 `Deps`/`Environment`，假 IO 跑真实编排 | `MoveToMainPipeline`、`FrameWriteExecutor`、`WindowManager+Toggle+Routes` |
| L3 物理生效 | AX/yabai 真正把窗口搬过去 | 真机 E2E 域（B-state 通道） | `docs/coverage-exemption-ledger.md` |

L1、L2 的断言是确定性的、可在 CI 跑的；L3 不追求逐行覆盖，只追求「通道整体绿」。

## 3. 模式一：把决策抽成纯函数

UI 代码里最容易出错的是「分支选择」，把它们抽成不碰 AppKit 的纯函数后，测试就是
普通值比较。仓库里已经这样做的例子：

| UI 行为 | 纯函数 | 测试 |
|---|---|---|
| 窗口中心落在哪块屏（共边不算、中心优先） | `ScreenGeometry.index(containingCocoa:)` | `RunnerCoordinateGeometryTests`、`RunnerCrossDisplayModuleTests` A |
| Quartz ↔ Cocoa 换算 | `CoordinateKit.cocoaRect/quartzRect/...` | 同上 |
| 先改尺寸还是先移动 | `FrameConvergence.writeOrder` | `RunnerConvergencePipelineTests`、`RunnerCrossDisplayModuleTests` B |
| 失败后是否回滚、回滚到哪 | `MoveRollbackPlan.decide` | `RunnerCrossDisplayModuleTests` D |
| 该 restore / 拉主屏 / 解堵 / 单屏最大化 | `WindowManager.decideRestore` + `route` | `RunnerToggleRoutesSeamTests`、`RunnerCrossDisplayModuleTests` E |
| toggle record 是否仍然有效 | `ToggleRecord.isValid` | `RunnerCrossDisplayModuleTests` E1 |
| 工作区 inset 学习 | `DisplayWorkArea` / `ScreenWorkArea` | `RunnerDisplayWorkAreaTests` |

写新分支时的第一条纪律：**能抽成纯函数的，先抽再写测试**；不要用「UI 不好测」当理由
把决策留在 `@MainActor` 的 I/O 函数里。

## 4. 模式二：环境缝（Deps / Environment）

执行编排本身有副作用，但每个副作用都可以是一个闭包参数。生产调用传 `nil`（走真实实现），
Runner 传假实现，于是同一条编排在测试里可以零窗口跑完。仓库现有的缝：

| 缝 | 覆盖的行为 | 测试样例 |
|---|---|---|
| `ToggleRoutesEnvironment`（23 个闭包） | 解堵移副屏、拉主屏、单屏最大化三条动作的完整编排 | `RunnerToggleRoutesSeamTests`、`RunnerCrossDisplayModuleTests` E |
| `MoveToMainPipeline.Deps`（18 个闭包） | 阶段顺序、AX/P2 双路径、提前返回、origFrame 时机、落账 | `RunnerConvergencePipelineTests`、`RunnerCrossDisplayModuleTests` D |
| `FrameWriteExecutor.Deps`（5 个闭包） | 两段写序、段间等待、补发、收敛裁决 | `RunnerYabaiMoveSeamTests`、`RunnerCrossDisplayModuleTests` C |
| `YabaiMoveEnvironment` / `AXDirectMoveEnvironment` | yabai/AX 通道选择与写后读回 | `RunnerYabaiMoveSeamTests`、`RunnerAXDirectSeamTests` |
| `LayoutApplyEnvironment` / `PostMoveEnvironment` / `SessionRestoreEnvironment` | 布局应用、移动后校验、会话恢复 | 对应的 `*SeamTests` |

缝的设计要求（新增 I/O 时照做）：

- 默认参数 `nil`，生产路径行为零变化；
- 闭包只暴露「输入 → 结果」，不暴露 AXUIElement 内部结构；
- 一个缝对应一组可独立断言的副作用（不要把所有 I/O 塞进一个大闭包）。

## 5. 模式三：可控窗口服务器

有了缝，还需要一个「窗口」来承接写入。`RunnerCrossDisplayModuleTests.swift` 里的
`XDWindowServer` 就是一个 `CGRect` + 写入日志：

```swift
final class XDWindowServer {
    var frame: CGRect
    var writes: [(segment: String, frame: CGRect)] = []
    var resizeMode = "apply"   // "ignore" = 模拟窗口拒绝尺寸写
    func move(to origin: CGPoint) { frame.origin = origin; writes.append(...) }
    func resize(to size: CGSize) { if resizeMode == "apply" { frame.size = size }; writes.append(...) }
}
```

把它注入 `FrameWriteExecutor.Deps`，执行器跑的是**真实的两段编排**（`resizeThenMove` /
`moveThenResize`、段间等待、补发、收敛轮询），断言的是：

- 终帧是否精确等于目标帧；
- 每次写入时窗口中心是否只落在源屏或目标屏（不会短暂归属第三块屏）；
- 尺寸写不生效时，执行器是否如实报 `mismatched` 而不是谎报成功。

这比「打开一个真窗口看它跳不跳」更严格：中间态的顺序和归属都能逐次断言。

## 6. 模式四：模块级组合

单函数测试只能保证「每个零件对」，保证不了「零件接起来对」。模块级套件按生产调用链
把真实模块串起来：

- **A 几何**：屏拓扑 → Quartz/Cocoa 换算 → 归属（含左侧负坐标、上下副屏、三屏 L 型）；
- **B 写序**：拓扑 × 尺寸关系 → `writeOrder` → 两段模拟 → 中间态归属；
- **C 执行**：`writeOrder` → `FrameWriteExecutor` 真实两段 → 收敛/不收敛；
- **D 管线**：`MoveToMainPipeline` 成功/失败 → `MoveRollbackPlan` → 执行器回写原帧；
- **E 决策**：`decideRestore` → `route` → `moveToMainScreen` / `moveStuckWindowToSecondaryScreen` /
  `maximizeFocusedWindowOnSingleDisplay` 的真实动作调用。

这类测试专门抓「单测都绿、组合起来错」的问题，例如：

- 决策说 `moveToMain`、路由却走了 stuck（日志失真，历史上发生过）；
- 管线失败后 `didModifyWindow` 为真但没人回滚（残窗）；
- 写序在某种拓扑下让中间态中心落到第三块屏（「先蹦到错误的屏再蹦回来」）。

## 7. 不测什么：C1–C7 与真机通道

字面 100% 行覆盖在物理上不可达。`docs/coverage-exemption-ledger.md` 把不可测行归为：

- **C1** 生命周期胶水（`main`、`AppDelegate` 启动顺序）；
- **C2** 模态弹窗（`NSAlert.runModal` 阻塞）；
- **C3** 系统授权（AX 权限弹窗、TCC）；
- **C4** 音频（`NSSound`）；
- **C5** 物理不可达（`default:` 防御、平台分支）；
- **C6** SwiftUI 渲染树绑定（body 求值依赖窗口系统）；
- **C7** 生产状态写入（真实 SQLite/文件快照）。

另有一类**不是豁免**的剩余行：**B-env**——只能在真机 E2E 通道（口径②）驱动的
真实面板 / 前台终端 / yabai / AX 写路径。它们的等价决策与编排已在 CLI 层直测，
B-env 只验证「物理生效」。

它们的替代验证是 **B-state 真机 E2E 通道**（SIZE/FLOATSETTLE/GRID_SPACE/GRID_TARGET/
TITLE/HOTKEY/BUBBLE_PANEL/SESSION_RESTORE/AXWRITE/OVERLAY）。发布验收口径是：

1. CLI 可提缝面单测 100%；
2. 真机 E2E 通道全绿；
3. 物理不可达行逐项归因（C1–C7，另列 B-env 真机通道）。

**不要**为了百分比去给 C1–C7 写假测试——那只会把「没验证」伪装成「已验证」。

## 8. 新增一个 UI 分支时的检查清单

1. 先把决策/几何抽成 `nonisolated` 纯函数（已有纯函数就复用）；
2. 给每个 I/O 加一个 `Deps`/`Environment` 闭包，生产默认 `nil`；
3. 在对应域的 `Tests/Runner/RunnerXxxTests.swift` 加断言；跨模块的再加一条模块级组合用例；
4. 在 `Tests/Runner/main.swift` 的 `runAllTests()` 里登记域；
5. 跑 `python3 scripts/check_runner_registration.py --root .`，确认没有孤儿域；
6. 只能在真机验证的，写进豁免台账（C/B 档 + E2E 通道），不要硬测；
7. 门禁：`caffeinate -d swift run VibeFocusTestRunner` + `bash Tests/run_all_tests.sh`，
   再跑覆盖率管线看棘轮是否倒退。

## 9. 当前水位（口径）

- 最近一次可消费的全量 CI artifact（run `46747026529`，2026-12-02，`main@fca3f5c`）：
  **行 85.50%（27539/32208）、函数 80.03%（3587/4482）**，240 个 `Sources/` 文件，
  0 个零覆盖文件（较 `46709389008` +92 行、+15 函数）。
- 该数字已包含 `RunnerCrossDisplayModuleTests`。它主要补的是模块接缝行为，行覆盖
  增量有限（+19 行，含环境抖动），但能挡住「单测绿、组合错」的跨屏回归；其中
  `WindowManager+Layout` 的 `nextDisplay` 循环臂与 `MoveToMainPipeline` 的
  `main_screen` guard 是确定性新增覆盖。
- 水位会随代码变化；以 `scripts/coverage_report.py` 对最新 `coverage.lcov` 的输出为准，
  不要引用文档里的历史数字做闸门。
- 2026-12-02 后续四小轮（refocus 逐候选、SA 恢复编排、看门狗停顿上报、历史环裁剪）把
  「切换周边的失败分支」也纳入 CLI 直测：refocus 的截断/聚焦被拒/未落位/display 缺失，
  SA 恢复的状态机闸门与非 SIP 弱失败，主线程真实冻结 2.5s 驱动的 WARN→ERROR 升级上报，
  以及把停顿历史环裁剪抽成 `PerfMonitorLogic.appendStallHistory` 纯函数后的容量/顺序直测。
  逐行复核见 `docs/coverage-exemption-ledger.md` 第七轮。
- 2026-12-02 第八轮把气泡生命周期入口/委托的守卫臂（空态提交、Enter 换行与提交语义、
  无 panel refocus/settle、失焦两臂、拖动抑制、尺寸/形态通知、脏输入不改绑、
  moved-summon 守卫、热键开关与二次按下、粘贴验证超时兜底、空文本注入门）全部纳入
  CLI 直测（16 条断言）；四个最大缺口文件（`InputBubbleController`、`+Submission`、
  `WindowManager+MoveWindow`、`+Toggle+Routes`）的剩余行逐段归因到 B-env 真机通道或
  C1–C7（见台账第八轮）。
- **第八轮终测水位**（run `46768995743`，2026-12-02，`6b48a96`）：行
  **85.55%（27555/32208）**、函数 **80.10%（3590/4482）**，240 个文件、0 个零覆盖文件。
  气泡域确定性 +63 行（`InputBubbleController` 305→245、`+Submission` 74→71）；
  `WindowManager+MoveWindow` 141→141、`+Toggle+Routes` 84→68 的剩余行全部是
  `environment == nil` 生产分支。同一代码的前一版全量 run `46764570147` 为 85.73%，
  差异来自环境条件分支抖动（Window/Space 共 -59 行），不是回归；做棘轮对比请按
  模块/文件 delta 判读，不要用两次全量的总行数直接相减。
- 2026-12-02 第九轮新开 `runBubbleLifecycleArmTests` 独立域（42 条断言），用注入缝
  把气泡生命周期的真机收尾臂改成 CLI 直测：`showPanel` 真面板编排、`summon` 捕获链
  4 条 beep 拒绝臂、AX 验证上屏后立即 Return、归位在途去重/执行、提交中止两臂、
  语音让位降层、历史回填防蒸发；全程零真实键击、零真实提示音、零生产 DB 写。
  `InputBubbleController` 剩余 24 行、`+Submission` 剩余 13 行已逐段归因到
  B-env/C5/C7（见台账第九轮）。
- **第九轮终测水位**（run `46785096377`，2026-12-02，`b9108d4`）：Sources 240 个
  文件、行 **86.87%（28019/32254）**、函数 **81.08%（3592/4430）**、0 个零覆盖文件。
  四个缺口文件：`InputBubbleController` 245→24、`+Submission` 71→13、
  `MoveWindow` 141→141、`+Toggle+Routes` 68→68。最终头 `04b7f41` 只把提交/归位臂
  的固定泵改成事件等待（全量单进程 Runner 的 yabai 定时器主线程阻塞实测 ~1.5s，
  曾让 case 7 以 2ms 之差误判超时），生产源码零差异。B-env 真机通道本轮仍未重跑
  （无自托管 Mac，GitHub 托管 runner 无 yabai/AX/iTerm2），如实记为「未跑」。
- 2026-12-02 第十轮把气泡生命周期剩余的 moved-summon 身份探测、真实点击监视器、
  autoHide `stopFollowing`、设置窗可见性恢复与生产前台探测纳入 CLI 直测
  （`movedSummonAppProvider` 新缝，断言 42→52）；`InputBubbleController` 24→8、
  `+Submission` 13→10，`restoreSettingsWindowIfNeeded` 3 行被生命周期域覆盖。
  同时记录一次测量副作用并修复：真实 F19 HID 投递会清零系统空闲计时，导致其后的
  UI 门控域诚实跳过；真实投递只保留在最后执行的 finale 域。
- **第十轮终测水位**（run `46795816034`，2026-12-02，`441878c`）：Sources 240 个
  文件、行 **86.69%（27974/32269）**、函数 **81.17%（3596/4430）**、0 个零覆盖
  文件。总行数较第九轮 28019/32254 低 45 行，但气泡两文件确定性净增 19 行
  （24→8、13→10）；差值来自 WindowManager AX/Toggle 环境条件臂的抖动
  （`+Finding`/`+Toggle+FocusResolution`/`+Toggle`/`+Toggle+Routes` 本轮合计多
  79 行未覆盖，CI runner 的 AX 授信/前台窗身份守卫所致），不是业务回归。做棘轮
  对比请按文件 delta 判读。`CGKeyEventPoster` 5 行因 finale 域本轮「无 iTerm2
  真实身份」诚实跳过仍计入剩余；B-env 真机通道本轮仍未重跑，如实记为「未跑」。
- 2026-12-02 第十一轮把跨屏切换周边的分支选择逻辑拆成可注入缝：focus 解析候选
  （截断/聚焦被拒/未落位/display 缺失）、原子帧跨屏闸门（放行/拒绝）、move-to-main
  壳编排（成功/失败/回滚/已在上屏）、toggle fallback（无候选/空帧/owner 消失/自身
  pid 排除/命中/主屏缓存）与网格生产工厂只读闭包。决策分支全部 CLI 直测，真实
  CGWindowList/AX 写仍归 B-env。
- **第十一轮终测水位**（run `46803288421`，2026-12-02，`2cef4f8`）：行
  **88.48%（28668/32399）**、函数 **81.07%（3692/4554）**、0 个零覆盖文件。
  确定性增量：`+Toggle+FocusResolution` 63→0、`TerminalGridController` 282→20、
  `CarbonHotKey` 121→9。B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-02 第十二轮把 `WindowManager+Toggle+Routes` 的三个入口从
  「注入/生产」双份代码改成入口一次解析 `env = environment ?? productionRoutesEnvironment`，
  删除约 95 行重复分支；注入测试从此执行唯一的实现路径。剩余 19 行全部是生产
  工厂里四条真实操作闭包体（float/settle、yabai 写帧、主屏管线、单屏落库），
  归因 B-env。
- **第十二轮终测水位**（run `46805733243`，2026-12-02，`e2d4d69`）：行
  **88.81%（28697/32313）**、函数 **80.88%（3705/4581）**。`Toggle+Routes`
  84→19（+65）；同期 `MoveWindow` 100→60、`WindowManager+Toggle` 74→67 属
  AX/前台窗守卫的环境抖动，不是业务回归，棘轮对比按文件 delta 判读。
- 2026-12-02 第十三轮给设置窗域补了内容注入构造：生产 `shared` 仍用 SwiftUI 全树，
  Runner 注入纯 NSView 内容，绕开 CI 离屏渲染 SwiftUI 树的 AttributeGraph cycle
  硬崩（B268），show/快照钩子/委托回调由此可直测；安装扫描把 `mdfind`/确认框/
  废纸篓/Finder 提成 `InstallationsEnvironment`，后台回调抽成 `applyInstallationScan`。
- **第十三轮终测水位**（run `46809573554`，2026-12-02，`39d71b8`）：行
  **89.37%（28904/32342）**、函数 **81.58%（3747/4593）**、0 个零覆盖文件。
  `SettingsWindowController` 88→9、`SettingsView+Installations` 78→22、
  `TerminalGridController` 20→16。剩余行均为模态弹窗（C2）、真实 Spotlight/
  废纸篓/Finder（B-env）与防御臂。B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-02 第十四轮把崩溃归档函数参数化（默认生产路径，调用方零改动），在临时
  目录直测归档成功/空文件/不存在/目录不可建四条臂；同批补 hook 测试请求的连接失败
  分支与设置窗无 contentView 守卫，并删除 `TitleEditorService` 死属性。
- **第十四轮终测水位**（run `46811609113`，2026-12-02，`3799454`）：行
  **89.39%（28910/32341）**、函数 **81.53%（3744/4592）**、0 个零覆盖文件。
  `CrashSignalHandler` 113→91、`SettingsWindowController` 9→7。剩余 91 行中
  80 行是信号处理器真身（C5），其余为 lazy FD/deinit 与同秒重名防御臂。
  B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-02 第十五轮把三处「生产入口挡住测试」的缺口提缝：`performToggleCore`
  的四路分发提取为 `dispatchToggleRoute` + `ToggleDispatchEnvironment`（动作/冷却/
  审计全可注入，生产 environment=nil 逐行等价）；`SessionWindowRegistry.bind`
  的终端 PID 判定提为注入参数（CI 测试进程不是终端，守卫此前恒拒）；`preview(config:)`
  参数化偏好读取（注入配置不写生产偏好）。新增两个 Runner 域，断言 24 条。
- **第十五轮终测水位**（run `46816803259`，2026-12-02，`0f5bada`）：行
  **89.71%（29036/32367）**、函数 **81.57%（3754/4602）**、0 个零覆盖文件。
  `SessionWindowRegistry` 45→6、`VoiceAnnouncementManager` 50→18、
  `WindowManager+Toggle` 69→40。`ScreenOverlayManager+Display`/`AgentCLI`/
  `Toggle+Routes` 的小幅波动属 AX/前台窗守卫的环境抖动，按文件 delta 判读。
  B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-02 第十六轮给 `announceCompletion` 补 `config:` 重载（none/template/
  audioFile 空路径三臂直测），并覆盖 `preview()` 生产包装器在 none 偏好下的转发；
  删除 `SessionWindowRegistry.completedBindingCount` 死属性。
- **第十六轮终测水位**（run `46820544379`，2026-12-02，`2b3ad22`）：行
  **89.69%（29032/32369）**、函数 **81.50%（3750/4601）**、0 个零覆盖文件。
  `WindowManager+Toggle` 40→33、`VoiceAnnouncementManager` 18→13、
  `SessionWindowRegistry` 6→3；同期 `WindowManager+Finding` 14→34（+20）为
  环境条件臂抖动，总覆盖行净 -4，非业务回归。B-env 真机通道本轮未跑，
  如实记为「未跑」。
- 2026-12-02 第十七轮把 `AppDelegate+Instance` 的生产入口提成可注入缝：
  `findExistingInstance(bundleID:runningApps:currentPID:)`、`applyApplicationIcon(icon:apply:)`、
  `enforceExpectedInstallLocation(environment:)`（bundle 路径/候选探测/open/弹框/诊断全部闭包化）、
  `promptAccessibilityIfNeeded(isGranted:)`；菜单停用后缀提为纯函数
  `layoutConflictSuffix(isLayoutEnabled:conflict:)`。延迟副作用（0.2s terminate、0.4s 打开系统设置）
  留在生产包装器，闭包保持 non-escaping，StrictConcurrency 零告警。新增两个 Runner 域，断言 23 条。
- **第十七轮终测水位**（run `46827411602`，2026-12-02，`654399f`）：行
  **89.81%（29110/32413）**、函数 **81.55%（3761/4612）**、0 个零覆盖文件。
  `AppDelegate+Instance` 78→44、`AppDelegate+Menu` 71→67；同期
  `WindowManager+Finding` 34→14、`Overlay+Display` 35→47（+12）、`Toggle` 33→40（+7）
  属 AX/前台窗守卫的环境抖动，总覆盖行净 +78，棘轮按文件 delta 判读。
  剩余行归因：模态弹窗（C2）、生产 terminate/系统设置调度（C1）、真实菜单动作与状态栏
  构建（C6/UI）、裸二进制无 Info.plist 的版本臂（env）。B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-02 第十八轮补 `HotKeyManager.triggerToggleIfNeeded` 在飞闸门拦截
  （不派发/不复位/不记完成）与 `ScreenOverlayManager.startRefreshTimer` 的
  崩溃循环抑制/自动刷新挂起两臂（不建 Timer），现场属性保存还原，零真实
  toggle/窗口动作。新增 3 条断言，登记两个 Runner 域。
- **第十八轮终测水位**（run `46831028784`，2026-12-02，`9780764`）：行
  **89.92%（29146/32413）**、函数 **81.46%（3757/4612）**、0 个零覆盖文件。
  相对第十七轮净 +36 行且无文件倒退：`Overlay+Display` 47→35、`Toggle` 40→33、
  `HotKeyManager+Monitors` 51→45（B350 在飞闸门臂）、`ScreenOverlayManager`
  52→49（Timer 守卫臂）。B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-02 第十九轮给 `SessionWindowRegistry.init` 加加载期终端判定注入缝
  （默认生产判定；CI 无终端宿主 pid，保留臂此前不可达），并把
  `buildSnapshotsBody` 的列表来源参数化（生产包装取共享控制器），注入假快照
  直测信封行字段与 ISO8601 往返；补 `findState` 内存命中直测。新增 4 条断言，
  登记 `runRegistryInitSeamTests`。
- **第十九轮终测水位**（run `46835237642`，2026-12-02，`87f0496`）：行
  **89.91%（29145/32416）**、函数 **81.60%（3765/4614）**、0 个零覆盖文件。
  确定性增量：`ClaudeHookServer+API` 53→46、`SessionWindowRegistry` 3→2、
  `+Lookup` 3→2；同期 `WindowManager+Toggle` 33→40 等为 AX/前台窗环境抖动，
  按文件 delta 判读。B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-02 第二十轮（B352–B358）把 AX/CG/yabai/NSWorkspace 宿主点系统性提成
  注入 environment：`WindowResolutionEnvironment`（resolveWindow）、
  `WindowLookupEnvironment`（findWindowByPID）、`FocusWindowEnvironment`
  （focusWindowByCGWindowID）、`TerminalTextWalkEnvironment`（terminalScreenText）、
  `SpaceQueryEnvironment`（overlay space 快照/聚焦 space 查询）、
  `YabaiSignalEnvironment`（信号注册/注销）、`TerminalLaunchEnvironment`
  （终端冷拉起等待链），以及 `ScreenIndexPreferences.loadFromSQLite(store:)` 与
  `AgentCLI.windowsListRows` 两处纯提取。默认 nil 路径保持生产真实实现，注入路径
  零真实 AX/CG/yabai 调用；新增 9 个 Runner 域、51 条断言。
- **第二十轮终测水位**（run `46851065258`，2026-12-02，`9e24914`）：行
  **90.46%（29395/32495）**、函数 **81.49%（3794/4656）**、0 个零覆盖文件。
  相对第十九轮净 +250 行：`WindowQuery` 51→3、`+SpaceQuery` 46→1、
  `+WindowResolution` 27→1、`+Signal` 47→25、`TerminalGridController+Automation`
  57→36、`ScreenIndexPreferences` 58→49、`AgentCLI` 19→10；同期 `Overlay+Display`
  35→47 属显示上下文环境抖动，按文件 delta 判读。B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-02 第二十一轮补齐最后 5 行 CLI 可测分支：`AgentCLICommand.apiEndpoint` 的
  snapshotsList / float 端点表两臂，以及 Space 投递写回后目标 space 不收敛的 5s 轮询
  耗尽臂（虚拟时钟，零真实等待）。新增 4 条断言。
- **第二十一轮终测水位**（run `46860398210`，2026-12-02，`21fa791`）：行
  **90.50%（29407/32495）**、函数 **81.53%（3796/4656）**、0 个零覆盖文件。
  相对第二十轮净 +12 行（确定性 5 行 + 环境抖动 7 行）。CLI 可确定性直测分支已全部
  覆盖，余下均为 C1–C7/B-env。B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-02 第二十二轮（B359）把启动链前半段提成
  `AppDelegate.performLaunchPreflight(environment:)`：崩溃处理器安装、启动审计、
  单实例同版本复用/异版本接管（含 SIGTERM 补刀）、AX 竞态自愈四臂、排他锁重试、
  安装位置校验全部闭包化。生产默认 nil 保持真实实现；注入后零信号安装、零进程终止、
  零睡眠、零弹窗，新增 `runLaunchPreflightSeamTests` 17 条断言。
- **第二十二轮终测水位**（run `46868419735`，2026-12-02，`d9cee0e`）：行
  **90.70%（29512/32539）**、函数 **81.12%（3803/4688）**、0 个零覆盖文件。
  相对第二十一轮净 +105 行（确定性 98 行 + 环境抖动 7 行）。剩余均为 C1–C7/B-env；
  B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-02 第二十三轮（B360–B362）补 I/O 与 SQL 失败臂：`capturePreviousCrashFatalDate(fatalPath:)`
  与 `ExitJournal.lastExitReason(filePath:)` 路径参数化（默认即生产路径），成功/不可读
  两臂在临时文件直测；补 `captureTail` 输出不可写、同秒归档碰撞、Doctor 存活实例提示、
  Codex 安装三条 IO 失败臂，以及 `saveToggleRecord` 四条 SQL 失败臂与视图迁移
  `DROP TABLE` 失败回滚。全部落临时目录/临时库，零生产路径写。新增 20 条断言。
- **第二十三轮终测水位**（run `46879809581`，2026-12-02，`ddcd70e`）：行
  **90.92%（29582/32538）**、函数 **81.08%（3801/4688）**、0 个零覆盖文件。
  相对第二十二轮净 +70 行（确定性 53 行 + 环境抖动 17 行）；
  `WindowStateStore+ToggleRecord`、`CrashContextRecorder`、`ExitJournal` 已全文件覆盖。
  剩余均为 C1–C7/B-env；B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-02 第二十四轮（B363）补 SQL step 与 Hook 写入失败臂：
  `insertEventSync` / `saveWindowState` 在 prepare 通过、约束违例的 step 失败下
  安全返回且零落行；helper 脚本目录不可建 / 写入失败、Claude 安装辅助脚本早退、
  Claude/Codex 卸载只读父目录五臂。全部临时目录/临时库，零生产路径写。新增 6 条断言。
- **第二十四轮终测水位**（run `46884368235`，2026-12-02，`c9a5d2c`）：行
  **90.83%（29555/32538）**、函数 **81.14%（3804/4688）**、0 个零覆盖文件。
  相对第二十三轮净 −27 行 = 确定性 +15 行 − 环境抖动 42 行；
  `AuditLogger`、`WindowStateStore+Bindings` 已全文件覆盖。
  剩余均为 C1–C7/B-env；B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-02 第二十五轮（B364）补生产默认闭包体与关闭门：
  `replayDeferred` hook 关闭早退、`convergeFramePolling` 默认 `usleep` 体（非收敛输入）、
  `FrameWriteExecutor` 默认 `pollSleep` 全轮询、`YabaiEnvironmentProbe` 默认
  `fileExists` 闭包，以及 `frontmostAppDescriptor` 形状契约。新增 5 条断言。
- **第二十五轮终测水位**（run `46890219927`，2026-12-02，`4681fd2`）：行
  **90.92%（29583/32538）**、函数 **81.23%（3808/4688）**、0 个零覆盖文件。
  相对第二十四轮净 +28 行 = 确定性 +7 行 + 环境抖动 21 行；
  确定性可测前沿已清空，后续以归因复核与抖动监控为主。
  剩余均为 C1–C7/B-env；B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-02 第二十六轮（B365）补 restore 落位复核与决策便捷包装：
  `performSourcePreSwitch` fresh 拓扑双层通道全失败降级臂、
  `performMoveFailureStage` clamp 重试 + `targetSpace` 可知时的落位复核、
  `shouldRestoreCurrentWindow(store:)` 便捷包装、`MCPRegistration` 生产桥路径
  解析臂、气泡跟随第 5 拍语音让位巡检。新增 5 条断言。
- **第二十六轮终测水位**（run `46899325017`，2026-12-02，`4698432`）：行
  **90.96%（29596/32538）**、函数 **81.16%（3805/4688）**、0 个零覆盖文件。
  相对第二十五轮净 +13 行 = 确定性 +10 行 + 环境抖动 3 行；审计字段断言笔误
  已在 `0debd09` 修正并经定向域 run 验证转 PASS。
  剩余均为 C1–C7/B-env；B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-02 第二十七轮（B366）补 SessionStart 直驱、语音兜底与注入缝：
  `ClaudeHookServer+Request` SessionStart 无上下文 → 409 `no_terminal_context`、
  `announceCompletion` audioFile 非空路径入队与待问尾追加、`speakFallback`
  空消息 + 空模板兜底、`isEnabled=false` 查询早退、`processRunnerOverride`
  注入缝、拓扑不可用 + 缺屏号 `noContext`、幽灵 PID `ps` 兜底命名。新增 8 条断言。
- **第二十七轮终测水位**（run `46919945727`，2026-12-02，`811e0aa`）：行
  **90.98%（29603/32538）**、函数 **81.34%（3813/4688）**、0 个零覆盖文件。
  相对第二十六轮净 +7 行 = 确定性 +10 行 − 环境抖动 3 行；B366 八条断言
  在全量 run 中逐条 PASS，27 条 FAIL 均为已归因环境性断言。
  剩余均为 C1–C7/B-env；B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-03 第二十八轮（B367）补 UPS 自动绑定丢失、无参包装与禁用刷新：
  `resolveSessionBinding` UPS 自动绑定后回读丢失 → `.none`、
  `shouldRestoreCurrentWindow()` 无参包装委托 `ToggleEngine.shared`、
  `applyPreferenceRefresh` 禁用早退与偏好保存 workItem 体（新域
  `runOverlayPreferenceRefreshTests`）。新增 5 条断言。
- **第二十八轮终测水位**（run `46925812495`，2026-12-03，`0f1b32d`）：行
  **91.00%（29608/32538）**、函数 **81.36%（3814/4688）**、0 个零覆盖文件。
  相对第二十七轮净 +5 行 = 确定性 +27 行 − 环境抖动 22 行；B367 五条断言
  在全量 run 中逐条 PASS，27 条 FAIL 均为已归因环境性断言。
  剩余均为 C1–C7/B-env；B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-03 第二十九轮（B368）补浮层不建窗守卫与绑定 DB 兜底：
  输入气泡抑制/崩溃循环熔断在 `showOverlays` 与 `updateOverlaysInPlace` 的四个
  no-op 早退臂、`setEnabled(false)` 隐藏、自定义 yabai 路径命中、信号刷新取消；
  `binding(for:)` 加 `isTerminalPID` 缝后直查有效臂与 DB 兜底有效回填。
  新增 8 条断言（新域 `runOverlayGuardTests`、`runRegistryBindingFallbackTests`）。
- **第二十九轮终测水位**（run `46933058340`，2026-12-03，`e2d4509`）：行
  **91.14%（29655/32539）**、函数 **81.28%（3811/4689）**、0 个零覆盖文件。
  相对第二十八轮净 +47 行 = 确定性 +15 行 + 环境抖动 32 行；函数净 −3
  （确定性 +1 − 抖动 4）；B368 八条断言在全量 run 中逐条 PASS，27 条 FAIL
  与上轮逐条同集。剩余均为 C1–C7/B-env；B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-03 第三十轮（B369）补浮层刷新 fast path 编排：`refreshSpaceIndices`
  加 `environment` 注入缝（贯通全量/焦点/分屏查询），fast path 单次全量查询、
  按 display 分组回写、屏数不符补窗熔断、force 清缓存；新域
  `runOverlayRefreshOrchestrationTests` 6 条断言。
- **第三十轮终测水位**（run `46935128015`，2026-12-03，`78bbdb8`）：行
  **91.15%（29661/32540）**、函数 **81.47%（3820/4689）**、0 个零覆盖文件。
  相对第二十九轮净 +6 行 = 确定性 +29 行 − 环境抖动 23 行；函数净 +9
  （确定性 +5 + 抖动 4）；B369 六条断言在全量 run 中逐条 PASS，25 条 FAIL
  均为已归因环境性断言。剩余以 C1–C7/B-env 为主；B-env 真机通道本轮未跑，
  如实记为「未跑」。
- 2026-12-03 第三十一轮（B370）补屏幕变化 debounce 与 toggle 后刷新：
  `handleScreenChange` 的 debounce work item（清 display 缓存 → 取消挂起信号刷新
  → enabled/熔断门分流）、init 崩溃循环熔断日志、`schedulePostToggleRefresh`
  连发合并与 force refresh 落地；新域 `runOverlayScreenChangeTests` 5 条断言。
- **第三十一轮终测水位**（run `46938721966`，2026-12-03，`7784b7e`）：行
  **91.25%（29692/32540）**、函数 **81.36%（3815/4689）**、0 个零覆盖文件。
  相对第三十轮净 +31 行 = 确定性 +47 行 − 环境抖动 16 行；函数净 −5
  （确定性 +3 − 抖动 8）；`ScreenOverlayManager.swift` 行覆盖达 100%；
  B370 五条断言在全量 run 中逐条 PASS，25 条 FAIL 与上轮逐条同集。
  剩余以 C1–C7/B-env 为主；B-env 真机通道本轮未跑，如实记为「未跑」。
- 2026-12-03 第三十二轮（B371）补浮层偏好刷新三臂：偏好启用空窗口的
  `showOverlays()` 早退、`schedulePreferenceRefresh` work item 弱引用守卫、
  `schedulePreferenceSave` work item 落地（沙箱偏好快照/还原，零窗口）；
  `runOverlayPreferenceRefreshTests` 扩至 8 条断言。
- **第三十二轮终测水位**（run `46947004269`，2026-12-03，`94ab785`）：行
  **91.37%（29733/32540）**、函数 **81.55%（3824/4689）**、0 个零覆盖文件。
  相对第三十一轮净 +41 行 = 确定性 +24 行（`ScreenOverlayManager+Display`
  195→219）+ 环境抖动 17 行；函数净 +9（确定性 +1 + 抖动 8）；B371 五条新断言
  全 PASS，27 条 FAIL = 25 条与上轮同集 + 2 条 `pipeline: blind` 粘贴落定计时抖动。
  剩余均为 C1–C7/B-env。
- 2026-12-03 第三十三轮（全量归因）：可测前沿清零复核——122 个仍有未覆盖行的
  文件、2807 行全部归入 C1–C7/B-env/E2E，逐文件行区间附录见
  `docs/coverage-exemption-ledger.md` 末节。
- 2026-12-03 第三十四轮（B373）把 HotKey 真机 E2E 接入 CI 逐域通道：
  `VIBEFOCUS_HOTKEY_E2E` 是 10 个 E2E 开关中唯一不依赖 yabai/iTerm2/双屏的用例；
  托管 runner 实测 AX=true、真实 `CGEvent.tapCreate` 成功。E2E 补二次注册、真实
  tap reenable 自愈、生产 `setup()` 编排；离线域补 `handleCGEvent` 主键/摆位命中
  （in-flight 闸门拦截，零搬窗零 beep）。其余 9 个 E2E 域前置不满足，保持关闭。
- **第三十四轮终测水位**（run `46954756048`，2026-12-03，`19f21b4`）：行
  **91.62%（29812/32540）**、函数 **81.66%（3829/4689）**、0 个零覆盖文件。
  相对第三十二轮净 +79 行 = 确定性 +92 行（`HotKeyManager+EventTap` 84→144、
  `HotKeyManager` 241→264、`HotKeyManager+CarbonHotKey` 236→245 达 100%）
  − 环境抖动 13 行；函数净 +5（确定性 +11 − 抖动 6）；HotKey 真机 E2E
  15 checks 全 PASS；25 条 FAIL 均为已归因环境性断言。
- 2026-12-03 第三十五轮（B373）补 HotKey 两个零副作用臂：`setupCGEventTap`
  未授权守卫早退（属性注入，零 `tapCreate`）、`resetToDefaultShortcut` 无变化
  早退（零注册/零偏好写/零 beep，仅 CrashContext 审计）。
- **第三十五轮终测水位**（run `46962435568`，2026-12-03，`5e0b2e2`）：行
  **91.71%（29844/32540）**、函数 **81.68%（3830/4689）**、0 个零覆盖文件。
  相对第三十四轮净 +32 行 = 确定性 +10（`HotKeyManager+EventTap` 144→149、
  `HotKeyManager` 264→269）+ 环境抖动 22 行（`WindowManager+Finding` 181→201、
  `WindowManager+AXRead` 84→86）；函数净 +1；新增两条断言全 PASS；27 条 FAIL
  = 25 条与上轮同集 + 2 条 `pipeline: blind` 计时抖动。
- 2026-12-03 第三十六轮（B373）补系统驱动 doctor/diagnostics 分支：`/bin/ls`
  的 `codesign Authority=` 解析（CI 实测 `macOS Software Signing`）、
  `~/Applications` 下缺 Info.plist 的 VibeFocus* 目录跳过、mdfind 非法查询
  （标识符内嵌引号）非零退出兜底。临时目录即时清理，零真实安装改动。
- 2026-12-03 第三十七轮（B373）补 NaN 编码失败臂与六组生产工厂构造体：
  `SessionRestoreStore`/`TerminalGridStore` 的 `JSONEncoder` 拒绝非有限浮点 →
  save 放弃落盘且表不变（两个 C5 文件清零）；AtomicBounds（waitUntil/
  cgWindowBounds/osascript "return 1"）、TitleEditor（只读闭包；设置窗只 hide
  不 restore，避免 `orderFront` 把 SwiftUI 全树拉上屏）、ToggleDispatch
  setCooldown、DockBadge 激活观察者、LaunchPreflight 只读/仅日志闭包。
- 2026-12-03 第三十八轮（B373）补异步生产闭包与 `yabaiKnows`：网格创建
  `sleepNanos(0)`/`activeSpaceIndex`（无 yabai → nil 合法降级）、终端自动拉起
  生产环境对不存在 bundle 放行不拉起、幻影窗 `yabaiKnows` 恒 false。
  测前修正 `069e0fa`：`activeSpaceIndex` 断言不再要求非 nil；TitleEditor
  设置窗删除 `restore` 调用（零窗口纪律 + B268 硬崩风险）。
- **第三十六至三十八轮合并终测水位**（run `46976272102`，2026-12-03，`069e0fa`）：
  行 **92.04%（29950/32540）**、函数 **82.45%（3866/4689）**、0 个零覆盖文件。
  相对第三十五轮净 +106 行 = 确定性 +105 行（C1 −44、C2 −32、B-env −22、
  C5 −8）+ 环境抖动 +1 行（`CGWindowEntry`）；函数净 +36；新增断言全 PASS；
  25 条 FAIL 全部为已归因环境性断言（第三十五轮的两条 `pipeline: blind`
  计时抖动本轮 PASS）。B-env 九个真机域仍无自托管 Mac，如实记为「未跑」。
- 2026-12-03 第三十九至四十轮（B373）补默认参数 thunk、`init?(coder:)` 防御、
  展开行 hitTest 滚动区、`findAppBundlePaths` spawn 失败兜底、`buildHookRequest`
  非法端口抛错与 `sendHookRequest` 同步失败回调、录制态零修饰 keyDown、
  省略 `pollSleep` 的默认 usleep 闭包体，以及 TerminalGrid 结果横幅/快照卡与
  ScreenMinimap 3×4 预览的离屏渲染臂。非法 URL 臂首版（路径含空格/非法百分号）
  CI 实测不抛错——新版 Foundation 会把它们百分号编码；改用负端口（`:-1`）后
  PASS，临时探测工作流已删除。
- **第三十九至四十轮合并终测水位**（run `46996322675`，2026-12-03，`86cd310`）：
  行 **92.18%（29994/32540）**、函数 **82.79%（3882/4689）**、0 个零覆盖文件。
  相对第三十八轮净 +44 行 / +16 函数 = 确定性 +56 行 / +14 函数 + 环境抖动
  −12 行 / +2 函数；新增断言全 PASS；27 条 FAIL（12 域）全部为已归因环境性
  断言。剩余 2546 行全部落在 C1–C7 / B-env / E2E。
- 2026-12-04 第四十一轮（B374）真机门禁红灯根治 + 并发审计批：
  SpaceQueryEnvironment 注入 nil 即信注入（修复「路径缺失」臂在真机静默回退
  真实解析打穿注入缝——overlaySpaceQuery A/H/I/J 四条真机确定性红 ×2 轮，
  CI 假绿掩盖；断言双重可选 `.some(nil)==nil` 恒 false 一并展平修复）、
  `AccessibilityPromptGate` 新锁盒（提示去重原子化，+2 条并发轰炸断言）、
  AuditLogger.insertCount 收 stateLock、SpaceController.displayMatchEpoch
  写回代际、PerfMonitor 快照写盘 .atomic。
- **第四十一轮终测水位（口径切换：本机 CLI 口径基线首轮）**（2026-12-04，
  `e901a92`，本机插桩管线）：行 **90.89%（29614/32583）**、函数
  **82.27%（3852/4682）**、0 个零覆盖文件；Runner 5770/5770 全绿。
  **口径注记**：第三十四至四十轮水位均为 CI 托管 runner 口径（无 yabai +
  `VIBEFOCUS_HOTKEY_E2E=1` 真实 CGEventTap 全家执行）。本机口径天然两向偏离：
  ①本机有 yabai → CI 的「yabai 不可用」降级分支轮空；②HotKey E2E（EventTap
  家族约 200+ 行，第 34 轮的最大确定性增量）在无人值守红线（禁合成键击）下
  不可跑——`HotKeyManager+EventTap` 112 行未覆盖为最大单项。相对第 40 轮
  −1.29pp 主要是口径差非真实倒退。**ratchet 基线自此切换为本机口径**
  （90.89% 为新基线，后续轮次在同口径内棘轮）；同口径 CI 数字已 dispatch
  `coverage-verify.yml`，出数后补记对照。


- 2026-12-27 第四十三轮（Linux 纯逻辑通道扩展 + 未覆盖行审计）：`Tests/Linux/pure_logic_files.txt`
  40→62，新增 `Tests/Linux/PlatformShims.swift` 与 `shims/{CoreGraphics,Darwin}Shim.swift`，
  新增 `scripts/linux_pure_logic_coverage.sh` 产出 Linux 口径 LCOV；基于未覆盖行清单逐文件审计
  复现并修复 6 处真缺陷（`LANHookPreferences.parseLegacyBindings` 越界 `UInt32` 崩溃、
  `HookInstaller.installHooks` 损坏 settings 覆盖写、`MCPRegistration.CodexMCPConfig.removeBlock`
  CRLF 不剥块、`FrameConvergence` 两轮询 interval=0 死循环、`draft prune`/`appendStallHistory`
  负 capacity 崩溃、`CodexHookInstaller` 损坏 hooks.json 安装覆盖写）。Linux 通道 73→83 checks
  全过；台账见 `docs/coverage-exemption-ledger.md` 第四十三轮节。
- 2026-12-27 第四十三轮 T3（Linux 纯逻辑子集覆盖率叠满）：`Tests/Linux/PureLogicTests.swift`
  新增 t3A~t3O 批次断言，73 → **442 checks** 全过；Linux 口径行覆盖 516/4532（11.39%）→
  **4532/4570（99.17%）**；剩余 **38 行**全部逐行归因（防御不可达 / Linux 平台差，见豁免台账
  第四十三轮 T3 节）；`LogStub.swift` 的 SpaceController 补 `VIBEFOCUS_YABAI_PATH` 环境语义以
  对齐生产 YabaiAnimationGuard.shared 闭包。
