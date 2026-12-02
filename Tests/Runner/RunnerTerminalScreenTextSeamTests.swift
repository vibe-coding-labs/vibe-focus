import AppKit
import ApplicationServices
import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerTerminalScreenTextSeamTests.swift
// B358：WindowManager.terminalScreenText 注入直测（TerminalTextWalkEnvironment）——
// 根即文本区、深层文本区、空值文本区下沉、无子节点、访问上限五臂。零真实 AX 读。

final class TerminalTextWalkSeamState {
    final class Node {
        let element: AXUIElement
        let role: String?
        let value: String?
        var children: [Node] = []

        init(index: Int, role: String?, value: String?) {
            self.element = AXUIElementCreateApplication(pid_t(900000 + index))
            self.role = role
            self.value = value
        }
    }

    private(set) var nodes: [Node] = []

    func make(role: String?, value: String? = nil) -> Node {
        let node = Node(index: nodes.count, role: role, value: value)
        nodes.append(node)
        return node
    }

    func node(for element: AXUIElement) -> Node? {
        nodes.first { CFEqual($0.element, element) }
    }

    func environment() -> WindowManager.TerminalTextWalkEnvironment {
        WindowManager.TerminalTextWalkEnvironment(
            role: { [unowned self] element in self.node(for: element)?.role },
            value: { [unowned self] element in self.node(for: element)?.value },
            children: { [unowned self] element in self.node(for: element)?.children.map(\.element) }
        )
    }
}

extension RunnerHarness {
    func runTerminalScreenTextSeamTests() {
        // A. 根即文本区且有值 → 直接返回
        do {
            let state = TerminalTextWalkSeamState()
            let root = state.make(role: kAXTextAreaRole, value: "hello")
            check("terminalScreenText A: 根文本区命中",
                  WindowManager.terminalScreenText(
                      of: root.element, environment: state.environment()) == "hello")
        }

        // B. 深层文本区（深度优先穿透分组节点）
        do {
            let state = TerminalTextWalkSeamState()
            let root = state.make(role: kAXGroupRole)
            let mid = state.make(role: kAXGroupRole)
            let text = state.make(role: kAXTextAreaRole, value: "deep")
            root.children = [mid]
            mid.children = [text]
            check("terminalScreenText B: 深层文本区深度优先命中",
                  WindowManager.terminalScreenText(
                      of: root.element, environment: state.environment()) == "deep")
        }

        // C. 文本区值为空 → 继续下沉找子树里的文本区
        do {
            let state = TerminalTextWalkSeamState()
            let root = state.make(role: kAXTextAreaRole, value: "")
            let text = state.make(role: kAXTextAreaRole, value: "nested")
            root.children = [text]
            check("terminalScreenText C: 空值文本区下沉命中子树",
                  WindowManager.terminalScreenText(
                      of: root.element, environment: state.environment()) == "nested")
        }

        // D. 文本区空值且无子节点 → nil
        do {
            let state = TerminalTextWalkSeamState()
            let root = state.make(role: kAXTextAreaRole, value: "")
            check("terminalScreenText D: 空值文本区无子树 → nil",
                  WindowManager.terminalScreenText(
                      of: root.element, environment: state.environment()) == nil)
        }

        // E. 非文本区且无子节点 → nil
        do {
            let state = TerminalTextWalkSeamState()
            let root = state.make(role: kAXGroupRole)
            check("terminalScreenText E: 非文本区无子树 → nil",
                  WindowManager.terminalScreenText(
                      of: root.element, environment: state.environment()) == nil)
        }

        // F. 访问上限：文本区位于第 45 层（上限 40）→ 不触达，返回 nil
        do {
            let state = TerminalTextWalkSeamState()
            let root = state.make(role: kAXGroupRole)
            var current = root
            for _ in 0..<44 {
                let child = state.make(role: kAXGroupRole)
                current.children = [child]
                current = child
            }
            let text = state.make(role: kAXTextAreaRole, value: "too-deep")
            current.children = [text]
            check("terminalScreenText F: 超过 40 次访问上限 → nil",
                  WindowManager.terminalScreenText(
                      of: root.element, environment: state.environment()) == nil)
        }
    }
}
