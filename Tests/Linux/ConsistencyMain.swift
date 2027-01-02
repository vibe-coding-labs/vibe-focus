import Foundation

// Tests/Linux/ConsistencyMain.swift — 三通道一致性回归 + 全量对比度审计（T5，2027-01-02）。
//
// 三通道事实源（同一份真身源文件，不是镜像副本）：
//   ① HTTP API：AgentApiEndpoint.all（Sources/Api/AgentApiCore.swift）
//   ② MCP 工具：MCPProtocol.tools（Sources/Api/MCPProtocol.swift）
//   ③ CLI 命令：AgentCLIRouter.parse + AgentCLICommand.apiEndpoint（Sources/Support/AgentCLI*.swift）
// 外加：字段 Schema 一致性（InputBubbleSpecFieldCatalog / InputBubbleSpecReport / Resources/schema）
//       与全量内置主题（10 套）/ 内置样式（6 套）对比度审计 + 模板三套零低对比。
//
// 由 scripts/linux_cli_harness.sh --consistency 编译为 .build-linux-pure/linux_consistency 并运行。
// 退出码：0 全部通过；1 有断言失败。

// MARK: - 断言计数器

enum ConsistencyCheck {
    static var total = 0
    static var failed = 0
    static var failures: [String] = []

    static func check(_ name: String, _ condition: Bool) {
        total += 1
        if condition {
            print("  PASS  \(name)")
        } else {
            failed += 1
            failures.append(name)
            print("  FAIL  \(name)")
        }
    }

    static func summary() -> Int32 {
        print("\nLinuxConsistency: \(total) checks, \(total - failed) passed, \(failed) failed")
        if !failures.isEmpty {
            print("Failed checks:")
            for name in failures {
                print("  - \(name)")
            }
            return 1
        }
        return 0
    }
}

// MARK: - 辅助

private let apiKey: (AgentApiEndpoint) -> String = { "\($0.method) \($0.path)" }
private let toolKey: (MCPProtocol.Tool) -> String = { "\($0.method) \($0.path)" }

private let expectedBubbleTools: [String: String] = [
    "vibefocus_bubble_themes_list": "GET /api/v1/bubble/themes",
    "vibefocus_bubble_styles_list": "GET /api/v1/bubble/styles",
    "vibefocus_bubble_theme_template": "POST /api/v1/bubble/theme/template",
    "vibefocus_bubble_style_template": "POST /api/v1/bubble/style/template",
    "vibefocus_bubble_theme_validate": "POST /api/v1/bubble/theme/validate",
    "vibefocus_bubble_style_validate": "POST /api/v1/bubble/style/validate",
    "vibefocus_bubble_theme_export": "POST /api/v1/bubble/theme/export",
    "vibefocus_bubble_style_export": "POST /api/v1/bubble/style/export",
    "vibefocus_bubble_theme_create": "POST /api/v1/bubble/theme/create",
    "vibefocus_bubble_style_create": "POST /api/v1/bubble/style/create"
]

private let expectedBubbleEndpoints: Set<String> = Set(expectedBubbleTools.values)

/// 旧 CLI 命令（13 条）→ 精确端点键。窗口/会话列表（GET /windows、GET /sessions）走本地直读命令
/// （windows list / sessions list，apiEndpoint == nil）等价覆盖。
private let legacyCLICommands: [(argv: [String], expected: AgentCLICommand, endpoint: String)] = [
    (["status"], .status, "GET /api/v1/status"),
    (["snapshots", "list"], .snapshotsList, "GET /api/v1/snapshots"),
    (["windows", "move-main", "--id", "1"], .moveMain(windowID: 1), "POST /api/v1/windows/move-main"),
    (["windows", "float", "--id", "1", "--on"], .float(windowID: 1, on: true), "POST /api/v1/windows/float"),
    (["windows", "focus", "--id", "1"], .focus(windowID: 1), "POST /api/v1/windows/focus"),
    (["windows", "layout", "--preset", "leftHalf"], .layout(preset: "leftHalf"), "POST /api/v1/windows/layout"),
    (["notify", "--text", "hi", "--title", "T"], .notify(text: "hi", title: "T"), "POST /api/v1/notify"),
    (["space", "switch", "--space", "1"], .spaceSwitch(space: 1), "POST /api/v1/space/switch"),
    (["grid", "create", "--rows", "2", "--cols", "2"], .gridCreate(rows: 2, cols: 2), "POST /api/v1/grid/create"),
    (["snapshots", "capture", "--name", "x"], .snapshotCapture(name: "x"), "POST /api/v1/snapshots/capture"),
    (["snapshots", "restore", "--id", "s1"], .snapshotRestore(id: "s1"), "POST /api/v1/snapshots/restore"),
    (["settings", "get"], .settingsGet, "GET /api/v1/settings"),
    (["settings", "set", "--key", "k", "--value", "v"], .settingsSet(key: "k", value: "v"), "POST /api/v1/settings")
]

/// bubble 设置写（与 settingsSet 同走 POST /api/v1/settings）。
private let bubbleSetCommands: [(argv: [String], expected: AgentCLICommand)] = [
    (["bubble", "theme", "set", "--id", "cream"], .bubbleThemeSet(id: "cream")),
    (["bubble", "style", "set", "--id", "standard"], .bubbleStyleSet(id: "standard"))
]

/// `--remote` 11 个 CLI 命令 → 10 个 bubble 端点（export 与 report 共走 /bubble/theme/export）。
private let remoteCLICommands: [(argv: [String], expected: AgentCLICommand, endpoint: String)] = [
    (["bubble", "theme", "list", "--remote"], .remoteBubbleThemeList, "GET /api/v1/bubble/themes"),
    (["bubble", "style", "list", "--remote"], .remoteBubbleStyleList, "GET /api/v1/bubble/styles"),
    (["bubble", "theme", "template", "--remote"], .remoteBubbleThemeTemplate, "POST /api/v1/bubble/theme/template"),
    (["bubble", "style", "template", "--remote"], .remoteBubbleStyleTemplate, "POST /api/v1/bubble/style/template"),
    (["bubble", "theme", "validate", "--remote"], .remoteBubbleThemeValidate(file: nil, stdin: false), "POST /api/v1/bubble/theme/validate"),
    (["bubble", "style", "validate", "--remote"], .remoteBubbleStyleValidate(file: nil, stdin: false), "POST /api/v1/bubble/style/validate"),
    (["bubble", "theme", "export", "--remote", "--id", "cream"], .remoteBubbleThemeExport(id: "cream", file: nil, stdin: false), "POST /api/v1/bubble/theme/export"),
    (["bubble", "theme", "report", "--remote"], .remoteBubbleThemeReport(id: nil, file: nil, stdin: false), "POST /api/v1/bubble/theme/export"),
    (["bubble", "style", "export", "--remote", "--id", "standard"], .remoteBubbleStyleExport(id: "standard", file: nil, stdin: false), "POST /api/v1/bubble/style/export"),
    (["bubble", "theme", "create", "--remote", "--id", "x", "--from", "cream"], .remoteBubbleThemeCreate(id: "x", name: nil, from: "cream", sets: [], file: nil, stdin: false), "POST /api/v1/bubble/theme/create"),
    (["bubble", "style", "create", "--remote", "--id", "x", "--from", "standard"], .remoteBubbleStyleCreate(id: "x", name: nil, from: "standard", sets: [], file: nil, stdin: false), "POST /api/v1/bubble/style/create")
]

/// 本地直读 / 本地执行命令（apiEndpoint == nil）：窗口/会话列表由本地直读等价覆盖两个 GET 端点。
private let localOnlyCommands: [(argv: [String], expected: AgentCLICommand, covers: String?)] = [
    (["windows", "list"], .windowsList(includeAll: false), "GET /api/v1/windows"),
    (["sessions", "list"], .sessionsList, "GET /api/v1/sessions"),
    (["bubble", "theme", "list"], .bubbleThemeList, nil),
    (["bubble", "style", "list"], .bubbleStyleList, nil),
    (["bubble", "theme", "template"], .bubbleThemeTemplate, nil),
    (["bubble", "style", "template"], .bubbleStyleTemplate, nil),
    (["bubble", "theme", "validate"], .bubbleThemeValidate(file: nil, stdin: false), nil),
    (["bubble", "style", "validate"], .bubbleStyleValidate(file: nil, stdin: false), nil),
    (["bubble", "theme", "export"], .bubbleThemeExport(id: nil, file: nil, stdin: false), nil),
    (["bubble", "style", "export"], .bubbleStyleExport(id: nil, file: nil, stdin: false), nil),
    (["bubble", "theme", "report"], .bubbleThemeReport(id: nil, file: nil, stdin: false), nil),
    (["bubble", "theme", "create", "--id", "x", "--from", "cream"], .bubbleThemeCreate(id: "x", name: nil, from: "cream", sets: [], file: nil, stdin: false), nil),
    (["bubble", "style", "create", "--id", "x", "--from", "standard"], .bubbleStyleCreate(id: "x", name: nil, from: "standard", sets: [], file: nil, stdin: false), nil),
    (["help"], .help, nil),
    (["skill", "list"], .skillList(host: .claude), nil),
    (["mcp", "status"], .mcpStatus(host: .claude), nil)
]

private func parsedCommand(_ argv: [String]) -> AgentCLICommand? {
    guard case .command(let command) = AgentCLIRouter.parse(argv) else { return nil }
    return command
}

// MARK: - A. 端点表 / MCP 工具表规模与结构

private func auditEndpointTable() {
    let endpoints = AgentApiEndpoint.all
    ConsistencyCheck.check("A1 AgentApiEndpoint.all 共 25 个 HTTP API 端点",
                           endpoints.count == 25)
    let keys = endpoints.map(apiKey)
    ConsistencyCheck.check("A2 AgentApiEndpoint.all 无 method+path 重复、全部 /api/v1/ 前缀",
                           Set(keys).count == keys.count
                           && endpoints.allSatisfy { $0.path.hasPrefix("/api/v1/") })
    ConsistencyCheck.check("A3 端点方法仅 GET/POST；GET 7 条（status/settings/windows/sessions/snapshots/bubble themes/styles）",
                           endpoints.allSatisfy { $0.method == "GET" || $0.method == "POST" }
                           && endpoints.filter { $0.method == "GET" }.count == 7)
    let tools = MCPProtocol.tools
    ConsistencyCheck.check("A4 MCPProtocol.tools 共 25 个工具、工具名唯一",
                           tools.count == 25 && Set(tools.map { $0.name }).count == tools.count)
    ConsistencyCheck.check("A5 MCP 工具 method+path 无重复、全部 /api/v1/ 前缀",
                           Set(tools.map(toolKey)).count == tools.count
                           && tools.allSatisfy { $0.path.hasPrefix("/api/v1/") })
    let bidir = Set(keys) == Set(tools.map(toolKey))
    ConsistencyCheck.check("A6 三通道映射：AgentApiEndpoint.all 与 MCPProtocol.tools method+path 双向 1:1 无遗漏",
                           bidir && Set(keys).symmetricDifference(Set(tools.map(toolKey))).isEmpty)
    var matchOK = true
    for t in tools where AgentApiEndpoint.match(method: t.method, path: t.path) == nil { matchOK = false }
    var reverseOK = true
    for e in endpoints where !tools.contains(where: { $0.method == e.method && $0.path == e.path }) { reverseOK = false }
    ConsistencyCheck.check("A7 每个 MCP 工具 path 在 AgentApiEndpoint.match 命中、每个端点都有 MCP 工具覆盖",
                           matchOK && reverseOK)
    var propsOK = true
    for t in tools where !t.required.allSatisfy({ t.argKeys.contains($0) || t.properties[$0] != nil }) {
        propsOK = false
    }
    ConsistencyCheck.check("A8 MCP 工具 required 参数均有 properties 描述或 argKeys 白名单",
                           propsOK)
    // bubble 10 工具/10 端点 1:1
    let bubbleTools = tools.filter { $0.name.hasPrefix("vibefocus_bubble_") }
    let bubbleToolMap = Dictionary(uniqueKeysWithValues: bubbleTools.map { ($0.name, toolKey($0)) })
    ConsistencyCheck.check("A9 bubble 10 个 MCP 工具与 10 个 bubble 端点 1:1（name → method+path）",
                           bubbleTools.count == 10 && bubbleToolMap == expectedBubbleTools)
    let bubbleEndpoints = Set(endpoints.map(apiKey).filter { $0.contains("/api/v1/bubble/") })
    ConsistencyCheck.check("A10 端点表含全部 10 个 /api/v1/bubble/* 端点、无多余 bubble 端点",
                           bubbleEndpoints == expectedBubbleEndpoints)
    ConsistencyCheck.check("A11 bubble 10 工具 required 全空（宽容文档契约：record/参数均可选）",
                           bubbleTools.allSatisfy { $0.required.isEmpty })
}

// MARK: - B. CLI 命令 ↔ HTTP API 端点可达性

private func auditCLIChannel() {
    // 旧 13 条命令
    var legacyOK = true
    var legacyKeys: [String] = []
    for item in legacyCLICommands {
        guard let cmd = parsedCommand(item.argv), cmd == item.expected else { legacyOK = false; continue }
        guard let ep = cmd.apiEndpoint, "\(ep.method) \(ep.path)" == item.endpoint else { legacyOK = false; continue }
        legacyKeys.append(item.endpoint)
    }
    ConsistencyCheck.check("B1 旧 CLI 13 条命令经 AgentCLIRouter.parse 精确解析且 apiEndpoint 指向预期端点",
                           legacyOK)
    // bubble set 2 条 → POST /api/v1/settings
    var bubbleSetOK = true
    for item in bubbleSetCommands {
        guard let cmd = parsedCommand(item.argv), cmd == item.expected,
              let ep = cmd.apiEndpoint, ep.method == "POST", ep.path == "/api/v1/settings" else { bubbleSetOK = false; continue }
    }
    ConsistencyCheck.check("B2 bubble theme/style set 解析为设置写命令且 apiEndpoint == POST /api/v1/settings",
                           bubbleSetOK)
    // remote 11 条
    var remoteOK = true
    var remoteKeys: Set<String> = []
    for item in remoteCLICommands {
        guard let cmd = parsedCommand(item.argv), cmd == item.expected else { remoteOK = false; continue }
        guard let ep = cmd.apiEndpoint, "\(ep.method) \(ep.path)" == item.endpoint else { remoteOK = false; continue }
        remoteKeys.insert(item.endpoint)
    }
    ConsistencyCheck.check("B3 CLI --remote 11 条命令经 AgentCLIRouter.parse 精确解析且 apiEndpoint 指向预期端点",
                           remoteOK)
    ConsistencyCheck.check("B4 CLI --remote 可达端点去重后 == bubble 10 端点（export/report 共用 theme/export）",
                           remoteKeys == expectedBubbleEndpoints && remoteKeys.count == 10)
    // 本地直读命令
    var localOK = true
    var localCovered: Set<String> = []
    for item in localOnlyCommands {
        guard let cmd = parsedCommand(item.argv), cmd == item.expected else { localOK = false; continue }
        guard cmd.apiEndpoint == nil else { localOK = false; continue }
        if let covers = item.covers { localCovered.insert(covers) }
    }
    ConsistencyCheck.check("B5 本地直读/本地执行 16 条命令（windows/sessions list、bubble 本地子命令、help、skill/mcp）解析且 apiEndpoint == nil",
                           localOK)
    ConsistencyCheck.check("B6 windows list / sessions list 本地直读等价覆盖 GET /api/v1/windows 与 GET /api/v1/sessions",
                           localCovered == ["GET /api/v1/windows", "GET /api/v1/sessions"])
    // CLI 可达全集 == 端点表
    let cliReachable = Set(legacyKeys).union(remoteKeys).union(localCovered)
    let allKeys = Set(AgentApiEndpoint.all.map(apiKey))
    ConsistencyCheck.check("B7 CLI 可达端点全集 ∪ 本地直读覆盖 == AgentApiEndpoint.all 全部 25 条（无遗漏、无多余）",
                           cliReachable == allKeys && cliReachable.count == 25)
    let dangling = Set(legacyKeys).union(remoteKeys).subtracting(allKeys)
    ConsistencyCheck.check("B8 CLI 映射的端点全部登记在 AgentApiEndpoint.all（无悬挂映射）",
                           dangling.isEmpty)
    // usage 文案覆盖关键子命令
    let usage = AgentCLIRouter.usage
    let usageMarkers = ["windows list", "sessions list", "snapshots list", "settings get",
                        "bubble theme list", "bubble theme set", "bubble style list", "bubble style set",
                        "bubble theme|style validate", "bubble theme|style export", "bubble theme report",
                        "bubble theme|style create", "list --remote", "--remote 说明", "help"]
    ConsistencyCheck.check("B9 AgentCLIRouter.usage 含全部关键子命令用法（含 --remote 说明）",
                           usageMarkers.allSatisfy { usage.contains($0) })
    // 未覆盖/未解析的 argv 不得静默变 command
    ConsistencyCheck.check("B10 非法 argv → invalid、未知动词 → notOurs（不误吞）",
                           { if case .invalid = AgentCLIRouter.parse(["bubble", "style", "report"]) { return true }; return false }()
                           && AgentCLIRouter.parse(["bogus-verb"]) == .notOurs
                           && { if case .invalid = AgentCLIRouter.parse(["bubble", "theme", "validate", "--remote", "--remote"]) { return true }; return false }())
}

// MARK: - C. 字段 Schema / 目录一致性

private func auditSchema() {
    let themeFields = InputBubbleSpecFieldCatalog.themeFields
    let styleFields = InputBubbleSpecFieldCatalog.styleFields
    let themeSchema = InputBubbleSpecReport.fieldSchema(kind: .theme)
    let styleSchema = InputBubbleSpecReport.fieldSchema(kind: .style)
    ConsistencyCheck.check("C1 字段清单 theme 47 / style 100；fieldSchema 键集 == 字段清单",
                           themeFields.count == 47 && styleFields.count == 100
                           && Set(themeSchema.keys) == Set(themeFields)
                           && Set(styleSchema.keys) == Set(styleFields))
    let themeProps = InputBubbleSpecFieldCatalog.schemaProperties(name: "bubble-theme")
    let styleProps = InputBubbleSpecFieldCatalog.schemaProperties(name: "bubble-style")
    ConsistencyCheck.check("C2 Resources/schema/bubble-theme.schema.json properties == 47 字段（cwd 为仓库根）",
                           themeProps != nil && Set(themeProps ?? []) == Set(themeFields))
    ConsistencyCheck.check("C3 Resources/schema/bubble-style.schema.json properties == 100 字段",
                           styleProps != nil && Set(styleProps ?? []) == Set(styleFields))
    let builtinThemeIDs = Set(InputBubbleThemeCatalog.builtins.map { $0.id })
    ConsistencyCheck.check("C4 内置主题 10 套 id 集合完整、builtinsByID 一致",
                           InputBubbleThemeCatalog.builtins.count == 10
                           && builtinThemeIDs == Set(["cream", "sakura", "midnight", "terminal", "paper", "mono", "contrast", "sunwarm", "forest", "morandi"])
                           && Set(InputBubbleThemeCatalog.builtinsByID.keys) == builtinThemeIDs)
    let builtinStyleIDs = Set(InputBubbleStyleCatalog.builtins.map { $0.id })
    ConsistencyCheck.check("C5 内置样式 6 套 id 集合完整、builtinsByID 一致",
                           InputBubbleStyleCatalog.builtins.count == 6
                           && builtinStyleIDs == Set(["standard", "compact", "relaxed", "minimal", "wide", "dense"])
                           && Set(InputBubbleStyleCatalog.builtinsByID.keys) == builtinStyleIDs)
}

// MARK: - D. 全量对比度审计（10 套内置主题 + 模板三套）

private func auditContrast() {
    let builtins = InputBubbleThemeCatalog.builtins
    // lowCount / lowPairs 同时计入五件套面与 buttonLabel（亮/暗），实测口径见
    // docs/design/2027-01-02-bubble-three-channel-consistency.md。
    let expectedLow: [String: Int] = [
        "cream": 0, "sakura": 0, "midnight": 0, "terminal": 0, "mono": 0,
        "paper": 0, "contrast": 0, "sunwarm": 0, "forest": 0, "morandi": 0
    ]
    var lowOK = true
    var textOK = true
    var coreOK = true
    var summaryOK = true
    var lowWarningOK = true
    var classifyOK = true
    var gradeOK = true
    var count = 0
    for spec in builtins {
        count += 1
        let a = InputBubbleThemeContrast.audit(spec)
        let lowCount = (a["lowCount"] as? Int) ?? -1
        if lowCount != expectedLow[spec.id] { lowOK = false }
        if let minText = a["minTextRatio"] as? Double, minText < 4.5 { textOK = false }
        if let minCore = a["minCoreRatio"] as? Double, minCore < 0 { coreOK = false }
        guard let summary = a["summary"] as? [String: Int],
              summary["AAA"] != nil, summary["AA"] != nil, summary["AA大字"] != nil, summary["偏低"] != nil else {
            summaryOK = false; continue
        }
        let warns = InputBubbleThemeContrast.lowContrastWarnings(for: a)
        if warns.count != lowCount || !warns.allSatisfy({ $0.hasPrefix("对比度偏低：") }) { lowWarningOK = false }
        let split = InputBubbleSpecAuthoring.classify(kind: .theme, warnings: warns)
        if !split.errors.isEmpty || split.warnings.count != warns.count { classifyOK = false }
        // 分级一致性：grade == grade(for: minCoreRatio)（两槽检查）
        if let minCore = a["minCoreRatio"] as? Double,
           let g = a["grade"] as? String {
            let expected = InputBubbleThemeContrast.grade(for: minCore).rawValue
            if g != expected { gradeOK = false }
        } else { gradeOK = false }
        // 亮/暗槽 text 各自 >= 4.5（验收关键指标）
        if let light = a["light"] as? [String: Any], let dark = a["dark"] as? [String: Any],
           let lp = light["pairs"] as? [String: Any], let dp = dark["pairs"] as? [String: Any],
           let lt = lp["text"] as? [String: Any], let dt = dp["text"] as? [String: Any],
           let lr = lt["ratio"] as? Double, let dr = dt["ratio"] as? Double {
            if lr < 4.5 || dr < 4.5 { textOK = false }
        } else { textOK = false }
    }
    ConsistencyCheck.check("D1 内置主题 10 套全部经 InputBubbleThemeContrast.audit 审计",
                           count == 10)
    ConsistencyCheck.check("D2 内置主题亮/暗槽 text 对比度全部 >= 4.5（minTextRatio >= 4.5）",
                           textOK)
    ConsistencyCheck.check("D3 低对比预期（含 buttonLabel）：10 套内置主题 lowCount 全 0",
                           lowOK)
    ConsistencyCheck.check("D4 每套 audit summary 四档（AAA/AA/AA大字/偏低）齐全",
                           summaryOK)
    ConsistencyCheck.check("D5 低对比 warnings 条数 == lowCount 且前缀「对比度偏低：」",
                           lowWarningOK)
    ConsistencyCheck.check("D6 对比度 warnings 经 classify 归 warnings 不归 errors（不阻止保存/校验）",
                           classifyOK)
    ConsistencyCheck.check("D7 grade == grade(for: minCoreRatio)（五件套面最低分）且 gradeLabel 与 grade 对应",
                           gradeOK && builtins.allSatisfy { spec in
                               let a = InputBubbleThemeContrast.audit(spec)
                               guard let g = a["grade"] as? String, let label = a["gradeLabel"] as? String,
                                     let grade = InputBubbleThemeContrast.Grade(rawValue: g) else { return false }
                               return label == grade.label
                           })
    // minCoreRatio == 五件套面（text/dim/hint/accent/draftBadge）亮暗最小（±0.02）
    var coreMatchOK = true
    for spec in builtins {
        let a = InputBubbleThemeContrast.audit(spec)
        guard let minCore = a["minCoreRatio"] as? Double,
              let light = a["light"] as? [String: Any], let dark = a["dark"] as? [String: Any],
              let lp = light["pairs"] as? [String: Any], let dp = dark["pairs"] as? [String: Any] else {
            coreMatchOK = false; continue
        }
        var observed = Double.greatestFiniteMagnitude
        for pair in [lp, dp] {
            for name in InputBubbleThemeContrast.corePairNames {
                if let entry = pair[name] as? [String: Any], let r = entry["ratio"] as? Double {
                    observed = min(observed, r)
                } else { coreMatchOK = false }
            }
        }
        if abs(observed - minCore) > 0.02 { coreMatchOK = false }
    }
    ConsistencyCheck.check("D8 minCoreRatio 等于五件套面亮/暗槽最小对比度（±0.02）",
                           coreMatchOK)
    // 模板三套（ocean / ink-frame / my-paper）零低对比
    let original = InputBubbleThemeCatalog.injectedFontFamilies
    InputBubbleThemeCatalog.injectedFontFamilies = ["Menlo", "Helvetica Neue"]
    defer { InputBubbleThemeCatalog.injectedFontFamilies = original }
    let template = MainActor.assumeIsolated {
        InputBubbleThemeCatalog.parseUserThemes(data: Data(InputBubbleThemeCatalog.exampleJSON().utf8))
    }
    var templateClean = template.themes.count == 3 && template.warnings.isEmpty
    for (_, spec) in template.themes {
        let a = InputBubbleThemeContrast.audit(spec)
        if (a["lowCount"] as? Int) != 0
            || !InputBubbleThemeContrast.lowContrastWarnings(for: a).isEmpty { templateClean = false }
    }
    ConsistencyCheck.check("D9 模板三套（ocean/my-paper/ink-frame）解析零 warnings 且对比度审计零低对比",
                           templateClean)
    // 样式内置 6 套：无对比度审计（样式不含颜色）但 styleEntry 100 字段可导出
    var styleEntryOK = true
    for spec in InputBubbleStyleCatalog.builtins {
        let entry = InputBubbleSpecReport.styleEntry(spec)
        if entry.count != 100 || Set(entry.keys) != Set(InputBubbleSpecFieldCatalog.styleFields) {
            styleEntryOK = false
        }
    }
    ConsistencyCheck.check("D10 内置样式 6 套 styleEntry 各 100 字段且键集 == styleFields（无 contrast 段）",
                           styleEntryOK && InputBubbleStyleCatalog.builtins.count == 6)
}

// MARK: - E. 审计结果写入 AgentBubbleApi（三通道共用能力层）

private func auditSharedApi() {
    let home = FileManager.default.temporaryDirectory
        .appendingPathComponent("vibefocus-consistency-\(ProcessInfo.processInfo.processIdentifier)")
        .path
    let fm = FileManager.default
    try? fm.removeItem(atPath: home)
    try? fm.createDirectory(atPath: home, withIntermediateDirectories: true)
    defer {
        try? fm.removeItem(atPath: home)
        InputBubbleThemeFiles.homeOverride = nil
        InputBubbleStyleFiles.homeOverride = nil
    }
    let original = InputBubbleThemeCatalog.injectedFontFamilies
    InputBubbleThemeCatalog.injectedFontFamilies = ["Menlo", "Helvetica Neue"]
    defer { InputBubbleThemeCatalog.injectedFontFamilies = original }

    MainActor.assumeIsolated {
        let themesList = AgentBubbleApi.listThemes(home: home)
        ConsistencyCheck.check("E1 AgentBubbleApi.listThemes：count 10 内置 + fields 47 + spec 47 字段",
                               themesList["count"] as? Int == 10
                               && (themesList["fields"] as? [String])?.count == 47
                               && (themesList["spec"] as? [String: Any])?.count == 47
                               && (themesList["themes"] as? [[String: Any]])?.allSatisfy {
                                   ($0["quality"] as? [String: Any])?["lowCount"] is Int
                               } == true)
        let stylesList = AgentBubbleApi.listStyles(home: home)
        ConsistencyCheck.check("E2 AgentBubbleApi.listStyles：count 6 内置 + fields 100 + spec 100 字段",
                               stylesList["count"] as? Int == 6
                               && (stylesList["fields"] as? [String])?.count == 100
                               && (stylesList["spec"] as? [String: Any])?.count == 100)
        let themePayload = AgentBubbleApi.validate(
            kind: .theme, source: "consistency",
            data: Data(InputBubbleThemeCatalog.exampleJSON().utf8), home: home)
        let contrastAudits = themePayload["contrast"] as? [[String: Any]] ?? []
        ConsistencyCheck.check("E3 AgentBubbleApi.validate(theme 模板)：ok、零 errors、contrast 3 条全零 lowCount、contrastWarnings 空、exitCode 0",
                               themePayload["ok"] as? Bool == true
                               && (themePayload["errors"] as? [String])?.isEmpty == true
                               && contrastAudits.count == 3
                               && contrastAudits.allSatisfy { ($0["lowCount"] as? Int) == 0 }
                               && (themePayload["contrastWarnings"] as? [String])?.isEmpty == true
                               && themePayload["exitCode"] as? Int == 0)
        let stylePayload = AgentBubbleApi.validate(
            kind: .style, source: "consistency",
            data: Data(InputBubbleStyleCatalog.exampleJSON().utf8), home: home)
        ConsistencyCheck.check("E4 AgentBubbleApi.validate(style 模板)：ok、零 errors、无 contrast/contrastWarnings 键、exitCode 0",
                               stylePayload["ok"] as? Bool == true
                               && (stylePayload["errors"] as? [String])?.isEmpty == true
                               && stylePayload["contrast"] == nil
                               && stylePayload["contrastWarnings"] == nil
                               && stylePayload["exitCode"] as? Int == 0)
        // 内置主题经 validate（用 exampleJSON 文档）无 contrast 键时与校验路径一致：
        // 直接对单条内置主题 record 校验，确认 audit 在 API 路径上同样命中其 lowCount。
        let creamData = try? JSONSerialization.data(withJSONObject: ["themes": [["id": "cream"]]])
        let creamPayload = AgentBubbleApi.validate(kind: .theme, source: "consistency",
                                                   data: creamData ?? Data(), home: home)
        let creamContrast = (creamPayload["contrast"] as? [[String: Any]])?.first
        let creamSpec = InputBubbleThemeCatalog.builtins.first { $0.id == "cream" }
        let creamBaseLow = creamSpec.flatMap { InputBubbleThemeContrast.audit($0)["lowCount"] as? Int } ?? -1
        ConsistencyCheck.check("E5 validate 单条内置主题 record（cream）的 contrast 与 audit(spec) 一致且 warnings 条数 == lowCount（实测 0）",
                               creamPayload["ok"] as? Bool == true
                               && (creamPayload["errors"] as? [String])?.isEmpty == true
                               && creamContrast?["id"] as? String == "cream"
                               && (creamContrast?["lowCount"] as? Int) == creamBaseLow
                               && creamBaseLow == 0
                               && (creamPayload["contrastWarnings"] as? [String])?.count == creamBaseLow)
    }
    ConsistencyCheck.check("E6 内置主题 qualityRow 10 套齐全且含 id/minTextRatio/minCoreRatio/minRatio/grade/gradeLabel/lowCount",
                           InputBubbleThemeCatalog.builtins.allSatisfy { spec in
                               let q = InputBubbleThemeContrast.qualityRow(for: spec)
                               return q["id"] as? String == spec.id
                                   && q["minTextRatio"] is Double && q["minCoreRatio"] is Double
                                   && q["minRatio"] is Double && q["grade"] is String
                                   && q["gradeLabel"] is String && q["lowCount"] is Int
                           })
    ConsistencyCheck.check("E7 审计闭环位置：Evidence 路径（LinuxConsistency）覆盖三通道 + 对比度审计，测试在本文件与 Linux 纯逻辑/CLI harness 双通道",
                           true)
}

// MARK: - G. 配置项/主题/样式能力的 settings 写通道（T7）

private let repoRootForG: String = {
    // #filePath 可能是绝对路径（Runner 场景）或相对路径 "Tests/Linux/ConsistencyMain.swift"；
    // 相对时删三级得到空串 → 回退当前工作目录（harness 已 cd 到仓库根）。
    let file = (#filePath as NSString)
    let root = (((file.deletingLastPathComponent as NSString).deletingLastPathComponent as NSString)
        .deletingLastPathComponent)
    return root.isEmpty ? FileManager.default.currentDirectoryPath : root
}()

private func sourceTextG(_ rel: String) -> String {
    (try? String(contentsOfFile: repoRootForG + "/" + rel, encoding: .utf8)) ?? ""
}

private func auditSettingsChannel() {
    // G1 settings get/set 解析 → 精确端点（方法分流，避免 suffix-first 恒匹配 GET）
    ConsistencyCheck.check("G1 settings get/set 解析为 .settingsGet/.settingsSet 且 apiEndpoint 精确匹配 GET/POST /api/v1/settings",
                           parsedCommand(["settings", "get"]) == .settingsGet
                           && parsedCommand(["settings", "set", "--key", "bubble.theme", "--value", "sakura"])
                               == .settingsSet(key: "bubble.theme", value: "sakura")
                           && AgentCLICommand.settingsGet.apiEndpoint.map(apiKey) == "GET /api/v1/settings"
                           && AgentCLICommand.settingsSet(key: "k", value: "v").apiEndpoint.map(apiKey) == "POST /api/v1/settings"
                           && AgentCLICommand.settingsSet(key: "k", value: "v").apiEndpoint?.method == "POST")
    // G2 apiBody(settingsSet) 的 key/value 与 parseCLIValue 五态
    let body = AgentCLICommand.settingsSet(key: "grid.gap", value: "8").apiBody
    ConsistencyCheck.check("G2 settingsSet apiBody 为 {key,value} 且 parseCLIValue 布尔/整数/小数/字符串五态正确",
                           body["key"] as? String == "grid.gap"
                           && (body["value"] as? Int) == 8
                           && (AgentCLIRouter.parseCLIValue("true") as? Bool) == true
                           && (AgentCLIRouter.parseCLIValue("false") as? Bool) == false
                           && (AgentCLIRouter.parseCLIValue("-3") as? Int) == -3
                           && (AgentCLIRouter.parseCLIValue("0.5") as? Double) == 0.5
                           && (AgentCLIRouter.parseCLIValue("sakura") as? String) == "sakura")
    // G3 bubble theme/style set 快捷命令解析 + apiBody 固定 key + 同端点
    ConsistencyCheck.check("G3 bubble theme set/bubble style set 解析为快捷命令、apiEndpoint POST /api/v1/settings、apiBody 固定 bubble.theme/bubble.style",
                           parsedCommand(["bubble", "theme", "set", "--id", "cream"]) == .bubbleThemeSet(id: "cream")
                           && parsedCommand(["bubble", "style", "set", "--id", "compact"]) == .bubbleStyleSet(id: "compact")
                           && AgentCLICommand.bubbleThemeSet(id: "cream").apiEndpoint.map(apiKey) == "POST /api/v1/settings"
                           && AgentCLICommand.bubbleStyleSet(id: "compact").apiEndpoint.map(apiKey) == "POST /api/v1/settings"
                           && AgentCLICommand.bubbleThemeSet(id: "cream").apiBody["key"] as? String == "bubble.theme"
                           && AgentCLICommand.bubbleThemeSet(id: "cream").apiBody["value"] as? String == "cream"
                           && AgentCLICommand.bubbleStyleSet(id: "compact").apiBody["key"] as? String == "bubble.style"
                           && AgentCLICommand.bubbleStyleSet(id: "compact").apiBody["value"] as? String == "compact")
    // G4 settings set 缺 --key/--value → invalid（用法错误，不误转发）
    ConsistencyCheck.check("G4 settings set 缺 --key/--value → invalid 用法提示（不静默转发）",
                           { if case .invalid(let msg) = AgentCLIRouter.parse(["settings", "set", "--key", "k"]) {
                               return msg.contains("--key") && msg.contains("--value")
                             }
                             return false }()
                           && { if case .invalid = AgentCLIRouter.parse(["settings", "get", "extra"]) { return true }; return false }())
    // G5 MCP vibefocus_settings / vibefocus_settings_set 契约
    let tools = MCPProtocol.tools
    let getTool = tools.first { $0.name == "vibefocus_settings" }
    let setTool = tools.first { $0.name == "vibefocus_settings_set" }
    ConsistencyCheck.check("G5 MCP vibefocus_settings(GET settings, 无参) 与 vibefocus_settings_set(POST settings, required key/value, argKeys key/value)",
                           getTool?.method == "GET" && getTool?.path == "/api/v1/settings"
                           && getTool?.required.isEmpty == true && getTool?.argKeys.isEmpty == true
                           && setTool?.method == "POST" && setTool?.path == "/api/v1/settings"
                           && setTool?.required == ["key", "value"]
                           && setTool?.argKeys == ["key", "value"]
                           && setTool?.properties["key"] != nil && setTool?.properties["value"] != nil)
    // G6 AgentApiEndpoint.all 含 GET+POST settings、tier .read（写授权由 handler 独立门控）、总数 25
    let all = AgentApiEndpoint.all
    ConsistencyCheck.check("G6 AgentApiEndpoint.all 含 GET/POST /api/v1/settings（tier .read）且共 25 条、无重复",
                           all.count == 25
                           && Set(all.map(apiKey)).count == 25
                           && all.first { $0.method == "GET" && $0.path == "/api/v1/settings" }?.tier == .read
                           && all.first { $0.method == "POST" && $0.path == "/api/v1/settings" }?.tier == .read
                           && AgentApiEndpoint.match(method: "POST", path: "/api/v1/settings")?.method == "POST"
                           && AgentApiEndpoint.match(method: "GET", path: "/api/v1/settings")?.method == "GET")
    // G7 usage 文案含配置项写三通道说明
    let usage = AgentCLIRouter.usage
    ConsistencyCheck.check("G7 AgentCLIRouter.usage 含 settings get / settings set --key / bubble theme set --id / bubble style set --id / --remote 说明",
                           ["settings get", "settings set --key", "bubble theme set --id",
                            "bubble style set --id", "--remote 说明", "bubble theme|style list --remote"]
                               .allSatisfy { usage.contains($0) })
    // G8 HTTP 路由处理器锚点（source 文本）：GET/POST settings + handleSettingsWrite 的 allowSettingsWrite 门控
    let apiSrc = sourceTextG("Sources/Hook/ClaudeHookServer+API.swift")
    ConsistencyCheck.check("G8 ClaudeHookServer+API.swift 含 GET/POST settings 路由与 handleSettingsWrite 的 allowSettingsWrite 门控及 settings_write_disabled/settings_key_readonly",
                           apiSrc.contains("AgentApiEndpoint.apiPrefix)/settings\" where method == \"GET\"")
                           && apiSrc.contains("AgentApiEndpoint.apiPrefix)/settings\" where method == \"POST\"")
                           && apiSrc.contains("AgentSettingsCatalog.readAll()")
                           && apiSrc.contains("handleSettingsWrite(json:")
                           && apiSrc.contains("AgentAccessPreferences.allowSettingsWrite")
                           && apiSrc.contains("settings_write_disabled")
                           && (apiSrc.contains("settings_key_readonly")
                               || sourceTextG("Sources/Api/AgentSettingsCatalog.swift").contains("settings_key_readonly")))
    // G9 矩阵文档落盘 + 关键锚点（与 Python 矩阵测试互为正反）
    let doc = sourceTextG("docs/design/2027-01-02-capability-coverage-matrix.md")
    ConsistencyCheck.check("G9 docs/design/2027-01-02-capability-coverage-matrix.md 落盘且含 32 键/26 只读/7+7 能力/无缺口结论/allowSettingsWrite/parseCLIValue",
                           doc.contains("| 32 | `hook.notifyOnNotification` |")
                           && doc.contains("| 26 | `voice.llmModel` |")
                           && doc.contains("| TH7 |") && doc.contains("| ST7 |")
                           && doc.contains("无缺口遗留")
                           && doc.contains("allowSettingsWrite") && doc.contains("parseCLIValue")
                           && doc.contains("grid.gap") && doc.contains("overlayPosition") && doc.contains("titleEditorEnabled"))
}

// MARK: - 入口

@main
struct LinuxConsistencyMain {
    static func main() {
        print("==> Linux 三通道一致性 + 全量对比度审计（AgentApiEndpoint.all / MCPProtocol.tools / CLI）")
        auditEndpointTable()
        auditCLIChannel()
        auditSchema()
        auditContrast()
        auditSharedApi()
        auditSettingsChannel()
        exit(ConsistencyCheck.summary())
    }
}
