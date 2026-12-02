import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerOverlaySignalRegisterSeamTests.swift
// B356：ScreenOverlayManager.registerYabaiSignals 注入直测（YabaiSignalEnvironment）——
// 检查失败、已注册、Bundle 脚本命中、工作目录脚本命中、脚本缺失五臂。零 fork。

final class YabaiSignalSeamState: @unchecked Sendable {
    var results: [YabaiClient.YabaiResult?] = []
    var calls: [[String]] = []
    var bundlePath: String?
    var existingFiles: Set<String> = []
    var cwd = "/tmp/vibefocus-signal-work"

    func run(_ args: [String]) -> YabaiClient.YabaiResult? {
        calls.append(args)
        if results.count > 1 { return results.removeFirst() }
        return results.first ?? nil
    }
}

extension RunnerHarness {
    func runOverlaySignalRegisterSeamTests() {
        let state = YabaiSignalSeamState()
        let om = ScreenOverlayManager(startTimerAutomatically: false)

        func ok(_ stdout: String) -> YabaiClient.YabaiResult {
            YabaiClient.YabaiResult(exitCode: 0, stdout: stdout, stderr: "")
        }
        func fail() -> YabaiClient.YabaiResult {
            YabaiClient.YabaiResult(exitCode: 1, stdout: "", stderr: "boom")
        }
        func reset(
            results: [YabaiClient.YabaiResult?],
            bundlePath: String? = nil,
            existingFiles: Set<String> = []
        ) {
            state.results = results
            state.calls = []
            state.bundlePath = bundlePath
            state.existingFiles = existingFiles
        }
        func env() -> YabaiSignalEnvironment {
            YabaiSignalEnvironment(
                run: { state.run($0) },
                bundleScriptPath: { state.bundlePath },
                fileExists: { state.existingFiles.contains($0) },
                currentDirectory: { state.cwd })
        }

        // A. signal --list 失败 → 只发一次查询，不注册
        reset(results: [fail()])
        om.registerYabaiSignals(environment: env())
        check("overlaySignalRegister A: 检查失败早退且零注册",
              state.calls == [["-m", "signal", "--list"]])

        // B. 已注册 → 只发一次查询，不重复注册
        reset(results: [ok("vibefocus-space-changed")])
        om.registerYabaiSignals(environment: env())
        check("overlaySignalRegister B: 已注册不重复注册",
              state.calls == [["-m", "signal", "--list"]])

        // C. Bundle 脚本命中 → 用 Bundle 路径注册
        reset(results: [ok("[]"), nil], bundlePath: "/Apps/VF.app/Contents/Resources/yabai-space-changed.sh")
        om.registerYabaiSignals(environment: env())
        check("overlaySignalRegister C: Bundle 脚本命中注册",
              state.calls.count == 2
              && state.calls[1] == [
                  "-m", "signal", "--add",
                  "event=space_changed",
                  "action=\"/Apps/VF.app/Contents/Resources/yabai-space-changed.sh\"",
                  "label=vibefocus-space-changed",
              ])

        // D. Bundle 未命中、工作目录文件存在 → 用 cwd 拼接路径注册
        reset(results: [ok("[]"), nil], existingFiles: ["Resources/yabai-space-changed.sh"])
        om.registerYabaiSignals(environment: env())
        check("overlaySignalRegister D: 工作目录脚本命中注册",
              state.calls.count == 2
              && state.calls[1] == [
                  "-m", "signal", "--add",
                  "event=space_changed",
                  "action=\"\(state.cwd)/Resources/yabai-space-changed.sh\"",
                  "label=vibefocus-space-changed",
              ])

        // E. 两处都找不到脚本 → 只查询不注册
        reset(results: [ok("[]")])
        om.registerYabaiSignals(environment: env())
        check("overlaySignalRegister E: 脚本缺失只查询不注册",
              state.calls == [["-m", "signal", "--list"]])

        // F. 注销 → 只发 --remove 一条
        reset(results: [])
        om.unregisterYabaiSignals(environment: env())
        check("overlaySignalRegister F: 注销只发 --remove",
              state.calls == [["-m", "signal", "--remove", "vibefocus-space-changed"]])
    }
}
