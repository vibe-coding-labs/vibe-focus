import AppKit
import Darwin

// Sources/App/AppDelegate+Instance.swift — B158 自 AppDelegate+MenuAndInstance.swift 按域拆出
//（逐字搬移零行为变更）：单实例排他锁/既有实例发现/应用图标/安装位置校验/AX 授权引导。

// MARK: - B348 测试缝：单实例发现 / 安装位置校验 / AX 授权提示

/// 安装位置校验的决策输入与副作用集合。生产工厂逐项填入真实 Bundle/NSWorkspace/
/// NSAlert/terminate；测试注入假闭包逐分支直测判定链，零弹窗、零重定位、零退出。
struct InstallLocationEnvironment {
    var bundleURL: URL
    var expectedPaths: [String]
    var isAllowedDevelopmentPath: (String) -> Bool
    var fileExists: (String) -> Bool
    var open: (URL) -> Void
    var showAlert: (String, [String]) -> Void
    var diagnostics: (String) -> Void
    var terminate: () -> Void
    var scheduleTerminate: (() -> Void) -> Void
}

/// AX 授权提示的输入与调度缝：granted 为真早退；否则按延迟调度打开系统设置。
/// 生产工厂接 HotKeyManager 实况 + 真实主队列调度，测试注入记录假实现。
struct AccessibilityPromptEnvironment {
    var isGranted: Bool
    var schedule: (Double, () -> Void) -> Void
    var openSettings: () -> Void
}

extension AppDelegate {

    func acquireExclusiveLock() -> Bool {
        // P-INST-98: 单实例排他锁获取耗时（POSIX open lockFilePath O_CREAT|O_RDWR 创建/打开锁文件 + flock LOCK_EX|LOCK_NB 非阻塞加锁；启动单实例检测；内核文件锁竞争可阻塞）。
        #if PERF_INSTRUMENT
        let aelStart = Date()
        defer {
            log("[AppDelegate] acquireExclusiveLock finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: aelStart))
            ])
        }
        #endif
        let fd = open(lockFilePath, O_CREAT | O_RDWR, 0o644)
        guard fd != -1 else {
            log("Failed to open lock file")
            return false
        }

        let result = flock(fd, LOCK_EX | LOCK_NB)
        if result == -1 {
            close(fd)
            return false
        }

        log("Acquired exclusive lock, PID \(ProcessInfo.processInfo.processIdentifier)")
        return true
    }

    func findExistingInstance() -> ExistingInstanceInfo? {
        // P-INST-209: 单实例检查耗时（NSWorkspace.shared.runningApplications 枚举所有运行进程 + Bundle.main.bundleIdentifier；启动路径调用，runningApplications 可能在多进程系统累积；slow-op ≥50ms warn）。
        #if PERF_INSTRUMENT
        let feiStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: feiStart)
            if durMs >= 50 { log("[AppDelegate] findExistingInstance slow", level: .warn, fields: ["durationMs": String(durMs)]) }
        }
        #endif
        // B348 测试缝：输入参数化（默认即生产实况），使单实例匹配/自排除/
        // 版本读取链可在 Runner 用真实 NSRunningApplication 直测。
        return findExistingInstance(
            bundleID: Bundle.main.bundleIdentifier,
            runningApps: NSWorkspace.shared.runningApplications,
            currentPID: ProcessInfo.processInfo.processIdentifier
        )
    }

    func findExistingInstance(
        bundleID: String?,
        runningApps: [NSRunningApplication],
        currentPID: pid_t
    ) -> ExistingInstanceInfo? {
        if let bundleID {
            for app in runningApps {
                if app.bundleIdentifier == bundleID && app.processIdentifier != currentPID {
                    return ExistingInstanceInfo(
                        app: app,
                        version: installedVersion(for: app),
                        path: app.bundleURL?.path
                    )
                }
            }
        }

        return nil
    }

    func applyApplicationIcon() {
        // P-INST-102: 应用图标应用耗时（bundledAppIconImage 从 Bundle 加载 NSImage + 设置 NSApp.applicationIconImage；启动路径调用；启动延迟归因）。
        #if PERF_INSTRUMENT
        let aaiStart = Date()
        defer {
            log("[AppDelegate] applyApplicationIcon finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: aaiStart))
            ])
        }
        #endif
        // B348 测试缝：图标来源与落地动作参数化（默认即生产实况），
        // 使「有图标→设置 / 无图标→早退」两臂可离线直测。
        applyApplicationIcon(
            icon: bundledAppIconImage(),
            apply: { NSApp.applicationIconImage = $0 }
        )
    }

    func applyApplicationIcon(icon: NSImage?, apply: (NSImage) -> Void) {
        guard let icon else {
            return
        }
        apply(icon)
    }

    func enforceExpectedInstallLocation() -> Bool {
        // P-INST-95: 安装位置校验耗时（Bundle.main.bundleURL + isAllowedDevelopmentBundlePath + fileExists 检查预期路径 + 可能触发 NSWorkspace.open 重定位；启动路径调用；启动延迟归因）。
        #if PERF_INSTRUMENT
        let eeiStart = Date()
        defer {
            log("[AppDelegate] enforceExpectedInstallLocation finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: eeiStart))
            ])
        }
        #endif
        // B348 测试缝：Bundle 实况/预期路径/文件探测/重定位/弹框/退出全部参数化
        //（生产默认逐项等价），判定链可在 Runner 注入假副作用逐分支直测。
        return enforceExpectedInstallLocation(environment: InstallLocationEnvironment(
            bundleURL: Bundle.main.bundleURL,
            expectedPaths: expectedAppBundlePaths(),
            isAllowedDevelopmentPath: { [self] path in isAllowedDevelopmentBundlePath(path) },
            fileExists: { FileManager.default.fileExists(atPath: $0) },
            open: { NSWorkspace.shared.open($0) },
            showAlert: { [self] actual, expected in
                showWrongLocationAlert(actual: actual, expectedPaths: expected)
            },
            diagnostics: { logDiagnostics($0) },
            terminate: { NSApp.terminate(nil) },
            scheduleTerminate: { action in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: action)
            }
        ))
    }

    func enforceExpectedInstallLocation(environment env: InstallLocationEnvironment) -> Bool {
        let actualURL = env.bundleURL
        let actual = actualURL.path
        if actualURL.pathExtension != "app" {
            return true
        }

        if env.isAllowedDevelopmentPath(actual) {
            return true
        }

        let expectedPaths = env.expectedPaths
        guard !expectedPaths.contains(actual) else {
            return true
        }

        log("Unexpected app location. actual=\(actual) expected=\(expectedPaths)")
        env.diagnostics("unexpected_location")

        for expected in expectedPaths {
            if env.fileExists(expected) {
                env.open(URL(fileURLWithPath: expected))
                break
            }
        }

        env.showAlert(actual, expectedPaths)
        env.scheduleTerminate {
            env.terminate()
        }
        return false
    }

    func promptAccessibilityIfNeeded() {
        // P-INST-262: AX 未授权时延迟打开系统设置入口（accessibilityGranted 缓存检查 + DispatchQueue 0.4s 后调度 openAccessibilitySettings NSWorkspace.open；启动调用，open 可能阻塞；slow-op ≥50ms warn）。
        #if PERF_INSTRUMENT
        let paiStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: paiStart)
            if durMs >= 50 { log("[App] promptAccessibilityIfNeeded slow", level: .warn, fields: ["durationMs": String(durMs)]) }
        }
        #endif
        // B348 测试缝：授权实况/延迟调度/设置入口参数化（默认即生产实况），
        // 两臂（已授权早退 / 未授权调度）可离线直测，不打开真实系统设置。
        promptAccessibilityIfNeeded(environment: AccessibilityPromptEnvironment(
            isGranted: HotKeyManager.shared.accessibilityGranted,
            schedule: { delay, action in
                DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: action)
            },
            openSettings: { HotKeyManager.shared.openAccessibilitySettings() }
        ))
    }

    func promptAccessibilityIfNeeded(environment env: AccessibilityPromptEnvironment) {
        guard env.isGranted == false else {
            return
        }
        log("Accessibility not granted; opening System Settings.")
        env.schedule(0.4) {
            env.openSettings()
        }
    }

    // MARK: - 版本读取与安装位置校验族（B159 自 AppDelegate.swift 拆入）

    func currentAppVersion() -> String {
        // P-INST-190: 当前应用版本读取耗时（Bundle.main.infoDictionary Info.plist 字典查 CFBundleShortVersionString + fallback AppVersion.current P-INST-105；菜单/诊断显示调用，Bundle 读取）。
        #if PERF_INSTRUMENT
        let cavStart = Date()
        #endif
        let version: String = {
            let bundleVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
            if let bundleVersion, !bundleVersion.isEmpty {
                return bundleVersion
            }
            return AppVersion.current
        }()
        #if PERF_INSTRUMENT
        let durMs = elapsedMilliseconds(since: cavStart)
        if durMs >= 5 { log("[AppDelegate] currentAppVersion slow", level: .warn, fields: ["durationMs": String(durMs)]) }
        #endif
        return version
    }

    func installedVersion(for app: NSRunningApplication) -> String? {
        // P-INST-114: 已安装版本读取耗时（app.bundleURL + Bundle(url:) 加载 + infoDictionary 字典查 CFBundleShortVersionString/CFBundleVersion；findExistingInstance 单实例检测调用，启动路径）。
        #if PERF_INSTRUMENT
        let ivStart = Date()
        defer {
            log("[AppDelegate] installedVersion finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: ivStart))
            ])
        }
        #endif
        guard let bundleURL = app.bundleURL,
              let bundle = Bundle(url: bundleURL) else {
            return nil
        }
        let shortVersion = bundle.infoDictionary?["CFBundleShortVersionString"] as? String
        if let shortVersion, !shortVersion.isEmpty {
            return shortVersion
        }
        let buildVersion = bundle.infoDictionary?["CFBundleVersion"] as? String
        if let buildVersion, !buildVersion.isEmpty {
            return buildVersion
        }
        return nil
    }

    func expectedAppBundlePaths() -> [String] {
        let home = NSHomeDirectory()
        return [
            (home as NSString).appendingPathComponent("Applications/VibeFocus.app"),
            "/Applications/VibeFocus.app"
        ]
    }

    func isAllowedDevelopmentBundlePath(_ path: String) -> Bool {
        path.hasSuffix("/dist/VibeFocus.app")
    }

    func showWrongLocationAlert(actual: String, expectedPaths: [String]) {
        let alert = NSAlert()
        alert.messageText = "VibeFocus 安装位置异常"
        let home = NSHomeDirectory()
        let displayExpected = expectedPaths
            .prefix(2)
            .map { path in
                if path.hasPrefix(home) {
                    return path.replacingOccurrences(of: home, with: "~")
                }
                return path
            }
            .joined(separator: "\n")
        alert.informativeText = "当前运行位置：\n\(actual)\n\n建议位置：\n\(displayExpected)\n或\n/Applications/VibeFocus.app"
        alert.addButton(withTitle: "退出")

        NSApp.setActivationPolicy(.regular)
        NSRunningApplication.current.activate(options: [.activateIgnoringOtherApps])
        alert.runModal()
        NSApp.setActivationPolicy(.accessory)
    }

}
