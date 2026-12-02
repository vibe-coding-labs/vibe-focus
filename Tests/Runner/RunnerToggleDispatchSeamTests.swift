import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerToggleDispatchSeamTests.swift
// B344：performToggleCore 四路分发提取为 dispatchToggleRoute（ToggleDispatchEnvironment
// 注入）。本域直测分发编排本身：每个 route 只调对应动作、参数逐项透传、
// windowID 非空才登记冷却/审计、审计 eventType/mode 与路由同源。
// 全程零真实窗口移动、零 AX 写入、零生产审计库写入（audit/cooldown 均为记录假实现）。

final class ToggleDispatchSeamState: @unchecked Sendable {
    var restores: [(op: String, source: String, windowID: UInt32?)] = []
    var stuckMoves: [(op: String, source: String, windowID: UInt32?)] = []
    var mainMoves: [(op: String, source: String,
                     identity: WindowIdentity?, ax: AXUIElement?, frame: CGRect?)] = []
    var maximizes: [(op: String, source: String,
                     identity: WindowIdentity?, frame: CGRect?)] = []
    var cooldowns: [UInt32] = []
    var audits: [(eventType: String, windowID: UInt32, details: [String: String])] = []
    var totalActionCalls: Int {
        restores.count + stuckMoves.count + mainMoves.count + maximizes.count
    }
}

extension RunnerHarness {
    func runToggleDispatchSeamTests() {
        let manager = WindowManager.shared
        let identity = WindowIdentity(
            windowID: 9201, pid: 4242, bundleIdentifier: "com.apple.Terminal",
            appName: "Terminal", windowNumber: 9201, title: "dispatch")
        let fakeAX = AXUIElementCreateSystemWide()
        let frame = CGRect(x: 10, y: 20, width: 900, height: 700)

        func makeState() -> ToggleDispatchSeamState { ToggleDispatchSeamState() }

        func makeEnv(_ state: ToggleDispatchSeamState) -> ToggleDispatchEnvironment {
            ToggleDispatchEnvironment(
                restore: { state.restores.append(($0, $1, $2)) },
                moveStuck: { state.stuckMoves.append(($0, $1, $2)) },
                moveToMain: { state.mainMoves.append(($0, $1, $2, $3, $4)) },
                maximize: { state.maximizes.append(($0, $1, $2, $3)) },
                setCooldown: { state.cooldowns.append($0) },
                recordAudit: { state.audits.append(($0, $1, $2)) }
            )
        }

        // 1) .restore + windowID：只调 restore，参数透传；冷却 + toggle_restore 审计。
        do {
            let state = makeState()
            manager.dispatchToggleRoute(
                route: .restore, operationID: "op-r", triggerSource: "hotkey",
                resolvedWindowID: 9201, resolvedIdentity: identity,
                resolvedWindowAX: fakeAX, windowFrame: frame, windowIDField: "9201",
                environment: makeEnv(state))
            check("toggleDispatch: restore 动作唯一且参数透传",
                  state.totalActionCalls == 1
                  && state.restores.count == 1
                  && state.restores[0].op == "op-r"
                  && state.restores[0].source == "hotkey"
                  && state.restores[0].windowID == 9201)
            check("toggleDispatch: restore 登记冷却",
                  state.cooldowns == [9201])
            check("toggleDispatch: restore 审计 eventType/mode/source",
                  state.audits.count == 1
                  && state.audits[0].eventType == "toggle_restore"
                  && state.audits[0].windowID == 9201
                  && state.audits[0].details["mode"] == "restore"
                  && state.audits[0].details["source"] == "hotkey")
        }

        // 2) .restore + windowID==nil（理论兜底臂）：动作仍调，冷却/审计不落。
        do {
            let state = makeState()
            manager.dispatchToggleRoute(
                route: .restore, operationID: "op-r0", triggerSource: "hook",
                resolvedWindowID: nil, resolvedIdentity: nil,
                resolvedWindowAX: nil, windowFrame: nil, windowIDField: "nil",
                environment: makeEnv(state))
            check("toggleDispatch: restore 无 windowID 只调动作不登记副作用",
                  state.restores.count == 1
                  && state.restores[0].windowID == nil
                  && state.cooldowns.isEmpty
                  && state.audits.isEmpty)
        }

        // 3) .moveSecondaryStuck：只调 moveStuck；审计 toggle_move_to_secondary。
        do {
            let state = makeState()
            manager.dispatchToggleRoute(
                route: .moveSecondaryStuck, operationID: "op-s", triggerSource: "hotkey",
                resolvedWindowID: 9201, resolvedIdentity: identity,
                resolvedWindowAX: fakeAX, windowFrame: frame, windowIDField: "9201",
                environment: makeEnv(state))
            check("toggleDispatch: stuck 动作唯一且参数透传",
                  state.totalActionCalls == 1
                  && state.stuckMoves.count == 1
                  && state.stuckMoves[0].op == "op-s"
                  && state.stuckMoves[0].windowID == 9201)
            check("toggleDispatch: stuck 审计 mode=move_to_secondary_stuck",
                  state.audits.count == 1
                  && state.audits[0].eventType == "toggle_move_to_secondary"
                  && state.audits[0].details["mode"] == "move_to_secondary_stuck"
                  && state.cooldowns.isEmpty)
        }

        // 4) .moveSecondaryStuck + nil windowID：不落审计。
        do {
            let state = makeState()
            manager.dispatchToggleRoute(
                route: .moveSecondaryStuck, operationID: "op-s0", triggerSource: "hook",
                resolvedWindowID: nil, resolvedIdentity: nil,
                resolvedWindowAX: nil, windowFrame: nil, windowIDField: "nil",
                environment: makeEnv(state))
            check("toggleDispatch: stuck 无 windowID 不落审计",
                  state.stuckMoves.count == 1 && state.audits.isEmpty)
        }

        // 5) .moveToMain：身份/AX/原帧逐项透传；审计 toggle_move_to_main。
        do {
            let state = makeState()
            manager.dispatchToggleRoute(
                route: .moveToMain, operationID: "op-m", triggerSource: "menu",
                resolvedWindowID: 9201, resolvedIdentity: identity,
                resolvedWindowAX: fakeAX, windowFrame: frame, windowIDField: "9201",
                environment: makeEnv(state))
            check("toggleDispatch: moveToMain 动作唯一且身份/AX/帧透传",
                  state.totalActionCalls == 1
                  && state.mainMoves.count == 1
                  && state.mainMoves[0].op == "op-m"
                  && state.mainMoves[0].source == "menu"
                  && state.mainMoves[0].identity?.windowID == 9201
                  && state.mainMoves[0].ax != nil
                  && state.mainMoves[0].frame == frame)
            check("toggleDispatch: moveToMain 审计 mode=move_to_main",
                  state.audits.count == 1
                  && state.audits[0].eventType == "toggle_move_to_main"
                  && state.audits[0].details["mode"] == "move_to_main")
        }

        // 6) .moveToMain + nil windowID：不落审计。
        do {
            let state = makeState()
            manager.dispatchToggleRoute(
                route: .moveToMain, operationID: "op-m0", triggerSource: "hotkey",
                resolvedWindowID: nil, resolvedIdentity: nil,
                resolvedWindowAX: nil, windowFrame: nil, windowIDField: "nil",
                environment: makeEnv(state))
            check("toggleDispatch: moveToMain 无 windowID 不落审计",
                  state.mainMoves.count == 1 && state.audits.isEmpty)
        }

        // 7) .singleDisplayMaximize：身份/原帧透传；审计 toggle_single_display_maximize。
        do {
            let state = makeState()
            manager.dispatchToggleRoute(
                route: .singleDisplayMaximize, operationID: "op-x", triggerSource: "hotkey",
                resolvedWindowID: 9201, resolvedIdentity: identity,
                resolvedWindowAX: fakeAX, windowFrame: frame, windowIDField: "9201",
                environment: makeEnv(state))
            check("toggleDispatch: 单屏最大化动作唯一且身份/帧透传",
                  state.totalActionCalls == 1
                  && state.maximizes.count == 1
                  && state.maximizes[0].identity?.windowID == 9201
                  && state.maximizes[0].frame == frame)
            check("toggleDispatch: 单屏最大化审计 mode=single_display_maximize",
                  state.audits.count == 1
                  && state.audits[0].eventType == "toggle_single_display_maximize"
                  && state.audits[0].details["mode"] == "single_display_maximize")
        }

        // 8) .singleDisplayMaximize + nil windowID：不落审计。
        do {
            let state = makeState()
            manager.dispatchToggleRoute(
                route: .singleDisplayMaximize, operationID: "op-x0", triggerSource: "hotkey",
                resolvedWindowID: nil, resolvedIdentity: nil,
                resolvedWindowAX: nil, windowFrame: nil, windowIDField: "nil",
                environment: makeEnv(state))
            check("toggleDispatch: 单屏最大化无 windowID 不落审计",
                  state.maximizes.count == 1 && state.audits.isEmpty)
        }

        // 9) 生产依赖组装可构建（闭包体内真实动作不在 CI 触发）。
        let prodDispatch = WindowManager.productionToggleDispatchEnvironment(for: manager)
        check("toggleDispatch: 生产环境工厂可构建", true)
        // 9′) 生产 setCooldown 闭包体：只写进程内冷却表（windowID 0 不撞真实窗），
        // 断言后立即清除，不残留到同进程后续域。
        prodDispatch.setCooldown(0)
        check("toggleDispatch: 生产 setCooldown 写内存冷却表",
              MoveCooldownRegistry.shared.isInCooldown(windowID: 0))
        MoveCooldownRegistry.shared.clearCooldown(windowID: 0)
    }
}
