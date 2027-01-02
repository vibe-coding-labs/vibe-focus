import Foundation

// Agent 设置目录（design-agent-access.md「全量设置项 Agent 化」批）：
// 整个设置界面的每一项都对 Agent 开放**读**（L0）；**写**走独立授权开关
// `agentAllowSettingsWrite`（默认关）+ 白名单。安全/凭据/热键/授权类
// （改热键、AX 权限、端口/token、LAN、yabai SA、Agent 授权开关自身、MCP 注册、
// hook/Codex 安装卸载、登录项）**永不入写表**——那是人的专属，读侧照常可见。
// 单一事实源：本目录 = GET 全量读 + POST 白名单写 + 校验钳制的唯一出处。

// MARK: - 值类型与规格

enum AgentSettingValueKind: Equatable {
    case bool
    case int(range: ClosedRange<Int>)
    case double(range: ClosedRange<Double>)
    case option(cases: [String])
    case text(maxLength: Int)

    var typeName: String {
        switch self {
        case .bool: return "bool"
        case .int: return "int"
        case .double: return "double"
        case .option: return "option"
        case .text: return "text"
        }
    }
}

struct AgentSettingSpec {
    let key: String
    let category: String
    let kind: AgentSettingValueKind
    let summary: String
    /// 校验通过的代表性样值（Runner 全表回环用）
    let sample: Any
}

// MARK: - 校验与归一化（纯函数）

/// 归一化后的类型安全设置值：validate 与 apply 共用同一条解析路径——
/// 结构上杜绝「校验通过但施用强转失败」的漂移（审计批消灭 29 处 as!）。
enum AgentSettingValue: Equatable {
    case bool(Bool)
    case int(Int)
    case double(Double)
    case option(String)
    case text(String)

    var displayValue: String {
        switch self {
        case .bool(let v): return String(v)
        case .int(let v): return String(v)
        case .double(let v): return String(v)
        case .option(let v): return v
        case .text(let v): return v
        }
    }
}

enum AgentSettingsValidator {
    enum Outcome: Equatable {
        case ok(AgentSettingValue)
        case badType
        case outOfRange

        static func == (lhs: Outcome, rhs: Outcome) -> Bool {
            switch (lhs, rhs) {
            case (.ok, .ok): return true
            case (.badType, .badType): return true
            case (.outOfRange, .outOfRange): return true
            default: return false
            }
        }
    }

    /// 类型校验 + 归一化一步到位。JSON 桥接值（NSNumber）与 Swift 字面量统一处理；
    /// Bool 不冒充数字（NSNumber 桥接陷阱，decodeWindowID 同款教训）。
    static func normalize(kind: AgentSettingValueKind, raw: Any) -> Outcome {
        switch kind {
        case .bool:
            guard let b = raw as? Bool else { return .badType }
            return .ok(.bool(b))
        case .int(let range):
            guard let n = raw as? NSNumber, !(raw is Bool) else { return .badType }
            // 整性检查：JSON 2.5 也是 NSNumber，intValue 会截断成 2 被误收（审计实锤）
            let d = n.doubleValue
            guard d == d.rounded() else { return .badType }
            let i = n.intValue
            guard range.contains(i) else { return .outOfRange }
            return .ok(.int(i))
        case .double(let range):
            guard let n = raw as? NSNumber, !(raw is Bool) else { return .badType }
            let d = n.doubleValue
            guard range.contains(d) else { return .outOfRange }
            return .ok(.double(d))
        case .option(let cases):
            guard let s = raw as? String else { return .badType }
            return cases.contains(s) ? .ok(.option(s)) : .outOfRange
        case .text(let maxLength):
            guard let s = raw as? String else { return .badType }
            return (1...maxLength).contains(s.count) ? .ok(.text(s)) : .outOfRange
        }
    }
}

// MARK: - 目录

@MainActor
enum AgentSettingsCatalog {

    // MARK: 白名单（agent 可写）

    static let soundTypes = CompletionSoundType.allCases.map(\.rawValue)
    static let voiceModes = VoiceAnnouncementMode.allCases.map(\.rawValue)
    static let overlayPositions = IndexPosition.allCases.map(\.rawValue)

    static let specs: [AgentSettingSpec] = [
        // 提示音
        AgentSettingSpec(key: "sound.type", category: "sound", kind: .option(cases: soundTypes), summary: "完成提示音类型（none=静默）", sample: "builtin_ding"),
        AgentSettingSpec(key: "sound.volume", category: "sound", kind: .double(range: 0...1), summary: "提示音音量", sample: 0.5),
        AgentSettingSpec(key: "sound.minPlayIntervalSeconds", category: "sound", kind: .int(range: 0...600), summary: "两次完成音最小间隔秒（0=不限）", sample: 5),
        AgentSettingSpec(key: "sound.quietHoursEnabled", category: "sound", kind: .bool, summary: "免打扰时段总开关", sample: true),
        AgentSettingSpec(key: "sound.quietStartHour", category: "sound", kind: .int(range: 0...23), summary: "免打扰起始小时", sample: 22),
        AgentSettingSpec(key: "sound.quietEndHour", category: "sound", kind: .int(range: 0...23), summary: "免打扰结束小时", sample: 8),
        // 语音播报
        AgentSettingSpec(key: "voice.mode", category: "voice", kind: .option(cases: voiceModes), summary: "语音播报模式（none=不播）", sample: "none"),
        AgentSettingSpec(key: "voice.templateText", category: "voice", kind: .text(maxLength: 500), summary: "播报文案模板", sample: "{project_name} 完成"),
        AgentSettingSpec(key: "voice.volume", category: "voice", kind: .double(range: 0...1), summary: "TTS 音量", sample: 0.7),
        AgentSettingSpec(key: "voice.speechRate", category: "voice", kind: .int(range: 100...300), summary: "TTS 语速", sample: 180),
        AgentSettingSpec(key: "voice.llmMaxChars", category: "voice", kind: .int(range: 10...100), summary: "LLM 总结最大字数", sample: 30),
        // 输入气泡
        AgentSettingSpec(key: "bubble.enabled", category: "bubble", kind: .bool, summary: "输入气泡总开关", sample: true),
        AgentSettingSpec(key: "bubble.autoShowOnFocus", category: "bubble", kind: .bool, summary: "聚焦目标窗自动弹出", sample: true),
        AgentSettingSpec(key: "bubble.autoShowOnMoveToMain", category: "bubble", kind: .bool, summary: "窗到主屏自动弹出", sample: false),
        AgentSettingSpec(key: "bubble.autoHide", category: "bubble", kind: .bool, summary: "失焦自动隐藏", sample: true),
        AgentSettingSpec(key: "bubble.autoRestoreOnSubmit", category: "bubble", kind: .bool, summary: "提交后自动归位", sample: true),
        AgentSettingSpec(key: "bubble.submitOnEnter", category: "bubble", kind: .bool, summary: "回车提交", sample: true),
        AgentSettingSpec(key: "bubble.historyLimit", category: "bubble", kind: .int(range: 50...10000), summary: "历史上限条数", sample: 200),
        // B384 主题样式：主题 id 是开放集合（内置 + 用户自定义），校验器按
        // option(cases:) 无法枚举 → 样例取内置合法值，apply 侧另查目录兜底。
        AgentSettingSpec(key: "bubble.theme", category: "bubble", kind: .text(maxLength: 64), summary: "气泡主题 id（内置或 ~/.vibefocus/bubble-themes.json 自定义）", sample: "sakura"),
        AgentSettingSpec(key: "bubble.appearance", category: "bubble", kind: .option(cases: ["system", "light", "dark"]), summary: "气泡外观策略（跟随系统/始终亮/始终暗）", sample: "dark"),
        // B385 版式样式：与主题正交（留白/底栏/控件显隐/行距），开放集合同主题
        AgentSettingSpec(key: "bubble.style", category: "bubble", kind: .text(maxLength: 64), summary: "气泡版式样式 id（内置 standard/compact/relaxed/minimal/wide/dense 或 ~/.vibefocus/bubble-styles.json 自定义）", sample: "compact"),
        // 终端网格
        AgentSettingSpec(key: "grid.rows", category: "grid", kind: .int(range: 1...8), summary: "网格行数", sample: 2),
        AgentSettingSpec(key: "grid.cols", category: "grid", kind: .int(range: 1...8), summary: "网格列数", sample: 3),
        AgentSettingSpec(key: "grid.gap", category: "grid", kind: .double(range: 0...40), summary: "格间距 px", sample: 8),
        AgentSettingSpec(key: "grid.autoRestoreEnabled", category: "grid", kind: .bool, summary: "开机自动恢复网格", sample: false),
        // 屏幕序号浮层
        AgentSettingSpec(key: "overlay.enabled", category: "overlay", kind: .bool, summary: "屏幕序号角标显隐", sample: true),
        AgentSettingSpec(key: "overlay.position", category: "overlay", kind: .option(cases: overlayPositions), summary: "角标位置", sample: "topRight"),
        // 标题编辑
        AgentSettingSpec(key: "titleEditor.enabled", category: "title", kind: .bool, summary: "标题编辑总开关", sample: true),
        // Hook 触发（行为级；B192 变更留痕已在位）
        AgentSettingSpec(key: "hook.triggerOnStop", category: "hook", kind: .bool, summary: "Stop 完成拉主屏", sample: false),
        AgentSettingSpec(key: "hook.triggerOnSessionEnd", category: "hook", kind: .bool, summary: "SessionEnd 拉主屏", sample: false),
        AgentSettingSpec(key: "hook.autoRestoreOnPromptSubmit", category: "hook", kind: .bool, summary: "提交后归位", sample: true),
        AgentSettingSpec(key: "hook.notifyOnNotification", category: "hook", kind: .bool, summary: "等待输入系统通知", sample: true)
    ]

    static let writable: [String: AgentSettingSpec] = {
        Dictionary(uniqueKeysWithValues: specs.map { ($0.key, $0) })
    }()

    // MARK: 永久人属（读得到、改不了；POST 到这些键 = 403 settings_key_readonly）

    static let readonlyKeys: [String] = [
        "hotkey.main", "hotkey.bubble", "hotkey.layoutEnabled",
        "permissions.accessibility", "loginItem.enabled",
        "yabai.integration", "yabai.saAvailable",
        "hook.enabled", "hook.port", "hook.token", "hook.lanMode",
        "codex.installed", "mcp.registeredClaude", "mcp.registeredCodex",
        "agentAccess.enabled", "agentAccess.allowWindowOps",
        "agentAccess.allowCreateWindows", "agentAccess.allowSettingsWrite",
        "bubble.hotKey", "bubble.width", "bubble.height", "titleEditor.hotKeyEnabled",
        "sound.customSoundPath", "voice.llmApiBase", "voice.llmApiKey", "voice.llmModel"
    ]

    // MARK: 读全量（GET /api/v1/settings 的 data 段）

    static func readAll() -> [String: Any] {
        let sound = SoundManager.shared.preferences
        let voice = VoiceAnnouncementManager.shared.preferences
        let bubble = { () -> [String: Any] in
            [
                "enabled": InputBubblePreferences.isEnabled,
                "autoShowOnFocus": InputBubblePreferences.autoShowOnFocus,
                "autoShowOnMoveToMain": InputBubblePreferences.autoShowOnMoveToMain,
                "autoHide": InputBubblePreferences.autoHide,
                "autoRestoreOnSubmit": InputBubblePreferences.autoRestoreOnSubmit,
                "submitOnEnter": InputBubblePreferences.submitOnEnter,
                "historyLimit": InputBubblePreferences.historyLimit,
                "theme": InputBubblePreferences.themeID,
                "appearance": InputBubblePreferences.appearanceOverride.rawValue,
                "availableThemes": InputBubbleThemeCatalog.allThemes.map { [
                    "id": $0.id, "name": $0.name, "builtin": $0.isBuiltin
                ] },
                "themeWarnings": InputBubbleThemeCatalog.userThemeWarnings,
                "style": InputBubblePreferences.styleID,
                "availableStyles": InputBubbleStyleCatalog.allStyles.map { [
                    "id": $0.id, "name": $0.name, "builtin": $0.isBuiltin
                ] },
                "styleWarnings": InputBubbleStyleCatalog.userStyleWarnings,
                // T4：完整 token 清单 + 当前解析结果（CLI list/export 同源；MCP vibefocus_settings 自动暴露）
                "themeTokens": InputBubbleSpecFieldCatalog.themeFields,
                "styleTokens": InputBubbleSpecFieldCatalog.styleFields,
                "themeSchema": InputBubbleSpecReport.fieldSchema(kind: .theme),
                "styleSchema": InputBubbleSpecReport.fieldSchema(kind: .style),
                "resolvedTheme": InputBubbleSpecReport.themeEntry(
                    InputBubbleThemeCatalog.activeTheme(), home: NSHomeDirectory()),
                "resolvedStyle": InputBubbleSpecReport.styleEntry(
                    InputBubbleStyleCatalog.activeStyle()),
                "effectiveStyle": InputBubbleSpecReport.styleEntry(
                    InputBubbleStyleCatalog.effectiveActiveStyle()),
                "themeBinding": InputBubbleSpecReport.styleBindingDescription(
                    InputBubbleThemeCatalog.activeTheme().styleBinding)
            ]
        }()
        let data: [String: Any] = [
            "writable": specs.map { [
                "key": $0.key,
                "type": $0.kind.typeName,
                "category": $0.category,
                "summary": $0.summary
            ] },
            "readonly": readonlyKeys,
            "hook": [
                "triggerOnStop": ClaudeHookPreferences.triggerOnStop,
                "triggerOnSessionEnd": ClaudeHookPreferences.triggerOnSessionEnd,
                "autoRestoreOnPromptSubmit": ClaudeHookPreferences.autoRestoreOnPromptSubmit,
                "notifyOnNotification": ClaudeHookPreferences.notifyOnNotification
            ],
            "grid": [
                "rows": TerminalGridPreferences.rows,
                "cols": TerminalGridPreferences.cols,
                "gap": TerminalGridPreferences.gap,
                "autoRestoreEnabled": TerminalGridPreferences.autoRestoreEnabled
            ],
            "sound": [
                "soundType": sound.soundType.rawValue,
                "volume": sound.volume,
                "quietHoursEnabled": sound.quietHoursEnabled,
                "quietStartHour": sound.quietStartHour,
                "quietEndHour": sound.quietEndHour,
                "minPlayIntervalSeconds": sound.minPlayIntervalSeconds
            ],
            "voice": [
                "mode": voice.mode.rawValue,
                "templateText": voice.templateText,
                "volume": voice.volume,
                "speechRate": voice.speechRate,
                "llmMaxChars": voice.llmMaxChars
            ],
            "bubble": bubble,
            // T7：overlayEnabled 保留（兼容既有断言）；overlay.position / titleEditor.enabled
            // 此前写后无 GET 现值字段，补齐为与 32 项可写目录一一对应的读回路径。
            "overlayEnabled": ScreenOverlayManager.shared.preferences.isEnabled,
            "overlayPosition": ScreenOverlayManager.shared.preferences.position.rawValue,
            "titleEditorEnabled": TitleEditorPreferences.isEnabled
        ]
        return data
    }

    // MARK: 应用（写侧唯一入口；返回 nil=成功，否则失败原因）

    static func apply(key: String, raw: Any) -> String? {
        guard let spec = writable[key] else {
            return readonlyKeys.contains(key) ? "settings_key_readonly" : "settings_key_unknown"
        }
        let value: AgentSettingValue
        switch AgentSettingsValidator.normalize(kind: spec.kind, raw: raw) {
        case .ok(let v): value = v
        case .badType: return "settings_value_invalid"
        case .outOfRange: return "settings_value_invalid"
        }
        let boolV: Bool
        let intV: Int
        let doubleV: Double
        let stringV: String
        switch value {
        case .bool(let v): boolV = v; intV = v ? 1 : 0; doubleV = v ? 1 : 0; stringV = v ? "true" : "false"
        case .int(let v): boolV = v != 0; intV = v; doubleV = Double(v); stringV = String(v)
        case .double(let v): boolV = v != 0; intV = Int(v); doubleV = v; stringV = String(v)
        case .option(let v): boolV = false; intV = 0; doubleV = 0; stringV = v
        case .text(let v): boolV = false; intV = 0; doubleV = 0; stringV = v
        }
        switch key {
        // 提示音
        case "sound.type":
            SoundManager.shared.updateSoundType(CompletionSoundType(rawValue: stringV)!)
        case "sound.volume":
            SoundManager.shared.updateVolume(Float(doubleV))
        case "sound.minPlayIntervalSeconds":
            SoundManager.shared.updateMinPlayInterval(intV)
        case "sound.quietHoursEnabled":
            SoundManager.shared.updateQuietHours(enabled: boolV, startHour: SoundManager.shared.preferences.quietStartHour, endHour: SoundManager.shared.preferences.quietEndHour)
        case "sound.quietStartHour":
            SoundManager.shared.updateQuietHours(enabled: SoundManager.shared.preferences.quietHoursEnabled, startHour: intV, endHour: SoundManager.shared.preferences.quietEndHour)
        case "sound.quietEndHour":
            SoundManager.shared.updateQuietHours(enabled: SoundManager.shared.preferences.quietHoursEnabled, startHour: SoundManager.shared.preferences.quietStartHour, endHour: intV)
        // 语音
        case "voice.mode":
            VoiceAnnouncementManager.shared.updateMode(VoiceAnnouncementMode(rawValue: stringV)!)
        case "voice.templateText":
            VoiceAnnouncementManager.shared.updateTemplateText(stringV)
        case "voice.volume":
            VoiceAnnouncementManager.shared.updateVolume(Float(doubleV))
        case "voice.speechRate":
            VoiceAnnouncementManager.shared.updateSpeechRate(Float(doubleV))
        case "voice.llmMaxChars":
            VoiceAnnouncementManager.shared.updateLLMMaxChars(intV)
        // 气泡
        case "bubble.enabled": InputBubblePreferences.isEnabled = boolV
        case "bubble.autoShowOnFocus": InputBubblePreferences.autoShowOnFocus = boolV
        case "bubble.autoShowOnMoveToMain": InputBubblePreferences.autoShowOnMoveToMain = boolV
        case "bubble.autoHide": InputBubblePreferences.autoHide = boolV
        case "bubble.autoRestoreOnSubmit": InputBubblePreferences.autoRestoreOnSubmit = boolV
        case "bubble.submitOnEnter": InputBubblePreferences.submitOnEnter = boolV
        case "bubble.historyLimit": InputBubblePreferences.historyLimit = intV
        case "bubble.theme":
            // 主题 id 须能在当前目录（内置 + 已加载用户主题）里解析；否则拒绝，
            // 避免写入后气泡落到未知主题。写前重读一次用户主题文件（Agent 刚写完
            // bubble-themes.json 再设主题的常见时序）。
            InputBubbleThemeCatalog.reloadUserThemes()
            let known = InputBubbleThemeCatalog.builtins.map(\.id)
                + Array(InputBubbleThemeCatalog.userThemes.keys)
            guard known.contains(stringV) else { return "settings_value_invalid" }
            InputBubblePreferences.themeID = stringV
        case "bubble.appearance":
            guard let mode = ThemeAppearanceOverride(rawValue: stringV) else {
                return "settings_value_invalid"
            }
            InputBubblePreferences.appearanceOverride = mode
        case "bubble.style":
            // 同主题口径：写前重读用户样式文件并刷新目录缓存（Agent 刚写完
            // bubble-styles.json 再设样式时，activeStyle() 必须命中新缓存——
            // 2026-12-25 T2 修复：此前只 parse 不 reload，缓存不同步导致回退 standard）。
            InputBubbleStyleCatalog.reloadUserStyles()
            let known = InputBubbleStyleCatalog.builtins.map(\.id)
                + Array(InputBubbleStyleCatalog.userStyles.keys)
            guard known.contains(stringV) else { return "settings_value_invalid" }
            InputBubblePreferences.styleID = stringV
        // 网格
        case "grid.rows": TerminalGridPreferences.rows = intV
        case "grid.cols": TerminalGridPreferences.cols = intV
        case "grid.gap": TerminalGridPreferences.gap = doubleV
        case "grid.autoRestoreEnabled": TerminalGridPreferences.autoRestoreEnabled = boolV
        // 浮层
        case "overlay.enabled": ScreenOverlayManager.shared.setEnabled(boolV)
        case "overlay.position":
            if let pos = IndexPosition(rawValue: stringV) {
                ScreenOverlayManager.shared.updatePosition(pos)
            }
        // 标题编辑
        case "titleEditor.enabled": TitleEditorPreferences.isEnabled = boolV
        // Hook 触发（各自带变更留痕）
        case "hook.triggerOnStop": ClaudeHookPreferences.triggerOnStop = boolV
        case "hook.triggerOnSessionEnd": ClaudeHookPreferences.triggerOnSessionEnd = boolV
        case "hook.autoRestoreOnPromptSubmit": ClaudeHookPreferences.autoRestoreOnPromptSubmit = boolV
        case "hook.notifyOnNotification": ClaudeHookPreferences.notifyOnNotification = boolV
        default:
            return "settings_key_unknown"
        }
        // 统一留痕：agent 触发的设置变更落 INFO 行（可日志考古归因）
        log("[AgentSettings] setting changed by agent", level: .info, fields: [
            "key": key,
            "value": stringV
        ])
        return nil
    }
}
