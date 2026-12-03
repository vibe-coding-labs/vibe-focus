import AppKit
import Foundation

// MARK: - Toggle 路径实现层
// toggle 决策（+Toggle.swift）落到两个具体动作：卡死窗口解堵（副屏）与移主屏最大化。
// restore 路径实现在 +Restore.swift，决策逻辑在 +Toggle+Decision.swift。
// B191：@MainActor 摘除——体内只有 AX/CG/yabai/NSWorkspace 快照读，无主线程专属
// 依赖；调用者 performToggleCore 已下放 WindowWorkExecutor（B191）。

/// toggle 路由三个动作的宿主依赖缝（2026-11-19 覆盖率补齐）：前台窗解析、
/// yabai 查询、屏/可视区映射、float 脱管、frame 直写、AX 权限、身份捕获、
/// 记录落账与回滚计数全可注入。默认 nil → 生产真实实现；Runner 注入假实现
/// 直测三分支编排（零真实窗口移动、零 AX 写入、零文件快照）。
struct ToggleRoutesEnvironment {
    var screens: () -> [NSScreen]
    var frontmostPID: () -> pid_t?
    var focusedWindow: (pid_t) -> AXUIElement?
    var windowHandle: (AXUIElement) -> UInt32?
    var queryWindow: (UInt32) -> YabaiWindowInfo?
    var querySpaces: () -> [YabaiSpaceInfo]
    var nsScreen: (Int) -> NSScreen?
    var cgWindowBounds: (UInt32) -> CGRect?
    var floatAndSettle: (UInt32, String, YabaiWindowInfo?) -> Void
    var moveFrame: (UInt32, CGRect, String, String, CGRect?) -> Bool
    var mainScreen: () -> NSScreen?
    var quartzVisibleFrame: (NSScreen) -> CGRect
    var hasAccessibilityPermission: () -> Bool
    var notifyPermission: () -> Void
    var captureIdentity: () -> WindowIdentity?
    var moveToMainPipeline: (WindowIdentity, AXUIElement?, CGRect?) -> Bool
    var focusWindow: (UInt32) -> Bool
    var captureSpaceContext: (UInt32, String) -> SpaceContext
    var saveSingleDisplayRecord: (WindowIdentity, UInt32, CGRect, SpaceContext, CGRect, Int?) -> Void
    var displayIDForScreen: (NSScreen) -> UInt32?
    var displayIndexOfDisplayID: (UInt32?) -> Int?
    var recordPerf: (String, Double) -> Void
    var writePerfSnapshot: (String) -> Void
}

extension WindowManager {

    /// 生产依赖组装：全部走既有真实实现（行为与缝引入前逐行等价）。
    /// `operationID` 参与 move_to_main 管线与单屏记录落账，调用方传入本次 op。
    static func productionRoutesEnvironment(
        for manager: WindowManager,
        operationID: String
    ) -> ToggleRoutesEnvironment {
        ToggleRoutesEnvironment(
            screens: { NSScreen.screens },
            frontmostPID: { NSWorkspace.shared.frontmostApplication?.processIdentifier },
            focusedWindow: { manager.focusedWindow(for: $0) },
            windowHandle: { manager.windowHandle(for: $0) },
            queryWindow: { SpaceController.shared.queryWindow(windowID: $0) },
            // B377 提缝审计契约注记：nil 收敛 [] 使「查询失败」与「无 space」经此缝
            // 不可区分——当前唯一消费者 ToggleFocusBranching.stuckTargetYabaiDisplay
            // 对两态同返回 nil 故等价；未来消费者若需区分 nil/空，须改缝形状
            // （不可直接消费本 env 的 querySpaces 结果判失败）。
            querySpaces: { SpaceController.shared.querySpaces() ?? [] },
            nsScreen: { SpaceController.shared.exactNSScreen(forYabaiDisplayIndex: $0) },
            cgWindowBounds: { cgWindowBounds(for: $0) },
            floatAndSettle: { windowID, op, info in
                _ = manager.floatAndSettle(
                    windowID: windowID, operationID: op, knownWindowInfo: info)
            },
            moveFrame: { windowID, frame, op, stage, sourceVisibleFrame in
                manager.moveWindowToFrameViaYabai(
                    windowID: windowID, frame: frame, op: op, stage: stage,
                    sourceVisibleFrame: sourceVisibleFrame)
            },
            mainScreen: { manager.getMainScreen() },
            quartzVisibleFrame: { CoordinateKit.quartzVisibleFrame(of: $0) },
            hasAccessibilityPermission: { manager.hasAccessibilityPermission() },
            notifyPermission: { manager.notifyAccessibilityPermissionRequired() },
            captureIdentity: { manager.captureFocusedWindowIdentity() },
            moveToMainPipeline: { identity, ax, orig in
                manager.moveWindowToMainScreen(
                    identity: identity, reason: .manualHotkey, sessionID: nil,
                    operationID: operationID, knownWindowAX: ax, knownOrigFrame: orig)
            },
            focusWindow: { manager.focusWindowByCGWindowID($0) },
            captureSpaceContext: {
                SpaceController.shared.captureSpaceContext(windowID: $0, operationID: $1)
            },
            saveSingleDisplayRecord: {
                identity, windowID, origFrame, ctx, targetFrame, targetDisplayIndex in
                _ = manager.saveToggleRecordForMainMove(
                    identity: identity, windowID: windowID, origFrame: origFrame,
                    spaceContext: ctx, targetFrame: targetFrame,
                    targetDisplayIndex: targetDisplayIndex,
                    reason: .manualHotkey, sessionID: nil, op: operationID,
                    singleDisplay: true)
            },
            displayIDForScreen: { manager.displayID(for: $0) },
            displayIndexOfDisplayID: { manager.displayIndex(forDisplayID: $0) },
            recordPerf: { PerfMonitor.shared.record($0, durationMs: $1) },
            writePerfSnapshot: { PerfMonitor.shared.writeSnapshot(reason: $0) }
        )
    }

    /// 卡死解堵：窗口在主屏但没有有效 toggle record（上一轮 restore 已消费）时，
    /// 把它移到副屏，让 toggle 循环恢复"主↔副"交替。
    ///
    /// ## 场景
    /// - 仅 `toggle(operationID:triggerSource:)` 的 stuck 分支调用；
    /// - windowID 传 toggle 入口已解析的 resolution.windowID（此前自行 AX 重解析，
    ///   是 toggle 内重复焦点解析的已知优化点，2026-09-01 迁移；nil 时保留 AX 兜底）。
    ///
    /// ## 移动机制（2026-09-01 从 `window --space` 迁移）
    /// 原 yabai `window --space` 在 v7 float 布局下静默失效（exit 0 但窗口不动，
    /// Tests/AXMoveValidation.swift T3 断言实测），stuck 解堵全部落空且无感知。
    /// 现改用与 restore/move_to_main 相同的已验证路径：float 脱管 → settle 等 yabai
    /// 默认重摆 → `--move abs`/`--resize abs` 直写副屏 visibleFrame（窗口归属跟随
    /// 物理位置切 display），moveWindowToFrameViaYabai 内置写后读回闭环验证。
    ///
    /// ## 竞态/历史 bug（必读）
    /// 原实现曾把 NSScreen screenArrayIndex（0-based）当 yabai display index（1-based）
    /// 用，副屏被当成主屏导致 stuck 死循环（toggle-00000138）。现目标屏只用于取
    /// frame，索引换算集中在 CoordinateKit.nsScreen(forYabaiDisplayIndex:)。
    func moveStuckWindowToSecondaryScreen(operationID: String, triggerSource: String, windowID knownWindowID: UInt32? = nil, environment: ToggleRoutesEnvironment? = nil) {
        let env = environment ?? Self.productionRoutesEnvironment(for: self, operationID: operationID)
        // P-INST-10: stuck 路径总耗时（defer 汇总，所有 return 路径）+ AX lookup 耗时。
        #if PERF_INSTRUMENT
        let stuckStart = Date()
        defer {
            log("[WindowManager] moveStuckWindowToSecondaryScreen finished", fields: [
                "op": operationID, "stuckMs": String(elapsedMilliseconds(since: stuckStart))
            ])
        }
        #endif
        let axLookupStart = Date()
        let axResolvedID: UInt32?
        if let knownWindowID {
            axResolvedID = knownWindowID
        } else {
            axResolvedID = env.frontmostPID()
                .flatMap { env.focusedWindow($0) }
                .flatMap { env.windowHandle($0) }
        }
        let axLookupMs = elapsedMilliseconds(since: axLookupStart)
        guard let windowID = axResolvedID else {
            log("[WindowManager] moveStuckWindowToSecondaryScreen: no focused window", level: .warn, fields: [
                "op": operationID, "axLookupMs": String(axLookupMs)
            ])
            return
        }

        let queryStart = Date()
        let windowInfo: YabaiWindowInfo? = env.queryWindow(windowID)
        let spaces = env.querySpaces()
        let queryMs = elapsedMilliseconds(since: queryStart)

        // 目标屏：与当前 display 不同且有可见 space 的 display → NSScreen；
        // yabai display 映射不到 NSScreen 时回退第一个非主屏。
        let currentDisplay = windowInfo?.display
        // B234 提纯：选择谓词落 ToggleFocusBranching 纯内核（Runner 穷尽锁定），此处只消费。
        let targetYabaiDisplay = ToggleFocusBranching.stuckTargetYabaiDisplay(currentDisplay: currentDisplay, spaces: spaces)
        let mappedScreen: NSScreen? = targetYabaiDisplay.flatMap { env.nsScreen($0) }
        let fallbackScreen = env.screens().first(where: { $0.frame.origin != .zero })
        guard let targetScreen = mappedScreen ?? fallbackScreen else {
            log("[WindowManager] moveStuckWindowToSecondaryScreen: no secondary screen", level: .warn, fields: [
                "op": operationID, "windowID": String(windowID)
            ])
            return
        }

        // float 脱管 + settle（等 yabai 默认重摆落定）→ frame 直写（闭环验证内置）。
        // 序列唯一出口 FloatSettle（Batch 6 收敛）：已 float 零等待（skippedNoOp 无
        // 重摆），真 toggle 时等稳定代等固定；查询缓存失效随原语恒清。
        // B193 残窗防护基准：float/移动前的原帧快照（失败回滚用）。
        let origFrameBeforeMove = env.cgWindowBounds(windowID)
        let moveStart = Date()
        env.floatAndSettle(windowID, operationID, windowInfo)
        // 2026-09-06 尺寸保真修复：解堵 = 把卡住的窗口挪去副屏，**保持窗口当前尺寸**
        // （位置放副屏可视区原点、整框向内夹紧；窗口大于副屏可视区时才收窄）。
        // 旧实现目标 = 副屏整屏可视区（3440x1440），任何窗口一解堵就被放大成
        // 整屏——用户主诉「移动窗口连尺寸都搞错了」的直接来源（观测堆栈+E2E 复现：
        // 系统设置抢焦点后 toggle 误入 stuck 路由，普通窗口被撑满整副屏）。
        let visibleFrameOf: (NSScreen) -> CGRect = { env.quartzVisibleFrame($0) }
        let secondaryVisible = visibleFrameOf(targetScreen)
        let currentBoundsAfterFloat = env.cgWindowBounds(windowID)
        let targetFrame = CoordinateKit.clampFrame(
            currentBoundsAfterFloat ?? secondaryVisible,
            into: secondaryVisible
        )
        let mainScreenForSource = env.mainScreen()
        // 源屏=主屏（stuck 窗口必在主屏）；尺寸保持后目标 ≤ 当前尺寸（缩小序），
        // 此参数仅供判定兜底 + 缩小序源屏先行判定。
        let moved = env.moveFrame(
            windowID, targetFrame, operationID, "move_to_secondary_stuck",
            visibleFrameOf(mainScreenForSource ?? targetScreen))
        let moveMs = elapsedMilliseconds(since: moveStart)
        log(
            "[WindowManager] moveStuckWindowToSecondaryScreen: frame move",
            level: moved ? .info : .error,
            fields: [
                "op": operationID,
                "windowID": String(windowID),
                "currentDisplay": String(currentDisplay ?? 0),
                "targetScreen": String(describing: targetScreen.localizedName),
                "targetFrame": QuartzRect(targetFrame).description,
                "moved": String(moved),
                "queryMs": String(queryMs),
                "moveMs": String(moveMs)
            ]
        )
        // B193 残窗防护：stuck 移动失败同样回滚原帧（宁可没解堵，不可留残窗）。
        if case .rollback(let rollbackFrame) = MoveRollbackPlan.decide(
            movedOK: moved, didModifyWindow: true, origFrame: origFrameBeforeMove) {
            let rolledBack = env.moveFrame(
                windowID, rollbackFrame, operationID, "move_to_secondary_rollback", nil)
            log("[WindowManager] moveStuck rollback", level: rolledBack ? .info : .error, fields: [
                "op": operationID,
                "windowID": String(windowID),
                "rollbackFrame": QuartzRect(rollbackFrame).description,
                "rolledBack": String(rolledBack)
            ])
            // B194：同 move_to_main 回滚——计数 + 即时落快照。
            let metric = rolledBack ? "move.rollback.ok" : "move.rollback.failed"
            env.recordPerf(metric, 0)
            env.writePerfSnapshot("rollback")
        }
    }

    /// Move the currently focused window to the main screen maximized.
    ///
    /// This is the "move to main" half of the toggle operation. The window is:
    /// 1. Moved to the main screen's visible space (via yabai or AX)
    /// 2. Set to floating (detached from yabai tiling)
    /// 3. Resized to fill the main screen
    /// 4. A toggle record is saved for future restore
    ///
    /// ## 场景
    /// - toggle 的 move_to_main 分支调用（传入入口预解析的 identity/AX/frame）；
    /// - 也是公开入口（默认参数完整），可独立于 toggle 使用。
    ///
    /// ## 竞态/历史 bug
    /// - knownOrigFrame 必须是 yabai space move **之前**的 frame 快照：move 之后 AX frame
    ///   已变成主屏新值，用它当还原基准会把"最大化后的 frame"记成原始位置（a049a86
    ///   副屏单窗口 toggle 后尺寸缩小的同源问题）。
    /// - focus 用 Carbon AX（raise + kAXFocused）而非 yabai window --focus：后者会切到
    ///   窗口的 yabai space 触发动画（实测 306ms，toggle-00000310）。
    ///
    /// - Parameters:
    ///   - operationID: Unique identifier (auto-generated if nil)
    ///   - triggerSource: Origin of the move (hotkey, hook, etc.)
    ///   - knownIdentity: Pre-resolved window identity (avoids redundant AX queries)
    ///   - knownWindowAX: Pre-resolved AXUIElement (avoids redundant AX queries)
    ///   - knownOrigFrame: Pre-captured original frame (avoids reading post-space-move frame)
    func moveToMainScreen(operationID: String? = nil, triggerSource: String = "unknown", knownIdentity: WindowIdentity? = nil, knownWindowAX: AXUIElement? = nil, knownOrigFrame: CGRect? = nil, environment: ToggleRoutesEnvironment? = nil) {
        let op = operationID ?? makeOperationID(prefix: "move")
        let env = environment ?? Self.productionRoutesEnvironment(for: self, operationID: op)
        let startedAt = Date()
        log(
            "[WindowManager] move_to_main started",
            fields: [
                "op": op,
                "source": triggerSource
            ]
        )

        if !env.hasAccessibilityPermission() {
            log(
                "[WindowManager] move_to_main failed: accessibility denied",
                level: .warn,
                fields: [
                    "op": op
                ]
            )
            CrashContextRecorder.shared.record("move_to_main_ax_denied op=\(op)")
            logDiagnostics("ax_trusted_false_move")
            env.notifyPermission()
            return
        }
        // 复用 toggle 入口已解析的 identity（knownIdentity），省 captureFocusedWindowIdentity 的 4 个 AX
        // 调用（focusedWindow + windowHandle + windowNumber + title），副屏窗口时全阻塞。
        let resolvedIdentity: WindowIdentity? = knownIdentity ?? env.captureIdentity()
        guard let identity = resolvedIdentity else {
            log(
                "[WindowManager] move_to_main failed: focused window identity missing",
                level: .error,
                fields: [
                    "op": op
                ]
            )
            CrashContextRecorder.shared.record("move_to_main_failed_identity_missing op=\(op)")
            return
        }
        let moved = env.moveToMainPipeline(identity, knownWindowAX, knownOrigFrame)
        MoveCooldownRegistry.shared.clearCooldown(windowID: identity.windowID)
        if moved {
            // P-INST-4: focusMs 诊断 move_to_main 结尾的 AX raise+focus 隐藏开销（内部含 findWindowByPID
            // AX 查找 + CGWindowListCopyWindowInfo 全扫，主屏窗口应 <20ms，若高说明跨屏阻塞未消除）。
            let focusStart = Date()
            let focusOK = env.focusWindow(identity.windowID)
            let focusMs = elapsedMilliseconds(since: focusStart)
            log(
                "MOVED AND MAXIMIZED ON TARGET SCREEN",
                fields: [
                    "op": op,
                    "durationMs": String(elapsedMilliseconds(since: startedAt)),
                    "focusMs": String(focusMs),
                    "focusOK": String(focusOK)
                ]
            )
        } else {
            log(
                "MOVE FAILED",
                level: .error,
                fields: [
                    "op": op,
                    "durationMs": String(elapsedMilliseconds(since: startedAt))
                ]
            )
            CrashContextRecorder.shared.record("move_to_main_failed op=\(op)")
        }
    }

    /// 单屏机 ⌃Q：聚焦窗同屏最大化（网格中选中的窗充满主屏可视区）+ 落单屏 toggle 记录。
    ///
    /// ## 场景
    /// - 仅 toggle 的 .singleDisplayMaximize 分支调用（displayCount ≤ 1 且无有效
    ///   toggle record）。双屏语义里这一格是 stuck 解堵移副屏——单屏无处可去，
    ///   历史行为是纯 no-op（找不到副屏 warn 后 return）；新语义与双屏「拉上⇄
    ///   送回」节奏对齐：⌃Q 最大化 ↔ ⌃Q 回退原尺寸（原网格单元帧）。
    ///
    /// ## 与 moveWindowToMainScreen 管线的关系
    /// 不复用 MoveToMainPipeline：窗口已在主屏，管线判 .alreadyOnMain 短路，
    /// 既不最大化也不落记录。本函数是 stuck 路径的同屏镜像——同一套原语
    /// （float 脱管 → frame 直写内置读回收敛 → 记录落账），几何上只是目标帧
    /// 从副屏可视区换成主屏可视区。
    ///
    /// ## 竞态/时序约束
    /// - origFrame 必须 float 脱管**前**快照（float 触发 yabai 默认重摆会改帧，
    ///   与 moveToMain 的 knownOrigFrame 前置约束同源，a049a86 教训）；
    /// - spaceContext 同理 float 前采集（restore 源 space 预切回消费）；
    /// - 记录走 save(singleDisplay: true) 绕行 orig-on-main 拒收门（单屏常态）。
    func maximizeFocusedWindowOnSingleDisplay(
        operationID: String? = nil,
        triggerSource: String = "unknown",
        knownIdentity: WindowIdentity? = nil,
        knownOrigFrame: CGRect? = nil,
        environment: ToggleRoutesEnvironment? = nil
    ) {
        let op = operationID ?? makeOperationID(prefix: "max")
        let env = environment ?? Self.productionRoutesEnvironment(for: self, operationID: op)
        let startedAt = Date()
        log(
            "[WindowManager] single_display_maximize started",
            fields: [
                "op": op,
                "source": triggerSource
            ]
        )

        guard env.hasAccessibilityPermission() else {
            log(
                "[WindowManager] single_display_maximize failed: accessibility denied",
                level: .warn,
                fields: ["op": op]
            )
            CrashContextRecorder.shared.record("single_display_maximize_ax_denied op=\(op)")
            logDiagnostics("ax_trusted_false_single_display_maximize")
            env.notifyPermission()
            return
        }
        let resolvedIdentity: WindowIdentity? = knownIdentity ?? env.captureIdentity()
        guard let identity = resolvedIdentity else {
            log(
                "[WindowManager] single_display_maximize failed: focused window identity missing",
                level: .error,
                fields: ["op": op]
            )
            CrashContextRecorder.shared.record("single_display_maximize_failed_identity_missing op=\(op)")
            return
        }
        let windowID = identity.windowID

        // float 脱管前的原帧快照（restore 目标=原网格单元帧）；两来源都拿不到时
        // 宁可不动——没有 orig 的最大化不可回退，等于把用户的网格布局毁掉。
        let liveBounds = env.cgWindowBounds(windowID)
        guard let origFrame = knownOrigFrame ?? liveBounds else {
            log(
                "[WindowManager] single_display_maximize failed: cannot snapshot original frame",
                level: .error,
                fields: ["op": op, "windowID": String(windowID)]
            )
            return
        }
        let spaceContext = env.captureSpaceContext(windowID, op)

        let mainScreen = env.mainScreen()
        guard let mainScreen else {
            log(
                "[WindowManager] single_display_maximize failed: no main screen",
                level: .error,
                fields: ["op": op, "windowID": String(windowID)]
            )
            return
        }
        let targetFrame = env.quartzVisibleFrame(mainScreen)

        // 源屏可视区（单屏下=主屏自己）：与 move_to_main 管线 P2 同源，供写序判定。
        let windowInfo = env.queryWindow(windowID)
        let sourceScreen = windowInfo?.display.flatMap { env.nsScreen($0) }
        let sourceVisibleFrame = sourceScreen.map { env.quartzVisibleFrame($0) }

        env.floatAndSettle(windowID, op, windowInfo)
        let moveStart = Date()
        let moved = env.moveFrame(
            windowID, targetFrame, op, "single_display_maximize", sourceVisibleFrame)
        let moveMs = elapsedMilliseconds(since: moveStart)
        log(
            "[WindowManager] single_display_maximize: frame move",
            level: moved ? .info : .error,
            fields: [
                "op": op,
                "windowID": String(windowID),
                "origFrame": QuartzRect(origFrame).description,
                "targetFrame": QuartzRect(targetFrame).description,
                "moved": String(moved),
                "moveMs": String(moveMs)
            ]
        )

        if moved {
            // B193 残窗防护同款：写失败不动记录（recordKept 语义）——只有真实
            // 最大化成功才落单屏记录，restore 才有可信的回退目标。
            let screenDisplayID = env.displayIDForScreen(mainScreen)
            env.saveSingleDisplayRecord(
                identity, windowID, origFrame, spaceContext, targetFrame,
                env.displayIndexOfDisplayID(screenDisplayID))
        }
        MoveCooldownRegistry.shared.clearCooldown(windowID: windowID)
        if moved {
            let focusOK = env.focusWindow(windowID)
            log(
                "SINGLE DISPLAY MAXIMIZED",
                fields: [
                    "op": op,
                    "durationMs": String(elapsedMilliseconds(since: startedAt)),
                    "focusOK": String(focusOK)
                ]
            )
        } else {
            log(
                "SINGLE DISPLAY MAXIMIZE FAILED",
                level: .error,
                fields: [
                    "op": op,
                    "durationMs": String(elapsedMilliseconds(since: startedAt))
                ]
            )
        }
    }
}
