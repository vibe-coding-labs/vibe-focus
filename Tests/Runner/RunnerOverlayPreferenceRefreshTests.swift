import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerOverlayPreferenceRefreshTests.swift
// 靶：ScreenOverlayManager.applyPreferenceRefresh 的「偏好禁用」早退分支（B367）——
// isEnabled=false 时走 hideOverlays + 计时日志后返回，不创建任何 overlay 窗口。
// 构造缝 startTimerAutomatically:false 不起 Timer/不注册 observer；偏好写入落
// pid 隔离的 /tmp 沙箱文件（isProductionAppProcess=false），零生产三源触碰。

extension RunnerHarness {
    func runOverlayPreferenceRefreshTests() {
        let om = ScreenOverlayManager(startTimerAutomatically: false)
        var prefs = om.preferences
        prefs.isEnabled = false
        om.preferences = prefs
        // 取消 didSet 调度的异步保存/刷新（0.2s/0.08s 后触发），本测试只直驱同步入口。
        om.pendingPreferenceSaveWorkItem?.cancel()
        om.pendingPreferenceSaveWorkItem = nil
        om.pendingPreferenceRefreshWorkItem?.cancel()
        om.pendingPreferenceRefreshWorkItem = nil

        check("overlayPrefRefresh A0: 偏好禁用态构造成功且无窗口",
              om.preferences.isEnabled == false && om.overlayWindows.isEmpty)

        // 禁用 → applyPreferenceRefresh 走 hideOverlays 早退分支：无窗口可关、字典保持空。
        om.applyPreferenceRefresh(signature: "ut|enabled=false")
        check("overlayPrefRefresh A1: 禁用刷新走隐藏分支且不建窗",
              om.overlayWindows.isEmpty)

        // 幂等：连续两次禁用刷新仍然不建窗、不崩。
        om.applyPreferenceRefresh(signature: "ut|enabled=false|repeat")
        check("overlayPrefRefresh A2: 禁用刷新幂等（无窗口残留）",
              om.overlayWindows.isEmpty && om.preferences.isEnabled == false)
    }
}
