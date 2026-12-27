import AppKit
import CoreGraphics
import Foundation
import Csqlite3
@testable import VibeFocusKit

// Tests/Runner/RunnerCoverageRound45BugfixTests.swift — 第四十五轮审查修复回归（T1）：
// 1) SessionPanelLogic.geoMap：yabai 窗口 id 超 UInt32 上界/负数 → 旧 UInt32(id) SIGILL，
//    修复后越界按非法 id 跳过（保留合法映射）；
// 2) SpaceController.selectRefocusCandidates：id 越界不再崩（旧 map { UInt32($0) } 崩）；
// 3) ScreenOverlayManager.queryDisplayIndexAsync：yabai display id 负值/超界 → 不崩、按不匹配跳过；
// 4) WindowStateStore+Parsing：SQLite window_id 负值/超 UInt32 → 旧 UInt32(Int64) SIGILL，
//    修复后损坏行按 nil 拒绝（load 跳过），合法行照常解析；
// 5) AgentApiRequestDecoder.decodeWindowID：JSON 小数 5.5 旧 NSNumber 分支取整为 5 误收，
//    修复后补整性检查拒绝（5.0 仍接受）；
// 6) ClaudeHookServer+API 路由参数：grid/create 非法 rows/cols 曾 `?? (nil,nil)` 静默用默认
//    网格偏好并真建窗 → 修复后 400 bad_request 零建窗；snapshots/capture/restore 显式非法
//    name/id 曾当缺省（默认名/最近一份）→ 修复后 400 bad_request。
//
// 纪律：SQLite 走临时库；API 只打 400 参数守卫（不进入任何真建窗/快照库写）；零真机。

extension RunnerHarness {
    func runCoverageRound45BugfixTests() {
        // MARK: A. geoMap 越界 id 跳过（修复回归）
        do {
            let windows = [
                YabaiWindowInfo(id: 4_294_967_296, pid: 1, app: "Terminal", title: "huge", space: 9, display: 9,
                                frame: nil, isFloatingRaw: false, hasAXReferenceRaw: true,
                                isMinimizedRaw: false, hasFocusRaw: false),
                YabaiWindowInfo(id: -7, pid: 1, app: "Terminal", title: "neg", space: 8, display: 8,
                                frame: nil, isFloatingRaw: false, hasAXReferenceRaw: true,
                                isMinimizedRaw: false, hasFocusRaw: false),
                YabaiWindowInfo(id: 42, pid: 1, app: "Terminal", title: "ok", space: 2, display: 1,
                                frame: nil, isFloatingRaw: false, hasAXReferenceRaw: true,
                                isMinimizedRaw: false, hasFocusRaw: false),
            ]
            let geo = SessionPanelLogic.geoMap(fromWindows: windows)
            check("round45 geoMap: 超界/负数 id 跳过、合法 id 保留",
                  geo.count == 1 && geo[42]?.space == 2 && geo[42]?.display == 1)
        }

        // MARK: B. selectRefocusCandidates 越界 id 不崩
        do {
            func win(_ id: Int?, space: Int = 1, hasAX: Bool = true, minimized: Bool = false) -> YabaiWindowInfo {
                YabaiWindowInfo(id: id, pid: 1, app: "iTerm2", title: "t", space: space, display: 1,
                                frame: nil, isFloatingRaw: false, hasAXReferenceRaw: hasAX,
                                isMinimizedRaw: minimized, hasFocusRaw: false)
            }
            // 越界 id 的候选应被排除（无法换算为合法 windowID），不崩且不影响其它候选
            let picked = SpaceController.selectRefocusCandidates(
                windows: [win(4_294_967_296), win(-1), win(77)], spaceIndex: 1, excludingWindowID: nil)
            check("round45 refocusCandidates: 越界/负 id 不崩且被跳过（保留 77）",
                  picked.map { $0.id } == [77])
            // excluded 比较路径同样不崩（旧 w.id.map({ UInt32($0) }) != excluded 崩）
            let pickedExcl = SpaceController.selectRefocusCandidates(
                windows: [win(4_294_967_296), win(77)], spaceIndex: 1, excludingWindowID: 77)
            check("round45 refocusCandidates: 带排除 id 时越界项不崩且排除生效",
                  pickedExcl.isEmpty)
        }

        // MARK: C. ScreenOverlayManager.queryDisplayIndexAsync 越界 display id 不崩
        do {
            let om = ScreenOverlayManager.shared
            let env = SpaceQueryEnvironment(
                yabaiPath: { "/stub" },
                runAsync: { _ in
                    YabaiClient.YabaiResult(exitCode: 0, stdout: #"[{"id":-5,"index":2},{"id":5000000000,"index":3},{"id":42,"index":5}]"#, stderr: "")
                })
            final class Box: @unchecked Sendable { var value: Int?? }
            let box = Box()
            let sem = DispatchSemaphore(value: 0)
            Task { @MainActor in
                let r = await om.queryDisplayIndexAsync(displayID: 42, environment: env)
                box.value = r
                sem.signal()
            }
            while sem.wait(timeout: .now() + 0.05) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
            check("round45 overlay displayIndex: 越界/负 id 不崩且合法 42→5",
                  (box.value ?? nil) == 5)
        }

        // MARK: D. SQLite 越界 window_id 行按损坏行拒绝（不 SIGILL）
        do {
            let dir = NSTemporaryDirectory() + "ut45-bad-id-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            let path = dir + "/bad.db"
            let store = WindowStateStore(dbPath: path)
            if store.db != nil {
                // 合法行先写
                let now = Date()
                store.saveWindowState(WindowState(
                    windowID: 501, pid: 1, tty: nil, axWindowNumber: nil, appName: "Terminal",
                    bundleIdentifier: nil, title: nil, termSessionID: nil, itermSessionID: nil,
                    sessionID: "s-501", bindingType: .local, isCompleted: false,
                    createdAt: now, updatedAt: now))
                // 直接向 windows 表注入越界 window_id 行（模拟外部/旧版本脏数据）
                if let db = store.db {
                    let sql = "INSERT OR REPLACE INTO windows (window_id, pid, tty, is_completed, created_at, updated_at) VALUES (-1, 1, '', 0, 0, 0), (4294967296, 1, '', 0, 0, 0);"
                    sqlite3_exec(db, sql, nil, nil, nil)
                }
                let all = store.loadAllWindowStates()
                check("round45 sqlite: 越界/负 window_id 行跳过、合法行 501 保留",
                      all.map(\.windowID) == [501])
                check("round45 sqlite: 越界行不会导致 find/load 崩溃且返回 nil",
                      store.findWindowState(windowID: 1) == nil)
            } else {
                check("round45 sqlite: 临时库不可开（环境跳过）", true)
            }
            try? FileManager.default.removeItem(atPath: dir)
        }

        // MARK: E. decodeWindowID 小数拒绝（NSNumber 整性检查）
        do {
            check("round45 decodeWindowID: 5.5 拒绝、5.0 接受、超界/负数/Bool 拒绝",
                  AgentApiRequestDecoder.decodeWindowID(["windowId": 5.5]) == nil
                  && AgentApiRequestDecoder.decodeWindowID(["windowId": 5.0]) == 5
                  && AgentApiRequestDecoder.decodeWindowID(["windowId": 5_000_000_000.0]) == nil
                  && AgentApiRequestDecoder.decodeWindowID(["windowId": -5]) == nil
                  && AgentApiRequestDecoder.decodeWindowID(["windowId": true]) == nil)
        }

        // MARK: F. Agent API 参数守卫：grid/create 非法行列为 400 零建窗；snapshot 显式非法名/id 400
        do {
            let server = ClaudeHookServer.shared
            final class ResultBox: @unchecked Sendable { var value: (Int, [String: Any])? }
            func call(_ method: String, _ path: String, body: String) -> (Int, [String: Any])? {
                let box = ResultBox()
                let sem = DispatchSemaphore(value: 0)
                Task { @MainActor in
                    let r = await server.handleAgentAPIRequest(
                        method: method, path: path, body: Data(body.utf8),
                        query: ["token": ClaudeHookPreferences.authToken ?? ""],
                        headers: [:], peerAddress: nil)
                    let json = (try? JSONSerialization.jsonObject(with: r.body)) as? [String: Any] ?? [:]
                    box.value = (r.statusCode, json)
                    sem.signal()
                }
                let deadline = Date().addingTimeInterval(10)
                while Date() < deadline {
                    if sem.wait(timeout: .now() + 0.05) == .success { break }
                    RunLoop.main.run(until: Date().addingTimeInterval(0.02))
                }
                return box.value
            }
            let savedEnabled = AgentAccessPreferences.isEnabled
            let savedOps = AgentAccessPreferences.allowWindowOps
            let savedCreate = AgentAccessPreferences.allowCreateWindows
            defer {
                AgentAccessPreferences.isEnabled = savedEnabled
                AgentAccessPreferences.allowWindowOps = savedOps
                AgentAccessPreferences.allowCreateWindows = savedCreate
            }
            AgentAccessPreferences.isEnabled = true
            AgentAccessPreferences.allowWindowOps = true
            AgentAccessPreferences.allowCreateWindows = true
            AgentWriteRateLimiter.resetForTesting()
            let gridBadRows = call("POST", "/api/v1/grid/create", body: #"{"rows":0}"#)
            check("round45 api: grid/create rows:0 → 400 bad_request（不再静默默认建窗）",
                  gridBadRows?.0 == 400 && (gridBadRows?.1["code"] as? String) == "bad_request")
            let gridBadCols = call("POST", "/api/v1/grid/create", body: #"{"cols":9}"#)
            check("round45 api: grid/create cols:9 → 400 bad_request",
                  gridBadCols?.0 == 400 && (gridBadCols?.1["code"] as? String) == "bad_request")
            let captureBadName = call("POST", "/api/v1/snapshots/capture", body: #"{"name":""}"#)
            check("round45 api: snapshots/capture 显式空 name → 400 bad_request",
                  captureBadName?.0 == 400 && (captureBadName?.1["code"] as? String) == "bad_request")
            let captureBadType = call("POST", "/api/v1/snapshots/capture", body: #"{"name":42}"#)
            check("round45 api: snapshots/capture name 非字符串 → 400",
                  captureBadType?.0 == 400 && (captureBadType?.1["code"] as? String) == "bad_request")
            let restoreBadId = call("POST", "/api/v1/snapshots/restore", body: #"{"id":"  "}"#)
            check("round45 api: snapshots/restore 显式空白 id → 400（不落缺省最新一份）",
                  restoreBadId?.0 == 400 && (restoreBadId?.1["code"] as? String) == "bad_request")
        }

        // MARK: G. focusedWindowID 越界 id → nil（不崩）
        do {
            let sc = SpaceController.shared
            let savedOverride = sc.processRunnerOverride
            let savedEnv = ProcessInfo.processInfo.environment["VIBEFOCUS_YABAI_PATH"]
            defer {
                sc.processRunnerOverride = savedOverride
                if let savedEnv { setenv("VIBEFOCUS_YABAI_PATH", savedEnv, 1) } else { unsetenv("VIBEFOCUS_YABAI_PATH") }
            }
            setenv("VIBEFOCUS_YABAI_PATH", "/stub", 1)
            sc.processRunnerOverride = { _, _ in
                YabaiClient.YabaiResult(exitCode: 0, stdout: #"[{"id":5000000000,"pid":1,"space":1,"display":1}]"#, stderr: "")
            }
            check("round45 focusedWindowID: 超 UInt32 id → nil（不 SIGILL）",
                  sc.focusedWindowID(operationID: "ut45") == nil)

            // MARK: H. ShellRunner terminationHandler 时序竞态回归（handler 须先于 run 安装）
            // 快命令（/bin/echo）反复 40 次：旧实现赛后安装 handler 偶发 sem.wait 超时 → nil。
            var shellFails = 0
            for _ in 0..<40 {
                if ShellRunner.run(executable: "/bin/echo", arguments: ["ok"], timeout: 1.0) == nil {
                    shellFails += 1
                }
            }
            check("round45 ShellRunner: 快命令 40 次无 handler 竞态误超时", shellFails == 0)
        }
    }
}
