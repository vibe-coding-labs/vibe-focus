// Tests/Linux/shims/CarbonShim.swift — Linux 通道的 Carbon 模块垫片。
// LayoutAction / HotKeyConfiguration 写 `import Carbon` 取键码常量；这些常量与
// NSEvent/Carbon 修饰位在 Tests/Linux/CliStubs.swift 以固定数值提供（与 macOS
// Carbon 一致：cmd=0x100 shift=0x200 option=0x800 control=0x1000）。本垫片仅
// re-export Foundation，不改变任何键位语义。
@_exported import Foundation
