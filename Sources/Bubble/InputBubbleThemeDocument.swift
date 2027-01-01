import Foundation
import CoreGraphics

// MARK: - 主题文档模型与解析器（从 InputBubbleTheme.swift 机械拆出，第四十八轮 T3，零行为变更）
// ThemeAppearanceOverride 归外观策略；BubbleThemeDocument/ThemeColorDocument/ThemeFontDocument
// 是 JSON 形态；InputBubbleThemeResolver.merge 是纯合并（原 private nonEmpty 已委托 TextNormalization）。
// T2 全链路 token 化：新增 buttonText / 描边宽度与透明度 / 关闭钮与握把几何 /
// 徽章与面板透明度 / 历史行描边与圆角 / 等宽字体族 / 标题层级规则 / 按角色字体覆盖。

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

/// 按角色字体覆盖的 JSON 形态值：对象 {family,size,weight} 或家族名字符串。
struct ThemeRoleFontDocument: Codable, Equatable, Sendable {
    let family: String?
    let size: Double?
    let weight: Int?

    init(family: String? = nil, size: Double? = nil, weight: Int? = nil) {
        self.family = family
        self.size = size
        self.weight = weight
    }

    init(from decoder: Decoder) throws {
        if let family = try? decoder.singleValueContainer().decode(String.self) {
            self.init(family: family, size: nil, weight: nil)
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            family: try c.decodeIfPresent(String.self, forKey: .family),
            size: try c.decodeIfPresent(Double.self, forKey: .size),
            weight: try c.decodeIfPresent(Int.self, forKey: .weight)
        )
    }
}

/// 用户主题 JSON 的单条（全部字段可缺省 = 从 parent 继承）。
struct BubbleThemeDocument: Codable, Equatable, Sendable {
    var id: String? = nil
    var name: String? = nil
    var summary: String? = nil
    /// 继承基底：内置 id 或另一条用户主题 id；缺省 cream。
    var parent: String? = nil
    /// —— T3 可传播框架扩展 ——
    /// 文档版本（缺省 1；非 1 告警并按当前格式解析）
    var version: Int? = nil
    /// 多 parent 回退链（parent 优先，parents 顺延；全部不可用回落 cream）
    var parents: [String]? = nil
    /// 主题绑定的样式引用（另一套样式 id：内置或 bubble-styles.json 用户样式）
    var styleRef: String? = nil
    /// 内联 style 文档的继承基底（缺省 standard；覆盖 style.parent）
    var styleParent: String? = nil
    /// 内联 style 文档（主题局部覆盖版式样式，组合 profile）
    var style: BubbleStyleDocument? = nil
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

    // —— T2 新增可自定义面 ——
    var buttonText: ThemeColorDocument? = nil
    var outlineStrokeWidth: Double? = nil
    var buttonCornerRadius: Double? = nil
    var squareCornerRadius: Double? = nil
    var closeStrokeWidth: Double? = nil
    var closeAlpha: Double? = nil
    var closeInset: Double? = nil
    var gripStrokeWidth: Double? = nil
    var gripAlpha: Double? = nil
    var gripOffsets: [Double]? = nil
    var badgeFillAlpha: Double? = nil
    var panelBackgroundAlpha: Double? = nil
    var panelBorderWidth: Double? = nil
    var rowBorderWidth: Double? = nil
    var rowInset: Double? = nil
    var rowCornerRadius: Double? = nil
    var historyStrokeWidth: Double? = nil
    var historyAlpha: Double? = nil
    /// 等宽字体族（缺省 Menlo；"" = 回落系统等宽）
    var codeFontFamily: String? = nil
    /// 标题 1~6 级基准字号（JSON 键为 "1"…"6"）
    var headingFontSizes: [String: Double]? = nil
    var headingBoldMinLevel: Int? = nil
    var headingAccentMaxLevel: Int? = nil
    /// 按角色字体覆盖：{ "body": "Menlo", "hint": {"family": "Menlo", "size": 10} }
    var roleFonts: [String: ThemeRoleFontDocument]? = nil

    private enum CodingKeys: String, CodingKey {
        case id, name, summary, parent, background, backgroundAlpha, border, accent,
             accentPeach, text, dim, hint, codeBackground, draftBadge, rowFill,
             rowBorder, cornerRadius, buttonStyle, font,
             buttonText, outlineStrokeWidth, buttonCornerRadius, squareCornerRadius,
             closeStrokeWidth, closeAlpha, closeInset, gripStrokeWidth, gripAlpha,
             gripOffsets, badgeFillAlpha, panelBackgroundAlpha, panelBorderWidth,
             rowBorderWidth, rowInset, rowCornerRadius, historyStrokeWidth, historyAlpha,
             codeFontFamily, headingFontSizes, headingBoldMinLevel, headingAccentMaxLevel,
             roleFonts,
             version, parents, styleRef, styleParent, style
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        summary = try c.decodeIfPresent(String.self, forKey: .summary)
        parent = try c.decodeIfPresent(String.self, forKey: .parent)
        version = try c.decodeIfPresent(Int.self, forKey: .version)
        parents = try c.decodeIfPresent([String].self, forKey: .parents)
        styleRef = try c.decodeIfPresent(String.self, forKey: .styleRef)
        styleParent = try c.decodeIfPresent(String.self, forKey: .styleParent)
        style = try c.decodeIfPresent(BubbleStyleDocument.self, forKey: .style)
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
        buttonText = try c.decodeIfPresent(ThemeColorDocument.self, forKey: .buttonText)
        outlineStrokeWidth = try c.decodeIfPresent(Double.self, forKey: .outlineStrokeWidth)
        buttonCornerRadius = try c.decodeIfPresent(Double.self, forKey: .buttonCornerRadius)
        squareCornerRadius = try c.decodeIfPresent(Double.self, forKey: .squareCornerRadius)
        closeStrokeWidth = try c.decodeIfPresent(Double.self, forKey: .closeStrokeWidth)
        closeAlpha = try c.decodeIfPresent(Double.self, forKey: .closeAlpha)
        closeInset = try c.decodeIfPresent(Double.self, forKey: .closeInset)
        gripStrokeWidth = try c.decodeIfPresent(Double.self, forKey: .gripStrokeWidth)
        gripAlpha = try c.decodeIfPresent(Double.self, forKey: .gripAlpha)
        gripOffsets = try c.decodeIfPresent([Double].self, forKey: .gripOffsets)
        badgeFillAlpha = try c.decodeIfPresent(Double.self, forKey: .badgeFillAlpha)
        panelBackgroundAlpha = try c.decodeIfPresent(Double.self, forKey: .panelBackgroundAlpha)
        panelBorderWidth = try c.decodeIfPresent(Double.self, forKey: .panelBorderWidth)
        rowBorderWidth = try c.decodeIfPresent(Double.self, forKey: .rowBorderWidth)
        rowInset = try c.decodeIfPresent(Double.self, forKey: .rowInset)
        rowCornerRadius = try c.decodeIfPresent(Double.self, forKey: .rowCornerRadius)
        historyStrokeWidth = try c.decodeIfPresent(Double.self, forKey: .historyStrokeWidth)
        historyAlpha = try c.decodeIfPresent(Double.self, forKey: .historyAlpha)
        codeFontFamily = try c.decodeIfPresent(String.self, forKey: .codeFontFamily)
        headingFontSizes = try c.decodeIfPresent([String: Double].self, forKey: .headingFontSizes)
        headingBoldMinLevel = try c.decodeIfPresent(Int.self, forKey: .headingBoldMinLevel)
        headingAccentMaxLevel = try c.decodeIfPresent(Int.self, forKey: .headingAccentMaxLevel)
        roleFonts = try c.decodeIfPresent([String: ThemeRoleFontDocument].self, forKey: .roleFonts)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(id, forKey: .id)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encodeIfPresent(summary, forKey: .summary)
        try c.encodeIfPresent(parent, forKey: .parent)
        try c.encodeIfPresent(version, forKey: .version)
        try c.encodeIfPresent(parents, forKey: .parents)
        try c.encodeIfPresent(styleRef, forKey: .styleRef)
        try c.encodeIfPresent(styleParent, forKey: .styleParent)
        try c.encodeIfPresent(style, forKey: .style)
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
        try c.encodeIfPresent(buttonText, forKey: .buttonText)
        try c.encodeIfPresent(outlineStrokeWidth, forKey: .outlineStrokeWidth)
        try c.encodeIfPresent(buttonCornerRadius, forKey: .buttonCornerRadius)
        try c.encodeIfPresent(squareCornerRadius, forKey: .squareCornerRadius)
        try c.encodeIfPresent(closeStrokeWidth, forKey: .closeStrokeWidth)
        try c.encodeIfPresent(closeAlpha, forKey: .closeAlpha)
        try c.encodeIfPresent(closeInset, forKey: .closeInset)
        try c.encodeIfPresent(gripStrokeWidth, forKey: .gripStrokeWidth)
        try c.encodeIfPresent(gripAlpha, forKey: .gripAlpha)
        try c.encodeIfPresent(gripOffsets, forKey: .gripOffsets)
        try c.encodeIfPresent(badgeFillAlpha, forKey: .badgeFillAlpha)
        try c.encodeIfPresent(panelBackgroundAlpha, forKey: .panelBackgroundAlpha)
        try c.encodeIfPresent(panelBorderWidth, forKey: .panelBorderWidth)
        try c.encodeIfPresent(rowBorderWidth, forKey: .rowBorderWidth)
        try c.encodeIfPresent(rowInset, forKey: .rowInset)
        try c.encodeIfPresent(rowCornerRadius, forKey: .rowCornerRadius)
        try c.encodeIfPresent(historyStrokeWidth, forKey: .historyStrokeWidth)
        try c.encodeIfPresent(historyAlpha, forKey: .historyAlpha)
        try c.encodeIfPresent(codeFontFamily, forKey: .codeFontFamily)
        try c.encodeIfPresent(headingFontSizes, forKey: .headingFontSizes)
        try c.encodeIfPresent(headingBoldMinLevel, forKey: .headingBoldMinLevel)
        try c.encodeIfPresent(headingAccentMaxLevel, forKey: .headingAccentMaxLevel)
        try c.encodeIfPresent(roleFonts, forKey: .roleFonts)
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
    /// 规则：逐字段覆盖；非法字段回落 parent 值并记告警；数值越界夹取；
    /// 未知 buttonStyle 回落 parent；未知字体家族回落继承值（告警）。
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

        func clamped(
            _ raw: Double?, _ base: CGFloat, _ range: ClosedRange<CGFloat>, _ label: String
        ) -> CGFloat {
            guard let raw else { return base }
            let value = min(max(CGFloat(raw), range.lowerBound), range.upperBound)
            if abs(value - CGFloat(raw)) > 1e-9 {
                warnings.append("\(label) \(raw) 越界，夹到 \(value)")
            }
            return value
        }

        func clampedInt(
            _ raw: Int?, _ base: Int, _ range: ClosedRange<Int>, _ label: String
        ) -> Int {
            guard let raw else { return base }
            let value = min(max(raw, range.lowerBound), range.upperBound)
            if value != raw {
                warnings.append("\(label) \(raw) 越界，夹到 \(value)")
            }
            return value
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

        // —— 新字段解析（告警追加在旧字段之后，顺序稳定） ——
        let stroke = InputBubbleThemeSpec.strokeWidthClamp
        let unit = InputBubbleThemeSpec.alphaUnitClamp
        let sub = InputBubbleThemeSpec.cornerSubClamp

        var offsets = parent.gripOffsets
        if let rawOffsets = document.gripOffsets {
            let cap = 8
            let limited = rawOffsets.count > cap ? Array(rawOffsets.prefix(cap)) : rawOffsets
            if rawOffsets.count > cap {
                warnings.append("gripOffsets 最多 \(cap) 条，已截取前 \(cap) 条")
            }
            offsets = limited.enumerated().map { idx, raw in
                clamped(raw, 2, InputBubbleThemeSpec.gripOffsetClamp, "gripOffsets[\(idx)]")
            }
        }

        var codeFamily = parent.codeFontFamily
        if let rawFamily = document.codeFontFamily {
            let trimmed = rawFamily.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                codeFamily = nil
            } else if InputBubbleThemeCatalog.isAvailableFontFamily(trimmed) {
                codeFamily = trimmed
            } else {
                warnings.append("等宽字体家族不可用（\(trimmed)），回落继承值")
                codeFamily = parent.codeFontFamily
            }
        }

        var headingSizes = parent.headingFontSizes
        if let rawSizes = document.headingFontSizes {
            for key in rawSizes.keys.sorted() {
                guard let level = Int(key), (1...6).contains(level), let raw = rawSizes[key] else {
                    warnings.append("headingFontSizes 键 \(key) 非法，忽略")
                    continue
                }
                headingSizes[level] = clamped(
                    raw, 13, InputBubbleThemeSpec.headingSizeClamp, "headingFontSizes[\(level)]")
            }
        }

        let boldMin = clampedInt(document.headingBoldMinLevel, parent.headingBoldMinLevel,
                                 InputBubbleThemeSpec.headingBoldMinClamp, "headingBoldMinLevel")
        let accentMax = clampedInt(document.headingAccentMaxLevel, parent.headingAccentMaxLevel,
                                   InputBubbleThemeSpec.headingAccentMaxClamp, "headingAccentMaxLevel")

        var roleFonts = parent.roleFonts
        if let rawRoles = document.roleFonts {
            for key in rawRoles.keys.sorted() {
                guard ThemeFontRole(rawValue: key) != nil else {
                    warnings.append("roleFonts 角色未知（\(key)），忽略")
                    continue
                }
                guard let doc = rawRoles[key] else { continue }
                var merged = roleFonts[key] ?? ThemeFontSpec()
                if let family = doc.family {
                    let trimmed = family.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.isEmpty {
                        merged.family = nil
                    } else if InputBubbleThemeCatalog.isAvailableFontFamily(trimmed) {
                        merged.family = trimmed
                    } else {
                        warnings.append("角色字体 \(key) 家族不可用（\(trimmed)），回落系统字体")
                        merged.family = nil
                    }
                }
                if let size = doc.size {
                    let value = clamped(size, 13, InputBubbleThemeSpec.fontSizeClamp, "角色字体 \(key) 字号")
                    merged.size = Double(value)
                }
                if let weight = doc.weight {
                    let value = clampedInt(weight, 400, 100...900, "角色字体 \(key) 字重")
                    merged.weight = value
                }
                roleFonts[key] = merged
            }
        }

        // —— T3：组合 profile 样式绑定（styleRef / styleParent / 内联 style）——
        let styleBinding: InputBubbleThemeStyleBinding
        if let inline = document.style {
            let inlineParent = nonEmpty(document.styleParent) ?? nonEmpty(inline.parent)
            styleBinding = .inline(style: inline, parent: inlineParent)
        } else if let ref = nonEmpty(document.styleRef) {
            styleBinding = .ref(ref)
        } else {
            styleBinding = parent.styleBinding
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
            font: font,
            buttonText: color(document.buttonText, parent.buttonText, "buttonText"),
            outlineStrokeWidth: clamped(document.outlineStrokeWidth, parent.outlineStrokeWidth,
                                       stroke, "outlineStrokeWidth"),
            buttonCornerRadius: clamped(document.buttonCornerRadius, parent.buttonCornerRadius,
                                        sub, "buttonCornerRadius"),
            squareCornerRadius: clamped(document.squareCornerRadius, parent.squareCornerRadius,
                                        sub, "squareCornerRadius"),
            closeStrokeWidth: clamped(document.closeStrokeWidth, parent.closeStrokeWidth,
                                      stroke, "closeStrokeWidth"),
            closeAlpha: clamped(document.closeAlpha, parent.closeAlpha, unit, "closeAlpha"),
            closeInset: clamped(document.closeInset, parent.closeInset,
                                InputBubbleThemeSpec.closeInsetClamp, "closeInset"),
            gripStrokeWidth: clamped(document.gripStrokeWidth, parent.gripStrokeWidth,
                                     stroke, "gripStrokeWidth"),
            gripAlpha: clamped(document.gripAlpha, parent.gripAlpha, unit, "gripAlpha"),
            gripOffsets: offsets,
            badgeFillAlpha: clamped(document.badgeFillAlpha, parent.badgeFillAlpha, unit, "badgeFillAlpha"),
            panelBackgroundAlpha: clamped(document.panelBackgroundAlpha, parent.panelBackgroundAlpha,
                                         unit, "panelBackgroundAlpha"),
            panelBorderWidth: clamped(document.panelBorderWidth, parent.panelBorderWidth,
                                      stroke, "panelBorderWidth"),
            rowBorderWidth: clamped(document.rowBorderWidth, parent.rowBorderWidth,
                                    stroke, "rowBorderWidth"),
            rowInset: clamped(document.rowInset, parent.rowInset, sub, "rowInset"),
            rowCornerRadius: clamped(document.rowCornerRadius, parent.rowCornerRadius,
                                     sub, "rowCornerRadius"),
            historyStrokeWidth: clamped(document.historyStrokeWidth, parent.historyStrokeWidth,
                                        stroke, "historyStrokeWidth"),
            historyAlpha: clamped(document.historyAlpha, parent.historyAlpha, unit, "historyAlpha"),
            codeFontFamily: codeFamily,
            headingFontSizes: headingSizes,
            headingBoldMinLevel: boldMin,
            headingAccentMaxLevel: accentMax,
            roleFonts: roleFonts,
            styleBinding: styleBinding
        )
    }

    private static func nonEmpty(_ raw: String?) -> String? {
        TextNormalization.nonEmpty(raw)
    }
}
