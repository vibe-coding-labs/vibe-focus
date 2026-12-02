import AppKit
import Foundation

/// B352 测试缝：findWindowByPID 的 AX 读取原语可注入。默认 nil → 生产真实
/// AX 调用；Runner 注入假元素/假句柄/假状态码即可离线直测聚焦快路径、全量
/// 遍历命中与查询失败三条臂，零真实 AX 属性读取。
struct WindowLookupEnvironment {
    var focusedWindow: (pid_t) -> AXUIElement?
    var windowHandle: (AXUIElement) -> UInt32?
    /// 返回 (AX 状态码, 窗口列表)；状态非 success 时列表为 nil（与生产读取一致）。
    var windowsList: (pid_t) -> (status: AXError, windows: [AXUIElement]?)
}

/// B355 测试缝：focusWindowByCGWindowID 的 CG 列表读取、AX 查找与
/// raise/focus 写原语可注入。默认 nil → 生产真实实现；Runner 注入假列表/假元素
/// 即可离线穷尽「CG 未命中 / AX 未找到 / focus 成功 / focus 失败」四臂，
/// 零真实 CG 枚举、零 AX 写入。
struct FocusWindowEnvironment {
    var cgWindowList: () -> [[String: Any]]
    var findWindow: (pid_t, UInt32) -> AXUIElement?
    var raise: (AXUIElement) -> Void
    var setFocused: (AXUIElement) -> Bool
}

extension WindowManager {

    /// 通过 CGWindowID focus 窗口 — yabai focus 失败时的 fallback。
    /// 使用 AXUIElement raise + focus，不依赖 Carbon 私有 API。
    func focusWindowByCGWindowID(
        _ windowID: UInt32,
        environment: FocusWindowEnvironment? = nil
    ) -> Bool {
        let env = environment ?? FocusWindowEnvironment(
            cgWindowList: { CGWindowListCopyWindowInfo(.optionAll, 0) as? [[String: Any]] ?? [] },
            findWindow: { pid, id in self.findWindowByPID(pid, windowID: id) },
            raise: { _ = AXUIElementPerformAction($0, kAXRaiseAction as CFString) },
            setFocused: { window in
                AXUIElementSetAttributeValue(
                    window, kAXFocusedAttribute as CFString, true as CFTypeRef) == .success
            }
        )
        // P-INST-22: focusWindowByCGWindowID 内部细分（cgListMs 非阻塞 ~5ms，axLookupMs findWindowByPID，axFocusMs AX raise+focus 可能阻塞）。
        let cgListStart = Date()
        // 从 CGWindowList 获取窗口的 PID
        let cgWindows = env.cgWindowList()
        guard let match = cgWindows.first(where: {
            ($0[kCGWindowNumber as String] as? Int) == Int(windowID)
        }), let pid = match[kCGWindowOwnerPID as String] as? pid_t else {
            log("[WindowManager] focusWindowByCGWindowID: window not found in CG list", level: .warn, fields: [
                "windowID": String(windowID)
            ])
            return false
        }
        let cgListMs = elapsedMilliseconds(since: cgListStart)

        // 找到 AX element
        let axLookupStart = Date()
        guard let axWindow = env.findWindow(pid, windowID) else {
            log("[WindowManager] focusWindowByCGWindowID: AX element not found", level: .warn, fields: [
                "windowID": String(windowID), "pid": String(pid),
                "cgListMs": String(cgListMs), "axLookupMs": String(elapsedMilliseconds(since: axLookupStart))
            ])
            return false
        }
        let axLookupMs = elapsedMilliseconds(since: axLookupStart)

        // raise + focus
        let axFocusStart = Date()
        env.raise(axWindow)
        let success = env.setFocused(axWindow)
        let axFocusMs = elapsedMilliseconds(since: axFocusStart)
        log("[WindowManager] focusWindowByCGWindowID result", level: success ? .debug : .warn, fields: [
            "windowID": String(windowID), "pid": String(pid),
            "cgListMs": String(cgListMs), "axLookupMs": String(axLookupMs), "axFocusMs": String(axFocusMs),
            "success": String(success)
        ])
        return success
    }

    /// Get the AXUIElement for the currently focused window of a given application.
    ///
    /// Queries `kAXFocusedWindowAttribute` on the application's AX element.
    /// Can block 1-2s when the window is on a secondary screen with independent Spaces.
    ///
    /// - Parameter pid: Process identifier of the target application
    /// - Returns: AXUIElement of the focused window, or nil if unavailable
    func focusedWindow(for pid: pid_t) -> AXUIElement? {
        // P-INST-52: AX focusedWindow 读取耗时（kAXFocusedWindowAttribute；resolveWindow fast path / hook 路径调用，跨屏可阻塞 1-2s；slow-op ≥50ms warn）。
        #if PERF_INSTRUMENT
        let fwAxStart = Date()
        #endif
        let appElement = AXUIElementCreateApplication(pid)
        var windowRef: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &windowRef)
        #if PERF_INSTRUMENT
        let fwDurMs = elapsedMilliseconds(since: fwAxStart)
        if fwDurMs >= 50 {
            log("[WindowManager] focusedWindow slow AX", level: .warn, fields: ["pid": String(pid), "durationMs": String(fwDurMs)])
        }
        #endif
        guard status == .success, let windowRef else {
            log(
                "[WindowManager] focusedWindow: AX query failed",
                level: .debug,
                fields: [
                    "pid": String(pid),
                    "axStatus": String(status.rawValue)
                ]
            )
            return nil
        }
        return unsafeBitCast(windowRef, to: AXUIElement.self)
    }

    /// Find an AXUIElement window by PID and CGWindowID.
    ///
    /// Uses a focused-window fast path: if the target windowID matches the app's
    /// currently focused window, returns immediately without full AX enumeration.
    /// Falls back to full `kAXWindowsAttribute` traversal when the fast path misses.
    /// See `feedback_window_lookup_perf` for the performance rationale.
    ///
    /// - Parameters:
    ///   - pid: Process identifier of the target application
    ///   - windowID: CGWindowID to match (must be non-nil for any lookup)
    /// - Returns: Matching AXUIElement, or nil if not found
    /// 生产入口（`RestoreWindowOperating` 协议见证）：environment 恒为生产真实 AX。
    func findWindowByPID(_ pid: pid_t, windowID: UInt32?) -> AXUIElement? {
        findWindowByPID(pid, windowID: windowID, environment: nil)
    }

    /// 注入缝重载（B352）：`environment` 非 nil 时全部 AX 读取走注入实现。
    func findWindowByPID(_ pid: pid_t, windowID: UInt32?, environment: WindowLookupEnvironment?) -> AXUIElement? {
        let env = environment ?? WindowLookupEnvironment(
            focusedWindow: { self.focusedWindow(for: $0) },
            windowHandle: { self.windowHandle(for: $0) },
            windowsList: { pid in
                let appElement = AXUIElementCreateApplication(pid)
                var windowsRef: CFTypeRef?
                let status = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef)
                let windows = status == .success ? (windowsRef as? [AXUIElement]) : nil
                return (status, windows)
            }
        )
        guard let windowID else { return nil }
        // P-INST-21: findWindowByPID 耗时（fast path 应 <5ms，全量遍历 fallback 跨屏阻塞可 ~2s，restore gap3 归因关键）。
        let fwpStart = Date()
        log(
            "[WindowManager] findWindowByPID called",
            level: .debug,
            fields: ["pid": String(pid), "windowID": String(windowID)]
        )
        // Fast path：若该窗口是 pid 的当前聚焦窗口，直接返回，跳过全量 AX windows 遍历。
        // restore 路径中，被 restore 的窗口通常是聚焦窗口（用户刚 toggle 它到主屏再送回）。
        // 全量 kAXWindowsAttribute 遍历在 space 动画/跨屏时阻塞（实测 restore 偶发 ~2s）。
        // 聚焦窗口的精确 windowID 匹配与全量遍历结果等价（聚焦窗口必在 windows 列表内，
        // 全量遍历也会返回它）。不聚焦时 fallback 到全量遍历，行为不变。
        // 注意：这里不做 title/number fallback（区别于 resolveWindow），保持精确 windowID 匹配语义。
        if let focused = env.focusedWindow(pid),
           let focusedID = env.windowHandle(focused),
           focusedID == windowID {
            log(
                "[WindowManager] findWindowByPID: focused fast path hit",
                level: .debug,
                fields: [
                    "pid": String(pid), "windowID": String(windowID),
                    "durationMs": String(elapsedMilliseconds(since: fwpStart)),
                    "path": "fast"
                ]
            )
            return focused
        }
        let (status, windowsList) = env.windowsList(pid)
        guard status == .success, let windows = windowsList else {
            log(
                "[WindowManager] findWindowByPID: AX windows query failed",
                level: .debug,
                fields: ["pid": String(pid), "axStatus": String(status.rawValue)]
            )
            return nil
        }
        let found = windows.first { window in
            env.windowHandle(window) == windowID
        }
        log(
            "[WindowManager] findWindowByPID result",
            level: .debug,
            fields: [
                "pid": String(pid),
                "windowID": String(windowID),
                "windowsChecked": String(windows.count),
                "found": String(found != nil),
                "durationMs": String(elapsedMilliseconds(since: fwpStart)),
                "path": "fallback"
            ]
        )
        return found
    }
}
