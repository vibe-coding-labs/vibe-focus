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
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "create", "--remote", "--remote", "--id", "x"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "theme", "template", "--remote"]))
                  && invalid(AgentCLIRouter.parse(["bubble", "style", "template", "--remote"])))
            check("t4Remote: 9 个 remote 命令 apiEndpoint 精确映射 8 个 bubble 端点",
                  AgentCLICommand.remoteBubbleThemeList.apiEndpoint
                      == AgentApiEndpoint.match(method: "GET", path: "/api/v1/bubble/themes")
                  && AgentCLICommand.remoteBubbleStyleList.apiEndpoint
                      == AgentApiEndpoint.match(method: "GET", path: "/api/v1/bubble/styles")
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
            check("t4Remote: apiBody 控制键映射（list/validate 空、export id、report true、create id/name/from/sets）",
                  AgentCLICommand.remoteBubbleThemeList.apiBody.isEmpty
                  && AgentCLICommand.remoteBubbleStyleList.apiBody.isEmpty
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
            check("t2: theme export --id cream → contrast.lowCount>0 + warnings 含「对比度偏低：」且退 0 不阻止",
                  eCreamCode == AgentCLIExitCode.ok && eCreamObj["ok"] as? Bool == true
                  && (eCreamContrast?["lowCount"] as? Int ?? 0) > 0
                  && (eCreamObj["warnings"] as? [String])?.contains { $0.hasPrefix("对比度偏低：") } == true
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
            check("t2: theme report --id cream → report=true / lowCount>0 / warnings 含「对比度偏低」且退 0",
                  rpCreamCode == AgentCLIExitCode.ok && rpCreamObj["report"] as? Bool == true
                  && ((rpCreamObj["contrast"] as? [String: Any])?["lowCount"] as? Int ?? 0) > 0
                  && (rpCreamObj["warnings"] as? [String])?.contains { $0.contains("对比度偏低") } == true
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
    }
}
