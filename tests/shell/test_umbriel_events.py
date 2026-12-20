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
const s1 = screencastState({serial: 1, kind: "output", output: "DP-1"}, null);
const s2 = screencastState({serial: 2, kind: "follow_window"}, s1);
const s3 = screencastState({serial: 3, kind: "follow_stop"}, s1);
const s4 = screencastState({serial: 4, kind: "clear"}, s3);
const s5 = screencastState({serial: 5, kind: "window", identifier: "win-1"}, s4);
console.log(JSON.stringify({s1, s2, s3, s4, s5}));
""",
        )
        self.assertEqual(result["s1"], {"serial": 1, "active": True, "kind": "output", "target": "DP-1", "following": False})
        self.assertEqual(result["s2"], {"serial": 2, "active": True, "kind": "follow_window", "target": "", "following": True})
        self.assertEqual(result["s3"], {"serial": 3, "active": True, "kind": "follow_stop", "target": "DP-1", "following": False})
        self.assertEqual(result["s4"], {"serial": 4, "active": False, "kind": "clear", "target": "", "following": False})
        self.assertEqual(result["s5"], {"serial": 5, "active": True, "kind": "window", "target": "win-1", "following": False})

    def test_driver_subscribes_only_consumed_events(self):
        driver = read("plugins/umbriel/Driver.qml")
        self.assertIn('events: ["outputs", "workspaces", "windows", "overview", "keyboard_layout", "submap", "screencast"]', driver)
        # Unused theme / layers subscriptions must stay omitted to avoid high-frequency broadcast noise.
        self.assertNotIn('"layers"', driver)
        self.assertNotIn('"theme"', driver)
        self.assertIn('case "submap":', driver)
        self.assertIn('case "screencast":', driver)
        self.assertIn("function stopScreencast()", driver)

        facade = read("services/CompositorDriver.qml")
        for token in ("overviewMode", "keyboardSubmap", "screencastState", "screencastActive", "screencastKind", "screencastTarget", "screencastFollowing", "stopScreencast"):
            self.assertIn(token, facade)

        island = read("plugins/bar/DynamicIsland.qml")
        self.assertIn("CompositorDriver.screencastActive", island)
        self.assertIn("CompositorDriver.stopScreencast()", island)

        kbd = read("services/KeyboardIndicators.qml")
        self.assertIn("CompositorDriver.keyboardSubmap", kbd)
        self.assertIn("function onKeyboardSubmapChanged()", kbd)

        xkb = read("plugins/bar/HyprlandXkbIndicator.qml")
        self.assertIn("KeyboardIndicators.submapVisible", xkb)


if __name__ == "__main__":
    unittest.main()
