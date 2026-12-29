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
            check("r48 cli: 缺失文件 list 输出不含假 warnings 且含 6 个内置主题",
                  code == AgentCLIExitCode.ok
                  && payload["warnings"] == nil
                  && (payload["themes"] as? [[String: Any]] ?? []).count == 6)
        }
    }
}
