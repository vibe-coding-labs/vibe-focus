import Foundation
import CoreGraphics
#if canImport(AppKit)
import AppKit
#endif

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

    #if canImport(AppKit)
    var nsColor: NSColor {
        NSColor(
            srgbRed: CGFloat(red) / 255.0,
            green: CGFloat(green) / 255.0,
            blue: CGFloat(blue) / 255.0,
            alpha: CGFloat(alpha) / 255.0
        )
    }
    #endif
}

/// 一对亮/暗色值——默认外观跟随系统；强制外观时两槽解析同一槽。
struct ThemeColorPair: Equatable, Sendable {
    let light: ThemeHexColor
    let dark: ThemeHexColor

    #if canImport(AppKit)
    func nsColor(forAppearance dark: Bool) -> NSColor {
        (dark ? self.dark : self.light).nsColor
    }
    #endif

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

    /// 系统字体五档可命名字重（纯值模型，不依赖 AppKit）。原始值对齐 AppKit
    /// NSFont.Weight 的语义序（regular < medium < semibold < bold < heavy）；
    /// AppKit 薄映射 `weightedNSFont(size:weight:)` 只做同序映射。
    struct SystemWeight: Equatable, Sendable {
        let rawValue: Int
        static let regular = SystemWeight(rawValue: 3)
        static let medium = SystemWeight(rawValue: 4)
        static let semibold = SystemWeight(rawValue: 5)
        static let bold = SystemWeight(rawValue: 6)
        static let heavy = SystemWeight(rawValue: 7)
    }

    /// AppKit 系统字体只有五档可命名字重；任意 int 就近映射。
    static func systemWeight(for numeric: Int) -> SystemWeight {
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
    #if canImport(AppKit)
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
    #endif

    /// 角色字体解析结果（纯值）：解析后的字号 + 可用的命名家族（nil = 回落系统字体）。
    /// AppKit 薄映射 `font(role:)` 与 Linux 直测共用这一份口径。
    struct ResolvedFont: Equatable, Sendable {
        let family: String?
        let size: CGFloat
        let weight: ThemeFontSpec.SystemWeight
    }

    /// 纯值字体解析（不触碰 NSFont）。
    func resolvedFont(role: ThemeFontRole) -> ResolvedFont {
        let size = CGFloat(font.size ?? Double(role.defaultSize))
        let weight = ThemeFontSpec.systemWeight(for: font.weight ?? 400)
        let family = font.family.flatMap {
            InputBubbleThemeCatalog.isAvailableFontFamily($0) ? $0 : nil
        }
        return ResolvedFont(family: family, size: size, weight: weight)
    }

    #if canImport(AppKit)
    /// 纯值字重 → AppKit NSFont.Weight 薄映射（同序 rawValue：3/4/5/6/7）。
    static func nsWeight(for weight: ThemeFontSpec.SystemWeight) -> NSFont.Weight {
        switch weight.rawValue {
        case 3: return .regular
        case 4: return .medium
        case 5: return .semibold
        case 6: return .bold
        default: return .heavy
        }
    }

    /// 角色字体：家族名必须在系统可用名单内才生效（防手写任意字体名把中文变豆腐块）；
    /// 未知家族静默回落系统字体，字号/字重照用。
    func font(role: ThemeFontRole) -> NSFont {
        let resolved = resolvedFont(role: role)
        if let family = resolved.family,
           let named = NSFont(name: family, size: resolved.size) {
            return named
        }
        return NSFont.systemFont(ofSize: resolved.size,
                                 weight: Self.nsWeight(for: resolved.weight))
    }
    #endif

    static let fontSizeClamp: ClosedRange<CGFloat> = 8...32
    static let cornerRadiusClamp: ClosedRange<CGFloat> = 0...30
    static let backgroundAlphaClamp: ClosedRange<CGFloat> = 0.2...1.0
}
