import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerAppDelegateMenuSeamTests.swift
// B349：摆位菜单停用后缀提纯为 AppDelegate.layoutConflictSuffix（isLayoutEnabled ×
// conflict 四象限），并直测 refreshMenuLabels 在无菜单项（fresh AppDelegate）下的
// 只读刷新路径。零菜单栏创建、零真实菜单动作。

extension RunnerHarness {
    func runAppDelegateMenuSeamTests() {
        // ===== 后缀纯判定四象限 =====
        check("menuSeam: 总开关开启无后缀",
              AppDelegate.layoutConflictSuffix(
                  isLayoutEnabled: true, conflict: nil) == "")
        check("menuSeam: 总开关开启即使有冲突也无后缀",
              AppDelegate.layoutConflictSuffix(
                  isLayoutEnabled: true, conflict: "Rectangle") == "")
        check("menuSeam: 关闭且无冲突给通用说明",
              AppDelegate.layoutConflictSuffix(
                  isLayoutEnabled: false, conflict: nil) == "（热键已停用）")
        check("menuSeam: 关闭且有冲突点名冲突品",
              AppDelegate.layoutConflictSuffix(
                  isLayoutEnabled: false, conflict: "Rectangle")
                  == "（热键已停用：检测到 Rectangle）")

        // ===== refreshMenuLabels：fresh AppDelegate 无菜单项，只读刷新不崩 =====
        let ad = AppDelegate()
        ad.refreshMenuLabels()
        check("menuSeam: 无菜单项时刷新安全 no-op",
              ad.toggleMenuItem == nil && ad.layoutSubmenuItem == nil)
    }
}
