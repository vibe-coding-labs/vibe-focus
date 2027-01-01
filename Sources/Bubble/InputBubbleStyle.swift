import Foundation
import CoreGraphics
#if canImport(AppKit)
import AppKit
#endif

// Sources/Bubble/InputBubbleStyle.swift — 输入气泡版式样式值模型（B385，2026-12-22）
//
// 与主题（B384）分层正交：
// - 主题 = 色系 / 圆角 / 按钮形状 / 字体族（「长什么样」）；
// - 样式 = 版式密度 / 留白 / 底栏高度 / 控件显隐 / 行距 / 描边（「排多松」）。
// 两层可自由组合（cream 主题 × compact 样式 = 奶油紧凑版），也可自定义。
//
// 设计红线：
// - 单一事实源：所有边距/行距/显隐都从 InputBubbleStyleSpec 来，布局函数
//   InputBubbleLayout.contentFrames(for:style:) 只认它；旧无参调用 = standard 样式，
//   数值与 B175 起沿用的版式逐像素一致（观感零漂移）。
// - 样式数据 = 纯值结构；解析/合并/钳制全是纯函数 → Runner 直测。
// - 自定义样式是文件而非代码：~/.vibefocus/bubble-styles.json（与主题同域）。

// MARK: - 值模型

/// 版式样式完整规格（全部字段已解析落地）。
struct InputBubbleStyleSpec: Equatable, Sendable {
    let id: String
    let name: String
    let summary: String
    /// 实际生效的基底（用户样式的 parent，或内置 id 自身）
    let baseID: String
    let isBuiltin: Bool

    /// 输入区左右留白（滚动视图 x 与宽度：size.width - 2*inset）
    var contentInsetX: CGFloat
    /// 输入区顶边距（滚动区顶到卡片顶的距离；scroll 高度 = size.height - barHeight - topGap）
    var contentTopGap: CGFloat
    /// 底栏高度（滚动区底边所处 y）
    var barHeight: CGFloat
    /// 底栏内容左/右留白
    var barInsetX: CGFloat
    /// 底栏控件间距（历史/提示/提交/握把之间）
    var controlGap: CGFloat
    /// 底栏提示文案显隐（紧凑/极简可关）
    var showHint: Bool
    /// 底栏历史入口钮显隐
    var showHistoryButton: Bool
    /// 右下角缩放握把显隐（关掉后气泡尺寸只能走设置页）
    var showResizeGrip: Bool
    /// 文本容器内边距（NSTextView.textContainerInset）
    var textInsetX: CGFloat
    var textInsetY: CGFloat
    /// 文本容器行首缩进（NSTextContainer.lineFragmentPadding）
    var lineFragmentPadding: CGFloat
    /// 段落行距倍数（defaultParagraphStyle.lineHeightMultiple）
    var lineHeightMultiple: CGFloat
    /// 卡片描边宽度（0 = 无描边）
    var borderWidth: CGFloat
    /// 面板投影（关掉 = 贴纸风无阴影）
    var hasShadow: Bool

    // —— 下列为 T2 全链路 token 化新增的几何/留白字段；默认值 = 历史硬编码值（旧观感零漂移） ——
    // 底栏控件几何（InputBubbleLayout.contentFrames）
    var gripSide: CGFloat = 14
    var gripTrailing: CGFloat = 6
    var gripYOffset: CGFloat = 1
    var buttonWidth: CGFloat = 58
    var buttonHeight: CGFloat = 18
    var buttonY: CGFloat = 5
    var buttonGripGap: CGFloat = 6
    var historyY: CGFloat = 6
    var historyWidth: CGFloat = 30
    var historyHeight: CGFloat = 14
    var hintY: CGFloat = 8
    var hintHeight: CGFloat = 14
    var hintRightGap: CGFloat = 6
    var scrollMinHeight: CGFloat = 14
    var closeSide: CGFloat = 16
    var closeMargin: CGFloat = 5
    // 历史面板几何（InputBubbleHistoryPanel）
    var panelWidth: CGFloat = 460
    var panelHeightRatio: CGFloat = 1.15
    var panelHeightMin: CGFloat = 300
    var panelVerticalMargin: CGFloat = 40
    var scrollX: CGFloat = 8
    var scrollY: CGFloat = 30
    var scrollBottomGap: CGFloat = 6
    var headerHeight: CGFloat = 56
    var headerTitleX: CGFloat = 14
    var headerTitleWidth: CGFloat = 90
    var headerTitleHeight: CGFloat = 18
    var headerTitleYInset: CGFloat = 28
    var toastX: CGFloat = 108
    var toastYInset: CGFloat = 26
    var toastWidthInset: CGFloat = 188
    var toastHeight: CGFloat = 14
    var closeTrailing: CGFloat = 32
    var closeButtonWidth: CGFloat = 20
    var clearTrailing: CGFloat = 96
    var clearButtonWidth: CGFloat = 60
    var headerButtonHeight: CGFloat = 18
    var segmentedX: CGFloat = 14
    var segmentedYInset: CGFloat = 54
    var segmentedWidth: CGFloat = 130
    var segmentedHeight: CGFloat = 22
    var countX: CGFloat = 152
    var countYInset: CGFloat = 50
    var countWidth: CGFloat = 84
    var countHeight: CGFloat = 14
    var searchX: CGFloat = 242
    var searchTrailing: CGFloat = 14
    var searchHeight: CGFloat = 22
    var rowCollapsedHeight: CGFloat = 56
    var rowExpandedExtraHeight: CGFloat = 230
    var rowSpacing: CGFloat = 6
    var rowX: CGFloat = 2
    var rowYOffset: CGFloat = 3
    var rowWidthInset: CGFloat = 4
    var rowListPad: CGFloat = 4
    var rowHeaderTopInset: CGFloat = 22
    var rowLineHeight: CGFloat = 14
    var badgeX: CGFloat = 10
    var badgeYOffset: CGFloat = 1
    var badgeHeight: CGFloat = 14
    var draftBadgeWidth: CGFloat = 34
    var submittedBadgeWidth: CGFloat = 46
    var timeGap: CGFloat = 8
    var timeWidth: CGFloat = 74
    var timeHeight: CGFloat = 14
    var deleteTrailing: CGFloat = 26
    var smallButtonY: CGFloat = 0
    var smallButtonSize: CGFloat = 16
    var rowActionWidth: CGFloat = 32
    var rowActionGap: CGFloat = 4
    var titleGap: CGFloat = 6
    var titleMargin: CGFloat = 12
    var previewX: CGFloat = 10
    var previewY: CGFloat = 8
    var previewHeight: CGFloat = 15
    var expandedX: CGFloat = 10
    var expandedY: CGFloat = 28
    var expandedBottomPad: CGFloat = 14
    var textInsetWidth: CGFloat = 24
    var panelOriginMargin: CGFloat = 8

    init(
        id: String, name: String, summary: String, baseID: String, isBuiltin: Bool,
        contentInsetX: CGFloat = 12, contentTopGap: CGFloat = 14, barHeight: CGFloat = 26,
        barInsetX: CGFloat = 10, controlGap: CGFloat = 5,
        showHint: Bool = true, showHistoryButton: Bool = true, showResizeGrip: Bool = true,
        textInsetX: CGFloat = 5, textInsetY: CGFloat = 5,
        lineFragmentPadding: CGFloat = 5, lineHeightMultiple: CGFloat = 1.0,
        borderWidth: CGFloat = 1.0, hasShadow: Bool = true,
        gripSide: CGFloat = 14, gripTrailing: CGFloat = 6, gripYOffset: CGFloat = 1,
        buttonWidth: CGFloat = 58, buttonHeight: CGFloat = 18, buttonY: CGFloat = 5,
        buttonGripGap: CGFloat = 6, historyY: CGFloat = 6, historyWidth: CGFloat = 30,
        historyHeight: CGFloat = 14, hintY: CGFloat = 8, hintHeight: CGFloat = 14,
        hintRightGap: CGFloat = 6, scrollMinHeight: CGFloat = 14,
        closeSide: CGFloat = 16, closeMargin: CGFloat = 5,
        panelWidth: CGFloat = 460, panelHeightRatio: CGFloat = 1.15,
        panelHeightMin: CGFloat = 300, panelVerticalMargin: CGFloat = 40,
        scrollX: CGFloat = 8, scrollY: CGFloat = 30, scrollBottomGap: CGFloat = 6,
        headerHeight: CGFloat = 56, headerTitleX: CGFloat = 14,
        headerTitleWidth: CGFloat = 90, headerTitleHeight: CGFloat = 18,
        headerTitleYInset: CGFloat = 28, toastX: CGFloat = 108,
        toastYInset: CGFloat = 26, toastWidthInset: CGFloat = 188, toastHeight: CGFloat = 14,
        closeTrailing: CGFloat = 32, closeButtonWidth: CGFloat = 20,
        clearTrailing: CGFloat = 96, clearButtonWidth: CGFloat = 60,
        headerButtonHeight: CGFloat = 18, segmentedX: CGFloat = 14,
        segmentedYInset: CGFloat = 54, segmentedWidth: CGFloat = 130,
        segmentedHeight: CGFloat = 22, countX: CGFloat = 152,
        countYInset: CGFloat = 50, countWidth: CGFloat = 84, countHeight: CGFloat = 14,
        searchX: CGFloat = 242, searchTrailing: CGFloat = 14, searchHeight: CGFloat = 22,
        rowCollapsedHeight: CGFloat = 56, rowExpandedExtraHeight: CGFloat = 230,
        rowSpacing: CGFloat = 6, rowX: CGFloat = 2, rowYOffset: CGFloat = 3,
        rowWidthInset: CGFloat = 4, rowListPad: CGFloat = 4, rowHeaderTopInset: CGFloat = 22,
        rowLineHeight: CGFloat = 14, badgeX: CGFloat = 10, badgeYOffset: CGFloat = 1,
        badgeHeight: CGFloat = 14, draftBadgeWidth: CGFloat = 34,
        submittedBadgeWidth: CGFloat = 46, timeGap: CGFloat = 8, timeWidth: CGFloat = 74,
        timeHeight: CGFloat = 14, deleteTrailing: CGFloat = 26, smallButtonY: CGFloat = 0,
        smallButtonSize: CGFloat = 16, rowActionWidth: CGFloat = 32,
        rowActionGap: CGFloat = 4, titleGap: CGFloat = 6,
        titleMargin: CGFloat = 12, previewX: CGFloat = 10, previewY: CGFloat = 8,
        previewHeight: CGFloat = 15, expandedX: CGFloat = 10, expandedY: CGFloat = 28,
        expandedBottomPad: CGFloat = 14, textInsetWidth: CGFloat = 24,
        panelOriginMargin: CGFloat = 8
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.baseID = baseID
        self.isBuiltin = isBuiltin
        self.contentInsetX = contentInsetX
        self.contentTopGap = contentTopGap
        self.barHeight = barHeight
        self.barInsetX = barInsetX
        self.controlGap = controlGap
        self.showHint = showHint
        self.showHistoryButton = showHistoryButton
        self.showResizeGrip = showResizeGrip
        self.textInsetX = textInsetX
        self.textInsetY = textInsetY
        self.lineFragmentPadding = lineFragmentPadding
        self.lineHeightMultiple = lineHeightMultiple
        self.borderWidth = borderWidth
        self.hasShadow = hasShadow
        self.gripSide = gripSide
        self.gripTrailing = gripTrailing
        self.gripYOffset = gripYOffset
        self.buttonWidth = buttonWidth
        self.buttonHeight = buttonHeight
        self.buttonY = buttonY
        self.buttonGripGap = buttonGripGap
        self.historyY = historyY
        self.historyWidth = historyWidth
        self.historyHeight = historyHeight
        self.hintY = hintY
        self.hintHeight = hintHeight
        self.hintRightGap = hintRightGap
        self.scrollMinHeight = scrollMinHeight
        self.closeSide = closeSide
        self.closeMargin = closeMargin
        self.panelWidth = panelWidth
        self.panelHeightRatio = panelHeightRatio
        self.panelHeightMin = panelHeightMin
        self.panelVerticalMargin = panelVerticalMargin
        self.scrollX = scrollX
        self.scrollY = scrollY
        self.scrollBottomGap = scrollBottomGap
        self.headerHeight = headerHeight
        self.headerTitleX = headerTitleX
        self.headerTitleWidth = headerTitleWidth
        self.headerTitleHeight = headerTitleHeight
        self.headerTitleYInset = headerTitleYInset
        self.toastX = toastX
        self.toastYInset = toastYInset
        self.toastWidthInset = toastWidthInset
        self.toastHeight = toastHeight
        self.closeTrailing = closeTrailing
        self.closeButtonWidth = closeButtonWidth
        self.clearTrailing = clearTrailing
        self.clearButtonWidth = clearButtonWidth
        self.headerButtonHeight = headerButtonHeight
        self.segmentedX = segmentedX
        self.segmentedYInset = segmentedYInset
        self.segmentedWidth = segmentedWidth
        self.segmentedHeight = segmentedHeight
        self.countX = countX
        self.countYInset = countYInset
        self.countWidth = countWidth
        self.countHeight = countHeight
        self.searchX = searchX
        self.searchTrailing = searchTrailing
        self.searchHeight = searchHeight
        self.rowCollapsedHeight = rowCollapsedHeight
        self.rowExpandedExtraHeight = rowExpandedExtraHeight
        self.rowSpacing = rowSpacing
        self.rowX = rowX
        self.rowYOffset = rowYOffset
        self.rowWidthInset = rowWidthInset
        self.rowListPad = rowListPad
        self.rowHeaderTopInset = rowHeaderTopInset
        self.rowLineHeight = rowLineHeight
        self.badgeX = badgeX
        self.badgeYOffset = badgeYOffset
        self.badgeHeight = badgeHeight
        self.draftBadgeWidth = draftBadgeWidth
        self.submittedBadgeWidth = submittedBadgeWidth
        self.timeGap = timeGap
        self.timeWidth = timeWidth
        self.timeHeight = timeHeight
        self.deleteTrailing = deleteTrailing
        self.smallButtonY = smallButtonY
        self.smallButtonSize = smallButtonSize
        self.rowActionWidth = rowActionWidth
        self.rowActionGap = rowActionGap
        self.titleGap = titleGap
        self.titleMargin = titleMargin
        self.previewX = previewX
        self.previewY = previewY
        self.previewHeight = previewHeight
        self.expandedX = expandedX
        self.expandedY = expandedY
        self.expandedBottomPad = expandedBottomPad
        self.textInsetWidth = textInsetWidth
        self.panelOriginMargin = panelOriginMargin
    }

    /// 默认样式（standard）= 旧版式数值：layout 无参入口与解析兜底共用。
    /// 放在值类型上而非目录里——`InputBubbleLayout` 是非隔离 enum，
    /// 引用 @MainActor 目录属性会触发 Swift 6 隔离警告（CI 门禁零警告）。
    static let standard = InputBubbleStyleSpec(
        id: "standard", name: "标准",
        summary: "现行版式：12px 左右留白、26px 底栏、提示与历史钮齐备",
        baseID: "standard", isBuiltin: true
    )

    // 合法域（设置页/解析共用同一事实源）
    static let contentInsetXClamp: ClosedRange<CGFloat> = 0...40
    static let contentTopGapClamp: ClosedRange<CGFloat> = 0...40
    static let barHeightClamp: ClosedRange<CGFloat> = 18...44
    static let barInsetXClamp: ClosedRange<CGFloat> = 0...30
    static let controlGapClamp: ClosedRange<CGFloat> = 0...20
    static let textInsetClamp: ClosedRange<CGFloat> = 0...20
    static let lineFragmentPaddingClamp: ClosedRange<CGFloat> = 0...20
    static let lineHeightMultipleClamp: ClosedRange<CGFloat> = 0.8...2.0
    static let borderWidthClamp: ClosedRange<CGFloat> = 0...4
    static let geometryClamp: ClosedRange<CGFloat> = 0...120
    static let badgeWidthClamp: ClosedRange<CGFloat> = 16...80
    static let rowHeightClamp: ClosedRange<CGFloat> = 24...120
    static let expandedRowExtraClamp: ClosedRange<CGFloat> = 80...400
    static let panelWidthClamp: ClosedRange<CGFloat> = 240...720
    static let panelHeightRatioClamp: ClosedRange<CGFloat> = 0.6...2.0
    static let panelHeightMinClamp: ClosedRange<CGFloat> = 160...500
    static let panelVerticalMarginClamp: ClosedRange<CGFloat> = 0...200
    static let panelOriginMarginClamp: ClosedRange<CGFloat> = 0...40
    static let rowCollapsedClamp: ClosedRange<CGFloat> = 24...120
    static let rowExpandedClamp: ClosedRange<CGFloat> = 80...400
    static let rowSpacingClamp: ClosedRange<CGFloat> = 0...20
    static let rowInsetClamp: ClosedRange<CGFloat> = 0...12
    static let rowYOffsetClamp: ClosedRange<CGFloat> = 0...12
    static let controlWidthClamp: ClosedRange<CGFloat> = 8...100
    static let controlHeightClamp: ClosedRange<CGFloat> = 8...40
    static let hintWidthClamp: ClosedRange<CGFloat> = 4...60
    static let buttonHeightClamp: ClosedRange<CGFloat> = 8...36
    static let smallButtonSizeClamp: ClosedRange<CGFloat> = 8...40
    static let buttonWidthClamp: ClosedRange<CGFloat> = 24...120
    static let scrollMinHeightClamp: ClosedRange<CGFloat> = 4...60
    static let gripSideClamp: ClosedRange<CGFloat> = 6...40
    static let closeSideClamp: ClosedRange<CGFloat> = 8...40
    static let closeMarginClamp: ClosedRange<CGFloat> = 0...40
    static let gripTrailingClamp: ClosedRange<CGFloat> = 0...40
    static let gapClamp: ClosedRange<CGFloat> = 0...40
    static let xInsetClamp: ClosedRange<CGFloat> = 0...60
    static let trailingClamp: ClosedRange<CGFloat> = 0...160
    static let toastWidthInsetClamp: ClosedRange<CGFloat> = 80...400
    static let segmentedWidthClamp: ClosedRange<CGFloat> = 60...300
    static let countWidthClamp: ClosedRange<CGFloat> = 20...160
    static let titleWidthClamp: ClosedRange<CGFloat> = 30...240
    static let timeWidthClamp: ClosedRange<CGFloat> = 30...160
    static let rowActionWidthClamp: ClosedRange<CGFloat> = 12...80
    static let textInsetWidthClamp: ClosedRange<CGFloat> = 0...80
    static let expandedBottomPadClamp: ClosedRange<CGFloat> = 0...80
    static let headerTopInsetClamp: ClosedRange<CGFloat> = 8...48

    /// 历史行总高（收起态 + 展开附加高）。
    func rowHeight(isExpanded: Bool) -> CGFloat {
        rowCollapsedHeight + (isExpanded ? rowExpandedExtraHeight : 0)
    }

    /// 历史行底栏按钮 y（收起态为 0，展开态随 header 偏移）。
    func rowHeaderY(rowHeight: CGFloat) -> CGFloat {
        rowHeight - rowHeaderTopInset
    }

    /// 是否注入行距（1.0 = 系统默认，不建段落样式对象）。纯值判定，薄映射共用。
    var needsLineHeightOverride: Bool {
        abs(lineHeightMultiple - 1.0) > 1e-6
    }

    #if canImport(AppKit)
    /// 文本容器使用的段落样式（行距倍数；1.0 = 系统默认，不建对象）
    func paragraphStyle() -> NSParagraphStyle? {
        guard needsLineHeightOverride else { return nil }
        let style = NSMutableParagraphStyle()
        style.lineHeightMultiple = lineHeightMultiple
        return style
    }

    /// 把行距叠加到既有段落样式上（不整体替换——保住 AppKit 文本系统的其它默认项）。
    /// nil = 不注入（1.0 时长 1 的倍率在 NSTextView 上视觉等价默认）。
    func lineHeightOverride(basedOn base: NSParagraphStyle?) -> NSParagraphStyle? {
        guard needsLineHeightOverride else { return nil }
        let origin = base ?? NSParagraphStyle.default
        let merged = (origin.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
        merged.lineHeightMultiple = lineHeightMultiple
        return merged
    }
    #endif
}

// MARK: - 文件模型（JSON 形态，全部字段可缺省）

/// 用户样式 JSON 的单条（除 id 外全部可缺省 = 从 parent 继承）。
/// 可选属性由合成 Codable 自动 decodeIfPresent（缺键不报错），多写未知键忽略。
struct BubbleStyleDocument: Codable, Equatable, Sendable {
    var id: String? = nil
    var name: String? = nil
    var summary: String? = nil
    /// 继承基底：内置样式 id 或另一条用户样式 id；缺省 standard。
    var parent: String? = nil
    /// —— T3 可传播框架扩展 ——
    /// 文档版本（缺省 1；非 1 告警并按当前格式解析）
    var version: Int? = nil
    /// 多 parent 回退链（parent 优先，parents 顺延；全部不可用回落 standard）
    var parents: [String]? = nil
    var contentInsetX: Double? = nil
    var contentTopGap: Double? = nil
    var barHeight: Double? = nil
    var barInsetX: Double? = nil
    var controlGap: Double? = nil
    var showHint: Bool? = nil
    var showHistoryButton: Bool? = nil
    var showResizeGrip: Bool? = nil
    var textInsetX: Double? = nil
    var textInsetY: Double? = nil
    var lineFragmentPadding: Double? = nil
    var lineHeightMultiple: Double? = nil
    var borderWidth: Double? = nil
    var hasShadow: Bool? = nil
    var gripSide: Double? = nil
    var gripTrailing: Double? = nil
    var gripYOffset: Double? = nil
    var buttonWidth: Double? = nil
    var buttonHeight: Double? = nil
    var buttonY: Double? = nil
    var buttonGripGap: Double? = nil
    var historyY: Double? = nil
    var historyWidth: Double? = nil
    var historyHeight: Double? = nil
    var hintY: Double? = nil
    var hintHeight: Double? = nil
    var hintRightGap: Double? = nil
    var scrollMinHeight: Double? = nil
    var closeSide: Double? = nil
    var closeMargin: Double? = nil
    var panelWidth: Double? = nil
    var panelHeightRatio: Double? = nil
    var panelHeightMin: Double? = nil
    var panelVerticalMargin: Double? = nil
    var scrollX: Double? = nil
    var scrollY: Double? = nil
    var scrollBottomGap: Double? = nil
    var headerHeight: Double? = nil
    var headerTitleX: Double? = nil
    var headerTitleWidth: Double? = nil
    var headerTitleHeight: Double? = nil
    var headerTitleYInset: Double? = nil
    var toastX: Double? = nil
    var toastYInset: Double? = nil
    var toastWidthInset: Double? = nil
    var toastHeight: Double? = nil
    var closeTrailing: Double? = nil
    var closeButtonWidth: Double? = nil
    var clearTrailing: Double? = nil
    var clearButtonWidth: Double? = nil
    var headerButtonHeight: Double? = nil
    var segmentedX: Double? = nil
    var segmentedYInset: Double? = nil
    var segmentedWidth: Double? = nil
    var segmentedHeight: Double? = nil
    var countX: Double? = nil
    var countYInset: Double? = nil
    var countWidth: Double? = nil
    var countHeight: Double? = nil
    var searchX: Double? = nil
    var searchTrailing: Double? = nil
    var searchHeight: Double? = nil
    var rowCollapsedHeight: Double? = nil
    var rowExpandedExtraHeight: Double? = nil
    var rowSpacing: Double? = nil
    var rowX: Double? = nil
    var rowYOffset: Double? = nil
    var rowWidthInset: Double? = nil
    var rowListPad: Double? = nil
    var rowHeaderTopInset: Double? = nil
    var rowLineHeight: Double? = nil
    var badgeX: Double? = nil
    var badgeYOffset: Double? = nil
    var badgeHeight: Double? = nil
    var draftBadgeWidth: Double? = nil
    var submittedBadgeWidth: Double? = nil
    var timeGap: Double? = nil
    var timeWidth: Double? = nil
    var timeHeight: Double? = nil
    var deleteTrailing: Double? = nil
    var smallButtonY: Double? = nil
    var smallButtonSize: Double? = nil
    var rowActionWidth: Double? = nil
    var rowActionGap: Double? = nil
    var titleGap: Double? = nil
    var titleMargin: Double? = nil
    var previewX: Double? = nil
    var previewY: Double? = nil
    var previewHeight: Double? = nil
    var expandedX: Double? = nil
    var expandedY: Double? = nil
    var expandedBottomPad: Double? = nil
    var textInsetWidth: Double? = nil
    var panelOriginMargin: Double? = nil

    init() {}
}

// MARK: - 样式解析（纯函数）
// 注：`InputBubbleLayout`（InputBubbleLogic.swift）是非隔离 enum，布局只认本类型的
// 纯值与 `InputBubbleStyleSpec.standard`；@MainActor 的 InputBubbleStyleCatalog
// 只供主线程侧（视图/设置页/Agent 通道）解析生效样式，不在布局函数里引用。

enum InputBubbleStyleResolver {

    /// 把一份 JSON 文档合并到 parent 规格上。规则：逐字段覆盖；数值越界夹取并
    /// 记告警；未知 parent 由调用方兜底。
    static func merge(
        document: BubbleStyleDocument,
        parent: InputBubbleStyleSpec,
        id: String,
        warnings: inout [String]
    ) -> InputBubbleStyleSpec {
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

        let name = nonEmpty(document.name) ?? id
        let summary = document.summary ?? parent.summary

        return InputBubbleStyleSpec(
            id: id,
            name: name,
            summary: summary,
            baseID: parent.id,
            isBuiltin: false,
            contentInsetX: clamped(document.contentInsetX, parent.contentInsetX,
                                   InputBubbleStyleSpec.contentInsetXClamp, "contentInsetX"),
            contentTopGap: clamped(document.contentTopGap, parent.contentTopGap,
                                   InputBubbleStyleSpec.contentTopGapClamp, "contentTopGap"),
            barHeight: clamped(document.barHeight, parent.barHeight,
                               InputBubbleStyleSpec.barHeightClamp, "barHeight"),
            barInsetX: clamped(document.barInsetX, parent.barInsetX,
                               InputBubbleStyleSpec.barInsetXClamp, "barInsetX"),
            controlGap: clamped(document.controlGap, parent.controlGap,
                                InputBubbleStyleSpec.controlGapClamp, "controlGap"),
            showHint: document.showHint ?? parent.showHint,
            showHistoryButton: document.showHistoryButton ?? parent.showHistoryButton,
            showResizeGrip: document.showResizeGrip ?? parent.showResizeGrip,
            textInsetX: clamped(document.textInsetX, parent.textInsetX,
                                InputBubbleStyleSpec.textInsetClamp, "textInsetX"),
            textInsetY: clamped(document.textInsetY, parent.textInsetY,
                                InputBubbleStyleSpec.textInsetClamp, "textInsetY"),
            lineFragmentPadding: clamped(document.lineFragmentPadding, parent.lineFragmentPadding,
                                         InputBubbleStyleSpec.lineFragmentPaddingClamp, "lineFragmentPadding"),
            lineHeightMultiple: clamped(document.lineHeightMultiple, parent.lineHeightMultiple,
                                        InputBubbleStyleSpec.lineHeightMultipleClamp, "lineHeightMultiple"),
            borderWidth: clamped(document.borderWidth, parent.borderWidth,
                                 InputBubbleStyleSpec.borderWidthClamp, "borderWidth"),
            hasShadow: document.hasShadow ?? parent.hasShadow,
            gripSide: clamped(document.gripSide, parent.gripSide,
                                        InputBubbleStyleSpec.gripSideClamp, "gripSide"),
            gripTrailing: clamped(document.gripTrailing, parent.gripTrailing,
                                        InputBubbleStyleSpec.gripTrailingClamp, "gripTrailing"),
            gripYOffset: clamped(document.gripYOffset, parent.gripYOffset,
                                        InputBubbleStyleSpec.gapClamp, "gripYOffset"),
            buttonWidth: clamped(document.buttonWidth, parent.buttonWidth,
                                        InputBubbleStyleSpec.buttonWidthClamp, "buttonWidth"),
            buttonHeight: clamped(document.buttonHeight, parent.buttonHeight,
                                        InputBubbleStyleSpec.buttonHeightClamp, "buttonHeight"),
            buttonY: clamped(document.buttonY, parent.buttonY,
                                        InputBubbleStyleSpec.gapClamp, "buttonY"),
            buttonGripGap: clamped(document.buttonGripGap, parent.buttonGripGap,
                                        InputBubbleStyleSpec.gapClamp, "buttonGripGap"),
            historyY: clamped(document.historyY, parent.historyY,
                                        InputBubbleStyleSpec.gapClamp, "historyY"),
            historyWidth: clamped(document.historyWidth, parent.historyWidth,
                                        InputBubbleStyleSpec.controlWidthClamp, "historyWidth"),
            historyHeight: clamped(document.historyHeight, parent.historyHeight,
                                        InputBubbleStyleSpec.controlHeightClamp, "historyHeight"),
            hintY: clamped(document.hintY, parent.hintY,
                                        InputBubbleStyleSpec.gapClamp, "hintY"),
            hintHeight: clamped(document.hintHeight, parent.hintHeight,
                                        InputBubbleStyleSpec.controlHeightClamp, "hintHeight"),
            hintRightGap: clamped(document.hintRightGap, parent.hintRightGap,
                                        InputBubbleStyleSpec.gapClamp, "hintRightGap"),
            scrollMinHeight: clamped(document.scrollMinHeight, parent.scrollMinHeight,
                                        InputBubbleStyleSpec.scrollMinHeightClamp, "scrollMinHeight"),
            closeSide: clamped(document.closeSide, parent.closeSide,
                                        InputBubbleStyleSpec.closeSideClamp, "closeSide"),
            closeMargin: clamped(document.closeMargin, parent.closeMargin,
                                        InputBubbleStyleSpec.closeMarginClamp, "closeMargin"),
            panelWidth: clamped(document.panelWidth, parent.panelWidth,
                                        InputBubbleStyleSpec.panelWidthClamp, "panelWidth"),
            panelHeightRatio: clamped(document.panelHeightRatio, parent.panelHeightRatio,
                                        InputBubbleStyleSpec.panelHeightRatioClamp, "panelHeightRatio"),
            panelHeightMin: clamped(document.panelHeightMin, parent.panelHeightMin,
                                        InputBubbleStyleSpec.panelHeightMinClamp, "panelHeightMin"),
            panelVerticalMargin: clamped(document.panelVerticalMargin, parent.panelVerticalMargin,
                                        InputBubbleStyleSpec.panelVerticalMarginClamp, "panelVerticalMargin"),
            scrollX: clamped(document.scrollX, parent.scrollX,
                                        InputBubbleStyleSpec.xInsetClamp, "scrollX"),
            scrollY: clamped(document.scrollY, parent.scrollY,
                                        InputBubbleStyleSpec.gapClamp, "scrollY"),
            scrollBottomGap: clamped(document.scrollBottomGap, parent.scrollBottomGap,
                                        InputBubbleStyleSpec.gapClamp, "scrollBottomGap"),
            headerHeight: clamped(document.headerHeight, parent.headerHeight,
                                        InputBubbleStyleSpec.geometryClamp, "headerHeight"),
            headerTitleX: clamped(document.headerTitleX, parent.headerTitleX,
                                        InputBubbleStyleSpec.xInsetClamp, "headerTitleX"),
            headerTitleWidth: clamped(document.headerTitleWidth, parent.headerTitleWidth,
                                        InputBubbleStyleSpec.titleWidthClamp, "headerTitleWidth"),
            headerTitleHeight: clamped(document.headerTitleHeight, parent.headerTitleHeight,
                                        InputBubbleStyleSpec.controlHeightClamp, "headerTitleHeight"),
            headerTitleYInset: clamped(document.headerTitleYInset, parent.headerTitleYInset,
                                        InputBubbleStyleSpec.gapClamp, "headerTitleYInset"),
            toastX: clamped(document.toastX, parent.toastX,
                                        InputBubbleStyleSpec.xInsetClamp, "toastX"),
            toastYInset: clamped(document.toastYInset, parent.toastYInset,
                                        InputBubbleStyleSpec.gapClamp, "toastYInset"),
            toastWidthInset: clamped(document.toastWidthInset, parent.toastWidthInset,
                                        InputBubbleStyleSpec.toastWidthInsetClamp, "toastWidthInset"),
            toastHeight: clamped(document.toastHeight, parent.toastHeight,
                                        InputBubbleStyleSpec.controlHeightClamp, "toastHeight"),
            closeTrailing: clamped(document.closeTrailing, parent.closeTrailing,
                                        InputBubbleStyleSpec.trailingClamp, "closeTrailing"),
            closeButtonWidth: clamped(document.closeButtonWidth, parent.closeButtonWidth,
                                        InputBubbleStyleSpec.controlWidthClamp, "closeButtonWidth"),
            clearTrailing: clamped(document.clearTrailing, parent.clearTrailing,
                                        InputBubbleStyleSpec.trailingClamp, "clearTrailing"),
            clearButtonWidth: clamped(document.clearButtonWidth, parent.clearButtonWidth,
                                        InputBubbleStyleSpec.controlWidthClamp, "clearButtonWidth"),
            headerButtonHeight: clamped(document.headerButtonHeight, parent.headerButtonHeight,
                                        InputBubbleStyleSpec.controlHeightClamp, "headerButtonHeight"),
            segmentedX: clamped(document.segmentedX, parent.segmentedX,
                                        InputBubbleStyleSpec.xInsetClamp, "segmentedX"),
            segmentedYInset: clamped(document.segmentedYInset, parent.segmentedYInset,
                                        InputBubbleStyleSpec.gapClamp, "segmentedYInset"),
            segmentedWidth: clamped(document.segmentedWidth, parent.segmentedWidth,
                                        InputBubbleStyleSpec.segmentedWidthClamp, "segmentedWidth"),
            segmentedHeight: clamped(document.segmentedHeight, parent.segmentedHeight,
                                        InputBubbleStyleSpec.controlHeightClamp, "segmentedHeight"),
            countX: clamped(document.countX, parent.countX,
                                        InputBubbleStyleSpec.xInsetClamp, "countX"),
            countYInset: clamped(document.countYInset, parent.countYInset,
                                        InputBubbleStyleSpec.gapClamp, "countYInset"),
            countWidth: clamped(document.countWidth, parent.countWidth,
                                        InputBubbleStyleSpec.countWidthClamp, "countWidth"),
            countHeight: clamped(document.countHeight, parent.countHeight,
                                        InputBubbleStyleSpec.controlHeightClamp, "countHeight"),
            searchX: clamped(document.searchX, parent.searchX,
                                        InputBubbleStyleSpec.xInsetClamp, "searchX"),
            searchTrailing: clamped(document.searchTrailing, parent.searchTrailing,
                                        InputBubbleStyleSpec.trailingClamp, "searchTrailing"),
            searchHeight: clamped(document.searchHeight, parent.searchHeight,
                                        InputBubbleStyleSpec.controlHeightClamp, "searchHeight"),
            rowCollapsedHeight: clamped(document.rowCollapsedHeight, parent.rowCollapsedHeight,
                                        InputBubbleStyleSpec.rowCollapsedClamp, "rowCollapsedHeight"),
            rowExpandedExtraHeight: clamped(document.rowExpandedExtraHeight, parent.rowExpandedExtraHeight,
                                        InputBubbleStyleSpec.rowExpandedClamp, "rowExpandedExtraHeight"),
            rowSpacing: clamped(document.rowSpacing, parent.rowSpacing,
                                        InputBubbleStyleSpec.rowSpacingClamp, "rowSpacing"),
            rowX: clamped(document.rowX, parent.rowX,
                                        InputBubbleStyleSpec.rowInsetClamp, "rowX"),
            rowYOffset: clamped(document.rowYOffset, parent.rowYOffset,
                                        InputBubbleStyleSpec.rowYOffsetClamp, "rowYOffset"),
            rowWidthInset: clamped(document.rowWidthInset, parent.rowWidthInset,
                                        InputBubbleStyleSpec.rowInsetClamp, "rowWidthInset"),
            rowListPad: clamped(document.rowListPad, parent.rowListPad,
                                        InputBubbleStyleSpec.rowInsetClamp, "rowListPad"),
            rowHeaderTopInset: clamped(document.rowHeaderTopInset, parent.rowHeaderTopInset,
                                        InputBubbleStyleSpec.headerTopInsetClamp, "rowHeaderTopInset"),
            rowLineHeight: clamped(document.rowLineHeight, parent.rowLineHeight,
                                        InputBubbleStyleSpec.controlHeightClamp, "rowLineHeight"),
            badgeX: clamped(document.badgeX, parent.badgeX,
                                        InputBubbleStyleSpec.xInsetClamp, "badgeX"),
            badgeYOffset: clamped(document.badgeYOffset, parent.badgeYOffset,
                                        InputBubbleStyleSpec.gapClamp, "badgeYOffset"),
            badgeHeight: clamped(document.badgeHeight, parent.badgeHeight,
                                        InputBubbleStyleSpec.controlHeightClamp, "badgeHeight"),
            draftBadgeWidth: clamped(document.draftBadgeWidth, parent.draftBadgeWidth,
                                        InputBubbleStyleSpec.badgeWidthClamp, "draftBadgeWidth"),
            submittedBadgeWidth: clamped(document.submittedBadgeWidth, parent.submittedBadgeWidth,
                                        InputBubbleStyleSpec.badgeWidthClamp, "submittedBadgeWidth"),
            timeGap: clamped(document.timeGap, parent.timeGap,
                                        InputBubbleStyleSpec.gapClamp, "timeGap"),
            timeWidth: clamped(document.timeWidth, parent.timeWidth,
                                        InputBubbleStyleSpec.timeWidthClamp, "timeWidth"),
            timeHeight: clamped(document.timeHeight, parent.timeHeight,
                                        InputBubbleStyleSpec.controlHeightClamp, "timeHeight"),
            deleteTrailing: clamped(document.deleteTrailing, parent.deleteTrailing,
                                        InputBubbleStyleSpec.trailingClamp, "deleteTrailing"),
            smallButtonY: clamped(document.smallButtonY, parent.smallButtonY,
                                        InputBubbleStyleSpec.gapClamp, "smallButtonY"),
            smallButtonSize: clamped(document.smallButtonSize, parent.smallButtonSize,
                                        InputBubbleStyleSpec.smallButtonSizeClamp, "smallButtonSize"),
            rowActionWidth: clamped(document.rowActionWidth, parent.rowActionWidth,
                                        InputBubbleStyleSpec.rowActionWidthClamp, "rowActionWidth"),
            rowActionGap: clamped(document.rowActionGap, parent.rowActionGap,
                                        InputBubbleStyleSpec.gapClamp, "rowActionGap"),
            titleGap: clamped(document.titleGap, parent.titleGap,
                                        InputBubbleStyleSpec.gapClamp, "titleGap"),
            titleMargin: clamped(document.titleMargin, parent.titleMargin,
                                        InputBubbleStyleSpec.gapClamp, "titleMargin"),
            previewX: clamped(document.previewX, parent.previewX,
                                        InputBubbleStyleSpec.xInsetClamp, "previewX"),
            previewY: clamped(document.previewY, parent.previewY,
                                        InputBubbleStyleSpec.gapClamp, "previewY"),
            previewHeight: clamped(document.previewHeight, parent.previewHeight,
                                        InputBubbleStyleSpec.controlHeightClamp, "previewHeight"),
            expandedX: clamped(document.expandedX, parent.expandedX,
                                        InputBubbleStyleSpec.xInsetClamp, "expandedX"),
            expandedY: clamped(document.expandedY, parent.expandedY,
                                        InputBubbleStyleSpec.gapClamp, "expandedY"),
            expandedBottomPad: clamped(document.expandedBottomPad, parent.expandedBottomPad,
                                        InputBubbleStyleSpec.expandedBottomPadClamp, "expandedBottomPad"),
            textInsetWidth: clamped(document.textInsetWidth, parent.textInsetWidth,
                                        InputBubbleStyleSpec.textInsetWidthClamp, "textInsetWidth"),
            panelOriginMargin: clamped(document.panelOriginMargin, parent.panelOriginMargin,
                                        InputBubbleStyleSpec.panelOriginMarginClamp, "panelOriginMargin")
        )
    }

    static let contentInsetXClamp = InputBubbleStyleSpec.contentInsetXClamp
    static let contentTopGapClamp = InputBubbleStyleSpec.contentTopGapClamp
    static let barHeightClamp = InputBubbleStyleSpec.barHeightClamp
    static let barInsetXClamp = InputBubbleStyleSpec.barInsetXClamp
    static let controlGapClamp = InputBubbleStyleSpec.controlGapClamp
    static let textInsetClamp = InputBubbleStyleSpec.textInsetClamp
    static let lineFragmentPaddingClamp = InputBubbleStyleSpec.lineFragmentPaddingClamp
    static let lineHeightMultipleClamp = InputBubbleStyleSpec.lineHeightMultipleClamp
    static let borderWidthClamp = InputBubbleStyleSpec.borderWidthClamp
    static let gripSideClamp = InputBubbleStyleSpec.gripSideClamp
    static let gripTrailingClamp = InputBubbleStyleSpec.gripTrailingClamp
    static let gapClamp = InputBubbleStyleSpec.gapClamp
    static let buttonWidthClamp = InputBubbleStyleSpec.buttonWidthClamp
    static let buttonHeightClamp = InputBubbleStyleSpec.buttonHeightClamp
    static let controlWidthClamp = InputBubbleStyleSpec.controlWidthClamp
    static let controlHeightClamp = InputBubbleStyleSpec.controlHeightClamp
    static let scrollMinHeightClamp = InputBubbleStyleSpec.scrollMinHeightClamp
    static let closeSideClamp = InputBubbleStyleSpec.closeSideClamp
    static let closeMarginClamp = InputBubbleStyleSpec.closeMarginClamp
    static let panelWidthClamp = InputBubbleStyleSpec.panelWidthClamp
    static let panelHeightRatioClamp = InputBubbleStyleSpec.panelHeightRatioClamp
    static let panelHeightMinClamp = InputBubbleStyleSpec.panelHeightMinClamp
    static let panelVerticalMarginClamp = InputBubbleStyleSpec.panelVerticalMarginClamp
    static let xInsetClamp = InputBubbleStyleSpec.xInsetClamp
    static let geometryClamp = InputBubbleStyleSpec.geometryClamp
    static let titleWidthClamp = InputBubbleStyleSpec.titleWidthClamp
    static let toastWidthInsetClamp = InputBubbleStyleSpec.toastWidthInsetClamp
    static let trailingClamp = InputBubbleStyleSpec.trailingClamp
    static let segmentedWidthClamp = InputBubbleStyleSpec.segmentedWidthClamp
    static let countWidthClamp = InputBubbleStyleSpec.countWidthClamp
    static let rowCollapsedClamp = InputBubbleStyleSpec.rowCollapsedClamp
    static let rowExpandedClamp = InputBubbleStyleSpec.rowExpandedClamp
    static let rowSpacingClamp = InputBubbleStyleSpec.rowSpacingClamp
    static let rowInsetClamp = InputBubbleStyleSpec.rowInsetClamp
    static let rowYOffsetClamp = InputBubbleStyleSpec.rowYOffsetClamp
    static let headerTopInsetClamp = InputBubbleStyleSpec.headerTopInsetClamp
    static let badgeWidthClamp = InputBubbleStyleSpec.badgeWidthClamp
    static let timeWidthClamp = InputBubbleStyleSpec.timeWidthClamp
    static let smallButtonSizeClamp = InputBubbleStyleSpec.smallButtonSizeClamp
    static let rowActionWidthClamp = InputBubbleStyleSpec.rowActionWidthClamp
    static let expandedBottomPadClamp = InputBubbleStyleSpec.expandedBottomPadClamp
    static let textInsetWidthClamp = InputBubbleStyleSpec.textInsetWidthClamp
    static let panelOriginMarginClamp = InputBubbleStyleSpec.panelOriginMarginClamp

    private static func nonEmpty(_ raw: String?) -> String? {
        TextNormalization.nonEmpty(raw)
    }
}
