import AppKit
import ApplicationServices
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerWindowAXResolveSeamTests.swift
// B352：WindowManager.resolveWindow 四级匹配路径注入直测（AX 原语全可注入）：
// ①fast（focused 命中即返回，不再全量枚举）；②exactID 全量扫描；
// ③windowNumber 匹配；④title trim 后精确匹配；⑤none 兜底（含空标题守卫）。
// 纪律：AXUIElement 仅作不透明令牌（系统级/本进程元素，零属性读取、零真实窗口操作）。

extension RunnerHarness {
    func runWindowAXResolveSeamTests() {
        let manager = WindowManager()
        let e1 = AXUIElementCreateSystemWide()
        let e2 = AXUIElementCreateApplication(ProcessInfo.processInfo.processIdentifier)

        func identity(windowID: UInt32, windowNumber: Int? = nil, title: String? = nil) -> WindowIdentity {
            WindowIdentity(
                windowID: windowID, pid: 4242, bundleIdentifier: "com.apple.Terminal",
                appName: "Terminal", windowNumber: windowNumber, title: title)
        }

        func env(
            focused: AXUIElement?,
            handles: [(AXUIElement, UInt32?)] = [],
            windows: [AXUIElement] = [],
            numbers: [(AXUIElement, Int?)] = [],
            titles: [(AXUIElement, String?)] = [],
            onAllWindows: (() -> Void)? = nil
        ) -> WindowResolutionEnvironment {
            WindowResolutionEnvironment(
                focusedWindow: { _ in focused },
                windowHandle: { el in handles.first(where: { CFEqual($0.0, el) })?.1 ?? nil },
                allWindows: { _ in if let onAllWindows { onAllWindows() }; return windows },
                windowNumber: { el in numbers.first(where: { CFEqual($0.0, el) })?.1 ?? nil },
                title: { el in titles.first(where: { CFEqual($0.0, el) })?.1 ?? nil }
            )
        }

        // ===== ① fast path：focused 句柄即目标 → 直接返回，不触发全量枚举 =====
        var allWindowsCalled = false
        let fast = manager.resolveWindow(
            identity: identity(windowID: 11),
            environment: env(
                focused: e1, handles: [(e1, 11)], windows: [e2],
                onAllWindows: { allWindowsCalled = true }))
        check("windowAXResolve: fast path 命中且跳过全量枚举",
              fast.map { CFEqual($0, e1) } == true && !allWindowsCalled)

        // ===== ② exactID 全量扫描：focused 句柄失配 → 遍历到目标句柄 =====
        let exact = manager.resolveWindow(
            identity: identity(windowID: 11),
            environment: env(
                focused: e1, handles: [(e1, 99), (e2, 11)], windows: [e1, e2]))
        check("windowAXResolve: exactID_scan 命中目标句柄",
              exact.map { CFEqual($0, e2) } == true)

        // ===== ③ windowNumber 匹配：句柄全失配 → 按 CGWindowNumber 命中 =====
        let byNumber = manager.resolveWindow(
            identity: identity(windowID: 11, windowNumber: 42),
            environment: env(
                focused: nil, windows: [e1], numbers: [(e1, 42)]))
        check("windowAXResolve: windowNumber 路径命中",
              byNumber.map { CFEqual($0, e1) } == true)

        // ===== ④ title 匹配：trim 后精确命中（windowNumber 缺省跳过） =====
        let byTitle = manager.resolveWindow(
            identity: identity(windowID: 11, title: "Hello World"),
            environment: env(
                focused: nil, windows: [e1], titles: [(e1, "  Hello World \n")]))
        check("windowAXResolve: title trim 精确匹配命中",
              byTitle.map { CFEqual($0, e1) } == true)

        // ===== ⑤ none 兜底：空标题守卫 + 全失配 → nil =====
        let blankTitle = manager.resolveWindow(
            identity: identity(windowID: 11, title: "   "),
            environment: env(focused: nil, windows: [e1], titles: [(e1, "   ")]))
        let nothing = manager.resolveWindow(
            identity: identity(windowID: 11, windowNumber: 42, title: "X"),
            environment: env(focused: nil, windows: [e1], numbers: [(e1, 7)], titles: [(e1, "Y")]))
        check("windowAXResolve: 空标题守卫与全失配均返回 nil",
              blankTitle == nil && nothing == nil)
    }

    // MARK: - B352：findWindowByPID 三臂直测

    func runWindowLookupSeamTests() {
        let manager = WindowManager()
        let e1 = AXUIElementCreateSystemWide()
        let e2 = AXUIElementCreateApplication(ProcessInfo.processInfo.processIdentifier)

        func env(
            focused: AXUIElement?,
            handles: [(AXUIElement, UInt32?)] = [],
            windows: [AXUIElement]? = [],
            status: AXError = .success
        ) -> WindowLookupEnvironment {
            WindowLookupEnvironment(
                focusedWindow: { _ in focused },
                windowHandle: { el in handles.first(where: { CFEqual($0.0, el) })?.1 ?? nil },
                windowsList: { _ in (status, windows) }
            )
        }

        // ===== 聚焦快路径：focused 句柄即目标 → 直接返回 =====
        let fast = manager.findWindowByPID(
            4242, windowID: 11,
            environment: env(focused: e1, handles: [(e1, 11)]))
        check("windowLookup: 聚焦快路径命中",
              fast.map { CFEqual($0, e1) } == true)

        // ===== 全量遍历：聚焦失配 → 在窗口列表中按句柄命中 =====
        let fallback = manager.findWindowByPID(
            4242, windowID: 11,
            environment: env(
                focused: e1, handles: [(e1, 99), (e2, 11)], windows: [e1, e2]))
        check("windowLookup: 全量遍历命中目标句柄",
              fallback.map { CFEqual($0, e2) } == true)

        // ===== 查询失败臂：状态非 success → nil =====
        let failed = manager.findWindowByPID(
            4242, windowID: 11,
            environment: env(focused: nil, windows: nil, status: .cannotComplete))
        check("windowLookup: AX 查询失败 → nil", failed == nil)

        // ===== windowID 缺失：早退 nil（不触碰任何 AX 原语） =====
        let noID = manager.findWindowByPID(
            4242, windowID: nil,
            environment: env(focused: e1, handles: [(e1, 11)]))
        check("windowLookup: windowID 缺失 → 早退 nil", noID == nil)
    }
}
