import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerSelectionRefreshTests.swift — 覆盖率批次 38（B270）：
// refreshSelectionInfo 直测（NSWorkspace runningApps + TerminalUsageTracker 只读采集，
// selectionPreview 静态缝 + gridSelectionPreview/gridFavoriteWarning @State 记账）。
// B373 第三十九轮：runGridTask（真建窗操作包装）由「留白」改为注入假操作直测——
// 执行中→结果落账→只读快照刷新的编排链路，零建窗/零布局恢复/零偏好写入。

extension RunnerHarness {
    func runSelectionRefreshTests() {
        let view = SettingsView()
        view.refreshSelectionInfo()
        check("selectionRefresh: refreshSelectionInfo 只读采集不崩", true)
        check("selectionRefresh: selectionDetailText 与偏好联动可读",
              !view.selectionDetailText.isEmpty)
    }

    /// runGridTask 编排直测：注入立即返回的假操作（失败态覆盖 !result.ok 分支），
    /// Task 在 MainActor 上执行「执行中 → 结果落账 → SessionRestoreController
    /// 只读快照刷新 → 开机恢复 ID 只读读取」四段。@State 在无窗结构体上不落
    /// storage（B317），断言接线完整跑完而非回读文案。
    func runGridTaskTests() {
        final class CallBox: @unchecked Sendable {
            private let lock = NSLock()
            private var calls = 0
            func mark() { lock.lock(); calls += 1; lock.unlock() }
            var count: Int { lock.lock(); defer { lock.unlock() }; return calls }
        }

        let box = CallBox()
        let view = SettingsView(gridTargetCode: "main")
        view.runGridTask {
            await Task.yield()
            box.mark()
            return TerminalGridController.OperationResult(
                ok: false, message: "runner: 网格任务失败文案")
        }
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline && box.count == 0 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        // 操作闭包返回后 Task 还要跑结果落账与只读快照刷新；多泵一拍确保跑完。
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        check("gridTask: 注入操作执行一次且落账链路（含只读快照刷新）跑完不崩",
              box.count == 1)
    }
}
