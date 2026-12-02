import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerToggleFocusResolutionSeamTests.swift — B337：toggle 焦点窗口
// 三分支解析（CGWindowList 单窗快路径 → yabai → AX）的确定性穷尽。
// 通过 `ToggleFocusResolutionEnvironment` 注入全部宿主依赖，五条分支（外加
// bounds 缺失降级、yabai 报告不合法、yabai 无 frame 兜底）都在 CI 上零真实
// CGWindowList/yabai/AX 调用地跑通；断言同时锁定探测次数（lazy 顺序红线：
// 快路径命中不得触发 yabai/AX）。

extension RunnerHarness {
    func runToggleFocusResolutionSeamTests() {
        print("\n=== ToggleFocusResolutionSeam (B337) ===")
        let wm = WindowManager()
        let front = NSRunningApplication.current
        let frontPID = front.processIdentifier
        let mainScreen = NSScreen.screens.first
        let axElement = AXUIElementCreateSystemWide()

        func makeEntry(
            id: UInt32,
            pid: pid_t,
            layer: Int = 0,
            onScreen: Bool = true,
            bounds: CGRect? = CGRect(x: 50, y: 60, width: 400, height: 300),
            name: String? = "win"
        ) -> CGWindowEntry {
            var dict: [String: Any] = [
                kCGWindowNumber as String: id,
                kCGWindowOwnerPID as String: pid,
                kCGWindowLayer as String: layer,
                kCGWindowIsOnscreen as String: onScreen
            ]
            if let bounds {
                dict[kCGWindowBounds as String] = [
                    "X": bounds.origin.x,
                    "Y": bounds.origin.y,
                    "Width": bounds.width,
                    "Height": bounds.height
                ] as [String: CGFloat]
            }
            if let name {
                dict["name"] = name
            }
            guard let entry = CGWindowEntry(from: dict) else {
                fatalError("夹具 CGWindowEntry 构造失败")
            }
            return entry
        }

        func makeYabaiInfo(
            id: Int?,
            pid: Int?,
            app: String? = "App",
            title: String? = "title",
            frame: YabaiWindowInfo.Frame? = YabaiWindowInfo.Frame(x: 1, y: 2, w: 30, h: 40)
        ) -> YabaiWindowInfo {
            YabaiWindowInfo(
                id: id,
                pid: pid,
                app: app,
                title: title,
                space: 1,
                display: 1,
                frame: frame,
                isFloatingRaw: false,
                hasAXReferenceRaw: true
            )
        }

        // ===== A. 无前台 app → 三分支全部零探测（确定性短路） =====
        do {
            var cgCalls = 0
            var yabaiCalls = 0
            var axCalls = 0
            var handleCalls = 0
            let env = ToggleFocusResolutionEnvironment(
                cgWindowListAll: { cgCalls += 1; return [] },
                queryFocusedWindow: { yabaiCalls += 1; return nil },
                focusedWindow: { _ in axCalls += 1; return nil },
                windowHandle: { _ in handleCalls += 1; return nil }
            )
            var ctx: [String: String] = ["op": "seam-nil"]
            let res = wm.resolveFocusedWindowForToggle(
                frontApp: nil,
                cachedMainScreen: mainScreen,
                toggleContext: &ctx,
                environment: env
            )
            check("toggleFocusSeam: 无前台 → 零 CG/yabai/AX 探测",
                  cgCalls == 0 && yabaiCalls == 0 && axCalls == 0 && handleCalls == 0)
            check("toggleFocusSeam: 无前台 → 全空且默认 ax 源",
                  res.windowID == nil && res.windowAX == nil && res.identity == nil
                  && res.windowFrame == nil && res.onMainScreen == nil && res.source == "ax")
            check("toggleFocusSeam: 无前台 → 收尾日志字段仍齐备",
                  ctx["focusedWindowSource"] == "ax" && ctx["focusedBranchMs"] == "0"
                  && ctx["focusedWindowAxMs"] != nil && ctx["windowID"] == nil)
        }

        // ===== B. CGWindowList 单候选快路径 → 不触发 yabai/AX =====
        do {
            let bounds = CGRect(x: 50, y: 60, width: 400, height: 300)
            var cgCalls = 0
            var yabaiCalls = 0
            var axCalls = 0
            let env = ToggleFocusResolutionEnvironment(
                cgWindowListAll: {
                    cgCalls += 1
                    return [
                        makeEntry(id: 101, pid: frontPID, bounds: bounds, name: "alpha"),
                        // 其他 app 的窗口、非 layer0、离屏窗口都不算候选
                        makeEntry(id: 900, pid: frontPID &+ 1, bounds: bounds),
                        makeEntry(id: 901, pid: frontPID, layer: 1, bounds: bounds),
                        makeEntry(id: 902, pid: frontPID, onScreen: false, bounds: bounds)
                    ]
                },
                queryFocusedWindow: { yabaiCalls += 1; return nil },
                focusedWindow: { _ in axCalls += 1; return nil },
                windowHandle: { _ in 0 }
            )
            var ctx: [String: String] = ["op": "seam-single"]
            let res = wm.resolveFocusedWindowForToggle(
                frontApp: front,
                cachedMainScreen: mainScreen,
                toggleContext: &ctx,
                environment: env
            )
            check("toggleFocusSeam: 单候选快路径 → source cgwindowlist、零 yabai/AX",
                  res.source == "cgwindowlist" && cgCalls == 1 && yabaiCalls == 0 && axCalls == 0)
            check("toggleFocusSeam: 单候选快路径 → windowID/identity/frame 正确",
                  res.windowID == 101 && res.identity?.windowID == 101
                  && res.identity?.pid == frontPID && res.identity?.title == "alpha"
                  && res.windowFrame == bounds && res.windowAX == nil)
            if let mainScreen {
                check("toggleFocusSeam: 快路径 onMain 按缓存主屏判定",
                      res.onMainScreen == CoordinateKit.isOnMainScreen(bounds, mainScreenFrame: mainScreen.frame))
            } else {
                check("toggleFocusSeam: 无主屏缓存时 onMain 保持 nil", res.onMainScreen == nil)
            }
            check("toggleFocusSeam: 快路径日志字典与 typed 字段同源",
                  ctx["candidatesCount"] == "1" && ctx["windowID"] == "101"
                  && ctx["windowTitle"] == "alpha" && ctx["windowFrame"] != nil
                  && ctx["focusedWindowSource"] == "cgwindowlist")
        }

        // ===== C. 单候选但 bounds 缺失 → 降级 yabai 命中 =====
        do {
            var cgCalls = 0
            var axCalls = 0
            let env = ToggleFocusResolutionEnvironment(
                cgWindowListAll: {
                    cgCalls += 1
                    return [makeEntry(id: 102, pid: frontPID, bounds: nil)]
                },
                queryFocusedWindow: {
                    makeYabaiInfo(id: 202, pid: Int(frontPID), title: "beta",
                                  frame: YabaiWindowInfo.Frame(x: 1, y: 2, w: 30, h: 40))
                },
                focusedWindow: { _ in axCalls += 1; return nil },
                windowHandle: { _ in 0 }
            )
            var ctx: [String: String] = ["op": "seam-yabai"]
            let res = wm.resolveFocusedWindowForToggle(
                frontApp: front,
                cachedMainScreen: mainScreen,
                toggleContext: &ctx,
                environment: env
            )
            check("toggleFocusSeam: bounds 缺失 → 不命中快路径、走 yabai",
                  res.source == "yabai" && cgCalls == 1 && axCalls == 0
                  && ctx["yabaiProbeMs"] != nil)
            check("toggleFocusSeam: yabai 命中 → windowID/frame/title 取自报告",
                  res.windowID == 202 && res.identity?.title == "beta"
                  && res.windowFrame == CGRect(x: 1, y: 2, width: 30, height: 40)
                  && res.windowAX == nil)
        }

        // ===== D. yabai pid 不一致 → AX 兜底且 CG 快照带元信息 =====
        do {
            let axBounds = CGRect(x: 7, y: 8, width: 500, height: 400)
            var cgCalls = 0
            var yabaiCalls = 0
            var axCalls = 0
            var handleCalls = 0
            var axPID: pid_t?
            var handleElement: AXUIElement?
            let env = ToggleFocusResolutionEnvironment(
                cgWindowListAll: {
                    cgCalls += 1
                    // 第一次：多候选（无法定焦点）；第二次：AX 命中后按 windowID 找元信息
                    if cgCalls == 1 {
                        return [
                            makeEntry(id: 300, pid: frontPID),
                            makeEntry(id: 301, pid: frontPID)
                        ]
                    }
                    return [makeEntry(id: 303, pid: frontPID, bounds: axBounds, name: "gamma")]
                },
                queryFocusedWindow: {
                    yabaiCalls += 1
                    // pid 与前台不一致 = yabai/系统焦点不同步 → 必须回退 AX
                    return makeYabaiInfo(id: 302, pid: Int(frontPID) &+ 1)
                },
                focusedWindow: { pid in
                    axCalls += 1
                    axPID = pid
                    return axElement
                },
                windowHandle: { element in
                    handleCalls += 1
                    handleElement = element
                    return 303
                }
            )
            var ctx: [String: String] = ["op": "seam-ax-hit"]
            let res = wm.resolveFocusedWindowForToggle(
                frontApp: front,
                cachedMainScreen: mainScreen,
                toggleContext: &ctx,
                environment: env
            )
            check("toggleFocusSeam: yabai pid 不一致 → AX 分支（CG 读两次）",
                  res.source == "ax" && cgCalls == 2 && yabaiCalls == 1
                  && axCalls == 1 && handleCalls == 1)
            check("toggleFocusSeam: AX 命中 → windowID/AX/frame/title 齐备",
                  res.windowID == 303 && res.windowAX != nil
                  && res.identity?.title == "gamma" && res.windowFrame == axBounds)
            check("toggleFocusSeam: AX 命中 → 日志记录 ax 探测耗时",
                  ctx["axProbeMs"] != nil && ctx["focusedWindowSource"] == "ax")
            check("toggleFocusSeam: AX 分支用前台 pid 查询", axPID == frontPID)
            check("toggleFocusSeam: windowHandle 收到 focusedWindow 同一元素",
                  handleElement.map { CFEqual($0, axElement) } == true)
        }

        // ===== E. yabai 报告不合法（id 缺失）→ AX 命中但 CG 无此窗口 → 仅记 ID/AX =====
        do {
            var cgCalls = 0
            var handleCalls = 0
            let env = ToggleFocusResolutionEnvironment(
                cgWindowListAll: {
                    cgCalls += 1
                    if cgCalls == 1 {
                        return [makeEntry(id: 400, pid: frontPID), makeEntry(id: 401, pid: frontPID)]
                    }
                    return [makeEntry(id: 999, pid: frontPID)]
                },
                queryFocusedWindow: {
                    // id 缺失：UInt32(exactly:) 不可用 → 不接受 yabai 报告
                    makeYabaiInfo(id: nil, pid: Int(frontPID))
                },
                focusedWindow: { _ in axElement },
                windowHandle: { _ in handleCalls += 1; return 404 }
            )
            var ctx: [String: String] = ["op": "seam-ax-noentry"]
            let res = wm.resolveFocusedWindowForToggle(
                frontApp: front,
                cachedMainScreen: mainScreen,
                toggleContext: &ctx,
                environment: env
            )
            check("toggleFocusSeam: CG 无条目 → 仅 windowID/AX，无 identity/frame",
                  res.source == "ax" && res.windowID == 404 && res.windowAX != nil
                  && res.identity == nil && res.windowFrame == nil && res.onMainScreen == nil)
            check("toggleFocusSeam: 降位分支仍写 windowID 日志、不写 frame",
                  ctx["windowID"] == "404" && ctx["windowFrame"] == nil
                  && ctx["onMainScreen"] == nil && handleCalls == 1)
        }

        // ===== F. yabai 负 id（无法转 UInt32）+ AX 无焦点窗 → 全空 =====
        do {
            var axCalls = 0
            var handleCalls = 0
            let env = ToggleFocusResolutionEnvironment(
                cgWindowListAll: {
                    [makeEntry(id: 500, pid: frontPID), makeEntry(id: 501, pid: frontPID)]
                },
                queryFocusedWindow: { makeYabaiInfo(id: -5, pid: Int(frontPID)) },
                focusedWindow: { _ in axCalls += 1; return nil },
                windowHandle: { _ in handleCalls += 1; return nil }
            )
            var ctx: [String: String] = ["op": "seam-none"]
            let res = wm.resolveFocusedWindowForToggle(
                frontApp: front,
                cachedMainScreen: mainScreen,
                toggleContext: &ctx,
                environment: env
            )
            check("toggleFocusSeam: 三分支全失败 → 全空、source 默认 ax",
                  res.windowID == nil && res.identity == nil && res.windowFrame == nil
                  && res.onMainScreen == nil && res.source == "ax")
            check("toggleFocusSeam: 无焦点窗时不查 windowHandle",
                  axCalls == 1 && handleCalls == 0 && ctx["windowID"] == nil)
        }

        // ===== G. yabai 无 frame / 无 title → frame 归零、标题回落 app 名 =====
        do {
            let env = ToggleFocusResolutionEnvironment(
                cgWindowListAll: {
                    [makeEntry(id: 600, pid: frontPID), makeEntry(id: 601, pid: frontPID)]
                },
                queryFocusedWindow: {
                    makeYabaiInfo(id: 602, pid: Int(frontPID), app: "FallbackApp",
                                  title: nil, frame: nil)
                },
                focusedWindow: { _ in nil },
                windowHandle: { _ in nil }
            )
            var ctx: [String: String] = ["op": "seam-yabai-noframe"]
            let res = wm.resolveFocusedWindowForToggle(
                frontApp: front,
                cachedMainScreen: mainScreen,
                toggleContext: &ctx,
                environment: env
            )
            check("toggleFocusSeam: yabai 无 frame → frame 归零、标题回落 app",
                  res.source == "yabai" && res.windowID == 602
                  && res.windowFrame == .zero && res.identity?.title == "FallbackApp")
        }
    }
}
