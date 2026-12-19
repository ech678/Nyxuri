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


class TestUmbrielConfigIntegrationModel(unittest.TestCase):
    def test_integration_states(self):
        result = run_node(
            """
console.log(JSON.stringify({
    hotReady: hotCornersState({hot_corners: {top_left: {enabled: false}}}),
    hotDefault: hotCornersState({}),
    hotConflict: hotCornersState({hot_corners: {bottom_right: {enabled: true}}}),
    overviewReady: overviewState({overview: {workspace_wallpaper: false}, colors: {overview: {workspace_background: "#00000000"}}}),
    overviewOpaque: overviewState({overview: {workspace_wallpaper: false}, colors: {overview: {workspace_background: "#00000044"}}}),
    overviewWallpaper: overviewState({overview: {workspace_wallpaper: true}, colors: {overview: {workspace_background: "#00000000"}}}),
    overviewMissing: overviewState({}),
    cursorReady: cursorState({input: {cursor: {hardware_cursor: true}}}),
    cursorDisabled: cursorState({input: {cursor: {hardware_cursor: false}}}),
    cursorMissing: cursorState({}),
    unknown: state({}, "effects")
}));
""",
        )
        self.assertEqual(result["hotReady"], "ready")
        self.assertEqual(result["hotDefault"], "ready")
        self.assertEqual(result["hotConflict"], "conflict")
        self.assertEqual(result["overviewReady"], "ready")
        self.assertEqual(result["overviewOpaque"], "needs-setup")
        self.assertEqual(result["overviewWallpaper"], "needs-setup")
        self.assertEqual(result["overviewMissing"], "needs-setup")
        self.assertEqual(result["cursorReady"], "ready")
        self.assertEqual(result["cursorDisabled"], "needs-setup")
        self.assertEqual(result["cursorMissing"], "needs-setup")
        self.assertEqual(result["unknown"], "unsupported")

    def test_integration_setup_merges_and_roundtrips(self):
        result = run_node(
            """
const hot = integrationSetup({hot_corners: {top_left: {enabled: true, delay_ms: 500, action: "overview-open"}}}, "hot-corners", {});
const overview = integrationSetup({overview: {zoom: 0.5}, colors: {overview: {badge: "#7AA3FFFF"}}}, "overview", {});
const cursor = integrationSetup({}, "cursor", {theme: "Bibata", size: 32, hideTyping: true, hideAfter: 1500});
const clamped = integrationSetup({}, "cursor", {theme: "", size: 999, hideAfter: -5});
const roundtrip = parse(stringify(overview));
console.log(JSON.stringify({hot, overview, cursor, clamped, roundtrip}));
""",
        )
        self.assertFalse(result["hot"]["hot_corners"]["top_left"]["enabled"])
        self.assertEqual(result["hot"]["hot_corners"]["top_left"]["delay_ms"], 500)
        self.assertEqual(result["hot"]["hot_corners"]["top_left"]["action"], "overview-open")
        for corner in ("top_left", "top_right", "bottom_left", "bottom_right"):
            self.assertFalse(result["hot"]["hot_corners"][corner]["enabled"])

        overview = result["overview"]
        self.assertEqual(overview["overview"], {"zoom": 0.5, "workspace_wallpaper": False})
        self.assertEqual(overview["colors"]["overview"], {"badge": "#7AA3FFFF", "workspace_background": "#00000000"})
        self.assertEqual(result["roundtrip"], overview)

        cursor = result["cursor"]["input"]["cursor"]
        self.assertEqual(cursor["theme"], "Bibata")
        self.assertEqual(cursor["size"], 32)
        self.assertTrue(cursor["hardware_cursor"])
        self.assertFalse(cursor["follows_focus"])
        self.assertTrue(cursor["hide_when_typing"])
        self.assertEqual(cursor["hide_timeout_ms"], 1500)
        clamped = result["clamped"]["input"]["cursor"]
        self.assertEqual(clamped["theme"], "Adwaita")
        self.assertEqual(clamped["size"], 128)
        self.assertEqual(clamped["hide_timeout_ms"], 0)


class TestUmbrielConfigIntegrationWiring(unittest.TestCase):
    def test_backend_reads_and_writes_managed_integration_file(self):
        backend = read("plugins/umbriel/UmbrielConfigBackend.qml")
        for token in (
            'integrationPath: Paths.xdgConfigHome + "/umbriel/nyxuri-integration.toml"',
            "function setConfigTexts(",
            "UmbrielToml.merge(",
            "ConfigModel.integrationSetup(",
            "integrationFile.setText(UmbrielToml.stringify(next))",
            "function refresh()",
            "signal refreshRequested",
            "FileView {",
        ):
            self.assertIn(token, backend)

    def test_driver_exposes_config_integration(self):
        driver = read("plugins/umbriel/Driver.qml")
        for token in (
            "UmbrielConfigBackend {",
            "readonly property bool supportsHotCornersConfig: true",
            "readonly property bool supportsCursorConfig: true",
            "readonly property bool supportsOverviewConfig: true",
            'readonly property bool hotCornersReady: configBackend.ready("hot-corners")',
            'readonly property bool cursorIntegrationReady: configBackend.ready("cursor")',
            "return configBackend.state(feature);",
            "return configBackend.ready(feature);",
            "configBackend.setup(feature);",
            "configBackend.update(feature);",
            'configBackend.update("cursor");',
            "root.configBackend.setConfigTexts(",
        ):
            self.assertIn(token, driver)

    def test_managed_include_and_preserve(self):
        config = (REPO_ROOT / "plugins" / "umbriel" / "config.toml").read_text(encoding="utf-8")
        self.assertIn('"nyxuri-integration.toml",', config)
        manifest = (REPO_ROOT / "plugins" / "umbriel" / "manifest.toml").read_text(encoding="utf-8")
        self.assertIn('"nyxuri-integration.toml"', manifest)

    def test_settings_page_surfaces_integration_prompts(self):
        page = read("plugins/umbriel/UmbrielSettingsPage.qml")
        for token in (
            'text: I18n.tr("Integration")',
            'title: I18n.tr("Hot corners integration")',
            'title: I18n.tr("Overview integration")',
            'title: I18n.tr("Cursor integration")',
            'onSetupRequested: CompositorDriver.setupConfig("hot-corners")',
            'onSetupRequested: CompositorDriver.setupConfig("overview")',
            'onSetupRequested: CompositorDriver.setupConfig("cursor")',
            'I18n.tr("Hot corners: %1").arg(CompositorDriver.configState("hot-corners"))',
            'I18n.tr("Overview: %1").arg(CompositorDriver.configState("overview"))',
            'I18n.tr("Cursor: %1").arg(CompositorDriver.configState("cursor"))',
        ):
            self.assertIn(token, page)
        catalog = read("commons/i18n/zh_CN.toml")
        for key in ("Integration", "Hot corners integration", "Overview integration", "Cursor integration"):
            self.assertIn(f'"{key}" = ', catalog)


if __name__ == "__main__":
    unittest.main()
