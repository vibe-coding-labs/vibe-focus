# 覆盖率豁免台账（发布验收口径 · 正式清单）

> **口径裁决**（用户 2026-09-20 选定）：发布门槛 = **① CLI 可提缝面单测 100%** + **② 真机域每块 E2E 通道全绿** + **③ 物理不可达行在本台账逐项归因**。
> 字面意义的 llvm-cov 100.00% 不作验收要求（一小部分代码在单测通道内物理不可执行，见 C5）。
>
> 测量工具：`bash scripts/coverage_test_runner.sh`（llvm-cov，插桩构建+全量 Runner；目录已改小写 scripts/，旧文 Scripts/ 路径自 B324 勘正）。
> Sources 纯净口径自算：`llvm-cov report <bin> -instr-profile=<profdata> Sources` 输出的 Filename 列相对 Sources/（形如 `Settings/...`，无 `Sources/` 前缀），按 Lines 列加权（全口径报告含 Tests 行数会虚高）。
> 刷新命令：跑完覆盖率脚本后对照本台账逐行核对；**每条豁免必须有替代验证通道，否则不得豁免**。
> ⚠️**门禁环境注记**（2026-09-20 B299 后补）：**显示器休眠会使 yabai v7.1.18 的全局聚合查询
> （`-m query --spaces` / `--displays`）确定性截断**（恒返 2 字节 `[` 且 exit 0；按 display 作用域
> 查询正常，唤醒即愈）→ Runner 的 spaceSwitch/spaceQY 两前置确定性红、另 11 个 yabai 依赖块
> 被跳过。**跑 VibeFocusTestRunner / 覆盖率管线前用 `caffeinate -d <命令>` 压住显示休眠**；
> 诊断顺序：`yabai -m query --spaces | wc -c` 等于 2 即中招，`caffeinate -u -t 2` 唤醒即恢复。
> 全绿实证：`caffeinate -d` 下 Runner **3596/3596 全绿**（f00da47）。

## C1 生命周期胶水（启动编排，单进程内不可重入）

| 文件 / 函数 | 近似行数 | 原因 | 替代验证 |
|---|---|---|---|
| AppDelegate.swift `applicationDidFinishLaunching` 全链 | ~200 | 重入即重复启动 hook server/keepalive/定时器，进程内无法隔离 | 生产日常启动即验证；`--diagnose` 报告冒烟 |
| AppDelegate+Instance `findExistingInstance` 双实例分支 | ~10 | 需第二个同 bundleID 运行实例 | 单实例锁 flock 语义已单测（B245 注入三态） |

## C2 真实模态弹窗（CLI runModal 挂死）

| 文件 / 函数 | 近似行数 | 原因 | 替代验证 |
|---|---|---|---|
| AppDelegate+Instance `showWrongLocationAlert` | ~20 | NSAlert.runModal 阻塞 CLI | 错误位置判定分支已单测；弹窗文案真机人工核对 |
| AppDelegate+Menu `presentGridResultIfNeeded` | ~8 | 同上（失败告警框） | 网格成功路径已有真机 E2E（GRID_SPACE/TARGET） |

## C3 系统授权交互（会拉起系统 UI / 提权）

| 文件 / 函数 | 近似行数 | 原因 | 替代验证 |
|---|---|---|---|
| WindowManager+Menu? `notifyAccessibilityPermissionRequired`（beep+打开系统设置） | ~15 | NSSound.beep + NSWorkspace.open 拉起系统设置真窗 | AX 授权翻转记账/自愈决策表已单测；真机授权流人工验收 |
| SpaceController+Recovery `requestScriptingAdditionLoad`（admin 提权弹框） | ~24 | adminWaitsForUser 同步等提权框 | SA 状态机纯函数+load/record 全族已单测（B225） |
| SpaceController+SARecoveryAdmin 提权 osascript 路径 | ~90 | osascript with administrator privileges 真提权 | 状态机闸门已单测；SIP 死路生产实证（永久 blockedBySIP） |
| AXSelfHeal detached 看护自拉起路径 | 部分 | spawn 独立看护进程 | relaunchScript 生成物已单测；真机掉授权自愈闭环已人工验收（2026-09-07） |

## C4 发声 / 音频播放

| 文件 / 函数 | 近似行数 | 原因 | 替代验证 |
|---|---|---|---|
| SoundManager `startPlayback` 家族 | ~40 | 真实出声打扰用户 | resolveSound 加载链已单测（B248 并行批）；静默门已单测 |
| VoiceAnnouncementManager `preview`/TTS 播报出声路径 | ~60 | 同上（AVSpeech/NSSpeechSynthesizer 真发声） | announceCompletion 门 0/队列/模板纯函数已单测；真机人工试听 |
| VoiceAnnouncementManager+LLMSummary 网络编排出声段 | 部分 | 依赖真实 LLM 请求 + 出声 | prompt 构造纯函数已单测（B216） |

## C5 物理不可达（单测通道内无法执行，永久豁免）

| 文件 / 函数 | 近似行数 | 原因（实证） | 替代验证 |
|---|---|---|---|
| CrashSignalHandler `crashSignalHandler` 真身 | ~70 | 末尾 `signal(SIG_DFL)+raise` 一执行即杀进程；async-signal-safe 约束使内部逻辑无法拆桩 | 双缓冲写/读缝已单测（B251）；FATAL 行格式由归档文件真机对账 |
| CrashSignalHandler `installAtExitHandler` 回调体 | 部分 | 仅进程退出时执行，Runner 退出即终止测量 | 注册动作本身幂等不崩已烟测 |
| BacktraceSampler `sampleMainThread` / `captureMainThreadPortOnLaunch` | ~40 | thread_suspend 主线程自采样在测试套件内僵死（跨批次全局态互踩，B230 事故） | 符号化纯函数已单测；生产崩溃归档实测可用 |
| GCD DispatchSourceSignal 投递路径（SpaceController 信号链） | ~30 | CLI 进程结构性不投递（B234 探针实证，解释/编译二进制、主/全局队列均不 fire） | 信号 → 状态迁移逻辑以直调等价函数锁定；生产 SIGUSR1 机制真机验证（B162） |

## C6 渲染树绑定（脱离 SwiftUI 渲染树求值必崩，SIGTRAP 实证）

| 文件 / 函数 | 近似行数 | 原因 | 替代验证 |
|---|---|---|---|
| SettingsView+TerminalGridSection `terminalGridSection` 本体 | ~40 | gridMinimapHeartbeat（TimerPublisher/SubscriptionView）body() 必崩（B229） | 同文件 gridMinimapPanel/refreshGridMinimap/gridTargetSummary 已单测（B249）；真机设置页人工验收 |
| LANSettingsView body 各段（drainer @ObservedObject） | ~51 | SubscriptionView body() 同类崩溃 | spoolDrain 纯逻辑/drainNow 语义由 RunnerSpoolDrain* 锁定；真机设置页人工验收 |
| SettingsView hotKeySection / inputBubbleSection（@EnvironmentObject） | ~30 | 脱离渲染树访问 EnvironmentObject 崩溃（B229） | 热键显示/匹配逻辑已单测；真机人工验收 |
| SettingsView+SessionLists 深层列表段 | 部分 | sessionRegistry → 生产 DB 打开（生产三源库禁写纪律） | Registry 临时库全通道已单测（B230）；真机人工验收 |

## C7 生产状态禁写（写了会污染运行中生产实例）

| 文件 / 函数 | 近似行数 | 原因 | 替代验证 |
|---|---|---|---|
| PerfMonitor `startHeartbeatOnMain` / watchdog 线程 / 心跳循环 | ~60 | while-true 线程 + RunLoop timer 污染测试进程（家法禁令） | measure/record/begin-end/纯函数族已单测；[PERF][STALL] 生产日志真机实证 |
| RemoteSpoolDrain 网络排水路径（drainNow/tick 真发） | ~80 | 需翻 claudeHook 真实 defaults——生产 app 实时读取同一 standard 域（B247 并发污染根因） | spool 落盘/重放预算/生命周期已单测；远程双机转发 E2E 已人工闭环（B123/B124） |
| HookEventHandler handleStop/handleUserPromptSubmit 执行段 | ~110 | 委托真实建窗/移动热路径（B242 裁决：收益 ~100 行 vs 热路径写入侧风险，不值） | 门 0/守卫分支已单测；restore 链真机 E2E 已绿 |


## B311 气泡模块冲刺新增豁免（2026-09-20，待签字）

> 背景：B311 将 Sources/Bubble 全模块从 64.5% 推至 **92.0% 行覆盖**（missed 457→104），
> Logic/Clipboard/ArrivalMover 三文件 100%。新增测试：RunnerBubbleSubmitPipelineTests（B310，
> 提交管线编排+观察缝）与 RunnerBubbleLifecyclePanelTests / RunnerBubbleCoverageSweepTests /
> RunnerBubbleCoverageTailTests / RunnerBubbleCoverageFinaleTests（B311，真面板生命周期+
> 历史面板全流程+视图渲染+AutoShow tick 编排，输入空闲门控）。以下为剩余 104 行的逐块归因：
>
> ⚠️ 环境注记：本轮测量的会话处于**登录屏**（loginwindow 持 SecureEventInput，跨进程 AX
> 恒 -25208、合成 HID 事件被丢弃）——AX 依赖路径按门控自动跳过，健康会话重跑覆盖率即
> 自动转绿（RunnerBubbleSubmitPipelineTests 的 axVerified/timeout 双场景，属门控非豁免）。

| 文件 / 函数 | 近似行数 | 原因（实证） | 替代验证 |
|---|---|---|---|
| InputBubbleController `summon` 焦点捕获链（focusedWindow/windowHandle/cgBounds/showPanel） | ~21 | AX 真实读取：登录屏 AX 全封锁；健康会话需真实终端前台+聚焦窗 | 真机 E2E（B129 闭环/B255 真面板通道）；日常使用 |
| InputBubbleController `summon` no-frontmost/ownApp 守卫臂 | ~8 | 前台 app 恒非 nil 不可造 nil；ownApp 需本 app 真前台（设置页试键场景） | 纯门 InputBubbleSummonGate 已穷尽直测；真机设置页试键人工验收 |
| InputBubbleController+Submission settle AX 验证主链（后台读+main 归决） | ~10 | 自有窗 AX 探针双场景（axVerified/timeout）已入 Runner，登录屏自动跳过=**门控非豁免**，健康会话重跑即绿 | RunnerBubbleSubmitPipelineTests |
| InputBubbleController+Submission autoRestore restore 分支（Task→ToggleEngine.restore 双结局臂） | ~24 | 需共享 SQLite windows 表实记录+实窗移动（C7 生产禁写归口） | ToggleEngine.restore 本体注入式穷尽直测（B157/B237 前批）；GRID_E2E 真机通道 |
| InputBubbleController+Submission `abortFrontmostMismatch` 臂 | 2 | 注释明示不可达（达此处时 frontmostMatches 恒 true） | 纯门 InputBubbleSubmitGate 已穷尽直测 |
| InputBubbleAutoShow tick summon 臂 + move-to-main arrival 编排（扫描/抑制/重定向） | ~55 | 需「活跃会话绑定窗真实跨屏迁移」+归因账本新鲜记录（写生产注册表=C7 归口；迁移=真机域） | 纯门 decideMoveToMainArrival / decideArrivalWhileBubbleOpen / decideArrivalWhileBubbleOpen 已穷尽直测；GRID_E2E/真机 B184 通道 |
| InputBubbleAutoShow `.cached` 臂 / bounds-nil 守卫 | ~6 | .cached 一级未命中下结构性不可达（注释明示）；本机 CG 窗恒带 bounds | 决策表 InputBubbleFrontIdentityPlan 已穷尽直测 |
| InputBubbleHistoryPanel `init?(coder:)` ×3 | 3 | XIB-less 手工视图死模板（保留以满足 NSCoding 契约） | —（物理死代码） |
| InputBubbleHistoryPanel `.settled` 臂 / 监视器 invisible 守卫 / fill nil-handler | ~8 | 真机 key-window 落定语义；fillHandler 在行存在期恒非 nil（防御） | 真机历史面板人工验收 |
| MarkdownLiveRenderPlan 零推进/regex 编译/字体回落防御臂 | ~7 | NSString lineRange 恒含换行（注释明示）；固定 pattern 编译恒成功；Menlo 恒在 | 渲染契约（串逐字一致+属性面）已穷尽直测 |
| DraftStore/HistoryStore JSONEncoder 失败守卫、Preferences `step≤0` 臂、Panel/Controller `screens.first ?? 0` 族 | ~8 | 纯 Codable 不可失败/常量域/显示器恒存在的防御臂 | —（物理不可达） |


## 真机 E2E 通道矩阵（口径②的覆盖面）

| 通道 | 环境变量 | 状态 |
|---|---|---|
| 跨屏移动尺寸保真 | `VIBEFOCUS_SIZE_E2E=1` | ✅ 既有，真机绿 |
| FloatSettle 序列 | `VIBEFOCUS_FLOATSETTLE_E2E=1` | ✅ 既有，真机绿 |
| 网格 Space 投递 | `VIBEFOCUS_GRID_SPACE_E2E=1` | ✅ 既有，真机绿 |
| 网格目标屏编排 | `VIBEFOCUS_GRID_TARGET_E2E=1` | ✅ 既有，真机绿 |
| 终端标题定向改名 | `VIBEFOCUS_TITLE_E2E=1` | ✅ 既有，真机绿 |
| HotKey 三件套（Carbon/tap/monitors） | `VIBEFOCUS_HOTKEY_E2E=1` | ✅ B244 通道，B255 独立复跑绿 |
| **气泡真面板域** | `VIBEFOCUS_BUBBLE_PANEL_E2E=1` | ✅ **B255 新建，真机绿**（summon/dismiss/锚定全链） |
| **SessionRestore 真恢复域** | `VIBEFOCUS_SESSION_RESTORE_E2E=1` | ✅ 既有七腿通道（捕获审计/双屏恢复/claude resume 注入/skipAlive），B257 登记入账 |
| **AXWrite 编排层** | `VIBEFOCUS_AXWRITE_E2E=1` | ✅ **B253 新建，真机绿**（B252 号被并行线占用） |
| **Overlay 家族真窗链** | `VIBEFOCUS_OVERLAY_E2E=1` | ✅ **B301 新建，真机绿**（3628/3628；OverlayWindow 5→1、+Display 100→22、base 87→76；残行=SIGUSR1 处理体 C5+空延迟表功能关死+查询失败分支 getYabaiPath 注入不可达归 C7） |
| SessionRestore 真恢复域 | 待建 | ⬜（restore 链已有真机人工闭环，待 env 门控自动化） |

## ⚠️ 收口运维纪律（B259 联跑实测教训，2026-09-20）

**发布前全量 E2E 必须逐通道单独跑（一次一个环境变量），严禁多通道联跑。**
联跑实测翻车：AXWrite 清场超时 + SessionRestore 前置建窗失败共 9 例红——窗口创建/关闭
竞速 + iTerm2 终止确认框堆积（跑着交互 shell 的窗，close 会挂起等确认）。逐通道跑
（各自 solo）同日全部绿。残留清理配方（确认框堆积时）：yabai 盘点定位 → AppleScript
枚举窗 tty → kill 会话前台进程 → System Events 点 sheet「OK」→ 循环至盘点归零。

本轮演练记录（2026-09-20）：六通道 solo 均绿（SIZE/FLOATSETTLE/AXWRITE/BUBBLE_PANEL/
HOTKEY/SESSION_RESTORE）；联跑 1 轮失败并已清理归零——正式收口按逐通道执行。

## 对照刷新记录（最新实测 vs 口径）

| 轮次 | 日期 | 全口径行 | Sources 纯净口径 | Runner 断言 | 备注 |
|---|---|---|---|---|---|
| B263 轮 | 2026-09-20 | 77.24%（66708 行） | 70.01%（36933 行，missed 11114） | 3410/3410 | 插桩构建 llvm-cov 实测 |
| **B270 终值轮** | 2026-09-20 | 78.15%（67144 行） | 71.61%（37066 行，missed 10523） | 3431/3431 | 全部 E2E 通道当日独立绿；多线并行清扫持续 |
| **B282 复核轮（最新）** | 2026-09-20 | **78.91%**（67746 行） | **72.75%**（37066 行，missed 10103） | 3506/3506 | A 态清单清账推进（B272~B281 六批），签署时点后净提升 +0.76pp 全口径/+1.14pp 纯净 |
| **B312 轮（最新）** | 2026-09-21 | —（本轮仅跑 Sources 口径） | **74.76%**（37971 行，missed 9585；批前 74.66%/9622） | 3839/3839 | A 态清单最后两具名残留清账（B312：SoundManager 残支 45→12 + ScreenIndex 迁移臂 66→60），并清 B311 遗留测试警告 9 条（零警告门禁复原）；全口径列本轮未测，口径以 Sources 纯净为准 |

**低覆盖文件归属核对**（B263 轮，missed≥100 行者全部归位）：

| 文件 | missed | 归属 |
|---|---|---|
| HotKeyManager+Monitors/CarbonHotKey/EventTap | 665 | ✅ 口径②：HotKey E2E 通道（B244 建，B255 复跑绿） |
| SettingsView+LayoutSection / SessionLists | 618 | ⬜ C6 渲染树绑定 + 生产 DB 禁写（台账 C6/C7） |
| WindowManager+AXWrite/MoveWindow/PostMove/Restore/Toggle+Routes/Layout/Toggle | ~1100 | ✅ 口径②：AXWrite E2E（B253）+ SIZE E2E 既有通道 |
| AppDelegate.swift / +Menu | ~300 | ⬜ C1 生命周期胶水 + 菜单构建已测（B249，+Menu 59%） |
| TerminalGridController(+Automation/SpaceDelivery) | ~540 | ✅ 口径②：GRID_SPACE/GRID_TARGET/GRID E2E 通道 |
| InputBubbleController(+Submission) | ~450 | ✅ 口径②：气泡面板 E2E（B255）+ 空态守卫已测（B258 并行） |
| HookEventHandler(+WindowMove/Execute) | ~390 | ⬜ C7 生产状态禁写（B242 裁决留白；守卫分支已测） |
| SpaceController+SARecoveryAdmin/Recovery | ~265 | ⬜ C3 系统授权（提权弹框）+ 状态机已测（B225/B254） |
| TitleEditorService(+Channels) | ~290 | ⬜ C2 真实模态（NSAlert/NSAppleScript）+ TTY/AX 已测（B218/B243） |
| SettingsWindowController | ~107 | ⬜ C2 show() 真窗排序留白 |
| WindowManager.swift 残量 | ~60 | ⬜ C3（notifyAccessibility beep+开系统设置）/部分已测 |
| CrashSignalHandler/ContextRecorder 残量 | ~90 | ⬜ C5 物理不可达（handler raise 即退出）/双缓冲已测（B251） |

> 上表 missed 行数为 B263 轮 llvm-cov 实测近似值；每行归属对应本台账 C1~C7 之一或口径② E2E 通道。新增豁免必须逐条入账。

## 三态清账（B271 轮全量盘点，2026-09-20）

> 轮次实测：全口径 78.41%（67187 行）/ Sources 纯净口径 missed 10523（163 个文件有 missed）。
> 三态定义：**A 可提缝未清**（尚未提缝直测，后续批次认领）/ **B E2E 通道覆盖**（口径②通道真机绿）/ **C 豁免**（C1~C7，见上表）。

### 大块（missed≥50，合计 ≈6900 行）

| 归属 | 文件（missed） |
|---|---|
| B E2E：AXWrite/SIZE 通道（移动域） | WindowManager+Restore(107)/+MoveWindow+PostMove(134)/+Toggle+Routes(184)/+Layout(165)/+Toggle(222)/+MoveWindow(250)/+AXWrite(105)/+TerminalContext(137)；WindowManager.swift(81) |
| B E2E：HotKey 通道 | HotKeyManager+EventTap(239)/+CarbonHotKey(242)/+Monitors(266)/base(182) |
| B E2E：GRID 通道 | TerminalGridController(289)/+Automation(192)/+SpaceDelivery(127)/+TargetResolve(残) |
| B E2E：气泡面板通道 | InputBubbleController(443)/+Submission(188)/InputBubbleHistoryPanel(398 残)/InputBubbleAutoShow(110 残) |
| B E2E：SessionRestore 通道 | SessionRestoreExecutor(164 残)/HookEventHandler+SessionStart(100 残) |
| C1 胶水 | AppDelegate.swift(267) |
| C2 模态 | TitleEditorService(150 残)/+Channels(120 残)/SettingsWindowController(104 残)/AppDelegate+Instance(91 残) |
| C3 授权 | SpaceController+SARecoveryAdmin(100)/+Recovery(129 残)/AppDelegate+Menu(89 残)/+Instance(91 残) |
| C5 物理不可达 | CrashSignalHandler(166 残) |
| C6 渲染树 | SettingsView+LayoutSection(276)/+VoiceAnnouncementSection(315 残)/+SessionLists(120 残)/+CodexSection(175 残)/+ClaudeHookSection(214 残)/SettingsUI(108 残)/ScreenMinimapView(78 残)/+WorkspaceSection(103 残)/+SoundProjectRules(147 残)/+TerminalGridSection(106 残)/+TerminalGridActions(128 残)/+InputBubbleSection(64 残)/+PermissionsSection(71 残)/LANSettingsView(89 残)/+HookTest(76 残)/+Installations(78 残) |
| C7 生产禁写 | HookEventHandler(157)/+WindowMove(154)/+WindowMove+Execute(62)/+WindowResolution(78)/PerfMonitor(74 残)/Overlay ScreenOverlayManager(92 残/+Signal 55 残/+Display 100 残)/SpaceController+Switch(63 残)/+Query(64 残)/+Yabai(70 残)/WindowQuery(55 残)/WindowResolution(31 残) |

### 可提缝未清（A 态清单）

- 小块（missed<50）100 个文件：合计 ≈3600 行，**B271 已逐一归类**，分三组落账如下。

#### A 态·可提缝未清具名清单（下一批起按序认领，≈450 行）

| 文件 (missed) | 提缝方向 |
|---|---|
| ~~WindowManager+Finding (49)~~ | ✅ B299 已清主体：matchedWindowIdentity 尾段提纯（行为逐行等价）后注入候选表，策略 1/2 两日志分支+身份构造编排直测；残 15 行=captureFocusedWindowIdentity 三守卫（无前台 app/无焦点窗/无 handle，14 行）+ findClaudeCodeWindow 真实命中转发 return（1 行）→ 前台环境态留白归 B 态 AXRead 通道 |
| ~~SoundManager (45→12)~~ | ✅ B273 清钳制/往返；✅ B312 清残支：节流臂/免打扰臂（mock 播放口+基线相对计数，对套件先验播放态免疫）/resolve 失败双臂（Runner 无 Sounds 资源实锤）/5s 兜底身份校验（6.5s RunLoop 泵锁「旧闭包不掐新播放」竞态契约）/loadPreferences 缺数据+坏数据双臂（B248 仅可见性提缝 internal+阳性对照防假绿）；残 12 行归因：AppSoundPlayer.play 体=C4 真实发声、NSSound(named:)/Basso 系统音恒在+Bundle Sounds 资源仅装机有=装机态、savePreferences encode catch=Codable 不可失败防御臂 |
| ~~ScreenIndexPreferences (40→66→60)~~ | ✅ B273 已清（savesLegacyUpgrade=false 注入）；⚠️0.0.81 沙箱修复新增 66 行致注记失效（B301 点名待重审）；✅ **B312 复审终局**：enforce 全局→分屏迁移臂 6 行清零（save 恒走沙箱零生产触碰，G1~G3）；残 60 行=load()/save() 生产三源链（SQLite 主源+CFPreferences+UserDefaults）——**0.0.81 沙箱守卫本体**，isProductionAppProcess 在 Runner 恒 false=按设计不可达，强提缝须翻真实 plist/生产库违反 C7 红线 → 归 C7-装机态；替代验证=装机日常+设置页角标人工验收+2026-09-20「屏幕序号无法渲染」生产事故闭环 |
| ~~ClaudeHookServer (25)~~ | ✅ B274 已清（端口守卫低/高双分支直测） |
| ~~WindowManager+Toggle+Decision (28)~~ | ✅ B274 已清（evaluateRestoreDecision 输入收集段注入直测） |
| ~~VoiceAnnouncementManager+RestoreOutcome (27)~~ | ✅ B276 复核改判：plan 纯映射已测（B229），残量=announce 发声接线 → C4 出声豁免 |
| ~~YabaiClient (28)~~ | ✅ B276 复核改判：fallback 链已测（B271），残支=cache/candidates 段执行顺序依赖（先到测试先填充静态缓存，无法稳定认领）→ C7 顺序依赖豁免 |
| ~~SpaceController (27)~~ | ✅ B279 部分清账（refresh 节流窗分支+updateEnabledState 迁移）；余量=后台 fork 应用段归 C7 |
| ~~WindowStateStore+Database (26)~~ | ✅ B299 已清：env 注入缝（VIBEFOCUS_DB_PATH 父目录自动创建）+ 垃圾文件库 WAL/schema/prepare 连锁败 + 第二连接 BEGIN EXCLUSIVE 写锁 BUSY step 失败 + PK 迁移三态（成功含 OR IGNORE 去重/建表失败 windows_v2 被占/拷贝失败回滚 DROP）；残 1 行=home 分支 .vibefocus 建目录（需 HOME 无 .vibefocus，跨测试污染风险不提缝） |
| ~~TargetResolve (23)~~ | ✅ B277 复核改判：selectionPreview 静态缝已测（B106/HookWalk），残支=AX/E2E 域 | TTYWriter (23)✅B278 已清(open 失败分支) / SessionActivityTracker (23)✅B278 已清(prune 年龄容量淘汰+parse 坏条目跳过) / ~~Toggle+Restore+Stages (20)~~ ✅ B299 已清（preMoveSpace=nil 预取跳过 + clamp 重试成功路 restore_clamped 闭环，exactNSScreen 环境门控防假红） / ~~Support+Diagnostics (20)~~ ✅ B299 复核改判：全部为装机态分支 → 豁免台账 C7-装机态（见下） |

#### A 态复核改判·装机态锁死（B299）

| 文件 (missed) | 归因 | 不可达证明 |
|---|---|---|
| Support+Diagnostics (20) | ①BuildCapabilities MISSING 分支：Runner 二进制经同一构建链编译，caps 恒在（missingCaps.isEmpty）→「装机漂移」分支语义上不可达；②execPath "nil"/unreadable 分支：CLI Bundle.main.executableURL 恒非 nil；③codesign/security unable-to-run 分支：/usr/bin 固定路径进程恒存在；④codesign stdout 非空分支：codesign -dv 输出恒走 stderr；⑤findAppBundlePaths mdfind 失败分支：mdfind 恒存在且 exit 0；⑥security stderr 非空分支：需删除 VibeFocus 签名证书（破坏用户钥匙串） | 全部为「装机环境异常」告警分支，触发条件=破坏性改变本机装机状态；替代验证=生产 --diagnose 报告冒烟（B292 logAvailability 先例） |

#### B 态·E2E 通道覆盖（≈900 行，25 文件）

**B300（2026-09-20）B 态清账首批 5 项**：TerminalUsageTracker 22→0（**100%**，合成 NSWorkspace 激活通知直投 workspace 通知中心+RunLoop 泵，零真实激活）、SessionRestorePlanner 6→1、ShellRunner 9→1（幽灵可执行两入口/超时 terminate 两变体/孙进程占管道 grace 两入口）、ToggleEngine 6→2、ClaudeSessionLocator 6→2（五入口缺省 runner 参数路径幽灵输入打穿）；Runner 3585→3614 全绿、全口径 72.50%→73.18%。B 态余量=真机域（按键注入/AX 写/真实面板），归既有 E2E 通道。

**B301（2026-09-20）Overlay 家族 E2E 通道开建**：`VIBEFOCUS_OVERLAY_E2E=1`（Tests/e2e/README 已登记）——真窗链全家+抑制开关+熔断守卫+force refresh 双分支+后台 Task 真实 yabai 落账；默认门禁恒跑离屏生命周期节（不 orderFront）。家族 missed 352→188（E2E 模式实测），TOTAL 全口径 73.18%→73.48%。⚠️复核提示：ScreenIndexPreferences 66 missed 为并行线「进程级持久化沙箱修复」（0.0.81）新增代码，B273 清账注记对该文件失效待重审；+SpaceQuery 残 18 行=yabai 级失败注入经 preferences.yabaiPath 不可达（getYabaiPath 仅消费于 getPerScreenSpaceIndexAsync 单点）归 C7；+Signal 残 55 行=SIGUSR1 处理体（C5，B234 DispatchSourceSignal CLI 不投递）+signalFollowUpRefreshDelays 空表功能关死体。
**B302（2026-09-20）气泡拖拽调宽驱动入通道**：builtPanel 后直驱 beginResizeDrag/applyResizeDrag/finishResizeDrag/applyPanelSize 全链（左上角固定几何对账 InputBubbleLayout 纯函数、未 begin 守卫、量化落账+偏好同步、滑杆联动通道，偏好快照-还原 B84 家法）；零合成鼠标零文本注入。⚠️环境受阻：yabai 新坏法——**id→window 解析全灭**（聚合列表在而 scoped-by-id 全灭，重启 daemon/唤醒均不愈，需注销/重启），锚点建立不可→通道防泄漏前置探针（对既有窗 scoped 探测，不通则建窗前跳过，零泄漏）。InputBubbleController+Panel 维持 B 态待环境愈后重测。
**B312（2026-09-21）A 态清单收官批**：SoundManager 残支 45→12 + ScreenIndexPreferences 复审清迁移臂（详见 A 清单两行）；连带修复 B311 批遗留的 9 条测试警告（Finale 6+Tail 3，零警告门禁复原）；新文件 RunnerSoundScreenPrefsResidueTests.swift 14 断言。门禁：build 零警告 + Runner 3839/3839（普通+插桩双轮）+ Standalone 全过；Sources 纯净 74.66%→74.76%（missed 9622→9585，两靶点 -37 行精确对账）。**A 态具名清单自此清零**：余量全部归 B（E2E 通道）或 C（C1~C7 豁免），后续新代码按「新缺口逐条入账」纪律执行。

InputBubbleController+Panel(34, 拖拽调宽=气泡通道) · SessionRestoreController(18)/Planner(6)/Store(2)/PaneClassifier(1)/RemoteSessionProbe(1)/SSHCommandParser(2, 真恢复通道) · OverlayWindow(5)/+Refresh(18)/+SpaceQuery(18)/SpaceSnapshot(3, overlay 真窗域) · WindowManager+AXRead(8)/+ScreenPosition(4)/+TerminalContext+Helpers(4)/+Toggle+FocusFallback(19, pickFallback 已测+AX 边支) · Space/CoordinateKit+Screen(7)/+Context(21)/+Move(32, toggled=AXWrite/SIZE 通道)/NativeSpaceBridge(18) · Toggle/ToggleEngine(6) · Hook/HookEventHandler+Remote(1)/+Notification(1)/SessionWindowRegistry 三件(21)/SessionPanelLogic(2) · TerminalGrid/ClaudeSessionLocator(6)/ScreenLayoutMapper(1)/TerminalAutomationScript(1)/Store(3)/SelectionResolver(1)/UsageTracker(6) · SettingsView+TitleEditorSection(2)/+HotKeySection(6) · App/TranscriptTail(4)/VoiceManager+Persistence(3)/+Queue(4) · Support/AuditLogger(3)/AXSelfHeal(2)/CGWindowEntry(2)/ExitJournal(4)/FrameConvergence(4)/FrameWriteExecutor(2)/MoveToMainPipeline(5)/ShellRunner(9)/TerminalRegistry(2)/YabaiEnvironmentProbe(2)/Doctor+InstallInventory(7)/BuildCapabilities(1)/CrashRuntimeSnapshot(1) · Layout/LayoutHotKeyTable(2)/WindowLayoutManagerProbe(1) · Hook/HookScriptGenerator(4)/RemoteInstallDeploy(2)/RemoteInstallScriptBuilder(1)/LANHookPreferences(1)

#### C 态·豁免（≈2250 行，36 文件）

| 类 | 文件 (missed) |
|---|---|
| C2 模态 | SettingsView+SoundSection(46)/+TerminalGridSnapshots(48 残) |
| C4 通知 | UserNotificationPoster(34, UN 授权域) |
| C5 物理不可达 | BacktraceSampler(15)/AppDelegate+Sigterm(14, 信号体触发即退) |
| C6 渲染树 | SettingsComponents(18)/+Audio(35)/+Navigation(15)/+Shortcuts(14)/DesignSystem(1)/GridSnapshotWidgets(8)/SettingsView+OverlaySection(32)/+SoundAntiDisturb(23) |
| C7 生产禁写/信号 | ScreenIndexPreferences(40)/HookInstaller(14)/CodexHookInstaller(13)/ClaudeHookPreferences(4)/ClaudeHookServer+Request(6)/SpaceController.swift(27, refresh 内部 fork 编排) |

> 注：SpaceController.swift(27) 原判 A，B271 复核其残支=refreshAvailability 后台 fork 编排内部行（无单测可达入口），改判 C7；SoundManager 残支已由 B312 终局清账（45→12，残量=C4 发声+装机态+防御臂，见 A 清单行）。

## 签字

- [x] 口径②E2E 通道全部建成（AXWrite/气泡面板/HotKey/SessionRestore 真恢复均已登记并真机验证）
- [ ] 豁免条目复核（逐条确认替代验证通道有效）
- [x] 发布前全量 E2E 一轮 + 门禁三绿 + 本台账对照刷新 —— **正式轮已完成（2026-09-20，B265，逐通道 solo）**：
  SIZE 3424/3424 ✅ · FLOATSETTLE 3419/3419 ✅ · AXWRITE 3419/3419 ✅ · BUBBLE_PANEL 3415/3415 ✅ · HOTKEY 3421/3421 ✅ · SESSION_RESTORE 3447/3447 ✅；
  每通道跑后 iTerm2 窗口数回到 42（清场归零）。对照刷新=B263 轮实测（全口径 77.24%/Sources 纯净 70.01%）+ 逐文件归属核对表。

（签署区：用户 / 负责会话，发布前填写）

### 待补签（B299+B300+B301 提请，2026-09-20）

- [ ] B299 豁免增改补签：①Support+Diagnostics 残 20 行改判 C7-装机态（触发=破坏装机：无 caps 二进制/缺 codesign/删证书/mdfind 失效；替代验证=--diagnose 冒烟）；②Finding 残 15 行（前台环境态）/StateStore+Database 残 2 行（HOME 污染风险）留白注记；③门禁环境注记（显示器休眠致 yabai 聚合查询截断，Runner 须 `caffeinate -d`；全绿实证 3596/3596）。②B300（main 8341f62）：B 态五项清账（Tracker 100%/ShellRunner 9→1/Planner 6→1/Locator 6→2/ToggleEngine 6→2，均为单测可达行而非新豁免；B 态余量真机域归既有 E2E 通道）；③门禁环境纪律补全：先 `caffeinate -u` 唤醒再 `-d` 压住（-d 不唤醒已睡屏幕）。Runner 3614/3614 全绿。④B301（main 4848a28）：Overlay 家族 E2E 通道（`VIBEFOCUS_OVERLAY_E2E=1`），家族 352→188 missed；SIGUSR1 处理体归 C5、空延迟表功能关死体、SpaceQuery 注入不可达归 C7；⑤ScreenIndexPreferences 66 行=并行线 0.0.81 沙箱修复新代码，待其责任线重审。Runner 默认门禁 3619/3619+E2E 模式 3628/3628 全绿。**已三次向用户提请（AskUserQuestion 均未应答），待确认后勾选**。
- [ ] B312 补签提请（2026-09-21）：①ScreenIndexPreferences 残 60 行改判 C7-装机态（0.0.81 沙箱守卫本体，强提缝=写真实 plist 违反生产禁写）；②SoundManager 残 12 行归因 C4/装机态/防御臂；③B311 豁免清单（上节）一并提请。Runner 3839/3839，Sources 纯净 74.76%。
- [x] 用户签字：已确认签署（用户于 2026-09-20 验收对话中裁决「可测面 100% + E2E + 豁免台账」口径并确认签署） 日期：2026-09-20

---

## 2026-11-03 CI 逐域覆盖率冲刺（分支 `test/coverage-sprint`）

> **背景**：本会话在 Linux 主机（无 Swift 工具链、工程依赖 AppKit/碳素），AGENTS.md 门禁
> （`swift build` 零警告 + Standalone + Runner）只能在 macOS 执行。为把「可提缝面 100%」
> 的度量真正跑起来，新增 GitHub macOS 通道 `.github/workflows/coverage-verify.yml`：
> 构建零警告 → Standalone → **逐域隔离 + llvm-cov 全量覆盖率**（artifact：
> `coverage-report.txt` / `coverage.lcov`）。

### 采集机制（本轮新增，均为测量通道改动，不改生产语义）

| 机制 | 目的 | 位置 |
|---|---|---|
| `VIBEFOCUS_PER_DOMAIN_RUN=1` 逐域独立进程 | 单域挂起/崩溃只损失该域 profraw，不再整轮归零 | `scripts/coverage_test_runner.sh` |
| 域清单从 `runDomain("…")` 注册表提取、按注册顺序去重 | 新域免维护第二份清单 | 同上 |
| `VIBEFOCUS_PER_DOMAIN_TIMEOUT`（默认 120s，CI 180s）+ `…_TIMEOUT_OVERRIDES` | 合法慢域（真实 curl 打环 300s）单独放宽，其余按时兜底 | 同上 + workflow |
| UI 域子进程结束后回收 `/tmp/vibefocus-e2e.lock` | SIGKILL 超时域不会让后续 UI 域连锁 exit 3（实测 7 域连锁归零） | 同上 |
| 逐域进程启动 `_ = NSApplication.shared` | 隔离进程里 NSApp 为 nil，摸 AppKit 的域会隐式解包崩溃 | `Tests/Runner/main.swift` |
| 互斥锁释放/看门狗预算 | 全局 80 分钟预算耗尽即停后续域，已采 profraw 照常出报告 | workflow |

### 测试手法修正（2026-11-03 实测取证）

- **AX 自读死锁**：主线程对**自身进程** `AXUIElementCreateApplication(ownPID)` +
  `CopyAttributeValue` 会自阻塞（AX 应答需要主线程 run loop，而线程正卡在调用里）——
  `BubbleSubmitPipeline` 整域 120s 超时零 profraw 的根因。修法：后台线程探测 + 主线程
  有界等待并泵 RunLoop；需要「AX 必失败」时改用**幽灵 pid 999999**（不存在进程，AX 立即
  返回错误），顺带覆盖 `resolveWindow` 四级退化链的 none 尾路。
- **渲染域逐 tab 拆进程**：设置页 7 个 tab 同进程连续渲染时，每次 `onAppear`（登录项
  AppleScript / SMAppService / spaceAvailability / 安装扫描 mdfind）在 CI 实测 2~28s，
  累计 >120s 超时。修法：拆成 7 个逐 tab 独立域（`runSettingsTab*RenderTests`）。
- **快照渲染改自建离屏窗**：共享设置窗在 CI 上 `cacheDisplay` 触发
  `AttributeGraph: cycle detected` 硬崩（Trace/BPT trap）。修法：`NSWindow` + 纯 `NSView`
  自建离屏窗，独占覆盖 layer / 非 layer / 空 bounds 三分支。
- **合成 Carbon 事件**（新域 `runHotKeyCarbonEventTests`）：`CreateEvent` +
  `SetEventParameter(typeEventHotKeyID)` 直投 `handleHotKeyEvent`，覆盖缺参/签名不符/
  未知 id/录制外分派；主 toggle 键只走去重门 skip 臂，**不注册任何系统热键、不进入
  .accept 真搬窗路径**。

### 新增域（本批）

| 域 | 覆盖目标 | 真机安全边界 |
|---|---|---|
| `runWindowResolutionFallbackTests` | `resolveWindow` 四级退化链（fast→exactID_scan→windowNumber→title→none） | 幽灵 pid，零真实窗口读写，无 env 门 |
| `BubbleHistoryPanelController`（UI 门） | 历史面板控制器：open/refresh/搜索/范围/展开/复制/删除/填充/回车填充/清空两段确认/关闭 | 真开我方 NSPanel；用户 2 分钟内有输入则诚实跳过 |
| `runHotKeyCarbonEventTests` | Carbon 处理器装配 + 事件分派分支 | 零系统热键注册、零真实 HID |

### 口径说明

CI runner 无 yabai、无 AX 授权、无真实终端/IDE 进程，故「真机域」（AX 写、space 查询、
网格建窗、会话恢复）在 CI 上只能走到守卫/早退分支，**CI 数字天然低于真机基线**
（真机 Sources 纯净基线 74.76%，2026-09-21 B312）。CI 数字只用于「缺口定位 + 可提缝面
趋势」，发布验收仍按本台账顶部口径①+②+③。

### 2026-11-03 第二轮实测（提交 `8d11028`，run 41648375399）

- **总量**：`llvm-cov report` TOTAL **40974 行 / 11437 missed / 72.09%**（上一轮 12464 missed / 69.58%，
  本轮多覆盖 1027 行）。LCOV 全口径（含 Tests）60935 行 / 12898 missed / 78.83%。
- **锁回收验证**：全程 0 次「另一个真机 E2E 正在运行」，UI 域不再连锁归零。
  唯一超时域 `runAgentAccessLoopbackTests`（真实 curl 打环，300s 覆盖值，该域无 profraw）。
- **新域首验全绿**：`runWindowResolutionFallbackTests` 4/4、`runHotKeyCarbonEventTests` 9/9、
  `BubbleHistoryPanelController` 23/23（历史面板控制器全链在 CI 真渲染通过）。

### 本轮定位并修复的假覆盖 / 硬崩（CI 取证）

- **游离 `@EnvironmentObject` 求值 fatal**：`runSettingsCoverageRenderTests` 与
  `runSettingsRenderPermissionsDuplicatesTests` 直接求值 `view.layoutHotKeySection` /
  `view.permissionsSection`，二者读的是 **SettingsView 自身的** `@EnvironmentObject
  hotKeyManager`——注入到子视图无效，CI 上 `Fatal error: No ObservableObject of type
  HotKeyManager found` → Trace/BPT（整域 profraw 连同断言丢失）。修法：把整棵
  SettingsView 交给 SwiftUI 求值（外层 `.environmentObject` + 选中 tab + ImageRenderer）。
- **同实例 body 缓存造成的「假通过」**：`runSettingsCoverageRenderTests` 复用同一个
  `SettingsView` 连渲染四种播报模式，体感「四模式全渲染出图」全 PASS，但实测
  `SettingsView+VoiceAnnouncementSection.swift` 第 30~205 行**整段 0 覆盖**——游离的
  `@StateObject` 不订阅 `@Published`，SwiftUI 直接命中首次（mode=.none）的 body 缓存。
  修法：每次渲染新建 `SettingsView()` 实例；该域覆盖率随后应由 42.83% 明显抬升。
- **共享设置窗在 CI 离屏布局触发 `AttributeGraph: cycle detected`**（`SettingsWindowController`
  与 `runSettingsSnapshotRenderTests` 两个域）：崩点在 `SettingsWindowController.shared`
  首次构建 SwiftUI 全树，而非 `renderWindowToPNG`。属 CI 无窗口服务器的环境限制，
  归口径③（真机可跑，CI 不可达）。

---

## 2026-11-19 覆盖率收口轮（分支 `test/coverage-100`）

> **目标（用户 2026-11-19）**：把单元测试覆盖率补到 100%。
> **结论**：字面 llvm-cov 100.00% 在本工程**物理不可达**（结构性原因见下）；本轮按台账顶部
> 三项口径（① CLI 可提缝面 + ② 真机 E2E 通道 + ③ 物理不可达逐项归因）继续收口，
> 新增 9 组可提缝面直测，CI 实测多覆盖 64 行（+0.15pp）。

### 本轮新增断言（全 CLI 直测，零真机副作用）

| 目标 | 覆盖点 | 域文件 |
|---|---|---|
| MCP `tools/call` 路由 | `handleMessage` 分支：`content[text]` + `isError` 包裹、未知工具仍回合法 JSON-RPC result（此前只直测 `handleToolCall`，路由层零覆盖） | RunnerAgentAccessTests |
| `AgentApiRequestDecoder` | `decodeWindowID` NSNumber 桥接分支（小数取整 / 超 UInt32 / Bool / 字符串拒绝）、`parseJSONObject` 空数据与非对象 JSON | 同上 |
| `AgentSettingValue.displayValue` | 五态字符串化逐字（变更留痕与 GET 回显的唯一口径） | RunnerAgentSettingsWriteTests |
| iTerm2 捕获方言 | app 名→bundle 映射、ASID bounds 就近匹配、多 pane tab/session 排序落库（此前只测 Terminal tty 直查） | RunnerCaptureSeamTests |
| `ScreenGeometry.isEmpty` | 空表 / 非空两态 | RunnerCoordinateGeometryTests |
| `RestoreSpaceTopology` | `unavailable` / `available` / `available([])` 三态语义 | RunnerRestoreOrchestrationTests |
| `RestoreWindowOperating` 默认实现 | `visibleFrameForDisplay` = SpaceController display→NSScreen→quartz 换算（有无屏两态） | 同上 |
| 收敛默认参数 | `waitForRelayout` / `convergeFrame` / `convergeFramePolling` 省略 sleep 闭包的生产默认路径 | RunnerRestoreOrchestrationTests / RunnerConvergencePipelineTests |
| 远程会话匹配 | 标题后缀多命中 → nil（歧义不押注） | RunnerSessionRestoreTests |

### 实测取证

- **门禁**：run `44363011818`（提交 `bd2ca4a`）success，`VibeFocusTestRunner: 4037 checks,
  4037 passed, 0 failed`（上一轮 4015，本批 +22）；16 个域按 CI 无 yabai/AX 清单跳过。
- **覆盖率**：run `44363029597` success；llvm-cov report TOTAL **41794 行 / 9885 missed /
  76.35%**（上一轮 merge/integration 同 41794 行 / 9949 missed / 76.20%，**+64 行**）。
  LCOV 全口径 63583 行 / 11539 missed / 81.85%；LCOV Sources-only 31031 / 7730 / 75.09%。
- **靶点逐行复核（LCOV DA，前→后）**：`MCPProtocol` 21→4（路由包 109–115 全部执行）；
  `AgentSettingsCatalog` 10→1（displayValue 50–58 全部执行）；`AgentApiCore` 9→1
  （NSNumber 桥接 139–145 全部执行）；`RestoreSwitchOrchestration` 9→0（拓扑两态 +
  默认几何实现）；`SessionRestoreController` 20→15（iTerm 分支 77–79）；`RemoteSessionProbe`
  1→0（多命中叉口 101）；`ScreenGeometry` 1→0（`isEmpty`）；`FrameConvergence` 4→1。
- 覆盖率逐域跑存在环境性波动（如 `SpaceController+Context` 33→77 属域执行面变化），
  上述靶点均按 DA 行逐条核对，非总量摊派。

### 本轮确认的测量假象（不是未覆盖）

- `AgentSettingsCatalog.swift:306`（`return "settings_key_unknown"`）DA 恒 0，但
  `apply(key:"no.such.key")` 断言 PASS——返回值必须经该行，属内联/归因假象。
- `FrameConvergence.swift:250`（`convergeFramePolling` 的 sleep 默认闭包）同理：断言
  PASS（省略 sleep 的默认路径已执行），DA 仍 0——默认参数闭包被归因到调用方。
- 另有死存储消除类（如「已 nil 再赋 nil」的 `spaceExact = nil`）在 llvm-cov 上永远 0。

### 为什么字面 100% 不可达（结构性）

1. **B 态（真机 E2E 通道，约 9000 行）**：CI runner 无 yabai、无 AX 授权、无真实终端/
   IDE/WindowServer 会话。AX 写、space 查询、网格建窗、会话恢复、气泡面板等整文件在
   CI 恒走守卫早退（`WindowManager+MoveWindow`/`Toggle+Routes`/`TerminalGridController`/
   `SessionRestoreExecutor`/`InputBubbleController` 等），其覆盖由口径②真机 E2E 承担。
   本轮 coverage 逐域失败的 12 个域也全部是这类环境前置（yabai 不可用 / 真实 comm 链 /
   真窗口管线），与本批新增断言无关。
2. **C 态（C1~C7 豁免）**：生命周期胶水（重入即重复启动）、真实模态弹窗（CLI runModal
   挂死）、系统授权（拉起系统 UI / 提权）、真实发声（打扰用户）、信号真身（执行即杀
   进程）、渲染树绑定（脱离渲染树求值 SIGTRAP）、生产状态禁写（污染运行中实例）——
   单测执行这些代码会写坏测试进程或用户机器，台账逐项有替代验证通道。
3. **测量通道本身的损失**：逐域隔离下冻结/超时域不产 profraw；内联、死存储、默认参数
   闭包会产生「已执行但 DA:0」的行。因此即使把可测面全部写满，llvm-cov 也不会显示
   100.00%。

**验收口径不变**（用户 2026-09-20 签字）：① CLI 可提缝面 100% + ② 真机 E2E 通道全绿 +
③ 物理不可达逐项归因；字面 100% 不作为验收要求。本轮未发现新的 A 态（可提缝未清）项，
残余 missed 均为上述 B/C 态与测量假象。

### 2026-11-19 收口第二轮（批次 31–36，分支 `test/coverage-100b`）

> 继续按同一口径把 CLI 可测面写满。本轮新增 6 组域/扩展（下），Sources-only missed
> 7476 → **7085**（−391 行，75.92% → **77.18%**）。停止点理由：剩余大块经逐行复核
> 全部落在 B 态（真机 E2E 通道）与 C 态（豁免清单）之内，未再发现 A 态（可提缝未清）项。

#### 新增断言与靶点

| 目标 | 覆盖点 | 域 |
|---|---|---|
| `SpaceController+Switch`（105→26） | `switchToSpace` 四态：目标已可见 `noDrift/visible`、隐藏目标 SA 直切 `refocused/hidden`、聚焦带动落位验证（一次性 flag 桩）`refocused/hidden`、目标缺失 `failed/missing`、查询失败 `noDrift/unknown` | RunnerYabaiStubSeam |
| `SpaceController+Recovery`（157→61） | SA 恢复状态机闸门：`blockedBySIP` 拒绝自动恢复且不弹权；yabai 缺失早退（零提权）；verdict/时间戳/legacy 键读写全族 | 同上 |
| `WindowManager+Finding` / `+Toggle+FocusResolution` | UI 门控域自建真窗：单窗段锁「候选=1 → cgwindowlist 快路径 + adopt 收尾」，双窗段走 yabai 探测 → AX 分支；`captureFocusedWindowIdentity` AX 成功臂 | RunnerFindingFocusCaptureUI |
| `WindowManager+Layout`（166→134） | `placeWindow` 原语幽灵窗（FloatSettle 空转 + 直写守卫）、无授权全动作守卫、`applyLayoutAction` 在有授权且「前台 app 无在屏 layer0 窗」时走降级/自摆（前台他属 app 有窗时一律跳过，防真机误移用户窗口） | RunnerLayoutGuard |
| `WindowManager+MoveWindow+PostMove`（104→70） | `saveToggleRecordForMainMove` 三态：主屏外正常落库（帧/来源 space/display/身份）、主屏内 origFrame 被 `shouldRejectSave` 拒收、单屏 `singleDisplay:true` 放行 | RunnerPostMoveRecord |
| `ClaudeHookServer+API`（88→53） | 回环/token 门/分级授权/未知端点/写限流 429；全部写端点空 JSON → 400；幽灵窗 404；restore 不存在 409；capture 前置失败；layout 合法 preset；settings 批量缺 value；sessions 带绑定行 | RunnerAgentApiGuardSweep |
| `SessionRestoreExecutor` | 空快照全链空转（ok=true 零建窗，零 AppleEvent） | RunnerRestoreGuardSweep A0 |

#### 实测取证

- **门禁**：run `44396085594`（提交 `581028f`）success，
  `VibeFocusTestRunner: 4157 checks, 4157 passed, 0 failed, 16 domains skipped`
  （本轮起点 4037 → +120）；Standalone 9/28/24 三组全绿、零警告构建同轮通过。
- **覆盖率**（Sources-only 自算，LCOV DA 逐行并集）：
  - 起点 run `44370107659`：31,041 行 / 7,476 missed / **75.92%**
  - 批次 31–33 run `44379513177`（`39b4f39`）：7,183 missed / 76.86%
  - 批次 31–35 run `44384190011`（`a4817a4`）：7,198 missed / 76.81%
  - **定稿 run `44392636086`（`66c420c`，已合入 main）：31,041 行 / 7,085 missed /
    **77.18%**；全口径（含 Tests）64,557 行 / 10,983 missed / 82.99%**
  - 定稿后又以 run `44396109085`（`581028f`，摆位安全闸粒化）复测：7,145 missed /
    76.98%，与 77.18% 的差全部落在下述抖动域（Layout/API 两个目标文件均为 134/53 未变）。
  - 逐域全量存在 ±0.2pp 环境抖动（`Toggle+Routes` 223↔271、`ScreenOverlay+Display`
    42↔54 等域执行面随 runner 会话状态变化）；批次 36 把 UI 域单窗段确定性化后，
    `FocusResolution`/`Finding` 不再随 AX 会话有无在 63/34 与 31/14 之间漂移（定稿
    稳定在 31/14）。
- **逐文件变化（起点 → 末次，missed）**：`SpaceController+Recovery` 157→61、
  `SpaceController+Switch` 105→26、`ClaudeHookServer+API` 88→53、
  `WindowManager+MoveWindow+PostMove` 104→70、`WindowManager+Layout` 166→134、
  `WindowManager+MoveWindow` 220→196、`SpaceController+Yabai` 18→**0**、
  `WindowManager+MoveWindow+AXDirect` 120→107、`SpaceController+Query` 1→**0**、
  `CGWindowEntry` 2→1。

#### 剩余项归因（逐行复核，均为 B/C 态）

| 文件 | 残余 missed | 归因 |
|---|---|---|
| `WindowManager+Toggle+FocusResolution` | 31（`116-126,134-147,173-178`） | 单候选快路径（116-126）与 `adopt` 收尾（87-100）已由 UI 域覆定（批次 36 单窗段确定性命中）；yabai 命中分支（134-147）与「AX 窗不在 CG 快照」兜底（173-178）需要真焦点窗口——CI 无 yabai、无 AX 会话时结构性不可达（B 态） |
| `WindowManager+Finding` | 14（`73-77,80-85,161-162,181`） | 无前台 app / 前台 app 无 AX 焦点窗 / CG 快照里进程已退出 / 命中真实终端宿主窗——全部依赖真实桌面会话（B 态）；`captureFocusedWindowIdentity` 成功臂（95-114）已由 UI 域覆盖 |
| `WindowManager+Layout` | 134（`25-136,143-149,177-185,225-230`） | `applyLayoutAction` 入口链要求「前台 app 无在屏窗」才允许执行（安全闸：真机前台有用户窗口时绝不实摆）；CI runner 的前台 app 恒有在屏窗 → 整链在测量通道内被安全闸拦下。`placeWindow`/FloatSettle/无授权守卫（160-230 段）已覆盖；其余归真机 E2E（B 态） |
| `SessionRestoreExecutor` | 199 | 建窗/投递/活窗观测全部走真实终端 AppleScript 与 yabai（B 态）；纯函数 `groupByTargetSpace` 与空快照链已直测 |
| `TerminalGrid*` / `InputBubble*` / `SettingsView+*` / `HotKeyManager+*` / `CrashSignalHandler` | 见大块表 | 维持既有 B/C 态登记（真机窗口、渲染树、Carbon 事件、信号真身） |

**验收口径不变**：字面 100% 仍物理不可达；本轮可测面增量已全部落库，残余项逐行归入
B/C 态，无新增豁免需求。

### 2026-11-19 收口第三轮（批次 37–42，分支 `test/coverage-100e`）

> 起点 `226622c` / run `44413980265`：Sources-only 31,801 行 / 5,534 missed / **82.60%**。
> 本批 4 个提交（`69971b4`、`61d547f`、`3538233`、`14b77e8`）新增 5 组域 + 1 处假红修复，
> 终测 run `44417368728`（`14b77e8`）：Sources-only **31,819 行 / 5,465 missed / 82.82%**
> （**−69 missed / +0.22pp**）；全口径 LCOV 68,506 行 / 9,408 missed / **86.27%**
> （起点 68,113 / 9,481 / 86.08%）。行数 +18 来自给移主屏执行半区提缝时新增的
> 环境 struct 与显式 if/else 接线，非生产逻辑扩张。

#### 本批新增断言与靶点

| 目标 | 覆盖点 | 域（CI checks） |
|---|---|---|
| 气泡自动弹出 tick | 焦点门 summon、同窗不重弹、气泡占用、开关关闭、非终端清 lastSeen 后重弹、无活跃绑定/同窗补绑定、hookPull 到达、userAction 有/无绑定、外部移动、开面板改绑、自动隐藏、同窗保持、移动开关关、多窗只弹跨越窗 | `RunnerInputBubbleTickSeamTests`（21） |
| 标题写入通道本体 | 不支持 bundle 不构脚本、非定向成功、定向 matched、定向未命中（判据先于错误号）、脚本报错、Terminal 诊断回读二次执行/回读为空、AX 元素不可写、iTerm2 当前会话与 Terminal 前窗 tab 的 tty 捕获三态 | `RunnerTitleEditorChannelsSeamTests`（14） |
| 移主屏执行半区 | 成功 200/`window_focused`/handled、身份与会话透传、onComplete 恰一次、气泡直弹、项目名解析 + 目标 bundleID、零失败 touch、开关关闭、非空闲不弹、409/`window_move_failed`、失败 touch 带触发名、失败臂零庆祝 | `RunnerHookMoveExecuteSeamTests`（11） |
| 气泡历史翻阅执行半区 | 首次 `moveTo` 展示条目并 stash 现场 + 光标跳尾、换条目不重写 stash、越界消费不动作、`exitToStashed` 还原清空、`.none` 不消费、`setNavText` 独立换文本 | `RunnerInputBubbleHistoryNavSeamTests`（7） |
| toggle 路由补口 | 有前台 PID 无句柄早退、无可映射副屏且无回退屏早退、回滚失败落 `move.rollback.failed`、knownIdentity/AX/orig 三件透传且零身份捕获、焦点回补失败仍只尝试一次、无主屏早退、knownOrigFrame 兜底照常落记录、源窗 display nil | `RunnerToggleRoutesSeamTests`（25） |
| srSeam 假分发修正 | 假 AppleScript 按 `sessions of t` / `tty of t` 区分 iTerm/Terminal 枚举——修复 Terminal 窗被判无 pane 的确定性假红（断言面不变） | `RunnerSessionRestoreExecutorSeamTests`（19） |

#### 逐文件变化（起点 → 终测，missed）

`HookEventHandler+WindowMove+Execute` 47→**14**、`WindowManager+Toggle+Routes` 100→**86**、
`TitleEditorService+Channels` 57→**47**、`ScreenOverlayManager+Display` 54→**42**
（后者非本批靶点，属第二轮已记录的域执行面抖动）。

#### 剩余项归因（逐行复核）

| 文件 | 残余 missed | 归因 |
|---|---|---|
| `HookEventHandler+WindowMove+Execute` | 14（`107-112,126-133`） | 真实气泡召唤（`summonForMovedWindow`）与真实完成音/角标 `Task` —— 出声与真面板（C4/B 态） |
| `TitleEditorService+Channels` | 47（`99-100,199-256,261`） | 真实 `NSAppleScript` 执行与真实 AX 属性写（生产 else 臂）——CI 无授权弹窗/无真实终端（B 态） |
| `WindowManager+Toggle+Routes` | 86 | 各路由的真实窗口原语闭包（float/frame 直写/AX）与生产 else 臂；路由判定与失败/回滚分支已由本批与既有 seam 覆盖 |
| `WindowManager+MoveWindow` | 100 | `moveWindowToMainScreen` 的 deps 接线闭包（只在真实移动时执行）+ yabai/AX 生产臂——B 态 |
| `CoordinateKit+Screen` | 13（`24,41,78,173-176,186-191`） | 零屏/多屏分支：单屏 CI runner 结构性不可达（精确几何换算与包含判定已由纯函数域覆盖） |
| `AgentCLI` 本地直读映射 | 26（`340-348,359,365-370,378-379,398-399,417-418`） | `runWindowsList`/`runSessionsList` 的行映射需要 runner 上真有 layer0 在屏窗 / 有 session-activity 文件；`runViaAPI` 的 curl 失败与 HTTP 错误臂需要本机 app 不在跑（B 态） |
| `ScreenIndexPreferences` load/save 生产三源 | 58 | 沙箱守卫刻意短路（`isProductionAppProcess` false）——测试进程绝不读写用户真实 SQLite/plist/defaults；沙箱文件读写与 legacy 迁移已由既有域覆盖 |

#### 实测取证

- **覆盖率** run `44417368728` success：`coverage-report.txt` TOTAL 42,842 行 / 7,404
  missed / 82.72%（全口径 llvm-cov report）。
- **新域逐域**（同一 run 内隔离执行）：`InputBubbleHistoryNavSeam` 7/7、
  `SessionRestoreExecutorSeam` 19/19、`ToggleRoutesSeam` 25/25、
  `HookMoveExecuteSeam` 11/11、`TitleEditorChannelsSeam` 14/14、
  `InputBubbleTickSeam` 21/21 —— 全绿。
- **环境失败集合**：本 run 的 24 条 FAIL 与起点 run `44413980265` 完全同一集合
  （`runHookWalkTests` 真实 comm 链 7 条 + yabai 缺失前置 / overlay / `runAsync` 等），
  无新增失败；真机门禁仍按 AGENTS.md 在全量 Runner 上验收。

**验收口径不变**：字面 100% 仍物理不可达（B/C 态 + 测量通道损失），本批可测面增量已
全部落库，无新增豁免需求。

### 2026-11-19 收口第四轮（批次 43，分支 `test/coverage-100f`）

> 起点 `2456051` / run `44417368728`：Sources-only 31,819 行 / 5,465 missed / **82.82%**
> （全口径 LCOV 68,506 / 9,408 / 86.27%）。本批 8 个提交新增新域
> `runYabaiDirectSeamTests`（43 checks），全部走「替身可执行文件
> （`VIBEFOCUS_YABAI_PATH`）+ 环境注入」，零真实 yabai/AX/窗口副作用。终测 run
> `44428344019`（`9e987fa`）：Sources-only **31,819 行 / 5,264 missed / 83.46%**
> （**−201 missed / +0.64pp**）；全口径 LCOV **68,891 / 9,218 / 86.62%**
> （行数增加来自本批新增的 Runner 测试文件）。

#### 本批新增断言与靶点

| 组 | 覆盖点（全部直测 CLI 可提缝面） |
|---|---|
| A `YabaiClient` 执行原语 | `run` 成功 / 非零退出 / 不可执行文件（launch catch）/ `stub-hang` 超时 terminate→nil；`queryJSON` 解码数组 / 非 JSON / 退出码守卫；`runAsync` / `queryJSONAsync` 成功、失败、launch 异常、退出码守卫 |
| B `SpaceController.focusWindow` 五分支 | disabled 早退；stub `--focus` 成功；失败 → Carbon 幽灵窗 false；unmanaged → Carbon false；表外窗口 id → `queryWindow` nil → `no_window` false；`focusWindowByCGWindowID` 幽灵窗 false |
| C 落位链 | `isEnabled=false` 零 fork；stub success；`runYabaiVariants` 失败路径 |
| D `applyAvailability` 四态 | launch 失败 → unavailable + "Unable to launch yabai"；exit0+SA 已载 → available/canControl true/message nil；exit0+SA 缺失 → available/canControl false + scripting-addition 提示；非零退出 → unavailable + 格式化错误 |
| E 快照响应体 | `ClaudeHookServer.buildSnapshotsBody()` JSON ok + count 与 snapshots 一致；`WindowManager.terminalScreenText` 空 AX 树 → nil |
| F `attemptSilentSARecovery` | 成功落账（verdict 键写入 → succeeded）；紧随调用被状态机闸门早退（canControl/lastErrorMessage 保持 sentinel）；UserDefaults 键原样还原 |
| G `SessionRestoreEnvironment` 默认闭包 | screens / cgDisplayID / primaryDisplayID / quartzVisibleFrame / exactYabaiDisplayIndex / automationInstanceRefusal ×2 / querySpaces / queryAllWindows / queryWindow 表外 id / bundleIdentifierOfPID 无效 pid / classifyTTY 合成路径 → `.shell` / focusSpace(.yabai) / setWindowFloat / parkingScreen / runYabai / now —— 17 个默认实现直调 |
| H `yabaiPath` 常规解析 | 撤注入 + PATH 前置替身目录 + `SHELL=/bin/bash`：`findViaUserShell` 命中、`findViaBashWhich` 命中、`yabaiPath()` 非 nil 且入缓存、二次命中同路径 |
| I SA 探针直调 | 无 focused space/探针启动失败 → false；stub exit0 → true；`scripting-addition` 报错 → false |
| J 查询缓存与 float 三臂 | `isCacheExpired` 过期/新鲜；`clearWindowQueryCache`；`setWindowFloat`：query_nil → skippedNoOp、unmanaged → skippedNoOp、可管理 → toggled（stub `--toggle float` 非零不影响决策返回值） |

#### 逐文件变化（起点 → 终测，missed）

| 文件 | 起点 | 终测 | 变化 |
|---|---|---|---|
| `Space/YabaiClient.swift` | 75 | **8** | −67（A/H 组：执行原语、常规解析链） |
| `Space/SpaceController.swift` | 63 | **5** | −58（D 组：`applyAvailability` 四态；`private → internal` 仅放开可见性，生产入口不变） |
| `Space/SpaceController+Move.swift` | 49 | **0** | −49（B 组 `focusWindow` 五分支 + J 组 `setWindowFloat` 三臂） |
| `Window/WindowManager+AXRead.swift` | 36 | **18** | −18（E 组：空 AX 树降级） |
| `Space/SpaceController+Recovery.swift` | 61 | **49** | −12（F/I 组：静默 SA 恢复成功链、状态机闸门、探针直调） |
| `Space/SpaceController+SARecoveryState.swift` | 7 | **0** | −7（F 组：verdict/时间戳读写全族） |
| `Space/SpaceController+Switch.swift` | 26 | 25 | −1 |
| `TerminalGrid/TerminalGridController+Automation.swift` | 69 | 68 | −1（域执行面抖动） |
| `Overlay/ScreenOverlayManager+Display.swift` | 42 | 54 | +12（域执行面抖动，非本批靶点） |

#### 剩余项归因（逐行复核，均为 B/C 态或单例生命周期夹具）

| 文件 | 残余 missed | 归因 |
|---|---|---|
| `SpaceController+Recovery` | 49（`14-16,23-38,131,182-210`） | 手动 SA 加载的同步提权与 `osascript` 管理员 shell（C3 系统授权）；`blockedBySIP` 持久化需 SIP 阻断的真实环境（B 态）；提权恢复编排同 C3 |
| `SpaceController+Switch` | 25（`98-156`） | `refocusWindowOnSpace` 的候选截断/聚焦失败/落位轮询日志臂：判据是「视角真落到目标 space」（700ms 实时钟轮询 + 真实焦点落位），替身无法伪造视角落定位（B 态） |
| `WindowManager+AXRead` | 18（`60,108-114,162-175`） | 真实 AX 元素/属性读与授权访问（B 态） |
| `YabaiClient` | 8（`69-70,82-83,125-126,153-154`） | 69-70 标准安装路径命中（CI runner 未在 `/opt/homebrew/bin` 等路径装 yabai；真机开发机即命中）；82-83 `which` 兜底缓存写（user-shell 先行命中，which 兜底只在无用户 shell 时走）；125-126/153-154 两个 fallback 的 Process 启动 catch（需 Process launch 失败，CI 无此条件） |
| `SpaceController` | 5（`83-84,94-95,98`） | 60s health timer 闭包、屏参变化通知闭包、`deinit`——单例进程生命周期胶水（C1；需实时钟/销毁 shared 单例，执行即改写共享运行时状态） |
| 其余大块（`WindowManager+WindowQuery`/`InputBubble*`/`TerminalGrid*`/`Settings*`/`SessionRestoreExecutor` 等） | 见上轮登记 | 维持既有 B/C 态归因（真桌面会话、渲染树、真实终端 AppleScript、提权/信号真身） |

#### 实测取证

- **门禁** run `44428344019`（`9e987fa`）success：`swift build` 零警告、Standalone 全绿、
  新域 `runYabaiDirectSeamTests` 43/43 全绿（定向 run `44427721115` 先行确认 J1–J3）。
- **全量逐域**（`VIBEFOCUS_PER_DOMAIN_RUN: 1`）：352 个域段合计 5,022 checks，FAIL 24 条，
  与前一轮 run `44417368728` 的 FAIL 集合**逐条完全一致**（CI 无 yabai/AX 的既有环境域：
  bind149 / hookDispatch / overlayQ / perf / pipeline / registry / spaceQY / spaceRO /
  spaceSwitch / yabai），本批零新增失败。
- **覆盖率**（Sources-only 自算，LCOV DA 逐行并集）：31,819 行 / 5,465 → **5,264** missed，
  82.82% → **83.46%**；全口径 68,506/9,408/86.27% → 68,891/9,218/**86.62%**。
- 同 commit 前一次全量（run `44425831906`）观测 Sources-only 5,280 / 83.41%，与本轮终测
  存在 ±9 行域执行抖动（`ScreenOverlayManager+Display` 一类随 runner 会话状态浮动）；
  靶点变化均按 LCOV DA 行逐条核对，非总量摊派。
- 夹具确定性修正（本批内两处）：替身补「单窗查询失败」臂，B5/F3 改用表外窗口 id
  （`4_000_999`），避免 `decodeSingleOrFirst` 对全量数组回退命中造成假绿/假红。

**验收口径不变**：字面 100% 仍物理不可达（B/C 态 + 测量通道损失）；本批 CLI 可提缝面
增量已全部落库，剩余 CLI 残余行经逐行复核均为真实 fork/AX/提权/实时钟/单例生命周期臂，
无新增豁免需求。

### 2026-11-23 收口第五轮（分支 `test/coverage-100g`）：假绿清算 + 新代码接线

> **触发**：上一轮收口（2026-11-19，83.46%）之后 main 又进了 2026-11-20~22 的
> 窗口原子合发与零动画总闸两个修复，两批新代码**只测了纯判据、没测接线**；
> 而用户当时的投诉正是「判据对但没接上」。同时本轮发现一类**系统性假绿**：
> 大量设置页测试用 `SettingsView()` 后置写 `@State`，而 B317 早已记录
> 「无窗 NSHostingView 下 post-install 写 @State 不落 storage」——这些断言
> 一直在渲染默认态。

#### 一、新代码接线补口（2026-11-21/22 进 main）

| 目标 | 覆盖点 | 域 |
|---|---|---|
| `SpaceController.runYabai` 动画总闸 | 前置节流断言 / 帧写入后强制复断言 / 读命令零断言 / 总闸自命令不递归；替身 argv 落盘回读 | RunnerYabaiStubSeam X1–X5 |
| `YabaiAnimationConfig` 判据余项 | display/rule 读域、裸 `-m`、未知域、`--version`、`--toggle zoom-fullscreen`、单发 `--resize`/`--move`、`--raise` | RunnerYabaiAnimationGuard A'17–21 / G4b–e |
| `assertDisabledOnLaunch` 本体 | query→disable 顺序；读不到原值仍关断 | RunnerYabaiAnimationGuard F'1–3 |
| `YabaiAnimationGuard.resetThrottleForTesting` | 进程级节流态测试缝（生产不调用） | 同上 + Stub X1–X5 依赖 |
| `FrameWriteExecutor` 段二单 `.move` 补发 | 只缺 origin 时只发 move、零 robust/adaptive | RunnerConvergencePipeline C′1–4 |
| `SessionRestoreExecutor` 写回/泊靠归因 | operation 标签前缀、泊靠先于写回、写回恰一条消息 | RunnerSessionRestoreExecutorSeam A15–17 |

#### 二、假绿清算（设置页初始化缝）

| 位置 | 假绿表现 | 修法 |
|---|---|---|
| 7 个 tab 渲染域 | 全在渲染 general tab（其余 6 个 tab 内容从未求值） | `init(initialTab:)` 注入 |
| 权限分区「其它副本」段 | `duplicateAppPaths` 后置写不生效 | init 缝 `duplicateAppPaths` |
| 摆位分区开关×冲突横幅 | 四态断言渲染的都是默认态 | init 缝 `layoutHotKeysEnabled` / `layoutConflictSummary` |
| 各分区操作结果横幅（12 个字段） | 安装/测试/注册/接入物料横幅分支从未求值 | `ResultMessages` 初始值集合 |
| 快照行「已设开机恢复」/多屏计数 | pill 与计数分支未求值 | init 缝 `gridSnapshots` / `gridAutoRestoreSnapshotID` |
| claudeHook 运行状态/Token/错误行 | 依赖 `hookInstallMessage` 后置写 | @Published 直注 + ResultMessages |
| 项目音效规则 ForEach 行体 | 裸求值不实例化 ForEach 子视图 | ImageRenderer 真渲染 |
| 会话卡片结果行/警告横幅 | 纯 @State 条件分支 | ResultMessages + 真渲染 |
| 唤醒重建调度臂 | 决策表已穷举但调度/取消/补射零覆盖 | 投 Notification 驱动实例方法 |

#### 三、其他可直测补口

`announceCompletion` 模板/音频边界（空模板回落、无路径回落、提问收尾、{tokens}）、
`ScreenOverlayManager.suspend/resume` 幂等与配对、`MCPRegistration`/`AgentOnboarding`
的 IO 失败面、`VibeFocusCrashPipeline.installHandlers`、`serializeFields` 空集双臂与
`logOperationDuration` 计时、`ScreenMinimapView.screenTapHelp` 三分支、
`WorkspaceSection` `.unavailable` 双态。

#### 实测（CI，`coverage-verify.yml`）

- 基线 main（run `45054279106`）：Sources 纯净 **31,962 行 / 5,258 missed / 83.55%**
- **终测（run `45065818388`，`2be91b4`）：32,019 行 / 4,790 missed / 85.04%
  （−468 missed / +1.49pp）**；断言 **5,161 过 / 22 败**（基线 5,071/22，
  失败集合与基线**逐条完全一致**——全部是 CI 无 yabai/AX 的既有环境域，
  本轮零新增失败）。
- 主要来源（missed 减少）：ClaudeHookSection −62、SoundProjectRules −46、
  PermissionsSection −45、WorkspaceSection −35、SettingsUI −34、
  Overlay+Rebuild −34、RestoreOutcome −27、CodexSection −24、AgentAccess −22、
  LayoutSection −21、`YabaiAnimationGuard` 8→**0**。
- 设置页假绿修正是本轮最大单一来源——印证「断言在跑但测的是默认态」比缺测试更隐蔽。

#### 第五轮补遗（`test/coverage-100h`，审计清单 A 态清账）

另起一轮独立审计后补了此前漏判的可直测项：
`HotKeyManager` 持久化读取三臂（decoded/legacyDefault 迁移/损坏回落 + 布局表命中与
withDefaults）、`FrameWriteExecutor` 省略 pollSleep 的生产默认参数、
`LANSettingsView` 未映射/已映射两分支（旧 defaults 写法是假绿，改 memberwise 注入）、
`TerminalGridController.runScript` 生产体（`return 1`/`error` 双态锁 lastScriptError）、
`SessionRestoreExecutor` deliver 两条失败出口（query nil / 永不落位）、Terminal 多 pane
附加、`InputBubbleAutoShow` 64 容量基线 FIFO 淘汰（含对照用例）。

**终测（run `45070340998`，`2d2dcb1`）：32,019 行 / 4,763 missed / 85.12%
（missed −495 / +1.58pp）**；断言 **5,176 过 / 22 败**（失败集合仍与基线逐条一致）。

本轮另记两处「自造断言错误」的订正（非产品缺陷）：`ClaudeMCPConfig.remove` 对坏 JSON
返回 changed=false（幂等成功）而非失败；基线淘汰场景中淘汰拍不能同时含被淘汰窗
（否则先删后写回，淘汰根本没发生）。

#### 第六轮（`test/coverage-100i`）：语音 LLM 编排解锁

反馈要求「100%」后重新审视「真发声留白」这条旧豁免的边界：它只应约束音频引擎本体，
不该连带把 `summarizeAndSpeak` 的 Task 编排（成功 speak / 剥引号 / 空总结回落 /
网络失败回落 / 取消守卫）一起留空。用本地 mock HTTP 服务器 + mock 合成器观察开口
文本即可，零真实发声——**`VoiceAnnouncementManager+LLMSummary.swift` 58 → 3 行**。

另尝试补 `InputBubbleController+Submission` 的「预算内逐拍重试」通道，但该域 controller
是共享单例、blindDelay 延迟闭包跨用例存活，新增时序型用例会把既有 blind 断言挤红
（CI 两轮实测），已撤销并在台账记录：这类共享时序态域不再叠加计试用例。

#### 剩余项复核（逐行）

Top 缺口仍为既有 B/C 态：`InputBubbleController`(真面板/真 AX 读)、
`TerminalGridController`(真建窗 osascript)、`AppDelegate`(C1 启动编排)、
`HotKeyManager+CarbonHotKey/EventTap`(口径② HotKey E2E)、`CrashSignalHandler`(C5 信号真身)、
`TitleEditorService`(C2 模态态)、`SARecoveryAdmin`(C3 提权)、`ScreenIndexPreferences`
(C7 装机态沙箱守卫)、`PerfMonitor` 看门狗线程(C7)。**本轮未发现新的 A 态。**

#### 可直测面自检（机械证据）

对 `Sources/` 全仓 `static func` 做「名字是否在 `Tests/` 中出现」的机械扫描：
**0 个未被引用**——所有可直接调用的纯函数/决策表在测试里都至少被触及一次。
这与「字面行覆盖 84.6%」的差异全部来自 B/C 态实例方法（真窗/真 AX/真提权/真发声/
真信号）与闭包体内的 action 代码。

**验收口径不变**：字面 100% 仍物理不可达；本轮把可达面里「测了但测错对象」的一类
假绿清掉，并把 2026-11-21/22 新代码的接线纳入断言。

## 2026-12-02 跨屏模块级测试轮（分支 `test/cross-display-module`）

> **目标（用户 2026-12-02）**：主屏 ⇄ 副屏切换是高频回归区，要求单函数与模块级
> 组合都「堆得密密麻麻」；同时把「UI 逻辑怎么测」写成可执行指引。
> **本轮结论**：新增 `Tests/Runner/RunnerCrossDisplayModuleTests.swift`（A–E 五块组合，
> 123 条断言；与 `RunnerLayoutApplySeamTests` 合计 135 条全绿），新增
> `docs/ui-testing-guidance.md`（三层拆分 + 四种模式 + C1–C7 边界）。纯几何/纯决策层
> 在最新全量采集中已无未覆盖行；剩余缺口全部落在生产 `environment == nil` 接线与
> 真机 AX/yabai/AppKit 路径。

### 本轮新增断言（全 CLI 直测，零真机副作用）

| 组合块 | 覆盖的模块接缝 | 关键断言 |
|---|---|---|
| A 几何 | `ScreenGeometry` + `CoordinateKit` | 主屏按 origin 定位（与数组序无关）、共边不命中、跨屏按中心归属、负坐标/上下/三屏 L 型拓扑、Cocoa↔Quartz 往返 |
| B 写序 | `FrameConvergence.writeOrder` + `ScreenGeometry` | 四向副屏 × 收窄/放大/尺寸持平/尺寸未知 的写序矩阵；两段模拟终帧精确等于目标；中间态中心只落源屏或目标屏 |
| C 执行 | `FrameWriteExecutor`（真实两段编排） | 右副屏→主屏收敛、主屏小窗→副屏放大、上副屏→主屏不碰第三块屏；尺寸写被拒时报 mismatched 而不谎报收敛 |
| D 管线 | `MoveToMainPipeline` + `MoveRollbackPlan` | AX 成功序列（capture→readAX→query→settable→handle→float→applyAX→post→save）、AX 失败→回滚到原帧、P2 直写序列、alreadyOnMain 跳过、display=1/2 与中心归属的交叉判定、无主屏→`failed(main_screen)` |
| E 决策路由 | `decideRestore` → `route` → 三条动作 | moveToMain / restore / stuck 解堵 / 单屏最大化 的真实动作调用与参数、`.noRecord` 双分支、`.corruptedClearWindowID`、`.noFocusedWindow`/`.noMainScreen` |

### 顺带补齐的两个此前未覆盖分支

| 文件 | 分支 | 驱动方式 |
|---|---|---|
| `Window/WindowManager+Layout.swift:149` | `nextDisplay` 从末屏循环回第一块屏 | `screensList = [screen, screen]`（单物理屏 CI 也能让 index 0→1 臂执行），断言走同屏 AX 写 |
| `Support/MoveToMainPipeline.swift:258-259` | `main_screen` guard（`getMainScreen()` 为 nil） | `mainScreenOverride: { nil }`，断言 `failed(stage: "main_screen")` 且零写入/零落账 |

### 剩余未覆盖行逐项归因（本轮重点文件）

| 文件 / 分支 | 近似行数 | 原因 | 替代验证 |
|---|---|---|---|
| `WindowManager+MoveWindow` 生产 `environment == nil` 分支（readBounds / sendYabai / findWindowByPID / resizeViaAX） | ~20 | 真 CGWindowList 读、真 yabai fork、真 AX 写；CI runner 无 yabai/AX | 注入缝版本由 `RunnerYabaiMoveSeamTests` + 本套件 C/D 锁定；通道整体走 `VIBEFOCUS_SIZE_E2E` 真机域 |
| `attemptAtomicBoundsMove` 生产门控 + `moveWindowToFrameViaAtomicBounds`（osascript + 读回轮询） | ~35 | 需真实 iTerm2 窗口跨两块物理屏；osascript 发 AppleEvent | 注入缝契约（成功短路/失败落回）已有测试；真机 iTerm2 探针 2026-11-24 实测 |
| `moveWindowToMainScreen` 外壳的 Deps 接线与 outcome 分发（含失败回滚分支） | ~45 | 只在真 AX 授权 + 真窗口下可达；回滚分支需管线真实失败 | 组件级契约由本套件 D1–D9 覆盖；外壳整体由真机 E2E + 日常使用覆盖 |
| `WindowManager+MoveWindow.swift` `.writeFailed` 防御臂 | 2 | `FrameWriteExecutor` 的 yabai 写闭包恒返回 true（硬失败以读回判据表达），该臂结构性不可达（C5） | 收敛层的 `writeFailed` 短路由 `RunnerConvergencePipelineTests` 直测 |
| `WindowManager+Toggle` / `+Toggle+Routes` 的生产 `else` 分支（真 AX/CG/yabai 读） | ~70 | 与上同源：CI 无 yabai/AX，生产接线不被执行 | 同一编排的环境缝版本由 `RunnerToggleRoutesSeamTests` + 本套件 E 块覆盖 |

### 实测取证

- **门禁**：Verify（macOS）定向跑 run `46705337004`（`0a1f9d8`）success，
  `VibeFocusTestRunner: 135 checks, 135 passed, 0 failed`（`runCrossDisplayModuleTests`
  123 条 + `runLayoutApplySeamTests` 12 条）；零警告构建与 Standalone 同轮通过。
- **覆盖率**：全量 run `46709389008`（`main@0a1f9d8`）success；Sources-only
  **32,202 行 / 4,755 missed / 85.23%**、函数 **3,572/4,481 = 79.71%**
  （上一轮 run `46689846630`：4,774 missed / 85.17%、79.69%）。
- **靶点逐行复核**：`WindowManager+Layout.swift:149`（nextDisplay 循环臂）
  与 `MoveToMainPipeline.swift:258-259`（main_screen guard）在新 artifact 中 DA 均为 1；
  `FrameConvergence.swift:250`、`FrameWriteExecutor.swift:144/211` 仍为 0（默认闭包
  归因假象 + C5 防御臂，非未覆盖）。
- **CI-only 门禁缺陷修正（2026-12-02）**：全量 Verify 在 `main@0a1f9d8` 上暴露
  `spaceRace` 4 连败——根因不是断言写错，而是 `runYabai` 先 `guard locateYabai()`
  再进 `runProcess`，CI（无 yabai）下 B327 的 `processRunnerOverride` 注入缝永远
  不可达；本机有 yabai 所以长期假绿。修正为「有注入缝时跳过可执行探测」（生产恒
  nil，行为零变更，`aad43a1`）。教训：注入缝必须置于所有环境前置探测之外，否则
  无依赖环境的门禁会静默退化为「注入缝从未生效」。

### 验收口径不变

字面 100% 仍物理不可达；本轮把「跨屏切换」这一高频回归区的模块接缝补齐，并把
UI 逻辑的可测边界写进 `docs/ui-testing-guidance.md`。纯几何/纯决策层（`ScreenGeometry`、
`CoordinateKit`、`MoveRollbackPlan`、`ToggleFocusBranching`、`ToggleEngine`、`FloatSettle`、
`ConditionPolling`）在最新全量 artifact 中均为 0 未覆盖行；`FrameConvergence` 仅剩 1 行
默认 `pollSleep` 闭包归因假象，`FrameWriteExecutor` 剩 1 行同类假象 + 1 行 C5 防御臂。

## 2026-12-02 覆盖率收口第七轮（refocus / SA 恢复 / 看门狗）

> 承接跨屏模块轮，继续把「切换相关的高频回归面」里此前只有真机偶发命中的分支
> 变成 CLI 直测。三块各自独立成域，零提权、零真实 yabai/AX 写入。

### 本轮新增断言

| 域 | 断言数 | 覆盖分支 |
|---|---|---|
| `runYabaiStubSeamTests`（T 块） | 4 | refocus 候选超上限截断、聚焦命令被拒逐候选耗尽、聚焦成功但目标 space 不可见轮询超时、候选 display 缺失走焦点窗口回退判落位 |
| `runSARecoverySeamTests` | 10（A–G） | 进程内早退、blockedBySIP 状态机闸门、direct `--load-sa` 成功、静默恢复成功、静默恢复 SIP 阻止、静默恢复状态机拦截（F）、非 SIP 弱失败不覆盖结局（G） |
| `runPerfWatchdogTests`（B328 追加） | 1 | 主线程真实冻结 2.5s → 看门狗 WARN→ERROR 两级上报（含 ≥1s 主线程栈采样） |
| `runPerfPureTailTests`（B329 追加） | 2 | 停顿历史环裁剪逻辑（`PerfMonitorLogic.appendStallHistory`）：超容量 8 丢弃最旧且保留顺序、自定义容量生效；生产路径由 B328 冻结用例驱动 |

### 靶点逐行复核（全量 run `46739393563`，`main@6a0e4f5`；B329 由定向 run 复核）

| 文件 | 本轮前 missed | 本轮后 missed | 剩余行归因 |
|---|---|---|---|
| `Space/SpaceController+Switch.swift` | 25 | 1 | `98-156` 全部命中（`140-142` 为无 DA 记录的注释/空行），`196-198` 由 `runRestoreOrchestrationTests` 覆盖；剩余 `156` 为循环闭括号归因 |
| `Space/SpaceController+Recovery.swift` | 49 | 38 | `94-98`/`134-139` 已由 F/G 覆盖；剩余 `14-16`/`23-38`（设置面板手动加载 NSAlert，C2/C3）、`194-212`（提权弹框/后台 osascript，C2/C3） |
| `Support/PerfMonitor.swift` | 63 | 4 | `164-221` 已覆盖（`197` 为 `sampleMainThread()` 返回空地址的防御分支，采样失败不可注入，C5）；历史环裁剪已抽到 `PerfMonitorLogic.appendStallHistory` 纯函数直测（`179-184` 全命中，裁剪臂 3 次）；剩余 `197`、`223-225`（300s 周期快照闭包，C1） |

`SARecoveryState.swift` 在本定向 run 中未命中的 `65-66`/`104-112` 由 `runSARecoveryStateTests`
覆盖（legacy 迁移、userDeclined/failedOther 落账），不是缺口。

### 实测取证

- **全量门禁**：refocus `46728844119` success（4824/4824）；SA 恢复 `46731167238`
  success（4832/4832，16 domains skipped）；看门狗定向 `46735212245` success（3/3）。
- **CI-only 注入缝缺陷**：`aad43a1` 修正 `runYabai` 在 `processRunnerOverride` 存在时
  仍被 `locateYabai()` 前置探测拦截的问题（详见上一节「CI-only 门禁缺陷修正」）。
- **B329 定向复核**：verify `46745856512` success、coverage `46745878470` success
  （domains=`runPerfPureTailTests,runPerfWatchdogTests`）；`appendStallHistory` 的
  `179-184` 命中 16/16/16/3/3/16，两条历史环断言 PASS。
- **水位**：全量 run `46747026529`（`main@fca3f5c`）——行 **85.50%（27539/32208）**、
  函数 **80.03%（3587/4482）**，240 个 `Sources/` 文件、0 个零覆盖文件；较上一水位
  （`46709389008`，85.23%/79.71%）+92 行、+15 函数。`PerfMonitor.swift` 仅剩
  `197`（采样失败防御，C5）与 `223-225`（300s 周期快照闭包，C1）；历史环裁剪逻辑
  已抽到 `PerfMonitorLogic.appendStallHistory` 并 100% 命中。

### 验收口径不变

字面 100% 仍物理不可达。本轮新增覆盖全部是「CLI 可测但此前没有驱动手段」的分支；
剩余未覆盖行仍为 C2/C3（模态提权/系统授权）、C5（信号真身/平台防御）、C6（SwiftUI
渲染树）与 C1（周期定时闭包）。

## 2026-12-02 覆盖率收口第八轮（气泡守卫臂 + 四大缺口文件逐行归因）

> 第七轮后，全量 artifact（`46747026529`）里仍有四个大文件合计 604 行未覆盖：
> `InputBubbleController.swift` 305、`WindowManager+MoveWindow.swift` 141、
> `WindowManager+Toggle+Routes.swift` 84、`InputBubbleController+Submission.swift` 74。
> 本轮先把其中「CLI 可测、只是此前没有驱动入口」的守卫臂全部转成直测
> （`runBubbleIdleGuardTests` 扩展，B330），再对剩余行逐段归因。

### 归因标签（本轮起统一）

- **CLI**：可在无窗口/无 AX/无提权的 Runner 内确定性执行并断言；
- **B-env**：只能由真机 E2E 通道（口径②：BUBBLE_PANEL / SIZE / GRID_SPACE /
  AXWRITE / SESSION_RESTORE 等）驱动，需要真实面板、真实前台终端或真实 yabai/AX 写；
- **C1–C7**：沿用本台账开头的既有定义，不新增类别。
  「B-env」不是 C 类：它是口径②的覆盖通道，不是豁免。

### 本轮新增断言（`runBubbleIdleGuardTests`，16 条）

| 断言 | 覆盖行（文件:行段） |
|---|---|
| `submitButtonClicked` 空态早退 | `InputBubbleController.swift:485-487` |
| `handleEnter` 空态早退 + 换行臂（submitOnEnter=false、textView=nil 安全） | `InputBubbleController.swift:521-531` |
| `handleEnter` 提交语义（submitOnEnter=true）走 `submit` 入口 guard | `InputBubbleController.swift:527` |
| 无 panel 时 `refocusPanel` / `settleActivationKeyboard` 早退 | `InputBubbleController.swift:456（既有）, 313-314（本轮）` |
| 非 autoHide 失焦不关 / autoHide 失焦即关（dismiss 臂） | `InputBubbleController.swift:570, 573-575` |
| `windowDidMove` 抑制标记 / 非本面板通知早退 | `InputBubbleController.swift:582-583` |
| 尺寸/编辑器形态通知无 panel 早退 | `InputBubbleController.swift:596（既有）, 614（本轮）` |
| 输入中（脏文本）到达不改绑 | `InputBubbleController.swift:225-238` |
| moved-summon 开关关 / 非终端 app 两条守卫 | `InputBubbleController.swift:201-207` |
| 热键入口开关关时异步唤起零副作用 | `InputBubbleController.swift:125-128` |
| 热键二次按下（气泡已开）走关闭臂 | `InputBubbleController.swift:141-142` |
| 粘贴落地验证预算耗尽仍发 Return 并收尾 | `InputBubbleController+Submission.swift:160-162` |
| 注入门空文本 → dismissOnly 收尾 | `InputBubbleController+Submission.swift:67-71` |

所有用例进入前保存共享单例的 `phase/target/textView/lastRestoredBaseText/
suppressMoveTracking/keyEventPoster/提交 provider` 与三项 UserDefaults 原始 object，
`defer` 原样还原；不写生产偏好源、不建真实面板、不发真实键击。

### `Sources/Bubble/InputBubbleController.swift`（305 → 245）

| 行段 | 内容 | 归因 |
|---|---|---|
| 125-129 | `triggerFromHotKey` 静态入口 | **CLI**（本轮） |
| 141-142 | summon 的 hotkeyToggle 关闭臂 | **CLI**（本轮） |
| 146-195 | summon 前台捕获链：前台 app → 终端判定 → AX 聚焦窗 → CGWindow 锚点 → `showPanel` | **B-env**（BUBBLE_PANEL）+ C3（AX 授权） |
| 200-218 | `summonForMovedWindow`：201-207 守卫本轮覆盖；209-217 CG 读回 + `showPanel` | 201-207 **CLI**；209-217 **B-env** |
| 224-244 | `retargetForMovedWindow`：225-238 脏输入跳过本轮覆盖；239-244 真改绑 | 225-238 **CLI**；239-244 **B-env** |
| 246-308 | `showPanel`：真实 NSPanel 构建/激活/跟随/点击监视 | **B-env** |
| 313-338 | `settleActivationKeyboard`：314 守卫本轮覆盖；315-338 真实 key window 重发 | 313-314 **CLI**；315-338 **B-env** |
| 356-365 | `dismiss` 的脏草稿落盘分支 | **B-env** + C7（写生产草稿/历史存储） |
| 430-446 | `updateVoiceYield` 主体：CGWindowList 语音气泡扫描 + panel level | **B-env** |
| 457-462 | `refocusPanel` 主体：NSApp 激活 + `panel.makeKey` | **B-env** |
| 466-475 | `installClickMonitor`：真实本地事件监视器 | **B-env** |
| 485-487 | `submitButtonClicked` | **CLI**（本轮） |
| 521-531 | `handleEnter`：非 open 守卫 + 换行臂 | **CLI**（本轮） |
| 533-552 | `doCommandBy`：真实 NSTextView 命令派发（Esc/换行） | **B-env** |
| 555-562 | `textDidChange`：真实编辑回调 + 草稿写 | **B-env** + C7 |
| 569-576 | `windowDidResignKey`：非 autoHide 保持 + autoHide 关闭 | **CLI**（本轮） |
| 581-588 | `windowDidMove`：582-583 守卫本轮覆盖；584-588 真实拖动落账 | 582-583 **CLI**；584-588 **B-env** + C7（写 `userPlacedOrigin`） |
| 613-630 | `bubbleEditorKindDidChange` 主体：真实面板热重建 | **B-env** |

### `Sources/Bubble/InputBubbleController+Submission.swift`（74 → 71）

| 行段 | 内容 | 归因 |
|---|---|---|
| 10-14 | `CGKeyEventPoster` 真实 CGEvent HID 投递 | C5（测试只走 mock 缝，不投真实键击） |
| 42 | `AXWindowBox` 构造 | C3（真实 AX 元素） |
| 60 | 生产 `focusedWindow` 回退（无注入 provider） | **B-env**（真实 AX） |
| 67-71 | 注入门 `.dismissOnly` → `finishSubmission` | **CLI**（本轮） |
| 75 | `.abortFrontmostMismatch`（源码标注 unreachable 的防御臂） | C5 |
| 83-96 | 前台未到位的逐拍重试 + 重新激活 | **B-env**（真实 app 激活）+ C4（超时 abort 的 beep） |
| 160-162 | 粘贴落地验证预算耗尽 → 兜底发 Return | **CLI**（本轮） |
| 172-184 | AX 屏文本读后台队列 + 落地上屏判定 | C3 / **B-env** |
| 221-229 | 归位在途占位去重臂（需决策 = `.restore`，即窗口真实在主屏） | **B-env**（真实主屏窗口） |
| 255-278 | 提交后自动归位 Task（`ToggleEngine.restore` 真移动） | C7（生产 DB 写）+ **B-env** |
| 310-312 | `restoreSettingsWindowIfNeeded` 主体（设置窗真实 `orderFront`） | **B-env** / C2 |

### `Sources/Window/WindowManager+MoveWindow.swift`（141 → 141，全部为生产分支）

全部剩余行均为 `environment == nil` 的生产分支；注入路径的等价编排已由
`RunnerYabaiMoveSeamTests` / `RunnerCrossDisplayModuleTests` / `RunnerConvergencePipelineTests`
覆盖，生产物理生效由真机 E2E 覆盖。

> **2026-12-19 行号勘正**：原子通道前移到 `MoveChannelPolicy` 分流之前后，
> `attemptAtomicBoundsMove` / `moveWindowToFrameViaYabai` 的代码块行号整体下移
> 约 +33 行（下表行段按 2026-12-19 前的版面记录，内容与归因不变）。新增的 pid
> 兜底分支（`liveOwnerPID`）由 `RunnerAtomicBoundsTests` E′ 组（注入 liveOwnerPID
> + 注入 atomicEnvironment，零 fork）与 E1–E3（blind + 注入原子缝恰一次/零 yabai
> 发令）直测；仅 `liveOwnerPID` 的生产体（真实 CGWindowList 快照）归 **B-env**。

| 行段 | 内容 | 归因 |
|---|---|---|
| 147 | `cgWindowBounds` 生产读回 | **B-env**（真实 CGWindowList） |
| 179-181 | 生产 `spaceController.runYabai` | **B-env**（真实 yabai fork） |
| 201 | `findWindowByPID` 生产 AX 解析 | C3 / **B-env** |
| 234-238 | `resizeViaAX` 生产写 | C3 / **B-env** |
| 305-306 | `.writeFailed` 防御分支（yabai 写不可达） | C5 |
| 354-365 | 原子 bounds 生产门控：bundle 白名单 / displayID / 同屏跳过 | **B-env**（真实 iTerm2 跨屏）；注入门径由 E′ 组覆盖 |
| 376-410 | iTerm2 原子 bounds：osascript fork + CG 读回收敛 | **B-env**（AXWRITE / GRID）；注入版本由 B338 seam 覆盖 |
| 507-509 | `deps.isSettable` 生产闭包 | C3 / **B-env** |
| 515-517 | `deps.visibleFrameOfYabaiDisplay` 生产闭包 | **B-env** |
| 520-533 | `deps.applyAX` 生产闭包（原子尝试 → yabai-blind AX 直写 / 两阶段写） | C3 / **B-env**；原子首试注入门径由 E′ 覆盖 |
| 548-566 | `moveWindowToMainScreen` 失败回滚生产落笔 | **B-env** |
| 569 | `.alreadyOnMain` 返回 true | **B-env**（真实已在主屏窗口） |
| 571-594 | `.moved` 成功记账 / 日志 | **B-env**（真实移动成功） |
| 623-640 | 离屏救援：真实 space 切换 + 轮询上屏 | **B-env**（GRID_SPACE） |
| `liveOwnerPID` 生产体（AXDirect 文件） | CGWindowList 实时快照 → owner pid | **B-env**（真实 CGWindowList） |

### `Sources/Window/WindowManager+Toggle+Routes.swift`（84 → 68，全部为生产分支）

全部剩余行为 `environment == nil` 的生产分支（注入环境的等价编排已由
`RunnerToggleRoutesSeamTests` / `RunnerCrossDisplayModuleTests` E 覆盖）。

| 行段 | 内容 | 归因 |
|---|---|---|
| 80-83 | stuck 路径生产前台 / AX 解析 | **B-env** |
| 99-100 | `spaceController.queryWindow` 生产 | **B-env** |
| 114-115 | `exactNSScreen` 生产 | **B-env** |
| 136-137 / 157-158 | `cgWindowBounds` 生产 | **B-env** |
| 142-143 / 487-488 | `floatAndSettle` 生产 | **B-env** |
| 167-168 / 450-451 | `getMainScreen` 生产 | **B-env** |
| 175-184 / 494-501 | `moveWindowToFrameViaYabai` 生产 | **B-env** |
| 208-214 | stuck 回滚 move 生产 | **B-env** |
| 227-229 | `PerfMonitor` 生产记账 | **B-env** |
| 284-285 / 400-401 | `notifyAccessibilityPermissionRequired` 生产 | C3（系统授权弹窗） |
| 296-297 / 429-430 | `captureFocusedWindowIdentity` / `cgWindowBounds` 生产 | C3 / **B-env** |
| 313-321 | `moveWindowToMainScreen` 生产调用 | **B-env** |
| 443-444 | `captureSpaceContext` 生产 | **B-env** |
| 468-469 / 475-476 | `queryWindow` / `exactNSScreen` 生产 | **B-env** |
| 525-537 | `saveToggleRecordForMainMove` 生产落账 | C7（生产 DB 写） |

> 口径对齐：本台账的「逐行归因」= **CLI 可测已测** + **B-env 真机通道** + **C1–C7 豁免**。
> 不存在「C1–C7 之外的新豁免类别」；B-env 是口径②的覆盖证据链，不是豁免。

### 实测取证（本轮）

- **定向 coverage**：`46767482724` success（`domains=runBubbleIdleGuardTests`，
  `swift build` 零警告 + Standalone 全过；Runner `19 checks, 19 passed`）。
  16 条新断言全部 PASS（`bubbleGuard:` 前缀）。
- **逐行复核（定向 artifact）**：以下原缺口行段已从 missed 中消失——
  `InputBubbleController.swift:125-128, 141-142, 201-207, 225-238, 313-314,
  485-487, 521-531, 569-575, 582-583, 613-614`；
  `InputBubbleController+Submission.swift:160-162, 70-71`。
  `69/73`（proceed/abort 分支）由既有提交管线域覆盖，本域不重复。
- **定向 verify**：`46760214732` success（`domains=runBubbleIdleGuardTests`，
  `18 checks, 18 passed`）。
- **全量 verify**：`46762811493` success——`swift build` 零警告、
  Standalone ALL PASS、Runner `4853 checks, 4853 passed, 0 failed`（16 domains
  环境受限跳过）。
- **全量 coverage（终测）**：`46768995743` success（`6b48a96`）——
  行 **85.55%（27555/32208）**、函数 **80.10%（3590/4482）**，240 个文件、
  0 个零覆盖文件。
- **确定性增量与抖动**：同一代码前一版全量 run `46764570147` 为 85.73%
  （27613/32208）；两次差异来自环境条件分支（Window 3616→3562、Space
  1743→1738，共 -59 行），不是回归。按模块对账，气泡域从基线 `46747026529`
  的 2560/3089 增至 2623/3089（+63 行，= `InputBubbleController` 305→245 与
  `+Submission` 74→71）；`WindowManager+MoveWindow` 141→141 不变；
  `+Toggle+Routes` 84→68 中有 16 行属同一环境抖动（本轮 443-444/450-451/
  468-469/487-488/494-501 命中、410-411 转未命中），剩余全部为
  `environment == nil` 生产分支。
- **四个缺口文件终值**：`InputBubbleController.swift` 305→245、
  `InputBubbleController+Submission.swift` 74→71、
  `WindowManager+MoveWindow.swift` 141→141、
  `WindowManager+Toggle+Routes.swift` 84→68。

## 2026-12-02 覆盖率收口第九轮（气泡生命周期收尾臂 + 独立域 `runBubbleLifecycleArmTests`）

> 第八轮后 `InputBubbleController.swift` 仍有 245 行未覆盖，其中大半不是「没入口」，
> 而是只存在于真机 E2E 场景（真面板、真前台、真归位、真提示音）。本轮新开独立域
> `runBubbleLifecycleArmTests`（B331，42 条断言），用注入缝把这些收尾臂改成 CLI
> 直测：`showPanel` 真面板编排、`summon` 捕获链（含 4 条 beep 拒绝臂）、AX 验证
> 上屏后立即 Return、归位在途去重与执行、提交中止两臂、语音让位降层、历史回填
> 防蒸发。全程零真实键击、零真实提示音、零生产 DB 写、零生产偏好源写入。

### 本轮新增注入缝（nil = 生产实现，Runner 逐项还原）

| 缝 | 生产默认 | 直测臂 |
|---|---|---|
| `submitScreenTextProvider` | AX 屏文本读取（后台串行队列） | AX 验证通过 / 未上屏重试 |
| `submitWindowOnMainScreenProvider` | CGWindowList 主屏判定 | 归位判定两臂 |
| `summonFrontmostProvider` / `summonFocusedWindowProvider` / `summonWindowHandleProvider` / `summonCGBoundsProvider` | NSWorkspace / AX / CGWindowList | 唤起捕获链 4 条拒绝臂 + 成功开面板 |
| `beepProvider` | `NSSound.beep()` | 拒绝臂零真实提示音 |
| `voiceBubblePresentProvider` | CGWindowList 全表扫描 | 语音让位 yield / restore 两臂 |

### 本轮断言清单（`runBubbleLifecycleArmTests`，42 条）

| 组 | 断言要点 |
|---|---|
| 编辑/命令 | `textDidChange` 实时落草稿；`insertNewline` 放行、Esc 关闭、其他命令放行 |
| 拖动/语音/监视 | 拖动落账 + 跟随基线；voice yield 降层、restore/none；点击监视器安装/移除幂等 |
| 激活 | 预算耗尽 giveUp 不改状态；前台逐拍重试第二拍命中后注入收尾 |
| 跟随 | 目标进程消失关闭气泡；注入目标窗帧的保偏移平移 / 基线推进 / 静止不移动 |
| 关闭/终止 | 脏文本 dismiss 落草稿+历史；SIGTERM 落草稿不动状态机 |
| 偏好/形态 | 尺寸偏好广播 relayout；编辑器形态热重建保留文本/选区/屏外位置 |
| 改绑 | 脏输入不改绑；干净改绑关旧开新，非终端目标拒绝重弹 |
| 真面板（CI 无输入时执行） | `showPanel` 开面板+跟随；`refocusPanel`；开态 toggle 关闭；注入终端前台成功开面板+二次关闭 |
| 提交链 | blindDelay 闭环；AX 验证降级兜底 Return；AX 上屏立即 Return（`axVerified`） |
| 归位 | 在途标记跳过执行；无在途标记执行且闭环（无记录落 aborted，零生产 DB 写） |
| 唤起拒绝 | 无前台 / 自 app 静默 / 非终端 / 无聚焦窗 / 无窗柄 / 无 CG 帧（beep 计数 1–5） |
| 提交中止 | 前台超时 / 目标窗柄失配（beep 计数递增并收尾） |
| 历史 | `fillFromHistory` 脏现场落草稿历史 + 回填推进基线/草稿存储 |

### 逐文件终值（全量 coverage `46785096377`）

| 文件 | 第八轮 missed | 本轮 missed | 覆盖行 |
|---|---|---|---|
| `Sources/Bubble/InputBubbleController.swift` | 245 | **24** | 463/487 |
| `Sources/Bubble/InputBubbleController+Submission.swift` | 71 | **13** | 234/247 |
| `Sources/Window/WindowManager+MoveWindow.swift` | 141 | 141 | 308/449 |
| `Sources/Window/WindowManager+Toggle+Routes.swift` | 68 | 68 | 372/440 |

气泡模块整体 missed 154 → **123**（3012/3135）。

### `InputBubbleController.swift` 剩余 24 行逐段归因

| 行段 | 内容 | 归因 |
|---|---|---|
| 181-182 | 生产 `NSWorkspace` 前台回退（`front = nil` 臂） | **B-env**（真实前台 app） |
| 226-227 | 生产 `WindowManager.focusedWindow` 回退 | **B-env**（真实 AX） |
| 239-240 | 生产 `WindowManager.windowHandle` 回退 | **B-env**（真实 AX） |
| 253-254 | 生产 `cgWindowBounds` 回退 | **B-env**（真实 CGWindowList） |
| 280-289 | `summonForMovedWindow` 主体：`NSRunningApplication` 身份 + CG 读回 + `showPanel` | **B-env**（真实 app/窗口） |
| 367 | `showPanel` 的 `autoHide == true` → `stopFollowing()` | **B-env**（真面板 + 偏好组合） |
| 544-548 | 点击监视器回调闭包（真实本地鼠标事件命中本面板） | **B-env** / C5 |

### `InputBubbleController+Submission.swift` 剩余 13 行逐段归因

| 行段 | 内容 | 归因 |
|---|---|---|
| 10-14 | `CGKeyEventPoster` 真实 CGEvent HID 投递 | C5（测试只走 mock 缝） |
| 81 | `.abortFrontmostMismatch`（源码标注 unreachable 的防御臂） | C5 |
| 274-277 | 归位成功落账（真实 `ToggleEngine.restore` 返回 `.restored`） | **B-env** + C7（生产 DB 写） |
| 318-320 | `restoreSettingsWindowIfNeeded` 主体（设置窗真实 `orderFront`） | **B-env** / C2 |

`WindowManager+MoveWindow.swift`（141）与 `+Toggle+Routes.swift`（68）的剩余行与
第八轮逐段归因一致，全部是 `environment == nil` 生产分支或系统授权弹窗路径，
本轮无变化。

### 实测取证（本轮）

- **定向 verify**：`46785051181`（`b9108d4`）success——build 零警告、Standalone
  PASS、Runner `42 checks, 42 passed, 0 failed`；`46787339730`（`04b7f41`）
  同口径 42/42 复验通过。
- **全量 verify（首次）**：`46785101603`（`b9108d4`）失败于 1 条 flake——
  `bubbleArm: 前台重试命中后注入收尾（Return 恰一次）`。根因：全量单进程
  Runner 里前一域遗留的 yabai 刷新定时器在主线程 fork 阻塞（日志
  `queryFocusedSpaceIndexAsync: yabai query failed` 连续三拍，实测 ~1.5s），
  case 7 的 2.5s 固定泵在 blindDelay Return 落地前 2ms 到期。`04b7f41` 把
  全部提交/归位臂改为「等 idle + 预期 Return 已投递」的事件等待（8s 兜底），
  不再依赖固定窗口。
- **全量 verify（复跑）**：`46787347107`（`04b7f41`）success——build 零警告、
  Standalone 11/11 PASS、Runner `4895 checks, 4895 passed, 0 failed`
  （16 domains 环境受限跳过），0 条 FAIL。
- **全量 coverage**：`46785096377`（`b9108d4`）success——Sources 240 个文件、
  行 **86.87%（28019/32254）**、函数 **81.08%（3592/4430）**、0 个零覆盖文件。
  该 artifact 对应 `b9108d4`；最终头 `04b7f41` 只改测试等待逻辑（生产源码零
  差异），行/函数口径可直接沿用。
- **确定性对账**：`InputBubbleController.swift` 32→24（本轮新增 8 行：
  voice yield 3 行 + 无窗柄拒绝臂 5 行）；`+Submission` 13→13；
  `MoveWindow` 141→141；`Toggle+Routes` 68→68。
- **函数总数口径**：4482→4430 是两次 run 之间的工具链/内联口径差异（同一代码
  的 `b17c387` artifact 已是 4430），不是本轮变化；棘轮对比按文件/模块 delta
  判读，不要用两次全量的函数总数直接相减。

### B-env 通道状态（诚实声明）

本轮**没有**重跑 B-env 真机通道：`gh api repos/.../actions/runners` 为空
（无自托管 Mac），GitHub 托管 `macos-latest` 无 yabai/AX/iTerm2，本 Linux
主机无法连到任何 Mac。coverage 通道里 B-env 域照常启动，但按环境守卫诚实
跳过；其生产分支（MoveWindow/Toggle+Routes 的 `environment == nil` 路径、
真机 AX/GRID/AXWRITE/SESSION_RESTORE 等）仍只能由真机 E2E 覆盖。台账如实
记录「未跑」，不把跳过当通过。

### 验收口径不变

CLI 可测已测 + B-env 真机通道 + C1–C7 豁免；B-env 不是豁免类别。本轮把
气泡生命周期里此前只能靠真机 E2E 才走得到的收尾臂转成 CLI 直测，剩余行
全部逐段归因到 B-env/C5/C7，未新增豁免类别。

## 2026-12-02 覆盖率收口第十轮（moved-summon / 点击监视器 / 设置窗恢复）

> 第九轮后 `InputBubbleController.swift` 仍剩 24 行、`+Submission.swift` 剩 13 行，
> 集中在「真实前台/真实窗口身份/真实面板点击/真实设置窗」四类 B-env 臂。本轮
> 新开 `movedSummonAppProvider` 注入缝，把 moved-summon 的 app 身份探测与 CG 帧
> 读取拆开，使「无身份/非终端/无 CG 帧拒绝」与「终端前台成功开面板」四臂全部
> 变成 CLI 直测；同时补上点击监视器（真实事件队列路径）、autoHide 的
> `stopFollowing` 臂、设置窗可见性恢复臂与生产前台探测臂。断言数 42 → **52**。

### 本轮新增注入缝（nil = 生产实现，Runner 逐项还原）

| 缝 | 生产默认 | 直测臂 |
|---|---|---|
| `movedSummonAppProvider` | `NSRunningApplication(processIdentifier:)` | 无 app 身份 / 非终端 / 终端成功开面板 |

`summonCGBoundsProvider` 复用：moved-summon 的 CG 帧读取走同一缝，测试注入
`nil` 帧覆盖「窗口已不在屏」拒绝臂。

### 本轮新增断言（`runBubbleLifecycleArmTests`，42 → 52）

| 组 | 断言要点 |
|---|---|
| 点击监视器 | 本地鼠标事件经 `postEvent` → `nextEvent(dequeue:)` → `sendEvent` 真实事件队列路径命中本面板，重收键盘焦点（`firstResponder === textView`） |
| autoHide | `autoHide=true` 时 `showPanel` 走 `stopFollowing()`（不启动跟随），二次按下关闭 |
| moved-summon 成功 | 注入终端身份 + CG 帧 → `showPanel` 开面板；随后 dismiss 清场 |
| 设置窗恢复 | 收尾时此前可见的设置窗被重新 orderFront（`settingsWasVisible` 复位） |
| 生产前台探测 | 不注入 provider，走 `NSWorkspace` 真实前台；CI 下多为 Finder → beep 拒绝，真机恰为终端则捕获后立即关闭（断言状态闭环 + beep ≤ 1） |
| moved-summon 拒绝族 | 无 app 身份 / 非终端 bundle / 无 CG 帧 / 生产探测命中但非终端 / 进程不存在 / 生产 CG 探测无帧，六臂均静默且 `phase == .idle` |

### 本轮发现并修复的测量副作用（F19 真实投递）

第十轮一度在 `runBubbleLifecycleArmTests` 内做了一次 F19 真实 HID 投递，用来覆盖
`CGKeyEventPoster` 的 5 行。全量 coverage run `46792670463` 暴露了副作用：

- HID 事件把系统「最近用户输入」时间清零；
- 其后执行的 UI 门控域（`BubbleLifecyclePanel`、`BubbleHistoryPanelController`）
  全部命中「用户活跃期诚实跳过」分支；
- `BubbleHistoryPanelController` 断言 26 → 2，`InputBubbleHistoryPanel.swift`
  未覆盖行 20 → 50（确定性的 30 行假倒退）。

修复：从生命周期域移除 F19 投递（commit `441878c`）；真实投递只保留在**最后执行**
的 `BubbleCoverageFinale` 域，`CGKeyEventPoster` 覆盖不受影响。该副作用与业务代码
无关，但会污染后续域的覆盖率，台账如实记录。

### 逐文件终值（全量 coverage `46795816034`，commit `441878c`）

| 文件 | 第九轮 missed | 本轮 missed | 覆盖行 |
|---|---|---|---|
| `Sources/Bubble/InputBubbleController.swift` | 24 | **8** | 494/502 |
| `Sources/Bubble/InputBubbleController+Submission.swift` | 13 | **10** | 237/247 |
| `Sources/Window/WindowManager+MoveWindow.swift` | 141 | 141 | 308/449 |
| `Sources/Window/WindowManager+Toggle+Routes.swift` | 68 | 84（本轮环境抖动） | 356/440 |

### `InputBubbleController.swift` 剩余 8 行逐段归因

| 行段 | 内容 | 归因 |
|---|---|---|
| 185-186 | 生产 `NSWorkspace` 前台回退（`front = nil` 臂） | **B-env**（真实前台 app） |
| 230-231 | 生产 `WindowManager.focusedWindow` 回退 | **B-env**（真实 AX） |
| 243-244 | 生产 `WindowManager.windowHandle` 回退 | **B-env**（真实 AX） |
| 257-258 | 生产 `cgWindowBounds` 回退 | **B-env**（真实 CGWindowList） |

### `InputBubbleController+Submission.swift` 剩余 10 行逐段归因

| 行段 | 内容 | 归因 |
|---|---|---|
| 10-14 | `CGKeyEventPoster` 真实 HID 投递（CGEvent 构造 + `post(.cghidEventTap)`） | **B-env**（finale 域需真实 iTerm2 身份；本轮 CI 诚实跳过） |
| 81 | `.abortFrontmostMismatch`（源码标注 unreachable 的防御臂） | C5 |
| 274-277 | 归位成功落账（真实 `ToggleEngine.restore` 返回 `.restored`） | **B-env** + C7（生产 DB 写） |

`restoreSettingsWindowIfNeeded`（原 318-320 行）本轮已由生命周期域设置窗恢复臂覆盖
（13→10 的 3 行增量即此）。`CGKeyEventPoster` 的 5 行只在 finale 域真实投递时覆盖；
本轮 coverage run 的 finale 域因「无 iTerm2 真实身份」诚实跳过，故仍计入剩余——
真机通道跑 finale 时才会归零。

### 实测取证（本轮）

- **定向 verify**：`46791139029`（`41a0a40`）success——53 checks 全 PASS（含 F19 臂）。
- **全量 verify**：`46792665130`（`41a0a40`）success——`4907 checks, 4907 passed,
  0 failed`，16 domains 环境受限跳过。
- **全量 coverage（含 F19 副作用）**：`46792670463`（`41a0a40`）——Sources 240 个
  文件、行 86.79%（28005/32269）。数字被上述跳过分支拉低，不作为本轮水位。
- **定向 verify（修复后）**：`46795759069`（`441878c`）success——52 条
  `bubbleArm` 断言全 PASS，UI 门控域在 verify 通道按约定跳过。
- **全量 coverage（修复后）**：`46795816034`（`441878c`）success——Sources 240 个
  文件、行 **86.69%（27974/32269）**、函数 **81.17%（3596/4430）**、0 个零覆盖
  文件。`BubbleHistoryPanelController` 恢复完整断言，`InputBubbleHistoryPanel`
  回到 20 行未覆盖口径。
- **水位口径说明**：本轮两版全量（含/不含 F19）分别为 28005 与 27974 行，均略低于
  第九轮 28019/32254，但**不是气泡回归**——气泡两文件确定性净增 19 行覆盖
  （`InputBubbleController` 24→8、`+Submission` 13→10）。差值来自 WindowManager
  的 AX/Toggle 环境条件臂：同一源码在两次运行间 `+Finding` 14→34、
  `+Toggle+FocusResolution` 31→63、`+Toggle` 67→74、`+Toggle+Routes` 68→84，
  合计多 79 行未覆盖（CI runner 的 AX 授信/前台窗身份守卫抖动，与第八轮记录同源）。
  棘轮对比请按文件 delta 判读，不要用两次全量的总行数直接相减。
- **确定性对账**：`InputBubbleController` 24→8（新增 moved-summon 四臂 + 点击
  监视器 + 设置窗恢复 + 生产前台探测）；`+Submission` 13→10（生命周期域覆盖
  `restoreSettingsWindowIfNeeded` 3 行；`CGKeyEventPoster` 5 行因 finale 域本轮
  诚实跳过未覆盖）。`MoveWindow` 141→141、`Toggle+Routes` 68→84（环境抖动，
  剩余行与第八/九轮归因一致）。

### B-env 通道状态（诚实声明）

本轮**没有**重跑 B-env 真机通道（无自托管 Mac；GitHub 托管 runner 无
yabai/AX/iTerm2）。coverage 通道里 B-env 域照常启动并按环境守卫诚实跳过；
`InputBubbleController` 剩余 8 行与 `+Submission` 剩余 10 行全部是生产
`NSWorkspace`/AX/CGWindowList/真实 HID 投递/真实归位落账路径，仍只能由真机 E2E 覆盖。
台账如实记录「未跑」，不把跳过当通过。

### 验收口径不变

CLI 可测已测 + B-env 真机通道 + C1–C7 豁免；B-env 不是豁免类别。本轮新增的
`movedSummonAppProvider` 只拆身份探测，不改变生产行为；剩余行逐段归因到
B-env/C5/C7，未新增豁免类别。





## 2026-12-02 覆盖率收口第十一轮（跨屏分支缝 / 网格工厂 smoke）

> 第十轮后跨屏切换周边仍有多处「分支选择逻辑只能靠真机状态撞」的缺口。本轮把
> focus 解析候选、原子帧跨屏闸门、move-to-main 壳编排、toggle fallback 与网格
> 生产工厂只读闭包逐个拆成可注入缝，用假 IO 穷尽分支。

### 本轮新增缝与直测域

| 缝/域 | 覆盖分支 |
|---|---|
| `WindowManager+Toggle+FocusResolution` 分支缝 | 候选截断/聚焦被拒/未落位/display 缺失各臂 |
| `AtomicBoundsEnvironment` 跨屏闸门缝 | 跨屏原子写放行/拒绝两路 |
| `MoveToMainShellEnvironment` 编排缝 | 管线成功/失败/回滚/已在上屏的壳汇总 |
| `ToggleFallbackEnvironment`（`RunnerToggleFallbackSeamTests`） | 无候选/空帧过滤/owner 消失/自身 pid 排除/命中/主屏缓存 |
| `ToggleRoutesEnvironment`（`RunnerToggleRoutesSeamTests`） | 三入口路由的分支与生产工厂只读闭包 smoke |
| 网格生产工厂只读闭包（`RunnerTerminalGridCreateSeamTests`） | `planWorkArea`/偏好读取/`cgDisplayID`/launch/list/bundle 解析 |

### 第十一轮终测水位（run `46803288421`，`2cef4f8`）

- Sources 240 个文件、行 **88.48%（28668/32399）**、函数 **81.07%（3692/4554）**、
  0 个零覆盖文件。
- 确定性增量：`WindowManager+Toggle+FocusResolution` 63→**0**、
  `TerminalGridController` 282→**20**、`CarbonHotKey` 121→**9**。
- `MoveWindow` 141→141、`Toggle+Routes` 68→84（后者为环境抖动，下一轮被
  单环境重构消掉）。
- 气泡两文件维持 `InputBubbleController` 8、`+Submission` 10。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2）；
上述缝把「决策分支」转成了 CLI 直测，但真实 CGWindowList/AX 写/真实移动的
生产闭包体仍只能由真机 E2E 覆盖，如实记为「未跑」。

## 2026-12-02 覆盖率收口第十二轮（Toggle+Routes 单环境收口）

> 第十一轮 `WindowManager+Toggle+Routes` 的 84 行缺口里，大部分不是生产分支，
> 而是三个入口各自重复的 `if let environment { ... } else { 生产 }` 双份代码——
> 注入测试只覆盖前半，后半整段计为未覆盖。本轮改成入口处一次解析
> `let env = environment ?? productionRoutesEnvironment(...)`，删除全部双份块，
> 让注入测试直接执行唯一的实现路径。

### 改动与效果

- `WindowManager+Toggle+Routes.swift`：新增
  `productionRoutesEnvironment(for:operationID:)` 工厂；三个入口统一 `env` 单路径；
  净删约 95 行重复分支。剩余 19 行全部是生产工厂里四条真实操作闭包体
  （`floatAndSettle`/`moveFrame`/`moveToMainPipeline`/`saveSingleDisplayRecord`），
  归因 **B-env**。
- `RunnerToggleRoutesSeamTests` 增加生产工厂只读闭包 smoke（screens/mainScreen/
  quartzVisibleFrame/displayID/displayIndex）。

### 第十二轮终测水位（run `46805733243`，`e2d4d69`）

- Sources 240 个文件、行 **88.81%（28697/32313）**、函数 **80.88%（3705/4581）**。
- 确定性增量：`Toggle+Routes` 84→**19**（+65）；`MoveWindow` 100→60、
  `WindowManager+Toggle` 74→67 为环境条件臂抖动，不做回归判读。
- 总行数 +29（28668→28697），其中 Routes 的 +65 被同期 Window/AX 抖动部分抵消；
  棘轮对比仍按文件 delta 判读。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道。Routes 剩余 19 行即生产工厂真实操作闭包体，
只能在真机执行移动/落库时覆盖，如实记为「未跑」。

## 2026-12-02 覆盖率收口第十三轮（设置窗内容注入 / 安装扫描缝 / 网格工厂 smoke）

> 设置窗域此前 88 行缺口的主因不是分支没测，而是 CI 离屏渲染 SwiftUI 全树触发
> `AttributeGraph: cycle detected` 硬崩（B268 在案），整域 profraw 连同断言一起丢失。
> 本轮给 `SettingsWindowController` 增加内容注入构造：生产 `shared` 仍走 SwiftUI
> 全树，Runner 注入纯 NSView 内容后 show/快照钩子/委托回调全部可直测。安装扫描则把
> `mdfind`/确认框/错误框/废纸篓/Finder 全提成 `InstallationsEnvironment`，后台回调抽成
> `applyInstallationScan`，主线程落地不再依赖 `@State` 存储语义。

### 本轮新增缝与直测域

| 缝/域 | 覆盖分支 |
|---|---|
| `SettingsWindowController(contentViewController:)` 注入构造 | 构建契约/初始几何/show(true)/show(false)/快照双态/写入失败/委托四回调 |
| `maybeSnapshotForDebug(prefixOverride:)` | 环境变量等价路径 + 空前缀零副作用 |
| `InstallationsEnvironment`（`RunnerInstallationsSeamTests`） | 重入守卫/Finder 定位/单项取消/确认/失败/批量空/取消/部分失败/全成功/生产工厂构造 smoke |
| `applyInstallationScan` 抽取（92fa8b0） | 后台扫描完成后的主线程落地（checking 复位/日志字段） |
| 网格生产工厂只读闭包（2be30c3） | `planWorkArea`/偏好读取/`cgDisplayID`/launch/list/bundle 解析 |

### 第十三轮终测水位（run `46809573554`，`39d71b8`；并发调度使收尾步骤被取消，
覆盖率采集与 artifact 上传均已完成）

- Sources 240 个文件、行 **89.37%（28904/32342）**、函数 **81.58%（3747/4593）**、
  0 个零覆盖文件。
- 确定性增量：`SettingsWindowController` 88→**9**、`SettingsView+Installations`
  78→**22**（文件总行数 100→127，缝代码计入）、`TerminalGridController` 20→**16**。
  `WindowManager+Toggle+Routes` 19→12 属 AX/前台窗守卫的环境条件臂抖动，不做
  回归判读。
- `SettingsWindowController` 剩余 9 行：60-62 图标成功分支（CI runner 的 bundle
  无应用图标）、119-120 无 contentView 守卫、141-142/146-147 位图与图形上下文创建
  失败防御臂。119-120 已在下一轮补测。
- `SettingsView+Installations` 剩余 22 行：生产工厂里的 `NSAlert.runModal`（C2）、
  `mdfind`（真实 Spotlight 查询）、`trashItem`（真实废纸篓）、
  `activateFileViewerSelecting`（真实 Finder），归 C2/B-env。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2）。
设置窗/安装扫描的剩余行均为真实模态弹窗与真实文件系统动作，只能在真机 E2E
覆盖，如实记为「未跑」。

## 2026-12-02 覆盖率收口第十四轮（崩溃归档失败臂 / hook 请求失败臂 / 空快照守卫）

> 第十三轮后剩余缺口里，`CrashSignalHandler` 的归档成功体（22 行）是唯一还能安全
> 直测的大块：把 `archivePreviousCrashFatalIfNeeded` 的 fatal 路径与归档目录参数化
> （默认值即生产路径，生产调用零改动），Runner 在临时目录直测「非空归档 / 空文件
> 删除 / 不存在零副作用 / 归档目录不可建走 catch」。同批补了 hook 测试请求的
> 传输失败臂、设置窗无 contentView 守卫，并删除 `TitleEditorService` 的死属性。

### 本轮改动

- `CrashSignalHandler.archivePreviousCrashFatalIfNeeded(fatalPath:archiveDirectory:)`
  参数化（B343），新增 4 条断言；成功体 22 行 + catch 分支转绿。
- `RunnerHookTestAndAXReadTests`：`sendHookRequest` 连接 127.0.0.1:1 失败 →
  `completion(.failure)`（URLSession 错误分支）。
- `RunnerSettingsWindowControllerTests`：`contentView = nil` → 渲染守卫提前返回。
- `TitleEditorService` 删除未使用的私有计算属性（死代码）。

### 第十四轮终测水位（run `46811609113`，`3799454`）

- Sources 240 个文件、行 **89.39%（28910/32341）**、函数 **81.53%（3744/4592）**、
  0 个零覆盖文件。
- 确定性增量：`CrashSignalHandler` 113→**91**、`SettingsWindowController` 9→**7**。
  Window 模块较上轮少覆盖约 7 行，属 AX/前台窗守卫的环境条件臂抖动，不做回归判读。
- `CrashSignalHandler` 剩余 91 行：26-30 lazy FD（仅 handler 首次触发）、86-89
  单例 deinit、128-207 `crashSignalHandler` 真身（C5）、301-302 同秒归档重名防御臂
  （时间戳秒级，测试内难以确定性构造）。
- `SettingsWindowController` 剩余 7 行：60-62 图标成功分支（CI bundle 无图标）、
  141-142/146-147 位图与图形上下文创建失败防御臂。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道。剩余行全部是真实信号终止路径（C5）、模态弹窗（C2）、
真实 Spotlight/废纸篓/Finder、AX/yabai 写与生产库写入（C7），只能在真机 E2E
覆盖，如实记为「未跑」。

## 2026-12-02 覆盖率收口第十五轮（Toggle 四路分发缝 / bind 终端判定缝 / preview 配置缝）

> 本轮三处缺口都不是「分支没测」，而是「生产入口把测试挡在门外」：
> ①`performToggleCore` 的四路 switch 直接调真实动作，注入无从下手；
> ②`SessionWindowRegistry.bind` 的终端守卫在 CI 恒拒（测试进程不是终端），
> created/merged/alias 编排永远走不到；③`preview()` 直接读生产偏好，
> 注入配置就会写偏好。三处均按既有「struct 闭包 + 生产工厂 + 默认参数」模式提缝，
> 生产调用零改动。

### 本轮新增缝与直测域

| 缝/域 | 覆盖分支 |
|---|---|
| `ToggleDispatchEnvironment` + `dispatchToggleRoute`（`RunnerToggleDispatchSeamTests`） | 四路动作唯一性与参数透传 / windowID 非空才登记冷却与审计 / 审计 eventType+mode 同源 / 生产工厂构造 smoke |
| `bind(isTerminalPID:)`（`RunnerRegistryBindSeamTests`） | created/merged/alias 三态结局、内存+临时库持久化、事件描述、非终端拒绝臂 |
| `preview(config:)`（`RunnerVoiceAnnouncementTests` 增补） | none 早退 / template 插值 / audioFile 未选 / audioFile 缺失回退（mock 合成器零发声） |

### 第十五轮终测水位（run `46816803259`，`0f5bada`）

- Sources 240 个文件、行 **89.71%（29036/32367）**、函数 **81.57%（3754/4602）**、
  0 个零覆盖文件。
- 确定性增量：`SessionWindowRegistry` 45→**6**、`VoiceAnnouncementManager` 50→**18**、
  `WindowManager+Toggle` 69→**40**。`ScreenOverlayManager+Display` 47→35、
  `AgentCLI` 10→19、`Toggle+Routes` 19→21 属环境条件臂抖动，不做回归判读。
- 剩余行归因：Toggle 40 行 = executor 预算熔断 / 前台窗变化 / 慢 toggle 记账 /
  toggle record 决策日志（生产 ToggleEngine 库）/ 生产工厂闭包体；
  Registry 6 行 = init 终端分支（需真实终端 PID）/ windowNumber 缺失时的 AX 解析；
  Voice 18 行 = llmSummary 网络请求 / audioFile 真实路径播放 / 队列完成回调。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2）。
生产工厂闭包体与真实移动/播放只能在真机执行，如实记为「未跑」。

## 2026-12-02 覆盖率收口第十六轮（announceCompletion 配置缝 / 死代码清理）

> `announceCompletion` 与 preview 同源问题：直接读生产偏好导致分发臂无法注入。
> 本轮提 `announceCompletion(payload:config:)` 重载（默认即生产偏好），并补
> `preview()` 生产包装器的 none 早退转发；同时删除 `SessionWindowRegistry`
> 未使用的 `completedBindingCount` 死属性。

### 本轮改动

- `VoiceAnnouncementManager.announceCompletion(payload:config:)`：none 早退 /
  template 插值入队 / audioFile 空路径回退「对话完成」三臂直测（mock 合成器）。
- `preview()` 包装器在 CI 默认 none 偏好下安全覆盖转发层（非 none 则跳过，
  避免真实发声）。
- 删除 `SessionWindowRegistry.completedBindingCount`（全仓零引用）。

### 第十六轮终测水位（run `46820544379`，`2b3ad22`）

- Sources 240 个文件、行 **89.69%（29032/32369）**、函数 **81.50%（3750/4601）**、
  0 个零覆盖文件。
- 确定性增量：`WindowManager+Toggle` 40→**33**、`VoiceAnnouncementManager` 18→**13**、
  `SessionWindowRegistry` 6→**3**（死属性删除）、`Toggle+Routes` 21→19。
  同期 `WindowManager+Finding` 14→**34**（+20）为 AX/前台窗守卫的环境条件臂抖动，
  总覆盖行数因此净 -4，不做业务回归判读；棘轮对比按文件 delta 判读。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道。剩余行与上一轮同源：生产闭包体、真实 TTS/音频、
真实 AX/yabai 写与生产库写入（C7），只能在真机 E2E 覆盖，如实记为「未跑」。

## 2026-12-02 覆盖率收口第十七轮（单实例/安装位置/AX 提示缝 + 菜单后缀纯判定）

> 与第十五、十六轮同一类缺口：生产入口把测试挡在门外。`findExistingInstance`
> 直接读 `Bundle.main`/`NSWorkspace`；安装位置校验直接弹框+重定位+terminate；
> AX 提示直接调度打开系统设置；图标落地直接写 `NSApp`。本轮按既有「struct 闭包 +
> 生产工厂 + 默认参数」模式提缝，生产默认逐项等价；菜单停用后缀提为纯函数。
> 延迟副作用（0.2s terminate / 0.4s 打开设置）保留在生产包装器内，避免把
> non-escaping/non-Sendable 闭包传给 `asyncAfter` 触发 StrictConcurrency 告警。

### 本轮新增缝与直测域

| 缝/域 | 覆盖分支 |
|---|---|
| `findExistingInstance(bundleID:runningApps:currentPID:)`（`RunnerAppDelegateInstanceSeamTests`） | 无 bundle / 无匹配 / 同 bundle 他进程命中（路径与版本链透传）/ 当前进程自排除 |
| `applyApplicationIcon(icon:apply:)` | 无图标早退 / 有图标落地闭包 |
| `enforceExpectedInstallLocation(environment:)` | 非 .app、开发白名单、预期路径三臂合法；异常位置有候选→open 首个存在项；无候选→不 open；两臂均弹框+诊断 |
| `promptAccessibilityIfNeeded(isGranted:)` | 已授权返回 false / 未授权返回 true（真实 0.4s 调度留在生产包装器） |
| `layoutConflictSuffix(isLayoutEnabled:conflict:)`（`RunnerAppDelegateMenuSeamTests`） | 四象限（启用×冲突）+ fresh AppDelegate 无菜单项刷新 smoke |

### 第十七轮终测水位（run `46827411602`，`654399f`）

- Sources 240 个文件、行 **89.81%（29110/32413）**、函数 **81.55%（3761/4612）**、
  0 个零覆盖文件。
- 确定性增量：`AppDelegate+Instance` 78→**44**（−34）、`AppDelegate+Menu`
  71→**67**（−4）。同期 `WindowManager+Finding` 34→14（−20）、
  `Overlay+Display` 35→47（+12）、`WindowManager+Toggle` 33→40（+7）、
  `WindowManager` 61→63、`Toggle+Routes` 19→21、`YabaiClient` 4→8 属 AX/前台窗
  守卫的环境条件臂抖动；总覆盖行净 +78，棘轮对比按文件 delta 判读。
- `AppDelegate+Instance` 剩余 44 行归因：`showWrongLocationAlert` 模态弹窗
  258-278（C2）；生产包装器 terminate 调度 136-139（C1）与 alert 闭包体 131-132；
  `promptAccessibilityIfNeeded()` 生产包装器 173-190（仅启动调用，调度会打开
  真实系统设置）；`currentAppVersion` 的 bundle 版本存在臂 210 与 `installedVersion`
  的 CFBundleVersion 回退臂 239-243（Runner 裸二进制无 Info.plist，需真实 .app）。
- `AppDelegate+Menu` 剩余 67 行归因：状态栏构建 19-26（C6）、菜单动作
  164-230（真实 toggle/网格/设置/退出，C1/UI）、图标候选命中与无图标回退
  （CI bundle/工作目录形状相关）。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2）。
生产包装器的 terminate/系统设置打开、模态弹窗与真实菜单动作只能在真机执行，
如实记为「未跑」。

## 2026-12-02 覆盖率收口第十八轮（B350 闸门/定时器早退臂）

> 本轮不新增缝，只补两条既有早退臂：`HotKeyManager.triggerToggleIfNeeded`
> 的在飞闸门拦截（不派发、不复位、不记完成）与 `ScreenOverlayManager.startRefreshTimer`
> 的崩溃循环抑制 / 自动刷新挂起（不建 Timer，零 WindowServer 交互）。现场属性
> 全部保存还原，不触发任何真实 toggle 或 overlay 窗口。

### 第十八轮终测水位（run `46831028784`，`9780764`）

- Sources 240 个文件、行 **89.92%（29146/32413）**、函数 **81.46%（3757/4612）**、
  0 个零覆盖文件。
- 相对第十七轮净 +36 行，全部为缺口下降（无文件倒退）：
  `Overlay+Display` 47→**35**（−12）、`WindowManager+Toggle` 40→**33**（−7）、
  `HotKeyManager+Monitors` 51→**45**（−6，B350 在飞闸门臂）、`YabaiClient`
  8→**4**、`ScreenOverlayManager` 52→**49**（B350 Timer 守卫臂）、`WindowManager`
  63→**61**、`Toggle+Routes` 21→**19**。函数覆盖 3761→3757 的小幅回落属 AX/前台窗
  环境条件臂抖动，按文件 delta 判读。
- 剩余行归因与第十七轮一致：AppDelegate 启动编排（C1）、模态弹窗（C2）、系统
  授权/管理（C3）、音频（C4）、信号处理器（C5）、SwiftUI 渲染（C6）、生产状态
  写入（C7），以及真实 AX/yabai/iTerm2 通道（B-env）。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2），
如实记为「未跑」。

## 2026-12-02 覆盖率收口第十九轮（B351 注册表加载缝 + 快照信封参数化）

> 两处「生产入口挡住测试」的小缝：`SessionWindowRegistry.init` 的加载期终端判定
> 提为注入参数（默认生产 `TerminalRegistry.isTerminalPID`），CI runner 无终端宿主
> pid，「保留有效绑定」臂此前不可达；`buildSnapshotsBody` 的列表来源参数化，
> 生产包装仍取共享控制器，注入假快照直测行字段与 ISO8601 时间格式。另补
> `findState` 内存 O(1) 命中直测。全部使用临时 SQLite 库，零生产库写。

### 本轮新增缝与直测域

| 缝/域 | 覆盖分支 |
|---|---|
| `SessionWindowRegistry.init(store:isTerminalPID:)`（`RunnerRegistryInitSeamTests`） | 默认判定下非终端 pid 清理（内存+库）；注入判定为终端 → 保留加载；`findState` 内存命中 |
| `buildSnapshotsBody(snapshots:)` | 快照信封 count / id / name / windowCount / capturedAt ISO8601 往返 |

### 第十九轮终测水位（run `46835237642`，`87f0496`）

- Sources 240 个文件、行 **89.91%（29145/32416）**、函数 **81.60%（3765/4614）**、
  0 个零覆盖文件。
- 确定性增量：`ClaudeHookServer+API` 53→**46**（−7，快照行字段臂）、
  `SessionWindowRegistry` 3→**2**（−1，加载保留臂）、`SessionWindowRegistry+Lookup`
  3→**2**（−1，内存命中臂）。同期 `WindowManager+Toggle` 33→40（+7）、
  `WindowManager` 61→63（+2）、`Toggle+Routes` 19→21（+2）、
  `SpaceController+Yabai` 0→2 属 AX/前台窗守卫的环境条件臂抖动；总覆盖行净 −1，
  函数覆盖 +8，棘轮对比按文件 delta 判读。
- 剩余行归因与前两轮一致：启动编排（C1）、模态弹窗（C2）、系统授权/管理（C3）、
  音频（C4）、信号处理器（C5）、SwiftUI 渲染（C6）、生产状态写入（C7），以及
  真实 AX/yabai/iTerm2 通道（B-env）。`ClaudeHookServer+API` 剩余行集中在真实
  动窗/建窗/通知/space 切换 handler 与 switch 的防御 default（目录全量已由
  `AgentApiEndpoint.all` 覆盖，default 仅防目录漂移）。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2），
如实记为「未跑」。

## 2026-12-02 覆盖率收口第二十轮（B352–B358：AX/CG/yabai/NSWorkspace 宿主点全注入 + 两处纯提取）

> 两批合测（B352–B355 与 B356–B358），共用同一次全量采集。共同主题：把
> 「生产入口直接摸 AX/CG/yabai/NSWorkspace」的宿主点提成可注入 environment
> 结构（默认 nil → 生产真实实现，注入路径与生产逐行等价），Runner 注入假原语
> 即可离线穷尽全部分支——零真实 AX 读、零 CG 枚举、零 yabai fork、零真实终端
> 拉起。另把 `ScreenIndexPreferences` 的 SQLite 解码与 `AgentCLI` 的窗口行整形
> 从 I/O 包装中提为可直测的纯函数/缝。新增 9 个 Runner 域、51 条断言。

### 本轮新增缝与直测域

| 缝/域 | 覆盖分支 |
|---|---|
| `ScreenIndexPreferences.loadFromSQLite(store:)`（`RunnerScreenIndexStoreSeamTests`） | SQLite 有效 JSON 解码保真 / 非法 JSON / 键缺失 / 沙箱文件缺失与非法 JSON 回退 default；临时库，零生产库写 |
| `WindowResolutionEnvironment` + `resolveWindow(identity:environment:)`（`RunnerWindowAXResolveSeamTests`） | 聚焦快路径命中 / exactID 扫描 / windowNumber 路径 / title trim 精确匹配 / 空标题守卫与全失配 |
| `WindowLookupEnvironment` + `findWindowByPID(_:windowID:environment:)`（同域 `runWindowLookupSeamTests`） | 聚焦快路径 / 全量 AX 列表命中 / 查询失败 / windowID 缺失早退 |
| `TerminalLaunchEnvironment` + `ensureTerminalRunning(...)`（`RunnerTerminalLaunchSeamTests`） | 已就绪放行且零拉起零睡眠 / 多实例不拉起 / LS 解析失败放行 / 拉起后首轮就绪 / 等待耗尽 |
| `SpaceQueryEnvironment` + `queryAllSpacesSnapshotAsync` 等（`RunnerOverlaySpaceQuerySeamTests`） | yabai 路径缺失早退 / spaces 查询失败与形状失败 / focused 命中 / displayIndex 映射与无匹配 / focused space 三态 / 全量快照缺 display 跳过 / 单 display 解析 |
| `FocusWindowEnvironment` + `focusWindowByCGWindowID`（`RunnerWindowFocusSeamTests`） | CG 未命中且零 AX 查找 / AX 未找到 / raise+focus 成功 / focus 写失败 |
| `YabaiSignalEnvironment` + `registerYabaiSignals`/`unregisterYabaiSignals`（`RunnerOverlaySignalRegisterSeamTests`） | 信号列表检查失败 / 已注册 / Bundle 脚本命中 / 工作目录命中 / 脚本缺失 / 注销仅发 remove |
| `AgentCLI.windowsListRows(entries:includeAll:)`（`RunnerAgentCLIWindowsListTests`） | layer0 过滤 / 在屏与最短边 ≥80px 门槛 / `--all` 旁路 / 可选字段缺省不落键 / 缺 bounds 行形状 / 空列表 |
| `TerminalTextWalkEnvironment` + `terminalScreenText`（`RunnerTerminalScreenTextSeamTests`） | 根即文本区 / 深层深度优先 / 空值文本区下沉 / 无子树 / 非文本区 / 40 次访问上限 |

### 第二十轮终测水位（run `46851065258`，`9e24914`）

- Sources 240 个文件、行 **90.46%（29395/32495）**、函数 **81.49%（3794/4656）**、
  0 个零覆盖文件。
- 相对第十九轮（29145/32416，89.91%）净 **+250 行**，确定性增量：
  `WindowManager+WindowQuery` 51→**3**（−48）、`ScreenOverlayManager+SpaceQuery`
  46→**1**（−45）、`WindowManager+WindowResolution` 27→**1**（−26）、
  `ScreenOverlayManager+Signal` 47→**25**（−22）、`TerminalGridController+Automation`
  57→**36**（−21）、`ScreenIndexPreferences` 58→**49**（−9）、`AgentCLI` 19→**10**
  （−9）、`ScreenOverlayManager` 49→**45**（−4）、`WindowManager+AXRead` 18→**14**（−4）。
  同期 `ScreenOverlayManager+Display` 35→47（+12）、`YabaiClient` 4→8、`SpaceController`
  3→5 属 AX/显示上下文环境抖动，无业务倒退；按文件 delta 判读。函数覆盖 3765→3794
  （+29），占比 81.60%→81.49% 的小幅回落系新增 environment 闭包计入函数总数。
- 剩余行归因不变：启动编排（C1）、模态弹窗（C2）、系统授权/管理（C3）、音频（C4）、
  信号处理器与不可达防御臂（C5）、SwiftUI 渲染（C6）、生产状态写入（C7），以及真实
  AX/yabai/iTerm2 通道（B-env）。`ScreenIndexPreferences` 剩余 49 行集中在生产
  `load()`/`save()` 的 SQLite 读写与错误回退（C7/C5），解码纯函数已由 B352 直测；
  `WindowManager+WindowQuery` 剩 3 行、`+SpaceQuery`/`+WindowResolution` 各剩 1 行，
  均为生产默认闭包接线（C7）。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2），
如实记为「未跑」。

## 2026-12-02 覆盖率收口第二十一轮（补齐最后 5 行 CLI 可测分支）

> 第二十轮全量扫描后仅剩两处未覆盖的确定性分支，本轮补齐：`AgentCLICommand.apiEndpoint`
> 的 snapshotsList / float 两臂（纯端点表查询），以及 `deliverCellsToTargetSpace` 写回后
> 目标 space 始终不收敛时的 5s 轮询耗尽臂（attempted=1 / delivered=0，虚拟时钟推进，
> 零真实等待）。其余剩余行均已归因 C1–C7/B-env。

### 本轮新增断言

| 域 | 覆盖分支 |
|---|---|
| `runAgentAccessTests` | snapshotsList → `/api/v1/snapshots`、float → `/api/v1/windows/float` 端点表两臂 |
| `runSpaceDeliverySeamTests` | 写回后 space 未收敛 → 150ms × ≥30 轮耗尽 5s 预算，delivered 不计数 |

### 第二十一轮终测水位（run `46860398210`，`21fa791`）

- Sources 240 个文件、行 **90.50%（29407/32495）**、函数 **81.53%（3796/4656）**、
  0 个零覆盖文件。
- 相对第二十轮净 +12 行：确定性 5 行（`AgentCLI` 10→**8**、
  `TerminalGridController+SpaceDelivery` 34→**31**），其余 7 行为环境抖动
  （`YabaiClient` 8→**4**、`WindowManager` 63→**61**、`SpaceController+Yabai` 1→**0**）。
- 剩余行归因与第二十轮一致；CLI 可确定性直测的分支至此已全部覆盖，余下均为
  C1–C7 与真实 AX/yabai/iTerm2 通道（B-env）。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2），
如实记为「未跑」。

## 2026-12-02 覆盖率收口第二十二轮（启动前置编排 B359）

> 启动链前半段（崩溃处理器安装 → 启动审计 → 单实例复用/接管 → AX 竞态自愈 →
> 排他锁重试 → 安装位置校验）从 `applicationDidFinishLaunching` 原样搬入
> `AppDelegate.performLaunchPreflight(environment:)`。生产默认 `nil` 走真实实现
> （调用顺序、日志字段、早退条件逐行等价）；Runner 注入假闭包后零信号处理器安装、
> 零真实进程终止、零 0.3/0.5s 睡眠、零弹窗，17 条断言穷尽全部早退分支。

### 本轮新增断言

| 域 | 覆盖分支 |
|---|---|
| `runLaunchPreflightSeamTests` | 初始化顺序固定；同版本复用（含既有版本未知）；异版本接管（优雅退出 / 未退出补 SIGTERM）；AX 自愈派生成功退出 / 派生失败继续；上轮已自愈放弃 / 非 bundle 放弃；排他锁首败重试成功 / 二次失败终止；安装位置拒绝停止 |

### 第二十二轮终测水位（run `46868419735`，`d9cee0e`）

- Sources 241 个文件、行 **90.70%（29512/32539）**、函数 **81.12%（3803/4688）**、
  0 个零覆盖文件。
- 相对第二十一轮净 **+105 行**：确定性 **+98**——`AppDelegate.swift` 由 6/242 变为
  6/139（搬出 103 行），其中 98 行在新文件 `AppDelegate+LaunchPreflight.swift`
  （98/147）被直测覆盖；其余 +7 为环境抖动（`ScreenOverlayManager+Display`
  47→**35**、`SpaceController` 5→**3**、`WindowManager` 61→**63**、
  `YabaiClient` 4→**8**、`SpaceController+Yabai` 0→**1**）。
- 函数占比 81.53%→81.12% 的回落系新增 32 个函数（30 个生产工厂闭包 + 2 个方法），
  仅 2 个方法在测试中执行；30 个工厂闭包只在真实 App 启动时运行，属 C7。
- `AppDelegate.swift` 剩余 133 行是前置编排之后的菜单/热键/浮层/定时器/观察者
  UI 编排（C1/C6/C7）；新文件剩余 49 行是生产工厂闭包体（C7）。
- 剩余行归因不变：C1–C7 与真实 AX/yabai/iTerm2 通道（B-env）。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2），
如实记为「未跑」。

## 2026-12-02 覆盖率收口第二十三轮（B360–B362：崩溃取证 / 退出日志 / 审计 SQL 失败臂）

> 本轮三批合测，共用同一次全量采集。共同主题：把此前只有成功路径的 I/O 与 SQL
> 编排补上「失败臂」直测——全部走临时目录/临时库，零生产路径写。
> B360：`capturePreviousCrashFatalDate(fatalPath:)` 路径参数化（默认即生产路径），
> 成功分支可在临时 fatal 文件直测；补 `captureTail` 输出不可写臂与同秒归档碰撞臂。
> B361：`ExitJournal.lastExitReason(filePath:)` 路径参数化，文件不可读 → nil 可直测；
> 补 Doctor「launch 无配对 exit 且 pid 存活」提示行与 Codex 安装三条 IO 失败臂。
> B362：`saveToggleRecord` 的 UPDATE/INSERT × prepare/step 四条 SQL 失败臂，以及
> 迁移事务内 `DROP TABLE` 失败（`windows` 为视图）的 ROLLBACK 不变量。

### 本轮新增断言

| 域 | 覆盖分支 |
|---|---|
| `runCrashContextTests` | `capturePreviousCrashFatalDate(fatalPath:)` 非空文件捕获 mtime / 空文件不记录 / 缺失文件不记录；`captureTail` 输出父目录不可建 → 静默失败不产出 |
| `runCrashSignalTests` | 同秒两次归档同名文件 → 先删旧归档再 move，原 fatal 不被清空 |
| `runDoctorReportTailTests` | launch 无配对 exit 且 pid 仍存活 → 「另有 N 个存活实例」提示行 |
| `runStorageSweepTests` | `lastExitReason(filePath:)` 注入不可读路径 → nil |
| `runHookWalkTests` | Codex 安装三条 IO 失败臂：home 是文件 / `.codex` 被文件占位 / `hooks.json` 是目录 |
| `runStoreDatabaseTests` | `saveToggleRecord` 四臂（UPDATE prepare/step、INSERT prepare/step）；视图迁移 `DROP TABLE` 失败 → 回滚后视图/数据/无 windows_v2 残留 |

### 第二十三轮终测水位（run `46879809581`，`ddcd70e`）

- Sources 241 个文件、行 **90.92%（29582/32538）**、函数 **81.08%（3801/4688）**、
  0 个零覆盖文件。
- 相对第二十二轮（29512/32539，90.70%）净 **+70 行**，确定性 **+53**：
  `WindowStateStore+ToggleRecord` 200→**218**（全文件覆盖；B362 四臂）、
  `CrashContextRecorder+IO` 150→**161**（B360 写失败臂）、
  `CrashContextRecorder` 190→**198**（全文件覆盖；B360 成功分支）、
  `CodexHookInstaller` 188→**195**（B361 三失败臂）、
  `WindowStateStore+Database` 273→**278**（B362 迁移回滚）、
  `Doctor` 428→**430**、`ExitJournal` 148→**149**（全文件覆盖）、
  `HookInstaller` 213→**214**。其余 **+17** 为环境抖动
  （`WindowManager+Toggle` 237→**244**、`YabaiClient` 163→**167**、
  `CrashSignalHandler` 121→**123**、`WindowManager+Toggle+Routes` 303→**305**、
  `WindowManager` 44→**46**）。总行数 −1 系 B360/B361 源码缝参数化后的行数变化。
- 函数覆盖 3803→**3801**（/4688），占比 81.12%→81.08% 的轻微回落为 2 个
  环境相关函数的执行抖动，无文件倒退。
- 剩余行归因不变：启动编排（C1）、模态弹窗（C2）、系统授权/管理（C3）、音频（C4）、
  信号处理器与不可达防御臂（C5）、SwiftUI 渲染（C6）、生产状态写入（C7），以及真实
  AX/yabai/iTerm2 通道（B-env）。`WindowStateStore+ToggleRecord`、
  `CrashContextRecorder`、`ExitJournal` 三个文件已无未覆盖行；`WindowStateStore+Database`
  剩余 6 行为 BEGIN/COMMIT 失败臂（任何阻塞写锁也会先挡住更早的 CREATE，属 C5）。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2），
如实记为「未跑」。

## 2026-12-02 覆盖率收口第二十四轮（B363：SQL step 失败臂与 Hook 写入失败臂）

> 延续第二十三轮的失败臂主题：`sqlite3_step` 层失败（prepare 通过、约束违例）
> 与 Hook 安装/卸载的写入失败。全部夹具走临时目录/临时库，零生产路径写。
> - `AuditLogger.insertEventSync`：预建同名表并追加 `req TEXT NOT NULL` 列 →
>   INSERT 省略该列，prepare 通过、step 约束失败 → 记日志安全返回、零落行。
> - `WindowStateStore.saveWindowState`：重建 34 列 windows 表并加 `CHECK(pid < 0)` →
>   传 `pid: 1`，prepare 通过、step 约束失败 → 零落行。
> - Hook 写入五臂：helper 脚本父目录不可创建（`/dev/null` 下）、helper 写入目标是
>   目录（原子写失败）、Claude 安装 home 是普通文件（辅助脚本安装早退）、Claude 卸载
>   父目录只读、Codex 卸载父目录只读。

### 本轮新增断言

| 域 | 覆盖分支 |
|---|---|
| `runAuditLoggerTests` | `insertEventSync` step 约束失败 → 记日志安全返回且零落行 |
| `runStorageSweepTests` | `saveWindowState` step 约束失败（CHECK pid<0）→ 记日志安全返回且零落行 |
| `runHookInstallSweepTests` | helper 目录不可创建 / helper 写入失败 / Claude 安装辅助脚本早退 / Claude 卸载写入失败 / Codex 卸载写入失败 |

### 第二十四轮终测水位（run `46884368235`，`c9a5d2c`）

- Sources 241 个文件、行 **90.83%（29555/32538）**、函数 **81.14%（3804/4688）**、
  0 个零覆盖文件。
- 相对第二十三轮（29582/32538，90.92%）净 **−27 行**，其中确定性 **+15**：
  `AuditLogger` 149→**152**（全文件覆盖）、`WindowStateStore+Bindings` 233→**235**
  （全文件覆盖）、`HookInstaller` 214→**221**、`CodexHookInstaller` 195→**198**；
  其余 **−42** 为环境抖动（`WindowManager+Finding` 201→**181**、
  `ScreenOverlayManager+Display` 188→**176**、`WindowManager+Toggle` 244→**237**、
  `WindowManager+AXRead` 86→**84**、`WindowManager+Toggle+Routes` 305→**303**），
  另 `SpaceController+Yabai` 247→**248** 为正向抖动。
- 本轮 25 条 FAIL 均为已知环境性断言（yabai 探测/space 查询/真实终端 comm/
  pipeline blind/hookDispatch/perf A7），与 B363 断言无关；B363 六条断言在日志中
  逐条 PASS。
- `HookInstaller` 剩余 5 行为序列化/UTF-8 编码恒成功臂（50-51、88、253、322，C5）；
  `CodexHookInstaller` 剩余 2 行为序列化恒成功臂（177、215，C5）。
- 剩余行归因不变：C1–C7 与真实 AX/yabai/iTerm2 通道（B-env）。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2），
如实记为「未跑」。

## 2026-12-02 覆盖率收口第二十五轮（B364：默认闭包体与关闭门）

> 收口确定性前沿的最后一类：生产默认参数闭包体与显式关闭门。这些代码一直存在，
> 但既有夹具全部显式注入替代闭包或先开偏好，默认体从未执行。
> - `RemoteSpoolDrainer.replayDeferred`：hook 关闭时的早退丢弃臂（积压诚实丢弃）。
> - `FrameConvergence.convergeFramePolling`：省略 `sleep` 参数 + 非收敛输入 →
>   默认 `usleep` 闭包体真实执行。
> - `FrameWriteExecutor`：省略 `pollSleep` 参数 → 默认 `usleep` 实现跑完整轮询。
> - `YabaiEnvironmentProbe.probe`：省略 `fileExists` 参数 → 默认真实文件系统检查。
> - `frontmostAppDescriptor`：真实 NSWorkspace 直读的形状契约（该函数已被既有
>   夹具覆盖，本断言只补契约，不新增行）。

### 本轮新增断言

| 域 | 覆盖分支 |
|---|---|
| `runSpoolDrainSeamTests` | `replayDeferred` hook 关闭 → 积压丢弃且零回灌调用 |
| `runRestoreOrchestrationTests` | `convergeFramePolling` 省略 sleep + 非收敛 → 默认 usleep 体 |
| `runConvergencePipelineTests` | `FrameWriteExecutor` 省略 pollSleep → 默认 usleep 路径可跑 |
| `runPureSweepATests` | `probe` 省略 fileExists → 默认闭包路径；`frontmostAppDescriptor` 非空 |

### 第二十五轮终测水位（run `46890219927`，`4681fd2`）

- Sources 241 个文件、行 **90.92%（29583/32538）**、函数 **81.23%（3808/4688）**、
  0 个零覆盖文件。
- 相对第二十四轮（29555/32538，90.83%）净 **+28 行**，其中确定性 **+7**：
  `RemoteSpoolDrain` 353→**357**、`FrameConvergence` 111→**112**、
  `FrameWriteExecutor` 116→**117**、`YabaiEnvironmentProbe` 56→**57**；
  其余 **+21** 为环境抖动（`WindowManager+Finding` 181→**201** 回弹、
  `WindowManager+AXRead` 84→**86**、`SpaceController+Yabai` 248→**247**）。
  `frontmostAppDescriptor` 无行增量（既有夹具已覆盖）。
- 本轮 27 条 FAIL 均为已知环境性断言（yabai 探测/space 查询/真实终端 comm 的
  bind149 与 registry 组/pipeline blind/hookDispatch/perf A7），与 B364 断言无关；
  B364 五条断言在日志中逐条 PASS。
- 剩余行归因不变：C1–C7 与真实 AX/yabai/iTerm2 通道（B-env）；确定性可测前沿
  在本轮后已清空，后续轮次以归因复核与抖动监控为主。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2），
如实记为「未跑」。

## 2026-12-02 覆盖率收口第二十六轮（B365：restore 落位复核与决策便捷包装）

> 第二十五轮声明「确定性可测前沿已清空」，本轮复核仍找到五处从未执行的确定性分支，
> 全部在 restore/窗口切换决策层——正是用户点名要求「堆得密密麻麻」的核心逻辑：
> - `performSourcePreSwitch`：fresh 拓扑下 `switchNeeded` 且 focus/refocus 双层通道
>   全失败 → `spaceExact=false` 如实降级（既有夹具只覆盖成功与不可解析臂）。
> - `performMoveFailureStage`：clamp 重试路径在 `targetSpace` 可知时执行落位复核
>   （`landingSpaceQueries` 记一次），审计带真实落位 `spaceExact` 与 `clampedRestore`。
> - `WindowManager.shouldRestoreCurrentWindow(store:)`：注入 store 的便捷包装
>   （无 windowID 变体，走 AX 查询路径，不碰生产记录库）。
> - `MCPRegistration.register`：生产桥路径解析臂（`fileExists` 注入恒 true →
>   走 `mcpBinaryPath()` 分支，此前只测过恒 false 的报缺臂）。
> - `InputBubbleController.followTick`：第 5 拍触发语音让位巡检
>   （`voiceYieldScanCounter` 节拍分支此前零覆盖）。

### 本轮新增断言

| 域 | 覆盖分支 |
|---|---|
| `runRestoreStageTests` | fresh `switchNeeded` + 双层通道全失败 → `spaceExact=false`、target 屏/space 记录、源屏可见 space 保留且两条通道都调用 |
| `runRestoreStageClampTests` | clamp 重试 + `targetSpace` 可知 → 落位复核执行一次；审计 `spaceExact=Optional(true)` 且 `clampedRestore=true` |
| `runToggleDecisionInputTests` | `shouldRestoreCurrentWindow(store:)` 便捷包装返回布尔真值 |
| `runMCPRegistrationTests` | 生产桥路径存在（`fileExists` 恒 true）→ 注册成功且 changed |
| `runBubbleLifecycleArmTests` | `followTick` 第 5 拍触发语音让位巡检（计数 4→5） |

### 第二十六轮终测水位（run `46899325017`，`4698432`）

- Sources 241 个文件、行 **90.96%（29596/32538）**、函数 **81.16%（3805/4688）**、
  0 个零覆盖文件。
- 相对第二十五轮（29583/32538，90.92%）净 **+13 行**，其中确定性 **+10**：
  `ToggleEngine+Restore+Stages` 447→**451**、`WindowManager+Toggle+Decision`
  122→**125**、`InputBubbleController+Follow` 62→**64**、`MCPRegistration`
  174→**175**；其余 **+3** 为环境抖动（`Toggle` 237→**244**、`Toggle+Routes`
  303→**305** 回弹，`YabaiClient` 167→**163**、`SpaceController` 153→**151** 回落）。
- 全量 run 共 28 条 FAIL：27 条为已知环境性断言（yabai 探测/space 查询/真实终端
  comm 的 bind149 与 registry 组/pipeline blind/hookDispatch/perf A7），另 1 条为
  本轮夹具断言笔误——审计字段按 `String(describing: Bool?)` 约定应为
  `"Optional(true)"`，夹具误写 `"true"`。已在该提交后的 `0debd09` 修正，并以
  定向域 run（`domains=runRestoreStageClampTests`）验证转 PASS；修正只动断言
  字符串，不改变覆盖率分子分母。
- 剩余行归因复核不变：C1–C7 与真实 AX/yabai/iTerm2 通道（B-env）。本轮补测后
  确定性可测前沿再次清空；后续轮次以归因复核与抖动监控为主。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2），
如实记为「未跑」。

## 2026-12-02 覆盖率收口第二十七轮（B366：SessionStart 直驱、语音兜底与注入缝）

> 第二十六轮后再次复核，仍找到七处从未执行的确定性分支，横跨 hook 分发、语音
> 播报、space 查询与 restore 决策：
> - `ClaudeHookServer+Request`：SessionStart 事件分发臂（此前直驱只覆盖 Stop /
>   PreToolUse / PermissionRequest），无终端上下文 → 409 `no_terminal_context`。
> - `VoiceAnnouncementManager`：`announceCompletion` 的 audioFile 非空路径入队
>   （此前只测 `audioFilePath=nil` 的提示朗读臂）与待问收尾在音频后追加等待提示。
> - `VoiceAnnouncementManager+LLMSummary`：`speakFallback` 末端兜底——LLM 失败、
>   消息为空且用户模板被清空时仍念「对话完成」。
> - `SpaceController+Context`：`isEnabled=false` 时显示局部 space 查询直接 nil
>   （不 fork yabai）。
> - `SpaceController+Yabai`：`processRunnerOverride` 注入缝短路（零 fork 返回替身）。
> - `ToggleEngine+Restore+Stages`：拓扑不可用 + `sourceYabaiDisp=0` 回退旧路径时
>   如实判 `noContext`，不谎报精确落位。
> - `WindowManager+TerminalContext+Helpers`：幽灵 PID（NSRunningApplication 解析
>   失败）走 `ps -o comm=` 兜底命名。

### 本轮新增断言

| 域 | 覆盖分支 |
|---|---|
| `runHookDispatchTests` | SessionStart 无终端上下文 → 409 `no_terminal_context`、`handled=false` |
| `runVoiceAnnouncementTests` | audioFile 非空路径入队且缺文件回落朗读；待问收尾追加等待提示入队 |
| `runVoiceAnnouncementTests` | `speakFallback` 空消息 + 空模板 → 兜底念「对话完成」 |
| `runSpaceDisplayLocalTests` | `isEnabled=false` 查询路径直接 nil（不 fork yabai） |
| `runSpaceDisplayLocalTests` | `processRunnerOverride` 注入缝返回替身结果（零 fork） |
| `runRestoreStageTests` | 拓扑不可用 + 缺屏号 → `noContext` 不谎报精确 |
| `runTerminalContextMatchTests` | 幽灵 PID 走 ps 兜底命名且无匹配窗口 |

### 第二十七轮终测水位（run `46919945727`，`811e0aa`）

- Sources 241 个文件、行 **90.98%（29603/32538）**、函数 **81.34%（3813/4688）**、
  0 个零覆盖文件。
- 相对第二十六轮（29596/32538，90.96%）净 **+7 行**，其中确定性 **+10**：
  `VoiceAnnouncementManager` 202→**205**（162/170/171）、
  `VoiceAnnouncementManager+LLMSummary` 162→**164**（245/246）、
  `ClaudeHookServer+Request` 171→**172**（126）、
  `SpaceController+Context` 125→**126**（102）、
  `SpaceController+Yabai` 247→**248**（235）、
  `ToggleEngine+Restore+Stages` 451→**452**（286）、
  `WindowManager+TerminalContext+Helpers` 64→**65**（92）。
  其余 **−3** 为环境抖动：`YabaiClient` 163→**167**（which/bash 探测）、
  `SpaceController` 151→**153**（health-check timer 体）、
  `TerminalGridController+TargetResolve` 108→**108**（2 行换位）、
  `WindowManager+Toggle+Routes` 305→**303**、`WindowManager+Toggle` 244→**237**。
- 函数 **+8**：确定性 +1（`WindowManager+TerminalContext+Helpers` 64→**65**），
  其余为抖动（`SpaceController` +2、`TerminalGridController+TargetResolve` +3、
  `WindowManager+Toggle` +4、`WindowManager+Toggle+Routes` −2）。
- 全量 run 共 27 条 FAIL，均为第二十六轮已归因的已知环境性断言（yabai 探测/
  space 查询/overlay 三态/真实终端 comm 的 bind149 与 registry 组/pipeline blind/
  hookDispatch/perf A7），与本轮 B366 断言无关；B366 八条断言在日志中逐条 PASS。
- 剩余行归因不变：C1–C7 与真实 AX/yabai/iTerm2 通道（B-env）；确定性可测前沿
  再次清空，后续轮次以归因复核与抖动监控为主。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2），
如实记为「未跑」。

## 2026-12-03 覆盖率收口第二十八轮（B367：UPS 自动绑定丢失、无参包装与禁用刷新）

> 第二十七轮后复核，仍找到三处从未执行的确定性分支：
> - `HookEventHandler+WindowResolution`：UPS 前台终端窗自动绑定后回读绑定立即
>   丢失 → `.none` 早退（此前只测绑定成功臂）。
> - `WindowManager+Toggle+Decision`：`shouldRestoreCurrentWindow()` 无参包装
>   （固定委托 `ToggleEngine.shared`）此前无直测。
> - `ScreenOverlayManager+Display`：`applyPreferenceRefresh` 偏好禁用早退臂
>   （hideOverlays + 计时日志后返回，不建窗）；偏好变更触发的保存 workItem 体
>   （160-171）同轮首次执行。

### 本轮新增断言

| 域 | 覆盖分支 |
|---|---|
| `runWindowResolutionSeamTests` | UPS 自动绑定后绑定立即丢失 → `none` |
| `runToggleDecisionInputTests` | 无参包装与 `ToggleEngine.shared` 直调一致（只读生产记录库） |
| `runOverlayPreferenceRefreshTests`（新域） | 禁用态构造、禁用刷新走隐藏早退、连续刷新幂等无残留 |

### 第二十八轮终测水位（run `46925812495`，`0f1b32d`）

- Sources 241 个文件、行 **91.00%（29608/32538）**、函数 **81.36%（3814/4688）**、
  0 个零覆盖文件。
- 相对第二十七轮（29603/32538，90.98%）净 **+5 行**，其中确定性 **+27**：
  `ScreenOverlayManager+Display` 176→**199**（160-171 保存 workItem 体、
  202-212 禁用刷新早退）、`WindowManager+Toggle+Decision` 125→**128**（104-106）、
  `HookEventHandler+WindowResolution` 179→**180**（189）。
  其余 **−22** 为环境抖动：`WindowManager+Finding` 201→**181**（95-114）、
  `WindowManager+AXRead` 86→**84**（40、80）。
- 函数净 **+1**：`ScreenOverlayManager+Display` 14→**15**、
  `WindowManager+Toggle+Decision` 7→**8**，抖动 `WindowManager+AXRead` 10→**9**。
- 全量 run 共 27 条 FAIL，均为第二十七轮已归因的已知环境性断言（yabai 探测/
  space 查询/overlay 三态/真实终端 comm 的 bind149 与 registry 组/pipeline blind/
  hookDispatch/perf A7），与本轮 B367 断言无关；B367 五条断言在日志中逐条 PASS。
- 剩余行归因不变：C1–C7 与真实 AX/yabai/iTerm2 通道（B-env）；确定性可测前沿
  再次清空，后续轮次以归因复核与抖动监控为主。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2），
如实记为「未跑」。

## 2026-12-03 覆盖率收口第二十九轮（B368：浮层不建窗守卫与绑定 DB 兜底）

> 第二十八轮后复核，确定性前沿再清出 13 个目标行（新缝另连带 2 行）：
> - `ScreenOverlayManager+Display`：输入气泡抑制与崩溃循环熔断在 `showOverlays` /
>   `updateOverlaysInPlace` 的四个 no-op 早退臂（10-11 / 16-17 / 94-95 / 100-101）。
> - `ScreenOverlayManager.setEnabled(false)` 隐藏分支（254-255）。
> - `ScreenOverlayManager+SpaceQuery.getYabaiPath` 自定义路径命中臂（29）。
> - `ScreenOverlayManager+Signal.cancelPendingSignalRefreshes` 取消体（50）。
> - `SessionWindowRegistry.binding(for:)` 新增 `isTerminalPID` 注入缝后，直查
>   「有效候选直接返回」臂（34）与 DB 兜底「有效回填」两行（62-63）首次执行。

### 本轮新增断言

| 域 | 覆盖分支 |
|---|---|
| `runOverlayGuardTests`（新域） | 自定义 yabai 路径返回、气泡抑制/崩溃熔断四臂 no-op、`setEnabled(false)` 隐藏、信号刷新取消清空（5 条） |
| `runRegistryBindingFallbackTests`（新域） | DB 兜底有效绑定回填内存、损坏绑定删库返回 nil（3 条） |

构造约束：浮层域用 `startTimerAutomatically:false` 不启 Timer/不注册 observer，
偏好赋值触发的异步保存/刷新在同步段内立即取消，且先关 `isEnabled` 再解除气泡
抑制，全程零窗口创建；偏好落 pid 隔离 `/tmp` 沙箱。绑定域注入 pid 隔离临时 DB，
零生产库读写。

### 第二十九轮终测水位（run `46933058340`，`e2d4509`）

- Sources 241 个文件、行 **91.14%（29655/32539）**、函数 **81.28%（3811/4689）**、
  0 个零覆盖文件。
- 相对第二十八轮（29608/32538，91.00%）净 **+47 行**：确定性 **+15**
  （`ScreenOverlayManager+Display` 199→**207**、`ScreenOverlayManager` 153→**155**、
  `ScreenOverlayManager+SpaceQuery` 92→**93**、`ScreenOverlayManager+Signal`
  91→**92**、`SessionWindowRegistry+Lookup` 90→**93**），环境抖动 **+32**
  （`WindowManager+Finding` 181→**201**、`WindowManager+Toggle` 237→**244**、
  `WindowManager+AXRead` 84→**86**、`WindowManager+Toggle+Routes` 303→**305**、
  `RemoteSpoolDrain` 357→**358**）。
- 分母 32538→32539：`binding(for:)` 多行签名与默认参数新增一条可计数行。
- 函数净 **−3**：确定性 **+1**（`binding(for:)` 新签名 + 默认参数闭包替换旧签名，
  −3/+4），环境抖动 **−4**（`TerminalGridController+TargetResolve` −3、
  `WindowManager+Toggle` −4、`Toggle+Routes` −1，另 `AXRead` +1、`Routes` +3）。
- 全量 run 共 27 条 FAIL，与第二十八轮逐条同集（yabai 探测/space 查询/overlay
  三态/真实终端 comm 的 bind149 与 registry 组/pipeline blind/hookDispatch/
  perf A7 等环境性断言）；B368 八条断言在日志中逐条 PASS。
- 剩余行归因不变：C1–C7 与真实 AX/yabai/iTerm2 通道（B-env）；确定性可测前沿
  再次清空，后续轮次以归因复核与抖动监控为主。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2），
如实记为「未跑」。

## 2026-12-03 覆盖率收口第三十轮（B369：浮层刷新 fast path 编排）

> 第二十九轮后复核，`refreshSpaceIndices` 的 fast path 与结果回写编排整体零覆盖
> （`SpaceQueryEnvironment` 缝此前只服务 SpaceQuery 层）。本轮把 environment
> 贯通到编排层：`refreshSpaceIndices(force:environment:)` 新增注入缝（默认 nil =
> 生产），线程化到 `queryAllSpacesSnapshotAsync` / `queryFocusedSpaceIndexAsync` /
> `getPerScreenSpaceIndexAsync`；`SpaceQueryEnvironment` 收紧为严格 `Sendable`
> （闭包 `@Sendable`），因为 environment 会被送进 fallback 的 task group 子任务
> （Swift 6 零警告门禁要求）。

### 本轮新增断言

| 域 | 覆盖分支 |
|---|---|
| `runOverlayRefreshOrchestrationTests`（新域） | 禁用门/挂起门早退、fast path 单次全量查询、按 display 分组回写 displayIndex+spaceIndex、屏数不符补窗走熔断、force 清缓存后继续刷新（6 条） |

构造约束：注入假 yabai 结果（零 fork）；`startTimerAutomatically:false` 不起
Timer/不注册信号与 observer；`crashLoopSuppressed=true` 使补窗路径早退——全程
零窗口创建。

### 第三十轮终测水位（run `46935128015`，`78bbdb8`）

- Sources 241 个文件、行 **91.15%（29661/32540）**、函数 **81.47%（3820/4689）**、
  0 个零覆盖文件。
- 相对第二十九轮（29655/32539，91.14%）净 **+6 行**：确定性 **+29**
  （`ScreenOverlayManager+Refresh` 139→**168**：fast path 76-99 全段首次执行，
  fallback 的分查/回主线程应用亦随注入缝稳定执行），环境抖动 **−23**
  （`ScreenOverlayManager+Display` 207→**195**、`WindowManager+Toggle` 244→**237**、
  `WindowManager+Toggle+Routes` 305→**303**、`RemoteSpoolDrain` 358→**357**、
  `SpaceController+Yabai` 248→**247**）。
- 分母 32539→32540：`refreshSpaceIndices` 新增 `environment` 参数签名一行。
- 函数净 **+9**：确定性 **+5**（`ScreenOverlayManager+Refresh` 13→**18**，fast path
  的 map/grouping 与 applyRefreshResults 路径首次执行），环境抖动 **+4**
  （`TerminalGridController+TargetResolve` +3、`WindowManager+Toggle` +4、
  `ScreenOverlayManager+Display` −1、`WindowManager+Toggle+Routes` −2）。
- 全量 run 共 25 条 FAIL，均为已知环境性断言（yabai 探测/space 查询/overlay
  三态/真实终端 comm 的 bind149 与 registry 组/pipeline blind/hookDispatch/
  perf A7）；B369 六条断言在日志中逐条 PASS。
- 剩余行以 C1–C7 与真实 AX/yabai/iTerm2 通道（B-env）为主，另有少量浮层偏好
  编排臂（`applyPreferenceRefresh` 的 show_overlays 分支等）留待后续轮次。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2），
如实记为「未跑」。

## 2026-12-03 覆盖率收口第三十一轮（B370：屏幕变化 debounce 与 toggle 后刷新）

> 第三十轮后复核，`ScreenOverlayManager` 的事件驱动臂整体零覆盖：`handleScreenChange`
> 的 debounce work item（清 display 缓存 → 取消挂起信号刷新 → enabled/熔断门分流）、
> init 的崩溃循环熔断日志、`schedulePostToggleRefresh` 的合并与落地。本轮只放宽
> `handleScreenChange` 的 `private` 为 internal（`#selector` 注册点不变，生产行为零
> 变化），Runner 直驱同步入口 + 让 debounce work item 在真实主队列上落地。

### 本轮新增断言

| 域 | 覆盖分支 |
|---|---|
| `runOverlayScreenChangeTests`（新域） | init 60s 内致命信号 → `crashLoopSuppressed` 置位；`handleScreenChange` 禁用臂清缓存后早退；启用臂清缓存 + 气泡抑制下 `updateOverlaysInPlace` no-op 仍走 finished 收尾；`schedulePostToggleRefresh` 连发两次只保留后一个 work item、0.3s 后恰一次 force refresh + 一次广播（5 条） |

构造约束：`startTimerAutomatically:false` 不起 Timer/不注册信号与 observer；输入
气泡抑制或 `crashLoopSuppressed` 保证 `showOverlays`/`updateOverlaysInPlace` 短路
——全程零窗口创建；崩溃循环测试注入的 `previousCrashFatalAt` 测后立即还原。

### 第三十一轮终测水位（run `46938721966`，`7784b7e`）

- Sources 241 个文件、行 **91.25%（29692/32540）**、函数 **81.36%（3815/4689）**、
  0 个零覆盖文件。
- 相对第三十轮（29661/32540，91.15%）净 **+31 行**：确定性 **+47**
  （`ScreenOverlayManager` 155→**198**：`handleScreenChange` 208-246 与熔断日志
  136-137 全段首次执行，文件行覆盖达 **100%**；`ScreenOverlayManager+Signal`
  92→**96**：post-toggle work item 落地臂），环境抖动 **−16**
  （`WindowManager+Finding` 201→**181**、`YabaiClient` 167→**163**、
  `WindowManager+AXRead` 86→**84**，另 `WindowManager+Toggle` 237→**244**、
  `WindowManager+Toggle+Routes` 303→**305**、`SpaceController+Yabai` 247→**248**）。
- 分母 32540 不变（`private` → internal 不新增可计数行）。
- 函数净 **−5**：确定性 **+3**（`ScreenOverlayManager` 32→**34**、
  `ScreenOverlayManager+Signal` 9→**10**），环境抖动 **−8**
  （`WindowManager+Toggle` 18→**14**、`TerminalGridController+TargetResolve`
  27→**24**、`SpaceController` 25→**24**、`WindowManager+AXRead` 10→**9**，
  另 `WindowManager+Toggle+Routes` 23→**24**）。
- 全量 run 共 25 条 FAIL，与第三十轮逐条同集（yabai 探测/space 查询/overlay
  三态/真实终端 comm 的 bind149 与 registry 组/pipeline blind/hookDispatch/
  perf A7 等环境性断言）；B370 五条断言在日志中逐条 PASS。
- 剩余行归因不变：C1–C7 与真实 AX/yabai/iTerm2 通道（B-env）。浮层域本轮后
  只剩 `Display` 的偏好刷新 show_overlays/弱引用/保存 work item 三臂与
  stale-window 关闭（后者需真实窗口，E2E），留待第三十二轮。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2），
如实记为「未跑」。

## 2026-12-03 覆盖率收口第三十二轮（B371：浮层偏好刷新 show / 弱引用 / 保存三臂）

> 第三十一轮后复核 `ScreenOverlayManager+Display.swift` 的偏好刷新编排：偏好启用且
> `overlayWindows` 为空时 `applyPreferenceRefresh` 的 `showOverlays()` 早退臂、
> `schedulePreferenceRefresh` work item 的弱引用守卫、`schedulePreferenceSave` work item
> 落地（快照保存 + finished 计时）三处仍零覆盖。本轮不新增生产缝——`applyPreferenceRefresh`、
> `pendingPreference*WorkItem` 与 `setOverlaysSuppressedForInputBubble` 已是 internal
> （B370 放宽/既有构造缝），Runner 直驱同步入口并在真实主队列等待 work item 落地。

### 本轮新增断言

| 域 | 覆盖分支 |
|---|---|
| `runOverlayPreferenceRefreshTests`（既有域，+3 组 5 条） | B：启用 + 空窗口 → `showOverlays()` 分支（气泡抑制让 showOverlays no-op，仅驱动 show_overlays 早退日志，零窗口）；C：调度刷新后释放实例 → work item 醒来走 `guard let self else { return }`；D：偏好保存 work item 0.2s 后执行 `snapshot.save()` + finished 计时并清空 pending 引用（合计 8 条断言） |

构造约束：`startTimerAutomatically:false` 不起 Timer/不注册信号与 observer；B/C 段
用输入气泡抑制保证 `showOverlays` 短路——全程零窗口创建；D 段写入的是 pid 隔离的
`/tmp` 沙箱偏好文件（`isProductionAppProcess=false`），测前快照/测后还原，生产三源
零触碰。C 段弱引用观测用局部 `WeakBox` 盒类（局部 `weak var` 会触发
`#WeakMutability` 零警告门禁）。

### 第三十二轮终测水位（run `46947004269`，`94ab785`）

- Sources 241 个文件、行 **91.37%（29733/32540）**、函数 **81.55%（3824/4689）**、
  0 个零覆盖文件。
- 相对第三十一轮（29692/32540，91.25%）净 **+41 行**：确定性 **+24**
  （`ScreenOverlayManager+Display` 195→**219**：160-171 的 show_overlays 早退、
  188-189 的弱引用守卫、215-226 的保存 work item 落地三臂首次执行；剩余 132-134
  陈旧窗关闭需真实窗口、273 `fallbackUUIDFromHash` 为不可达兜底，共 4 行），
  环境抖动 **+17**（`WindowManager+Finding` 181→**201**、`YabaiClient` 163→**167**、
  `WindowManager+AXRead` 84→**86**，另 `WindowManager+Toggle` 244→**237**、
  `WindowManager+Toggle+Routes` 305→**303**）。
- 分母 32540 不变（本轮零生产签名变化）。
- 函数净 **+9**：确定性 **+1**（`ScreenOverlayManager+Display` 14→**15**，保存 work
  item 闭包首次执行），环境抖动 **+8**（`WindowManager+Toggle` 14→**18**、
  `TerminalGridController+TargetResolve` 24→**27**、`SpaceController` 24→**25**、
  `WindowManager+AXRead` 9→**10**，另 `WindowManager+Toggle+Routes` 24→**23**）。
- 全量 run 共 **27** 条 FAIL：25 条与第三十一轮逐条同集（yabai 探测/space 查询/
  overlay 三态/真实终端 comm 的 bind149 与 registry 组/perf A7 等环境性断言），
  另 2 条为 `pipeline: blind 兜底路 Return 恰一次且在粘贴之后` 与
  `pipeline: blind 收尾 phase 归 idle`——粘贴落定计时在 CI 上的已知抖动断言
  （第三十/三十一轮 PASS，本轮 FAIL，属既有环境性族，不是本轮引入）。B371 五条
  新断言在日志中逐条 PASS（A0-D1 共 8 条全 PASS）。
- 浮层域本轮后只剩 `Display` 的 4 行（132-134 需真实窗口、273 不可达）与
  `Rebuild` 的唤醒/补射/自审计窗臂（E2E）；其余剩余行全部落入 C1–C7 与真实
  AX/yabai/iTerm2 通道（B-env），见下节第三十三轮全量归因。

### B-env 通道状态（诚实声明）

本轮仍未重跑 B-env 真机通道（无自托管 Mac，托管 runner 无 yabai/AX/iTerm2），
如实记为「未跑」。

## 2026-12-03 剩余未覆盖行全量归因（第三十三轮：可测前沿清零复核）

> 第三十二轮后，对全仓 122 个仍有未覆盖行的 `Sources/` 文件逐文件复核「是否存在
> 可注入缝的纯分支」。结论：**CLI 可驱动的确定性前沿已清零**——剩余行全部落在
> C1–C7 豁免类或真实机器通道（B-env / E2E）。本节的分类表即发布验收口径
> ③（物理不可达行逐项归因）的当前全量快照；以后每轮只更新数字，不再重复逐文件论证。
> 文末附逐文件行区间清单，可对照最新 `coverage.lcov` 直接核验。第三十四轮（B373）
> 把 HotKey 真机 E2E 接入 CI 后，数字刷新为 121 文件 / 2728 行（B-env 917→840）；
> 第三十五轮再打穿 `setupCGEventTap` 未授权守卫与 `resetToDefaultShortcut` 无变化
> 早退两臂，数字刷新为 121 文件 / 2696 行（B-env 840→808）；第三十六至三十八轮
> （同一 `test/coverage-round36` 分支）再打穿系统签名分类 / 缺 Info.plist 跳过 /
> mdfind 非法查询、NaN 编码失败臂与多组生产工厂闭包体、异步生产闭包与
> `yabaiKnows`，最新为 **119 文件 / 2590 行**（C1 410→366、C2 76→44、
> B-env 808→786、C5 119→111，`SessionRestoreStore` 与 `TerminalGridStore` 清零）。

### 分类汇总（按未覆盖行数降序）

| 类别 | 文件数 | 未覆盖行 | 代表文件（未覆盖行） | 不可测原因 / 替代验证 |
|---|---:|---:|---|---|
| B-env 真实通道 | 36 | 786 | `HotKeyManager` 58、`WindowManager+MoveWindow` 54、`WindowManager+Layout` 49、`TitleEditorService+Channels` 47、`ClaudeHookServer+API` 46、`HotKeyManager+Monitors` 45 | 托管 runner 无 yabai / iTerm2 / 双屏；HotKey E2E 已接入 CI 并真实执行（AX=true）。其余真机 E2E 需证书签名 + TCC 授权。替代：`Tests/e2e/README.md` 登记的环境变量开关用例 |
| C6 SwiftUI 渲染 | 30 | 763 | `SettingsView+ClaudeHookSection` 81、`LANSettingsView` 73、`SettingsView+AgentAccessSection` 67、`SettingsView+TerminalGridSection` 65、`SettingsView+TerminalGridActions` 47、`SettingsView+InputBubbleSection` 46 | 视图 `body` 闭包脱离渲染树求值即崩（SIGTRAP 实证）；纯决策已抽到可测类型并在 Runner 覆盖 |
| C1 启动/菜单/单实例 | 8 | 366 | `AppDelegate` 133、`CrashSignalHandler` 89、`AppDelegate+Menu` 67、`AppDelegate+Instance` 44、`DockBadgeManager` 11、`AppDelegate+LaunchPreflight` 8 | 进程启动/菜单动作/信号安装只能真实启动执行；重入即重复起 hook server/定时器。替代：生产日常启动 + `--diagnose` 冒烟 |
| C3 系统授权/管理 | 5 | 248 | `SpaceController+SARecoveryAdmin` 68、`WindowManager` 61、`SettingsView+PermissionsSection` 47、`SpaceController+Recovery` 38、`LoginItemManager` 34 | 会拉起系统授权弹窗/提权框；测试规范禁止触发。替代：状态机与判定纯函数已单测，真机授权流人工验收 |
| C7 生产默认闭包/状态写入 | 13 | 191 | `ScreenIndexPreferences` 49、`InputBubbleAutoShow` 29、`WindowManager+Toggle+Routes` 19、`HookEventHandler+WindowMove+Execute` 14、`HookEventHandler+WindowResolution` 13、`HookEventHandler+WindowMove` 13 | 注入缝的 nil 分支只在生产走（真实 singleton / yabai / DB）；测试只走注入分支。替代：注入分支等价行为已锁定 |
| C5 物理不可达防御臂 | 19 | 111 | `HookEventHandler+SessionStart` 52、`Support+Diagnostics` 15、`AgentCLI` 8、`HookInstaller` 5、`PerfMonitor` 4、`HookScriptGenerator` 4 | JSON 序列化/编码失败在合法输入下不可达；决策契约违反分支按设计不可触发。替代：纯函数真值表 + 契约断言 |
| C2 真实模态弹窗 | 1 | 44 | `TitleEditorService` 44 | `NSAlert.runModal` 在 CLI 挂死；测试规范禁止。替代：弹窗判定分支已单测，文案真机人工核对 |
| C4 音频 | 5 | 52 | `SettingsComponents+Audio` 28、`SoundManager` 11、`VoiceAnnouncementManager` 10、`VoiceAnnouncementManager+Queue` 2、`VoiceAnnouncementManager+LLMSummary` 1 | NSSound / AVSpeech 真实出声打扰用户。替代：选音/静默门/队列纯函数已单测，真机人工试听 |
| E2E 真实窗口生命周期 | 2 | 29 | `ScreenOverlayManager+Rebuild` 25、`ScreenOverlayManager+Display` 4 | 需真实建窗/关窗；overlay 测试要求零窗口创建。替代：`VIBEFOCUS_OVERLAY_E2E=1` 等真机用例 |
| **合计** | **119** | **2590** | — | — |

### 复核方法与边界

- 逐文件核对三类信号：① 未覆盖行是否位于注入缝（closure struct / defaulted param /
  environment）的**非 nil 分支**；② 是否只依赖 `NSScreen`/`NSWorkspace`/`NSWindow`
  的真实状态；③ 是否属于纯函数但仅因边界输入未构造而漏测。
- 本轮补测边界输入后，未再发现第 ③ 类。此前各轮已把可提纯的决策抽成
  `*Decision`/`*Plan`/`*Resolver` 类型（Runner 真值表穷尽），剩余行均为 IO 编排或
  平台状态读取。
- 判据不是「行数好看」：任何一行若能在 CLI 通道内以注入方式执行，都不得留在本表。
  新增未覆盖行时，先按上表归类，归类失败即说明出现了新的可测前沿，需开轮补测。

### 后续可推进项（非阻塞）

- B-env：有自托管 Mac 时按 `Tests/e2e/README.md` 逐域跑 `VIBEFOCUS_*_E2E=1`，
  可把 B-env 行转化为「真机通道已执行」的度量（B244 方案），但不替代本表的豁免归因。
- E2E：`VIBEFOCUS_OVERLAY_E2E=1` 可覆盖 `ScreenOverlayManager+Display` 的陈旧窗关闭
  与 `+Rebuild` 的唤醒重建/补射/可见性自审计臂。

<details>
<summary>附录：逐文件未覆盖行区间（119 文件 / 2590 行，按行数降序）</summary>

| 文件 | 类别 | 未覆盖行 | 行区间 |
|---|---|---:|---|
| `App/AppDelegate.swift` | C1 | 133 | 21-22,31-123,125-129,138-144,146-147,154-163,165-166,173-177,179-185 |
| `Support/CrashSignalHandler.swift` | C1 | 89 | 26-30,86-89,128-207 |
| `Settings/SettingsView+ClaudeHookSection.swift` | C6 | 81 | 32-39,62-65,70-81,85-87,92-98,113-116,123-126,145-148,167-170,189-193,214-217,246-258,261-262,267-268,274-278 |
| `Settings/LANSettingsView.swift` | C6 | 73 | 28-33,59-60,97-100,113-118,171-172,222-223,228-232,248-257,306-317,322-335,355-356,366-373 |
| `Space/SpaceController+SARecoveryAdmin.swift` | C3 | 68 | 20-21,31-70,78-103 |
| `Settings/SettingsView+AgentAccessSection.swift` | C6 | 67 | 92-95,99-114,118-121,125-140,164-172,178-184,190-200 |
| `App/AppDelegate+Menu.swift` | C1 | 67 | 19-26,95-96,121-123,131,164-167,169-174,176-181,183-188,191-198,200-213,215-216,223-226,228-230 |
| `Settings/SettingsView+TerminalGridSection.swift` | C6 | 65 | 20-22,27-29,33-38,48-52,83,117-157,173-175,265-267 |
| `Window/WindowManager.swift` | C3 | 61 | 105-127,145-166,177-192 |
| `HotKey/HotKeyManager.swift` | B-env | 58 | 92-93,133-136,161-162,188-189,202-203,218-219,226-227,234-235,243-246,333-334,342-346,358-362,397-398,406-413,416-421,451-452,460-465 |
| `Window/WindowManager+MoveWindow.swift` | B-env | 54 | 107-110,224,256-258,278,311-315,382-383,591-593,599-601,604-617,700-717 |
| `Hook/HookEventHandler+SessionStart.swift` | C5 | 52 | 150-157,199-210,242-264,271-272,277-283 |
| `Window/WindowManager+Layout.swift` | B-env | 49 | 50-52,78-79,95-100,111-112,132-134,166-167,173-181,203-204,215-216,230-231,239,268-276,316-321 |
| `Overlay/ScreenIndexPreferences.swift` | C7 | 49 | 107-138,164-165,174-175,266-278 |
| `TitleEditor/TitleEditorService+Channels.swift` | B-env | 47 | 99-100,199-212,224-225,229-256,261 |
| `Settings/SettingsView+TerminalGridActions.swift` | C6 | 47 | 30-32,35-37,52-55,69,83-84,88-89,93-96,106-113,165-166,183-189,221-231 |
| `Settings/SettingsView+PermissionsSection.swift` | C3 | 47 | 25-26,39-40,44,48-50,55,72-78,103-104,126-127,132-133,152-153,190-207,211-212,216-217,221 |
| `Settings/SettingsView+InputBubbleSection.swift` | C6 | 46 | 62-63,74-81,86-96,111-112,126-127,144-145,159-160,179-182,196-197,221-222,246-247,261-262,277-278,287-289 |
| `Hook/ClaudeHookServer+API.swift` | B-env | 46 | 24-30,119,123,266-277,292,301-305,313-318,332,347,349,359,364-371,377 |
| `HotKey/HotKeyManager+Monitors.swift` | B-env | 45 | 29-30,36-38,142-149,175,201,217-221,237-241,257-262,280-293 |
| `TitleEditor/TitleEditorService.swift` | C2 | 44 | 192,194,209-211,213-243,245-252 |
| `App/AppDelegate+Instance.swift` | C1 | 44 | 131-132,136-139,173-174,182-190,210,239-243,258-278 |
| `HotKey/HotKeyManager+EventTap.swift` | B-env | 42 | 36-60,65-69,76-80,110,141-142,215-218 |
| `Space/SpaceController+Recovery.swift` | C3 | 38 | 14-16,23-38,194-212 |
| `Settings/SettingsView+CodexSection.swift` | C6 | 38 | 39-42,47-57,87-88,93-94,99-100,171-181,192-193,204-205,215-216 |
| `Window/WindowManager+MoveWindow+AXDirect.swift` | B-env | 34 | 156-166,172-173,187-189,200,223-224,233-242,270-273,300 |
| `Settings/SettingsView+HookTest.swift` | C6 | 34 | 46-74,101-102,116-117,140 |
| `Hook/UserNotificationPoster.swift` | B-env | 34 | 33-66 |
| `App/LoginItemManager.swift` | C3 | 34 | 57,90-95,99-103,135-136,146-161,163-166 |
| `Window/WindowManager+Toggle.swift` | B-env | 33 | 91-96,108-113,115-116,241-248,300-301,303-305,307-310,318-319 |
| `Window/WindowManager+AXWrite.swift` | B-env | 33 | 112-113,178-181,190-191,215-226,246,261-271,289 |
| `TerminalGrid/TerminalGridController+SpaceDelivery.swift` | B-env | 31 | 82-85,91-92,100-103,120-121,127-130,136,143-146,152-155,161-166 |
| `TerminalGrid/TerminalGridController+Automation.swift` | B-env | 31 | 148-150,210,216-217,221,225,229,237-238,344-347,356-364,367-373 |
| `Window/WindowManager+Restore.swift` | B-env | 30 | 51,85-90,105-127 |
| `Bubble/InputBubbleAutoShow.swift` | C7 | 29 | 183-187,189-194,199-201,234,238,242,250,259-260,266-267,271,311-313,322,324-325 |
| `Settings/SettingsComponents+Audio.swift` | C4 | 28 | 59-69,91,97-98,103-104,116-127 |
| `Settings/SettingsView+LayoutSection.swift` | C6 | 26 | 31-38,62-64,86-91,95-103 |
| `Overlay/ScreenOverlayManager+Rebuild.swift` | E2E | 25 | 41-42,54-55,72-86,134-139 |
| `Settings/SettingsView+WorkspaceSection.swift` | C6 | 24 | 23-24,47-55,59-60,83-91,105-106 |
| `Settings/SettingsView+OverlaySection.swift` | C6 | 24 | 112-115,141-144,170-173,199-202,227-230,247-250 |
| `TerminalGrid/TerminalGridController+TargetResolve.swift` | B-env | 23 | 19,63,71-90,106 |
| `Settings/SettingsUI.swift` | C6 | 23 | 330-337,339-346,348-354 |
| `Hook/ClaudeHookServer.swift` | B-env | 23 | 34-40,93-97,101-111 |
| `Settings/SettingsView+TerminalGridSnapshots.swift` | C6 | 22 | 15-22,63-65,70-76,81-82,86-87 |
| `Settings/SettingsView+Installations.swift` | C6 | 22 | 31-38,40-46,48-54 |
| `TitleEditor/TitleEditorService+TTYWriter.swift` | B-env | 20 | 29-38,64,76-78,113-118 |
| `Overlay/ScreenOverlayManager+Signal.swift` | B-env | 20 | 31-37,64-76 |
| `Bubble/InputBubbleHistoryPanel.swift` | C6 | 20 | 97-99,101-110,112,299-300,375-378 |
| `Window/WindowManager+Toggle+Routes.swift` | C7 | 19 | 58-60,62-65,72-75,81-88 |
| `Settings/SettingsView+SessionLists.swift` | C6 | 19 | 54-56,63-74,110-113 |
| `Settings/ScreenMinimapView.swift` | C6 | 19 | 19,106-111,176-181,185-190 |
| `Settings/SettingsView+SoundAntiDisturb.swift` | C6 | 18 | 56-61,74-79,99-104 |
| `Bubble/InputBubbleController+Panel.swift` | C6 | 18 | 62-63,65-66,68-69,77-78,87-88,111-112,115-116,118-119,122-123 |
| `Space/NativeSpaceBridge.swift` | B-env | 17 | 25-39,53-54 |
| `Support/Support+Diagnostics.swift` | C5 | 15 | 65-66,68-69,90-91,97-98,122,138-139,145-146,148-149 |
| `Window/WindowManager+Finding.swift` | B-env | 14 | 73-77,80-85,161-162,181 |
| `Window/WindowManager+AXRead.swift` | B-env | 14 | 60,108-114,178-182,188 |
| `TerminalGrid/TerminalGridController.swift` | B-env | 14 | 78-79,82-85,88-92,95-97 |
| `Hook/HookEventHandler+WindowMove+Execute.swift` | C7 | 14 | 107-112,126-133 |
| `Window/WindowManager+TerminalContext.swift` | B-env | 13 | 86-89,130,136-137,161-162,184-185,205-206 |
| `Space/CoordinateKit+Screen.swift` | B-env | 13 | 24,41,78,173-176,186-191 |
| `Settings/SettingsComponents+Shortcuts.swift` | C6 | 13 | 25-28,62-64,143-148 |
| `Overlay/ScreenOverlayManager+Refresh.swift` | B-env | 13 | 83,152-156,190-191,212-214,225-226 |
| `Hook/HookEventHandler+WindowResolution.swift` | C7 | 13 | 92-102,105,109 |
| `Hook/HookEventHandler+WindowMove.swift` | C7 | 13 | 193-203,262-263 |
| `Settings/SettingsView+SoundProjectRules.swift` | C6 | 12 | 15-17,42-43,79-84,93 |
| `Settings/SettingsComponents.swift` | C6 | 12 | 18,53-54,97-98,102-103,108-112 |
| `Hook/SessionActivityTracker.swift` | C7 | 12 | 75-80,123-127,168 |
| `Hook/HookEventHandler.swift` | C7 | 12 | 139-140,148-149,160-161,182-186,205 |
| `App/SoundManager.swift` | C4 | 11 | 19-22,165-166,396,401,421-423 |
| `App/DockBadgeManager.swift` | C1 | 11 | 11,67-71,79-83 |
| `Bubble/InputBubbleController+Submission.swift` | C7 | 10 | 10-14,81,274-277 |
| `Bubble/InputBubbleController+History.swift` | C6 | 10 | 14-21,28-29 |
| `App/VoiceAnnouncementManager.swift` | C4 | 10 | 153,173-179,227,238 |
| `Window/WindowManager+MoveWindow+PostMove.swift` | B-env | 8 | 52,94-98,119-120 |
| `Support/AgentCLI.swift` | C5 | 8 | 151,301,385-386,405-406,424-425 |
| `Settings/SettingsComponents+Navigation.swift` | C6 | 8 | 22,26,38-42,116 |
| `Bubble/InputBubbleController.swift` | C7 | 8 | 185-186,230-231,243-244,257-258 |
| `App/AppDelegate+LaunchPreflight.swift` | C1 | 8 | 58-59,64-69 |
| `Settings/SettingsWindowController.swift` | C1 | 7 | 60-62,141-142,146-147 |
| `App/AppDelegate+Sigterm.swift` | C1 | 7 | 17-23 |
| `Window/WindowStateStore+Database.swift` | C7 | 6 | 264-266,275-277 |
| `Window/WindowManager+Toggle+Decision.swift` | B-env | 6 | 145-149,169 |
| `Settings/SettingsView+SoundSection.swift` | C6 | 6 | 46-51 |
| `Hook/HookInstaller.swift` | C5 | 5 | 50-51,88,253,322 |
| `Window/WindowManager+ScreenPosition.swift` | B-env | 4 | 33,52,56-57 |
| `Support/PerfMonitor.swift` | C5 | 4 | 197,223-225 |
| `Space/YabaiClient.swift` | B-env | 4 | 69-70,82-83 |
| `Settings/SettingsView+HotKeySection.swift` | C6 | 4 | 36-37,41-42 |
| `Overlay/ScreenOverlayManager+Display.swift` | E2E | 4 | 132-134,273 |
| `Hook/HookScriptGenerator.swift` | C5 | 4 | 338-339,352,367 |
| `Bubble/InputBubbleHistoryPanelViews.swift` | C6 | 4 | 17,52,176,223 |
| `Window/WindowManager+WindowQuery.swift` | C7 | 3 | 38-40 |
| `Support/Support.swift` | C5 | 3 | 115,177,231 |
| `Support/CrashContextRecorder+IO.swift` | C5 | 3 | 116-117,202 |
| `Space/SpaceController.swift` | B-env | 3 | 128-129,132 |
| `Settings/SettingsView+VoiceAnnouncementSection.swift` | C6 | 3 | 126-128 |
| `Settings/GridSnapshotWidgets.swift` | C6 | 3 | 73,77-78 |
| `Hook/RemoteSpoolDrain.swift` | C7 | 3 | 225-226,477 |
| `App/VoiceAnnouncementManager+Persistence.swift` | C5 | 3 | 24-26 |
| `Support/Doctor.swift` | C5 | 2 | 225-226 |
| `Support/AXSelfHeal.swift` | C5 | 2 | 51-52 |
| `SessionRestore/SessionRestoreExecutor.swift` | B-env | 2 | 218-219 |
| `SessionRestore/SessionRestoreController.swift` | B-env | 2 | 319,346 |
| `Hook/SessionWindowRegistry.swift` | B-env | 2 | 109-110 |
| `Hook/CodexHookInstaller.swift` | C5 | 2 | 177,215 |
| `Hook/ClaudeHookServer+Request.swift` | B-env | 2 | 156-157 |
| `Bubble/InputBubbleViews.swift` | C6 | 2 | 172-173 |
| `App/VoiceAnnouncementManager+Queue.swift` | C4 | 2 | 92-93 |
| `Api/MCPRegistration.swift` | C5 | 2 | 185,210 |
| `Window/WindowManager+WindowResolution.swift` | B-env | 1 | 117 |
| `Toggle/ToggleEngine+Restore+Stages.swift` | C5 | 1 | 205 |
| `Support/FrameWriteExecutor.swift` | C5 | 1 | 211 |
| `Support/Doctor+InstallInventory.swift` | C5 | 1 | 123 |
| `Support/CGWindowEntry.swift` | C5 | 1 | 51 |
| `Space/SpaceController+Switch.swift` | B-env | 1 | 156 |
| `Bubble/MarkdownLiveRenderPlan.swift` | C5 | 1 | 215 |
| `App/VoiceAnnouncementManager+LLMSummary.swift` | C4 | 1 | 163 |
| `Api/AgentSettingsCatalog.swift` | C5 | 1 | 306 |
合计 119 个文件 / 2590 行。
</details>

## 2026-12-03 覆盖率收口第三十四轮（B373：HotKey 真机 E2E 接入 CI 逐域通道）

> 第三十三轮把 `HotKeyManager(+EventTap/+CarbonHotKey/+Monitors)` 整块归入 B-env
> 「无自托管 Mac，真机 E2E 不可跑」。本轮复核 `Tests/e2e/README.md` 的前置矩阵：
> 10 个 `*_E2E` 开关中只有 `VIBEFOCUS_HOTKEY_E2E` **不依赖 yabai / iTerm2 / 双屏**——
> 它只用进程内 Carbon `RegisterEventHotKey`、`NSEvent` monitor、`CGEvent.tapCreate`
> 与合成事件路由。托管 macOS runner 实测 AX 探针 `axTrusted=true`、
> `CGEventTap enabled successfully`，该通道在 CI 可真实执行；其余 9 个域的前置
> （真实终端/多屏/yabai/存活 claude 会话）在托管 runner 上仍不满足，保持关闭。

### 接线与断言

| 变更 | 覆盖分支 |
|---|---|
| `scripts/coverage_test_runner.sh` | 新增 `HOTKEY_E2E_DOMAINS=runHotKeyRealMachineE2E`，逐域进程注入 `VIBEFOCUS_HOTKEY_E2E=1`；E2E 互斥锁回收条件纳入热键域。其余 9 个 E2E 域保持关闭 |
| `RunnerHotKeyRealMachineTests` A2 | 二次 `registerHotKey()`：真实「先注销旧 ref 再注册」路径 |
| 同文件 E 段 | 强制 `accessibilityStatus=true` 后真实 `setupCGEventTap()`（CI 上真实建成 tap）；真实 tap 在位时 `reenableEventTap()` 自愈成功臂（`tapEnable` + `tapIsEnabled` + 记录） |
| 同文件 G 段 | 生产启动编排 `setup()`：`refreshAccessibilityStatus → setupCGEventTap → installHandlerIfNeeded → registerHotKey 全家族 → tap/monitor 二选一`，随后全量清场 |
| `runHotKeyOfflineRouteTests` A2 | 合成 CGEvent 命中主键/摆位键：`handleCGEvent` 消费路由 + 异步闭包；in-flight 闸门拦截，泵主队列 0.5s，零搬窗、零 beep |

安全边界：注册即系统级生效——全部断言同方法内同步完成、立即全家族注销，暴露窗
<100ms；不做真实键击注入（README 红线③）。离线域合成事件被 in-flight 闸门拦截，
主键臂同时刷新 `lastToggleTriggeredAt` 防看门狗 120s 强放。

定向 run `46953057702`（domains=runHotKeyRealMachineE2E）日志实证：
`Install hotkey handler status: 0`、`Register hotkey ⌃Q status: 0`、
`Registered title editor Carbon hotkey Ctrl+T`、`Registered input bubble Carbon hotkey ⌃X`、
`CGEventTap enabled successfully`、`HotKey setup start axTrusted=true`，断言全 PASS。

### 第三十四轮终测水位（run `46954756048`，`19f21b4`）

- Sources 241 个文件、行 **91.62%（29812/32540）**、函数 **81.66%（3829/4689）**、
  0 个零覆盖文件。
- 相对第三十二轮（29733/32540，91.37%）净 **+79 行**：确定性 **+92**
  （`HotKeyManager+EventTap` 84→**144**：`setupCGEventTap` 全段、主键/摆位命中
  路由与真实 tap reenable 成功臂；`HotKeyManager` 241→**264**：`setup()` 生产
  启动编排；`HotKeyManager+CarbonHotKey` 236→**245**：生产
  `RegisterEventHotKey` 闭包，文件行覆盖达 **100%**），环境抖动 **−13**
  （`WindowManager+Finding` 201→**181**、`WindowManager+AXRead` 86→**84**，
  另 `WindowManager+Toggle` 237→**244**、`WindowManager+Toggle+Routes`
  303→**305**）。
- 函数净 **+5**：确定性 **+11**（`HotKeyManager+CarbonHotKey` 26→**31**、
  `HotKeyManager+EventTap` 6→**11**、`HotKeyManager` 40→**41**），环境抖动
  **−6**（`TerminalGridController+TargetResolve` 27→**24**、
  `WindowManager+Toggle` 18→**14**、`WindowManager+AXRead` 10→**9**，另
  `WindowManager+Toggle+Routes` 23→**25**）。
- 全量 run 共 **25** 条 FAIL（394 域、5810 过），全部为已归因环境性断言
  （yabai 探测/space 查询/真实终端 comm 的 bind149 与 registry 组/overlay 查询/
  perf A7/hookDispatch/pipeline verifyNoAXWindow）；第三十二轮的两条
  `pipeline: blind` 粘贴落定计时抖动断言本轮 PASS。HotKey 真机 E2E
  **15 checks, 15 passed, 0 failed**（含二次注册、真实 tap reenable 自愈、
  `setup()` 编排与清场归零）。
- 分母 32540 不变（本轮只改测试与脚本，零新增可计数行）。

### B-env 通道状态（诚实声明，更新第三十一/三十二轮记录）

- 已执行：`VIBEFOCUS_HOTKEY_E2E=1`（托管 runner，AX=true，真实 Carbon 注册与
  CGEventTap 创建）。
- 仍未执行：`SIZE/FLOATSETTLE/GRID_SPACE/GRID_TARGET/GRID/SESSION_RESTORE/AXWRITE/
  TITLE/OVERLAY` 九个域——前置为真实 iTerm2/Terminal、双屏、yabai、存活 claude
  会话；托管 runner 不满足，且仓库无自托管 macOS runner（`gh api .../actions/runners`
  total_count=0，本机 ssh config 无 macOS 主机）。

## 2026-12-03 覆盖率收口第三十五轮（B373：HotKey 未授权守卫与重置默认无变化臂）

> 第三十四轮接入真机 E2E 后，`HotKeyManager+EventTap` 仅剩 7 段未覆盖。本轮复核
> 确认其中两段不依赖真实键击/真实硬件：① `setupCGEventTap` 的
> `accessibilityStatus == false` 守卫（属性可注入，早退零 tapCreate）；
> ② `resetToDefaultShortcut` → `applyShortcut(.default)` 的「未变化」早退
> （当前键已是默认值时只写状态文案 + CrashContext 审计，零 Carbon 注册、
> 零偏好写、零 beep）。两臂均加入 `runHotKeyOfflineRouteTests`，在逐域 CI
> 进程内真实执行。

### 断言与安全边界

| 臂 | 覆盖分支 | 安全性 |
|---|---|---|
| A3 | `setupCGEventTap` 未授权守卫早退（5 行） | 置 `accessibilityStatus=false` 后调用；不触碰 `tapCreate`，断言 `eventTap`/`runLoopSource` 均未创建，随后还原属性 |
| A4 | `resetToDefaultShortcut` 无变化早退（5 行：函数入口 + `recordHotKeyEvent` 生产分支） | 仅当 `currentHotKey == .default` 时调用；`applyShortcut` 走 no-change 早退，零注册/零偏好写/零 beep，只写 CrashContext（/tmp） |

### 第三十五轮终测水位（run `46962435568`，`5e0b2e2`）

- Sources 241 个文件、行 **91.71%（29844/32540）**、函数 **81.68%（3830/4689）**、
  0 个零覆盖文件。
- 相对第三十四轮（29812/32540，91.62%）净 **+32 行**：确定性 **+10**
  （`HotKeyManager+EventTap` 144→**149**：未授权守卫；`HotKeyManager`
  264→**269**：重置默认无变化早退），环境抖动 **+22**
  （`WindowManager+Finding` 181→**201**、`WindowManager+AXRead` 84→**86**，
  均回到第三十二轮水平）。
- 函数净 **+1**：`HotKeyManager` 41→**42**（`resetToDefaultShortcut` 首次命中）；
  抖动 +1/−1（`WindowManager+AXRead` 9→**10**、`WindowManager+Toggle+Routes`
  25→**24**）。
- 全量 run 共 **27** 条 FAIL（394 域），全部为已归因环境性断言：25 条与第三十四轮
  同集（yabai 探测/space 查询/真实终端 comm 的 bind149 与 registry 组/overlay
  查询/perf A7/hookDispatch/pipeline verifyNoAXWindow），另 2 条为
  `pipeline: blind` 粘贴落定计时抖动（第三十四轮该两条 PASS，本轮恢复为已知抖动）。
  新增两条断言逐条 PASS：`hotkeyOffline: 未授权 → setupCGEventTap 早退 false
  且不建 tap`、`hotkeyOffline: resetToDefaultShortcut 无变化早退`。
- 分母 32540 不变（本轮只改测试）。

### 归因复核（本轮顺带确认的不可测边界）

- `HookEventHandler.finishSessionBind` 生产尾（242-264）：写生产 SQLite 审计库
  （`WindowStateStore.shared.db`），测试纪律禁止触碰；注入分支已全覆盖。
- `UserNotificationPoster`（33-66）：Runner 无 bundle id，
  `UNUserNotificationCenter` 不可用，生产投递只能在真 App 内执行。
- `ClaudeHookServer+API`（24-30）：`guard let self` 为 server 释放竞态防御臂，
  确定性触发需在请求在途时释放 server，不可稳定复现。
- 至此 CLI 可驱动的确定性前沿仍为零；剩余 2696 行全部落在 C1–C7 / B-env / E2E。

## 2026-12-03 覆盖率收口第三十六轮（B373：系统驱动 doctor/diagnostics 分支）

> 第三十五轮后对剩余行做确定性复核：`Doctor.detectSignatureKind` 的
> `Authority=` 解析臂、`gatherInstallInventory` 的缺 Info.plist 跳过臂、
> `findAppBundlePaths` 的 mdfind 非零退出兜底臂此前在 CI 只见过
> adhoc/无命中路径。本轮用系统现成对象打穿，不新增注入缝、不改生产代码。

### 断言与安全边界

| 臂 | 覆盖分支 | 安全性 |
|---|---|---|
| D4 | `detectSignatureKind` 解析 `codesign -dvvv` 的 `Authority=` 行（CI 实测输出 `macOS Software Signing`） | 只读执行 `codesign` 于 `/bin/ls`；零写 |
| D5 | `gatherInstallInventory` 跳过以 VibeFocus 开头但缺 `Contents/Info.plist` 的目录 | 只在 `~/Applications` 建唯一临时空目录并即时清理；不碰真实安装 |
| — | `findAppBundlePaths` 非法查询（标识符内嵌引号）→ mdfind 非零退出 → 空数组兜底 | 只读 fork；该兜底行此前已由无命中路径覆盖，本轮补输入形态断言 |

- 确定性净增 **+3 行**：`Doctor+InstallInventory` 4→**1**（D4 一行、D5 两行）。
- 新增断言逐条 PASS：`inventory D4: 系统签名二进制 → Authority 证书名（实际 macOS Software Signing）`、
  `inventory D5: 缺 Info.plist 的 VibeFocus* 目录 → 跳过不入清单`、
  `diag: mdfind 非法查询 → 空数组兜底`。

## 2026-12-03 覆盖率收口第三十七轮（B373：编码失败臂与生产工厂闭包体）

> 本轮打穿两类此前只在生产路径执行的行：① 存储层 `JSONEncoder` 默认策略
> 拒绝非有限浮点（NaN）导致的 save 失败臂；② 六组生产环境工厂的**构造体**
> 与其中只读/仅日志闭包体。所有新增断言均在 Runner 进程内真实执行。

### 断言与安全边界

| 臂 | 覆盖分支 | 安全性 |
|---|---|---|
| NaN×2 | `SessionRestoreStore.save` / `TerminalGridStore.save` 编码失败 → 放弃落盘、表保持原样 | 临时 DB；断言后删除；不写生产库 |
| J′ | `productionAtomicBoundsEnvironment` 构造体 + `waitUntil` 首查、幻影窗 `cgWindowBounds`、`osascript "return 1"` | 只读 CG 查询；osascript 无 UI/无文件动作 |
| N | `productionEditEnvironment` 构造体 + 前台/终端判定/焦点窗/标题与窗口号读取/非终端 `captureTTY` 默认臂 | 不调 Terminal/iTerm2 AppleScript、不调 NSAlert、不 applyTitle |
| 9′ | `productionToggleDispatchEnvironment` 构造体 + `setCooldown` 内存冷却表 | windowID 0 不撞真实窗，断言后立即清除 |
| — | `DockBadgeManager.appDidBecomeActive` 观察者（进程内 post 激活通知） | 不激活 app；断言后清空徽章 |
| F | `productionLaunchPreflightEnvironment` 构造体 + 只读/仅日志闭包（会话日志、bundle、NativeSpace 可用性、实例扫描、退出原因、AX、pid、零时长 sleep） | 不装信号/AtExit、不写退出日志与崩溃上下文、不取锁、不 spawn watcher、不 terminate |

- 确定性净增 **+86 行**：`AppDelegate+LaunchPreflight` 49→**8**（−41，工厂
  构造体一次性执行）、`TitleEditorService` 76→**44**（−32）、
  `WindowManager+MoveWindow` 60→**54**（−6）、`DockBadgeManager` 14→**11**（−3）、
  `SessionRestoreStore` 2→**0**、`TerminalGridStore` 2→**0**（两个 C5 文件清零）。
- 新增断言逐条 PASS：`srsIO: NaN 几何 encode 失败 → 放弃落盘且表不变`、
  `gridStore: NaN 几何 encode 失败 → 放弃落盘且表不变`、
  `atomicBoundsSeam: 生产 waitUntil 首查即满足`、
  `atomicBoundsSeam: 生产 cgWindowBounds 幻影窗口 nil`、
  `atomicBoundsSeam: 生产 osascript 可执行（return 1 退出 0）`、
  `toggleDispatch: 生产 setCooldown 写内存冷却表`、
  `badge: 激活前计数 1`、`badge: 应用激活通知 → 观察者清零`、
  `appDelegate: 生产预检 findExistingInstance 只读不崩` 等 4 条、
  `titleEditProd: 生产 isTerminalBundle 识别 Terminal`、
  `titleEditProd: 生产 captureTTY 非终端 bundle → nil`、
  `titleEditProd: 生产设置窗 hide 不拉窗上屏`。

## 2026-12-03 覆盖率收口第三十八轮（B373：异步生产闭包与 yabaiKnows）

> 第三十七轮已覆盖大部分生产工厂构造体；本轮补三处异步/查询闭包体：
> 网格创建的零时长睡眠与可见工作区探测、终端自动拉起的生产环境实跑、
> `yabaiKnows` 只读判定。**测前修正**（`069e0fa`）：① `activeSpaceIndex`
> 在无 yabai 环境返回 nil 是合法降级，断言改为「异步链跑完」（不再要求非 nil）；
> ② 标题编辑的设置窗状态只调 `hide`，删除 `restore`——`orderFront` 会把从未
> 显示过的 SwiftUI 全树拉上屏（B268 AttributeGraph cycle 硬崩风险 + 零窗口纪律）。

### 断言与安全边界

| 臂 | 覆盖分支 | 安全性 |
|---|---|---|
| 0′ | `productionEnvironment` 的 `sleepNanos(0)` 与 `activeSpaceIndex`（`activeSpaceIndexOffMain` 异步链） | 零时长睡眠；yabai 缺席 → nil 合法降级；只读 fork |
| F | `ensureTerminalRunning(environment: nil)` 对不存在 bundle：进程表空表 + LS 解析失败 → 放行不拉起 | 只读进程表扫描；零 fork 拉起 |
| — | `WindowManager.yabaiKnows` 幻影窗 ID 判定 | 只读 yabai 查询；幻影 ID 恒 false；零窗口动作 |

- 确定性净增 **+16 行**：`TerminalGridController+Automation` 36→**31**（−5）、
  `TerminalGridController+TargetResolve` 29→**23**（−6）、
  `TerminalGridController` 16→**14**（−2）、`WindowManager+MoveWindow+AXDirect`
  37→**34**（−3）。
- 新增断言逐条 PASS：`gridCreate: 生产 sleepNanos 零时长可调用`、
  `gridCreate: 生产 activeSpaceIndex 异步探测完成（yabai 缺席 nil 合法）`、
  `terminalLaunch F: 生产环境不存在 bundle 放行且不拉起`、
  `toggleDecide: yabaiKnows 幻影窗 false`。

### 第三十六至三十八轮合并水位（run `46976272102`，`069e0fa`）

- Sources 241 个文件、行 **92.04%（29950/32540）**、函数 **82.45%（3866/4689）**、
  0 个零覆盖文件。
- 相对第三十五轮（29844/32540，91.71%；funcs 3830/4689）：净 **+106 行 / +36 函数**，
  其中确定性 **+105 行**（C1 −44、C2 −32、B-env −22、C5 −8），
  环境抖动 **+1 行**（`CGWindowEntry` 2→1）。
- 全量 run 共 **25** 条 FAIL（394 域），全部为已归因环境性断言（yabai/space 查询、
  真实终端 comm 的 bind149 与 registry 组、overlay 查询、perf A7、hookDispatch、
  pipeline verifyNoAXWindow）；第三十五轮的两条 `pipeline: blind` 计时抖动本轮 PASS。
- 分母 32540 不变（三轮只改测试，零新增可计数行）。
- 至此 CLI 可驱动的确定性前沿仍为零；剩余 **2590 行**全部落在 C1–C7 / B-env / E2E。

## 2026-12-03 覆盖率收口第三十九至四十轮（B373：默认参数、编码器防御与错误路径）

> 第三十八轮把异步生产闭包与 `yabaiKnows` 收口后，确定性前沿仍非零：本轮继续
> 逐文件审计剩余未覆盖行，补上 7 处「生产恒走其它分支、但直调即可安全执行」的
> 臂——memberwise init 默认参数 thunk、`init?(coder:)` 程序化视图防御、
> 展开行 hitTest 滚动区分流、`findAppBundlePaths` 的 spawn 失败兜底、
> `buildHookRequest` 的非法端口抛错与 `sendHookRequest` 同步失败回调、
> 录制态零修饰 keyDown 的 super 兜底、省略 `pollSleep` 的默认 usleep 闭包体；
> 另补 TerminalGrid 结果横幅/快照卡与 ScreenMinimap 3×4 预览的离屏渲染臂。
> 全部零窗口、零真实偏好写、零网络。

### 断言与安全边界

| 臂 | 覆盖分支 | 安全性 |
|---|---|---|
| A | `SettingsCard` 省略 `icon` 的默认参数 thunk（`SettingsComponents.swift:18`）+ 无徽章 body 分支 | 纯视图构建 + `ImageRenderer` 离屏出图，零窗口 |
| B | `HistoryStatusBadge/HistoryMiniButton/HistoryRowView` 的 `init?(coder:)` 返回 nil（`InputBubbleHistoryPanelViews.swift:17/52/176`） | `NSKeyedArchiver(requiringSecureCoding: false)` 作非弃用 coder 实例；三 init 体只 `nil`，不触碰 coder |
| C | 展开行 hitTest 命中滚动区 → 滚动区接管（`InputBubbleHistoryPanelViews.swift:223`） | 嵌入离屏容器 layout 后合成坐标，零窗口 |
| D | 超长 bundle 标识符 → `posix_spawn` E2BIG → `ShellRunner.run` nil → `findAppBundlePaths` 空数组兜底（`Support+Diagnostics.swift:122`） | 2 MB 参数使 spawn 失败，子进程从未启动 |
| E | 负端口 → `URL(string:)` 返回 nil → `buildHookRequest` 抛 `Invalid URL`（`SettingsView+HookTest.swift:140`）；`sendHookRequest` 在 dataTask 前同步失败回调（:101-102） | URL 构造阶段失败，零网络请求 |
| F | 录制态（`mouseDown` 置位）下零修饰 keyDown → `from(event:)` nil → `super.keyDown` 兜底（`SettingsComponents+Shortcuts.swift:63-64`） | 无窗按钮，`makeFirstResponder` 为 no-op |
| G | 省略 `pollSleep` → 默认 usleep 闭包体执行一次（`WindowManager+MoveWindow+AXDirect.swift:300`） | 首查 nil 逼出一个 25 ms 轮询节拍，第二查达标收敛；总真实睡眠一个节拍 |
| H | `runGridTask` 失败链（executing→result→只读快照刷新）、结果横幅红/错误臂、`savedLayoutsCard` 行与分隔线、`ScreenMinimapView` 3×4 预览与默认高度、`TargetResolve` 函数入口 | 注入假操作与内存快照；`ImageRenderer` 离屏渲染，零窗口、零偏好写 |

- **测前修正（`86cd310`）**：非法 URL 臂首版用「路径含空格」与「非法百分号转义」，
  CI 实测 `URL(string:)` 不返回 nil——新版 Foundation 会把空格、裸 `%`、控制字符
  全部百分号编码成合法 URL（临时探测 run `46996198935` 逐项验证）。唯一可靠
  失败路径是 authority 的非数字端口（`:-1`）；用例改为负端口驱动，探测工作流已删除。
- 确定性净增 **+56 行 / +14 函数**（相对第三十八轮 29950/32540）：
  `SettingsView+TerminalGridActions` 47→**28**（−19）、
  `ScreenMinimapView` 19→**6**（−13）、
  `SettingsView+TerminalGridSnapshots` 22→**14**（−8）、
  `InputBubbleHistoryPanelViews` 4→**0**（−4）、
  `SettingsView+HookTest` 34→**31**（−3）、
  `SettingsComponents+Shortcuts` 13→**10**（−3）、
  `SettingsView+TerminalGridSection` 65→**62**（−3）、
  `SettingsComponents` 12→**11**（−1）、
  `Support+Diagnostics` 15→**14**（−1）、
  `WindowManager+MoveWindow+AXDirect` 34→**33**（−1）、
  `TerminalGridController+TargetResolve` 函数 26→**29**（行不变，+3 入口）。
- 环境抖动 **−12 行 / +2 函数**：`WindowManager+Toggle` 33→40（+7）、
  `WindowManager+Toggle+Routes` 19→21（+2）、`WindowManager` 61→63（+2）、
  `CGWindowEntry` 1→2（+1）、`SpaceController+Yabai` 0→1（+1）、
  `RemoteSpoolDrain` 3→2（−1）；函数侧 `Toggle` 15→19（+4）、
  `Toggle+Routes` 25→23（−2）。同一份代码两次 run（`1334744` vs `b212606`）
  之间 `WindowManager+Finding` 曾整体 −20 行，属 AX 查询环境抖动。
- 新增断言逐条 PASS：`histRow: hitTest 展开滚动区→滚动区接管`、
  `histBadge/histMini/histRow: coder 初始化返回 nil`、
  `shortcut C4: 录制态零修饰 keyDown 走 super 兜底不崩`、
  `axdirect: 省略 pollSleep 默认参数 → converged`、
  `hookTest: 非法端口 → buildHookRequest 抛 Invalid URL`、
  `hookTest: 非法 URL → sendHookRequest 同步失败回调`、
  `diagnostics: findAppBundlePaths 结果去重有序（空索引也合法）` 等。

### 第三十九至四十轮合并水位（run `46996322675`，`86cd310`）

- Sources 241 个文件、行 **92.18%（29994/32540）**、函数 **82.79%（3882/4689）**、
  0 个零覆盖文件。
- 相对第三十八轮（29950/32540，92.04%；funcs 3866/4689）：净 **+44 行 / +16 函数**
  = 确定性 +56 行 / +14 函数 + 环境抖动 −12 行 / +2 函数。
- 全量 run 共 **27** 条 FAIL（12 域），全部为已归因环境性断言（yabai/space 查询、
  真实终端 comm 的 bind149 与 registry 组、overlay 查询、perf A7、hookDispatch、
  pipeline blind/verifyNoAXWindow 计时抖动）；本轮新增断言零 FAIL。
- 分母 32540 不变（本轮只改测试与临时工作流，零新增可计数行）。
- 剩余 **2546 行**全部落在 C1–C7 / B-env / E2E；本轮抽查的
  `ScreenIndexPreferences`（三源偏好读写）、`HookEventHandler+SessionStart`
  （真实 bind/审计）、`AppDelegate+Instance`（NSAlert/NSRunningApplication）、
  `HotKeyManager+Monitors`（CGEventTap）、`WindowManager+Layout`（生产写帧）、
  `SettingsView+InputBubbleSection`（控件闭包写偏好）均无 CLI 可安全驱动的新臂。

### 第四十一轮水位（本机 CLI 口径基线首轮，2026-12-04，`e901a92`）

- Sources 241 个文件、行 **90.89%（29614/32583）**、函数 **82.27%（3852/4682）**、
  0 个零覆盖文件；Runner 5770/5770 全绿（真机门禁自本轮起恢复零红——B374 根治
  overlaySpaceQuery 四条假绿断言）。
- **口径切换注记**：第三十四至四十轮水位为 CI 托管 runner 口径（无 yabai +
  `VIBEFOCUS_HOTKEY_E2E=1` 真实 CGEventTap 全家执行，第 34 轮起）；本轮为
  长跑会话本机口径首轮（有 yabai/AX/三屏，env-gated E2E 全部关闭——
  无人值守红线禁合成键击与建窗）。两口径不可互相 ratchet：本机 −1.29pp 相对
  第 40 轮主要是口径差（`HotKeyManager+EventTap` 112 行未覆盖为最大单项，
  CI 口径下由 HotKey E2E 通道覆盖；本机 yabai 存在使 CI 的降级分支轮空）。
  **ratchet 基线自此为本机口径 90.89%**，后续轮次同口径内棘轮；同口径 CI
  对照 run 已 dispatch `coverage-verify.yml`，出数后补记。
- B374 确定性增量：分母 +43 行（overlay 注入缝 else 臂 / AccessibilityPromptGate
  / insertCount 计数段 / displayMatchEpoch 代际校验 / 快照写盘 .atomic 注记），
  对应新断言（promptGate 并发轰炸 ×2 + overlay 四红转真绿）全部 PASS。
- 本机口径 Top 未覆盖文件与归因台账逐文件清单一致（AppDelegate/C1、
  CrashSignalHandler/C1+C5、LANSettingsView/C6 等），B374 未新增未归因行。
- **CI 同口径对照（run `47181661269`，main `7cecd3c`）**：行 **92.22%
  （30047/32583）**、函数 **82.66%（3880/4694）**——相对第 40 轮 CI 口径
  92.18%（29994/32540）**+0.04pp，同口径 ratchet 通过**（B374 确定性增量
  +53 行：overlay 注入缝 else 臂 / promptGate / insertCount / epoch 家族在
  CI 环境下同样被执行）。两口径分账：CI 92.22% vs 本机 90.89%，差 1.33pp
  = EventTap E2E 家族 + yabai 降级分支的环境差，与口径切换注记一致。

### 第 41.5 轮本机口径逐文件归因复核（B378，2026-12-04）

> 第 41 轮确立本机口径基线（90.89%）后，对两口径差（CI 92.22% − 本机 90.89% =
> 1.33pp ≈ 433 行）做同脚本同 lcov 逐行对账（CI artifact `coverage.lcov` vs 本机
> 管线产物，`InputBubbleHistoryPanel.swift` 实证：DA 行数两侧一致=同源码，miss
> 20 vs 337）。口径差三分账，全部为既有裁决行为、非可测前沿缺口：

1. **用户在场门控域（最大单项 ≈317 行）**：`RunnerBubbleLifecyclePanel/Arm/
   CoverageFinale/CoverageTail/HistoryPanelController` 五域带「2 分钟内有真实
   输入事件即诚实跳过」门（CGEventSource.secondsSinceLastEventType，B206 家法：
   用户在场零弹窗）。无人值守长跑会话持续产生输入事件 → 本机恒跳过；CI 托管
   runner 无真实用户 → 门放行 → **真实建窗链执行**（CI log「history panel
   opened」×11，InputBubbleHistoryPanel 的 open()/buildHeader/refresh 等被
   CI 覆盖、本机轮空）。红线（禁建窗 E2E）与该门控天然互斥，本机口径下这批
   行恒轮空，归 B-env 同族记「用户在场门控域」。
2. **HotKey E2E 家族（≈200 行）**：`VIBEFOCUS_HOTKEY_E2E` 在 CI 真实执行
   （第 34 轮接入），无人值守红线禁合成键击 → 本机恒关。EventTap/Monitors/
   CarbonHotKey 的 CI 侧覆盖在本机口径下不可复现。
3. **yabai 降级分支**：本机有 yabai → 真实分支被执行、CI 的「yabai 不可用」
   降级臂轮空（SpaceController+Yabai 等 IO 时序耦合文件的跨环境波动，B239
   已知 ±数 pp 量级）。

其余本机 Top 未覆盖文件（AppDelegate/C1、SettingsWindowController/C1+C6、
LANSettingsView/C6、SARecoveryAdmin/C3、SessionStart/C5+C7 等）与第 33 轮
归因清单逐项一致，无新增未归因行。本机口径的 ratchet 从第 42 轮起在同口径
内执行。

## 2026-12-25 覆盖率收口第四十二轮（CI 口径对齐 + 新功能未覆盖行补测）

> 背景：main 自上次覆盖率基线（run `47181661269`，2026-12-04，`7cecd3c`）后又合入
> B383 列表续接、B384 主题、B385 版式样式与网站/README 等 68 个提交。
> 本轮（T1/T2/T3）用 `gh workflow run coverage-verify.yml --ref main` 重新采集
> （run `51839382182`，artifact 17869209287，2026-12-25），并按未覆盖行清单补测
> 新功能的安全可测臂。

### 最新 CI 水位（run `51839382182`，main@`5734aa4`）

- Sources 246 个文件，行 **31391/34277 = 91.58%**，函数 **4135/4993 = 82.82%**，
  0 个零覆盖文件；未覆盖 **2886 行 / 122 文件**。
- 相对第 41 轮 CI 口径（92.22%，`7cecd3c`）：分母 +1694 行（B383~B385 新代码）、
  分子 +1344 行，覆盖率 −0.64pp——**分母涨得比分子快**是新增功能代码（主题/样式
  /AgentCLI/设置页）多为 AppKit 渲染树或需真机交互的臂所致。
- Top 未覆盖文件（`scripts/missed_lines.py coverage.lcov --root .`）：
  SettingsView+InputBubbleSection 138（C6 设置页渲染树 + 新样式预览行）、
  AppDelegate.swift 133（C1 生命周期胶水）、CrashSignalHandler 104（C5 物理不可达）、
  SettingsView+ClaudeHookSection 81（C6）、LANSettingsView 73（C6）、
  SARecoveryAdmin 68（C3 提权）、AppDelegate+Menu 67（C1+C3）、
  SettingsView+AgentAccessSection 67（C6）、AgentCLI 67（本地直读 `bubble theme/style list`
  输出路径 + 经 App 转发类）、SettingsView+TerminalGridSection 62（C6）、
  WindowManager+MoveWindow 62 / WindowManager 62 / WindowManager+Layout 49（B 态 E2E 通道）、
  HotKeyManager 58（B-env HotKey E2E）、HookEventHandler+SessionStart 52（C7 生产禁写）、
  ScreenIndexPreferences 49（C7 装机态三源偏好）、InputBubbleTheme 48 / InputBubbleController+Panel 46
  / InputBubbleHistoryPanel 34（本轮新功能或门控渲染臂）。

### 本轮可测面清账（T3，纯测试新增，零生产语义变更）

| 文件（原 missed） | 本轮补测臂 | 备注 |
|---|---|---|
| `InputBubbleTheme.swift`（48） | `ThemeColorPair.both`、`BubbleButtonStyle.label` 四态、`BubbleThemeDocument`/`ThemeColorDocument` encode→decode 往返（亮暗同值单值编码）、dark 槽非法回落+告警 | 纯值模型/编解码 |
| `InputBubbleThemeCatalog.swift`（9） | `forcedDarkAppearance` 镜像偏好三态、缺 parent 默认 cream、顶层标量/解码失败对象告警 | parseUserThemes 分支 |
| `InputBubbleStyleCatalog.swift`（11） | 顶层标量/解码失败对象告警、坏条目跳过、环内告警、`reloadUserStyles(home:)` 文件 IO 读+写缓存、示例模板落盘 | IO 壳 + 解析分支 |
| `MarkdownLiveRenderPlan.swift`（22） | `@MainActor` 现查 `baseFont`/`codeFont`/`baseAttributes`、`boldFont`/`italicFont` 命名字体 derive 分支与幂等 | 访问器与字体变体 |
| `InputBubbleViews.swift`（17） | `shouldChangeText=false` 消费臂、`refreshTheme` 入口、`BubbleSubmitButton` 四种 `buttonStyle` 离屏绘制 | 视图边界（离屏） |
| `AgentSettingsCatalog.swift`（2） | `bubble.appearance` 非法值拒绝 | validator → apply 拒绝臂 |

> 其余未覆盖行维持既有归因：C1 生命周期（AppDelegate）、C2 模态告警、
> C3 提权、C4 发声、C5 物理不可达、C6 渲染树绑定、C7 生产禁写/B-env 真机域，
> 与台账第 41.5 轮逐文件归因一致，无新增未归因项。本轮新增断言均落在
> `Tests/Runner/RunnerBubbleThemeTests.swift`、`RunnerBubbleStyleTests.swift`、
> `RunnerBubbleCoverageSweepTests.swift`、`RunnerInputBubbleMarkdownTests.swift`、
> `RunnerAgentSettingsWriteTests.swift`。

### 测量说明

- `scripts/missed_lines.py` 已新增（T1）：`python3 scripts/missed_lines.py coverage.lcov --root . --lines`
  按文件输出未覆盖行号（与 `coverage_report.py` 同口径归一化，含 5 项单测）。
- CI 口径新一轮水位留待下一次全量 coverage-verify 复核后再刷新本表；
  本轮测试新增只应让上述文件的 missed 下降，不应影响分母。


## 2026-12-27 覆盖率收口第四十三轮（Linux 纯逻辑通道扩展 + 未覆盖行审计 6 处真缺陷修复）

> 背景：T1 把 `Tests/Linux/pure_logic_files.txt` 从 40 扩到 62（PlatformShims + CoreGraphics/Darwin
> 模块垫片，见 `scripts/linux_pure_logic_tests.sh`），并新增 `scripts/linux_pure_logic_coverage.sh`
> 产出 Linux 口径 LCOV（`coverage_report.py`/`missed_lines.py` 同口径可读）。基于 Linux 未覆盖行
> 清单逐文件审计纯逻辑源文件，复现并修复 6 处真缺陷。

### 本轮修复的真缺陷（均带 Linux 复现输入 + Linux/Runner 回归断言）

| # | 文件 | 缺陷（复现） | 修复 |
|---|---|---|---|
| 1 | `Sources/Hook/LANHookPreferences.swift` | `parseLegacyBindings` 对负 `Int` / `Int.max` 直接 `UInt32(id)` → `Fatal error` SIGILL（legacy UserDefaults 被垃圾值写坏即整进程崩） | 校验 `id >= 0 && id <= Int(UInt32.max)`，越界按垃圾值跳过 |
| 2 | `Sources/Hook/HookInstaller.swift` | `installHooks` 遇损坏 `settings.json`（非法 JSON/非字典顶层）`try?` 吞错回退空字典并原子覆盖写回 → 静默清空用户 `permissions`/hooks 全配置 | 存在但不合法且非空白 → 明示失败「不覆盖损坏文件」；空文件仍按全新安装 |
| 3 | `Sources/Api/MCPRegistration.swift` | `CodexMCPConfig.removeBlock` 在 CRLF `config.toml` 上 `components(separatedBy: "\n")` 不切行（Character 视图把 `\r\n` 合成单字符）→ 标记块永久残留、`append` 重复堆块 | 按 LF Unicode 标量切行 + `trimmingCharacters(in: .whitespacesAndNewlines)` 比标记，保留行原字节 |
| 4 | `Sources/Support/FrameConvergence.swift` | `convergeFramePolling` 与 `waitForRelayout` 遇 `intervalMs = 0`：`nap = 0` → `waitedMs` 永不推进死循环（同族 `ConditionPolling` 2026-12-25 已修但此处漏修） | `effectiveInterval = max(intervalMs, 1)` |
| 5 | `Sources/Bubble/InputBubbleDraftStore.swift` + `Sources/Support/PerfMonitorLogic.swift` | `prune(capacity: -1)` 的 `prefix(负)`、`appendStallHistory(capacity: -1)` 的 `removeFirst(负)` 触发 Swift Fatal error SIGILL | `effectiveCapacity = max(0, capacity)` 钳制 |
| 6 | `Sources/Hook/CodexHookInstaller.swift` | `installHookToCodexSettings` 遇损坏 `hooks.json`（非法 JSON）把 `existingData` 当 nil 继续并原子写回 → 静默抹掉用户 `description` 等其它字段 | 存在但不合法且非空白 → 明示失败「不覆盖损坏文件」（与 Claude 侧对称）；纯变换 `installedDocument` 语义不动 |

回归断言：`Tests/Linux/PureLogicTests.swift` 新增 `t2RegressionTests` 10 checks（Linux 共 83/83 全过）；
`Tests/Runner/` 在 RunnerHookPrefsSweep / RunnerMCPRegistration / RunnerInputBubble /
RunnerPerfMonitor / RunnerPureSweepA / RunnerRestoreOrchestration / RunnerHookWalk 七文件各补对应断言
（第 6 项 Codex 损坏 hooks 回归在 RunnerHookWalkTests 的 hookHome E4，与既有 E3 写入失败臂同块）。

### Linux 通道水位（本轮 T1+T2 后）

- `bash scripts/linux_pure_logic_coverage.sh`（Linux 口径，仅 62 个纯逻辑源文件 + 平台垫片）：
  59 个文件被命中、行 **740 / 4562 = 16.22%**（T1 前 516 / 4532 = 11.39%）；函数 120 / 798。
  这是纯逻辑子集口径，与 macOS Runner 全量口径不可互相 ratchet，仅作 Linux 快速反馈层定位洼地。
- 0% 覆盖的 42 个文件在 Linux 通道三档定位：纯函数可直测（下一轮 T3 补测）、IO 壳/真机通道
  （macOS Runner 已覆盖 100% 的 36 个文件见下方 CI 口径）、真实 E2E 依赖（依 C1–C7 豁免）。


### T3 Linux 纯逻辑子集口径水位（2026-12-27 最终）

- `bash scripts/linux_pure_logic_coverage.sh`（Linux 口径，清单 62 源文件里 59 个被命中）：
  行 **4532 / 4570 = 99.17%**，函数覆盖同步提升；未覆盖 **38 行 / 9 文件**（全部为防御性
  不可达或 Linux 平台差异臂，逐行归因见下表）。T1 前基线 516 / 4532 = 11.39% → T3 后 99.17%。
- `Tests/Linux/PureLogicTests.swift` 断言 73 → **442 checks**（批次 t2/t3A~t3O，全过）。
- 口径边界：Linux 通道只编 62 个纯逻辑源文件 + 平台垫片，**不是**全仓覆盖率，与 macOS
  Runner 口径不可互相 ratchet。

#### 剩余 38 行逐行归因（物理不可达 / Linux 平台差）

| 文件 | 行 | 归因 |
|---|---|---|
| `Sources/Hook/SessionActivityTracker.swift` | 75-80（init 冷启动回灌 6 行） | `isPersistable` 要求 `Bundle.main.bundleIdentifier != nil`；Linux 裸二进制恒 nil，冷启动回灌分支物理不达步（macOS app 装包路径，Runner 口径已覆盖） |
| 同上 | 123-127（`persistAsync` 5 行） | 同一 `isPersistable` 门；Linux 恒不持久化（生产 app 路径） |
| `Sources/Space/YabaiClient.swift` | 69-70 / 82-83（缓存写入+返回 4 行） | 需要真实 yabai 位于候选路径（`/opt/homebrew/bin/yabai` 等）或 shell `which` 命中**已存在可执行文件**——Linux 测试机无 yabai；测试用 VIBEFOCUS_YABAI_PATH 注入走不缓存分支（设计如此，避免污染） |
| 同上 | 125-126 / 153-154（findVia 内部 `return nil` 4 行） | `which yabai` 返回空/非存在路径时的防御返回；现有 PATH/SHELL 注入组合已覆盖 `which` 命令失败守卫（110/119 行），这两行需命令 exit 0 但 stdout 为空/不存在路径的极端输出——手工造 Process 输出不可控，归防御不可达 |
| `Sources/Hook/HookInstaller.swift` | 50-51（writeConfigFile 序列化失败） | `config` 字面量字典恒可序列化，防御不可达 |
| 同上 | 88（`content.data(using:.utf8)` nil） | Swift String 转 UTF-8 恒成功，不可达 |
| 同上 | 261 / 330（install/uninstall `JSONSerialization.data` 失败） | 输入来自已解析 JSON 的 `[String: Any]`，恒可再序列化，不可达 |
| `Sources/Hook/HookScriptGenerator.swift` | 338-339 / 352 / 367（三处 JSON 序列化失败兜底 return） | 同上，恒可序列化，防御不可达 |
| `Sources/Support/CrashContextRecorder+IO.swift` | 116-117（encode state 失败） | `SessionState` 纯 Codable 无失败面，不可达 |
| 同上 | 202（`lines.data(using:.utf8)` nil） | String→UTF-8 恒成功，不可达 |
| `Sources/Hook/CodexHookInstaller.swift` | 185 / 223（安装/卸载序列化失败 return） | 同 HookInstaller，恒可序列化 |
| `Sources/Api/MCPRegistration.swift` | 200（`guard let binary else "无法定位桥路径"`） | `binary` 在两个分支（注入 command / 生产 mcpBinaryPath 非 nil）均非 nil，该 else 物理不可达 |
| 同上 | 225（unregister `~/.claude.json 不是合法 JSON`） | `ClaudeMCPConfig.remove` 仅在 `JSONSerialization.data` 整体失败时返回 nil——模块解析 root 非 nil 后该写恒成功，不可达 |
| `Sources/Support/AXSelfHeal.swift` | 51-52（spawnRelaunchWatcher catch return false） | Process 启动固定 `/bin/bash` 恒存在；Linux 上仅当 fork 失败（资源耗尽）才 throw——环境性不可达 |
| `Sources/Support/FrameWriteExecutor.swift` | 211（`writeFailed(attempt)` 分支） | 本执行器 `write` 闭包恒 `return true`（yabai 不返回硬失败，见文件头）；`writeFailed` 仅穷举 switch 防御臂，物理不可达 |


## 2026-12-27 Linux 纯逻辑通道第二轮扩容（第四十四轮 T1）

> 目标：继续以"覆盖率叠到 100%"为手段找 BUG。本轮先把 Linux 可编译纯逻辑面从 62 文件扩到 80 文件
> （+18），再把新纳入文件补测到 100%，在补测过程中逐行审计发现缺陷。

### 本轮扩容（T1）

- `Tests/Linux/pure_logic_files.txt`：62 → **80 个源文件**（+18）：
  - SessionRestore 命令/分类/探针：`PaneClassifier` / `RemoteSessionProbe` / `SessionCommandBuilder`（原可直编，未入清单）
  - Support 运行时真身：`ShellRunner`（原 PlatformShims 是返回 nil 的桩 → 改编真身）/ `PerfMonitor` / `TerminalRegistry`
  - Hook/Title/Toggle 纯决策扩展：`ClaudeHookServer+Pure`、`HookEventHandler+SessionStart+Decision`、
    `HookEventHandler+WindowMove+Decision`、`HookEventHandler+PromptSubmit+Decision`、
    `TitleEditorService+ScriptDecision`、`ToggleEngine+Restore+Decision`
  - 布局/网格纯几何：`LayoutPreferences`、`SessionRestorePlanner`、`DisplayWorkArea`、
    `GridTargetCatalog`、`ScreenLayoutMapper`、`ToggleRecordStore`（协议声明）
- 新增 `Tests/Linux/HostStubs.swift`：HookEventHandler / ClaudeHookServer / TitleEditorService / ToggleEngine
  宿主类最小声明（扩展体只含纯函数/值类型，无需宿主行为）+ `Thread.main`（Linux corelibs 缺）+
  `BacktraceSampler` 空实现 + `NSRunningApplication` 失败桩。
- 新增 `Tests/Linux/shims/AppKitShim.swift`：re-export Foundation 的 AppKit 模块垫片（TerminalRegistry
  的 `import AppKit` 过编；类型桩在 HostStubs）。
- `Tests/Linux/PlatformShims.swift`：删除 ShellRunner 桩（改用真身）。
- `scripts/linux_pure_logic_tests.sh` / `linux_pure_logic_coverage.sh`：垫片循环 CoreGraphics/Darwin →
  CoreGraphics/Darwin/AppKit；编译输入加 `HostStubs.swift`；Python 守卫测试同步。

### 口径水位（T1 后）

- 80 文件口径：行 **4617 / 5977 = 77.25%**（原因=新纳入 18 文件 0% 起步；老 62 文件口径保持
  4532/4570 = 99.17%，剩余 38 行归因见 T3 节）。
- 新纳入 18 文件的补测（T3）目标：逐文件补到 100% 或归因。

### 未纳入清单的分类（178 个 Sources 文件，不静默遗漏）

- 约 140 个文件 `import` Apple 框架（AppKit / SwiftUI / Cocoa / Carbon / ApplicationServices /
  AVFoundation / QuartzCore / UserNotifications / GCDWebServer / SQLite3 / Csqlite3 等）——Linux
  无系统框架，除非为每个类型补桩否则不可编译，属"AppKit/Carbon 渲染树与系统交互"平台差。
- 其他 ~38 个仅 import Foundation/CoreGraphics 但 `swiftc -typecheck` 报宿主类型缺失
  （如 AgentApiCore 依赖 LayoutAction/CGWindowEntry、InputBubblePreferences 依赖 ThemeAppearanceOverride/
  HotKeyConfiguration、LayoutFrameCalculator 依赖 LayoutAction 等）——需补对应宿主类或先纳入其依赖文件，
  列为下一轮可继续扩容的候选。


## 2026-12-27 macOS CI 未覆盖行审计（第四十四轮 T2，7 处真缺陷修复）

> 基于 CI 全量 coverage.lcov（run `51839382182`，31391/34277=91.58%）逐文件审计未覆盖行与
> 相邻逻辑，发现并修复 7 处真缺陷（均带 Linux 复现输入 + Linux/Runner 回归断言）。

| # | 文件 | 缺陷（复现） | 修复 |
|---|---|---|---|
| 1 | `Sources/Settings/LANSettingsView.swift` + `Sources/Hook/LANHookPreferences.swift` | 设置页「远程机器映射 · 添加」用 `updated[label] = nil` 写「已添加未选窗」占位——Swift 字典下标赋 nil 是**删键**，新 label 永远加不进（复现：`remote["new"]=nil` 后 `keys=[]`，列表不长行） | 新增纯函数 `LANHookPreferences.addingPlaceholder(label:to:)` 用 `updateValue(nil)` 落 Optional.none 槽位（已存在去重）；View 改调该函数并补持久化口径注释（nil 占位不落盘为既有 Runner 锁定的 active 映射语义） |
| 2 | `Sources/Hook/ClaudeHookServer+Pure.swift` | `isLoopbackAddress` 整串匹配：GCDWebServer `remoteAddressString` 实际输出 `host:port`（固定版本源码 `GCDWebServerFunctions.m:249`），`::1:55123` / `[::1]:55123` 被误判 remote → 命令面 `/api/v1` loopback 门误 403、hook 来源分类误 remote | 新增 `stripPort(_:)` 剥端口（兼容 `a.b.c.d:port` / `::1:port` / `[::1]:port` / `::ffff:127.x:port` / 裸地址，仅当剥离后仍是 loopback 形态才剥，防误切 IPv6 段） |
| 3 | `Sources/TitleEditor/TitleEditorService+Channels.swift` | `applyViaAppleScript` 定向分支先判 `isMatchedVerdict` 再查 `errorNumber`：-1743（Automation 权限被拒）时 `stringValue=nil` 恒落 `tty_session_not_found` 早退，`showAutomationPermissionAlert` 永不可达（用户无任何授权引导） | 错误检查移到哨兵判定之前；新增 `TitleEditorService.automationAlertObserver` 测试注入缝（非 nil 时记录 bundleID 不弹 NSAlert）供 Runner 零模态断言 |
| 4 | `Sources/Bubble/InputBubbleHistoryStore.swift` | `prune(capacity: -1)` 时 `prefix(负)` 触发 Swift Fatal error（SIGILL，复现退出 132）——同族 `InputBubbleDraftStore.prune` 2026-12-27 已修但漏了此文件 | `effectiveCapacity = max(0, capacity)` 钳制；该文件一并纳入 Linux 纯逻辑清单（HostStubs 补 `InputBubblePreferences` 最小桩） |
| 5 | `Sources/App/TranscriptTail.swift` | `readTail(perMessageCap: -1)` / `maxMessages: -2` 时 `prefix(负)`/`suffix(负)` SIGILL（复现退出 132） | 两者按 `max(0, …)` 钳制；`perMessageCap<=0` 直接返回空表 |
| 6 | `Sources/SessionRestore/RemoteSessionProbe.swift` | `parseCWDField` 守卫 `raw.count > 9` 差一：最短合法形态 `"cwd":"/"` 长度恰 9，单字符路径（如根目录 `/`）被误杀为 nil | 改为 `raw.count > 8`（前缀 7 + 至少 1 值字符 + 收尾引号 1） |
| 7 | `Sources/App/VoiceAnnouncementManager+LLMSummary.swift` + `Sources/App/VoiceAnnouncementManager.swift` + `Sources/App/VoiceAnnouncementPreferences.swift` | `speakFallback(maxChars: -1)` 时 `prefix(负)` SIGILL（退出 132）；`updateLLMMaxChars` 不钳制，Agent/设置调用可写入负值 | `speakFallback` 按 `max(0, maxChars)` 钳制；新增 `VoiceAnnouncementPreferences.clampedLLMMaxChars`（10...100，与 Stepper/Agent 目录同源），`updateLLMMaxChars` 改调它 |

回归断言：`Tests/Linux/PureLogicTests.swift` 新增 `t2bAuditRegressions` 7 checks（Linux 49
→ 449 全过）；Runner 在 RunnerPureSweepA / RunnerAppleScriptDirected / RunnerHookPrefsSweep /
RunnerInputBubble / RunnerSoundVoiceHook / RunnerSessionRestore / RunnerSettingsPrefUpdate
七文件各补对应断言（`swiftc -parse` 通过、`check_runner_registration` 全绿）。

### 本轮 CI 未覆盖行审计结论（非缺陷项归类）

- `ScreenIndexPreferences` load/save 生产三源（107-138、164-175、266-278）：`isProductionAppProcess`
  门要求进程带 canonical bundle id，Runner/裸二进制恒走 /tmp 沙箱（既有 C7 装机态豁免）。
- `UserNotificationPoster`（33-66）：UNUserNotificationCenter 系统通知授权弹窗（C3 系统交互）。
- `Support+Diagnostics`（65-98、138-149）：codesign/security 外部命令失败输出壳（真机诊断）。
- `NativeSpaceBridge.dismissMissionControl`（25-38）：CGEvent 注入真实 Escape 键（真机 E2E）。
- `ClaudeHookServer+API`（259-380）：WindowManager/SpaceController/Grid/Notify 真机能力层编排
  （真机域 C1/C2），纯函数层 `AgentApiCore` 已 100% 覆盖。
- `HookEventHandler+SessionStart`（150-283）：存储/C 类真机绑定写与 AX 标题注入（Runner 注入缝已锁决策层）。


### T3 Linux 新纳入文件覆盖率补满（第四十四轮 T3）

- `Tests/Linux/PureLogicTests.swift` 新增 t3NewFilesBatchA~H 八批共 110 checks（t2b 后 449 → **559 checks 全过**）。
- Linux 口径：清单 **81 源文件**（+InputBubbleHistoryStore）行覆盖 **6133/6174 = 99.34%**
  （T1 后 76.04% → T3 后 99.34%）；T1 新增的 18 文件除下列物理不可达/平台差以外行覆盖 100%：
  PaneClassifier / RemoteSessionProbe / SessionCommandBuilder / ShellRunner / TerminalRegistry /
  ClaudeHookServer+Pure / HookEventHandler 三决策 / TitleEditorService+ScriptDecision /
  ToggleEngine+Restore+Decision / LayoutPreferences / SessionRestorePlanner / DisplayWorkArea /
  GridTargetCatalog / ScreenLayoutMapper / InputBubbleHistoryStore / PerfMonitor（主逻辑）已全部命中。
- HostStubs 增：`BacktraceSampler.nextSample`（注释可空样本分支）、`NSRunningApplication.mockByPID`
  （pid 注入假 App 身份）——用于覆盖 PerfMonitor 采样分支与 TerminalRegistry 命中分支。

#### 剩余 41 行逐项归因（物理不可达 / Linux 平台差 / 既有归因）

| 文件 | 行 | 归因 |
|---|---|---|
| `Sources/Api/MCPRegistration.swift` | 200 / 225 | 防御不可达（既有归因：binary 两分支恒非 nil；模块 root 非 nil 后 JSONSerialization.data 恒成功） |
| `Sources/Hook/CodexHookInstaller.swift` | 185 / 223 | 同上，JSONSerialization.data 对字典恒成功 |
| `Sources/Hook/HookInstaller.swift` | 50-51 / 88 / 261 / 330 | 同上（字面量字典恒可序列化 / String→UTF-8 恒成功） |
| `Sources/Hook/HookScriptGenerator.swift` | 338-339 / 352 / 367 | 同上 |
| `Sources/Hook/SessionActivityTracker.swift` | 75-80 / 123-127 | `isPersistable` 要求 Bundle.main.bundleIdentifier != nil；Linux 裸二进制恒 nil（macOS app 路径，Runner 已覆盖） |
| `Sources/Space/YabaiClient.swift` | 69-70 / 82-83 / 125-126 / 153-154 | 需真实 yabai 位于候选路径（Linux 无）；remaining 4 行为 `which` 输出为空的防御 return，已有归因 |
| `Sources/Support/AXSelfHeal.swift` | 51-52 | spawnRelaunchWatcher catch：`/bin/bash` 恒存在，仅 fork 失败可达（环境性不可达） |
| `Sources/Support/CrashContextRecorder+IO.swift` | 116-117 / 202 | 纯 Codable encode 失败 / String→UTF-8 nil，物理不可达 |
| `Sources/Support/FrameWriteExecutor.swift` | 211 | write 闭包恒 true，writeFailed 仅穷举 switch 防御臂（不可达） |
| `Sources/Support/PerfMonitor.swift` | 223-225 | 周期快照 300s 的 DispatchWorkItem 触发臂（测试进程内不等待 5 分钟；语义由 writeSnapshot 直接调用臂覆盖） |

- 注：PerfMonitor 222-225 行为 `scheduleSnapshot` 的 DispatchWorkItem 闭包（`self?.writeSnapshot`/`scheduleSnapshot`），
  300s 周期在 Linux 单测进程内无法自然触发；`writeSnapshot` 本体已由 ≥1s 停顿路径（checkForStall → writeSnapshot）覆盖，
  该 3 行按「长周期定时器不可加速」归因。


### T4 Runner 侧补测（第四十四轮 T4）

- 新增 `Tests/Runner/RunnerCoverageRound44Tests.swift`（域 `runCoverageRound44Tests`，已登记于
  `Tests/Runner/main.swift`）：针对 CI 全量覆盖率中 Linux 通道不可编译的 AppKit 主线程纯逻辑补断言：
  - `InputBubbleThemeCatalog.parseUserThemes` / `InputBubbleStyleCatalog.parseUserStyles`：三条成环链
    触发「解析中断」告警（pending 剩余分支）；`ThemeFontSpec` 默认全 nil 往返；
  - `InputBubbleTheme`：`ThemeFontSpec.system(weight:)` / `systemWeight` 五档边界 / `ThemeHexColor.parse`
    与 `withAlpha` / `ThemeColorPair.both` / `BubbleButtonStyle.label` 四态 / `ThemeFontRole` 六角色 /
    `ThemeAppearanceOverride` 三态与 `forcedDark()` / `BubbleThemeDocument` 编解码往返 /
    `ThemeColorDocument` 亮暗同值单字符串编码 / `InputBubbleThemeResolver.merge` 越界钳制与告警全族；
  - `MarkdownLiveRenderPlan`：`ThemeContext.scale`（默认 1.0 / 26 字号 2.0）、`headingFont` 各级与未知级别、
    `codeFont(theme:)`、`boldFont`/`italicFont` 已带 trait 幂等与系统 UI 字体分支；
  - `AgentCLI`：`windowsListRows` 默认口径过滤（layer=0/在屏/≥80px）与 `--all`、`sessions list` 本地
    直读（合法/损坏 JSON 均返回 0）。
- 覆盖水位：CI run `52129922495`（main@`c51172c` 前后）基线 31569/34360 = 91.88%；本地 Runner
  新域需 macOS CI 验证，本会话用 `swiftc -parse` + `check_runner_registration` 守护语法与登记。


## 2026-12-28 第四十五轮审查：剩余未覆盖行审计（T1/T2）

> 基于 CI 全量 coverage.lcov run `52129922495`（main@`c51172c` 邻域，31391/34277 91.58% → 31569/34360 91.88%，
> 未覆盖 2791 行 / 123 文件）逐文件审计未覆盖分支。本轮发现并修复 5 处真缺陷（均附最小复现 + 回归断言）。

| # | 文件 | 缺陷（复现输入 → 结果） | 修复 |
|---|---|---|---|
| 1 | `Sources/Hook/SessionPanelLogic.swift` | `geoMap` 对 `YabaiWindowInfo.id`（Int）直接 `UInt32(id)`：id=4294967296 通过 `id>0` 守卫 → `Swift/Integers.swift:3052 Fatal error: Not enough bits to represent the passed value` SIGILL exit 132（yabai 输出 id 越界即可通过 --diagnose/会话面板崩溃） | `UInt32(exactly: id)`，越界按非法 id 与 id<=0 同口径跳过（回归：Linux t3D + Runner HookWalk geoMap） |
| 2 | `Sources/Space/SpaceController+Switch.swift` | `refocusWindowOnSpace` 候选 `candidate.id.map { UInt32($0) }`、`focusedWindowID` `return UInt32(id)`、`selectRefocusCandidates` `w.id.map { UInt32($0) } != excluded` 三处无范围守卫：越界/负 id 同样 SIGILL（复现：id=4294967296 → 非法指令 exit 132） | 三处改 `UInt32(exactly:)`（失败跳过 / nil / 不等排除） |
| 3 | `Sources/Overlay/ScreenOverlayManager+SpaceQuery.swift` | `queryDisplayIndexAsync` 的 `UInt32($0["id"] as? Int ?? 0)`：yabai display id 负值（-5）经 Int 分支强转 `Fatal error: Negative value is not representable` SIGILL；超界同样崩 | 分别 `as? UInt32` / `as? Int` 后 `UInt32(exactly:)`，nil 视为不匹配（回归：Runner round45） |
| 4 | `Sources/Window/WindowStateStore+Parsing.swift` | SQLite `windows.window_id`/toggle 行 `UInt32(sqlite3_column_int64(stmt,0))`：外部/旧版本脏行负值或 ≥2^32 直接 SIGILL（数据库损坏场景整进程崩） | `guard let ... = UInt32(exactly:) else { return nil }`，损坏行按 nil 拒绝（回归：Runner round45 临时库注入 -1/4294967296 行） |
| 5 | `Sources/Api/AgentApiCore.swift` + `Sources/Hook/ClaudeHookServer+API.swift` | ① `decodeWindowID` 的 NSNumber 分支（JSON 小数实走该路）直接 `n.intValue` 取整：`{"windowId":5.5}` → 5 被误收，与 .int 分支的整性检查口径不对称；② `handleGridCreate` 对 `decodeGridCreate` 返回 nil（rows:0 / cols:9 / 非整数）用 `?? (nil,nil)` 静默回退当前网格偏好并真建窗；③ `handleSnapshotCapture/Restore` 显式非法 `name`/`id`（空串/非字符串）被当「缺省」走默认名/恢复最近一份 | ① NSNumber 分支补 `d == d.rounded()` 整性检查（5.0 仍接受、5.5 拒绝，RunnerAgentAccessTests 更新）；② 非法 params → 400 `bad_request` 零建窗；③ 显式字段非法 → 400 `bad_request`（缺省字段仍走原语义） |

| 6 | `Sources/Support/ShellRunner.swift` | `process.terminationHandler` 在 `process.run()` **之后**安装：快命令（/bin/echo、/bin/true、/bin/ps）可能在 run() 返回前退出，handler 永远收不到信号 → `sem.wait` 超时误 terminate 并 `return nil`（Linux 本机实测 300 次 /bin/echo 竞态失败 4 次，Linux 通道 t3newE 断言偶发 FAIL 直接暴露此 BUG） | handler 移到 `process.run()` 之前安装（Foundation 推荐顺序）；实测 300 次失败 0 次，连续 3 轮 Linux 560 checks 全过 |

回归断言：`Tests/Runner/RunnerCoverageRound45BugfixTests.swift` 新域
`runCoverageRound45BugfixTests`（登记 main.swift，387 domains / 427 call sites），断言涵盖上述 1–5 全部
（超过 20 条 check：geoMap 越界跳过 / refocusCandidates 排除不崩 / overlay displayIndex 越界映射 /
SQLite 越界行拒绝 / decodeWindowID 5.5 拒绝 5.0 接受 / grid create 400 零建窗 / snapshot 显式非法 400 /
focusedWindowID 超界 nil）；Linux 通道 t3D geoMap 断言加越界/负 id（560 checks 全过）；RunnerHookWalkTests
补 geoMap 越界断言。

### 本轮其余未覆盖行的归类（非缺陷，保持既有归因/可测待补）

- 大 UI 渲染树（SettingsView+* 5 个 section、LANSettingsView、SettingsComponents+*）：SwiftUI 视图闭包/
  弹窗/剪贴板（C2/C6 既归因）；本轮 LANSettingsView 仅在 T2（第四十四轮）修过添加机器占位缺陷。
- 生命周期/系统交互（AppDelegate 全族、CrashSignalHandler、SARecoveryAdmin、UserNotificationPoster、
  LoginItemManager、NativeSpaceBridge）：C1/C3/C5 既归因，真机 E2E 口径。
- Runner 可测但本轮未动（后续轮次候选）：InputBubbleAutoShow tick 真实路径（env nil 分支）、
  WindowManager+Toggle+Decision evaluateRestoreDecision 无 AX 早退/未传 windowID 路径、TitleEditorService
  applyViaAppleScript 非 -1743 分支、HookEventHandler+SessionStart 契约违反不可达臂、
  ScreenIndexPreferences 生产三源（isProductionAppProcess 门要求 bundle id）、HookInstaller/MCP 序列化
  不可达臂——与第四十四轮附表一致。


### T2 Runner 侧补测（第四十五轮 T2）

- 新增 `Tests/Runner/RunnerCoverageRound45RunnerTests.swift`（域 `runCoverageRound45RunnerTests`，
  已登记 main.swift 388 domains / 428 call sites）：针对 CI 全量覆盖率中 Linux 通道不可编译的
  AppKit 纯逻辑补断言：
  - `MarkdownLiveRenderPlan`：`ThemeContext.scale`（默认 1.0 / 26 字号 2.0）、`headingFont` 各级与
    未知级别、`codeFont(theme:)`、`boldFont`/`italicFont` 系统字体/命名字体/已带 trait 幂等；
  - `InputBubbleThemeCatalog.parseUserThemes` / `InputBubbleStyleCatalog.parseUserStyles`：三环链
    「解析中断」告警、`ThemeFontSpec` 默认全 nil 往返；
  - `InputBubbleTheme`：`systemWeight` 五档边界、`ThemeHexColor.parse` 宽容形态与非法拒绝、
    `ThemeColorPair.both`、`BubbleButtonStyle.label` 四态、`ThemeFontRole` 六角色、
    `ThemeAppearanceOverride` 三态 `forcedDark`、`ThemeColorDocument` 同值单字符串编码、
    `InputBubbleThemeResolver.merge` 越界钳制与告警；
  - `AgentCLI`：`windowsListRows` 默认/--all 过滤、`sessionsList`/`bubbleThemeList`/`bubbleStyleList`
    本地直读返回 0；
  - `PerfMonitor`：`parseStallLogLine` 全分支、`loadSnapshotFile` 三态、`startHeartbeatOnMain` 幂等。
- 审查结论（逐文件归类）：
  - `ClaudeHookServer+API`：非法参数静默吞已在本轮 T1 修（grid/create 400 零建窗、snapshot 显式非法 400）；
    其余未覆盖行属 L1/L2 真机能力编排（C1/C2）。
  - `TitleEditorService+Channels`：`-1743` 弹窗引导已第四十四轮修（定向先判错误号）；其余为
    AX set 失败/模态弹窗 C2/C3。
  - `InputBubbleAutoShow`：tick 真实路径（env nil 分支）为注入缝可测但当前无缺陷，现有
    RunnerInputBubbleTickSeamTests 已锁决策分支。
  - `WindowManager+Toggle+Decision`：无 AX 早退与未传 windowID 走 AX 查询两臂为环境性/真机路径。
  - `ScreenIndexPreferences`：生产三源受 `isProductionAppProcess` 门（C7 既归因）。
  - `LoginItemManager`/`UserNotificationPoster`：C3 系统交互豁免。


## 2026-12-28 覆盖率收口第四十五轮（汇总与水位）

> 本轮主线 = 继续审查剩余未覆盖代码（CI 全量 run `52129922495`，31569/34360 = 91.88%，
> 2791 未覆盖行 / 123 文件），以把单元测试叠到更高覆盖为手段找 BUG。

### 本轮修复清单（6 处真缺陷，全部附复现 + 回归断言）

| # | 文件 | 缺陷 | 修复 |
|---|---|---|---|
| 1 | `Sources/Hook/SessionPanelLogic.swift` | `geoMap` `UInt32(id)` 越界 SIGILL | `UInt32(exactly:)` 跳过 |
| 2 | `Sources/Space/SpaceController+Switch.swift` | `refocusWindowOnSpace`/`focusedWindowID`/`selectRefocusCandidates` 三处 `UInt32(Int)` 越界 SIGILL | `UInt32(exactly:)` |
| 3 | `Sources/Overlay/ScreenOverlayManager+SpaceQuery.swift` | `queryDisplayIndexAsync` yabai display id 负值 `UInt32(Int)` SIGILL | `UInt32(exactly:)` nil 视为不匹配 |
| 4 | `Sources/Window/WindowStateStore+Parsing.swift` | SQLite `window_id` 负值/超界 `UInt32(Int64)` SIGILL | `guard UInt32(exactly:) else return nil` 损坏行拒绝 |
| 5 | `Sources/Api/AgentApiCore.swift` + `Sources/Hook/ClaudeHookServer+API.swift` | `decodeWindowID` NSNumber 分支 5.5→5 误收；`handleGridCreate` 非法 rows/cols `?? (nil,nil)` 静默用默认网格偏好真建窗；`handleSnapshotCapture/Restore` 显式非法 name/id 当缺省 | 补 doubleValue 整性检查；非法 params → 400 `bad_request` 零建窗；显式字段非法 → 400（缺省仍走原语义） |
| 6 | `Sources/Support/ShellRunner.swift` | `terminationHandler` 在 `run()` 之后安装：快命令在 run 返回前退出收不到信号 → `sem.wait` 超时误 terminate 返回 nil（Linux 实测 300 次失败 4 次，验证轮偶发红） | handler 移到 `run()` 之前安装（Foundation 推荐顺序），复测 0 失败 |

回归：`Tests/Runner/RunnerCoverageRound45BugfixTests.swift`（runCoverageRound45BugfixTests，
已登记 388 domains / 428 call sites，>20 条 check）+ Linux `t3D` geoMap 越界/负 id 断言
（560 checks 全过）+ `RunnerAgentAccessTests` windowId 5.5 拒绝/5.0 接受 +
`RunnerHookWalkTests` geoMap 越界 + `RunnerCoverageRound45RunnerTests.swift`（T2 补测域）。

### 本轮补测与水位

- Linux 纯逻辑通道：`Tests/Linux/PureLogicTests.swift` 560 checks（上一轮 559 → +1 越界 geoMap 回归）；
  清单 81 源文件口径保持 99.34%（6133/6174，剩余 41 行既有归因）。
- Runner 侧：新增 `RunnerCoverageRound45RunnerTests.swift`（MarkdownLiveRenderPlan 字体族、
  Theme/Style Catalog 解析中断、InputBubbleTheme 值模型与 Resolver、AgentCLI 本地直读、
  PerfMonitor 解析/快照三态、startHeartbeat 幂等）与 `RunnerCoverageRound45BugfixTests.swift`。
- CI 全量水位：本轮基线为 run `52129922495` 的 91.88%（31569/34360）；下一次全量
  coverage-verify.yml run 复核后刷新此水位（建议核对 UInt32 越界修复是否带来语句覆盖
  变更）。剩余大 UI 渲染树 / 生命周期 / 系统交互 / 真机 yabai 编排维持 C1–C7 既有归因。


## 2026-12-29 覆盖率收口第五十轮（Linux 纯逻辑通道残量归因 + 水位）

> 本轮主线 = 清理 Linux 纯逻辑通道（101 真身源文件）剩余未覆盖臂：可达臂补断言 + 最小注入缝，
> 物理不可达/防御兜底臂在源码旁 `// C5 不可达豁免（…第五十轮）` 注释登记于此。
> 口径注记：llvm-cov 会把独占一行的注释也计为可执行行（未执行即计入 missed），因此 C5 注释统一写成
> 单 `// C5 …`（非 `// // …`），`FrameWriteExecutor` 的 `.writeFailed` 臂注释放到 `convergedRounds = attempt`
> 行尾，使 21 行未覆盖口径可稳定复现。

### 本轮补齐的可达臂（`Tests/Linux/PureLogicTests.swift` t10ResidualCoverageArms，+11 checks → 853 checks）

| 文件:行 | 臂 | 手段 |
|---|---|---|
| `Sources/Hook/SessionActivityTracker.swift:78-86,134-149` | init 冷启动回灌 + prune（78-86）；persistAsync 后台写回 / writeToFile（134-149） | 注入缝 `storeURLOverride` / `isPersistableOverride` / `makeForTesting()`（生产 nil = 默认行为） |
| `Sources/Space/YabaiClient.swift:63-64,68-75,79-80,86-87,92-93,134-135,162-163` | 候选路径命中+缓存（68-80）、findViaUserShell/findViaBashWhich 命中（86-93）、两处 Process.run 抛错 catch（134-135、162-163） | 注入缝 `candidatesOverride` / `bashPathOverride` / `resetPathCacheForTesting()`；SHELL=/nonexistent 走 catch |
| `Sources/Support/FloatSettle.swift:46,47` | 默认 sleep/pollSleep 闭包 | 省略两参数直调 `floatAndSettle` |
| `Sources/Support/AXSelfHeal.swift:51-54` | spawnRelaunchWatcher run 成功返回 true 与 run 抛错 catch 两臂 | 注入缝 `bashPathOverride`（指向不存在路径） |
| `Sources/Support/PerfMonitor.swift:227-229,237-242` | 周期快照闭包体（writeSnapshot + 重排，227-229）；测试注入 enter（237-242） | 注入缝 `snapshotInterval`(var, 默认 300s)/`snapshotPathOverride` + `scheduleSnapshotForTesting(interval:)` |

### 本轮剩余不可覆盖行（21 行 / 9 文件，全部 C5 防御兜底或穷举臂，源码旁已注释）

| 文件:行 | 近似行数 | 原因（实证） | 替代验证 |
|---|---|---|---|
| `Sources/Hook/HookHooksJSONGenerator.swift:69,70,84,100` | 4 | 输入仅 `[String: String]` 合法字典，`JSONSerialization.data` 与 UTF-8 解码恒成功 | 正常序列化输出已断言（t3J/HookSettingsComposition） |
| `Sources/Hook/HookHelperFiles.swift:47,48,86` | 3 | `config` 仅 Int/String 两键恒可序列化；`String.data(using:.utf8)` 恒成功 | 配置写入/权限断言已测（t3H 等） |
| `Sources/Support/CrashContextRecorder+IO.swift:117,118,204` | 3 | `SessionState` 基础 Codable 恒可编码；`lines.data(using:.utf8)` 恒成功 | persistState/captureTail 正常臂已测（t3CrashIO） |
| `Sources/Api/MCPRegistration.swift:208,234` | 2 | 208：上一段 if/else 两臂均赋非 nil 给 `binary`，guard 恒不失败；234：`ClaudeMCPConfig.remove` 对坏 JSON 返回 changed=false 原样保留，nil 仅序列化失败恒不发生 | 坏 JSON/幂等卸载已断言（RunnerMCPRegistrationTests:142-149、t3H:1761） |
| `Sources/Hook/CodexHookInstaller.swift:186,225` | 2 | `document` 来自 JSON 解析结果/常量字典，序列化恒成功 | 安装/卸载正常臂已测（t3J） |
| `Sources/Hook/HookInstaller.swift:148,218` | 2 | `settings` 来自已解析 JSON 对象/已知结构，序列化恒成功 | 安装/卸载正常臂已测（HookSettingsComposition） |
| `Sources/SessionRestore/SessionRestoreStore.swift:97,98` | 2 | `SessionRestoreSnapshot` 基础 Codable 恒可编码；UTF-8 解码恒成功 | save/load 往返已测（t9SessionRestoreStore） |
| `Sources/TerminalGrid/TerminalGridStore.swift:143,144` | 2 | `TerminalGridSnapshot` 基础 Codable 恒可编码 | save/load 往返已测（t9TerminalGridStore） |
| `Sources/Support/FrameWriteExecutor.swift:211` | 1 | `.writeFailed` 臂：上方 `write` 闭包硬编码 `return true`（yabai 写不返回硬失败），此臂为穷举 `FrameWriteOutcome` 保留 | `FrameConvergence.convergeFramePolling` 的 `.writeFailed` 已由 t3FrameWrite 直测 |

### 本轮水位

- Linux 纯逻辑通道：`bash scripts/linux_pure_logic_coverage.sh` → Sources/（97 文件）
  **行 7443/7464 = 99.72%**，函数 1144/1225 = 93.39%；`missed_lines.py` → 9 文件 21 行（全 C5，见上表）。
- Linux 纯逻辑断言：853 checks（上一轮 842 → +11，全过）。
- CLI 通道回归：`linux_cli_harness_tests.sh` 27 checks 全过；`linux_cli_api_e2e_tests.sh` 13 checks 全过；
  `python3 -m unittest discover -s scripts` 30 tests OK；`check_runner_registration.py` 389 domains / 429 call sites 全登记。
- 注入缝均生产默认零变更（override 恒 nil / snapshotInterval 默认 300s / 路径字面量原样），仅测试用。
- 第五十轮 T4 复核：9 个 Sources 文件的 16 处 C5 注释由 `// // …` 统一为单 `// …`、`FrameWriteExecutor` 注释改行尾，
  源码行为零变更，仅消除 llvm-cov 注释行口径扰动（重测两次均为 7443/7464、9 文件 21 行）。
- 同轮 2 处真缺陷修复：`0c140b7`（空/空白 cwd 通知标题误带当前目录名）、`5122f06`（`RemoteSpoolDrainer.runProcess`
  Linux 大输出偶发截断 24576B → 并发 `readDataToEndOfFile` 读线程 + `DispatchGroup` 1s EOF 兜底）。
