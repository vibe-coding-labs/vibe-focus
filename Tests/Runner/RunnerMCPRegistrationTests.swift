import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerMCPRegistrationTests.swift — MCP 桥注册纯变换直测（A4 批）。
// 覆盖：Claude ~/.claude.json merge（无键创建/已有表 upsert/内容不变不重写/损坏文件
// 拒绝覆盖/remove 空表连键摘）/Codex config.toml 标记块（幂等追加/剥块保留其余字节/
// isRegistered 命令比对）。IO 壳在临时 home 全链回环（register→status→unregister）。

extension RunnerHarness {
    func runMCPRegistrationTests() {
        let cmd = "/Applications/VibeFocus.app/Contents/MacOS/VibeFocusMCP"

        // MARK: A. Claude merge
        do {
            let fromNil = MCPRegistration.ClaudeMCPConfig.merge(nil, command: cmd)
            check("mcpReg: nil 文件→创建最小对象", fromNil != nil && fromNil!.changed)
            // ⚠️JSONSerialization 会把 "/" 转义为 "\/"（合法 JSON，任何解析器等价读回）——
            // 字符串包含断言只能锚定无斜杠段；消费方（isRegistered）走 JSON 解析不受影响。
            check("mcpReg: 创建内容含 mcpServers 表与桥名",
                  fromNil!.content.contains("mcpServers") && fromNil!.content.contains("VibeFocusMCP"))

            let idempotent = MCPRegistration.ClaudeMCPConfig.merge(fromNil!.content, command: cmd)
            check("mcpReg: 重复注册→changed=false 不重写", idempotent?.changed == false)

            let withOther = """
            {"otherSetting": true, "mcpServers": {"figma": {"command": "/x/figma"}}}
            """
            let merged = MCPRegistration.ClaudeMCPConfig.merge(withOther, command: cmd)
            check("mcpReg: 既有表 upsert 不动他人条目",
                  merged!.changed && merged!.content.contains("figma") && merged!.content.contains("vibefocus")
                      && merged!.content.contains("otherSetting"))

            let remerge = MCPRegistration.ClaudeMCPConfig.merge(merged!.content, command: cmd)
            check("mcpReg: upsert 后再注册→幂等", remerge?.changed == false)

            let corrupted = "{not json"
            check("mcpReg: 损坏文件→nil 拒绝覆盖",
                  MCPRegistration.ClaudeMCPConfig.merge(corrupted, command: cmd) == nil)

            let removed = MCPRegistration.ClaudeMCPConfig.remove(merged!.content)
            check("mcpReg: remove 摘条目留他人",
                  removed!.changed && !removed!.content.contains("vibefocus\"")
                      && removed!.content.contains("figma") && removed!.content.contains("otherSetting"))
            let removedAgain = MCPRegistration.ClaudeMCPConfig.remove(removed!.content)
            check("mcpReg: 无条目 remove→changed=false", removedAgain?.changed == false)
        }

        // MARK: B. Codex 标记块
        do {
            let fromNil = MCPRegistration.CodexMCPConfig.append(nil, command: cmd)
            check("mcpReg: codex nil→追加标记块",
                  fromNil.content.contains("[mcp_servers.vibefocus]") && fromNil.content.contains(cmd))

            let again = MCPRegistration.CodexMCPConfig.append(fromNil.content, command: cmd)
            check("mcpReg: codex 重复追加→幂等（无重复段）",
                  !again.changed && again.content.components(separatedBy: "[mcp_servers.vibefocus]").count == 2)

            let withExisting = """
            [mcp_servers.figma]
            command = "/x/figma"

            [mcp_servers.linear]
            command = "/x/linear"
            """
            let appended = MCPRegistration.CodexMCPConfig.append(withExisting, command: cmd)
            check("mcpReg: codex 既有段保留",
                  appended.content.contains("figma") && appended.content.contains("linear")
                      && appended.content.contains("vibefocus"))

            let stripped = MCPRegistration.CodexMCPConfig.removeBlock(appended.content)
            check("mcpReg: codex 剥块只摘自己",
                  stripped.changed && !stripped.content.contains("vibefocus")
                      && stripped.content.contains("figma") && stripped.content.contains("linear"))
            let strippedAgain = MCPRegistration.CodexMCPConfig.removeBlock(stripped.content)
            check("mcpReg: codex 无块 remove→changed=false", strippedAgain.changed == false)

            // 命令路径变化 → isRegistered 失配（装机路径更新后的「更新注册」语义）
            let stale = MCPRegistration.CodexMCPConfig.isRegistered(
                fromNil.content, expectedCommand: "/old/path/VibeFocusMCP")
            check("mcpReg: codex 路径漂移→isRegistered=false", stale == false)

            // T2 回归锁（2026-12-27）：CRLF config.toml 此前因 Character 视图把
            // \r\n 合成单字符、components(separatedBy: "\n") 不切行 → 标记块永
            // 剥不掉且 append 重复堆积。现按 LF 标量切行并 trim 行尾换行再比标记。
            let crlf = "# BEGIN vibe-focus managed (mcp)\r\n[mcp_servers.vibefocus]\r\ncommand = \"/x\"\r\n# END vibe-focus managed (mcp)\r\nuser = 1\r\n"
            let crlfStripped = MCPRegistration.CodexMCPConfig.removeBlock(crlf)
            check("mcpReg: codex removeBlock CRLF 正剥块且保留其余行",
                  crlfStripped.changed && !crlfStripped.content.contains("mcp_servers.vibefocus")
                      && crlfStripped.content.contains("user = 1"))
            let crlfAppended = MCPRegistration.CodexMCPConfig.append(crlf, command: cmd)
            let crlfMarkers = crlfAppended.content.components(separatedBy: "BEGIN vibe-focus").count - 1
            check("mcpReg: codex append CRLF 不重复堆块且幂等",
                  crlfAppended.changed && crlfMarkers == 1
                      && MCPRegistration.CodexMCPConfig.append(crlfAppended.content, command: cmd).changed == false)
        }

        // MARK: C. IO 壳临时 home 全链回环
        do {
            let tmp = NSTemporaryDirectory() + "vf-mcpreg-\(UUID().uuidString.prefix(8))"
            defer { try? FileManager.default.removeItem(atPath: tmp) }

            let reg = MCPRegistration.register(.claudeCode, home: tmp, command: cmd)
            check("mcpReg: IO 注册 ok", reg.ok && reg.changed)
            check("mcpReg: IO status 确认", MCPRegistration.status(.claudeCode, home: tmp, command: cmd))
            let un = MCPRegistration.unregister(.claudeCode, home: tmp)
            check("mcpReg: IO 注销 ok", un.ok && un.changed)
            check("mcpReg: IO 注销后 status=false", !MCPRegistration.status(.claudeCode, home: tmp, command: cmd))

            let codexReg = MCPRegistration.register(.codex, home: tmp, command: cmd)
            check("mcpReg: IO codex 注册 ok（父目录自动创建）", codexReg.ok && codexReg.changed)
            check("mcpReg: IO codex status 确认", MCPRegistration.status(.codex, home: tmp, command: cmd))

            // 未随包态（注入存在性检查恒 false——模拟裸进程无桥）→ 如实报缺
            let naked = MCPRegistration.register(.claudeCode, home: tmp, command: nil, fileExists: { _ in false })
            check("mcpReg: 无桥→报缺不写文件", !naked.ok && !naked.changed)

            // 生产桥路径解析臂（B365）：存在性检查注入恒 true → 走 mcpBinaryPath() 分支
            let prodPath = MCPRegistration.register(.claudeCode, home: tmp, command: nil, fileExists: { _ in true })
            check("mcpReg: 生产桥路径存在 → 注册成功", prodPath.ok && prodPath.changed)
        }

        // MARK: C′. 注册/注销的 IO 错误面（2026-11-23 补口）
        // 三处此前零覆盖：
        //   ① Claude 配置被写坏（非法 JSON）→ 如实拒写，绝不覆盖损坏文件；
        //   ② 重复注册 → changed=false「已是最新注册」（幂等，不重写文件）；
        //   ③ 目标不可写（父路径是文件）→ 写入失败如实上报，不崩。
        do {
            let tmp = NSTemporaryDirectory() + "vf-mcpreg-err-\(UUID().uuidString.prefix(8))"
            try? FileManager.default.createDirectory(atPath: tmp, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: tmp) }

            // ① 损坏 JSON
            let brokenHome = tmp + "/broken"
            try? FileManager.default.createDirectory(atPath: brokenHome, withIntermediateDirectories: true)
            try? "{not json".write(toFile: MCPRegistration.claudeConfigPath(home: brokenHome),
                                   atomically: true, encoding: .utf8)
            let brokenReg = MCPRegistration.register(.claudeCode, home: brokenHome, command: cmd)
            check("mcpReg: 损坏 ~/.claude.json → 拒写且如实报错", !brokenReg.ok && !brokenReg.changed)
            check("mcpReg: 损坏文件原样保留（绝不覆盖）",
                  (try? String(contentsOfFile: MCPRegistration.claudeConfigPath(home: brokenHome),
                               encoding: .utf8)) == "{not json")
            // 注销语义与注册不同：ClaudeMCPConfig.remove 对坏 JSON 返回
            // (content 原样, changed=false)——「没东西可注销」按幂等成功上报，
            // 不覆盖损坏文件（宁可留给用户手动处理，也不写坏）。
            let brokenUnreg = MCPRegistration.unregister(.claudeCode, home: brokenHome)
            check("mcpReg: 损坏 JSON 注销 → 幂等成功且不覆盖文件",
                  brokenUnreg.ok && !brokenUnreg.changed
                  && (try? String(contentsOfFile: MCPRegistration.claudeConfigPath(home: brokenHome),
                                  encoding: .utf8)) == "{not json")

            // ② 幂等：重复注册 changed=false，且文件 mtime 不变（未重写）
            let idemHome = tmp + "/idem"
            try? FileManager.default.createDirectory(atPath: idemHome, withIntermediateDirectories: true)
            let first = MCPRegistration.register(.claudeCode, home: idemHome, command: cmd)
            let configPath = MCPRegistration.claudeConfigPath(home: idemHome)
            let firstMTime = (try? FileManager.default.attributesOfItem(atPath: configPath))?[.modificationDate] as? Date
            let second = MCPRegistration.register(.claudeCode, home: idemHome, command: cmd)
            let secondMTime = (try? FileManager.default.attributesOfItem(atPath: configPath))?[.modificationDate] as? Date
            check("mcpReg: 重复注册幂等（ok 但 changed=false）", first.changed && second.ok && !second.changed)
            check("mcpReg: 幂等注册不重写文件（mtime 未变）",
                  firstMTime != nil && firstMTime == secondMTime)

            // ②' codex 注销无块 → changed=false
            let codexHome = tmp + "/codex-idem"
            try? FileManager.default.createDirectory(atPath: codexHome, withIntermediateDirectories: true)
            _ = MCPRegistration.register(.codex, home: codexHome, command: cmd)
            let codexUnreg = MCPRegistration.unregister(.codex, home: codexHome)
            let codexUnregAgain = MCPRegistration.unregister(.codex, home: codexHome)
            check("mcpReg: codex 注销后无块 → changed=false",
                  codexUnreg.changed && codexUnregAgain.ok && !codexUnregAgain.changed)

            // ③ 不可写：把父目录位置占成普通文件 → 建目录失败 → 写入失败如实上报
            let blockedHome = tmp + "/blocked"
            try? FileManager.default.createDirectory(atPath: blockedHome, withIntermediateDirectories: true)
            let blocker = blockedHome + "/.codex"
            try? "occupied".write(toFile: blocker, atomically: true, encoding: .utf8)
            let blocked = MCPRegistration.register(.codex, home: blockedHome, command: cmd)
            check("mcpReg: 目标不可写 → ok=false 且不崩", !blocked.ok)
        }

        // MARK: C″. Host 显示名（设置页结果文案的唯一来源）
        do {
            check("mcpReg: Host 显示名逐字",
                  MCPRegistration.Host.claudeCode.displayName == "Claude Code"
                  && MCPRegistration.Host.codex.displayName == "Codex CLI")
            check("mcpReg: Host 全量枚举两态且 rawValue 稳定",
                  MCPRegistration.Host.allCases.count == 2
                  && MCPRegistration.Host.claudeCode.rawValue == "claudeCode"
                  && MCPRegistration.Host.codex.rawValue == "codex")
        }

        // MARK: D. 路径派生（配置文件位置 + 随包桥二进制）
        do {
            check("mcpReg: claudeConfigPath 按 home 拼接",
                  MCPRegistration.claudeConfigPath(home: "/Users/tester") == "/Users/tester/.claude.json")
            check("mcpReg: codexConfigPath 按 home 拼接",
                  MCPRegistration.codexConfigPath(home: "/tmp/h") == "/tmp/h/.codex/config.toml")
            check("mcpReg: 无可执行文件→桥路径 nil",
                  MCPRegistration.mcpBinaryPath(bundleExecutableURL: nil) == nil)
            let exe = URL(fileURLWithPath: "/Applications/VibeFocus.app/Contents/MacOS/VibeFocus")
            check("mcpReg: 桥二进制与主二进制同目录",
                  MCPRegistration.mcpBinaryPath(bundleExecutableURL: exe)
                      == "/Applications/VibeFocus.app/Contents/MacOS/VibeFocusMCP")
        }
    }
}
