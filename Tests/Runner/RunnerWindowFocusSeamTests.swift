import AppKit
import ApplicationServices
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerWindowFocusSeamTests.swift
// B355：WindowManager.focusWindowByCGWindowID 注入直测（FocusWindowEnvironment）——
// CG 列表未命中、AX 未找到、raise+focus 成功、focus 失败四臂。
// 纪律：AXUIElement 仅作不透明令牌，零真实 AX 写入。

final class WindowFocusSeamState: @unchecked Sendable {
    var cgWindows: [[String: Any]] = []
    var findResult: AXUIElement?
    var focusResult = true
    var findCalls: [(pid: pid_t, windowID: UInt32)] = []
    var raiseCalls = 0
}

extension RunnerHarness {
    func runWindowFocusSeamTests() {
        let state = WindowFocusSeamState()
        let manager = WindowManager()
        let element = AXUIElementCreateSystemWide()

        func reset() {
            state.cgWindows = []
            state.findResult = nil
            state.focusResult = true
            state.findCalls = []
            state.raiseCalls = 0
        }
        func env() -> FocusWindowEnvironment {
            FocusWindowEnvironment(
                cgWindowList: { state.cgWindows },
                findWindow: { pid, windowID in
                    state.findCalls.append((pid, windowID))
                    return state.findResult
                },
                raise: { _ in state.raiseCalls += 1 },
                setFocused: { _ in state.focusResult }
            )
        }
        func cgEntry(number: Int, pid: pid_t) -> [String: Any] {
            [kCGWindowNumber as String: number, kCGWindowOwnerPID as String: pid]
        }

        // A. CG 列表未命中 → false，零 AX 查找
        reset()
        check("windowFocus A: CG 未命中 → false 且零 AX 查找",
              manager.focusWindowByCGWindowID(11, environment: env()) == false
              && state.findCalls.isEmpty && state.raiseCalls == 0)

        // B. CG 命中但 AX 元素找不到 → false
        reset()
        state.cgWindows = [cgEntry(number: 11, pid: 4242)]
        check("windowFocus B: AX 未找到 → false",
              manager.focusWindowByCGWindowID(11, environment: env()) == false
              && state.findCalls.count == 1
              && state.findCalls[0].pid == 4242
              && state.findCalls[0].windowID == 11
              && state.raiseCalls == 0)

        // C. 命中并 focus 成功 → true，raise 一次
        reset()
        state.cgWindows = [cgEntry(number: 11, pid: 4242)]
        state.findResult = element
        check("windowFocus C: raise+focus 成功 → true",
              manager.focusWindowByCGWindowID(11, environment: env()) == true
              && state.raiseCalls == 1 && state.findCalls.count == 1)

        // D. focus 写失败 → false
        reset()
        state.cgWindows = [cgEntry(number: 11, pid: 4242)]
        state.findResult = element
        state.focusResult = false
        check("windowFocus D: focus 写失败 → false",
              manager.focusWindowByCGWindowID(11, environment: env()) == false
              && state.raiseCalls == 1)
    }
}
