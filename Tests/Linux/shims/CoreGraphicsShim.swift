@_exported import Foundation

// Tests/Linux/shims/CoreGraphicsShim.swift — Linux 通道的 CoreGraphics 模块垫片。
//
// CoordinateKit / ScreenGeometry / SessionRestoreModels 等纯几何源文件写
// `import CoreGraphics`（macOS 系统模块），但几何值 CGPoint/CGSize/CGRect/CGFloat
// 在 Linux Foundation 里已完整提供、语义一致。本源文件被脚本编译成名为
// CoreGraphics 的模块（`swiftc -emit-module -module-name CoreGraphics`），
// 仅 re-export Foundation，不改变任何几何语义。
