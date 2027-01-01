import AppKit
import Carbon

// Sources/Bubble/InputBubbleViews.swift — B151 自 InputBubbleController.swift 按类型拆出
// （逐字搬移零行为变更）：气泡专属 UI 视图族，无控制器耦合。

// MARK: - 输入气泡面板
/// 无边框 key 面板：NSPanel borderless 默认不收 key，override canBecomeKey。
/// B183 绑定跟随模式的「点气泡重新收键」走控制器本地事件监视器（面板 mouseDown
/// 对内容区点击不触发——事件派发给最深子视图），不在面板层挂钩。
final class InputBubblePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

// MARK: - 气泡输入框（B162）
/// Enter/⌘Enter 在 keyDown 层拦截，不走 doCommandBy 委托。
/// 依据（2026-09-11 最小复现实锤）：⌘+Return 到达文本系统时 AppKit 派发的是
/// `noop:` 而非 `insertNewline:`——B129~B161 的委托层只认 insertNewline:，
/// ⌘Enter 因此静默失效（生产日志：气泡打开后零 injecting/dismiss 记录）。
/// keyDown 事件本体始终携带 ⌘ 修饰到达（同实验验证），在此拦截最可靠；
/// ⇧Enter 不拦截（落 super → 默认换行）。
/// B195：↑↓ 历史翻阅——光标在首行按 ↑ / 末行按 ↓ 才进历史回调（多行编辑的
/// 光标移动不受干扰）；回调返回 false（无历史可翻）落 super 正常移动光标；
/// IME 组词态一律放行（B172 同款）。
/// 非 final：MarkdownBubbleTextView（同模块）继承键位语义、只重写显示层。
class InputBubbleTextView: NSTextView {
    /// 非 ⇧ 的 Return/小键盘 Enter 按下回调（commandHeld = ⌘ 是否按住）
    var onEnterKey: ((Bool) -> Void)?
    /// B195：↑↓ 历史翻阅回调，返回 true=已消费
    var onHistoryPrevious: (() -> Bool)?
    var onHistoryNext: (() -> Bool)?
    /// B204：⌘Y 唤出/收回历史面板回调，返回 true=已消费
    var onHistoryPanelToggle: (() -> Bool)?

    private static let enterKeyCodes: Set<UInt16> = [UInt16(kVK_Return), UInt16(kVK_ANSI_KeypadEnter)]

    override func keyDown(with event: NSEvent) {
        // B172：IME 组词态放行——中文/日文等输入法组词时按 Enter 是「确认候选词」，
        // 必须交给输入法（super → inputContext），拦截会把确认组词误当提交注入，
        // 把带标记文本的半截拼音直接射进终端（CJK 用户主路径）。
        if Self.enterKeyCodes.contains(event.keyCode),
           !event.modifierFlags.contains(.shift),
           !hasMarkedText() {
            onEnterKey?(event.modifierFlags.contains(.command))
            return
        }
        // B204：⌘Y 直达历史面板（与光标位置无关；IME 组词态照旧放行）
        if !hasMarkedText(),
           InputBubbleHistoryPanelKeyPlan.isHistoryPanelToggle(keyCode: event.keyCode, flags: event.modifierFlags),
           onHistoryPanelToggle?() == true {
            return
        }
        if !hasMarkedText(),
           event.modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty {
            if event.keyCode == UInt16(kVK_UpArrow), isSelectionOnFirstLine,
               onHistoryPrevious?() == true {
                return
            }
            if event.keyCode == UInt16(kVK_DownArrow), isSelectionOnLastLine,
               onHistoryNext?() == true {
                return
            }
        }
        super.keyDown(with: event)
    }

    /// 光标（选区起点）所在行是否为文本首行（历史 ↑ 的准入条件）
    var isSelectionOnFirstLine: Bool {
        (string as NSString).lineRange(for: NSRange(location: selectedRange().location, length: 0)).location == 0
    }

    /// 光标（选区起点）所在行是否为文本末行（历史 ↓ 的准入条件）
    var isSelectionOnLastLine: Bool {
        let line = (string as NSString).lineRange(for: NSRange(location: selectedRange().location, length: 0))
        return NSMaxRange(line) >= (string as NSString).length
    }
}

// MARK: - 输入框回车续接（B383：列表自动编号/续接，2026-12-20）
/// 用户诉求：打 `1. foo` 回车下一行自动接 `2. `；`- foo` 回车接 `- `。
/// 纯逻辑全在 BubbleListContinuationPlan（Runner 直测），这里只把计划落到
/// textStorage 并恢复选区/滚动——文本系统编辑走 shouldChangeText/didChangeText，
/// Markdown 实时渲染与草稿保存照常被触发。
extension NSTextView {
    /// 若光标处是列表行尾，则按续接计划插入换行与下一行标记；返回 true=已消费。
    /// 非列表行 / 行中回车返回 false（调用方落默认换行）。
    func insertListContinuationIfAppropriate() -> Bool {
        guard let storage = textStorage else { return false }
        // IME 组词态：回车是「确认候选词」，绝不能当列表续接（B172 同款铁律）
        guard !hasMarkedText() else { return false }
        let cursor = selectedRange()
        guard cursor.length == 0 else { return false }   // 有选区 = 用户要替换，不套模板
        let source = storage.string
        let ctx = BubbleListContinuationPlan.lineContext(source: source, cursorLocation: cursor.location)
        if BubbleListContinuationPlan.shouldExitList(context: ctx) {
            // 空列表项回车 = 退出列表：标记删掉、行留空、光标落行首
            let range = NSRange(location: ctx.lineStart, length: ctx.line.utf16.count)
            guard shouldChangeText(in: range, replacementString: "") else { return true }
            storage.replaceCharacters(in: range, with: "")
            setSelectedRange(NSRange(location: ctx.lineStart, length: 0))
            didChangeText()
            return true
        }
        switch BubbleListContinuationPlan.planForReturn(context: ctx) {
        case .none:
            return false
        case .insert(let text):
            guard shouldChangeText(in: NSRange(location: cursor.location, length: 0), replacementString: text) else {
                return true   // 取消费用——不落编辑但已消费键位
            }
            storage.replaceCharacters(in: NSRange(location: cursor.location, length: 0), with: text)
            setSelectedRange(NSRange(location: cursor.location + (text as NSString).length, length: 0))
            didChangeText()
            return true
        }
    }
}

// MARK: - Markdown 实时渲染输入框（Typora 式编辑即预览，2026-09-20）
/// 键位语义与 InputBubbleTextView 完全一致（Enter/⌘Enter 拦截、↑↓ 历史、⌘Y 全继承），
/// 差异仅在显示层：用户编辑 / 程序化赋值后全文重渲染（源码零改动只换属性，
/// MarkdownLiveRenderPlan 唯一事实源）。提交给终端的仍是 Markdown 源文本。
/// IME 组词态暂停渲染（组词中的属性回写会打断输入法），收词后的 didChangeText 补上。
final class MarkdownBubbleTextView: InputBubbleTextView {
    /// 渲染重入守卫：textStorage 程序化属性编辑不触发 didChangeText（只有
    /// shouldChangeText 用户编辑路径会），此标记防未来路径变化引入递归。
    private var isRenderingPass = false

    /// B384：主题渲染上下文。绘制/编辑时现查生效主题与本视图解析外观；
    /// 主题切换后控制器调用 applyTheme 触发整篇重渲染。
    func refreshTheme() {
        applyLiveRender()
    }

    override var string: String {
        get { super.string }
        set {
            super.string = newValue
            applyLiveRender()
        }
    }

    override func didChangeText() {
        super.didChangeText()
        applyLiveRender()
    }

    /// 全文重渲染：渲染结果字符串与源码逐字一致 → 选区/滚动位置天然保持；
    /// 渲染后按光标所在块刷新 typingAttributes（新输入继承当前块基样式）。
    /// B385：版式样式参与——文本内边距/行首缩进/行距倍数每帧从目录现查。
    func applyLiveRender() {
        guard !isRenderingPass, !hasMarkedText(), let storage = textStorage else { return }
        isRenderingPass = true
        defer { isRenderingPass = false }
        let source = storage.string
        let cursor = selectedRange().location
        let ctx = MarkdownLiveRenderPlan.ThemeContext(
            theme: InputBubbleThemeCatalog.activeTheme(),
            isDark: InputBubbleThemeCatalog.isDark(appearance: effectiveAppearance)
        )
        let style = InputBubbleStyleCatalog.effectiveStyle()
        applyTextMetrics(style)
        var rendered = MarkdownLiveRenderPlan.render(source, theme: ctx)
        if let paragraph = style.lineHeightOverride(basedOn: nil) {
            rendered = withParagraphStyle(rendered, paragraph)
        }
        storage.beginEditing()
        rendered.enumerateAttributes(in: NSRange(location: 0, length: rendered.length)) { attrs, range, _ in
            storage.setAttributes(attrs, range: range)
        }
        storage.endEditing()
        var typing = MarkdownLiveRenderPlan.typingAttributes(
            for: source, cursorLocation: cursor, theme: ctx)
        if let paragraph = style.lineHeightOverride(basedOn: typing[.paragraphStyle] as? NSParagraphStyle) {
            typing[.paragraphStyle] = paragraph
        }
        typingAttributes = typing
    }

    /// 文本容器度量（内边距/行首缩进）随样式；与控制器建面板时同源。
    func applyTextMetrics(_ style: InputBubbleStyleSpec) {
        textContainerInset = NSSize(width: style.textInsetX, height: style.textInsetY)
        textContainer?.lineFragmentPadding = style.lineFragmentPadding
    }

    private func withParagraphStyle(_ source: NSAttributedString, _ paragraph: NSParagraphStyle) -> NSAttributedString {
        let out = NSMutableAttributedString(attributedString: source)
        out.addAttribute(.paragraphStyle, value: paragraph,
                         range: NSRange(location: 0, length: out.length))
        return out
    }
}

// MARK: - 主题解析（B384：所有气泡自绘视图的取色唯一入口）
/// 主题 id + 强制外观策略 →（主题, 解析外观暗色位）。视图在 draw / 构造时现查，
/// 主题切换通知到达后 needsDisplay 重绘即套用新值（不重建面板）。
@MainActor
func resolveBubbleTheme(_ appearance: NSAppearance) -> (theme: InputBubbleThemeSpec, dark: Bool) {
    InputBubbleThemeCatalog.resolvedTheme(for: appearance)
}

// MARK: - 气泡卡片视图（B384：配色/圆角/字体现由主题驱动，默认 cream 主题=旧语系）

final class BubbleCardView: NSView {
    // B175：内容子视图引用（builtPanel 建立后持有；applyLayout 按 contentFrames 统一摆放）
    var hintLabel: NSTextField?
    var scrollView: NSScrollView?
    var submitButton: BubbleSubmitButton?
    var resizeHandle: BubbleResizeHandleView?
    var closeButton: BubbleCloseButton?
    /// B196：底栏最左的历史入口钮
    var historyButton: BubbleHistoryButton?
    /// B385：当前版式样式（nil = 现查生效样式；控制器建面板/热切换时刷入）
    var styleSpec: InputBubbleStyleSpec?

    private var activeStyle: InputBubbleStyleSpec {
        styleSpec ?? InputBubbleStyleCatalog.effectiveStyle()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        wantsLayer = true
        layer?.cornerRadius = resolveBubbleTheme(effectiveAppearance).theme.cornerRadius
        layer?.masksToBounds = false
    }

    override func draw(_ dirtyRect: NSRect) {
        // 主题色在 draw 里解析（appearance / 主题变化都会触发重绘）
        let (theme, isDark) = resolveBubbleTheme(effectiveAppearance)
        let radius = theme.cornerRadius
        let background = theme.cardBackground(dark: isDark)
        // B385：描边宽度随样式（0 = 无描边）
        let borderWidth = activeStyle.borderWidth
        let path = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
        background.setFill()
        path.fill()
        if borderWidth > 0 {
            theme.borderColor(dark: isDark).setStroke()
            path.lineWidth = borderWidth
            path.stroke()
        }
    }

    /// B384：主题热切换（round 半径走 layer + 重绘；文字/提示色由控制器同步刷子视图）
    func applyTheme(_ theme: InputBubbleThemeSpec) {
        layer?.cornerRadius = theme.cornerRadius
        needsDisplay = true
    }

    /// B385：版式样式热切换（重排内容 + 控件显隐 + 描边/阴影；不重建面板）
    func applyStyle(_ style: InputBubbleStyleSpec) {
        styleSpec = style
        hintLabel?.isHidden = !style.showHint
        historyButton?.isHidden = !style.showHistoryButton
        resizeHandle?.isHidden = !style.showResizeGrip
        (window as? InputBubblePanel)?.hasShadow = style.hasShadow
        applyLayout(size: bounds.size)
        needsDisplay = true
    }

    /// B175：按面板尺寸统一摆放内容（初建 / 拖拽 relayout / 设置页联动 relayout 共用）。
    /// 输入区宽度变化后同步 textContainer（与 builtPanel 初建同式）。
    func applyLayout(size: NSSize) {
        frame = NSRect(origin: .zero, size: size)
        // B385：样式参与摆放（同一尺寸不同样式 = 不同控件位置）
        let style = activeStyle
        let frames = InputBubbleLayout.contentFrames(for: size, style: style)
        hintLabel?.isHidden = !style.showHint
        historyButton?.isHidden = !style.showHistoryButton
        resizeHandle?.isHidden = !style.showResizeGrip
        hintLabel?.frame = frames.hint
        scrollView?.frame = frames.scroll
        submitButton?.frame = frames.button
        resizeHandle?.frame = frames.grip
        closeButton?.frame = frames.close
        historyButton?.frame = frames.history
        if let scrollView, let textView = scrollView.documentView as? NSTextView {
            // B178：显式 tile 同步 clip/滚动条与 documentView 宽度（不依赖活窗口布局时机，
            // legacy 滚动条槽出现/消失的可视宽变化也在这一步收敛）
            scrollView.tile()
            // B178：钉死「文档宽 = 可视宽」不变量——isHorizontallyResizable=false 是
            // 产品语义（放不下就换行），宽度同步不delegate给 autoresizing 的隐式时机
            //（跨滚动条风格/暂态窗口下 AppKit 可能残留 ±滚动条槽宽的错位）
            let visibleWidth = scrollView.contentView.bounds.width
            if abs(textView.frame.width - visibleWidth) > 0.5 {
                textView.setFrameSize(NSSize(width: visibleWidth, height: textView.frame.height))
            }
            textView.textContainer?.containerSize = NSSize(
                width: scrollView.contentSize.width,
                height: CGFloat.greatestFiniteMagnitude
            )
        }
        normalizeHorizontalOrigin()
    }

    /// B178：横向漂移归零——宽度暂态期间（建框/联动 relayout/竖向滚动条出现改变可视宽），
    /// 光标跳尾的 scrollRangeToVisible 会把 clip/textView 的 origin.x 带偏且无人复位，
    /// 表现为文本左缘被裁（用户截图实锤「/goal」只剩「oal」，体感即「水平滚动条」）。
    /// 每次布局与选区落定后强制回零；横向滚动已被策略禁用，这里只清残局。
    func normalizeHorizontalOrigin() {
        guard let scrollView, let textView = scrollView.documentView as? NSTextView else { return }
        let clip = scrollView.contentView
        if clip.bounds.origin.x != 0 {
            clip.scroll(to: NSPoint(x: 0, y: clip.bounds.origin.y))
            scrollView.reflectScrolledClipView(clip)
        }
        if textView.bounds.origin.x != 0 {
            textView.setBoundsOrigin(NSPoint(x: 0, y: textView.bounds.origin.y))
        }
    }
}

// MARK: - 悬停小手光标（B187：✕ / 提交两处可点区给 pointingHand 可点性暗示）

extension NSView {
    /// 鼠标悬停显示小手。幂等（userInfo 打标防重复添加）；activeAlways 使
    /// 跟随模式下气泡非 key 时也生效；移出区域由 AppKit cursor 机制自动复位。
    func installPointingHandCursor() {
        guard !trackingAreas.contains(where: { $0.userInfo?["pointingHand"] != nil }) else { return }
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect, .cursorUpdate],
            owner: self,
            userInfo: ["pointingHand": true]
        ))
    }
}

// MARK: - 提交钮（B175：鼠标路径；B384 主题按钮样式）

/// 气泡内提交钮：默认主题 = 珊瑚→蜜桃渐变胶囊（VibeColors 品牌语的 AppKit 版）。
/// 主题决定形状（gradientPill / solidRounded / outline / square）与配色。
/// 动作语义恒为「注入并提交」（.submit），与回车键位语义互不干扰。
final class BubbleSubmitButton: NSButton {
    /// B384：主题切换时由控制器刷入；nil = 现查当前主题（构造期/铺排期）
    var themeSpec: InputBubbleThemeSpec?
    /// 主题切换时控制器刷入新 spec（文案随回车语义、字号随主题字体）
    func applyTheme(_ theme: InputBubbleThemeSpec) {
        themeSpec = theme
        needsDisplay = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        installPointingHandCursor()
    }

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.pointingHand.set()
    }

    override func draw(_ dirtyRect: NSRect) {
        let (theme, isDark) = resolveBubbleTheme(effectiveAppearance)
        let active = themeSpec ?? theme
        let accent = active.accentColor(dark: isDark)
        let peach = active.accentPeachColor(dark: isDark)
        let radius: CGFloat
        let path: NSBezierPath
        switch active.buttonStyle {
        case .gradientPill:
            radius = bounds.height / 2
            path = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
            NSGradient(starting: accent, ending: peach)?.draw(in: path, angle: -90)
        case .solidRounded:
            radius = min(active.buttonCornerRadius, bounds.height / 2)
            path = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
            accent.setFill()
            path.fill()
        case .outline:
            radius = min(active.buttonCornerRadius, bounds.height / 2)
            path = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
            NSColor.clear.setFill()
            path.fill()
            accent.setStroke()
            path.lineWidth = active.outlineStrokeWidth
            path.stroke()
        case .square:
            radius = active.squareCornerRadius
            path = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
            accent.setFill()
            path.fill()
        }
        // 文案与前景：描边样式用强调色，其余用主题 buttonText（缺省白字，与旧观感一致）
        let labelColor: NSColor = active.buttonStyle == .outline
            ? accent
            : active.buttonTextColor(dark: isDark)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: active.font(role: .button),
            .foregroundColor: labelColor
        ]
        let label = BubbleSubmitButton.label(submitOnEnter: InputBubblePreferences.submitOnEnter) as NSString
        let labelSize = label.size(withAttributes: attributes)
        label.draw(
            at: NSPoint(x: (bounds.width - labelSize.width) / 2, y: (bounds.height - labelSize.height) / 2),
            withAttributes: attributes
        )
    }

    /// 按钮文案随回车语义（主题不改文案语义）
    static func label(submitOnEnter: Bool) -> String {
        submitOnEnter ? "⏎ 发送" : "⏎ 提交"
    }
}

// MARK: - 关闭钮（B183：绑定跟随模式的手动关闭入口；B384 主题配色）

/// 右上角 ✕：细线叉，悬停感用主题弱化色；点击只发回调（控制器 dismiss），不抢键。
final class BubbleCloseButton: NSView {
    var onClose: (() -> Void)?
    /// B384：主题切换刷入（nil = draw 现查）
    var themeSpec: InputBubbleThemeSpec?

    func applyTheme(_ theme: InputBubbleThemeSpec) {
        themeSpec = theme
        needsDisplay = true
    }

    override var mouseDownCanMoveWindow: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        installPointingHandCursor()
    }

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.pointingHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        onClose?()
    }

    override func draw(_ dirtyRect: NSRect) {
        let (theme, isDark) = resolveBubbleTheme(effectiveAppearance)
        let active = themeSpec ?? theme
        let color = active.hintColor(dark: isDark).withAlphaComponent(active.closeAlpha)
        color.setStroke()
        let b = bounds
        let inset = active.closeInset
        let path = NSBezierPath()
        path.lineWidth = active.closeStrokeWidth
        path.lineCapStyle = .round
        path.move(to: NSPoint(x: b.minX + inset, y: b.minY + inset))
        path.line(to: NSPoint(x: b.maxX - inset, y: b.maxY - inset))
        path.move(to: NSPoint(x: b.maxX - inset, y: b.minY + inset))
        path.line(to: NSPoint(x: b.minX + inset, y: b.maxY - inset))
        path.stroke()
    }
}

// MARK: - 历史入口钮（B196：底栏最左「历史」，单击开历史面板；B384 主题配色）

/// 文字小钮：底栏同色系（主题弱化色），悬停小手；点击只发回调（控制器开面板），不抢键。
final class BubbleHistoryButton: NSView {
    var onOpen: (() -> Void)?
    /// B384：主题切换刷入（nil = draw 现查）
    var themeSpec: InputBubbleThemeSpec?
    private var isPressed = false

    func applyTheme(_ theme: InputBubbleThemeSpec) {
        themeSpec = theme
        needsDisplay = true
    }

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
        // 按下与抬起都在钮内才算点击（拖出去取消，标准按钮语义）
        if wasPressed, bounds.contains(convert(event.locationInWindow, from: nil)) {
            onOpen?()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let (theme, isDark) = resolveBubbleTheme(effectiveAppearance)
        let active = themeSpec ?? theme
        let base = active.dimColor(dark: isDark)
        let color = isPressed ? active.accentColor(dark: isDark) : base
        let attributes: [NSAttributedString.Key: Any] = [
            .font: active.font(role: .meta),
            .foregroundColor: color.withAlphaComponent(active.historyAlpha)
        ]
        let label = "历史" as NSString
        let size = label.size(withAttributes: attributes)
        if active.historyStrokeWidth > 0 {
            let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
            color.withAlphaComponent(active.historyAlpha).setStroke()
            outline.lineWidth = active.historyStrokeWidth
            outline.stroke()
        }
        label.draw(
            at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2),
            withAttributes: attributes
        )
    }
}

// MARK: - 缩放把手（B175：右下角拖拽调尺寸）

/// 右下角对角线握把：按住拖拽实时改尺寸（回调原始屏幕位移），松手由控制器
/// 量化 + 持久化。mouseDownCanMoveWindow=false 与「背景拖动移窗」解耦。
final class BubbleResizeHandleView: NSView {
    /// 拖拽回调：dx/dy 为 AppKit 全局屏幕坐标的原始位移（y 向上为正）
    var onBegin: (() -> Void)?
    var onDrag: ((_ dx: CGFloat, _ dy: CGFloat) -> Void)?
    var onEnd: (() -> Void)?
    /// B384：主题切换刷入（nil = draw 现查）
    var themeSpec: InputBubbleThemeSpec?

    private var dragStartMouse: NSPoint?

    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        dragStartMouse = NSEvent.mouseLocation
        onBegin?()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStartMouse else { return }
        let now = NSEvent.mouseLocation
        onDrag?(now.x - start.x, now.y - start.y)
    }

    override func mouseUp(with event: NSEvent) {
        guard dragStartMouse != nil else { return }
        dragStartMouse = nil
        onEnd?()
    }

    override func draw(_ dirtyRect: NSRect) {
        // B384：握把色取主题弱化色
        let (theme, isDark) = resolveBubbleTheme(effectiveAppearance)
        let active = themeSpec ?? theme
        let color = active.dimColor(dark: isDark).withAlphaComponent(active.gripAlpha)
        color.setStroke()
        let bounds = self.bounds
        let path = NSBezierPath()
        path.lineWidth = active.gripStrokeWidth
        path.lineCapStyle = .round
        // 三道 45° 斜线贴右下角（x−y=常数的平行线族，k 越大越靠角）
        for offset in active.gripOffsets {
            let constant = (bounds.maxX - bounds.minY) - offset
            path.move(to: NSPoint(x: constant + bounds.minY, y: bounds.minY))
            path.line(to: NSPoint(x: bounds.maxX, y: bounds.maxX - constant))
        }
        path.stroke()
    }
}
