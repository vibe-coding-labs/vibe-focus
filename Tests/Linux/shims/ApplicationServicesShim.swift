// Tests/Linux/shims/ApplicationServicesShim.swift — Linux 通道的 ApplicationServices 模块垫片。
// AgentCLI 系列源文件写 `import ApplicationServices`（macOS 系统模块），但 CLI 解析/
// 本地执行（skill/mcp/help/theme/style list/sessions list）不触碰 AX API；本垫片
// 仅 re-export Foundation，让 import 通过（AX 真机路径仍由 macOS Runner/真机覆盖）。
@_exported import Foundation
