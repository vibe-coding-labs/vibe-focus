import ApplicationServices
import Foundation

// MARK: - Agent CLI 退出码/连接配置/执行器（从 AgentCLI.swift 机械拆出，第四十七轮 T1，零行为变更）

// MARK: - 退出码映射（纯函数，Runner 直测）

enum AgentCLIExitCode {
    static let ok: Int32 = 0
    static let usage: Int32 = 2
    static let appUnreachable: Int32 = 3
    static let unauthorized: Int32 = 4
    static let forbidden: Int32 = 5
    static let operationFailed: Int32 = 6

    /// curl 执行结果 + HTTP 状态 → 退出码。
    static func resolve(transportFailed: Bool, httpStatus: Int) -> Int32 {
        if transportFailed { return appUnreachable }
        switch httpStatus {
        case 200: return ok
        case 401: return unauthorized
        case 403: return forbidden
        default: return operationFailed
        }
    }
}

// MARK: - 连接配置

public enum AgentCLIConnection {
    public struct Config: Equatable {
        public let port: Int
        public let token: String?
    }

    /// 凭据单一事实源与 hook 一致：① CFPreferences（AppIdentity.bundleID 域，与
    /// RemoteInstallDeploy 同款直读）；② ~/.vibefocus/hook-config.json 兜底。
    /// preferCFPreferences=false 供 Runner 回环测试注入（跳过①——CFPreferences 是
    /// 跨进程共享域，测试进程里直读会打到真实生产端口；生产路径恒走①）。
    public static func load(home: String = NSHomeDirectory(), preferCFPreferences: Bool = true) -> Config {
        let prefPort = preferCFPreferences
            ? CFPreferencesCopyAppValue(ClaudeHookPreferences.portKey as CFString, AppIdentity.bundleID as CFString) as? Int
            : nil
        let prefToken = preferCFPreferences
            ? CFPreferencesCopyAppValue("claudeHookToken" as CFString, AppIdentity.bundleID as CFString) as? String
            : nil
        if let port = prefPort, port >= 1024 {
            return Config(port: port, token: (prefToken?.isEmpty ?? true) ? nil : prefToken)
        }
        // 兜底：hook-config.json {"port":...,"token":...}
        let path = (home as NSString).appendingPathComponent(".vibefocus/hook-config.json")
        if let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
           let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let port = json["port"] as? Int, port >= 1024 {
            let token = json["token"] as? String
            return Config(port: port, token: (token?.isEmpty ?? true) ? nil : token)
        }
        return Config(port: ClaudeHookPreferences.defaultPort, token: prefToken)
    }
}

// MARK: - 执行器

public enum AgentCLI {
    /// 即退式执行。返回进程退出码。stdout 只放 JSON（机器读），stderr 放人读消息。
    public static func run(_ command: AgentCLICommand, home: String = NSHomeDirectory(), preferCFPreferences: Bool = true) -> Int32 {
        switch command {
        case .windowsList(let includeAll):
            return runWindowsList(includeAll: includeAll)
        case .sessionsList:
            return runSessionsList(home: home)
        case .bubbleThemeList:
            return runBubbleThemeListOnMain(home: home)
        case .bubbleStyleList:
            return runBubbleStyleListOnMain(home: home)
        // 第四十八轮 T2：AI 自配置命令——全部本地执行（不依赖 App 在跑）
        case .help:
            print(AgentCLIRouter.usage)
            return AgentCLIExitCode.ok
        case .skillList(let host):
            return runSkillList(home: home, host: host)
        case .skillInstall(let host):
            return runSkillInstall(home: home, host: host)
        case .skillUninstall(let host):
            return runSkillUninstall(home: home, host: host)
        case .mcpStatus(let host):
            return runMcpStatus(home: home, host: host)
        case .mcpRegister(let host):
            return runMcpRegister(home: home, host: host)
        case .mcpUnregister(let host):
            return runMcpUnregister(home: home, host: host)
        default:
            return runViaAPI(command, home: home, preferCFPreferences: preferCFPreferences)
        }
    }

    // MARK: - AI 自配置本地执行（skill / mcp）

    private static func runSkillList(home: String, host: AgentSkillHostSelection) -> Int32 {
        let config = AgentCLIConnection.load(home: home, preferCFPreferences: false)
        let rows: [[String: Any]] = host.hosts.map { h in
            let installed = AgentOnboarding.isSkillInstalled(
                home: home, port: config.port, token: config.token ?? "", host: h)
            return ["host": h.rawValue, "path": AgentOnboarding.skillFilePath(home: home, host: h),
                    "installed": installed]
        }
        printJSON(["skills": rows])
        return AgentCLIExitCode.ok
    }

    private static func runSkillInstall(home: String, host: AgentSkillHostSelection) -> Int32 {
        let config = AgentCLIConnection.load(home: home, preferCFPreferences: false)
        let rows: [[String: Any]] = host.hosts.map { h in
            let r = AgentOnboarding.installSkill(
                home: home, port: config.port, token: config.token ?? "", host: h)
            return ["host": h.rawValue, "ok": r.ok, "changed": r.changed, "message": r.message]
        }
        let ok = rows.allSatisfy { ($0["ok"] as? Bool) == true }
        printJSON(["results": rows])
        return ok ? AgentCLIExitCode.ok : AgentCLIExitCode.operationFailed
    }

    private static func runSkillUninstall(home: String, host: AgentSkillHostSelection) -> Int32 {
        let rows: [[String: Any]] = host.hosts.map { h in
            let r = AgentOnboarding.uninstallSkill(home: home, host: h)
            return ["host": h.rawValue, "ok": r.ok, "changed": r.changed, "message": r.message]
        }
        let ok = rows.allSatisfy { ($0["ok"] as? Bool) == true }
        printJSON(["results": rows])
        return ok ? AgentCLIExitCode.ok : AgentCLIExitCode.operationFailed
    }

    private static func runMcpStatus(home: String, host: AgentSkillHostSelection) -> Int32 {
        let rows: [[String: Any]] = host.hosts.map { h in
            let mcpHost: MCPRegistration.Host = (h == .claude) ? .claudeCode : .codex
            return ["host": h.rawValue, "registered": MCPRegistration.status(mcpHost, home: home)]
        }
        printJSON(["mcp": rows])
        return AgentCLIExitCode.ok
    }

    private static func runMcpRegister(home: String, host: AgentSkillHostSelection) -> Int32 {
        let rows: [[String: Any]] = host.hosts.map { h in
            let mcpHost: MCPRegistration.Host = (h == .claude) ? .claudeCode : .codex
            let r = MCPRegistration.register(mcpHost, home: home)
            return ["host": h.rawValue, "ok": r.ok, "changed": r.changed, "message": r.message]
        }
        let ok = rows.allSatisfy { ($0["ok"] as? Bool) == true }
        printJSON(["results": rows])
        return ok ? AgentCLIExitCode.ok : AgentCLIExitCode.operationFailed
    }

    private static func runMcpUnregister(home: String, host: AgentSkillHostSelection) -> Int32 {
        let rows: [[String: Any]] = host.hosts.map { h in
            let mcpHost: MCPRegistration.Host = (h == .claude) ? .claudeCode : .codex
            let r = MCPRegistration.unregister(mcpHost, home: home)
            return ["host": h.rawValue, "ok": r.ok, "changed": r.changed, "message": r.message]
        }
        let ok = rows.allSatisfy { ($0["ok"] as? Bool) == true }
        printJSON(["results": rows])
        return ok ? AgentCLIExitCode.ok : AgentCLIExitCode.operationFailed
    }

    // 本地直读：CG 窗口列表（免 AX、免 App 在跑）。默认只给「人眼可见」的
    // 常规窗口（onScreen + 最短边 ≥80px，滤掉输入法候选条/服务浮层类噪声），
    // --all 看全量——agent 感知的默认口径应是「屏幕上真正存在的窗」。
    private static func runWindowsList(includeAll: Bool) -> Int32 {
        let rows = windowsListRows(entries: cgWindowListAll(), includeAll: includeAll)
        printJSON(["count": rows.count, "windows": rows])
        return AgentCLIExitCode.ok
    }

    /// B357：窗口行整形提为纯函数（层过滤 + 可见性/尺寸门槛 + 字段拼装），
    /// 与 `runWindowsList` 逐行等价；Runner 用伪造 CGWindowEntry 直测各过滤臂，
    /// 零真实 CG 枚举。
    static func windowsListRows(entries: [CGWindowEntry], includeAll: Bool) -> [[String: Any]] {
        let filtered = entries.filter { $0.layer == 0 }.filter { e in
            guard !includeAll else { return true }
            guard e.isOnScreen, let b = e.bounds else { return false }
            return b.width >= 80 && b.height >= 80
        }
        return filtered.map { e in
            var d: [String: Any] = ["windowId": e.windowID, "pid": e.ownerPID, "isOnScreen": e.isOnScreen]
            if let app = e.ownerName { d["app"] = app }
            if let title = e.name { d["title"] = title }
            if let b = e.bounds {
                d["x"] = b.origin.x; d["y"] = b.origin.y
                d["width"] = b.width; d["height"] = b.height
            }
            return d
        }
    }

    /// B384：主题目录是 @MainActor（NSFontManager/UserDefaults 主线程约束），
    /// CLI 主线程即 App 主线程——直接在 main 上执行；非主线程调用时同步派发
    /// （只读命令、毫秒级，不持锁等待）。
    private static func runBubbleThemeListOnMain(home: String) -> Int32 {
        if Thread.isMainThread {
            return MainActor.assumeIsolated { runBubbleThemeList(home: home) }
        }
        var code: Int32 = AgentCLIExitCode.operationFailed
        DispatchQueue.main.sync {
            code = MainActor.assumeIsolated { runBubbleThemeList(home: home) }
        }
        return code
    }

    // 本地直读：气泡主题清单（内置 6 套 + 用户文件解析结果；免 App 在跑）。
    // 与 App 内目录同源（InputBubbleThemeCatalog），解析失败按空集回报并附告警，
    // 便于 AI 自检刚写的 JSON 是否合法。
    @MainActor
    private static func runBubbleThemeList(home: String) -> Int32 {
        // 第四十八轮 T1 修复：文件缺失 → 空集零告警（旧实现 Data() 喂解析器误报非法 JSON）
        let result = InputBubbleThemeCatalog.parseUserThemesFile(home: home)
        var rows: [[String: Any]] = InputBubbleThemeCatalog.builtins.map {
            ["id": $0.id, "name": $0.name, "builtin": true]
        }
        for id in result.themes.keys.sorted() {
            guard let theme = result.themes[id] else { continue }
            rows.append(["id": theme.id, "name": theme.name, "builtin": false,
                         "parent": theme.baseID])
        }
        var payload: [String: Any] = ["count": rows.count, "themes": rows]
        if !result.warnings.isEmpty { payload["warnings"] = result.warnings }
        printJSON(payload)
        return AgentCLIExitCode.ok
    }

    /// B385：版式样式清单（与主题同款主线程同步派发）。
    private static func runBubbleStyleListOnMain(home: String) -> Int32 {
        if Thread.isMainThread {
            return MainActor.assumeIsolated { runBubbleStyleList(home: home) }
        }
        var code: Int32 = AgentCLIExitCode.operationFailed
        DispatchQueue.main.sync {
            code = MainActor.assumeIsolated { runBubbleStyleList(home: home) }
        }
        return code
    }

    @MainActor
    private static func runBubbleStyleList(home: String) -> Int32 {
        // 第四十八轮 T1 修复：同主题侧（缺失文件零告警）
        let result = InputBubbleStyleCatalog.parseUserStylesFile(home: home)
        var rows: [[String: Any]] = InputBubbleStyleCatalog.builtins.map {
            ["id": $0.id, "name": $0.name, "builtin": true]
        }
        for id in result.styles.keys.sorted() {
            guard let style = result.styles[id] else { continue }
            rows.append(["id": style.id, "name": style.name, "builtin": false,
                         "parent": style.baseID])
        }
        var payload: [String: Any] = ["count": rows.count, "styles": rows]
        if !result.warnings.isEmpty { payload["warnings"] = result.warnings }
        printJSON(payload)
        return AgentCLIExitCode.ok
    }

    // 本地直读：session-activity.json（App 侧持久化的会话活动快照）。
    private static func runSessionsList(home: String) -> Int32 {
        let path = (home as NSString).appendingPathComponent(".vibefocus/session-activity.json")
        let activities: [String: SessionActivity]
        if let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
           let parsed = SessionActivityTracker.parseActivities(data: data) {
            activities = parsed
        } else {
            activities = [:]
        }
        let df = ISO8601DateFormatter()
        let rows: [[String: Any]] = activities.map { sessionID, activity in
            [
                "sessionId": sessionID,
                "lastEvent": activity.lastEvent.rawValue,
                "lastAt": df.string(from: activity.at)
            ]
        }
        printJSON(["count": rows.count, "sessions": rows])
        return AgentCLIExitCode.ok
    }

    // 转发通道：curl → 127.0.0.1:<port>/api/v1/*（token header）。
    private static func runViaAPI(_ command: AgentCLICommand, home: String, preferCFPreferences: Bool = true) -> Int32 {
        guard let endpoint = command.apiEndpoint else {
            FileHandle.standardError.write(Data("internal: no endpoint for command\n".utf8))
            return AgentCLIExitCode.usage
        }
        let config = AgentCLIConnection.load(home: home, preferCFPreferences: preferCFPreferences)
        var curlArgs = [
            "-s", "--max-time", "30",
            "-X", endpoint.method,
            "-H", "X-VibeFocus-Token: \(config.token ?? "")",
            "-w", "\n%{http_code}"
        ]
        let bodyData = command.apiBody.isEmpty
            ? nil
            : (try? JSONSerialization.data(withJSONObject: command.apiBody))
        if let bodyData, let body = String(data: bodyData, encoding: .utf8) {
            curlArgs += ["-H", "Content-Type: application/json", "-d", body]
        }
        curlArgs.append("http://127.0.0.1:\(config.port)\(endpoint.path)")

        let result = ShellRunner.run(executable: "/usr/bin/curl", arguments: curlArgs, timeout: 35)
        guard let result else {
            FileHandle.standardError.write(Data("VibeFocus app 不可达（未在运行？）\n".utf8))
            return AgentCLIExitCode.appUnreachable
        }
        // curl -w 把状态码追加在最后一行；分离 JSON 体与状态码。
        let output = result.stdout
        var jsonPart = output
        var statusPart = ""
        if let lastNewline = output.lastIndex(of: "\n") {
            statusPart = String(output[output.index(after: lastNewline)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            jsonPart = String(output[..<lastNewline])
        }
        let httpStatus = Int(statusPart) ?? (result.exitCode == 0 ? 500 : 0)
        if !jsonPart.isEmpty { print(jsonPart) }
        if result.exitCode != 0 {
            FileHandle.standardError.write(Data("VibeFocus app 不可达（curl exit \(result.exitCode)）\n".utf8))
            return AgentCLIExitCode.appUnreachable
        }
        let code = AgentCLIExitCode.resolve(transportFailed: false, httpStatus: httpStatus)
        if code != AgentCLIExitCode.ok, jsonPart.isEmpty {
            FileHandle.standardError.write(Data("HTTP \(httpStatus)\n".utf8))
        }
        return code
    }

    private static func printJSON(_ object: [String: Any]) {
        if let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
           let s = String(data: data, encoding: .utf8) {
            print(s)
        }
    }
}
