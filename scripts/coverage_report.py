#!/usr/bin/env python3
"""Turn an llvm-cov LCOV export into actionable coverage guidance.

The repository already produces a real LCOV file through
``scripts/coverage_test_runner.sh`` (profile-instrumented VibeFocusTestRunner
+ llvm-profdata/llvm-cov).  This tool answers the questions that raw numbers do
not: which modules drag the total down, which files have the most untested
lines, and which files regressed since the last recorded baseline.

Usage:
    python3 scripts/coverage_report.py coverage.lcov
    python3 scripts/coverage_report.py coverage.lcov --fail-under 65
    python3 scripts/coverage_report.py coverage.lcov --baseline /tmp/base.tsv
    python3 scripts/coverage_report.py coverage.lcov --write-baseline base.tsv
    python3 scripts/coverage_report.py coverage.lcov --exclude 'Sources/App/*'

Exit codes:
    0  report produced (and every requested gate passed)
    1  --fail-under / --baseline gate failed
    2  input or usage error (missing LCOV, no matching files)
"""

from __future__ import annotations

import argparse
import fnmatch
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Tuple


@dataclass
class FileCoverage:
    path: str
    lines: Dict[int, int] = field(default_factory=dict)
    functions: Dict[str, int] = field(default_factory=dict)

    @property
    def lines_total(self) -> int:
        return len(self.lines)

    @property
    def lines_hit(self) -> int:
        return sum(1 for count in self.lines.values() if count > 0)

    @property
    def lines_missed(self) -> int:
        return self.lines_total - self.lines_hit

    @property
    def functions_total(self) -> int:
        return len(self.functions)

    @property
    def functions_hit(self) -> int:
        return sum(1 for count in self.functions.values() if count > 0)

    @property
    def percent(self) -> float:
        if self.lines_total == 0:
            return 0.0
        return 100.0 * self.lines_hit / self.lines_total


def _normalize_path(raw: str, root: Path) -> Optional[str]:
    """Return a repo-relative path when the record lives under Sources/."""
    path = raw.strip().replace("\\", "/")
    if path.startswith("./"):
        path = path[2:]
    marker = "/Sources/"
    if marker in path:
        return "Sources/" + path.split(marker, 1)[1]
    if path.startswith("Sources/"):
        return path
    try:
        relative = str(Path(path).resolve().relative_to(root.resolve()))
    except (OSError, ValueError):
        return None
    if relative.startswith("Sources/"):
        return relative
    return None


def parse_lcov(path: Path, root: Path) -> Dict[str, FileCoverage]:
    """Parse an LCOV file, keeping only Sources/ records.

    Duplicate records for the same source file are merged by taking the
    highest count per line/function; llvm-cov normally emits one record per
    file, but merged profiles are not guaranteed to stay that way.
    """
    files: Dict[str, FileCoverage] = {}
    current: Optional[FileCoverage] = None

    with path.open("r", encoding="utf-8", errors="replace") as handle:
        for raw_line in handle:
            line = raw_line.rstrip("\n")
            if line.startswith("SF:"):
                normalized = _normalize_path(line[3:], root)
                if normalized is None:
                    current = None
                else:
                    current = files.setdefault(normalized, FileCoverage(normalized))
                continue
            if current is None:
                continue
            if line.startswith("DA:"):
                body = line[3:]
                try:
                    line_no, count = body.split(",", 2)[:2]
                    line_index = int(line_no)
                    hits = int(count)
                except ValueError:
                    continue
                previous = current.lines.get(line_index, 0)
                current.lines[line_index] = max(previous, hits)
            elif line.startswith("FNDA:"):
                body = line[5:]
                try:
                    count_text, name = body.split(",", 1)
                    hits = int(count_text)
                except ValueError:
                    continue
                previous = current.functions.get(name, 0)
                current.functions[name] = max(previous, hits)
            elif line.startswith("end_of_record"):
                current = None

    return files


def module_of(path: str) -> str:
    parts = path.split("/")
    if len(parts) >= 3 and parts[0] == "Sources":
        return parts[1]
    return "(sources root)"


def aggregate(files: Iterable[FileCoverage]) -> Tuple[int, int, int, int]:
    total = hit = functions_total = functions_hit = 0
    for item in files:
        total += item.lines_total
        hit += item.lines_hit
        functions_total += item.functions_total
        functions_hit += item.functions_hit
    return total, hit, functions_total, functions_hit


def format_percent(hit: int, total: int) -> str:
    if total == 0:
        return "   n/a"
    return f"{100.0 * hit / total:5.2f}%"


def print_report(files: Dict[str, FileCoverage], top: int, min_lines: int) -> None:
    ordered = list(files.values())
    total, hit, functions_total, functions_hit = aggregate(ordered)
    label = "file" if len(ordered) == 1 else "files"
    print(f"Coverage report: Sources/ ({len(ordered)} {label})")
    print(f"  Lines      {hit:7d} / {total:7d}  {format_percent(hit, total)}")
    print(f"  Functions  {functions_hit:7d} / {functions_total:7d}  "
          f"{format_percent(functions_hit, functions_total)}")

    modules: Dict[str, List[int]] = {}
    for item in ordered:
        bucket = modules.setdefault(module_of(item.path), [0, 0])
        bucket[0] += item.lines_hit
        bucket[1] += item.lines_total
    print("\nBy module (lines):")
    print(f"  {'Module':<20} {'Covered/Total':>18} {'Cover':>8}")
    for name, (module_hit, module_total) in sorted(
        modules.items(), key=lambda pair: pair[1][1] - pair[1][0], reverse=True
    ):
        print(f"  {name:<20} {module_hit:7d}/{module_total:7d} "
              f"{format_percent(module_hit, module_total):>8}")

    candidates = [item for item in ordered if item.lines_total >= min_lines and item.lines_missed > 0]
    candidates.sort(key=lambda item: (-item.lines_missed, item.lines_total, item.path))
    print(f"\nFiles with the most missed lines (top {min(top, len(candidates))}):")
    for item in candidates[:top]:
        print(f"  {item.lines_hit:6d}/{item.lines_total:<6d} missed {item.lines_missed:5d} "
              f"{item.percent:5.1f}%  {item.path}")

    untested = sorted(
        (item for item in ordered if item.lines_total > 0 and item.lines_hit == 0),
        key=lambda item: (-item.lines_total, item.path),
    )
    print(f"\nUntested files (0% line coverage): {len(untested)}")
    for item in untested[:top]:
        print(f"  {item.lines_total:6d} lines  {item.path}")


def read_baseline(path: Path) -> Dict[str, Tuple[int, int]]:
    baseline: Dict[str, Tuple[int, int]] = {}
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split("\t")
        if len(parts) != 3 or parts[0] == "path":
            continue
        try:
            baseline[parts[0]] = (int(parts[1]), int(parts[2]))
        except ValueError:
            continue
    return baseline


def write_baseline(path: Path, files: Dict[str, FileCoverage]) -> None:
    rows = ["path\tlines\tcovered"]
    for item in sorted(files.values(), key=lambda entry: entry.path):
        rows.append(f"{item.path}\t{item.lines_total}\t{item.lines_hit}")
    path.write_text("\n".join(rows) + "\n", encoding="utf-8")


def check_baseline(
    files: Dict[str, FileCoverage],
    baseline: Dict[str, Tuple[int, int]],
    max_drop: int,
) -> List[str]:
    regressions: List[str] = []
    for path, (_, baseline_hit) in sorted(baseline.items()):
        item = files.get(path)
        if item is None:
            continue
        drop = baseline_hit - item.lines_hit
        if drop > max_drop:
            regressions.append(f"{path}: {baseline_hit} -> {item.lines_hit} (-{drop})")
    return regressions


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("lcov", help="LCOV file produced by llvm-cov export")
    parser.add_argument("--root", default=".", help="repository root (default: .)")
    parser.add_argument("--top", type=int, default=20, help="rows in each guidance list")
    parser.add_argument(
        "--min-lines",
        type=int,
        default=1,
        help="ignore files with fewer instrumented lines in the ranked list",
    )
    parser.add_argument(
        "--fail-under",
        type=float,
        default=0.0,
        help="exit 1 when total line coverage is below this percentage (0 disables)",
    )
    parser.add_argument("--baseline", help="baseline TSV to compare against")
    parser.add_argument(
        "--exclude",
        action="append",
        default=[],
        metavar="GLOB",
        help="drop files matching this repo-relative glob (repeatable); use for "
        "paths already listed in docs/coverage-exemption-ledger.md",
    )
    parser.add_argument("--max-drop", type=int, default=0,
                        help="allowed covered-line drop per file before failing")
    parser.add_argument("--write-baseline", help="write the current numbers as a TSV baseline")
    return parser


def main(argv: Optional[List[str]] = None) -> int:
    args = build_parser().parse_args(argv)
    lcov_path = Path(args.lcov)
    if not lcov_path.is_file():
        print(f"error: LCOV file not found: {lcov_path}", file=sys.stderr)
        return 2
    files = parse_lcov(lcov_path, Path(args.root))
    if args.exclude:
        files = {
            path: item
            for path, item in files.items()
            if not any(fnmatch.fnmatch(path, pattern) for pattern in args.exclude)
        }
    if not files:
        print("error: no Sources/ records found in LCOV", file=sys.stderr)
        return 2

    print_report(files, max(0, args.top), max(1, args.min_lines))

    total, hit, _, _ = aggregate(files.values())
    failed = False
    if args.write_baseline:
        write_baseline(Path(args.write_baseline), files)
        print(f"\nBaseline written to {args.write_baseline}")
    if args.fail_under > 0:
        percent = 100.0 * hit / total if total else 0.0
        if percent < args.fail_under:
            print(f"\nGATE FAILED: line coverage {percent:.2f}% < {args.fail_under:.2f}%")
            failed = True
        else:
            print(f"\nGate passed: line coverage {percent:.2f}% >= {args.fail_under:.2f}%")
    if args.baseline:
        baseline = read_baseline(Path(args.baseline))
        regressions = check_baseline(files, baseline, args.max_drop)
        if regressions:
            print(f"\nBaseline regressions ({len(regressions)}):")
            for entry in regressions:
                print(f"  - {entry}")
            failed = True
        else:
            print("\nBaseline check passed: no file regressed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
