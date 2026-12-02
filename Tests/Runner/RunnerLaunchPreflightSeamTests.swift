import AppKit
import Darwin
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerLaunchPreflightSeamTests.swift
// B359：AppDelegate.performLaunchPreflight(environment:) 启动前置编排全分支直测——
// 初始化顺序、同版本复用、异版本接管（优雅终止/超时补 SIGTERM）、AX 竞态自愈
// （派生成功退出/派生失败继续/防循环放弃/非 bundle 放弃）、排他锁重试成功与
// 二次失败终止、安装位置拒绝。注入闭包 → 零信号处理器安装、零真实进程终止、
// 零 0.3/0.5s 睡眠、零弹窗。

final class LaunchPreflightRecorder: @unchecked Sendable {
    var events: [String] = []
    var crashes: [String] = []
    var exits: [String] = []
    var sleeps: [TimeInterval] = []
    var killed: [(pid: pid_t, signal: Int32)] = []
    var activatedPIDs: [pid_t] = []
    var terminatedAppPIDs: [pid_t] = []
    var watchers: [(pid: pid_t, path: String)] = []
    var openSettingsCalls = 0
    var selfTerminateCalls = 0
    var lockScript: [Bool] = []
    var lockCalls = 0
    var installAllowed = true
    var installCalls = 0
    var existing: AppDelegate.ExistingInstanceInfo?
    var currentVersion = "2.0.0"
    var lastReason: String?
    var bundlePath = "/Applications/VibeFocus.app"
    var trusted = true
    var watcherOK = true
    var processID: pid_t = 4242
    var appTerminated = true
}

extension RunnerHarness {
    func runLaunchPreflightSeamTests() {
        func makeEnv(_ r: LaunchPreflightRecorder) -> LaunchPreflightEnvironment {
            LaunchPreflightEnvironment(
                capturePreviousCrashFatalDate: { r.events.append("capture") },
                installCrashSignalHandlers: { r.events.append("signals") },
                installAtExitHandler: { r.events.append("atexit") },
                installGracefulSigtermHandler: { r.events.append("sigterm") },
                recordLaunch: { r.events.append("recordLaunch") },
                logSessionStart: { r.events.append("logSession") },
                logBundle: { r.events.append("logBundle") },
                logDiagnostics: { r.events.append("logDiagnostics") },
                bootstrapCrashContext: { r.events.append("bootstrap") },
                logNativeSpaceAvailability: { r.events.append("nativeSpace") },
                startPerfHeartbeat: { r.events.append("perfHeartbeat") },
                findExistingInstance: { r.existing },
                currentAppVersion: { r.currentVersion },
                recordCrash: { r.crashes.append($0) },
                requestExistingInstanceOpenSettings: { r.openSettingsCalls += 1 },
                activate: { r.activatedPIDs.append($0.processIdentifier) },
                terminateSelf: { r.selfTerminateCalls += 1 },
                terminateApp: { r.terminatedAppPIDs.append($0.processIdentifier) },
                isTerminated: { _ in r.appTerminated },
                sleep: { r.sleeps.append($0) },
                killProcess: { r.killed.append((pid: $0, signal: $1)) },
                lastExitReason: { r.lastReason },
                bundlePath: { r.bundlePath },
                axTrusted: { r.trusted },
                spawnRelaunchWatcher: {
                    r.watchers.append((pid: $0, path: $1))
                    return r.watcherOK
                },
                processIdentifier: { r.processID },
                acquireExclusiveLock: {
                    let i = r.lockCalls
                    r.lockCalls += 1
                    return i < r.lockScript.count ? r.lockScript[i] : true
                },
                recordExit: { r.exits.append($0) },
                enforceExpectedInstallLocation: {
                    r.installCalls += 1
                    return r.installAllowed
                }
            )
        }

        let ad = AppDelegate()
        let candidate = NSRunningApplication.current
        func instance(version: String?) -> AppDelegate.ExistingInstanceInfo {
            AppDelegate.ExistingInstanceInfo(
                app: candidate, version: version, path: "/Applications/VibeFocus.app")
        }

        // A. 无既有实例：初始化顺序固定，锁/安装位置通过 → 继续启动
        let a = LaunchPreflightRecorder()
        let aOK = ad.performLaunchPreflight(environment: makeEnv(a))
        check("launchPreflight A1: 无既有实例 → 继续启动且零终止零睡眠",
              aOK && a.selfTerminateCalls == 0 && a.sleeps.isEmpty && a.killed.isEmpty)
        check("launchPreflight A2: 初始化顺序固定",
              a.events == ["capture", "signals", "atexit", "sigterm", "recordLaunch",
                           "logSession", "logBundle", "logDiagnostics", "bootstrap",
                           "nativeSpace", "perfHeartbeat"])
        check("launchPreflight A3: 锁一次成功、安装位置校验恰好一次",
              a.lockCalls == 1 && a.installCalls == 1 && a.crashes.isEmpty && a.exits.isEmpty)

        // B. 同版本既有实例 → 激活复用并退出
        let b = LaunchPreflightRecorder()
        b.existing = instance(version: "2.0.0")
        let bOK = ad.performLaunchPreflight(environment: makeEnv(b))
        check("launchPreflight B1: 同版本复用 → 激活 + 写 exit + 自我终止 + 停止启动",
              !bOK && b.openSettingsCalls == 1
              && b.activatedPIDs == [candidate.processIdentifier]
              && b.exits == ["reuse-existing-activate"] && b.selfTerminateCalls == 1)
        check("launchPreflight B2: 复用路径不接管旧进程、不碰锁/安装位置",
              b.terminatedAppPIDs.isEmpty && b.killed.isEmpty
              && b.lockCalls == 0 && b.installCalls == 0 && b.sleeps.isEmpty)

        // C. 既有实例版本未知（nil）→ 按同版本复用
        let c = LaunchPreflightRecorder()
        c.existing = instance(version: nil)
        let cOK = ad.performLaunchPreflight(environment: makeEnv(c))
        check("launchPreflight C1: 版本未知按同版本复用",
              !cOK && c.openSettingsCalls == 1 && c.selfTerminateCalls == 1
              && c.terminatedAppPIDs.isEmpty)

        // D. 异版本接管：旧进程优雅退出 → 仅 0.3s 等待，不补 SIGTERM
        let d = LaunchPreflightRecorder()
        d.existing = instance(version: "1.0.0")
        d.appTerminated = true
        let dOK = ad.performLaunchPreflight(environment: makeEnv(d))
        check("launchPreflight D1: 异版本 → 终止旧进程并继续启动",
              dOK && d.terminatedAppPIDs == [candidate.processIdentifier]
              && d.killed.isEmpty && d.sleeps == [0.3] && d.lockCalls == 1)
        check("launchPreflight D2: 接管路径写 terminate_old_instance 审计",
              d.crashes.contains { $0.hasPrefix("terminate_old_instance pid=") })

        // E. 异版本接管：旧进程未退出 → 补 SIGTERM + 再等 0.2s
        let e = LaunchPreflightRecorder()
        e.existing = instance(version: "1.0.0")
        e.appTerminated = false
        let eOK = ad.performLaunchPreflight(environment: makeEnv(e))
        check("launchPreflight E1: 优雅终止超时 → SIGTERM 补刀 + 0.3/0.2 两段等待",
              eOK && e.killed.count == 1
              && e.killed[0].pid == candidate.processIdentifier
              && e.killed[0].signal == SIGTERM
              && e.sleeps == [0.3, 0.2])

        // F. AX 未授权 + bundle 安装 + 派生看护成功 → 写自愈 reason 后退出
        let f = LaunchPreflightRecorder()
        f.trusted = false
        f.lastReason = nil
        f.watcherOK = true
        let fOK = ad.performLaunchPreflight(environment: makeEnv(f))
        check("launchPreflight F1: 自愈派生成功 → 写 ax-selfheal-relaunch 并自我终止",
              !fOK && f.selfTerminateCalls == 1
              && f.exits == [AXSelfHeal.exitReason]
              && f.watchers.count == 1
              && f.watchers[0].pid == f.processID
              && f.watchers[0].path == f.bundlePath)
        check("launchPreflight F2: 自愈路径不进入锁/安装位置", f.lockCalls == 0 && f.installCalls == 0)

        // G. AX 未授权 + 看护派生失败 → 不退出，落回人工提示后继续启动
        let g = LaunchPreflightRecorder()
        g.trusted = false
        g.watcherOK = false
        let gOK = ad.performLaunchPreflight(environment: makeEnv(g))
        check("launchPreflight G1: 派生失败继续启动且不写自愈 exit",
              gOK && g.selfTerminateCalls == 0 && g.exits.isEmpty
              && g.crashes.contains("ax_selfheal watcher_spawn_failed")
              && g.lockCalls == 1)

        // H. 上轮已自愈仍未授权 → 防循环放弃自愈
        let h = LaunchPreflightRecorder()
        h.trusted = false
        h.lastReason = AXSelfHeal.exitReason
        let hOK = ad.performLaunchPreflight(environment: makeEnv(h))
        check("launchPreflight H1: 上轮已自愈 → 放弃自愈继续启动",
              hOK && h.watchers.isEmpty
              && h.crashes.contains("ax_selfheal give_up previous_was_selfheal"))

        // I. 非 bundle 安装（裸二进制）→ 放弃自愈
        let i2 = LaunchPreflightRecorder()
        i2.trusted = false
        i2.bundlePath = "/tmp/build/VibeFocus"
        let i2OK = ad.performLaunchPreflight(environment: makeEnv(i2))
        check("launchPreflight I1: 非 bundle → 放弃自愈继续启动",
              i2OK && i2.watchers.isEmpty
              && i2.crashes.contains("ax_selfheal give_up no_bundle"))

        // J. 锁首败后重试成功 → 0.5s 等待后继续
        let j = LaunchPreflightRecorder()
        j.lockScript = [false, true]
        let jOK = ad.performLaunchPreflight(environment: makeEnv(j))
        check("launchPreflight J1: 锁首败重试成功 → 继续启动",
              jOK && j.lockCalls == 2 && j.sleeps == [0.5]
              && j.crashes.contains("lock_retry") && j.selfTerminateCalls == 0)

        // K. 锁二次失败 → 写 exit 并自我终止
        let k = LaunchPreflightRecorder()
        k.lockScript = [false, false]
        let kOK = ad.performLaunchPreflight(environment: makeEnv(k))
        check("launchPreflight K1: 锁二次失败 → 写 lock-failed-terminate 并终止",
              !kOK && k.lockCalls == 2 && k.selfTerminateCalls == 1
              && k.exits == ["lock-failed-terminate"] && k.installCalls == 0)

        // L. 安装位置校验拒绝 → 停止启动但不在此处终止
        let l = LaunchPreflightRecorder()
        l.installAllowed = false
        let lOK = ad.performLaunchPreflight(environment: makeEnv(l))
        check("launchPreflight L1: 安装位置拒绝 → 返回 false 且不自我终止",
              !lOK && l.installCalls == 1 && l.selfTerminateCalls == 0 && l.exits.isEmpty)
    }
}
