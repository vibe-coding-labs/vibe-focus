import Foundation

// Sources/Bubble/BubbleListContinuationPlan.swift — 输入气泡列表自动编号/续接（2026-12-20）
// 用户诉求：在气泡里打 `1. foo` 回车，下一行自动接上 `2. `；打 `- foo` 回车接上 `- `。
//
// 设计约束：
// - 纯函数、零 AppKit 依赖（Runner 直测）；视图层只负责把 edit 应用到 NSTextView，
//   本文件决定「插入什么 / 光标落点 / 何时退出列表」。
// - 源文本零改写：续接只是**预填**下一行标记，已输入的内容一个字都不动——
//   提交给终端的仍是用户看得见的 Markdown（`1.`/`2.` 本就是源码里的真实字符）。
// - 与 MarkdownLiveRenderPlan 的列表识别口径一致（标记后须跟空白才成列表），
//   避免「能续接但渲染不认」的双口径漂移。
// - 诚实窄域：只认行首（容忍前导空白）的 `-`/`*`/`+` 与 `1.`/`1)`；
//   行中回车（拆行）与其它位置一律不续接（套模板会破坏用户原意）。

enum BubbleListContinuationPlan {

    // MARK: - 行内列表标记

    enum MarkerKind: Equatable {
        /// 无序列表：`-` / `*` / `+`
        case bullet(char: Character)
        /// 有序列表：`1.` / `1)`（`punctuation` = 数字后那个标点）
        case ordered(number: Int, punctuation: Character)
    }

    struct Marker: Equatable {
        /// 前导空白（缩进原样保留给续接行）
        let indent: String
        let kind: MarkerKind
        /// 标记后的空白段（至少一个空白字符——marker() 已保证；续接行原样复用）
        let spacing: String
        /// 行首到内容的字符数（= indent + 标记字符 + spacing），即内容起点偏移
        let prefixLength: Int
    }

    /// 解析整行列表标记；非列表行返回 nil。
    /// 口径对齐 MarkdownLiveRenderPlan.listItemMarkerLength：标记后必须跟空白；
    /// 行尾（用户刚敲完 `1. ` 还没打字）同样算数——空列表项也要能续接/退出。
    static func marker(prefix: String) -> Marker? {
        var indent = ""
        for ch in prefix {
            if ch == " " || ch == "\t" { indent.append(ch) } else { break }
        }
        let rest = prefix.dropFirst(indent.count)
        guard let first = rest.first else { return nil }

        if first == "-" || first == "*" || first == "+" {
            let after = rest.dropFirst()
            guard startsWithBlank(after) else { return nil }
            let spacing = firstBlankRun(after)
            return Marker(
                indent: indent,
                kind: .bullet(char: first),
                spacing: spacing,
                prefixLength: indent.count + 1 + spacing.count
            )
        }

        // 只认 ASCII 0-9（CommonMark 口径，与 MarkdownLiveRenderPlan 对齐；
        // 此前 isNumber 会放行全角/阿拉伯数字但 Int() 解析失败，口径漂移）。
        let digits = rest.prefix { $0 >= "0" && $0 <= "9" }
        guard (1...9).contains(digits.count), let number = Int(digits),
              let punct = rest.dropFirst(digits.count).first,
              punct == "." || punct == ")" else { return nil }
        let afterPunct = rest.dropFirst(digits.count + 1)
        guard startsWithBlank(afterPunct) else { return nil }
        let spacing = firstBlankRun(afterPunct)
        return Marker(
            indent: indent,
            kind: .ordered(number: number, punctuation: punct),
            spacing: spacing,
            prefixLength: indent.count + digits.count + 1 + spacing.count
        )
    }

    /// 标记后必须至少有一个空白（空格/制表符）——严格对齐 MarkdownLiveRenderPlan
    /// listItemMarkerLength：`1.`/`-` 紧跟行尾（用户还没敲空格）不算列表，
    /// 避免「回车续接了、渲染不认」的双口径漂移。
    private static func startsWithBlank<S: StringProtocol>(_ s: S) -> Bool {
        guard let first = s.first else { return false }
        return first == " " || first == "\t"
    }

    private static func firstBlankRun<S: StringProtocol>(_ s: S) -> String {
        String(s.prefix { $0 == " " || $0 == "\t" })
    }

    // MARK: - 回车续接

    enum Outcome: Equatable {
        /// 行内插入（例如 `"\n2. "`）；应用后光标落在插入段末尾
        case insert(text: String)
        /// 不干预 → 走默认换行
        case none
    }

    /// 光标处按回车（默认换行语义）时的编辑计划。
    /// - 行尾且行是列表项：`insert("\n" + 续接前缀)`——有序 +1、无序沿用同符号、缩进照搬；
    /// - 空列表项退出列表是**独立判据** `shouldExitList`（视图层先查它，命中才删行）；
    /// - 其它位置（行中回车=拆行、正文行）：none → 落默认换行。
    static func planForReturn(source: String, cursorLocation: Int) -> Outcome {
        planForReturn(context: lineContext(source: source, cursorLocation: cursorLocation))
    }

    static func planForReturn(context: LineContext) -> Outcome {
        guard let marker = marker(prefix: context.line) else { return .none }
        let lineLength = context.line.utf16.count
        guard context.cursorInLine == lineLength else { return .none }
        return .insert(text: "\n" + continuationPrefix(for: marker))
    }

    /// 空列表项（`1. ` / `- ` 后直接回车）应退出列表：返回 true 时视图层删掉
    /// 整行标记（行留空、光标落行首）。判据只限「光标在行尾且标记后全是空白」——
    /// `1.2` 这类非列表行 marker 已是 nil，含内容的列表行也永不误删。
    static func shouldExitList(context: LineContext) -> Bool {
        guard let marker = marker(prefix: context.line),
              context.cursorInLine == context.line.utf16.count else { return false }
        return context.line.dropFirst(marker.prefixLength).allSatisfy { $0 == " " || $0 == "\t" }
    }

    /// 下一行前缀：缩进 + 标记（有序 +1）+ spacing。marker() 保证 spacing 非空
    ///（标记后必须有空白才成列表），故新行天然可继续续接。
    static func continuationPrefix(for marker: Marker) -> String {
        let spacing = marker.spacing
        switch marker.kind {
        case .bullet(let char):
            return marker.indent + String(char) + spacing
        case .ordered(let number, let punctuation):
            return marker.indent + "\(number + 1)" + String(punctuation) + spacing
        }
    }

    // MARK: - 光标所在行定位（视图层要的几何都放这里，Runner 直测）

    struct LineContext: Equatable {
        /// 行首在全文中的位置（NSString 坐标）
        let lineStart: Int
        /// 光标相对行首的偏移（utf16）
        let cursorInLine: Int
        /// 整行内容（不含换行符）
        let line: String
    }

    /// 由全文 + 光标位置（utf16）算行上下文。越界一律夹回。
    /// 行首 = 光标前最后一个 `\n` 之后；与 MarkdownLiveRenderPlan.typingAttributes
    /// 同一口径（不用 NSString.lineRange——尾随换行处的段落归属在两套 API 下不一致）。
    static func lineContext(source: String, cursorLocation: Int) -> LineContext {
        let ns = source as NSString
        let clamped = min(max(cursorLocation, 0), ns.length)
        let head = ns.substring(with: NSRange(location: 0, length: clamped))
        let lastNL = (head as NSString).range(of: "\n", options: .backwards)
        let lineStart = lastNL.location == NSNotFound ? 0 : NSMaxRange(lastNL)
        let rest = ns.substring(from: lineStart)
        let nlInRest = (rest as NSString).range(of: "\n")
        var line = nlInRest.location == NSNotFound
            ? rest
            : (rest as NSString).substring(to: nlInRest.location)
        // T2 修复（2026-12-25）：CRLF 文本行尾带 \r，而 NSTextView 的段落末尾
        // 光标停在 \r\n 之前（cursorInLine = 内容长）→ 原先 cursorInLine != line.utf16.count
        // 恒成立，CRLF 文档的列表续接/退出列表全部失效；剥掉行尾 \r 对齐光标口径。
        if line.hasSuffix("\r") { line.removeLast() }
        return LineContext(
            lineStart: lineStart,
            cursorInLine: clamped - lineStart,
            line: line
        )
    }
}
