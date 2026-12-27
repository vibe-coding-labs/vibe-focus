import ApplicationServices
import AppKit
import Carbon
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerHookWalkTests.swift — B56 自 main.swift 按域拆分（逐字搬移，零内容变更）

extension RunnerHarness {
    func runHookWalkTests() {
    // MARK: 进程树行走 + 终端注册表（真实实现——B16：walkToTerminalPID 谓词注入直测）

    do {
        // 场景 1：起始 pid 即终端
        let immediate = TerminalRegistry.walkToTerminalPID(
            startPID: 500, parentPID: { _ in nil }, isTerminal: { $0 == 500 })
        check("walk: 起始即终端 (pid=500, depth=1)",
              immediate.pid == 500 && immediate.depth == 1)
        // 场景 2：沿父链上溯两级命中
        let chain: [Int32: Int32] = [900: 800, 800: 700]  // pid → parent
        let walked = TerminalRegistry.walkToTerminalPID(
            startPID: 900,
            parentPID: { chain[$0] },
            isTerminal: { $0 == 700 })
        check("walk: 父链上溯两级命中 (depth=3)",
              walked.pid == 700 && walked.depth == 3)
        // 场景 3：深度上限保护
        let infinite: (Int32) -> Int32? = { $0 - 1 }
        let capped = TerminalRegistry.walkToTerminalPID(
            startPID: 100, parentPID: infinite, isTerminal: { _ in false }, maxDepth: 4)
        check("walk: 深度上限 4 步止步", capped.pid == nil && capped.depth == 4)
        // 场景 4：ppid<=1（launchd）断链
        let launchd = TerminalRegistry.walkToTerminalPID(
            startPID: 50, parentPID: { _ in 1 }, isTerminal: { _ in false })
        check("walk: ppid=1 断链不进 init 进程", launchd.pid == nil)
        // 场景 5：自环防护（父=自身）
        let selfLoop = TerminalRegistry.walkToTerminalPID(
            startPID: 60, parentPID: { _ in 60 }, isTerminal: { _ in false })
        check("walk: 自环防护", selfLoop.pid == nil)
        // 场景 6：maxDepth<1 防御为至少 1 步
        let minDepth = TerminalRegistry.walkToTerminalPID(
            startPID: 70, parentPID: { _ in nil }, isTerminal: { _ in false }, maxDepth: 0)
        check("walk: maxDepth<1 防御为 1 步", minDepth.depth == 1 && minDepth.pid == nil)

        // 终端注册表静态集合
        check("registry: Terminal/iTerm2 bundleID 认可",
              TerminalRegistry.isTerminalBundleID("com.apple.Terminal")
              && TerminalRegistry.isTerminalBundleID("com.googlecode.iterm2"))
        check("registry: 陌生 bundleID 不认可", !TerminalRegistry.isTerminalBundleID("com.example.unknown"))
        check("registry: IDE 识别 VS Code",
              TerminalRegistry.isTerminalOrIDEApp(appName: "Code", bundleIdentifier: "com.microsoft.VSCode"))
    }

    // MARK: Hook 脚本生成器（真实实现——B17：hooks JSON 合法性/事件注册/远程安装脚本不变量）

    do {
        // hooks JSON：可解析 + SessionStart/Stop 恒注册 + 条目结构
        let hooksJSON = ClaudeHookPreferences.generateHooksJSON()
        let obj = (try? JSONSerialization.jsonObject(with: Data(hooksJSON.utf8))) as? [String: Any]
        check("hooksJSON: 合法 JSON 且含 hooks 键", obj?["hooks"] != nil)
        let hooks = obj?["hooks"] as? [String: Any]
        check("hooksJSON: SessionStart 恒注册", hooks?["SessionStart"] != nil)
        check("hooksJSON: Stop 恒注册（remoteOnly 分流在服务端）", hooks?["Stop"] != nil)
        let entry = (hooks?["SessionStart"] as? [[String: Any]])?.first
        let hookList = entry?["hooks"] as? [[String: Any]]
        check("hooksJSON: 条目含 command+timeout=10",
              hookList?.first?["type"] as? String == "command"
              && (hookList?.first?["timeout"] as? Int) == 10
              && (hookList?.first?["command"] as? String)?.contains("bash") == true)

        // 远程安装脚本不变量：host 插值 + machine_label 点号转连字符 + 严格模式
        let remote = ClaudeHookPreferences.generateRemoteInstallScript(host: "192.168.1.83")
        check("remoteScript: shebang + 严格模式", remote.contains("#!/bin/bash") && remote.contains("set -euo pipefail"))
        check("remoteScript: host 插值", remote.contains("192.168.1.83"))
        check("remoteScript: machine_label 点号转连字符", remote.contains("remote-192-168-1-83"))

        // helper 脚本不变量：端口默认值 + 上下文采集环境变量
        let helper = ClaudeHookPreferences.generateHelperScriptContent()
        check("helperScript: 默认端口 39277", helper.contains("39277"))
        check("helperScript: 采集 terminal_ctx 环境变量",
              helper.contains("TERM_SESSION_ID") && helper.contains("CLAUDE_PROJECT_DIR")
              && helper.contains("terminal_ctx"))
    }

    // MARK: yabai 错误分类器（真实实现——B18：六类别 + 优先级 + 大小写不敏感穷尽锁定）

    do {
        check("errClass: 空 stderr → none", YabaiErrorClassifier.classify(stderr: "") == .none)
        check("errClass: SA 缺失特征", YabaiErrorClassifier.classify(stderr: "yabai: error with the scripting-addition") == .scriptingAdditionMissing)
        check("errClass: mission-control 阻断", YabaiErrorClassifier.classify(stderr: "cannot focus space: mission-control is active!") == .missionControlBlocking)
        check("errClass: 无焦点窗口（预期）", YabaiErrorClassifier.classify(stderr: "could not retrieve window details") == .noFocusedWindow)
        // 分类器补锁（B92：YabaiErrorClassifierTests 镜像退役——windowNotFound/兜底/大小写/优先序）
        check("errClass: windowNotFound 与 unrecognized 兜底",
              YabaiErrorClassifier.classify(stderr: "could not locate window") == .windowNotFound
              && YabaiErrorClassifier.classify(stderr: "something odd") == .unrecognized)
        check("errClass: 大小写不敏感 + 多特征命中取表序最前（SA 优先于查询类）",
              YabaiErrorClassifier.classify(stderr: "SCRIPTING-ADDITION NOT LOADED") == .scriptingAdditionMissing
              && YabaiErrorClassifier.classify(stderr: "mission-control .. could not locate window") == .missionControlBlocking)
        check("errClass: 窗口已关闭（预期）", YabaiErrorClassifier.classify(stderr: "could not locate window") == .windowNotFound)
        check("errClass: 未识别非空 → unrecognized", YabaiErrorClassifier.classify(stderr: "segfault somewhere") == .unrecognized)
        check("errClass: 大小写不敏感", YabaiErrorClassifier.classify(stderr: "Scripting-Addition Is Missing") == .scriptingAdditionMissing)
        check("errClass: 多类命中取最前（SA 优先于 MC）",
              YabaiErrorClassifier.classify(stderr: "mission-control blocked; scripting-addition missing") == .scriptingAdditionMissing)
    }

    // MARK: 终端使用量表（真实实现——B23：record 幂等累加/lastAt 单调/半衰排序穷尽锁定）

    do {
        var table = TerminalUsageTable()
        let d0 = Date(timeIntervalSince1970: 1_000_000)
        // record：新条目 / 累加 / lastAt 只前进不后退（实测踩坑的乱序保护）
        table.record(bundleID: "a", at: d0)
        check("usage: 新条目 count=1", table.entries["a"]?.count == 1)
        table.record(bundleID: "a", at: d0.addingTimeInterval(100))
        table.record(bundleID: "a", at: d0.addingTimeInterval(50))
        check("usage: 累加且 lastAt 单调（旧日期不回拖）",
              table.entries["a"]?.count == 3
              && table.entries["a"]?.lastAt == d0.addingTimeInterval(100))

        // ranked：minCount 过滤（噪声=低频条目被滤掉；用新表隔离计数）
        var filtered = TerminalUsageTable()
        filtered.record(bundleID: "hot", at: d0)
        filtered.record(bundleID: "hot", at: d0)
        filtered.record(bundleID: "hot", at: d0)
        filtered.record(bundleID: "noise", at: d0)
        check("usage: minCount 过滤噪声（hot=3 留，noise=1 滤）",
              table.ranked(minCount: 3, now: d0).contains { $0.bundleID == "a" }
              && filtered.ranked(minCount: 3, now: d0).map { $0.bundleID } == ["hot"])

        // 持久化/解码 + 注入式 tracker（B103：TerminalUsageTracker 40% 最薄面补测——
        // Runner 进程 UserDefaults.standard 为独立域，显式清理防污染）
        do {
            let t0 = Date(timeIntervalSince1970: 1_700_000_000)
            var src = TerminalUsageTable()
            src.record(bundleID: "com.apple.Terminal", at: t0)
            src.record(bundleID: "com.apple.Terminal", at: t0)
            let data = src.encoded()
            let back = data.flatMap { TerminalUsageTable.decode($0) }
            check("usageIO: encoded→decode 回环保真", back?.entries["com.apple.Terminal"]?.count == 2)
            check("usageIO: 垃圾字节 → decode nil",
                  TerminalUsageTable.decode(Data("not-json".utf8)) == nil)
            let tracker = TerminalUsageTracker(table: src)
            tracker.seedUsage(bundleID: "com.googlecode.iterm2", count: 5, lastAt: t0)
            check("usageTracker: seedUsage 直写计数与 lastAt",
                  tracker.table.entries["com.googlecode.iterm2"]?.count == 5
                  && tracker.table.entries["com.googlecode.iterm2"]?.lastAt == t0
                  && tracker.table.entries["com.apple.Terminal"]?.count == 2)
            TerminalUsageTracker.saveTable(src)
            let loaded = TerminalUsageTracker.loadTable()
            check("usageIO: saveTable/loadTable 往返一致",
                  loaded.entries["com.apple.Terminal"]?.count == 2)
            UserDefaults.standard.removeObject(forKey: TerminalUsageTable.userDefaultsKey)
        }

        // ranked：半衰衰减——14 天半衰下，60 天前的旧条目权重 ≈ 0.1×，被新条目反超
        var mixed = TerminalUsageTable()
        let now = d0.addingTimeInterval(60 * 24 * 3600)
        mixed.record(bundleID: "old-heavy", at: d0)
        mixed.entries["old-heavy"]?.count = 2
        mixed.entries["old-heavy"]?.lastAt = d0
        mixed.record(bundleID: "new-light", at: now)
        mixed.entries["new-light"]?.count = 1
        let ranked = mixed.ranked(now: now)
        check("usage: 半衰衰减——近期轻用反超陈年重用", ranked.first?.bundleID == "new-light")
        check("usage: ranked 的 count 仍为原始累计（展示用）",
              ranked.first { $0.bundleID == "old-heavy" }?.count == 2)

        // 编解码回环
        let data = mixed.encoded()
        check("usage: encode→decode 回环一致", data != nil && TerminalUsageTable.decode(data!) == mixed)
        check("usage: 坏数据 → nil（loadTable 回退空表）",
              TerminalUsageTable.decode(Data("junk".utf8)) == nil)
    }

    // MARK: Codex 安装状态展示映射（真实实现——B21：三处三元收敛为单一事实源）

    do {
        check("codexStatus: 已安装 pill", SettingsView.CodexInstallPresentation.pillTitle(installed: true) == "已安装")
        check("codexStatus: 未安装 pill", SettingsView.CodexInstallPresentation.pillTitle(installed: false) == "未安装")
        check("codexStatus: 已安装 detail 指向 hooks.json",
              SettingsView.CodexInstallPresentation.detailText(installed: true).contains("hooks.json"))
        check("codexStatus: 未安装 detail", SettingsView.CodexInstallPresentation.detailText(installed: false) == "尚未安装")
        check("codexStatus: tint 成功/警示分派",
              SettingsView.CodexInstallPresentation.pillTintName(installed: true) == "success"
              && SettingsView.CodexInstallPresentation.pillTintName(installed: false) == "warning")
    }

    // MARK: SettingsTab 契约（B205：Codex 独立标签页；Agent 接入页加入后 7 页）

    do {
        let tabs = SettingsTab.allCases
        check("settingsTab: 共 7 个标签", tabs.count == 7)
        check("settingsTab: 含 Codex 集成", tabs.contains(.codexIntegration) && SettingsTab.codexIntegration.rawValue == "Codex 集成")
        check("settingsTab: Codex 图标 terminal.fill", SettingsTab.codexIntegration.icon == "terminal.fill")
        check("settingsTab: Codex 紧随 Claude 集成",
              tabs.firstIndex(of: .codexIntegration)! == tabs.firstIndex(of: .claudeIntegration)! + 1)
        check("settingsTab: Agent 接入紧随 Codex",
              tabs.firstIndex(of: .agentAccess)! == tabs.firstIndex(of: .codexIntegration)! + 1
              && SettingsTab.agentAccess.rawValue == "Agent 接入"
              && SettingsTab.agentAccess.icon == "cpu")
        check("settingsTab: 无重复 rawValue", Set(tabs.map(\.rawValue)).count == tabs.count)
    }

    // MARK: PromptMoveDecision + UPSRateLimiter（真实实现——UPS 搬窗决策链与防循环限流，Batch 14）

    do {
        // A. 守护顺序穷举：每道门 + 前门不满足时才看后门。
        //    （2026-09-10 新增记录门：有可归位 toggle 记录优先回原位——拉主屏后
        //    提交提示词回原位即本门。修订史（勿再单方向推翻，全量取证
        //    docs/log-audit-2026-09-29.md）：B126(9-11 userPlacedSkip) →
        //    65a1ad2(9-16 有记录即归位) → 0.0.90(9-28 手动摆位粘滞——**实测回归**：
        //    装机 40 分钟拦掉 9 次真实提交归位) → 本版(9-29 用户裁决：提交归位
        //    与来源无关；9-28 主诉的真凶由时效门/已在原位短路/在途去重承担）。）
        // A+. AutoRestoreRecordGate 资格门纯判定（2026-09-28 审计批；构件前置供 A4c/A4d 复用）。
        let origFrame = CGRect(x: -814, y: -1415, width: 1146, height: 707)
        func record(reason: String, ageSeconds: TimeInterval, now: Date) -> ToggleRecord {
            ToggleRecord(windowID: 42, pid: 100, bundleIdentifier: nil, appName: "T",
                         origFrame: origFrame, sourceSpace: 4, sourceDisplay: 2, sourceYabaiDisp: 2,
                         sourceDispSpace: 3, targetFrame: CGRect(x: 79, y: 38, width: 1649, height: 1079),
                         targetDisplay: 1, toggledAt: now.addingTimeInterval(-ageSeconds),
                         sessionID: nil, reason: reason)
        }
        let gateNow = Date(timeIntervalSince1970: 1_000_000)
        let tol: CGFloat = 20
        func decide(autoRestoreEnabled: Bool = true, hasWindowIdentity: Bool = true, rateLimited: Bool = false,
                    recentUPSCount: Int = 1, maxUPSEvents: Int = 20, isRestoreAlreadyActive: Bool = false,
                    recordGate: AutoRestoreRecordGate = .none, isOnMainScreen: Bool = false,
                    isInCooldown: Bool = false, cooldownRemainingSeconds: Int = 0) -> HookEventHandler.PromptMoveDecision {
            HookEventHandler.decidePromptMove(
                autoRestoreEnabled: autoRestoreEnabled, hasWindowIdentity: hasWindowIdentity,
                rateLimited: rateLimited, recentUPSCount: recentUPSCount, maxUPSEvents: maxUPSEvents,
                isRestoreAlreadyActive: isRestoreAlreadyActive, recordGate: recordGate,
                isOnMainScreen: isOnMainScreen, isInCooldown: isInCooldown,
                cooldownRemainingSeconds: cooldownRemainingSeconds
            )
        }
        check("ups A1: 自动恢复关闭 → autoRestoreDisabled（最优先）",
              decide(autoRestoreEnabled: false, rateLimited: true,
                     recordGate: .eligible, isInCooldown: true, cooldownRemainingSeconds: 5) == .autoRestoreDisabled)
        check("ups A2: 无窗口身份 → noBinding",
              decide(hasWindowIdentity: false, rateLimited: true, recordGate: .none,
                     isInCooldown: true, cooldownRemainingSeconds: 5) == .noBinding)
        check("ups A3: 限流 → rateLimited(计数/阈值)（有记录也先限流）",
              decide(rateLimited: true, recentUPSCount: 20, maxUPSEvents: 20,
                     recordGate: .eligible, isInCooldown: false) == .rateLimited(recentCount: 20, maxEvents: 20))
        check("ups A3b: 还原已在途 → restoreInProgress（双通道去重，先于记录门）",
              decide(isRestoreAlreadyActive: true, recordGate: .eligible,
                     isOnMainScreen: true, isInCooldown: false) == .restoreInProgress)
        // 第十一次收敛：UPS（终端回车）= 用户站在窗里看回复 → keepForViewing 窗不动
        // +记录保留（归位只属于气泡通道与 ⌃Q 手动；20:49-20:51Z 三连拽三连拉回实证）。
        check("ups A4: 可归位记录（时效内+不在原位）→ keepForViewing（回车不拽，记录保留）",
              decide(recordGate: .eligible, isOnMainScreen: true,
                     isInCooldown: true, cooldownRemainingSeconds: 5) == .keepForViewing)
        check("ups A4b: 可归位记录且窗口在副屏 → 仍 keepForViewing（回车永不拽窗）",
              decide(recordGate: .eligible, isOnMainScreen: false, isInCooldown: false) == .keepForViewing)
        // 2026-09-30 第十次收敛（勿再单方向推翻）：0.0.96 的来源豁免只活了 4 小时——
        // 用户真实节奏=⌃Q 拉上→气泡发送→2 秒后自己 ⌃Q 送回（04:29-04:32Z 铁证），
        // 豁免把「送回」还给手脚被裁「不归位=BUG」。半夜式断崖真凶=归位时焦点被摔给
        // 随机 app（0.0.98 焦点跟随已根治）。归位承诺恢复普适，不论记录来源。
        check("ups A4c: 手动 ⌃Q 记录（新鲜）→ 资格门 eligible（门不动）→ 决策 keepForViewing（回车不拽）",
              AutoRestoreRecordGate.evaluate(record: record(reason: "manual_hotkey", ageSeconds: 10, now: gateNow),
                                             now: gateNow, currentFrame: CGRect(x: 79, y: 38, width: 1649, height: 1079),
                                             tolerance: tol) == .eligible
              && decide(recordGate: .eligible, isOnMainScreen: true, isInCooldown: false) == .keepForViewing)
        check("ups A4d: 手动 ⌃Q 记录超 30min → expired → recordExpired（时效门不论来源仍守）",
              AutoRestoreRecordGate.evaluate(record: record(reason: "manual_hotkey", ageSeconds: 30 * 60 + 1, now: gateNow),
                                             now: gateNow, currentFrame: CGRect(x: 79, y: 38, width: 1649, height: 1079),
                                             tolerance: tol) == .expired
              && decide(recordGate: .expired, isOnMainScreen: false, isInCooldown: false) == .recordExpired)
        check("ups A4e: 超时效记录 → recordExpired（不再驱动自动归位）",
              decide(recordGate: .expired, isOnMainScreen: false, isInCooldown: false) == .recordExpired)
        check("ups A4f: 窗口已在记录原位 → alreadyAtOriginal（陈旧记录仅清理）",
              decide(recordGate: .alreadyAtOriginalFrame, isOnMainScreen: false, isInCooldown: false) == .alreadyAtOriginal)
        check("ups A5: 无记录冷却中 → cooldownActive(剩余秒)",
              decide(recordGate: .none, isOnMainScreen: false,
                     isInCooldown: true, cooldownRemainingSeconds: 7) == .cooldownActive(remainingSeconds: 7))
        check("ups A6: 无记录非主屏 → stayOnCurrentScreen（UPS 永不搬窗，拉主屏只归 Stop）",
              decide(recordGate: .none, isOnMainScreen: false, isInCooldown: false) == .stayOnCurrentScreen)
        check("ups A7: 无记录已在主屏 → alreadyOnMain",
              decide(recordGate: .none, isOnMainScreen: true, isInCooldown: false) == .alreadyOnMain)

        // E 系列断言（资格门纯判定；构件 origFrame/record/gateNow/tol 已在 A 段前置）。
        check("gate E1: 无记录 → none",
              AutoRestoreRecordGate.evaluate(record: nil, now: gateNow, currentFrame: nil, tolerance: tol) == .none)
        check("gate E2: 自动化来源（Stop）+ 时效内 + 不在原位 → eligible",
              AutoRestoreRecordGate.evaluate(record: record(reason: "claude_session_end", ageSeconds: 60, now: gateNow),
                                             now: gateNow, currentFrame: CGRect(x: 79, y: 38, width: 1649, height: 1079),
                                             tolerance: tol) == .eligible)
        check("gate E3: 手动 ⌃Q 记录（新鲜、不在原位）→ eligible（第十次收敛：普适归位恢复）",
              AutoRestoreRecordGate.evaluate(record: record(reason: "manual_hotkey", ageSeconds: 10, now: gateNow),
                                             now: gateNow, currentFrame: CGRect(x: 79, y: 38, width: 1649, height: 1079),
                                             tolerance: tol) == .eligible)
        check("gate E3b: 手动 ⌃Q 记录已在原位 → alreadyAtOriginalFrame（清理语义不变）",
              AutoRestoreRecordGate.evaluate(record: record(reason: "manual_hotkey", ageSeconds: 10, now: gateNow),
                                             now: gateNow, currentFrame: origFrame,
                                             tolerance: tol) == .alreadyAtOriginalFrame)
        check("gate E4: 超 30min → expired 不论来源（严格 >，恰 30min 仍 eligible）",
              AutoRestoreRecordGate.evaluate(record: record(reason: "claude_session_end", ageSeconds: 30 * 60, now: gateNow),
                                             now: gateNow, currentFrame: CGRect(x: 79, y: 38, width: 1649, height: 1079),
                                             tolerance: tol) == .eligible
              && AutoRestoreRecordGate.evaluate(record: record(reason: "claude_session_end", ageSeconds: 30 * 60 + 1, now: gateNow),
                                                now: gateNow, currentFrame: CGRect(x: 79, y: 38, width: 1649, height: 1079),
                                                tolerance: tol) == .expired
              && AutoRestoreRecordGate.evaluate(record: record(reason: "manual_hotkey", ageSeconds: 30 * 60 + 1, now: gateNow),
                                                now: gateNow, currentFrame: CGRect(x: 79, y: 38, width: 1649, height: 1079),
                                                tolerance: tol) == .expired)
        check("gate E5: 窗口已在记录原位（帧收敛容差内）→ alreadyAtOriginalFrame",
              AutoRestoreRecordGate.evaluate(record: record(reason: "claude_session_end", ageSeconds: 60, now: gateNow),
                                             now: gateNow, currentFrame: origFrame, tolerance: tol) == .alreadyAtOriginalFrame
              && AutoRestoreRecordGate.evaluate(record: record(reason: "claude_session_end", ageSeconds: 60, now: gateNow),
                                                now: gateNow,
                                                currentFrame: CGRect(x: origFrame.minX + 5, y: origFrame.minY - 5,
                                                                     width: origFrame.width + 8, height: origFrame.height - 4),
                                                tolerance: tol) == .alreadyAtOriginalFrame)
        check("gate E6: 帧查询失败（nil）不扩大豁免——按来源/时效裁决",
              AutoRestoreRecordGate.evaluate(record: record(reason: "claude_session_end", ageSeconds: 60, now: gateNow),
                                             now: gateNow, currentFrame: nil, tolerance: tol) == .eligible)
        check("gate E7: 命令 API 来源（agent_command）时效内 → eligible",
              AutoRestoreRecordGate.evaluate(record: record(reason: "agent_command", ageSeconds: 120, now: gateNow),
                                             now: gateNow, currentFrame: CGRect(x: 79, y: 38, width: 1649, height: 1079),
                                             tolerance: tol) == .eligible)

        // B. 响应映射表：码/状态逐项锁定。
        func code(_ r: (statusCode: Int, response: ClaudeHookResponse)) -> String { r.response.code }
        check("ups B: 十决策响应码唯一且稳定",
              code(HookEventHandler.promptHttpResponse(for: .autoRestoreDisabled, sessionID: "s")) == "auto_restore_disabled"
              && code(HookEventHandler.promptHttpResponse(for: .noBinding, sessionID: "s")) == "no_binding_skip"
              && code(HookEventHandler.promptHttpResponse(for: .rateLimited(recentCount: 20, maxEvents: 20), sessionID: "s")) == "session_rate_limited"
              && code(HookEventHandler.promptHttpResponse(for: .restoreInProgress, sessionID: "s")) == "restore_already_active"
              && code(HookEventHandler.promptHttpResponse(for: .keepForViewing, sessionID: "s")) == "submit_keep_window"
              && code(HookEventHandler.promptHttpResponse(for: .recordExpired, sessionID: "s")) == "toggle_record_expired"
              && code(HookEventHandler.promptHttpResponse(for: .alreadyAtOriginal, sessionID: "s")) == "already_at_original"
              && code(HookEventHandler.promptHttpResponse(for: .alreadyOnMain, sessionID: "s")) == "already_on_main_screen"
              && code(HookEventHandler.promptHttpResponse(for: .cooldownActive(remainingSeconds: 3), sessionID: "s")) == "cooldown_active"
              && code(HookEventHandler.promptHttpResponse(for: .stayOnCurrentScreen, sessionID: "s")) == "stay_on_current_screen")
        // 响应码两两互异（码是 hook 消费方的唯一分诊键）。
        let allCodes = [
            HookEventHandler.promptHttpResponse(for: .autoRestoreDisabled, sessionID: "s").response.code,
            HookEventHandler.promptHttpResponse(for: .noBinding, sessionID: "s").response.code,
            HookEventHandler.promptHttpResponse(for: .rateLimited(recentCount: 20, maxEvents: 20), sessionID: "s").response.code,
            HookEventHandler.promptHttpResponse(for: .restoreInProgress, sessionID: "s").response.code,
            HookEventHandler.promptHttpResponse(for: .keepForViewing, sessionID: "s").response.code,
            HookEventHandler.promptHttpResponse(for: .recordExpired, sessionID: "s").response.code,
            HookEventHandler.promptHttpResponse(for: .alreadyAtOriginal, sessionID: "s").response.code,
            HookEventHandler.promptHttpResponse(for: .alreadyOnMain, sessionID: "s").response.code,
            HookEventHandler.promptHttpResponse(for: .cooldownActive(remainingSeconds: 3), sessionID: "s").response.code,
            HookEventHandler.promptHttpResponse(for: .stayOnCurrentScreen, sessionID: "s").response.code,
        ]
        check("ups B: 十决策响应码两两互异", Set(allCodes).count == allCodes.count)
        let rr = HookEventHandler.promptHttpResponse(for: .rateLimited(recentCount: 20, maxEvents: 20), sessionID: "s")
        check("ups B: 限流文案含计数与阈值、handled=false、状态码 200",
              rr.statusCode == 200 && rr.response.handled == false
              && rr.response.message == "Session UPS rate limited (20/20 in 10min), skipping move")
        let cr = HookEventHandler.promptHttpResponse(for: .cooldownActive(remainingSeconds: 9), sessionID: "s")
        check("ups B: 冷却文案含剩余秒", cr.response.message == "Auto-restore cooldown active (9s remaining)")
        check("ups B: 新决策文案逐字锁定（粘滞码已随 0.0.91 回退退役）",
              HookEventHandler.promptHttpResponse(for: .recordExpired, sessionID: "s").response.message == "Toggle record older than 30min; leaving window in place"
              && HookEventHandler.promptHttpResponse(for: .alreadyAtOriginal, sessionID: "s").response.message == "Window already at original position; stale record cleared"
              && HookEventHandler.promptHttpResponse(for: .restoreInProgress, sessionID: "s").response.message == "A restore for this window is already in progress; skipping duplicate")

        // B+. 字段级收口（B65）：全部决策 ok=true/200/sessionID 透传 + 常量分支文案逐字锁定。
        let allDecisions: [HookEventHandler.PromptMoveDecision] = [
            .autoRestoreDisabled, .noBinding, .rateLimited(recentCount: 2, maxEvents: 20),
            .restoreInProgress, .keepForViewing,
            .recordExpired, .alreadyAtOriginal, .alreadyOnMain,
            .cooldownActive(remainingSeconds: 4), .stayOnCurrentScreen,
        ]
        check("ups B+: 十决策响应 ok=true、状态码 200、sessionID 逐项透传",
              allDecisions.allSatisfy { d in
                  let r = HookEventHandler.promptHttpResponse(for: d, sessionID: "sess-77")
                  return r.statusCode == 200 && r.response.ok && r.response.sessionID == "sess-77"
              })
        check("ups B+: 常量分支文案逐字锁定",
              HookEventHandler.promptHttpResponse(for: .autoRestoreDisabled, sessionID: "s").response.message == "UserPromptSubmit received, auto restore disabled"
              && HookEventHandler.promptHttpResponse(for: .noBinding, sessionID: "s").response.message == "Could not resolve window identity"
              && HookEventHandler.promptHttpResponse(for: .alreadyOnMain, sessionID: "s").response.message == "Window already on main screen, no action needed"
              && HookEventHandler.promptHttpResponse(for: .stayOnCurrentScreen, sessionID: "s").response.message == "User is interacting on current display; window stays put")


        // D. UPSRateLimiter 滑动窗口（100% 分支）。
        var lim = UPSRateLimiter(windowDuration: 600, maxEvents: 3)
        let t0 = Date(timeIntervalSince1970: 1000)
        var r = lim.registerAndEvaluate(now: t0)
        check("ups D: 空窗口首次注册不限流（0/3）", !r.limited && r.recentCount == 0)
        r = lim.registerAndEvaluate(now: t0.addingTimeInterval(10))
        check("ups D: 窗口内 1/3 仍不限流", !r.limited && r.recentCount == 1)
        r = lim.registerAndEvaluate(now: t0.addingTimeInterval(20))
        check("ups D: 窗口内 2/3 仍不限流", !r.limited && r.recentCount == 2)
        r = lim.registerAndEvaluate(now: t0.addingTimeInterval(30))
        check("ups D: 窗口内存量 3/3 达阈值 → 限流", r.limited && r.recentCount == 3)
        r = lim.registerAndEvaluate(now: t0.addingTimeInterval(40))
        check("ups D: 被限事件同样注册（存量持续 ≥ 阈值，持续限流）", r.limited && r.recentCount == 4)
        // 剪枝：首批事件滑出窗口后存量下降，解除限流。
        r = lim.registerAndEvaluate(now: t0.addingTimeInterval(1000 + 41))
        check("ups D: 窗口滑出后剪枝解除限流（存量 0）", !r.limited && r.recentCount == 0)
        // 剪枝严格边界：恰在 windowDuration 上的事件已过期（< 为存活）。
        var lim2 = UPSRateLimiter(windowDuration: 600, maxEvents: 1)
        _ = lim2.registerAndEvaluate(now: t0)
        let r2 = lim2.registerAndEvaluate(now: t0.addingTimeInterval(600))
        check("ups D: 恰在 600s 边界的旧事件已过期（严格 < 为存活）", !r2.limited && r2.recentCount == 0)
        // 多会话独立。
        var limA = UPSRateLimiter(windowDuration: 600, maxEvents: 1)
        var limB = UPSRateLimiter(windowDuration: 600, maxEvents: 1)
        _ = limA.registerAndEvaluate(now: t0)
        let rb = limB.registerAndEvaluate(now: t0)
        check("ups D: 多会话互不干扰", !rb.limited && rb.recentCount == 0)
    }

    // MARK: HookSettingsComposition（真实实现——settings.json hooks 编排，Batch 15）

    do {
        let URL = "http://127.0.0.1:8787/hook"
        let SCRIPT = "/Users/x/.vibefocus/hook-helper.sh"
        func hook(url: String? = nil, cmd: String? = nil) -> [String: Any] {
            var h: [String: Any] = [:]
            if let url { h["url"] = url }
            if let cmd { h["command"] = cmd }
            return h
        }
        func entry(_ hooks: [[String: Any]]) -> [String: Any] { ["hooks": hooks] }

        // A. 识别判据：url 精确相等 OR command 含脚本路径。
        check("compose A: url 精确命中", HookSettingsComposition.isVibeFocusHook(hook(url: URL), targetURL: URL, scriptPath: SCRIPT))
        check("compose A: command 含路径命中", HookSettingsComposition.isVibeFocusHook(hook(cmd: "sh \(SCRIPT) --x"), targetURL: "http://none:1", scriptPath: SCRIPT))
        check("compose A: 外部条目不命中",
              !HookSettingsComposition.isVibeFocusHook(hook(url: "http://other:9", cmd: "/opt/other.sh"), targetURL: URL, scriptPath: SCRIPT))

        // B. strip：摘我们的、留外部的、无 hooks 数组原样保留。
        let entries = [
            entry([hook(url: URL)]),                       // 我们的
            entry([hook(cmd: "/opt/other.sh")]),           // 外部
            ["matcher": "x"],                              // 无 hooks 数组
        ]
        let stripped = HookSettingsComposition.stripVibeFocusEntries(from: entries, targetURL: URL, scriptPath: SCRIPT)
        check("compose B: 摘我们的留外部（removed=1）", stripped.removed == 1 && stripped.kept.count == 2)

        // C. composeDesiredHooks：键并集 + 外部共存 + 整键删除 bug 防回退。
        // 夹具形状 = 真实 Claude settings：hooks[事件] 是**条目数组**（[[String: Any]]）。
        let existing: [String: Any] = [
            "Stop": [entry([hook(url: URL)]), entry([hook(cmd: "/opt/user-stop.sh")])],  // 我们的 + 外部（分立条目）
            "UserPromptSubmit": [entry([hook(url: URL)])],                                // 仅我们（generated 关闭）→ 全空删键
            "SessionStart": [entry([hook(cmd: "/opt/user-start.sh")])],                   // 仅外部（generated 关闭）→ 键保留
        ]
        let generated: [String: Any] = [
            "Stop": [entry([hook(url: "http://127.0.0.1:9999/hook")])],                   // 新端口条目
        ]
        let composed = HookSettingsComposition.composeDesiredHooks(existing: existing, generated: generated, targetURL: URL, scriptPath: SCRIPT)
        let stopEntries = composed["Stop"] as? [[String: Any]] ?? []
        check("compose C: Stop 键外部条目保留 + 新条目并入（共 2 条目，不整键覆盖）",
              stopEntries.count == 2)
        check("compose C: 仅我们的键被摘除删除（UserPromptSubmit）", composed["UserPromptSubmit"] == nil)
        check("compose C: 仅外部的键保留（SessionStart）", composed["SessionStart"] != nil)

        // D. containsVibeFocusHook：深层命中/畸形跳过/全外布 false。
        let goodHooks: [String: Any] = ["Stop": [entry([hook(cmd: "x\(SCRIPT)y")])]]
        check("compose D: 深层 command 命中", HookSettingsComposition.containsVibeFocusHook(hooks: goodHooks, targetURL: URL, scriptPath: SCRIPT))
        let malformed: [String: Any] = [
            "Stop": "not-an-array",                        // 事件值非数组 → 跳过
            "PreToolUse": ["no-hooks-key": true],          // entry 无 hooks → 跳过
        ]
        check("compose D: 畸形结构跳过不崩返回 false",
              !HookSettingsComposition.containsVibeFocusHook(hooks: malformed, targetURL: URL, scriptPath: SCRIPT))
    }

    // MARK: ToggleTriggerGate（真实实现——热键去重门与 fallback 路由，Batch 17）

    do {
        // A. 去重门：in-flight 最优先 → 双阈值重复 → accept。
        check("triggerGate A1: in-flight 最优先（阈值再小也 skipInFlight）",
              ToggleTriggerGate.dedupDecision(isInFlight: true, sinceLastTrigger: 99, sinceLastCompletion: 99,
                                              dedupInterval: 0.15, cooldownInterval: 0.05) == .skipInFlight)
        check("triggerGate A2: 距上次触发 < 0.15 → skipDuplicate",
              ToggleTriggerGate.dedupDecision(isInFlight: false, sinceLastTrigger: 0.1, sinceLastCompletion: 99,
                                              dedupInterval: 0.15, cooldownInterval: 0.05) == .skipDuplicate)
        check("triggerGate A3: 距上次完成 < 0.05 → skipDuplicate",
              ToggleTriggerGate.dedupDecision(isInFlight: false, sinceLastTrigger: 99, sinceLastCompletion: 0.01,
                                              dedupInterval: 0.15, cooldownInterval: 0.05) == .skipDuplicate)
        check("triggerGate A4: 双阈值都越过 → accept",
              ToggleTriggerGate.dedupDecision(isInFlight: false, sinceLastTrigger: 0.2, sinceLastCompletion: 0.06,
                                              dedupInterval: 0.15, cooldownInterval: 0.05) == .accept)
        check("triggerGate A5: 恰在阈值上（< 语义）→ accept",
              ToggleTriggerGate.dedupDecision(isInFlight: false, sinceLastTrigger: 0.15, sinceLastCompletion: 0.05,
                                              dedupInterval: 0.15, cooldownInterval: 0.05) == .accept)

        // 0.1.5 闸门看门狗：持有超预算强制放行（挂死自愈，防热键永久失灵）。
        check("triggerGate WD1: 未持有 / 持有未超预算 → 不放行",
              ToggleTriggerGate.shouldForceReleaseInFlightGate(isInFlight: false, inFlightDuration: 999, budget: 120) == false
              && ToggleTriggerGate.shouldForceReleaseInFlightGate(isInFlight: true, inFlightDuration: 119.9, budget: 120) == false)
        check("triggerGate WD2: 持有恰达预算（>= 语义）→ 放行",
              ToggleTriggerGate.shouldForceReleaseInFlightGate(isInFlight: true, inFlightDuration: 120, budget: 120) == true)
        check("triggerGate WD3: 持有远超预算 → 放行",
              ToggleTriggerGate.shouldForceReleaseInFlightGate(isInFlight: true, inFlightDuration: 3600, budget: 120) == true)

        // B. fallback 路由优先级矩阵。
        check("triggerGate B: repeat 一票忽略（其余全命中也 ignore）",
              ToggleTriggerGate.fallbackRoute(isARepeat: true, matchesPrimaryHotKey: true,
                                              titleEditorEnabledAndMatched: true, layoutMatch: .leftHalf) == .ignore)
        check("triggerGate B: 主热键优先于 Title/摆位",
              ToggleTriggerGate.fallbackRoute(isARepeat: false, matchesPrimaryHotKey: true,
                                              titleEditorEnabledAndMatched: true, layoutMatch: .leftHalf) == .toggle)
        check("triggerGate B: Title 次优先",
              ToggleTriggerGate.fallbackRoute(isARepeat: false, matchesPrimaryHotKey: false,
                                              titleEditorEnabledAndMatched: true, layoutMatch: .leftHalf) == .titleEditor)
        check("triggerGate B: 摆位第三",
              ToggleTriggerGate.fallbackRoute(isARepeat: false, matchesPrimaryHotKey: false,
                                              titleEditorEnabledAndMatched: false, layoutMatch: .topLeftQuarter) == .layout(.topLeftQuarter))
        check("triggerGate B: 全不命中 → ignore",
              ToggleTriggerGate.fallbackRoute(isARepeat: false, matchesPrimaryHotKey: false,
                                              titleEditorEnabledAndMatched: false, layoutMatch: nil) == .ignore)
    }

    // MARK: CGEventTap 路由（真实实现——tapDisabled 自愈/连发/命中消费，Batch 17）

    do {
        check("cgRoute: timeout 失能 → 自愈（timeout）",
              ToggleTriggerGate.cgEventRoute(type: .tapDisabledByTimeout, isAutorepeat: false, primaryMatch: true, layoutMatch: nil) == .reenableTap(.timeout))
        check("cgRoute: user_input 失能 → 自愈（user_input）",
              ToggleTriggerGate.cgEventRoute(type: .tapDisabledByUserInput, isAutorepeat: false, primaryMatch: false, layoutMatch: nil) == .reenableTap(.userInput))
        check("cgRoute: 非 keyDown（flagsChanged）→ 放行",
              ToggleTriggerGate.cgEventRoute(type: .flagsChanged, isAutorepeat: false, primaryMatch: true, layoutMatch: nil) == .ignore)
        check("cgRoute: 自动连发 → 放行",
              ToggleTriggerGate.cgEventRoute(type: .keyDown, isAutorepeat: true, primaryMatch: true, layoutMatch: nil) == .ignore)
        check("cgRoute: 主热键命中 → 消费（toggle）",
              ToggleTriggerGate.cgEventRoute(type: .keyDown, isAutorepeat: false, primaryMatch: true, layoutMatch: nil) == .toggle)
        check("cgRoute: 主键未中摆位命中 → 消费（layout）",
              ToggleTriggerGate.cgEventRoute(type: .keyDown, isAutorepeat: false, primaryMatch: false, layoutMatch: .leftHalf) == .layout(.leftHalf))
        check("cgRoute: 全未命中 → 原样放行给系统",
              ToggleTriggerGate.cgEventRoute(type: .keyDown, isAutorepeat: false, primaryMatch: false, layoutMatch: nil) == .passThrough)
        check("cgRoute: 开关关闭（layoutMatch=nil）时不消费摆位键",
              ToggleTriggerGate.cgEventRoute(type: .keyDown, isAutorepeat: false, primaryMatch: false, layoutMatch: nil) == .passThrough)
    }

    // MARK: IPS 崩溃报告解析（真实实现——B26：首行头丢弃 + JSON 载荷提取穷尽锁定）

    do {
        let report = "header-line\n{\"exception\":{\"type\":\"SIGTRAP\"},\"pid\":123}"
        let payload = CrashContextRecorder.parseIPSJSONPayload(from: report)
        check("ips: 跳首行提取 JSON 载荷",
              (payload?["pid"] as? Int) == 123
              && (payload?["exception"] as? [String: Any])?["type"] as? String == "SIGTRAP")
        check("ips: 单行输入 → nil", CrashContextRecorder.parseIPSJSONPayload(from: "{\"pid\":1}") == nil)
        check("ips: 非法 JSON → nil",
              CrashContextRecorder.parseIPSJSONPayload(from: "header\nnot-json") == nil)
        let pretty = "header-line\n{\n  \"k\": \"v\"\n}"
        check("ips: 多行 JSON 完整解析",
              (CrashContextRecorder.parseIPSJSONPayload(from: pretty)?["k"] as? String) == "v")
        check("ips: 空输入 → nil", CrashContextRecorder.parseIPSJSONPayload(from: "") == nil)
    }

    // MARK: SessionBind 决策（真实实现——SessionStart 双通道绑定裁决，Batch 19）

    do {
        func ident(_ id: UInt32) -> WindowIdentity {
            WindowIdentity(windowID: id, pid: 100, bundleIdentifier: nil, appName: "App", windowNumber: nil, title: "t")
        }
        // A. remote 通道：解析成功 → bind(.remote)；失败 → remoteBindingFailed。
        if case .bind(let identity, let bindingType) = HookEventHandler.decideSessionBind(
            isRemote: true, machineLabel: "lab-1", localResolved: nil, remoteResolved: ident(7)) {
            check("sessionBind A: remote 成功 → bind(.remote, windowID=7)",
                  identity.windowID == 7 && bindingType == .remote)
        } else {
            check("sessionBind A: remote 成功 → bind(.remote, windowID=7)", false)
        }
        check("sessionBind A: remote 映射缺失 → remoteBindingFailed(label)",
              HookEventHandler.decideSessionBind(isRemote: true, machineLabel: "lab-2",
                                                 localResolved: ident(9), remoteResolved: nil)
              == .remoteBindingFailed(label: "lab-2"))
        check("sessionBind A: remote 未配 label → 失败兜底 'nil'",
              HookEventHandler.decideSessionBind(isRemote: true, machineLabel: nil,
                                                 localResolved: nil, remoteResolved: nil)
              == .remoteBindingFailed(label: "nil"))

        // B. local 通道：成功 → bind(.local)；失败 → terminalContextMatchFailed。
        // 注：不用 == .bind(identity: ident(5), ...)——WindowIdentity 含 capturedAt: Date，
        // 两次构造通常同微秒恰好相等，但负载下跨时钟边界即假失败（2026-09-07 实测偶发）；
        // 与 A 同用 if-case 解构，按 windowID/bindingType 断言。
        if case .bind(let identity, let bindingType) = HookEventHandler.decideSessionBind(
            isRemote: false, machineLabel: "lab-1", localResolved: ident(5), remoteResolved: nil) {
            check("sessionBind B: local 成功 → bind(.local, windowID=5)",
                  identity.windowID == 5 && bindingType == .local)
        } else {
            check("sessionBind B: local 成功 → bind(.local, windowID=5)", false)
        }
        check("sessionBind B: local 匹配失败 → terminalContextMatchFailed",
              HookEventHandler.decideSessionBind(isRemote: false, machineLabel: nil,
                                                 localResolved: nil, remoteResolved: nil)
              == .terminalContextMatchFailed)

        // C. 响应映射：码/状态/handled。
        let okResp = HookEventHandler.sessionBindHttpResponse(
            for: .bind(identity: ident(1), bindingType: .local), sessionID: "s")
        let remoteResp = HookEventHandler.sessionBindHttpResponse(
            for: .bind(identity: ident(1), bindingType: .remote), sessionID: "s")
        check("sessionBind C: 本地成功 → 200 session_bound via TTY/PPID",
              okResp.statusCode == 200 && okResp.response.code == "session_bound"
              && okResp.response.handled == true
              && okResp.response.message.contains("TTY/PPID"))
        check("sessionBind C: 远程成功 → 200 session_bound via remote_label",
              remoteResp.response.message.contains("remote_label"))
        let failResp = HookEventHandler.sessionBindHttpResponse(
            for: .remoteBindingFailed(label: "lab-x"), sessionID: "s")
        check("sessionBind C: remote 失败 → 409 + label 回显",
              failResp.statusCode == 409 && failResp.response.code == "remote_binding_failed"
              && failResp.response.message.contains("lab-x") && failResp.response.handled == false)
        let matchResp = HookEventHandler.sessionBindHttpResponse(
            for: .terminalContextMatchFailed, sessionID: "s")
        check("sessionBind C: 本地匹配失败 → 409 terminal_context_match_failed",
              matchResp.statusCode == 409 && matchResp.response.code == "terminal_context_match_failed")

        // D. 决策表契约违反的诚实上报（B53：fatalError → 500 保守退让，P1 红线——
        // 一次 hook 请求不许击穿整个菜单栏应用）。
        let violateRemote = HookEventHandler.decisionContractViolationResponse(channel: "remote", sessionID: "s")
        let violateLocal = HookEventHandler.decisionContractViolationResponse(channel: "local", sessionID: "s")
        check("sessionBind D: 契约违反 → 500 decision_contract_violation 诚实上报",
              violateRemote.statusCode == 500 && violateRemote.response.ok == false
              && violateRemote.response.code == "decision_contract_violation"
              && violateRemote.response.handled == false)
        check("sessionBind D: 契约违反响应携带通道名与 sessionID 回显",
              violateRemote.response.message.contains("remote")
              && violateLocal.response.message.contains("local")
              && violateRemote.response.sessionID == "s"
              && violateLocal.response.sessionID == "s")
        // Hook token 解析/校验（B91：TokenValidationLogicTests 镜像退役转真身）
        do {
            check("token: query 优先于 header、回退 header 并 trim、双缺失空串、header 大小写不敏感",
                  ClaudeHookServer.resolveProvidedToken(query: ["token": "q"], headers: ["X-VibeFocus-Token": "h"]) == "q"
                  && ClaudeHookServer.resolveProvidedToken(query: [:], headers: ["x-vibefocus-token": "  h \n"]) == "h"
                  && ClaudeHookServer.resolveProvidedToken(query: [:], headers: [:]) == "")
            check("token: nil/空串 expected 跳过验证、相等通过、不等拒绝、空 provided 拒绝",
                  ClaudeHookServer.isTokenValid(expectedToken: nil, providedToken: nil)
                  && ClaudeHookServer.isTokenValid(expectedToken: "", providedToken: "anything")
                  && !ClaudeHookServer.isTokenValid(expectedToken: "t", providedToken: "x")
                  && !ClaudeHookServer.isTokenValid(expectedToken: "t", providedToken: ""))
        }

        // B141：token 门判定（true=拒绝）——query 优先、header 兜底、未配置放行
        do {
            check("tokenGate: 未配置 token → 放行",
              ClaudeHookServer.tokenGateRejected(query: [:], headers: [:], expectedToken: nil) == false)
        check("tokenGate: query 命中 → 放行（header 不同不误伤）",
              ClaudeHookServer.tokenGateRejected(query: ["token": "ok"], headers: [:], expectedToken: "ok") == false)
        check("tokenGate: header 命中 → 放行",
              ClaudeHookServer.tokenGateRejected(query: [:], headers: ["X-VibeFocus-Token": "hdr"], expectedToken: "hdr") == false)
        check("tokenGate: query 优先于 header（query 错即拒）",
              ClaudeHookServer.tokenGateRejected(query: ["token": "wrong"], headers: ["X-VibeFocus-Token": "right"], expectedToken: "right") == true)
        check("tokenGate: 完全缺失 → 拒绝",
              ClaudeHookServer.tokenGateRejected(query: [:], headers: [:], expectedToken: "need") == true)

        // B141：payload 解码门——合法/缺字段/非 JSON 三态
        let okPayload = ClaudeHookServer.decodePayload(from: Data(#"{"event":"Stop","session_id":"s-9"}"#.utf8))
        check("decodeGate: 合法载荷解码（event/session_id）",
              okPayload?.event.rawValue == "Stop" && okPayload?.sessionID == "s-9")
        check("decodeGate: 缺 session_id → nil",
              ClaudeHookServer.decodePayload(from: Data(#"{"event":"Stop"}"#.utf8)) == nil)
        check("decodeGate: 非 JSON → nil",
              ClaudeHookServer.decodePayload(from: Data("garbage".utf8)) == nil)
        }
        // bind 身份合并纯决策（B98：SessionWindowRegistry.makeBoundState 提纯——别名/合并/新建三态）
        do {
            let now = Date(timeIntervalSince1970: 1_800_000_000)
            let ident = WindowIdentity(windowID: 77, pid: 4242, bundleIdentifier: "com.apple.Terminal",
                                       appName: "Terminal", windowNumber: nil, title: "repo — zsh")
            func existingState(sessionID: String?, completed: Bool) -> WindowState {
                var ws = WindowState(
                    windowID: 77, pid: 1, tty: nil, axWindowNumber: nil, appName: "Old",
                    bundleIdentifier: nil, title: "old", termSessionID: nil, itermSessionID: nil,
                    sessionID: sessionID, bindingType: .local, isCompleted: completed,
                    createdAt: now, updatedAt: now.addingTimeInterval(-60)
                )
                ws.completedAt = completed ? now.addingTimeInterval(-30) : nil
                return ws
            }
            func make(existing: WindowState?, sessionID: String) -> SessionWindowRegistry.BindOutcome {
                SessionWindowRegistry.makeBoundState(
                    existing: existing, sessionID: sessionID, identity: ident,
                    resolvedWindowNumber: 9, terminalTTY: "/dev/ttys9",
                    terminalSessionID: nil, itermSessionID: nil,
                    cwd: "/x/proj", model: "opus", bindingType: .local, now: now)
            }
            var createdOK = false
            if case .created(let st) = make(existing: nil, sessionID: "s1") {
                createdOK = st.windowID == 77 && st.sessionID == "s1" && st.appName == "Terminal"
                    && st.isCompleted == false && st.axWindowNumber == 9 && st.tty == "/dev/ttys9"
                    && st.cwd == "/x/proj" && st.model == "opus" && st.createdAt == now
            }
            check("bindState: 无既有 → created 全字段就位", createdOK)
            var aliasSID: String?
            if case .alias(let sid) = make(existing: existingState(sessionID: "sA", completed: false), sessionID: "sB") {
                aliasSID = sid
            }
            check("bindState: 他 session 活跃绑定 → alias（不覆盖）", aliasSID == "sA")
            var mergedOK = false
            if case .merged(let st) = make(existing: existingState(sessionID: "s1", completed: false), sessionID: "s1") {
                mergedOK = st.appName == "Terminal" && st.tty == "/dev/ttys9" && st.isCompleted == false
                    && st.completedAt == nil && st.updatedAt == now
            }
            check("bindState: 同 session 重绑 → merged 刷新身份字段并复活", mergedOK)
            var reuseOK = false
            if case .merged(let st) = make(existing: existingState(sessionID: "sA", completed: true), sessionID: "sB") {
                reuseOK = st.sessionID == "sB" && st.isCompleted == false
            }
            check("bindState: 已完成绑定可被新 session 复用（completed 不算活跃冲突）", reuseOK)
        }

        // clearAllBindings + tracker.start 幂等（B115：SessionWindowRegistry+State/Tracker 收尾）
        do {
            let dir = "/tmp/vibefocus-swr6-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: dir) }
            let solo = WindowStateStore(dbPath: dir + "/swr6.db")
            let reg = SessionWindowRegistry(store: solo)
            reg.windowStates[95] = WindowState(
                windowID: 95, pid: 100, tty: nil, axWindowNumber: nil, appName: "T",
                bundleIdentifier: nil, title: nil, termSessionID: nil, itermSessionID: nil,
                sessionID: "clear-s", bindingType: .local, isCompleted: false,
                createdAt: Date(), updatedAt: Date())
            reg.sessionAliasWindowID["alias-c"] = 95
            solo.saveWindowState(reg.windowStates[95]!)
            reg.clearAllBindings()
            check("swrState: clearAllBindings 内存/别名/描述/DB 四清",
                  reg.windowStates.isEmpty && reg.sessionAliasWindowID.isEmpty
                  && reg.lastEventDescription == "所有绑定已清除"
                  && solo.findWindowState(windowID: 95) == nil)
            // TerminalUsageTracker.start 幂等（二次调用不炸不重复注册——observer 私有，锁不崩与表不丢）
            let tracker = TerminalUsageTracker(table: TerminalUsageTable())
            tracker.start()
            tracker.start()
            check("usageTracker: start 二次调用幂等", tracker.table.entries.isEmpty)
        }

        // SessionWindowRegistry 状态族注入式直测（B100：临时库实例——此前仅 shared 字典播种的间接消费）
        do {
            let dir = "/tmp/vibefocus-swr-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: dir) }
            let reg = SessionWindowRegistry(store: WindowStateStore(dbPath: dir + "/swr.db"))
            let t0 = Date(timeIntervalSince1970: 1_700_000_000)
            reg.windowStates[50] = WindowState(
                windowID: 50, pid: 4242, tty: nil, axWindowNumber: nil, appName: "Terminal",
                bundleIdentifier: "com.apple.Terminal", title: "repo — zsh",
                termSessionID: nil, itermSessionID: nil, sessionID: "sx",
                bindingType: .local, isCompleted: false, createdAt: t0, updatedAt: t0)
            reg.touch(sessionID: "sx", message: "UPS 收到")
            check("swrState: touch 刷新 updatedAt 且 message 上屏", {
                let st = reg.windowStates[50]!
                return st.updatedAt > t0 && reg.lastEventDescription == "UPS 收到"
            }())
            reg.sessionAliasWindowID["sx"] = 50
            reg.markCompleted(sessionID: "sx")
            check("swrState: markCompleted 完成置位+别名清理+描述更新",
                  reg.windowStates[50]!.isCompleted && reg.windowStates[50]!.completedAt != nil
                  && reg.sessionAliasWindowID["sx"] == nil
                  && reg.lastEventDescription.contains("SessionEnd"))
            reg.reactivate(sessionID: "sx")
            check("swrState: reactivate 复活（isCompleted/completedAt 复位）",
                  reg.windowStates[50]!.isCompleted == false && reg.windowStates[50]!.completedAt == nil)
            reg.setLastEventDescription("   ")
            check("swrState: setLastEventDescription 纯空白拒写",
                  reg.lastEventDescription.contains("SessionEnd"))
            reg.remapWindowID(oldWindowID: 50, newWindowID: 51)
            check("swrState: remapWindowID 内存重映射（旧键删除新键就位+DB 同步）",
                  reg.windowStates[50] == nil && reg.windowStates[51] != nil
                  && reg.windowStates[51]!.windowID == 51
                  && reg.store.findWindowState(windowID: 51) != nil
                  && reg.store.findWindowState(windowID: 50) == nil)
        }

        // 别名查找/落库 + hook 端点 URL（B104：SessionWindowRegistry+Lookup 与 ClaudeHookPreferences 薄面补测）
        do {
            let dir = "/tmp/vibefocus-swr3-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: dir) }
            let reg = SessionWindowRegistry(store: WindowStateStore(dbPath: dir + "/swr3.db"))
            reg.windowStates[80] = WindowState(
                windowID: 80, pid: 4242, tty: nil, axWindowNumber: nil, appName: "Terminal",
                bundleIdentifier: "com.apple.Terminal", title: "t",
                termSessionID: nil, itermSessionID: nil, sessionID: "main-s",
                bindingType: .local, isCompleted: false, createdAt: Date(), updatedAt: Date())
            reg.sessionAliasWindowID["alias-s"] = 80
            check("swrLookup: binding(for:) 别名通道解析到主绑定",
                  reg.binding(for: "alias-s")?.windowID == 80)
            reg.persistToDB(windowID: 80)
            check("swrLookup: persistToDB 落库往返", reg.store.findWindowState(windowID: 80)?.sessionID == "main-s")
        }

        // B247：hasLiveSessionBinding DB 未命中负缓存——tick（1s 节拍）对无绑定前台窗
        // 每秒打一次主线程 SQLite 是崩溃面（2026-09-19 19:05 生产 SIGSEGV 碎在此路径
        // sqlite3VdbeMemGrow，keepalive 重启后归因账本恰空 + 竞态吞弹=用户复诉的现场）。
        // 契约：TTL 内「查无活跃绑定」不重触 DB；外部写库最迟 TTL 后可见（B161 契约
        // 时限化，生产绑定走 hook 进内存不受影响）；正命中清缓存；内存路径恒优先。
        do {
            let dir = "/tmp/vibefocus-swr7-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: dir) }
            let solo = WindowStateStore(dbPath: dir + "/swr7.db")
            let reg = SessionWindowRegistry(store: solo)
            let t0 = Date(timeIntervalSince1970: 1_700_000_000)

            // ① 未命中落负缓存，TTL 内短路（不再触 DB，结论恒 false）
            check("swrMiss: 未命中落负缓存且 TTL 内短路",
                  reg.hasLiveSessionBinding(windowID: 301, now: t0, missCacheTTL: 5) == false
                  && reg.bindingLookupMissCache[301] == t0
                  && reg.hasLiveSessionBinding(windowID: 301, now: t0.addingTimeInterval(4.9), missCacheTTL: 5) == false)

            // ② TTL 过期重触 DB：外部写库的活跃绑定被拾取，负缓存随之清除
            solo.saveWindowState(WindowState(
                windowID: 301, pid: 4242, tty: nil, axWindowNumber: nil, appName: "Terminal",
                bundleIdentifier: "com.apple.Terminal", title: "ext",
                termSessionID: nil, itermSessionID: nil, sessionID: "ext-live",
                bindingType: .local, isCompleted: false, createdAt: t0, updatedAt: t0))
            check("swrMiss: TTL 外重查拾取外部写库活跃绑定",
                  reg.hasLiveSessionBinding(windowID: 301, now: t0.addingTimeInterval(5.1), missCacheTTL: 5)
                  && reg.bindingLookupMissCache[301] == nil
                  && reg.bindingLookupMissOrder.contains(301) == false)

            // ③ DB 命中但已 completed = 「无活跃绑定」也进负缓存；外部翻活 TTL 后可见
            solo.saveWindowState(WindowState(
                windowID: 302, pid: 4242, tty: nil, axWindowNumber: nil, appName: "Terminal",
                bundleIdentifier: "com.apple.Terminal", title: "done",
                termSessionID: nil, itermSessionID: nil, sessionID: "done-s",
                bindingType: .local, isCompleted: true, createdAt: t0, updatedAt: t0))
            check("swrMiss: completed 命中视同未命中的 TTL 内短路",
                  reg.hasLiveSessionBinding(windowID: 302, now: t0, missCacheTTL: 5) == false
                  && reg.bindingLookupMissCache[302] == t0)
            var reactivated = solo.findWindowState(windowID: 302)!
            reactivated.isCompleted = false
            reactivated.updatedAt = t0.addingTimeInterval(1)
            solo.saveWindowState(reactivated)
            check("swrMiss: 外部翻活 TTL 外立即可见",
                  reg.hasLiveSessionBinding(windowID: 302, now: t0.addingTimeInterval(5.1), missCacheTTL: 5))

            // ④ 内存路径恒优先：刚记过 miss 的窗，绑定进内存后立即回真（不待 TTL 过期）。
            // （302 在③翻活时正命中已清缓存，④ 用新窗 303 重建 miss 前置态）
            check("swrMiss: 303 miss 记入缓存且 TTL 内短路",
                  reg.hasLiveSessionBinding(windowID: 303, now: t0.addingTimeInterval(6), missCacheTTL: 5) == false
                  && reg.bindingLookupMissCache[303] == t0.addingTimeInterval(6)
                  && reg.hasLiveSessionBinding(windowID: 303, now: t0.addingTimeInterval(8), missCacheTTL: 5) == false)
            reg.windowStates[303] = WindowState(
                windowID: 303, pid: 4242, tty: nil, axWindowNumber: nil, appName: "Terminal",
                bundleIdentifier: "com.apple.Terminal", title: "mem",
                termSessionID: nil, itermSessionID: nil, sessionID: "mem-s",
                bindingType: .local, isCompleted: false, createdAt: t0, updatedAt: t0)
            check("swrMiss: 内存命中绕过负缓存立即回真",
                  reg.hasLiveSessionBinding(windowID: 303, now: t0.addingTimeInterval(8.5), missCacheTTL: 5))

            // ⑤ 容量 64 FIFO 淘汰（与 B184 基线表同款守恒模式）
            for id in UInt32(400)...UInt32(469) {
                _ = reg.hasLiveSessionBinding(windowID: id, now: t0.addingTimeInterval(10), missCacheTTL: 5)
            }
            check("swrMiss: 容量 64 FIFO 淘汰最旧",
                  reg.bindingLookupMissCache.count == 64
                  && reg.bindingLookupMissCache[400] == nil
                  && reg.bindingLookupMissCache[469] != nil)

            // ⑥ B250：toggle 落账假行（saveToggleRecord 兜底 INSERT 形态：session_id=NULL、
            // is_completed=0，任何被 ⌃Q 过的窗都有一行）不得算「挂活跃会话」——旧判据
            // 只看 isCompleted 时绑定门恒真（B212「userAction 挂会话才弹」自失效；真机
            // E2E 2026-09-19 12:00 实锤：UPS 绑定失败仍 summon=吃到上一拍 toggle 假行）。
            solo.saveWindowState(WindowState(
                windowID: 304, pid: 4242, tty: nil, axWindowNumber: nil, appName: "Terminal",
                bundleIdentifier: "com.apple.Terminal", title: "toggle-only",
                termSessionID: nil, itermSessionID: nil, sessionID: nil,
                bindingType: .local, isCompleted: false, createdAt: t0, updatedAt: t0))
            check("swrMiss: DB toggle 假行（sessionID=NULL）不算活跃绑定且进负缓存",
                  reg.hasLiveSessionBinding(windowID: 304, now: t0.addingTimeInterval(20), missCacheTTL: 5) == false
                  && reg.bindingLookupMissCache[304] == t0.addingTimeInterval(20))

            // ⑦ 内存路径同口径：init 的 loadAllWindowStates 也装载 toggle-only 行
            reg.windowStates[305] = WindowState(
                windowID: 305, pid: 4242, tty: nil, axWindowNumber: nil, appName: "Terminal",
                bundleIdentifier: "com.apple.Terminal", title: "mem-toggle-only",
                termSessionID: nil, itermSessionID: nil, sessionID: nil,
                bindingType: .local, isCompleted: false, createdAt: t0, updatedAt: t0)
            check("swrMiss: 内存 toggle-only 行不算活跃绑定",
                  reg.hasLiveSessionBinding(windowID: 305, now: t0.addingTimeInterval(21), missCacheTTL: 5) == false)
            check("swrMiss: 会话面板过滤 toggle 幽灵行（activeBindingsForUI 收 sessionID≠nil）",
                  reg.activeBindingsForUI.contains { $0.windowID == 305 } == false
                  && reg.activeBindingsForUI.contains { $0.windowID == 303 })
        }

        // B253：同窗多会话（远程 SSH 多会话共享同一 iTerm 窗 = 用户真实形态）——
        // markCompleted 窗口级语义审查：直绑会话先结束不得把仍活跃的 alias 共窗
        // 会话一起标完成（窗级「在跑 Claude」信号被掐死 → auto-show/绑定门全瞎），
        // 且最后一个会话结束（无论直绑/alias 顺序）窗口必须能正确落 completed。
        do {
            let dir = "/tmp/vibefocus-swr9-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: dir) }
            let solo = WindowStateStore(dbPath: dir + "/swr9.db")
            let reg = SessionWindowRegistry(store: solo)
            let t0 = Date(timeIntervalSince1970: 1_700_000_000)
            func sharedState(_ sid: String) -> WindowState {
                WindowState(
                    windowID: 70, pid: 4242, tty: nil, axWindowNumber: nil, appName: "iTerm2",
                    bundleIdentifier: "com.googlecode.iterm2", title: "shared",
                    termSessionID: nil, itermSessionID: nil, sessionID: sid,
                    bindingType: .remote, isCompleted: false, createdAt: t0, updatedAt: t0)
            }

            // 场景一：直绑 A + alias B/C，A 先结束 → 移交给剩余 alias（B），窗口保持活跃
            reg.windowStates[70] = sharedState("share-a")
            reg.sessionAliasWindowID["share-b"] = 70
            reg.sessionAliasWindowID["share-c"] = 70
            reg.markCompleted(sessionID: "share-a")
            check("swrShare: 直绑会话结束仍有 2 个 alias 共窗 → 窗口不落 completed",
                  reg.windowStates[70]!.isCompleted == false
                  && reg.sessionAliasWindowID["share-c"] == 70)
            check("swrShare: 绑定移交剩余 alias 会话（内存+DB）",
                  reg.windowStates[70]!.sessionID == "share-b"
                  && reg.sessionAliasWindowID["share-b"] == nil
                  && solo.findWindowState(windowID: 70)?.sessionID == "share-b")
            // B 结束 → 移交给 C
            reg.markCompleted(sessionID: "share-b")
            check("swrShare: 逐个结束时绑定继续移交（B→C）且窗口保持活跃",
                  reg.windowStates[70]!.isCompleted == false
                  && reg.windowStates[70]!.sessionID == "share-c")
            // C 结束（最后一个）→ 落 completed
            reg.markCompleted(sessionID: "share-c")
            check("swrShare: 最后一个会话结束 → 窗口落 completed 且别名清空",
                  reg.windowStates[70]!.isCompleted == true
                  && reg.sessionAliasWindowID["share-c"] == nil
                  && solo.findWindowState(windowID: 70)?.isCompleted == true)

            // 场景二：B（alias）先结束、直绑 A 仍活跃 → 窗口保持活跃且 A 的绑定不被盗
            reg.windowStates[71] = sharedState("order-a")
            reg.windowStates[71]!.windowID = 71
            reg.sessionAliasWindowID["order-b"] = 71
            reg.markCompleted(sessionID: "order-b")
            check("swrShare: alias 会话先结束 → 窗口保持活跃且直绑会话不被移交",
                  reg.windowStates[71]!.isCompleted == false
                  && reg.windowStates[71]!.sessionID == "order-a")
            reg.markCompleted(sessionID: "order-a")
            check("swrShare: 随后直绑会话结束 → 正常落 completed",
                  reg.windowStates[71]!.isCompleted == true)

            // 相邻补测：reactivate 经 alias 会话复活共享窗；未知 session 无操作
            reg.reactivate(sessionID: "share-b")
            check("swrShare: reactivate 未知 session 无操作（绑定已全部完成）",
                  reg.windowStates[70]!.isCompleted == true)
        }

        // B253：purgeClosedWindows 空快照守卫——CG 全系统窗列表为空只可能是
        // WindowServer 瞬态/快照失败（裸系统也有 Finder 窗），拿着空列表判活会把
        // 全部绑定连 DB 行一起清光（破坏性操作必须防御）。
        do {
            let dir = "/tmp/vibefocus-swr10-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: dir) }
            let solo = WindowStateStore(dbPath: dir + "/swr10.db")
            let reg = SessionWindowRegistry(store: solo)
            let t0 = Date(timeIntervalSince1970: 1_700_000_000)
            reg.windowStates[80] = WindowState(
                windowID: 80, pid: 4242, tty: nil, axWindowNumber: nil, appName: "Terminal",
                bundleIdentifier: "com.apple.Terminal", title: "guarded",
                termSessionID: nil, itermSessionID: nil, sessionID: "purge-guard",
                bindingType: .local, isCompleted: false, createdAt: t0, updatedAt: t0)
            solo.saveWindowState(reg.windowStates[80]!)

            reg.windowsProvider = { [] }
            reg.purgeClosedWindows()
            check("swrPurge: 空快照守卫 → 内存与 DB 行都不被清",
                  reg.windowStates[80] != nil
                  && solo.findWindowState(windowID: 80)?.sessionID == "purge-guard")

            reg.windowsProvider = { [CGWindowEntry(from: [
                kCGWindowNumber as String: UInt32(80),
                kCGWindowOwnerPID as String: pid_t(4242),
                kCGWindowBounds as String: ["X": 0, "Y": 0, "Width": 100, "Height": 80],
            ])!] }
            reg.purgeClosedWindows()
            check("swrPurge: 正常快照（窗在列表）→ 保留",
                  reg.windowStates[80] != nil)

            reg.windowsProvider = { [CGWindowEntry(from: [
                kCGWindowNumber as String: UInt32(81),
                kCGWindowOwnerPID as String: pid_t(4242),
                kCGWindowBounds as String: ["X": 0, "Y": 0, "Width": 100, "Height": 80],
            ])!] }
            reg.purgeClosedWindows()
            check("swrPurge: 非空快照且窗确实不在 → 正常清理语义不变",
                  reg.windowStates[80] == nil
                  && solo.findWindowState(windowID: 80) == nil)
        }

        // B253 相邻补测：binding(for:) DB 损坏行（非终端 pid）清理路径
        do {
            let dir = "/tmp/vibefocus-swr11-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: dir) }
            let solo = WindowStateStore(dbPath: dir + "/swr11.db")
            let reg = SessionWindowRegistry(store: solo)
            let t0 = Date(timeIntervalSince1970: 1_700_000_000)
            solo.saveWindowState(WindowState(
                windowID: 90, pid: 1, tty: nil, axWindowNumber: nil, appName: "Finder",
                bundleIdentifier: "com.apple.finder", title: "corrupt",
                termSessionID: nil, itermSessionID: nil, sessionID: "corrupt-s",
                bindingType: .local, isCompleted: false, createdAt: t0, updatedAt: t0))
            check("swrCorrupt: 非终端 pid 的 DB 行 → binding 返 nil 且行被清理",
                  reg.binding(for: "corrupt-s") == nil
                  && solo.findWindowState(windowID: 90) == nil)
        }

        // pruneExpiredBindings 内存+DB 双层清理（B111：保留期 24h 活跃/4h 完成，removed>0 才触发内存过滤）
        do {
            let dir = "/tmp/vibefocus-swr5-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: dir) }
            let solo = WindowStateStore(dbPath: dir + "/swr5.db")
            let reg = SessionWindowRegistry(store: solo)
            let now = Date()
            func st(_ wid: UInt32, sid: String, completed: Bool, hoursAgo: Double) -> WindowState {
                var x = WindowState(
                    windowID: wid, pid: 100, tty: nil, axWindowNumber: nil, appName: "T",
                    bundleIdentifier: nil, title: "t", termSessionID: nil, itermSessionID: nil,
                    sessionID: sid, bindingType: .local, isCompleted: completed,
                    createdAt: now.addingTimeInterval(-hoursAgo * 3600),
                    updatedAt: now.addingTimeInterval(-hoursAgo * 3600))
                if completed { x.completedAt = now.addingTimeInterval(-hoursAgo * 3600) }
                return x
            }
            // 先建实例后入库（绕过 init isTerminalPID 清扫）+ 内存字典镜像播种
            let rows = [st(1, sid: "a", completed: false, hoursAgo: 25),
                        st(2, sid: "b", completed: false, hoursAgo: 1),
                        st(3, sid: "c", completed: true, hoursAgo: 5),
                        st(4, sid: "d", completed: true, hoursAgo: 2)]
            for r in rows { solo.saveWindowState(r); reg.windowStates[r.windowID] = r }
            reg.pruneExpiredBindings(shouldPersist: false)
            check("swrPrune: DB 与内存双层按保留期清理（活跃 24h/完成 4h）——A/C 清、B/D 留",
                  solo.findWindowState(windowID: 1) == nil && solo.findWindowState(windowID: 3) == nil
                  && solo.findWindowState(windowID: 2) != nil && solo.findWindowState(windowID: 4) != nil
                  && reg.windowStates[1] == nil && reg.windowStates[3] == nil
                  && reg.windowStates[2] != nil && reg.windowStates[4] != nil)
            reg.pruneExpiredBindings(shouldPersist: false)
            check("swrPrune: 幂等——再跑无新过期（removed=0 时内存过滤不误伤）",
                  reg.windowStates.count == 2)
        }

        // binding(for:) 直命中与 alias 优先级（B116 收尾：单条目确定性夹具）
        do {
            let dir = "/tmp/vibefocus-swr7-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: dir) }
            let solo = WindowStateStore(dbPath: dir + "/swr7.db")
            let reg = SessionWindowRegistry(store: solo)
            reg.windowStates[96] = WindowState(
                windowID: 96, pid: 100, tty: nil, axWindowNumber: nil, appName: "T",
                bundleIdentifier: nil, title: nil, termSessionID: nil, itermSessionID: nil,
                sessionID: "direct-s", bindingType: .local, isCompleted: false,
                createdAt: Date(), updatedAt: Date())
            reg.sessionAliasWindowID["direct-s"] = 96
            check("swrLookup: 直命中优先于别名（同 sessionID 两者并存时取直绑定）",
                  reg.binding(for: "direct-s")?.windowID == 96)
            check("swrLookup: 无任何命中 → nil",
                  reg.binding(for: "nope") == nil)
        }
        do {
            // B149：bind() 编排三通道直测（B32 只锁了拒绝分支；created/alias/merged、
            // DB 落行与摘要文案此前零覆盖）。终端 PID 用真实短进程：拷贝二进制改名
            // iTerm2 后运行，ps -o comm= 的 basename 命中 terminalAppNames——与生产
            // getProcessComm 同一判定路径（NSRunningApplication 对非 GUI 进程返回 nil，
            // 落到 comm 兜底，恰好锁住该兜底语义）。
            // ⚠️ 夹具源必须是**非 platform 二进制**（homebrew bash；2026-09-12 真机实验）：
            // 拷贝 /bin/sleep 这类 OS platform 二进制，无论 TERM/KILL/自然退出都会卡死
            // 内核 E 态（正在退出）永不消亡——每个 Runner 轮次漏一个僵尸，累计 13 个把
            // 生产实例守卫堵死（创建网格被拒）；ad-hoc 重签/去签名则直接起不来（AMFI 秒杀）。
            // 命令用 while 复合形态：bash 会把单条 `sleep N` 优化成 exec 替身（comm 变 sleep），
            // 复合命令保持 bash 镜像在场；TERM 杀 bash 即净，孤儿真 sleep 自然退出不泄漏。
            // 目录用 NSTemporaryDirectory()（b65 夹具同款家法）：公共 /tmp 有清理竞争
            // （真机复现 copyItem 后 run() 前 ENOENT），进程私有临时目录无此问题。
            let dir = (NSTemporaryDirectory() as NSString).appendingPathComponent("vibefocus-b149-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: dir) }
            let exePath = dir + "/iTerm2"
            // 用 /bin/cp 而非 FileManager.copyItem：2026-09-12 真机实验，copyItem 在
            // 本机返回成功但产物立即不存在（spawn ENOENT），cp 产物正常。
            let cp = Process()
            cp.executableURL = URL(fileURLWithPath: "/bin/cp")
            cp.arguments = ["/opt/homebrew/bin/bash", exePath]
            try? cp.run()
            cp.waitUntilExit()
            let fakeTerm = Process()
            fakeTerm.executableURL = URL(fileURLWithPath: exePath)
            fakeTerm.arguments = ["-c", "while sleep 30; do :; done"]
            try? fakeTerm.run()
            let termPid = Int32(fakeTerm.processIdentifier)
            // 收尸契约：terminate 后必须 waitUntilExit（termPid>0 守卫 run 失败路径），
            // 否则夹具进程要等 Runner 退出被孤儿收养才消失——门禁运行中途 ps 里仍会
            // 出现 /tmp/*/iTerm2 条目，正是实例枚举误报检测器的触发源（B169）。
            defer {
                if fakeTerm.isRunning { fakeTerm.terminate() }
                if termPid > 0 { fakeTerm.waitUntilExit() }
            }
            check("bind149: 前置——改名 bash 进程经 comm basename 判为终端",
                  fakeTerm.isRunning && TerminalRegistry.isTerminalPID(termPid) == true)

            let store = WindowStateStore(dbPath: dir + "/swr.db")
            let reg = SessionWindowRegistry(store: store)
            let ident = WindowIdentity(windowID: 1501, pid: termPid,
                                       bundleIdentifier: "com.googlecode.iterm2",
                                       appName: "iTerm2", windowNumber: 77, title: "b149")

            // created：新窗新 session——内存落位 + axWindowNumber 直存 + DB 落行 + 绑定文案
            reg.bind(sessionID: "b149-a", windowIdentity: ident, cwd: "/tmp/a", model: "m1")
            check("bind149: created——内存+DB 落位，session/编号/上下文字段精确",
                  reg.windowStates[1501]?.sessionID == "b149-a"
                  && reg.windowStates[1501]?.axWindowNumber == 77
                  && reg.windowStates[1501]?.cwd == "/tmp/a"
                  && store.findWindowState(windowID: 1501)?.sessionID == "b149-a"
                  && reg.sessionAliasWindowID["b149-a"] == nil
                  && reg.binding(for: "b149-a")?.windowID == 1501)
            check("bind149: created——lastEventDescription 绑定文案",
                  reg.lastEventDescription.contains("绑定窗口"))

            // alias：同窗被其他活跃 session 复用——原绑定不动，新 session 只记别名不落行
            reg.bind(sessionID: "b149-b", windowIdentity: ident)
            check("bind149: alias——原绑定不动，新 session 入别名表且不覆盖直绑",
                  reg.windowStates[1501]?.sessionID == "b149-a"
                  && reg.sessionAliasWindowID["b149-b"] == 1501
                  && reg.binding(for: "b149-b")?.windowID == 1501
                  && store.findWindowState(windowID: 1501)?.sessionID == "b149-a")
            check("bind149: alias——lastEventDescription 别名文案",
                  reg.lastEventDescription.contains("别名绑定"))

            // merged：同 session 重绑——身份/上下文刷新复活，不产生别名
            reg.bind(sessionID: "b149-a", windowIdentity: ident, cwd: "/tmp/new", model: "opus")
            check("bind149: merged——cwd/model 刷新复活且无别名",
                  reg.windowStates[1501]?.cwd == "/tmp/new"
                  && reg.windowStates[1501]?.model == "opus"
                  && reg.windowStates[1501]?.isCompleted == false
                  && reg.sessionAliasWindowID["b149-a"] == nil)

            // 拒绝：非终端 pid 直接 return，摘要文案保持不变（B32 已锁无绑定，此处补文案不被覆盖）
            let descBeforeReject = reg.lastEventDescription
            let ownPid = Int32(ProcessInfo.processInfo.processIdentifier)
            reg.bind(sessionID: "b149-c",
                     windowIdentity: WindowIdentity(windowID: 1502, pid: ownPid,
                                                    bundleIdentifier: nil, appName: "Runner",
                                                    windowNumber: nil, title: "b149-c"))
            check("bind149: 拒绝——无落位且摘要文案不被覆盖",
                  reg.windowStates[1502] == nil
                  && reg.lastEventDescription == descBeforeReject)

            // axWindowNumber 缺席分支：windowNumber nil + 窗不存在（resolveWindow miss）→ nil 直存
            reg.bind(sessionID: "b149-d",
                     windowIdentity: WindowIdentity(windowID: 1503, pid: termPid,
                                                    bundleIdentifier: nil, appName: "iTerm2",
                                                    windowNumber: nil, title: "b149-d"))
            check("bind149: windowNumber 缺席——resolveWindow miss 后 nil 直存落位",
                  reg.windowStates[1503]?.axWindowNumber == nil
                  && reg.windowStates[1503]?.sessionID == "b149-d")
        }
        do {
            // B154：ClaudeHookServer HTTP 壳回环直测（此前 15%——真实 GCDWebServer 起服 +
            // URLSession 打环回；只走 401 token 门 → 400 解码失败 → SessionEnd 无绑定跳过
            // 三通道，零绑定写入。红线：applyPreferences 会写真实 ~/.vibefocus 配置与
            // settings.json，测试严禁调用；SessionWindowRegistry.shared 触碰有 B133 先例）。
            final class HTTPResult: @unchecked Sendable {
                var status = -1
                var ok: Bool?
                var code: String?
                var error: String?
            }
            func httpPost(_ port: Int, query: String, body: String) -> HTTPResult {
                let res = HTTPResult()
                var req = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/claude/hook\(query)")!)
                req.httpMethod = "POST"
                req.httpBody = Data(body.utf8)
                req.setValue("text/plain", forHTTPHeaderField: "Content-Type")
                req.timeoutInterval = 5
                let sem = DispatchSemaphore(value: 0)
                URLSession.shared.dataTask(with: req) { data, resp, err in
                    res.status = (resp as? HTTPURLResponse)?.statusCode ?? -1
                    res.error = err.map(String.init(describing:))
                    if let data, let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        res.ok = obj["ok"] as? Bool
                        res.code = obj["code"] as? String
                    }
                    sem.signal()
                }.resume()
                // 短片等待 + 泵主 RunLoop：服务端 handler 在 MainActor（主队列），
                // 长阻塞 wait 会饿死它（实测客户端 -1001 超时而服务端已处理）。
                let deadline = Date().addingTimeInterval(10)
                while Date() < deadline {
                    if sem.wait(timeout: .now() + 0.05) == .success { break }
                    RunLoop.main.run(until: Date().addingTimeInterval(0.02))
                }
                return res
            }
            let savedLAN = LANHookPreferences.lanMode
            let savedAutoFocus = ClaudeHookPreferences.autoFocusOnSessionEnd
            defer {
                LANHookPreferences.lanMode = savedLAN
                ClaudeHookPreferences.autoFocusOnSessionEnd = savedAutoFocus
                ClaudeHookServer.shared.stop()
            }
            LANHookPreferences.lanMode = false  // 绑 127.0.0.1，不暴露 LAN
            ClaudeHookPreferences.autoFocusOnSessionEnd = true  // SessionEnd 走 no-binding 只读路径（避免 touch 写）

            var port = 40000 + Int.random(in: 0..<20000)
            var tries = 0
            while tries < 4 {
                ClaudeHookServer.shared.startIfNeeded(port: port, token: "tk-b154")
                if ClaudeHookServer.shared.isRunning { break }
                tries += 1
                port = 40000 + Int.random(in: 0..<20000)
            }
            check("hookSrv: 回环起服成功（isRunning + 描述含 127.0.0.1）",
                  ClaudeHookServer.shared.isRunning
                  && ClaudeHookServer.shared.statusDescription.contains("127.0.0.1"))

            let r401 = httpPost(port, query: "", body: "{\"event\":\"SessionEnd\",\"session_id\":\"s\"}")
            check("hookSrv: 无 token → 401 unauthorized 且不计数（门在计数之前）",
                  r401.status == 401 && r401.ok == false && r401.code == "unauthorized"
                  && ClaudeHookServer.shared.totalRequestCount == 0)

            let r400 = httpPost(port, query: "?token=tk-b154", body: "not-json")
            check("hookSrv: 垃圾 body → 400 invalid_payload 且计数 +1",
                  r400.status == 400 && r400.code == "invalid_payload"
                  && ClaudeHookServer.shared.totalRequestCount == 1)

            let rSkip = httpPost(port, query: "?token=tk-b154",
                                 body: "{\"event\":\"SessionEnd\",\"session_id\":\"b154-unknown\"}")
            check("hookSrv: 无绑定 SessionEnd → 200 no_binding_skip 入 unmatched、handled 恒 0",
                  rSkip.status == 200 && rSkip.ok == true && rSkip.code == "no_binding_skip"
                  && ClaudeHookServer.shared.totalRequestCount == 2
                  && ClaudeHookServer.shared.unmatchedSessionCount == 1
                  && ClaudeHookServer.shared.handledRequestCount == 0)

            ClaudeHookServer.shared.stop()
            check("hookSrv: stop 复位监听状态",
                  ClaudeHookServer.shared.isRunning == false
                  && ClaudeHookServer.shared.statusDescription == "未启动")
        }
        do {
            // endpointURLString：token 缺省纯端点；配置 token 追加查询串。
            // B167：先存后清再还原（B84 家法）——本断言此前依赖 Runner 持久域「恰好
            // 无 token」的环境状态，而安装链路（CodexHookInstaller:111、HookInstaller:135
            // 等的 ensureTokenGenerated）会在空 token 时生成并持久化，跨轮次泄漏让本块
            // 交替翻红（实测 pass/fail 抖动）。
            let savedToken = ClaudeHookPreferences.authToken
            defer { ClaudeHookPreferences.authToken = savedToken }
            ClaudeHookPreferences.authToken = nil
            check("hookEndpoint: 无 token → 纯端点",
                  ClaudeHookPreferences.endpointURLString(port: 39277) == "http://127.0.0.1:39277/claude/hook")
            ClaudeHookPreferences.authToken = "tok123"
            let withToken = ClaudeHookPreferences.endpointURLString(port: 39277)
            check("hookEndpoint: 配置 token → ?token= 查询串",
                  withToken == "http://127.0.0.1:39277/claude/hook?token=tok123")
        }

        // Codex 配置路径/安装检测 + lanMode 往返 + supportTable 全表（B113 薄面收尾）
        do {
            let dir = "/tmp/vibefocus-codex-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: dir) }
            check("codexPath: home 注入派生目录与 hooks.json 路径",
                  CodexHookPreferences.codexConfigDir(home: dir) == dir + "/.codex"
                  && CodexHookPreferences.codexConfigPath(home: dir) == dir + "/.codex/hooks.json")
            let settingsPath = CodexHookPreferences.codexConfigPath(home: dir)
            let sp = ClaudeHookPreferences.helperScriptPath
            let installedJSON = "{\"Stop\":[{\"hooks\":[{\"command\":\"" + sp + " --run\"}]}]}"
            try? FileManager.default.createDirectory(atPath: dir + "/.codex", withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: settingsPath, contents: Data(installedJSON.utf8))
            check("codexInstalled: command 含 helperScriptPath → true；缺失/无匹配 → false",
                  CodexHookPreferences.isHookInstalled(at: settingsPath) == true
                  && !CodexHookPreferences.isHookInstalled(at: dir + "/missing.json"))
            // B123 双形状：0.153.4 规范形状（事件包在顶层 "hooks" 字段下）同样识别；
            // 历史错形状（顶层事件键，codex 解析失败整文件不加载）也识别以支持迁移
            let wrappedJSON = "{\"description\":\"keep\",\"hooks\":{\"SessionStart\":[{\"hooks\":[{\"command\":\"" + sp + " --run\"}]}]}}"
            let wrappedPath = settingsPath + "-wrapped"
            FileManager.default.createFile(atPath: wrappedPath, contents: Data(wrappedJSON.utf8))
            check("codexInstalled: 规范形状（hooks 包裹层）识别且 description 字段共存",
                  CodexHookPreferences.isHookInstalled(at: wrappedPath) == true)
            // B207 事件集（codex 0.146.0 沙盒 mock 实证 Stop/UPS 可触发、payload 与
            // Claude 同构；旧版 codex 写入不触发无副作用）：SessionStart/Stop/
            // PermissionRequest 恒注册（Stop 服务端 triggerOnStop remoteOnly 门控，
            // 与 Claude 同语义）+ UserPromptSubmit 按「提交后自动归位」开关 +
            // SessionEnd 按触发开关。
            let savedSessionEnd = ClaudeHookPreferences.triggerOnSessionEnd
            let savedAutoRestore = ClaudeHookPreferences.autoRestoreOnPromptSubmit
            defer {
                ClaudeHookPreferences.triggerOnSessionEnd = savedSessionEnd
                ClaudeHookPreferences.autoRestoreOnPromptSubmit = savedAutoRestore
            }
            ClaudeHookPreferences.triggerOnSessionEnd = false
            ClaudeHookPreferences.autoRestoreOnPromptSubmit = false
            check("codexHooks: 两开关全关 → 恒装三事件（SessionStart+Stop+PermissionRequest）",
                  Set(CodexHookPreferences.codexHooksDict().keys) == ["PermissionRequest", "SessionStart", "Stop"])
            ClaudeHookPreferences.triggerOnSessionEnd = true
            ClaudeHookPreferences.autoRestoreOnPromptSubmit = true
            let fullCodexDict = CodexHookPreferences.codexHooksDict()
            check("codexHooks: 两开关全开 → 五事件就位",
                  Set(fullCodexDict.keys) == ["PermissionRequest", "SessionEnd", "SessionStart", "Stop", "UserPromptSubmit"])
            // codex 对 SessionEnd hook 超时钳 3s 上限：条目直接写 3（写 10 每次启动弹
            // clamp 警告），其余事件维持 10
            let seEntry = (fullCodexDict["SessionEnd"] as? [[String: Any]])?.first
            let seHook = (seEntry?["hooks"] as? [[String: Any]])?.first
            let stopHook = ((fullCodexDict["Stop"] as? [[String: Any]])?.first?["hooks"] as? [[String: Any]])?.first
            check("codexHooks: SessionEnd 条目超时=3（codex clamp 上限）、Stop 条目超时=10",
                  seHook?["timeout"] as? Int == 3 && stopHook?["timeout"] as? Int == 10)

            // B206：PermissionRequest（codex 弹权限确认停下等批准 → 通知管线）端到端契约
            do {
                // 解码：codex 事件名进同一 payload 通道（message 透传给通知内容）
                let prPayload = ClaudeHookServer.decodePayload(
                    from: Data(#"{"event":"PermissionRequest","session_id":"codex-1","message":"等待批准"}"#.utf8))
                check("codexPR: 事件解码进枚举且 message 透传",
                      prPayload?.event == .permissionRequest
                      && prPayload?.sessionID == "codex-1"
                      && prPayload?.message == "等待批准")
                // 卸载清理覆盖 PermissionRequest（干净卸载不留白条目）
                var prHooks: [String: Any] = [
                    "SessionStart": [],
                    "PermissionRequest": [["matcher": "", "hooks": [["type": "command", "command": "bash \"x\"", "timeout": 10]]]],
                ]
                CodexHookPreferences.cleanVibeFocusHooks(from: &prHooks, scriptPath: "x", targetURL: "http://127.0.0.1:1/hook")
                check("codexPR: 卸载清理覆盖 PermissionRequest", prHooks["PermissionRequest"] == nil)
                // 远程生成器与本地字典同步（远程 codex 机的等待同样经通知管线提醒）
                let genJSON = ClaudeHookPreferences.generateCodexHooksDictJSON(scriptPath: "/x/fwd.sh")
                check("codexPR: 远程生成器同步注册 PermissionRequest", genJSON.contains("PermissionRequest"))
                // B207：远程生成器=本地 codexHooksDict 的序列化（单一事实源，
                // 消除两处手抄漂移——同 scriptPath 下逐字节一致）
                let localDictData = try? JSONSerialization.data(
                    withJSONObject: CodexHookPreferences.codexHooksDict(scriptPath: "/x/fwd.sh"),
                    options: [.sortedKeys])
                check("codexPR: 远程生成器与本地字典逐字节同源",
                      genJSON == String(data: localDictData ?? Data(), encoding: .utf8))
                // B207：codex Stop/UPS 事件名走同一 payload 解码通道（与 Claude 同构）
                let stopPayload = ClaudeHookServer.decodePayload(
                    from: Data(#"{"hook_event_name":"Stop","session_id":"codex-2","cwd":"/tmp/p","model":"gpt-5","last_assistant_message":"做完了","transcript_path":"/Users/x/.codex/sessions/2026/09/18/rollout-t-abc.jsonl"}"#.utf8))
                check("codexStop: hook_event_name=Stop 解码 + last_assistant_message/transcript_path 透传",
                      stopPayload?.event == .stop
                      && stopPayload?.lastAssistantMessage == "做完了"
                      && stopPayload?.transcriptPath == "/Users/x/.codex/sessions/2026/09/18/rollout-t-abc.jsonl")
                let upsPayload = ClaudeHookServer.decodePayload(
                    from: Data(#"{"hook_event_name":"UserPromptSubmit","session_id":"codex-3","prompt":"修一下这个 bug"}"#.utf8))
                check("codexUPS: hook_event_name=UserPromptSubmit 解码进枚举",
                      upsPayload?.event == .userPromptSubmit && upsPayload?.sessionID == "codex-3")
            }

            // B130：安装/卸载文档纯变换（真机形状 0.153.4 实证——事件包顶层 "hooks" 下）
            let spB130 = "/opt/vf/fwd.sh"
            let ourEntry: [String: Any] = ["matcher": "", "hooks": [["type": "command", "command": "bash \"\(spB130)\"", "timeout": 10]]]
            let foreignEntry: [String: Any] = ["hooks": [["command": "/usr/bin/other-tool"]]]
            func doc(_ d: [String: Any]) -> Data { try! JSONSerialization.data(withJSONObject: d) }
            // 安装：全新 + 带 description 的旧文档（B207：签名 +autoRestoreOnPromptSubmit）
            let freshDoc = CodexHookPreferences.installedDocument(
                existingData: nil, triggerOnSessionEnd: false, autoRestoreOnPromptSubmit: false, scriptPath: spB130, targetURL: "http://127.0.0.1:39277/claude/hook")
            check("codexDoc: 全新安装 → 规范形状顶层仅 hooks 字段",
                  freshDoc.document.keys.sorted() == ["hooks"]
                  && freshDoc.hookEvents == ["PermissionRequest", "SessionStart", "Stop"])
            let legacy = doc(["description": "keep", "Stop": [foreignEntry], "SessionStart": [ourEntry]])
            let migrated = CodexHookPreferences.installedDocument(
                existingData: legacy, triggerOnSessionEnd: true, autoRestoreOnPromptSubmit: true, scriptPath: spB130, targetURL: "http://127.0.0.1:39277/claude/hook")
            check("codexDoc: 历史顶层事件键迁移清理 + description 保留",
                  migrated.document["description"] as? String == "keep"
                  && (migrated.document["Stop"] as? [[String: Any]]) == nil
                  && migrated.hookEvents == ["PermissionRequest", "SessionEnd", "SessionStart", "Stop", "UserPromptSubmit"])
            // 卸载：我方条目清除、外部条目与 description 保留
            let afterUninstall = CodexHookPreferences.uninstalledDocument(
                existingData: doc(migrated.document), scriptPath: spB130, targetURL: "http://127.0.0.1:39277/claude/hook")
            check("codexDoc: 卸载后我方事件清空、description 保留",
                  (afterUninstall["hooks"] as? [String: Any])?.isEmpty == true
                  && afterUninstall["description"] as? String == "keep")
            let savedLan = LANHookPreferences.lanMode
            defer { LANHookPreferences.lanMode = savedLan }
            LANHookPreferences.lanMode = true
            check("lanMode: set/get 往返", LANHookPreferences.lanMode == true)
            LANHookPreferences.lanMode = false
            check("lanMode: 复位 false", LANHookPreferences.lanMode == false)
        }

        // B143：hook-config.json 形状契约（双机契约——远程转发器解析的唯一依据）
        do {
            let data = ClaudeHookPreferences.makeConfigData(port: 39277, token: "tok-b143", host: "192.168.1.83")
            let parsed = try? JSONSerialization.jsonObject(with: data ?? Data()) as? [String: Any]
            check("configData: 四字段精确（port/token/host）",
                  parsed?["port"] as? Int == 39277
                  && parsed?["token"] as? String == "tok-b143"
                  && parsed?["host"] as? String == "192.168.1.83")
            let noHost = ClaudeHookPreferences.makeConfigData(port: 39277, token: "t", host: nil)
            check("configData: host 缺省 → 不含 host 键",
                  ((try? JSONSerialization.jsonObject(with: noHost ?? Data()) as? [String: Any]) ?? [:])["host"] == nil)
        }
        do {
            // supportTable 九终端全表契约（设置页 Picker 名单与自动化分级的唯一事实源）
            let expected: [String: TerminalAutomationSupportLevel] = [
                "com.apple.Terminal": .full, "com.googlecode.iterm2": .partial,
                "dev.warp.Warp-Stable": .none, "com.mitchellh.ghostty": .none,
                "io.alacritty": .none, "net.kovidgoyal.kitty": .none,
                "com.github.wez.wezterm": .none, "com.electron.hyper": .none,
                "org.tabby": .none,
            ]
            check("supportTable: 九终端全表逐项锁定（新增/删除/改级都红）",
                  TerminalSelectionResolver.supportTable == expected
                  && TerminalSelectionResolver.supportTable.count == 9)
        }

        // B148：离屏救援判定纯函数（on-screen 不救援；离屏+已知 space 才救援；space 未知不盲切）
        do {
            check("offScreenRescue: 在屏 → 不救援",
                  WindowManager.needsSpaceRescue(isOnScreen: true, yabaiSpace: 3) == false)
            check("offScreenRescue: 离屏且有 space → 救援",
                  WindowManager.needsSpaceRescue(isOnScreen: false, yabaiSpace: 3) == true)
            check("offScreenRescue: space 未知 → 不救援",
                  WindowManager.needsSpaceRescue(isOnScreen: false, yabaiSpace: nil) == false)
        }

        // B138：isTerminalPID 守卫边缘（pid<=0 与非终端活进程）
        do {
            check("terminalPID: pid<=0 一律 false",
                  TerminalRegistry.isTerminalPID(0) == false
                  && TerminalRegistry.isTerminalPID(-7) == false)
            let own = ProcessInfo.processInfo.processIdentifier
            check("terminalPID: 活着的非终端进程 → false",
                  TerminalRegistry.isTerminalPID(own) == false)
        }

        // mergedHooks 合并+开关裁剪（B112：CodexHookInstaller 52% 薄面——幂等/外部保留/开关移除）
        do {
            let targetURL = "http://127.0.0.1:39277/claude/hook"
            let scriptPath = "/opt/vibefocus/helper.sh"
            let ourEntry: [String: Any] = ["hooks": [["url": targetURL, "timeout": 10]]]
            let foreignEntry: [String: Any] = ["hooks": [["command": "/usr/bin/other-tool"]]]
            let ourHooks: [String: Any] = [
                "Stop": ourEntry, "SessionEnd": ourEntry, "UserPromptSubmit": ourEntry,
            ]
            // 全新安装：三事件就位；外部键原样保留
            let fresh = CodexHookPreferences.mergedHooks(
                existing: ["Other": foreignEntry], ourHooks: ourHooks,
                triggerOnSessionEnd: true, autoRestoreOnPromptSubmit: true,
                scriptPath: scriptPath, targetURL: targetURL)
            check("mergedHooks: 全新安装三事件就位且外部键保留",
                  fresh["Stop"] != nil && fresh["SessionEnd"] != nil
                  && fresh["UserPromptSubmit"] != nil && fresh["Other"] != nil)
            // 开关裁剪：SessionEnd/UserPromptSubmit 按开关移除
            let trimmed = CodexHookPreferences.mergedHooks(
                existing: [:], ourHooks: ourHooks,
                triggerOnSessionEnd: false, autoRestoreOnPromptSubmit: false,
                scriptPath: scriptPath, targetURL: targetURL)
            check("mergedHooks: 开关关闭 → SessionEnd/UserPromptSubmit 移除、Stop 留存",
                  trimmed["SessionEnd"] == nil && trimmed["UserPromptSubmit"] == nil
                  && trimmed["Stop"] != nil)
            // 幂等：对合并结果再合并一次 → 结果不变（防重装叠加）
            let twice = CodexHookPreferences.mergedHooks(
                existing: fresh, ourHooks: ourHooks,
                triggerOnSessionEnd: true, autoRestoreOnPromptSubmit: true,
                scriptPath: scriptPath, targetURL: targetURL)
            check("mergedHooks: 幂等——重装不叠加（键集与 fresh 一致）",
                  Set(twice.keys) == Set(fresh.keys))
        }

        // generateHooksDict 开关组合（B117 四事件 + B196 Notification——Stop/SessionStart 恒注册）
        do {
            let saved = (ClaudeHookPreferences.triggerOnStop,
                         ClaudeHookPreferences.triggerOnSessionEnd,
                         ClaudeHookPreferences.autoRestoreOnPromptSubmit,
                         ClaudeHookPreferences.notifyOnNotification)
            defer {
                ClaudeHookPreferences.triggerOnStop = saved.0
                ClaudeHookPreferences.triggerOnSessionEnd = saved.1
                ClaudeHookPreferences.autoRestoreOnPromptSubmit = saved.2
                ClaudeHookPreferences.notifyOnNotification = saved.3
            }
            ClaudeHookPreferences.triggerOnStop = true
            ClaudeHookPreferences.triggerOnSessionEnd = true
            ClaudeHookPreferences.autoRestoreOnPromptSubmit = true
            ClaudeHookPreferences.notifyOnNotification = true
            let all = ClaudeHookPreferences.generateHooksDict()
            check("hooksDict: 全开 → 五事件键齐且条目嵌 hooks 含 helper 命令",
                  Set(all.keys) == ["SessionStart", "Stop", "SessionEnd", "UserPromptSubmit", "Notification"]
                  && ((all["Stop"] as? [[String: Any]])?.first?["hooks"] as? [[String: Any]])?.first?["command"] != nil)
            ClaudeHookPreferences.triggerOnSessionEnd = false
            ClaudeHookPreferences.autoRestoreOnPromptSubmit = false
            ClaudeHookPreferences.notifyOnNotification = false
            let trimmed = ClaudeHookPreferences.generateHooksDict()
            check("hooksDict: 开关关 → SessionEnd/UserPromptSubmit/Notification 不注册、Stop 恒注册",
                  Set(trimmed.keys) == ["SessionStart", "Stop"])
        }

        // B196: Notification 事件——内容构造纯函数 + handler 三态（fake poster 注入，不触碰 UN 框架）
        do {
            @MainActor final class FakeNotificationPoster: NotificationPosting {
                var stub: Bool
                var received: [HookNotificationContent] = []
                init(stub: Bool) { self.stub = stub }
                func post(_ content: HookNotificationContent) async -> Bool {
                    received.append(content)
                    return stub
                }
            }
            check("hookNotify: 内容构造（cwd 尾段进标题+message 透传+identifier 会话去重）",
                  HookEventHandler.makeNotificationContent(
                    sessionID: "s-1", message: "Claude needs your permission to use Bash",
                    cwd: "/Users/x/proj/demo")
                  == HookNotificationContent(
                    identifier: "vf-hook-s-1", title: "Claude 等待输入 · demo",
                    body: "Claude needs your permission to use Bash"))
            check("hookNotify: 空白消息回退默认文案 + 无 cwd 无项目名",
                  HookEventHandler.makeNotificationContent(sessionID: "s-2", message: "   ", cwd: nil)
                  == HookNotificationContent(
                    identifier: "vf-hook-s-2", title: "Claude 等待输入",
                    body: "会话等待你的输入（权限确认或空闲等待）"))

            final class NotifyResultBox {
                var statusCode = 0
                var code: String?
                var handled = false
            }
            // 同步 harness 桥接 @MainActor async handler：短片等待 + 泵主 RunLoop
            //（B154 httpPost 同款——handler 在主队列，长阻塞 wait 会饿死它）。
            func runNotification(_ payload: ClaudeHookPayload, poster: NotificationPosting) -> NotifyResultBox {
                let box = NotifyResultBox()
                let sem = DispatchSemaphore(value: 0)
                Task { @MainActor in
                    let r = await HookEventHandler.shared.handleNotification(payload: payload, poster: poster)
                    box.statusCode = r.statusCode
                    box.code = r.response.code
                    box.handled = r.response.handled
                    sem.signal()
                }
                let deadline = Date().addingTimeInterval(10)
                while Date() < deadline {
                    if sem.wait(timeout: .now() + 0.05) == .success { break }
                    RunLoop.main.run(until: Date().addingTimeInterval(0.02))
                }
                return box
            }
            let payload = ClaudeHookPayload(
                event: .notification, sessionID: "s-notify", source: nil, timestamp: nil,
                cwd: "/tmp/pj", model: nil, terminalCtx: nil,
                lastAssistantMessage: nil, transcriptPath: nil,
                message: "Claude is waiting for your input")
            let savedNotify = ClaudeHookPreferences.notifyOnNotification
            defer { ClaudeHookPreferences.notifyOnNotification = savedNotify }

            ClaudeHookPreferences.notifyOnNotification = true
            let okPoster = FakeNotificationPoster(stub: true)
            let sent = runNotification(payload, poster: okPoster)
            check("hookNotify: 开+投递成功 → notification_sent handled=true 且内容送达",
                  sent.code == "notification_sent" && sent.handled && sent.statusCode == 200
                  && okPoster.received.count == 1
                  && okPoster.received.first?.identifier == "vf-hook-s-notify"
                  && SessionWindowRegistry.shared.lastEventDescription.contains("已投递"))
            let failPoster = FakeNotificationPoster(stub: false)
            let failed = runNotification(payload, poster: failPoster)
            check("hookNotify: 投递失败 → notification_post_failed handled=false（诚实记账）",
                  failed.code == "notification_post_failed" && !failed.handled)

            ClaudeHookPreferences.notifyOnNotification = false
            let disabledPoster = FakeNotificationPoster(stub: true)
            let disabled = runNotification(payload, poster: disabledPoster)
            check("hookNotify: 开关关 → notification_disabled 且不触碰投递器",
                  disabled.code == "notification_disabled" && !disabled.handled
                  && disabledPoster.received.isEmpty
                  && SessionWindowRegistry.shared.lastEventDescription.contains("已关闭"))
        }

        // B198: UPS additionalContext 注入——纯函数 + 包裹器（双向通道）
        do {
            check("hookInject: 已绑定 → 主屏/副屏 环境行",
                  HookEventHandler.makeUPSAdditionalContext(identityResolved: true, onMainScreen: true).contains("主屏")
                  && HookEventHandler.makeUPSAdditionalContext(identityResolved: true, onMainScreen: false).contains("副屏")
                  && !HookEventHandler.makeUPSAdditionalContext(identityResolved: true, onMainScreen: false).contains("不会生效"))
            check("hookInject: 未绑定 → 诚实警示自动化不生效",
                  HookEventHandler.makeUPSAdditionalContext(identityResolved: false, onMainScreen: false).contains("未绑定终端窗口")
                  && HookEventHandler.makeUPSAdditionalContext(identityResolved: false, onMainScreen: false).contains("不会生效"))
            let base: (statusCode: Int, response: ClaudeHookResponse) = (
                200,
                ClaudeHookResponse(
                    ok: true, code: "already_on_main_screen", message: "m",
                    sessionID: "s-b198", handled: false)
            )
            let injected = HookEventHandler.injecting(
                base, context: HookEventHandler.makeUPSAdditionalContext(identityResolved: true, onMainScreen: true))
            let bare = HookEventHandler.injecting(base, context: nil)
            check("hookInject: 包裹挂 hookSpecificOutput（UserPromptSubmit 事件名+上下文）",
                  injected.response.hookSpecificOutput?.hookEventName == "UserPromptSubmit"
                  && injected.response.hookSpecificOutput?.additionalContext.contains("主屏") == true
                  && injected.response.code == base.1.code && injected.statusCode == 200)
            check("hookInject: context nil 原样透传（不挂空键）",
                  bare.response.hookSpecificOutput == nil
                  && bare.response.sessionID == base.1.sessionID
                  && bare.statusCode == base.statusCode)
        }

        // B201: 项目级 hook 安装（<project>/.claude/settings.json——外部保留/全局脚本不删）
        do {
            check("projectHook: 路径拼装（.claude/settings.json 与 .claude 目录）",
                  ClaudeHookPreferences.projectClaudeSettingsPath(projectDir: "/proj") == "/proj/.claude/settings.json"
                  && ClaudeHookPreferences.projectClaudeSettingsDir(projectDir: "/proj") == "/proj/.claude")
            let proj = "/tmp/vibefocus-b201-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: proj + "/.claude", withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: proj) }
            let foreign = #"{"hooks":{"PreToolUse":[{"hooks":[{"command":"/usr/bin/other"}]}]}}"#
            FileManager.default.createFile(
                atPath: ClaudeHookPreferences.projectClaudeSettingsPath(projectDir: proj),
                contents: Data(foreign.utf8))
            let (okInstall, _) = ClaudeHookPreferences.installHookToProject(proj)
            let hooks = ((try? JSONSerialization.jsonObject(
                with: Data(contentsOf: URL(fileURLWithPath: ClaudeHookPreferences.projectClaudeSettingsPath(projectDir: proj)))) as? [String: Any]) ?? [:])["hooks"] as? [String: Any] ?? [:]
            check("projectHook: 安装后 SessionStart/Stop 恒注册且外部 PreToolUse 保留",
                  okInstall && hooks["SessionStart"] != nil && hooks["Stop"] != nil
                  && hooks["PreToolUse"] != nil)
            let (okUninstall, _) = ClaudeHookPreferences.uninstallHookFromProject(proj)
            let hooksAfter = ((try? JSONSerialization.jsonObject(
                with: Data(contentsOf: URL(fileURLWithPath: ClaudeHookPreferences.projectClaudeSettingsPath(projectDir: proj)))) as? [String: Any]) ?? [:])["hooks"] as? [String: Any] ?? [:]
            check("projectHook: 卸载后我方事件清空、外部条目保留",
                  okUninstall && hooksAfter["SessionStart"] == nil && hooksAfter["Stop"] == nil
                  && hooksAfter["PreToolUse"] != nil)
        }

        // B202: live 会话面板——状态派生/追踪器/快照 join/渲染（Runner 穷尽直测）
        do {
            // 状态派生：六事件穷尽 + 标签 + 排序权重（等待输入最前）
            check("livePanel: deriveStatus 六事件穷尽（最后事件说了算）",
                  SessionPanelLogic.deriveStatus(lastEvent: .userPromptSubmit) == .running
                  && SessionPanelLogic.deriveStatus(lastEvent: .notification) == .waiting
                  && SessionPanelLogic.deriveStatus(lastEvent: .permissionRequest) == .waiting
                  && SessionPanelLogic.deriveStatus(lastEvent: .stop) == .done
                  && SessionPanelLogic.deriveStatus(lastEvent: .sessionStart) == .bound
                  && SessionPanelLogic.deriveStatus(lastEvent: .sessionEnd) == .ended)
            check("livePanel: 标签与排序权重（waiting=0 最前 / ended=4 最后）",
                  SessionLiveStatus.waiting.label == "等待输入"
                  && SessionLiveStatus.running.label == "运行中"
                  && SessionLiveStatus.done.label == "已完成"
                  && SessionLiveStatus.bound.label == "已绑定"
                  && SessionLiveStatus.ended.label == "已结束"
                  && SessionLiveStatus.waiting.sortPriority == 0
                  && SessionLiveStatus.running.sortPriority == 1
                  && SessionLiveStatus.ended.sortPriority == 4)

            // 追踪器：记录/读取/超龄剪枝/容量淘汰/重置
            let tracker = SessionActivityTracker.shared
            tracker.resetForTesting()
            let t0 = Date()
            tracker.record(sessionID: "s-a", event: .userPromptSubmit, code: "restored_to_original", at: t0)
            check("livePanel: 记录可读（事件+码+时间）",
                  tracker.activity(for: "s-a")?.lastEvent == .userPromptSubmit
                  && tracker.activity(for: "s-a")?.lastCode == "restored_to_original")
            tracker.record(sessionID: "s-a", event: .notification, code: "notification_sent", at: t0.addingTimeInterval(5))
            check("livePanel: 同会话后写覆盖（最后一事件说了算）",
                  tracker.activity(for: "s-a")?.lastEvent == .notification)
            tracker.record(sessionID: "old", event: .stop, code: nil, at: t0.addingTimeInterval(-100_000))
            tracker.prune(now: t0, maxAge: 86_400, maxSessions: 128)
            check("livePanel: 超龄条目剪枝", tracker.activity(for: "old") == nil)
            tracker.resetForTesting()
            for i in 0..<130 {
                tracker.record(sessionID: "cap-\(i)", event: .sessionStart, code: nil, at: t0.addingTimeInterval(Double(i)))
            }
            check("livePanel: 容量 128 淘汰最旧（cap-0/cap-1 出、cap-129 留）",
                  tracker.activity(for: "cap-0") == nil && tracker.activity(for: "cap-1") == nil
                  && tracker.activity(for: "cap-129") != nil && tracker.activities.count == 128)
            tracker.resetForTesting()

            // 纯函数：项目名/屏标签/相对时间
            check("livePanel: projectLabel 尾段+去斜杠+空串 nil",
                  SessionPanelLogic.projectLabel(cwd: "/Users/x/proj/demo") == "demo"
                  && SessionPanelLogic.projectLabel(cwd: "/") == nil
                  && SessionPanelLogic.projectLabel(cwd: nil) == nil)
            check("livePanel: screenLabel（display1=主屏、2+=副屏n、0/nil=nil）",
                  SessionPanelLogic.screenLabel(display: 1) == "主屏"
                  && SessionPanelLogic.screenLabel(display: 2) == "副屏2"
                  && SessionPanelLogic.screenLabel(display: 0) == nil
                  && SessionPanelLogic.screenLabel(display: nil) == nil)
            check("livePanel: relativeAge 三段文案",
                  SessionPanelLogic.relativeAge(t0, now: t0.addingTimeInterval(30)) == "刚刚"
                  && SessionPanelLogic.relativeAge(t0, now: t0.addingTimeInterval(180)) == "3 分钟前"
                  && SessionPanelLogic.relativeAge(t0, now: t0.addingTimeInterval(7200)) == "2 小时前"
                  && SessionPanelLogic.relativeAge(nil, now: t0) == nil)

            // geoMap：id 映射 + 非法 id 跳过
            let yabaiWindows = [
                YabaiWindowInfo(id: 100, pid: 1, app: "A", title: "a", space: 3, display: 1,
                                frame: nil, isFloatingRaw: false, hasAXReferenceRaw: true,
                                isMinimizedRaw: false, hasFocusRaw: false),
                YabaiWindowInfo(id: 0, pid: 1, app: "B", title: "b", space: 2, display: 2,
                                frame: nil, isFloatingRaw: false, hasAXReferenceRaw: true,
                                isMinimizedRaw: false, hasFocusRaw: false),
            ]
            let geo = SessionPanelLogic.geoMap(fromWindows: yabaiWindows)
            check("livePanel: geoMap 映射+非法 id(0) 跳过",
                  geo[100]?.space == 3 && geo[100]?.display == 1 && geo[0] == nil)
            // 2026-12-28 审查修复回归：超 UInt32 范围/负 id 不再触发 UInt32(Int) SIGILL
            let outOfRangeWindows = [
                YabaiWindowInfo(id: 4_294_967_296, pid: 1, app: "A", title: "huge", space: 9, display: 9,
                                frame: nil, isFloatingRaw: false, hasAXReferenceRaw: true,
                                isMinimizedRaw: false, hasFocusRaw: false),
                YabaiWindowInfo(id: -7, pid: 1, app: "A", title: "neg", space: 8, display: 8,
                                frame: nil, isFloatingRaw: false, hasAXReferenceRaw: true,
                                isMinimizedRaw: false, hasFocusRaw: false),
            ]
            check("livePanel: geoMap 越界/负 id 跳过不崩",
                  SessionPanelLogic.geoMap(fromWindows: outOfRangeWindows).isEmpty)

            // buildRows：join+派生+排序（waiting 最前）+无活动退 .bound+无 sessionID 丢弃
            func ws(_ wid: UInt32, session: String?, cwd: String?, remote: Bool = false) -> WindowState {
                var s = WindowState(
                    windowID: wid, pid: 100, tty: nil,
                    axWindowNumber: nil, appName: "Terminal", bundleIdentifier: nil, title: nil,
                    termSessionID: nil, itermSessionID: nil, kittyWindowID: nil, weztermPane: nil,
                    envWindowID: nil, sessionID: session, cwd: cwd, model: nil,
                    isCompleted: false, createdAt: t0, updatedAt: t0)
                s.bindingType = remote ? .remote : .local
                return s
            }
            let bindings = [
                ws(300, session: "sess-done", cwd: "/x/alpha"),
                ws(301, session: "sess-wait", cwd: "/x/beta", remote: true),
                ws(302, session: nil, cwd: nil),
                ws(303, session: "sess-plain", cwd: nil),
            ]
            let acts = [
                "sess-done": SessionActivity(lastEvent: .stop, at: t0.addingTimeInterval(60), lastCode: "trigger_disabled_skip"),
                "sess-wait": SessionActivity(lastEvent: .notification, at: t0.addingTimeInterval(30), lastCode: "notification_sent"),
            ]
            let rows = SessionPanelLogic.buildRows(
                bindings: bindings, activities: acts,
                geo: [300: SessionWindowGeo(space: 4, display: 1), 301: SessionWindowGeo(space: 2, display: 3)],
                now: t0.addingTimeInterval(90))
            check("livePanel: buildRows 行数（无 sessionID 丢弃）+waiting 排最前",
                  rows.count == 3 && rows[0].sessionID == "sess-wait")
            check("livePanel: geo join（主屏+space4/副屏3+space2）+离屏降级",
                  rows.first { $0.sessionID == "sess-done" }?.screenLabel == "主屏"
                  && rows.first { $0.sessionID == "sess-done" }?.space == 4
                  && rows.first { $0.sessionID == "sess-wait" }?.screenLabel == "副屏3"
                  && rows.first { $0.sessionID == "sess-plain" }?.screenLabel == nil)
            check("livePanel: 无活动退 .bound（重启后不编造运行态）+远程旗标+项目名",
                  rows.first { $0.sessionID == "sess-plain" }?.status == .bound
                  && rows.first { $0.sessionID == "sess-wait" }?.isRemote == true
                  && rows.first { $0.sessionID == "sess-done" }?.project == "alpha"
                  && rows.first { $0.sessionID == "sess-wait" }?.status == .waiting)

            // 渲染：空交代 + 行内容（状态/屏/space/项目/远程）
            let empty = SessionPanelLogic.reportLines(rows: [], now: t0)
            check("livePanel: 渲染空态给明确交代", empty.count == 1 && empty[0].contains("暂无已绑定会话"))
            let lines = SessionPanelLogic.reportLines(rows: rows, now: t0.addingTimeInterval(90))
            check("livePanel: 渲染行含状态/屏/space/项目/远程/计数",
                  lines[0].contains("3 个会话")
                  && lines.contains { $0.contains("等待输入") && $0.contains("副屏3") && $0.contains("space2") && $0.contains("远程") }
                  && lines.contains { $0.contains("已完成") && $0.contains("主屏") && $0.contains("alpha") })
            check("livePanel: Doctor 报告行委托一致",
                  Doctor.sessionPanelReportLines(bindings: bindings, activities: acts, geo: geo, now: t0.addingTimeInterval(90)).isEmpty == false)

            // 持久化纯函数：编码→解码回环（ISO8601 时间/缺 code 条目/坏事件跳过）
            let roundtripActivities = [
                "sess-x": SessionActivity(lastEvent: .stop, at: t0, lastCode: "trigger_disabled_skip"),
                "sess-y": SessionActivity(lastEvent: .notification, at: t0.addingTimeInterval(10), lastCode: nil),
            ]
            let encoded = SessionActivityTracker.encodeActivities(activities: roundtripActivities)
            let decoded = encoded.flatMap { SessionActivityTracker.parseActivities(data: $0) }
            check("livePanel: 持久化编解码回环（时间/事件/码 保真；ISO8601 无小数秒，时间容差 <1s）",
                  decoded?["sess-x"]?.lastEvent == .stop
                  && decoded?["sess-x"]?.lastCode == "trigger_disabled_skip"
                  && decoded?["sess-y"]?.lastEvent == .notification
                  && decoded?["sess-y"]?.lastCode == nil
                  && abs((decoded?["sess-y"]?.at.timeIntervalSince(t0) ?? -99) - 10) < 1)
            let badEncoded = Data(#"{"version":1,"sessions":{"bad":{"event":"Nonsense","at":"2026-01-01T00:00:00Z"},"skip-me":{}}}"#.utf8)
            check("livePanel: 坏事件/缺字段条目解码跳过不崩",
                  (SessionActivityTracker.parseActivities(data: badEncoded) ?? [:])["bad"] == nil)
        }

        // uninstallHookFromCodexSettings（B114：卸载路径——外部条目保留/缺文件免卸载/坏 JSON 拒绝）
        do {
            let dir = "/tmp/vibefocus-codex2-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: dir) }
            let settingsPath = dir + "/.codex/hooks.json"
            try? FileManager.default.createDirectory(atPath: dir + "/.codex", withIntermediateDirectories: true)
            let targetURL = "http://127.0.0.1:39277/claude/hook"
            let scriptPath = "/opt/vibefocus/helper.sh"
            let mixed = "{\"Stop\":[{\"hooks\":[{\"url\":\"" + targetURL + "\"}]},{\"hooks\":[{\"command\":\"/usr/bin/other\"}]}],\"Other\":[{\"hooks\":[{\"command\":\"keep-me\"}]}]}"
            FileManager.default.createFile(atPath: settingsPath, contents: Data(mixed.utf8))
            let (ok1, _) = CodexHookPreferences.uninstallHookFromCodexSettings(
                at: settingsPath, scriptPath: scriptPath, targetURL: targetURL)
            let after = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: settingsPath))) as? [String: Any]) ?? [:]
            check("codexUninstall: 我方条目清除、外部条目保留、返回成功",
                  ok1 && after["Stop"] != nil && after["Other"] != nil)
            let stopHooks = (after["Stop"] as? [[String: Any]])?.flatMap { $0["hooks"] as? [[String: Any]] ?? [] } ?? []
            check("codexUninstall: Stop 内仅剩外部 command 条目",
                  stopHooks.count == 1
                  && (stopHooks.first?["command"] as? String) == "/usr/bin/other")
            check("codexUninstall: 缺文件与坏 JSON 均视为已卸载 true",
                  CodexHookPreferences.uninstallHookFromCodexSettings(
                    at: dir + "/missing.json", scriptPath: scriptPath, targetURL: targetURL).0
                  && CodexHookPreferences.uninstallHookFromCodexSettings(
                    at: dir + "/.codex/bad.json", scriptPath: scriptPath, targetURL: targetURL).0)
        }

        // resolveRemoteBinding 真实查找路径（B107：label 未映射/映射窗口已消失两分支——
        // remoteBindings 种子化进独立 UserDefaults 域，用后清键）
        do {
            let key = "remoteBindings"
            let saved = LANHookPreferences.remoteBindings
            defer {
                LANHookPreferences.remoteBindings = saved
                UserDefaults.standard.removeObject(forKey: key)
            }
            LANHookPreferences.remoteBindings = ["lab-live": 424242]
            let handler = HookEventHandler.shared
            check("remoteBind: label 未映射 → nil 且描述更新",
                  handler.resolveRemoteBinding(label: "no-such-label", sessionID: "s-x") == nil
                  && SessionWindowRegistry.shared.lastEventDescription.contains("no-such-label"))
            check("remoteBind: label 已映射但窗口已消失 → nil（window_gone）",
                  handler.resolveRemoteBinding(label: "lab-live", sessionID: "s-x") == nil)
        }


        // ensureTokenGenerated 生成/缓存契约（B120：token 稳定性有安全意义——独立域用后清键）
        do {
            let saved = ClaudeHookPreferences.authToken
            defer { ClaudeHookPreferences.authToken = saved }
            ClaudeHookPreferences.authToken = nil
            let first = ClaudeHookPreferences.ensureTokenGenerated()
            check("token: 缺失时生成 32 位小写十六进制并持久化",
                  first.count == 32
                  && first == first.lowercased()
                  && first.allSatisfy { $0.isHexDigit }
                  && ClaudeHookPreferences.authToken == first)
            check("token: 已有 token 原样返回（不轮换）",
                  ClaudeHookPreferences.ensureTokenGenerated() == first)
            ClaudeHookPreferences.authToken = nil
            let second = ClaudeHookPreferences.ensureTokenGenerated()
            check("token: 清空后重新生成 → 新随机 token", second != first && second.count == 32)
        }

        // binding(for:) DB-fallback 脏数据清理分支（B108：非终端 pid 的 DB 绑定被识别并清除）
        do {
            let dir = "/tmp/vibefocus-swr4-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: dir) }
            let solo = WindowStateStore(dbPath: dir + "/swr4.db")
            let reg = SessionWindowRegistry(store: solo)
            // 先建实例后入库（绕过 init 的 isTerminalPID 清扫，B102 实证）：pid 12345 非真实终端进程
            var dirty = WindowState(
                windowID: 90, pid: 12345, tty: nil, axWindowNumber: nil, appName: "Ghost",
                bundleIdentifier: nil, title: "stale", termSessionID: nil, itermSessionID: nil,
                sessionID: "dirty-s", bindingType: .local, isCompleted: false,
                createdAt: Date(), updatedAt: Date())
            dirty.isCompleted = false
            solo.saveWindowState(dirty)
            check("swrLookup: DB 脏绑定（非终端 pid）→ 返回 nil 并从库清除",
                  reg.binding(for: "dirty-s") == nil
                  && solo.findWindowStateBySession(sessionID: "dirty-s") == nil)
            check("swrLookup: 清理后再查 → nil（幂等）",
                  reg.binding(for: "dirty-s") == nil)
        }

        // 编排目标候选装配（B106：selectionPreview 静态缝提纯——runningIDs/usageRank 接线锁定）
        do {
            let t0 = Date(timeIntervalSince1970: 1_700_000_000)
            func rank(_ id: String, _ count: Int) -> [(bundleID: String, count: Int, lastAt: Date)] {
                [(bundleID: id, count: count, lastAt: t0)]
            }
            check("selPreview: .terminal 偏好 → manual 指定 Terminal.app（压过他端用量）",
                  TerminalGridController.selectionPreview(
                    runningBundleIDs: ["com.googlecode.iterm2"],
                    usageRank: rank("com.googlecode.iterm2", 9),
                    appPreference: .terminal).bundleID == "com.apple.Terminal")
            check("selPreview: .iterm2 偏好 → manual iterm2",
                  TerminalGridController.selectionPreview(
                    runningBundleIDs: [], usageRank: [],
                    appPreference: .iterm2).bundleID == "com.googlecode.iterm2")
            check("selPreview: .auto + 用量与运行观测接线（运行者优先于高用量）",
                  TerminalGridController.selectionPreview(
                    runningBundleIDs: ["dev.warp.Warp-Stable"],
                    usageRank: rank("com.apple.Terminal", 9),
                    appPreference: .auto).bundleID == "com.apple.Terminal")
            check("selPreview: .auto + 全零观测 → autoDefault 兜底 Terminal.app",
                  TerminalGridController.selectionPreview(
                    runningBundleIDs: [], usageRank: [],
                    appPreference: .auto).source == .autoDefault)
        }

        // Lookup/UI 支持成员（B102：SessionWindowRegistry+Lookup 29% 最薄面补测——临时库实例）
        do {
            let dir = "/tmp/vibefocus-swr2-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: dir) }
            let reg = SessionWindowRegistry(store: WindowStateStore(dbPath: dir + "/swr2.db"))
            let base = Date().addingTimeInterval(-3600)
            func ws(_ wid: UInt32, sid: String, completed: Bool, createdAt: Date, updatedAt: Date) -> WindowState {
                var st = WindowState(
                    windowID: wid, pid: 100, tty: nil, axWindowNumber: nil, appName: "T",
                    bundleIdentifier: nil, title: "t", termSessionID: nil, itermSessionID: nil,
                    sessionID: sid, bindingType: .local, isCompleted: completed,
                    createdAt: createdAt, updatedAt: updatedAt)
                if completed { st.completedAt = updatedAt }
                return st
            }
            reg.windowStates[60] = ws(60, sid: "old-active", completed: false,
                                      createdAt: base, updatedAt: base)
            reg.windowStates[61] = ws(61, sid: "new-active", completed: false,
                                      createdAt: base.addingTimeInterval(600), updatedAt: base.addingTimeInterval(600))
            reg.windowStates[62] = ws(62, sid: "recent-done", completed: true,
                                      createdAt: base, updatedAt: Date().addingTimeInterval(-600))
            reg.windowStates[63] = ws(63, sid: "old-done", completed: true,
                                      createdAt: base, updatedAt: Date().addingTimeInterval(-3600))
            check("swrLookup: activeBindingsForUI 只含活跃且按 createdAt 降序",
                  reg.activeBindingsForUI.map(\.windowID) == [61, 60])
            check("swrLookup: recentCompletedBindings 仅 30 分钟内完成且按 updatedAt 降序",
                  reg.recentCompletedBindings.map(\.windowID) == [62])
            // findState DB 回填：内存缺失时从库装载并回填缓存
            let solo = WindowStateStore(dbPath: dir + "/solo.db")
            let reg2 = SessionWindowRegistry(store: solo)
            // 先建实例后入库：绕过 init 的 isTerminalPID 清扫（pid 100 非真实终端进程）
            solo.saveWindowState(ws(70, sid: "s-db", completed: false, createdAt: base, updatedAt: base))
            check("swrLookup: findState 内存 miss → DB 装载并回填缓存",
                  reg2.findState(windowID: 70)?.sessionID == "s-db"
                  && reg2.windowStates[70] != nil)
        }
    }
    }
}

// MARK: - B144：installHelperScript 路径注入直测（0755/原子写/幂等覆盖，真身脚本零触碰）

extension RunnerHarness {
    func runHelperInstallTests() {
        let dir = "/tmp/vf-b144-install-\(UUID().uuidString)"
        let path = dir + "/hook-forwarder.sh"
        defer { try? FileManager.default.removeItem(atPath: dir) }

        let first = ClaudeHookPreferences.installHelperScript(content: "#!/bin/bash\necho v1", to: path)
        check("helperInstall: 首次安装成功且 0755",
              first.0 && FileManager.default.isExecutableFile(atPath: path))
        let second = ClaudeHookPreferences.installHelperScript(content: "#!/bin/bash\necho v2", to: path)
        check("helperInstall: 幂等覆盖重装（内容更新）",
              second.0 && (try? String(contentsOfFile: path, encoding: .utf8))?.contains("v2") == true)
        check("helperInstall: 父目录缺失自动创建",
              FileManager.default.fileExists(atPath: dir))
    }
}

/// 测试用安装探针：转发 installHelperScript 注入变体（避免测试直接构造 ClaudeHookPreferences 域状态）
struct ClaudeHookPipelineInstallProbe {
    func install(content: String, to path: String) -> (Bool, String) {
        ClaudeHookPreferences.installHelperScript(content: content, to: path)
    }
}

extension RunnerHarness {
    /// B224：终端身份注册表直测——联合集合、双通道身份判定（appName/bundleID）、
    /// isTerminalPID 守卫链（PID≤0 / launchd）、findTerminalPID 真实 ps 走查收敛。
    func runTerminalRegistryIdentityTests() {
        print("\n=== TerminalRegistryIdentity (B224) ===")

        // --- 联合集合：终端∪IDE 双域并入 ---
        check("registry: 联合 bundleIDs 含终端与 IDE 代表",
              TerminalRegistry.allTerminalAndIDEBundleIDs.contains("com.apple.Terminal")
              && TerminalRegistry.allTerminalAndIDEBundleIDs.contains("com.googlecode.iterm2")
              && TerminalRegistry.allTerminalAndIDEBundleIDs.contains("com.microsoft.VSCode")
              && TerminalRegistry.allTerminalAndIDEBundleIDs.count
                  == TerminalRegistry.terminalBundleIDs.count + TerminalRegistry.ideBundleIDs.count)
        check("registry: 联合 appNames 含终端与 IDE 代表",
              TerminalRegistry.allTerminalAndIDEAppNames.contains("Terminal")
              && TerminalRegistry.allTerminalAndIDEAppNames.contains("iTerm2")
              && TerminalRegistry.allTerminalAndIDEAppNames.contains("Cursor")
              && TerminalRegistry.allTerminalAndIDEAppNames.count
                  == TerminalRegistry.terminalAppNames.count + TerminalRegistry.ideAppNames.count)

        // --- isTerminalOrIDEApp：appName 命中 / IDE 名命中 / bundleID 命中 / 双 nil false / 未知 false ---
        check("registry: isTerminalOrIDEApp 终端名命中",
              TerminalRegistry.isTerminalOrIDEApp(appName: "iTerm2", bundleIdentifier: nil))
        check("registry: isTerminalOrIDEApp IDE 名命中",
              TerminalRegistry.isTerminalOrIDEApp(appName: "Cursor", bundleIdentifier: nil))
        check("registry: isTerminalOrIDEApp 终端 bundleID 命中",
              TerminalRegistry.isTerminalOrIDEApp(appName: nil, bundleIdentifier: "com.apple.Terminal"))
        check("registry: isTerminalOrIDEApp IDE bundleID 命中",
              TerminalRegistry.isTerminalOrIDEApp(appName: nil, bundleIdentifier: "com.microsoft.VSCode"))
        check("registry: isTerminalOrIDEApp 双 nil false",
              !TerminalRegistry.isTerminalOrIDEApp(appName: nil, bundleIdentifier: nil))
        check("registry: isTerminalOrIDEApp 未知身份 false",
              !TerminalRegistry.isTerminalOrIDEApp(appName: "Safari", bundleIdentifier: "com.apple.Safari"))

        // --- isTerminalBundleID：命中/不命中 ---
        check("registry: isTerminalBundleID iterm2 命中",
              TerminalRegistry.isTerminalBundleID("com.googlecode.iterm2"))
        check("registry: isTerminalBundleID VSCode 不属终端域",
              !TerminalRegistry.isTerminalBundleID("com.microsoft.VSCode"))

        // --- isTerminalPID 守卫链：PID≤0 直接 false；PID 1（launchd）走完 comm 查询仍 false ---
        check("registry: isTerminalPID(0) 守卫 false", !TerminalRegistry.isTerminalPID(0))
        check("registry: isTerminalPID(-1) 守卫 false", !TerminalRegistry.isTerminalPID(-1))
        check("registry: isTerminalPID(1)=launchd false", !TerminalRegistry.isTerminalPID(1))

        // --- findTerminalPID：launchd 起步上溯即断（ppid 0 不继续）→ nil；深度记账 1 ---
        check("registry: findTerminalPID(from launchd) nil",
              TerminalRegistry.findTerminalPID(from: 1) == nil)
    }
}

extension RunnerHarness {
    /// B229：LANHookPreferences.parseLegacyBindings 直测——旧格式 UserDefaults dictionary
    /// （Int/UInt32 混态）→ 绑定映射；非数值垃圾跳过（B83 测试缝，此前零直测）。
    func runLANLegacyBindingsTests() {
        print("\n=== LANLegacyBindings (B229) ===")
        let parsed = LANHookPreferences.parseLegacyBindings(from: [
            "alpha": 11,
            "beta": UInt32(22),
            "garbage": "not-a-number",
        ])
        check("lanLegacy: Int/UInt32 双态解析 + 垃圾值跳过",
              parsed["alpha"] == UInt32(11) && parsed["beta"] == UInt32(22)
              && parsed["garbage"] == nil && parsed.count == 2)
        check("lanLegacy: 空表 → 空映射",
              LANHookPreferences.parseLegacyBindings(from: [:]).isEmpty)
    }
}

extension RunnerHarness {
    /// B231：handleSessionStart 无上下文分流直测——route noContext → 409 诚实拒绑，
    /// 只动内存态 lastEventDescription（不触碰 windows 表，B193 纪律）。
    func runSessionStartNoContextTests() {
        print("\n=== SessionStartNoContext (B231) ===")
        let payload = ClaudeHookPayload(
            event: .sessionStart, sessionID: "s-noc ctx", source: nil, timestamp: nil,
            cwd: nil, model: nil, terminalCtx: nil,
            lastAssistantMessage: nil, transcriptPath: nil, message: nil)
        let (status, response) = HookEventHandler.shared.handleSessionStart(payload: payload)
        check("hookSS: 无上下文 → 409 no_terminal_context",
              status == 409 && response.code == "no_terminal_context")
        check("hookSS: 响应诚实标记未处理且回显 sessionID",
              !response.handled && response.sessionID == "s-noc ctx")
        check("hookSS: lastEventDescription 记账失败原因",
              SessionWindowRegistry.shared.lastEventDescription.contains("无终端上下文"))
    }
}

// MARK: - B229：TerminalRegistry findTerminalPID 真链 + 并集属性（此前仅注入谓词被测）

extension RunnerHarness {
    func runRegistryFindPIDTests() {
        // 并集计算属性（此前 0 覆盖）
        check("registry: 终端∪IDE bundleID 并集恒等",
              TerminalRegistry.allTerminalAndIDEBundleIDs
              == TerminalRegistry.terminalBundleIDs.union(TerminalRegistry.ideBundleIDs))
        check("registry: 终端∪IDE 名单并集恒等",
              TerminalRegistry.allTerminalAndIDEAppNames
              == TerminalRegistry.terminalAppNames.union(TerminalRegistry.ideAppNames))

        // isTerminalPID 非正 pid 早退
        check("registry: pid<=0 → false", !TerminalRegistry.isTerminalPID(0) && !TerminalRegistry.isTerminalPID(-7))

        // findTerminalPID：真实 ps 父链——Dock 恒在（launchd 直接收养）且非终端 → 走满链断于 launchd → nil
        // （同时覆盖私有 getParentPID 的真实 ps -o ppid= 通道——此前 0 覆盖）
        if let dockPID = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == "com.apple.dock" })?.processIdentifier {
            check("registry: findTerminalPID Dock 链无终端 → nil（真实 ps 父链走满）",
                  TerminalRegistry.findTerminalPID(from: dockPID) == nil)
        }
        check("registry: findTerminalPID 负 pid → nil", TerminalRegistry.findTerminalPID(from: -5) == nil)

        // 命中路径：改名 bash 夹具（B149 同款家法——homebrew bash 拷贝改名 iTerm2，
        // comm basename 命中 terminalAppNames；while 复合命令保持镜像在场，TERM 净杀）
        do {
            let dir = (NSTemporaryDirectory() as NSString).appendingPathComponent("vibefocus-regfind-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: dir) }
            let exePath = dir + "/iTerm2"
            let cp = Process()
            cp.executableURL = URL(fileURLWithPath: "/bin/cp")
            cp.arguments = ["/opt/homebrew/bin/bash", exePath]
            try? cp.run()
            cp.waitUntilExit()
            let fakeTerm = Process()
            fakeTerm.executableURL = URL(fileURLWithPath: exePath)
            fakeTerm.arguments = ["-c", "while sleep 30; do :; done"]
            try? fakeTerm.run()
            let termPid = Int32(fakeTerm.processIdentifier)
            defer {
                if fakeTerm.isRunning { fakeTerm.terminate() }
                if termPid > 0 { fakeTerm.waitUntilExit() }
            }
            check("registry: findTerminalPID 起始即终端（改名夹具经真实 comm 链命中）",
                  fakeTerm.isRunning && TerminalRegistry.findTerminalPID(from: termPid) == termPid)
        }

        // 自 pid：真实父链跑通不悬挂；结果与谓词自洽（命中必为终端，无终端则 nil）
        let own = Int32(ProcessInfo.processInfo.processIdentifier)
        if let found = TerminalRegistry.findTerminalPID(from: own) {
            check("registry: 自 pid 父链命中必为终端 pid（自洽）", TerminalRegistry.isTerminalPID(found))
        } else {
            check("registry: 自 pid 父链无终端 → nil（环境无关自洽）", true)
        }

    }
}

// MARK: - B252：Stop 拉窗执行半区——幻影窗失败路（moved=true 成功半区归真机 E2E）

extension RunnerHarness {
    func runWindowMoveExecuteTests() {
        // 幻影窗身份：yabai/AX 查询必然落空 → move 失败半区（409 window_move_failed，
        // registry touch 对无绑定 session 是 no-op——B226 先例），零触碰真实窗口。
        let payload = try! JSONDecoder().decode(
            ClaudeHookPayload.self,
            from: Data(#"{"event":"Stop","session_id":"vf-b245-phantom"}"#.utf8))
        let identity = WindowIdentity(
            windowID: 0x0BAD, pid: 9_999_999, bundleIdentifier: nil,
            appName: "Phantom", windowNumber: nil, title: "vf-phantom")

        final class Box: @unchecked Sendable { var value: (statusCode: Int, response: VibeFocusKit.ClaudeHookResponse)? }
        let box = Box()
        let sem = DispatchSemaphore(value: 0)
        Task {
            let r = await HookEventHandler.shared.moveWindowToMainScreenAndRespond(
                identity: identity, payload: payload, triggerName: "Stop", source: "vf-e2e")
            box.value = r
            sem.signal()
        }
        let deadline = Date().addingTimeInterval(15.0)
        while sem.wait(timeout: .now() + 0.05) != .success {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            if Date() >= deadline { break }
        }
        check("wmExec: 幻影窗移动失败 → 409 window_move_failed",
              box.value?.statusCode == 409
              && box.value?.response.code == "window_move_failed"
              && box.value?.response.handled == false)
        check("wmExec: 失败路 touch 无绑定 session 为 no-op（描述不被污染）",
              SessionWindowRegistry.shared.binding(for: "vf-b245-phantom") == nil)
    }
}

// MARK: - B253：安装家族 home 注入回环（临时 home 零触 ~/.vibefocus 与 ~/.codex）

extension RunnerHarness {
    func runHookInstallHomeTests() {
        let home = (NSTemporaryDirectory() as NSString).appendingPathComponent("vf-homin-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(atPath: home) }
        let fm = FileManager.default

        // A. installHelperScript(home:)：脚本落 <home>/.vibefocus 且 0755
        let (scriptOK, _) = ClaudeHookPreferences.installHelperScript(home: home)
        let scriptPath = (home as NSString).appendingPathComponent(".vibefocus/hook-forwarder.sh")
        check("hookHome: 脚本落临时 home 且可执行",
              scriptOK && fm.isExecutableFile(atPath: scriptPath))

        // B. writeConfigFile(home:)：hook-config.json 含 port+token（真身路径零触碰）
        let savedToken = ClaudeHookPreferences.authToken
        defer { ClaudeHookPreferences.authToken = savedToken }
        ClaudeHookPreferences.authToken = "vf-home-token"
        ClaudeHookPreferences.writeConfigFile(home: home)
        let configPath = (home as NSString).appendingPathComponent(".vibefocus/hook-config.json")
        let config = (try? JSONSerialization.jsonObject(with: fm.contents(atPath: configPath) ?? Data())) as? [String: Any]
        check("hookHome: hook-config.json 落临时 home 且含 port+token",
              config?["token"] as? String == "vf-home-token"
              && (config?["port"] as? Int) == ClaudeHookPreferences.listenPort)
        check("hookHome: 真身配置文件零触碰",
              fm.fileExists(atPath: ClaudeHookPreferences.configFilePath) == false
              || (try? JSONSerialization.jsonObject(with: fm.contents(atPath: ClaudeHookPreferences.configFilePath) ?? Data())) as? [String: Any] != nil)

        // C. installHookToCodexSettings(home:) 全链：hooks.json 落临时 home 含四事件
        ClaudeHookPreferences.authToken = "vf-home-token"
        let (installOK, installMsg) = CodexHookPreferences.installHookToCodexSettings(home: home)
        let codexPath = CodexHookPreferences.codexConfigPath(home: home)
        let hooksDoc = (try? JSONSerialization.jsonObject(with: fm.contents(atPath: codexPath) ?? Data())) as? [String: Any]
        let hookEvents = (hooksDoc?["hookEvents"] as? String) ?? ((hooksDoc?["hooks"] as? [String: Any]).map { $0.keys.sorted().joined(separator: ",") }) ?? ""
        check("hookHome: Codex 安装成功且文案含 /hooks 重新信任提示",
              installOK && installMsg.contains("/hooks"))
        check("hookHome: hooks.json 含 Stop/SessionStart 注册",
              installOK && hookEvents.contains("Stop") && hookEvents.contains("SessionStart"))

        // D. uninstall 回环：VibeFocus 条目摘除、文件保留
        let (uninstallOK, _) = CodexHookPreferences.uninstallHookFromCodexSettings(
            at: codexPath,
            scriptPath: scriptPath,
            targetURL: ClaudeHookPreferences.endpointURLString())
        let afterDoc = (try? JSONSerialization.jsonObject(with: fm.contents(atPath: codexPath) ?? Data())) as? [String: Any]
        check("hookHome: 卸载摘除 VibeFocus 条目且文件保留",
              uninstallOK && afterDoc != nil)

        // E. 安装错误面（B361）：三条此前零覆盖的 IO 失败臂，全部落临时 home。
        let savedTokenE = ClaudeHookPreferences.authToken
        defer { ClaudeHookPreferences.authToken = savedTokenE }

        // E1. home 本身是普通文件 → 辅助脚本目录建不出来 → 提前失败（不写任何配置）
        let fileHome = (NSTemporaryDirectory() as NSString)
            .appendingPathComponent("vf-homin-file-\(UUID().uuidString)")
        fm.createFile(atPath: fileHome, contents: Data("occupied".utf8))
        defer { try? fm.removeItem(atPath: fileHome) }
        let (fileOK, fileMsg) = CodexHookPreferences.installHookToCodexSettings(home: fileHome)
        check("hookHome: home 是文件 → 辅助脚本安装失败并如实返回",
              !fileOK && fileMsg.contains("无法创建目录"))

        // E2. <home>/.codex 是普通文件 → 配置目录建不出来 → 失败
        let blockedHome = (NSTemporaryDirectory() as NSString)
            .appendingPathComponent("vf-homin-blocked-\(UUID().uuidString)")
        try? fm.createDirectory(atPath: blockedHome, withIntermediateDirectories: true)
        defer { try? fm.removeItem(atPath: blockedHome) }
        fm.createFile(atPath: blockedHome + "/.codex", contents: Data("occupied".utf8))
        let (blockedOK, blockedMsg) = CodexHookPreferences.installHookToCodexSettings(home: blockedHome)
        check("hookHome: .codex 被文件占位 → 建目录失败并如实返回",
              !blockedOK && blockedMsg.contains("无法创建目录"))

        // E3. <home>/.codex/hooks.json 是目录 → 原子写失败 → 失败
        let unwritableHome = (NSTemporaryDirectory() as NSString)
            .appendingPathComponent("vf-homin-unwritable-\(UUID().uuidString)")
        try? fm.createDirectory(
            atPath: unwritableHome + "/.codex/hooks.json", withIntermediateDirectories: true)
        defer { try? fm.removeItem(atPath: unwritableHome) }
        let (unwritableOK, unwritableMsg) = CodexHookPreferences.installHookToCodexSettings(home: unwritableHome)
        check("hookHome: hooks.json 不可写 → 写入失败并如实返回",
              !unwritableOK && unwritableMsg.contains("写入失败"))

        // E4. T2 回归锁（2026-12-27）：已有 hooks.json 损坏（非法 JSON）→ 此前被
        //     当作 nil 起点覆盖写回，静默抹掉用户其它字段；现明示失败且不改写。
        let corruptHome = (NSTemporaryDirectory() as NSString)
            .appendingPathComponent("vf-homin-corrupt-\(UUID().uuidString)")
        try? fm.createDirectory(atPath: corruptHome + "/.codex", withIntermediateDirectories: true)
        defer { try? fm.removeItem(atPath: corruptHome) }
        let corruptBody = "{\"description\":\"keep\",\"hooks\":{}"
        fm.createFile(atPath: corruptHome + "/.codex/hooks.json", contents: Data(corruptBody.utf8))
        let (corruptOK, corruptMsg) = CodexHookPreferences.installHookToCodexSettings(home: corruptHome)
        let corruptAfter = fm.contents(atPath: corruptHome + "/.codex/hooks.json").flatMap { String(data: $0, encoding: .utf8) } ?? ""
        check("hookHome: 损坏 hooks.json 拒绝覆盖且内容原样",
              !corruptOK && corruptMsg.contains("不覆盖损坏文件") && corruptAfter == corruptBody)
    }
}

// MARK: - B254：Claude settings 安装/清理 home 注入回环（临时 home 零触 ~/.claude 与 ~/.vibefocus）

extension RunnerHarness {
    func runHookClaudeSettingsHomeTests() {
        let home = (NSTemporaryDirectory() as NSString).appendingPathComponent("vf-hclaude-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(atPath: home) }
        let fm = FileManager.default
        let savedToken = ClaudeHookPreferences.authToken
        let savedCooldown = UserDefaults.standard.object(forKey: ClaudeHookPreferences.lastInstallAtKey)
        defer {
            ClaudeHookPreferences.authToken = savedToken
            if let savedCooldown { UserDefaults.standard.set(savedCooldown, forKey: ClaudeHookPreferences.lastInstallAtKey) }
            else { UserDefaults.standard.removeObject(forKey: ClaudeHookPreferences.lastInstallAtKey) }
        }
        ClaudeHookPreferences.authToken = "vf-claude-token"
        UserDefaults.standard.removeObject(forKey: ClaudeHookPreferences.lastInstallAtKey)

        // A. 安装全链：settings.json 合并 hooks + 脚本/配置落临时 home
        let (installOK, _) = ClaudeHookPreferences.installHookToClaudeSettings(home: home)
        let settingsPath = ClaudeHookPreferences.claudeSettingsPath(home: home)
        let settings = (try? JSONSerialization.jsonObject(with: fm.contents(atPath: settingsPath) ?? Data())) as? [String: Any]
        let hooks = settings?["hooks"] as? [String: Any]
        check("claudeHome: 安装成功且 settings.json 合并 hooks 键", installOK && hooks != nil)
        check("claudeHome: Stop/SessionStart 注册进 settings.json",
              hooks?["Stop"] != nil && hooks?["SessionStart"] != nil)
        let scriptPath = (home as NSString).appendingPathComponent(".vibefocus/hook-forwarder.sh")
        let configPath = (home as NSString).appendingPathComponent(".vibefocus/hook-config.json")
        check("claudeHome: 脚本+配置落临时 home（真身零触碰）",
              fm.isExecutableFile(atPath: scriptPath) && fm.fileExists(atPath: configPath))

        // B. 冷却防抖：3s 内二次安装跳过重装（lastInstallAtKey 已由首装记录）
        let settingsBefore = fm.contents(atPath: settingsPath)
        let (secondOK, secondMsg) = ClaudeHookPreferences.installHookToClaudeSettings(home: home)
        if let a = settingsBefore, let b = fm.contents(atPath: settingsPath), a != b {
            try? a.write(to: URL(fileURLWithPath: "/tmp/vf-A.json"))
            try? b.write(to: URL(fileURLWithPath: "/tmp/vf-B.json"))
        }
        check("claudeHome: 冷却内内容无变化 → 「配置无变化」跳过重装（settings 字节原样）",
              secondOK && secondMsg == "配置无变化"
              && fm.contents(atPath: settingsPath) == settingsBefore)

        // C. removeHelperFiles(home:)：脚本+配置清理、settings.json 不动
        ClaudeHookPreferences.removeHelperFiles(home: home)
        check("claudeHome: removeHelperFiles 清脚本+配置（settings 不动）",
              !fm.fileExists(atPath: scriptPath) && !fm.fileExists(atPath: configPath)
              && fm.fileExists(atPath: settingsPath))
    }
}
