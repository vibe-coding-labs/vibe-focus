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

    init(
        id: String, name: String, summary: String, baseID: String, isBuiltin: Bool,
        contentInsetX: CGFloat = 12, contentTopGap: CGFloat = 14, barHeight: CGFloat = 26,
        barInsetX: CGFloat = 10, controlGap: CGFloat = 5,
        showHint: Bool = true, showHistoryButton: Bool = true, showResizeGrip: Bool = true,
        textInsetX: CGFloat = 5, textInsetY: CGFloat = 5,
        lineFragmentPadding: CGFloat = 5, lineHeightMultiple: CGFloat = 1.0,
        borderWidth: CGFloat = 1.0, hasShadow: Bool = true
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
            hasShadow: document.hasShadow ?? parent.hasShadow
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

    private static func nonEmpty(_ raw: String?) -> String? {
        TextNormalization.nonEmpty(raw)
    }
}
