import AppKit
import Darwin
import Foundation

// Sources/App/AppDelegate+LaunchPreflight.swift — B359 启动前置编排测试缝
//
// applicationDidFinishLaunching 的前半段（崩溃处理器安装 → 启动审计 → 单实例
// 复用/接管 → AX 竞态自愈 → 排他锁 → 安装位置校验）是一条全早退分支链，
// 历史上多次因分支顺序/早退条件出错（重装后双实例、自愈循环、锁重试失败）。
// 这里把该段原样搬入独立函数，外部副作用全部闭包化：
//   - 默认 environment == nil → 生产真实实现（逐行等价，调用顺序与日志不变）；
//   - Runner 注入假闭包 → 零信号处理器安装、零真实进程终止、零 0.3/0.5s 睡眠、
//     零弹窗，即可穷尽六组分支：同版本复用 / 异版本接管 / 自愈派生成功/失败 /
//     放弃自愈（上轮已自愈、非 bundle）/ 锁重试成功/失败 / 安装位置拒绝。
// 返回 true 表示继续启动，false 表示本次启动已终止或应停止。

/// 启动前置编排的全部外部副作用集合。
struct LaunchPreflightEnvironment {
    var capturePreviousCrashFatalDate: () -> Void
    var installCrashSignalHandlers: () -> Void
    var installAtExitHandler: () -> Void
    var installGracefulSigtermHandler: () -> Void
    var recordLaunch: () -> Void
    var logSessionStart: () -> Void
    var logBundle: () -> Void
    var logDiagnostics: () -> Void
    var bootstrapCrashContext: () -> Void
    var logNativeSpaceAvailability: () -> Void
    var startPerfHeartbeat: () -> Void
    var findExistingInstance: () -> AppDelegate.ExistingInstanceInfo?
    var currentAppVersion: () -> String
    var recordCrash: (String) -> Void
    var requestExistingInstanceOpenSettings: () -> Void
    var activate: (NSRunningApplication) -> Void
    var terminateSelf: () -> Void
    var terminateApp: (NSRunningApplication) -> Void
    var isTerminated: (NSRunningApplication) -> Bool
    var sleep: (TimeInterval) -> Void
    var killProcess: (pid_t, Int32) -> Void
    var lastExitReason: () -> String?
    var bundlePath: () -> String
    var axTrusted: () -> Bool
    var spawnRelaunchWatcher: (pid_t, String) -> Bool
    var processIdentifier: () -> pid_t
    var acquireExclusiveLock: () -> Bool
    var recordExit: (String) -> Void
    var enforceExpectedInstallLocation: () -> Bool
}

extension AppDelegate {

    /// 生产默认工厂：逐项填入真实 Bundle / NSWorkspace / NSApp / ExitJournal /
    /// CrashContextRecorder / AXSelfHeal 实现。行为与搬家前完全一致。
    /// 闭包只在该次调用期间存活，强捕获 self 不构成循环。
    func productionLaunchPreflightEnvironment() -> LaunchPreflightEnvironment {
        LaunchPreflightEnvironment(
            capturePreviousCrashFatalDate: {
                CrashContextRecorder.shared.capturePreviousCrashFatalDate()
            },
            installCrashSignalHandlers: { installCrashSignalHandlers() },
            installAtExitHandler: { installAtExitHandler() },
            installGracefulSigtermHandler: { self.installGracefulSigtermHandler() },
            recordLaunch: {
                ExitJournal.recordLaunch(
                    bundleID: Bundle.main.bundleIdentifier,
                    version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
                    exePath: Bundle.main.executableURL?.path ?? "?"
                )
            },
            logSessionStart: {
                log("=== SESSION START ===", fields: [
                    "pid": String(ProcessInfo.processInfo.processIdentifier),
                    "axTrusted": String(AXIsProcessTrusted()),
                    "screens": String(NSScreen.screens.count)
                ])
            },
            logBundle: {
                log("applicationDidFinishLaunching bundle=\(Bundle.main.bundleIdentifier ?? "nil") path=\(Bundle.main.bundleURL.path)")
            },
            logDiagnostics: { logDiagnostics("launch") },
            bootstrapCrashContext: { CrashContextRecorder.shared.bootstrap() },
            logNativeSpaceAvailability: { NativeSpaceBridge.logAvailability() },
            startPerfHeartbeat: { PerfMonitor.shared.startHeartbeatOnMain() },
            findExistingInstance: { self.findExistingInstance() },
            currentAppVersion: { self.currentAppVersion() },
            recordCrash: { CrashContextRecorder.shared.record($0) },
            requestExistingInstanceOpenSettings: { self.requestExistingInstanceOpenSettings() },
            activate: { _ = $0.activate(options: [.activateAllWindows]) },
            terminateSelf: { NSApp.terminate(nil) },
            terminateApp: { _ = $0.terminate() },
            isTerminated: { $0.isTerminated },
            sleep: { Thread.sleep(forTimeInterval: $0) },
            killProcess: { _ = kill($0, $1) },
            lastExitReason: { ExitJournal.lastExitReason() },
            bundlePath: { Bundle.main.bundleURL.path },
            axTrusted: { AXIsProcessTrusted() },
            spawnRelaunchWatcher: { AXSelfHeal.spawnRelaunchWatcher(pid: $0, bundlePath: $1) },
            processIdentifier: { ProcessInfo.processInfo.processIdentifier },
            acquireExclusiveLock: { self.acquireExclusiveLock() },
            recordExit: { ExitJournal.recordExit(reason: $0) },
            enforceExpectedInstallLocation: { self.enforceExpectedInstallLocation() }
        )
    }

    /// 执行启动前置编排。返回 true = 继续后续启动；false = 已终止/应停止。
    func performLaunchPreflight(environment: LaunchPreflightEnvironment? = nil) -> Bool {
        let env = environment ?? productionLaunchPreflightEnvironment()

        // 崩溃循环熔断第一步：必须先于 installCrashSignalHandlers()（其内部归档会把
        // /tmp/vibefocus-crash-fatal.log move 走）捕获上次致命信号的时间。
        env.capturePreviousCrashFatalDate()
        env.installCrashSignalHandlers()
        env.installAtExitHandler()
        env.installGracefulSigtermHandler()
        // 退出审计：本实例的存在证明（越早写，后续任何死法都能对上账；SIGKILL 类
        // 外部击杀表现为「launch 无配对 exit」，--diagnose 报告可直接点名）。
        env.recordLaunch()
        env.logSessionStart()
        env.logBundle()
        env.logDiagnostics()
        env.bootstrapCrashContext()
        env.logNativeSpaceAvailability()
        // B178 常开性能监控：主线程停顿看门狗 + 区间埋点 + 计数器快照。
        env.startPerfHeartbeat()

        // 单实例处理：同版本复用现有进程，不强制重启。
        if let existing = env.findExistingInstance() {
            let currentVersion = env.currentAppVersion()
            let existingVersion = existing.version ?? "unknown"
            log("Found existing instance pid=\(existing.app.processIdentifier) version=\(existingVersion) path=\(existing.path ?? "nil")")
            env.recordCrash("existing_instance_detected pid=\(existing.app.processIdentifier) version=\(existingVersion)")

            if existing.version == nil || existing.version == currentVersion {
                log("Reusing existing same-version instance; activating and opening settings")
                env.recordCrash("reuse_existing_instance pid=\(existing.app.processIdentifier)")
                env.requestExistingInstanceOpenSettings()
                env.activate(existing.app)
                env.recordExit("reuse-existing-activate")
                env.terminateSelf()
                return false
            }

            log("Existing instance version differs (current=\(currentVersion), existing=\(existingVersion)); terminating old instance")
            env.recordCrash("terminate_old_instance pid=\(existing.app.processIdentifier)")
            env.terminateApp(existing.app)
            env.sleep(0.3)
            if !env.isTerminated(existing.app) {
                env.killProcess(existing.app.processIdentifier, SIGTERM)
                env.sleep(0.2)
            }
        }

        // AX 竞态自愈（Sources/Support/AXSelfHeal.swift 头注释有完整实证链）。
        // 放在单实例处理之后：复用/接管路径已提前 return，不会对着健康实例自愈。
        let axSelfHealPrevReason = env.lastExitReason()
        let axSelfHealBundlePath = env.bundlePath()
        let axSelfHealDecision = AXSelfHeal.decide(
            axTrusted: env.axTrusted(),
            previousExitWasSelfHeal: axSelfHealPrevReason == AXSelfHeal.exitReason,
            isBundleInstall: axSelfHealBundlePath.hasSuffix(".app")
        )
        switch axSelfHealDecision {
        case .proceedTrusted:
            break
        case .relaunchSelf:
            log("AX self-heal: 未授权且上轮非自愈退出 → 派生看护进程后优雅退出自拉起", level: .warn, fields: [
                "previousExitReason": axSelfHealPrevReason ?? "nil"
            ])
            env.recordCrash("ax_selfheal relaunch previous=\(axSelfHealPrevReason ?? "nil")")
            let watcherOK = env.spawnRelaunchWatcher(env.processIdentifier(), axSelfHealBundlePath)
            if watcherOK {
                env.recordExit(AXSelfHeal.exitReason)
                env.terminateSelf()
                return false
            }
            // 看护派生失败（罕见）：不退出（退出后无人拉起），落回人工提示路径，
            // 且不写自愈 reason——下轮启动仍可再试自愈。
            log("AX self-heal: 看护进程派生失败，继续启动走人工勾选提示", level: .warn, fields: [:])
            env.recordCrash("ax_selfheal watcher_spawn_failed")
        case .giveUpPreviousHealFailed:
            log("AX self-heal: 上一进程已自愈过仍未授权 → 真未授权，走人工勾选提示", level: .warn, fields: [:])
            env.recordCrash("ax_selfheal give_up previous_was_selfheal")
        case .giveUpNoBundle:
            log("AX self-heal: 未授权且非 bundle 安装（裸二进制 dev 运行），不自愈", level: .warn, fields: [:])
            env.recordCrash("ax_selfheal give_up no_bundle")
        }

        // 获取锁（不同版本替换场景下应能成功）
        if !env.acquireExclusiveLock() {
            log("Failed to acquire lock after terminating old instance, retrying...")
            env.recordCrash("lock_retry")
            env.sleep(0.5)
            if !env.acquireExclusiveLock() {
                log("Still cannot acquire lock, terminating self")
                env.recordCrash("lock_failed_terminate")
                env.recordExit("lock-failed-terminate")
                env.terminateSelf()
                return false
            }
        }

        return env.enforceExpectedInstallLocation()
    }
}
