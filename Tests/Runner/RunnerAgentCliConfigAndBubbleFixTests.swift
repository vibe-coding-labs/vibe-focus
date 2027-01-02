import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerAgentCliConfigAndBubbleFixTests.swift — 第四十八轮 T1：
// CLI `bubble theme list` / `bubble style list` 在用户 JSON 文件**不存在**时，
// 旧实现把 `Data()` 喂给 parseUserThemes/parseUserStyles → JSONSerialization 返回 nil
// → 误报「不是合法 JSON，已忽略全部自定义…」告警（SKILL 教 AI 看 warnings 自检，
// 未写文件的 AI 反而收到假警报）。修复为 file-aware 解析：缺失=空集零告警、
// 损坏仍如实告警、合法文件正常解析。零真机/零生产 home 写入。

extension RunnerHarness {
    func runAgentCliConfigAndBubbleFixTests() {
        // MARK: R48-T2b. RemoteSpoolDrainer.runProcess 大输出整读（drain 窗修复回归）
        do {
            let big = RemoteSpoolDrainer.runProcess(
                executable: "/bin/sh",
                arguments: ["-c", "head -c 70000 /dev/zero | tr '\\0' 'a'"],
                timeout: 8)
            check("r48t2 runProcess: 70KB 大输出完整读回（不截断/不死锁）",
                  big?.exitCode == 0 && (big?.stdout.count ?? 0) == 70000)
            var fails = 0
            for _ in 0..<4 {
                let b = RemoteSpoolDrainer.runProcess(
                    executable: "/bin/sh",
                    arguments: ["-c", "head -c 70000 /dev/zero | tr '\\0' 'a'"],
                    timeout: 8)
                if b?.stdout.count != 70000 { fails += 1 }
            }
            check("r48t2 runProcess: 4 连跑无截断", fails == 0)
        }

        // MARK: R48-T2. CLI help/skill/mcp 解析矩阵 + usage + 本地执行
        do {
            func invalid(_ o: AgentCLIParseOutcome) -> Bool { if case .invalid = o { return true }; return false }
            check("r48t2 cli: help 解析合法/带参非法",
                  AgentCLIRouter.parse(["help"]) == .command(.help)
                  && invalid(AgentCLIRouter.parse(["help", "x"])))
            check("r48t2 cli: skill 子命令缺省 host=claude",
                  AgentCLIRouter.parse(["skill", "list"]) == .command(.skillList(host: .claude))
                  && AgentCLIRouter.parse(["skill", "install"]) == .command(.skillInstall(host: .claude))
                  && AgentCLIRouter.parse(["skill", "uninstall"]) == .command(.skillUninstall(host: .claude)))
            check("r48t2 cli: skill --host codex/both",
                  AgentCLIRouter.parse(["skill", "install", "--host", "codex"]) == .command(.skillInstall(host: .codex))
                  && AgentCLIRouter.parse(["skill", "install", "--host", "both"]) == .command(.skillInstall(host: .both)))
            check("r48t2 cli: skill 非法 host/未知子命令/空/多余参数均 invalid",
                  invalid(AgentCLIRouter.parse(["skill", "list", "--host", "evil"]))
                  && invalid(AgentCLIRouter.parse(["skill", "wipe"]))
                  && invalid(AgentCLIRouter.parse(["skill"]))
                  && invalid(AgentCLIRouter.parse(["skill", "list", "extra"])))
            check("r48t2 cli: mcp status/register/unregister + host",
                  AgentCLIRouter.parse(["mcp", "status"]) == .command(.mcpStatus(host: .claude))
                  && AgentCLIRouter.parse(["mcp", "register", "--host", "both"]) == .command(.mcpRegister(host: .both))
                  && AgentCLIRouter.parse(["mcp", "unregister", "--host", "codex"]) == .command(.mcpUnregister(host: .codex)))
            check("r48t2 cli: mcp 非法 host/未知子命令/空 invalid",
                  invalid(AgentCLIRouter.parse(["mcp", "status", "--host", "nope"]))
                  && invalid(AgentCLIRouter.parse(["mcp", "evil"]))
                  && invalid(AgentCLIRouter.parse(["mcp"])))
            check("r48t2 cli: usage 覆盖 help/skill/mcp/host 文档",
                  AgentCLIRouter.usage.contains("help")
                  && AgentCLIRouter.usage.contains("skill install")
                  && AgentCLIRouter.usage.contains("mcp register")
                  && AgentCLIRouter.usage.contains("--host claude|codex|both"))
            check("r48t2 cli: 新命令均为本地执行（apiEndpoint nil）",
                  AgentCLICommand.help.apiEndpoint == nil
                  && AgentCLICommand.skillInstall(host: .claude).apiEndpoint == nil
                  && AgentCLICommand.mcpRegister(host: .both).apiEndpoint == nil)

            // 本地执行（隔离 home + 捕获 stdout）
            let isoHome = NSTemporaryDirectory() + "vf-r48t2-cli-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: isoHome + "/.vibefocus", withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: isoHome) }
            func runCapture(_ command: AgentCLICommand) -> (Int32, String) {
                let saved = dup(STDOUT_FILENO)
                let pipe = Pipe()
                dup2(pipe.fileHandleForWriting.fileDescriptor, STDOUT_FILENO)
                let code = AgentCLI.run(command, home: isoHome, preferCFPreferences: false)
                fflush(stdout)
                dup2(saved, STDOUT_FILENO)
                close(saved)
                pipe.fileHandleForWriting.closeFile()
                return (code, String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "")
            }
            let (helpCode, helpOut) = runCapture(.help)
            check("r48t2 cli: help 本地执行打印 usage 退 0",
                  helpCode == AgentCLIExitCode.ok && helpOut.contains("用法: VibeFocusHotkeys"))
            let (list1, listOut1) = runCapture(.skillList(host: .both))
            let listPayload1 = (try? JSONSerialization.jsonObject(with: Data(listOut1.utf8))) as? [String: Any] ?? [:]
            let rows1 = listPayload1["skills"] as? [[String: Any]] ?? []
            check("r48t2 cli: skill list --host both 初始均未装",
                  list1 == AgentCLIExitCode.ok && rows1.count == 2
                  && rows1.allSatisfy { ($0["installed"] as? Bool) == false })
            let (instCode, _) = runCapture(.skillInstall(host: .both))
            let (list2, listOut2) = runCapture(.skillList(host: .both))
            let listRows2 = ((try? JSONSerialization.jsonObject(with: Data(listOut2.utf8))) as? [String: Any] ?? [:])["skills"] as? [[String: Any]] ?? []
            check("r48t2 cli: skill install --host both 后两宿主均 installed",
                  instCode == AgentCLIExitCode.ok && list2 == AgentCLIExitCode.ok
                  && listRows2.count == 2 && listRows2.allSatisfy { ($0["installed"] as? Bool) == true }
                  && listRows2.allSatisfy { ($0["path"] as? String ?? "").hasSuffix("/skills/vibefocus/SKILL.md") })
            let (uninstCode, _) = runCapture(.skillUninstall(host: .both))
            check("r48t2 cli: skill uninstall --host both 退 0", uninstCode == AgentCLIExitCode.ok)

            let (mcpStatusCode, mcpStatusOut) = runCapture(.mcpStatus(host: .both))
            let mcpRows = ((try? JSONSerialization.jsonObject(with: Data(mcpStatusOut.utf8))) as? [String: Any] ?? [:])["mcp"] as? [[String: Any]] ?? []
            check("r48t2 cli: mcp status --host both 输出两行 registered=false",
                  mcpStatusCode == AgentCLIExitCode.ok && mcpRows.count == 2
                  && mcpRows.allSatisfy { ($0["registered"] as? Bool) == false })
            let (mcpUnregCode, _) = runCapture(.mcpUnregister(host: .both))
            check("r48t2 cli: mcp unregister --host both 退 0（未注册幂等）", mcpUnregCode == AgentCLIExitCode.ok)
            // skill 重装幂等（changed=false）与 --host claude 只动 claude 目录
            let (claudeInst, _) = runCapture(.skillInstall(host: .claude))
            let (againInst, _) = runCapture(.skillInstall(host: .claude))
            let claudePath = AgentOnboarding.skillFilePath(home: isoHome, host: .claude)
            let codexPath = AgentOnboarding.skillFilePath(home: isoHome, host: .codex)
            check("r48t2 cli: skill install --host claude 只写 claude 目录且重装幂等",
                  claudeInst == AgentCLIExitCode.ok && againInst == AgentCLIExitCode.ok
                  && FileManager.default.fileExists(atPath: claudePath)
                  && !FileManager.default.fileExists(atPath: codexPath))
        }

        // MARK: A. 用户主题文件三态（缺失/损坏/合法）
        do {
            let home = NSTemporaryDirectory() + "vf-r48-theme-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: home + "/.vibefocus", withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: home) }

            // A1 缺失：零告警、空集
            let missing = InputBubbleThemeCatalog.parseUserThemesFile(home: home)
            check("r48 themeFile: 文件缺失 → 空集且零告警（修复回归）",
                  missing.themes.isEmpty && missing.warnings.isEmpty)

            // A2 损坏：仍告警（不能把真实损坏吞掉）
            try? "not-json".write(toFile: home + "/.vibefocus/bubble-themes.json", atomically: true, encoding: .utf8)
            let broken = InputBubbleThemeCatalog.parseUserThemesFile(home: home)
            check("r48 themeFile: 损坏 JSON → 仍产出非法告警",
                  broken.themes.isEmpty && broken.warnings.contains { $0.contains("不是合法 JSON") })

            // A3 合法：正常解析并保留用户主题
            try? #"{"themes":[{"id":"r48-ocean","name":"海盐蓝","parent":"cream"}]}"#
                .write(toFile: home + "/.vibefocus/bubble-themes.json", atomically: true, encoding: .utf8)
            let valid = InputBubbleThemeCatalog.parseUserThemesFile(home: home)
            check("r48 themeFile: 合法文件正常解析且零告警",
                  valid.themes["r48-ocean"]?.baseID == "cream" && valid.warnings.isEmpty)
        }

        // MARK: B. 用户样式文件三态
        do {
            let home = NSTemporaryDirectory() + "vf-r48-style-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: home + "/.vibefocus", withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: home) }
            let missing = InputBubbleStyleCatalog.parseUserStylesFile(home: home)
            check("r48 styleFile: 文件缺失 → 空集且零告警（修复回归）",
                  missing.styles.isEmpty && missing.warnings.isEmpty)
            try? "not-json".write(toFile: home + "/.vibefocus/bubble-styles.json", atomically: true, encoding: .utf8)
            let broken = InputBubbleStyleCatalog.parseUserStylesFile(home: home)
            check("r48 styleFile: 损坏 JSON → 仍产出非法告警",
                  broken.styles.isEmpty && broken.warnings.contains { $0.contains("不是合法 JSON") })
            try? #"{"styles":[{"id":"r48-dense","parent":"compact","barHeight":24}]}"#
                .write(toFile: home + "/.vibefocus/bubble-styles.json", atomically: true, encoding: .utf8)
            let valid = InputBubbleStyleCatalog.parseUserStylesFile(home: home)
            check("r48 styleFile: 合法文件正常解析且零告警",
                  valid.styles["r48-dense"]?.barHeight == 24 && valid.warnings.isEmpty)
        }

        // MARK: C. CLI 执行链三态（独立 home，不触生产配置文件）
        do {
            let home = NSTemporaryDirectory() + "vf-r48-cli-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: home + "/.vibefocus", withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: home) }
            check("r48 cli: bubbleThemeList/bubbleStyleList 在缺失文件下仍退出 0",
                  AgentCLI.run(.bubbleThemeList, home: home, preferCFPreferences: false) == AgentCLIExitCode.ok
                  && AgentCLI.run(.bubbleStyleList, home: home, preferCFPreferences: false) == AgentCLIExitCode.ok)
            let savedOut = dup(STDOUT_FILENO)
            let captured = Pipe()
            dup2(captured.fileHandleForWriting.fileDescriptor, STDOUT_FILENO)
            let code = AgentCLI.run(.bubbleThemeList, home: home, preferCFPreferences: false)
            fflush(stdout)
            dup2(savedOut, STDOUT_FILENO)
            close(savedOut)
            captured.fileHandleForWriting.closeFile()
            let out = String(data: captured.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let payload = (try? JSONSerialization.jsonObject(with: Data(out.utf8))) as? [String: Any] ?? [:]
            check("r48 cli: 缺失文件 list 输出不含假 warnings 且含 10 个内置主题",
                  code == AgentCLIExitCode.ok
                  && payload["warnings"] == nil
                  && (payload["themes"] as? [[String: Any]] ?? []).count == 10)
        }
    }
}
