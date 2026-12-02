import AppKit
import CoreGraphics
import Foundation

// MARK: - 终端网格 · AppleScript 建窗与自动化通道（2026-09-07 从 TerminalGridController 拆分，行为不变）

/// 建窗单格编排的宿主依赖缝（2026-11-19 覆盖率补齐）：终端就绪探针、实例守卫、
/// AppleScript 执行、睡眠、CG 定位/回读、纠偏写原语全可注入。默认 nil → 生产真实
/// 实现（osascript fork / 进程表扫描 / yabai 写）；Runner 注入假实现穷尽建窗
/// 成功/守卫拒绝/挂起快失败/重试耗尽/定位失败/漂移纠偏六路（零 fork、零真实等待）。
struct TerminalCellCreateEnvironment {
    var ensureTerminalRunning: (String, String) async -> Bool
    var instanceRefusal: (String, Bool) -> String?
    var runScript: (String) async -> YabaiClient.YabaiResult?
    var sleepNanos: (UInt64) async -> Void
    var cgWindowID: (String, CGRect?, Set<UInt32>) -> UInt32?
    var cgWindowBounds: (UInt32) -> CGRect?
    var placeWindow: (UInt32, CGRect, String) async -> Bool
}

/// B353 测试缝：自动拉起等待链的宿主依赖可注入（进程表快照、LS 应用解析、
/// 应用拉起、退避睡眠）。默认 nil → 生产真实实现；Runner 注入假实现即可离线
/// 穷尽「已就绪放行 / LS 解析失败放行 / 首轮就绪 / 等待耗尽」四臂，零真实拉起、
/// 零真实等待。
struct TerminalLaunchEnvironment {
    var instances: (String) -> [(pid: pid_t, executablePath: String?)]
    var appURL: (String) -> URL?
    var openApplication: (URL) async -> Void
    var sleepNanos: (UInt64) async -> Void
}

extension TerminalGridController {

    func runScript(_ script: String) async -> YabaiClient.YabaiResult? {
        let result = await Task.detached(priority: .userInitiated) {
            // 30s：建窗脚本含等窗轮询 + 多窗环境下 AppleScript 枚举，远超 ShellRunner
            // 默认 2s（为 yabai 短命令设计）；超时会掐死半执行脚本泄漏孤儿窗（真机实证）。
            ShellRunner.run(executable: "/usr/bin/osascript", arguments: ["-e", script], timeout: 30)
        }.value
        // 每次调用都重写：lastScriptError 恒反映最近一次脚本调用的真实结果，
        // 不携带历史操作的陈旧错误（跨操作串味会把排查引向假线索）。
        lastScriptError = TerminalAutomationScript.describeScriptFailure(result)
        return result
    }

    /// 实例环境守卫的运行时采集：进程表扫描（exec 路径 basename 与正式安装版一致
    /// 即视为该终端的实例）。NSWorkspace.runningApplications 枚举不到 E2E 直接
    /// exec 的裸二进制副本——真机实证 2026-09-11：/tmp 临时 iTerm2 双副本并存时
    /// NSWorkspace 只报正式实例，守卫被绕过；进程表才是全量真值。
    /// 返回 nil = 放行；非 nil = 用户可读的拒绝原因（同时写入 lastScriptError
    /// 供失败消息带走）。
    /// - Parameter allowNotRunning: 未运行但已安装 → 放行（建窗 AppleEvent 冷拉起
    ///   未运行的终端，与 autoRestore 同一既有通道；2026-09-12 用户反馈「必须先开
    ///   iTerm2 才能建网格」即此处曾经误拒）；未安装仍拒绝（AE 只会报
    ///   Can't get application，重试无意义）。
    func automationInstanceRefusal(appBundleID: String, allowNotRunning: Bool = false) -> String? {
        let instances = Self.terminalInstances(bundleID: appBundleID)
        let verdict = TerminalAutomationScript.automationInstanceVerdict(instances: instances)
        if case .notRunning = verdict, allowNotRunning {
            if NSWorkspace.shared.urlForApplication(withBundleIdentifier: appBundleID) == nil {
                let appName = TerminalSelectionResolver.knownNames[appBundleID] ?? appBundleID
                return "\(appName)（\(appBundleID)）未安装，无法创建终端窗口"
            }
            return nil
        }
        if verdict != .clean {
            log("[TerminalGrid] automation instance guard", level: .warn, fields: [
                "bundleID": appBundleID,
                "instances": String(instances.count),
                "verdict": String(describing: verdict)
            ])
        }
        let appName = TerminalSelectionResolver.knownNames[appBundleID] ?? appBundleID
        return TerminalAutomationScript.instanceGuardFailureMessage(for: verdict, appName: appName)
    }

    /// 进程表里属于目标终端的全部实例：(pid, exec 路径)。
    /// 无法解析正式安装位置（未安装/LS 记录异常）→ 空表，走 notRunning 拒绝链。
    static func terminalInstances(bundleID: String) -> [(pid: pid_t, executablePath: String?)] {
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
              let bundle = Bundle(url: appURL),
              let execName = bundle.executableURL?.lastPathComponent else {
            return []
        }
        let matched: [(pid: pid_t, executablePath: String?)] = allProcessExecutablePaths().compactMap { entry in
            TerminalAutomationScript.processPathMatchesCanonicalExec(entry.path, canonicalExecName: execName)
                ? (pid: entry.pid, executablePath: entry.path)
                : nil
        }
        // 镜像已删除的 E 态僵尸（测试夹具泄漏）不计数——否则守卫被永久堵死（2026-09-12）。
        return TerminalAutomationScript.filterRoutableInstances(matched) {
            FileManager.default.fileExists(atPath: $0)
        }
    }

    /// 全进程 exec 路径扫描：KERN_PROC_ALL 枚举 pid + 逐 pid KERN_PROCARGS2 读路径。
    /// 不能用 proc_pidpath——真机实证（2026-09-12，macOS 15.7）：它对 E2E 直接
    /// exec 的裸 /tmp 副本静默失败（正规 LS 拉起的实例却可见），守卫会被整个绕过；
    /// KERN_PROCARGS2（/bin/ps 同款通道）七实例全中。
    private static func allProcessExecutablePaths() -> [(pid: pid_t, path: String)] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 else { return [] }
        // 多留余量：采样与读取之间可能有进程生灭
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: size / MemoryLayout<kinfo_proc>.stride + 64)
        var actualSize = procs.count * MemoryLayout<kinfo_proc>.stride
        guard sysctl(&mib, 3, &procs, &actualSize, nil, 0) == 0 else { return [] }
        let count = actualSize / MemoryLayout<kinfo_proc>.stride
        var result: [(pid: pid_t, path: String)] = []
        result.reserveCapacity(count)
        for i in 0..<count {
            let pid = procs[i].kp_proc.p_pid
            if let path = executablePath(pid: pid) {
                result.append((pid: pid, path: path))
            }
        }
        return result
    }

    /// 单进程可执行路径（KERN_PROCARGS2 布局：int32 argc + NUL 填充 + 路径 C 串）
    private static func executablePath(pid: pid_t) -> String? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else { return nil }
        let argvStart = MemoryLayout<Int32>.size
        guard size > argvStart else { return nil }
        var end = argvStart
        while end < size && buffer[end] != 0 { end += 1 }
        guard end > argvStart else { return nil }
        return String(decoding: buffer[argvStart..<end], as: UTF8.self)
    }

    /// 目标终端未运行时自动拉起并等实例就绪（2026-09-12 用户裁定：创建网格
    /// 不该要求终端先在跑——工具的职责就是把环境备好）。仅 notRunning 拉起；
    /// 多实例/临时副本交给后续守卫的诚实拒绝链（寻址安全问题不碰）。
    /// - Parameter environment: B353 注入缝；nil → 生产真实进程表/LS/拉起/睡眠。
    func ensureTerminalRunning(
        appBundleID: String,
        op: String,
        environment: TerminalLaunchEnvironment? = nil
    ) async -> Bool {
        let env = environment ?? TerminalLaunchEnvironment(
            instances: { Self.terminalInstances(bundleID: $0) },
            appURL: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) },
            openApplication: { url in
                _ = try? await NSWorkspace.shared.openApplication(
                    at: url, configuration: NSWorkspace.OpenConfiguration())
            },
            sleepNanos: { try? await Task.sleep(nanoseconds: $0) }
        )
        let verdict = TerminalAutomationScript.automationInstanceVerdict(
            instances: env.instances(appBundleID))
        guard TerminalAutomationScript.needsTerminalLaunch(verdict) else { return true }
        guard let appURL = env.appURL(appBundleID) else {
            return true  // LS 解析不到应用：维持原 notRunning 拒绝链，此处不误报
        }
        log("[TerminalGrid] terminal not running, auto-launching", fields: [
            "op": op, "bundleID": appBundleID,
        ])
        await env.openApplication(appURL)
        var attempt = 0
        while let delay = TerminalAutomationScript.terminalLaunchRetryDelayNanos(attempt: attempt) {
            await env.sleepNanos(delay)
            let now = TerminalAutomationScript.automationInstanceVerdict(
                instances: env.instances(appBundleID))
            if !TerminalAutomationScript.needsTerminalLaunch(now) {
                log("[TerminalGrid] terminal launched and instance ready", fields: [
                    "op": op, "bundleID": appBundleID, "waitedAttempts": String(attempt + 1),
                ])
                return true
            }
            attempt += 1
        }
        log("[TerminalGrid] terminal auto-launch wait exhausted", level: .warn, fields: [
            "op": op, "bundleID": appBundleID,
        ])
        return false
    }

    /// 建一个终端窗口并确保落到目标格子：
    /// 0) 实例环境守卫（每次尝试前都验：E2E 临时副本可能在网格中途生灭）+ 瞬时
    ///    故障退避重试（挂起类故障如 TCC 授权框不重试——30s 超时后快速失败）；
    ///    未运行但已安装 → 放行冷拉起（建窗 AppleEvent 自会启动 app，与
    ///    autoRestore 既有通道同款；2026-09-12 用户反馈「必须先开 iTerm2 才能用」
    ///    即此处误拒）；
    /// 1) AppleScript 建窗 + set bounds（Terminal 的 bounds 是"窗口当前屏局部坐标"
    ///    语义，真机实证跨屏必漂移）；
    /// 2) 读回 bounds 校验，漂移 >10px 走 WindowManager.placeWindow（float 脱管 +
    ///    yabai frame 直写）纠偏——与主流程跨屏写同一引擎。
    /// - Parameter excluding: 本操作已认领的 CG window id（同钳制位多窗防错认）。
    func createTerminalCell(
        appBundleID: String,
        command: String?,
        frame: CGRect,
        op: String,
        excluding: Set<UInt32> = [],
        environment: TerminalCellCreateEnvironment? = nil
    ) async -> (cgWindowID: UInt32?, corrected: Bool, appleScriptID: String?) {
        let isIterm = TerminalAutomationScript.usesITermDialect(appBundleID)
        let script = isIterm
            ? TerminalAutomationScript.itermCreateWindow(command: command, quartzFrame: frame)
            : TerminalAutomationScript.terminalCreateWindow(command: command, quartzFrame: frame)

        // 宿主点收口：environment 非 nil 全走注入（显式 if/else——nil 返回值的
        // 语义（放行/未就绪）不能被 Optional.map 的 nil 合并吞掉）。
        func runScriptInjected(_ script: String) async -> YabaiClient.YabaiResult? {
            if let environment { return await environment.runScript(script) }
            return await runScript(script)
        }
        func sleepFor(_ nanos: UInt64) async {
            if let environment {
                await environment.sleepNanos(nanos)
            } else {
                try? await Task.sleep(nanoseconds: nanos)
            }
        }
        func refusalFor(_ bundleID: String) -> String? {
            if let environment { return environment.instanceRefusal(bundleID, true) }
            return automationInstanceRefusal(appBundleID: bundleID, allowNotRunning: true)
        }
        func locateCGWindow(_ bundleID: String, near bounds: CGRect?, excluding claimed: Set<UInt32>) -> UInt32? {
            if let environment { return environment.cgWindowID(bundleID, bounds, claimed) }
            return cgWindowID(forBundleID: bundleID, nearBounds: bounds, excluding: claimed)
        }
        func readGlobalBounds(_ windowID: UInt32) -> CGRect? {
            if let environment { return environment.cgWindowBounds(windowID) }
            return cgWindowBounds(for: windowID)
        }

        // 终端未运行 → 自动拉起再建窗（失败才走 notRunning 拒绝链，如实告知）
        let terminalReady: Bool
        if let environment {
            terminalReady = await environment.ensureTerminalRunning(appBundleID, op)
        } else {
            terminalReady = await ensureTerminalRunning(appBundleID: appBundleID, op: op)
        }
        guard terminalReady else {
            let appName = TerminalSelectionResolver.knownNames[appBundleID] ?? appBundleID
            lastScriptError = "已尝试自动启动 \(appName) 但等待超时仍未检测到实例——请手动启动后重试"
            return (nil, false, nil)
        }
        var created: YabaiClient.YabaiResult?
        var failedAttempts = 0
        while created == nil {
            if let refusal = refusalFor(appBundleID) {
                lastScriptError = refusal
                return (nil, false, nil)
            }
            let result = await runScriptInjected(script)
            if let result, result.exitCode == 0 {
                created = result
                break
            }
            // 挂起类故障（未启动 / 30s 超时）：重试只会翻倍等待，快速失败
            guard result != nil else {
                return (nil, false, nil)
            }
            failedAttempts += 1
            guard failedAttempts < TerminalAutomationScript.maxCellCreateAttempts else {
                return (nil, false, nil)
            }
            let delay = TerminalAutomationScript.cellCreateRetryDelayNanos(failedAttempts: failedAttempts)
            log("[TerminalGrid] cell create failed, retrying", level: .warn, fields: [
                "op": op,
                "attempt": String(failedAttempts),
                "retryInMs": String(delay / 1_000_000),
                "detail": lastScriptError ?? "-"
            ])
            await sleepFor(delay)
        }
        guard let result = created else { return (nil, false, nil) }
        let appleScriptID = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        await sleepFor(Self.interWindowDelayNanos)

        // 回读+CG 定位带退避重试：iTerm2 新窗注册懒建立（1~3s，冷启动更久），
        // 单发判定会误杀刚建好的窗口（2026-09-12 用户实测冷启动 3s 后建网格第 2 格失败）。
        var readback: CGRect?
        var cgID: UInt32?
        var locateAttempt = 0
        while true {
            let boundsScript = isIterm
                ? TerminalAutomationScript.itermGetBounds(windowID: appleScriptID)
                : TerminalAutomationScript.terminalGetBounds(windowID: UInt32(appleScriptID) ?? 0)
            readback = (await runScriptInjected(boundsScript))
                .flatMap { TerminalAutomationScript.parseBounds($0.stdout) }

            // CG window id：Terminal 的 AppleScript id == CGWindowNumber；iTerm2 按落点 bounds 就近匹配
            cgID = nil
            if !isIterm, let id = UInt32(appleScriptID) {
                cgID = id
            } else {
                cgID = locateCGWindow(appBundleID, near: readback, excluding: excluding)
            }

            if TerminalAutomationScript.cellLocateSettled(readback: readback, cgID: cgID) { break }
            guard let delay = TerminalAutomationScript.cellLocateRetryDelayNanos(attempt: locateAttempt) else { break }
            locateAttempt += 1
            log("[TerminalGrid] cell locate pending, retrying", level: .warn, fields: [
                "op": op,
                "attempt": String(locateAttempt),
                "retryInMs": String(delay / 1_000_000),
                "readback": readback.map { "\($0.origin.x),\($0.origin.y),\($0.width)x\($0.height)" } ?? "nil",
                "cgID": cgID.map { String($0) } ?? "nil",
            ])
            await sleepFor(delay)
        }

        // 收敛判定用 CG 全局真值而非 AppleScript 回读：Terminal 的 bounds 是
        // 「当前屏局部坐标」语义（真机实证），冷启动首窗落在主屏时局部数值可能
        // 恰好撞上跨屏目标的数值 → 假收敛漏纠偏（2026-09-12 真机实锤：冷启动
        // Terminal 网格 corrections cells=1/6、六窗散落双屏）。CG bounds 对所有
        // 终端都是全局 quartz，统一以它为准；readback 仅用于定位重试的就近匹配。
        var actual = readback
        if let cgID, let global = readGlobalBounds(cgID) {
            actual = global
        }
        let converged = actual.map { CoordinateKit.isFrameConverged(actual: $0, target: frame, tolerance: 10) } ?? false
        if converged {
            return (cgID, false, appleScriptID)
        }
        guard let cgID else {
            lastScriptError = "窗口已创建但无法在 CG 窗口列表定位（bounds 回读失败或就近匹配超差）——窗口可能落在了不可见空间或其它实例"
            log("[TerminalGrid] cell CG locate failed", level: .warn, fields: [
                "op": op,
                "appleScriptID": appleScriptID,
                "readback": readback.map { "\($0.origin.x),\($0.origin.y),\($0.width)x\($0.height)" } ?? "nil",
                "excluding": excluding.sorted().map(String.init).joined(separator: ","),
                "locateAttempts": String(locateAttempt),
            ])
            return (nil, false, nil)
        }
        log("[TerminalGrid] cell placement drifted, correcting via yabai", fields: [
            "op": op,
            "windowID": String(cgID),
            "readback": actual.map { "\($0.origin.x),\($0.origin.y),\($0.width)x\($0.height)" } ?? "nil"
        ])
        // B313：纠偏 yabai fork 下放窗口作业队列（见 TerminalGridController.swift 文件头注记）
        let corrected: Bool
        if let environment {
            corrected = await environment.placeWindow(cgID, frame, op)
        } else {
            corrected = await WindowWorkExecutor.run {
                WindowManager.shared.placeWindow(windowID: cgID, frame: frame, operationID: op)
            } ?? false
        }
        return (cgID, corrected, appleScriptID)
    }

    /// 按 bundleID + 回读 bounds 找 CG window id（iTerm2 的 AppleScript id 不是
    /// CGWindowNumber）。匹配判定在 TerminalAutomationScript.resolveCGWindowID
    /// （onScreen 优先→全量兜底→claimed 排除→超差拒绝），此处只做候选采集：
    /// 不再预滤 isOnScreen——新窗可能整窗出屏（set bounds 被钳回出生屏+级联），
    /// 预滤会让重试永远等不来一个永远不在场的窗（2026-09-12 生产实锤）。
    private func cgWindowID(forBundleID bundleID: String, nearBounds bounds: CGRect?, excluding: Set<UInt32> = []) -> UInt32? {
        let candidates = cgWindowListAll().compactMap { entry -> (windowID: UInt32, bounds: CGRect?, isOnScreen: Bool)? in
            guard entry.layer == 0, entry.bounds != nil,
                  bundleIdentifier(ofPID: entry.ownerPID) == bundleID else { return nil }
            return (entry.windowID, entry.bounds, entry.isOnScreen)
        }
        return TerminalAutomationScript.resolveCGWindowID(
            candidates: candidates, nearBounds: bounds, excluding: excluding)
    }

    /// Terminal.app 全量 windowID→tty 映射
    func terminalWindowTTYMap() async -> [UInt32: String] {
        guard let result = await runScript(TerminalAutomationScript.terminalEnumerateWindowTTYs()),
              result.exitCode == 0 else {
            return [:]
        }
        return TerminalAutomationScript.parseWindowTTYMap(result.stdout)
    }

}
