"""D-1/D5-5 type-scale contract gates.

The single library-wide type scale is M3Tokens.type (commons/, pinned
value-by-value in test_m3e_design_gates.TestM3TokensContract). These gates
keep it single: literal pixelSize values, retired singletons (Typography,
NexusStyle, Metrics), and the retired end4 Appearance.font ladder may not
come back.
"""
from __future__ import annotations

import re
import unittest
from pathlib import Path

from tests.shell._scan import live_files
from tests.utils import REPO_ROOT

SHELL = REPO_ROOT / "shell"

RE_LITERAL = re.compile(r"(?:font\.)?pixelSize:\s*\d")
RE_TYPOGRAPHY = re.compile(r"\bTypography\.")
RE_NEXUSSTYLE = re.compile(r"\bNexusStyle\.")
RE_METRICS = re.compile(r"\bMetrics\.")
RE_END4_LADDER = re.compile(r"Appearance\.font\.pixelSize")


def qml_files() -> list[Path]:
    return live_files(SHELL, (".qml",))


class TestSingleTypeScale(unittest.TestCase):
    """One table everywhere: M3Tokens.type in commons/."""

    def test_retired_singletons_stay_deleted(self):
        self.assertFalse((SHELL / "commons" / "Typography.qml").exists(),
                         "Typography was retired by D-1; M3Tokens.type is the scale")
        self.assertFalse((SHELL / "commons" / "NexusStyle.qml").exists(),
                         "NexusStyle was retired by D5-5; M3Tokens.type is the scale")
        self.assertFalse((SHELL / "commons" / "Metrics.qml").exists(),
                         "Metrics was retired by D5-5; M3Tokens is the geometry source")
        self.assertFalse((SHELL / "ui" / "legacy").exists(),
                         "shell/ui/legacy/ was retired by D5-5")
        for label, pattern in (("Typography", RE_TYPOGRAPHY), ("NexusStyle", RE_NEXUSSTYLE), ("Metrics", RE_METRICS)):
            offenders = [str(p) for p in qml_files() if pattern.search(p.read_text(encoding="utf-8"))]
            self.assertEqual(offenders, [], f"{label} references must not come back")

    def test_end4_appearance_font_ladder_stays_retired(self):
        offenders = [f"{p}:{i + 1}" for p in qml_files()
                     for i, line in enumerate(p.read_text(encoding="utf-8").splitlines())
                     if RE_END4_LADDER.search(line)]
        self.assertEqual(offenders, [],
                         "bar type reads M3Tokens.type; the end4 ladder is gone")

    def test_no_literal_pixel_size_anywhere(self):
        offenders = [f"{p}:{i + 1}" for p in qml_files()
                     for i, line in enumerate(p.read_text(encoding="utf-8").splitlines())
                     if RE_LITERAL.search(line)]
        self.assertEqual(offenders, [],
                         "every pixelSize must flow from M3Tokens tokens "
                         "(type scale, mono or icon ladder)")

    def test_m3tokens_consumers_import_commons(self):
        offenders = []
        for path in qml_files():
            if path == SHELL / "commons" / "M3Tokens.qml":
                continue
            code_lines = [l for l in path.read_text(encoding="utf-8").splitlines()
                          if not l.lstrip().startswith("//")]
            uses = any("M3Tokens." in l for l in code_lines)
            has_import = any(re.match(r"\s*import qs\.commons\s*$", l) for l in code_lines)
            if uses and not has_import:
                offenders.append(str(path))
        self.assertEqual(offenders, [],
                         "M3Tokens consumers must import qs.commons (exact line)")


if __name__ == "__main__":
    unittest.main()
