import Foundation
import ApplicationServices

// Agent CLI（design-agent-access.md 通道①）：同一二进制的即退式子命令面。
// 读类（status/windows/sessions）本地直读（CG 窗口列表 + session-activity.json，
// 不依赖 App 在跑——agent 排障场景的健壮性来源）；snapshots 列表与全部写类
// 转发常驻 App 的 /api/v1/*（写操作必须在 App 进程内走完整管线：回滚/收敛/审计）。
// 传输用 curl 子进程（与 hook-forwarder.sh 同款通道，无并发框架负担）。
// 退出码契约：0 成功 / 2 用法错 / 3 App 不可达 / 4 token 无效 / 5 授权门拒绝 / 6 操作失败。

// MARK: - 命令模型

public enum AgentCLICommand: Equatable, Sendable {
    case status
    case windowsList(includeAll: Bool)
    case sessionsList
    case snapshotsList
    case moveMain(windowID: UInt32)
    case float(windowID: UInt32, on: Bool)
    case focus(windowID: UInt32)
    case layout(preset: String)
    case notify(text: String, title: String?)
    case spaceSwitch(space: Int)
    case gridCreate(rows: Int?, cols: Int?)
    case snapshotCapture(name: String?)
    case snapshotRestore(id: String?)
    case settingsGet
    case settingsSet(key: String, value: String)
    /// B384：气泡主题命令（读类本地直读、写类转发 App）
    case bubbleThemeList
    case bubbleThemeSet(id: String)
    /// B385：气泡版式样式命令（与主题对称）
    case bubbleStyleList
    case bubbleStyleSet(id: String)
    /// T4：气泡主题/样式自建·校验·导出（纯本地；不访问 App HTTP API）；
    /// template/validate/export/report/create 另有 `--remote` 远程转发变体。
    case bubbleThemeTemplate
    case bubbleThemeValidate(file: String?, stdin: Bool)
    case bubbleThemeExport(id: String?, file: String?, stdin: Bool)
    case bubbleThemeReport(id: String?, file: String?, stdin: Bool)
    case bubbleThemeCreate(id: String?, name: String?, from: String?, sets: [String], file: String?, stdin: Bool)
    case bubbleStyleTemplate
    case bubbleStyleValidate(file: String?, stdin: Bool)
    case bubbleStyleExport(id: String?, file: String?, stdin: Bool)
    case bubbleStyleCreate(id: String?, name: String?, from: String?, sets: [String], file: String?, stdin: Bool)
    /// T4：气泡主题/样式远程转发命令（`--remote`；经 App HTTP API /api/v1/bubble/*）
    case remoteBubbleThemeList
    case remoteBubbleStyleList
    case remoteBubbleThemeTemplate
    case remoteBubbleStyleTemplate
    case remoteBubbleThemeValidate(file: String?, stdin: Bool)
    case remoteBubbleStyleValidate(file: String?, stdin: Bool)
    case remoteBubbleThemeExport(id: String?, file: String?, stdin: Bool)
    case remoteBubbleThemeReport(id: String?, file: String?, stdin: Bool)
    case remoteBubbleStyleExport(id: String?, file: String?, stdin: Bool)
    case remoteBubbleThemeCreate(id: String?, name: String?, from: String?, sets: [String], file: String?, stdin: Bool)
    case remoteBubbleStyleCreate(id: String?, name: String?, from: String?, sets: [String], file: String?, stdin: Bool)
    /// 第四十八轮 T2：AI 自配置命令（help / skill 安装与状态 / MCP 注册与状态）——全部本地执行
    case help
    case skillList(host: AgentSkillHostSelection)
    case skillInstall(host: AgentSkillHostSelection)
    case skillUninstall(host: AgentSkillHostSelection)
    case mcpStatus(host: AgentSkillHostSelection)
    case mcpRegister(host: AgentSkillHostSelection)
    case mcpUnregister(host: AgentSkillHostSelection)

    /// 转发 App 的 API 端点；nil = 本地直读命令。
    var apiEndpoint: AgentApiEndpoint? {
        switch self {
        case .status:
            return AgentApiEndpoint.all.first { $0.path.hasSuffix("/status") }
        case .snapshotsList:
            return AgentApiEndpoint.all.first { $0.path.hasSuffix("/snapshots") }
        case .moveMain:
            return AgentApiEndpoint.all.first { $0.path.hasSuffix("/windows/move-main") }
        case .float:
            return AgentApiEndpoint.all.first { $0.path.hasSuffix("/windows/float") }
        case .focus:
            return AgentApiEndpoint.all.first { $0.path.hasSuffix("/windows/focus") }
        case .layout:
            return AgentApiEndpoint.all.first { $0.path.hasSuffix("/windows/layout") }
        case .notify:
            return AgentApiEndpoint.all.first { $0.path.hasSuffix("/notify") }
        case .spaceSwitch:
            return AgentApiEndpoint.all.first { $0.path.hasSuffix("/space/switch") }
        case .gridCreate:
            return AgentApiEndpoint.all.first { $0.path.hasSuffix("/grid/create") }
        case .snapshotCapture:
            return AgentApiEndpoint.all.first { $0.path.hasSuffix("/snapshots/capture") }
        case .snapshotRestore:
            return AgentApiEndpoint.all.first { $0.path.hasSuffix("/snapshots/restore") }
        case .settingsGet:
            // /settings 同时有 GET+POST 两条——suffix-first 会恒匹配到 GET
            // （实测：CLI 改设置静默无效果），必须按方法精确定位。
            return AgentApiEndpoint.match(method: "GET", path: "/api/v1/settings")
        case .settingsSet:
            return AgentApiEndpoint.match(method: "POST", path: "/api/v1/settings")
        case .bubbleThemeList, .bubbleStyleList, .windowsList, .sessionsList,
             .help, .skillList, .skillInstall, .skillUninstall,
             .mcpStatus, .mcpRegister, .mcpUnregister,
             .bubbleThemeTemplate, .bubbleThemeValidate, .bubbleThemeExport, .bubbleThemeReport,
             .bubbleThemeCreate, .bubbleStyleTemplate, .bubbleStyleValidate, .bubbleStyleExport,
             .bubbleStyleCreate:
            return nil
        case .bubbleThemeSet, .bubbleStyleSet:
            return AgentApiEndpoint.match(method: "POST", path: "/api/v1/settings")
        case .remoteBubbleThemeList:
            return AgentApiEndpoint.match(method: "GET", path: "/api/v1/bubble/themes")
        case .remoteBubbleStyleList:
            return AgentApiEndpoint.match(method: "GET", path: "/api/v1/bubble/styles")
        case .remoteBubbleThemeTemplate:
            return AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/theme/template")
        case .remoteBubbleStyleTemplate:
            return AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/style/template")
        case .remoteBubbleThemeValidate:
            return AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/theme/validate")
        case .remoteBubbleStyleValidate:
            return AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/style/validate")
        case .remoteBubbleThemeExport, .remoteBubbleThemeReport:
            return AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/theme/export")
        case .remoteBubbleStyleExport:
            return AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/style/export")
        case .remoteBubbleThemeCreate:
            return AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/theme/create")
        case .remoteBubbleStyleCreate:
            return AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/style/create")
        }
    }

    /// 转发请求的 JSON body（GET 为空）。
    var apiBody: [String: Any] {
        switch self {
        case .moveMain(let id): return ["windowId": Int(id)]
        case .float(let id, let on): return ["windowId": Int(id), "on": on]
        case .focus(let id): return ["windowId": Int(id)]
        case .layout(let preset): return ["preset": preset]
        case .notify(let text, let title):
            var d: [String: Any] = ["text": text]
            if let title { d["title"] = title }
            return d
        case .spaceSwitch(let space): return ["space": space]
        case .gridCreate(let rows, let cols):
            var d: [String: Any] = [:]
            if let rows { d["rows"] = rows }
            if let cols { d["cols"] = cols }
            return d
        case .snapshotCapture(let name):
            return name.map { ["name": $0] } ?? [:]
        case .snapshotRestore(let id):
            return id.map { ["id": $0] } ?? [:]
        case .settingsSet(let key, let value):
            return ["key": key, "value": AgentCLIRouter.parseCLIValue(value)]
        case .bubbleThemeSet(let id):
            return ["key": "bubble.theme", "value": id]
        case .bubbleStyleSet(let id):
            return ["key": "bubble.style", "value": id]
        case .remoteBubbleThemeList, .remoteBubbleStyleList,
             .remoteBubbleThemeTemplate, .remoteBubbleStyleTemplate,
             .remoteBubbleThemeValidate, .remoteBubbleStyleValidate:
            // record 由 run 时读取 --file/--stdin 注入；无参数 validate 发空 body（App 侧校验用户文件）
            return [:]
        case .remoteBubbleThemeExport(let id, _, _):
            var d: [String: Any] = [:]
            if let id { d["id"] = id }
            return d
        case .remoteBubbleThemeReport(let id, _, _):
            var d: [String: Any] = ["report": true]
            if let id { d["id"] = id }
            return d
        case .remoteBubbleStyleExport(let id, _, _):
            var d: [String: Any] = [:]
            if let id { d["id"] = id }
            return d
        case .remoteBubbleThemeCreate(let id, let name, let from, let sets, _, _):
            var d: [String: Any] = [:]
            if let id { d["id"] = id }
            if let name { d["name"] = name }
            if let from { d["from"] = from }
            if !sets.isEmpty { d["sets"] = sets }
            return d
        case .remoteBubbleStyleCreate(let id, let name, let from, let sets, _, _):
            var d: [String: Any] = [:]
            if let id { d["id"] = id }
            if let name { d["name"] = name }
            if let from { d["from"] = from }
            if !sets.isEmpty { d["sets"] = sets }
            return d
        case .status, .windowsList, .sessionsList, .snapshotsList, .settingsGet,
             .bubbleThemeList, .bubbleStyleList, .help,
             .skillList, .skillInstall, .skillUninstall,
             .mcpStatus, .mcpRegister, .mcpUnregister,
             .bubbleThemeTemplate, .bubbleThemeValidate, .bubbleThemeExport, .bubbleThemeReport,
             .bubbleThemeCreate, .bubbleStyleTemplate, .bubbleStyleValidate, .bubbleStyleExport,
             .bubbleStyleCreate:
            return [:]
        }
    }
}
