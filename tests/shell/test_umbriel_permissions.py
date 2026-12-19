import json
import shutil
import subprocess
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
SHELL = REPO_ROOT / "shell"


def read(path: str) -> str:
    return (SHELL / path).read_text(encoding="utf-8")


def run_node(files, script):
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node is unavailable")
    source = []
    for path in files:
        text = Path(path).read_text(encoding="utf-8")
        source.append("\n".join(line for line in text.splitlines() if not line.strip().startswith(".pragma")))
    source.append(script)
    result = subprocess.run([node, "-e", "\n".join(source)], capture_output=True, text=True, check=True)
    return json.loads(result.stdout)


class TestUmbrielPermissionModel(unittest.TestCase):
    def test_global_shortcut_payload_normalization(self):
        result = run_node(
            [SHELL / "plugins" / "umbriel" / "UmbrielPermissionsModel.js"],
            """
const apps = parseGlobalShortcuts([
    {
        application: "org.example.App",
        live: true,
        shortcuts: [
            {id: "first", description: "Toggle", trigger: "Super+Shift+O", candidate: "Super+Shift+O", source: "stored", conflict: "none", session: 7, pending: false},
            {id: "second", description: "", trigger: null, session: null, pending: true}
        ]
    },
    null,
    {application: "", live: false, shortcuts: "invalid"}
]);
console.log(JSON.stringify({
    count: apps.length,
    first: apps[0],
    emptyApp: apps[1],
    malformed: parseGlobalShortcuts({})
}));
""",
        )
        self.assertEqual(result["count"], 2)
        app = result["first"]
        self.assertEqual(app["application"], "org.example.App")
        self.assertTrue(app["live"])
        self.assertEqual(len(app["shortcuts"]), 2)
        self.assertEqual(app["shortcuts"][0]["trigger"], "Super+Shift+O")
        self.assertEqual(app["shortcuts"][0]["session"], 7)
        self.assertIsNone(app["shortcuts"][1]["trigger"])
        self.assertTrue(app["shortcuts"][1]["pending"])
        self.assertEqual(app["shortcuts"][1]["description"], "")
        self.assertEqual(result["emptyApp"]["application"], "")
        self.assertEqual(result["emptyApp"]["shortcuts"], [])
        self.assertEqual(result["malformed"], [])

    def test_input_capture_payload_normalization(self):
        result = run_node(
            [SHELL / "plugins" / "umbriel" / "UmbrielPermissionsModel.js"],
            """
const permissions = parseInputCapturePermissions([
    {id: "grant-1", application: "org.example.App", capabilities: 3, persist_mode: 2},
    {id: "grant-2", application: "", capabilities: 1, persistMode: 1},
    {id: "", application: "ignored", capabilities: 2, persist_mode: 2},
    null
]);
console.log(JSON.stringify({
    permissions,
    keyboardOnly: inputCaptureCapabilityKeys(1),
    pointerOnly: inputCaptureCapabilityKeys(2),
    both: inputCaptureCapabilityKeys(3),
    none: inputCaptureCapabilityKeys(0),
    appMode: inputCapturePersistModeKey(1),
    rememberedMode: inputCapturePersistModeKey(2),
    unknownMode: inputCapturePersistModeKey(9),
    malformed: parseInputCapturePermissions("invalid")
}));
""",
        )
        permissions = result["permissions"]
        self.assertEqual(len(permissions), 2)
        self.assertEqual(permissions[0]["id"], "grant-1")
        self.assertEqual(permissions[0]["capabilities"], 3)
        self.assertEqual(permissions[0]["persistMode"], 2)
        self.assertEqual(permissions[1]["persistMode"], 1)
        self.assertEqual(result["keyboardOnly"], ["keyboard"])
        self.assertEqual(result["pointerOnly"], ["pointer"])
        self.assertEqual(result["both"], ["keyboard", "pointer"])
        self.assertEqual(result["none"], [])
        self.assertEqual(result["appMode"], "application")
        self.assertEqual(result["rememberedMode"], "remembered")
        self.assertEqual(result["unknownMode"], "unknown")
        self.assertEqual(result["malformed"], [])


class TestUmbrielPermissionsWiring(unittest.TestCase):
    def test_driver_queries_and_revokes_permissions_over_ipc(self):
        driver = read("plugins/umbriel/Driver.qml")
        for command in (
            "global-shortcuts",
            "global-shortcuts-revoke",
            "global-shortcuts-configure",
            "input-capture-permissions",
            "input-capture-revoke",
        ):
            self.assertIn(f'"{command}"', driver)
        self.assertIn("function finishUmbrielRequest(exitCode)", driver)
        self.assertIn("umbrielRequest.reply = reply", driver)
        self.assertIn("cb(exitCode, reply)", driver)
        self.assertIn("function refreshPermissions()", driver)
        self.assertIn("function revokeGlobalShortcut(application)", driver)
        self.assertIn("function openGlobalShortcutEditor()", driver)
        self.assertIn("function revokeInputCapturePermission(id)", driver)

    def test_compositor_driver_exposes_permission_state(self):
        driver = read("services/CompositorDriver.qml")
        for token in (
            "readonly property var globalShortcutApplications:",
            "readonly property bool globalShortcutsLoading:",
            "readonly property string globalShortcutsError:",
            "readonly property var inputCapturePermissions:",
            "readonly property bool inputCaptureLoading:",
            "readonly property string inputCaptureError:",
            "function refreshPermissions()",
            "function revokeGlobalShortcut(application)",
            "function openGlobalShortcutEditor()",
            "function revokeInputCapturePermission(id)",
        ):
            self.assertIn(token, driver)

    def test_settings_page_lists_and_revokes_permissions(self):
        page = read("plugins/umbriel/UmbrielSettingsPage.qml")
        for token in (
            'text: I18n.tr("Global shortcuts")',
            'text: I18n.tr("Input capture")',
            'label: I18n.tr("No global shortcut approvals")',
            'label: I18n.tr("No input capture grants")',
            "CompositorDriver.refreshPermissions()",
            "CompositorDriver.revokeGlobalShortcut(modelData.application)",
            "CompositorDriver.openGlobalShortcutEditor()",
            "CompositorDriver.revokeInputCapturePermission(modelData.id)",
            "root.globalShortcutSubtext(modelData)",
            "root.inputCaptureSubtext(modelData)",
        ):
            self.assertIn(token, page)


if __name__ == "__main__":
    unittest.main()
