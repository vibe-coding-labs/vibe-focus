import Foundation

// Tests/Linux/CliStubs.swift — Linux CLI 端到端实测通道的最小平台桩（第四十八轮 T4）。
//
// 目的：在 Linux 主机用 /opt/swift 直接编译真实 Sources 的 Agent CLI 子集
// （AgentCLI/Router/Execution、AgentApiCore、AgentOnboarding、MCPRegistration、
// CGWindowEntry、LayoutAction、HotKeyConfiguration、主题/样式目录）成可执行文件，
// 做与 macOS 相同的命令链路实测。只桩 AppKit/Carbon/CoreGraphics 的符号，
// 不桩任何被测试的业务逻辑（CLI 解析、skill/MCP 安装、主题/样式解析全部是真身源码）。
//
// 仅被 scripts/linux_cli_harness.sh 编译；不进入 SwiftPM target。macOS 真身使用系统框架。

#if os(Linux)

// MARK: - CoreGraphics 窗口枚举常量/API（cgWindowListAll 在 Linux 无 WindowServer → 空表）
let kCGWindowNumber = "kCGWindowNumber"
let kCGWindowOwnerPID = "kCGWindowOwnerPID"
let kCGWindowOwnerName = "kCGWindowOwnerName"
let kCGWindowLayer = "kCGWindowLayer"
let kCGWindowIsOnscreen = "kCGWindowIsOnscreen"
let kCGWindowBounds = "kCGWindowBounds"
let kCGNullWindowID: UInt32 = 0

struct CGWindowListOption: OptionSet {
    let rawValue: Int
    static let optionAll = CGWindowListOption(rawValue: 0)
    static let optionIncludingWindow = CGWindowListOption(rawValue: 1 << 3)
    static let optionOnScreenBelowWindow = CGWindowListOption(rawValue: 1 << 6)
}

func CGWindowListCopyWindowInfo(_ option: CGWindowListOption, _ relativeToWindow: UInt32) -> Any? {
    return nil
}

// MARK: - Carbon 热键常量（HotKeyConfiguration 真身源码引用的键码/修饰位）
let cmdKey = 0x0100
let shiftKey = 0x0200
let optionKey = 0x0800
let controlKey = 0x1000

let kVK_ANSI_A = 0, kVK_ANSI_S = 1, kVK_ANSI_D = 2, kVK_ANSI_F = 3
let kVK_ANSI_H = 4, kVK_ANSI_G = 5, kVK_ANSI_Z = 6, kVK_ANSI_X = 7
let kVK_ANSI_C = 8, kVK_ANSI_V = 9, kVK_ANSI_B = 11, kVK_ANSI_Q = 12
let kVK_ANSI_W = 13, kVK_ANSI_E = 14, kVK_ANSI_R = 15, kVK_ANSI_Y = 16
let kVK_ANSI_T = 17, kVK_ANSI_1 = 18, kVK_ANSI_2 = 19, kVK_ANSI_3 = 20
let kVK_ANSI_4 = 21, kVK_ANSI_6 = 22, kVK_ANSI_5 = 23, kVK_ANSI_Equal = 24
let kVK_ANSI_9 = 25, kVK_ANSI_7 = 26, kVK_ANSI_Minus = 27, kVK_ANSI_8 = 28
let kVK_ANSI_0 = 29, kVK_ANSI_O = 31, kVK_ANSI_U = 32, kVK_ANSI_I = 34
let kVK_ANSI_P = 35, kVK_ANSI_L = 37, kVK_ANSI_J = 38, kVK_ANSI_K = 40
let kVK_ANSI_N = 45, kVK_ANSI_M = 46, kVK_Tab = 48, kVK_Space = 49
let kVK_Delete = 51, kVK_Escape = 53, kVK_ForwardDelete = 117
let kVK_LeftArrow = 123, kVK_RightArrow = 124, kVK_DownArrow = 125, kVK_UpArrow = 126
let kVK_Return = 36
let kVK_F1 = 122, kVK_F2 = 120, kVK_F3 = 99, kVK_F4 = 118
let kVK_F5 = 96, kVK_F6 = 97, kVK_F7 = 98, kVK_F8 = 100
let kVK_F9 = 101, kVK_F10 = 109, kVK_F11 = 103, kVK_F12 = 111

// MARK: - AppKit 最小桩（HotKeyConfiguration.swift + 主题/样式目录引用）
class NSResponder {}
final class ShortcutRecorderButton: NSResponder {}
final class NSWindow {
    var firstResponder: NSResponder?
}
final class NSApplication {
    static let shared = NSApplication()
    var keyWindow: NSWindow?
}
final class NSEvent {
    struct ModifierFlags: OptionSet {
        let rawValue: UInt
        static let command = ModifierFlags(rawValue: 1 << 0)
        static let shift = ModifierFlags(rawValue: 1 << 1)
        static let option = ModifierFlags(rawValue: 1 << 2)
        static let control = ModifierFlags(rawValue: 1 << 3)
        static let capslock = ModifierFlags(rawValue: 1 << 4)
        static let function = ModifierFlags(rawValue: 1 << 5)
    }
    var keyCode: UInt16 = 0
    var modifierFlags: ModifierFlags = []
}
final class NSFontManager {
    static let shared = NSFontManager()
    var availableFontFamilies: [String] = ["Menlo", "Helvetica Neue", "SF Mono"]
}
final class NSFontTraitMask: OptionSet { let rawValue: UInt; init(rawValue: UInt){self.rawValue=rawValue} }
struct NSFont {
    struct Weight: Equatable {
        let rawValue: Int
        static let ultraLight = Weight(rawValue: 0)
        static let thin = Weight(rawValue: 1)
        static let light = Weight(rawValue: 2)
        static let regular = Weight(rawValue: 3)
        static let medium = Weight(rawValue: 4)
        static let semibold = Weight(rawValue: 5)
        static let bold = Weight(rawValue: 6)
        static let heavy = Weight(rawValue: 7)
        static let black = Weight(rawValue: 8)
    }
    var pointSize: CGFloat = 13
    var familyName: String = "Helvetica Neue"
    init() {}
    init?(name: String, size: CGFloat) { self.pointSize = size; self.familyName = name }
    static func systemFont(ofSize size: CGFloat) -> NSFont { var f = NSFont(); f.pointSize = size; return f }
    static func systemFont(ofSize size: CGFloat, weight: Weight) -> NSFont { systemFont(ofSize: size) }
    static func boldSystemFont(ofSize size: CGFloat) -> NSFont { systemFont(ofSize: size) }
    static func userFixedPitchFont(ofSize size: CGFloat) -> NSFont? { systemFont(ofSize: size) }
    var fontDescriptor: FontDescriptor { FontDescriptor() }
    struct FontDescriptor {
        struct SymbolicTraits: OptionSet { let rawValue: Int; static let bold = SymbolicTraits(rawValue: 1); static let italic = SymbolicTraits(rawValue: 2) }
        var symbolicTraits: SymbolicTraits = []
    }
}
final class NSColor {
    let r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat
    init(srgbRed: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) { r = srgbRed; g = green; b = blue; a = alpha }
    init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) { self.r = red; self.g = green; self.b = blue; self.a = alpha }
    func withAlphaComponent(_ alpha: CGFloat) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: alpha) }
}
final class NSAppearance {
    enum Name { case aqua, darkAqua }
    func bestMatch(from names: [NSAppearance.Name]) -> NSAppearance.Name? { .aqua }
}
class NSParagraphStyle {
    static let `default` = NSParagraphStyle()
    var lineHeightMultiple: CGFloat = 1
    func mutableCopy() -> Any { return NSMutableParagraphStyle() }
}
final class NSMutableParagraphStyle: NSParagraphStyle {}
final class NSTextView {}
final class NSTextContainer {}

#endif
