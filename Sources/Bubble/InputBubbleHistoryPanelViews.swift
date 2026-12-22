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

    private var activeTheme: InputBubbleThemeSpec {
        themeSpec ?? InputBubbleThemeCatalog.activeTheme()
    }

    init(status: InputBubbleHistoryStatus) {
        self.status = status
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        // B384：徽章色取主题（草稿=draftBadge / 已提交=accent）
        let (theme, isDark) = resolveBubbleTheme(effectiveAppearance)
        let (label, color): (String, NSColor) = status == .draft
            ? ("草稿", theme.draftBadgeColor(dark: isDark))
            : ("已提交", theme.accentColor(dark: isDark))
        let attributes: [NSAttributedString.Key: Any] = [
            .font: activeTheme.font(role: .meta),
            .foregroundColor: color
        ]
        let textSize = (label as NSString).size(withAttributes: attributes)
        let pill = NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        color.withAlphaComponent(0.14).setFill()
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
    private var isPressed = false

    init(title: String, width: CGFloat) {
        self.title = title
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 16))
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
        let (theme, isDark) = resolveBubbleTheme(effectiveAppearance)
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

    init(entry: InputBubbleHistoryEntry, isExpanded: Bool, width: CGFloat) {
        self.entry = entry
        self.isExpanded = isExpanded
        let height = Self.height(isExpanded: isExpanded)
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
            let scroll = NSScrollView(frame: .zero)
            scroll.hasVerticalScroller = true
            scroll.drawsBackground = false
            scroll.borderType = .lineBorder
            let text = NSTextView(frame: NSRect(x: 0, y: 0, width: width - 24, height: 100))
            text.string = entry.text
            text.font = theme.font(role: .preview)
            text.isEditable = false
            text.drawsBackground = false
            text.textContainer?.widthTracksTextView = true
            text.textContainer?.containerSize = NSSize(width: width - 24, height: .greatestFiniteMagnitude)
            scroll.documentView = text
            expandedScroll = scroll
            addSubview(scroll)
        }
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
        needsDisplay = true
    }

    static func height(isExpanded: Bool) -> CGFloat {
        collapsedHeight + (isExpanded ? expandedExtraHeight : 0)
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
        let w = bounds.width
        let headerY = bounds.height - 22
        let badgeWidth: CGFloat = entry.status == .draft ? 34 : 46
        badge.frame = NSRect(x: 10, y: headerY + 1, width: badgeWidth, height: 14)
        timeLabel.frame = NSRect(x: badge.frame.maxX + 8, y: headerY + 1, width: 74, height: 14)
        deleteButton.frame = NSRect(x: w - 26, y: headerY, width: 16, height: 16)
        fillButton.frame = NSRect(x: deleteButton.frame.minX - 36, y: headerY, width: 32, height: 16)
        copyButton.frame = NSRect(x: fillButton.frame.minX - 36, y: headerY, width: 32, height: 16)
        titleLabel.frame = NSRect(
            x: timeLabel.frame.maxX + 6, y: headerY + 1,
            width: max(copyButton.frame.minX - timeLabel.frame.maxX - 12, 0), height: 14
        )
        previewLabel.frame = NSRect(x: 10, y: 8, width: w - 20, height: 15)
        expandedScroll?.frame = NSRect(x: 10, y: 28, width: w - 20, height: Self.expandedExtraHeight - 14)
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
        let (theme, isDark) = resolveBubbleTheme(effectiveAppearance)
        let background = theme.rowFillColor(dark: isDark)
        let border = theme.rowBorderColor(dark: isDark)
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 8, yRadius: 8)
        background.setFill()
        path.fill()
        border.setStroke()
        path.lineWidth = 1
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
