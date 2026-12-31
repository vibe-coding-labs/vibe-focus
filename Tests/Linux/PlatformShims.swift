import Foundation

// Tests/Linux/PlatformShims.swift — Linux 纯逻辑直测通道的平台桩（T1 扩展，2026-12-27）。
//
// 这些符号在 macOS 真身上来自系统框架：Combine 的 ObservableObject / Published、
// Darwin 的 sockaddr.sa_len、CoreFoundation 的 CFPreferences*。Linux 没有这些
// Apple 私有库，纯逻辑文件里对它们的依赖只是类型层面的轻量引用（日志/持久化/
// 注入口待定），本文件提供**最小可编译桩**，不模拟行为。生产行为一律由 macOS
// Runner 断言锁定；这里只测纯函数与值变换。
//
// ShellRunner 已改由 Sources/Support/ShellRunner.swift 真身编译（T1 第二轮扩容，
// Linux Foundation 的 Process/Pipe/Dispatch 语义与 macOS 一致），本文件不再提供桩。
//
// 本文件只被 scripts/linux_pure_logic_tests.sh / linux_pure_logic_coverage.sh 编译，
// 不进入 SwiftPM target（Tests/Linux 不在 Package.swift 里）。

// MARK: - Combine 最小桩（@Published / ObservableObject）

protocol ObservableObject: AnyObject {}

@propertyWrapper
struct Published<Value> {
    var wrappedValue: Value
    init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
}

// MARK: - Darwin sockaddr.sa_len（Linux sockaddr 无该 BSD 字段）

extension sockaddr {
    var sa_len: UInt8 {
        switch Int32(sa_family) {
        case AF_INET: return UInt8(MemoryLayout<sockaddr_in>.size)
        case AF_INET6: return UInt8(MemoryLayout<sockaddr_in6>.size)
        default: return UInt8(MemoryLayout<sockaddr>.size)
        }
    }
}

// MARK: - CoreFoundation 最小桩（RemoteInstallDeploy 注入口读取）

typealias CFString = NSString

func CFPreferencesCopyAppValue(_ key: CFString, _ domain: CFString) -> Any? { nil }

// MARK: - CoordinateKit 屏幕半区最小桩（T2：TerminalAutomationScript.cocoaBoundsTuple）
// 真身在 CoordinateKit+Screen.swift（AppKit/NSScreen，不进入纯逻辑清单）；
// cocoaY/quartzY 仅依赖 mainScreenHeight = 主屏 Quartz 高度（无屏时 0）。
// stubMainScreenHeight 供测试注入确定值。
extension CoordinateKit {
    nonisolated(unsafe) static var stubMainScreenHeight: CGFloat = 0

    static var mainScreenHeight: CGFloat { stubMainScreenHeight }

    static func cocoaY(fromQuartzY quartzY: CGFloat) -> CGFloat {
        mainScreenHeight - quartzY
    }

    static func quartzY(fromCocoaY cocoaY: CGFloat) -> CGFloat {
        mainScreenHeight - cocoaY
    }
}
