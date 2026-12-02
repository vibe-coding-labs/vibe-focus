import AppKit
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerTitleEditorEditSeamTests.swift
// 靶：TitleEditorService.editTitle（Ctrl+T 手动改名编排，TitleEditorEditEnvironment
// 注入）——防重入、无前台 app、非终端前台、无焦点窗四道守卫；弹窗取消/空标题；
// Terminal/iTerm2 成功改名与用户命名标记；设置窗隐藏/恢复顺序；窗口号两段读取。
// 零模态弹窗、零 AX 写、零 AppleScript/TTY fork。

final class TitleEditorEditSeamState: @unchecked Sendable {
    var frontApp: (bundleID: String?, pid: pid_t)?
    var frontAppCalls = 0
    var terminalBundles: Set<String> = ["com.apple.Terminal", "com.googlecode.iterm2"]
    var lastTerminalArg: String?
    var focusedWindow: AXUIElement?
    var focusedCalls = 0
    var windowTitle: String? = "old title"
    var handles: [UInt32?] = []
    var handleCalls = 0
    var tty: String?
    var ttyArgs: [String] = []
    var settingsVisible = false
    var hideCalls = 0
    var restoreCalls = 0
    var activateAppCalls = 0
    var activateFrontPids: [pid_t] = []
    var promptResult: String?
    var promptArgs: [String] = []
    var applied: [(title: String, pid: pid_t, bundleID: String, tty: String?)] = []
    var events: [String] = []
}

extension RunnerHarness {

    private func makeTitleEditorEditEnv(
        _ state: TitleEditorEditSeamState
    ) -> TitleEditorEditEnvironment {
        TitleEditorEditEnvironment(
            frontmostApp: {
                state.frontAppCalls += 1
                return state.frontApp
            },
            isTerminalBundle: { bundleID in
                state.lastTerminalArg = bundleID
                return state.terminalBundles.contains(bundleID)
            },
            focusedWindow: { _ in
                state.focusedCalls += 1
                return state.focusedWindow
            },
            windowTitle: { _ in state.windowTitle },
            windowHandle: { _ in
                let index = state.handleCalls
                state.handleCalls += 1
                if index < state.handles.count {
                    return state.handles[index]
                }
                return nil
            },
            captureTTY: { bundleID in
                state.ttyArgs.append(bundleID)
                return state.tty
            },
            settingsWindowState: {
                TitleEditorSettingsWindowState(
                    isVisible: state.settingsVisible,
                    hide: {
                        state.hideCalls += 1
                        state.events.append("hide")
                    },
                    restore: {
                        state.restoreCalls += 1
                        state.events.append("restore")
                    }
                )
            },
            activateApp: {
                state.activateAppCalls += 1
                state.events.append("activateApp")
            },
            activateFrontApp: { pid in
                state.activateFrontPids.append(pid)
                state.events.append("activateFront")
            },
            promptTitle: { currentTitle in
                state.promptArgs.append(currentTitle)
                state.events.append("prompt")
                return state.promptResult
            },
            applyTitle: { title, _, pid, bundleID, tty in
                state.applied.append((title, pid, bundleID, tty))
                state.events.append("apply")
            }
        )
    }

    func runTitleEditorEditSeamTests() {
        print("\n=== TitleEditorEditSeam ===")
        let service = TitleEditorService()
        let state = TitleEditorEditSeamState()
        let env = makeTitleEditorEditEnv(state)
        let window = AXUIElementCreateSystemWide()
        defer {
            service.isEditing = false
            service.userRenamedWindowIDs.removeAll()
        }

        func resetState() {
            state.frontApp = ("com.apple.Terminal", 4242)
            state.frontAppCalls = 0
            state.terminalBundles = ["com.apple.Terminal", "com.googlecode.iterm2"]
            state.lastTerminalArg = nil
            state.focusedWindow = window
            state.focusedCalls = 0
            state.windowTitle = "old title"
            state.handles = [42, 42]
            state.handleCalls = 0
            state.tty = "/dev/ttys001"
            state.ttyArgs = []
            state.settingsVisible = false
            state.hideCalls = 0
            state.restoreCalls = 0
            state.activateAppCalls = 0
            state.activateFrontPids = []
            state.promptResult = "New Title"
            state.promptArgs = []
            state.applied = []
            state.events = []
            service.isEditing = false
            service.userRenamedWindowIDs.removeAll()
        }

        // A. 防重入：isEditing 期间直接忽略，连前台探测都不做
        resetState()
        service.isEditing = true
        service.editTitle(environment: env)
        check("titleEdit A1: 防重入期间不探测前台/不弹窗",
              state.frontAppCalls == 0 && state.promptArgs.isEmpty && state.applied.isEmpty)
        service.isEditing = false

        // B. 无前台 app
        resetState()
        state.frontApp = nil
        service.editTitle(environment: env)
        check("titleEdit B1: 无前台 app 静默返回",
              state.frontAppCalls == 1 && state.promptArgs.isEmpty && state.applied.isEmpty)

        // C. 前台不是终端
        resetState()
        state.frontApp = ("com.apple.finder", 7)
        service.editTitle(environment: env)
        check("titleEdit C1: 非终端前台不取焦点窗/不弹窗",
              state.lastTerminalArg == "com.apple.finder"
              && state.focusedCalls == 0 && state.promptArgs.isEmpty)

        // D. 终端前台但取不到焦点窗
        resetState()
        state.focusedWindow = nil
        service.editTitle(environment: env)
        check("titleEdit D1: 无焦点窗静默返回",
              state.focusedCalls == 1 && state.promptArgs.isEmpty && state.applied.isEmpty)

        // E. 弹窗取消：不应用、不标记，终端仍被两次激活
        resetState()
        state.promptResult = nil
        service.editTitle(environment: env)
        check("titleEdit E1: 取消不改名不标记",
              state.applied.isEmpty && service.userRenamedWindowIDs.isEmpty)
        check("titleEdit E2: 取消后仍两次激活终端",
              state.activateFrontPids == [4242, 4242] && state.activateAppCalls == 1)
        check("titleEdit E3: 弹窗带当前标题",
              state.promptArgs == ["old title"] && state.ttyArgs == ["com.apple.Terminal"])

        // F. OK 但标题为空：不应用
        resetState()
        state.promptResult = ""
        service.editTitle(environment: env)
        check("titleEdit F1: 空标题不应用不改名",
              state.applied.isEmpty && service.userRenamedWindowIDs.isEmpty)

        // G. Terminal 成功改名：两次窗口号读取、用户命名标记、三参应用
        resetState()
        service.editTitle(environment: env)
        check("titleEdit G1: 应用标题/pid/bundle/tty 全量传递",
              state.applied.count == 1
              && state.applied.first?.title == "New Title"
              && state.applied.first?.pid == 4242
              && state.applied.first?.bundleID == "com.apple.Terminal"
              && state.applied.first?.tty == "/dev/ttys001")
        check("titleEdit G2: 用户命名窗口被标记且读两次窗口号",
              service.userRenamedWindowIDs == [42] && state.handleCalls == 2)
        check("titleEdit G3: 两次激活终端、一次激活本 app",
              state.activateFrontPids == [4242, 4242] && state.activateAppCalls == 1)

        // H. iTerm2 成功改名：tty 同样透传
        resetState()
        state.frontApp = ("com.googlecode.iterm2", 5151)
        state.tty = "/dev/ttys009"
        service.editTitle(environment: env)
        check("titleEdit H1: iTerm2 走同一编排并透传 tty",
              state.applied.first?.bundleID == "com.googlecode.iterm2"
              && state.applied.first?.tty == "/dev/ttys009"
              && state.ttyArgs == ["com.googlecode.iterm2"])

        // I. 设置窗可见：弹窗前隐藏、应用后最后恢复
        resetState()
        state.settingsVisible = true
        service.editTitle(environment: env)
        check("titleEdit I1: 设置窗隐藏/恢复各一次",
              state.hideCalls == 1 && state.restoreCalls == 1)
        check("titleEdit I2: 隐藏先于激活、恢复在应用之后",
              state.events.first == "hide" && state.events.last == "restore"
              && state.events.contains("apply"))
        check("titleEdit I3: 可见设置窗不阻断改名",
              state.applied.count == 1 && service.userRenamedWindowIDs == [42])

        // J. 两段窗口号都取不到：不标记但仍应用
        resetState()
        state.handles = [nil, nil]
        service.editTitle(environment: env)
        check("titleEdit J1: 无窗口号不标记但标题仍应用",
              service.userRenamedWindowIDs.isEmpty
              && state.applied.count == 1 && state.handleCalls == 2)

        // K. 弹窗前有窗口号、弹窗后丢失：不标记但标题仍应用
        resetState()
        state.handles = [42, nil]
        service.editTitle(environment: env)
        check("titleEdit K1: 标记阶段窗口号丢失则跳过标记",
              service.userRenamedWindowIDs.isEmpty && state.applied.count == 1)

        // L. tty 捕获失败：应用仍执行、tty 传 nil
        resetState()
        state.tty = nil
        service.editTitle(environment: env)
        check("titleEdit L1: tty 缺失仍应用且 tty 为 nil",
              state.applied.count == 1 && state.applied.first?.tty == nil)

        // M. bundleID 为 nil：按空串判非终端
        resetState()
        state.frontApp = (nil, 1)
        service.editTitle(environment: env)
        check("titleEdit M1: bundleID nil 归一为空串后拒绝",
              state.lastTerminalArg == "" && state.promptArgs.isEmpty)

        // N. 生产环境工厂闭包体（B373 安全子集）：只调用只读/无副作用闭包——
        // 前台 app / 终端判定 / 焦点窗 / 标题与窗口号读取 / 设置窗状态 hide。
        // 不调 captureTTY 的 Terminal/iTerm2 分支（会触发 AppleScript/TCC）、
        // 不调 promptTitle（NSAlert 模态）、不调 activate*/applyTitle（真实改名）。
        // 设置窗只 hide 不 restore：restore=orderFront 会把从未显示过的 SwiftUI
        // 全树拉上屏（B268 AttributeGraph cycle 硬崩风险 + 零窗口纪律）。
        do {
            let prod = TitleEditorService.productionEditEnvironment(for: service)
            _ = prod.frontmostApp()
            check("titleEditProd: 生产 isTerminalBundle 识别 Terminal",
                  prod.isTerminalBundle("com.apple.Terminal")
                  && !prod.isTerminalBundle("com.example.noterm"))
            _ = prod.focusedWindow(getpid())
            let sysWide = AXUIElementCreateSystemWide()
            _ = prod.windowTitle(sysWide)
            _ = prod.windowHandle(sysWide)
            check("titleEditProd: 生产 captureTTY 非终端 bundle → nil",
                  prod.captureTTY("com.example.noterm") == nil)
            let settingsState = prod.settingsWindowState()
            settingsState.hide()
            check("titleEditProd: 生产设置窗 hide 不拉窗上屏",
                  SettingsWindowController.shared.window?.isVisible != true)
        }
    }
}
