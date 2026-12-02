import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerOverlayScreenChangeTests.swift
// 靶：ScreenOverlayManager 的事件驱动臂（B370）——
// 1) init 崩溃循环熔断：previousCrashFatalAt 在 60s 窗口内 → crashLoopSuppressed 置位；
// 2) handleScreenChange 直接调用：debounce work item 清 cachedDisplayIndices 后按
//    enabled/crash-loop 门分流；启用臂让 updateOverlaysInPlace 被输入气泡抑制短路，
//    仍走 finished 收尾；
// 3) schedulePostToggleRefresh：连续两次调度取消前一个，0.3s 后只落到一次
//    triggerForceRefresh（广播一次）。
// 全程 startTimerAutomatically:false（不起 Timer/不注册信号与 observer）；输入气泡抑制
// 或 crashLoopSuppressed 保证 showOverlays/updateOverlaysInPlace 短路——零窗口创建。

extension RunnerHarness {
    func runOverlayScreenChangeTests() {
        final class Counter: @unchecked Sendable {
            var value = 0
        }
        func pump(until condition: () -> Bool, timeout: TimeInterval = 3) {
            let deadline = Date().addingTimeInterval(timeout)
            while Date() < deadline {
                if condition() { return }
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
        }
        func cancelScheduled(_ om: ScreenOverlayManager) {
            om.pendingPreferenceSaveWorkItem?.cancel()
            om.pendingPreferenceSaveWorkItem = nil
            om.pendingPreferenceRefreshWorkItem?.cancel()
            om.pendingPreferenceRefreshWorkItem = nil
            om.pendingScreenChangeWorkItem?.cancel()
            om.pendingScreenChangeWorkItem = nil
            om.pendingPostToggleRefreshWorkItem?.cancel()
            om.pendingPostToggleRefreshWorkItem = nil
        }

        // A. init 崩溃循环熔断：注入 60s 内的致命信号时间，构造期即置位并打 error 日志。
        //    测后立即还原，避免污染同进程后续用例。
        let recorder = CrashContextRecorder.shared
        let savedFatalAt = recorder.previousCrashFatalAt
        recorder.previousCrashFatalAt = Date()
        let crashLoopOM = ScreenOverlayManager(startTimerAutomatically: false)
        recorder.previousCrashFatalAt = savedFatalAt
        check("overlayScreenChange A1: 60s 内致命信号 → 构造期 crashLoopSuppressed 置位",
              crashLoopOM.crashLoopSuppressed)

        // B. handleScreenChange 禁用臂：work item 先清 display 缓存，再被 enabled 门挡下。
        let disabledOM = ScreenOverlayManager(startTimerAutomatically: false)
        var prefs = disabledOM.preferences
        prefs.isEnabled = false
        disabledOM.preferences = prefs
        disabledOM.crashLoopSuppressed = false
        disabledOM.cachedDisplayIndices[UUID()] = 7
        cancelScheduled(disabledOM)
        disabledOM.handleScreenChange()
        pump(until: { disabledOM.cachedDisplayIndices.isEmpty }, timeout: 2.0)
        check("overlayScreenChange B1: 禁用态清 display 缓存后早退，零窗口",
              disabledOM.cachedDisplayIndices.isEmpty && disabledOM.overlayWindows.isEmpty)

        // C. handleScreenChange 启用臂：气泡抑制让 updateOverlaysInPlace 走 no-op 早退，
        //    work item 继续执行 finished 收尾（guard 通过路径），仍零窗口。
        let enabledOM = ScreenOverlayManager(startTimerAutomatically: false)
        enabledOM.setOverlaysSuppressedForInputBubble(true)
        prefs = enabledOM.preferences
        prefs.isEnabled = true
        enabledOM.preferences = prefs
        enabledOM.crashLoopSuppressed = false
        enabledOM.cachedDisplayIndices[UUID()] = 9
        cancelScheduled(enabledOM)
        enabledOM.handleScreenChange()
        pump(until: { enabledOM.cachedDisplayIndices.isEmpty }, timeout: 2.0)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        check("overlayScreenChange C1: 启用态清缓存且气泡抑制下零窗口",
              enabledOM.cachedDisplayIndices.isEmpty && enabledOM.overlayWindows.isEmpty)

        // D. schedulePostToggleRefresh：连发两次只保留后一个 work item，0.3s 后触发一次
        //    triggerForceRefresh；熔断置位使刷新落地路径不创建窗口。
        let toggleOM = ScreenOverlayManager(startTimerAutomatically: false)
        prefs = toggleOM.preferences
        prefs.isEnabled = true
        toggleOM.preferences = prefs
        toggleOM.crashLoopSuppressed = true
        cancelScheduled(toggleOM)
        let before = toggleOM.lastForceRefreshTriggerAt
        let broadcasts = Counter()
        let token = NotificationCenter.default.addObserver(
            forName: .vibefocusSpaceStateMayHaveChanged, object: nil, queue: nil
        ) { _ in broadcasts.value += 1 }
        toggleOM.schedulePostToggleRefresh(reason: "ut-post-toggle")
        toggleOM.schedulePostToggleRefresh(reason: "ut-post-toggle")
        pump(until: { toggleOM.lastForceRefreshTriggerAt > before }, timeout: 2.0)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        NotificationCenter.default.removeObserver(token)
        cancelScheduled(toggleOM)
        check("overlayScreenChange D1: debounce 合并后仍触发 force refresh",
              toggleOM.lastForceRefreshTriggerAt > before)
        check("overlayScreenChange D2: 合并只广播一次，零窗口",
              broadcasts.value == 1 && toggleOM.overlayWindows.isEmpty)
    }
}
