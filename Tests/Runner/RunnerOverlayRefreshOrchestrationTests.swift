import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerOverlayRefreshOrchestrationTests.swift
// 靶：refreshSpaceIndices 编排层（B369）——禁用/挂起门早退、force 清缓存、
// fast path 单次全量查询按 display 分组裁决、applyRefreshResults 回写与变更日志、
// 屏数不符补窗。注入 SpaceQueryEnvironment 假结果（零 fork）；构造缝
// startTimerAutomatically:false 不起 Timer/不注册信号；crashLoopSuppressed=true
// 使 updateOverlaysInPlace 走熔断早退——全程零窗口创建。

extension RunnerHarness {
    func runOverlayRefreshOrchestrationTests() {
        final class FakeQuery: @unchecked Sendable {
            var calls: [[String]] = []
            var spacesJSON = #"[{"index":1,"display":1,"is-visible":true,"has-focus":true}]"#
        }
        let fake = FakeQuery()
        let env = SpaceQueryEnvironment(
            yabaiPath: { "/usr/bin/true" },
            runAsync: { args in
                fake.calls.append(args)
                return YabaiClient.YabaiResult(exitCode: 0, stdout: fake.spacesJSON, stderr: "")
            }
        )
        let om = ScreenOverlayManager(startTimerAutomatically: false)
        func cancelScheduled() {
            om.pendingPreferenceSaveWorkItem?.cancel()
            om.pendingPreferenceSaveWorkItem = nil
            om.pendingPreferenceRefreshWorkItem?.cancel()
            om.pendingPreferenceRefreshWorkItem = nil
        }
        func pump(until condition: () -> Bool, timeout: TimeInterval = 5) {
            let deadline = Date().addingTimeInterval(timeout)
            while Date() < deadline {
                if condition() { return }
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
        }
        // 安全前提：fast path 落地后屏数不符分支会调 updateOverlaysInPlace，
        // 熔断置位让它早退，本域不创建任何真实窗口。
        om.crashLoopSuppressed = true

        // A. 禁用门：enabled=false → 不查询直接返回
        var prefs = om.preferences
        prefs.isEnabled = false
        om.preferences = prefs
        cancelScheduled()
        om.refreshSpaceIndices(environment: env)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        check("overlayRefresh A1: 禁用态 refresh 早退（零查询）", fake.calls.isEmpty)

        // B. 挂起门：enabled 恢复但 automaticRefreshSuspended=true（force=false）
        prefs = om.preferences
        prefs.isEnabled = true
        om.preferences = prefs
        cancelScheduled()
        om.automaticRefreshSuspended = true
        om.refreshSpaceIndices(environment: env)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        check("overlayRefresh B1: 挂起态非 force 早退（零查询）", fake.calls.isEmpty)
        om.automaticRefreshSuspended = false

        // C. fast path：全屏 displayIndex 已缓存 → 单次 query --spaces 分组裁决。
        //    旧缓存 spaceIndex=99 与解析结果 1 不同，强制走变更日志 old->new 臂。
        let screens = NSScreen.screens
        for screen in screens {
            let uuid = om.uuidForScreen(screen)
            om.cachedDisplayIndices[uuid] = 1
            om.screenSpaceCache[uuid] = (screenIndex: 0, yabaiDisplayIndex: nil, spaceIndex: 99)
        }
        om.refreshSpaceIndices(environment: env)
        pump(until: { !fake.calls.isEmpty })
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        check("overlayRefresh C1: fast path 只发一次全量 spaces 查询",
              fake.calls.count == 1 && fake.calls[0].contains("--spaces"))
        if !screens.isEmpty {
            let uuid = om.uuidForScreen(screens[0])
            check("overlayRefresh C2: 快照回写 displayIndex 与 spaceIndex",
                  om.cachedDisplayIndices[uuid] == 1
                  && om.screenSpaceCache[uuid]?.spaceIndex == 1)
        } else {
            check("overlayRefresh C2: CI 无屏 → 空结果落地不崩（查询仍发出）", true)
        }
        check("overlayRefresh C3: 屏数不符补窗走熔断早退，零窗口创建",
              om.overlayWindows.isEmpty)

        // D. force：清空缓存（伪造哨兵消失）后仍走 fast path 回填真实屏
        let sentinel = UUID()
        om.screenSpaceCache[sentinel] = (screenIndex: 9, yabaiDisplayIndex: 9, spaceIndex: 9)
        let before = fake.calls.count
        om.refreshSpaceIndices(force: true, environment: env)
        pump(until: { fake.calls.count > before })
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        check("overlayRefresh D1: force 清缓存（伪造哨兵消失）且继续刷新",
              om.screenSpaceCache[sentinel] == nil && fake.calls.count > before)
    }
}
