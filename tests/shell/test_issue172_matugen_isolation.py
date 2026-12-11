"""Issue #172 regression: palette extraction must ignore user matugen config.

matugen loads ~/.config/matugen/config.toml by default, which renders every
registered template and runs each post_hook. The generator is only a palettes
slot (P4) and must pass an isolated --config, so plugin-owned files stay
untouched and user hooks never fire.
"""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
SHELL = REPO_ROOT / "shell"
GENERATOR = SHELL / "scripts/theme/generate-matugen-colors.sh"
PREVIEWS = SHELL / "scripts/theme/generate-matugen-previews.sh"
MATUGEN = shutil.which("matugen")
JQ = shutil.which("jq")


@unittest.skipUnless(MATUGEN and JQ, "matugen/jq not available in this environment")
class Issue172MatugenIsolation(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)
        self.home = self.root / "home"
        (self.home / ".config" / "matugen").mkdir(parents=True)
        self.leak_input = self.root / "leak-template.txt"
        self.leak_input.write_text("LEAK {{colors.primary.default.hex}}\n", encoding="utf-8")
        self.plugin_file = self.home / ".config" / "fastfetch" / "config.jsonc"
        self.plugin_file.parent.mkdir(parents=True)
        self.plugin_file.write_text('{"plugin":"owned"}\n', encoding="utf-8")
        self.hook_marker = self.root / "hook-ran"
        (self.home / ".config" / "matugen" / "config.toml").write_text(
            "[config]\n"
            "version_check = false\n"
            "\n"
            "[templates.leak]\n"
            f'input_path = "{self.leak_input}"\n'
            f'output_path = "{self.plugin_file}"\n'
            f'post_hook = "touch {self.hook_marker}"\n',
            encoding="utf-8",
        )
        self.generated = self.root / "generated"
        self.env = {
            **os.environ,
            "HOME": str(self.home),
            "XDG_CONFIG_HOME": str(self.home / ".config"),
            "NYXURI_SHELL_GENERATED_HOME": str(self.generated),
        }

    def tearDown(self):
        self._tmp.cleanup()

    def _assert_isolated(self):
        self.assertEqual(self.plugin_file.read_text(encoding="utf-8"), '{"plugin":"owned"}\n',
                         "user matugen template overwrote a plugin-owned file")
        self.assertFalse(self.hook_marker.exists(), "user matugen post_hook ran during palette extraction")

    def test_generator_isolated_from_user_matugen_config(self):
        result = subprocess.run(
            ["bash", str(GENERATOR), "--color", "#6750a4"],
            env=self.env, capture_output=True, text=True, timeout=120,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        colors = json.loads((self.generated / "nyxuri" / "colors.json").read_text(encoding="utf-8"))
        self.assertEqual(len(colors), 50)
        self.assertIn("core-ready", result.stdout)
        self._assert_isolated()

    def test_scheme_previews_isolated_from_user_matugen_config(self):
        result = subprocess.run(
            ["bash", str(PREVIEWS), "--color", "#6750a4"],
            env=self.env, capture_output=True, text=True, timeout=180,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self._assert_isolated()


if __name__ == "__main__":
    unittest.main()
