"""Tests for Pillar 7 theme pipeline trio:
- matugen-registry.jq requires_path & hook_async fields
- terminal_colors = "standard" WCAG AA >= 4.5:1 contrast (dark & light)
- pure_black_dark (#000000 dark surface) & byte-identical defaults
"""

from __future__ import annotations

import json
import subprocess
import unittest

from tests.utils import REPO_ROOT, SHELL_DIR

THEME_COLOR_JS = SHELL_DIR / "commons" / "lib" / "ThemeColor.js"
THEME_PALETTE_JS = SHELL_DIR / "commons" / "lib" / "ThemePalette.js"
REGISTRY_JQ = SHELL_DIR / "scripts" / "theme" / "matugen-registry.jq"
GOLDEN_PALETTE = REPO_ROOT / "tests" / "shell" / "fixtures" / "theme" / "golden" / "solid-tonal-spot.json"

ANSI_KEYS = [
    f"terminal_{variant}_{name}"
    for variant in ("normal", "bright")
    for name in ("black", "red", "green", "yellow", "blue", "magenta", "cyan", "white")
]


def _eval_palette(script: str) -> dict:
    harness = (
        'const fs = require("fs");\n'
        f'const tcSrc = fs.readFileSync({json.dumps(str(THEME_COLOR_JS))}, "utf8")\n'
        '  .split("\\n").filter(l => l.trim() !== ".pragma library").join("\\n");\n'
        'const ThemeColor = new Function(tcSrc + "\\nreturn { argbFromHex, hueChromaOf, hexFromHueChromaTone, relativeLuminance, contrastRatio, ensureContrast };")();\n'
        f'const tpSrc = fs.readFileSync({json.dumps(str(THEME_PALETTE_JS))}, "utf8")\n'
        '  .split("\\n").filter(l => l.trim() !== ".pragma library" && !l.trim().startsWith(".import ")).join("\\n");\n'
        'const ThemePalette = new Function("ThemeColor", tpSrc + "\\nreturn { terminalTokens, paletteWithTerminals };")(ThemeColor);\n'
        + script
    )
    proc = subprocess.run(["node", "-e", harness], capture_output=True, text=True, check=False, timeout=15)
    if proc.returncode != 0:
        raise AssertionError(f"node failed: {proc.stderr or proc.stdout}")
    return json.loads(proc.stdout)


class TestThemePipelineTrio(unittest.TestCase):
    def test_defaults_are_byte_identical(self):
        golden = json.loads(GOLDEN_PALETTE.read_text(encoding="utf-8"))
        for mode in ("dark", "light"):
            res = _eval_palette(
                f"const pal = {json.dumps(golden[mode])};\n"
                f"const a = ThemePalette.paletteWithTerminals(pal, {json.dumps(mode)});\n"
                f"const b = ThemePalette.paletteWithTerminals(pal, {json.dumps(mode)}, {{ terminalColors: 'harmonized', pureBlackDark: false }});\n"
                "console.log(JSON.stringify({ same: JSON.stringify(a) === JSON.stringify(b) }));"
            )
            self.assertTrue(res["same"], f"{mode} default palette diverged")

    def test_standard_terminal_colors_wcag_aa(self):
        golden = json.loads(GOLDEN_PALETTE.read_text(encoding="utf-8"))
        for mode in ("dark", "light"):
            for pure_black in (False, True):
                with self.subTest(mode=mode, pure_black=pure_black):
                    res = _eval_palette(
                        f"const pal = {json.dumps(golden[mode])};\n"
                        f"const merged = ThemePalette.paletteWithTerminals(pal, {json.dumps(mode)}, {{ terminalColors: 'standard', pureBlackDark: {json.dumps(pure_black)} }});\n"
                        f"const keys = {json.dumps(ANSI_KEYS)};\n"
                        "const bg = merged.terminal_background;\n"
                        "const ratios = {};\n"
                        "for (const k of keys) ratios[k] = ThemeColor.contrastRatio(merged[k], bg);\n"
                        "console.log(JSON.stringify({ bg, surface: merged.surface, ratios }));"
                    )
                    if mode == "dark" and pure_black:
                        self.assertEqual(res["surface"], "#000000")
                        self.assertEqual(res["bg"], "#000000")
                    for key, ratio in res["ratios"].items():
                        self.assertGreaterEqual(ratio, 4.5, f"{mode} pure_black={pure_black} {key} contrast {ratio:.2f} < 4.5")

    def test_registry_jq_parses_requires_path_and_hook_async(self):
        sample = (
            "[templates.demo]\n"
            'input_path = "demo.tpl"\n'
            'output_path = "~/.config/demo/colors.conf"\n'
            'post_hook = "echo ok"\n'
            'requires_path = "~/.config/demo"\n'
            "hook_async = true\n"
            "\n"
            "[templates.sync_only]\n"
            'input_path = "sync.tpl"\n'
            'output_path = "/tmp/sync.conf"\n'
        )
        proc = subprocess.run(
            ["jq", "-Rs", "--arg", "base", "/tmp/base", "--arg", "origin", "builtin", "-f", str(REGISTRY_JQ)],
            input=sample,
            capture_output=True,
            text=True,
            check=False,
            timeout=10,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        data = json.loads(proc.stdout)
        self.assertEqual(data["errors"], [])
        by_id = {s["id"]: s for s in data["sections"]}
        self.assertTrue(by_id["demo"]["hookAsync"])
        self.assertTrue(by_id["demo"]["requiresPath"].endswith("/.config/demo"))
        self.assertFalse(by_id["sync_only"]["hookAsync"])
        self.assertEqual(by_id["sync_only"]["requiresPath"], "")


if __name__ == "__main__":
    unittest.main()
