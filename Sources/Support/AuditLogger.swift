import Foundation
import SQLite3

/// 窗口变更审计日志服务
/// 记录所有窗口状态变更（toggle、restore、session bind、space move、UserPromptSubmit）
/// 自动清理超过 maxRecords 条的旧记录
final class AuditLogger: @unchecked Sendable {
    /// B180：record 从窗口作业线程触发，缓冲区/防抖标志锁串行化（flush 仍走主线程防抖）。
    private let stateLock = NSLock()
    static let shared = AuditLogger()

    private let maxRecords: Int = 10_000
    private var insertCount: Int = 0
    private let cleanupInterval: Int = 50

    /// 待写入事件缓冲区 — toggle 热路径中仅追加到此数组，不阻塞
    private var pendingEvents: [(eventType: String, windowID: UInt32, pid: Int32?, sessionID: String?, details: [String: String])] = []
    private var flushScheduled = false
    private let flushDebounceInterval: TimeInterval = 0.3

    private let _injectedDB: OpaquePointer?
    private var db: OpaquePointer? { _injectedDB ?? WindowStateStore.shared.db }

    init(db: OpaquePointer? = nil) {
        _injectedDB = db
        createTable()
    }

    // MARK: - Table Setup

    private func createTable() {
        // P-INST-199: audit 表建表耗时（sqlite3_exec CREATE TABLE + 2x CREATE INDEX；AuditLogger init 启动单次调用）。
        #if PERF_INSTRUMENT
        let atStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: atStart)
            if durMs >= 5 { log("[AuditLogger] createTable slow", level: .warn, fields: ["durationMs": String(durMs)]) }
        }
        #endif
        guard let db else { return }
        let sql = """
            CREATE TABLE IF NOT EXISTS window_audit_log (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                event_type TEXT NOT NULL,
                window_id INTEGER NOT NULL,
                pid INTEGER,
                session_id TEXT,
                details TEXT,
                created_at REAL NOT NULL
            );
            """
        if sqlite3_exec(db, sql, nil, nil, nil) != SQLITE_OK {
            let msg = String(cString: sqlite3_errmsg(db))
            log("[AuditLogger] createTable failed: \(msg)", level: .error)
        }
        sqlite3_exec(db, "CREATE INDEX IF NOT EXISTS idx_audit_window_id ON window_audit_log(window_id);", nil, nil, nil)
        sqlite3_exec(db, "CREATE INDEX IF NOT EXISTS idx_audit_created_at ON window_audit_log(created_at);", nil, nil, nil)
    }

    // MARK: - Record

    /// B194 积压看门阈值：缓冲超过此数仍未 flush = 调度链断了（B194 前的
    /// 双检互斥 bug 曾让调度永不上屏，审计通道静默死亡 4 天无人知）。
    static let backlogWarnThreshold = 50

    nonisolated func record(
        eventType: String,
        windowID: UInt32,
        pid: Int32? = nil,
        sessionID: String? = nil,
        details: [String: String] = [:]
    ) {
        // 追加到内存缓冲区 — 不阻塞调用者（B180 锁保护，跨线程追加安全）
        stateLock.lock()
        pendingEvents.append((eventType, windowID, pid, sessionID, details))
        let backlog = pendingEvents.count
        let shouldSchedule = !flushScheduled
        flushScheduled = true
        stateLock.unlock()
        // B194 积压看门：正常防抖窗内缓冲最多几条；堆积超阈值 = flush 调度链
        // 断了（本文件 9/13~9/17 事故的防回归哨兵）——ERROR 留证，事件不丢。
        if backlog >= Self.backlogWarnThreshold {
            log("[AuditLogger] audit backlog \(backlog) events not flushing — schedule chain broken", level: .error)
        }
        guard shouldSchedule else { return }
        scheduleFlush()
    }

    /// 调度异步刷新（带防抖）。
    /// B194 修复双检互斥：旧实现 record() 已把 flushScheduled 置 true，
    /// 此处的 alreadyScheduled guard 恒 return——调度从未发出，审计表自
    /// 2026-09-13 起零写入（4 天无人发现）。现在 schedule 无条件派发，
    /// 旗标只在 flush 闭包内复位。
    private func scheduleFlush() {
        DispatchQueue.main.asyncAfter(deadline: .now() + flushDebounceInterval) { [weak self] in
            guard let self else { return }
            self.stateLock.lock()
            self.flushScheduled = false
            self.stateLock.unlock()
            self.flushPendingEvents()
        }
    }

    /// 批量写入待处理事件到 SQLite
    /// internal 以便测试直接调用（@testable import 可见）
    func flushPendingEvents() {
        // B323：快照与清空必须在同一临界区。旧形态「withLock 快照后锁外 pendingEvents = []」，
        // 并发 record()（B180 窗口作业线程）恰落缝隙时：轻则事件被清空吞掉（审计静默丢事件，
        // B194 同族）；重则锁外 release 与锁内 COW release 对同一缓冲叠加 → 提前 dealloc →
        // malloc 堆损坏 abort（2026-11-24 轰炸红演示实锤：crash 堆栈 _swift_release_dealloc
        // ← flushPendingEvents，SIGABRT）。
        stateLock.lock()
        let events = pendingEvents
        pendingEvents = []
        stateLock.unlock()
        guard !events.isEmpty else { return }
        // P-INST-66: AuditLogger 批量 SQLite 写耗时（异步防抖后执行，N 条 insertEventSync；record() 本身只内存 append 不阻塞，此埋点归因批量写对主线程的占用）。
        let flushStart = Date()
        let flushed = events.count
        defer {
            log("[AuditLogger] flushPendingEvents finished", level: .debug, fields: [
                "events": String(flushed),
                "durationMs": String(elapsedMilliseconds(since: flushStart))
            ])
        }
        guard let db else { return }
        for event in events {
            insertEventSync(
                db: db,
                eventType: event.eventType,
                windowID: event.windowID,
                pid: event.pid,
                sessionID: event.sessionID,
                details: event.details
            )
        }
    }

    /// 同步写入单条事件到 SQLite（内部使用）
    private func insertEventSync(
        db: OpaquePointer,
        eventType: String,
        windowID: UInt32,
        pid: Int32?,
        sessionID: String?,
        details: [String: String]
    ) {
        // P-INST-200: audit 事件同步插入耗时（sqlite3_prepare/bind_text/bind_int64/bind_double/step/finalize INSERT；flushPendingEvents P-INST-66 批量调用，每条事件一次）。
        #if PERF_INSTRUMENT
        let iesStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: iesStart)
            if durMs >= 5 { log("[AuditLogger] insertEventSync slow", level: .warn, fields: ["eventType": eventType, "durationMs": String(durMs)]) }
        }
        #endif
        var stmt: OpaquePointer?
        let sql = """
            INSERT INTO window_audit_log (event_type, window_id, pid, session_id, details, created_at)
            VALUES (?, ?, ?, ?, ?, ?);
            """
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            let msg = String(cString: sqlite3_errmsg(db))
            log("[AuditLogger] insert prepare failed: \(msg)", level: .error)
            return
        }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_text(stmt, 1, eventType, -1, SQLITE_TRANSIENT)
        sqlite3_bind_int64(stmt, 2, Int64(windowID))
        if let pid {
            sqlite3_bind_int(stmt, 3, pid)
        } else {
            sqlite3_bind_null(stmt, 3)
        }
        if let sessionID, !sessionID.isEmpty {
            sqlite3_bind_text(stmt, 4, sessionID, -1, SQLITE_TRANSIENT)
        } else {
            sqlite3_bind_null(stmt, 4)
        }
        if !details.isEmpty,
           let jsonData = try? JSONSerialization.data(withJSONObject: details),
           let jsonStr = String(data: jsonData, encoding: .utf8) {
            sqlite3_bind_text(stmt, 5, jsonStr, -1, SQLITE_TRANSIENT)
        } else {
            sqlite3_bind_null(stmt, 5)
        }
        sqlite3_bind_double(stmt, 6, Date().timeIntervalSince1970)

        if sqlite3_step(stmt) != SQLITE_DONE {
            let msg = String(cString: sqlite3_errmsg(db))
            log("[AuditLogger] insert failed: \(msg)", level: .error)
            return
        }

        // B374 并发审计：insertCount 原为锁外裸 check-then-set（自增→比对→清零），
        // 类头注释只声称「缓冲区/防抖标志锁串行化」，本计数不在其列——安全完全依赖
        // 「flushPendingEvents 只经主队列 scheduleFlush 进入」的隐式约定，而它是
        // internal（B323 回归测试的专职 flusher 线程已直调；出现第二个并发 flusher
        // 即竞态：计数丢失/双 trim）。收进 stateLock：计数段原子化，trimOldRecords
        // （SQLite DELETE，IO）留锁外——叶子锁纪律。竞态下最坏 = 两次过阈值各 trim
        // 一次（幂等 DELETE，无害）。
        stateLock.lock()
        insertCount += 1
        let shouldTrim = insertCount >= cleanupInterval
        if shouldTrim { insertCount = 0 }
        stateLock.unlock()
        if shouldTrim {
            trimOldRecords()
        }
    }

    // MARK: - Cleanup

    func trimOldRecords() {
        // P-INST-201: audit 旧记录清理耗时（sqlite3_prepare/bind_int/step DELETE NOT IN 子查询；flushPendingEvents P-INST-66 后周期调用，保留 maxRecords 条）。
        #if PERF_INSTRUMENT
        let torStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: torStart)
            if durMs >= 5 { log("[AuditLogger] trimOldRecords slow", level: .warn, fields: ["durationMs": String(durMs)]) }
        }
        #endif
        guard let db else { return }
        var stmt: OpaquePointer?
        let sql = """
            DELETE FROM window_audit_log WHERE id NOT IN (
                SELECT id FROM window_audit_log ORDER BY created_at DESC LIMIT ?
            );
            """
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, Int32(maxRecords))
        sqlite3_step(stmt)
    }

    /// Test-only accessor for the injected database pointer
    var testDB: OpaquePointer? { db }
}
