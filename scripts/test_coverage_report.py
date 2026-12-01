#!/usr/bin/env python3
"""Behavior tests for scripts/coverage_report.py.

Run from the repository root:
    python3 -m unittest discover -s scripts -p 'test_*.py'
"""

import contextlib
import io
import tempfile
import unittest
from pathlib import Path

from coverage_report import (
    check_baseline,
    main,
    module_of,
    parse_lcov,
    read_baseline,
    write_baseline,
)

ROOT = Path(__file__).resolve().parent.parent

LCOV = """\
SF:/tmp/build/Sources/Window/Mover.swift
FN:10,move
FNDA:3,move
FNDA:0,fail
DA:10,3
DA:11,3
DA:12,0
DA:14,0
LF:4
LH:2
end_of_record
SF:/tmp/build/Sources/Settings/Form.swift
FN:4,render
FNDA:1,render
DA:4,1
DA:5,0
end_of_record
SF:/tmp/build/Sources/Support/Util.swift
DA:1,0
DA:2,0
end_of_record
SF:/tmp/build/Sources/Alpha.swift
DA:1,5
end_of_record
SF:/tmp/build/Tests/Runner/main.swift
DA:1,99
end_of_record
"""


class CoverageReportTests(unittest.TestCase):
    def make_lcov(self, text=LCOV):
        directory = tempfile.TemporaryDirectory()
        path = Path(directory.name) / "coverage.lcov"
        path.write_text(text, encoding="utf-8")
        return directory, path

    def run_main(self, argv):
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(io.StringIO()):
            status = main(argv)
        return status, stdout.getvalue()

    def test_parses_only_sources_and_merges_duplicate_records(self):
        directory, path = self.make_lcov(
            LCOV
            + "SF:/tmp/build/Sources/Window/Mover.swift\nDA:11,7\nDA:20,0\nend_of_record\n"
        )
        with directory:
            files = parse_lcov(path, ROOT)
            self.assertEqual(
                sorted(files),
                [
                    "Sources/Alpha.swift",
                    "Sources/Settings/Form.swift",
                    "Sources/Support/Util.swift",
                    "Sources/Window/Mover.swift",
                ],
            )
            mover = files["Sources/Window/Mover.swift"]
            # Duplicate record merged by highest count; line 20 is new.
            self.assertEqual(mover.lines[11], 7)
            self.assertEqual(mover.lines[20], 0)
            self.assertEqual(mover.lines_total, 5)
            self.assertEqual(mover.lines_hit, 2)
            self.assertEqual(mover.functions_total, 2)
            self.assertEqual(mover.functions_hit, 1)
            self.assertEqual(files["Sources/Settings/Form.swift"].percent, 50.0)

    def test_module_of_groups_by_first_directory(self):
        self.assertEqual(module_of("Sources/Window/Mover.swift"), "Window")
        self.assertEqual(module_of("Sources/Alpha.swift"), "(sources root)")

    def test_report_ranks_missed_lines_and_lists_untested_files(self):
        directory, path = self.make_lcov()
        with directory:
            status, output = self.run_main([str(path), "--root", str(ROOT), "--top", "3"])
        self.assertEqual(status, 0)
        self.assertIn("Sources/ (4 files)", output)
        self.assertIn("Lines            4 /       9", output)
        self.assertIn("Window", output)
        # Utility has two untouched lines and is the first guidance row.
        first = output.split("most missed lines", 1)[1].strip().splitlines()[1]
        self.assertIn("Sources/Support/Util.swift", first)
        self.assertIn("Untested files (0% line coverage): 1", output)

    def test_min_lines_hides_tiny_files_from_ranked_list(self):
        directory, path = self.make_lcov()
        with directory:
            _, output = self.run_main(
                [str(path), "--root", str(ROOT), "--top", "10", "--min-lines", "3"]
            )
        ranked = output.split("most missed lines", 1)[1].split("Untested files", 1)[0]
        self.assertNotIn("Sources/Settings/Form.swift", ranked)
        self.assertIn("Sources/Window/Mover.swift", ranked)

    def test_fail_under_gate_uses_total_line_coverage(self):
        directory, path = self.make_lcov()
        with directory:
            status, output = self.run_main(
                [str(path), "--root", str(ROOT), "--fail-under", "70"]
            )
            self.assertEqual(status, 1)
            self.assertIn("GATE FAILED", output)

            status, output = self.run_main(
                [str(path), "--root", str(ROOT), "--fail-under", "40"]
            )
            self.assertEqual(status, 0)
            self.assertIn("Gate passed", output)

    def test_baseline_roundtrip_and_regression_detection(self):
        directory, path = self.make_lcov()
        with directory:
            baseline = Path(directory.name) / "baseline.tsv"
            status, _ = self.run_main(
                [str(path), "--root", str(ROOT), "--write-baseline", str(baseline)]
            )
            self.assertEqual(status, 0)
            stored = read_baseline(baseline)
            self.assertEqual(stored["Sources/Window/Mover.swift"], (4, 2))

            status, output = self.run_main(
                [str(path), "--root", str(ROOT), "--baseline", str(baseline)]
            )
            self.assertEqual(status, 0)
            self.assertIn("Baseline check passed", output)

            # One fewer covered line in Settings is a regression at max-drop 0,
            # but tolerated with --max-drop 2.
            degraded = LCOV.replace("DA:4,1", "DA:4,0")
            degraded_dir, degraded_path = self.make_lcov(degraded)
            with degraded_dir:
                status, output = self.run_main(
                    [str(degraded_path), "--root", str(ROOT), "--baseline", str(baseline)]
                )
                self.assertEqual(status, 1)
                self.assertIn("Sources/Settings/Form.swift: 1 -> 0", output)

                status, output = self.run_main(
                    [
                        str(degraded_path),
                        "--root",
                        str(ROOT),
                        "--baseline",
                        str(baseline),
                        "--max-drop",
                        "2",
                    ]
                )
                self.assertEqual(status, 0)

    def test_baseline_ignores_deleted_files_and_reports_new_files_implicitly(self):
        directory, path = self.make_lcov()
        with directory:
            files = parse_lcov(path, ROOT)
        regressions = check_baseline(
            files,
            {"Sources/Gone.swift": (10, 10), "Sources/Alpha.swift": (1, 0)},
            max_drop=0,
        )
        self.assertEqual(regressions, [])

    def test_exclude_globs_drop_files_from_every_list(self):
        directory, path = self.make_lcov()
        with directory:
            status, output = self.run_main(
                [str(path), "--root", str(ROOT), "--exclude", "Sources/Support/*"]
            )
        self.assertEqual(status, 0)
        self.assertNotIn("Sources/Support/Util.swift", output)
        self.assertIn("Sources/ (3 files)", output)
        self.assertIn("Untested files (0% line coverage): 0", output)

    def test_missing_or_empty_lcov_is_an_input_error(self):
        status, _ = self.run_main(["/nonexistent/coverage.lcov"])
        self.assertEqual(status, 2)

        directory, path = self.make_lcov("SF:/tmp/build/Tests/Only.swift\nDA:1,1\nend_of_record\n")
        with directory:
            status, _ = self.run_main([str(path), "--root", str(ROOT)])
        self.assertEqual(status, 2)

    def test_write_baseline_sorts_rows_and_skips_header_on_read(self):
        directory, path = self.make_lcov()
        with directory:
            baseline = Path(directory.name) / "baseline.tsv"
            write_baseline(baseline, parse_lcov(path, ROOT))
            rows = baseline.read_text(encoding="utf-8").splitlines()
        self.assertEqual(rows[0], "path\tlines\tcovered")
        self.assertEqual(rows[1], "Sources/Alpha.swift\t1\t1")
        self.assertEqual(len(rows), 5)


if __name__ == "__main__":
    unittest.main()
