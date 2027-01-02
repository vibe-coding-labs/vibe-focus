import AppKit
import CoreGraphics
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerAgentCLIWindowsListTests.swift
// B357：AgentCLI.windowsListRows 纯函数直测——层过滤、可见性/尺寸门槛、
// --all 旁路、可选字段拼装与缺 bounds 行形状。零真实 CG 枚举。

extension RunnerHarness {
    func runAgentCLIWindowsListTests() {
        func entry(
            windowID: UInt32 = 11,
            pid: Int32 = 100,
            owner: String? = nil,
            layer: Int = 0,
            name: String? = nil,
            bounds: [String: CGFloat]? = nil,
            onScreen: Bool = true
        ) -> CGWindowEntry {
            var dict: [String: Any] = [
                kCGWindowNumber as String: windowID,
                kCGWindowOwnerPID as String: pid,
                kCGWindowLayer as String: layer,
                kCGWindowIsOnscreen as String: onScreen,
            ]
            if let owner { dict[kCGWindowOwnerName as String] = owner }
            if let name { dict["name"] = name }
            if let bounds { dict[kCGWindowBounds as String] = bounds }
            return CGWindowEntry(from: dict)!
        }
        let bigBounds: [String: CGFloat] = ["X": 10, "Y": 20, "Width": 200, "Height": 150]
        let smallBounds: [String: CGFloat] = ["X": 0, "Y": 0, "Width": 40, "Height": 40]

        let normal = entry(owner: "iTerm2", name: "zsh", bounds: bigBounds)
        let overlayLayer = entry(windowID: 12, owner: "VibeFocus", layer: 3, bounds: bigBounds)
        let tooSmall = entry(windowID: 13, owner: "Finder", bounds: smallBounds)
        let offScreen = entry(windowID: 14, owner: "Safari", bounds: bigBounds, onScreen: false)
        let noBounds = entry(windowID: 15, owner: "Notes")

        // A. 默认口径：仅 layer0 + 在屏 + 最短边≥80 的窗口，字段完整
        let visibleRows = AgentCLI.windowsListRows(
            entries: [normal, overlayLayer, tooSmall, offScreen, noBounds], includeAll: false)
        check("agentCLIWindowsList A: 默认过滤与字段拼装",
              visibleRows.count == 1
              && (visibleRows[0]["windowId"] as? UInt32) == 11
              && (visibleRows[0]["pid"] as? Int32) == 100
              && (visibleRows[0]["isOnScreen"] as? Bool) == true
              && (visibleRows[0]["app"] as? String) == "iTerm2"
              && (visibleRows[0]["title"] as? String) == "zsh"
              && (visibleRows[0]["x"] as? CGFloat) == 10
              && (visibleRows[0]["y"] as? CGFloat) == 20
              && (visibleRows[0]["width"] as? CGFloat) == 200
              && (visibleRows[0]["height"] as? CGFloat) == 150)

        // B. --all：layer0 的屏外/小窗/缺 bounds 全部保留，非 layer0 仍剔除
        let allRows = AgentCLI.windowsListRows(
            entries: [normal, overlayLayer, tooSmall, offScreen, noBounds], includeAll: true)
        check("agentCLIWindowsList B: --all 保留全部 layer0",
              allRows.count == 4
              && allRows.compactMap { $0["windowId"] as? UInt32 } == [11, 13, 14, 15])
        let noBoundsRow = allRows.first { ($0["windowId"] as? UInt32) == 15 }
        let offScreenRow = allRows.first { ($0["windowId"] as? UInt32) == 14 }
        // 用 index(forKey:) 判键缺失：`dict?["x"] == nil` 是双重可选比较，
        // Swift 编译器在此处会触发 "failed to produce diagnostic" 的推断 bug。
        check("agentCLIWindowsList C: 缺 bounds 无坐标键、屏外标记保留",
              noBoundsRow != nil
              && noBoundsRow!.index(forKey: "x") == nil
              && noBoundsRow!.index(forKey: "width") == nil
              && (offScreenRow?["isOnScreen"] as? Bool) == false)

        // D. 可选字段缺失：owner/name 为 nil 时行内无 app/title 键
        let bare = entry(windowID: 16, bounds: bigBounds)
        let bareRows = AgentCLI.windowsListRows(entries: [bare], includeAll: false)
        check("agentCLIWindowsList D: 可选字段缺失不落键",
              bareRows.count == 1
              && bareRows[0]["app"] == nil && bareRows[0]["title"] == nil
              && (bareRows[0]["width"] as? CGFloat) == 200)

        // E. 空列表 → 空行集
        check("agentCLIWindowsList E: 空列表零行",
              AgentCLI.windowsListRows(entries: [], includeAll: false).isEmpty)

        // F. B384 bubble theme 命令：解析矩阵 + 未设置 App 时写类如实不可达
        check("agentCLITheme F1: bubble theme list 解析",
              AgentCLIRouter.parse(["bubble", "theme", "list"]) == .command(.bubbleThemeList))
        check("agentCLITheme F2: bubble theme set --id 解析",
              AgentCLIRouter.parse(["bubble", "theme", "set", "--id", "ocean"])
              == .command(.bubbleThemeSet(id: "ocean")))
        if case .invalid = AgentCLIRouter.parse(["bubble", "theme", "set"]) {
            check("agentCLITheme F3: 缺 --id → 用法错", true)
        } else {
            check("agentCLITheme F3: 缺 --id → 用法错", false)
        }
        if case .invalid = AgentCLIRouter.parse(["bubble", "theme", "wipe"]) {
            check("agentCLITheme F4: 未知子命令 → 用法错", true)
        } else {
            check("agentCLITheme F4: 未知子命令 → 用法错", false)
        }
        check("agentCLITheme F5: list 为本地直读（无 API 端点）",
              AgentCLICommand.bubbleThemeList.apiEndpoint == nil)
        check("agentCLITheme F5b: list --remote 解析且映射 GET /api/v1/bubble/themes",
              AgentCLIRouter.parse(["bubble", "theme", "list", "--remote"]) == .command(.remoteBubbleThemeList)
                  && AgentCLICommand.remoteBubbleThemeList.apiEndpoint
                      == AgentApiEndpoint.match(method: "GET", path: "/api/v1/bubble/themes"))
        check("agentCLITheme F6: set 转发 POST /settings 且 body= bubble.theme",
              AgentCLICommand.bubbleThemeSet(id: "x").apiEndpoint
                  == AgentApiEndpoint.match(method: "POST", path: "/api/v1/settings")
              && (AgentCLICommand.bubbleThemeSet(id: "x").apiBody["key"] as? String) == "bubble.theme"
              && (AgentCLICommand.bubbleThemeSet(id: "x").apiBody["value"] as? String) == "x")
        // 写类经 App：用一个必然不可达的端口 + 临时 home（不读生产 CFPreferences）
        let isolatedHome = NSTemporaryDirectory() + "vf-cli-theme-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(
            atPath: isolatedHome + "/.vibefocus", withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: isolatedHome) }
        try? #"{"port": 19}"#.write(toFile: isolatedHome + "/.vibefocus/hook-config.json",
                                     atomically: true, encoding: .utf8)
        check("agentCLITheme F7: App 不可达 → 退出码 3（不误报成功）",
              AgentCLI.run(.bubbleThemeSet(id: "ocean"), home: isolatedHome,
                           preferCFPreferences: false) == AgentCLIExitCode.appUnreachable)
    }
}
