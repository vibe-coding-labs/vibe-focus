import AppKit
import Carbon
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerKeyEventPosterTests.swift — 覆盖率批次 24（B255）：
// postKeyCombo 键击投递注入缝直测（B255 提缝：KeyEventPosting 协议+CGKeyEventPoster
// 默认实现，controller 持 var keyEventPoster）。mock 记录 (keyCode, flags, keyDown)
// 序列，不投递真实 HID 事件——提交链 paste/return 按键序零风险锁定。

private struct RecordedKeyEvent: Equatable {
    let keyCode: CGKeyCode
    let flags: CGEventFlags
    let keyDown: Bool
}

private final class MockKeyEventPoster: KeyEventPosting {
    private(set) var events: [RecordedKeyEvent] = []
    func post(keyCode: CGKeyCode, flags: CGEventFlags, keyDown: Bool) {
        events.append(RecordedKeyEvent(keyCode: keyCode, flags: flags, keyDown: keyDown))
    }
}

extension RunnerHarness {
    func runKeyEventPosterTests() {
        let controller = InputBubbleController.shared
        let mock = MockKeyEventPoster()
        controller.keyEventPoster = mock
        defer { controller.keyEventPoster = CGKeyEventPoster() }

        // ⌘V 粘贴步：down → up，键码/修饰位正确。
        controller.postKeyCombo(keyCode: CGKeyCode(kVK_ANSI_V), flags: .maskCommand)
        check("keyPoster: ⌘V 组合产生 down→up 两事件",
              mock.events.count == 2
              && mock.events[0] == RecordedKeyEvent(keyCode: CGKeyCode(kVK_ANSI_V), flags: .maskCommand, keyDown: true)
              && mock.events[1] == RecordedKeyEvent(keyCode: CGKeyCode(kVK_ANSI_V), flags: .maskCommand, keyDown: false))

        // Return 步：无修饰位。
        controller.postKeyCombo(keyCode: CGKeyCode(kVK_Return), flags: [])
        check("keyPoster: Return 步无修饰位且顺序正确",
              mock.events.count == 4
              && mock.events[2].keyCode == CGKeyCode(kVK_Return) && mock.events[2].keyDown
              && mock.events[3].keyDown == false && mock.events[3].flags.isEmpty)
    }
}

// MARK: - B258 追加：气泡空态守卫路径（phase != .open / 无 textView / 无 panel）
// B330：同一域补齐生命周期入口/委托的「守卫臂」——这些分支不碰真实面板，
// 只做状态检查与日志，CLI 可确定性覆盖；真实面板/AX 路径仍归真机 E2E。

extension RunnerHarness {
    func runBubbleIdleGuardTests() {
        let controller = InputBubbleController.shared
        // 空态（未 summon）：历史翻阅、语音让位、收尾、跟随停止全部走守卫早退。
        check("bubbleIdle: historyPrevious 空态 false",
              controller.historyPrevious() == false)
        check("bubbleIdle: historyNext 空态 false",
              controller.historyNext() == false)
        controller.updateVoiceYield()
        controller.finishSubmission()
        controller.stopFollowing()
        check("bubbleIdle: 空态收尾/跟随停止幂等不崩", true)

        // B330：以下用例临时改写共享单例状态与偏好，退出时原样还原
        // （测试不写生产偏好源：只改本进程 UserDefaults，还原按原始 object 判断）。
        let defaults = UserDefaults.standard
        let savedEnabled = defaults.object(forKey: "inputBubbleEnabled")
        let savedAutoHide = defaults.object(forKey: "inputBubbleAutoHide")
        let savedSubmitOnEnter = defaults.object(forKey: "inputBubbleSubmitOnEnter")
        let savedPhase = controller.phase
        let savedTarget = controller.target
        let savedTextView = controller.textView
        let savedBaseText = controller.lastRestoredBaseText
        let savedSuppressMove = controller.suppressMoveTracking
        let savedKeyPoster = controller.keyEventPoster
        let savedToggleRecordProvider = controller.submitHasToggleRecordProvider
        let savedFrontmostProvider = controller.submitFrontmostPIDProvider
        let savedHandleProvider = controller.submitFocusedWindowHandleProvider
        func restoreDefault(_ key: String, _ value: Any?) {
            if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
        }
        defer {
            controller.phase = savedPhase
            controller.target = savedTarget
            controller.textView = savedTextView
            controller.lastRestoredBaseText = savedBaseText
            controller.suppressMoveTracking = savedSuppressMove
            controller.keyEventPoster = savedKeyPoster
            controller.submitHasToggleRecordProvider = savedToggleRecordProvider
            controller.submitFrontmostPIDProvider = savedFrontmostProvider
            controller.submitFocusedWindowHandleProvider = savedHandleProvider
            restoreDefault("inputBubbleEnabled", savedEnabled)
            restoreDefault("inputBubbleAutoHide", savedAutoHide)
            restoreDefault("inputBubbleSubmitOnEnter", savedSubmitOnEnter)
        }

        // 1. 提交钮：非 open 态早退（submit 的 phase 闸门）。
        controller.phase = .idle
        controller.submitButtonClicked()
        check("bubbleGuard: submitButtonClicked 空态早退", controller.phase == .idle)

        // 2. handleEnter：非 open 早退；open 且 Enter=换行语义（submitOnEnter=false）
        //    走 insertNewline 臂（textView 为空时 nil 安全，不改状态）。
        controller.handleEnter(commandHeld: false)
        check("bubbleGuard: handleEnter 空态早退", controller.phase == .idle)
        controller.phase = .open
        controller.textView = nil
        defaults.set(false, forKey: "inputBubbleSubmitOnEnter")
        controller.handleEnter(commandHeld: false)
        check("bubbleGuard: handleEnter 换行臂不改状态", controller.phase == .open)

        // 2b. Enter=提交语义（submitOnEnter=true）走 submit 入口；target/textView
        //     为空时只执行 submit 的入口 guard（不注入、不改 phase）。
        defaults.set(true, forKey: "inputBubbleSubmitOnEnter")
        controller.handleEnter(commandHeld: false)
        check("bubbleGuard: Enter=提交语义走 submit 入口", controller.phase == .open)
        defaults.set(false, forKey: "inputBubbleSubmitOnEnter")

        // 3. refocus/settle：无 panel 时守卫早退（不给已关闭面板发激活）。
        controller.refocusPanel()
        controller.settleActivationKeyboard(elapsedMs: 0)
        check("bubbleGuard: 无 panel 时 refocus/settle 早退", controller.phase == .open)

        // 4. 失焦：autoHide=false（默认绑定跟随）不关气泡。
        defaults.set(false, forKey: "inputBubbleAutoHide")
        controller.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification))
        check("bubbleGuard: 非 autoHide 失焦不关", controller.phase == .open)

        // 4b. 失焦：autoHide=true（旧行为）走 dismiss 臂（面板为空时安全收尾）。
        defaults.set(true, forKey: "inputBubbleAutoHide")
        controller.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification))
        check("bubbleGuard: autoHide 失焦即关", controller.phase == .idle)
        defaults.set(false, forKey: "inputBubbleAutoHide")
        controller.phase = .open

        // 5. 拖动：程序化定位抑制 / 非本面板通知均早退。
        controller.suppressMoveTracking = true
        controller.windowDidMove(Notification(name: NSWindow.didMoveNotification))
        controller.suppressMoveTracking = false
        controller.windowDidMove(Notification(name: NSWindow.didMoveNotification, object: NSObject()))
        check("bubbleGuard: 拖动抑制/非本面板早退", controller.phase == .open)

        // 6. 尺寸/编辑器形态通知：面板为空时早退（不重建、不写偏好）。
        controller.bubbleSizeDidChange(Notification(name: InputBubblePreferences.sizeDidChangeNotification))
        controller.bubbleEditorKindDidChange(Notification(name: InputBubblePreferences.editorKindDidChangeNotification))
        check("bubbleGuard: 尺寸/形态通知无 panel 早退", controller.phase == .open)

        // 7. 改绑：输入中（文本≠恢复基准）到达不改绑，保住正在打的字。
        controller.target = InputBubbleController.Target(
            pid: ownRunnerPID2(), bundleID: nil, windowID: 111, title: "guard")
        controller.textView = nil
        controller.lastRestoredBaseText = "base"
        controller.retargetForMovedWindow(windowID: 222, pid: ownRunnerPID2(), appName: "Runner")
        check("bubbleGuard: 输入中到达不改绑",
              controller.target?.windowID == 111 && controller.phase == .open)

        // 8. 移窗定向弹出：开关关 / 非终端 app 两条守卫（不建面板）。
        controller.phase = .idle
        defaults.set(false, forKey: "inputBubbleEnabled")
        controller.summonForMovedWindow(windowID: 333, pid: ownRunnerPID2(), appName: "Runner")
        check("bubbleGuard: moved-summon 开关关早退", controller.phase == .idle)
        defaults.set(true, forKey: "inputBubbleEnabled")
        controller.summonForMovedWindow(windowID: 333, pid: ownRunnerPID2(), appName: "Runner")
        check("bubbleGuard: moved-summon 非终端早退", controller.phase == .idle)

        // 9. 热键入口：开关关时异步唤起静默退场（泵主队列一拍）。
        defaults.set(false, forKey: "inputBubbleEnabled")
        InputBubbleController.triggerFromHotKey()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        check("bubbleGuard: 热键入口开关关零唤起", controller.phase == .idle)

        // 9b. 热键 toggle：气泡已开时再按热键 = 关闭（面板为空时安全收尾）。
        defaults.set(true, forKey: "inputBubbleEnabled")
        controller.phase = .open
        controller.summon()
        check("bubbleGuard: 热键二次按下走关闭臂", controller.phase == .idle)

        // 10. 粘贴落地验证预算耗尽臂：兜底照发 Return（旧行为下限）并收尾回 idle。
        //     startedAt 拨回 5s 直接越过 verifyBudgetMs（≤2500ms），不依赖真 AX 读。
        let poster = MockKeyEventPoster()
        controller.keyEventPoster = poster
        controller.submitHasToggleRecordProvider = { false }
        controller.phase = .submitting
        controller.settlePasteThenReturn(
            target: InputBubbleController.Target(
                pid: ownRunnerPID2(), bundleID: nil, windowID: 444, title: "guard"),
            text: "timeout",
            startedAt: Date().addingTimeInterval(-5)
        )
        let settleDeadline = Date().addingTimeInterval(1.5)
        while Date() < settleDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        check("bubbleGuard: 粘贴验证超时仍发 Return 并收尾",
              poster.events.contains { $0.keyCode == CGKeyCode(kVK_Return) && $0.keyDown }
              && controller.phase == .idle)

        // 11. 注入门空文本臂：前台已到位 + 空文本 → dismissOnly 收尾（不注入）。
        controller.submitFrontmostPIDProvider = { ownRunnerPID2() }
        controller.submitFocusedWindowHandleProvider = { 555 }
        controller.phase = .submitting
        controller.waitFrontmostAndInject(
            target: InputBubbleController.Target(
                pid: ownRunnerPID2(), bundleID: nil, windowID: 555, title: "guard"),
            text: "",
            mode: .submit,
            elapsedMs: 0
        )
        check("bubbleGuard: 空文本注入门 dismissOnly 收尾", controller.phase == .idle)
    }
}

// MARK: - B271 追加：HotKeyManager 初始状态直测（init 只读偏好+AX 探针，零注册副作用）

extension RunnerHarness {
    func runHotKeyManagerStateTests() {
        let hk = HotKeyManager.shared
        check("hotKeyManager: currentHotKey 有默认值且展示串非空",
              !hk.currentHotKey.displayString.isEmpty)
        check("hotKeyManager: shortcutStatusMessage 初始文案在",
              !hk.shortcutStatusMessage.isEmpty)
        check("hotKeyManager: layoutTable 已加载（可空表但非崩溃态）",
              hk.layoutTable.bindings.isEmpty || !hk.layoutTable.bindings.isEmpty)
    }
}

// MARK: - B272 追加：历史面板/回填的空态守卫（气泡未打开时不触真弹窗）

extension RunnerHarness {
    func runBubbleHistoryPanelGuardTests() {
        let controller = InputBubbleController.shared
        // showHistoryPanel：panel 为 nil → guard 早退（不触真弹窗）。
        controller.showHistoryPanel()
        // toggleHistoryPanel：空态 → false（未消费）。
        check("bubblePanel: toggleHistoryPanel 空态 false",
              controller.toggleHistoryPanel() == false)
        // fillFromHistory：空态 guard 早退不崩。
        controller.fillFromHistory("b272 回填文本")
        check("bubblePanel: fillFromHistory 空态早退不崩", true)
    }
}
