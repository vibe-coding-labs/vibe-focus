import AppKit
import Foundation

// Sources/Bubble/InputBubbleTheme.swift — 输入气泡主题样式值模型（B384，2026-12-22）
//
// 用户诉求：气泡框引入主题样式——内置多套可选，且支持用户/Agent 自定义样式
// （SKILL 配置开发：AI 写一个 JSON 文件即生效，无需重编 App）。
//
// 设计红线：
// - 单一事实源：气泡卡片/按钮/历史面板的色值与字体一律从 InputBubbleThemeSpec 来，
//   视图层不再散落 rgbHex 字面量（旧硬编码色成为 cream 主题的值）；
// - 主题数据 = 纯值结构（Codable），解析/合并/钳制全是纯函数 → Runner 直测；
// - 自定义主题是文件而非代码：~/.vibefocus/bubble-themes.json（JSON 数组）；
// - 告诉用户 / Agent 格式的唯一事实源：Settings 页「导出模板」与主题目录里每次
//   读取时落盘的 bubble-themes.example.json（Agent 无需任何隐藏知识即可照着写）；
// - 半透明：卡片底色由视图层追加 alpha（0.97 / 0.98），主题值本身可带 alpha 但
//   叠加后夹到 [0.2, 1.0]（防手写 00 透明度把气泡变透明洞）；
// - 默认外观 = 系统亮暗；可强制「始终亮色 / 始终暗色」预览任意一套主题。

// MARK: - 值模型

/// sRGB 颜色值（JSON 形态 "#RRGGBB"；宽容接受 "#RGB" / "#RRGGBBAA" / 不带 # / 大小写）。
struct ThemeHexColor: Equatable, Sendable {
    let red: UInt8
    let green: UInt8
    let blue: UInt8
    let alpha: UInt8

    init(red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8 = 255) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    var hexString: String { String(format: "#%02X%02X%02X", red, green, blue) }

    /// 仅替换透明度（保留 RGB）
    func withAlpha(_ alpha: UInt8) -> ThemeHexColor {
        ThemeHexColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    /// 宽容解析；nil = 非法（调用方回落继承值）。
    static func parse(_ raw: String) -> ThemeHexColor? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 3 {
            // #RGB 缩写：每位重复一次
            s = s.map { String($0) + String($0) }.joined()
        }
        // 只允许纯十六进制字符（UInt64(radix:) 会接受前导 "+" 号，如 "+FFFFF"）。
        guard s.count == 6 || s.count == 8,
              s.allSatisfy({ $0.isHexDigit }),
              let value = UInt64(s, radix: 16) else { return nil }
        let hasAlpha = s.count == 8
        let r = UInt8((value >> (hasAlpha ? 24 : 16)) & 0xFF)
        let g = UInt8((value >> (hasAlpha ? 16 : 8)) & 0xFF)
        let b = UInt8((value >> (hasAlpha ? 8 : 0)) & 0xFF)
        let a = hasAlpha ? UInt8(value & 0xFF) : 255
        return ThemeHexColor(red: r, green: g, blue: b, alpha: a)
    }

    var nsColor: NSColor {
        NSColor(
            srgbRed: CGFloat(red) / 255.0,
            green: CGFloat(green) / 255.0,
            blue: CGFloat(blue) / 255.0,
            alpha: CGFloat(alpha) / 255.0
        )
    }
}

/// 一对亮/暗色值——默认外观跟随系统；强制外观时两槽解析同一槽。
struct ThemeColorPair: Equatable, Sendable {
    let light: ThemeHexColor
    let dark: ThemeHexColor

    func nsColor(forAppearance dark: Bool) -> NSColor {
        (dark ? self.dark : self.light).nsColor
    }

    static func both(_ color: ThemeHexColor) -> ThemeColorPair {
        ThemeColorPair(light: color, dark: color)
    }
}

/// 角色字体。
enum ThemeFontRole: String, CaseIterable, Sendable {
    case body
    case hint
    case button
    case title
    case preview
    case meta

    /// 未显式给字号时的缺省字号（换字体家族不必重写全部字号）。
    var defaultSize: CGFloat {
        switch self {
        case .body: return 13
        case .hint: return 10
        case .button: return 11
        case .title: return 13
        case .preview: return 11.5
        case .meta: return 9.5
        }
    }
}

/// 字体规格：家族名（可选，必须系统可用）+ 字号 + 字重。
struct ThemeFontSpec: Codable, Equatable, Sendable {
    var family: String? = nil
    var size: Double? = nil
    var weight: Int? = nil

    static func system(weight: Int = 400) -> ThemeFontSpec {
        ThemeFontSpec(family: nil, size: nil, weight: weight)
    }

    /// AppKit 系统字体只有五档可命名字重；任意 int 就近映射。
    static func systemWeight(for numeric: Int) -> NSFont.Weight {
        switch numeric {
        case ..<350: return .regular
        case ..<550: return .medium
        case ..<650: return .semibold
        case ..<750: return .bold
        default: return .heavy
        }
    }
}

/// 提交按钮形状（主题的一组：渐变胶囊 / 圆角实心 / 描边 / 方角）。
enum BubbleButtonStyle: String, Codable, CaseIterable, Sendable {
    case gradientPill = "gradientPill"
    case solidRounded = "solidRounded"
    case outline = "outline"
    case square = "square"

    var label: String {
        switch self {
        case .gradientPill: return "渐变胶囊"
        case .solidRounded: return "实心圆角"
        case .outline: return "描边"
        case .square: return "方角"
        }
    }
}

/// 主题完整规格（全部字段已解析落地）。内置主题与「继承+用户覆盖」合并后的
/// 结果都是它；视图层只认它。
struct InputBubbleThemeSpec: Equatable, Sendable {
    let id: String
    let name: String
    let summary: String
    /// 实际生效的基底（用户主题的 parent，或内置 id 自身）
    let baseID: String
    let isBuiltin: Bool

    let background: ThemeColorPair
    let backgroundAlpha: CGFloat
    let border: ThemeColorPair
    let accent: ThemeColorPair
    let accentPeach: ThemeColorPair
    let text: ThemeColorPair
    let dim: ThemeColorPair
    let hint: ThemeColorPair
    let codeBackground: ThemeColorPair
    let draftBadge: ThemeColorPair
    let rowFill: ThemeColorPair
    let rowBorder: ThemeColorPair

    let cornerRadius: CGFloat
    let buttonStyle: BubbleButtonStyle
    let font: ThemeFontSpec

    // 色值便捷取用（dark = 解析后的外观槽）
    func color(_ pair: ThemeColorPair, dark: Bool) -> NSColor { pair.nsColor(forAppearance: dark) }

    func borderColor(dark: Bool) -> NSColor { color(border, dark: dark) }
    func accentColor(dark: Bool) -> NSColor { color(accent, dark: dark) }
    func accentPeachColor(dark: Bool) -> NSColor { color(accentPeach, dark: dark) }
    func textColor(dark: Bool) -> NSColor { color(text, dark: dark) }
    func dimColor(dark: Bool) -> NSColor { color(dim, dark: dark) }
    func hintColor(dark: Bool) -> NSColor { color(hint, dark: dark) }
    func codeBackgroundColor(dark: Bool) -> NSColor { color(codeBackground, dark: dark) }
    func draftBadgeColor(dark: Bool) -> NSColor { color(draftBadge, dark: dark) }
    func rowFillColor(dark: Bool) -> NSColor { color(rowFill, dark: dark) }
    func rowBorderColor(dark: Bool) -> NSColor { color(rowBorder, dark: dark) }

    /// 半透明叠加后的卡片底色（视图层 draw 直接用）。
    func cardBackground(dark: Bool) -> NSColor {
        background.nsColor(forAppearance: dark).withAlphaComponent(backgroundAlpha)
    }

    /// 角色字体：家族名必须在系统可用名单内才生效（防手写任意字体名把中文变豆腐块）；
    /// 未知家族静默回落系统字体，字号/字重照用。
    func font(role: ThemeFontRole) -> NSFont {
        let size = CGFloat(font.size ?? Double(role.defaultSize))
        let weight = ThemeFontSpec.systemWeight(for: font.weight ?? 400)
        if let family = font.family, InputBubbleThemeCatalog.isAvailableFontFamily(family),
           let named = NSFont(name: family, size: size) {
            return named
        }
        return NSFont.systemFont(ofSize: size, weight: weight)
    }

    static let fontSizeClamp: ClosedRange<CGFloat> = 8...32
    static let cornerRadiusClamp: ClosedRange<CGFloat> = 0...30
    static let backgroundAlphaClamp: ClosedRange<CGFloat> = 0.2...1.0
}

// MARK: - 外观覆盖

/// 外观策略：默认跟随系统；强制亮/暗用于预览任意主题的对应槽。
enum ThemeAppearanceOverride: String, CaseIterable, Codable, Sendable {
    case system
    case light
    case dark

    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "始终亮色"
        case .dark: return "始终暗色"
        }
    }

    /// 当前解析外观是否为暗色（nil = 跟随系统时由 appearance.bestMatch 决定）。
    func forcedDark() -> Bool? {
        switch self {
        case .system: return nil
        case .light: return false
        case .dark: return true
        }
    }
}

// MARK: - 文件模型（JSON 形态，宽容解码）

/// 用户主题 JSON 的单条（全部字段可缺省 = 从 parent 继承）。
struct BubbleThemeDocument: Codable, Equatable, Sendable {
    var id: String? = nil
    var name: String? = nil
    var summary: String? = nil
    /// 继承基底：内置 id 或另一条用户主题 id；缺省 cream。
    var parent: String? = nil
    /// 亮/暗两槽；也可写成 "background": "#RRGGBB"（一个值两槽同色）。
    var background: ThemeColorDocument? = nil
    var backgroundAlpha: Double? = nil
    var border: ThemeColorDocument? = nil
    var accent: ThemeColorDocument? = nil
    var accentPeach: ThemeColorDocument? = nil
    var text: ThemeColorDocument? = nil
    var dim: ThemeColorDocument? = nil
    var hint: ThemeColorDocument? = nil
    var codeBackground: ThemeColorDocument? = nil
    var draftBadge: ThemeColorDocument? = nil
    var rowFill: ThemeColorDocument? = nil
    var rowBorder: ThemeColorDocument? = nil
    var cornerRadius: Double? = nil
    var buttonStyle: String? = nil
    /// 字体：{"family": ..., "size": ..., "weight": ...}，或 "font": "Menlo"（只给家族）
    var font: ThemeFontDocument? = nil

    private enum CodingKeys: String, CodingKey {
        case id, name, summary, parent, background, backgroundAlpha, border, accent,
             accentPeach, text, dim, hint, codeBackground, draftBadge, rowFill,
             rowBorder, cornerRadius, buttonStyle, font
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        summary = try c.decodeIfPresent(String.self, forKey: .summary)
        parent = try c.decodeIfPresent(String.self, forKey: .parent)
        background = try c.decodeIfPresent(ThemeColorDocument.self, forKey: .background)
        backgroundAlpha = try c.decodeIfPresent(Double.self, forKey: .backgroundAlpha)
        border = try c.decodeIfPresent(ThemeColorDocument.self, forKey: .border)
        accent = try c.decodeIfPresent(ThemeColorDocument.self, forKey: .accent)
        accentPeach = try c.decodeIfPresent(ThemeColorDocument.self, forKey: .accentPeach)
        text = try c.decodeIfPresent(ThemeColorDocument.self, forKey: .text)
        dim = try c.decodeIfPresent(ThemeColorDocument.self, forKey: .dim)
        hint = try c.decodeIfPresent(ThemeColorDocument.self, forKey: .hint)
        codeBackground = try c.decodeIfPresent(ThemeColorDocument.self, forKey: .codeBackground)
        draftBadge = try c.decodeIfPresent(ThemeColorDocument.self, forKey: .draftBadge)
        rowFill = try c.decodeIfPresent(ThemeColorDocument.self, forKey: .rowFill)
        rowBorder = try c.decodeIfPresent(ThemeColorDocument.self, forKey: .rowBorder)
        cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius)
        buttonStyle = try c.decodeIfPresent(String.self, forKey: .buttonStyle)
        // 字体宽容：对象或家族名字符串都可
        if let spec = try? c.decodeIfPresent(ThemeFontDocument.self, forKey: .font) {
            font = spec
        } else if let family = try? c.decodeIfPresent(String.self, forKey: .font) {
            font = ThemeFontDocument(family: family, size: nil, weight: nil)
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(id, forKey: .id)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encodeIfPresent(summary, forKey: .summary)
        try c.encodeIfPresent(parent, forKey: .parent)
        try c.encodeIfPresent(background, forKey: .background)
        try c.encodeIfPresent(backgroundAlpha, forKey: .backgroundAlpha)
        try c.encodeIfPresent(border, forKey: .border)
        try c.encodeIfPresent(accent, forKey: .accent)
        try c.encodeIfPresent(accentPeach, forKey: .accentPeach)
        try c.encodeIfPresent(text, forKey: .text)
        try c.encodeIfPresent(dim, forKey: .dim)
        try c.encodeIfPresent(hint, forKey: .hint)
        try c.encodeIfPresent(codeBackground, forKey: .codeBackground)
        try c.encodeIfPresent(draftBadge, forKey: .draftBadge)
        try c.encodeIfPresent(rowFill, forKey: .rowFill)
        try c.encodeIfPresent(rowBorder, forKey: .rowBorder)
        try c.encodeIfPresent(cornerRadius, forKey: .cornerRadius)
        try c.encodeIfPresent(buttonStyle, forKey: .buttonStyle)
        try c.encodeIfPresent(font, forKey: .font)
    }
}

/// 颜色 JSON 形态：字符串 "#RRGGBB" 或 {"light": “…”, "dark": “…”}。
struct ThemeColorDocument: Codable, Equatable, Sendable {
    let light: String?
    let dark: String?

    private enum CodingKeys: String, CodingKey { case light, dark }

    init(light: String?, dark: String?) {
        self.light = light
        self.dark = dark
    }

    init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer().decode(String.self) {
            light = single
            dark = single
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        light = try c.decodeIfPresent(String.self, forKey: .light)
        dark = try c.decodeIfPresent(String.self, forKey: .dark)
    }

    func encode(to encoder: Encoder) throws {
        if let light, let dark, light == dark {
            var single = encoder.singleValueContainer()
            try single.encode(light)
            return
        }
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(light, forKey: .light)
        try c.encodeIfPresent(dark, forKey: .dark)
    }
}

struct ThemeFontDocument: Codable, Equatable, Sendable {
    let family: String?
    let size: Double?
    let weight: Int?
}

// MARK: - 主题解析（纯函数）

enum InputBubbleThemeResolver {

    /// 把一份 JSON 文档合并到 parent 规格上。返回 (结果, 告警)。
    /// 规则：逐字段覆盖；非法字段回落 parent 值并记告警；alpha/radius 越界夹取；
    /// 未知 buttonStyle 回落 parent；未知字体家族静默回落系统字体（告警）。
    static func merge(
        document: BubbleThemeDocument,
        parent: InputBubbleThemeSpec,
        id: String,
        warnings: inout [String]
    ) -> InputBubbleThemeSpec {
        let name = nonEmpty(document.name) ?? id
        let summary = document.summary ?? parent.summary

        func color(_ doc: ThemeColorDocument?, _ parentPair: ThemeColorPair, _ label: String) -> ThemeColorPair {
            guard let doc else { return parentPair }
            let light = doc.light.flatMap { ThemeHexColor.parse($0) } ?? parentPair.light
            let dark = doc.dark.flatMap { ThemeHexColor.parse($0) } ?? parentPair.dark
            if doc.light != nil && ThemeHexColor.parse(doc.light!) == nil {
                warnings.append("\(label).light 色值非法（\(doc.light!)），回落继承值")
            }
            if doc.dark != nil && ThemeHexColor.parse(doc.dark!) == nil {
                warnings.append("\(label).dark 色值非法（\(doc.dark!)），回落继承值")
            }
            return ThemeColorPair(light: light, dark: dark)
        }

        var alpha = parent.backgroundAlpha
        if let raw = document.backgroundAlpha {
            let clamped = CGFloat(min(max(raw, Double(InputBubbleThemeSpec.backgroundAlphaClamp.lowerBound)),
                                    Double(InputBubbleThemeSpec.backgroundAlphaClamp.upperBound)))
            if clamped != CGFloat(raw) {
                warnings.append("backgroundAlpha \(raw) 越界，夹到 \(clamped)")
            }
            alpha = clamped
        }

        var radius = parent.cornerRadius
        if let raw = document.cornerRadius {
            let clamped = CGFloat(min(max(raw, Double(InputBubbleThemeSpec.cornerRadiusClamp.lowerBound)),
                                    Double(InputBubbleThemeSpec.cornerRadiusClamp.upperBound)))
            if clamped != CGFloat(raw) {
                warnings.append("cornerRadius \(raw) 越界，夹到 \(clamped)")
            }
            radius = clamped
        }

        var button = parent.buttonStyle
        if let raw = document.buttonStyle {
            if let parsed = BubbleButtonStyle(rawValue: raw) {
                button = parsed
            } else {
                warnings.append("buttonStyle 未知（\(raw)），回落继承值")
            }
        }

        var font = parent.font
        if let doc = document.font {
            var merged = font
            if let family = doc.family {
                if InputBubbleThemeCatalog.isAvailableFontFamily(family) {
                    merged.family = family
                } else {
                    warnings.append("字体家族不可用（\(family)），回落系统字体")
                    merged.family = parent.font.family
                }
            }
            if let size = doc.size {
                let clamped = min(max(CGFloat(size), InputBubbleThemeSpec.fontSizeClamp.lowerBound),
                                  InputBubbleThemeSpec.fontSizeClamp.upperBound)
                if clamped != CGFloat(size) {
                    warnings.append("字号 \(size) 越界，夹到 \(clamped)")
                }
                merged.size = Double(clamped)
            }
            if let weight = doc.weight {
                let clamped = min(max(weight, 100), 900)
                if clamped != weight { warnings.append("字重 \(weight) 越界，夹到 \(clamped)") }
                merged.weight = clamped
            }
            font = merged
        }

        return InputBubbleThemeSpec(
            id: id,
            name: name,
            summary: summary,
            baseID: parent.id,
            isBuiltin: false,
            background: color(document.background, parent.background, "background"),
            backgroundAlpha: alpha,
            border: color(document.border, parent.border, "border"),
            accent: color(document.accent, parent.accent, "accent"),
            accentPeach: color(document.accentPeach, parent.accentPeach, "accentPeach"),
            text: color(document.text, parent.text, "text"),
            dim: color(document.dim, parent.dim, "dim"),
            hint: color(document.hint, parent.hint, "hint"),
            codeBackground: color(document.codeBackground, parent.codeBackground, "codeBackground"),
            draftBadge: color(document.draftBadge, parent.draftBadge, "draftBadge"),
            rowFill: color(document.rowFill, parent.rowFill, "rowFill"),
            rowBorder: color(document.rowBorder, parent.rowBorder, "rowBorder"),
            cornerRadius: radius,
            buttonStyle: button,
            font: font
        )
    }

    private static func nonEmpty(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
