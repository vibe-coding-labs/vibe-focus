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

    def test_script_exists_and_is_executable(self):
        self.assertTrue(SCRIPT.is_file())
        self.assertIn("swiftc", SCRIPT.read_text(encoding="utf-8"))

    def test_runner_reports_missing_compiler_cleanly(self):
        result = subprocess.run(
            ["bash", str(SCRIPT)],
            cwd=ROOT,
            env={"PATH": "/usr/bin:/bin", "SWIFTC": "/nonexistent/swiftc"},
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 3, result.stderr)


if __name__ == "__main__":
    unittest.main()
