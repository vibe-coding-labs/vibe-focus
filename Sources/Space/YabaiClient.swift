import Foundation

/// Client for communicating with yabai via its UNIX socket API.
@MainActor
enum YabaiClient {

    /// B180：yabai 路径缓存可能被主线程与窗口作业线程并发读写，锁盒保护。
    private nonisolated static let cachedPathBox = PathCacheBox()

    /// 非隔离路径缓存盒（yabaiPath 解析在主线程与窗口作业线程都会触发）。
    private final class PathCacheBox: @unchecked Sendable {
        private let lock = NSLock()
        private var path: String?
        var value: String? {
            get { lock.lock(); defer { lock.unlock() }; return path }
            set { lock.lock(); defer { lock.unlock() }; path = newValue }
        }
    }

    nonisolated static let commandTimeout: TimeInterval = 2.0

    /// 测试注入缝（对齐 VIBEFOCUS_YABAI_PATH）：候选路径列表与 bash 可执行路径覆盖；
    /// 生产恒 nil（走默认 7 个候选与 /bin/bash）。
    nonisolated(unsafe) static var candidatesOverride: [String]?
    nonisolated(unsafe) static var bashPathOverride: String?

    /// 测试缝：清空路径缓存（避免用例间缓存命中相互影响）。
    nonisolated static func resetPathCacheForTesting() {
        cachedPathBox.value = nil
    }

    /// 后台串行队列 — yabai 只读查询专用，避免阻塞主线程。
    /// 串行保证 query 顺序一致；仅用于只读（query --spaces/--displays/--space）。
    /// toggle 后 overlay force refresh 的 yabai 查询在此队列执行，space 切换后
    /// yabai 卡顿也不会冻结主线程（实测 restore 后 force refresh 阻塞主线程 ~2s 的根因）。
    private nonisolated static let yabaiExecutionQueue = DispatchQueue(
        label: "vibefocus.yabai.query",
        qos: .userInitiated
    )

    /// 获取 yabai 可执行文件路径（带缓存 + shell fallback）
    nonisolated static func yabaiPath() -> String? {
        // P-INST-178: yabai 可执行路径解析耗时（缓存命中 fileExists 检查 / 未命中时 7 个候选路径 FileManager.fileExists stat 扫描 + findViaUserShell + findViaBashWhich fork 兜底；首次查询后缓存，所有 yabai fork 前调用）。
        #if PERF_INSTRUMENT
        let ypStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: ypStart)
            if durMs >= 30 {
                log("[YabaiClient] yabaiPath slow", level: .warn, fields: ["durationMs": String(durMs)])
            }
        }
        #endif
        // 测试注入缝（对齐 VIBEFOCUS_DB_PATH）：显式设置 VIBEFOCUS_YABAI_PATH 时优先返回
        // 该可执行文件，让无 yabai 环境（CI）也能直测 runYabai/runYabaiVariants/query 解码
        // 与失败分支（替身只回显固定 JSON / 退出码，不执行真实 space/window 变更）。
        // 不入缓存：解注后立即恢复常规探测，避免替身路径污染后续调用；生产不设置该变量
        // → 行为与原先完全一致。
        if let override = ProcessInfo.processInfo.environment["VIBEFOCUS_YABAI_PATH"],
           !override.isEmpty,
           FileManager.default.fileExists(atPath: override) {
            return override
        }
        if let cached = cachedPathBox.value, FileManager.default.fileExists(atPath: cached) {
            return cached
        }

        // 1. 检查常见安装路径
        let candidates = candidatesOverride ?? [
            "/opt/homebrew/bin/yabai",
            "/usr/local/bin/yabai",
            "/usr/bin/yabai",
            "/bin/yabai",
            (NSHomeDirectory() as NSString).appendingPathComponent(".local/bin/yabai"),
            (NSHomeDirectory() as NSString).appendingPathComponent("bin/yabai"),
            (NSHomeDirectory() as NSString).appendingPathComponent(".nix-profile/bin/yabai")
        ]
        for path in candidates {
            if FileManager.default.fileExists(atPath: path) {
                cachedPathBox.value = path
                return path
            }
        }

        // 2. Fallback: 通过用户 shell 环境查找
        if let shellPath = findViaUserShell() {
            cachedPathBox.value = shellPath
            return shellPath
        }

        // 3. Fallback: 通过 bash -l which 查找
        if let whichPath = findViaBashWhich() {
            cachedPathBox.value = whichPath
            return whichPath
        }

        return nil
    }

    nonisolated static func findViaUserShell() -> String? {
        // P-INST-183: 用户 shell 查找 yabai 路径耗时（2x 裸 Process fork：env bash -l -c 'echo $SHELL' + $SHELL -l -c 'which yabai' + FileManager.fileExists 校验；yabaiPath P-INST-178 缓存未命中 fallback，登录 shell 加载可阻塞）。
        #if PERF_INSTRUMENT
        let fusStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: fusStart)
            if durMs >= 50 { log("[YabaiClient] findViaUserShell slow", level: .warn, fields: ["durationMs": String(durMs)]) }
        }
        #endif
        let task = Process()
        task.launchPath = "/usr/bin/env"
        task.arguments = ["bash", "-l", "-c", "echo $SHELL"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        do {
            try task.run()
            task.waitUntilExit()
            guard task.terminationStatus == 0 else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let shell = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let shell, !shell.isEmpty else { return nil }
            let whichTask = Process()
            whichTask.launchPath = shell
            whichTask.arguments = ["-l", "-c", "which yabai"]
            let whichPipe = Pipe()
            whichTask.standardOutput = whichPipe
            whichTask.standardError = Pipe()
            try whichTask.run()
            whichTask.waitUntilExit()
            guard whichTask.terminationStatus == 0 else { return nil }
            let whichData = whichPipe.fileHandleForReading.readDataToEndOfFile()
            let path = String(data: whichData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let path, !path.isEmpty, FileManager.default.fileExists(atPath: path) else { return nil }
            return path
        } catch {
            return nil
        }
    }

    nonisolated static func findViaBashWhich() -> String? {
        // P-INST-184: bash which 查找 yabai 路径耗时（裸 Process fork /bin/bash -l -c 'which yabai' + FileManager.fileExists 校验；yabaiPath P-INST-178 末级 fallback，登录 shell 加载可阻塞）。
        #if PERF_INSTRUMENT
        let fbwStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: fbwStart)
            if durMs >= 50 { log("[YabaiClient] findViaBashWhich slow", level: .warn, fields: ["durationMs": String(durMs)]) }
        }
        #endif
        let task = Process()
        task.launchPath = Self.bashPathOverride ?? "/bin/bash"
        task.arguments = ["-l", "-c", "which yabai"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe()
        do {
            try task.run()
            task.waitUntilExit()
            guard task.terminationStatus == 0 else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let path, !path.isEmpty, FileManager.default.fileExists(atPath: path) else { return nil }
            return path
        } catch {
            return nil
        }
    }

    struct YabaiResult: Sendable {
        let exitCode: Int32
        let stdout: String
        let stderr: String
    }

    /// 进程执行核心 — nonisolated，可在任意线程调用，不访问 @MainActor 状态。
    /// 调用方负责解析 yabaiPath 后传入（写操作走主线程 run，读路径走后台 runAsync）。
    private nonisolated static func execute(
        path: String,
        arguments: [String],
        timeout: TimeInterval
    ) -> YabaiResult? {
        // P-INST-185: yabai 进程执行原语耗时（Process fork + run + DispatchSemaphore waitUntilExit 超时 + pipe 读 stdout/stderr；run/runAsync P-INST-37 的 fork 叶子，timeout=2.0s 超时返回 nil）。
        #if PERF_INSTRUMENT
        let exStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: exStart)
            if durMs >= 50 { log("[YabaiClient] execute slow", level: .warn, fields: ["path": path, "durationMs": String(durMs)]) }
        }
        #endif
        let task = Process()
        task.launchPath = path
        task.arguments = arguments
        let outPipe = Pipe()
        let errPipe = Pipe()
        task.standardOutput = outPipe
        task.standardError = errPipe
        // 2026-12-29 修复（第四十七轮，与 ShellRunner 同族竞态）：terminationHandler 必须在
        // run() 之前安装——快命令可能在 run() 返回前就退出，赛后安装收不到信号 →
        // sem.wait 恒超时误 terminate 返回 nil（Linux t3H 断言偶发 FAIL 的直接根因）。
        let sem = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in sem.signal() }
        do {
            try task.run()
            let waitResult = sem.wait(timeout: .now() + timeout)
            if waitResult == .timedOut {
                task.terminate()
                return nil
            }
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            return YabaiResult(
                exitCode: task.terminationStatus,
                stdout: String(data: outData, encoding: .utf8) ?? "",
                stderr: String(data: errData, encoding: .utf8) ?? ""
            )
        } catch {
            return nil
        }
    }

    /// 执行 yabai 命令（带超时）— 主线程同步，用于写操作
    /// （window --move/--focus/--space 等有时序依赖，[[space_switch_regression]]）。
    nonisolated static func run(arguments: [String]) -> YabaiResult? {
        guard let path = yabaiPath() else { return nil }
        // P-INST-37: YabaiClient.run fork 耗时（主线程同步 yabai fork；overlay/查询路径底层，归因 yabai 占用）。
        let runStart = Date()
        let result = execute(path: path, arguments: arguments, timeout: commandTimeout)
        log("[YabaiClient] run", level: .debug, fields: [
            "args": arguments.joined(separator: " "),
            "exitCode": String(result?.exitCode ?? -1),
            "durationMs": String(elapsedMilliseconds(since: runStart))
        ])
        return result
    }

    /// 异步执行 yabai 命令 — 在后台串行队列执行，不阻塞主线程。
    ///
    /// 仅用于**只读查询**（`query --spaces` / `query --displays` / `query --space`）。
    /// yabai 写操作有时序依赖，必须用同步 `run()`。
    /// 消除 toggle 后 overlay force refresh 的主线程阻塞：space 切换后 yabai 查询
    /// 可能卡顿接近 2s timeout，同步调用会冻结 UI（实测 restore 后阻塞 2.18s）。
    static func runAsync(arguments: [String]) async -> YabaiResult? {
        guard let path = yabaiPath() else { return nil }
        let timeout = commandTimeout
        // P-INST-37: YabaiClient.runAsync fork 耗时（后台串行队列 yabai fork；overlay force-refresh 底层，归因 toggle 后 yabai 占用）。
        let runStart = Date()
        let result = await withCheckedContinuation { continuation in
            yabaiExecutionQueue.async {
                let result = execute(path: path, arguments: arguments, timeout: timeout)
                continuation.resume(returning: result)
            }
        }
        log("[YabaiClient] runAsync", level: .debug, fields: [
            "args": arguments.joined(separator: " "),
            "exitCode": String(result?.exitCode ?? -1),
            "durationMs": String(elapsedMilliseconds(since: runStart))
        ])
        return result
    }

    /// 执行 yabai 命令并解码 JSON 输出（同步）
    static func queryJSON<T: Decodable>(_ type: T.Type, arguments: [String]) -> T? {
        // P-INST-221: yabai 同步 JSON 查询端到端耗时（run fork P-INST-37 + JSONDecoder.decode；overlay space index / display 查询入口，fork 是主要成本；slow-op ≥50ms warn）。
        #if PERF_INSTRUMENT
        let qjStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: qjStart)
            if durMs >= 50 { log("[YabaiClient] queryJSON slow", level: .warn, fields: ["args": arguments.joined(separator: " "), "durationMs": String(durMs)]) }
        }
        #endif
        guard let result = run(arguments: arguments), result.exitCode == 0 else { return nil }
        return try? JSONDecoder().decode(type, from: Data(result.stdout.utf8))
    }

    /// 异步执行 yabai 查询并解码 JSON — 用于读路径的 Space/Display 查询。
    static func queryJSONAsync<T: Decodable>(_ type: T.Type, arguments: [String]) async -> T? {
        // P-INST-222: yabai 异步 JSON 查询端到端耗时（runAsync fork + JSONDecoder.decode；overlay 读路径 Space/Display 查询入口，fork 是主要成本；slow-op ≥50ms warn）。
        #if PERF_INSTRUMENT
        let qjaStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: qjaStart)
            if durMs >= 50 { log("[YabaiClient] queryJSONAsync slow", level: .warn, fields: ["args": arguments.joined(separator: " "), "durationMs": String(durMs)]) }
        }
        #endif
        guard let result = await runAsync(arguments: arguments), result.exitCode == 0 else { return nil }
        return try? JSONDecoder().decode(type, from: Data(result.stdout.utf8))
    }
}
