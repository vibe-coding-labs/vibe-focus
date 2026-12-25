import AppKit
import SwiftUI
@testable import VibeFocusKit

// Tests/Runner/RunnerInputBubbleMarkdownTests.swift — 输入气泡 Markdown 编辑器形态
// （Typora 式输入即渲染，2026-09-20）直测：
// 偏好双形态回环/非法值回落/切换通知、面板构建指纹真值表、块级解析状态机
// （标题/围栏/引用/列表/分隔线）、行内认领（粗/斜/码/删除线/链接，非重叠）、
// 渲染契约（源码逐字一致 + 属性落点）、超长诚实降级、打字属性（块基样式继承 /
// 回车回正文 / 围栏续码）、视图层 string setter 与 didChangeText 渲染触发、
// 设置页选择行双态渲染。
// 真机域（真面板热重建、键击语义）归 env-gated E2E 通道（RunnerBubblePanelE2ETests 先例）。

extension RunnerHarness {

    /// 字体符号特征断言助手
    private func hasTrait(_ font: NSFont?, _ trait: NSFontDescriptor.SymbolicTraits) -> Bool {
        guard let font else { return false }
        return font.fontDescriptor.symbolicTraits.contains(trait)
    }

    private func font(at text: NSAttributedString, _ location: Int) -> NSFont? {
        text.attribute(.font, at: location, effectiveRange: nil) as? NSFont
    }

    func runInputBubbleMarkdownTests() {
        print("\n=== InputBubble Markdown Editor (2026-09-20) ===")

        // ===== A. 偏好：双形态回环 / 非法 raw 回落 / 切换通知 =====
        do {
            let savedRaw = UserDefaults.standard.object(forKey: "inputBubbleEditorKind")
            defer {
                if let savedRaw {
                    UserDefaults.standard.set(savedRaw, forKey: "inputBubbleEditorKind")
                } else {
                    UserDefaults.standard.removeObject(forKey: "inputBubbleEditorKind")
                }
            }
            UserDefaults.standard.removeObject(forKey: "inputBubbleEditorKind")
            check("mdPref: 默认形态 = plain（保持现行行为）", InputBubblePreferences.editorKind == .plain)

            InputBubblePreferences.editorKind = .markdown
            check("mdPref: 写读回环 markdown", InputBubblePreferences.editorKind == .markdown)

            UserDefaults.standard.set("bogus", forKey: "inputBubbleEditorKind")
            check("mdPref: 非法 raw 手写回落 plain", InputBubblePreferences.editorKind == .plain)

            // 切换通知：值真变才发（同步 post，观察旗标立即可读）
            UserDefaults.standard.set("plain", forKey: "inputBubbleEditorKind")
            final class FiredBox: @unchecked Sendable { var count = 0 }
            let fired = FiredBox()
            let token = NotificationCenter.default.addObserver(
                forName: InputBubblePreferences.editorKindDidChangeNotification, object: nil, queue: nil
            ) { _ in fired.count += 1 }
            defer { NotificationCenter.default.removeObserver(token) }
            InputBubblePreferences.editorKind = .markdown
            InputBubblePreferences.editorKind = .markdown  // 同值写不广播
            check("mdPref: 切换通知真变才发（2 次写 1 次 fire）", fired.count == 1)
        }

        // ===== B. 面板构建指纹真值表 =====
        do {
            let size = NSSize(width: 480, height: 150)
            let creamTheme = InputBubbleThemeFingerprint(themeID: "cream", appearance: .system)
            let fp = InputBubblePanelBuildPlan.Fingerprint(
                size: size, submitOnEnter: false, editorKind: .plain,
                theme: creamTheme, styleID: "standard")
            func rebuild(_ built: InputBubblePanelBuildPlan.Fingerprint?,
                         _ probeSize: NSSize = size, submitOnEnter: Bool = false,
                         editorKind: InputBubbleEditorKind = .plain,
                         theme: InputBubbleThemeFingerprint = creamTheme,
                         styleID: String = "standard") -> Bool {
                InputBubblePanelBuildPlan.needsRebuild(
                    built: built, size: probeSize, submitOnEnter: submitOnEnter,
                    editorKind: editorKind, theme: theme, styleID: styleID)
            }
            check("mdFingerprint: 全同 → 不重建", !rebuild(fp))
            check("mdFingerprint: 无指纹 → 重建", rebuild(nil))
            check("mdFingerprint: 编辑器形态变化 → 重建", rebuild(fp, editorKind: .markdown))
            check("mdFingerprint: 尺寸变化 → 重建", rebuild(fp, NSSize(width: 500, height: 150)))
            check("mdFingerprint: 回车语义变化 → 重建", rebuild(fp, submitOnEnter: true))
            check("mdFingerprint: 主题 id 变化 → 重建（下次唤起初建样式取新主题）",
                  rebuild(fp, theme: InputBubbleThemeFingerprint(themeID: "sakura", appearance: .system)))
            check("mdFingerprint: 强制外观变化 → 重建",
                  rebuild(fp, theme: InputBubbleThemeFingerprint(themeID: "cream", appearance: .dark)))
            // B385：版式样式 id 变化 → 下次唤起重建（开面板期间走热重排不重建）
            check("mdFingerprint: 版式样式变化 → 重建", rebuild(fp, styleID: "compact"))
            check("mdFingerprint: 样式同 id 仅其它维度不变 → 不重建", !rebuild(fp, styleID: "standard"))
        }

        // ===== C. 块级解析 =====
        do {
            check("mdBlock: # = 1 级", MarkdownLiveRenderPlan.headingLevel(ofLine: "# 标题") == 1)
            check("mdBlock: ###### = 6 级", MarkdownLiveRenderPlan.headingLevel(ofLine: "###### 六") == 6)
            check("mdBlock: ####### 不是标题（7 个 #）", MarkdownLiveRenderPlan.headingLevel(ofLine: "####### 七") == nil)
            check("mdBlock: #无空格不是标题", MarkdownLiveRenderPlan.headingLevel(ofLine: "#标签") == nil)
            check("mdBlock: 空 # 是标题（空内容）", MarkdownLiveRenderPlan.headingLevel(ofLine: "#") == 1)
            check("mdBlock: 前导空白容忍", MarkdownLiveRenderPlan.headingLevel(ofLine: "  ## 二") == 2)
            check("mdBlock: 普通文本不是标题", MarkdownLiveRenderPlan.headingLevel(ofLine: "正文") == nil)

            check("mdBlock: 围栏 ``` 识别", MarkdownLiveRenderPlan.isFenceMarker("```"))
            check("mdBlock: 围栏带语言 ```swift", MarkdownLiveRenderPlan.isFenceMarker("```swift"))
            check("mdBlock: 围栏前导空白", MarkdownLiveRenderPlan.isFenceMarker("  ```"))
            check("mdBlock: `` 不是围栏", !MarkdownLiveRenderPlan.isFenceMarker("``"))

            check("mdBlock: --- 是分隔线", MarkdownLiveRenderPlan.isHorizontalRule("---"))
            check("mdBlock: *** 是分隔线", MarkdownLiveRenderPlan.isHorizontalRule("* * *"))
            check("mdBlock: -- 不是分隔线", !MarkdownLiveRenderPlan.isHorizontalRule("--"))
            check("mdBlock: -x- 不是分隔线", !MarkdownLiveRenderPlan.isHorizontalRule("-x-"))

            check("mdBlock: >␣ 引用标记 2", MarkdownLiveRenderPlan.quoteMarkerLength(ofLine: "> 引") == 2)
            check("mdBlock: > 空格变体标记 2", MarkdownLiveRenderPlan.quoteMarkerLength(ofLine: "> x") == 2)
            check("mdBlock: >紧贴内容标记 1", MarkdownLiveRenderPlan.quoteMarkerLength(ofLine: ">x") == 1)
            check("mdBlock: 非引用返回 0", MarkdownLiveRenderPlan.quoteMarkerLength(ofLine: "正文") == 0)

            check("mdList: - 标记 2", MarkdownLiveRenderPlan.listItemMarkerLength(ofLine: "- 项") == 2)
            check("mdList: * 标记 2", MarkdownLiveRenderPlan.listItemMarkerLength(ofLine: "* 项") == 2)
            check("mdList: 1. 标记 3", MarkdownLiveRenderPlan.listItemMarkerLength(ofLine: "1. 项") == 3)
            check("mdList: 12) 标记 4", MarkdownLiveRenderPlan.listItemMarkerLength(ofLine: "12) 项") == 4)
            check("mdList: -无空格不是列表", MarkdownLiveRenderPlan.listItemMarkerLength(ofLine: "-项") == 0)
            check("mdList: 正文不是列表", MarkdownLiveRenderPlan.listItemMarkerLength(ofLine: "正文") == 0)
            // T2 回归锁（2026-12-25）：标记后空白容 tab（与 BubbleListContinuationPlan
            // 的 space/tab 口径一致）；数字只认 ASCII（此前 isNumber 放行全角数字但
            // Int() 解析失败，形成「渲染认列表、回车不续接」双口径漂移）。
            check("mdList: tab 分隔视为列表（-\\t / 1.\\t）",
                  MarkdownLiveRenderPlan.listItemMarkerLength(ofLine: "-\tx") == 2
                  && MarkdownLiveRenderPlan.listItemMarkerLength(ofLine: "1.\tx") == 3)
            check("mdList: 全角数字不算列表（对齐 B383 续接口径）",
                  MarkdownLiveRenderPlan.listItemMarkerLength(ofLine: "１. x") == 0
                  && MarkdownLiveRenderPlan.listItemMarkerLength(ofLine: "١. x") == 0)
            // T2 回归锁：裸 # 标题标记长度（此前固定 level+1=2，文末无换行时
            // markerLength 超过行实际长度 → render 的 addAttribute 越界崩溃）
            check("mdBlock: 裸 # 标题标记长 1（不得套 level+1）",
                  MarkdownLiveRenderPlan.headingMarkerLength(ofLine: "#") == 1)
            check("mdBlock: `# ` 标记长 2、`## 二` 长 3、`  ## 二` 长 5",
                  MarkdownLiveRenderPlan.headingMarkerLength(ofLine: "# ") == 2
                  && MarkdownLiveRenderPlan.headingMarkerLength(ofLine: "## 二") == 3
                  && MarkdownLiveRenderPlan.headingMarkerLength(ofLine: "  ## 二") == 5)
        }

        // ===== D. 块状态机：围栏跨行 + 序列锁定 =====
        do {
            let source = "# 标题\n正文\n```\n**不解析**\n```\n> 引用\n- 列表\n---\n"
            let spans = MarkdownLiveRenderPlan.blockSpans(for: source)
            let kinds: [MarkdownLiveRenderPlan.BlockKind] = [
                .heading(level: 1), .paragraph, .fenceMarker, .codeLine, .fenceMarker,
                .quote, .listItem(markerLength: 2), .hr
            ]
            check("mdSpans: 八行块序列逐一锁定（含围栏内不解析）",
                  spans.map(\.kind) == kinds)
            check("mdSpans: 标题标记长 2", spans[0].markerLength == 2)
            check("mdSpans: 引用标记长 2", spans[5].markerLength == 2)
            check("mdSpans: 围栏无标记", spans[2].markerLength == 0 && spans[4].markerLength == 0)

            check("mdFenceOpen: 闭合围栏 → false",
                  !MarkdownLiveRenderPlan.isFenceOpen(atEndOf: "```\ncode\n```\n"))
            check("mdFenceOpen: 未闭合围栏 → true",
                  MarkdownLiveRenderPlan.isFenceOpen(atEndOf: "```\ncode\n"))
        }

        // ===== E. 行内认领：范围锁定 + 非重叠 =====
        do {
            let spans = MarkdownLiveRenderPlan.inlineSpans(in: "**粗** _斜_ `码` ~~删~~ [链](http://x)", baseLocation: 100)
            // 认领序 = 正则模式序（code > link > bold > strike > italic）
            let kinds: [MarkdownLiveRenderPlan.InlineKind] = [.code, .link, .bold, .strike, .italic]
            check("mdInline: 五类认领齐且序稳定", spans.map(\.kind) == kinds)
            check("mdInline: 坐标偏移到全文（baseLocation=100）",
                  spans.allSatisfy { $0.range.location >= 100 })
            var noOverlap = true
            for i in 0..<spans.count {
                for j in (i + 1)..<spans.count where NSIntersectionRange(spans[i].range, spans[j].range).length > 0 {
                    noOverlap = false
                }
            }
            check("mdInline: 五类 range 互不重叠", noOverlap)

            let boldFirst = MarkdownLiveRenderPlan.inlineSpans(in: "*斜* 与 **粗**", baseLocation: 0)
            check("mdInline: *斜* 与 **粗** 相邻各得其所（bold 模式先认领）",
                  boldFirst.map(\.kind) == [.bold, .italic])

            let code = MarkdownLiveRenderPlan.inlineSpans(in: "`**not**`", baseLocation: 0)
            check("mdInline: 行内码优先，内部 ** 不认", code.map(\.kind) == [.code])

            let wordUnderscore = MarkdownLiveRenderPlan.inlineSpans(in: "snake_case_word", baseLocation: 0)
            check("mdInline: 词内下划线不认斜体", wordUnderscore.isEmpty)
        }

        // ===== F. 渲染契约：源码逐字一致 + 属性落点 =====
        do {
            let source = "# 大标题\n## 二级**加粗**\n正文 _斜体_ 与 `代码` 以及 ~~删除~~ 和 [链接](https://example.com)\n> 引用行\n```\nfenced_code\n```\n- 列表项\n"
            let rendered = MarkdownLiveRenderPlan.render(source)
            check("mdRender: 契约——字符串逐字一致（注入语义不变）", rendered.string == source)

            let lines = source.components(separatedBy: "\n")
            var loc = 0
            var lineStarts: [Int] = []
            for line in lines {
                lineStarts.append(loc)
                loc += (line as NSString).length + 1
            }
            // h1 行：20pt 粗体
            let h1 = font(at: rendered, lineStarts[0] + 2)
            check("mdRender: h1 = 20pt 粗体", h1?.pointSize == 20 && hasTrait(h1, .bold))
            // h2 行：17pt；行内 **加粗** 继承 h2 尺寸再叠粗
            let h2 = font(at: rendered, lineStarts[1] + 3)
            check("mdRender: h2 = 17pt 粗体", h2?.pointSize == 17 && hasTrait(h2, .bold))
            let h2Bold = font(at: rendered, lineStarts[1] + 7)
            check("mdRender: h2 内 **加粗** 保持 h2 尺寸", h2Bold?.pointSize == 17 && hasTrait(h2Bold, .bold))
            // 斜体
            let italic = font(at: rendered, lineStarts[2] + 4)
            check("mdRender: _斜体_ 有 italic 特征", hasTrait(italic, .italic))
            // 行内码：Menlo + 底色
            let codeLoc = lineStarts[2] + 11
            let codeFont = font(at: rendered, codeLoc)
            check("mdRender: `代码` = Menlo", codeFont?.familyName == "Menlo")
            check("mdRender: `代码` 有底色",
                  (rendered.attribute(.backgroundColor, at: codeLoc, effectiveRange: nil) as? NSColor) != nil)
            // 删除线
            var strikeFound = false
            rendered.enumerateAttribute(.strikethroughStyle, in: rendered.fullRange) { value, _, _ in
                if let v = value as? Int, v != 0 { strikeFound = true }
            }
            check("mdRender: ~~删除~~ 有删除线", strikeFound)
            // 链接：下划线
            var linkFound = false
            rendered.enumerateAttribute(.underlineStyle, in: rendered.fullRange) { value, _, _ in
                if let v = value as? Int, v != 0 { linkFound = true }
            }
            check("mdRender: [链接]() 有下划线", linkFound)
            // 围栏行 Menlo
            let fence = font(at: rendered, lineStarts[4])
            check("mdRender: 围栏内代码行 = Menlo", fence?.familyName == "Menlo")
            // 围栏内 ** 不认粗体（Menlo 且无 bold）
            check("mdRender: 围栏内 **字面量** 不认粗体",
                  font(at: rendered, lineStarts[4] + 2)?.familyName == "Menlo"
                  && !hasTrait(font(at: rendered, lineStarts[4] + 2), .bold))
            // 正文行基样式 13pt
            check("mdRender: 正文 13pt", font(at: rendered, lineStarts[2])?.pointSize == 13)
            // 动态色：前景色存在（深浅跟随由 NSColor dynamic provider 承担，不做颜色相等断言）
            check("mdRender: 前景色全程有值",
                  (rendered.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor) != nil)
        }

        // ===== F2. T2 回归锁：裸 # 行渲染不越界（2026-12-25 修复前 macOS 抛
        // NSRangeException / Linux SIGSEGV） =====
        do {
            let bare = MarkdownLiveRenderPlan.render("#")
            check("mdRender: 裸 # 渲染不崩且长度 1", bare.length == 1 && bare.string == "#")
            let bareMulti = MarkdownLiveRenderPlan.render("#\n##")
            check("mdRender: 多行裸标题渲染不崩", bareMulti.string == "#\n##" && bareMulti.length == 4)
        }

        // ===== G. 超长诚实降级 =====
        do {
            let long = String(repeating: "a **b** ", count: 7000)  // 63k > cap 50k
            let rendered = MarkdownLiveRenderPlan.render(long)
            check("mdRender: 超长降级仍字符串一致", rendered.string == long)
            var anyBold = false
            rendered.enumerateAttribute(.font, in: rendered.fullRange) { value, _, _ in
                if hasTrait(value as? NSFont, .bold) { anyBold = true }
            }
            check("mdRender: 超长不渲染（无粗体样式）", !anyBold)
        }

        // ===== H. 打字属性：块基样式继承 / 回车回正文 / 围栏续码 =====
        do {
            let src = "# 标题\n正文\n```\ncode\n```\n"
            let heading = MarkdownLiveRenderPlan.typingAttributes(for: src, cursorLocation: 2)
            check("mdTyping: 标题行打字继承 h1 字体",
                  (heading[.font] as? NSFont)?.pointSize == 20)
            let body = MarkdownLiveRenderPlan.typingAttributes(for: src, cursorLocation: 6)
            check("mdTyping: 正文行打字 13pt",
                  (body[.font] as? NSFont)?.pointSize == 13)
            let inFence = MarkdownLiveRenderPlan.typingAttributes(for: src, cursorLocation: 13)
            check("mdTyping: 围栏内打字 = Menlo",
                  (inFence[.font] as? NSFont)?.familyName == "Menlo")
            // 尾随 \n 后（光标在文末新空行）：围栏已闭合 → 回正文
            let afterEnd = MarkdownLiveRenderPlan.typingAttributes(for: src, cursorLocation: src.count)
            check("mdTyping: 围栏闭合后新行回正文",
                  (afterEnd[.font] as? NSFont)?.pointSize == 13
                  && (afterEnd[.font] as? NSFont)?.familyName != "Menlo")
            // 围栏未闭合时文末新行续代码
            let open = "```\ncode\n"
            let openEnd = MarkdownLiveRenderPlan.typingAttributes(for: open, cursorLocation: open.count)
            check("mdTyping: 围栏未闭合新行续 Menlo",
                  (openEnd[.font] as? NSFont)?.familyName == "Menlo")
            // 空文本
            let empty = MarkdownLiveRenderPlan.typingAttributes(for: "", cursorLocation: 0)
            check("mdTyping: 空文本回正文基样式", (empty[.font] as? NSFont)?.pointSize == 13)
        }

        // ===== I. 视图层：string setter 与 didChangeText 渲染触发 =====
        do {
            let tv = MarkdownBubbleTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 80))
            tv.string = "# Hi"
            check("mdView: string setter 触发渲染（h1 20pt）",
                  font(at: tv.textStorage ?? NSAttributedString(), 2)?.pointSize == 20)
            check("mdView: 渲染不改字符串", tv.string == "# Hi")

            // 用户编辑路径模拟：storage 变更 + didChangeText（真实路径 keyDown→insertText 同入口）
            tv.textStorage?.append(NSAttributedString(string: "\n**粗了**"))
            tv.didChangeText()
            // B385 根因存档（2026-12-22 macOS 26 runner 实况）：该断言曾两轮红——
            // 渲染后 loc8 字体为 `.AppleSystemUIFontMedium` 且 traits 无 bold；
            // 根因是主题化后正文改走 weight API 系统字体，convert/derive 都拿不到
            // .bold（修复 = boldFont 按字体类别分流到 boldSystemFont）。修后实测
            // `.AppleSystemUIFontBold` / bold=true（run 51087090973 日志）。
            check("mdView: didChangeText 补渲染（新行粗体生效）",
                  hasTrait(font(at: tv.textStorage ?? NSAttributedString(), 8), .bold))
            check("mdView: 补渲染后字符串一致", tv.string == "# Hi\n**粗了**")

            // 打字属性跟随：光标移到标题行 → typingAttributes = h1 字体
            tv.setSelectedRange(NSRange(location: 2, length: 0))
            tv.applyLiveRender()
            check("mdView: 光标在标题行 → 新输入继承 h1",
                  (tv.typingAttributes[.font] as? NSFont)?.pointSize == 20)
        }

        // ===== J. 设置页「编辑器形态」行：双态渲染出图 =====
        do {
            let savedRaw = UserDefaults.standard.object(forKey: "inputBubbleEditorKind")
            defer {
                if let savedRaw {
                    UserDefaults.standard.set(savedRaw, forKey: "inputBubbleEditorKind")
                } else {
                    UserDefaults.standard.removeObject(forKey: "inputBubbleEditorKind")
                }
            }
            let view = SettingsView()
            for kind in [InputBubbleEditorKind.plain, .markdown] {
                UserDefaults.standard.set(kind.rawValue, forKey: "inputBubbleEditorKind")
                let renderer = ImageRenderer(content: view.inputBubbleSection)
                check("mdSettings: 编辑器形态行 \(kind.rawValue) 渲染出图", renderer.nsImage != nil)
            }
        }

        runBubbleListContinuationTests()
    }

    // MARK: - B383 列表自动编号 / 回车续接（2026-12-20）

    /// 纯逻辑口径 + 视图层真实编辑路径（shouldChangeText/replaceCharacters/didChangeText）。
    /// 回归锁语义：任何新增「回车改走 doCommandBy 或别的换行路径」的分支若绕过
    /// insertListContinuationIfAppropriate，正文段断言即翻红。
    private func runBubbleListContinuationTests() {
        typealias Plan = BubbleListContinuationPlan

        // ===== K1. 标记解析（与 MarkdownLiveRenderPlan 列表口径对齐） =====
        do {
            let ordered = Plan.marker(prefix: "1. item")
            check("listPlan: `1. ` 有序标记解析（数字 1 / 点号 / 前缀长 3）",
                  ordered?.kind == .ordered(number: 1, punctuation: ".") && ordered?.prefixLength == 3)
            let parenMarker = Plan.marker(prefix: "12) x")
            check("listPlan: `12) ` 右括号变体解析（数字 12 / 前缀长 4）",
                  parenMarker?.kind == .ordered(number: 12, punctuation: ")")
                  && parenMarker?.prefixLength == 4)
            check("listPlan: `  - ` 前导空白保留", Plan.marker(prefix: "  - x")?.indent == "  ")
            check("listPlan: `1.` 无空白不是列表", Plan.marker(prefix: "1.item") == nil)
            check("listPlan: 标记后紧跟行尾（`1.`）不算列表（对齐渲染口径）",
                  Plan.marker(prefix: "1.") == nil && Plan.marker(prefix: "-") == nil)
            check("listPlan: `-x` 无空白不是列表", Plan.marker(prefix: "-x") == nil)
            check("listPlan: `1234567890.` 十位不是列表（对齐渲染口径）",
                  Plan.marker(prefix: "1234567890. x") == nil)
            check("listPlan: 正文不是列表", Plan.marker(prefix: "正文 1. x") == nil)
            check("listPlan: 空行不是列表", Plan.marker(prefix: "") == nil)
        }

        // ===== K2. 回车续接计划：纯函数真值表 =====
        do {
            check("listPlan: `1. foo` 行尾回车 → 插入 `\\n2. `",
                  Plan.planForReturn(source: "1. foo", cursorLocation: 6) == .insert(text: "\n2. "))
            check("listPlan: `9. foo` → `10. `（进位后两位编号）",
                  Plan.planForReturn(source: "9. foo", cursorLocation: 6) == .insert(text: "\n10. "))
            check("listPlan: `1) foo` 保留右括号变体 → `2) `",
                  Plan.planForReturn(source: "1) foo", cursorLocation: 6) == .insert(text: "\n2) "))
            check("listPlan: `- foo` → `- `（无序沿用同符号）",
                  Plan.planForReturn(source: "- foo", cursorLocation: 5) == .insert(text: "\n- "))
            check("listPlan: `  * foo` 缩进照搬 → `  * `",
                  Plan.planForReturn(source: "  * foo", cursorLocation: 7) == .insert(text: "\n  * "))
            check("listPlan: 行中回车（拆行）不续接",
                  Plan.planForReturn(source: "1. foo", cursorLocation: 4) == .none)
            check("listPlan: 文本行不续接",
                  Plan.planForReturn(source: "正文", cursorLocation: 2) == .none)
            check("listPlan: `1.item` 非列表不续接",
                  Plan.planForReturn(source: "1.item", cursorLocation: 6) == .none)
            check("listPlan: 空列表项 `1. ` 命中退出列表（判据独立于续接）",
                  Plan.shouldExitList(context: Plan.lineContext(source: "1. ", cursorLocation: 3)))
            check("listPlan: 空无序项 `- ` 命中退出列表",
                  Plan.shouldExitList(context: Plan.lineContext(source: "- ", cursorLocation: 2)))
            check("listPlan: 含内容的列表项不是退出",
                  !Plan.shouldExitList(context: Plan.lineContext(source: "1. a", cursorLocation: 4)))
            check("listPlan: 行中光标不触发退出",
                  !Plan.shouldExitList(context: Plan.lineContext(source: "1. ", cursorLocation: 1)))
            check("listPlan: 空列表项续接计划仍为插入（视图层先判退出）",
                  Plan.planForReturn(source: "1. ", cursorLocation: 3) == .insert(text: "\n2. "))
            check("listPlan: 多行文本中光标在第二行列表续接（lineStart 偏移正确）",
                  Plan.planForReturn(source: "前言\n3. 第三", cursorLocation: 9)
                  == .insert(text: "\n4. "))
            check("listPlan: 上文空列表项退出时 lineStart 同步",
                  Plan.shouldExitList(context: Plan.lineContext(source: "前言\n1. ", cursorLocation: 6))
                  && Plan.lineContext(source: "前言\n1. ", cursorLocation: 6).lineStart == 3)
            check("listPlan: 光标越界夹回（文末回车）",
                  Plan.planForReturn(source: "1. abc", cursorLocation: 999) == .insert(text: "\n2. "))
            check("listPlan: 行上下文定位（第二行列号）",
                  Plan.lineContext(source: "abc\ndef", cursorLocation: 5)
                  == Plan.LineContext(lineStart: 4, cursorInLine: 1, line: "def"))
            check("listPlan: 行上下文定位（文末换行后空行）",
                  Plan.lineContext(source: "abc\n", cursorLocation: 4)
                  == Plan.LineContext(lineStart: 4, cursorInLine: 0, line: ""))
            // T2 回归锁（2026-12-25）：CRLF 文本行尾带 \r，而 NSTextView 段落末尾
            // 光标停在 \r\n 之前 → 原先 cursorInLine != line.utf16.count 恒成立，
            // CRLF 文档列表续接/退出全部失效。修复：lineContext 剥掉行尾 \r。
            check("listPlan: CRLF 文本行尾光标续接",
                  Plan.planForReturn(source: "1. foo\r\n2. bar", cursorLocation: 6)
                  == .insert(text: "\n2. "))
            check("listPlan: CRLF 空列表项退出列表",
                  Plan.shouldExitList(context: Plan.lineContext(source: "1. \r\n", cursorLocation: 3)))
            check("listPlan: CRLF 行内容剥掉 \\r",
                  Plan.lineContext(source: "1. foo\r\n", cursorLocation: 6).line == "1. foo")
        }

        // ===== K3. 视图层真实编辑路径：NSTextView 消费回车并改写文本 =====
        do {
            let tv = InputBubbleTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 60))
            tv.string = "1. foo"
            tv.setSelectedRange(NSRange(location: 6, length: 0))
            check("listView: 有序行尾回车消费键位", tv.insertListContinuationIfAppropriate())
            check("listView: 文本落为 `1. foo\\n2. `", tv.string == "1. foo\n2. ")
            check("listView: 光标落在新标记之后", tv.selectedRange() == NSRange(location: 10, length: 0))

            tv.string = "- a"
            tv.setSelectedRange(NSRange(location: 3, length: 0))
            check("listView: 无序行尾回车沿用同符号", tv.insertListContinuationIfAppropriate())
            check("listView: 文本落为 `- a\\n- `", tv.string == "- a\n- ")

            tv.string = "普通文本"
            tv.setSelectedRange(NSRange(location: 4, length: 0))
            check("listView: 非列表返回 false（调用方走默认换行）",
                  !tv.insertListContinuationIfAppropriate())

            tv.string = "1. foo"
            tv.setSelectedRange(NSRange(location: 0, length: 6))
            check("listView: 有选区不套模板（交给文本系统替换）",
                  !tv.insertListContinuationIfAppropriate())

            tv.string = "1. "
            tv.setSelectedRange(NSRange(location: 3, length: 0))
            check("listView: 空列表项回车退出列表", tv.insertListContinuationIfAppropriate())
            check("listView: 空列表项退化为空行且光标在行首",
                  tv.string == "" && tv.selectedRange() == NSRange(location: 0, length: 0))

            // T3 未覆盖行补齐（2026-12-25）：delegate 拒绝编辑（shouldChangeText=false）
            // → 已消费键位但不落编辑（返回 true、文本不变）。
            final class RejectingDelegate: NSObject, NSTextViewDelegate {
                func textView(_ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange,
                              replacementString: String?) -> Bool { false }
            }
            let rejectDelegate = RejectingDelegate()
            tv.delegate = rejectDelegate
            defer { tv.delegate = nil }
            tv.string = "1. foo"
            tv.setSelectedRange(NSRange(location: 6, length: 0))
            check("listView: delegate 拒绝编辑 → 消费键位且文本不变",
                  tv.insertListContinuationIfAppropriate() && tv.string == "1. foo")
        }

        // ===== K4. Markdown 视图：续接后的新行仍走实时渲染 =====
        do {
            let md = MarkdownBubbleTextView(frame: NSRect(x: 0, y: 0, width: 250, height: 80))
            md.string = "1. **粗** 项"
            md.setSelectedRange(NSRange(location: (md.string as NSString).length, length: 0))
            check("listMd: Markdown 视图有序续接消费", md.insertListContinuationIfAppropriate())
            check("listMd: 源码续接为 `\\n2. `（字符串逐字可预期）",
                  md.string == "1. **粗** 项\n2. ")
            // B385 根因存档（同 mdView 段）：修后 loc4 = `.AppleSystemUIFontBold` /
            // bold=true；行内声明范围 (loc: 3, len: 5) 与认领序一致（run 51087090973）。
            check("listMd: 续接后实时渲染仍生效（首行粗体特征保留）",
                  hasTrait(font(at: md.textStorage ?? NSAttributedString(), 4), .bold))
            // T3 未覆盖行：refreshTheme 入口（主题热切换后控制器调用）直接可调且不崩。
            md.refreshTheme()
            check("listMd: refreshTheme 后文本仍一致且渲染未崩",
                  md.string == "1. **粗** 项\n2. ")
        }

        // ===== K5. 控制器键位臂：Enter 换行 → 续接；⇧Enter 委托 → 续接 =====
        // 注意：本段绝不能让 .submit/.pasteOnly 真的走 submit(mode:)——那会 orderOut
        // 面板、写剪贴板、激活目标进程，在真机上会把文本注入用户前台窗。提交语义
        // 只做 resolveEnterAction 纯决策断言；行为级闭环归 env-gated E2E 域。
        do {
            let controller = InputBubbleController.shared
            let savedPhase = controller.phase
            let savedTextView = controller.textView
            let savedSubmitOnEnter = InputBubblePreferences.submitOnEnter

            // 每个场景都用独立 textView（复用它会残留上一场景的 delegate 回调）
            func freshTextView(_ text: String) -> InputBubbleTextView {
                let tv = InputBubbleTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 60))
                tv.string = text
                controller.textView = tv
                return tv
            }

            // --- 5a. Enter=换行语义（默认）：handleEnter 的 else 臂 ---
            InputBubblePreferences.submitOnEnter = false
            controller.phase = .open
            do {
                let tv = freshTextView("2. x")
                tv.setSelectedRange(NSRange(location: 4, length: 0))
                controller.handleEnter(commandHeld: false)
                check("listCtl: Enter 换行臂续编号", tv.string == "2. x\n3. ")
                let tv2 = freshTextView("纯文本")
                tv2.setSelectedRange(NSRange(location: 3, length: 0))
                controller.handleEnter(commandHeld: false)
                check("listCtl: 非列表行回车落默认换行", tv2.string == "纯文本\n")
            }

            // --- 5b. ⇧Enter 走 doCommandBy 委托：与 Enter 同语义续接 ---
            do {
                let tv = freshTextView("7. z")
                tv.setSelectedRange(NSRange(location: 4, length: 0))
                check("listCtl: ⇧Enter 委托路径同样续编号（消费=true）",
                      controller.textView(tv, doCommandBy: #selector(NSResponder.insertNewline(_:))))
                check("listCtl: ⇧Enter 续接结果 `7. z\n8. `", tv.string == "7. z\n8. ")
                let plain = freshTextView("正文")
                plain.setSelectedRange(NSRange(location: 2, length: 0))
                check("listCtl: 非列表 ⇧Enter 委托返回 false（落默认换行）",
                      !controller.textView(plain, doCommandBy: #selector(NSResponder.insertNewline(_:))))
            }

            // --- 5c. 提交语义纯决策：编辑器不得夹带续接 ---
            check("listCtl: ⌘Enter 默认解析为提交（不走续接）",
                  InputBubbleKeyPlan.resolveEnterAction(commandHeld: true, submitOnEnter: false) == .submit)
            check("listCtl: submitOnEnter 时 Enter=提交、⌘Enter=仅粘贴",
                  InputBubbleKeyPlan.resolveEnterAction(commandHeld: false, submitOnEnter: true) == .submit
                  && InputBubbleKeyPlan.resolveEnterAction(commandHeld: true, submitOnEnter: true) == .pasteOnly)
            check("listCtl: 默认 Enter 解析 nil（换行语义→走续接）",
                  InputBubbleKeyPlan.resolveEnterAction(commandHeld: false, submitOnEnter: false) == nil)

            // --- 5d. 非 open 态一律早退（不留光标改动） ---
            controller.phase = .idle
            do {
                let tv = freshTextView("1. x")
                tv.setSelectedRange(NSRange(location: 4, length: 0))
                controller.handleEnter(commandHeld: false)
                check("listCtl: 非 open 态 handleEnter 早退", tv.string == "1. x")
            }

            controller.phase = savedPhase
            controller.textView = savedTextView
            InputBubblePreferences.submitOnEnter = savedSubmitOnEnter
        }
    }
}

private extension NSAttributedString {
    var fullRange: NSRange { NSRange(location: 0, length: length) }
}
