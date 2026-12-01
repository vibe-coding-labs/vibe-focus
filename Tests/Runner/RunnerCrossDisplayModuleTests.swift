import AppKit
import ApplicationServices
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerCrossDisplayModuleTests.swift
// 靶：主屏 ⇄ 副屏切换的**模块级组合**行为。此前的套件逐函数锁定决策表/纯几何/
// 单条路径；本文件把真实模块按生产调用顺序串起来，锁定模块之间的接缝：
//   A. 屏拓扑 → Quartz/Cocoa 换算 → 窗口归属（ScreenGeometry + CoordinateKit）
//   B. 屏拓扑 × 尺寸关系 → 写序 → 两段中间态归属（FrameConvergence + ScreenGeometry）
//   C. 写序 → 真实两段执行 → 收敛/不收敛（FrameWriteExecutor 驱动可控窗口服务器）
//   D. move_to_main 管线 → 残窗回滚决策 → 写入执行器回写原帧（MoveToMainPipeline +
//      MoveRollbackPlan + FrameWriteExecutor）
//   E. restore 决策 → 路由 → 真实动作（decideRestore → route → moveToMainScreen /
//      moveStuckWindowToSecondaryScreen / maximizeFocusedWindowOnSingleDisplay）
//
// 为什么 UI 逻辑也能这样测：跨屏切换的「UI」部分其实由三层非 UI 事实构成——
// 纯几何（帧归属/写序）、纯决策（restore 路由/回滚）、注入缝后的执行编排
// （ToggleRoutesEnvironment / MoveToMainPipeline.Deps / FrameWriteExecutor.Deps）。
// 本文件对前两层做穷尽断言，对第三层注入可控服务器跑真实编排，因此窗口在
// 主/副屏之间「怎么走、先改尺寸还是先移动、失败后回到哪」全部可在无窗口环境
// 断言。真机只剩 AX/yabai 的物理生效，由 E2E 域兜底（见豁免台账 C1–C7）。

/// 可控窗口服务器：写入立即生效（或按 resizeMode 模拟尺寸写不生效），并记录每次写入。
final class XDWindowServer: @unchecked Sendable {
    var frame: CGRect
    var writes: [(segment: String, frame: CGRect)] = []
    /// "apply" = 尺寸写生效；"ignore" = 模拟窗口拒绝尺寸写（验证执行器不谎报收敛）。
    var resizeMode = "apply"

    init(frame: CGRect) { self.frame = frame }

    func move(to origin: CGPoint) {
        frame.origin = origin
        writes.append((segment: "move", frame: frame))
    }

    func resize(to size: CGSize) {
        if resizeMode == "apply" { frame.size = size }
        writes.append((segment: "resize", frame: frame))
    }
}

final class XDEventLog: @unchecked Sendable {
    var events: [String] = []
    var sourceVisible: CGRect?
}

final class XDSaveBox: @unchecked Sendable {
    var calls = 0
    var orig: CGRect?
    var target: CGRect?
    var displayIndex: Int?
}

/// toggle 路由动作的假宿主（与 RunnerToggleRoutesSeamTests 同构，但本文件自包含，
/// 便于模块级套件独立演进）。
final class XDRouteState: @unchecked Sendable {
    var axTrusted = true
    var identity: WindowIdentity? = WindowIdentity(
        windowID: 8101, pid: 4242, bundleIdentifier: "com.apple.Terminal",
        appName: "Terminal", windowNumber: 8101, title: "t")
    var identityCalls = 0
    var pipelineCalls = 0
    var pipelineArgs: [(windowID: UInt32, ax: AXUIElement?, orig: CGRect?)] = []
    var pipelineResult = true
    var focusCalls = 0
    var moveCalls: [(windowID: UInt32, frame: CGRect, stage: String)] = []
    var moveResult = true
    var sourceFrames: [CGRect?] = []
    var floatCalls = 0
    var savedRecords: [(windowID: UInt32, orig: CGRect, target: CGRect, displayIndex: Int?)] = []
    var notifyCalls = 0
    var bounds = CGRect(x: 0, y: 0, width: 900, height: 700)
    var windowInfo: YabaiWindowInfo? = YabaiWindowInfo(
        id: 8101, pid: 4242, app: "Terminal", title: "t",
        space: 1, display: 1,
        frame: YabaiWindowInfo.Frame(x: 0, y: 0, w: 900, h: 700),
        isFloatingRaw: false, hasAXReferenceRaw: true)
    var spaces: [YabaiSpaceInfo] = [
        YabaiSpaceInfo(id: 1, index: 1, display: 1, isVisible: true),
        YabaiSpaceInfo(id: 2, index: 2, display: 2, isVisible: true),
    ]

    func resetForAction() {
        axTrusted = true
        identity = WindowIdentity(
            windowID: 8101, pid: 4242, bundleIdentifier: "com.apple.Terminal",
            appName: "Terminal", windowNumber: 8101, title: "t")
        identityCalls = 0
        pipelineCalls = 0
        pipelineArgs = []
        pipelineResult = true
        focusCalls = 0
        moveCalls = []
        moveResult = true
        sourceFrames = []
        floatCalls = 0
        savedRecords = []
        notifyCalls = 0
        bounds = CGRect(x: 0, y: 0, width: 900, height: 700)
        windowInfo = YabaiWindowInfo(
            id: 8101, pid: 4242, app: "Terminal", title: "t",
            space: 1, display: 1,
            frame: YabaiWindowInfo.Frame(x: 0, y: 0, w: 900, h: 700),
            isFloatingRaw: false, hasAXReferenceRaw: true)
        spaces = [
            YabaiSpaceInfo(id: 1, index: 1, display: 1, isVisible: true),
            YabaiSpaceInfo(id: 2, index: 2, display: 2, isVisible: true),
        ]
    }
}

extension RunnerHarness {
    func runCrossDisplayModuleTests() {
        crossDisplayGeometryComposition()
        crossDisplayWriteOrderComposition()
        crossDisplayExecutorComposition()
        crossDisplayPipelineRollbackComposition()
        crossDisplayDecisionRouteActionComposition()
    }

    // MARK: - A. 屏拓扑 → 坐标换算 → 归属

    private func crossDisplayGeometryComposition() {
        let primary = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let right = CGRect(x: 1728, y: 0, width: 2560, height: 1440)
        let left = CGRect(x: -2560, y: 0, width: 2560, height: 1440)
        let above = CGRect(x: 0, y: 1117, width: 2560, height: 1440)
        let below = CGRect(x: 0, y: -1440, width: 2560, height: 1440)
        let h = primary.height

        let g2 = ScreenGeometry(cocoaFrames: [primary, right])
        check("xdMod A1: 主屏下标取 origin==.zero（不是数组首元素）", g2.primaryIndex == 0)
        check("xdMod A2: 主屏整屏（与副屏共边）归主屏", g2.index(containingCocoa: primary) == 0)
        check("xdMod A3: 右侧副屏整屏归副屏", g2.index(containingCocoa: right) == 1)
        check("xdMod A4: 仅共边矩形不命中任何屏",
              g2.index(containingCocoa: CGRect(x: 1728, y: 1440, width: 100, height: 100)) == nil)
        check("xdMod A5: 跨屏窗口按中心归属（不被相交的屏序抢走）",
              g2.index(containingCocoa: CGRect(x: 1628, y: 100, width: 400, height: 400)) == 1)

        let g2r = ScreenGeometry(cocoaFrames: [right, primary])
        check("xdMod A6: 数组顺序颠倒时主屏仍按 origin 定位", g2r.primaryIndex == 1)
        check("xdMod A7: 数组顺序颠倒时副屏归属不变", g2r.index(containingCocoa: right) == 0)
        check("xdMod A8: 数组顺序颠倒时主屏归属不变", g2r.index(containingCocoa: primary) == 1)

        check("xdMod A9: 负坐标左侧副屏归属正确",
              ScreenGeometry(cocoaFrames: [primary, left]).index(containingCocoa: left) == 1)
        check("xdMod A10: 上方副屏归属正确",
              ScreenGeometry(cocoaFrames: [primary, above]).index(containingCocoa: above) == 1)
        check("xdMod A11: 下方副屏归属正确",
              ScreenGeometry(cocoaFrames: [primary, below]).index(containingCocoa: below) == 1)

        let rightQuartz = CoordinateKit.quartzRect(fromCocoa: right, primaryHeight: h)
        check("xdMod A12: Cocoa→Quartz→Cocoa 往返不变",
              CoordinateKit.cocoaRect(fromQuartz: rightQuartz, primaryHeight: h) == right)
        check("xdMod A13: Quartz 帧归属与 Cocoa 帧一致",
              g2.index(containingQuartz: rightQuartz, primaryHeight: h) == 1)
        check("xdMod A14: CoordinateKit.screenIndex 与 ScreenGeometry 同源同解",
              CoordinateKit.screenIndex(containingQuartz: rightQuartz, primaryHeight: h,
                                         screenFrames: [primary, right]) == 1)

        let g3 = ScreenGeometry(cocoaFrames: [primary, right, above])
        check("xdMod A15: 三屏 L 型右屏=1", g3.index(containingCocoa: right) == 1)
        check("xdMod A16: 三屏 L 型上屏=2", g3.index(containingCocoa: above) == 2)
        check("xdMod A17: 三屏 L 型主屏=0", g3.index(containingCocoa: primary) == 0)
    }

    // MARK: - B. 写序矩阵：拓扑 × 尺寸 → 段序 → 中间态

    private func crossDisplayWriteOrderComposition() {
        let primary = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let primaryVisible = CGRect(x: 0, y: 0, width: 1728, height: 1083)
        let right = CGRect(x: 1728, y: 0, width: 2560, height: 1440)
        let left = CGRect(x: -2560, y: 0, width: 2560, height: 1440)
        let above = CGRect(x: 0, y: 1117, width: 2560, height: 1440)
        let below = CGRect(x: 0, y: -1440, width: 2560, height: 1440)
        // 归属判定用全拓扑表（左/上/下副屏都在内），避免把源屏漏出表导致假红。
        let gAll = ScreenGeometry(cocoaFrames: [primary, right, above, left, below])

        func segments(_ order: FrameWriteOrder) -> [FrameSegment] {
            order == .resizeThenMove ? [.resize, .move] : [.move, .resize]
        }

        func simulate(order: FrameWriteOrder, start: CGRect, target: CGRect) -> [CGRect] {
            var frame = start
            var frames = [frame]
            for segment in segments(order) {
                switch segment {
                case .move: frame.origin = target.origin
                case .resize: frame.size = target.size
                }
                frames.append(frame)
            }
            return frames
        }

        func verify(_ label: String, order: FrameWriteOrder, expected: FrameWriteOrder,
                    start: CGRect, target: CGRect,
                    sourceFrame: CGRect?, targetFrame: CGRect?) {
            check("\(label)：写序=\(expected)", order == expected)
            let frames = simulate(order: order, start: start, target: target)
            check("\(label)：两段后精确落在目标帧", frames.last == target)
            check("\(label)：全缺补发段序与写序一致",
                  FrameConvergence.resendSegments(shortfall: [.origin, .size], order: order) == segments(order))
            if let sf = sourceFrame, let tf = targetFrame {
                let allowed = Set([gAll.index(containingCocoa: sf), gAll.index(containingCocoa: tf)].compactMap { $0 })
                let centers = frames.map { CGPoint(x: $0.midX, y: $0.midY) }
                let allInside = centers.allSatisfy { p in
                    allowed.contains(where: { i in gAll.cocoaFrames[i].contains(p) })
                }
                check("\(label)：中间态中心只在源屏或目标屏", allInside)
            }
        }

        // B1 右副屏全屏 → 主屏可视区（收窄）
        let b1Start = right
        let b1Target = primaryVisible
        let b1Order = FrameConvergence.writeOrder(
            currentSize: b1Start.size, targetSize: b1Target.size,
            sourceVisibleSize: right.size, currentFrame: b1Start, sourceVisibleFrame: right)
        verify("xdMod B1 右副屏全屏→主屏(收窄)", order: b1Order, expected: .resizeThenMove,
               start: b1Start, target: b1Target, sourceFrame: right, targetFrame: primary)

        // B2 主屏小窗 → 右副屏全屏（放大，目标超出源屏可视区）
        let b2Start = CGRect(x: 100, y: 100, width: 640, height: 480)
        let b2Target = right
        let b2Order = FrameConvergence.writeOrder(
            currentSize: b2Start.size, targetSize: b2Target.size,
            sourceVisibleSize: primaryVisible.size, currentFrame: b2Start, sourceVisibleFrame: primaryVisible)
        verify("xdMod B2 主屏小窗→右副屏全屏(放大)", order: b2Order, expected: .moveThenResize,
               start: b2Start, target: b2Target, sourceFrame: primary, targetFrame: right)

        // B3 放大但源屏可安全先行（终态落地）
        let b3Start = CGRect(x: 100, y: 100, width: 640, height: 480)
        let b3Target = CGRect(x: 0, y: 0, width: 1200, height: 900)
        let b3Order = FrameConvergence.writeOrder(
            currentSize: b3Start.size, targetSize: b3Target.size,
            sourceVisibleSize: primaryVisible.size, currentFrame: b3Start, sourceVisibleFrame: primaryVisible)
        verify("xdMod B3 放大且源屏安全先行", order: b3Order, expected: .resizeThenMove,
               start: b3Start, target: b3Target, sourceFrame: primary, targetFrame: primary)

        // B4 放大但旧原点 + 目标尺寸越出源屏 → 回退移动先行
        let b4Start = CGRect(x: 1200, y: 700, width: 400, height: 300)
        let b4Target = CGRect(x: 0, y: 0, width: 1200, height: 900)
        let b4Order = FrameConvergence.writeOrder(
            currentSize: b4Start.size, targetSize: b4Target.size,
            sourceVisibleSize: primaryVisible.size, currentFrame: b4Start, sourceVisibleFrame: primaryVisible)
        verify("xdMod B4 放大中间态越出源屏→移动先行", order: b4Order, expected: .moveThenResize,
               start: b4Start, target: b4Target, sourceFrame: primary, targetFrame: primary)

        // B5 收窄但目标仍大于源屏可视区（会被 clamp）→ 移动先行
        let b5Start = CGRect(x: 0, y: 0, width: 2000, height: 1400)
        let b5Target = CGRect(x: 0, y: 0, width: 1728, height: 1083)
        let b5Order = FrameConvergence.writeOrder(
            currentSize: b5Start.size, targetSize: b5Target.size,
            sourceVisibleSize: CGSize(width: 1000, height: 700),
            currentFrame: b5Start,
            sourceVisibleFrame: CGRect(x: 0, y: 0, width: 1000, height: 700))
        verify("xdMod B5 收窄但目标超源屏可视区→移动先行", order: b5Order, expected: .moveThenResize,
               start: b5Start, target: b5Target, sourceFrame: nil, targetFrame: nil)

        // B6 当前尺寸未知 → 最保守的移动先行
        let b6Order = FrameConvergence.writeOrder(currentSize: nil, targetSize: primaryVisible.size)
        verify("xdMod B6 当前尺寸未知→移动先行", order: b6Order, expected: .moveThenResize,
               start: right, target: primaryVisible, sourceFrame: right, targetFrame: primary)

        // B7 尺寸持平且源屏安全 → 尺寸先行
        let b7Start = CGRect(x: 100, y: 100, width: 800, height: 600)
        let b7Target = CGRect(x: 0, y: 0, width: 800, height: 600)
        let b7Order = FrameConvergence.writeOrder(
            currentSize: b7Start.size, targetSize: b7Target.size,
            sourceVisibleSize: primaryVisible.size, currentFrame: b7Start, sourceVisibleFrame: primaryVisible)
        verify("xdMod B7 尺寸持平且源屏安全", order: b7Order, expected: .resizeThenMove,
               start: b7Start, target: b7Target, sourceFrame: primary, targetFrame: primary)

        // B8 左侧负坐标副屏 → 主屏（收窄）
        let b8Order = FrameConvergence.writeOrder(
            currentSize: left.size, targetSize: primaryVisible.size,
            sourceVisibleSize: left.size, currentFrame: left, sourceVisibleFrame: left)
        verify("xdMod B8 左副屏全屏→主屏(收窄)", order: b8Order, expected: .resizeThenMove,
               start: left, target: primaryVisible, sourceFrame: left, targetFrame: primary)

        // B9 上方副屏 → 主屏（收窄；第三块屏是右侧）
        let b9Order = FrameConvergence.writeOrder(
            currentSize: above.size, targetSize: primaryVisible.size,
            sourceVisibleSize: above.size, currentFrame: above, sourceVisibleFrame: above)
        verify("xdMod B9 上副屏全屏→主屏(收窄)", order: b9Order, expected: .resizeThenMove,
               start: above, target: primaryVisible, sourceFrame: above, targetFrame: primary)

        // B10 下方副屏 → 主屏（收窄）
        let b10Order = FrameConvergence.writeOrder(
            currentSize: below.size, targetSize: primaryVisible.size,
            sourceVisibleSize: below.size, currentFrame: below, sourceVisibleFrame: below)
        verify("xdMod B10 下副屏全屏→主屏(收窄)", order: b10Order, expected: .resizeThenMove,
               start: below, target: primaryVisible, sourceFrame: below, targetFrame: primary)

        // B11 偏差判定与写序组合：目标帧自身零偏差、只差位置只补 move
        check("xdMod B11: 目标帧零偏差",
              FrameConvergence.shortfalls(current: primaryVisible, target: primaryVisible, tolerance: 0.5).isEmpty)
        check("xdMod B12: 只差位置只补 move",
              FrameConvergence.resendSegments(
                shortfall: FrameConvergence.shortfalls(
                    current: CGRect(x: 3, y: 0, width: 1728, height: 1083),
                    target: primaryVisible, tolerance: 0.5),
                order: .moveThenResize) == [.move])
        check("xdMod B13: 只差尺寸只补 resize",
              FrameConvergence.resendSegments(
                shortfall: FrameConvergence.shortfalls(
                    current: CGRect(x: 0, y: 0, width: 1700, height: 1083),
                    target: primaryVisible, tolerance: 0.5),
                order: .resizeThenMove) == [.resize])
    }

    // MARK: - C. 执行器：真实两段执行 × 三屏拓扑

    private func crossDisplayExecutorComposition() {
        let primary = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let primaryVisible = CGRect(x: 0, y: 0, width: 1728, height: 1083)
        let right = CGRect(x: 1728, y: 0, width: 2560, height: 1440)
        let above = CGRect(x: 0, y: 1117, width: 2560, height: 1440)
        let g3 = ScreenGeometry(cocoaFrames: [primary, right, above])

        func runExecutor(start: CGRect, target: CGRect, order: FrameWriteOrder,
                         resizeMode: String = "apply") -> (outcome: FrameWriteExecutor.RunOutcome, server: XDWindowServer) {
            let server = XDWindowServer(frame: start)
            server.resizeMode = resizeMode
            let deps = FrameWriteExecutor.Deps(
                read: { server.frame },
                applyMove: { server.move(to: target.origin) },
                applyResizeAdaptive: { server.resize(to: target.size) },
                applyResizeRobust: { server.resize(to: target.size) },
                axPreciseSize: { true })
            let executor = FrameWriteExecutor(
                deps: deps, tolerance: 0.5, op: "xd", stage: "xd", windowID: 8101,
                pollSleep: { _ in })
            return (executor.run(target: target, order: order), server)
        }

        func index(_ rect: CGRect) -> Int { g3.index(containingCocoa: rect) ?? -1 }

        // C1 右副屏全屏 → 主屏可视区（收窄）
        let c1Order = FrameConvergence.writeOrder(
            currentSize: right.size, targetSize: primaryVisible.size,
            sourceVisibleSize: right.size, currentFrame: right, sourceVisibleFrame: right)
        let c1 = runExecutor(start: right, target: primaryVisible, order: c1Order)
        check("xdMod C1: 收窄跨屏写入收敛", c1.outcome.outcome.isConverged)
        check("xdMod C1: 终帧精确等于目标帧", c1.server.frame == primaryVisible)
        check("xdMod C1: 段一计划为 yabaiPolled", c1.outcome.phase1Plan == .yabaiPolled(order: c1Order))
        let c1Allowed = Set([index(right), index(primary)])
        check("xdMod C1: 每次写入的窗口中心只在源/目标屏", c1.server.writes.allSatisfy { w in
            let p = CGPoint(x: w.frame.midX, y: w.frame.midY)
            return c1Allowed.contains(where: { i in g3.cocoaFrames[i].contains(p) })
        })

        // C2 主屏小窗 → 右副屏全屏（放大）
        let c2Start = CGRect(x: 100, y: 100, width: 640, height: 480)
        let c2Order = FrameConvergence.writeOrder(
            currentSize: c2Start.size, targetSize: right.size,
            sourceVisibleSize: primaryVisible.size, currentFrame: c2Start, sourceVisibleFrame: primaryVisible)
        let c2 = runExecutor(start: c2Start, target: right, order: c2Order)
        check("xdMod C2: 放大跨屏写入收敛", c2.outcome.outcome.isConverged)
        check("xdMod C2: 终帧精确等于目标帧", c2.server.frame == right)
        let c2Allowed = Set([index(primary), index(right)])
        check("xdMod C2: 每次写入的窗口中心只在源/目标屏", c2.server.writes.allSatisfy { w in
            let p = CGPoint(x: w.frame.midX, y: w.frame.midY)
            return c2Allowed.contains(where: { i in g3.cocoaFrames[i].contains(p) })
        })

        // C3 上副屏 → 主屏：第三块屏（右副屏）绝不能被中间态碰到
        let c3Order = FrameConvergence.writeOrder(
            currentSize: above.size, targetSize: primaryVisible.size,
            sourceVisibleSize: above.size, currentFrame: above, sourceVisibleFrame: above)
        let c3 = runExecutor(start: above, target: primaryVisible, order: c3Order)
        check("xdMod C3: 上副屏→主屏写入收敛", c3.outcome.outcome.isConverged)
        check("xdMod C3: 终帧精确等于目标帧", c3.server.frame == primaryVisible)
        let rightIndex = index(right)
        check("xdMod C3: 中间态绝不落第三块屏（右副屏）", c3.server.writes.allSatisfy { w in
            let p = CGPoint(x: w.frame.midX, y: w.frame.midY)
            return !g3.cocoaFrames[rightIndex].contains(p)
        })

        // C4 尺寸写不生效：执行器如实报 mismatched，不谎报成功
        let c4 = runExecutor(start: right, target: primaryVisible, order: c1Order, resizeMode: "ignore")
        check("xdMod C4: 尺寸写不生效 → 不收敛", !c4.outcome.outcome.isConverged)
        check("xdMod C4: 尺寸写不生效 → 终帧不等于目标", c4.server.frame != primaryVisible)
    }

    // MARK: - D. 管线 → 回滚 → 执行器

    private func crossDisplayPipelineRollbackComposition() {
        guard let screen = NSScreen.screens.first else {
            check("xdMod D0: 无 NSScreen 环境，跳过管线组合用例", true)
            return
        }
        let mainCocoa = screen.frame
        let h = mainCocoa.height
        let rightCocoa = CGRect(x: mainCocoa.maxX, y: mainCocoa.minY,
                                width: 2560, height: max(1440, mainCocoa.height))
        let geom = ScreenGeometry(cocoaFrames: [mainCocoa, rightCocoa])
        let targetFrame = CoordinateKit.quartzRect(fromCocoa: mainCocoa, primaryHeight: h)
        let sourceFrame = CoordinateKit.quartzRect(fromCocoa: rightCocoa, primaryHeight: h)
        let targetIndex = geom.index(containingQuartz: targetFrame, primaryHeight: h)
        let sourceIndex = geom.index(containingQuartz: sourceFrame, primaryHeight: h)
        let ax = AXUIElementCreateSystemWide()
        let identity = WindowIdentity(
            windowID: 8101, pid: 4242, bundleIdentifier: "com.apple.Terminal",
            appName: "Terminal", windowNumber: 8101, title: "t")
        let spaceContext = SpaceContext(
            sourceSpaceIndex: .yabaiIndex(2), targetSpaceIndex: .yabaiIndex(1),
            sourceDisplayIndex: .yabaiIndex(2), sourceDisplaySpaceIndex: 1)

        check("xdMod D1: 合成主屏/副屏几何归属（各自非 nil 且不同屏）",
              targetIndex != nil && sourceIndex != nil && targetIndex != sourceIndex)

        func makeDeps(server: XDWindowServer, log: XDEventLog, saveBox: XDSaveBox,
                      applyAXResult: @escaping (XDWindowServer, CGRect) -> Bool,
                      windowInfo: YabaiWindowInfo?,
                      mainScreenOverride: (() -> NSScreen?)? = nil) -> MoveToMainPipeline.Deps {
            let mainScreenProvider: () -> NSScreen? = mainScreenOverride ?? { screen }
            return MoveToMainPipeline.Deps(
                hasAX: { true },
                notifyAXRequired: { log.events.append("notify") },
                captureSpaceContext: { _, _ in
                    log.events.append("capture")
                    return spaceContext
                },
                visibleSpaceIndexOfMainDisplay: {
                    log.events.append("visibleSpace")
                    return .yabaiIndex(1)
                },
                floatAndSettle: { _, _, _ in
                    log.events.append("float")
                    return FloatSettle.Outcome(didToggle: true, durationMs: 1)
                },
                resolveWindow: { _ in
                    log.events.append("resolve")
                    return ax
                },
                readAXFrame: { _ in
                    log.events.append("readAX")
                    return server.frame
                },
                queryWindow: { _ in
                    log.events.append("query")
                    return windowInfo
                },
                isSettable: { _ in
                    log.events.append("settable")
                    return true
                },
                mainScreen: mainScreenProvider,
                targetFrameFor: { _ in targetFrame },
                targetDisplayIndexOf: { _ in targetIndex },
                windowHandleOf: { _ in
                    log.events.append("handle")
                    return 8101
                },
                visibleFrameOfYabaiDisplay: { display in
                    log.events.append("sourceVisible")
                    log.sourceVisible = display == nil ? nil : sourceFrame
                    return log.sourceVisible
                },
                applyFrameDirect: { _, frame, _, _ in
                    log.events.append("applyDirect")
                    server.frame = frame
                    return true
                },
                applyAX: { _, frame, _, _ in
                    log.events.append("applyAX")
                    return applyAXResult(server, frame)
                },
                postCheck: { _, _, _, _, _, _ in
                    log.events.append("post")
                    return 0
                },
                save: { _, _, orig, _, target, displayIndex, _ in
                    log.events.append("save")
                    saveBox.calls += 1
                    saveBox.orig = orig
                    saveBox.target = target
                    saveBox.displayIndex = displayIndex
                    return 1
                }
            )
        }

        let secondaryInfo = YabaiWindowInfo(
            id: 8101, pid: 4242, app: "Terminal", title: "t",
            space: 2, display: 2, frame: nil,
            isFloatingRaw: false, hasAXReferenceRaw: true)
        let mainInfo = YabaiWindowInfo(
            id: 8101, pid: 4242, app: "Terminal", title: "t",
            space: 1, display: 1, frame: nil,
            isFloatingRaw: false, hasAXReferenceRaw: true)

        // D2 AX 路径成功：capture 最先、origFrame 在任何 apply 前、save 最后
        let axServer = XDWindowServer(frame: sourceFrame)
        let axLog = XDEventLog()
        let axSave = XDSaveBox()
        let axDeps = makeDeps(server: axServer, log: axLog, saveBox: axSave,
                              applyAXResult: { server, frame in
                                  server.frame = frame
                                  return true
                              },
                              windowInfo: secondaryInfo)
        let axResult = MoveToMainPipeline.run(
            identity: identity, op: "xd", knownWindowAX: ax,
            knownOrigFrame: nil, deps: axDeps)
        check("xdMod D2: AX 路径移动成功",
              axResult.outcome == .moved(effectiveWindowID: 8101))
        check("xdMod D2: 终帧=主屏目标帧", axServer.frame == targetFrame)
        check("xdMod D2: 落账 orig=移动前副屏帧", axSave.orig == sourceFrame)
        check("xdMod D2: 落账 target=主屏目标帧", axSave.target == targetFrame)
        check("xdMod D2: 落账 displayIndex=目标屏", axSave.displayIndex == targetIndex)
        check("xdMod D2: 序列 capture→readAX→query→settable→handle→float→applyAX→post→save",
              axLog.events == ["capture", "readAX", "query", "settable", "handle",
                               "float", "applyAX", "post", "save"])

        // D3 AX 写失败：如实失败、不落账、保留移动前快照
        let failServer = XDWindowServer(frame: sourceFrame)
        let failLog = XDEventLog()
        let failSave = XDSaveBox()
        let corrupted = CGRect(x: targetFrame.minX, y: targetFrame.minY + 300,
                               width: targetFrame.width * 0.6,
                               height: targetFrame.height * 0.6)
        let failDeps = makeDeps(server: failServer, log: failLog, saveBox: failSave,
                                applyAXResult: { server, _ in
                                    server.frame = corrupted
                                    return false
                                },
                                windowInfo: secondaryInfo)
        let failResult = MoveToMainPipeline.run(
            identity: identity, op: "xd", knownWindowAX: ax,
            knownOrigFrame: nil, deps: failDeps)
        check("xdMod D3: AX 写失败 → failed(apply_ax)",
              failResult.outcome == .failed(stage: "apply_ax"))
        check("xdMod D3: 失败时已改动窗口", failResult.didModifyWindow)
        check("xdMod D3: 失败时不落账", failSave.calls == 0)
        check("xdMod D3: 失败快照=移动前原帧", failResult.origFrame == sourceFrame)

        let rollbackDecision = MoveRollbackPlan.decide(
            movedOK: false, didModifyWindow: failResult.didModifyWindow,
            origFrame: failResult.origFrame)
        check("xdMod D3: 决策表要求回滚原帧",
              rollbackDecision == .rollback(frame: sourceFrame))

        // D4 回滚真的经执行器把窗写回原帧
        if case .rollback(let rollbackFrame) = rollbackDecision {
            let rollbackServer = XDWindowServer(frame: corrupted)
            let rollbackOrder = FrameConvergence.writeOrder(
                currentSize: corrupted.size, targetSize: rollbackFrame.size,
                sourceVisibleSize: rightCocoa.size,
                currentFrame: corrupted, sourceVisibleFrame: sourceFrame)
            let rollbackDeps = FrameWriteExecutor.Deps(
                read: { rollbackServer.frame },
                applyMove: { rollbackServer.move(to: rollbackFrame.origin) },
                applyResizeAdaptive: { rollbackServer.resize(to: rollbackFrame.size) },
                applyResizeRobust: { rollbackServer.resize(to: rollbackFrame.size) },
                axPreciseSize: { true })
            let rollbackExecutor = FrameWriteExecutor(
                deps: rollbackDeps, tolerance: 0.5, op: "xd", stage: "xd",
                windowID: 8101, pollSleep: { _ in })
            let rollbackResult = rollbackExecutor.run(target: rollbackFrame, order: rollbackOrder)
            check("xdMod D4: 回滚写入收敛", rollbackResult.outcome.isConverged)
            check("xdMod D4: 回滚后帧精确等于原帧", rollbackServer.frame == sourceFrame)
        } else {
            check("xdMod D4: 回滚决策未产出（不应发生）", false)
        }

        // D5 P2 路径：预 float → resolve → 直写，sourceVisible 必须是副屏而非主屏
        let p2Server = XDWindowServer(frame: sourceFrame)
        let p2Log = XDEventLog()
        let p2Save = XDSaveBox()
        let p2Deps = makeDeps(server: p2Server, log: p2Log, saveBox: p2Save,
                              applyAXResult: { _, _ in false },
                              windowInfo: secondaryInfo)
        let p2Result = MoveToMainPipeline.run(
            identity: identity, op: "xd", knownWindowAX: nil,
            knownOrigFrame: sourceFrame, deps: p2Deps)
        check("xdMod D5: P2 路径成功",
              p2Result.outcome == .moved(effectiveWindowID: 8101))
        check("xdMod D5: P2 不读 AX frame（用 knownOrigFrame）",
              !p2Log.events.contains("readAX"))
        check("xdMod D5: P2 序列 capture→visibleSpace→float→resolve→query→settable→handle→sourceVisible→applyDirect→post→save",
              p2Log.events == ["capture", "visibleSpace", "float", "resolve", "query",
                               "settable", "handle", "sourceVisible", "applyDirect", "post", "save"])
        check("xdMod D5: P2 源屏可视区=副屏（不是主屏）", p2Log.sourceVisible == sourceFrame)
        check("xdMod D5: P2 终帧=主屏目标帧", p2Server.frame == targetFrame)
        check("xdMod D5: P2 落账 orig=移动前副屏帧", p2Save.orig == sourceFrame)

        // D6 已在主屏跳过：display=1 且中心在主屏
        let skipServer = XDWindowServer(frame: targetFrame)
        let skipLog = XDEventLog()
        let skipSave = XDSaveBox()
        let skipDeps = makeDeps(server: skipServer, log: skipLog, saveBox: skipSave,
                                applyAXResult: { _, _ in false }, windowInfo: mainInfo)
        let skipResult = MoveToMainPipeline.run(
            identity: identity, op: "xd", knownWindowAX: ax,
            knownOrigFrame: nil, deps: skipDeps)
        check("xdMod D6: 已在主屏 → alreadyOnMain",
              skipResult.outcome == .alreadyOnMain)
        check("xdMod D6: 跳过时不 float/不写/不落账",
              !skipLog.events.contains("float") && !skipLog.events.contains("applyAX")
              && skipSave.calls == 0)

        // D7 边界：display=1 但中心在主屏外 → 不跳过
        let edgeFrame = CGRect(x: targetFrame.width - 100, y: 100,
                               width: 800, height: 600)
        let edgeServer = XDWindowServer(frame: edgeFrame)
        let edgeLog = XDEventLog()
        let edgeSave = XDSaveBox()
        let edgeDeps = makeDeps(server: edgeServer, log: edgeLog, saveBox: edgeSave,
                                applyAXResult: { server, frame in
                                    server.frame = frame
                                    return true
                                },
                                windowInfo: mainInfo)
        let edgeResult = MoveToMainPipeline.run(
            identity: identity, op: "xd", knownWindowAX: ax,
            knownOrigFrame: nil, deps: edgeDeps)
        check("xdMod D7: display=1 但中心在主屏外 → 不跳过，继续移动",
              edgeResult.outcome == .moved(effectiveWindowID: 8101))

        // D8 边界：display=2 但中心在主屏 → 不跳过（跳过判定只认 display==1）
        let disp2Server = XDWindowServer(frame: targetFrame)
        let disp2Log = XDEventLog()
        let disp2Save = XDSaveBox()
        let disp2Deps = makeDeps(server: disp2Server, log: disp2Log, saveBox: disp2Save,
                                 applyAXResult: { server, frame in
                                     server.frame = frame
                                     return true
                                 },
                                 windowInfo: secondaryInfo)
        let disp2Result = MoveToMainPipeline.run(
            identity: identity, op: "xd", knownWindowAX: ax,
            knownOrigFrame: nil, deps: disp2Deps)
        check("xdMod D8: display=2 即使中心在主屏也不跳过",
              disp2Result.outcome == .moved(effectiveWindowID: 8101)
              && disp2Log.events.contains("applyAX"))

        // D9 主屏解析失败：无 NSScreen 可写 → failed(main_screen)，不 float/不写/不落账
        let msServer = XDWindowServer(frame: sourceFrame)
        let msLog = XDEventLog()
        let msSave = XDSaveBox()
        let msDeps = makeDeps(server: msServer, log: msLog, saveBox: msSave,
                              applyAXResult: { _, _ in false },
                              windowInfo: secondaryInfo,
                              mainScreenOverride: { nil })
        let msResult = MoveToMainPipeline.run(
            identity: identity, op: "xd", knownWindowAX: ax,
            knownOrigFrame: nil, deps: msDeps)
        check("xdMod D9: 无主屏 → failed(main_screen)",
              msResult.outcome == .failed(stage: "main_screen"))
        check("xdMod D9: 无主屏时不 float/不写/不落账",
              !msLog.events.contains("float") && !msLog.events.contains("applyAX")
              && msSave.calls == 0)
    }

    // MARK: - E. 决策 → 路由 → 真实动作

    private func crossDisplayDecisionRouteActionComposition() {
        guard let screen = NSScreen.screens.first else {
            check("xdMod E0: 无 NSScreen 环境，跳过决策路由用例", true)
            return
        }
        let mainCocoa = screen.frame
        let h = mainCocoa.height
        let mainQuartz = CoordinateKit.quartzRect(fromCocoa: mainCocoa, primaryHeight: h)
        let offMainQuartz = CGRect(x: 0, y: mainCocoa.height, width: 2560, height: 1440)
        let visible = CGRect(x: 1440, y: 0, width: 1440, height: 900)
        let identity = WindowIdentity(
            windowID: 8101, pid: 4242, bundleIdentifier: "com.apple.Terminal",
            appName: "Terminal", windowNumber: 8101, title: "t")

        let validRecord = ToggleRecord(
            windowID: 8101, pid: 4242, bundleIdentifier: "com.apple.Terminal",
            appName: "Terminal", origFrame: offMainQuartz, sourceSpace: 2,
            sourceDisplay: 2, sourceYabaiDisp: 2, sourceDispSpace: 1,
            targetFrame: mainQuartz, targetDisplay: 1, toggledAt: Date(), sessionID: nil)
        let invalidRecord = ToggleRecord(
            windowID: 8101, pid: 4242, bundleIdentifier: "com.apple.Terminal",
            appName: "Terminal", origFrame: mainQuartz, sourceSpace: 1,
            sourceDisplay: 1, sourceYabaiDisp: 1, sourceDispSpace: 1,
            targetFrame: mainQuartz, targetDisplay: 1, toggledAt: Date(), sessionID: nil)

        check("xdMod E1: 有效记录（双屏：orig 副屏、target 主屏）",
              validRecord.isValid(mainScreenFrame: mainCocoa, displayCount: 2))
        check("xdMod E1: 无效记录（orig 也在主屏）",
              !invalidRecord.isValid(mainScreenFrame: mainCocoa, displayCount: 2))

        let state = XDRouteState()
        let fakeAX = AXUIElementCreateSystemWide()
        func makeEnv(screens: [NSScreen]) -> ToggleRoutesEnvironment {
            ToggleRoutesEnvironment(
                screens: { screens },
                frontmostPID: { pid_t(4242) },
                focusedWindow: { _ in fakeAX },
                windowHandle: { _ in 8101 },
                queryWindow: { _ in state.windowInfo },
                querySpaces: { state.spaces },
                nsScreen: { _ in screen },
                cgWindowBounds: { _ in state.bounds },
                floatAndSettle: { _, _, _ in state.floatCalls += 1 },
                moveFrame: { windowID, frame, _, stage, source in
                    state.moveCalls.append((windowID, frame, stage))
                    state.sourceFrames.append(source)
                    return state.moveResult
                },
                mainScreen: { screen },
                quartzVisibleFrame: { _ in visible },
                hasAccessibilityPermission: { state.axTrusted },
                notifyPermission: { state.notifyCalls += 1 },
                captureIdentity: {
                    state.identityCalls += 1
                    return state.identity
                },
                moveToMainPipeline: { id, ax, orig in
                    state.pipelineCalls += 1
                    state.pipelineArgs.append((id.windowID, ax, orig))
                    return state.pipelineResult
                },
                focusWindow: { _ in
                    state.focusCalls += 1
                    return true
                },
                captureSpaceContext: { _, _ in
                    SpaceContext(sourceSpaceIndex: nil, targetSpaceIndex: nil,
                                 sourceDisplayIndex: nil, sourceDisplaySpaceIndex: nil)
                },
                saveSingleDisplayRecord: { _, windowID, orig, _, target, displayIndex in
                    state.savedRecords.append((windowID, orig, target, displayIndex))
                },
                displayIDForScreen: { _ in 7 },
                displayIndexOfDisplayID: { _ in 7 },
                recordPerf: { _, _ in },
                writePerfSnapshot: { _ in }
            )
        }

        // E2 副屏窗：决策 moveToMain → 路由 moveToMain → 动作调用管线并聚焦
        state.resetForAction()
        state.identity = identity
        let d1 = WindowManager.decideRestore(
            focusedOnMain: false, recordByWindowID: nil,
            mainScreenFrame: mainCocoa, displayCount: 2)
        check("xdMod E2: 副屏窗 → .moveToMain", d1 == .moveToMain)
        let r1 = WindowManager.route(for: d1, onMainScreen: false, displayCount: 2)
        check("xdMod E2: 路由 → .moveToMain", r1 == .moveToMain)
        WindowManager.shared.moveToMainScreen(
            operationID: "xd-e2", triggerSource: "ut",
            knownIdentity: identity, environment: makeEnv(screens: [screen]))
        check("xdMod E2: 动作真的调用了移动管线",
              state.pipelineCalls == 1 && state.pipelineArgs.first?.windowID == 8101)
        check("xdMod E2: 移动成功后聚焦窗口", state.focusCalls == 1)

        // E3 主屏窗无记录：决策 noRecord → 路由 stuck → 动作移副屏且保持尺寸
        state.resetForAction()
        state.identity = identity
        let d2 = WindowManager.decideRestore(
            focusedOnMain: true, recordByWindowID: nil,
            mainScreenFrame: mainCocoa, displayCount: 2)
        check("xdMod E3: 主屏窗无记录 → .noRecord", d2 == .noRecord)
        let r2 = WindowManager.route(for: d2, onMainScreen: true, displayCount: 2)
        check("xdMod E3: 路由 → .moveSecondaryStuck", r2 == .moveSecondaryStuck)
        WindowManager.shared.moveStuckWindowToSecondaryScreen(
            operationID: "xd-e3", triggerSource: "ut",
            windowID: 8101, environment: makeEnv(screens: [screen]))
        check("xdMod E3: 解堵真的发起 float + 帧写",
              state.floatCalls == 1 && state.moveCalls.count == 1)
        check("xdMod E3: 解堵阶段名正确",
              state.moveCalls.first?.stage == "move_to_secondary_stuck")
        check("xdMod E3: 解堵保持窗口尺寸（不被撑满副屏）",
              state.moveCalls.first?.frame.size == state.bounds.size)
        check("xdMod E3: 解堵目标落在副屏可视区内", state.moveCalls.first.map {
            visible.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY))
        } == true)

        // E3b 无副屏可去：目标屏解析为空 → 早退，零 float、零移动、零残窗
        state.resetForAction()
        state.spaces = [YabaiSpaceInfo(id: 1, index: 1, display: 1, isVisible: true)]
        WindowManager.shared.moveStuckWindowToSecondaryScreen(
            operationID: "xd-e3b", triggerSource: "ut",
            windowID: 8101, environment: makeEnv(screens: []))
        check("xdMod E3b: 无副屏可去 → 早退（零 float、零移动）",
              state.floatCalls == 0 && state.moveCalls.isEmpty)

        // E4 主屏窗有效记录：决策 restore → 路由 restore
        let d3 = WindowManager.decideRestore(
            focusedOnMain: true, recordByWindowID: validRecord,
            mainScreenFrame: mainCocoa, displayCount: 2)
        check("xdMod E4: 主屏窗有效记录 → .restore", d3 == .restore)
        check("xdMod E4: 路由 → .restore",
              WindowManager.route(for: d3, onMainScreen: true, displayCount: 2) == .restore)

        // E5 单屏机：决策 noRecord → 路由 singleDisplayMaximize → 真实同屏最大化 + 落记录
        state.resetForAction()
        state.identity = identity
        let d4 = WindowManager.decideRestore(
            focusedOnMain: true, recordByWindowID: nil,
            mainScreenFrame: mainCocoa, displayCount: 1)
        check("xdMod E5: 单屏无记录 → .noRecord", d4 == .noRecord)
        let r4 = WindowManager.route(for: d4, onMainScreen: true, displayCount: 1)
        check("xdMod E5: 单屏路由 → .singleDisplayMaximize", r4 == .singleDisplayMaximize)
        WindowManager.shared.maximizeFocusedWindowOnSingleDisplay(
            operationID: "xd-e5", triggerSource: "ut",
            knownIdentity: identity, knownOrigFrame: state.bounds, environment: makeEnv(screens: [screen]))
        check("xdMod E5: 同屏最大化真的发起 float + 帧写",
              state.floatCalls == 1 && state.moveCalls.count == 1)
        check("xdMod E5: 最大化阶段名正确",
              state.moveCalls.first?.stage == "single_display_maximize")
        check("xdMod E5: 最大化目标=主屏可视区",
              state.moveCalls.first?.frame == visible)
        check("xdMod E5: 成功后才落单屏记录",
              state.savedRecords.count == 1 && state.savedRecords.first?.orig == state.bounds)

        // E6 损坏记录：决策 corruptedClearWindowID → 路由仍按 onMain 执行
        let d5 = WindowManager.decideRestore(
            focusedOnMain: true, recordByWindowID: invalidRecord,
            mainScreenFrame: mainCocoa, displayCount: 2)
        check("xdMod E6: 损坏记录 → .corruptedClearWindowID",
              d5 == .corruptedClearWindowID(8101))
        check("xdMod E6: 损坏记录在主屏 → 路由到 stuck",
              WindowManager.route(for: d5, onMainScreen: true, displayCount: 2) == .moveSecondaryStuck)

        // E7 无焦点窗 / 归属未知 / 无主屏帧
        check("xdMod E7: 无焦点窗 → .noFocusedWindow",
              WindowManager.decideRestore(
                focusedOnMain: nil, recordByWindowID: nil,
                mainScreenFrame: mainCocoa) == .noFocusedWindow)
        check("xdMod E7: 归属未知 → 路由 moveToMain",
              WindowManager.route(for: .noFocusedWindow, onMainScreen: nil, displayCount: 2) == .moveToMain)
        check("xdMod E7: 有记录但无主屏帧 → .noMainScreen",
              WindowManager.decideRestore(
                focusedOnMain: true, recordByWindowID: validRecord,
                mainScreenFrame: nil, displayCount: 2) == .noMainScreen)
    }
}
