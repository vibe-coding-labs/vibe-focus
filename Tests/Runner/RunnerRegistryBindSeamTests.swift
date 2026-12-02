import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerRegistryBindSeamTests.swift
// B345：SessionWindowRegistry.bind 终端判定注入缝。CI runner 上测试进程自身不是
// 终端，bind 的守卫恒拒，绑定编排（created/merged/alias + 落库 + 描述更新）此前
// 无法离线触达。注入恒真 isTerminalPID 后，用临时 DB 直测三态结局与持久化。
// 全程零生产库写入（store 注入临时路径）、零 AX 解析（windowNumber 预置非 nil）。

extension RunnerHarness {
    func runRegistryBindSeamTests() {
        let dir = "/tmp/vf-b345-bind-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let store = WindowStateStore(dbPath: dir + "/bind.db")
        let reg = SessionWindowRegistry(store: store)

        func identity(windowID: UInt32, title: String) -> WindowIdentity {
            WindowIdentity(
                windowID: windowID, pid: 4242,
                bundleIdentifier: "com.googlecode.iterm2", appName: "iTerm2",
                windowNumber: Int(windowID), title: title)
        }

        // 1) created：无既有记录 → 新建绑定并落库。
        reg.bind(
            sessionID: "s-a", windowIdentity: identity(windowID: 7001, title: "first"),
            terminalTTY: "/dev/ttys001", cwd: "/tmp/a", model: "m-a",
            bindingType: .local, isTerminalPID: { _ in true })
        check("registryBind: created 写入内存状态",
              reg.windowStates[7001]?.sessionID == "s-a"
              && reg.windowStates[7001]?.cwd == "/tmp/a"
              && reg.windowStates[7001]?.model == "m-a"
              && reg.windowStates[7001]?.isCompleted == false)
        check("registryBind: created 落库",
              store.findWindowState(windowID: 7001)?.sessionID == "s-a")
        check("registryBind: created 更新事件描述",
              reg.lastEventDescription.contains("SessionStart 绑定窗口"))

        // 2) merged：同 session 重绑 → 刷新身份字段并复活。
        reg.bind(
            sessionID: "s-a", windowIdentity: identity(windowID: 7001, title: "second"),
            cwd: "/tmp/a2", isTerminalPID: { _ in true })
        check("registryBind: merged 刷新标题与上下文",
              reg.windowStates[7001]?.title == "second"
              && reg.windowStates[7001]?.cwd == "/tmp/a2"
              && reg.windowStates[7001]?.isCompleted == false)

        // 3) alias：其他活跃 session 占用同窗 → 只记别名，不覆盖原绑定。
        reg.bind(
            sessionID: "s-b", windowIdentity: identity(windowID: 7001, title: "b"),
            isTerminalPID: { _ in true })
        check("registryBind: alias 保留原绑定且登记别名",
              reg.windowStates[7001]?.sessionID == "s-a"
              && reg.sessionAliasWindowID["s-b"] == 7001)
        check("registryBind: alias 更新事件描述",
              reg.lastEventDescription.contains("别名绑定"))

        // 4) 非终端 PID 守卫：零状态变更。
        let beforeCount = reg.windowStates.count
        reg.bind(
            sessionID: "s-c", windowIdentity: identity(windowID: 7002, title: "c"),
            isTerminalPID: { _ in false })
        check("registryBind: 非终端 PID 拒绝绑定",
              reg.windowStates.count == beforeCount
              && reg.windowStates[7002] == nil
              && reg.sessionAliasWindowID["s-c"] == nil)
    }
}
