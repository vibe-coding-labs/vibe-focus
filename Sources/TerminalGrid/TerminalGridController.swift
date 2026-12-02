import AppKit
import CoreGraphics
import Foundation

// MARK: - 终端网格 · createGrid 编排依赖缝（B333 覆盖率补齐）
/// `createGrid` 的宿主依赖缝：屏幕/终端解析、实例守卫、目标工作区切换、可用区规划、
/// 单格建窗、CG 回读、写窗原语、保留区存取、Space 投递、TTY 回填、可见工作区探测、
/// 偏好读取与时钟/睡眠全可注入。默认 `nil` → `productionEnvironment` 真实实现
/// （osascript/yabai/CGWindowList 原样）；Runner 注入假实现穷尽成功/各拒绝臂/
/// 学习重排/探测收缩/收敛轮次/投递注记（零 fork、零真实等待、零生产偏好写入）。
struct TerminalGridCreateEnvironment {
    var resolveTargetScreen: @MainActor () -> (screen: NSScreen, note: String?)?
    var resolveAppBundleID: @MainActor () -> String?
    var instanceRefusal: @MainActor (String) -> String?
    var focusTargetSpace: @MainActor (NSScreen, String) async -> String?
    var planWorkArea: @MainActor (NSScreen) -> ScreenWorkArea.Plan
    var createCell: @MainActor (String, String?, CGRect, String, Set<UInt32>)
        async -> (cgWindowID: UInt32?, corrected: Bool, appleScriptID: String?)
    var cgWindowListAll: @MainActor () -> [CGWindowEntry]
    var placeWindow: @MainActor (UInt32, CGRect, String) async -> Bool
    var storeWorkArea: @MainActor (WorkAreaInsets, UInt32) -> Void
    var deliverCells: @MainActor ([UInt32], [CGRect], NSScreen, String)
        async -> (attempted: Int, delivered: Int, parkingUnavailable: Bool)
    var terminalTTYMap: @MainActor () async -> [UInt32: String]
    var exactYabaiDisplayIndex: @MainActor (NSScreen) -> Int?
    var activeSpaceIndex: @MainActor (NSScreen) async -> Int?
    var cgDisplayID: @MainActor (NSScreen) -> UInt32?
    var now: @MainActor () -> Date
    var sleepNanos: @MainActor (UInt64) async -> Void
    var rows: @MainActor () -> Int
    var cols: @MainActor () -> Int
    var gap: @MainActor () -> CGFloat
    var launchCommand: @MainActor () -> String
    var target: @MainActor () -> String
}

// MARK: - 终端网格编排器
/// 创建 n×m 终端网格 / 捕获当前摆法（含 Claude session）/ 恢复布局并自动 --resume。
/// AppleScript 经 osascript 子进程在后台队列执行（Apple Events 权限首次使用会弹
/// 系统授权框，-1743 时返回引导文案）。
///
/// B313 主线程 STALL 根治：本控制器保持 @MainActor（状态/UI 消费在主线程），
/// 但链上的同步窗口原语（placeWindow/queryWindow/focusSpace 等——SpaceController
/// 与 WindowManager 均 nonisolated+Sendable）从 MainActor 直调会把 yabai fork 钉死
/// 主线程。0.1.5 生产日志实证：grid.create 主线程区间单次 31.4s、其间
/// shell.main.yabai 主线程 fork 单次 1000ms×65、[PERF][STALL] 131 条。凡 fork 原语
/// 一律经 WindowWorkExecutor 下放（与 toggle/hook 窗口作业互斥串行；每原语独立
/// 下放而非整链打包——settle/poll 的 Task.sleep 轮空档不占队列，⌃Q 作业可插入）。
@MainActor
final class TerminalGridController {

    static let shared = TerminalGridController()

    struct OperationResult {
        let ok: Bool
        let message: String
    }

    // 跨扩展文件的共享状态（extension 不能声明存储属性，统一收拢在类体）
    let store: TerminalGridStore
    var lastScriptError: String?
    var lastTerminalSelection: TerminalSelection?
    var hasRunAutoRestoreThisLaunch = false

    init(store: TerminalGridStore = .shared) {
        self.store = store
    }

    /// 生产依赖组装：全部走既有真实实现（行为与缝引入前逐行等价）。
    static func productionEnvironment(for controller: TerminalGridController) -> TerminalGridCreateEnvironment {
        TerminalGridCreateEnvironment(
            resolveTargetScreen: { controller.resolveTargetScreen() },
            resolveAppBundleID: { controller.resolveAppBundleID() },
            instanceRefusal: {
                controller.automationInstanceRefusal(appBundleID: $0, allowNotRunning: true)
            },
            focusTargetSpace: { screen, op in
                await controller.focusTargetSpaceIfNeeded(screen: screen, op: op)
            },
            planWorkArea: { ScreenWorkArea.plan(for: $0) },
            createCell: { appBundleID, command, frame, op, excluding in
                await controller.createTerminalCell(
                    appBundleID: appBundleID, command: command, frame: frame,
                    op: op, excluding: excluding)
            },
            cgWindowListAll: { cgWindowListAll() },
            placeWindow: { windowID, frame, op in
                await WindowWorkExecutor.run {
                    WindowManager.shared.placeWindow(
                        windowID: windowID, frame: frame, operationID: op)
                } ?? false
            },
            storeWorkArea: { DisplayWorkArea.store($0, displayID: $1) },
            deliverCells: { windowIDs, frames, screen, op in
                await controller.deliverCellsToTargetSpace(
                    windowIDs: windowIDs, frames: frames, screen: screen, op: op)
            },
            terminalTTYMap: { await controller.terminalWindowTTYMap() },
            exactYabaiDisplayIndex: {
                SpaceController.shared.exactYabaiDisplayIndex(for: $0)
            },
            activeSpaceIndex: { await Self.activeSpaceIndexOffMain(for: $0) },
            cgDisplayID: { CoordinateKit.cgDisplayID(for: $0) },
            now: { Date() },
            sleepNanos: { nanos in
                _ = try? await Task.sleep(nanoseconds: nanos)
            },
            rows: { TerminalGridPreferences.rows },
            cols: { TerminalGridPreferences.cols },
            gap: { TerminalGridPreferences.gap },
            launchCommand: { TerminalGridPreferences.launchCommand },
            target: { TerminalGridPreferences.target }
        )
    }

    /// 建窗竞态缓冲：连续 `do script` 时 front window 语义需要窗口真正弹出
    static let interWindowDelayNanos: UInt64 = 200_000_000

    // MARK: 创建网格

    /// - Parameters:
    ///   - rowsOverride/colsOverride: Agent 命令 API 的行列覆盖（nil=用当前网格偏好）；
    ///     参数合法性（1...8 钳制）已在 AgentApiRequestDecoder 入口把关。
    func createGrid(
        rowsOverride: Int? = nil,
        colsOverride: Int? = nil,
        environment: TerminalGridCreateEnvironment? = nil
    ) async -> OperationResult {
        let env = environment ?? Self.productionEnvironment(for: self)
        PerfMonitor.shared.beginSection("grid.create")
        defer { PerfMonitor.shared.endSection() }
        let op = makeOperationID(prefix: "grid-create")
        let rows = rowsOverride ?? env.rows()
        let cols = colsOverride ?? env.cols()

        guard let (screen, screenNote) = env.resolveTargetScreen() else {
            return OperationResult(ok: false, message: "无法确定目标显示器")
        }
        guard let appBundleID = env.resolveAppBundleID() else {
            return OperationResult(ok: false, message: "终端应用不可用（Terminal/iTerm2）")
        }

        // 操作级实例环境守卫：E2E 临时副本与真实终端并存时按 bundle id 寻址会
        // 随机路由（真机实证 2026-09-11），宁可不建也不能建错地方；未运行但已安装
        // → 放行冷拉起（建窗 AE 自会启动 app，2026-09-12 用户反馈「必须先开
        // iTerm2 才能用」即此处误拒）；网格中途副本生灭由逐格守卫兜底。
        lastScriptError = nil
        if let refusal = env.instanceRefusal(appBundleID) {
            log("[TerminalGrid] createGrid refused by instance guard", level: .warn, fields: [
                "op": op, "app": appBundleID
            ])
            return OperationResult(ok: false, message: refusal)
        }

        // 显式选了非当前工作区 → 先把视角切过去（切换失败不阻断，落在该屏当前工作区）
        let spaceNote = await env.focusTargetSpace(screen, op)

        // 规划可用区：visibleFrame 扣「已学习保留区」。副屏菜单栏等隐形钳制
        // 真机实证（P40UG）：visibleFrame 谎报整屏 3440×1440，但窗口写不进顶部
        // 25px——按原始 visibleFrame 规划的网格顶行必留一条空带（用户反馈的
        // "空隙"来源之一）。解算集中在 ScreenWorkArea（与 Layout 快捷键同源）。
        let workArea = env.planWorkArea(screen)
        let baseVisible = workArea.visibleFrame
        let gridDisplayID = workArea.displayID
        let learnedInsets = workArea.learnedInsets
        var planningFrame = workArea.planningFrame
        var frames = TerminalGridPlanner.cells(
            visibleFrame: planningFrame,
            spec: .init(rows: rows, cols: cols, gap: env.gap())
        )
        guard frames.count == rows * cols else {
            return OperationResult(ok: false, message: "网格规划失败（屏幕可视区异常）")
        }

        log("[TerminalGrid] createGrid started", fields: [
            "op": op, "rows": String(rows), "cols": String(cols), "app": appBundleID
        ])

        let launchCommand = env.launchCommand()
        var cells: [TerminalGridCellSnapshot] = []
        var createdWindowIDs: [UInt32] = []
        var correctedCells = 0

        for (index, frame) in frames.enumerated() {
            let placement = await env.createCell(
                appBundleID,
                launchCommand.isEmpty ? nil : launchCommand,
                frame,
                op,
                Set(createdWindowIDs)
            )
            guard let windowID = placement.cgWindowID else {
                let detail = lastScriptError ?? "osascript 执行失败或超时"
                log("[TerminalGrid] createGrid cell failed", level: .error, fields: [
                    "op": op, "index": String(index), "detail": detail
                ])
                return OperationResult(
                    ok: false,
                    message: TerminalGridPlanner.cellCreationFailureMessage(
                        failedIndex: index, createdCount: createdWindowIDs.count, detail: detail)
                )
            }
            if placement.corrected { correctedCells += 1 }
            createdWindowIDs.append(windowID)
            cells.append(TerminalGridCellSnapshot(
                index: index,
                x: frame.origin.x,
                y: frame.origin.y,
                width: frame.width,
                height: frame.height,
                ttyPath: nil,
                sessionID: nil,
                cwd: nil,
                title: nil
            ))
        }
        if correctedCells > 0 {
            log("[TerminalGrid] createGrid yabai corrections applied", fields: [
                "op": op, "cells": String(correctedCells)
            ])
        }

        // 保留区学习：回读实际落点，与规划 frame 反推四边钳制（副屏菜单栏等）。
        // 学到非零 → 叠加进缓存并按新可用区整体重排。
        func readbackFrames() -> [CGRect?] {
            let entries = env.cgWindowListAll()
            return createdWindowIDs.map { id in entries.first(where: { $0.windowID == id })?.bounds }
        }
        var insets = learnedInsets
        // 学习决策（merge / 是否探测 / 是否重排）集中在 WorkAreaLearning 纯内核。
        let learning = WorkAreaLearning.decide(
            learned: learnedInsets,
            planned: frames,
            actual: readbackFrames(),
            planningFrame: planningFrame
        )
        if learning.learnedNonzero {
            insets = learning.insets
            env.storeWorkArea(insets, gridDisplayID)
            let fields: [String: String] = [
                "op": op,
                "displayID": "\(gridDisplayID)",
                "top": "\(insets.top)",
                "left": "\(insets.left)",
                "bottom": "\(insets.bottom)",
                "right": "\(insets.right)"
            ]
            log("[TerminalGrid] createGrid work-area learned", fields: fields)
        } else if learning.shouldProbe {
            // 缓存非零但本轮格子都到达了规划边缘 → 探测写验证能否缩回
            // （菜单栏改自动隐藏等设置变化后自愈）。
            if let probeFrame = TerminalGridPlanner.cells(
                visibleFrame: baseVisible,
                spec: .init(rows: 1, cols: 1, gap: 0)
            ).first, let probeID = createdWindowIDs.first {
                // B313：yabai fork 原语下放窗口作业队列（详见文件头注记）
                _ = await env.placeWindow(probeID, probeFrame, op)
                if let actual = readbackFrames().first ?? nil {
                    let probed = DisplayWorkArea.probedInsets(probeTarget: probeFrame, actual: actual, learned: learnedInsets)
                    if probed != learnedInsets {
                        insets = probed
                        env.storeWorkArea(insets, gridDisplayID)
                        log("[TerminalGrid] createGrid work-area probe shrunk", fields: [
                            "op": op,
                            "top": "\(insets.top)",
                            "left": "\(insets.left)"
                        ])
                    }
                }
            }
        }
        if insets != learnedInsets {
            planningFrame = DisplayWorkArea.plannedFrame(visibleFrame: baseVisible, insets: insets)
            frames = TerminalGridPlanner.cells(
                visibleFrame: planningFrame,
                spec: .init(rows: rows, cols: cols, gap: env.gap())
            )
            for (index, windowID) in createdWindowIDs.enumerated() where index < frames.count {
                let targetFrame = frames[index]
                _ = await env.placeWindow(windowID, targetFrame, op)
            }
        }

        // 收敛复核（多轮有界 settle）：逐格摆放各允许 ≤10px 残余漂移，相邻格累积成
        // 肉眼可见的缝（用户反馈"格子间空隙很大"）。单次 CGWindowList 快照全量回读，
        // 偏离 >4px 的格子用 placeWindow 直写纠偏。Terminal 新建窗的 AX 引用懒注册
        // （yabai could not locate，2026-09-12 冷启动真机实测六窗纠偏整批空转）——
        // 多轮重纠直到全部收敛，20s 时间预算封顶（placeWindow 内部自带重试，轮数
        // 不封时间会拖到分钟级）；iTerm2 等已注册终端一轮即齐（多花一次快照）。
        var totalReCorrected = 0
        var lastUnconverged = 0
        var settleRounds = 0
        let settleDeadline = env.now().addingTimeInterval(20)
        while true {
            settleRounds += 1
            let recheckEntries = env.cgWindowListAll()
            var roundCorrected = 0
            lastUnconverged = 0
            for (frame, windowID) in zip(frames, createdWindowIDs) {
                guard let actual = recheckEntries.first(where: { $0.windowID == windowID })?.bounds,
                      !CoordinateKit.isFrameConverged(actual: actual, target: frame, tolerance: 4) else {
                    continue
                }
                lastUnconverged += 1
                if await env.placeWindow(windowID, frame, op) {
                    roundCorrected += 1
                }
            }
            totalReCorrected += roundCorrected
            if lastUnconverged == 0 || env.now() >= settleDeadline {
                if totalReCorrected > 0 || lastUnconverged > 0 {
                    log("[TerminalGrid] createGrid convergence recheck", fields: [
                        "op": op,
                        "reCorrected": String(totalReCorrected),
                        "rounds": String(settleRounds),
                        "unconverged": String(lastUnconverged)
                    ])
                }
                break
            }
            await env.sleepNanos(2_500_000_000)
        }

        // Space 投递：AppleScript 建窗可能落进终端 app 自己的活跃 space 而非当前
        // 可见 space（真机实证 2026-09-06：视角在 Space 5，iTerm2 把 6 窗全部建进
        // 不可见的 Space 4）。逐窗校验，错的走「泊到另一屏 → 写回目标格位」跨屏
        // 往返投递（yabai --space/--sticky 在本机 v7 无 SA 环境静默失效，不可用）。
        let delivery = await env.deliverCells(createdWindowIDs, frames, screen, op)

        // 快照记录最终 frame（保留区学习可能已整体重排）
        for index in cells.indices where index < frames.count {
            cells[index].x = frames[index].origin.x
            cells[index].y = frames[index].origin.y
            cells[index].width = frames[index].width
            cells[index].height = frames[index].height
        }

        // Terminal.app：回填 tty（AppleScript window id == CGWindowNumber）
        if appBundleID == "com.apple.Terminal" {
            let ttyMap = await env.terminalTTYMap()
            for index in cells.indices where index < createdWindowIDs.count {
                cells[index].ttyPath = ttyMap[createdWindowIDs[index]]
            }
        }

        let name = "\(rows)×\(cols) 网格 " + Self.dateFormatter.string(from: Date())
        let snapshot = TerminalGridSnapshot(
            name: name,
            appBundleID: appBundleID,
            displayID: env.cgDisplayID(screen) ?? 0,
            displayYabaiIndex: env.exactYabaiDisplayIndex(screen),
            rows: rows,
            cols: cols,
            cells: cells,
            launchCommand: launchCommand.isEmpty ? nil : launchCommand
        )
        store.upsert(snapshot)
        log("[TerminalGrid] createGrid done", fields: [
            "op": op, "windows": String(createdWindowIDs.count), "snapshot": snapshot.id
        ])
        let targetSpaceIndex: Int? = {
            if case .displaySpace(_, let idx) = GridTargetCode.parse(env.target()) ?? .main {
                return idx
            }
            return nil
        }()
        // 位置标签诚实化：显式选了工作区时回显用户选择（配合投递结果注记），
        // 只有非显式目标才回显实际可见 space——旧实现回显「实际可见」会把
        // "视角切到了 5 但窗口全落 4" 的失败伪装成成功。
        let whereLabel: String
        if let targetSpaceIndex {
            whereLabel = "「\(screen.localizedName)」 · Space \(targetSpaceIndex)"
        } else {
            let visibleSpace = await env.activeSpaceIndex(screen)
            whereLabel = "「\(screen.localizedName)」" + (visibleSpace.map { " · Space \($0)" } ?? "")
        }
        var notes = [screenNote, spaceNote].compactMap { $0 }
        if let targetSpaceIndex {
            let undelivered = createdWindowIDs.count - delivery.delivered
            if delivery.parkingUnavailable {
                notes.append("本机只有一块显示器，无法投递到 Space \(targetSpaceIndex)，窗口落在该屏当前工作区")
            } else if undelivered > 0 {
                notes.append("有 \(undelivered) 窗未能送达 Space \(targetSpaceIndex)（终端将其建在了其它工作区），可手动移动或重新创建")
            }
        }
        let noteSuffix = notes.isEmpty ? "" : "；" + notes.joined(separator: "；")
        return OperationResult(ok: true, message: "已创建 \(rows)×\(cols) 网格（\(whereLabel)）并保存快照「\(name)」\(noteSuffix)")
    }

    // MARK: 辅助

    /// 设置页快照列表刷新入口
    func snapshotsForRefresh() -> [TerminalGridSnapshot] {
        store.snapshots()
    }

    func removeSnapshot(id: String) {
        store.remove(id: id)
    }

    static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter
    }()
}
