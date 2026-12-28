import AppKit
import Foundation
import SQLite3

// MARK: - 一键取证报告（--diagnose）
//
// 2026-09-06 排查「莫名其妙退出」时，证据散落在 6 个地方（exits 审计、fatal 归档、
// .ips、keepalive 日志、应用日志、/tmp 现场），全靠手工交叉比对。本模块把这些
// 取证源汇总成一份文本报告，`VibeFocusHotkeys --diagnose` 一条命令出结果。
//
// 纯逻辑（解析/配对/排版）与 IO 分离：parseJournalLine / unmatchedLaunches 可被
// 镜像测试直接覆盖，report 走真实文件系统。

/// AppEntry（--diagnose）跨模块入口；Doctor 本体保持 internal，测试走镜像。
/// @MainActor——live 会话面板段读 registry（主 actor）并 fork 一次 yabai 地理
/// 查询；AppEntry 的 App.init 在主 actor 上调用。活动状态读持久化文件而非
/// 内存单例——--diagnose 是独立进程，内存里永远空白（B202 真机首验实锤）。
public enum VibeFocusDoctor {
    @MainActor
    public static func report() -> String {
        let windows = YabaiClient.queryJSON([YabaiWindowInfo].self, arguments: ["query", "--windows"]) ?? []
        let panelLines = SessionPanelLogic.reportLines(
            rows: SessionPanelLogic.buildRows(
                bindings: SessionWindowRegistry.shared.activeBindingsForUI,
                activities: SessionActivityTracker.loadPersisted(),
                geo: SessionPanelLogic.geoMap(fromWindows: windows),
                now: Date()
            ),
            now: Date()
        )
        return Doctor.report(paths: .live(), sessionPanelLines: panelLines)
    }
}

struct DoctorPaths {
    var journalPath: String
    var logDir: String
    var tmpFatalPath: String
    var tmpSnapshotPath: String
    var keepaliveLogPath: String
    var diagnosticReportsDir: String
    var appLogPath: String

    static func live() -> DoctorPaths {
        let logDir = NSHomeDirectory() + "/Library/Logs/VibeFocus"
        return DoctorPaths(
            journalPath: ExitJournal.filePath,
            logDir: logDir,
            tmpFatalPath: diagnosticFatalLogPath(),
            tmpSnapshotPath: diagnosticSnapshotLogPath(),
            keepaliveLogPath: "/tmp/vibefocus-keepalive.log",
            diagnosticReportsDir: NSHomeDirectory() + "/Library/Logs/DiagnosticReports",
            appLogPath: logDir + "/vibefocus.log"
        )
    }
}
