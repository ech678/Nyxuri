import json
import shutil
import subprocess
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
SHELL = REPO_ROOT / "shell"


def read(path: str) -> str:
    return (SHELL / path).read_text(encoding="utf-8")


def run_node(script):
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node is unavailable")
    parts = []
    for relative in ("plugins/umbriel/UmbrielConfigModel.js", "plugins/umbriel/UmbrielToml.js"):
        text = (SHELL / relative).read_text(encoding="utf-8")
        parts.append("\n".join(
            line for line in text.splitlines()
            if not line.strip().startswith(".pragma") and not line.strip().startswith(".import")
        ))
    parts.append(script)
    result = subprocess.run([node, "-e", "\n".join(parts)], capture_output=True, text=True, check=True)
    return json.loads(result.stdout)


class TestUmbrielOverviewSettingsModel(unittest.TestCase):
    def test_defaults_and_effective_values(self):
        result = run_node(
            """
const defaults = overviewSettings({});
const configured = overviewSettings({
    overview: {
        background_blur: false,
        workspace_wallpaper: false,
        workspace_shadow: false,
        shortcuts: false,
        shortcut_keys: "abc",
        titles: false,
        close_buttons: false,
        right_button_pan: true,
        spread: {all_workspaces: false, all_outputs: false, workspace_strip: false}
    }
});
console.log(JSON.stringify({defaults, configured}));
""",
        )
        defaults = result["defaults"]
        self.assertTrue(defaults["background_blur"])
        self.assertTrue(defaults["workspace_wallpaper"])
        self.assertTrue(defaults["workspace_shadow"])
        self.assertTrue(defaults["shortcuts"])
        self.assertEqual(defaults["shortcut_keys"], "1234567890")
        self.assertTrue(defaults["titles"])
        self.assertTrue(defaults["close_buttons"])
        self.assertFalse(defaults["right_button_pan"])
        self.assertEqual(defaults["spread"], {"all_workspaces": True, "all_outputs": True, "workspace_strip": True})

        configured = result["configured"]
        self.assertFalse(configured["titles"])
        self.assertFalse(configured["close_buttons"])
        self.assertFalse(configured["background_blur"])
        self.assertFalse(configured["workspace_wallpaper"])
        self.assertFalse(configured["workspace_shadow"])
        self.assertTrue(configured["right_button_pan"])
        self.assertEqual(configured["shortcut_keys"], "abc")
        self.assertEqual(configured["spread"], {"all_workspaces": False, "all_outputs": False, "workspace_strip": False})

    def test_set_overview_option_only_touches_known_keys(self):
        result = run_node(
            """
const base = {overview: {titles: false}, other: {keep: 1}};
const setTitle = setOverviewOption(base, "overview.titles", true);
const setSpread = setOverviewOption({overview: {spread: {all_outputs: false}}}, "overview.spread.workspace_strip", false);
const invalidValue = setOverviewOption(base, "overview.titles", "yes");
const unknownPath = setOverviewOption(base, "overview.bogus", true);
const badString = setOverviewOption(base, "overview.shortcut_keys", 5);
console.log(JSON.stringify({setTitle, setSpread, invalidValue, unknownPath, badString}));
""",
        )
        self.assertEqual(result["setTitle"], {"overview": {"titles": True}, "other": {"keep": 1}})
        self.assertEqual(result["setSpread"], {"overview": {"spread": {"all_outputs": False, "workspace_strip": False}}})
        self.assertEqual(result["invalidValue"], {"overview": {"titles": False}, "other": {"keep": 1}})
        self.assertEqual(result["unknownPath"], {"overview": {"titles": False}, "other": {"keep": 1}})
        self.assertEqual(result["badString"], {"overview": {"titles": False}, "other": {"keep": 1}})


class TestUmbrielOverviewSettingsWiring(unittest.TestCase):
    def test_backend_and_driver_expose_overview_settings(self):
        backend = read("plugins/umbriel/UmbrielConfigBackend.qml")
        for token in (
            "property var overview: ConfigModel.overviewSettings({})",
            "function _syncOverview()",
            "function setOverview(path, value)",
            'root.activeFeature = "overview"',
            "ConfigModel.setOverviewOption(root.integration || ({}), path, value)",
            "root._syncOverview()",
        ):
            self.assertIn(token, backend)
        driver = read("plugins/umbriel/Driver.qml")
        self.assertIn("readonly property var umbrielOverview: configBackend.overview", driver)
        self.assertIn("function setUmbrielOverview(path, value)", driver)
        facade = read("services/CompositorDriver.qml")
        self.assertIn("readonly property var umbrielOverview:", facade)
        self.assertIn("function setUmbrielOverview(path, value)", facade)

    def test_settings_page_toggles_overview_and_spread_options(self):
        page = read("plugins/umbriel/UmbrielSettingsPage.qml")
        for token in (
            'text: I18n.tr("Overview")',
            'text: I18n.tr("Spread")',
            'CompositorDriver.setUmbrielOverview("overview.titles", checked)',
            'CompositorDriver.setUmbrielOverview("overview.close_buttons", checked)',
            'CompositorDriver.setUmbrielOverview("overview.shortcuts", checked)',
            'CompositorDriver.setUmbrielOverview("overview.background_blur", checked)',
            'CompositorDriver.setUmbrielOverview("overview.workspace_wallpaper", checked)',
            'CompositorDriver.setUmbrielOverview("overview.workspace_shadow", checked)',
            'CompositorDriver.setUmbrielOverview("overview.right_button_pan", checked)',
            'CompositorDriver.setUmbrielOverview("overview.spread.all_workspaces", checked)',
            'CompositorDriver.setUmbrielOverview("overview.spread.all_outputs", checked)',
            'CompositorDriver.setUmbrielOverview("overview.spread.workspace_strip", checked)',
        ):
            self.assertIn(token, page)
        catalog = read("commons/i18n/zh_CN.toml")
        for key in ("Titles", "Close buttons", "Workspace wallpaper", "Workspace shadow", "Right button pan", "Spread", "All workspaces", "All outputs", "Workspace strip"):
            self.assertIn(f'"{key}" = ', catalog)


if __name__ == "__main__":
    unittest.main()
