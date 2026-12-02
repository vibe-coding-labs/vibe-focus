import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerInstallationsSeamTests.swift — B341：重复安装处置四函数的
// 确定性穷尽。靶：扫描落地 / Finder 定位 / 单副本确认·取消·删除失败 /
// 批量空表·取消·部分失败·全成功。经 InstallationsEnvironment 注入 mdfind、
// NSAlert、FileManager.trashItem、NSWorkspace，零真实弹窗、零真实文件删除。

final class InstallationsSeamState: @unchecked Sendable {
    var paths: [String] = []
    var findCalls: [String] = []
    var confirmResult = true
    var confirmCalls: [(title: String, message: String, confirmTitle: String)] = []
    var errors: [(title: String, message: String)] = []
    var warnings: [(title: String, message: String)] = []
    var trashed: [URL] = []
    var failTrashFor: Set<String> = []
    var revealed: [[URL]] = []
}

private enum InstallationsSeamError: LocalizedError {
    case boom
    var errorDescription: String? { "boom" }
}

extension RunnerHarness {
    private func makeInstallationsEnv(
        _ state: InstallationsSeamState
    ) -> InstallationsEnvironment {
        InstallationsEnvironment(
            findAppBundlePaths: { bundleID in
                state.findCalls.append(bundleID)
                return state.paths
            },
            confirm: { title, message, confirmTitle in
                state.confirmCalls.append((title, message, confirmTitle))
                return state.confirmResult
            },
            showError: { state.errors.append((title: $0, message: $1)) },
            showWarning: { state.warnings.append((title: $0, message: $1)) },
            trashItem: { url in
                if state.failTrashFor.contains(url.path) {
                    throw InstallationsSeamError.boom
                }
                state.trashed.append(url)
            },
            activateInFinder: { state.revealed.append($0) }
        )
    }

    private func waitForInstallations(
        timeout: TimeInterval = 3,
        _ condition: () -> Bool
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        return condition()
    }

    func runInstallationsSeamTests() {
        print("\n=== InstallationsSeam (B341) ===")

        // ===== A1. 扫描：后台线程经注入 mdfind 查询一次 =====
        // 注：refreshInstallations 的回调闭包捕获的是 SettingsView struct 副本，
        // 无窗环境下 @State 无共享 storage，副本写入无法从外部实例观察，
        // 因此落地断言走 A2 的直测入口。
        do {
            let state = InstallationsSeamState()
            state.paths = ["/tmp/A.app", "/tmp/B.app"]
            let view = SettingsView(gridTargetCode: "main", duplicateAppPaths: ["/tmp/old.app"])
            view.refreshInstallations(environment: makeInstallationsEnv(state))
            let queried = waitForInstallations { !state.findCalls.isEmpty }
            check("installationsSeam: 扫描后台调用注入查询且参数为 bundle id",
                  queried && state.findCalls == [view.bundleIdentifier])
        }

        // ===== A2. 扫描结果落地：写 duplicateAppPaths、清 checking =====
        do {
            var view = SettingsView(gridTargetCode: "main", duplicateAppPaths: ["/tmp/old.app"])
            view.isCheckingInstallations = true
            view.applyInstallationScan(
                paths: ["/tmp/A.app", "/tmp/B.app"],
                startedAt: Date(),
                bundleID: "com.openai.vibe-focus")
            check("installationsSeam: 扫描结果落地并清 checking",
                  view.duplicateAppPaths == ["/tmp/A.app", "/tmp/B.app"]
                  && !view.isCheckingInstallations)
        }

        // ===== B. 已在扫描中 → 重入直接返回（零二次 mdfind） =====
        do {
            let state = InstallationsSeamState()
            let view = SettingsView(gridTargetCode: "main")
            view.isCheckingInstallations = true
            view.refreshInstallations(environment: makeInstallationsEnv(state))
            check("installationsSeam: checking 中重入不发起扫描",
                  state.findCalls.isEmpty)
        }

        // ===== C. Finder 定位 =====
        do {
            let state = InstallationsSeamState()
            let view = SettingsView(gridTargetCode: "main")
            view.showDuplicateInFinder(path: "/tmp/A.app", environment: makeInstallationsEnv(state))
            check("installationsSeam: Finder 定位收到目标 URL",
                  state.revealed == [[URL(fileURLWithPath: "/tmp/A.app")]])
        }

        // ===== D. 单副本取消 → 不删、不刷新 =====
        do {
            let state = InstallationsSeamState()
            state.confirmResult = false
            let view = SettingsView(gridTargetCode: "main")
            view.moveDuplicateToTrash(path: "/tmp/A.app", environment: makeInstallationsEnv(state))
            check("installationsSeam: 单副本取消 → 零删除零刷新",
                  state.trashed.isEmpty && state.findCalls.isEmpty
                  && state.confirmCalls.first?.title == "确认删除"
                  && state.confirmCalls.first?.confirmTitle == "移到废纸篓")
        }

        // ===== E. 单副本确认 → trashItem + 刷新 =====
        do {
            let state = InstallationsSeamState()
            let view = SettingsView(gridTargetCode: "main", duplicateAppPaths: ["/tmp/A.app"])
            view.moveDuplicateToTrash(path: "/tmp/A.app", environment: makeInstallationsEnv(state))
            let refreshed = waitForInstallations { !state.findCalls.isEmpty }
            check("installationsSeam: 单副本确认 → 删除目标并触发刷新",
                  state.trashed == [URL(fileURLWithPath: "/tmp/A.app")]
                  && refreshed && state.errors.isEmpty)
        }

        // ===== F. 单副本删除失败 → critical 错误弹窗、不刷新 =====
        do {
            let state = InstallationsSeamState()
            state.failTrashFor = ["/tmp/A.app"]
            let view = SettingsView(gridTargetCode: "main")
            view.moveDuplicateToTrash(path: "/tmp/A.app", environment: makeInstallationsEnv(state))
            check("installationsSeam: 单副本删除失败 → 错误弹窗且不刷新",
                  state.trashed.isEmpty && state.findCalls.isEmpty
                  && state.errors.count == 1
                  && state.errors.first?.title == "删除失败"
                  && (state.errors.first?.message.contains("boom") ?? false))
        }

        // ===== G. 批量空表 → 直接返回（零确认零删除） =====
        do {
            let state = InstallationsSeamState()
            let view = SettingsView(gridTargetCode: "main", duplicateAppPaths: [])
            view.moveAllDuplicatesToTrash(environment: makeInstallationsEnv(state))
            check("installationsSeam: 批量空表 → 零确认零删除",
                  state.confirmCalls.isEmpty && state.trashed.isEmpty)
        }

        // ===== H. 批量取消 → 不删、不刷新 =====
        do {
            let state = InstallationsSeamState()
            state.confirmResult = false
            let view = SettingsView(
                gridTargetCode: "main",
                duplicateAppPaths: ["/tmp/A.app", "/tmp/B.app"])
            view.moveAllDuplicatesToTrash(environment: makeInstallationsEnv(state))
            check("installationsSeam: 批量取消 → 零删除零刷新",
                  state.trashed.isEmpty && state.findCalls.isEmpty
                  && state.confirmCalls.first?.title == "确认批量删除"
                  && state.confirmCalls.first?.confirmTitle == "全部移到废纸篓")
        }

        // ===== I. 批量部分失败 → 成功项删除、失败项 warning、仍刷新 =====
        do {
            let state = InstallationsSeamState()
            state.failTrashFor = ["/tmp/B.app"]
            let view = SettingsView(
                gridTargetCode: "main",
                duplicateAppPaths: ["/tmp/A.app", "/tmp/B.app"])
            view.moveAllDuplicatesToTrash(environment: makeInstallationsEnv(state))
            let refreshed = waitForInstallations { !state.findCalls.isEmpty }
            check("installationsSeam: 批量部分失败 → 成功项删除、失败项 warning",
                  state.trashed == [URL(fileURLWithPath: "/tmp/A.app")]
                  && refreshed && state.warnings.count == 1
                  && state.warnings.first?.title == "部分删除失败"
                  && (state.warnings.first?.message.contains("/tmp/B.app") ?? false))
        }

        // ===== J. 批量全成功 → 两项删除、零 warning =====
        do {
            let state = InstallationsSeamState()
            let view = SettingsView(
                gridTargetCode: "main",
                duplicateAppPaths: ["/tmp/A.app", "/tmp/B.app"])
            view.moveAllDuplicatesToTrash(environment: makeInstallationsEnv(state))
            let refreshed = waitForInstallations { !state.findCalls.isEmpty }
            check("installationsSeam: 批量全成功 → 两项删除且零 warning",
                  state.trashed.count == 2 && refreshed && state.warnings.isEmpty)
        }

        // ===== K. 生产工厂可组装（不触发任何真实 IO） =====
        do {
            _ = SettingsView.productionInstallationsEnvironment()
            check("installationsSeam: 生产环境工厂可组装", true)
        }
    }
}
