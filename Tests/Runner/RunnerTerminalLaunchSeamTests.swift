import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerTerminalLaunchSeamTests.swift
// B353：TerminalGridController.ensureTerminalRunning 自动拉起等待链
// （TerminalLaunchEnvironment 注入）——已就绪放行、多实例不拉起、LS 解析
// 失败放行、首轮就绪、等待耗尽五臂。零真实拉起、零真实等待。

final class TerminalLaunchSeamState: @unchecked Sendable {
    var instances: [(pid: pid_t, executablePath: String?)] = []
    var instancesCalls = 0
    var appURL: URL?
    var appURLCalls = 0
    var openCalls = 0
    var sleeps: [UInt64] = []
    /// 每次睡眠后把实例表切到该值；nil 表示不切换（保持原值）。
    var instancesAfterSleep: [(pid: pid_t, executablePath: String?)]?

    func nextInstances() -> [(pid: pid_t, executablePath: String?)] {
        instancesCalls += 1
        return instances
    }
}

extension RunnerHarness {
    func runTerminalLaunchSeamTests() {
        let state = TerminalLaunchSeamState()
        let bundleID = "com.googlecode.iterm2"
        let canonical = "/Applications/iTerm.app/Contents/MacOS/iTerm2"
        let running: [(pid: pid_t, executablePath: String?)] = [(pid: 4242, executablePath: canonical)]
        let ambiguous: [(pid: pid_t, executablePath: String?)] = [
            (pid: 4242, executablePath: canonical),
            (pid: 4343, executablePath: "/tmp/iTerm2"),
        ]

        func reset() {
            state.instances = []
            state.instancesCalls = 0
            state.appURL = nil
            state.appURLCalls = 0
            state.openCalls = 0
            state.sleeps = []
            state.instancesAfterSleep = nil
        }
        func run() -> Bool? {
            let box = SendableBox<Bool>()
            let sem = DispatchSemaphore(value: 0)
            Task { @MainActor in
                let env = TerminalLaunchEnvironment(
                    instances: { _ in state.nextInstances() },
                    appURL: { _ in
                        state.appURLCalls += 1
                        return state.appURL
                    },
                    openApplication: { _ in state.openCalls += 1 },
                    sleepNanos: { nanos in
                        state.sleeps.append(nanos)
                        if let after = state.instancesAfterSleep { state.instances = after }
                    }
                )
                box.value = await TerminalGridController.shared.ensureTerminalRunning(
                    appBundleID: bundleID, op: "ut-launch", environment: env)
                sem.signal()
            }
            let deadline = Date().addingTimeInterval(15)
            while Date() < deadline {
                if sem.wait(timeout: .now() + 0.05) == .success { break }
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
            return box.value
        }

        // A. 已就绪（单实例且路径可信）→ 放行，零拉起零睡眠
        reset()
        state.instances = running
        check("terminalLaunch A: 已就绪放行且零拉起零睡眠",
              run() == true && state.instancesCalls == 1
              && state.appURLCalls == 0 && state.openCalls == 0 && state.sleeps.isEmpty)

        // B. 多实例（ambiguous）→ 不拉起，放行给后续诚实拒绝链
        reset()
        state.instances = ambiguous
        check("terminalLaunch B: 多实例不自动拉起",
              run() == true && state.appURLCalls == 0
              && state.openCalls == 0 && state.sleeps.isEmpty)

        // C. 未运行 + LS 解析不到应用 → 放行（维持原拒绝链，不误报）
        reset()
        state.instances = []
        state.appURL = nil
        check("terminalLaunch C: LS 解析失败放行且零拉起",
              run() == true && state.appURLCalls == 1
              && state.openCalls == 0 && state.sleeps.isEmpty)

        // D. 未运行 → 拉起后首轮等待即就绪 → true
        reset()
        state.instances = []
        state.appURL = URL(fileURLWithPath: "/Applications/iTerm.app")
        state.instancesAfterSleep = running
        check("terminalLaunch D: 拉起后首轮就绪",
              run() == true && state.openCalls == 1
              && state.sleeps == [TerminalAutomationScript.terminalLaunchRetryDelaysNanos[0]]
              && state.instancesCalls == 2)

        // E. 拉起后始终未就绪 → 六轮退避耗尽 → false
        reset()
        state.instances = []
        state.appURL = URL(fileURLWithPath: "/Applications/iTerm.app")
        check("terminalLaunch E: 等待耗尽返回 false",
              run() == false && state.openCalls == 1
              && state.sleeps == TerminalAutomationScript.terminalLaunchRetryDelaysNanos
              && state.instancesCalls == TerminalAutomationScript.terminalLaunchRetryDelaysNanos.count + 1)

        // F. 生产环境工厂（environment nil）实跑（B373）：不存在的 bundle →
        // 进程表实例空表 + LS 解析不到应用 → 放行且不拉起（只读扫描，零 fork 拉起）。
        let prodBox = SendableBox<Bool>()
        let prodSem = DispatchSemaphore(value: 0)
        Task { @MainActor in
            prodBox.value = await TerminalGridController.shared.ensureTerminalRunning(
                appBundleID: "com.vibefocus.b373.no-such-terminal",
                op: "ut-launch-prod", environment: nil)
            prodSem.signal()
        }
        let prodDeadline = Date().addingTimeInterval(15)
        while Date() < prodDeadline {
            if prodSem.wait(timeout: .now() + 0.05) == .success { break }
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        check("terminalLaunch F: 生产环境不存在 bundle 放行且不拉起",
              prodBox.value == true)
    }
}
