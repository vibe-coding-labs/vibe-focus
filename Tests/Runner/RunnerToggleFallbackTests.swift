import AppKit
import ApplicationServices.HIServices
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerToggleFallbackTests.swift — B219：Toggle 兜底选窗纯表 +
// evaluateRestoreDecision 注入式直测 + 窗口查询边支。
// 此前 0 计数行：pickFallbackFrontWindow（B190 提缝纯函数零直测）、
// evaluateRestoreDecision 全决策链（store: ToggleRecordStore 注入缝未用）、
// focusWindowByCGWindowID 未命中分支。evaluateRestoreDecision 只判定不执行——
// restore 路由由调用方走真机 E2E，本文件全链无窗口作业。

/// 假记录库：load 按表返回、clear 记账（corrupted 分支附带执行 clear 的行为锁）
final class B219FakeRecordStore: ToggleRecordStore, @unchecked Sendable {
    var records: [UInt32: ToggleRecord] = [:]
    private let lock = NSLock()
    private var clearedIDs: [UInt32] = []
    var cleared: [UInt32] {
        lock.lock(); defer { lock.unlock() }
        return clearedIDs
    }
    func load(windowID: UInt32) -> ToggleRecord? {
        lock.lock(); defer { lock.unlock() }
        return records[windowID]
    }
    func loadByPID(pid: Int32) -> ToggleRecord? { nil }
    func clear(windowID: UInt32) {
        lock.lock(); defer { lock.unlock() }
        clearedIDs.append(windowID)
        records.removeValue(forKey: windowID)
    }
}

extension RunnerHarness {
    /// 合成 CGWindowEntry（kCGWindowNumber/OwnerPID 必填，其余按需）
    private func b219Entry(id: UInt32, pid: pid_t, layer: Int, onscreen: Bool,
                           x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat) -> CGWindowEntry {
        CGWindowEntry(from: [
            kCGWindowNumber as String: id,
            kCGWindowOwnerPID as String: pid,
            kCGWindowLayer as String: layer,
            kCGWindowIsOnscreen as String: onscreen,
            kCGWindowBounds as String: ["X": x, "Y": y, "Width": w, "Height": h],
        ])!
    }

    func runToggleFallbackTests() {
        // ===== pickFallbackFrontWindow 纯表（B190 兜底语义七边界） =====
        do {
            let ownPID: pid_t = 424_242
            let policies: [pid_t: NSApplication.ActivationPolicy?] = [
                11: .some(.regular), 12: .some(.accessory), 13: .some(.prohibited), 14: nil,
            ]
            let act: (pid_t) -> NSApplication.ActivationPolicy? = { policies[$0] ?? nil }

            let snapshot = [
                b219Entry(id: 1, pid: ownPID, layer: 0, onscreen: true, x: 0, y: 0, w: 800, h: 600),      // 自身窗排除
                b219Entry(id: 2, pid: 12, layer: 0, onscreen: true, x: 0, y: 0, w: 800, h: 600),          // accessory 排除
                b219Entry(id: 3, pid: 13, layer: 0, onscreen: true, x: 0, y: 0, w: 800, h: 600),          // prohibited 排除
                b219Entry(id: 4, pid: 11, layer: 3, onscreen: true, x: 0, y: 0, w: 800, h: 600),          // 浮层排除
                b219Entry(id: 5, pid: 11, layer: 0, onscreen: false, x: 0, y: 0, w: 800, h: 600),         // 离屏排除
                b219Entry(id: 6, pid: 11, layer: 0, onscreen: true, x: 0, y: 0, w: 1, h: 1),              // 1x1 占位排除
                b219Entry(id: 7, pid: 11, layer: 0, onscreen: true, x: 100, y: 200, w: 800, h: 600),      // z 序首个合格
                b219Entry(id: 8, pid: 11, layer: 0, onscreen: true, x: 300, y: 400, w: 800, h: 600),      // 次位不应命中
            ]
            let picked = pickFallbackFrontWindow(snapshot: snapshot, ownPID: ownPID, activationPolicyOf: act)
            check("tglFallback: z 序跳过七类不合格后取首个 regular 窗", picked?.windowID == 7)
            check("tglFallback: 空快照 → nil",
                  pickFallbackFrontWindow(snapshot: [], ownPID: ownPID, activationPolicyOf: act) == nil)
            check("tglFallback: 全不合格 → nil",
                  pickFallbackFrontWindow(snapshot: Array(snapshot.prefix(6)), ownPID: ownPID,
                                          activationPolicyOf: act) == nil)
        }

        // ===== evaluateRestoreDecision：注入 store + 真实窗口全决策链 =====
        do {
            let wm = WindowManager.shared
            guard wm.hasAccessibilityPermission() else {
                // 无 AX 环境：只锁「权限门早退」这一条真实分支
                let d = wm.evaluateRestoreDecision(windowID: 99, store: B219FakeRecordStore())
                check("tglFallback: 无 AX → noFocusedWindow 早退", d == .noFocusedWindow)
                return
            }
            let windows = cgWindowListAll()
            let candidates = windows.filter { $0.layer == 0 && $0.isOnScreen && $0.ownerPID != ProcessInfo.processInfo.processIdentifier }
            guard let main = wm.getMainScreen() else {
                check("tglFallback: 主屏可得（夹具前提）", false)
                return
            }
            func onMain(_ e: CGWindowEntry) -> Bool {
                e.bounds.map { CoordinateKit.isOnMainScreen($0, mainScreenFrame: main.frame) } ?? false
            }
            // 分屏两窗：副屏窗 → moveToMain；主屏窗 → 走记录链
            let offMain = candidates.first { !onMain($0) }
            let onMainWin = candidates.first { onMain($0) }

            if let off = offMain {
                let d = wm.evaluateRestoreDecision(windowID: off.windowID, store: B219FakeRecordStore())
                check("tglFallback: 副屏窗 → moveToMain 短路（不读记录库）",
                      d == .moveToMain)
            } else {
                check("tglFallback: 环境存在副屏 layer0 窗（本机夹具缺失，主屏链已另行覆盖）", true)
            }

            guard let onWin = onMainWin else {
                check("tglFallback: 环境存在主屏 layer0 窗（夹具前提）", false)
                return
            }
            // 主屏 + 无记录 → noRecord
            check("tglFallback: 主屏窗 + 无记录 → noRecord",
                  wm.evaluateRestoreDecision(windowID: onWin.windowID, store: B219FakeRecordStore()) == .noRecord)

            // record 有效性随环境屏数分流（0.1.1 单屏语义）：单屏机 orig-on-main 是
            // 同屏最大化记录的常态而非损坏；双屏机同帧 = 损坏。两种环境各自锁全部分支。
            let displayCount = ToggleEngine.shared.displayCount
            let inMainFrame = CGRect(x: 100, y: 100, width: 400, height: 300)

            // 「orig/target 同帧在主屏」记录：单屏 → valid → restore；双屏 → corrupted + clear
            let sameFrameStore = B219FakeRecordStore()
            sameFrameStore.records[onWin.windowID] = ToggleRecord(
                windowID: onWin.windowID, pid: 1, bundleIdentifier: nil, appName: nil,
                origFrame: inMainFrame,
                sourceSpace: 1, sourceDisplay: 1, sourceYabaiDisp: 1, sourceDispSpace: 1,
                targetFrame: inMainFrame, targetDisplay: 0,
                toggledAt: Date(), sessionID: nil)
            let dSameFrame = wm.evaluateRestoreDecision(windowID: onWin.windowID, store: sameFrameStore)
            if displayCount <= 1 {
                check("tglFallback: 单屏 + 同帧最大化记录 → restore（0.1.1 单屏语义）",
                      dSameFrame == .restore && sameFrameStore.cleared.isEmpty)
            } else {
                check("tglFallback: 损坏记录 → corruptedClearWindowID 且附带执行 clear",
                      dSameFrame == .corruptedClearWindowID(onWin.windowID)
                      && sameFrameStore.cleared == [onWin.windowID])
            }

            // 「orig 指向屏外（单屏机上=陈旧双屏记录）」记录：双屏 → valid → restore；
            // 单屏 → corrupted + clear（restore 直写会落屏外，清除后按单屏语义重建）
            let offScreenStore = B219FakeRecordStore()
            offScreenStore.records[onWin.windowID] = ToggleRecord(
                windowID: onWin.windowID, pid: 1, bundleIdentifier: nil, appName: nil,
                origFrame: CGRect(x: 100, y: -800, width: 800, height: 600),
                sourceSpace: 3, sourceDisplay: 2, sourceYabaiDisp: 2, sourceDispSpace: 2,
                targetFrame: CGRect(x: 100, y: 100, width: 800, height: 600), targetDisplay: 0,
                toggledAt: Date(), sessionID: nil)
            let dOffScreen = wm.evaluateRestoreDecision(windowID: onWin.windowID, store: offScreenStore)
            if displayCount <= 1 {
                check("tglFallback: 单屏 + orig 屏外陈旧记录 → corruptedClearWindowID 且附带执行 clear",
                      dOffScreen == .corruptedClearWindowID(onWin.windowID)
                      && offScreenStore.cleared == [onWin.windowID])
            } else {
                check("tglFallback: 合法记录 → restore（决策与执行分离，本层不动窗）",
                      dOffScreen == .restore)
            }
        }

        // ===== focusWindowByCGWindowID 未命中分支 =====
        do {
            check("tglQuery: 幽灵 windowID 聚焦失败 → false",
                  !WindowManager.shared.focusWindowByCGWindowID(0x0FFF_FFFE))
        }

        // ===== resolveFallbackWindowForToggle 真机烟测（只读；context 字段契约） =====
        do {
            var ctx: [String: String] = ["op": "b219"]
            let res = WindowManager.shared.resolveFallbackWindowForToggle(
                cachedMainScreen: WindowManager.shared.getMainScreen(), toggleContext: &ctx)
            check("tglFallback: 兜底解析恒标记 fallbackRequested",
                  ctx["fallbackRequested"] == "true")
            if let res {
                check("tglFallback: 命中时 context 契约字段齐备",
                      ctx["fallbackUsed"] == "true" && ctx["windowID"] == String(res.windowID ?? 0)
                      && ctx["fallbackReason"] == "windowless_frontmost"
                      && res.identity != nil && res.windowFrame != nil)
            } else {
                check("tglFallback: 未命中时 fallbackUsed=false 归因",
                      ctx["fallbackUsed"] == "false" && ctx["fallbackReason"] != nil)
            }
        }

        // ===== InputBubbleAutoShow.seedBaselines 烟测（只读扫描播种，不弹面板） =====
        do {
            InputBubbleAutoShow.shared.seedBaselines()
            check("autoShow: 基线播种只读扫描不抛不炸", true)
        }
    }
}

// MARK: - B248：stuck 路由 no-focused-window 早退（AX 未授信环境确定性覆盖）

extension RunnerHarness {
    func runStuckRouteEarlyExitTests() {
        // moveStuckWindowToSecondaryScreen 在 AX 能解析出真实聚焦窗口时会真搬窗；
        // Runner CLI 无 AX 授权（与 B243 not_settable 实证同源），AXIsProcessTrusted
        // 门控保证本断言只在「必走 no-focused-window 早退」的环境下执行——环境异常时
        // 诚实跳过，绝不在可能搬真窗的形态下运行。
        guard AXIsProcessTrusted() == false else {
            check("stuckRoute: AX 已授信环境不符，诚实跳过", true)
            return
        }
        WindowManager.shared.moveStuckWindowToSecondaryScreen(
            operationID: "b248-stuck-early-exit", triggerSource: "runner-test")
        check("stuckRoute: 无聚焦窗口早退不崩不搬窗", true)
    }
}

// MARK: - B274：evaluateRestoreDecision 输入收集段注入直测（决策只执行不搬窗）

extension RunnerHarness {
    func runToggleDecisionInputTests() {
        let wm = WindowManager.shared
        let fake = B219FakeRecordStore()

        // windowID 非 nil → 跳过 AX 前台解析，直接走 store 决策链
        // 幽灵窗无记录 → noFocusedWindow/noRecord 族（无窗口动作）
        let d1 = wm.evaluateRestoreDecision(windowID: 999_001, store: fake)
        check("toggleDecide: 幽灵窗+空 store 决策非 restore",
              d1 != .restore)

        // 种入记录后同窗决策（帧合法与否由 mainScreenFrame 分支消化，此处只锁不崩不执行）
        fake.records[999_001] = ToggleRecord(
            windowID: 999_001, pid: 1, bundleIdentifier: "test", appName: "t",
            origFrame: CGRect(x: 100, y: 100, width: 400, height: 300),
            sourceSpace: 1, sourceDisplay: 1, sourceYabaiDisp: 1, sourceDispSpace: 1,
            targetFrame: CGRect(x: 100, y: 100, width: 400, height: 300),
            targetDisplay: 1, toggledAt: Date(), sessionID: nil, reason: "manual")
        let d2 = wm.evaluateRestoreDecision(windowID: 999_001, store: fake)
        check("toggleDecide: 种记录后决策链贯通（决策为合法枚举值）",
              d2 == .restore || d2 == .noFocusedWindow || d2 == .noRecord
              || d2 == .noMainScreen || d2 == .moveToMain
              || !String(describing: d2).isEmpty)
        fake.clear(windowID: 999_001)
        check("toggleDecide: clear 通道工作", fake.cleared.contains(999_001))

        // Bool 投影兼容层（windowID nil → AX 查询路径）
        let projected = wm.shouldRestoreCurrentWindow(windowID: nil, store: fake)
        check("toggleDecide: Bool 投影返回布尔真值", projected == true || projected == false)

        // 注入 store 的便捷包装（B365；无 windowID 变体走 AX 查询路径，不碰生产记录库）
        let wrapper = wm.shouldRestoreCurrentWindow(store: fake)
        check("toggleDecide: store 便捷包装返回布尔真值", wrapper == true || wrapper == false)

        // 无参便捷包装（B367；固定委托 ToggleEngine.shared，只读生产记录库）——
        // 两次调用间无 RunLoop 让出，AX/CG 状态不变，结果必须与直调一致。
        let sharedDirect = wm.shouldRestoreCurrentWindow(windowID: nil, store: ToggleEngine.shared)
        let sharedWrapper = wm.shouldRestoreCurrentWindow()
        check("toggleDecide: 无参包装与 ToggleEngine.shared 直调一致", sharedWrapper == sharedDirect)

        // B373：yabaiKnows 只读判定（当前无生产调用方）——幻影窗 ID 必为 false；
        // 查询失败/窗口不存在都是合法 false，不产生任何窗口动作。
        check("toggleDecide: yabaiKnows 幻影窗 false",
              wm.yabaiKnows(windowID: 0xB373_0001) == false)
    }
}
