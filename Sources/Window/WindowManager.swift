import SwiftUI
import AppKit
import Carbon
import ApplicationServices.HIServices
import CoreFoundation
import Foundation

/// Core window management engine — finding, moving, toggling, and restoring windows.
final class WindowManager: @unchecked Sendable {
    static let shared = WindowManager()

    let spaceController = SpaceController.shared
    var focusSpaceKnownBroken: Bool = false
    /// B374 并发审计：提示去重旗标原为裸属性 check-then-set（`guard !flag` 后置位），
    /// 而权限通知的调用点分布窗口作业线程 + 权限检查线程 + 主线程（下方 AXHealStateBox
    /// 注释同源），并发翻转瞬间可双响 = 重复 beep + 重复拉起系统设置面板。
    /// B328 AXHealStateBox 同款收编：占位原子化（beginPromptIfFirst），beep/open 留锁外
    /// （叶子锁纪律：锁内零 IO/回调）。internal 供 Runner 并发轰炸直测（独立实例）。
    let accessibilityPromptGate = AccessibilityPromptGate()
    /// frame 收敛容差（漂移和 |Δw|+|Δh|，origin 同值）。2026-09-06 真机验收实证 10→20：
    /// Terminal.app 按字符网格量化窗口尺寸，目标 1653×1079 落成 1656×1070（漂移和 12），
    /// 容差 10 下永不收敛 → 假阴性 MOVE FAILED + 收敛循环对量化尺寸空转重发（~800ms）；
    /// 20 覆盖粗网格 app 量化（cell ~8×16px）+ CGWindowList 阴影噪声（±2~3px），
    /// 真实错位（写丢失/被钳）是几十~百 px 级，仍必失败。
    let frameTolerance: CGFloat = 20
    let axWindowNumberAttribute = "AXWindowNumber"
    let axFrameAttribute = "AXFrame"

    struct ScriptWindowSnapshot: Codable {
        let windowID: UInt32?
        let appName: String
        let title: String?
        let x: CGFloat
        let y: CGFloat
        let width: CGFloat
        let height: CGFloat

        var frame: CGRect {
            CGRect(x: x, y: y, width: width, height: height)
        }
    }

    init() {}

    /// Get the main screen (the one with the menu bar).
    ///
    /// 唯一事实源 = `CoordinateKit.primaryScreen`（origin .zero 契约；B234 审计：
    /// 主屏语义禁用 NSScreen.main 兜底——那是焦点屏，多屏焦点漂移）。
    /// Can block if WindowServer is busy during screen reconfiguration.
    ///
    /// - Returns: The main NSScreen, or nil if unavailable
    func getMainScreen() -> NSScreen? {
        // P-INST-214: 主屏获取耗时（NSScreen.screens 枚举 + first filter + NSScreen.main fallback；toggle/move 多路径调用，NSScreen.screens 可能阻塞 WindowServer；slow-op ≥30ms warn）。
        #if PERF_INSTRUMENT
        let gmsStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: gmsStart)
            if durMs >= 30 { log("[WindowManager] getMainScreen slow", level: .warn, fields: ["durationMs": String(durMs)]) }
        }
        #endif
        return CoordinateKit.primaryScreen
    }

    /// 运行期 AX 授权翻转监控（2026-09-06：并行会话安装实验毒化 TCC 行，move_to_main
    /// 静默失效数小时才被用户感知）。AXIsProcessTrusted 结果与上次不同 → WARN 日志 +
    /// UserDefaults 落账供 --diagnose 报告；首次调用仅记基线不告警。
    /// B180：AX 授权标记被后台权限检查线程读写，锁盒保护。
    /// B328：类升 internal 供 Runner 直测（独立实例轰炸，不碰生产单例）；
    /// 锁从「声明未用」漂移落成真守护——调用方（hasAccessibilityPermission）的
    /// check-then-set 序列在翻转瞬间可被多线程并发踩（toggle 前置跑窗口作业线程 +
    /// 权限检查线程 + 主线程），无原子性时多次占位 = 多次派生看护多次自拉起。
    final class AXHealStateBox: @unchecked Sendable {
        private let lock = NSLock()
        private var lastKnownAXTrusted: Bool?
        private var runtimeHealAttempted = false

        /// 锁内原子：记录本轮授权值并与上次比对；首次记录只记基线不判翻转
        /// （与 hasAccessibilityPermission 原形态 `if let last = lastKnownAXTrusted, last != trusted` 语义一致）。
        func detectFlip(trusted: Bool) -> (flipped: Bool, previous: Bool?) {
            lock.lock()
            defer { lock.unlock() }
            let previous = lastKnownAXTrusted
            lastKnownAXTrusted = trusted
            guard let previous else { return (false, nil) }
            return (previous != trusted, previous)
        }

        /// 锁内原子占位：本进程首次自愈占位返回 true，其后恒 false
        /// （「每进程一次」语义的 check+set 收进同一临界区，竞态下恰一次 scheduleRuntimeSelfHeal）。
        @discardableResult
        func beginHealIfFirst() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if runtimeHealAttempted { return false }
            runtimeHealAttempted = true
            return true
        }

        func isHealAttempted() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            return runtimeHealAttempted
        }
    }

    private nonisolated static let axHealBox = AXHealStateBox()

    /// B374 并发审计：AX 权限缺失提示的去重闸（B328 AXHealStateBox 同款锁盒形态）。
    /// 「每进程只提示一次」的 check+set 收进同一临界区；beep / NSWorkspace.open
    /// 在调用方锁外执行。internal：Runner 并发轰炸直测独立实例（零 beep、零开窗）。
    final class AccessibilityPromptGate: @unchecked Sendable {
        private let lock = NSLock()
        private var didPrompt = false

        /// 锁内原子占位：首次返回 true（调用方执行提示动作），其后恒 false。
        @discardableResult
        func beginPromptIfFirst() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if didPrompt { return false }
            didPrompt = true
            return true
        }
    }

    /// 运行期自愈执行体：5s 复核仍假 → detached 看护自拉起；无法可靠自拉起
    /// （非 bundle / 看护派生失败）则保持运行走人工提示，绝不无人拉起。
    private func scheduleRuntimeSelfHeal() {
        log("[WindowManager] runtime self-heal scheduled (5s confirm)", level: .warn)
        CrashContextRecorder.shared.record("ax_selfheal runtime_scheduled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            let stillUntrusted = !AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": false] as CFDictionary)
            guard stillUntrusted else {
                log("[WindowManager] runtime self-heal: 复核已恢复，取消重启")
                CrashContextRecorder.shared.record("ax_selfheal runtime_recovered_before_relaunch")
                return
            }
            let bundlePath = Bundle.main.bundleURL.path
            guard bundlePath.hasSuffix(".app"),
                  AXSelfHeal.spawnRelaunchWatcher(pid: ProcessInfo.processInfo.processIdentifier, bundlePath: bundlePath) else {
                log("[WindowManager] runtime self-heal: 无法可靠自拉起，保持运行走人工提示", level: .warn)
                CrashContextRecorder.shared.record("ax_selfheal runtime_no_bundle_or_spawn_failed")
                return
            }
            log("[WindowManager] runtime self-heal: 运行期未授权确认 → 派生看护后优雅退出自拉起", level: .warn)
            CrashContextRecorder.shared.record("ax_selfheal runtime_relaunch")
            ExitJournal.recordExit(reason: AXSelfHeal.exitReason)
            NSApp.terminate(nil)
        }
    }

    /// Check whether the app has Accessibility permission (AXIsProcessTrusted).
    ///
    /// Called before toggle operations and at startup. Usually fast (~5ms) but
    /// can block if the system is under load.
    ///
    /// - Returns: true if accessibility permission is granted
    func hasAccessibilityPermission() -> Bool {
        // P-INST-64: AX 权限检查耗时（AXIsProcessTrustedWithOptions 系统调用；启动 + toggle 前置检查，通常 ~5ms 但系统繁忙时可阻塞；slow-op ≥50ms warn）。
        #if PERF_INSTRUMENT
        let hapStart = Date()
        #endif
        let trusted = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": false] as CFDictionary)
        // B328：翻转检测与自愈占位经 AXHealStateBox 锁内原子序列（原「读计算属性→比对→
        // 写计算属性」跨多个无锁访问点，翻转瞬间多线程并发可多占位=多次自拉起）
        let flipResult = WindowManager.axHealBox.detectFlip(trusted: trusted)
        if flipResult.flipped, let last = flipResult.previous {
            let flip = "\(last)→\(trusted)"
            let d = UserDefaults.standard
            d.set(d.integer(forKey: "axTrustRuntimeFlipCount") + 1, forKey: "axTrustRuntimeFlipCount")
            d.set(Date().timeIntervalSince1970, forKey: "axTrustRuntimeFlipLastAt")
            d.set(flip, forKey: "axTrustRuntimeFlipLastDirection")
            log("[WindowManager] AX trust flipped (runtime): \(flip) — 辅助功能授权状态改变，热键/移动可能失效", level: .warn)
            // 运行期自愈挂钩（AXSelfHeal 头注释）：true→false 且本进程未自愈过
            // → 5s 复核防抖后走 detached 看护自拉起；其余翻转只记账。
            switch AXSelfHeal.decideRuntimeFlip(
                nowTrusted: trusted,
                healAlreadyAttempted: WindowManager.axHealBox.isHealAttempted()
            ) {
            case .healOnConfirm:
                // 原子占位：竞态下恰一次 schedule（beginHealIfFirst false = 已被抢先，跳过）
                if WindowManager.axHealBox.beginHealIfFirst() {
                    scheduleRuntimeSelfHeal()
                }
            case .ignoreAlreadyHealed:
                log("[WindowManager] runtime flip false：本进程已自愈过，不自愈（防循环），走人工提示", level: .warn)
            case .ignoreFalseToTrue:
                break
            }
        }
        #if PERF_INSTRUMENT
        let hapMs = elapsedMilliseconds(since: hapStart)
        if hapMs >= 50 {
            log("[WindowManager] hasAccessibilityPermission slow", level: .warn, fields: ["trusted": String(trusted), "durationMs": String(hapMs)])
        }
        #endif
        return trusted
    }

    func notifyAccessibilityPermissionRequired() {
        // P-INST-191: 辅助功能权限缺失通知耗时（NSSound.beep 系统提示音 + NSWorkspace.shared.open 启动 System Settings；toggle/hotkey 检测到权限缺失首次调用，accessibilityPromptGate 去重后续跳过）。
        let naprStart = Date()
        guard accessibilityPromptGate.beginPromptIfFirst() else {
            let durMs = elapsedMilliseconds(since: naprStart)
            if durMs >= 5 { log("[WindowManager] notifyAccessibilityPermissionRequired(skipped) slow", level: .warn, fields: ["durationMs": String(durMs)]) }
            return
        }
        NSSound.beep()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        let durMs = elapsedMilliseconds(since: naprStart)
        if durMs >= 50 { log("[WindowManager] notifyAccessibilityPermissionRequired slow", level: .warn, fields: ["durationMs": String(durMs)]) }
    }
}
