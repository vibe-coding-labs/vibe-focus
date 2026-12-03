import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerOverlaySpaceQuerySeamTests.swift
// B354：ScreenOverlayManager 的 yabai 查询层注入直测（SpaceQueryEnvironment）——
// 路径守卫、display 映射缓存/查询、spaces 成功/退出码失败/JSON 形状失败/空列表、
// focused space 解析、全量快照解析。零 yabai fork。

final class SpaceQuerySeamState: @unchecked Sendable {
    var path: String? = "/usr/local/bin/yabai"
    var results: [YabaiClient.YabaiResult?] = []
    var calls: [[String]] = []

    func next(_ args: [String]) -> YabaiClient.YabaiResult? {
        calls.append(args)
        if results.count > 1 { return results.removeFirst() }
        return results.first ?? nil
    }
}

extension RunnerHarness {
    private func runSpaceQueryWait<T>(_ block: @escaping @MainActor () async -> T) -> T? {
        let box = SendableBox<T>()
        let sem = DispatchSemaphore(value: 0)
        Task { @MainActor in
            box.value = await block()
            sem.signal()
        }
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline {
            if sem.wait(timeout: .now() + 0.05) == .success { break }
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        return box.value
    }

    func runOverlaySpaceQuerySeamTests() {
        let state = SpaceQuerySeamState()
        let om = ScreenOverlayManager(startTimerAutomatically: false)

        func ok(_ stdout: String) -> YabaiClient.YabaiResult {
            YabaiClient.YabaiResult(exitCode: 0, stdout: stdout, stderr: "")
        }
        func fail() -> YabaiClient.YabaiResult {
            YabaiClient.YabaiResult(exitCode: 1, stdout: "", stderr: "boom")
        }
        func reset(path: String? = "/usr/local/bin/yabai", results: [YabaiClient.YabaiResult?]) {
            state.path = path
            state.results = results
            state.calls = []
        }
        func env() -> SpaceQueryEnvironment {
            SpaceQueryEnvironment(
                yabaiPath: { state.path },
                runAsync: { state.next($0) })
        }
        func perScreen(
            displayID: UInt32 = 42,
            cached: Int?,
            focused: Int? = nil
        ) -> (displayIndex: Int?, spaceIndex: Int?)? {
            runSpaceQueryWait {
                await om.getPerScreenSpaceIndexAsync(
                    displayID: displayID, cachedDisplayIndex: cached,
                    focusedSpaceIndex: focused, environment: env())
            }
        }

        // A. yabai 路径缺失 → 早退 (nil, nil)，零查询
        reset(path: nil, results: [])
        let noPath = perScreen(cached: 1)
        check("overlaySpaceQuery A: 路径缺失早退且零 fork",
              noPath?.displayIndex == nil && noPath?.spaceIndex == nil && state.calls.isEmpty)

        // B. 缓存 displayIndex + spaces 退出码失败 → (displayIndex, nil)
        reset(results: [fail()])
        let failed = perScreen(cached: 2)
        check("overlaySpaceQuery B: spaces 查询失败 → spaceIndex nil",
              failed?.displayIndex == 2 && failed?.spaceIndex == nil)

        // C. 缓存 displayIndex + 非法 JSON → (displayIndex, nil)
        reset(results: [ok("not-json-garbage")])
        let badJSON = perScreen(cached: 2)
        check("overlaySpaceQuery C: spaces JSON 形状失败 → spaceIndex nil",
              badJSON?.displayIndex == 2 && badJSON?.spaceIndex == nil)

        // D. 缓存 displayIndex + 空列表 → (displayIndex, nil)
        reset(results: [ok("[]")])
        let empty = perScreen(cached: 2)
        check("overlaySpaceQuery D: 空 space 列表 → spaceIndex nil",
              empty?.displayIndex == 2 && empty?.spaceIndex == nil)

        // E. 缓存 displayIndex + focused 命中 → 位次
        reset(results: [ok("""
        [{"index":5,"is-visible":true,"has-focus":false},
         {"index":9,"is-visible":false,"has-focus":true}]
        """)])
        let focused = perScreen(cached: 2, focused: 9)
        check("overlaySpaceQuery E: focused 命中返回位次",
              focused?.displayIndex == 2 && focused?.spaceIndex == 2)

        // F. 未缓存 displayIndex → 先查 displays 映射，再查 spaces
        reset(results: [
            ok("""
            [{"id":42,"index":3},{"id":7,"index":1}]
            """),
            ok("""
            [{"index":7,"is-visible":true,"has-focus":false}]
            """)
        ])
        let uncached = perScreen(cached: nil, focused: 7)
        check("overlaySpaceQuery F: displayIndex 未缓存时查询映射并解析",
              uncached?.displayIndex == 3 && uncached?.spaceIndex == 1
              && state.calls.count == 2)

        // G. 未缓存 displayIndex + displays 无匹配 → (nil, nil)
        reset(results: [ok("""
        [{"id":7,"index":1}]
        """)])
        let noMatch = perScreen(cached: nil)
        check("overlaySpaceQuery G: display 无匹配 → 早退 (nil,nil)",
              noMatch?.displayIndex == nil && noMatch?.spaceIndex == nil)

        // H. queryDisplayIndexAsync：退出码失败 / 非法形状 / 正常映射
        reset(results: [fail()])
        let displaysFail = runSpaceQueryWait {
            await om.queryDisplayIndexAsync(
                displayID: 42, environment: env())
        }
        reset(results: [ok("{}")])
        let displaysShape = runSpaceQueryWait {
            await om.queryDisplayIndexAsync(
                displayID: 42, environment: env())
        }
        reset(results: [ok("""
        [{"id":42,"index":5}]
        """)])
        let displaysOK = runSpaceQueryWait {
            await om.queryDisplayIndexAsync(
                displayID: 42, environment: env())
        }
        // B374：runSpaceQueryWait 返回 T?，而 T 本身是 Optional（queryXxx 的失败臂）→
        // 双层可选。`.some(nil) == nil` 恒 false（Task 完成时断言恒红）、外层 nil 时恒绿
        // （CI 竞速假绿）——断言必须先 `?? nil` 展平一层再比较（探针三态实证）。
        check("overlaySpaceQuery H: display 映射三态",
              (displaysFail ?? nil) == nil && (displaysShape ?? nil) == nil && (displaysOK ?? nil) == 5)

        // I. queryFocusedSpaceIndexAsync：失败 / 非法 JSON / 正常
        reset(results: [fail()])
        let focusFail = runSpaceQueryWait {
            await om.queryFocusedSpaceIndexAsync(environment: env())
        }
        reset(results: [ok("nope")])
        let focusShape = runSpaceQueryWait {
            await om.queryFocusedSpaceIndexAsync(environment: env())
        }
        reset(results: [ok(#"{"index":8}"#)])
        let focusOK = runSpaceQueryWait {
            await om.queryFocusedSpaceIndexAsync(environment: env())
        }
        check("overlaySpaceQuery I: focused space 三态",
              (focusFail ?? nil) == nil && (focusShape ?? nil) == nil && (focusOK ?? nil) == 8)

        // J. queryAllSpacesSnapshotAsync：失败 / 非法 JSON / 正常（缺 display 条目被跳过）
        reset(results: [fail()])
        let allFail = runSpaceQueryWait {
            await om.queryAllSpacesSnapshotAsync(environment: env())
        }
        reset(results: [ok("[]garbage")])
        let allShape = runSpaceQueryWait {
            await om.queryAllSpacesSnapshotAsync(environment: env())
        }
        reset(results: [ok("""
        [{"index":1,"display":1,"is-visible":true,"has-focus":true},
         {"index":2,"is-visible":false,"has-focus":false}]
        """)])
        let allOK = runSpaceQueryWait {
            await om.queryAllSpacesSnapshotAsync(environment: env())
        }
        // 双可选展开：runSpaceQueryWait 返回 T?，T 本身是 [AllSpaceSnapshot]?。
        // B374：失败臂的 == nil 判断同样要展平（.some(nil) == nil 恒 false）。
        let allOKValue = allOK ?? nil
        check("overlaySpaceQuery J: 全量快照三态（缺 display 跳过）",
              (allFail ?? nil) == nil && (allShape ?? nil) == nil
              && allOKValue?.count == 1 && allOKValue?.first?.index == 1
              && allOKValue?.first?.display == 1)

        // K. queryYabaiSpacesAsync 直接调用：成功解析出条目
        reset(results: [ok("""
        [{"index":3,"is-visible":true,"has-focus":true}]
        """)])
        let spacesOK = runSpaceQueryWait {
            await om.queryYabaiSpacesAsync(
                forDisplayIndex: 1, environment: env())
        }
        check("overlaySpaceQuery K: 单 display spaces 解析",
              spacesOK == [SpaceSnapshot(index: 3, isVisible: true, hasFocus: true)]
              && state.calls == [["-m", "query", "--spaces", "--display", "1"]])
    }
}
