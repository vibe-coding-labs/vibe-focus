// Tests/Runner/RunnerHotKeyRealMachineTests.swift — HotKeyManager 三件套真机 E2E（B244）。
// 归口：Tests/e2e/README（VIBEFOCUS_HOTKEY_E2E=1），证书签名 runner + 本机 AX 授权。
// 覆盖：Carbon 注册/注销全家族（primary + Ctrl+T + 输入气泡 + 摆位表）、CGEventTap
// 创建/使能/移除、Fallback monitors 安装/移除、handleFallbackEvent 合成事件只读路由。
// ⚠️ 安全红线：注册即系统级生效——测试窗口内注册主键/Ctrl+T/⌃X 与生产实例并存，
// ①全部断言在同方法内同步完成（暴露窗 <100ms）②立即全量注销③不做任何合成键击注入。
// 持久留白：handleHotKeyEvent 需真实 Carbon EventRef、tap 拦截语义（用户按键路由）归
// 生产观察。

import AppKit
import Carbon
import Foundation
@testable import VibeFocusKit

extension RunnerHarness {
    func runHotKeyRealMachineE2E() {
        guard ProcessInfo.processInfo.environment["VIBEFOCUS_HOTKEY_E2E"] == "1" else { return }
        print("\n=== HotKey 三件套真机 E2E ===")
        let manager = HotKeyManager.shared

        // 偏好隔离：摆位热键关（跳过摆位表注册）、通知关；Runner 自有 defaults 域
        let savedLayoutEnabled = LayoutPreferences.isEnabled
        let savedShortcut = manager.shortcutStatusMessage
        defer {
            LayoutPreferences.isEnabled = savedLayoutEnabled
            manager.shortcutStatusMessage = savedShortcut
        }
        LayoutPreferences.isEnabled = false
        // 真机通道：确保走生产 Carbon 原语（同进程前序域可能留下注入缝）。
        manager.carbonEnvironmentOverride = nil

        /// 全家族注销（A/B/G 共用）：真实 Carbon 注销 + 清零 ref，进程级注册不留尾。
        func unregisterAllHotKeys() {
            if let ref = manager.hotKeyRef { _ = UnregisterEventHotKey(ref) }
            manager.hotKeyRef = nil
            if let ref = manager.titleEditorHotKeyRef { _ = UnregisterEventHotKey(ref) }
            manager.titleEditorHotKeyRef = nil
            if let ref = manager.inputBubbleHotKeyRef { _ = UnregisterEventHotKey(ref) }
            manager.inputBubbleHotKeyRef = nil
            for (_, ref) in manager.layoutHotKeyRefs { _ = UnregisterEventHotKey(ref) }
            manager.layoutHotKeyRefs.removeAll()
        }

        // ===== A. Carbon 注册全家族 =====
        manager.installHandlerIfNeeded()
        check("hotkeyE2E: Carbon handler 已安装", manager.handlerRef != nil)
        manager.registerHotKey()
        check("hotkeyE2E: 主热键注册（hotKeyRef 非空）", manager.hotKeyRef != nil)
        check("hotkeyE2E: Ctrl+T 标题编辑热键注册", manager.titleEditorHotKeyRef != nil)
        check("hotkeyE2E: 状态文案为成功非错误",
              manager.shortcutStatusIsError == false
              && manager.shortcutStatusMessage.hasPrefix("当前快捷键"))

        // ===== A2. 二次注册（B373）：覆盖「先注销旧 ref 再注册」的真实 Carbon 路径 =====
        manager.registerHotKey()
        check("hotkeyE2E: 二次注册后全家族仍在位",
              manager.hotKeyRef != nil && manager.titleEditorHotKeyRef != nil)

        // ===== B. 立即全量注销（进程级注册不留尾）=====
        unregisterAllHotKeys()
        check("hotkeyE2E: 全家族注销清零", manager.hotKeyRef == nil
              && manager.titleEditorHotKeyRef == nil && manager.inputBubbleHotKeyRef == nil
              && manager.layoutHotKeyRefs.isEmpty)

        // ===== C. Fallback monitors 安装/移除（被动监听，立即成对操作）=====
        manager.installFallbackMonitors()
        check("hotkeyE2E: global+local monitor 已安装",
              manager.globalMonitor != nil && manager.localMonitor != nil)

        // ===== D. handleFallbackEvent 合成事件只读路由（非匹配键 → ignore 返回 false）=====
        let stray = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: 120)  // F 键+零修饰：不匹配任何已配置路由
        let strayHandled = stray.map { manager.handleFallbackEvent($0, source: "vf-e2e") } ?? true
        check("hotkeyE2E: 非匹配键 → 路由 ignore 返回 false", strayHandled == false)

        manager.removeFallbackMonitors()
        check("hotkeyE2E: monitors 成对移除清零",
              manager.globalMonitor == nil && manager.localMonitor == nil)

        // ===== E. CGEventTap 创建/使能/移除 =====
        // B244：以真实 AX 探针置位（AXIsProcessTrustedWithOptions 与生产 checkAccessibility
        // 同一调用）——accessibilityStatus 由 AX 掉授权轮询异步刷新，E2E 显式同步置位后
        // 才能打穿 tap 创建机器。tap 创建即系统级生效，断言后立即移除。
        // B373：无论探针结果都强制置位再调用一次真实 setupCGEventTap——有 AX 时创建
        // 真实 tap（随即移除）；无 AX 的托管 runner 上 CGEvent.tapCreate 如实返回 nil，
        // 覆盖降级分支。两条路径都只断言真实结果，不伪造创建成功。
        let axTrusted = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": false] as CFDictionary)
        let savedAccessibility = manager.accessibilityStatus
        manager.accessibilityStatus = true
        defer { manager.accessibilityStatus = savedAccessibility }
        let tapOK = manager.setupCGEventTap()
        if tapOK {
            check("hotkeyE2E: CGEventTap 创建成功（tap+runLoopSource 非空）",
                  manager.eventTap != nil && manager.runLoopSource != nil)
            // B373：真实 tap 在位时打穿 reenable 自愈成功分支（tapEnable + tapIsEnabled
            // + 记录），随后按既有顺序移除。
            manager.reenableEventTap(reason: "e2e_probe")
            check("hotkeyE2E: 真实 tap reenable 自愈成功分支", manager.eventTap != nil)
            // 立即移除：禁使能 → 摘 runloop source → 失效 mach port
            if let tap = manager.eventTap {
                CGEvent.tapEnable(tap: tap, enable: false)
            }
            if let source = manager.runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            }
            if let tap = manager.eventTap {
                CFMachPortInvalidate(tap)
            }
            manager.eventTap = nil
            manager.runLoopSource = nil
            check("hotkeyE2E: CGEventTap 已移除清零",
                  manager.eventTap == nil && manager.runLoopSource == nil)
        } else {
            // 无 AX 的托管 runner：tapCreate 返回 nil。若极少数情况 tap 建成但
            // runloop source 失败，也要先失效再断言，不留半初始化 mach port。
            if let tap = manager.eventTap {
                CFMachPortInvalidate(tap)
                manager.eventTap = nil
            }
            manager.runLoopSource = nil
            check("hotkeyE2E: tap 创建降级（AX 探针=\(axTrusted) 时 tapCreate 返回 nil，无残留）",
                  manager.eventTap == nil && manager.runLoopSource == nil)
        }

        // ===== F. 二次安装幂等（handler 幂等守卫）=====
        manager.installHandlerIfNeeded()
        check("hotkeyE2E: handler 二次安装幂等", manager.handlerRef != nil)

        // ===== G. 生产启动编排 setup()（B373）=====
        // 真实入口整体走一遍：refreshAccessibilityStatus → setupCGEventTap（无 AX 时
        // 如实降级）→ installHandler（幂等守卫）→ registerHotKey 全家族 →
        // tap/monitor 二选一。随后全量清场；不新增窗口、不做合成键击注入。
        manager.setup()
        check("hotkeyE2E: setup() 后 handler 与主热键在位",
              manager.handlerRef != nil && manager.hotKeyRef != nil)
        unregisterAllHotKeys()
        manager.removeFallbackMonitors()
        if let source = manager.runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        if let tap = manager.eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        manager.eventTap = nil
        manager.runLoopSource = nil
        manager.cgEventTapActive = false
        check("hotkeyE2E: setup() 清场归零（热键/monitors/tap）",
              manager.hotKeyRef == nil && manager.titleEditorHotKeyRef == nil
              && manager.inputBubbleHotKeyRef == nil && manager.layoutHotKeyRefs.isEmpty
              && manager.globalMonitor == nil && manager.localMonitor == nil
              && manager.eventTap == nil && manager.runLoopSource == nil)
    }
}
