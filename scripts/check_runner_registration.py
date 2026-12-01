#!/usr/bin/env python3
"""Find Runner test domains that are defined but never executed.

The custom harness only runs what ``Tests/Runner/main.swift`` registers in
``runAllTests()``.  A ``func runXxxTests()`` that nobody calls is dead test
code: its assertions never run, so the coverage it was meant to add silently
does not exist.  This checker closes that gap.

Usage:
    python3 scripts/check_runner_registration.py [--root .]

Exit codes:
    0  every run*Tests definition has at least one call site
    1  orphan definitions found (printed one per line)
    2  Runner directory missing
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path
from typing import List, Optional, Tuple

DEFINITION = re.compile(r"^\s*func\s+(run\w+Tests)\s*\(", re.M)
CALL = re.compile(r"\b(run\w+Tests)\s*\(\s*\)")
FUNC_LINE = re.compile(r"^\s*(?:@\w+\s+)*(?:\w+\s+)*func\s+")


def scan(root: Path) -> Tuple[List[Tuple[str, str]], List[Tuple[str, str]]]:
    """Return (definitions, calls) as (function, file) pairs.

    Lines that declare a function are excluded from call-site scanning: the
    declaration ``func runATests()`` itself matches the call pattern.
    """
    runner = root / "Tests" / "Runner"
    if not runner.is_dir():
        raise FileNotFoundError(runner)
    definitions: List[Tuple[str, str]] = []
    calls: List[Tuple[str, str]] = []
    for path in sorted(runner.rglob("*.swift")):
        text = path.read_text(encoding="utf-8", errors="replace")
        relative = str(path.relative_to(root))
        for line in text.splitlines():
            call_line = line
            if FUNC_LINE.match(line):
                match = DEFINITION.match(line)
                if match:
                    definitions.append((match.group(1), relative))
                    # Blank the declared name so the declaration itself is not
                    # mistaken for a call site (one-line bodies still count).
                    call_line = line[: match.start(1)] + " " * len(match.group(1)) + line[match.end(1) :]
            for match in CALL.finditer(call_line):
                calls.append((match.group(1), relative))
    return definitions, calls


def find_orphans(definitions: List[Tuple[str, str]], calls: List[Tuple[str, str]]) -> List[Tuple[str, str]]:
    called = {name for name, _ in calls}
    return [(name, path) for name, path in definitions if name not in called]


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", default=".", help="repository root (default: .)")
    args = parser.parse_args(argv)

    root = Path(args.root)
    try:
        definitions, calls = scan(root)
    except FileNotFoundError as error:
        print(f"error: Runner directory not found: {error}", file=sys.stderr)
        return 2

    orphans = find_orphans(definitions, calls)
    print(f"Runner domains: {len(definitions)} defined, {len(calls)} call sites")
    if not orphans:
        print("All run*Tests definitions are registered.")
        return 0
    print(f"Orphan definitions ({len(orphans)}):")
    for name, path in orphans:
        print(f"  {path}: {name}()")
    return 1


if __name__ == "__main__":
    sys.exit(main())
