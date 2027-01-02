import Foundation
import CoreGraphics

// Sources/Bubble/InputBubbleSpecReport.swift — 气泡主题/版式样式「完整 token 清单 + 当前解析结果」
// 纯值报告（T4，2027-01-02）。
//
// 职责：
// - fieldSchema(kind:)：字段 → 类型/枚举/范围（与 Resources/schema/*.schema.json 的
//   properties 同集合，47/100；CLI list/export 的 spec 与 settings/MCP 通道共用）；
// - themeEntry(_:) / styleEntry(_:)：把已解析的 InputBubbleThemeSpec / InputBubbleStyleSpec
//   全量摊平成可 JSON 序列化的字典（键集严格 == InputBubbleSpecFieldCatalog 的 47/100 字段）；
// - styleBindingDescription(_:)：主题携带的样式绑定描述（none / ref / inline）；
// - exportPayload(kind:home:id:...)：CLI export 与调用方的统一输出（ok/kind/fields/spec/
//   resolved/effective/warnings/errors/exitCode）。
//
// 线程模型：fieldSchema/themeEntry/styleEntry/styleBindingDescription 为纯函数（无 @MainActor
// 状态）；exportPayload 读取 @MainActor 目录缓存，故标 @MainActor。Linux 纯逻辑通道直接编译。

enum InputBubbleSpecReport {

    // MARK: - 字段 Schema（props 与 schema.properties 同集合）

    private static let themePropsJSON = #"{"accent":{"oneOf":[{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},{"additionalProperties":false,"properties":{"dark":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},"light":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"}},"type":"object"}]},"accentPeach":{"oneOf":[{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},{"additionalProperties":false,"properties":{"dark":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},"light":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"}},"type":"object"}]},"background":{"oneOf":[{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},{"additionalProperties":false,"properties":{"dark":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},"light":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"}},"type":"object"}]},"backgroundAlpha":{"maximum":1.0,"minimum":0.2,"type":"number"},"badgeFillAlpha":{"maximum":1,"minimum":0,"type":"number"},"border":{"oneOf":[{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},{"additionalProperties":false,"properties":{"dark":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},"light":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"}},"type":"object"}]},"buttonCornerRadius":{"maximum":16,"minimum":0,"type":"number"},"buttonStyle":{"enum":["gradientPill","solidRounded","outline","square"],"type":"string"},"buttonText":{"oneOf":[{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},{"additionalProperties":false,"properties":{"dark":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},"light":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"}},"type":"object"}]},"closeAlpha":{"maximum":1,"minimum":0,"type":"number"},"closeInset":{"maximum":12,"minimum":0,"type":"number"},"closeStrokeWidth":{"maximum":6,"minimum":0,"type":"number"},"codeBackground":{"oneOf":[{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},{"additionalProperties":false,"properties":{"dark":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},"light":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"}},"type":"object"}]},"codeFontFamily":{"type":"string"},"cornerRadius":{"maximum":30,"minimum":0,"type":"number"},"dim":{"oneOf":[{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},{"additionalProperties":false,"properties":{"dark":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},"light":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"}},"type":"object"}]},"draftBadge":{"oneOf":[{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},{"additionalProperties":false,"properties":{"dark":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},"light":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"}},"type":"object"}]},"font":{"oneOf":[{"type":"string"},{"properties":{"family":{"type":"string"},"size":{"maximum":32,"minimum":8,"type":"number"},"weight":{"maximum":900,"minimum":100,"type":"integer"}},"type":"object"}]},"gripAlpha":{"maximum":1,"minimum":0,"type":"number"},"gripOffsets":{"items":{"maximum":40,"minimum":0,"type":"number"},"maxItems":8,"type":"array"},"gripStrokeWidth":{"maximum":6,"minimum":0,"type":"number"},"headingAccentMaxLevel":{"maximum":6,"minimum":0,"type":"integer"},"headingBoldMinLevel":{"maximum":7,"minimum":1,"type":"integer"},"headingFontSizes":{"additionalProperties":{"maximum":40,"minimum":10,"type":"number"},"propertyNames":{"enum":["1","2","3","4","5","6"]},"type":"object"},"hint":{"oneOf":[{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},{"additionalProperties":false,"properties":{"dark":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},"light":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"}},"type":"object"}]},"historyAlpha":{"maximum":1,"minimum":0,"type":"number"},"historyStrokeWidth":{"maximum":6,"minimum":0,"type":"number"},"id":{"description":"唯一 id（必填，供 styleRef / 偏好选择引用）","type":"string"},"name":{"type":"string"},"outlineStrokeWidth":{"maximum":6,"minimum":0,"type":"number"},"panelBackgroundAlpha":{"maximum":1,"minimum":0,"type":"number"},"panelBorderWidth":{"maximum":6,"minimum":0,"type":"number"},"parent":{"type":"string"},"parents":{"description":"多 parent 回退链（parent 优先，parents 顺延）","items":{"type":"string"},"type":"array"},"roleFonts":{"additionalProperties":{"oneOf":[{"type":"string"},{"properties":{"family":{"type":"string"},"size":{"maximum":32,"minimum":8,"type":"number"},"weight":{"maximum":900,"minimum":100,"type":"integer"}},"type":"object"}]},"type":"object"},"rowBorder":{"oneOf":[{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},{"additionalProperties":false,"properties":{"dark":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},"light":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"}},"type":"object"}]},"rowBorderWidth":{"maximum":6,"minimum":0,"type":"number"},"rowCornerRadius":{"maximum":16,"minimum":0,"type":"number"},"rowFill":{"oneOf":[{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},{"additionalProperties":false,"properties":{"dark":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},"light":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"}},"type":"object"}]},"rowInset":{"maximum":16,"minimum":0,"type":"number"},"squareCornerRadius":{"maximum":16,"minimum":0,"type":"number"},"style":{"description":"内联版式样式文档（组合 profile），字段见 bubble-style.schema.json","type":"object"},"styleParent":{"description":"内联 style 文档的继承基底（缺省 standard）","type":"string"},"styleRef":{"description":"主题绑定的样式 id（内置或 bubble-styles.json 用户样式）","type":"string"},"summary":{"type":"string"},"text":{"oneOf":[{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},{"additionalProperties":false,"properties":{"dark":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"},"light":{"pattern":"^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$","type":"string"}},"type":"object"}]},"version":{"description":"文档版本，当前支持 1；缺省按 1 解析","type":"integer"}}"#

    private static let stylePropsJSON = #"{"badgeHeight":{"maximum":40.0,"minimum":8.0,"type":"number"},"badgeX":{"maximum":60.0,"minimum":0.0,"type":"number"},"badgeYOffset":{"maximum":40.0,"minimum":0.0,"type":"number"},"barHeight":{"maximum":44.0,"minimum":18.0,"type":"number"},"barInsetX":{"maximum":30.0,"minimum":0.0,"type":"number"},"borderWidth":{"maximum":4.0,"minimum":0.0,"type":"number"},"buttonGripGap":{"maximum":40.0,"minimum":0.0,"type":"number"},"buttonHeight":{"maximum":36.0,"minimum":8.0,"type":"number"},"buttonWidth":{"maximum":120.0,"minimum":24.0,"type":"number"},"buttonY":{"maximum":40.0,"minimum":0.0,"type":"number"},"clearButtonWidth":{"maximum":100.0,"minimum":8.0,"type":"number"},"clearTrailing":{"maximum":160.0,"minimum":0.0,"type":"number"},"closeButtonWidth":{"maximum":100.0,"minimum":8.0,"type":"number"},"closeMargin":{"maximum":40.0,"minimum":0.0,"type":"number"},"closeSide":{"maximum":40.0,"minimum":8.0,"type":"number"},"closeTrailing":{"maximum":160.0,"minimum":0.0,"type":"number"},"contentInsetX":{"maximum":40.0,"minimum":0.0,"type":"number"},"contentTopGap":{"maximum":40.0,"minimum":0.0,"type":"number"},"controlGap":{"maximum":20.0,"minimum":0.0,"type":"number"},"countHeight":{"maximum":40.0,"minimum":8.0,"type":"number"},"countWidth":{"maximum":160.0,"minimum":20.0,"type":"number"},"countX":{"maximum":60.0,"minimum":0.0,"type":"number"},"countYInset":{"maximum":40.0,"minimum":0.0,"type":"number"},"deleteTrailing":{"maximum":160.0,"minimum":0.0,"type":"number"},"draftBadgeWidth":{"maximum":80.0,"minimum":16.0,"type":"number"},"expandedBottomPad":{"maximum":80.0,"minimum":0.0,"type":"number"},"expandedX":{"maximum":60.0,"minimum":0.0,"type":"number"},"expandedY":{"maximum":40.0,"minimum":0.0,"type":"number"},"gripSide":{"maximum":40.0,"minimum":6.0,"type":"number"},"gripTrailing":{"maximum":40.0,"minimum":0.0,"type":"number"},"gripYOffset":{"maximum":40.0,"minimum":0.0,"type":"number"},"hasShadow":{"type":"boolean"},"headerButtonHeight":{"maximum":40.0,"minimum":8.0,"type":"number"},"headerHeight":{"maximum":120.0,"minimum":0.0,"type":"number"},"headerTitleHeight":{"maximum":40.0,"minimum":8.0,"type":"number"},"headerTitleWidth":{"maximum":240.0,"minimum":30.0,"type":"number"},"headerTitleX":{"maximum":60.0,"minimum":0.0,"type":"number"},"headerTitleYInset":{"maximum":40.0,"minimum":0.0,"type":"number"},"hintHeight":{"maximum":40.0,"minimum":8.0,"type":"number"},"hintRightGap":{"maximum":40.0,"minimum":0.0,"type":"number"},"hintY":{"maximum":40.0,"minimum":0.0,"type":"number"},"historyHeight":{"maximum":40.0,"minimum":8.0,"type":"number"},"historyWidth":{"maximum":100.0,"minimum":8.0,"type":"number"},"historyY":{"maximum":40.0,"minimum":0.0,"type":"number"},"id":{"description":"唯一 id（必填）","type":"string"},"lineFragmentPadding":{"maximum":20.0,"minimum":0.0,"type":"number"},"lineHeightMultiple":{"maximum":2.0,"minimum":0.8,"type":"number"},"name":{"type":"string"},"panelHeightMin":{"maximum":500.0,"minimum":160.0,"type":"number"},"panelHeightRatio":{"maximum":2.0,"minimum":0.6,"type":"number"},"panelOriginMargin":{"maximum":40.0,"minimum":0.0,"type":"number"},"panelVerticalMargin":{"maximum":200.0,"minimum":0.0,"type":"number"},"panelWidth":{"maximum":720.0,"minimum":240.0,"type":"number"},"parent":{"description":"继承基底：内置样式 id 或另一条用户样式 id；缺省 standard","type":"string"},"parents":{"description":"多 parent 回退链（parent 优先，parents 顺延）","items":{"type":"string"},"type":"array"},"previewHeight":{"maximum":40.0,"minimum":8.0,"type":"number"},"previewX":{"maximum":60.0,"minimum":0.0,"type":"number"},"previewY":{"maximum":40.0,"minimum":0.0,"type":"number"},"rowActionGap":{"maximum":40.0,"minimum":0.0,"type":"number"},"rowActionWidth":{"maximum":80.0,"minimum":12.0,"type":"number"},"rowCollapsedHeight":{"maximum":120.0,"minimum":24.0,"type":"number"},"rowExpandedExtraHeight":{"maximum":400.0,"minimum":80.0,"type":"number"},"rowHeaderTopInset":{"maximum":48.0,"minimum":8.0,"type":"number"},"rowLineHeight":{"maximum":40.0,"minimum":8.0,"type":"number"},"rowListPad":{"maximum":12.0,"minimum":0.0,"type":"number"},"rowSpacing":{"maximum":20.0,"minimum":0.0,"type":"number"},"rowWidthInset":{"maximum":12.0,"minimum":0.0,"type":"number"},"rowX":{"maximum":12.0,"minimum":0.0,"type":"number"},"rowYOffset":{"maximum":12.0,"minimum":0.0,"type":"number"},"scrollBottomGap":{"maximum":40.0,"minimum":0.0,"type":"number"},"scrollMinHeight":{"maximum":60.0,"minimum":4.0,"type":"number"},"scrollX":{"maximum":60.0,"minimum":0.0,"type":"number"},"scrollY":{"maximum":40.0,"minimum":0.0,"type":"number"},"searchHeight":{"maximum":40.0,"minimum":8.0,"type":"number"},"searchTrailing":{"maximum":160.0,"minimum":0.0,"type":"number"},"searchX":{"maximum":60.0,"minimum":0.0,"type":"number"},"segmentedHeight":{"maximum":40.0,"minimum":8.0,"type":"number"},"segmentedWidth":{"maximum":300.0,"minimum":60.0,"type":"number"},"segmentedX":{"maximum":60.0,"minimum":0.0,"type":"number"},"segmentedYInset":{"maximum":40.0,"minimum":0.0,"type":"number"},"showHint":{"type":"boolean"},"showHistoryButton":{"type":"boolean"},"showResizeGrip":{"type":"boolean"},"smallButtonSize":{"maximum":40.0,"minimum":8.0,"type":"number"},"smallButtonY":{"maximum":40.0,"minimum":0.0,"type":"number"},"submittedBadgeWidth":{"maximum":80.0,"minimum":16.0,"type":"number"},"summary":{"type":"string"},"textInsetWidth":{"maximum":80.0,"minimum":0.0,"type":"number"},"textInsetX":{"maximum":20.0,"minimum":0.0,"type":"number"},"textInsetY":{"maximum":20.0,"minimum":0.0,"type":"number"},"timeGap":{"maximum":40.0,"minimum":0.0,"type":"number"},"timeHeight":{"maximum":40.0,"minimum":8.0,"type":"number"},"timeWidth":{"maximum":160.0,"minimum":30.0,"type":"number"},"titleGap":{"maximum":40.0,"minimum":0.0,"type":"number"},"titleMargin":{"maximum":40.0,"minimum":0.0,"type":"number"},"toastHeight":{"maximum":40.0,"minimum":8.0,"type":"number"},"toastWidthInset":{"maximum":400.0,"minimum":80.0,"type":"number"},"toastX":{"maximum":60.0,"minimum":0.0,"type":"number"},"toastYInset":{"maximum":40.0,"minimum":0.0,"type":"number"},"version":{"description":"文档版本，当前支持 1；缺省按 1 解析","type":"integer"}}"#

    private static func parseProps(_ raw: String) -> [String: Any] {
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return obj
    }

    private static let themePropsCache: [String: Any] = parseProps(themePropsJSON)
    private static let stylePropsCache: [String: Any] = parseProps(stylePropsJSON)

    /// 字段 → 类型/枚举/默认范围（与 schema properties 完全一致）。
    static func fieldSchema(kind: InputBubbleSpecAuthoring.Kind) -> [String: Any] {
        kind == .theme ? themePropsCache : stylePropsCache
    }

    // MARK: - 颜色/字体小助手

    private static func jsonObject<T: Encodable>(_ value: T) -> [String: Any]? {
        guard let data = try? JSONEncoder().encode(value),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return obj
    }

    private static func colorObject(_ pair: ThemeColorPair) -> [String: Any] {
        ["light": pair.light.hexString, "dark": pair.dark.hexString]
    }

    private static func fontObject(_ font: ThemeFontSpec) -> [String: Any] {
        var d: [String: Any] = [:]
        if let family = font.family { d["family"] = family }
        if let size = font.size { d["size"] = size }
        if let weight = font.weight { d["weight"] = weight }
        return d
    }

    // MARK: - 主题条目（47 字段全量）

    /// 主题 spec → 47 字段字典（键集 == InputBubbleSpecFieldCatalog.themeFields）。
    /// Optional 槽用 NSNull 占位，保证键集恒定；颜色双槽 → {"light","dark"}。
    static func themeEntry(_ spec: InputBubbleThemeSpec, home: String? = nil, rawData: Data? = nil) -> [String: Any] {
        // 用户条目回查原始文档：parents / styleRef / styleParent / style 是文档层字段
        // （解析后 spec 只留合并结果），给了 rawData（写盘前的合并结果）或 home 且非内置时
        // 从用户主题文件原文（或 rawData）取原文。
        var rawParents: [String] = [spec.baseID]
        var rawStyleRef: Any = NSNull()
        var rawStyleParent: Any = NSNull()
        var rawStyle: Any = NSNull()
        let lookupData: Data?
        if let rawData {
            lookupData = rawData
        } else if let home, !spec.isBuiltin {
            lookupData = try? Data(contentsOf: URL(fileURLWithPath: InputBubbleThemeFiles.themesPath(home: home)))
        } else {
            lookupData = nil
        }
        if !spec.isBuiltin, let data = lookupData,
           let root = try? JSONSerialization.jsonObject(with: data),
           let entries = ((root as? [String: Any])?["themes"] as? [[String: Any]]) ?? (root as? [[String: Any]]) {
            for entry in entries where (entry["id"] as? String) == spec.id {
                if let parents = entry["parents"] as? [String], !parents.isEmpty {
                    var ordered: [String] = []
                    if let p = entry["parent"] as? String, !p.isEmpty { ordered.append(p) }
                    ordered.append(contentsOf: parents.filter { !ordered.contains($0) })
                    rawParents = ordered
                }
                if let ref = entry["styleRef"] as? String, !ref.isEmpty { rawStyleRef = ref }
                if let sp = entry["styleParent"] as? String, !sp.isEmpty { rawStyleParent = sp }
                if let st = entry["style"] as? [String: Any], !st.isEmpty { rawStyle = st }
                break
            }
        }
        var d: [String: Any] = [
            "id": spec.id,
            "name": spec.name,
            "summary": spec.summary,
            "parent": spec.baseID,
            "version": 1,
            "parents": rawParents,
            "styleRef": rawStyleRef,
            "styleParent": rawStyleParent,
            "style": rawStyle,
            "background": colorObject(spec.background),
            "backgroundAlpha": Double(spec.backgroundAlpha),
            "border": colorObject(spec.border),
            "accent": colorObject(spec.accent),
            "accentPeach": colorObject(spec.accentPeach),
            "text": colorObject(spec.text),
            "dim": colorObject(spec.dim),
            "hint": colorObject(spec.hint),
            "codeBackground": colorObject(spec.codeBackground),
            "draftBadge": colorObject(spec.draftBadge),
            "rowFill": colorObject(spec.rowFill),
            "rowBorder": colorObject(spec.rowBorder),
            "cornerRadius": Double(spec.cornerRadius),
            "buttonStyle": spec.buttonStyle.rawValue,
            "font": fontObject(spec.font),
            "buttonText": colorObject(spec.buttonText),
            "outlineStrokeWidth": Double(spec.outlineStrokeWidth),
            "buttonCornerRadius": Double(spec.buttonCornerRadius),
            "squareCornerRadius": Double(spec.squareCornerRadius),
            "closeStrokeWidth": Double(spec.closeStrokeWidth),
            "closeAlpha": Double(spec.closeAlpha),
            "closeInset": Double(spec.closeInset),
            "gripStrokeWidth": Double(spec.gripStrokeWidth),
            "gripAlpha": Double(spec.gripAlpha),
            "gripOffsets": spec.gripOffsets.map { Double($0) },
            "badgeFillAlpha": Double(spec.badgeFillAlpha),
            "panelBackgroundAlpha": Double(spec.panelBackgroundAlpha),
            "panelBorderWidth": Double(spec.panelBorderWidth),
            "rowBorderWidth": Double(spec.rowBorderWidth),
            "rowInset": Double(spec.rowInset),
            "rowCornerRadius": Double(spec.rowCornerRadius),
            "historyStrokeWidth": Double(spec.historyStrokeWidth),
            "historyAlpha": Double(spec.historyAlpha),
            "codeFontFamily": spec.codeFontFamily.map { $0 as Any } ?? NSNull(),
            "headingFontSizes": Dictionary(uniqueKeysWithValues: spec.headingFontSizes.map {
                (String($0.key), Double($0.value))
            }),
            "headingBoldMinLevel": spec.headingBoldMinLevel,
            "headingAccentMaxLevel": spec.headingAccentMaxLevel,
            "roleFonts": Dictionary(uniqueKeysWithValues: spec.roleFonts.map {
                ($0.key, fontObject($0.value))
            })
        ]
        // 绑定描述兜底：无 home 原文时按 spec.styleBinding 填充（内置主题恒走此分支）
        switch spec.styleBinding {
        case .none:
            break
        case .ref(let ref):
            if rawStyleRef is NSNull { d["styleRef"] = ref }
        case .inline(let style, let parent):
            if rawStyle is NSNull { d["style"] = jsonObject(style) ?? [String: Any]() }
            if rawStyleParent is NSNull, let parent { d["styleParent"] = parent }
        }
        return d
    }

    /// 样式 spec → 100 字段字典（键集 == InputBubbleSpecFieldCatalog.styleFields）。
    /// 94 个标量/布尔字段经 Mirror 全量摊平（无需逐字段手抄），再补 id/name/summary/
    /// parent/version/parents。
    static func styleEntry(_ spec: InputBubbleStyleSpec) -> [String: Any] {
        var d: [String: Any] = [:]
        for child in Mirror(reflecting: spec).children {
            guard let label = child.label else { continue }
            switch label {
            case "id":
                d["id"] = spec.id
            case "name":
                d["name"] = spec.name
            case "summary":
                d["summary"] = spec.summary
            case "baseID":
                d["parent"] = spec.baseID
            case "isBuiltin":
                continue
            default:
                if let v = child.value as? Bool {
                    d[label] = v
                } else if let v = child.value as? CGFloat {
                    d[label] = Double(v)
                } else if let v = child.value as? Double {
                    d[label] = v
                } else if let v = child.value as? Int {
                    d[label] = v
                }
            }
        }
        d["version"] = 1
        d["parents"] = [spec.baseID]
        return d
    }

    // MARK: - 样式绑定描述（settings/MCP 的 themeBinding）

    /// none → {"kind":"none"}；ref → {"kind":"ref","ref":id}；inline → {"kind":"inline","parent":...}。
    static func styleBindingDescription(_ binding: InputBubbleThemeStyleBinding) -> [String: Any] {
        switch binding {
        case .none:
            return ["kind": "none"]
        case .ref(let ref):
            return ["kind": "ref", "ref": ref]
        case .inline(_, let parent):
            var d: [String: Any] = ["kind": "inline"]
            if let parent { d["parent"] = parent }
            return d
        }
    }

    // MARK: - 导出负载（CLI export 统一出口）

    /// kind=theme：fields(47)/spec/resolved(=activeTheme)；kind=style：fields(100)/spec/resolved
    /// (=activeStyle)/effective(=effectiveActiveStyle)。resolvedOverride/effectiveOverride 供
    /// `export --file/--stdin` 传入已解析的条目（不给则读当前生效值）。
    @MainActor
    static func exportPayload(
        kind: InputBubbleSpecAuthoring.Kind,
        home: String,
        id: String? = nil,
        resolvedOverride: Any? = nil,
        effectiveOverride: Any? = nil,
        warnings: [String] = [],
        errors: [String] = []
    ) -> [String: Any] {
        let fields = kind == .theme
            ? InputBubbleSpecFieldCatalog.themeFields
            : InputBubbleSpecFieldCatalog.styleFields
        var payload: [String: Any] = [
            "ok": errors.isEmpty,
            "kind": kind.rawValue,
            "fields": fields,
            "spec": fieldSchema(kind: kind),
            "warnings": warnings,
            "errors": errors,
            "exitCode": errors.isEmpty ? 0 : 6
        ]
        if kind == .theme {
            let resolved: Any
            if let override = resolvedOverride {
                resolved = override
            } else {
                let theme = InputBubbleThemeCatalog.activeTheme(id: id ?? InputBubblePreferences.themeID)
                resolved = themeEntry(theme, home: home)
            }
            payload["resolved"] = resolved
            if let entry = resolved as? [String: Any],
               let contrast = InputBubbleThemeContrast.audit(themeEntry: entry) {
                payload["contrast"] = contrast
            }
        } else {
            let resolved: Any
            if let override = resolvedOverride {
                resolved = override
            } else {
                let style = InputBubbleStyleCatalog.activeStyle(id: id ?? InputBubblePreferences.styleID)
                resolved = styleEntry(style)
            }
            let effective: Any
            if let override = effectiveOverride {
                effective = override
            } else {
                effective = styleEntry(InputBubbleStyleCatalog.effectiveActiveStyle())
            }
            payload["resolved"] = resolved
            payload["effective"] = effective
        }
        return payload
    }
}
