import Foundation

// Tests/Linux/AppKitStubs.swift — Linux 两个实测通道共享的 AppKit 最小桩
// （第四十九轮 T1：从 CliStubs.swift 拆出，供纯逻辑通道 + CLI harness 共用）。
//
// 主题/样式真身源文件（InputBubbleTheme*.swift / InputBubbleStyle*.swift）的纯值
// 模型与解析合并逻辑不依赖 AppKit 行为，只在少量薄映射点触碰 NSColor/NSFont/
// NSFontManager/NSAppearance/NSParagraphStyle；本文件给出这些符号的最小实现，
// 让同一份真身源码在 Linux 上直接编译并被 PureLogicTests.swift 直测。
//
// 桩只描述值语义（颜色分量、字体家族/字号/字重、段落行距、外观名），不含渲染。
// 仅被 Linux 脚本（linux_pure_logic_tests.sh / linux_pure_logic_coverage.sh /
// linux_cli_harness.sh）编译；不进入 SwiftPM target。

#if os(Linux)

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
    /// 仅 Linux 桩记录：systemFont(ofSize:weight:) 落下的字重（命名/默认构造为 nil），
    /// 供「字重映射落到系统字体」断言读取。
    var systemWeight: Weight? = nil
    init() {}
    init?(name: String, size: CGFloat) { self.pointSize = size; self.familyName = name }
    static func systemFont(ofSize size: CGFloat) -> NSFont {
        var f = NSFont(); f.pointSize = size; return f
    }
    static func systemFont(ofSize size: CGFloat, weight: Weight) -> NSFont {
        // 桩的 Weight 原始值与 ThemeFontSpec.SystemWeight 五档一一对应（regular 3 /
        // medium 4 / semibold 5 / bold 6 / heavy 7），这里做等价映射。
        var f = systemFont(ofSize: size)
        if weight == .regular { f.systemWeight = .regular }
        else if weight == .medium { f.systemWeight = .medium }
        else if weight == .semibold { f.systemWeight = .semibold }
        else if weight == .bold { f.systemWeight = .bold }
        else if weight == .heavy { f.systemWeight = .heavy }
        else { f.systemWeight = weight }
        return f
    }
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
    @discardableResult
    func getRed(_ red: UnsafeMutablePointer<CGFloat>, green: UnsafeMutablePointer<CGFloat>,
                blue: UnsafeMutablePointer<CGFloat>, alpha: UnsafeMutablePointer<CGFloat>) -> Bool {
        red.pointee = r; green.pointee = g; blue.pointee = b; alpha.pointee = a
        return true
    }
}
final class NSAppearance {
    enum Name { case aqua, darkAqua }
    /// 桩可指定自身外观名（默认 aqua；Linux 无系统外观）。供 isDark 跟随系统分支双槽直测。
    let name: Name
    init(name: Name = .aqua) { self.name = name }
    func bestMatch(from names: [NSAppearance.Name]) -> NSAppearance.Name? {
        names.contains(name) ? name : names.first
    }
}
class NSParagraphStyle {
    static let `default` = NSParagraphStyle()
    var lineHeightMultiple: CGFloat = 1
    func mutableCopy() -> Any {
        let copy = NSMutableParagraphStyle()
        copy.lineHeightMultiple = lineHeightMultiple
        return copy
    }
}
final class NSMutableParagraphStyle: NSParagraphStyle {}
final class NSTextView {}
final class NSTextContainer {}

#endif
