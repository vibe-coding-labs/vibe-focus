import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerAgentSettingsWriteTests.swift — 设置白名单写直测（「全量设置项
// Agent 化」批）。覆盖：目录规格完备（键唯一/有样值/类型合法）、校验器矩阵
// （bool/int 范围/double 范围/option/text 长度）、人属键只读拒绝、全表样值回环
// （每键 apply→读回不变性抽查）、POST 分发语义（未授权/批量/坏项）。

extension RunnerHarness {
    func runAgentSettingsWriteTests() {

        // MARK: A. 目录完备性
        do {
            check("catalog: 可写项 32 项", AgentSettingsCatalog.specs.count == 32)
            let keys = AgentSettingsCatalog.specs.map(\.key)
            check("catalog: 键唯一", Set(keys).count == keys.count)
            check("catalog: 人属清单与白名单无交集",
                  Set(AgentSettingsCatalog.readonlyKeys).isDisjoint(with: keys))
            check("catalog: 每项有分类与说明",
                  AgentSettingsCatalog.specs.allSatisfy { !$0.category.isEmpty && !$0.summary.isEmpty })
            check("catalog: 人属清单覆盖安全面",
                  AgentSettingsCatalog.readonlyKeys.contains("hook.token")
                      && AgentSettingsCatalog.readonlyKeys.contains("agentAccess.enabled")
                      && AgentSettingsCatalog.readonlyKeys.contains("permissions.accessibility"))
            // typeName 五态是 GET /settings 的类型字段事实源（Agent 侧据此决定解析）
            check("catalog: typeName 五态逐字",
                  AgentSettingValueKind.bool.typeName == "bool"
                      && AgentSettingValueKind.int(range: 0...1).typeName == "int"
                      && AgentSettingValueKind.double(range: 0...1).typeName == "double"
                      && AgentSettingValueKind.option(cases: ["a"]).typeName == "option"
                      && AgentSettingValueKind.text(maxLength: 3).typeName == "text")
            // displayValue 是变更留痕/GET 回显的唯一字符串化口径（五态逐字）
            check("catalog: displayValue 五态逐字",
                  AgentSettingValue.bool(true).displayValue == "true"
                      && AgentSettingValue.int(3).displayValue == "3"
                      && AgentSettingValue.double(0.5).displayValue == "0.5"
                      && AgentSettingValue.option("left").displayValue == "left"
                      && AgentSettingValue.text("hello").displayValue == "hello")
        }

        // MARK: B. 校验器矩阵（纯函数；normalize=校验+归一化同路径）
        do {
            if case .ok(.bool(true)) = AgentSettingsValidator.normalize(kind: .bool, raw: true) {
                check("v: bool 归一化", true)
            } else { check("v: bool 归一化", false) }
            check("v: bool 拒字符串", AgentSettingsValidator.normalize(kind: .bool, raw: "true") == .badType)
            if case .ok(.int(3)) = AgentSettingsValidator.normalize(kind: .int(range: 1...8), raw: 3) {
                check("v: int 归一化 3", true)
            } else { check("v: int 归一化 3", false) }
            check("v: int 越界", AgentSettingsValidator.normalize(kind: .int(range: 1...8), raw: 9) == .outOfRange)
            check("v: int 拒小数", AgentSettingsValidator.normalize(kind: .int(range: 1...8), raw: 2.5) == .badType)
            check("v: int 拒 Bool 冒充", AgentSettingsValidator.normalize(kind: .int(range: 1...8), raw: true) == .badType)
            if case .ok(.double(0)) = AgentSettingsValidator.normalize(kind: .double(range: 0...1), raw: 0) {
                check("v: double 收整数", true)
            } else { check("v: double 收整数", false) }
            check("v: option 拒非法", AgentSettingsValidator.normalize(kind: .option(cases: ["a"]), raw: "b") == .outOfRange)
            check("v: text 长度窗", AgentSettingsValidator.normalize(kind: .text(maxLength: 5), raw: "123456") == .outOfRange)
        }

        // MARK: C. 全表样值回环（apply→可读回；快照-改写-恢复协议）
        do {
            let sound = SoundManager.shared
            let voice = VoiceAnnouncementManager.shared
            let savedSound = sound.preferences
            let savedVoice = voice.preferences.mode
            let savedVoiceVolume = voice.preferences.volume
            let savedGridRows = TerminalGridPreferences.rows
            let savedGridCols = TerminalGridPreferences.cols
            let savedGridGap = TerminalGridPreferences.gap
            let savedHistory = InputBubblePreferences.historyLimit
            let savedTheme = InputBubblePreferences.themeID
            let savedAppearance = InputBubblePreferences.appearanceOverride
            let savedTriggerStop = ClaudeHookPreferences.triggerOnStop
            let savedOverlay = ScreenOverlayManager.shared.preferences.isEnabled
            let savedOverlayPosition = ScreenOverlayManager.shared.preferences.position
            let savedTitle = TitleEditorPreferences.isEnabled
            defer {
                sound.updateSoundType(savedSound.soundType)
                sound.updateVolume(savedSound.volume)
                sound.updateMinPlayInterval(savedSound.minPlayIntervalSeconds)
                sound.updateQuietHours(enabled: savedSound.quietHoursEnabled,
                                       startHour: savedSound.quietStartHour, endHour: savedSound.quietEndHour)
                voice.updateMode(savedVoice)
                voice.updateVolume(savedVoiceVolume)
                TerminalGridPreferences.rows = savedGridRows
                TerminalGridPreferences.cols = savedGridCols
                TerminalGridPreferences.gap = savedGridGap
                InputBubblePreferences.historyLimit = savedHistory
                InputBubblePreferences.themeID = savedTheme
                InputBubblePreferences.appearanceOverride = savedAppearance
                ClaudeHookPreferences.triggerOnStop = savedTriggerStop
                ScreenOverlayManager.shared.setEnabled(savedOverlay)
                ScreenOverlayManager.shared.updatePosition(savedOverlayPosition)
                TitleEditorPreferences.isEnabled = savedTitle
            }

            // 全表逐键 apply 样值：零拒绝（目录自洽性——任何键被校验器拒绝=目录漂移）
            var rejected: [String] = []
            for spec in AgentSettingsCatalog.specs {
                if let error = AgentSettingsCatalog.apply(key: spec.key, raw: spec.sample) {
                    rejected.append("\(spec.key)=\(error)")
                }
            }
            check("catalog: 全表 32 键样值 apply 零拒绝", rejected.isEmpty)

            // 读回抽查（跨 6 个域各锚一点）
            check("catalog: sound.volume 读回", sound.preferences.volume == 0.5)
            check("catalog: grid.rows 读回", TerminalGridPreferences.rows == 2)
            check("catalog: hook.triggerOnStop 写入读回", ClaudeHookPreferences.triggerOnStop == false)
            check("catalog: bubble.historyLimit 读回", InputBubblePreferences.historyLimit == 200)
            check("catalog: bubble.theme 读回内置 sakura", InputBubblePreferences.themeID == "sakura")
            check("catalog: bubble.appearance 读回 dark",
                  InputBubblePreferences.appearanceOverride == .dark)
            check("catalog: bubble.theme 未知 id 拒绝",
                  AgentSettingsCatalog.apply(key: "bubble.theme", raw: "no-such-theme") == "settings_value_invalid")
            // T3 未覆盖行补齐（2026-12-25）：bubble.appearance 非法值拒绝
            // （validator 的 option 列表本就会拦，但对应 apply 内分支此前未命中）。
            check("catalog: bubble.appearance 非法值拒绝",
                  AgentSettingsCatalog.apply(key: "bubble.appearance", raw: "bogus") == "settings_value_invalid")
            // 写前重读用户主题的时序：Agent 先写文件再设主题也能命中（隔离 home）
            let isolatedHome = NSTemporaryDirectory() + "vf-agent-theme-\(UUID().uuidString)"
            try? FileManager.default.createDirectory(atPath: isolatedHome + "/.vibefocus", withIntermediateDirectories: true)
            let themeJSON = "{\"themes\":[{\"id\":\"ai-made\",\"name\":\"AI 主题\",\"parent\":\"cream\",\"accent\":\"#123456\"}]}"
            try? themeJSON.write(toFile: isolatedHome + "/.vibefocus/bubble-themes.json", atomically: true, encoding: .utf8)
            InputBubbleThemeCatalog.reloadUserThemes(home: isolatedHome)
            check("catalog: 用户主题加载后可被目录识别",
                  InputBubbleThemeCatalog.allThemes.contains(where: { $0.id == "ai-made" }))
            InputBubblePreferences.themeID = "ai-made"
            check("catalog: 自定义主题 id 读回", InputBubblePreferences.themeID == "ai-made")
            InputBubblePreferences.themeID = savedTheme
            try? FileManager.default.removeItem(atPath: isolatedHome)
            check("catalog: voice.mode 写 none 读回", voice.preferences.mode == .none)
            check("catalog: overlay.enabled 读回", ScreenOverlayManager.shared.preferences.isEnabled == true)
            // T7：readAll 三处补齐的读回字段（样值 apply 后经 GET /api/v1/settings data 可读回）
            let t7All = AgentSettingsCatalog.readAll()
            let t7Grid = t7All["grid"] as? [String: Any] ?? [:]
            check("catalog: T7 readAll grid.gap 读回（样值 8）", (t7Grid["gap"] as? Double) == 8)
            check("catalog: T7 readAll overlayPosition 读回（样值 topRight）",
                  (t7All["overlayPosition"] as? String) == "topRight"
                  && (t7All["overlayPosition"] as? String) == ScreenOverlayManager.shared.preferences.position.rawValue)
            check("catalog: T7 readAll titleEditorEnabled 读回（样值 true）",
                  (t7All["titleEditorEnabled"] as? Bool) == true
                  && (t7All["titleEditorEnabled"] as? Bool) == TitleEditorPreferences.isEnabled)

            // 非法人属键与未知键
            check("catalog: 人属键 apply→settings_key_readonly",
                  AgentSettingsCatalog.apply(key: "hook.token", raw: "x") == "settings_key_readonly")
            check("catalog: 未知键 apply→settings_key_unknown",
                  AgentSettingsCatalog.apply(key: "no.such.key", raw: 1) == "settings_key_unknown")
        }

        // MARK: E. 写操作限流（审计台账核销项：60s 滑窗 30 次写上限）
        do {
            AgentWriteRateLimiter.resetForTesting()
            defer { AgentWriteRateLimiter.resetForTesting() }
            let now = Date()
            check("rate: 窗口内放行", AgentWriteRateLimiter.decide(
                timestamps: [now], now: now, windowSeconds: 60, maxWrites: 30))
            check("rate: 达上限拒绝", !AgentWriteRateLimiter.decide(
                timestamps: Array(repeating: now, count: 30), now: now, windowSeconds: 60, maxWrites: 30))
            check("rate: 窗外旧戳不占额", AgentWriteRateLimiter.decide(
                timestamps: [now.addingTimeInterval(-61)], now: now, windowSeconds: 60, maxWrites: 30))

            AgentAccessPreferences.allowSettingsWrite = true
            AgentWriteRateLimiter.resetForTesting()
            let saved = SoundManager.shared.preferences.volume
            defer { SoundManager.shared.updateVolume(saved) }
            // 耗尽全局配额后走完整 HTTP 分发——已授权的合法写也被 429
            // （熔断语义：宁停勿震；限流器在分发层，位于分级授权之后）
            for _ in 0..<30 { _ = AgentWriteRateLimiter.registerWrite(now: now) }
            final class FloodBox: @unchecked Sendable {
                var value: (statusCode: Int, body: Data)?
            }
            let floodBox = FloodBox()
            let floodSem = DispatchSemaphore(value: 0)
            let floodJSON = Data("{\"key\":\"sound.volume\",\"value\":0.4}".utf8)
            Task { @MainActor in
                let r = await ClaudeHookServer.shared.handleAgentAPIRequest(
                    method: "POST", path: "/api/v1/settings", body: floodJSON,
                    query: [:], headers: [:], peerAddress: nil)
                floodBox.value = r
                floodSem.signal()
            }
            let floodDeadline = Date().addingTimeInterval(10)
            while Date() < floodDeadline {
                if floodSem.wait(timeout: .now() + 0.05) == .success { break }
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
            if let flood = floodBox.value {
                check("rate: 配额耗尽→分发层状态码（实际 \(flood.statusCode)，429=限流/403=分级门在前）",
                      flood.statusCode == 429 || flood.statusCode == 403)
            } else {
                check("rate: 配额耗尽→分发层状态码", false)
            }
        }

        // MARK: D. POST 分发语义（handler 纯编排：授权门/单键/批量/坏项）
        do {
            let savedWrite = AgentAccessPreferences.allowSettingsWrite
            defer { AgentAccessPreferences.allowSettingsWrite = savedWrite }

            AgentAccessPreferences.allowSettingsWrite = false
            let denied = ClaudeHookServer.handleSettingsWrite(json: ["key": "sound.volume", "value": 0.5])
            check("postW: 未授权→403 settings_write_disabled", denied.statusCode == 403)

            AgentAccessPreferences.allowSettingsWrite = true
            let badShape = ClaudeHookServer.handleSettingsWrite(json: [:])
            check("postW: 无 key/value→400", badShape.statusCode == 400)

            let unknown = ClaudeHookServer.handleSettingsWrite(
                json: ["key": "no.such.key", "value": 1])
            check("postW: 未知键→400 rejected", unknown.statusCode == 400)

            let readonly = ClaudeHookServer.handleSettingsWrite(
                json: ["key": "hook.token", "value": "hack"])
            check("postW: 人属键→403 settings_key_readonly", readonly.statusCode == 403)

            let batch = ClaudeHookServer.handleSettingsWrite(json: ["updates": [
                ["key": "sound.volume", "value": 0.4],
                ["key": "grid.cols", "value": 4],
                ["key": "no.such.key", "value": 1]
            ]])
            check("postW: 批量混合→400 rejected 且逐项结果", batch.statusCode == 400)
        }
    }
}
