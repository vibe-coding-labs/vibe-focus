import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerRegistryBindingFallbackTests.swift
// 靶：SessionWindowRegistry.binding(for:) 第三层 DB 兜底（B368）——内存表无候选、
// 别名无映射，store.findWindowStateBySession 命中后按注入的 pid 判定分流：
// 有效 → 回填内存并返回；损坏 → 删库并返回 nil。
// 注入 pid 隔离临时 DB 与恒真/恒假谓词，零生产库读写。

extension RunnerHarness {
    func runRegistryBindingFallbackTests() {
        let pid = ProcessInfo.processInfo.processIdentifier
        let dbPath = NSTemporaryDirectory() + "vf-registry-fallback-\(pid).db"
        let sidecars = ["", "-wal", "-shm"].map { dbPath + $0 }
        for path in sidecars { try? FileManager.default.removeItem(atPath: path) }
        defer { for path in sidecars { try? FileManager.default.removeItem(atPath: path) } }

        let store = WindowStateStore(dbPath: dbPath)
        let registry = SessionWindowRegistry(store: store, isTerminalPID: { _ in true })

        // init 之后再落库：绕开构造期 loadAll，强制走查找级联第三层
        let state = WindowState(
            windowID: 9_368_001, pid: 4242, tty: nil,
            axWindowNumber: nil, appName: "TestTerminal", bundleIdentifier: nil, title: nil,
            termSessionID: nil, itermSessionID: nil, kittyWindowID: nil, weztermPane: nil,
            envWindowID: nil, sessionID: "ut-db-fallback", cwd: nil, model: nil,
            bindingType: .local, isCompleted: false, createdAt: Date(), updatedAt: Date())
        store.saveWindowState(state)

        let found = registry.binding(for: "ut-db-fallback", isTerminalPID: { _ in true })
        check("registryBinding A1: DB 兜底命中有效绑定并返回",
              found?.windowID == state.windowID && found?.sessionID == "ut-db-fallback")
        check("registryBinding A2: DB 兜底命中后回填内存缓存",
              registry.windowStates[state.windowID]?.sessionID == "ut-db-fallback")

        // 恒假谓词：同一 DB 行被判损坏 → 清理并返回 nil（顺带锁定 seam 生效）
        registry.windowStates.removeValue(forKey: state.windowID)
        let corrupt = registry.binding(for: "ut-db-fallback", isTerminalPID: { _ in false })
        check("registryBinding A3: 注入非终端谓词 → 损坏绑定清理返回 nil",
              corrupt == nil
              && store.findWindowStateBySession(sessionID: "ut-db-fallback") == nil)
    }
}
