// TextNormalization.swift
// VibeFocus — 文本/数值归一化纯函数单一事实源（第四十七轮 T2 收敛）
//
// 背景：全仓扫描发现 `nonEmpty(_:)` 在 InputBubbleStyle/InputBubbleTheme 各有一份
// 文件私有副本，`clampedUserPort(_:defaultValue:)` 在 SoundPreferencesModels 与
// ClaudeHookPreferences 各有一份同公式实现。任一处未来漏改即语义漂移——
// 收敛为唯一出口（Support 层纯函数，无框架依赖，Linux/CLI 通道可直测）；
// 旧入口保留为薄委托（调用方零改动）。ArchitectureConformanceTests R14 静态守护
// 端口钳制公式不得在别处重写。

import Foundation

/// 文本/数值归一化纯函数（唯一事实源）。
enum TextNormalization {

    /// 去首尾空白；nil 或纯空白返回 nil，否则返回 trimmed 文本。
    static func nonEmpty(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 端口表单校验：0 = 恢复默认值；其余钳制到 1024...65535。
    /// 与 Hook 偏好 normalizePort 的差异仅在 0 值语义（用户清空输入框 = 回默认）。
    static func clampedUserPort(_ raw: Int, defaultValue: Int) -> Int {
        raw == 0 ? defaultValue : min(max(raw, 1024), 65535)
    }
}
