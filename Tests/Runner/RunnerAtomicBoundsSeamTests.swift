import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerAtomicBoundsSeamTests.swift — B338：iTerm2 原子 bounds
// 跨屏通道的确定性穷尽。靶：attemptAtomicBoundsMove 的 bundle 白名单 / displayID
// 跨屏门控 + moveWindowToFrameViaAtomicBounds 的投递与收敛轮询。
// 通过 AtomicBoundsEnvironment 注入 bundle 判定、displayID、osascript 与轮询，
// 六条门控分支全部零 fork、零真实窗口移动地跑通；生产工厂另做组装冒烟。

final class AtomicBoundsGateState: @unchecked Sendable {
    var bundleID: String? = "com.googlecode.iterm2"
    var displayIDs: [(rect: CGRect, id: UInt32?)] = []
    var osascriptResult: YabaiClient.YabaiResult? =
        YabaiClient.YabaiResult(exitCode: 0, stdout: "", stderr: "")
    var osascriptScripts: [String] = []
    var pollOutcome: ConditionPollOutcome = .satisfied(checks: 1)
    var pollCalls = 0
    var lastConditionResult: Bool?
    var windowBounds: [UInt32: CGRect] = [:]

    var bundleQueries: [pid_t] = []
    var displayQueries: [CGRect] = []

    func displayID(for rect: CGRect) -> UInt32? {
        displayQueries.append(rect)
        return displayIDs.first(where: { $0.rect == rect })?.id
    }
}

extension RunnerHarness {
    private func makeAtomicBoundsEnv(_ state: AtomicBoundsGateState) -> AtomicBoundsEnvironment {
        AtomicBoundsEnvironment(
            bundleIdentifier: { pid in
                state.bundleQueries.append(pid)
                return state.bundleID
            },
            displayID: { state.displayID(for: $0) },
            runOsascript: { script in
                state.osascriptScripts.append(script)
                return state.osascriptResult
            },
            waitUntil: { _, _, _, condition in
                state.pollCalls += 1
                state.lastConditionResult = condition()
                return state.pollOutcome
            },
            cgWindowBounds: { state.windowBounds[$0] }
        )
    }

    func runAtomicBoundsSeamTests() {
        print("\n=== AtomicBoundsSeam (B338) ===")
        let wm = WindowManager()
        let target = CGRect(x: 100, y: 200, width: 640, height: 480)
        let source = CGRect(x: 10, y: 20, width: 800, height: 600)

        // ===== A. 无 yabai pid → 不进原子通道（零 bundle/display 查询） =====
        do {
            let state = AtomicBoundsGateState()
            let ok = wm.attemptAtomicBoundsMove(
                windowID: 1, frame: target, op: "atomic-a", stage: "a",
                preWriteBounds: source, yabaiPID: nil,
                environment: nil, atomicEnvironment: makeAtomicBoundsEnv(state))
            check("atomicBoundsSeam: 无 pid → false 且零探测",
                  ok == false && state.bundleQueries.isEmpty && state.displayQueries.isEmpty)
        }

        // ===== B. bundle 不在白名单 → 不解析 displayID =====
        do {
            let state = AtomicBoundsGateState()
            state.bundleID = "com.apple.Safari"
            let ok = wm.attemptAtomicBoundsMove(
                windowID: 2, frame: target, op: "atomic-b", stage: "b",
                preWriteBounds: source, yabaiPID: 4242,
                environment: nil, atomicEnvironment: makeAtomicBoundsEnv(state))
            check("atomicBoundsSeam: 非 iTerm2 → false 且零 displayID 查询",
                  ok == false && state.bundleQueries == [4242] && state.displayQueries.isEmpty)
        }

        // ===== C. 写前帧缺失（displayID 不可得）→ 保守判同屏 =====
        do {
            let state = AtomicBoundsGateState()
            state.displayIDs = [(target, 7)]
            let ok = wm.attemptAtomicBoundsMove(
                windowID: 3, frame: target, op: "atomic-c", stage: "c",
                preWriteBounds: nil, yabaiPID: 4242,
                environment: nil, atomicEnvironment: makeAtomicBoundsEnv(state))
            check("atomicBoundsSeam: 写前帧缺失 → false（仅查目标 displayID）",
                  ok == false && state.displayQueries == [target]
                  && state.osascriptScripts.isEmpty)
        }

        // ===== D. 目标 displayID 不可得 → 保守判同屏 =====
        do {
            let state = AtomicBoundsGateState()
            state.displayIDs = [(source, 1)]
            let ok = wm.attemptAtomicBoundsMove(
                windowID: 4, frame: target, op: "atomic-d", stage: "d",
                preWriteBounds: source, yabaiPID: 4242,
                environment: nil, atomicEnvironment: makeAtomicBoundsEnv(state))
            check("atomicBoundsSeam: 目标 displayID 缺失 → false",
                  ok == false && state.displayQueries == [source, target]
                  && state.osascriptScripts.isEmpty)
        }

        // ===== E. 同屏 → 不启用原子通道 =====
        do {
            let state = AtomicBoundsGateState()
            state.displayIDs = [(source, 1), (target, 1)]
            let ok = wm.attemptAtomicBoundsMove(
                windowID: 5, frame: target, op: "atomic-e", stage: "e",
                preWriteBounds: source, yabaiPID: 4242,
                environment: nil, atomicEnvironment: makeAtomicBoundsEnv(state))
            check("atomicBoundsSeam: 同屏 → false 且零 osascript",
                  ok == false && state.osascriptScripts.isEmpty)
        }

        // ===== F. 跨屏 + osascript 无结果 → false =====
        do {
            let state = AtomicBoundsGateState()
            state.displayIDs = [(source, 1), (target, 2)]
            state.osascriptResult = nil
            let ok = wm.attemptAtomicBoundsMove(
                windowID: 6, frame: target, op: "atomic-f", stage: "f",
                preWriteBounds: source, yabaiPID: 4242,
                environment: nil, atomicEnvironment: makeAtomicBoundsEnv(state))
            check("atomicBoundsSeam: 跨屏投递 nil → false",
                  ok == false && state.osascriptScripts.count == 1
                  && state.pollCalls == 0)
        }

        // ===== G. 跨屏 + osascript 非零退出 → false（不进入轮询） =====
        do {
            let state = AtomicBoundsGateState()
            state.displayIDs = [(source, 1), (target, 2)]
            state.osascriptResult = YabaiClient.YabaiResult(exitCode: 1, stdout: "", stderr: "boom")
            let ok = wm.attemptAtomicBoundsMove(
                windowID: 7, frame: target, op: "atomic-g", stage: "g",
                preWriteBounds: source, yabaiPID: 4242,
                environment: nil, atomicEnvironment: makeAtomicBoundsEnv(state))
            check("atomicBoundsSeam: 跨屏投递失败 → false 且零轮询",
                  ok == false && state.pollCalls == 0)
        }

        // ===== H. 跨屏 + 投递成功 + 收敛 → true（脚本含目标 bounds） =====
        do {
            let state = AtomicBoundsGateState()
            state.displayIDs = [(source, 1), (target, 2)]
            state.windowBounds = [8: target]
            state.pollOutcome = .satisfied(checks: 1)
            let ok = wm.attemptAtomicBoundsMove(
                windowID: 8, frame: target, op: "atomic-h", stage: "h",
                preWriteBounds: source, yabaiPID: 4242,
                environment: nil, atomicEnvironment: makeAtomicBoundsEnv(state))
            check("atomicBoundsSeam: 跨屏收敛 → true",
                  ok && state.pollCalls == 1 && state.lastConditionResult == true)
            check("atomicBoundsSeam: 原子脚本携带目标窗口与 bounds",
                  state.osascriptScripts.first?.contains("window id 8") == true
                  && state.osascriptScripts.first?.contains("\(Int(target.maxX))") == true)
        }

        // ===== I. 跨屏 + 投递成功 + 预算耗尽 → false（读回未达标） =====
        do {
            let state = AtomicBoundsGateState()
            state.displayIDs = [(source, 1), (target, 2)]
            state.windowBounds = [9: source]
            state.pollOutcome = .exhausted
            let ok = wm.attemptAtomicBoundsMove(
                windowID: 9, frame: target, op: "atomic-i", stage: "i",
                preWriteBounds: source, yabaiPID: 4242,
                environment: nil, atomicEnvironment: makeAtomicBoundsEnv(state))
            check("atomicBoundsSeam: 跨屏不收敛 → false 且轮询条件为假",
                  ok == false && state.pollCalls == 1 && state.lastConditionResult == false)
        }

        // ===== J. 生产工厂可组装（纯闭包创建，不触发 fork/写） =====
        do {
            let prod = WindowManager.productionAtomicBoundsEnvironment(for: wm)
            _ = prod.bundleIdentifier(getpid())
            check("atomicBoundsSeam: 生产环境工厂可组装", true)

            // J′. 生产闭包体真实执行（B373）：轮询首查满足零 sleep；单窗 CG 查询
            // 幻影窗口零副作用；osascript 走无害 "return 1"（不触 UI/不写文件）。
            let poll = prod.waitUntil(1, 10, { _ in }, { true })
            check("atomicBoundsSeam: 生产 waitUntil 首查即满足", poll == .satisfied(checks: 1))
            check("atomicBoundsSeam: 生产 cgWindowBounds 幻影窗口 nil",
                  prod.cgWindowBounds(0xB373) == nil)
            let osa = prod.runOsascript("return 1")
            check("atomicBoundsSeam: 生产 osascript 可执行（return 1 退出 0）",
                  osa?.exitCode == 0)
        }
    }
}
