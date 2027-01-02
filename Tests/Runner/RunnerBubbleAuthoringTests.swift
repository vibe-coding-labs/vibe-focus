import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerBubbleAuthoringTests.swift — 第五十轮 T4：
// Agent 可自建/校验/应用主题与样式——`bubble theme|style create|validate|template|export`
// 的 Router 解析矩阵、usage 文案、本地执行（隔离 home + 捕获 stdout，零生产 home 写入）、
// AgentSettingsCatalog 新 token 字段、AgentOnboarding 字段表与可照抄模板。
// Linux 上仅做 swiftc -parse；真跑需 macOS 门禁。

extension RunnerHarness {
    func runBubbleAuthoringTests() {
        func invalid(_ o: AgentCLIParseOutcome) -> Bool {
            if case .invalid = o { return true }
            return false
        }

        // MARK: T4-1. Router 解析矩阵（8 个子命令合法/非法/usage）
        do {
            check("t4: bubble theme template 解析（多余参数 invalid）",
                  AgentCLIRouter.parse(["bubble", "theme", "template"]) == .command(.bubbleThemeTemplate)
                  && AgentCLIRouter.parse(["bubble", "style", "template"]) == .command(.bubbleStyleTemplate)
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "template", "x"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "style", "template", "x"])))
            check("t4: bubble theme validate 无参 / --file / --stdin",
                  AgentCLIRouter.parse(["bubble", "theme", "validate"])
                      == .command(.bubbleThemeValidate(file: nil, stdin: false))
                  && AgentCLIRouter.parse(["bubble", "theme", "validate", "--file", "/tmp/a.json"])
                      == .command(.bubbleThemeValidate(file: "/tmp/a.json", stdin: false))
                  && AgentCLIRouter.parse(["bubble", "theme", "validate", "--stdin"])
                      == .command(.bubbleThemeValidate(file: nil, stdin: true))
                  && AgentCLIRouter.parse(["bubble", "style", "validate", "--file", "/tmp/s.json"])
                      == .command(.bubbleStyleValidate(file: "/tmp/s.json", stdin: false))
                  && AgentCLIRouter.parse(["bubble", "style", "validate", "--stdin"])
                      == .command(.bubbleStyleValidate(file: nil, stdin: true)))
            check("t4: bubble theme validate 非法组合 invalid（互斥/重复/未知/空值/缺值）",
                  invalid(AgentCLIRouter.parse(["bubble", "theme", "validate", "--file", "a", "--stdin"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "validate", "--file", "a", "--file", "b"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "validate", "--file"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "validate", "--file", "--stdin"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "validate", "--file", ""]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "validate", "--stdin", "--stdin"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "validate", "--bad"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "style", "validate", "--file", "a", "--stdin"])))
            check("t4: bubble theme export --id / --file / --stdin 及组合",
                  AgentCLIRouter.parse(["bubble", "theme", "export"])
                      == .command(.bubbleThemeExport(id: nil, file: nil, stdin: false))
                  && AgentCLIRouter.parse(["bubble", "theme", "export", "--id", "mono"])
                      == .command(.bubbleThemeExport(id: "mono", file: nil, stdin: false))
                  && AgentCLIRouter.parse(["bubble", "theme", "export", "--file", "/tmp/t.json"])
                      == .command(.bubbleThemeExport(id: nil, file: "/tmp/t.json", stdin: false))
                  && AgentCLIRouter.parse(["bubble", "theme", "export", "--id", "x", "--stdin"])
                      == .command(.bubbleThemeExport(id: "x", file: nil, stdin: true))
                  && AgentCLIRouter.parse(["bubble", "style", "export", "--id", "compact"])
                      == .command(.bubbleStyleExport(id: "compact", file: nil, stdin: false)))
            check("t4: bubble theme export 非法组合 invalid",
                  invalid(AgentCLIRouter.parse(["bubble", "theme", "export", "--file", "a", "--stdin"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "export", "--id"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "export", "--id", "a", "--id", "b"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "export", "--id", "--stdin"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "export", "--badflag"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "style", "export", "--file", "a", "--file", "b"])))
            check("t4: bubble theme report --id / --file / --stdin 及非法组合 invalid",
                  AgentCLIRouter.parse(["bubble", "theme", "report"])
                      == .command(.bubbleThemeReport(id: nil, file: nil, stdin: false))
                  && AgentCLIRouter.parse(["bubble", "theme", "report", "--id", "morandi"])
                      == .command(.bubbleThemeReport(id: "morandi", file: nil, stdin: false))
                  && AgentCLIRouter.parse(["bubble", "theme", "report", "--file", "/tmp/t.json"])
                      == .command(.bubbleThemeReport(id: nil, file: "/tmp/t.json", stdin: false))
                  && AgentCLIRouter.parse(["bubble", "theme", "report", "--id", "x", "--stdin"])
                      == .command(.bubbleThemeReport(id: "x", file: nil, stdin: true))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "report", "--file", "a", "--stdin"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "report", "--id"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "report", "--badflag"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "style", "report"])))
            check("t4: bubble theme create 完整参数解析",
                  AgentCLIRouter.parse(["bubble", "theme", "create", "--id", "t1"])
                      == .command(.bubbleThemeCreate(id: "t1", name: nil, from: nil, sets: [],
                                                     file: nil, stdin: false))
                  && AgentCLIRouter.parse(["bubble", "theme", "create", "--id", "t1", "--name", "墨蓝",
                                           "--from", "cream", "--set", "accent=#1E7FC2", "--set", "style.barHeight=24"])
                      == .command(.bubbleThemeCreate(id: "t1", name: "墨蓝", from: "cream",
                                                     sets: ["accent=#1E7FC2", "style.barHeight=24"],
                                                     file: nil, stdin: false))
                  && AgentCLIRouter.parse(["bubble", "theme", "create", "--file", "/tmp/c.json", "--from", "paper"])
                      == .command(.bubbleThemeCreate(id: nil, name: nil, from: "paper", sets: [],
                                                     file: "/tmp/c.json", stdin: false))
                  && AgentCLIRouter.parse(["bubble", "style", "create", "--stdin"])
                      == .command(.bubbleStyleCreate(id: nil, name: nil, from: nil, sets: [],
                                                     file: nil, stdin: true)))
            check("t4: bubble theme create 非法参数 invalid（缺 id 入口/等号/空键/重复/未知）",
                  invalid(AgentCLIRouter.parse(["bubble", "theme", "create"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "create", "--name", "only"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "create", "--id", "x", "--set", "noeq"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "create", "--id", "x", "--set", "=x"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "create", "--id", "x", "--badflag"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "create", "--id", "x", "--file", "a", "--stdin"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "create", "--id", "x", "--id", "y"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "create", "--id", "x", "--name", "--from"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "style", "create", "--id", "x", "--set", "noeq"])))
            check("t4: bubble theme/style 未知子命令 invalid（usage 列出 8 子命令）",
                  invalid(AgentCLIRouter.parse(["bubble", "theme", "bogus"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "style", "bogus"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "style"])))
            check("t4: usage 覆盖 bubble create/validate/template/export（主题与样式）",
                  AgentCLIRouter.usage.contains("bubble theme template")
                  && AgentCLIRouter.usage.contains("bubble theme validate")
                  && AgentCLIRouter.usage.contains("bubble theme export")
                  && AgentCLIRouter.usage.contains("bubble theme create")
                  && AgentCLIRouter.usage.contains("bubble style template")
                  && AgentCLIRouter.usage.contains("bubble style validate")
                  && AgentCLIRouter.usage.contains("bubble style export")
                  && AgentCLIRouter.usage.contains("bubble style create")
                  && AgentCLIRouter.usage.contains("bubble theme report"))
            check("t4: 8 个新命令均为本地执行（apiEndpoint nil）",
                  AgentCLICommand.bubbleThemeTemplate.apiEndpoint == nil
                  && AgentCLICommand.bubbleThemeValidate(file: nil, stdin: false).apiEndpoint == nil
                  && AgentCLICommand.bubbleThemeExport(id: nil, file: nil, stdin: false).apiEndpoint == nil
                  && AgentCLICommand.bubbleThemeCreate(id: "x", name: nil, from: nil, sets: [],
                                                       file: nil, stdin: false).apiEndpoint == nil
                  && AgentCLICommand.bubbleStyleTemplate.apiEndpoint == nil
                  && AgentCLICommand.bubbleStyleValidate(file: nil, stdin: false).apiEndpoint == nil
                  && AgentCLICommand.bubbleStyleExport(id: nil, file: nil, stdin: false).apiEndpoint == nil
                  && AgentCLICommand.bubbleStyleCreate(id: "x", name: nil, from: nil, sets: [],
                                                       file: nil, stdin: false).apiEndpoint == nil
                  && AgentCLICommand.bubbleThemeReport(id: nil, file: nil, stdin: false).apiEndpoint == nil)

            // T4（CLI↔HTTP 对齐）：--remote 变体解析矩阵、端点/body 映射
            check("t4Remote: bubble theme|style list --remote 解析（其他组合 invalid）",
                  AgentCLIRouter.parse(["bubble", "theme", "list", "--remote"]) == .command(.remoteBubbleThemeList)
                  && AgentCLIRouter.parse(["bubble", "style", "list", "--remote"]) == .command(.remoteBubbleStyleList)
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "list", "--remote", "--remote"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "list", "--bad"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "style", "list", "--remote", "x"])))
            check("t4Remote: bubble theme|style validate --remote [--file|--stdin] 解析与非法组合",
                  AgentCLIRouter.parse(["bubble", "theme", "validate", "--remote"])
                      == .command(.remoteBubbleThemeValidate(file: nil, stdin: false))
                  && AgentCLIRouter.parse(["bubble", "theme", "validate", "--remote", "--file", "/tmp/a.json"])
                      == .command(.remoteBubbleThemeValidate(file: "/tmp/a.json", stdin: false))
                  && AgentCLIRouter.parse(["bubble", "style", "validate", "--remote", "--stdin"])
                      == .command(.remoteBubbleStyleValidate(file: nil, stdin: true))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "validate", "--remote", "--remote"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "validate", "--remote", "--file", "a", "--stdin"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "style", "validate", "--remote", "--bad"])))
            check("t4Remote: bubble theme|style export/report --remote 解析",
                  AgentCLIRouter.parse(["bubble", "theme", "export", "--remote", "--id", "morandi"])
                      == .command(.remoteBubbleThemeExport(id: "morandi", file: nil, stdin: false))
                  && AgentCLIRouter.parse(["bubble", "theme", "report", "--remote", "--id", "morandi"])
                      == .command(.remoteBubbleThemeReport(id: "morandi", file: nil, stdin: false))
                  && AgentCLIRouter.parse(["bubble", "style", "export", "--remote", "--stdin"])
                      == .command(.remoteBubbleStyleExport(id: nil, file: nil, stdin: true))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "export", "--remote", "--remote"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "report", "--remote", "--bad"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "style", "export", "--remote", "--file", "a", "--stdin"])))
            check("t4Remote: bubble theme|style create --remote 解析与非法组合",
                  AgentCLIRouter.parse(["bubble", "theme", "create", "--remote", "--id", "t1", "--from", "cream",
                                        "--set", "accent=#1E7FC2", "--set", "style.barHeight=24"])
                      == .command(.remoteBubbleThemeCreate(id: "t1", name: nil, from: "cream",
                                                           sets: ["accent=#1E7FC2", "style.barHeight=24"],
                                                           file: nil, stdin: false))
                  && AgentCLIRouter.parse(["bubble", "style", "create", "--remote", "--id", "s1"])
                      == .command(.remoteBubbleStyleCreate(id: "s1", name: nil, from: nil, sets: [],
                                                           file: nil, stdin: false))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "create", "--remote"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "create", "--remote", "--remote", "--id", "x"])))
            // T4：template --remote 转发到 POST /api/v1/bubble/{theme,style}/template
            check("t4Remote: bubble theme|style template --remote 解析（重复/杂参 invalid）",
                  AgentCLIRouter.parse(["bubble", "theme", "template", "--remote"]) == .command(.remoteBubbleThemeTemplate)
                  && AgentCLIRouter.parse(["bubble", "style", "template", "--remote"]) == .command(.remoteBubbleStyleTemplate)
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "template", "--remote", "--remote"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "template", "--remote", "--bad"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "style", "template", "--remote", "--remote"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "style", "template", "--bad"])))
            check("t4Remote: 11 个 remote 命令 apiEndpoint 精确映射 10 个 bubble 端点",
                  AgentCLICommand.remoteBubbleThemeList.apiEndpoint
                      == AgentApiEndpoint.match(method: "GET", path: "/api/v1/bubble/themes")
                  && AgentCLICommand.remoteBubbleStyleList.apiEndpoint
                      == AgentApiEndpoint.match(method: "GET", path: "/api/v1/bubble/styles")
                  && AgentCLICommand.remoteBubbleThemeTemplate.apiEndpoint
                      == AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/theme/template")
                  && AgentCLICommand.remoteBubbleStyleTemplate.apiEndpoint
                      == AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/style/template")
                  && AgentCLICommand.remoteBubbleThemeValidate(file: nil, stdin: false).apiEndpoint
                      == AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/theme/validate")
                  && AgentCLICommand.remoteBubbleStyleValidate(file: nil, stdin: false).apiEndpoint
                      == AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/style/validate")
                  && AgentCLICommand.remoteBubbleThemeExport(id: nil, file: nil, stdin: false).apiEndpoint
                      == AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/theme/export")
                  && AgentCLICommand.remoteBubbleThemeReport(id: nil, file: nil, stdin: false).apiEndpoint
                      == AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/theme/export")
                  && AgentCLICommand.remoteBubbleStyleExport(id: nil, file: nil, stdin: false).apiEndpoint
                      == AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/style/export")
                  && AgentCLICommand.remoteBubbleThemeCreate(id: "x", name: nil, from: nil, sets: [],
                                                             file: nil, stdin: false).apiEndpoint
                      == AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/theme/create")
                  && AgentCLICommand.remoteBubbleStyleCreate(id: "y", name: nil, from: nil, sets: [],
                                                             file: nil, stdin: false).apiEndpoint
                      == AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/style/create"))
            check("t4Remote: apiBody 控制键映射（list/template/validate 空、export id、report true、create id/name/from/sets）",
                  AgentCLICommand.remoteBubbleThemeList.apiBody.isEmpty
                  && AgentCLICommand.remoteBubbleStyleList.apiBody.isEmpty
                  && AgentCLICommand.remoteBubbleThemeTemplate.apiBody.isEmpty
                  && AgentCLICommand.remoteBubbleStyleTemplate.apiBody.isEmpty
                  && AgentCLICommand.remoteBubbleThemeValidate(file: nil, stdin: false).apiBody.isEmpty
                  && AgentCLICommand.remoteBubbleStyleValidate(file: nil, stdin: false).apiBody.isEmpty
                  && (AgentCLICommand.remoteBubbleThemeExport(id: "morandi", file: nil, stdin: false).apiBody["id"] as? String) == "morandi"
                  && AgentCLICommand.remoteBubbleThemeExport(id: nil, file: nil, stdin: false).apiBody.isEmpty
                  && (AgentCLICommand.remoteBubbleThemeReport(id: "x", file: nil, stdin: false).apiBody["report"] as? Bool) == true
                  && (AgentCLICommand.remoteBubbleThemeReport(id: "x", file: nil, stdin: false).apiBody["id"] as? String) == "x"
                  && (AgentCLICommand.remoteBubbleStyleExport(id: "compact", file: nil, stdin: false).apiBody["id"] as? String) == "compact"
                  && (AgentCLICommand.remoteBubbleThemeCreate(id: "t1", name: "墨蓝", from: "cream",
                                                              sets: ["accent=#1E7FC2"], file: nil, stdin: false).apiBody["id"] as? String) == "t1"
                  && (AgentCLICommand.remoteBubbleThemeCreate(id: "t1", name: "墨蓝", from: "cream",
                                                              sets: ["accent=#1E7FC2"], file: nil, stdin: false).apiBody["name"] as? String) == "墨蓝"
                  && (AgentCLICommand.remoteBubbleThemeCreate(id: "t1", name: "墨蓝", from: "cream",
                                                              sets: ["accent=#1E7FC2"], file: nil, stdin: false).apiBody["from"] as? String) == "cream"
                  && (AgentCLICommand.remoteBubbleThemeCreate(id: "t1", name: "墨蓝", from: "cream",
                                                              sets: ["accent=#1E7FC2"], file: nil, stdin: false).apiBody["sets"] as? [String]) == ["accent=#1E7FC2"]
                  && (AgentCLICommand.remoteBubbleStyleCreate(id: "s1", name: nil, from: "compact",
                                                              sets: ["barHeight=24"], file: nil, stdin: false).apiBody["from"] as? String) == "compact"
                  && (AgentCLICommand.remoteBubbleStyleCreate(id: "s1", name: nil, from: "compact",
                                                              sets: ["barHeight=24"], file: nil, stdin: false).apiBody["sets"] as? [String]) == ["barHeight=24"]
                  && AgentCLICommand.remoteBubbleStyleCreate(id: nil, name: nil, from: nil, sets: [],
                                                             file: nil, stdin: false).apiBody.isEmpty)
            check("t4Remote: usage 含 --remote 说明与 8 端点/授权门提示",
                  AgentCLIRouter.usage.contains("--remote")
                  && AgentCLIRouter.usage.contains("bubble theme|style list --remote")
                  && AgentCLIRouter.usage.contains("/api/v1/bubble/*")
                  && AgentCLIRouter.usage.contains("settings_write_disabled"))
        }

        // MARK: T4-2. 本地执行：template / list fields / create（原子写 0600 / 未知键保留 / 冲突拒绝）/ validate / export
        do {
            let isoHome = NSTemporaryDirectory() + "vf-t4-authoring-\(UUID().uuidString)"
            let vbDir = isoHome + "/.vibefocus"
            try? FileManager.default.createDirectory(atPath: vbDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: isoHome) }
            let fm = FileManager.default
            let themePath = vbDir + "/bubble-themes.json"
            let stylePath = vbDir + "/bubble-styles.json"
            func runCapture(_ command: AgentCLICommand) -> (Int32, [String: Any]) {
                let saved = dup(STDOUT_FILENO)
                let pipe = Pipe()
                dup2(pipe.fileHandleForWriting.fileDescriptor, STDOUT_FILENO)
                let code = AgentCLI.run(command, home: isoHome, preferCFPreferences: false)
                fflush(stdout)
                dup2(saved, STDOUT_FILENO)
                close(saved)
                pipe.fileHandleForWriting.closeFile()
                let raw = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                let obj = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any] ?? [:]
                return (code, obj)
            }
            func perms(_ path: String) -> Int {
                ((try? fm.attributesOfItem(atPath: path)[.posixPermissions]) as? Int) ?? -1
            }
            func writeFile(_ path: String, _ text: String) {
                try? text.write(toFile: path, atomically: true, encoding: .utf8)
            }

            // template
            let (tplCode, tplObj) = runCapture(.bubbleThemeTemplate)
            let tplThemes = tplObj["themes"] as? [[String: Any]] ?? []
            check("t4: bubble theme template 退 0 / 含 3 套示例 / _readme / version+parents+styleRef+style",
                  tplCode == AgentCLIExitCode.ok && tplThemes.count == 3
                  && tplObj["_readme"] != nil
                  && tplThemes.contains { ($0["id"] as? String) == "ocean" && ($0["version"] as? Int) == 1 }
                  && tplThemes.contains { ($0["id"] as? String) == "my-paper" && ($0["style"] as? [String: Any]) != nil
                      && ($0["styleParent"] as? String) == "compact" }
                  && tplThemes.contains { ($0["id"] as? String) == "ink-frame" && ($0["styleRef"] as? String) == "dense-hint" })
            let (stplCode, stplObj) = runCapture(.bubbleStyleTemplate)
            let stplStyles = stplObj["styles"] as? [[String: Any]] ?? []
            check("t4: bubble style template 退 0 / 含 2 套示例 / _readme / version+parents",
                  stplCode == AgentCLIExitCode.ok && stplStyles.count == 2
                  && stplObj["_readme"] != nil
                  && stplStyles.contains { ($0["id"] as? String) == "dense-hint" && ($0["version"] as? Int) == 1
                      && ($0["parents"] as? [String]) == ["compact", "standard"] }
                  && stplStyles.contains { ($0["id"] as? String) == "wide-relaxed" })

            // list 完整字段规范
            let (tlCode, tlObj) = runCapture(.bubbleThemeList)
            check("t4: bubble theme list 输出 fields(47) / spec(47)",
                  tlCode == AgentCLIExitCode.ok
                  && (tlObj["fields"] as? [String])?.count == 47
                  && (tlObj["spec"] as? [String: Any])?.count == 47)
            let (slCode, slObj) = runCapture(.bubbleStyleList)
            check("t4: bubble style list 输出 fields(100) / spec(100)",
                  slCode == AgentCLIExitCode.ok
                  && (slObj["fields"] as? [String])?.count == 100
                  && (slObj["spec"] as? [String: Any])?.count == 100)

            // create theme：首次 created + 0600 + resolved + 未知顶层键保留
            writeFile(themePath, ##"{"extraTop":{"k":1},"themes":[{"id":"keep-me","parent":"cream","myNote":"hi"}]}"##)
            let createCmd = AgentCLICommand.bubbleThemeCreate(
                id: "r-t-ink", name: "墨蓝", from: "cream",
                sets: ["accent=#1E7FC2", "background.light=#FFFFFF", "background.dark=#101418",
                       "style.barHeight=24", "styleParent=compact", "myCustomKey=hello"],
                file: nil, stdin: false)
            let (cCode, cObj) = runCapture(createCmd)
            let cResolved = cObj["resolved"] as? [String: Any]
            check("t4: theme create 退 0 / ok / action=created / 输出 warnings 含未知字段",
                  cCode == AgentCLIExitCode.ok && cObj["ok"] as? Bool == true
                  && cObj["action"] as? String == "created"
                  && cObj["id"] as? String == "r-t-ink"
                  && (cObj["warnings"] as? [String])?.contains("未知字段（myCustomKey），原样保留") == true
                  && (cObj["errors"] as? [String])?.isEmpty == true
                  && cObj["exitCode"] as? Int == 0)
            check("t4: theme create 写入 ~/.vibefocus/bubble-themes.json 0600",
                  fm.fileExists(atPath: themePath) && perms(themePath) == 0o600
                  && (cObj["path"] as? String) == themePath)
            check("t4: theme create resolved 反映新值（accent/background/style/parent/styleParent）",
                  (cResolved?["accent"] as? [String: Any])?["light"] as? String == "#1E7FC2"
                  && (cResolved?["background"] as? [String: Any])?["light"] as? String == "#FFFFFF"
                  && (cResolved?["background"] as? [String: Any])?["dark"] as? String == "#101418"
                  && (cResolved?["style"] as? [String: Any])?["barHeight"] as? Double == 24
                  && (cResolved?["styleParent"] as? String) == "compact"
                  && (cResolved?["parent"] as? String) == "cream")
            let savedThemeData = (try? Data(contentsOf: URL(fileURLWithPath: themePath))) ?? Data()
            let savedThemeObj = (try? JSONSerialization.jsonObject(with: savedThemeData)) as? [String: Any] ?? [:]
            let savedThemeList = savedThemeObj["themes"] as? [[String: Any]] ?? []
            check("t4: theme create 保留顶层未知键与旧条目未知键 + 写入自定义顶层键",
                  (savedThemeObj["extraTop"] as? [String: Any])?["k"] as? Int == 1
                  && savedThemeList.count == 2
                  && savedThemeList.contains { ($0["id"] as? String) == "keep-me" && ($0["myNote"] as? String) == "hi" }
                  && savedThemeList.contains { ($0["id"] as? String) == "r-t-ink" && ($0["myCustomKey"] as? String) == "hello" })

            // 同 id 再 create → updated 且条目数不变（同 id 替换）
            let (uCode, uObj) = runCapture(AgentCLICommand.bubbleThemeCreate(
                id: "r-t-ink", name: nil, from: "cream", sets: ["accent=#224466"],
                file: nil, stdin: false))
            let afterUpdate = ((try? JSONSerialization.jsonObject(
                with: Data(contentsOf: URL(fileURLWithPath: themePath)))) as? [String: Any])?["themes"] as? [[String: Any]] ?? []
            check("t4: theme create 同 id 再执行 → action=updated 且条目数不变",
                  uCode == AgentCLIExitCode.ok && uObj["action"] as? String == "updated"
                  && afterUpdate.count == 2
                  && (uObj["resolved"] as? [String: Any]).flatMap { ($0["accent"] as? [String: Any])?["light"] as? String } == "#224466")

            // 内置冲突：退 6 且不写文件
            let beforeConflict = (try? Data(contentsOf: URL(fileURLWithPath: themePath))) ?? Data()
            let (conflictCode, conflictObj) = runCapture(AgentCLICommand.bubbleThemeCreate(
                id: "cream", name: nil, from: "paper", sets: [], file: nil, stdin: false))
            let afterConflict = (try? Data(contentsOf: URL(fileURLWithPath: themePath))) ?? Data()
            check("t4: theme create 内置 id（cream）冲突 → 退 6 且文件未变",
                  conflictCode == AgentCLIExitCode.operationFailed && conflictObj["ok"] as? Bool == false
                  && (conflictObj["errors"] as? [String])?.contains("与内置主题冲突") == true
                  && conflictObj["exitCode"] as? Int == 6
                  && beforeConflict == afterConflict)

            // style create：0600 + resolved.barHeight
            let (scCode, scObj) = runCapture(AgentCLICommand.bubbleStyleCreate(
                id: "r-s-dense", name: nil, from: "compact", sets: ["barHeight=24", "showHint=true"],
                file: nil, stdin: false))
            check("t4: style create 退 0 / action=created / 0600 / resolved.barHeight=24",
                  scCode == AgentCLIExitCode.ok && scObj["ok"] as? Bool == true
                  && scObj["action"] as? String == "created"
                  && fm.fileExists(atPath: stylePath) && perms(stylePath) == 0o600
                  && (scObj["resolved"] as? [String: Any]).flatMap { $0["barHeight"] as? Double } == 24
                  && (scObj["resolved"] as? [String: Any]).flatMap { $0["showHint"] as? Bool } == true
                  && (scObj["resolved"] as? [String: Any]).flatMap { $0["parent"] as? String } == "compact")
            let (sconflictCode, sconflictObj) = runCapture(AgentCLICommand.bubbleStyleCreate(
                id: "standard", name: nil, from: "compact", sets: [], file: nil, stdin: false))
            check("t4: style create 内置 id（standard）冲突 → 退 6",
                  sconflictCode == AgentCLIExitCode.operationFailed
                  && (sconflictObj["errors"] as? [String])?.contains("与内置样式冲突") == true)

            // create --file（底稿 + 无 --id 用条目内 id）
            let inFile = isoHome + "/in-entry.json"
            writeFile(inFile, ##"{"id":"r-file-theme","parent":"sakura","accent":"#123456"}"##)
            let (fCode, fObj) = runCapture(AgentCLICommand.bubbleThemeCreate(
                id: nil, name: nil, from: nil, sets: ["styleRef=compact"], file: inFile, stdin: false))
            check("t4: theme create --file 路径（id 取自条目 + --set 叠加 + parent 沿用底稿）",
                  fCode == AgentCLIExitCode.ok && fObj["id"] as? String == "r-file-theme"
                  && (fObj["resolved"] as? [String: Any]).flatMap { $0["parent"] as? String } == "sakura"
                  && (fObj["resolved"] as? [String: Any]).flatMap { $0["styleRef"] as? String } == "compact")
            let (fMissingCode, fMissingObj) = runCapture(AgentCLICommand.bubbleThemeCreate(
                id: "r-x", name: nil, from: "cream", sets: [], file: isoHome + "/no-such.json", stdin: false))
            check("t4: theme create --file 不存在 → 退 6 文件不存在",
                  fMissingCode == AgentCLIExitCode.operationFailed
                  && (fMissingObj["errors"] as? [String])?.contains { $0.contains("文件不存在") } == true)

            // validate：用户文件（合法）+ 无参缺失 + --file 各状态
            let (vUserCode, vUserObj) = runCapture(AgentCLICommand.bubbleThemeValidate(file: nil, stdin: false))
            check("t4: validate 无参合法用户文件 → 退 0 / source=user / ok / entries 含用户 id",
                  vUserCode == AgentCLIExitCode.ok && vUserObj["source"] as? String == "user"
                  && vUserObj["ok"] as? Bool == true
                  && ((vUserObj["entries"] as? [String])?.contains("r-t-ink") == true)
                  && (vUserObj["count"] as? Int) == (vUserObj["entries"] as? [String])?.count
                  && (vUserObj["errors"] as? [String])?.isEmpty == true)
            let (sUserCode, sUserObj) = runCapture(AgentCLICommand.bubbleStyleValidate(file: nil, stdin: false))
            check("t4: style validate 无参合法用户文件 → 退 0 / entries 含 style id",
                  sUserCode == AgentCLIExitCode.ok && sUserObj["kind"] as? String == "style"
                  && (sUserObj["entries"] as? [String])?.contains("r-s-dense") == true)
            // 坏用户文件拒绝覆盖（挪到 validate 合法用户文件断言之后，避免污染上面的读盘）
            let themeBeforeBad = (try? String(contentsOfFile: themePath, encoding: .utf8)) ?? ""
            writeFile(themePath, "not-json")
            let (badFileCode, badFileObj) = runCapture(AgentCLICommand.bubbleThemeCreate(
                id: "r-t-x", name: nil, from: "cream", sets: [], file: nil, stdin: false))
            let badFileAfter = (try? String(contentsOfFile: themePath, encoding: .utf8)) ?? ""
            check("t4: theme create 遇坏用户文件 → 退 6 拒绝覆盖且原文件不变",
                  badFileCode == AgentCLIExitCode.operationFailed
                  && (badFileObj["errors"] as? [String])?.contains { $0.contains("拒绝覆盖") } == true
                  && themeBeforeBad != "not-json" && badFileAfter == "not-json")
            writeFile(themePath, themeBeforeBad)
            let validFile = isoHome + "/valid.json"
            writeFile(validFile, InputBubbleThemeCatalog.exampleJSON())
            let (vFileCode, vFileObj) = runCapture(AgentCLICommand.bubbleThemeValidate(file: validFile, stdin: false))
            check("t4: validate --file 合法模板 → 退 0 / source=file / count=3 / entries 排序",
                  vFileCode == AgentCLIExitCode.ok && vFileObj["source"] as? String == "file"
                  && vFileObj["count"] as? Int == 3
                  && (vFileObj["entries"] as? [String]) == ["ink-frame", "my-paper", "ocean"]
                  && (vFileObj["warnings"] as? [String])?.isEmpty == true)
            let missingFile = isoHome + "/definitely-missing.json"
            let (vMissCode, vMissObj) = runCapture(AgentCLICommand.bubbleThemeValidate(file: missingFile, stdin: false))
            check("t4: validate --file 不存在 → 退 6 文件不存在",
                  vMissCode == AgentCLIExitCode.operationFailed && vMissObj["ok"] as? Bool == false
                  && (vMissObj["errors"] as? [String])?.contains { $0.contains("文件不存在") } == true)
            let notJsonFile = isoHome + "/not-json.json"
            writeFile(notJsonFile, "not-json")
            let (vNJCode, vNJObj) = runCapture(AgentCLICommand.bubbleThemeValidate(file: notJsonFile, stdin: false))
            check("t4: validate --file 非法 JSON → 退 6 errors 含「不是合法 JSON」",
                  vNJCode == AgentCLIExitCode.operationFailed
                  && (vNJObj["errors"] as? [String])?.contains { $0.contains("不是合法 JSON") } == true)
            let badColorFile = isoHome + "/bad-color.json"
            writeFile(badColorFile, ##"{"themes":[{"id":"bad","parent":"cream","accent":"zzz"}]}"##)
            let (vBCCode, vBCObj) = runCapture(AgentCLICommand.bubbleThemeValidate(file: badColorFile, stdin: false))
            check("t4: validate 非法色 → 退 6 errors 含「色值非法」",
                  vBCCode == AgentCLIExitCode.operationFailed
                  && (vBCObj["errors"] as? [String])?.contains { $0.contains("色值非法") } == true)
            let clampFile = isoHome + "/clamp.json"
            writeFile(clampFile, ##"{"themes":[{"id":"big","parent":"cream","cornerRadius":999}]}"##)
            let (vClCode, vClObj) = runCapture(AgentCLICommand.bubbleThemeValidate(file: clampFile, stdin: false))
            check("t4: validate 越界 cornerRadius → 退 0 warnings 含「越界」且 entries 含 big",
                  vClCode == AgentCLIExitCode.ok && vClObj["ok"] as? Bool == true
                  && (vClObj["warnings"] as? [String])?.contains { $0.contains("越界") } == true
                  && (vClObj["errors"] as? [String])?.isEmpty == true
                  && (vClObj["entries"] as? [String])?.contains("big") == true)
            let badButtonFile = isoHome + "/bad-button.json"
            writeFile(badButtonFile, ##"{"themes":[{"id":"bb","parent":"cream","buttonStyle":"weird"}]}"##)
            let (vBtCode, vBtObj) = runCapture(AgentCLICommand.bubbleThemeValidate(file: badButtonFile, stdin: false))
            check("t4: validate 未知 buttonStyle → 退 6 errors 含「buttonStyle 未知」",
                  vBtCode == AgentCLIExitCode.operationFailed
                  && (vBtObj["errors"] as? [String])?.contains { $0.contains("buttonStyle 未知") } == true)
            let ghostParentFile = isoHome + "/ghost-parent.json"
            writeFile(ghostParentFile, ##"{"themes":[{"id":"m","parent":"ghost"}]}"##)
            let (vGpCode, vGpObj) = runCapture(AgentCLICommand.bubbleThemeValidate(file: ghostParentFile, stdin: false))
            check("t4: validate parent 缺失 → 退 6 errors 含「的 parent（」且 entries 含 m",
                  vGpCode == AgentCLIExitCode.operationFailed
                  && (vGpObj["errors"] as? [String])?.contains { $0.contains("的 parent（") } == true
                  && (vGpObj["entries"] as? [String])?.contains("m") == true)
            let cycleFile = isoHome + "/cycle.json"
            writeFile(cycleFile, ##"[{"id":"a","parent":"b"},{"id":"b","parent":"a"}]"##)
            let (vCyCode, vCyObj) = runCapture(AgentCLICommand.bubbleThemeValidate(file: cycleFile, stdin: false))
            check("t4: validate parent 成环 → 退 6 errors 含「parent 成环」",
                  vCyCode == AgentCLIExitCode.operationFailed
                  && (vCyObj["errors"] as? [String])?.contains { $0.contains("parent 成环") } == true)
            let multiFile = isoHome + "/multi.json"
            writeFile(multiFile, ##"{"themes":[{"id":"a"},{"id":"b"}]}"##)
            let (vDuCode, vDuObj) = runCapture(AgentCLICommand.bubbleStyleValidate(file: multiFile, stdin: false))
            check("t4: style validate 多条条目 → 退 6（恰好 1 条）",
                  vDuCode == AgentCLIExitCode.operationFailed
                  && (vDuObj["errors"] as? [String])?.contains { $0.contains("恰好包含 1 条条目") } == true)
            let styleClampFile = isoHome + "/style-clamp.json"
            writeFile(styleClampFile, ##"{"styles":[{"id":"s","parent":"compact","barHeight":9999}]}"##)
            let (vScCode, vScObj) = runCapture(AgentCLICommand.bubbleStyleValidate(file: styleClampFile, stdin: false))
            check("t4: style validate 越界 barHeight → 退 0 warnings 含「越界」",
                  vScCode == AgentCLIExitCode.ok && vScObj["ok"] as? Bool == true
                  && (vScObj["warnings"] as? [String])?.contains { $0.contains("越界") } == true
                  && (vScObj["kind"] as? String) == "style")
            let styleNJ = isoHome + "/style-nj.json"
            writeFile(styleNJ, "{oops")
            let (vSnjCode, vSnjObj) = runCapture(AgentCLICommand.bubbleStyleValidate(file: styleNJ, stdin: false))
            check("t4: style validate 非法 JSON → 退 6 且文件名前缀 bubble-styles.json",
                  vSnjCode == AgentCLIExitCode.operationFailed
                  && (vSnjObj["errors"] as? [String])?.contains { $0.contains("bubble-styles.json 不是合法 JSON") } == true)

            // validate 无参缺失用户文件（清空后）：ok true / count 0 / exitCode 0
            try? fm.removeItem(atPath: themePath)
            let (vNoneCode, vNoneObj) = runCapture(AgentCLICommand.bubbleThemeValidate(file: nil, stdin: false))
            check("t4: validate 无参且用户文件缺失 → 退 0 ok:true count:0 exitCode:0",
                  vNoneCode == AgentCLIExitCode.ok && vNoneObj["ok"] as? Bool == true
                  && vNoneObj["count"] as? Int == 0 && vNoneObj["exitCode"] as? Int == 0
                  && (vNoneObj["entries"] as? [String])?.isEmpty == true)

            // export：无参 / --id / --id 不存在 / --file
            let (eCode, eObj) = runCapture(AgentCLICommand.bubbleThemeExport(id: nil, file: nil, stdin: false))
            check("t4: theme export 无参 → 退 0 / fields 47 / spec 47 / resolved / exitCode 0 / 无 effective",
                  eCode == AgentCLIExitCode.ok && eObj["ok"] as? Bool == true
                  && (eObj["fields"] as? [String])?.count == 47
                  && (eObj["spec"] as? [String: Any])?.count == 47
                  && eObj["resolved"] is [String: Any]
                  && eObj["effective"] == nil
                  && eObj["exitCode"] as? Int == 0)
            let (eMonoCode, eMonoObj) = runCapture(AgentCLICommand.bubbleThemeExport(id: "mono", file: nil, stdin: false))
            check("t4: theme export --id mono → 退 0 / resolved.id=mono",
                  eMonoCode == AgentCLIExitCode.ok
                  && (eMonoObj["resolved"] as? [String: Any])?["id"] as? String == "mono")
            let (eGhostCode, eGhostObj) = runCapture(AgentCLICommand.bubbleThemeExport(id: "ghost", file: nil, stdin: false))
            check("t4: theme export --id 不存在 → 退 0 + warnings 含「不存在」",
                  eGhostCode == AgentCLIExitCode.ok
                  && (eGhostObj["warnings"] as? [String])?.contains { $0.contains("不存在") } == true)
            let (eFileCode, eFileObj) = runCapture(AgentCLICommand.bubbleThemeExport(id: nil, file: validFile, stdin: false))
            check("t4: theme export --file → 退 0 / resolved.id=ocean（首条模板）",
                  eFileCode == AgentCLIExitCode.ok
                  && (eFileObj["resolved"] as? [String: Any])?["id"] as? String == "ocean")
            let (seCode, seObj) = runCapture(AgentCLICommand.bubbleStyleExport(id: nil, file: nil, stdin: false))
            check("t4: style export 无参 → 退 0 / fields 100 / spec 100 / resolved + effective",
                  seCode == AgentCLIExitCode.ok && seObj["ok"] as? Bool == true
                  && (seObj["fields"] as? [String])?.count == 100
                  && (seObj["spec"] as? [String: Any])?.count == 100
                  && (seObj["resolved"] as? [String: Any])?["id"] as? String == "standard"
                  && (seObj["effective"] as? [String: Any]) != nil
                  && seObj["exitCode"] as? Int == 0)

            // T2 对比度审计：export/report 带 contrast 段；list 每行 quality；validate contrast 数组；
            // 低对比软 warnings 不阻止（exitCode 0）
            let (eMorCode, eMorObj) = runCapture(AgentCLICommand.bubbleThemeExport(id: "morandi", file: nil, stdin: false))
            let eMorContrast = eMorObj["contrast"] as? [String: Any]
            check("t2: theme export --id morandi → contrast 段（light/dark pairs + buttonLabel + lowCount 0 + minTextRatio>=4.5 + warnings 空）",
                  eMorCode == AgentCLIExitCode.ok && eMorObj["ok"] as? Bool == true
                  && eMorContrast?["id"] as? String == "morandi"
                  && (eMorContrast?["lowCount"] as? Int) == 0
                  && (eMorContrast?["minTextRatio"] as? Double ?? 0) >= 4.5
                  && ((eMorContrast?["light"] as? [String: Any])?["pairs"] as? [String: Any])?["text"] is [String: Any]
                  && ((eMorContrast?["dark"] as? [String: Any])?["pairs"] as? [String: Any])?["text"] is [String: Any]
                  && (eMorContrast?["light"] as? [String: Any])?["buttonLabel"] is [String: Any]
                  && (eMorObj["warnings"] as? [String])?.isEmpty == true
                  && eMorObj["exitCode"] as? Int == 0)
            let (eCreamCode, eCreamObj) = runCapture(AgentCLICommand.bubbleThemeExport(id: "cream", file: nil, stdin: false))
            let eCreamContrast = eCreamObj["contrast"] as? [String: Any]
            check("t2: theme export --id cream → contrast.lowCount==0 / warnings 空且退 0",
                  eCreamCode == AgentCLIExitCode.ok && eCreamObj["ok"] as? Bool == true
                  && eCreamContrast?["id"] as? String == "cream"
                  && (eCreamContrast?["lowCount"] as? Int) == 0
                  && (eCreamObj["warnings"] as? [String])?.isEmpty == true
                  && (eCreamObj["errors"] as? [String])?.isEmpty == true
                  && eCreamObj["exitCode"] as? Int == 0)
            let (se2Code, se2Obj) = runCapture(AgentCLICommand.bubbleStyleExport(id: "compact", file: nil, stdin: false))
            check("t2: style export 不含 contrast 段",
                  se2Code == AgentCLIExitCode.ok && se2Obj["contrast"] == nil)
            let (rpMorCode, rpMorObj) = runCapture(AgentCLICommand.bubbleThemeReport(id: "morandi", file: nil, stdin: false))
            check("t2: theme report --id morandi → report=true / contrast.id=morandi / lowCount 0 / warnings 空",
                  rpMorCode == AgentCLIExitCode.ok && rpMorObj["report"] as? Bool == true
                  && (rpMorObj["contrast"] as? [String: Any])?["id"] as? String == "morandi"
                  && (rpMorObj["contrast"] as? [String: Any])?["lowCount"] as? Int == 0
                  && (rpMorObj["warnings"] as? [String])?.isEmpty == true
                  && (rpMorObj["errors"] as? [String])?.isEmpty == true)
            let (rpCreamCode, rpCreamObj) = runCapture(AgentCLICommand.bubbleThemeReport(id: "cream", file: nil, stdin: false))
            check("t2: theme report --id cream → report=true / lowCount==0 / warnings 空且退 0",
                  rpCreamCode == AgentCLIExitCode.ok && rpCreamObj["report"] as? Bool == true
                  && (rpCreamObj["contrast"] as? [String: Any])?["id"] as? String == "cream"
                  && (rpCreamObj["contrast"] as? [String: Any])?["lowCount"] as? Int == 0
                  && (rpCreamObj["warnings"] as? [String])?.isEmpty == true
                  && (rpCreamObj["errors"] as? [String])?.isEmpty == true)
            let reportFile = isoHome + "/report-entry.json"
            writeFile(reportFile, ##"{"id":"r-report","parent":"morandi"}"##)
            let (rpFileCode, rpFileObj) = runCapture(AgentCLICommand.bubbleThemeReport(id: nil, file: reportFile, stdin: false))
            check("t2: theme report --file 单条 morandi 子主题 → contrast.id=r-report / lowCount 0 / minTextRatio>=4.5 / warnings 空",
                  rpFileCode == AgentCLIExitCode.ok && rpFileObj["report"] as? Bool == true
                  && (rpFileObj["contrast"] as? [String: Any])?["id"] as? String == "r-report"
                  && (rpFileObj["contrast"] as? [String: Any])?["lowCount"] as? Int == 0
                  && ((rpFileObj["contrast"] as? [String: Any])?["minTextRatio"] as? Double ?? 0) >= 4.5
                  && (rpFileObj["warnings"] as? [String])?.isEmpty == true)
            let rpMultiCode = AgentCLICommand.bubbleThemeReport(id: nil, file: validFile, stdin: false)
            let (rpMultiRet, rpMultiObj) = runCapture(rpMultiCode)
            check("t2: theme report --file 模板多条目 → 退 6 errors 含「恰好包含 1 条」",
                  rpMultiRet == AgentCLIExitCode.operationFailed
                  && (rpMultiObj["errors"] as? [String])?.contains { $0.contains("恰好包含 1 条") } == true)
            let (vFile2Code, vFile2Obj) = runCapture(AgentCLICommand.bubbleThemeValidate(file: validFile, stdin: false))
            let vContrasts = vFile2Obj["contrast"] as? [[String: Any]] ?? []
            check("t2: theme validate --file 模板 → contrast 数组 3 套全 lowCount 0 且 contrastWarnings 空 / warnings 空",
                  vFile2Code == AgentCLIExitCode.ok && vContrasts.count == 3
                  && vContrasts.allSatisfy { ($0["lowCount"] as? Int) == 0 }
                  && (vFile2Obj["contrastWarnings"] as? [String])?.isEmpty == true
                  && (vFile2Obj["warnings"] as? [String])?.isEmpty == true)
            let (tl2Code, tl2Obj) = runCapture(.bubbleThemeList)
            let tl2Rows = tl2Obj["themes"] as? [[String: Any]] ?? []
            check("t2: bubble theme list 每行带 quality 元数据（10 内置 minTextRatio>=4.5 / grade / lowCount）",
                  tl2Code == AgentCLIExitCode.ok && tl2Rows.count >= 10
                  && tl2Rows.allSatisfy { row in
                      guard let q = row["quality"] as? [String: Any] else { return false }
                      return (q["minTextRatio"] as? Double ?? 0) >= 4.5
                          && (q["grade"] as? String)?.isEmpty == false
                          && q["lowCount"] is Int
                  })
            // style create --file 已有条目（顶层数组形态）
            let styleInFile = isoHome + "/style-in.json"
            writeFile(styleInFile, ##"[{"id":"r-s-file","parent":"relaxed","rowSpacing":9}]"##)
            let (sfCode, sfObj) = runCapture(AgentCLICommand.bubbleStyleCreate(
                id: nil, name: nil, from: nil, sets: [], file: styleInFile, stdin: false))
            check("t4: style create --file（id 取自条目 + 数组形态输入）→ 退 0 / resolved.rowSpacing=9",
                  sfCode == AgentCLIExitCode.ok
                  && sfObj["id"] as? String == "r-s-file"
                  && (sfObj["resolved"] as? [String: Any]).flatMap { $0["rowSpacing"] as? Double } == 9
                  && (sfObj["resolved"] as? [String: Any]).flatMap { $0["parent"] as? String } == "relaxed")
        }

        // MARK: T4-3. SettingsCatalog token 清单 + AgentOnboarding 字段表 / 模板 / 3 步流
        do {
            MainActor.assumeIsolated {
                let all = AgentSettingsCatalog.readAll()
                let bubble = all["bubble"] as? [String: Any] ?? [:]
                check("t4: AgentSettingsCatalog bubble 段暴露 themeTokens(47) / styleTokens(100)",
                      (bubble["themeTokens"] as? [String])?.count == 47
                      && (bubble["styleTokens"] as? [String])?.count == 100
                      && (bubble["themeTokens"] as? [String])?.contains("styleRef") == true
                      && (bubble["styleTokens"] as? [String])?.contains("version") == true)
                check("t4: AgentSettingsCatalog bubble 段暴露 themeSchema / styleSchema（47/100 键）",
                      (bubble["themeSchema"] as? [String: Any])?.count == 47
                      && (bubble["styleSchema"] as? [String: Any])?.count == 100)
                check("t4: AgentSettingsCatalog bubble 段暴露 resolvedTheme / resolvedStyle / effectiveStyle / themeBinding",
                      (bubble["resolvedTheme"] as? [String: Any])?["id"] is String
                      && (bubble["resolvedTheme"] as? [String: Any])?.count == 47
                      && (bubble["resolvedStyle"] as? [String: Any])?["id"] is String
                      && (bubble["resolvedStyle"] as? [String: Any])?.count == 100
                      && (bubble["effectiveStyle"] as? [String: Any])?.count == 100
                      && (bubble["themeBinding"] as? [String: Any])?["kind"] is String)
            }
            let body = AgentOnboarding.generateBody(port: 39277, token: "tkdemo")
            let skill = AgentOnboarding.generateSKILLMarkdown(port: 39277, token: "tkdemo")
            check("t4: AgentOnboarding 命令面覆盖 8 个新子命令",
                  body.contains("bubble theme template") && body.contains("bubble theme create")
                  && body.contains("bubble theme validate") && body.contains("bubble theme export")
                  && body.contains("bubble style template") && body.contains("bubble style create")
                  && body.contains("bubble style validate") && body.contains("bubble style export"))
            check("t2: AgentOnboarding 命令面/说明含 bubble theme report 与对比度审计（WCAG/五件套面 warnings 不阻止）",
                  body.contains("bubble theme report") && body.contains("对比度审计")
                  && body.contains("WCAG") && body.contains("对比度偏低")
                  && skill.contains("bubble theme report"))
            check("t4: AgentOnboarding 字段表/模板/3 步流（47 / 100 / version / parents / styleRef / styleParent）",
                  body.contains("47") && body.contains("100")
                  && body.contains("version") && body.contains("parents")
                  && body.contains("styleRef") && body.contains("styleParent")
                  && body.contains("bubble-themes.json") && body.contains("bubble-styles.json")
                  && (body.contains("3 步") || body.contains("三步")
                      || (body.contains("1.") && body.contains("2.") && body.contains("3."))))
            check("t4: SKILL.md 与正文同源（含新子命令与文件说明）",
                  skill.contains("bubble theme create") && skill.contains("bubble style validate")
                  && skill.contains("bubble-themes.json") && skill.contains("bubble-styles.json")
                  && skill.contains(body))
            let exampleTheme = InputBubbleThemeCatalog.exampleJSON()
            let exampleStyle = InputBubbleStyleCatalog.exampleJSON()
            check("t4: exampleJSON 覆盖新字段示例（version/parents/styleRef/styleParent/style）",
                  exampleTheme.contains("\"version\"") && exampleTheme.contains("\"parents\"")
                  && exampleTheme.contains("\"styleRef\"") && exampleTheme.contains("\"styleParent\"")
                  && exampleTheme.contains("\"style\"")
                  && exampleStyle.contains("\"version\"") && exampleStyle.contains("\"parents\"")
                  && exampleStyle.contains("\"parent\""))
        }

        // MARK: T5. 三通道一致性回归 + 全量对比度审计（2027-01-02）
        do {
            typealias Contrast = InputBubbleThemeContrast
            func parsed(_ argv: [String]) -> AgentCLICommand? {
                if case .command(let c) = AgentCLIRouter.parse(argv) { return c }
                return nil
            }

            // A. 三通道映射：AgentApiEndpoint.all（25）↔ MCPProtocol.tools（25）↔ CLI 命令（可达集 25）
            let endpoints = AgentApiEndpoint.all
            let tools = MCPProtocol.tools
            let endpointKeys = endpoints.map { "\($0.method) \($0.path)" }
            let toolKeys = tools.map { "\($0.method) \($0.path)" }
            check("t5: AgentApiEndpoint.all 25 端点 / MCPProtocol.tools 25 工具，method+path 双向 1:1 无重复",
                  endpoints.count == 25 && tools.count == 25
                  && Set(endpointKeys).count == 25 && Set(toolKeys).count == 25
                  && Set(endpointKeys) == Set(toolKeys))
            let expectedBubbleTools: [String: String] = [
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
            let expectedBubbleEndpoints = Set(expectedBubbleTools.values)
            let bubbleTools = tools.filter { $0.name.hasPrefix("vibefocus_bubble_") }
            let bubbleToolMap = Dictionary(uniqueKeysWithValues: bubbleTools.map {
                ($0.name, "\($0.method) \($0.path)")
            })
            check("t5: bubble 10 个 MCP 工具 ↔ 10 个 bubble 端点 1:1（name → method+path，required 全空）",
                  bubbleTools.count == 10 && bubbleToolMap == expectedBubbleTools
                  && Set(endpointKeys.filter { $0.contains("/api/v1/bubble/") }) == expectedBubbleEndpoints
                  && bubbleTools.allSatisfy { $0.required.isEmpty })
            var toolMatchOK = true
            for t in tools {
                if AgentApiEndpoint.match(method: t.method, path: t.path) == nil { toolMatchOK = false }
                if !t.required.allSatisfy({ t.argKeys.contains($0) || t.properties[$0] != nil }) { toolMatchOK = false }
                if !endpoints.contains(where: { $0.method == t.method && $0.path == t.path }) { toolMatchOK = false }
            }
            check("t5: 每个 MCP 工具 path 经 AgentApiEndpoint.match 命中、端点有工具覆盖、required 均有描述",
                  toolMatchOK)

            // B. CLI 通道：旧 13 + bubble set 2 + --remote 11 + 本地直读 16；可达集 == 全部 25 端点
            let legacy: [(argv: [String], expected: AgentCLICommand, endpoint: String)] = [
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
            let remote: [(argv: [String], expected: AgentCLICommand, endpoint: String)] = [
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
            let localOnly: [(argv: [String], expected: AgentCLICommand, covers: String?)] = [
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
            var legacyOK = true
            var legacyKeys: [String] = []
            for item in legacy {
                guard let cmd = parsed(item.argv), cmd == item.expected,
                      let ep = cmd.apiEndpoint, "\(ep.method) \(ep.path)" == item.endpoint else { legacyOK = false; continue }
                legacyKeys.append(item.endpoint)
            }
            check("t5: 旧 CLI 13 条命令经 AgentCLIRouter.parse 解析且 apiEndpoint 指向预期端点", legacyOK)
            let bubbleSetOK = parsed(["bubble", "theme", "set", "--id", "cream"]) == .bubbleThemeSet(id: "cream")
                && parsed(["bubble", "style", "set", "--id", "standard"]) == .bubbleStyleSet(id: "standard")
                && parsed(["bubble", "theme", "set", "--id", "cream"])?.apiEndpoint == AgentApiEndpoint.match(method: "POST", path: "/api/v1/settings")
                && parsed(["bubble", "style", "set", "--id", "standard"])?.apiEndpoint == AgentApiEndpoint.match(method: "POST", path: "/api/v1/settings")
            check("t5: bubble theme/style set 解析为设置写命令（apiEndpoint == POST /api/v1/settings）", bubbleSetOK)
            var remoteOK = true
            var remoteKeys: Set<String> = []
            for item in remote {
                guard let cmd = parsed(item.argv), cmd == item.expected,
                      let ep = cmd.apiEndpoint, "\(ep.method) \(ep.path)" == item.endpoint else { remoteOK = false; continue }
                remoteKeys.insert(item.endpoint)
            }
            check("t5: CLI --remote 11 条命令解析且 apiEndpoint 指向 10 个 bubble 端点（去重 == 10）",
                  remoteOK && remoteKeys == expectedBubbleEndpoints && remoteKeys.count == 10)
            var localOK = true
            var localCovered: Set<String> = []
            for item in localOnly {
                guard let cmd = parsed(item.argv), cmd == item.expected, cmd.apiEndpoint == nil else { localOK = false; continue }
                if let covers = item.covers { localCovered.insert(covers) }
            }
            check("t5: 本地直读/本地执行 16 条命令解析且 apiEndpoint == nil；windows/sessions 覆盖两 GET",
                  localOK && localCovered == ["GET /api/v1/windows", "GET /api/v1/sessions"])
            let cliReachable = Set(legacyKeys).union(remoteKeys).union(localCovered)
            check("t5: CLI 可达端点全集 ∪ 本地直读覆盖 == AgentApiEndpoint.all 全部 25 条，无悬挂映射",
                  cliReachable == Set(endpointKeys) && cliReachable.count == 25
                  && Set(legacyKeys).union(remoteKeys).isSubset(of: Set(endpointKeys)))
            let usage = AgentCLIRouter.usage
            let usageMarkers = ["windows list", "sessions list", "snapshots list", "settings get",
                                "bubble theme list", "bubble theme set", "bubble style list", "bubble style set",
                                "bubble theme|style validate", "bubble theme|style export", "bubble theme report",
                                "bubble theme|style create", "list --remote", "--remote 说明", "help"]
            check("t5: AgentCLIRouter.usage 含全部关键子命令用法（含 --remote 说明）",
                  usageMarkers.allSatisfy { usage.contains($0) })

            // C. 字段 schema 对齐（fieldSchema 与文档字段 / Resources/schema properties）
            let themeFields = InputBubbleSpecFieldCatalog.themeFields
            let styleFields = InputBubbleSpecFieldCatalog.styleFields
            let themeSchema = InputBubbleSpecReport.fieldSchema(kind: .theme)
            let styleSchema = InputBubbleSpecReport.fieldSchema(kind: .style)
            check("t5: 字段清单 theme 47 / style 100；fieldSchema 键集 == 字段清单",
                  themeFields.count == 47 && styleFields.count == 100
                  && Set(themeSchema.keys) == Set(themeFields)
                  && Set(styleSchema.keys) == Set(styleFields))
            let repoRoot = ((#filePath as NSString).deletingLastPathComponent as NSString).deletingLastPathComponent
            let rootPath = (repoRoot as NSString).deletingLastPathComponent
            let themeProps = InputBubbleSpecFieldCatalog.schemaProperties(name: "bubble-theme", root: rootPath)
            let styleProps = InputBubbleSpecFieldCatalog.schemaProperties(name: "bubble-style", root: rootPath)
            check("t5: Resources/schema properties == 47 / 100 字段清单（仓库根由 #filePath 推导）",
                  themeProps == themeFields && themeProps?.count == 47
                  && styleProps == styleFields && styleProps?.count == 100)

            // D. 全量对比度审计：10 套内置主题 + 模板三套 + 样式 6 套
            let expectedLow: [String: Int] = [
                "cream": 0, "sakura": 0, "midnight": 0, "terminal": 0, "mono": 0,
                "paper": 0, "contrast": 0, "sunwarm": 0, "forest": 0, "morandi": 0
            ]
            let builtins = InputBubbleThemeCatalog.builtins
            var lowOK = builtins.count == 10 && Set(builtins.map(\.id)) == Set(expectedLow.keys)
            var textOK = true
            var coreOK = true
            var summaryOK = true
            var warnOK = true
            var classifyOK = true
            var gradeOK = true
            for spec in builtins {
                let a = Contrast.audit(spec)
                let lowCount = (a["lowCount"] as? Int) ?? -1
                if lowCount != expectedLow[spec.id] { lowOK = false }
                guard let minText = a["minTextRatio"] as? Double,
                      let minCore = a["minCoreRatio"] as? Double,
                      let light = a["light"] as? [String: Any],
                      let dark = a["dark"] as? [String: Any],
                      let lp = light["pairs"] as? [String: Any],
                      let dp = dark["pairs"] as? [String: Any],
                      let lr = (lp["text"] as? [String: Any])?["ratio"] as? Double,
                      let dr = (dp["text"] as? [String: Any])?["ratio"] as? Double,
                      let summary = a["summary"] as? [String: Int],
                      summary["AAA"] != nil, summary["AA"] != nil,
                      summary["AA大字"] != nil, summary["偏低"] != nil else {
                    textOK = false; coreOK = false; summaryOK = false; continue
                }
                if lr < 4.5 || dr < 4.5 || minText < 4.5 - 1e-9 { textOK = false }
                var observed = Double.greatestFiniteMagnitude
                for pair in [lp, dp] {
                    for name in Contrast.corePairNames {
                        if let r = (pair[name] as? [String: Any])?["ratio"] as? Double {
                            observed = min(observed, r)
                        } else { coreOK = false }
                    }
                }
                if abs(observed - minCore) > 0.02 { coreOK = false }
                if summary.values.reduce(0, +) != 12 { summaryOK = false }
                let warns = Contrast.lowContrastWarnings(for: a)
                if warns.count != lowCount || !warns.allSatisfy({ $0.hasPrefix("对比度偏低：") }) { warnOK = false }
                let split = InputBubbleSpecAuthoring.classify(kind: .theme, warnings: warns)
                if !split.errors.isEmpty || split.warnings.count != warns.count { classifyOK = false }
                let expectedGrade = Contrast.grade(for: minCore)
                if a["grade"] as? String != expectedGrade.rawValue
                    || a["gradeLabel"] as? String != expectedGrade.label { gradeOK = false }
            }
            check("t5: 10 套内置主题 lowCount 实测（含 buttonLabel）：10 套全 0",
                  lowOK)
            check("t5: 10 套内置主题亮/暗槽 text 对比度 >= 4.5、minCoreRatio == 五件套面最小值（±0.02）",
                  textOK && coreOK)
            check("t5: 每套 summary 四档齐全且合计 == 12（五件套面 10 + buttonLabel 2）", summaryOK)
            check("t5: lowContrastWarnings 条数 == lowCount、前缀「对比度偏低：」、classify 归 warnings 不归 errors",
                  warnOK && classifyOK)
            check("t5: grade / gradeLabel == grade(for: minCoreRatio)", gradeOK)

            let originalFonts = InputBubbleThemeCatalog.injectedFontFamilies
            InputBubbleThemeCatalog.injectedFontFamilies = ["Menlo", "Helvetica Neue"]
            defer { InputBubbleThemeCatalog.injectedFontFamilies = originalFonts }
            let template = MainActor.assumeIsolated {
                InputBubbleThemeCatalog.parseUserThemes(data: Data(InputBubbleThemeCatalog.exampleJSON().utf8))
            }
            var templateClean = template.themes.count == 3 && template.warnings.isEmpty
            for (_, spec) in template.themes {
                let a = Contrast.audit(spec)
                if (a["lowCount"] as? Int) != 0
                    || !Contrast.lowContrastWarnings(for: a).isEmpty { templateClean = false }
            }
            check("t5: 模板三套（ocean/my-paper/ink-frame）解析零 warnings 且对比度审计零低对比", templateClean)
            var styleEntryOK = InputBubbleStyleCatalog.builtins.count == 6
            for spec in InputBubbleStyleCatalog.builtins {
                let entry = InputBubbleSpecReport.styleEntry(spec)
                if entry.count != 100 || Set(entry.keys) != Set(styleFields) { styleEntryOK = false }
            }
            var themeEntryOK = true
            for spec in builtins {
                let entry = InputBubbleSpecReport.themeEntry(spec)
                if entry.count != 47 || Set(entry.keys) != Set(themeFields) { themeEntryOK = false }
            }
            check("t5: 6 套内置样式 styleEntry 100 字段 / 10 套内置主题 themeEntry 47 字段，键集 == 字段清单",
                  styleEntryOK && themeEntryOK)

            // E. AgentBubbleApi：list / validate / export 路径与 audit 闭环一致
            MainActor.assumeIsolated {
                let home = NSTemporaryDirectory() + "vf-t5-consistency-\(UUID().uuidString)"
                try? FileManager.default.createDirectory(atPath: home + "/.vibefocus", withIntermediateDirectories: true)
                defer {
                    try? FileManager.default.removeItem(atPath: home)
                    InputBubbleThemeFiles.homeOverride = nil
                    InputBubbleStyleFiles.homeOverride = nil
                }
                let themesList = AgentBubbleApi.listThemes(home: home)
                let themeRows = themesList["themes"] as? [[String: Any]] ?? []
                check("t5: AgentBubbleApi.listThemes 10 套 / fields 47 / spec 47，每行带 quality",
                      (themesList["count"] as? Int) == 10 && themeRows.count == 10
                      && (themesList["fields"] as? [String])?.count == 47
                      && (themesList["spec"] as? [String: Any])?.count == 47
                      && themeRows.allSatisfy { ($0["quality"] as? [String: Any])?["lowCount"] is Int })
                let stylesList = AgentBubbleApi.listStyles(home: home)
                check("t5: AgentBubbleApi.listStyles 6 套 / fields 100 / spec 100",
                      (stylesList["count"] as? Int) == 6
                      && (stylesList["fields"] as? [String])?.count == 100
                      && (stylesList["spec"] as? [String: Any])?.count == 100)
                let vTheme = AgentBubbleApi.validate(
                    kind: .theme, source: "runner",
                    data: Data(InputBubbleThemeCatalog.exampleJSON().utf8), home: home)
                let contrastRows = vTheme["contrast"] as? [[String: Any]] ?? []
                check("t5: validate(theme 模板) ok / contrast 3 条 lowCount 全 0 / contrastWarnings 空 / exitCode 0",
                      (vTheme["ok"] as? Bool) == true
                      && (vTheme["errors"] as? [String])?.isEmpty == true
                      && contrastRows.count == 3
                      && contrastRows.allSatisfy { ($0["lowCount"] as? Int) == 0 }
                      && (vTheme["contrastWarnings"] as? [String])?.isEmpty == true
                      && (vTheme["exitCode"] as? Int) == 0)
                let vStyle = AgentBubbleApi.validate(
                    kind: .style, source: "runner",
                    data: Data(InputBubbleStyleCatalog.exampleJSON().utf8), home: home)
                check("t5: validate(style 模板) ok / 零 errors / 无 contrast 与 contrastWarnings 键",
                      (vStyle["ok"] as? Bool) == true
                      && (vStyle["errors"] as? [String])?.isEmpty == true
                      && vStyle["contrast"] == nil && vStyle["contrastWarnings"] == nil)
                let creamData = try? JSONSerialization.data(withJSONObject: ["themes": [["id": "cream"]]])
                let vCream = AgentBubbleApi.validate(kind: .theme, source: "runner",
                                                     data: creamData ?? Data(), home: home)
                let creamRow = (vCream["contrast"] as? [[String: Any]])?.first
                let specLow = InputBubbleThemeCatalog.builtins.first { $0.id == "cream" }
                    .flatMap { Contrast.audit($0)["lowCount"] as? Int } ?? -1
                check("t5: validate 单条 cream record 的 contrast.lowCount == audit(spec).lowCount（0）且 warnings 同数",
                      (vCream["ok"] as? Bool) == true
                      && creamRow?["id"] as? String == "cream"
                      && (creamRow?["lowCount"] as? Int) == specLow && specLow == 0
                      && (vCream["contrastWarnings"] as? [String])?.count == specLow)
                let expTheme = AgentBubbleApi.export(kind: .theme, id: "cream", recordData: nil, report: true, home: home)
                let expStyle = AgentBubbleApi.export(kind: .style, id: "compact", recordData: nil, report: true, home: home)
                check("t5: export theme cream 带 contrast 段（lowCount 0）；export style compact 不含 contrast 段",
                      (expTheme["ok"] as? Bool) == true
                      && ((expTheme["contrast"] as? [String: Any])?["lowCount"] as? Int) == 0
                      && expStyle["contrast"] == nil)
            }
        }

        // MARK: T6. 主题设计准则与内置资产全量审计（2027-01-02）
        // 对应 docs/design/2027-01-02-bubble-theme-design-guidelines.md（G1~G8 + §3/§4 实测表）；
        // 与 Linux Tests/Linux/PureLogicTests.swift 的 t6DesignAuditTests 同口径。
        do {
            typealias Contrast = InputBubbleThemeContrast
            let themes = InputBubbleThemeCatalog.builtins
            let themeIDs = ["cream", "sakura", "midnight", "terminal", "paper", "mono",
                            "contrast", "sunwarm", "forest", "morandi"]
            let expectedLow: [String: Int] = [
                "cream": 0, "sakura": 0, "midnight": 0, "terminal": 0, "mono": 0,
                "paper": 0, "contrast": 0, "sunwarm": 0, "forest": 0, "morandi": 0
            ]
            let expectedMinCore: [String: Double] = [
                "cream": 3.08, "sakura": 3.06, "midnight": 3.08, "terminal": 3.11, "paper": 4.10,
                "mono": 3.07, "contrast": 8.77, "sunwarm": 4.51, "forest": 4.78, "morandi": 4.59
            ]
            let expectedMinRatio: [String: Double] = [
                "cream": 3.08, "sakura": 3.06, "midnight": 3.08, "terminal": 3.11, "paper": 4.10,
                "mono": 3.07, "contrast": 8.77, "sunwarm": 4.51, "forest": 4.78, "morandi": 4.59
            ]
            let expectedMinText: [String: Double] = [
                "cream": 10.48, "sakura": 10.87, "midnight": 13.49, "terminal": 14.45,
                "paper": 16.57, "mono": 12.17, "contrast": 21.0, "sunwarm": 12.36,
                "forest": 12.70, "morandi": 10.10
            ]
            let expectedGrade: [String: String] = [
                "cream": "AA大字", "sakura": "AA大字", "midnight": "AA大字", "terminal": "AA大字",
                "paper": "AA大字", "mono": "AA大字", "contrast": "AAA", "sunwarm": "AA",
                "forest": "AA", "morandi": "AA"
            ]
            let expectedStyle: [String: String] = [
                "cream": "gradientPill", "sakura": "gradientPill", "sunwarm": "gradientPill",
                "midnight": "solidRounded", "mono": "solidRounded", "forest": "solidRounded",
                "paper": "outline", "morandi": "outline", "terminal": "square", "contrast": "square"
            ]
            let expectedRadius: [String: CGFloat] = [
                "cream": 14, "sakura": 16, "midnight": 10, "terminal": 4, "paper": 6,
                "mono": 9, "contrast": 0, "sunwarm": 14, "forest": 12, "morandi": 10
            ]
            let defaultHeading: [CGFloat] = [20, 17, 15, 14, 13, 12]
            let sunwarmHeading: [CGFloat] = [22, 18, 16, 14.5, 13.5, 12.5]
            let boldAccent: [String: (Int, Int)] = [
                "contrast": (4, 2), "sunwarm": (4, 2), "forest": (4, 3), "morandi": (5, 2)
            ]

            // G1：10 套主题 × 12 色槽亮暗双槽非空、背景 hex 全不同
            check("t6: 10 套内置主题 id 顺序与 knownThemeIDs 一致",
                  themes.map(\.id) == themeIDs && InputBubbleThemeCatalog.knownThemeIDs == themeIDs)
            let allPairs: [(String, ThemeColorPair)] = themes.flatMap { s in
                [
                    ("\(s.id).background", s.background), ("\(s.id).border", s.border),
                    ("\(s.id).accent", s.accent), ("\(s.id).accentPeach", s.accentPeach),
                    ("\(s.id).text", s.text), ("\(s.id).dim", s.dim),
                    ("\(s.id).hint", s.hint), ("\(s.id).codeBackground", s.codeBackground),
                    ("\(s.id).draftBadge", s.draftBadge), ("\(s.id).rowFill", s.rowFill),
                    ("\(s.id).rowBorder", s.rowBorder), ("\(s.id).buttonText", s.buttonText)
                ]
            }
            check("t6: G1 10 套 × 12 色槽（含 buttonText）亮/暗双槽非空 #RRGGBB（120 对）",
                  allPairs.count == 120 && allPairs.allSatisfy { _, p in
                      p.light.hexString.hasPrefix("#") && p.light.hexString.count == 7
                          && p.dark.hexString.hasPrefix("#") && p.dark.hexString.count == 7
                  })
            check("t6: G1 10 套内置背景亮暗 hex 全部不同（含 terminal #101410/#050805）",
                  themes.allSatisfy { $0.background.light.hexString != $0.background.dark.hexString })
            check("t6: G1 除 terminal 外 9 套背景亮暗相对亮度差 > 0.1；背景 alpha ∈ 0.9...1.0",
                  themes.filter { $0.id != "terminal" }.allSatisfy { s in
                      abs(Contrast.relativeLuminance(s.background.light)
                          - Contrast.relativeLuminance(s.background.dark)) > 0.1
                  } && themes.allSatisfy { $0.backgroundAlpha >= 0.9 && $0.backgroundAlpha <= 1.0 })

            // G2/G3：对比度实测表 + 低对比口径（T1 治理后合计 0）
            var textOK = true
            var minBad: [String] = []
            var lowBad: [String] = []
            var gradeBad: [String] = []
            var pairsOK = true
            for s in themes {
                let a = Contrast.audit(s)
                let mt = (a["minTextRatio"] as? Double) ?? -1
                let minCore = (a["minCoreRatio"] as? Double) ?? -1
                let minR = (a["minRatio"] as? Double) ?? -1
                if abs(mt - (expectedMinText[s.id] ?? -99)) > 0.011 { minBad.append("\(s.id).text") }
                if abs(minCore - (expectedMinCore[s.id] ?? -99)) > 0.011 { minBad.append("\(s.id).core") }
                if abs(minR - (expectedMinRatio[s.id] ?? -99)) > 0.011 { minBad.append("\(s.id).min") }
                if mt < 4.5 { textOK = false }
                if let l = (a["light"] as? [String: Any])?["pairs"] as? [String: Any],
                   let d = (a["dark"] as? [String: Any])?["pairs"] as? [String: Any] {
                    for pairs in [l, d] {
                        guard let tr = (pairs["text"] as? [String: Any])?["ratio"] as? Double else {
                            textOK = false; continue
                        }
                        if tr < 4.5 { textOK = false }
                        for name in Contrast.corePairNames where pairs[name] == nil {
                            pairsOK = false
                        }
                    }
                } else { pairsOK = false }
                if (a["lowCount"] as? Int) != expectedLow[s.id] { lowBad.append("\(s.id)") }
                let lowPairs = (a["lowPairs"] as? [[String: Any]]) ?? []
                if lowPairs.count != ((a["lowCount"] as? Int) ?? -1) { pairsOK = false }
                for p in lowPairs {
                    if let r = p["ratio"] as? Double, r >= Contrast.lowWarningThreshold { pairsOK = false }
                    if p["name"] as? String == nil || p["slot"] as? String == nil { pairsOK = false }
                }
                if (a["grade"] as? String) != expectedGrade[s.id] { gradeBad.append("\(s.id)") }
            }
            let totalLow = themes.reduce(0) { $0 + ((Contrast.audit($1)["lowCount"] as? Int) ?? 0) }
            let lowNames = Set(themes.flatMap { s in
                ((Contrast.audit(s)["lowPairs"] as? [[String: Any]]) ?? []).compactMap { $0["name"] as? String }
            })
            check("t6: G2 10 套 text 亮暗 >= 4.5、minTextRatio/minCoreRatio/minRatio 实测表吻合（偏差=\(minBad)）",
                  textOK && minBad.isEmpty)
            check("t6: G3 lowCount 实测表 + 五件套面齐全 + lowPairs<3 且条数一致 + 低项为空集",
                  lowBad.isEmpty && pairsOK && totalLow == 0
                  && lowNames.isEmpty)
            check("t6: G3 overall grade 实测：偏低 0 / AA大字 6 / AA 3 / AAA 1（偏差=\(gradeBad)）",
                  gradeBad.isEmpty && themes.count == 10)
            let paperWarn = Contrast.lowContrastWarnings(for: Contrast.audit(themes.first { $0.id == "paper" }!))
            let creamWarn = Contrast.lowContrastWarnings(for: Contrast.audit(themes.first { $0.id == "cream" }!))
            check("t6: G3 warnings：paper 与 cream 均空",
                  paperWarn.isEmpty && creamWarn.isEmpty)

            // G4/G5/G6：按钮形并集、字体家族与角色解析、标题刻度
            let styleBad = themes.filter { expectedStyle[$0.id] != $0.buttonStyle.rawValue }.map(\.id)
            check("t6: G4 buttonStyle 实测表吻合、并集 == BubbleButtonStyle.allCases 4 种、分布 3/3/2/2",
                  styleBad.isEmpty && Set(themes.map(\.buttonStyle)) == Set(BubbleButtonStyle.allCases)
                  && themes.filter { $0.buttonStyle == .gradientPill }.count == 3
                  && themes.filter { $0.buttonStyle == .solidRounded }.count == 3
                  && themes.filter { $0.buttonStyle == .outline }.count == 2
                  && themes.filter { $0.buttonStyle == .square }.count == 2)
            let origFonts = InputBubbleThemeCatalog.injectedFontFamilies
            InputBubbleThemeCatalog.injectedFontFamilies = ["Menlo", "Helvetica Neue", "SF Mono"]
            defer { InputBubbleThemeCatalog.injectedFontFamilies = origFonts }
            let named = themes.compactMap { $0.font.family }.sorted()
            let famAvail = themes.allSatisfy { s in
                (s.font.family.map { InputBubbleThemeCatalog.isAvailableFontFamily($0) } ?? true)
                    && (s.resolvedFont(role: .body).family.map {
                        InputBubbleThemeCatalog.isAvailableFontFamily($0)
                    } ?? true)
            }
            let roleIDs = Set(themes.filter { !$0.roleFonts.isEmpty }.map(\.id))
            let titleHintResolved = themes.allSatisfy { s in
                s.roleFonts["title"] != nil && s.roleFonts["hint"] != nil
                    && s.resolvedFont(role: .title).size > 0 && s.resolvedFont(role: .hint).size > 0
                    && InputBubbleThemeSpec.fontSizeClamp.contains(s.resolvedFont(role: .title).size)
                    && InputBubbleThemeSpec.fontSizeClamp.contains(s.resolvedFont(role: .hint).size)
                    && s.roleFonts.values.allSatisfy { spec in
                        spec.family.map { InputBubbleThemeCatalog.isAvailableFontFamily($0) } ?? true
                    }
            }
            check("t6: G5 命名字体仅 Helvetica Neue(forest)/Menlo(terminal)、其余系统字、家族可命中、roleFonts 覆盖 10 套且均含 title+hint",
                  named == ["Helvetica Neue", "Menlo"] && famAvail
                  && roleIDs == Set(themes.map(\.id)) && themes.allSatisfy { $0.roleFonts.count >= 2 }
                  && titleHintResolved
                  && themes.allSatisfy { $0.resolvedCodeFontFamily() == "Menlo" })
            let radiusOK = themes.allSatisfy { s in
                s.cornerRadius == expectedRadius[s.id]
                    && InputBubbleThemeSpec.cornerRadiusClamp.contains(s.cornerRadius)
            }
            check("t6: 圆角 8 档谱系 0/4/6/9/10/12/14/16 实测吻合且落 cornerRadiusClamp 0...30", radiusOK)
            var headingOK = true
            for s in themes {
                let want = s.id == "sunwarm" ? sunwarmHeading : defaultHeading
                for level in 1...6 {
                    let base = s.headingFontSizeBase(forLevel: level)
                    if base != want[level - 1] || !InputBubbleThemeSpec.headingSizeClamp.contains(base) {
                        headingOK = false
                    }
                }
                if s.headingFontSizeBase(forLevel: 7) != 13 { headingOK = false }
                let wantBA = boldAccent[s.id] ?? (5, 3)
                if s.headingBoldMinLevel != wantBA.0 || s.headingAccentMaxLevel != wantBA.1 {
                    headingOK = false
                }
            }
            let contrastSpec = themes.first { $0.id == "contrast" }!
            let sunwarmSpec = themes.first { $0.id == "sunwarm" }!
            let forestSpec = themes.first { $0.id == "forest" }!
            let morandiSpec = themes.first { $0.id == "morandi" }!
            let cb = contrastSpec.resolvedFont(role: .button)
            let st = sunwarmSpec.resolvedFont(role: .title)
            let fb = forestSpec.resolvedFont(role: .body)
            let fh = forestSpec.resolvedFont(role: .hint)
            let mt = morandiSpec.resolvedFont(role: .title)
            let mp = morandiSpec.resolvedFont(role: .preview)
            let roleOK = cb.size == 12 && cb.weight == .bold
                && st.size == 14 && st.weight == .semibold
                && fb.family == "Helvetica Neue" && fb.size == 13
                && fh.family == "Helvetica Neue" && fh.size == 10.5 && fh.weight == .medium
                && mt.size == 14 && mp.size == 11.5 && mp.weight == .medium
            check("t6: G6 标题 1~6 级实测（默认 20/17/15/14/13/12、sunwarm 22/18/16/14.5/13.5/12.5）、落 10...40、越界回落 13、boldMin/accentMax 表吻合", headingOK)
            check("t6: G5 角色字体解析实测（contrast button 12/bold；sunwarm title 14/semibold；forest body 13 Helvetica Neue hint 10.5/medium；morandi title 14 preview 11.5/medium）", roleOK)
            check("t6: G5 systemWeight 分档 <350/regular、<550/medium、<650/semibold、<750/bold、其余/heavy",
                  ThemeFontSpec.systemWeight(for: 349) == .regular
                  && ThemeFontSpec.systemWeight(for: 350) == .medium
                  && ThemeFontSpec.systemWeight(for: 500) == .medium
                  && ThemeFontSpec.systemWeight(for: 550) == .semibold
                  && ThemeFontSpec.systemWeight(for: 650) == .bold
                  && ThemeFontSpec.systemWeight(for: 750) == .heavy)

            // G7/G8：6 套内置样式核心字段实测 + clamp 域 + 算术不变量 + 单调序
            let styles = InputBubbleStyleCatalog.builtins
            let expectedStyleIDs = ["standard", "compact", "relaxed", "minimal", "wide", "dense"]
            check("t6: G7 内置样式 6 套 id 顺序、defaultStyleID standard、isBuiltin/baseID 自洽",
                  styles.map(\.id) == expectedStyleIDs
                  && InputBubbleStyleCatalog.knownStyleIDs == expectedStyleIDs
                  && InputBubbleStyleCatalog.defaultStyleID == "standard"
                  && styles.allSatisfy { $0.isBuiltin && $0.baseID == $0.id })
            struct StyleRow {
                let id: String
                let inset: CGFloat, topGap: CGFloat, bar: CGFloat, barInset: CGFloat, gap: CGFloat
                let hint: Bool, history: Bool, grip: Bool
                let tx: CGFloat, pad: CGFloat, lhm: CGFloat, border: CGFloat, shadow: Bool
                let panelW: CGFloat, ratio: CGFloat, panelMin: CGFloat
                let header: CGFloat, collapsed: CGFloat, extra: CGFloat, spacing: CGFloat
            }
            let rows: [StyleRow] = [
                StyleRow(id: "standard", inset: 12, topGap: 14, bar: 26, barInset: 10, gap: 5,
                         hint: true, history: true, grip: true, tx: 5, pad: 5, lhm: 1.0, border: 1.0, shadow: true,
                         panelW: 460, ratio: 1.15, panelMin: 300, header: 56, collapsed: 56, extra: 230, spacing: 6),
                StyleRow(id: "compact", inset: 8, topGap: 10, bar: 22, barInset: 8, gap: 4,
                         hint: false, history: true, grip: true, tx: 3, pad: 3, lhm: 1.0, border: 1.0, shadow: true,
                         panelW: 440, ratio: 1.12, panelMin: 280, header: 52, collapsed: 50, extra: 215, spacing: 4),
                StyleRow(id: "relaxed", inset: 16, topGap: 18, bar: 30, barInset: 12, gap: 6,
                         hint: true, history: true, grip: true, tx: 6, pad: 6, lhm: 1.2, border: 1.0, shadow: true,
                         panelW: 500, ratio: 1.2, panelMin: 330, header: 60, collapsed: 62, extra: 245, spacing: 8),
                StyleRow(id: "minimal", inset: 10, topGap: 12, bar: 24, barInset: 10, gap: 5,
                         hint: false, history: false, grip: false, tx: 4, pad: 4, lhm: 1.0, border: 0, shadow: false,
                         panelW: 460, ratio: 1.15, panelMin: 300, header: 56, collapsed: 56, extra: 230, spacing: 6),
                StyleRow(id: "wide", inset: 20, topGap: 20, bar: 32, barInset: 14, gap: 8,
                         hint: true, history: true, grip: true, tx: 7, pad: 7, lhm: 1.3, border: 1.0, shadow: true,
                         panelW: 560, ratio: 1.25, panelMin: 360, header: 64, collapsed: 68, extra: 260, spacing: 10),
                StyleRow(id: "dense", inset: 6, topGap: 8, bar: 20, barInset: 6, gap: 3,
                         hint: false, history: true, grip: true, tx: 2, pad: 2, lhm: 0.95, border: 1.0, shadow: false,
                         panelW: 420, ratio: 1.1, panelMin: 260, header: 48, collapsed: 44, extra: 200, spacing: 2)
            ]
            var styleRowsBad: [String] = []
            for r in rows {
                guard let s = InputBubbleStyleCatalog.builtinsByID[r.id] else { styleRowsBad.append(r.id); continue }
                let ok = s.contentInsetX == r.inset && s.contentTopGap == r.topGap
                    && s.barHeight == r.bar && s.barInsetX == r.barInset && s.controlGap == r.gap
                    && s.showHint == r.hint && s.showHistoryButton == r.history && s.showResizeGrip == r.grip
                    && s.textInsetX == r.tx && s.textInsetY == r.tx && s.lineFragmentPadding == r.pad
                    && s.lineHeightMultiple == r.lhm && s.borderWidth == r.border && s.hasShadow == r.shadow
                    && s.panelWidth == r.panelW && s.panelHeightRatio == r.ratio && s.panelHeightMin == r.panelMin
                    && s.headerHeight == r.header && s.rowCollapsedHeight == r.collapsed
                    && s.rowExpandedExtraHeight == r.extra && s.rowSpacing == r.spacing
                if !ok { styleRowsBad.append(r.id) }
            }
            check("t6: §4.1 6 套样式 21 个核心字段实测表全吻合（偏差=\(styleRowsBad)）", styleRowsBad.isEmpty)
            let clampOK = styles.allSatisfy { s in
                InputBubbleStyleSpec.contentInsetXClamp.contains(s.contentInsetX)
                    && InputBubbleStyleSpec.contentTopGapClamp.contains(s.contentTopGap)
                    && InputBubbleStyleSpec.barHeightClamp.contains(s.barHeight)
                    && InputBubbleStyleSpec.barInsetXClamp.contains(s.barInsetX)
                    && InputBubbleStyleSpec.controlGapClamp.contains(s.controlGap)
                    && InputBubbleStyleSpec.textInsetClamp.contains(s.textInsetX)
                    && InputBubbleStyleSpec.lineHeightMultipleClamp.contains(s.lineHeightMultiple)
                    && InputBubbleStyleSpec.borderWidthClamp.contains(s.borderWidth)
                    && InputBubbleStyleSpec.panelWidthClamp.contains(s.panelWidth)
                    && InputBubbleStyleSpec.panelHeightRatioClamp.contains(s.panelHeightRatio)
                    && InputBubbleStyleSpec.panelHeightMinClamp.contains(s.panelHeightMin)
                    && InputBubbleStyleSpec.geometryClamp.contains(s.headerHeight)
                    && InputBubbleStyleSpec.rowCollapsedClamp.contains(s.rowCollapsedHeight)
                    && InputBubbleStyleSpec.rowExpandedClamp.contains(s.rowExpandedExtraHeight)
                    && InputBubbleStyleSpec.rowSpacingClamp.contains(s.rowSpacing)
                    && InputBubbleStyleSpec.gripSideClamp.contains(s.gripSide)
                    && InputBubbleStyleSpec.closeSideClamp.contains(s.closeSide)
                    && InputBubbleStyleSpec.buttonWidthClamp.contains(s.buttonWidth)
            }
            check("t6: G7 6 套样式关键字段全落对应 clamp 域（留白/底栏/行距/描边/面板/行高/握把/关闭钮/按钮宽）", clampOK)
            let panelSpan = Set(styles.map { "\($0.panelWidth)/\($0.panelHeightRatio)/\($0.panelHeightMin)" })
            check("t6: G7 面板几何 5 档实测 420/1.1/260、440/1.12/280、460/1.15/300、500/1.2/330、560/1.25/360",
                  panelSpan == Set(["420.0/1.1/260.0", "440.0/1.12/280.0", "460.0/1.15/300.0", "500.0/1.2/330.0", "560.0/1.25/360.0"]))
            let headerOK = styles.allSatisfy { s in
                s.searchX + s.searchTrailing < s.panelWidth
                    && s.segmentedX + s.segmentedWidth <= s.searchX - 4
                    && s.countX + s.countWidth <= s.searchX
                    && s.closeTrailing >= s.closeButtonWidth
                    && s.clearTrailing >= s.clearButtonWidth
                    && s.segmentedYInset + s.segmentedHeight <= s.panelHeightMin
                    && s.countYInset + s.countHeight <= s.panelHeightMin
                    && s.scrollY + s.headerHeight + s.scrollBottomGap < s.panelHeightMin
            }
            check("t6: G7 6 套 header 控件不越界 + header 底部 < panelHeightMin", headerOK)
            func bottomBarOK(_ s: InputBubbleStyleSpec, width: CGFloat) -> Bool {
                let gripMinX: CGFloat = width - s.gripSide - s.gripTrailing
                let buttonMinX: CGFloat = gripMinX - s.buttonGripGap - s.buttonWidth
                let hintX: CGFloat = s.showHistoryButton
                    ? s.barInsetX + s.historyWidth + s.controlGap : s.barInsetX
                let hintW: CGFloat = buttonMinX - hintX - s.hintRightGap
                let scrollW: CGFloat = width - 2 * s.contentInsetX
                return hintW >= 0 && scrollW > 0 && gripMinX >= buttonMinX
            }
            var widthsOK = true
            for w in stride(from: 320, through: 720, by: 40) {
                for s in styles where !bottomBarOK(s, width: CGFloat(w)) { widthsOK = false }
            }
            check("t6: G7 6 套 × 320~720 面板宽 stride 40：hintW >= 0、scrollW > 0、gripMinX >= buttonMinX 全真",
                  widthsOK && bottomBarOK(InputBubbleStyleCatalog.builtinsByID["wide"]!, width: 320))
            let byID = InputBubbleStyleCatalog.builtinsByID
            let sStd = byID["standard"]!, cCmp = byID["compact"]!, rRel = byID["relaxed"]!
            let wWide = byID["wide"]!, dDns = byID["dense"]!
            let chain7 = dDns.panelWidth < cCmp.panelWidth && cCmp.panelWidth < sStd.panelWidth
                && sStd.panelWidth < rRel.panelWidth && rRel.panelWidth < wWide.panelWidth
                && dDns.panelHeightRatio < cCmp.panelHeightRatio && cCmp.panelHeightRatio < sStd.panelHeightRatio
                && sStd.panelHeightRatio < rRel.panelHeightRatio && rRel.panelHeightRatio < wWide.panelHeightRatio
                && dDns.panelHeightMin < cCmp.panelHeightMin && cCmp.panelHeightMin < sStd.panelHeightMin
                && sStd.panelHeightMin < rRel.panelHeightMin && rRel.panelHeightMin < wWide.panelHeightMin
                && dDns.headerHeight < cCmp.headerHeight && cCmp.headerHeight < sStd.headerHeight
                && sStd.headerHeight < rRel.headerHeight && rRel.headerHeight < wWide.headerHeight
                && dDns.rowCollapsedHeight < cCmp.rowCollapsedHeight && cCmp.rowCollapsedHeight < sStd.rowCollapsedHeight
                && sStd.rowCollapsedHeight < rRel.rowCollapsedHeight && rRel.rowCollapsedHeight < wWide.rowCollapsedHeight
                && dDns.rowExpandedExtraHeight < cCmp.rowExpandedExtraHeight && cCmp.rowExpandedExtraHeight < sStd.rowExpandedExtraHeight
                && sStd.rowExpandedExtraHeight < rRel.rowExpandedExtraHeight && rRel.rowExpandedExtraHeight < wWide.rowExpandedExtraHeight
                && dDns.rowSpacing < cCmp.rowSpacing && cCmp.rowSpacing < sStd.rowSpacing
                && sStd.rowSpacing < rRel.rowSpacing && rRel.rowSpacing < wWide.rowSpacing
            check("t6: G8 7 维链 dense < compact < standard < relaxed < wide 严格成立（panelWidth/ratio/min/header/collapsed/extra/spacing）", chain7)
            let diffStd = [cCmp, rRel].allSatisfy { x in
                x.panelWidth != sStd.panelWidth && x.panelHeightRatio != sStd.panelHeightRatio
                    && x.panelHeightMin != sStd.panelHeightMin && x.headerHeight != sStd.headerHeight
                    && x.rowCollapsedHeight != sStd.rowCollapsedHeight
                    && x.rowExpandedExtraHeight != sStd.rowExpandedExtraHeight
                    && x.rowSpacing != sStd.rowSpacing
            }
            check("t6: G8 compact 与 relaxed 7 维面板/行几何均不再等于 standard（已分化）", diffStd)
            check("t6: G8 wide > relaxed 且 dense < compact（留白/顶距/底栏/行距/面板宽/行高 6 维严格）",
                  wWide.contentInsetX > rRel.contentInsetX && wWide.contentTopGap > rRel.contentTopGap
                  && wWide.barHeight > rRel.barHeight && wWide.lineHeightMultiple > rRel.lineHeightMultiple
                  && wWide.panelWidth > rRel.panelWidth && wWide.rowCollapsedHeight > rRel.rowCollapsedHeight
                  && dDns.contentInsetX < cCmp.contentInsetX && dDns.contentTopGap < cCmp.contentTopGap
                  && dDns.barHeight < cCmp.barHeight && dDns.lineHeightMultiple < cCmp.lineHeightMultiple
                  && dDns.panelWidth < cCmp.panelWidth && dDns.rowCollapsedHeight < cCmp.rowCollapsedHeight)
            check("t6: G8 留白链 dense 6 < compact 8 < standard 12 < relaxed 16 < wide 20（顶距/底栏同链）与行距链 0.95 < 1.0 <= 1.0 <= 1.0 < 1.2 < 1.3",
                  dDns.contentInsetX < cCmp.contentInsetX && cCmp.contentInsetX < sStd.contentInsetX
                  && sStd.contentInsetX < rRel.contentInsetX && rRel.contentInsetX < wWide.contentInsetX
                  && dDns.barHeight < cCmp.barHeight && cCmp.barHeight < sStd.barHeight
                  && sStd.barHeight < rRel.barHeight && rRel.barHeight < wWide.barHeight
                  && dDns.lineHeightMultiple < cCmp.lineHeightMultiple
                  && cCmp.lineHeightMultiple <= sStd.lineHeightMultiple
                  && sStd.lineHeightMultiple <= rRel.lineHeightMultiple
                  && rRel.lineHeightMultiple < wWide.lineHeightMultiple)
        }

        // MARK: T7 能力覆盖矩阵（主题/样式/配置项 × CLI/HTTP API/MCP）
        MainActor.assumeIsolated {
            let all = AgentSettingsCatalog.readAll()
            let grid = all["grid"] as? [String: Any] ?? [:]
            check("t7: readAll grid.gap 与 TerminalGridPreferences.gap 一致（T7 补齐读回字段）",
                  (grid["gap"] as? Double) == TerminalGridPreferences.gap)
            check("t7: readAll overlayPosition 与 ScreenOverlayManager.preferences.position.rawValue 一致（T7 补齐）",
                  (all["overlayPosition"] as? String) == ScreenOverlayManager.shared.preferences.position.rawValue
                  && all["overlayPosition"] is String)
            check("t7: readAll titleEditorEnabled 与 TitleEditorPreferences.isEnabled 一致（T7 补齐）",
                  (all["titleEditorEnabled"] as? Bool) == TitleEditorPreferences.isEnabled)
            check("t7: readAll overlayEnabled 兼容保留且与 preferences.isEnabled 一致",
                  (all["overlayEnabled"] as? Bool) == ScreenOverlayManager.shared.preferences.isEnabled)
            let writable = all["writable"] as? [[String: Any]] ?? []
            let readonly = all["readonly"] as? [String] ?? []
            check("t7: readAll writable 32 项、readonly 26 项（与 AgentSettingsCatalog specs/readonlyKeys 一致）",
                  writable.count == 32 && AgentSettingsCatalog.specs.count == 32
                  && readonly.count == 26 && AgentSettingsCatalog.readonlyKeys.count == 26)
            check("t7: readAll writable 键集 == specs 键集（无缺项无多项）",
                  Set(writable.compactMap { $0["key"] as? String }) == Set(AgentSettingsCatalog.specs.map(\.key)))
            // 矩阵文档落盘（#filePath 推导 repoRoot）
            let file = (#filePath as NSString)
            let rootPath = (((file.deletingLastPathComponent as NSString).deletingLastPathComponent as NSString)
                .deletingLastPathComponent)
            let docPath = rootPath + "/docs/design/2027-01-02-capability-coverage-matrix.md"
            let doc = (try? String(contentsOfFile: docPath, encoding: .utf8)) ?? ""
            check("t7: 能力覆盖矩阵文档存在且含 32 键/26 只读/7+7 能力/三处 readAll 修复/无缺口结论",
                  doc.contains("| 32 | `hook.notifyOnNotification` |")
                  && doc.contains("| 26 | `voice.llmModel` |")
                  && (1...7).allSatisfy { doc.contains("| TH\($0) |") && doc.contains("| ST\($0) |") }
                  && doc.contains("`grid.gap`") && doc.contains("`overlayPosition`")
                  && doc.contains("`titleEditorEnabled`") && doc.contains("无缺口遗留"))
            check("t7: 矩阵文档锚点齐全（allowSettingsWrite/settings_write_disabled/settings_key_readonly/parseCLIValue/vibefocus_settings_set）",
                  doc.contains("allowSettingsWrite") && doc.contains("settings_write_disabled")
                  && doc.contains("settings_key_readonly") && doc.contains("parseCLIValue")
                  && doc.contains("vibefocus_settings_set"))
            // 三通道写入口：MCP vibefocus_settings_set 契约 + themes/styles/template/validate/export/create 10 工具
            let byName = Dictionary(uniqueKeysWithValues: MCPProtocol.tools.map { ($0.name, $0) })
            check("t7: MCP vibefocus_settings_set 为 POST /api/v1/settings required key,value",
                  byName["vibefocus_settings_set"]?.method == "POST"
                  && byName["vibefocus_settings_set"]?.path == "/api/v1/settings"
                  && byName["vibefocus_settings_set"]?.required == ["key", "value"])
            check("t7: AgentApiEndpoint.all 含 GET/POST /api/v1/settings 且共 25 条",
                  AgentApiEndpoint.all.count == 25
                  && AgentApiEndpoint.match(method: "GET", path: "/api/v1/settings") != nil
                  && AgentApiEndpoint.match(method: "POST", path: "/api/v1/settings") != nil
                  && AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/theme/template") != nil
                  && AgentApiEndpoint.match(method: "POST", path: "/api/v1/bubble/style/template") != nil
                  && byName["vibefocus_bubble_theme_template"]?.method == "POST"
                  && byName["vibefocus_bubble_style_template"]?.method == "POST")
        }
    }
}
