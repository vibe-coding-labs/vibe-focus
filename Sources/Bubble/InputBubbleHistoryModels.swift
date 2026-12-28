import Foundation

// MARK: - 气泡输入历史模型与过滤口径（B195/B196/B203）
// 从 InputBubbleHistoryStore.swift 机械搬移（第四十七轮 T1，零行为变更）：
// 数据模型 + 纯过滤/翻阅规则，与 @MainActor 的持久化 store 解耦——
// 纯逻辑可独立直测（Linux 通道），store 只做 UserDefaults 持久化与容量/时效。

/// 输入条目状态：草稿（未回车提交）/ 已提交（经注入通道发出）。
enum InputBubbleHistoryStatus: String, Codable, Equatable {
    case draft
    case submitted
}

struct InputBubbleHistoryEntry: Codable, Equatable {
    let text: String
    let at: Date
    /// 记录时的目标终端窗（CGWindowID）。legacy 数据无此字段=nil（只在「全部」里可见）。
    let windowID: UInt32?
    /// 记录时的窗标题快照（标题会变，展示用）。legacy 无=nil。
    let windowTitle: String?
    var status: InputBubbleHistoryStatus

    private enum CodingKeys: String, CodingKey {
        case text, at, windowID, windowTitle, status
    }

    init(
        text: String,
        at: Date,
        windowID: UInt32? = nil,
        windowTitle: String? = nil,
        status: InputBubbleHistoryStatus = .draft
    ) {
        self.text = text
        self.at = at
        self.windowID = windowID
        self.windowTitle = windowTitle
        self.status = status
    }

    /// 宽松解码：B195 时代的旧条目没有 windowID/windowTitle/status 字段，
    /// 缺省补 nil/.draft（不拒解=旧数据不蒸发）。
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = try container.decode(String.self, forKey: .text)
        at = try container.decode(Date.self, forKey: .at)
        windowID = try container.decodeIfPresent(UInt32.self, forKey: .windowID)
        windowTitle = try container.decodeIfPresent(String.self, forKey: .windowTitle)
        status = try container.decodeIfPresent(InputBubbleHistoryStatus.self, forKey: .status) ?? .draft
    }
}

/// 历史过滤口径（B196 面板）：默认只看气泡当前绑定窗，可切全部。
enum InputBubbleHistoryFilter {
    enum Scope: Equatable {
        case currentWindow   // 本窗（默认）
        case all             // 全部
    }

    /// windowID=nil 的 legacy 条目只归「全部」。
    static func select(
        _ entries: [InputBubbleHistoryEntry],
        scope: Scope,
        currentWindowID: UInt32?
    ) -> [InputBubbleHistoryEntry] {
        guard scope == .currentWindow else { return entries }
        guard let currentWindowID else { return [] }
        return entries.filter { $0.windowID == currentWindowID }
    }

    /// 搜索过滤（B203）：大小写/变音符/全半角折叠后的子串匹配，命中正文或窗标题
    /// 快照任一即保留。空白查询=不过滤（原样返回）。
    static func search(
        _ entries: [InputBubbleHistoryEntry],
        query: String
    ) -> [InputBubbleHistoryEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return entries }
        let key = fold(trimmed)
        return entries.filter { entry in
            fold(entry.text).contains(key)
                || (entry.windowTitle.map { fold($0).contains(key) } ?? false)
        }
    }

    /// ↑↓ 翻阅口径（B203）：与面板默认一致优先本窗；本窗无任何历史时回落全部
    /// （保留 B195 的跨窗兜底——窗一关一开 CGWindowID 换新后，翻阅与恢复不至于清零）。
    static func navEntries(
        _ entries: [InputBubbleHistoryEntry],
        currentWindowID: UInt32?
    ) -> [InputBubbleHistoryEntry] {
        let perWindow = select(entries, scope: .currentWindow, currentWindowID: currentWindowID)
        return perWindow.isEmpty ? entries : perWindow
    }

    private static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}
