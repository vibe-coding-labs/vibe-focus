import Foundation

// MARK: - Hook 端点 URL 与端口钳制（从 ClaudeHookPreferences.swift 机械拆出，第四十七轮 T1，零行为变更）

extension ClaudeHookPreferences {

    static func endpointURLString(port: Int? = nil) -> String {
        let effectivePort = normalizePort(port ?? listenPort)
        let token = authToken ?? ""
        log("ClaudeHookPreferences.endpointURLString()", level: .debug, fields: [
            "port": String(effectivePort),
            "hasToken": String(!token.isEmpty)
        ])
        if token.isEmpty {
            return "http://127.0.0.1:\(effectivePort)\(endpointPath)"
        }
        return "http://127.0.0.1:\(effectivePort)\(endpointPath)?token=\(token)"
    }

    /// 设置表单端口校验（B34 提纯）：0 = 恢复默认端口；其余钳制 1024...65535。
    /// 与 normalizePort 的差异仅在 0 值语义（用户清空输入框 = 回默认）。
    static func clampedUserPort(_ raw: Int, defaultValue: Int = defaultPort) -> Int {
        TextNormalization.clampedUserPort(raw, defaultValue: defaultValue)
    }

    static func normalizePort(_ value: Int) -> Int {
        min(max(value, 1024), 65535)
    }
}
