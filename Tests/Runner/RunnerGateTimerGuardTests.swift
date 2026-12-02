import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerGateTimerGuardTests.swift
// B350：两条「闸门/定时器」早退臂直测：
// ①HotKeyManager.triggerToggleIfNeeded：isToggleInFlight=true 且持有时长未超预算
//   → skipInFlight 早退，不派发 toggle Task、不复位闸门、不改完成时间戳；
// ②ScreenOverlayManager.startRefreshTimer：崩溃循环抑制 / 自动刷新挂起两臂
//   → 不创建 Timer（零 WindowServer 交互、零 overlay 窗口）。
// 现场属性全部保存并还原；不触发任何真实 toggle/窗口动作。

extension RunnerHarness {
    func runHotKeyGateArmTests() {
        let hk = HotKeyManager.shared
        let savedInFlight = hk.isToggleInFlight
        let savedTriggeredAt = hk.lastToggleTriggeredAt
        let savedCompletedAt = hk.lastToggleCompletedAt
        defer {
            hk.isToggleInFlight = savedInFlight
            hk.lastToggleTriggeredAt = savedTriggeredAt
            hk.lastToggleCompletedAt = savedCompletedAt
        }

        // 闸门持有中且刚触发（远未超预算）→ skipInFlight 早退。
        hk.isToggleInFlight = true
        hk.lastToggleTriggeredAt = Date()
        hk.lastToggleCompletedAt = .distantPast
        hk.triggerToggleIfNeeded(source: "b350-test")
        check("hotkeyGate: 在飞闸门拦截且不复位不记完成",
              hk.isToggleInFlight == true
                  && hk.lastToggleCompletedAt == .distantPast)
    }

    func runOverlayTimerGuardTests() {
        let om = ScreenOverlayManager(startTimerAutomatically: false)
        let savedSuppressed = om.crashLoopSuppressed
        let savedSuspended = om.automaticRefreshSuspended
        defer {
            om.refreshTimer?.invalidate()
            om.refreshTimer = nil
            om.crashLoopSuppressed = savedSuppressed
            om.automaticRefreshSuspended = savedSuspended
        }

        om.crashLoopSuppressed = true
        om.automaticRefreshSuspended = false
        om.startRefreshTimer()
        check("overlayTimer: 崩溃循环抑制时不建 Timer", om.refreshTimer == nil)

        om.crashLoopSuppressed = false
        om.automaticRefreshSuspended = true
        om.startRefreshTimer()
        check("overlayTimer: 自动刷新挂起时不建 Timer", om.refreshTimer == nil)
    }
}
