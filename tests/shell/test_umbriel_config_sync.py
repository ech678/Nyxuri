import tomllib
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]


def load(relative):
    return tomllib.loads((REPO_ROOT / relative).read_text(encoding="utf-8"))


class TestUmbrielConfigSchemaSync(unittest.TestCase):
    def test_appearance_uses_current_overview_and_tab_bar_options(self):
        document = load("plugins/umbriel/appearance.toml")
        appearance = document["appearance"]
        self.assertEqual(appearance["corner_shape"], "smooth")

        tab_bar = appearance["tab_bar"]
        self.assertNotIn("style", tab_bar)
        self.assertEqual(tab_bar["position"], "left")
        self.assertEqual(tab_bar["attach"], "none")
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

    def test_tab_gap_color_is_in_defaults_and_theme_template(self):
        colors = load("plugins/umbriel/colors.toml")["colors"]
        self.assertEqual(colors["tab_bar"]["tab_gap"], "#111416FF")

        template = load("plugins/theme/umbriel.toml")["colors"]
        self.assertIn("tab_gap", template["tab_bar"])
        self.assertIn("surface_container_lowest", template["tab_bar"]["tab_gap"])
        self.assertEqual(set(template["tab_bar"]), set(colors["tab_bar"]))


if __name__ == "__main__":
    unittest.main()
