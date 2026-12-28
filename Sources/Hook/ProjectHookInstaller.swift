import Foundation

/// B201 项目级安装的公开 CLI 门面——AppEntry 目标只见 public 符号，
/// 实现留在 ClaudeHookPreferences（internal，Runner 真身直测）。
public enum ProjectHookInstaller {
    /// `--install-claude-hook-project <dir>`：只写 <dir>/.claude/settings.json。
    @discardableResult
    public static func install(_ projectDir: String) -> (Bool, String) {
        ClaudeHookPreferences.installHookToProject(projectDir)
    }

    /// `--uninstall-claude-hook-project <dir>`：摘我方条目保外部，不删全局脚本。
    @discardableResult
    public static func uninstall(_ projectDir: String) -> (Bool, String) {
        ClaudeHookPreferences.uninstallHookFromProject(projectDir)
    }
}
