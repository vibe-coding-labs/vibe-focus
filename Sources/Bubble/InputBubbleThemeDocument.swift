import Foundation
import CoreGraphics

// MARK: - 主题文档模型与解析器（从 InputBubbleTheme.swift 机械拆出，第四十八轮 T3，零行为变更）
// ThemeAppearanceOverride 归外观策略；BubbleThemeDocument/ThemeColorDocument/ThemeFontDocument
// 是 JSON 形态；InputBubbleThemeResolver.merge 是纯合并（原 private nonEmpty 已委托 TextNormalization）。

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
        TextNormalization.nonEmpty(raw)
    }
}
