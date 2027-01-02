import Foundation
import CoreGraphics
#if canImport(AppKit)
import AppKit
#endif

// Sources/Bubble/InputBubbleStyleCatalog.swift — 气泡版式样式目录（B385，2026-12-22）
//
// 职责边界：
// - 内置样式（standard / compact / relaxed / minimal / wide / dense）的逐字段完整定义；
// - 用户样式文件 ~/.vibefocus/bubble-styles.json 的读写与合并（InputBubbleStyleResolver）；
// - 生效样式查询（受 InputBubblePreferences.styleID 驱动）；
// - 设置页与 Agent 通道共用的「可用样式清单 / JSON 模板」。
//
// 线程模型与缓存策略同 InputBubbleThemeCatalog：@MainActor；文件在
// 设置页打开 / 样式切换 / 显式 reloadUserStyles 时重读，渲染期只读缓存。

// MARK: - 用户样式文件路径

enum InputBubbleStyleFiles {
    static func directory(home: String = NSHomeDirectory()) -> String {
        (home as NSString).appendingPathComponent(".vibefocus")
    }

    static func stylesPath(home: String = NSHomeDirectory()) -> String {
        (directory(home: home) as NSString).appendingPathComponent("bubble-styles.json")
    }

    static func examplePath(home: String = NSHomeDirectory()) -> String {
        (directory(home: home) as NSString).appendingPathComponent("bubble-styles.example.json")
    }

    /// 测试接缝：`reloadUserStyles()` 省略 home 时的覆盖目录（Runner 隔离真实
    /// ~/.vibefocus；生产恒 nil）。T2（2026-12-25）：AgentSettingsCatalog 的
    /// bubble.style 写前重读是生产语义，但单测无法改 NSHomeDirectory，故留此缝。
    nonisolated(unsafe) static var homeOverride: String?

    /// 每次读取时（若目录存在）落盘一份示例文件（不是用户数据，可安全覆写）。
    static func writeExampleIfDirectoryExists(home: String = NSHomeDirectory()) {
        let dir = directory(home: home)
        guard FileManager.default.fileExists(atPath: dir) else { return }
        try? InputBubbleStyleCatalog.exampleJSON().write(
            toFile: examplePath(home: home), atomically: true, encoding: .utf8
        )
    }
}

// MARK: - 目录

@MainActor
enum InputBubbleStyleCatalog {

    // MARK: 内置样式

    static let builtins: [InputBubbleStyleSpec] = [
        // 标准版式：B175 起沿用的全部边距数值（默认观感零漂移）
        InputBubbleStyleSpec.standard,
        // 紧凑：缩底栏、缩留白、关提示 + 440px/1.12/280 历史面板与 52/50/215/4 行几何（小屏/多窗并排时多显示几行）
        InputBubbleStyleSpec(
            id: "compact", name: "紧凑", summary: "窄留白 + 细底栏 + 440px 历史面板，只留历史/提交/握把，多放几行文字",
            baseID: "compact", isBuiltin: true,
            contentInsetX: 8, contentTopGap: 10, barHeight: 22,
            barInsetX: 8, controlGap: 4,
            showHint: false, showHistoryButton: true, showResizeGrip: true,
            textInsetX: 3, textInsetY: 3, lineFragmentPadding: 3,
            lineHeightMultiple: 1.0, borderWidth: 1.0, hasShadow: true,
            panelWidth: 440, panelHeightRatio: 1.12, panelHeightMin: 280, panelVerticalMargin: 34,
            scrollX: 7, scrollY: 26, scrollBottomGap: 5,
            headerHeight: 52, headerTitleX: 13, headerTitleWidth: 86, headerTitleHeight: 17,
            headerTitleYInset: 24, toastX: 104, toastYInset: 22, toastWidthInset: 180, toastHeight: 13,
            closeTrailing: 30, closeButtonWidth: 19, clearTrailing: 92, clearButtonWidth: 57,
            headerButtonHeight: 17, segmentedX: 13, segmentedYInset: 47, segmentedWidth: 124,
            segmentedHeight: 21, countX: 145, countYInset: 43, countWidth: 79, countHeight: 13,
            searchX: 232, searchTrailing: 13, searchHeight: 21,
            rowCollapsedHeight: 50, rowExpandedExtraHeight: 215, rowSpacing: 4,
            rowX: 2, rowYOffset: 2, rowWidthInset: 3, rowListPad: 3, rowHeaderTopInset: 20,
            rowLineHeight: 13, badgeX: 9, badgeHeight: 13, draftBadgeWidth: 31,
            submittedBadgeWidth: 43, timeGap: 7, timeWidth: 68, timeHeight: 13,
            deleteTrailing: 24, smallButtonSize: 15, rowActionWidth: 30, rowActionGap: 4,
            titleGap: 5, titleMargin: 10, previewX: 9, previewY: 7, previewHeight: 14,
            expandedX: 9, expandedY: 26, expandedBottomPad: 12,
            textInsetWidth: 22, panelOriginMargin: 7
        ),
        // 宽松：加大留白与行距 + 500px/1.2/330 历史面板与 60/62/245/8 行几何，适合长文阅读与高 DPI 屏
        InputBubbleStyleSpec(
            id: "relaxed", name: "宽松", summary: "16px 留白 + 1.2 行距 + 30px 底栏 + 500px 历史面板，长文更透气",
            baseID: "relaxed", isBuiltin: true,
            contentInsetX: 16, contentTopGap: 18, barHeight: 30,
            barInsetX: 12, controlGap: 6,
            showHint: true, showHistoryButton: true, showResizeGrip: true,
            textInsetX: 6, textInsetY: 6, lineFragmentPadding: 6,
            lineHeightMultiple: 1.2, borderWidth: 1.0, hasShadow: true,
            panelWidth: 500, panelHeightRatio: 1.2, panelHeightMin: 330, panelVerticalMargin: 40,
            scrollX: 8, scrollY: 32, scrollBottomGap: 7,
            headerHeight: 60, headerTitleX: 15, headerTitleWidth: 95, headerTitleHeight: 19,
            headerTitleYInset: 30, toastX: 112, toastYInset: 28, toastWidthInset: 204, toastHeight: 15,
            closeTrailing: 34, closeButtonWidth: 21, clearTrailing: 102, clearButtonWidth: 64,
            headerButtonHeight: 19, segmentedX: 15, segmentedYInset: 58, segmentedWidth: 140,
            segmentedHeight: 23, countX: 164, countYInset: 54, countWidth: 90, countHeight: 15,
            searchX: 262, searchTrailing: 15, searchHeight: 23,
            rowCollapsedHeight: 62, rowExpandedExtraHeight: 245, rowSpacing: 8,
            rowX: 2, rowYOffset: 3, rowWidthInset: 4, rowListPad: 4, rowHeaderTopInset: 24,
            rowLineHeight: 15, badgeX: 11, badgeHeight: 15, draftBadgeWidth: 38,
            submittedBadgeWidth: 50, timeGap: 8, timeWidth: 80, timeHeight: 15,
            deleteTrailing: 28, smallButtonSize: 17, rowActionWidth: 34, rowActionGap: 5,
            titleGap: 7, titleMargin: 14, previewX: 11, previewY: 9, previewHeight: 16,
            expandedX: 11, expandedY: 30, expandedBottomPad: 16,
            textInsetWidth: 26, panelOriginMargin: 9
        ),
        // 极简：无提示、无描边、无阴影，只留输入区与提交钮
        InputBubbleStyleSpec(
            id: "minimal", name: "极简", summary: "无提示/无描边/无阴影，仅输入区与提交钮",
            baseID: "minimal", isBuiltin: true,
            contentInsetX: 10, contentTopGap: 12, barHeight: 24,
            barInsetX: 10, controlGap: 5,
            showHint: false, showHistoryButton: false, showResizeGrip: false,
            textInsetX: 4, textInsetY: 4, lineFragmentPadding: 4,
            lineHeightMultiple: 1.0, borderWidth: 0, hasShadow: false
        ),
        // 宽松宽屏：20px 留白 + 1.3 行距 + 32px 底栏 + 560px 历史面板，宽屏长文更舒展
        InputBubbleStyleSpec(
            id: "wide", name: "宽松宽屏", summary: "20px 留白 + 1.3 行距 + 32px 底栏 + 560px 历史面板，宽屏长文更舒展",
            baseID: "wide", isBuiltin: true,
            contentInsetX: 20, contentTopGap: 20, barHeight: 32,
            barInsetX: 14, controlGap: 8,
            showHint: true, showHistoryButton: true, showResizeGrip: true,
            textInsetX: 7, textInsetY: 7, lineFragmentPadding: 7,
            lineHeightMultiple: 1.3, borderWidth: 1.0, hasShadow: true,
            gripSide: 16, gripTrailing: 8, gripYOffset: 2,
            buttonWidth: 64, buttonHeight: 20, buttonY: 6, buttonGripGap: 6,
            historyY: 8, historyWidth: 34, historyHeight: 16,
            hintY: 10, hintHeight: 16, hintRightGap: 8, scrollMinHeight: 18,
            closeSide: 18, closeMargin: 6,
            panelWidth: 560, panelHeightRatio: 1.25, panelHeightMin: 360, panelVerticalMargin: 40,
            scrollX: 8, scrollY: 34, scrollBottomGap: 8,
            headerHeight: 64, headerTitleX: 16, headerTitleWidth: 100, headerTitleHeight: 20,
            headerTitleYInset: 32, toastX: 118, toastYInset: 30, toastWidthInset: 220, toastHeight: 16,
            closeTrailing: 36, closeButtonWidth: 22, clearTrailing: 108, clearButtonWidth: 68,
            headerButtonHeight: 20, segmentedX: 16, segmentedYInset: 62, segmentedWidth: 150,
            segmentedHeight: 24, countX: 176, countYInset: 58, countWidth: 96, countHeight: 16,
            searchX: 282, searchTrailing: 16, searchHeight: 24,
            rowCollapsedHeight: 68, rowExpandedExtraHeight: 260, rowSpacing: 10,
            rowHeaderTopInset: 26, badgeHeight: 16, smallButtonSize: 18, rowActionWidth: 36,
            previewHeight: 17, expandedY: 32, expandedBottomPad: 18
        ),
        // 紧凑密集：6px 留白 + 0.95 行距 + 20px 底栏，最小占用多行显示
        InputBubbleStyleSpec(
            id: "dense", name: "紧凑密集", summary: "6px 留白 + 0.95 行距 + 20px 底栏，最小占用多行显示",
            baseID: "dense", isBuiltin: true,
            contentInsetX: 6, contentTopGap: 8, barHeight: 20,
            barInsetX: 6, controlGap: 3,
            showHint: false, showHistoryButton: true, showResizeGrip: true,
            textInsetX: 2, textInsetY: 2, lineFragmentPadding: 2,
            lineHeightMultiple: 0.95, borderWidth: 1.0, hasShadow: false,
            gripSide: 12, gripTrailing: 4, gripYOffset: 1,
            buttonWidth: 52, buttonHeight: 16, buttonY: 4, buttonGripGap: 6,
            historyY: 5, historyWidth: 26, historyHeight: 12,
            hintY: 6, hintHeight: 12, hintRightGap: 4, scrollMinHeight: 12,
            closeSide: 14, closeMargin: 4,
            panelWidth: 420, panelHeightRatio: 1.1, panelHeightMin: 260, panelVerticalMargin: 28,
            scrollX: 6, scrollY: 22, scrollBottomGap: 4,
            headerHeight: 48, headerTitleX: 12, headerTitleWidth: 82, headerTitleHeight: 16,
            headerTitleYInset: 20, toastX: 100, toastYInset: 18, toastWidthInset: 172, toastHeight: 12,
            closeTrailing: 28, closeButtonWidth: 18, clearTrailing: 88, clearButtonWidth: 54,
            headerButtonHeight: 16, segmentedX: 12, segmentedYInset: 40, segmentedWidth: 118,
            segmentedHeight: 20, countX: 138, countYInset: 36, countWidth: 74, countHeight: 12,
            searchX: 222, searchTrailing: 12, searchHeight: 20,
            rowCollapsedHeight: 44, rowExpandedExtraHeight: 200, rowSpacing: 2,
            rowX: 1, rowYOffset: 2, rowWidthInset: 3, rowListPad: 2,
            rowHeaderTopInset: 18, rowLineHeight: 12, badgeX: 8, badgeHeight: 12,
            draftBadgeWidth: 30, submittedBadgeWidth: 42, timeGap: 6, timeWidth: 64, timeHeight: 12,
            deleteTrailing: 22, smallButtonSize: 14, rowActionWidth: 28, rowActionGap: 3,
            titleGap: 4, titleMargin: 8, previewX: 8, previewY: 6, previewHeight: 13,
            expandedX: 8, expandedY: 24, expandedBottomPad: 10,
            textInsetWidth: 20, panelOriginMargin: 6
        )
    ]

    static var knownStyleIDs: [String] { builtins.map(\.id) }

    static let builtinsByID: [String: InputBubbleStyleSpec] =
        Dictionary(uniqueKeysWithValues: builtins.map { ($0.id, $0) })

    /// 默认样式（偏好未设置/未知 id 的兜底）
    static let defaultStyleID = "standard"

    // MARK: 用户样式缓存

    static var cachedUserStyles: [String: InputBubbleStyleSpec] = [:]
    static var cachedUserWarnings: [String] = []

    static var userStyles: [String: InputBubbleStyleSpec] { cachedUserStyles }
    static var userStyleWarnings: [String] { cachedUserWarnings }

    // MARK: 重读用户样式

    /// 每个文件路径的最近一次快照（按 path 隔离，供热重载判定；Runner 用临时 home 互不污染）。
    private static var styleFileSnapshots: [String: InputBubbleFileSnapshot] = [:]

    /// 从文件重读用户样式；文件不存在 = 空集（不是错误）。home 参数供 Runner 隔离测试。
    /// 文件快照与上次不同时广播 `.inputBubbleUserFilesDidReload`。
    @discardableResult
    static func reloadUserStyles(home: String? = nil) -> [String] {
        let effectiveHome = home ?? InputBubbleStyleFiles.homeOverride ?? NSHomeDirectory()
        InputBubbleStyleFiles.writeExampleIfDirectoryExists(home: effectiveHome)
        let path = InputBubbleStyleFiles.stylesPath(home: effectiveHome)
        let snapshot = InputBubbleFileWatch.snapshot(of: path)
        let previous = styleFileSnapshots[path]
        styleFileSnapshots[path] = snapshot
        let result: (styles: [String: InputBubbleStyleSpec], warnings: [String])
        if let data = try? Data(contentsOf: URL(fileURLWithPath: path)) {
            result = parseUserStyles(data: data)
        } else {
            result = ([:], [])
        }
        cachedUserStyles = result.styles
        cachedUserWarnings = result.warnings
        if let previous, InputBubbleFileWatch.needsReload(previous: previous, current: snapshot) {
            NotificationCenter.default.post(name: .inputBubbleUserFilesDidReload, object: nil)
        }
        return result.warnings
    }

    /// 轮询入口：用户样式文件快照有变化（或该路径尚未加载过）才重新加载。
    /// 返回 true = 本次发生了重载。
    @discardableResult
    static func refreshUserStylesIfChanged(home: String? = nil) -> Bool {
        let effectiveHome = home ?? InputBubbleStyleFiles.homeOverride ?? NSHomeDirectory()
        let path = InputBubbleStyleFiles.stylesPath(home: effectiveHome)
        let current = InputBubbleFileWatch.snapshot(of: path)
        if let previous = styleFileSnapshots[path],
           !InputBubbleFileWatch.needsReload(previous: previous, current: current) {
            return false
        }
        _ = reloadUserStyles(home: effectiveHome)
        return true
    }

    /// 从 home 目录读取 bubble-styles.json 并解析（缺失 = 空集零告警；损坏 = 告警）。
    /// CLI bubble style list 专用（第四十八轮 T1：同主题侧修复）。
    static func parseUserStylesFile(home: String = NSHomeDirectory())
        -> (styles: [String: InputBubbleStyleSpec], warnings: [String]) {
        let path = InputBubbleStyleFiles.stylesPath(home: home)
        guard FileManager.default.fileExists(atPath: path) else { return ([:], []) }
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return ([:], ["bubble-styles.json 无法读取，已忽略全部自定义样式"])
        }
        return parseUserStyles(data: data)
    }

    /// 把用户样式 JSON 解析成样式表（纯函数主力；Runner 直测不碰文件系统）。
    /// 统一委托 InputBubbleSpecChainResolver（T3）：与主题侧共用同一套拓扑解析
    /// （三形态宽容解码、id 索引、多 parent 回退链、成环/缺失回落 standard、version 校验）。
    static func parseUserStyles(data: Data) -> (styles: [String: InputBubbleStyleSpec], warnings: [String]) {
        let config = InputBubbleSpecChainResolver.Config<BubbleStyleDocument, InputBubbleStyleSpec>(
            texts: .bubbleStyle,
            topKey: "styles",
            decodeElement: { InputBubbleSpecChainResolver.decode(BubbleStyleDocument.self, from: $0) },
            idOf: { $0.id ?? "" },
            parentCandidates: {
                InputBubbleSpecChainResolver.normalizedCandidates(primary: $0.parent, extra: $0.parents)
            },
            versionOf: { $0.version },
            merge: { doc, parent, id, warnings in
                InputBubbleStyleResolver.merge(document: doc, parent: parent, id: id, warnings: &warnings)
            }
        )
        let result = InputBubbleSpecChainResolver.parse(
            data: data,
            builtinsByID: builtinsByID,
            defaultSpec: builtinsByID[defaultStyleID]!,
            config: config
        )
        return (styles: result.specs, warnings: result.warnings)
    }

    /// 用户样式文件内容版本（FNV-1a 哈希；缺失时仍为稳定值）。
    static var userStyleContentVersion: UInt64 {
        let effectiveHome = InputBubbleStyleFiles.homeOverride ?? NSHomeDirectory()
        return InputBubbleFileWatch.snapshot(of: InputBubbleStyleFiles.stylesPath(home: effectiveHome)).contentHash
    }

    // MARK: 生效样式

    /// 全部可选样式（内置 + 用户），内置在前、用户按 id 排序。
    static var allStyles: [InputBubbleStyleSpec] {
        builtins + cachedUserStyles.keys.sorted().compactMap { cachedUserStyles[$0] }
    }

    /// 生效样式：偏好 id 命中用户样式 → 用户；命中内置 → 内置；
    /// 都未命中 → standard。
    static func activeStyle(id: String = InputBubblePreferences.styleID) -> InputBubbleStyleSpec {
        if let user = cachedUserStyles[id] { return user }
        if let builtin = builtinsByID[id] { return builtin }
        return builtinsByID[defaultStyleID]!
    }

    /// T3：组合 profile 生效样式——「显式样式偏好」与「主题携带的样式绑定」合一。
    /// 优先级：用户显式选了非默认样式 → 用户选择；否则主题带 styleBinding →
    /// 解析绑定（ref 查用户/内置样式；inline 以 styleParent/inline.parent/standard
    /// 为基底 merge）；themeID 命中内置/用户主题且无绑定 → activeStyle(id: styleID)。
    /// styleRef 指向不存在的样式时回落 standard 并记告警（下次 reload 时随文件解析。
    static func effectiveStyle(
        themeID: String = InputBubblePreferences.themeID,
        styleID: String = InputBubblePreferences.styleID
    ) -> InputBubbleStyleSpec {
        let theme = InputBubbleThemeCatalog.activeTheme(id: themeID)
        let explicitNonDefault = styleID != defaultStyleID
        if explicitNonDefault {
            return activeStyle(id: styleID)
        }
        switch theme.styleBinding {
        case .none:
            return activeStyle(id: styleID)
        case .ref(let ref):
            if let user = cachedUserStyles[ref] { return user }
            if let builtin = builtinsByID[ref] { return builtin }
            return builtinsByID[defaultStyleID]!
        case .inline(let doc, let parentID):
            let base: InputBubbleStyleSpec
            if let pid = parentID, !pid.isEmpty {
                if let user = cachedUserStyles[pid] { base = user }
                else if let builtin = builtinsByID[pid] { base = builtin }
                else { base = builtinsByID[defaultStyleID]! }
            } else {
                base = builtinsByID[defaultStyleID]!
            }
            // 内联 style 文档以主题 id 作合并身份：同一主题内联样式变化 → 指纹变化
            var localWarnings: [String] = []
            return InputBubbleStyleResolver.merge(
                document: doc, parent: base, id: "\(theme.id)#style", warnings: &localWarnings)
        }
    }

    /// T3：组合 profile 生效样式的聚合入口（偏好未显式选样式时用主题绑定）。
    static func effectiveActiveStyle() -> InputBubbleStyleSpec {
        effectiveStyle()
    }

    /// T3：生效样式内容版本（面板 fingerprint 用）。
    /// - 显式偏好非默认样式 → 用 `styleVer` 用户文件内容哈希；
    /// - 默认样式 / 主题绑定 → 把主题当前绑定的身份（none / ref / inline 哈希）
    ///   与样式文件哈希混合：同 id 内联 style 或用户样式文件改写都会让版本变化，
    ///   下次唤起重建面板；同一内容恒定。
    static func effectiveStyleVersion(
        themeID: String = InputBubblePreferences.themeID,
        styleID: String = InputBubblePreferences.styleID
    ) -> UInt64 {
        let styleVer = userStyleContentVersion
        if styleID != defaultStyleID { return styleVer }
        let theme = InputBubbleThemeCatalog.activeTheme(id: themeID)
        let bindingHash: UInt64
        switch theme.styleBinding {
        case .none:
            bindingHash = 0
        case .ref(let ref):
            // FNV-1a over UTF-8 of "ref:<ref>"
            bindingHash = InputBubbleFileWatch.fnv1a(Data("ref:\(ref)".utf8))
        case .inline(let doc, let parentID):
            let encoded = (try? JSONEncoder().encode(doc)) ?? Data()
            let parentPart = Data("parent:\(parentID ?? "")".utf8)
            let combined = parentPart + encoded
            bindingHash = InputBubbleFileWatch.fnv1a(combined)
        }
        return styleVer ^ bindingHash &* 0x9E3779B97F4A7C15
    }

    // MARK: 设置页/Agent 用的 JSON 模板

    nonisolated static func exampleJSON() -> String {
        let readme = [
            "VibeFocus 输入气泡自定义版式样式示例。改完复制为 bubble-styles.json。",
            "styles 数组每项一套样式；除 id 外字段全可省略（省略=从 parent 继承）。",
            "parent 填内置 id（standard/compact/relaxed/minimal/wide/dense）或另一套自定义样式 id；parents 为多 parent 回退链（parent 优先，parents 顺延），version 缺省 1。",
            "全部 100 个字段（几何 token/显隐开关/行距/阴影）用 bubble style list（fields/spec）或 Resources/schema/bubble-style.schema.json 查看。",
            "数值类字段越界会被夹到合法域并给出告警；布尔字段控制提示/历史钮/握把/阴影。",
            "主题可通过 styleRef（引用本文件某 id）或内联 style 对象绑定样式；也可用 bubble style template/create/validate 命令行自建。",
            "保存后在「设置 > 输入气泡 > 版式样式」点「刷新自定义样式」即生效。"
        ]
        let readmeJSON: String
        if let data = try? JSONSerialization.data(
            withJSONObject: readme, options: [.prettyPrinted, .withoutEscapingSlashes]
        ), let text = String(data: data, encoding: .utf8) {
            readmeJSON = text
        } else {
            readmeJSON = "[]"
        }
        let bodyStyles = """
        [
          {
            "id": "dense-hint",
            "name": "紧凑带提示",
            "version": 1,
            "parent": "compact",
            "parents": ["compact", "standard"],
            "showHint": true,
            "barHeight": 24,
            "rowSpacing": 4
          },
          {
            "id": "wide-relaxed",
            "name": "宽行距",
            "parent": "relaxed",
            "contentInsetX": 20,
            "lineHeightMultiple": 1.3,
            "panelWidth": 480,
            "headerHeight": 60
          }
        ]
        """
        return """
        {
          "_readme": \(readmeJSON),
          "styles": \(indented(bodyStyles))
        }
        """
    }

    nonisolated private static func indented(_ raw: String) -> String {
        raw.split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.isEmpty ? "" : "  " + line }
            .joined(separator: "\n")
    }
}
