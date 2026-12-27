@_exported import Foundation

// Tests/Linux/shims/AppKitShim.swift — Linux 通道的 AppKit 模块最小垫片。
//
// TerminalRegistry 等纯逻辑文件写 `import AppKit` 只为少量 AppKit 类型（如
// NSRunningApplication）。Linux 无 AppKit，本源文件仅 re-export Foundation，
// 让模块 import 通过；被引用的 AppKit 类型最小桩在 Tests/Linux/HostStubs.swift
// （与主模块一起编译）提供。需要真实运行中 App 的行为不在 Linux 通道测试范围。
