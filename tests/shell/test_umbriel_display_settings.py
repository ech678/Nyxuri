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


class TestUmbrielDisplayModel(unittest.TestCase):
    def test_output_settings_merge_runtime_and_config(self):
        result = run_node(
            """
const outputs = {
    count: 3,
    "DP-1": {name: "DP-1", make: "Dell", model: "U2720Q", serial: "ABC", current_mode: 0, modes: [{width: 3840, height: 2160, refresh_rate: 60000}], logical: {scale: 1.25, transform: "Normal"}, hdr_active: true, vrr_enabled: false},
    "HDMI-A-1": {name: "HDMI-A-1", make: "LG", model: "C2", serial: "XYZ", current_mode: null, modes: [], logical: null},
    "eDP-1": {name: "eDP-1", make: "BOE", model: "Panel", serial: "", current_mode: 1, modes: [{width: 1920, height: 1080, refresh_rate: 60000}, {width: 1920, height: 1080, refresh_rate: 120000}], logical: {scale: 1, transform: "Normal"}}
};
const config = {output: {"DP-1": {vrr: "always", tearing: true, hdr: "auto", direct_scanout: false, scale: 1.5}, "LG C2 XYZ": {hdr: "on"}}};
console.log(JSON.stringify(outputSettings(config, outputs)));
""",
        )
        self.assertEqual(len(result), 3)
        dp1, hdmi, edp = result
        self.assertEqual(dp1["configKey"], "DP-1")
        self.assertEqual(dp1["mode"], "3840x2160@60")
        self.assertEqual(dp1["modes"], [{"value": "3840x2160@60", "label": "3840 × 2160 @ 60 Hz"}])
        self.assertEqual(dp1["scale"], 1.5)
        self.assertEqual(dp1["vrr"], "always")
        self.assertTrue(dp1["tearing"])
        self.assertEqual(dp1["hdr"], "auto")
        self.assertFalse(dp1["direct_scanout"])
        self.assertTrue(dp1["hdr_active"])
        self.assertEqual(dp1["transform"], "Normal")

        self.assertEqual(hdmi["configKey"], "LG C2 XYZ")
        self.assertEqual(hdmi["hdr"], "on")
        self.assertEqual(hdmi["mode"], "")
        self.assertEqual(hdmi["scale"], 1)
        self.assertFalse(hdmi["tearing"])

        self.assertEqual(edp["configKey"], "eDP-1")
        self.assertEqual(edp["mode"], "1920x1080@120")
        self.assertEqual([option["value"] for option in edp["modes"]], ["1920x1080@60", "1920x1080@120"])
        self.assertEqual(edp["vrr"], "disabled")
        self.assertFalse(edp["tearing"])
        self.assertEqual(edp["hdr"], "off")
        self.assertTrue(edp["direct_scanout"])

    def test_set_output_option_validates_and_merges(self):
        result = run_node(
            """
const base = {output: {"DP-1": {vrr: "always", tearing: true}}, overview: {titles: false}};
const setTear = setOutputOption(base, "DP-1", "tearing", false);
const setVrr = setOutputOption(base, "DP-1", "vrr", "fullscreen");
const setHdr = setOutputOption(base, "DP-1", "hdr", "auto");
const setScale = setOutputOption(base, "DP-1", "scale", 1.5);
const badBool = setOutputOption(base, "DP-1", "tearing", "yes");
const badVrr = setOutputOption(base, "DP-1", "vrr", "sometimes");
const badScale = setOutputOption(base, "DP-1", "scale", 5);
const badKey = setOutputOption(base, "DP-1", "bogus", true);
const emptyKey = setOutputOption(base, "", "tearing", false);
const spaced = setOutputOption(base, "LG C2 XYZ", "mode", "2560x1440@120");
const roundtrip = parse(stringify(spaced));
console.log(JSON.stringify({setTear, setVrr, setHdr, setScale, badBool, badVrr, badScale, badKey, emptyKey, roundtrip}));
""",
        )
        self.assertEqual(result["setTear"], {"output": {"DP-1": {"vrr": "always", "tearing": False}}, "overview": {"titles": False}})
        self.assertEqual(result["setVrr"]["output"]["DP-1"], {"vrr": "fullscreen", "tearing": True})
        self.assertEqual(result["setHdr"]["output"]["DP-1"], {"vrr": "always", "tearing": True, "hdr": "auto"})
        self.assertEqual(result["setScale"]["output"]["DP-1"], {"vrr": "always", "tearing": True, "scale": 1.5})
        for key in ("badBool", "badVrr", "badScale", "badKey", "emptyKey"):
            self.assertEqual(result[key], {"output": {"DP-1": {"vrr": "always", "tearing": True}}, "overview": {"titles": False}})
        self.assertEqual(result["roundtrip"]["output"]["LG C2 XYZ"], {"mode": "2560x1440@120"})
        self.assertEqual(result["roundtrip"]["output"]["DP-1"], {"vrr": "always", "tearing": True})


class TestUmbrielDisplaySettingsWiring(unittest.TestCase):
    def test_backend_and_driver_expose_display_settings(self):
        backend = read("plugins/umbriel/UmbrielConfigBackend.qml")
        for token in (
            "property var runtimeOutputs: []",
            "property var displays: []",
            "function _syncDisplay()",
            "function setOutputs(outputs)",
            "function setDisplay(outputKey, key, value)",
            'root.activeFeature = "display"',
            "ConfigModel.setOutputOption(root.integration || ({}), outputKey, key, value)",
            "property bool previewActive: false",
            "function previewDisplay(outputKey, key, value)",
            "function confirmDisplayPreview()",
            "function revertDisplayPreview()",
            "interval: 15000",
        ):
            self.assertIn(token, backend)
        driver = read("plugins/umbriel/Driver.qml")
        self.assertIn("readonly property var umbrielDisplays: configBackend.displays", driver)
        self.assertIn("function setUmbrielDisplay(outputKey, key, value)", driver)
        self.assertIn("root.configBackend.setOutputs(root.outputs)", driver)
        self.assertIn("readonly property bool umbrielPreviewActive: configBackend.previewActive", driver)
        self.assertIn("function previewUmbrielDisplay(outputKey, key, value)", driver)
        self.assertIn("function confirmUmbrielDisplayPreview()", driver)
        self.assertIn("function revertUmbrielDisplayPreview()", driver)
        facade = read("services/CompositorDriver.qml")
        self.assertIn("readonly property var umbrielDisplays:", facade)
        self.assertIn("function setUmbrielDisplay(outputKey, key, value)", facade)
        self.assertIn("readonly property bool umbrielPreviewActive:", facade)
        self.assertIn("function previewUmbrielDisplay(outputKey, key, value)", facade)

    def test_settings_page_exposes_display_toggles(self):
        page = read("plugins/umbriel/UmbrielSettingsPage.qml")
        for token in (
            'text: I18n.tr("Displays")',
            'label: I18n.tr("No displays detected")',
            "model: CompositorDriver.umbrielDisplays",
            'CompositorDriver.setUmbrielDisplay(modelData.configKey, "vrr", checked ? "always" : "disabled")',
            'CompositorDriver.setUmbrielDisplay(modelData.configKey, "tearing", checked)',
            'CompositorDriver.setUmbrielDisplay(modelData.configKey, "hdr", checked ? "auto" : "off")',
            'CompositorDriver.setUmbrielDisplay(modelData.configKey, "direct_scanout", checked)',
            "CompositorDriver.previewUmbrielDisplay(modelData.configKey, \"mode\", String(value))",
            "CompositorDriver.confirmUmbrielDisplayPreview()",
            "CompositorDriver.revertUmbrielDisplayPreview()",
            'message: I18n.tr("Display changes will revert in 15 seconds unless confirmed.")',
            'text: I18n.tr("Keep display changes")',
            'text: I18n.tr("Revert display changes")',
            'text: I18n.tr("Variable refresh rate")',
            'text: I18n.tr("Tearing")',
            'text: I18n.tr("HDR")',
            'text: I18n.tr("Direct scanout")',
        ):
            self.assertIn(token, page)
        catalog = read("commons/i18n/zh_CN.toml")
        for key in ("Tearing", "HDR", "Direct scanout", "No displays detected", "Display changes will revert in 15 seconds unless confirmed.", "Keep display changes", "Revert display changes"):
            self.assertIn(f'"{key}" = ', catalog)


if __name__ == "__main__":
    unittest.main()
