import AppKit
import Carbon
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerCarbonHotKeySeamTests.swift
// 靶：HotKeyManager 的 Carbon 注册/分派全链（CarbonHotKeyEnvironment 注入）——
// 处理器安装与二次早退、C 回调三臂、主键/标题编辑/气泡/摆位注册四态、
// 气泡让位三种占用来源、摆位总开关与逐项失败、事件分派全分支。
// 零真实全局热键注册、零真实 HID、零生产偏好写入（偏好全走注入）。

final class CarbonHotKeySeamState: @unchecked Sendable {
    var installCalls = 0
    var installStatus: OSStatus = noErr
    var writeHandlerRef = true
    var installedCallback: EventHandlerUPP?
    var registered: [(keyCode: UInt32, modifiers: UInt32, id: UInt32, signature: OSType)] = []
    var registerFailures: Set<UInt32> = []
    var nextRef = 0x1000
    var unregistered: [OpaquePointer] = []
    var records: [String] = []
    var currentKey = HotKeyConfiguration(keyCode: UInt32(kVK_ANSI_Q), modifiers: UInt32(controlKey))
    var bubbleKey = HotKeyConfiguration(keyCode: UInt32(kVK_ANSI_X), modifiers: UInt32(controlKey))
    var titleEditorEnabled = false
    var layoutEnabled = false
    var layoutKeys: [LayoutAction: HotKeyConfiguration] = [:]
    var recording = false
    var readStatus: OSStatus = noErr
    var readID = EventHotKeyID()
    var triggers: [String] = []
}

extension RunnerHarness {

    private func makeCarbonHotKeyEnv(_ state: CarbonHotKeySeamState) -> CarbonHotKeyEnvironment {
        CarbonHotKeyEnvironment(
            installEventHandler: { callback, outRef in
                state.installCalls += 1
                state.installedCallback = callback
                if state.writeHandlerRef {
                    outRef.pointee = OpaquePointer(bitPattern: 0x2000 + state.installCalls)
                }
                return state.installStatus
            },
            registerHotKey: { keyCode, modifiers, hotKeyID, outRef in
                state.registered.append((keyCode, modifiers, hotKeyID.id, hotKeyID.signature))
                if state.registerFailures.contains(hotKeyID.id) {
                    return OSStatus(-1)
                }
                state.nextRef += 1
                outRef.pointee = OpaquePointer(bitPattern: state.nextRef)
                return noErr
            },
            unregisterHotKey: { ref in
                state.unregistered.append(ref)
                return noErr
            },
            readHotKeyID: { _ in (state.readStatus, state.readID) },
            recordCrashContext: { state.records.append($0) },
            currentHotKey: { state.currentKey },
            bubbleHotKey: { state.bubbleKey },
            titleEditorHotKeyEnabled: { state.titleEditorEnabled },
            layoutActionsEnabled: { state.layoutEnabled },
            layoutHotKey: { state.layoutKeys[$0] },
            shortcutRecording: { state.recording },
            triggerToggle: { state.triggers.append("toggle:\($0)") },
            triggerTitleEditor: { state.triggers.append("title") },
            triggerInputBubble: { state.triggers.append("bubble") },
            triggerLayoutAction: { state.triggers.append("layout:\($0.rawValue):\($1)") }
        )
    }

    private func resetCarbonHotKeyManager(_ manager: HotKeyManager) {
        manager.carbonEnvironmentOverride = nil
        manager.handlerRef = nil
        manager.hotKeyRef = nil
        manager.titleEditorHotKeyRef = nil
        manager.inputBubbleHotKeyRef = nil
        manager.layoutHotKeyRefs.removeAll()
        manager.shortcutStatusIsError = false
    }

    func runCarbonHotKeySeamTests() {
        print("\n=== CarbonHotKeySeam ===")
        let manager = HotKeyManager()
        let state = CarbonHotKeySeamState()
        let env = makeCarbonHotKeyEnv(state)
        defer { resetCarbonHotKeyManager(manager) }

        func resetState() {
            state.installCalls = 0
            state.installStatus = noErr
            state.writeHandlerRef = true
            state.installedCallback = nil
            state.registered = []
            state.registerFailures = []
            state.nextRef = 0x1000
            state.unregistered = []
            state.records = []
            state.currentKey = HotKeyConfiguration(keyCode: UInt32(kVK_ANSI_Q), modifiers: UInt32(controlKey))
            state.bubbleKey = HotKeyConfiguration(keyCode: UInt32(kVK_ANSI_X), modifiers: UInt32(controlKey))
            state.titleEditorEnabled = false
            state.layoutEnabled = false
            state.layoutKeys = [:]
            state.recording = false
            state.readStatus = noErr
            state.readID = EventHotKeyID()
            state.triggers = []
            resetCarbonHotKeyManager(manager)
        }

        // A. 处理器安装：首次安装、二次早退、失败不落 ref
        resetState()
        manager.installHandlerIfNeeded(environment: env)
        check("carbonSeam A1: 首次安装处理器写回 ref",
              state.installCalls == 1 && manager.handlerRef != nil)
        manager.installHandlerIfNeeded(environment: env)
        check("carbonSeam A2: 已有处理器时二次调用早退",
              state.installCalls == 1 && manager.handlerRef != nil)

        resetState()
        state.installStatus = OSStatus(-50)
        state.writeHandlerRef = false
        manager.installHandlerIfNeeded(environment: env)
        check("carbonSeam A3: 安装失败不落 handlerRef",
              state.installCalls == 1 && manager.handlerRef == nil)

        // B. C 回调三臂：缺 eventRef / 缺 userData / 正常转发（经 override 走假分派）
        resetState()
        manager.installHandlerIfNeeded(environment: env)
        if let callback = state.installedCallback {
            check("carbonSeam B1: 回调缺 eventRef 返回 eventNotHandledErr",
                  callback(nil, nil, nil) == OSStatus(eventNotHandledErr))
            let fakeEvent = OpaquePointer(bitPattern: 0x9000)
            check("carbonSeam B2: 回调缺 userData 返回 eventNotHandledErr",
                  callback(nil, fakeEvent, nil) == OSStatus(eventNotHandledErr))

            state.readID = EventHotKeyID(signature: manager.hotkeySignature, id: manager.hotkeyIdentifier)
            manager.carbonEnvironmentOverride = env
            let userData = UnsafeMutableRawPointer(Unmanaged.passUnretained(manager).toOpaque())
            let status = callback(nil, fakeEvent, userData)
            check("carbonSeam B3: 回调正常转发命中 toggle 分派",
                  status == noErr && state.triggers == ["toggle:carbon_hotkey"])
            manager.carbonEnvironmentOverride = nil
        } else {
            check("carbonSeam B1/B2/B3: 未捕获到回调，环境受限跳过", false)
        }

        // C. registerHotKey 成功：主键 + 标题编辑 + 气泡三连注册
        resetState()
        manager.registerHotKey(environment: env)
        check("carbonSeam C1: 主键/标题/气泡各注册一次",
              state.registered.count == 3
              && state.registered.map { $0.id } == [1, 2, 3])
        check("carbonSeam C2: 注册成功状态文案与错误位",
              manager.shortcutStatusMessage == "当前快捷键：⌃Q"
              && manager.shortcutStatusIsError == false)
        check("carbonSeam C3: 三个 ref 全部落位",
              manager.hotKeyRef != nil
              && manager.titleEditorHotKeyRef != nil
              && manager.inputBubbleHotKeyRef != nil)
        check("carbonSeam C4: 注册审计落 CrashContext 缝",
              state.records.contains { $0.hasPrefix("hotkey_register key=⌃Q status=0") })

        // D. 二次注册：先注销旧三 ref 再注册新的
        let firstRefs = [manager.hotKeyRef, manager.titleEditorHotKeyRef, manager.inputBubbleHotKeyRef].compactMap { $0 }
        state.registered = []
        manager.registerHotKey(environment: env)
        check("carbonSeam D1: 二次注册先注销旧三 ref",
              state.unregistered.count == 3 && Set(state.unregistered) == Set(firstRefs))
        check("carbonSeam D2: 二次注册重新注册三键",
              state.registered.count == 3)

        // E. 主键注册失败：错误位置起、ref 保持 nil、其余两键仍注册
        resetState()
        state.registerFailures = [1]
        manager.registerHotKey(environment: env)
        check("carbonSeam E1: 主键注册失败 → 错误文案与错误位",
              manager.shortcutStatusIsError
              && manager.shortcutStatusMessage == "快捷键注册失败：⌃Q"
              && manager.hotKeyRef == nil)
        check("carbonSeam E2: 主键失败不阻断标题/气泡注册",
              state.registered.map { $0.id } == [1, 2, 3]
              && manager.titleEditorHotKeyRef != nil
              && manager.inputBubbleHotKeyRef != nil)

        // F. 标题编辑键注册失败：仅该 ref 为空
        resetState()
        state.registerFailures = [2]
        manager.registerHotKey(environment: env)
        check("carbonSeam F1: 标题编辑注册失败 → ref 为空但主键成功",
              manager.titleEditorHotKeyRef == nil
              && manager.hotKeyRef != nil
              && manager.shortcutStatusIsError == false)

        // G. 气泡键让位：与主键同组合
        resetState()
        state.bubbleKey = state.currentKey
        manager.registerHotKey(environment: env)
        check("carbonSeam G1: 气泡键与主键撞车 → 不注册",
              state.registered.map { $0.id } == [1, 2]
              && manager.inputBubbleHotKeyRef == nil)

        // H. 气泡键让位：与标题编辑键同组合且开关开启
        resetState()
        state.titleEditorEnabled = true
        state.bubbleKey = HotKeyConfiguration.titleEditor
        manager.registerHotKey(environment: env)
        check("carbonSeam H1: 气泡键与标题编辑撞车 → 不注册",
              state.registered.map { $0.id } == [1, 2]
              && manager.inputBubbleHotKeyRef == nil)

        // I. 气泡键让位：与摆位键同组合且总开关开启
        resetState()
        state.layoutEnabled = true
        state.layoutKeys[.leftHalf] = state.bubbleKey
        manager.registerHotKey(environment: env)
        let bubbleRegistrations = state.registered.filter { $0.id == 3 }
        check("carbonSeam I1: 气泡键与摆位键撞车 → 不注册",
              bubbleRegistrations.isEmpty && manager.inputBubbleHotKeyRef == nil)

        // J. 气泡键注册失败：ref 为空
        resetState()
        state.registerFailures = [3]
        manager.registerHotKey(environment: env)
        check("carbonSeam J1: 气泡键注册失败 → ref 为空",
              manager.inputBubbleHotKeyRef == nil && state.registered.count == 3)

        // K. 摆位总开关关闭：只注销已有 ref、不注册
        resetState()
        let staleLayoutRef = OpaquePointer(bitPattern: 0x7000)!
        manager.layoutHotKeyRefs = [LayoutAction.leftHalf.carbonHotKeyID: staleLayoutRef]
        manager.registerLayoutHotKeys(environment: env)
        check("carbonSeam K1: 摆位关闭时注销旧 ref 并清表",
              state.unregistered == [staleLayoutRef] && manager.layoutHotKeyRefs.isEmpty)
        check("carbonSeam K2: 摆位关闭时不发生注册", state.registered.isEmpty)

        // L. 摆位总开关开启：成功注册 + 单项失败跳过
        resetState()
        state.layoutEnabled = true
        state.layoutKeys[.leftHalf] = HotKeyConfiguration(keyCode: UInt32(kVK_LeftArrow), modifiers: UInt32(controlKey | optionKey))
        state.layoutKeys[.rightHalf] = HotKeyConfiguration(keyCode: UInt32(kVK_RightArrow), modifiers: UInt32(controlKey | optionKey))
        state.registerFailures = [LayoutAction.rightHalf.carbonHotKeyID]
        manager.registerLayoutHotKeys(environment: env)
        check("carbonSeam L1: 摆位开启只落成功项",
              manager.layoutHotKeyRefs.keys.sorted() == [LayoutAction.leftHalf.carbonHotKeyID])
        check("carbonSeam L2: 摆位注册 id 走 100+index 槽位",
              state.registered.map { $0.id } == [LayoutAction.leftHalf.carbonHotKeyID, LayoutAction.rightHalf.carbonHotKeyID])

        // M. handleHotKeyEvent 全分支（注入 read + 触发）
        resetState()
        let fakeEvent = OpaquePointer(bitPattern: 0x9100)!

        state.readStatus = OSStatus(-2)
        check("carbonSeam M1: 读取参数失败原样返回",
              manager.handleHotKeyEvent(fakeEvent, environment: env) == OSStatus(-2)
              && state.triggers.isEmpty)

        state.readStatus = noErr
        state.readID = EventHotKeyID(signature: 0x4E4F5045, id: manager.hotkeyIdentifier)
        check("carbonSeam M2: 非本 app 签名直接放行",
              manager.handleHotKeyEvent(fakeEvent, environment: env) == noErr
              && state.triggers.isEmpty)

        state.readID = EventHotKeyID(signature: manager.hotkeySignature, id: manager.hotkeyIdentifier)
        state.recording = true
        check("carbonSeam M3: 录制期间让位不触发",
              manager.handleHotKeyEvent(fakeEvent, environment: env) == noErr
              && state.triggers.isEmpty)
        state.recording = false

        check("carbonSeam M4: 主键 id 触发 toggle",
              manager.handleHotKeyEvent(fakeEvent, environment: env) == noErr
              && state.triggers == ["toggle:carbon_hotkey"])
        state.triggers = []

        state.readID = EventHotKeyID(signature: manager.hotkeySignature, id: 2)
        check("carbonSeam M5: id=2 触发标题编辑",
              manager.handleHotKeyEvent(fakeEvent, environment: env) == noErr
              && state.triggers == ["title"])
        state.triggers = []

        state.readID = EventHotKeyID(signature: manager.hotkeySignature, id: 3)
        check("carbonSeam M6: id=3 触发输入气泡",
              manager.handleHotKeyEvent(fakeEvent, environment: env) == noErr
              && state.triggers == ["bubble"])
        state.triggers = []

        state.readID = EventHotKeyID(signature: manager.hotkeySignature, id: LayoutAction.leftHalf.carbonHotKeyID)
        check("carbonSeam M7: 摆位 id 触发对应动作",
              manager.handleHotKeyEvent(fakeEvent, environment: env) == noErr
              && state.triggers == ["layout:leftHalf:carbon_hotkey"])
        state.triggers = []

        state.readID = EventHotKeyID(signature: manager.hotkeySignature, id: 9_999)
        check("carbonSeam M8: 未知 id 不触发任何动作",
              manager.handleHotKeyEvent(fakeEvent, environment: env) == noErr
              && state.triggers.isEmpty)
    }
}
