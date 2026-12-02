import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerOverlayPreferenceRefreshTests.swift
// 靶：ScreenOverlayManager.applyPreferenceRefresh 的「偏好禁用」早退分支（B367）——
// isEnabled=false 时走 hideOverlays + 计时日志后返回，不创建任何 overlay 窗口。
// 构造缝 startTimerAutomatically:false 不起 Timer/不注册 observer；偏好写入落
// pid 隔离的 /tmp 沙箱文件（isProductionAppProcess=false），零生产三源触碰。
//
// B371 追加三条臂：
// - B：启用 + overlayWindows 为空 → showOverlays() 分支（气泡抑制让 showOverlays
//   no-op，只驱动 applyPreferenceRefresh 的 show_overlays 早退日志，零窗口）；
// - C：schedulePreferenceRefresh 的 work item 弱引用守卫——调度后立即释放实例，
//   0.08s 后 work item 醒来时 self 已析构，走 guard let self else { return }；
// - D：schedulePreferenceSave 的 work item 落地——不取消保存，0.2s 后执行
//   snapshot.save()（pid 隔离 /tmp 沙箱）与 finished 计时日志。

extension RunnerHarness {
    func runOverlayPreferenceRefreshTests() {
        func pump(until condition: () -> Bool, timeout: TimeInterval = 2) {
            let deadline = Date().addingTimeInterval(timeout)
            while Date() < deadline {
                if condition() { return }
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
        }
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

        // B. 启用 + 无窗口 → showOverlays 分支（B371）。气泡抑制让 showOverlays 直接
        //    no-op，仅驱动 applyPreferenceRefresh 的 show_overlays 早退日志；零窗口创建。
        let showOM = ScreenOverlayManager(startTimerAutomatically: false)
        showOM.setOverlaysSuppressedForInputBubble(true)
        var showPrefs = showOM.preferences
        showPrefs.isEnabled = true
        showOM.preferences = showPrefs
        showOM.pendingPreferenceSaveWorkItem?.cancel()
        showOM.pendingPreferenceSaveWorkItem = nil
        showOM.pendingPreferenceRefreshWorkItem?.cancel()
        showOM.pendingPreferenceRefreshWorkItem = nil
        check("overlayPrefRefresh B0: 启用 + 抑制态构造且无窗口",
              showOM.preferences.isEnabled && showOM.overlayWindows.isEmpty)
        showOM.applyPreferenceRefresh(signature: "ut|enabled=true|show")
        check("overlayPrefRefresh B1: 启用空窗口走 show_overlays 分支且抑制下不建窗",
              showOM.overlayWindows.isEmpty)

        // C. schedulePreferenceRefresh 的弱引用守卫（B371）：调度后释放实例，work item
        //    0.08s 后醒来时 self 已析构，走 guard let self else { return }。
        //    弱引用观测用局部盒类持有（局部 weak var 会触发 #WeakMutability 门禁警告）。
        final class WeakBox {
            weak var value: ScreenOverlayManager?
            init(_ value: ScreenOverlayManager) { self.value = value }
        }
        var doomed: ScreenOverlayManager? = ScreenOverlayManager(startTimerAutomatically: false)
        let weakBox = WeakBox(doomed!)
        // 气泡抑制：即使实例意外存活，applyPreferenceRefresh → showOverlays 也 no-op，零窗口。
        doomed?.setOverlaysSuppressedForInputBubble(true)
        doomed?.schedulePreferenceRefresh()
        doomed = nil
        pump(until: { weakBox.value == nil }, timeout: 1)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        check("overlayPrefRefresh C1: 调度后实例析构，弱引用 work item 安全早退",
              weakBox.value == nil)

        // D. 偏好保存 work item 落地（B371）：didSet 调度 0.2s 后执行 snapshot.save()
        //    与 finished 计时日志，并清空 pending 引用。沙箱进程写 pid 隔离 /tmp 文件，
        //    生产三源零触碰。刷新 work item 取消，只留保存臂。
        let saveOM = ScreenOverlayManager(startTimerAutomatically: false)
        // 沙箱文件快照/还原：D 的 save 会覆写 pid 隔离文件，测后恢复原状，
        // 不给同进程后续沙箱断言留下跨用例状态。
        let sandboxFile = ScreenIndexPreferences.sandboxPreferencesURL
        let sandboxBefore = try? Data(contentsOf: sandboxFile)
        defer {
            if let sandboxBefore {
                try? sandboxBefore.write(to: sandboxFile, options: .atomic)
            } else {
                try? FileManager.default.removeItem(at: sandboxFile)
            }
        }
        var savePrefs = saveOM.preferences
        savePrefs.isEnabled = true
        saveOM.preferences = savePrefs
        saveOM.pendingPreferenceRefreshWorkItem?.cancel()
        saveOM.pendingPreferenceRefreshWorkItem = nil
        check("overlayPrefRefresh D0: 保存 work item 已调度",
              saveOM.pendingPreferenceSaveWorkItem != nil)
        pump(until: { saveOM.pendingPreferenceSaveWorkItem == nil }, timeout: 1)
        check("overlayPrefRefresh D1: 保存 work item 落地并清空引用",
              saveOM.pendingPreferenceSaveWorkItem == nil)
    }
}
