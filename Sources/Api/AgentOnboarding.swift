import Foundation

// Agent 接入物料（2026-09-26 安全+上手批）：
// ① 接入提示词——一段可直接粘给任何 AI 的完整说明（含本机真实凭证与能力速览），
//    设置页一键复制；
// ② Claude 技能包（SKILL.md）——装入 ~/.claude/skills/vibefocus/，之后每个
//    Claude Code 会话原生自带「怎么用 vibe-focus」的知识，无需重复粘贴。
// 两者同源：正文都从 generateBody 派生（单一事实源），凭证由调用方传入。

/// 技能包宿主目标（第四十八轮 T2）：Claude Code (~/.claude/skills) 与 Codex CLI (~/.codex/skills)。
/// public：被 public enum AgentCLICommand 的关联值引用（Swift 要求 public 枚举的关联类型同为 public）。
public enum AgentSkillHost: String, CaseIterable, Equatable, Sendable {
    case claude
    case codex

    public var displayName: String {
        switch self {
        case .claude: return "Claude Code"
        case .codex: return "Codex CLI"
        }
    }

    /// 技能目录根（相对 home）
    public var skillsDirRelative: String {
        switch self {
        case .claude: return ".claude/skills"
        case .codex: return ".codex/skills"
        }
    }
}

/// CLI `--host` 选择（claude / codex / both）。
public enum AgentSkillHostSelection: String, CaseIterable, Equatable, Sendable {
    case claude
    case codex
    case both

    public var hosts: [AgentSkillHost] {
        switch self {
        case .claude: return [.claude]
        case .codex: return [.codex]
        case .both: return [.claude, .codex]
        }
    }
}

enum AgentOnboarding {

    static let skillName = "vibefocus"

    static func skillDirectory(home: String = NSHomeDirectory(), host: AgentSkillHost = .claude) -> String {
        (home as NSString).appendingPathComponent("\(host.skillsDirRelative)/\(skillName)")
    }

    static func skillFilePath(home: String = NSHomeDirectory(), host: AgentSkillHost = .claude) -> String {
        (skillDirectory(home: home, host: host) as NSString).appendingPathComponent("SKILL.md")
    }

    // MARK: - 正文（提示词与技能包共用）

    static func generateBody(port: Int, token: String) -> String {
        """
        ## 连接凭证（本机授权，勿外传）
        - HTTP 命令接口：`http://127.0.0.1:\(port)/api/v1/*`
        - 鉴权 header：`X-VibeFocus-Token: \(token)`
        - 接口仅限本机回环访问；远程场景请走 SSH 隧道。

        ## 命令行（首选；读类免凭证、App 未运行也能用）
        ```
        VibeFocusHotkeys status                 # 状态总览
        VibeFocusHotkeys windows list           # 看见屏幕上的窗口（id/标题/位置/是否主屏）
        VibeFocusHotkeys sessions list          # live 会话与绑定
        VibeFocusHotkeys windows move-main --id <N>      # 窗口拉回主屏
        VibeFocusHotkeys windows layout --preset leftHalf # 前台窗摆位
        VibeFocusHotkeys grid create --rows 2 --cols 3   # 铺终端网格（需授权）
        VibeFocusHotkeys snapshot capture / restore [--id ...]  # 布局快照=撤销点
        VibeFocusHotkeys notify --text "需要你确认"       # 向用户发通知
        VibeFocusHotkeys settings get / settings set --key sound.volume --value 0.5
        VibeFocusHotkeys bubble theme list / bubble theme set --id <id>
        VibeFocusHotkeys bubble style list / bubble style set --id <id>
        VibeFocusHotkeys help                   # 全部命令与参数一览
        VibeFocusHotkeys skill list [--host claude|codex|both]
        VibeFocusHotkeys skill install [--host claude|codex|both]
        VibeFocusHotkeys skill uninstall [--host claude|codex|both]
        VibeFocusHotkeys mcp status [--host claude|codex|both]
        VibeFocusHotkeys mcp register [--host claude|codex|both]
        VibeFocusHotkeys mcp unregister [--host claude|codex|both]
        ```

        ## 给 AI 自己装上技能包与 MCP（AI 可自配，不靠人点设置页）
        1. `skill list` 看已装状态；`skill install --host both` 把本技能装入
           `~/.claude/skills/vibefocus/SKILL.md` 与 `~/.codex/skills/vibefocus/SKILL.md`
           （凭证内嵌、0600 权限；只写自己目录，不碰用户其它技能）。
        2. `mcp status` 看 MCP 注册；`mcp register --host both` 把 vibefocus_* 工具
           注册进 `~/.claude.json` 与 `~/.codex/config.toml`（写标记块、幂等）；
           `mcp unregister --host both` 摘除。

        ## 给输入气泡定制主题（SKILL 配置开发）
        1. 先 `VibeFocusHotkeys bubble theme list` 看现有主题与内置 id
           （cream / sakura / midnight / terminal / paper / mono）。
        2. 把想要的样式写进 `~/.vibefocus/bubble-themes.json`（UTF‑8 JSON；同目录
           `bubble-themes.example.json` 是模板，可复制改名）。不需要的字段一律省略，
           自动从 `parent` 继承——只改 accent 一个颜色就只用写它。
           字段：background / border / accent / accentPeach / text / dim / hint /
           buttonText / codeBackground / draftBadge / rowFill / rowBorder（颜色 "#RRGGBB" 或
           {light, dark}）、backgroundAlpha、cornerRadius、buttonStyle
           （gradientPill / solidRounded / outline / square）、buttonCornerRadius、
           squareCornerRadius、outlineStrokeWidth、closeStrokeWidth、closeAlpha、
           closeInset、gripStrokeWidth、gripAlpha、gripOffsets、badgeFillAlpha、
           panelBackgroundAlpha、panelBorderWidth、rowBorderWidth、rowInset、
           rowCornerRadius、historyStrokeWidth、historyAlpha、codeFontFamily、
           headingFontSizes（{"1":20,…,"6":12}）、headingBoldMinLevel、
           headingAccentMaxLevel、roleFonts（{角色:{family,size,weight}}）、font
           （{family, size, weight}，family 必须是系统已装字体，如 Menlo）。
        3. `settings set --key bubble.appearance --value dark|light|system` 选外观槽。
        4. `bubble theme set --id <你的 id>` 启用（需「允许 Agent 修改设置」授权）。
           解析告警会出现在 `bubble theme list` 的 warnings 字段，照此自检即可。

        ## 给输入气泡定制版式（与主题独立，可任意组合）
        主题管配色，版式管排布：留白、底栏高度、提示/历史钮/握把显隐、行距、描边与历史面板几何。
        1. `VibeFocusHotkeys bubble style list` 看内置样式（standard / compact /
           relaxed / minimal）。
        2. 写 `~/.vibefocus/bubble-styles.json`（模板 bubble-styles.example.json）。
           除 id 外全可省略，按 parent 继承；字段：parent、contentInsetX、contentTopGap、
           barHeight、barInsetX、controlGap、showHint、showHistoryButton、
           showResizeGrip、textInsetX、textInsetY、lineFragmentPadding、
           lineHeightMultiple、borderWidth、hasShadow；底栏几何：gripSide、
           gripTrailing、gripYOffset、buttonWidth、buttonHeight、buttonY、
           buttonGripGap、historyY、historyWidth、historyHeight、hintY、hintHeight、
           hintRightGap、scrollMinHeight、closeSide、closeMargin；历史面板与行几何：
           panelWidth、panelHeightRatio、panelHeightMin、panelVerticalMargin、
           scrollX、scrollY、scrollBottomGap、headerHeight、headerTitleX、
           headerTitleWidth、headerTitleHeight、headerTitleYInset、toastX、
           toastYInset、toastWidthInset、toastHeight、closeTrailing、
           closeButtonWidth、clearTrailing、clearButtonWidth、headerButtonHeight、
           segmentedX、segmentedYInset、segmentedWidth、segmentedHeight、countX、
           countYInset、countWidth、countHeight、searchX、searchTrailing、
           searchHeight、rowCollapsedHeight、rowExpandedExtraHeight、rowSpacing、
           rowX、rowYOffset、rowWidthInset、rowListPad、rowHeaderTopInset、
           rowLineHeight、badgeX、badgeYOffset、badgeHeight、draftBadgeWidth、
           submittedBadgeWidth、timeGap、timeWidth、timeHeight、deleteTrailing、
           smallButtonY、smallButtonSize、rowActionWidth、rowActionGap、titleGap、
           titleMargin、previewX、previewY、previewHeight、expandedX、expandedY、
           expandedBottomPad、textInsetWidth、panelOriginMargin。
        3. `bubble style set --id <你的 id>` 启用（同样需要设置写授权）。

        ## 行为守则
        1. 动窗口/建网格/改设置前，先 `settings get` 或对应读接口确认现状；改动要留痕、可撤销（快照优先）。
        2. 分级授权由用户在设置页控制：只读默认开；摆窗口、建网格、改设置各自需要用户显式开启，未开启时接口会返回 403——如实告知用户，不要重试绕过。
        3. 永远不要尝试修改：热键、辅助功能权限、token、端口、Agent 授权开关本身（这些只读）。
        4. 向用户汇报时用 `notify`；等待用户输入时说明你已发通知。
        """
    }

    /// 设置页一键复制的完整提示词（比技能包多一段引子，可直接粘进对话）。
    static func generatePrompt(port: Int, token: String) -> String {
        """
        你可以通过以下方式操作本机的 VibeFocus（多终端会话编排工具：窗口进出主屏、铺终端网格、布局快照、会话通知）。

        \(generateBody(port: port, token: token))

        请先读取现状（windows list / sessions list / settings get）再行动；需要未授权能力时直接告诉我去设置页开启。
        """
    }

    /// Claude 技能包 SKILL.md（frontmatter + 正文）。
    static func generateSKILLMarkdown(port: Int, token: String) -> String {
        """
        ---
        name: \(skillName)
        description: 操作本机 VibeFocus——看窗口/会话、摆窗口、铺终端网格、布局快照与恢复、向用户发通知、读写白名单设置。用户提到窗口、格子、布局、提醒时使用。
        ---

        # VibeFocus Agent 接入

        \(generateBody(port: port, token: token))
        """
    }

    // MARK: - 技能包 IO 壳

    struct InstallResult: Equatable {
        let ok: Bool
        let changed: Bool
        let message: String
    }

    static func isSkillInstalled(home: String = NSHomeDirectory(), port: Int, token: String, host: AgentSkillHost = .claude) -> Bool {
        let expected = generateSKILLMarkdown(port: port, token: token)
        guard let current = try? String(contentsOfFile: skillFilePath(home: home, host: host), encoding: .utf8) else {
            return false
        }
        return current == expected
    }

    @discardableResult
    static func installSkill(home: String = NSHomeDirectory(), port: Int, token: String, host: AgentSkillHost = .claude) -> InstallResult {
        let dir = skillDirectory(home: home, host: host)
        let path = skillFilePath(home: home, host: host)
        let content = generateSKILLMarkdown(port: port, token: token)
        if let current = try? String(contentsOfFile: path, encoding: .utf8), current == content {
            return InstallResult(ok: true, changed: false, message: "技能包已是最新（\(path)）")
        }
        do {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try content.write(toFile: path, atomically: true, encoding: .utf8)
            // 内含凭证：0600，与 hook-config.json 同标准。
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
            return InstallResult(ok: true, changed: true, message: "已安装技能包（\(path)）")
        } catch {
            return InstallResult(ok: false, changed: false, message: "安装失败：\(error.localizedDescription)")
        }
    }

    @discardableResult
    static func uninstallSkill(home: String = NSHomeDirectory(), host: AgentSkillHost = .claude) -> InstallResult {
        let path = skillFilePath(home: home, host: host)
        guard FileManager.default.fileExists(atPath: path) else {
            return InstallResult(ok: true, changed: false, message: "技能包未安装")
        }
        do {
            try FileManager.default.removeItem(atPath: path)
            // 目录若空一并摘除（不碰用户其他技能目录）。
            let dir = skillDirectory(home: home, host: host)
            if let entries = try? FileManager.default.contentsOfDirectory(atPath: dir), entries.isEmpty {
                try? FileManager.default.removeItem(atPath: dir)
            }
            return InstallResult(ok: true, changed: true, message: "已卸载技能包")
        } catch {
            return InstallResult(ok: false, changed: false, message: "卸载失败：\(error.localizedDescription)")
        }
    }
}
