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
