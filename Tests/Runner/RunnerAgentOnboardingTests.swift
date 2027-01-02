import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerAgentOnboardingTests.swift — 接入物料与安全门直测（安全批）。
// 覆盖：回环-only 门矩阵（非回环对端 403 loopback_only）、接入提示词/技能包内容
// 契约（凭证/守则/frontmatter）、技能包 IO 临时 home 全链（安装→等值→卸载→空目录
// 摘除）。token 门本身已有 RunnerHookWalkTests/回环批锁定，此处不重复。

extension RunnerHarness {
    func runAgentOnboardingTests() {

        // MARK: A. 回环-only 门（命令面不随 LAN 暴露）
        do {
            // async handler 的同步包装：Task @MainActor 执行 + 主线程泵 RunLoop
            // （主线程阻塞会饿死 MainActor，短片等待+B232 泵法）。
            final class ResultBox: @unchecked Sendable {
                var value: (statusCode: Int, body: Data)?
            }
            func call(_ method: String, path: String, token: String?, peer: String?) -> (statusCode: Int, body: Data) {
                let box = ResultBox()
                let sem = DispatchSemaphore(value: 0)
                let query = token.map { ["token": $0] } ?? [:]
                Task { @MainActor in
                    let r = await ClaudeHookServer.shared.handleAgentAPIRequest(
                        method: method, path: path, body: Data("{}".utf8),
                        query: query, headers: [:], peerAddress: peer)
                    box.value = r
                    sem.signal()
                }
                let deadline = Date().addingTimeInterval(10)
                while Date() < deadline {
                    if sem.wait(timeout: .now() + 0.05) == .success { break }
                    RunLoop.main.run(until: Date().addingTimeInterval(0.02))
                }
                return box.value ?? (statusCode: -1, body: Data())
            }

            // 前序域可能把总开关留成关——本节只验证回环门，显式开总开关并恢复
            let savedEnabled = AgentAccessPreferences.isEnabled
            AgentAccessPreferences.isEnabled = true
            defer { AgentAccessPreferences.isEnabled = savedEnabled }
            let lan = call("GET", path: "/api/v1/status",
                           token: ClaudeHookPreferences.authToken, peer: "192.168.1.66")
            check("onboard: 非回环对端→403 loopback_only", lan.statusCode == 403)
            let local = call("GET", path: "/api/v1/status",
                             token: ClaudeHookPreferences.authToken, peer: "127.0.0.1")
            check("onboard: 回环对端→放行（200）", local.statusCode == 200)
            let ipv6 = call("GET", path: "/api/v1/status", token: nil, peer: "fe80::1")
            check("onboard: 非回环 IPv6→403", ipv6.statusCode == 403)
            // 回环门在最前：不向非本机泄露「token 是否正确」的任何信号
            let lanNoToken = call("GET", path: "/api/v1/status", token: nil, peer: "10.1.2.3")
            check("onboard: 非回环无 token→同样 403", lanNoToken.statusCode == 403)
        }

        // MARK: B. 提示词/技能包内容契约
        do {
            let prompt = AgentOnboarding.generatePrompt(port: 39277, token: "tkdemo")
            check("onboard: 提示词含端点与凭证",
                  prompt.contains("127.0.0.1:39277") && prompt.contains("X-VibeFocus-Token: tkdemo"))
            check("onboard: 提示词含行为守则与授权说明",
                  prompt.contains("行为守则") && prompt.contains("403") && prompt.contains("快照"))

            let skill = AgentOnboarding.generateSKILLMarkdown(port: 39277, token: "tkdemo")
            check("onboard: SKILL.md frontmatter 契约",
                  skill.hasPrefix("---\n") && skill.contains("name: vibefocus")
                      && skill.contains("description:"))
            // B384：技能包教 AI 自定义气泡主题（文件路径/模板命令/启用命令三件套）
            check("onboard: SKILL.md 含气泡主题定制指引",
                  skill.contains("bubble-themes.json")
                      && skill.contains("bubble theme list")
                      && skill.contains("bubble theme set --id")
                      && skill.contains("parent"))
            check("onboard: SKILL.md 与提示词同源（守则段一致）",
                  skill.contains(AgentOnboarding.generateBody(port: 39277, token: "tkdemo")))
            // T4（CLI↔HTTP 对齐）：SKILL 含 --remote 用法、10 端点、10 MCP 工具、授权门与 schema 引用
            check("onboard: SKILL.md 含 --remote 远程转发命令与 10 个 bubble 端点/MCP 工具说明",
                  skill.contains("bubble theme list --remote")
                      && skill.contains("bubble theme template --remote")
                      && skill.contains("bubble style template --remote")
                      && skill.contains("bubble theme validate --remote")
                      && skill.contains("bubble theme create --remote")
                      && skill.contains("bubble style list --remote")
                      && skill.contains("GET /api/v1/bubble/themes")
                      && skill.contains("GET /api/v1/bubble/styles")
                      && skill.contains("POST /api/v1/bubble/theme/template")
                      && skill.contains("POST /api/v1/bubble/style/template")
                      && skill.contains("POST /api/v1/bubble/theme/validate")
                      && skill.contains("POST /api/v1/bubble/style/validate")
                      && skill.contains("POST /api/v1/bubble/theme/export")
                      && skill.contains("POST /api/v1/bubble/style/export")
                      && skill.contains("POST /api/v1/bubble/theme/create")
                      && skill.contains("POST /api/v1/bubble/style/create")
                      && skill.contains("vibefocus_bubble_themes_list")
                      && skill.contains("vibefocus_bubble_styles_list")
                      && skill.contains("vibefocus_bubble_theme_template")
                      && skill.contains("vibefocus_bubble_style_template")
                      && skill.contains("vibefocus_bubble_theme_validate")
                      && skill.contains("vibefocus_bubble_style_validate")
                      && skill.contains("vibefocus_bubble_theme_export")
                      && skill.contains("vibefocus_bubble_style_export")
                      && skill.contains("vibefocus_bubble_theme_create")
                      && skill.contains("vibefocus_bubble_style_create")
                      && skill.contains("settings_write_disabled")
                      && skill.contains("Resources/schema/bubble-theme.schema.json")
                      && skill.contains("Resources/schema/bubble-style.schema.json"))
        }

        // MARK: C. 技能包 IO 全链（临时 home）
        do {
            let tmp = NSTemporaryDirectory() + "vf-onboard-\(UUID().uuidString.prefix(8))"
            defer { try? FileManager.default.removeItem(atPath: tmp) }

            check("onboard: 未安装时 status=false",
                  !AgentOnboarding.isSkillInstalled(home: tmp, port: 39277, token: "tkdemo"))
            let install = AgentOnboarding.installSkill(home: tmp, port: 39277, token: "tkdemo")
            check("onboard: 安装 ok", install.ok && install.changed)
            check("onboard: 安装后 status=true",
                  AgentOnboarding.isSkillInstalled(home: tmp, port: 39277, token: "tkdemo"))
            check("onboard: SKILL.md 权限 0600",
                  (try? FileManager.default.attributesOfItem(atPath: AgentOnboarding.skillFilePath(home: tmp))[.posixPermissions] as? Int) ?? 0 == 0o600)
            let again = AgentOnboarding.installSkill(home: tmp, port: 39277, token: "tkdemo")
            check("onboard: 重复安装→幂等", again.ok && !again.changed)
            let rotated = AgentOnboarding.installSkill(home: tmp, port: 39277, token: "tk-new")
            check("onboard: 凭证轮换→更新注册语义", rotated.ok && rotated.changed)

            let uninstall = AgentOnboarding.uninstallSkill(home: tmp)
            check("onboard: 卸载 ok", uninstall.ok && uninstall.changed)
            check("onboard: 卸载后文件不存在",
                  !FileManager.default.fileExists(atPath: AgentOnboarding.skillFilePath(home: tmp)))
            check("onboard: 空目录一并摘除",
                  !FileManager.default.fileExists(atPath: AgentOnboarding.skillDirectory(home: tmp)))
            let uninstallAgain = AgentOnboarding.uninstallSkill(home: tmp)
            check("onboard: 未安装卸载→幂等", uninstallAgain.ok && !uninstallAgain.changed)
        }

        // MARK: D. 安装/卸载的 IO 失败臂（2026-11-23 补口）
        // 此前只测成功链：安装 catch（目录建不出来）与卸载 catch（删不掉）都零覆盖。
        // 用「父路径占成普通文件」强制失败，不动用户真实目录。
        do {
            let tmp = NSTemporaryDirectory() + "vf-onboard-err-\(UUID().uuidString.prefix(8))"
            try? FileManager.default.createDirectory(atPath: tmp, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: tmp) }

            // 让 skills 目录位置被普通文件占住 → createDirectory 必失败
            let blockedHome = tmp + "/blocked-home"
            let skillsDir = blockedHome + "/.claude/skills"
            try? FileManager.default.createDirectory(atPath: blockedHome + "/.claude",
                                                    withIntermediateDirectories: true)
            try? "occupied".write(toFile: skillsDir, atomically: true, encoding: .utf8)
            let failedInstall = AgentOnboarding.installSkill(home: blockedHome, port: 39277, token: "tk")
            check("onboard: 目录不可建 → 安装如实失败（不崩）",
                  !failedInstall.ok && !failedInstall.changed
                  && failedInstall.message.hasPrefix("安装失败"))
            check("onboard: 安装失败不留下半成品",
                  !FileManager.default.fileExists(atPath: AgentOnboarding.skillFilePath(home: blockedHome)))

            // 卸载的失败臂：SKILL.md 换成普通目录时 removeItem 仍会删掉（目录可删），
            // 因此失败臂需要真正不可删的条件——把技能目录本身设为只读（0555）
            // 让删除其中的 SKILL.md 失败。macOS 上目录无写位即不可删条目。
            let realHome = tmp + "/real-home"
            try? FileManager.default.createDirectory(atPath: realHome, withIntermediateDirectories: true)
            _ = AgentOnboarding.installSkill(home: realHome, port: 39277, token: "tk")
            check("onboard: 前置安装成功",
                  AgentOnboarding.isSkillInstalled(home: realHome, port: 39277, token: "tk"))
            let skillDir = AgentOnboarding.skillDirectory(home: realHome)
            try? FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: skillDir)
            defer {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: skillDir)
            }
            let failedUninstall = AgentOnboarding.uninstallSkill(home: realHome)
            // root 用户（CI runner 非 root）可绕过只读目录；仅在真的失败时断言失败形态，
            // 否则（特权环境）断言如实成功——两种环境都锁「不崩 + 如实上报」。
            if failedUninstall.ok {
                check("onboard: 特权环境可删只读目录 → 如实成功", failedUninstall.changed)
            } else {
                check("onboard: 不可删 → 如实失败且文案前缀正确",
                      !failedUninstall.changed && failedUninstall.message.hasPrefix("卸载失败"))
            }
        }
    }
}
