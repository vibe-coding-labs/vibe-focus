import AppKit
import Carbon

// MARK: - 输入历史面板（B196 底座 + B203 搜索/清空/操作反馈）
// 气泡底栏「历史」钮的落地页：草稿/已提交全量时间线。
// 产品定案（2026-09-17）：
// - 默认按气泡当前绑定窗过滤（本窗），可一键切「全部」；
// - 单击条目展开全文（长内容可滚动、可选中复制），再点收起；
// - 每条：复制（拷全文）/ 填充（回填气泡输入框）/ ✕（删除该条）；
// - B203：头部搜索框（正文/窗名子串折叠匹配，Esc 先清搜索再关面板）+
//   「清空」两段确认钮（只清当前过滤结果）+ 删除/清空 toast + 重排保留滚动位置；
// - 用例：提交注入失败的 BUG 再现时，来这里把文本捞回来。
// 样式沿用气泡卡片语系（奶油暖底 + 珊瑚强调，light/dark 动态）；手工 frame 布局，
// 状态变化整表重建（条目量 ≤ 容量 200，重建开销毫秒级，不做增量 diff）。

// 视图族三件（状态徽章/迷你钮/历史行）拆出至 InputBubbleHistoryPanelViews.swift（B320）；
// 本文件保留 NSPanel 壳 + InputBubbleHistoryPanelController。
final class InputBubbleHistoryPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}
// MARK: - 面板控制器

@MainActor
final class InputBubbleHistoryPanelController: NSObject {
    static let shared = InputBubbleHistoryPanelController()

    private var panel: InputBubbleHistoryPanel?
    private var scope: InputBubbleHistoryFilter.Scope = .currentWindow
    private var currentWindowID: UInt32?
    private var fillHandler: ((String) -> Void)?
    private var expandedID: Date?
    private var listScroll: NSScrollView?
    private var countLabel: NSTextField?
    private var toastLabel: NSTextField?
    /// B385：主题热刷需要重刷的头部控件（内容视图 + 标题/分段控件/搜索框）
    private var contentView: HistoryPanelContentView?
    private var titleLabelField: NSTextField?
    private var toastWorkItem: DispatchWorkItem?
    private var monitors: [Any] = []
    // B203：搜索与两段确认清空的状态
    private var searchQuery = ""
    private var searchField: NSTextField?
    private var clearButton: HistoryMiniButton?
    private var closeButton: HistoryMiniButton?
    private var segmented: NSSegmentedControl?
    private var clearArmed = false
    private var clearDisarmWorkItem: DispatchWorkItem?
    /// B306：键盘收发复查循环的在途拍（close 时取消，防给已关面板发激活）
    private var settleWorkItem: DispatchWorkItem?

    var isVisible: Bool { panel?.isVisible ?? false }

    func toggle(anchorFrame: CGRect, currentWindowID: UInt32?, fill: @escaping (String) -> Void) {
        if isVisible {
            close()
            return
        }
        open(anchorFrame: anchorFrame, currentWindowID: currentWindowID, fill: fill)
    }

    func close() {
        removeMonitors()
        panel?.orderOut(nil)
        panel = nil
        listScroll = nil
        countLabel = nil
        toastLabel = nil
        contentView = nil
        titleLabelField = nil
        expandedID = nil
        toastWorkItem?.cancel()
        // B203：搜索与清空确认态随面板生命周期复位（下次打开是新现场）
        searchQuery = ""
        searchField = nil
        clearButton = nil
        closeButton = nil
        segmented = nil
        clearArmed = false
        clearDisarmWorkItem?.cancel()
        // B306：复查循环随面板生命周期终止
        settleWorkItem?.cancel()
        settleWorkItem = nil
        // B307：面板曾是 key window，orderOut 后 key 的系统回落（app 内次候选窗口）
        // 在激活边缘态下可能无主——显式把键盘还给还开着的气泡（⌘Y 语义即「回到输入」；
        // 气泡未开时 refocusPanel 的 phase guard 自然 no-op，dismiss 联动路径同样安全）。
        InputBubbleController.shared.refocusPanel()
    }

    /// B306：历史面板收键盘复查循环（决策表 InputBubbleActivationPlan 与气泡主链共用，
    /// Runner 直测三态真值表）。未落定（panel.isKeyWindow && NSApp.isActive）的拍重发
    /// 激活三件套+搜索框第一响应者；预算耗尽落 WARN 留证；面板已关零动作。
    private func settleActivationKeyboard(elapsedMs: Int) {
        guard let panel, panel.isVisible else { return }
        let step = InputBubbleActivationPlan.nextStep(
            panelIsKey: panel.isKeyWindow,
            appIsActive: NSApp.isActive,
            elapsedMs: elapsedMs,
            pollIntervalMs: InputBubbleTiming.activationPollIntervalMs,
            budgetMs: InputBubbleTiming.activationBudgetMs
        )
        switch step {
        case .settled:
            return
        case .giveUp:
            log("[InputBubble] history panel activation not settled; keyboard may not reach search field", level: .warn, fields: [
                "elapsedMs": String(elapsedMs)
            ])
        case .retryAfterMs(let delayMs):
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKey()
            if let field = searchField {
                panel.makeFirstResponder(field)
            }
            let item = DispatchWorkItem { [weak self] in
                self?.settleActivationKeyboard(elapsedMs: elapsedMs + delayMs)
            }
            settleWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delayMs), execute: item)
        }
    }

    private func open(anchorFrame: CGRect, currentWindowID: UInt32?, fill: @escaping (String) -> Void) {
        self.currentWindowID = currentWindowID
        self.fillHandler = fill
        // 换窗唤起后面板重开：过滤目标跟随当前绑定点
        expandedID = nil

        let style = InputBubbleStyleCatalog.effectiveStyle()
        let panelWidth = style.panelWidth
        let visibleFrame = containingVisibleFrame(of: anchorFrame)
        let height = min(
            panelWidth * style.panelHeightRatio,
            max(visibleFrame.height - style.panelVerticalMargin, style.panelHeightMin)
        )
        let panel = InputBubbleHistoryPanel(
            contentRect: NSRect(origin: .zero, size: NSSize(width: panelWidth, height: height)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar + 1
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // B385：投影随版式样式（与气泡面板同口径）
        panel.hasShadow = style.hasShadow
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        let content = HistoryPanelContentView(frame: NSRect(origin: .zero, size: panel.frame.size))
        contentView = content
        panel.contentView = content
        buildHeader(in: content, contentHeight: height, style: style)

        let scroll = NSScrollView(frame: NSRect(
            x: style.scrollX,
            y: style.scrollY,
            width: panelWidth - style.scrollX * 2,
            height: height - style.headerHeight - style.scrollY - style.scrollBottomGap
        ))
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        content.addSubview(scroll)
        listScroll = scroll

        panel.setFrameOrigin(origin(
            anchorFrame: anchorFrame,
            panelSize: panel.frame.size,
            visibleFrame: visibleFrame,
            margin: style.panelOriginMargin
        ))
        self.panel = panel
        refresh()
        panel.makeKeyAndOrderFront(nil)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        // B204 键盘闭环（⌘Y→打搜索词→Enter 填充）的前提：搜索框是第一响应者
        if let field = searchField {
            panel.makeFirstResponder(field)
        }
        // B306：activate 单发被系统冷却/事件处理期推迟时静默失败=面板看得见打不进字，
        // 与 B305 唤起链/B306 点击回焦链同根因同药方——每拍重发复查循环。
        settleActivationKeyboard(elapsedMs: 0)
        installMonitors()
        log("[InputBubble] history panel opened", fields: [
            "scope": String(describing: scope),
            "currentWindowID": currentWindowID.map(String.init) ?? "nil"
        ])
    }

    // MARK: 头部（标题 + 提示 toast + ✕ + 过滤段 + 计数）

    private func buildHeader(in content: NSView, contentHeight: CGFloat, style: InputBubbleStyleSpec) {
        let w = style.panelWidth
        let (theme, isDark) = resolveBubbleTheme(content.effectiveAppearance)
        let titleColor = theme.textColor(dark: isDark)

        let title = NSTextField(labelWithString: "输入历史")
        titleLabelField = title
        title.font = theme.font(role: .title)
        title.textColor = titleColor
        title.frame = NSRect(
            x: style.headerTitleX,
            y: contentHeight - style.headerTitleYInset,
            width: style.headerTitleWidth,
            height: style.headerTitleHeight
        )
        content.addSubview(title)

        let toast = NSTextField(labelWithString: "")
        // B385：提示/计数/搜索框字体随主题（resolver 的 font 规格按角色缺省字号）
        toast.font = theme.font(role: .hint)
        toast.textColor = theme.accentColor(dark: isDark)
        toast.frame = NSRect(
            x: style.toastX,
            y: contentHeight - style.toastYInset,
            width: w - style.toastWidthInset,
            height: style.toastHeight
        )
        content.addSubview(toast)
        toastLabel = toast

        let close = HistoryMiniButton(title: "✕", width: style.closeButtonWidth, height: style.headerButtonHeight)
        close.applyTheme(theme)
        close.frame = NSRect(
            x: w - style.closeTrailing,
            y: contentHeight - style.headerTitleYInset,
            width: style.closeButtonWidth,
            height: style.headerButtonHeight
        )
        close.onClick = { [weak self] in self?.close() }
        content.addSubview(close)
        closeButton = close

        // B203 清空：两段确认（首点变「确认清空」，3s 不跟第二点自动还原），
        // 只清当前过滤结果（本窗/全部 × 搜索词），不动其它窗的历史。
        let clear = HistoryMiniButton(title: "清空", width: style.clearButtonWidth, height: style.headerButtonHeight)
        clear.applyTheme(theme)
        clear.frame = NSRect(
            x: w - style.clearTrailing,
            y: contentHeight - style.headerTitleYInset,
            width: style.clearButtonWidth,
            height: style.headerButtonHeight
        )
        clear.onClick = { [weak self] in self?.clearVisibleEntries() }
        content.addSubview(clear)
        clearButton = clear

        let segmentedControl = NSSegmentedControl(
            labels: ["本窗", "全部"], trackingMode: .selectOne, target: self, action: #selector(scopeDidChange(_:))
        )
        segmentedControl.selectedSegment = scope == .currentWindow ? 0 : 1
        segmentedControl.frame = NSRect(
            x: style.segmentedX,
            y: contentHeight - style.segmentedYInset,
            width: style.segmentedWidth,
            height: style.segmentedHeight
        )
        content.addSubview(segmentedControl)
        segmented = segmentedControl

        let count = NSTextField(labelWithString: "")
        count.font = theme.font(role: .hint)
        count.textColor = theme.dimColor(dark: isDark)
        count.frame = NSRect(
            x: style.countX,
            y: contentHeight - style.countYInset,
            width: style.countWidth,
            height: style.countHeight
        )
        content.addSubview(count)
        countLabel = count

        // B203 搜索框：正文/窗名子串折叠匹配；输入即刷（整表重建毫秒级）
        let field = NSTextField(frame: NSRect(
            x: style.searchX,
            y: contentHeight - style.segmentedYInset,
            width: w - style.searchX - style.searchTrailing,
            height: style.searchHeight
        ))
        field.placeholderString = "搜索正文或窗名…"
        field.font = theme.font(role: .meta)
        field.delegate = self
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingTail
        content.addSubview(field)
        searchField = field
    }

    @objc private func scopeDidChange(_ sender: NSSegmentedControl) {
        scope = sender.selectedSegment == 0 ? .currentWindow : .all
        expandedID = nil
        refresh()
    }

    // MARK: 列表整表重建

    /// 当前过滤结果（scope × 搜索词）——清空钮的作用域即此集合。
    private func currentVisibleEntries() -> [InputBubbleHistoryEntry] {
        let all = InputBubbleHistoryStore.shared.entries()
        let scoped = InputBubbleHistoryFilter.select(all, scope: scope, currentWindowID: currentWindowID)
        return InputBubbleHistoryFilter.search(scoped, query: searchQuery)
    }

    /// B385：主题变化 → 面板开着时重刷全部主题化控件（表头字体/颜色 + 整表重建行）。
    /// 行是整表重建的（B203 口径），重建走 refresh 即自动取新主题。
    func applyThemeLive() {
        guard let panel, panel.isVisible, let content = contentView else { return }
        let (theme, isDark) = resolveBubbleTheme(content.effectiveAppearance)
        titleLabelField?.font = theme.font(role: .title)
        titleLabelField?.textColor = theme.textColor(dark: isDark)
        toastLabel?.font = theme.font(role: .hint)
        toastLabel?.textColor = theme.accentColor(dark: isDark)
        countLabel?.font = theme.font(role: .hint)
        countLabel?.textColor = theme.dimColor(dark: isDark)
        searchField?.font = theme.font(role: .meta)
        clearButton?.applyTheme(theme)
        closeButton?.applyTheme(theme)
        content.needsDisplay = true
        refresh()
        log("[InputBubble] history theme applied live", fields: ["theme": theme.id])
    }

    /// T2：版式样式同步变更 → 面板开着时按新几何重设面板尺寸/头部控件/滚动区并整表重建。
    func applyStyleLive() {
        guard let panel, panel.isVisible, let content = contentView else { return }
        let style = InputBubbleStyleCatalog.effectiveStyle()
        let visibleFrame = containingVisibleFrame(of: panel.frame)
        let height = min(
            style.panelWidth * style.panelHeightRatio,
            max(visibleFrame.height - style.panelVerticalMargin, style.panelHeightMin)
        )
        let newSize = NSSize(width: style.panelWidth, height: height)
        let oldOrigin = panel.frame.origin
        panel.setFrame(NSRect(origin: oldOrigin, size: newSize), display: true)
        content.frame = NSRect(origin: .zero, size: newSize)
        panel.hasShadow = style.hasShadow

        titleLabelField?.frame = NSRect(
            x: style.headerTitleX,
            y: height - style.headerTitleYInset,
            width: style.headerTitleWidth,
            height: style.headerTitleHeight
        )
        toastLabel?.frame = NSRect(
            x: style.toastX,
            y: height - style.toastYInset,
            width: style.panelWidth - style.toastWidthInset,
            height: style.toastHeight
        )
        closeButton?.frame = NSRect(
            x: style.panelWidth - style.closeTrailing,
            y: height - style.headerTitleYInset,
            width: style.closeButtonWidth,
            height: style.headerButtonHeight
        )
        clearButton?.frame = NSRect(
            x: style.panelWidth - style.clearTrailing,
            y: height - style.headerTitleYInset,
            width: style.clearButtonWidth,
            height: style.headerButtonHeight
        )
        segmented?.frame = NSRect(
            x: style.segmentedX,
            y: height - style.segmentedYInset,
            width: style.segmentedWidth,
            height: style.segmentedHeight
        )
        countLabel?.frame = NSRect(
            x: style.countX,
            y: height - style.countYInset,
            width: style.countWidth,
            height: style.countHeight
        )
        searchField?.frame = NSRect(
            x: style.searchX,
            y: height - style.segmentedYInset,
            width: style.panelWidth - style.searchX - style.searchTrailing,
            height: style.searchHeight
        )
        listScroll?.frame = NSRect(
            x: style.scrollX,
            y: style.scrollY,
            width: style.panelWidth - style.scrollX * 2,
            height: height - style.headerHeight - style.scrollY - style.scrollBottomGap
        )
        content.needsDisplay = true
        refresh()
        log("[InputBubble] history style applied live", fields: ["style": style.id])
    }

    private func refresh() {
        guard let listScroll else { return }
        let style = InputBubbleStyleCatalog.effectiveStyle()
        let visible = currentVisibleEntries()
        let queryBlank = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        countLabel?.stringValue = visible.isEmpty
            ? (queryBlank ? "暂无记录" : "无匹配")
            : "\(visible.count) 条 · \(scope == .currentWindow ? "本窗" : "全部")"

        // B203：重排（展开/删除/搜索）保留视口，不再跳回顶部
        let previousOffset = listScroll.contentView.bounds.origin.y
        let contentWidth = listScroll.frame.width
        let rowWidth = contentWidth - style.rowWidthInset
        let totalHeight = visible.reduce(0) {
            $0 + HistoryRowView.height(isExpanded: $1.at == expandedID, style: style) + style.rowSpacing
        }
        let document = NSView(frame: NSRect(
            x: 0,
            y: 0,
            width: contentWidth,
            height: max(totalHeight + style.rowListPad, listScroll.frame.height)
        ))
        document.wantsLayer = true

        var y = document.frame.height
        for entry in visible {
            let expanded = entry.at == expandedID
            let rowHeight = HistoryRowView.height(isExpanded: expanded, style: style)
            y -= rowHeight + style.rowSpacing
            let row = HistoryRowView(entry: entry, isExpanded: expanded, width: rowWidth, style: style)
            // B385：行字号随主题（现查生效主题；主题热切换时面板整表重建走同源）
            row.themeSpec = InputBubbleThemeCatalog.activeTheme()
            row.styleSpec = style
            row.frame.origin = NSPoint(x: style.rowX, y: y + style.rowYOffset)
            row.onToggleExpand = { [weak self] in
                guard let self else { return }
                self.expandedID = self.expandedID == entry.at ? nil : entry.at
                self.refresh()
            }
            row.onCopy = { [weak self] in
                self?.copyToPasteboard(entry.text)
            }
            row.onFill = { [weak self] in
                self?.fill(entry.text)
            }
            row.onDelete = { [weak self] in
                InputBubbleHistoryStore.shared.remove(at: entry.at)
                if self?.expandedID == entry.at { self?.expandedID = nil }
                self?.refresh()
                self?.showToast("已删除 1 条 ✓")
            }
            document.addSubview(row)
        }
        listScroll.documentView = document
        let maxOffset = max(document.frame.height - listScroll.contentSize.height, 0)
        listScroll.contentView.bounds.origin.y = min(max(previousOffset, 0), maxOffset)
        listScroll.reflectScrolledClipView(listScroll.contentView)
    }

    // MARK: 动作

    private func copyToPasteboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        showToast("已复制全文 ✓")
        log("[InputBubble] history copied", fields: ["length": String(text.count)])
    }

    private func fill(_ text: String) {
        guard let fillHandler else {
            showToast("气泡已关闭，无法填充")
            return
        }
        fillHandler(text)
        close()
    }

    private func showToast(_ message: String) {
        toastLabel?.stringValue = message
        toastWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.toastLabel?.stringValue = ""
        }
        toastWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: item)
    }

    // MARK: 清空本视图（B203 两段确认：首点武装 3s，第二点执行；只清当前过滤结果）

    private func clearVisibleEntries() {
        guard clearArmed else {
            armClear()
            return
        }
        disarmClear()
        let doomed = currentVisibleEntries()
        guard !doomed.isEmpty else {
            showToast("没有可清空的记录")
            return
        }
        let doomedIDs = Set(doomed.map(\.at))
        InputBubbleHistoryStore.shared.remove { doomedIDs.contains($0.at) }
        expandedID = nil
        refresh()
        showToast("已清空 \(doomed.count) 条 ✓")
        log("[InputBubble] history cleared", fields: [
            "count": String(doomed.count),
            "scope": String(describing: scope),
            "queryBlank": String(searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        ])
    }

    private func armClear() {
        clearArmed = true
        clearButton?.title = "确认清空"
        clearButton?.needsDisplay = true
        let item = DispatchWorkItem { [weak self] in self?.disarmClear() }
        clearDisarmWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: item)
    }

    private func disarmClear() {
        clearDisarmWorkItem?.cancel()
        clearDisarmWorkItem = nil
        guard clearArmed else { return }
        clearArmed = false
        clearButton?.title = "清空"
        clearButton?.needsDisplay = true
    }

    // MARK: 事件监视（⌘Y 同键收回；Esc：搜索有词先清词、否则关面板；点面板与气泡之外关）

    private func installMonitors() {
        removeMonitors()
        let keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }
            // B204：⌘Y 与气泡侧同键同义——面板开着时收回（toggle 闭环，两侧互斥接收）
            if InputBubbleHistoryPanelKeyPlan.isHistoryPanelToggle(keyCode: event.keyCode, flags: event.modifierFlags) {
                self.close()
                return nil
            }
            guard event.keyCode == UInt16(kVK_Escape) else { return event }
            // B203：正在搜索框打字时第一档 Esc 只清搜索词，再按才关面板
            if let field = self.searchField,
               !field.stringValue.isEmpty,
               field.currentEditor() != nil {
                field.stringValue = ""
                self.searchQuery = ""
                self.refresh()
                return nil
            }
            self.close()
            return nil
        }
        if let keyMonitor { monitors.append(keyMonitor) }
        let clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, self.isVisible else { return event }
            // 点面板自身与气泡（含其历史钮）不关——气泡历史钮自持 toggle 语义
            if event.window !== self.panel, event.window !== InputBubbleController.shared.panel {
                self.close()
            }
            return event
        }
        if let clickMonitor { monitors.append(clickMonitor) }
    }

    private func removeMonitors() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
    }

    // MARK: 定位（锚气泡：先右后左，双轴夹进所在屏可视区）

    private func origin(anchorFrame: CGRect, panelSize: NSSize, visibleFrame: CGRect, margin: CGFloat = 8) -> NSPoint {
        Self.panelOrigin(anchorFrame: anchorFrame, panelSize: panelSize, visibleFrame: visibleFrame, margin: margin)
    }

    /// 面板定位决策（纯函数，B242 提纯 Runner 直测）：X 先贴气泡右侧 margin（默认 8pt），右侧放不下
    /// 改左侧，再放不下夹进可视区；Y 贴气泡顶沿对齐后双轴夹进可视区（上下各留 margin）。
    static func panelOrigin(anchorFrame: CGRect, panelSize: NSSize, visibleFrame: CGRect, margin: CGFloat = 8) -> NSPoint {
        let rightX = anchorFrame.maxX + margin
        let leftX = anchorFrame.minX - margin - panelSize.width
        let x = rightX + panelSize.width <= visibleFrame.maxX
            ? rightX
            : max(min(leftX, visibleFrame.maxX - panelSize.width), visibleFrame.minX)
        let topY = anchorFrame.maxY - panelSize.height
        let y = min(max(topY, visibleFrame.minY + margin), visibleFrame.maxY - panelSize.height - margin)
        return NSPoint(x: x, y: y)
    }

    private func containingVisibleFrame(of anchorFrame: CGRect) -> CGRect {
        // 与输入气泡共用同一包含判定/回落链（CoordinateKit.cocoaVisibleFrame）：
        // 中心点所在屏 → 主屏（origin .zero 契约，不用焦点屏 NSScreen.main）。
        CoordinateKit.cocoaVisibleFrame(containing: anchorFrame)
    }
}

// MARK: - 搜索框实时过滤（B203：输入即刷；查询变化后展开态不再有意义，一并复位）
//         B204：搜索框回车=填充第一条可见记录（⌘Y→搜索→Enter 全键盘闭环）

extension InputBubbleHistoryPanelController: NSTextFieldDelegate {
    func controlTextDidChange(_ obj: Notification) {
        guard let field = obj.object as? NSTextField, field === searchField else { return }
        searchQuery = field.stringValue
        expandedID = nil
        refresh()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard control === searchField,
              commandSelector == #selector(NSResponder.insertNewline(_:)) else { return false }
        // 空列表：消费回车不动作（不往搜索框插换行、面板留着继续改词）
        guard let target = InputBubbleHistoryPanelKeyPlan.fillTarget(visible: currentVisibleEntries()) else {
            return true
        }
        fill(target.text)
        return true
    }
}

// MARK: - 面板内容底（奶油暖底 + 圆角 + 描边，气泡卡片同款语系）

final class HistoryPanelContentView: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        wantsLayer = true
        layer?.cornerRadius = resolveBubbleTheme(effectiveAppearance).theme.cornerRadius
        layer?.masksToBounds = false
    }

    override func draw(_ dirtyRect: NSRect) {
        // B384：面板底与气泡卡片同主题（0.98 不透明加重，面板叠在窗口上更实）
        let (theme, isDark) = resolveBubbleTheme(effectiveAppearance)
        let radius = theme.cornerRadius
        let background = theme.panelBackground(dark: isDark)
        let border = theme.borderColor(dark: isDark)
        let path = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
        background.setFill()
        path.fill()
        border.setStroke()
        path.lineWidth = theme.panelBorderWidth
        path.stroke()
    }
}
