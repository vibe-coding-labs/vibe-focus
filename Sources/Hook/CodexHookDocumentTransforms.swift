import Foundation

// MARK: - Codex Hook 文档变换纯函数（从 CodexHookInstaller.swift 机械拆出，第四十七轮 T1，零行为变更）

extension CodexHookPreferences {

    /// 安装后的 codex 文档（纯变换，B130）：读旧文档数据 → 规范形状合并 +
    /// 历史错形状迁移清理。返回 (新文档, 实际注册事件集)。B207：autoRestoreOnPromptSubmit
    /// 从调用方线程化进来（此前硬编码 false 把 UPS 永远裁掉——当时 codex 无 UPS 事件，
    /// B207 起 codex 支持 UPS，按「提交后自动归位」开关注册）。
    static func installedDocument(
        existingData: Data?,
        triggerOnSessionEnd: Bool,
        autoRestoreOnPromptSubmit: Bool,
        scriptPath: String,
        targetURL: String
    ) -> (document: [String: Any], hookEvents: [String]) {
        var document: [String: Any] = [:]
        if let existingData,
           let existing = try? JSONSerialization.jsonObject(with: existingData) as? [String: Any] {
            document = existing
        }
        var wrapped = (document["hooks"] as? [String: Any]) ?? [:]
        wrapped = mergedHooks(
            existing: wrapped,
            ourHooks: codexHooksDict(scriptPath: scriptPath),
            triggerOnSessionEnd: triggerOnSessionEnd,
            autoRestoreOnPromptSubmit: autoRestoreOnPromptSubmit,
            scriptPath: scriptPath,
            targetURL: targetURL
        )
        cleanVibeFocusHooks(from: &document, scriptPath: scriptPath, targetURL: targetURL)
        // B130 语义补齐：历史错形状的顶层事件键整体降级（该形状 codex 解析失败整文件
        // 不加载，顶层事件无可达语义；我方条目已迁入规范 hooks 层，foreign 条目一并弃置）
        for key in ["SessionStart", "Stop", "SessionEnd", "UserPromptSubmit", "PermissionRequest"] {
            document.removeValue(forKey: key)
        }
        document["hooks"] = wrapped
        return (document, wrapped.keys.sorted())
    }

    /// 卸载后的 codex 文档（纯变换，B130）：双形状清理我方条目，其余原样保留。
    static func uninstalledDocument(existingData: Data, scriptPath: String, targetURL: String) -> [String: Any] {
        guard var document = try? JSONSerialization.jsonObject(with: existingData) as? [String: Any] else {
            return [:]
        }
        if var wrapped = document["hooks"] as? [String: Any] {
            cleanVibeFocusHooks(from: &wrapped, scriptPath: scriptPath, targetURL: targetURL)
            document["hooks"] = wrapped
        }
        cleanVibeFocusHooks(from: &document, scriptPath: scriptPath, targetURL: targetURL)
        return document
    }

    /// 合并语义唯一事实源（纯字典变换，B32 提纯）：清理旧 VibeFocus 条目 → 并入新条目 →
    /// 按触发开关裁剪事件。install 的正文与测试共用，消除「改安装语义必须同步改测试副本」的漂移面。
    static func mergedHooks(
        existing: [String: Any],
        ourHooks: [String: Any],
        triggerOnSessionEnd: Bool,
        autoRestoreOnPromptSubmit: Bool,
        scriptPath: String,
        targetURL: String
    ) -> [String: Any] {
        var hooks = existing
        cleanVibeFocusHooks(from: &hooks, scriptPath: scriptPath, targetURL: targetURL)
        for (key, value) in ourHooks {
            hooks[key] = value
        }
        // 与 Claude Code 安装逻辑保持一致：根据触发开关移除不需要的事件
        if !triggerOnSessionEnd { hooks.removeValue(forKey: "SessionEnd") }
        if !autoRestoreOnPromptSubmit { hooks.removeValue(forKey: "UserPromptSubmit") }
        return hooks
    }

    /// 从 hooks 字典中清理所有 VibeFocus 相关的 hook 条目（Codex hooks.json 顶层即事件键名）。
    /// B46 统一判据：识别走 HookSettingsComposition 唯一事实源（url 精确相等 OR command 含
    /// 脚本路径）——此前本地内联仅按 command 匹配，url 形态旧条目漏删（双份判据漂移修复）；
    /// `targetURL` 注入（B32/B46）——测试免真身脚本路径与端口。
    static func cleanVibeFocusHooks(
        from hooks: inout [String: Any],
        scriptPath: String,
        targetURL: String
    ) {
        log("[CodexHookPreferences] cleanVibeFocusHooks() entered", level: .debug, fields: [
            "keysBefore": hooks.keys.sorted().joined(separator: ",")
        ])
        for key in ["SessionStart", "Stop", "SessionEnd", "UserPromptSubmit", "PermissionRequest"] {
            guard let entries = hooks[key] as? [[String: Any]] else { continue }
            let stripped = HookSettingsComposition.stripVibeFocusEntries(
                from: entries, targetURL: targetURL, scriptPath: scriptPath)
            if stripped.kept.isEmpty { hooks.removeValue(forKey: key) }
            else { hooks[key] = stripped.kept }
            log("[CodexHookPreferences] cleanVibeFocusHooks() cleaned \(key)", level: .debug, fields: [
                "removed": String(stripped.removed)
            ])
        }
    }
}
