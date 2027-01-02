#!/usr/bin/env python3
"""Capability coverage matrix guard (T7, 2027-01-02).

Parses the real sources of truth and cross-checks the checked-in matrix doc
`docs/design/2027-01-02-capability-coverage-matrix.md`:

- `AgentSettingsCatalog.specs` (32 writable keys) vs matrix §5 rows;
- `AgentSettingsCatalog.readonlyKeys` (26 read-only keys) vs matrix §6 rows;
- every writable row carries a read-back field and at least one channel ✓;
- every read-only row is marked R on all three write channels;
- all 7 theme (TH1–TH7) and 7 style (ST1–ST7) capability rows have at least
  one reachable channel ✓ (so "每条能力至少一条通道可达" is verified, not prose);
- the three T7 readAll additions (`grid.gap`, `overlayPosition`,
  `titleEditorEnabled`) exist in the cwd catalog source;
- `docs/README.md` indexes the matrix and the doc concludes no gaps remain.

Runs in the stdlib-only unittest suite (`python3 -m unittest discover -s
scripts -p 'test_*.py'`), one of the five validate faces.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / "Sources" / "Api" / "AgentSettingsCatalog.swift"
DOC = ROOT / "docs" / "design" / "2027-01-02-capability-coverage-matrix.md"
DOCS_INDEX = ROOT / "docs" / "README.md"

SPEC_RE = re.compile(
    r'AgentSettingSpec\(key: "([^"]+)", category: "([^"]+)", kind: (.+?), '
    r'summary: "([^"]+)", sample: (.+?)\)'
)
READONLY_RE = re.compile(r"static let readonlyKeys: \[String\] = \[(.*?)\]", re.S)
ROW_RE = re.compile(r"^\|\s*(\d+)\s*\|\s*`([^`]+)`\s*\|(.*)$")
CAP_RE = re.compile(r"^\|\s*(TH|ST)(\d+)\s*\|(.*)$")


def _section(text: str, heading: str) -> str:
    """Body of a `## ...heading...` section up to the next `## ` heading."""
    lines = text.splitlines()
    start = None
    for i, line in enumerate(lines):
        if line.startswith("## ") and heading in line:
            start = i + 1
            break
    if start is None:
        return ""
    out = []
    for line in lines[start:]:
        if line.startswith("## "):
            break
        out.append(line)
    return "\n".join(out)


def _specs() -> "dict[str, str]":
    src = CATALOG.read_text(encoding="utf-8")
    found = SPEC_RE.findall(src)
    return {key: category for key, category, _kind, _summary, _sample in found}


def _readonly_keys() -> list:
    src = CATALOG.read_text(encoding="utf-8")
    m = READONLY_RE.search(src)
    if not m:
        return []
    return re.findall(r'"([^"]+)"', m.group(1))


class CapabilityCoverageMatrixTests(unittest.TestCase):
    def setUp(self):
        self.doc = DOC.read_text(encoding="utf-8")

    def test_doc_and_index_exist(self):
        self.assertTrue(DOC.is_file(), f"缺少矩阵文档: {DOC}")
        index = DOCS_INDEX.read_text(encoding="utf-8")
        self.assertIn("design/2027-01-02-capability-coverage-matrix.md", index)

    def test_catalog_source_shape(self):
        specs = _specs()
        self.assertEqual(len(specs), 32, f"specs 应为 32 条，实际 {len(specs)}")
        readonly = _readonly_keys()
        self.assertEqual(len(readonly), 26, f"readonlyKeys 应为 26 条，实际 {len(readonly)}")
        self.assertEqual(len(set(readonly)), 26, "readonlyKeys 有重复")
        self.assertEqual(set(specs) & set(readonly), set(), "可写键与只读键交集非空")

    def test_writable_matrix_matches_specs(self):
        specs = _specs()
        section = _section(self.doc, "5. 配置项可写矩阵")
        rows = {}
        for line in section.splitlines():
            m = ROW_RE.match(line)
            if not m:
                continue
            num, key, rest = m.groups()
            cols = [c.strip() for c in rest.split("|")]
            # cols: category, type, readback, cli, http, mcp (trailing empty from |)
            self.assertGreaterEqual(len(cols), 6, f"§5 第 {num} 行列数不足: {line}")
            rows[key] = cols
        self.assertEqual(len(rows), 32, f"§5 应有 32 行可写键，实际 {len(rows)}")
        self.assertEqual(set(rows), set(specs), "§5 键集与 AgentSettingsCatalog.specs 不一致")
        for key, cols in rows.items():
            category, _type, readback, cli, http, mcp = cols[:6]
            self.assertEqual(category, specs[key], f"{key} 类别与 specs 不一致")
            self.assertTrue(readback, f"{key} 缺少读回字段")
            self.assertRegex(readback, r"`[A-Za-z0-9_.]+`", f"{key} 读回字段应为反引号路径")
            for chan, cell in (("CLI", cli), ("HTTP", http), ("MCP", mcp)):
                self.assertIn("✓", cell, f"§5 {key} 在 {chan} 通道不可达")

    def test_readonly_matrix_matches_keys(self):
        readonly = set(_readonly_keys())
        section = _section(self.doc, "6. 只读配置项")
        rows = {}
        for line in section.splitlines():
            m = ROW_RE.match(line)
            if not m:
                continue
            num, key, rest = m.groups()
            cols = [c.strip() for c in rest.split("|")]
            consts = [c for c in cols if c]
            rows[key] = (num, consts)
        self.assertEqual(len(rows), 26, f"§6 应有 26 行只读键，实际 {len(rows)}")
        self.assertEqual(set(rows), readonly, "§6 键集与 AgentSettingsCatalog.readonlyKeys 不一致")
        for key, (_num, consts) in rows.items():
            # 面, 读回, CLI 写, HTTP 写, MCP 写
            self.assertGreaterEqual(len(consts), 5, f"§6 {key} 列数不足")
            face, readback, cli, http, mcp = consts[:5]
            self.assertTrue(face, f"{key} 缺少面")
            self.assertIn("✓", readback, f"{key} 只读名录不可读")
            for chan, cell in (("CLI", cli), ("HTTP", http), ("MCP", mcp)):
                self.assertIn("R", cell, f"§6 {key} 在 {chan} 写通道未标 R")
                self.assertIn("403", http) if chan == "HTTP" else None

    def test_theme_and_style_capabilities_reachable(self):
        seen = set()
        for line in self.doc.splitlines():
            m = CAP_RE.match(line)
            if not m:
                continue
            kind, num, rest = m.groups()
            cols = [c.strip() for c in rest.split("|")]
            # 能力, CLI, HTTP, MCP, 说明 (+ trailing empty)
            self.assertGreaterEqual(len(cols), 5, f"{kind}{num} 列数不足: {line}")
            name, cli, http, mcp = cols[:4]
            self.assertTrue(name, f"{kind}{num} 缺少能力名")
            self.assertTrue(
                any("✓" in c for c in (cli, http, mcp)),
                f"{kind}{num}（{name}）三通道均不可达",
            )
            if f"{kind}{num}" in ("TH5", "ST5"):
                # T4：模板能力三通道全 ✓（POST template + MCP 工具 + CLI --remote）
                for chan, cell in (("CLI", cli), ("HTTP", http), ("MCP", mcp)):
                    self.assertIn("✓", cell, f"{kind}{num}（{name}）在 {chan} 通道应为 ✓")
            seen.add(f"{kind}{num}")
        want = {f"TH{i}" for i in range(1, 8)} | {f"ST{i}" for i in range(1, 8)}
        self.assertEqual(seen, want, "§3/§4 应各含 TH1–TH7 与 ST1–ST7 能力行")

    def test_t7_readall_gaps_fixed_in_source(self):
        src = CATALOG.read_text(encoding="utf-8")
        readall = src[src.index("static func readAll()"):src.index("func apply(")]
        self.assertIn('"gap": TerminalGridPreferences.gap', readall)
        self.assertIn('"overlayPosition": ScreenOverlayManager.shared.preferences.position.rawValue', readall)
        self.assertIn('"titleEditorEnabled": TitleEditorPreferences.isEnabled', readall)
        # overlayEnabled 兼容保留
        self.assertIn('"overlayEnabled": ScreenOverlayManager.shared.preferences.isEnabled', readall)
        for field in ("`grid.gap`", "`overlayPosition`", "`titleEditorEnabled`"):
            self.assertIn(field, self.doc, f"矩阵文档未记录 {field} 修复")

    def test_doc_anchors_and_no_gap_conclusion(self):
        for marker in [
            "allowSettingsWrite", "settings_write_disabled", "settings_key_readonly",
            "parseCLIValue", "vibefocus_settings_set", "vibefocus_settings", "bubble.theme",
            "bubble.style", "AgentSettingsCatalog.swift", "readAll",
        ]:
            self.assertIn(marker, self.doc, f"矩阵文档缺少锚点: {marker}")
        self.assertIn("无缺口遗留", self.doc, "矩阵文档缺少「无缺口遗留」结论")
        # 除「无缺口遗留」结论与 §8 的否定式表述外，不得有真正的「缺口遗留」未解决项
        residual = self.doc.replace("无缺口遗留", "").replace("无「缺口遗留」字样残留", "")
        self.assertNotIn("缺口遗留", residual, "矩阵文档仍残留「缺口遗留」表述")


if __name__ == "__main__":
    unittest.main()
