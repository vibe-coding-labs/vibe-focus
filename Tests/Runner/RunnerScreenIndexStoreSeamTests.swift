import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerScreenIndexStoreSeamTests.swift
// B352：ScreenIndexPreferences 主源解码缝直测：
// ①SQLite 主源三臂（有效 JSON 解码成功 / 非法 JSON 返回 nil / 键缺失返回 nil），
//   注入临时 WindowStateStore(dbPath:) 零生产库读写；
// ②沙箱进程 load() 的两条回落臂（沙箱文件缺失 / 文件存在但非法 JSON）→ .default。
// 纪律：临时 SQLite 库、沙箱文件读写后原样恢复、零生产三源触碰。

extension RunnerHarness {
    func runScreenIndexStoreSeamTests() {
        let dir = NSTemporaryDirectory() + "b352-screenindex-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: dir) }

        // ===== ① SQLite 主源：有效 JSON 解码成功 =====
        let store = WindowStateStore(dbPath: dir + "/prefs.db")
        var saved = ScreenIndexPreferences.default
        saved.position = .bottomLeft
        saved.fontSize = 33
        saved.isEnabled = false
        let json = (try? JSONEncoder().encode(saved))
            .flatMap { String(data: $0, encoding: .utf8) }
        store.savePreference(key: ScreenIndexPreferences.userDefaultsKey, value: json ?? "")
        let decoded = ScreenIndexPreferences.loadFromSQLite(store: store)
        check("screenIndexStore: SQLite 有效 JSON → 解码成功且字段保真",
              decoded?.position == .bottomLeft
                  && decoded?.fontSize == 33
                  && decoded?.isEnabled == false)

        // ===== ① SQLite 主源：非法 JSON → 解码失败返回 nil =====
        store.savePreference(key: ScreenIndexPreferences.userDefaultsKey, value: "not-json-garbage")
        check("screenIndexStore: SQLite 非法 JSON → nil",
              ScreenIndexPreferences.loadFromSQLite(store: store) == nil)

        // ===== ① SQLite 主源：键缺失 → nil =====
        let emptyStore = WindowStateStore(dbPath: dir + "/empty.db")
        check("screenIndexStore: SQLite 键缺失 → nil",
              ScreenIndexPreferences.loadFromSQLite(store: emptyStore) == nil)

        // ===== ② 沙箱进程 load()：文件缺失 / 非法 JSON → .default =====
        let sandboxFile = ScreenIndexPreferences.sandboxPreferencesURL
        let hadSandbox = FileManager.default.fileExists(atPath: sandboxFile.path)
        let sandboxSnapshot = try? Data(contentsOf: sandboxFile)
        defer {
            if hadSandbox, let sandboxSnapshot {
                try? sandboxSnapshot.write(to: sandboxFile)
            } else {
                try? FileManager.default.removeItem(at: sandboxFile)
            }
        }
        func isDefaultShape(_ p: ScreenIndexPreferences) -> Bool {
            p.isEnabled && p.position == .topRight && p.fontSize == 48
                && p.usePerScreenSpaceIndexing
        }
        try? FileManager.default.removeItem(at: sandboxFile)
        check("screenIndexStore: 沙箱文件缺失 → .default",
              isDefaultShape(ScreenIndexPreferences.load()))
        try? Data("not-json-garbage".utf8).write(to: sandboxFile)
        check("screenIndexStore: 沙箱文件非法 JSON → .default",
              isDefaultShape(ScreenIndexPreferences.load()))
    }
}
