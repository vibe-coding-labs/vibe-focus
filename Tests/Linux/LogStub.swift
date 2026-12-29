import Foundation

// Tests/Linux/LogStub.swift — 本机 Linux 纯逻辑直测通道的最小日志桩。
// 真身 Support.swift 依赖 AppKit/Carbon/Darwin（Linux 不可编译）；纯逻辑文件里
// 的 log()/elapsedMilliseconds() 调用只用于结构化日志，测试通道里静默即可。

enum LogLevel: String {
    case debug = "DEBUG"
    case info = "INFO"
    case warn = "WARN"
    case error = "ERROR"
}

func log(_ message: String, level: LogLevel = .info, fields: [String: String] = [:]) {}

func elapsedMilliseconds(since startAt: Date) -> Int {
    Int(Date().timeIntervalSince(startAt) * 1000)
}

/// 与 Sources/Support/Support.swift truncateForLog 语义一致的最小桩（SARecoveryState 引用）。
func truncateForLog(_ text: String, limit: Int = 260) -> String {
    guard text.count > limit else { return text }
    let endIndex = text.index(text.startIndex, offsetBy: limit)
    return "\(text[..<endIndex])..."
}

// YabaiAnimationGuard.swift 里的生产单例 `YabaiAnimationGuard.shared` 引用
// SpaceController.shared.locateYabai()/runYabai(...)；真身依赖 AppKit/Yabai 全链
// （Linux 不可编译）。纯逻辑集里只需让该单例的静态初始化能过类型检查——这里
// 提供只返回 nil 的最小桩（测试通道只测 YabaiAnimationConfig 纯判定与注入式
// YabaiAnimationGuard，不碰 shared 的真实发令）。
final class SpaceController {
    static let shared = SpaceController()

    /// 第四十八轮：SARecoveryState 真身引用的状态字段最小桩（纯逻辑通道不测恢复编排）。
    var scriptingAdditionRecoverySucceeded = false
    var canControlSpaces = false
    var lastErrorMessage: String?

    /// 第四十八轮：FloatSettle 真身（已可 Linux 编译）引用的结局类型最小桩
    /// （纯逻辑通道不测 setWindowFloat 真身通道；仅让 FloatSettle 注入闭包类型成立）。
    enum FloatToggleOutcome: Equatable {
        case toggled
        case skippedNoOp
        var didToggle: Bool { self == .toggled }
    }
    /// 2026-12-27 T3：与生产一致——环境注入 VIBEFOCUS_YABAI_PATH 时视为 yabai 可定位；
    /// 未注入时返回 nil（保持测试默认「无 yabai」语义，YabaiAnimationGuard.shared 静默）。
    func locateYabai() -> String? {
        let p = ProcessInfo.processInfo.environment["VIBEFOCUS_YABAI_PATH"]
        return (p?.isEmpty == false) ? p : nil
    }
    nonisolated func runYabai(
        arguments: [String],
        operation: String? = nil,
        operationID: String? = nil
    ) -> YabaiClient.YabaiResult? {
        guard let p = ProcessInfo.processInfo.environment["VIBEFOCUS_YABAI_PATH"],
              !p.isEmpty else { return nil }
        return YabaiClient.YabaiResult(exitCode: 0, stdout: "0.0", stderr: "")
    }
}
