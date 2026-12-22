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

/// 气泡锚点布局（AppKit 全局坐标，bottom-left 原点）：贴目标窗左下角内侧，
/// 水平/垂直双轴夹进屏幕 visibleFrame；退化（气泡比屏宽/高）时贴 visible 左/下缘。
enum InputBubbleLayout {

    /// CG 全局坐标（top-left 原点）y → AppKit 全局坐标 y。
    /// 主屏高度 = NSScreen.screens 首元素（含菜单栏主屏）frame.height，由调用方传入。
    /// 换算单源在 CoordinateKit.cocoaPoint（本函数只保留气泡域命名）。
    static func appKitY(fromCGY cgY: CGFloat, primaryScreenHeight: CGFloat) -> CGFloat {
        CoordinateKit.cocoaPoint(
            fromQuartz: CGPoint(x: 0, y: cgY),
            primaryHeight: primaryScreenHeight
        ).y
    }

    /// CG 全局 frame → AppKit 全局 frame（仅 y 翻转；x 同轴）。
    static func appKitFrame(fromCGFrame cgFrame: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CoordinateKit.cocoaRect(fromQuartz: cgFrame, primaryHeight: primaryScreenHeight)
    }

    /// 锚点 = 目标窗 minX/minY + margin（气泡坐在窗内左下），再双轴夹进 visibleFrame。
    static func anchorOrigin(
        targetAppKitFrame: CGRect,
        bubbleSize: CGSize,
        visibleFrame: CGRect,
        margin: CGFloat
    ) -> CGPoint {
        let rawX = targetAppKitFrame.minX + margin
        let rawY = targetAppKitFrame.minY + margin
        let xLower = visibleFrame.minX + margin
        let yLower = visibleFrame.minY + margin
        // 退化保护：气泡比屏还宽/高时 upper 取下限，气泡仍完整落在屏内左/下缘
        let xUpper = max(visibleFrame.maxX - bubbleSize.width - margin, xLower)
        let yUpper = max(visibleFrame.maxY - bubbleSize.height - margin, yLower)
        return CGPoint(x: min(max(rawX, xLower), xUpper),
                       y: min(max(rawY, yLower), yUpper))
    }

    // MARK: 位置记忆（B162）

    /// 用户拖动记忆 frame 的持久化编码（AppKit 全局坐标 "x,y,w,h"）。
    static func encodeFrame(_ frame: CGRect) -> String {
        "\(frame.origin.x),\(frame.origin.y),\(frame.width),\(frame.height)"
    }

    /// 位置记忆解码；格式不符回落 nil（按无记忆处理走锚点）。
    static func decodeFrame(_ raw: String) -> CGRect? {
        let parts = raw.split(separator: ",").compactMap { Double($0) }
        guard parts.count == 4 else { return nil }
        return CGRect(x: parts[0], y: parts[1], width: parts[2], height: parts[3])
    }

    /// 用户记忆位置 → 目标屏 visibleFrame 内夹取（尺寸用当前气泡尺寸；
    /// 记忆位置在另一块屏/屏外时拉回屏内，退化同 anchorOrigin 取下限）。
    static func clampedOrigin(position: CGPoint, bubbleSize: CGSize, visibleFrame: CGRect) -> CGPoint {
        let xUpper = max(visibleFrame.maxX - bubbleSize.width, visibleFrame.minX)
        let yUpper = max(visibleFrame.maxY - bubbleSize.height, visibleFrame.minY)
        return CGPoint(x: min(max(position.x, visibleFrame.minX), xUpper),
                       y: min(max(position.y, visibleFrame.minY), yUpper))
    }

    // MARK: 右下角拖拽调尺寸（B175）

    /// 拖拽中的实时尺寸：连续 clamp 到合法域（不按步进量化——拖拽要顺滑，
    /// 松手时才经 clampedWidth/clampedHeight 量化并持久化）。
    static func resizedSize(startSize: CGSize, widthDelta: CGFloat, heightDelta: CGFloat) -> CGSize {
        let widthRange = InputBubblePreferences.widthRange
        let heightRange = InputBubblePreferences.heightRange
        return CGSize(
            width: min(max(startSize.width + widthDelta, widthRange.min), widthRange.max),
            height: min(max(startSize.height + heightDelta, heightRange.min), heightRange.max)
        )
    }

    /// 右下角拖拽 = 左上角固定（AppKit y 向上）：origin 随高度变化反向平移。
    static func resizedOrigin(startOrigin: CGPoint, startSize: CGSize, newSize: CGSize) -> CGPoint {
        CGPoint(x: startOrigin.x, y: startOrigin.y + (startSize.height - newSize.height))
    }

    // MARK: 语音气泡让位（B186：LazyTyper 录音气泡出现在我们气泡之上）

    /// 识别 LazyTyper 录音气泡窗口（事实源）：owner 含 LazyTyper 且尺寸落在
    /// 录音气泡域（320×170 逻辑 ± 容差）。状态项(34×24)/主窗(~1300×818)/他 app 均不匹配。
    static func isVoiceBubbleWindow(ownerName: String?, width: CGFloat, height: CGFloat) -> Bool {
        guard ownerName?.contains("LazyTyper") == true else { return false }
        return width >= 280 && width <= 400 && height >= 140 && height <= 220
    }

    // MARK: 气泡内容布局（B175：提示文案 + 滚动输入区 + 提交钮 + 缩放把手；B183：+关闭钮；
    //       B196：+历史入口钮贴底栏最左）

    /// 按面板尺寸摆内容（唯一事实源：builtPanel 初建 / 拖拽 relayout / 设置页联动
    /// relayout 三方共用）。底栏左→右：历史钮、提示文案；右端依次提交钮、缩放把手；
    /// B183 关闭钮（✕）贴右上角，压在滚动区上沿（子视图序在 scroll 之后=可点）。
    /// B385：样式参与布局（关键——同一个尺寸在 compact/wide 样式下各控件位置不同）。
    /// 无参入口 = standard 样式（与 B175 起沿用的数值逐像素一致）。
    static func contentFrames(for size: CGSize) -> (hint: CGRect, scroll: CGRect, button: CGRect, grip: CGRect, close: CGRect, history: CGRect) {
        contentFrames(for: size, style: InputBubbleStyleSpec.standard)
    }

    static func contentFrames(
        for size: CGSize,
        style: InputBubbleStyleSpec
    ) -> (hint: CGRect, scroll: CGRect, button: CGRect, grip: CGRect, close: CGRect, history: CGRect) {
        let gripSide: CGFloat = 14
        let buttonSize = CGSize(width: 58, height: 18)
        // 底栏垂直居中：控件在 [barBottom, barHeight] 区间内居中（standard 下与旧值一致）
        let barBottom = style.barHeight
        let grip = CGRect(x: size.width - gripSide - 6,
                          y: (barBottom - gripSide) / 2 + 1,
                          width: gripSide, height: gripSide)
        let button = CGRect(
            x: grip.minX - 6 - buttonSize.width,
            y: 5,
            width: buttonSize.width,
            height: buttonSize.height
        )
        // B196：历史入口钮贴最左（「历史」二字 10pt），提示文案让位其右
        let historyX = style.barInsetX
        let history = CGRect(x: historyX, y: 6, width: style.showHistoryButton ? 30 : 0, height: 14)
        // 提示文案右缘距提交钮固定 6px（B175 旧式的等价改写：旧公式
        // `button.minX - history.maxX - 11` 且 hintX = history.maxX + 5，
        // 净差即 6；旧值不可改，coordGeom 域有逐像素断言锁）。
        let hintX = style.showHistoryButton ? history.maxX + style.controlGap : historyX
        let hint = CGRect(x: hintX, y: 8,
                          width: max(button.minX - hintX - 6, 0), height: 14)
        let scroll = CGRect(
            x: style.contentInsetX, y: barBottom,
            width: max(size.width - style.contentInsetX * 2, 0),
            height: max(size.height - barBottom - style.contentTopGap,
                        // 最小一行高度：尺寸贴近底栏时不产负高度
                        14)
        )
        let closeSide: CGFloat = 16
        let close = CGRect(x: size.width - closeSide - 5, y: size.height - closeSide - 5, width: closeSide, height: closeSide)
        return (hint, scroll, button, grip, close, history)
    }

    // MARK: 跟随定位（B183：绑定跟随模式）

    /// 目标窗位移 → 气泡新 origin（保持用户看到的相对偏移，拖动过也保拖动偏移）。
    /// AppKit 全局坐标；越界夹取由调用方走 clampedOrigin + 所在屏可视区。
    static func followOrigin(
        bubbleOrigin: CGPoint,
        windowOriginBefore: CGPoint,
        windowOriginNow: CGPoint
    ) -> CGPoint {
        CGPoint(
            x: bubbleOrigin.x + (windowOriginNow.x - windowOriginBefore.x),
            y: bubbleOrigin.y + (windowOriginNow.y - windowOriginBefore.y)
        )
    }
}

// MARK: - 语音气泡让位决策（B186：LazyTyper 录音气泡出现在我们气泡之上）

/// 我们的气泡开在 statusBar+1（保住 LazyTyper 活跃显示器解析=它的气泡出现瞬间读
/// 我们最顶层窗），检测到录音气泡出现后降到 .floating 让其浮在我们之上；录音气泡
/// 消失即恢复。alreadyYielded 即当前让位状态。
enum InputBubbleVoiceYieldPlan {
    enum Action: Equatable { case yield, restore, none }

    static func decide(voiceBubblePresent: Bool, alreadyYielded: Bool) -> Action {
        if voiceBubblePresent, !alreadyYielded { return .yield }
        if !voiceBubblePresent, alreadyYielded { return .restore }
        return .none
    }
}

// MARK: - 失焦处置决策（B183：绑定跟随模式开关）

/// 气泡失焦（windowDidResignKey）处置唯一事实源。
/// - autoHide=false（默认）：绑定跟随模式——失焦不消失，气泡跟随目标窗，
///   仅 ✕ / Esc / 快捷键 / 提交 关闭；
/// - autoHide=true：旧行为——失焦即隐藏。
enum InputBubbleResignPlan {
    enum Action: Equatable { case dismiss, stay }

    static func decide(autoHide: Bool) -> Action {
        autoHide ? .dismiss : .stay
    }
}

/// 注入时序常量唯一事实源（执行器消费）。
/// 注：0.1.3 曾有 InputBubbleEscPlan「语音取消门」（语音气泡在屏→吞 Esc），0.1.4
/// 按用户实测回退——录音期 Esc 的用户预期就是关闭气泡（装机日志 11 连按实录），
/// 语音流的 take 取消走 LazyTyper 自身全局监听，与本 app 吞键无关。
enum InputBubbleTiming {
    /// 激活终端后等前台到位的轮询间隔 / 总预算。
    /// B176：预算 800→2000ms——本机切窗延迟实测可超 800ms（iTerm2 多窗 +
    /// 高负载，见 P-INST 卡顿台账），且协作激活可能被推迟逐拍兑现；
    /// 成功路径首个轮询即返回，预算只影响「真失败时的放弃延迟」。
    static let frontmostPollIntervalMs: Int = 50
    static let frontmostPollBudgetMs: Int = 2000
    /// ⌘V 与 Return 之间的间隔（留终端读 pasteboard 并渲染粘贴）
    static let pasteToReturnDelayMs: Int = 80
    /// 注入完成到恢复剪贴板的延迟
    static let clipboardRestoreDelayMs: Int = 500
    /// 唤起收键盘轮询间隔 / 总预算（B305）。
    /// showPanel 的 activate 单发会被系统激活冷却（macOS 14+ 对短时重复 activate
    /// 节流）或鼠标事件处理期推迟而静默失败——气泡在屏上但 key window 没立起来，
    /// 用户打字全无反应。预算与提交链同取 2000ms；成功路径首拍即返回。
    static let activationPollIntervalMs: Int = 100
    static let activationBudgetMs: Int = 2000
    /// B308：粘贴落地验证轮询间隔（提交链 Return 前置校验）。
    static let pasteSettlePollIntervalMs: Int = 30
}

/// 粘贴→Return 顺序竞速治理（B308）。
/// 症状：气泡提交后文字进了输入框但 Return 没生效。根因：Cmd+V 在终端侧是
/// 异步粘贴作业（读 pasteboard→分块写 pty，大文本/SSH 流控/负载下可持续 >80ms
/// 甚至分块间歇写），而 Return 是键事件即时写 pty——两条独立通道，盲等 80ms
/// 不构成顺序保证。两种失败形状同症：
/// ① \r 先于粘贴写入：ClaudeCode 收到空输入上的 Enter（no-op），粘贴随后落地=文字在框内未发送；
/// ② \r 落进分块粘贴字节流中间：被 bracketed paste 标记（ESC[200~…ESC[201~）包住，
///    成了粘贴内容里的字面换行=文字（多行）在框内未提交。
/// 治理：能读终端屏文本的 app（iTerm2/Terminal）走 AX 落地验证——看到粘贴尾部
/// 上屏才发 Return（顺序获得实证）；验证不可用/超时退回尺寸感知延迟兜底
/// （比旧盲等 80ms 对大文本给足余量），下限=旧常量，行为只松不紧。
enum InputBubblePasteSettlePlan {
    enum Mode: Equatable {
        /// AX 落地验证（粘贴尾部上屏才发 Return）
        case axVerify
        /// 尺寸感知盲延迟（AX 不可用 app 或验证超时兜底）
        case blindDelay
    }

    /// 终端屏文本可经 AXTextArea/AXValue 读回的 app（实测以真机复核为准，读不到自动降级）。
    static let axCapableBundleIDs: Set<String> = [
        "com.googlecode.iterm2",
        "com.apple.Terminal",
    ]

    static func mode(forBundleID bundleID: String?) -> Mode {
        guard let bundleID, axCapableBundleIDs.contains(bundleID) else { return .blindDelay }
        return .axVerify
    }

    /// 尺寸感知兜底延迟：下限=旧盲等 80ms（小文本行为不变）；超过 2KB 后每 4KB
    /// 加 60ms（覆盖分块粘贴与流控写入时长），上限 1200ms（再大也不无限等）。
    static func fallbackDelayMs(textByteCount: Int) -> Int {
        let extraSteps = max(0, (textByteCount - 2048 + 4095) / 4096)
        return min(InputBubbleTiming.pasteToReturnDelayMs + extraSteps * 60, 1200)
    }

    /// AX 验证轮询预算：同形状给验证路径更足的时间（验证只在成功时提前，
    /// 失败侧代价=超时后才发 Return，比盲等最多慢几百毫秒且顺序仍有序——
    /// 超时场景是「粘贴真没上屏」，此时盲发 Return 本来就是旧缺陷行为）。
    static func verifyBudgetMs(textByteCount: Int) -> Int {
        let extraSteps = max(0, (textByteCount - 2048 + 4095) / 4096)
        return min(350 + extraSteps * 100, 2500)
    }

    /// 粘贴尾部匹配长度（字符）：足以代表「这段文字上屏了」，短到不易被
    /// 终端行折叠/裁剪破坏。
    static let tailCharacterCount = 12

    /// 终端屏渲染噪声：TUI 边框（ClaudeCode 输入框 │─ 等）、行折叠插入的空白、
    /// 提示符符号。判定前双方都按此归一（去噪声后做包含匹配）。
    static func normalizedForScreenMatch(_ s: String) -> String {
        String(s.filter { char in
            !char.isWhitespace && !terminalRenderNoise.contains(char)
        })
    }

    static let terminalRenderNoise: Set<Character> = [
        "│", "┃", "┌", "┐", "└", "┘", "├", "┤", "┬", "┴", "┼", "─", "━", "═", "|", ">", "·",
    ]

    /// 落地判定：终端屏文本（归一后）包含粘贴尾部（归一后）。
    /// - screenText nil/空 = 读不到（验证通道失效）→ false（调用方走超时兜底）；
    /// - pastedText 去首尾空白后为空不会到这里（提交门已挡空白文本），
    ///   防御性返回 false（不误发 Return）。
    static func pasteLanded(screenText: String?, pastedText: String) -> Bool {
        guard let screenText, !screenText.isEmpty else { return false }
        let trimmed = pastedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let tail = String(trimmed.suffix(tailCharacterCount))
        let needle = normalizedForScreenMatch(tail)
        guard !needle.isEmpty else { return false }
        return normalizedForScreenMatch(screenText).contains(needle)
    }
}

/// 唤起收键盘重试决策（B305，纯函数直测）。
/// showPanel 首次 activate + makeKey + makeFirstResponder 之后按拍复查：
/// key window 与 app 激活双双落定 → 收工；预算耗尽仍不达标 → 放弃并留痕；
/// 否则每拍重发三件套（B176 每拍重发同款——单发激活被推迟/冷却时，
/// 逐拍重发让推迟的激活在事件落定后兑现）。
enum InputBubbleActivationPlan {
    enum Step: Equatable {
        /// 激活已落定（panel 是 key window 且 app 活跃），键盘可达 textView
        case settled
        /// 再等 intervalMs 后重发激活三件套并复查
        case retryAfterMs(Int)
        /// 预算耗尽仍不达标：放弃重试，调用方落 WARN 留证
        case giveUp
    }

    static func nextStep(
        panelIsKey: Bool,
        appIsActive: Bool,
        elapsedMs: Int,
        pollIntervalMs: Int,
        budgetMs: Int
    ) -> Step {
        if panelIsKey && appIsActive { return .settled }
        if elapsedMs >= budgetMs { return .giveUp }
        return .retryAfterMs(pollIntervalMs)
    }
}

/// tick 前台身份读取策略（B305，纯函数直测）。
/// NSRunningApplication 的 localizedName/bundleIdentifier/**processIdentifier**
/// 读取都可能走 LaunchServices 同步 XPC（装机实锤主线程 STALL 单次 1~7s、每天
/// 数百次，卡死期间热键 tap/Carbon 分发全停=⌃X 按了没反应；0.0.84 装机首日
/// 实测 processIdentifier 同样出现在 STALL 卡点——pid 并非免 XPC 的本地属性）。
/// 两级判定（调用侧按序执行，保证命中拍零属性读取）：
/// ① identityHit：实例身份（ObjectIdentifier 纯指针比较，零 XPC）——命中即全缓存复用；
/// ② 未命中才读一次 processIdentifier 进 source 对账：pid 未变=换包装兜底（cachedByPID），
///   pid 变=全量重读回写（readFresh），无前台=none。
enum InputBubbleFrontIdentityPlan {
    enum Source: Equatable {
        /// 二级判定专用：一级 identityHit 未命中时不会出现此值（语义上已被一级覆盖）
        case cached
        /// 实例不同但 pid 未变：用缓存身份，仅补读 processIdentifier 对账并刷新实例键
        case cachedByPID
        /// 实例与 pid 双变/首拍：读 localizedName/bundleIdentifier/processIdentifier 并回写
        case readFresh
        /// 无前台 app：终端判定恒 false，缓存保持原样
        case none
    }

    /// 一级：实例身份命中判定（ObjectIdentifier 纯指针比较，零 XPC——调用侧先走此判定，
    /// 命中即整拍零属性读取）。
    static func identityHit(currentObjectID: ObjectIdentifier?, cachedObjectID: ObjectIdentifier?) -> Bool {
        guard let currentObjectID, let cachedObjectID else { return false }
        return currentObjectID == cachedObjectID
    }

    /// 二级：pid 对账（仅在一级未命中后调用，此刻读一次 processIdentifier 为可接受成本）。
    static func source(cachedPID: pid_t?, currentPID: pid_t?) -> Source {
        guard let currentPID else { return .none }
        return currentPID == cachedPID ? .cachedByPID : .readFresh
    }
}

/// B384：主题对面板构建的影响指纹（主题 id + 外观策略）。
/// 同 id 换强制外观不重建（热刷重绘即可）；换主题 id 走同一条热刷——
/// 指纹只在「下次唤起」判定，运行期热切换不依赖它。
struct InputBubbleThemeFingerprint: Equatable {
    let themeID: String
    let appearance: ThemeAppearanceOverride
}

/// 面板构建指纹（B175 尺寸 + B161 回车语义 + 2026-09-20 编辑器形态 + B384 主题）：
/// 任一变化 → 下次唤起重建面板（避免陈旧布局/编辑器类型/初建样式）。
/// 纯判定 Runner 直测；重建编排归 InputBubbleController+Panel。
enum InputBubblePanelBuildPlan {
    struct Fingerprint: Equatable {
        let size: NSSize
        let submitOnEnter: Bool
        let editorKind: InputBubbleEditorKind
        let theme: InputBubbleThemeFingerprint
        /// B385：版式样式 id（样式变化 → 下次唤起重排；开面板期间由热刷重排）
        let styleID: String
    }

    static func needsRebuild(
        built: Fingerprint?,
        size: NSSize,
        submitOnEnter: Bool,
        editorKind: InputBubbleEditorKind,
        theme: InputBubbleThemeFingerprint,
        styleID: String
    ) -> Bool {
        guard let built else { return true }
        return built.size != size
            || built.submitOnEnter != submitOnEnter
            || built.editorKind != editorKind
            || built.theme != theme
            || built.styleID != styleID
    }
}
