#!/usr/bin/env python3
"""Behavior tests for scripts/missed_lines.py."""

import contextlib
import io
import tempfile
import unittest
from pathlib import Path

from missed_lines import collect, main

LCOV = """\
SF:/work/Sources/Window/Mover.swift
DA:10,3
DA:11,0
DA:12,0
DA:14,5
end_of_record
SF:/work/Sources/Bubble/Thing.swift
DA:1,0
DA:2,1
end_of_record
SF:/work/Tests/Foo.swift
DA:1,0
end_of_record
"""


class MissedLinesTests(unittest.TestCase):
    def write_lcov(self, directory: str) -> Path:
        path = Path(directory) / "coverage.lcov"
        path.write_text(LCOV, encoding="utf-8")
        return path

    def test_collect_returns_missed_lines_sorted_by_count(self):
        with tempfile.TemporaryDirectory() as d:
            rows = collect(self.write_lcov(d), Path("/work"), "", with_lines=True)
        self.assertEqual([r["file"] for r in rows],
                         ["Sources/Window/Mover.swift", "Sources/Bubble/Thing.swift"])
        self.assertEqual(rows[0]["missed_lines"], [11, 12])
        self.assertEqual(rows[0]["total"], 4)

    def test_filter_by_substring(self):
        with tempfile.TemporaryDirectory() as d:
            rows = collect(self.write_lcov(d), Path("/work"), "Bubble", with_lines=False)
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]["missed"], 1)
        self.assertNotIn("missed_lines", rows[0])

    def test_main_missing_file_returns_2(self):
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(main(["/tmp/definitely-missing-xyz.lcov"]), 2)

    def test_main_json_output(self):
        with tempfile.TemporaryDirectory() as d:
            lcov = self.write_lcov(d)
            out = Path(d) / "out.json"
            with contextlib.redirect_stdout(io.StringIO()):
                status = main([str(lcov), "--root", "/work", "--lines", "--json", str(out)])
            self.assertEqual(status, 0)
            self.assertIn('"missed_lines"', out.read_text(encoding="utf-8"))

    def test_main_without_sources_records_returns_2(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "empty.lcov"
            p.write_text("SF:/work/Tests/Only.swift\nDA:1,0\nend_of_record\n", encoding="utf-8")
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(main([str(p), "--root", "/work"]), 2)


if __name__ == "__main__":
    unittest.main()
