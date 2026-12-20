import json
import shutil
import subprocess
import tempfile
import tomllib
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]


def load(relative):
    return tomllib.loads((REPO_ROOT / relative).read_text(encoding="utf-8"))


class TestUmbrielConfigSchemaSync(unittest.TestCase):
    def test_appearance_uses_dual_compatible_overview_and_tab_bar_options(self):
        document = load("plugins/umbriel/appearance.toml")
        appearance = document["appearance"]
        # Post-1.1.0-only keys stay omitted until the next tagged Umbriel release.
        self.assertNotIn("corner_shape", appearance)

        tab_bar = appearance["tab_bar"]
        self.assertNotIn("style", tab_bar)
        self.assertNotIn("attach", tab_bar)
        self.assertEqual(tab_bar["position"], "left")
        self.assertEqual(tab_bar["height"], 4)
        self.assertEqual(tab_bar["font"], "sans 10")
        self.assertEqual(tab_bar["padding"], 8)
        self.assertEqual(tab_bar["gap"], 4)
        self.assertEqual(tab_bar["tab_gap"], 4)
        self.assertEqual(tab_bar["corner_radius"], 2)
        self.assertEqual(tab_bar["title_format"], "")
        self.assertEqual(tab_bar["title_align"], "center")
        self.assertTrue(tab_bar["visible"])
        self.assertFalse(tab_bar["hide_when_single"])
        self.assertEqual(tab_bar["max_tabs"], 0)
        self.assertEqual(tab_bar["overflow"], "scroll")

        overview = document["overview"]
        self.assertEqual(overview["shortcut_keys"], "1234567890")
        self.assertTrue(overview["right_button_pan"])
        self.assertFalse(overview["shortcuts"])
        self.assertFalse(overview["workspace_wallpaper"])

    def test_colors_and_theme_template_match_tab_bar_keys(self):
        colors = load("plugins/umbriel/colors.toml")["colors"]
        template = load("plugins/theme/umbriel.toml")["colors"]
        self.assertNotIn("tab_gap", colors["tab_bar"])
        self.assertNotIn("tab_gap", template["tab_bar"])
        self.assertEqual(set(template["tab_bar"]), set(colors["tab_bar"]))

    def test_umbriel_blueprint_validates_with_installed_binary(self):
        umbriel = shutil.which("umbriel")
        if not umbriel:
            self.skipTest("umbriel binary not installed")
        with tempfile.TemporaryDirectory() as tmp:
            dest = Path(tmp) / "umbriel"
            shutil.copytree(REPO_ROOT / "plugins" / "umbriel", dest)
            res = subprocess.run(
                [umbriel, "config", "validate", "-c", str(dest / "config.toml"), "--json"],
                capture_output=True,
                text=True,
                check=False,
            )
            payload = json.loads(res.stdout)
            self.assertTrue(payload.get("valid"), f"Invalid Umbriel config: {payload.get('diagnostics')}")
            self.assertEqual(payload.get("diagnostics", []), [])


if __name__ == "__main__":
    unittest.main()
