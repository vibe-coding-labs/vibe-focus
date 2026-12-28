import AppKit
import Foundation
import SQLite3

// MARK: - Doctor 主体报告（从 Doctor.swift 拆出入口与路径，第四十七轮 T1，零行为变更）

enum Doctor {

    struct JournalEvent: Equatable {
        var kind: String
        var pid: Int32
        var at: String
        var reason: String?
        var signalName: String?
        var exe: String?
        var ax: Bool?
    }

    // MARK: - 纯逻辑（镜像测试覆盖）

    static func parseJournalLine(_ line: String) -> JournalEvent? {
        guard let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data),
              let dict = obj as? [String: Any],
              let kind = dict["kind"] as? String,
              kind == "launch" || kind == "exit" || kind == "install" else {
            return nil
        }
        // install 行由 run.sh 写入（无 pid）：pid 用 -1 占位，展示层按 kind 区分。
        let pidValue = (dict["pid"] as? NSNumber)?.int32Value ?? -1
        return JournalEvent(
            kind: kind,
            pid: pidValue,
            at: dict["at"] as? String ?? "-",
            reason: dict["reason"] as? String,
            signalName: dict["name"] as? String,
            exe: dict["exe"] as? String,
            ax: dict["ax"] as? Bool
        )
    }

    /// 辅助功能授权翻转检测：两次相邻 launch 之间 true→false = 授权在运行期间失效
    /// （重装替换二进制后 TCC 拒绝，2026-09-06 实锤）。返回翻转点描述数组。
    static func accessibilityFlips(events: [JournalEvent]) -> [String] {
        let launches = events.filter { $0.kind == "launch" && $0.ax != nil }
        var flips: [String] = []
        var previous: JournalEvent?
        for launch in launches {
            if let prev = previous, let prevAX = prev.ax, let ax = launch.ax, prevAX != ax {
                let direction = prevAX ? "true→false（授权失效，需重新勾选辅助功能）"
                                       : "false→true（已重新授权）"
                flips.append("\(launch.at) pid=\(launch.pid)：\(direction)")
            }
            previous = launch
        }
        return flips
    }

    /// launch 无配对 exit = 进程未走正常退出路径（SIGKILL/kill -9/断电）——外部击杀实证。
    static func unmatchedLaunches(events: [JournalEvent]) -> [JournalEvent] {
        var open: [Int32: JournalEvent] = [:]
        for event in events {
            if event.kind == "launch" {
                open[event.pid] = event
            } else {
                open.removeValue(forKey: event.pid)
            }
        }
        return open.values.sorted { $0.at < $1.at }
    }

    /// 运行期 AX 翻转摘要行（WindowManager.hasAccessibilityPermission 落账的 UserDefaults
    /// 计数）。count<=0 → nil（无运行期翻转，不占报告版面）。
    static func runtimeAXFlipLine(count: Int, direction: String?, lastAt: TimeInterval) -> String? {
        guard count > 0 else { return nil }
        let dir = direction ?? "?"
        let at = lastAt > 0 ? ExitJournal.timestamp(Date(timeIntervalSince1970: lastAt)) : "?"
        return "  运行期翻转 \(count) 次（最近 \(dir) @ \(at)）"
    }

    // MARK: - 报告

    static func report(
        paths: DoctorPaths = .live(),
        now: Date = Date(),
        sessionPanelLines: [String]? = nil
    ) -> String {
        var out: [String] = []
        let pid = ProcessInfo.processInfo.processIdentifier
        out.append("=== VibeFocus Doctor (\(ExitJournal.timestamp(now)), pid=\(pid) \(ProcessInfo.processInfo.processName)) ===")

        // 实例生命周期
        var events: [JournalEvent] = []
        let journalText = try? String(contentsOfFile: paths.journalPath, encoding: .utf8)
        if let text = journalText {
            events = text.split(separator: "\n").compactMap { parseJournalLine(String($0)) }
        }
        out.append("")
        out.append("[实例生命周期] \(paths.journalPath)")
        if events.isEmpty {
            out.append("  （无记录或文件不可读）")
        } else {
            out.append("  共 \(events.count) 条事件，最近 \(min(12, events.count)) 条：")
            for e in events.suffix(12) {
                switch e.kind {
                case "launch":
                    let axTag = e.ax.map { " ax=\($0)" } ?? ""
                    out.append("  launch pid=\(e.pid) at=\(e.at) exe=\(e.exe ?? "?")\(axTag)")
                case "install":
                    out.append("  install    at=\(e.at) \(e.reason ?? "?")")
                default:
                    let sig = e.signalName.map { " signal=\($0)" } ?? ""
                    out.append("  exit    pid=\(e.pid) at=\(e.at) reason=\(e.reason ?? "?")\(sig)")
                }
            }
        }

        // 最近一次死亡（排查时最想知道的第一件事）
        if let lastExit = events.last(where: { $0.kind == "exit" }) {
            var line = "pid=\(lastExit.pid) reason=\(lastExit.reason ?? "?")"
            if let sig = lastExit.signalName { line += " signal=\(sig)" }
            if let age = ageSeconds(fromISO: lastExit.at, now: now) {
                line += String(format: "（%.0f 分钟前）", age / 60)
            }
            out.append("")
            out.append("[最近一次死亡] \(line)")
        } else {
            out.append("")
            out.append("[最近一次死亡] 无退出记录")
        }

        // 辅助功能授权时间线
        out.append("")
        let axLaunches = events.filter { $0.kind == "launch" && $0.ax != nil }
        if let latest = axLaunches.last, let ax = latest.ax {
            out.append("[辅助功能授权] 当前：\(ax ? "已授权" : "未授权（热键/窗口管理失效，请到系统设置勾选）")")
            let flips = accessibilityFlips(events: events)
            if flips.isEmpty {
                out.append("  审计期内无 true/false 翻转。")
            } else {
                out.append("  检测到 \(flips.count) 次翻转：")
                for f in flips.suffix(5) {
                    out.append("    \(f)")
                }
            }
            let d = UserDefaults.standard
            if let runtimeLine = runtimeAXFlipLine(
                count: d.integer(forKey: "axTrustRuntimeFlipCount"),
                direction: d.string(forKey: "axTrustRuntimeFlipLastDirection"),
                lastAt: d.double(forKey: "axTrustRuntimeFlipLastAt")) {
                out.append(runtimeLine)
            }
        } else {
            out.append("[辅助功能授权] 审计中无 ax 记录（旧版本实例）")
        }

        // 安装副本盘点（2026-09-10 立项：用户每次热键失效第一反应「是不是又装了两个版本」，
        // 本段一条命令给答案：几份活体、谁在跑、各自签名身份）
        let inventory = gatherInstallInventory()
        out.append("")
        out.append("[安装副本盘点] 扫描 ~/Applications 与 /Applications 下的 VibeFocus*")
        out.append(contentsOf: installInventoryLines(copies: inventory.copies, running: inventory.running))

        // 构建能力标记（2026-09-06 部署互踩回归：修复在 main 但装机二进制被旧构建覆盖。
        // 检测对象是「诊断进程自身」这份二进制——对装机 App 跑 --diagnose 即检装机版本）
        out.append("")
        if let caps = BuildCapabilities.detectInOwnBinary() {
            let missingCaps = BuildCapabilities.missing(caps)
            out.append("[构建能力标记] \(BuildCapabilities.summary(caps))")
            out.append(missingCaps.isEmpty
                ? "  关键修复全部在跑的这份二进制里。"
                : "  缺失: \(missingCaps.joined(separator: ", ")) —— 装机二进制落后于代码基线（疑部署互踩/旧构建覆盖）")
        } else {
            out.append("[构建能力标记] 无法读取自身二进制（诊断上下文无执行文件）")
        }

        // 疑似外部击杀（排除还活着的 pid：运行中的实例本来就没有 exit 记录）
        let unmatched = unmatchedLaunches(events: events)
        let alive = unmatched.filter { kill($0.pid, 0) == 0 }
        let deadUnmatched = unmatched.filter { kill($0.pid, 0) != 0 }
        out.append("")
        out.append("[疑似外部击杀（launch 无配对 exit，SIGKILL 类）] \(deadUnmatched.count) 个")
        for e in deadUnmatched.suffix(5) {
            out.append("  pid=\(e.pid) launchedAt=\(e.at) exe=\(e.exe ?? "?")")
        }
        if !alive.isEmpty {
            out.append("  （另有 \(alive.count) 个存活实例尚无退出记录，属正常运行中）")
        }

        // /tmp 现场 + fatal 归档
        out.append("")
        out.append("[致命信号记录现场]")
        out.append("  /tmp fatal: \(fileState(paths.tmpFatalPath))")
        out.append("  /tmp snapshot: \(fileState(paths.tmpSnapshotPath))")
        let archives = filesSortedByMtime(dir: paths.logDir, prefix: "crash-fatal-", suffix: ".log")
        out.append("  归档（最近 \(min(5, archives.count))）:")
        for a in archives.prefix(5) {
            out.append("    \(a.name) \(a.size)B \(formatDate(a.mtime))")
        }

        // .ips 崩溃报告
        let ipsFiles = filesSortedByMtime(dir: paths.diagnosticReportsDir, prefix: "VibeFocus", suffix: ".ips")
        out.append("")
        out.append("[.ips 崩溃报告] 最近 \(min(5, ipsFiles.count))（VibeFocus*）:")
        for f in ipsFiles.prefix(5) {
            out.append("    \(f.name) \(f.size)B \(formatDate(f.mtime))")
        }

        // keepalive 决策日志
        out.append("")
        out.append("[keepalive 决策] \(paths.keepaliveLogPath) 尾部:")
        for line in tailLines(paths.keepaliveLogPath, maxBytes: 8192, count: 5) {
            out.append("    \(line)")
        }

        // 应用日志错误
        out.append("")
        out.append("[应用日志] \(fileState(paths.appLogPath))")
        let logTail = tailLines(paths.appLogPath, maxBytes: 262_144, count: 200)
        let errors = logTail.filter { $0.contains("[ERROR]") }.suffix(5)
        if errors.isEmpty {
            out.append("  尾部无 [ERROR]")
        } else {
            out.append("  最近 [ERROR]（≤5）:")
            for line in errors {
                out.append("    \(line.prefix(300))")
            }
        }

        // B192: hook 触发开关可见化——Stop 拉主屏曾被静默写关（claudeHookTriggerOnStop=false
        // → Stop 全部 trigger_disabled_skip → 窗不会被拉到主屏 → 用户感知「回车不归位」，
        // UPS/Stop 链路本身健康）。--diagnose 直接亮状态，排查不再从响应码反推。
        out.append("")
        out.append(contentsOf: hookTriggerReportLines(
            triggerOnStop: ClaudeHookPreferences.triggerOnStop,
            triggerOnSessionEnd: ClaudeHookPreferences.triggerOnSessionEnd,
            notifyOnNotification: ClaudeHookPreferences.notifyOnNotification
        ))

        // B194: 窗口迁移健康——把「回车为什么不归位/⌃Q 循环是否错乱」的排查产品化：
        // 审计通道新鲜度（B194 前双检互斥 bug 曾静默断写 4 天）+ hook 响应码分布 +
        // 残窗回滚计数 + 主线程 fork 计数，全部来自已埋数据，不再手工 grep。
        let snapshot = PerfMonitor.loadSnapshotFile()
        let respCounters = (snapshot?.counters ?? []).filter { $0.name.hasPrefix("hook.resp.") }
        let hookResponses = respCounters
            .map { (code: String($0.name.dropFirst("hook.resp.".count)), count: $0.count) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.code < $1.code }
        let rollbackOK = snapshot?.counters.first { $0.name == "move.rollback.ok" }?.count ?? 0
        let rollbackFailed = snapshot?.counters.first { $0.name == "move.rollback.failed" }?.count ?? 0
        let mainForkRecent = logTail.filter { $0.contains("[PERF][FORK-ON-MAIN]") }.count
        out.append("")
        out.append(contentsOf: windowMigrationReportLines(
            auditNewestAgeS: auditNewestAgeSeconds(dbPath: NSHomeDirectory() + "/.vibefocus/vibefocus.db"),
            hookResponses: hookResponses,
            rollbackOK: rollbackOK,
            rollbackFailed: rollbackFailed,
            mainForkRecent: mainForkRecent
        ))

        // B202 live 会话面板段：渲染行由公开入口（@MainActor）预构建传入——
        // report(paths:) 保持非隔离（Runner fixture 测试零 yabai fork、零扰动，
        // 默认 nil=不出本段）。
        if let sessionPanelLines {
            out.append("")
            out.append(contentsOf: sessionPanelLines)
        }

        // B178 性能监控：主线程停顿（卡顿取证入口）——看门狗停顿行 + 计数器快照文件。
        let snapshotData = try? Data(contentsOf: URL(fileURLWithPath: PerfMonitor.snapshotPath))
        out.append("")
        out.append(contentsOf: perfReportLines(
            snapshotData: snapshotData,
            stallLogLines: logTail.filter { $0.contains("[PERF][STALL]") },
            now: now
        ))

        out.append("")
        if deadUnmatched.isEmpty {
            out.append("[结论] 无未配对退出记录；结合上方 fatal/ips 段定位历史崩溃。")
        } else {
            out.append("[结论] 存在 \(deadUnmatched.count) 个未配对退出（SIGKILL 类击杀）——")
            out.append("  下一步：比对上方 .ips/归档 mtime 与 launch 时刻；再看 keepalive 决策行。")
        }
        return out.joined(separator: "\n")
    }
}
