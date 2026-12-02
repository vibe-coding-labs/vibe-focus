import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerTerminalGridCreateSeamTests.swift — B333：createGrid 全链直测。
// 靶：TerminalGridController.createGrid（TerminalGridCreateEnvironment 注入）——
// 屏幕/终端解析短路、实例守卫拒绝、规划失败、逐格建窗失败消息、纠偏计数、
// 保留区学习重排、探测收缩、收敛多轮/超时封顶、Space 投递注记、Terminal tty 回填、
// 快照落库/刷新/删除。零 osascript fork、零 yabai、零真实等待、零生产偏好写入。

final class GridCreateSeamState: @unchecked Sendable {
    var screenAvailable = true
    var screenNote: String?
    var appBundleID: String? = "com.googlecode.iterm2"
    var refusal: String?
    var spaceNote: String?
    var plan = ScreenWorkArea.Plan(
        visibleFrame: CGRect(x: 0, y: 0, width: 1200, height: 800),
        displayID: 42,
        learnedInsets: .zero,
        planningFrame: CGRect(x: 0, y: 0, width: 1200, height: 800)
    )
    /// 逐格建窗结果；index 越界或 nil → 该格失败。
    var cellIDs: [UInt32?] = []
    var correctedFlags: [Bool] = []
    var createCalls: [(app: String, command: String?, frame: CGRect, op: String, excluding: Set<UInt32>)] = []
    var failureDetail = "osascript 超时"
    /// cgWindowListAll 逐次消费队列；耗尽后回落 windowEntries。
    var entriesQueue: [[CGWindowEntry]] = []
    var windowEntries: [CGWindowEntry] = []
    var entriesCalls = 0
    var placeCalls: [(windowID: UInt32, frame: CGRect, op: String)] = []
    var placeResult = true
    var storedInsets: [(insets: WorkAreaInsets, displayID: UInt32)] = []
    var delivery: (attempted: Int, delivered: Int, parkingUnavailable: Bool) = (0, 0, false)
    var ttyMap: [UInt32: String] = [:]
    var yabaiDisplayIndex: Int? = 2
    var visibleSpace: Int? = 5
    var displayID: UInt32? = 42
    /// now() 逐次消费的时钟偏移（秒，相对固定基准）；耗尽后停在基准。
    var clockOffsets: [TimeInterval] = []
    var nowCalls = 0
    var sleeps: [UInt64] = []
    var targetCode = "main"
    var launchCommand = ""
    var gap: CGFloat = 0
    var rows = 2
    var cols = 2

    func nextEntries() -> [CGWindowEntry] {
        defer { entriesCalls += 1 }
        if entriesCalls < entriesQueue.count { return entriesQueue[entriesCalls] }
        return windowEntries
    }

    func now() -> Date {
        let base = Date(timeIntervalSince1970: 1_000_000)
        defer { nowCalls += 1 }
        if nowCalls < clockOffsets.count { return base.addingTimeInterval(clockOffsets[nowCalls]) }
        return base
    }
}

extension RunnerHarness {

    /// async 桥接：Task + 短片泵（与本目录既有 seam 测试同法）。
    private func runMainActorWait<T>(_ block: @escaping @MainActor () async -> T) -> T? {
        let box = SendableBox<T>()
        let sem = DispatchSemaphore(value: 0)
        Task { @MainActor in
            box.value = await block()
            sem.signal()
        }
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline {
            if sem.wait(timeout: .now() + 0.05) == .success { break }
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        return box.value
    }

    private func gridEntry(_ windowID: UInt32, _ rect: CGRect) -> CGWindowEntry {
        CGWindowEntry(from: [
            kCGWindowNumber as String: windowID,
            kCGWindowOwnerPID as String: pid_t(0),
            kCGWindowBounds as String: [
                "X": rect.origin.x, "Y": rect.origin.y,
                "Width": rect.width, "Height": rect.height
            ],
            kCGWindowIsOnscreen as String: true
        ])!
    }

    private func gridFrame(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: x, y: y, width: w, height: h)
    }

    /// 与生产同构的注入环境：所有 I/O 走 state，主线程内同步消费。
    private func makeGridCreateEnv(
        screen: NSScreen,
        state: GridCreateSeamState,
        controller: TerminalGridController
    ) -> TerminalGridCreateEnvironment {
        TerminalGridCreateEnvironment(
            resolveTargetScreen: {
                state.screenAvailable ? (screen: screen, note: state.screenNote) : nil
            },
            resolveAppBundleID: { state.appBundleID },
            instanceRefusal: { _ in state.refusal },
            focusTargetSpace: { _, _ in state.spaceNote },
            planWorkArea: { _ in state.plan },
            createCell: { app, command, frame, op, excluding in
                let index = state.createCalls.count
                state.createCalls.append((app, command, frame, op, excluding))
                guard index < state.cellIDs.count, let id = state.cellIDs[index] else {
                    controller.lastScriptError = state.failureDetail
                    return (cgWindowID: nil, corrected: false, appleScriptID: nil)
                }
                let corrected = index < state.correctedFlags.count ? state.correctedFlags[index] : false
                return (cgWindowID: id, corrected: corrected, appleScriptID: nil)
            },
            cgWindowListAll: { state.nextEntries() },
            placeWindow: { windowID, frame, op in
                state.placeCalls.append((windowID, frame, op))
                return state.placeResult
            },
            storeWorkArea: { insets, displayID in
                state.storedInsets.append((insets, displayID))
            },
            deliverCells: { _, _, _, _ in state.delivery },
            terminalTTYMap: { state.ttyMap },
            exactYabaiDisplayIndex: { _ in state.yabaiDisplayIndex },
            activeSpaceIndex: { _ in state.visibleSpace },
            cgDisplayID: { _ in state.displayID },
            now: { state.now() },
            sleepNanos: { state.sleeps.append($0) },
            rows: { state.rows },
            cols: { state.cols },
            gap: { state.gap },
            launchCommand: { state.launchCommand },
            target: { state.targetCode }
        )
    }

    /// 临时库 + 控制器；返回 (controller, store, cleanup)。
    private func makeGridCreateFixture() -> (TerminalGridController, TerminalGridStore, () -> Void) {
        let dir = NSTemporaryDirectory() + "/grid-create-seam-" + UUID().uuidString
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let store = TerminalGridStore(store: WindowStateStore(dbPath: dir + "/grid.db"))
        let controller = TerminalGridController(store: store)
        return (controller, store, { try? FileManager.default.removeItem(atPath: dir) })
    }

    /// 2×2 成功夹具的公共默认值。
    private func fillGridCreateSuccessDefaults(_ state: GridCreateSeamState, ids: [UInt32]) {
        state.cellIDs = ids.map { Optional($0) }
        let frames = [
            gridFrame(0, 0, 600, 400), gridFrame(600, 0, 600, 400),
            gridFrame(0, 400, 600, 400), gridFrame(600, 400, 600, 400)
        ]
        state.windowEntries = zip(ids, frames).map { gridEntry($0, $1) }
        state.delivery = (attempted: ids.count, delivered: ids.count, parkingUnavailable: false)
    }

    func runTerminalGridCreateSeamTests() {
        guard let screen = NSScreen.main else {
            check("gridCreate: 无屏幕环境（诚实跳过）", true)
            return
        }

        // 0. 生产环境工厂：可组装、纯读取闭包可用（不执行任何 fork/写）。
        do {
            let (controller, _, cleanup) = makeGridCreateFixture()
            defer { cleanup() }
            let prod = TerminalGridController.productionEnvironment(for: controller)
            check("gridCreate: 生产环境工厂可组装且 now 闭包可用",
                  prod.now() > Date(timeIntervalSince1970: 0))
            // 纯读取闭包逐个打穿（屏幕/偏好/CG 查询，零 fork、零写）。
            let plan = prod.planWorkArea(screen)
            check("gridCreate: 生产 planWorkArea 返回规划帧",
                  plan.planningFrame.width > 0)
            if let resolved = prod.resolveTargetScreen() {
                check("gridCreate: 生产 resolveTargetScreen 命中实屏",
                      resolved.screen.frame.width > 0)
            } else {
                check("gridCreate: 生产 resolveTargetScreen 可返回 nil", true)
            }
            check("gridCreate: 生产偏好读取闭包可用",
                  prod.rows() >= 1 && prod.cols() >= 1 && prod.gap() >= 0
                  && !prod.target().isEmpty)
            check("gridCreate: 生产 cgDisplayID 可解析",
                  prod.cgDisplayID(screen) != nil)
            _ = prod.launchCommand()
            _ = prod.cgWindowListAll()
            _ = prod.resolveAppBundleID()
            _ = prod.instanceRefusal("com.vibefocus.nonexistent.test")
            _ = prod.exactYabaiDisplayIndex(screen)
            check("gridCreate: 生产只读查询闭包全部可调用", true)

            // 0′. 生产异步闭包体（B373）：零时长睡眠 + 可见工作区探测
            //（yabai 查询失败 → nil 降级；只读 fork，零窗口动作）。
            _ = runMainActorWait { await prod.sleepNanos(0) }
            check("gridCreate: 生产 sleepNanos 零时长可调用", true)
            let probe: (completed: Bool, index: Int?)? = runMainActorWait {
                (completed: true, index: await prod.activeSpaceIndex(screen))
            }
            // 托管 runner 无 yabai：查询失败 → nil 是合法降级；completed 区分
            // 「跑完返回 nil」与「等待超时」。
            check("gridCreate: 生产 activeSpaceIndex 异步探测完成（yabai 缺席 nil 合法）",
                  probe?.completed == true && ((probe?.index).map { $0 >= 0 } ?? true))
        }

        // 1. 成功路径：2×2、无纠偏、一轮收敛 → 快照/消息/调用序。
        do {
            let (controller, store, cleanup) = makeGridCreateFixture()
            defer { cleanup() }
            let state = GridCreateSeamState()
            fillGridCreateSuccessDefaults(state, ids: [101, 102, 103, 104])
            let env = makeGridCreateEnv(screen: screen, state: state, controller: controller)
            let result = runMainActorWait {
                await controller.createGrid(rowsOverride: 2, colsOverride: 2, environment: env)
            }
            check("gridCreate: 成功返回 ok 与网格文案",
                  result?.ok == true && (result?.message.contains("已创建 2×2 网格") ?? false))
            check("gridCreate: 消息回显可见 Space 与快照名",
                  (result?.message.contains("Space 5") ?? false)
                  && (result?.message.contains("并保存快照") ?? false))
            check("gridCreate: 逐格建窗四次且 excluding 递增",
                  state.createCalls.count == 4
                  && state.createCalls[3].excluding == Set<UInt32>([101, 102, 103]))
            check("gridCreate: 无纠偏/无重排/无睡眠",
                  state.placeCalls.isEmpty && state.storedInsets.isEmpty && state.sleeps.isEmpty)
            let snapshots = store.snapshots()
            check("gridCreate: 快照落库四格与显示信息",
                  snapshots.count == 1
                  && snapshots.first?.cells.count == 4
                  && snapshots.first?.displayID == 42
                  && snapshots.first?.displayYabaiIndex == 2
                  && snapshots.first?.appBundleID == "com.googlecode.iterm2")
            check("gridCreate: 快照格子记录最终 frame",
                  snapshots.first?.cells.first?.x == 0
                  && snapshots.first?.cells.first?.width == 600)
        }

        // 2. 屏幕解析失败：不进入任何 I/O。
        do {
            let (controller, _, cleanup) = makeGridCreateFixture()
            defer { cleanup() }
            let state = GridCreateSeamState()
            state.screenAvailable = false
            let env = makeGridCreateEnv(screen: screen, state: state, controller: controller)
            let result = runMainActorWait {
                await controller.createGrid(environment: env)
            }
            check("gridCreate: 屏幕解析失败短路",
                  result?.ok == false && result?.message == "无法确定目标显示器"
                  && state.createCalls.isEmpty)
        }

        // 3. 终端不可用短路。
        do {
            let (controller, _, cleanup) = makeGridCreateFixture()
            defer { cleanup() }
            let state = GridCreateSeamState()
            state.appBundleID = nil
            let env = makeGridCreateEnv(screen: screen, state: state, controller: controller)
            let result = runMainActorWait {
                await controller.createGrid(environment: env)
            }
            check("gridCreate: 终端应用不可用短路",
                  result?.ok == false && result?.message == "终端应用不可用（Terminal/iTerm2）")
        }

        // 4. 实例守卫拒绝：消息原样带回。
        do {
            let (controller, _, cleanup) = makeGridCreateFixture()
            defer { cleanup() }
            let state = GridCreateSeamState()
            state.refusal = "检测到多个 iTerm2 实例，拒绝建窗"
            let env = makeGridCreateEnv(screen: screen, state: state, controller: controller)
            let result = runMainActorWait {
                await controller.createGrid(environment: env)
            }
            check("gridCreate: 实例守卫拒绝短路",
                  result?.ok == false && result?.message == state.refusal
                  && state.createCalls.isEmpty)
        }

        // 5. 规划失败（可视区为零 → cells 为空）。
        do {
            let (controller, _, cleanup) = makeGridCreateFixture()
            defer { cleanup() }
            let state = GridCreateSeamState()
            state.plan = ScreenWorkArea.Plan(
                visibleFrame: .zero, displayID: 42,
                learnedInsets: .zero, planningFrame: .zero)
            let env = makeGridCreateEnv(screen: screen, state: state, controller: controller)
            let result = runMainActorWait {
                await controller.createGrid(rowsOverride: 2, colsOverride: 2, environment: env)
            }
            check("gridCreate: 规划失败短路",
                  result?.ok == false && result?.message == "网格规划失败（屏幕可视区异常）"
                  && state.createCalls.isEmpty)
        }

        // 6. 第 2 格建窗失败：消息带失败索引与已建数，且用 lastScriptError 作 detail。
        do {
            let (controller, _, cleanup) = makeGridCreateFixture()
            defer { cleanup() }
            let state = GridCreateSeamState()
            state.cellIDs = [201, nil, 203, 204]
            state.failureDetail = "osascript 超时"
            let env = makeGridCreateEnv(screen: screen, state: state, controller: controller)
            let result = runMainActorWait {
                await controller.createGrid(rowsOverride: 2, colsOverride: 2, environment: env)
            }
            check("gridCreate: 建窗失败带索引/已建数/detail",
                  result?.ok == false
                  && (result?.message.contains("osascript 超时") ?? false)
                  && state.createCalls.count == 2)
        }

        // 7. 纠偏计数 + 学习重排：实际落点整体下移 25px → 学到 top=25、写缓存并重排。
        do {
            let (controller, store, cleanup) = makeGridCreateFixture()
            defer { cleanup() }
            let state = GridCreateSeamState()
            fillGridCreateSuccessDefaults(state, ids: [301, 302, 303, 304])
            state.correctedFlags = [true, false, true, false]
            state.windowEntries = [
                gridEntry(301, gridFrame(0, 25, 600, 400)),
                gridEntry(302, gridFrame(600, 25, 600, 400)),
                gridEntry(303, gridFrame(0, 425, 600, 400)),
                gridEntry(304, gridFrame(600, 425, 600, 400))
            ]
            // 重排后的收敛复核：先空一轮（强制一次纠偏），随后时钟越过 20s 预算。
            state.entriesQueue = [state.windowEntries, [], []]
            state.clockOffsets = [0, 21]
            let env = makeGridCreateEnv(screen: screen, state: state, controller: controller)
            let result = runMainActorWait {
                await controller.createGrid(rowsOverride: 2, colsOverride: 2, environment: env)
            }
            check("gridCreate: 学习到 top=25 并写缓存",
                  result?.ok == true
                  && state.storedInsets.count == 1
                  && state.storedInsets.first?.insets.top == 25
                  && state.storedInsets.first?.displayID == 42)
            check("gridCreate: 学习后整体重排写窗",
                  state.placeCalls.count >= 4
                  && state.placeCalls.contains { $0.windowID == 301 })
            check("gridCreate: 快照仍落库（重排后）", store.snapshots().count == 1)
        }

        // 8. 探测收缩：已学 top=25，本轮实际到达 y=10 → 探测证明可缩回并重排。
        do {
            let (controller, _, cleanup) = makeGridCreateFixture()
            defer { cleanup() }
            let state = GridCreateSeamState()
            let learned = WorkAreaInsets(top: 25, left: 0, bottom: 0, right: 0)
            let baseVisible = gridFrame(0, 0, 1200, 800)
            let planning = DisplayWorkArea.plannedFrame(visibleFrame: baseVisible, insets: learned)
            state.plan = ScreenWorkArea.Plan(
                visibleFrame: baseVisible, displayID: 42,
                learnedInsets: learned, planningFrame: planning)
            state.cellIDs = [401, 402, 403, 404]
            let plannedFrames = TerminalGridPlanner.cells(
                visibleFrame: planning, spec: .init(rows: 2, cols: 2, gap: 0))
            let plannedEntries = zip([401, 402, 403, 404] as [UInt32], plannedFrames)
                .map { gridEntry($0, $1) }
            let probeEntry = [gridEntry(401, gridFrame(0, 10, 1200, 800))]
            state.entriesQueue = [plannedEntries, probeEntry, [], []]
            state.clockOffsets = [0, 21]
            let env = makeGridCreateEnv(screen: screen, state: state, controller: controller)
            let result = runMainActorWait {
                await controller.createGrid(rowsOverride: 2, colsOverride: 2, environment: env)
            }
            check("gridCreate: 探测收缩写回 top=10",
                  result?.ok == true
                  && state.storedInsets.count == 1
                  && state.storedInsets.first?.insets.top == 10)
            check("gridCreate: 探测写针对首窗",
                  state.placeCalls.contains { $0.windowID == 401 })
        }

        // 9a. 收敛多轮：首轮未收敛 → 睡 2.5s；次轮收敛即止。
        // 注意：CGWindowList 里缺失的窗口按「无偏移证据」跳过，不算未收敛；
        // 未收敛必须提供实际 frame（偏移 > 4px）。
        do {
            let (controller, _, cleanup) = makeGridCreateFixture()
            defer { cleanup() }
            let state = GridCreateSeamState()
            fillGridCreateSuccessDefaults(state, ids: [501, 502, 503, 504])
            let converged = state.windowEntries
            let offset = [
                gridEntry(501, gridFrame(0, 20, 600, 400)),
                gridEntry(502, gridFrame(600, 20, 600, 400)),
                gridEntry(503, gridFrame(0, 420, 600, 400)),
                gridEntry(504, gridFrame(600, 420, 600, 400))
            ]
            // 第一次回读是学习判定（收敛 → 不学习），随后两轮 settle。
            state.entriesQueue = [converged, offset, converged]
            state.clockOffsets = [0, 0, 0]
            let env = makeGridCreateEnv(screen: screen, state: state, controller: controller)
            let result = runMainActorWait {
                await controller.createGrid(rowsOverride: 2, colsOverride: 2, environment: env)
            }
            check("gridCreate: 未收敛一轮后纠偏并再收敛",
                  result?.ok == true
                  && state.sleeps == [2_500_000_000]
                  && state.placeCalls.count == 4)
        }

        // 9b. 收敛超时封顶：时钟越过 20s 预算 → 不再睡眠，如实结束。
        do {
            let (controller, _, cleanup) = makeGridCreateFixture()
            defer { cleanup() }
            let state = GridCreateSeamState()
            fillGridCreateSuccessDefaults(state, ids: [601, 602, 603, 604])
            let converged = state.windowEntries
            let offset = [
                gridEntry(601, gridFrame(0, 20, 600, 400)),
                gridEntry(602, gridFrame(600, 20, 600, 400)),
                gridEntry(603, gridFrame(0, 420, 600, 400)),
                gridEntry(604, gridFrame(600, 420, 600, 400))
            ]
            state.entriesQueue = [converged, offset]
            state.clockOffsets = [0, 21]
            let env = makeGridCreateEnv(screen: screen, state: state, controller: controller)
            let result = runMainActorWait {
                await controller.createGrid(rowsOverride: 2, colsOverride: 2, environment: env)
            }
            check("gridCreate: 收敛超时封顶不睡眠",
                  result?.ok == true && state.sleeps.isEmpty
                  && state.placeCalls.count == 4)
        }

        // 10. Terminal 回填 tty；iTerm2 不读 tty。
        do {
            let (controller, store, cleanup) = makeGridCreateFixture()
            defer { cleanup() }
            let state = GridCreateSeamState()
            state.appBundleID = "com.apple.Terminal"
            fillGridCreateSuccessDefaults(state, ids: [701, 702, 703, 704])
            state.ttyMap = [701: "/dev/ttys001", 703: "/dev/ttys003"]
            let env = makeGridCreateEnv(screen: screen, state: state, controller: controller)
            _ = runMainActorWait {
                await controller.createGrid(rowsOverride: 2, colsOverride: 2, environment: env)
            }
            let cells = store.snapshots().first?.cells ?? []
            check("gridCreate: Terminal 回填 tty（命中/未命中两臂）",
                  cells.first?.ttyPath == "/dev/ttys001"
                  && cells[1].ttyPath == nil
                  && cells[2].ttyPath == "/dev/ttys003")
        }

        // 11. 显式 Space 目标：whereLabel 回显 Space；泊位缺失/未送达两路注记。
        do {
            let (controller, _, cleanup) = makeGridCreateFixture()
            defer { cleanup() }
            let state = GridCreateSeamState()
            fillGridCreateSuccessDefaults(state, ids: [801, 802, 803, 804])
            state.targetCode = "d42s5"
            state.delivery = (attempted: 4, delivered: 0, parkingUnavailable: true)
            let env = makeGridCreateEnv(screen: screen, state: state, controller: controller)
            let result = runMainActorWait {
                await controller.createGrid(rowsOverride: 2, colsOverride: 2, environment: env)
            }
            check("gridCreate: 单屏泊位缺失注记",
                  result?.ok == true
                  && (result?.message.contains("Space 5") ?? false)
                  && (result?.message.contains("无法投递到 Space 5") ?? false))

            let state2 = GridCreateSeamState()
            fillGridCreateSuccessDefaults(state2, ids: [811, 812, 813, 814])
            state2.targetCode = "d42s5"
            state2.delivery = (attempted: 4, delivered: 2, parkingUnavailable: false)
            let env2 = makeGridCreateEnv(screen: screen, state: state2, controller: controller)
            let result2 = runMainActorWait {
                await controller.createGrid(rowsOverride: 2, colsOverride: 2, environment: env2)
            }
            check("gridCreate: 部分未送达注记",
                  result2?.ok == true
                  && (result2?.message.contains("有 2 窗未能送达 Space 5") ?? false))
        }

        // 12. 快照列表刷新与删除。
        do {
            let (controller, store, cleanup) = makeGridCreateFixture()
            defer { cleanup() }
            let state = GridCreateSeamState()
            fillGridCreateSuccessDefaults(state, ids: [901, 902, 903, 904])
            let env = makeGridCreateEnv(screen: screen, state: state, controller: controller)
            _ = runMainActorWait {
                await controller.createGrid(rowsOverride: 2, colsOverride: 2, environment: env)
            }
            let listed = controller.snapshotsForRefresh()
            check("gridCreate: snapshotsForRefresh 返回落库快照",
                  listed.count == 1 && store.snapshots().count == 1)
            if let id = listed.first?.id {
                controller.removeSnapshot(id: id)
            }
            check("gridCreate: removeSnapshot 删除落库快照",
                  controller.snapshotsForRefresh().isEmpty && store.snapshots().isEmpty)
        }
    }
}
