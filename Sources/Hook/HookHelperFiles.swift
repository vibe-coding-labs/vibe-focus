import Foundation

// MARK: - Hook 辅助脚本/配置文件写入（从 HookInstaller.swift 机械拆出，第四十七轮 T1，零行为变更）

extension ClaudeHookPreferences {

    // MARK: - Config & Helper Script

    /// 写入辅助脚本配置文件（端口和 Token）
    /// hook-config.json 内容组装（纯函数，B143 提纯）：port/token 恒在；
    /// lanMode 时附 host=本机活跃 LAN IP（远程转发器指向依据）。
    static func makeConfigData(port: Int, token: String, host: String?) -> Data? {
        var config: [String: Any] = [
            "port": port,
            "token": token
        ]
        if let host { config["host"] = host }
        return try? JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys])
    }

    /// home 注入变体（B253）：默认真身路径（生产零变更），测试传临时 home。
    static func writeConfigFile(home: String = NSHomeDirectory()) {
        // P-INST-87: hook 辅助脚本配置写入耗时（createDirectory + JSONSerialization.data + data.write(.atomic) 写 hook-config.json；applyPreferences P-INST-77 / installHookToClaudeSettings P-INST-78 子阶段；token/port 同步）。
        #if PERF_INSTRUMENT
        let wcStart = Date()
        defer {
            log("ClaudeHookPreferences.writeConfigFile() finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: wcStart))
            ])
        }
        #endif
        log("ClaudeHookPreferences.writeConfigFile() entered", level: .debug, fields: [
            "dir": helperScriptDir,
            "path": configFilePath
        ])
        let dir = (home as NSString).appendingPathComponent(".vibefocus")
        let configPath = (dir as NSString).appendingPathComponent("hook-config.json")
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        // B170: 本机配置不再写 host——本机脚本恒直连 127.0.0.1（服务端 bind 0.0.0.0），
        // 不随 LAN IP 漂移失效；LAN IP 只属于远程机配置（远程安装脚本/复制配置通道）。
        let config: [String: Any] = [
            "port": listenPort,
            "token": authToken ?? ""
        ]
        // // C5 不可达豁免（防御兜底 / 穷举臂，见 docs/coverage-exemption-ledger.md 第五十轮）：config 仅含 Int/String 两键，JSONSerialization 恒成功。
        guard let data = try? JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys]) else {
            log("ClaudeHookPreferences.writeConfigFile() failed to serialize config", level: .debug)
            return
        }
        try? data.write(to: URL(fileURLWithPath: configPath), options: .atomic)
        // 凭证权限收紧（2026-09-26 安全批）：token 落盘文件 0600——装机默认 644，
        // 本机任何其他用户/进程可读即等同交出窗口控制权。每次写都顺手收紧（幂等）。
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: configPath)
        log("ClaudeHookPreferences.writeConfigFile() completed", level: .debug, fields: ["lanMode": String(LANHookPreferences.lanMode), "configPath": configPath])
    }

    /// 安装辅助脚本到 ~/.vibefocus/hook-forwarder.sh
    @discardableResult
    static func installHelperScript(home: String = NSHomeDirectory()) -> (Bool, String) {
        // P-INST-88: 辅助脚本安装耗时（createDirectory + data.write(.atomic) 写 hook-forwarder.sh + setAttributes posixPermissions 0o755；applyPreferences P-INST-77 / installHookToClaudeSettings P-INST-78 子阶段；memory feedback_hook_forwarder_verification 关注的脚本写入正确性路径）。
        #if PERF_INSTRUMENT
        let ihsStart = Date()
        defer {
            log("ClaudeHookPreferences.installHelperScript() finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: ihsStart))
            ])
        }
        #endif
        log("ClaudeHookPreferences.installHelperScript() entered", level: .debug)
        return installHelperScript(
            content: generateHelperScriptContent(),
            to: (home as NSString).appendingPathComponent(".vibefocus/hook-forwarder.sh"))
    }

    /// 路径注入变体（B144）：测试以临时文件直测安装语义（0755/原子写/幂等覆盖），
    /// 不触真身脚本。dir 创建失败如实报错。
    static func installHelperScript(content: String, to path: String) -> (Bool, String) {
        let dir = (path as NSString).deletingLastPathComponent
        do {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        } catch {
            return (false, "无法创建目录: \(error.localizedDescription)")
        }
        // // C5 不可达豁免（防御兜底 / 穷举臂，见 docs/coverage-exemption-ledger.md 第五十轮）：Swift String → UTF-8 编码恒成功。
        guard let data = content.data(using: .utf8) else {
            return (false, "无法生成辅助脚本")
        }
        do {
            try data.write(to: URL(fileURLWithPath: path), options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
            log("[ClaudeHookPreferences] helper script installed to \(path)")
            return (true, "辅助脚本已安装")
        } catch {
            return (false, "安装辅助脚本失败: \(error.localizedDescription)")
        }
    }

    /// 移除辅助脚本和配置文件
    /// home 注入变体（B253 续）：默认真身路径（生产零变更），测试传临时 home。
    static func removeHelperFiles(home: String = NSHomeDirectory()) {
        // P-INST-89: 辅助脚本与配置清理耗时（2x removeItem hook-forwarder.sh + hook-config.json；uninstallHookFromClaudeSettings P-INST-83 子阶段；卸载/重装时调用）。
        #if PERF_INSTRUMENT
        let rhStart = Date()
        defer {
            log("ClaudeHookPreferences.removeHelperFiles() finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: rhStart))
            ])
        }
        #endif
        log("ClaudeHookPreferences.removeHelperFiles() entered", level: .debug, fields: [
            "scriptPath": helperScriptPath,
            "configPath": configFilePath
        ])
        let scriptPath = (home as NSString).appendingPathComponent(".vibefocus/hook-forwarder.sh")
        let configPath = (home as NSString).appendingPathComponent(".vibefocus/hook-config.json")
        try? FileManager.default.removeItem(atPath: scriptPath)
        try? FileManager.default.removeItem(atPath: configPath)
        log("[ClaudeHookPreferences] helper files removed", fields: [
            "scriptPath": scriptPath, "configPath": configPath
        ])
    }
}
