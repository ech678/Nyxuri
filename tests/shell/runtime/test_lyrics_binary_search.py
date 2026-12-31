"""Unit tests for O(log N) binary search in shell/services/media/LyricsMath.js."""

from __future__ import annotations

import json
import subprocess
import unittest

from tests.utils import REPO_ROOT

LYRICS_MATH = REPO_ROOT / "shell" / "services" / "media" / "LyricsMath.js"


def _eval(lines: list[dict], positions: list[float]) -> list[int]:
    script = (
        'const fs = require("fs");\n'
        f'const src = fs.readFileSync({json.dumps(str(LYRICS_MATH))}, "utf8")\n'
        '  .split("\\n").filter(l => l.trim() !== ".pragma library").join("\\n");\n'
        'const M = new Function(src + "\\nreturn { activeLineIndex };")();\n'
        f'const lines = {json.dumps(lines)};\n'
        f'const pos = {json.dumps(positions)};\n'
        'console.log(JSON.stringify(pos.map(p => M.activeLineIndex(lines, p))));\n'
    )
    proc = subprocess.run(["node", "-e", script], capture_output=True, text=True, check=False, timeout=10)
    if proc.returncode != 0:
        raise AssertionError(proc.stderr or proc.stdout)
    return json.loads(proc.stdout)


class TestLyricsBinarySearch(unittest.TestCase):
    def test_empty_and_boundaries(self):
        self.assertEqual(_eval([], [0, 1000]), [-1, -1])
        lines = [{"timeMs": 1000}, {"timeMs": 2500}, {"timeMs": 5000}, {"timeMs": 9000}]
        self.assertEqual(
            _eval(lines, [-10, 0, 999, 1000, 1001, 2499, 2500, 4999, 5000, 8999, 9000, 99999]),
            [-1, -1, -1, 0, 0, 0, 1, 1, 2, 2, 3, 3],
        )

    def test_matches_linear_scan_with_duplicates(self):
        lines = [{"timeMs": i * 300} for i in range(500)]
        lines.insert(100, {"timeMs": 30000})
        positions = [0, 149, 150, 300, 29999, 30000, 30001, 149700, 200000]
        expected = []
        for p in positions:
            idx = -1
            for i, ln in enumerate(lines):
                if ln["timeMs"] <= p:
                    idx = i
                else:
                    break
            expected.append(idx)
        self.assertEqual(_eval(lines, positions), expected)


if __name__ == "__main__":
    unittest.main()
