import SwiftUI
import AppKit
import ApplicationServices.HIServices
import Foundation

// MARK: - Window Move Operations（主编排）
// 文件分层（2026-08-31 拆分，行为不变）：
//   +MoveWindow.swift（本文件）          — runShellCommand 委托 + moveWindowToMainScreen 编排
//   +MoveWindow+PostMove.swift          — 移动后 size 校验重写 + toggle record 保存
//   +WindowResolution.swift             — WindowIdentity → AXUIElement 四级解析
// 注意：runShellCommand 虽与 move 无关，但被 TitleEditor/TerminalContext 多处调用，
// 保留在 WindowManager 命名空间原位（搬动需同步评估全部调用方，本轮不做）。

/// yabai 写通道的宿主依赖缝（2026-11-19 覆盖率补齐）：queryWindow / CG 读回 /
/// yabai 发令 / AX resize 解析与写原语 / 轮询睡眠全可注入。默认 nil → 生产真实
/// 实现；Runner 注入假实现直测写序、AX→yabai 降级与收敛裁决（零 fork、零真实窗口移动）。
struct YabaiMoveEnvironment {
    var queryWindow: (UInt32) -> YabaiWindowInfo?
    var cgWindowBounds: (UInt32) -> CGRect?
    var runYabai: ([String]) -> Void
    var findAXWindow: (Int32, UInt32) -> AXUIElement?
    var isSettable: (AXUIElement, String) -> Bool
    var resizeViaAX: (CGRect, AXUIElement) -> Bool
    var pollSleep: (UInt32) -> Void
    /// 原子 bounds 通道注入缝（2026-11-24）：非 nil 时在两段路径之前尝试，true=短路返回。
    /// Runner 用它锁定「原子成功不发两段令 / 原子失败照走两段」契约；生产为 nil，
    /// 走 AtomicBoundsChannel 白名单 + 跨屏门控的真实实现。
    var attemptAtomicBounds: ((UInt32, CGRect) -> Bool)? = nil
    /// 原子门控的 bundle/displayID/发令/读回注入（Runner 直测生产门控，零 fork）；
    /// nil → 生产真实实现（productionAtomicBoundsEnvironment）。
    var atomicEnvironment: AtomicBoundsEnvironment? = nil
    /// yabai-blind 窗口的 owner pid 兜底（原子 bundle 判定用；生产走 CGWindowList
    /// 实时快照 liveOwnerPID，Runner 注入锁定「无 yabai pid 也能过白名单」）。
    var liveOwnerPID: ((UInt32) -> pid_t?)? = nil
    // useCombinedWrite / writePositionViaAX 已移除（2026-11-23）：合发改由 yabai 写尺寸
    // 导致终端吸附 664；AX 跨屏 position 被 WindowServer 钳回源屏。两者均被真机否掉。
    // （2026-11-24 勘误：AX 跨屏钳回论断被探针部分证伪——尺寸合适的窗口裸 AX position
    // 跨屏写可粘住；但 iTerm2 对一切 AX 写做 ~300ms 内部动画且 pos+size 背靠背会吞
    // position、可楔死状态机，跨屏已改 iTerm2 原子 bounds 通道，本结论不再作为依据。）
}

/// 原子 bounds 通道（iTerm2 跨屏单帧瞬移）的宿主依赖缝（B338 覆盖率补齐）：
/// bundle 判定 / displayID 解析 / osascript 投递 / 收敛轮询 / CG 读回全可注入。
/// 默认 nil → 生产真实实现；Runner 穷尽 bundle 不支持、displayID 缺失、同屏、
/// 跨屏投递失败、跨屏不收敛、跨屏收敛六条分支（零 fork、零真实窗口移动）。
struct AtomicBoundsEnvironment {
    var bundleIdentifier: (pid_t) -> String?
    var displayID: (CGRect) -> UInt32?
    var runOsascript: (String) -> YabaiClient.YabaiResult?
    var waitUntil: (UInt32, UInt32, (UInt32) -> Void, () -> Bool) -> ConditionPollOutcome
    var cgWindowBounds: (UInt32) -> CGRect?
}

/// `moveWindowToMainScreen` 壳层依赖缝（B339 覆盖率补齐）：性能区间、归因记账、
/// 离屏救援、管线执行、回滚写与回滚快照全可注入。默认 nil → 生产真实实现；
/// Runner 穷尽四种收尾（失败已改窗回滚成功/失败、失败未改窗不回滚、已在主屏、
/// 移动成功）的壳层编排（零 yabai/AX、零生产 DB 写）。
struct MoveToMainShellEnvironment {
    var beginSection: (String, [String: String]) -> Void
    var endSection: () -> Void
    var recordAttribution: (UInt32) -> Void
    var rescueOffScreen: (UInt32, String) -> Void
    var runPipeline: (WindowIdentity, String, AXUIElement?, CGRect?, MoveToMainPipeline.Deps)
        -> MoveToMainPipeline.RunResult
    var rollbackMove: (UInt32, CGRect, String) -> Bool
    var recordPerf: (String) -> Void
    var writeSnapshot: (String) -> Void
}

// MARK: - Window Move Operations
extension WindowManager {

    /// 生产依赖组装：全部走既有真实实现（行为与缝引入前逐行等价）。
    static func productionAtomicBoundsEnvironment(
        for manager: WindowManager
    ) -> AtomicBoundsEnvironment {
        AtomicBoundsEnvironment(
            bundleIdentifier: { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier },
            displayID: { manager.displayID(for: $0) },
            runOsascript: { script in
                ShellRunner.run(executable: "/usr/bin/osascript", arguments: ["-e", script], timeout: 5)
            },
            waitUntil: { intervalMs, budgetMs, sleep, condition in
                ConditionPolling.waitUntil(
                    intervalMs: intervalMs, budgetMs: budgetMs,
                    sleep: sleep, condition: condition)
            },
            cgWindowBounds: { cgWindowBounds(for: $0) }
        )
    }

    /// 生产依赖组装：全部走既有真实实现（行为与缝引入前逐行等价）。
    static func productionMoveToMainShellEnvironment(
        for manager: WindowManager,
        reason: WindowMoveReason
    ) -> MoveToMainShellEnvironment {
        MoveToMainShellEnvironment(
            beginSection: { PerfMonitor.shared.beginSection($0, fields: $1) },
            endSection: { PerfMonitor.shared.endSection() },
            recordAttribution: { windowID in
                MoveToMainAttributionLedger.shared.record(
                    windowID: windowID,
                    mover: InputBubbleArrivalMover.map(reason))
            },
            rescueOffScreen: { manager.rescueOffScreenWindowIfNeeded(windowID: $0, op: $1) },
            runPipeline: { identity, op, knownAX, knownOrigFrame, deps in
                MoveToMainPipeline.run(
                    identity: identity, op: op,
                    knownWindowAX: knownAX, knownOrigFrame: knownOrigFrame,
                    deps: deps)
            },
            rollbackMove: { windowID, frame, op in
                manager.moveWindowToFrameViaYabai(
                    windowID: windowID, frame: frame, op: op,
                    stage: "move_to_main_rollback", sourceVisibleFrame: nil)
            },
            recordPerf: { PerfMonitor.shared.record($0, durationMs: 0) },
            writeSnapshot: { PerfMonitor.shared.writeSnapshot(reason: $0) }
        )
    }

    func runShellCommand(_ executable: String, args: [String]) -> String? {
        // P-INST-195: WindowManager shell 命令执行入口耗时（委托 ShellRunner.run fork P-INST-49；窗口移动相关 shell 调用，≥50ms warn 归因调用点）。
        #if PERF_INSTRUMENT
        let rscStart = Date()
        #endif
        let stdout = ShellRunner.run(executable: executable, arguments: args)?.stdout
        #if PERF_INSTRUMENT
        let durMs = elapsedMilliseconds(since: rscStart)
        if durMs >= 50 { log("[WindowManager] runShellCommand slow", level: .warn, fields: ["executable": executable, "durationMs": String(durMs)]) }
        #endif
        return stdout
    }

    /// 经 yabai `--move abs` + `--resize abs` 把窗口 frame 直写到位（跨 display 可靠）。
    ///
    /// ## 场景（2026-09-01 toggle 跨屏失效修复）
    /// - yabai v7 float 布局下 `window --space` 静默失效（exit 0 窗口不动，
    ///   Tests/AXMoveValidation.swift T3 断言实测），跨 display 移动改用 frame 直写：
    ///   macOS 窗口归属跟随物理位置，自动切到目标 display 的 visible space
    ///   （T3 断言 PASS：space 1→5、display 1→3，挪回亦 PASS）。
    /// - 前置条件：窗口已 float（managed 窗口的 --move 被拒或被 re-tile 对抗）。
    /// - 写入顺序自适应（2026-09-03 乱蹦修复，见 FrameWriteOrder 场景注释）：收窄先
    ///   resize 后 move，放大先 move 后 resize，使两段之间的中间态窗口被源屏或目标
    ///   frame 包含，中心不落第三方 display。
    /// - 段间等生效（2026-09-03 乱蹦二次修复）：fork 返回 ≠ 窗口服务已应用——仅按
    ///   发令排序不够（实测 move 落地时 resize 尚未生效，yabai 把仍全屏尺寸的窗口
    ///   clamp 到目标屏可视区顶边），yabai 两段路径的第一段必须轮询到效果可观测再发
    ///   第二段。（AX 精确通道不受此限，见下。）
    /// - resize 走 AX（2026-09-04 混合写入）：resize 段窗口未跨屏（源屏收窄/已达
    ///   目标屏放大），AX 同屏写有效且无进程 fork（~25ms vs yabai fork 40-90ms）；
    ///   AX 不可写（属性只读/解析失败）时 fallback yabai resize。move 恒走 yabai
    ///   （跨屏唯一可靠通道）。
    /// - 段二后轮询验证（origin+size 双维度，25ms 节拍、400ms 预算，早收敛早返回；
    ///   未收敛重写一次）——2026-09-03 由固定 400ms settle 改轮询（水感优化）。
    /// - 按偏差补发（2026-09-03 clamp 修复）：收敛循环的每次重写读当前 bounds，origin
    ///   已达标只补 resize、size 已达标只补 move、全不达标按写序两段——重写发「缺的那段」
    ///   而非固定第二段，使 clamp（如先 resize 被钳到源屏可视高）在窗口落目标屏后自愈。
    /// - sourceVisibleFrame：窗口当前所在 display 的可视区（供顺序判定避开 clamp + 放大序
    ///   源屏先行判定，见 FrameConvergence.writeOrder）；nil 时退回纯收窄/放大判定。
    /// - 停滞重发 + AX 失败降级（2026-09-06 水波/慢修复）：收敛轮询内连续 4 读不变即幂等
    ///   补发缺失段（写丢失不再干等整轮 400ms）；AX resize 一轮不收敛后，后续补发改走
    ///   yabai 通道（不再对吞写的 app 撞死胡同）。
    /// - **AX 精确尺寸优先**：尺寸段走 AX（`resizeViaAX`），yabai 只负责跨屏位置。
    ///   为什么尺寸必须绕开 yabai：`--resize`/`--move` 在动画总闸 0 时都落到
    ///   `window_manager_set_window_frame()`，它「size→position→size」写三遍且用的是
    ///   yabai 进程内缓存的宽高；对按字符网格吸附的终端窗口（iTerm2）稳定停在吸附值
    ///   （目标 640 落成 664）。详见 FrameWriteExecutor.swift 头注。
    /// - **位置恒走 yabai**（两段路径内）：AX 跨屏 position 写在 iTerm2 上会触发内部
    ///   动画且 pos+size 背靠背被吞（2026-11-24 探针；「WindowServer 钳回」旧论断已被
    ///   部分证伪——尺寸合适的窗口 AX position 跨屏可粘住，但动画/吞写仍在）。
    /// - **写序自适应 + 段间等生效**：收窄/还原 resize→move，放大 move→resize；
    ///   两段之间 waitForPhase 轮询到第一段可观测再发第二段。AX/yabai 通道内跨屏改尺寸
    ///   确实无法一步完成（三条硬约束见 FramePhase1Plan.decide）；但 iTerm2 有通道外
    ///   解法——**原子 bounds 通道**（2026-11-24，attemptAtomicBoundsMove）：一次
    ///   AppleEvent 单帧瞬移，在本函数最前门控分流，iTerm2 跨屏不再进入两段。
    /// - Returns: 最终验证是否收敛到目标 frame。
    func moveWindowToFrameViaYabai(
        windowID: UInt32,
        frame: CGRect,
        op: String,
        stage: String,
        sourceVisibleFrame: CGRect?
    ) -> Bool {
        moveWindowToFrameViaYabai(
            windowID: windowID, frame: frame, op: op, stage: stage,
            sourceVisibleFrame: sourceVisibleFrame, environment: nil)
    }

    /// 带宿主依赖缝的实现体（environment 非 nil 时查询/写原语/轮询全走注入）。
    func moveWindowToFrameViaYabai(
        windowID: UInt32,
        frame: CGRect,
        op: String,
        stage: String,
        sourceVisibleFrame: CGRect?,
        environment: YabaiMoveEnvironment?
    ) -> Bool {
        let segStart = Date()
        var axResizeWriteMs = 0
        var axResizeSendCount = 0
        var yabaiSendCount = 0
        let yabaiWindowInfo: YabaiWindowInfo?
        if let environment {
            yabaiWindowInfo = environment.queryWindow(windowID)
        } else {
            yabaiWindowInfo = spaceController.queryWindow(windowID: windowID, ignoreCache: false)
        }
        // 写前 frame 快照：顺序判定依据（查询失败走历史顺序，见 FrameConvergence.writeOrder）。
        // 2026-12-19 前移到 AX 直写分流之前：原子通道也要用写前帧判跨屏（displayID）。
        func readBounds() -> CGRect? {
            if let environment { return environment.cgWindowBounds(windowID) }
            return cgWindowBounds(for: windowID)
        }
        let preWriteBounds = readBounds()
        // ===== 原子 bounds 通道（2026-11-24，iTerm2 跨屏专属，一切分流之前）=====
        // 一次 AppleEvent 同时写位置+尺寸：单帧瞬移（探针 145 拍采样零中间态、像素精确），
        // 绕开 iTerm2 对 AX/yabai 多段写的内部动画与 pos+size 背靠背吞 position 的楔死面。
        // 必须在 MoveChannelPolicy 分流之前：yabai-blind（has-ax-reference=false）的
        // iTerm2 窗口走 AX 直写两段，而 iTerm2 对每次 AX 写都做 ~300ms 内部动画 →
        // 2026-12-19 真机回归（日志 30+ 次该路径、atomicBounds 0 条）。先试原子，
        // 不适用/不收敛才落回下方通道；本通道只加速不依赖。
        // pid 兜底：blind 窗口的 yabaiWindowInfo 可能缺失/无 pid，改由 CGWindowList
        // 实时快照解析 owner pid——原子通道的 bundle 白名单判定不依赖 yabai 可管理性。
        let yabaiPIDValue = yabaiWindowInfo?.pid.map { pid_t($0) }
        // 生产路径只做一次 liveOwnerPID 兜底（?? 为 autoclosure，yabai pid 非空时零开销）；
        // 注入路径走注入闭包（Runner E′ 锁门径）。
        let atomicPID: pid_t?
        if let environment {
            atomicPID = yabaiPIDValue ?? environment.liveOwnerPID?(windowID)
        } else {
            atomicPID = yabaiPIDValue ?? liveOwnerPID(windowID: windowID)
        }
        if attemptAtomicBoundsMove(
            windowID: windowID, frame: frame, op: op, stage: stage,
            preWriteBounds: preWriteBounds,
            yabaiPID: atomicPID,
            environment: environment,
            atomicEnvironment: environment?.atomicEnvironment) {
            return true
        }
        // AX 直写分流（2026-09-29 Terminal.app 支持拍；2026-09-30 判据升级为
        // isManageableByYabai）：yabai 全量兜底查询能列出无 AX 引用的窗（看得见），
        // 但 --move/--resize 全部失败（动不了，8064 九发全败实证）——判据必须是
        // 「持有 AX 引用可管理」。不可管理 → AX 直写通道（收敛读回语义与本函数一致）。
        // 管理窗一次 queryWindow 命中缓存 ~0ms，行为零改动。查询结果顺手复用给
        // resize 的 AX 解析（省一次 fork）。
        if MoveChannelPolicy.channel(yabaiManageable: yabaiWindowInfo?.isManageableByYabai == true) == .axDirect {
            log("[WindowManager] moveWindowToFrameViaYabai: yabai-blind window, AX direct channel", level: .info, fields: [
                "op": op, "stage": stage, "windowID": String(windowID),
                "target": QuartzRect(frame).description
            ])
            return moveWindowToFrameViaAX(
                windowID: windowID,
                frame: frame,
                op: op,
                stage: stage,
                sourceVisibleFrame: sourceVisibleFrame)
        }
        let writeOrder = FrameConvergence.writeOrder(
            currentSize: preWriteBounds?.size,
            targetSize: frame.size,
            sourceVisibleSize: sourceVisibleFrame?.size,
            currentFrame: preWriteBounds,
            sourceVisibleFrame: sourceVisibleFrame
        )
        log("[WindowManager] moveWindowToFrameViaYabai: write order", level: .debug, fields: [
            "op": op, "stage": stage, "windowID": String(windowID),
            "order": writeOrder == .resizeThenMove ? "resize_then_move" : "move_then_resize",
            "target": QuartzRect(frame).description
        ])
        // ===== 原子 bounds 通道（2026-11-24，iTerm2 跨屏专属，两段路径之前）=====
        // 一次 AppleEvent 同时写位置+尺寸：单帧瞬移（探针 145 拍采样零中间态、像素精确），
        // 绕开 iTerm2 对 AX/yabai 多段写的内部动画与 pos+size 背靠背吞 position 的楔死面。
        // 发令失败/不收敛 → 落回下方历史两段路径自愈，本通道只加速不依赖。
        if attemptAtomicBoundsMove(
            windowID: windowID, frame: frame, op: op, stage: stage,
            preWriteBounds: preWriteBounds,
            yabaiPID: yabaiWindowInfo?.pid.map({ pid_t($0) }),
            environment: environment) {
            return true
        }
        /// yabai 发令统一出口（生产走 SpaceController，注入走 environment.runYabai）。
        let sendYabai: ([String], String) -> Void = { args, operation in
            yabaiSendCount += 1
            if let environment {
                environment.runYabai(args)
            } else {
                _ = self.spaceController.runYabai(
                    arguments: args, operation: operation, operationID: op)
            }
        }
        let applyMove = {
            sendYabai(WindowFrameCommand.moveOnly(windowID: windowID, frame: frame),
                      "\(stage).move(windowID=\(windowID))")
        }
        let applyResize = {
            sendYabai(WindowFrameCommand.resizeOnly(windowID: windowID, frame: frame),
                      "\(stage).resize(windowID=\(windowID))")
        }
        // 原子合发（2026-11-21 引入 → 2026-11-23 移除）：曾把两段合成单条 yabai 消息，
        // 但它把**尺寸也交给了 yabai** —— yabai 的 set_window_frame 会用它进程内缓存的
        // 宽高写三遍，终端窗口因此被字符网格吸附（目标 640 落成 664）。真机否掉，已删。
        // 帧写入现在恒走「尺寸 AX / 位置 yabai」两段（见 FrameWriteExecutor）。
        // 段间等待逻辑在 FrameWriteExecutor.waitForPhase（Batch 3 提取，含超时告警）。
        // AX resize 通道（同屏 resize 无 fork）：窗口 AX 解析失败/属性不可写时 fallback yabai。
        // 解析顺序：yabai queryWindow(pid) → findWindowByPID（queryWindow 走流程内缓存常命中）。
        func resolveAXForResize() -> AXUIElement? {
            guard let pid = yabaiWindowInfo?.pid.map({ pid_t($0) }) else { return nil }
            if let environment { return environment.findAXWindow(pid, windowID) }
            return findWindowByPID(pid, windowID: windowID)
        }
        let axWindow = resolveAXForResize().flatMap { ax -> AXUIElement? in
            let settable = environment.map { $0.isSettable(ax, kAXSizeAttribute) }
                ?? isAttributeSettable(ax, attribute: kAXSizeAttribute)
            return settable ? ax : nil
        }
        log("[WindowManager] moveWindowToFrameViaYabai: resize channel", level: .debug, fields: [
            "op": op, "stage": stage, "windowID": String(windowID),
            "channel": axWindow != nil ? "ax" : "yabai"
        ])
        // AX size 写（同屏有效）+ CGWindowList 读回；AX 不可写时 yabai resize。
        // axResizeUnreliable：AX 写一轮读回未确认生效（写被 busy app 吞/延迟）后置位，
        // 后续补发改走 yabai——不对已证明吞写的通道反复重试（2026-09-06）。
        var axResizeUnreliable = axWindow == nil
        /// AX 尺寸通道此刻是否仍可用（每次实时求值：写一次失败即永久降级）。
        func axPreciseSizeAvailable() -> Bool { axWindow != nil && !axResizeUnreliable }
        // AX 位置通道：**已移除**（2026-11-23 真机实证）。
        //
        // 曾让 AX 直写跨屏 position，替代 yabai --move。结果：裸 AX 跨屏 position 写被
        // WindowServer 钳回源屏（+AXWrite.swift 头注早已写明「跨屏移动不走本函数」），
        // 读回失败后降级 yabai move 再挪一次 → 用户看到的「来回跳来跳去」。
        // 同屏场景下 AX position 虽可用，但跨屏是主路径，判定成本与收益不成正比，
        // 一并移除；位置**恒**走 yabai（唯一经真机验证的跨屏通道）。

        func applyResizeBestChannel() {
            if let ax = axWindow, !axResizeUnreliable {
                axResizeSendCount += 1
                let writeStart = Date()
                let axOK: Bool
                if let environment {
                    axOK = environment.resizeViaAX(frame, ax)
                } else {
                    // 与 e16de7b 逐字一致：AX 写走 resizeViaAX（内部「写 → 25ms → 读回」，
                    // 不收敛则重试一轮）。这段内部等待是**尺寸确实生效**的证据，
                    // 去掉它曾让「先小跳再到位」更明显（2026-11-23 真机实测回退）。
                    axOK = resizeViaAX(targetFrame: frame, window: ax, windowID: windowID, op: op, stage: stage)
                }
                axResizeWriteMs += elapsedMilliseconds(since: writeStart)
                if !axOK { axResizeUnreliable = true }
            } else {
                applyResize()
            }
        }
        // 段间等待 + 段二收敛验证的执行编排委托 FrameWriteExecutor（Batch 3 提取）：
        // 补发计划由 FrameConvergence 唯一事实源产出（shortfalls 判缺哪维 +
        // resendSegments 按写序定补发顺序），使 clamp 在窗口落目标屏后自愈。
        // 通道策略（2026-11-23 尺寸精度修复）：
        // - AX 精确尺寸可用 → 段一 AX resize + yabai move 背靠背（固定 25ms 节拍），
        //   尺寸不经 yabai（yabai 的 size 写对字符网格吸附的终端窗口会停在 664）；
        // - AX 不可用/已证明吞写 → yabai 单条消息合发（省 fork、零段间等待）；
        // - 合发被显式关闭 → 历史两段 + waitForPhase 轮询（兼容/夹具路径）。
        // axPreciseSize 传闭包而非快照：AX 写中途失败降级后，补发立刻改走 yabai。
        //
        // 帧写入通道（2026-11-23 收敛，回到 e16de7b）：位置恒走 yabai、尺寸优先 AX、
        // 写序自适应、段间等生效。详见 FrameWriteExecutor 头注与 FramePhase1Plan.decide。
        let executor = FrameWriteExecutor(
            deps: .init(
                read: { readBounds() },
                applyMove: applyMove,
                applyResizeAdaptive: applyResizeBestChannel,
                applyResizeRobust: applyResize,
                axPreciseSize: axPreciseSizeAvailable
            ),
            tolerance: frameTolerance,
            op: op,
            stage: stage,
            windowID: windowID,
            pollSleep: environment?.pollSleep ?? { usleep(useconds_t($0) * 1_000) }
        )
        let run = executor.run(target: frame, order: writeOrder)
        let outcome = run.outcome
        // 段级计时汇总（INFO 恒开）：下次「副→主慢」投诉可直接按 op 抽本行归因，
        // 不再需要猜测负载或加埋点重编（2026-09-06 排查教训：段内无数据干猜 5 小时）。
        log("[WindowManager] moveWindowToFrameViaYabai: segment timing", level: .info, fields: [
            "op": op, "stage": stage, "windowID": String(windowID),
            "order": writeOrder == .resizeThenMove ? "resize_then_move" : "move_then_resize",
            "phase1Ms": String(run.phase1Ms),
            "phase2ConvergeMs": String(run.phase2ConvergeMs),
            "totalMs": String(elapsedMilliseconds(since: segStart)),
            "axResizeSendCount": String(axResizeSendCount),
            "axResizeWriteMs": String(axResizeWriteMs),
            "axResizeUnreliable": String(axResizeUnreliable),
            "yabaiSendCount": String(yabaiSendCount),
            "convergeRounds": String(run.convergedRounds),
            "stallResendCount": String(run.resendCount),
            "phase1Plan": Self.phase1PlanName(run.phase1Plan),
        ])
        switch outcome {
        case .converged(let attempt, _):
            log("[WindowManager] moveWindowToFrameViaYabai: verified", level: .debug, fields: [
                "op": op, "stage": stage, "windowID": String(windowID), "attempt": String(attempt)
            ])
            return true
        case .mismatched(let attempts, let lastFrame):
            log("[WindowManager] moveWindowToFrameViaYabai: frame not converged after \(attempts) attempts", level: .warn, fields: [
                "op": op, "stage": stage, "windowID": String(windowID),
                "lastFrame": lastFrame.map { QuartzRect($0).description } ?? "nil",
                "target": QuartzRect(frame).description,
                "originDrift": lastFrame.map { String(Int(CoordinateKit.originDrift($0.origin, frame.origin))) } ?? "nil",
                "sizeDrift": lastFrame.map { String(Int(CoordinateKit.sizeDrift($0.size, frame.size))) } ?? "nil"
            ])
            return false
        case .writeFailed:
            // writeFailed 对 yabai 写不可达（防御分支）。
            return false
        }
    }

    /// 段一计划 → 日志用短名（归因「这一次为什么走 AX / 合发 / 两段轮询」）。
    static func phase1PlanName(_ plan: FramePhase1Plan) -> String {
        switch plan {
        case .yabaiPolled(let order):
            return "yabai_polled_\(order == .resizeThenMove ? "resize_then_move" : "move_then_resize")"
        }
    }

    // MARK: - iTerm2 原子 bounds 通道（2026-11-24）

    /// 跨屏门控判定（纯）：任一端 displayID 解析失败 → 判同屏（保守走历史两段路径）。
    static func isCrossDisplayTarget(currentDisplayID: UInt32?, targetDisplayID: UInt32?) -> Bool {
        guard let currentDisplayID, let targetDisplayID else { return false }
        return currentDisplayID != targetDisplayID
    }

    /// 原子 bounds 通道的门控 + 发令。返回 true = 已收敛，调用方短路返回；
    /// false = 不适用 / 未收敛，调用方继续历史两段路径（本通道只加速不依赖）。
    ///
    /// 门控序列（全场景自适应，任一不满足即静默落回，无额外可见行为）：
    /// 1. 注入环境带 attemptAtomicBounds 缝（Runner）→ 直接尝试（契约测试）；
    /// 2. 注入环境无缝且无 atomicEnvironment（历史 Runner 用例）→ 跳过（保持确定性）；
    /// 3. 注入环境带 atomicEnvironment（Runner E′）→ 直测生产门控各分支，零 fork；
    /// 4. 生产：bundle 白名单（仅 com.googlecode.iterm2，Terminal set bounds 跨屏坐标
    ///    语义破损，仓库 2026-09-04 实证）→ 跳过；
    /// 5. 生产/注入：跨屏判定（写前帧与目标帧 displayID 不同）→ 同屏不启用（AX resize
    ///    快、无 fork，网格摆放等同屏热路径不回退 osascript ~200ms）。
    func attemptAtomicBoundsMove(
        windowID: UInt32,
        frame: CGRect,
        op: String,
        stage: String,
        preWriteBounds: CGRect?,
        yabaiPID: pid_t?,
        environment: YabaiMoveEnvironment?,
        atomicEnvironment: AtomicBoundsEnvironment? = nil
    ) -> Bool {
        if let attempt = environment?.attemptAtomicBounds {
            let ok = attempt(windowID, frame)
            log("[WindowManager] atomicBounds: injected attempt", level: .info, fields: [
                "op": op, "stage": stage, "windowID": String(windowID),
                "verdict": ok ? "single_step_injected" : "miss_fallback_yabai"
            ])
            return ok
        }
        // 注入环境仅在显式提供 atomicEnvironment（或 pid 兜底缝）时直测门控；
        // 历史 Runner 用例保持「注入环境确定性」，生产 environment 恒 nil。
        let injectedGate = environment.map {
            $0.atomicEnvironment != nil || $0.liveOwnerPID != nil
        } ?? false
        guard environment == nil || injectedGate else { return false }
        // 2026-12-19 真机回归修复：yabai-blind 窗口的 yabaiWindowInfo 可能缺失 → pid
        // 由 CGWindowList 实时快照兜底；原子通道的 bundle 白名单判定不应依赖 yabai
        // 可管理性（否则 iTerm2 blind 窗口永远到不了本通道，回到 AX 直写两段动画）。
        let pid: pid_t?
        if let environment {
            pid = yabaiPID ?? environment.liveOwnerPID?(windowID)
        } else {
            pid = yabaiPID ?? liveOwnerPID(windowID: windowID)
        }
        guard let pid else { return false }
        let env = atomicEnvironment ?? Self.productionAtomicBoundsEnvironment(for: self)
        let bundleID = env.bundleIdentifier(pid)
        guard AtomicBoundsChannel.supports(bundleID: bundleID) else { return false }
        // 跨屏判定：任一端 displayID 解析失败 → 判同屏（保守走历史路径）。
        let currentDisplayID = preWriteBounds.flatMap { env.displayID($0) }
        let targetDisplayID = env.displayID(frame)
        guard let currentDisplayID, let targetDisplayID, currentDisplayID != targetDisplayID else {
            log("[WindowManager] atomicBounds: same-display, keep AX/yabai path", level: .debug, fields: [
                "op": op, "stage": stage, "windowID": String(windowID)
            ])
            return false
        }
        return moveWindowToFrameViaAtomicBounds(
            windowID: windowID, frame: frame, pid: pid, op: op, stage: stage,
            environment: atomicEnvironment)
    }

    /// iTerm2 原子 bounds 写执行：osascript 单次 fork + CGWindowList 读回收敛轮询。
    /// 语义契约见 AtomicBoundsChannel.swift 头注；收敛判据复用 FrameConvergence.shortfalls。
    func moveWindowToFrameViaAtomicBounds(
        windowID: UInt32,
        frame: CGRect,
        pid: pid_t,
        op: String,
        stage: String,
        environment: AtomicBoundsEnvironment? = nil
    ) -> Bool {
        let env = environment ?? Self.productionAtomicBoundsEnvironment(for: self)
        let script = AtomicBoundsChannel.iterm2Script(windowID: windowID, frame: frame)
        let sendStart = Date()
        let result = env.runOsascript(script)
        let sendMs = elapsedMilliseconds(since: sendStart)
        guard let result, result.exitCode == 0 else {
            log("[WindowManager] atomicBounds: osascript failed", level: .warn, fields: [
                "op": op, "stage": stage, "windowID": String(windowID),
                "pid": String(pid),
                "sendMs": String(sendMs),
                "exitCode": result.map { String($0.exitCode) } ?? "nil",
                "verdict": "send_failed_fallback_yabai"
            ])
            return false
        }
        let verifyStart = Date()
        let outcome = env.waitUntil(
            WindowSettle.frameVerifyPollIntervalMs,
            WindowSettle.atomicBoundsVerifyBudgetMs,
            { usleep(useconds_t($0) * 1_000) },
            { () -> Bool in
                guard let current = env.cgWindowBounds(windowID) else { return false }
                return FrameConvergence.shortfalls(current: current, target: frame, tolerance: self.frameTolerance).isEmpty
            }
        )
        let verifyMs = elapsedMilliseconds(since: verifyStart)
        log("[WindowManager] atomicBounds: iTerm2 single-event frame write", level: .info, fields: [
            "op": op, "stage": stage, "windowID": String(windowID),
            "target": QuartzRect(frame).description,
            "sendMs": String(sendMs), "verifyMs": String(verifyMs),
            "satisfied": String(outcome.satisfied),
            "verdict": outcome.satisfied ? "single_step" : "unconverged_fallback_yabai"
        ])
        return outcome.satisfied
    }

    /// Move a specific window to the main screen with proper space and size handling.
    ///
    /// This is the implementation method for `moveToMainScreen`, handling:
    /// 1. Space context capture (source space/display for future restore)
    /// 2. Yabai space move (for cross-display moves) or AX positioning
    /// 3. Float window (detach from yabai tiling)
    /// 4. Apply fullscreen size on main screen
    /// 5. Save toggle record for restore
    /// 6. Post-move size verification and correction
    ///
    /// ## 场景
    /// - moveToMainScreen（toggle move_to_main 分支）的实现体；hook 自动恢复等路径
    ///   也经 moveWindowToMainScreen 进入。
    ///
    /// ## 两条解析路径（P2 机制，必读）
    /// - **AX 路径**（knownWindowAX != nil）：toggle 入口已 AX 解析，直接复用；窗口仍在
    ///   副屏，size readback 跨屏阻塞（task #7 回退教训），保持 size 先（positionFirst=false）。
    /// - **yabai 路径**（knownWindowAX == nil）：先 yabai space move 到主屏 visible space
    ///   （focus=false 不切用户视角），再 resolveWindow（窗口已主屏，AX 不阻塞）。
    ///   yabai space move 是跨屏移动唯一可靠手段（SLS 无权限，memory
    ///   space_switch_regression）；apply 用 position 先 + settle，避免 size 被副屏
    ///   visibleFrame clamp（sizeDrift=372 半屏 bug）。
    ///
    /// ## 竞态/历史 bug
    /// - origFrame 必须用 space move 之前的快照（knownOrigFrame）：P2 路径 frame(of:) 在
    ///   space move 之后调用会被 yabai re-tile 污染（a049a86 副屏单窗口尺寸缩小）。
    /// - float 必须先于 apply：窗口被 yabai tiled 时 AX size write 会被 re-tile 覆盖
    ///   （实测 height 卡副屏高 707）；先 toggle float 脱离 yabai 管理再设 size。
    ///
    /// - Parameters:
    ///   - identity: Window identity (windowID, pid, bundleID, title, etc.)
    ///   - reason: Why this move is happening (manualHotkey, hookAutoRestore, etc.)
    ///   - sessionID: Optional session identifier for hook-related moves
    ///   - operationID: Unique operation identifier (auto-generated if nil)
    ///   - knownWindowAX: Pre-resolved AXUIElement to avoid redundant AX queries
    ///   - knownOrigFrame: Pre-captured original frame (avoids reading post-space-move frame in P2 yabai path)
    /// - Returns: true if move succeeded, false otherwise
    @discardableResult
    func moveWindowToMainScreen(
        identity: WindowIdentity,
        reason: WindowMoveReason,
        sessionID: String?,
        operationID: String? = nil,
        knownWindowAX: AXUIElement? = nil,
        knownOrigFrame: CGRect? = nil,
        shellEnvironment: MoveToMainShellEnvironment? = nil
    ) -> Bool {
        let op = operationID ?? makeOperationID(prefix: "move")
        let startedAt = Date()
        let env = shellEnvironment
            ?? Self.productionMoveToMainShellEnvironment(for: self, reason: reason)
        // B178 常开埋点：移窗管线（yabai fork 等待+float settle+收敛循环）同步占
        // 主线程 250ms~数秒，是打字卡顿/页面卡顿的主嫌疑——停顿看门狗归因靠它。
        env.beginSection("move.toMain", ["op": op])
        defer { env.endSection() }
        log("[WindowManager] moveWindowToMainScreen started", fields: [
            "op": op,
            "windowID": String(identity.windowID),
            "pid": String(identity.pid),
            "reason": reason.rawValue,
            "sessionID": sessionID ?? "nil"
        ])

        // B247：归因记账提前到入口——B211 把记账放在管线收尾（.moved 分支），但窗口
        // 落主屏的 CG 可见性发生在管线中途（move 原语落地后还有 settle/收敛轮询/回读
        /// 数百 ms），气泡 tick（1s 节拍）会先看到跨越；此时账本还没写 → nil 归因 →
        // skipExternalMove 静默吞掉用户拉回。真机实锤 2026-09-19 19:07 toggle-00000160：
        // 移动成功，tick 在收尾前 ~180ms 观测到跨越被吞。入口先记账（先于任何可被
        // tick 观测的位置变化），收尾 effectiveWindowID 的记账保留（覆盖 resolveWindow
        // 换 ID 的形态，同 mover 重写最新胜）。移动失败的残留记录无跨越可消费、10s
        // 过期，唯一影响是失败后 10s 内同窗外部移动被归我们——罕见且无害（该窗本来
        // 就是用户刚试图拉回的会话窗）。
        env.recordAttribution(identity.windowID)

        // B147/B148 离屏救援前置：绑定窗在不可见 space 时（AX 对离屏窗位置读写 -25205，
        // 真机实测），先聚焦带动把该窗所在 space 切到前台，等上屏后管线才能 resolve/move。
        env.rescueOffScreen(identity.windowID, op)


        // Batch 7：阶段顺序/失败短路/双路径 float 一次的执行骨架在 MoveToMainPipeline
        // （Support/，Runner 假 IO 序列断言锁定场景 A~J），本壳只做通道接线与汇总日志。
        let result = env.runPipeline(
            identity,
            op,
            knownWindowAX,
            knownOrigFrame,
            .init(
                hasAX: { self.hasAccessibilityPermission() },
                notifyAXRequired: { self.notifyAccessibilityPermissionRequired() },
                captureSpaceContext: { self.spaceController.captureSpaceContext(windowID: $0, operationID: $1) },
                visibleSpaceIndexOfMainDisplay: { self.spaceController.visibleSpaceIndex(forDisplayIndex: 1) },
                floatAndSettle: { self.floatAndSettle(windowID: $0, operationID: $1, knownWindowInfo: $2) },
                resolveWindow: { self.resolveWindow(identity: $0) },
                readAXFrame: { self.frame(of: $0) },
                queryWindow: { self.spaceController.queryWindow(windowID: $0) },
                isSettable: {
                    self.isAttributeSettable($0, attribute: kAXPositionAttribute)
                        && self.isAttributeSettable($0, attribute: kAXSizeAttribute)
                },
                mainScreen: { self.getMainScreen() },
                targetFrameFor: { self.axFrame(forVisibleFrameOf: $0) },
                targetDisplayIndexOf: { self.displayIndex(forDisplayID: self.displayID(for: $0)) },
                windowHandleOf: { self.windowHandle(for: $0) },
                visibleFrameOfYabaiDisplay: {
                    $0.flatMap { SpaceController.shared.exactNSScreen(forYabaiDisplayIndex: $0) }
                        .map { CoordinateKit.quartzVisibleFrame(of: $0) }
                },
                applyFrameDirect: { self.moveWindowToFrameViaYabai(windowID: $0, frame: $1, op: $2, stage: "move_to_main", sourceVisibleFrame: $3) },
                applyAX: { ax, frame, applyOp, axWindowID in
                    // iTerm2 跨屏原子通道（2026-12-19 回归修复）：本闭包是 ⌃Q 移主屏的
                    // 管线入口，历史在 MoveChannelPolicy 分支内分流——blind 窗口落到
                    // AX 直写两段，iTerm2 对每次 AX 写做 ~300ms 内部动画 → 转场动画。
                    // 先试原子（iTerm2 + 跨屏才启用；同屏/其他 app/失败即落回下方分支）。
                    if self.attemptAtomicBoundsMove(
                        windowID: axWindowID, frame: frame, op: applyOp, stage: "move_to_main",
                        preWriteBounds: cgWindowBounds(for: axWindowID),
                        yabaiPID: nil, environment: nil) {
                        return true
                    }
                    // yabai-blind 窗口（Terminal.app 等）：跨屏 position 写走 AX 直写通道
                    //（带 CGWindowList 读回收敛——历史 apply 两阶段写无 position 读回，
                    // AX 写异步落地慢时管线假成功、toggle 方向失同步）；管理窗保持历史
                    // 两阶段写（行为不变）。
                    if MoveChannelPolicy.channel(
                        yabaiManageable: self.spaceController.queryWindow(windowID: axWindowID, ignoreCache: false)?.isManageableByYabai == true
                    ) == .axDirect {
                        return self.moveWindowToFrameViaAX(
                            windowID: axWindowID, frame: frame, op: applyOp,
                            stage: "move_to_main", sourceVisibleFrame: nil)
                    }
                    return self.apply(frame: frame, to: ax, operationID: applyOp, stage: "move_to_main", maxAttempts: 3, windowID: axWindowID)
                },
                postCheck: { self.verifyAndCorrectPostMoveSize(windowAX: $0, windowID: $1, targetFrame: $2, origFrame: $3, mainScreen: $4, op: $5) },
                save: { self.saveToggleRecordForMainMove(identity: $0, windowID: $1, origFrame: $2, spaceContext: $3, targetFrame: $4, targetDisplayIndex: $5, reason: reason, sessionID: sessionID, op: $6) }
            )
        )
        let timings = result.timings

        switch result.outcome {
        case .failed(let stage):
            // 失败日志已由管线在各 guard 现场输出（stage 锚点与日志文本一一对应）。
            // B193 残窗防护：不收敛的移动绝不能把窗留在中间态（真机实锤
            // move-00000824：目标 1646x1079，读回 263x216，窗以错乱尺寸滞留屏幕）。
            // 凡管线已动过窗，回写移动前原帧——宁可没移动，不可留残窗。
            if case .rollback(let rollbackFrame) = MoveRollbackPlan.decide(
                movedOK: false, didModifyWindow: result.didModifyWindow, origFrame: result.origFrame) {
                let rollbackID = result.windowID ?? identity.windowID
                let rolledBack = env.rollbackMove(rollbackID, rollbackFrame, op)
                log("[WindowManager] moveWindowToMainScreen rollback", level: rolledBack ? .info : .error, fields: [
                    "op": op,
                    "failedStage": stage,
                    "windowID": String(rollbackID),
                    "rollbackFrame": QuartzRect(rollbackFrame).description,
                    "rolledBack": String(rolledBack)
                ])
                // B194：回滚是罕见且重大的事件（=收敛管线出了问题），计数 + 立即落
                // 快照（不等 300s 周期），--diagnose 窗口迁移健康段直接可读。
                env.recordPerf(rolledBack ? "move.rollback.ok" : "move.rollback.failed")
                env.writeSnapshot("rollback")
            }
            return false
        case .alreadyOnMain:
            return true
        case .moved(let effectiveWindowID):
            // B211：到达主屏归因记账——气泡 tick 到达检测只认 hook 拉回（agent 召唤），
            // 用户 ⌃Q 摆位/外部移动不再误弹。本函数可能在 WindowWorkExecutor 后台线程
            // 运行，账本自身带锁。alreadyOnMain 无跨越，不记账。
            env.recordAttribution(effectiveWindowID)
            log("[WindowManager] moveWindowToMainScreen finished", fields: [
                "op": op,
                "windowID": String(effectiveWindowID),
                "durationMs": String(elapsedMilliseconds(since: startedAt)),
                "floatMs": String(timings.floatMs),
                "applyMs": String(timings.applyMs),
                "postMoveCheckMs": String(timings.postMoveCheckMs),
                "saveMs": String(timings.saveMs),
                "p2SpaceMoveMs": String(timings.p2SpaceMoveMs),
                // P-INST-3: 内部子阶段，解释 durationMs - floatMs - applyMs - postMoveCheckMs - saveMs - p2SpaceMoveMs 的差值。
                "captureSpaceContextMs": String(timings.captureSpaceContextMs),
                "visibleSpaceIndexMs": String(timings.visibleSpaceIndexMs),
                "resolveWindowMs": String(timings.resolveWindowMs),
                "frameReadMs": String(timings.frameReadMs),
                "queryWindowMs": String(timings.queryWindowMs),
                "settableCheckMs": String(timings.settableCheckMs)
            ])
            return true
        }
    }
}

// MARK: - B147/B148 离屏救援（remote Stop 拉主屏的前置通道）

extension WindowManager {

    /// CG on-screen 判定（离屏窗在 kCGWindowListOptionOnScreenOnly 中缺席）。
    private func isWindowOnScreenCG(_ windowID: UInt32) -> Bool {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.contains { w in
            (w["kCGWindowNumber"] as? NSNumber).map { UInt32(truncating: $0) } == windowID
        }
    }

    /// 离屏救援：绑定窗在不可见 space 时，先聚焦带动把该窗所在 space 切到前台
    /// （minimap live 切换同款通道），轮询等上屏后再交还管线正常 resolve/move。
    /// 全程失败静默——管线按原路径处置并如实汇报，不误伤用户桌面。
    func rescueOffScreenWindowIfNeeded(windowID: UInt32, op: String) {
        if isWindowOnScreenCG(windowID) { return }
        guard let info = spaceController.queryWindow(windowID: windowID, ignoreCache: true),
              let space = info.space, space > 0 else {
            log("[WindowManager] off-screen rescue: yabai space unknown", level: .info, fields: [
                "windowID": String(windowID), "op": op
            ])
            return
        }
        log("[WindowManager] off-screen rescue: switching display to window's space", level: .info, fields: [
            "windowID": String(windowID), "space": String(space), "op": op
        ])
        _ = spaceController.switchToSpace(space, operationID: op)
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            if isWindowOnScreenCG(windowID) {
                log("[WindowManager] off-screen rescue: window on-screen", level: .info, fields: [
                    "windowID": String(windowID), "space": String(space), "op": op
                ])
                return
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        log("[WindowManager] off-screen rescue: window still off-screen after switch", level: .warn, fields: [
            "windowID": String(windowID), "space": String(space), "op": op
        ])
    }

    /// 救援判定（纯）：窗不在屏 && yabai space 已知 → 需要救援。
    /// （离屏=AX 不可见；space 未知=无法定位目标，不盲切。）
    static func needsSpaceRescue(isOnScreen: Bool, yabaiSpace: Int?) -> Bool {
        !isOnScreen && yabaiSpace != nil
    }
}

