import AppKit
import Foundation

// Sources/Bubble/MarkdownLiveRenderPlan.swift — 输入气泡 Markdown 编辑器形态
// （Typora 式输入即渲染，2026-09-20）。纯解析 + 属性组装唯一事实源（Runner 直测）：
// 块级（ATX 标题 / 围栏代码块 / 引用 / 列表 / 分隔线）按行状态机；行内（粗体/斜体/
// 行内代码/删除线/链接）按正则非重叠认领（code > link > bold > strike > italic）。
//
// 设计红线：
// - 源码字符串零改动，只换属性——提交给终端的仍是 Markdown 源文本，注入语义
//   与纯文本模式完全一致（草稿/历史/↑↓ 翻阅全走原通道）；
// - 语法标记保留并弱化显示（# / > / - 等淡色）——NSTextView 无隐藏字符通道，
//   隐藏标记需自定义布局器（选区/IME 风险面大），弱化显示是 Obsidian Live
//   Preview 同款折中；
// - 颜色一律 dynamic provider（深浅色自动跟随，无需重渲染）；字号/字体是静态
//   属性，断言面稳定；
// - 超长文本诚实降级为纯文本（保打字流畅），阈值下不做任何截断。

enum MarkdownLiveRenderPlan {

    /// 渲染长度上限（utf16 单位）：超出跳过实时渲染（保留可编辑纯文本）。
    static let renderLengthCap = 50_000

    // MARK: - 块级解析

    enum BlockKind: Equatable {
        case paragraph
        case heading(level: Int)      // ATX #~######（要求 # 后跟空白或行尾）
        case quote
        case listItem(markerLength: Int)
        case hr
        case fenceMarker              // ``` 行（开/闭围栏本身）
        case codeLine                 // 围栏内代码行
    }

    struct BlockSpan: Equatable {
        /// 整行 range（含行尾换行符，NSString 坐标）
        let range: NSRange
        let kind: BlockKind
        /// 行首语法标记长度（#␣ / >␣ / -␣ 等）——渲染时弱化显示
        let markerLength: Int
    }

    /// ATX 标题级别：# 数 1~6 且后面跟空白或行尾；####### 与 #foo 都不是标题。
    static func headingLevel(ofLine line: String) -> Int? {
        let trimmed = line.drop { $0 == " " || $0 == "\t" }
        guard trimmed.hasPrefix("#") else { return nil }
        var level = 0
        for ch in trimmed {
            if ch == "#" { level += 1 } else { break }
        }
        guard (1...6).contains(level) else { return nil }
        let rest = trimmed.dropFirst(level)
        return rest.isEmpty || rest.first == " " || rest.first == "\t" ? level : nil
    }

    /// ATX 标题的「行首语法标记」utf16 长度：前导空白 + # 数 + 紧跟的一个空白。
    /// 必须按实际内容计算——裸 `#`（行尾无空格、文末无换行）时只有 1，不能套
    /// `level + 1`（否则 render 的 addAttribute 越界：macOS NSRangeException /
    /// Linux SIGSEGV，2026-12-25 T2 复现）。
    static func headingMarkerLength(ofLine line: String) -> Int {
        guard let level = headingLevel(ofLine: line) else { return 0 }
        let ns = line as NSString
        let trimmed = line.drop { $0 == " " || $0 == "\t" }
        let leading = ns.length - (trimmed as NSString).length
        let rest = trimmed.dropFirst(level)
        let hasSpace = rest.first == " " || rest.first == "\t"
        return leading + level + (hasSpace ? 1 : 0)
    }

    /// 围栏标记行：``` 开头（前导空白容忍；只认反引号围栏，~~~ 不支持——诚实窄域）。
    static func isFenceMarker(_ line: String) -> Bool {
        let trimmed = line.drop { $0 == " " || $0 == "\t" }
        return trimmed.hasPrefix("```")
    }

    /// 分隔线：--- / *** / ___（≥3 个同种字符，中间可夹空白）。
    static func isHorizontalRule(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.count >= 3, let first = t.first, first == "-" || first == "*" || first == "_" else { return false }
        return t.allSatisfy { $0 == first || $0 == " " || $0 == "\t" }
    }

    /// 引用标记长度（> 或 >␣；返回 0 = 非引用）。
    static func quoteMarkerLength(ofLine line: String) -> Int {
        var leading = 0
        for ch in line {
            if ch == " " || ch == "\t" { leading += 1 } else { break }
        }
        let rest = line.dropFirst(leading)
        guard rest.hasPrefix(">") else { return 0 }
        return rest.dropFirst().hasPrefix(" ") ? leading + 2 : leading + 1
    }

    /// 列表标记长度（- * + 或 1. / 1)，标记后须跟空白（空格或 tab）；返回 0 = 非列表行）。
    /// 数字只认 ASCII 0-9（CommonMark 口径，且与 BubbleListContinuationPlan 的
    /// Int(digits) 解析对齐——此前 isNumber 认全角数字但 Int() 解析失败，造成双口径漂移）。
    static func listItemMarkerLength(ofLine line: String) -> Int {
        var leading = 0
        for ch in line {
            if ch == " " || ch == "\t" { leading += 1 } else { break }
        }
        let rest = line.dropFirst(leading)
        guard let first = rest.first else { return 0 }
        if first == "-" || first == "*" || first == "+" {
            guard let blank = rest.dropFirst().first else { return 0 }
            return (blank == " " || blank == "\t") ? leading + 2 : 0
        }
        let digits = rest.prefix { $0 >= "0" && $0 <= "9" }
        if (1...9).contains(digits.count) {
            let after = rest.dropFirst(digits.count)
            if let punct = after.first, punct == "." || punct == ")",
               let blank = after.dropFirst().first, blank == " " || blank == "\t" {
                return leading + digits.count + 2
            }
        }
        return 0
    }

    /// 全文块分类状态机：每行恰产出一个 span（含空行=paragraph）；围栏态跨行持续。
    static func blockSpans(for source: String) -> [BlockSpan] {
        var spans: [BlockSpan] = []
        let ns = source as NSString
        var inFence = false
        var loc = 0
        while loc < ns.length {
            let lineRange = ns.lineRange(for: NSRange(location: loc, length: 0))
            let content = stripTrailingNewline(ns.substring(with: lineRange))
            func append(_ kind: BlockKind, markerLength: Int = 0) {
                spans.append(BlockSpan(range: lineRange, kind: kind, markerLength: markerLength))
            }
            if isFenceMarker(content) {
                append(.fenceMarker)
                inFence.toggle()
            } else if inFence {
                append(.codeLine)
            } else if let level = headingLevel(ofLine: content) {
                append(.heading(level: level), markerLength: headingMarkerLength(ofLine: content))
            } else if quoteMarkerLength(ofLine: content) > 0 {
                append(.quote, markerLength: quoteMarkerLength(ofLine: content))
            } else if isHorizontalRule(content) {
                append(.hr)
            } else if listItemMarkerLength(ofLine: content) > 0 {
                append(.listItem(markerLength: listItemMarkerLength(ofLine: content)),
                       markerLength: listItemMarkerLength(ofLine: content))
            } else {
                append(.paragraph)
            }
            let next = NSMaxRange(lineRange)
            if next <= loc { break }  // 零推进防御（NSString lineRange 恒含换行，理论不可达）
            loc = next
        }
        return spans
    }

    /// 读完最后一行后是否仍处于未闭合围栏内（打字属性判定用）。
    static func isFenceOpen(atEndOf source: String) -> Bool {
        var inFence = false
        let ns = source as NSString
        var loc = 0
        while loc < ns.length {
            let lineRange = ns.lineRange(for: NSRange(location: loc, length: 0))
            if isFenceMarker(stripTrailingNewline(ns.substring(with: lineRange))) {
                inFence.toggle()
            }
            let next = NSMaxRange(lineRange)
            if next <= loc { break }
            loc = next
        }
        return inFence
    }

    private static func stripTrailingNewline(_ line: String) -> String {
        var content = line
        if content.hasSuffix("\n") { content.removeLast() }
        if content.hasSuffix("\r") { content.removeLast() }
        return content
    }

    // MARK: - 行内解析

    enum InlineKind: Equatable {
        case code, link, bold, italic, strike
    }

    struct InlineSpan: Equatable {
        /// range 已偏移到全文坐标（含 baseLocation）
        let range: NSRange
        let kind: InlineKind
    }

    /// 行内语法认领：先到先得、重叠丢弃（`code` 内不再认粗体等）；
    /// baseLocation = 行内容在全文中的起点（跳过块标记后）。
    static func inlineSpans(in content: String, baseLocation: Int) -> [InlineSpan] {
        let ns = content as NSString
        guard ns.length > 0 else { return [] }
        let full = NSRange(location: 0, length: ns.length)
        let patterns: [(String, InlineKind)] = [
            ("`[^`\\n]+`", .code),
            ("\\[[^\\]\n]*\\]\\([^)\n]*\\)", .link),
            ("\\*\\*[^*\\n]+\\*\\*", .bold),
            ("__[^_\\n]+__", .bold),
            ("~~[^~\\n]+~~", .strike),
            ("\\*[^*\\n]+\\*", .italic),
            ("(?<![A-Za-z0-9_])_[^_\n]+_(?![A-Za-z0-9_])", .italic)
        ]
        var claimed: [NSRange] = []
        var spans: [InlineSpan] = []
        for (pattern, kind) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for match in regex.matches(in: content, range: full) {
                let r = match.range
                guard r.length > 0,
                      !claimed.contains(where: { NSIntersectionRange($0, r).length > 0 }) else { continue }
                claimed.append(r)
                spans.append(InlineSpan(
                    range: NSRange(location: baseLocation + r.location, length: r.length),
                    kind: kind
                ))
            }
        }
        return spans
    }

    // MARK: - 样式事实源

    static let headingFontSizes: [Int: CGFloat] = [1: 20, 2: 17, 3: 15, 4: 14, 5: 13, 6: 12]

    /// B384：主题解析上下文。默认 = 现查生效主题（取色走 draw 期 appearance 解析）；
    /// 显式传入（测试/预览渲染）零全局态。
    struct ThemeContext: Equatable {
        let theme: InputBubbleThemeSpec
        let isDark: Bool
        /// 正文等 UI 字号倍数（主题 font.size / 13）——Markdown 各级标题按比例缩放
        var scale: CGFloat {
            let size = CGFloat(theme.font.size ?? 13)
            return size / 13
        }

        /// 现查生效主题（NSApp/主题目录都是主线程约束 → @MainActor）。
        /// 非隔离的渲染纯函数要用它必须先申明主线程上下文；Runner/预览走显式
        /// `render(_:theme:)` 零全局态。
        @MainActor static func current() -> ThemeContext {
            let resolved = InputBubbleThemeCatalog.resolvedTheme(for: NSApp.effectiveAppearance)
            return ThemeContext(theme: resolved.theme, isDark: resolved.dark)
        }
    }

    @MainActor static var baseFont: NSFont { baseFont(theme: ThemeContext.current()) }
    static func baseFont(theme: ThemeContext) -> NSFont { theme.theme.font(role: .body) }
    @MainActor static var codeFont: NSFont {
        codeFont(theme: ThemeContext.current())
    }
    static func codeFont(theme: ThemeContext) -> NSFont {
        let base = baseFont(theme: theme)
        if let family = theme.theme.resolvedCodeFontFamily(), !family.isEmpty,
           let named = NSFont(name: family, size: base.pointSize) {
            return named
        }
        return NSFont.userFixedPitchFont(ofSize: base.pointSize) ?? base
    }

    @MainActor static func headingFont(level: Int) -> NSFont { headingFont(level: level, theme: ThemeContext.current()) }
    static func headingFont(level: Int, theme: ThemeContext) -> NSFont {
        // B384：倍率按「实际可用的正文字号」算——主题 font.size 若是整数，
        // 命名字体可能被取整（12.5→13），此时以系统对同字号的实际落点为准
        //（系统字体一般不做取整，主题里的 12.5 会原样生效）。
        let size = theme.theme.headingFontSizeBase(forLevel: level) * theme.scale
        return theme.theme.headingIsSemibold(level: level)
            ? NSFont.systemFont(ofSize: size, weight: .semibold)
            : NSFont.boldSystemFont(ofSize: size)
    }

    /// 粗体变体（B385 实测校准）：macOS 26 上「用 weight API 造的系统字体」
    ///（如 font(role:.body) 的产物 `.AppleSystemUIFontMedium`）**符号特征恒不含
    /// .bold**——derive/convert 两条路径都拿不到，而 `NSFont.boldSystemFont`
    /// 带 .bold（h1 断言长期全过的原因）。故秩序为：
    /// 原字体已带 bold → 原样；命名字体族 → derive（保家族）→ 系统粗体兜底；
    /// 系统 UI 字体 → 直接 `boldSystemFont`（同字号换脸，明确了当）。
    static func boldFont(of font: NSFont) -> NSFont {
        if font.fontDescriptor.symbolicTraits.contains(.bold) { return font }
        if font.fontName.hasPrefix(".AppleSystem") || font.fontName.hasPrefix(".SF") {
            return NSFont.boldSystemFont(ofSize: font.pointSize)
        }
        let descriptor = font.fontDescriptor.withSymbolicTraits(
            font.fontDescriptor.symbolicTraits.union(.bold)
        )
        if let derived = NSFont(descriptor: descriptor, size: font.pointSize),
           derived.fontDescriptor.symbolicTraits.contains(.bold) {
            return derived
        }
        let converted = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
        if converted.fontDescriptor.symbolicTraits.contains(.bold) {
            return converted
        }
        return NSFont.boldSystemFont(ofSize: font.pointSize)
    }

    /// 斜体变体：order 同上（系统 UI 字体走斜体系统字体，命名字体走 derive）。
    static func italicFont(of font: NSFont) -> NSFont {
        if font.fontDescriptor.symbolicTraits.contains(.italic) { return font }
        if font.fontName.hasPrefix(".AppleSystem") || font.fontName.hasPrefix(".SF") {
            return NSFontManager.shared.convert(
                NSFont.systemFont(ofSize: font.pointSize), toHaveTrait: .italicFontMask)
        }
        let descriptor = font.fontDescriptor.withSymbolicTraits(
            font.fontDescriptor.symbolicTraits.union(.italic)
        )
        if let derived = NSFont(descriptor: descriptor, size: font.pointSize),
           derived.fontDescriptor.symbolicTraits.contains(.italic) {
            return derived
        }
        return NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
    }

    /// 颜色全部取自主题（深浅色由解析外观决定）；渲染期调用点先解析一次外观再下传。
    /// 命名避开 NSColor 属性同名（accentColor 等曾触发「cannot call value of
    /// non-function type 'NSColor'」的静态 var/函数重载冲突）。
    @MainActor static var textColor: NSColor { bodyTextColor(theme: ThemeContext.current()) }
    static func bodyTextColor(theme: ThemeContext) -> NSColor { theme.theme.textColor(dark: theme.isDark) }
    @MainActor static var accentColor: NSColor { accentTint(theme: ThemeContext.current()) }
    static func accentTint(theme: ThemeContext) -> NSColor { theme.theme.accentColor(dark: theme.isDark) }
    @MainActor static var dimColor: NSColor { dimTint(theme: ThemeContext.current()) }
    static func dimTint(theme: ThemeContext) -> NSColor { theme.theme.dimColor(dark: theme.isDark) }
    static func codeTint(theme: ThemeContext) -> NSColor { theme.theme.codeBackgroundColor(dark: theme.isDark) }
    /// 代码底色（旧公开属性名，测试/外部引用面沿用；语义 = 当前主题代码底色）
    @MainActor static var codeBackgroundColor: NSColor { codeTint(theme: ThemeContext.current()) }

    /// 正文基样式（全文先铺底，再逐块/逐行内叠加）。
    @MainActor static func baseAttributes() -> [NSAttributedString.Key: Any] { baseAttributes(theme: ThemeContext.current()) }
    static func baseAttributes(theme: ThemeContext) -> [NSAttributedString.Key: Any] {
        [.font: baseFont(theme: theme), .foregroundColor: bodyTextColor(theme: theme)]
    }

    private static func codeAttributes(theme: ThemeContext) -> [NSAttributedString.Key: Any] {
        [.font: codeFont(theme: theme),
         .foregroundColor: bodyTextColor(theme: theme),
         .backgroundColor: codeTint(theme: theme)]
    }

    // MARK: - 全文渲染

    /// 源码 → 带样式 NSAttributedString：字符串逐字一致（Runner 锁此契约），
    /// 超长回落纯基样式（不渲染）。
    @MainActor static func render(_ source: String) -> NSAttributedString {
        render(source, theme: ThemeContext.current())
    }

    /// 主题显式版（预览渲染/Runner 直测零全局态）。字符串逐字一致契约不变。
    static func render(_ source: String, theme ctx: ThemeContext) -> NSAttributedString {
        let out = NSMutableAttributedString(string: source)
        out.setAttributes(baseAttributes(theme: ctx), range: NSRange(location: 0, length: out.length))
        guard out.length <= renderLengthCap else { return out }
        let ns = source as NSString
        for block in blockSpans(for: source) {
            switch block.kind {
            case .heading(let level):
                out.addAttributes([
                    .font: headingFont(level: level, theme: ctx),
                    .foregroundColor: ctx.theme.headingUsesAccent(level: level) ? accentTint(theme: ctx) : bodyTextColor(theme: ctx)
                ], range: block.range)
            case .quote:
                out.addAttributes([
                    .font: italicFont(of: baseFont(theme: ctx)),
                    .foregroundColor: dimTint(theme: ctx)
                ], range: block.range)
            case .hr:
                out.addAttribute(.foregroundColor, value: dimTint(theme: ctx), range: block.range)
            case .fenceMarker, .codeLine:
                out.addAttributes(codeAttributes(theme: ctx), range: block.range)
            case .listItem, .paragraph:
                break  // 段落/列表行：只做标记弱化与行内认领，无块级属性
            }
            // 块标记弱化（标题 # / 引用 > / 列表 -；围栏与分隔线整行已淡）。
            // 长度按块实际范围钳制（防御：任何解析口径偏差都不得把 addAttribute
            // 写成越界 range——越界会抛 NSRangeException / 段错误）。
            let markerLength = min(max(block.markerLength, 0), block.range.length)
            if markerLength > 0 {
                out.addAttribute(
                    .foregroundColor,
                    value: dimTint(theme: ctx),
                    range: NSRange(location: block.range.location, length: markerLength)
                )
            }
            // 行内认领（围栏内代码行不做行内解析——代码里 * _ 是字面量）
            switch block.kind {
            case .fenceMarker, .codeLine:
                continue
            default:
                break
            }
            let contentBase = block.range.location + markerLength
            let contentLength = block.range.length - markerLength
            guard contentLength > 0, contentBase + contentLength <= ns.length else { continue }
            let content = ns.substring(with: NSRange(location: contentBase, length: contentLength))
            for span in inlineSpans(in: content, baseLocation: contentBase) {
                switch span.kind {
                case .code:
                    out.addAttributes([.font: codeFont(theme: ctx), .backgroundColor: codeTint(theme: ctx)],
                                      range: span.range)
                case .link:
                    out.addAttributes([
                        .foregroundColor: accentTint(theme: ctx),
                        .underlineStyle: NSUnderlineStyle.single.rawValue
                    ], range: span.range)
                case .bold:
                    if let f = out.attribute(.font, at: span.range.location, effectiveRange: nil) as? NSFont {
                        out.addAttribute(.font, value: boldFont(of: f), range: span.range)
                    }
                case .italic:
                    if let f = out.attribute(.font, at: span.range.location, effectiveRange: nil) as? NSFont {
                        out.addAttribute(.font, value: italicFont(of: f), range: span.range)
                    }
                case .strike:
                    out.addAttribute(
                        .strikethroughStyle,
                        value: NSUnderlineStyle.single.rawValue,
                        range: span.range
                    )
                }
            }
        }
        return out
    }

    // MARK: - 打字属性（新输入字符继承当前块基样式）

    /// 光标处打字属性：所在行块的基样式（行内样式不延续——粗体打完回车新行回正文，
    /// Typora 同款语义）。尾随 \n 后的空行（无 span）按围栏闭合态裁决：围栏未闭合
    /// 续代码样式，否则回正文。
    @MainActor static func typingAttributes(for source: String, cursorLocation: Int) -> [NSAttributedString.Key: Any] {
        typingAttributes(for: source, cursorLocation: cursorLocation, theme: ThemeContext.current())
    }

    /// 主题显式版（MarkdownBubbleTextView 构造/切主题时下传，零全局态）。
    static func typingAttributes(
        for source: String, cursorLocation: Int, theme ctx: ThemeContext
    ) -> [NSAttributedString.Key: Any] {
        let ns = source as NSString
        guard ns.length > 0 else { return baseAttributes(theme: ctx) }
        let clamped = min(max(cursorLocation, 0), ns.length)
        // 光标所在行：行首 = 前一个 \n 之后；行内容 = 行首到下一个 \n
        let head = ns.substring(with: NSRange(location: 0, length: clamped))
        let lastNL = (head as NSString).range(of: "\n", options: .backwards)
        let lineStart = lastNL.location == NSNotFound ? 0 : NSMaxRange(lastNL)
        guard lineStart <= ns.length else { return baseAttributes(theme: ctx) }
        let rest = ns.substring(from: lineStart)
        let nlInRest = (rest as NSString).range(of: "\n")
        let lineContent = nlInRest.location == NSNotFound ? rest : (rest as NSString).substring(to: nlInRest.location)

        // 每个真实行恰有一个 span；尾随 \n 后的幻影空行没有 span
        guard let span = blockSpans(for: source).first(where: { NSLocationInRange(lineStart, $0.range) }) else {
            return isFenceOpen(atEndOf: source) ? codeAttributes(theme: ctx) : baseAttributes(theme: ctx)
        }
        if lineContent.isEmpty {
            switch span.kind {
            case .codeLine, .fenceMarker: return codeAttributes(theme: ctx)
            default: return baseAttributes(theme: ctx)
            }
        }
        if let level = headingLevel(ofLine: lineContent) {
            return [
                .font: headingFont(level: level, theme: ctx),
                .foregroundColor: ctx.theme.headingUsesAccent(level: level) ? accentTint(theme: ctx) : bodyTextColor(theme: ctx)
            ]
        }
        if quoteMarkerLength(ofLine: lineContent) > 0 {
            return [.font: italicFont(of: baseFont(theme: ctx)), .foregroundColor: dimTint(theme: ctx)]
        }
        switch span.kind {
        case .codeLine, .fenceMarker: return codeAttributes(theme: ctx)
        default: return baseAttributes(theme: ctx)
        }
    }
}
