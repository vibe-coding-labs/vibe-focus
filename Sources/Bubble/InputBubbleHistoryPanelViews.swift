import AppKit
import Foundation

// MARK: - 输入历史面板 · 视图族（B320 拆分，行为不变）
// HistoryStatusBadge / HistoryMiniButton / HistoryRowView 三类整体逐字搬移自
// InputBubbleHistoryPanel.swift（直测见 RunnerInputBubbleHistoryPanelTests B318）。
// MARK: - 状态徽章（草稿=琥珀 / 已提交=珊瑚）

final class HistoryStatusBadge: NSView {
    var status: InputBubbleHistoryStatus
    /// B385：主题热刷入口（徽章文案字号随主题 meta 角色）
    var themeSpec: InputBubbleThemeSpec?

    func applyTheme(_ theme: InputBubbleThemeSpec) {
        themeSpec = theme
        needsDisplay = true
    }

    init(status: InputBubbleHistoryStatus) {
        self.status = status
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        // B384：徽章色取主题（草稿=draftBadge / 已提交=accent）
        let (resolved, isDark) = resolveBubbleTheme(effectiveAppearance)
        let theme = themeSpec ?? resolved
        let (label, color): (String, NSColor) = status == .draft
            ? ("草稿", theme.draftBadgeColor(dark: isDark))
            : ("已提交", theme.accentColor(dark: isDark))
        let attributes: [NSAttributedString.Key: Any] = [
            .font: theme.font(role: .meta),
            .foregroundColor: color
        ]
        let textSize = (label as NSString).size(withAttributes: attributes)
        let pill = NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        color.withAlphaComponent(theme.badgeFillAlpha).setFill()
        pill.fill()
        (label as NSString).draw(
            at: NSPoint(x: (bounds.width - textSize.width) / 2, y: (bounds.height - textSize.height) / 2),
            withAttributes: attributes
        )
    }
}

// MARK: - 迷你文字钮（复制 / 填充 / ✕）

final class HistoryMiniButton: NSView {
    // var：清空钮两段确认（B203）需要改标题；draw 每帧读现值
    var title: String
    var onClick: (() -> Void)?
    /// T2：主题热刷（nil = draw 现查）
    var themeSpec: InputBubbleThemeSpec?
    private var isPressed = false

    init(title: String, width: CGFloat, height: CGFloat = 16) {
        self.title = title
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))
    }

    func applyTheme(_ theme: InputBubbleThemeSpec) {
        themeSpec = theme
        needsDisplay = true
    }

    required init?(coder: NSCoder) { nil }

    override var mouseDownCanMoveWindow: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        installPointingHandCursor()
    }

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.pointingHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        let wasPressed = isPressed
        isPressed = false
        needsDisplay = true
        if wasPressed, bounds.contains(convert(event.locationInWindow, from: nil)) {
            onClick?()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        // B384：按下=主题强调色，常态=主题弱化色
        let (resolved, isDark) = resolveBubbleTheme(effectiveAppearance)
        let theme = themeSpec ?? resolved
        let color = isPressed ? theme.accentColor(dark: isDark) : theme.dimColor(dark: isDark)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: theme.font(role: .meta),
            .foregroundColor: color
        ]
        let size = (title as NSString).size(withAttributes: attributes)
        (title as NSString).draw(
            at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2),
            withAttributes: attributes
        )
    }
}

// MARK: - 历史行（头部徽章/时间/窗名 + 操作钮 + 预览或展开全文）

final class HistoryRowView: NSView {
    static let collapsedHeight: CGFloat = 56
    static let expandedExtraHeight: CGFloat = 230
    /// T2：版式样式（nil = standard，保持旧默认值逐像素不变）
    var styleSpec: InputBubbleStyleSpec?

    let entry: InputBubbleHistoryEntry
    let isExpanded: Bool
    var onToggleExpand: (() -> Void)?
    var onCopy: (() -> Void)?
    var onFill: (() -> Void)?
    var onDelete: (() -> Void)?

    private let badge = HistoryStatusBadge(status: .draft)  // frame 在 layout 里按状态定
    /// B385：主题热刷（行内三行文本的字号与颜色随主题；nil = 现查）
    var themeSpec: InputBubbleThemeSpec?
    private let timeLabel = NSTextField(labelWithString: "")
    private let titleLabel = NSTextField(labelWithString: "")
    private let previewLabel = NSTextField(labelWithString: "")
    private let copyButton = HistoryMiniButton(title: "复制", width: 32)
    private let fillButton = HistoryMiniButton(title: "填充", width: 32)
    private let deleteButton = HistoryMiniButton(title: "✕", width: 16)
    private var expandedScroll: NSScrollView?

    init(entry: InputBubbleHistoryEntry, isExpanded: Bool, width: CGFloat,
         style: InputBubbleStyleSpec? = nil) {
        self.entry = entry
        self.isExpanded = isExpanded
        self.styleSpec = style
        let activeStyle = style ?? InputBubbleStyleSpec.standard
        let height = Self.height(isExpanded: isExpanded, style: activeStyle)
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))

        badge.status = entry.status
        addSubview(badge)

        let theme = themeSpec ?? InputBubbleThemeCatalog.activeTheme()
        timeLabel.font = theme.font(role: .meta)
        timeLabel.textColor = ThemeColorProvider.make(for: .dim)
        timeLabel.stringValue = Self.timeText(for: entry.at)
        addSubview(timeLabel)

        titleLabel.font = theme.font(role: .meta)
        titleLabel.textColor = ThemeColorProvider.make(for: .dim)
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.stringValue = entry.windowTitle ?? "未知窗口"
        addSubview(titleLabel)

        previewLabel.font = theme.font(role: .preview)
        previewLabel.textColor = ThemeColorProvider.make(for: .text)
        previewLabel.lineBreakMode = .byTruncatingTail
        previewLabel.stringValue = entry.text.replacingOccurrences(of: "\n", with: " ")
        addSubview(previewLabel)

        copyButton.onClick = { [weak self] in self?.onCopy?() }
        fillButton.onClick = { [weak self] in self?.onFill?() }
        deleteButton.onClick = { [weak self] in self?.onDelete?() }
        [copyButton, fillButton, deleteButton].forEach { addSubview($0) }

        if isExpanded {
            let textWidth = max(width - activeStyle.textInsetWidth, 0)
            let scroll = NSScrollView(frame: .zero)
            scroll.hasVerticalScroller = true
            scroll.drawsBackground = false
            scroll.borderType = .lineBorder
            let text = NSTextView(frame: NSRect(x: 0, y: 0, width: textWidth, height: 100))
            text.string = entry.text
            text.font = theme.font(role: .preview)
            text.isEditable = false
            text.drawsBackground = false
            text.textContainer?.widthTracksTextView = true
            text.textContainer?.containerSize = NSSize(width: textWidth, height: .greatestFiniteMagnitude)
            scroll.documentView = text
            expandedScroll = scroll
            addSubview(scroll)
        }
        badge.applyTheme(theme)
        for button in [copyButton, fillButton, deleteButton] { button.applyTheme(theme) }
        layout()
    }

    required init?(coder: NSCoder) { nil }

    /// B385：主题热切换（字号/动态 provider 重建；行底色由 draw 现查）
    func applyTheme(_ theme: InputBubbleThemeSpec) {
        themeSpec = theme
        badge.applyTheme(theme)
        timeLabel.font = theme.font(role: .meta)
        titleLabel.font = theme.font(role: .meta)
        previewLabel.font = theme.font(role: .preview)
        timeLabel.textColor = ThemeColorProvider.make(for: .dim)
        titleLabel.textColor = ThemeColorProvider.make(for: .dim)
        previewLabel.textColor = ThemeColorProvider.make(for: .text)
        (expandedScroll?.documentView as? NSTextView)?.font = theme.font(role: .preview)
        for button in [copyButton, fillButton, deleteButton] { button.applyTheme(theme) }
        needsDisplay = true
    }

    /// T2：样式热刷（几何由 layout 按 style 现算）
    func applyStyle(_ style: InputBubbleStyleSpec) {
        styleSpec = style
        let target = Self.height(isExpanded: isExpanded, style: style)
        if abs(frame.height - target) > 0.5 {
            frame.size.height = target
        }
        if isExpanded {
            let textWidth = max(bounds.width - style.textInsetWidth, 0)
            if let scroll = expandedScroll, let text = scroll.documentView as? NSTextView {
                text.frame.size.width = textWidth
                text.textContainer?.containerSize = NSSize(width: textWidth, height: .greatestFiniteMagnitude)
            }
        }
        needsLayout = true
        layout()
    }

    static func height(isExpanded: Bool) -> CGFloat {
        collapsedHeight + (isExpanded ? expandedExtraHeight : 0)
    }

    static func height(isExpanded: Bool, style: InputBubbleStyleSpec) -> CGFloat {
        style.rowHeight(isExpanded: isExpanded)
    }

    static func timeText(for date: Date, now: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        if Calendar.current.isDate(date, inSameDayAs: now) {
            formatter.dateFormat = "HH:mm"
        } else {
            formatter.dateFormat = "MM-dd HH:mm"
        }
        return formatter.string(from: date)
    }

    override func layout() {
        super.layout()
        let style = styleSpec ?? InputBubbleStyleSpec.standard
        let w = bounds.width
        let headerY = bounds.height - style.rowHeaderTopInset
        let badgeWidth = entry.status == .draft ? style.draftBadgeWidth : style.submittedBadgeWidth
        badge.frame = NSRect(x: style.badgeX, y: headerY + style.badgeYOffset,
                             width: badgeWidth, height: style.badgeHeight)
        timeLabel.frame = NSRect(x: badge.frame.maxX + style.timeGap, y: headerY + style.badgeYOffset,
                                 width: style.timeWidth, height: style.timeHeight)
        deleteButton.frame = NSRect(x: w - style.deleteTrailing, y: headerY,
                                    width: style.smallButtonSize, height: style.smallButtonSize)
        fillButton.frame = NSRect(x: deleteButton.frame.minX - style.rowActionWidth - style.rowActionGap,
                                  y: headerY, width: style.rowActionWidth, height: style.smallButtonSize)
        copyButton.frame = NSRect(x: fillButton.frame.minX - style.rowActionWidth - style.rowActionGap,
                                  y: headerY, width: style.rowActionWidth, height: style.smallButtonSize)
        titleLabel.frame = NSRect(
            x: timeLabel.frame.maxX + style.titleGap, y: headerY + style.badgeYOffset,
            width: max(copyButton.frame.minX - timeLabel.frame.maxX - style.titleMargin, 0),
            height: style.rowLineHeight
        )
        previewLabel.frame = NSRect(x: style.previewX, y: style.previewY,
                                    width: w - style.previewX * 2, height: style.previewHeight)
        expandedScroll?.frame = NSRect(x: style.expandedX, y: style.expandedY,
                                       width: w - style.expandedX * 2,
                                       height: style.rowExpandedExtraHeight - style.expandedBottomPad)
        for button in [copyButton, fillButton, deleteButton] {
            button.frame.origin.y = headerY + style.smallButtonY
        }
    }

    // MARK: 命中分流：按钮/展开全文区各自接管，其余整行可点（展开/收起）

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let superview else { return super.hitTest(point) }
        let local = convert(point, from: superview)
        guard bounds.contains(local) else { return nil }
        for interactive in [copyButton, fillButton, deleteButton] {
            if interactive.bounds.contains(convert(local, to: interactive)) {
                return interactive
            }
        }
        if let expandedScroll, expandedScroll.bounds.contains(convert(local, to: expandedScroll)) {
            return expandedScroll
        }
        return self
    }

    override func draw(_ dirtyRect: NSRect) {
        // B384：行底色/描边取主题（rowFill / rowBorder，主题值自带透明语义）
        let (resolved, isDark) = resolveBubbleTheme(effectiveAppearance)
        let theme = themeSpec ?? resolved
        let background = theme.rowFillColor(dark: isDark)
        let border = theme.rowBorderColor(dark: isDark)
        let inset = theme.rowInset
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: inset, dy: inset),
                                xRadius: theme.rowCornerRadius, yRadius: theme.rowCornerRadius)
        background.setFill()
        path.fill()
        border.setStroke()
        path.lineWidth = theme.rowBorderWidth
        path.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        onToggleExpand?()
    }
}

// MARK: - 主题动态色 provider（B384）
/// NSTextField.labelColor 等 AppKit 属性需要「随外观解析」的 NSColor；
/// 这里把主题某槽包成 dynamic provider——外观变了颜色自动跟随，主题变了
/// 由控制器/面板重建拿到新的 provider。
enum ThemeColorProvider {
    enum Slot {
        case text
        case dim
        case accent
        case hint
        case rowFill
        case codeBackground
    }

    @MainActor
    static func make(for slot: Slot) -> NSColor {
        NSColor(name: nil) { appearance in
            // provider 闭包在 AppKit 绘制期于主线程求值（与既有动态色 provider 同款前提）
            let resolved = MainActor.assumeIsolated {
                InputBubbleThemeCatalog.resolvedTheme(for: appearance)
            }
            let (theme, dark) = (resolved.theme, resolved.dark)
            switch slot {
            case .text: return theme.textColor(dark: dark)
            case .dim: return theme.dimColor(dark: dark)
            case .accent: return theme.accentColor(dark: dark)
            case .hint: return theme.hintColor(dark: dark)
            case .rowFill: return theme.rowFillColor(dark: dark)
            case .codeBackground: return theme.codeBackgroundColor(dark: dark)
            }
        }
    }
}
