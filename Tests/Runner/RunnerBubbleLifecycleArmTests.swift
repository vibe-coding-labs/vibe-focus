import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerBubbleLifecycleArmTests.swift — B331：气泡生命周期收尾臂直测。
// 面板用 builtPanel() 离屏构建（不 makeKey / 不 orderFront），草稿与历史用唯一
// windowID 逐条清理；不写生产偏好源（Runner 独立 defaults 域），不投真实键击。
// 覆盖：编辑实时落草稿、doCommandBy 放行/关闭、拖动落账+跟随基线、语音让位巡检、
// 点击监视器幂等、激活复查 giveUp、前台重试 abort、跟随拍目标进程消失、脏文本 dismiss。

extension RunnerHarness {
    func runBubbleLifecycleArmTests() {
        let controller = InputBubbleController.shared
        let defaults = UserDefaults.standard
        let drafts = InputBubbleDraftStore.shared
        let history = InputBubbleHistoryStore.shared
        let testWindowID: UInt32 = 9_880_331
        let ghostPID: pid_t = 999_999

        let savedPhase = controller.phase
        let savedTarget = controller.target
        let savedTextView = controller.textView
        let savedPanel = controller.panel
        let savedPanelBuiltFor = controller.panelBuiltFor
        let savedBaseText = controller.lastRestoredBaseText
        let savedSuppress = controller.suppressMoveTracking
        let savedVoiceYielded = controller.voiceYielded
        let savedFollowTimer = controller.followTimer
        let savedFollowWindowOrigin = controller.followWindowOrigin
        let savedFollowBubbleOrigin = controller.followBubbleOrigin
        let savedClickMonitor = controller.clickMonitor
        let savedFrontmostProvider = controller.submitFrontmostPIDProvider
        let savedHandleProvider = controller.submitFocusedWindowHandleProvider
        let savedUserFrame = defaults.object(forKey: "inputBubbleUserFrame")
        defer {
            controller.stopFollowing()
            controller.removeClickMonitor()
            controller.panel?.orderOut(nil)
            controller.panel = savedPanel
            controller.textView = savedTextView
            controller.panelBuiltFor = savedPanelBuiltFor
            controller.phase = savedPhase
            controller.target = savedTarget
            controller.lastRestoredBaseText = savedBaseText
            controller.suppressMoveTracking = savedSuppress
            controller.voiceYielded = savedVoiceYielded
            controller.followTimer = savedFollowTimer
            controller.followWindowOrigin = savedFollowWindowOrigin
            controller.followBubbleOrigin = savedFollowBubbleOrigin
            controller.clickMonitor = savedClickMonitor
            controller.submitFrontmostPIDProvider = savedFrontmostProvider
            controller.submitFocusedWindowHandleProvider = savedHandleProvider
            if let savedUserFrame {
                defaults.set(savedUserFrame, forKey: "inputBubbleUserFrame")
            } else {
                defaults.removeObject(forKey: "inputBubbleUserFrame")
            }
            drafts.clear(for: testWindowID)
            history.remove(where: { $0.windowID == testWindowID })
        }

        func makeOpenBubble(windowID: UInt32, pid: pid_t) -> (InputBubblePanel, NSTextView) {
            let (panel, textView) = controller.builtPanel()
            controller.phase = .open
            controller.target = InputBubbleController.Target(
                pid: pid, bundleID: nil, windowID: windowID, title: "arm")
            controller.lastRestoredBaseText = ""
            textView.string = ""
            return (panel, textView)
        }

        // 1. 编辑实时落草稿（textDidChange → 防抖 store 的 pending 读回）。
        let (_, tv1) = makeOpenBubble(windowID: testWindowID, pid: ownRunnerPID2())
        tv1.string = "arm-draft"
        controller.textDidChange(Notification(name: NSText.didChangeNotification, object: tv1))
        check("bubbleArm: textDidChange 实时落草稿", drafts.draft(for: testWindowID) == "arm-draft")

        // 2. doCommandBy：⇧Enter/IME 的 insertNewline 放行（false）；Esc 关气泡（true）。
        let (_, tv2) = makeOpenBubble(windowID: testWindowID, pid: ownRunnerPID2())
        check("bubbleArm: doCommandBy insertNewline 放行",
              controller.textView(tv2, doCommandBy: #selector(NSResponder.insertNewline(_:))) == false)
        check("bubbleArm: doCommandBy Esc 关闭气泡",
              controller.textView(tv2, doCommandBy: #selector(NSResponder.cancelOperation(_:))) == true
              && controller.phase == .idle)

        // 3. 拖动落账 + 跟随基线同步（非本面板/抑制分支已由 idle-guard 域覆盖）。
        let (panel3, _) = makeOpenBubble(windowID: testWindowID, pid: ownRunnerPID2())
        controller.followBubbleOrigin = CGPoint(x: 1, y: 2)
        controller.suppressMoveTracking = false
        controller.windowDidMove(Notification(name: NSWindow.didMoveNotification, object: panel3))
        check("bubbleArm: 拖动落账并同步跟随基线",
              InputBubblePreferences.userPlacedOrigin == panel3.frame.origin
              && controller.followBubbleOrigin == panel3.frame.origin)

        // 4. 语音让位巡检：两次调用覆盖 restore/none（或 yield），状态位与层级恒一致。
        controller.voiceYielded = true
        controller.updateVoiceYield()
        controller.voiceYielded = false
        controller.updateVoiceYield()
        check("bubbleArm: voiceYield 巡检后状态位与层级一致",
              (controller.voiceYielded && panel3.level == .floating)
              || (!controller.voiceYielded && panel3.level == .statusBar + 1))

        // 5. 点击监视器安装/移除幂等（重复安装先移除旧监视器）。
        controller.installClickMonitor()
        controller.installClickMonitor()
        controller.removeClickMonitor()
        check("bubbleArm: 点击监视器安装/移除幂等", controller.clickMonitor == nil)

        // 6. 激活复查预算耗尽 → giveUp（只留证，不重发激活三件套）。
        controller.settleActivationKeyboard(elapsedMs: InputBubbleTiming.activationBudgetMs + 1)
        check("bubbleArm: 激活预算耗尽 giveUp 不改状态", controller.phase == .open)

        // 7. 前台未到位逐拍重试 → 预算耗尽 abort（目标 pid 为幽灵，activate 零副作用）。
        controller.submitFrontmostPIDProvider = { ownRunnerPID2() }
        controller.submitFocusedWindowHandleProvider = { testWindowID }
        controller.phase = .submitting
        controller.waitFrontmostAndInject(
            target: InputBubbleController.Target(
                pid: ghostPID, bundleID: nil, windowID: testWindowID, title: "arm"),
            text: "arm",
            mode: .submit,
            elapsedMs: InputBubbleTiming.frontmostPollBudgetMs - InputBubbleTiming.frontmostPollIntervalMs
        )
        let retryDeadline = Date().addingTimeInterval(1.0)
        while Date() < retryDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        check("bubbleArm: 前台重试预算耗尽 abort 收尾", controller.phase == .idle)

        // 8. 跟随拍：目标进程消失 → 关闭气泡（同时覆盖 0.2s 定时器闭包）。
        _ = makeOpenBubble(windowID: testWindowID, pid: ghostPID)
        controller.startFollowing(targetCGFrame: CGRect(x: 0, y: 0, width: 400, height: 300),
                                  bubbleOrigin: CGPoint(x: 20, y: 30))
        let followDeadline = Date().addingTimeInterval(0.6)
        while Date() < followDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        check("bubbleArm: 目标进程消失跟随拍关闭气泡",
              controller.phase == .idle && controller.followTimer == nil)

        // 9. 脏文本 dismiss：落草稿 + 历史（草稿态）。
        let (_, tv9) = makeOpenBubble(windowID: testWindowID, pid: ownRunnerPID2())
        controller.lastRestoredBaseText = "base"
        tv9.string = "arm-dirty"
        controller.dismiss(reactivateTarget: false, reason: "armDirty")
        check("bubbleArm: 脏文本 dismiss 落草稿",
              drafts.draft(for: testWindowID) == "arm-dirty")
        check("bubbleArm: 脏文本 dismiss 进历史（草稿态）",
              history.entries().contains { $0.windowID == testWindowID && $0.status == .draft })
    }
}
