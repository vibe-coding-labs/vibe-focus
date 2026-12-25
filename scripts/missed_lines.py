#!/usr/bin/env python3
"""Print uncovered LCOV line numbers per file, grouped by module, for audit/backfill.

Complements ``scripts/coverage_report.py`` (which ranks files by missed count):
this tool answers "which exact lines are uncovered in file X" so a reviewer can
read them and decide whether they are testable CLI seams or documented exemptions.

Usage:
    python3 scripts/missed_lines.py coverage.lcov                    # all files, summary
    python3 scripts/missed_lines.py coverage.lcov --file InputBubble # filtered by substring
    python3 scripts/missed_lines.py coverage.lcov --lines InputBubble # include line numbers
    python3 scripts/missed_lines.py coverage.lcov --json /tmp/out.json

Only Sources/ records count (same normalisation as coverage_report.parse_lcov).
Duplicate records for the same file merge by taking the highest hit count.
Exit codes: 0 ok, 2 input error (missing LCOV or no Sources records).
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from coverage_report import parse_lcov


def missed_line_numbers(fc) -> list[int]:
    return sorted(line for line, hits in fc.lines.items() if hits == 0)


def collect(lcov_path: Path, root: Path, file_filter: str, with_lines: bool) -> list[dict]:
    files = parse_lcov(lcov_path, root)
    rows = []
    for path in sorted(files):
        if file_filter and file_filter not in path:
            continue
        missed = missed_line_numbers(files[path])
        if not missed:
            continue
        row = {
            "file": path,
            "missed": len(missed),
            "total": files[path].lines_total,
            "coverage": round(files[path].percent, 2),
        }
        if with_lines:
            row["missed_lines"] = missed
        rows.append(row)
    rows.sort(key=lambda r: (-r["missed"], r["file"]))
    return rows


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("lcov", help="path to coverage.lcov")
    parser.add_argument("--root", default=".", help="repository root (default .)")
    parser.add_argument("--file", default="", help="only files whose path contains this substring")
    parser.add_argument("--lines", action="store_true", help="also print uncovered line numbers")
    parser.add_argument("--json", dest="json_out", default="", help="write JSON result to this path")
    args = parser.parse_args(argv)

    lcov_path = Path(args.lcov)
    if not lcov_path.is_file():
        print(f"missed_lines: LCOV 文件不存在：{lcov_path}", file=sys.stderr)
        return 2
    rows = collect(lcov_path, Path(args.root), args.file, args.lines)
    if not rows:
        # Empty result is legitimate when filter matched nothing covered-as-missed;
        # distinguish "no Sources records at all" as input error.
        if not parse_lcov(lcov_path, Path(args.root)):
            print("missed_lines: LCOV 中没有 Sources/ 记录", file=sys.stderr)
            return 2
    if args.json_out:
        Path(args.json_out).write_text(
            json.dumps(rows, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
        )
    total = sum(r["missed"] for r in rows)
    for r in rows:
        line = f"{r['missed']:5d}  {r['file']}  ({r['coverage']:.1f}%)"
        if args.lines:
            line += "  -> " + ",".join(str(n) for n in r["missed_lines"])
        print(line)
    print(f"\nmissed_lines: {len(rows)} files, {total} missed lines")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
