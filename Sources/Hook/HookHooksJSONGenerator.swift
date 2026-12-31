import Foundation

// MARK: - Hook hooks JSON 生成（从 HookScriptGenerator.swift 机械拆出，第四十七轮 T1，零行为变更）

extension ClaudeHookPreferences {

    // MARK: - Hooks JSON Generation

    static func makeHookEntry(scriptPath: String = helperScriptPath, timeout: Int = 10) -> [String: Any] {
        [
            "matcher": "",
            "hooks": [
                ["type": "command", "command": "bash \"\(scriptPath)\"", "timeout": timeout]
            ]
        ]
    }

    /// 远程安装脚本的 hook 命令路径：远程机器的家目录与 Mac 不同，必须用 $HOME
    /// 形态——写 Mac 绝对路径（真身 helperScriptPath）在远程是致命静默断链
    ///（路径不存在、hook 命令空转、事件零转发）。
    static let remoteHelperScriptPath = "$HOME/.vibefocus/hook-forwarder.sh"

    static func makeRemoteHookEntry() -> [String: Any] {
        makeHookEntry(scriptPath: remoteHelperScriptPath)
    }

    static func generateHooksDict(scriptPath: String = helperScriptPath) -> [String: Any] {
        log("ClaudeHookPreferences.generateHooksDict() entered", level: .debug, fields: [
            "triggerOnStop": String(triggerOnStop),
            "triggerOnSessionEnd": String(triggerOnSessionEnd),
            "autoRestoreOnPromptSubmit": String(autoRestoreOnPromptSubmit),
            "notifyOnNotification": String(notifyOnNotification)
        ])
        var hooks: [String: Any] = [:]
        hooks["SessionStart"] = [makeHookEntry(scriptPath: scriptPath)]
        // Stop 始终注册：handleStop 内部根据 remoteOnly 区分本地/远程 session
        hooks["Stop"] = [makeHookEntry(scriptPath: scriptPath)]
        if triggerOnSessionEnd {
            hooks["SessionEnd"] = [makeHookEntry(scriptPath: scriptPath)]
        }
        if autoRestoreOnPromptSubmit {
            hooks["UserPromptSubmit"] = [makeHookEntry(scriptPath: scriptPath)]
        }
        // B196: Notification（等待权限确认/空闲等待）→ 通知中心提醒，按开关注册
        if notifyOnNotification {
            hooks["Notification"] = [makeHookEntry(scriptPath: scriptPath)]
        }
        log("ClaudeHookPreferences.generateHooksDict() returning", level: .debug, fields: [
            "hookEvents": hooks.keys.sorted().joined(separator: ",")
        ])
        return hooks
    }

    static func generateHooksJSON() -> String {
        // P-INST-152: hooks JSON 序列化耗时（generateHooksDict 构建 + JSONSerialization.data withJSONObject prettyPrinted+sortedKeys；HookInstaller.applyPreferences 写 settings.json 调用，hook toggle/install 路径）。
        #if PERF_INSTRUMENT
        let ghjStart = Date()
        defer {
            log("ClaudeHookPreferences.generateHooksJSON() finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: ghjStart))
            ])
        }
        #endif
        let hooks = generateHooksDict()
        let settings: [String: Any] = ["hooks": hooks]
        // // C5 不可达豁免（防御兜底 / 穷举臂，见 docs/coverage-exemption-ledger.md 第五十轮）：settings 仅含 [[String: String]] 事件字典，JSONSerialization 与 UTF-8 解码恒成功。
        guard let data = try? JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys]),
              let json = String(data: data, encoding: .utf8) else {
            log("ClaudeHookPreferences.generateHooksJSON() failed to serialize", level: .debug)
            return "{\n  \"hooks\": {}\n}"
        }
        log("ClaudeHookPreferences.generateHooksJSON() completed", level: .debug, fields: ["length": String(json.count)])
        return json
    }

    /// 仅 hooks 字典的 JSON（不含顶层 "hooks" 包裹）——远程安装脚本 jq 合并用：
    /// `.hooks += $hooks` 的右侧必须是「事件名 → 条目」字典本身；传整个 settings
    /// 形状会嵌套出 "hooks" 键、三个真正的事件全部静默丢失（B84 实锤复现于
    /// 沙盒 HOME 行为测试）。
    static func generateHooksDictJSON(scriptPath: String = helperScriptPath) -> String {
        // // C5 不可达豁免（防御兜底 / 穷举臂，见 docs/coverage-exemption-ledger.md 第五十轮）：generateHooksDict 只产出合法字符串字典，序列化/UTF-8 解码恒成功。
        guard let data = try? JSONSerialization.data(withJSONObject: generateHooksDict(scriptPath: scriptPath), options: [.sortedKeys]),
              let json = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return json
    }

    /// Codex hooks.json 的事件字典 JSON（不含顶层 "hooks" 包裹，与远程安装脚本的
    /// python 合并语义对齐：读 doc["hooks"] 清理后 update）。B207 起直接序列化
    /// CodexHookPreferences.codexHooksDict——本地装机与远程通道的唯一事实源，
    /// 消除两处手抄漂移（B206 曾因双处维护被迫手工同步）。事件集 = SessionStart
    /// 恒注册 + Stop 恒注册（服务端 triggerOnStop 门控）+ UserPromptSubmit 按
    /// 「提交后自动归位」开关 + PermissionRequest 恒注册（等用户批准→通知管线）+
    /// SessionEnd 按开关（超时 3s）。旧版 codex 无 Stop/UPS 事件时写入不触发。
    static func generateCodexHooksDictJSON(scriptPath: String = helperScriptPath) -> String {
        // // C5 不可达豁免（防御兜底 / 穷举臂，见 docs/coverage-exemption-ledger.md 第五十轮）：codexHooksDict 只产出合法字符串字典，序列化/UTF-8 解码恒成功。
        guard let data = try? JSONSerialization.data(withJSONObject: CodexHookPreferences.codexHooksDict(scriptPath: scriptPath), options: [.sortedKeys]),
              let json = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return json
    }
}
