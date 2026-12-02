import Carbon
import Foundation

// MARK: - Carbon 原语注入缝（B334 覆盖率补齐）
/// `installHandlerIfNeeded` / `registerHotKey` / `registerLayoutHotKeys` /
/// `handleHotKeyEvent` 的 Carbon 原语与偏好读取全可注入：默认 nil → 生产真实
/// InstallEventHandler / RegisterEventHotKey / GetEventParameter（行为与缝引入前
/// 逐行等价）。Runner 用假 ref / 假事件指针直测注册四态、摆位开关、事件分派全分支，
/// 零真实全局热键注册、零真实 HID、零生产偏好写入。
struct CarbonHotKeyEnvironment {
    var installEventHandler: @MainActor (EventHandlerUPP, UnsafeMutablePointer<EventHandlerRef?>) -> OSStatus
    var registerHotKey: @MainActor (UInt32, UInt32, EventHotKeyID, UnsafeMutablePointer<EventHotKeyRef?>) -> OSStatus
    var unregisterHotKey: @MainActor (EventHotKeyRef) -> OSStatus
    var readHotKeyID: @MainActor (EventRef) -> (status: OSStatus, id: EventHotKeyID)
    var recordCrashContext: @MainActor (String) -> Void
    var currentHotKey: @MainActor () -> HotKeyConfiguration
    var bubbleHotKey: @MainActor () -> HotKeyConfiguration
    var titleEditorHotKeyEnabled: @MainActor () -> Bool
    var layoutActionsEnabled: @MainActor () -> Bool
    var layoutHotKey: @MainActor (LayoutAction) -> HotKeyConfiguration?
    var shortcutRecording: @MainActor () -> Bool
    var triggerToggle: @MainActor (String) -> Void
    var triggerTitleEditor: @MainActor () -> Void
    var triggerInputBubble: @MainActor () -> Void
    var triggerLayoutAction: @MainActor (LayoutAction, String) -> Void
}

// MARK: - Carbon HotKey Registration
@MainActor
extension HotKeyManager {

    /// 生产依赖组装：全部走既有真实 Carbon / 偏好实现（行为与缝引入前逐行等价）。
    static func productionCarbonEnvironment(for manager: HotKeyManager) -> CarbonHotKeyEnvironment {
        CarbonHotKeyEnvironment(
            installEventHandler: { callback, outRef in
                var eventType = EventTypeSpec(
                    eventClass: OSType(kEventClassKeyboard),
                    eventKind: UInt32(kEventHotKeyPressed)
                )
                return InstallEventHandler(
                    GetApplicationEventTarget(),
                    callback,
                    1,
                    &eventType,
                    UnsafeMutableRawPointer(Unmanaged.passUnretained(manager).toOpaque()),
                    outRef
                )
            },
            registerHotKey: { keyCode, modifiers, hotKeyID, outRef in
                RegisterEventHotKey(
                    keyCode,
                    modifiers,
                    hotKeyID,
                    GetApplicationEventTarget(),
                    0,
                    outRef
                )
            },
            unregisterHotKey: { UnregisterEventHotKey($0) },
            readHotKeyID: { eventRef in
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    eventRef,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                return (status, hotKeyID)
            },
            recordCrashContext: { CrashContextRecorder.shared.record($0) },
            currentHotKey: { manager.currentHotKey },
            bubbleHotKey: { InputBubblePreferences.hotKey },
            titleEditorHotKeyEnabled: { TitleEditorPreferences.isHotKeyEnabled },
            layoutActionsEnabled: { LayoutPreferences.isEnabled },
            layoutHotKey: { manager.layoutTable.hotKey(for: $0) },
            shortcutRecording: { ShortcutRecordingState.isRecording },
            triggerToggle: { manager.triggerToggleIfNeeded(source: $0) },
            triggerTitleEditor: { HotKeyManager.triggerTitleEditor() },
            triggerInputBubble: { HotKeyManager.triggerInputBubble() },
            triggerLayoutAction: { manager.triggerLayoutActionIfNeeded($0, source: $1) }
        )
    }

    private func resolvedCarbonEnvironment(_ environment: CarbonHotKeyEnvironment?) -> CarbonHotKeyEnvironment {
        environment ?? carbonEnvironmentOverride ?? Self.productionCarbonEnvironment(for: self)
    }

    func installHandlerIfNeeded(environment: CarbonHotKeyEnvironment? = nil) {
        let env = resolvedCarbonEnvironment(environment)
        guard handlerRef == nil else {
            log(
                "[HotKey] installHandlerIfNeeded: handler already installed",
                level: .debug
            )
            return
        }
        log(
            "[HotKey] installHandlerIfNeeded: installing new handler",
            level: .debug
        )

        let callback: EventHandlerUPP = { _, eventRef, userData in
            guard let eventRef, let userData else {
                return OSStatus(eventNotHandledErr)
            }

            let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            return manager.handleHotKeyEvent(eventRef)
        }

        let installStatus = env.installEventHandler(callback, &handlerRef)

        log("Install hotkey handler status: \(installStatus)")
    }

    func registerHotKey(environment: CarbonHotKeyEnvironment? = nil) {
        let env = resolvedCarbonEnvironment(environment)
        // P-INST-140: Carbon 热键注册耗时（UnregisterEventHotKey 注销旧 + 2x RegisterEventHotKey 注册主热键 + Ctrl+T title editor + GetApplicationEventTarget；Carbon 系统调用，启动 + 偏好变更时调用）。
        #if PERF_INSTRUMENT
        let rhkStart = Date()
        defer {
            log("[HotKey] registerHotKey finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: rhkStart))
            ])
        }
        #endif
        let hotKey = env.currentHotKey()
        if let hotKeyRef {
            let unregisterStatus = env.unregisterHotKey(hotKeyRef)
            log("Unregister previous hotkey status: \(unregisterStatus)")
            self.hotKeyRef = nil
        }

        let hotKeyID = EventHotKeyID(signature: hotkeySignature, id: hotkeyIdentifier)
        let registerStatus = env.registerHotKey(
            hotKey.keyCode,
            hotKey.modifiers,
            hotKeyID,
            &hotKeyRef
        )

        shortcutStatusMessage = registerStatus == noErr
            ? "当前快捷键：\(hotKey.displayString)"
            : "快捷键注册失败：\(hotKey.displayString)"
        shortcutStatusIsError = registerStatus != noErr
        log("Register hotkey \(hotKey.displayString) status: \(registerStatus)")
        env.recordCrashContext("hotkey_register key=\(hotKey.displayString) status=\(registerStatus)")

        // Register title editor hotkey: Ctrl+T (keyCode 17)
        if let titleEditorHotKeyRef {
            _ = env.unregisterHotKey(titleEditorHotKeyRef)
            self.titleEditorHotKeyRef = nil
        }

        let titleEditorHotKeyID = EventHotKeyID(signature: hotkeySignature, id: 2)
        let titleEditorStatus = env.registerHotKey(
            17,
            UInt32(controlKey),
            titleEditorHotKeyID,
            &titleEditorHotKeyRef
        )

        if titleEditorStatus == noErr {
            log("[HotKey] Registered title editor Carbon hotkey Ctrl+T")
        } else {
            log("[HotKey] Failed to register title editor Carbon hotkey: \(titleEditorStatus)", level: .warn)
        }

        // B129/B162: Register input bubble Carbon hotkey（默认 ⌃X，设置页可自定义）
        // — 主键/摆位键占用时让位不注册（Carbon 同组合重复注册行为未定义，
        // 注册时一次性判定最稳）
        if let inputBubbleHotKeyRef {
            _ = env.unregisterHotKey(inputBubbleHotKeyRef)
            self.inputBubbleHotKeyRef = nil
        }
        let bubbleHotKey = env.bubbleHotKey()
        let bubbleClaimed = (hotKey.keyCode == bubbleHotKey.keyCode
            && hotKey.modifiers == bubbleHotKey.modifiers)
            || (env.titleEditorHotKeyEnabled()
                && bubbleHotKey.keyCode == HotKeyConfiguration.titleEditor.keyCode
                && bubbleHotKey.modifiers == HotKeyConfiguration.titleEditor.modifiers)
            || (env.layoutActionsEnabled()
                && LayoutAction.allCases.contains { action in
                    guard let layoutHotKey = env.layoutHotKey(action) else { return false }
                    return layoutHotKey.keyCode == bubbleHotKey.keyCode
                        && layoutHotKey.modifiers == bubbleHotKey.modifiers
                })
        if bubbleClaimed {
            log("[HotKey] Input bubble Carbon hotkey skipped: combo claimed by primary/layout/title binding", level: .debug)
        } else {
            let bubbleHotKeyID = EventHotKeyID(signature: hotkeySignature, id: 3)
            let bubbleStatus = env.registerHotKey(
                bubbleHotKey.keyCode,
                bubbleHotKey.modifiers,
                bubbleHotKeyID,
                &inputBubbleHotKeyRef
            )
            if bubbleStatus == noErr {
                log("[HotKey] Registered input bubble Carbon hotkey \(bubbleHotKey.displayString)")
            } else {
                log("[HotKey] Failed to register input bubble Carbon hotkey: \(bubbleStatus)", level: .warn)
            }
        }

        registerLayoutHotKeys(environment: env)
    }

    /// 注册全部摆位热键（action→hotkey 表）。总开关关闭时只注销不注册。
    func registerLayoutHotKeys(environment: CarbonHotKeyEnvironment? = nil) {
        let env = resolvedCarbonEnvironment(environment)
        for (_, ref) in layoutHotKeyRefs {
            _ = env.unregisterHotKey(ref)
        }
        layoutHotKeyRefs.removeAll()

        guard env.layoutActionsEnabled() else {
            log("[HotKey] Layout hotkeys disabled, skip registration")
            return
        }

        for action in LayoutAction.allCases {
            guard let hotKey = env.layoutHotKey(action) else { continue }
            var ref: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: hotkeySignature, id: action.carbonHotKeyID)
            let status = env.registerHotKey(
                hotKey.keyCode,
                hotKey.modifiers,
                hotKeyID,
                &ref
            )
            if status == noErr, let ref {
                layoutHotKeyRefs[action.carbonHotKeyID] = ref
            } else {
                log("[HotKey] Register layout hotkey failed", level: .warn, fields: [
                    "action": action.rawValue,
                    "key": hotKey.displayString,
                    "status": String(status)
                ])
            }
        }
        log("[HotKey] Layout hotkeys registered", fields: ["count": String(layoutHotKeyRefs.count)])
    }

    func handleHotKeyEvent(
        _ eventRef: EventRef,
        environment: CarbonHotKeyEnvironment? = nil
    ) -> OSStatus {
        let env = resolvedCarbonEnvironment(environment)
        // P-INST-142: Carbon 热键事件回调耗时（GetEventParameter 读 hotKeyID + 触发 triggerToggleIfNeeded/title editor；Carbon 热键仅在精确匹配注册组合时触发，无 keypress 刷屏问题，installHandlerIfNeeded 注册的 callback 路径）。
        #if PERF_INSTRUMENT
        let hkeStart = Date()
        defer {
            log("[HotKey] handleHotKeyEvent finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: hkeStart))
            ])
        }
        #endif
        let read = env.readHotKeyID(eventRef)
        let status = read.status
        let hotKeyID = read.id

        guard status == noErr else {
            log("[HotKey] Get event parameter failed: \(status)")
            return status
        }

        guard hotKeyID.signature == hotkeySignature else {
            return noErr
        }

        // B164 录制让位：Carbon 注册在系统层消费事件、无法放行给录制器，录制期间
        // 至少不触发动作，防录制已注册组合时引发 toggle/summon 副作用。
        if env.shortcutRecording() {
            return noErr
        }

        if hotKeyID.id == hotkeyIdentifier {
            log("[HotKey] Carbon hotkey \(env.currentHotKey().displayString) triggered")
            env.triggerToggle("carbon_hotkey")
            return noErr
        }

        if hotKeyID.id == 2 {
            env.triggerTitleEditor()
            return noErr
        }

        if hotKeyID.id == 3 {
            env.triggerInputBubble()
            return noErr
        }

        if let action = LayoutAction.action(forCarbonHotKeyID: hotKeyID.id) {
            env.triggerLayoutAction(action, "carbon_hotkey")
            return noErr
        }

        return noErr
    }
}
