import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerMoveToMainShellSeamTests.swift — B339：moveWindowToMainScreen
// 壳层编排（归因记账 / 离屏救援 / 管线执行 / 失败回滚 / 收尾记账）的确定性穷尽。
// 管线本体已由 MoveToMainPipeline 假 IO 域锁定；本域补的是壳层对四种结局的
// 收尾契约：失败已改窗→回滚并落快照、失败未改窗→不回滚、已在主屏→不记到达、
// 移动成功→记到达。零 yabai/AX、零生产 DB 写。

final class MoveToMainShellState: @unchecked Sendable {
    var sections: [(name: String, fields: [String: String])] = []
    var endSections = 0
    var attributions: [UInt32] = []
    var rescues: [(windowID: UInt32, op: String)] = []
    var pipelineCalls: [(identity: WindowIdentity, op: String, ax: AXUIElement?, orig: CGRect?)] = []
    var pipelineResult: MoveToMainPipeline.RunResult!
    var rollbacks: [(windowID: UInt32, frame: CGRect, op: String)] = []
    var rollbackResult = true
    var perf: [String] = []
    var snapshots: [String] = []
}

extension RunnerHarness {
    private func makeMoveShellEnv(_ state: MoveToMainShellState) -> MoveToMainShellEnvironment {
        MoveToMainShellEnvironment(
            beginSection: { state.sections.append((name: $0, fields: $1)) },
            endSection: { state.endSections += 1 },
            recordAttribution: { state.attributions.append($0) },
            rescueOffScreen: { state.rescues.append((windowID: $0, op: $1)) },
            runPipeline: { identity, op, ax, orig, _ in
                state.pipelineCalls.append((identity: identity, op: op, ax: ax, orig: orig))
                return state.pipelineResult
            },
            rollbackMove: { windowID, frame, op in
                state.rollbacks.append((windowID: windowID, frame: frame, op: op))
                return state.rollbackResult
            },
            recordPerf: { state.perf.append($0) },
            writeSnapshot: { state.snapshots.append($0) }
        )
    }

    private func makeMoveResult(
        outcome: MoveToMainPipeline.Outcome,
        origFrame: CGRect?,
        windowID: UInt32?,
        didModifyWindow: Bool
    ) -> MoveToMainPipeline.RunResult {
        var ctx = MoveToMainPipeline.RunContext()
        ctx.origFrame = origFrame
        ctx.windowID = windowID
        ctx.didModifyWindow = didModifyWindow
        return MoveToMainPipeline.RunResult(outcome: outcome, timings: .init(), ctx: ctx)
    }

    func runMoveToMainShellSeamTests() {
        print("\n=== MoveToMainShellSeam (B339) ===")
        let wm = WindowManager()
        let identity = WindowIdentity(
            windowID: 700, pid: 1234,
            bundleIdentifier: "com.googlecode.iterm2",
            appName: "iTerm2", title: "shell-seam")
        let origFrame = CGRect(x: 10, y: 20, width: 300, height: 200)

        // ===== A. 失败 + 已改窗 → 回滚原帧、落 ok 指标与快照 =====
        do {
            let state = MoveToMainShellState()
            state.pipelineResult = makeMoveResult(
                outcome: .failed(stage: "apply"), origFrame: origFrame,
                windowID: 999, didModifyWindow: true)
            let ok = wm.moveWindowToMainScreen(
                identity: identity, reason: .manualHotkey, sessionID: nil,
                shellEnvironment: makeMoveShellEnv(state))
            check("moveShell: 失败已改窗 → 返回 false", ok == false)
            check("moveShell: 失败已改窗 → 用管线 effective ID 回滚原帧",
                  state.rollbacks.count == 1
                  && state.rollbacks.first?.windowID == 999
                  && state.rollbacks.first?.frame == origFrame
                  && state.rollbacks.first?.op == state.pipelineCalls.first?.op)
            check("moveShell: 回滚成功 → ok 指标 + rollback 快照",
                  state.perf == ["move.rollback.ok"] && state.snapshots == ["rollback"])
            check("moveShell: 入口归因与性能区间/离屏救援各一次",
                  state.attributions == [700] && state.sections.count == 1
                  && state.sections.first?.name == "move.toMain"
                  && state.endSections == 1 && state.rescues.count == 1
                  && state.rescues.first?.windowID == 700)
        }

        // ===== B. 失败 + 回滚写失败 → failed 指标（仍落快照） =====
        do {
            let state = MoveToMainShellState()
            state.pipelineResult = makeMoveResult(
                outcome: .failed(stage: "postCheck"), origFrame: origFrame,
                windowID: 999, didModifyWindow: true)
            state.rollbackResult = false
            let ok = wm.moveWindowToMainScreen(
                identity: identity, reason: .manualHotkey, sessionID: nil,
                shellEnvironment: makeMoveShellEnv(state))
            check("moveShell: 回滚失败 → failed 指标 + 快照 + 返回 false",
                  ok == false && state.rollbacks.count == 1
                  && state.perf == ["move.rollback.failed"]
                  && state.snapshots == ["rollback"])
        }

        // ===== C. 失败但窗从未被改过 → 不回滚、不落快照 =====
        do {
            let state = MoveToMainShellState()
            state.pipelineResult = makeMoveResult(
                outcome: .failed(stage: "resolveWindow"), origFrame: origFrame,
                windowID: nil, didModifyWindow: false)
            let ok = wm.moveWindowToMainScreen(
                identity: identity, reason: .manualHotkey, sessionID: nil,
                shellEnvironment: makeMoveShellEnv(state))
            check("moveShell: 失败未改窗 → 零回滚/零指标/零快照",
                  ok == false && state.rollbacks.isEmpty
                  && state.perf.isEmpty && state.snapshots.isEmpty)
        }

        // ===== D. 已在主屏 → true 且不记到达归因 =====
        do {
            let state = MoveToMainShellState()
            state.pipelineResult = makeMoveResult(
                outcome: .alreadyOnMain, origFrame: nil,
                windowID: 700, didModifyWindow: false)
            let ok = wm.moveWindowToMainScreen(
                identity: identity, reason: .manualHotkey, sessionID: nil,
                shellEnvironment: makeMoveShellEnv(state))
            check("moveShell: 已在主屏 → true、仅入口归因、零回滚",
                  ok && state.attributions == [700] && state.rollbacks.isEmpty
                  && state.perf.isEmpty)
        }

        // ===== E. 移动成功 → true 且按 effective ID 追加到达归因 =====
        do {
            let state = MoveToMainShellState()
            state.pipelineResult = makeMoveResult(
                outcome: .moved(effectiveWindowID: 777), origFrame: origFrame,
                windowID: 700, didModifyWindow: true)
            let ok = wm.moveWindowToMainScreen(
                identity: identity, reason: .manualHotkey, sessionID: nil,
                shellEnvironment: makeMoveShellEnv(state))
            check("moveShell: 移动成功 → true、入口+到达两次归因、零回滚",
                  ok && state.attributions == [700, 777]
                  && state.rollbacks.isEmpty && state.perf.isEmpty)
            check("moveShell: 管线收到入口 identity/op 与已知 AX/原帧",
                  state.pipelineCalls.count == 1
                  && state.pipelineCalls.first?.identity == identity
                  && state.pipelineCalls.first?.ax == nil
                  && state.pipelineCalls.first?.orig == nil)
        }

        // ===== F. 生产工厂可组装（只开合性能区间，不触发真实移动） =====
        do {
            let prod = WindowManager.productionMoveToMainShellEnvironment(
                for: wm, reason: .manualHotkey)
            prod.beginSection("move.toMain.smoke", ["op": "smoke"])
            prod.endSection()
            check("moveShell: 生产环境工厂可组装且区间可开合", true)
        }
    }
}
