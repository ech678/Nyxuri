import json
import shutil
import subprocess
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
SHELL = REPO_ROOT / "shell"


def read(relative):
    return (SHELL / relative).read_text(encoding="utf-8")


def run_node(relative, script):
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node is unavailable")
    text = (SHELL / relative).read_text(encoding="utf-8")
    source = "\n".join(
        line for line in text.splitlines()
        if not line.strip().startswith(".pragma") and not line.strip().startswith(".import")
    )
    res = subprocess.run([node, "-e", source + "\n" + script], capture_output=True, text=True, check=True)
    return json.loads(res.stdout)


class TestUmbrielPermissionsModel(unittest.TestCase):
    def test_parses_global_shortcuts_and_input_capture(self):
        result = run_node(
            "plugins/umbriel/UmbrielPermissionsModel.js",
            """
const gs = parseGlobalShortcuts([
    {
        application: "org.example.App",
        live: true,
        shortcuts: [
            {id: "ptt", description: "Push to talk", trigger: "Mod+M", candidate: "Mod+M", source: "config", conflict: "none", session: 1, pending: false},
            {id: "overlay", description: "", trigger: "", candidate: null, source: "preferred", conflict: "unassigned", session: null, pending: true}
        ]
    },
    null
]);
const ic = parseInputCapturePermissions([
    {id: "g1", application: "com.example.Kvm", capabilities: 3, persist_mode: 2},
    {id: "", application: "invalid", capabilities: 1, persist_mode: 1},
    {id: "g2", application: "", capabilities: 1, persistMode: 1}
]);
console.log(JSON.stringify({
    gs,
    ic,
    caps3: inputCaptureCapabilityKeys(3),
    caps1: inputCaptureCapabilityKeys(1),
    caps0: inputCaptureCapabilityKeys(0),
    pm2: inputCapturePersistModeKey(2),
    pm1: inputCapturePersistModeKey(1),
    pm0: inputCapturePersistModeKey(0)
}));
""",
        )
        self.assertEqual(len(result["gs"]), 1)
        self.assertEqual(result["gs"][0]["application"], "org.example.App")
        self.assertTrue(result["gs"][0]["live"])
        self.assertEqual(result["gs"][0]["shortcuts"][0]["trigger"], "Mod+M")
        self.assertIsNone(result["gs"][0]["shortcuts"][1]["trigger"])
        self.assertTrue(result["gs"][0]["shortcuts"][1]["pending"])
        self.assertEqual(len(result["ic"]), 2)
        self.assertEqual(result["ic"][0]["id"], "g1")
        self.assertEqual(result["ic"][1]["id"], "g2")
        self.assertEqual(result["caps3"], ["keyboard", "pointer"])
        self.assertEqual(result["caps1"], ["keyboard"])
        self.assertEqual(result["caps0"], [])
        self.assertEqual(result["pm2"], "remembered")
        self.assertEqual(result["pm1"], "application")
        self.assertEqual(result["pm0"], "unknown")

    def test_permissions_decoupled_from_compositor_driver_facade(self):
        facade = read("services/CompositorDriver.qml")
        self.assertIn("readonly property var activeDriver: _driver", facade)
        for forbidden in (
            "globalShortcutApplications",
            "globalShortcutsLoading",
            "globalShortcutsError",
            "inputCapturePermissions",
            "inputCaptureLoading",
            "inputCaptureError",
            "refreshPermissions",
            "revokeGlobalShortcut",
            "openGlobalShortcutEditor",
            "revokeInputCapturePermission",
        ):
            self.assertNotIn(forbidden, facade, f"CompositorDriver.qml must stay free of {forbidden}")

        driver = read("plugins/umbriel/Driver.qml")
        for token in (
            "property var globalShortcutApplications: []",
            "property var inputCapturePermissions: []",
            "function refreshPermissions()",
            "function revokeGlobalShortcut(application)",
            "function openGlobalShortcutEditor()",
            "function revokeInputCapturePermission(id)",
            "cb(exitCode, reply);",
        ):
            self.assertIn(token, driver)

        page = read("plugins/umbriel/UmbrielSettingsPage.qml")
        self.assertIn("CompositorDriver.activeDriver", page)
        self.assertIn("root.driver.revokeGlobalShortcut(", page)
        self.assertIn("root.driver.revokeInputCapturePermission(", page)
        self.assertNotIn("NexusStyle", page)


if __name__ == "__main__":
    unittest.main()
