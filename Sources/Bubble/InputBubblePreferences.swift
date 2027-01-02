import CoreGraphics
import Foundation

/// 输入气泡编辑器形态（2026-09-20 双形态重构）：
/// plain = 现行多行纯文本；markdown = Typora 式输入即渲染（语法标记保留、
/// 提交的仍是 Markdown 源文本——渲染只换属性不改字符串，注入语义与纯文本一致）。
enum InputBubbleEditorKind: String, CaseIterable, Hashable {
    case plain
    case markdown
}

/// 输入气泡功能偏好（B129 开关 + B133 设置页：尺寸/回车默认行为）。
/// 热键三通道（CGEventTap/Carbon/fallback monitor）都在 isEnabled 闸门后；
/// 数值读取经 clamp 归一（defaults 手写越界不影响 UI 与注入）。
enum InputBubblePreferences {
    private static let enabledKey = "inputBubbleEnabled"
    private static let widthKey = "inputBubbleWidth"
    private static let heightKey = "inputBubbleHeight"
    private static let submitOnEnterKey = "inputBubbleSubmitOnEnter"
    private static let autoShowKey = "inputBubbleAutoShowOnFocus"
    private static let defaultPrefixKey = "inputBubbleDefaultPrefix"
    private static let hotKeyKey = "inputBubbleHotKeyConfiguration"
    private static let autoShowOnMoveToMainKey = "inputBubbleAutoShowOnMoveToMain"
    private static let autoRestoreOnSubmitKey = "inputBubbleAutoRestoreOnSubmit"
    private static let autoHideKey = "inputBubbleAutoHide"
    private static let userPlacedFrameKey = "inputBubbleUserFrame"
    private static let historyLimitKey = "inputBubbleHistoryLimit"
    private static let editorKindKey = "inputBubbleEditorKind"
    // B384 主题样式（2026-12-22）：内置 id 或用户自定义主题 id；外观策略独立
    private static let themeKey = "inputBubbleTheme"
    private static let appearanceOverrideKey = "inputBubbleAppearanceOverride"
    // B385 版式样式：与主题正交（版式密度/留白/控件显隐）
    private static let styleKey = "inputBubbleStyle"

    /// 尺寸合法域与步长（设置页滑杆与 clamp 共用同一事实源）
    static let widthRange: (min: Double, max: Double, step: Double) = (320, 720, 20)
    static let heightRange: (min: Double, max: Double, step: Double) = (100, 300, 10)
    static let defaultWidth: Double = 480
    static let defaultHeight: Double = 150

    /// B175：尺寸变化广播——气泡拖拽落账与设置页滑杆写穿都会触发；
    /// 打开中的气泡面板实时 relayout 与设置页 @State 回写都消费此通知。
    /// 只在值真正变化时发（同值写不广播，联动回路自然收敛）。
    static let sizeDidChangeNotification = Notification.Name("InputBubbleSizeDidChange")

    /// 编辑器形态变化广播：气泡开着时控制器热重建面板（文本/选区/位置保留）；
    /// 关着时下次唤起经面板构建指纹自然生效。同样只在值真正变化时发。
    static let editorKindDidChangeNotification = Notification.Name("InputBubbleEditorKindDidChange")

    /// B384：主题变化广播——气泡/历史面板开着时视图热套用（重绘，不重建面板）；
    /// 预览区与设置页 @State 回写同款。只在值真正变化时发。
    static let themeDidChangeNotification = Notification.Name("InputBubbleThemeDidChange")

    /// 外观策略变化广播（强制亮/暗预览切换）
    static let appearanceOverrideDidChangeNotification = Notification.Name("InputBubbleAppearanceOverrideDidChange")

    /// B385：版式样式变化广播——气泡开着时重排内容（不重建面板，文本/选区保留）
    static let styleDidChangeNotification = Notification.Name("InputBubbleStyleDidChange")

    /// B384：当前主题 id（内置 cream/sakura/midnight/terminal/paper/mono/contrast/sunwarm/forest/morandi 或
    /// ~/.vibefocus/bubble-themes.json 里的自定义 id）。未设置回落 cream；
    /// 主题实际解析归 InputBubbleThemeCatalog.activeTheme（无效 id 由它兜底）。
    static var themeID: String {
        get {
            guard let raw = UserDefaults.standard.string(forKey: themeKey) else { return "cream" }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "cream" : trimmed
        }
        set {
            let normalized = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            let value = normalized.isEmpty ? "cream" : normalized
            let changed = themeID != value
            UserDefaults.standard.set(value, forKey: themeKey)
            if changed {
                NotificationCenter.default.post(name: themeDidChangeNotification, object: nil)
            }
        }
    }

    /// B384：外观策略（system/light/dark）。手写非法 raw 回落 system。
    static var appearanceOverride: ThemeAppearanceOverride {
        get {
            guard let raw = UserDefaults.standard.string(forKey: appearanceOverrideKey),
                  let parsed = ThemeAppearanceOverride(rawValue: raw) else { return .system }
            return parsed
        }
        set {
            let changed = appearanceOverride != newValue
            UserDefaults.standard.set(newValue.rawValue, forKey: appearanceOverrideKey)
            if changed {
                NotificationCenter.default.post(name: appearanceOverrideDidChangeNotification, object: nil)
            }
        }
    }

    /// B385：当前版式样式 id（内置 standard/compact/relaxed/minimal/wide/dense 或
    /// ~/.vibefocus/bubble-styles.json 里的自定义 id）。未设置回落 standard；
    /// 实际解析归 InputBubbleStyleCatalog.activeStyle（无效 id 由它兜底）。
    static var styleID: String {
        get {
            guard let raw = UserDefaults.standard.string(forKey: styleKey) else { return "standard" }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "standard" : trimmed
        }
        set {
            let normalized = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            let value = normalized.isEmpty ? "standard" : normalized
            let changed = styleID != value
            UserDefaults.standard.set(value, forKey: styleKey)
            if changed {
                NotificationCenter.default.post(name: styleDidChangeNotification, object: nil)
            }
        }
    }

    /// 编辑器形态（默认 plain 保持现行行为；defaults 手写非法 raw 回落 plain）。
    static var editorKind: InputBubbleEditorKind {
        get {
            guard let raw = UserDefaults.standard.string(forKey: editorKindKey),
                  let kind = InputBubbleEditorKind(rawValue: raw) else { return .plain }
            return kind
        }
        set {
            let changed = editorKind != newValue
            UserDefaults.standard.set(newValue.rawValue, forKey: editorKindKey)
            if changed {
                NotificationCenter.default.post(name: editorKindDidChangeNotification, object: nil)
            }
        }
    }

    static var isEnabled: Bool {
        get {
            UserDefaults.standard.object(forKey: enabledKey) != nil
                ? UserDefaults.standard.bool(forKey: enabledKey)
                : true
        }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// 气泡宽度（pt）。越界/未设置经 clampedWidth 归一；变化时广播 sizeDidChangeNotification。
    static var bubbleWidth: Double {
        get { clampedWidth(UserDefaults.standard.double(forKey: widthKey)) }
        set {
            let normalized = clampedWidth(newValue)
            let changed = normalized != bubbleWidth
            UserDefaults.standard.set(normalized, forKey: widthKey)
            if changed { postSizeDidChange() }
        }
    }

    /// 气泡高度（pt）。越界/未设置经 clampedHeight 归一；变化时广播 sizeDidChangeNotification。
    static var bubbleHeight: Double {
        get { clampedHeight(UserDefaults.standard.double(forKey: heightKey)) }
        set {
            let normalized = clampedHeight(newValue)
            let changed = normalized != bubbleHeight
            UserDefaults.standard.set(normalized, forKey: heightKey)
            if changed { postSizeDidChange() }
        }
    }

    private static func postSizeDidChange() {
        NotificationCenter.default.post(name: sizeDidChangeNotification, object: nil)
    }

    /// Enter 默认行为：false（默认，B161）=Enter 换行、⌘Enter 注入并提交；
    /// true=Enter 注入并提交、⌘Enter 仅粘贴。
    static var submitOnEnter: Bool {
        get {
            UserDefaults.standard.object(forKey: submitOnEnterKey) != nil
                ? UserDefaults.standard.bool(forKey: submitOnEnterKey)
                : false
        }
        set { UserDefaults.standard.set(newValue, forKey: submitOnEnterKey) }
    }

    /// B161：气泡打开时预填的默认前缀（如 "/goal "，重复性输入免手打；原样保留尾随空格）。
    static var defaultPrefix: String {
        get { UserDefaults.standard.string(forKey: defaultPrefixKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: defaultPrefixKey) }
    }

    /// B160：焦点落到活跃 Claude 会话所在终端窗时自动弹出气泡（默认开；
    /// 快捷键手动唤起不受此开关影响）。
    static var autoShowOnFocus: Bool {
        get {
            UserDefaults.standard.object(forKey: autoShowKey) != nil
                ? UserDefaults.standard.bool(forKey: autoShowKey)
                : true
        }
        set { UserDefaults.standard.set(newValue, forKey: autoShowKey) }
    }

    /// B188：唤起热键（默认 ⌃X，设置页可自定义；JSON 持久化，
    /// 解析失败回落 defaultConfig——手写 defaults 不致崩）。
    static var hotKey: HotKeyConfiguration {
        get {
            guard let data = UserDefaults.standard.data(forKey: hotKeyKey),
                  let decoded = try? JSONDecoder().decode(HotKeyConfiguration.self, from: data) else {
                return InputBubbleHotKeyPlan.defaultConfig
            }
            return decoded
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: hotKeyKey)
            }
        }
    }

    /// B162：窗口被移动到主屏（Stop hook 拉回成功）时自动弹出气泡（默认开）。
    static var autoShowOnMoveToMain: Bool {
        get {
            UserDefaults.standard.object(forKey: autoShowOnMoveToMainKey) != nil
                ? UserDefaults.standard.bool(forKey: autoShowOnMoveToMainKey)
                : true
        }
        set { UserDefaults.standard.set(newValue, forKey: autoShowOnMoveToMainKey) }
    }

    /// B176：气泡提交（注入含 Return）落地后把窗还原到 toggle 记录原位（默认开）。
    /// 2026-09-16 起与 UPS hook 归位语义一致（不论记录来源一律回原位，userPlacedSkip 已退役）；
    /// UPS 侧独立开关是 claudeHookAutoRestoreOnPromptSubmit。
    static var autoRestoreOnSubmit: Bool {
        get {
            UserDefaults.standard.object(forKey: autoRestoreOnSubmitKey) != nil
                ? UserDefaults.standard.bool(forKey: autoRestoreOnSubmitKey)
                : true
        }
        set { UserDefaults.standard.set(newValue, forKey: autoRestoreOnSubmitKey) }
    }

    /// B183：气泡自动隐藏（默认关=false=绑定跟随模式）。
    /// false（默认）：气泡绑定目标终端窗，失焦不消失，跟随目标窗移动（跨屏/拖动均跟随），
    ///                仅 ✕ / Esc / 快捷键 / 提交 关闭。
    /// true：旧行为——失焦（点击其它位置）即隐藏。
    static var autoHide: Bool {
        get {
            UserDefaults.standard.object(forKey: autoHideKey) != nil
                ? UserDefaults.standard.bool(forKey: autoHideKey)
                : false
        }
        set { UserDefaults.standard.set(newValue, forKey: autoHideKey) }
    }

    /// B213：输入历史上限（条数，超出淘汰最旧）。用户定案（2026-09-19）：可设置、
    /// 默认 1000——B196 的写死 200 对「可翻阅面板数据源」太紧，且不可见不可调。
    /// 合法域 50~10000，未设置/越界回落默认；设置页改值即触发 store 立即裁剪。
    static let historyLimitDefault = 1000
    static let historyLimitRange: (min: Int, max: Int) = (50, 10000)
    /// 设置页选择器候选（含默认）。
    static let historyLimitChoices = [100, 200, 500, 1000, 2000, 5000]

    static var historyLimit: Int {
        get {
            let raw = UserDefaults.standard.integer(forKey: historyLimitKey)
            guard UserDefaults.standard.object(forKey: historyLimitKey) != nil else {
                return historyLimitDefault
            }
            return min(max(raw, historyLimitRange.min), historyLimitRange.max)
        }
        set { UserDefaults.standard.set(newValue, forKey: historyLimitKey) }
    }

    /// B162：用户拖动气泡后的记忆位置（AppKit 全局坐标 origin；nil = 从未拖过，
    /// 走目标窗锚点）。存 origin 而非整 frame：尺寸随设置实时变化，恢复时重夹取。
    static var userPlacedOrigin: CGPoint? {
        get {
            guard let raw = UserDefaults.standard.string(forKey: userPlacedFrameKey) else { return nil }
            return InputBubbleLayout.decodeFrame(raw).map { $0.origin }
        }
        set {
            guard let origin = newValue else {
                UserDefaults.standard.removeObject(forKey: userPlacedFrameKey)
                return
            }
            UserDefaults.standard.set(
                InputBubbleLayout.encodeFrame(CGRect(origin: origin, size: .zero)),
                forKey: userPlacedFrameKey
            )
        }
    }

    // MARK: - 归一（纯函数，Runner 直测）

    /// 步进取整 + 范围钳制；未设置（0）与越界值回落默认。
    static func clampedWidth(_ raw: Double) -> Double {
        clamped(raw, range: widthRange, fallback: defaultWidth)
    }

    static func clampedHeight(_ raw: Double) -> Double {
        clamped(raw, range: heightRange, fallback: defaultHeight)
    }

    private static func clamped(_ raw: Double, range: (min: Double, max: Double, step: Double), fallback: Double) -> Double {
        guard raw > 0 else { return fallback }
        let stepped = range.step > 0 ? (raw / range.step).rounded() * range.step : raw
        return min(max(stepped, range.min), range.max)
    }
}
