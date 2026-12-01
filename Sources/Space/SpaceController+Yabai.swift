// SpaceController+Yabai.swift
// VibeFocus — Yabai 命令执行与解码
// 从 SpaceController.swift 中提取

import Foundation

extension SpaceController {

    // MARK: - Scripting Addition Detection

    func isScriptingAdditionError(_ result: ShellResult) -> Bool {
        let text = "\(result.stdout)\n\(result.stderr)".lowercased()
        return text.contains("scripting-addition")
    }

    // MARK: - Yabai Command Execution

    nonisolated func runYabai(
        arguments: [String],
        operation: String? = nil,
        operationID: String? = nil,
        logSuccess: Bool = false
    ) -> ShellResult? {
        let op = operationID ?? "none"
        // B327 注记（2026-12-02）：processRunnerOverride 是 runProcess 级注入缝，语义上
        // 必须绕过「yabai 可执行是否存在」这一前置探测——否则无 yabai 的环境（CI）里
        // 注入缝永远不可达，querySpaces/queryWindow 直测路径退化为 nil（CI 实测红：
        // spaceRace 注入缝断言 4 连败，本机有 yabai 恒绿所以长期未暴露）。生产恒 nil，
        // 走原 locateYabai 分支，行为零变更。
        let yabaiPath = locateYabai() ?? (processRunnerOverride != nil ? "yabai" : nil)
        guard let yabaiPath else {
            log(
                "[SpaceController] yabai command skipped: executable not found",
                level: .error,
                fields: [
                    "op": op,
                    "operation": operation ?? "unknown",
                    "args": arguments.joined(separator: " ")
                ]
            )
            return nil
        }
        // 切换零动画（2026-11-22，同日二次加固）：yabai 的**所有**写窗口布局命令都会走
        // window_manager_animate_window（--move/--resize 之外，--toggle float 的脱管重摆、
        // --zoom-fullscreen、view 重排等同样如此），唯一开关是全局 window_animation_duration，
        // 没有 per-call 旁路。故凡写命令，发令前把总闸拉到 0、发令后再复断言一次（30s 节流
        // 内是纯内存判定，零额外 fork）——后者覆盖「这条命令自己触发的 yabairc 重新 source」。
        // 判据与根因见 Sources/Support/YabaiAnimationGuard.swift 头注。
        let suppressAnimation = YabaiAnimationConfig.requiresAnimationOff(arguments: arguments)
        if suppressAnimation {
            YabaiAnimationGuard.shared.assertDisabled(reason: "yabai_write")
        }
        let startedAt = Date()
        guard let result = runProcess(executable: yabaiPath, arguments: arguments) else {
            log(
                "[SpaceController] failed to launch yabai command",
                level: .error,
                fields: [
                    "op": op,
                    "operation": operation ?? "unknown",
                    "args": arguments.joined(separator: " ")
                ]
            )
            return nil
        }
        // 改窗口 frame 的命令执行完再**强制**复断言：这类命令最可能触发用户挂在
        // window_moved / space_changed 事件上的 `yabai -m config --load-sa`，把总闸
        // 改回非零。节流的 30s 窗口正好会被上一条前置断言的记录吃掉，所以这里必须
        // force——此时窗口已落定，多一次 fork 不影响观感，但下一次切换不会被拉成动画。
        // （非帧写入命令不强制：节流足够，且避免每条 space/float 命令都多一次 fork。）
        if suppressAnimation, YabaiAnimationConfig.mutatesWindowFrame(arguments: arguments) {
            YabaiAnimationGuard.shared.assertDisabled(reason: "yabai_write_after", force: true)
        }

        let durationMs = elapsedMilliseconds(since: startedAt)
        let isSlow = durationMs >= 180

        if result.exitCode != 0 || logSuccess || isSlow {
            let stderr = truncateForLog(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines), limit: 220)
            let stdout = truncateForLog(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines), limit: 220)
            let level: LogLevel = result.exitCode == 0 ? (isSlow ? .warn : .info) : .warn
            log(
                isSlow && result.exitCode == 0 ? "[SpaceController] yabai command slow" : "[SpaceController] yabai command result",
                level: level,
                fields: [
                    "op": op,
                    "operation": operation ?? "unknown",
                    "exitCode": String(result.exitCode),
                    "durationMs": String(durationMs),
                    "args": arguments.joined(separator: " "),
                    "stderr": stderr.isEmpty ? "-" : stderr,
                    "stdout": stdout.isEmpty ? "-" : stdout
                ]
            )
        }

        return result
    }

    func runYabaiVariants(
        variants: [[String]],
        operation: String,
        operationID: String? = nil
    ) -> (success: Bool, failure: ShellResult?) {
        let op = operationID ?? "none"
        // P-INST-27: runYabaiVariants 总耗时（多 variant 尝试 + SA recovery 重试的累积成本；单 variant 成功时 ≈ 单个 runYabai durationMs）。
        let variantsStart = Date()
        var lastFailure: ShellResult?
        var recoveredOnce = false
        var finalSuccess = false
        defer {
            log("[SpaceController] runYabaiVariants finished", level: .debug, fields: [
                "op": op, "operation": operation,
                "success": String(finalSuccess), "recovered": String(recoveredOnce),
                "durationMs": String(elapsedMilliseconds(since: variantsStart))
            ])
        }

        for arguments in variants {
            while true {
                guard let result = runYabai(
                    arguments: arguments,
                    operation: operation,
                    operationID: op,
                    logSuccess: true
                ) else {
                    log(
                        "[SpaceController] operation failed to launch",
                        level: .error,
                        fields: [
                            "op": op,
                            "operation": operation,
                            "args": arguments.joined(separator: " ")
                        ]
                    )
                    break
                }

                if result.exitCode == 0 {
                    finalSuccess = true
                    return (true, nil)
                }

                lastFailure = result
                let stderr = truncateForLog(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines), limit: 220)
                let stdout = truncateForLog(result.stdout.trimmingCharacters(in: .whitespacesAndNewlines), limit: 220)
                log(
                    "[SpaceController] operation failed",
                    level: .warn,
                    fields: [
                        "op": op,
                        "operation": operation,
                        "exitCode": String(result.exitCode),
                        "args": arguments.joined(separator: " "),
                        "stderr": stderr.isEmpty ? "-" : stderr,
                        "stdout": stdout.isEmpty ? "-" : stdout
                    ]
                )

                if !recoveredOnce, isScriptingAdditionError(result) {
                    // B180：SA 恢复状态机保持主线程；后台调用方 fire-and-forget 触发、
                    // 不阻塞重试（本机 SA 被 SIP 永久静默，重试恒败，语义无损）。
                    let trigger = operation
                    let opID = op
                    Task { @MainActor in
                        _ = self.attemptScriptingAdditionRecovery(trigger: trigger, operationID: opID)
                    }
                    recoveredOnce = true
                    log("[SpaceController] SA recovery dispatched async (off-main caller)")
                    recoveredOnce = true
                    log(
                        "[SpaceController] retrying after scripting-addition recovery",
                        fields: [
                            "op": op,
                            "operation": operation
                        ]
                    )
                    continue
                }

                break
            }
        }

        return (false, lastFailure)
    }

    // MARK: - Error Reporting

    func markOperationError(from result: ShellResult?, fallback: String, operationID: String? = nil) {
        let op = operationID ?? "none"
        // B327 注记：lastErrorMessage/canControlSpaces 是 @Published——写不收 stateLock
        // （锁内写=syncMain 死锁面，见 SpaceController.updateEnabledState 注记）。
        // 值面竞态最坏=陈旧错误文案/熔断标志延迟一拍，非崩溃面，显式留白。
        if let result {
            if isScriptingAdditionError(result) {
                lastErrorMessage = "yabai scripting-addition 不可用，跨工作区恢复功能受限。请在设置中加载 scripting-addition。"
                canControlSpaces = false
            } else {
                lastErrorMessage = Self.formatErrorMessage(stdout: result.stdout, stderr: result.stderr)
            }
        } else {
            lastErrorMessage = fallback
        }
        log(
            "[SpaceController] operation error",
            level: .error,
            fields: [
                "op": op,
                "fallback": fallback,
                "lastError": lastErrorMessage ?? "nil"
            ]
        )
    }

    func markOperationError(_ message: String, operationID: String? = nil) {
        let op = operationID ?? "none"
        lastErrorMessage = message
        log(
            "[SpaceController] operation error",
            level: .error,
            fields: [
                "op": op,
                "message": message
            ]
        )
    }

    // MARK: - Process & Decoding Utilities

    nonisolated func runProcess(executable: String, arguments: [String]) -> ShellResult? {
        // B327 测试注入缝：Runner 并发回归锁经 processRunnerOverride 提供即时假结果，
        // 生产恒 nil 走真实 fork（语义零变更）。
        if let override = processRunnerOverride {
            return override(executable, arguments)
        }
        // P-INST-194: SpaceController 进程执行入口耗时（委托 ShellRunner.run fork P-INST-49；yabai 查询/SA 探测等 SpaceController 路径调用，≥50ms warn 归因调用点）。
        let rpStart = Date()
        let result = ShellRunner.run(executable: executable, arguments: arguments)
        let durMs = elapsedMilliseconds(since: rpStart)
        if durMs >= 50 { log("[SpaceController] runProcess slow", level: .warn, fields: ["executable": executable, "durationMs": String(durMs)]) }
        return result
    }

    func decodeSingleOrFirst<T: Decodable>(_ type: T.Type, from text: String) -> T? {
        Self.staticDecodeSingleOrFirst(type, from: text)
    }

    func decodeArray<T: Decodable>(_ type: T.Type, from text: String) -> [T]? {
        // P-INST-223: yabai 结果数组解码耗时（JSONDecoder.decode [T]；yabai query 返回大窗口列表时 decode 可能累积；slow-op ≥5ms warn）。
        #if PERF_INSTRUMENT
        let daStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: daStart)
            if durMs >= 5 { log("[SpaceController+Yabai] decodeArray slow", level: .warn, fields: ["textLen": String(text.count), "durationMs": String(durMs)]) }
        }
        #endif
        let data = Data(text.utf8)
        let decoder = JSONDecoder()
        if let array = try? decoder.decode([T].self, from: data) {
            return array
        }
        return nil
    }

    static func staticDecodeSingleOrFirst<T: Decodable>(_ type: T.Type, from text: String) -> T? {
        // P-INST-224: yabai 结果单值/首元素解码耗时（JSONDecoder.decode T 或 [T].first；查询解析路径；slow-op ≥5ms warn）。
        #if PERF_INSTRUMENT
        let sdsStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: sdsStart)
            if durMs >= 5 { log("[SpaceController+Yabai] staticDecodeSingleOrFirst slow", level: .warn, fields: ["textLen": String(text.count), "durationMs": String(durMs)]) }
        }
        #endif
        let data = Data(text.utf8)
        let decoder = JSONDecoder()
        if let single = try? decoder.decode(T.self, from: data) {
            return single
        }
        if let array = try? decoder.decode([T].self, from: data) {
            return array.first
        }
        return nil
    }

    static func formatErrorMessage(stdout: String, stderr: String) -> String {
        let trimmedStdout = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedStderr = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedStderr.isEmpty {
            return trimmedStderr
        }
        if !trimmedStdout.isEmpty {
            return trimmedStdout
        }
        return "yabai returned empty error output"
    }
}
