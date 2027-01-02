// SettingsView+InputBubbleSection.swift
// VibeFocus — 设置页「输入气泡」区块（B133/B162）
// 配置项：功能开关 / 唤起快捷键 / 聚焦自动弹出 / 移到主屏自动弹出 / 提交后自动归位（B176）/
// 气泡宽度 / 高度 / 回车默认行为 / 默认前缀。
// 偏好存取唯一事实源在 InputBubblePreferences（clamp 归一），本视图只做镜像与写穿；
// @State 镜像驱动行内数值即时刷新（UserDefaults 非 SwiftUI 可观察，不能直绑）。

import AppKit
import Combine
import SwiftUI

// MARK: - 输入气泡

extension SettingsView {

    var inputBubbleSection: some View {
        InputBubbleSectionView()
    }
}

private struct InputBubbleSectionView: View {
    @EnvironmentObject private var hotKeyManager: HotKeyManager
    @State private var enabled = InputBubblePreferences.isEnabled
    @State private var width = InputBubblePreferences.bubbleWidth
    @State private var height = InputBubblePreferences.bubbleHeight
    @State private var submitOnEnter = InputBubblePreferences.submitOnEnter
    @State private var editorKind = InputBubblePreferences.editorKind
    @State private var autoShowOnFocus = InputBubblePreferences.autoShowOnFocus
    @State private var autoShowOnMoveToMain = InputBubblePreferences.autoShowOnMoveToMain
    @State private var autoRestoreOnSubmit = InputBubblePreferences.autoRestoreOnSubmit
    @State private var autoHide = InputBubblePreferences.autoHide
    @State private var defaultPrefix = InputBubblePreferences.defaultPrefix
    @State private var historyLimit = InputBubblePreferences.historyLimit
    @State private var historyCount = 0
    // B384 主题样式
    @State private var themeID = InputBubblePreferences.themeID
    @State private var appearanceOverride = InputBubblePreferences.appearanceOverride
    @State private var themeWarnings: [String] = []
    @State private var themeReloadTick = 0
    // B385 版式样式（与主题正交）
    @State private var styleID = InputBubblePreferences.styleID
    @State private var styleWarnings: [String] = []
    @State private var styleReloadTick = 0
    @State private var bubbleHotKeyDisplay = InputBubblePreferences.hotKey.displayString
    /// 录制失败时强制 ShortcutRecorderButton 重建回显当前生效组合键（NSViewRepresentable
    /// 同值 @State 不触发 updateNSView）
    @State private var recorderSeed = UUID()

    private var isDefaultBubbleHotKey: Bool {
        InputBubblePreferences.hotKey == InputBubbleHotKeyPlan.defaultConfig
    }

    /// 候选并入当前生效值（外部 defaults 写过非候选值时 Picker 选中项不空白）
    private var limitChoices: [Int] {
        Array(Set(InputBubblePreferences.historyLimitChoices + [InputBubblePreferences.historyLimit])).sorted()
    }

    var body: some View {
        SettingsCard(
            title: "输入气泡",
            subtitle: "SSH 远程会话逐键回显卡顿的对症通道：快捷键（默认 ⌃X）唤起本地气泡打字，一次性注入终端；输入按目标窗保留，拖动位置也会记住。气泡右下角可直接拖拽调大小，与下方尺寸设置实时联动。",
            icon: "text.bubble"
        ) {
            SettingsRow(
                title: "启用输入气泡",
                detail: "关闭后唤起快捷键不再响应（功能整体停用）。"
            ) {
                Toggle("", isOn: $enabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .onChange(of: enabled) { newValue in
                        InputBubblePreferences.isEnabled = newValue
                    }
            }

            Divider()

            SettingsRow(
                title: "唤起快捷键",
                detail: "默认 ⌃X，点击录制后按下新组合键；与主开关/摆位键冲突时气泡自动让位。"
            ) {
                HStack(spacing: 8) {
                    ShortcutRecorderView(displayedShortcut: bubbleHotKeyDisplay) { hotKey in
                        if let error = hotKeyManager.applyBubbleShortcut(hotKey) {
                            hotKeyManager.shortcutStatusMessage = error
                            hotKeyManager.shortcutStatusIsError = true
                            NSSound.beep()
                        }
                        bubbleHotKeyDisplay = InputBubblePreferences.hotKey.displayString
                        recorderSeed = UUID()
                    }
                    .frame(width: 150)
                    .id(recorderSeed)

                    if !isDefaultBubbleHotKey {
                        Button {
                            hotKeyManager.resetBubbleShortcut()
                            bubbleHotKeyDisplay = InputBubblePreferences.hotKey.displayString
                            recorderSeed = UUID()
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                        }
                        .buttonStyle(.bordered)
                        .help("恢复默认 ⌃X")
                    }
                }
                .disabled(!enabled)
            }

            Divider()

            SettingsRow(
                title: "聚焦会话自动弹出",
                detail: "焦点落到正在运行 Claude 的终端窗时，气泡自动出现（无需按快捷键）。"
            ) {
                Toggle("", isOn: $autoShowOnFocus)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(!enabled)
                    .onChange(of: autoShowOnFocus) { newValue in
                        InputBubblePreferences.autoShowOnFocus = newValue
                    }
            }

            Divider()

            SettingsRow(
                title: "移回主屏自动弹出",
                detail: "终端窗从其它屏幕跨到主屏时，若窗口挂着活跃 Claude 会话（⌃Q 拉回或会话结束自动拉回）气泡自动出现。无会话的普通终端窗与外部来源的移动不弹。"
            ) {
                Toggle("", isOn: $autoShowOnMoveToMain)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(!enabled)
                    .onChange(of: autoShowOnMoveToMain) { newValue in
                        InputBubblePreferences.autoShowOnMoveToMain = newValue
                    }
            }

            Divider()

            SettingsRow(
                title: "编辑器形态",
                detail: "多行文本 = 现行纯文本编辑；Markdown 实时预览 = Typora 式输入即渲染（标题/粗体/代码块等边输入边上样式，语法标记保留，提交的仍是 Markdown 源文本，注入语义不变）。改动立即生效，气泡开着时自动热切换。两种形态都支持列表自动编号：行尾回车时 `1. 项` 自动接 `2. `、`- 项` 自动接 `- `，空列表项再回车即退出列表。"
            ) {
                Picker("", selection: $editorKind) {
                    Text("多行文本").tag(InputBubbleEditorKind.plain)
                    Text("Markdown 实时预览").tag(InputBubbleEditorKind.markdown)
                }
                .labelsHidden()
                .frame(width: 190)
                .disabled(!enabled)
                .onChange(of: editorKind) { newValue in
                    InputBubblePreferences.editorKind = newValue
                }
            }

            Divider()

            // B384：主题样式（内置多套 + 用户自定义 JSON；强制外观预览）
            SettingsRow(
                title: "气泡主题",
                detail: "内置奶油暖底/樱花淡粉/深夜蓝调/终端绿字/纸墨黑白/中性灰调/高对比无障碍/护眼暖阳/森系/莫兰迪大地，也可自定义：在 ~/.vibefocus/bubble-themes.json 写一套主题（示例模板为同目录 bubble-themes.example.json，复制改名即可），点「刷新自定义主题」后出现在下拉框。语法标记保留、只换配色与字体，提交语义不变；切换立即生效，气泡开着时热套用。"
            ) {
                HStack(spacing: 8) {
                    Picker("", selection: $themeID) {
                        ForEach(availableThemeIDs, id: \.self) { id in
                            Text(themeDisplayName(id)).tag(id)
                        }
                    }
                    // 刷新按钮改了 themeReloadTick → 选项列表随文件内容重建（新加主题立即可选）
                    .id(themeReloadTick)
                    .labelsHidden()
                    .frame(width: 150)
                    .disabled(!enabled)
                    .onChange(of: themeID) { newValue in
                        InputBubblePreferences.themeID = newValue
                    }
                    Button("刷新自定义主题") {
                        _ = InputBubbleThemeCatalog.reloadUserThemes()
                        themeWarnings = InputBubbleThemeCatalog.userThemeWarnings
                        themeReloadTick += 1
                        if !availableThemeIDs.contains(themeID) { themeID = "cream" }
                    }
                    .buttonStyle(.bordered)
                    .help(InputBubbleThemeFiles.themesPath())
                }
            }

            SettingsRow(
                title: "外观策略",
                detail: "跟随系统默认；选「始终亮色 / 始终暗色」会用对应槽的颜色渲染气泡，便于在任意外观下预览一套主题（不改系统设置，只影响气泡与历史面板）。"
            ) {
                Picker("", selection: $appearanceOverride) {
                    ForEach(ThemeAppearanceOverride.allCases, id: \.self) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .labelsHidden()
                .frame(width: 120)
                .disabled(!enabled)
                .onChange(of: appearanceOverride) { newValue in
                    InputBubblePreferences.appearanceOverride = newValue
                }
            }

            themePreview

            // B385：版式样式预览（留白/底栏高度/描边随样式即时变化，与主题正交）
            stylePreview

            if !themeWarnings.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(themeWarnings.prefix(4), id: \.self) { warning in
                        Text("⚠︎ " + warning)
                            .font(.system(size: 11))
                            .foregroundStyle(VibeColors.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            Divider()

            // B385：版式样式（留白/底栏高度/控件显隐/行距；与主题独立组合）
            SettingsRow(
                title: "版式样式",
                detail: "与主题独立组合：主题定配色，样式定留白与控件。内置标准/紧凑/宽松/极简/宽松宽屏/紧凑密集；也可在 ~/.vibefocus/bubble-styles.json 写一套（模板 bubble-styles.example.json），点「刷新自定义样式」后出现。切换立即重排，气泡开着时不丢输入。"
            ) {
                HStack(spacing: 8) {
                    Picker("", selection: $styleID) {
                        ForEach(availableStyleIDs, id: \.self) { id in
                            Text(styleDisplayName(id)).tag(id)
                        }
                    }
                    .id(styleReloadTick)
                    .labelsHidden()
                    .frame(width: 150)
                    .disabled(!enabled)
                    .onChange(of: styleID) { newValue in
                        InputBubblePreferences.styleID = newValue
                    }
                    Button("刷新自定义样式") {
                        _ = InputBubbleStyleCatalog.reloadUserStyles()
                        styleWarnings = InputBubbleStyleCatalog.userStyleWarnings
                        styleReloadTick += 1
                        if !availableStyleIDs.contains(styleID) { styleID = "standard" }
                    }
                    .buttonStyle(.bordered)
                    .help(InputBubbleStyleFiles.stylesPath())
                }
            }

            if !styleWarnings.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(styleWarnings.prefix(4), id: \.self) { warning in
                        Text("⚠︎ " + warning)
                            .font(.system(size: 11))
                            .foregroundStyle(VibeColors.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            Divider()

            SettingsRow(
                title: "气泡自动隐藏",
                detail: "开启后点击其它位置气泡即隐藏（旧行为）。默认关闭=气泡绑定终端窗：失焦不消失，跟随窗口移动（主副屏切换、拖动都跟随），点气泡可继续输入，用右上角 ✕ / Esc / 快捷键关闭。"
            ) {
                Toggle("", isOn: $autoHide)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(!enabled)
                    .onChange(of: autoHide) { newValue in
                        InputBubblePreferences.autoHide = newValue
                    }
            }

            Divider()

            SettingsRow(
                title: "历史上限",
                detail: "输入历史保留最近 N 条（当前 \(historyCount) 条），超出自动淘汰最旧，另有 30 天过期兜底。改动立即生效并裁剪现有历史。"
            ) {
                Picker("", selection: $historyLimit) {
                    ForEach(limitChoices, id: \.self) { choice in
                        Text("最近 \(choice) 条").tag(choice)
                    }
                }
                .labelsHidden()
                .frame(width: 150)
                .disabled(!enabled)
                .onAppear { historyCount = InputBubbleHistoryStore.shared.entries().count }
                .onChange(of: historyLimit) { newValue in
                    InputBubblePreferences.historyLimit = newValue
                    InputBubbleHistoryStore.shared.applyLimitChange()
                    historyCount = InputBubbleHistoryStore.shared.entries().count
                }
            }

            Divider()

            SettingsRow(
                title: "提交后自动归位",
                detail: "气泡发送后把窗还原到移动前的原位（如副屏），焦点跟着窗一起回去；直接在终端里回车不会拽窗（你正盯着回复呢）。"
            ) {
                Toggle("", isOn: $autoRestoreOnSubmit)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(!enabled)
                    .onChange(of: autoRestoreOnSubmit) { newValue in
                        InputBubblePreferences.autoRestoreOnSubmit = newValue
                    }
            }

            Divider()

            SettingsRow(
                title: "气泡宽度",
                detail: "唤起时气泡的宽度（320–720 pt）"
            ) {
                HStack(spacing: 8) {
                    DraggableSlider(
                        value: $width,
                        minValue: InputBubblePreferences.widthRange.min,
                        maxValue: InputBubblePreferences.widthRange.max,
                        step: InputBubblePreferences.widthRange.step
                    )
                    .frame(width: 120)
                    .disabled(!enabled)
                    Text("\(Int(width))")
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 34)
                }
                .onChange(of: width) { newValue in
                    InputBubblePreferences.bubbleWidth = newValue
                }
            }

            Divider()

            SettingsRow(
                title: "气泡高度",
                detail: "唤起时气泡的高度（100–300 pt）"
            ) {
                HStack(spacing: 8) {
                    DraggableSlider(
                        value: $height,
                        minValue: InputBubblePreferences.heightRange.min,
                        maxValue: InputBubblePreferences.heightRange.max,
                        step: InputBubblePreferences.heightRange.step
                    )
                    .frame(width: 120)
                    .disabled(!enabled)
                    Text("\(Int(height))")
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 34)
                }
                .onChange(of: height) { newValue in
                    InputBubblePreferences.bubbleHeight = newValue
                }
            }

            Divider()

            SettingsRow(
                title: "回车即提交",
                detail: "默认关闭：Enter 换行、⌘Enter 注入并提交；开启后 Enter 注入并提交、⌘Enter 仅粘贴。"
            ) {
                Toggle("", isOn: $submitOnEnter)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(!enabled)
                    .onChange(of: submitOnEnter) { newValue in
                        InputBubblePreferences.submitOnEnter = newValue
                    }
            }

            Divider()

            SettingsRow(
                title: "默认前缀",
                detail: "气泡打开时预填的文本（如「/goal 」），适合重复性输入；可随时清空或修改。"
            ) {
                TextField("例如：/goal ", text: $defaultPrefix)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 160)
                    .font(.system(size: 12, design: .monospaced))
                    .disabled(!enabled)
                    .onChange(of: defaultPrefix) { newValue in
                        InputBubblePreferences.defaultPrefix = newValue
                    }
                }
        }
        .onAppear {
            InputBubbleThemeCatalog.reloadUserThemes()
            themeWarnings = InputBubbleThemeCatalog.userThemeWarnings
            if !availableThemeIDs.contains(themeID) { themeID = InputBubbleThemeCatalog.activeTheme().id }
            InputBubbleStyleCatalog.reloadUserStyles()
            styleWarnings = InputBubbleStyleCatalog.userStyleWarnings
            if !availableStyleIDs.contains(styleID) { styleID = InputBubbleStyleCatalog.activeStyle().id }
        }
        .onReceive(
            NotificationCenter.default.publisher(for: InputBubblePreferences.themeDidChangeNotification)
                .receive(on: RunLoop.main)
        ) { _ in
            themeID = InputBubblePreferences.themeID
        }
        .onReceive(
            NotificationCenter.default.publisher(for: InputBubblePreferences.styleDidChangeNotification)
                .receive(on: RunLoop.main)
        ) { _ in
            styleID = InputBubblePreferences.styleID
        }
        // T3：用户主题/样式文件热重载 → 设置页同步刷新告警与候选项（无需点刷新）
        .onReceive(
            NotificationCenter.default.publisher(for: .inputBubbleUserFilesDidReload)
                .receive(on: RunLoop.main)
        ) { _ in
            themeWarnings = InputBubbleThemeCatalog.userThemeWarnings
            styleWarnings = InputBubbleStyleCatalog.userStyleWarnings
            themeReloadTick += 1
            styleReloadTick += 1
            if !availableThemeIDs.contains(themeID) { themeID = "cream" }
            if !availableStyleIDs.contains(styleID) { styleID = "standard" }
        }
        // B175：气泡拖拽落账（或他处写偏好）→ 镜像 @State 回写，滑杆实时跟随。
        // 同值回写不触发 onChange，联动回路自然收敛。
        .onReceive(
            NotificationCenter.default.publisher(for: InputBubblePreferences.sizeDidChangeNotification)
                .receive(on: RunLoop.main)
        ) { _ in
            width = InputBubblePreferences.bubbleWidth
            height = InputBubblePreferences.bubbleHeight
        }
    }

    // MARK: B384 主题：候选清单 / 预览 / 名称

    /// 内置 + 已加载的自定义主题 id（当前选中值若不在清单里也并入，防空白选中）
    private var availableThemeIDs: [String] {
        let ids = InputBubbleThemeCatalog.allThemes.map(\.id)
        return ids.contains(themeID) ? ids : ids + [themeID]
    }

    /// B385：内置 + 已加载的自定义样式 id（同上防空白）
    private var availableStyleIDs: [String] {
        let ids = InputBubbleStyleCatalog.allStyles.map(\.id)
        return ids.contains(styleID) ? ids : ids + [styleID]
    }

    private func styleDisplayName(_ id: String) -> String {
        if let style = InputBubbleStyleCatalog.allStyles.first(where: { $0.id == id }) {
            return style.isBuiltin ? style.name : style.name + "（自定义）"
        }
        return id
    }

    private func themeDisplayName(_ id: String) -> String {
        if let theme = InputBubbleThemeCatalog.allThemes.first(where: { $0.id == id }) {
            return theme.isBuiltin ? theme.name : theme.name + "（自定义）"
        }
        return id
    }

    /// 版式样式预览条：同一套主题下，左侧输入区留白与底栏高度随样式变化。
    private var stylePreview: some View {
        let style = InputBubbleStyleCatalog.effectiveStyle(themeID: themeID, styleID: styleID)
        let theme = InputBubbleThemeCatalog.activeTheme(id: themeID)
        let isDark = InputBubbleThemeCatalog.isDark(
            appearance: NSApp.effectiveAppearance, override: appearanceOverride)
        let card = Color(nsColor: theme.cardBackground(dark: isDark))
        let border = Color(nsColor: theme.borderColor(dark: isDark))
        let ink = Color(nsColor: theme.textColor(dark: isDark))
        let accent = Color(nsColor: theme.accentColor(dark: isDark))
        let scale: CGFloat = 0.6  // 小样缩放：真实 pt 按比例映射到 40pt 高预览
        return HStack(spacing: 12) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: theme.cornerRadius * scale, style: .continuous)
                    .fill(card)
                    .overlay(
                        RoundedRectangle(cornerRadius: theme.cornerRadius * scale, style: .continuous)
                            .strokeBorder(style.borderWidth > 0 ? border : Color.clear,
                                          lineWidth: style.borderWidth * scale)
                    )
                // 输入区：x/y 留白与滚动区高度都取样式
                Text("输入区")
                    .font(.system(size: 9))
                    .foregroundStyle(ink)
                    .padding(.leading, style.contentInsetX * scale)
                    .padding(.top, style.contentTopGap * scale)
                // 底栏：高度、左右留白、控件显隐与提交钮位置
                HStack(spacing: style.controlGap * scale) {
                    if style.showHistoryButton {
                        Text("历史").font(.system(size: 8)).foregroundStyle(accent)
                    }
                    if style.showHint {
                        Text("提示文案").font(.system(size: 8)).foregroundStyle(ink.opacity(0.7))
                    }
                    Spacer()
                    RoundedRectangle(cornerRadius: 3)
                        .fill(accent)
                        .frame(width: 26, height: 10)
                        .overlay(Text("提交").font(.system(size: 7)).foregroundStyle(.white))
                    if style.showResizeGrip {
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 7))
                            .foregroundStyle(ink.opacity(0.5))
                    }
                }
                .padding(.horizontal, style.barInsetX * scale)
                .frame(height: style.barHeight * scale)
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .frame(width: 240, height: 40)
            Text(style.name)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }

    /// 主题预览条：底色/描边/文字/强调色的即时观感（小样，不动真实气泡）
    private var themePreview: some View {
        let theme = InputBubbleThemeCatalog.activeTheme(id: themeID)
        let appearance = NSApp.effectiveAppearance
        let isDark = InputBubbleThemeCatalog.isDark(
            appearance: appearance, override: appearanceOverride)
        let card = Color(nsColor: theme.cardBackground(dark: isDark))
        let border = Color(nsColor: theme.borderColor(dark: isDark))
        let ink = Color(nsColor: theme.textColor(dark: isDark))
        let accent = Color(nsColor: theme.accentColor(dark: isDark))
        return HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
                .fill(card)
                .overlay(
                    RoundedRectangle(cornerRadius: theme.cornerRadius, style: .continuous)
                        .strokeBorder(border, lineWidth: 1)
                )
                .overlay(alignment: .bottomTrailing) {
                    Capsule()
                        .fill(accent)
                        .frame(width: 34, height: 12)
                        .padding(8)
                }
                .overlay(alignment: .leading) {
                    Text(theme.summary)
                        .font(.system(size: 11))
                        .foregroundStyle(ink)
                        .lineLimit(2)
                        .padding(10)
                }
                .frame(width: 240, height: 56)
            Text(isDark ? "暗色槽预览" : "亮色槽预览")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }
}
