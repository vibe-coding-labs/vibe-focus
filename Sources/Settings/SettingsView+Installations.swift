import AppKit
import SwiftUI
import Foundation


import UniformTypeIdentifiers

// 重复安装检测与处置（2026-09-07 B35 从 SettingsView+Helpers 拆分：原文件混装安装检测与 Hook 测试两域）

// MARK: - 安装副本处置依赖缝（B341 覆盖率补齐）
/// 重复安装扫描/确认弹窗/废纸篓/错误弹窗/Finder 定位全可注入。默认 nil →
/// 生产真实实现（mdfind/NSAlert/FileManager.trashItem/NSWorkspace，行为与缝引入前
/// 逐行等价）；Runner 注入假实现穷尽确认/取消/删除失败/批量部分失败分支，
/// 零真实弹窗、零真实文件删除。
struct InstallationsEnvironment: @unchecked Sendable {
    var findAppBundlePaths: (String) -> [String]
    var confirm: (String, String, String) -> Bool
    var showError: (String, String) -> Void
    var showWarning: (String, String) -> Void
    var trashItem: (URL) throws -> Void
    var activateInFinder: ([URL]) -> Void
}

extension SettingsView {

    /// 生产依赖组装：全部走既有真实实现（行为与缝引入前逐行等价）。
    static func productionInstallationsEnvironment() -> InstallationsEnvironment {
        InstallationsEnvironment(
            findAppBundlePaths: { findAppBundlePaths(bundleIdentifier: $0) },
            confirm: { title, message, confirmTitle in
                let alert = NSAlert()
                alert.messageText = title
                alert.informativeText = message
                alert.alertStyle = .warning
                alert.addButton(withTitle: confirmTitle)
                alert.addButton(withTitle: "取消")
                return alert.runModal() == .alertFirstButtonReturn
            },
            showError: { title, message in
                let alert = NSAlert()
                alert.messageText = title
                alert.informativeText = message
                alert.alertStyle = .critical
                alert.addButton(withTitle: "确定")
                alert.runModal()
            },
            showWarning: { title, message in
                let alert = NSAlert()
                alert.messageText = title
                alert.informativeText = message
                alert.alertStyle = .warning
                alert.addButton(withTitle: "确定")
                alert.runModal()
            },
            trashItem: { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) },
            activateInFinder: { NSWorkspace.shared.activateFileViewerSelecting($0) }
        )
    }

    private func resolvedInstallationsEnvironment(
        _ environment: InstallationsEnvironment?
    ) -> InstallationsEnvironment {
        environment ?? Self.productionInstallationsEnvironment()
    }

    func refreshInstallations(environment: InstallationsEnvironment? = nil) {
        guard !isCheckingInstallations else { return }
        let env = resolvedInstallationsEnvironment(environment)
        isCheckingInstallations = true
        let bundleID = bundleIdentifier
        let startedAt = Date()
        DispatchQueue.global(qos: .userInitiated).async {
            let paths = env.findAppBundlePaths(bundleID)
            DispatchQueue.main.async {
                self.applyInstallationScan(paths: paths, startedAt: startedAt, bundleID: bundleID)
            }
        }
    }

    /// 扫描结果落地（B341 拆出以便无窗环境直测：闭包捕获的是 struct 副本，
    /// 无窗下 @State 无共享 storage，副本写入不可从外部实例观察）。
    func applyInstallationScan(paths: [String], startedAt: Date, bundleID: String) {
        duplicateAppPaths = paths
        isCheckingInstallations = false
        logOperationDuration(
            "[Settings] refresh installations finished",
            startedAt: startedAt,
            warnThresholdMs: 250,
            fields: [
                "bundleID": bundleID,
                "foundCount": String(paths.count)
            ]
        )
    }

    func showDuplicateInFinder(path: String, environment: InstallationsEnvironment? = nil) {
        // P-INST-212: Finder 定位耗时（NSWorkspace.shared.activateFileViewerSelecting LaunchServices 跨进程激活 Finder 选中文件；设置面板用户手动触发；slow-op ≥50ms warn）。
        #if PERF_INSTRUMENT
        let sdfStart = Date()
        defer {
            let durMs = elapsedMilliseconds(since: sdfStart)
            if durMs >= 50 { log("[SettingsView] showDuplicateInFinder slow", level: .warn, fields: ["path": path, "durationMs": String(durMs)]) }
        }
        #endif
        let env = resolvedInstallationsEnvironment(environment)
        let url = URL(fileURLWithPath: path)
        env.activateInFinder([url])
    }

    func moveDuplicateToTrash(path: String, environment: InstallationsEnvironment? = nil) {
        let env = resolvedInstallationsEnvironment(environment)
        guard env.confirm(
            "确认删除",
            "确定要将以下应用移到废纸篓吗？\n\n\(path)\n\n此操作不可撤销。",
            "移到废纸篓"
        ) else {
            return
        }

        do {
            // P-INST-96: 单副本删除 trashItem + refreshInstallations 耗时（FileManager.trashItem 文件操作移到废纸篓 + refreshInstallations 重新扫描安装列表；设置面板用户 runModal 确认后执行，交互等待时间不计入）。
            let mdtStart = Date()
            let url = URL(fileURLWithPath: path)
            try env.trashItem(url)
            refreshInstallations(environment: env)
            log("[SettingsView] moveDuplicateToTrash trashItem finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: mdtStart))
            ])
        } catch {
            env.showError("删除失败", "无法移到废纸篓：\(error.localizedDescription)")
        }
    }

    func moveAllDuplicatesToTrash(environment: InstallationsEnvironment? = nil) {
        let env = resolvedInstallationsEnvironment(environment)
        let pathsToDelete = otherInstallations
        guard !pathsToDelete.isEmpty else { return }

        guard env.confirm(
            "确认批量删除",
            "确定要将以下 \(pathsToDelete.count) 个副本全部移到废纸篓吗？\n\n此操作不可撤销。",
            "全部移到废纸篓"
        ) else {
            return
        }

        // P-INST-97: 批量删除副本 trashItem 循环 + refreshInstallations 耗时（N 次 FileManager.trashItem 文件操作 + refreshInstallations 重新扫描安装列表；设置面板用户 runModal 确认后执行，交互等待时间不计入）。
        let madStart = Date()
        var failedPaths: [String] = []
        for path in pathsToDelete {
            do {
                let url = URL(fileURLWithPath: path)
                try env.trashItem(url)
            } catch {
                failedPaths.append(path)
            }
        }

        refreshInstallations(environment: env)
        log("[SettingsView] moveAllDuplicatesToTrash batch finished", level: .debug, fields: [
            "durationMs": String(elapsedMilliseconds(since: madStart)),
            "count": String(pathsToDelete.count)
        ])
        if !failedPaths.isEmpty {
            env.showWarning(
                "部分删除失败",
                "以下 \(failedPaths.count) 个副本未能删除：\n\n\(failedPaths.joined(separator: "\n"))"
            )
        }
    }
}
