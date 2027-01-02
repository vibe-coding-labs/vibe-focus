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
        // T4：主题/样式自建·校验·导出（纯本地，不依赖 App）
        case .bubbleThemeTemplate:
            return runOnMain { runBubbleTemplate(kind: .theme) }
        case .bubbleStyleTemplate:
            return runOnMain { runBubbleTemplate(kind: .style) }
        case .bubbleThemeValidate(let file, let stdin):
            return runOnMain { runBubbleValidate(kind: .theme, file: file, stdin: stdin, home: home) }
        case .bubbleStyleValidate(let file, let stdin):
            return runOnMain { runBubbleValidate(kind: .style, file: file, stdin: stdin, home: home) }
        case .bubbleThemeExport(let id, let file, let stdin):
            return runOnMain { runBubbleExport(kind: .theme, id: id, file: file, stdin: stdin, home: home) }
        case .bubbleThemeReport(let id, let file, let stdin):
            return runOnMain { runBubbleExport(kind: .theme, id: id, file: file, stdin: stdin, home: home, report: true) }
        case .bubbleStyleExport(let id, let file, let stdin):
            return runOnMain { runBubbleExport(kind: .style, id: id, file: file, stdin: stdin, home: home) }
        case .bubbleThemeCreate(let id, let name, let from, let sets, let file, let stdin):
            return runOnMain {
                runBubbleCreate(kind: .theme, id: id, name: name, from: from,
                                sets: sets, file: file, stdin: stdin, home: home)
            }
        case .bubbleStyleCreate(let id, let name, let from, let sets, let file, let stdin):
            return runOnMain {
                runBubbleCreate(kind: .style, id: id, name: name, from: from,
                                sets: sets, file: file, stdin: stdin, home: home)
            }
        // T4：--remote 远程转发——list 直接走 runViaAPI；validate/export/report/create 先读
        // --file/--stdin 注入 record 再 POST，App 在跑时与 MCP/HTTP 三通道共用 AgentBubbleApi。
        case .remoteBubbleThemeList:
            return runViaAPI(.remoteBubbleThemeList, home: home, preferCFPreferences: preferCFPreferences)
        case .remoteBubbleStyleList:
            return runViaAPI(.remoteBubbleStyleList, home: home, preferCFPreferences: preferCFPreferences)
        case .remoteBubbleThemeTemplate:
            return runViaAPI(.remoteBubbleThemeTemplate, home: home, preferCFPreferences: preferCFPreferences)
        case .remoteBubbleStyleTemplate:
            return runViaAPI(.remoteBubbleStyleTemplate, home: home, preferCFPreferences: preferCFPreferences)
        case .remoteBubbleThemeValidate(let file, let stdin):
            return runRemoteBubble(.remoteBubbleThemeValidate(file: file, stdin: stdin),
                                   kind: .theme, mode: .document, file: file, stdin: stdin,
                                   home: home, preferCFPreferences: preferCFPreferences)
        case .remoteBubbleStyleValidate(let file, let stdin):
            return runRemoteBubble(.remoteBubbleStyleValidate(file: file, stdin: stdin),
                                   kind: .style, mode: .document, file: file, stdin: stdin,
                                   home: home, preferCFPreferences: preferCFPreferences)
        case .remoteBubbleThemeExport(let id, let file, let stdin):
            return runRemoteBubble(.remoteBubbleThemeExport(id: id, file: file, stdin: stdin),
                                   kind: .theme, mode: .entry, file: file, stdin: stdin,
                                   home: home, preferCFPreferences: preferCFPreferences)
        case .remoteBubbleThemeReport(let id, let file, let stdin):
            return runRemoteBubble(.remoteBubbleThemeReport(id: id, file: file, stdin: stdin),
                                   kind: .theme, mode: .entry, file: file, stdin: stdin,
                                   home: home, preferCFPreferences: preferCFPreferences)
        case .remoteBubbleStyleExport(let id, let file, let stdin):
            return runRemoteBubble(.remoteBubbleStyleExport(id: id, file: file, stdin: stdin),
                                   kind: .style, mode: .entry, file: file, stdin: stdin,
                                   home: home, preferCFPreferences: preferCFPreferences)
        case .remoteBubbleThemeCreate(let id, let name, let from, let sets, let file, let stdin):
            return runRemoteBubble(.remoteBubbleThemeCreate(id: id, name: name, from: from, sets: sets,
                                                             file: file, stdin: stdin),
                                   kind: .theme, mode: .entry, file: file, stdin: stdin,
                                   home: home, preferCFPreferences: preferCFPreferences)
        case .remoteBubbleStyleCreate(let id, let name, let from, let sets, let file, let stdin):
            return runRemoteBubble(.remoteBubbleStyleCreate(id: id, name: name, from: from, sets: sets,
                                                             file: file, stdin: stdin),
                                   kind: .style, mode: .entry, file: file, stdin: stdin,
                                   home: home, preferCFPreferences: preferCFPreferences)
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

    // 本地直读：气泡主题清单（内置 10 套 + 用户文件解析结果；免 App 在跑）。
    // 与 App 内目录同源（InputBubbleThemeCatalog），解析失败按空集回报并附告警，
    // 便于 AI 自检刚写的 JSON 是否合法。
    @MainActor
    private static func runBubbleThemeList(home: String) -> Int32 {
        // 第四十八轮 T1 修复：文件缺失 → 空集零告警（旧实现 Data() 喂解析器误报非法 JSON）
        let result = InputBubbleThemeCatalog.parseUserThemesFile(home: home)
        var rows: [[String: Any]] = InputBubbleThemeCatalog.builtins.map {
            ["id": $0.id, "name": $0.name, "builtin": true,
             "quality": InputBubbleThemeContrast.qualityRow(for: $0)]
        }
        for id in result.themes.keys.sorted() {
            guard let theme = result.themes[id] else { continue }
            rows.append(["id": theme.id, "name": theme.name, "builtin": false,
                         "parent": theme.baseID,
                         "quality": InputBubbleThemeContrast.qualityRow(for: theme)])
        }
        var payload: [String: Any] = [
            "count": rows.count, "themes": rows,
            "fields": InputBubbleSpecFieldCatalog.themeFields,
            "spec": InputBubbleSpecReport.fieldSchema(kind: .theme)
        ]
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
        var payload: [String: Any] = [
            "count": rows.count, "styles": rows,
            "fields": InputBubbleSpecFieldCatalog.styleFields,
            "spec": InputBubbleSpecReport.fieldSchema(kind: .style)
        ]
        if !result.warnings.isEmpty { payload["warnings"] = result.warnings }
        printJSON(payload)
        return AgentCLIExitCode.ok
    }

    // MARK: - T4：主题 / 样式 自建 · 校验 · 导出（纯本地；不访问 App HTTP API）

    /// 本地命令统一主线程派发（与 runBubble*ListOnMain 同款：主线程直跑，否则 sync 到 main）。
    private static func runOnMain(_ body: @MainActor () -> Int32) -> Int32 {
        if Thread.isMainThread {
            return MainActor.assumeIsolated { body() }
        }
        var code: Int32 = AgentCLIExitCode.operationFailed
        DispatchQueue.main.sync {
            code = MainActor.assumeIsolated { body() }
        }
        return code
    }

    private static func specUserFilePath(kind: InputBubbleSpecAuthoring.Kind, home: String) -> String {
        kind == .theme
            ? InputBubbleThemeFiles.themesPath(home: home)
            : InputBubbleStyleFiles.stylesPath(home: home)
    }

    /// 统一失败输出：{ok:false, kind, path?, id?, errors, warnings, exitCode:6}。
    @MainActor
    private static func printBubbleFailure(
        kind: InputBubbleSpecAuthoring.Kind,
        messages: [String],
        warnings: [String] = [],
        path: String? = nil,
        id: String? = nil
    ) -> Int32 {
        var payload: [String: Any] = [
            "ok": false, "kind": kind.rawValue,
            "errors": messages, "warnings": warnings, "exitCode": 6
        ]
        if let path { payload["path"] = path }
        if let id { payload["id"] = id }
        printJSON(payload)
        return AgentCLIExitCode.operationFailed
    }

    /// bubble theme|style template：输出 exampleJSON()（直接可另存为 ~/.vibefocus/bubble-*.json）。
    @MainActor
    private static func runBubbleTemplate(kind: InputBubbleSpecAuthoring.Kind) -> Int32 {
        let raw = kind == .theme
            ? InputBubbleThemeCatalog.exampleJSON()
            : InputBubbleStyleCatalog.exampleJSON()
        if let data = raw.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            printJSON(obj)
        } else {
            print(raw)
        }
        return AgentCLIExitCode.ok
    }

    /// bubble theme|style validate [--file|--stdin|无参用户文件]。
    @MainActor
    private static func runBubbleValidate(
        kind: InputBubbleSpecAuthoring.Kind,
        file: String?,
        stdin: Bool,
        home: String
    ) -> Int32 {
        let userPath = specUserFilePath(kind: kind, home: home)
        var source = "user"
        var pathShown: String? = userPath
        var data: Data
        if stdin {
            source = "stdin"
            pathShown = nil
            data = FileHandle.standardInput.readDataToEndOfFile()
        } else if let file {
            source = "file"
            let expanded = (file as NSString).expandingTildeInPath
            pathShown = expanded
            guard FileManager.default.fileExists(atPath: expanded) else {
                return printValidateFailure(kind: kind, source: source, path: expanded,
                                            message: "文件不存在（\(expanded)）")
            }
            do {
                data = try Data(contentsOf: URL(fileURLWithPath: expanded))
            } catch {
                return printValidateFailure(kind: kind, source: source, path: expanded,
                                            message: "文件无法读取（\(expanded)）：\(error.localizedDescription)")
            }
        } else {
            guard FileManager.default.fileExists(atPath: userPath) else {
                // 用户文件不存在：空集、ok、零告警（与 list 缺失口径一致）
                var payload: [String: Any] = [
                    "ok": true, "kind": kind.rawValue, "source": source, "path": userPath,
                    "count": 0, "entries": [String](), "errors": [String](),
                    "warnings": [String](), "exitCode": 0
                ]
                payload["ok"] = true
                printJSON(payload)
                return AgentCLIExitCode.ok
            }
            do {
                data = try Data(contentsOf: URL(fileURLWithPath: userPath))
            } catch {
                return printValidateFailure(kind: kind, source: source, path: userPath,
                                            message: "文件无法读取（\(userPath)）：\(error.localizedDescription)")
            }
        }
        let rawWarnings: [String]
        let ids: [String]
        var themeAudits: [[String: Any]] = []
        var contrastWarnings: [String] = []
        if kind == .theme {
            let result = InputBubbleThemeCatalog.parseUserThemes(data: data, home: home)
            rawWarnings = result.warnings
            ids = result.themes.keys.sorted()
            themeAudits = InputBubbleThemeContrast.auditAll(Array(result.themes.values))
            contrastWarnings = themeAudits.flatMap { InputBubbleThemeContrast.lowContrastWarnings(for: $0) }
        } else {
            let result = InputBubbleStyleCatalog.parseUserStyles(data: data)
            rawWarnings = result.warnings
            ids = result.styles.keys.sorted()
        }
        let split = InputBubbleSpecAuthoring.classify(kind: kind, warnings: rawWarnings + contrastWarnings)
        let code = split.errors.isEmpty ? AgentCLIExitCode.ok : AgentCLIExitCode.operationFailed
        var payload: [String: Any] = [
            "ok": split.errors.isEmpty, "kind": kind.rawValue, "source": source,
            "count": ids.count, "entries": ids,
            "errors": split.errors, "warnings": split.warnings, "exitCode": Int(code)
        ]
        if kind == .theme {
            payload["contrast"] = themeAudits
            payload["contrastWarnings"] = contrastWarnings
        }
        if let pathShown { payload["path"] = pathShown }
        printJSON(payload)
        return code
    }

    @MainActor
    private static func printValidateFailure(
        kind: InputBubbleSpecAuthoring.Kind,
        source: String,
        path: String?,
        message: String
    ) -> Int32 {
        var payload: [String: Any] = [
            "ok": false, "kind": kind.rawValue, "source": source,
            "count": 0, "entries": [String](), "errors": [message],
            "warnings": [String](), "exitCode": 6
        ]
        if let path { payload["path"] = path }
        printJSON(payload)
        return AgentCLIExitCode.operationFailed
    }

    /// bubble theme|style export [--id <id>] [--file|--stdin]。
    @MainActor
    private static func runBubbleExport(
        kind: InputBubbleSpecAuthoring.Kind,
        id: String?,
        file: String?,
        stdin: Bool,
        home: String,
        report: Bool = false
    ) -> Int32 {
        let homeWarningsRaw: [String]
        if kind == .theme {
            homeWarningsRaw = InputBubbleThemeCatalog.reloadUserThemes(home: home)
        } else {
            homeWarningsRaw = InputBubbleStyleCatalog.reloadUserStyles(home: home)
        }
        var rawWarnings = homeWarningsRaw
        var extraWarnings: [String] = []
        var resolvedOverride: Any?
        var effectiveOverride: Any?
        if stdin || file != nil {
            let data: Data
            if stdin {
                data = FileHandle.standardInput.readDataToEndOfFile()
            } else if let file {
                let expanded = (file as NSString).expandingTildeInPath
                guard FileManager.default.fileExists(atPath: expanded) else {
                    return printBubbleFailure(kind: kind, messages: ["文件不存在（\(expanded)）"])
                }
                do {
                    data = try Data(contentsOf: URL(fileURLWithPath: expanded))
                } catch {
                    return printBubbleFailure(kind: kind,
                                              messages: ["文件无法读取（\(expanded)）：\(error.localizedDescription)"])
                }
            } else {
                data = Data()
            }
            let parsed = InputBubbleSpecAuthoring.parseEntryObject(kind: kind, data: data)
            guard let entry = parsed.object else {
                return printBubbleFailure(kind: kind, messages: [parsed.error ?? "条目无法解析"])
            }
            let userPath = specUserFilePath(kind: kind, home: home)
            var existing: Data?
            if FileManager.default.fileExists(atPath: userPath) {
                existing = try? Data(contentsOf: URL(fileURLWithPath: userPath))
            }
            let merged = InputBubbleSpecAuthoring.mergeIntoFile(
                existingData: existing, topKey: InputBubbleSpecAuthoring.topKey(kind), entry: entry)
            guard let mergedData = merged.data else {
                return printBubbleFailure(kind: kind, messages: merged.errors)
            }
            let entryID = (entry["id"] as? String) ?? id ?? ""
            if kind == .theme {
                let r = InputBubbleThemeCatalog.parseUserThemes(data: mergedData, home: home)
                rawWarnings = r.warnings
                if let spec = r.themes[entryID] {
                    resolvedOverride = InputBubbleSpecReport.themeEntry(spec, home: home, rawData: mergedData)
                }
            } else {
                let r = InputBubbleStyleCatalog.parseUserStyles(data: mergedData)
                rawWarnings = r.warnings
                if let spec = r.styles[entryID] {
                    let obj = InputBubbleSpecReport.styleEntry(spec)
                    resolvedOverride = obj
                    effectiveOverride = obj
                }
            }
        } else if let id {
            let exists: Bool
            if kind == .theme {
                exists = InputBubbleThemeCatalog.builtinsByID[id] != nil
                    || InputBubbleThemeCatalog.userThemes[id] != nil
            } else {
                exists = InputBubbleStyleCatalog.builtinsByID[id] != nil
                    || InputBubbleStyleCatalog.userStyles[id] != nil
            }
            if !exists {
                extraWarnings.append("id（\(id)）不存在，回落默认\(kind == .theme ? "主题" : "样式")")
            }
        }
        var mergedWarnings = rawWarnings + extraWarnings
        var presetContrast: [String: Any]?
        if kind == .theme {
            // 对比度审计：resolve 出有效主题（--file/--stdin 的已解析条目，或 --id / 当前生效），
            // 算 contrast 段；低对比走结构化软 warnings（不阻止 exitCode 仍 0）。
            let entry: [String: Any]?
            if let resolvedOverride = resolvedOverride as? [String: Any] {
                entry = resolvedOverride
            } else {
                let theme = InputBubbleThemeCatalog.activeTheme(id: id ?? InputBubblePreferences.themeID)
                entry = InputBubbleSpecReport.themeEntry(theme, home: home)
            }
            if let entry, let contrast = InputBubbleThemeContrast.audit(themeEntry: entry) {
                presetContrast = contrast
                mergedWarnings.append(contentsOf: InputBubbleThemeContrast.lowContrastWarnings(for: contrast))
            }
        }
        let split = InputBubbleSpecAuthoring.classify(kind: kind, warnings: mergedWarnings)
        var payload = InputBubbleSpecReport.exportPayload(
            kind: kind, home: home, id: id,
            resolvedOverride: resolvedOverride, effectiveOverride: effectiveOverride,
            warnings: split.warnings, errors: split.errors)
        if report {
            payload["report"] = true
            if kind == .theme {
                if let presetContrast {
                    payload["contrast"] = presetContrast
                } else if payload["contrast"] == nil {
                    payload["contrast"] = [String: Any]()
                }
            } else {
                payload["notice"] = "bubble style report 仅支持 theme；样式无颜色对比度审计"
            }
        }
        printJSON(payload)
        return split.errors.isEmpty ? AgentCLIExitCode.ok : AgentCLIExitCode.operationFailed
    }

    /// bubble theme|style create [--id] [--name] [--from] [--set]... [--file|--stdin]。
    @MainActor
    private static func runBubbleCreate(
        kind: InputBubbleSpecAuthoring.Kind,
        id: String?,
        name: String?,
        from: String?,
        sets: [String],
        file: String?,
        stdin: Bool,
        home: String
    ) -> Int32 {
        var baseObject: [String: Any]?
        if stdin || file != nil {
            let data: Data
            if stdin {
                data = FileHandle.standardInput.readDataToEndOfFile()
            } else if let file {
                let expanded = (file as NSString).expandingTildeInPath
                guard FileManager.default.fileExists(atPath: expanded) else {
                    return printBubbleFailure(kind: kind, messages: ["文件不存在（\(expanded)）"])
                }
                do {
                    data = try Data(contentsOf: URL(fileURLWithPath: expanded))
                } catch {
                    return printBubbleFailure(kind: kind,
                                              messages: ["文件无法读取（\(expanded)）：\(error.localizedDescription)"])
                }
            } else {
                data = Data()
            }
            let parsed = InputBubbleSpecAuthoring.parseEntryObject(kind: kind, data: data)
            guard let object = parsed.object else {
                return printBubbleFailure(kind: kind, messages: [parsed.error ?? "条目无法解析"])
            }
            baseObject = object
        }
        let rawID: String
        if let id {
            rawID = id
        } else if let baseID = baseObject?["id"] as? String {
            rawID = baseID
        } else {
            rawID = ""
        }
        let trimmedID = rawID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty else {
            return printBubbleFailure(kind: kind, messages: ["缺少 id（用 --id 指定，或在 --file/--stdin 条目内写 id）"])
        }
        let built = InputBubbleSpecAuthoring.buildDocument(
            kind: kind, id: trimmedID, name: name, from: from, sets: sets,
            baseObject: baseObject, home: home)
        if !built.errors.isEmpty {
            return printBubbleFailure(kind: kind, messages: built.errors, warnings: built.warnings, id: trimmedID)
        }
        let path = specUserFilePath(kind: kind, home: home)
        let fm = FileManager.default
        var existing: Data?
        if fm.fileExists(atPath: path) {
            do {
                existing = try Data(contentsOf: URL(fileURLWithPath: path))
            } catch {
                return printBubbleFailure(kind: kind,
                                          messages: ["用户文件无法读取（\(path)）：\(error.localizedDescription)"],
                                          path: path, id: trimmedID)
            }
        }
        let topKey = InputBubbleSpecAuthoring.topKey(kind)
        let action = existingEntryExists(existingData: existing, topKey: topKey, id: trimmedID)
            ? "updated" : "created"
        let merged = InputBubbleSpecAuthoring.mergeIntoFile(
            existingData: existing, topKey: topKey, entry: built.object)
        guard let mergedData = merged.data else {
            return printBubbleFailure(kind: kind, messages: merged.errors, path: path, id: trimmedID)
        }
        var rawWarnings: [String]
        var resolved: Any = NSNull()
        if kind == .theme {
            let r = InputBubbleThemeCatalog.parseUserThemes(data: mergedData, home: home)
            rawWarnings = r.warnings
            if let spec = r.themes[trimmedID] {
                resolved = InputBubbleSpecReport.themeEntry(spec, home: home, rawData: mergedData)
            }
        } else {
            let r = InputBubbleStyleCatalog.parseUserStyles(data: mergedData)
            rawWarnings = r.warnings
            if let spec = r.styles[trimmedID] {
                resolved = InputBubbleSpecReport.styleEntry(spec)
            }
        }
        let split = InputBubbleSpecAuthoring.classify(kind: kind, warnings: built.warnings + rawWarnings)
        if !split.errors.isEmpty {
            var payload: [String: Any] = [
                "ok": false, "kind": kind.rawValue, "path": path, "id": trimmedID,
                "errors": split.errors, "warnings": split.warnings, "exitCode": 6
            ]
            payload["resolved"] = NSNull()
            printJSON(payload)
            return AgentCLIExitCode.operationFailed
        }
        if let writeError = atomicWriteUserFile(data: mergedData, to: path) {
            return printBubbleFailure(kind: kind, messages: [writeError], path: path, id: trimmedID)
        }
        if kind == .theme {
            _ = InputBubbleThemeCatalog.reloadUserThemes(home: home)
        } else {
            _ = InputBubbleStyleCatalog.reloadUserStyles(home: home)
        }
        printJSON([
            "ok": true, "kind": kind.rawValue, "path": path, "id": trimmedID,
            "action": action, "resolved": resolved,
            "warnings": split.warnings, "errors": [String](), "exitCode": 0
        ] as [String: Any])
        return AgentCLIExitCode.ok
    }

    private static func existingEntryExists(existingData: Data?, topKey: String, id: String) -> Bool {
        guard let existingData,
              let raw = try? JSONSerialization.jsonObject(with: existingData) else { return false }
        let list: [Any]
        if let dict = raw as? [String: Any] {
            list = dict[topKey] as? [Any] ?? []
        } else if let arr = raw as? [Any] {
            list = arr
        } else {
            return false
        }
        return list.contains { ($0 as? [String: Any])?["id"] as? String == id }
    }

    /// 原子写用户文件：同目录临时文件（0600）→ replaceItemAt，失败回退 POSIX rename；最终 0600 复核。
    private static func atomicWriteUserFile(data: Data, to path: String) -> String? {
        let fm = FileManager.default
        let dir = (path as NSString).deletingLastPathComponent
        do {
            try fm.createDirectory(atPath: dir, withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
        } catch {
            return "无法创建目录（\(dir)）：\(error.localizedDescription)"
        }
        let tmpPath = path + ".tmp.\(ProcessInfo.processInfo.processIdentifier).\(UUID().uuidString)"
        guard fm.createFile(atPath: tmpPath, contents: data,
                            attributes: [.posixPermissions: 0o600]) else {
            return "无法写入临时文件（\(tmpPath)）"
        }
        // Linux swift-corelibs 的 replaceItemAt 已知会先删目的文件再报错（连同 rename 回滚后
        // 还会把旧内容写回 tmp），故 Linux 直接走 POSIX rename（同目录、同文件系统，原子覆盖）。
        #if os(Linux)
        if rename(tmpPath, path) != 0 {
            try? fm.removeItem(atPath: tmpPath)
            return "原子替换失败（\(path)）：\(String(cString: strerror(errno)))"
        }
        #else
        do {
            _ = try fm.replaceItemAt(URL(fileURLWithPath: path), withItemAt: URL(fileURLWithPath: tmpPath))
        } catch {
            if rename(tmpPath, path) != 0 {
                try? fm.removeItem(atPath: tmpPath)
                return "原子替换失败（\(path)）：\(error.localizedDescription)"
            }
        }
        #endif
        do {
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        } catch {
            return "设置文件权限 0600 失败（\(path)）：\(error.localizedDescription)"
        }
        return nil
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

    // MARK: - T4：--remote 远程转发（--file/--stdin 读成本地 JSON 注入 record 进 POST body）

    private enum RemoteRecordMode { case document, entry }

    /// 读 --file/--stdin（展开 ~；缺失/不可读与本地命令同款结构化失败退 6 且不发请求），
    /// 解析成 record 写入 body：document=validate 任意 JSON 文档（对象或数组）；
    /// entry=export/report/create 单条目对象（parseEntryObject）。无 file/stdin 时 body 原样。
    private static func runRemoteBubble(
        _ command: AgentCLICommand,
        kind: InputBubbleSpecAuthoring.Kind,
        mode: RemoteRecordMode,
        file: String?,
        stdin: Bool,
        home: String,
        preferCFPreferences: Bool
    ) -> Int32 {
        var body = command.apiBody
        if file != nil || stdin {
            let data: Data
            if stdin {
                data = FileHandle.standardInput.readDataToEndOfFile()
            } else if let file {
                let expanded = (file as NSString).expandingTildeInPath
                guard FileManager.default.fileExists(atPath: expanded) else {
                    return runOnMain { printBubbleFailure(kind: kind, messages: ["文件不存在（\(expanded)）"]) }
                }
                do {
                    data = try Data(contentsOf: URL(fileURLWithPath: expanded))
                } catch {
                    return runOnMain {
                        printBubbleFailure(kind: kind,
                                           messages: ["文件无法读取（\(expanded)）：\(error.localizedDescription)"])
                    }
                }
            } else {
                data = Data()
            }
            switch mode {
            case .document:
                guard let raw = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
                    return runOnMain {
                        printBubbleFailure(kind: kind,
                                           messages: ["\(InputBubbleSpecAuthoring.fileName(kind)) 输入不是合法 JSON"])
                    }
                }
                guard raw is [String: Any] || raw is [Any] else {
                    return runOnMain {
                        printBubbleFailure(kind: kind, messages: ["输入 JSON 顶层必须是对象或数组"])
                    }
                }
                body["record"] = raw
            case .entry:
                let parsed = InputBubbleSpecAuthoring.parseEntryObject(kind: kind, data: data)
                guard let entry = parsed.object else {
                    return runOnMain {
                        printBubbleFailure(kind: kind, messages: [parsed.error ?? "条目无法解析"])
                    }
                }
                body["record"] = entry
            }
        }
        return runViaAPI(command, body: body, home: home, preferCFPreferences: preferCFPreferences)
    }

    // 转发通道：curl → 127.0.0.1:<port>/api/v1/*（token header）。
    private static func runViaAPI(_ command: AgentCLICommand, home: String, preferCFPreferences: Bool = true) -> Int32 {
        runViaAPI(command, body: command.apiBody, home: home, preferCFPreferences: preferCFPreferences)
    }

    private static func runViaAPI(_ command: AgentCLICommand, body: [String: Any], home: String, preferCFPreferences: Bool = true) -> Int32 {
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
        let bodyData = body.isEmpty
            ? nil
            : (try? JSONSerialization.data(withJSONObject: body))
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
