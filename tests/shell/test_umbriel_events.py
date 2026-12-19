import json
import shutil
import subprocess
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
SHELL = REPO_ROOT / "shell"


def read(path: str) -> str:
    return (SHELL / path).read_text(encoding="utf-8")


def run_node(relative, script):
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node is unavailable")
    text = (SHELL / relative).read_text(encoding="utf-8")
    source = "\n".join(
        line for line in text.splitlines()
        if not line.strip().startswith(".pragma") and not line.strip().startswith(".import")
    )
    result = subprocess.run([node, "-e", source + "\n" + script], capture_output=True, text=True, check=True)
    return json.loads(result.stdout)


class TestUmbrielEventModel(unittest.TestCase):
    def test_submap_and_overview_events(self):
        result = run_node(
            "plugins/umbriel/UmbrielModel.js",
            """
console.log(JSON.stringify({
    submapText: submapName("resize"),
    submapOk: submapName({ok: "move"}),
    submapNull: submapName(null),
    spreadOpen: overviewState({open: true, mode: "spread"}),
    workspacesOpen: overviewState({open: true, mode: "workspaces"}),
    noMode: overviewState({open: true}),
    closed: overviewState({open: false, mode: "spread"}),
    malformed: overviewState(null)
}));
""",
        )
        self.assertEqual(result["submapText"], "resize")
        self.assertEqual(result["submapOk"], "move")
        self.assertEqual(result["submapNull"], "")
        self.assertEqual(result["spreadOpen"], {"open": True, "mode": "spread"})
        self.assertEqual(result["workspacesOpen"], {"open": True, "mode": "workspaces"})
        self.assertEqual(result["noMode"], {"open": True, "mode": ""})
        self.assertEqual(result["closed"], {"open": False, "mode": "spread"})
        self.assertEqual(result["malformed"], {"open": False, "mode": ""})

    def test_screencast_state_transitions(self):
        result = run_node(
            "plugins/umbriel/UmbrielModel.js",
            """
const cleared = screencastState({serial: 1, kind: "clear"}, null);
const output = screencastState({serial: 2, kind: "output", output: "DP-1"}, cleared);
const follow = screencastState({serial: 3, kind: "follow_window"}, output);
const stopped = screencastState({serial: 4, kind: "follow_stop"}, follow);
const kept = screencastState({serial: 5, kind: "follow_stop"}, output);
const windowState = screencastState({serial: 6, kind: "window", identifier: "win-42"}, cleared);
const unknown = screencastState({serial: 7, kind: "unknown"}, output);
console.log(JSON.stringify({cleared, output, follow, stopped, kept, windowState, unknown}));
""",
        )
        self.assertEqual(result["cleared"], {"serial": 1, "active": False, "kind": "clear", "target": "", "following": False})
        self.assertEqual(result["output"], {"serial": 2, "active": True, "kind": "output", "target": "DP-1", "following": False})
        self.assertEqual(result["follow"], {"serial": 3, "active": True, "kind": "follow_window", "target": "", "following": True})
        self.assertEqual(result["stopped"], {"serial": 4, "active": True, "kind": "follow_stop", "target": "", "following": False})
        self.assertEqual(result["kept"], {"serial": 5, "active": True, "kind": "follow_stop", "target": "DP-1", "following": False})
        self.assertEqual(result["windowState"], {"serial": 6, "active": True, "kind": "window", "target": "win-42", "following": False})
        self.assertEqual(result["unknown"], {"serial": 7, "active": True, "kind": "output", "target": "DP-1", "following": False})

    def test_theme_and_layer_events(self):
        result = run_node(
            "plugins/umbriel/UmbrielModel.js",
            """
const theme = parseTheme({
    background: "#141419FF",
    border: {focused: "#7AA3FFFF"},
    overview: {workspace_background: "#00000044"},
    corner_radius: 10
});
const layers = parseLayers([
    {layer: "top", namespace: "nyxuri-bar", output: "DP-1", mapped: true, pid: 123, keyboard_interactivity: "none", focused: false, exclusive_zone: 32, anchor: ["top", "left"], x: 0, y: 2, w: 1920, h: 32},
    {layer: "background", namespace: "wallpaper", output: "DP-1", mapped: false},
    null
]);
console.log(JSON.stringify({
    theme,
    emptyTheme: parseTheme("invalid"),
    layerCount: layers.length,
    layer: layers[0],
    background: layers[1],
    emptyLayers: parseLayers({})
}));
""",
        )
        self.assertEqual(result["theme"]["background"], "#141419FF")
        self.assertEqual(result["theme"]["border"], {"focused": "#7AA3FFFF"})
        self.assertEqual(result["theme"]["overview"], {"workspace_background": "#00000044"})
        self.assertEqual(result["theme"]["corner_radius"], 10)
        self.assertEqual(result["emptyTheme"], {})
        self.assertEqual(result["layerCount"], 2)
        layer = result["layer"]
        self.assertEqual(layer["namespace"], "nyxuri-bar")
        self.assertTrue(layer["mapped"])
        self.assertEqual(layer["anchor"], ["top", "left"])
        self.assertEqual(layer["exclusiveZone"], 32)
        self.assertEqual(layer["keyboardInteractivity"], "none")
        self.assertEqual(result["background"]["mapped"], False)
        self.assertEqual(result["background"]["anchor"], [])
        self.assertEqual(result["emptyLayers"], [])


class TestUmbrielEventWiring(unittest.TestCase):
    def test_driver_subscribes_and_projects_events(self):
        driver = read("plugins/umbriel/Driver.qml")
        for event in ("submap", "screencast", "theme", "layers"):
            self.assertIn(f'"{event}"', driver)
        for token in (
            "property string overviewMode:",
            "property string keyboardSubmap:",
            "property var screencastState:",
            "readonly property bool screencastActive:",
            "property var compositorTheme:",
            "property var layerSurfaces:",
            'case "submap":',
            'case "screencast":',
            'case "theme":',
            'case "layers":',
            "UmbrielModel.overviewState(data)",
            "UmbrielModel.screencastState(data, root.screencastState)",
            "function stopScreencast()",
            'action: "screencast-clear"',
        ):
            self.assertIn(token, driver)

    def test_compositor_driver_exposes_event_state(self):
        driver = read("services/CompositorDriver.qml")
        for token in (
            "readonly property string overviewMode:",
            "readonly property string keyboardSubmap:",
            "readonly property var screencastState:",
            "readonly property bool screencastActive:",
            "readonly property string screencastKind:",
            "readonly property string screencastTarget:",
            "readonly property bool screencastFollowing:",
            "readonly property var compositorTheme:",
            "readonly property var layerSurfaces:",
            "function stopScreencast()",
        ):
            self.assertIn(token, driver)

    def test_submap_and_screencast_indicators(self):
        indicators = read("services/KeyboardIndicators.qml")
        for token in (
            "readonly property string submap: CompositorDriver.keyboardSubmap",
            "readonly property bool submapVisible:",
            "function _emitSubmapPopup()",
            "function onKeyboardSubmapChanged()",
            "root.popupKind === \"submap\"",
        ):
            self.assertIn(token, indicators)
        bar = read("plugins/bar/HyprlandXkbIndicator.qml")
        self.assertIn("KeyboardIndicators.submapVisible", bar)
        self.assertIn("KeyboardIndicators.submap", bar)
        island = read("plugins/bar/DynamicIsland.qml")
        for token in (
            "CompositorDriver.screencastActive",
            "function screencastText(): string",
            "CompositorDriver.stopScreencast()",
            "I18n.tr(\"Screen sharing\")",
            "\"screen_share\"",
        ):
            self.assertIn(token, island)

    def test_event_strings_are_translated(self):
        catalog = read("commons/i18n/zh_CN.toml")
        for key in ("Screen sharing", "Focused window", "Focused output"):
            self.assertIn(f'"{key}" = ', catalog)


if __name__ == "__main__":
    unittest.main()
