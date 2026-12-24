import json
import shutil
import subprocess
import unittest
from pathlib import Path

from tests.utils import SHELL_DIR

POLICY_PATH = SHELL_DIR / "commons" / "SidebarPolicy.js"
WIDGET_STATE = SHELL_DIR / "services" / "WidgetState.qml"
HOST_WINDOW = SHELL_DIR / "plugins" / "sidebars" / "SidebarHostWindow.qml"

POLICY_EXPORTS = (
    "ROLE_ORDER, ROLES, EXTENSIONS, EXTENSION_ORDER, setExtensionRoles, extensionIds, "
    "normalizeSide, roleIds, roles, role, resolveRole, targetView, normalizeTarget, "
    "views, viewIds, view, configViews, configViewIds, configTargetEntries, configTargets, "
    "subviewIds, defaultView, normalizeView, initialState, restoredPositions, "
    "resolveOpenState, resolveSidebarStates, edgeOpen, positionsShareEdge, "
    "targetOpen, targetOpenState, openOnScreen, openRequest"
)


def _strip_js(text):
    return "\n".join(
        line for line in text.splitlines()
        if not line.strip().startswith(".pragma") and not line.strip().startswith(".import ")
    )


class SidebarExtensionRoleTest(unittest.TestCase):
    def setUp(self):
        self.node = shutil.which("node")
        if not self.node:
            self.skipTest("node required")

    def _node(self, body):
        policy = _strip_js(POLICY_PATH.read_text(encoding="utf-8"))
        script = (
            "const SidebarPolicy = (() => {\n%s\nreturn { %s };\n})();\n" % (policy, POLICY_EXPORTS)
            + body
        )
        result = subprocess.run([self.node, "-"], input=script, capture_output=True, text=True)
        if result.returncode != 0:
            self.fail(result.stderr)
        return json.loads(result.stdout.strip().splitlines()[-1])

    PANELS = """
SidebarPolicy.setExtensionRoles([
  { id: "io.github.notes.panel", pluginId: "io.github.notes", label: "Notes",
    icon: "notes", side: "right", aliases: ["notes", "notebook"], width: 600 },
  { id: "io.github.tools.rail", pluginId: "io.github.tools", label: "Rail",
    icon: "handyman", side: "left", aliases: [], width: 300 },
  { id: "dashboard", pluginId: "bad", label: "Bad", icon: "x", side: "left", aliases: [] },
  { id: "no.side", pluginId: "bad", label: "Bad", icon: "x", side: "up", aliases: [] }
]);
"""

    def test_extension_roles_join_the_policy_surface(self):
        out = self._node(self.PANELS + """
console.log(JSON.stringify({
  roleIds: SidebarPolicy.roleIds(),
  roleIdsAgain: SidebarPolicy.roleIds(),
  extensionIds: SidebarPolicy.extensionIds(),
  byId: SidebarPolicy.role("io.github.notes.panel").id,
  byAlias: SidebarPolicy.role("notes").id,
  resolve: SidebarPolicy.resolveRole("notebook").id,
  normalized: [SidebarPolicy.normalizeTarget("notes"), SidebarPolicy.normalizeTarget("io.github.notes.panel")],
  entry: (() => {
    const entry = SidebarPolicy.role("io.github.notes.panel");
    return {
      side: entry.defaultSide,
      width: entry.width,
      label: entry.label,
      closeCancelsDrag: entry.closeCancelsDrag,
      views: entry.views,
      defaultView: entry.defaultView,
      positionKey: entry.positionKey
    };
  })(),
  configViews: SidebarPolicy.configViews("io.github.notes.panel"),
  configTargets: SidebarPolicy.configTargets(),
  subviews: SidebarPolicy.subviewIds("io.github.notes.panel"),
  normalizeView: SidebarPolicy.normalizeView("io.github.notes.panel", "weather"),
  openOnScreen: SidebarPolicy.openOnScreen("notes", "weather"),
  initialState: SidebarPolicy.initialState(),
  droppedViews: SidebarPolicy.views("io.github.notes.panel")
}));
""")
        self.assertEqual(out["roleIds"], ["dashboard", "quicksettings", "io.github.notes.panel", "io.github.tools.rail"])
        self.assertEqual(out["extensionIds"], ["io.github.notes.panel", "io.github.tools.rail"])
        self.assertEqual(out["byId"], "io.github.notes.panel")
        self.assertEqual(out["byAlias"], "io.github.notes.panel")
        self.assertEqual(out["resolve"], "io.github.notes.panel")
        self.assertEqual(out["normalized"], ["io.github.notes.panel", "io.github.notes.panel"])
        self.assertEqual(out["entry"]["side"], "right")
        self.assertEqual(out["entry"]["width"], 600)
        self.assertEqual(out["entry"]["views"], [])
        self.assertEqual(out["entry"]["defaultView"], "")
        self.assertEqual(out["entry"]["positionKey"], "panel:io.github.notes.panel")
        self.assertEqual(out["entry"]["closeCancelsDrag"], False)
        self.assertEqual(out["configViews"], [])
        self.assertEqual(out["subviews"], [])
        self.assertEqual(out["normalizeView"], "")
        self.assertIsNone(out["openOnScreen"])
        self.assertNotIn("io.github.notes.panel", out["configTargets"])
        self.assertTrue(all(not entry.startswith("io.github.") for entry in out["configTargets"]))
        self.assertEqual(sorted(out["initialState"].keys()),
                         ["dashboard", "io.github.notes.panel", "io.github.tools.rail", "quicksettings"])
        self.assertEqual(out["droppedViews"], [])

    def test_extension_roles_participate_in_edge_arbitration(self):
        out = self._node(self.PANELS + """
const states = SidebarPolicy.resolveSidebarStates(
  { "dashboard": true, "io.github.tools.rail": true }, "",
  { "dashboard": "left", "quickSettings": "right" });
console.log(JSON.stringify({
  states,
  sharedEdge: SidebarPolicy.positionsShareEdge({ "dashboard": "left", "quickSettings": "right" }),
  leftEdgeOpen: SidebarPolicy.edgeOpen("left", states, { "dashboard": "left", "quickSettings": "right" }),
  rightEdgeOpen: SidebarPolicy.edgeOpen("right", states, { "dashboard": "left", "quickSettings": "right" }),
  targetOpen: SidebarPolicy.targetOpenState("io.github.tools.rail", states, {}),
  preferredKeepsRail: SidebarPolicy.resolveSidebarStates(
    { "dashboard": true, "io.github.tools.rail": true }, "io.github.tools.rail",
    { "dashboard": "left", "quickSettings": "right" })
}));
""")
        self.assertEqual(out["states"]["dashboard"], True)
        self.assertEqual(out["states"]["io.github.tools.rail"], False)
        self.assertTrue(out["sharedEdge"])
        self.assertTrue(out["leftEdgeOpen"])
        self.assertFalse(out["rightEdgeOpen"])
        self.assertFalse(out["targetOpen"])
        self.assertEqual(out["preferredKeepsRail"]["io.github.tools.rail"], True)
        self.assertEqual(out["preferredKeepsRail"]["dashboard"], False)

    def test_extension_roles_drop_on_rescan(self):
        out = self._node(self.PANELS + """
const before = SidebarPolicy.roleIds();
SidebarPolicy.setExtensionRoles([]);
console.log(JSON.stringify({
  before,
  after: SidebarPolicy.roleIds(),
  extensionIds: SidebarPolicy.extensionIds(),
  role: SidebarPolicy.role("io.github.notes.panel"),
  normalize: SidebarPolicy.normalizeTarget("notes")
}));
""")
        self.assertEqual(len(out["before"]), 4)
        self.assertEqual(out["after"], ["dashboard", "quicksettings"])
        self.assertEqual(out["extensionIds"], [])
        self.assertIsNone(out["role"])
        self.assertEqual(out["normalize"], "")

    def test_extension_state_map_grows_and_shrinks_with_policy(self):
        widget_state = WIDGET_STATE.read_text(encoding="utf-8")
        self.assertIn("function refreshExtensionRoles(rows)", widget_state)
        self.assertIn("SidebarPolicy.setExtensionRoles(rows);", widget_state)
        host = HOST_WINDOW.read_text(encoding="utf-8")
        self.assertIn("readonly property var extensionPanels:", host)
        self.assertIn("readonly property var extensionPanels:", host)
        self.assertIn("model: root.extensionPanels", host)
        self.assertIn("StateProjection.isEnabledUnit(row.unitId)", host)
        self.assertIn("WidgetState.refreshExtensionRoles(PluginRegistry.sidebarPanels);", host)
        self.assertIn("root.overviewMaskItem(11)", host)
        panel = (SHELL_DIR / "scripts" / "dev" / "probe-thirdparty"
                 / "probe.sidebar" / "Panel.qml").read_text(encoding="utf-8")
        self.assertIn("blurBackgroundItems", panel)


if __name__ == "__main__":
    unittest.main()
