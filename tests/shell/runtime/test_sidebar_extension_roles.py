import json
import shutil
import subprocess
import unittest
from pathlib import Path

from tests.utils import SHELL_DIR

POLICY_PATH = SHELL_DIR / "commons" / "lib" / "SidebarPolicy.js"
WIDGET_STATE = SHELL_DIR / "services" / "WidgetState.qml"
HOST_WINDOW = SHELL_DIR / "plugins" / "sidebars" / "SidebarHostWindow.qml"

POLICY_EXPORTS = (
    "ROLE_ORDER, ROLES, EXTENSIONS, EXTENSION_ORDER, setExtensionRoles, extensionIds, "
    "normalizeSide, roleIds, roles, role, resolveRole, targetView, normalizeTarget, "
    "views, viewIds, view, configViews, configViewIds, configTargetEntries, configTargets, "
    "subviewIds, defaultView, normalizeView, initialState, restoredPositions, "
    "resolveOpenState, resolveSidebarStates, edgeOpen, positionsShareEdge, "
    "targetOpen, targetOpenState, openOnScreen, openRequest, visibleExtensionRows, roleSide, "
    "edgePeerPresented"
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
    icon: "notes", side: "right", aliases: ["notes", "notebook"], width: 600,
    entryUrl: "file:///notes.qml", unitId: "io.github.notes" },
  { id: "io.github.tools.rail", pluginId: "io.github.tools", label: "Rail",
    icon: "handyman", side: "left", aliases: [], width: 300,
    entryUrl: "file:///rail.qml", unitId: "io.github.tools" },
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
  openOnScreenViewless: SidebarPolicy.openOnScreen("io.github.notes.panel", ""),
  openRequest: SidebarPolicy.openRequest("notes", "weather"),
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
        self.assertEqual(out["openOnScreen"], {"role": "io.github.notes.panel", "view": ""})
        self.assertEqual(out["openOnScreenViewless"], {"role": "io.github.notes.panel", "view": ""})
        self.assertEqual(out["openRequest"], {"role": "io.github.notes.panel", "view": ""})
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
  firstPartySharedEdge: SidebarPolicy.positionsShareEdge({ "dashboard": "left", "quickSettings": "left" }),
  roleSides: {
    dashboard: SidebarPolicy.roleSide("dashboard", { "dashboard": "left", "quickSettings": "right" }),
    rail: SidebarPolicy.roleSide("io.github.tools.rail", { "dashboard": "left", "quickSettings": "right" }),
    notes: SidebarPolicy.roleSide("notes", { "dashboard": "left", "quickSettings": "right" })
  },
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
        self.assertFalse(out["sharedEdge"])
        self.assertTrue(out["firstPartySharedEdge"])
        self.assertEqual(out["roleSides"], {"dashboard": "left", "rail": "left", "notes": "right"})
        self.assertTrue(out["leftEdgeOpen"])
        self.assertFalse(out["rightEdgeOpen"])
        self.assertFalse(out["targetOpen"])
        self.assertEqual(out["preferredKeepsRail"]["io.github.tools.rail"], True)
        self.assertEqual(out["preferredKeepsRail"]["dashboard"], False)

    def test_same_edge_presentation_blocks_only_peers(self):
        out = self._node(self.PANELS + """
const positions = { "dashboard": "left", "quickSettings": "right" };
const sameSide = { "dashboard": "left", "quickSettings": "left" };
console.log(JSON.stringify({
  splitBoth: [
    SidebarPolicy.edgePeerPresented("dashboard", { dashboard: true, quicksettings: true }, positions),
    SidebarPolicy.edgePeerPresented("quicksettings", { dashboard: true, quicksettings: true }, positions)
  ],
  splitSingle: [
    SidebarPolicy.edgePeerPresented("dashboard", { dashboard: true }, positions),
    SidebarPolicy.edgePeerPresented("quicksettings", { dashboard: true }, positions)
  ],
  sharedBoth: [
    SidebarPolicy.edgePeerPresented("dashboard", { dashboard: true, quicksettings: true }, sameSide),
    SidebarPolicy.edgePeerPresented("quicksettings", { dashboard: true, quicksettings: true }, sameSide)
  ],
  extensionPeer: [
    SidebarPolicy.edgePeerPresented("dashboard", { dashboard: true, "io.github.tools.rail": true }, positions),
    SidebarPolicy.edgePeerPresented("io.github.tools.rail", { dashboard: true, "io.github.tools.rail": true }, positions),
    SidebarPolicy.edgePeerPresented("quicksettings", { "io.github.notes.panel": true }, positions)
  ],
  closedPeer: SidebarPolicy.edgePeerPresented("dashboard", { "io.github.tools.rail": false }, positions),
  unknown: SidebarPolicy.edgePeerPresented("missing", { dashboard: true }, positions)
}));
""")
        self.assertEqual(out["splitBoth"], [False, False])
        self.assertEqual(out["splitSingle"], [False, False])
        self.assertEqual(out["sharedBoth"], [True, True])
        self.assertEqual(out["extensionPeer"], [True, True, True])
        self.assertFalse(out["closedPeer"])
        self.assertFalse(out["unknown"])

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

    def test_extension_ids_are_case_folded_and_viewless(self):
        out = self._node("""
SidebarPolicy.setExtensionRoles([
  { id: "Probe.Upper", pluginId: "probe.ext", label: "Upper", side: "left",
    aliases: ["Upper-Alias"], width: 480, entryUrl: "file:///upper.qml", unitId: "probe.ext" }
]);
console.log(JSON.stringify({
  extensionIds: SidebarPolicy.extensionIds(),
  roleIds: SidebarPolicy.roleIds(),
  roleById: SidebarPolicy.role("Probe.Upper").id,
  roleByAlias: SidebarPolicy.role("UPPER-ALIAS").id,
  normalize: ["Probe.Upper", "PROBE.UPPER", "Upper-Alias", "probe.upper"].map(SidebarPolicy.normalizeTarget),
  openOnScreen: SidebarPolicy.openOnScreen("Probe.Upper", ""),
  openOnScreenWithView: SidebarPolicy.openOnScreen("Probe.Upper", "weather"),
  openRequest: SidebarPolicy.openRequest("Probe.Upper", "weather"),
  targetOpen: SidebarPolicy.targetOpenState("Probe.Upper", { "probe.upper": true }, {}),
  targetClosed: SidebarPolicy.targetOpenState("probe.upper", { "probe.upper": false }, {}),
  stateKeys: Object.keys(SidebarPolicy.initialState()).sort(),
  entry: (() => {
    const entry = SidebarPolicy.role("Probe.Upper");
    return [entry.id, entry.positionKey, entry.sideKey, entry.defaultSide, entry.extension === true];
  })(),
  configTargets: SidebarPolicy.configTargets().filter(id => id.indexOf("probe.") === 0)
}));
""")
        self.assertEqual(out["extensionIds"], ["probe.upper"])
        self.assertEqual(out["roleIds"], ["dashboard", "quicksettings", "probe.upper"])
        self.assertEqual(out["roleById"], "probe.upper")
        self.assertEqual(out["roleByAlias"], "probe.upper")
        self.assertEqual(out["normalize"], ["probe.upper", "probe.upper", "probe.upper", "probe.upper"])
        self.assertEqual(out["openOnScreen"], {"role": "probe.upper", "view": ""})
        self.assertEqual(out["openOnScreenWithView"], {"role": "probe.upper", "view": ""})
        self.assertEqual(out["openRequest"], {"role": "probe.upper", "view": ""})
        self.assertTrue(out["targetOpen"])
        self.assertFalse(out["targetClosed"])
        self.assertEqual(out["stateKeys"], ["dashboard", "probe.upper", "quicksettings"])
        self.assertEqual(out["entry"], ["probe.upper", "panel:probe.upper", "panel:probe.upper", "left", True])
        self.assertEqual(out["configTargets"], [])

    def test_visible_extension_rows_gate_policy_registration(self):
        out = self._node("""
const rows = [
  { id: "io.github.notes.panel", pluginId: "io.github.notes", label: "Notes", side: "right",
    aliases: ["notes"], entryUrl: "file:///notes.qml", unitId: "io.github.notes" },
  { id: "io.github.tools.rail", pluginId: "io.github.tools", label: "Rail", side: "left",
    aliases: ["rail"], entryUrl: "file:///rail.qml", unitId: "io.github.tools" },
  { id: "io.github.noentry", pluginId: "io.github.noentry", label: "NoEntry", side: "left",
    aliases: [], entryUrl: "", unitId: "io.github.noentry" }
];
const enabled = { "io.github.notes": true, "io.github.tools": false, "io.github.noentry": true };
const deps = { "io.github.notes": true, "io.github.tools": true, "io.github.noentry": true };
const visibleNow = () => SidebarPolicy.visibleExtensionRows(
  rows, unitId => enabled[unitId] === true, unitId => deps[unitId] === true);
SidebarPolicy.setExtensionRoles(visibleNow());
const pass1 = { ids: SidebarPolicy.extensionIds(), rail: SidebarPolicy.normalizeTarget("rail") };
enabled["io.github.tools"] = true;
SidebarPolicy.setExtensionRoles(visibleNow());
const pass2 = { ids: SidebarPolicy.extensionIds(), rail: SidebarPolicy.normalizeTarget("rail") };
deps["io.github.tools"] = false;
SidebarPolicy.setExtensionRoles(visibleNow());
const pass3 = { ids: SidebarPolicy.extensionIds(), rail: SidebarPolicy.role("rail") };
enabled["io.github.notes"] = false;
SidebarPolicy.setExtensionRoles(visibleNow());
const pass4 = { ids: SidebarPolicy.extensionIds(), notes: SidebarPolicy.normalizeTarget("notes") };
console.log(JSON.stringify({
  pass1, pass2, pass3, pass4,
  allFiltered: visibleNow().map(row => row.id),
  missingEntry: SidebarPolicy.visibleExtensionRows(rows, () => true, () => true).map(row => row.id)
}));
""")
        self.assertEqual(out["pass1"], {"ids": ["io.github.notes.panel"], "rail": ""})
        self.assertEqual(out["pass2"], {
            "ids": ["io.github.notes.panel", "io.github.tools.rail"],
            "rail": "io.github.tools.rail"
        })
        self.assertEqual(out["pass3"], {"ids": ["io.github.notes.panel"], "rail": None})
        self.assertEqual(out["pass4"], {"ids": [], "notes": ""})
        self.assertEqual(out["allFiltered"], [])
        self.assertEqual(out["missingEntry"], ["io.github.notes.panel", "io.github.tools.rail"])

    def test_extension_state_map_grows_and_shrinks_with_policy(self):
        widget_state = WIDGET_STATE.read_text(encoding="utf-8")
        self.assertIn("function refreshExtensionRoles(rows)", widget_state)
        self.assertIn("SidebarPolicy.setExtensionRoles(rows);", widget_state)
        host = HOST_WINDOW.read_text(encoding="utf-8")
        for token in (
            "readonly property var extensionPanels:",
            "model: root.extensionPanels",
            "SidebarPolicy.visibleExtensionRows(",
            "SidebarPolicy.edgePeerPresented(role, presented, PersonalizationConfig.sidebarPositions)",
            "StateProjection.isEnabledUnit(unitId)",
            "PluginRegistry.dependenciesReady(unitId)",
            "SidebarPolicy.setExtensionRoles(rows);",
            "WidgetState.refreshExtensionRoles(rows);",
            "ActionGateway.refreshSidebarRoles(rows);",
            "root.syncExtensionRoles();",
            "function onUnitsChanged()",
            "function onPluginsChanged()",
            "root.overviewMaskItem(11)",
        ):
            self.assertIn(token, host)
        self.assertNotIn("SidebarPolicy.setExtensionRoles(PluginRegistry.sidebarPanels", host)
        self.assertNotIn("_extensionRevision", host)
        gateway = (SHELL_DIR / "services" / "ActionGateway.qml").read_text(encoding="utf-8")
        self.assertIn("function refreshSidebarRoles(rows)", gateway)
        self.assertIn("SidebarPolicy.setExtensionRoles(rows);", gateway)
        wallpaper = (SHELL_DIR / "plugins" / "wallpaper" / "WallpaperSceneService.qml").read_text(encoding="utf-8")
        self.assertIn("function syncSidebarExtensionRoles()", wallpaper)
        self.assertIn("SidebarPolicy.visibleExtensionRows(", wallpaper)
        self.assertIn("StateProjection.isEnabledUnit(unitId)", wallpaper)
        self.assertIn("PluginRegistry.dependenciesReady(unitId)", wallpaper)
        self.assertNotIn("setExtensionRoles(PluginRegistry.sidebarPanels", wallpaper)
        writers = []
        for path in sorted(SHELL_DIR.rglob("*")):
            if path.suffix not in (".qml", ".js") or "references" in path.parts:
                continue
            content = path.read_text(encoding="utf-8")
            if "SidebarPolicy.setExtensionRoles(" in content:
                writers.append(path.relative_to(SHELL_DIR).as_posix())
            self.assertNotIn("SidebarPolicy.setExtensionRoles(PluginRegistry.sidebarPanels", content)
        self.assertEqual(writers, [
            "plugins/sidebars/SidebarHostWindow.qml",
            "plugins/wallpaper/WallpaperSceneService.qml",
            "services/ActionGateway.qml",
            "services/WidgetState.qml",
        ])
        panel = (SHELL_DIR / "scripts" / "dev" / "probe-thirdparty"
                 / "probe.sidebar" / "Panel.qml").read_text(encoding="utf-8")
        self.assertIn("blurBackgroundItems", panel)


if __name__ == "__main__":
    unittest.main()
