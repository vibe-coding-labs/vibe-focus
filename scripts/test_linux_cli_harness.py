#!/usr/bin/env python3
"""Behavior tests for scripts/linux_cli_harness.sh (T4/T2, 2026-12-30).

Guards the Linux real-sources CLI harness plumbing without requiring a Swift
toolchain: the script, stub and shim files exist, the script references the
real CLI sources, and the behavior-test script declares the expected chain
assertions. The end-to-end assertions themselves live in
scripts/linux_cli_harness_tests.sh (106 checks, run by validate).
"""

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts" / "linux_cli_harness.sh"
BEHAVIOR = ROOT / "scripts" / "linux_cli_harness_tests.sh"
API_E2E = ROOT / "scripts" / "linux_cli_api_e2e_tests.sh"
MCP_MIRROR = ROOT / "Tests" / "Linux" / "McpBridgeHarnessMain.swift"
STUB_FILES = [
    ROOT / "Tests" / "Linux" / "AppKitStubs.swift",
    ROOT / "Tests" / "Linux" / "CliStubs.swift",
    ROOT / "Tests" / "Linux" / "CliMain.swift",
    ROOT / "Tests" / "Linux" / "ConsistencyMain.swift",
    ROOT / "Tests" / "Linux" / "shims" / "ApplicationServicesShim.swift",
    ROOT / "Tests" / "Linux" / "shims" / "CarbonShim.swift",
]
LIST_FILE = ROOT / "Tests" / "Linux" / "pure_logic_files.txt"
REAL_SOURCES = [
    "Sources/Api/AgentApiCore.swift",
    "Sources/Support/AgentCLI.swift",
    "Sources/Support/AgentCLI+Router.swift",
    "Sources/Support/AgentCLI+Execution.swift",
    "Sources/Support/CGWindowEntry.swift",
    "Sources/Layout/LayoutAction.swift",
    "Sources/HotKey/HotKeyConfiguration.swift",
    "Sources/Bubble/InputBubbleTheme.swift",
    "Sources/Bubble/InputBubbleThemeDocument.swift",
    "Sources/Bubble/InputBubbleThemeCatalog.swift",
    "Sources/Bubble/InputBubbleThemeCatalog+UserFiles.swift",
    "Sources/Bubble/InputBubbleStyle.swift",
    "Sources/Bubble/InputBubbleStyleCatalog.swift",
    "Sources/Bubble/InputBubbleSpecAuthoring.swift",
    "Sources/Bubble/InputBubbleSpecReport.swift",
]


class LinuxCliHarnessTests(unittest.TestCase):
    def test_harness_and_stub_files_exist(self):
        for path in [SCRIPT, BEHAVIOR, API_E2E, MCP_MIRROR] + STUB_FILES:
            self.assertTrue(path.is_file(), f"缺少文件: {path}")

    def test_harness_compiles_real_cli_sources(self):
        text = SCRIPT.read_text(encoding="utf-8")
        for rel in REAL_SOURCES:
            self.assertIn(rel, text, f"harness 未包含真身源文件: {rel}")
        self.assertIn("VIBEFOCUS_CLI_HARNESS", text)
        self.assertIn("-parse-as-library", text)
        self.assertIn("--mcp", text)
        self.assertIn("McpBridgeHarnessMain.swift", text)
        # T5 三通道一致性 + 全量对比度审计模式（独立二进制 linux_consistency）
        self.assertIn("--consistency", text)
        self.assertIn("ConsistencyMain.swift", text)
        self.assertIn("linux_consistency", text)
        # MCPProtocol 真身经纯逻辑清单进入编译集合（由 --mcp 模式使用）
        listed = LIST_FILE.read_text(encoding="utf-8")
        self.assertIn("Sources/Api/MCPProtocol.swift", listed)

    def test_api_e2e_script_declares_forwarding_and_mcp_chain(self):
        text = API_E2E.read_text(encoding="utf-8")
        for marker in ["mock_app.py", "127.0.0.1", "X-VibeFocus-Token",
                       "linux_mcp_harness", "jsonrpc", "tools/call", "vibefocus_settings",
                       "themeTokens", "styleTokens", "themeSchema", "resolvedTheme", "themeBinding",
                       "vibefocus_bubble_themes_list", "vibefocus_bubble_theme_validate",
                       "vibefocus_bubble_theme_create", "/api/v1/bubble/themes",
                       "vibefocus_bubble_theme_template", "vibefocus_bubble_style_template",
                       "/api/v1/bubble/theme/template", "/api/v1/bubble/style/template",
                       "bubble theme template --remote", "bubble style template --remote",
                       "settings_write_disabled", "bubble_themes_list",
                       "bubble theme list --remote", "bubble style list --remote",
                       "bubble theme validate --remote", "bubble style validate --remote",
                       "bubble theme export --remote", "bubble theme report --remote",
                       "bubble style export --remote", "bubble theme create --remote",
                       "bubble style create --remote", "e_requests.log"]:
            self.assertIn(marker, text, f"API E2E 脚本缺少: {marker}")
        # 防「默认 0.0.0.0 监听」红线：仅绑 127.0.0.1
        self.assertNotIn("0.0.0.0", text)

    def test_behavior_script_declares_chain_assertions(self):
        text = BEHAVIOR.read_text(encoding="utf-8")
        for marker in ["help", "skill install --host both", "mcp register --host both",
                       "mcp unregister --host both", "bubble theme list", "bubble style list",
                       "VIBEFOCUS_MCP_BINARY", "不是合法 JSON",
                       "bubble theme create", "bubble theme validate", "bubble theme template",
                       "bubble theme export", "bubble style create", "bubble style validate",
                       "bubble style export", "bubble theme report", "contrast",
                       "对比度偏低", "--set", "0600", "拒绝覆盖",
                       "--remote", "bubble theme list --remote", "bubble style list --remote",
                       "remote create 缺 --id/--file/--stdin", "remote validate 重复 --remote",
                       "无运行中 App 退 3",
                       "--consistency", "LinuxConsistency", "三通道", "对比度审计",
                       "G1 settings get/set", "2027-01-02-capability-coverage-matrix.md"]:
            self.assertIn(marker, text, f"端到端断言缺少: {marker}")


if __name__ == "__main__":
    unittest.main()
