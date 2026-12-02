import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerToggleFallbackSeamTests.swift — B340：无窗口前台兜底解析
// （resolveFallbackWindowForToggle）的确定性穷尽。靶：无候选 / 自身窗口排除 /
// 无 bounds / 属主 app 已退出 / 命中五条分支 + 日志字典同步。
// 通过 ToggleFallbackEnvironment 注入 CGWindowList、自身 pid、激活策略与 app 元信息，
// 零真实窗口依赖；生产工厂另做组装冒烟。

final class ToggleFallbackSeamState: @unchecked Sendable {
    var entries: [CGWindowEntry] = []
    var ownPID: pid_t = 999
    var policies: [pid_t: NSApplication.ActivationPolicy] = [:]
    var runningApps: [pid_t: (bundleIdentifier: String?, localizedName: String?)] = [:]
    var runningAppQueries: [pid_t] = []
    var cgCalls = 0
}

extension RunnerHarness {
    private func makeToggleFallbackEnv(
        _ state: ToggleFallbackSeamState
    ) -> ToggleFallbackEnvironment {
        ToggleFallbackEnvironment(
            cgWindowListAll: {
                state.cgCalls += 1
                return state.entries
            },
            ownPID: { state.ownPID },
            activationPolicy: { state.policies[$0] },
            runningApp: { pid in
                state.runningAppQueries.append(pid)
                return state.runningApps[pid]
            }
        )
    }

    func runToggleFallbackSeamTests() {
        print("\n=== ToggleFallbackSeam (B340) ===")
        let wm = WindowManager()

        func makeEntry(
            id: UInt32,
            pid: pid_t,
            layer: Int = 0,
            onScreen: Bool = true,
            bounds: CGRect? = CGRect(x: 100, y: 200, width: 400, height: 300),
            name: String? = "fallback"
        ) -> CGWindowEntry {
            var dict: [String: Any] = [
                kCGWindowNumber as String: id,
                kCGWindowOwnerPID as String: pid,
                kCGWindowLayer as String: layer,
                kCGWindowIsOnscreen as String: onScreen
            ]
            if let bounds {
                dict[kCGWindowBounds as String] = [
                    "X": bounds.origin.x, "Y": bounds.origin.y,
                    "Width": bounds.width, "Height": bounds.height
                ] as [String: CGFloat]
            }
            if let name { dict["name"] = name }
            return CGWindowEntry(from: dict)!
        }

        // ===== A. 快照无候选 → nil、记录 no_regular_window_in_zorder =====
        do {
            let state = ToggleFallbackSeamState()
            var ctx: [String: String] = ["op": "fallback-a"]
            let res = wm.resolveFallbackWindowForToggle(
                cachedMainScreen: nil, toggleContext: &ctx,
                environment: makeToggleFallbackEnv(state))
            check("toggleFallbackSeam: 无候选 → nil 且 runningApp 零查询",
                  res == nil && state.cgCalls == 1 && state.runningAppQueries.isEmpty)
            check("toggleFallbackSeam: 无候选 → 日志字段归因完整",
                  ctx["fallbackRequested"] == "true" && ctx["fallbackUsed"] == "false"
                  && ctx["fallbackReason"] == "no_regular_window_in_zorder")
        }

        // ===== B. 无 bounds / 1x1 占位窗 → 不进候选（不查 app） =====
        do {
            let state = ToggleFallbackSeamState()
            state.entries = [
                makeEntry(id: 10, pid: 42, bounds: nil),
                makeEntry(id: 17, pid: 42, bounds: CGRect(x: 0, y: 0, width: 1, height: 1))
            ]
            state.policies[42] = .regular
            var ctx: [String: String] = ["op": "fallback-b"]
            let res = wm.resolveFallbackWindowForToggle(
                cachedMainScreen: nil, toggleContext: &ctx,
                environment: makeToggleFallbackEnv(state))
            check("toggleFallbackSeam: 无 bounds/1x1 → nil 且不查 app",
                  res == nil && state.runningAppQueries.isEmpty)
            check("toggleFallbackSeam: 无 bounds/1x1 → no_regular_window_in_zorder",
                  ctx["fallbackUsed"] == "false"
                  && ctx["fallbackReason"] == "no_regular_window_in_zorder")
        }

        // ===== C. 属主 app 已退出 → owner_app_gone =====
        do {
            let state = ToggleFallbackSeamState()
            state.entries = [makeEntry(id: 11, pid: 43)]
            state.policies[43] = .regular
            var ctx: [String: String] = ["op": "fallback-c"]
            let res = wm.resolveFallbackWindowForToggle(
                cachedMainScreen: nil, toggleContext: &ctx,
                environment: makeToggleFallbackEnv(state))
            check("toggleFallbackSeam: app 已退出 → nil 且查询一次属主 pid",
                  res == nil && state.runningAppQueries == [43])
            check("toggleFallbackSeam: app 已退出 → owner_app_gone",
                  ctx["fallbackReason"] == "owner_app_gone")
        }

        // ===== D. 自身窗口被排除 → 不兜底自己的浮层 =====
        do {
            let state = ToggleFallbackSeamState()
            state.ownPID = 77
            state.entries = [makeEntry(id: 12, pid: 77)]
            state.policies[77] = .regular
            var ctx: [String: String] = ["op": "fallback-d"]
            let res = wm.resolveFallbackWindowForToggle(
                cachedMainScreen: nil, toggleContext: &ctx,
                environment: makeToggleFallbackEnv(state))
            check("toggleFallbackSeam: 自身窗口不算候选",
                  res == nil && ctx["fallbackReason"] == "no_regular_window_in_zorder")
        }

        // ===== E. 命中 → 身份/frame/source + 日志字典同步（无主屏缓存） =====
        do {
            let bounds = CGRect(x: 120, y: 240, width: 500, height: 360)
            let state = ToggleFallbackSeamState()
            state.entries = [
                makeEntry(id: 13, pid: 44, layer: 1, name: "overlay"),   // 非 layer0 跳过
                makeEntry(id: 14, pid: 44, onScreen: false),            // 离屏跳过
                makeEntry(id: 15, pid: 44, bounds: bounds, name: "front")
            ]
            state.policies[44] = .regular
            state.runningApps[44] = (bundleIdentifier: "com.example.app", localizedName: "Example")
            var ctx: [String: String] = ["op": "fallback-e"]
            let res = wm.resolveFallbackWindowForToggle(
                cachedMainScreen: nil, toggleContext: &ctx,
                environment: makeToggleFallbackEnv(state))
            check("toggleFallbackSeam: 命中 → windowID/identity/frame 正确",
                  res?.windowID == 15 && res?.identity?.windowID == 15
                  && res?.identity?.pid == 44
                  && res?.identity?.bundleIdentifier == "com.example.app"
                  && res?.identity?.appName == "Example"
                  && res?.windowFrame == bounds && res?.windowAX == nil
                  && res?.source == "fallback_front_window")
            check("toggleFallbackSeam: 无主屏缓存 → onMain 保持 nil",
                  res?.onMainScreen == nil && ctx["onMainScreen"] == nil)
            check("toggleFallbackSeam: 命中 → 日志字典与 typed 字段同源",
                  ctx["windowID"] == "15" && ctx["windowTitle"] == "front"
                  && ctx["windowFrame"] != nil
                  && ctx["fallbackUsed"] == "true"
                  && ctx["fallbackReason"] == "windowless_frontmost"
                  && ctx["fallbackMs"] != nil)
        }

        // ===== F. 命中 + 主屏缓存 → onMain 按缓存主屏判定 =====
        if let mainScreen = NSScreen.screens.first {
            let bounds = CGRect(x: 120, y: 240, width: 500, height: 360)
            let state = ToggleFallbackSeamState()
            state.entries = [makeEntry(id: 16, pid: 45, bounds: bounds)]
            state.policies[45] = .regular
            state.runningApps[45] = (bundleIdentifier: nil, localizedName: nil)
            var ctx: [String: String] = ["op": "fallback-f"]
            let res = wm.resolveFallbackWindowForToggle(
                cachedMainScreen: mainScreen, toggleContext: &ctx,
                environment: makeToggleFallbackEnv(state))
            check("toggleFallbackSeam: 主屏缓存 → onMain 与坐标判定一致",
                  res?.onMainScreen == CoordinateKit.isOnMainScreen(
                    bounds, mainScreenFrame: mainScreen.frame))
        } else {
            check("toggleFallbackSeam: 无屏幕环境（诚实跳过主屏臂）", true)
        }

        // ===== G. 生产工厂可组装（只读 pid，不触发 CGWindowList） =====
        do {
            let prod = WindowManager.productionFallbackEnvironment()
            check("toggleFallbackSeam: 生产工厂可组装且 pid 为本进程",
                  prod.ownPID() == getpid())
        }
    }
}
