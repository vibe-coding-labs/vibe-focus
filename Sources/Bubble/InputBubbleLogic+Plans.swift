import AppKit
import Foundation

// MARK: - 输入气泡决策计划与面板构建计划（从 InputBubbleLogic.swift 机械拆出，第四十八轮 T3，零行为变更）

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
/// T3：contentVersion 记录用户主题文件内容哈希——同 id 内容变化（热重载/组合
/// profile 改写）也会让指纹变化 → 下次唤起重建面板，不会继续吃陈旧快照。
struct InputBubbleThemeFingerprint: Equatable {
    let themeID: String
    let appearance: ThemeAppearanceOverride
    var contentVersion: UInt64 = 0

    init(themeID: String, appearance: ThemeAppearanceOverride, contentVersion: UInt64 = 0) {
        self.themeID = themeID
        self.appearance = appearance
        self.contentVersion = contentVersion
    }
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
        /// T3：生效样式来源版本（用户样式文件哈希 / 组合 profile 绑定摘要）——
        /// 同 id 样式内容变化也会触发下次唤起重建。
        var styleVersion: UInt64 = 0
    }

    static func needsRebuild(
        built: Fingerprint?,
        size: NSSize,
        submitOnEnter: Bool,
        editorKind: InputBubbleEditorKind,
        theme: InputBubbleThemeFingerprint,
        styleID: String,
        styleVersion: UInt64 = 0
    ) -> Bool {
        guard let built else { return true }
        return built.size != size
            || built.submitOnEnter != submitOnEnter
            || built.editorKind != editorKind
            || built.theme != theme
            || built.styleID != styleID
            || built.styleVersion != styleVersion
    }
}
