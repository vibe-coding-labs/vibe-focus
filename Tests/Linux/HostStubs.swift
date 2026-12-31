import Foundation

// Tests/Linux/HostStubs.swift — Linux 纯逻辑直测通道的宿主类最小桩。
//
// 一批「纯逻辑扩展文件」（ClaudeHookServer+Pure、HookEventHandler 三个决策文件、
// TitleEditorService+ScriptDecision、ToggleEngine+Restore+Decision）在 macOS 真身
// 上挂在 AppKit/Carbon/GCDWebServer 宿主类上；Linux 没有这些框架，扩展体本身只含
// 静态纯函数与值类型。本文件给出宿主类的最小声明（无行为），让扩展里的真实源码
// 在 Linux 直接编译并由 Tests/Linux/PureLogicTests.swift 直测。
//
// 仅被 scripts/linux_pure_logic_tests.sh / linux_pure_logic_coverage.sh 编译，
// 不进入 SwiftPM target；生产行为由 macOS Runner 断言锁定。

@MainActor
final class HookEventHandler {
    static let shared = HookEventHandler()
}

@MainActor
final class ClaudeHookServer: ObservableObject {
    static let shared = ClaudeHookServer()
    /// 最小占位：RemoteSpoolDrain 回灌调用点引用（Linux 不跑真实 hook 分发）。
    /// DR3（2026-12-31）：记录每次调用的 headers（供 token 头断言），默认空表。
    nonisolated(unsafe) static var lastHeaders: [String: String] = [:]
    nonisolated(unsafe) static var recordedHeaders: [[String: String]] = []
    func handleHookRequest(body: Data, query: [String: String], headers: [String: String], peerAddress: String?) async -> (Int, Data) {
        Self.lastHeaders = headers
        Self.recordedHeaders.append(headers)
        return (200, Data())
    }
}

@MainActor
final class TitleEditorService {}

/// SessionWindowRegistry 最小桩（HookEventHandler+Notification / +Remote 真身引用；
/// 纯逻辑通道不测注册表真身，仅提供 setLastEventDescription/touch 占位）。
@MainActor
final class SessionWindowRegistry {
    static let shared = SessionWindowRegistry()
    nonisolated(unsafe) static var lastDescription = ""
    nonisolated(unsafe) static var touchedSessions: [String] = []
    func setLastEventDescription(_ message: String) { Self.lastDescription = message }
    func touch(sessionID: String, message: String? = nil) { Self.touchedSessions.append(sessionID) }
}

/// 通知投递抽象最小桩（HookEventHandler+Notification 的默认参数 UserNotificationPoster.shared）
@MainActor
final class UserNotificationPoster {
    static let shared = UserNotificationPoster()
    func post(_ content: HookNotificationContent) async -> Bool { return false }
}

extension UserNotificationPoster: NotificationPosting {}

final class ToggleEngine {}

// MARK: - Thread.main（Linux swift-corelibs-foundation 无该静态属性）
extension Thread {
    static var main: Thread { Thread.current }
}

// MARK: - BacktraceSampler 最小桩（PerfMonitor 运行时引用；Linux 无 mach 线程采样）
enum BacktraceSampler {
    static func captureMainThreadPortOnLaunch() {}
    /// T3（2026-12-27）：默认返回固定 2 帧占位样本，让 PerfMonitor ≥1s 停顿的采样/
    /// 符号化分支（stackSummary="sampled(2 frames)" 与异步 symbolize 日志）在 Linux
    /// 可覆盖；测试可置空验证「采样返回空 → stackSummary=nil」分支。
    nonisolated(unsafe) static var nextSample: [UInt] = [0x1000, 0x2000]
    static func sampleMainThread(maxFrames: Int = 32) -> [UInt] { nextSample }
    static func symbolize(_ addresses: [UInt]) -> [String] { addresses.map { "sym\(String($0, radix: 16))" } }
}

// MARK: - AppKit 最小桩（TerminalRegistry 用到；Linux 无 AppKit）

final class NSRunningApplication {
    let bundleIdentifier: String?
    let localizedName: String?

    /// T3（2026-12-27）：按 pid 注入假 App 身份，让 TerminalRegistry.isTerminalPID 的
    /// NSRunningApplication 命中分支（行 53-54）在 Linux 可覆盖；默认空表恒 nil。
    nonisolated(unsafe) static var mockByPID: [pid_t: (bundleID: String?, name: String?)] = [:]

    init?(processIdentifier: pid_t) {
        guard let hit = Self.mockByPID[processIdentifier] else { return nil }
        self.bundleIdentifier = hit.bundleID
        self.localizedName = hit.name
    }
}

// MARK: - InputBubblePreferences 最小桩（InputBubbleHistoryStore 读 historyLimit）
// 真身依赖 CoreGraphics/HotKeyConfiguration/ThemeAppearanceOverride，不进入 Linux 通道；
// HistoryStore 只用它取容量默认值（测试注入 capacityOverride 时不读）。
enum InputBubblePreferences {
    static var historyLimit: Int { 1000 }
    /// 第四十八轮 T4：CLI harness 编译真实主题/样式目录时引用的偏好字段最小值
    /// （纯逻辑通道不测偏好持久化；macOS Runner 用真身 InputBubblePreferences）。
    /// appearanceOverride 类型用 StubThemeAppearance 占位——纯逻辑清单不含
    /// ThemeAppearanceOverride（InputBubbleTheme.swift 未入清单），只有 CLI harness
    /// 同时编译真身主题文件时才会看到真实枚举。为此偏好桩的该字段仅 CLI 侧用。
    static var themeID: String { "cream" }
    static var styleID: String { "standard" }
    #if VIBEFOCUS_CLI_HARNESS
    // 仅 CLI harness（额外编译 InputBubbleThemeDocument.swift 真身）提供；
    // ThemeAppearanceOverride 真身枚举只在 CLI harness 的源文件集合里存在。
    static var appearanceOverride: ThemeAppearanceOverride { .system }
    #endif
}


// MARK: - WindowManager 最小桩（HookEventHandler+Remote 真身引用 findWindowByCGWindowID）
@MainActor
final class WindowManager {
    static let shared = WindowManager()
    /// 测试可注入：windowID → WindowIdentity（默认空表恒 nil，走 window_gone 臂）
    nonisolated(unsafe) static var identityByWindowID: [UInt32: WindowIdentity] = [:]
    func findWindowByCGWindowID(_ targetWindowID: UInt32) -> WindowIdentity? {
        Self.identityByWindowID[targetWindowID]
    }
    /// T2：ProjectSoundResolver 复用真身 WindowManager.projectName(fromCwd:)；
    /// 真身在 WindowManager+Finding.swift（依赖 SwiftUI/AppKit 不入纯逻辑清单），
    /// 此处按同一实现搬运：nil→nil；去掉首尾 `/` 后取末段，空→nil；小写归一。
    nonisolated static func projectName(fromCwd cwd: String?) -> String? {
        guard let cwd else { return nil }
        let trimmed = cwd.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let last = trimmed.components(separatedBy: "/").last, !last.isEmpty else { return nil }
        return last.lowercased()
    }
}

// MARK: - WindowStateStore 内存桩（T2：TerminalGridStore / SessionRestoreStore 真身持久化）
/// 真身在 WindowStateStore+Database.swift（SQLite），不进入纯逻辑通道；这里只提供
/// preferences KV 的内存实现（每实例独立字典，测试可注入隔离 store）。
final class WindowStateStore: @unchecked Sendable {
    static let shared = WindowStateStore()
    private let lock = NSLock()
    private var preferences: [String: String] = [:]

    init() {}

    func loadPreference(key: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return preferences[key]
    }

    func savePreference(key: String, value: String) {
        lock.lock(); defer { lock.unlock() }
        preferences[key] = value
    }
}
