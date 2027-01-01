import AppKit

// Sources/Bubble/InputBubbleController+Panel.swift — B151 自 InputBubbleController.swift
// 按域拆出（逐字搬移零行为变更）：面板构建与锚定几何。
// 纯几何决策在 InputBubbleLayout（RunnerInputBubbleTests 直测），本文件只做 NSScreen/面板 IO。

extension InputBubbleController {
    // MARK: 面板构建（lazy 单建；锚定每次 summon 重算）

    func builtPanel() -> (InputBubblePanel, NSTextView) {
        let size = bubbleSize
        let submitOnEnter = InputBubblePreferences.submitOnEnter
        let editorKind = InputBubblePreferences.editorKind
        if let panel, let textView,
           !InputBubblePanelBuildPlan.needsRebuild(
            built: panelBuiltFor, size: size,
            submitOnEnter: submitOnEnter, editorKind: editorKind,
            theme: Self.themeFingerprint(theme: InputBubbleThemeCatalog.activeTheme()),
            styleID: InputBubbleStyleCatalog.effectiveStyle().id,
            styleVersion: InputBubbleStyleCatalog.effectiveStyleVersion()) {
            return (panel, textView)
        }
        if let stale = panel { stale.orderOut(nil) }

        // B385：面板构建期快照当前版式样式（初建摆放/显隐/投影取它；
        // 开面板期间切样式由 bubbleStyleDidChange 重排不重建）
        let style = InputBubbleStyleCatalog.effectiveStyle()
        let panel = InputBubblePanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        // B180：level 取 statusBar+1——高于本 app 菜单栏级浮件（25），低于 IME 候选条
        // （~popup 101；候选条必须浮在气泡文字上方，抬到 1001+ 会盖住候选=中文输入回归）。
        // 配合气泡存续期隐藏自家 screenSaver+1 浮层（ScreenOverlayManager 抑制），
        // 保证「气泡打开时 VibeFocus 最顶层 onscreen 窗=气泡」——LazyTyper 等按前台 app
        // 最顶层窗口推断活跃显示器落语音气泡的第三方工具，才不会把语音气泡甩到副屏。
        panel.level = .statusBar + 1
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // B385：投影随样式（极简样式关投影 = 贴纸风）
        panel.hasShadow = style.hasShadow
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.delegate = self

        let card = BubbleCardView(frame: NSRect(origin: .zero, size: size))
        card.styleSpec = style
        // B384：面板构建期快照当前主题（子视图初建样式与 draw 首帧一致；
        // 开面板期间切主题由 bubbleThemeDidChange 逐子视图热刷）
        let themeFingerprint = Self.themeFingerprint(theme: InputBubbleThemeCatalog.activeTheme())
        let theme = InputBubbleThemeCatalog.activeTheme()
        let isDark = InputBubbleThemeCatalog.isDark(appearance: card.effectiveAppearance)

        let hint = NSTextField(labelWithString: InputBubbleKeyPlan.hintText(submitOnEnter: submitOnEnter))
        hint.font = theme.font(role: .hint)
        hint.textColor = theme.hintColor(dark: isDark)
        hint.lineBreakMode = .byTruncatingTail
        card.hintLabel = hint
        card.addSubview(hint)

        let submitButton = BubbleSubmitButton(frame: .zero)
        submitButton.applyTheme(theme)
        submitButton.isBordered = false
        submitButton.target = self
        submitButton.action = #selector(submitButtonClicked)
        submitButton.toolTip = "注入并提交（同 ⌘Enter）"
        card.submitButton = submitButton
        card.addSubview(submitButton)

        let resizeHandle = BubbleResizeHandleView(frame: .zero)
        resizeHandle.themeSpec = theme
        resizeHandle.toolTip = "拖拽调整气泡大小（与设置页尺寸实时同步）"
        resizeHandle.onBegin = { [weak self] in
            self?.beginResizeDrag()
        }
        resizeHandle.onDrag = { [weak self] dx, dy in
            self?.applyResizeDrag(dx: dx, dy: dy)
        }
        resizeHandle.onEnd = { [weak self] in
            self?.finishResizeDrag()
        }
        card.resizeHandle = resizeHandle
        card.addSubview(resizeHandle)

        // B183：右上角关闭钮（✕）——绑定跟随模式下失焦不再自动关，这是鼠标关闭入口。
        let closeButton = BubbleCloseButton(frame: .zero)
        closeButton.applyTheme(theme)
        closeButton.toolTip = "关闭气泡（Esc / 快捷键 同效）"
        closeButton.onClose = { [weak self] in
            self?.dismiss(reactivateTarget: false, reason: "closeButton")
        }
        card.closeButton = closeButton
        // 子视图序在 scroll 之后 = z 序更高，压在滚动区上沿可点
        card.addSubview(closeButton)

        // B196：底栏最左历史入口钮——单击开历史面板（草稿/已提交，默认本窗过滤）
        let historyButton = BubbleHistoryButton(frame: .zero)
        historyButton.applyTheme(theme)
        historyButton.toolTip = "输入历史 ⌘Y（草稿与已提交；可复制/回填）"
        historyButton.onOpen = { [weak self] in
            self?.showHistoryPanel()
        }
        card.historyButton = historyButton
        card.addSubview(historyButton)

        // B178：滚动视图带真实初始帧创建（零帧起步会产生「容器宽 0」退化窗口：
        // 此间灌入长文本+光标跳尾 → scrollRangeToVisible 横向偏移且无人复位 →
        // 文本左缘被裁，用户截图实锤）；横向滚动条部件与横向弹性一并显式禁用——
        // 放不下就换行，永不横向滚动。
        let initialFrames = InputBubbleLayout.contentFrames(for: size, style: style)
        let scroll = NSScrollView(frame: initialFrames.scroll)
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.horizontalScrollElasticity = .none
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false

        // 编辑器形态分支：plain=现行多行纯文本；markdown=Typora 式输入即渲染
        // （键位语义同款继承，差异只在显示层——MarkdownBubbleTextView 全文重渲染）。
        let textView: InputBubbleTextView = editorKind == .markdown
            ? MarkdownBubbleTextView(frame: scroll.bounds)
            : InputBubbleTextView(frame: scroll.bounds)
        // B162：Enter/⌘Enter 走 keyDown 层拦截回调（doCommandBy 收不到 ⌘Enter）
        textView.onEnterKey = { [weak self] commandHeld in
            self?.handleEnter(commandHeld: commandHeld)
        }
        // B195：↑↓ 输入历史翻阅
        textView.onHistoryPrevious = { [weak self] in
            self?.historyPrevious() ?? false
        }
        textView.onHistoryNext = { [weak self] in
            self?.historyNext() ?? false
        }
        // B204：⌘Y 唤出/收回历史面板（与光标位置无关的直达通道）
        textView.onHistoryPanelToggle = { [weak self] in
            self?.toggleHistoryPanel() ?? false
        }
        textView.font = theme.font(role: .body)
        textView.textColor = theme.textColor(dark: isDark)
        // B385：文本容器度量取样式（与 MarkdownBubbleTextView.applyLiveRender 同源）
        textView.textContainerInset = NSSize(width: style.textInsetX, height: style.textInsetY)
        textView.textContainer?.lineFragmentPadding = style.lineFragmentPadding
        textView.defaultParagraphStyle = style.lineHeightOverride(basedOn: nil)
        textView.drawsBackground = false
        textView.isRichText = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(
            width: initialFrames.scroll.width,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.delegate = self
        scroll.documentView = textView
        card.scrollView = scroll
        card.addSubview(scroll)

        panel.contentView = card
        panel.initialFirstResponder = textView
        card.applyLayout(size: size)

        self.panel = panel
        self.textView = textView
        self.panelBuiltFor = InputBubblePanelBuildPlan.Fingerprint(
            size: size, submitOnEnter: submitOnEnter, editorKind: editorKind,
            theme: themeFingerprint, styleID: style.id,
            styleVersion: InputBubbleStyleCatalog.effectiveStyleVersion()
        )
        return (panel, textView)
    }

    // MARK: 拖拽调尺寸（B175，右下角把手；几何派生在 InputBubbleLayout，Runner 直测）

    /// 拖拽起点快照（把手 mouseDown 时置位；finish/取消后清空）
    func beginResizeDrag() {
        guard let panel else { return }
        resizeDragStart = (origin: panel.frame.origin, size: panel.frame.size)
    }

    /// 拖拽中：左上角固定实时改尺寸（连续值不量化；didMove 期间照发——
    /// 拖拽同时也在搬窗，位置记忆按用户语义更新）
    func applyResizeDrag(dx: CGFloat, dy: CGFloat) {
        guard phase == .open, let panel, let start = resizeDragStart else { return }
        // dy 为屏幕 y 位移（向上为正）；把手在右下角，向下拖 = 增高 = 取负
        let newSize = InputBubbleLayout.resizedSize(startSize: start.size, widthDelta: dx, heightDelta: -dy)
        let newOrigin = InputBubbleLayout.resizedOrigin(
            startOrigin: start.origin, startSize: start.size, newSize: newSize
        )
        panel.setFrame(NSRect(origin: newOrigin, size: newSize), display: true)
    }

    /// 松手：量化到步进合法域并持久化（setter 变化时广播 → 设置页滑杆同步；
    /// 广播先于落账前面板已就位 → 联动观察者幂等跳过，回路收敛）。
    func finishResizeDrag() {
        defer { resizeDragStart = nil }
        guard phase == .open, let panel else { return }
        let width = InputBubblePreferences.clampedWidth(Double(panel.frame.width))
        let height = InputBubblePreferences.clampedHeight(Double(panel.frame.height))
        applyPanelSize(NSSize(width: width, height: height))
        InputBubblePreferences.bubbleWidth = width
        InputBubblePreferences.bubbleHeight = height
        log("[InputBubble] bubble resized by drag", fields: [
            "width": String(Int(width)), "height": String(Int(height))
        ])
    }

    /// 面板按新尺寸 relayout（左上角固定；程序化定位抑制位置记忆写入，
    /// 面板指纹同步更新防下次唤起误重建）。设置页滑杆联动与拖拽量化落账共用。
    func applyPanelSize(_ newSize: NSSize) {
        guard let panel else { return }
        let current = panel.frame
        let origin = InputBubbleLayout.resizedOrigin(
            startOrigin: current.origin, startSize: current.size, newSize: newSize
        )
        suppressMoveTracking = true
        panel.setFrame(NSRect(origin: origin, size: newSize), display: true)
        suppressMoveTracking = false
        (panel.contentView as? BubbleCardView)?.applyLayout(size: newSize)
        panelBuiltFor = InputBubblePanelBuildPlan.Fingerprint(
            size: newSize,
            submitOnEnter: InputBubblePreferences.submitOnEnter,
            editorKind: InputBubblePreferences.editorKind,
            theme: Self.themeFingerprint(theme: InputBubbleThemeCatalog.activeTheme()),
            styleID: InputBubbleStyleCatalog.effectiveStyle().id,
            styleVersion: InputBubbleStyleCatalog.effectiveStyleVersion()
        )
    }

    /// 锚点：目标窗（AppKit 全局坐标）左下内侧，夹进所在屏 visibleFrame。
    func anchorOrigin(targetCGFrame: CGRect) -> CGPoint {
        let appKitFrame = InputBubbleLayout.appKitFrame(
            fromCGFrame: targetCGFrame,
            primaryScreenHeight: CoordinateKit.mainScreenHeight
        )
        let visibleFrame = containingScreenVisibleFrame(for: appKitFrame)
        return InputBubbleLayout.anchorOrigin(
            targetAppKitFrame: appKitFrame,
            bubbleSize: bubbleSize,
            visibleFrame: visibleFrame,
            margin: 16
        )
    }

    /// B162：唤起位置 = 用户拖动记忆优先（origin 夹进目标屏可视区，防跨屏/屏外悬空）；
    /// 从未拖过回落目标窗锚点。
    func restoredOrigin(targetCGFrame: CGRect) -> CGPoint {
        let fallback = anchorOrigin(targetCGFrame: targetCGFrame)
        guard let saved = InputBubblePreferences.userPlacedOrigin else { return fallback }
        let appKitFrame = InputBubbleLayout.appKitFrame(
            fromCGFrame: targetCGFrame,
            primaryScreenHeight: CoordinateKit.mainScreenHeight
        )
        let visibleFrame = containingScreenVisibleFrame(for: appKitFrame)
        return InputBubbleLayout.clampedOrigin(
            position: saved,
            bubbleSize: bubbleSize,
            visibleFrame: visibleFrame
        )
    }

    /// 目标窗中心点所在屏的 visibleFrame（找不到回落主屏）。
    /// 判定与回落口径集中在 CoordinateKit.cocoaVisibleFrame——
    /// B234 审计：回落用主屏（origin .zero 契约），NSScreen.main 是焦点屏，
    /// 气泡会被摆到用户正用屏而非目标回落屏。
    func containingScreenVisibleFrame(for appKitFrame: CGRect) -> CGRect {
        CoordinateKit.cocoaVisibleFrame(containing: appKitFrame)
    }

    /// B384：主题指纹（影响面板构建的字段 = id + 外观策略；同 id 换外观不重建、
    /// 由热刷重绘处理）。
    static func themeFingerprint(theme: InputBubbleThemeSpec) -> InputBubbleThemeFingerprint {
        InputBubbleThemeFingerprint(
            themeID: theme.id,
            appearance: InputBubblePreferences.appearanceOverride,
            contentVersion: InputBubbleThemeCatalog.userThemeContentVersion
        )
    }

    /// B385：版式样式热切换——面板开着时重排内容/显隐控件/更新投影与文本度量。
    /// 不重建面板（文本/选区/位置全保留）；关闭中的气泡零动作（下次唤起经指纹生效）。
    func applyStyleToOpenPanel() {
        guard phase == .open, let panel, let card = panel.contentView as? BubbleCardView else { return }
        let style = InputBubbleStyleCatalog.effectiveStyle()
        card.applyStyle(style)
        if let textView {
            textView.textContainerInset = NSSize(width: style.textInsetX, height: style.textInsetY)
            textView.textContainer?.lineFragmentPadding = style.lineFragmentPadding
            // B385 修复（2026-12-25 T2）：切回 standard（lineHeightMultiple=1.0）时
            // lineHeightOverride 返回 nil，原先不再写回 → relaxed 的 1.2 倍行距残留。
            // nil = 回到系统默认段落样式（该属性只由本样式层写入，不存在其他来源）。
            textView.defaultParagraphStyle = style.lineHeightOverride(basedOn: nil)
            (textView as? MarkdownBubbleTextView)?.applyLiveRender()
        }
        panelBuiltFor = InputBubblePanelBuildPlan.Fingerprint(
            size: panel.frame.size,
            submitOnEnter: InputBubblePreferences.submitOnEnter,
            editorKind: InputBubblePreferences.editorKind,
            theme: Self.themeFingerprint(theme: InputBubbleThemeCatalog.activeTheme()),
            styleID: style.id,
            styleVersion: InputBubbleStyleCatalog.effectiveStyleVersion()
        )
        log("[InputBubble] style applied live", fields: ["style": style.id])
    }

    /// B384：主题热切换——面板开着时逐子视图刷样式（不重建面板，文本/选区/位置全保留）。
    /// 关闭中的气泡零动作（下次唤起经构建指纹自然生效）。
    func applyThemeToOpenPanel() {
        guard phase == .open, let panel, let card = panel.contentView as? BubbleCardView else { return }
        let theme = InputBubbleThemeCatalog.activeTheme()
        let isDark = InputBubbleThemeCatalog.isDark(appearance: card.effectiveAppearance)
        card.applyTheme(theme)
        card.hintLabel?.font = theme.font(role: .hint)
        card.hintLabel?.textColor = theme.hintColor(dark: isDark)
        card.submitButton?.applyTheme(theme)
        card.closeButton?.applyTheme(theme)
        card.historyButton?.applyTheme(theme)
        card.resizeHandle?.themeSpec = theme
        card.resizeHandle?.needsDisplay = true
        if let textView {
            textView.font = theme.font(role: .body)
            textView.textColor = theme.textColor(dark: isDark)
            (textView as? MarkdownBubbleTextView)?.refreshTheme()
        }
        panelBuiltFor = InputBubblePanelBuildPlan.Fingerprint(
            size: panel.frame.size,
            submitOnEnter: InputBubblePreferences.submitOnEnter,
            editorKind: InputBubblePreferences.editorKind,
            theme: Self.themeFingerprint(theme: theme),
            styleID: InputBubbleStyleCatalog.effectiveStyle().id,
            styleVersion: InputBubbleStyleCatalog.effectiveStyleVersion()
        )
        log("[InputBubble] theme applied live", fields: ["theme": theme.id])
    }
}
