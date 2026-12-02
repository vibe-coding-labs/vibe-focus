import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerOverlayGuardTests.swift
// 靶：ScreenOverlayManager 的「不建窗」守卫族（B368）——输入气泡抑制、崩溃循环
// 熔断、setEnabled(false) 隐藏；外加自定义 yabai 路径解析与信号刷新取消。
// 构造缝 startTimerAutomatically:false 不起 Timer/不注册 observer；偏好赋值触发的
// didSet 异步保存/刷新在同步段内立即取消；偏好落 pid 隔离 /tmp 沙箱。全程零窗口创建。

extension RunnerHarness {
    func runOverlayGuardTests() {
        let om = ScreenOverlayManager(startTimerAutomatically: false)
        func cancelScheduled() {
            om.pendingPreferenceSaveWorkItem?.cancel()
            om.pendingPreferenceSaveWorkItem = nil
            om.pendingPreferenceRefreshWorkItem?.cancel()
            om.pendingPreferenceRefreshWorkItem = nil
        }

        // A. 自定义 yabai 路径存在 → getYabaiPath 直接返回（每次 stat，不缓存）
        let tmpYabai = NSTemporaryDirectory()
            + "vf-fake-yabai-\(ProcessInfo.processInfo.processIdentifier)"
        FileManager.default.createFile(atPath: tmpYabai, contents: Data("#!/bin/sh\n".utf8))
        defer { try? FileManager.default.removeItem(atPath: tmpYabai) }
        var prefs = om.preferences
        prefs.yabaiPath = tmpYabai
        om.preferences = prefs
        cancelScheduled()
        check("overlayGuard A1: 自定义 yabai 路径存在 → 原样返回",
              om.getYabaiPath() == tmpYabai)

        // B. 输入气泡抑制：showOverlays / updateOverlaysInPlace 均 no-op
        om.setOverlaysSuppressedForInputBubble(true)
        cancelScheduled()
        om.showOverlays()
        om.updateOverlaysInPlace()
        check("overlayGuard B1: 气泡抑制期 showOverlays/updateOverlaysInPlace 不建窗",
              om.overlayWindows.isEmpty && om.overlaysSuppressedForInputBubble)

        // C. 崩溃循环熔断：同样不建窗。先关偏好再解除气泡抑制，确保解除路径
        //    （prefs.isEnabled 为真时会 showOverlays）不会创建真实窗口。
        prefs = om.preferences
        prefs.isEnabled = false
        om.preferences = prefs
        cancelScheduled()
        om.setOverlaysSuppressedForInputBubble(false)
        cancelScheduled()
        om.crashLoopSuppressed = true
        om.showOverlays()
        om.updateOverlaysInPlace()
        check("overlayGuard C1: 崩溃熔断期 showOverlays/updateOverlaysInPlace 不建窗",
              om.overlayWindows.isEmpty && om.crashLoopSuppressed)

        // D. setEnabled(false) 走隐藏分支（无窗口可关，字典保持空）
        om.setEnabled(false)
        cancelScheduled()
        check("overlayGuard D1: setEnabled(false) 隐藏且无窗口残留",
              om.preferences.isEnabled == false && om.overlayWindows.isEmpty)

        // E. cancelPendingSignalRefreshes：取消并清空待执行信号刷新
        om.pendingSignalRefreshWorkItems.append(DispatchWorkItem {})
        om.cancelPendingSignalRefreshes()
        check("overlayGuard E1: 信号刷新取消后队列清空",
              om.pendingSignalRefreshWorkItems.isEmpty)
    }
}
