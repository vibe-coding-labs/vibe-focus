import Foundation
import CoreGraphics

// Sources/Bubble/InputBubbleThemeContrast.swift — 气泡主题对比度审计（WCAG 2.x，T2，2027-01-02）
//
// 职责：
// - WCAG 2.x 相对亮度 + 对比度纯公式（sRGB 0.03928 分段、0.2126/0.7152/0.0722 加
//   权、ratio = (hi + 0.05) / (lo + 0.05)）；
// - alpha 合成 over(fg, bg, alpha)（8bit 取整口径，同 NSColor alpha 合成的观感）；
// - 对一套主题（亮/暗双槽）计算关键文字 pair 对比度并分级
//   （AAA >= 7 / AA >= 4.5 / AA大字 >= 3 / 偏低 < 3）；
// - 结构化 payload（export / report / list 共用）+ 低对比软 warnings 生成
//   （文案前缀「对比度偏低：」，不含 SpecAuthoring.errorSubstrings 子串 → classify
//   归 warnings，不阻止 exitCode 仍 0）。
//
// 纯逻辑：不碰 AppKit，不依赖 @MainActor 状态 → 可进 Linux 纯逻辑通道直测。

enum InputBubbleThemeContrast {

    // MARK: - 阈值与分级

    /// 对比度分级（与 WCAG 2.x 的 AAA / AA / AA 大字号阈值对应）。
    enum Grade: String {
        case aaa = "AAA"
        case aa = "AA"
        case aaLarge = "AA大字"
        case low = "偏低"

        /// 中文展示名（structured payload 的 gradeLabel 用）
        var label: String {
            switch self {
            case .aaa: return "AAA"
            case .aa: return "AA"
            case .aaLarge: return "AA大字"
            case .low: return "偏低"
            }
        }
    }

    /// 五件套面（对 background）：text / dim / hint / accent / draftBadge。
    static let corePairNames: [String] = ["text", "dim", "hint", "accent", "draftBadge"]
    /// 任务任务要求的五件套面（低对比告警触发集），可由文档显式引用。
    static let lowWarningThreshold: Double = 3.0
    static let aaLargeThreshold: Double = 3.0
    static let aaThreshold: Double = 4.5
    static let aaaThreshold: Double = 7.0

    // MARK: - WCAG 公式

    /// sRGB 单通道归一化线性化（[0, 255] → [0, 1]）。
    static func linearize(_ channel: UInt8) -> Double {
        let s = Double(channel) / 255.0
        return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
    }

    /// WCAG 2.x 相对亮度（黑 0 / 白 1，精确到 1e-12 以内）。
    static func relativeLuminance(_ color: ThemeHexColor) -> Double {
        0.2126 * linearize(color.red)
            + 0.7152 * linearize(color.green)
            + 0.0722 * linearize(color.blue)
    }

    /// 两色对比度（1.0–21.0；对参数顺序无关）。
    static func contrastRatio(_ a: ThemeHexColor, _ b: ThemeHexColor) -> Double {
        let l1 = relativeLuminance(a)
        let l2 = relativeLuminance(b)
        let hi = max(l1, l2)
        let lo = min(l1, l2)
        return (hi + 0.05) / (lo + 0.05)
    }

    /// 对比度 → 分级。
    static func grade(for ratio: Double) -> Grade {
        if ratio >= aaaThreshold { return .aaa }
        if ratio >= aaThreshold { return .aa }
        if ratio >= aaLargeThreshold { return .aaLarge }
        return .low
    }

    /// alpha 合成：把前景色按 alpha（0–1，取输入 color 的 alpha 与参数较小值？
    /// 不：显式参数优先，color.alpha 作为缺省）叠加到不透明背景上，返回 8bit 合成色。
    /// `over(fg, bg, alpha)` 与 NSColor alpha 混合一致（四舍五入到最近 8bit）。
    static func over(_ fg: ThemeHexColor, on bg: ThemeHexColor, alpha: Double) -> ThemeHexColor {
        let a = max(0.0, min(1.0, alpha))
        func mix(_ f: UInt8, _ b: UInt8) -> UInt8 {
            let v = (Double(f) * a + Double(b) * (1.0 - a)).rounded()
            return UInt8(max(0.0, min(255.0, v)))
        }
        return ThemeHexColor(
            red: mix(fg.red, bg.red),
            green: mix(fg.green, bg.green),
            blue: mix(fg.blue, bg.blue)
        )
    }

    // MARK: - 单槽位审计

    /// 单槽（亮 or 暗）计算：corePairs 五件套对 background + buttonLabel 对按钮表面。
    /// 返回 { pairs: { name: { ratio, grade, gradeLabel, fg, bg } }, buttonLabel: {...} }。
    private static func slotPayload(spec: InputBubbleThemeSpec, dark: Bool) -> [String: Any] {
        let bg = dark ? spec.background.dark : spec.background.light
        let values: [(String, ThemeHexColor)] = [
            ("text", dark ? spec.text.dark : spec.text.light),
            ("dim", dark ? spec.dim.dark : spec.dim.light),
            ("hint", dark ? spec.hint.dark : spec.hint.light),
            ("accent", dark ? spec.accent.dark : spec.accent.light),
            ("draftBadge", dark ? spec.draftBadge.dark : spec.draftBadge.light)
        ]
        var pairs: [String: Any] = [:]
        for (name, fg) in values {
            pairs[name] = pairEntry(fg: fg, bg: bg, ratio: contrastRatio(fg, bg))
        }
        // 按钮 label 对表面：gradientPill = 渐变两端（accent / accentPeach）取最小；
        // solidRounded/square = buttonText 对 accent；outline = label 色为 accent，对 background。
        let buttonText = dark ? spec.buttonText.dark : spec.buttonText.light
        let accent = dark ? spec.accent.dark : spec.accent.light
        let accentPeach = dark ? spec.accentPeach.dark : spec.accentPeach.light
        let buttonEntry: [String: Any]
        switch spec.buttonStyle {
        case .gradientPill:
            let rAccent = contrastRatio(buttonText, accent)
            let rPeach = contrastRatio(buttonText, accentPeach)
            let ratio = min(rAccent, rPeach)
            buttonEntry = [
                "ratio": round2(ratio),
                "grade": grade(for: ratio).rawValue,
                "gradeLabel": grade(for: ratio).label,
                "fg": buttonText.hexString,
                "bg": accent.hexString,
                "bgAlt": accentPeach.hexString,
                "rule": "buttonText/accent+accentPeach(取最小)"
            ]
        case .solidRounded, .square:
            let ratio = contrastRatio(buttonText, accent)
            buttonEntry = [
                "ratio": round2(ratio),
                "grade": grade(for: ratio).rawValue,
                "gradeLabel": grade(for: ratio).label,
                "fg": buttonText.hexString,
                "bg": accent.hexString,
                "rule": "buttonText/accent"
            ]
        case .outline:
            let ratio = contrastRatio(accent, bg)
            buttonEntry = [
                "ratio": round2(ratio),
                "grade": grade(for: ratio).rawValue,
                "gradeLabel": grade(for: ratio).label,
                "fg": accent.hexString,
                "bg": bg.hexString,
                "rule": "accent/background"
            ]
        }
        return ["pairs": pairs, "buttonLabel": buttonEntry]
    }

    private static func pairEntry(fg: ThemeHexColor, bg: ThemeHexColor, ratio: Double) -> [String: Any] {
        let g = grade(for: ratio)
        return [
            "ratio": round2(ratio),
            "grade": g.rawValue,
            "gradeLabel": g.label,
            "fg": fg.hexString,
            "bg": bg.hexString
        ]
    }

    private static func round2(_ v: Double) -> Double {
        (v * 100.0).rounded() / 100.0
    }

    // MARK: - 主题审计（spec 入口）

    /// 对一套主题计算亮/暗双槽对比度报告。
    /// 返回：
    /// ```
    /// {
    ///   "id": "cream", "name": "奶油暖底", "parent": "cream",
    ///   "light": { "pairs": { "text": {"ratio":10.48,"grade":"AAA",...}, ... }, "buttonLabel": {...} },
    ///   "dark":  { ... },
    ///   "minRatio": 1.79,          // 所有 pair + buttonLabel 的最小值
    ///   "minTextRatio": 10.48,     // text 亮/暗最小值（验收关键指标）
    ///   "minCoreRatio": 2.04,      // 五件套面亮/暗最小
    ///   "lowPairs": [ {"slot":"light","name":"dim","ratio":2.04,...}, ... ],
    ///   "grade": "偏低",           // 整体：最低核心 pair 的分级
    ///   "summary": { "aaa": 4, "aa": 3, "aaLarge": 2, "low": 3 }
    /// }
    /// ```
    static func audit(_ spec: InputBubbleThemeSpec) -> [String: Any] {
        let light = slotPayload(spec: spec, dark: false)
        let dark = slotPayload(spec: spec, dark: true)

        var lowPairs: [[String: Any]] = []
        var minRatio = Double.greatestFiniteMagnitude
        var minTextRatio = Double.greatestFiniteMagnitude
        var minCoreRatio = Double.greatestFiniteMagnitude
        var gradeCounts: [String: Int] = ["AAA": 0, "AA": 0, "AA大字": 0, "偏低": 0]

        for (slotName, slot) in [("light", light), ("dark", dark)] {
            guard let pairs = slot["pairs"] as? [String: Any] else { continue }
            for name in corePairNames {
                guard let entry = pairs[name] as? [String: Any],
                      let ratio = entry["ratio"] as? Double,
                      let g = entry["grade"] as? String else { continue }
                minRatio = min(minRatio, ratio)
                minCoreRatio = min(minCoreRatio, ratio)
                if name == "text" { minTextRatio = min(minTextRatio, ratio) }
                gradeCounts[g, default: 0] += 1
                if ratio < lowWarningThreshold {
                    var item: [String: Any] = entry
                    item["slot"] = slotName
                    item["name"] = name
                    lowPairs.append(item)
                }
            }
            if let btn = slot["buttonLabel"] as? [String: Any],
               let ratio = btn["ratio"] as? Double,
               let g = btn["grade"] as? String {
                minRatio = min(minRatio, ratio)
                gradeCounts[g, default: 0] += 1
                if ratio < lowWarningThreshold {
                    var item: [String: Any] = btn
                    item["slot"] = slotName
                    item["name"] = "buttonLabel"
                    lowPairs.append(item)
                }
            }
        }
        if minRatio == Double.greatestFiniteMagnitude { minRatio = 0 }
        if minTextRatio == Double.greatestFiniteMagnitude { minTextRatio = 0 }
        if minCoreRatio == Double.greatestFiniteMagnitude { minCoreRatio = 0 }
        let overall = grade(for: minCoreRatio)
        return [
            "id": spec.id,
            "name": spec.name,
            "parent": spec.baseID,
            "light": light,
            "dark": dark,
            "minRatio": round2(minRatio),
            "minTextRatio": round2(minTextRatio),
            "minCoreRatio": round2(minCoreRatio),
            "lowPairs": lowPairs,
            "lowCount": lowPairs.count,
            "grade": overall.rawValue,
            "gradeLabel": overall.label,
            "summary": gradeCounts
        ]
    }

    /// 从 themeEntry 字典（InputBubbleSpecReport.themeEntry 产出，47 字段）解析并审计。
    /// 颜色字段形状 {"light":"#RRGGBB","dark":"#RRGGBB"}（或单色字符串）。解析失败
    /// 返回 nil（调用方按「无 contrast 段」处理，不破坏既有 payload）。
    static func audit(themeEntry: [String: Any]) -> [String: Any]? {
        let id = (themeEntry["id"] as? String) ?? ""
        let name = (themeEntry["name"] as? String) ?? id
        let parent = (themeEntry["parent"] as? String) ?? id
        let buttonStyleRaw = (themeEntry["buttonStyle"] as? String) ?? "solidRounded"
        let buttonStyle = BubbleButtonStyle(rawValue: buttonStyleRaw) ?? .solidRounded
        let bg = parsePair(themeEntry["background"])
        let border = parsePair(themeEntry["border"])
        let accent = parsePair(themeEntry["accent"])
        let accentPeach = parsePair(themeEntry["accentPeach"])
        let text = parsePair(themeEntry["text"])
        let dim = parsePair(themeEntry["dim"])
        let hint = parsePair(themeEntry["hint"])
        let draftBadge = parsePair(themeEntry["draftBadge"])
        let buttonText = parsePair(themeEntry["buttonText"]) ?? ThemeColorPair.both(
            ThemeHexColor(red: 255, green: 255, blue: 255))
        guard let bg, let accent, let accentPeach, let text, let dim, let hint, let draftBadge else {
            return nil
        }
        return audit(
            id: id, name: name, parent: parent,
            background: bg, accent: accent, accentPeach: accentPeach,
            text: text, dim: dim, hint: hint, draftBadge: draftBadge,
            buttonText: buttonText, buttonStyle: buttonStyle)
    }

    private static func parsePair(_ value: Any?) -> ThemeColorPair? {
        if let s = value as? String, let c = ThemeHexColor.parse(s) {
            return ThemeColorPair.both(c)
        }
        if let d = value as? [String: Any] {
            let ls = d["light"] as? String
            let ds = d["dark"] as? String
            if let ls, let ds, let l = ThemeHexColor.parse(ls), let dk = ThemeHexColor.parse(ds) {
                return ThemeColorPair(light: l, dark: dk)
            }
            if let ls, let l = ThemeHexColor.parse(ls) { return ThemeColorPair.both(l) }
            if let ds, let dk = ThemeHexColor.parse(ds) { return ThemeColorPair.both(dk) }
        }
        return nil
    }

    // MARK: - 低对比软 warnings（validate / export 共用）

    /// 对审计结果生成软 warnings：五件套面 + 按钮 label 任一亮/暗槽 ratio < 3.0 时给出
    /// 「对比度偏低：<id> <slot> <name> 对比度 X.XX 偏低（<3.0，分级偏低）」。
    /// 文案刻意不含 SpecAuthoring.errorSubstrings 子串 → classify 归 warnings。
    static func lowContrastWarnings(for auditPayload: [String: Any]) -> [String] {
        let id = (auditPayload["id"] as? String) ?? "?"
        guard let lowPairs = auditPayload["lowPairs"] as? [[String: Any]] else { return [] }
        var out: [String] = []
        for item in lowPairs {
            let slot = (item["slot"] as? String) ?? "?"
            let name = (item["name"] as? String) ?? "?"
            let ratio = (item["ratio"] as? Double) ?? 0
            let slotLabel = slot == "light" ? "亮" : "暗"
            let ratioText = String(format: "%.2f", ratio)
            out.append("对比度偏低：\(id) \(slotLabel)槽 \(name) 对比度 \(ratioText) 低于 3.0（分级偏低）")
        }
        return out
    }

    /// 从 compare 双槽分析（不依赖完整 spec，也给 `contrast` 段独立复算用）。
    static func audit(
        id: String, name: String, parent: String,
        background: ThemeColorPair, accent: ThemeColorPair, accentPeach: ThemeColorPair,
        text: ThemeColorPair, dim: ThemeColorPair, hint: ThemeColorPair,
        draftBadge: ThemeColorPair, buttonText: ThemeColorPair, buttonStyle: BubbleButtonStyle
    ) -> [String: Any] {
        let spec = InputBubbleThemeSpec(
            id: id, name: name, summary: "", baseID: parent, isBuiltin: false,
            background: background, backgroundAlpha: 1.0,
            border: background, accent: accent, accentPeach: accentPeach,
            text: text, dim: dim, hint: hint, codeBackground: background,
            draftBadge: draftBadge, rowFill: background, rowBorder: background,
            cornerRadius: 0, buttonStyle: buttonStyle, font: .system(), buttonText: buttonText)
        return audit(spec)
    }

    /// 审计多套主题（validate 多条 / list 行级元数据用）：按 id 排序的数组。
    static func auditAll(_ specs: [InputBubbleThemeSpec]) -> [[String: Any]] {
        specs.sorted { $0.id < $1.id }.map { audit($0) }
    }

    /// 质量摘要（list 行级）：给一行主题加 quality 元数据（不改变行 id/name/builtin 等既有键）。
    static func qualityRow(for spec: InputBubbleThemeSpec) -> [String: Any] {
        let a = audit(spec)
        return [
            "id": spec.id,
            "minTextRatio": a["minTextRatio"] ?? 0,
            "minCoreRatio": a["minCoreRatio"] ?? 0,
            "minRatio": a["minRatio"] ?? 0,
            "grade": a["grade"] ?? Grade.low.rawValue,
            "gradeLabel": a["gradeLabel"] ?? Grade.low.label,
            "lowCount": a["lowCount"] ?? 0
        ]
    }
}
