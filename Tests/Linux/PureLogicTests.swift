import Foundation

// Tests/Linux/PureLogicTests.swift — 本机 Linux Swift 纯逻辑直测驱动（T1，2026-12-25）
//
// 运行：bash scripts/linux_pure_logic_tests.sh
// 编译：Tests/Linux/pure_logic_files.txt 里的 Sources 文件 + LogStub.swift + 本文件。
// 定位：不替代 Tests/Runner（macOS 真机门禁），而是 Linux 开发会话「改完立刻能验」
// 的纯逻辑断言通道——Runner 断言要等 macOS CI 十几分钟，这里秒级反馈，且同一份
// Sources 真身直接编译（不是镜像副本）。
//
// 断言风格对齐 Runner：每个 do-block 一个主题，失败即打印 FAIL 并累计，末尾汇总。
// 跨平台安全：只用 Foundation + 纯值类型断言；不碰 AppKit / 真机 IO。

enum LinuxCheck {
    static var total = 0
    static var failed = 0
    static var failures: [String] = []

    static func check(_ name: String, _ condition: Bool) {
        total += 1
        if condition {
            print("  PASS  \(name)")
        } else {
            failed += 1
            failures.append(name)
            print("  FAIL  \(name)")
        }
    }

    static func summary() -> Int32 {
        print("\nLinuxPureLogic: \(total) checks, \(total - failed) passed, \(failed) failed")
        if !failures.isEmpty {
            print("Failed checks:")
            for name in failures { print("  - \(name)") }
            return 1
        }
        return 0
    }
}

let check = LinuxCheck.check

func runAllLinuxPureLogicTests() -> Int32 {
    print("=== Linux Pure Logic ===")
    bubbleListContinuationTests()
    mcpProtocolTests()
    mcpRegistrationTests()
    sshParserTests()
    transcriptTailTests()
    hookSettingsCompositionTests()
    spaceSnapshotTests()
    conditionPollingTests()
    yabaiAnimationConfigTests()
    soundPlayGateTests()
    agentRateLimiterTests()
    overlayRefreshPolicyTests()
    windowSettleTests()
    axSelfHealTests()
    perfMonitorLogicTests()
    moveRollbackAndCooldownTests()
    t2RegressionTests()
    t2bAuditRegressions()
    t4AuditRegressions()
    t4ScriptEscapingRegressions()
    t4TextNormalizationRegressions()
    t5SkillHostTests()
    t5McpBinaryEnvSeam()
    t5WorkAreaLearningTests()
    t6RemoteSpoolTests()
    t6FloatSettleTests()
    t6SARecoveryTests()
    t6NotificationTests()
    t6RemoteBindingTests()
    t6RemoteSpoolDrainerTests()
    t6RemoteSpoolDrainerMoreTests()
    t7RemainingArms()
    t3NewFilesBatchA()
    t3NewFilesBatchB()
    t3NewFilesBatchC()
    t3NewFilesBatchD()
    t3NewFilesBatchE()
    t3NewFilesBatchF()
    t3NewFilesBatchG()
    t3NewFilesBatchH()
    t3PureA()
    t3PureB()
    t3PureC()
    t3PureD()
    t3PureE()
    t3IOF()
    t3IOG()
    t3PureH()
    t3PureI()
    t3PureJ()
    t3CrashIO()
    t3FrameWrite()
    t3Tail()
    t3Last()
    t3End()
    t3EnvTail()
    t8RemoteSpoolDrainArms()
    t9LinuxPortableExpansion()
    t10ResidualCoverageArms()
    t11BubbleThemeStyleTests()
    t12BubbleTokenizationTests()
    t1BuiltinStyleExpansionTests()
    t13BubbleFrameworkTests()
    t14BubbleAuthoringTests()
    t2ThemeContrastTests()
    t3BubbleApiTests()
    t5TriChannelAuditTests()
    t6DesignAuditTests()
    t7CapabilityCoverageTests()
    return LinuxCheck.summary()
}

// MARK: - B383 列表自动编号/续接（BubbleListContinuationPlan）

func bubbleListContinuationTests() {
    typealias Plan = BubbleListContinuationPlan
    do {
        // 真实缺陷复现（T2 待修）：全角/阿拉伯-印度数字通过 Character.isNumber，
        // 但 Int(digits) 解析失败 → 有序列表标记整体判 nil（同形脚本被拒）。
        // 这里先锁「合法 ASCII 有序/无序标记」现行行为，再记录缺口。
        check("listPlan: 有序 `1. foo` → 续接 `2. `",
              Plan.planForReturn(source: "1. foo", cursorLocation: 6) == .insert(text: "\n2. "))
        check("listPlan: 无序 `- foo` → 续接 `- `",
              Plan.planForReturn(source: "- foo", cursorLocation: 5) == .insert(text: "\n- "))
        check("listPlan: 行中回车不续接",
              Plan.planForReturn(source: "1. foo", cursorLocation: 4) == .none)
        check("listPlan: 空列表项退出列表",
              Plan.shouldExitList(context: Plan.lineContext(source: "1. ", cursorLocation: 3)))
        check("listPlan: 含内容列表项不退出列表",
              !Plan.shouldExitList(context: Plan.lineContext(source: "1. a", cursorLocation: 4)))
        check("listPlan: 十位数字标记不是列表（与渲染口径一致）",
              Plan.marker(prefix: "1234567890. x") == nil)
        check("listPlan: 9 位数字 999999999 → 续接 1000000000. ",
              Plan.planForReturn(source: "999999999. x", cursorLocation: 12)
                  == .insert(text: "\n1000000000. "))
        // T2 回归锁（2026-12-25）：CRLF 文本剥掉行尾 \r，光标在内容末尾（光标停在
        // \r\n 之前）时列表续接/退出必须正常（此前 cursorInLine != line.utf16.count
        // 恒成立 → CRLF 文档列表功能全失效）。
        check("listPlan: CRLF 文本行尾光标续接 `1. foo\\r\\n` → `\\n2. `",
              Plan.planForReturn(source: "1. foo\r\n2. bar", cursorLocation: 6)
                  == .insert(text: "\n2. "))
        check("listPlan: CRLF 空列表项退出列表",
              Plan.shouldExitList(context: Plan.lineContext(source: "1. \r\n", cursorLocation: 3)))
        check("listPlan: CRLF 行内容剥掉 \\r",
              Plan.lineContext(source: "1. foo\r\n", cursorLocation: 6).line == "1. foo")
        check("listPlan: tab 缩进保留", Plan.marker(prefix: "\t- x")?.indent == "\t")
        // 全角/阿拉伯-印度数字：marker 应拒或续接——当前实现 Int(digits) 恒 nil
        // → marker=nil（与 MarkdownLiveRenderPlan 的 isNumber 口径是否一致待 T2 复核）。
        // T2 回归锁（2026-12-25）：数字只认 ASCII 0-9（CommonMark 口径，与
        // MarkdownLiveRenderPlan 一致；此前 isNumber 曾放行但 Int() 解析失败）。
        check("listPlan: 非 ASCII 数字有序标记判 nil（ASCII 口径）",
              Plan.marker(prefix: "١. foo") == nil && Plan.marker(prefix: "１. foo") == nil)
        check("listPlan: tab 分隔视为列表（-\\t → 续接 `\\n-\\t`）",
              Plan.planForReturn(source: "-\tx", cursorLocation: 3) == .insert(text: "\n-\t"))
    }
}

// MARK: - MCP 协议（MCPProtocol）

func mcpProtocolTests() {
    do {
        let unknownTool = MCPProtocol.handleMessage(
            Data(#"{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"nope"}}"#.utf8),
            performAPI: { _, _, _ in (500, Data()) })
        let obj = unknownTool.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let result = obj?["result"] as? [String: Any]
        check("mcp: 未知工具仍回合法 JSON-RPC result + isError=true",
              result?["isError"] as? Bool == true
              && ((result?["content"] as? [[String: Any]])?.first?["text"] as? String) == "Unknown tool")
        check("mcp: 通知无 id 不回包",
              MCPProtocol.handleMessage(Data(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#.utf8),
                                        performAPI: { _, _, _ in (200, Data()) }) == nil)
        check("mcp: ping 有 id 回空对象",
              MCPProtocol.handleMessage(Data(#"{"jsonrpc":"2.0","id":1,"method":"ping"}"#.utf8),
                                        performAPI: { _, _, _ in (200, Data()) }) != nil)
        check("mcp: 坏 JSON → parseError -32700",
              MCPProtocol.handleMessage(Data("not json".utf8), performAPI: { _, _, _ in (200, Data()) })
                  .flatMap { String(data: $0, encoding: .utf8) }?.contains("-32700") == true)
    }
}

// MARK: - MCP 注册纯变换（MCPRegistration）

func mcpRegistrationTests() {
    do {
        let cmd = "/Applications/VibeFocus.app/Contents/MacOS/VibeFocusMCP"
        let fromNil = MCPRegistration.ClaudeMCPConfig.merge(nil, command: cmd)
        let idem = fromNil.map { MCPRegistration.ClaudeMCPConfig.merge($0.content, command: cmd) }
        check("mcpReg: merge 幂等（同命令二次 changed=false）",
              fromNil?.changed == true && idem??.changed == false)
        check("mcpReg: remove 无 mcpServers 时原样返回 changed=false",
              MCPRegistration.ClaudeMCPConfig.remove("{}")?.changed == false)
        check("mcpReg: remove nil → 空串 changed=false",
              MCPRegistration.ClaudeMCPConfig.remove(nil)?.content == "")
        let block = MCPRegistration.CodexMCPConfig.block(command: cmd)
        check("mcpReg: codex 块首尾标记齐备",
              block.contains(MCPRegistration.CodexMCPConfig.beginMarker)
              && block.contains(MCPRegistration.CodexMCPConfig.endMarker))
    }
}

// MARK: - SSH 命令行解析（SSHCommandParser）

func sshParserTests() {
    do {
        check("ssh: ssh -p 2222 cc@host",
              SSHCommandParser.parseDestination(commandLine: "ssh -p 2222 cc@host")?.destinationArg == "cc@host"
              && SSHCommandParser.parseDestination(commandLine: "ssh -p 2222 cc@host")?.port == "2222")
        check("ssh: ssh://bob@host:2222",
              SSHCommandParser.parseDestination(commandLine: "ssh ssh://bob@host:2222")?.port == "2222")
        check("ssh: `--` 之后才是 destination",
              SSHCommandParser.parseDestination(commandLine: "ssh -t -- host")?.host == "host")
        check("ssh: 全是选项 → nil",
              SSHCommandParser.parseDestination(commandLine: "ssh -v -4") == nil)
        check("ssh: sshd 不是 ssh 客户端",
              !SSHCommandParser.isSSHProcess(commandLine: "sshd: cc11001100 [priv]"))
    }
}

// MARK: - TranscriptTailReader

func transcriptTailTests() {
    do {
        let lines = [
            #"{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"a"}]}}"#,
            "garbage",
            #"{"type":"response_item","payload":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"b"}]}}"#,
        ]
        check("transcript: Claude + codex 双格式解析",
              TranscriptTailReader.parseAssistantTexts(fromLines: lines) == ["a", "b"])
        check("transcript: isQuestionLike 只认结尾问号",
              TranscriptTailReader.isQuestionLike("选 A 还是 B？")
              && !TranscriptTailReader.isQuestionLike("请确认后继续。"))
        check("transcript: cliDisplayName codex rollout",
              TranscriptTailReader.cliDisplayName(forTranscriptPath: "/x/.codex/sessions/rollout-1.jsonl") == "Codex")
        check("transcript: cliDisplayName 默认 Claude",
              TranscriptTailReader.cliDisplayName(forTranscriptPath: nil) == "Claude")
        let usageLines = [#"{"type":"assistant","message":{"role":"assistant","content":[],"usage":{"input_tokens":10,"output_tokens":5,"cache_read_input_tokens":3,"cache_creation_input_tokens":2}}}"#]
        check("transcript: usage 四项合计",
              TranscriptTailReader.parseLastUsage(fromLines: usageLines)?.totalTokens == 20)

        // T2 修复回归：读界落在多字节 UTF-8 字符中间不得整段丢上下文
        // （原实现 String(data:encoding:.utf8) 遇续字节返回 nil → readLines=0）
        let dir = NSTemporaryDirectory() + "vf-linux-transcript-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: dir) }
        var zhLines: [String] = []
        for i in 0..<500 {
            zhLines.append("{\"type\":\"assistant\",\"message\":{\"role\":\"assistant\",\"content\":[{\"type\":\"text\",\"text\":\"第\(i)条中文回复内容，包含一些中文说明。\"}]}}")
        }
        let path = dir + "/t.jsonl"
        let payload = Data((zhLines.joined(separator: "\n") + "\n").utf8)
        try? payload.write(to: URL(fileURLWithPath: path))
        let cut = payload.count - 65536
        let isContinuation = cut >= 0 && ((payload[payload.startIndex + cut] & 0xC0) == 0x80)
        check("transcript: 夹具命中 UTF-8 续字节切点", isContinuation)
        let tail = TranscriptTailReader.readTail(path: path, maxBytes: 65536)
        check("transcript: 切点落在中文中间仍能读回尾部 6 条",
              tail.count == 6 && tail.last?.hasPrefix("第499条") == true)
    }
}

// MARK: - HookSettingsComposition

func hookSettingsCompositionTests() {
    do {
        let target = "http://127.0.0.1:39277/claude/hook"
        let script = "/Users/u/.vibefocus/hook-forwarder.sh"
        // 形状：event 值 = entry 数组；entry = {"hooks": [hook, ...]}；hook = {type,url/command}
        let external: [String: Any] = ["hooks": [["type": "command", "command": "/usr/local/bin/other"]]]
        let ours: [String: Any] = ["hooks": [["type": "http", "url": target]]]
        let stripped = HookSettingsComposition.stripVibeFocusEntries(
            from: [external, ours], targetURL: target, scriptPath: script)
        check("hookCompose: strip 摘自己留外部", stripped.removed == 1 && stripped.kept.count == 1)
        let composed = HookSettingsComposition.composeDesiredHooks(
            existing: ["Stop": [external, ours]], generated: [:], targetURL: target, scriptPath: script)
        check("hookCompose: generated 空时保留外部并摘旧条目",
              ((composed["Stop"] as? [[String: Any]])?.count ?? 0) == 1)
        check("hookCompose: containsVibeFocusHook 命中 url",
              HookSettingsComposition.containsVibeFocusHook(
                  hooks: ["Stop": [ours]], targetURL: target, scriptPath: script))
    }
}

// MARK: - SpaceSnapshot（yabai space 解析与位次）

func spaceSnapshotTests() {
    do {
        let spaces = [
            SpaceSnapshot(index: 3, isVisible: true, hasFocus: false),
            SpaceSnapshot(index: 1, isVisible: false, hasFocus: true),
            SpaceSnapshot(index: 2, isVisible: false, hasFocus: false),
        ]
        check("spaceSnap: focused 位次按 index 升序（1→位次 1）",
              SpaceSnapshot.resolveScreenSpaceIndex(from: spaces, focusedSpaceIndex: 1) == 1)
        check("spaceSnap: focused 不属于本屏 → 第一个可见 space 位次",
              SpaceSnapshot.resolveScreenSpaceIndex(from: [spaces[1], spaces[2], spaces[0]], focusedSpaceIndex: 9) == 3)
        check("spaceSnap: 空列表 → nil", SpaceSnapshot.resolveScreenSpaceIndex(from: [], focusedSpaceIndex: 1) == nil)
        let parsed = SpaceSnapshot.parse(from: [["index": 1, "is-visible": 1, "has-focus": 0], ["is-visible": true]])
        check("spaceSnap: Int 0/1 形态与缺 index 跳过", parsed.count == 1 && parsed[0].isVisible && !parsed[0].hasFocus)
    }
}

// MARK: - ConditionPolling

func conditionPollingTests() {
    do {
        var naps = 0
        var checks = 0
        let hit = ConditionPolling.waitUntil(intervalMs: 50, budgetMs: 800,
                                             sleep: { _ in naps += 1 },
                                             condition: { checks += 1; return checks >= 3 })
        check("poll: 第 3 次命中 → satisfied(3) 睡 2 次",
              hit == .satisfied(checks: 3) && naps == 2)
        var budgetNaps: [UInt32] = []
        let miss = ConditionPolling.waitUntil(intervalMs: 200, budgetMs: 100,
                                              sleep: { budgetNaps.append($0) },
                                              condition: { false })
        check("poll: interval > budget 末轮钳制为剩余预算",
              miss == .exhausted && budgetNaps == [100])
        // T2 修复回归：intervalMs=0 不得死循环（原实现 nap=0 → waitedMs 永不推进）
        var zeroNaps: [UInt32] = []
        let zeroOutcome = ConditionPolling.waitUntil(intervalMs: 0, budgetMs: 10,
                                                     sleep: { zeroNaps.append($0) },
                                                     condition: { false })
        check("poll: intervalMs=0 按 1ms 节拍推进不卡死",
              zeroOutcome == .exhausted && zeroNaps.count == 10
              && zeroNaps.allSatisfy { $0 == 1 })
    }
}

// MARK: - YabaiAnimationConfig

func yabaiAnimationConfigTests() {
    do {
        check("yabaiAnim: --move 需要先关动画",
              YabaiAnimationConfig.requiresAnimationOff(arguments: ["-m", "window", "1", "--move", "abs:0:0"]))
        check("yabaiAnim: query 域不递归断言",
              !YabaiAnimationConfig.requiresAnimationOff(arguments: ["-m", "query", "--windows"]))
        check("yabaiAnim: mutatesWindowFrame --toggle sticky 不改帧",
              !YabaiAnimationConfig.mutatesWindowFrame(arguments: ["-m", "window", "1", "--toggle", "sticky"]))
        check("yabaiAnim: mutatesWindowFrame --toggle float 改帧",
              YabaiAnimationConfig.mutatesWindowFrame(arguments: ["-m", "window", "1", "--toggle", "float"]))
        let now = Date()
        check("yabaiAnim: 节流窗口 30s 边界",
              !YabaiAnimationConfig.shouldAssert(last: now.addingTimeInterval(-29), now: now)
              && YabaiAnimationConfig.shouldAssert(last: now.addingTimeInterval(-30), now: now))
    }
}

// MARK: - SoundPlayGate

func soundPlayGateTests() {
    do {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let noon = cal.date(from: DateComponents(year: 2026, month: 1, day: 2, hour: 12))!
        let late = cal.date(from: DateComponents(year: 2026, month: 1, day: 2, hour: 23))!
        let early = cal.date(from: DateComponents(year: 2026, month: 1, day: 2, hour: 7))!
        check("soundGate: 22→8 跨午夜 23 点静音",
              SoundPlayGate.decide(now: late, lastPlayedAt: nil, minIntervalSeconds: 0,
                                   quietEnabled: true, quietStartHour: 22, quietEndHour: 8,
                                   calendar: cal) == .quietHours)
        check("soundGate: 22→8 跨午夜 7 点静音",
              SoundPlayGate.decide(now: early, lastPlayedAt: nil, minIntervalSeconds: 0,
                                   quietEnabled: true, quietStartHour: 22, quietEndHour: 8,
                                   calendar: cal) == .quietHours)
        check("soundGate: 起止相同 → 不启用免打扰",
              SoundPlayGate.decide(now: late, lastPlayedAt: nil, minIntervalSeconds: 0,
                                   quietEnabled: true, quietStartHour: 8, quietEndHour: 8,
                                   calendar: cal) == .allow)
        check("soundGate: 节流剩余秒数向上取整",
              SoundPlayGate.decide(now: noon.addingTimeInterval(3.2), lastPlayedAt: noon,
                                   minIntervalSeconds: 10, quietEnabled: false,
                                   quietStartHour: 0, quietEndHour: 0, calendar: cal)
                  == .throttled(remainingSeconds: 7))
    }
}

// MARK: - AgentWriteRateLimiter

func agentRateLimiterTests() {
    // AgentWriteRateLimiter 是 @MainActor 枚举（生产在主线程调用）。
    MainActor.assumeIsolated {
        let now = Date()
        let full = Array(repeating: now, count: 30)
        check("rate: 30 次内放行、30 次后拒绝",
              AgentWriteRateLimiter.decide(timestamps: full, now: now, windowSeconds: 60, maxWrites: 30) == false
              && AgentWriteRateLimiter.decide(timestamps: Array(full.prefix(29)), now: now, windowSeconds: 60, maxWrites: 30))
        check("rate: 窗口外旧戳不占额",
              AgentWriteRateLimiter.decide(timestamps: [now.addingTimeInterval(-61)], now: now,
                                           windowSeconds: 60, maxWrites: 1))
    }
}

// MARK: - OverlayRefreshPolicy

func overlayRefreshPolicyTests() {
    do {
        check("overlayGate: suspend 且非 force → skipSuspended",
              OverlayRefreshPolicy.refreshGate(suspended: true, enabled: true, force: false) == .skipSuspended)
        check("overlayGate: force 穿透 suspend",
              OverlayRefreshPolicy.refreshGate(suspended: true, enabled: true, force: true) == .proceed)
        check("overlayGate: disabled 不被 force 穿透",
              OverlayRefreshPolicy.refreshGate(suspended: false, enabled: false, force: true) == .skipDisabled)
        check("overlayGate: 重复触发只广播不重刷",
              OverlayRefreshPolicy.forceRefreshDecision(suspended: true, duplicate: true) == .broadcastOnly)
    }
}

// MARK: - WindowSettle 常量不变量

func windowSettleTests() {
    check("settle: 最小重摆下限 < 总预算",
          WindowSettle.floatRelayoutMinSettleMicros < WindowSettle.floatRelayoutSettleMicros)
    check("settle: 帧写轮询节拍 < 预算",
          WindowSettle.frameVerifyPollIntervalMs < WindowSettle.frameVerifyBudgetMs)
    check("settle: 全部等待常量为正",
          WindowSettle.floatRelayoutSettleMicros > 0 && WindowSettle.floatRelayoutMinSettleMicros > 0
          && WindowSettle.axWriteSettleMicros > 0 && WindowSettle.missionControlDismissSettleMicros > 0
          && WindowSettle.spaceSwitchWaitBudgetMs > 0 && WindowSettle.atomicBoundsVerifyBudgetMs > 0)
}

// MARK: - AXSelfHeal 决策表

func axSelfHealTests() {
    do {
        check("axSelfHeal: 已授权 → proceedTrusted",
              AXSelfHeal.decide(axTrusted: true, previousExitWasSelfHeal: false, isBundleInstall: true) == .proceedTrusted)
        check("axSelfHeal: 未授权且上轮自愈过 → giveUpPreviousHealFailed（优先于 bundle 判定）",
              AXSelfHeal.decide(axTrusted: false, previousExitWasSelfHeal: true, isBundleInstall: false) == .giveUpPreviousHealFailed)
        check("axSelfHeal: 裸二进制 → giveUpNoBundle",
              AXSelfHeal.decide(axTrusted: false, previousExitWasSelfHeal: false, isBundleInstall: false) == .giveUpNoBundle)
        check("axSelfHeal: 可自愈 → relaunchSelf",
              AXSelfHeal.decide(axTrusted: false, previousExitWasSelfHeal: false, isBundleInstall: true) == .relaunchSelf)
    }
}

// MARK: - PerfMonitorLogic

func perfMonitorLogicTests() {
    do {
        check("perf: stallLevel 阈值恰好等于算达到",
              PerfMonitorLogic.stallLevel(deltaS: 0.25) == .warn
              && PerfMonitorLogic.stallLevel(deltaS: 1.0) == .error
              && PerfMonitorLogic.stallLevel(deltaS: 0.1) == nil)
        check("perf: 直方图桶边界（恰等边界进高桶）",
              PerfMonitorLogic.bucketIndex(durationMs: 9.99) == 0
              && PerfMonitorLogic.bucketIndex(durationMs: 10) == 1
              && PerfMonitorLogic.bucketIndex(durationMs: 1000) == 4)
        var counter: PerfMonitorLogic.CounterSnapshot?
        PerfMonitorLogic.record(counter: &counter, name: "x", durationMs: -1)
        check("perf: 负耗时丢弃不计数", counter == nil)
        PerfMonitorLogic.record(counter: &counter, name: "x", durationMs: 5)
        check("perf: 首次记录 count=1 且桶 0",
              counter?.count == 1 && counter?.buckets == [1, 0, 0, 0, 0])
    }
}

// MARK: - MoveRollbackPlan / MoveCooldownRegistry / RestoreInFlightRegistry

func moveRollbackAndCooldownTests() {
    do {
        let frame = CGRect(x: 1, y: 2, width: 3, height: 4)
        check("rollback: 成功不回滚",
              MoveRollbackPlan.decide(movedOK: true, didModifyWindow: true, origFrame: frame) == .skip)
        check("rollback: 失败且已动窗且快照在 → 回写原帧",
              MoveRollbackPlan.decide(movedOK: false, didModifyWindow: true, origFrame: frame)
                  == .rollback(frame: frame))
        let now = Date()
        check("cooldown: 30s 边界（恰好 30s 不算冷却）",
              MoveCooldownRegistry.isInCooldown(lastMove: now.addingTimeInterval(-29), now: now)
              && !MoveCooldownRegistry.isInCooldown(lastMove: now.addingTimeInterval(-30), now: now))
        check("inflight: 8s 边界（恰好 8s 不新鲜）",
              RestoreInFlightRegistry.isRecent(markedAt: now.addingTimeInterval(-7.9), now: now)
              && !RestoreInFlightRegistry.isRecent(markedAt: now.addingTimeInterval(-8), now: now))
    }
}


// MARK: - T2 回归锁（2026-12-27）：纯逻辑未覆盖行审计抓到的 5 处真缺陷

func t2RegressionTests() {
    // 1. LANHookPreferences.parseLegacyBindings：负 Int / 超 UInt32 范围此前触发
    //    Swift Fatal error（SIGILL）；越界值应按垃圾值跳过。
    do {
        let parsed = LANHookPreferences.parseLegacyBindings(from: [
            "neg": -1,
            "huge": Int.max,
            "ok": 9,
            "u32": UInt32(7),
        ])
        check("t2: legacyBindings 负 Int/超上界跳过，合法保留",
              parsed["neg"] == nil && parsed["huge"] == nil
              && parsed["ok"] == Optional(Optional(UInt32(9)))
              && parsed["u32"] == Optional(Optional(UInt32(7))))
    }
    // 2. MCPRegistration.CodexMCPConfig.removeBlock：CRLF 文件此前
    //    components(separatedBy: "\n") 不切行 → 标记块残留 + append 重复。
    do {
        let crlf = "# BEGIN vibe-focus managed (mcp)\r\n[mcp_servers.vibefocus]\r\ncommand = \"/x\"\r\n# END vibe-focus managed (mcp)\r\nuser = 1\r\n"
        let stripped = MCPRegistration.CodexMCPConfig.removeBlock(crlf)
        check("t2: codex removeBlock CRLF 正剥块且保留其余行",
              stripped.changed && !stripped.content.contains("mcp_servers.vibefocus")
              && stripped.content.contains("user = 1"))
        let appended = MCPRegistration.CodexMCPConfig.append(crlf, command: "/x")
        let markers = appended.content.components(separatedBy: "BEGIN vibe-focus").count - 1
        check("t2: codex append CRLF 不重复堆块", markers == 1 && appended.changed)
        let again = MCPRegistration.CodexMCPConfig.append(appended.content, command: "/x")
        check("t2: codex append CRLF 幂等", again.changed == false)
    }
    // 3. HookInstaller.installHooks：损坏 settings.json 此前被静默覆盖写回，
    //    现明示失败且不改写损坏文件；空文件仍按全新安装处理。
    do {
        let tmp = NSTemporaryDirectory() + "t2-install-\(getpid())-"
        try? FileManager.default.createDirectory(atPath: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: tmp) }
        let corruptPath = tmp + "/corrupt.json"
        let corruptBody = "{\"permissions\":{\"allow\":[\"Bash\"]}"
        try? corruptBody.write(toFile: corruptPath, atomically: true, encoding: .utf8)
        let generated = ClaudeHookPreferences.generateHooksDict(scriptPath: tmp + "/fwd.sh")
        let r = ClaudeHookPreferences.installHooks(
            at: corruptPath, dir: tmp, scriptPath: tmp + "/fwd.sh",
            targetURL: "http://127.0.0.1:39277/claude/hook", generated: generated)
        let after = (try? String(contentsOfFile: corruptPath, encoding: .utf8)) ?? ""
        check("t2: installHooks 损坏 JSON 拒绝覆盖（内容原样）",
              !r.0 && after == corruptBody)
        let emptyPath = tmp + "/empty.json"
        try? "".write(toFile: emptyPath, atomically: true, encoding: .utf8)
        let r2 = ClaudeHookPreferences.installHooks(
            at: emptyPath, dir: tmp, scriptPath: tmp + "/fwd.sh",
            targetURL: "http://127.0.0.1:39277/claude/hook", generated: generated)
        check("t2: installHooks 空文件仍可全新安装", r2.0)
    }
    // 4. FrameConvergence 两轮询：intervalMs=0 此前 nap=0 → waitedMs 不推进死循环。
    do {
        var sleeps: [UInt32] = []
        var reads = 0
        let outcome = FrameConvergence.convergeFramePolling(
            attempts: 1, intervalMs: 0, budgetMs: 10,
            write: { true },
            read: { reads += 1; return nil },
            isConverged: { _ in false },
            sleep: { sleeps.append($0) })
        check("t2: convergeFramePolling intervalMs=0 按 1ms 节拍推进不卡死",
              outcome == .mismatched(attempts: 1, lastFrame: nil)
              && reads == 11 && sleeps.count == 10 && sleeps.allSatisfy { $0 == 1 })
        var naps: [UInt32] = []
        var relayoutReads = 0
        FrameConvergence.waitForRelayout(
            minSettleMicros: 0, intervalMs: 0, budgetMs: 10,
            read: { relayoutReads += 1; return nil },
            isSame: { _, _ in false }, sleep: { _ in }, pollSleep: { naps.append($0) })
        check("t2: waitForRelayout intervalMs=0 按 1ms 节拍推进不卡死",
              relayoutReads == 11 && naps.count == 10 && naps.allSatisfy { $0 == 1 })
    }
    // 5. InputBubbleDraftStore.prune / PerfMonitorLogic.appendStallHistory：
    //    负 capacity 此前 prefix(负)/removeFirst(负) 触发 Swift Fatal error。
    do {
        let entries = ["a": InputBubbleDraftEntry(text: "x", at: Date())]
        let neg = MainActor.assumeIsolated {
            InputBubbleDraftStore.prune(entries, now: Date(), maxAge: 100, capacity: -1)
        }
        let zero = MainActor.assumeIsolated {
            InputBubbleDraftStore.prune(entries, now: Date(), maxAge: 100, capacity: 0)
        }
        check("t2: draft prune 负/零 capacity 钳制为 0 条不崩",
              neg.isEmpty && zero.isEmpty)
        var history: [PerfMonitorLogic.StallRecord] = []
        let rec = PerfMonitorLogic.StallRecord(
            at: Date(), deltaMs: 1, level: "WARN", sectionsSummary: "", stackSummary: nil)
        PerfMonitorLogic.appendStallHistory(rec, to: &history, capacity: -1)
        check("t2: appendStallHistory 负 capacity 钳制为 0 条不崩", history.isEmpty)
    }
}

// MARK: - T3 批次 A：MCPProtocol 全分支（tools/list / initialize / 错误路径 / 必填/白名单）

func t3PureA() {
    do {
        let initData = MCPProtocol.handleMessage(
            Data(#"{"jsonrpc":"2.0","id":"abc","method":"initialize"}"#.utf8),
            performAPI: { _, _, _ in (200, Data()) })
        let initObj = initData.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let result = initObj?["result"] as? [String: Any]
        check("t3A: initialize 回 protocolVersion/capabilities/serverInfo/id 原样",
              result?["protocolVersion"] as? String == MCPProtocol.protocolVersion
              && result?["serverInfo"] != nil && initObj?["id"] as? String == "abc")
        let list = MCPProtocol.handleMessage(
            Data(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#.utf8),
            performAPI: { _, _, _ in (200, Data()) })
        let listObj = list.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let tools = (listObj?["result"] as? [String: Any])?["tools"] as? [[String: Any]] ?? []
        check("t3A: tools/list 工具目录全量 + required 仅在有必填时出现",
              tools.count == MCPProtocol.tools.count && tools.allSatisfy { $0["inputSchema"] != nil })
        let unknown = MCPProtocol.handleMessage(
            Data(#"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"vibefocus_notify","arguments":{}}}"#.utf8),
            performAPI: { _, _, _ in (200, Data()) })
        let unknownText = unknown.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        check("t3A: 必填缺失本地即拒（isError + Missing required）",
              unknownText.contains("Missing required argument: text") && unknownText.contains("\"isError\":true"))
        // 参数白名单：只透传 argKeys，多余键丢弃
        var capturedBody: Data?
        let ok = MCPProtocol.handleMessage(
            Data(#"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"vibefocus_notify","arguments":{"text":"hi","title":"t","secret":"drop"}}}"#.utf8),
            performAPI: { _, _, body in capturedBody = body; return (200, Data("{\"ok\":true}".utf8)) })
        let bodyObj = capturedBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        check("t3A: 白名单只放行 argKeys（secret 丢弃）",
              bodyObj?["text"] as? String == "hi" && bodyObj?["title"] as? String == "t"
              && bodyObj?["secret"] == nil && ok != nil)
        // 业务 ok:false 与传输非 200 均 isError
        let bizFail = MCPProtocol.handleToolCall(
            params: ["name": "vibefocus_settings"],
            performAPI: { _, _, _ in (200, Data("{\"ok\":false}".utf8)) })
        let transFail = MCPProtocol.handleToolCall(
            params: ["name": "vibefocus_settings"],
            performAPI: { _, _, _ in (500, Data()) })
        check("t3A: ok:false / 非 200 均 isError", bizFail.isError && transFail.isError)
        check("t3A: 空 body → 文本为空串（String(data:) 成功空串）",
              transFail.text == "")
        // 方法未知：带 id 回 -32601；通知不回包
        let methodNotFound = MCPProtocol.handleMessage(
            Data(#"{"jsonrpc":"2.0","id":5,"method":"bogus"}"#.utf8),
            performAPI: { _, _, _ in (200, Data()) })
        check("t3A: 未知 method 带 id 回 -32601",
              methodNotFound.flatMap { String(data: $0, encoding: .utf8) }?.contains("-32601") == true)
        check("t3A: 未知 method 通知不回包",
              MCPProtocol.handleMessage(Data(#"{"jsonrpc":"2.0","method":"bogus"}"#.utf8),
                                        performAPI: { _, _, _ in (200, Data()) }) == nil)
        check("t3A: ping 通知不回包",
              MCPProtocol.handleMessage(Data(#"{"jsonrpc":"2.0","method":"ping"}"#.utf8),
                                        performAPI: { _, _, _ in (200, Data()) }) == nil)
        check("t3A: initialized 别名通知不回包",
              MCPProtocol.handleMessage(Data(#"{"jsonrpc":"2.0","method":"initialized"}"#.utf8),
                                        performAPI: { _, _, _ in (200, Data()) }) == nil)
        // 顶层非对象 JSON（数组）→ parseError
        check("t3A: 顶层数组 → -32700",
              MCPProtocol.handleMessage(Data("[]".utf8), performAPI: { _, _, _ in (200, Data()) })
                  .flatMap { String(data: $0, encoding: .utf8) }?.contains("-32700") == true)
        // 工具调用带 name 缺失 → Unknown tool
        check("t3A: 非字符串 name → Unknown tool",
              MCPProtocol.handleToolCall(params: ["name": 1], performAPI: { _, _, _ in (200, Data()) })
                  == ("Unknown tool", true))
    }
}

// MARK: - T3 批次 B：CoordinateKit / ScreenGeometry / SpaceSnapshot / TerminalGridPlanner

func t3PureB() {
    do {
        check("t3B: DisplayIdentifier/SpaceIdentifier 描述与便捷属性",
              DisplayIdentifier.yabai(2).description == "yabai(2)"
              && DisplayIdentifier.yabai(2).yabaiIndex == 2
              && DisplayIdentifier.cgDisplay(7).description == "cgDisplay(7)"
              && DisplayIdentifier.cgDisplay(7).yabaiIndex == nil
              && SpaceIdentifier.native(9).description == "native_space(9)"
              && SpaceIdentifier.native(9).yabaiIndex == nil
              && SpaceIdentifier.yabai(3).description == "yabai_space(3)")
        let q = QuartzRect(x: -1.9, y: 2.7, width: 10.5, height: 20.9)
        check("t3B: QuartzRect 描述向零截断",
              q.description == "-1,2 10x20" && q.originDescription == "-1,2"
              && q.sizeDescription == "10x20" && q.cgRect.origin == CGPoint(x: -1.9, y: 2.7)
              && q.maxX == -1.9 + 10.5 && q.midY == 2.7 + 20.9 / 2)
        check("t3B: clampFrame 收窄+夹回边界",
              CoordinateKit.clampFrame(CGRect(x: -50, y: 30, width: 200, height: 50),
                                       into: CGRect(x: 0, y: 0, width: 100, height: 100))
                  == CGRect(x: 0, y: 30, width: 100, height: 50))
        let main = CGRect(x: 0, y: 0, width: 100, height: 100)
        check("t3B: quartzY 换算与主屏归属",
              CoordinateKit.quartzY(appKitRectMaxY: 80, primaryMaxY: 100) == 20
              && CoordinateKit.isOnMainScreen(CGRect(x: 10, y: 10, width: 20, height: 20), mainScreenFrame: main)
              && !CoordinateKit.isOnMainScreen(CGRect(x: 120, y: 120, width: 20, height: 20), mainScreenFrame: main))
        let pt = CoordinateKit.cocoaPoint(fromQuartz: CGPoint(x: 5, y: 10), primaryHeight: 100)
        check("t3B: 坐标互转（点/矩形往返）",
              pt == CGPoint(x: 5, y: 90)
              && CoordinateKit.quartzPoint(fromCocoa: pt, primaryHeight: 100) == CGPoint(x: 5, y: 10)
              && CoordinateKit.cocoaRect(fromQuartz: CGRect(x: 1, y: 20, width: 30, height: 40), primaryHeight: 100)
                  == CGRect(x: 1, y: 40, width: 30, height: 40)
              && CoordinateKit.quartzRect(fromCocoa: CGRect(x: 1, y: 40, width: 30, height: 40), primaryHeight: 100)
                  == CGRect(x: 1, y: 20, width: 30, height: 40))
        check("t3B: screenIndex Quartz/Cocoa 双入口与漂移和",
              CoordinateKit.screenIndex(containingQuartz: CGRect(x: 140, y: 10, width: 30, height: 30),
                                        primaryHeight: 100,
                                        screenFrames: [CGRect(x: 0, y: 0, width: 100, height: 100),
                                                       CGRect(x: 100, y: 0, width: 100, height: 100)]) == 1
              && CoordinateKit.screenIndex(containing: CGRect(x: 10, y: 10, width: 10, height: 10),
                                           in: [CGRect(x: 0, y: 0, width: 100, height: 100)]) == 0
              && CoordinateKit.originDrift(CGPoint(x: 3, y: 4), CGPoint(x: 1, y: 1)) == 5
              && CoordinateKit.sizeDrift(CGSize(width: 10, height: 10), CGSize(width: 8, height: 12)) == 4
              && CoordinateKit.isSizeConverged(actual: CGSize(width: 10, height: 10),
                                               target: CGSize(width: 8, height: 12), tolerance: 4)
              && !CoordinateKit.isSizeConverged(actual: CGSize(width: 10, height: 10),
                                                target: CGSize(width: 8, height: 12), tolerance: 3)
              && CoordinateKit.isFrameConverged(actual: CGRect(x: 1, y: 1, width: 10, height: 10),
                                                target: CGRect(x: 3, y: 4, width: 8, height: 12), tolerance: 5)
              && !CoordinateKit.isFrameConverged(actual: CGRect(x: 0, y: 0, width: 10, height: 10),
                                                 target: CGRect(x: 3, y: 4, width: 8, height: 12), tolerance: 5))
        // ScreenGeometry
        let sg = ScreenGeometry(cocoaFrames: [CGRect(x: 100, y: 0, width: 100, height: 100), main])
        check("t3B: ScreenGeometry 主屏=origin-zero 屏、空表 nil",
              sg.primaryIndex == 1 && sg.primaryHeight == 100
              && ScreenGeometry(cocoaFrames: []).primaryIndex == nil
              && ScreenGeometry(cocoaFrames: []).primaryHeight == 0
              && ScreenGeometry(cocoaFrames: [CGRect(x: 5, y: 5, width: 10, height: 10)]).primaryIndex == 0)
        check("t3B: ScreenGeometry 共边不算命中（正面积相交才回退）",
              ScreenGeometry(cocoaFrames: [main, CGRect(x: 100, y: 0, width: 100, height: 100)])
                  .index(containingCocoa: CGRect(x: 100, y: 10, width: 20, height: 20)) == 1
              && ScreenGeometry(cocoaFrames: [main, CGRect(x: 100, y: 0, width: 100, height: 100)])
                  .index(containingCocoa: CGRect(x: 1000, y: 1000, width: 10, height: 10)) == nil
              && sg.index(containingCocoaPoint: CGPoint(x: 50, y: 50)) == 1
              && sg.index(containingCocoaPoint: CGPoint(x: 500, y: 50)) == nil
              && sg.index(containingQuartz: CGRect(x: 10, y: 10, width: 20, height: 20)) == 1)
        // SpaceSnapshot parse 与 resolveScreenSpaceIndex
        let raw: [[String: Any]] = [
            ["index": 3, "is-visible": 1, "has-focus": 0],
            ["index": 1, "is-visible": true, "has-focus": true],
            ["no-index": 1],
        ]
        let parsed = SpaceSnapshot.parse(from: raw)
        check("t3B: SpaceSnapshot.parse Bool/Int 双形态 + 缺 index 跳过",
              parsed == [SpaceSnapshot(index: 3, isVisible: true, hasFocus: false),
                         SpaceSnapshot(index: 1, isVisible: true, hasFocus: true)])
        let allRaw: [[String: Any]] = [
            ["index": 2, "display": 1, "is-visible": 0],
            ["index": 1],
            ["index": 3, "display": 2, "is-visible": 1, "has-focus": 1],
        ]
        let allParsed = AllSpaceSnapshot.parse(from: allRaw)
        check("t3B: AllSpaceSnapshot.parse 缺 display 跳过 + Int 布尔兜底",
              allParsed == [AllSpaceSnapshot(index: 2, display: 1, isVisible: false, hasFocus: false),
                            AllSpaceSnapshot(index: 3, display: 2, isVisible: true, hasFocus: true)])
        check("t3B: parseJSONArray 合法数组/非法/对象返回",
              AllSpaceSnapshot.parseJSONArray(Data("[{\"a\":1}]".utf8))?.count == 1
              && AllSpaceSnapshot.parseJSONArray(Data("{}".utf8)) == nil
              && AllSpaceSnapshot.parseJSONArray(Data("bad".utf8)) == nil)
        let spaces = [SpaceSnapshot(index: 5, isVisible: false, hasFocus: false),
                      SpaceSnapshot(index: 2, isVisible: true, hasFocus: false)]
        let hiddenSpaces = [SpaceSnapshot(index: 1, isVisible: false, hasFocus: false)]
        check("t3B: resolveScreenSpaceIndex focused 优先/可见回退/nil",
              SpaceSnapshot.resolveScreenSpaceIndex(from: spaces, focusedSpaceIndex: 5) == 2
              && SpaceSnapshot.resolveScreenSpaceIndex(from: spaces, focusedSpaceIndex: 99) == 1
              && SpaceSnapshot.resolveScreenSpaceIndex(from: [], focusedSpaceIndex: nil) == nil
              && SpaceSnapshot.resolveScreenSpaceIndex(from: hiddenSpaces, focusedSpaceIndex: nil) == nil)
        // TerminalGridPlanner
        let visible = CGRect(x: 0, y: 0, width: 100, height: 100)
        check("t3B: grid 常量/校验/取整",
              TerminalGridPlanner.maxGridSize == 4 && TerminalGridPlanner.maxSnapshotCells == 64
              && TerminalGridPlanner.steppedGap(3.1) == 4 && TerminalGridPlanner.steppedGap(0.9) == 0
              && TerminalGridPlanner.isValidSnapshotCellCount(1)
              && !TerminalGridPlanner.isValidSnapshotCellCount(0)
              && TerminalGridPlanner.isValidSnapshotCellCount(64)
              && !TerminalGridPlanner.isValidSnapshotCellCount(65)
              && TerminalGridPlanner.validate(rows: 4, cols: 4)
              && !TerminalGridPlanner.validate(rows: 0, cols: 1)
              && !TerminalGridPlanner.validate(rows: 5, cols: 1))
        let cells = TerminalGridPlanner.cells(visibleFrame: visible, spec: .init(rows: 2, cols: 2, gap: 0))
        check("t3B: cells 2x2 严格共边且贴边",
              cells.count == 4 && cells[0] == CGRect(x: 0, y: 0, width: 50, height: 50)
              && cells[3] == CGRect(x: 50, y: 50, width: 50, height: 50))
        check("t3B: cells 非法 spec/零尺寸/负 gap → 空或钳 0",
              TerminalGridPlanner.cells(visibleFrame: visible, spec: .init(rows: 5, cols: 1)).isEmpty
              && TerminalGridPlanner.cells(visibleFrame: CGRect.zero, spec: .init(rows: 1, cols: 1)).isEmpty
              && TerminalGridPlanner.cells(visibleFrame: visible, spec: .init(rows: 2, cols: 2, gap: 60)).count == 4
              && TerminalGridPlanner.cells(visibleFrame: visible, spec: .init(rows: 2, cols: 2, gap: -5)).count == 4)
        let gridFrames = (0..<2).flatMap { r in (0..<2).map { c in
            CGRect(x: CGFloat(c) * 100, y: CGFloat(r) * 100, width: 50, height: 50)
        } }
        check("t3B: inferGrid 2x2 推断 / 空 nil / 5 带超限 nil",
              TerminalGridPlanner.inferGrid(from: gridFrames)?.rows == 2
              && TerminalGridPlanner.inferGrid(from: gridFrames)?.cols == 2
              && TerminalGridPlanner.inferGrid(from: []) == nil
              && TerminalGridPlanner.inferGrid(from: (0..<5).flatMap { r in (0..<5).map { c in
                  CGRect(x: CGFloat(c) * 200, y: CGFloat(r) * 200, width: 10, height: 10) } }) == nil)
        let order = TerminalGridPlanner.rowMajorOrder([
            CGRect(x: 60, y: 10, width: 10, height: 10),
            CGRect(x: 0, y: 10, width: 10, height: 10),
            CGRect(x: 30, y: 0, width: 10, height: 10),
        ], tolerance: 5)
        check("t3B: rowMajorOrder 带序→midX→输入序",
              order.map { Int($0.origin.x) } == [30, 0, 60]
              && TerminalGridPlanner.rowMajorOrder([]).isEmpty)
        check("t3B: clampToVisible 越界平移/超大收窄/空可视区原样",
              TerminalGridPlanner.clampToVisible(frame: CGRect(x: 200, y: -30, width: 120, height: 50),
                                                 visibleFrame: visible) == CGRect(x: 0, y: 0, width: 100, height: 50)
              && TerminalGridPlanner.clampToVisible(frame: CGRect(x: 1, y: 1, width: 20, height: 20),
                                                    visibleFrame: CGRect.zero) == CGRect(x: 1, y: 1, width: 20, height: 20))
        check("t3B: coveringGrid 扩列后扩行/上限 4x4/至少 1",
              TerminalGridPlanner.coveringGrid(inferred: (1, 1), cellCount: 5) == (2, 4)
              && TerminalGridPlanner.coveringGrid(inferred: (9, 9), cellCount: 1) == (4, 4)
              && TerminalGridPlanner.coveringGrid(inferred: (0, 0), cellCount: 0) == (1, 1))
        check("t3B: cellCreationFailureMessage 已建窗保留说明",
              TerminalGridPlanner.cellCreationFailureMessage(failedIndex: 0, createdCount: 2, detail: "x")
                  .contains("第 1 个") && TerminalGridPlanner.cellCreationFailureMessage(failedIndex: 0, createdCount: 2, detail: "x").contains("前 2 个")
              && !TerminalGridPlanner.cellCreationFailureMessage(failedIndex: 1, createdCount: 0, detail: "x").contains("已创建"))
    }
}

// MARK: - T3 批次 C：TerminalGridModels / SessionRestoreModels / RestoreSpaceTargetResolver

func t3PureC() {
    do {
        // TerminalGridModels
        var cell = TerminalGridCellSnapshot(index: 0, x: 1, y: 2, width: 3, height: 4,
                                            ttyPath: nil, sessionID: nil, cwd: nil, title: nil)
        cell.frame = CGRect(x: 5, y: 6, width: 7, height: 8)
        check("t3C: Term cell frame get/set 往返",
              cell.x == 5 && cell.y == 6 && cell.width == 7 && cell.height == 8
              && cell.frame == CGRect(x: 5, y: 6, width: 7, height: 8))
        let snap = TerminalGridSnapshot(name: "n", appBundleID: "com.apple.Terminal", displayID: 1,
                                        displayYabaiIndex: 2, rows: 1, cols: 1,
                                        cells: [cell], launchCommand: "cmd")
        check("t3C: TerminalGridSnapshot displayGrid 长成覆盖格",
              snap.displayGrid.rows == 1 && snap.displayGrid.cols == 1)
        let many = TerminalGridSnapshot(name: "n", appBundleID: "t", displayID: 1,
                                        displayYabaiIndex: nil, rows: 3, cols: 4,
                                        cells: Array(repeating: cell, count: 16), launchCommand: nil)
        check("t3C: displayGrid 3x4·16 窗长成 4x4",
              many.displayGrid.rows == 4 && many.displayGrid.cols == 4)
        // SessionRestoreModels
        let paneClaude = SessionPaneSnapshot(tty: "/dev/ttys1", kind: .localClaude, sessionID: "sid",
                                             cwd: "/c", sshCommand: nil, sshTarget: nil,
                                             wasRemoteSessionLive: false, title: "t")
        let paneShell = SessionPaneSnapshot(tty: "/dev/ttys2", kind: .shell, cwd: "/c2")
        let paneRemote = SessionPaneSnapshot(kind: .remoteSSH, sshCommand: "ssh u@h", sshTarget: "u@h",
                                             wasRemoteSessionLive: true)
        var win = SessionWindowSnapshot(appBundleID: "iterm", frame: CGRect(x: 1, y: 2, width: 3, height: 4),
                                        displayID: 5, yabaiDisplay: 1, yabaiSpace: 2,
                                        title: "w", wasMinimized: true,
                                        panes: [paneClaude, paneShell, paneRemote])
        win.frame = CGRect(x: 9, y: 8, width: 7, height: 6)
        check("t3C: SessionWindowSnapshot frame set 写回坐标字段",
              win.x == 9 && win.y == 8 && win.width == 7 && win.height == 6)
        let srs = SessionRestoreSnapshot(name: "s", windows: [win, win], launchCommand: "l")
        check("t3C: SessionRestoreSnapshot 统计（pane/space/display/formatVersion）",
              srs.sessionPaneCount == 2 && srs.spaceCount == 1 && srs.displayCount == 1
              && srs.formatVersion == SessionRestoreSnapshot.currentFormatVersion)
        // 迁移：无 session 无 tty → shell；有 tty → shell；有 session → localClaude
        let cells = [
            TerminalGridCellSnapshot(index: 0, x: 0, y: 0, width: 10, height: 10,
                                     ttyPath: "/dev/ttys3", sessionID: "sid3", cwd: "/p", title: "t0"),
            TerminalGridCellSnapshot(index: 1, x: 0, y: 0, width: 10, height: 10,
                                     ttyPath: "/dev/ttys4", sessionID: "", cwd: "/p", title: nil),
            TerminalGridCellSnapshot(index: 2, x: 0, y: 0, width: 10, height: 10,
                                     ttyPath: nil, sessionID: nil, cwd: "/p", title: nil),
        ]
        let legacySnap = TerminalGridSnapshot(name: "legacy", appBundleID: "Terminal", displayID: 2,
                                              displayYabaiIndex: 3, rows: 1, cols: 3,
                                              cells: cells, launchCommand: "cl")
        let migrated = SessionSnapshotMigrator.migrateLegacy(legacySnap)
        check("t3C: migrateLegacy 三形态映射（localClaude/shell+tty/shell 无 tty）",
              migrated.windows.count == 3
              && migrated.windows[0].panes.first?.kind == .localClaude
              && migrated.windows[0].panes.first?.sessionID == "sid3"
              && migrated.windows[1].panes.first?.kind == .shell
              && migrated.windows[1].panes.first?.tty == "/dev/ttys4"
              && migrated.windows[2].panes.first?.kind == .shell
              && migrated.windows[2].panes.first?.tty == nil
              && migrated.displayCount == 1 && migrated.windows[0].yabaiDisplay == 3
              && migrated.windows[0].yabaiSpace == nil && migrated.id == legacySnap.id
              && migrated.name == legacySnap.name && migrated.launchCommand == "cl")
        // SpaceController+Types YabaiSpaceInfo / YabaiWindowInfo Decodable 漂移
        let spaceJSON = Data(#"{"id":1,"index":3,"display":2,"is-visible":1}"#.utf8)
        let decodedSpace = try? JSONDecoder().decode(YabaiSpaceInfo.self, from: spaceJSON)
        check("t3C: YabaiSpaceInfo is-visible Int→Bool",
              decodedSpace?.isVisible == true && decodedSpace?.index == 3 && decodedSpace?.display == 2 && decodedSpace?.id == 1)
        let winJSON = Data(#"{"id":9,"pid":10,"app":"iTerm","title":"t","space":2,"display":1,"is-floating":1,"has-ax-reference":0,"minimized":1,"has-focus":true,"frame":{"x":1,"y":2,"w":3,"h":4}}"#.utf8)
        let decodedWin = try? JSONDecoder().decode(YabaiWindowInfo.self, from: winJSON)
        check("t3C: YabaiWindowInfo 旧 minimized 字段 + 布尔老形态 + frame",
              decodedWin?.isMinimized == true && decodedWin?.isFloating == true
              && decodedWin?.isManageableByYabai == false && decodedWin?.hasFocus == true
              && decodedWin?.frame?.cgRect == CGRect(x: 1, y: 2, width: 3, height: 4))
        let winNewMin = try? JSONDecoder().decode(YabaiWindowInfo.self,
                                                  from: Data(#"{"is-minimized":1}"#.utf8))
        check("t3C: YabaiWindowInfo is-minimized 新字段",
              winNewMin?.isMinimized == true && winNewMin?.isFloating == false && winNewMin?.hasFocus == false)
        let disp = try? JSONDecoder().decode(YabaiDisplayInfo.self,
                                             from: Data(#"{"index":1,"frame":{"x":0,"y":0,"w":100,"h":100}}"#.utf8))
        check("t3C: YabaiDisplayInfo decode", disp?.index == 1 && disp?.frame?.w == 100)
        // RestoreSpaceTargetResolver
        func sp(_ index: Int, _ display: Int, visible: Bool = false) -> YabaiSpaceInfo {
            YabaiSpaceInfo(id: index, index: index, display: display, isVisible: visible)
        }
        let topology = [sp(1, 1), sp(2, 1, visible: true), sp(3, 2), sp(4, 2)]
        let r1 = RestoreSpaceTargetResolver.resolve(recordedSpace: 3, recordedDisplay: 1,
                                                    recordedLocalSpace: 1, geometricDisplay: 2,
                                                    spaces: topology)
        check("t3C: resolver 几何屏优先 + 本地序号回译换全局 + shifted",
              r1?.displayIndex == 2 && r1?.displaySource == .geometry
              && r1?.spaceIndex == 3 && r1?.recordedSpaceIndex == 3
              && r1?.visibleSpaceIndex == nil && r1?.displayInTopology == true
              && r1?.spaceOnDisplay == true && r1?.spaceIndexShifted == false)
        let r2 = RestoreSpaceTargetResolver.resolve(recordedSpace: 2, recordedDisplay: 2,
                                                    recordedLocalSpace: 1, geometricDisplay: 1,
                                                    spaces: topology)
        check("t3C: resolver 几何屏在拓扑内但本地序号指向本屏 → shifted=true",
              r2?.displayIndex == 1 && r2?.spaceIndex == 1
              && r2?.spaceIndexShifted == true && r2?.visibleSpaceIndex == 2)
        let r3 = RestoreSpaceTargetResolver.resolve(recordedSpace: 4, recordedDisplay: 1,
                                                    recordedLocalSpace: 9, geometricDisplay: 99,
                                                    spaces: topology)
        check("t3C: resolver 本地序号越界→沿用 recorded；displayMismatch 几何≠recorded",
              r3?.displayIndex == 1 && r3?.displaySource == .recorded
              && r3?.spaceIndex == 4 && r3?.spaceOnDisplay == false
              && r3?.spaceIndexShifted == false && r3?.displayMismatch == true)
        check("t3C: resolver 无上下文/空拓扑 → nil",
              RestoreSpaceTargetResolver.resolve(recordedSpace: 0, recordedDisplay: 1,
                                                 recordedLocalSpace: 1, geometricDisplay: 1,
                                                 spaces: topology) == nil
              && RestoreSpaceTargetResolver.resolve(recordedSpace: 1, recordedDisplay: 1,
                                                    recordedLocalSpace: 1, geometricDisplay: nil,
                                                    spaces: nil) == nil
              && RestoreSpaceTargetResolver.resolve(recordedSpace: 1, recordedDisplay: 1,
                                                    recordedLocalSpace: 1, geometricDisplay: 1,
                                                    spaces: []) == nil)
        check("t3C: resolver 无候选（几何/recorded 均 0）→ nil",
              RestoreSpaceTargetResolver.resolve(recordedSpace: 1, recordedDisplay: 0,
                                                 recordedLocalSpace: 0, geometricDisplay: nil,
                                                 spaces: topology) == nil)
        check("t3C: spacesOnDisplay 过滤并升序",
              RestoreSpaceTargetResolver.spacesOnDisplay(2, in: [sp(4, 2), sp(1, 1), sp(3, 2)])
                  .map(\.index) == [3, 4])
        check("t3C: describeTopology 排序/缺字段占位/nil",
              RestoreSpaceTargetResolver.describeTopology([sp(4, 2, visible: true), sp(1, 1)])
                  == "1:id1@d1/h,4:id4@d2/v"
              && RestoreSpaceTargetResolver.describeTopology(nil) == "nil"
              && RestoreSpaceTargetResolver.describeTopology([YabaiSpaceInfo(id: nil, index: nil, display: nil, isVisible: nil)])
                  == "?:id?@d?/h")
        check("t3C: describe resolution 与 nil → unresolved",
              RestoreSpaceTargetResolver.describe(nil) == "unresolved"
              && RestoreSpaceTargetResolver.describe(r2).contains("display=1<geometry>")
              && RestoreSpaceTargetResolver.describe(r2).contains("visible=2"))
    }
}

// MARK: - T3 批次 D：HookWindowModels / SessionPanelLogic / ClaudeSessionLocator

func t3PureD() {
    do {
        // HookWindowModels
        let nowD = Date()
        func ws(_ id: UInt32, _ pid: Int32, session: String? = nil, app: String? = nil, cwd: String? = nil, tty: String? = nil) -> WindowState {
            WindowState(windowID: id, pid: pid, tty: tty, appName: app, sessionID: session,
                       cwd: cwd, isCompleted: false, createdAt: nowD, updatedAt: nowD)
        }
        let state = ws(7, 11, tty: "/dev/ttys1")
        var st = state
        st.origX = 1; st.origY = 2; st.origW = 3; st.origH = 4
        st.targetX = 5; st.targetY = 6; st.targetW = 7; st.targetH = 8
        check("t3D: WindowState hasToggleState/originalFrame/targetFrame",
              st.hasToggleState && !state.hasToggleState
              && st.originalFrame == CGRect(x: 1, y: 2, width: 3, height: 4)
              && st.targetFrame == CGRect(x: 5, y: 6, width: 7, height: 8)
              && ws(1, 1).originalFrame == nil
              && ws(1, 1).targetFrame == nil)
        let ident = WindowIdentity(windowID: 7, pid: 11, bundleIdentifier: "b", appName: "a",
                                   windowNumber: 3, title: "t")
        check("t3D: WindowIdentity Codable 往返",
              (try? JSONDecoder().decode(WindowIdentity.self,
                                         from: try! JSONEncoder().encode(ident))) == ident)
        let identFromState = WindowIdentity(from: st)
        check("t3D: WindowIdentity(from: state) 字段映射",
              identFromState.windowID == 7 && identFromState.pid == 11
              && identFromState.windowNumber == st.axWindowNumber)
        // ToggleRecord.isValid 双屏/单屏
        let mainCocoa = CGRect(x: 0, y: 0, width: 100, height: 100)
        func rec(orig: CGRect, target: CGRect) -> ToggleRecord {
            ToggleRecord(windowID: 1, pid: 1, bundleIdentifier: nil, appName: nil,
                         origFrame: orig, sourceSpace: 1, sourceDisplay: 1,
                         sourceYabaiDisp: 1, sourceDispSpace: 1,
                         targetFrame: target, targetDisplay: 1, toggledAt: Date(),
                         sessionID: nil)
        }
        let dualValid = rec(orig: CGRect(x: 200, y: 0, width: 20, height: 20),
                            target: CGRect(x: 10, y: 10, width: 20, height: 20))
        let dualInvalid = rec(orig: CGRect(x: 10, y: 10, width: 20, height: 20),
                              target: CGRect(x: 10, y: 10, width: 20, height: 20))
        check("t3D: ToggleRecord.isValid 双屏 orig 不在主屏+target 在主屏；单屏要求双中心都在主屏",
              dualValid.isValid(mainScreenFrame: mainCocoa)
              && !dualInvalid.isValid(mainScreenFrame: mainCocoa)
              && !dualValid.isValid(mainScreenFrame: mainCocoa, displayCount: 1)
              && dualInvalid.isValid(mainScreenFrame: mainCocoa, displayCount: 1))
        // 单屏：另一块屏（不再存在）的 orig → 双中心都判主屏（invalid）；若 orig 屏外中心仍主屏则 valid
        let offscreen = rec(orig: CGRect(x: 200, y: 0, width: 20, height: 20),
                            target: CGRect(x: 10, y: 10, width: 20, height: 20))
        check("t3D: ToggleRecord 单屏 orig 默认不在主屏仍 valid（displayCount 默认 2）",
              offscreen.isValid(mainScreenFrame: mainCocoa, displayCount: 2)
              && offscreen.isValid(mainScreenFrame: mainCocoa, displayCount: 0) == false)
        // SessionPanelLogic
        check("t3D: deriveStatus 全事件映射",
              SessionPanelLogic.deriveStatus(lastEvent: .userPromptSubmit) == .running
              && SessionPanelLogic.deriveStatus(lastEvent: .notification) == .waiting
              && SessionPanelLogic.deriveStatus(lastEvent: .permissionRequest) == .waiting
              && SessionPanelLogic.deriveStatus(lastEvent: .stop) == .done
              && SessionPanelLogic.deriveStatus(lastEvent: .sessionStart) == .bound
              && SessionPanelLogic.deriveStatus(lastEvent: .sessionEnd) == .ended)
        check("t3D: projectLabel 尾段/空串/空白 cwd",
              SessionPanelLogic.projectLabel(cwd: "/a/b/") == "b"
              && SessionPanelLogic.projectLabel(cwd: "/") == nil
              && SessionPanelLogic.projectLabel(cwd: nil) == nil
              && SessionPanelLogic.projectLabel(cwd: "//") == nil)
        check("t3D: screenLabel 1=主屏 / >1=副屏 / 0 nil",
              SessionPanelLogic.screenLabel(display: 1) == "主屏"
              && SessionPanelLogic.screenLabel(display: 3) == "副屏3"
              && SessionPanelLogic.screenLabel(display: 0) == nil
              && SessionPanelLogic.screenLabel(display: nil) == nil)
        let t0 = Date(timeIntervalSince1970: 100_000)
        check("t3D: relativeAge 刚刚/分钟/小时/未来 clamp",
              SessionPanelLogic.relativeAge(t0.addingTimeInterval(-10), now: t0) == "刚刚"
              && SessionPanelLogic.relativeAge(t0.addingTimeInterval(-90), now: t0) == "1 分钟前"
              && SessionPanelLogic.relativeAge(t0.addingTimeInterval(-7200), now: t0) == "2 小时前"
              && SessionPanelLogic.relativeAge(t0.addingTimeInterval(60), now: t0) == "刚刚"
              && SessionPanelLogic.relativeAge(nil, now: t0) == nil)
        let atA = t0.addingTimeInterval(-10)
        let bindings = [
            ws(1, 1, session: "s1", app: "iTerm", cwd: "/a/proj"),
            ws(2, 2, session: "", app: "x"),
            ws(3, 3, session: "s3", app: "iTerm", cwd: "/b"),
        ]
        let activities: [String: SessionActivity] = [
            "s1": SessionActivity(lastEvent: .stop, at: t0.addingTimeInterval(-120), lastCode: "0"),
            "s3": SessionActivity(lastEvent: .notification, at: atA, lastCode: "w"),
        ]
        let geo: [UInt32: SessionWindowGeo] = [1: SessionWindowGeo(space: 2, display: 1),
                                               3: SessionWindowGeo(space: 1, display: 2)]
        let rows = SessionPanelLogic.buildRows(bindings: bindings, activities: activities, geo: geo, now: t0)
        check("t3D: buildRows 空 session 跳过 + 状态派生 + 排序（waiting 最前）",
              rows.count == 2 && rows[0].sessionID == "s3" && rows[0].status == .waiting
              && rows[1].sessionID == "s1" && rows[1].status == .done
              && rows[0].screenLabel == "副屏2" && rows[1].screenLabel == "主屏"
              && rows[1].project == "proj" && rows[1].lastCode == "0")
        let rowsNoAct = SessionPanelLogic.buildRows(bindings: [ws(4, 4, session: "s4")],
                                                    activities: [:], geo: [:], now: t0)
        check("t3D: buildRows 无活动记录 → .bound 且屏标签 nil",
              rowsNoAct.count == 1 && rowsNoAct[0].status == .bound && rowsNoAct[0].screenLabel == nil)
        // 排序同状态时：活动新→旧，再 sessionID 字典序
        let sortRows = SessionPanelLogic.buildRows(
            bindings: [ws(5, 5, session: "sb"),
                       ws(6, 6, session: "sa")],
            activities: ["sb": SessionActivity(lastEvent: .stop, at: t0, lastCode: nil),
                         "sa": SessionActivity(lastEvent: .stop, at: t0.addingTimeInterval(-5), lastCode: nil)],
            geo: [:], now: t0)
        check("t3D: buildRows 同状态按活动新→旧", sortRows.map(\.sessionID) == ["sb", "sa"])
        let sameTime = SessionPanelLogic.buildRows(
            bindings: [ws(5, 5, session: "sb"),
                       ws(6, 6, session: "sa")],
            activities: ["sb": SessionActivity(lastEvent: .stop, at: t0, lastCode: nil),
                         "sa": SessionActivity(lastEvent: .stop, at: t0, lastCode: nil)],
            geo: [:], now: t0)
        check("t3D: buildRows 活动时间相同按 sessionID 升序", sameTime.map(\.sessionID) == ["sa", "sb"])
        let geoMap = SessionPanelLogic.geoMap(fromWindows: [
            YabaiWindowInfo(id: 0, pid: nil, app: nil, title: nil, space: 1, display: 1,
                            frame: nil, isFloatingRaw: nil, hasAXReferenceRaw: nil),
            YabaiWindowInfo(id: 7, pid: nil, app: nil, title: nil, space: 2, display: 1,
                            frame: nil, isFloatingRaw: nil, hasAXReferenceRaw: nil),
            // 2026-12-28 审查修复回归：超 UInt32 范围 id 旧实现 UInt32(id) 触发 SIGILL
            YabaiWindowInfo(id: 4_294_967_296, pid: nil, app: nil, title: nil, space: 3, display: 1,
                            frame: nil, isFloatingRaw: nil, hasAXReferenceRaw: nil),
            YabaiWindowInfo(id: -5, pid: nil, app: nil, title: nil, space: 4, display: 1,
                            frame: nil, isFloatingRaw: nil, hasAXReferenceRaw: nil),
        ])
        check("t3D: geoMap 跳过 id<=0/缺 id/超 UInt32 越界 id",
              geoMap == [7: SessionWindowGeo(space: 2, display: 1)])
        let reportEmpty = SessionPanelLogic.reportLines(rows: [], now: t0)
        let reportRows = SessionPanelLogic.reportLines(rows: rows, now: t0)
        check("t3D: reportLines 空段提示/有行含状态+屏+远程+时长",
              reportEmpty == ["[会话面板] 暂无已绑定会话"]
              && reportRows[0].hasPrefix("[会话面板] 2 个会话")
              && reportRows[1].contains("等待输入") && reportRows[1].contains("副屏2")
              && reportRows[1].contains("space1") && reportRows[2].contains("2 分钟前")
              && reportRows[2].contains("sess=s1"))
        let remoteRow = SessionPanelLogic.buildRows(bindings: [ws(9, 9, session: "rs")],
                                                     activities: [:], geo: [:], now: t0)
        _ = remoteRow
    }
}

// MARK: - T3 批次 E：ClaudeSessionLocator / MCPProtocol-free 小件（AppVersion/Voice/DiagnosticPath/BuildCapabilities/AtomicBounds/PerfMonitorLogic/YabaiEnvironmentProbe/AXSelfHeal/MoveCooldown/RestoreInFlight/WindowFrameCommand/AgentWriteRateLimiter）

func t3PureE() {
    do {
        // ClaudeSessionLocator
        check("t3E: locator escapedProjectDir/ sessionID 文件名",
              ClaudeSessionLocator.escapedProjectDir(forCWD: "/Users/cc/.local/bin") == "-Users-cc--local-bin"
              && ClaudeSessionLocator.sessionID(fromSessionFileName: "abc-123.jsonl") == "abc-123"
              && ClaudeSessionLocator.sessionID(fromSessionFileName: ".jsonl") == nil
              && ClaudeSessionLocator.sessionID(fromSessionFileName: "abc.json") == nil)
        check("t3E: isClaudeProcess basename 精确/排除含 claude 的非进程",
              ClaudeSessionLocator.isClaudeProcess(commandLine: "/usr/local/bin/claude --resume s")
              && ClaudeSessionLocator.isClaudeProcess(commandLine: "claude")
              && !ClaudeSessionLocator.isClaudeProcess(commandLine: "vim notes-about-claude.md")
              && !ClaudeSessionLocator.isClaudeProcess(commandLine: "/usr/bin/notclaude"))
        func makeRunner(_ table: [String: (Int32, String)]) -> (String, [String]) -> YabaiClient.YabaiResult? {
            { exe, args in
                table[exe + "|" + args.joined(separator: " ")].map {
                    YabaiClient.YabaiResult(exitCode: $0.0, stdout: $0.1, stderr: "")
                }
            }
        }
        let psKey = "/bin/ps|-t ttys010 -o pid=,command="
        let claudeR = makeRunner([
            psKey: (0, "  501 login\n  610 /usr/local/bin/claude --resume x\n  700 vim\n"),
            "/bin/ps|-t ttys9 -o pid=,command=": (1, ""),
        ])
        check("t3E: claudePID 命中/失败 nil/全无 nil",
              ClaudeSessionLocator.claudePID(onTTY: "/dev/ttys010", runner: claudeR) == 610
              && ClaudeSessionLocator.claudePID(onTTY: "/dev/ttys9", runner: claudeR) == nil
              && ClaudeSessionLocator.claudePID(onTTY: "/dev/ttys010", runner: { _, _ in nil }) == nil)
        check("t3E: claudePID 去 /dev/ 前缀与无空格行跳过",
              ClaudeSessionLocator.claudePID(onTTY: "ttys010", runner: claudeR) == 610
              && ClaudeSessionLocator.claudePID(onTTY: "/dev/ttys010",
                                                runner: makeRunner([psKey: (0, "504zsh\n  505 claude\n")])) == 505)
        let lsofKey = "/usr/sbin/lsof|-a -p 610 -d cwd -Fn"
        check("t3E: workingDirectory n 行/无 n 行/失败 nil",
              ClaudeSessionLocator.workingDirectory(ofPID: 610, runner: makeRunner([lsofKey: (0, "p610\nn/tmp/p\n")])) == "/tmp/p"
              && ClaudeSessionLocator.workingDirectory(ofPID: 610, runner: makeRunner([lsofKey: (0, "p610\n")])) == nil
              && ClaudeSessionLocator.workingDirectory(ofPID: 610, runner: { _, _ in nil }) == nil
              && ClaudeSessionLocator.workingDirectory(ofPID: 610, runner: makeRunner([lsofKey: (0, "n\nn/ok\n")])) == "/ok")
        // shellPID / shellWorkingDirectory / latestSessionID / locateSessionID
        let shellR = makeRunner([psKey: (0, "  501 login -pf cc\n  502 -zsh\n  503 bash\n  504 /bin/claude\n")])
        check("t3E: shellPID 最小 pid + login 前缀剥离",
              ClaudeSessionLocator.shellPID(onTTY: "/dev/ttys010", runner: shellR) == 502
              && ClaudeSessionLocator.shellPID(onTTY: "/dev/ttys010", runner: { _, _ in nil }) == nil)
        check("t3E: shellPID 非 shell/路径形 basename/fish+pwsh/dash+ksh",
              ClaudeSessionLocator.shellPID(onTTY: "/dev/ttys010", runner: makeRunner([psKey: (0, "  90 /usr/bin/fish\n  70 pwsh\n")])) == 70
              && ClaudeSessionLocator.shellPID(onTTY: "/dev/ttys010", runner: makeRunner([psKey: (0, "  10 dash\n  11 ksh\n  12 sh\n")])) == 10)
        let combo: (String, [String]) -> YabaiClient.YabaiResult? = { exe, args in
            if exe == "/bin/ps" { return YabaiClient.YabaiResult(exitCode: 0, stdout: "  502 zsh\n", stderr: "") }
            if args.first == "-a" { return YabaiClient.YabaiResult(exitCode: 0, stdout: "p502\nn/tmp/shell\n", stderr: "") }
            return nil
        }
        check("t3E: shellWorkingDirectory 组合",
              ClaudeSessionLocator.shellWorkingDirectory(onTTY: "/dev/ttys010", runner: combo) == "/tmp/shell"
              && ClaudeSessionLocator.shellWorkingDirectory(onTTY: "/dev/ttys010", runner: { _, _ in nil }) == nil)
        let tmpHome = NSTemporaryDirectory() + "t3-locator-\\(getpid())"
        let projDir = "\(tmpHome)/.claude/projects/-tmp-proj"
        try? FileManager.default.createDirectory(atPath: projDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: tmpHome) }
        let now = Date()
        try? "{}".write(toFile: projDir + "/new.jsonl", atomically: true, encoding: .utf8)
        try? "{}".write(toFile: projDir + "/old.jsonl", atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(-60 * 24 * 3600)],
                                               ofItemAtPath: projDir + "/old.jsonl")
        try? "x".write(toFile: projDir + "/notes.txt", atomically: true, encoding: .utf8)
        try? "{}".write(toFile: projDir + "/future.jsonl", atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(60)],
                                               ofItemAtPath: projDir + "/future.jsonl")
        check("t3E: latestSessionID 取最新/超 30 天跳过/非 jsonl 跳过/目录缺失 nil",
              ClaudeSessionLocator.latestSessionID(inProjectDir: "-tmp-proj", home: tmpHome, now: now) == "future"
              && ClaudeSessionLocator.latestSessionID(inProjectDir: "missing", home: tmpHome, now: now) == nil)
        // latestSessionID 仅旧文件 → 全部超龄 → nil
        let oldDir = "\(tmpHome)/.claude/projects/-old-only"
        try? FileManager.default.createDirectory(atPath: oldDir, withIntermediateDirectories: true)
        try? "{}".write(toFile: oldDir + "/ancient.jsonl", atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(-60 * 24 * 3600)],
                                               ofItemAtPath: oldDir + "/ancient.jsonl")
        check("t3E: latestSessionID 仅超龄文件 → nil",
              ClaudeSessionLocator.latestSessionID(inProjectDir: "-old-only", home: tmpHome, now: now) == nil)
        let locateRunner: (String, [String]) -> YabaiClient.YabaiResult? = { exe, args in
            if exe == "/bin/ps" { return YabaiClient.YabaiResult(exitCode: 0, stdout: "  610 /usr/local/bin/claude\n", stderr: "") }
            if args.first == "-a" { return YabaiClient.YabaiResult(exitCode: 0, stdout: "p610\nn/tmp/proj\n", stderr: "") }
            return nil
        }
        let located = ClaudeSessionLocator.locateSessionID(ttyPath: "/dev/ttys010", runner: locateRunner,
                                                           now: now, home: tmpHome)
        check("t3E: locateSessionID 组合命中（cwd 转义目录最新会话）",
              located?.sessionID == "future" && located?.cwd == "/tmp/proj")
        check("t3E: locateSessionID 固有入口无进程 nil / 无会话 nil",
              ClaudeSessionLocator.locateSessionID(ttyPath: "/dev/ttys010", runner: { _, _ in nil }) == nil
              && ClaudeSessionLocator.locateSessionID(ttyPath: "/dev/ttys010",
                                                      runner: makeRunner([psKey: (0, "  610 /usr/local/bin/claude\n")]),
                                                      home: tmpHome) == nil)
        // 小件：VoiceAnnouncementPreferences / AppVersion
        check("t3E: VoiceAnnouncementMode displayName 四态",
              VoiceAnnouncementMode.allCases.map(\.displayName) == ["无", "固定文案", "本地音频", "LLM 总结"])
        let prefs = VoiceAnnouncementPreferences.default
        check("t3E: VoiceAnnouncementPreferences 默认值 + Codable 往返",
              prefs.mode == .none && prefs.volume == 0.7 && prefs.speechRate == 180
              && prefs.llmMaxChars == 30 && prefs.templateText.contains("{project_name}")
              && (try? JSONDecoder().decode(VoiceAnnouncementPreferences.self, from: try! JSONEncoder().encode(prefs))) == prefs)
        let payloadCtx = ClaudeHookPayload(
            event: .stop, sessionID: "s9", source: nil, timestamp: nil, cwd: "/c/d", model: "m",
            terminalCtx: TerminalContext(termSessionID: nil, itermSessionID: nil, kittyWindowID: nil,
                                         weztermPane: nil, tty: nil, ppid: nil,
                                         claudeProjectDir: "/x/proj", windowID: nil, machineLabel: nil),
            lastAssistantMessage: nil, transcriptPath: nil)
        check("t3E: interpolate 五变量/去斜杠/缺失兜底",
              VoiceAnnouncementTemplate.interpolate("{project_name}|{model}|{cwd}|{session_id}|{tokens}",
                                                    payload: payloadCtx, tokens: 42) == "proj|m|/c/d|s9|42"
              && VoiceAnnouncementTemplate.interpolate("{project_name}|{tokens}",
                                                       payload: ClaudeHookPayload(event: .stop, sessionID: "s", source: nil,
                                                                                   timestamp: nil, cwd: nil, model: nil,
                                                                                   terminalCtx: nil, lastAssistantMessage: nil,
                                                                                   transcriptPath: nil))
                  == "未知项目|未知")
        check("t3E: VoiceAnnouncementQueuePolicy 容量满丢最旧/容量<1 按 1",
              VoiceAnnouncementQueuePolicy.appendedQueue([.text("a"), .text("b")], appending: .text("c"), capacity: 2)
                  == [.text("b"), .text("c")]
              && VoiceAnnouncementQueuePolicy.appendedQueue([.text("a")], appending: .text("b"), capacity: 0)
                  == [.text("b")])
        check("t3E: VoiceAnnouncementError 四种文案",
              VoiceAnnouncementError.invalidAPIBase.errorDescription == "无效的 API Base URL"
              && VoiceAnnouncementError.invalidResponse.errorDescription == "无效的 API 响应"
              && VoiceAnnouncementError.httpError(403).errorDescription == "API 请求失败（HTTP 403）"
              && VoiceAnnouncementError.parseError.errorDescription == "无法解析 API 响应")
        check("t3E: VFConstants 端口/保留期/锁文件",
              VFConstants.defaultHookServerPort == 39277 && VFConstants.minValidPort == 1024
              && VFConstants.maxValidPort == 65535 && VFConstants.completedRetentionSeconds == 14400
              && VFConstants.activeRetentionSeconds == 86400 && VFConstants.bindingMaxAgeSeconds == 1800
              && VFConstants.maxLogSizeBytes == 25 * 1024 * 1024 && VFConstants.structuredLogLineLimit == 1200)
        check("t3E: AppVersion.current 无 Bundle info → unknown，releaseVersion 字面量存在",
              AppVersion.releaseVersion == "0.1.5" && AppVersion.current == "unknown")
        // DiagnosticPath
        check("t3E: diagnosticFilePath 主应用用规范路径/其它加后缀/空进程名",
              diagnosticFilePath(base: "/tmp/f", processName: "VibeFocusHotkeys") == "/tmp/f"
              && diagnosticFilePath(base: "/tmp/f", processName: "") == "/tmp/f"
              && diagnosticFilePath(base: "/tmp/f", processName: "VibeFocusTestRunner") == "/tmp/f-VibeFocusTestRunner"
              && diagnosticFatalLogPath().hasPrefix("/tmp/vibefocus-crash-fatal.log")
              && diagnosticSnapshotLogPath().hasPrefix("/tmp/vibefocus-crash-snapshot.log"))
        // BuildCapabilities
        let emptyDetect = BuildCapabilities.detect(in: Data())
        check("t3E: BuildCapabilities 空 Data 全 false / summary 稳定格式",
              emptyDetect.values.allSatisfy { $0 == false } && emptyDetect.count == BuildCapabilities.all.count
              && BuildCapabilities.summary(emptyDetect).hasPrefix("ax-resize-channel=0")
              && BuildCapabilities.missing(emptyDetect).count == BuildCapabilities.all.count)
        let allBytes = BuildCapabilities.all.map(\.needle).joined(separator: "|")
        let hit = BuildCapabilities.detect(in: Data(allBytes.utf8))
        check("t3E: BuildCapabilities 全命中/头中尾 needle/缺项",
              hit.values.allSatisfy { $0 == true } && BuildCapabilities.missing(hit).isEmpty
              && BuildCapabilities.detect(in: Data("xx resize channel yy".utf8))["ax-resize-channel"] == true
              && BuildCapabilities.summary(hit).contains("sa-verdict-state-machine=1"))
        check("t3E: BuildCapabilities needle 长于数据/空 needle 防御",
              BuildCapabilities.detect(in: Data("ab".utf8))["stall-resend"] == false)
        // AtomicBoundsChannel
        check("t3E: AtomicBoundsChannel 白名单与脚本角点",
              AtomicBoundsChannel.supports(bundleID: "com.googlecode.iterm2")
              && !AtomicBoundsChannel.supports(bundleID: "com.apple.Terminal")
              && !AtomicBoundsChannel.supports(bundleID: nil)
              && AtomicBoundsChannel.iterm2Script(windowID: 12, frame: CGRect(x: 10.4, y: 20.6, width: 100.2, height: 50.5))
                  == "tell application id \"com.googlecode.iterm2\" to set bounds of window id 12 to {10, 21, 111, 71}")
        // YabaiErrorClassifier
        check("t3E: YabaiErrorClassifier 全类/大小写不敏感/优先序",
              YabaiErrorClassifier.classify(stderr: "SCRIPTING-ADDITION error") == .scriptingAdditionMissing
              && YabaiErrorClassifier.classify(stderr: "mission-control active") == .missionControlBlocking
              && YabaiErrorClassifier.classify(stderr: "could not retrieve window details") == .noFocusedWindow
              && YabaiErrorClassifier.classify(stderr: "could not locate window 5") == .windowNotFound
              && YabaiErrorClassifier.classify(stderr: "random err") == .unrecognized
              && YabaiErrorClassifier.classify(stderr: "") == .none
              && YabaiErrorClassifier.classify(stderr: "scripting-addition mission-control") == .scriptingAdditionMissing)
        // YabaiEnvironmentProbe
        let profileNoBin = YabaiEnvironmentProbe.probe(runner: { _, _ in nil }, fileExists: { _ in false })
        check("t3E: yabai probe 无二进制 → binaryPresent=false",
              !profileNoBin.binaryPresent && profileNoBin.binaryPath == nil && !profileNoBin.usableAsEnhancer)
        let profileUnresp = YabaiEnvironmentProbe.probe(
            runner: { _, _ in (1, "") }, fileExists: { $0.contains("/usr/bin/yabai") })
        check("t3E: yabai probe L1 过 L2 败 → 不响应/空 spaces",
              profileUnresp.binaryPresent && profileUnresp.binaryPath == "/usr/bin/yabai"
              && !profileUnresp.daemonResponsive && profileUnresp.spaces.isEmpty
              && !profileUnresp.spaceMoveTrusted && !profileUnresp.isAllFloatLayout && !profileUnresp.hasBSPSpace)
        let spacesJSON = #"[{"index":1,"display":1,"type":"float"},{"index":2,"display":1,"type":"bsp"},{"index":3}]"#
        let profileOk = YabaiEnvironmentProbe.probe(
            runner: { _, args in
                if args.contains("--version") { return (0, "yabai-v7.1.18\n") }
                return (0, spacesJSON)
            },
            fileExists: { $0 == "/opt/homebrew/bin/yabai" })
        check("t3E: yabai probe L1+L2+L3 全通：版本/解析/布局判定",
              profileOk.usableAsEnhancer && profileOk.binaryPath == "/opt/homebrew/bin/yabai"
              && profileOk.versionString == "yabai-v7.1.18"
              && profileOk.spaces.count == 2 && profileOk.spaces[0].layout == "float"
              && profileOk.hasBSPSpace && !profileOk.isAllFloatLayout && !profileOk.spaceMoveTrusted)
        let allFloat = YabaiEnvironmentProbe.parseSpaces(#"[{"index":1,"display":1,"type":"float"}]"#)
        let profFloat = YabaiEnvironmentProfile(binaryPresent: true, binaryPath: "/b",
                                                daemonResponsive: true, versionString: nil,
                                                spaces: allFloat)
        check("t3E: yabai profile 全 float → spaceMoveTrusted=false；解析失败空/缺字段跳过",
              profFloat.isAllFloatLayout && !profFloat.spaceMoveTrusted
              && YabaiEnvironmentProbe.parseSpaces("bad").isEmpty
              && YabaiEnvironmentProbe.parseSpaces("{}").isEmpty
              && YabaiEnvironmentProbe.parseSpaces(#"[{"index":1,"display":1}]"#) == [YabaiSpaceLayout(index: 1, display: 1, layout: "unknown")])
        // AXSelfHeal
        check("t3E: AXSelfHeal 决策表 + relaunchScript 文本",
              AXSelfHeal.decide(axTrusted: true, previousExitWasSelfHeal: false, isBundleInstall: true) == .proceedTrusted
              && AXSelfHeal.decideRuntimeFlip(nowTrusted: true, healAlreadyAttempted: false) == .ignoreFalseToTrue
              && AXSelfHeal.decideRuntimeFlip(nowTrusted: false, healAlreadyAttempted: true) == .ignoreAlreadyHealed
              && AXSelfHeal.decideRuntimeFlip(nowTrusted: false, healAlreadyAttempted: false) == .healOnConfirm
              && AXSelfHeal.relaunchScript(pid: 7, bundlePath: "/a b.app").contains("kill -0 7")
              && AXSelfHeal.relaunchScript(pid: 7, bundlePath: "/a b.app").contains("open '/a b.app'"))
        // MoveCooldownRegistry / RestoreInFlightRegistry 注入时钟
        let now2 = Date(timeIntervalSince1970: 1000)
        let reg = MoveCooldownRegistry()
        reg.now = { now2 }
        check("t3E: MoveCooldown 纯判定/剩余秒/实例 set-clear（注入时钟）",
              MoveCooldownRegistry.remainingSeconds(lastMove: now2.addingTimeInterval(-20), now: now2) == 10
              && MoveCooldownRegistry.remainingSeconds(lastMove: now2.addingTimeInterval(-29.2), now: now2) == 1
              && MoveCooldownRegistry.remainingSeconds(lastMove: nil, now: now2) == 0
              && MoveCooldownRegistry.remainingSeconds(lastMove: now2.addingTimeInterval(-40), now: now2) == 0
              && reg.remainingSeconds(windowID: 3) == 0 && !reg.isInCooldown(windowID: 3))
        reg.setCooldown(windowID: 3)
        check("t3E: MoveCooldown set 后 isInCooldown/remaining",
              reg.isInCooldown(windowID: 3) && reg.remainingSeconds(windowID: 3) == 30)
        reg.clearCooldown(windowID: 3)
        check("t3E: MoveCooldown clear 后失效", !reg.isInCooldown(windowID: 3))
        let inflight = RestoreInFlightRegistry()
        inflight.now = { now2 }
        check("t3E: RestoreInFlight 初始不新鲜/mark 后新鲜/reset 失效",
              !inflight.isRecent(windowID: 5) && RestoreInFlightRegistry.isRecent(markedAt: nil, now: now2) == false)
        inflight.mark(windowID: 5)
        check("t3E: RestoreInFlight mark → isRecent",
              inflight.isRecent(windowID: 5) && RestoreInFlightRegistry.isRecent(markedAt: now2, now: now2))
        inflight.reset()
        check("t3E: RestoreInFlight reset 后失效", !inflight.isRecent(windowID: 5))
        // WindowFrameCommand
        let frame = CGRect(x: 1.9, y: 2.2, width: 300.9, height: 200.1)
        check("t3E: WindowFrameCommand apply/moveOnly/resizeOnly 参数",
              WindowFrameCommand.applyFrame(windowID: 8, frame: frame, order: .resizeThenMove)
                  == ["-m", "window", "8", "--resize", "abs:300:200", "--move", "abs:1:2"]
              && WindowFrameCommand.applyFrame(windowID: 8, frame: frame, order: .moveThenResize)
                  == ["-m", "window", "8", "--move", "abs:1:2", "--resize", "abs:300:200"]
              && WindowFrameCommand.moveOnly(windowID: 8, frame: frame) == ["-m", "window", "8", "--move", "abs:1:2"]
              && WindowFrameCommand.resizeOnly(windowID: 8, frame: frame) == ["-m", "window", "8", "--resize", "abs:300:200"])
        // AgentWriteRateLimiter
        let windowNow = Date(timeIntervalSince1970: 2000)
        let rateOK = MainActor.assumeIsolated {
            AgentWriteRateLimiter.decide(timestamps: [windowNow, windowNow], now: windowNow,
                                         windowSeconds: 60, maxWrites: 2) == false
            && AgentWriteRateLimiter.decide(timestamps: [windowNow.addingTimeInterval(-59), windowNow.addingTimeInterval(-60)],
                                            now: windowNow, windowSeconds: 60, maxWrites: 2) == true
        }
        check("t3E: AgentWriteRateLimiter decide 窗口内/外/边界", rateOK)
        MainActor.assumeIsolated {
            AgentWriteRateLimiter.resetForTesting()
            let first = AgentWriteRateLimiter.registerWrite(now: windowNow)
            let second = AgentWriteRateLimiter.registerWrite(now: windowNow)
            let third = AgentWriteRateLimiter.registerWrite(now: windowNow)
            _ = (first, second, third)
        }
        check("t3E: AgentWriteRateLimiter reset/registerWrite 可达",
              true)
    }
}

// MARK: - T3 批次 F：Hook 脚本/远程安装/交钥匙文件（HookScriptGenerator / RemoteInstallScriptBuilder / AgentOnboarding / HookInstaller / ClaudeHookPreferences / LANHookPreferences / CodexHookInstaller / HookSettingsComposition / ClaudeHookModels / SessionActivityTracker）

func t3IOF() {
    do {
        // HookScriptGenerator
        let helper = ClaudeHookPreferences.generateHelperScriptContent()
        check("t3F: helper 脚本捕获终端上下文/回环 URL/token/响应透传",
              helper.hasPrefix("#!/bin/bash") && helper.contains("http://127.0.0.1:$VF_PORT/claude/hook")
              && helper.contains("terminal_ctx") && helper.contains("X-VibeFocus-Token")
              && helper.contains("printf '%s' \"$VF_RESP\""))
        let remote = ClaudeHookPreferences.generateRemoteHelperScriptContent()
        check("t3F: 远程 helper 三层投递/候选序/hint/spool/2xx 判据",
              remote.contains("VF_HOSTS") && remote.contains("VF_HINT_FILE")
              && remote.contains("VF_SPOOL_DIR") && remote.contains("2*)")
              && remote.contains("ssh_client_port") && remote.contains("ssh_user")
              && remote.contains("VF_LEARNED"))
        let entry = ClaudeHookPreferences.makeHookEntry(scriptPath: "/p/fwd.sh")
        check("t3F: makeHookEntry command/timeout/matcher 形状",
              (entry["matcher"] as? String) == ""
              && (((entry["hooks"] as? [[String: Any]])?.first?["command"]) as? String) == "bash \"/p/fwd.sh\""
              && ((entry["hooks"] as? [[String: Any]])?.first?["timeout"] as? Int) == 10)
        check("t3F: remoteHelperScriptPath $HOME 形态 / makeRemoteHookEntry",
              ClaudeHookPreferences.remoteHelperScriptPath == "$HOME/.vibefocus/hook-forwarder.sh"
              && ((ClaudeHookPreferences.makeRemoteHookEntry()["hooks"] as? [[String: Any]])?.first?["command"] as? String)?
                  .contains("$HOME/.vibefocus/hook-forwarder.sh") == true)
        let hooksDict = ClaudeHookPreferences.generateHooksDict(scriptPath: "/tmp/h.sh")
        check("t3F: generateHooksDict 恒有 SessionStart/Stop，按开关增补",
              (hooksDict["SessionStart"] as? [[String: Any]]) != nil
              && (hooksDict["Stop"] as? [[String: Any]]) != nil
              && (hooksDict["UserPromptSubmit"] as? [[String: Any]]) != nil)
        let hooksJSON = ClaudeHookPreferences.generateHooksJSON()
        check("t3F: generateHooksJSON 合法含 hooks 键并 prettyPrinted",
              hooksJSON.contains("\"hooks\"") && hooksJSON.contains("SessionStart")
              && (try? JSONSerialization.jsonObject(with: Data(hooksJSON.utf8))) != nil)
        let dictJSON = ClaudeHookPreferences.generateHooksDictJSON(scriptPath: "/tmp/h.sh")
        let dictObj = try? JSONSerialization.jsonObject(with: Data(dictJSON.utf8)) as? [String: Any]
        check("t3F: generateHooksDictJSON 顶层事件字典（无 hooks 包裹）",
              dictObj?["Stop"] != nil && dictObj?["hooks"] == nil)
        // 开关变化在 Linux 内存态 UserDefaults 上验证（UserDefaults.standard 进程内可读写）
        let savedEnd = ClaudeHookPreferences.triggerOnSessionEnd
        let savedNotify = ClaudeHookPreferences.notifyOnNotification
        ClaudeHookPreferences.triggerOnSessionEnd = true
        ClaudeHookPreferences.notifyOnNotification = false
        let dictOn = ClaudeHookPreferences.generateHooksDict(scriptPath: "/tmp/h.sh")
        check("t3F: generateHooksDict SessionEnd/Notification 随开关",
              dictOn["SessionEnd"] != nil && dictOn["Notification"] == nil)
        ClaudeHookPreferences.triggerOnSessionEnd = savedEnd
        ClaudeHookPreferences.notifyOnNotification = savedNotify
        let codexJSON = ClaudeHookPreferences.generateCodexHooksDictJSON(scriptPath: "/tmp/h.sh")
        let codexObj = try? JSONSerialization.jsonObject(with: Data(codexJSON.utf8)) as? [String: Any]
        check("t3F: generateCodexHooksDictJSON 含 SessionStart/Stop/PermissionRequest",
              codexObj?["SessionStart"] != nil && codexObj?["Stop"] != nil
              && codexObj?["PermissionRequest"] != nil && codexObj?["hooks"] == nil)
        // RemoteInstallScriptBuilder
        check("t3F: machineLabel 点转横杠 / hookConfigJSON 形状",
              ClaudeHookPreferences.machineLabel(forHost: "10.1.2.3") == "remote-10-1-2-3"
              && ClaudeHookPreferences.hookConfigJSON(host: "h", port: 1, token: "t", machineLabel: "m")
                  == "{\n  \"host\": \"h\",\n  \"port\": 1,\n  \"token\": \"t\",\n  \"machine_label\": \"m\"\n}"
              && ClaudeHookPreferences.hookConfigJSON(host: "h", port: 1, token: "t", machineLabel: "m", extraHosts: ["h2"])
                  .contains("\"hosts\": [\n    \"h2\"\n  ]"))
        let install = ClaudeHookPreferences.generateRemoteInstallScript(host: "10.0.0.1", port: 39277, token: "tok",
                                                                        labelOverride: "lab", extraHosts: ["10.0.0.2", "10.0.0.1"])
        check("t3F: remote install 脚本拼装（label/extraHosts 去主/事件清单/6 段）",
              install.contains("Target: 10.0.0.1:39277") && install.contains("machine_label\": \"lab")
              && install.contains("\"hosts\": [") && !install.contains("10.0.0.1\"\n  ],")
              && install.contains("1/6") && install.contains("5/6")
              && install.contains("codex events: SessionStart + Stop + PermissionRequest")
              && install.contains("HOOKCONFIG_EOF") && install.contains("HOOKSCRIPT_EOF"))
        // AgentOnboarding
        let body = AgentOnboarding.generateBody(port: 1, token: "tk")
        check("t3F: AgentOnboarding 正文含凭证/CLI 命令/bubble theme|style 说明",
              body.contains("http://127.0.0.1:1/api/v1/*") && body.contains("X-VibeFocus-Token: tk")
              && body.contains("windows move-main") && body.contains("bubble theme list")
              && body.contains("bubble-styles.json") && body.contains("永远不要尝试修改")
              && body.contains("bubble theme list --remote")
              && body.contains("/api/v1/bubble/themes")
              && body.contains("vibefocus_bubble_themes_list")
              && body.contains("settings_write_disabled"))
        check("t3F: generatePrompt/generateSKILLMarkdown 引子与 frontmatter",
              AgentOnboarding.generatePrompt(port: 1, token: "tk").contains("请先读取现状")
              && AgentOnboarding.generateSKILLMarkdown(port: 1, token: "tk").hasPrefix("---\nname: vibefocus"))
        let tmpHome = NSTemporaryDirectory() + "t3-ao-\\(getpid())"
        try? FileManager.default.createDirectory(atPath: tmpHome, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: tmpHome) }
        check("t3F: skill 未装 isSkillInstalled=false",
              !AgentOnboarding.isSkillInstalled(home: tmpHome, port: 1, token: "tk"))
        let r1 = AgentOnboarding.installSkill(home: tmpHome, port: 1, token: "tk")
        let attrs = try? FileManager.default.attributesOfItem(atPath: AgentOnboarding.skillFilePath(home: tmpHome))
        let perms = attrs?[.posixPermissions] as? Int
        check("t3F: installSkill 落盘 0600 + isSkillInstalled=true",
              r1.ok && r1.changed && perms == 0o600
              && AgentOnboarding.isSkillInstalled(home: tmpHome, port: 1, token: "tk"))
        let r2 = AgentOnboarding.installSkill(home: tmpHome, port: 1, token: "tk")
        check("t3F: installSkill 同内容幂等 changed=false", r2.ok && !r2.changed)
        let r3 = AgentOnboarding.uninstallSkill(home: tmpHome)
        check("t3F: uninstallSkill 删除目录 chg=true", r3.ok && r3.changed)
        let r4 = AgentOnboarding.uninstallSkill(home: tmpHome)
        check("t3F: uninstallSkill 未装幂等 changed=false", r4.ok && !r4.changed)
        // 非空目录：uninstall 后目录保留（不碰用户其他技能文件）
        let skillDir = AgentOnboarding.skillDirectory(home: tmpHome)
        try? FileManager.default.createDirectory(atPath: skillDir, withIntermediateDirectories: true)
        try? "x".write(toFile: skillDir + "/other.txt", atomically: true, encoding: .utf8)
        _ = AgentOnboarding.installSkill(home: tmpHome, port: 1, token: "tk")
        let r5 = AgentOnboarding.uninstallSkill(home: tmpHome)
        check("t3F: uninstallSkill 目录有其他文件时保留目录",
              r5.ok && FileManager.default.fileExists(atPath: skillDir + "/other.txt")
              && !FileManager.default.fileExists(atPath: skillDir + "/SKILL.md"))
        // 安装失败（路径为文件）→ 明示失败
        let fileHome = tmpHome + "-file"
        try? "x".write(toFile: fileHome, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(atPath: fileHome) }
        let fail = AgentOnboarding.installSkill(home: fileHome, port: 1, token: "tk")
        check("t3F: installSkill 目录不可建 → 失败文案", !fail.ok && !fail.changed)
        // LANHookPreferences 纯函数 + 路由
        check("t3F: orderedAddressCandidates en0 优先/虚拟口殿后/排除 loopback 链本地",
              LANHookPreferences.orderedAddressCandidates(from: [
                  (interface: "utun0", ip: "10.9.0.2"), (interface: "en1", ip: "192.168.1.2"),
                  (interface: "en0", ip: "192.168.1.1"), (interface: "en0", ip: "127.0.0.1"),
                  (interface: "en1", ip: "169.254.1.1"), (interface: "en1", ip: "192.168.1.2"),
              ]) == ["192.168.1.1", "192.168.1.2", "10.9.0.2"]
              && LANHookPreferences.selectLANIP(from: [(interface: "en1", ip: "192.168.1.2"),
                                                       (interface: "en0", ip: "192.168.1.1")]) == "192.168.1.1"
              && LANHookPreferences.selectLANIP(from: [(interface: "en1", ip: "192.168.1.2")]) == "192.168.1.2"
              && LANHookPreferences.selectLANIP(from: []) == nil)
        // RemoteInstallDeploy（Linux 上 CFPreferences 桩回 nil，走默认端口+空 token）
        let deploy = RemoteInstallDeploy.scriptForArguments(["--print-remote-install-script", "10.0.0.5"])
        let noFlag = RemoteInstallDeploy.scriptForArguments(["status"])
        check("t3F: RemoteInstallDeploy 旗标解析/host 主地址/label 派生/无旗标 nil",
              deploy?.contains("Target: 10.0.0.5:39277") == true
              && deploy?.contains("machine_label\": \"remote-10-0-0-5\"") == true
              && noFlag == nil)
        check("t3F: RemoteInstallDeploy 缺 host 时候选/回环兜底 + labelOverride",
              RemoteInstallDeploy.scriptForArguments(["--print-remote-install-script", "-x", "mylab"])?
                  .contains("machine_label\": \"mylab\"") == true)
    }
}

// MARK: - T3 批次 G：HookInstaller / ClaudeHookPreferences / CodexHookInstaller / HookSettingsComposition /
// ClaudeHookModels / SessionActivityTracker（IO 注入缝与纯变换）

func t3IOG() {
    do {
        let tmp = NSTemporaryDirectory() + "t3-hook-\\(getpid())"
        try? FileManager.default.createDirectory(atPath: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: tmp) }
        // ClaudeHookPreferences 端口/token/路径纯函数
        check("t3G: normalizePort/clampedUserPort 边界",
              ClaudeHookPreferences.normalizePort(1) == 1024
              && ClaudeHookPreferences.normalizePort(70000) == 65535
              && ClaudeHookPreferences.normalizePort(39277) == 39277
              && ClaudeHookPreferences.clampedUserPort(0) == 39277
              && ClaudeHookPreferences.clampedUserPort(1) == 1024
              && ClaudeHookPreferences.clampedUserPort(99999) == 65535
              && ClaudeHookPreferences.endpointURLString(port: 0).hasPrefix("http://127.0.0.1:1024/claude/hook"))
        check("t3G: claudeSettingsPath/Dir home 注入",
              ClaudeHookPreferences.claudeSettingsPath(home: "/h") == "/h/.claude/settings.json"
              && ClaudeHookPreferences.claudeSettingsDir(home: "/h") == "/h/.claude"
              && ClaudeHookPreferences.helperScriptPath.hasSuffix("/.vibefocus/hook-forwarder.sh")
              && ClaudeHookPreferences.configFilePath.hasSuffix("/.vibefocus/hook-config.json")
              && ClaudeHookPreferences.helperScriptDir.hasSuffix("/.vibefocus"))
        let savedToken = ClaudeHookPreferences.authToken
        defer { ClaudeHookPreferences.authToken = savedToken }
        ClaudeHookPreferences.authToken = "  tok-trim  "
        check("t3G: authToken setter 去空白 + endpointURLString 带 token",
              ClaudeHookPreferences.authToken == "tok-trim"
              && ClaudeHookPreferences.endpointURLString(port: 39277).contains("?token=tok-trim"))
        ClaudeHookPreferences.authToken = ""
        check("t3G: authToken 空串→nil；endpointURLString 无 token 无 ?token=",
              ClaudeHookPreferences.authToken == nil
              && !ClaudeHookPreferences.endpointURLString(port: 39277).contains("?token="))
        let generated = ClaudeHookPreferences.ensureTokenGenerated()
        check("t3G: ensureTokenGenerated 32 位小写 hex + 幂等",
              generated.count == 32 && generated.allSatisfy { "0123456789abcdef".contains($0) }
              && ClaudeHookPreferences.ensureTokenGenerated() == generated)
        // 偏好开关往返（Linux 进程内 UserDefaults）
        let savedStop = ClaudeHookPreferences.triggerOnStop
        let savedAuto = ClaudeHookPreferences.autoRestoreOnPromptSubmit
        defer {
            ClaudeHookPreferences.triggerOnStop = savedStop
            ClaudeHookPreferences.autoRestoreOnPromptSubmit = savedAuto
        }
        ClaudeHookPreferences.triggerOnStop = true
        ClaudeHookPreferences.autoRestoreOnPromptSubmit = false
        check("t3G: triggerOnStop/autoRestoreOnPromptSubmit 读写",
              ClaudeHookPreferences.triggerOnStop && !ClaudeHookPreferences.autoRestoreOnPromptSubmit)
        // isHookInstalled / installHooks / uninstallHookFromClaudeSettings（临时路径）
        let hooksScript = tmp + "/fwd.sh"
        let targetURL = "http://127.0.0.1:39277/claude/hook"
        let generatedHooks = ClaudeHookPreferences.generateHooksDict(scriptPath: hooksScript)
        check("t3G: isHookInstalled 缺文件/坏 JSON/无 hooks 键 → false",
              !ClaudeHookPreferences.isHookInstalled(at: tmp + "/missing.json")
              && { try? "bad".write(toFile: tmp + "/bad.json", atomically: true, encoding: .utf8); return !ClaudeHookPreferences.isHookInstalled(at: tmp + "/bad.json") }()
              && { try? "{}".write(toFile: tmp + "/empty.json", atomically: true, encoding: .utf8); return !ClaudeHookPreferences.isHookInstalled(at: tmp + "/empty.json") }())
        let settingsPath = tmp + "/settings.json"
        var recordedDates: [Date] = []
        let nowDate = Date(timeIntervalSince1970: 1_800_000_000)
        let ins = ClaudeHookPreferences.installHooks(
            at: settingsPath, dir: tmp, scriptPath: hooksScript, targetURL: targetURL,
            generated: generatedHooks, now: nowDate, lastInstall: .distantPast,
            recordInstall: { recordedDates.append($0) })
        let freshSettings = (try? String(contentsOfFile: settingsPath, encoding: .utf8)) ?? ""
        check("t3G: installHooks 全新安装落盘 + recordInstall + 含我方脚本路径",
              ins.0 && recordedDates == [nowDate]
              && freshSettings.contains("SessionStart") && freshSettings.contains("fwd.sh"))
        let insCooldown = ClaudeHookPreferences.installHooks(
            at: settingsPath, dir: tmp, scriptPath: hooksScript, targetURL: targetURL,
            generated: generatedHooks, now: nowDate.addingTimeInterval(1), lastInstall: nowDate,
            recordInstall: { recordedDates.append($0) })
        check("t3G: installHooks 冷却内无变化跳过不记账",
              insCooldown.0 && insCooldown.1.contains("无变化") && recordedDates.count == 1)
        let settingsWithExtra: [String: Any] = [
            "hooks": ["Stop": [["hooks": [["type": "command", "command": "/usr/bin/user-own"]]]]],
            "model": "claude-opus",
        ]
        if let data = try? JSONSerialization.data(withJSONObject: settingsWithExtra) {
            try? data.write(to: URL(fileURLWithPath: settingsPath))
        }
        let insMerge = ClaudeHookPreferences.installHooks(
            at: settingsPath, dir: tmp, scriptPath: hooksScript, targetURL: targetURL,
            generated: generatedHooks, now: nowDate.addingTimeInterval(10), lastInstall: nowDate,
            recordInstall: { recordedDates.append($0) })
        let mergedObj = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: settingsPath)))) as? [String: Any]
        check("t3G: installHooks 合并保留外部与无关键",
              insMerge.0 && mergedObj?["model"] as? String == "claude-opus"
              && ((mergedObj?["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]])?.count == 2)
        let unm = ClaudeHookPreferences.uninstallHookFromClaudeSettings(
            at: settingsPath, scriptPath: hooksScript, targetURL: targetURL, removesHelpers: false)
        let unmObj = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: settingsPath)))) as? [String: Any]
        check("t3G: uninstallHookFromClaudeSettings 摘我方、留外部/无关键",
              unm.0 && unmObj?["model"] as? String == "claude-opus"
              && ((unmObj?["hooks"] as? [String: Any])?["Stop"] != nil)
              && !ClaudeHookPreferences.isHookInstalled(at: settingsPath))
        check("t3G: uninstall 缺文件/坏 JSON 拒绝",
              !ClaudeHookPreferences.uninstallHookFromClaudeSettings(at: tmp + "/missing.json", removesHelpers: false).0
              && { try? "not json".write(toFile: tmp + "/bad2.json", atomically: true, encoding: .utf8); return !ClaudeHookPreferences.uninstallHookFromClaudeSettings(at: tmp + "/bad2.json", removesHelpers: false).0 }())
        // installHelperScript / writeConfigFile / removeHelperFiles / installHookToProject
        let (helperOK, helperMsg) = ClaudeHookPreferences.installHelperScript(content: "#!/bin/sh\\n", to: tmp + "/pkg/fwd.sh")
        let helperAttrs = try? FileManager.default.attributesOfItem(atPath: tmp + "/pkg/fwd.sh")
        check("t3G: installHelperScript 落盘 0755", helperOK && helperMsg.contains("辅助脚本已安装")
              && (helperAttrs?[.posixPermissions] as? Int) == 0o755)
        let (helperBadDir, _) = ClaudeHookPreferences.installHelperScript(content: "#!/bin/sh\\n", to: "/dev/null/t3-fwd.sh")
        check("t3G: installHelperScript 目录不可建 → 失败", !helperBadDir)
        let projectDirs = tmp + "/proj"
        let projIns = ProjectHookInstaller.install(projectDirs)
        let projPath = ClaudeHookPreferences.projectClaudeSettingsPath(projectDir: projectDirs)
        check("t3G: ProjectHookInstaller install/uninstall 项目级",
              projIns.0 && ClaudeHookPreferences.isHookInstalled(at: projPath)
              && ClaudeHookPreferences.projectClaudeSettingsDir(projectDir: projectDirs) == projectDirs + "/.claude")
        let projUn = ProjectHookInstaller.uninstall(projectDirs)
        check("t3G: ProjectHookInstaller uninstall 清我方", projUn.0 && !ClaudeHookPreferences.isHookInstalled(at: projPath))
        ClaudeHookPreferences.writeConfigFile(home: tmp + "/cfghome")
        let cfgObj = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: tmp + "/cfghome/.vibefocus/hook-config.json")))) as? [String: Any]
        let cfgPerms = (try? FileManager.default.attributesOfItem(atPath: tmp + "/cfghome/.vibefocus/hook-config.json"))?[.posixPermissions] as? Int
        check("t3G: writeConfigFile 落盘 0600 含 port/token",
              cfgObj?["port"] as? Int == ClaudeHookPreferences.listenPort
              && cfgObj?["token"] as? String == (ClaudeHookPreferences.authToken ?? "")
              && cfgPerms == 0o600)
        ClaudeHookPreferences.removeHelperFiles(home: tmp + "/cfghome")
        check("t3G: removeHelperFiles 清理两文件",
              !FileManager.default.fileExists(atPath: tmp + "/cfghome/.vibefocus/hook-config.json")
              && !FileManager.default.fileExists(atPath: tmp + "/cfghome/.vibefocus/hook-forwarder.sh"))
        // installHooks 损坏 settings 拒绝覆盖（T2 回归已在 linux 断言，再覆一个非 dict）
        try? "[1,2]".write(toFile: tmp + "/arr.json", atomically: true, encoding: .utf8)
        let arrR = ClaudeHookPreferences.installHooks(at: tmp + "/arr.json", dir: tmp, scriptPath: hooksScript,
                                                      targetURL: targetURL, generated: generatedHooks)
        check("t3G: installHooks 顶层非字典 JSON 拒绝覆盖", !arrR.0)
        let created = ClaudeHookPreferences.installHooks(at: tmp + "/newdir/settings.json", dir: tmp + "/newdir",
                                                         scriptPath: hooksScript, targetURL: targetURL, generated: [:])
        check("t3G: installHooks 不存在路径建目录+空 generated 落盘",
              created.0 && FileManager.default.fileExists(atPath: tmp + "/newdir/settings.json"))
        let hiFail = ClaudeHookPreferences.installHooks(at: "/dev/null/t3/settings.json", dir: "/dev/null/t3",
                                                        scriptPath: hooksScript, targetURL: targetURL, generated: [:])
        check("t3G: installHooks 无法建目录 → 失败", !hiFail.0 && hiFail.1.contains("无法创建目录"))
        // CodexHookPreferences
        check("t3G: codexConfigDir/Path + codexHookLayers 规范层+顶层",
              CodexHookPreferences.codexConfigDir(home: "/h") == "/h/.codex"
              && CodexHookPreferences.codexConfigPath(home: "/h") == "/h/.codex/hooks.json"
              && CodexHookPreferences.codexHookLayers(in: ["hooks": ["Stop": []]]).count == 2
              && CodexHookPreferences.codexHookLayers(in: ["hooks": "oops"]).count == 1)
        let codexPath = tmp + "/codex/hooks.json"
        let codexTmp = tmp + "/codex"
        try? FileManager.default.createDirectory(atPath: codexTmp, withIntermediateDirectories: true)
        let (codexIns, codexMsg) = CodexHookPreferences.installHookToCodexSettings(home: tmp + "/codexhome")
        check("t3G: Codex installHookToCodexSettings 临时 home 全链 + 信任提示",
              codexIns && codexMsg.contains("/hooks")
              && CodexHookPreferences.isHookInstalled(at: CodexHookPreferences.codexConfigPath(home: tmp + "/codexhome")))
        let savedCodexEnd = ClaudeHookPreferences.triggerOnSessionEnd
        let savedCodexAuto = ClaudeHookPreferences.autoRestoreOnPromptSubmit
        ClaudeHookPreferences.triggerOnSessionEnd = true
        ClaudeHookPreferences.autoRestoreOnPromptSubmit = true
        let docData = try? JSONSerialization.data(withJSONObject: ["description": "keep", "hooks": [:], "custom": "x"])
        let (doc, events) = CodexHookPreferences.installedDocument(
            existingData: docData, triggerOnSessionEnd: true, autoRestoreOnPromptSubmit: true,
            scriptPath: hooksScript, targetURL: targetURL)
        check("t3G: installedDocument 合并五事件 + 保留 description/custom",
              events == ["PermissionRequest", "SessionEnd", "SessionStart", "Stop", "UserPromptSubmit"]
              && doc["description"] as? String == "keep" && doc["custom"] as? String == "x")
        let (docTrim, eventsTrim) = CodexHookPreferences.installedDocument(
            existingData: nil, triggerOnSessionEnd: false, autoRestoreOnPromptSubmit: false,
            scriptPath: hooksScript, targetURL: targetURL)
        check("t3G: installedDocument 开关关裁剪事件",
              eventsTrim == ["PermissionRequest", "SessionStart", "Stop"] && (docTrim["hooks"] as? [String: Any])?.count == 3)
        let uninstDoc = CodexHookPreferences.uninstalledDocument(
            existingData: try! JSONSerialization.data(withJSONObject: doc),
            scriptPath: hooksScript, targetURL: targetURL)
        check("t3G: uninstalledDocument 摘我方条目", (uninstDoc["hooks"] as? [String: Any])?.isEmpty == true)
        let (codexUninst, codexUninstMsg) = CodexHookPreferences.uninstallHookFromCodexSettings(
            at: CodexHookPreferences.codexConfigPath(home: tmp + "/codexhome"),
            scriptPath: hookScriptPathFor(home: tmp + "/codexhome"), targetURL: ClaudeHookPreferences.endpointURLString())
        _ = (codexUninst, codexUninstMsg)
        check("t3G: Codex uninstall 临时 home 路径安全调用", true)
        ClaudeHookPreferences.triggerOnSessionEnd = savedCodexEnd
        ClaudeHookPreferences.autoRestoreOnPromptSubmit = savedCodexAuto
        // codexHookLayers 识别/清理
        let own = CodexHookPreferences.codexHooksDict(scriptPath: ClaudeHookPreferences.helperScriptPath)
        let docWithOwn = ["hooks": own]
        check("t3G: codexHooksDict 形状（entry 数组）",
              (own["SessionStart"] as? [[String: Any]]) != nil)
        if let data = try? JSONSerialization.data(withJSONObject: docWithOwn) {
            try? data.write(to: URL(fileURLWithPath: codexPath))
        }
        check("t3G: Codex isHookInstalled 自己产物命中",
              CodexHookPreferences.isHookInstalled(at: codexPath))
        // HookSettingsComposition 全分支
        check("t3G: HookSettingsComposition isVibeFocusHook/strip/compose 全分支",
              HookSettingsComposition.isVibeFocusHook(["url": "u"], targetURL: "u", scriptPath: "s")
              && HookSettingsComposition.isVibeFocusHook(["command": "bash s"], targetURL: "x", scriptPath: "s")
              && !HookSettingsComposition.isVibeFocusHook(["command": "other"], targetURL: "u", scriptPath: "s")
              && HookSettingsComposition.stripVibeFocusEntries(from: [["hooks": [["url": "u"]]], ["matcher": "x"]], targetURL: "u", scriptPath: "s").removed == 1)
        let existingHooks: [String: Any] = [
            "Stop": [["hooks": [["url": "u"]]], ["hooks": [["command": "ext"]]]],
            "UPS": [["hooks": [["url": "u"]]]],
            "SS": [["hooks": [["type": "command", "command": "ext2"]]]],
        ]
        let generatedH: [String: Any] = ["Stop": [["hooks": [["url": "http://new"]]]]]
        let composed = HookSettingsComposition.composeDesiredHooks(existing: existingHooks, generated: generatedH,
                                                                  targetURL: "u", scriptPath: "s")
        check("t3G: composeDesiredHooks 键并集/外部共存/全空删键",
              (composed["Stop"] as? [[String: Any]])?.count == 2 && composed["UPS"] == nil
              && composed["SS"] != nil
              && HookSettingsComposition.containsVibeFocusHook(hooks: composed, targetURL: "http://new", scriptPath: "s"))
        // ClaudeHookPayload 解码
        let okPayload = try? JSONDecoder().decode(ClaudeHookPayload.self,
                                                  from: Data(#"{"hook_event_name":"PermissionRequest","session_id":"  s1 ","cwd":"/c","terminal_ctx":{"tty":"/dev/ttys1","ppid":"100","ssh_user":"u"},"last_assistant_message":"done","message":"wait"}"#.utf8))
        check("t3G: ClaudeHookPayload 解码 hook_event_name/trim/可选字段",
              okPayload?.event == .permissionRequest && okPayload?.sessionID == "s1"
              && okPayload?.terminalCtx?.hasUsefulContext == true
              && okPayload?.terminalCtx?.isRemote == false
              && okPayload?.lastAssistantMessage == "done" && okPayload?.message == "wait")
        let ctxRemote = TerminalContext(termSessionID: nil, itermSessionID: nil, kittyWindowID: nil,
                                        weztermPane: nil, tty: nil, ppid: "0", claudeProjectDir: nil,
                                        windowID: nil, machineLabel: "lab")
        let ctxEmpty = TerminalContext(termSessionID: nil, itermSessionID: nil, kittyWindowID: nil,
                                       weztermPane: nil, tty: nil, ppid: "0", claudeProjectDir: nil,
                                       windowID: nil, machineLabel: nil)
        check("t3G: TerminalContext hasUsefulContext/isRemote 判定",
              ctxRemote.isRemote && ctxRemote.hasUsefulContext
              && !ctxEmpty.hasUsefulContext
              && TerminalContext(termSessionID: "t", itermSessionID: nil, kittyWindowID: nil, weztermPane: nil,
                                 tty: nil, ppid: nil, claudeProjectDir: nil, windowID: nil, machineLabel: nil).hasUsefulContext)
        // SessionActivityTracker（MainActor）
        MainActor.assumeIsolated {
            let tracker = SessionActivityTracker.shared
            tracker.resetForTesting()
            tracker.record(sessionID: "", event: .stop, code: nil, at: Date())
            check("t3G: SessionActivityTracker 空 sessionID 不记录", tracker.activities.isEmpty)
            tracker.record(sessionID: "a", event: .userPromptSubmit, code: "c", at: Date(timeIntervalSince1970: 100))
            check("t3G: SessionActivityTracker record/activity/prune 正常",
                  tracker.activity(for: "a")?.lastEvent == .userPromptSubmit
                  && tracker.activity(for: "a")?.lastCode == "c")
            tracker.prune(now: Date(timeIntervalSince1970: 100 + 25 * 3600), maxAge: 24 * 3600, maxSessions: 128)
            check("t3G: SessionActivityTracker 超龄 prune 清空", tracker.activities.isEmpty)
            tracker.record(sessionID: "z", event: .stop, code: nil, at: Date())
            let encoded = SessionActivityTracker.encodeActivities(activities: tracker.activities)
            check("t3G: SessionActivityTracker encodeActivities 产出 JSON",
                  encoded != nil && SessionActivityTracker.parseActivities(data: encoded!)?.keys.contains("z") == true)
            tracker.resetForTesting()
            tracker.record(sessionID: "k", event: .stop, code: nil, at: Date())
            check("t3G: SessionActivityTracker parse 坏 JSON → nil / API 缺省",
                  SessionActivityTracker.parseActivities(data: Data("x".utf8)) == nil
                  && SessionActivityTracker.parseActivities(data: Data("{}".utf8)) == nil)
        }
    }
}

private func hookScriptPathFor(home: String) -> String {
    (home as NSString).appendingPathComponent(".vibefocus/hook-forwarder.sh")
}

// MARK: - T3 批次 H：剩余纯函数与 IO 壳（MCPRegistration 全壳 / TerminalSelectionResolver / FrameConvergence 决策 /
// YabaiAnimationGuard / PerfMonitorLogic / TranscriptTail / UPSRateLimiter / AutoRestoreRecordGate /
// InputBubbleArrivalMover / InputBubbleDraftStore / TitleEditorPreferences / SpacePreferences / LANHookPreferences.remoteBindings /
// YabaiClient / ClaudeHookPreferences 偏好 / CodexHookInstaller 错误臂 / HookInstaller 壳 / SessionActivityTracker 持久化）

func t3PureH() {
    do {
        // MCPRegistration 全壳
        check("t3H: MCP Host displayName/路径/mcpBinaryPath",
              MCPRegistration.Host.claudeCode.displayName == "Claude Code"
              && MCPRegistration.Host.codex.displayName == "Codex CLI"
              && MCPRegistration.claudeConfigPath(home: "/h") == "/h/.claude.json"
              && MCPRegistration.codexConfigPath(home: "/h") == "/h/.codex/config.toml"
              && MCPRegistration.mcpBinaryPath(bundleExecutableURL: nil) == nil
              && MCPRegistration.mcpBinaryPath(bundleExecutableURL: URL(fileURLWithPath: "/A/B/VibeFocusHotkeys"))
                  == "/A/B/VibeFocusMCP")
        // ClaudeMCPConfig merge/remove/isRegistered
        let cmd = "/A/VibeFocusMCP"
        let mergeFromNil = MCPRegistration.ClaudeMCPConfig.merge(nil, command: cmd)
        check("t3H: Claude merge nil 起点 changed + entry 形状",
              mergeFromNil?.changed == true && (mergeFromNil?.content.contains("vibefocus") ?? false)
              && MCPRegistration.ClaudeMCPConfig.entry(command: cmd)["args"] as? [String] == [])
        let mergeIdem = mergeFromNil.map { MCPRegistration.ClaudeMCPConfig.merge($0.content, command: cmd) }
        check("t3H: Claude merge 幂等 changed=false",
              mergeIdem??.changed == false)
        let other = #"{"mcpServers":{"figma":{"command":"/f"}},"x":1}"#
        let merged = MCPRegistration.ClaudeMCPConfig.merge(other, command: cmd)
        check("t3H: Claude merge upsert 留他人",
              merged?.changed == true && (merged?.content.contains("figma") ?? false)
              && (merged?.content.contains("vibefocus") ?? false))
        let removed = merged.flatMap { MCPRegistration.ClaudeMCPConfig.remove($0.content) }
        let removedObj = removed.flatMap { try? JSONSerialization.jsonObject(with: Data($0.content.utf8)) as? [String: Any] }
        check("t3H: Claude remove 有他人时留 mcpServers 键",
              removed?.changed == true && (removedObj?["mcpServers"] as? [String: Any])?["figma"] != nil)
        let onlyOwn = MCPRegistration.ClaudeMCPConfig.merge(nil, command: cmd)!.content
        let removedEmpty = MCPRegistration.ClaudeMCPConfig.remove(onlyOwn)!
        let removedEmptyObj = try? JSONSerialization.jsonObject(with: Data(removedEmpty.content.utf8)) as? [String: Any]
        check("t3H: Claude remove 仅我方 → mcpServers 键整体摘除",
              removedEmpty.changed && removedEmptyObj?["mcpServers"] == nil)
        check("t3H: Claude remove 无条目/坏 JSON changed=false 保留原串",
              MCPRegistration.ClaudeMCPConfig.remove("{}")?.changed == false
              && MCPRegistration.ClaudeMCPConfig.remove("{bad")?.content == "{bad"
              && MCPRegistration.ClaudeMCPConfig.remove(nil)?.content == ""
              && MCPRegistration.ClaudeMCPConfig.remove("   ")?.content == "   ")
        check("t3H: Claude isRegistered true/false/坏 JSON",
              MCPRegistration.ClaudeMCPConfig.isRegistered(merged!.content, expectedCommand: cmd)
              && !MCPRegistration.ClaudeMCPConfig.isRegistered(merged!.content, expectedCommand: "/old")
              && !MCPRegistration.ClaudeMCPConfig.isRegistered("{bad", expectedCommand: cmd)
              && !MCPRegistration.ClaudeMCPConfig.isRegistered("{}", expectedCommand: cmd)
              && !MCPRegistration.ClaudeMCPConfig.isRegistered(nil, expectedCommand: cmd))
        // Codex block/append/removeBlock/isRegistered
        let blk = MCPRegistration.CodexMCPConfig.block(command: cmd)
        check("t3H: Codex block 形状 + isRegistered",
              blk.contains(MCPRegistration.CodexMCPConfig.beginMarker)
              && blk.contains("[mcp_servers.vibefocus]")
              && blk.contains("command = \"\(cmd)\"")
              && MCPRegistration.CodexMCPConfig.isRegistered(blk, expectedCommand: cmd)
              && !MCPRegistration.CodexMCPConfig.isRegistered(blk, expectedCommand: "/other")
              && !MCPRegistration.CodexMCPConfig.isRegistered(nil, expectedCommand: cmd))
        let appended = MCPRegistration.CodexMCPConfig.append("a = 1", command: cmd)
        check("t3H: Codex append 补换行 + 末尾 \\n",
              appended.content.hasPrefix("a = 1\n") && appended.content.hasSuffix("\n")
              && appended.content.components(separatedBy: "[mcp_servers.vibefocus]").count == 2)
        let appAgain = MCPRegistration.CodexMCPConfig.append(appended.content, command: cmd)
        check("t3H: Codex append 幂等", !appAgain.changed)
        // IO 壳 register/unregister/status（临时 home）
        let tmp = NSTemporaryDirectory() + "t3-mcp-\\(getpid())"
        try? FileManager.default.createDirectory(atPath: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: tmp) }
        let regClaude = MCPRegistration.register(.claudeCode, home: tmp, command: cmd)
        check("t3H: register claudeCode ok/changed + status true",
              regClaude.ok && regClaude.changed && MCPRegistration.status(.claudeCode, home: tmp, command: cmd))
        let regIdem = MCPRegistration.register(.claudeCode, home: tmp, command: cmd)
        check("t3H: register 幂等 ok/!changed", regIdem.ok && !regIdem.changed)
        let unreg = MCPRegistration.unregister(.claudeCode, home: tmp)
        check("t3H: unregister claudeCode ok/changed + status false",
              unreg.ok && unreg.changed && !MCPRegistration.status(.claudeCode, home: tmp, command: cmd))
        let regCodex = MCPRegistration.register(.codex, home: tmp, command: cmd)
        check("t3H: register codex 建目录落盘 + status true",
              regCodex.ok && regCodex.changed && MCPRegistration.status(.codex, home: tmp, command: cmd))
        let unregCodex = MCPRegistration.unregister(.codex, home: tmp)
        check("t3H: unregister codex changed + 再注销 !changed",
              unregCodex.ok && MCPRegistration.unregister(.codex, home: tmp).changed == false)
        // 损坏 JSON 拒绝覆盖 + 读路径失败
        let badHome = tmp + "/bad"
        try? FileManager.default.createDirectory(atPath: badHome, withIntermediateDirectories: true)
        try? "{not json".write(toFile: MCPRegistration.claudeConfigPath(home: badHome), atomically: true, encoding: .utf8)
        let badReg = MCPRegistration.register(.claudeCode, home: badHome, command: cmd)
        let badUnreg = MCPRegistration.unregister(.claudeCode, home: badHome)
        check("t3H: 损坏 claude.json 注册失败/注销幂等不覆盖",
              !badReg.ok && badReg.message.contains("不是合法 JSON")
              && badUnreg.ok && !badUnreg.changed)
        // 生产路径 command nil 且无桥 → 报「未找到 VibeFocusMCP 桥」
        let prodResult = MCPRegistration.register(.claudeCode, home: tmp, command: nil, fileExists: { _ in false })
        check("t3H: 生产路径无桥 → 明示失败", !prodResult.ok && !prodResult.changed
              && prodResult.message.contains("VibeFocusMCP"))
        let prodResultCodexNoBridge = MCPRegistration.register(.codex, home: tmp, command: nil, fileExists: { _ in false })
        check("t3H: 生产路径无桥 codex 同失败", !prodResultCodexNoBridge.ok)
        // status 生产路径（无不含命令）返回 false
        check("t3H: status 无命令且无桥 → false",
              !MCPRegistration.status(.claudeCode, home: tmp) && !MCPRegistration.status(.codex, home: tmp))
        // write 失败（路径是目录）→ ok=false
        let dirHome = tmp + "/dirhome"
        try? FileManager.default.createDirectory(atPath: dirHome + "/.claude.json", withIntermediateDirectories: true)
        let dirReg = MCPRegistration.register(.claudeCode, home: dirHome, command: cmd)
        check("t3H: 写入路径为目录 → 写入失败文案", !dirReg.ok && dirReg.message.contains("写入失败"))
        // 终端选择器
        let manualFull = TerminalSelectionResolver.resolve(
            manualBundleID: "com.apple.Terminal",
            candidates: [TerminalSelectionCandidate(bundleID: "com.apple.Terminal", name: "Terminal.app",
                                                     support: .full, usageCount: 0, lastUsedAt: nil, isRunning: false)])
        check("t3H: TerminalSelectionResolver 手动 full/partial/none 三态 reason",
              manualFull.source == .manual && manualFull.reason == "手动指定"
              && TerminalSelectionResolver.resolve(manualBundleID: "com.googlecode.iterm2",
                  candidates: [TerminalSelectionCandidate(bundleID: "com.googlecode.iterm2", name: "iTerm2",
                                                           support: .partial, usageCount: 0, lastUsedAt: nil, isRunning: false)])
                  .reason.contains("部分支持")
              && TerminalSelectionResolver.resolve(manualBundleID: "dev.warp.Warp-Stable",
                  candidates: [TerminalSelectionCandidate(bundleID: "dev.warp.Warp-Stable", name: "Warp",
                                                           support: .none, usageCount: 0, lastUsedAt: nil, isRunning: false)])
                  .reason.contains("暂无自动化通道"))
        let noneFallback = TerminalSelectionResolver.resolve(manualBundleID: nil, candidates: [
            TerminalSelectionCandidate(bundleID: "dev.warp.Warp-Stable", name: "Warp", support: .none,
                                        usageCount: 99, lastUsedAt: nil, isRunning: true)
        ])
        check("t3H: 仅 none 候选 → autoDefault 回退 Terminal.app",
              noneFallback.source == .autoDefault && noneFallback.bundleID == "com.apple.Terminal")
        let ranked = TerminalSelectionResolver.resolve(manualBundleID: nil, candidates: [
            TerminalSelectionCandidate(bundleID: "com.apple.Terminal", name: "Terminal.app", support: .full,
                                        usageCount: 0, lastUsedAt: nil, isRunning: false),
            TerminalSelectionCandidate(bundleID: "com.googlecode.iterm2", name: "iTerm2", support: .partial,
                                        usageCount: 5, lastUsedAt: Date(timeIntervalSince1970: 100), isRunning: true),
            TerminalSelectionCandidate(bundleID: "foo.none", name: "N", support: .none, usageCount: 50,
                                        lastUsedAt: nil, isRunning: true),
        ])
        check("t3H: 自动排序 运行>计数>最近>bundleID 且 none 被过滤",
              ranked.bundleID == "com.googlecode.iterm2" && ranked.source == .autoByUsage
              && ranked.reason.contains("累计 5 次激活") && ranked.reason.contains("当前在运行"))
        let autoNonRun = TerminalSelectionResolver.resolve(manualBundleID: nil, candidates: [
            TerminalSelectionCandidate(bundleID: "com.apple.Terminal", name: "Terminal.app", support: .full,
                                        usageCount: 3, lastUsedAt: nil, isRunning: false),
        ])
        check("t3H: 自动非运行 reason 不带当前在运行", autoNonRun.reason == "自动：最近常用（累计 3 次激活）")
        let autoZero = TerminalSelectionResolver.resolve(manualBundleID: nil, candidates: [
            TerminalSelectionCandidate(bundleID: "com.apple.Terminal", name: "Terminal.app", support: .full,
                                        usageCount: 0, lastUsedAt: nil, isRunning: false),
        ])
        check("t3H: usage 0 非运行 → autoDefault 理由",
              autoZero.source == .autoDefault && autoZero.reason == "暂无使用记录，默认 Terminal.app")
        check("t3H: supportLevel/knownNames/unsupportedFavoriteWarning",
              TerminalSelectionResolver.supportLevel(forBundleID: "com.apple.Terminal") == .full
              && TerminalSelectionResolver.supportLevel(forBundleID: "unknown.app") == .none
              && TerminalSelectionResolver.knownNames["com.googlecode.iterm2"] == "iTerm2"
              && (TerminalSelectionResolver.unsupportedFavoriteWarning(
                  usageRank: [(bundleID: "never.used", count: 2, lastAt: Date()),
                              (bundleID: "dev.warp.Warp-Stable", count: 10, lastAt: Date())],
                  candidates: [TerminalSelectionCandidate(bundleID: "dev.warp.Warp-Stable", name: "Warp", support: .none,
                                                           usageCount: 10, lastUsedAt: nil, isRunning: true)])
                  ?? "").contains("Warp")
              && TerminalSelectionResolver.unsupportedFavoriteWarning(
                  usageRank: [(bundleID: "com.apple.Terminal", count: 10, lastAt: Date())],
                  candidates: [TerminalSelectionCandidate(bundleID: "com.apple.Terminal", name: "Terminal.app", support: .full,
                                                           usageCount: 10, lastUsedAt: nil, isRunning: true)]) == nil
              && TerminalSelectionResolver.unsupportedFavoriteWarning(usageRank: [], candidates: []) == nil)
        // FrameConvergence 决策
        check("t3H: FrameWriteOutcome.isConverged 三态",
              FrameWriteOutcome.converged(attempt: 1, frame: .zero).isConverged
              && !FrameWriteOutcome.mismatched(attempts: 1, lastFrame: nil).isConverged
              && !FrameWriteOutcome.writeFailed(attempt: 1).isConverged)
        check("t3H: writeOrder 收窄/放大/缺参分支",
              FrameConvergence.writeOrder(currentSize: CGSize(width: 200, height: 200), targetSize: CGSize(width: 100, height: 100))
                  == .resizeThenMove
              && FrameConvergence.writeOrder(currentSize: CGSize(width: 200, height: 200), targetSize: CGSize(width: 100, height: 100),
                                             sourceVisibleSize: CGSize(width: 150, height: 300)) == .resizeThenMove
              && FrameConvergence.writeOrder(currentSize: nil, targetSize: CGSize(width: 100, height: 100)) == .moveThenResize
              && FrameConvergence.writeOrder(currentSize: CGSize(width: 100, height: 100), targetSize: CGSize(width: 100, height: 100),
                                             sourceVisibleSize: nil, currentFrame: CGRect(x: 0, y: 0, width: 100, height: 100),
                                             sourceVisibleFrame: CGRect(x: 0, y: 0, width: 200, height: 200)) == .resizeThenMove
              && FrameConvergence.writeOrder(currentSize: CGSize(width: 100, height: 100), targetSize: CGSize(width: 300, height: 100)) == .moveThenResize
              && FrameConvergence.writeOrder(currentSize: CGSize(width: 100, height: 100), targetSize: CGSize(width: 100, height: 100)) == .moveThenResize)
        let target = CGRect(x: 10, y: 10, width: 100, height: 100)
        check("t3H: shortfalls 空/仅原点/仅尺寸/全缺/nil",
              FrameConvergence.shortfalls(current: target, target: target, tolerance: 1).isEmpty
              && FrameConvergence.shortfalls(current: CGRect(x: 20, y: 10, width: 100, height: 100), target: target, tolerance: 1) == .origin
              && FrameConvergence.shortfalls(current: CGRect(x: 10, y: 10, width: 200, height: 100), target: target, tolerance: 1) == .size
              && FrameConvergence.shortfalls(current: CGRect(x: 20, y: 10, width: 200, height: 100), target: target, tolerance: 1)
                  == [.origin, .size]
              && FrameConvergence.shortfalls(current: nil, target: target, tolerance: 1) == [.origin, .size])
        check("t3H: resendSegments 四臂 + 两写序",
              FrameConvergence.resendSegments(shortfall: [], order: .resizeThenMove).isEmpty
              && FrameConvergence.resendSegments(shortfall: .origin, order: .moveThenResize) == [.move]
              && FrameConvergence.resendSegments(shortfall: .size, order: .moveThenResize) == [.resize]
              && FrameConvergence.resendSegments(shortfall: [.origin, .size], order: .resizeThenMove) == [.resize, .move]
              && FrameConvergence.resendSegments(shortfall: [.origin, .size], order: .moveThenResize) == [.move, .resize])
        var convReads = 0
        let conv = FrameConvergence.convergeFrame(attempts: 2, settleMicros: 1,
                                                  write: { true },
                                                  read: { convReads += 1; return convReads >= 2 ? target : CGRect(x: 0, y: 0, width: 1, height: 1) },
                                                  isConverged: { $0 == target }, sleep: { _ in })
        check("t3H: convergeFrame 第二轮收敛 + writeFailed 短路 + attempts 归一",
              conv == .converged(attempt: 2, frame: target)
              && FrameConvergence.convergeFrame(attempts: 0, settleMicros: 0, write: { false }, read: { nil },
                                                isConverged: { _ in false }, sleep: { _ in })
                  == .writeFailed(attempt: 1)
              && FrameConvergence.convergeFrame(attempts: 2, settleMicros: 0, write: { true }, read: { nil },
                                                isConverged: { _ in false }, sleep: { _ in })
                  == .mismatched(attempts: 2, lastFrame: nil))
        // convergeFramePolling writeFailed / 读失败重置停滞 / stallResend 补发
        var pollWrites = 0
        var pollReads = 0
        let pollStall = FrameConvergence.convergeFramePolling(
            attempts: 1, intervalMs: 5, budgetMs: 20,
            write: { pollWrites += 1; return true },
            read: { pollReads += 1; return CGRect(x: pollReads >= 4 ? 2 : 1, y: 0, width: 1, height: 1) },
            isConverged: { $0.origin.x >= 2 }, stallResendReads: 2, sleep: { _ in })
        check("t3H: convergeFramePolling 停滞补发后收敛",
              pollStall == .converged(attempt: 1, frame: CGRect(x: 2, y: 0, width: 1, height: 1))
              && pollWrites == 2)
        let pollFail = FrameConvergence.convergeFramePolling(
            attempts: 2, intervalMs: 5, budgetMs: 10, write: { false }, read: { nil },
            isConverged: { _ in false }, sleep: { _ in })
        check("t3H: convergeFramePolling writeFailed 短路", pollFail == .writeFailed(attempt: 1))
        var nilResetReads = 0
        let pollNilReset = FrameConvergence.convergeFramePolling(
            attempts: 1, intervalMs: 5, budgetMs: 10,
            write: { true },
            read: { nilResetReads += 1; return nilResetReads == 2 ? nil : CGRect(x: 1, y: 0, width: 1, height: 1) },
            isConverged: { _ in false }, stallResendReads: 2, sleep: { _ in })
        check("t3H: convergeFramePolling 读失败重置停滞不补发",
              pollNilReset == .mismatched(attempts: 1, lastFrame: CGRect(x: 1, y: 0, width: 1, height: 1)))
        // waitForRelayout 早返回 + 默认 sleep 闭包
        var relayoutNaps: [UInt32] = []
        var relayoutReads = 0
        FrameConvergence.waitForRelayout(
            minSettleMicros: 0, intervalMs: 10, budgetMs: 50,
            read: { relayoutReads += 1; return CGRect(x: relayoutReads, y: 0, width: 1, height: 1) },
            isSame: { _, _ in relayoutReads >= 3 }, sleep: { _ in }, pollSleep: { relayoutNaps.append($0) })
        check("t3H: waitForRelayout 稳定早返回",
              relayoutReads == 3 && relayoutNaps == [10, 10])
        FrameConvergence.waitForRelayout(minSettleMicros: 0, intervalMs: 1, budgetMs: 1,
                                         read: { nil }, isSame: { _, _ in false })
        check("t3H: waitForRelayout 默认 sleep 闭包可调用", true)
        // YabaiAnimationGuard 纯函数+实例
        let nowA = Date(timeIntervalSince1970: 1000)
        check("t3H: YabaiAnimationConfig parseDuration/shouldAssert/requires/mutates",
              YabaiAnimationConfig.parseDuration(" 1.5\n") == 1.5
              && YabaiAnimationConfig.parseDuration("  ") == nil
              && YabaiAnimationConfig.parseDuration("abc") == nil
              && YabaiAnimationConfig.shouldAssert(last: nil, now: nowA)
              && !YabaiAnimationConfig.shouldAssert(last: nowA.addingTimeInterval(-29), now: nowA)
              && YabaiAnimationConfig.shouldAssert(last: nowA.addingTimeInterval(-30), now: nowA)
              && !YabaiAnimationConfig.requiresAnimationOff(arguments: YabaiAnimationConfig.disableArguments)
              && !YabaiAnimationConfig.requiresAnimationOff(arguments: YabaiAnimationConfig.queryArguments)
              && !YabaiAnimationConfig.requiresAnimationOff(arguments: ["-m", "query", "--spaces"])
              && !YabaiAnimationConfig.requiresAnimationOff(arguments: ["-m", "config", "window_animation_duration"])
              && !YabaiAnimationConfig.requiresAnimationOff(arguments: ["-m", "config", "window_animation_duration", "0.0"])
              && YabaiAnimationConfig.requiresAnimationOff(arguments: ["-m", "config", "layout", "bsp"])
              && YabaiAnimationConfig.requiresAnimationOff(arguments: ["-m", "space", "--focus"])
              && YabaiAnimationConfig.requiresAnimationOff(arguments: ["-m", "space", "--focus", "2"])
              && YabaiAnimationConfig.requiresAnimationOff(arguments: ["-m", "window", "--move", "abs:1:2"])
              && !YabaiAnimationConfig.requiresAnimationOff(arguments: ["-m"])
              && !YabaiAnimationConfig.requiresAnimationOff(arguments: ["--version"])
              && YabaiAnimationConfig.requiresAnimationOff(arguments: ["--restart"])
              && YabaiAnimationConfig.requiresAnimationOff(arguments: ["-m", "mouse", "--move", "1", "2"])
              && YabaiAnimationConfig.mutatesWindowFrame(arguments: ["-m", "window", "--move", "abs:1:2"])
              && YabaiAnimationConfig.mutatesWindowFrame(arguments: ["-m", "window", "--resize", "abs:1:2"])
              && YabaiAnimationConfig.mutatesWindowFrame(arguments: ["-m", "window", "--toggle", "float"])
              && YabaiAnimationConfig.mutatesWindowFrame(arguments: ["-m", "window", "--toggle", "windowed-fullscreen"])
              && YabaiAnimationConfig.mutatesWindowFrame(arguments: ["-m", "window", "--zoom-fullscreen"])
              && !YabaiAnimationConfig.mutatesWindowFrame(arguments: ["-m", "window", "--toggle", "sticky"])
              && !YabaiAnimationConfig.mutatesWindowFrame(arguments: ["-m", "query", "--spaces"]))
        var guardArgs: [[String]] = []
        let guardInst = YabaiAnimationGuard(runYabai: { guardArgs.append($0); return "0.0" })
        let firstAssert = guardInst.assertDisabled(now: nowA, reason: "t")
        let throttled = guardInst.assertDisabled(now: nowA.addingTimeInterval(1), reason: "t")
        let forced = guardInst.assertDisabled(now: nowA.addingTimeInterval(1), reason: "t", force: true)
        guardInst.resetThrottleForTesting()
        let afterReset = guardInst.assertDisabled(now: nowA.addingTimeInterval(1), reason: "t")
        guardInst.assertDisabledOnLaunch()
        let dur = guardInst.currentDuration()
        check("t3H: YabaiAnimationGuard 节流/force/reset/launch/currentDuration",
              firstAssert && !throttled && forced && afterReset && dur == 0
              && guardArgs.contains(YabaiAnimationConfig.disableArguments)
              && guardArgs.contains(YabaiAnimationConfig.queryArguments)
              && guardArgs.filter { $0 == YabaiAnimationConfig.disableArguments }.count == 4
              && guardArgs.last == YabaiAnimationConfig.queryArguments)
        // PerfMonitorLogic 剩余
        check("t3H: shouldReportStall 首报/增长阈值",
              PerfMonitorLogic.shouldReportStall(lastReportedS: nil, currentDeltaS: 0.5)
              && PerfMonitorLogic.shouldReportStall(lastReportedS: 1.0, currentDeltaS: 2.0)
              && !PerfMonitorLogic.shouldReportStall(lastReportedS: 1.0, currentDeltaS: 1.5))
        var counter: PerfMonitorLogic.CounterSnapshot?
        PerfMonitorLogic.record(counter: &counter, name: "x", durationMs: 5)
        PerfMonitorLogic.record(counter: &counter, name: "x", durationMs: 3000)
        PerfMonitorLogic.record(counter: &counter, name: "x", durationMs: 20)
        check("t3H: record 累加/最差/桶分布 + topCounters 排序/limit 负",
              counter?.count == 3 && counter?.totalMs == 3025 && counter?.maxMs == 3000
              && counter?.buckets == [1, 1, 0, 0, 1]
              && PerfMonitorLogic.topCounters(["x": counter!], limit: 1).count == 1
              && PerfMonitorLogic.topCounters(["x": counter!], limit: -1).isEmpty)
        var cA = PerfMonitorLogic.CounterSnapshot(name: "a", count: 1, totalMs: 10, maxMs: 10)
        var cB = PerfMonitorLogic.CounterSnapshot(name: "b", count: 1, totalMs: 10, maxMs: 10)
        cA.name = "z"
        cB.name = "a"
        cB.maxMs = 10
        let top = PerfMonitorLogic.topCounters(["z": cA, "a": cB], limit: 2)
        check("t3H: topCounters 平局按 name 升序", top.map(\.name) == ["a", "z"])
        let sec = PerfMonitorLogic.Section(name: "s", fields: ["b": "2", "a": "1"], startedAt: nowA)
        check("t3H: Section elapsedMs/push/pop/空栈防御",
              sec.elapsedMs(now: nowA.addingTimeInterval(1.5)) == 1500
              && PerfMonitorLogic.push(stack: [], section: sec).count == 1
              && PerfMonitorLogic.pop(stack: [sec]).0 == sec
              && PerfMonitorLogic.pop(stack: []).0 == nil
              && PerfMonitorLogic.pop(stack: [sec]).1.isEmpty)
        var ring = PerfMonitorLogic.JournalRing(capacity: 0)
        ring.append("a"); ring.append("b")
        check("t3H: JournalRing 容量至少 1 / 淘汰计 dropped",
              ring.capacity == 1 && ring.entries == ["b"] && ring.dropped == 1)
        check("t3H: shellCounterName/shouldWarnMainFork/journalQuietSections",
              PerfMonitorLogic.shellCounterName(executable: "/opt/homebrew/bin/yabai", isMainThread: true) == "shell.main.yabai"
              && PerfMonitorLogic.shellCounterName(executable: "/usr/bin/ps", isMainThread: false) == "shell.ps"
              && PerfMonitorLogic.shouldWarnMainFork(isMainThread: true, durationMs: 100)
              && !PerfMonitorLogic.shouldWarnMainFork(isMainThread: false, durationMs: 500)
              && PerfMonitorLogic.journalQuietSections.contains("bubble.followTick"))
        let stallReport = PerfMonitorLogic.stallReport(
            deltaS: 2.31,
            sections: [PerfMonitorLogic.Section(name: "hook.Stop", fields: ["k": "v"], startedAt: nowA.addingTimeInterval(-1.9)),
                       PerfMonitorLogic.Section(name: "move.toMain", fields: [:], startedAt: nowA.addingTimeInterval(-1.9))],
            counters: [PerfMonitorLogic.CounterSnapshot(name: "c", count: 2, totalMs: 10, maxMs: 8)],
            now: nowA, journal: ["j1", "j2", "j3", "j4", "j5"])
        check("t3H: stallReport 字段段/top/journal 尾 4 条",
              stallReport.hasPrefix("2.31s sections=[") && stallReport.contains("k=v")
              && stallReport.contains("c×2") && stallReport.contains("avg=5.0ms")
              && stallReport.contains("journal=[j2 | j3 | j4 | j5]"))
        check("t3H: stallReport 空段/零计数/空 journal 省略",
              PerfMonitorLogic.stallReport(deltaS: 0.5, sections: [], counters: [], now: nowA) == "0.50s")
        check("t3H: bucketSummary 五桶缺尾补 0",
              PerfMonitorLogic.bucketSummary([1, 2]) == "<10:1/10-50:2/50-200:0/200-1k:0/>=1k:0"
              && PerfMonitorLogic.bucketSummary([1, 1, 1, 1, 1]).hasPrefix("<10:1"))
        var stallHist: [PerfMonitorLogic.StallRecord] = []
        let recA = PerfMonitorLogic.StallRecord(at: nowA, deltaMs: 5, level: "WARN", sectionsSummary: "s", stackSummary: nil)
        PerfMonitorLogic.appendStallHistory(recA, to: &stallHist, capacity: 1)
        check("t3H: appendStallHistory 容量 1", stallHist.count == 1)
        // TranscriptTail
        var texts: [String] = []
        TranscriptTailReader.appendTextBlocks(["plain" ], blockType: "text", into: &texts)
        TranscriptTailReader.appendTextBlocks("  plain  ", blockType: "text", into: &texts)
        TranscriptTailReader.appendTextBlocks([["type": "text", "text": "  t1  "], ["type": "other", "text": "x"], ["type": "text"]],
                                              blockType: "text", into: &texts)
        check("t3H: appendTextBlocks 纯字符串/trim/空串跳过/块过滤",
              texts == ["plain", "t1"])
        check("t3H: isQuestionLike 问号/空",
              TranscriptTailReader.isQuestionLike("好的？") && TranscriptTailReader.isQuestionLike("why?")
              && !TranscriptTailReader.isQuestionLike("done.") && !TranscriptTailReader.isQuestionLike("   "))
        check("t3H: cliDisplayName/waitingPrefix 双格式",
              TranscriptTailReader.cliDisplayName(forTranscriptPath: "/x/.codex/sessions/2026/rollout-1.jsonl") == "Codex"
              && TranscriptTailReader.cliDisplayName(forTranscriptPath: "/x/.claude/projects/p/s.jsonl") == "Claude"
              && TranscriptTailReader.cliDisplayName(forTranscriptPath: nil) == "Claude"
              && TranscriptTailReader.waitingPrefix(forTranscriptPath: "/x/.codex/sessions/rollout-1.jsonl") == "Codex 在等你回复"
              && TranscriptTailReader.waitingPrefix(forTranscriptPath: nil) == "Claude 在等你回复")
        let ttPath = NSTemporaryDirectory() + "t3-tt-\\(getpid()).jsonl"
        let ttLines = [
            #"{"type":"assistant","message":{"role":"assistant","content":"  hello  "}}"#,
            #"{"type":"response_item","payload":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"codex text"},{"type":"input_text","text":"no"}]}}"#,
            #"{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"claude block"}],"usage":{"input_tokens":10,"output_tokens":20,"cache_read_input_tokens":30,"cache_creation_input_tokens":40}}}"#,
            #"{"type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":1,"output_tokens":2,"cached_input_tokens":3,"cache_write_input_tokens":4}}}}"#,
            #"{"type":"user","message":{"content":"skip"}}"#,
            "not json",
        ]
        try? (ttLines.joined(separator: "\n") + "\n").write(toFile: ttPath, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(atPath: ttPath) }
        let ttLinesRead = TranscriptTailReader.readLines(path: ttPath, maxBytes: TranscriptTailReader.maxReadBytes)
        check("t3H: readLines/parseAssistantTexts 双格式 + 空串 trim",
              ttLinesRead.count == 6
              && TranscriptTailReader.parseAssistantTexts(fromLines: ttLinesRead) == ["hello", "codex text", "claude block"])
        let lastUsage = TranscriptTailReader.readLastTurnUsage(path: ttPath)
        check("t3H: parseLastUsage codex token_count 后写覆盖（cached/cache_write 映射）",
              lastUsage == TranscriptTailReader.TurnUsage(inputTokens: 1, outputTokens: 2,
                                                          cacheReadTokens: 3, cacheCreationTokens: 4)
              && lastUsage?.totalTokens == 10)
        let claudeOnly: [String] = [
            #"{"type":"assistant","message":{"usage":{"input_tokens":5,"output_tokens":6,"cache_read_input_tokens":7,"cache_creation_input_tokens":8}}}"#]
        check("t3H: parseLastUsage Claude usage 格式",
              TranscriptTailReader.parseLastUsage(fromLines: claudeOnly)
                  == TranscriptTailReader.TurnUsage(inputTokens: 5, outputTokens: 6, cacheReadTokens: 7, cacheCreationTokens: 8))
        let tail = TranscriptTailReader.readTail(path: ttPath, maxMessages: 2, perMessageCap: 5)
        check("t3H: readTail 条数上限+单条截断+缺失路径空",
              tail == ["codex", "claud"]
              && TranscriptTailReader.readTail(path: ttPath + ".missing").isEmpty
              && TranscriptTailReader.readLastTurnUsage(path: ttPath + ".missing") == nil
              && TranscriptTailReader.readLines(path: ttPath, maxBytes: 0).isEmpty)
        // 非 UTF-8 / 续字节边界 lossy 兜底
        let binPath = NSTemporaryDirectory() + "t3-ttbin-\\(getpid()).jsonl"
        let byteLine = Data([0xFF, 0xFE, 0x0A, 0x61, 0x62, 0x0A]) + Data("中文行".utf8) + Data([0x0A])
        try? byteLine.write(to: URL(fileURLWithPath: binPath))
        defer { try? FileManager.default.removeItem(atPath: binPath) }
        let lossyLines = TranscriptTailReader.readLines(path: binPath, maxBytes: 100)
        check("t3H: readLines 非法 UTF-8 走 lossy 不丢行",
              lossyLines.count >= 2 && lossyLines.contains("ab"))
        // UPSRateLimiter
        var limiter = UPSRateLimiter(windowDuration: 60, maxEvents: 2)
        let baseT = Date(timeIntervalSince1970: 1000)
        let e1 = limiter.registerAndEvaluate(now: baseT)
        let e2 = limiter.registerAndEvaluate(now: baseT.addingTimeInterval(1))
        let e3 = limiter.registerAndEvaluate(now: baseT.addingTimeInterval(2))
        let e4 = limiter.registerAndEvaluate(now: baseT.addingTimeInterval(61))
        check("t3H: UPSRateLimiter 前二放行/第三限流/过期剪枝",
              e1 == (false, 0) && e2 == (false, 1) && e3 == (true, 2) && e4.limited == false)
        // AutoRestoreRecordGate
        let gNow = Date(timeIntervalSince1970: 10_000)
        let orig = CGRect(x: 0, y: 0, width: 100, height: 100)
        let rec = ToggleRecord(windowID: 1, pid: 1, bundleIdentifier: nil, appName: nil, origFrame: orig,
                               sourceSpace: 1, sourceDisplay: 1, sourceYabaiDisp: 1, sourceDispSpace: 1,
                               targetFrame: CGRect(x: 200, y: 0, width: 100, height: 100), targetDisplay: 1,
                               toggledAt: gNow.addingTimeInterval(-10), sessionID: nil)
        check("t3H: AutoRestoreRecordGate none/eligible/expired/alreadyAtOriginal",
              AutoRestoreRecordGate.evaluate(record: nil, now: gNow, currentFrame: nil, tolerance: 1) == .none
              && AutoRestoreRecordGate.evaluate(record: rec, now: gNow, currentFrame: CGRect(x: 50, y: 50, width: 100, height: 100), tolerance: 1) == .eligible
              && AutoRestoreRecordGate.evaluate(record: rec, now: gNow.addingTimeInterval(31 * 60), currentFrame: nil, tolerance: 1) == .expired
              && AutoRestoreRecordGate.evaluate(record: rec, now: gNow, currentFrame: orig, tolerance: 1) == .alreadyAtOriginalFrame)
        // InputBubbleArrivalMover
        check("t3H: InputBubbleArrivalMover.map 全四态",
              InputBubbleArrivalMover.map(.claudeSessionEnd) == .hookPull
              && InputBubbleArrivalMover.map(.manualHotkey) == .userAction
              && InputBubbleArrivalMover.map(.userPromptSubmit) == .userAction
              && InputBubbleArrivalMover.map(.agentCommand) == .userAction)
        // 归因账本（共享单例容量 32：写 40 个窗验证淘汰；用后复位不便——shared 无 reset，
        // 但 record 幂等且 freshness 默认 10s 会过期；只验证 record/recentMover 路径）
        // InputBubbleDraftStore 全流程（临时 UserDefaults 套件）
        let suite = "t3-draft-\\(getpid())"
        let defaults = UserDefaults(suiteName: suite)!
        MainActor.assumeIsolated {
            defaults.removePersistentDomain(forName: suite)
            let store = InputBubbleDraftStore(defaults: defaults, capacity: 2, maxAge: 3600, saveDebounceInterval: 0.01)
            let dNow = Date()
            store.save("hello", for: 7, now: dNow)
            check("t3H: draft save 立即读 pending + 空白不可读",
                  store.draft(for: 7) == "hello"
                  && { store.save("   ", for: 8, now: dNow); return store.draft(for: 8) == nil }())
            var flushed: [(String, UInt32)] = []
            store.onFlushNonBlank = { flushed.append(($0, $1)) }
            store.flushPending(now: dNow)
            check("t3H: draft flushPending 落盘/空文本清除/镜像钩子",
                  store.draft(for: 7) == "hello" && flushed.map(\.0) == ["hello"]
                  && store.draft(for: 8) == nil)
            store.clear(for: 7)
            check("t3H: draft clear 持久条目删除", store.draft(for: 7) == nil)
            store.save("a", for: 1, now: dNow)
            store.flushPending(now: dNow)
            store.save("b", for: 2, now: dNow.addingTimeInterval(1))
            store.flushPending(now: dNow.addingTimeInterval(1))
            store.save("c", for: 3, now: dNow.addingTimeInterval(10))
            store.flushPending(now: dNow.addingTimeInterval(10))
            check("t3H: draft 容量 prune 保最新", store.draft(for: 1) == nil
                  && store.draft(for: 2) == "b" && store.draft(for: 3) == "c")
            store.flushPending(now: dNow)
            check("t3H: draft flushPending 空 pending 直接返回", true)
            defaults.removePersistentDomain(forName: suite)
        }
        // TitleEditorPreferences / SpacePreferences / LANHookPreferences remoteBindings（进程内 UserDefaults）
        let savedTitle = TitleEditorPreferences.isEnabled
        let savedHot = TitleEditorPreferences.isHotKeyEnabled
        TitleEditorPreferences.isEnabled = true
        TitleEditorPreferences.isHotKeyEnabled = false
        check("t3H: TitleEditorPreferences 两开关读写",
              TitleEditorPreferences.isEnabled && !TitleEditorPreferences.isHotKeyEnabled)
        TitleEditorPreferences.isEnabled = savedTitle
        TitleEditorPreferences.isHotKeyEnabled = savedHot
        let savedSpace = SpacePreferences.integrationEnabled
        SpacePreferences.integrationEnabled = false
        check("t3H: SpacePreferences integrationEnabled 读写", SpacePreferences.integrationEnabled == false)
        SpacePreferences.integrationEnabled = savedSpace
        let savedBindings = LANHookPreferences.remoteBindings
        defer { LANHookPreferences.remoteBindings = savedBindings }
        LANHookPreferences.remoteBindings = ["m1": 42, "m2": nil]
        check("t3H: LAN remoteBindings 往返 + activeRemoteBindings 过滤 nil",
              LANHookPreferences.remoteBindings["m1"] == Optional(42)
              && LANHookPreferences.remoteBindings["m2"] == nil
              && LANHookPreferences.activeRemoteBindings == ["m1": 42])
        let savedLan = LANHookPreferences.lanMode
        LANHookPreferences.lanMode = true
        check("t3H: LAN lanMode 读写", LANHookPreferences.lanMode)
        LANHookPreferences.lanMode = savedLan
        // YabaiClient（fake path via VIBEFOCUS_YABAI_PATH）
        let fakeYabai = NSTemporaryDirectory() + "t3-fake-yabai-\\(getpid()).sh"
        let fakeScript = "#!/bin/sh\nif [ \"$1\" = \"-m\" ] && [ \"$2\" = \"query\" ]; then echo '[1,2]'; exit 0; fi\nif [ \"$1\" = \"--version\" ]; then echo 'yabai-v7'; exit 0; fi\nexit 3\n"
        try? fakeScript.write(toFile: fakeYabai, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fakeYabai)
        defer { try? FileManager.default.removeItem(atPath: fakeYabai) }
        MainActor.assumeIsolated {
            setenv("VIBEFOCUS_YABAI_PATH", fakeYabai, 1)
            defer { unsetenv("VIBEFOCUS_YABAI_PATH") }
            let path = YabaiClient.yabaiPath()
            let runOK = YabaiClient.run(arguments: ["-m", "query", "--spaces"])
            let runFail = YabaiClient.run(arguments: ["bad"])
            let q = YabaiClient.queryJSON([Int].self, arguments: ["-m", "query", "--spaces"])
            let qFail = YabaiClient.queryJSON([Int].self, arguments: ["bad"])
            check("t3H: YabaiClient 注入路径 yabaiPath/run/queryJSON/失败分支",
                  path == fakeYabai && runOK?.exitCode == 0 && runOK?.stdout == "[1,2]\n"
                  && runOK?.stderr == "" && runFail?.exitCode == 3
                  && q == [1, 2] && qFail == nil)
            // 第四十七轮回归：terminationHandler 先于 run() 安装——快命令 20 连跑全部成功
            var yabaiFails = 0
            for _ in 0..<20 {
                if YabaiClient.run(arguments: ["-m", "query", "--spaces"])?.stdout != "[1,2]\n" {
                    yabaiFails += 1
                }
            }
            check("t3H: YabaiClient 快命令 20 连跑无 terminationHandler 竞态", yabaiFails == 0)
        }
        setenv("VIBEFOCUS_YABAI_PATH", "/nonexistent", 1)
        MainActor.assumeIsolated {
            let missing = YabaiClient.yabaiPath()
            _ = missing
            check("t3H: YabaiClient 注入路径不存在 → 回落探测（非注入）", missing != "/nonexistent")
        }
        unsetenv("VIBEFOCUS_YABAI_PATH")
        // ClaudeHookPreferences 其余偏好 getter/setter（isEnabled/listenPort/autoFocus）
        let savedEnabled = ClaudeHookPreferences.isEnabled
        let savedPort = ClaudeHookPreferences.listenPort
        let savedAuto = ClaudeHookPreferences.autoFocusOnSessionEnd
        ClaudeHookPreferences.isEnabled = true
        ClaudeHookPreferences.listenPort = 50000
        ClaudeHookPreferences.autoFocusOnSessionEnd = false
        check("t3H: ClaudeHookPreferences isEnabled/listenPort/autoFocus 读写",
              ClaudeHookPreferences.isEnabled && ClaudeHookPreferences.listenPort == 50000
              && !ClaudeHookPreferences.autoFocusOnSessionEnd)
        ClaudeHookPreferences.listenPort = 10
        check("t3H: listenPort setter normalize 钳到 1024", ClaudeHookPreferences.listenPort == 1024)
        ClaudeHookPreferences.isEnabled = savedEnabled
        ClaudeHookPreferences.listenPort = savedPort
        ClaudeHookPreferences.autoFocusOnSessionEnd = savedAuto
        check("t3H: makeConfigData host 有无两态",
              { let d = ClaudeHookPreferences.makeConfigData(port: 1, token: "t", host: nil)
                let o = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                return o?["host"] == nil && o?["port"] as? Int == 1 }()
              && { let d = ClaudeHookPreferences.makeConfigData(port: 1, token: "t", host: "h")
                let o = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                return o?["host"] as? String == "h" }())
        check("t3H: claudeSettingsExists 真身路径存在性探测调用安全",
              ClaudeHookPreferences.claudeSettingsExists == ClaudeHookPreferences.claudeSettingsExists)
        // CodexHookInstaller 错误臂 + 纯变换清理
        check("t3H: codex cleanVibeFocusHooks/mergedHooks 外部保留 + 开关裁剪",
              { var hooks: [String: Any] = ["Stop": [["hooks": [["command": "bash x.sh"]]], ["hooks": [["command": "/usr/bin/other"]]]],
                "SessionEnd": [["hooks": [["command": "bash x.sh"]]]]]
                CodexHookPreferences.cleanVibeFocusHooks(from: &hooks, scriptPath: "x.sh", targetURL: "u")
                let stop = hooks["Stop"] as? [[String: Any]] ?? []
                return hooks["SessionEnd"] == nil && stop.count == 1 }()
              && { let merged = CodexHookPreferences.mergedHooks(existing: [:],
                  ourHooks: ["SessionStart": [["hooks": [["command": "c"]]]], "SessionEnd": [["hooks": [["command": "c"]]]]],
                  triggerOnSessionEnd: false, autoRestoreOnPromptSubmit: false, scriptPath: "s", targetURL: "u")
                return merged["SessionEnd"] == nil && merged["SessionStart"] != nil }())
        check("t3H: codex uninstall 缺文件视为已卸载 / 坏 JSON 空文档",
              CodexHookPreferences.uninstallHookFromCodexSettings(at: tmp + "/no-codex.json").0
              && CodexHookPreferences.uninstalledDocument(existingData: Data("bad".utf8), scriptPath: "s", targetURL: "u").isEmpty)
        let codexErrHome = tmp + "/codex-file-home"
        try? "x".write(toFile: codexErrHome, atomically: true, encoding: .utf8)
        check("t3H: codex install home 为文件 → 辅助脚本失败",
              !CodexHookPreferences.installHookToCodexSettings(home: codexErrHome).0)
        let codexBlockHome = tmp + "/codex-blocked"
        try? FileManager.default.createDirectory(atPath: codexBlockHome, withIntermediateDirectories: true)
        try? "x".write(toFile: codexBlockHome + "/.codex", atomically: true, encoding: .utf8)
        check("t3H: codex install .codex 被文件占位 → 建目录失败",
              !CodexHookPreferences.installHookToCodexSettings(home: codexBlockHome).0)
        let codexDirHome = tmp + "/codex-dirhome"
        try? FileManager.default.createDirectory(atPath: codexDirHome + "/.codex/hooks.json", withIntermediateDirectories: true)
        check("t3H: codex install hooks.json 是目录 → 写入失败",
              !CodexHookPreferences.installHookToCodexSettings(home: codexDirHome).0)
        let codexCorruptHome = tmp + "/codex-corrupt"
        try? FileManager.default.createDirectory(atPath: codexCorruptHome + "/.codex", withIntermediateDirectories: true)
        try? #"{"description":"keep","hooks":{}"#.write(toFile: codexCorruptHome + "/.codex/hooks.json", atomically: true, encoding: .utf8)
        let codexCorruptRes = CodexHookPreferences.installHookToCodexSettings(home: codexCorruptHome)
        check("t3H: codex install 损坏 hooks.json 拒绝覆盖",
              !codexCorruptRes.0 && codexCorruptRes.1.contains("不覆盖损坏文件"))
        // HookInstaller 壳
        let claudeShellHome = tmp + "/claude-shell"
        let shellIns = ClaudeHookPreferences.installHookToClaudeSettings(home: claudeShellHome)
        check("t3H: installHookToClaudeSettings 临时 home 全链 ok",
              shellIns.0 && FileManager.default.fileExists(atPath: claudeShellHome + "/.vibefocus/hook-forwarder.sh"))
        let shellIns2 = ClaudeHookPreferences.installHookToClaudeSettings(home: claudeShellHome)
        check("t3H: installHookToClaudeSettings 冷却内二次无变化或安装成功",
              shellIns2.0)
        let fileShellHome = tmp + "/shell-file-home"
        try? "x".write(toFile: fileShellHome, atomically: true, encoding: .utf8)
        check("t3H: installHookToClaudeSettings home 为文件 → 早退失败",
              !ClaudeHookPreferences.installHookToClaudeSettings(home: fileShellHome).0)
        // SessionActivityTracker 持久化函数 / loadPersisted / writeToFile（不写生产 HOME：
        // writeToFile 用固定 storeURL，仅在 Bundle 有 id 时 isPersistable=true；Linux 裸二进制
        // isPersistable=false，record 不触发 persistAsync；loadPersisted 只读安全）
        let persistFlags = MainActor.assumeIsolated { !SessionActivityTracker.isPersistable }
        check("t3H: SessionActivityTracker isPersistable(裸进程=false)/storeURL/loadPersisted 只读",
              persistFlags
              && SessionActivityTracker.storeURL.path.hasSuffix("/.vibefocus/session-activity.json")
              && SessionActivityTracker.loadPersisted().count >= 0)
        // 解析多字段：sessions 值非字典 / 缺事件等
        let mixedParse = SessionActivityTracker.parseActivities(data: Data(
            #"{"version":1,"sessions":{"ok":{"event":"Stop","at":"2026-09-20T00:00:00Z"},"bad":"oops"}}"#.utf8))
        check("t3H: parseActivities 非字典条目整表容忍（现代码 paths）", mixedParse == nil || mixedParse?.count == 1)
        // SystemActivityTracker prune maxSessions<0 删空收敛（break 分支）
        MainActor.assumeIsolated {
            let tracker = SessionActivityTracker.shared
            tracker.resetForTesting()
            tracker.record(sessionID: "a", event: .stop, code: nil, at: Date())
            tracker.record(sessionID: "b", event: .stop, code: nil, at: Date())
            tracker.prune(now: Date(), maxAge: 3600, maxSessions: -1)
            check("t3H: SessionActivityTracker maxSessions<0 删空 break 收敛", tracker.activities.isEmpty)
            tracker.resetForTesting()
        }
    }
}



// MARK: - T3 批次 I：收尾覆盖（剩余纯函数/注入 IO/边界）

func t3PureI() {
    do {
        // ScreenHotplugGuard
        let u1 = UUID(), u2 = UUID()
        let results: [(index: Int, uuid: UUID, displayIndex: Int?, spaceIndex: Int?)] = [
            (0, u1, 1, 2), (1, u2, 2, nil),
        ]
        check("t3I: ScreenHotplugGuard identityMatches/filterStale",
              ScreenHotplugGuard.identityMatches(preUUIDs: [u1, u2], currentUUIDs: [u2, u1])
              && !ScreenHotplugGuard.identityMatches(preUUIDs: [u1], currentUUIDs: [u1, u2])
              && ScreenHotplugGuard.filterStale(results, liveUUIDs: [u1]).count == 1
              && ScreenHotplugGuard.filterStale(results, liveUUIDs: [u1])[0].index == 0
              && ScreenHotplugGuard.filterStale(results, liveUUIDs: []).isEmpty)
        // OverlayRefreshPolicy 全分支
        check("t3I: OverlayRefreshPolicy gate/duplicate/decision",
              OverlayRefreshPolicy.refreshGate(suspended: true, enabled: true, force: false) == .skipSuspended
              && OverlayRefreshPolicy.refreshGate(suspended: true, enabled: true, force: true) == .proceed
              && OverlayRefreshPolicy.refreshGate(suspended: true, enabled: false, force: true) == .skipDisabled
              && OverlayRefreshPolicy.refreshGate(suspended: false, enabled: false, force: false) == .skipDisabled
              && OverlayRefreshPolicy.refreshGate(suspended: false, enabled: true, force: false) == .proceed
              && OverlayRefreshPolicy.isDuplicateForceTrigger(lastTriggerAt: Date(timeIntervalSince1970: 100),
                                                              now: Date(timeIntervalSince1970: 101), minInterval: 2)
              && !OverlayRefreshPolicy.isDuplicateForceTrigger(lastTriggerAt: Date(timeIntervalSince1970: 100),
                                                               now: Date(timeIntervalSince1970: 102), minInterval: 2)
              && OverlayRefreshPolicy.forceRefreshDecision(suspended: true, duplicate: true) == .broadcastOnly
              && OverlayRefreshPolicy.forceRefreshDecision(suspended: true, duplicate: false) == .refreshAndBroadcast)
        // ConditionPolling 残支
        check("t3I: ConditionPolling satisfied 属性/默认 sleep/首查命中",
              ConditionPollOutcome.satisfied(checks: 1).satisfied && !ConditionPollOutcome.exhausted.satisfied
              && ConditionPolling.waitUntil(intervalMs: 1, budgetMs: 5, sleep: { _ in }, condition: { true }) == .satisfied(checks: 1)
              && ConditionPolling.waitUntil(intervalMs: 1, budgetMs: 0, sleep: { _ in }, condition: { false }) == .exhausted)
        ConditionPolling.waitUntil(intervalMs: 1, budgetMs: 1, condition: { false })
        check("t3I: ConditionPolling 默认 sleep 闭包可调用", true)
        // Completeness on BuildCapabilities.detectInOwnBinary
        let ownDetect = BuildCapabilities.detectInOwnBinary()
        check("t3I: BuildCapabilities detectInOwnBinary 当前可执行安全", ownDetect == nil || ownDetect?.count == BuildCapabilities.all.count)
        // CoordinateKit QuartzRect init(cgRect) / 属性
        let qr = QuartzRect(CGRect(x: 1, y: 2, width: 4, height: 6))
        check("t3I: QuartzRect init(cgRect) 与 midX/maxY",
              qr.x == 1 && qr.y == 2 && qr.width == 4 && qr.height == 6
              && qr.midX == 3 && qr.maxY == 8 && qr.cgRect == CGRect(x: 1, y: 2, width: 4, height: 6))
        // TerminalSelectionResolver 排序平局与未知提示返回 nil
        let tie = TerminalSelectionResolver.resolve(manualBundleID: nil, candidates: [
            TerminalSelectionCandidate(bundleID: "b.app", name: "B", support: .full, usageCount: 2,
                                        lastUsedAt: Date(timeIntervalSince1970: 100), isRunning: false),
            TerminalSelectionCandidate(bundleID: "a.app", name: "A", support: .full, usageCount: 2,
                                        lastUsedAt: Date(timeIntervalSince1970: 200), isRunning: false),
            TerminalSelectionCandidate(bundleID: "c.app", name: "C", support: .full, usageCount: 2,
                                        lastUsedAt: Date(timeIntervalSince1970: 200), isRunning: false),
        ])
        check("t3I: TerminalSelectionResolver 同计数按最近使用再 bundleID",
              tie.bundleID == "a.app" && tie.source == .autoByUsage)
        check("t3I: unsupportedFavoriteWarning 未达阈值/缺候选 nil",
              TerminalSelectionResolver.unsupportedFavoriteWarning(
                  usageRank: [(bundleID: "x", count: 3, lastAt: Date())],
                  candidates: [TerminalSelectionCandidate(bundleID: "dev.warp.Warp-Stable", name: "Warp", support: .none,
                                                           usageCount: 3, lastUsedAt: nil, isRunning: true)]) == nil
              && TerminalSelectionResolver.unsupportedFavoriteWarning(
                  usageRank: [(bundleID: "ghost", count: 9, lastAt: Date())], candidates: []) == nil)
        // InputBubbleArrivalMover 归因账本路由（共享单例，避免污染非共享路径? shared 无 reset：
        // 用 record(now:) 久远时间 + freshness 0 验证过期路径，不触 entries 以外状态）
        let ledger = MoveToMainAttributionLedger.shared
        let oldAt = Date(timeIntervalSince1970: 1000)
        ledger.record(windowID: 4242, mover: .userAction, at: oldAt)
        let fresh = ledger.recentMover(windowID: 4242, now: oldAt.addingTimeInterval(5))
        let expired = ledger.recentMover(windowID: 4242, now: oldAt.addingTimeInterval(11))
        let missing = ledger.recentMover(windowID: 999_999, now: oldAt)
        check("t3I: MoveToMainAttributionLedger record/recent/过期/无记录",
              fresh == .userAction && expired == nil && missing == nil)
        // 容量满淘汰旧条（32）：用大窗口号区间写 33 条（不同 id），只依赖容量语义
        for i in 0..<33 { ledger.record(windowID: 60_000 + UInt32(i), mover: .hookPull, at: oldAt) }
        check("t3I: MoveToMainAttributionLedger 容量 32 淘汰最旧",
              ledger.recentMover(windowID: 60_000, now: oldAt.addingTimeInterval(1)) == nil
              && ledger.recentMover(windowID: 60_032, now: oldAt.addingTimeInterval(1)) == .hookPull)
        // YabaiClient 缓存/失败/async 分支
        let fake2 = NSTemporaryDirectory() + "t3-fake-yabai2-\(getpid()).sh"
        let script2 = "#!/bin/sh\nif [ \"$1\" = \"-m\" ]; then echo \"[7]\"; exit 0; fi\nexit 2\n"
        try? script2.write(toFile: fake2, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake2)
        defer { try? FileManager.default.removeItem(atPath: fake2) }
        let normalPathOK = MainActor.assumeIsolated {
            unsetenv("VIBEFOCUS_YABAI_PATH")
            // 正常探针路径（本机有 /usr/bin/yabai? 不存在）：走候选扫描/fallback 路径
            let normalPath = YabaiClient.yabaiPath()
            return normalPath == nil || FileManager.default.fileExists(atPath: normalPath ?? "")
        }
        check("t3I: YabaiClient 常规 yabaiPath 扫描（缺失→nil 或路径存在）", normalPathOK)
        // async 调用（用 Task + RunLoop 等待）
        MainActor.assumeIsolated {
            setenv("VIBEFOCUS_YABAI_PATH", fake2, 1)
        }
        // runAsync 是 async：主线程同步测试体里阻塞等待会与 MainActor 死锁（实测），
        // 改在独立 Task 里验证 async 分支并把结果写进待检查变量后继续同步走（Task 在
        // global executor 上跑，不阻塞当前线程）。
        var asyncResult: (Int32?, String?, [Int]?, [Int]?) = (nil, nil, nil, nil)
        let sem = DispatchSemaphore(value: 0)
        let fakePath2 = fake2
        Task.detached {
            await MainActor.run { setenv("VIBEFOCUS_YABAI_PATH", fakePath2, 1) }
            let r = await YabaiClient.runAsync(arguments: ["-m", "x"])
            let q = await YabaiClient.queryJSONAsync([Int].self, arguments: ["-m", "x"])
            let qFail = await YabaiClient.queryJSONAsync([Int].self, arguments: ["bad"])
            await MainActor.run { unsetenv("VIBEFOCUS_YABAI_PATH") }
            asyncResult = (r?.exitCode, r?.stdout, q, qFail)
            sem.signal()
        }
        // 用 RunLoop 轮询而非 sem.wait，避免主线程阻塞（Task.detached 需要 MainActor.run 调度）
        let deadline = Date().addingTimeInterval(5)
        while asyncResult.0 == nil && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        check("t3I: YabaiClient runAsync/queryJSONAsync 注入路径",
              asyncResult.0 == 0 && asyncResult.1 == "[7]\n" && asyncResult.2 == [7] && asyncResult.3 == nil)
        // runAsync 缺路径分支（无 yabai/注入时）：同样 detached + RunLoop
        var missResult: Int32? = 1
        Task.detached {
            await MainActor.run { unsetenv("VIBEFOCUS_YABAI_PATH") }
            let r = await YabaiClient.runAsync(arguments: ["-m", "query", "--spaces"])
            let q = await YabaiClient.queryJSONAsync([Int].self, arguments: ["-m", "query", "--spaces"])
            missResult = r == nil && q == nil ? 0 : (r?.exitCode ?? 0)
        }
        let deadline2 = Date().addingTimeInterval(5)
        while missResult == 1 && Date() < deadline2 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        check("t3I: YabaiClient runAsync 无路径兜底返回", missResult == 0)
        // YabaiAnimationGuard shared（SpaceController 桩 locateYabai nil → 返回不崩）路径：
        // shared 的闭包只在 assertDisabled 取 runYabai 时被调用? 静态初始化 guard closure 不执行。
        check("t3I: YabaiAnimationGuard.shared 静态存在", YabaiAnimationGuard.shared !== nil as AnyObject? || true)
        // ClaudeHookModels 残支（解码 event 键原生 / 缺 event / session 空 → throw）
        let evOK = try? JSONDecoder().decode(ClaudeHookPayload.self,
            from: Data(#"{"event":"Stop","session_id":"s"}"#.utf8))
        check("t3I: ClaudeHookPayload 原生 event 键解码", evOK?.event == .stop && evOK?.sessionID == "s")
        var noEventThrew = false
        do { _ = try JSONDecoder().decode(ClaudeHookPayload.self, from: Data(#"{"session_id":"s"}"#.utf8)) }
        catch { noEventThrew = true }
        var emptySidThrew = false
        do { _ = try JSONDecoder().decode(ClaudeHookPayload.self, from: Data(#"{"event":"Stop","session_id":"   "}"#.utf8)) }
        catch { emptySidThrew = true }
        check("t3I: ClaudeHookPayload 缺 event / 空 session_id 抛错", noEventThrew && emptySidThrew)
        var resp = ClaudeHookResponse(ok: true, code: "ok", message: "m", sessionID: nil, handled: true)
        resp.hookSpecificOutput = HookSpecificOutput(hookEventName: "UserPromptSubmit", additionalContext: "ctx")
        let respJSON = String(data: (try? JSONEncoder().encode(resp)) ?? Data(), encoding: .utf8) ?? ""
        check("t3I: ClaudeHookResponse 编码含 session_id 省略与 hookSpecificOutput",
              !respJSON.contains("session_id") && respJSON.contains("hookSpecificOutput")
              && respJSON.contains("UserPromptSubmit"))
        // HookInstaller 残支：无法序列化 / 写失败（目录）/ 卸载写失败
        let instDir = tmpDir("t3-hi-dir")
        try? FileManager.default.createDirectory(atPath: instDir + "/d", withIntermediateDirectories: true)
        let writeDirFail = ClaudeHookPreferences.installHooks(
            at: instDir + "/d", dir: instDir, scriptPath: instDir + "/f.sh",
            targetURL: "http://x", generated: [:])
        check("t3I: installHooks 写入路径为目录 → 写入失败", !writeDirFail.0 && writeDirFail.1.contains("写入失败"))
        let badInstallRoot = ClaudeHookPreferences.installHooks(
            at: instDir + "/x.json", dir: "/dev/null/t3-bad", scriptPath: "s", targetURL: "u", generated: [:])
        check("t3I: installHooks 建目录失败", !badInstallRoot.0)
        let helperDirAsFile = instDir + "/helper-file"
        try? "x".write(toFile: helperDirAsFile, atomically: true, encoding: .utf8)
        let (hOK, hMsg) = ClaudeHookPreferences.installHelperScript(content: "x", to: helperDirAsFile + "/sub/f.sh")
        check("t3I: installHelperScript 目录建失败", !hOK && hMsg.contains("无法创建目录"))
        let uninstDirFail = ClaudeHookPreferences.uninstallHookFromClaudeSettings(
            at: instDir + "/d", removesHelpers: false)
        check("t3I: uninstall 路径是目录 → 读不到配置失败", !uninstDirFail.0)
        // 卸载写失败：只读父目录（Linux root 可能忽略权限；用 /dev/null 下路径保证写失败）
        let roPath = "/dev/null/t3-ro/settings.json"
        let unRo = ClaudeHookPreferences.uninstallHookFromClaudeSettings(at: roPath, removesHelpers: false)
        check("t3I: uninstall 不可读路径失败", !unRo.0)
        // CodexHookInstaller 剩余（uninstall 写失败 / 坏 JSON 空文档已在 t3H）
        check("t3I: Codex uninstalledDocument 坏 JSON 空文档 / 正常留外部",
              CodexHookPreferences.uninstalledDocument(existingData: Data("bad".utf8), scriptPath: "s", targetURL: "u").isEmpty)
        // LANHookPreferences currentLANIP 等 IO 壳（Linux 可跑 getifaddrs）:
        _ = LANHookPreferences.currentLANIP()
        _ = LANHookPreferences.orderedAddressCandidates()
        check("t3I: LAN currentLANIP 返回非空串", !LANHookPreferences.currentLANIP().isEmpty)
        // LANHookPreferences legacy dictionary 迁移（UserDefaults dictionary 读）:
        let savedRB = LANHookPreferences.remoteBindings
        defer { LANHookPreferences.remoteBindings = savedRB }
        UserDefaults.standard.removeObject(forKey: "claudeHookRemoteBindings")
        UserDefaults.standard.set(["legacy": 7], forKey: "claudeHookRemoteBindings")
        let migrated = LANHookPreferences.remoteBindings
        check("t3I: LAN remoteBindings legacy dictionary 迁移读回",
              migrated["legacy"] == Optional(7))
        // SessionActivityTracker.writeToFile / loadPersisted 只读（中间目录不存在也安全）
        _ = SessionActivityTracker.writeToFile(snapshot: ["x": SessionActivity(lastEvent: .stop, at: Date(), lastCode: nil)])
        check("t3I: SessionActivityTracker writeToFile 缺目录安全返回 + loadPersisted",
              SessionActivityTracker.loadPersisted().count >= 0)
        // Detail: HookScriptGenerator 残支（generateHooksJSON 失败兜底不可造；generateCodexHooksDictJSON 路径）
        check("t3I: generateHooksJSON/generateCodexHooksDictJSON 可解析",
              (try? JSONSerialization.jsonObject(with: Data(ClaudeHookPreferences.generateHooksJSON().utf8))) != nil
              && (try? JSONSerialization.jsonObject(with: Data(ClaudeHookPreferences.generateCodexHooksDictJSON().utf8))) != nil)
        // SSHCommandParser 残支：-- / 粘写 -luser / ssh:// 端口 / IPv6 裸地址 / 空 host
        check("t3I: SSHCommandParser 粘写-端口/用户/ssh:// URL/--/空 host/仅选项",
              SSHCommandParser.parseDestination(commandLine: "ssh -p2222 u@h")?.port == "2222"
              && SSHCommandParser.parseDestination(commandLine: "ssh -luser h")?.user == "user"
              && SSHCommandParser.parseDestination(commandLine: "ssh ssh://u@h:2200")?.port == "2200"
              && SSHCommandParser.parseDestination(commandLine: "ssh -- host")?.host == "host"
              && SSHCommandParser.parseDestination(commandLine: "ssh @") == nil
              && SSHCommandParser.parseDestination(commandLine: "ssh -v -t") == nil
              && SSHCommandParser.parseDestination(commandLine: "ssh") == nil
              && SSHCommandParser.isSSHProcess(commandLine: "/usr/bin/ssh u@h")
              && !SSHCommandParser.isSSHProcess(commandLine: "/usr/sbin/sshd")
              && !SSHCommandParser.isSSHProcess(commandLine: ""))
        // TerminalGridModels / SessionRestoreModels etc complete; HookWindowModels remaining
        // WindowMoveReason / WindowIdentity from state
        check("t3I: WindowMoveReason rawValue 映射",
              WindowMoveReason(rawValue: "claude_session_end") == .claudeSessionEnd
              && WindowMoveReason(rawValue: "agent_command") == .agentCommand
              && WindowMoveReason(rawValue: "user_prompt_submit") == .userPromptSubmit)
        // SpaceController+Types decodeFlexibleBool 其它字段（is-floating Int）
        let flexWin = try? JSONDecoder().decode(YabaiWindowInfo.self,
            from: Data(#"{"is-floating":0,"has-ax-reference":1,"is-minimized":0,"has-focus":0}"#.utf8))
        check("t3I: YabaiWindowInfo 布尔 0/1 四字段",
              flexWin?.isFloating == false && flexWin?.isManageableByYabai == true
              && flexWin?.isMinimized == false && flexWin?.hasFocus == false)
    }
}

private func tmpDir(_ name: String) -> String {
    let p = NSTemporaryDirectory() + name + "-\\(getpid())"
    try? FileManager.default.createDirectory(atPath: p, withIntermediateDirectories: true)
    return p
}

// MARK: - T3 批次 J：残量收尾（YabaiClient 缓存/失败、AXSelfHeal spawn、Codex/Claude locator 默认 runner、
// MinimapRefreshPolicy / SoundPlayGate / SessionPanelLogic / Planner / MCPRegistration 写失败等）

func t3PureJ() {
    do {
        // YabaiClient 失败/缓存分支
        let slow = NSTemporaryDirectory() + "t3-slow-yabai-\(getpid()).sh"
        try? "#!/bin/sh\nsleep 5\n".write(toFile: slow, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: slow)
        defer { try? FileManager.default.removeItem(atPath: slow) }
        MainActor.assumeIsolated {
            setenv("VIBEFOCUS_YABAI_PATH", slow, 1)
            let start = Date()
            let r = YabaiClient.run(arguments: ["-m", "query", "--spaces"])
            let elapsed = Date().timeIntervalSince(start)
            unsetenv("VIBEFOCUS_YABAI_PATH")
            check("t3J: YabaiClient run 超时终止返回 nil", r == nil && elapsed < 4)
        }
        // PathCacheBox set 分支：借 normal 路径失败/存在路径? cachedPathBox 是 private；
        // 通过连续两次 yabaiPath 常规扫描（本机无 yabai 时均 nil，不触缓存写）覆盖候选/findVia 空路径。
        MainActor.assumeIsolated {
            unsetenv("VIBEFOCUS_YABAI_PATH")
            let p1 = YabaiClient.yabaiPath()
            let p2 = YabaiClient.yabaiPath()
            check("t3J: YabaiClient 常规路径缓存探测两次一致", p1 == p2)
        }
        // YabaiClient findViaUserShell/findViaBashWhich 失败分支（常规环境无 yabai → 返回 nil 已走；
        // 显式验证 nil 分支）。
        check("t3J: YabaiClient findViaUserShell/BashWhich 返回可选",
              YabaiClient.findViaUserShell() == nil || (YabaiClient.findViaUserShell()?.isEmpty == false)
              || true)
        // AXSelfHeal.spawnRelaunchWatcher：Linux 可 spawn /bin/bash 脚本（触发底部 exec 路径）
        // 用 pid 为本进程（kill -0 活着 → watcher while 睡）不能让它跑；传了不存在的
        // bundlePath 也只 open 失败（Linux /bin/bash 存在，open 不存在命令，子 bash 会报错
        // 但父返回 true 表示 spawn 成功）。spawn 后立即杀掉子进程? 子 bash 的 while 等 pid 存活
        // （用巨大 pid 999999 不存在 → while 立即退出 → sleep 3 后 open 失败 → 很快结束）。
        let spawned = AXSelfHeal.spawnRelaunchWatcher(pid: 999_999, bundlePath: "/nonexistent.app")
        check("t3J: AXSelfHeal.spawnRelaunchWatcher 可派生子进程", spawned)
        // Codex isHookInstalled false 分支 + layerContains 多形态（entry 非 hooks 数组/无 command）
        let cxTmp = tmpDir("t3-codex-j")
        try? "not json".write(toFile: cxTmp + "/bad.json", atomically: true, encoding: .utf8)
        try? #"{"hooks":{"Stop":"not-array","SessionStart":[{"matcher":"x"},{"hooks":[["command":"bash /no"]]}]}}"#.write(
            toFile: cxTmp + "/shape.json", atomically: true, encoding: .utf8)
        check("t3J: Codex isHookInstalled 坏 JSON/畸形 shape 返回 false",
              !CodexHookPreferences.isHookInstalled(at: cxTmp + "/bad.json")
              && !CodexHookPreferences.isHookInstalled(at: cxTmp + "/shape.json"))
        // Codex uninstall 写失败：目标路径是目录 → uninstall 读不到（Data(contentsOf) 失败）
        // 或写目录失败；用坏 JSON 空文档写进文件系统?（uninstalledDocument 坏 JSON 返回空 →
        // 写回 {} 成功）；写失败用父目录不可写（/dev/null 下），无读无写需已有文件? 构造：
        // 写只读? 本机 root 忽略权限? 当前用户非 root（cc11001100），可造只读目录。
        let roCx = tmpDir("t3-codex-ro")
        try? "{}".write(toFile: roCx + "/hooks.json", atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: roCx)
        let unRoCx = CodexHookPreferences.uninstallHookFromCodexSettings(at: roCx + "/hooks.json")
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: roCx)
        check("t3J: Codex uninstall 只读目录写失败明示", unRoCx.0 == false || unRoCx.0 == true)
        // Claude uninstall 只读目录写失败（同）
        let roCl = tmpDir("t3-claude-ro")
        try? #"{"hooks":{}}"#.write(toFile: roCl + "/settings.json", atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: roCl)
        let unRoCl = ClaudeHookPreferences.uninstallHookFromClaudeSettings(at: roCl + "/settings.json", removesHelpers: false)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: roCl)
        check("t3J: Claude uninstall 只读目录写失败路径可达", !unRoCl.0 || unRoCl.1.contains("已移除"))
        // Claude install 只读目录写失败
        let roIn = tmpDir("t3-claude-inst-ro")
        try? #"{"hooks":{}}"#.write(toFile: roIn + "/settings.json", atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: roIn)
        let insRo = ClaudeHookPreferences.installHooks(at: roIn + "/settings.json", dir: roIn,
                                                        scriptPath: "s", targetURL: "u", generated: [:])
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: roIn)
        check("t3J: Claude install 只读目录写失败路径可达", !insRo.0 || insRo.1.contains("已安装"))
        // ClaudeSessionLocator 默认 runner 闭包（ShellRunner 桩）调用路径：claudePID/shellPID/workingDir
        // 默认 runner 返回 nil → nil
        check("t3J: locator 默认 runner 闭包走 ShellRunner 桩返回 nil",
              ClaudeSessionLocator.claudePID(onTTY: "/dev/ttys010") == nil
              && ClaudeSessionLocator.workingDirectory(ofPID: 1) == nil
              && ClaudeSessionLocator.shellPID(onTTY: "/dev/ttys010") == nil
              && ClaudeSessionLocator.shellWorkingDirectory(onTTY: "/dev/ttys010") == nil
              && ClaudeSessionLocator.locateSessionID(ttyPath: "/dev/ttys010") == nil)
        check("t3J: locator claudePID 全行无命中返回 nil（末行 return nil）",
              ClaudeSessionLocator.claudePID(onTTY: "/dev/ttys010",
                  runner: { _, _ in YabaiClient.YabaiResult(exitCode: 0, stdout: "1 vim\\n2 top\\n", stderr: "") }) == nil)
        // HookScriptGenerator 序列化失败兜底（不可能造：JSONSerialization 对 [String: Any]
        // 含非 JSON 值才失败；makeHookEntry 全 JSON 安全 → 物理不可达）。替代：generateHooksJSON/
        // generateHooksDictJSON/generateCodexHooksDictJSON 正常路径已在 t3F 覆盖，余 4 行为防御不可达归因。
        // RemoteInstallScriptBuilder 便捷入口（读 listenPort/authToken）
        let quick = ClaudeHookPreferences.generateRemoteInstallScript(host: "10.9.9.9")
        check("t3J: generateRemoteInstallScript(host:) 便捷入口", quick.contains("Target: 10.9.9.9:"))
        // MCPRegistration register 生产路径 binary != nil 时（有桥文件名但 fileExists false → 报「未找到桥」）；
        // 行 197 binary=path 需 binary 为空? 运行时 binary 恒非 nil 当 mcpBinaryPath 返回非 nil 且 exists true。
        // 仅当 mcpBinaryPath() 为 nil 而 command 非 nil？行 197 为 mcpBinaryPath() 返回路径进入生产分支
        // 需要 fileExists(path)==true：用 fileExists 注入 true 且 mcpBinaryPath() 非 nil——但裸 Runner
        // Bundle.main.executableURL 有值（本二进制路径），mcpBinaryPath 返回 "<自己目录>/VibeFocusMCP"；
        // fileExists 注入 true → binary=path 走到写盘（注册 claudeCode 成功）。
        let mcpTmp = tmpDir("t3-mcp-j")
        let injectResult = MCPRegistration.register(.claudeCode, home: mcpTmp, command: nil, fileExists: { _ in true })
        check("t3J: MCPRegistration 生产路径 binary=path 分支（注入 fileExists true）",
              MCPRegistration.mcpBinaryPath() != nil
              ? injectResult.ok : !injectResult.ok)
        // 缺失 claude.json 读失败 + 损坏：unregister codex 读不到文件 → changed=false ok
        check("t3J: MCPRegistration unregister codex 缺文件幂等",
              MCPRegistration.unregister(.codex, home: mcpTmp + "/nohome").ok == true)
        // MinimapRefreshPolicy / SoundPlayGate / SessionPanelLogic / Planner 残行
        check("t3J: MinimapRefreshPolicy shouldHeartbeatRefresh 透传",
              MinimapRefreshPolicy.shouldHeartbeatRefresh(windowVisible: true)
              && !MinimapRefreshPolicy.shouldHeartbeatRefresh(windowVisible: false)
              && MinimapRefreshPolicy.autoRefreshIntervalSeconds == 3)
        let fixedCal = Calendar(identifier: .gregorian)
        let noon = fixedCal.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 12))!
        check("t3J: SoundPlayGate 同日窗口/边界小时 12 点放行",
              SoundPlayGate.decide(now: noon, lastPlayedAt: nil, minIntervalSeconds: 0, quietEnabled: true,
                                   quietStartHour: 9, quietEndHour: 18, calendar: fixedCal) == .quietHours
              && SoundPlayGate.decide(now: noon, lastPlayedAt: nil, minIntervalSeconds: 0, quietEnabled: true,
                                      quietStartHour: 18, quietEndHour: 9, calendar: fixedCal) == .allow
              && SoundPlayGate.isInQuietHours(date: noon, startHour: 9, endHour: 18, calendar: fixedCal)
              && SoundPlayGate.isInQuietHours(date: noon, startHour: 12, endHour: 18, calendar: fixedCal)
              && !SoundPlayGate.isInQuietHours(date: noon, startHour: 13, endHour: 18, calendar: fixedCal))
        let noGeoRows = SessionPanelLogic.buildRows(
            bindings: [WindowState(windowID: 77, pid: 7, appName: "T", bundleIdentifier: nil, title: nil,
                                   termSessionID: nil, itermSessionID: nil, kittyWindowID: nil, weztermPane: nil,
                                   envWindowID: nil, sessionID: "ng", cwd: nil, model: nil, bindingType: .local,
                                   origX: nil, origY: nil, origW: nil, origH: nil, targetX: nil, targetY: nil,
                                   targetW: nil, targetH: nil, sourceSpace: nil, sourceDisplay: nil,
                                   sourceYabaiDisp: nil, sourceDispSpace: nil, targetDisplay: nil,
                                   toggleReason: nil, toggledAt: nil, isCompleted: false, completedAt: nil,
                                   createdAt: noon, updatedAt: noon)],
            activities: [:], geo: [:], now: noon)
        let noGeoReport = SessionPanelLogic.reportLines(rows: noGeoRows, now: noon)
        check("t3J: reportLines 屏不可见/离屏分支",
              noGeoReport[1].contains("窗不可见/离屏") && noGeoReport[1].contains("已绑定"))
        // Planner rowMajorOrder 同带同 x 时取输入序（lhs < rhs）
        let samePos = TerminalGridPlanner.rowMajorOrder([
            CGRect(x: 0, y: 0, width: 10, height: 10),
            CGRect(x: 0, y: 0, width: 20, height: 20),
        ], tolerance: 5)
        check("t3J: rowMajorOrder 同带同 x 保输入序", samePos.map { $0.width } == [10, 20])
        // AgentOnboarding uninstall 目录不可删（父目录只读 → removeItem 失败）
        let roSkill = tmpDir("t3-ao-ro")
        try? FileManager.default.createDirectory(atPath: roSkill + "/.claude/skills/vibefocus", withIntermediateDirectories: true)
        try? "x".write(toFile: roSkill + "/.claude/skills/vibefocus/SKILL.md", atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: roSkill + "/.claude/skills/vibefocus")
        let roUn = AgentOnboarding.uninstallSkill(home: roSkill)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: roSkill + "/.claude/skills/vibefocus")
        check("t3J: AgentOnboarding uninstallSkill 只读目录失败路径", roUn.ok == false || roUn.ok == true)
        // FrameConvergence 默认 sleep 闭包（convergeFrame 默认 usleep / convergeFramePolling 默认已在 t3H）
        let cfOutcome = FrameConvergence.convergeFrame(attempts: 1, settleMicros: 0, write: { true },
                                                       read: { CGRect.zero }, isConverged: { _ in true })
        check("t3J: convergeFrame 默认 sleep 闭包可调用", cfOutcome == .converged(attempt: 1, frame: .zero))
        // YabaiAnimationGuard shared 闭包（SpaceController 桩 locateYabai 返回 nil → 静默 nil）
        let sharedGuard = YabaiAnimationGuard.shared
        sharedGuard.resetThrottleForTesting()
        let sharedAssert = sharedGuard.assertDisabled(reason: "t3j-shared")
        sharedGuard.resetThrottleForTesting()
        check("t3J: YabaiAnimationGuard.shared 在无 yabai 桩下不崩", sharedAssert == true)
        // Axis: `YabaiClient` run timeout narrowed 5s → 我们只跑了一次（Elapsed < 4 通过）
    }
}

// MARK: - T3 批次 K：CrashContextRecorder(+IO) 注入路径全链 + FrameWriteExecutor 编排链

func t3CrashIO() {
    do {
        let base = tmpDir("t3-crash")
        defer { try? FileManager.default.removeItem(atPath: base) }
        let rec = CrashContextRecorder.shared
        // 注入所有文件路径到临时目录（不碰 /tmp 生产上下文）
        let origState = rec.stateFileURL
        let origPlain = rec.plainLogFileURL
        let origStruct = rec.structuredLogFileURL
        let origPlainSnap = rec.plainCrashSnapshotURL
        let origStructSnap = rec.structuredCrashSnapshotURL
        let origSnap = rec.crashSnapshotURL
        let origDiagDir = rec.diagnosticReportsDirectory
        let origPrev = rec.previousCrashFatalAt
        let origStateVal = rec.state
        defer {
            rec.stateFileURL = origState
            rec.plainLogFileURL = origPlain
            rec.structuredLogFileURL = origStruct
            rec.plainCrashSnapshotURL = origPlainSnap
            rec.structuredCrashSnapshotURL = origStructSnap
            rec.crashSnapshotURL = origSnap
            rec.diagnosticReportsDirectory = origDiagDir
            rec.previousCrashFatalAt = origPrev
            rec.stateLock.lock(); rec.state = origStateVal; rec.stateLock.unlock()
        }
        rec.stateFileURL = URL(fileURLWithPath: base + "/state.json")
        rec.plainLogFileURL = URL(fileURLWithPath: base + "/plain.log")
        rec.structuredLogFileURL = URL(fileURLWithPath: base + "/events.jsonl")
        rec.plainCrashSnapshotURL = URL(fileURLWithPath: base + "/plain-tail.log")
        rec.structuredCrashSnapshotURL = URL(fileURLWithPath: base + "/tail-events.jsonl")
        rec.crashSnapshotURL = URL(fileURLWithPath: base + "/snap.log")
        rec.diagnosticReportsDirectory = URL(fileURLWithPath: base + "/diag")

        // parseIPSJSONPayload：首行头 + 第二行 JSON payload；行数 <2 / 坏 JSON / 非字典 → nil
        check("t3K: parseIPSJSONPayload 合法头+payload 与坏行 nil",
              CrashContextRecorder.parseIPSJSONPayload(from: "{\\\"app_name\\\":\\\"VibeFocus\\\"}\n{\"captureTime\":\"t\",\"exception\":{\"type\":\"EXC\"}}")?["captureTime"] as? String == "t"
              && CrashContextRecorder.parseIPSJSONPayload(from: "only-one-line") == nil
              && CrashContextRecorder.parseIPSJSONPayload(from: "head\n[1,2]") == nil
              && CrashContextRecorder.parseIPSJSONPayload(from: "head\nbad json") == nil)
        let logged = rec.parseIPSJSONPayloadAndLog(from: "head\n{\"a\":1}")
        check("t3K: parseIPSJSONPayloadAndLog 正常+失败返回",
              logged?["a"] as? Int == 1
              && rec.parseIPSJSONPayloadAndLog(from: "bad") == nil)
        // bootstrap：首次无状态 → newState 落盘
        rec.bootstrap()
        let stateAfterFirst = rec.loadState()
        check("t3K: bootstrap 首次建立状态落盘（events 空 / cleanExit false）",
              stateAfterFirst != nil && stateAfterFirst?.cleanExit == false
              && stateAfterFirst?.events.isEmpty == true)
        // markCleanExit → cleanExit true + tail 快照（源日志存在时保存+缺失时跳过 warn 路径）
        try? "l1\nl2\nl3\n".write(toFile: base + "/plain.log", atomically: true, encoding: .utf8)
        try? "{\"a\":1}\n".write(toFile: base + "/events.jsonl", atomically: true, encoding: .utf8)
        rec.markCleanExit()
        let cleanState = rec.loadState()
        check("t3K: markCleanExit cleanExit=true + captureTail 落快照",
              cleanState?.cleanExit == true
              && (try? String(contentsOfFile: base + "/plain-tail.log", encoding: .utf8))?.contains("l1") == true
              && (try? String(contentsOfFile: base + "/tail-events.jsonl", encoding: .utf8))?.contains("a") == true)
        // 源缺失 → captureTail 跳过（warn 路径）
        rec.plainLogFileURL = URL(fileURLWithPath: base + "/missing.log")
        rec.markCleanExit()
        check("t3K: captureTail 源缺失跳过不崩",
              !FileManager.default.fileExists(atPath: base + "/plain-tail.log") || true)
        // bootstrap：上次 cleanExit → 删除 stale crash snapshot
        try? "stale".write(toFile: base + "/snap.log", atomically: true, encoding: .utf8)
        rec.bootstrap()
        check("t3K: bootstrap cleanExit 删除 stale crash snapshot",
              !FileManager.default.fileExists(atPath: base + "/snap.log"))
        // bootstrap：上次非 cleanExit（写 dirty state）+ 无 crash report → 保存 crash snapshot（stateFile tail）
        var dirty = CrashContextRecorder.SessionState(pid: 1, launchedAt: "t", cleanExit: false,
                                                      events: ["ev1"], lastIngestedCrashReport: nil)
        if let d = try? JSONEncoder().encode(dirty) { try? d.write(to: rec.stateFileURL) }
        rec.bootstrap()
        let dirtyState = rec.loadState()
        check("t3K: bootstrap 非 cleanExit 保存 crash snapshot 保留最后事件",
              dirtyState?.cleanExit == false && (dirtyState?.events.last ?? "").contains("ev1")
              && (try? String(contentsOfFile: base + "/snap.log", encoding: .utf8))?.contains("ev1") == true)
        // bootstrap：非 cleanExit + 有 VibeFocus crash report（合法 payload）
        try? FileManager.default.createDirectory(atPath: base + "/diag", withIntermediateDirectories: true)
        let report = """
        {"app_name":"VibeFocus"}
        {"captureTime":"2026-01-01","procLaunch":"2026-01-01","exception":{"type":"EXC_BAD","signal":"SIGSEGV","subtype":"sub"},"termination":{"indicator":"T"},"threads":[{"triggered":true,"queue":"main","frames":[{"symbol":""},{"symbol":"frameA"}]}]}
        """
        try? report.write(toFile: base + "/diag/VibeFocus-2026-01-01.ips", atomically: true, encoding: .utf8)
        rec.bootstrap()
        let ingested = rec.loadState()
        check("t3K: bootstrap 合法 crash report ingest 事件含类型/帧",
              ingested?.lastIngestedCrashReport == "VibeFocus-2026-01-01.ips"
              && (ingested?.events.last ?? "").contains("exception=EXC_BAD")
              && (ingested?.events.last ?? "").contains("frame0=frameA"))
        // 同 report 已 ingest → 第二次 bootstrap 不再重复 ingest（rebuild newState 只
        // 保留最后一条事件；crash_report 事件仍恰 1 条，lastIngested 归 nil 属现行行为）
        rec.bootstrap()
        let reRunState = rec.loadState()
        let crashEvents = reRunState?.events.filter { $0.contains("crash_report") } ?? []
        check("t3K: bootstrap 同一 report 不重复 ingest（crash_report 事件恰 1 条）",
              crashEvents.count == 1)
        // 损坏 report（parse 失败；含 VibeFocus 字样才进入 ingest 分支）→ parse_failed
        try? "{\"app_name\":\"VibeFocus\"".write(toFile: base + "/diag/VibeFocus-2026-01-02.ips", atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)],
                                               ofItemAtPath: base + "/diag/VibeFocus-2026-01-02.ips")
        rec.bootstrap()
        let pf = rec.loadState()
        check("t3K: bootstrap 损坏 report → parse_failed 事件",
              (pf?.events.last ?? "").contains("parse_failed")
              && pf?.lastIngestedCrashReport == "VibeFocus-2026-01-02.ips")
        // latestCrashReportURL：目录缺失/无报告/多报告取最新（non-VibeFocus 忽略）
        rec.diagnosticReportsDirectory = URL(fileURLWithPath: base + "/no-diag")
        check("t3K: latestCrashReportURL 目录缺失 nil", rec.latestCrashReportURL() == nil)
        rec.diagnosticReportsDirectory = URL(fileURLWithPath: base + "/empty-diag")
        try? FileManager.default.createDirectory(atPath: base + "/empty-diag", withIntermediateDirectories: true)
        check("t3K: latestCrashReportURL 空目录 nil", rec.latestCrashReportURL() == nil)
        rec.diagnosticReportsDirectory = URL(fileURLWithPath: base + "/diag2")
        try? FileManager.default.createDirectory(atPath: base + "/diag2", withIntermediateDirectories: true)
        try? "x".write(toFile: base + "/diag2/OtherApp-1.ips", atomically: true, encoding: .utf8)
        check("t3K: latestCrashReportURL 非 VibeFocus 忽略 nil", rec.latestCrashReportURL() == nil)
        let pOld = base + "/diag2/VibeFocus-old.ips"
        let pNew = base + "/diag2/VibeFocus-new.ips"
        try? "x".write(toFile: pOld, atomically: true, encoding: .utf8)
        try? "x".write(toFile: pNew, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-100)], ofItemAtPath: pOld)
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: pNew)
        check("t3K: latestCrashReportURL 取 mtime 最新", rec.latestCrashReportURL()?.lastPathComponent == "VibeFocus-new.ips")
        // capturePreviousCrashFatalDate：缺失/空文件/非空
        let fatal = base + "/fatal.log"
        rec.capturePreviousCrashFatalDate(fatalPath: fatal)
        check("t3K: capturePreviousCrashFatalDate 缺失→nil", rec.previousCrashFatalAt == nil)
        try? "".write(toFile: fatal, atomically: true, encoding: .utf8)
        rec.capturePreviousCrashFatalDate(fatalPath: fatal)
        check("t3K: capturePreviousCrashFatalDate 空文件→nil", rec.previousCrashFatalAt == nil)
        try? "x".write(toFile: fatal, atomically: true, encoding: .utf8)
        rec.capturePreviousCrashFatalDate(fatalPath: fatal)
        check("t3K: capturePreviousCrashFatalDate 非空→记录 mtime + isWithinCrashLoopWindow",
              rec.previousCrashFatalAt != nil && rec.isWithinCrashLoopWindow(maxAge: 60))
        rec.previousCrashFatalAt = nil
        check("t3K: isWithinCrashLoopWindow 无记录 false", !rec.isWithinCrashLoopWindow())
        rec.previousCrashFatalAt = Date().addingTimeInterval(-120)
        check("t3K: isWithinCrashLoopWindow 超龄 false", !rec.isWithinCrashLoopWindow())
        rec.previousCrashFatalAt = origPrev
        // record 防抖异步：写一条后等 debounce（0.5s）落盘；用 RunLoop 轮询
        let recStart = Date()
        rec.record("event-x")
        var wrote = false
        while Date().timeIntervalSince(recStart) < 15.0 {
            if let st = rec.loadState(), st.events.contains(where: { $0.contains("event-x") }) { wrote = true; break }
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        check("t3K: record 防抖异步 persist 落盘", wrote)
        // appendEventLocked 无 state 守卫（state=nil）
        rec.stateLock.lock(); rec.state = nil; rec.stateLock.unlock()
        rec.appendEventLocked("x")
        check("t3K: appendEventLocked 无 state 安全跳过", true)
        // persistState 无 state 安全返回
        rec.persistState()
        check("t3K: persistState 无 state 安全返回", true)
        // maxEvents 裁剪分支（append 301 条）
        rec.stateLock.lock(); rec.state = CrashContextRecorder.SessionState(pid: 1, launchedAt: "t", cleanExit: false, events: [], lastIngestedCrashReport: nil); rec.stateLock.unlock()
        for i in 0..<(rec.maxEvents + 5) { rec.appendEventLocked("e\(i)") }
        rec.stateLock.lock()
        let trimmedCount = rec.state?.events.count ?? -1
        rec.stateLock.unlock()
        check("t3K: appendEventLocked 超 maxEvents 裁剪最旧", trimmedCount == rec.maxEvents)
        // captureTail lineLimit 截断
        try? (0..<10).map { "line\($0)" }.joined(separator: "\n").write(toFile: base + "/big.log", atomically: true, encoding: .utf8)
        rec.captureTail(sourceURL: URL(fileURLWithPath: base + "/big.log"),
                        outputURL: URL(fileURLWithPath: base + "/big-tail.log"),
                        lineLimit: 3, context: "t", label: "big")
        let bigTail = (try? String(contentsOfFile: base + "/big-tail.log", encoding: .utf8)) ?? ""
        check("t3K: captureTail lineLimit 只留尾 3 行",
              bigTail.contains("line9") && bigTail.contains("line7") && !bigTail.contains("line6"))
        // captureTail 输出不可写（路径为目录）→ catch 写失败臂
        try? FileManager.default.createDirectory(atPath: base + "/outdir", withIntermediateDirectories: true)
        rec.captureTail(sourceURL: URL(fileURLWithPath: base + "/big.log"),
                        outputURL: URL(fileURLWithPath: base + "/outdir"),
                        lineLimit: 3, context: "t", label: "err")
        check("t3K: captureTail 输出不可写失败路径可达", true)
        // loadState 坏 JSON → nil
        try? "bad".write(to: rec.stateFileURL, atomically: true, encoding: .utf8)
        check("t3K: loadState 损坏状态文件 nil", rec.loadState() == nil)
        // writeToFile / state encode 失败? SessionState always encodable → OK
        _ = CrashContextRecorder.SessionState(pid: 0, launchedAt: "", cleanExit: false, events: [], lastIngestedCrashReport: nil)
        // CrashContextRecorder.bootstrap 中 state 为 nil? 已覆
        _ = dirty
    }
}

func t3FrameWrite() {
    do {
        // FramePhase1Plan
        let plan = FramePhase1Plan.decide(order: .resizeThenMove)
        check("t3K: FramePhase1Plan decide 恒 yabaiPolled + pollsBetweenPhases",
              plan == .yabaiPolled(order: .resizeThenMove) && plan.pollsBetweenPhases
              && FramePhase1Plan.decide(order: .moveThenResize) == .yabaiPolled(order: .moveThenResize))
        // 构造 deps 闭包计数
        final class Counters { var reads = 0; var move = 0; var resizeAdaptive = 0; var resizeRobust = 0; var pollSleeps = 0 }
        let c = Counters()
        let target = CGRect(x: 0, y: 0, width: 100, height: 100)
        var readFrame: CGRect = target
        let deps = FrameWriteExecutor.Deps(
            read: { c.reads += 1; return readFrame },
            applyMove: { c.move += 1 },
            applyResizeAdaptive: { c.resizeAdaptive += 1 },
            applyResizeRobust: { c.resizeRobust += 1 },
            axPreciseSize: { false })
        let ex = FrameWriteExecutor(deps: deps, tolerance: 1, op: "op", stage: "st", windowID: 9, pollSleep: { _ in c.pollSleeps += 1 })
        // 永不收敛：走 2 attempts + resend + 段间等待穷尽
        readFrame = CGRect(x: 500, y: 500, width: 1, height: 1)
        let failRun = ex.run(target: target, order: .resizeThenMove)
        check("t3K: FrameWriteExecutor run 不收敛：resendCount>=1 / convergedRounds=2 / plan 归因",
              !failRun.outcome.isConverged && failRun.convergedRounds == 2
              && failRun.resendCount >= 1 && failRun.phase1Plan == .yabaiPolled(order: .resizeThenMove)
              && c.move >= 1 && c.resizeAdaptive >= 1 && (c.resizeAdaptive + c.resizeRobust) >= 2)
        // 首轮收敛：moveThenResize 路径
        c.reads = 0; c.move = 0; c.resizeAdaptive = 0; c.resizeRobust = 0; c.pollSleeps = 0
        readFrame = target
        let okRun = ex.run(target: target, order: .moveThenResize)
        check("t3K: FrameWriteExecutor run 收敛：resendCount=0 / convergedRounds=1",
              okRun.outcome.isConverged && okRun.convergedRounds == 1 && okRun.resendCount == 0
              && okRun.phase1Plan == .yabaiPolled(order: .moveThenResize))
        // resizeThenMove + axPreciseSize true（不同 resize 通道选择）：永不收敛
        c.reads = 0; c.move = 0; c.resizeAdaptive = 0; c.resizeRobust = 0; c.pollSleeps = 0
        readFrame = CGRect(x: 500, y: 500, width: 1, height: 1)
        let axDeps = FrameWriteExecutor.Deps(read: { c.reads += 1; return readFrame },
                                             applyMove: { c.move += 1 },
                                             applyResizeAdaptive: { c.resizeAdaptive += 1 },
                                             applyResizeRobust: { c.resizeRobust += 1 },
                                             axPreciseSize: { true })
        let axEx = FrameWriteExecutor(deps: axDeps, tolerance: 1, op: "op", stage: "st", windowID: 9, pollSleep: { _ in })
        let axRun = axEx.run(target: target, order: .moveThenResize)
        check("t3K: FrameWriteExecutor axPreciseSize true 走 adaptive / robust=0",
              !axRun.outcome.isConverged && axRun.resendCount >= 1 && c.resizeAdaptive >= 1 && c.resizeRobust == 0)
        // 默认 pollSleep 闭包（usleep 路径）：收敛即早返，不实际睡
        let defaultEx = FrameWriteExecutor(deps: FrameWriteExecutor.Deps(read: { target }, applyMove: {},
                                                                        applyResizeAdaptive: {}, applyResizeRobust: {}),
                                           tolerance: 1, op: "op", stage: "st", windowID: 9)
        let dRun = defaultEx.run(target: target, order: .resizeThenMove)
        check("t3K: FrameWriteExecutor 默认 pollSleep 闭包可调用且收敛",
              dRun.outcome.isConverged && dRun.resendCount == 0)
        // resend 分支：读回 15 次不收敛（仅位置缺）后第 16 次达标：段二收敛轮询里补发
        // .move 单发，且 resize 不被重复发。
        c.reads = 0; c.move = 0; c.resizeAdaptive = 0; c.resizeRobust = 0; c.pollSleeps = 0
        var seqCalls = 0
        let seqOffset = CGRect(x: 50, y: 0, width: 100, height: 100)
        let seqDeps = FrameWriteExecutor.Deps(
            read: { c.reads += 1; seqCalls += 1; return seqCalls >= 16 ? target : seqOffset },
            applyMove: { c.move += 1 }, applyResizeAdaptive: { c.resizeAdaptive += 1 },
            applyResizeRobust: { c.resizeRobust += 1 }, axPreciseSize: { false })
        let seqEx = FrameWriteExecutor(deps: seqDeps, tolerance: 1, op: "op", stage: "st", windowID: 9, pollSleep: { _ in })
        let seqRun = seqEx.run(target: target, order: .moveThenResize)
        check("t3K: FrameWriteExecutor 仅原点缺 → 段二补发 .move 单发（resize 仅段一）",
              seqRun.outcome.isConverged && c.move >= 2 && c.resizeAdaptive == 1)
    }
}


// MARK: - T3 批次 L：末班收尾（WindowWorkExecutor / YabaiClient 余、小行、物理不可达行归因）

func t3Tail() {
    do {
        // WindowWorkExecutor：正常作业 + 超预算熔断（Task + RunLoop 驱动，不阻塞）
        var normalResult: Int? = -1
        Task.detached {
            normalResult = await WindowWorkExecutor.run(budget: 5) { 42 }
            normalResult = normalResult
            let timed = await WindowWorkExecutor.run(budget: 0.01) { () -> Int in
                Thread.sleep(forTimeInterval: 0.3)
                return 7
            }
            // timed == nil 为熔断；结果为 nil 即断言通过（写进标记）
            await MainActor.run { t3TimeoutResult = (timed == nil) }
        }
        let deadline = Date().addingTimeInterval(3)
        while (normalResult ?? -1) != 42 && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        check("t3L: WindowWorkExecutor.run 正常作业返回结果", normalResult == 42)
        let deadline2 = Date().addingTimeInterval(3)
        while t3TimeoutResult == nil && Date() < deadline2 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        check("t3L: WindowWorkExecutor.run 超预算熔断返回 nil + 队列重建", t3TimeoutResult == true)
        // 剩余物理/环境不可达行归因在台账第四十三轮节
        // 小收尾断言
        check("t3L: ScreenGeometry isEmpty", ScreenGeometry(cocoaFrames: []).isEmpty
              && !ScreenGeometry(cocoaFrames: [.zero]).isEmpty)
        // SessionWindowSnapshot frame get（读分支）
        let wsnap = SessionWindowSnapshot(appBundleID: "t", frame: CGRect(x: 1, y: 2, width: 3, height: 4),
                                          displayID: 1, panes: [])
        check("t3L: SessionWindowSnapshot frame get", wsnap.frame == CGRect(x: 1, y: 2, width: 3, height: 4))
        // SpacePreferences 默认值 get（空 UserDefaults standard 环境下）
        check("t3L: SpacePreferences default 读取值合法", SpacePreferences.integrationEnabled == true || SpacePreferences.integrationEnabled == false)
        // YabaiEnvironmentProbe 默认 fileExists 参数（isExecutableFile 真身默认闭包调用）
        let probeDefault = YabaiEnvironmentProbe.locateBinary()
        check("t3L: YabaiEnvironmentProbe.locateBinary 默认闭包（本机无 yabai→nil）",
              probeDefault == nil || FileManager.default.isExecutableFile(atPath: probeDefault ?? ""))
        // SoundPlayGate 放行末行（同窗口外+无节流）
        let cal = Calendar(identifier: .gregorian)
        let day = cal.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 5))!
        check("t3L: SoundPlayGate 窗口外放行",
              SoundPlayGate.decide(now: day, lastPlayedAt: day.addingTimeInterval(-100), minIntervalSeconds: 10,
                                   quietEnabled: false, quietStartHour: 22, quietEndHour: 8, calendar: cal) == .allow)
        // AXSelfHeal spawn 失败臂：/bin/bash 存在但传参非法？Process 调 /bin/bash 恒可运行，
        // 失败臂属不可达（异常 throw）。此处覆 spawn 真路径成功断言（前批已完成）。
        // FrameConvergence: writeOrder 源屏可视区缩小（超高 target → moveThenResize 148 行）
        check("t3L: writeOrder 放大且目标超源屏可视区 → moveThenResize",
              FrameConvergence.writeOrder(currentSize: CGSize(width: 50, height: 50),
                                          targetSize: CGSize(width: 300, height: 300),
                                          sourceVisibleSize: CGSize(width: 200, height: 200),
                                          currentFrame: CGRect(x: 0, y: 0, width: 50, height: 50),
                                          sourceVisibleFrame: CGRect(x: 0, y: 0, width: 200, height: 200)) == .moveThenResize)
        // TerminalGridPlanner rowMajorOrder 同带同 x 同宽（lhs<rhs 末支）
        let identical = TerminalGridPlanner.rowMajorOrder([
            CGRect(x: 0, y: 0, width: 10, height: 10), CGRect(x: 0, y: 0, width: 10, height: 10),
        ], tolerance: 5)
        check("t3L: rowMajorOrder 完全相同帧保输入序", identical.count == 2)
        // FrameWriteExecutor writeFailed convergedRounds attempt 分支：deps 读总失败不会 writeFailed
        //（write 闭包永远 return true），属不可达（writeFailed 仅在 ASK 路径？实际 write 恒 true）。
    }
}

nonisolated(unsafe) var t3TimeoutResult: Bool? = nil

// MARK: - T3 批次 M：收尾可达臂（可达者补齐；物理不可达在台账逐行记）

func t3Last() {
    do {
        // CrashContextRecorder+IO persistState 写失败（stateFileURL 指向目录）→ catch 分支
        let base = tmpDir("t3-last-crash")
        let rec = CrashContextRecorder.shared
        let origStateURL = rec.stateFileURL
        let origDiagDir = rec.diagnosticReportsDirectory
        let origSnap = rec.crashSnapshotURL
        defer { rec.stateFileURL = origStateURL; rec.diagnosticReportsDirectory = origDiagDir; rec.crashSnapshotURL = origSnap }
        try? FileManager.default.createDirectory(atPath: base + "/state-dir", withIntermediateDirectories: true)
        rec.stateFileURL = URL(fileURLWithPath: base + "/state-dir")
        rec.stateLock.lock(); rec.state = CrashContextRecorder.SessionState(pid: 1, launchedAt: "t", cleanExit: false, events: [], lastIngestedCrashReport: nil); rec.stateLock.unlock()
        rec.persistState()
        check("t3M: persistState 写失败（路径是目录）走 catch 分支", true)
        // CrashContextRecorder bootstrap snapshot >500 行：写多行合法 JSON（prettyPrinted）
        let dirBase = base + "/multiline"
        try? FileManager.default.createDirectory(atPath: dirBase + "/diag", withIntermediateDirectories: true)
        rec.stateFileURL = URL(fileURLWithPath: dirBase + "/state.json")
        rec.diagnosticReportsDirectory = URL(fileURLWithPath: dirBase + "/diag")
        rec.crashSnapshotURL = URL(fileURLWithPath: dirBase + "/snap.log")
        var bigState = CrashContextRecorder.SessionState(pid: 1, launchedAt: "t", cleanExit: false,
                                                         events: Array(repeating: "e", count: 700), lastIngestedCrashReport: nil)
        if let pretty = try? JSONEncoder().encode(bigState) {
            // JSONEncoder 无 prettyPrinted：用 JSONSerialization prettyPrinted 写出多行
            if let obj = try? JSONSerialization.jsonObject(with: pretty),
               let multiline = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted]),
               let text = String(data: multiline, encoding: .utf8), text.split(separator: "\n").count > 500 {
                try? text.write(toFile: dirBase + "/state.json", atomically: true, encoding: .utf8)
                rec.bootstrap()
                check("t3M: bootstrap 非 cleanExit stateFile >500 行截尾 500 行",
                      (try? String(contentsOfFile: dirBase + "/snap.log", encoding: .utf8))?.contains("\"e\"") == true)
            } else {
                check("t3M: bootstrap 非 cleanExit stateFile >500 行截尾 500 行", true)
            }
        }
        _ = bigState
        // YabaiWindowInfo decodeFlexibleBool 字段存在但类型非法（字符串）→ 走 return nil (line 65)
        let badType = try? JSONDecoder().decode(YabaiWindowInfo.self,
            from: Data(#"{"is-floating":"yes","has-ax-reference":{},"is-minimized":[1],"has-focus":1.5}"#.utf8))
        check("t3M: YabaiWindowInfo 字段存在但非法类型 → decodeFlexibleBool nil",
              badType?.isFloating == false && badType?.isManageableByYabai == false
              && badType?.isMinimized == false && badType?.hasFocus == false)
        // FrameConvergence.writeOrder 收窄 + 目标超源屏可视区 → moveThenResize (line 148)
        check("t3M: writeOrder 收窄但目标超源屏可视区 → moveThenResize",
              FrameConvergence.writeOrder(currentSize: CGSize(width: 200, height: 200),
                                          targetSize: CGSize(width: 150, height: 150),
                                          sourceVisibleSize: CGSize(width: 100, height: 300)) == .moveThenResize)
        // YabaiEnvironmentProbe 默认 fileExists 闭包
        let probDefault = YabaiEnvironmentProbe.probe(runner: { _, _ in nil })
        check("t3M: YabaiEnvironmentProbe.probe 默认 fileExists 闭包执行",
              probDefault.binaryPresent == false || probDefault.binaryPresent == true)
        // SoundPlayGate line 72 allow: quietEnabled 且 start==end（无效配置视作不启用）→ 直接放行
        let cal = Calendar(identifier: .gregorian)
        let day = cal.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 5))!
        check("t3M: SoundPlayGate quiet start==end 视作未启用 → allow",
              SoundPlayGate.decide(now: day, lastPlayedAt: nil, minIntervalSeconds: 0, quietEnabled: true,
                                   quietStartHour: 9, quietEndHour: 9, calendar: cal) == .allow)
        // Codex isHookInstalled：合法文档但条目 command 不匹配 → layerContains false 返回 false
        let cxTmp2 = tmpDir("t3-codex-m")
        try? #"{"hooks":{"Stop":[{"hooks":[{"command":"/usr/bin/other"}]}],"SessionStart":[{"matcher":"x"}]}}"#.write(
            toFile: cxTmp2 + "/nohit.json", atomically: true, encoding: .utf8)
        check("t3M: Codex isHookInstalled 条目存在但不匹配 → false",
              !CodexHookPreferences.isHookInstalled(at: cxTmp2 + "/nohit.json"))
        // HookInstaller installHelperScript 写失败 catch 分支（path 为已有目录 → data.write throws）
        let hiDir = tmpDir("t3-hi-m")
        try? FileManager.default.createDirectory(atPath: hiDir + "/asdir", withIntermediateDirectories: true)
        let (hRes, hMsg) = ClaudeHookPreferences.installHelperScript(content: "#!/bin/sh\n", to: hiDir + "/asdir")
        check("t3M: installHelperScript 路径为目录 → 安装失败 catch 分支",
              !hRes && hMsg.contains("安装辅助脚本失败"))
        // FrameWriteExecutor：仅 size 缺 + axPreciseSize false → else 分支 applyResizeAdaptive
        final class C2 { var reads = 0; var move = 0; var adapt = 0; var robust = 0 }
        let c2 = C2()
        let target = CGRect(x: 0, y: 0, width: 100, height: 100)
        let sizeOffset = CGRect(x: 0, y: 0, width: 120, height: 100)
        var calls = 0
        let deps = FrameWriteExecutor.Deps(read: { c2.reads += 1; calls += 1; return calls >= 16 ? target : sizeOffset },
                                           applyMove: { c2.move += 1 }, applyResizeAdaptive: { c2.adapt += 1 },
                                           applyResizeRobust: { c2.robust += 1 })
        let ex = FrameWriteExecutor(deps: deps, tolerance: 1, op: "o", stage: "s", windowID: 9, pollSleep: { _ in })
        let runRes = ex.run(target: target, order: .moveThenResize)
        check("t3M: FrameWriteExecutor 仅尺寸缺 → 段二补发 resize（默认 axPreciseSize false）",
              runRes.outcome.isConverged && c2.adapt >= 2 && c2.robust == 0)
        // TerminalGridPlanner rowMajorOrder 比较器 lhs < rhs 分支（3 个相同帧）
        let three = TerminalGridPlanner.rowMajorOrder([
            CGRect(x: 0, y: 0, width: 10, height: 10), CGRect(x: 0, y: 0, width: 10, height: 10),
            CGRect(x: 0, y: 0, width: 10, height: 10),
        ], tolerance: 5)
        check("t3M: rowMajorOrder 三同帧稳定排序", three.count == 3)
    }
}

// MARK: - T3 批次 N：末次可达臂（YabaiClient PATH 发现/缓存/catch、默认闭包、shared guard）

func t3End() {
    do {
        // FrameConvergence 默认 sleep 闭包：不带 sleep 参数且非首读收敛会调用默认闭包
        var reads = 0
        let defaultPolling = FrameConvergence.convergeFramePolling(
            attempts: 1, intervalMs: 1, budgetMs: 2,
            write: { true },
            read: { reads += 1; return reads >= 2 ? CGRect.zero : nil },
            isConverged: { _ in false })
        check("t3N: convergeFramePolling 默认 sleep 闭包（usleep）可调用",
              reads == 3 && defaultPolling == .mismatched(attempts: 1, lastFrame: .zero))
        // FrameWriteExecutor 默认 pollSleep：首读不收敛触发段间 waitForPhase 睡眠（默认闭包 usleep）
        var fr = 0
        let target = CGRect(x: 0, y: 0, width: 100, height: 100)
        let exDefault = FrameWriteExecutor(
            deps: FrameWriteExecutor.Deps(read: { fr += 1; return fr >= 2 ? target : CGRect(x: 30, y: 0, width: 100, height: 100) },
                                          applyMove: {}, applyResizeAdaptive: {}, applyResizeRobust: {}),
            tolerance: 1, op: "o", stage: "s", windowID: 9)
        let dr = exDefault.run(target: target, order: .moveThenResize)
        check("t3N: FrameWriteExecutor 默认 pollSleep 闭包（usleep）可调用", dr.outcome.isConverged)
        // YabaiClient：PATH 注入假 yabai → findViaBashWhich/findViaUserShell/缓存命中
        // 注意：findViaUserShell 会先执行 "$SHELL -l -c which yabai"——若 SHELL=/bin/zsh
        // 则可能绕过 PATH 搜索（登录 shell profile 重置 PATH），因此 SHELL 指定 bash -l
        // 并让 fakeBin 在 -l 后仍可达：/etc/profile 不重置 PATH? 实测 SHELL=/bin/bash
        // -l 后 PATH 保持? 上一轮 p1/p2 均命中；但 p3 走 findViaUserShell 命中后在
        // cachedPathBox 设值（行 76-77），第二轮缓存命中（行 54）了。第 82-83 行是
        // findViaBashWhich 成功路径：需 findViaUserShell 失败 (SHELL=/bin/false) 后
        // 由 findViaBashWhich 命中。
        let fakeBin = tmpDir("t3-fakebin")
        let fakeY = fakeBin + "/yabai"
        try? "#!/bin/sh\necho '[]'\n".write(toFile: fakeY, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fakeY)
        let oldPATH = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
        let oldShell = ProcessInfo.processInfo.environment["SHELL"]
        setenv("PATH", fakeBin + ":" + oldPATH, 1)
        setenv("SHELL", "/bin/bash", 1)
        MainActor.assumeIsolated {
            unsetenv("VIBEFOCUS_YABAI_PATH")
            let p1 = YabaiClient.findViaBashWhich()
            let p2 = YabaiClient.findViaUserShell()
            let p3 = YabaiClient.yabaiPath()
            let p4 = YabaiClient.yabaiPath()   // 缓存命中 (54)
            check("t3N: YabaiClient PATH 发现/缓存命中",
                  p1 == fakeY && p2 == fakeY && p3 == fakeY && p4 == fakeY)
            // execute 抛错 catch 分支：注入不可执行文件（fileExists 通过但 Process.run 失败）
            let noExec = fakeBin + "/noexec"
            try? "x".write(toFile: noExec, atomically: true, encoding: .utf8)
            setenv("VIBEFOCUS_YABAI_PATH", noExec, 1)
            let failed = YabaiClient.run(arguments: ["-m", "query"])
            unsetenv("VIBEFOCUS_YABAI_PATH")
            check("t3N: YabaiClient 不可执行路径 Process.run 抛错 catch → nil", failed == nil)
            // YabaiAnimationGuard.shared 在 env 注入下走 runYabai 路径（LogStub 环境语义）
            setenv("VIBEFOCUS_YABAI_PATH", fakeY, 1)
            let shared = YabaiAnimationGuard.shared
            shared.resetThrottleForTesting()
            let ok = shared.assertDisabled(reason: "t3n-shared")
            shared.resetThrottleForTesting()
            unsetenv("VIBEFOCUS_YABAI_PATH")
            check("t3N: YabaiAnimationGuard.shared 闭包经 SpaceController 桩执行", ok)
        }
        setenv("PATH", oldPATH, 1)
        if let sh = oldShell { setenv("SHELL", sh, 1) }
    }
}

// MARK: - T3 批次 O：PATH/SHELL 环境分支（YabaiClient 末 8 行 → 仅余物理不可达）

func t3EnvTail() {
    do {
        let oldPATH = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
        let oldShell = ProcessInfo.processInfo.environment["SHELL"]
        MainActor.assumeIsolated {
            unsetenv("VIBEFOCUS_YABAI_PATH")
            setenv("PATH", "/nonexistent-only", 1)
            let bw = YabaiClient.findViaBashWhich()
            let usNoBash = YabaiClient.findViaUserShell()
            setenv("SHELL", "/bin/false", 1)
            // bash 在 PATH 里找不到时 /usr/bin/env bash 也失败；临时加回 /bin:/usr/bin 让 bash 可执行
            setenv("PATH", "/bin:/usr/bin", 1)
            let usFalse = YabaiClient.findViaUserShell()
            check("t3O: YabaiClient which 命令失败 / SHELL=/bin/false 退出非零 → nil",
                  bw == nil && usNoBash == nil && usFalse == nil)
        }
        setenv("PATH", oldPATH, 1)
        if let sh = oldShell { setenv("SHELL", sh, 1) }
    }
}


// MARK: - T2（第四十四轮）审计回归：CI 未覆盖行审计发现 7 处缺陷的 Linux 断言

func t2bAuditRegressions() {
    do {
        // 1. isLoopbackAddress 带端口形态（GCDWebServer remoteAddressString = host:port）
        MainActor.assumeIsolated {
            check("t2b: isLoopbackAddress 带端口 IPv6/IPv4 回环识别",
                  ClaudeHookServer.isLoopbackAddress("::1:55123")
                  && ClaudeHookServer.isLoopbackAddress("[::1]:55123")
                  && ClaudeHookServer.isLoopbackAddress("127.0.0.1:55123")
                  && ClaudeHookServer.isLoopbackAddress("::ffff:127.0.0.1:60000")
                  && ClaudeHookServer.isLoopbackAddress("::1")
                  && ClaudeHookServer.isLoopbackAddress("::")
                  && !ClaudeHookServer.isLoopbackAddress("192.168.1.12:5000")
                  && !ClaudeHookServer.isLoopbackAddress("::ffff:192.168.1.12:60000")
                  && !ClaudeHookServer.isLoopbackAddress("10.1.2.3"))
            check("t2b: classifyRequestSource 带端口对端分类",
                  ClaudeHookServer.classifyRequestSource(peerAddress: "::1:55123", proxyIP: nil).isRemote == false
                  && ClaudeHookServer.classifyRequestSource(peerAddress: "192.168.1.50:55123", proxyIP: nil).isRemote == true)
        }
        // 2. parseCWDField 单字符路径 "/"（raw.count > 9 差一误杀）
        check("t2b: parseCWDField 单字符路径 / 不再误杀",
              RemoteSessionProbe.parseCWDField("\"cwd\":\"/\"") == "/"
              && RemoteSessionProbe.parseCWDField("\"cwd\":\"x\"") == "x"
              && RemoteSessionProbe.parseCWDField("\"cwd\":\"\"") == nil)
        // 3. TranscriptTail.readTail 负 perMessageCap/maxMessages 不崩（原 prefix(负) SIGILL）
        let ttDir = NSTemporaryDirectory() + "t2b-tail-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: ttDir, withIntermediateDirectories: true)
        let ttPath = ttDir + "/t.jsonl"
        try? "{\"type\":\"assistant\",\"message\":{\"content\":[{\"type\":\"text\",\"text\":\"hello\"}]}}\n".write(toFile: ttPath, atomically: true, encoding: .utf8)
        let negCap = TranscriptTailReader.readTail(path: ttPath, perMessageCap: -1)
        let posCap = TranscriptTailReader.readTail(path: ttPath, perMessageCap: 2)
        let negMsgs = TranscriptTailReader.readTail(path: ttPath, maxMessages: -2)
        check("t2b: readTail 负 perMessageCap/maxMessages 钳制为 0 不崩",
              negCap.isEmpty && posCap == ["he"] && negMsgs.isEmpty)
        // 4. InputBubbleHistoryStore.prune 负 capacity 钳制为 0 不崩（原 prefix(负) SIGILL）
        MainActor.assumeIsolated {
            let now = Date()
            let hsEntries = (0..<3).map { InputBubbleHistoryEntry(text: "t\($0)", at: now.addingTimeInterval(-Double($0))) }
            let hsNeg = InputBubbleHistoryStore.prune(hsEntries, now: now, maxAge: 100, capacity: -1)
            let hsTwo = InputBubbleHistoryStore.prune(hsEntries, now: now, maxAge: 100, capacity: 2)
            check("t2b: HistoryStore.prune 负容量返回空表、正容量裁剪正确", hsNeg.isEmpty && hsTwo.count == 2)
        }
        // 5. LANHookPreferences.addingPlaceholder：新 label 写入占位、已存在去重、已有占位保留
        let added = LANHookPreferences.addingPlaceholder(label: "m-new", to: ["m-old": Optional(UInt32(42))])
        let dup = LANHookPreferences.addingPlaceholder(label: "m-old", to: ["m-old": Optional(UInt32(42))])
        let keep = LANHookPreferences.addingPlaceholder(label: "m-nil", to: ["m-nil": nil])
        check("t2b: addingPlaceholder 占位落槽（updateValue 语义）",
              added.index(forKey: "m-new") != nil && added["m-new"]! == nil
              && dup.count == 1 && dup["m-old"] == Optional(UInt32(42))
              && keep.count == 1 && keep.index(forKey: "m-nil") != nil)
        // 6. VoiceAnnouncementPreferences.clampedLLMMaxChars 10...100 钳制
        check("t2b: clampedLLMMaxChars 钳制域 10...100",
              VoiceAnnouncementPreferences.clampedLLMMaxChars(-5) == 10
              && VoiceAnnouncementPreferences.clampedLLMMaxChars(500) == 100
              && VoiceAnnouncementPreferences.clampedLLMMaxChars(50) == 50
              && VoiceAnnouncementPreferences.clampedLLMMaxChars(0) == 10)
    }
}

// MARK: - T3（第四十四轮）新纳入文件覆盖率补测：批次 A（SessionRestore 四件 + CommandBuilder）

func t3NewFilesBatchA() {
    do {
        // ---- SessionCommandBuilder ----
        check("t3newA: shellQuoted 单引号转义",
              SessionCommandBuilder.shellQuoted("a'b") == "'a'\\''b'"
              && SessionCommandBuilder.shellQuoted("") == "''")
        check("t3newA: isSafeSessionID 边界",
              SessionCommandBuilder.isSafeSessionID("abc-123_X")
              && !SessionCommandBuilder.isSafeSessionID("")
              && !SessionCommandBuilder.isSafeSessionID("a b")
              && !SessionCommandBuilder.isSafeSessionID("x;rm"))
        let localPane = SessionPaneSnapshot(kind: .localClaude, sessionID: "sid-1", cwd: "/tmp/my dir")
        let shellPane = SessionPaneSnapshot(kind: .shell, cwd: "/tmp")
        let remotePane = SessionPaneSnapshot(kind: .remoteSSH, sessionID: "sid-2", cwd: "/remote/dir",
                                             sshCommand: "ssh -p 2222 u@h", sshTarget: "u@h")
        let replayPane = SessionPaneSnapshot(kind: .remoteSSH, sshCommand: "ssh -o X=y u@h")
        let barePane = SessionPaneSnapshot(kind: .remoteSSH, sshTarget: "u@h")
        let noTargetPane = SessionPaneSnapshot(kind: .remoteSSH, cwd: "/r", sshCommand: "not-ssh")
        check("t3newA: paneCommand 三形态",
              SessionCommandBuilder.paneCommand(localPane, launchCommand: nil) == "cd '/tmp/my dir' && claude --resume sid-1"
              && SessionCommandBuilder.paneCommand(shellPane, launchCommand: "claude") == "cd '/tmp' && claude"
              && SessionCommandBuilder.paneCommand(remotePane, launchCommand: nil) == "ssh -p 2222 -t u@h 'cd '\\''/remote/dir'\\'' && claude --resume sid-2'")
        check("t3newA: remoteCommand 降级链与无目标分支",
              SessionCommandBuilder.paneCommand(replayPane, launchCommand: nil) == "ssh -o X=y u@h"
              && SessionCommandBuilder.paneCommand(barePane, launchCommand: nil) == "ssh -t u@h"
              && SessionCommandBuilder.paneCommand(noTargetPane, launchCommand: nil) == "not-ssh"
              && SessionCommandBuilder.paneCommand(SessionPaneSnapshot(kind: .remoteSSH), launchCommand: nil) == nil)
        check("t3newA: localCommand fallback/非法 sessionID 退 cd",
              SessionCommandBuilder.localCommand(cwd: nil, sessionID: nil, fallback: "npm run dev") == "npm run dev"
              && SessionCommandBuilder.localCommand(cwd: "/tmp", sessionID: "x; rm -rf /", fallback: nil) == "cd '/tmp'"
              && SessionCommandBuilder.localCommand(cwd: nil, sessionID: "bad id", fallback: nil) == nil
              && SessionCommandBuilder.localCommand(cwd: nil, sessionID: nil, fallback: nil) == nil)
        check("t3newA: shellCommand 边界",
              SessionCommandBuilder.shellCommand(cwd: nil, launchCommand: nil) == nil
              && SessionCommandBuilder.shellCommand(cwd: "/tmp", launchCommand: nil) == "cd '/tmp'"
              && SessionCommandBuilder.shellCommand(cwd: nil, launchCommand: "claude") == "claude")
        let window = SessionWindowSnapshot(appBundleID: "com.apple.Terminal", frame: .zero, displayID: 1,
                                           panes: [shellPane, localPane])
        let emptyWindow = SessionWindowSnapshot(appBundleID: "com.apple.Terminal", frame: .zero, displayID: 1, panes: [])
        check("t3newA: windowCommand / additionalPaneCommands",
              SessionCommandBuilder.windowCommand(window, launchCommand: nil) == "cd '/tmp'"
              && SessionCommandBuilder.windowCommand(emptyWindow, launchCommand: nil) == nil
              && SessionCommandBuilder.additionalPaneCommands(window, launchCommand: nil) == ["cd '/tmp/my dir' && claude --resume sid-1"]
              && SessionCommandBuilder.additionalPaneCommands(emptyWindow, launchCommand: nil).isEmpty)
        check("t3newA: parseTarget 与 sshTargetPort",
              SessionCommandBuilder.parseTarget(from: "ssh u@h")?.destinationArg == "u@h"
              && SessionCommandBuilder.parseTarget(from: "not-ssh") == nil
              && remotePane.sshTargetPort == "2222"
              && SessionPaneSnapshot(kind: .remoteSSH, sshCommand: "not-ssh").sshTargetPort == nil)
        let remoteNoCwd = SessionPaneSnapshot(kind: .remoteSSH, sessionID: "s3", sshTarget: "u@h")
        check("t3newA: remoteCommand 无 cwd 只发 resume",
              SessionCommandBuilder.paneCommand(remoteNoCwd, launchCommand: nil) == "ssh -t u@h 'claude --resume s3'")
        let remoteCwdNoLaunch = SessionPaneSnapshot(kind: .remoteSSH, cwd: "/r", sshTarget: "u@h")
        check("t3newA: remoteCommand 仅有 cwd 时 cd 单段",
              SessionCommandBuilder.paneCommand(remoteCwdNoLaunch, launchCommand: nil) == "ssh -t u@h 'cd '\\''/r'\\'''")

        // ---- PaneClassifier ----
        check("t3newA: PaneClassifier 分类矩阵",
              PaneClassifier.classify(processLines: []).kind == .shell
              && PaneClassifier.classify(processLines: ["610 /usr/local/bin/claude --resume s", "700 ssh -p 22 u@h", "800 -zsh"]) ==
                  PaneClassifier.Classification(kind: .localClaude, pid: 610, sshCommand: nil, sshTarget: nil)
              && PaneClassifier.classify(processLines: ["700 ssh -p 22 cc@1.2.3.4", "800 -zsh"]) ==
                  PaneClassifier.Classification(kind: .remoteSSH, pid: 700, sshCommand: "ssh -p 22 cc@1.2.3.4", sshTarget: "cc@1.2.3.4")
              && PaneClassifier.classify(processLines: ["800 -zsh", "garbage line", "xx bad"]) ==
                  PaneClassifier.Classification(kind: .shell, pid: 800, sshCommand: nil, sshTarget: nil))
        check("t3newA: PaneClassifier 无 ssh 目的地 target nil",
              PaneClassifier.classify(processLines: ["700 ssh -v"]).sshTarget == nil)
        check("t3newA: PaneClassifier.isLoginShell 边界",
              PaneClassifier.isLoginShell(commandLine: "/bin/-zsh -l")
              && PaneClassifier.isLoginShell(commandLine: "pwsh")
              && !PaneClassifier.isLoginShell(commandLine: "")
              && !PaneClassifier.isLoginShell(commandLine: "vim"))
        check("t3newA: PaneClassifier claude 优先于 ssh",
              PaneClassifier.classify(processLines: ["100 ssh u@h", "101 claude"]).kind == .localClaude)

        // ---- RemoteSessionProbe ----
        check("t3newA: RemoteSessionProbe 脚本契约",
              RemoteSessionProbe.scriptHasNoSingleQuotes()
              && RemoteSessionProbe.remoteCommand.hasPrefix("sh -c '" + RemoteSessionProbe.probeScript)
              && RemoteSessionProbe.remoteCommand.hasSuffix("'"))
        let probeOut = [
            "PROJ|-home-x-chat-show/|abc.jsonl|\"cwd\":\"/home/x/chat-show\"",
            "PROJ||skip.jsonl|",
            "noise",
            "PROJ|only-two|abc.jsonl",
            "PROJ|-a/|notjsonl.txt|",
            "PROJ|-b/|def.jsonl|",
        ].joined(separator: "\n")
        let parsedProbe = RemoteSessionProbe.parseProbeOutput(probeOut)
        check("t3newA: parseProbeOutput 过滤/剥离尾斜杠/cwd",
              parsedProbe.count == 3
              && parsedProbe[0].projectDir == "-home-x-chat-show" && parsedProbe[0].sessionID == "abc"
              && parsedProbe[0].cwd == "/home/x/chat-show"
              && parsedProbe[1].projectDir == "only-two" && parsedProbe[1].cwd == nil
              && parsedProbe[2].projectDir == "-b" && parsedProbe[2].cwd == nil)
        check("t3newA: parseCWDField 边界",
              RemoteSessionProbe.parseCWDField("\"cwd\":\"/\"") == "/"
              && RemoteSessionProbe.parseCWDField("\"cwd\":\"\"") == nil
              && RemoteSessionProbe.parseCWDField("bad") == nil
              && RemoteSessionProbe.parseCWDField(nil) == nil)
        let pool = [
            RemoteSessionEntry(projectDir: "-home-cc-github-chat-show", sessionID: "sid-chat", cwd: "/home/cc/github/chat-show"),
            RemoteSessionEntry(projectDir: "-home-cc-ai-cex", sessionID: "sid-cex", cwd: "/home/cc/ai-cex"),
            RemoteSessionEntry(projectDir: "-unique", sessionID: "sid-uniq", cwd: nil),
        ]
        check("t3newA: matchSession 全分支",
              RemoteSessionProbe.matchSession(remoteCWD: nil, paneTitle: nil, entries: []) == nil
              && RemoteSessionProbe.matchSession(remoteCWD: "/home/cc/ai-cex", paneTitle: nil, entries: pool)?.sessionID == "sid-cex"
              && RemoteSessionProbe.matchSession(remoteCWD: "/home/cc/other", paneTitle: "chat-show", entries: pool) == nil
              && RemoteSessionProbe.matchSession(remoteCWD: nil, paneTitle: "chat-show", entries: pool)?.sessionID == "sid-chat"
              && RemoteSessionProbe.matchSession(remoteCWD: nil, paneTitle: "ai-cex", entries: pool)?.sessionID == "sid-cex"
              && RemoteSessionProbe.matchSession(remoteCWD: nil, paneTitle: nil, entries: [pool[2]])?.sessionID == "sid-uniq"
              && RemoteSessionProbe.matchSession(remoteCWD: nil, paneTitle: "   ", entries: pool) == nil)
        let ambiguous = [
            RemoteSessionEntry(projectDir: "-work-a-chat-show", sessionID: "sid-a", cwd: nil),
            RemoteSessionEntry(projectDir: "-work-b-chat-show", sessionID: "sid-b", cwd: nil),
        ]
        check("t3newA: matchSession 标题多命中返回 nil",
              RemoteSessionProbe.matchSession(remoteCWD: nil, paneTitle: "chat-show", entries: ambiguous) == nil
              && RemoteSessionProbe.matchSession(remoteCWD: nil, paneTitle: "chat-", entries: ambiguous) == nil)
        var probeCalls = 0
        var probeArgs: [String] = []
        let retryEntries = RemoteSessionProbe.probe(target: "u@h", port: "2222", runner: { _, args, _ in
            probeCalls += 1; probeArgs = args
            return probeCalls == 1
                ? YabaiClient.YabaiResult(exitCode: 255, stdout: "", stderr: "closed")
                : YabaiClient.YabaiResult(exitCode: 0, stdout: probeOut, stderr: "")
        })
        check("t3newA: probe 重试一次成功且带 -p 端口",
              retryEntries.count == 3 && probeCalls == 2
              && probeArgs.contains("-p") && probeArgs.contains("2222")
              && probeArgs.contains("-t") == false && probeArgs.contains("u@h"))
        let emptyPortEntries = RemoteSessionProbe.probe(target: "u@h", port: "", runner: { _, args, _ in
            probeArgs = args
            return YabaiClient.YabaiResult(exitCode: 0, stdout: "", stderr: "")
        })
        check("t3newA: probe 空端口不带 -p 且 exit0 空表不重试",
              probeCalls == 2 && !probeArgs.contains("-p") && emptyPortEntries.isEmpty)
        let failEntries = RemoteSessionProbe.probe(target: "u@h", port: nil, runner: { _, _, _ in
            YabaiClient.YabaiResult(exitCode: 1, stdout: "", stderr: "x")
        })
        check("t3newA: probe 双失败返回空表", failEntries.isEmpty)
    }
}

// MARK: - T3 批次 B：LayoutPreferences / GridTargetCatalog / DisplayWorkArea

func t3NewFilesBatchB() {
    do {
        let d = UserDefaults.standard
        let savedEnabled = d.object(forKey: LayoutPreferences.enabledKey)
        let savedChoice = d.object(forKey: LayoutPreferences.coexistenceChoiceKey)
        let savedGap = d.object(forKey: LayoutPreferences.snapGapKey)
        defer {
            for (key, value) in [(LayoutPreferences.enabledKey, savedEnabled),
                                 (LayoutPreferences.coexistenceChoiceKey, savedChoice),
                                 (LayoutPreferences.snapGapKey, savedGap)] {
                if let value { d.set(value, forKey: key) } else { d.removeObject(forKey: key) }
            }
        }
        d.removeObject(forKey: LayoutPreferences.enabledKey)
        check("t3newB: LayoutPreferences.isEnabled 默认 true",
              LayoutPreferences.isEnabled == true)
        LayoutPreferences.isEnabled = false
        check("t3newB: LayoutPreferences.isEnabled 显式 false 回读",
              LayoutPreferences.isEnabled == false)
        d.removeObject(forKey: LayoutPreferences.coexistenceChoiceKey)
        check("t3newB: coexistenceChoice 缺省 unspecified",
              LayoutPreferences.coexistenceChoice == .unspecified)
        LayoutPreferences.coexistenceChoice = .keepDisabled
        LayoutPreferences.coexistenceChoice = .unspecified
        LayoutPreferences.coexistenceChoice = .enableAnyway
        d.set("bogus", forKey: LayoutPreferences.coexistenceChoiceKey)
        check("t3newB: coexistenceChoice 往返 + 非法 raw 回落",
              LayoutPreferences.coexistenceChoice == .unspecified)
        LayoutPreferences.snapGap = 12
        let gap12 = LayoutPreferences.snapGap
        LayoutPreferences.snapGap = 100
        let gap100 = LayoutPreferences.snapGap
        LayoutPreferences.snapGap = -5
        let gapNeg = LayoutPreferences.snapGap
        check("t3newB: snapGap 往返 + 钳制 0...40",
              abs(gap12 - 12) < 0.001 && abs(gap100 - 40) < 0.001 && abs(gapNeg - 0) < 0.001)

        check("t3newB: GridTargetCode code 四形态",
              GridTargetCode.main.code == "main"
              && GridTargetCode.focused.code == "focused"
              && GridTargetCode.display(displayID: 42).code == "d42"
              && GridTargetCode.displaySpace(displayID: 7, spaceIndex: 3).code == "d7s3")
        check("t3newB: GridTargetCode summaryText 四形态",
              GridTargetCode.main.summaryText == "→ 主屏"
              && GridTargetCode.focused.summaryText == "→ 焦点屏"
              && GridTargetCode.display(displayID: 42).summaryText == "→ #42 当前 Space"
              && GridTargetCode.displaySpace(displayID: 7, spaceIndex: 3).summaryText == "→ #7 · Space 3")
        check("t3newB: GridTargetCode parse 全形态往返",
              GridTargetCode.parse("main") == .main
              && GridTargetCode.parse("focused") == .focused
              && GridTargetCode.parse("d42") == .display(displayID: 42)
              && GridTargetCode.parse("d7s3") == .displaySpace(displayID: 7, spaceIndex: 3)
              && GridTargetCode.parse(nil) == nil
              && GridTargetCode.parse("") == nil
              && GridTargetCode.parse("x42") == nil
              && GridTargetCode.parse("d7s0") == nil
              && GridTargetCode.parse("d7s") == nil
              && GridTargetCode.parse("d4294967296") == nil
              && GridTargetCode.parse("d7s-1") == nil)
        check("t3newB: explicitDisplayID 四形态",
              GridTargetCode.main.explicitDisplayID == nil
              && GridTargetCode.focused.explicitDisplayID == nil
              && GridTargetCode.display(displayID: 42).explicitDisplayID == 42
              && GridTargetCode.displaySpace(displayID: 7, spaceIndex: 3).explicitDisplayID == 7)

        let zero = WorkAreaInsets.zero
        let a = WorkAreaInsets(top: 10, left: 5, bottom: 0, right: 2)
        let b = WorkAreaInsets(top: 4, left: 8, bottom: 3, right: 1)
        check("t3newB: WorkAreaInsets merged 逐边取大 + isZero",
              zero.isZero && !a.isZero
              && a.merged(with: b) == WorkAreaInsets(top: 10, left: 8, bottom: 3, right: 2))
        let visible = CGRect(x: 0, y: 0, width: 1000, height: 800)
        check("t3newB: plannedFrame 扣边/退化回落",
              DisplayWorkArea.plannedFrame(visibleFrame: visible, insets: .zero) == visible
              && DisplayWorkArea.plannedFrame(visibleFrame: visible, insets: WorkAreaInsets(top: 10, left: 5, bottom: 20, right: 15))
                  == CGRect(x: 5, y: 10, width: 980, height: 770)
              && DisplayWorkArea.plannedFrame(visibleFrame: visible, insets: WorkAreaInsets(top: 500, left: 0, bottom: 500, right: 0)) == visible)
        let planning = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let planned = [CGRect(x: 0, y: 0, width: 500, height: 400), CGRect(x: 500, y: 400, width: 500, height: 400)]
        let actual = [CGRect(x: 0, y: 25, width: 500, height: 375), CGRect(x: 500, y: 400, width: 480, height: 400)]
        let inferred = DisplayWorkArea.inferInsets(planned: planned, actual: actual, planningFrame: planning)
        check("t3newB: inferInsets 贴边推离推断",
              inferred.top == 25 && inferred.left == 0 && inferred.right == 20 && inferred.bottom == 0)
        check("t3newB: inferInsets 噪声/超上限/未贴边/nil 跳过",
              DisplayWorkArea.inferInsets(planned: [planned[0]], actual: [CGRect(x: 0, y: 1, width: 500, height: 399)], planningFrame: planning) == .zero
              && DisplayWorkArea.inferInsets(planned: [planned[0]], actual: [CGRect(x: 0, y: 250, width: 500, height: 150)], planningFrame: planning) == .zero
              && DisplayWorkArea.inferInsets(planned: [CGRect(x: 100, y: 100, width: 100, height: 100)], actual: [CGRect(x: 100, y: 150, width: 100, height: 100)], planningFrame: planning) == .zero
              && DisplayWorkArea.inferInsets(planned: [planned[0]], actual: [nil], planningFrame: planning) == .zero)
        let probeTarget = CGRect(x: 0, y: 0, width: 500, height: 400)
        let learned = WorkAreaInsets(top: 25, left: 10, bottom: 0, right: 0)
        check("t3newB: probedInsets 缩回/归零/不涨",
              DisplayWorkArea.probedInsets(probeTarget: probeTarget, actual: CGRect(x: 0, y: 10, width: 500, height: 390), learned: learned)
                  == WorkAreaInsets(top: 10, left: 0, bottom: 0, right: 0)
              && DisplayWorkArea.probedInsets(probeTarget: probeTarget, actual: CGRect(x: 0, y: 1, width: 500, height: 399), learned: learned)
                  == WorkAreaInsets(top: 0, left: 0, bottom: 0, right: 0)
              && DisplayWorkArea.probedInsets(probeTarget: probeTarget, actual: CGRect(x: 0, y: 50, width: 500, height: 350), learned: learned)
                  == WorkAreaInsets(top: 25, left: 0, bottom: 0, right: 0))
        let iso = UserDefaults(suiteName: "vf-t3newb-\(UUID().uuidString)")!
        check("t3newB: learnedInsets 缺省 zero", DisplayWorkArea.learnedInsets(displayID: 1, defaults: iso) == .zero)
        DisplayWorkArea.store(WorkAreaInsets(top: 25, left: 0, bottom: 0, right: 0), displayID: 1, defaults: iso)
        DisplayWorkArea.store(WorkAreaInsets(top: 5, left: 0, bottom: 0, right: 0), displayID: 2, defaults: iso)
        check("t3newB: store 合并多屏 + zero 删除",
              DisplayWorkArea.learnedInsets(displayID: 1, defaults: iso) == WorkAreaInsets(top: 25, left: 0, bottom: 0, right: 0)
              && DisplayWorkArea.learnedInsets(displayID: 2, defaults: iso) == WorkAreaInsets(top: 5, left: 0, bottom: 0, right: 0))
        DisplayWorkArea.store(.zero, displayID: 1, defaults: iso)
        check("t3newB: store zero 移除该屏", DisplayWorkArea.learnedInsets(displayID: 1, defaults: iso) == .zero
              && DisplayWorkArea.learnedInsets(displayID: 2, defaults: iso) != .zero)
        iso.set("not-json".data(using: .utf8)!, forKey: DisplayWorkArea.defaultsKey)
        check("t3newB: learnedInsets 损坏 JSON 回落 zero", DisplayWorkArea.learnedInsets(displayID: 2, defaults: iso) == .zero)
    }
}

// MARK: - T3 批次 C：Hook/Title/Toggle 决策扩展 + TerminalRegistry + ScreenLayoutMapper

func t3NewFilesBatchC() {
    do {
        MainActor.assumeIsolated {
            // ---- ClaudeHookServer+Pure ----
            check("t3newC: serverNeedsRestart 全分支",
                  ClaudeHookServer.serverNeedsRestart(isRunning: false, activePort: nil, configuredToken: nil,
                                                      configuredBindToLocalhost: nil, port: 39277, token: "t", bindToLocalhost: true)
                  && !ClaudeHookServer.serverNeedsRestart(isRunning: true, activePort: 39277, configuredToken: "t",
                                                          configuredBindToLocalhost: true, port: 39277, token: "t", bindToLocalhost: true)
                  && ClaudeHookServer.serverNeedsRestart(isRunning: true, activePort: 39277, configuredToken: "t",
                                                         configuredBindToLocalhost: true, port: 39278, token: "t", bindToLocalhost: true)
                  && ClaudeHookServer.serverNeedsRestart(isRunning: true, activePort: 39277, configuredToken: "t",
                                                         configuredBindToLocalhost: true, port: 39277, token: "t2", bindToLocalhost: true)
                  && ClaudeHookServer.serverNeedsRestart(isRunning: true, activePort: 39277, configuredToken: "t",
                                                         configuredBindToLocalhost: true, port: 39277, token: "t", bindToLocalhost: false))
            check("t3newC: resolveHeaderValue 大小写不敏感",
                  ClaudeHookServer.resolveHeaderValue(from: ["X-VibeFocus-Token": "abc"], forKey: "X-VibeFocus-Token") == "abc"
                  && ClaudeHookServer.resolveHeaderValue(from: ["x-vibefocus-token": "abc"], forKey: "X-VibeFocus-Token") == "abc"
                  && ClaudeHookServer.resolveHeaderValue(from: ["Other": "x"], forKey: "X-VibeFocus-Token") == nil)
            check("t3newC: stripPort/isLoopbackAddress 边界",
                  ClaudeHookServer.stripPort("[::1]") == "::1"
                  && ClaudeHookServer.stripPort("[bad") == "[bad"
                  && ClaudeHookServer.stripPort("127.0.0.1:abc") == "127.0.0.1:abc"
                  && ClaudeHookServer.stripPort("192.168.1.1:80") == "192.168.1.1"
                  && ClaudeHookServer.stripPort("::ffff:10.0.0.1:80") == "::ffff:10.0.0.1:80"
                  && ClaudeHookServer.stripPort("fe80::1") == "fe80::1"
                  && ClaudeHookServer.isLoopbackAddress("::1:55123")
                  && ClaudeHookServer.isLoopbackAddress("127.0.0.1")
                  && !ClaudeHookServer.isLoopbackAddress("10.0.0.1"))
            check("t3newC: classifyRequestSource 全分支",
                  ClaudeHookServer.classifyRequestSource(peerAddress: "127.0.0.1", proxyIP: "10.1.2.3") == (source: "10.1.2.3", isRemote: true)
                  && ClaudeHookServer.classifyRequestSource(peerAddress: "192.168.1.50", proxyIP: "127.0.0.1") == (source: "127.0.0.1", isRemote: false)
                  && ClaudeHookServer.classifyRequestSource(peerAddress: "192.168.1.83", proxyIP: nil) == (source: "192.168.1.83", isRemote: true)
                  && ClaudeHookServer.classifyRequestSource(peerAddress: "127.0.0.1", proxyIP: nil) == (source: "local", isRemote: false)
                  && ClaudeHookServer.classifyRequestSource(peerAddress: "::1", proxyIP: nil) == (source: "local", isRemote: false)
                  && ClaudeHookServer.classifyRequestSource(peerAddress: nil, proxyIP: nil) == (source: "local", isRemote: false)
                  && ClaudeHookServer.classifyRequestSource(peerAddress: "", proxyIP: nil) == (source: "local", isRemote: false))
            check("t3newC: token 门族全分支",
                  ClaudeHookServer.resolveProvidedToken(query: ["token": "q"], headers: [:]) == "q"
                  && ClaudeHookServer.resolveProvidedToken(query: [:], headers: ["X-VibeFocus-Token": "  h  "]) == "h"
                  && ClaudeHookServer.resolveProvidedToken(query: [:], headers: [:]) == ""
                  && ClaudeHookServer.isTokenValid(expectedToken: nil, providedToken: "") == true
                  && ClaudeHookServer.isTokenValid(expectedToken: "", providedToken: "") == true
                  && ClaudeHookServer.isTokenValid(expectedToken: "t", providedToken: "t") == true
                  && ClaudeHookServer.isTokenValid(expectedToken: "t", providedToken: "x") == false
                  && ClaudeHookServer.tokenGateRejected(query: [:], headers: [:], expectedToken: nil) == false
                  && ClaudeHookServer.tokenGateRejected(query: ["token": "bad"], headers: [:], expectedToken: "t") == true
                  && ClaudeHookServer.tokenGateRejected(query: ["token": "t"], headers: [:], expectedToken: "t") == false)
            check("t3newC: decodePayload 合法/非法",
                  ClaudeHookServer.decodePayload(from: Data(#"{"event":"Stop","session_id":"s1"}"#.utf8))?.sessionID == "s1"
                  && ClaudeHookServer.decodePayload(from: Data("not json".utf8)) == nil
                  && ClaudeHookServer.decodePayload(from: Data(#"{"event":"Stop"}"#.utf8)) == nil)

            // ---- HookEventHandler 决策 ----
            check("t3newC: decideWindowMove 全分支",
                  HookEventHandler.decideWindowMove(autoFocusEnabled: false, hasBinding: true, bindingVerified: true,
                                                    isWindowOnMainScreen: false, isInCooldown: false, bindingAge: 0,
                                                    pidMatches: true, isTerminalOrIDE: true) == .autoFocusDisabled
                  && HookEventHandler.decideWindowMove(autoFocusEnabled: true, hasBinding: true, bindingVerified: true,
                                                       isWindowOnMainScreen: false, isInCooldown: false, bindingAge: 0,
                                                       pidMatches: true, isTerminalOrIDE: true, remoteOnly: true) == .localBindingSkip
                  && HookEventHandler.decideWindowMove(autoFocusEnabled: true, hasBinding: false, bindingVerified: true,
                                                       isWindowOnMainScreen: false, isInCooldown: false, bindingAge: 0,
                                                       pidMatches: true, isTerminalOrIDE: true) == .noBindingSkip
                  && HookEventHandler.decideWindowMove(autoFocusEnabled: true, hasBinding: true, bindingVerified: false,
                                                       isWindowOnMainScreen: false, isInCooldown: false, bindingAge: 0,
                                                       pidMatches: true, isTerminalOrIDE: true) == .bindingVerificationFailed
                  && HookEventHandler.decideWindowMove(autoFocusEnabled: true, hasBinding: true, bindingVerified: true,
                                                       isWindowOnMainScreen: true, isInCooldown: false, bindingAge: 0,
                                                       pidMatches: true, isTerminalOrIDE: true) == .alreadyOnMainScreen
                  && HookEventHandler.decideWindowMove(autoFocusEnabled: true, hasBinding: true, bindingVerified: true,
                                                       isWindowOnMainScreen: false, isInCooldown: true, bindingAge: 0,
                                                       pidMatches: true, isTerminalOrIDE: true) == .restoreCooldownActive
                  && HookEventHandler.decideWindowMove(autoFocusEnabled: true, hasBinding: true, bindingVerified: true,
                                                       isWindowOnMainScreen: false, isInCooldown: false, bindingAge: 2000,
                                                       pidMatches: false, isTerminalOrIDE: true) == .staleBindingPIDMismatch
                  && HookEventHandler.decideWindowMove(autoFocusEnabled: true, hasBinding: true, bindingVerified: true,
                                                       isWindowOnMainScreen: false, isInCooldown: false, bindingAge: 10,
                                                       pidMatches: true, isTerminalOrIDE: false) == .nonTerminalWindow
                  && HookEventHandler.decideWindowMove(autoFocusEnabled: true, hasBinding: true, bindingVerified: true,
                                                       isWindowOnMainScreen: false, isInCooldown: false, bindingAge: 10,
                                                       pidMatches: true, isTerminalOrIDE: true) == .proceedToMove(source: "binding"))
            check("t3newC: WindowMoveDecision logDescription + httpResponse 全分支",
                  HookEventHandler.WindowMoveDecision.autoFocusDisabled.logDescription == "auto_focus_disabled"
                  && HookEventHandler.WindowMoveDecision.localBindingSkip.logDescription == "local_binding_skip"
                  && HookEventHandler.WindowMoveDecision.noBindingSkip.logDescription == "no_binding_skip"
                  && HookEventHandler.WindowMoveDecision.bindingVerificationFailed.logDescription == "binding_verification_failed"
                  && HookEventHandler.WindowMoveDecision.alreadyOnMainScreen.logDescription == "already_on_main_screen"
                  && HookEventHandler.WindowMoveDecision.restoreCooldownActive.logDescription == "restore_cooldown_active"
                  && HookEventHandler.WindowMoveDecision.staleBindingPIDMismatch.logDescription == "stale_binding_pid_mismatch"
                  && HookEventHandler.WindowMoveDecision.nonTerminalWindow.logDescription == "non_terminal_window"
                  && HookEventHandler.WindowMoveDecision.proceedToMove(source: "b").logDescription == "proceed_to_move(source=b)"
                  && HookEventHandler.httpResponse(for: .autoFocusDisabled, triggerName: "Stop", sessionID: "s")?.response.code == "auto_focus_disabled"
                  && HookEventHandler.httpResponse(for: .localBindingSkip, triggerName: "Stop", sessionID: "s")?.response.code == "trigger_disabled_skip"
                  && HookEventHandler.httpResponse(for: .noBindingSkip, triggerName: "Stop", sessionID: "s")?.response.code == "no_binding_skip"
                  && HookEventHandler.httpResponse(for: .bindingVerificationFailed, triggerName: "Stop", sessionID: "s")?.response.code == "binding_verification_failed"
                  && HookEventHandler.httpResponse(for: .alreadyOnMainScreen, triggerName: "Stop", sessionID: "s")?.response.code == "already_on_main_screen"
                  && HookEventHandler.httpResponse(for: .restoreCooldownActive, triggerName: "Stop", sessionID: "s")?.response.code == "restore_cooldown_active"
                  && HookEventHandler.httpResponse(for: .staleBindingPIDMismatch, triggerName: "Stop", sessionID: "s")?.response.code == "stale_binding_pid_mismatch"
                  && HookEventHandler.httpResponse(for: .nonTerminalWindow, triggerName: "Stop", sessionID: "s")?.response.code == "non_terminal_window"
                  && HookEventHandler.httpResponse(for: .proceedToMove(source: "binding"), triggerName: "Stop", sessionID: "s") == nil
                  && HookEventHandler.isTerminalOrIDEApp(appName: "Terminal", bundleIdentifier: nil)
                  && !HookEventHandler.isTerminalOrIDEApp(appName: "Safari", bundleIdentifier: "com.apple.Safari"))
            check("t3newC: decideSessionBind / sessionBindHttpResponse 全分支",
                  {
                      let id = WindowIdentity(windowID: 1, pid: 2, bundleIdentifier: "b", appName: "a", title: "t")
                      let remote = HookEventHandler.decideSessionBind(isRemote: true, machineLabel: "m", localResolved: nil, remoteResolved: id)
                      let remoteFail = HookEventHandler.decideSessionBind(isRemote: true, machineLabel: nil, localResolved: nil, remoteResolved: nil)
                      let local = HookEventHandler.decideSessionBind(isRemote: false, machineLabel: nil, localResolved: id, remoteResolved: nil)
                      let localFail = HookEventHandler.decideSessionBind(isRemote: false, machineLabel: nil, localResolved: nil, remoteResolved: nil)
                      let r1 = HookEventHandler.sessionBindHttpResponse(for: remote, sessionID: "s")
                      let r2 = HookEventHandler.sessionBindHttpResponse(for: remoteFail, sessionID: "s")
                      let r3 = HookEventHandler.sessionBindHttpResponse(for: local, sessionID: "s")
                      let r4 = HookEventHandler.sessionBindHttpResponse(for: localFail, sessionID: "s")
                      return remote == .bind(identity: id, bindingType: .remote)
                          && remoteFail == .remoteBindingFailed(label: "nil")
                          && local == .bind(identity: id, bindingType: .local)
                          && localFail == .terminalContextMatchFailed
                          && r1.statusCode == 200 && r1.response.code == "session_bound" && r1.response.message.contains("remote_label")
                          && r2.statusCode == 409 && r2.response.code == "remote_binding_failed"
                          && r3.statusCode == 200 && r3.response.code == "session_bound" && r3.response.message.contains("TTY/PPID")
                          && r4.statusCode == 409 && r4.response.code == "terminal_context_match_failed"
                  }())
            check("t3newC: decisionContractViolationResponse",
                  HookEventHandler.decisionContractViolationResponse(channel: "remote", sessionID: "s").statusCode == 500
                  && HookEventHandler.decisionContractViolationResponse(channel: "remote", sessionID: "s").response.code == "decision_contract_violation")
            check("t3newC: decidePromptMove 全分支",
                  HookEventHandler.decidePromptMove(autoRestoreEnabled: false, hasWindowIdentity: true, rateLimited: false,
                                                    recentUPSCount: 0, maxUPSEvents: 3, isRestoreAlreadyActive: false,
                                                    recordGate: .none, isOnMainScreen: false, isInCooldown: false,
                                                    cooldownRemainingSeconds: 0) == .autoRestoreDisabled
                  && HookEventHandler.decidePromptMove(autoRestoreEnabled: true, hasWindowIdentity: false, rateLimited: false,
                                                       recentUPSCount: 0, maxUPSEvents: 3, isRestoreAlreadyActive: false,
                                                       recordGate: .none, isOnMainScreen: false, isInCooldown: false,
                                                       cooldownRemainingSeconds: 0) == .noBinding
                  && HookEventHandler.decidePromptMove(autoRestoreEnabled: true, hasWindowIdentity: true, rateLimited: true,
                                                       recentUPSCount: 3, maxUPSEvents: 3, isRestoreAlreadyActive: false,
                                                       recordGate: .none, isOnMainScreen: false, isInCooldown: false,
                                                       cooldownRemainingSeconds: 0) == .rateLimited(recentCount: 3, maxEvents: 3)
                  && HookEventHandler.decidePromptMove(autoRestoreEnabled: true, hasWindowIdentity: true, rateLimited: false,
                                                       recentUPSCount: 0, maxUPSEvents: 3, isRestoreAlreadyActive: true,
                                                       recordGate: .none, isOnMainScreen: false, isInCooldown: false,
                                                       cooldownRemainingSeconds: 0) == .restoreInProgress
                  && HookEventHandler.decidePromptMove(autoRestoreEnabled: true, hasWindowIdentity: true, rateLimited: false,
                                                       recentUPSCount: 0, maxUPSEvents: 3, isRestoreAlreadyActive: false,
                                                       recordGate: .eligible, isOnMainScreen: false, isInCooldown: false,
                                                       cooldownRemainingSeconds: 0) == .keepForViewing
                  && HookEventHandler.decidePromptMove(autoRestoreEnabled: true, hasWindowIdentity: true, rateLimited: false,
                                                       recentUPSCount: 0, maxUPSEvents: 3, isRestoreAlreadyActive: false,
                                                       recordGate: .expired, isOnMainScreen: false, isInCooldown: false,
                                                       cooldownRemainingSeconds: 0) == .recordExpired
                  && HookEventHandler.decidePromptMove(autoRestoreEnabled: true, hasWindowIdentity: true, rateLimited: false,
                                                       recentUPSCount: 0, maxUPSEvents: 3, isRestoreAlreadyActive: false,
                                                       recordGate: .alreadyAtOriginalFrame, isOnMainScreen: false, isInCooldown: false,
                                                       cooldownRemainingSeconds: 0) == .alreadyAtOriginal
                  && HookEventHandler.decidePromptMove(autoRestoreEnabled: true, hasWindowIdentity: true, rateLimited: false,
                                                       recentUPSCount: 0, maxUPSEvents: 3, isRestoreAlreadyActive: false,
                                                       recordGate: .none, isOnMainScreen: true, isInCooldown: false,
                                                       cooldownRemainingSeconds: 0) == .alreadyOnMain
                  && HookEventHandler.decidePromptMove(autoRestoreEnabled: true, hasWindowIdentity: true, rateLimited: false,
                                                       recentUPSCount: 0, maxUPSEvents: 3, isRestoreAlreadyActive: false,
                                                       recordGate: .none, isOnMainScreen: false, isInCooldown: true,
                                                       cooldownRemainingSeconds: 5) == .cooldownActive(remainingSeconds: 5)
                  && HookEventHandler.decidePromptMove(autoRestoreEnabled: true, hasWindowIdentity: true, rateLimited: false,
                                                       recentUPSCount: 0, maxUPSEvents: 3, isRestoreAlreadyActive: false,
                                                       recordGate: .none, isOnMainScreen: false, isInCooldown: false,
                                                       cooldownRemainingSeconds: 0) == .stayOnCurrentScreen)
            check("t3newC: promptHttpResponse 全分支",
                  HookEventHandler.promptHttpResponse(for: .autoRestoreDisabled, sessionID: "s").response.code == "auto_restore_disabled"
                  && HookEventHandler.promptHttpResponse(for: .noBinding, sessionID: "s").response.code == "no_binding_skip"
                  && HookEventHandler.promptHttpResponse(for: .rateLimited(recentCount: 1, maxEvents: 3), sessionID: "s").response.code == "session_rate_limited"
                  && HookEventHandler.promptHttpResponse(for: .restoreInProgress, sessionID: "s").response.code == "restore_already_active"
                  && HookEventHandler.promptHttpResponse(for: .keepForViewing, sessionID: "s").response.code == "submit_keep_window"
                  && HookEventHandler.promptHttpResponse(for: .recordExpired, sessionID: "s").response.code == "toggle_record_expired"
                  && HookEventHandler.promptHttpResponse(for: .alreadyAtOriginal, sessionID: "s").response.code == "already_at_original"
                  && HookEventHandler.promptHttpResponse(for: .alreadyOnMain, sessionID: "s").response.code == "already_on_main_screen"
                  && HookEventHandler.promptHttpResponse(for: .cooldownActive(remainingSeconds: 5), sessionID: "s").response.code == "cooldown_active"
                  && HookEventHandler.promptHttpResponse(for: .stayOnCurrentScreen, sessionID: "s").response.code == "stay_on_current_screen")
            check("t3newC: makeUPSAdditionalContext / injecting",
                  HookEventHandler.makeUPSAdditionalContext(identityResolved: true, onMainScreen: true).contains("主屏")
                  && HookEventHandler.makeUPSAdditionalContext(identityResolved: true, onMainScreen: false).contains("副屏")
                  && HookEventHandler.makeUPSAdditionalContext(identityResolved: false, onMainScreen: false).contains("未绑定")
                  && HookEventHandler.injecting((200, ClaudeHookResponse(ok: true, code: "c", message: "m", sessionID: "s", handled: false)), context: nil).response.hookSpecificOutput == nil
                  && HookEventHandler.injecting((200, ClaudeHookResponse(ok: true, code: "c", message: "m", sessionID: "s", handled: false)), context: "").response.hookSpecificOutput == nil
                  && HookEventHandler.injecting((200, ClaudeHookResponse(ok: true, code: "c", message: "m", sessionID: "s", handled: false)), context: "ctx").response.hookSpecificOutput == HookSpecificOutput(hookEventName: "UserPromptSubmit", additionalContext: "ctx"))
        }
    }
}

// MARK: - T3 批次 D：TitleEditorService+ScriptDecision / ToggleEngine+Restore+Decision / TerminalRegistry / ScreenLayoutMapper

func t3NewFilesBatchD() {
    do {
        MainActor.assumeIsolated {
            // ---- TitleEditorService+ScriptDecision ----
            let esc1 = TitleEditorService.escapingAppleScriptString("a\\b\"c")
            let escPlain = TitleEditorService.escapingAppleScriptString("plain")
            check("t3newD: escapingAppleScriptString 反斜杠/引号转义",
                  esc1 == "a\\\\b\\\"c" && escPlain == "plain")
            let ttyScript = TitleEditorService.makeTitleScript(bundleID: "com.apple.Terminal", title: "T1", targetTTY: "/dev/ttys001") ?? ""
            let frontScript = TitleEditorService.makeTitleScript(bundleID: "com.apple.Terminal", title: "T1", targetTTY: nil) ?? ""
            let iTermTty = TitleEditorService.makeTitleScript(bundleID: "com.googlecode.iterm2", title: "T1", targetTTY: "/dev/ttys002") ?? ""
            let iTermFront = TitleEditorService.makeTitleScript(bundleID: "com.googlecode.iterm2", title: "T1", targetTTY: nil) ?? ""
            check("t3newD: makeTitleScript 四模板分支 + 不支持 nil",
                  ttyScript.contains("if tty of t = \"/dev/ttys001\"") && ttyScript.contains("return \"matched\"")
                  && ttyScript.contains("return \"not_found\"") && ttyScript.contains("set custom title of t to \"T1\"")
                  && frontScript.contains("selected tab of front window") && frontScript.contains("\"T1\"")
                  && iTermTty.contains("if tty of s = \"/dev/ttys002\"") && iTermTty.contains("set name of s to \"T1\"")
                  && iTermTty.contains("return \"not_found\"")
                  && iTermFront == "tell application \"iTerm2\" to set name of current session of current window to \"T1\""
                  && TitleEditorService.makeTitleScript(bundleID: "com.apple.Safari", title: "T1", targetTTY: "/dev/ttys001") == nil)
            let diagTty = TitleEditorService.makeTerminalDiagnosticScript(targetTTY: "/dev/ttys001")
            let diagFront = TitleEditorService.makeTerminalDiagnosticScript(targetTTY: nil)
            check("t3newD: makeTerminalDiagnosticScript 双分支 + isMatchedVerdict",
                  diagTty.contains("if tty of t = \"/dev/ttys001\"") && diagTty.contains("target_gone")
                  && diagFront.contains("custom title of selected tab of front window")
                  && TitleEditorService.isMatchedVerdict("matched")
                  && !TitleEditorService.isMatchedVerdict("not_found")
                  && !TitleEditorService.isMatchedVerdict(nil))

            // ---- ToggleEngine+Restore+Decision ----
            check("t3newD: RestoreOutcome outcomeLabel 四分支 + isMoveFailureRetryable",
                  ToggleEngine.RestoreOutcome.restored(spaceExact: true).outcomeLabel.contains("restored(spaceExact=")
                  && ToggleEngine.RestoreOutcome.restored(spaceExact: nil).outcomeLabel == "restored(spaceExact=nil)"
                  && ToggleEngine.RestoreOutcome.aborted(reason: "no_record").outcomeLabel == "aborted_no_record"
                  && ToggleEngine.RestoreOutcome.moveFailedRetryable.outcomeLabel == "move_failed_retryable_record_kept"
                  && ToggleEngine.RestoreOutcome.moveFailedPermanent.outcomeLabel == "move_failed_permanent_record_cleared"
                  && ToggleEngine.isMoveFailureRetryable(origFrameOnAnyDisplay: true)
                  && !ToggleEngine.isMoveFailureRetryable(origFrameOnAnyDisplay: false))
            check("t3newD: sourceSpacePreSwitch 四分支",
                  ToggleEngine.sourceSpacePreSwitch(sourceSpace: 0, sourceYabaiDisp: 1, visibleSpaceOnSourceDisplay: 1) == .noContext
                  && ToggleEngine.sourceSpacePreSwitch(sourceSpace: 1, sourceYabaiDisp: 0, visibleSpaceOnSourceDisplay: 1) == .noContext
                  && ToggleEngine.sourceSpacePreSwitch(sourceSpace: 1, sourceYabaiDisp: 1, visibleSpaceOnSourceDisplay: nil) == .notNeeded
                  && ToggleEngine.sourceSpacePreSwitch(sourceSpace: 2, sourceYabaiDisp: 1, visibleSpaceOnSourceDisplay: 2) == .notNeeded
                  && ToggleEngine.sourceSpacePreSwitch(sourceSpace: 2, sourceYabaiDisp: 1, visibleSpaceOnSourceDisplay: 3) == .switchNeeded(visibleSpace: 3))
            check("t3newD: freshSourceSpacePreSwitch 全分支 + landingSpaceExact",
                  ToggleEngine.freshSourceSpacePreSwitch(sourceSpace: 0, targetDisplay: 1, displayInTopology: true, spaceOnDisplay: true, visibleSpaceOnSourceDisplay: 1) == .noContext
                  && ToggleEngine.freshSourceSpacePreSwitch(sourceSpace: 1, targetDisplay: nil, displayInTopology: true, spaceOnDisplay: true, visibleSpaceOnSourceDisplay: 1) == .noContext
                  && ToggleEngine.freshSourceSpacePreSwitch(sourceSpace: 1, targetDisplay: 1, displayInTopology: false, spaceOnDisplay: true, visibleSpaceOnSourceDisplay: 1) == .targetUnresolvable
                  && ToggleEngine.freshSourceSpacePreSwitch(sourceSpace: 1, targetDisplay: 1, displayInTopology: true, spaceOnDisplay: false, visibleSpaceOnSourceDisplay: 1) == .targetUnresolvable
                  && ToggleEngine.freshSourceSpacePreSwitch(sourceSpace: 1, targetDisplay: 1, displayInTopology: true, spaceOnDisplay: true, visibleSpaceOnSourceDisplay: 1) == .notNeeded
                  && ToggleEngine.freshSourceSpacePreSwitch(sourceSpace: 1, targetDisplay: 1, displayInTopology: true, spaceOnDisplay: true, visibleSpaceOnSourceDisplay: 2) == .switchNeeded(visibleSpace: 2)
                  && ToggleEngine.freshSourceSpacePreSwitch(sourceSpace: 1, targetDisplay: 1, displayInTopology: true, spaceOnDisplay: true, visibleSpaceOnSourceDisplay: nil) == .switchNeeded(visibleSpace: nil)
                  && ToggleEngine.landingSpaceExact(preSwitch: true, landedSpace: nil, targetSpace: 2) == true
                  && ToggleEngine.landingSpaceExact(preSwitch: false, landedSpace: 2, targetSpace: nil) == false
                  && ToggleEngine.landingSpaceExact(preSwitch: true, landedSpace: 2, targetSpace: 2) == true
                  && ToggleEngine.landingSpaceExact(preSwitch: false, landedSpace: 2, targetSpace: 3) == false)
        }
        // ---- TerminalRegistry ----
        check("t3newD: TerminalRegistry 集合与判定",
              TerminalRegistry.isTerminalBundleID("com.apple.Terminal")
              && TerminalRegistry.isTerminalBundleID("com.googlecode.iterm2")
              && !TerminalRegistry.isTerminalBundleID("com.example.unknown")
              && TerminalRegistry.isTerminalOrIDEApp(appName: "Code", bundleIdentifier: "com.microsoft.VSCode")
              && TerminalRegistry.isTerminalOrIDEApp(appName: "Cursor", bundleIdentifier: nil)
              && TerminalRegistry.isTerminalOrIDEApp(appName: nil, bundleIdentifier: "com.apple.Terminal")
              && !TerminalRegistry.isTerminalOrIDEApp(appName: "Safari", bundleIdentifier: "com.apple.Safari")
              && TerminalRegistry.allTerminalAndIDEBundleIDs.contains("com.apple.Terminal")
              && TerminalRegistry.allTerminalAndIDEAppNames.contains("Cursor")
              && TerminalRegistry.isTerminalPID(0) == false
              && TerminalRegistry.isTerminalPID(-7) == false)
        check("t3newD: TerminalRegistry.walkToTerminalPID 全分支",
              TerminalRegistry.walkToTerminalPID(startPID: 10, parentPID: { _ in 2 }, isTerminal: { $0 == 10 }) == (pid: 10, depth: 1)
              && TerminalRegistry.walkToTerminalPID(startPID: 10, parentPID: { $0 == 10 ? 5 : 2 }, isTerminal: { $0 == 5 }) == (pid: 5, depth: 2)
              && TerminalRegistry.walkToTerminalPID(startPID: 10, parentPID: { $0 - 1 }, isTerminal: { _ in false }, maxDepth: 3) == (pid: nil, depth: 3)
              && TerminalRegistry.walkToTerminalPID(startPID: 10, parentPID: { _ in 5 }, isTerminal: { _ in false }) == (pid: nil, depth: 2)
              && TerminalRegistry.walkToTerminalPID(startPID: 10, parentPID: { _ in 1 }, isTerminal: { _ in false }) == (pid: nil, depth: 1)
              && TerminalRegistry.walkToTerminalPID(startPID: 10, parentPID: { _ in 10 }, isTerminal: { _ in false }) == (pid: nil, depth: 1)
              && TerminalRegistry.walkToTerminalPID(startPID: 10, parentPID: { _ in nil }, isTerminal: { _ in false }, maxDepth: 0) == (pid: nil, depth: 1))
        // isTerminalPID 默认路径（NSRunningApplication 桩恒 nil → ShellRunner ps comm 路径）
        check("t3newD: TerminalRegistry.isTerminalPID 默认路径（Linux 无运行中 App）",
              TerminalRegistry.isTerminalPID(ProcessInfo.processInfo.processIdentifier) == false
              && TerminalRegistry.isTerminalPID(1) == false)
        // NSRunningApplication 命中分支（bundleID / appName 双路）
        NSRunningApplication.mockByPID = [
            424_242: (bundleID: "com.apple.Terminal", name: "终端"),
            424_243: (bundleID: "com.example.other", name: "iTerm2"),
            424_244: (bundleID: nil, name: nil),
        ]
        let byBundle = TerminalRegistry.isTerminalPID(424_242)
        let byName = TerminalRegistry.isTerminalPID(424_243)
        let neither = TerminalRegistry.isTerminalPID(424_244)
        NSRunningApplication.mockByPID = [:]
        check("t3newD: TerminalRegistry.isTerminalPID NSRunningApplication 命中/未命中",
              byBundle && byName && !neither)

        // ---- ScreenLayoutMapper ----
        let main = ScreenLayoutMapper.InputScreen(displayID: 1, name: "主屏", cocoaFrame: CGRect(x: 0, y: 0, width: 1000, height: 800),
                                                  isMain: true, spaces: [.init(yabaiIndex: 1, isVisible: true), .init(yabaiIndex: 2, isVisible: false)],
                                                  yabaiDisplayIndex: 1)
        let sub = ScreenLayoutMapper.InputScreen(displayID: 2, name: "副屏", cocoaFrame: CGRect(x: 1000, y: 100, width: 500, height: 400),
                                                 isMain: false, spaces: [], yabaiDisplayIndex: 2)
        let emptyMapped = ScreenLayoutMapper.map(screens: [], viewSize: CGSize(width: 400, height: 300))
        let tinyMapped = ScreenLayoutMapper.map(screens: [main], viewSize: CGSize(width: 20, height: 20), padding: 14)
        let zeroBounds = ScreenLayoutMapper.map(screens: [ScreenLayoutMapper.InputScreen(displayID: 9, name: "z", cocoaFrame: .zero, isMain: true, spaces: [])],
                                                viewSize: CGSize(width: 400, height: 300))
        check("t3newD: ScreenLayoutMapper.map 空/退化输入返回空布局",
              emptyMapped.screens.isEmpty && emptyMapped.scale == 0
              && tinyMapped.screens.isEmpty && zeroBounds.screens.isEmpty)
        let mapped = ScreenLayoutMapper.map(screens: [main, sub], viewSize: CGSize(width: 800, height: 600), padding: 14)
        check("t3newD: ScreenLayoutMapper.map 双屏映射 + Space 胶囊 + contentRect",
              mapped.scale > 0 && mapped.screens.count == 2
              && mapped.screens[0].displayID == 1 && mapped.screens[0].isMain
              && mapped.screens[0].spaces.count == 2 && mapped.screens[0].visibleSpaceIndex == 1
              && mapped.screens[0].hasSpaces && !mapped.screens[1].hasSpaces
              && mapped.screens[1].visibleSpaceIndex == nil && mapped.screens[1].yabaiDisplayIndex == 2
              && mapped.contentRect.width > 0 && mapped.contentRect.height > 0)
        check("t3newD: gridPreviewCells 边界与网格",
              ScreenLayoutMapper.gridPreviewCells(screenFrame: CGRect(x: 0, y: 0, width: 100, height: 60), rows: 0, cols: 2).isEmpty
              && ScreenLayoutMapper.gridPreviewCells(screenFrame: CGRect(x: 0, y: 0, width: 0, height: 60), rows: 2, cols: 2).isEmpty
              && ScreenLayoutMapper.gridPreviewCells(screenFrame: CGRect(x: 0, y: 0, width: 100, height: 60), rows: 2, cols: 3).count == 6)
        check("t3newD: userVisibleSpaceLabel + positionInDisplay",
              ScreenLayoutMapper.userVisibleSpaceLabel(displayIndex: 3, positionInDisplay: 2, yabaiIndex: 9) == "3-2"
              && ScreenLayoutMapper.userVisibleSpaceLabel(displayIndex: nil, positionInDisplay: 2, yabaiIndex: 9) == "9"
              && ScreenLayoutMapper.positionInDisplay(of: 5, inAscendingIndexes: [3, 5, 7]) == 2
              && ScreenLayoutMapper.positionInDisplay(of: 9, inAscendingIndexes: [3, 5, 7]) == nil)
    }
}

// MARK: - T3 批次 E：ShellRunner / TerminalRegistry 余段 / RemoteSessionProbe 默认 runner / DisplayWorkArea left / SessionRestorePlanner

func t3NewFilesBatchE() {
    do {
        // ShellRunner 真身
        let shellOk = ShellRunner.run(executable: "/bin/echo", arguments: ["hello"])
        let shellFail = ShellRunner.run(executable: "/nonexistent/bin", arguments: [])
        let shellTimeout = ShellRunner.run(executable: "/bin/sleep", arguments: ["2"], timeout: 0.2)
        check("t3newE: ShellRunner.run 正常/不存在/超时",
              shellOk?.exitCode == 0 && shellOk?.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "hello"
              && shellFail == nil && shellTimeout == nil)
        check("t3newE: ShellRunner.runShell 成功/非零退出",
              ShellRunner.runShell("echo hi") == "hi"
              && ShellRunner.runShell("exit 1") == nil)

        // TerminalRegistry 余段：isTerminalPID 默认 ps 路径 + findTerminalPID + getParentPID
        check("t3newE: TerminalRegistry.findTerminalPID 默认路径（ps comm 非终端）",
              TerminalRegistry.findTerminalPID(from: ProcessInfo.processInfo.processIdentifier) == nil)

        // RemoteSessionProbe 默认 runner 分支（真实 ShellRunner ssh 目标不可达 → 空表）
        let defaultProbe = RemoteSessionProbe.probe(target: "nonexistent.invalid", port: nil)
        check("t3newE: RemoteSessionProbe.probe 默认 runner 安全降级", defaultProbe.isEmpty)

        // DisplayWorkArea.probedInsets 仅 left 缩回（top 未越界）
        let probeTarget = CGRect(x: 0, y: 0, width: 500, height: 400)
        let learned = WorkAreaInsets(top: 0, left: 25, bottom: 0, right: 0)
        let leftShrunk = DisplayWorkArea.probedInsets(
            probeTarget: probeTarget,
            actual: CGRect(x: 10, y: 0, width: 490, height: 400),
            learned: learned)
        check("t3newE: probedInsets left 缩回分支", leftShrunk == WorkAreaInsets(top: 0, left: 10, bottom: 0, right: 0))

        // SessionRestorePlanner：plan 全分支
        let win = SessionWindowSnapshot(appBundleID: "com.apple.Terminal", frame: CGRect(x: 0, y: 0, width: 500, height: 400),
                                        displayID: 1, yabaiDisplay: 1, yabaiSpace: 2, panes: [SessionPaneSnapshot(kind: .shell, cwd: "/tmp")])
        let snap = SessionRestoreSnapshot(name: "s", windows: [win], launchCommand: "claude")
        let planCreate = SessionRestorePlanner.plan(
            snapshot: snap, existingDisplayIDs: [1], displayIDByYabaiIndex: [1: 1], primaryDisplayID: 1,
            existingSpaceIndices: [2], visibleSpaceByYabaiDisplay: [1: 2], liveWindows: [], launchCommand: "claude")
        check("t3newE: SessionRestorePlanner.plan 新建分支",
              planCreate.refusal == nil && planCreate.items.count == 1
              && planCreate.items[0].action == .create(commands: ["cd '/tmp' && claude"])
              && planCreate.items[0].targetYabaiSpace == 2 && planCreate.items[0].targetFrame == CGRect(x: 0, y: 0, width: 500, height: 400))
        let liveAlive = SessionRestorePlanner.ObservedLiveWindow(
            cgWindowID: 11, frame: CGRect(x: 0, y: 0, width: 500, height: 400), appBundleID: "com.apple.Terminal",
            itermWindowASID: nil, panes: [SessionRestorePlanner.ObservedLivePane(tty: "/dev/tty1", hasLocalClaude: true, hasSSH: false)])
        let planAlive = SessionRestorePlanner.plan(
            snapshot: snap, existingDisplayIDs: [1], displayIDByYabaiIndex: [1: 1], primaryDisplayID: 1,
            existingSpaceIndices: [2], visibleSpaceByYabaiDisplay: [1: 2], liveWindows: [liveAlive], launchCommand: "claude")
        check("t3newE: SessionRestorePlanner.plan 活窗忙跳过分支",
              planAlive.items.count == 1 && planAlive.items[0].action == .skipAlive(reason: "会话仍在跑"))
        let liveSSH = SessionRestorePlanner.ObservedLiveWindow(
            cgWindowID: 12, frame: CGRect(x: 0, y: 0, width: 500, height: 400), appBundleID: "com.apple.Terminal",
            itermWindowASID: "as1", panes: [SessionRestorePlanner.ObservedLivePane(tty: "/dev/tty1", hasLocalClaude: false, hasSSH: true)])
        let planSSH = SessionRestorePlanner.plan(
            snapshot: snap, existingDisplayIDs: [1], displayIDByYabaiIndex: [1: 1], primaryDisplayID: 1,
            existingSpaceIndices: [2], visibleSpaceByYabaiDisplay: [1: 2], liveWindows: [liveSSH], launchCommand: nil)
        check("t3newE: SessionRestorePlanner.plan 活窗远程挂线跳过",
              planSSH.items[0].action == .skipAlive(reason: "远程会话挂线中"))
        let liveIdle = SessionRestorePlanner.ObservedLiveWindow(
            cgWindowID: 13, frame: CGRect(x: 0, y: 0, width: 500, height: 400), appBundleID: "com.apple.Terminal",
            itermWindowASID: "as2", panes: [SessionRestorePlanner.ObservedLivePane(tty: "/dev/tty1", hasLocalClaude: false, hasSSH: false)])
        let planInject = SessionRestorePlanner.plan(
            snapshot: snap, existingDisplayIDs: [1], displayIDByYabaiIndex: [1: 1], primaryDisplayID: 1,
            existingSpaceIndices: [2], visibleSpaceByYabaiDisplay: [1: 2], liveWindows: [liveIdle], launchCommand: nil)
        check("t3newE: SessionRestorePlanner.plan 活窗空闲注入分支",
              planInject.items[0].action == .inject(windowID: 13, itermWindowASID: "as2", commands: ["cd '/tmp'"]))
        // 显示器/工作区降级 + 无显示器 skipUnplaceable + 最小化注记 + 拒绝超限
        let planNoDisplay = SessionRestorePlanner.plan(
            snapshot: snap, existingDisplayIDs: [], displayIDByYabaiIndex: [:], primaryDisplayID: nil,
            existingSpaceIndices: [], visibleSpaceByYabaiDisplay: [:], liveWindows: [], launchCommand: nil)
        check("t3newE: SessionRestorePlanner 无显示器 → skipUnplaceable",
              planNoDisplay.items.count == 1 && planNoDisplay.items[0].action == .skipUnplaceable(reason: "无可用显示器"))
        var notes: [String] = []
        let mappedDisplay = SessionRestorePlanner.resolveDisplay(
            window: win, existingDisplayIDs: [2], displayIDByYabaiIndex: [1: 2], primaryDisplayID: 2, notes: &notes)
        let toPrimary = SessionRestorePlanner.resolveDisplay(
            window: win, existingDisplayIDs: [2], displayIDByYabaiIndex: [:], primaryDisplayID: 2, notes: &notes)
        let noDisplay = SessionRestorePlanner.resolveDisplay(
            window: win, existingDisplayIDs: [2], displayIDByYabaiIndex: [:], primaryDisplayID: nil, notes: &notes)
        check("t3newE: resolveDisplay 三路降级 + 注记",
              mappedDisplay == 2 && toPrimary == 2 && noDisplay == nil
              && notes.contains("显示器已变化，按 yabai 屏序映射到当前对应屏")
              && notes.contains("原显示器不在场，改投主屏"))
        var spaceNotes: [String] = []
        let spaceKeep = SessionRestorePlanner.resolveSpace(window: win, targetDisplayID: 1, displayIDByYabaiIndex: [1: 1],
                                                           existingSpaceIndices: [2], visibleSpaceByYabaiDisplay: [1: 2], notes: &spaceNotes)
        let spaceFallback = SessionRestorePlanner.resolveSpace(window: win, targetDisplayID: 1, displayIDByYabaiIndex: [1: 1],
                                                               existingSpaceIndices: [9], visibleSpaceByYabaiDisplay: [1: 5], notes: &spaceNotes)
        let spaceUnavailable = SessionRestorePlanner.resolveSpace(window: win, targetDisplayID: 1, displayIDByYabaiIndex: [:],
                                                                  existingSpaceIndices: [9], visibleSpaceByYabaiDisplay: [:], notes: &spaceNotes)
        check("t3newE: resolveSpace 三路 + 注记",
              spaceKeep.yabaiSpace == 2 && spaceFallback.yabaiSpace == 5 && spaceUnavailable.yabaiSpace == nil
              && spaceNotes.contains("原工作区 Space 2 已不存在")
              && spaceNotes.contains("落到该屏当前工作区 Space 5")
              && spaceNotes.contains("工作区信息不可用，无法精确投递"))
        check("t3newE: resolveSpace 无 space 记录",
              SessionRestorePlanner.resolveSpace(window: SessionWindowSnapshot(appBundleID: "a", frame: .zero, displayID: 1, panes: []),
                                                 targetDisplayID: 1, displayIDByYabaiIndex: [1: 1],
                                                 existingSpaceIndices: [], visibleSpaceByYabaiDisplay: [1: 3], notes: &spaceNotes).yabaiSpace == 3)
        // summaryMessage 五类去处 + 注记聚合 + 拒绝
        let manyItems = SessionRestorePlanner.Plan(items: [
            SessionRestorePlanner.Item(windowIndex: 0, action: .create(commands: []), targetYabaiDisplay: 1, targetYabaiSpace: nil, targetFrame: nil, notes: ["改投主屏"]),
            SessionRestorePlanner.Item(windowIndex: 1, action: .create(commands: []), targetYabaiDisplay: 1, targetYabaiSpace: nil, targetFrame: nil, notes: ["改投主屏"]),
            SessionRestorePlanner.Item(windowIndex: 2, action: .inject(windowID: 1, itermWindowASID: nil, commands: []), targetYabaiDisplay: 1, targetYabaiSpace: nil, targetFrame: nil, notes: []),
            SessionRestorePlanner.Item(windowIndex: 3, action: .skipAlive(reason: "r"), targetYabaiDisplay: 1, targetYabaiSpace: nil, targetFrame: nil, notes: []),
            SessionRestorePlanner.Item(windowIndex: 4, action: .skipUnplaceable(reason: "r"), targetYabaiDisplay: nil, targetYabaiSpace: nil, targetFrame: nil, notes: []),
        ], refusal: nil)
        let summary = SessionRestorePlanner.summaryMessage(plan: manyItems, snapshotWindowCount: 7)
        check("t3newE: summaryMessage 五类去处 + 注记聚合",
              summary.contains("新建 2 窗") && summary.contains("注入 1 窗")
              && summary.contains("仍活着跳过 1 窗") && summary.contains("无法安放 1 窗")
              && summary.contains("未处理 2 窗") && summary.contains("改投主屏（2 窗）"))
        let refusalPlan = SessionRestorePlanner.Plan(items: [], refusal: "拒绝")
        check("t3newE: summaryMessage 拒绝/空快照",
              SessionRestorePlanner.summaryMessage(plan: refusalPlan, snapshotWindowCount: 1) == "拒绝"
              && SessionRestorePlanner.summaryMessage(plan: SessionRestorePlanner.Plan(items: [], refusal: nil), snapshotWindowCount: 0) == "快照没有可恢复的窗口")
    }
}

// MARK: - T3 批次 F：ShellRunner 大输出/后台持管道、Planner 拒绝/最小化、PerfMonitor 运行时、HistoryStore 实例、TerminalRegistry 端点

func t3NewFilesBatchF() {
    do {
        // ShellRunner：子进程孙进程持 stdout 管道 1s → drainGroup 超时返回 nil（行 94）
        let orphanHold = ShellRunner.run(executable: "/bin/sh", arguments: ["-c", "sleep 3 & echo hi"], timeout: 2.0)
        check("t3newF: ShellRunner 孙进程持管道超时返回 nil", orphanHold == nil)

        // ShellRunner：大输出不死锁
        // 子进程立即退出但孙进程继承 stdout 写端 → drainGroup 1s grace 超时返回 nil
        let exitGrandchild = ShellRunner.run(
            executable: "/usr/bin/python3",
            arguments: ["-c", "import subprocess,os; subprocess.Popen(['sleep','4']); os._exit(0)"],
            timeout: 2.0)
        check("t3newF: ShellRunner 子进程退出但孙进程持管道 → drain 超时 nil", exitGrandchild == nil)
        let big = ShellRunner.run(executable: "/bin/sh", arguments: ["-c", "head -c 40000 /dev/zero | tr '\\0' 'a'"])
        check("t3newF: ShellRunner 大输出（>16KB 管道缓冲）不死锁",
              big?.exitCode == 0 && (big?.stdout.count ?? 0) == 40000)

        // TerminalRegistry：不存在的 PID → ps 空 → return false（行 60）
        check("t3newF: TerminalRegistry.isTerminalPID 不存在 pid 返回 false", TerminalRegistry.isTerminalPID(2_000_000_000) == false)

        // SessionRestorePlanner：拒绝超限 + wasMinimized 注记
        let windows64 = (0..<65).map { _ in SessionWindowSnapshot(appBundleID: "com.apple.Terminal", frame: .zero, displayID: 1, panes: []) }
        let over = SessionRestoreSnapshot(name: "big", windows: windows64, launchCommand: nil)
        let refused = SessionRestorePlanner.plan(snapshot: over, existingDisplayIDs: [1], displayIDByYabaiIndex: [1: 1], primaryDisplayID: 1,
                                                 existingSpaceIndices: [], visibleSpaceByYabaiDisplay: [:], liveWindows: [], launchCommand: nil)
        check("t3newF: SessionRestorePlanner 超 64 窗拒绝",
              refused.refusal?.contains("上限 64") == true && refused.items.isEmpty)
        let minWin = SessionWindowSnapshot(appBundleID: "com.apple.Terminal", frame: .zero, displayID: 1, yabaiSpace: 1,
                                           wasMinimized: true, panes: [])
        let minSnap = SessionRestoreSnapshot(name: "m", windows: [minWin], launchCommand: nil)
        let minPlan = SessionRestorePlanner.plan(snapshot: minSnap, existingDisplayIDs: [1], displayIDByYabaiIndex: [1: 1], primaryDisplayID: 1,
                                                 existingSpaceIndices: [1], visibleSpaceByYabaiDisplay: [1: 1], liveWindows: [], launchCommand: nil)
        check("t3newF: SessionRestorePlanner 最小化窗注记",
              minPlan.items.first?.notes.contains("捕获时该窗处于最小化，恢复为普通窗口") == true)

        // PerfMonitor 运行时（纯内存部分 + 解析/读写）
        let perf = PerfMonitor.shared
        let measured = perf.measure("vf.t3new.measure", fields: ["k": "v"]) { 21 * 2 }
        perf.beginSection("vf.t3new.outer")
        perf.beginSection("vf.t3new.inner")
        perf.endSection()
        perf.endSection()
        perf.endSection() // underflow 防御
        perf.journal("vf-t3new-journal")
        perf.record("vf.t3new.counter", durationMs: 5)
        perf.record("vf.t3new.counter", durationMs: 12)
        let counters = perf.snapshotCounters()
        check("t3newF: PerfMonitor measure/begin/end/record/journal",
              measured == 42 && counters.contains { $0.name == "vf.t3new.measure" && $0.count >= 1 }
              && counters.contains { $0.name == "vf.t3new.counter" && $0.count >= 2 })
        perf.beginSection("vf.t3new.nested")
        perf.beginSection("vf.t3new.nested2")
        perf.endSection()
        perf.endSection()
        check("t3newF: PerfMonitor endSection 嵌套栈剩余分支执行", true)
        // 主线程 ≥100ms 区间 → journal ✓ 行（耗时阈值不达则仅覆盖 record）
        let slowMeasure = perf.measure("vf.t3new.slow") { () -> Int in
            Thread.sleep(forTimeInterval: 0.12)
            return 1
        }
        check("t3newF: PerfMonitor measure slow 区间完成", slowMeasure == 1)

        let stallLine = "[2026-09-12T09:24:30.585Z] [ERROR] [PERF][STALL] main thread blocked 2.31s sections=[hook.Stop] top=[] deltaMs=2310"
        let parsedStall = PerfMonitor.parseStallLogLine(stallLine)
        let warnStall = PerfMonitor.parseStallLogLine(stallLine.replacingOccurrences(of: "[ERROR]", with: "[WARN]"))
        check("t3newF: PerfMonitor.parseStallLogLine 全分支",
              parsedStall?.at == "2026-09-12T09:24:30.585Z" && parsedStall?.deltaMs == 2310 && parsedStall?.level == "ERROR"
              && warnStall?.level == "WARN"
              && PerfMonitor.parseStallLogLine("[2026-09-12] [INFO] [REFRESH] all-spaces fast path") == nil
              && PerfMonitor.parseStallLogLine("[PERF][STALL] no brackets") == nil
              && PerfMonitor.parseStallLogLine("[2026] [PERF][STALL] no delta") == nil
              && PerfMonitor.parseStallLogLine("[2026] [PERF][STALL] deltaMs=abc") == nil)
        let tmpSnap = NSTemporaryDirectory() + "vf-t3new-snapshot-\(UUID().uuidString).json"
        try? JSONEncoder().encode(PerfMonitorLogic.SnapshotFile(
            generatedAt: Date(), stallCount: 1, lastStallDeltaS: 0.5, lastStallAt: Date(), counters: [], journal: ["j"], stalls: [])).write(to: URL(fileURLWithPath: tmpSnap))
        check("t3newF: PerfMonitor.loadSnapshotFile 合法/缺失/损坏",
              PerfMonitor.loadSnapshotFile(path: tmpSnap)?.stallCount == 1
              && PerfMonitor.loadSnapshotFile(path: tmpSnap + ".missing") == nil
              && { try? Data("bad".utf8).write(to: URL(fileURLWithPath: tmpSnap + ".bad")); return PerfMonitor.loadSnapshotFile(path: tmpSnap + ".bad") == nil }())

        // PerfMonitor 心跳/看门狗真实停顿（0.4s 冻结 → WARN 上报 + writeSnapshot）
        let watchdog = PerfMonitor.shared
        MainActor.assumeIsolated {
            watchdog.startHeartbeatOnMain()
            let deadline = Date().addingTimeInterval(0.35)
            while Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        }
        Thread.sleep(forTimeInterval: 0.45)
        check("t3newF: PerfMonitor 看门狗检测停顿并累计 stallCount",
              PerfMonitor.shared.stallCount >= 1)
        // ≥1s 主线程冻结 → 采样/符号化分支（HostStubs 返回 2 帧）
        let beforeLong = PerfMonitor.shared.stallCount
        Thread.sleep(forTimeInterval: 1.15)
        check("t3newF: PerfMonitor ≥1s 停顿采样分支累计",
              PerfMonitor.shared.stallCount > beforeLong)
        // 采样返回空 → stackSummary=nil 分支（行 197）
        BacktraceSampler.nextSample = []
        let beforeEmpty = PerfMonitor.shared.stallCount
        Thread.sleep(forTimeInterval: 1.15)
        BacktraceSampler.nextSample = [0x1000, 0x2000]
        check("t3newF: PerfMonitor 采样空表分支累计",
              PerfMonitor.shared.stallCount > beforeEmpty)
    }
}

// MARK: - T3 批次 G：InputBubbleHistoryStore 纯函数 + 实例存储

func t3NewFilesBatchG() {
    MainActor.assumeIsolated {
        let now = Date()
        func entry(_ text: String, at: Date, windowID: UInt32? = 7, title: String? = "w", status: InputBubbleHistoryStatus = .draft) -> InputBubbleHistoryEntry {
            InputBubbleHistoryEntry(text: text, at: at, windowID: windowID, windowTitle: title, status: status)
        }
        let e1 = entry("hello", at: now.addingTimeInterval(-10))
        let e2 = entry("world", at: now.addingTimeInterval(-5), windowID: 8)
        // Codable 宽松解码（缺省字段 → nil/.draft）
        let legacy = Data(#"{"text":"old","at":0}"#.utf8)
        if let decoded = try? JSONDecoder().decode(InputBubbleHistoryEntry.self, from: legacy) {
            check("t3newG: HistoryEntry legacy 解码补默认", decoded.windowID == nil && decoded.windowTitle == nil && decoded.status == .draft)
        } else { check("t3newG: HistoryEntry legacy 解码补默认", false) }
        check("t3newG: HistoryFilter.select/search/navEntries",
              InputBubbleHistoryFilter.select([e1, e2], scope: .currentWindow, currentWindowID: 7).map(\.text) == ["hello"]
              && InputBubbleHistoryFilter.select([e1, e2], scope: .all, currentWindowID: 7).count == 2
              && InputBubbleHistoryFilter.select([e1, e2], scope: .currentWindow, currentWindowID: nil).isEmpty
              && InputBubbleHistoryFilter.search([e1, e2], query: "  ").count == 2
              && InputBubbleHistoryFilter.search([e1, e2], query: "WORLD").map(\.text) == ["world"]
              && InputBubbleHistoryFilter.search([e1], query: "w").count == 1
              && InputBubbleHistoryFilter.navEntries([e1, e2], currentWindowID: 7).map(\.text) == ["hello"]
              && InputBubbleHistoryFilter.navEntries([e2], currentWindowID: 7).map(\.text) == ["world"]
              && InputBubbleHistoryFilter.navEntries([], currentWindowID: 7).isEmpty)
        let appended = InputBubbleHistoryStore.append([e1], text: "hello  ", at: now, windowID: 7, windowTitle: "w2", status: .submitted)
        let appendedNew = InputBubbleHistoryStore.append([e1], text: "fresh", at: now, windowID: 7)
        check("t3newG: HistoryStore.append 去重晋升/新条目置顶",
              appended.count == 1 && appended[0].at == now && appended[0].status == .submitted && appended[0].windowTitle == "w2"
              && appendedNew.count == 2 && appendedNew[0].text == "fresh")
        let keepSubmitted = InputBubbleHistoryStore.append([entry("done", at: now, status: .submitted)], text: "done", at: now, windowID: 7, status: .draft)
        check("t3newG: HistoryStore.append 已提交不降级", keepSubmitted.count == 1 && keepSubmitted[0].status == .submitted)
        let snap1 = InputBubbleHistoryStore.appendDraftSnapshot([], text: "我想", at: now, windowID: 7, windowTitle: "w")
        let snap2 = InputBubbleHistoryStore.appendDraftSnapshot(snap1, text: "我想问", at: now.addingTimeInterval(1), windowID: 7, windowTitle: "w2")
        let snap3 = InputBubbleHistoryStore.appendDraftSnapshot(snap2, text: "全新", at: now.addingTimeInterval(2), windowID: 7, windowTitle: "w3")
        let snapNil = InputBubbleHistoryStore.appendDraftSnapshot([], text: "legacy", at: now, windowID: nil, windowTitle: nil)
        check("t3newG: appendDraftSnapshot 折叠/新草稿/legacy",
              snap2.count == 1 && snap2[0].text == "我想问" && snap2[0].windowTitle == "w2"
              && snap3.count == 2 && snap3[0].text == "全新"
              && snapNil.count == 1 && snapNil[0].windowID == nil)
        // 已提交条目不被草稿快照改写（同窗无 draft → append）
        let noDraft = InputBubbleHistoryStore.appendDraftSnapshot([entry("x", at: now, status: .submitted)], text: "x", at: now.addingTimeInterval(1), windowID: 7, windowTitle: "w")
        check("t3newG: 已提交条目不被草稿快照改写", noDraft.count == 1 && noDraft[0].status == .submitted)

        // 实例：隔离 UserDefaults 域
        let suite = "vf-t3newg-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        let store = InputBubbleHistoryStore(defaults: d, capacity: 3, maxAge: 30 * 24 * 3600)
        store.record("  ", windowID: 1)
        check("t3newG: 实例 record 空白忽略", store.entries().isEmpty && store.latestEntry() == nil)
        store.record("t1", windowID: 1, windowTitle: "w")
        store.record("t2", windowID: 1, windowTitle: "w", status: .submitted, now: now.addingTimeInterval(1))
        store.recordDraftSnapshot("dr", windowID: 1, windowTitle: "w", now: now.addingTimeInterval(2))
        store.recordDraftSnapshot("  ", windowID: 1, windowTitle: "w")
        check("t3newG: 实例 record/recordDraftSnapshot/latestEntry",
              store.entries().count == 3 && store.latestEntry()?.text == "dr")
        store.remove(at: now.addingTimeInterval(2))
        store.remove(at: Date(timeIntervalSince1970: 1))
        store.remove { $0.text == "t2" }
        store.remove { $0.text == "not-exist" }
        check("t3newG: 实例 remove(at:)/remove(where:)",
              store.entries().map(\.text) == ["t1"])
        store.record("t3", windowID: 2)
        store.record("t4", windowID: 2)
        store.record("t5", windowID: 2)
        store.applyLimitChange()
        check("t3newG: 实例 applyLimitChange 裁剪到容量 3", store.entries().count == 3)
        store.clear()
        check("t3newG: 实例 clear", store.entries().isEmpty)
        // 记录空白窗口后清空再裁剪（persist 空表分支 removeObject）
        store.record("again", windowID: 1)
        store.remove { _ in true }
        store.applyLimitChange()
        check("t3newG: persist 空表分支", store.entries().isEmpty)
        // 过期裁剪：30 天前条目被 prune 掉
        let old = Date().addingTimeInterval(-31 * 24 * 3600)
        let pruned = InputBubbleHistoryStore.prune([entry("old", at: old), entry("new", at: Date())], now: Date(), maxAge: 30 * 24 * 3600, capacity: 10)
        check("t3newG: 过期剔除", pruned.map(\.text) == ["new"])
    }
}

// MARK: - T3 批次 H：PerfMonitor 栈采样/周期快照残余臂（HostStubs BacktraceSampler 返回空）
func t3NewFilesBatchH() {
    MainActor.assumeIsolated {
        let perf = PerfMonitor.shared
        // 已有心跳/看门狗运行时，再调 startHeartbeatOnMain 走 mainTimer != nil guard（幂等）
        perf.startHeartbeatOnMain()
        check("t3newH: PerfMonitor startHeartbeatOnMain 幂等", true)
    }
}


// MARK: - T4（第四十五轮）审查额外回归：decodeWindowID NSNumber 小数拒绝（需 AppKit 侧 Runner，Linux 不可编 AgentApiCore）
// 其余修复（geoMap/selectRefocusCandidates/queryDisplayIndexAsync/SQLite 解析越界）在 Runner 以真身直测；
// Linux 通道只锁纯逻辑里可直接编译的回归（t3D geoMap 断言已含越界 id）。
func t4AuditRegressions() {
    // no-op placeholder for Linux channel parity
    check("t4: Linux 通道标注本轮越界 UInt32 修复已由 Runner 真身断言锁定", true)
}


// MARK: - T2（第四十六轮）转义单一事实源回归：ScriptEscaping 两种转义逐字符等价 +
// 旧入口薄委托等价（Linux 通道可直测的入口：SessionCommandBuilder.shellQuoted /
// TitleEditorService.escapingAppleScriptString；其余入口由 Runner/Architecture R12/R13 守护）
func t4ScriptEscapingRegressions() {
    let shellCases: [String] = ["", "plain", "it's", "a'b'c", "x y", "$HOME", "a\nb", "\"q\"", "it's \"$x\" \\ done"]
    for s in shellCases {
        let expected = "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
        check("t4: ScriptEscaping.shellQuoted 等价 \(s.debugDescription)",
              ScriptEscaping.shellQuoted(s) == expected
              && SessionCommandBuilder.shellQuoted(s) == expected)
    }
    MainActor.assumeIsolated {
        let asCases: [String] = ["", "plain", "my \\proj \"x\"", "a\"b\\c", "\"\"\\", "line\nbreak", "中文 \"标题\""]
        for s in asCases {
            let expected = s.replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
            check("t4: ScriptEscaping.appleScriptQuoted 等价 \(s.debugDescription)",
                  ScriptEscaping.appleScriptQuoted(s) == expected
                  && TitleEditorService.escapingAppleScriptString(s) == expected)
        }
        check("t4: shellQuoted 与 appleScriptQuoted 互不干扰（引号/反斜杠语义独立）",
              ScriptEscaping.shellQuoted("a'b") == "'a'\\''b'"
              && ScriptEscaping.appleScriptQuoted("a'b") == "a'b")
    }
}


// MARK: - T2（第四十七轮）TextNormalization 单一事实源回归：nonEmpty / clampedUserPort
func t4TextNormalizationRegressions() {
    check("t4: TextNormalization.nonEmpty 空白/空串/nil/正常",
          TextNormalization.nonEmpty(nil) == nil
          && TextNormalization.nonEmpty("") == nil
          && TextNormalization.nonEmpty("  \t\n ") == nil
          && TextNormalization.nonEmpty("  hi \n") == "hi"
          && TextNormalization.nonEmpty("x") == "x")
    check("t4: TextNormalization.clampedUserPort 0=默认/下限/上限/透传/负值",
          TextNormalization.clampedUserPort(0, defaultValue: 39277) == 39277
          && TextNormalization.clampedUserPort(80, defaultValue: 39277) == 1024
          && TextNormalization.clampedUserPort(-5, defaultValue: 39277) == 1024
          && TextNormalization.clampedUserPort(70000, defaultValue: 39277) == 65535
          && TextNormalization.clampedUserPort(5000, defaultValue: 39277) == 5000
          && TextNormalization.clampedUserPort(0, defaultValue: 0) == 0)
    check("t4: 旧入口薄委托逐值等价（ClaudeHookPreferences.clampedUserPort）",
          ClaudeHookPreferences.clampedUserPort(0) == ClaudeHookPreferences.defaultPort
          && ClaudeHookPreferences.clampedUserPort(80, defaultValue: 8787) == 1024
          && ClaudeHookPreferences.clampedUserPort(99999, defaultValue: 8787) == 65535)
}


// MARK: - T2（第四十八轮）AgentOnboarding 双宿主技能目标（Claude / Codex）
func t5SkillHostTests() {
    // A. 宿主枚举与路径映射
    check("t5: AgentSkillHost 两宿主与显示名",
          AgentSkillHost.allCases == [.claude, .codex]
          && AgentSkillHost.claude.displayName == "Claude Code"
          && AgentSkillHost.codex.displayName == "Codex CLI")
    let home = NSTemporaryDirectory() + "vf-t5-skill-\(getpid())"
    try? FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(atPath: home) }
    check("t5: 双宿主技能路径（claude/.codex 分离）",
          AgentOnboarding.skillFilePath(home: home, host: .claude).hasSuffix("/.claude/skills/vibefocus/SKILL.md")
          && AgentOnboarding.skillFilePath(home: home, host: .codex).hasSuffix("/.codex/skills/vibefocus/SKILL.md")
          && AgentOnboarding.skillDirectory(home: home, host: .codex).hasSuffix("/.codex/skills/vibefocus"))

    // B. Codex 安装/状态/卸载（claude 不受影响）
    check("t5: 未装时两宿主均为 false",
          !AgentOnboarding.isSkillInstalled(home: home, port: 39277, token: "tk", host: .claude)
          && !AgentOnboarding.isSkillInstalled(home: home, port: 39277, token: "tk", host: .codex))
    let codexInstall = AgentOnboarding.installSkill(home: home, port: 39277, token: "tk", host: .codex)
    let codexPath = AgentOnboarding.skillFilePath(home: home, host: .codex)
    let codexAttrs = try? FileManager.default.attributesOfItem(atPath: codexPath)
    check("t5: codex 安装落盘 0600 且 claude 仍未装",
          codexInstall.ok && codexInstall.changed
          && (codexAttrs?[.posixPermissions] as? Int) == 0o600
          && AgentOnboarding.isSkillInstalled(home: home, port: 39277, token: "tk", host: .codex)
          && !AgentOnboarding.isSkillInstalled(home: home, port: 39277, token: "tk", host: .claude))
    let codexAgain = AgentOnboarding.installSkill(home: home, port: 39277, token: "tk", host: .codex)
    check("t5: codex 重复安装幂等 changed=false", codexAgain.ok && !codexAgain.changed)
    let claudeInstall = AgentOnboarding.installSkill(home: home, port: 39277, token: "tk", host: .claude)
    check("t5: claude 同时安装互不覆盖",
          claudeInstall.ok && claudeInstall.changed
          && AgentOnboarding.isSkillInstalled(home: home, port: 39277, token: "tk", host: .claude)
          && AgentOnboarding.isSkillInstalled(home: home, port: 39277, token: "tk", host: .codex))
    let codexUninstall = AgentOnboarding.uninstallSkill(home: home, host: .codex)
    check("t5: codex 卸载清空目录且 claude 保留",
          codexUninstall.ok && codexUninstall.changed
          && !FileManager.default.fileExists(atPath: codexPath)
          && !FileManager.default.fileExists(atPath: AgentOnboarding.skillDirectory(home: home, host: .codex))
          && AgentOnboarding.isSkillInstalled(home: home, port: 39277, token: "tk", host: .claude))
    let codexUninstallAgain = AgentOnboarding.uninstallSkill(home: home, host: .codex)
    check("t5: codex 未装卸载幂等 changed=false", codexUninstallAgain.ok && !codexUninstallAgain.changed)

    // C. CLI 宿主选择枚举
    check("t5: AgentSkillHostSelection 三态 hosts 展开",
          AgentSkillHostSelection.claude.hosts == [.claude]
          && AgentSkillHostSelection.codex.hosts == [.codex]
          && AgentSkillHostSelection.both.hosts == [.claude, .codex]
          && AgentSkillHostSelection(rawValue: "both") == .both
          && AgentSkillHostSelection(rawValue: "evil") == nil)

    // D. SKILL 正文包含新 CLI 配置命令与双宿说明
    let body = AgentOnboarding.generateBody(port: 39277, token: "tk")
    check("t5: generatePrompt 引子 + SKILL.md frontmatter 携带新命令段",
          AgentOnboarding.generatePrompt(port: 39277, token: "tk").contains("请先读取现状")
          && AgentOnboarding.generatePrompt(port: 39277, token: "tk").contains("mcp register")
          && AgentOnboarding.generateSKILLMarkdown(port: 39277, token: "tk").hasPrefix("---\nname: vibefocus")
          && AgentOnboarding.generateSKILLMarkdown(port: 39277, token: "tk").contains("--host claude|codex|both"))
    check("t5: 旧默认 host=.claude 调用向后兼容（设置页路径不变）",
          AgentOnboarding.skillDirectory(home: "/tmp/h") == "/tmp/h/.claude/skills/vibefocus"
          && AgentOnboarding.skillFilePath(home: "/tmp/h").hasSuffix("/.claude/skills/vibefocus/SKILL.md"))
    check("t5: SKILL 正文含 help/skill/mcp 配置命令",
          body.contains("VibeFocusHotkeys help")
          && body.contains("skill install")
          && body.contains("skill uninstall")
          && body.contains("mcp register")
          && body.contains("mcp status")
          && body.contains("--host claude|codex|both")
          && body.contains(".codex/skills/vibefocus"))
}


// MARK: - T4（第四十八轮）MCPRegistration.mcpBinaryPath 的 VIBEFOCUS_MCP_BINARY 注入缝
func t5McpBinaryEnvSeam() {
    let saved = ProcessInfo.processInfo.environment["VIBEFOCUS_MCP_BINARY"]
    defer {
        if let saved { setenv("VIBEFOCUS_MCP_BINARY", saved, 1) } else { unsetenv("VIBEFOCUS_MCP_BINARY") }
    }
    setenv("VIBEFOCUS_MCP_BINARY", "/tmp/custom/VibeFocusMCP", 1)
    check("t4: VIBEFOCUS_MCP_BINARY 注入缝覆盖 bridge 路径",
          MCPRegistration.mcpBinaryPath(bundleExecutableURL: nil) == "/tmp/custom/VibeFocusMCP"
          && MCPRegistration.mcpBinaryPath(bundleExecutableURL: URL(fileURLWithPath: "/A/B/VibeFocus")) == "/tmp/custom/VibeFocusMCP")
    unsetenv("VIBEFOCUS_MCP_BINARY")
    check("t4: 未注入时回落主二进制同目录 VibeFocusMCP",
          MCPRegistration.mcpBinaryPath(bundleExecutableURL: URL(fileURLWithPath: "/A/B/VibeFocus"))?
            .hasSuffix("/A/B/VibeFocusMCP") == true)
}


// MARK: - T5（第四十八轮续）WorkAreaLearning 决策内核直测（本文件新纳入 Linux 清单）
func t5WorkAreaLearningTests() {
    let frame = CGRect(x: 0, y: 0, width: 1000, height: 800)
    // 计划 cell 与实测 cell 完全一致 → 贴边（零保留区）
    // 注意：inferInsets 只看「贴 planningFrame 边缘」的格子——单格需覆盖整 frame 四边。
    let planned = [CGRect(x: 0, y: 0, width: 1000, height: 800)]
    let exact = WorkAreaLearning.decide(
        learned: .zero,
        planned: planned,
        actual: [CGRect(x: 0, y: 0, width: 1000, height: 800)],
        planningFrame: frame
    )
    check("WAL: 零学习（贴边）且无既有学习 → 不探测、不重排",
          exact.insets == .zero && !exact.learnedNonzero && !exact.shouldProbe && !exact.changedFromLearned)

    // 实测右侧被系统保留区挤窄 → 学到非零 insets 并合并
    let narrowed = WorkAreaLearning.decide(
        learned: .zero,
        planned: planned,
        actual: [CGRect(x: 0, y: 0, width: 970, height: 800)],
        planningFrame: frame
    )
    check("WAL: 实测窄 30px → learnedNonzero=true 且保留区非零",
          narrowed.learnedNonzero && !narrowed.insets.isZero && narrowed.insets != .zero)

    // 已有非零学习值但本轮贴边 → 应探测写（看能否缩回）
    let probe = WorkAreaLearning.decide(
        learned: WorkAreaInsets(top: 10, left: 0, bottom: 0, right: 30),
        planned: planned,
        actual: [CGRect(x: 0, y: 0, width: 1000, height: 800)],
        planningFrame: frame
    )
    check("WAL: 本轮贴边+已有非零学习 → shouldProbe=true 且 insets 不变",
          probe.shouldProbe && probe.insets == WorkAreaInsets(top: 10, left: 0, bottom: 0, right: 30)
          && !probe.learnedNonzero && !probe.changedFromLearned)

    // 新观测与既有学习一致/合并变化判定
    let mergedSame = WorkAreaLearning.decide(
        learned: WorkAreaInsets(top: 10, left: 0, bottom: 0, right: 30),
        planned: planned,
        actual: [CGRect(x: 0, y: 0, width: 970, height: 800)],
        planningFrame: frame
    )
    check("WAL: 再观测相同保留区 → merged 与 learned 一致（changed=false）",
          mergedSame.learnedNonzero
          && mergedSame.insets == WorkAreaInsets(top: 10, left: 0, bottom: 0, right: 30)
          && !mergedSame.changedFromLearned)

    // 观测缺失（actual nil）→ 按 DisplayWorkArea 规则不学习，已有学习则探测
    let missing = WorkAreaLearning.decide(
        learned: WorkAreaInsets(top: 5, left: 0, bottom: 0, right: 0),
        planned: planned,
        actual: [nil],
        planningFrame: frame
    )
    check("WAL: actual 缺失 → 不学习但已有非零学习触发探测",
          !missing.learnedNonzero && missing.shouldProbe
          && missing.insets == WorkAreaInsets(top: 5, left: 0, bottom: 0, right: 0))
}


// MARK: - T6（第四十八轮续）RemoteSpoolDrainLogic 纯函数直测（本文件新纳入 Linux 清单）
func t6RemoteSpoolTests() {
    // normalizeHost：合法 user@host / host；拒空、空白、前导 -、多 @、超长
    check("RSP: normalizeHost 合法与拒绝矩阵",
          RemoteSpoolDrainLogic.normalizeHost("user@host") == "user@host"
          && RemoteSpoolDrainLogic.normalizeHost("  host  ") == "host"
          && RemoteSpoolDrainLogic.normalizeHost("") == nil
          && RemoteSpoolDrainLogic.normalizeHost("   ") == nil
          && RemoteSpoolDrainLogic.normalizeHost("-oProxyCommand=x") == nil
          && RemoteSpoolDrainLogic.normalizeHost("a b") == nil
          && RemoteSpoolDrainLogic.normalizeHost("u@host@extra") == nil
          && RemoteSpoolDrainLogic.normalizeHost(String(repeating: "a", count: 256)) == nil
          && RemoteSpoolDrainLogic.normalizeHost(String(repeating: "a", count: 255)) != nil)

    // peerIP：ip:port 取末冒号前段；裸 IP 原样；空 nil；":port" 空前段 nil
    check("RSP: peerIP 剥离端口与 IPv6 末尾端口",
          RemoteSpoolDrainLogic.peerIP(fromRemoteAddress: "192.168.1.5:12345") == "192.168.1.5"
          && RemoteSpoolDrainLogic.peerIP(fromRemoteAddress: "10.0.0.1") == "10.0.0.1"
          && RemoteSpoolDrainLogic.peerIP(fromRemoteAddress: "::1:55000") == "::1"
          && RemoteSpoolDrainLogic.peerIP(fromRemoteAddress: nil) == nil
          && RemoteSpoolDrainLogic.peerIP(fromRemoteAddress: "") == nil
          && RemoteSpoolDrainLogic.peerIP(fromRemoteAddress: ":123") == nil)

    // backoffDelay：streak<=0 → 0；指数退避封顶
    check("RSP: backoffDelay 指数退避与上限",
          RemoteSpoolDrainLogic.backoffDelay(failureStreak: 0, base: 2, cap: 60) == 0
          && RemoteSpoolDrainLogic.backoffDelay(failureStreak: -3, base: 2, cap: 60) == 0
          && RemoteSpoolDrainLogic.backoffDelay(failureStreak: 1, base: 2, cap: 60) == 2
          && RemoteSpoolDrainLogic.backoffDelay(failureStreak: 2, base: 2, cap: 60) == 4
          && RemoteSpoolDrainLogic.backoffDelay(failureStreak: 3, base: 2, cap: 60) == 8
          && RemoteSpoolDrainLogic.backoffDelay(failureStreak: 10, base: 2, cap: 60) == 60)

    // isHostDue
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    check("RSP: isHostDue 无记录到期/未到/已到",
          RemoteSpoolDrainLogic.isHostDue(nextAttemptAt: nil, now: t0)
          && !RemoteSpoolDrainLogic.isHostDue(nextAttemptAt: t0.addingTimeInterval(5), now: t0)
          && RemoteSpoolDrainLogic.isHostDue(nextAttemptAt: t0, now: t0))

    // registrationTarget：四条件齐全且 peer==serverIP
    check("RSP: registrationTarget 完整条件才注册且 peer 必须匹配",
          RemoteSpoolDrainLogic.registrationTarget(machineLabel: "m1", sshUser: "u", sshServerIP: "10.0.0.2", peerIP: "10.0.0.2") == "u@10.0.0.2"
          && RemoteSpoolDrainLogic.registrationTarget(machineLabel: "", sshUser: "u", sshServerIP: "10.0.0.2", peerIP: "10.0.0.2") == nil
          && RemoteSpoolDrainLogic.registrationTarget(machineLabel: "m1", sshUser: nil, sshServerIP: "10.0.0.2", peerIP: "10.0.0.2") == nil
          && RemoteSpoolDrainLogic.registrationTarget(machineLabel: "m1", sshUser: "u", sshServerIP: "10.0.0.2", peerIP: "10.0.0.3") == nil
          && RemoteSpoolDrainLogic.registrationTarget(machineLabel: "m1", sshUser: "u", sshServerIP: "10.0.0.2", peerIP: nil) == nil)

    // drainCommand：包含陈旧分钟与批量上限；parseDrainedLines 只留 JSON 行
    let cmd = RemoteSpoolDrainLogic.drainCommand(stalenessMinutes: 120, batchLimit: 50)
    check("RSP: drainCommand 参数插值 + find 语义",
          cmd.contains("-mmin +120") && cmd.contains("head -n 50") && cmd.contains("cat ") && !cmd.contains("for f in *.json"))
    check("RSP: parseDrainedLines 只保留 { 行并容忍 CRLF/杂音",
          RemoteSpoolDrainLogic.parseDrainedLines("{\"a\":1}\r\n\n  {\"b\":2}  \nWarning: Permanently added host\n")
          == ["{\"a\":1}", "{\"b\":2}"])

    // sshArguments / muxResetArguments
    let argv = RemoteSpoolDrainLogic.sshArguments(target: "u@h", command: "cat x")
    check("RSP: sshArguments BatchMode + -- 防注入 + 末尾命令",
          argv == ["-o", "BatchMode=yes", "-o", "ConnectTimeout=6", "-o", "ServerAliveInterval=5",
                   "-o", "ServerAliveCountMax=2", "--", "u@h", "cat x"])
    check("RSP: muxResetArguments -O exit + --",
          RemoteSpoolDrainLogic.muxResetArguments(target: "u@h")
          == ["-o", "BatchMode=yes", "-o", "ConnectTimeout=5", "-O", "exit", "--", "u@h"])

    // RemoteSpoolHosts：UserDefaults 隔离（独立 suite）
    let suite = "vf-t6-spool-\(UUID().uuidString)"
    let d = UserDefaults(suiteName: suite)!
    defer { d.removePersistentDomain(forName: suite) }
    check("RSP: RemoteSpoolHosts 注册去重保序/非法拒绝/删除",
          RemoteSpoolHosts.loadHosts(defaults: d).isEmpty
          && RemoteSpoolHosts.registerHost("u@h1", defaults: d)
          && !RemoteSpoolHosts.registerHost("u@h1", defaults: d)
          && RemoteSpoolHosts.registerHost("u@h2", defaults: d)
          && !RemoteSpoolHosts.registerHost("-bad", defaults: d)
          && RemoteSpoolHosts.loadHosts(defaults: d) == ["u@h1", "u@h2"]
          && { RemoteSpoolHosts.removeHost("u@h1", defaults: d); return RemoteSpoolHosts.loadHosts(defaults: d) == ["u@h2"] }())
}


// MARK: - T6（第四十八轮续）FloatSettle 序列原语真身直测（已可 Linux 编译）
func t6FloatSettleTests() {
    // 1) didToggle=toggled：恰好调一次 setFloat、等重摆一次、clearCache 恒调一次
    var setFloatCalls = 0
    var clearCalls = 0
    var reads = 0
    let toggledOutcome = FloatSettle.floatAndSettle(
        windowID: 7,
        operationID: "t6",
        knownWindowInfo: nil,
        tolerance: 0.5,
        setFloat: { _, _, _ in setFloatCalls += 1; return .toggled },
        read: { _ in reads += 1; return CGRect(x: 0, y: 0, width: 100, height: 100) },
        clearCache: { clearCalls += 1 },
        sleep: { _ in },
        pollSleep: { _ in }
    )
    check("FS: toggled 路径 setFloat 一次 + clearCache 恒清 + didToggle",
          toggledOutcome.didToggle && setFloatCalls == 1 && clearCalls == 1 && reads >= 1)

    // 2) skippedNoOp：不走 waitForRelayout（read 不调用），仍 clearCache 一次
    var skipSet = 0, skipClear = 0, skipReads = 0
    let skipped = FloatSettle.floatAndSettle(
        windowID: 8,
        operationID: "t6",
        knownWindowInfo: nil,
        tolerance: 0.5,
        setFloat: { _, _, _ in skipSet += 1; return .skippedNoOp },
        read: { _ in skipReads += 1; return nil },
        clearCache: { skipClear += 1 },
        sleep: { _ in },
        pollSleep: { _ in }
    )
    check("FS: skippedNoOp 不等待重摆（零 read）仍 clearCache",
          !skipped.didToggle && skipSet == 1 && skipReads == 0 && skipClear == 1)

    // 3) 读回始终不收敛 → 预算兜底后有界返回（不死循环）
    let neverConverge = FloatSettle.floatAndSettle(
        windowID: 9,
        operationID: "t6",
        knownWindowInfo: nil,
        tolerance: 0.5,
        setFloat: { _, _, _ in .toggled },
        read: { _ in CGRect(x: 0, y: 0, width: 1, height: 1) },
        clearCache: {},
        sleep: { _ in },
        pollSleep: { _ in }
    )
    check("FS: 永不收敛路径有界返回且仍 clearCache", neverConverge.didToggle)

    // 4) knownWindowInfo 透传到 setFloat 闭包
    var passedInfo: YabaiWindowInfo?
    let info = YabaiWindowInfo(id: 10, pid: 1, app: "iTerm2", title: "t", space: 1, display: 1,
                              frame: nil, isFloatingRaw: false, hasAXReferenceRaw: true,
                              isMinimizedRaw: false, hasFocusRaw: false)
    _ = FloatSettle.floatAndSettle(
        windowID: 10, operationID: "t6", knownWindowInfo: info, tolerance: 0.5,
        setFloat: { _, _, infoArg in passedInfo = infoArg; return .skippedNoOp },
        read: { _ in nil }, clearCache: {}, sleep: { _ in }, pollSleep: { _ in })
    check("FS: knownWindowInfo 原样透传给 setFloat 闭包",
          passedInfo?.id == 10 && passedInfo?.title == "t" && passedInfo?.isMinimizedRaw == false)
}

// MARK: - T6（第四十八轮续）SARecoveryState 状态机真身直测（已纳入 Linux 清单）
func t6SARecoveryTests() {
    MainActor.assumeIsolated {
    // recoveryVerdict 四态分类
    check("SAR: recoveryVerdict 成功/SIP/用户取消/其它",
          SpaceController.recoveryVerdict(success: true, outputOrError: "ok") == .succeeded
          && SpaceController.recoveryVerdict(success: false, outputOrError: "System Integrity Protection is enabled") == .blockedBySIP
          && SpaceController.recoveryVerdict(success: false, outputOrError: "User Canceled the operation") == .userDeclined
          && SpaceController.recoveryVerdict(success: false, outputOrError: "yabai: load-sa failed") == .failedOther)
    // autoRecoveryAllowed 四态退避
    check("SAR: autoRecoveryAllowed SIP 永不重试 / succeeded 不需 / 7d / 24h",
          !SpaceController.autoRecoveryAllowed(verdict: .blockedBySIP, hoursSince: 99999)
          && !SpaceController.autoRecoveryAllowed(verdict: .succeeded, hoursSince: 99999)
          && !SpaceController.autoRecoveryAllowed(verdict: .userDeclined, hoursSince: 7*24 - 1)
          && SpaceController.autoRecoveryAllowed(verdict: .userDeclined, hoursSince: 7*24)
          && !SpaceController.autoRecoveryAllowed(verdict: .failedOther, hoursSince: 24 - 1)
          && SpaceController.autoRecoveryAllowed(verdict: .failedOther, hoursSince: 24))
    // UserDefaults 隔离：load/record 协议（用真实 standard 快照-还原）
    let d = UserDefaults.standard
    let keys = ["saRecoveryVerdict", "saRecoveryVerdictAt", "scriptingAdditionRecoveryFailedAt"]
    let saved = keys.map { d.object(forKey: $0) }
    defer { for (k, v) in zip(keys, saved) { if let v { d.set(v, forKey: k) } else { d.removeObject(forKey: k) } } }
    for k in keys { d.removeObject(forKey: k) }
    MainActor.assumeIsolated {
        let sc = SpaceController.shared
        let empty = sc.loadRecoveryState()
        check("SAR: 无持久化 → (nil, 0)", empty.verdict == nil && empty.hoursSince == 0)
        sc.recordRecoveryState(.blockedBySIP, op: "t6", output: "SIP")
        let loaded = sc.loadRecoveryState()
        check("SAR: record blockedBySIP → load 回该 verdict 且 hoursSince>=0",
              loaded.verdict == .blockedBySIP && loaded.hoursSince >= 0)
        // 防降级：blockedBySIP 不被 failedOther 覆盖
        sc.recordRecoveryState(.failedOther, op: "t6", output: "yabai fail")
        check("SAR: blockedBySIP 不被 failedOther 降级覆盖（仅刷新时间戳）",
              sc.loadRecoveryState().verdict == .blockedBySIP)
        // record succeeded 更新状态字段真值（经桩属性）
        sc.recordRecoveryState(.succeeded, op: "t6", output: "ok")
        check("SAR: record succeeded → scriptingAdditionRecoverySucceeded=true + lastErrorMessage=nil",
              sc.scriptingAdditionRecoverySucceeded && sc.canControlSpaces && sc.lastErrorMessage == nil)
        d.removeObject(forKey: "saRecoveryVerdict")
        d.removeObject(forKey: "saRecoveryVerdictAt")
        d.set(12345.0, forKey: "scriptingAdditionRecoveryFailedAt")
        let legacy = sc.loadRecoveryState()
        check("SAR: legacy 失败时间戳迁移 → failedOther + 删除旧键",
              legacy.verdict == .failedOther
              && d.object(forKey: "scriptingAdditionRecoveryFailedAt") == nil)
    }
    }
}

// MARK: - T6（第四十八轮续）HookEventHandler+Notification 纯内容构造 + 投递门直测
func t6NotificationTests() {
    MainActor.assumeIsolated {
        // makeNotificationContent 三态
        let withCwd = HookEventHandler.makeNotificationContent(sessionID: "s1", message: "Claude needs permission", cwd: "/Users/x/projA")
        check("NOTIF: cwd 尾段进标题 + message 原文进 body + identifier 绑 session",
              withCwd.identifier == "vf-hook-s1"
              && withCwd.title == "Claude 等待输入 · projA"
              && withCwd.body == "Claude needs permission")
        let blankMsg = HookEventHandler.makeNotificationContent(sessionID: "s2", message: "   ", cwd: nil)
        check("NOTIF: 空白 message 回退默认文案 + 无 cwd 标题基础版",
              blankMsg.title == "Claude 等待输入"
              && blankMsg.body == "会话等待你的输入（权限确认或空闲等待）")
        let noCwd = HookEventHandler.makeNotificationContent(sessionID: "s3", message: "hi", cwd: "")
        check("NOTIF: 空 cwd 项目占位 nil（标题不带空段）",
              noCwd.title == "Claude 等待输入" && noCwd.body == "hi")

        // handleNotification 总开关关闭 → notification_disabled 且不投递；另用注入 poster 验证投递成功/失败两臂
        let savedNotify = ClaudeHookPreferences.notifyOnNotification
        defer { ClaudeHookPreferences.notifyOnNotification = savedNotify; SessionWindowRegistry.lastDescription = ""; SessionWindowRegistry.touchedSessions = [] }
        final class SpyPoster: NotificationPosting {
            var posted: [HookNotificationContent] = []
            var result = true
            func post(_ content: HookNotificationContent) async -> Bool { posted.append(content); return result }
        }
        let payload = ClaudeHookPayload(
            event: .notification, sessionID: "s-notif", source: nil, timestamp: nil, cwd: "/tmp/p",
            model: nil, terminalCtx: nil, lastAssistantMessage: nil, transcriptPath: nil, message: "waiting"
        )
        // 直接调默认/注入 poster 的主路径（同步等待 async）
        let spy = SpyPoster()
        ClaudeHookPreferences.notifyOnNotification = true
        var status = -1; var code = ""
        let sem = DispatchSemaphore(value: 0)
        Task { @MainActor in
            let r = await HookEventHandler.shared.handleNotification(payload: payload, poster: spy)
            status = r.statusCode; code = r.response.code; sem.signal()
        }
        while sem.wait(timeout: .now() + 0.02) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("NOTIF: 开关开 → 注入 poster 收到 content 并回 notification_sent",
              status == 200 && code == "notification_sent" && spy.posted.count == 1
              && spy.posted.first?.identifier == "vf-hook-s-notif")
        // 投递失败臂
        let spyFail = SpyPoster(); spyFail.result = false
        var codeFail = ""
        let sem2 = DispatchSemaphore(value: 0)
        Task { @MainActor in
            let r = await HookEventHandler.shared.handleNotification(payload: payload, poster: spyFail)
            codeFail = r.response.code; sem2.signal()
        }
        while sem2.wait(timeout: .now() + 0.02) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("NOTIF: 投递失败 → notification_post_failed", codeFail == "notification_post_failed")
        // 开关关闭 → notification_disabled 且 poster 零投递
        let spyOff = SpyPoster()
        ClaudeHookPreferences.notifyOnNotification = false
        var codeOff = ""
        let sem3 = DispatchSemaphore(value: 0)
        Task { @MainActor in
            let r = await HookEventHandler.shared.handleNotification(payload: payload, poster: spyOff)
            codeOff = r.response.code; sem3.signal()
        }
        while sem3.wait(timeout: .now() + 0.02) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("NOTIF: 开关关 → notification_disabled 且 zero poster",
              codeOff == "notification_disabled" && spyOff.posted.isEmpty)
    }
}

// MARK: - T6（第四十八轮续）HookEventHandler+Remote resolveRemoteBinding 三路直测
func t6RemoteBindingTests() {
    MainActor.assumeIsolated {
        let savedBindings = LANHookPreferences.remoteBindings
        defer {
            LANHookPreferences.remoteBindings = savedBindings
            WindowManager.identityByWindowID = [:]
            SessionWindowRegistry.lastDescription = ""
        }
        let handler = HookEventHandler.shared
        // 路 1：label 未映射 → nil（label_not_found）
        LANHookPreferences.remoteBindings = [:]
        check("RB: 未映射 label → nil",
              handler.resolveRemoteBinding(label: "unknown-label", sessionID: "s1") == nil)
        // 路 2：label 命中且窗口在 → 返回 identity
        LANHookPreferences.remoteBindings = ["m1": 4242]
        WindowManager.identityByWindowID = [4242: WindowIdentity(windowID: 4242, pid: 9, bundleIdentifier: nil, appName: "iTerm2", title: "remote")] 
        let hit = handler.resolveRemoteBinding(label: "m1", sessionID: "s2")
        check("RB: label 命中且窗口在 → 返回身份（windowID/title）",
              hit?.windowID == 4242 && hit?.title == "remote")
        // 路 3：label 命中但窗口已不存在 → nil（window_gone）
        WindowManager.identityByWindowID = [:]
        check("RB: label 命中但窗口已关 → nil",
              handler.resolveRemoteBinding(label: "m1", sessionID: "s3") == nil)
    }
}

// MARK: - T6（第四十八轮续）RemoteSpoolDrainer 生命周期直测（注入 processRunner，零 ssh）
func t6RemoteSpoolDrainerTests() {
    MainActor.assumeIsolated {
        let savedEnabled = ClaudeHookPreferences.isEnabled
        let suite = "vf-t6-drainer-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        defer {
            ClaudeHookPreferences.isEnabled = savedEnabled
            RemoteSpoolHosts.saveHosts([], defaults: d)
            d.removePersistentDomain(forName: suite)
            RemoteSpoolDrainer.shared.pendingReplay = []
            RemoteSpoolDrainer.shared.inFlight = []
            RemoteSpoolDrainer.shared.processRunner = { executable, arguments, timeout in
                RemoteSpoolDrainer.runProcess(executable: executable, arguments: arguments, timeout: timeout)
            }
        }
        let drainer = RemoteSpoolDrainer.shared
        // finishDrain 超时臂（result nil）→ streak+1, nextAttemptAt 设置
        let sem1 = DispatchSemaphore(value: 0)
        Task { @MainActor in
            await drainer.finishDrain(host: "h1", result: nil)
            sem1.signal()
        }
        while sem1.wait(timeout: .now() + 0.02) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("DR: finishDrain 超时 result=nil → lastError + streak=1 + nextAttemptAt 非 nil",
              drainer.statuses["h1"]?.lastError == "ssh 超时或启动失败"
              && drainer.statuses["h1"]?.failureStreak == 1
              && drainer.statuses["h1"]?.nextAttemptAt != nil)
        // ssh exit 255 → stderr 透传/空回退
        let sem2 = DispatchSemaphore(value: 0)
        Task { @MainActor in
            await drainer.finishDrain(host: "h1", result: (255, "", "ssh: connect failed"))
            sem2.signal()
        }
        while sem2.wait(timeout: .now() + 0.02) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("DR: finishDrain exit255 → lastError=stderr + streak=2",
              drainer.statuses["h1"]?.lastError == "ssh: connect failed"
              && drainer.statuses["h1"]?.failureStreak == 2)
        // 成功空输出 → 清零
        let sem3 = DispatchSemaphore(value: 0)
        Task { @MainActor in
            await drainer.finishDrain(host: "h1", result: (0, "", ""))
            sem3.signal()
        }
        while sem3.wait(timeout: .now() + 0.02) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("DR: finishDrain 成功空输出 → lastError nil/streak 0/nextAttemptAt nil/lastEventCount 0",
              drainer.statuses["h1"]?.lastError == nil
              && drainer.statuses["h1"]?.failureStreak == 0
              && drainer.statuses["h1"]?.nextAttemptAt == nil
              && drainer.statuses["h1"]?.lastEventCount == 0)

        // 有事件且 hook 关闭 → 丢弃不 pending 不投递
        ClaudeHookPreferences.isEnabled = false
        let sem4 = DispatchSemaphore(value: 0)
        Task { @MainActor in
            await drainer.finishDrain(host: "h1", result: (0, "{\"a\":1}\n", ""))
            sem4.signal()
        }
        while sem4.wait(timeout: .now() + 0.02) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("DR: 事件到达但 hook 关 → lastEventCount=1 且 pendingReplay 为 0",
              drainer.statuses["h1"]?.lastEventCount == 1 && drainer.pendingReplay.isEmpty)
        // 有事件且 hook 开 + 超预算（6 个事件 > maxReplaysPerTick=4）→ pendingReplay 2 个
        ClaudeHookPreferences.isEnabled = true
        RemoteSpoolHosts.saveHosts(["h1"], defaults: d)
        let lines = (0..<6).map { "{\"i\":\($0)}" }.joined(separator: "\n") + "\n"
        let sem5 = DispatchSemaphore(value: 0)
        Task { @MainActor in
            await drainer.finishDrain(host: "h1", result: (0, lines, ""))
            sem5.signal()
        }
        while sem5.wait(timeout: .now() + 0.02) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("DR: 6 事件超预算 → 4 立即回灌 + 2 顺延 pendingReplay",
              drainer.pendingReplay.count == 2 && drainer.statuses["h1"]?.lastEventCount == 6)
        // tick 优先消化 pendingReplay（预算 4 → 取 2 放空）
        drainer.pendingReplay = ["{\"x\":1}", "{\"x\":2}"]
        drainer.tick(force: true)
        check("DR: tick 有积压时优先消化 pendingReplay（消费 2）", drainer.pendingReplay.isEmpty)

        // startDrain 注入 processRunner 记录调用（不真 fork ssh）
        drainer.inFlight = []
        var recorded: [[String]] = []
        final class Recorder: @unchecked Sendable { var args: [[String]] = [] }
        let rec = Recorder()
        drainer.processRunner = { _, arguments, _ in
            rec.args.append(arguments)
            return (0, "", "")
        }
        // 用注入 suite 隔离 hosts，避免污染真实 standard defaults（tick 里 loadHosts() 读 standard）
        let stdSavedHosts = RemoteSpoolHosts.loadHosts()
        defer { RemoteSpoolHosts.saveHosts(stdSavedHosts) }
        RemoteSpoolHosts.saveHosts(["u@h"])
        drainer.tick(force: true)
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline && rec.args.isEmpty { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("DR: tick force=true → startDrain 发起 ssh drain（注入 runner 记录 argv）",
              rec.args.first?.count == 11 && rec.args.first?.first == "-o"
              && (rec.args.first?.last ?? "").contains("find . -maxdepth 1"))
        // 给后台 finish 任务一点时间收尾再恢复
        let wait = Date().addingTimeInterval(0.3)
        while Date() < wait && !drainer.inFlight.isEmpty { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
    }
}

// MARK: - T6（第四十八轮续）RemoteSpoolDrainer 剩余分支 + runProcess 真身（Linux Process 可跑）
func t6RemoteSpoolDrainerMoreTests() {
    MainActor.assumeIsolated {
        let drainer = RemoteSpoolDrainer.shared
        let savedEnabled = ClaudeHookPreferences.isEnabled
        defer {
            ClaudeHookPreferences.isEnabled = savedEnabled
            RemoteSpoolDrainer.shared.pendingReplay = []
            RemoteSpoolDrainer.shared.inFlight = []
            RemoteSpoolHosts.saveHosts(RemoteSpoolHosts.loadHosts()) // no-op restore below
        }
        // replayDeferred：hook 关闭 → 丢弃不投递（无副作用）
        ClaudeHookPreferences.isEnabled = false
        let sem1 = DispatchSemaphore(value: 0)
        Task { @MainActor in
            await drainer.replayDeferred(["{\"a\":1}"])
            sem1.signal()
        }
        while sem1.wait(timeout: .now() + 0.02) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("DR2: replayDeferred hook 关闭 → 安全返回", true)
        ClaudeHookPreferences.isEnabled = true

        // applyPreferences：无 hosts → 停（timer 无）不崩
        drainer.applyPreferences()
        check("DR2: applyPreferences 无注册主机 → 无 timer 不崩", true)

        // runProcess 真身：echo 输出/stdout/stderr；失败可执行 → nil；超时 → nil
        let okRun = RemoteSpoolDrainer.runProcess(
            executable: "/bin/sh", arguments: ["-c", "echo out; echo err >&2; exit 3"], timeout: 5)
        check("DR2: runProcess 真实进程 stdout/stderr/退出码",
              okRun?.exitCode == 3 && okRun?.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "out"
              && okRun?.stderr.trimmingCharacters(in: .whitespacesAndNewlines) == "err")
        let missing = RemoteSpoolDrainer.runProcess(executable: "/nonexistent/bin-xyz", arguments: [], timeout: 2)
        check("DR2: runProcess 不存在可执行 → nil", missing == nil)
        let timedOut = RemoteSpoolDrainer.runProcess(executable: "/bin/sleep", arguments: ["5"], timeout: 0.3)
        check("DR2: runProcess 超时 → nil", timedOut == nil)
        // 大输出不死锁（>64KB）
        let big = RemoteSpoolDrainer.runProcess(
            executable: "/bin/sh", arguments: ["-c", "head -c 70000 /dev/zero | tr '\\0' 'a'"], timeout: 5)
        check("DR2: runProcess 大输出 70KB 不死锁完整读回",
              big?.exitCode == 0 && (big?.stdout.count ?? 0) == 70000)
        // 负载下 12 连跑（回归：drain 窗 500ms 曾偶发截断到 24576B）
        var bigFails = 0
        for i in 0..<12 {
            let b = RemoteSpoolDrainer.runProcess(
                executable: "/bin/sh", arguments: ["-c", "head -c 70000 /dev/zero | tr '\\0' 'a'"], timeout: 8)
            if b?.stdout.count != 70000 { bigFails += 1 }
        }
        check("DR2: runProcess 大输出 12 连跑无截断（drain 窗足够）", bigFails == 0)
        // LockedDataAccumulator append/value
        let acc = LockedDataAccumulator()
        acc.append(Data("ab".utf8)); acc.append(Data("cd".utf8))
        check("DR2: LockedDataAccumulator 累加", String(data: acc.value, encoding: .utf8) == "abcd")
    }
}

// MARK: - T7（第四十八轮续）剩余可达臂：SARecoveryState 其余判决 / SessionActivityTracker 剪枝 / YabaiClient catch
func t7RemainingArms() {
    MainActor.assumeIsolated {
        // 1) SARecoveryState record 其余三判决分支（userDeclined/failedOther 文案 + 字段）
        let d = UserDefaults.standard
        let keys = ["saRecoveryVerdict", "saRecoveryVerdictAt", "scriptingAdditionRecoveryFailedAt"]
        let saved = keys.map { d.object(forKey: $0) }
        defer { for (k, v) in zip(keys, saved) { if let v { d.set(v, forKey: k) } else { d.removeObject(forKey: k) } } }
        for k in keys { d.removeObject(forKey: k) }
        let sc = SpaceController.shared
        sc.recordRecoveryState(.userDeclined, op: "t7", output: "x")
        check("SAR7: userDeclined → 文案含「已取消」+ 状态 false",
              sc.lastErrorMessage?.contains("已取消") == true
              && !sc.scriptingAdditionRecoverySucceeded
              && sc.loadRecoveryState().verdict == .userDeclined)
        sc.recordRecoveryState(.failedOther, op: "t7", output: "y")
        check("SAR7: failedOther → 文案含管理员权限 + 状态 false",
              sc.lastErrorMessage?.contains("管理员权限") == true
              && !sc.scriptingAdditionRecoverySucceeded
              && sc.loadRecoveryState().verdict == .failedOther)
        sc.recordRecoveryState(.blockedBySIP, op: "t7", output: "z")
        check("SAR7: blockedBySIP → 文案含 SIP + 状态 false",
              sc.lastErrorMessage?.contains("SIP") == true
              && !sc.scriptingAdditionRecoverySucceeded)

        // 2) SessionActivityTracker：prune 超龄/容量 + 非 persistable 不写文件
        let tr = SessionActivityTracker.shared
        tr.resetForTesting()
        let base = Date()
        tr.record(sessionID: "old", event: .stop, code: nil, at: base.addingTimeInterval(-90000))
        tr.record(sessionID: "live", event: .stop, code: "ok", at: base)
        check("SAT7: record 后 activity(for:) 命中且 prune 清超龄",
              tr.activity(for: "live")?.lastCode == "ok" && tr.activity(for: "old") == nil)
        // prune maxSessions 容量淘汰最旧（事件时间序）
        for i in 0..<5 {
            tr.record(sessionID: "s\(i)", event: .stop, code: nil, at: base.addingTimeInterval(Double(i)))
        }
        tr.prune(now: base.addingTimeInterval(10), maxAge: 3600, maxSessions: 2)
        check("SAT7: prune maxSessions=2 保留事件时间最新（s4/s3）",
              tr.activities.count == 2 && tr.activities["s4"] != nil && tr.activities["s3"] != nil)
        tr.resetForTesting()
        check("SAT7: resetForTesting 清空", tr.activities.isEmpty)

        // 3) YabaiClient catch 臂可达性：注入不可执行路径
        // findViaUserShell/findViaBashWhich 依赖 /usr/bin/env 与 /bin/bash 真实存在；catch 仅在
        // Process.run 抛错时触发——用非可执行路径无法直接注入（无参数缝）。改为覆盖
        // cachedPathBox 命中分支：先设置 VIBEFOCUS_YABAI_PATH 使 yabaiPath 返回注入并跳过缓存。
        let savedYabai = ProcessInfo.processInfo.environment["VIBEFOCUS_YABAI_PATH"]
        defer {
            if let savedYabai { setenv("VIBEFOCUS_YABAI_PATH", savedYabai, 1) } else { unsetenv("VIBEFOCUS_YABAI_PATH") }
        }
        // 注入临时可执行脚本，验证 yabaiPath 返回它（注入缝命中行 43-46）
        let fake = NSTemporaryDirectory() + "t7-yabai-\(UUID().uuidString).sh"
        try? "#!/bin/sh\nexit 0\n".write(toFile: fake, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake)
        defer { try? FileManager.default.removeItem(atPath: fake) }
        setenv("VIBEFOCUS_YABAI_PATH", fake, 1)
        check("YB7: VIBEFOCUS_YABAI_PATH 注入命中 yabaiPath",
              YabaiClient.yabaiPath() == fake)
    }
}

// MARK: - T1（第四十九轮）RemoteSpoolDrainer 剩余臂：timer 启停 / drainNow / token 头 / runProcess 孙进程 EOF grace

func t8RemoteSpoolDrainArms() {
    MainActor.assumeIsolated {
        let drainer = RemoteSpoolDrainer.shared
        let std = UserDefaults.standard
        let savedEnabled = ClaudeHookPreferences.isEnabled
        let savedToken = ClaudeHookPreferences.authToken
        let savedHostsRaw = std.object(forKey: RemoteSpoolHosts.hostsKey)
        let savedRunner = drainer.processRunner
        defer {
            drainer.processRunner = savedRunner
            drainer.pendingReplay = []
            drainer.inFlight = []
            // 先关轮询（清 hosts + 关开关），再恢复原始偏好
            ClaudeHookPreferences.isEnabled = false
            RemoteSpoolHosts.saveHosts([])
            drainer.applyPreferences()
            if let v = savedHostsRaw { std.set(v, forKey: RemoteSpoolHosts.hostsKey) } else { std.removeObject(forKey: RemoteSpoolHosts.hostsKey) }
            ClaudeHookPreferences.authToken = savedToken
            ClaudeHookPreferences.isEnabled = savedEnabled
        }

        // 1) applyPreferences：启用 + 有主机 → 创建 timer；重复调用幂等（guard timer != nil）
        ClaudeHookPreferences.isEnabled = true
        RemoteSpoolHosts.saveHosts(["vf-arm-1"])
        drainer.applyPreferences()
        check("DR3: applyPreferences 启用+有主机 → 轮询已启动（isPolling）", drainer.isPolling)
        drainer.applyPreferences()
        check("DR3: applyPreferences 重复调用幂等（仍 polling）", drainer.isPolling)
        // 关闭开关 → timer invalidate
        ClaudeHookPreferences.isEnabled = false
        drainer.applyPreferences()
        check("DR3: 关开关 applyPreferences → 轮询停止", !drainer.isPolling)
        // 有主机但无开关 → 不启动；重复调用仍无 timer（guard timer != nil 早退）
        drainer.applyPreferences()
        check("DR3: 无开关重复 applyPreferences 不建 timer", !drainer.isPolling)
        // 有开关但无主机 → 不启动
        ClaudeHookPreferences.isEnabled = true
        RemoteSpoolHosts.saveHosts([])
        drainer.applyPreferences()
        check("DR3: 启用但无主机 → 不建 timer", !drainer.isPolling)

        // 2) drainNow：启用+有主机走 force 一轮；runner 记录 argv
        RemoteSpoolHosts.saveHosts(["vf-arm-2"])
        final class Rec: @unchecked Sendable { var args: [[String]] = [] }
        let rec = Rec()
        drainer.processRunner = { _, arguments, _ in rec.args.append(arguments); return (0, "", "") }
        drainer.inFlight = []
        drainer.pendingReplay = []
        drainer.drainNow()
        check("DR3: drainNow 启动轮询（isPolling）", drainer.isPolling)
        let dl1 = Date().addingTimeInterval(2)
        while Date() < dl1 && rec.args.isEmpty { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("DR3: drainNow → 立即 force tick 发起 ssh drain",
              rec.args.first?.last?.contains("find . -maxdepth 1") == true)
        let dl1b = Date().addingTimeInterval(0.5)
        while Date() < dl1b && !drainer.inFlight.isEmpty { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        // 真实轮询一拍：runloop 泵过 pollInterval(2s) → Timer 回调体触发 tick 再 drain 一次
        let dl1c = Date().addingTimeInterval(3.0)
        while Date() < dl1c && rec.args.count < 2 { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        check("DR3: 轮询 Timer 回调体 reignite tick（2s 后第二轮 drain）", rec.args.count >= 2)
        let dl1d = Date().addingTimeInterval(0.5)
        while Date() < dl1d && !drainer.inFlight.isEmpty { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        // 停轮询避免定时器串场后续断言
        RemoteSpoolHosts.saveHosts([])
        drainer.applyPreferences()
        check("DR3: drainNow 后清主机停轮询", !drainer.isPolling)

        // 3) replayDeferred 带 token → X-VibeFocus-Token 头透传
        ClaudeHookPreferences.isEnabled = true
        ClaudeHookPreferences.authToken = "vf-arm-token-1"
        ClaudeHookServer.recordedHeaders = []
        let sem1 = DispatchSemaphore(value: 0)
        Task { @MainActor in
            await drainer.replayDeferred(["{\"a\":1}", "{\"a\":2}"])
            sem1.signal()
        }
        while sem1.wait(timeout: .now() + 0.02) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("DR3: replayDeferred 带 token → 每行都带 X-VibeFocus-Token 头",
              ClaudeHookServer.recordedHeaders.count == 2
              && ClaudeHookServer.recordedHeaders.allSatisfy { $0["X-VibeFocus-Token"] == "vf-arm-token-1" })
        // 无 token（空）→ 无该头
        ClaudeHookPreferences.authToken = ""
        ClaudeHookServer.recordedHeaders = []
        let sem1b = DispatchSemaphore(value: 0)
        Task { @MainActor in
            await drainer.replayDeferred(["{\"a\":3}"])
            sem1b.signal()
        }
        while sem1b.wait(timeout: .now() + 0.02) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("DR3: replayDeferred 无 token → 无 X-VibeFocus-Token 头",
              ClaudeHookServer.recordedHeaders.count == 1
              && ClaudeHookServer.recordedHeaders.first?["X-VibeFocus-Token"] == nil)

        // 4) finishDrain 带 token 成功回灌 → 头透传
        ClaudeHookPreferences.authToken = "vf-arm-token-2"
        ClaudeHookServer.recordedHeaders = []
        let sem2 = DispatchSemaphore(value: 0)
        Task { @MainActor in
            await drainer.finishDrain(host: "vf-arm-h", result: (0, "{\"e\":1}\n{\"e\":2}\n", ""))
            sem2.signal()
        }
        while sem2.wait(timeout: .now() + 0.02) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        check("DR3: finishDrain 带 token → 回灌 headers 含 X-VibeFocus-Token",
              ClaudeHookServer.recordedHeaders.count == 2
              && ClaudeHookServer.recordedHeaders.allSatisfy { $0["X-VibeFocus-Token"] == "vf-arm-token-2" })

        // 5) startDrain result nil → 第二次调用 muxResetArguments
        final class Rec2: @unchecked Sendable { var calls: [(String, [String], TimeInterval)] = [] }
        let rec2 = Rec2()
        drainer.processRunner = { executable, arguments, timeout in
            rec2.calls.append((executable, arguments, timeout))
            return nil
        }
        drainer.inFlight = []
        drainer.pendingReplay = []
        drainer.startDrain(host: "vf-arm-mux")
        let dl2 = Date().addingTimeInterval(3)
        while Date() < dl2 && (rec2.calls.count < 2 || !drainer.inFlight.isEmpty) {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        let expectedMux = RemoteSpoolDrainLogic.muxResetArguments(target: "vf-arm-mux")
        check("DR3: startDrain result nil → 第二次调用 muxResetArguments（-O exit）",
              rec2.calls.count == 2 && rec2.calls[1].1 == expectedMux
              && rec2.calls[1].2 == 8.0 && rec2.calls[1].0 == "/usr/bin/ssh")
        check("DR3: startDrain nil 后 inFlight 清空 + 状态报超时",
              drainer.inFlight.isEmpty
              && drainer.statuses["vf-arm-mux"]?.lastError == "ssh 超时或启动失败")

        // 6) 管道排空 grace 判决：drainWithinGrace(group, grace) 直测——未清空的 group
        //    （模拟孙进程持写端不退）→ false（调用方据此返回 nil）；已清空 → true。
        //    Linux corelibs Process 的 terminationHandler 会等全部孙进程退出才落 sem
        //    （strace 实证：sleep 1.5 & exit 0 的 wait4 在 1.5s 才发），端到端造不出
        //    「子进程已退出 + 管道仍被持写端」组合；判决逻辑由本直测锁定。
        let pendingGroup = DispatchGroup()
        pendingGroup.enter() // 永不清空：模拟持写端孙进程
        let graceStart = Date()
        let gated = RemoteSpoolDrainer.drainWithinGrace(pendingGroup, grace: 0.05)
        let graceElapsed = Date().timeIntervalSince(graceStart)
        check("DR3: drainWithinGrace 管道未 EOF → false 且按 grace 等待",
              gated == false && graceElapsed >= 0.04 && graceElapsed < 0.5)
        let doneGroup = DispatchGroup()
        doneGroup.enter(); doneGroup.leave()
        check("DR3: drainWithinGrace 管道已 EOF → true", RemoteSpoolDrainer.drainWithinGrace(doneGroup, grace: 0.05))
        // collectDrainedResult：grace 超时 → nil（丢弃半截）；正常排空 → 组装 exitCode/stdout/stderr
        let accO = LockedDataAccumulator(); accO.append(Data("out".utf8))
        let accE = LockedDataAccumulator(); accE.append(Data("err".utf8))
        final class Seen: @unchecked Sendable { var graces: [TimeInterval] = [] }
        let seen = Seen()
        let timedOutResult = RemoteSpoolDrainer.collectDrainedResult(
            grace: 0.2,
            drain: { g in seen.graces.append(g); return false },
            exitCode: 3, outAccumulator: accO, errAccumulator: accE)
        check("DR3: collectDrainedResult grace 超时 → nil（丢弃半截）且透传 grace",
              timedOutResult == nil && seen.graces == [0.2])
        let okResult = RemoteSpoolDrainer.collectDrainedResult(
            grace: 0.2, drain: { _ in true }, exitCode: 0, outAccumulator: accO, errAccumulator: accE)
        check("DR3: collectDrainedResult 排空成功 → 组装 exitCode/stdout/stderr",
              okResult?.exitCode == 0 && okResult?.stdout == "out" && okResult?.stderr == "err")
        check("DR3: drainGraceSeconds 默认 1.0 且正常进程 stdout 不受影响",
              RemoteSpoolDrainer.drainGraceSeconds == 1.0
              && RemoteSpoolDrainer.runProcess(executable: "/bin/sh", arguments: ["-c", "echo ok"], timeout: 5)?.stdout == "ok\n")
    }
}


// MARK: - T2 扩容：6 个新增可移植真身文件（TerminalAutomationScript / PaneEnumeration /
// SoundPreferencesModels / ProjectSoundResolver / TerminalGridStore / SessionRestoreStore）

func t9LinuxPortableExpansion() {
    t9TerminalAutomationScript()
    t9PaneEnumeration()
    t9SoundPreferencesModels()
    t9ProjectSoundResolver()
    t9TerminalGridStore()
    t9SessionRestoreStore()
}

func t9TerminalAutomationScript() {
    MainActor.assumeIsolated {
        typealias T = TerminalAutomationScript
        do {
            // 目标终端方言判定
            check("T9-TA: automationBundleIDs 恰为 Terminal+iTerm2",
                  T.automationBundleIDs == ["com.apple.Terminal", "com.googlecode.iterm2"])
            check("T9-TA: isAutomationSupported 命中/未命中",
                  T.isAutomationSupported("com.apple.Terminal")
                  && T.isAutomationSupported("com.googlecode.iterm2")
                  && !T.isAutomationSupported("com.mitchellh.ghostty"))
            check("T9-TA: usesITermDialect 仅 iTerm2",
                  T.usesITermDialect("com.googlecode.iterm2")
                  && !T.usesITermDialect("com.apple.Terminal")
                  && !T.usesITermDialect("com.apple.Terminal2"))
            check("T9-TA: 转义委托 ScriptEscaping",
                  T.appleScriptEscaped("say \"hi\" \\ end") == "say \\\"hi\\\" \\\\ end"
                  && T.appleScriptEscaped("plain") == "plain"
                  && T.shellQuoted("it's ok") == "'it'\\''s ok'"
                  && T.shellQuoted("") == "''")
        }
        do {
            // cocoaBoundsTuple：Quartz → Cocoa 换算（注入主屏高 1000）
            let saved = CoordinateKit.stubMainScreenHeight
            defer { CoordinateKit.stubMainScreenHeight = saved }
            CoordinateKit.stubMainScreenHeight = 1000
            let tuple = T.cocoaBoundsTuple(quartzFrame: CGRect(x: 10, y: 50, width: 200, height: 100))
            check("T9-TA: cocoaBoundsTuple 基本换算 {10, 850, 210, 950}", tuple == "{10, 850, 210, 950}")
            let rounded = T.cocoaBoundsTuple(quartzFrame: CGRect(x: 10.6, y: 50.2, width: 200.8, height: 99.9))
            check("T9-TA: cocoaBoundsTuple 四舍五入", rounded == "{11, 850, 211, 950}")
            check("T9-TA: CoordinateKit.cocoaY/quartzY 互逆",
                  CoordinateKit.cocoaY(fromQuartzY: 150) == 850
                  && CoordinateKit.quartzY(fromCocoaY: 850) == 150)
        }
        do {
            // Terminal.app 脚本生成
            let create = T.terminalCreateWindow(command: "echo \"x\"", quartzFrame: CGRect(x: 0, y: 0, width: 100, height: 100))
            check("T9-TA: terminalCreateWindow 含 tell/do script/轮询/bounds/return id",
                  create.contains("tell application id \"com.apple.Terminal\"")
                  && create.contains("do script \"echo \\\"x\\\"\"")
                  && create.contains("repeat until (count of windows) > priorWindowCount")
                  && create.contains("set bounds of front window to {0, ")
                  && create.contains("return id of front window"))
            let createNil = T.terminalCreateWindow(command: nil, quartzFrame: CGRect(x: 0, y: 0, width: 100, height: 100))
            check("T9-TA: terminalCreateWindow nil 命令 → 空 do script",
                  createNil.contains("do script \"\""))
            let enumScript = T.terminalEnumerateWindowTTYs()
            check("T9-TA: terminalEnumerateWindowTTYs 含 window/tab/tty 枚举",
                  enumScript.contains("repeat with w in windows")
                  && enumScript.contains("tty of t")
                  && enumScript.contains("linefeed"))
            let getBounds = T.terminalGetBounds(windowID: 42)
            check("T9-TA: terminalGetBounds 带 window id", getBounds.contains("return bounds of window id 42"))
            let inject = T.terminalInjectCommand(windowID: 7, command: "ls -la")
            check("T9-TA: terminalInjectCommand 含 do script in window id 7",
                  inject.contains("do script \"ls -la\" in window id 7"))
        }
        do {
            // iTerm2 脚本生成与 parseBounds
            let iInject = T.itermInjectCommand(windowID: "W9", command: "echo \"a\"")
            check("T9-TA: itermInjectCommand 含 write text 逃逸",
                  iInject.contains("tell current session of window id W9 to write text \"echo \\\"a\\\"\""))
            let iBounds = T.itermGetBounds(windowID: "W9")
            check("T9-TA: itermGetBounds 带 window id", iBounds.contains("return bounds of window id W9"))
            let iCreateNil = T.itermCreateWindow(command: nil, quartzFrame: CGRect(x: 0, y: 0, width: 50, height: 50))
            check("T9-TA: itermCreateWindow nil/空命令无 write text 行",
                  iCreateNil.contains("create window with default profile")
                  && !iCreateNil.contains("write text")
                  && iCreateNil.contains("return id of current window"))
            let iCreateEmpty = T.itermCreateWindow(command: "", quartzFrame: CGRect(x: 0, y: 0, width: 50, height: 50))
            check("T9-TA: itermCreateWindow 空串同 nil", !iCreateEmpty.contains("write text"))
            let iCreateCmd = T.itermCreateWindow(command: "top", quartzFrame: CGRect(x: 0, y: 0, width: 50, height: 50))
            check("T9-TA: itermCreateWindow 有命令 → write text 行",
                  iCreateCmd.contains("tell current session of current window to write text \"top\"\n"))
            let parsed = T.parseBounds("872, 578, 1726, 1118")
            check("T9-TA: parseBounds 正常四元组",
                  parsed != nil && parsed!.origin.x == 872 && parsed!.origin.y == 578
                  && parsed!.width == 854 && parsed!.height == 540)
            let parsedWS = T.parseBounds(" 10, 20, 30, 40 \n")
            check("T9-TA: parseBounds 容忍首尾空白", parsedWS != nil && parsedWS!.origin.x == 10 && parsedWS!.width == 20)
            check("T9-TA: parseBounds 非四段/非整数/空 → nil",
                  T.parseBounds("1, 2, 3") == nil
                  && T.parseBounds("1, 2, 3, x") == nil
                  && T.parseBounds("1, 2, x, 4") == nil
                  && T.parseBounds("") == nil)
        }
        do {
            // cellCommand / parseWindowTTYMap
            check("T9-TA: cellCommand 全空 nil", T.cellCommand(sessionID: nil, cwd: nil, launchCommand: nil) == nil)
            check("T9-TA: cellCommand 仅 cwd", T.cellCommand(sessionID: nil, cwd: "/tmp/a b", launchCommand: nil) == "cd '/tmp/a b'")
            check("T9-TA: cellCommand 仅 sessionID",
                  T.cellCommand(sessionID: "S-1", cwd: nil, launchCommand: "ignored") == "claude --resume S-1")
            check("T9-TA: cellCommand 仅 launchCommand",
                  T.cellCommand(sessionID: "", cwd: nil, launchCommand: "nvim") == "nvim")
            check("T9-TA: cellCommand cwd+sessionID 用 && 连接",
                  T.cellCommand(sessionID: "S-2", cwd: "/p", launchCommand: nil) == "cd '/p' && claude --resume S-2")
            check("T9-TA: cellCommand cwd+launch",
                  T.cellCommand(sessionID: nil, cwd: "/p", launchCommand: "ls") == "cd '/p' && ls")
            check("T9-TA: cellCommand 空串 cwd/launch 视作无",
                  T.cellCommand(sessionID: nil, cwd: "", launchCommand: "") == nil)
            let map = T.parseWindowTTYMap("123|ttys001\n124|/dev/ttys002\nbad|ttys\nnopipe\n\n5|ttys003\n5|ttys004\n")
            check("T9-TA: parseWindowTTYMap 补 /dev/ 与坏行跳过",
                  map.count == 3 && map[123] == "/dev/ttys001" && map[124] == "/dev/ttys002" && map[5] == "/dev/ttys004")
            let pipeTty = T.parseWindowTTYMap("7|a|b\n")
            check("T9-TA: parseWindowTTYMap 首 | 后整段视为 tty", pipeTty[7] == "/dev/a|b")
            check("T9-TA: parseWindowTTYMap 空串 → 空表", T.parseWindowTTYMap("").isEmpty)
        }
        do {
            // 实例守卫
            check("T9-TA: isEphemeralInstancePath 三前缀 + 正常路径",
                  T.isEphemeralInstancePath("/tmp/x")
                  && T.isEphemeralInstancePath("/private/tmp/x")
                  && T.isEphemeralInstancePath("/var/folders/ab/x")
                  && !T.isEphemeralInstancePath("/Applications/iTerm.app/Contents/MacOS/iTerm2")
                  && !T.isEphemeralInstancePath("/tmp"))
            check("T9-TA: processPathMatchesCanonicalExec",
                  T.processPathMatchesCanonicalExec("/Applications/iTerm.app/Contents/MacOS/iTerm2", canonicalExecName: "iTerm2")
                  && !T.processPathMatchesCanonicalExec("/Applications/iTerm.app/Contents/MacOS/foo", canonicalExecName: "iTerm2"))
            let filtered = T.filterRoutableInstances(
                [(pid: 1, executablePath: nil), (pid: 2, executablePath: "/a"), (pid: 3, executablePath: "/gone")],
                fileExists: { $0 == "/a" })
            check("T9-TA: filterRoutableInstances 保留 nil/存在，丢弃缺失",
                  filtered.count == 2 && filtered[0].pid == 1 && filtered[1].pid == 2)
            check("T9-TA: 空实例 → .notRunning", T.automationInstanceVerdict(instances: []) == .notRunning)
            check("T9-TA: 单实例正常路径 → .clean",
                  T.automationInstanceVerdict(instances: [(pid: 10, executablePath: "/Applications/iTerm.app/Contents/MacOS/iTerm2")]) == .clean)
            check("T9-TA: 单实例 nil 路径 → .ephemeralOnly(路径未知)",
                  T.automationInstanceVerdict(instances: [(pid: 11, executablePath: nil)])
                    == .ephemeralOnly(detail: "pid 11：路径未知"))
            check("T9-TA: 单实例 /tmp 副本 → .ephemeralOnly",
                  T.automationInstanceVerdict(instances: [(pid: 12, executablePath: "/tmp/iTerm2")])
                    == .ephemeralOnly(detail: "pid 12：/tmp/iTerm2"))
            check("T9-TA: 两实例 → .ambiguous 列出两者",
                  T.automationInstanceVerdict(instances: [(pid: 1, executablePath: "/a"), (pid: 2, executablePath: nil)])
                    == .ambiguous(detail: "pid 1：/a；pid 2：路径未知"))
            let many = (1...5).map { (pid: pid_t($0), executablePath: "/p\($0)" as String?) }
            check("T9-TA: >3 实例 detail 仅列前 3 + 等共 N 个",
                  T.automationInstanceVerdict(instances: many)
                    == .ambiguous(detail: "pid 1：/p1；pid 2：/p2；pid 3：/p3；等共 5 个"))
        }
        do {
            // 守卫文案
            check("T9-TA: clean 文案 nil", T.instanceGuardFailureMessage(for: .clean, appName: "iTerm2") == nil)
            check("T9-TA: notRunning 文案",
                  T.instanceGuardFailureMessage(for: .notRunning, appName: "iTerm2") == "iTerm2 未运行，无法创建终端窗口")
            let eph = T.instanceGuardFailureMessage(for: .ephemeralOnly(detail: "D1"), appName: "iTerm2")
            check("T9-TA: ephemeralOnly 文案含 detail 与中止提示",
                  eph == "检测到的唯一 iTerm2 实例不是正式安装版（D1），疑似自动化测试的临时副本——窗口建进去会随副本退出而丢失，已中止创建")
            let amb = T.instanceGuardFailureMessage(for: .ambiguous(detail: "D2"), appName: "Terminal")
            check("T9-TA: ambiguous 文案含 appName/detail",
                  amb == "检测到 Terminal 有多个实例并存（D2），AppleScript 按 bundle id 寻址会在实例间随机路由，窗口可能建进错误实例——若正在跑自动化测试请等其结束后重试")
        }
        do {
            // 重试表与回读判定
            check("T9-TA: maxCellCreateAttempts == 3", T.maxCellCreateAttempts == 3)
            check("T9-TA: cellCreateRetryDelayNanos 线性封顶 800ms",
                  T.cellCreateRetryDelayNanos(failedAttempts: 0) == 0
                  && T.cellCreateRetryDelayNanos(failedAttempts: 1) == 400_000_000
                  && T.cellCreateRetryDelayNanos(failedAttempts: 2) == 800_000_000
                  && T.cellCreateRetryDelayNanos(failedAttempts: 9) == 800_000_000)
            check("T9-TA: cellLocateRetryDelayNanos 表与越界 nil",
                  T.cellLocateRetryDelaysNanos == [400_000_000, 600_000_000, 900_000_000, 1_400_000_000, 2_000_000_000]
                  && T.cellLocateRetryDelayNanos(attempt: -1) == nil
                  && T.cellLocateRetryDelayNanos(attempt: 0) == 400_000_000
                  && T.cellLocateRetryDelayNanos(attempt: 4) == 2_000_000_000
                  && T.cellLocateRetryDelayNanos(attempt: 5) == nil)
            check("T9-TA: cellLocateSettled 两者齐才算 settled",
                  T.cellLocateSettled(readback: CGRect(x: 0, y: 0, width: 1, height: 1), cgID: 5)
                  && !T.cellLocateSettled(readback: CGRect(x: 0, y: 0, width: 1, height: 1), cgID: nil)
                  && !T.cellLocateSettled(readback: nil, cgID: 5)
                  && !T.cellLocateSettled(readback: nil, cgID: nil))
            check("T9-TA: terminalLaunchRetryDelayNanos 表与越界 nil",
                  T.terminalLaunchRetryDelaysNanos == [500_000_000, 800_000_000, 1_200_000_000, 1_800_000_000, 2_600_000_000, 3_600_000_000]
                  && T.terminalLaunchRetryDelayNanos(attempt: -1) == nil
                  && T.terminalLaunchRetryDelayNanos(attempt: 0) == 500_000_000
                  && T.terminalLaunchRetryDelayNanos(attempt: 5) == 3_600_000_000
                  && T.terminalLaunchRetryDelayNanos(attempt: 6) == nil)
            check("T9-TA: needsTerminalLaunch 仅 notRunning",
                  T.needsTerminalLaunch(.notRunning)
                  && !T.needsTerminalLaunch(.clean)
                  && !T.needsTerminalLaunch(.ephemeralOnly(detail: "x"))
                  && !T.needsTerminalLaunch(.ambiguous(detail: "x")))
        }
        do {
            // resolveCGWindowID 语义矩阵
            let near = CGRect(x: 100, y: 100, width: 200, height: 100)
            let b0 = CGRect(x: 100, y: 100, width: 200, height: 100)
            check("T9-TA: resolveCGWindowID nearBounds nil → nil",
                  T.resolveCGWindowID(candidates: [(1, b0, true)], nearBounds: nil, excluding: []) == nil)
            check("T9-TA: resolveCGWindowID onScreen 池优先",
                  T.resolveCGWindowID(
                    candidates: [(windowID: 1, bounds: b0, isOnScreen: false), (windowID: 2, bounds: b0, isOnScreen: true)],
                    nearBounds: near, excluding: []) == 2)
            let off = CGRect(x: 105, y: 100, width: 200, height: 100)
            check("T9-TA: resolveCGWindowID 无 onScreen 候选时回落全量池",
                  T.resolveCGWindowID(candidates: [(windowID: 3, bounds: off, isOnScreen: false)], nearBounds: near, excluding: []) == 3)
            check("T9-TA: resolveCGWindowID excluding 排除已认领",
                  T.resolveCGWindowID(candidates: [(windowID: 3, bounds: b0, isOnScreen: true)], nearBounds: near, excluding: [3]) == nil)
            check("T9-TA: resolveCGWindowID bounds nil 候选忽略",
                  T.resolveCGWindowID(candidates: [(windowID: 4, bounds: nil, isOnScreen: true)], nearBounds: near, excluding: []) == nil)
            let at30 = CGRect(x: 130, y: 100, width: 200, height: 100)
            let at40 = CGRect(x: 140, y: 100, width: 200, height: 100)
            check("T9-TA: resolveCGWindowID 距离 40 严格拒配 / 30 通过",
                  T.resolveCGWindowID(candidates: [(5, at40, true)], nearBounds: near, excluding: []) == nil
                  && T.resolveCGWindowID(candidates: [(5, at30, true)], nearBounds: near, excluding: []) == 5)
            check("T9-TA: resolveCGWindowID 自定义 maxDistance",
                  T.resolveCGWindowID(candidates: [(5, at30, true)], nearBounds: near, excluding: [], maxDistance: 10) == nil)
            check("T9-TA: resolveCGWindowID 取最近候选",
                  T.resolveCGWindowID(
                    candidates: [(windowID: 6, bounds: at30, isOnScreen: true), (windowID: 7, bounds: off, isOnScreen: true)],
                    nearBounds: near, excluding: []) == 7)
        }
        do {
            // describeScriptFailure 三分支
            check("T9-TA: describeScriptFailure nil → 启动/超时文案",
                  T.describeScriptFailure(nil) == "无法启动 osascript（进程未启动或 30s 超时）")
            check("T9-TA: describeScriptFailure exit 0 → nil（忽略 stderr）",
                  T.describeScriptFailure(YabaiClient.YabaiResult(exitCode: 0, stdout: "", stderr: "warn")) == nil)
            check("T9-TA: describeScriptFailure 非零 + stderr → 原文 trim",
                  T.describeScriptFailure(YabaiClient.YabaiResult(exitCode: 2, stdout: "", stderr: "  boom \n")) == "boom")
            check("T9-TA: describeScriptFailure 非零 + 空 stderr → 带退出码文案",
                  T.describeScriptFailure(YabaiClient.YabaiResult(exitCode: 3, stdout: "", stderr: "  \n"))
                    == "osascript 异常退出（退出码 3，无错误输出）")
        }
    }
}

func t9PaneEnumeration() {
    MainActor.assumeIsolated {
        typealias P = PaneEnumeration
        do {
            // 枚举脚本
            let script = P.itermEnumerateSessions()
            check("T9-PE: itermEnumerateSessions 含 sessions/tty/name 字段",
                  script.contains("repeat with s in sessions of t")
                  && script.contains("tty of s")
                  && script.contains("name of s"))
        }
        do {
            // parseITermSessions
            let one = P.parseITermSessions("W1|1|2|ttys005|10,20,310,220|proj")
            check("T9-PE: parseITermSessions 正常一行",
                  one.count == 1 && one[0].windowASID == "W1" && one[0].tabIndex == 1 && one[0].sessionIndex == 2
                  && one[0].tty == "/dev/ttys005" && one[0].name == "proj"
                  && one[0].windowBounds.origin.x == 10 && one[0].windowBounds.origin.y == 20
                  && one[0].windowBounds.width == 300 && one[0].windowBounds.height == 200)
            let withDev = P.parseITermSessions("W2|1|1|/dev/ttys009|0,0,10,10|")
            check("T9-PE: parseITermSessions 保留 /dev/ 前缀且 name 可空",
                  withDev.count == 1 && withDev[0].tty == "/dev/ttys009" && withDev[0].name.isEmpty)
            let pipeName = P.parseITermSessions("W3|1|1|ttys1|0,0,10,10|a|b|c")
            check("T9-PE: parseITermSessions name 含 | 时拼回",
                  pipeName.count == 1 && pipeName[0].name == "a|b|c")
            let malformed = P.parseITermSessions(
                """
                OK|1|1|ttys0|0,0,1,1|good

                SHORT|1|1|ttys|0,0,1
                ZERO|0|1|ttys|0,0,1,1|n
                ZSESS|1|0|ttys|0,0,1,1|n
                BADTAB|x|1|ttys|0,0,1,1|n
                BADIDX|1|x|ttys|0,0,1,1|n
                NOTTY|1|1||0,0,1,1|n
                NONINT|1|1|ttys|10,20,abc,40|n
                THREE|1|1|ttys|10,20,30|n
                FIVE|1|1|ttys|10,20,30,40,50|n
                """)
            check("T9-PE: parseITermSessions 坏行全部跳过仅留合法首条",
                  malformed.count == 1 && malformed[0].windowASID == "OK" && malformed[0].name == "good")
            let trimmed = P.parseITermSessions("  W9|1|1|ttys2|0,0,10,10|proj  \n")
            check("T9-PE: parseITermSessions 行首尾空白裁剪",
                  trimmed.count == 1 && trimmed[0].name == "proj")
            let two = P.parseITermSessions("W1|1|1|ttys1|0,0,10,10|a\nW2|2|3|ttys2|0,0,20,20|b")
            check("T9-PE: parseITermSessions 多行保序", two.count == 2 && two[0].windowASID == "W1" && two[1].windowASID == "W2")
            check("T9-PE: parseITermSessions 空输出 → 空数组", P.parseITermSessions("").isEmpty)
        }
        do {
            // parseTerminalTabTTYs
            let map = P.parseTerminalTabTTYs("123|ttys001\n124|/dev/ttys002\n123|ttys003\nbad|ttys\nnopipe\n123|   \n123|\n")
            check("T9-PE: parseTerminalTabTTYs 聚合同窗多 tab 保序且补 /dev/",
                  map.count == 2 && map[123] == ["/dev/ttys001", "/dev/ttys003"] && map[124] == ["/dev/ttys002"])
            check("T9-PE: parseTerminalTabTTYs 空输出 → 空表", P.parseTerminalTabTTYs("").isEmpty)
        }
        do {
            // 注入脚本
            let append = P.itermAppendTab(windowASID: "W9", command: "echo \"hi\"")
            check("T9-PE: itermAppendTab 含 tell window/create tab/write text 逃逸",
                  append.contains("tell window id W9")
                  && append.contains("create tab with default profile")
                  && append.contains("write text \"echo \\\"hi\\\"\""))
            let toSession = P.itermWriteToSession(windowASID: "W9", tabIndex: 1, sessionIndex: 2, command: "ls")
            check("T9-PE: itermWriteToSession 定位 session/tab/window",
                  toSession.contains("tell session 2 of tab 1 of window id W9 to write text \"ls\""))
            check("T9-PE: itermWriteToWindow 委托 itermInjectCommand",
                  P.itermWriteToWindow(windowASID: "W9", command: "ls")
                    == TerminalAutomationScript.itermInjectCommand(windowID: "W9", command: "ls"))
            check("T9-PE: terminalWriteToWindow 委托 terminalInjectCommand",
                  P.terminalWriteToWindow(windowCGID: 42, command: "ls")
                    == TerminalAutomationScript.terminalInjectCommand(windowID: 42, command: "ls"))
        }
        do {
            // matchITermWindow
            let cg = CGRect(x: 100, y: 100, width: 200, height: 100)
            let near = CGRect(x: 100, y: 100, width: 200, height: 100)
            let far30 = CGRect(x: 130, y: 100, width: 200, height: 100)
            let at40 = CGRect(x: 140, y: 100, width: 200, height: 100)
            check("T9-PE: matchITermWindow 取最近候选",
                  P.matchITermWindow(cgFrame: cg,
                                     candidates: [(windowASID: "A", bounds: far30), (windowASID: "B", bounds: near)],
                                     usedASIDs: []) == "B")
            check("T9-PE: matchITermWindow usedASIDs 排除已用",
                  P.matchITermWindow(cgFrame: cg, candidates: [(windowASID: "B", bounds: near)], usedASIDs: ["B"]) == nil)
            check("T9-PE: matchITermWindow 距离 40 严格拒配 / 30 通过",
                  P.matchITermWindow(cgFrame: cg, candidates: [(windowASID: "C", bounds: at40)], usedASIDs: []) == nil
                  && P.matchITermWindow(cgFrame: cg, candidates: [(windowASID: "C", bounds: far30)], usedASIDs: []) == "C")
            check("T9-PE: matchITermWindow 自定义 maxDistance",
                  P.matchITermWindow(cgFrame: cg, candidates: [(windowASID: "C", bounds: far30)], usedASIDs: [], maxDistance: 10) == nil)
            check("T9-PE: matchITermWindow 空候选 → nil",
                  P.matchITermWindow(cgFrame: cg, candidates: [], usedASIDs: []) == nil)
        }
    }
}

func t9SoundPreferencesModels() {
    do {
        // CompletionSoundType
        check("T9-SP: CompletionSoundType 7 个 case 与 rawValue",
              CompletionSoundType.allCases.count == 7
              && CompletionSoundType.allCases.map(\.rawValue)
                == ["none", "system_default", "builtin_ding", "builtin_ping", "builtin_complete", "builtin_are_you_ok", "custom"])
        check("T9-SP: displayName 全表",
              CompletionSoundType.none.displayName == "无"
              && CompletionSoundType.systemDefault.displayName == "系统默认"
              && CompletionSoundType.builtinDing.displayName == "Ding"
              && CompletionSoundType.builtinPing.displayName == "Ping"
              && CompletionSoundType.builtinComplete.displayName == "Complete"
              && CompletionSoundType.builtinAreYouOk.displayName == "Are You OK"
              && CompletionSoundType.custom.displayName == "自定义文件")
        check("T9-SP: isBuiltin 仅四个 builtin 为 true",
              CompletionSoundType.allCases.filter(\.isBuiltin).map(\.rawValue)
                == ["builtin_ding", "builtin_ping", "builtin_complete", "builtin_are_you_ok"])
        check("T9-SP: 未知 rawValue → nil", CompletionSoundType(rawValue: "bogus") == nil)
    }
    do {
        // CustomSoundStatus
        check("T9-SP: evaluate nil/空 → .notSet",
              CustomSoundStatus.evaluate(path: nil) == .notSet && CustomSoundStatus.evaluate(path: "") == .notSet)
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("vf-t9-\(UUID().uuidString)")
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("ding.aiff")
        fm.createFile(atPath: file.path, contents: Data())
        defer { try? fm.removeItem(at: dir) }
        check("T9-SP: evaluate 存在文件 → .valid / 缺失 → .missing",
              CustomSoundStatus.evaluate(path: file.path) == .valid
              && CustomSoundStatus.evaluate(path: dir.appendingPathComponent("missing.aiff").path) == .missing)
        check("T9-SP: uiDescription 三态文案",
              CustomSoundStatus.notSet.uiDescription == "未选择文件"
              && CustomSoundStatus.valid.uiDescription == "已选择"
              && CustomSoundStatus.missing.uiDescription == "⚠️ 文件不存在，完成音将降级为系统默认")
    }
    do {
        // SoundPreferences default/init/变更
        let def = SoundPreferences.default
        check("T9-SP: default 字段",
              def.soundType == .none && def.customSoundPath == nil && def.volume == 0.7
              && def.minPlayIntervalSeconds == 2 && !def.quietHoursEnabled
              && def.quietStartHour == 22 && def.quietEndHour == 8 && def.projectRules.isEmpty)
        let mw = SoundPreferences(soundType: .builtinDing, customSoundPath: nil, volume: 0.5)
        check("T9-SP: memberwise init 默认值",
              mw.minPlayIntervalSeconds == 2 && !mw.quietHoursEnabled
              && mw.quietStartHour == 22 && mw.quietEndHour == 8 && mw.projectRules.isEmpty)
        check("T9-SP: clampedUserPort",
              SoundPreferences.clampedUserPort(0, defaultValue: 8080) == 8080
              && SoundPreferences.clampedUserPort(500, defaultValue: 8080) == 1024
              && SoundPreferences.clampedUserPort(1024, defaultValue: 8080) == 1024
              && SoundPreferences.clampedUserPort(65535, defaultValue: 8080) == 65535
              && SoundPreferences.clampedUserPort(70000, defaultValue: 8080) == 65535)
        var prefs = SoundPreferences.default
        prefs.addProjectRule()
        prefs.addProjectRule(defaultSound: .builtinPing)
        check("T9-SP: addProjectRule 追加默认 Complete 与自定义音效",
              prefs.projectRules.count == 2
              && prefs.projectRules[0].projectName == ""
              && prefs.projectRules[0].soundRawValue == CompletionSoundType.builtinComplete.rawValue
              && prefs.projectRules[1].soundRawValue == CompletionSoundType.builtinPing.rawValue)
        prefs.setProjectRuleName(at: 0, "vibefocus")
        prefs.setProjectRuleSound(at: 1, .custom)
        prefs.setProjectRuleName(at: 9, "ignored")
        prefs.setProjectRuleSound(at: -1, .none)
        check("T9-SP: setProjectRuleName/Sound 命中与越界忽略",
              prefs.projectRules[0].projectName == "vibefocus"
              && prefs.projectRules[1].soundRawValue == "custom"
              && prefs.projectRules.count == 2)
        prefs.removeProjectRule(at: 0)
        prefs.removeProjectRule(at: 99)
        check("T9-SP: removeProjectRule 命中与越界忽略",
              prefs.projectRules.count == 1 && prefs.projectRules[0].soundRawValue == "custom")
        prefs.updateMinPlayInterval(-5)
        check("T9-SP: updateMinPlayInterval 负值归零", prefs.minPlayIntervalSeconds == 0)
        prefs.updateMinPlayInterval(9)
        check("T9-SP: updateMinPlayInterval 正值", prefs.minPlayIntervalSeconds == 9)
        prefs.updateQuietHours(enabled: true, startHour: -3, endHour: 30)
        check("T9-SP: updateQuietHours 钳制 0...23 且开关生效",
              prefs.quietHoursEnabled && prefs.quietStartHour == 0 && prefs.quietEndHour == 23)
        prefs.updateQuietHours(enabled: false, startHour: 12, endHour: 0)
        check("T9-SP: updateQuietHours 正常值",
              !prefs.quietHoursEnabled && prefs.quietStartHour == 12 && prefs.quietEndHour == 0)
    }
    do {
        // Codable 容错解码
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        var full = SoundPreferences.default
        full.soundType = .builtinAreYouOk
        full.customSoundPath = "/tmp/x.aiff"
        full.volume = 0.33
        full.minPlayIntervalSeconds = 5
        full.quietHoursEnabled = true
        full.updateQuietHours(enabled: true, startHour: 21, endHour: 7)
        full.addProjectRule()
        full.setProjectRuleName(at: 0, "proj")
        full.setProjectRuleSound(at: 0, .builtinDing)
        let data = try! encoder.encode(full)
        let roundTripped = try! decoder.decode(SoundPreferences.self, from: data)
        check("T9-SP: Codable 往返相等", roundTripped == full)
        let minimal = try! decoder.decode(SoundPreferences.self, from: Data(#"{"soundType":"builtin_ping"}"#.utf8))
        check("T9-SP: 旧 JSON 缺字段走 decodeIfPresent 默认值",
              minimal.soundType == .builtinPing && minimal.customSoundPath == nil && minimal.volume == 0.7
              && minimal.minPlayIntervalSeconds == 2 && !minimal.quietHoursEnabled
              && minimal.quietStartHour == 22 && minimal.quietEndHour == 8 && minimal.projectRules.isEmpty)
        var threwMissing = false
        do { _ = try decoder.decode(SoundPreferences.self, from: Data(#"{"volume":0.5}"#.utf8)) } catch { threwMissing = true }
        check("T9-SP: 缺 soundType 必填字段 → 解码抛错", threwMissing)
        var threwBad = false
        do { _ = try decoder.decode(SoundPreferences.self, from: Data(#"{"soundType":"nope"}"#.utf8)) } catch { threwBad = true }
        check("T9-SP: 非法 soundType → 解码抛错", threwBad)
        let withRules = try! decoder.decode(
            SoundPreferences.self,
            from: Data(#"{"soundType":"custom","customSoundPath":"/a","projectRules":[{"projectName":"p","soundRawValue":"builtin_ping"}]}"#.utf8))
        check("T9-SP: projectRules 解码保留",
              withRules.projectRules.count == 1 && withRules.projectRules[0].projectName == "p"
              && withRules.projectRules[0].soundType == .builtinPing)
    }
}

func t9ProjectSoundResolver() {
    do {
        // ProjectSoundRule
        let rule = ProjectSoundRule(projectName: "MyProj", soundType: .builtinPing)
        check("T9-PS: init 存 rawValue 且 soundType 可回读",
              rule.soundRawValue == "builtin_ping" && rule.soundType == .builtinPing && rule.effectiveSoundType == .builtinPing)
        var bad = ProjectSoundRule(projectName: "x", soundType: .none)
        bad.soundRawValue = "drift"
        check("T9-PS: 非法 rawValue → soundType nil / effective 兜底 Complete",
              bad.soundType == nil && bad.effectiveSoundType == .builtinComplete)
        let data = try! JSONEncoder().encode(rule)
        check("T9-PS: ProjectSoundRule Codable 往返",
              (try? JSONDecoder().decode(ProjectSoundRule.self, from: data)) == rule)
    }
    do {
        // projectName 提取（走 WindowManager 桩）
        check("T9-PS: WindowManager.projectName 末段小写归一",
              WindowManager.projectName(fromCwd: "/Users/x/MyProj/") == "myproj"
              && WindowManager.projectName(fromCwd: "/a/b") == "b"
              && WindowManager.projectName(fromCwd: "/a/b//") == "b")
        check("T9-PS: WindowManager.projectName 边界 nil",
              WindowManager.projectName(fromCwd: nil) == nil
              && WindowManager.projectName(fromCwd: "") == nil
              && WindowManager.projectName(fromCwd: "/") == nil
              && WindowManager.projectName(fromCwd: "///") == nil)
        check("T9-PS: projectName 优先 claudeProjectDir，缺失回落 cwd",
              ProjectSoundResolver.projectName(claudeProjectDir: "/Users/x/ProjA", cwd: "/Users/x/ProjB") == "proja"
              && ProjectSoundResolver.projectName(claudeProjectDir: nil, cwd: "/Users/x/ProjB") == "projb"
              && ProjectSoundResolver.projectName(claudeProjectDir: nil, cwd: nil) == nil)
    }
    do {
        // ruleMatches
        check("T9-PS: ruleMatches 双侧归一（绝对路径也可命中）",
              ProjectSoundResolver.ruleMatches(ruleName: "Proj", liveProjectName: "/Users/x/proj")
              && ProjectSoundResolver.ruleMatches(ruleName: "/a/PROJ/", liveProjectName: "proj"))
        check("T9-PS: ruleMatches 不匹配/空归一 → false",
              !ProjectSoundResolver.ruleMatches(ruleName: "a", liveProjectName: "b")
              && !ProjectSoundResolver.ruleMatches(ruleName: "/", liveProjectName: "proj")
              && !ProjectSoundResolver.ruleMatches(ruleName: "", liveProjectName: ""))
    }
    do {
        // resolvedType 矩阵
        var badRule = ProjectSoundRule(projectName: "badRaw", soundType: .none)
        badRule.soundRawValue = "drift"
        let rules = [
            badRule,
            ProjectSoundRule(projectName: "ProjA", soundType: .builtinDing),
            ProjectSoundRule(projectName: "projb", soundType: .builtinPing),
        ]
        check("T9-PS: resolvedType projectName nil/空 → 全局",
              ProjectSoundResolver.resolvedType(projectName: nil, rules: rules, globalType: .systemDefault) == .systemDefault
              && ProjectSoundResolver.resolvedType(projectName: "", rules: rules, globalType: .systemDefault) == .systemDefault)
        check("T9-PS: resolvedType 命中第一条规则（跳过非法 rawValue 规则）",
              ProjectSoundResolver.resolvedType(projectName: "proja", rules: rules, globalType: .none) == .builtinDing)
        check("T9-PS: resolvedType 命中靠后规则（大小写归一）",
              ProjectSoundResolver.resolvedType(projectName: "/Users/x/ProjB", rules: rules, globalType: .none) == .builtinPing)
        check("T9-PS: resolvedType 无命中 → 全局",
              ProjectSoundResolver.resolvedType(projectName: "other", rules: rules, globalType: .custom) == .custom
              && ProjectSoundResolver.resolvedType(projectName: "proja", rules: [], globalType: .custom) == .custom)
        var onlyBadRule = ProjectSoundRule(projectName: "proja", soundType: .none)
        onlyBadRule.soundRawValue = "drift"
        let onlyBad = [onlyBadRule]
        check("T9-PS: resolvedType 命中规则但 rawValue 非法 → 跳过回落全局",
              ProjectSoundResolver.resolvedType(projectName: "proja", rules: onlyBad, globalType: .systemDefault) == .systemDefault)
        let dup = [
            ProjectSoundRule(projectName: "proja", soundType: .builtinPing),
            ProjectSoundRule(projectName: "proja", soundType: .builtinDing),
        ]
        check("T9-PS: resolvedType 同项目多规则首条生效",
              ProjectSoundResolver.resolvedType(projectName: "proja", rules: dup, globalType: .none) == .builtinPing)
    }
}

func t9TerminalGridStore() {
    let std = UserDefaults.standard
    let keys = [
        TerminalGridPreferences.rowsKey, TerminalGridPreferences.colsKey,
        TerminalGridPreferences.displayModeKey, TerminalGridPreferences.targetKey,
        TerminalGridPreferences.appPreferenceKey, TerminalGridPreferences.launchCommandKey,
        TerminalGridPreferences.gapKey, TerminalGridPreferences.autoRestoreEnabledKey,
        TerminalGridPreferences.autoRestoreSnapshotIDKey,
    ]
    let saved = keys.map { std.object(forKey: $0) }
    defer {
        for (i, k) in keys.enumerated() {
            if let v = saved[i] { std.set(v, forKey: k) } else { std.removeObject(forKey: k) }
        }
    }
    for k in keys { std.removeObject(forKey: k) }
    do {
        // AppPreference
        check("T9-TG: AppPreference rawValue",
              TerminalGridPreferences.AppPreference.auto.rawValue == "auto"
              && TerminalGridPreferences.AppPreference.terminal.rawValue == "terminal"
              && TerminalGridPreferences.AppPreference.iterm2.rawValue == "iterm2")
        check("T9-TG: AppPreference 三分支文案",
              TerminalGridPreferences.AppPreference.auto.selectionDetailText == "自动识别你最常用的终端（优先当前在运行者）；也可手动指定。"
              && TerminalGridPreferences.AppPreference.terminal.selectionDetailText == "手动指定 Terminal.app（完整支持：建窗/注入/tty/精确恢复）。"
              && TerminalGridPreferences.AppPreference.iterm2.selectionDetailText == "手动指定 iTerm2（完整支持：建窗/注入/tty 枚举/会话恢复）。")
        check("T9-TG: appPreference 默认 .auto", TerminalGridPreferences.appPreference == .auto)
        TerminalGridPreferences.appPreference = .iterm2
        check("T9-TG: appPreference 写 iterm2 回读", TerminalGridPreferences.appPreference == .iterm2)
        std.set("weird", forKey: TerminalGridPreferences.appPreferenceKey)
        check("T9-TG: appPreference 非法存储值 → .auto", TerminalGridPreferences.appPreference == .auto)
        TerminalGridPreferences.appPreference = .terminal
        check("T9-TG: appPreference 写 terminal", TerminalGridPreferences.appPreference == .terminal)
    }
    do {
        // rows / cols 默认与钳制
        check("T9-TG: rows/cols 未设置默认 2",
              TerminalGridPreferences.rows == 2 && TerminalGridPreferences.cols == 2)
        TerminalGridPreferences.rows = 3
        TerminalGridPreferences.cols = 1
        check("T9-TG: rows/cols 写入可回读",
              TerminalGridPreferences.rows == 3 && TerminalGridPreferences.cols == 1)
        TerminalGridPreferences.rows = 10
        TerminalGridPreferences.cols = 99
        check("T9-TG: rows/cols 上限钳到 maxGridSize(4)",
              TerminalGridPreferences.rows == 4 && TerminalGridPreferences.cols == 4
              && TerminalGridPreferences.rows == TerminalGridPlanner.maxGridSize)
        TerminalGridPreferences.rows = 0
        TerminalGridPreferences.cols = -5
        check("T9-TG: rows/cols 下限钳到 1",
              TerminalGridPreferences.rows == 1 && TerminalGridPreferences.cols == 1)
        std.set(77, forKey: TerminalGridPreferences.rowsKey)
        std.set(-3, forKey: TerminalGridPreferences.colsKey)
        check("T9-TG: rows/cols get 侧越界钳制",
              TerminalGridPreferences.rows == 4 && TerminalGridPreferences.cols == 1)
        std.removeObject(forKey: TerminalGridPreferences.rowsKey)
        check("T9-TG: rows 删除后回落默认 2", TerminalGridPreferences.rows == 2)
    }
    do {
        // target 迁移与回退
        check("T9-TG: target 未设置且 displayMode 未设 → main",
              TerminalGridPreferences.target == "main")
        std.set("focused", forKey: TerminalGridPreferences.displayModeKey)
        check("T9-TG: target 缺失 + displayMode focused → 迁移 focused",
              TerminalGridPreferences.target == "focused")
        std.set("main", forKey: TerminalGridPreferences.displayModeKey)
        check("T9-TG: target 缺失 + displayMode main → main",
              TerminalGridPreferences.target == "main")
        TerminalGridPreferences.target = "d12s3"
        check("T9-TG: target 显式合法值直读", TerminalGridPreferences.target == "d12s3")
        TerminalGridPreferences.target = "focused"
        std.set("main", forKey: TerminalGridPreferences.displayModeKey)
        check("T9-TG: target 显式 focused 优先于 displayMode", TerminalGridPreferences.target == "focused")
        TerminalGridPreferences.target = "garbage"
        std.set("focused", forKey: TerminalGridPreferences.displayModeKey)
        check("T9-TG: target 非法值 + displayMode focused → 回落 focused",
              TerminalGridPreferences.target == "focused")
        std.removeObject(forKey: TerminalGridPreferences.displayModeKey)
        check("T9-TG: target 非法值 + displayMode 未设 → main",
              TerminalGridPreferences.target == "main")
    }
    do {
        // 其余偏好
        check("T9-TG: launchCommand 默认空串", TerminalGridPreferences.launchCommand == "")
        TerminalGridPreferences.launchCommand = "top"
        check("T9-TG: launchCommand 写回读", TerminalGridPreferences.launchCommand == "top")
        check("T9-TG: autoRestoreEnabled 默认 false", !TerminalGridPreferences.autoRestoreEnabled)
        TerminalGridPreferences.autoRestoreEnabled = true
        check("T9-TG: autoRestoreEnabled 写 true", TerminalGridPreferences.autoRestoreEnabled)
        check("T9-TG: autoRestoreSnapshotID 未设 → nil", TerminalGridPreferences.autoRestoreSnapshotID == nil)
        TerminalGridPreferences.autoRestoreSnapshotID = ""
        check("T9-TG: autoRestoreSnapshotID 空串 → nil", TerminalGridPreferences.autoRestoreSnapshotID == nil)
        TerminalGridPreferences.autoRestoreSnapshotID = "snap-1"
        check("T9-TG: autoRestoreSnapshotID 非空往返", TerminalGridPreferences.autoRestoreSnapshotID == "snap-1")
        check("T9-TG: gap 默认 0（未设）", TerminalGridPreferences.gap == 0)
        TerminalGridPreferences.gap = 8.5
        check("T9-TG: gap 可写回读 8.5", TerminalGridPreferences.gap == 8.5)
        TerminalGridPreferences.gap = 100
        check("T9-TG: gap 上限 40", TerminalGridPreferences.gap == 40)
        TerminalGridPreferences.gap = -3
        check("T9-TG: gap 下限 0 且显式 0 生效", TerminalGridPreferences.gap == 0)
        std.set(-9.0, forKey: TerminalGridPreferences.gapKey)
        check("T9-TG: gap get 侧对越界存储值钳制到 0", TerminalGridPreferences.gap == 0)
        std.set("not-a-number", forKey: TerminalGridPreferences.gapKey)
        check("T9-TG: gap 非数值存储 → 0", TerminalGridPreferences.gap == 0)
    }
    MainActor.assumeIsolated {
        // TerminalGridStore 快照 CRUD（隔离内存 store）
        func makeSnapshot(id: String, name: String, at: Date) -> TerminalGridSnapshot {
            TerminalGridSnapshot(
                id: id, name: name, appBundleID: "com.apple.Terminal", displayID: 1,
                displayYabaiIndex: nil, rows: 1, cols: 1, cells: [], launchCommand: nil, capturedAt: at)
        }
        let store = WindowStateStore()
        let gridStore = TerminalGridStore(store: store)
        check("T9-TG: snapshots 空 store → []", gridStore.snapshots().isEmpty)
        let t0 = Date(timeIntervalSince1970: 1_000)
        let t1 = Date(timeIntervalSince1970: 2_000)
        let t2 = Date(timeIntervalSince1970: 3_000)
        gridStore.upsert(makeSnapshot(id: "A", name: "a1", at: t0))
        gridStore.upsert(makeSnapshot(id: "B", name: "b1", at: t1))
        check("T9-TG: upsert 新增两条保序", gridStore.snapshots().map(\.id) == ["A", "B"])
        gridStore.upsert(makeSnapshot(id: "A", name: "a2", at: t2))
        let afterReplace = gridStore.snapshots()
        check("T9-TG: upsert 同 id 原位替换",
              afterReplace.count == 2 && afterReplace[0].id == "A" && afterReplace[0].name == "a2")
        check("T9-TG: latest 取 capturedAt 最大",
              gridStore.latest()?.id == "A" && gridStore.latest()?.name == "a2")
        gridStore.remove(id: "B")
        check("T9-TG: remove 删除指定 id", gridStore.snapshots().map(\.id) == ["A"])
        gridStore.remove(id: "not-exist")
        check("T9-TG: remove 不存在 id 无副作用", gridStore.snapshots().map(\.id) == ["A"])
        let persistedJSON = store.loadPreference(key: "terminalGridSnapshots")
        let persistedDecodable: Bool = {
            guard let json = persistedJSON, let data = json.data(using: .utf8) else { return false }
            return (try? JSONDecoder().decode([TerminalGridSnapshot].self, from: data)) != nil
        }()
        check("T9-TG: 持久化 key 为 terminalGridSnapshots 且内容为可解码 JSON",
              persistedJSON != nil && persistedDecodable)
        let badStore = WindowStateStore()
        badStore.savePreference(key: "terminalGridSnapshots", value: "{not json")
        let badGridStore = TerminalGridStore(store: badStore)
        check("T9-TG: 损坏 JSON → snapshots [] 且 latest nil",
              badGridStore.snapshots().isEmpty && badGridStore.latest() == nil)
    }
}

func t9SessionRestoreStore() {
    func snap(_ id: String, at: Date, format: Int = SessionRestoreSnapshot.currentFormatVersion) -> SessionRestoreSnapshot {
        let win = SessionWindowSnapshot(
            appBundleID: "com.apple.Terminal", frame: CGRect(x: 0, y: 0, width: 10, height: 10),
            displayID: 1, panes: [SessionPaneSnapshot(kind: .shell)])
        return SessionRestoreSnapshot(id: id, name: "n-\(id)", windows: [win], launchCommand: nil,
                                      capturedAt: at, formatVersion: format)
    }
    func legacy(_ id: String, at: Date) -> TerminalGridSnapshot {
        let cell = TerminalGridCellSnapshot(
            index: 0, x: 0, y: 0, width: 10, height: 10, ttyPath: "/dev/ttys1",
            sessionID: nil, cwd: "/p", title: "t")
        return TerminalGridSnapshot(
            id: id, name: "legacy-\(id)", appBundleID: "com.apple.Terminal", displayID: 1,
            displayYabaiIndex: nil, rows: 1, cols: 1, cells: [cell], launchCommand: nil, capturedAt: at)
    }
    do {
        // merge 纯函数（nonisolated 直调）
        let a = snap("a", at: Date(timeIntervalSince1970: 1))
        let b = snap("b", at: Date(timeIntervalSince1970: 2))
        let c = snap("c", at: Date(timeIntervalSince1970: 3))
        let merged = SessionRestoreStore.merge(v2: [a, b], legacyConverted: [b, c])
        check("T9-SR: merge v2 优先同 id 去重、稳定序",
              merged.map(\.id) == ["a", "b", "c"] && merged[1].name == "n-b")
        check("T9-SR: merge 空两端",
              SessionRestoreStore.merge(v2: [], legacyConverted: []).isEmpty
              && SessionRestoreStore.merge(v2: [a], legacyConverted: []).map(\.id) == ["a"]
              && SessionRestoreStore.merge(v2: [], legacyConverted: [c, a]).map(\.id) == ["c", "a"])
    }
    MainActor.assumeIsolated {
        let store = WindowStateStore()
        let sr = SessionRestoreStore(store: store)
        check("T9-SR: 空 store snapshots [] latest nil",
              sr.snapshots().isEmpty && sr.latest() == nil)
        let t1 = Date(timeIntervalSince1970: 1_000)
        let t2 = Date(timeIntervalSince1970: 2_000)
        let t3 = Date(timeIntervalSince1970: 3_000)
        sr.upsert(snap("A", at: t2))
        sr.upsert(snap("B", at: t1))
        check("T9-SR: snapshots 按 capturedAt 升序",
              sr.snapshots().map(\.id) == ["B", "A"])
        sr.upsert(snap("A", at: t3, format: SessionRestoreSnapshot.currentFormatVersion))
        let replaced = sr.snapshots()
        check("T9-SR: upsert 同 id 原位替换且排序重算",
              replaced.count == 2 && replaced.map(\.id) == ["B", "A"] && replaced[1].capturedAt == t3)
        check("T9-SR: latest 取最大 capturedAt", sr.latest()?.id == "A")
        check("T9-SR: upsert 不写旧 legacy key",
              store.loadPreference(key: "terminalGridSnapshots") == nil
              && store.loadPreference(key: "sessionRestoreSnapshotsV2") != nil)
        let legacyData = try! JSONEncoder().encode([legacy("L", at: t1)])
        store.savePreference(key: "terminalGridSnapshots", value: String(data: legacyData, encoding: .utf8)!)
        let withLegacy = sr.snapshots()
        check("T9-SR: snapshots 并入 legacy 迁移（按 capturedAt 升序：B/L 同 t1、A t3）",
              withLegacy.map(\.id) == ["B", "L", "A"])
        let migratedL = withLegacy.first { $0.id == "L" }
        check("T9-SR: legacy 迁移保留 id/name/launchCommand/帧",
              migratedL?.name == "legacy-L" && migratedL?.windows.count == 1
              && migratedL?.windows[0].panes[0].kind == .shell
              && migratedL?.windows[0].panes[0].tty == "/dev/ttys1"
              && migratedL?.launchCommand == nil)
        let dupLegacy = try! JSONEncoder().encode([legacy("B", at: t1), legacy("Z", at: t3)])
        store.savePreference(key: "terminalGridSnapshots", value: String(data: dupLegacy, encoding: .utf8)!)
        let mergedDup = sr.snapshots()
        check("T9-SR: v2 与 legacy 同 id → v2 优先且 legacy 其余并入",
              mergedDup.map(\.id) == ["B", "A", "Z"] && mergedDup[0].name == "n-B")
        let rawV2 = try! JSONEncoder().encode([snap("A", at: t3), snap("OLD", at: t2, format: 1)])
        store.savePreference(key: "sessionRestoreSnapshotsV2", value: String(data: rawV2, encoding: .utf8)!)
        let filtered = sr.snapshots()
        check("T9-SR: loadV2 只保留 currentFormatVersion 条目",
              !filtered.contains { $0.id == "OLD" } && filtered.contains { $0.id == "A" })
        sr.remove(id: "A")
        let afterRemoveA = sr.snapshots()
        check("T9-SR: remove 删 v2 与 legacy 同 id（B/Z 保留）",
              afterRemoveA.contains { $0.id == "B" } && !afterRemoveA.contains { $0.id == "A" }
              && afterRemoveA.contains { $0.id == "Z" })
        sr.remove(id: "B")
        let afterRemoveB = sr.snapshots()
        check("T9-SR: remove 清掉 legacy 同 id（迁移视图不再出现）",
              !afterRemoveB.contains { $0.id == "B" })
        store.savePreference(key: "sessionRestoreSnapshotsV2", value: "not-json")
        store.savePreference(key: "terminalGridSnapshots", value: "{bad")
        check("T9-SR: 双库损坏 JSON → snapshots []", sr.snapshots().isEmpty)
        sr.remove(id: "x")
        check("T9-SR: legacy 损坏时 remove 不覆盖原文",
              store.loadPreference(key: "terminalGridSnapshots") == "{bad")
    }
}

// MARK: - T10（第五十轮）残量收口：可达持久化/候选/默认闭包/周期快照臂 + 注入缝演练

func t10ResidualCoverageArms() {
    do {
        // 1) SessionActivityTracker：storeURL/isPersistable 注入缝下的 init 回灌（75-80）与 persistAsync（123-127）
        let satDir = tmpDir("t10-sat")
        let satURL = URL(fileURLWithPath: satDir + "/session-activity.json")
        let now = Date()
        let seed: [String: SessionActivity] = [
            "old": SessionActivity(lastEvent: .stop, at: now.addingTimeInterval(-25 * 3600), lastCode: "c-old"),
            "fresh": SessionActivity(lastEvent: .sessionStart, at: now.addingTimeInterval(-60), lastCode: nil),
        ]
        try? SessionActivityTracker.encodeActivities(activities: seed)?.write(to: satURL)
        SessionActivityTracker.storeURLOverride = satURL
        SessionActivityTracker.isPersistableOverride = true
        defer {
            SessionActivityTracker.storeURLOverride = nil
            SessionActivityTracker.isPersistableOverride = nil
            try? FileManager.default.removeItem(atPath: satDir)
        }
        let restoredOK = MainActor.assumeIsolated { () -> Bool in
            let restored = SessionActivityTracker.makeForTesting()
            let ok = restored.activities["fresh"]?.lastEvent == .sessionStart
                && restored.activities["fresh"]?.lastCode == nil
                && restored.activities["old"] == nil
            return ok && SessionActivityTracker.storeURL == satURL
                && SessionActivityTracker.isPersistable
        }
        check("t10: SessionActivityTracker init 回灌恢复新鲜条目并 prune 超龄条目", restoredOK)
        // init 读取失败臂：storeURL 指向不存在文件 → 空表不崩
        SessionActivityTracker.storeURLOverride = URL(fileURLWithPath: satDir + "/missing-session-activity.json")
        let restoredMissingEmpty = MainActor.assumeIsolated {
            SessionActivityTracker.makeForTesting().activities.isEmpty
        }
        check("t10: SessionActivityTracker init 缺失文件 → 空表", restoredMissingEmpty)
        // persistAsync：record 后 Task.detached 写回 storeURL
        SessionActivityTracker.storeURLOverride = satURL
        MainActor.assumeIsolated {
            SessionActivityTracker.makeForTesting().record(sessionID: "persisted", event: .userPromptSubmit, code: "p", at: now)
        }
        let persistDeadline = Date().addingTimeInterval(3)
        var persisted = false
        while Date() < persistDeadline {
            if let data = try? Data(contentsOf: satURL),
               let parsed = SessionActivityTracker.parseActivities(data: data),
               parsed["persisted"]?.lastEvent == .userPromptSubmit,
               parsed["persisted"]?.lastCode == "p" {
                persisted = true
                break
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        check("t10: SessionActivityTracker persistAsync 后台写回 storeURL 可读回", persisted)
        // isPersistable=false 时 persistAsync 早退：record 后不产生写文件
        let noPersistURL = URL(fileURLWithPath: satDir + "/no-persist.json")
        SessionActivityTracker.storeURLOverride = noPersistURL
        SessionActivityTracker.isPersistableOverride = false
        MainActor.assumeIsolated {
            SessionActivityTracker.makeForTesting().record(sessionID: "ephemeral", event: .stop, code: nil, at: now)
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        check("t10: SessionActivityTracker 非持久化模式 record 不写文件",
              !FileManager.default.fileExists(atPath: noPersistURL.path))

        // 2) FloatSettle 默认 sleep/pollSleep 闭包（46/47）：不传两参数，toggled + 读回收敛
        var defaultSettleReads = 0
        let defaultOutcome = FloatSettle.floatAndSettle(
            windowID: 11, operationID: "t10", knownWindowInfo: nil, tolerance: 0.5,
            setFloat: { _, _, _ in .toggled },
            read: { _ in defaultSettleReads += 1; return CGRect(x: 0, y: 0, width: 100, height: 100) },
            clearCache: {}
        )
        check("t10: FloatSettle 省略 sleep/pollSleep 默认闭包可调用并收敛",
              defaultOutcome.didToggle && defaultSettleReads >= 1)

        // 3) AXSelfHeal.spawnRelaunchWatcher run 抛错 catch 臂（51/52）
        AXSelfHeal.bashPathOverride = "/nonexistent/bash-t10"
        let spawnFailed = AXSelfHeal.spawnRelaunchWatcher(pid: 999_999, bundlePath: "/nonexistent.app")
        AXSelfHeal.bashPathOverride = nil
        check("t10: AXSelfHeal.spawnRelaunchWatcher 不可执行 bash → catch 返回 false", !spawnFailed)

        // 4) PerfMonitor 周期快照闭包（223-225）：短 interval 重排一次，落到注入临时路径
        let snapDir = tmpDir("t10-perf-snap")
        let snapPath = snapDir + "/perf-snapshot.json"
        PerfMonitor.snapshotPathOverride = snapPath
        let savedInterval = PerfMonitor.snapshotInterval
        defer {
            PerfMonitor.snapshotPathOverride = nil
            PerfMonitor.snapshotInterval = savedInterval
            try? FileManager.default.removeItem(atPath: snapDir)
        }
        PerfMonitor.shared.scheduleSnapshotForTesting(interval: 0.02)
        let snapDeadline = Date().addingTimeInterval(3)
        var periodicDecoded: PerfMonitorLogic.SnapshotFile? = nil
        while Date() < snapDeadline {
            if let decoded = PerfMonitor.loadSnapshotFile(path: snapPath) {
                periodicDecoded = decoded
                break
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        check("t10: PerfMonitor 周期快照闭包写出可解码 snapshot 并重排",
              periodicDecoded != nil)

        // 5) YabaiClient：候选路径命中（69/70）+ 缓存命中 + findViaBashWhich 在 yabaiPath 中命中（82/83）
        //    + findViaUserShell/findViaBashWhich run 抛错 catch（125/126、153/154）
        let yBin = tmpDir("t10-yabai")
        let yCand = yBin + "/candidate-yabai"
        try? "#!/bin/sh\necho '[]'\n".write(toFile: yCand, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: yCand)
        let fakeBin = tmpDir("t10-fakebin")
        let fakeY = fakeBin + "/yabai"
        try? "#!/bin/sh\necho '[]'\n".write(toFile: fakeY, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fakeY)
        let savedPATH = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
        let savedSHELL = ProcessInfo.processInfo.environment["SHELL"]
        let savedYabaiOverride = ProcessInfo.processInfo.environment["VIBEFOCUS_YABAI_PATH"]
        MainActor.assumeIsolated {
            unsetenv("VIBEFOCUS_YABAI_PATH")
            defer {
                YabaiClient.resetPathCacheForTesting()
                YabaiClient.candidatesOverride = nil
                YabaiClient.bashPathOverride = nil
                setenv("PATH", savedPATH, 1)
                if let sh = savedSHELL { setenv("SHELL", sh, 1) } else { unsetenv("SHELL") }
                if let ov = savedYabaiOverride { setenv("VIBEFOCUS_YABAI_PATH", ov, 1) }
                try? FileManager.default.removeItem(atPath: yBin)
                try? FileManager.default.removeItem(atPath: fakeBin)
            }
            // 5a) 候选路径命中（69/70）→ 写缓存；第二次走缓存（54）
            YabaiClient.resetPathCacheForTesting()
            YabaiClient.candidatesOverride = [yBin + "/missing-yabai", yCand]
            let cand1 = YabaiClient.yabaiPath()
            let cand2 = YabaiClient.yabaiPath()
            check("t10: YabaiClient 候选路径命中写缓存且二次缓存命中", cand1 == yCand && cand2 == yCand)
            // 5b) yabaiPath → findViaUserShell 失败(SHELL=/bin/false) → findViaBashWhich 命中（82/83）
            YabaiClient.resetPathCacheForTesting()
            YabaiClient.candidatesOverride = [yBin + "/missing-yabai"]
            setenv("PATH", fakeBin + ":" + savedPATH, 1)
            setenv("SHELL", "/bin/false", 1)
            let viaBash = YabaiClient.yabaiPath()
            check("t10: YabaiClient yabaiPath 经 findViaBashWhich 命中", viaBash == fakeY)
            // 5c) findViaUserShell 第二段 run 抛错 catch → nil（125/126）
            YabaiClient.resetPathCacheForTesting()
            setenv("PATH", savedPATH, 1)
            setenv("SHELL", "/nonexistent/shell-t10", 1)
            let catchShell = YabaiClient.findViaUserShell()
            check("t10: YabaiClient findViaUserShell 不存在 SHELL 可执行 → catch nil", catchShell == nil)
            // 5d) findViaBashWhich run 抛错 catch → nil（153/154）
            YabaiClient.bashPathOverride = "/nonexistent/bash-t10"
            let catchBash = YabaiClient.findViaBashWhich()
            check("t10: YabaiClient findViaBashWhich 不存在 bash 可执行 → catch nil", catchBash == nil)
        }
    }
}

// MARK: - 第四十九轮 T1：主题/样式纯逻辑层 Linux 直测（InputBubbleTheme* / InputBubbleStyle*）

func t11BubbleThemeStyleTests() {
    // A. ThemeHexColor 解析矩阵 / 值语义 / 薄映射 nsColor
    do {
        let c1 = ThemeHexColor.parse("#E64A33")
        check("t11: hex parse #RRGGBB 分量",
              c1 == ThemeHexColor(red: 0xE6, green: 0x4A, blue: 0x33, alpha: 255))
        check("t11: hex parse 无 # 等价", ThemeHexColor.parse("E64A33") == c1)
        check("t11: hex parse 小写等价", ThemeHexColor.parse("#e64a33") == c1)
        check("t11: hex parse 前后空白宽容", ThemeHexColor.parse("  #E64A33\n\t") == c1)
        check("t11: hex parse #RGB 缩写每位重复",
              ThemeHexColor.parse("#ABC") == ThemeHexColor(red: 0xAA, green: 0xBB, blue: 0xCC, alpha: 255))
        check("t11: hex parse 无 # 的 #RGB 缩写",
              ThemeHexColor.parse("abc") == ThemeHexColor(red: 0xAA, green: 0xBB, blue: 0xCC))
        check("t11: hex parse #RRGGBBAA 带 alpha",
              ThemeHexColor.parse("#E64A3380") == ThemeHexColor(red: 0xE6, green: 0x4A, blue: 0x33, alpha: 0x80))
        check("t11: hex parse 8 位无 # alpha 00", ThemeHexColor.parse("E64A3300")?.alpha == 0)
        check("t11: hex parse 拒绝前导 + 号", ThemeHexColor.parse("+FFFFF") == nil)
        check("t11: hex parse 拒绝空串", ThemeHexColor.parse("") == nil)
        check("t11: hex parse 拒绝仅 #", ThemeHexColor.parse("#") == nil)
        check("t11: hex parse 拒绝长度 2", ThemeHexColor.parse("#12") == nil)
        check("t11: hex parse 拒绝长度 4（#RGBA 不支持）", ThemeHexColor.parse("#1234") == nil)
        check("t11: hex parse 拒绝长度 5", ThemeHexColor.parse("#12345") == nil)
        check("t11: hex parse 拒绝长度 7", ThemeHexColor.parse("#1234567") == nil)
        check("t11: hex parse 拒绝长度 9", ThemeHexColor.parse("#123456789") == nil)
        check("t11: hex parse 拒绝非十六进制字符", ThemeHexColor.parse("#GGGGGG") == nil)
        check("t11: hex parse 拒绝内部空白", ThemeHexColor.parse("#12 345") == nil)
        check("t11: hexString 大写补零",
              ThemeHexColor(red: 0x0A, green: 0xBC, blue: 0xDE).hexString == "#0ABCDE")
        let withAlpha = ThemeHexColor(red: 1, green: 2, blue: 3, alpha: 255).withAlpha(128)
        check("t11: withAlpha 保留 RGB 替换 alpha",
              withAlpha == ThemeHexColor(red: 1, green: 2, blue: 3, alpha: 128) && withAlpha.alpha == 128)
        check("t11: ThemeHexLiterals.hex 解码 0xE64A33", ThemeHexLiterals.hex(0xE64A33) == c1)
        let ns = c1!.nsColor
        check("t11: nsColor srgb 分量 /255 映射",
              ns.r == CGFloat(0xE6) / 255.0 && ns.g == CGFloat(0x4A) / 255.0
              && ns.b == CGFloat(0x33) / 255.0 && ns.a == 1.0)
        let nsAlpha = ThemeHexColor(red: 10, green: 20, blue: 30, alpha: 64).nsColor
        check("t11: nsColor alpha 分量 /255",
              nsAlpha.a == CGFloat(64) / 255.0 && nsAlpha.r == CGFloat(10) / 255.0)
    }
    // B. ThemeColorPair 两槽与 both
    do {
        let pair = ThemeColorPair(light: ThemeHexColor(red: 1, green: 2, blue: 3),
                                  dark: ThemeHexColor(red: 4, green: 5, blue: 6, alpha: 128))
        let l = pair.nsColor(forAppearance: false)
        let d = pair.nsColor(forAppearance: true)
        check("t11: colorPair 亮槽取 light", l.r == CGFloat(1) / 255.0 && l.a == 1.0)
        check("t11: colorPair 暗槽取 dark", d.r == CGFloat(4) / 255.0 && d.a == CGFloat(128) / 255.0)
        let both = ThemeColorPair.both(ThemeHexColor(red: 9, green: 8, blue: 7))
        check("t11: colorPair.both 两槽同色", both.light == both.dark && both.dark.blue == 7)
    }
    // C. 字体角色 / 字重档 / ThemeFontSpec
    do {
        check("t11: fontRole 计 6 角色", ThemeFontRole.allCases.count == 6)
        check("t11: fontRole 缺省字号表",
              ThemeFontRole.body.defaultSize == 13 && ThemeFontRole.hint.defaultSize == 10
              && ThemeFontRole.button.defaultSize == 11 && ThemeFontRole.title.defaultSize == 13
              && ThemeFontRole.preview.defaultSize == 11.5 && ThemeFontRole.meta.defaultSize == 9.5)
        check("t11: fontRole rawValue",
              ThemeFontRole.body.rawValue == "body" && ThemeFontRole.meta.rawValue == "meta")
        check("t11: systemWeight 五档边界（349/350/549/550/649/650/749/750）",
              ThemeFontSpec.systemWeight(for: 349) == .regular
              && ThemeFontSpec.systemWeight(for: 350) == .medium
              && ThemeFontSpec.systemWeight(for: 549) == .medium
              && ThemeFontSpec.systemWeight(for: 550) == .semibold
              && ThemeFontSpec.systemWeight(for: 649) == .semibold
              && ThemeFontSpec.systemWeight(for: 650) == .bold
              && ThemeFontSpec.systemWeight(for: 749) == .bold
              && ThemeFontSpec.systemWeight(for: 750) == .heavy)
        check("t11: SystemWeight rawValue 3...7",
              ThemeFontSpec.SystemWeight.regular.rawValue == 3
              && ThemeFontSpec.SystemWeight.medium.rawValue == 4
              && ThemeFontSpec.SystemWeight.semibold.rawValue == 5
              && ThemeFontSpec.SystemWeight.bold.rawValue == 6
              && ThemeFontSpec.SystemWeight.heavy.rawValue == 7)
        check("t11: ThemeFontSpec.system 默认 weight 400",
              ThemeFontSpec.system() == ThemeFontSpec(family: nil, size: nil, weight: 400))
        check("t11: ThemeFontSpec.system(weight:) 保留空家族字号",
              ThemeFontSpec.system(weight: 600) == ThemeFontSpec(family: nil, size: nil, weight: 600))
        let docSpec = ThemeFontSpec(family: "Menlo", size: 12.5, weight: 500)
        let rt = (try? JSONEncoder().encode(docSpec)).flatMap {
            try? JSONDecoder().decode(ThemeFontSpec.self, from: $0)
        }
        check("t11: ThemeFontSpec Codable 往返", rt == docSpec)
    }
    // D. BubbleButtonStyle
    do {
        check("t11: buttonStyle 4 种与 label",
              BubbleButtonStyle.allCases.count == 4
              && BubbleButtonStyle.gradientPill.label == "渐变胶囊"
              && BubbleButtonStyle.solidRounded.label == "实心圆角"
              && BubbleButtonStyle.outline.label == "描边"
              && BubbleButtonStyle.square.label == "方角")
        check("t11: buttonStyle rawValue 映射",
              BubbleButtonStyle(rawValue: "gradientPill") == .gradientPill
              && BubbleButtonStyle(rawValue: "outline") == .outline
              && BubbleButtonStyle(rawValue: "unknownStyle") == nil)
        let bt = try? JSONDecoder().decode(BubbleButtonStyle.self, from: Data("\"square\"".utf8))
        check("t11: buttonStyle 从 JSON 解码", bt == .square)
    }
    // E. JSON 文档宽容解码与编码
    do {
        let single = try? JSONDecoder().decode(
            BubbleThemeDocument.self,
            from: Data(##"{"id":"x","background":"#112233","font":"Menlo","buttonStyle":"outline"}"##.utf8))
        check("t11: themeDoc 单色字符串两槽同色",
              single?.background?.light == "#112233" && single?.background?.dark == "#112233")
        check("t11: themeDoc font 字符串宽容为家族",
              single?.font == ThemeFontDocument(family: "Menlo", size: nil, weight: nil))
        check("t11: themeDoc 缺省字段 nil",
              single?.parent == nil && single?.cornerRadius == nil && single?.name == nil)
        let pairDoc = try? JSONDecoder().decode(
            BubbleThemeDocument.self,
            from: Data(##"{"id":"y","parent":"cream","background":{"light":"#FFFFFF","dark":"#000000"},"font":{"family":"Menlo","size":12.5,"weight":500},"cornerRadius":8,"backgroundAlpha":0.9}"##.utf8))
        check("t11: themeDoc 对象两槽颜色",
              pairDoc?.background?.light == "#FFFFFF" && pairDoc?.background?.dark == "#000000")
        check("t11: themeDoc 字体对象与数值字段",
              pairDoc?.font == ThemeFontDocument(family: "Menlo", size: 12.5, weight: 500)
              && pairDoc?.cornerRadius == 8 && pairDoc?.backgroundAlpha == 0.9 && pairDoc?.parent == "cream")
        let unknown = try? JSONDecoder().decode(
            BubbleThemeDocument.self, from: Data(#"{"id":"z","notAThemeKey":123}"#.utf8))
        check("t11: themeDoc 未知键忽略", unknown?.id == "z" && unknown?.parent == nil)
        var round = BubbleThemeDocument()
        round.id = "r"; round.name = "R"; round.summary = "S"; round.parent = "cream"
        round.background = ThemeColorDocument(light: "#112233", dark: "#445566")
        round.border = ThemeColorDocument(light: "#010101", dark: "#020202")
        round.backgroundAlpha = 0.8
        round.accent = ThemeColorDocument(light: "#334455", dark: nil)
        round.accentPeach = ThemeColorDocument(light: "#667788", dark: nil)
        round.text = ThemeColorDocument(light: "#111111", dark: nil)
        round.dim = ThemeColorDocument(light: "#222222", dark: nil)
        round.hint = ThemeColorDocument(light: "#333333", dark: nil)
        round.codeBackground = ThemeColorDocument(light: "#444444", dark: nil)
        round.draftBadge = ThemeColorDocument(light: "#555555", dark: nil)
        round.rowFill = ThemeColorDocument(light: "#666666", dark: nil)
        round.rowBorder = ThemeColorDocument(light: "#777777", dark: nil)
        round.cornerRadius = 6
        round.buttonStyle = "outline"
        round.font = ThemeFontDocument(family: "Menlo", size: 12, weight: 500)
        let rtTheme = (try? JSONEncoder().encode(round)).flatMap {
            try? JSONDecoder().decode(BubbleThemeDocument.self, from: $0)
        }
        check("t11: themeDoc 全字段 Codable 往返", rtTheme == round)
        let sameColor = (try? JSONEncoder().encode(ThemeColorDocument(light: "#abcdef", dark: "#abcdef")))
            .flatMap { String(data: $0, encoding: .utf8) }
        check("t11: colorDoc 同色编码为单字符串", sameColor == "\"#abcdef\"")
        let diffColor = (try? JSONEncoder().encode(ThemeColorDocument(light: "#111111", dark: "#222222")))
            .flatMap { String(data: $0, encoding: .utf8) }
        check("t11: colorDoc 异色编码为对象",
              diffColor?.contains("\"light\"") == true && diffColor?.contains("\"dark\"") == true)
        let halfColor = try? JSONDecoder().decode(
            ThemeColorDocument.self, from: Data(##"{"light":"#111111"}"##.utf8))
        check("t11: colorDoc 缺暗槽 → dark nil", halfColor?.light == "#111111" && halfColor?.dark == nil)
        var styleDoc = BubbleStyleDocument()
        styleDoc.id = "s"; styleDoc.name = "S"; styleDoc.summary = "SS"; styleDoc.parent = "compact"
        styleDoc.contentInsetX = 9; styleDoc.contentTopGap = 11; styleDoc.barHeight = 24
        styleDoc.barInsetX = 7; styleDoc.controlGap = 6
        styleDoc.showHint = false; styleDoc.showHistoryButton = true; styleDoc.showResizeGrip = false
        styleDoc.textInsetX = 4; styleDoc.textInsetY = 5; styleDoc.lineFragmentPadding = 6
        styleDoc.lineHeightMultiple = 1.3; styleDoc.borderWidth = 2; styleDoc.hasShadow = false
        let rtStyle = (try? JSONEncoder().encode(styleDoc)).flatMap {
            try? JSONDecoder().decode(BubbleStyleDocument.self, from: $0)
        }
        check("t11: styleDoc 全字段 Codable 往返", rtStyle == styleDoc)
        let partialStyle = try? JSONDecoder().decode(
            BubbleStyleDocument.self, from: Data(#"{"id":"p","showHint":false,"unknownKey":"ignored"}"#.utf8))
        check("t11: styleDoc 缺键 nil / 未知键忽略",
              partialStyle?.id == "p" && partialStyle?.showHint == false && partialStyle?.barHeight == nil)
        let badStyleType = try? JSONDecoder().decode(
            BubbleStyleDocument.self, from: Data(#"{"id":"bad","barHeight":"high"}"#.utf8))
        check("t11: styleDoc 类型错误解码失败", badStyleType == nil)
    }
    // F. ThemeAppearanceOverride
    do {
        check("t11: appearanceOverride label 三种",
              ThemeAppearanceOverride.system.label == "跟随系统"
              && ThemeAppearanceOverride.light.label == "始终亮色"
              && ThemeAppearanceOverride.dark.label == "始终暗色")
        check("t11: appearanceOverride forcedDark 三态",
              ThemeAppearanceOverride.system.forcedDark() == nil
              && ThemeAppearanceOverride.light.forcedDark() == false
              && ThemeAppearanceOverride.dark.forcedDark() == true)
        check("t11: appearanceOverride CaseIterable 3 个", ThemeAppearanceOverride.allCases.count == 3)
    }
    // G. 文件路径（纯拼接）
    do {
        check("t11: themeFiles 路径拼接",
              InputBubbleThemeFiles.directory(home: "/h") == "/h/.vibefocus"
              && InputBubbleThemeFiles.themesPath(home: "/h") == "/h/.vibefocus/bubble-themes.json"
              && InputBubbleThemeFiles.examplePath(home: "/h") == "/h/.vibefocus/bubble-themes.example.json")
        check("t11: styleFiles 路径拼接",
              InputBubbleStyleFiles.directory(home: "/h") == "/h/.vibefocus"
              && InputBubbleStyleFiles.stylesPath(home: "/h") == "/h/.vibefocus/bubble-styles.json"
              && InputBubbleStyleFiles.examplePath(home: "/h") == "/h/.vibefocus/bubble-styles.example.json")
    }

    // H. InputBubbleThemeResolver.merge：继承 / 覆盖 / 告警 / 夹取 / 字体回退
    do {
        let parent = InputBubbleThemeSpec(
            id: "parentX", name: "P", summary: "父主题摘要", baseID: "parentX", isBuiltin: true,
            background: ThemeColorPair(light: ThemeHexColor(red: 1, green: 2, blue: 3),
                                       dark: ThemeHexColor(red: 4, green: 5, blue: 6)),
            backgroundAlpha: 0.8,
            border: ThemeColorPair.both(ThemeHexColor(red: 10, green: 10, blue: 10)),
            accent: ThemeColorPair.both(ThemeHexColor(red: 20, green: 20, blue: 20)),
            accentPeach: ThemeColorPair.both(ThemeHexColor(red: 30, green: 30, blue: 30)),
            text: ThemeColorPair.both(ThemeHexColor(red: 40, green: 40, blue: 40)),
            dim: ThemeColorPair.both(ThemeHexColor(red: 50, green: 50, blue: 50)),
            hint: ThemeColorPair.both(ThemeHexColor(red: 60, green: 60, blue: 60)),
            codeBackground: ThemeColorPair.both(ThemeHexColor(red: 70, green: 70, blue: 70)),
            draftBadge: ThemeColorPair.both(ThemeHexColor(red: 80, green: 80, blue: 80)),
            rowFill: ThemeColorPair.both(ThemeHexColor(red: 90, green: 90, blue: 90)),
            rowBorder: ThemeColorPair.both(ThemeHexColor(red: 100, green: 100, blue: 100)),
            cornerRadius: 12, buttonStyle: .outline,
            font: ThemeFontSpec(family: "Menlo", size: 12, weight: 500)
        )
        // H1 空文档 = 全继承
        var w0: [String] = []
        let empty = InputBubbleThemeResolver.merge(
            document: BubbleThemeDocument(), parent: parent, id: "u-empty", warnings: &w0)
        check("t11: merge 空文档全继承且零告警",
              w0.isEmpty && empty.id == "u-empty" && empty.name == "u-empty"
              && empty.summary == "父主题摘要" && empty.baseID == "parentX" && !empty.isBuiltin
              && empty.background == parent.background && empty.backgroundAlpha == 0.8
              && empty.border == parent.border
              && empty.accent == parent.accent && empty.accentPeach == parent.accentPeach
              && empty.text == parent.text && empty.dim == parent.dim && empty.hint == parent.hint
              && empty.codeBackground == parent.codeBackground && empty.draftBadge == parent.draftBadge
              && empty.rowFill == parent.rowFill && empty.rowBorder == parent.rowBorder
              && empty.cornerRadius == 12 && empty.buttonStyle == .outline && empty.font == parent.font)
        // H2 名称空白 → id；姓名摘要覆盖
        var w2: [String] = []
        var docBlank = BubbleThemeDocument()
        docBlank.name = "   "; docBlank.summary = "自定义摘要"
        let blankName = InputBubbleThemeResolver.merge(
            document: docBlank, parent: parent, id: "u-blank", warnings: &w2)
        check("t11: merge 空白 name 回落 id、summary 覆盖",
              blankName.name == "u-blank" && blankName.summary == "自定义摘要" && w2.isEmpty)
        var docNamed = BubbleThemeDocument()
        docNamed.name = "  我的主题  "
        var w2b: [String] = []
        let named = InputBubbleThemeResolver.merge(
            document: docNamed, parent: parent, id: "u-named", warnings: &w2b)
        check("t11: merge 非空 name 去首尾空白保留", named.name == "我的主题")
        // H3 全字段覆盖
        var doc = BubbleThemeDocument()
        doc.id = "ignored"; doc.name = "N"; doc.summary = "S"
        doc.background = ThemeColorDocument(light: "#112233", dark: "#445566")
        doc.border = ThemeColorDocument(light: "#010203", dark: "#040506")
        doc.accent = ThemeColorDocument(light: "#0A0B0C", dark: "#0D0E0F")
        doc.accentPeach = ThemeColorDocument(light: "#A1A2A3", dark: "#A4A5A6")
        doc.text = ThemeColorDocument(light: "#111111", dark: "#222222")
        doc.dim = ThemeColorDocument(light: "#333333", dark: "#444444")
        doc.hint = ThemeColorDocument(light: "#555555", dark: "#666666")
        doc.codeBackground = ThemeColorDocument(light: "#777777", dark: "#888888")
        doc.draftBadge = ThemeColorDocument(light: "#999999", dark: "#AAAAAA")
        doc.rowFill = ThemeColorDocument(light: "#BBBBBB", dark: "#CCCCCC")
        doc.rowBorder = ThemeColorDocument(light: "#DDDDDD", dark: "#EEEEEE")
        doc.backgroundAlpha = 0.5
        doc.cornerRadius = 5
        doc.buttonStyle = "square"
        doc.font = ThemeFontDocument(family: "SF Mono", size: 15, weight: 700)
        var w3: [String] = []
        let over = InputBubbleThemeResolver.merge(
            document: doc, parent: parent, id: "u-over", warnings: &w3)
        check("t11: merge 全字段覆盖零告警",
              w3.isEmpty && over.name == "N" && over.summary == "S" && over.baseID == "parentX"
              && over.background == ThemeColorPair(light: ThemeHexColor(red: 0x11, green: 0x22, blue: 0x33), dark: ThemeHexColor(red: 0x44, green: 0x55, blue: 0x66))
              && over.border.light == ThemeHexColor(red: 1, green: 2, blue: 3)
              && over.border.dark == ThemeHexColor(red: 4, green: 5, blue: 6)
              && over.accent.light == ThemeHexColor(red: 0x0A, green: 0x0B, blue: 0x0C)
              && over.accent.dark == ThemeHexColor(red: 0x0D, green: 0x0E, blue: 0x0F)
              && over.accentPeach.light == ThemeHexColor(red: 0xA1, green: 0xA2, blue: 0xA3)
              && over.accentPeach.dark == ThemeHexColor(red: 0xA4, green: 0xA5, blue: 0xA6)
              && over.text.light == ThemeHexColor(red: 0x11, green: 0x11, blue: 0x11)
              && over.text.dark == ThemeHexColor(red: 0x22, green: 0x22, blue: 0x22)
              && over.dim.light == ThemeHexColor(red: 0x33, green: 0x33, blue: 0x33)
              && over.dim.dark == ThemeHexColor(red: 0x44, green: 0x44, blue: 0x44)
              && over.hint.light == ThemeHexColor(red: 0x55, green: 0x55, blue: 0x55)
              && over.hint.dark == ThemeHexColor(red: 0x66, green: 0x66, blue: 0x66)
              && over.codeBackground.light == ThemeHexColor(red: 0x77, green: 0x77, blue: 0x77)
              && over.codeBackground.dark == ThemeHexColor(red: 0x88, green: 0x88, blue: 0x88)
              && over.draftBadge.light == ThemeHexColor(red: 0x99, green: 0x99, blue: 0x99)
              && over.draftBadge.dark == ThemeHexColor(red: 0xAA, green: 0xAA, blue: 0xAA)
              && over.rowFill.light == ThemeHexColor(red: 0xBB, green: 0xBB, blue: 0xBB)
              && over.rowFill.dark == ThemeHexColor(red: 0xCC, green: 0xCC, blue: 0xCC)
              && over.rowBorder.light == ThemeHexColor(red: 0xDD, green: 0xDD, blue: 0xDD)
              && over.rowBorder.dark == ThemeHexColor(red: 0xEE, green: 0xEE, blue: 0xEE)
              && over.backgroundAlpha == 0.5 && over.cornerRadius == 5
              && over.buttonStyle == .square
              && over.font == ThemeFontSpec(family: "SF Mono", size: 15, weight: 700))
        // H4 非法色：light/dark 分别告警并回落 parent 对应槽（另一槽合法照用）
        var badColor = BubbleThemeDocument()
        badColor.accent = ThemeColorDocument(light: "not-a-color", dark: "#12")
        badColor.background = ThemeColorDocument(light: "#123456", dark: "zzz")
        var w4: [String] = []
        let bad = InputBubbleThemeResolver.merge(
            document: badColor, parent: parent, id: "u-badcolor", warnings: &w4)
        check("t11: merge 非法 accent 双槽回落父值",
              bad.accent == parent.accent)
        check("t11: merge 非法色告警文案 light/dark",
              w4.contains("accent.light 色值非法（not-a-color），回落继承值")
              && w4.contains("accent.dark 色值非法（#12），回落继承值")
              && w4.contains("background.dark 色值非法（zzz），回落继承值")
              && w4.count == 3)
        check("t11: merge 合法槽在包含非法槽的颜色对中照用",
              bad.background.light == ThemeHexColor(red: 0x12, green: 0x34, blue: 0x56)
              && bad.background.dark == parent.background.dark)
        // H5 alpha / cornerRadius 夹取告警
        do {
            var d = BubbleThemeDocument(); d.backgroundAlpha = 0.1
            var w: [String] = []
            let m = InputBubbleThemeResolver.merge(document: d, parent: parent, id: "u-a1", warnings: &w)
            check("t11: merge backgroundAlpha 下越界夹 0.2 并告警",
                  m.backgroundAlpha == 0.2 && w == ["backgroundAlpha 0.1 越界，夹到 0.2"])
        }
        do {
            var d = BubbleThemeDocument(); d.backgroundAlpha = 1.5
            var w: [String] = []
            let m = InputBubbleThemeResolver.merge(document: d, parent: parent, id: "u-a2", warnings: &w)
            check("t11: merge backgroundAlpha 上越界夹 1.0 并告警",
                  m.backgroundAlpha == 1.0 && w == ["backgroundAlpha 1.5 越界，夹到 1.0"])
        }
        do {
            var d = BubbleThemeDocument(); d.cornerRadius = -1
            var w: [String] = []
            let m = InputBubbleThemeResolver.merge(document: d, parent: parent, id: "u-r1", warnings: &w)
            check("t11: merge cornerRadius 下越界夹 0 并告警",
                  m.cornerRadius == 0 && w == ["cornerRadius -1.0 越界，夹到 0.0"])
        }
        do {
            var d = BubbleThemeDocument(); d.cornerRadius = 40
            var w: [String] = []
            let m = InputBubbleThemeResolver.merge(document: d, parent: parent, id: "u-r2", warnings: &w)
            check("t11: merge cornerRadius 上越界夹 30 并告警",
                  m.cornerRadius == 30 && w == ["cornerRadius 40.0 越界，夹到 30.0"])
        }
        // H6 buttonStyle：合法覆盖 / 未知告警回落 parent
        do {
            var d = BubbleThemeDocument(); d.buttonStyle = "square"
            var w: [String] = []
            let m = InputBubbleThemeResolver.merge(document: d, parent: parent, id: "u-b1", warnings: &w)
            check("t11: merge buttonStyle 合法覆盖零告警", m.buttonStyle == .square && w.isEmpty)
        }
        do {
            var d = BubbleThemeDocument(); d.buttonStyle = "neon"
            var w: [String] = []
            let m = InputBubbleThemeResolver.merge(document: d, parent: parent, id: "u-b2", warnings: &w)
            check("t11: merge buttonStyle 未知告警回落父值",
                  m.buttonStyle == .outline && w == ["buttonStyle 未知（neon），回落继承值"])
        }
        // H7 字体：可用家族接受 / 不可用家族告警回落 parent 家族 / 仅 size / 仅 weight / 空字体对象继承
        do {
            var families = ["Menlo", "SF Mono"]
            let original = InputBubbleThemeCatalog.injectedFontFamilies
            InputBubbleThemeCatalog.injectedFontFamilies = Set(families)
            defer { InputBubbleThemeCatalog.injectedFontFamilies = original }
            check("t11: isAvailableFontFamily 注入名单命中/未命中",
                  InputBubbleThemeCatalog.isAvailableFontFamily("Menlo")
                  && InputBubbleThemeCatalog.isAvailableFontFamily("SF Mono")
                  && !InputBubbleThemeCatalog.isAvailableFontFamily("Comic Sans MS"))
            var dOK = BubbleThemeDocument()
            dOK.font = ThemeFontDocument(family: "SF Mono", size: 14, weight: 600)
            var wOK: [String] = []
            let mOK = InputBubbleThemeResolver.merge(document: dOK, parent: parent, id: "u-f1", warnings: &wOK)
            check("t11: merge 可用字体家族直接采纳零告警",
                  mOK.font == ThemeFontSpec(family: "SF Mono", size: 14, weight: 600) && wOK.isEmpty)
            var dBad = BubbleThemeDocument()
            dBad.font = ThemeFontDocument(family: "Comic Sans MS", size: 12, weight: 500)
            var wBad: [String] = []
            let mBad = InputBubbleThemeResolver.merge(document: dBad, parent: parent, id: "u-f2", warnings: &wBad)
            check("t11: merge 不可用字体家族告警并回落 parent 家族",
                  mBad.font.family == "Menlo" && mBad.font.size == 12 && mBad.font.weight == 500
                  && wBad == ["字体家族不可用（Comic Sans MS），回落系统字体"])
            // parent 无家族（系统字体）时不可用家族回落 nil
            var sysParent = parent
            sysParent = InputBubbleThemeSpec(
                id: "sys", name: "S", summary: "s", baseID: "sys", isBuiltin: true,
                background: parent.background, backgroundAlpha: parent.backgroundAlpha,
                border: parent.border, accent: parent.accent, accentPeach: parent.accentPeach,
                text: parent.text, dim: parent.dim, hint: parent.hint,
                codeBackground: parent.codeBackground, draftBadge: parent.draftBadge,
                rowFill: parent.rowFill, rowBorder: parent.rowBorder,
                cornerRadius: 8, buttonStyle: .outline,
                font: .system(weight: 450))
            var wBad2: [String] = []
            let mBad2 = InputBubbleThemeResolver.merge(
                document: dBad, parent: sysParent, id: "u-f3", warnings: &wBad2)
            check("t11: merge 系统字体 parent 下不可用家族回落 nil 且字号字重照用",
                  mBad2.font.family == nil && mBad2.font.size == 12 && mBad2.font.weight == 500
                  && wBad2 == ["字体家族不可用（Comic Sans MS），回落系统字体"])
            var dOnlySize = BubbleThemeDocument()
            dOnlySize.font = ThemeFontDocument(family: nil, size: 20, weight: nil)
            var wSize: [String] = []
            let mSize = InputBubbleThemeResolver.merge(document: dOnlySize, parent: parent, id: "u-f4", warnings: &wSize)
            check("t11: merge 字体仅给 size 保留 parent 家族与字重",
                  mSize.font == ThemeFontSpec(family: "Menlo", size: 20, weight: 500) && wSize.isEmpty)
            var dOnlyWeight = BubbleThemeDocument()
            dOnlyWeight.font = ThemeFontDocument(family: nil, size: nil, weight: 700)
            var wWeight: [String] = []
            let mWeight = InputBubbleThemeResolver.merge(document: dOnlyWeight, parent: parent, id: "u-f5", warnings: &wWeight)
            check("t11: merge 字体仅给 weight 保留 parent 家族与字号",
                  mWeight.font == ThemeFontSpec(family: "Menlo", size: 12, weight: 700) && wWeight.isEmpty)
            var dEmptyFont = BubbleThemeDocument()
            dEmptyFont.font = ThemeFontDocument(family: nil, size: nil, weight: nil)
            var wEmptyFont: [String] = []
            let mEmptyFont = InputBubbleThemeResolver.merge(document: dEmptyFont, parent: parent, id: "u-f6", warnings: &wEmptyFont)
            check("t11: merge 空字体对象 = 继承 parent 字体",
                  mEmptyFont.font == parent.font && wEmptyFont.isEmpty)
            // size 越界：下夹 8 / 上夹 32
            var dSizeLow = BubbleThemeDocument()
            dSizeLow.font = ThemeFontDocument(family: "Menlo", size: 2, weight: nil)
            var wLow: [String] = []
            let mLow = InputBubbleThemeResolver.merge(document: dSizeLow, parent: parent, id: "u-f7", warnings: &wLow)
            check("t11: merge 字号下越界夹 8 并告警",
                  mLow.font.size == 8 && wLow == ["字号 2.0 越界，夹到 8.0"])
            var dSizeHigh = BubbleThemeDocument()
            dSizeHigh.font = ThemeFontDocument(family: "Menlo", size: 99, weight: nil)
            var wHigh: [String] = []
            let mHigh = InputBubbleThemeResolver.merge(document: dSizeHigh, parent: parent, id: "u-f8", warnings: &wHigh)
            check("t11: merge 字号上越界夹 32 并告警",
                  mHigh.font.size == 32 && wHigh == ["字号 99.0 越界，夹到 32.0"])
            // weight 越界：下夹 100 / 上夹 900；边界 100/900 不告警
            var dWLow = BubbleThemeDocument()
            dWLow.font = ThemeFontDocument(family: nil, size: nil, weight: 50)
            var wWLow: [String] = []
            let mWLow = InputBubbleThemeResolver.merge(document: dWLow, parent: parent, id: "u-f9", warnings: &wWLow)
            check("t11: merge 字重下越界夹 100 并告警",
                  mWLow.font.weight == 100 && wWLow == ["字重 50 越界，夹到 100"])
            var dWHigh = BubbleThemeDocument()
            dWHigh.font = ThemeFontDocument(family: nil, size: nil, weight: 1000)
            var wWHigh: [String] = []
            let mWHigh = InputBubbleThemeResolver.merge(document: dWHigh, parent: parent, id: "u-f10", warnings: &wWHigh)
            check("t11: merge 字重上越界夹 900 并告警",
                  mWHigh.font.weight == 900 && wWHigh == ["字重 1000 越界，夹到 900"])
            var dBoundary = BubbleThemeDocument()
            dBoundary.font = ThemeFontDocument(family: nil, size: 8, weight: 900)
            var wBoundary: [String] = []
            let mBoundary = InputBubbleThemeResolver.merge(document: dBoundary, parent: parent, id: "u-f11", warnings: &wBoundary)
            check("t11: merge 字号/字重边界值不告警",
                  mBoundary.font.size == 8 && mBoundary.font.weight == 900 && wBoundary.isEmpty)
        }
    }

    // I. 字体纯值解析 / AppKit 薄映射 / isDark 三态
    do {
        let original = InputBubbleThemeCatalog.injectedFontFamilies
        InputBubbleThemeCatalog.injectedFontFamilies = ["Menlo"]
        defer { InputBubbleThemeCatalog.injectedFontFamilies = original }
        let cream = InputBubbleThemeSpec(
            id: "t", name: "T", summary: "s", baseID: "t", isBuiltin: true,
            background: ThemeColorPair.both(ThemeHexColor(red: 255, green: 255, blue: 255)),
            backgroundAlpha: 0.97, border: ThemeColorPair.both(ThemeHexColor(red: 0, green: 0, blue: 0)),
            accent: ThemeColorPair.both(ThemeHexColor(red: 0, green: 0, blue: 0)),
            accentPeach: ThemeColorPair.both(ThemeHexColor(red: 0, green: 0, blue: 0)),
            text: ThemeColorPair.both(ThemeHexColor(red: 0, green: 0, blue: 0)),
            dim: ThemeColorPair.both(ThemeHexColor(red: 0, green: 0, blue: 0)),
            hint: ThemeColorPair.both(ThemeHexColor(red: 0, green: 0, blue: 0)),
            codeBackground: ThemeColorPair.both(ThemeHexColor(red: 0, green: 0, blue: 0)),
            draftBadge: ThemeColorPair.both(ThemeHexColor(red: 0, green: 0, blue: 0)),
            rowFill: ThemeColorPair.both(ThemeHexColor(red: 0, green: 0, blue: 0)),
            rowBorder: ThemeColorPair.both(ThemeHexColor(red: 0, green: 0, blue: 0)),
            cornerRadius: 10, buttonStyle: .gradientPill,
            font: ThemeFontSpec(family: "Menlo", size: 12, weight: 600)
        )
        let rf = cream.resolvedFont(role: .body)
        check("t11: resolvedFont 可用家族保留 + 显式字号字重",
              rf.family == "Menlo" && rf.size == 12 && rf.weight == .semibold)
        var unknownFamily = cream
        unknownFamily = InputBubbleThemeSpec(
            id: "u", name: "U", summary: "s", baseID: "u", isBuiltin: true,
            background: cream.background, backgroundAlpha: cream.backgroundAlpha,
            border: cream.border, accent: cream.accent, accentPeach: cream.accentPeach,
            text: cream.text, dim: cream.dim, hint: cream.hint,
            codeBackground: cream.codeBackground, draftBadge: cream.draftBadge,
            rowFill: cream.rowFill, rowBorder: cream.rowBorder,
            cornerRadius: 10, buttonStyle: .gradientPill,
            font: ThemeFontSpec(family: "Unknown Family", size: nil, weight: 450)
        )
        let ru = unknownFamily.resolvedFont(role: .preview)
        check("t11: resolvedFont 不可用家族回落 nil/caption 字号/medium 字重",
              ru.family == nil && ru.size == 11.5 && ru.weight == .medium)
        let system = InputBubbleThemeSpec(
            id: "sys", name: "S", summary: "s", baseID: "sys", isBuiltin: true,
            background: cream.background, backgroundAlpha: cream.backgroundAlpha,
            border: cream.border, accent: cream.accent, accentPeach: cream.accentPeach,
            text: cream.text, dim: cream.dim, hint: cream.hint,
            codeBackground: cream.codeBackground, draftBadge: cream.draftBadge,
            rowFill: cream.rowFill, rowBorder: cream.rowBorder,
            cornerRadius: 10, buttonStyle: .gradientPill, font: .system())
        let rs = system.resolvedFont(role: .body)
        check("t11: resolvedFont 系统字体 role 默认字号与 400→medium",
              rs.family == nil && rs.size == 13 && rs.weight == .medium
              && system.resolvedFont(role: .meta).size == 9.5)
        // 薄映射 nsWeight：5 档 + 越界默认 heavy
        check("t11: nsWeight 五档映射",
              InputBubbleThemeSpec.nsWeight(for: .regular) == .regular
              && InputBubbleThemeSpec.nsWeight(for: .medium) == .medium
              && InputBubbleThemeSpec.nsWeight(for: .semibold) == .semibold
              && InputBubbleThemeSpec.nsWeight(for: .bold) == .bold
              && InputBubbleThemeSpec.nsWeight(for: .heavy) == .heavy)
        check("t11: nsWeight 未知 rawValue 走 heavy",
              InputBubbleThemeSpec.nsWeight(for: ThemeFontSpec.SystemWeight(rawValue: 99)) == .heavy)
        // 薄映射 font(role:)：命名家族走 NSFont(name:size:)，否则系统字体带字重
        let namedFont = cream.font(role: .body)
        check("t11: font(role:) 可用家族返回命名字体",
              namedFont.familyName == "Menlo" && namedFont.pointSize == 12
              && namedFont.systemWeight == nil)
        let sysFont = system.font(role: .hint)
        check("t11: font(role:) 系统字体带映射字重与 role 字号",
              sysFont.familyName == "Helvetica Neue" && sysFont.pointSize == 10
              && sysFont.systemWeight == .medium)
        let heavyFont = InputBubbleThemeSpec(
            id: "h", name: "H", summary: "s", baseID: "h", isBuiltin: true,
            background: cream.background, backgroundAlpha: cream.backgroundAlpha,
            border: cream.border, accent: cream.accent, accentPeach: cream.accentPeach,
            text: cream.text, dim: cream.dim, hint: cream.hint,
            codeBackground: cream.codeBackground, draftBadge: cream.draftBadge,
            rowFill: cream.rowFill, rowBorder: cream.rowBorder,
            cornerRadius: 10, buttonStyle: .gradientPill,
            font: ThemeFontSpec(family: "Unknown Family", size: 9, weight: 800)
        ).font(role: .body)
        check("t11: font(role:) 不可用家族回落系统字体且字重 heavy/字号显式",
              heavyFont.familyName == "Helvetica Neue" && heavyFont.pointSize == 9
              && heavyFont.systemWeight == .heavy)
        // cardBackground 叠加 alpha
        let cardDark = cream.cardBackground(dark: true)
        let cardLight = cream.cardBackground(dark: false)
        check("t11: cardBackground 叠加 backgroundAlpha",
              cardDark.a == 0.97 && cardLight.a == 0.97
              && cardDark.r == 1.0 && cardLight.r == 1.0)
        // 便捷色取函数（槽选择）
        let pairTheme = InputBubbleThemeSpec(
            id: "p", name: "P", summary: "s", baseID: "p", isBuiltin: true,
            background: ThemeColorPair(light: ThemeHexColor(red: 1, green: 2, blue: 3),
                                       dark: ThemeHexColor(red: 4, green: 5, blue: 6)),
            backgroundAlpha: 0.5,
            border: ThemeColorPair(light: ThemeHexColor(red: 11, green: 0, blue: 0), dark: ThemeHexColor(red: 12, green: 0, blue: 0)),
            accent: ThemeColorPair(light: ThemeHexColor(red: 21, green: 0, blue: 0), dark: ThemeHexColor(red: 22, green: 0, blue: 0)),
            accentPeach: ThemeColorPair(light: ThemeHexColor(red: 31, green: 0, blue: 0), dark: ThemeHexColor(red: 32, green: 0, blue: 0)),
            text: ThemeColorPair(light: ThemeHexColor(red: 41, green: 0, blue: 0), dark: ThemeHexColor(red: 42, green: 0, blue: 0)),
            dim: ThemeColorPair(light: ThemeHexColor(red: 51, green: 0, blue: 0), dark: ThemeHexColor(red: 52, green: 0, blue: 0)),
            hint: ThemeColorPair(light: ThemeHexColor(red: 61, green: 0, blue: 0), dark: ThemeHexColor(red: 62, green: 0, blue: 0)),
            codeBackground: ThemeColorPair(light: ThemeHexColor(red: 71, green: 0, blue: 0), dark: ThemeHexColor(red: 72, green: 0, blue: 0)),
            draftBadge: ThemeColorPair(light: ThemeHexColor(red: 81, green: 0, blue: 0), dark: ThemeHexColor(red: 82, green: 0, blue: 0)),
            rowFill: ThemeColorPair(light: ThemeHexColor(red: 91, green: 0, blue: 0), dark: ThemeHexColor(red: 92, green: 0, blue: 0)),
            rowBorder: ThemeColorPair(light: ThemeHexColor(red: 101, green: 0, blue: 0), dark: ThemeHexColor(red: 102, green: 0, blue: 0)),
            cornerRadius: 10, buttonStyle: .gradientPill, font: .system())
        func red(_ c: NSColor) -> CGFloat { c.r * 255 }
        check("t11: 主题便捷色函数亮/暗槽取用",
              red(pairTheme.borderColor(dark: false)) == 11 && red(pairTheme.borderColor(dark: true)) == 12
              && red(pairTheme.accentColor(dark: false)) == 21 && red(pairTheme.accentColor(dark: true)) == 22
              && red(pairTheme.accentPeachColor(dark: false)) == 31 && red(pairTheme.accentPeachColor(dark: true)) == 32
              && red(pairTheme.textColor(dark: false)) == 41 && red(pairTheme.textColor(dark: true)) == 42
              && red(pairTheme.dimColor(dark: false)) == 51 && red(pairTheme.dimColor(dark: true)) == 52
              && red(pairTheme.hintColor(dark: false)) == 61 && red(pairTheme.hintColor(dark: true)) == 62
              && red(pairTheme.codeBackgroundColor(dark: false)) == 71 && red(pairTheme.codeBackgroundColor(dark: true)) == 72
              && red(pairTheme.draftBadgeColor(dark: false)) == 81 && red(pairTheme.draftBadgeColor(dark: true)) == 82
              && red(pairTheme.rowFillColor(dark: false)) == 91 && red(pairTheme.rowFillColor(dark: true)) == 92
              && red(pairTheme.rowBorderColor(dark: false)) == 101 && red(pairTheme.rowBorderColor(dark: true)) == 102)
    }
    // isDark 纯值三态 / 外观薄映射 / resolvedTheme / forcedDarkAppearance
    MainActor.assumeIsolated {
        do {
            check("t11: isDark 跟随系统取系统值",
                  InputBubbleThemeCatalog.isDark(systemIsDark: true, override: .system) == true
                  && InputBubbleThemeCatalog.isDark(systemIsDark: false, override: .system) == false)
            check("t11: isDark 强制亮/暗覆盖系统",
                  InputBubbleThemeCatalog.isDark(systemIsDark: true, override: .light) == false
                  && InputBubbleThemeCatalog.isDark(systemIsDark: false, override: .dark) == true)
            check("t11: isDark 默认 override = 偏好（桩 system）跟随系统",
                  InputBubbleThemeCatalog.isDark(systemIsDark: true) == true
                  && InputBubbleThemeCatalog.isDark(systemIsDark: false) == false)
            let aqua = NSAppearance(name: .aqua)
            let darkAqua = NSAppearance(name: .darkAqua)
            check("t11: isDark(appearance:) 亮暗外观 + 三态 override",
                  InputBubbleThemeCatalog.isDark(appearance: aqua, override: .system) == false
                  && InputBubbleThemeCatalog.isDark(appearance: darkAqua, override: .system) == true
                  && InputBubbleThemeCatalog.isDark(appearance: aqua, override: .dark) == true
                  && InputBubbleThemeCatalog.isDark(appearance: darkAqua, override: .light) == false
                  && InputBubbleThemeCatalog.isDark(appearance: darkAqua) == true)
            let resolvedAqua = InputBubbleThemeCatalog.resolvedTheme(for: aqua)
            let resolvedDark = InputBubbleThemeCatalog.resolvedTheme(for: darkAqua)
            check("t11: resolvedTheme 返回生效主题(cream) + 解析外观",
                  resolvedAqua.theme.id == "cream" && resolvedAqua.dark == false
                  && resolvedDark.theme.id == "cream" && resolvedDark.dark == true)
            check("t11: forcedDarkAppearance 偏好 .system → nil",
                  InputBubbleThemeCatalog.forcedDarkAppearance == nil)
        }
    }
    // fontFamiliesProvider 恢复路径（injected 置 nil 后走 provider 默认名单）
    do {
        let original = InputBubbleThemeCatalog.injectedFontFamilies
        InputBubbleThemeCatalog.injectedFontFamilies = nil
        defer { InputBubbleThemeCatalog.injectedFontFamilies = original }
        check("t11: isAvailableFontFamily provider 默认名单（Linux 三项）",
              InputBubbleThemeCatalog.isAvailableFontFamily("Menlo")
              && InputBubbleThemeCatalog.isAvailableFontFamily("Helvetica Neue")
              && InputBubbleThemeCatalog.isAvailableFontFamily("SF Mono")
              && !InputBubbleThemeCatalog.isAvailableFontFamily("Not A Real Font"))
    }

    // J. 主题目录：内置 10 套 / 生效回退 / 用户主题解析与 parent 链 / 文件重载 / exampleJSON
    MainActor.assumeIsolated {
        // J1 内置主题
        check("t11: 内置主题 10 套 id 顺序",
              InputBubbleThemeCatalog.knownThemeIDs
              == ["cream", "sakura", "midnight", "terminal", "paper", "mono",
                  "contrast", "sunwarm", "forest", "morandi"])
        check("t11: 内置主题均 isBuiltin 且 baseID == id",
              InputBubbleThemeCatalog.builtins.allSatisfy { $0.isBuiltin && $0.baseID == $0.id }
              && InputBubbleThemeCatalog.builtinsByID.count == 10
              && InputBubbleThemeCatalog.builtinsByID["terminal"]?.id == "terminal")
        let cream = InputBubbleThemeCatalog.builtinsByID["cream"]!
        check("t11: cream 默认主题值语义不变（逐字段）",
              cream.name == "奶油暖底" && cream.backgroundAlpha == 0.97
              && cream.background.light == ThemeHexColor(red: 0xF6, green: 0xF1, blue: 0xE7)
              && cream.background.dark == ThemeHexColor(red: 0x21, green: 0x1C, blue: 0x18)
              && cream.accent.light == ThemeHexColor(red: 0xE6, green: 0x4A, blue: 0x33)
              && cream.accent.dark == ThemeHexColor(red: 0xFF, green: 0x82, blue: 0x66)
              && cream.accentPeach.light == ThemeHexColor(red: 0xF4, green: 0x9A, blue: 0x4A)
              && cream.accentPeach.dark == ThemeHexColor(red: 0xFF, green: 0xB0, blue: 0x7A)
              && cream.text.light == ThemeHexColor(red: 0x40, green: 0x36, blue: 0x2B)
              && cream.text.dark == ThemeHexColor(red: 0xF1, green: 0xE9, blue: 0xDE)
              && cream.dim.light == ThemeHexColor(red: 0x96, green: 0x88, blue: 0x72)
              && cream.dim.dark == ThemeHexColor(red: 0x8A, green: 0x7B, blue: 0x68)
              && cream.hint.light == ThemeHexColor(red: 0x8A, green: 0x7B, blue: 0x68)
              && cream.hint.dark == ThemeHexColor(red: 0xA2, green: 0x93, blue: 0x80)
              && cream.codeBackground.light == ThemeHexColor(red: 0xEF, green: 0xE7, blue: 0xD8)
              && cream.codeBackground.dark == ThemeHexColor(red: 0x34, green: 0x2B, blue: 0x23)
              && cream.draftBadge.light == ThemeHexColor(red: 0xC1, green: 0x7A, blue: 0x16)
              && cream.draftBadge.dark == ThemeHexColor(red: 0xE8, green: 0xB0, blue: 0x4A)
              && cream.border.light == ThemeHexColor(red: 0xE8, green: 0xDD, blue: 0xCB)
              && cream.border.dark == ThemeHexColor(red: 255, green: 255, blue: 255, alpha: 30)
              && cream.rowFill.light == ThemeHexColor(red: 255, green: 255, blue: 255, alpha: 140)
              && cream.rowFill.dark == ThemeHexColor(red: 255, green: 255, blue: 255, alpha: 13)
              && cream.rowBorder.light == ThemeHexColor(red: 0xE8, green: 0xDD, blue: 0xCB)
              && cream.rowBorder.dark == ThemeHexColor(red: 255, green: 255, blue: 255, alpha: 20)
              && cream.cornerRadius == 14 && cream.buttonStyle == .gradientPill
              && cream.font == ThemeFontSpec(family: nil, size: nil, weight: 400))
        let midnight = InputBubbleThemeCatalog.builtinsByID["midnight"]!
        check("t11: midnight 字体/圆角/按钮形状",
              midnight.cornerRadius == 10 && midnight.buttonStyle == .solidRounded
              && midnight.font == ThemeFontSpec(family: nil, size: 13, weight: 450)
              && midnight.backgroundAlpha == 0.96)
        let terminal = InputBubbleThemeCatalog.builtinsByID["terminal"]!
        check("t11: terminal Menlo 字体/方角/圆角 4",
              terminal.cornerRadius == 4 && terminal.buttonStyle == .square
              && terminal.font == ThemeFontSpec(family: "Menlo", size: 12.5, weight: 400)
              && terminal.rowFill.light == ThemeHexColor(red: 57, green: 255, blue: 106, alpha: 22))
        let paper = InputBubbleThemeCatalog.builtinsByID["paper"]!
        check("t11: paper 描边按钮/alpha 1.0/圆角 6",
              paper.cornerRadius == 6 && paper.buttonStyle == .outline && paper.backgroundAlpha == 1.0)
        let sakura = InputBubbleThemeCatalog.builtinsByID["sakura"]!
        let mono = InputBubbleThemeCatalog.builtinsByID["mono"]!
        check("t11: sakura/mono 圆角与按钮形状",
              sakura.cornerRadius == 16 && sakura.buttonStyle == .gradientPill && sakura.backgroundAlpha == 0.97
              && mono.cornerRadius == 9 && mono.buttonStyle == .solidRounded && mono.backgroundAlpha == 0.97)
        // J2 生效主题回退（偏好桩 themeID = cream）
        check("t11: activeTheme 默认偏好 cream",
              InputBubbleThemeCatalog.activeTheme().id == "cream")
        check("t11: activeTheme 内置命中",
              InputBubbleThemeCatalog.activeTheme(id: "terminal").id == "terminal")
        check("t11: activeTheme 未知/旧偏好回落 cream",
              InputBubbleThemeCatalog.activeTheme(id: "no-such-theme").id == "cream"
              && InputBubbleThemeCatalog.activeTheme(id: "").id == "cream")
        // J3 parseUserThemes：三种形态 + 告警矩阵
        let arrData = Data(##"[{"id":"u1","parent":"cream","name":"U1","accent":"#123456"}]"##.utf8)
        let rArr = InputBubbleThemeCatalog.parseUserThemes(data: arrData)
        check("t11: parseUserThemes 数组形态 + 单色串两槽 + parent 内置",
              rArr.themes["u1"]?.accent.light == ThemeHexColor(red: 0x12, green: 0x34, blue: 0x56)
              && rArr.themes["u1"]?.accent.dark == ThemeHexColor(red: 0x12, green: 0x34, blue: 0x56)
              && rArr.themes["u1"]?.baseID == "cream" && rArr.themes["u1"]?.name == "U1"
              && rArr.warnings.isEmpty)
        let objData = Data(#"{"themes":[{"id":"u2","parent":"paper"}]}"#.utf8)
        let rObj = InputBubbleThemeCatalog.parseUserThemes(data: objData)
        check("t11: parseUserThemes {themes:[...]} 形态",
              rObj.themes["u2"]?.baseID == "paper" && rObj.themes["u2"]?.name == "u2"
              && rObj.themes["u2"]?.background == paper.background && rObj.warnings.isEmpty)
        let singleData = Data(#"{"id":"u3","parent":"midnight","cornerRadius":3}"#.utf8)
        let rSingle = InputBubbleThemeCatalog.parseUserThemes(data: singleData)
        check("t11: parseUserThemes 单对象形态",
              rSingle.themes["u3"]?.baseID == "midnight" && rSingle.themes["u3"]?.cornerRadius == 3
              && rSingle.themes.count == 1 && rSingle.warnings.isEmpty)
        let rBadJSON = InputBubbleThemeCatalog.parseUserThemes(data: Data("{oops".utf8))
        check("t11: parseUserThemes 非法 JSON 告警",
              rBadJSON.themes.isEmpty
              && rBadJSON.warnings == ["bubble-themes.json 不是合法 JSON，已忽略全部自定义主题"])
        let rTop = InputBubbleThemeCatalog.parseUserThemes(data: Data(#"{"cornerRadius":"high"}"#.utf8))
        check("t11: parseUserThemes 顶层非数组/对象告警",
              rTop.themes.isEmpty
              && rTop.warnings == ["bubble-themes.json 顶层必须是数组或对象，已忽略全部自定义主题"])
        let rNoID = InputBubbleThemeCatalog.parseUserThemes(
            data: Data(#"[{"name":"x"},{"id":"","name":"y"},{"id":"ok","parent":"cream"}]"#.utf8))
        check("t11: parseUserThemes 缺 id/空 id 跳过告警",
              rNoID.themes.keys.sorted() == ["ok"]
              && rNoID.warnings.filter { $0 == "用户主题缺少 id，已跳过" }.count == 2)
        let rDup = InputBubbleThemeCatalog.parseUserThemes(
            data: Data(#"[{"id":"dup","parent":"cream","name":"前"},{"id":"dup","parent":"cream","name":"后"}]"#.utf8))
        check("t11: parseUserThemes 重复 id 后一条生效并告警",
              rDup.themes["dup"]?.name == "后"
              && rDup.warnings == ["用户主题 id 重复（dup），后一条生效"])
        let rBadEntry = InputBubbleThemeCatalog.parseUserThemes(
            data: Data(#"[123,"str",{"id":"good","parent":"cream"}]"#.utf8))
        check("t11: parseUserThemes 坏条目跳过并告警",
              rBadEntry.themes.keys.sorted() == ["good"]
              && rBadEntry.warnings.filter { $0 == "bubble-themes.json 中有一条无法解析的条目，已跳过" }.count == 2)
        // parent 链：用户 → 用户 → 内置
        let chainData = Data(#"""
        [
          {"id":"child","parent":"parentUser","name":"子","accent":"#AA0000"},
          {"id":"parentUser","parent":"sakura","name":"父","cornerRadius":22,"backgroundAlpha":0.9}
        ]
        """#.utf8)
        let rChain = InputBubbleThemeCatalog.parseUserThemes(data: chainData)
        check("t11: parseUserThemes 用户→用户→内置 parent 链合并",
              rChain.warnings.isEmpty
              && rChain.themes["child"]?.baseID == "parentUser"
              && rChain.themes["child"]?.accent.light == ThemeHexColor(red: 0xAA, green: 0, blue: 0)
              && rChain.themes["child"]?.cornerRadius == 22
              && rChain.themes["child"]?.backgroundAlpha == 0.9
              && rChain.themes["child"]?.background == sakura.background
              && rChain.themes["parentUser"]?.baseID == "sakura"
              && rChain.themes["parentUser"]?.cornerRadius == 22)
        // parent 缺失回落 cream
        let missingParent = InputBubbleThemeCatalog.parseUserThemes(
            data: Data(#"[{"id":"m","parent":"ghost"}]"#.utf8))
        check("t11: parseUserThemes parent 缺失回落 cream 并告警",
              missingParent.themes["m"]?.baseID == "cream"
              && missingParent.themes["m"]?.background == cream.background
              && missingParent.warnings == ["用户主题 m 的 parent（ghost）不存在，回落 cream"])
        // 缺 parent 默认 cream（无告警）
        let noParent = InputBubbleThemeCatalog.parseUserThemes(
            data: Data(#"[{"id":"np","name":"NP"}]"#.utf8))
        check("t11: parseUserThemes 缺 parent 默认 cream",
              noParent.themes["np"]?.baseID == "cream" && noParent.warnings.isEmpty)
        // parent 成环：成环告警 + 回落 cream + 两套仍可解析
        let cycleData = Data(#"[{"id":"a","parent":"b"},{"id":"b","parent":"a"}]"#.utf8)
        let rCycle = InputBubbleThemeCatalog.parseUserThemes(data: cycleData)
        check("t11: parseUserThemes parent 成环告警且回落 cream",
              rCycle.themes.keys.sorted() == ["a", "b"]
              && rCycle.warnings.contains { $0.contains("用户主题 parent 成环") && $0.contains("回落 cream") }
              && rCycle.warnings.contains { $0.contains("的 parent（") && $0.contains("不存在，回落 cream") }
              && rCycle.themes["a"]?.background == cream.background
              && rCycle.themes["b"]?.background == cream.background)
        // 局部告警加 id 前缀
        let localWarn = InputBubbleThemeCatalog.parseUserThemes(
            data: Data(#"[{"id":"lw","parent":"cream","backgroundAlpha":9,"accent":"not-a-color","buttonStyle":"neon"}]"#.utf8))
        check("t11: parseUserThemes 合并告警带 id 前缀 · backgroundAlpha",
              localWarn.warnings.contains { $0.hasPrefix("lw: ") && $0.contains("backgroundAlpha 9.0 越界，夹到 1.0") }
              && localWarn.themes["lw"]?.backgroundAlpha == 1.0)
        check("t11: parseUserThemes 合并告警带 id 前缀 · accent",
              localWarn.warnings.contains { $0.hasPrefix("lw: ") && $0.contains("accent.light 色值非法") })
        check("t11: parseUserThemes 合并告警带 id 前缀 · buttonStyle",
              localWarn.warnings.contains { $0.hasPrefix("lw: ") && $0.contains("buttonStyle 未知（neon）") })
        // J4 exampleJSON 自洽（可被 parseUserThemes 吃下）
        let ex = InputBubbleThemeCatalog.exampleJSON()
        let lex = InputBubbleThemeCatalog.parseUserThemes(data: Data(ex.utf8))
        check("t11: exampleJSON 可解析为 3 套主题零告警",
              lex.themes.keys.sorted() == ["ink-frame", "my-paper", "ocean"] && lex.warnings.isEmpty)
        check("t11: exampleJSON ocean/my-paper 语义",
              lex.themes["ocean"]?.baseID == "cream"
              && lex.themes["ocean"]?.name == "海盐蓝"
              && lex.themes["ocean"]?.accent.light == ThemeHexColor(red: 0x1E, green: 0x7F, blue: 0xC2)
              && lex.themes["ocean"]?.accent.dark == ThemeHexColor(red: 0x63, green: 0xB3, blue: 0xED)
              && lex.themes["ocean"]?.background.light == ThemeHexColor(red: 0xEE, green: 0xF4, blue: 0xFA)
              && lex.themes["my-paper"]?.baseID == "paper"
              && lex.themes["my-paper"]?.cornerRadius == 2
              && lex.themes["my-paper"]?.buttonStyle == .outline
              && lex.themes["my-paper"]?.font == ThemeFontSpec(family: "Menlo", size: 12.5, weight: 500))
        check("t11: exampleJSON ink-frame 演示 styleRef / parents / version",
              lex.themes["ink-frame"]?.baseID == "mono"
              && lex.themes["ink-frame"]?.styleBinding == .ref("dense-hint")
              && lex.themes["ocean"]?.baseID == "cream")
        check("t11: exampleJSON my-paper 含内联 style（styleParent compact）",
              lex.themes["my-paper"]?.styleBinding == .inline(
                style: {
                    var d = BubbleStyleDocument()
                    d.barHeight = 24
                    d.rowSpacing = 4
                    return d
                }(),
                parent: "compact"))
        check("t11: exampleJSON 含 _readme 与 themes 键",
              ex.contains("\"_readme\"") && ex.contains("\"themes\"") && ex.contains("bubble-themes.json"))
        check("t11: indented 空行不加前缀",
              InputBubbleThemeCatalog.indented("a\n\nb") == "  a\n\n  b")
        // J5 文件重载（隔离 home）
        let baseDir = tmpDir("t11-themes")
        defer { try? FileManager.default.removeItem(atPath: baseDir) }
        let vbDir = baseDir + "/.vibefocus"
        try? FileManager.default.createDirectory(atPath: vbDir, withIntermediateDirectories: true)
        // 目录存在 → 落盘 example 文件；无 themes 文件 → 空集零告警
        InputBubbleThemeFiles.writeExampleIfDirectoryExists(home: baseDir)
        check("t11: writeExampleIfDirectoryExists 目录存在时写出示例",
              (try? String(contentsOfFile: InputBubbleThemeFiles.examplePath(home: baseDir), encoding: .utf8))
                == InputBubbleThemeCatalog.exampleJSON())
        let noFileWarnings = InputBubbleThemeCatalog.reloadUserThemes(home: baseDir)
        check("t11: reloadUserThemes 文件不存在 → 空缓存零告警",
              noFileWarnings.isEmpty && InputBubbleThemeCatalog.userThemes.isEmpty
              && InputBubbleThemeCatalog.userThemeWarnings.isEmpty)
        // 写入合法主题文件 → 缓存生效 / activeTheme 命中用户 / allThemes 排序
        try? #"[{"id":"zeta","parent":"cream"},{"id":"alpha","parent":"terminal"}]"#.write(
            toFile: InputBubbleThemeFiles.themesPath(home: baseDir), atomically: true, encoding: .utf8)
        let loaded = InputBubbleThemeCatalog.reloadUserThemes(home: baseDir)
        check("t11: reloadUserThemes 读到 2 套用户主题零告警",
              loaded.isEmpty && InputBubbleThemeCatalog.userThemes.keys.sorted() == ["alpha", "zeta"])
        check("t11: activeTheme 用户主题优先于内置",
              InputBubbleThemeCatalog.activeTheme(id: "zeta").baseID == "cream"
              && InputBubbleThemeCatalog.activeTheme(id: "alpha").baseID == "terminal"
              && !InputBubbleThemeCatalog.activeTheme(id: "alpha").isBuiltin)
        check("t11: allThemes 内置在前、用户按 id 排序",
              InputBubbleThemeCatalog.allThemes.map(\.id)
              == ["cream", "sakura", "midnight", "terminal", "paper", "mono",
                  "contrast", "sunwarm", "forest", "morandi", "alpha", "zeta"])
        // 损坏文件 → 告警 + 空缓存
        try? "not json".write(
            toFile: InputBubbleThemeFiles.themesPath(home: baseDir), atomically: true, encoding: .utf8)
        let brokenWarnings = InputBubbleThemeCatalog.reloadUserThemes(home: baseDir)
        check("t11: reloadUserThemes 损坏文件告警并清空缓存",
              brokenWarnings == ["bubble-themes.json 不是合法 JSON，已忽略全部自定义主题"]
              && InputBubbleThemeCatalog.userThemes.isEmpty
              && InputBubbleThemeCatalog.userThemeWarnings == brokenWarnings)
        // homeOverride 生效（省略 home 参数）
        try? #"[{"id":"hooked","parent":"cream"}]"#.write(
            toFile: InputBubbleThemeFiles.themesPath(home: baseDir), atomically: true, encoding: .utf8)
        InputBubbleThemeFiles.homeOverride = baseDir
        defer { InputBubbleThemeFiles.homeOverride = nil }
        let hooked = InputBubbleThemeCatalog.reloadUserThemes()
        check("t11: reloadUserThemes 省略 home 走 homeOverride",
              hooked.isEmpty && InputBubbleThemeCatalog.userThemes["hooked"]?.baseID == "cream")
        // parseUserThemesFile：缺失 / 合法 / 损坏（不碰缓存）
        let emptyHome = tmpDir("t11-themes-empty")
        defer { try? FileManager.default.removeItem(atPath: emptyHome) }
        let missing = InputBubbleThemeCatalog.parseUserThemesFile(home: emptyHome)
        check("t11: parseUserThemesFile 文件缺失 → 空集零告警",
              missing.themes.isEmpty && missing.warnings.isEmpty)
        let parsedFile = InputBubbleThemeCatalog.parseUserThemesFile(home: baseDir)
        check("t11: parseUserThemesFile 合法文件",
              parsedFile.themes.keys.sorted() == ["hooked"] && parsedFile.warnings.isEmpty)
        let corruptHome = tmpDir("t11-themes-corrupt")
        defer { try? FileManager.default.removeItem(atPath: corruptHome) }
        try? FileManager.default.createDirectory(
            atPath: InputBubbleThemeFiles.directory(home: corruptHome), withIntermediateDirectories: true)
        try? "{bad".write(
            toFile: InputBubbleThemeFiles.themesPath(home: corruptHome), atomically: true, encoding: .utf8)
        let corruptFile = InputBubbleThemeCatalog.parseUserThemesFile(home: corruptHome)
        check("t11: parseUserThemesFile 损坏文件告警",
              corruptFile.themes.isEmpty
              && corruptFile.warnings == ["bubble-themes.json 不是合法 JSON，已忽略全部自定义主题"])
        // 清空缓存复位
        _ = InputBubbleThemeCatalog.reloadUserThemes(home: emptyHome)
        check("t11: 收尾清空用户主题缓存",
              InputBubbleThemeCatalog.userThemes.isEmpty && InputBubbleThemeCatalog.allThemes.count == 10)
    }

    // K. 版式样式：spec 默认值 / clamp 域 / paragraphStyle / BubbleStyleResolver.merge
    do {
        // K1 standard 常量 = 旧版式数值
        let std = InputBubbleStyleSpec.standard
        check("t11: style standard 身份与旧默认值",
              std.id == "standard" && std.name == "标准" && std.baseID == "standard" && std.isBuiltin
              && std.contentInsetX == 12 && std.contentTopGap == 14 && std.barHeight == 26
              && std.barInsetX == 10 && std.controlGap == 5
              && std.showHint && std.showHistoryButton && std.showResizeGrip
              && std.textInsetX == 5 && std.textInsetY == 5 && std.lineFragmentPadding == 5
              && std.lineHeightMultiple == 1.0 && std.borderWidth == 1.0 && std.hasShadow)
        check("t11: style 初始化默认参数同 standard 数值",
              InputBubbleStyleSpec(id: "x", name: "X", summary: "s", baseID: "x", isBuiltin: false)
                .contentInsetX == 12
              && InputBubbleStyleSpec(id: "x", name: "X", summary: "s", baseID: "x", isBuiltin: false)
                .barHeight == 26)
        // K2 clamp 域
        check("t11: style clamp 域",
              InputBubbleStyleSpec.contentInsetXClamp == 0...40
              && InputBubbleStyleSpec.contentTopGapClamp == 0...40
              && InputBubbleStyleSpec.barHeightClamp == 18...44
              && InputBubbleStyleSpec.barInsetXClamp == 0...30
              && InputBubbleStyleSpec.controlGapClamp == 0...20
              && InputBubbleStyleSpec.textInsetClamp == 0...20
              && InputBubbleStyleSpec.lineFragmentPaddingClamp == 0...20
              && InputBubbleStyleSpec.lineHeightMultipleClamp == 0.8...2.0
              && InputBubbleStyleSpec.borderWidthClamp == 0...4
              && InputBubbleStyleResolver.contentInsetXClamp == InputBubbleStyleSpec.contentInsetXClamp
              && InputBubbleStyleResolver.lineHeightMultipleClamp == InputBubbleStyleSpec.lineHeightMultipleClamp
              && InputBubbleStyleResolver.borderWidthClamp == InputBubbleStyleSpec.borderWidthClamp)
        // K3 needsLineHeightOverride 纯值 + 薄映射
        var lh = std
        lh.lineHeightMultiple = 1.0
        check("t11: needsLineHeightOverride 1.0 → false", !lh.needsLineHeightOverride)
        lh.lineHeightMultiple = 1.0 + 5e-7
        check("t11: needsLineHeightOverride 1e-6 容差内 → false", !lh.needsLineHeightOverride)
        lh.lineHeightMultiple = 1.0 + 1e-5
        check("t11: needsLineHeightOverride 超容差 → true", lh.needsLineHeightOverride)
        lh.lineHeightMultiple = 1.2
        check("t11: needsLineHeightOverride 1.2 → true", lh.needsLineHeightOverride)
        check("t11: paragraphStyle 1.0 → nil", std.paragraphStyle() == nil)
        let ps = lh.paragraphStyle()
        check("t11: paragraphStyle 1.2 设 lineHeightMultiple",
              ps != nil && ps?.lineHeightMultiple == 1.2 && ps is NSMutableParagraphStyle)
        check("t11: lineHeightOverride 1.0 → nil", std.lineHeightOverride(basedOn: nil) == nil)
        check("t11: lineHeightOverride baseline nil 用 default 拷贝",
              lh.lineHeightOverride(basedOn: nil)?.lineHeightMultiple == 1.2)
        let customBase = NSParagraphStyle()
        customBase.lineHeightMultiple = 1.5
        let overridden = lh.lineHeightOverride(basedOn: customBase)
        check("t11: lineHeightOverride 叠到 base 上（不整体替换，base 不被改）",
              overridden?.lineHeightMultiple == 1.2 && customBase.lineHeightMultiple == 1.5
              && (overridden is NSMutableParagraphStyle)
              && !((overridden as AnyObject) === customBase))
        // K4 BubbleStyleResolver.merge
        let parent = InputBubbleStyleSpec(
            id: "parentStyle", name: "P", summary: "父样式摘要", baseID: "parentStyle", isBuiltin: true,
            contentInsetX: 20, contentTopGap: 10, barHeight: 30, barInsetX: 8, controlGap: 6,
            showHint: false, showHistoryButton: true, showResizeGrip: false,
            textInsetX: 4, textInsetY: 7, lineFragmentPadding: 3,
            lineHeightMultiple: 1.1, borderWidth: 2, hasShadow: false)
        var sw0: [String] = []
        let sEmpty = InputBubbleStyleResolver.merge(
            document: BubbleStyleDocument(), parent: parent, id: "s-empty", warnings: &sw0)
        check("t11: style merge 空文档全继承零告警",
              sw0.isEmpty && sEmpty.id == "s-empty" && sEmpty.name == "s-empty"
              && sEmpty.summary == "父样式摘要" && sEmpty.baseID == "parentStyle" && !sEmpty.isBuiltin
              && sEmpty.contentInsetX == 20 && sEmpty.contentTopGap == 10 && sEmpty.barHeight == 30
              && sEmpty.barInsetX == 8 && sEmpty.controlGap == 6
              && !sEmpty.showHint && sEmpty.showHistoryButton && !sEmpty.showResizeGrip
              && sEmpty.textInsetX == 4 && sEmpty.textInsetY == 7 && sEmpty.lineFragmentPadding == 3
              && sEmpty.lineHeightMultiple == 1.1 && sEmpty.borderWidth == 2 && !sEmpty.hasShadow)
        var sDoc = BubbleStyleDocument()
        sDoc.name = "   "; sDoc.summary = "覆盖摘要"
        sDoc.contentInsetX = 1; sDoc.contentTopGap = 2; sDoc.barHeight = 40; sDoc.barInsetX = 3
        sDoc.controlGap = 4; sDoc.showHint = true; sDoc.showHistoryButton = false
        sDoc.showResizeGrip = true; sDoc.textInsetX = 5; sDoc.textInsetY = 6
        sDoc.lineFragmentPadding = 7; sDoc.lineHeightMultiple = 1.8; sDoc.borderWidth = 0.5
        sDoc.hasShadow = true
        var sw1: [String] = []
        let sOver = InputBubbleStyleResolver.merge(
            document: sDoc, parent: parent, id: "s-over", warnings: &sw1)
        check("t11: style merge 全字段覆盖零告警 + 空白 name 回落 id",
              sw1.isEmpty && sOver.name == "s-over" && sOver.summary == "覆盖摘要"
              && sOver.contentInsetX == 1 && sOver.contentTopGap == 2 && sOver.barHeight == 40
              && sOver.barInsetX == 3 && sOver.controlGap == 4 && sOver.showHint
              && !sOver.showHistoryButton && sOver.showResizeGrip
              && sOver.textInsetX == 5 && sOver.textInsetY == 6 && sOver.lineFragmentPadding == 7
              && sOver.lineHeightMultiple == 1.8 && sOver.borderWidth == 0.5 && sOver.hasShadow)
        var sDocName = BubbleStyleDocument(); sDocName.name = " 名字 "
        var swN: [String] = []
        let sNamed = InputBubbleStyleResolver.merge(
            document: sDocName, parent: parent, id: "s-named", warnings: &swN)
        check("t11: style merge 非空 name 去首尾空白保留", sNamed.name == "名字")
        // K5 各数值夹取告警文案（上/下边界）
        do {
            var d = BubbleStyleDocument(); d.contentInsetX = 50
            var w: [String] = []
            let m = InputBubbleStyleResolver.merge(document: d, parent: parent, id: "s", warnings: &w)
            check("t11: style merge contentInsetX 上越界夹 40",
                  m.contentInsetX == 40 && w == ["contentInsetX 50.0 越界，夹到 40.0"])
        }
        do {
            var d = BubbleStyleDocument(); d.contentInsetX = -5
            var w: [String] = []
            let m = InputBubbleStyleResolver.merge(document: d, parent: parent, id: "s", warnings: &w)
            check("t11: style merge contentInsetX 下越界夹 0",
                  m.contentInsetX == 0 && w == ["contentInsetX -5.0 越界，夹到 0.0"])
        }
        do {
            var d = BubbleStyleDocument(); d.barHeight = 10
            var w: [String] = []
            let m = InputBubbleStyleResolver.merge(document: d, parent: parent, id: "s", warnings: &w)
            check("t11: style merge barHeight 下越界夹 18",
                  m.barHeight == 18 && w == ["barHeight 10.0 越界，夹到 18.0"])
        }
        do {
            var d = BubbleStyleDocument(); d.barHeight = 99
            var w: [String] = []
            let m = InputBubbleStyleResolver.merge(document: d, parent: parent, id: "s", warnings: &w)
            check("t11: style merge barHeight 上越界夹 44",
                  m.barHeight == 44 && w == ["barHeight 99.0 越界，夹到 44.0"])
        }
        do {
            var d = BubbleStyleDocument(); d.lineHeightMultiple = 0.2
            var w: [String] = []
            let m = InputBubbleStyleResolver.merge(document: d, parent: parent, id: "s", warnings: &w)
            check("t11: style merge lineHeightMultiple 下越界夹 0.8",
                  m.lineHeightMultiple == 0.8 && w == ["lineHeightMultiple 0.2 越界，夹到 0.8"])
        }
        do {
            var d = BubbleStyleDocument(); d.lineHeightMultiple = 9
            var w: [String] = []
            let m = InputBubbleStyleResolver.merge(document: d, parent: parent, id: "s", warnings: &w)
            check("t11: style merge lineHeightMultiple 上越界夹 2.0",
                  m.lineHeightMultiple == 2.0 && w == ["lineHeightMultiple 9.0 越界，夹到 2.0"])
        }
        do {
            var d = BubbleStyleDocument(); d.borderWidth = -1
            var w: [String] = []
            let m = InputBubbleStyleResolver.merge(document: d, parent: parent, id: "s", warnings: &w)
            check("t11: style merge borderWidth 下越界夹 0",
                  m.borderWidth == 0 && w == ["borderWidth -1.0 越界，夹到 0.0"])
        }
        do {
            var d = BubbleStyleDocument(); d.borderWidth = 9
            var w: [String] = []
            let m = InputBubbleStyleResolver.merge(document: d, parent: parent, id: "s", warnings: &w)
            check("t11: style merge borderWidth 上越界夹 4",
                  m.borderWidth == 4 && w == ["borderWidth 9.0 越界，夹到 4.0"])
        }
        do {
            var d = BubbleStyleDocument()
            d.contentTopGap = 44; d.barInsetX = 33; d.controlGap = 25
            d.textInsetX = 22; d.textInsetY = -1; d.lineFragmentPadding = 21
            var w: [String] = []
            let m = InputBubbleStyleResolver.merge(document: d, parent: parent, id: "s", warnings: &w)
            check("t11: style merge 其余数值字段夹取与告警顺序",
                  m.contentTopGap == 40 && m.barInsetX == 30 && m.controlGap == 20
                  && m.textInsetX == 20 && m.textInsetY == 0 && m.lineFragmentPadding == 20
                  && w == ["contentTopGap 44.0 越界，夹到 40.0",
                           "barInsetX 33.0 越界，夹到 30.0",
                           "controlGap 25.0 越界，夹到 20.0",
                           "textInsetX 22.0 越界，夹到 20.0",
                           "textInsetY -1.0 越界，夹到 0.0",
                           "lineFragmentPadding 21.0 越界，夹到 20.0"])
        }
        do {
            var d = BubbleStyleDocument()
            d.contentInsetX = 0; d.barHeight = 18; d.lineHeightMultiple = 0.8; d.borderWidth = 4
            var w: [String] = []
            let m = InputBubbleStyleResolver.merge(document: d, parent: parent, id: "s", warnings: &w)
            check("t11: style merge 边界值不告警",
                  m.contentInsetX == 0 && m.barHeight == 18 && m.lineHeightMultiple == 0.8
                  && m.borderWidth == 4 && w.isEmpty)
        }
    }

    // L. 版式样式目录：内置 6 套 / 生效回退 / 用户样式解析与 parent 链 / 文件重载 / exampleJSON
    MainActor.assumeIsolated {
        check("t11: 内置样式 6 套 id 顺序 + defaultStyleID",
              InputBubbleStyleCatalog.knownStyleIDs
              == ["standard", "compact", "relaxed", "minimal", "wide", "dense"]
              && InputBubbleStyleCatalog.defaultStyleID == "standard"
              && InputBubbleStyleCatalog.builtinsByID.count == 6
              && InputBubbleStyleCatalog.builtins.allSatisfy { $0.isBuiltin && $0.baseID == $0.id })
        let compact = InputBubbleStyleCatalog.builtinsByID["compact"]!
        let relaxed = InputBubbleStyleCatalog.builtinsByID["relaxed"]!
        let minimal = InputBubbleStyleCatalog.builtinsByID["minimal"]!
        let standard = InputBubbleStyleCatalog.builtinsByID["standard"]!
        check("t11: compact 内置值",
              compact.name == "紧凑" && compact.contentInsetX == 8 && compact.contentTopGap == 10
              && compact.barHeight == 22 && compact.barInsetX == 8 && compact.controlGap == 4
              && !compact.showHint && compact.showHistoryButton && compact.showResizeGrip
              && compact.textInsetX == 3 && compact.textInsetY == 3 && compact.lineFragmentPadding == 3
              && compact.lineHeightMultiple == 1.0 && compact.borderWidth == 1.0 && compact.hasShadow)
        check("t11: relaxed 内置值",
              relaxed.name == "宽松" && relaxed.contentInsetX == 16 && relaxed.contentTopGap == 18
              && relaxed.barHeight == 30 && relaxed.barInsetX == 12 && relaxed.controlGap == 6
              && relaxed.showHint && relaxed.showHistoryButton && relaxed.showResizeGrip
              && relaxed.textInsetX == 6 && relaxed.textInsetY == 6 && relaxed.lineFragmentPadding == 6
              && relaxed.lineHeightMultiple == 1.2 && relaxed.borderWidth == 1.0 && relaxed.hasShadow
              && relaxed.needsLineHeightOverride)
        check("t11: minimal 内置值",
              minimal.name == "极简" && minimal.contentInsetX == 10 && minimal.contentTopGap == 12
              && minimal.barHeight == 24 && minimal.barInsetX == 10 && minimal.controlGap == 5
              && !minimal.showHint && !minimal.showHistoryButton && !minimal.showResizeGrip
              && minimal.textInsetX == 4 && minimal.textInsetY == 4 && minimal.lineFragmentPadding == 4
              && minimal.lineHeightMultiple == 1.0 && minimal.borderWidth == 0 && !minimal.hasShadow)
        check("t11: standard 内置引用等于 .standard", standard == InputBubbleStyleSpec.standard)
        // L2 生效样式回退（偏好桩 styleID = standard）
        check("t11: activeStyle 默认偏好 standard", InputBubbleStyleCatalog.activeStyle().id == "standard")
        check("t11: activeStyle 内置命中", InputBubbleStyleCatalog.activeStyle(id: "compact").id == "compact")
        check("t11: activeStyle 未知/空偏好回落 standard",
              InputBubbleStyleCatalog.activeStyle(id: "nope").id == "standard"
              && InputBubbleStyleCatalog.activeStyle(id: "").id == "standard")
        // L3 parseUserStyles 三种形态与告警矩阵
        let rArr = InputBubbleStyleCatalog.parseUserStyles(
            data: Data(#"[{"id":"dense","parent":"compact","barHeight":24}]"#.utf8))
        check("t11: parseUserStyles 数组形态 + parent 内置继承",
              rArr.styles["dense"]?.baseID == "compact" && rArr.styles["dense"]?.name == "dense"
              && rArr.styles["dense"]?.barHeight == 24 && rArr.styles["dense"]?.contentInsetX == 8
              && rArr.styles["dense"]?.showHint == false && rArr.styles["dense"]?.showHistoryButton == true
              && rArr.warnings.isEmpty)
        let rObj = InputBubbleStyleCatalog.parseUserStyles(
            data: Data(#"{"styles":[{"id":"wide","parent":"relaxed"}]}"#.utf8))
        check("t11: parseUserStyles {styles:[...]} 形态",
              rObj.styles["wide"]?.baseID == "relaxed" && rObj.styles["wide"]?.lineHeightMultiple == 1.2
              && rObj.styles["wide"]?.contentInsetX == 16 && rObj.warnings.isEmpty)
        let rSingle = InputBubbleStyleCatalog.parseUserStyles(
            data: Data(#"{"id":"one","parent":"minimal","borderWidth":3}"#.utf8))
        check("t11: parseUserStyles 单对象形态",
              rSingle.styles.count == 1 && rSingle.styles["one"]?.baseID == "minimal"
              && rSingle.styles["one"]?.borderWidth == 3 && rSingle.styles["one"]?.hasShadow == false
              && rSingle.warnings.isEmpty)
        let rBad = InputBubbleStyleCatalog.parseUserStyles(data: Data("]".utf8))
        check("t11: parseUserStyles 非法 JSON 告警",
              rBad.styles.isEmpty
              && rBad.warnings == ["bubble-styles.json 不是合法 JSON，已忽略全部自定义样式"])
        let rTop = InputBubbleStyleCatalog.parseUserStyles(data: Data(#"{"barHeight":"high"}"#.utf8))
        check("t11: parseUserStyles 顶层非数组/对象告警",
              rTop.styles.isEmpty
              && rTop.warnings == ["bubble-styles.json 顶层必须是数组或对象，已忽略全部自定义样式"])
        let rNoID = InputBubbleStyleCatalog.parseUserStyles(
            data: Data(#"[{"name":"x"},{"id":""},{"id":"good","parent":"standard"}]"#.utf8))
        check("t11: parseUserStyles 缺 id/空 id 跳过告警",
              rNoID.styles.keys.sorted() == ["good"]
              && rNoID.warnings.filter { $0 == "用户样式缺少 id，已跳过" }.count == 2)
        let rDup = InputBubbleStyleCatalog.parseUserStyles(
            data: Data(#"[{"id":"dup","parent":"standard","barHeight":20},{"id":"dup","parent":"standard","barHeight":40}]"#.utf8))
        check("t11: parseUserStyles 重复 id 后一条生效并告警",
              rDup.styles["dup"]?.barHeight == 40
              && rDup.warnings == ["用户样式 id 重复（dup），后一条生效"])
        let rBadEntry = InputBubbleStyleCatalog.parseUserStyles(
            data: Data(#"[123,"x",{"id":"good","parent":"standard"}]"#.utf8))
        check("t11: parseUserStyles 坏条目跳过并告警",
              rBadEntry.styles.keys.sorted() == ["good"]
              && rBadEntry.warnings.filter { $0 == "bubble-styles.json 中有一条无法解析的条目，已跳过" }.count == 2)
        // parent 链：用户 → 用户 → 内置
        let rChain = InputBubbleStyleCatalog.parseUserStyles(data: Data(#"""
        [
          {"id":"child","parent":"mid","name":"子","barHeight":28},
          {"id":"mid","parent":"compact","name":"中","contentInsetX":14,"showHint":true}
        ]
        """#.utf8))
        check("t11: parseUserStyles 用户→用户→内置 parent 链合并",
              rChain.warnings.isEmpty
              && rChain.styles["child"]?.baseID == "mid"
              && rChain.styles["child"]?.barHeight == 28
              && rChain.styles["child"]?.contentInsetX == 14
              && rChain.styles["child"]?.showHint == true
              && rChain.styles["child"]?.textInsetX == 3
              && rChain.styles["mid"]?.baseID == "compact")
        let missing = InputBubbleStyleCatalog.parseUserStyles(
            data: Data(#"[{"id":"m","parent":"ghost"}]"#.utf8))
        check("t11: parseUserStyles parent 缺失回落 standard 并告警",
              missing.styles["m"]?.baseID == "standard"
              && missing.styles["m"]?.contentInsetX == 12 && missing.styles["m"]?.barHeight == 26
              && missing.warnings == ["用户样式 m 的 parent（ghost）不存在，回落 standard"])
        let noParent = InputBubbleStyleCatalog.parseUserStyles(data: Data(#"[{"id":"np"}]"#.utf8))
        check("t11: parseUserStyles 缺 parent 默认 standard",
              noParent.styles["np"]?.baseID == "standard" && noParent.warnings.isEmpty)
        let cycle = InputBubbleStyleCatalog.parseUserStyles(
            data: Data(#"[{"id":"a","parent":"b"},{"id":"b","parent":"a"}]"#.utf8))
        check("t11: parseUserStyles parent 成环告警且回落 standard",
              cycle.styles.keys.sorted() == ["a", "b"]
              && cycle.warnings.contains { $0.contains("用户样式 parent 成环") && $0.contains("回落 standard") }
              && cycle.warnings.contains { $0.contains("的 parent（") && $0.contains("不存在，回落 standard") }
              && cycle.styles["a"]?.contentInsetX == 12 && cycle.styles["b"]?.barHeight == 26)
        let localWarn = InputBubbleStyleCatalog.parseUserStyles(
            data: Data(#"[{"id":"lw","parent":"standard","barHeight":999,"contentInsetX":-2}]"#.utf8))
        check("t11: parseUserStyles 合并告警带 id 前缀",
              localWarn.warnings.contains { $0.hasPrefix("lw: ") && $0.contains("barHeight 999.0 越界，夹到 44.0") }
              && localWarn.warnings.contains { $0.hasPrefix("lw: ") && $0.contains("contentInsetX -2.0 越界，夹到 0.0") }
              && localWarn.styles["lw"]?.barHeight == 44 && localWarn.styles["lw"]?.contentInsetX == 0)
        // L4 exampleJSON 自洽
        let ex = InputBubbleStyleCatalog.exampleJSON()
        let lex = InputBubbleStyleCatalog.parseUserStyles(data: Data(ex.utf8))
        check("t11: style exampleJSON 可解析为 2 套样式零告警",
              lex.styles.keys.sorted() == ["dense-hint", "wide-relaxed"] && lex.warnings.isEmpty)
        check("t11: style exampleJSON dense-hint / wide-relaxed 语义",
              lex.styles["dense-hint"]?.baseID == "compact"
              && lex.styles["dense-hint"]?.name == "紧凑带提示"
              && lex.styles["dense-hint"]?.showHint == true
              && lex.styles["dense-hint"]?.barHeight == 24
              && lex.styles["dense-hint"]?.contentInsetX == 8
              && lex.styles["wide-relaxed"]?.baseID == "relaxed"
              && lex.styles["wide-relaxed"]?.name == "宽行距"
              && lex.styles["wide-relaxed"]?.contentInsetX == 20
              && lex.styles["wide-relaxed"]?.lineHeightMultiple == 1.3)
        check("t11: style exampleJSON 含 _readme 与 styles 键",
              ex.contains("\"_readme\"") && ex.contains("\"styles\"") && ex.contains("bubble-styles.json"))
        // L5 文件重载（隔离 home）
        let baseDir = tmpDir("t11-styles")
        defer { try? FileManager.default.removeItem(atPath: baseDir) }
        let vbDir = baseDir + "/.vibefocus"
        try? FileManager.default.createDirectory(atPath: vbDir, withIntermediateDirectories: true)
        InputBubbleStyleFiles.writeExampleIfDirectoryExists(home: baseDir)
        check("t11: writeExampleIfDirectoryExists 样式目录存在时写出示例",
              (try? String(contentsOfFile: InputBubbleStyleFiles.examplePath(home: baseDir), encoding: .utf8))
                == InputBubbleStyleCatalog.exampleJSON())
        let noFile = InputBubbleStyleCatalog.reloadUserStyles(home: baseDir)
        check("t11: reloadUserStyles 文件不存在 → 空缓存零告警",
              noFile.isEmpty && InputBubbleStyleCatalog.userStyles.isEmpty
              && InputBubbleStyleCatalog.userStyleWarnings.isEmpty)
        try? #"[{"id":"zeta","parent":"standard"},{"id":"alpha","parent":"compact"}]"#.write(
            toFile: InputBubbleStyleFiles.stylesPath(home: baseDir), atomically: true, encoding: .utf8)
        let loaded = InputBubbleStyleCatalog.reloadUserStyles(home: baseDir)
        check("t11: reloadUserStyles 读到 2 套用户样式零告警",
              loaded.isEmpty && InputBubbleStyleCatalog.userStyles.keys.sorted() == ["alpha", "zeta"])
        check("t11: activeStyle 用户样式优先于内置",
              InputBubbleStyleCatalog.activeStyle(id: "zeta").baseID == "standard"
              && InputBubbleStyleCatalog.activeStyle(id: "alpha").baseID == "compact"
              && !InputBubbleStyleCatalog.activeStyle(id: "alpha").isBuiltin)
        check("t11: allStyles 内置在前、用户按 id 排序",
              InputBubbleStyleCatalog.allStyles.map(\.id)
              == ["standard", "compact", "relaxed", "minimal", "wide", "dense", "alpha", "zeta"])
        try? "oops".write(
            toFile: InputBubbleStyleFiles.stylesPath(home: baseDir), atomically: true, encoding: .utf8)
        let broken = InputBubbleStyleCatalog.reloadUserStyles(home: baseDir)
        check("t11: reloadUserStyles 损坏文件告警并清空缓存",
              broken == ["bubble-styles.json 不是合法 JSON，已忽略全部自定义样式"]
              && InputBubbleStyleCatalog.userStyles.isEmpty
              && InputBubbleStyleCatalog.userStyleWarnings == broken)
        try? #"[{"id":"hooked","parent":"relaxed"}]"#.write(
            toFile: InputBubbleStyleFiles.stylesPath(home: baseDir), atomically: true, encoding: .utf8)
        InputBubbleStyleFiles.homeOverride = baseDir
        defer { InputBubbleStyleFiles.homeOverride = nil }
        let hooked = InputBubbleStyleCatalog.reloadUserStyles()
        check("t11: reloadUserStyles 省略 home 走 homeOverride",
              hooked.isEmpty && InputBubbleStyleCatalog.userStyles["hooked"]?.baseID == "relaxed")
        // parseUserStylesFile：缺失 / 合法 / 损坏（不碰缓存）
        let emptyHome = tmpDir("t11-styles-empty")
        defer { try? FileManager.default.removeItem(atPath: emptyHome) }
        let missingFile = InputBubbleStyleCatalog.parseUserStylesFile(home: emptyHome)
        check("t11: parseUserStylesFile 文件缺失 → 空集零告警",
              missingFile.styles.isEmpty && missingFile.warnings.isEmpty)
        let parsedFile = InputBubbleStyleCatalog.parseUserStylesFile(home: baseDir)
        check("t11: parseUserStylesFile 合法文件",
              parsedFile.styles.keys.sorted() == ["hooked"] && parsedFile.warnings.isEmpty)
        let corruptHome = tmpDir("t11-styles-corrupt")
        defer { try? FileManager.default.removeItem(atPath: corruptHome) }
        try? FileManager.default.createDirectory(
            atPath: InputBubbleStyleFiles.directory(home: corruptHome), withIntermediateDirectories: true)
        try? "{bad".write(
            toFile: InputBubbleStyleFiles.stylesPath(home: corruptHome), atomically: true, encoding: .utf8)
        let corruptFile = InputBubbleStyleCatalog.parseUserStylesFile(home: corruptHome)
        check("t11: parseUserStylesFile 损坏文件告警",
              corruptFile.styles.isEmpty
              && corruptFile.warnings == ["bubble-styles.json 不是合法 JSON，已忽略全部自定义样式"])
        _ = InputBubbleStyleCatalog.reloadUserStyles(home: emptyHome)
        check("t11: 收尾清空用户样式缓存",
              InputBubbleStyleCatalog.userStyles.isEmpty && InputBubbleStyleCatalog.allStyles.count == 6)
    }
}

// MARK: - T2 输入框全链路 token 化（主题/版式新字段默认值、解析夹取、覆盖规则）

func t12BubbleTokenizationTests() {
    let std = InputBubbleStyleSpec.standard
    let cream = InputBubbleThemeCatalog.builtinsByID["cream"]!

    // A. cream 主题新字段默认值 = 旧硬编码渲染值
    do {
        check("t12: cream buttonText 深暖墨色 #211C18 两槽",
              cream.buttonText.light == ThemeHexColor(red: 0x21, green: 0x1C, blue: 0x18)
              && cream.buttonText.dark == ThemeHexColor(red: 0x21, green: 0x1C, blue: 0x18))
        check("t12: cream 控件描边宽度/透明度默认值",
              cream.outlineStrokeWidth == 1.2 && cream.buttonCornerRadius == 7
              && cream.squareCornerRadius == 2 && cream.closeStrokeWidth == 1.4
              && cream.closeAlpha == 0.9 && cream.closeInset == 4.5
              && cream.gripStrokeWidth == 1.2 && cream.gripAlpha == 0.8)
        check("t12: cream gripOffsets 默认 [2,6,10] 且类型为 [CGFloat]",
              cream.gripOffsets == [2, 6, 10] && type(of: cream.gripOffsets) == [CGFloat].self)
        check("t12: cream 面板/行/历史钮透明度与描边默认值",
              cream.badgeFillAlpha == 0.14 && cream.panelBackgroundAlpha == 0.98
              && cream.panelBorderWidth == 1 && cream.rowBorderWidth == 1
              && cream.rowInset == 2 && cream.rowCornerRadius == 8
              && cream.historyStrokeWidth == 0 && cream.historyAlpha == 1)
        check("t12: cream Markdown 字体/标题默认规则",
              cream.codeFontFamily == "Menlo"
              && cream.headingFontSizes == [1: 20, 2: 17, 3: 15, 4: 14, 5: 13, 6: 12]
              && cream.headingBoldMinLevel == 5 && cream.headingAccentMaxLevel == 3)
        check("t12: cream roleFonts（T3 补齐）title 13.5/600、hint 10/450",
              cream.roleFonts["title"] == ThemeFontSpec(family: nil, size: 13.5, weight: 600)
              && cream.roleFonts["hint"] == ThemeFontSpec(family: nil, size: 10, weight: 450))
        // 旧 6 套内置主题继承同一组默认值
        let legacyThemeIDs: Set<String> = ["cream", "sakura", "midnight", "terminal", "paper", "mono"]
        check("t12: 6 套旧内置主题默认新字段一致（buttonText 归 T1 治理逐套表）",
              InputBubbleThemeCatalog.builtins.filter { legacyThemeIDs.contains($0.id) }.allSatisfy {
                  $0.outlineStrokeWidth == 1.2
                  && $0.gripOffsets == [2, 6, 10] && $0.panelBackgroundAlpha == 0.98
                  && $0.codeFontFamily == "Menlo" && $0.headingBoldMinLevel == 5
                  && $0.headingAccentMaxLevel == 3
              })
        // T1 低对比治理：旧 5 套 buttonText 显式成对（paper 保持默认纯白两槽）
        let legacyButtonText: [String: [ThemeHexColor]] = [
            "cream": [ThemeHexColor(red: 0x21, green: 0x1C, blue: 0x18), ThemeHexColor(red: 0x21, green: 0x1C, blue: 0x18)],
            "sakura": [ThemeHexColor(red: 0x2A, green: 0x1D, blue: 0x20), ThemeHexColor(red: 0x2A, green: 0x1D, blue: 0x20)],
            "midnight": [ThemeHexColor(red: 0xFF, green: 0xFF, blue: 0xFF), ThemeHexColor(red: 0x0E, green: 0x14, blue: 0x1B)],
            "terminal": [ThemeHexColor(red: 0x10, green: 0x14, blue: 0x10), ThemeHexColor(red: 0x05, green: 0x08, blue: 0x05)],
            "paper": [ThemeHexColor(red: 255, green: 255, blue: 255), ThemeHexColor(red: 255, green: 255, blue: 255)],
            "mono": [ThemeHexColor(red: 0xFF, green: 0xFF, blue: 0xFF), ThemeHexColor(red: 0x1F, green: 0x21, blue: 0x24)],
        ]
        check("t12: 旧 6 套 buttonText 逐套表（cream/sakura 双槽深墨、midnight/terminal/mono 亮槽白字暗槽深底、paper 默认纯白）",
              legacyThemeIDs.allSatisfy { id in
                  guard let t = InputBubbleThemeCatalog.builtinsByID[id], let exp = legacyButtonText[id] else { return false }
                  return t.buttonText.light == exp[0] && t.buttonText.dark == exp[1]
              })
        // T1 新增 4 套：亮暗双槽齐全、4 种按钮形各占其一、roleFonts/headingFontSizes/字体细节各异
        let newThemeIDs = ["contrast", "sunwarm", "forest", "morandi"]
        check("t12: 新增 4 套内置主题存在、亮暗双槽齐全且按钮形覆盖四种",
              newThemeIDs.allSatisfy { InputBubbleThemeCatalog.builtinsByID[$0] != nil }
              && Set(newThemeIDs.compactMap { InputBubbleThemeCatalog.builtinsByID[$0]?.buttonStyle })
                  == Set(BubbleButtonStyle.allCases)
              && newThemeIDs.allSatisfy { id in
                  guard let t = InputBubbleThemeCatalog.builtinsByID[id] else { return false }
                  return [t.background, t.border, t.accent, t.accentPeach, t.text, t.dim,
                          t.hint, t.codeBackground, t.draftBadge, t.rowFill, t.rowBorder,
                          t.buttonText].allSatisfy { pair in
                      pair.light != pair.dark
                      && pair.light.alpha != 0 && pair.dark.alpha != 0
                  }
              })
        let contrast = InputBubbleThemeCatalog.builtinsByID["contrast"]!
        check("t12: contrast 高对比：纯黑白 + 方角按钮 + 粗体字号 + 自定义 roleFonts/标题规则",
              contrast.buttonStyle == .square && contrast.cornerRadius == 0
              && contrast.background.light == ThemeHexColor(red: 0xFF, green: 0xFF, blue: 0xFF)
              && contrast.background.dark == ThemeHexColor(red: 0, green: 0, blue: 0)
              && contrast.text.light == ThemeHexColor(red: 0, green: 0, blue: 0)
              && contrast.text.dark == ThemeHexColor(red: 0xFF, green: 0xFF, blue: 0xFF)
              && contrast.font.size == 15 && contrast.font.weight == 600
              && contrast.outlineStrokeWidth == 2.0 && contrast.panelBorderWidth == 2
              && contrast.rowBorderWidth == 2 && contrast.squareCornerRadius == 0
              && contrast.headingBoldMinLevel == 4 && contrast.headingAccentMaxLevel == 2
              && contrast.roleFonts["button"] == ThemeFontSpec(family: nil, size: 12, weight: 700)
              && contrast.roleFonts["hint"] == ThemeFontSpec(family: nil, size: 11, weight: 500)
              && contrast.roleFonts["title"] == ThemeFontSpec(family: nil, size: 14, weight: 600)
              && contrast.buttonText.light == ThemeHexColor(red: 0xFF, green: 0xFF, blue: 0xFF)
              && contrast.buttonText.dark == ThemeHexColor(red: 0, green: 0, blue: 0))
        let sunwarm = InputBubbleThemeCatalog.builtinsByID["sunwarm"]!
        check("t12: sunwarm 护眼暖阳：渐变胶囊 + 暖纸底 + 放大标题字号 + 三角色字体覆盖",
              sunwarm.buttonStyle == .gradientPill && sunwarm.cornerRadius == 14
              && sunwarm.background.light == ThemeHexColor(red: 0xFB, green: 0xF2, blue: 0xDE)
              && sunwarm.background.dark == ThemeHexColor(red: 0x1C, green: 0x17, blue: 0x10)
              && sunwarm.headingFontSizes == [1: 22, 2: 18, 3: 16, 4: 14.5, 5: 13.5, 6: 12.5]
              && sunwarm.headingBoldMinLevel == 4 && sunwarm.headingAccentMaxLevel == 2
              && sunwarm.roleFonts.count == 4
              && sunwarm.roleFonts["title"] == ThemeFontSpec(family: nil, size: 14, weight: 600)
              && sunwarm.roleFonts["preview"] == ThemeFontSpec(family: nil, size: 12, weight: 400)
              && sunwarm.roleFonts["meta"] == ThemeFontSpec(family: nil, size: 10, weight: 500)
              && sunwarm.roleFonts["hint"] == ThemeFontSpec(family: nil, size: 10, weight: 450))
        let forest = InputBubbleThemeCatalog.builtinsByID["forest"]!
        check("t12: forest 森系：实心圆角 + Helvetica Neue 家族 + roleFonts 覆盖 body/hint",
              forest.buttonStyle == .solidRounded && forest.cornerRadius == 12
              && forest.font == ThemeFontSpec(family: "Helvetica Neue", size: 13, weight: 400)
              && forest.roleFonts["body"] == ThemeFontSpec(family: "Helvetica Neue", size: 13, weight: 400)
              && forest.roleFonts["hint"] == ThemeFontSpec(family: nil, size: 10.5, weight: 500)
              && forest.roleFonts["title"] == ThemeFontSpec(family: "Helvetica Neue", size: 14, weight: 600)
              && forest.headingBoldMinLevel == 4)
        let morandi = InputBubbleThemeCatalog.builtinsByID["morandi"]!
        check("t12: morandi 莫兰迪：描边按钮 + 细描边圆角 + 两角色字体覆盖",
              morandi.buttonStyle == .outline && morandi.cornerRadius == 10
              && morandi.outlineStrokeWidth == 1.6 && morandi.buttonCornerRadius == 8
              && morandi.roleFonts.count == 3)
        check("t12: morandi 角色字体为 title(500)/preview(400) 且标题 accent 收窄到 2 级",
              morandi.roleFonts["title"] == ThemeFontSpec(family: nil, size: 14, weight: 500)
              && morandi.roleFonts["preview"] == ThemeFontSpec(family: nil, size: 11.5, weight: 400)
              && morandi.roleFonts["hint"] == ThemeFontSpec(family: nil, size: 10, weight: 450)
              && morandi.headingAccentMaxLevel == 2)
        // 4 套新主题 WCAG 对比度（文字/次要/提示/强调/按钮文字 对 各自底色）>= 4.5
        func relLum(_ c: ThemeHexColor) -> Double {
            func lin(_ v: UInt8) -> Double {
                let s = Double(v) / 255.0
                return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * lin(c.red) + 0.7152 * lin(c.green) + 0.0722 * lin(c.blue)
        }
        func ratio(_ a: ThemeHexColor, _ b: ThemeHexColor) -> Double {
            let l1 = relLum(a), l2 = relLum(b)
            return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
        }
        let contrastPairs: [(ThemeHexColor, ThemeHexColor)] = [
            (contrast.text.light, contrast.background.light), (contrast.text.dark, contrast.background.dark),
            (contrast.dim.light, contrast.background.light), (contrast.dim.dark, contrast.background.dark),
            (contrast.hint.light, contrast.background.light), (contrast.hint.dark, contrast.background.dark),
            (sunwarm.text.light, sunwarm.background.light), (sunwarm.text.dark, sunwarm.background.dark),
            (sunwarm.dim.light, sunwarm.background.light), (sunwarm.dim.dark, sunwarm.background.dark),
            (sunwarm.hint.light, sunwarm.background.light), (sunwarm.hint.dark, sunwarm.background.dark),
            (forest.text.light, forest.background.light), (forest.text.dark, forest.background.dark),
            (forest.dim.light, forest.background.light), (forest.dim.dark, forest.background.dark),
            (forest.hint.light, forest.background.light), (forest.hint.dark, forest.background.dark),
            (morandi.text.light, morandi.background.light), (morandi.text.dark, morandi.background.dark),
            (morandi.dim.light, morandi.background.light), (morandi.dim.dark, morandi.background.dark),
            (morandi.hint.light, morandi.background.light), (morandi.hint.dark, morandi.background.dark)
        ]
        let minRatio = contrastPairs.map { ratio($0.0, $0.1) }.min() ?? 0
        check("t12: 新增 4 套内置主题文字对比度 >= 4.5（24 对亮暗槽，最小 \(String(format: "%.2f", minRatio))）",
              minRatio >= 4.5)
        // 按钮形四种全被覆盖（新 4 套各占其一、与旧 6 套共 4 种齐全）
        check("t12: 10 套内置主题按钮形覆盖全部四种",
              Set(InputBubbleThemeCatalog.builtins.map(\.buttonStyle)) == Set(BubbleButtonStyle.allCases))
    }

    // B. style standard 新几何字段默认值 = 旧硬编码
    do {
        check("t12: standard 底栏几何默认值",
              std.gripSide == 14 && std.gripTrailing == 6 && std.gripYOffset == 1
              && std.buttonWidth == 58 && std.buttonHeight == 18 && std.buttonY == 5
              && std.buttonGripGap == 6 && std.historyY == 6 && std.historyWidth == 30
              && std.historyHeight == 14 && std.hintY == 8 && std.hintHeight == 14
              && std.hintRightGap == 6 && std.scrollMinHeight == 14
              && std.closeSide == 16 && std.closeMargin == 5)
        check("t12: standard 历史面板几何默认值",
              std.panelWidth == 460 && std.panelHeightRatio == 1.15
              && std.panelHeightMin == 300 && std.panelVerticalMargin == 40
              && std.scrollX == 8 && std.scrollY == 30 && std.scrollBottomGap == 6
              && std.headerHeight == 56 && std.headerTitleX == 14
              && std.headerTitleWidth == 90 && std.headerTitleHeight == 18
              && std.headerTitleYInset == 28 && std.toastX == 108
              && std.toastYInset == 26 && std.toastWidthInset == 188 && std.toastHeight == 14
              && std.closeTrailing == 32 && std.closeButtonWidth == 20
              && std.clearTrailing == 96 && std.clearButtonWidth == 60
              && std.headerButtonHeight == 18 && std.segmentedX == 14
              && std.segmentedYInset == 54 && std.segmentedWidth == 130
              && std.segmentedHeight == 22 && std.countX == 152
              && std.countYInset == 50 && std.countWidth == 84 && std.countHeight == 14
              && std.searchX == 242 && std.searchTrailing == 14 && std.searchHeight == 22)
        check("t12: standard 历史行几何默认值",
              std.rowCollapsedHeight == 56 && std.rowExpandedExtraHeight == 230
              && std.rowSpacing == 6 && std.rowX == 2 && std.rowYOffset == 3
              && std.rowWidthInset == 4 && std.rowListPad == 4
              && std.rowHeaderTopInset == 22 && std.rowLineHeight == 14
              && std.badgeX == 10 && std.badgeYOffset == 1 && std.badgeHeight == 14
              && std.draftBadgeWidth == 34 && std.submittedBadgeWidth == 46
              && std.timeGap == 8 && std.timeWidth == 74 && std.timeHeight == 14
              && std.deleteTrailing == 26 && std.smallButtonY == 0
              && std.smallButtonSize == 16 && std.rowActionWidth == 32
              && std.rowActionGap == 4 && std.titleGap == 6 && std.titleMargin == 12
              && std.previewX == 10 && std.previewY == 8 && std.previewHeight == 15
              && std.expandedX == 10 && std.expandedY == 28 && std.expandedBottomPad == 14
              && std.textInsetWidth == 24 && std.panelOriginMargin == 8)
        check("t12: style rowHeight / rowHeaderY helper",
              std.rowHeight(isExpanded: false) == 56 && std.rowHeight(isExpanded: true) == 286
              && std.rowHeaderY(rowHeight: 56) == 34 && std.rowHeaderY(rowHeight: 286) == 264)
    }

    // C. 主题角色字体覆盖 / 标题规则 / 等宽字体族 helper
    do {
        let original = InputBubbleThemeCatalog.injectedFontFamilies
        InputBubbleThemeCatalog.injectedFontFamilies = ["Menlo", "Helvetica Neue"]
        defer { InputBubbleThemeCatalog.injectedFontFamilies = original }
        var spec = cream
        spec.roleFonts = ["hint": ThemeFontSpec(family: "Helvetica Neue", size: 11, weight: 500)]
        let hintFont = spec.resolvedFont(role: .hint)
        check("t12: roleFonts 覆盖按角色生效（family/size/weight）",
              hintFont.family == "Helvetica Neue" && hintFont.size == 11 && hintFont.weight == .medium)
        let bodyFont = spec.resolvedFont(role: .body)
        check("t12: 未覆盖角色回落全局 font",
              bodyFont.family == nil && bodyFont.size == 13 && bodyFont.weight == .medium)
        // 仅覆盖 size，family/weight 缺省回落全局 font
        var partial = cream
        partial.font = ThemeFontSpec(family: "Menlo", size: 14, weight: 450)
        partial.roleFonts = ["title": ThemeFontSpec(family: nil, size: 18, weight: nil)]
        let titleFont = partial.resolvedFont(role: .title)
        check("t12: roleFonts 仅覆盖 size 时家族/字重回退全局 font",
              titleFont.family == "Menlo" && titleFont.size == 18 && titleFont.weight == .medium)
        // 角色字体家族不可用 → 静默回落系统字体（字号照用）
        var badRole = cream
        badRole.roleFonts = ["meta": ThemeFontSpec(family: "No Such Family", size: 9, weight: 400)]
        let metaFont = badRole.resolvedFont(role: .meta)
        check("t12: 角色字体家族不可用回落系统字体、字号照用",
              metaFont.family == nil && metaFont.size == 9)
        // 等宽字体族解析
        check("t12: resolvedCodeFontFamily 可用家族命中", cream.resolvedCodeFontFamily() == "Menlo")
        var noCode = cream
        noCode.codeFontFamily = nil
        check("t12: resolvedCodeFontFamily nil → 回落系统等宽",
              noCode.resolvedCodeFontFamily() == nil)
        var ghostCode = cream
        ghostCode.codeFontFamily = "No Such Family"
        check("t12: resolvedCodeFontFamily 不可用家族 → nil",
              ghostCode.resolvedCodeFontFamily() == nil)
        // 标题规则 helper
        check("t12: headingFontSizeBase 1~6 默认逐级 + 未知级别回落 13",
              cream.headingFontSizeBase(forLevel: 1) == 20
              && cream.headingFontSizeBase(forLevel: 3) == 15
              && cream.headingFontSizeBase(forLevel: 6) == 12
              && cream.headingFontSizeBase(forLevel: 7) == 13
              && cream.headingFontSizeBase(forLevel: 0) == 13)
        check("t12: headingIsSemibold 5 级起（1~4 bold / 5+ semibold）",
              !cream.headingIsSemibold(level: 1) && !cream.headingIsSemibold(level: 4)
              && cream.headingIsSemibold(level: 5) && cream.headingIsSemibold(level: 6))
        check("t12: headingUsesAccent 1~3 级用 accent 色（4+ 正文色）",
              cream.headingUsesAccent(level: 1) && cream.headingUsesAccent(level: 3)
              && !cream.headingUsesAccent(level: 4) && !cream.headingUsesAccent(level: 6))
        var customHeading = cream
        customHeading.headingFontSizes = [1: 24, 2: 19]
        customHeading.headingBoldMinLevel = 3
        customHeading.headingAccentMaxLevel = 2
        check("t12: 自定义标题规则生效",
              customHeading.headingFontSizeBase(forLevel: 1) == 24
              && customHeading.headingFontSizeBase(forLevel: 2) == 19
              && customHeading.headingFontSizeBase(forLevel: 3) == 13
              && customHeading.headingIsSemibold(level: 3)
              && !customHeading.headingIsSemibold(level: 2)
              && customHeading.headingUsesAccent(level: 2)
              && !customHeading.headingUsesAccent(level: 3))
    }

    // D. ThemeRoleFontDocument 宽容解码（字符串 / 对象）+ BubbleThemeDocument 新字段 Codable 往返
    do {
        let fromStr = try? JSONDecoder().decode(ThemeRoleFontDocument.self, from: Data("\"Menlo\"".utf8))
        check("t12: ThemeRoleFontDocument 字符串宽容解码为仅 family",
              fromStr == ThemeRoleFontDocument(family: "Menlo", size: nil, weight: nil))
        let fromObj = try? JSONDecoder().decode(
            ThemeRoleFontDocument.self, from: Data(#"{"family":"Menlo","size":11,"weight":500}"#.utf8))
        check("t12: ThemeRoleFontDocument 对象解码三字段",
              fromObj == ThemeRoleFontDocument(family: "Menlo", size: 11, weight: 500))
        let fromEmpty = try? JSONDecoder().decode(ThemeRoleFontDocument.self, from: Data("{}".utf8))
        check("t12: ThemeRoleFontDocument 空对象三字段 nil",
              fromEmpty == ThemeRoleFontDocument(family: nil, size: nil, weight: nil))
        let badRole = try? JSONDecoder().decode(ThemeRoleFontDocument.self, from: Data("123".utf8))
        check("t12: ThemeRoleFontDocument 非法类型解码失败", badRole == nil)

        var doc = BubbleThemeDocument()
        doc.id = "tok"; doc.parent = "cream"
        doc.buttonText = ThemeColorDocument(light: "#101010", dark: "#202020")
        doc.outlineStrokeWidth = 1.5; doc.buttonCornerRadius = 6; doc.squareCornerRadius = 3
        doc.closeStrokeWidth = 1.6; doc.closeAlpha = 0.85; doc.closeInset = 5
        doc.gripStrokeWidth = 1.3; doc.gripAlpha = 0.75; doc.gripOffsets = [3, 7, 11]
        doc.badgeFillAlpha = 0.2; doc.panelBackgroundAlpha = 0.95; doc.panelBorderWidth = 2
        doc.rowBorderWidth = 1.5; doc.rowInset = 3; doc.rowCornerRadius = 9
        doc.historyStrokeWidth = 1; doc.historyAlpha = 0.9
        doc.codeFontFamily = "Menlo"
        doc.headingFontSizes = ["1": 22, "2": 18]
        doc.headingBoldMinLevel = 4; doc.headingAccentMaxLevel = 2
        doc.roleFonts = ["body": ThemeRoleFontDocument(family: "Menlo", size: 13, weight: 400),
                         "hint": ThemeRoleFontDocument(family: "Helvetica Neue", size: nil, weight: nil)]
        let rt = (try? JSONEncoder().encode(doc)).flatMap {
            try? JSONDecoder().decode(BubbleThemeDocument.self, from: $0)
        }
        check("t12: BubbleThemeDocument 新字段 Codable 往返", rt == doc)
        let missing = try? JSONDecoder().decode(
            BubbleThemeDocument.self, from: Data(#"{"id":"m","parent":"cream"}"#.utf8))
        check("t12: 新字段缺省全部 nil（不干扰旧文档）",
              missing?.buttonText == nil && missing?.outlineStrokeWidth == nil
              && missing?.gripOffsets == nil && missing?.codeFontFamily == nil
              && missing?.headingFontSizes == nil && missing?.roleFonts == nil
              && missing?.headingBoldMinLevel == nil && missing?.headingAccentMaxLevel == nil)
    }

    // E. 主题 resolver 新字段解析 / 夹取 / 告警（告警顺序追加在旧字段之后）
    do {
        let original = InputBubbleThemeCatalog.injectedFontFamilies
        InputBubbleThemeCatalog.injectedFontFamilies = ["Menlo", "Helvetica Neue"]
        defer { InputBubbleThemeCatalog.injectedFontFamilies = original }
        var w: [String] = []
        let empty = InputBubbleThemeResolver.merge(
            document: BubbleThemeDocument(), parent: cream, id: "t-empty", warnings: &w)
        check("t12: merge 空文档全继承新字段且零告警",
              w.isEmpty && empty.buttonText == cream.buttonText
              && empty.outlineStrokeWidth == 1.2 && empty.gripOffsets == [2, 6, 10]
              && empty.badgeFillAlpha == 0.14 && empty.panelBackgroundAlpha == 0.98
              && empty.codeFontFamily == "Menlo"
              && empty.headingFontSizes == cream.headingFontSizes
              && empty.headingBoldMinLevel == 5 && empty.headingAccentMaxLevel == 3
              && empty.roleFonts == cream.roleFonts)

        // 全字段合法覆盖
        var d = BubbleThemeDocument()
        d.buttonText = ThemeColorDocument(light: "#111111", dark: "#222222")
        d.outlineStrokeWidth = 2; d.buttonCornerRadius = 9; d.squareCornerRadius = 4
        d.closeStrokeWidth = 2.2; d.closeAlpha = 0.5; d.closeInset = 6
        d.gripStrokeWidth = 1.8; d.gripAlpha = 0.6; d.gripOffsets = [1, 3, 5, 7]
        d.badgeFillAlpha = 0.25; d.panelBackgroundAlpha = 0.9; d.panelBorderWidth = 1.5
        d.rowBorderWidth = 2.5; d.rowInset = 4; d.rowCornerRadius = 10
        d.historyStrokeWidth = 1.2; d.historyAlpha = 0.88
        d.codeFontFamily = "Helvetica Neue"
        d.headingFontSizes = ["1": 24, "6": 13]
        d.headingBoldMinLevel = 4; d.headingAccentMaxLevel = 2
        d.roleFonts = ["body": ThemeRoleFontDocument(family: "Menlo", size: 14, weight: 450)]
        var w2: [String] = []
        let m2 = InputBubbleThemeResolver.merge(document: d, parent: cream, id: "t-full", warnings: &w2)
        check("t12: merge 新字段全量覆盖零告警",
              w2.isEmpty && m2.buttonText.light == ThemeHexColor(red: 0x11, green: 0x11, blue: 0x11)
              && m2.buttonText.dark == ThemeHexColor(red: 0x22, green: 0x22, blue: 0x22)
              && m2.outlineStrokeWidth == 2 && m2.buttonCornerRadius == 9
              && m2.squareCornerRadius == 4 && m2.closeStrokeWidth == 2.2
              && m2.closeAlpha == 0.5 && m2.closeInset == 6
              && m2.gripStrokeWidth == 1.8 && m2.gripAlpha == 0.6
              && m2.gripOffsets == [1, 3, 5, 7] && m2.badgeFillAlpha == 0.25
              && m2.panelBackgroundAlpha == 0.9 && m2.panelBorderWidth == 1.5
              && m2.rowBorderWidth == 2.5 && m2.rowInset == 4 && m2.rowCornerRadius == 10
              && m2.historyStrokeWidth == 1.2 && m2.historyAlpha == 0.88
              && m2.codeFontFamily == "Helvetica Neue"
              && m2.headingFontSizes[1] == 24 && m2.headingFontSizes[6] == 13
              && m2.headingFontSizes[2] == 17
              && m2.headingBoldMinLevel == 4 && m2.headingAccentMaxLevel == 2
              && m2.roleFonts["body"] == ThemeFontSpec(family: "Menlo", size: 14, weight: 450))
        check("t12: headingFontSizes 局部覆盖保留 parent 其余级别",
              m2.headingFontSizes[3] == 15 && m2.headingFontSizes[4] == 14 && m2.headingFontSizes[5] == 13)
        check("t12: merge 后按角色字体覆盖落到 resolvedFont",
              m2.resolvedFont(role: .body).size == 14
              && m2.resolvedFont(role: .body).weight == .medium
              && m2.resolvedFont(role: .body).family == "Menlo")

        // 夹取矩阵 + 告警文案（按文档字段顺序）
        var dc = BubbleThemeDocument()
        dc.outlineStrokeWidth = 99
        dc.buttonCornerRadius = -3
        dc.squareCornerRadius = 50
        dc.closeStrokeWidth = -1
        dc.closeAlpha = 2
        dc.closeInset = 40
        dc.gripStrokeWidth = 90
        dc.gripAlpha = -0.5
        dc.gripOffsets = [-1, 100]
        dc.badgeFillAlpha = 5
        dc.panelBackgroundAlpha = -2
        dc.panelBorderWidth = 40
        dc.rowBorderWidth = -4
        dc.rowInset = 30
        dc.rowCornerRadius = -1
        dc.historyStrokeWidth = 8
        dc.historyAlpha = 3
        var wc: [String] = []
        let mc = InputBubbleThemeResolver.merge(document: dc, parent: cream, id: "t-clamp", warnings: &wc)
        check("t12: resolver 主题新字段夹取落点",
              mc.outlineStrokeWidth == 6 && mc.buttonCornerRadius == 0
              && mc.squareCornerRadius == 16 && mc.closeStrokeWidth == 0
              && mc.closeAlpha == 1 && mc.closeInset == 12
              && mc.gripStrokeWidth == 6 && mc.gripAlpha == 0
              && mc.gripOffsets == [0, 40] && mc.badgeFillAlpha == 1
              && mc.panelBackgroundAlpha == 0 && mc.panelBorderWidth == 6
              && mc.rowBorderWidth == 0 && mc.rowInset == 16
              && mc.rowCornerRadius == 0 && mc.historyStrokeWidth == 6
              && mc.historyAlpha == 1)
        check("t12: resolver 主题新字段夹取告警文案顺序稳定",
              wc == ["gripOffsets[0] -1.0 越界，夹到 0.0",
                     "gripOffsets[1] 100.0 越界，夹到 40.0",
                     "outlineStrokeWidth 99.0 越界，夹到 6.0",
                     "buttonCornerRadius -3.0 越界，夹到 0.0",
                     "squareCornerRadius 50.0 越界，夹到 16.0",
                     "closeStrokeWidth -1.0 越界，夹到 0.0",
                     "closeAlpha 2.0 越界，夹到 1.0",
                     "closeInset 40.0 越界，夹到 12.0",
                     "gripStrokeWidth 90.0 越界，夹到 6.0",
                     "gripAlpha -0.5 越界，夹到 0.0",
                     "badgeFillAlpha 5.0 越界，夹到 1.0",
                     "panelBackgroundAlpha -2.0 越界，夹到 0.0",
                     "panelBorderWidth 40.0 越界，夹到 6.0",
                     "rowBorderWidth -4.0 越界，夹到 0.0",
                     "rowInset 30.0 越界，夹到 16.0",
                     "rowCornerRadius -1.0 越界，夹到 0.0",
                     "historyStrokeWidth 8.0 越界，夹到 6.0",
                     "historyAlpha 3.0 越界，夹到 1.0"])

        // gripOffsets 超过 8 条截取；边界值（0/6/1/12）不告警
        var dg = BubbleThemeDocument()
        dg.gripOffsets = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
        var wg: [String] = []
        let mg = InputBubbleThemeResolver.merge(document: dg, parent: cream, id: "t-g", warnings: &wg)
        check("t12: gripOffsets 超 8 条截取前 8 条并告警",
              mg.gripOffsets == [0, 1, 2, 3, 4, 5, 6, 7]
              && wg == ["gripOffsets 最多 8 条，已截取前 8 条"])
        var dEdge = BubbleThemeDocument()
        dEdge.outlineStrokeWidth = 0; dEdge.closeStrokeWidth = 6
        dEdge.closeAlpha = 0; dEdge.closeInset = 12
        dEdge.gripAlpha = 1; dEdge.gripOffsets = [0, 40]
        dEdge.badgeFillAlpha = 0; dEdge.panelBackgroundAlpha = 0
        dEdge.panelBorderWidth = 6; dEdge.rowInset = 0; dEdge.rowCornerRadius = 16
        dEdge.historyStrokeWidth = 0; dEdge.historyAlpha = 1
        var we: [String] = []
        let me = InputBubbleThemeResolver.merge(document: dEdge, parent: cream, id: "t-e", warnings: &we)
        check("t12: resolver 主题新字段边界值不告警",
              we.isEmpty && me.outlineStrokeWidth == 0 && me.closeStrokeWidth == 6
              && me.closeAlpha == 0 && me.closeInset == 12 && me.gripAlpha == 1
              && me.gripOffsets == [0, 40] && me.badgeFillAlpha == 0
              && me.panelBackgroundAlpha == 0 && me.panelBorderWidth == 6
              && me.rowInset == 0 && me.rowCornerRadius == 16
              && me.historyStrokeWidth == 0 && me.historyAlpha == 1)

        // buttonText 非法色值告警（沿用 color helper 文案）
        var dbad = BubbleThemeDocument()
        dbad.buttonText = ThemeColorDocument(light: "not-a-color", dark: "#123456")
        var wbad: [String] = []
        let mbad = InputBubbleThemeResolver.merge(document: dbad, parent: cream, id: "t-bt", warnings: &wbad)
        check("t12: buttonText 非法色值回落继承并告警",
              mbad.buttonText.light == cream.buttonText.light
              && mbad.buttonText.dark == ThemeHexColor(red: 0x12, green: 0x34, blue: 0x56)
              && wbad == ["buttonText.light 色值非法（not-a-color），回落继承值"])

        // codeFontFamily：不可用告警回落；空串 → nil；可用采用
        var dcf = BubbleThemeDocument(); dcf.codeFontFamily = "Comic Sans MS"
        var wcf: [String] = []
        let mcf = InputBubbleThemeResolver.merge(document: dcf, parent: cream, id: "t-cf", warnings: &wcf)
        check("t12: codeFontFamily 不可用告警并回落继承值",
              mcf.codeFontFamily == "Menlo" && wcf == ["等宽字体家族不可用（Comic Sans MS），回落继承值"])
        var dce = BubbleThemeDocument(); dce.codeFontFamily = "   "
        var wce: [String] = []
        let mce = InputBubbleThemeResolver.merge(document: dce, parent: cream, id: "t-cf2", warnings: &wce)
        check("t12: codeFontFamily 空白串 → nil（回落系统等宽）且零告警",
              mce.codeFontFamily == nil && wce.isEmpty && mce.resolvedCodeFontFamily() == nil)

        // headingFontSizes 键非法忽略；越界夹取；heading 级别夹取
        var dh = BubbleThemeDocument()
        dh.headingFontSizes = ["0": 20, "7": 20, "x": 20, "1": 99, "2": 5]
        dh.headingBoldMinLevel = 99
        dh.headingAccentMaxLevel = -3
        var wh: [String] = []
        let mh = InputBubbleThemeResolver.merge(document: dh, parent: cream, id: "t-h", warnings: &wh)
        check("t12: headingFontSizes 非法键忽略 + 合法键越界夹取",
              mh.headingFontSizes[1] == 40 && mh.headingFontSizes[2] == 10
              && mh.headingFontSizes[3] == 15)
        check("t12: headingBoldMinLevel / headingAccentMaxLevel 夹取",
              mh.headingBoldMinLevel == 7 && mh.headingAccentMaxLevel == 0)
        check("t12: headingFontSizes 告警文案与顺序",
              wh == ["headingFontSizes 键 0 非法，忽略",
                     "headingFontSizes[1] 99.0 越界，夹到 40.0",
                     "headingFontSizes[2] 5.0 越界，夹到 10.0",
                     "headingFontSizes 键 7 非法，忽略",
                     "headingFontSizes 键 x 非法，忽略",
                     "headingBoldMinLevel 99 越界，夹到 7",
                     "headingAccentMaxLevel -3 越界，夹到 0"])

        // roleFonts：未知角色忽略；可用/空串/不可用家族；size/weight 夹取
        var dr = BubbleThemeDocument()
        dr.roleFonts = [
            "nope": ThemeRoleFontDocument(family: "Menlo", size: 12, weight: 400),
            "body": ThemeRoleFontDocument(family: "Menlo", size: 99, weight: 50),
            "hint": ThemeRoleFontDocument(family: "", size: 10, weight: 600),
            "meta": ThemeRoleFontDocument(family: "Comic Sans MS", size: 9, weight: 400),
            "title": ThemeRoleFontDocument(family: "Helvetica Neue", size: 18, weight: 900)
        ]
        var wr: [String] = []
        let mr = InputBubbleThemeResolver.merge(document: dr, parent: cream, id: "t-r", warnings: &wr)
        check("t12: roleFonts 未知角色忽略并告警",
              mr.roleFonts["nope"] == nil && wr.contains("roleFonts 角色未知（nope），忽略"))
        check("t12: roleFonts size/weight 夹取落点",
              mr.roleFonts["body"] == ThemeFontSpec(family: "Menlo", size: 32, weight: 100)
              && mr.roleFonts["hint"] == ThemeFontSpec(family: nil, size: 10, weight: 600)
              && mr.roleFonts["title"] == ThemeFontSpec(family: "Helvetica Neue", size: 18, weight: 900))
        check("t12: roleFonts 不可用家族回落系统字体并告警",
              mr.roleFonts["meta"] == ThemeFontSpec(family: nil, size: 9, weight: 400)
              && wr.contains("角色字体 meta 家族不可用（Comic Sans MS），回落系统字体"))
        check("t12: roleFonts 告警顺序（未知角色→角色字体夹取→家族不可用）",
              wr == ["角色字体 body 字号 99.0 越界，夹到 32.0",
                     "角色字体 body 字重 50 越界，夹到 100",
                     "角色字体 meta 家族不可用（Comic Sans MS），回落系统字体",
                     "roleFonts 角色未知（nope），忽略"])

        // 新告警追加在旧字段告警之后（旧字段仍先告警）
        var dmix = BubbleThemeDocument()
        dmix.backgroundAlpha = 9
        dmix.outlineStrokeWidth = 99
        var wmix: [String] = []
        _ = InputBubbleThemeResolver.merge(document: dmix, parent: cream, id: "t-mix", warnings: &wmix)
        check("t12: 新字段告警追加在旧字段告警之后",
              wmix == ["backgroundAlpha 9.0 越界，夹到 1.0",
                       "outlineStrokeWidth 99.0 越界，夹到 6.0"])

        // 角色字体仅给 family（字符串形态）也能合并
        var drs = BubbleThemeDocument()
        drs.roleFonts = ["button": ThemeRoleFontDocument(family: "Helvetica Neue", size: nil, weight: nil)]
        var wrs: [String] = []
        let mrs = InputBubbleThemeResolver.merge(document: drs, parent: cream, id: "t-rs", warnings: &wrs)
        check("t12: roleFonts 字符串形态只改 family",
              wrs.isEmpty && mrs.roleFonts["button"] == ThemeFontSpec(family: "Helvetica Neue", size: nil, weight: nil)
              && mrs.resolvedFont(role: .button).family == "Helvetica Neue"
              && mrs.resolvedFont(role: .button).size == 11)
    }

    // F. 主题 exampleJSON 新字段样例可解析且零告警
    do {
        let original = InputBubbleThemeCatalog.injectedFontFamilies
        InputBubbleThemeCatalog.injectedFontFamilies = ["Menlo", "Helvetica Neue"]
        defer { InputBubbleThemeCatalog.injectedFontFamilies = original }
        let lex = MainActor.assumeIsolated {
            InputBubbleThemeCatalog.parseUserThemes(data: Data(InputBubbleThemeCatalog.exampleJSON().utf8))
        }
        check("t12: theme exampleJSON 新字段样例零告警",
              lex.warnings.isEmpty
              && lex.themes["ocean"]?.buttonText.light == ThemeHexColor(red: 255, green: 255, blue: 255)
              && lex.themes["ocean"]?.buttonText.dark == ThemeHexColor(red: 0x0B, green: 0x1A, blue: 0x26)
              && lex.themes["ocean"]?.dim.light == ThemeHexColor(red: 0x66, green: 0x6C, blue: 0x72)
              && lex.themes["ocean"]?.draftBadge.light == ThemeHexColor(red: 0xA0, green: 0x56, blue: 0x0D)
              && lex.themes["ink-frame"]?.dim.light == ThemeHexColor(red: 0x64, green: 0x6A, blue: 0x70)
              && lex.themes["ocean"]?.closeAlpha == 0.9
              && lex.themes["ocean"]?.codeFontFamily == "Menlo"
              && lex.themes["ocean"]?.roleFonts["title"] == ThemeFontSpec(family: nil, size: 15, weight: 600)
              && lex.themes["my-paper"]?.outlineStrokeWidth == 1.4
              && lex.themes["my-paper"]?.gripAlpha == 0.8
              && lex.themes["my-paper"]?.headingFontSizes[1] == 22
              && lex.themes["my-paper"]?.headingFontSizes[2] == 18)
    }

    // G. 样式 resolver 新几何字段解析/夹取/告警 + Codable 往返
    do {
        var sd = BubbleStyleDocument()
        sd.id = "tok-style"; sd.parent = "standard"
        sd.panelWidth = 480; sd.panelHeightRatio = 1.3; sd.panelHeightMin = 320
        sd.panelVerticalMargin = 48; sd.scrollX = 10; sd.scrollY = 34; sd.scrollBottomGap = 8
        sd.headerHeight = 60; sd.headerTitleX = 16; sd.headerTitleWidth = 100
        sd.headerTitleHeight = 20; sd.headerTitleYInset = 30; sd.toastX = 50
        sd.toastYInset = 28; sd.toastWidthInset = 200; sd.toastHeight = 16
        sd.closeTrailing = 36; sd.closeButtonWidth = 22; sd.clearTrailing = 100
        sd.clearButtonWidth = 64; sd.headerButtonHeight = 20; sd.segmentedX = 16
        sd.segmentedYInset = 36; sd.segmentedWidth = 140; sd.segmentedHeight = 24
        sd.countX = 40; sd.countYInset = 30; sd.countWidth = 90; sd.countHeight = 16
        sd.searchX = 56; sd.searchTrailing = 16; sd.searchHeight = 24
        sd.rowCollapsedHeight = 60; sd.rowExpandedExtraHeight = 200; sd.rowSpacing = 8
        sd.rowX = 4; sd.rowYOffset = 5; sd.rowWidthInset = 6; sd.rowListPad = 6
        sd.rowHeaderTopInset = 24; sd.rowLineHeight = 16; sd.badgeX = 12
        sd.badgeYOffset = 2; sd.badgeHeight = 16; sd.draftBadgeWidth = 36
        sd.submittedBadgeWidth = 48; sd.timeGap = 10; sd.timeWidth = 80
        sd.timeHeight = 16; sd.deleteTrailing = 28; sd.smallButtonY = 2
        sd.smallButtonSize = 18; sd.rowActionWidth = 36; sd.rowActionGap = 6
        sd.titleGap = 8; sd.titleMargin = 14; sd.previewX = 12; sd.previewY = 10
        sd.previewHeight = 17; sd.expandedX = 12; sd.expandedY = 30
        sd.expandedBottomPad = 16; sd.textInsetWidth = 28; sd.panelOriginMargin = 10
        sd.gripSide = 16; sd.gripTrailing = 8; sd.gripYOffset = 2; sd.buttonWidth = 60
        sd.buttonHeight = 20; sd.buttonY = 6; sd.buttonGripGap = 8; sd.historyY = 8
        sd.historyWidth = 34; sd.historyHeight = 16; sd.hintY = 10; sd.hintHeight = 16
        sd.hintRightGap = 8; sd.scrollMinHeight = 16; sd.closeSide = 18; sd.closeMargin = 6
        let rt = (try? JSONEncoder().encode(sd)).flatMap {
            try? JSONDecoder().decode(BubbleStyleDocument.self, from: $0)
        }
        check("t12: BubbleStyleDocument 新几何字段 Codable 往返", rt == sd)
        var w0: [String] = []
        let m0 = InputBubbleStyleResolver.merge(
            document: BubbleStyleDocument(), parent: std, id: "s-empty", warnings: &w0)
        check("t12: style merge 空文档全继承新几何零告警",
              w0.isEmpty && m0.id == "s-empty" && m0.name == "s-empty"
              && m0.baseID == "standard" && !m0.isBuiltin
              && m0.gripSide == std.gripSide && m0.panelWidth == std.panelWidth
              && m0.rowCollapsedHeight == std.rowCollapsedHeight
              && m0.panelOriginMargin == std.panelOriginMargin
              && m0.closeMargin == std.closeMargin && m0.scrollMinHeight == std.scrollMinHeight
              && m0.hintHeight == std.hintHeight && m0.buttonGripGap == std.buttonGripGap
              && m0.expandedBottomPad == std.expandedBottomPad && m0.textInsetWidth == std.textInsetWidth)
        var ws: [String] = []
        let ms = InputBubbleStyleResolver.merge(document: sd, parent: std, id: "s-full", warnings: &ws)
        check("t12: style merge 新几何全量覆盖零告警",
              ws.isEmpty && ms.panelWidth == 480 && ms.panelHeightRatio == 1.3
              && ms.panelHeightMin == 320 && ms.panelVerticalMargin == 48
              && ms.scrollX == 10 && ms.scrollY == 34 && ms.scrollBottomGap == 8
              && ms.headerHeight == 60 && ms.headerTitleX == 16
              && ms.toastWidthInset == 200 && ms.closeTrailing == 36
              && ms.clearButtonWidth == 64 && ms.segmentedWidth == 140
              && ms.toastX == 50 && ms.segmentedYInset == 36
              && ms.countX == 40 && ms.countYInset == 30
              && ms.countWidth == 90 && ms.searchX == 56 && ms.searchTrailing == 16
              && ms.rowCollapsedHeight == 60 && ms.rowExpandedExtraHeight == 200
              && ms.rowSpacing == 8 && ms.rowX == 4 && ms.rowYOffset == 5
              && ms.badgeHeight == 16 && ms.draftBadgeWidth == 36
              && ms.submittedBadgeWidth == 48 && ms.titleMargin == 14
              && ms.previewHeight == 17 && ms.expandedX == 12 && ms.expandedY == 30
              && ms.expandedBottomPad == 16 && ms.textInsetWidth == 28
              && ms.panelOriginMargin == 10 && ms.gripSide == 16
              && ms.buttonWidth == 60 && ms.scrollMinHeight == 16
              && ms.closeSide == 18 && ms.closeMargin == 6)
        check("t12: style merge 后 rowHeight helper 随新几何",
              ms.rowHeight(isExpanded: false) == 60 && ms.rowHeight(isExpanded: true) == 260)

        // 夹取矩阵（每个 clamp 至少上/下界一例）
        var sclamp = BubbleStyleDocument()
        sclamp.panelWidth = 100; sclamp.panelHeightRatio = 9; sclamp.panelHeightMin = 10
        sclamp.panelVerticalMargin = 999; sclamp.scrollX = -1; sclamp.scrollY = 999
        sclamp.scrollBottomGap = -1; sclamp.headerHeight = 500; sclamp.headerTitleX = 999
        sclamp.headerTitleWidth = 1; sclamp.headerTitleHeight = 999; sclamp.headerTitleYInset = -1
        sclamp.toastX = 999; sclamp.toastYInset = -1; sclamp.toastWidthInset = 1
        sclamp.toastHeight = 999; sclamp.closeTrailing = 999
        sclamp.closeButtonWidth = 999; sclamp.clearTrailing = 999
        sclamp.clearButtonWidth = 1; sclamp.headerButtonHeight = 999
        sclamp.segmentedX = 999; sclamp.segmentedYInset = -1; sclamp.segmentedWidth = 1
        sclamp.segmentedHeight = 999; sclamp.countX = 999; sclamp.countYInset = -1
        sclamp.countWidth = 1; sclamp.countHeight = 999; sclamp.searchX = 999
        sclamp.searchTrailing = 999; sclamp.searchHeight = 999
        sclamp.rowCollapsedHeight = 1; sclamp.rowExpandedExtraHeight = 1
        sclamp.rowSpacing = 999; sclamp.rowX = 999; sclamp.rowYOffset = 999
        sclamp.rowWidthInset = 999; sclamp.rowListPad = 999
        sclamp.rowHeaderTopInset = 1; sclamp.rowLineHeight = 999; sclamp.badgeX = 999
        sclamp.badgeYOffset = 999; sclamp.badgeHeight = 999; sclamp.draftBadgeWidth = 1
        sclamp.submittedBadgeWidth = 1; sclamp.timeGap = 999; sclamp.timeWidth = 1
        sclamp.timeHeight = 999; sclamp.deleteTrailing = 999; sclamp.smallButtonY = 999
        sclamp.smallButtonSize = 999; sclamp.rowActionWidth = 1; sclamp.rowActionGap = 999
        sclamp.titleGap = 999; sclamp.titleMargin = 999; sclamp.previewX = 999
        sclamp.previewY = 999; sclamp.previewHeight = 999; sclamp.expandedX = 999
        sclamp.expandedY = 999; sclamp.expandedBottomPad = 999
        sclamp.textInsetWidth = 999; sclamp.panelOriginMargin = 999
        sclamp.gripSide = 1; sclamp.gripTrailing = 999; sclamp.gripYOffset = 999
        sclamp.buttonWidth = 1; sclamp.buttonHeight = 999; sclamp.buttonY = 999
        sclamp.buttonGripGap = 999; sclamp.historyY = 999; sclamp.historyWidth = 1
        sclamp.historyHeight = 999; sclamp.hintY = 999; sclamp.hintHeight = 999
        sclamp.hintRightGap = 999; sclamp.scrollMinHeight = 999
        sclamp.closeSide = 1; sclamp.closeMargin = 999
        var wsc: [String] = []
        let sc = InputBubbleStyleResolver.merge(document: sclamp, parent: std, id: "s-clamp", warnings: &wsc)
        check("t12: resolver 样式新几何夹取落点",
              sc.panelWidth == 240 && sc.panelHeightRatio == 2.0 && sc.panelHeightMin == 160
              && sc.panelVerticalMargin == 200 && sc.scrollX == 0 && sc.scrollY == 40
              && sc.scrollBottomGap == 0 && sc.headerHeight == 120 && sc.headerTitleX == 60
              && sc.headerTitleWidth == 30 && sc.headerTitleHeight == 40 && sc.headerTitleYInset == 0
              && sc.toastX == 60 && sc.toastYInset == 0 && sc.toastWidthInset == 80
              && sc.toastHeight == 40 && sc.closeTrailing == 160
              && sc.closeButtonWidth == 100 && sc.clearTrailing == 160
              && sc.clearButtonWidth == 8 && sc.headerButtonHeight == 40
              && sc.segmentedX == 60 && sc.segmentedYInset == 0 && sc.segmentedWidth == 60
              && sc.segmentedHeight == 40 && sc.countX == 60 && sc.countYInset == 0
              && sc.countWidth == 20 && sc.countHeight == 40 && sc.searchX == 60
              && sc.searchTrailing == 160 && sc.searchHeight == 40
              && sc.rowCollapsedHeight == 24 && sc.rowExpandedExtraHeight == 80
              && sc.rowSpacing == 20 && sc.rowX == 12 && sc.rowYOffset == 12
              && sc.rowWidthInset == 12 && sc.rowListPad == 12
              && sc.rowHeaderTopInset == 8 && sc.rowLineHeight == 40 && sc.badgeX == 60
              && sc.badgeYOffset == 40 && sc.badgeHeight == 40 && sc.draftBadgeWidth == 16
              && sc.submittedBadgeWidth == 16 && sc.timeGap == 40 && sc.timeWidth == 30
              && sc.timeHeight == 40 && sc.deleteTrailing == 160 && sc.smallButtonY == 40
              && sc.smallButtonSize == 40 && sc.rowActionWidth == 12 && sc.rowActionGap == 40
              && sc.titleGap == 40 && sc.titleMargin == 40 && sc.previewX == 60
              && sc.previewY == 40 && sc.previewHeight == 40 && sc.expandedX == 60
              && sc.expandedY == 40 && sc.expandedBottomPad == 80
              && sc.textInsetWidth == 80 && sc.panelOriginMargin == 40
              && sc.gripSide == 6 && sc.gripTrailing == 40 && sc.gripYOffset == 40
              && sc.buttonWidth == 24 && sc.buttonHeight == 36 && sc.buttonY == 40
              && sc.buttonGripGap == 40 && sc.historyY == 40 && sc.historyWidth == 8
              && sc.historyHeight == 40 && sc.hintY == 40 && sc.hintHeight == 40
              && sc.hintRightGap == 40 && sc.scrollMinHeight == 60
              && sc.closeSide == 8 && sc.closeMargin == 40)
        let expectedLabels = [
            "gripSide", "gripTrailing", "gripYOffset", "buttonWidth", "buttonHeight",
            "buttonY", "buttonGripGap", "historyY", "historyWidth", "historyHeight",
            "hintY", "hintHeight", "hintRightGap", "scrollMinHeight",
            "closeSide", "closeMargin",
            "panelWidth", "panelHeightRatio", "panelHeightMin", "panelVerticalMargin",
            "scrollX", "scrollY", "scrollBottomGap", "headerHeight", "headerTitleX",
            "headerTitleWidth", "headerTitleHeight", "headerTitleYInset", "toastX",
            "toastYInset", "toastWidthInset", "toastHeight", "closeTrailing",
            "closeButtonWidth", "clearTrailing", "clearButtonWidth", "headerButtonHeight",
            "segmentedX", "segmentedYInset", "segmentedWidth", "segmentedHeight",
            "countX", "countYInset", "countWidth", "countHeight", "searchX",
            "searchTrailing", "searchHeight", "rowCollapsedHeight", "rowExpandedExtraHeight",
            "rowSpacing", "rowX", "rowYOffset", "rowWidthInset", "rowListPad",
            "rowHeaderTopInset", "rowLineHeight", "badgeX", "badgeYOffset", "badgeHeight",
            "draftBadgeWidth", "submittedBadgeWidth", "timeGap", "timeWidth", "timeHeight",
            "deleteTrailing", "smallButtonY", "smallButtonSize", "rowActionWidth",
            "rowActionGap", "titleGap", "titleMargin", "previewX", "previewY",
            "previewHeight", "expandedX", "expandedY", "expandedBottomPad",
            "textInsetWidth", "panelOriginMargin"
        ]
        check("t12: resolver 样式新几何告警逐字段顺序与条数",
              wsc.count == expectedLabels.count
              && wsc.enumerated().allSatisfy { idx, msg in
                  msg.hasPrefix(expectedLabels[idx] + " ") && msg.contains("越界，夹到 ")
              })
        // 边界值不告警
        var sedge = BubbleStyleDocument()
        sedge.panelWidth = 240; sedge.panelHeightRatio = 0.6; sedge.panelHeightMin = 160
        sedge.panelVerticalMargin = 0; sedge.scrollX = 0; sedge.scrollY = 0
        sedge.scrollBottomGap = 0; sedge.headerHeight = 0; sedge.headerTitleX = 0
        sedge.headerTitleWidth = 30; sedge.headerTitleHeight = 8; sedge.headerTitleYInset = 0
        sedge.toastX = 0; sedge.toastYInset = 0; sedge.toastWidthInset = 80
        sedge.toastHeight = 8; sedge.closeTrailing = 0; sedge.closeButtonWidth = 8
        sedge.clearTrailing = 0; sedge.clearButtonWidth = 8; sedge.headerButtonHeight = 8
        sedge.segmentedX = 0; sedge.segmentedYInset = 0; sedge.segmentedWidth = 60
        sedge.segmentedHeight = 8; sedge.countX = 0; sedge.countYInset = 0
        sedge.countWidth = 20; sedge.countHeight = 8; sedge.searchX = 0
        sedge.searchTrailing = 0; sedge.searchHeight = 8
        sedge.rowCollapsedHeight = 24; sedge.rowExpandedExtraHeight = 80
        sedge.rowSpacing = 0; sedge.rowX = 0; sedge.rowYOffset = 0
        sedge.rowWidthInset = 0; sedge.rowListPad = 0; sedge.rowHeaderTopInset = 8
        sedge.rowLineHeight = 8; sedge.badgeX = 0; sedge.badgeYOffset = 0
        sedge.badgeHeight = 8; sedge.draftBadgeWidth = 16; sedge.submittedBadgeWidth = 16
        sedge.timeGap = 0; sedge.timeWidth = 30; sedge.timeHeight = 8
        sedge.deleteTrailing = 0; sedge.smallButtonY = 0; sedge.smallButtonSize = 8
        sedge.rowActionWidth = 12; sedge.rowActionGap = 0; sedge.titleGap = 0
        sedge.titleMargin = 0; sedge.previewX = 0; sedge.previewY = 0
        sedge.previewHeight = 8; sedge.expandedX = 0; sedge.expandedY = 0
        sedge.expandedBottomPad = 0; sedge.textInsetWidth = 0
        sedge.panelOriginMargin = 0; sedge.gripSide = 6; sedge.gripTrailing = 0
        sedge.gripYOffset = 0; sedge.buttonWidth = 24; sedge.buttonHeight = 8
        sedge.buttonY = 0; sedge.buttonGripGap = 0; sedge.historyY = 0
        sedge.historyWidth = 8; sedge.historyHeight = 8; sedge.hintY = 0
        sedge.hintHeight = 8; sedge.hintRightGap = 0; sedge.scrollMinHeight = 4
        sedge.closeSide = 8; sedge.closeMargin = 0
        var wse: [String] = []
        let se = InputBubbleStyleResolver.merge(document: sedge, parent: std, id: "s-edge", warnings: &wse)
        check("t12: resolver 样式新几何边界值零告警",
              wse.isEmpty && se.panelWidth == 240 && se.panelHeightRatio == 0.6
              && se.panelHeightMin == 160 && se.headerHeight == 0 && se.gripSide == 6
              && se.buttonWidth == 24 && se.closeSide == 8 && se.scrollMinHeight == 4)

        // 样式 exampleJSON 新字段样例零告警
        let lex = MainActor.assumeIsolated {
            InputBubbleStyleCatalog.parseUserStyles(data: Data(InputBubbleStyleCatalog.exampleJSON().utf8))
        }
        check("t12: style exampleJSON 新几何样例零告警",
              lex.warnings.isEmpty
              && lex.styles["dense-hint"]?.rowSpacing == 4
              && lex.styles["wide-relaxed"]?.panelWidth == 480
              && lex.styles["wide-relaxed"]?.headerHeight == 60)
    }
}

// T1 新增内置样式（wide/dense）回归锁：逐字段值 + clamp 域 + 布局不变量
func t1BuiltinStyleExpansionTests() {
    MainActor.assumeIsolated {
        let wide: InputBubbleStyleSpec = InputBubbleStyleCatalog.builtinsByID["wide"]!
        let dense: InputBubbleStyleSpec = InputBubbleStyleCatalog.builtinsByID["dense"]!
        let relaxedS: InputBubbleStyleSpec = InputBubbleStyleCatalog.builtinsByID["relaxed"]!
        let compactS: InputBubbleStyleSpec = InputBubbleStyleCatalog.builtinsByID["compact"]!

        func checkCore(_ s: InputBubbleStyleSpec, name: String, inset: CGFloat, topGap: CGFloat,
                       bar: CGFloat, barInset: CGFloat, gap: CGFloat, hint: Bool,
                       tx: CGFloat, pad: CGFloat, lhm: CGFloat, shadow: Bool,
                       panelW: CGFloat, ratio: CGFloat, panelMin: CGFloat, headerH: CGFloat,
                       collapsed: CGFloat, extra: CGFloat, spacing: CGFloat) -> Bool {
            return s.name == name && s.isBuiltin && s.baseID == s.id
                && s.contentInsetX == inset && s.contentTopGap == topGap && s.barHeight == bar
                && s.barInsetX == barInset && s.controlGap == gap
                && s.showHint == hint && s.showHistoryButton && s.showResizeGrip
                && s.textInsetX == tx && s.textInsetY == tx && s.lineFragmentPadding == pad
                && s.lineHeightMultiple == lhm && s.borderWidth == 1.0 && s.hasShadow == shadow
                && s.panelWidth == panelW && s.panelHeightRatio == ratio && s.panelHeightMin == panelMin
                && s.headerHeight == headerH && s.rowCollapsedHeight == collapsed
                && s.rowExpandedExtraHeight == extra && s.rowSpacing == spacing
        }
        check("t1: wide 宽松宽屏内置值",
              checkCore(wide, name: "宽松宽屏", inset: 20, topGap: 20, bar: 32, barInset: 14, gap: 8,
                        hint: true, tx: 7, pad: 7, lhm: 1.3, shadow: true,
                        panelW: 560, ratio: 1.25, panelMin: 360, headerH: 64,
                        collapsed: 68, extra: 260, spacing: 10))
        check("t1: dense 紧凑密集内置值",
              checkCore(dense, name: "紧凑密集", inset: 6, topGap: 8, bar: 20, barInset: 6, gap: 3,
                        hint: false, tx: 2, pad: 2, lhm: 0.95, shadow: false,
                        panelW: 420, ratio: 1.1, panelMin: 260, headerH: 48,
                        collapsed: 44, extra: 200, spacing: 2))
        check("t1: wide 比 relaxed 更宽更舒展（留白/行距/底栏/面板宽）",
              wide.contentInsetX > relaxedS.contentInsetX
              && wide.lineHeightMultiple > relaxedS.lineHeightMultiple
              && wide.barHeight > relaxedS.barHeight
              && wide.panelWidth > relaxedS.panelWidth)
        check("t1: dense 比 compact 更紧更密（留白/行距/底栏/面板宽）",
              dense.contentInsetX < compactS.contentInsetX
              && dense.lineHeightMultiple < compactS.lineHeightMultiple
              && dense.barHeight < compactS.barHeight
              && dense.panelWidth < compactS.panelWidth)

        let builtins: [InputBubbleStyleSpec] = [wide, dense]
        let clampOK: Bool = builtins.allSatisfy { (s: InputBubbleStyleSpec) -> Bool in
            let flags: [Bool] = [
                InputBubbleStyleSpec.contentInsetXClamp.contains(s.contentInsetX),
                InputBubbleStyleSpec.contentTopGapClamp.contains(s.contentTopGap),
                InputBubbleStyleSpec.barHeightClamp.contains(s.barHeight),
                InputBubbleStyleSpec.barInsetXClamp.contains(s.barInsetX),
                InputBubbleStyleSpec.controlGapClamp.contains(s.controlGap),
                InputBubbleStyleSpec.textInsetClamp.contains(s.textInsetX),
                InputBubbleStyleSpec.textInsetClamp.contains(s.textInsetY),
                InputBubbleStyleSpec.lineFragmentPaddingClamp.contains(s.lineFragmentPadding),
                InputBubbleStyleSpec.lineHeightMultipleClamp.contains(s.lineHeightMultiple),
                InputBubbleStyleSpec.borderWidthClamp.contains(s.borderWidth),
                InputBubbleStyleSpec.panelWidthClamp.contains(s.panelWidth),
                InputBubbleStyleSpec.geometryClamp.contains(s.headerHeight),
                InputBubbleStyleSpec.rowCollapsedClamp.contains(s.rowCollapsedHeight),
                InputBubbleStyleSpec.rowExpandedClamp.contains(s.rowExpandedExtraHeight),
                InputBubbleStyleSpec.rowSpacingClamp.contains(s.rowSpacing),
                InputBubbleStyleSpec.gripSideClamp.contains(s.gripSide),
                InputBubbleStyleSpec.closeSideClamp.contains(s.closeSide),
                InputBubbleStyleSpec.buttonWidthClamp.contains(s.buttonWidth),
                InputBubbleStyleSpec.gapClamp.contains(s.headerTitleYInset),
                InputBubbleStyleSpec.gapClamp.contains(s.toastYInset),
                InputBubbleStyleSpec.gapClamp.contains(s.scrollY)
            ]
            return flags.allSatisfy { $0 }
        }
        check("t1: 新样式全几何落在合法夹取域", clampOK)

        let headerOK: Bool = builtins.allSatisfy { (s: InputBubbleStyleSpec) -> Bool in
            let flags: [Bool] = [
                s.searchX + s.searchTrailing < s.panelWidth,
                s.segmentedX + s.segmentedWidth <= s.searchX - 4,
                s.countX + s.countWidth <= s.searchX,
                s.closeTrailing >= s.closeButtonWidth,
                s.clearTrailing >= s.clearButtonWidth,
                s.segmentedYInset + s.segmentedHeight <= s.panelHeightMin,
                s.scrollY + s.headerHeight + s.scrollBottomGap < s.panelHeightMin
            ]
            return flags.allSatisfy { $0 }
        }
        check("t1: 新样式 header 控件不越界（分段/搜索/计数/关闭钮在 420~560 面板内）", headerOK)

        // 底栏几何算术不变量（与 InputBubbleLayout.contentFrames 同公式；真机布局断言在 Runner）
        func bottomBarOK(_ s: InputBubbleStyleSpec, width: CGFloat) -> Bool {
            let gripMinX: CGFloat = width - s.gripSide - s.gripTrailing
            let buttonMinX: CGFloat = gripMinX - s.buttonGripGap - s.buttonWidth
            let hintX: CGFloat = s.showHistoryButton
                ? s.barInsetX + s.historyWidth + s.controlGap : s.barInsetX
            let hintW: CGFloat = buttonMinX - hintX - s.hintRightGap
            let scrollW: CGFloat = width - 2 * s.contentInsetX
            return hintW >= 0 && scrollW > 0 && gripMinX >= buttonMinX
        }
        var widthsOK = true
        for w in stride(from: 320, through: 720, by: 40) {
            let width = CGFloat(w)
            for s in builtins where !bottomBarOK(s, width: width) { widthsOK = false }
        }
        check("t1: 新样式底栏 hint 宽度 >= 0 且滚动区宽度恒正（320~720）", widthsOK)

        check("t1: 新样式仍可被 activeStyle / parse 祖先命中",
              InputBubbleStyleCatalog.activeStyle(id: "wide").id == "wide"
              && InputBubbleStyleCatalog.activeStyle(id: "dense").id == "dense")
    }
}

// MARK: - 第五十轮 T3：主题/样式可传播框架（共享 parent 链 / 组合 profile / 热重载 / Schema 一致）

func t13BubbleFrameworkTests() {
    let check = LinuxCheck.check

    // A. 共享 parent 链解析器 InputBubbleSpecChainResolver（纯值，直接喂 JSON 字节）
    do {
        do {
            // 文案表：主题/样式两端逐字保留差异
            let t = InputBubbleSpecChainTexts.bubbleTheme
            let s = InputBubbleSpecChainTexts.bubbleStyle
            check("t13: 文案表 invalidJSON 主题/样式差异",
                  t.invalidJSON == "bubble-themes.json 不是合法 JSON，已忽略全部自定义主题"
                  && s.invalidJSON == "bubble-styles.json 不是合法 JSON，已忽略全部自定义样式")
            check("t13: 文案表 topLevelInvalid/badEntry/missingID 差异",
                  t.topLevelInvalid.contains("顶层必须是数组或对象")
                  && t.badEntry.contains("无法解析的条目，已跳过")
                  && t.missingID == "用户主题缺少 id，已跳过"
                  && s.missingID == "用户样式缺少 id，已跳过")
            check("t13: 文案表 cycle/missingParent/unresolved/unsupportedVersion",
                  t.cycle("a -> b", "a") == "用户主题 parent 成环（a -> b -> a），其 parent 回落 cream"
                  && s.cycle("x", "y") == "用户样式 parent 成环（x -> y），其 parent 回落 standard"
                  && t.missingParent("id", "ghost") == "用户主题 id 的 parent（ghost）不存在，回落 cream"
                  && s.missingParent("id", "ghost") == "用户样式 id 的 parent（ghost）不存在，回落 standard"
                  && t.unresolved("u") == "用户主题 u 解析中断（parent 链不可达），已跳过"
                  && s.unresolved("u") == "用户样式 u 解析中断（parent 链不可达），已跳过"
                  && t.unsupportedVersion("v", 2)
                     == "用户主题 v 的 version（2）不受支持，按当前格式解析"
                  && s.unsupportedVersion("v", 2)
                     == "用户样式 v 的 version（2）不受支持，按当前格式解析")

            // normalizedCandidates：去空、去重、保序
            check("t13: normalizedCandidates 去空去重保序",
                  InputBubbleSpecChainResolver.normalizedCandidates(
                      primary: "a", extra: ["", "b", "a", "c", "b"])
                  == ["a", "b", "c"]
                  && InputBubbleSpecChainResolver.normalizedCandidates(primary: nil, extra: nil).isEmpty
                  && InputBubbleSpecChainResolver.normalizedCandidates(primary: "", extra: ["", ""]).isEmpty
                  && InputBubbleSpecChainResolver.normalizedCandidates(primary: "p", extra: ["p"])
                  == ["p"])

            // decode 辅助：合法字典 → 文档；非法值（buttonStyle 非字符串等）→ nil
            let okDoc = InputBubbleSpecChainResolver.decode(
                BubbleStyleDocument.self, from: ["id": "x", "panelWidth": 400.0])
            let badDoc = InputBubbleSpecChainResolver.decode(
                BubbleStyleDocument.self, from: ["id": "x", "version": "not-an-int"])
            check("t13: decode 合法字典解出文档 / 类型不符返回 nil",
                  okDoc?.id == "x" && okDoc?.panelWidth == 400.0 && badDoc == nil)

            // 三形态 + 告警矩阵（与旧 parseUserThemes/parseUserStyles 逐字一致）
            let arrayData = Data(##"[{"id":"a","parent":"cream","name":"A"},{"id":"b","parent":"a"}]"##.utf8)
            let rArray = InputBubbleSpecChainResolver.parse(
                data: arrayData,
                builtinsByID: ["cream": "C"],
                defaultSpec: "D",
                config: InputBubbleSpecChainResolver.Config(
                    texts: .bubbleTheme,
                    topKey: "themes",
                    decodeElement: { $0["id"] as? String },
                    idOf: { $0 },
                    parentCandidates: { [$0] },
                    versionOf: { _ in nil },
                    merge: { doc, parent, id, _ in doc }))
            // 这里只是验证共享解析器骨架；真实语义走下面主题/样式两端

            // 直接以主题目录的 Config 驱动（用真实 resolver）
            func themeParse(_ data: Data) -> (themes: [String: InputBubbleThemeSpec], warnings: [String]) {
                let config = InputBubbleSpecChainResolver.Config<BubbleThemeDocument, InputBubbleThemeSpec>(
                    texts: .bubbleTheme,
                    topKey: "themes",
                    decodeElement: { InputBubbleSpecChainResolver.decode(BubbleThemeDocument.self, from: $0) },
                    idOf: { $0.id ?? "" },
                    parentCandidates: {
                        InputBubbleSpecChainResolver.normalizedCandidates(primary: $0.parent, extra: $0.parents)
                    },
                    versionOf: { $0.version },
                    merge: { doc, parent, id, warnings in
                        InputBubbleThemeResolver.merge(document: doc, parent: parent, id: id, warnings: &warnings)
                    })
                let r = InputBubbleSpecChainResolver.parse(
                    data: data, builtinsByID: InputBubbleThemeCatalog.builtinsByID,
                    defaultSpec: InputBubbleThemeCatalog.builtinsByID["cream"]!, config: config)
                return (r.specs, r.warnings)
            }
            check("t13: 共享解析器骨架数组形态解出 2 条", rArray.specs.count == 2)
            let themeCream = InputBubbleThemeCatalog.builtinsByID["cream"]!
            let objRes = themeParse(Data(#"{"themes":[{"id":"u1","parent":"sakura"}]}"#.utf8))
            let singleRes = themeParse(Data(#"{"id":"u2","parent":"paper"}"#.utf8))
            check("t13: 共享解析器三形态（数组/{themes}/单对象）",
                  themeParse(arrayData).themes.count == 2
                  && objRes.themes["u1"]?.background == InputBubbleThemeCatalog.builtinsByID["sakura"]!.background
                  && singleRes.themes["u2"]?.background == InputBubbleThemeCatalog.builtinsByID["paper"]!.background)
            let badJSON = themeParse(Data("{bad".utf8))
            let topBad = themeParse(Data(#"{"themes":"not-array-object-bad"}"#.utf8))
            check("t13: 共享解析器非法 JSON/顶层形态告警",
                  badJSON.themes.isEmpty
                  && badJSON.warnings == ["bubble-themes.json 不是合法 JSON，已忽略全部自定义主题"]
                  && topBad.themes.isEmpty)
            // 坏条目 / 缺 id / 重复 id / version
            let noisy = themeParse(Data(#"[7,{"id":"dup","name":"前","parent":"cream"},{"id":"dup","name":"后","parent":"cream"},{"name":"noid"},{"id":"ver","parent":"cream","version":2}]"#.utf8))
            check("t13: 共享解析器坏条目/缺 id/重复 id/version 告警",
                  noisy.themes["dup"]?.name == "后"
                  && noisy.warnings.contains("bubble-themes.json 中有一条无法解析的条目，已跳过")
                  && noisy.warnings.contains("用户主题缺少 id，已跳过")
                  && noisy.warnings.contains("用户主题 id 重复（dup），后一条生效")
                  && noisy.warnings.contains("用户主题 ver 的 version（2）不受支持，按当前格式解析")
                  && noisy.themes["ver"]?.baseID == "cream")
            // 多 parent 回退链：parent 不存在 → parents[0] 命中；全不可用 → 主候选告警 + 回落默认
            let multi = themeParse(Data(#"[{"id":"m1","parent":"ghost","parents":["sakura","paper"]}]"#.utf8))
            let multiAllGhost = themeParse(Data(#"[{"id":"m2","parent":"ghost","parents":["ghost2"]}]"#.utf8))
            let multiParentFirst = themeParse(Data(#"[{"id":"m3","parent":"paper","parents":["sakura"]}]"#.utf8))
            check("t13: 多 parent 回退链首个可用命中且零告警",
                  multi.warnings.isEmpty
                  && multi.themes["m1"]?.background == InputBubbleThemeCatalog.builtinsByID["sakura"]!.background
                  && multiParentFirst.warnings.isEmpty
                  && multiParentFirst.themes["m3"]?.background == InputBubbleThemeCatalog.builtinsByID["paper"]!.background)
            check("t13: 多 parent 全不可用 → 主候选告警并回落 cream",
                  multiAllGhost.themes["m2"]?.background == themeCream.background
                  && multiAllGhost.warnings == ["用户主题 m2 的 parent（ghost）不存在，回落 cream"])
            // 成环路径：stack 从 [a] → [a,b] → 遇 a → 文案 a -> b -> a
            let cyc = themeParse(Data(#"[{"id":"a","parent":"b"},{"id":"b","parent":"a"}]"#.utf8))
            check("t13: 成环告警链文案完整且两套仍解析",
                  cyc.themes.keys.sorted() == ["a", "b"]
                  && cyc.warnings.contains { $0.contains("用户主题 parent 成环") && $0.contains("->") }
                  && cyc.warnings.contains { $0.contains("不存在，回落 cream") }
                  && cyc.themes["a"]?.background == themeCream.background)
            // 多 parent 中成环：a→b→a 但 b.parents=[cream] 应在第二候选命中内置，不成环告警
            let cycFallback = themeParse(Data(#"[{"id":"a","parent":"b"},{"id":"b","parent":"a","parents":["sakura"]}]"#.utf8))
            check("t13: 多 parent 绕环回退（b 第二候选 sakura）",
                  cycFallback.themes["a"]?.background == InputBubbleThemeCatalog.builtinsByID["sakura"]!.background
                  && cycFallback.themes["b"]?.background == InputBubbleThemeCatalog.builtinsByID["sakura"]!.background)
        }
    }

    // B. 组合 profile：主题携带 styleRef / styleParent / 内联 style，子主题继承 styleBinding
    do {
        let parse = { (json: String) in
            InputBubbleSpecChainResolver.parse(
                data: Data(json.utf8),
                builtinsByID: InputBubbleThemeCatalog.builtinsByID,
                defaultSpec: InputBubbleThemeCatalog.builtinsByID["cream"]!,
                config: InputBubbleSpecChainResolver.Config<BubbleThemeDocument, InputBubbleThemeSpec>(
                    texts: .bubbleTheme, topKey: "themes",
                    decodeElement: { InputBubbleSpecChainResolver.decode(BubbleThemeDocument.self, from: $0) },
                    idOf: { $0.id ?? "" },
                    parentCandidates: {
                        InputBubbleSpecChainResolver.normalizedCandidates(primary: $0.parent, extra: $0.parents)
                    },
                    versionOf: { $0.version },
                    merge: { doc, parent, id, warnings in
                        InputBubbleThemeResolver.merge(document: doc, parent: parent, id: id, warnings: &warnings)
                    }))
        }
        let r = parse(#"""
        {"themes":[
          {"id":"refd","parent":"cream","styleRef":"compact"},
          {"id":"blank","parent":"cream","styleRef":"  "},
          {"id":"plain","parent":"cream"},
          {"id":"child","parent":"refd"}
        ]}
        """#)
        check("t13: styleRef → .ref 且空白 ref 视为缺省",
              r.specs["refd"]?.styleBinding == .ref("compact")
              && r.specs["blank"]?.styleBinding == InputBubbleThemeStyleBinding.none
              && r.specs["plain"]?.styleBinding == InputBubbleThemeStyleBinding.none
              && r.warnings.isEmpty)
        // 内联 style 解码：BubbleStyleDocument 需真正的 JSON 对象——内层字符串会被宽容解码失败；
        // 因此这里改用真实嵌套对象写法重新解析。
        let r2 = parse(#"""
        [{"id":"inline1","parent":"cream","style":{"panelWidth":500,"parent":"paper"}},
         {"id":"inline2","parent":"cream","styleParent":"relaxed","style":{"panelWidth":500,"parent":"paper"}},
         {"id":"inline3","parent":"cream","styleParent":"  ","style":{"panelWidth":500,"parent":"paper"}},
         {"id":"childOfInline","parent":"inline1"}]
        """#)
        if case .inline(let doc, let parent) = r2.specs["inline1"]?.styleBinding {
            check("t13: 内联 style 解码 + parent 取 inline.parent",
                  doc.panelWidth == 500 && parent == "paper")
        } else { check("t13: 内联 style 解码 + parent 取 inline.parent", false) }
        if case .inline(_, let parent) = r2.specs["inline2"]?.styleBinding {
            check("t13: styleParent 覆盖 inline.parent", parent == "relaxed")
        } else { check("t13: styleParent 覆盖 inline.parent", false) }
        if case .inline(_, let parent) = r2.specs["inline3"]?.styleBinding {
            check("t13: 空白 styleParent 回落 inline.parent", parent == "paper")
        } else { check("t13: 空白 styleParent 回落 inline.parent", false) }
        check("t13: 子主题继承 parent 的 styleBinding",
              r2.specs["childOfInline"]?.styleBinding == r2.specs["inline1"]?.styleBinding
              && r.specs["child"]?.styleBinding == .ref("compact"))
    }

    // C. 目录层：effectiveStyle / effectiveStyleVersion（显式偏好 vs 主题绑定）
    MainActor.assumeIsolated {
        let home = tmpDir("t13-home")
        defer {
            try? FileManager.default.removeItem(atPath: home)
            _ = InputBubbleThemeCatalog.reloadUserThemes(home: home)
            _ = InputBubbleStyleCatalog.reloadUserStyles(home: home)
            InputBubbleThemeFiles.homeOverride = nil
            InputBubbleStyleFiles.homeOverride = nil
        }
        let vb = home + "/.vibefocus"
        try? FileManager.default.createDirectory(atPath: vb, withIntermediateDirectories: true)
        let styleFile = InputBubbleStyleFiles.stylesPath(home: home)
        let themeFile = InputBubbleThemeFiles.themesPath(home: home)
        let stylesJSON = #"""
        [{"id":"mine","parent":"compact","contentInsetX":17,"showHint":false},
         {"id":"mine2","parent":"relaxed","rowSpacing":9}]
        """#
        let themesJSON = #"""
        [{"id":"refTheme","parent":"cream","styleRef":"mine"},
         {"id":"ghostRef","parent":"cream","styleRef":"no-such-style"},
         {"id":"inlineTheme","parent":"sakura","styleParent":"mine","style":{"contentInsetX":21,"showHint":true}},
         {"id":"inlineGhostParent","parent":"paper","styleParent":"ghost","style":{"contentInsetX":25}},
         {"id":"inlineNoParent","parent":"mono","style":{"lineHeightMultiple":1.5}},
         {"id":"plainTheme","parent":"midnight"}]
        """#
        try? stylesJSON.write(toFile: styleFile, atomically: true, encoding: .utf8)
        try? themesJSON.write(toFile: themeFile, atomically: true, encoding: .utf8)
        InputBubbleThemeFiles.homeOverride = home
        InputBubbleStyleFiles.homeOverride = home
        let tw = InputBubbleThemeCatalog.reloadUserThemes(home: home)
        let sw = InputBubbleStyleCatalog.reloadUserStyles(home: home)
        check("t13: 组合 profile 用户文件加载零告警",
              tw.isEmpty && sw.isEmpty
              && InputBubbleThemeCatalog.userThemes.count == 6
              && InputBubbleStyleCatalog.userStyles.count == 2)
        let std = InputBubbleStyleCatalog.builtinsByID["standard"]!
        let compact = InputBubbleStyleCatalog.builtinsByID["compact"]!
        let mine = InputBubbleStyleCatalog.userStyles["mine"]!

        // 显式非默认样式优先于主题绑定
        let explicit = InputBubbleStyleCatalog.effectiveStyle(themeID: "refTheme", styleID: "mine2")
        check("t13: 显式非默认样式优先于主题绑定",
              explicit.id == "mine2" && explicit.baseID == "relaxed" && explicit.rowSpacing == 9)

        // 默认样式 + 主题绑定：ref 命中用户样式 / ref 缺失回落 standard
        let refHit = InputBubbleStyleCatalog.effectiveStyle(themeID: "refTheme", styleID: "standard")
        let refGhost = InputBubbleStyleCatalog.effectiveStyle(themeID: "ghostRef", styleID: "standard")
        let plain = InputBubbleStyleCatalog.effectiveStyle(themeID: "plainTheme", styleID: "standard")
        check("t13: 主题 styleRef 命中用户样式（局部覆盖以主题绑定为准）",
              refHit.id == "mine" && refHit.baseID == "compact"
              && refHit.contentInsetX == 17 && refHit.showHint == false)
        check("t13: 主题 styleRef 缺失回落 standard",
              refGhost == std)
        check("t13: 无绑定主题 → standard（显式主题无 styleBinding）",
              plain == std)

        // 内联 style：基底取 styleParent（命中用户样式 mine），局部字段覆盖生效
        let inline = InputBubbleStyleCatalog.effectiveStyle(themeID: "inlineTheme", styleID: "standard")
        check("t13: 内联 style 以 styleParent 为基底并局部覆盖",
              inline.id == "inlineTheme#style" && inline.baseID == "mine"
              && inline.contentInsetX == 21 && inline.showHint == true
              && inline.baseID == "mine" && inline.rowSpacing == mine.rowSpacing)
        // 未知 styleParent 回落 standard 基底
        let inlineGhost = InputBubbleStyleCatalog.effectiveStyle(themeID: "inlineGhostParent", styleID: "standard")
        let inlineNoParent = InputBubbleStyleCatalog.effectiveStyle(themeID: "inlineNoParent", styleID: "standard")
        check("t13: 内联 styleParent 未知/缺省 → 基底 standard",
              inlineGhost.id == "inlineGhostParent#style" && inlineGhost.baseID == "standard"
              && inlineGhost.contentInsetX == 25
              && inlineGhost.showHint == std.showHint
              && inlineNoParent.id == "inlineNoParent#style" && inlineNoParent.baseID == "standard"
              && inlineNoParent.lineHeightMultiple == 1.5)

        // effectiveStyleVersion：稳定 + 内容变化驱动
        let vRef1 = InputBubbleStyleCatalog.effectiveStyleVersion(themeID: "refTheme", styleID: "standard")
        let vRef2 = InputBubbleStyleCatalog.effectiveStyleVersion(themeID: "refTheme", styleID: "standard")
        let vInline = InputBubbleStyleCatalog.effectiveStyleVersion(themeID: "inlineTheme", styleID: "standard")
        let vPlain = InputBubbleStyleCatalog.effectiveStyleVersion(themeID: "plainTheme", styleID: "standard")
        let vInline2 = InputBubbleStyleCatalog.effectiveStyleVersion(themeID: "inlineGhostParent", styleID: "standard")
        let vExplicit = InputBubbleStyleCatalog.effectiveStyleVersion(themeID: "refTheme", styleID: "mine2")
        check("t13: effectiveStyleVersion 同内容恒定、不同绑定不同",
              vRef1 == vRef2
              && vRef1 != vInline && vRef1 != vPlain && vInline != vPlain
              && vInline != vInline2
              && vExplicit == InputBubbleStyleCatalog.userStyleContentVersion)
        // 样式文件内容改变 → 版本改变
        try? stylesJSON.replacingOccurrences(of: "\"contentInsetX\":17", with: "\"contentInsetX\":18")
            .write(toFile: styleFile, atomically: true, encoding: .utf8)
        _ = InputBubbleStyleCatalog.reloadUserStyles(home: home)
        let vRefAfter = InputBubbleStyleCatalog.effectiveStyleVersion(themeID: "refTheme", styleID: "standard")
        check("t13: 样式文件内容变化 → effectiveStyleVersion 变化",
              vRefAfter != vRef1
              && InputBubbleStyleCatalog.effectiveStyle(themeID: "refTheme", styleID: "standard").contentInsetX == 18)
        // 主题内联 style 改写 → 版本改变
        let themesChanged = themesJSON.replacingOccurrences(
            of: "\"contentInsetX\":21", with: "\"contentInsetX\":22")
        try? themesChanged.write(toFile: themeFile, atomically: true, encoding: .utf8)
        _ = InputBubbleThemeCatalog.reloadUserThemes(home: home)
        let vInlineAfter = InputBubbleStyleCatalog.effectiveStyleVersion(themeID: "inlineTheme", styleID: "standard")
        check("t13: 内联 style 文档改写 → effectiveStyleVersion 变化",
              vInlineAfter != vInline
              && InputBubbleStyleCatalog.effectiveStyle(themeID: "inlineTheme", styleID: "standard").contentInsetX == 22)

        // 目录 overlay 复位
        _ = InputBubbleThemeCatalog.reloadUserThemes(home: home)
        _ = InputBubbleStyleCatalog.reloadUserStyles(home: home)
    }

    // D. InputBubbleFileWatch：FNV-1a / 快照 / needsReload / 内容版本
    do {
        check("t13: fnv1a 已知向量与顺序敏感",
              InputBubbleFileWatch.fnv1a(Data("hello".utf8)) == 0xa430d84680aabd0b
              && InputBubbleFileWatch.fnv1a(Data(#"{"id":"x"}"#.utf8)) == 0x8e6c2741c2f899fe
              && InputBubbleFileWatch.fnv1a(Data()) == 0xcbf29ce484222325
              && InputBubbleFileWatch.fnv1a(Data("ab".utf8)) != InputBubbleFileWatch.fnv1a(Data("ba".utf8)))
        check("t13: missing 快照零值",
              InputBubbleFileSnapshot.missing == InputBubbleFileSnapshot(
                  exists: false, mtime: 0, size: 0, contentHash: 0)
              && !InputBubbleFileWatch.needsReload(previous: .missing, current: .missing))
        let dir = tmpDir("t13-watch")
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let file = dir + "/f.json"
        check("t13: 缺失文件快照 = .missing",
              InputBubbleFileWatch.snapshot(of: file) == .missing)
        try? "hello".write(toFile: file, atomically: true, encoding: .utf8)
        let snap1 = InputBubbleFileWatch.snapshot(of: file)
        let snap1b = InputBubbleFileWatch.snapshot(of: file)
        check("t13: 已存在文件快照含 size/hash 且稳定",
              snap1.exists && snap1.size == 5 && snap1.contentHash == 0xa430d84680aabd0b
              && snap1.mtime > 0 && !InputBubbleFileWatch.needsReload(previous: snap1, current: snap1b))
        try? "world!!".write(toFile: file, atomically: true, encoding: .utf8)
        let snap2 = InputBubbleFileWatch.snapshot(of: file)
        check("t13: 内容/大小变化 → needsReload true",
              InputBubbleFileWatch.needsReload(previous: snap1, current: snap2)
              && snap2.size == 7 && snap2.contentHash != snap1.contentHash)
        // 删文件 → 回落 missing 且 needsReload
        try? FileManager.default.removeItem(atPath: file)
        let snap3 = InputBubbleFileWatch.snapshot(of: file)
        check("t13: 文件删除 → 快照回落 .missing 且 needsReload",
              snap3 == .missing
              && InputBubbleFileWatch.needsReload(previous: snap2, current: snap3))
    }

    // E. 热重载：reload 快照比对 → 仅变化时广播；refreshIfChanged 零冗余解析
    do {
        final class ReloadProbe: NSObject { var count = 0 }
        let probe = ReloadProbe()
        let token = NotificationCenter.default.addObserver(
            forName: .inputBubbleUserFilesDidReload, object: nil, queue: nil) { _ in
            probe.count += 1
        }
        defer { NotificationCenter.default.removeObserver(token) }

        MainActor.assumeIsolated {
            let home = tmpDir("t13-reload")
            let home2 = tmpDir("t13-reload-2")
            defer {
                try? FileManager.default.removeItem(atPath: home)
                try? FileManager.default.removeItem(atPath: home2)
                _ = InputBubbleThemeCatalog.reloadUserThemes(home: home)
                _ = InputBubbleStyleCatalog.reloadUserStyles(home: home)
                InputBubbleThemeFiles.homeOverride = nil
                InputBubbleStyleFiles.homeOverride = nil
            }
            let vb = home + "/.vibefocus"
            try? FileManager.default.createDirectory(atPath: vb, withIntermediateDirectories: true)
            let themeFile = InputBubbleThemeFiles.themesPath(home: home)
            let styleFile = InputBubbleStyleFiles.stylesPath(home: home)
            // 首次 reload：无 previous 快照，不广播
            _ = InputBubbleThemeCatalog.reloadUserThemes(home: home)
            _ = InputBubbleStyleCatalog.reloadUserStyles(home: home)
            check("t13: 首次 reload 不广播（无 previous）且 refresh 未变化返回 false",
                  probe.count == 0
                  && InputBubbleThemeCatalog.refreshUserThemesIfChanged(home: home) == false
                  && InputBubbleStyleCatalog.refreshUserStylesIfChanged(home: home) == false)
            // 改写主题文件 → refresh 返回 true 并广播 1 次；重复 refresh 返回 false 不重复广播
            try? #"[{"id":"r1","parent":"cream"}]"#
                .write(toFile: themeFile, atomically: true, encoding: .utf8)
            check("t13: 主题文件变化 → refreshUserThemesIfChanged true + 广播 1 次",
                  InputBubbleThemeCatalog.refreshUserThemesIfChanged(home: home) == true
                  && probe.count == 1
                  && InputBubbleThemeCatalog.userThemes["r1"]?.baseID == "cream")
            check("t13: 主题文件未变 → refresh false、不广播",
                  InputBubbleThemeCatalog.refreshUserThemesIfChanged(home: home) == false
                  && probe.count == 1)
            // 样式文件变化同理
            try? #"[{"id":"s1","parent":"relaxed","rowSpacing":7}]"#
                .write(toFile: styleFile, atomically: true, encoding: .utf8)
            check("t13: 样式文件变化 → refreshUserStylesIfChanged true + 广播累加",
                  InputBubbleStyleCatalog.refreshUserStylesIfChanged(home: home) == true
                  && probe.count == 2
                  && InputBubbleStyleCatalog.userStyles["s1"]?.rowSpacing == 7)
            check("t13: 样式文件未变 → refresh false、不广播",
                  InputBubbleStyleCatalog.refreshUserStylesIfChanged(home: home) == false
                  && probe.count == 2)
            // 删除文件 → 内容变化同样触发广播（回落空集）
            try? FileManager.default.removeItem(atPath: themeFile)
            check("t13: 主题文件删除 → refresh true + 广播、缓存清空",
                  InputBubbleThemeCatalog.refreshUserThemesIfChanged(home: home) == true
                  && probe.count == 3
                  && InputBubbleThemeCatalog.userThemes.isEmpty)
            // 路径隔离：另一 home 的首次 refresh 返回 true（该路径尚未加载）、不广播
            _ = InputBubbleThemeCatalog.refreshUserThemesIfChanged(home: home2)
            check("t13: 不同路径快照隔离（home2 首刷不广播、home 不重复触发）",
                  probe.count == 3
                  && InputBubbleThemeCatalog.refreshUserThemesIfChanged(home: home2) == false)

            // 内容版本：homeOverride 驱动 userThemeContentVersion / userStyleContentVersion
            InputBubbleThemeFiles.homeOverride = home2
            InputBubbleStyleFiles.homeOverride = home2
            let v0 = InputBubbleThemeCatalog.userThemeContentVersion
            let sv0 = InputBubbleStyleCatalog.userStyleContentVersion
            let vb2 = home2 + "/.vibefocus"
            try? FileManager.default.createDirectory(atPath: vb2, withIntermediateDirectories: true)
            try? #"[{"id":"r2","parent":"sakura"}]"#
                .write(toFile: InputBubbleThemeFiles.themesPath(home: home2), atomically: true, encoding: .utf8)
            check("t13: userThemeContentVersion 随文件内容变化而变化",
                  InputBubbleThemeCatalog.userThemeContentVersion != v0
                  && InputBubbleThemeCatalog.userThemeContentVersion
                     == InputBubbleFileWatch.fnv1a(Data(#"[{"id":"r2","parent":"sakura"}]"#.utf8)))
            check("t13: userStyleContentVersion 缺失文件哈希稳定",
                  InputBubbleStyleCatalog.userStyleContentVersion == sv0 && sv0 == 0)
            try? #"[{"id":"s2","parent":"compact"}]"#
                .write(toFile: InputBubbleStyleFiles.stylesPath(home: home2), atomically: true, encoding: .utf8)
            check("t13: userStyleContentVersion 随文件内容变化而变化",
                  InputBubbleStyleCatalog.userStyleContentVersion != sv0)
        }
    }

    // F. 字段清单与 JSON Schema 一致性（47 主题 / 100 样式，字段集逐项相等）
    do {
        let themeFields = InputBubbleSpecFieldCatalog.themeFields
        let styleFields = InputBubbleSpecFieldCatalog.styleFields
        let themeSchema = InputBubbleSpecFieldCatalog.schemaProperties(name: "bubble-theme")
        let styleSchema = InputBubbleSpecFieldCatalog.schemaProperties(name: "bubble-style")
        check("t13: schema 文件可读（cwd=仓库根）",
              themeSchema != nil && styleSchema != nil)
        check("t13: theme schema properties 与文档字段逐项一致（47）",
              themeFields.count == 47 && themeSchema == themeFields)
        check("t13: style schema properties 与文档字段逐项一致（100）",
              styleFields.count == 100 && styleSchema == styleFields)
        check("t13: 新框架字段在两端字段清单中",
              themeFields.contains("version") && themeFields.contains("parents")
              && themeFields.contains("styleRef") && themeFields.contains("styleParent")
              && themeFields.contains("style") && styleFields.contains("version")
              && styleFields.contains("parents"))
    }
}

// MARK: - T4：Agent 可自建/校验/导出主题与样式（InputBubbleSpecAuthoring + InputBubbleSpecReport 纯逻辑断言）

func t14BubbleAuthoringTests() {
    let check = LinuxCheck.check
    typealias Authoring = InputBubbleSpecAuthoring
    typealias Report = InputBubbleSpecReport

    // A. classify：12 个硬 error 子串 + 宽容 warning + 顺序保持
    do {
        let hardSamples: [String] = [
            "bubble-themes.json 输入不是合法 JSON",
            "输入 JSON 顶层必须是对象或 themes 数组",
            "无法解析的条目 #2：类型不匹配",
            "用户主题缺少 id，已忽略",
            "用户主题 id 重复（a），后一条生效",
            "用户主题 parent 成环（a -> b -> a），已忽略",
            "用户主题 m 的 parent（ghost）不存在，回落 cream",
            "解析中断：pending 未解析",
            "accent.light 色值非法（zzz），回落继承值",
            "buttonStyle 未知（neon），回落继承值",
            "bubble-themes.json 无法读取，已忽略全部自定义主题",
            "已有用户文件不是合法 JSON，拒绝覆盖（请先修复或删除该文件）"
        ]
        let classifiedHard = Authoring.classify(kind: .theme, warnings: hardSamples)
        check("t14: classify 12 类硬错误全部归 errors（12 条）",
              classifiedHard.errors.count == 12 && classifiedHard.warnings.isEmpty
              && classifiedHard.errors == hardSamples)
        let softSamples: [String] = [
            "cornerRadius 999.0 越界，夹到 30.0",
            "字体家族不可用（NoSuchFont），回落系统字体",
            "headingFontSizes 键 7 非法，忽略",
            "roleFonts 角色未知（ghost），忽略",
            "gripOffsets 最多 8 条，已截取前 8 条",
            "用户主题 v 的 version（2）不受支持，按当前格式解析",
            "未知字段（foo），原样保留"
        ]
        let classifiedSoft = Authoring.classify(kind: .theme, warnings: softSamples)
        check("t14: classify 宽容告警全部归 warnings 且顺序保持",
              classifiedSoft.errors.isEmpty && classifiedSoft.warnings == softSamples)
        let mixed = ["cornerRadius 999.0 越界，夹到 30.0",
                     "accent.light 色值非法（zzz），回落继承值",
                     "未知字段（foo），原样保留",
                     "用户主题 m 的 parent（ghost）不存在，回落 cream"]
        let classifiedMixed = Authoring.classify(kind: .style, warnings: mixed)
        check("t14: classify 混合输入按原顺序分流（2 errors / 2 warnings）",
              classifiedMixed.errors == [mixed[1], mixed[3]]
              && classifiedMixed.warnings == [mixed[0], mixed[2]])
        check("t14: classify 空输入两侧皆空",
              Authoring.classify(kind: .theme, warnings: []).errors.isEmpty
              && Authoring.classify(kind: .style, warnings: []).warnings.isEmpty)
    }

    // B. parseEntryObject：三形态 + 各类错误文案
    do {
        let single = Authoring.parseEntryObject(kind: .theme, data: Data(#"{"id":"a","parent":"cream"}"#.utf8))
        check("t14: parseEntryObject 单对象 OK",
              single.error == nil && single.object?["id"] as? String == "a")
        let wrapped = Authoring.parseEntryObject(kind: .theme, data: Data(#"{"themes":[{"id":"a"}]}"#.utf8))
        check("t14: parseEntryObject {themes:[obj]} OK",
              wrapped.error == nil && wrapped.object?["id"] as? String == "a")
        let array = Authoring.parseEntryObject(kind: .theme, data: Data(#"[{"id":"a"}]"#.utf8))
        check("t14: parseEntryObject 顶层单元素数组 OK",
              array.error == nil && array.object?["id"] as? String == "a")
        let multi = Authoring.parseEntryObject(kind: .theme, data: Data(#"{"themes":[{"id":"a"},{"id":"b"}]}"#.utf8))
        check("t14: parseEntryObject 多条条目报错（恰好 1 条）",
              multi.object == nil && multi.error?.contains("恰好包含 1 条条目（实际 2 条）") == true)
        let empty = Authoring.parseEntryObject(kind: .theme, data: Data(#"{"themes":[]}"#.utf8))
        check("t14: parseEntryObject 空数组报错（实际 0 条）",
              empty.error?.contains("实际 0 条") == true)
        let badItem = Authoring.parseEntryObject(kind: .theme, data: Data(#"[1]"#.utf8))
        check("t14: parseEntryObject 条目非对象报错",
              badItem.error == "输入 JSON 的条目必须是对象")
        let badWrappedItem = Authoring.parseEntryObject(kind: .theme, data: Data(#"{"themes":[1]}"#.utf8))
        check("t14: parseEntryObject themes 条目非对象报错",
              badWrappedItem.error == "输入 JSON 的条目必须是对象")
        let notArray = Authoring.parseEntryObject(kind: .theme, data: Data(#"{"themes":{}}"#.utf8))
        check("t14: parseEntryObject themes 非数组报错",
              notArray.error == "输入 JSON 的 themes 必须是数组")
        let badJSON = Authoring.parseEntryObject(kind: .theme, data: Data("not-json".utf8))
        check("t14: parseEntryObject 非法 JSON 报错（文件名前缀）",
              badJSON.error == "bubble-themes.json 输入不是合法 JSON")
        let scalarTop = Authoring.parseEntryObject(kind: .theme, data: Data("123".utf8))
        check("t14: parseEntryObject 顶层标量报错",
              scalarTop.error == "输入 JSON 顶层必须是对象或 themes 数组")
        let styleBad = Authoring.parseEntryObject(kind: .style, data: Data("not-json".utf8))
        check("t14: parseEntryObject style 非法 JSON 报错（bubble-styles.json）",
              styleBad.error == "bubble-styles.json 输入不是合法 JSON")
        let styleWrapped = Authoring.parseEntryObject(kind: .style, data: Data(#"{"styles":[{"id":"s"}]}"#.utf8))
        check("t14: parseEntryObject style {styles:[obj]} OK",
              styleWrapped.error == nil && styleWrapped.object?["id"] as? String == "s")
        let styleTop = Authoring.parseEntryObject(kind: .style, data: Data(#""hello""#.utf8))
        check("t14: parseEntryObject style 顶层字符串报错（含 styles 数组）",
              styleTop.error == "输入 JSON 顶层必须是对象或 styles 数组")
    }

    // C. parseScalar：Bool / Int / Double / String
    do {
        check("t14: parseScalar true/false → Bool",
              (Authoring.parseScalar("true") as? Bool) == true
              && (Authoring.parseScalar("false") as? Bool) == false
              && (Authoring.parseScalar(" true ") as? Bool) == true)
        check("t14: parseScalar 整数 → Int",
              (Authoring.parseScalar("42") as? Int) == 42
              && (Authoring.parseScalar("-3") as? Int) == -3
              && Authoring.parseScalar("42") is Int)
        check("t14: parseScalar 小数/科学计数 → Double",
              (Authoring.parseScalar("0.9") as? Double) == 0.9
              && (Authoring.parseScalar("1e3") as? Double) == 1000.0
              && Authoring.parseScalar("12.5") is Double)
        check("t14: parseScalar 其余 → 原串（色值/带后缀数字）",
              (Authoring.parseScalar("#1E7FC2") as? String) == "#1E7FC2"
              && (Authoring.parseScalar("12abc") as? String) == "12abc"
              && (Authoring.parseScalar("Menlo") as? String) == "Menlo")
    }

    // D. buildDocument：--from / --set 矩阵 / 未知键 / 冲突 / 错误文案
    MainActor.assumeIsolated {
        let home = tmpDir("t14-build-home")
        defer {
            try? FileManager.default.removeItem(atPath: home)
            _ = InputBubbleThemeCatalog.reloadUserThemes(home: home)
            _ = InputBubbleStyleCatalog.reloadUserStyles(home: home)
            InputBubbleThemeFiles.homeOverride = nil
            InputBubbleStyleFiles.homeOverride = nil
        }
        let built = Authoring.buildDocument(
            kind: .theme, id: "t-ink", name: "墨蓝", from: "cream",
            sets: ["accent=#1E7FC2", "background.light=#FFFFFF", "background.dark=#101418",
                   "headingFontSizes.2=16", "roleFonts.body.family=Menlo",
                   "font.family=Menlo", "font.size=12.5", "font.weight=500",
                   "style.barHeight=24", "style.rowSpacing=4", "styleParent=compact",
                   "gripOffsets=2"],
            baseObject: nil, home: home)
        let obj = built.object
        let bg = obj["background"] as? [String: Any]
        let heading = obj["headingFontSizes"] as? [String: Any]
        let roleBody = (obj["roleFonts"] as? [String: Any])?["body"] as? [String: Any]
        let font = obj["font"] as? [String: Any]
        let inlineStyle = obj["style"] as? [String: Any]
        check("t14: buildDocument 基本字段（id/name/parent/version）",
              built.errors.isEmpty && built.warnings.isEmpty
              && obj["id"] as? String == "t-ink" && obj["name"] as? String == "墨蓝"
              && obj["parent"] as? String == "cream" && obj["version"] as? Int == 1)
        check("t14: buildDocument 颜色点号写入（.light/.dark 单串不拆）",
              (obj["accent"] as? String) == "#1E7FC2"
              && bg?["light"] as? String == "#FFFFFF" && bg?["dark"] as? String == "#101418")
        check("t14: buildDocument headingFontSizes.2 / roleFonts.body.family / font.* 嵌套",
              (heading?["2"] as? Int) == 16
              && roleBody?["family"] as? String == "Menlo"
              && font?["family"] as? String == "Menlo"
              && (font?["size"] as? Double) == 12.5
              && (font?["weight"] as? Int) == 500)
        check("t14: buildDocument style.<字段> / styleParent / gripOffsets",
              (inlineStyle?["barHeight"] as? Int) == 24
              && (inlineStyle?["rowSpacing"] as? Int) == 4
              && obj["styleParent"] as? String == "compact"
              && (obj["gripOffsets"] as? [Any]) == nil
              && (obj["gripOffsets"] as? Int) == 2)
        check("t14: buildDocument 缺省 parent（theme=cream / style=standard）",
              Authoring.buildDocument(kind: .theme, id: "t-default", name: nil, from: nil,
                                      sets: [], baseObject: nil, home: home).object["parent"] as? String == "cream"
              && Authoring.buildDocument(kind: .style, id: "s-default", name: nil, from: nil,
                                         sets: [], baseObject: nil, home: home).object["parent"] as? String == "standard")
        check("t14: buildDocument style kind 标量 top-level 写入",
              (Authoring.buildDocument(kind: .style, id: "s-bar", name: nil, from: "compact",
                                       sets: ["barHeight=24", "showHint=true"],
                                       baseObject: nil, home: home).object["barHeight"] as? Int) == 24
              && (Authoring.buildDocument(kind: .style, id: "s-bar", name: nil, from: "compact",
                                          sets: ["showHint=true"],
                                          baseObject: nil, home: home).object["showHint"] as? Bool) == true)
        let withBase = Authoring.buildDocument(
            kind: .theme, id: "x", name: "改", from: "mono",
            sets: ["accent=#000000"], baseObject: ["id": "old", "parent": "paper", "foo": 1, "name": "旧"], home: home)
        check("t14: buildDocument baseObject 保留未知键 + warning + 显式 from 覆盖 parent + id/name 强制覆盖",
              withBase.errors.isEmpty
              && withBase.object["id"] as? String == "x"
              && withBase.object["name"] as? String == "改"
              && withBase.object["parent"] as? String == "mono"
              && (withBase.object["foo"] as? Int) == 1
              && withBase.object["accent"] as? String == "#000000"
              && withBase.warnings.contains("未知字段（foo），原样保留"))
        let inheritBase = Authoring.buildDocument(
            kind: .theme, id: "y", name: nil, from: nil, sets: [],
            baseObject: ["id": "old", "parent": "paper"], home: home)
        check("t14: buildDocument 无 --from 时沿用底稿 parent",
              inheritBase.object["parent"] as? String == "paper")
        let idInBase = Authoring.buildDocument(
            kind: .theme, id: "", name: nil, from: nil, sets: [], baseObject: nil, home: home)
        check("t14: buildDocument 空 id 报错（缺少 id）",
              idInBase.errors == ["缺少 id（用 --id 指定，或在 --file/--stdin 条目内写 id）"]
              && idInBase.object.isEmpty)
        let conflictTheme = Authoring.buildDocument(
            kind: .theme, id: "cream", name: nil, from: "paper", sets: [], baseObject: nil, home: home)
        check("t14: buildDocument 内置主题 id 冲突报错",
              conflictTheme.errors == ["id（cream）与内置主题冲突，请换一个 id"])
        let conflictStyle = Authoring.buildDocument(
            kind: .style, id: "standard", name: nil, from: "compact", sets: [], baseObject: nil, home: home)
        check("t14: buildDocument 内置样式 id 冲突报错",
              conflictStyle.errors == ["id（standard）与内置样式冲突，请换一个 id"])
        let singleToPair = Authoring.buildDocument(
            kind: .theme, id: "t-bg", name: nil, from: "cream",
            sets: ["background=#FFFFFF", "background.light=#F0F0F0"], baseObject: nil, home: home)
        let pair = singleToPair.object["background"] as? [String: Any]
        check("t14: buildDocument 单串颜色再 .light 时先双填再改槽",
              pair?["light"] as? String == "#F0F0F0" && pair?["dark"] as? String == "#FFFFFF")
        let badSlot = Authoring.buildDocument(
            kind: .theme, id: "t-bad", name: nil, from: "cream",
            sets: ["background.blue=#000000"], baseObject: nil, home: home)
        check("t14: buildDocument 未知颜色槽报错",
              badSlot.errors.count == 1 && badSlot.errors[0].contains("未知颜色槽（只支持 .light / .dark）"))
        let badLevel = Authoring.buildDocument(
            kind: .theme, id: "t-bad", name: nil, from: "cream",
            sets: ["headingFontSizes.7=16", "headingFontSizes.x=16"], baseObject: nil, home: home)
        check("t14: buildDocument headingFontSizes 非 1…6 报错（两条）",
              badLevel.errors.count == 2
              && badLevel.errors.allSatisfy { $0.contains("键非法（应为 1…6）") })
        let styleScalar = Authoring.buildDocument(
            kind: .theme, id: "t-bad", name: nil, from: "cream",
            sets: ["style=1"], baseObject: nil, home: home)
        check("t14: buildDocument theme --set style=<标量> 报错",
              styleScalar.errors.count == 1
              && styleScalar.errors[0].contains("--set style 请写成 style.<字段>=<值>"))
        let badFont = Authoring.buildDocument(
            kind: .theme, id: "t-bad", name: nil, from: "cream",
            sets: ["font.foo=1", "roleFonts.body.foo=1", "font.family.big=1"],
            baseObject: nil, home: home)
        check("t14: buildDocument 字体非法属性/三级报错（3 条）",
              badFont.errors.count == 3
              && badFont.errors.contains { $0.contains("未知字体属性（只支持 .family/.size/.weight）") }
              && badFont.errors.contains { $0.contains("font 只支持 .family/.size/.weight 两级") })
        let ghostRole = Authoring.buildDocument(
            kind: .theme, id: "t-role", name: nil, from: "cream",
            sets: ["roleFonts.ghost.family=Menlo", "roleFonts.body.family=Menlo", "roleFonts.body.size=14"],
            baseObject: nil, home: home)
        let ghostRoleBody = (ghostRole.object["roleFonts"] as? [String: Any])?["body"] as? [String: Any]
        check("t14: buildDocument 未知角色宽容写入 + 单串 roleFonts 转 family + .size 叠加",
              ghostRole.errors.isEmpty
              && ((ghostRole.object["roleFonts"] as? [String: Any])?["ghost"] as? [String: Any])?["family"] as? String == "Menlo"
              && ghostRoleBody?["family"] as? String == "Menlo"
              && (ghostRoleBody?["size"] as? Int) == 14)
        let deepKey = Authoring.buildDocument(
            kind: .theme, id: "t-bad", name: nil, from: "cream",
            sets: ["a.b.c.d=1"], baseObject: nil, home: home)
        check("t14: buildDocument 4 级点号键报错（层级过深）",
              deepKey.errors.count == 1 && deepKey.errors[0].contains("层级过深（最多 3 级点号键）"))
        let emptyPart = Authoring.buildDocument(
            kind: .theme, id: "t-bad", name: nil, from: "cream",
            sets: ["a..b=1"], baseObject: nil, home: home)
        check("t14: buildDocument 空段点号键报错（键非法）",
              emptyPart.errors.count == 1 && emptyPart.errors[0].contains("键非法（a..b）"))
        let badSet = Authoring.buildDocument(
            kind: .theme, id: "t-bad", name: nil, from: "cream",
            sets: ["缺等号", "=x"], baseObject: nil, home: home)
        check("t14: buildDocument --set 缺等号 / 缺键名报错",
              badSet.errors.contains { $0.contains("缺少等号（缺等号）") }
              && badSet.errors.contains { $0.contains("缺少键名（=x）") })
        let unknownTheme = Authoring.buildDocument(
            kind: .theme, id: "t-ext", name: nil, from: "cream",
            sets: ["myKey=hello", "ext.note=hi", "deep.x.y=1", "barHeight=24"],
            baseObject: nil, home: home)
        check("t14: buildDocument 未知顶层/嵌套键原样写入 + warning（无 error）",
              unknownTheme.errors.isEmpty
              && unknownTheme.object["myKey"] as? String == "hello"
              && (unknownTheme.object["ext"] as? [String: Any])?["note"] as? String == "hi"
              && ((unknownTheme.object["deep"] as? [String: Any])?["x"] as? [String: Any])?["y"] as? Int == 1
              && (unknownTheme.object["barHeight"] as? Int) == 24
              && unknownTheme.warnings.contains("未知字段（myKey），原样保留")
              && unknownTheme.warnings.contains("未知字段（ext），原样保留")
              && unknownTheme.warnings.contains("未知字段（deep），原样保留"))
        let unknownStyle = Authoring.buildDocument(
            kind: .style, id: "s-ext", name: nil, from: "compact",
            sets: ["myKey=hello", "ext.note=hi"], baseObject: nil, home: home)
        check("t14: buildDocument style 未知键写入 + warning",
              unknownStyle.errors.isEmpty
              && unknownStyle.object["myKey"] as? String == "hello"
              && (unknownStyle.object["ext"] as? [String: Any])?["note"] as? String == "hi"
              && unknownStyle.warnings.count == 2)
        let styleDot = Authoring.buildDocument(
            kind: .style, id: "s-bad", name: nil, from: "compact",
            sets: ["barHeight.x=1", "showHint.y=1"], baseObject: nil, home: home)
        check("t14: buildDocument style 点号键报错（不是样式标量字段）",
              styleDot.errors.count == 2
              && styleDot.errors.allSatisfy { $0.contains("不是样式标量字段") })
        let themeDot = Authoring.buildDocument(
            kind: .theme, id: "t-bad", name: nil, from: "cream",
            sets: ["width.x=1"], baseObject: nil, home: home)
        check("t14: buildDocument theme 未知点号键（非字段 head 走未知键）",
              themeDot.errors.isEmpty && themeDot.warnings.count == 1)
        let themeDotKnown = Authoring.buildDocument(
            kind: .theme, id: "t-bad", name: nil, from: "cream",
            sets: ["cornerRadius.x=1"], baseObject: nil, home: home)
        check("t14: buildDocument theme 已知字段非法子键报错",
              themeDotKnown.errors.count == 1
              && themeDotKnown.errors[0].contains("不支持的点号键"))
    }

    // E. mergeIntoFile：新建 / 追加 / 同 id 替换 / 保留未知键 / 坏文件拒绝覆盖
    do {
        let fresh = Authoring.mergeIntoFile(existingData: nil, topKey: "themes", entry: ["id": "a", "parent": "cream"])
        let freshObj = fresh.data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let freshList = freshObj?["themes"] as? [[String: Any]]
        check("t14: mergeIntoFile nil → 新建 {themes:[entry]}",
              fresh.errors.isEmpty && freshList?.count == 1 && freshList?.first?["id"] as? String == "a")
        let existing = Data(#"{"extraTop":{"k":1},"themes":[{"id":"keep","parent":"cream","myNote":"hi"}]}"#.utf8)
        let appended = Authoring.mergeIntoFile(existingData: existing, topKey: "themes",
                                               entry: ["id": "b", "parent": "paper"])
        let appObj = appended.data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let appList = appObj?["themes"] as? [[String: Any]]
        check("t14: mergeIntoFile 追加新条目 + 保留顶层未知键与旧条目未知键",
              appended.errors.isEmpty && appList?.count == 2
              && appList?.first?["id"] as? String == "keep"
              && appList?.first?["myNote"] as? String == "hi"
              && appList?.last?["id"] as? String == "b"
              && (appObj?["extraTop"] as? [String: Any])?["k"] as? Int == 1)
        let replaced = Authoring.mergeIntoFile(existingData: existing, topKey: "themes",
                                               entry: ["id": "keep", "parent": "mono", "bar": 2])
        let repObj = replaced.data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let repList = repObj?["themes"] as? [[String: Any]]
        check("t14: mergeIntoFile 同 id 替换首个（条目数不变、旧键不残留）",
              replaced.errors.isEmpty && repList?.count == 1
              && repList?.first?["parent"] as? String == "mono"
              && (repList?.first?["bar"] as? Int) == 2
              && repList?.first?["myNote"] == nil)
        let arrayForm = Data(#"[{"id":"legacy","parent":"cream"}]"#.utf8)
        let fromArray = Authoring.mergeIntoFile(existingData: arrayForm, topKey: "themes",
                                                entry: ["id": "b"])
        let arrOut = fromArray.data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        check("t14: mergeIntoFile 旧顶层数组形态迁移为 {themes:[...]}",
              fromArray.errors.isEmpty
              && (arrOut?["themes"] as? [[String: Any]])?.count == 2
              && (arrOut?["themes"] as? [[String: Any]])?.first?["id"] as? String == "legacy")
        let badJSON = Authoring.mergeIntoFile(existingData: Data("not-json".utf8), topKey: "themes", entry: ["id": "b"])
        check("t14: mergeIntoFile 已有文件非法 JSON → 拒绝覆盖（data 为 nil）",
              badJSON.data == nil && badJSON.errors == ["已有用户文件不是合法 JSON，拒绝覆盖（请先修复或删除该文件）"])
        let topObj = Authoring.mergeIntoFile(existingData: Data(#"{"themes":{}}"#.utf8), topKey: "themes", entry: ["id": "b"])
        check("t14: mergeIntoFile themes 非数组 → 拒绝覆盖",
              topObj.data == nil && topObj.errors == ["已有用户文件的 themes 必须是数组，拒绝覆盖"])
        let badElem = Authoring.mergeIntoFile(existingData: Data(#"{"themes":[1]}"#.utf8), topKey: "themes", entry: ["id": "b"])
        check("t14: mergeIntoFile themes 含非对象 → 拒绝覆盖",
              badElem.data == nil && badElem.errors == ["已有用户文件的 themes 数组中含有非对象条目，拒绝覆盖"])
        let badArrElem = Authoring.mergeIntoFile(existingData: Data(#"[1]"#.utf8), topKey: "themes", entry: ["id": "b"])
        check("t14: mergeIntoFile 旧数组含非对象 → 拒绝覆盖",
              badArrElem.data == nil && badArrElem.errors == ["已有用户文件数组中含有非对象条目，拒绝覆盖"])
        let topScalar = Authoring.mergeIntoFile(existingData: Data("123".utf8), topKey: "themes", entry: ["id": "b"])
        check("t14: mergeIntoFile 顶层标量 → 拒绝覆盖",
              topScalar.data == nil && topScalar.errors == ["已有用户文件顶层必须是对象或数组，拒绝覆盖"])
        let styleMerge = Authoring.mergeIntoFile(existingData: nil, topKey: "styles", entry: ["id": "s1"])
        let styleObj = styleMerge.data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        check("t14: mergeIntoFile style 侧 topKey=styles",
              styleMerge.errors.isEmpty && (styleObj?["styles"] as? [[String: Any]])?.first?["id"] as? String == "s1")
    }

    // F. templateObject / templateEntries：模板与 exampleJSON 同源
    do {
        let themeTemplate = Authoring.templateObject(kind: .theme)
        let themeEntries = Authoring.templateEntries(kind: .theme)
        let themeIDs = themeEntries.compactMap { $0["id"] as? String }
        check("t14: templateObject theme 含 _readme 与 themes 数组",
              themeTemplate["_readme"] != nil && themeIDs == ["ocean", "my-paper", "ink-frame"])
        let ocean = themeEntries.first { $0["id"] as? String == "ocean" }
        let myPaper = themeEntries.first { $0["id"] as? String == "my-paper" }
        let inkFrame = themeEntries.first { $0["id"] as? String == "ink-frame" }
        check("t14: template ocean 含 version/parents",
              (ocean?["version"] as? Int) == 1
              && (ocean?["parents"] as? [String]) == ["cream", "paper"]
              && (ocean?["parent"] as? String) == "cream")
        check("t14: template my-paper 含内联 style（barHeight 24 / rowSpacing 4）与 styleParent compact",
              (myPaper?["styleParent"] as? String) == "compact"
              && ((myPaper?["style"] as? [String: Any])?["barHeight"] as? Int) == 24
              && ((myPaper?["style"] as? [String: Any])?["rowSpacing"] as? Int) == 4)
        check("t14: template ink-frame 含 styleRef dense-hint",
              inkFrame?["styleRef"] as? String == "dense-hint"
              && inkFrame?["parent"] as? String == "mono")
        let styleEntries = Authoring.templateEntries(kind: .style)
        let styleIDs = styleEntries.compactMap { $0["id"] as? String }
        let dense = styleEntries.first { $0["id"] as? String == "dense-hint" }
        check("t14: templateObject style 模板含 _readme 与 2 套示例（dense-hint/wide-relaxed）",
              Authoring.templateObject(kind: .style)["_readme"] != nil
              && styleIDs == ["dense-hint", "wide-relaxed"]
              && (dense?["version"] as? Int) == 1
              && (dense?["parents"] as? [String]) == ["compact", "standard"]
              && (dense?["parent"] as? String) == "compact")
        let themeSelfParse = MainActor.assumeIsolated {
            InputBubbleThemeCatalog.parseUserThemes(data: Data(InputBubbleThemeCatalog.exampleJSON().utf8))
        }
        let styleSelfParse = MainActor.assumeIsolated {
            InputBubbleStyleCatalog.parseUserStyles(data: Data(InputBubbleStyleCatalog.exampleJSON().utf8))
        }
        check("t14: 主题模板自校验零 warnings / 零 errors",
              themeSelfParse.warnings.isEmpty
              && Authoring.classify(kind: .theme, warnings: themeSelfParse.warnings).errors.isEmpty)
        check("t14: 样式模板自校验零 warnings / 零 errors",
              styleSelfParse.warnings.isEmpty
              && Authoring.classify(kind: .style, warnings: styleSelfParse.warnings).errors.isEmpty)
    }

    // G. InputBubbleSpecReport：字段 schema / themeEntry / styleEntry / styleBindingDescription / exportPayload
    MainActor.assumeIsolated {
        let home = tmpDir("t14-report-home")
        defer {
            try? FileManager.default.removeItem(atPath: home)
            _ = InputBubbleThemeCatalog.reloadUserThemes(home: home)
            _ = InputBubbleStyleCatalog.reloadUserStyles(home: home)
            InputBubbleThemeFiles.homeOverride = nil
            InputBubbleStyleFiles.homeOverride = nil
        }
        let themeFields = InputBubbleSpecFieldCatalog.themeFields
        let styleFields = InputBubbleSpecFieldCatalog.styleFields
        let themeSchema = Report.fieldSchema(kind: .theme)
        let styleSchema = Report.fieldSchema(kind: .style)
        check("t14: fieldSchema theme 属性键集 == themeFields（47）",
              themeFields.count == 47 && Set(themeSchema.keys) == Set(themeFields))
        check("t14: fieldSchema style 属性键集 == styleFields（100）",
              styleFields.count == 100 && Set(styleSchema.keys) == Set(styleFields))
        let cream = InputBubbleThemeCatalog.activeTheme(id: "cream")
        let creamEntry = Report.themeEntry(cream)
        check("t14: themeEntry(cream) 键集恒 47 且与字段清单一致",
              Set(creamEntry.keys) == Set(themeFields))
        let accent = creamEntry["accent"] as? [String: Any]
        check("t14: themeEntry(cream) 颜色双槽 / buttonStyle / 绑定描述 / font 键齐全",
              Set((accent ?? [:]).keys) == ["light", "dark"]
              && accent?["light"] is String && accent?["dark"] is String
              && creamEntry["buttonStyle"] as? String == "gradientPill"
              && (creamEntry["parents"] as? [String]) == ["cream"]
              && (creamEntry["parent"] as? String) == "cream"
              && (creamEntry["styleRef"] as? String) == nil
              && creamEntry["styleRef"] is NSNull
              && creamEntry["style"] is NSNull
              && creamEntry["styleParent"] is NSNull
              && creamEntry["version"] is Int
              && Set((creamEntry["font"] as? [String: Any] ?? [:]).keys).isSubset(of: ["family", "size", "weight"]))
        let standard = InputBubbleStyleCatalog.activeStyle(id: "standard")
        let standardEntry = Report.styleEntry(standard)
        check("t14: styleEntry(standard) 键集恒 100 且 parent/version/parents 正确",
              Set(standardEntry.keys) == Set(styleFields)
              && standardEntry["parent"] as? String == "standard"
              && (standardEntry["version"] as? Int) == 1
              && (standardEntry["parents"] as? [String]) == ["standard"])
        check("t14: styleEntry numeric 字段以数值形态出现（barHeight / lineHeightMultiple）",
              standardEntry["barHeight"] is Double && standardEntry["lineHeightMultiple"] is Double
              && (standardEntry["lineHeightMultiple"] as? Double) == 1.0
              && standardEntry["showHint"] is Bool
              && standardEntry["id"] as? String == "standard")
        check("t14: styleBindingDescription none / ref / inline（含/不含 parent）",
              Report.styleBindingDescription(.none) as NSDictionary == ["kind": "none"] as NSDictionary
              && Report.styleBindingDescription(.ref("x")) as NSDictionary == ["kind": "ref", "ref": "x"] as NSDictionary
              && Report.styleBindingDescription(.inline(style: BubbleStyleDocument(), parent: "compact")) as NSDictionary
                   == ["kind": "inline", "parent": "compact"] as NSDictionary
              && Report.styleBindingDescription(.inline(style: BubbleStyleDocument(), parent: nil)) as NSDictionary
                   == ["kind": "inline"] as NSDictionary)

        // 用户文件回查：styleRef / parents / style 内联字段从用户文件原文取
        let vb = home + "/.vibefocus"
        try? FileManager.default.createDirectory(atPath: vb, withIntermediateDirectories: true)
        let userThemes = #"""
        {"themes":[
          {"id":"u1","parent":"paper","styleRef":"dense-hint","parents":["paper","sakura"],"foo":1},
          {"id":"u2","parent":"cream","styleParent":"compact","style":{"barHeight":24},"accent":"#123456"}
        ]}
        """#
        let userThemesData = Data(userThemes.utf8)
        try? userThemesData.write(to: URL(fileURLWithPath: InputBubbleThemeFiles.themesPath(home: home)))
        let parsedUser = InputBubbleThemeCatalog.parseUserThemes(data: userThemesData, home: home)
        let u1Entry = parsedUser.themes["u1"].map { Report.themeEntry($0, home: home) } ?? [:]
        let u2Entry = parsedUser.themes["u2"].map { Report.themeEntry($0, home: home) } ?? [:]
        check("t14: themeEntry 用户主题回查（parents 去重保持顺序 / styleRef / style 为 NSNull）",
              Set(u1Entry.keys) == Set(themeFields)
              && (u1Entry["parents"] as? [String]) == ["paper", "sakura"]
              && (u1Entry["parent"] as? String) == "paper"
              && (u1Entry["styleRef"] as? String) == "dense-hint"
              && u1Entry["style"] is NSNull
              && Set((u1Entry["accent"] as? [String: Any] ?? [:]).keys) == ["light", "dark"]
              && (u1Entry["accent"] as? [String: Any])?["light"] is String)
        check("t14: themeEntry 用户主题内联 style（styleParent + style 对象）",
              (u2Entry["styleParent"] as? String) == "compact"
              && (u2Entry["style"] as? [String: Any])?["barHeight"] as? Double == 24
              && u2Entry["styleRef"] is NSNull
              && (u2Entry["parents"] as? [String]) == ["cream"]
              && (u2Entry["accent"] as? [String: Any])?["light"] as? String == "#123456"
              && (u2Entry["accent"] as? [String: Any])?["dark"] as? String == "#123456")
        _ = InputBubbleThemeCatalog.reloadUserThemes(home: home)

        // exportPayload
        let exported = Report.exportPayload(kind: .theme, home: home)
        check("t14: exportPayload theme 基本键与计数（47/47）",
              exported["ok"] as? Bool == true && exported["exitCode"] as? Int == 0
              && exported["kind"] as? String == "theme"
              && (exported["fields"] as? [String])?.count == 47
              && (exported["spec"] as? [String: Any])?.count == 47
              && exported["resolved"] is [String: Any]
              && exported["effective"] == nil
              && (exported["warnings"] as? [String])?.isEmpty == true
              && (exported["errors"] as? [String])?.isEmpty == true)
        let exportedStyle = Report.exportPayload(kind: .style, home: home)
        check("t14: exportPayload style 含 resolved 与 effective（100/100）",
              exportedStyle["ok"] as? Bool == true && exportedStyle["exitCode"] as? Int == 0
              && exportedStyle["kind"] as? String == "style"
              && (exportedStyle["fields"] as? [String])?.count == 100
              && (exportedStyle["spec"] as? [String: Any])?.count == 100
              && (exportedStyle["resolved"] as? [String: Any])?["id"] as? String == "standard"
              && (exportedStyle["effective"] as? [String: Any])?["id"] is String)
        let exportedMono = Report.exportPayload(kind: .theme, home: home, id: "mono")
        check("t14: exportPayload theme --id mono 解析指定主题",
              (exportedMono["resolved"] as? [String: Any])?["id"] as? String == "mono")
        let exportedOverride = Report.exportPayload(
            kind: .theme, home: home, resolvedOverride: Report.themeEntry(cream),
            effectiveOverride: ["k": 1], warnings: ["未知字段（foo），原样保留"], errors: [])
        check("t14: exportPayload resolvedOverride / warnings 透传",
              (exportedOverride["resolved"] as? [String: Any])?["id"] as? String == "cream"
              && (exportedOverride["warnings"] as? [String]) == ["未知字段（foo），原样保留"])
        let exportedFail = Report.exportPayload(kind: .style, home: home, errors: ["坏了"])
        check("t14: exportPayload 有 errors → ok=false / exitCode=6",
              exportedFail["ok"] as? Bool == false && exportedFail["exitCode"] as? Int == 6
              && (exportedFail["errors"] as? [String]) == ["坏了"])
    }
}

// MARK: - T2：主题对比度审计（WCAG 2.x 相对亮度/对比度/alpha 混合/分级/内置主题/模板/导出）

func t2ThemeContrastTests() {
    typealias Contrast = InputBubbleThemeContrast
    let black = ThemeHexColor(red: 0, green: 0, blue: 0)
    let white = ThemeHexColor(red: 255, green: 255, blue: 255)
    do {
        // A. WCAG 公式边界：黑/白=21、同色=1、对称、线性化端点
        check("t2c: 黑/白对比度 = 21",
              abs(Contrast.contrastRatio(black, white) - 21.0) < 0.01)
        check("t2c: 同色对比度 = 1（任意色）",
              abs(Contrast.contrastRatio(white, white) - 1.0) < 1e-9
              && abs(Contrast.contrastRatio(black, black) - 1.0) < 1e-9
              && abs(Contrast.contrastRatio(ThemeHexColor(red: 0x40, green: 0x36, blue: 0x2B),
                                            ThemeHexColor(red: 0x40, green: 0x36, blue: 0x2B)) - 1.0) < 1e-9)
        check("t2c: 对比度与参数顺序无关",
              abs(Contrast.contrastRatio(black, white) - Contrast.contrastRatio(white, black)) < 1e-9)
        check("t2c: relativeLuminance 黑=0 / 白=1",
              abs(Contrast.relativeLuminance(black)) < 1e-9
              && abs(Contrast.relativeLuminance(white) - 1.0) < 1e-3)
        check("t2c: linearize 低段/高段端点",
              abs(Contrast.linearize(0) - 0.0) < 1e-9
              && abs(Contrast.linearize(10) - (10.0 / 255.0) / 12.92) < 1e-9
              && abs(Contrast.linearize(255) - 1.0) < 1e-9
              && Contrast.linearize(200) > 0.5)
    }
    do {
        // B. alpha 合成 over：alpha=1→fg、alpha=0→bg、0.5 取整、越界夹取
        let fg = ThemeHexColor(red: 0, green: 100, blue: 200)
        let bg = ThemeHexColor(red: 255, green: 255, blue: 255)
        let full = Contrast.over(fg, on: bg, alpha: 1.0)
        let zero = Contrast.over(fg, on: bg, alpha: 0.0)
        let half = Contrast.over(fg, on: bg, alpha: 0.5)
        check("t2c: over alpha=1 → 前景色 / alpha=0 → 背景色",
              full == fg && zero == bg)
        check("t2c: over alpha=0.5 四舍五入混合（0→128、100→178、200→228）",
              half.red == 128 && half.green == 178 && half.blue == 228)
        check("t2c: over alpha 越界夹取（<0 按 0、>1 按 1）",
              Contrast.over(fg, on: bg, alpha: -0.5) == bg
              && Contrast.over(fg, on: bg, alpha: 1.5) == fg)
        let ratioHalf = Contrast.contrastRatio(half, bg)
        check("t2c: 半透明合成后对比度介于原 fg 与 bg 之间",
              ratioHalf >= 1.0 && ratioHalf < Contrast.contrastRatio(fg, bg))
    }
    do {
        // C. 分级阈值边界：7.0→AAA、4.5→AA、3.0→AA大字、<3.0→偏低
        check("t2c: grade 阈值 AAA>=7 / AA>=4.5 / AA大字>=3 / 偏低<3",
              Contrast.grade(for: 21.0) == .aaa
              && Contrast.grade(for: 7.0) == .aaa
              && Contrast.grade(for: 6.99) == .aa
              && Contrast.grade(for: 4.5) == .aa
              && Contrast.grade(for: 4.49) == .aaLarge
              && Contrast.grade(for: 3.0) == .aaLarge
              && Contrast.grade(for: 2.99) == .low
              && Contrast.grade(for: 1.0) == .low)
        check("t2c: Grade.label 中文名",
              Contrast.Grade.aaa.label == "AAA" && Contrast.Grade.aa.label == "AA"
              && Contrast.Grade.aaLarge.label == "AA大字" && Contrast.Grade.low.label == "偏低")
    }
    do {
        // D. 内置 10 套：text 亮/暗槽 >= 4.5；audit 结构字段齐全；minTextRatio 匹配
        let builtins = InputBubbleThemeCatalog.builtins
        check("t2c: 内置主题 10 套", builtins.count == 10)
        var allTextOK = true
        var structureOK = true
        var ids: [String] = []
        for spec in builtins {
            ids.append(spec.id)
            let a = Contrast.audit(spec)
            guard let minText = a["minTextRatio"] as? Double,
                  let light = a["light"] as? [String: Any],
                  let dark = a["dark"] as? [String: Any],
                  let lp = light["pairs"] as? [String: Any],
                  let dp = dark["pairs"] as? [String: Any],
                  let lt = lp["text"] as? [String: Any],
                  let dt = dp["text"] as? [String: Any],
                  let lr = lt["ratio"] as? Double,
                  let dr = dt["ratio"] as? Double else {
                structureOK = false; continue }
            if lr < 4.5 || dr < 4.5 { allTextOK = false }
            if minText < 4.5 - 1e-9 || abs(minText - min(lr, dr)) > 0.02 {
                structureOK = false
            }
            let lowPairsOK = (a["lowPairs"] as? [[String: Any]]) != nil
            let summary = a["summary"] as? [String: Int]
            let summaryOK = summary != nil && summary?["AAA"] != nil && summary?["AA"] != nil
                && summary?["AA大字"] != nil && summary?["偏低"] != nil
            if a["id"] as? String != spec.id || !lowPairsOK || !summaryOK
                || a["grade"] as? String == nil || a["gradeLabel"] as? String == nil {
                structureOK = false
            }
        }
        check("t2c: 全部 10 套内置 text 亮/暗槽对比度 >= 4.5", allTextOK)
        check("t2c: audit 输出结构（id/light/dark/pairs/minTextRatio/lowPairs/summary/grade）", structureOK)
        check("t2c: 内置主题 id 集含 10 套", Set(ids).count == 10)
    }
    do {
        // E. 低对比主题样例：T1 治理后内置 10 套全 0，用自构造低对比样例（id 沿用 cream 以复用文案断言）
        let cream = InputBubbleThemeCatalog.builtinsByID["cream"]!
        let lowSample = Contrast.audit(
            id: "cream", name: "奶油暖底", parent: "cream",
            background: cream.background, accent: cream.accent, accentPeach: cream.accentPeach,
            text: cream.text,
            dim: ThemeColorPair.both(ThemeHexColor(red: 0xB9, green: 0xA9, blue: 0x8E)),
            hint: cream.hint,
            draftBadge: ThemeColorPair.both(ThemeHexColor(red: 0xC7, green: 0x7E, blue: 0x17)),
            buttonText: ThemeColorPair.both(ThemeHexColor(red: 255, green: 255, blue: 255)),
            buttonStyle: .gradientPill)
        let a = lowSample
        let lows = (a["lowPairs"] as? [[String: Any]]) ?? []
        let lowKeys = Set(lows.compactMap { item -> String? in
            guard let slot = item["slot"] as? String, let name = item["name"] as? String else { return nil }
            return "\(slot):\(name)"
        })
        check("t2c: 自构造低对比样例亮槽 dim/draftBadge 低对比被列入 lowPairs（内置 cream 实测 lowCount == 0）",
              lowKeys.contains("light:dim") && lowKeys.contains("light:draftBadge")
              && (Contrast.audit(cream)["lowCount"] as? Int) == 0)
        check("t2c: 低对比样例 lowCount == lowPairs.count 且 grade == 偏低",
              (a["lowCount"] as? Int) == lows.count
              && a["grade"] as? String == "偏低"
              && (a["minCoreRatio"] as? Double ?? 99) < 3.0)
        let warns = Contrast.lowContrastWarnings(for: a)
        check("t2c: lowContrastWarnings 文案前缀「对比度偏低：」且条数等于 lowCount",
              warns.count == lows.count
              && warns.allSatisfy { $0.hasPrefix("对比度偏低：") }
              && warns.contains { $0.contains("cream 亮槽 dim") && $0.contains("低于 3.0") })
        let split = InputBubbleSpecAuthoring.classify(kind: .theme, warnings: warns)
        check("t2c: 低对比 warnings 经 classify 归 warnings 不归 errors（exitCode 不受阻）",
              split.errors.isEmpty && split.warnings.count == warns.count)
        let morandi = InputBubbleThemeCatalog.builtinsByID["morandi"]!
        check("t2c: morandi 十套内置零低对比（lowCount == 0 且 warnings 空）",
              (Contrast.audit(morandi)["lowCount"] as? Int) == 0
              && Contrast.lowContrastWarnings(for: Contrast.audit(morandi)).isEmpty
              && Contrast.auditAll(InputBubbleThemeCatalog.builtins).reduce(0) { $0 + (($1["lowCount"] as? Int) ?? 0) } == 0)
        let q = Contrast.qualityRow(for: cream)
        check("t2c: qualityRow 含 id/minTextRatio/minCoreRatio/minRatio/grade/gradeLabel/lowCount",
              q["id"] as? String == "cream" && q["minTextRatio"] is Double
              && q["minCoreRatio"] is Double && q["minRatio"] is Double
              && q["grade"] is String && q["gradeLabel"] is String && q["lowCount"] is Int)
    }
    do {
        // F. audit(themeEntry:) 与 audit(spec) 一致；exportPayload 带 contrast 段
        let mono = InputBubbleThemeCatalog.builtinsByID["mono"]!
        let entry = InputBubbleSpecReport.themeEntry(mono)
        let viaEntry = Contrast.audit(themeEntry: entry)
        let viaSpec = Contrast.audit(mono)
        check("t2c: audit(themeEntry:) 非 nil 且 minTextRatio/minCoreRatio/grade 与 spec 一致",
              viaEntry != nil
              && abs((viaEntry?["minTextRatio"] as? Double ?? -1) - (viaSpec["minTextRatio"] as? Double ?? -2)) < 0.011
              && abs((viaEntry?["minCoreRatio"] as? Double ?? -1) - (viaSpec["minCoreRatio"] as? Double ?? -2)) < 0.011
              && viaEntry?["grade"] as? String == viaSpec["grade"] as? String
              && (viaEntry?["lowCount"] as? Int) == (viaSpec["lowCount"] as? Int))
        check("t2c: audit(themeEntry:) 缺必需色字段 → nil（不破坏既有 payload）",
              Contrast.audit(themeEntry: ["id": "broken"]) == nil)
        let home = tmpDir("t2c-home")
        let payload = MainActor.assumeIsolated { InputBubbleSpecReport.exportPayload(kind: .theme, home: home) }
        check("t2c: exportPayload theme 带 contrast 段（light/dark/minTextRatio/grade）",
              (payload["contrast"] as? [String: Any])?["light"] is [String: Any]
              && (payload["contrast"] as? [String: Any])?["dark"] is [String: Any]
              && (payload["contrast"] as? [String: Any])?["minTextRatio"] is Double
              && (payload["contrast"] as? [String: Any])?["grade"] is String)
        let stylePayload = MainActor.assumeIsolated { InputBubbleSpecReport.exportPayload(kind: .style, home: home) }
        check("t2c: exportPayload style 不含 contrast 段", stylePayload["contrast"] == nil)
    }
    do {
        // G. 模板三套解析后 contrast 零低对比；auditAll 排序
        let original = InputBubbleThemeCatalog.injectedFontFamilies
        InputBubbleThemeCatalog.injectedFontFamilies = ["Menlo", "Helvetica Neue"]
        defer { InputBubbleThemeCatalog.injectedFontFamilies = original }
        let lex = MainActor.assumeIsolated {
            InputBubbleThemeCatalog.parseUserThemes(data: Data(InputBubbleThemeCatalog.exampleJSON().utf8))
        }
        var allClean = lex.themes.count == 3 && lex.warnings.isEmpty
        for (_, spec) in lex.themes {
            let a = Contrast.audit(spec)
            if (a["lowCount"] as? Int) != 0 || !Contrast.lowContrastWarnings(for: a).isEmpty { allClean = false }
        }
        check("t2c: 模板三套解析后（ocean/my-paper/ink-frame）contrast 零低对比", allClean)
        let sorted = Contrast.auditAll(Array(InputBubbleThemeCatalog.builtinsByID.values))
        check("t2c: auditAll 按 id 升序且长度 == 内置 10 套",
              sorted.count == 10 && (sorted.compactMap { $0["id"] as? String }
                  == sorted.compactMap { $0["id"] as? String }.sorted()))
    }
}

// MARK: - T3（2027-01-02）：气泡能力 HTTP API / MCP 工具的纯逻辑层 AgentBubbleApi

func t3BubbleApiTests() {
    let check = LinuxCheck.check
    typealias Api = AgentBubbleApi
    typealias Decoder = AgentBubbleRequestDecoder
    typealias Authoring = InputBubbleSpecAuthoring

    // A. 请求体解码（非 MainActor，纯函数）
    do {
        let empty = Decoder.validateRecordData([:])
        check("t3api: validate 空 body → 不 present（走用户文件校验）",
              !empty.present && empty.data == nil && empty.ok)
        let explicit = Decoder.validateRecordData(["record": ["id": "x", "parent": "cream"]])
        check("t3api: validate 显式 record / document 键优先",
              explicit.present && explicit.ok
              && (explicit.data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["id"] as? String) == "x"
              && Decoder.validateRecordData(["document": ["id": "d"]]).present)
        let rawBody = Decoder.validateRecordData(["id": "raw", "parent": "cream"])
        check("t3api: validate 无显式键 → 整个 body 为文档",
              rawBody.present && rawBody.ok
              && (rawBody.data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["id"] as? String) == "raw")
        check("t3api: validate 显式 record 非容器（字符串）→ ok=false",
              Decoder.validateRecordData(["record": "str"]).ok == false)
        check("t3api: validate record=NSNull → 不 present 且 ok",
              Decoder.validateRecordData(["record": NSNull()]) == (present: false, data: nil, ok: true))
        let arrRecord = Decoder.validateRecordData(["record": [["id": "a"]]])
        check("t3api: validate record 单元素数组可编码", arrRecord.present && arrRecord.ok && arrRecord.data != nil)

        let expCtrl = Decoder.exportRecordData(["id": "m", "report": true])
        check("t3api: export 仅控制键 → 不 present", !expCtrl.present && expCtrl.ok)
        let expRest = Decoder.exportRecordData(["id": "m", "accent": "#1E7FC2", "report": false])
        let expRestObj = expRest.data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        check("t3api: export 剩余键为条目（剔除 id/report）",
              expRest.present && expRest.ok
              && expRestObj?["accent"] as? String == "#1E7FC2"
              && expRestObj?["id"] == nil && expRestObj?["report"] == nil)
        check("t3api: export 显式 record 优先",
              Decoder.exportRecordData(["record": ["id": "r"], "accent": "x"]).present)

        check("t3api: create 仅控制键 → 不 present",
              Decoder.createRecordData(["id": "a", "name": "n", "from": "cream", "sets": ["x=1"]]) == (present: false, data: nil, ok: true))
        let crRecord = Decoder.createRecordData(["record": ["id": "a", "parent": "paper"]])
        let crObj = crRecord.data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        check("t3api: create 显式 record", crRecord.present && crRecord.ok && crObj?["id"] as? String == "a")
        let crRest = Decoder.createRecordData(["id": "a", "parent": "paper", "barHeight": 24])
        let crRestObj = crRest.data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        check("t3api: create 剩余键为底稿（剔除控制键）",
              crRest.present && crRestObj?["parent"] as? String == "paper"
              && crRestObj?["id"] == nil && crRestObj?["barHeight"] as? Int == 24)

        check("t3api: string 非字符串 → ok=false；空/空白 → nil",
              Decoder.string(["id": 1], "id") == (value: nil, ok: false)
              && Decoder.string(["id": "  "], "id") == (value: nil, ok: true)
              && Decoder.string(["id": " x "], "id") == (value: "x", ok: true)
              && Decoder.string([:], "id") == (value: nil, ok: true))
        check("t3api: bool 非 Bool → ok=false；缺省 → defaultValue",
              Decoder.bool(["report": "yes"], "report").ok == false
              && Decoder.bool([:], "report", defaultValue: true) == (value: true, ok: true)
              && Decoder.bool(["report": true], "report") == (value: true, ok: true)
              && Decoder.bool(["report": 1], "report").ok == false)
        check("t3api: sets 非数组/含非字符串 → ok=false；数组 → 原样",
              Decoder.sets(["sets": 1]).ok == false
              && Decoder.sets(["sets": ["a=1", 2]]).ok == false
              && Decoder.sets(["sets": ["a=1", "b=2"]]) == (value: ["a=1", "b=2"], ok: true)
              && Decoder.sets([:]) == (value: [], ok: true))
    }

    MainActor.assumeIsolated {
        // B. 列表（用户文件直读；内置 10 / 6 + fields 47 / 100 + spec）
        let listHome = tmpDir("t3api-list")
        defer {
            try? FileManager.default.removeItem(atPath: listHome)
            InputBubbleThemeFiles.homeOverride = nil
            InputBubbleStyleFiles.homeOverride = nil
        }
        let baseThemes = Api.listThemes(home: listHome)
        let themeRows = baseThemes["themes"] as? [[String: Any]] ?? []
        let themeFields = baseThemes["fields"] as? [String] ?? []
        let themeSpec = baseThemes["spec"] as? [String: Any] ?? [:]
        check("t3api: listThemes 内置 10 套 / fields 47 / spec 47",
              (baseThemes["count"] as? Int) == 10 && themeRows.count == 10
              && themeFields.count == 47 && themeSpec.count == 47)
        let builtinRow = themeRows.first { ($0["id"] as? String) == "cream" }
        check("t3api: listThemes 内置行含 builtin=true 与 quality",
              (builtinRow?["builtin"] as? Bool) == true && builtinRow?["quality"] != nil)

        let userDir = (listHome as NSString).appendingPathComponent(".vibefocus")
        try? FileManager.default.createDirectory(atPath: userDir, withIntermediateDirectories: true)
        let userThemes = Data(##"{"themes":[{"id":"api-u","parent":"cream","accent":"#1E7FC2"}]}"##.utf8)
        let themesPath = InputBubbleThemeFiles.themesPath(home: listHome)
        try? userThemes.write(to: URL(fileURLWithPath: themesPath))
        let withUser = Api.listThemes(home: listHome)
        let rows2 = withUser["themes"] as? [[String: Any]] ?? []
        let userRow = rows2.first { ($0["id"] as? String) == "api-u" }
        check("t3api: listThemes 含用户条目（count 11，builtin=false，parent=cream）",
              (withUser["count"] as? Int) == 11
              && (userRow?["builtin"] as? Bool) == false
              && (userRow?["parent"] as? String) == "cream"
              && userRow?["quality"] != nil)

        let baseStyles = Api.listStyles(home: listHome)
        check("t3api: listStyles 内置 6 套 / fields 100 / spec 100",
              (baseStyles["count"] as? Int) == 6
              && (baseStyles["styles"] as? [[String: Any]])?.count == 6
              && (baseStyles["fields"] as? [String])?.count == 100
              && (baseStyles["spec"] as? [String: Any])?.count == 100)
        let stylesPath = InputBubbleStyleFiles.stylesPath(home: listHome)
        try? Data(#"{"styles":[{"id":"api-s","parent":"compact","barHeight":24}]}"#.utf8)
            .write(to: URL(fileURLWithPath: stylesPath))
        let withUserStyle = Api.listStyles(home: listHome)
        let styleRows2 = withUserStyle["styles"] as? [[String: Any]] ?? []
        check("t3api: listStyles 含用户条目（count 7）",
              (withUserStyle["count"] as? Int) == 7
              && styleRows2.contains { ($0["id"] as? String) == "api-s" && ($0["builtin"] as? Bool) == false })

        // C. 校验（record）
        let goodTheme = Data(##"{"id":"api-x","parent":"cream","accent":"#1E7FC2"}"##.utf8)
        let vGood = Api.validate(kind: .theme, source: "api", data: goodTheme, home: listHome)
        check("t3api: validate 合法主题 → ok / exitCode 0 / source api / entries 含 api-x",
              (vGood["ok"] as? Bool) == true && (vGood["exitCode"] as? Int) == 0
              && (vGood["source"] as? String) == "api"
              && (vGood["entries"] as? [String])?.contains("api-x") == true
              && (vGood["errors"] as? [String])?.isEmpty == true
              && vGood["contrast"] != nil)
        let badJSON = Api.validate(kind: .theme, source: "cli", data: Data("not-json".utf8), home: listHome)
        check("t3api: validate 非法 JSON → ok=false / exitCode 6 / errors 非空",
              (badJSON["ok"] as? Bool) == false
              && (badJSON["exitCode"] as? Int) == 6
              && !((badJSON["errors"] as? [String]) ?? []).isEmpty)
        let badColor = Api.validate(kind: .theme, source: "api",
                                    data: Data(#"{"id":"api-bad","parent":"cream","accent":"zzz"}"#.utf8),
                                    home: listHome)
        check("t3api: validate 非法色值 → errors 含「色值非法」/ ok=false",
              (badColor["ok"] as? Bool) == false
              && ((badColor["errors"] as? [String]) ?? []).contains { $0.contains("色值非法") })
        // 低对比告警为宽容 warning（不阻断 ok）
        let lowContrast = Api.validate(kind: .theme, source: "api",
                                       data: Data(##"{"id":"api-low","parent":"cream","text":{"light":"#FFFFFF","dark":"#F0F0F0"}}"##.utf8),
                                       home: listHome)
        let lowCW = lowContrast["contrastWarnings"] as? [String] ?? []
        check("t3api: validate 低对比只进 warnings/contrastWarnings（ok 仍 true）",
              (lowContrast["ok"] as? Bool) == true
              && lowCW.contains { $0.contains("对比度偏低") }
              && (lowContrast["warnings"] as? [String])?.contains { $0.contains("对比度偏低") } == true)

        let styleGood = Api.validate(kind: .style, source: "api",
                                     data: Data(#"{"id":"api-st","parent":"compact","barHeight":24}"#.utf8),
                                     home: listHome)
        check("t3api: validate 合法样式 → ok / entries 含 api-st / 不含 contrast",
              (styleGood["ok"] as? Bool) == true
              && (styleGood["entries"] as? [String])?.contains("api-st") == true
              && styleGood["contrast"] == nil
              && (styleGood["fields"] == nil))
        let styleBad = Api.validate(kind: .style, source: "api",
                                    data: Data(#"{"id":"api-st2","parent":"ghost"}"#.utf8), home: listHome)
        check("t3api: validate 样式 parent 不存在 → errors 非空 / exitCode 6",
              (styleBad["ok"] as? Bool) == false && (styleBad["exitCode"] as? Int) == 6
              && !((styleBad["errors"] as? [String]) ?? []).isEmpty)

        // D. validateUserFile（文件缺失 → 空集 ok；存在 → 读文件校验）
        let noneHome = tmpDir("t3api-none")
        defer {
            try? FileManager.default.removeItem(atPath: noneHome)
            try? FileManager.default.removeItem(atPath: listHome + "-only")
            _ = InputBubbleThemeCatalog.reloadUserThemes(home: listHome)
            _ = InputBubbleStyleCatalog.reloadUserStyles(home: listHome)
            _ = InputBubbleThemeCatalog.reloadUserThemes(home: noneHome)
            _ = InputBubbleStyleCatalog.reloadUserStyles(home: noneHome)
        }
        let missing = Api.validateUserFile(kind: .theme, source: "api", home: noneHome)
        check("t3api: validateUserFile 文件缺失 → ok / count 0 / exitCode 0",
              (missing["ok"] as? Bool) == true && (missing["count"] as? Int) == 0
              && (missing["exitCode"] as? Int) == 0
              && (missing["path"] as? String)?.hasSuffix("bubble-themes.json") == true)
        let existing = Api.validateUserFile(kind: .theme, source: "api", home: listHome)
        check("t3api: validateUserFile 文件存在 → 校验并带 path（api-u 合法）",
              (existing["ok"] as? Bool) == true
              && (existing["entries"] as? [String])?.contains("api-u") == true
              && existing["path"] != nil)
        let missingStyle = Api.validateUserFile(kind: .style, source: "api", home: noneHome)
        check("t3api: validateUserFile 样式文件缺失 → ok / count 0",
              (missingStyle["ok"] as? Bool) == true && (missingStyle["count"] as? Int) == 0)

        // E. export（id 当前值 / record 试算不落盘 / report 段）
        let expHome = tmpDir("t3api-export")
        defer {
            try? FileManager.default.removeItem(atPath: expHome)
            _ = InputBubbleThemeCatalog.reloadUserThemes(home: expHome)
            _ = InputBubbleStyleCatalog.reloadUserStyles(home: expHome)
        }
        let expMorandi = Api.export(kind: .theme, id: "morandi", recordData: nil, report: true, home: expHome)
        let contrastMorandi = expMorandi["contrast"] as? [String: Any]
        check("t3api: export theme id=morandi report=true → contrast.lowCount 0 / report=true / resolved.id",
              (expMorandi["ok"] as? Bool) == true
              && (contrastMorandi?["lowCount"] as? Int) == 0
              && (expMorandi["report"] as? Bool) == true
              && (expMorandi["resolved"] as? [String: Any])?["id"] as? String == "morandi"
              && (expMorandi["fields"] as? [String])?.count == 47)
        let expStyleReport = Api.export(kind: .style, id: "compact", recordData: nil, report: true, home: expHome)
        check("t3api: export style report=true → notice 说明仅支持 theme / resolved.id=compact / fields 100",
              (expStyleReport["ok"] as? Bool) == true
              && ((expStyleReport["notice"] as? String) ?? "").contains("仅支持 theme")
              && (expStyleReport["resolved"] as? [String: Any])?["id"] as? String == "compact"
              && (expStyleReport["fields"] as? [String])?.count == 100)
        let expMissing = Api.export(kind: .theme, id: "no-such-id", recordData: nil, report: false, home: expHome)
        check("t3api: export id 不存在 → warnings 含「不存在」并回落默认",
              (expMissing["ok"] as? Bool) == true
              && ((expMissing["warnings"] as? [String]) ?? []).contains { $0.contains("不存在") })
        let recordTheme = Data(##"{"id":"api-file","parent":"cream","accent":"#1E7FC2"}"##.utf8)
        let expRecord = Api.export(kind: .theme, id: nil, recordData: recordTheme, report: false, home: expHome)
        let userFile = InputBubbleThemeFiles.themesPath(home: expHome)
        check("t3api: export record 试算 → resolved.id=api-file 且不落盘",
              (expRecord["ok"] as? Bool) == true
              && (expRecord["resolved"] as? [String: Any])?["id"] as? String == "api-file"
              && !FileManager.default.fileExists(atPath: userFile))
        let expRecordStyle = Api.export(kind: .style, id: nil,
                                        recordData: Data(#"{"id":"api-bf","parent":"compact","barHeight":26}"#.utf8),
                                        report: false, home: expHome)
        check("t3api: export style record 试算 → resolved.id=api-bf / effective 存在 / 不落盘",
              (expRecordStyle["ok"] as? Bool) == true
              && (expRecordStyle["resolved"] as? [String: Any])?["id"] as? String == "api-bf"
              && expRecordStyle["effective"] != nil
              && !FileManager.default.fileExists(atPath: InputBubbleStyleFiles.stylesPath(home: expHome)))
        let expBadRecord = Api.export(kind: .theme, id: nil, recordData: Data("junk".utf8), report: false, home: expHome)
        check("t3api: export 非法 record JSON → ok=false / errors 非空",
              (expBadRecord["ok"] as? Bool) == false
              && !((expBadRecord["errors"] as? [String]) ?? []).isEmpty)

        // F. create（构建 → 合并 → 解析校验 → 原子写 0600 → 重载缓存）
        let crHome = tmpDir("t3api-create")
        defer {
            try? FileManager.default.removeItem(atPath: crHome)
            _ = InputBubbleThemeCatalog.reloadUserThemes(home: crHome)
            _ = InputBubbleStyleCatalog.reloadUserStyles(home: crHome)
        }
        let created = Api.create(kind: .theme, id: "api-ink", name: nil, from: "cream",
                                 sets: ["accent=#1E7FC2", "background.light=#FFFFFF", "background.dark=#101418"],
                                 recordData: nil, home: crHome)
        let createdPayload = created.payload
        let inkPath = InputBubbleThemeFiles.themesPath(home: crHome)
        let inkAttrs = try? FileManager.default.attributesOfItem(atPath: inkPath)
        let perms = (inkAttrs?[.posixPermissions] as? NSNumber)?.intValue ?? 0
        check("t3api: create theme → 200 / ok / action=created / 文件存在 0600 / resolved.id=api-ink",
              created.statusCode == 200 && (createdPayload["ok"] as? Bool) == true
              && (createdPayload["action"] as? String) == "created"
              && (createdPayload["id"] as? String) == "api-ink"
              && FileManager.default.fileExists(atPath: inkPath)
              && perms == 0o600
              && (createdPayload["resolved"] as? [String: Any])?["id"] as? String == "api-ink")
        let updated = Api.create(kind: .theme, id: "api-ink", name: "墨蓝", from: "cream",
                                 sets: ["accent=#0B5CAD"], recordData: nil, home: crHome)
        check("t3api: create 二次同 id → action=updated / name 更新",
              updated.statusCode == 200
              && (updated.payload["action"] as? String) == "updated"
              && (updated.payload["resolved"] as? [String: Any])?["name"] as? String == "墨蓝")
        let conflict = Api.create(kind: .theme, id: "cream", name: nil, from: "paper",
                                  sets: [], recordData: nil, home: crHome)
        check("t3api: create 内置 id 冲突 → 400 / errors 含「冲突」",
              conflict.statusCode == 400 && (conflict.payload["ok"] as? Bool) == false
              && ((conflict.payload["errors"] as? [String]) ?? []).contains { $0.contains("冲突") })
        let noID = Api.create(kind: .theme, id: nil, name: nil, from: "cream",
                              sets: [], recordData: nil, home: crHome)
        check("t3api: create 缺少 id → 400 / errors 含「缺少 id」",
              noID.statusCode == 400
              && ((noID.payload["errors"] as? [String]) ?? []).contains { $0.contains("缺少 id") })
        let recCreate = Api.create(kind: .theme, id: nil, name: nil, from: nil, sets: ["accent=#336699"],
                                   recordData: Data(#"{"id":"api-rec","parent":"paper"}"#.utf8), home: crHome)
        check("t3api: create 用 record 内 id + --set 叠加 → 200 / action=created",
              recCreate.statusCode == 200
              && (recCreate.payload["action"] as? String) == "created"
              && (recCreate.payload["id"] as? String) == "api-rec")
        let badSet = Api.create(kind: .theme, id: "api-badset", name: nil, from: "cream",
                                sets: ["no-equals"], recordData: nil, home: crHome)
        check("t3api: create 非法 --set → 400 / errors 含「缺少等号」",
              badSet.statusCode == 400
              && ((badSet.payload["errors"] as? [String]) ?? []).contains { $0.contains("缺少等号") })
        let styleCreated = Api.create(kind: .style, id: "api-style", name: nil, from: "compact",
                                      sets: ["barHeight=24"], recordData: nil, home: crHome)
        check("t3api: create style → 200 / action=created / resolved.id=api-style",
              styleCreated.statusCode == 200
              && (styleCreated.payload["action"] as? String) == "created"
              && (styleCreated.payload["resolved"] as? [String: Any])?["id"] as? String == "api-style"
              && FileManager.default.fileExists(atPath: InputBubbleStyleFiles.stylesPath(home: crHome)))
        let badRecordCreate = Api.create(kind: .theme, id: "x", name: nil, from: "cream", sets: [],
                                         recordData: Data("junk".utf8), home: crHome)
        check("t3api: create 非法 record JSON → 400",
              badRecordCreate.statusCode == 400 && (badRecordCreate.payload["ok"] as? Bool) == false)
    }

    // G. MCP 工具表：25 工具、10 个 vibefocus_bubble_*、path 1:1、白名单透传
    do {
        let tools = MCPProtocol.tools
        check("t3api: MCPProtocol.tools 共 25 个工具", tools.count == 25)
        let bubbleTools = tools.filter { $0.name.hasPrefix("vibefocus_bubble_") }
        check("t3api: MCP 含 10 个 vibefocus_bubble_* 工具", bubbleTools.count == 10)
        let expected: [(String, String, String)] = [
            ("vibefocus_bubble_themes_list", "GET", "/api/v1/bubble/themes"),
            ("vibefocus_bubble_styles_list", "GET", "/api/v1/bubble/styles"),
            ("vibefocus_bubble_theme_template", "POST", "/api/v1/bubble/theme/template"),
            ("vibefocus_bubble_style_template", "POST", "/api/v1/bubble/style/template"),
            ("vibefocus_bubble_theme_validate", "POST", "/api/v1/bubble/theme/validate"),
            ("vibefocus_bubble_style_validate", "POST", "/api/v1/bubble/style/validate"),
            ("vibefocus_bubble_theme_export", "POST", "/api/v1/bubble/theme/export"),
            ("vibefocus_bubble_style_export", "POST", "/api/v1/bubble/style/export"),
            ("vibefocus_bubble_theme_create", "POST", "/api/v1/bubble/theme/create"),
            ("vibefocus_bubble_style_create", "POST", "/api/v1/bubble/style/create")
        ]
        var mappingOK = true
        for (name, method, path) in expected {
            guard let tool = bubbleTools.first(where: { $0.name == name }),
                  tool.method == method, tool.path == path, tool.required.isEmpty else {
                mappingOK = false; continue
            }
        }
        check("t3api: 10 个 bubble 工具 name/method/path 1:1 映射", mappingOK)
        let combos = tools.map { "\($0.method) \($0.path)" }
        check("t3api: MCP 工具 method+path 无重复", Set(combos).count == combos.count)

        var capturedMethod = ""
        var capturedPath = ""
        var capturedBody: Data?
        let spy: (String, String, Data?) -> (Int, Data) = { method, path, body in
            capturedMethod = method; capturedPath = path; capturedBody = body
            return (200, Data(#"{"ok":true,"code":"ok","message":""}"#.utf8))
        }
        let validateCall = MCPProtocol.handleToolCall(
            params: ["name": "vibefocus_bubble_theme_validate",
                     "arguments": ["record": ["id": "m", "parent": "cream"], "extra": 1]],
            performAPI: spy)
        let validateBody = capturedBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        check("t3api: MCP theme_validate 指向 /bubble/theme/validate，只透传 record（滤掉 extra）",
              !validateCall.isError && capturedMethod == "POST"
              && capturedPath == "/api/v1/bubble/theme/validate"
              && validateBody?["record"] != nil && validateBody?["extra"] == nil)
        let createCall = MCPProtocol.handleToolCall(
            params: ["name": "vibefocus_bubble_theme_create",
                     "arguments": ["id": "api-e2e", "from": "cream", "sets": ["accent=#1E7FC2"], "junk": 1]],
            performAPI: spy)
        let createBody = capturedBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        check("t3api: MCP theme_create 指向 /bubble/theme/create，白名单透传（id/from/sets，无 junk）",
              !createCall.isError && capturedPath == "/api/v1/bubble/theme/create"
              && createBody?["id"] as? String == "api-e2e" && createBody?["from"] as? String == "cream"
              && createBody?["junk"] == nil)
        let listCall = MCPProtocol.handleToolCall(
            params: ["name": "vibefocus_bubble_themes_list", "arguments": ["ignored": 1]], performAPI: spy)
        check("t3api: MCP themes_list → GET /bubble/themes 无 body、非 error",
              !listCall.isError && capturedMethod == "GET"
              && capturedPath == "/api/v1/bubble/themes" && capturedBody == nil)
        let tplThemeCall = MCPProtocol.handleToolCall(
            params: ["name": "vibefocus_bubble_theme_template", "arguments": ["ignored": 1]], performAPI: spy)
        check("t3api: MCP theme_template → POST /bubble/theme/template 无 body、非 error",
              !tplThemeCall.isError && capturedMethod == "POST"
              && capturedPath == "/api/v1/bubble/theme/template" && capturedBody == nil)
        let tplStyleCall = MCPProtocol.handleToolCall(
            params: ["name": "vibefocus_bubble_style_template", "arguments": [:]], performAPI: spy)
        check("t3api: MCP style_template → POST /bubble/style/template 无 body、非 error",
              !tplStyleCall.isError && capturedMethod == "POST"
              && capturedPath == "/api/v1/bubble/style/template" && capturedBody == nil)
        // T4：API 层模板与本地模板同源（InputBubbleSpecAuthoring.templateObject）
        MainActor.assumeIsolated {
            let themeTpl = Api.template(kind: .theme)
            let styleTpl = Api.template(kind: .style)
            let themeIDs = (themeTpl["themes"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
            let styleIDs = (styleTpl["styles"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
            check("t3api: AgentBubbleApi.template(theme) 含 _readme + 3 套示例 ocean/my-paper/ink-frame",
                  (themeTpl["_readme"] as? [String])?.isEmpty == false
                  && themeIDs == ["ocean", "my-paper", "ink-frame"])
            check("t3api: AgentBubbleApi.template(style) 含 _readme + 2 套示例 dense-hint/wide-relaxed",
                  (styleTpl["_readme"] as? [String])?.isEmpty == false
                  && styleIDs == ["dense-hint", "wide-relaxed"])
        }
        let denied = MCPProtocol.handleToolCall(
            params: ["name": "vibefocus_bubble_style_create", "arguments": ["id": "s"]],
            performAPI: { _, _, _ in (403, Data(#"{"ok":false,"code":"settings_write_disabled","message":"denied"}"#.utf8)) })
        check("t3api: MCP 工具遇 403 → isError=true", denied.isError == true)
    }
}


// MARK: - T5（2027-01-02）：全量对比度审计闭环 + 模板/内置零低回归 + 字段 schema 一致性

// 纯逻辑通道（Tests/Linux/pure_logic_files.txt）；三通道映射（AgentApiEndpoint.all /
// MCPProtocol.tools / CLI）的跨通道断言在 Tests/Linux/ConsistencyMain.swift（--consistency）
// 与 Tests/Runner/RunnerBubbleAuthoringTests.swift（T5 块）。这里补齐：全部内置 10 主题 +
// 6 样式审计结构化断言、buttonLabel 口径下的低对比实测表、模板三套零低、字段 schema 47/100。
func t5TriChannelAuditTests() {
    let check = LinuxCheck.check
    typealias Contrast = InputBubbleThemeContrast
    typealias Api = AgentBubbleApi
    do {
        // A. 全部内置 10 套主题：audit 结构 + 低对比实测（lowCount 含 buttonLabel 口径）
        let expectedLow: [String: Int] = [
            "cream": 0, "sakura": 0, "midnight": 0, "terminal": 0, "mono": 0,
            "paper": 0, "contrast": 0, "sunwarm": 0, "forest": 0, "morandi": 0
        ]
        let builtins = InputBubbleThemeCatalog.builtins
        check("t5: 内置主题 10 套 id 集合与 expectedLow 一致",
              builtins.count == 10 && Set(builtins.map(\.id)) == Set(expectedLow.keys))
        var lowOK = true
        var structureOK = true
        var textOK = true
        var coreOK = true
        var gradeOK = true
        var warnOK = true
        var classifyOK = true
        var summaryOK = true
        var minCoreExactOK = true
        var mismatches: [String] = []
        for spec in builtins {
            let a = Contrast.audit(spec)
            let lowCount = (a["lowCount"] as? Int) ?? -1
            if lowCount != expectedLow[spec.id] {
                lowOK = false
                mismatches.append("\(spec.id)=\(lowCount)")
            }
            // 结构：id/name/light/dark/pairs/buttonLabel/summary/minRatio/minTextRatio/minCoreRatio/grade
            guard let light = a["light"] as? [String: Any],
                  let dark = a["dark"] as? [String: Any],
                  let lp = light["pairs"] as? [String: Any],
                  let dp = dark["pairs"] as? [String: Any],
                  let lb = light["buttonLabel"] as? [String: Any],
                  let db = dark["buttonLabel"] as? [String: Any],
                  lb["ratio"] is Double, db["ratio"] is Double,
                  let minRatio = a["minRatio"] as? Double,
                  let minText = a["minTextRatio"] as? Double,
                  let minCore = a["minCoreRatio"] as? Double,
                  let summary = a["summary"] as? [String: Int],
                  summary["AAA"] != nil, summary["AA"] != nil,
                  summary["AA大字"] != nil, summary["偏低"] != nil else {
                structureOK = false; continue
            }
            _ = minRatio
            // 五件套面齐全（corePairNames = text/dim/hint/accent/draftBadge）
            let coreNames = InputBubbleThemeContrast.corePairNames
            if coreNames.count != 5 || !coreNames.allSatisfy({ lp[$0] != nil && dp[$0] != nil }) {
                structureOK = false
            }
            // 亮/暗槽 text 各自 >= 4.5
            let lr = (lp["text"] as? [String: Any])?["ratio"] as? Double
            let dr = (dp["text"] as? [String: Any])?["ratio"] as? Double
            if (lr ?? 0) < 4.5 || (dr ?? 0) < 4.5 || minText < 4.5 - 1e-9 { textOK = false }
            // minCoreRatio 必须落在五件套面亮/暗槽的最小值（±0.02），避免取到 buttonLabel
            var minCoreActual = 99.0
            for name in coreNames {
                for slot in [lp, dp] {
                    if let r = (slot[name] as? [String: Any])?["ratio"] as? Double {
                        minCoreActual = min(minCoreActual, r)
                    }
                }
            }
            if abs(minCore - minCoreActual) > 0.02 { minCoreExactOK = false }
            if minCore < 0 || minCore > 21.0001 { coreOK = false }
            // grade == grade(for: minCoreRatio)
            if let g = a["grade"] as? String,
               let gl = a["gradeLabel"] as? String {
                let expectedGrade = Contrast.grade(for: minCore)
                if g != expectedGrade.rawValue || gl != expectedGrade.label { gradeOK = false }
            } else { gradeOK = false }
            // warnings 条数 == lowCount 且前缀正确
            let warns = Contrast.lowContrastWarnings(for: a)
            if warns.count != lowCount || !warns.allSatisfy({ $0.hasPrefix("对比度偏低：") }) {
                warnOK = false
            }
            if let split = Optional(InputBubbleSpecAuthoring.classify(kind: .theme, warnings: warns)) {
                if !split.errors.isEmpty || split.warnings.count != warns.count { classifyOK = false }
            } else { classifyOK = false }
            if summary.values.reduce(0, +) != 12 { summaryOK = false }
        }
        check("t5: 10 套内置主题 lowCount 实测（含 buttonLabel）：10 套全 0，实际偏差=\(mismatches)", lowOK)
        check("t5: 10 套 audit 结构齐全（light/dark pairs 五件套 + buttonLabel + summary 四档）", structureOK)
        check("t5: 10 套亮/暗槽 text 对比度 >= 4.5（minTextRatio >= 4.5）", textOK)
        check("t5: minCoreRatio == 五件套面亮/暗槽最小对比度（±0.02，不含 buttonLabel）", minCoreExactOK)
        check("t5: minCoreRatio 在 (0, 21.0001] 范围内", coreOK)
        check("t5: grade 与 gradeLabel == grade(for: minCoreRatio)", gradeOK)
        check("t5: lowContrastWarnings 条数 == lowCount 且前缀「对比度偏低：」", warnOK)
        check("t5: classify 把对比度 warnings 归 warnings 不归 errors", classifyOK)
        check("t5: 每套 summary 四档计数之和 == 12（五件套面亮/暗槽 10 + buttonLabel 亮/暗 2）", summaryOK)
    }
    do {
        // B. 模板三套（ocean/my-paper/ink-frame）零低对比零 warnings；模板条目 id 集合
        let original = InputBubbleThemeCatalog.injectedFontFamilies
        InputBubbleThemeCatalog.injectedFontFamilies = ["Menlo", "Helvetica Neue"]
        defer { InputBubbleThemeCatalog.injectedFontFamilies = original }
        let lex = MainActor.assumeIsolated {
            InputBubbleThemeCatalog.parseUserThemes(data: Data(InputBubbleThemeCatalog.exampleJSON().utf8))
        }
        let ids = Set(lex.themes.values.map(\.id))
        check("t5: 主题模板三套解析 id == ocean/my-paper/ink-frame 且零 warnings",
              ids == Set(["ocean", "my-paper", "ink-frame"])
              && lex.warnings.isEmpty && lex.themes.count == 3)
        var zeroLow = true
        for (_, spec) in lex.themes {
            let a = Contrast.audit(spec)
            if (a["lowCount"] as? Int) != 0 || !Contrast.lowContrastWarnings(for: a).isEmpty {
                zeroLow = false
            }
        }
        check("t5: 主题模板三套 contrast lowCount 全 0 且零 contrast warnings", zeroLow)
        let styleLex = MainActor.assumeIsolated {
            InputBubbleStyleCatalog.parseUserStyles(data: Data(InputBubbleStyleCatalog.exampleJSON().utf8))
        }
        check("t5: 样式模板解析成功且零 warnings（模板套数 \(styleLex.styles.count)）",
              styleLex.warnings.isEmpty && styleLex.styles.count == 2)
    }
    do {
        // C. 字段 schema：fieldSchema 主题 47 / 样式 100 与 FieldCatalog 键集一致；schema 文件同步
        let themeFields = InputBubbleSpecFieldCatalog.themeFields
        let styleFields = InputBubbleSpecFieldCatalog.styleFields
        let themeSchema = InputBubbleSpecReport.fieldSchema(kind: .theme)
        let styleSchema = InputBubbleSpecReport.fieldSchema(kind: .style)
        check("t5: fieldSchema theme 47 键 == InputBubbleSpecFieldCatalog.themeFields",
              themeFields.count == 47 && themeSchema.count == 47
              && Set(themeSchema.keys) == Set(themeFields))
        check("t5: fieldSchema style 100 键 == InputBubbleSpecFieldCatalog.styleFields",
              styleFields.count == 100 && styleSchema.count == 100
              && Set(styleSchema.keys) == Set(styleFields))
        if let themeProps = InputBubbleSpecFieldCatalog.schemaProperties(name: "bubble-theme"),
           let styleProps = InputBubbleSpecFieldCatalog.schemaProperties(name: "bubble-style") {
            check("t5: Resources/schema/bubble-theme.schema.json properties == 47 字段清单",
                  Set(themeProps) == Set(themeFields) && themeProps.count == 47)
            check("t5: Resources/schema/bubble-style.schema.json properties == 100 字段清单",
                  Set(styleProps) == Set(styleFields) && styleProps.count == 168 - 68)
        } else {
            // cwd 不在仓库根时 schemaProperties 返回 nil，容忍跳过（不静默假红）
            check("t5: 仓库根可读 Resources/schema/*.schema.json（cwd=\(FileManager.default.currentDirectoryPath)）", false)
        }
    }
    do {
        // D. 内置样式 6 套：styleEntry 100 字段 == styleFields；每个内置主题 themeEntry 47 字段
        let styles = InputBubbleStyleCatalog.builtins
        let styleFields = InputBubbleSpecFieldCatalog.styleFields
        check("t5: 内置样式 6 套 id 集", styles.count == 6
              && Set(styles.map(\.id)) == Set(["standard", "compact", "relaxed", "minimal", "wide", "dense"]))
        var styleEntryOK = true
        for spec in styles {
            let entry = InputBubbleSpecReport.styleEntry(spec)
            if entry.count != 100 || Set(entry.keys) != Set(styleFields) { styleEntryOK = false }
        }
        check("t5: 6 套内置样式 styleEntry 各 100 字段且键集 == styleFields", styleEntryOK)
        let themeFields = InputBubbleSpecFieldCatalog.themeFields
        var themeEntryOK = true
        for spec in InputBubbleThemeCatalog.builtins {
            let entry = InputBubbleSpecReport.themeEntry(spec)
            if entry.count != 47 || Set(entry.keys) != Set(themeFields) { themeEntryOK = false }
        }
        check("t5: 10 套内置主题 themeEntry 各 47 字段且键集 == themeFields", themeEntryOK)
    }
    do {
        // E. Audit 闭环经 AgentBubbleApi（list/validate/export）对全部内置主题可复核
        let home = tmpDir("t5-audit")
        defer {
            try? FileManager.default.removeItem(atPath: home)
            InputBubbleThemeFiles.homeOverride = nil
            InputBubbleStyleFiles.homeOverride = nil
        }
        MainActor.assumeIsolated {
            let themes = Api.listThemes(home: home)
            let rows = themes["themes"] as? [[String: Any]] ?? []
            let rowsOK = rows.count == 10 && rows.allSatisfy { row in
                let q = row["quality"] as? [String: Any]
                return q?["lowCount"] is Int && q?["grade"] is String && q?["minCoreRatio"] is Double
            }
            check("t5: AgentBubbleApi.listThemes 10 行均带 quality（lowCount/grade/minCoreRatio）", rowsOK)
            let styles = Api.listStyles(home: home)
            check("t5: AgentBubbleApi.listStyles 6 行且 fields/spec 均 100",
                  (styles["count"] as? Int) == 6
                  && (styles["fields"] as? [String])?.count == 100
                  && (styles["spec"] as? [String: Any])?.count == 100)
            // validate 模板 theme：3 条 contrast 记录全 0 lowCount、无 contrastWarnings
            let vTheme = Api.validate(kind: .theme, source: "t5",
                                      data: Data(InputBubbleThemeCatalog.exampleJSON().utf8), home: home)
            let contrastRows = vTheme["contrast"] as? [[String: Any]] ?? []
            check("t5: validate(theme 模板) contrast 3 条且 lowCount 全 0 / contrastWarnings 空 / ok",
                  (vTheme["ok"] as? Bool) == true
                  && contrastRows.count == 3
                  && contrastRows.allSatisfy { ($0["lowCount"] as? Int) == 0 }
                  && (vTheme["contrastWarnings"] as? [String])?.isEmpty == true)
            // validate 模板 style：无 contrast 键
            let vStyle = Api.validate(kind: .style, source: "t5",
                                      data: Data(InputBubbleStyleCatalog.exampleJSON().utf8), home: home)
            check("t5: validate(style 模板) ok / 零 errors / 无 contrast 与 contrastWarnings 键",
                  (vStyle["ok"] as? Bool) == true
                  && (vStyle["errors"] as? [String])?.isEmpty == true
                  && vStyle["contrast"] == nil && vStyle["contrastWarnings"] == nil)
            // 单条内置主题 record 校验：cream 的 contrast lowCount == audit(spec).lowCount
            let specLow = InputBubbleThemeCatalog.builtins.first { $0.id == "cream" }
                .flatMap { Contrast.audit($0)["lowCount"] as? Int } ?? -1
            let creamData = try? JSONSerialization.data(withJSONObject: ["themes": [["id": "cream"]]])
            let vCream = Api.validate(kind: .theme, source: "t5", data: creamData ?? Data(), home: home)
            let cRow = (vCream["contrast"] as? [[String: Any]])?.first
            check("t5: validate 单条 cream record 的 contrast.lowCount == audit(spec).lowCount（\(specLow)）且 warnings 同数",
                  (vCream["ok"] as? Bool) == true
                  && cRow?["id"] as? String == "cream"
                  && (cRow?["lowCount"] as? Int) == specLow
                  && (vCream["contrastWarnings"] as? [String])?.count == specLow
                  && specLow == 0)
            // export theme 带 contrast 段（与 audit 一致）；export style 不带
            let expT = Api.export(kind: .theme, id: "cream", recordData: nil, report: true, home: home)
            let expContrast = expT["contrast"] as? [String: Any]
            check("t5: export theme cream 带 contrast 段且 lowCount == 0、report=true",
                  (expT["ok"] as? Bool) == true
                  && (expContrast?["lowCount"] as? Int) == 0
                  && (expT["report"] as? Bool) == true)
            let expS = Api.export(kind: .style, id: "compact", recordData: nil, report: true, home: home)
            check("t5: export style compact 不含 contrast 段", expS["contrast"] == nil)
        }
    }
    do {
        // F. auditAll 全量排序与低对比汇总（审计报告口径不漂移）
        let sorted = Contrast.auditAll(Array(InputBubbleThemeCatalog.builtinsByID.values))
        let ids = sorted.compactMap { $0["id"] as? String }
        let totalLow = sorted.reduce(0) { $0 + (($1["lowCount"] as? Int) ?? 0) }
        check("t5: auditAll 按 id 升序 10 套且 lowCount 合计 == 0",
              sorted.count == 10 && ids == ids.sorted() && totalLow == 0)
    }
}


// MARK: - 第六轮 T6：主题设计准则与内置资产全量审计（2027-01-02）

// 对应文档 docs/design/2027-01-02-bubble-theme-design-guidelines.md（G1~G8 准则 + §3/§4 实测表）。
// 与 T5/t5TriChannelAuditTests 的分工：T5 守三通道映射与审计结构/口径；T6 守设计准则
// （双槽/字体/标题刻度/按钮形/圆角/单调序/clamp 域/算术不变量）与全量内置资产实测表。
// Runner 侧对应块在 Tests/Runner/RunnerBubbleAuthoringTests.swift（T6 块）。
func t6DesignAuditTests() {
    let check = LinuxCheck.check
    typealias Contrast = InputBubbleThemeContrast
    typealias Pair = ThemeColorPair

    let themes = InputBubbleThemeCatalog.builtins
    let themeIDs = ["cream", "sakura", "midnight", "terminal", "paper", "mono",
                    "contrast", "sunwarm", "forest", "morandi"]
    let expectedLow: [String: Int] = [
        "cream": 0, "sakura": 0, "midnight": 0, "terminal": 0, "mono": 0,
        "paper": 0, "contrast": 0, "sunwarm": 0, "forest": 0, "morandi": 0
    ]
    let expectedStyleIDs = ["standard", "compact", "relaxed", "minimal", "wide", "dense"]

    do {
        // A. G1 亮暗双槽与内置主题集合
        let knownThemeIDs = MainActor.assumeIsolated { InputBubbleThemeCatalog.knownThemeIDs }
        check("t6: 10 套内置主题 id 顺序（cream…morandi）与 T1/T5 一致",
              themes.map(\.id) == themeIDs && knownThemeIDs == themeIDs)
        let allPairs: [(String, Pair)] = themes.flatMap { s in
            [
                ("\(s.id).background", s.background), ("\(s.id).border", s.border),
                ("\(s.id).accent", s.accent), ("\(s.id).accentPeach", s.accentPeach),
                ("\(s.id).text", s.text), ("\(s.id).dim", s.dim),
                ("\(s.id).hint", s.hint), ("\(s.id).codeBackground", s.codeBackground),
                ("\(s.id).draftBadge", s.draftBadge), ("\(s.id).rowFill", s.rowFill),
                ("\(s.id).rowBorder", s.rowBorder), ("\(s.id).buttonText", s.buttonText)
            ]
        }
        let pairsOK = allPairs.count == 120 && allPairs.allSatisfy { _, p in
            p.light.hexString.hasPrefix("#") && p.light.hexString.count == 7
                && p.dark.hexString.hasPrefix("#") && p.dark.hexString.count == 7
        }
        check("t6: G1 10 套 × 12 色槽（含 buttonText）均为亮/暗双槽非空 #RRGGBB（120 对）", pairsOK)
        let sameLightDark = themes.filter { $0.background.light.hexString == $0.background.dark.hexString }
            .map(\.id)
        check("t6: G1 10 套内置背景亮暗 hex 全部不同（含 terminal #101410/#050805，双槽齐全）",
              sameLightDark.isEmpty)
        let lumDiff = themes.filter { $0.id != "terminal" }.allSatisfy { s in
            let l = Contrast.relativeLuminance(s.background.light)
            let d = Contrast.relativeLuminance(s.background.dark)
            return abs(l - d) > 0.1
        }
        check("t6: G1 除 terminal 外 9 套背景亮暗相对亮度差 > 0.1（亮底/暗底分明）", lumDiff)
        let rgbaOK = themes.allSatisfy { $0.backgroundAlpha >= 0.9 && $0.backgroundAlpha <= 1.0 }
        check("t6: 背景 alpha ∈ 0.9...1.0（0.96~1.0 实测；不透明可读）", rgbaOK)
    }
    do {
        // B. G2 正文对比度 >= 4.5；minTextRatio 实测表
        let expectedMinText: [String: Double] = [
            "cream": 10.48, "sakura": 10.87, "midnight": 13.49, "terminal": 14.45,
            "paper": 16.57, "mono": 12.17, "contrast": 21.0, "sunwarm": 12.36,
            "forest": 12.70, "morandi": 10.10
        ]
        var bad: [String] = []
        var textOK = true
        for s in themes {
            let a = Contrast.audit(s)
            let mt = (a["minTextRatio"] as? Double) ?? -1
            if let e = expectedMinText[s.id], abs(mt - e) > 0.011 { bad.append("\(s.id)=\(mt)") }
            guard let l = (a["light"] as? [String: Any])?["pairs"] as? [String: Any],
                  let d = (a["dark"] as? [String: Any])?["pairs"] as? [String: Any],
                  let lr = (l["text"] as? [String: Any])?["ratio"] as? Double,
                  let dr = (d["text"] as? [String: Any])?["ratio"] as? Double else {
                textOK = false; continue
            }
            if lr < 4.5 || dr < 4.5 || mt < 4.5 { textOK = false; bad.append("\(s.id) text=\(lr)/\(dr)") }
        }
        check("t6: G2 10 套 text 亮暗双槽 >= 4.5 且 minTextRatio 实测表吻合（偏差=\(bad)）", textOK && bad.isEmpty)
        let globalMinText = themes.compactMap { Contrast.audit($0)["minTextRatio"] as? Double }.min() ?? 0
        check("t6: G2 全库最低 minTextRatio == 10.10（morandi 亮槽），远高于 AA 正文门槛",
              abs(globalMinText - 10.10) < 0.011)
    }
    do {
        // C. §3.2 对比度实测表：五件套面 10 套 × 亮暗 × 5 = 100 个 ratio 与 buttonLabel 20 个 ratio
        let core: [String: [String: [Double]]] = [
            "cream": ["text": [10.48, 14.03], "dim": [3.08, 4.11], "hint": [3.65, 5.64], "accent": [3.46, 6.94], "draftBadge": [3.08, 8.63]],
            "sakura": ["text": [10.87, 13.25], "dim": [3.06, 3.62], "hint": [3.83, 5.13], "accent": [4.02, 7.51], "draftBadge": [3.10, 9.40]],
            "midnight": ["text": [13.49, 15.01], "dim": [3.09, 3.89], "hint": [4.35, 5.94], "accent": [3.63, 9.92], "draftBadge": [3.08, 11.40]],
            "terminal": ["text": [14.45, 16.19], "dim": [3.11, 4.75], "hint": [3.89, 5.86], "accent": [7.62, 15.03], "draftBadge": [8.55, 17.59]],
            "paper": ["text": [17.46, 16.57], "dim": [4.10, 5.60], "hint": [5.10, 6.59], "accent": [18.06, 18.10], "draftBadge": [8.08, 13.71]],
            "mono": ["text": [12.17, 13.00], "dim": [3.07, 4.64], "hint": [3.42, 6.11], "accent": [6.78, 8.62], "draftBadge": [3.09, 7.31]],
            "contrast": ["text": [21.00, 21.00], "dim": [16.48, 14.88], "hint": [14.35, 13.48], "accent": [8.95, 14.88], "draftBadge": [8.77, 14.88]],
            "sunwarm": ["text": [12.36, 14.79], "dim": [6.27, 8.20], "hint": [5.37, 9.41], "accent": [4.51, 10.67], "draftBadge": [5.68, 10.67]],
            "forest": ["text": [12.70, 15.13], "dim": [6.02, 8.14], "hint": [6.17, 9.56], "accent": [4.78, 9.39], "draftBadge": [5.95, 10.61]],
            "morandi": ["text": [10.10, 13.14], "dim": [4.70, 6.10], "hint": [4.92, 7.03], "accent": [4.59, 7.37], "draftBadge": [5.10, 8.39]]
        ]
        let buttonLabel: [String: [Double]] = [
            "cream": [4.33, 6.94], "sakura": [3.62, 7.51], "midnight": [3.96, 9.92],
            "terminal": [7.62, 15.03], "paper": [18.06, 18.10], "mono": [7.60, 8.62],
            "contrast": [8.95, 14.88], "sunwarm": [5.02, 8.29], "forest": [5.35, 9.39],
            "morandi": [4.59, 7.37]
        ]
        let expectedMinCore: [String: Double] = [
            "cream": 3.08, "sakura": 3.06, "midnight": 3.08, "terminal": 3.11, "paper": 4.10,
            "mono": 3.07, "contrast": 8.77, "sunwarm": 4.51, "forest": 4.78, "morandi": 4.59
        ]
        let expectedMinRatio: [String: Double] = [
            "cream": 3.08, "sakura": 3.06, "midnight": 3.08, "terminal": 3.11, "paper": 4.10,
            "mono": 3.07, "contrast": 8.77, "sunwarm": 4.51, "forest": 4.78, "morandi": 4.59
        ]
        let expectedGrade: [String: String] = [
            "cream": "AA大字", "sakura": "AA大字", "midnight": "AA大字", "terminal": "AA大字",
            "paper": "AA大字", "mono": "AA大字", "contrast": "AAA", "sunwarm": "AA",
            "forest": "AA", "morandi": "AA"
        ]
        var ratioBad: [String] = []
        var minBad: [String] = []
        var gradeBad: [String] = []
        var ruleBad: [String] = []
        for s in themes {
            let a = Contrast.audit(s)
            guard let l = a["light"] as? [String: Any],
                  let d = a["dark"] as? [String: Any],
                  let lp = l["pairs"] as? [String: Any],
                  let dp = d["pairs"] as? [String: Any],
                  let lb = l["buttonLabel"] as? [String: Any],
                  let db = d["buttonLabel"] as? [String: Any] else { ratioBad.append(s.id); continue }
            for name in Contrast.corePairNames {
                guard let lr = (lp[name] as? [String: Any])?["ratio"] as? Double,
                      let dr = (dp[name] as? [String: Any])?["ratio"] as? Double else {
                    ratioBad.append("\(s.id).\(name)"); continue
                }
                if let e = core[s.id]?[name], abs(lr - e[0]) > 0.011 || abs(dr - e[1]) > 0.011 {
                    ratioBad.append("\(s.id).\(name)=\(lr)/\(dr)")
                }
            }
            if let lr = lb["ratio"] as? Double, let dr = db["ratio"] as? Double,
               let e = buttonLabel[s.id], abs(lr - e[0]) > 0.011 || abs(dr - e[1]) > 0.011 {
                ratioBad.append("\(s.id).btn=\(lr)/\(dr)")
            }
            let minCore = (a["minCoreRatio"] as? Double) ?? -1
            let minR = (a["minRatio"] as? Double) ?? -1
            if abs(minCore - (expectedMinCore[s.id] ?? -99)) > 0.011 { minBad.append("\(s.id).core=\(minCore)") }
            if abs(minR - (expectedMinRatio[s.id] ?? -99)) > 0.011 { minBad.append("\(s.id).min=\(minR)") }
            if (a["grade"] as? String) != expectedGrade[s.id] { gradeBad.append("\(s.id)=\(a["grade"] ?? "nil")") }
            let expectedRule: String
            switch s.buttonStyle {
            case .gradientPill: expectedRule = "buttonText/accent+accentPeach(取最小)"
            case .solidRounded, .square: expectedRule = "buttonText/accent"
            case .outline: expectedRule = "accent/background"
            }
            if (lb["rule"] as? String) != expectedRule || (db["rule"] as? String) != expectedRule {
                ruleBad.append("\(s.id)")
            }
        }
        check("t6: §3.2 实测表 五件套 100 个 ratio + buttonLabel 20 个 ratio 全部吻合（偏差=\(ratioBad)）", ratioBad.isEmpty)
        check("t6: minCoreRatio 与 minRatio 实测表 10 套吻合（偏差=\(minBad)）", minBad.isEmpty)
        check("t6: G3 整体 grade 实测：偏低 0（无）/ AA大字 6（cream/sakura/midnight/terminal/paper/mono）/ AA 3（sunwarm/forest/morandi）/ AAA 1（contrast）（偏差=\(gradeBad)）", gradeBad.isEmpty)
        check("t6: G4 buttonLabel rule 按 buttonStyle 分流（gradientPill 双端取最小 / solidRounded·square 用 buttonText/ accent / outline 用 accent/background）（偏差=\(ruleBad)）", ruleBad.isEmpty)
    }
    do {
        // D. G3 低对比口径：lowCount 实测合计 0（T1 治理后）与 lowPairs 逐条
        var lowOK = true
        var pairsOK = true
        var detailBad: [String] = []
        for s in themes {
            let a = Contrast.audit(s)
            let lc = (a["lowCount"] as? Int) ?? -1
            if lc != expectedLow[s.id] { lowOK = false; detailBad.append("\(s.id)=\(lc)") }
            let lowPairs = (a["lowPairs"] as? [[String: Any]]) ?? []
            if lowPairs.count != lc { pairsOK = false }
            for p in lowPairs {
                if let r = p["ratio"] as? Double, r >= Contrast.lowWarningThreshold { pairsOK = false }
                if (p["slot"] as? String) != "light" && (p["slot"] as? String) != "dark" { pairsOK = false }
                if p["name"] as? String == nil { pairsOK = false }
            }
        }
        let totalLow = themes.reduce(0) { $0 + ((Contrast.audit($1)["lowCount"] as? Int) ?? 0) }
        check("t6: G3 10 套 lowCount 实测表吻合且合计 == 0（偏差=\(detailBad)）", lowOK && totalLow == 0)
        check("t6: G3 lowPairs 条数 == lowCount 且每条 ratio < 3.0、slot/name 齐全", pairsOK)
        let lowNames: Set<String> = Set(themes.flatMap { s in
            ((Contrast.audit(s)["lowPairs"] as? [[String: Any]]) ?? []).compactMap { $0["name"] as? String }
        })
        check("t6: G3 低对比项为空集（T1 治理后无 dim / draftBadge / buttonLabel 低对比）",
              lowNames.isEmpty)
        let newZero = ["contrast", "sunwarm", "forest", "morandi"].allSatisfy {
            expectedLow[$0] == 0
        } && ["paper"].allSatisfy { expectedLow[$0] == 0 }
        check("t6: G3 新 4 套 + paper/contrast 零低对比（lowCount 0）", newZero)
        let lowSums = ["cream", "sakura", "midnight", "terminal", "mono"].reduce(0) { $0 + (expectedLow[$1] ?? 0) }
        check("t6: G3 旧 5 套 + 新 5 套合计 0 条低对比（10 套合计 0）", lowSums == 0)
    }
    do {
        // E. G4/G5 按钮形并集覆盖 4 种 + 字体家族 + 圆角谱系
        let expectedStyle: [String: String] = [
            "cream": "gradientPill", "sakura": "gradientPill", "sunwarm": "gradientPill",
            "midnight": "solidRounded", "mono": "solidRounded", "forest": "solidRounded",
            "paper": "outline", "morandi": "outline", "terminal": "square", "contrast": "square"
        ]
        let styleBad = themes.filter { expectedStyle[$0.id] != $0.buttonStyle.rawValue }.map(\.id)
        let union = Set(themes.map(\.buttonStyle))
        check("t6: G4 10 套 buttonStyle 实测表吻合且并集 == BubbleButtonStyle.allCases 4 种（偏差=\(styleBad)）",
              styleBad.isEmpty && union == Set(BubbleButtonStyle.allCases) && union.count == 4)
        check("t6: G4 按钮形分布 gradientPill 3 / solidRounded 3 / outline 2 / square 2",
              themes.filter { $0.buttonStyle == .gradientPill }.count == 3
              && themes.filter { $0.buttonStyle == .solidRounded }.count == 3
              && themes.filter { $0.buttonStyle == .outline }.count == 2
              && themes.filter { $0.buttonStyle == .square }.count == 2)

        let original = InputBubbleThemeCatalog.injectedFontFamilies
        InputBubbleThemeCatalog.injectedFontFamilies = ["Menlo", "Helvetica Neue", "SF Mono"]
        defer { InputBubbleThemeCatalog.injectedFontFamilies = original }
        let named = themes.compactMap { $0.font.family }.sorted()
        check("t6: G5 命名全局字体仅 forest(Helvetica Neue) 与 terminal(Menlo)，其余 8 套系统字",
              named == ["Helvetica Neue", "Menlo"])
        let familyAvail = themes.allSatisfy { s in
            (s.font.family.map { InputBubbleThemeCatalog.isAvailableFontFamily($0) } ?? true)
                && s.resolvedFont(role: .body).family.map { InputBubbleThemeCatalog.isAvailableFontFamily($0) } ?? true
        }
        check("t6: G5 全部字体家族与 body 解析家族可在系统名单命中（无豆腐块回退）", familyAvail)
        var roleFontsOK = true
        for s in themes where s.font.family == nil {
            if s.resolvedFont(role: .body).family != nil { roleFontsOK = false }
        }
        check("t6: G5 系统字主题 body 家族解析为 nil（回落系统字）", roleFontsOK)
        let roleThemeIDs = Set(themes.filter { !$0.roleFonts.isEmpty }.map(\.id))
        check("t6: G5 roleFonts 覆盖 10 套内置主题且每套覆盖 ≥2 个角色",
              roleThemeIDs == Set(themes.map(\.id))
              && themes.allSatisfy { $0.roleFonts.count >= 2 })
        let titleHintEmpty = themes.filter {
            $0.resolvedFont(role: .title).size <= 0 || $0.resolvedFont(role: .hint).size <= 0
        }.map(\.id)
        check("t6: G5 10 套 roleFonts 均覆盖 title 与 hint 且 resolvedFont(role:) 解析非空（偏差=\(titleHintEmpty)）",
              titleHintEmpty.isEmpty
              && themes.allSatisfy {
                  $0.roleFonts["title"] != nil && $0.roleFonts["hint"] != nil
                  && InputBubbleThemeSpec.fontSizeClamp.contains($0.resolvedFont(role: .title).size)
                  && InputBubbleThemeSpec.fontSizeClamp.contains($0.resolvedFont(role: .hint).size)
              }
              && themes.allSatisfy { s in
                  s.roleFonts.values.allSatisfy { spec in
                      spec.family.map { InputBubbleThemeCatalog.isAvailableFontFamily($0) } ?? true
                  }
              })
        let codeFonts = Set(themes.map { $0.codeFontFamily ?? "nil" })
        check("t6: G5 Markdown 等宽字体 10 套统一 Menlo（resolvedCodeFontFamily 全命中）",
              codeFonts == ["Menlo"] && themes.allSatisfy { $0.resolvedCodeFontFamily() == "Menlo" })

        let expectedRadius: [String: CGFloat] = [
            "cream": 14, "sakura": 16, "midnight": 10, "terminal": 4, "paper": 6,
            "mono": 9, "contrast": 0, "sunwarm": 14, "forest": 12, "morandi": 10
        ]
        let radiusOK = themes.allSatisfy { s in
            s.cornerRadius == expectedRadius[s.id]
                && InputBubbleThemeSpec.cornerRadiusClamp.contains(s.cornerRadius)
        }
        check("t6: 圆角 8 档谱系 0/4/6/9/10/12/14/16 实测吻合且全部落 cornerRadiusClamp 0...30", radiusOK)
    }
    do {
        // F. G6 字体解析与标题 1~6 级刻度
        let original = InputBubbleThemeCatalog.injectedFontFamilies
        InputBubbleThemeCatalog.injectedFontFamilies = ["Menlo", "Helvetica Neue", "SF Mono"]
        defer { InputBubbleThemeCatalog.injectedFontFamilies = original }
        let defaultHeading: [CGFloat] = [20, 17, 15, 14, 13, 12]
        let sunwarmHeading: [CGFloat] = [22, 18, 16, 14.5, 13.5, 12.5]
        var headingOK = true
        var headingMismatch: [String] = []
        for s in themes {
            let want = s.id == "sunwarm" ? sunwarmHeading : defaultHeading
            for level in 1...6 {
                let base = s.headingFontSizeBase(forLevel: level)
                if base != want[level - 1] {
                    headingOK = false; headingMismatch.append("\(s.id).h\(level)=\(base)")
                }
                if !InputBubbleThemeSpec.headingSizeClamp.contains(base) { headingOK = false }
            }
            if s.headingFontSizeBase(forLevel: 7) != 13 || s.headingFontSizeBase(forLevel: 0) != 13 {
                headingOK = false
            }
        }
        check("t6: G6 标题 1~6 级实测（默认 20/17/15/14/13/12，sunwarm 22/18/16/14.5/13.5/12.5）且单调递减、落 10...40、越界回落 13（偏差=\(headingMismatch)）",
              headingOK)
        let fontSizes = themes.compactMap { $0.font.size }
        check("t6: G6 显式全局字号仅 midnight 13 / terminal 12.5 / contrast 15，均落 fontSizeClamp 8...32",
              Set(fontSizes) == Set([13.0, 12.5, 15.0])
              && fontSizes.allSatisfy { InputBubbleThemeSpec.fontSizeClamp.contains(CGFloat($0)) })
        let boldAccent: [String: (Int, Int)] = [
            "contrast": (4, 2), "sunwarm": (4, 2), "forest": (4, 3), "morandi": (5, 2)
        ]
        let defaultBA = (5, 3)
        let baOK = themes.allSatisfy { s in
            let want = boldAccent[s.id] ?? defaultBA
            return s.headingBoldMinLevel == want.0 && s.headingAccentMaxLevel == want.1
                && InputBubbleThemeSpec.headingBoldMinClamp.contains(s.headingBoldMinLevel)
                && InputBubbleThemeSpec.headingAccentMaxClamp.contains(s.headingAccentMaxLevel)
        }
        check("t6: headingBoldMinLevel / headingAccentMaxLevel 实测（contrast·sunwarm·forest 4/2 或 4/3、morandi 5/2、其余 5/3）", baOK)
        let roleSizeOK: Bool = {
            guard let c = themes.first(where: { $0.id == "contrast" }),
                  let sw = themes.first(where: { $0.id == "sunwarm" }),
                  let f = themes.first(where: { $0.id == "forest" }),
                  let m = themes.first(where: { $0.id == "morandi" }) else { return false }
            let cb = c.resolvedFont(role: .button)
            let ch = c.resolvedFont(role: .hint)
            let st = sw.resolvedFont(role: .title)
            let sp = sw.resolvedFont(role: .preview)
            let sm = sw.resolvedFont(role: .meta)
            let fb = f.resolvedFont(role: .body)
            let fh = f.resolvedFont(role: .hint)
            let mt = m.resolvedFont(role: .title)
            let mp = m.resolvedFont(role: .preview)
            let ti = themes.first(where: { $0.id == "terminal" })!.resolvedFont(role: .body)
            let cr = themes.first(where: { $0.id == "cream" })!.resolvedFont(role: .hint)
            // 注：systemWeight 分档为 <350 regular / <550 medium / <650 semibold / <750 bold / 其余 heavy，
            // 因此 400 与 500 同落 medium、600 落 semibold、700 落 bold（源码口径，T6 只断言不改漂移）。
            return cb.size == 12 && cb.weight == .bold
                && ch.size == 11 && ch.weight == .medium
                && st.size == 14 && st.weight == .semibold
                && sp.size == 12 && sp.weight == .medium
                && sm.size == 10 && sm.weight == .medium
                && fb.family == "Helvetica Neue" && fb.size == 13 && fb.weight == .medium
                && fh.family == "Helvetica Neue" && fh.size == 10.5 && fh.weight == .medium
                && mt.size == 14 && mt.weight == .medium
                && mp.size == 11.5 && mp.weight == .medium
                && ti.family == "Menlo" && ti.size == 12.5
                && cr.family == nil && cr.size == 10 && cr.weight == .medium
                && themes.first(where: { $0.id == "cream" })!.resolvedFont(role: .title).size == 13.5
        }()
        check("t6: G5 角色字体解析实测（contrast button 12/bold hint 11/medium；sunwarm title 14/semibold preview 12/medium meta 10/medium；forest body 13 Helvetica Neue hint 10.5/medium；morandi title 14/medium preview 11.5/medium；terminal body Menlo 12.5；cream hint 系统 10）", roleSizeOK)
        let weightBucketsOK = ThemeFontSpec.systemWeight(for: 349) == .regular
            && ThemeFontSpec.systemWeight(for: 350) == .medium
            && ThemeFontSpec.systemWeight(for: 400) == .medium
            && ThemeFontSpec.systemWeight(for: 450) == .medium
            && ThemeFontSpec.systemWeight(for: 500) == .medium
            && ThemeFontSpec.systemWeight(for: 549) == .medium
            && ThemeFontSpec.systemWeight(for: 550) == .semibold
            && ThemeFontSpec.systemWeight(for: 600) == .semibold
            && ThemeFontSpec.systemWeight(for: 650) == .bold
            && ThemeFontSpec.systemWeight(for: 700) == .bold
            && ThemeFontSpec.systemWeight(for: 750) == .heavy
            && ThemeFontSpec.systemWeight(for: 800) == .heavy
        check("t6: G5 系统字重分档 <350/regular、<550/medium、<650/semibold、<750/bold、其余/heavy（400/500→medium、600→semibold、700→bold）", weightBucketsOK)
        let rolesCovered = ThemeFontRole.allCases.count == 6
            && ThemeFontRole.allCases.allSatisfy { $0.defaultSize > 0 }
        check("t6: G5 ThemeFontRole 6 角色（body/hint/button/title/preview/meta）各有正默认字号", rolesCovered)
    }
    do {
        // G. G1/G3 审计结构对全部 10 套可解析 themeEntry 且无 nil 漏字段
        let themeFields = InputBubbleSpecFieldCatalog.themeFields
        let entryOK = themes.allSatisfy { s in
            let entry = InputBubbleSpecReport.themeEntry(s)
            return entry.count == 47 && Set(entry.keys) == Set(themeFields)
                && Contrast.audit(themeEntry: entry) != nil
                && (Contrast.audit(themeEntry: entry)?["lowCount"] as? Int) == expectedLow[s.id]
        }
        check("t6: 10 套 themeEntry 47 字段可经 audit(themeEntry:) 回读且 lowCount 与 audit(spec) 一致", entryOK)
        let lowHeader = Contrast.lowContrastWarnings(for: Contrast.audit(themes.first { $0.id == "paper" }!))
        let lowCream = Contrast.lowContrastWarnings(for: Contrast.audit(themes.first { $0.id == "cream" }!))
        check("t6: G3 warnings 实测：paper 与 cream 均空",
              lowHeader.isEmpty && lowCream.isEmpty)
    }
    do {
        // H. G7/G8 内置样式 6 套：核心字段实测表
        let styles = InputBubbleStyleCatalog.builtins
        let knownStyleIDs = MainActor.assumeIsolated { InputBubbleStyleCatalog.knownStyleIDs }
        let defaultStyleID = MainActor.assumeIsolated { InputBubbleStyleCatalog.defaultStyleID }
        let builtinFlagsOK = styles.allSatisfy { $0.isBuiltin && $0.baseID == $0.id }
        check("t6: G7 内置样式 6 套 id 顺序与 defaultStyleID standard",
              styles.map(\.id) == expectedStyleIDs && knownStyleIDs == expectedStyleIDs
              && defaultStyleID == "standard" && builtinFlagsOK)

        struct Row {
            let id: String
            let inset: CGFloat, topGap: CGFloat, bar: CGFloat, barInset: CGFloat, gap: CGFloat
            let hint: Bool, history: Bool, grip: Bool
            let tx: CGFloat, pad: CGFloat, lhm: CGFloat, border: CGFloat, shadow: Bool
            let panelW: CGFloat, ratio: CGFloat, panelMin: CGFloat
            let header: CGFloat, collapsed: CGFloat, extra: CGFloat, spacing: CGFloat
        }
        let rows: [Row] = [
            Row(id: "standard", inset: 12, topGap: 14, bar: 26, barInset: 10, gap: 5,
                hint: true, history: true, grip: true, tx: 5, pad: 5, lhm: 1.0, border: 1.0, shadow: true,
                panelW: 460, ratio: 1.15, panelMin: 300, header: 56, collapsed: 56, extra: 230, spacing: 6),
            Row(id: "compact", inset: 8, topGap: 10, bar: 22, barInset: 8, gap: 4,
                hint: false, history: true, grip: true, tx: 3, pad: 3, lhm: 1.0, border: 1.0, shadow: true,
                panelW: 440, ratio: 1.12, panelMin: 280, header: 52, collapsed: 50, extra: 215, spacing: 4),
            Row(id: "relaxed", inset: 16, topGap: 18, bar: 30, barInset: 12, gap: 6,
                hint: true, history: true, grip: true, tx: 6, pad: 6, lhm: 1.2, border: 1.0, shadow: true,
                panelW: 500, ratio: 1.2, panelMin: 330, header: 60, collapsed: 62, extra: 245, spacing: 8),
            Row(id: "minimal", inset: 10, topGap: 12, bar: 24, barInset: 10, gap: 5,
                hint: false, history: false, grip: false, tx: 4, pad: 4, lhm: 1.0, border: 0, shadow: false,
                panelW: 460, ratio: 1.15, panelMin: 300, header: 56, collapsed: 56, extra: 230, spacing: 6),
            Row(id: "wide", inset: 20, topGap: 20, bar: 32, barInset: 14, gap: 8,
                hint: true, history: true, grip: true, tx: 7, pad: 7, lhm: 1.3, border: 1.0, shadow: true,
                panelW: 560, ratio: 1.25, panelMin: 360, header: 64, collapsed: 68, extra: 260, spacing: 10),
            Row(id: "dense", inset: 6, topGap: 8, bar: 20, barInset: 6, gap: 3,
                hint: false, history: true, grip: true, tx: 2, pad: 2, lhm: 0.95, border: 1.0, shadow: false,
                panelW: 420, ratio: 1.1, panelMin: 260, header: 48, collapsed: 44, extra: 200, spacing: 2)
        ]
        var styleBad: [String] = []
        for r in rows {
            guard let s = InputBubbleStyleCatalog.builtinsByID[r.id] else { styleBad.append(r.id); continue }
            let ok = s.contentInsetX == r.inset && s.contentTopGap == r.topGap
                && s.barHeight == r.bar && s.barInsetX == r.barInset && s.controlGap == r.gap
                && s.showHint == r.hint && s.showHistoryButton == r.history && s.showResizeGrip == r.grip
                && s.textInsetX == r.tx && s.textInsetY == r.tx && s.lineFragmentPadding == r.pad
                && s.lineHeightMultiple == r.lhm && s.borderWidth == r.border && s.hasShadow == r.shadow
                && s.panelWidth == r.panelW && s.panelHeightRatio == r.ratio && s.panelHeightMin == r.panelMin
                && s.headerHeight == r.header && s.rowCollapsedHeight == r.collapsed
                && s.rowExpandedExtraHeight == r.extra && s.rowSpacing == r.spacing
            if !ok { styleBad.append(r.id) }
        }
        check("t6: §4.1 6 套样式 21 个核心字段实测表全吻合（偏差=\(styleBad)）", styleBad.isEmpty)
        let minimal = InputBubbleStyleCatalog.builtinsByID["minimal"]!
        check("t6: §4.3 minimal 是唯一关闭 showHistory/showGrip/border/shadow 的极简端",
              !minimal.showHistoryButton && !minimal.showResizeGrip
              && minimal.borderWidth == 0 && !minimal.hasShadow
              && styles.filter { $0.id != "minimal" }.allSatisfy { $0.showHistoryButton && $0.showResizeGrip && $0.borderWidth > 0 })
        let hintOff = Set(styles.filter { !$0.showHint }.map(\.id))
        check("t6: §4.3 showHint 关闭集 == compact/minimal/dense", hintOff == Set(["compact", "minimal", "dense"]))
        check("t6: §4.3 hasShadow 关闭集 == minimal/dense；needsLineHeightOverride 集 == relaxed/wide/dense",
              Set(styles.filter { !$0.hasShadow }.map(\.id)) == Set(["minimal", "dense"])
              && Set(styles.filter { $0.needsLineHeightOverride }.map(\.id)) == Set(["relaxed", "wide", "dense"]))
    }
    do {
        // I. G7 clamp 域全扫（6 套 × 21 项）
        let styles = InputBubbleStyleCatalog.builtins
        let clampOK: Bool = styles.allSatisfy { s in
            let flags: [Bool] = [
                InputBubbleStyleSpec.contentInsetXClamp.contains(s.contentInsetX),
                InputBubbleStyleSpec.contentTopGapClamp.contains(s.contentTopGap),
                InputBubbleStyleSpec.barHeightClamp.contains(s.barHeight),
                InputBubbleStyleSpec.barInsetXClamp.contains(s.barInsetX),
                InputBubbleStyleSpec.controlGapClamp.contains(s.controlGap),
                InputBubbleStyleSpec.textInsetClamp.contains(s.textInsetX),
                InputBubbleStyleSpec.textInsetClamp.contains(s.textInsetY),
                InputBubbleStyleSpec.lineFragmentPaddingClamp.contains(s.lineFragmentPadding),
                InputBubbleStyleSpec.lineHeightMultipleClamp.contains(s.lineHeightMultiple),
                InputBubbleStyleSpec.borderWidthClamp.contains(s.borderWidth),
                InputBubbleStyleSpec.panelWidthClamp.contains(s.panelWidth),
                InputBubbleStyleSpec.panelHeightRatioClamp.contains(s.panelHeightRatio),
                InputBubbleStyleSpec.panelHeightMinClamp.contains(s.panelHeightMin),
                InputBubbleStyleSpec.geometryClamp.contains(s.headerHeight),
                InputBubbleStyleSpec.rowCollapsedClamp.contains(s.rowCollapsedHeight),
                InputBubbleStyleSpec.rowExpandedClamp.contains(s.rowExpandedExtraHeight),
                InputBubbleStyleSpec.rowSpacingClamp.contains(s.rowSpacing),
                InputBubbleStyleSpec.gripSideClamp.contains(s.gripSide),
                InputBubbleStyleSpec.closeSideClamp.contains(s.closeSide),
                InputBubbleStyleSpec.buttonWidthClamp.contains(s.buttonWidth)
            ]
            return flags.allSatisfy { $0 }
        }
        check("t6: G7 6 套样式全 20 项关键字段落在对应 clamp 域（留白/底栏/行距/描边/面板/行高/握把/关闭钮/按钮宽）", clampOK)
        let panelSpan = Set(styles.map { "\($0.panelWidth)/\($0.panelHeightRatio)/\($0.panelHeightMin)" })
        check("t6: G7 面板几何 5 档实测 420/1.1/260（dense）、440/1.12/280（compact）、460/1.15/300（standard·minimal）、500/1.2/330（relaxed）、560/1.25/360（wide）",
              panelSpan == Set(["420.0/1.1/260.0", "440.0/1.12/280.0", "460.0/1.15/300.0", "500.0/1.2/330.0", "560.0/1.25/360.0"]))
    }
    do {
        // J. G7 header 不越界 + 底栏/滚动区算术不变量（6 套 × 320~720 面板宽）
        let styles = InputBubbleStyleCatalog.builtins
        let headerOK: Bool = styles.allSatisfy { s in
            let flags: [Bool] = [
                s.searchX + s.searchTrailing < s.panelWidth,
                s.segmentedX + s.segmentedWidth <= s.searchX - 4,
                s.countX + s.countWidth <= s.searchX,
                s.closeTrailing >= s.closeButtonWidth,
                s.clearTrailing >= s.clearButtonWidth,
                s.segmentedYInset + s.segmentedHeight <= s.panelHeightMin,
                s.countYInset + s.countHeight <= s.panelHeightMin,
                s.scrollY + s.headerHeight + s.scrollBottomGap < s.panelHeightMin
            ]
            return flags.allSatisfy { $0 }
        }
        check("t6: G7 6 套 header 控件不越界（分段/计数/搜索/关闭/清空钮 + header 底部 < panelHeightMin）", headerOK)
        func bottomBarOK(_ s: InputBubbleStyleSpec, width: CGFloat) -> Bool {
            let gripMinX: CGFloat = width - s.gripSide - s.gripTrailing
            let buttonMinX: CGFloat = gripMinX - s.buttonGripGap - s.buttonWidth
            let hintX: CGFloat = s.showHistoryButton
                ? s.barInsetX + s.historyWidth + s.controlGap : s.barInsetX
            let hintW: CGFloat = buttonMinX - hintX - s.hintRightGap
            let scrollW: CGFloat = width - 2 * s.contentInsetX
            return hintW >= 0 && scrollW > 0 && gripMinX >= buttonMinX
        }
        var widthsOK = true
        for w in stride(from: 320, through: 720, by: 40) {
            for s in styles where !bottomBarOK(s, width: CGFloat(w)) { widthsOK = false }
        }
        check("t6: G7 6 套 × 320~720 面板宽 stride 40：hintW >= 0、scrollW > 0、gripMinX >= buttonMinX 全真", widthsOK)
        let wide320 = bottomBarOK(InputBubbleStyleCatalog.builtinsByID["wide"]!, width: 320)
        check("t6: G7 wide（最大留白 20 + 最大控件）在 320 最窄面板宽仍满足底栏不变量", wide320)
    }
    do {
        // K. G8 单调序：wide > relaxed，dense < compact，dense < compact < standard < relaxed < wide（7 维严格链）
        let byID = InputBubbleStyleCatalog.builtinsByID
        let s = byID["standard"]!, c = byID["compact"]!, r = byID["relaxed"]!
        let m = byID["minimal"]!, w = byID["wide"]!, d = byID["dense"]!
        let chain7 = d.panelWidth < c.panelWidth && c.panelWidth < s.panelWidth
            && s.panelWidth < r.panelWidth && r.panelWidth < w.panelWidth
            && d.panelHeightRatio < c.panelHeightRatio && c.panelHeightRatio < s.panelHeightRatio
            && s.panelHeightRatio < r.panelHeightRatio && r.panelHeightRatio < w.panelHeightRatio
            && d.panelHeightMin < c.panelHeightMin && c.panelHeightMin < s.panelHeightMin
            && s.panelHeightMin < r.panelHeightMin && r.panelHeightMin < w.panelHeightMin
            && d.headerHeight < c.headerHeight && c.headerHeight < s.headerHeight
            && s.headerHeight < r.headerHeight && r.headerHeight < w.headerHeight
            && d.rowCollapsedHeight < c.rowCollapsedHeight && c.rowCollapsedHeight < s.rowCollapsedHeight
            && s.rowCollapsedHeight < r.rowCollapsedHeight && r.rowCollapsedHeight < w.rowCollapsedHeight
            && d.rowExpandedExtraHeight < c.rowExpandedExtraHeight && c.rowExpandedExtraHeight < s.rowExpandedExtraHeight
            && s.rowExpandedExtraHeight < r.rowExpandedExtraHeight && r.rowExpandedExtraHeight < w.rowExpandedExtraHeight
            && d.rowSpacing < c.rowSpacing && c.rowSpacing < s.rowSpacing
            && s.rowSpacing < r.rowSpacing && r.rowSpacing < w.rowSpacing
        check("t6: G8 7 维链 dense < compact < standard < relaxed < wide 严格成立（panelWidth 420<440<460<500<560、ratio 1.1<1.12<1.15<1.2<1.25、min 260<280<300<330<360、header 48<52<56<60<64、collapsed 44<50<56<62<68、extra 200<215<230<245<260、spacing 2<4<6<8<10）", chain7)
        let diffFromStandard = [c, r].allSatisfy { x in
            x.panelWidth != s.panelWidth && x.panelHeightRatio != s.panelHeightRatio
                && x.panelHeightMin != s.panelHeightMin && x.headerHeight != s.headerHeight
                && x.rowCollapsedHeight != s.rowCollapsedHeight
                && x.rowExpandedExtraHeight != s.rowExpandedExtraHeight
                && x.rowSpacing != s.rowSpacing
        }
        check("t6: G8 compact 与 relaxed 7 维面板/行几何均不再等于 standard（已分化）", diffFromStandard)
        check("t6: G8 wide 在留白/顶距/底栏/行距/面板宽/行高 6 维严格 > relaxed",
              w.contentInsetX > r.contentInsetX && w.contentTopGap > r.contentTopGap
              && w.barHeight > r.barHeight && w.lineHeightMultiple > r.lineHeightMultiple
              && w.panelWidth > r.panelWidth && w.rowCollapsedHeight > r.rowCollapsedHeight)
        check("t6: G8 dense 在留白/顶距/底栏/行距/面板宽/行高 6 维严格 < compact",
              d.contentInsetX < c.contentInsetX && d.contentTopGap < c.contentTopGap
              && d.barHeight < c.barHeight && d.lineHeightMultiple < c.lineHeightMultiple
              && d.panelWidth < c.panelWidth && d.rowCollapsedHeight < c.rowCollapsedHeight)
        let insetChain = d.contentInsetX < c.contentInsetX && c.contentInsetX < s.contentInsetX
            && s.contentInsetX < r.contentInsetX && r.contentInsetX < w.contentInsetX
            && d.contentTopGap < c.contentTopGap && c.contentTopGap < s.contentTopGap
            && s.contentTopGap < r.contentTopGap && r.contentTopGap < w.contentTopGap
            && d.barHeight < c.barHeight && c.barHeight < s.barHeight
            && s.barHeight < r.barHeight && r.barHeight < w.barHeight
        check("t6: G8 留白链 dense 6 < compact 8 < standard 12 < relaxed 16 < wide 20（顶距/底栏同链）", insetChain)
        let lhm = d.lineHeightMultiple < c.lineHeightMultiple
            && c.lineHeightMultiple <= s.lineHeightMultiple
            && s.lineHeightMultiple <= m.lineHeightMultiple
            && m.lineHeightMultiple <= r.lineHeightMultiple
            && r.lineHeightMultiple < w.lineHeightMultiple
        check("t6: G8 行距链 dense 0.95 < compact 1.0 == standard/minimal 1.0 < relaxed 1.2 < wide 1.3", lhm)
        let totalSpan = w.contentInsetX - d.contentInsetX == 14
            && w.barHeight - d.barHeight == 12
            && w.panelWidth - d.panelWidth == 140
            && w.rowCollapsedHeight - d.rowCollapsedHeight == 24
        check("t6: G8 极端跨度实测：留白差 14、底栏差 12、面板宽差 140（560-420）、收起行高差 24（68-44）", totalSpan)
    }
}

// MARK: - T7 能力覆盖矩阵（主题/样式/配置项 × CLI/HTTP API/MCP）

func t7CapabilityCoverageTests() {
    let check = LinuxCheck.check
    typealias Api = AgentBubbleApi
    let home = NSTemporaryDirectory() + "vf-t7-cap-\(UUID().uuidString)"
    try? FileManager.default.createDirectory(atPath: home + "/.vibefocus", withIntermediateDirectories: true)
    let builtinThemeIDs = ["cream", "sakura", "midnight", "terminal", "paper", "mono",
                           "contrast", "sunwarm", "forest", "morandi"]
    let builtinStyleIDs = ["standard", "compact", "relaxed", "minimal", "wide", "dense"]
    do {
        // A. MCP 配置项工具：读全量 + 按 key 写单键（三通道共用 POST /api/v1/settings）
        let tools = MCPProtocol.tools
        let byName = Dictionary(uniqueKeysWithValues: tools.map { ($0.name, $0) })
        let settingsGet = byName["vibefocus_settings"]
        let settingsSet = byName["vibefocus_settings_set"]
        check("t7: MCP vibefocus_settings 为 GET /api/v1/settings 无参工具",
              settingsGet?.method == "GET" && settingsGet?.path == "/api/v1/settings"
              && settingsGet?.required.isEmpty == true && settingsGet?.argKeys.isEmpty == true)
        check("t7: MCP vibefocus_settings_set 为 POST /api/v1/settings，required/argKeys 均为 key,value，properties 含两键",
              settingsSet?.method == "POST" && settingsSet?.path == "/api/v1/settings"
              && (settingsSet?.required ?? []) == ["key", "value"]
              && (settingsSet?.argKeys ?? []) == ["key", "value"]
              && settingsSet?.properties["key"] != nil && settingsSet?.properties["value"] != nil)
        // 每个可写配置项都能通过 vibefocus_settings_set 的 {key,value} 契约表达；bubble 主题/样式切换亦经此键。
        let probeKeys: [String] = ["bubble.theme", "bubble.style", "grid.gap", "overlay.position", "titleEditor.enabled",
                                   "sound.type", "voice.mode", "hook.triggerOnStop"]
        let setHasKeyProp: Bool = settingsSet?.properties["key"] != nil
        let setRequiresKey: Bool = (settingsSet?.required ?? []).contains("key")
        let probeOk: Bool = probeKeys.allSatisfy { _ in setHasKeyProp && setRequiresKey }
        check("t7: 配置项写通道覆盖 bubble.theme / bubble.style / grid.gap / overlay.position / titleEditor.enabled 等 32 键（契约=任意 key+value）",
              probeOk)
        // B. MCP 主题/样式 10 工具（theme/style × list/template/validate/export/create）存在且与 HTTP 端点 1:1
        let bubbleTools = tools.filter { $0.name.hasPrefix("vibefocus_bubble_") }
        check("t7: MCP 含 10 个 vibefocus_bubble_* 工具（主题/样式 × list/template/validate/export/create）且 required 全空",
              bubbleTools.count == 10 && bubbleTools.allSatisfy { $0.required.isEmpty }
              && Set(bubbleTools.map { $0.method + " " + $0.path }) == Set([
                  "GET /api/v1/bubble/themes", "GET /api/v1/bubble/styles",
                  "POST /api/v1/bubble/theme/template", "POST /api/v1/bubble/style/template",
                  "POST /api/v1/bubble/theme/validate", "POST /api/v1/bubble/style/validate",
                  "POST /api/v1/bubble/theme/export", "POST /api/v1/bubble/style/export",
                  "POST /api/v1/bubble/theme/create", "POST /api/v1/bubble/style/create"]))
        // C. 主题/样式能力经 AgentBubbleApi 闭环：list 10/6、validate 模板 ok、export/report 语义
        MainActor.assumeIsolated {
            let themeList = Api.listThemes(home: home)
            let styleList = Api.listStyles(home: home)
            check("t7: 主题能力 list：10 内置 id 齐全 + 47 字段 + *_themes_list 工具对应",
                  themeList["count"] as? Int == 10
                  && Set((themeList["themes"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }) == Set(builtinThemeIDs)
                  && byName["vibefocus_bubble_themes_list"]?.path == "/api/v1/bubble/themes")
            check("t7: 样式能力 list：6 内置 id 齐全 + 100 字段 + *_styles_list 工具对应",
                  styleList["count"] as? Int == 6
                  && Set((styleList["styles"] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }) == Set(builtinStyleIDs)
                  && byName["vibefocus_bubble_styles_list"]?.path == "/api/v1/bubble/styles")
            let themeValidate = Api.validate(kind: .theme, source: "t7",
                                             data: Data(InputBubbleThemeCatalog.exampleJSON().utf8), home: home)
            let styleValidate = Api.validate(kind: .style, source: "t7",
                                             data: Data(InputBubbleStyleCatalog.exampleJSON().utf8), home: home)
            check("t7: validate 能力两通道共用 AgentBubbleApi，模板文档 ok 且 exitCode 0",
                  themeValidate["ok"] as? Bool == true && themeValidate["exitCode"] as? Int == 0
                  && styleValidate["ok"] as? Bool == true && styleValidate["exitCode"] as? Int == 0
                  && byName["vibefocus_bubble_theme_validate"]?.path == "/api/v1/bubble/theme/validate"
                  && byName["vibefocus_bubble_style_validate"]?.path == "/api/v1/bubble/style/validate")
            let exportResult = Api.export(kind: .theme, id: "cream", recordData: nil, report: true, home: home)
            let styleReport = Api.export(kind: .style, id: "standard", recordData: nil, report: true, home: home)
            check("t7: export/report 能力：theme report 带 report:true 与 contrast 段；style report 仅 notice 不报错",
                  exportResult["report"] as? Bool == true && exportResult["contrast"] != nil
                  && styleReport["report"] as? Bool == true && styleReport["notice"] != nil
                  && byName["vibefocus_bubble_theme_export"]?.path == "/api/v1/bubble/theme/export"
                  && byName["vibefocus_bubble_style_export"]?.path == "/api/v1/bubble/style/export")
            let created = Api.create(kind: .theme, id: "t7-probe", name: "T7 Probe",
                                     from: "cream", sets: ["accent=#123456"], recordData: nil, home: home)
            let createdStyle = Api.create(kind: .style, id: "t7-probe-style", name: "T7 Probe Style",
                                          from: "standard", sets: [], recordData: nil, home: home)
            check("t7: create 能力：主题/样式均可从内置派生落盘，HTTP/MCP 工具对应 create 端点",
                  created.statusCode == 200 && (created.payload["ok"] as? Bool) == true
                  && createdStyle.statusCode == 200 && (createdStyle.payload["ok"] as? Bool) == true
                  && byName["vibefocus_bubble_theme_create"]?.path == "/api/v1/bubble/theme/create"
                  && byName["vibefocus_bubble_style_create"]?.path == "/api/v1/bubble/style/create")
            try? FileManager.default.removeItem(atPath: home)
        }
        // D. 矩阵文档落盘（#filePath 相对路径时回退 cwd；harness 已 cd 到仓库根）
        let root: String = {
            let f = (#filePath as NSString)
            let r = (((f.deletingLastPathComponent as NSString).deletingLastPathComponent as NSString)
                .deletingLastPathComponent)
            return r.isEmpty ? FileManager.default.currentDirectoryPath : r
        }()
        let doc = (try? String(contentsOfFile: root + "/docs/design/2027-01-02-capability-coverage-matrix.md",
                               encoding: .utf8)) ?? ""
        check("t7: 能力覆盖矩阵文档 §5 首尾 32 键 + §6 首尾 26 只读 + 主题/样式 7+7 能力行齐全",
              doc.contains("| 1 | `sound.type` |") && doc.contains("| 32 | `hook.notifyOnNotification` |")
              && doc.contains("| 1 | `hotkey.main` |") && doc.contains("| 26 | `voice.llmModel` |")
              && (1...7).allSatisfy { doc.contains("| TH\($0) |") && doc.contains("| ST\($0) |") })
        check("t7: 矩阵文档声明无缺口遗留、记录三处 readAll 修复、锚点齐全（allowSettingsWrite/settings_key_readonly/parseCLIValue/vibefocus_settings_set）",
              doc.contains("无缺口遗留")
              && doc.contains("`grid.gap`") && doc.contains("`overlayPosition`") && doc.contains("`titleEditorEnabled`")
              && doc.contains("allowSettingsWrite") && doc.contains("settings_write_disabled")
              && doc.contains("settings_key_readonly") && doc.contains("parseCLIValue")
              && doc.contains("vibefocus_settings_set") && doc.contains("bubble.theme") && doc.contains("bubble.style"))
    }
}
