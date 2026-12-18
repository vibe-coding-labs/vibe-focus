# 性能排查手册：证据链五步法（B182 固化）

> 目标：任何性能问题复现时，**不靠猜测、不靠运气**，按固定流程拿到完整证据链，
> 直接定位瓶颈代码。本手册固化 2026-09-12 打字卡顿/页面卡顿事故（B178~B180）
> 中验证过的方法论与工具链。

## 证据链五步法

```
症状 → ①拉停顿时间线 → ②读归因行 → ③查量化分布 → ④定位代码 → ⑤修复前后同窗口对比
```

### ① 拉停顿时间线（有没有问题、多久一次）

```bash
grep '\[PERF\]\[STALL\]' ~/Library/Logs/VibeFocus/vibefocus.log | tail -20
```

- 每行 = 一次主线程停顿：WARN ≥250ms / ERROR ≥1s（阈值定义见
  `PerfMonitor.stallWarnSeconds/stallErrorSeconds`）。
- `deltaMs=` 字段 = 停顿时长；同一停顿每增长 ≥1s 续报一次（阶梯），
  **行数 ≠ 停顿次数**，看时间戳间距判断是否同一段阻塞。
- 主线程停顿 ≡ 用户可感知卡顿（气泡打字、页面操作全部冻结）——
  这是唯一需要盯的信号，无需猜测「是不是网络/后台」。

### ② 读归因行（卡在谁身上）

一条 STALL 行的结构：

```
[PERF][STALL] main thread blocked 2.31s
  sections=[hook.Stop session=abc12345(1.9s) > move.toMain(1.9s)]   ← 当时活跃的区间栈（父子链）
  top=[move.toMain×12 max=1.9s avg=0.8ms]                           ← 自启动累计计数器 Top3
  journal=[+[..]M ▶hook.Stop | +[..]M ▶move.toMain | ...]           ← 主线程最近的操作轨迹
```

| 字段 | 含义 | 用法 |
|---|---|---|
| `sections=[...]` | 停顿瞬间未结束的区间（主线程的排最前） | 直接指向卡住的代码路径 |
| `top=[...]` | 计数器 top（次数/max/avg） | 判断「每次都慢」还是「偶发尖刺」 |
| `journal=[...]` | 主线程最近轨迹（▶开始 ✓结束） | `sections=0` 时唯一的行为证据 |
| `main stack (...)` | ≥1s 停顿附带的主线程调用栈（独立一行） | 根因级证据：卡在哪个函数 |

区间名 → 代码位置对照（grep 区间名即可跳到埋点处）：

| 区间 | 代码 |
|---|---|
| `hook.request` / `hook.<event>` | `ClaudeHookServer+Request.swift`（hook 事件编排） |
| `move.toMain` | `WindowManager+MoveWindow.swift`（Stop 拉主屏） |
| `restore` | `ToggleEngine+Restore.swift`（UPS 归位） |
| `hook.bind` | `HookEventHandler+SessionStart.swift`（会话绑定） |
| `availability.refresh` | `SpaceController.swift`（20s 节流可用性探测） |
| `overlay.refreshIndices` | `ScreenOverlayManager+Refresh.swift`（角标刷新） |
| `space.switch` | `SpaceController+Switch.swift`（capsule/救援切空间） |
| `minimap.refresh` | `SettingsView+TerminalGridSection.swift`（编排页重建） |
| `spool.replay` / `.deferred` | `RemoteSpoolDrain.swift`（远程事件回灌） |
| `toggle` | `WindowManager+Toggle.swift`（⌃Q） |
| `grid.create` | `TerminalGridController.swift` |
| `registry.purge` | `SessionWindowRegistry+State.swift` |
| `bubble.summon/hide/submit` | `InputBubbleController*.swift` |
| `restore.lookup/queryWindow/preSwitch/move/guard/tail/failure` | `ToggleEngine+Restore*.swift`（B190 restore 子阶段） |
| `toggle.ctx` / `toggle.decision` | `WindowManager+Toggle.swift`（B190 三级焦点解析 / 决策子阶段） |
| `bubble.followTick` / `bubble.voiceYield` / `bubble.draftSave` | `InputBubbleController.swift`（B190 气泡 5Hz 跟随拍 / 1Hz 让位扫描 / 草稿同步段；journal 静默） |
| `shell.<bin>` / `shell.main.<bin>` | `ShellRunner.swift`（B190 每次 fork 常开计数；`.main.` 中段 = 主线程 fork） |
| `refreshGridMinimap` 等 | 见 `grep -rn beginSection Sources/` 全表 |

B190 起另有独立告警行（不必等 250ms 停顿看门狗兜底）：

```
[PERF][FORK-ON-MAIN] ... executable=/opt/homebrew/bin/yabai args=query ... durationMs=635
```

ShellRunner 在主线程 fork 且 ≥100ms 就打一行 WARN（逐次留痕），同一次 fork 同时计入
`shell.main.<bin>` 直方图。「主线程 fork 了没有、谁 fork 的、典型多久」直接 grep
这一行 + 看快照 `shell.*` 计数器。注意：legacy `P-INST-*` 日志（slow fork /
CGWindowList slow 等）在 `#if PERF_INSTRUMENT` 后面，**装机 release 构建不开**
（run.sh `swift build -c release` 无 `-DPERF_INSTRUMENT`）——生产证据链只认
PerfMonitor 常开埋点与这条 B190 告警行。

### ③ 查量化分布（典型 vs 最差）

```bash
cat ~/Library/Logs/VibeFocus/perf-snapshot.json | python3 -m json.tool
# 或一条命令出报告（含直方图/停顿历史/主线程轨迹）：
~/Applications/VibeFocus.app/Contents/MacOS/VibeFocusHotkeys --diagnose
```

每个区间计数器带直方图桶 `<10 / 10-50 / 50-200 / 200-1k / ≥1k ms`：

- `max=2s` 但 200+ 桶只占 2/40 → 偶发尖刺，查尖刺时刻的环境（yabai 忙？风暴？）；
- 200+ 桶占比 >50% → 系统性慢，查代码路径本身。

### ④ 定位代码（顺藤摸瓜）

1. 拿到区间名/栈符号 → grep 区间名进埋点处 → 沿调用链读代码；
2. `main stack` 行的符号可用 `atos -o VibeFocus.app.dSYM/Contents/Resources/DWARF/VibeFocusHotkeys -l <load地址> <栈地址>` 精确到行（栈行已给 `二进制+0x偏移`，load 地址取相邻日志或 `vmmap`）；
3. 若 `sections=0` 且 journal 也无异常 → 主线程卡在无埋点系统调用——此时
   调用栈采样是唯一证据，直接读栈。

### ⑤ 修复前后同窗口对比（闭环）

修复前记录「N 分钟内 STALL 计数 + 涉事区间分布」，修复装机后跑同样的观察窗：

> 实例（B179→B180）：修前 2 分钟 15 次 STALL（availability.refresh 1.4~2.4s×N +
> hook 移动 807ms+）；修后 25 分钟 0 次，真实 Stop 移动 807ms / UPS 归位 496ms
> 全程零 STALL。两次观察窗同为自然流量，对比成立。

## 一键体检（--diagnose 先看这三段，2026-09-17 B194 固化）

`--diagnose` 报告头部按顺序读三段，覆盖 90% 的「哪里出问题了」：

1. **[Hook 触发器]** —— Stop/SessionEnd 开关状态（关=合法态，B192 起）；
   用户感知「回车不归位」先看这里：Stop 关着时窗根本不会上主屏。
2. **[窗口迁移健康]** ——
   - `审计通道`：最新审计记录距现在几分钟。>1h 亮断写 ⚠️（审计断写 =
     证据链瞎眼，B194 前双检互斥 bug 曾静默断 4 天，靠此段即可当场发现）；
   - `Hook 响应分布`：`restored_to_original×N`（归位成功）/
     `stay_on_current_screen×N`（窗本就在副屏，正常）/ `no_binding_skip`
     （会话没绑定到窗）/ `trigger_disabled_skip`（开关没开）——
     分布直接回答「为什么不归位」；
   - `残窗回滚`：>0 = 移动收敛失败发生过（B193 回滚已兜底防错乱），
     `grep rollback ~/Library/Logs/VibeFocus/vibefocus.log` 看现场；
   - `主线程 fork(≥100ms)`：>0 = 还有路径在主线程同步 fork，
     `grep FORK-ON-MAIN` 逐条定罪。
3. **[性能监控]** —— 停顿时间线与直方图（五步法入口）。

监控自身的健康也在看护内：审计缓冲积压 ≥50 条会打
`audit backlog ... schedule chain broken` ERROR（B194 防抖调度链断写事故的哨兵）。

## 自测工具（验证监控活着）

```bash
# 人为让主线程阻塞 1.5s（装机 app 内触发）→ 应立刻看到：
#   [PERF][STALL] main thread blocked ~1.5s ... journal=[...]
#   [PERF][STALL] main stack (N frames): <符号化调用栈>
echo 'import Foundation
DistributedNotificationCenter.default().post(name: Notification.Name("com.vibefocus.app.perf-stall-test"), object: nil)' | swift -
```

## 历史案例（方法论实证）

1. **每 20s 卡 1~3s（B179 发现）**：STALL 归因 `availability.refresh` →
   代码定位 refreshAvailability 主线程同步双 yabai fork → B180 后台化 → STALL 归零。
2. **打字卡死（B179 量化）**：历史日志 durationMs 分布 → UPS 归位 34/35 次 >200ms、
   与提交节奏重合 → B180 移动链下放 WindowWorkExecutor 串行队列 → 零 STALL。
3. **sections=0 之谜（B179 装机初期）**：STALL 无区间归因 → 当时机型无 journal/栈采样
   （B182 补齐）→ 若复现，journal + main stack 直接给出主线程行为。
4. **「仍然偶发卡顿」（2026-09-15，B190 取证）**：装机日志 34 条 STALL + 快照直方图
   → `toggle`（⌃Q）41 次里 40 次落 200ms~1s 桶（max 1.77s）、`restore`（气泡提交
   autoRestore）31 次里 29 次同桶（max 3.19s）；两条 ≥1s 的 `main stack` 采样都指向
   `ShellRunner.run → dispatch_semaphore_wait`——**手动 toggle 与气泡提交 autoRestore
   仍按 B180 设计决策同步跑在主线程**（B180 只下放了 hook 路径），每次 yabai fork
   200~700ms、restore 全链 3~7 次 fork 叠加出 0.3~2.3s 主线程冻结。取证同时发现
   两个监控自身缺陷：journal 环被 0.5~5Hz 周期区间 13 秒刷满（▶ 轨迹全是
   refreshIndices/followTick，停顿前真迹丢失）+ legacy P-INST 慢 fork 日志编译开关
   未开（生产全瞎）。B190 处置：journal 静默名单 + ShellRunner 常开 fork 计数 +
   FORK-ON-MAIN 告警行 + restore/toggle 子阶段区间。**B191 修复（2026-09-16）**：
   手动 toggle（async 化，重核心 performToggleCore 下放 WindowWorkExecutor，
   主线程只留 overlay 挂起/恢复 + 前台/崩溃快照读取）与气泡提交 autoRestore
   （Task + executor，B180 hook UPS 同款）双双下放后台串行队列；toggle 族五个
   extension 摘除 @MainActor、MoveCooldownRegistry 加锁（B180/B191 后读写不再
   天然串行）、语音播报单点跳主线程。验收=合成 ⌃Q 往返 + 零 STALL/FORK-ON-MAIN。
   ⚠️勘误（2026-09-17）：排查中把 claudeHookTriggerOnStop=false 当「静默漂移/被谁写关」
   并复位过 true——实为用户主动在设置页关闭（触发时机两勾本就不该默认勾选）；
   B177 的「复位」同理是违背用户设置。B192 起 Stop 触发代码默认=false、设置页去
   「推荐」字样、setter 值变更落 INFO 日志、--diagnose 亮触发器状态（关=合法态）。

## 「切换为什么慢/为什么是两步」专项（2026-11-23 审计，改动画相关代码前必读）

> **2026-11-24 修订（先读这块，下面 2026-11-23 的表按通道分别成立）**：
> iTerm2 的跨屏切换已改走**原子 bounds 通道**——一次 AppleEvent
> `set bounds` 同时写位置+尺寸，4ms 采样实证单帧、像素精确、不触发 iTerm2 内部动画。
> 2026-11-23 的「一步完成物理不存在」结论**只对 AX/yabai 通道成立**（三条硬约束都是
> AX/yabai 的行为）；AppleScript `set bounds` 是当时未尝试的第三通道。
> ⚠️ 同批探针实证：iTerm2 对一切 AX 写做 ~300ms 内部动画、pos+size 背靠背会**吞掉
> position**（延迟落地，可楔死窗口状态机）——所以 iTerm2 永远不要回到多段 AX/yabai 写。
> 通道选择在 `attemptAtomicBoundsMove`（仅 iTerm2、仅跨屏；失败/不收敛落回两段自愈）。
> ⚠️ 2026-12-19 回归注记（修完必读）：原子尝试**必须早于** `MoveChannelPolicy` 的
> yabai-blind 分流，且 bundle 门控的 pid 需有 CGWindowList 兜底（`liveOwnerPID`）——
> 否则 `has-ax-reference=false` 的 iTerm2 直接被送进 AX 直写两段，每次写触发一次
> iTerm2 内部动画 = 转场动画回归。排查看 `yabai-blind window, AX direct channel`
> 是否伴随 `atomicBounds: same-display` 或 `osascript failed`；iTerm2 跨屏出现
> 该分流行而无原子行 = 通道没跑到，属回归。
> 真机单步判定：
>
> ```bash
> grep 'atomicBounds: iTerm2 single-event frame write' ~/Library/Logs/VibeFocus/vibefocus.log | tail -5
> # verdict=single_step satisfied=true = 原子通道命中且收敛（用户看到一次瞬移）
> ```
>
> Terminal.app 及其他 app 仍走下方两段路径（Terminal 的 AppleScript bounds 是
> 「当前屏局部坐标」语义，跨屏必漂移——仓库 2026-09-04 实证 + 2026-11-24 复核一致）。

把一个 ⌃Q 切换拆成「可见动画」与「总时长」两条正交的轴，排查时先分清是哪一条：

### A. 可见动画（用户说「多个步骤、先怎么着再怎么着」）

| 来源 | 现状 | 位置 |
|---|---|---|
| yabai 帧动画 | 已断言 `window_animation_duration = 0`（总闸无 per-call 旁路） | `YabaiAnimationGuard` |
| yabai `set_window_frame` 三写 | 动画总闸为 0 时它仍按 `size→position→size` 写三遍，且 size 取**进程内缓存宽高** → 尺寸被吸附（iTerm2 640→664）且需要第二次尺寸写 = 两步 | `window_manager.c:342/729` |
| **跨屏且改尺寸 = 必然两步**（2026-11-23 定论） | 三条硬约束互斥：① yabai `--move` 用缓存宽高重写 size；② iTerm2 位置+尺寸同变时网格吸附（640→664）；③ 裸 AX 跨屏 position 写被钳回源屏。→「一步完成」在物理上不存在。当前形态：尺寸走 AX（精确）、位置恒走 yabai（跨屏唯一通道）、写序自适应、段间等生效 | `FrameWriteExecutor` |
| 放大序「先跳过去再长大」 | 写序 move→resize **必须保留**：源屏先 resize 会被可视区钳（1079→1055）→ 窗口在源屏先变大一次，再移动，再变大 = 三跳。「先 resize、读回不达标再回落」已试过并被真机否掉 | `FrameWriteExecutor` |
| **跨屏「来回跳」**（2026-11-23 真机） | 裸 AX **跨屏** position 写被 WindowServer 钳回源屏 → 读回失败 → 降级 yabai move 再挪一次 = 位置动两次。AX position 通道已整体移除；位置**恒**走 yabai | `WindowManager+MoveWindow.swift` |
| float 脱管重摆 | `--toggle float` 后 yabai 自身重摆也会走 `animate_window`（已被总闸覆盖） | `YabaiAnimationGuard` 二次加固 |
| 系统 space 切换 | App 关不掉（SLSShowSpaces 由系统播放；需部分关 SIP 或第三方手势合成） | 平台行为 |

**判定（一次 ⌃Q 看这一行就够）**：

```bash
grep 'moveWindowToFrameViaYabai: segment timing' ~/Library/Logs/VibeFocus/vibefocus.log | tail -5
```

| 看到什么 | 含义 |
|---|---|
| `atomicBounds ... verdict=single_step satisfied=true` | iTerm2 跨屏正常路径：一次 AppleEvent 单帧瞬移（2026-11-24 起） |
| `atomicBounds ... verdict=send_failed/unconverged_fallback_yabai` | 原子通道未命中，已落回两段自愈——iTerm2 上不应常现，常现要查 TCC/多屏解析 |
| `phase1Plan=yabai_polled_*` + `axResizeSendCount≥1` + `yabaiSendCount=1` | 两段路径（Terminal/其他 app/同屏）：尺寸走 AX（精确），位置走 yabai |
| `axResizeUnreliable=true` | AX 尺寸通道被 app 吞写，已降级 yabai —— 尺寸可能不精确 |
| `convergeRounds>1` 或 `stallResendCount>0` | 首轮未收敛、段二补发过 —— 写丢失或 app 延迟 |
| iTerm2 看起来仍有两段 | 原子通道没命中（查上方 atomicBounds 行 + 是否紧跟 `yabai-blind window, AX direct channel`——出现即 2026-12-19 型回归：原子块被挪回分流之后）；**这不是物理下限，是回归** |
| Terminal/其他 app 看起来仍有两段 | 跨屏改尺寸在 AX/yabai 通道内的已知形态（见 2026-11-23 表） |
| 窗口不动 / 整屏横向滑动 | 系统 space 切换动画（App 层无 API 关闭） |

**客观取证（不靠人眼）**：要在真机上数出「这次切换有几个可见中间态」，跑跨屏 E2E
（真实 iTerm2 窗口，三个 case 覆盖放大/缩小/⌃Q 往返）：

```bash
VIBEFOCUS_SIZE_E2E=1 swift run VibeFocusTestRunner
```

每个 case 会打印并断言：

```
[诊断] main_to_secondary_enlarge 采样N拍 / 去重M态 / 中间态K个
```

`K == 0` = 用户只看到起止两态（无中间态）；`K >= 1` 会附上中间态样本帧
（例如「位置已到、尺寸未到」就是两步）。判定内核 `FrameStepSampler` 有纯函数
自测（不需要真机），所以判据本身不会悄悄写错。

### B. 总时长（用户说「缓慢」「卡一下」）

一次 restore 的 yabai fork 清单（每次 fork 实测 82~700ms，串行累加）：

| 步骤 | fork 数 | 能否省 |
|---|---|---|
| `queryWindow`（最小化快检/float 决策） | 1 | 与 float 决策共用，已合并 |
| `--toggle float`（真 toggle 时） | 1 | 已 float 时零 fork（restore 常见路径） |
| 帧写入后强制动画复断言 | 1 | 全 AX 臂下帧写入不走 yabai → 该断言不触发 |
| space 预切回（拓扑 + focusSpace） | 2 | 仅「源屏可见 space ≠ 目标」时发生；已是目标则跳过 |
| 视角守卫（currentSpaceIndex） | 1 | 焦点未漂移时首查即返回 |
| 落位复核（windowSpaceIndex） | 1 | 正确性所需（同坐标不同 space 的错工作区），不可省 |

关键：**这些 fork 已不在主线程**（B191 起 toggle/restore 下放 `WindowWorkExecutor`
串行队列），所以它们造成的是「按键到窗口到位」的总时长，而非 UI 卡死。
要压总时长只能减 fork 数或改并行——但窗口操作天然互斥，串行是正确性要求。

## 设计约束（改代码前必读）

- 所有埋点**零编译开关、常开**：`PERF_INSTRUMENT` 是 debug 工具，生产证据链不依赖它；
- 看门狗临界区只做字典读写，**锁内绝不做 IO/日志之外的重活**（防死锁）；
- 栈采样：suspend 窗口内不调用 dladdr（死锁风险），符号化在 resume 后异步执行；
- 新增埋点 = `PerfMonitor.shared.beginSection/endSection` defer 配对 +
  `PerfMonitorLogic` 纯层断言入 `Tests/Runner/RunnerPerfMonitorTests.swift`；
- 高频周期区间（≥0.5Hz）必须进 `PerfMonitorLogic.journalQuietSections` 静默名单，
  否则 64 条 journal 环十几秒被刷满、停顿归因丢失真迹（B190 教训）。
