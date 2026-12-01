#!/usr/bin/env python3
"""Behavior tests for scripts/check_runner_registration.py.

Run from the repository root:
    python3 -m unittest discover -s scripts -p 'test_*.py'
"""

import contextlib
import io
import tempfile
import unittest
from pathlib import Path

from check_runner_registration import find_orphans, main, scan

ROOT = Path(__file__).resolve().parent.parent


class RunnerRegistrationTests(unittest.TestCase):
    def make_tree(self, files):
        directory = tempfile.TemporaryDirectory()
        runner = Path(directory.name) / "Tests" / "Runner"
        runner.mkdir(parents=True)
        for name, text in files.items():
            (runner / name).write_text(text, encoding="utf-8")
        return directory, Path(directory.name)

    def run_main(self, argv):
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(io.StringIO()):
            status = main(argv)
        return status, stdout.getvalue()

    def test_reports_defined_but_never_called_domains(self):
        directory, root = self.make_tree(
            {
                "main.swift": (
                    "func runAllTests() {\n"
                    "    runDomain(\"A\") { runATests() }\n"
                    "}\n"
                ),
                "RunnerATests.swift": (
                    "extension RunnerHarness {\n"
                    "    func runATests() { check(\"a\", true) }\n"
                    "    func runBTests() { check(\"b\", true) }\n"
                    "}\n"
                ),
            }
        )
        with directory:
            status, output = self.run_main(["--root", str(root)])
        self.assertEqual(status, 1)
        self.assertIn("RunnerATests.swift: runBTests()", output)

    def test_all_registered_is_green(self):
        directory, root = self.make_tree(
            {
                "main.swift": "func runAllTests() { runATests() }\nRunnerHarness().runAllTests()\n",
                "RunnerATests.swift": (
                    "extension RunnerHarness {\n"
                    "    func runATests() {}\n"
                    "}\n"
                ),
            }
        )
        with directory:
            status, output = self.run_main(["--root", str(root)])
        self.assertEqual(status, 0)
        self.assertIn("All run*Tests definitions are registered.", output)

    def test_call_sites_in_other_runner_files_count(self):
        directory, root = self.make_tree(
            {
                "main.swift": "func runAllTests() { runATests() }\nRunnerHarness().runAllTests()\n",
                "RunnerATests.swift": (
                    "extension RunnerHarness {\n"
                    "    func runATests() { runSharedTests() }\n"
                    "    func runSharedTests() {}\n"
                    "}\n"
                ),
            }
        )
        with directory:
            definitions, calls = scan(root)
        self.assertEqual(find_orphans(definitions, calls), [])

    def test_missing_runner_directory_is_an_input_error(self):
        with tempfile.TemporaryDirectory() as directory:
            status, _ = self.run_main(["--root", directory])
        self.assertEqual(status, 2)

    def test_repository_itself_has_no_orphans(self):
        status, output = self.run_main(["--root", str(ROOT)])
        self.assertEqual(status, 0, output)


if __name__ == "__main__":
    unittest.main()
