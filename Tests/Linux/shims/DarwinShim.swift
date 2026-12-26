@_exported import Glibc

// Tests/Linux/shims/DarwinShim.swift — Linux 通道的 Darwin 模块垫片。
//
// FrameConvergence 等纯逻辑源文件写 `import Darwin` 只为取 usleep；Linux 上
// Glibc 提供同名 C 符号。本文件编译成名为 Darwin 的模块（re-export Glibc），
// 让纯收敛循环在 Linux 可直接编译测试，不引入任何行为差异。
