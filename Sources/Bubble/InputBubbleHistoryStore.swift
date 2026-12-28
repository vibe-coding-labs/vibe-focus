import Foundation

// MARK: - 气泡输入历史（B195 数据环 + B196 状态/窗口归属/面板底座 + B203 搜索/翻阅口径/批量清理）
// 用户定案（2026-09-17）：没按回车、只要与默认文案不一致就算草稿——历史必须区分
// 「草稿 / 已提交」两种状态，并带窗口归属（面板默认按窗过滤，可切全部）。
// 用例：提交注入失败的 BUG 再现时，用户来历史里复制/回填，文本永不蒸发。
// 记录点（全会话结束点，零打字路径开销）：
// - inject 提交 → .submitted
// - dismiss / SIGTERM 收尾（脏文本）→ .draft
// - DraftStore 防抖 flush 镜像（onFlushNonBlank 接线）→ .draft（app 被强杀也有最近草稿）
// 消费点：恢复决策（窗草稿>手动兜底最近历史>前缀）、↑↓ 翻阅、历史面板（B196）。
// 持久化在 UserDefaults（JSON 数组，最新在前），容量与时效双约束。
// 模型与过滤规则已拆至 InputBubbleHistoryModels.swift（第四十七轮 T1）。

@MainActor
final class InputBubbleHistoryStore {
    static let shared = InputBubbleHistoryStore()

    private let defaults: UserDefaults
    private let storageKey = "inputBubbleHistory"
    /// 容量上限（超出淘汰最旧）。B196 升 200：历史成了可翻阅的面板数据源。
    /// B213：生产（capacityOverride=nil）跟随用户偏好 InputBubblePreferences.historyLimit
    /// （默认 1000，设置页可调），动态读取——改偏好无需重建 store；测试注入定值。
    private let capacityOverride: Int?
    /// 过期时长（输入历史比草稿留更久：草稿 7 天兜底 windowID 复用，历史 30 天是记忆兜底）
    private let maxAge: TimeInterval

    private var capacity: Int { capacityOverride ?? InputBubblePreferences.historyLimit }

    init(
        defaults: UserDefaults = .standard,
        capacity: Int? = nil,
        maxAge: TimeInterval = 30 * 24 * 3600
    ) {
        self.defaults = defaults
        self.capacityOverride = capacity
        self.maxAge = maxAge
    }

    /// B213：设置页改上限后立即裁剪——存储同步收缩，不等下一次记录的懒清理。
    func applyLimitChange() {
        persist(Self.prune(entries(), now: Date(), maxAge: maxAge, capacity: capacity))
    }

    /// 记录一条输入。空白文本忽略；与最新一条同文同窗去重/晋升（见 append）；
    /// 懒清理：记录时顺带 prune。
    func record(
        _ text: String,
        windowID: UInt32? = nil,
        windowTitle: String? = nil,
        status: InputBubbleHistoryStatus = .draft,
        now: Date = Date()
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let updated = Self.append(
            entries(),
            text: text,
            at: now,
            windowID: windowID,
            windowTitle: windowTitle,
            status: status
        )
        persist(Self.prune(updated, now: now, maxAge: maxAge, capacity: capacity))
    }

    /// 记录一条**草稿快照**（B209）：打字期间 DraftStore 防抖 flush 的镜像、
    /// dismiss/SIGTERM 脏文本统一走这里。同窗口的线性输入链（新文本与该窗最新
    /// 草稿互为前缀=打字前进/删后退）折叠为一条滚动草稿原位刷新——不再每个
    /// 停顿堆一条中间态（用户 2026-09-18 投诉：每打一个字历史多一条，面板被
    /// 快照刷屏、↑↓ 翻阅全是碎片）。前缀无关的新草稿（清空重写/翻阅落点/别的
    /// 内容）照常新条目——「文本永不蒸发」承诺不破。空白忽略；懒清理同 record。
    func recordDraftSnapshot(
        _ text: String,
        windowID: UInt32?,
        windowTitle: String?,
        now: Date = Date()
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let updated = Self.appendDraftSnapshot(
            entries(),
            text: text,
            at: now,
            windowID: windowID,
            windowTitle: windowTitle
        )
        persist(Self.prune(updated, now: now, maxAge: maxAge, capacity: capacity))
    }

    /// 按 at 时间戳删除单条（面板 ✕）。找不到（已过期清理等）静默。
    func remove(at id: Date) {
        let filtered = entries().filter { $0.at != id }
        guard filtered.count != entries().count else { return }
        persist(filtered)
    }

    /// 批量删除（B203 面板「清空本视图」）：谓词命中的全部移除，一条未命中则静默。
    func remove(where shouldRemove: (InputBubbleHistoryEntry) -> Bool) {
        let before = entries()
        let filtered = before.filter { !shouldRemove($0) }
        guard filtered.count != before.count else { return }
        persist(filtered)
    }

    func clear() {
        defaults.removeObject(forKey: storageKey)
    }

    /// 最新一条（面板/诊断展示用）；无记录返回 nil。
    /// B210 注：恢复决策已不再读历史（严格本窗草稿），latestDraftEntry 随全局
    /// 兜底一并退役。
    func latestEntry() -> InputBubbleHistoryEntry? {
        entries().first
    }

    /// 全部历史（最新在前），↑↓ 翻阅与面板消费。
    func entries() -> [InputBubbleHistoryEntry] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([InputBubbleHistoryEntry].self, from: data) else {
            return []
        }
        return decoded
    }

    // MARK: 纯函数（Runner 直测）

    /// 近端合并窗深：同文同窗条目在此深度内命中即刷新置顶，不再新增。
    /// 依据：↑↓ 翻阅每步都同步草稿（B195 设计），flush 镜像把路过的文本逐条记账，
    /// 只看头部的旧规则让来回翻阅在头部两侧交替堆重复对（B203 真机 smoke 实锤：
    /// ↑↓ 各 2 次造出 3 对重复）；8 的窗深覆盖往返翻阅+穿插打字的回看距离。
    static let mergeLookback = 8

    /// 追加规则：近端（前 mergeLookback 条）内同文+同窗 → 命中条刷新置顶
    /// （草稿→已提交晋升；已提交不被草稿降级；时间戳/窗名快照刷新为本次值）；
    /// 近端无命中 → 新条目插到最前（不同窗各归各的时间线，更老条目保持原样）。
    static func append(
        _ existing: [InputBubbleHistoryEntry],
        text: String,
        at: Date,
        windowID: UInt32? = nil,
        windowTitle: String? = nil,
        status: InputBubbleHistoryStatus = .draft
    ) -> [InputBubbleHistoryEntry] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let idx = existing.prefix(mergeLookback).firstIndex(where: {
            $0.text.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed
                && $0.windowID == windowID
        }) {
            let hit = existing[idx]
            let merged: InputBubbleHistoryStatus = hit.status == .submitted ? .submitted : status
            var updated = existing
            updated.remove(at: idx)
            updated.insert(InputBubbleHistoryEntry(
                text: text, at: at, windowID: hit.windowID,
                windowTitle: windowTitle ?? hit.windowTitle, status: merged
            ), at: 0)
            return updated
        }
        return [InputBubbleHistoryEntry(
            text: text, at: at, windowID: windowID,
            windowTitle: windowTitle, status: status
        )] + existing
    }

    /// 草稿快照折叠规则（B209 纯函数，Runner 直测）：该窗最新一条 .draft 条目与
    /// 新文本互为前缀（去空白后比较，等值也算）→ 原位替换为快照（文本/时间戳/
    /// 窗名刷新，移到最前=最近活动序）；找不到滚动草稿或前缀无关 → 落 append
    /// 既有语义（同文同窗近端去重/晋升、否则新条目）。只认 .draft——已提交条目
    /// 永不因打字被改写。windowID=nil（legacy）直接落 append。
    static func appendDraftSnapshot(
        _ existing: [InputBubbleHistoryEntry],
        text: String,
        at: Date,
        windowID: UInt32?,
        windowTitle: String?
    ) -> [InputBubbleHistoryEntry] {
        guard let windowID else {
            return append(existing, text: text, at: at, windowID: nil, windowTitle: windowTitle, status: .draft)
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let idx = existing.firstIndex(where: { $0.status == .draft && $0.windowID == windowID }) {
            let hit = existing[idx]
            let hitTrimmed = hit.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix(hitTrimmed) || hitTrimmed.hasPrefix(trimmed) {
                var updated = existing
                updated.remove(at: idx)
                updated.insert(InputBubbleHistoryEntry(
                    text: text, at: at, windowID: hit.windowID,
                    windowTitle: windowTitle ?? hit.windowTitle, status: .draft
                ), at: 0)
                return updated
            }
        }
        return append(existing, text: text, at: at, windowID: windowID, windowTitle: windowTitle, status: .draft)
    }

    /// 过期剔除 → 容量裁剪（保最新 capacity 条）。
    static func prune(
        _ entries: [InputBubbleHistoryEntry],
        now: Date,
        maxAge: TimeInterval,
        capacity: Int
    ) -> [InputBubbleHistoryEntry] {
        let alive = entries.filter { now.timeIntervalSince($0.at) < maxAge }
        // 2026-12-27 T2 修复：capacity < 0 时 prefix(负) 触发 Swift Fatal error（SIGILL）
        //（同族 InputBubbleDraftStore.prune 已修漏此文件）→ 按容量至少 0 钳制。
        let effectiveCapacity = max(0, capacity)
        guard alive.count > effectiveCapacity else { return alive }
        return Array(alive.prefix(effectiveCapacity))
    }

    private func persist(_ entries: [InputBubbleHistoryEntry]) {
        if entries.isEmpty {
            defaults.removeObject(forKey: storageKey)
            return
        }
        guard let data = try? JSONEncoder().encode(entries) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
