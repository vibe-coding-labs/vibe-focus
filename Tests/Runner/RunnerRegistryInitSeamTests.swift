import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerRegistryInitSeamTests.swift
// B351：三处「生产入口挡住测试」的小缝直测：
// ①SessionWindowRegistry.init 加载期终端判定（B351 注入缝）：非终端 pid 清理 /
//   注入判定为终端时保留；②findState 内存 O(1) 命中；③buildSnapshotsBody 行字段
//   与 ISO8601 时间格式（列表来源参数化，零共享控制器写）。
// 纪律：临时 SQLite 库、零生产库写、零 AX/yabai 触碰。

extension RunnerHarness {
    func runRegistryInitSeamTests() {
        let dir = NSTemporaryDirectory() + "b351-registry-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let store = WindowStateStore(dbPath: dir + "/reg.db")
        let now = Date(timeIntervalSince1970: 1_800_000_000)

        func mkState(_ wid: UInt32, session: String?) -> WindowState {
            WindowState(
                windowID: wid, pid: 4242, tty: nil, axWindowNumber: nil, appName: "Terminal",
                bundleIdentifier: "com.apple.Terminal", title: "t", termSessionID: nil,
                itermSessionID: nil, sessionID: session, bindingType: .local,
                isCompleted: false, createdAt: now, updatedAt: now)
        }

        // ===== ① init 加载期判定：非终端 pid（默认判定）→ 清理 =====
        store.saveWindowState(mkState(701, session: "s-701"))
        let pruned = SessionWindowRegistry(store: store)
        check("registryInit: 非终端 pid 在 init 被清理（内存与库均无）",
              pruned.windowStates[701] == nil
                  && store.findWindowState(windowID: 701) == nil)

        // ===== ① init 加载期判定：注入判定为终端 → 保留并进内存缓存 =====
        store.saveWindowState(mkState(701, session: "s-701"))
        let kept = SessionWindowRegistry(store: store, isTerminalPID: { _ in true })
        check("registryInit: 注入终端判定 → 保留加载（内存带会话、库仍在）",
              kept.windowStates[701]?.sessionID == "s-701"
                  && store.findWindowState(windowID: 701) != nil)

        // ===== ② findState 内存 O(1) 命中（不回库） =====
        check("registryInit: findState 内存命中返回同一条",
              kept.findState(windowID: 701)?.windowID == 701)

        // ===== ③ buildSnapshotsBody 行字段与时间格式 =====
        let snap = SessionRestoreSnapshot(
            id: "snap-b351", name: "B351",
            windows: [], launchCommand: nil,
            capturedAt: Date(timeIntervalSince1970: 1_800_000_000))
        let body = ClaudeHookServer.buildSnapshotsBody(snapshots: [snap])
        let envelope = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        let payload = envelope?["data"] as? [String: Any]
        let rows = payload?["snapshots"] as? [[String: Any]]
        let row = rows?.first
        let parsedDate = (row?["capturedAt"] as? String)
            .flatMap { ISO8601DateFormatter().date(from: $0) }
        check("registryInit: 快照信封 count/行字段/ISO8601 时间",
              payload?["count"] as? Int == 1
                  && row?["id"] as? String == "snap-b351"
                  && row?["name"] as? String == "B351"
                  && row?["windowCount"] as? Int == 0
                  && parsedDate == Date(timeIntervalSince1970: 1_800_000_000))
    }
}
