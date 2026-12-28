// ScriptEscaping.swift
// VibeFocus — 脚本字符串转义单一事实源（第四十六轮 T2 收敛）
//
// 背景：全仓曾有 POSIX 单引号转义 3 份实现（TerminalAutomationScript.shellQuoted /
// SessionCommandBuilder.shellQuoted / String.sanitizedForShell）、AppleScript
// 双引号+反斜杠转义 5 处内联副本（TerminalAutomationScript.appleScriptEscaped /
// TitleEditorService.escapingAppleScriptString / WindowManager+TerminalContext+iTerm2
// 两处 / SpaceController+SARecoveryAdmin.makeAdminShellScript）。任一处未来漏改即
// 注入或命令断裂语义漂移——此处收敛为唯一出口（Support 层纯函数，无任何框架依赖，
// Linux/CLI 通道可直测）；原各入口保留为薄委托（调用方零改动）。
// ArchitectureConformanceTests R12/R13 静态守护：禁止在别处重写这两类转义。

import Foundation

/// 脚本/命令字符串转义纯函数（唯一事实源）。
enum ScriptEscaping {

    /// POSIX shell 单引号包裹：`'` → `'\''`，再整体单引号包裹。
    /// 空串 → `''`；`$`/空格/换行/双引号原样保真。等价于原 shellQuoted /
    /// sanitizedForShell（`'` + value.replacingOccurrences(of: "'", with: "'\\''") + `'`）。
    static func shellQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// AppleScript 字符串字面量转义：`\` → `\\`、`"` → `\"`（顺序敏感：先反斜杠后引号）。
    /// 等价于原 appleScriptEscaped / escapingAppleScriptString 及各处内联副本。
    static func appleScriptQuoted(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
