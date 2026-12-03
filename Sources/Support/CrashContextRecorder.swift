import Foundation

// IPS 解析与文件 I/O 已移至 CrashContextRecorder+IO.swift

final class CrashContextRecorder: @unchecked Sendable {
    /// B180：record 从窗口作业线程（后台串行队列）触发，state/persistScheduled
    /// 由 stateLock 串行化；persistState 读取走锁内快照。
    let stateLock = NSLock()
    static let shared = CrashContextRecorder()

    struct SessionState: Codable {
        var pid: Int32
        var launchedAt: String
        var cleanExit: Bool
        var events: [String]
        var lastIngestedCrashReport: String?
    }

    // IO 面用 var：生产默认值即下方字面量（行为不变）；测试经临时目录注入（B144 路径注入家法），
    // 不得触碰 /tmp 生产上下文。崩溃取证文件由生产进程独占写。
    var stateFileURL = URL(fileURLWithPath: "/tmp/vibefocus-crash-context.json")
    var plainLogFileURL = URL(fileURLWithPath: "/tmp/vibefocus.log")
    var structuredLogFileURL = URL(fileURLWithPath: "/tmp/vibefocus-events.jsonl")
    var plainCrashSnapshotURL = URL(fileURLWithPath: "/tmp/vibefocus-crash-tail.log")
    var structuredCrashSnapshotURL = URL(fileURLWithPath: "/tmp/vibefocus-crash-tail-events.jsonl")
    /// bootstrap 启停崩溃快照落点（原为函数内局部常量，B248 提为属性仅供测试注入）。
    var crashSnapshotURL = URL(fileURLWithPath: "/tmp/vibefocus-crash-snapshot.log")
    let maxEvents = 300
    let plainTailLineLimit = 500
    let structuredTailLineLimit = 1200
    var diagnosticReportsDirectory = URL(
        fileURLWithPath: (NSHomeDirectory() as NSString).appendingPathComponent("Library/Logs/DiagnosticReports"),
        isDirectory: true
    )

    private let timestampFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    var state: SessionState?

    /// 上一次致命信号的记录时间（/tmp/vibefocus-crash-fatal.log 的 mtime）。
    /// 由 `capturePreviousCrashFatalDate()` 在启动最早期捕获——必须先于
    /// `installCrashSignalHandlers()` 内部的归档（move 走原文件）执行。
    /// B380 锁面审计注记：本属性未收 stateLock 体系（写=capture 启动主线程、
    /// 读=isWithinCrashLoopWindow 在 ScreenOverlayManager.init 主线程），
    /// 安全依赖「capture 先于一切 overlay init」的启动时序约定——新增读写
    /// 点必须维持主线程限域，或先把它收进 stateLock。
    var previousCrashFatalAt: Date?

    /// 启动最早期捕获上次致命信号的时间（供崩溃循环熔断判定）。
    ///
    /// ## 场景
    /// - AppDelegate.applicationDidFinishLaunching 第一行调用，先于
    ///   installCrashSignalHandlers()（其 archive 逻辑会把 fatal 文件 move 归档）；
    /// - 空文件视为无崩溃记录（O_APPEND 创建的空文件是正常启动痕迹）。
    ///
    /// B360 测试缝：路径参数化（默认值即生产路径，调用方零改动），成功分支可在
    /// 临时文件上直测，不碰生产 fatal 记录。
    func capturePreviousCrashFatalDate(fatalPath: String = diagnosticFatalLogPath()) {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: fatalPath),
              let size = attrs[.size] as? Int, size > 0,
              let mtime = attrs[.modificationDate] as? Date else {
            return
        }
        previousCrashFatalAt = mtime
        log("Previous crash-fatal record captured (pre-archive)", level: .warn, fields: [
            "mtime": nowString(from: mtime),
            "ageSeconds": String(Date().timeIntervalSince(mtime))
        ])
    }

    /// 崩溃循环检测：上次致命信号是否发生在 maxAge 秒内。
    ///
    /// ## 场景
    /// - ScreenOverlayManager.init 据此置 `crashLoopSuppressed`（熔断 overlay 窗口创建）；
    /// - 背景：屏幕坏配置持续时"启动→创建 overlay→SIGSEGV→keepalive 10s 拉起→再崩"
    ///   形成每 10 秒一次的崩溃循环（7-18、8-10 的 crash-fatal 归档每 10 秒一个实证）。
    func isWithinCrashLoopWindow(maxAge: TimeInterval = 60) -> Bool {
        guard let date = previousCrashFatalAt else { return false }
        return Date().timeIntervalSince(date) < maxAge
    }

    private func nowString(from date: Date) -> String {
        timestampFormatter.string(from: date)
    }

    /// 异步写入队列 — 避免在 toggle 热路径中阻塞主线程
    private let persistQueue = DispatchQueue(label: "com.vibefocus.crash-persist", qos: .utility)
    /// 防抖标志：避免快速连续 record 调用时频繁写入磁盘
    private var persistScheduled = false
    private let persistDebounceInterval: TimeInterval = 0.5

    private init() {}

    func bootstrap() {
        // P-INST-80: 启动崩溃恢复初始化总耗时（启动路径一次性；含 loadState + fileExists/removeItem crashSnapshot + Data(contentsOf stateFileURL) read + atomic write + latestCrashReportURL 目录扫描 + String(contentsOf) crash report read + persistState 写；崩溃报告目录扫描 + IPS JSON parse 在崩溃后首次启动可能耗时；启动归因）。
        #if PERF_INSTRUMENT
        let bootstrapStart = Date()
        defer {
            log("CrashContextRecorder.bootstrap finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: bootstrapStart))
            ])
        }
        #endif
        log("CrashContextRecorder.bootstrap entry", level: .debug)
        let previous = loadState()

        // 如果上次是 cleanExit，不需要保留旧的 crash snapshot
        if let prev = previous, prev.cleanExit {
            if FileManager.default.fileExists(atPath: crashSnapshotURL.path) {
                try? FileManager.default.removeItem(at: crashSnapshotURL)
                log("CrashContextRecorder.bootstrap removed stale crash snapshot (previous clean exit)", level: .debug)
            }
        }

        // 如果上次是非 cleanExit，保存 crash snapshot（tail of recent logs）
        if let prev = previous, !prev.cleanExit {
            if let snapshotData = try? Data(contentsOf: stateFileURL),
               let snapshotText = String(data: snapshotData, encoding: .utf8) {
                var snapshotLines = snapshotText.split(separator: "\n", omittingEmptySubsequences: false)
                if snapshotLines.count > 500 {
                    snapshotLines = Array(snapshotLines.suffix(500))
                }
                let trimmed = snapshotLines.joined(separator: "\n")
                try? trimmed.data(using: .utf8)?.write(to: crashSnapshotURL, options: .atomic)
                log("CrashContextRecorder.bootstrap saved crash snapshot", level: .debug, fields: ["lineCount": String(snapshotLines.count)])
            }
        }

        // 检查是否有新的 macOS crash report
        if let prev = previous, !prev.cleanExit,
           let reportURL = latestCrashReportURL(),
           let reportText = try? String(contentsOf: reportURL, encoding: .utf8),
           reportText.contains("VibeFocus") {
            let reportName = reportURL.lastPathComponent

            // 仅当报告比上次记录的更新时才处理
            if prev.lastIngestedCrashReport != reportName {
                guard let payload = parseIPSJSONPayloadAndLog(from: reportText) else {
                    log("CrashContextRecorder.bootstrap found crash report but failed to parse IPS payload", level: .warn, fields: ["report": reportName])
                    let newState = SessionState(
                        pid: ProcessInfo.processInfo.processIdentifier,
                        launchedAt: nowString(),
                        cleanExit: false,
                        events: prev.events,
                        lastIngestedCrashReport: reportName
                    )
                    stateLock.lock()
                    // B248 修复：先赋值再追加——原序 appendEventLocked 落在旧 state 上、
                    // 随即被 newState 覆盖，parse_failed 事件从未进入事件日志。
                    state = newState
                    appendEventLocked("crash_report file=\(reportName) (parse_failed)")
                    stateLock.unlock()
                    persistState()
                    return
                }

                let captureTime = payload["captureTime"] as? String ?? "unknown"
                let procLaunch = payload["procLaunch"] as? String ?? "unknown"

                let exception = payload["exception"] as? [String: Any]
                let termination = payload["termination"] as? [String: Any]
                let exceptionType = exception?["type"] as? String ?? "unknown"
                let exceptionSignal = exception?["signal"] as? String ?? "unknown"
                let exceptionSubtype = exception?["subtype"] as? String ?? "unknown"
                let terminationIndicator = termination?["indicator"] as? String ?? "unknown"

                var queueName = "unknown"
                var topFrameSymbol = "unknown"
                if let threads = payload["threads"] as? [[String: Any]],
                   let faultingThread = threads.firstIndex(where: { ($0["triggered"] as? Bool) == true }) {
                    let thread = threads[faultingThread]
                    if let frames = thread["frames"] as? [[String: Any]] {
                        let firstFrame = frames.first {
                            ($0["symbol"] as? String)?.isEmpty == false
                        }
                        topFrameSymbol = firstFrame?["symbol"] as? String ?? "unknown"
                    }
                    queueName = thread["queue"] as? String ?? "unknown"
                }

                log("CrashContextRecorder.bootstrap ingested crash report", level: .warn, fields: [
                    "report": reportName,
                    "captureTime": captureTime,
                    "procLaunch": procLaunch,
                    "exceptionType": exceptionType,
                    "exceptionSignal": exceptionSignal,
                    "exceptionSubtype": exceptionSubtype,
                    "terminationIndicator": terminationIndicator,
                    "queue": queueName,
                    "topFrame": topFrameSymbol
                ])

                let newState = SessionState(
                    pid: ProcessInfo.processInfo.processIdentifier,
                    launchedAt: nowString(),
                    cleanExit: false,
                    events: prev.events,
                    lastIngestedCrashReport: reportName
                )
                stateLock.lock()
                // 2026-08-31 修复：此前构造的 newState 从未赋给 state（state 尚为 nil，
                // `state?.lastIngestedCrashReport` 是 no-op），reportName 不会持久化，
                // 同一崩溃报告会被重复 ingest。改为有效赋值。
                // B248 修复：先赋值再追加——原序 appendEventLocked 落在旧 state 上、
                // 随即被 newState 覆盖，ingest 事件从未进入事件日志。
                state = newState
                appendEventLocked("crash_report file=\(reportName) exception=\(exceptionType) signal=\(exceptionSignal) frame0=\(topFrameSymbol)")
                stateLock.unlock()
                persistState()
                return
            }
        }

        var newState = SessionState(
            pid: ProcessInfo.processInfo.processIdentifier,
            launchedAt: nowString(),
            cleanExit: false,
            events: [],
            lastIngestedCrashReport: nil
        )
        // 保留上次最后一条事件作为上下文
        if let lastEvent = previous?.events.last {
            newState.events.append(lastEvent)
        }
        stateLock.lock()
        state = newState
        stateLock.unlock()
        persistState()
        log("CrashContextRecorder.bootstrap exit", level: .debug)
    }

    nonisolated func record(_ event: String) {
        stateLock.lock()
        appendEventLocked(event)
        let shouldSchedule = !persistScheduled
        persistScheduled = true
        stateLock.unlock()
        // Debounced persist: 不每次都立即写磁盘
        guard shouldSchedule else { return }
        persistQueue.asyncAfter(deadline: .now() + persistDebounceInterval) { [weak self] in
            guard let self else { return }
            self.stateLock.lock()
            self.persistScheduled = false
            self.stateLock.unlock()
            self.persistState()
        }
    }

    func markCleanExit() {
        stateLock.lock()
        state?.cleanExit = true
        stateLock.unlock()
        captureRecentLogTail(context: "clean_exit")
        persistState()
        log("CrashContextRecorder.markCleanExit", level: .debug)
    }

    // MARK: - Utility

    func nowString() -> String {
        timestampFormatter.string(from: Date())
    }
}
