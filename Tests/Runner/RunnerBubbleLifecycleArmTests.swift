import AppKit
import Carbon
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerBubbleLifecycleArmTests.swift — B331：气泡生命周期收尾臂直测。
// 面板用 builtPanel() 离屏构建（不 makeKey / 不 orderFront），草稿与历史用唯一
// windowID 逐条清理；不写生产偏好源（Runner 独立 defaults 域）；全程零真实键击
// （真实 F19 投递只在最后执行的 finale 域做，避免 HID 事件清零系统空闲计时）。
// 覆盖：编辑实时落草稿、doCommandBy 放行/关闭、拖动落账+跟随基线、语音让位巡检、
// 点击监视器幂等、激活复查 giveUp、前台重试 abort、跟随拍目标进程消失、脏文本 dismiss、
// SIGTERM 草稿、尺寸偏好广播 relayout、提交链（盲等/AX 验证降级两路，mock 键击）。

private final class ArmKeyEventPoster: KeyEventPosting {
    private(set) var keyDowns: [CGKeyCode] = []
    var returnKeyCount: Int { keyDowns.filter { $0 == CGKeyCode(kVK_Return) }.count }
    func post(keyCode: CGKeyCode, flags: CGEventFlags, keyDown: Bool) {
        if keyDown { keyDowns.append(keyCode) }
    }
}

extension RunnerHarness {
    func runBubbleLifecycleArmTests() {
        let controller = InputBubbleController.shared
        let defaults = UserDefaults.standard
        let drafts = InputBubbleDraftStore.shared
        let history = InputBubbleHistoryStore.shared
        let testWindowID: UInt32 = 9_880_331
        let restoreRunWindowID = testWindowID + 7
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
        let savedSettleAXProvider = controller.submitSettleAXWindowProvider
        let savedToggleProvider = controller.submitHasToggleRecordProvider
        let savedKeyPoster = controller.keyEventPoster
        let savedFollowBoundsProvider = controller.followWindowBoundsProvider
        let savedVoiceBubblePresentProvider = controller.voiceBubblePresentProvider
        let savedScreenTextProvider = controller.submitScreenTextProvider
        let savedOnMainScreenProvider = controller.submitWindowOnMainScreenProvider
        let savedSummonFrontmostProvider = controller.summonFrontmostProvider
        let savedSummonFocusedWindowProvider = controller.summonFocusedWindowProvider
        let savedSummonWindowHandleProvider = controller.summonWindowHandleProvider
        let savedSummonCGBoundsProvider = controller.summonCGBoundsProvider
        let savedMovedSummonAppProvider = controller.movedSummonAppProvider
        let savedBeepProvider = controller.beepProvider
        let savedAutoRestoreOnSubmit = InputBubblePreferences.autoRestoreOnSubmit
        let savedClipboardItems = controller.clipboardItems
        let savedClipboardPostWriteCount = controller.clipboardPostWriteCount
        let savedSettingsWasVisible = controller.settingsWasVisible
        let savedBubbleWidth = InputBubblePreferences.bubbleWidth
        let savedBubbleHeight = InputBubblePreferences.bubbleHeight
        let savedEnabled = InputBubblePreferences.isEnabled
        let savedAutoHide = InputBubblePreferences.autoHide
        let savedUserFrame = defaults.object(forKey: "inputBubbleUserFrame")
        // 提交/dismiss 收尾会把此前可见的设置窗放回；本域全程不弹设置窗。
        controller.settingsWasVisible = false

        // 用户剪贴板保护：提交链会快照-写入-还原剪贴板，测试结束无条件还原原内容。
        let pb = NSPasteboard.general
        struct RawClipItem { let pairs: [(NSPasteboard.PasteboardType, Data)] }
        var userClipSnapshot: [RawClipItem] = []
        if let items = pb.pasteboardItems {
            for item in items.prefix(5) {
                var pairs: [(NSPasteboard.PasteboardType, Data)] = []
                for t in item.types.prefix(10) where !t.rawValue.hasPrefix("dyn.") {
                    if let d = item.data(forType: t) { pairs.append((t, d)) }
                }
                if !pairs.isEmpty { userClipSnapshot.append(RawClipItem(pairs: pairs)) }
            }
        }

        defer {
            // 偏好先还原（此刻 phase 仍是我们留下的 idle，联动通知走守卫早退）。
            InputBubblePreferences.bubbleWidth = savedBubbleWidth
            InputBubblePreferences.bubbleHeight = savedBubbleHeight
            InputBubblePreferences.isEnabled = savedEnabled
            InputBubblePreferences.autoHide = savedAutoHide
            InputBubblePreferences.autoRestoreOnSubmit = savedAutoRestoreOnSubmit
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
            controller.submitSettleAXWindowProvider = savedSettleAXProvider
            controller.submitHasToggleRecordProvider = savedToggleProvider
            controller.keyEventPoster = savedKeyPoster
            controller.followWindowBoundsProvider = savedFollowBoundsProvider
            controller.voiceBubblePresentProvider = savedVoiceBubblePresentProvider
            controller.submitScreenTextProvider = savedScreenTextProvider
            controller.submitWindowOnMainScreenProvider = savedOnMainScreenProvider
            controller.summonFrontmostProvider = savedSummonFrontmostProvider
            controller.summonFocusedWindowProvider = savedSummonFocusedWindowProvider
            controller.summonWindowHandleProvider = savedSummonWindowHandleProvider
            controller.summonCGBoundsProvider = savedSummonCGBoundsProvider
            controller.movedSummonAppProvider = savedMovedSummonAppProvider
            controller.beepProvider = savedBeepProvider
            controller.clipboardItems = savedClipboardItems
            controller.clipboardPostWriteCount = savedClipboardPostWriteCount
            controller.settingsWasVisible = savedSettingsWasVisible
            // 域开始时用户真开着设置窗的话，恢复其可见性（showPanel 会收起它）。
            if savedSettingsWasVisible { SettingsWindowController.shared.window?.orderFront(nil) }
            pb.clearContents()
            for raw in userClipSnapshot {
                let item = NSPasteboardItem()
                for (t, d) in raw.pairs { item.setData(d, forType: t) }
                pb.writeObjects([item])
            }
            if let savedUserFrame {
                defaults.set(savedUserFrame, forKey: "inputBubbleUserFrame")
            } else {
                defaults.removeObject(forKey: "inputBubbleUserFrame")
            }
            drafts.clear(for: testWindowID)
            drafts.clear(for: restoreRunWindowID)
            history.remove(where: { $0.windowID == testWindowID || $0.windowID == restoreRunWindowID })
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

        /// 事件等待：全量单进程 Runner 里，前一域遗留的 yabai 刷新定时器会在主线程
        /// fork 阻塞数百毫秒到 1.5s（本轮实测），固定窗口泵会在投递落地前误判超时。
        /// 等「收尾完成 + 预期键击已投递」出现，8s 只作兜底上限。
        @discardableResult
        func pumpUntil(_ maxSeconds: Double, _ condition: () -> Bool) -> Bool {
            let deadline = Date().addingTimeInterval(maxSeconds)
            while Date() < deadline {
                if condition() { return true }
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
            return condition()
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
        check("bubbleArm: doCommandBy 其他命令放行",
              controller.textView(tv2, doCommandBy: #selector(NSResponder.moveUp(_:))) == false)

        // 3. 拖动落账 + 跟随基线同步（非本面板/抑制分支已由 idle-guard 域覆盖）。
        let (panel3, _) = makeOpenBubble(windowID: testWindowID, pid: ownRunnerPID2())
        controller.followBubbleOrigin = CGPoint(x: 1, y: 2)
        controller.suppressMoveTracking = false
        controller.windowDidMove(Notification(name: NSWindow.didMoveNotification, object: panel3))
        check("bubbleArm: 拖动落账并同步跟随基线",
              InputBubblePreferences.userPlacedOrigin == panel3.frame.origin
              && controller.followBubbleOrigin == panel3.frame.origin)

        // 4. 语音让位巡检：注入「录音气泡在屏」走 yield 降层臂，再走 restore/none 臂；
        //    状态位与层级恒一致。
        controller.voiceBubblePresentProvider = { true }
        controller.voiceYielded = false
        controller.updateVoiceYield()
        check("bubbleArm: voiceYield 录音气泡在屏 → 降层让位",
              controller.voiceYielded && panel3.level == .floating)
        controller.voiceBubblePresentProvider = nil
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

        // 7. 前台未到位 → 逐拍重试；第二拍命中后注入收尾（mock 键击，零真实 HID；
        //    不走 abort 臂，避免 C4 beep 打扰真机）。
        let retryMock = ArmKeyEventPoster()
        controller.keyEventPoster = retryMock
        var frontmostCalls = 0
        controller.submitFrontmostPIDProvider = {
            frontmostCalls += 1
            return frontmostCalls == 1 ? ownRunnerPID2() : ghostPID
        }
        controller.submitFocusedWindowHandleProvider = { testWindowID }
        controller.submitHasToggleRecordProvider = { false }
        controller.phase = .submitting
        controller.waitFrontmostAndInject(
            target: InputBubbleController.Target(
                pid: ghostPID, bundleID: nil, windowID: testWindowID, title: "arm"),
            text: "arm",
            mode: .submit,
            elapsedMs: InputBubbleTiming.frontmostPollBudgetMs - InputBubbleTiming.frontmostPollIntervalMs
        )
        pumpUntil(8.0) { controller.phase == .idle && retryMock.returnKeyCount == 1 }
        check("bubbleArm: 前台重试命中后注入收尾（Return 恰一次）",
              controller.phase == .idle && retryMock.returnKeyCount == 1)

        // 8. 跟随拍：目标进程消失 → 关闭气泡（同时覆盖 0.2s 定时器闭包）。
        _ = makeOpenBubble(windowID: testWindowID, pid: ghostPID)
        controller.startFollowing(targetCGFrame: CGRect(x: 0, y: 0, width: 400, height: 300),
                                  bubbleOrigin: CGPoint(x: 20, y: 30))
        pumpUntil(3.0) { controller.phase == .idle }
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

        // 10. SIGTERM 收尾：脏文本落草稿+历史，不动状态机（进程将死）。
        let (_, tv10) = makeOpenBubble(windowID: testWindowID, pid: ownRunnerPID2())
        controller.lastRestoredBaseText = "base"
        tv10.string = "arm-term"
        controller.flushDraftForTermination()
        check("bubbleArm: SIGTERM 草稿落盘",
              drafts.draft(for: testWindowID) == "arm-term" && controller.phase == .open)

        // 11. 尺寸偏好广播（真实监听者路径）→ 打开中的面板实时 relayout。
        let (panel11, _) = makeOpenBubble(windowID: testWindowID, pid: ownRunnerPID2())
        let widthBefore = Double(panel11.frame.width)
        InputBubblePreferences.bubbleWidth = widthBefore + 40
        check("bubbleArm: 尺寸偏好广播驱动面板 relayout",
              abs(Double(panel11.frame.width) - (widthBefore + 40)) < 0.5)

        // 12. 提交链（blindDelay 路）：mock 键击零真实 HID；幽灵 pid activate 为 no-op。
        let (_, tv12) = makeOpenBubble(windowID: testWindowID, pid: ghostPID)
        tv12.string = "arm-submit"
        let mock = ArmKeyEventPoster()
        controller.keyEventPoster = mock
        controller.submitFrontmostPIDProvider = { ghostPID }
        controller.submitFocusedWindowHandleProvider = { testWindowID }
        controller.submitHasToggleRecordProvider = { false }
        controller.submit(mode: .submit)
        pumpUntil(8.0) { controller.phase == .idle && mock.returnKeyCount == 1 }
        check("bubbleArm: 提交链盲等路闭环（Return 恰一次）",
              controller.phase == .idle && mock.returnKeyCount == 1)
        check("bubbleArm: 提交后历史已提交",
              history.entries().contains { $0.windowID == testWindowID && $0.status == .submitted })
        check("bubbleArm: 提交消费草稿", drafts.draft(for: testWindowID) == nil)

        // 13. 提交链（AX 验证路）：不可达 AX 元素 → 读不到上屏 → 预算耗尽兜底 Return。
        let (_, tv13) = makeOpenBubble(windowID: testWindowID, pid: ghostPID)
        controller.target = InputBubbleController.Target(
            pid: ghostPID, bundleID: "com.googlecode.iterm2", windowID: testWindowID, title: "arm")
        tv13.string = "arm-ax"
        let axMock = ArmKeyEventPoster()
        controller.keyEventPoster = axMock
        controller.submitSettleAXWindowProvider = { AXUIElementCreateSystemWide() }
        controller.submit(mode: .submit)
        pumpUntil(8.0) { controller.phase == .idle && axMock.returnKeyCount == 1 }
        check("bubbleArm: 提交链 AX 验证降级闭环（兜底 Return 恰一次）",
              controller.phase == .idle && axMock.returnKeyCount == 1)

        // 14. 编辑器形态热重建：面板先挪到屏外，重建后面板实例更换且文本/选区保留
        //     （真机不闪窗：makeKeyAndOrderFront 发生在屏外坐标）。
        let (panel14, tv14) = makeOpenBubble(windowID: testWindowID, pid: ownRunnerPID2())
        controller.suppressMoveTracking = true
        panel14.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
        controller.suppressMoveTracking = false
        tv14.string = "arm-editor"
        tv14.setSelectedRange(NSRange(location: 3, length: 0))
        controller.bubbleEditorKindDidChange(
            Notification(name: InputBubblePreferences.editorKindDidChangeNotification))
        check("bubbleArm: 编辑器形态热重建保留文本",
              controller.panel !== panel14 && controller.textView?.string == "arm-editor")
        check("bubbleArm: 热重建面板落在屏外",
              (controller.panel?.frame.origin.x ?? 0) < -10_000)

        // 15. 改绑门：输入中（脏稿）到达不改绑，保住正在打的字。
        InputBubblePreferences.autoHide = false
        let (_, tv15) = makeOpenBubble(windowID: testWindowID, pid: ownRunnerPID2())
        controller.lastRestoredBaseText = ""
        tv15.string = "arm-retarget"
        controller.retargetForMovedWindow(windowID: testWindowID + 1, pid: ownRunnerPID2(), appName: nil)
        check("bubbleArm: 输入中到达不改绑",
              controller.phase == .open && controller.target?.windowID == testWindowID)

        // 16. 干净改绑：关旧开新；目标 app 非终端 → 定向唤起守卫拒绝（零面板）。
        InputBubblePreferences.isEnabled = true
        controller.lastRestoredBaseText = tv15.string
        controller.retargetForMovedWindow(windowID: testWindowID + 1, pid: ownRunnerPID2(), appName: nil)
        check("bubbleArm: 干净改绑关旧，非终端目标拒绝重弹",
              controller.phase == .idle && controller.target == nil && controller.isIdle)

        // 17. 真面板打开编排（showPanel）：与 lifecycle 域同款用户活跃期诚实跳过；
        //     CI 无输入事件时执行——覆盖草稿恢复/面板上屏/跟随启动/点击监视/回焦/toggle 关。
        let secondsSinceInput = CGEventSource.secondsSinceLastEventType(
            .combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        if secondsSinceInput >= 120
            || ProcessInfo.processInfo.environment["VIBEFOCUS_BUBBLE_ARM_PANEL_TESTS"] == "1" {
            controller.phase = .idle
            controller.target = nil
            controller.showPanel(
                target: InputBubbleController.Target(
                    pid: ownRunnerPID2(), bundleID: nil, windowID: testWindowID, title: "armPanel"),
                cgFrame: CGRect(x: 120, y: 120, width: 480, height: 320))
            check("bubbleArm: showPanel 打开真面板并启动跟随",
                  controller.phase == .open && controller.panel != nil && controller.followTimer != nil)
            controller.refocusPanel()
            check("bubbleArm: refocusPanel 有面板时执行不崩", controller.phase == .open)
            // 17a2. 点击监视器：合成鼠标事件命中本面板 → 回焦（本地监视器闭包路径）。
            //     走 postEvent→nextEvent 的事件队列路径：AppKit 出队时按 windowNumber
            //     解析 event.window，闭包的 `event.window === panel` 才成立。
            if let panelNumber = controller.panel?.windowNumber, panelNumber != 0,
               let click = NSEvent.mouseEvent(
                   with: .leftMouseDown, location: NSPoint(x: 10, y: 10),
                   modifierFlags: [], timestamp: 0, windowNumber: panelNumber,
                   context: nil, eventNumber: 0, clickCount: 1, pressure: 1.0) {
                controller.panel?.makeFirstResponder(nil)
                NSApp.postEvent(click, atStart: false)
                if let dequeued = NSApp.nextEvent(
                    matching: .leftMouseDown, until: Date().addingTimeInterval(1.0),
                    inMode: .default, dequeue: true) {
                    NSApp.sendEvent(dequeued)
                }
                check("bubbleArm: 点击监视器命中本面板重收键盘",
                      controller.phase == .open
                      && controller.panel?.firstResponder === controller.textView)
            } else {
                check("bubbleArm: 点击监视器无窗口号（环境受限跳过）", true)
            }
            controller.summon()
            check("bubbleArm: summon 开态 toggle 关闭",
                  controller.phase == .idle && controller.panel == nil)
            // 17b. summon 成功编排（注入终端前台/窗柄/CG 帧）：捕获目标 → 真面板 → 二次关闭。
            // autoHide=true 时 showPanel 走 stopFollowing 臂（不启动跟随）。
            InputBubblePreferences.autoHide = true
            controller.summonFrontmostProvider = {
                InputBubbleController.FrontmostAppInfo(
                    pid: ownRunnerPID2(), bundleID: "com.googlecode.iterm2", name: "iTerm2")
            }
            controller.summonFocusedWindowProvider = { _ in AXUIElementCreateSystemWide() }
            controller.summonWindowHandleProvider = { _ in testWindowID }
            controller.summonCGBoundsProvider = { _ in CGRect(x: 160, y: 160, width: 480, height: 320) }
            controller.summon()
            check("bubbleArm: summon 终端前台打开面板",
                  controller.phase == .open && controller.panel != nil)
            controller.summon()
            check("bubbleArm: summon 二次按下关闭面板",
                  controller.phase == .idle && controller.panel == nil)
            InputBubblePreferences.autoHide = false
            controller.summonFrontmostProvider = nil
            controller.summonFocusedWindowProvider = nil
            controller.summonWindowHandleProvider = nil
            controller.summonCGBoundsProvider = nil
            // 17c. moved-summon 成功编排：注入终端身份 + CG 帧 → showPanel；随后关闭。
            controller.movedSummonAppProvider = { _ in
                (bundleID: "com.googlecode.iterm2", name: "iTerm2")
            }
            controller.summonCGBoundsProvider = { _ in CGRect(x: 200, y: 200, width: 480, height: 320) }
            controller.summonForMovedWindow(
                windowID: testWindowID, pid: ownRunnerPID2(), appName: "iTerm2")
            check("bubbleArm: moved-summon 终端前台打开面板",
                  controller.phase == .open && controller.panel != nil)
            controller.dismiss(reactivateTarget: false, reason: "armMovedSummon")
            controller.movedSummonAppProvider = nil
            controller.summonCGBoundsProvider = nil
            // 真面板会惰性创建设置窗，其 SwiftUI onAppear 在主线程跑 AX/安装检查
            // （实测 ~2.3s）；先排空，避免它挤占后续提交链的收尾泵窗口。
            let settingsDrainDeadline = Date().addingTimeInterval(3.0)
            while Date() < settingsDrainDeadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
            // 17d. 收尾恢复此前可见的设置窗（设置窗已由真面板惰性创建）。
            controller.settingsWasVisible = true
            controller.finishSubmission()
            check("bubbleArm: 收尾恢复此前可见的设置窗", controller.settingsWasVisible == false)
            // 恢复动作会 orderFront 真设置窗；测试现场立刻收起，避免真机上闪窗。
            SettingsWindowController.shared.window?.orderOut(nil)
            // 真实键击投递（CGKeyEventPoster 的 F19 安全键位）只放在最后执行的
            // finale 域：HID 事件会把系统「用户最近输入」时间清零，导致本域之后的
            // UI 域（BubbleLifecyclePanel/BubbleHistoryPanelController 等）误走
            // 「用户活跃期诚实跳过」分支（2026-12-02 覆盖率 run 实测）。
            // 17f. 生产前台探测臂：不注入 provider，走 NSWorkspace 真实读取（CI 下前台
            //     多为 Runner/Finder → 非终端 beep 拒绝；真机若恰为终端则捕获后立即关闭）。
            var realSummonBeeps = 0
            controller.beepProvider = { realSummonBeeps += 1 }
            controller.summonFrontmostProvider = nil
            controller.summon()
            if controller.phase == .open {
                controller.dismiss(reactivateTarget: false, reason: "armRealFrontmost")
            }
            check("bubbleArm: 生产前台探测臂闭环（拒绝或捕获即关）",
                  controller.phase == .idle && realSummonBeeps <= 1)
            controller.beepProvider = nil
        } else {
            check("bubbleArm: 用户活跃期跳过真面板编排（诚实跳过）", true)
        }

        // 18. 跟随拍编排：注入目标窗帧，覆盖「保偏移平移 / 基线推进 / 语音巡检节拍」
        //     ——真机跟随引擎的核心行为，零真窗口依赖。
        let (panel18, _) = makeOpenBubble(windowID: testWindowID, pid: ownRunnerPID2())
        controller.startFollowing(targetCGFrame: CGRect(x: 100, y: 100, width: 400, height: 300),
                                  bubbleOrigin: CGPoint(x: 20, y: 30))
        var followFrame = CGRect(x: 100, y: 100, width: 400, height: 300)
        controller.followWindowBoundsProvider = { _ in followFrame }
        controller.followTick()  // 首拍把面板对齐到跟随基线
        let alignedOrigin = panel18.frame.origin
        let alignedBaseline = controller.followBubbleOrigin
        controller.followTick()
        check("bubbleArm: 目标窗静止时跟随拍不移动面板",
              panel18.frame.origin == alignedOrigin)
        followFrame = CGRect(x: 160, y: 140, width: 400, height: 300)
        controller.followTick()
        check("bubbleArm: 目标窗位移后跟随拍保偏移平移并推进基线",
              panel18.frame.origin != alignedOrigin
              && controller.followBubbleOrigin != alignedBaseline
              && controller.followWindowOrigin != nil)
        // 第 5 拍触发语音让位巡检（B365；节拍分支此前零覆盖）
        controller.voiceYieldScanCounter = 4
        controller.followTick()
        check("bubbleArm: 第 5 拍触发语音让位巡检分支",
              controller.voiceYieldScanCounter == 5)
        controller.stopFollowing()

        // 19. 提交链（AX 验证成功路）：屏文本读到粘贴尾部 → axVerified 立即发 Return。
        let (_, tv19) = makeOpenBubble(windowID: testWindowID, pid: ghostPID)
        controller.target = InputBubbleController.Target(
            pid: ghostPID, bundleID: "com.googlecode.iterm2", windowID: testWindowID, title: "arm")
        tv19.string = "arm-ax-ok"
        let axOkMock = ArmKeyEventPoster()
        controller.keyEventPoster = axOkMock
        controller.submitFrontmostPIDProvider = { ghostPID }
        controller.submitSettleAXWindowProvider = { AXUIElementCreateSystemWide() }
        controller.submitScreenTextProvider = { _ in "arm-ax-ok" }
        controller.submitHasToggleRecordProvider = { false }
        controller.submit(mode: .submit)
        pumpUntil(8.0) { controller.phase == .idle && axOkMock.returnKeyCount == 1 }
        check("bubbleArm: AX 验证上屏后立即 Return（恰一次）",
              controller.phase == .idle && axOkMock.returnKeyCount == 1)

        // 20. 归位已占先：决策 .restore 但 RestoreInFlightRegistry 有新鲜标记 → 跳过执行。
        InputBubblePreferences.autoRestoreOnSubmit = true
        RestoreInFlightRegistry.shared.mark(windowID: testWindowID)
        controller.submitWindowOnMainScreenProvider = { _ in true }
        controller.submitHasToggleRecordProvider = { true }
        let (_, tv20) = makeOpenBubble(windowID: testWindowID, pid: ghostPID)
        tv20.string = "arm-restore-skip"
        let skipMock = ArmKeyEventPoster()
        controller.keyEventPoster = skipMock
        controller.submitFrontmostPIDProvider = { ghostPID }
        controller.submitFocusedWindowHandleProvider = { testWindowID }
        controller.submit(mode: .submit)
        pumpUntil(8.0) { controller.phase == .idle && skipMock.returnKeyCount == 1 }
        check("bubbleArm: 归位已在途时跳过执行（Return 恰一次）",
              controller.phase == .idle && skipMock.returnKeyCount == 1)

        // 21. 归位未占先：决策 .restore 且无在途标记 → 标记并执行（无记录自然落
        //     aborted 臂，零生产 DB 写）。
        let (_, tv21) = makeOpenBubble(windowID: restoreRunWindowID, pid: ghostPID)
        tv21.string = "arm-restore-run"
        let runMock = ArmKeyEventPoster()
        controller.keyEventPoster = runMock
        controller.submitFrontmostPIDProvider = { ghostPID }
        controller.submitFocusedWindowHandleProvider = { restoreRunWindowID }
        controller.submit(mode: .submit)
        pumpUntil(8.0) { controller.phase == .idle && runMock.returnKeyCount == 1 }
        // 归位 Task 在收尾后异步落账：再排一拍让 outcome 分支（成功/失败日志）跑完。
        let restoreDrainDeadline = Date().addingTimeInterval(1.5)
        while Date() < restoreDrainDeadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        check("bubbleArm: 归位未占先时执行且闭环（Return 恰一次）",
              controller.phase == .idle && runMock.returnKeyCount == 1)
        controller.submitWindowOnMainScreenProvider = savedOnMainScreenProvider
        InputBubblePreferences.autoRestoreOnSubmit = savedAutoRestoreOnSubmit

        // 22. 唤起捕获链（beep 注入，零真实提示音）：无前台 / 自 app 静默 / 非终端 beep /
        //     终端无聚焦窗 beep / 终端有窗无 CG 帧 beep。
        InputBubblePreferences.isEnabled = true
        controller.phase = .idle
        controller.target = nil
        var beepCount = 0
        controller.beepProvider = { beepCount += 1 }
        controller.summonFrontmostProvider = { nil }
        controller.summon()
        check("bubbleArm: 无前台 app 唤起 beep 拒绝", beepCount == 1 && controller.phase == .idle)
        controller.summonFrontmostProvider = {
            InputBubbleController.FrontmostAppInfo(
                pid: ownRunnerPID2(), bundleID: AppIdentity.bundleID, name: "VibeFocus")
        }
        controller.summon()
        check("bubbleArm: 自家 app 前台静默跳过", beepCount == 1 && controller.phase == .idle)
        controller.summonFrontmostProvider = {
            InputBubbleController.FrontmostAppInfo(
                pid: ghostPID, bundleID: "com.example.editor", name: "Editor")
        }
        controller.summon()
        check("bubbleArm: 非终端前台 beep 拒绝", beepCount == 2 && controller.phase == .idle)
        controller.summonFrontmostProvider = {
            InputBubbleController.FrontmostAppInfo(
                pid: ghostPID, bundleID: "com.googlecode.iterm2", name: "iTerm2")
        }
        controller.summonFocusedWindowProvider = { _ in nil }
        controller.summon()
        check("bubbleArm: 终端无聚焦窗 beep 拒绝", beepCount == 3 && controller.phase == .idle)
        controller.summonFocusedWindowProvider = { _ in AXUIElementCreateSystemWide() }
        controller.summonWindowHandleProvider = { _ in nil }
        controller.summon()
        check("bubbleArm: 终端窗无窗柄 beep 拒绝", beepCount == 4 && controller.phase == .idle)
        controller.summonWindowHandleProvider = { _ in testWindowID }
        controller.summonCGBoundsProvider = { _ in nil }
        controller.summon()
        check("bubbleArm: 终端窗无 CG 帧 beep 拒绝", beepCount == 5 && controller.phase == .idle)
        controller.summonFrontmostProvider = savedSummonFrontmostProvider
        controller.summonFocusedWindowProvider = savedSummonFocusedWindowProvider
        controller.summonWindowHandleProvider = savedSummonWindowHandleProvider
        controller.summonCGBoundsProvider = savedSummonCGBoundsProvider

        // 23. 提交中止臂（beep 注入）：前台超时 / 目标窗柄失配（生产 AX 读回 nil）。
        let beforeAbortBeeps = beepCount
        controller.phase = .submitting
        controller.submitFrontmostPIDProvider = { ghostPID }
        controller.waitFrontmostAndInject(
            target: InputBubbleController.Target(
                pid: ownRunnerPID2(), bundleID: nil, windowID: testWindowID, title: "arm"),
            text: "arm-abort",
            mode: .submit,
            elapsedMs: InputBubbleTiming.frontmostPollBudgetMs
        )
        check("bubbleArm: 前台超时中止（beep 拒绝并收尾）",
              controller.phase == .idle && beepCount == beforeAbortBeeps + 1)
        controller.phase = .submitting
        controller.submitFrontmostPIDProvider = { ownRunnerPID2() }
        controller.submitFocusedWindowHandleProvider = nil
        controller.waitFrontmostAndInject(
            target: InputBubbleController.Target(
                pid: ownRunnerPID2(), bundleID: nil, windowID: testWindowID, title: "arm"),
            text: "arm-abort2",
            mode: .submit,
            elapsedMs: 0
        )
        check("bubbleArm: 目标窗柄失配中止（beep 拒绝并收尾）",
              controller.phase == .idle && beepCount == beforeAbortBeeps + 2)
        controller.beepProvider = savedBeepProvider
        controller.submitFrontmostPIDProvider = savedFrontmostProvider
        controller.submitFocusedWindowHandleProvider = savedHandleProvider

        // 24. 历史回填：脏现场先落草稿历史（B203 防蒸发），回填推进基线 + 草稿存储。
        //     refocusPanel 的激活复查在离屏面板上可能进重试拍——检查完立即收尾
        //     （finishSubmission 清 phase，后续拍走 guard 早退，不留后台定时器）。
        let (_, tvFill) = makeOpenBubble(windowID: testWindowID, pid: ownRunnerPID2())
        tvFill.string = "arm-dirty"
        controller.lastRestoredBaseText = ""
        controller.fillFromHistory("arm-fill")
        check("bubbleArm: fillFromHistory 脏现场落草稿并回填",
              tvFill.string == "arm-fill"
              && controller.lastRestoredBaseText == "arm-fill"
              && drafts.draft(for: testWindowID) == "arm-fill"
              && history.entries().contains {
                  $0.windowID == testWindowID && $0.text == "arm-dirty" && $0.status == .draft
              })
        controller.finishSubmission()

        // 25. moved-summon 守卫臂：app 身份缺失 / 非终端 / 终端但无 CG 帧 → 静默不开面板。
        //     生产分支靠 NSRunningApplication / TerminalRegistry / CGWindowList，注入缝后零真机依赖。
        InputBubblePreferences.isEnabled = true
        controller.phase = .idle
        controller.movedSummonAppProvider = { _ in nil }
        controller.summonForMovedWindow(windowID: testWindowID, pid: ghostPID, appName: nil)
        check("bubbleArm: moved-summon 无 app 身份静默",
              controller.phase == .idle && controller.panel == nil)
        controller.movedSummonAppProvider = { _ in
            (bundleID: "com.example.editor", name: "Editor")
        }
        controller.summonForMovedWindow(windowID: testWindowID, pid: ghostPID, appName: "Editor")
        check("bubbleArm: moved-summon 非终端静默",
              controller.phase == .idle && controller.panel == nil)
        controller.movedSummonAppProvider = { _ in
            (bundleID: "com.googlecode.iterm2", name: "iTerm2")
        }
        controller.summonCGBoundsProvider = { _ in nil }
        controller.summonForMovedWindow(windowID: testWindowID, pid: ghostPID, appName: "iTerm2")
        check("bubbleArm: moved-summon 无 CG 帧静默",
              controller.phase == .idle && controller.panel == nil)
        // 生产 fallback 两臂：NSRunningApplication 命中（Runner 自身，非终端）与未命中（死 pid）。
        controller.movedSummonAppProvider = nil
        controller.summonForMovedWindow(windowID: testWindowID, pid: ownRunnerPID2(), appName: "Runner")
        check("bubbleArm: moved-summon 生产探测命中但非终端",
              controller.phase == .idle && controller.panel == nil)
        controller.summonForMovedWindow(windowID: testWindowID, pid: ghostPID, appName: nil)
        check("bubbleArm: moved-summon 生产探测进程不存在静默",
              controller.phase == .idle && controller.panel == nil)
        // 生产 CG 探测臂：终端身份通过但 CGWindowList 查无此窗（假窗号）→ 静默。
        controller.movedSummonAppProvider = { _ in
            (bundleID: "com.googlecode.iterm2", name: "iTerm2")
        }
        controller.summonCGBoundsProvider = nil
        controller.summonForMovedWindow(
            windowID: UInt32.max - 3, pid: ghostPID, appName: "iTerm2")
        check("bubbleArm: moved-summon 生产 CG 探测无帧静默",
              controller.phase == .idle && controller.panel == nil)
        controller.movedSummonAppProvider = savedMovedSummonAppProvider
        controller.summonCGBoundsProvider = savedSummonCGBoundsProvider
    }
}
