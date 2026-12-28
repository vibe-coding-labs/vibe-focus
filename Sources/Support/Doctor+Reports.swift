import AppKit
import Foundation
import SQLite3

// MARK: - Doctor 报告纯逻辑段（从 Doctor.swift 机械拆出，第四十七轮 T1，零行为变更）
// windowMigration/hookTrigger/sessionPanel/perf 行构建 + audit 新鲜度只读查询 + IO 辅助。

extension Doctor {

    /// B194: 窗口迁移健康报告行（纯函数 Runner 直测）。
    /// - auditNewestAgeS: 审计表最新行距现在秒数；nil=表空/读不到。>1h 视为断写。
    /// - hookResponses: hook.resp.* 计数器按次数降序（归位成功/跳过原因一眼可读）。
    /// - mainForkRecent: 近期日志 FORK-ON-MAIN 行数（主线程同步 fork 活跃度）。
    static func windowMigrationReportLines(
        auditNewestAgeS: Double?,
        hookResponses: [(code: String, count: Int)],
        rollbackOK: Int,
        rollbackFailed: Int,
        mainForkRecent: Int
    ) -> [String] {
        var out = ["[窗口迁移健康] 回车归位 / ⌃Q 往返证据链"]
        switch auditNewestAgeS {
        case .none:
            out.append("  审计通道: ⚠️ 无任何记录（表空或库不可读）")
        case .some(let age) where age > 3600:
            out.append("  审计通道: ⚠️ 疑似断写（最新记录 \(Int(age / 3600)) 小时前；历史上双检互斥 bug 曾静默断 4 天）")
        case .some(let age):
            out.append(String(format: "  审计通道: 正常（最新记录 %.0f 分钟前）", age / 60))
        }
        if hookResponses.isEmpty {
            out.append("  Hook 响应分布: 暂无数据（尚无 hook 事件或快照未落盘）")
        } else {
            let dist = hookResponses.prefix(6).map { "\($0.code)×\($0.count)" }.joined(separator: " ")
            out.append("  Hook 响应分布: \(dist)")
        }
        if rollbackOK == 0 && rollbackFailed == 0 {
            out.append("  残窗回滚: 0 次（未发生收敛失败）")
        } else {
            out.append("  残窗回滚: 成功 \(rollbackOK) / 失败 \(rollbackFailed)（>0 即收敛管线异常，grep rollback 日志）")
        }
        out.append("  主线程 fork(≥100ms, 日志尾): \(mainForkRecent) 次")
        return out
    }

    /// B194: 审计表最新行距现在秒数（--diagnose 跨进程只读 WAL 库；nil=不可读/空表）。
    static func auditNewestAgeSeconds(dbPath: String, now: Date = Date()) -> Double? {
        var db: OpaquePointer?
        guard sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            sqlite3_close(db)
            return nil
        }
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT MAX(created_at) FROM window_audit_log;", -1, &stmt, nil) == SQLITE_OK else {
            return nil
        }
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_ROW, sqlite3_column_type(stmt, 0) != SQLITE_NULL else {
            return nil
        }
        let newest = sqlite3_column_double(stmt, 0)
        return max(0, now.timeIntervalSince1970 - newest)
    }

    /// B192: hook 触发开关报告行（纯函数 Runner 直测）。关=合法默认态
    ///（2026-09-17 用户定调：两触发默认不勾选），只陈述事实+跳过码线索，不作告警。
    /// B196: 增 Notification 等待输入通知行（默认开；关=notification_disabled）。
    static func hookTriggerReportLines(
        triggerOnStop: Bool,
        triggerOnSessionEnd: Bool,
        notifyOnNotification: Bool
    ) -> [String] {
        var out = ["[Hook 触发器] 窗口自动迁移开关"]
        out.append(triggerOnStop
            ? "  Stop 拉主屏（agent 完成→拉到主屏）: 开"
            : "  Stop 拉主屏（agent 完成→拉到主屏）: 关（Stop 事件全部 trigger_disabled_skip）")
        out.append(triggerOnSessionEnd
            ? "  SessionEnd 触发: 开"
            : "  SessionEnd 触发: 关（SessionEnd 事件被忽略）")
        out.append(notifyOnNotification
            ? "  Notification 等待输入通知: 开"
            : "  Notification 等待输入通知: 关（Notification 事件全部 notification_disabled）")
        return out
    }

    /// ISO8601 审计时间 → 距 now 的秒数；解析失败（如信号审计行的 "-"）返回 nil。
    static func ageSeconds(fromISO: String, now: Date) -> TimeInterval? {
        let df = ISO8601DateFormatter()
        df.formatOptions = [.withInternetDateTime]
        guard let date = df.date(from: fromISO) else { return nil }
        return max(0, now.timeIntervalSince(date))
    }

    /// B202: 会话面板报告行（渲染全权委托 SessionPanelLogic 纯函数，Runner 直测）。
    static func sessionPanelReportLines(
        bindings: [WindowState],
        activities: [String: SessionActivity],
        geo: [UInt32: SessionWindowGeo],
        now: Date
    ) -> [String] {
        SessionPanelLogic.reportLines(
            rows: SessionPanelLogic.buildRows(bindings: bindings, activities: activities, geo: geo, now: now),
            now: now
        )
    }

    // MARK: - 性能监控报告（B178，纯逻辑 Runner 直测）

    /// 停顿日志行 + 快照 JSON → 报告行。无任何记录时给「监控未产生事件」的明确交代。
    static func perfReportLines(
        snapshotData: Data?,
        stallLogLines: [String],
        now: Date
    ) -> [String] {
        var out: [String] = ["[性能监控] 主线程停顿（≥250ms WARN / ≥1s ERROR）与窗口作业计数"]
        var parsed: [(at: String, deltaMs: Int, level: String)] = []
        for line in stallLogLines {
            if let p = PerfMonitor.parseStallLogLine(line) { parsed.append(p) }
        }
        var snapshot: PerfMonitorLogic.SnapshotFile?
        if let snapshotData,
           let decoded = try? JSONDecoder().decode(PerfMonitorLogic.SnapshotFile.self, from: snapshotData) {
            snapshot = decoded
        }
        if parsed.isEmpty, snapshot == nil {
            out.append("  无停顿记录、无快照文件（PerfMonitor 未运行或刚装机）")
            return out
        }
        if parsed.isEmpty {
            out.append("  日志尾部无停顿行（好迹象：主线程近期无 ≥250ms 阻塞）")
        } else {
            out.append("  日志尾部停顿 \(parsed.count) 次（最近 ≤5）:")
            for p in parsed.suffix(5) {
                let age = ageSeconds(fromISO: p.at, now: now)
                    .map { String(format: "（%.0f 分钟前）", $0 / 60) } ?? ""
                out.append("    \(p.level) 阻塞 \(p.deltaMs)ms at=\(p.at)\(age)")
            }
        }
        if let snapshot {
            out.append("  快照（自启动累计）：stallCount=\(snapshot.stallCount) generatedAt=\(snapshot.generatedAt)")
            for c in snapshot.counters.prefix(8) {
                let avg = c.count > 0 ? c.totalMs / Double(c.count) : 0
                out.append(String(format: "    %@ ×%d max=%.0fms avg=%.0fms [%@]",
                                  c.name, c.count, c.maxMs, avg,
                                  PerfMonitorLogic.bucketSummary(c.buckets)))
            }
            if let stalls = snapshot.stalls, !stalls.isEmpty {
                out.append("  停顿历史（≤8，新在前）:")
                for s in stalls.reversed() {
                    out.append("    \(s.level) \(s.deltaMs)ms sections=[\(s.sectionsSummary)]\(s.stackSummary.map { " stack=\($0)" } ?? "")")
                }
            }
            if let journal = snapshot.journal, !journal.isEmpty {
                out.append("  主线程轨迹尾部（≤5）:")
                for entry in journal.suffix(5) {
                    out.append("    \(entry)")
                }
            }
        } else {
            out.append("  快照文件不存在（app 运行满 5 分钟或首次停顿后生成）")
        }
        return out
    }

    // MARK: - IO 辅助

    static func fileState(_ path: String) -> String {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              let size = attrs[.size] as? Int else {
            return "不存在"
        }
        let mtime = (attrs[.modificationDate] as? Date).map { formatForFilename.string(from: $0) } ?? "?"
        return "存在 size=\(size)B mtime=\(mtime)"
    }

    static func filesSortedByMtime(dir: String, prefix: String, suffix: String) -> [(name: String, size: Int, mtime: Date)] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return [] }
        return names.filter { $0.hasPrefix(prefix) && $0.hasSuffix(suffix) }.compactMap { name in
            let path = dir + "/" + name
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
                  let size = attrs[.size] as? Int,
                  let mtime = attrs[.modificationDate] as? Date else { return nil }
            return (name, size, mtime)
        }
        .sorted { $0.mtime > $1.mtime }
    }

    static func tailLines(_ path: String, maxBytes: Int, count: Int) -> [String] {
        guard let fh = FileHandle(forReadingAtPath: path) else { return [] }
        defer { try? fh.close() }
        let size = (try? fh.seekToEnd()) ?? 0
        // 不能写 max(0, size - maxBytes)：UInt64 在小文件上先下溢再 max 已来不及
        let start = size > UInt64(maxBytes) ? size - UInt64(maxBytes) : 0
        try? fh.seek(toOffset: start)
        let data = fh.readDataToEndOfFile()
        let text = String(data: data, encoding: .utf8) ?? ""
        let lines = text.split(separator: "\n").map(String.init)
        return Array(lines.suffix(count))
    }

    private static let formatForFilename: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "MM-dd HH:mm:ss"
        df.locale = Locale(identifier: "en_US_POSIX")
        return df
    }()

    static func formatDate(_ date: Date) -> String {
        formatForFilename.string(from: date)
    }
}
