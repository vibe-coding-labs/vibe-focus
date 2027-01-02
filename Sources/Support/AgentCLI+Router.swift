import Foundation

// MARK: - Agent CLI 参数解析（从 AgentCLI.swift 机械拆出，第四十七轮 T1，零行为变更）

// MARK: - 参数解析（纯函数，Runner 直测）

public enum AgentCLIParseOutcome: Equatable {
    /// 不是 CLI 调用形态 → App 正常启动。
    case notOurs
    case command(AgentCLICommand)
    /// 是 CLI 调用形态但语法错误 → 打印用法退 2。
    case invalid(String)
}

public enum AgentCLIRouter {
    public static let usage = """
    用法: VibeFocusHotkeys <命令> [参数]
      status                              App 与接入状态总览
      windows list [--all]                列出常规窗口（默认滤小窗，--all 全量；本地直读）
      windows move-main --id <N>          窗口拉回主屏
      windows float --id <N> --on|--off   浮动开/关（yabai）
      windows focus --id <N>              聚焦窗口
      windows layout --preset <名称>       前台窗口摆位（leftHalf/rightHalf/maximize/...）
      sessions list                       列出 live 会话与绑定（本地直读）
      snapshots list                      列出布局快照
      snapshots capture [--name <名>]      捕获当前布局
      snapshots restore [--id <ID>]       恢复快照（缺省=最近一份）
      grid create [--rows N] [--cols N]   创建终端网格（行列缺省=设置页当前值）
      notify --text <文本> [--title <题>]   向人发一条 macOS 通知
      space switch --space <N>            切到 yabai space N（1 起）
      settings get                        读取全部设置目录（含可写白名单）
      settings set --key K --value V      修改一项设置（需授权开关，白名单内）
      bubble theme list                   列出可用气泡主题（内置+自定义，本地直读）
      bubble theme set --id <主题 id>      切换气泡主题（需设置写授权）
      bubble style list                   列出可用版式样式（内置+自定义，本地直读）
      bubble style set --id <样式 id>      切换版式样式（需设置写授权）
      bubble theme|style template [--remote]  输出可照抄的完整模板 JSON（默认本地；--remote 走 App HTTP API）
      bubble theme|style validate [--remote] [--file <路径>|--stdin]   校验用户文件/输入（默认本地；--remote 走 App HTTP API）
      bubble theme|style export [--remote] [--id <id>] [--file <路径>|--stdin]  导出 token 清单与解析结果（默认本地）
      bubble theme report [--remote] [--id <id>] [--file <路径>|--stdin]  对比度审计报告（WCAG 相对亮度/分级/低对比 warnings，默认本地）
      bubble theme|style create [--remote] [--id <id>] [--name <名>] [--from <parent>] [--set k=v]... [--file <路径>|--stdin]
                                          创建/更新一条自定义主题或样式到 ~/.vibefocus（0600 原子写；默认本地）
      bubble theme|style list --remote    经 App HTTP API 列出主题/样式（需 App 在运行；写类需「允许 Agent 修改设置」授权）
      --remote 说明：list/template/validate/export/report/create 走 App HTTP API（/api/v1/bubble/*）；需 App 在运行，
                    写类未授权时返回 403 settings_write_disabled（退出码 5）；--file/--stdin 由 CLI 读成 record 随请求发送。
      help                                打印本用法（本地直读）
      skill list [--host claude|codex|both]   查看技能包安装状态（默认 claude）
      skill install [--host ...]          安装技能包到 ~/.claude/skills 与/或 ~/.codex/skills
      skill uninstall [--host ...]        卸载技能包
      mcp status [--host ...]             查看 MCP 注册状态
      mcp register [--host ...]           注册 vibefocus_* MCP 工具（~/.claude.json / ~/.codex/config.toml）
      mcp unregister [--host ...]         注销 MCP 注册
    """

    static let topLevelVerbs: Set<String> = [
        "status", "windows", "sessions", "snapshots", "grid", "notify", "space",
        "settings", "bubble", "help", "skill", "mcp"
    ]

    /// args 不含 argv0。首 token 不是已知动词 → notOurs（App 正常启动）。
    public static func parse(_ args: [String]) -> AgentCLIParseOutcome {
        guard let verb = args.first else { return .notOurs }
        guard topLevelVerbs.contains(verb) else { return .notOurs }
        let rest = Array(args.dropFirst())

        switch verb {
        case "status":
            return rest.isEmpty ? .command(.status) : .invalid("status 不接受参数")
        case "windows":
            return parseWindows(rest)
        case "sessions":
            return rest == ["list"] ? .command(.sessionsList) : .invalid("用法: sessions list")
        case "snapshots":
            return parseSnapshots(rest)
        case "grid":
            return rest.first == "create" ? parseGridCreate(Array(rest.dropFirst())) : .invalid("用法: grid create [--rows N] [--cols N]")
        case "notify":
            return parseNotify(rest)
        case "space":
            return rest.first == "switch" ? parseSpaceSwitch(Array(rest.dropFirst())) : .invalid("用法: space switch --space N")
        case "settings":
            return parseSettings(rest)
        case "bubble":
            return parseBubble(rest)
        case "help":
            return rest.isEmpty ? .command(.help) : .invalid("用法: help")
        case "skill":
            return parseSkill(rest)
        case "mcp":
            return parseMcp(rest)
        default:
            return .notOurs
        }
    }

    private static func parseWindows(_ rest: [String]) -> AgentCLIParseOutcome {
        switch rest.first {
        case "list":
            if rest.count == 1 { return .command(.windowsList(includeAll: false)) }
            if rest == ["list", "--all"] { return .command(.windowsList(includeAll: true)) }
            return .invalid("用法: windows list [--all]")
        case "move-main":
            let sub = Array(rest.dropFirst())
            guard let raw = flagValue(sub, "--id"), let id = UInt32(raw), id > 0 else {
                return .invalid("move-main 需要 --id <N>")
            }
            return .command(.moveMain(windowID: id))
        case "focus":
            let sub = Array(rest.dropFirst())
            guard let raw = flagValue(sub, "--id"), let id = UInt32(raw), id > 0 else {
                return .invalid("focus 需要 --id <N>")
            }
            return .command(.focus(windowID: id))
        case "float":
            let sub = Array(rest.dropFirst())
            guard let id = flagValue(sub, "--id"), let idNum = UInt32(id), idNum > 0 else {
                return .invalid("float 需要 --id <N>")
            }
            if sub.contains("--on") { return .command(.float(windowID: idNum, on: true)) }
            if sub.contains("--off") { return .command(.float(windowID: idNum, on: false)) }
            return .invalid("float 需要 --on 或 --off")
        case "layout":
            guard let preset = flagValue(Array(rest.dropFirst()), "--preset") else {
                return .invalid("layout 需要 --preset <名称>（leftHalf/rightHalf/topHalf/bottomHalf/maximize/center/nextDisplay/四分）")
            }
            return .command(.layout(preset: preset))
        default:
            return .invalid("未知 windows 子命令")
        }
    }

    private static func parseSnapshots(_ rest: [String]) -> AgentCLIParseOutcome {
        switch rest.first {
        case "list":
            return rest.count == 1 ? .command(.snapshotsList) : .invalid("用法: snapshots list")
        case "capture":
            let name = flagValue(Array(rest.dropFirst()), "--name")
            return .command(.snapshotCapture(name: name))
        case "restore":
            let id = flagValue(Array(rest.dropFirst()), "--id")
            return .command(.snapshotRestore(id: id))
        default:
            return .invalid("未知 snapshots 子命令")
        }
    }

    private static func parseGridCreate(_ rest: [String]) -> AgentCLIParseOutcome {
        let rows = flagValue(rest, "--rows").flatMap(Int.init)
        let cols = flagValue(rest, "--cols").flatMap(Int.init)
        if flagValue(rest, "--rows") != nil && rows == nil { return .invalid("--rows 必须是整数") }
        if flagValue(rest, "--cols") != nil && cols == nil { return .invalid("--cols 必须是整数") }
        return .command(.gridCreate(rows: rows, cols: cols))
    }

    private static func parseNotify(_ rest: [String]) -> AgentCLIParseOutcome {
        guard let text = flagValue(rest, "--text"), !text.isEmpty else {
            return .invalid("notify 需要 --text <文本>")
        }
        return .command(.notify(text: text, title: flagValue(rest, "--title")))
    }

    /// settings get | settings set --key K --value V
    private static func parseSettings(_ rest: [String]) -> AgentCLIParseOutcome {
        switch rest.first {
        case "get":
            return rest.count == 1 ? .command(.settingsGet) : .invalid("用法: settings get")
        case "set":
            guard let key = flagValue(Array(rest.dropFirst()), "--key"),
                  let value = flagValue(Array(rest.dropFirst()), "--value") else {
                return .invalid("用法: settings set --key <键> --value <值>（值按 true/false/整数/小数/字符串 解析）")
            }
            return .command(.settingsSet(key: key, value: value))
        default:
            return .invalid("未知 settings 子命令")
        }
    }

    /// bubble theme list | bubble theme set --id <id>
    /// B384：主题定制通道——AI 写 ~/.vibefocus/bubble-themes.json，再 `bubble theme set
    /// --id <id>` 一步生效（写类经 App /api/v1/settings 的 bubble.theme 白名单键）。
    private static func parseBubble(_ rest: [String]) -> AgentCLIParseOutcome {
        if rest.first == "style" {
            return parseBubbleStyle(Array(rest.dropFirst()))
        }
        guard rest.first == "theme" else {
            return .invalid("用法: bubble theme list | bubble theme set --id <主题 id> | bubble style list | bubble style set --id <样式 id>")
        }
        let sub = Array(rest.dropFirst())
        switch sub.first {
        case "list":
            if sub.count == 1 { return .command(.bubbleThemeList) }
            if sub == ["list", "--remote"] { return .command(.remoteBubbleThemeList) }
            return .invalid("用法: bubble theme list [--remote]")
        case "set":
            guard let id = flagValue(Array(sub.dropFirst()), "--id"),
                  !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .invalid("用法: bubble theme set --id <主题 id>")
            }
            return .command(.bubbleThemeSet(id: id))
        case "template":
            if sub.count == 1 { return .command(.bubbleThemeTemplate) }
            if sub == ["template", "--remote"] { return .command(.remoteBubbleThemeTemplate) }
            return .invalid("用法: bubble theme template [--remote]")
        case "validate":
            return parseBubbleValidate(Array(sub.dropFirst()), kind: "theme", isStyle: false)
        case "export":
            return parseBubbleExport(Array(sub.dropFirst()), kind: "theme", isStyle: false)
        case "report":
            return parseBubbleExport(Array(sub.dropFirst()), kind: "theme", isStyle: false, report: true)
        case "create":
            return parseBubbleCreate(Array(sub.dropFirst()), kind: "theme", isStyle: false)
        default:
            return .invalid("用法: bubble theme list | set --id | template | validate | export | report | create")
        }
    }

    /// bubble style list | bubble style set --id <id>（B385，与主题对称）
    private static func parseBubbleStyle(_ rest: [String]) -> AgentCLIParseOutcome {
        switch rest.first {
        case "list":
            if rest.count == 1 { return .command(.bubbleStyleList) }
            if rest == ["list", "--remote"] { return .command(.remoteBubbleStyleList) }
            return .invalid("用法: bubble style list [--remote]")
        case "set":
            guard let id = flagValue(Array(rest.dropFirst()), "--id"),
                  !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .invalid("用法: bubble style set --id <样式 id>")
            }
            return .command(.bubbleStyleSet(id: id))
        case "template":
            if rest.count == 1 { return .command(.bubbleStyleTemplate) }
            if rest == ["template", "--remote"] { return .command(.remoteBubbleStyleTemplate) }
            return .invalid("用法: bubble style template [--remote]")
        case "validate":
            return parseBubbleValidate(Array(rest.dropFirst()), kind: "style", isStyle: true)
        case "export":
            return parseBubbleExport(Array(rest.dropFirst()), kind: "style", isStyle: true)
        case "create":
            return parseBubbleCreate(Array(rest.dropFirst()), kind: "style", isStyle: true)
        default:
            return .invalid("用法: bubble style list | set --id | template | validate | export | create")
        }
    }

    /// validate：[--file <路径> | --stdin]；两者互斥；未知参数 / 重复 flag → invalid。
    private static func parseBubbleValidate(_ args: [String], kind: String, isStyle: Bool) -> AgentCLIParseOutcome {
        let usage = "用法: bubble \(kind) validate [--remote] [--file <路径>|--stdin]"
        var file: String?
        var stdin = false
        var remote = false
        var i = 0
        while i < args.count {
            switch args[i] {
            case "--remote":
                guard !remote else { return .invalid(usage) }
                remote = true
                i += 1
            case "--file":
                guard file == nil, i + 1 < args.count else { return .invalid(usage) }
                let value = args[i + 1].trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty, !value.hasPrefix("--") else { return .invalid(usage) }
                file = value
                i += 2
            case "--stdin":
                guard !stdin else { return .invalid(usage) }
                stdin = true
                i += 1
            default:
                return .invalid(usage)
            }
        }
        if file != nil && stdin { return .invalid("--file 与 --stdin 不能同时使用") }
        if remote {
            return isStyle ? .command(.remoteBubbleStyleValidate(file: file, stdin: stdin))
                           : .command(.remoteBubbleThemeValidate(file: file, stdin: stdin))
        }
        return isStyle ? .command(.bubbleStyleValidate(file: file, stdin: stdin))
                       : .command(.bubbleThemeValidate(file: file, stdin: stdin))
    }

    /// export：[--id <id>] [--file <路径>|--stdin]；无参允许（读本地用户文件/当前生效值）。
    private static func parseBubbleExport(_ args: [String], kind: String, isStyle: Bool, report: Bool = false) -> AgentCLIParseOutcome {
        let verb = report ? "report" : "export"
        let usage = "用法: bubble \(kind) \(verb) [--remote] [--id <id>] [--file <路径>|--stdin]"
        var id: String?
        var file: String?
        var stdin = false
        var remote = false
        var i = 0
        while i < args.count {
            switch args[i] {
            case "--remote":
                guard !remote else { return .invalid(usage) }
                remote = true
                i += 1
            case "--id":
                guard id == nil, i + 1 < args.count else { return .invalid(usage) }
                let value = args[i + 1].trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty, !value.hasPrefix("--") else { return .invalid(usage) }
                id = value
                i += 2
            case "--file":
                guard file == nil, i + 1 < args.count else { return .invalid(usage) }
                let value = args[i + 1].trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty, !value.hasPrefix("--") else { return .invalid(usage) }
                file = value
                i += 2
            case "--stdin":
                guard !stdin else { return .invalid(usage) }
                stdin = true
                i += 1
            default:
                return .invalid(usage)
            }
        }
        if file != nil && stdin { return .invalid("--file 与 --stdin 不能同时使用") }
        if report { return remote ? .command(.remoteBubbleThemeReport(id: id, file: file, stdin: stdin))
                                  : .command(.bubbleThemeReport(id: id, file: file, stdin: stdin)) }
        if remote {
            return isStyle ? .command(.remoteBubbleStyleExport(id: id, file: file, stdin: stdin))
                           : .command(.remoteBubbleThemeExport(id: id, file: file, stdin: stdin))
        }
        return isStyle ? .command(.bubbleStyleExport(id: id, file: file, stdin: stdin))
                       : .command(.bubbleThemeExport(id: id, file: file, stdin: stdin))
    }

    /// create：[--id <id>] [--name <名>] [--from <parent>] [--set k=v]... [--file <路径>|--stdin]。
    private static func parseBubbleCreate(_ args: [String], kind: String, isStyle: Bool) -> AgentCLIParseOutcome {
        var id: String?
        var name: String?
        var from: String?
        var sets: [String] = []
        var file: String?
        var stdin = false
        var remote = false
        let usage = "用法: bubble \(kind) create [--remote] [--id <id>] [--name <名>] [--from <parent>] [--set k=v]... [--file <路径>|--stdin]"
        var i = 0
        while i < args.count {
            let flag = args[i]
            switch flag {
            case "--remote":
                guard !remote else { return .invalid(usage) }
                remote = true
                i += 1
            case "--id", "--name", "--from", "--file", "--set":
                guard i + 1 < args.count else {
                    return .invalid(usage)
                }
                let raw = args[i + 1]
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                switch flag {
                case "--id":
                    guard id == nil, !trimmed.isEmpty, !trimmed.hasPrefix("--") else {
                        return .invalid("--id 需为单个非空值且不能重复")
                    }
                    id = trimmed
                case "--name":
                    guard name == nil, !trimmed.isEmpty, !trimmed.hasPrefix("--") else {
                        return .invalid("--name 需为单个非空值且不能重复")
                    }
                    name = trimmed
                case "--from":
                    guard from == nil, !trimmed.isEmpty, !trimmed.hasPrefix("--") else {
                        return .invalid("--from 需为单个非空值且不能重复")
                    }
                    from = trimmed
                case "--file":
                    guard file == nil, !trimmed.isEmpty, !trimmed.hasPrefix("--") else {
                        return .invalid("--file 需为单个非空路径且不能重复")
                    }
                    file = trimmed
                default: // --set
                    guard let eq = raw.firstIndex(of: "=") else {
                        return .invalid("--set 须写成 key=value（缺少等号：\(raw)）")
                    }
                    let key = String(raw[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !key.isEmpty else {
                        return .invalid("--set 须写成 key=value（键名不能为空：\(raw)）")
                    }
                    sets.append(raw)
                }
                i += 2
            case "--stdin":
                guard !stdin else { return .invalid("--stdin 不能重复") }
                stdin = true
                i += 1
            default:
                return .invalid(usage)
            }
        }
        if file != nil && stdin { return .invalid("--file 与 --stdin 不能同时使用") }
        if id == nil && file == nil && !stdin {
            return .invalid("用法: bubble \(kind) create 需要 --id 或 --file/--stdin")
        }
        if remote {
            return isStyle
                ? .command(.remoteBubbleStyleCreate(id: id, name: name, from: from, sets: sets, file: file, stdin: stdin))
                : .command(.remoteBubbleThemeCreate(id: id, name: name, from: from, sets: sets, file: file, stdin: stdin))
        }
        return isStyle
            ? .command(.bubbleStyleCreate(id: id, name: name, from: from, sets: sets, file: file, stdin: stdin))
            : .command(.bubbleThemeCreate(id: id, name: name, from: from, sets: sets, file: file, stdin: stdin))
    }

    /// CLI 值字面量 → JSON 值：true/false→Bool、整数→Int、小数→Double、其余字符串。
    static func parseCLIValue(_ raw: String) -> Any {
        if raw == "true" { return true }
        if raw == "false" { return false }
        if let n = Int(raw) { return n }
        if let d = Double(raw) { return d }
        return raw
    }

    private static func parseSpaceSwitch(_ rest: [String]) -> AgentCLIParseOutcome {
        guard let raw = flagValue(rest, "--space"), let space = Int(raw), space >= 1 else {
            return .invalid("space switch 需要 --space <N>（1 起）")
        }
        return .command(.spaceSwitch(space: space))
    }

    static func flagValue(_ args: [String], _ flag: String) -> String? {
        guard let i = args.firstIndex(of: flag), args.count > i + 1 else { return nil }
        return args[i + 1]
    }

    /// --host 解析（缺省 claude；非法值报用法错）
    static func parseHostSelection(_ args: [String]) -> AgentSkillHostSelection? {
        guard let raw = flagValue(args, "--host") else { return .claude }
        return AgentSkillHostSelection(rawValue: raw)
    }

    private static func parseSkill(_ rest: [String]) -> AgentCLIParseOutcome {
        guard let sub = rest.first else {
            return .invalid("用法: skill list|install|uninstall [--host claude|codex|both]")
        }
        let argTail = Array(rest.dropFirst())
        guard let host = parseHostSelection(argTail) else {
            return .invalid("--host 须为 claude|codex|both")
        }
        // 除 flagValue 消耗的 --host 值外不允许多余参数
        var expectedCount = 0
        if argTail.contains("--host") { expectedCount = 2 }
        guard argTail.count == expectedCount else {
            return .invalid("用法: skill \(sub) [--host claude|codex|both]")
        }
        switch sub {
        case "list": return .command(.skillList(host: host))
        case "install": return .command(.skillInstall(host: host))
        case "uninstall": return .command(.skillUninstall(host: host))
        default: return .invalid("用法: skill list|install|uninstall [--host claude|codex|both]")
        }
    }

    private static func parseMcp(_ rest: [String]) -> AgentCLIParseOutcome {
        guard let sub = rest.first else {
            return .invalid("用法: mcp status|register|unregister [--host claude|codex|both]")
        }
        let argTail = Array(rest.dropFirst())
        guard let host = parseHostSelection(argTail) else {
            return .invalid("--host 须为 claude|codex|both")
        }
        var expectedCount = 0
        if argTail.contains("--host") { expectedCount = 2 }
        guard argTail.count == expectedCount else {
            return .invalid("用法: mcp \(sub) [--host claude|codex|both]")
        }
        switch sub {
        case "status": return .command(.mcpStatus(host: host))
        case "register": return .command(.mcpRegister(host: host))
        case "unregister": return .command(.mcpUnregister(host: host))
        default: return .invalid("用法: mcp status|register|unregister [--host claude|codex|both]")
        }
    }
}
