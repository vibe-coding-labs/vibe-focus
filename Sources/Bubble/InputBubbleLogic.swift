import AppKit
import Carbon
import CoreGraphics
import Foundation

// MARK: - 输入气泡纯决策层（B129）
// ⌥⌘B 唤起本地输入气泡 → Enter 一次性注入聚焦终端（SSH 远程逐键回显卡顿的对症通道：
// 逐键输入每键等一个网络往返，粘贴注入是单次突发）。本文件只放可穷尽测试的纯函数
// 与常量；NSPanel 生命周期 / 剪贴板 IO / CGEvent 投递归 InputBubbleController。
// 直测：RunnerInputBubbleTests。

/// 提交语义（气泡内回车键位 → 注入动作）。
enum InputBubbleSubmitMode: Equatable {
    /// Enter：粘贴 + Return（Claude Code 提交提示词）
    case submit
    /// ⌘Enter：仅粘贴不提交（文本留在输入框继续编辑）
    case pasteOnly
    /// Esc：关闭不注入
    case cancel
}

/// 气泡唤起热键计划（B188：默认 ⌃X + 设置页可自定义；三通道共用匹配）。
/// 组合键唯一事实源在 InputBubblePreferences.hotKey（持久化），此处的默认值
/// 与匹配纯函数供 Carbon/CGEventTap/NSEvent fallback 与 Runner 直测共用。
/// 冲突让位（主键/摆位键占用组合时不注册/不消费）在各注册通道内联判定。
enum InputBubbleHotKeyPlan {
    /// B188 默认 ⌃X（历史 ⌘B 退役——用户指定默认改 ⌃X）。
    static let defaultConfig = HotKeyConfiguration(
        keyCode: UInt32(kVK_ANSI_X),
        modifiers: UInt32(controlKey)
    )

    /// 纯匹配：Carbon / CGEventTap / NSEvent fallback 三通道共用（carbon 修饰位语义）。
    static func matches(config: HotKeyConfiguration, keyCode: UInt32, carbonModifiers: UInt32) -> Bool {
        keyCode == config.keyCode && carbonModifiers == config.modifiers
    }
}

/// summon 对前台 app 的处置（B164 三态）：快捷键按下的瞬间按前台 bundle 裁决。
/// ownApp = 前台就是 VibeFocus 自己（用户在设置窗试键/录制）——静默退场不 beep，
/// beep 会被误读为「热键失灵」（真机实锤 01:11 四连）；reject = 非终端前台，beep 拒绝；
/// proceed = 终端前台，继续捕获目标窗。
enum InputBubbleSummonDisposition: Equatable {
    case ownApp
    case reject
    case proceed
}

enum InputBubbleSummonGate {
    static func disposition(frontBundleID: String?, isTerminalApp: Bool) -> InputBubbleSummonDisposition {
        if frontBundleID == AppIdentity.bundleID { return .ownApp }
        return isTerminalApp ? .proceed : .reject
    }
}

/// 键击序列计划：注入执行器按序投递（唯一事实源，执行器不自带分支）。
enum InputBubbleKeyPlan {
    enum Step: Equatable {
        case paste      // ⌘V（bracketed paste：多行不误提交、CJK 无 keycode 映射问题）
        case returnKey  // Return（提交）
    }

    static func steps(for mode: InputBubbleSubmitMode) -> [Step] {
        switch mode {
        case .submit: return [.paste, .returnKey]
        case .pasteOnly: return [.paste]
        case .cancel: return []
        }
    }

    /// B133/B161：Enter 键位 → 回车解析（唯一事实源，TextView 委托与提示文案共用）。
    /// 返回 nil = 不注入、插入字面换行。B161 默认交互：Enter 换行、⌘Enter 发送；
    /// 「回车即提交」开启时反转：Enter 发送、⌘Enter 仅粘贴。
    static func resolveEnterAction(commandHeld: Bool, submitOnEnter: Bool) -> InputBubbleSubmitMode? {
        if submitOnEnter {
            return commandHeld ? .pasteOnly : .submit
        }
        return commandHeld ? .submit : nil
    }

    /// 气泡底部快捷键提示文案（随回车语义同步，防文案与行为漂移）。B195：+↑↓ 历史。B204：+⌘Y 历史面板。
    static func hintText(submitOnEnter: Bool) -> String {
        submitOnEnter
            ? "Enter 注入并提交 · Shift+Enter 换行 · ⌘Enter 仅粘贴 · ↑↓ 历史 · ⌘Y 历史面板 · Esc 关闭"
            : "Enter 换行 · ⌘Enter 注入并提交 · ↑↓ 历史 · ⌘Y 历史面板 · Esc 关闭"
    }
}

/// 气泡初始文本恢复决策门（B195，取代 B162 的草稿直读；B210 收敛为严格本窗草稿）。
/// 判序：窗草稿非空白 → 窗草稿（同一 CGWindowID 的未发文本续写）→ 默认前缀。
/// 用户定案（2026-09-18 两连震诉）：**手动唤起绝不容忍任何「上一次内容」自动出现**。
/// 演进史：B195 曾设「手动唤起兜底全局最近历史」救窗重开丢草稿；B208 收窄到只认
/// 未提交草稿（已提交回填是第一轮投诉）；B210 实证仍不达意——历史里积存的旧草稿
/// 快照（翻阅落点/改稿前旧文/其它窗口的草稿）随时会被兜底捞回，用户视角=「还在
/// 自动填上次内容」。故全局兜底整个移除：唤起只读本窗草稿；旧内容走显式通道
/// （↑↓ 翻阅 / ⌘Y 历史面板 / 面板填充钮）。窗重开换 ID 场景的未发文本同样从
/// 面板找回——比「 surprise 回填每次都要手动清空」的代价小得多。
enum InputBubbleDraftRestorePlan {
    enum Source: String, Equatable {
        case windowDraft   // 本窗草稿（CGWindowID 绑定）
        case prefix        // 默认前缀（真·新输入）
    }

    static func resolve(
        windowDraft: String?,
        prefix: String
    ) -> (text: String, from: Source) {
        if let draft = windowDraft,
           !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return (draft, .windowDraft)
        }
        return (prefix, .prefix)
    }
}

/// ↑↓ 历史翻阅计划（B195）：entries 最新在前；currentIndex = 当前展示的历史条目
/// 下标（nil = 还在编辑现场，未进入翻阅）。↑ 逐条变旧（到最旧停住）；↓ 逐条变新，
/// 走出最新一条回到编辑现场（stash 的现场文本）。空历史不消费按键。
enum InputBubbleHistoryNavPlan {
    enum Action: Equatable {
        case none                 // 不消费（无历史）
        case moveTo(index: Int)   // 展示 entries[index]（首次进入自动 stash 现场）
        case exitToStashed        // 回编辑现场（恢复 stash）
    }

    static func up(currentIndex: Int?, entryCount: Int) -> Action {
        guard entryCount > 0 else { return .none }
        let next = (currentIndex ?? -1) + 1
        return .moveTo(index: min(next, entryCount - 1))
    }

    static func down(currentIndex: Int?, entryCount: Int) -> Action {
        guard let index = currentIndex else { return .none }
        return index <= 0 ? .exitToStashed : .moveTo(index: index - 1)
    }
}

/// 填充防蒸发门（B203）：面板「填充」会用历史文本整段覆盖气泡现场——若现场文本是
/// 用户改动过的（≠恢复基准）非空白内容，覆盖前必须先落一条草稿历史，兑现
/// 「文本永不蒸发」承诺（B198 前的回填会静默顶掉正在输入的草稿）。
enum InputBubbleFillGuard {
    /// true = 覆盖前先把现场文本存草稿历史。
    static func shouldPreserveCurrent(currentText: String, baseText: String) -> Bool {
        currentText != baseText
            && !currentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// 历史面板快捷键决策（B204）：气泡与历史面板两侧同键同义——⌘Y 唤出/收回面板。
/// 缺口依据（用户 2026-09-17 亲证）：面板唯一入口是底栏小字「历史」钮（易漏看），
/// ↑↓ 只是逐条翻阅不是面板——键盘没有任何通道直达面板（搜索/复制/清空全靠鼠标）。
enum InputBubbleHistoryPanelKeyPlan {
    /// 裸 ⌘Y（⇧/⌥/⌃ 任一按住都不算，组合键留给系统与用户）= 唤出/收回历史面板。
    static func isHistoryPanelToggle(keyCode: UInt16, flags: NSEvent.ModifierFlags) -> Bool {
        keyCode == UInt16(kVK_ANSI_Y)
            && flags.contains(.command)
            && !flags.contains(.shift)
            && !flags.contains(.option)
            && !flags.contains(.control)
    }

    /// 搜索框回车的填充目标：第一条可见记录（键盘闭环 ⌘Y→输入搜索词→Enter 直接填充；
    /// 空列表返回 nil=不动作）。填充语义与面板「填充」钮完全一致（B203 防蒸发门保护现场）。
    static func fillTarget(visible: [InputBubbleHistoryEntry]) -> InputBubbleHistoryEntry? {
        visible.first
    }
}

/// 注入前决策门（唯一判定点，执行器照办不二次判断）。
/// 判序：空文本/cancel 只关气泡 → 目标窗失效 beep 拒绝 → 前台不符 beep 拒绝 → 放行。
/// 严格性依据 B125 教训：宁可不注入，不可射进错窗。
enum InputBubbleSubmitGate {
    enum Outcome: Equatable {
        /// 执行 steps 注入
        case proceed(steps: [InputBubbleKeyPlan.Step])
        /// 空文本 / cancel：只关气泡，不动终端
        case dismissOnly
        /// 目标窗已不在（关窗/切 tab 后窗口柄对不上）：beep 拒绝
        case abortMissingTarget
        /// 激活后前台不是目标 app：防误注入别的 app
        case abortFrontmostMismatch
    }

    static func decide(
        text: String,
        mode: InputBubbleSubmitMode,
        targetStillValid: Bool,
        frontmostMatchesTarget: Bool
    ) -> Outcome {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || mode == .cancel { return .dismissOnly }
        guard targetStillValid else { return .abortMissingTarget }
        guard frontmostMatchesTarget else { return .abortFrontmostMismatch }
        return .proceed(steps: InputBubbleKeyPlan.steps(for: mode))
    }
}

/// 剪贴板恢复决策：注入写入后若 changeCount 又变了（用户/其他 app 在注入窗口期复制），
/// 尊重新内容不恢复；changeCount 未动才回写快照。
enum InputBubbleClipboardPlan {
    /// postWriteCount = 我方写入完成后的 changeCount 快照。
    static func shouldRestore(postWriteCount: Int, currentCount: Int) -> Bool {
        currentCount == postWriteCount
    }
}

/// 提交后自动归位决策门（B176）。
/// 气泡提交（注入含 Return）= 用户显式「用完此窗」信号，注入落地后把窗还原到
/// toggle 记录的原位。2026-09-16 用户定案：直接在 Claude Code 输入框回车同样归位
/// （UPS 侧 userPlacedSkip 已退役，两链路语义一致）；「提交后自动归位」偏好关闭时
/// 气泡路径不动作，UPS 路径由 claudeHookAutoRestoreOnPromptSubmit 独立把关。
/// 2026-09-28 审计批修订：门的入参从「有无记录」升级为「有无**可归位**记录」
/// （AutoRestoreRecordGate 资格门——超 30min 记录不归位、来源无关，与 UPS 链路
/// 同一裁决）；双通道并发由 RestoreInFlightRegistry 在途标记互斥。
/// 判序：偏好关 → 非提交（⌘Enter 仅粘贴/Esc）→ 无可归位记录（无从知原位或
/// 记录不具资格，诚实不动作）→ 窗不在主屏（本就在家/别处）→ 归位。
enum InputBubbleAutoRestoreGate {
    enum Outcome: Equatable {
        case restore
        case skipDisabled
        case skipNotSubmitted
        case skipNoRecord
        case skipNotOnMain
    }

    static func decide(
        preferenceEnabled: Bool,
        submits: Bool,
        hasToggleRecord: Bool,
        isOnMainScreen: Bool
    ) -> Outcome {
        guard preferenceEnabled else { return .skipDisabled }
        guard submits else { return .skipNotSubmitted }
        guard hasToggleRecord else { return .skipNoRecord }
        guard isOnMainScreen else { return .skipNotOnMain }
        return .restore
    }
}
