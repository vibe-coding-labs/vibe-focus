import Foundation
import Csqlite3
@testable import VibeFocusKit

// Tests/Runner/RunnerStoreDatabaseTests.swift — B299：WindowStateStore+Database 域直测。
// 开库/迁移/错误分支全链在临时目录承载（VIBEFOCUS_DB_PATH 环境注入缝 + ShellRunner
// 预置 legacy 库），零触生产 ~/.vibefocus。覆盖：env 路径分支（含父目录自动创建）、
// 垃圾文件库 WAL/schema/prepare 连锁败、写锁 BUSY step 失败、PK 迁移三态
// （成功含 OR IGNORE 去重 / 建表失败 / 拷贝失败回滚）、六线程并发轰炸 FULLMUTEX 回归锁
// （2026-10 崩溃波：共享连接多线程 prepare 踩坏解析器堆）。
// B362 追加：saveToggleRecord 四条 SQL 失败臂（prepare/step × UPDATE/INSERT）与
// 迁移事务内 DROP TABLE 失败回滚（windows 为视图）。

extension RunnerHarness {
    func runStoreDatabaseTests() {
        let dir = NSTemporaryDirectory() + "vf-ut-storedb-\(UUID().uuidString)/"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        // ===== A. VIBEFOCUS_DB_PATH 环境注入缝：dbPath nil 时走 env 分支，父目录自动创建 =====
        do {
            let envPath = dir + "nested/env.db"
            setenv("VIBEFOCUS_DB_PATH", envPath, 1)
            defer { unsetenv("VIBEFOCUS_DB_PATH") }
            let store = WindowStateStore()
            check("storeDB: env 注入路径开库成功（db 连接非 nil）", store.db != nil)
            check("storeDB: env 路径父目录自动创建", FileManager.default.fileExists(atPath: envPath))
        }

        // ===== B. 垃圾文件库：open 懒成功，WAL/schema/save prepare 连锁败（零崩溃）=====
        do {
            let p = dir + "garbage.db"
            try? Data("this is definitely not a sqlite database".utf8).write(to: URL(fileURLWithPath: p))
            let store = WindowStateStore(dbPath: p)
            check("storeDB: 垃圾文件库构造不崩", true)
            check("storeDB: 垃圾库 loadPreference 优雅 nil", store.loadPreference(key: "k") == nil)
            store.savePreference(key: "k", value: "v")
            check("storeDB: 垃圾库 savePreference 走 prepare 失败分支不崩", true)
            check("storeDB: 垃圾库 runSchema 走 schema error 分支不崩", true)
        }

        // ===== C. 写锁 BUSY：第二连接 BEGIN EXCLUSIVE 持锁 → savePreference step 失败分支 =====
        do {
            let p = dir + "busy.db"
            let s1 = WindowStateStore(dbPath: p)
            let s2 = WindowStateStore(dbPath: p)
            s2.runSchema("BEGIN EXCLUSIVE;")
            s1.savePreference(key: "locked", value: "v1")
            check("storeDB: 持锁期间 savePreference step 失败分支不崩", true)
            check("storeDB: 持锁期间读旧值不受影响", s1.loadPreference(key: "locked") == nil)
            s2.runSchema("COMMIT;")
            s1.savePreference(key: "locked", value: "v2")
            check("storeDB: 放锁后写入成功可读", s1.loadPreference(key: "locked") == "v2")
        }

        // ===== D. legacy PK(pid,tty) 迁移成功路：数据平移 + window_id 去重 =====
        do {
            let p = dir + "legacy-ok.db"
            let legacy = """
                CREATE TABLE windows (window_id INTEGER, pid INTEGER NOT NULL,
                    tty TEXT NOT NULL DEFAULT '', ax_window_number INTEGER, app_name TEXT,
                    bundle_id TEXT, title TEXT, term_session_id TEXT, iterm_session_id TEXT,
                    kitty_window_id TEXT, wezterm_pane TEXT, env_window_id TEXT,
                    session_id TEXT, cwd TEXT, model TEXT,
                    orig_x REAL, orig_y REAL, orig_w REAL, orig_h REAL,
                    target_x REAL, target_y REAL, target_w REAL, target_h REAL,
                    source_space INTEGER, source_display INTEGER, source_yabai_disp INTEGER,
                    source_disp_space INTEGER, target_display INTEGER, toggle_reason TEXT,
                    toggled_at REAL, is_completed INTEGER NOT NULL DEFAULT 0,
                    created_at REAL NOT NULL, updated_at REAL NOT NULL, completed_at REAL,
                    PRIMARY KEY(pid, tty));
                INSERT INTO windows(window_id,pid,tty,session_id,created_at,updated_at,is_completed)
                    VALUES (1,100,'tty1','s1',1,1,0),(1,101,'tty2','s2',1,1,0),(2,102,'tty3','s3',1,1,0);
                """
            _ = ShellRunner.run(executable: "/usr/bin/sqlite3", arguments: [p, legacy])
            let store = WindowStateStore(dbPath: p)
            check("storeDB: legacy 库迁移后连接可用", store.db != nil)
            let probe = ShellRunner.run(
                executable: "/usr/bin/sqlite3", arguments: [p, "SELECT count(*) FROM windows;"])
            check("storeDB: 迁移平移 3 行且 window_id=1 去重为 2 行",
                  probe?.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "2")
            let pk = ShellRunner.run(
                executable: "/usr/bin/sqlite3",
                arguments: [p, "SELECT name FROM pragma_table_info('windows') WHERE pk=1;"])
            check("storeDB: 迁移后 PK 变为 window_id",
                  pk?.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "window_id")
        }

        // ===== E. 拷贝失败回滚：legacy 表缺列 → windows_v2 建成后 DROP，原表原样 =====
        do {
            let p = dir + "legacy-rollback.db"
            let legacy = """
                CREATE TABLE windows (pid INTEGER NOT NULL, tty TEXT NOT NULL DEFAULT '',
                    window_id INTEGER, session_id TEXT, created_at REAL NOT NULL,
                    updated_at REAL NOT NULL, is_completed INTEGER NOT NULL DEFAULT 0,
                    PRIMARY KEY(pid, tty));
                INSERT INTO windows(window_id,pid,tty,session_id,created_at,updated_at,is_completed)
                    VALUES (7,200,'ttyX','sX',1,1,0);
                """
            _ = ShellRunner.run(executable: "/usr/bin/sqlite3", arguments: [p, legacy])
            let store = WindowStateStore(dbPath: p)
            check("storeDB: 拷贝失败回滚后连接不悬空", store.db != nil)
            let probe = ShellRunner.run(
                executable: "/usr/bin/sqlite3",
                arguments: [p, "SELECT count(*) FROM (SELECT name FROM sqlite_master WHERE name='windows_v2');"])
            check("storeDB: 回滚后无 windows_v2 残留",
                  probe?.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "0")
            let rows = ShellRunner.run(
                executable: "/usr/bin/sqlite3", arguments: [p, "SELECT count(*) FROM windows;"])
            check("storeDB: 回滚后原表数据原样", rows?.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "1")
        }

        // ===== F. 建表失败：windows_v2 已被占用 → 迁移中止，原表 PK 不动 =====
        do {
            let p = dir + "legacy-v2occupied.db"
            let legacy = """
                CREATE TABLE windows (pid INTEGER NOT NULL, tty TEXT NOT NULL DEFAULT '',
                    window_id INTEGER, session_id TEXT, created_at REAL NOT NULL,
                    updated_at REAL NOT NULL, is_completed INTEGER NOT NULL DEFAULT 0,
                    PRIMARY KEY(pid, tty));
                CREATE TABLE windows_v2 (dummy TEXT);
                """
            _ = ShellRunner.run(executable: "/usr/bin/sqlite3", arguments: [p, legacy])
            let store = WindowStateStore(dbPath: p)
            check("storeDB: windows_v2 被占用时构造不崩", store.db != nil)
            let pk = ShellRunner.run(
                executable: "/usr/bin/sqlite3",
                arguments: [p, "SELECT count(*) FROM (SELECT name FROM pragma_table_info('windows') WHERE pk=1 AND name='pid');"])
            check("storeDB: 迁移中止后原表 PK 保持 (pid,...) 不动",
                  pk?.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "1")
        }

        // ===== G. 并发轰炸回归锁（2026-10 崩溃波：六起 SIGSEGV/SIGBUS 全落在 sqlite3Prepare）=====
        // 形态复刻：主线程 tick 读（findWindowStateByWindowID）+ 后台 toggle 队列写
        // （saveToggleRecord UPDATE→changes→INSERT）+ prune 清理，共用一个连接并发轰炸。
        // macOS 系统 libsqlite3 threadsafe()=2（multi-thread），连接须以 FULLMUTEX 打开
        // 才能跨线程共用；退回 sqlite3_open 本段会在 1 秒内崩掉整个 Runner（红已演示）。
        do {
            let p = dir + "conc.db"
            let store = WindowStateStore(dbPath: p)
            let makeRec: @Sendable (Int) -> ToggleRecord = { i in
                ToggleRecord(windowID: UInt32(4242 + i % 3), pid: 100,
                             bundleIdentifier: "com.googlecode.iterm2", appName: "iTerm2",
                             origFrame: CGRect(x: 1, y: 2, width: 300, height: 200),
                             sourceSpace: 1, sourceDisplay: 0, sourceYabaiDisp: 1, sourceDispSpace: 1,
                             targetFrame: CGRect(x: 0, y: 0, width: 1000, height: 800),
                             targetDisplay: 0, toggledAt: Date(), sessionID: nil)
            }
            store.saveToggleRecord(makeRec(0))
            check("storeDB: 并发段种子行落库可读", store.findWindowStateByWindowID(4242) != nil)

            let group = DispatchGroup()
            let deadline = Date().addingTimeInterval(1.0)
            for i in 0..<6 {
                group.enter()
                DispatchQueue.global().async {
                    defer { group.leave() }
                    while Date() < deadline {
                        switch i % 3 {
                        case 0: store.saveToggleRecord(makeRec(i))
                        case 1: _ = store.findWindowStateByWindowID(UInt32(4242 + i % 3))
                        default: _ = store.pruneExpiredWindowStates(activeRetention: 3600, completedRetention: 3600)
                        }
                    }
                }
            }
            check("storeDB: 六线程并发轰炸 1s 存活（FULLMUTEX 回归锁）",
                  group.wait(timeout: .now() + 10) == .success)
            store.saveToggleRecord(makeRec(0))
            check("storeDB: 轰炸后连接仍可写读",
                  store.findWindowStateByWindowID(4242) != nil)
        }

        // ===== H. saveToggleRecord 四条 SQL 失败臂（B362）=====
        // 临时库上分别制造：UPDATE prepare 失败（表缺失）、UPDATE step 失败（CHECK 约束）、
        // INSERT prepare 失败（UPDATE 列齐但 INSERT 列缺）、INSERT step 失败（NOT NULL
        // 列缺省）。四臂都应记日志后安全返回，零崩溃、零部分写入。
        do {
            func mkRec(_ wid: UInt32) -> ToggleRecord {
                ToggleRecord(windowID: wid, pid: 100,
                             bundleIdentifier: "com.googlecode.iterm2", appName: "iTerm2",
                             origFrame: CGRect(x: 1, y: 2, width: 300, height: 200),
                             sourceSpace: 1, sourceDisplay: 0, sourceYabaiDisp: 1, sourceDispSpace: 1,
                             targetFrame: CGRect(x: 0, y: 0, width: 1000, height: 800),
                             targetDisplay: 0, toggledAt: Date(), sessionID: nil)
            }
            func exec(_ store: WindowStateStore, _ sql: String) {
                guard let db = store.db else { return }
                sqlite3_exec(db, sql, nil, nil, nil)
            }
            func scalar(_ store: WindowStateStore, _ sql: String) -> Double? {
                guard let db = store.db else { return nil }
                var stmt: OpaquePointer?
                guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
                defer { sqlite3_finalize(stmt) }
                guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
                return sqlite3_column_double(stmt, 0)
            }
            let updateCols = """
                window_id INTEGER, orig_x REAL, orig_y REAL, orig_w REAL, orig_h REAL,
                target_x REAL, target_y REAL, target_w REAL, target_h REAL,
                source_space INTEGER, source_display INTEGER, source_yabai_disp INTEGER,
                source_disp_space INTEGER, target_display INTEGER, toggle_reason TEXT,
                toggled_at REAL, updated_at REAL
                """

            // H1: 表缺失 → UPDATE prepare 失败
            do {
                let store = WindowStateStore(dbPath: dir + "h1.db")
                exec(store, "DROP TABLE IF EXISTS windows;")
                store.saveToggleRecord(mkRec(7001))
                check("storeDB H1: windows 表缺失 → UPDATE prepare 失败安全返回",
                      scalar(store, "SELECT count(*) FROM sqlite_master WHERE name='windows';") == 0)
            }

            // H2: CHECK 约束违例 → UPDATE step 失败（既有行不被部分写入）
            do {
                let store = WindowStateStore(dbPath: dir + "h2.db")
                exec(store, "DROP TABLE IF EXISTS windows;")
                exec(store, "CREATE TABLE windows (\(updateCols), CHECK(orig_x < 0));")
                exec(store, "INSERT INTO windows(window_id, orig_x) VALUES(7002, -5);")
                store.saveToggleRecord(mkRec(7002))
                check("storeDB H2: UPDATE step 约束失败 → 旧行保持原值",
                      scalar(store, "SELECT orig_x FROM windows WHERE window_id=7002;") == -5)
            }

            // H3: UPDATE 可准备但 INSERT 列缺失 → INSERT prepare 失败
            do {
                let store = WindowStateStore(dbPath: dir + "h3.db")
                exec(store, "DROP TABLE IF EXISTS windows;")
                exec(store, "CREATE TABLE windows (\(updateCols));")
                store.saveToggleRecord(mkRec(7003))
                check("storeDB H3: INSERT prepare 失败安全返回且零落行",
                      scalar(store, "SELECT count(*) FROM windows;") == 0)
            }

            // H4: NOT NULL 列缺省 → INSERT step 失败
            do {
                let store = WindowStateStore(dbPath: dir + "h4.db")
                exec(store, "DROP TABLE IF EXISTS windows;")
                exec(store, """
                    CREATE TABLE windows (\(updateCols), pid INTEGER, bundle_id TEXT,
                        app_name TEXT, tty TEXT, session_id TEXT, is_completed INTEGER,
                        created_at REAL, req TEXT NOT NULL);
                    """)
                store.saveToggleRecord(mkRec(7004))
                check("storeDB H4: INSERT step 约束失败安全返回且零落行",
                      scalar(store, "SELECT count(*) FROM windows;") == 0)
            }
        }

        // ===== I. 迁移事务内 DROP TABLE 失败（B362）：windows 是视图 =====
        // 视图无法 DROP TABLE → execOrRollback 记日志 + ROLLBACK + 清 windows_v2，
        // 原视图与数据原样保留（事务化迁移的核心不变量）。
        do {
            let p = dir + "legacy-view.db"
            let legacy = """
                CREATE TABLE legacy_base (
                    window_id INTEGER, pid INTEGER NOT NULL, tty TEXT NOT NULL DEFAULT '',
                    ax_window_number INTEGER, app_name TEXT, bundle_id TEXT, title TEXT,
                    term_session_id TEXT, iterm_session_id TEXT, kitty_window_id TEXT,
                    wezterm_pane TEXT, env_window_id TEXT, session_id TEXT, cwd TEXT, model TEXT,
                    orig_x REAL, orig_y REAL, orig_w REAL, orig_h REAL,
                    target_x REAL, target_y REAL, target_w REAL, target_h REAL,
                    source_space INTEGER, source_display INTEGER, source_yabai_disp INTEGER,
                    source_disp_space INTEGER, target_display INTEGER, toggle_reason TEXT,
                    toggled_at REAL, is_completed INTEGER NOT NULL DEFAULT 0,
                    created_at REAL NOT NULL, updated_at REAL NOT NULL, completed_at REAL
                );
                INSERT INTO legacy_base(window_id,pid,tty,session_id,created_at,updated_at,is_completed)
                    VALUES (11,300,'ttyV','sV',1,1,0);
                CREATE VIEW windows AS SELECT * FROM legacy_base;
                """
            _ = ShellRunner.run(executable: "/usr/bin/sqlite3", arguments: [p, legacy])
            let store = WindowStateStore(dbPath: p)
            check("storeDB I1: 视图迁移 DROP TABLE 失败 → 回滚不崩", store.db != nil)
            let kind = ShellRunner.run(
                executable: "/usr/bin/sqlite3",
                arguments: [p, "SELECT type FROM sqlite_master WHERE name='windows';"])
            check("storeDB I2: 回滚后 windows 仍是视图",
                  kind?.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "view")
            let residue = ShellRunner.run(
                executable: "/usr/bin/sqlite3",
                arguments: [p, "SELECT count(*) FROM sqlite_master WHERE name='windows_v2';"])
            check("storeDB I3: 回滚后无 windows_v2 残留",
                  residue?.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "0")
            let rows = ShellRunner.run(
                executable: "/usr/bin/sqlite3",
                arguments: [p, "SELECT count(*) FROM legacy_base;"])
            check("storeDB I4: 回滚后原数据原样",
                  rows?.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "1")
        }

        try? FileManager.default.removeItem(atPath: dir)
    }
}
