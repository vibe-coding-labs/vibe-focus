#!/usr/bin/env python3
"""Guard tests for the Linux pure-logic quick-check channel (T1).

Keeps the source list honest (every listed file must still exist, no duplicates)
and shows how the runner behaves with an explicit SWIFTC. Full assertions live
in Tests/Linux/PureLogicTests.swift and run on any host with a Swift compiler.
"""

import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIST_FILE = ROOT / "Tests" / "Linux" / "pure_logic_files.txt"
SCRIPT = ROOT / "scripts" / "linux_pure_logic_tests.sh"


class LinuxPureLogicTests(unittest.TestCase):
    def test_list_file_exists_and_entries_are_unique_and_present(self):
        self.assertTrue(LIST_FILE.is_file())
        entries = [
            line.strip()
            for line in LIST_FILE.read_text(encoding="utf-8").splitlines()
            if line.strip() and not line.strip().startswith("#")
        ]
        self.assertGreater(len(entries), 0)
        self.assertEqual(len(entries), len(set(entries)), "清单不得有重复条目")
        for entry in entries:
            self.assertTrue((ROOT / entry).is_file(), f"清单源文件不存在: {entry}")

    def test_script_exists_and_mentions_swiftc_and_shims(self):
        self.assertTrue(SCRIPT.is_file())
        body = SCRIPT.read_text(encoding="utf-8")
        self.assertIn("swiftc", body)
        self.assertIn("PlatformShims.swift", body)
        for mod in ("CoreGraphics", "Darwin", "AppKit"):
            self.assertIn(mod, body)
        self.assertIn("Shim.swift", body)
        for mod in ("CoreGraphics", "Darwin", "AppKit"):
            self.assertTrue((ROOT / "Tests" / "Linux" / "shims" / f"{mod}Shim.swift").is_file())
        self.assertTrue((ROOT / "Tests" / "Linux" / "PlatformShims.swift").is_file())
        self.assertTrue((ROOT / "Tests" / "Linux" / "HostStubs.swift").is_file())
        self.assertIn("HostStubs.swift", body)
        self.assertTrue((ROOT / "Tests" / "Linux" / "AppKitStubs.swift").is_file())
        self.assertIn("AppKitStubs.swift", body)

    def test_runner_with_bad_explicit_compiler_does_not_succeed(self):
        result = subprocess.run(
            ["bash", str(SCRIPT)],
            cwd=ROOT,
            env={"PATH": "/usr/bin:/bin", "SWIFTC": "/nonexistent/swiftc"},
            capture_output=True,
            text=True,
        )
        # 非 Linux 宿主会先以 2 跳过；Linux 上显式坏编译器走编译失败 3。
        self.assertIn(result.returncode, (2, 3), result.stderr)


if __name__ == "__main__":
    unittest.main()
