import AppKit
import SwiftUI
import Foundation

/// B356 测试缝：yabai space_changed 信号注册的宿主依赖可注入（yabai 执行、
/// Bundle 脚本解析、工作目录文件探测）。默认 nil → 生产真实实现；Runner 注入
/// 假结果即可离线穷尽「检查失败 / 已注册 / Bundle 命中 / 工作目录命中 / 脚本缺失」
/// 五臂，零 fork。
struct YabaiSignalEnvironment {
    var run: ([String]) -> YabaiClient.YabaiResult?
    var bundleScriptPath: () -> String?
    var fileExists: (String) -> Bool
    var currentDirectory: () -> String
}

extension ScreenOverlayManager {

    func setupSignalHandler() {
        // P-INST-244: SIGUSR1 信号监听安装耗时（signal SIG_IGN 注册 + DispatchSource.makeSignalSource GCD 内核信号源创建 + resume 激活；启动路径调用，内核信号注册可能阻塞；slow-op ≥50ms warn）。
        #if PERF_INSTRUMENT
        let sshStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: sshStart)
            if durMs >= 50 { log("[Overlay] setupSignalHandler slow", level: .warn, fields: ["durationMs": String(durMs)]) }
        }
        #endif
        signal(SIGUSR1, SIG_IGN)

        let source = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        source.setEventHandler { [weak self] in
            guard let self else {
                return
            }
            let timestamp = ISO8601DateFormatter().string(from: Date())
            log("[SIGUSR1] ====== WORKSPACE SWITCH DETECTED at \(timestamp) ======")
            self.triggerForceRefresh(reason: "sigusr1")
        }
        source.resume()

        ScreenOverlayManager.signalSource = source
    }

    func clearSpaceIndexCache() {
        lastQueryTimes.removeAll()
        screenSpaceCache.removeAll()
    }

    func cancelPendingSignalRefreshes() {
        for workItem in pendingSignalRefreshWorkItems {
            workItem.cancel()
        }
        pendingSignalRefreshWorkItems.removeAll()
    }

    func scheduleSignalFollowUpRefreshes() {
        // P-INST-257: SIGUSR1 space 切换后多次 follow-up 刷新调度入口（N 个 DispatchWorkItem 构造 + asyncAfter 调度 refreshSpaceIndices P-INST-245；space 切换触发，实际刷新在闭包内已覆盖，此处归因调度入口）。
        #if PERF_INSTRUMENT
        let ssfStart = Date()
        defer {
            log("[Overlay] scheduleSignalFollowUpRefreshes finished", level: .debug, fields: ["count": String(signalFollowUpRefreshDelays.count), "durationMs": String(elapsedMilliseconds(since: ssfStart))])
        }
        #endif
        for (offset, delay) in signalFollowUpRefreshDelays.enumerated() {
            let isLast = offset == signalFollowUpRefreshDelays.count - 1
            let workItem = DispatchWorkItem { [weak self] in
                guard let self else {
                    return
                }
                log("[SIGUSR1] Follow-up refresh (\(Int(delay * 1000))ms after signal)")
                self.refreshSpaceIndices(force: true)
                if isLast {
                    log("[SIGUSR1] ====== WORKSPACE SWITCH HANDLING COMPLETE ======")
                }
            }
            pendingSignalRefreshWorkItems.append(workItem)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
        }
    }

    func triggerForceRefresh(reason: String) {
        // P-INST-246: force refresh 编排端到端耗时（cancelPendingSignalRefreshes + clearSpaceIndexCache + refreshSpaceIndices P-INST-245 + scheduleSignalFollowUpRefreshes DispatchWorkItem 调度；SIGUSR1 信号/handleScreenChange/toggle 后调用，force refresh 主线程归因）。
        #if PERF_INSTRUMENT
        let tfrStart = Date()
        defer {
            log("[Overlay] triggerForceRefresh finished", level: .debug, fields: ["reason": reason, "durationMs": String(elapsedMilliseconds(since: tfrStart))])
        }
        #endif
        let now = Date()
        // Batch 12：去重判定提纯为 OverlayRefreshPolicy.isDuplicateForceTrigger（语义不变）。
        let duplicate = OverlayRefreshPolicy.isDuplicateForceTrigger(lastTriggerAt: lastForceRefreshTriggerAt, now: now, minInterval: minForceRefreshTriggerInterval)
        // 2026-09-11 停格修复：space-state 广播任何分支都不吞。
        // 2026-09-12 索引停格根治（B175）：挂起不再把事件刷新降级为 broadcastOnly。
        // 挂起只治理兜底 Timer 的周期 fork；事件刷新（SIGUSR1/插拔/toggle 后）是
        // 「真相展示」——refreshSpaceIndices(force:) 本就穿透 suspend，B162 的
        // 「overlay 本就隐藏」前提不成立（overlay 不随设置窗持焦隐藏，多屏独立
        // Spaces 下另一屏角标全程可见，实测角标停格 7.2s）。去重重复 → 只免重活、
        // 广播照发（minimap 不许因去重停格）。
        switch OverlayRefreshPolicy.forceRefreshDecision(suspended: automaticRefreshSuspended, duplicate: duplicate) {
        case .broadcastOnly:
            log("[FORCE_REFRESH] Duplicate trigger: broadcasting only (heavy refresh skipped), reason=\(reason), suspended=\(automaticRefreshSuspended)")
            NotificationCenter.default.post(name: .vibefocusSpaceStateMayHaveChanged, object: nil)
        case .refreshAndBroadcast:
            lastForceRefreshTriggerAt = now
            log("[FORCE_REFRESH] Triggered by reason=\(reason), suspended=\(automaticRefreshSuspended), clearing caches and refreshing")
            // 广播给非 overlay 消费方（设置页 minimap 等）：去重闸之后发出，
            // 频率已与本函数的真实刷新率一致，不会放大 yabai fork。
            NotificationCenter.default.post(name: .vibefocusSpaceStateMayHaveChanged, object: nil)
            cancelPendingSignalRefreshes()
            clearSpaceIndexCache()
            refreshSpaceIndices(force: true)
            scheduleSignalFollowUpRefreshes()
        }
    }

    /// P3.6: toggle 后 force refresh debounce。连续 toggle（主场景）取消前一个 work item，只在 toggle 停止
    /// 300ms 后刷新一次（20 toggle 60 refresh → 1 refresh）。toggle 的 yabai window --space(focus=false)
    /// 只移窗口不改可见 space，overlay 编号不变，延后刷新无视觉影响。省下的 yabai 带宽留给下次 toggle 的
    /// 同步 captureSpaceContext/visibleSpaceIndex query —— yabai 单进程串行，force refresh 后台 Task 的
    /// query 堆积会占用 yabai，让 toggle 同步 fork 排队（实测前置 query 650ms + p2SpaceMoveMs 6→36ms）。
    /// 300ms 窗口覆盖典型连续 toggle 间隔（~2s），仅在用户停止 toggle 后补一次 overlay 刷新。
    func schedulePostToggleRefresh(reason: String) {
        // P-INST-256: toggle 后防抖刷新调度入口（cancel 旧 workItem + DispatchWorkItem 0.3s 后调度 triggerForceRefresh P-INST-246；toggle 后调用，实际刷新在闭包内已覆盖，此处归因调度入口/去抖频率）。
        #if PERF_INSTRUMENT
        let sptStart = Date()
        defer {
            log("[Overlay] schedulePostToggleRefresh finished", level: .debug, fields: ["reason": reason, "durationMs": String(elapsedMilliseconds(since: sptStart))])
        }
        #endif
        pendingPostToggleRefreshWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            log("[FORCE_REFRESH] Debounced post-toggle refresh firing reason=\(reason)")
            self.triggerForceRefresh(reason: reason)
        }
        pendingPostToggleRefreshWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: workItem)
    }

    func registerYabaiSignals(environment: YabaiSignalEnvironment? = nil) {
        // P-INST-93: yabai space_changed 信号注册耗时（2x YabaiClient.run fork：signal --list 检查 + signal --add 注册；+ Bundle/FileManager 解析 yabai-space-changed.sh 路径；启动/overlay 初始化调用；yabai fork 已由 P-INST-37 chokepoint 内部覆盖，此为顶层聚合）。
        #if PERF_INSTRUMENT
        let rysStart = Date()
        defer {
            log("[ScreenOverlayManager] registerYabaiSignals finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: rysStart))
            ])
        }
        #endif
        let env = environment ?? YabaiSignalEnvironment(
            run: { YabaiClient.run(arguments: $0) },
            bundleScriptPath: { Bundle.main.path(forResource: "yabai-space-changed", ofType: "sh") },
            fileExists: { FileManager.default.fileExists(atPath: $0) },
            currentDirectory: { FileManager.default.currentDirectoryPath }
        )
        guard let checkResult = env.run(["-m", "signal", "--list"]),
              checkResult.exitCode == 0 else { return }

        if checkResult.stdout.contains("vibefocus-space-changed") {
            return
        }

        let scriptPath: String
        if let bundlePath = env.bundleScriptPath() {
            scriptPath = bundlePath
        } else if env.fileExists("Resources/yabai-space-changed.sh") {
            scriptPath = (env.currentDirectory() as NSString).appendingPathComponent("Resources/yabai-space-changed.sh")
        } else {
            log("Could not find yabai-space-changed.sh script in Bundle or project directory")
            return
        }

        let _ = env.run([
            "-m", "signal", "--add",
            "event=space_changed",
            "action=\"\(scriptPath)\"",
            "label=vibefocus-space-changed"
        ])
    }
}
