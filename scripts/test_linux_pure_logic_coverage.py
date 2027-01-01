#!/usr/bin/env python3
"""Behavior tests for scripts/linux_pure_logic_coverage.sh (T1, 2026-12-27).

Covers:
- the shim / stub files the script compiles actually exist;
- a missing compiler exits 2 (toolchain unavailable) or 3 for bad SWIFTC;
- with the real system toolchain the script produces a valid LCOV that
  scripts/coverage_report.py and scripts/missed_lines.py can consume;
- the generated LCOV only has records for listed pure-logic sources.

The end-to-end test is skipped cleanly on hosts without a Swift compiler
(macOS CI / plain Linux without /opt/swift), so unittest discover stays green.
"""

import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts" / "linux_pure_logic_coverage.sh"
LIST_FILE = ROOT / "Tests" / "Linux" / "pure_logic_files.txt"
STUB_FILES = [
    ROOT / "Tests" / "Linux" / "PlatformShims.swift",
    ROOT / "Tests" / "Linux" / "AppKitStubs.swift",
    ROOT / "Tests" / "Linux" / "HostStubs.swift",
    ROOT / "Tests" / "Linux" / "shims" / "CoreGraphicsShim.swift",
    ROOT / "Tests" / "Linux" / "shims" / "DarwinShim.swift",
    ROOT / "Tests" / "Linux" / "shims" / "AppKitShim.swift",
]

sys.path.insert(0, str(ROOT / "scripts"))
from coverage_report import parse_lcov  # noqa: E402
from missed_lines import collect  # noqa: E402


def find_swiftc() -> str | None:
    for candidate in ("/opt/swift/usr/bin/swiftc", shutil.which("swiftc")):
        if candidate and os.path.isfile(candidate) and os.access(candidate, os.X_OK):
            return candidate
    return None


class LinuxPureLogicCoverageScriptTests(unittest.TestCase):
    def test_stub_and_shim_files_exist(self):
        for path in STUB_FILES:
            self.assertTrue(path.is_file(), f"缺少通道依赖文件: {path}")
        self.assertTrue(SCRIPT.is_file())
        self.assertIn("profile-generate", SCRIPT.read_text(encoding="utf-8"))
        self.assertIn("profile-coverage-mapping", SCRIPT.read_text(encoding="utf-8"))

    def test_missing_toolchain_exits_nonzero(self):
        result = subprocess.run(
            ["bash", str(SCRIPT)],
            cwd=ROOT,
            env={"PATH": "/usr/bin:/bin", "SWIFTC": "/nonexistent/swiftc"},
            capture_output=True,
            text=True,
        )
        self.assertIn(result.returncode, (2, 3), result.stderr)

    def test_end_to_end_produces_consumable_lcov(self):
        swiftc = find_swiftc()
        if not swiftc or sys.platform != "linux":
            self.skipTest("本机无 Linux Swift 工具链，跳过端到端覆盖率用例")
        with tempfile.TemporaryDirectory() as td:
            out = Path(td) / "coverage.lcov"
            result = subprocess.run(
                ["bash", str(SCRIPT), str(out)],
                cwd=ROOT,
                env={**os.environ, "SWIFTC": swiftc},
                capture_output=True,
                text=True,
            )
            self.assertEqual(result.returncode, 0, result.stderr[-2000:])
            self.assertTrue(out.is_file())
            files = parse_lcov(out, ROOT)
            listed = {
                line.strip()
                for line in LIST_FILE.read_text(encoding="utf-8").splitlines()
                if line.strip() and not line.strip().startswith("#")
            }
            self.assertTrue(set(files).issubset(listed), set(files) - listed)
            self.assertGreater(len(files), 0)
            self.assertGreater(sum(f.lines_hit for f in files.values()), 0)
            rows = collect(out, ROOT, "MCPRegistration", with_lines=True)
            self.assertEqual(len(rows), 1)
            self.assertGreater(rows[0]["missed"], 0)


if __name__ == "__main__":
    unittest.main()
