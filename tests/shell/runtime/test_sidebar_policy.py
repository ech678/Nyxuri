import json
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from tests.utils import SHELL_DIR

POLICY_PATH = SHELL_DIR / "commons" / "lib" / "SidebarPolicy.js"
LANGUAGES_JS = SHELL_DIR / "commons" / "i18n" / "Languages.js"
SCHEMA_DEFS = SHELL_DIR / "services" / "config" / "SchemaDefs.js"
CONFIG_SCHEMA = SHELL_DIR / "services" / "config" / "ConfigSchema.js"
OPTIONS_PATH = SHELL_DIR / "services" / "personalization" / "PersonalizationOptions.js"
WIDGET_STATE = SHELL_DIR / "services" / "WidgetState.qml"
QML_RUNNER = Path("/usr/lib/qt6/bin/qml")
POLICY_EXPORTS = (
    "ROLE_ORDER, ROLES, normalizeSide, roleIds, defaultRole, roles, role, resolveRole, "
    "targetView, normalizeTarget, views, viewIds, view, configViews, configViewIds, "
    "viewInhibitsPopup, viewPrimaryOnly, popupInhibited, configTargetEntries, configTargets, "
    "subviewIds, defaultView, normalizeView, initialState, "
    "restoredPositions, resolveOpenState, resolveSidebarStates, edgeOpen, positionsShareEdge, "
    "targetOpen, targetOpenState, openOnScreen, openRequest"
)


def _strip_js(text):
    return "\n".join(
        line for line in text.splitlines()
        if not line.strip().startswith(".pragma") and not line.strip().startswith(".import ")
    )


class SidebarPolicyBehaviorTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.node = shutil.which("node")

    def _node(self, body, modules=None):
        if not self.node:
            self.skipTest("node required for sidebar policy tests")
        specs = modules if modules is not None else [("SidebarPolicy", POLICY_PATH, POLICY_EXPORTS)]
        chunks = []
        for name, path, exports in specs:
            chunks.append(
                "const %s = (() => {\n%s\nreturn { %s };\n})();"
                % (name, _strip_js(Path(path).read_text(encoding="utf-8")), exports)
            )
        chunks.append(body)
        script = "\n".join(chunks)
        result = subprocess.run([self.node, "-"], input=script, capture_output=True, text=True)
        if result.returncode != 0:
            self.fail("node exited %d: %s" % (result.returncode, result.stderr))
        return json.loads(result.stdout.strip().splitlines()[-1])

    def test_role_table_and_view_catalog(self):
        out = self._node("""
const dash = SidebarPolicy.role("dashboard");
const qs = SidebarPolicy.role("quicksettings");
console.log(JSON.stringify({
  order: SidebarPolicy.roleIds(),
  ids: SidebarPolicy.roles().map(entry => entry.id),
  defaultRole: SidebarPolicy.defaultRole(),
  missing: SidebarPolicy.role("missing"),
  aliases: { dashboard: dash.aliases, quicksettings: qs.aliases },
  host: {
    dashboard: [dash.component, dash.closeCancelsDrag],
    quicksettings: [qs.component, qs.closeCancelsDrag]
  },
  defaults: { dashboard: dash.defaultView, quicksettings: qs.defaultView },
  positions: {
    dashboard: [dash.positionKey, dash.sideKey, dash.defaultSide],
    quicksettings: [qs.positionKey, qs.sideKey, qs.defaultSide]
  },
  dashboardViews: SidebarPolicy.views("dashboard").map(view => [view.id, view.icon, view.label, view.aliases, view.inhibitsPopup === true, view.primaryOnly === true]),
  quicksettingsViews: SidebarPolicy.views("quicksettings").map(view => [view.id, view.subview === true]),
  subviews: SidebarPolicy.subviewIds("quicksettings"),
  dashboardSubviews: SidebarPolicy.subviewIds("dashboard"),
  configViews: {
    dashboard: SidebarPolicy.configViews("dashboard").map(view => [view.id, view.view, view.label]),
    quicksettings: SidebarPolicy.configViews("quicksettings").map(view => [view.id, view.view, view.label])
  },
  configTargets: SidebarPolicy.configTargets(),
  configTargetEntries: SidebarPolicy.configTargetEntries().map(entry => [entry.id, entry.role, entry.view, entry.label])
}));
""")
        self.assertEqual(out["order"], ["dashboard", "quicksettings"])
        self.assertEqual(out["ids"], ["dashboard", "quicksettings"])
        self.assertEqual(out["defaultRole"], "dashboard")
        self.assertIsNone(out["missing"])
        self.assertEqual(out["aliases"]["dashboard"], ["dashboard", "left", "weather"])
        self.assertEqual(out["aliases"]["quicksettings"], ["quicksettings", "right", "controlcenter"])
        self.assertEqual(out["host"], {
            "dashboard": ["dashboard", True],
            "quicksettings": ["quicksettings", False]
        })
        self.assertEqual(out["defaults"], {"dashboard": "info", "quicksettings": "settings"})
        self.assertEqual(out["positions"], {
            "dashboard": ["dashboard", "dashboardSide", "left"],
            "quicksettings": ["quickSettings", "quickSettingsSide", "right"]
        })
        self.assertEqual(
            [view[0] for view in out["dashboardViews"]],
            ["info", "tools", "weather"]
        )
        self.assertEqual(out["dashboardViews"][0][1:], ["notifications", "Notifications", ["info", "notifications", "drawer", "settings"], True, False])
        self.assertEqual(out["dashboardViews"][1][1:], ["widgets", "Tools", ["tools", "calendar", "todo", "timer"], False, True])
        self.assertEqual(out["dashboardViews"][2][1:], ["cloud", "Weather", ["weather"], False, True])
        self.assertEqual(
            [view[0] for view in out["quicksettingsViews"]],
            ["settings", "network", "bluetooth", "audio", "microphone", "idle", "night"]
        )
        self.assertEqual(out["quicksettingsViews"][0][1], False)
        self.assertTrue(all(view[1] for view in out["quicksettingsViews"][1:]))
        self.assertEqual(out["subviews"], ["network", "bluetooth", "audio", "microphone", "idle", "night"])
        self.assertEqual(out["dashboardSubviews"], [])
        self.assertEqual(
            out["configViews"]["dashboard"],
            [
                ["info", "info", "Dashboard · Notifications"],
                ["drawer", "info", "Dashboard · Drawer"],
                ["tools", "tools", "Dashboard · Tools"],
                ["weather", "weather", "Dashboard · Weather"]
            ]
        )
        self.assertEqual(
            [view[0] for view in out["configViews"]["quicksettings"]],
            ["settings", "network", "bluetooth", "audio", "microphone", "idle", "night"]
        )
        self.assertEqual(
            out["configTargets"],
            [
                "dashboard:info", "dashboard:drawer", "dashboard:tools", "dashboard:weather",
                "quicksettings:settings", "quicksettings:network", "quicksettings:bluetooth",
                "quicksettings:audio", "quicksettings:microphone", "quicksettings:idle",
                "quicksettings:night"
            ]
        )
        self.assertEqual(out["configTargetEntries"][1], ["dashboard:drawer", "dashboard", "info", "Dashboard · Drawer"])

    def test_popup_inhibition_and_primary_view_metadata(self):
        out = self._node("""
console.log(JSON.stringify({
  flags: {
    info: SidebarPolicy.viewInhibitsPopup("dashboard", "info"),
    infoAlias: SidebarPolicy.viewInhibitsPopup("dashboard", "drawer"),
    weather: SidebarPolicy.viewInhibitsPopup("dashboard", "weather"),
    qsSettings: SidebarPolicy.viewInhibitsPopup("quicksettings", "settings"),
    qsNetwork: SidebarPolicy.viewInhibitsPopup("quicksettings", "network"),
    unknownRole: SidebarPolicy.viewInhibitsPopup("missing", "info"),
    unknownView: SidebarPolicy.viewInhibitsPopup("dashboard", "missing")
  },
  primary: {
    info: SidebarPolicy.viewPrimaryOnly("dashboard", "info"),
    weather: SidebarPolicy.viewPrimaryOnly("dashboard", "weather"),
    qsSettings: SidebarPolicy.viewPrimaryOnly("quicksettings", "settings")
  },
  popup: {
    empty: SidebarPolicy.popupInhibited({}, {}),
    nullInput: SidebarPolicy.popupInhibited(null, null),
    closedInfo: SidebarPolicy.popupInhibited({ dashboard: { open: false, view: "info" } }),
    weather: SidebarPolicy.popupInhibited({ dashboard: { open: true, view: "weather" } }),
    info: SidebarPolicy.popupInhibited({ dashboard: { open: true, view: "info" } }),
    infoAlias: SidebarPolicy.popupInhibited({ dashboard: true }, { dashboard: "drawer" }),
    booleanStates: SidebarPolicy.popupInhibited({ dashboard: true }, { dashboard: "info" }),
    qsOnly: SidebarPolicy.popupInhibited({ quicksettings: { open: true, view: "network" } }),
    qsInfoAlias: SidebarPolicy.popupInhibited({ quicksettings: true }, { quicksettings: "info" })
  }
}));
""")
        self.assertEqual(out["flags"], {
            "info": True,
            "infoAlias": True,
            "weather": False,
            "qsSettings": False,
            "qsNetwork": False,
            "unknownRole": False,
            "unknownView": False
        })
        self.assertEqual(out["primary"], {"info": False, "weather": True, "qsSettings": False})
        self.assertEqual(out["popup"], {
            "empty": False,
            "nullInput": False,
            "closedInfo": False,
            "weather": False,
            "info": True,
            "infoAlias": True,
            "booleanStates": True,
            "qsOnly": False,
            "qsInfoAlias": False
        })

    def test_target_and_view_alias_matrix(self):
        out = self._node("""
const targets = {
  dashboard: "dashboard",
  left: "dashboard",
  weather: "dashboard",
  drawer: "dashboard",
  " drawer ": "dashboard",
  quicksettings: "quicksettings",
  "QuickSettings": "quicksettings",
  right: "quicksettings",
  controlcenter: "quicksettings",
  controlCenter: "quicksettings",
  unknown: "",
  "": ""
};
const normalizedTargets = {};
for (const key of Object.keys(targets))
  normalizedTargets[key] = [SidebarPolicy.normalizeTarget(key), targets[key]];
const viewsByRole = {
  dashboard: ["info", "drawer", "settings", "INFO", "weather", "unknown", ""],
  quicksettings: ["settings", "info", "network", "bluetooth", "audio", "microphone", "idle", "night", "weather", "unknown", ""],
  unknown: ["info", "settings"]
};
const normalizedViews = {};
for (const role of Object.keys(viewsByRole))
  normalizedViews[role] = viewsByRole[role].map(view => SidebarPolicy.normalizeView(role, view));
console.log(JSON.stringify({
  normalizedTargets,
  normalizedViews,
  implied: {
    weather: SidebarPolicy.targetView("weather"),
    drawer: SidebarPolicy.targetView("drawer"),
    dashboard: SidebarPolicy.targetView("dashboard"),
    quicksettings: SidebarPolicy.targetView("quicksettings"),
    unknown: SidebarPolicy.targetView("unknown")
  },
  aliasRoleViews: {
    left: SidebarPolicy.normalizeView("left", "drawer"),
    right: SidebarPolicy.normalizeView("right", "info")
  }
}));
""")
        for key, (actual, expected) in out["normalizedTargets"].items():
            self.assertEqual(actual, expected, key)
        self.assertEqual(
            out["normalizedViews"]["dashboard"],
            ["info", "info", "info", "info", "weather", "", ""]
        )
        self.assertEqual(
            out["normalizedViews"]["quicksettings"],
            ["settings", "settings", "network", "bluetooth", "audio", "microphone", "idle", "night", "", "", ""]
        )
        self.assertEqual(out["normalizedViews"]["unknown"], ["", ""])
        self.assertEqual(out["implied"], {
            "weather": "weather",
            "drawer": "info",
            "dashboard": "",
            "quicksettings": "",
            "unknown": ""
        })
        self.assertEqual(out["aliasRoleViews"], {"left": "info", "right": "settings"})

    def test_open_request_and_on_screen_resolution(self):
        out = self._node("""
const openRequests = [
  ["weather", ""],
  ["weather", "network"],
  ["dashboard", ""],
  ["dashboard", "drawer"],
  ["dashboard", "settings"],
  ["dashboard", "weather"],
  ["left", ""],
  ["quicksettings", ""],
  ["quicksettings", "info"],
  ["quicksettings", "network"],
  ["right", ""],
  ["controlcenter", ""],
  ["drawer", ""],
  ["dashboard", "bogus"],
  ["unknown", ""]
].map(pair => [pair, SidebarPolicy.openRequest(pair[0], pair[1])]);
const onScreen = [
  ["dashboard", ""],
  ["dashboard", "drawer"],
  ["dashboard", "settings"],
  ["dashboard", "weather"],
  ["left", "info"],
  ["weather", "weather"],
  ["quicksettings", "info"],
  ["right", "network"],
  ["controlcenter", "settings"],
  ["drawer", "drawer"],
  ["quicksettings", "drawer"],
  ["unknown", "info"]
].map(pair => [pair, SidebarPolicy.openOnScreen(pair[0], pair[1])]);
console.log(JSON.stringify({ openRequests, onScreen }));
""")
        requests = {tuple(key): value for key, value in out["openRequests"]}
        self.assertEqual(requests[("weather", "")], {"role": "dashboard", "view": "weather"})
        self.assertEqual(requests[("weather", "network")], {"role": "dashboard", "view": "weather"})
        self.assertEqual(requests[("dashboard", "")], {"role": "dashboard", "view": "info"})
        self.assertEqual(requests[("dashboard", "drawer")], {"role": "dashboard", "view": "info"})
        self.assertEqual(requests[("dashboard", "settings")], {"role": "dashboard", "view": "info"})
        self.assertEqual(requests[("dashboard", "weather")], {"role": "dashboard", "view": "weather"})
        self.assertEqual(requests[("left", "")], {"role": "dashboard", "view": "info"})
        self.assertEqual(requests[("quicksettings", "")], {"role": "quicksettings", "view": "settings"})
        self.assertEqual(requests[("quicksettings", "info")], {"role": "quicksettings", "view": "settings"})
        self.assertEqual(requests[("quicksettings", "network")], {"role": "quicksettings", "view": "network"})
        self.assertEqual(requests[("right", "")], {"role": "quicksettings", "view": "settings"})
        self.assertEqual(requests[("controlcenter", "")], {"role": "quicksettings", "view": "settings"})
        self.assertEqual(requests[("drawer", "")], {"role": "dashboard", "view": "info"})
        self.assertIsNone(requests[("dashboard", "bogus")])
        self.assertIsNone(requests[("unknown", "")])
        screens = {tuple(key): value for key, value in out["onScreen"]}
        self.assertIsNone(screens[("dashboard", "")])
        self.assertEqual(screens[("dashboard", "drawer")], {"role": "dashboard", "view": "info"})
        self.assertEqual(screens[("dashboard", "settings")], {"role": "dashboard", "view": "info"})
        self.assertEqual(screens[("dashboard", "weather")], {"role": "dashboard", "view": "weather"})
        self.assertEqual(screens[("left", "info")], {"role": "dashboard", "view": "info"})
        self.assertEqual(screens[("weather", "weather")], {"role": "dashboard", "view": "weather"})
        self.assertEqual(screens[("quicksettings", "info")], {"role": "quicksettings", "view": "settings"})
        self.assertEqual(screens[("right", "network")], {"role": "quicksettings", "view": "network"})
        self.assertEqual(screens[("controlcenter", "settings")], {"role": "quicksettings", "view": "settings"})
        self.assertEqual(screens[("drawer", "drawer")], {"role": "dashboard", "view": "info"})
        self.assertIsNone(screens[("quicksettings", "drawer")])
        self.assertIsNone(screens[("unknown", "info")])

    def test_positions_mutual_exclusion_and_edge_policy(self):
        out = self._node("""
const positions = {
  defaults: SidebarPolicy.restoredPositions(null),
  empty: SidebarPolicy.restoredPositions({}),
  valid: SidebarPolicy.restoredPositions({ dashboardSide: "right", quickSettingsSide: "left" }),
  invalid: SidebarPolicy.restoredPositions({ dashboardSide: "bad", quickSettingsSide: "left" }),
  compat: SidebarPolicy.restoredPositions({ dashboard: "right", quickSettings: "left" }),
  nested: SidebarPolicy.restoredPositions({ sidebar: { dashboardSide: "right", quickSettingsSide: "right" } }),
  nestedPositions: SidebarPolicy.restoredPositions({ sidebarPositions: { dashboard: "right", quickSettings: "left" } })
};
const legacyResolve = [
  SidebarPolicy.resolveOpenState(true, true, "dashboard", "left", "left"),
  SidebarPolicy.resolveOpenState(true, true, "quicksettings", "right", "right"),
  SidebarPolicy.resolveOpenState(true, true, "dashboard", "left", "right"),
  SidebarPolicy.resolveOpenState(true, false, "quicksettings", "left", "left"),
  SidebarPolicy.resolveOpenState(false, false, "quicksettings", "left", "left")
];
const genericResolve = [
  SidebarPolicy.resolveOpenState({ dashboard: true, quicksettings: true }, "quicksettings", { dashboard: "left", quickSettings: "left" }),
  SidebarPolicy.resolveOpenState({ dashboard: true, quicksettings: true }, "other", { dashboard: "left", quickSettings: "left" }),
  SidebarPolicy.resolveOpenState({ dashboard: true, quicksettings: true }, "dashboard", { dashboard: "left", quickSettings: "right" }),
  SidebarPolicy.resolveOpenState({ dashboard: { open: true, view: "info" }, quicksettings: { open: true, view: "settings" } }, "dashboard", { sidebar: { dashboardSide: "right", quickSettingsSide: "right" } })
];
const edges = [
  SidebarPolicy.edgeOpen("left", false, true, "right", "left"),
  SidebarPolicy.edgeOpen("right", false, true, "right", "left"),
  SidebarPolicy.edgeOpen("right", true, false, "right", "left"),
  SidebarPolicy.edgeOpen("left", true, false, "right", "left"),
  SidebarPolicy.edgeOpen("left", false, false, "left", "right"),
  SidebarPolicy.edgeOpen("left", { dashboard: false, quicksettings: true }, { dashboard: "right", quickSettings: "left" }),
  SidebarPolicy.edgeOpen("right", { dashboard: { open: true } }, { sidebar: { dashboardSide: "right", quickSettingsSide: "left" } })
];
const sharedEdges = [
  SidebarPolicy.positionsShareEdge({ dashboard: "left", quickSettings: "left" }),
  SidebarPolicy.positionsShareEdge({ dashboard: "left", quickSettings: "right" }),
  SidebarPolicy.positionsShareEdge({ dashboardSide: "right", quickSettingsSide: "right" }),
  SidebarPolicy.positionsShareEdge({ sidebar: { dashboardSide: "left", quickSettingsSide: "left" } }),
  SidebarPolicy.positionsShareEdge({})
];
console.log(JSON.stringify({ positions, legacyResolve, genericResolve, edges, sharedEdges }));
""")
        self.assertEqual(out["positions"]["defaults"], {"dashboard": "left", "quickSettings": "right"})
        self.assertEqual(out["positions"]["empty"], {"dashboard": "left", "quickSettings": "right"})
        self.assertEqual(out["positions"]["valid"], {"dashboard": "right", "quickSettings": "left"})
        self.assertEqual(out["positions"]["invalid"], {"dashboard": "left", "quickSettings": "left"})
        self.assertEqual(out["positions"]["compat"], {"dashboard": "right", "quickSettings": "left"})
        self.assertEqual(out["positions"]["nested"], {"dashboard": "right", "quickSettings": "right"})
        self.assertEqual(out["positions"]["nestedPositions"], {"dashboard": "right", "quickSettings": "left"})
        self.assertEqual(out["legacyResolve"], [
            {"dashboard": True, "quickSettings": False},
            {"dashboard": False, "quickSettings": True},
            {"dashboard": True, "quickSettings": True},
            {"dashboard": True, "quickSettings": False},
            {"dashboard": False, "quickSettings": False}
        ])
        self.assertEqual(out["genericResolve"], [
            {"dashboard": False, "quicksettings": True},
            {"dashboard": True, "quicksettings": False},
            {"dashboard": True, "quicksettings": True},
            {"dashboard": True, "quicksettings": False}
        ])
        self.assertEqual(out["edges"], [True, False, True, False, False, True, True])
        self.assertEqual(out["sharedEdges"], [True, False, True, True, False])

    def test_target_open_legacy_and_generic_matrix(self):
        out = self._node("""
const legacy = [
  SidebarPolicy.targetOpen("weather", false, false, "weather"),
  SidebarPolicy.targetOpen("weather", true, false, "weather"),
  SidebarPolicy.targetOpen("weather", true, false, "info"),
  SidebarPolicy.targetOpen("drawer", true, false, "info"),
  SidebarPolicy.targetOpen("drawer", true, false, "drawer"),
  SidebarPolicy.targetOpen("drawer", true, false, "weather"),
  SidebarPolicy.targetOpen("dashboard", true, false, "info"),
  SidebarPolicy.targetOpen("quicksettings", false, true, ""),
  SidebarPolicy.targetOpen("controlcenter", false, true, ""),
  SidebarPolicy.targetOpen("unknown", true, true, "weather")
];
const generic = [
  SidebarPolicy.targetOpen("weather", { dashboard: true, quicksettings: false }, { dashboard: "weather", quicksettings: "settings" }),
  SidebarPolicy.targetOpen("weather", { dashboard: true, quicksettings: false }, { dashboard: "info", quicksettings: "settings" }),
  SidebarPolicy.targetOpen("drawer", { dashboard: { open: true }, quicksettings: { open: false } }, { dashboard: "info" }),
  SidebarPolicy.targetOpen("dashboard", { dashboard: { open: true } }, { dashboard: "info" }),
  SidebarPolicy.targetOpen("right", { dashboard: false, quicksettings: true }, { quicksettings: "settings" }),
  SidebarPolicy.targetOpen("unknown", { dashboard: true }, {})
];
console.log(JSON.stringify({ legacy, generic }));
""")
        self.assertEqual(out["legacy"], [False, True, False, True, True, False, True, True, True, None])
        self.assertEqual(out["generic"], [True, False, True, True, True, None])

    def test_initial_state_and_restored_positions(self):
        out = self._node("""
const first = SidebarPolicy.initialState();
first.dashboard.open = true;
first.dashboard.view = "weather";
const second = SidebarPolicy.initialState();
const left = SidebarPolicy.initialState();
const positions = SidebarPolicy.restoredPositions({ dashboardSide: "right", quickSettingsSide: "left" });
console.log(JSON.stringify({
  second,
  policyRoles: SidebarPolicy.roles().map(entry => [entry.id, entry.defaultView, entry.positionKey, entry.defaultSide]),
  positions,
  left: [left.dashboard.open, left.dashboard.view, left.quicksettings.open, left.quicksettings.view]
}));
""")
        self.assertEqual(out["second"], {
            "dashboard": {"open": False, "view": "info", "screenName": ""},
            "quicksettings": {"open": False, "view": "settings", "screenName": ""}
        })
        self.assertEqual(out["left"], [False, "info", False, "settings"])
        self.assertEqual(out["positions"], {"dashboard": "right", "quickSettings": "left"})

    def test_schema_options_and_config_are_table_driven(self):
        modules = [
            ("SidebarPolicy", POLICY_PATH, POLICY_EXPORTS),
            ("ConfigSchema", CONFIG_SCHEMA, "buildDefaults, normalizeTree"),
            ("Languages", LANGUAGES_JS, "SOURCE_LANGUAGE, LANGUAGES, supportedLanguages, translationLanguages, isTranslationLanguage, normalizeLanguage, preferredLanguage, matchLanguage"),
            ("SchemaDefs", SCHEMA_DEFS, "SCHEMA, HOT_CORNER_ACTIONS, normalizeSidebarSide, buildSidebarSection"),
            ("PersonalizationOptions", OPTIONS_PATH, "defaultSidebarPositions")
        ]
        out = self._node("""
const sidebar = SchemaDefs.SCHEMA.sidebar;
const normalized = ConfigSchema.normalizeTree({
  sidebar: { dashboardSide: "right", quickSettingsSide: "bad", width: 999, quickSettingsWidth: 999, quickSettingsHeightMode: "weird" }
}, SchemaDefs.SCHEMA, {}, []);
console.log(JSON.stringify({
  keys: Object.keys(sidebar),
  defaults: [sidebar.dashboardSide.default, sidebar.quickSettingsSide.default],
  qsWidthSpec: [sidebar.quickSettingsWidth.min, sidebar.quickSettingsWidth.max, sidebar.quickSettingsWidth.default],
  qsHeightSpec: [sidebar.quickSettingsHeightMode.values, sidebar.quickSettingsHeightMode.default],
  normalized: [sidebar.dashboardSide.normalize("right", "left"), sidebar.dashboardSide.normalize("bad", "left"), sidebar.quickSettingsSide.normalize("left", "right")],
  built: ConfigSchema.buildDefaults(sidebar, {}),
  treeSidebar: normalized.sidebar,
  options: PersonalizationOptions.defaultSidebarPositions,
  policyDefaults: SidebarPolicy.restoredPositions({}),
  hotCorners: SchemaDefs.HOT_CORNER_ACTIONS,
  policyTargets: SidebarPolicy.configTargets()
}));
""", modules=modules)
        self.assertEqual(out["keys"], [
            "keepLoaded", "dashboardSide", "quickSettingsSide", "width",
            "framed", "dashboardWidth", "quickSettingsWidth", "quickSettingsHeightMode",
            "opacity", "blurEnabled", "mediaCardCompact", "collapseEmptyNotifications"
        ])
        self.assertEqual(out["qsWidthSpec"], [340, 560, 440])
        self.assertEqual(out["qsHeightSpec"], [["full", "auto"], "auto"])
        self.assertEqual(out["defaults"], ["left", "right"])
        self.assertEqual(out["normalized"], ["right", "left", "left"])
        self.assertEqual(out["built"]["dashboardSide"], "left")
        self.assertEqual(out["built"]["quickSettingsSide"], "right")
        self.assertEqual(out["built"]["framed"], True)
        self.assertEqual(out["built"]["dashboardWidth"], 420)
        self.assertEqual(out["built"]["quickSettingsWidth"], 440)
        self.assertEqual(out["built"]["quickSettingsHeightMode"], "auto")
        self.assertEqual(out["treeSidebar"]["dashboardSide"], "right")
        self.assertEqual(out["treeSidebar"]["quickSettingsSide"], "right")
        self.assertEqual(out["treeSidebar"]["width"], 640)
        self.assertEqual(out["treeSidebar"]["quickSettingsWidth"], 560)
        self.assertEqual(out["treeSidebar"]["quickSettingsHeightMode"], "auto")
        self.assertEqual(out["options"], out["policyDefaults"])
        self.assertEqual(out["options"], {"dashboard": "left", "quickSettings": "right"})
        self.assertEqual(out["hotCorners"], ["disabled", "overview", "spread"] + out["policyTargets"])
        schema_src = SCHEMA_DEFS.read_text(encoding="utf-8")
        options_src = OPTIONS_PATH.read_text(encoding="utf-8")
        config_src = (SHELL_DIR / "services" / "PersonalizationConfig.qml").read_text(encoding="utf-8")
        account_src = (SHELL_DIR / "plugins" / "sidebars" / "SidebarAppearanceSection.qml").read_text(encoding="utf-8")
        codec_src = (SHELL_DIR / "services" / "personalization" / "PersonalizationBarCodec.js").read_text(encoding="utf-8")
        self.assertIn("SidebarPolicy.roles()", schema_src)
        self.assertIn("SidebarPolicy.configTargets()", schema_src)
        self.assertNotIn('"dashboardSide"', schema_src)
        self.assertNotIn('"dashboard:info"', schema_src)
        self.assertIn("SidebarPolicy.restoredPositions({})", options_src)
        self.assertIn("SidebarPolicy.configTargets()", config_src)
        self.assertIn("SidebarPolicy.role(role)", config_src)
        self.assertIn("SidebarPolicy.configTargetEntries()", account_src)
        self.assertIn("hotCornerActionOptions", account_src)
        self.assertIn('"quickSettingsWidth": root.quickSettingsWidth', codec_src)
        self.assertIn('"quickSettingsHeightMode": root.quickSettingsHeightMode', codec_src)
        self.assertIn('root.quickSettingsHeightMode = sidebar.quickSettingsHeightMode === "full" ? "full" : "auto";', codec_src)
        self.assertIn('label: I18n.tr("Quick settings width")', account_src)
        self.assertIn('label: I18n.tr("Quick settings height")', account_src)
        self.assertIn("PersonalizationConfig.setQuickSettingsWidth", account_src)
        self.assertIn("PersonalizationConfig.setQuickSettingsHeightMode", account_src)

    def test_pages_land_every_view_and_use_generic_writes(self):
        out = self._node("""
console.log(JSON.stringify({
  dashboard: SidebarPolicy.views("dashboard").map(view => view.id),
  quicksettings: SidebarPolicy.views("quicksettings").map(view => view.id),
  subviews: SidebarPolicy.subviewIds("quicksettings")
}));
""")
        dashboard_content = (SHELL_DIR / "plugins" / "sidebars" / "dashboard" / "DashboardSidebarContent.qml").read_text(encoding="utf-8")
        dashboard_sidebar = (SHELL_DIR / "plugins" / "sidebars" / "dashboard" / "DashboardSidebar.qml").read_text(encoding="utf-8")
        qs_sidebar = (SHELL_DIR / "plugins" / "sidebars" / "quicksettings" / "QuickSettingsSidebar.qml").read_text(encoding="utf-8")
        quick_settings = (SHELL_DIR / "plugins" / "sidebars" / "quicksettings" / "QuickSettings.qml").read_text(encoding="utf-8")
        self.assertIn('property string roleId: "dashboard"', dashboard_content)
        self.assertIn("SidebarPolicy.views(root.roleId)", dashboard_content)
        self.assertIn("WidgetState.setSidebarView(root.roleId", dashboard_content)
        self.assertIn("SidebarPolicy.defaultView(root.roleId)", dashboard_content)
        self.assertIn("root.activeView", dashboard_content)
        self.assertIn("notificationLoader", dashboard_sidebar)
        self.assertIn("weatherLoader", dashboard_sidebar)
        self.assertIn('property string roleId: "dashboard"', dashboard_sidebar)
        self.assertIn("WidgetState.isSidebarOpen(root.roleId)", dashboard_sidebar)
        self.assertIn("PersonalizationConfig.sidebarSide(root.roleId)", dashboard_sidebar)
        self.assertIn("SidebarPolicy.defaultView(root.roleId)", dashboard_sidebar)
        self.assertIn("SidebarPolicy.viewPrimaryOnly(root.roleId, root.activeView)", dashboard_sidebar)
        self.assertIn("roleId: root.roleId", dashboard_sidebar)
        self.assertIn('property string roleId: "quicksettings"', qs_sidebar)
        self.assertIn("WidgetState.isSidebarOpen(root.roleId)", qs_sidebar)
        self.assertIn("PersonalizationConfig.sidebarSide(root.roleId)", qs_sidebar)
        self.assertIn("SidebarPolicy.subviewIds(root.roleId)", qs_sidebar)
        self.assertIn("SidebarPolicy.defaultView(root.roleId)", quick_settings)
        self.assertIn("subViewComponents", qs_sidebar)
        self.assertIn("QuickSettings {", qs_sidebar)
        self.assertIn("roleId: root.roleId", qs_sidebar)
        self.assertNotIn("switch (root.activeSubView)", qs_sidebar)
        self.assertIn("WidgetState.setSidebarView(root.roleId", quick_settings)
        self.assertIn("WidgetState.setSidebarOpen(root.roleId", quick_settings)
        self.assertIn("onSubViewRequested", quick_settings)
        subview_components = {
            "network": ("NetworkContent", "subNetworkComponent"),
            "bluetooth": ("BluetoothContent", "subBluetoothComponent"),
            "audio": ("AudioContent", "subAudioComponent"),
            "microphone": ("MicrophoneContent", "subMicrophoneComponent"),
            "idle": ("IdleContent", "subIdleComponent"),
            "night": ("NightModeContent", "subNightComponent"),
        }
        for subview in out["subviews"]:
            filename, component = subview_components[subview]
            self.assertIn('"%s": %s' % (subview, component), qs_sidebar)
            self.assertIn("id: " + component, qs_sidebar)
            content = (SHELL_DIR / "plugins" / "sidebars" / "quicksettings" / (filename + ".qml")).read_text(encoding="utf-8")
            self.assertIn('property string roleId: "quicksettings"', content)
            self.assertRegex(content, r"\b(?:root|panelRoot)\.roleId\b")
        self.assertEqual(out["dashboard"], ["info", "tools", "weather"])
        self.assertEqual(out["quicksettings"], ["settings"] + out["subviews"])
        write_pattern = re.compile(
            r"WidgetState\.(?:dashboardSidebarOpen|dashboardSidebarView|quickSettingsOpen|quickSettingsView|quickSettingsScreenName)\s*=(?!=)"
        )
        offenders = []
        for path in sorted(SHELL_DIR.rglob("*.qml")):
            if "references" in path.parts:
                continue
            if write_pattern.search(path.read_text(encoding="utf-8")):
                offenders.append(path.relative_to(SHELL_DIR).as_posix())
        self.assertEqual(offenders, [])
        for path in sorted((SHELL_DIR / "plugins" / "sidebars" / "quicksettings").glob("*.qml")):
            text = path.read_text(encoding="utf-8")
            self.assertNotIn('WidgetState.quickSettingsView =', text, path.name)
            self.assertNotIn('WidgetState.quickSettingsOpen =', text, path.name)
        role_literal = re.compile(
            r'WidgetState\.(?:isSidebarOpen|sidebarView|setSidebarOpen|setSidebarView|sidebarScreenNameFor)\(\s*"(?:dashboard|quicksettings)"'
        )
        role_offenders = []
        for path in sorted((SHELL_DIR / "plugins" / "sidebars").rglob("*.qml")):
            if role_literal.search(path.read_text(encoding="utf-8")):
                role_offenders.append(path.relative_to(SHELL_DIR).as_posix())
        self.assertEqual(role_offenders, [])

    def test_host_and_gateway_are_policy_driven(self):
        host = (SHELL_DIR / "plugins" / "sidebars" / "SidebarHostWindow.qml").read_text(encoding="utf-8")
        gateway = (SHELL_DIR / "services" / "ActionGateway.qml").read_text(encoding="utf-8")
        for token in (
            "SidebarPolicy.resolveOpenState(openStates",
            "SidebarPolicy.targetOpen(target, openStates, views)",
            "SidebarPolicy.openOnScreen(role, view)",
            "SidebarPolicy.normalizeTarget(target)",
            "SidebarPolicy.targetView(target)",
            "SidebarPolicy.positionsShareEdge",
            "SidebarPolicy.roles()",
            "SidebarPolicy.roleIds()",
            "SidebarPolicy.role(ids[i])",
            "entry.closeCancelsDrag",
            "root.roleComponents",
            "modelData.component",
            "root.registerPanel(",
            "root.otherPanelPresented(",
            "root.anyPanelPresented()",
            "root.overviewMaskItem(0)",
            "root.overviewMaskItem(5)",
            "root.blurBackgroundItems()",
            "WidgetState.setSidebarOpen",
            "WidgetState.setSidebarView",
            "WidgetState.setSidebarScreenName",
            "WidgetState.isSidebarOpen",
            'ActionGateway.registerHost("sidebarHost", root, "shell.sidebars")',
            'ActionGateway.unregisterHost("sidebarHost", root, "shell.sidebars")',
        ):
            self.assertIn(token, host)
        reconcile = host[host.index("function reconcileSidebars"):host.index("function sidebarOpen")]
        self.assertLess(reconcile.index("SystemCardDragSession.requestCancel()"), reconcile.index("WidgetState.setSidebarOpen"))
        self.assertNotIn('["info", "weather"]', host)
        self.assertNotIn('["settings", "network", "bluetooth", "audio", "microphone", "idle", "night"]', host)
        self.assertIn('"dashboard": dashboardSidebarComponent', host)
        self.assertIn('"quicksettings": quickSettingsSidebarComponent', host)
        for token in (
            "id: dashboardSidebar\n",
            "id: quickSettingsSidebar\n",
            'WidgetState.isSidebarOpen("dashboard")',
            'WidgetState.isSidebarOpen("quicksettings")',
            'WidgetState.setSidebarOpen("dashboard"',
            'WidgetState.setSidebarOpen("quicksettings"',
            "dashboardSidebar.panelPresented",
            "quickSettingsSidebar.panelPresented",
            "dashboardSidebar.blurBackgroundItems",
            "quickSettingsSidebar.blurBackgroundItems",
            "dashboardSidebar.finishClosing",
            "quickSettingsSidebar.finishClosing",
        ):
            self.assertNotIn(token, host)
        for token in (
            "SidebarPolicy.openRequest(",
            "SidebarPolicy.openOnScreen(target, view)",
            "SidebarPolicy.normalizeTarget(",
            "SidebarPolicy.targetView(",
            "SidebarPolicy.defaultView(role)",
            "SidebarPolicy.defaultRole()",
            "WidgetState.sidebarView(role)",
        ):
            self.assertIn(token, gateway)
        self.assertNotIn('role === "weather"', gateway)
        self.assertNotIn('"network", "bluetooth"', gateway)

    def test_compat_surface_static_and_runtime(self):
        widget_state = WIDGET_STATE.read_text(encoding="utf-8")
        for token in (
            "readonly property bool dashboardSidebarOpen",
            "readonly property string dashboardSidebarView",
            "readonly property bool quickSettingsOpen",
            "readonly property string quickSettingsView",
            "readonly property string quickSettingsScreenName",
            "SidebarPolicy.initialState()",
            "function isSidebarOpen(role)",
            "function sidebarView(role)",
            "function setSidebarOpen(role, open)",
            "function setSidebarView(role, view)",
            "function sidebarScreenNameFor(role)",
            "function setSidebarScreenName(role, screenName)",
            "function sidebarOpenOnScreen(role, screenName)",
            "function sidebarOpenStatesOnScreen(screenName)",
            "readonly property bool sidebarPopupInhibited",
            "function closeAllPopups()",
        ):
            self.assertIn(token, widget_state)
        actions = (SHELL_DIR / "services" / "bar" / "BarClickActions.qml").read_text(encoding="utf-8")
        self.assertIn('case "dashboard":', actions)
        self.assertIn('case "quicksettings":', actions)
        facade = (SHELL_DIR / "plugins" / "bar" / "common" / "BarWidgetActions.qml").read_text(encoding="utf-8")
        self.assertIn("return BarClickActions.dispatch(action, command, owner);", facade)
        button = (SHELL_DIR / "plugins" / "bar" / "widgets" / "controls" / "SidebarButton.qml").read_text(encoding="utf-8")
        self.assertIn("WidgetState.isSidebarOpen(root.sidebarId)", button)
        self.assertNotIn("WidgetState.dashboardSidebarOpen", button)
        self.assertNotIn("WidgetState.quickSettingsOpen", button)
        notifications = (SHELL_DIR / "services" / "NotificationService.qml").read_text(encoding="utf-8")
        self.assertIn("WidgetState.sidebarPopupInhibited", notifications)
        self.assertNotIn("dashboardSidebarOpen", notifications)
        self.assertNotIn('"info"', notifications)
        wallpaper = (SHELL_DIR / "plugins" / "wallpaper" / "WallpaperSceneService.qml").read_text(encoding="utf-8")
        self.assertIn("WidgetState.sidebarOpenStatesOnScreen(screenName)", wallpaper)
        self.assertIn('SidebarPolicy.edgeOpen("left", sidebarStatesOnScreen, PersonalizationConfig.sidebarPositions)', wallpaper)
        self.assertIn('SidebarPolicy.edgeOpen("right", sidebarStatesOnScreen, PersonalizationConfig.sidebarPositions)', wallpaper)
        for token in (
            "dashboardSidebarOpen",
            "quickSettingsOpen",
            "dashboardSidebarSide",
            "quickSettingsSidebarSide",
            "WidgetState.sidebarScreenName ===",
        ):
            self.assertNotIn(token, wallpaper)
        shell = (SHELL_DIR / "shell.qml").read_text(encoding="utf-8")
        self.assertIn("ActionGateway.requestSidebarOpenOnScreen(target[0], target[1], screenName)", shell)
        manifest = (SHELL_DIR / "plugins" / "sidebars" / "manifest.toml").read_text(encoding="utf-8")
        self.assertIn('id = "sidebar"', manifest)
        self.assertIn('source = "GeneralSidebarPage.qml"', manifest)
        policy_src = POLICY_PATH.read_text(encoding="utf-8")
        for label in (
            "Dashboard · Notifications", "Dashboard · Drawer", "Dashboard · Tools", "Dashboard · Weather",
            "Quick settings · Settings", "Quick settings · Network", "Quick settings · Bluetooth",
            "Quick settings · Audio", "Quick settings · Microphone", "Quick settings · Idle",
            "Quick settings · Night light", "Notifications", "Tools", "Weather"
        ):
            self.assertIn('"%s"' % label, policy_src)
        if not QML_RUNNER.exists():
            self.skipTest("qml runtime not available")
        probe = """import QtQuick
import "services"
import "commons/lib/SidebarPolicy.js" as SidebarPolicy

Item {
    id: root
    property var events: []
    Connections {
        target: WidgetState
        function onSidebarOpenChanged(role, open) { root.events.push(["open", role, open]); }
        function onSidebarViewChanged(role, view) { root.events.push(["view", role, view]); }
        function onSidebarScreenChanged(role, name) { root.events.push(["screen", role, name]); }
        function onTransientSurfacesDismissRequested() { root.events.push(["dismiss"]); }
    }
    Component.onCompleted: {
        const fail = (code, msg) => { console.error("FAIL", code, msg); Qt.exit(code); };
        if (WidgetState.dashboardSidebarOpen !== false || WidgetState.quickSettingsOpen !== false) fail(10, "initial open");
        if (WidgetState.dashboardSidebarView !== "info" || WidgetState.quickSettingsView !== "settings") fail(11, "initial views");
        if (WidgetState.anySidebarOpen !== false) fail(12, "initial any");
        if (WidgetState.sidebarScreenNameFor("quicksettings") !== "" || WidgetState.quickSettingsScreenName !== "") fail(13, "initial screen");
        if (WidgetState.sidebarPopupInhibited !== false) fail(30, "initial popup inhibition");
        WidgetState.setSidebarOpen("dashboard", true);
        if (!WidgetState.dashboardSidebarOpen || !WidgetState.anySidebarOpen) fail(14, "open dashboard");
        if (WidgetState.sidebarPopupInhibited !== true) fail(31, "info view inhibits popup");
        WidgetState.setSidebarView("dashboard", "drawer");
        if (WidgetState.dashboardSidebarView !== "info") fail(16, "drawer alias");
        if (WidgetState.sidebarPopupInhibited !== true) fail(32, "drawer alias inhibits popup");
        WidgetState.setSidebarView("dashboard", "settings");
        if (WidgetState.dashboardSidebarView !== "info") fail(17, "settings alias");
        WidgetState.setSidebarView("dashboard", "weather");
        if (WidgetState.dashboardSidebarView !== "weather") fail(18, "weather view");
        if (WidgetState.sidebarPopupInhibited !== false) fail(33, "weather view allows popup");
        if (WidgetState.isSidebarOpen("left")) fail(19, "alias open");
        WidgetState.sidebarScreenName = "DP-1";
        if (!WidgetState.sidebarOpenOnScreen("dashboard", "DP-1")) fail(34, "dashboard open on DP-1");
        if (WidgetState.sidebarOpenOnScreen("left", "DP-2")) fail(35, "dashboard not open on DP-2");
        const statesOnDP1 = WidgetState.sidebarOpenStatesOnScreen("DP-1");
        if (statesOnDP1.dashboard !== true || statesOnDP1.quicksettings !== false) fail(36, "states on screen " + JSON.stringify(statesOnDP1));
        WidgetState.setSidebarScreenName("quicksettings", "DP-1");
        WidgetState.setSidebarView("quicksettings", "info");
        if (WidgetState.quickSettingsView !== "settings") fail(20, "qs info alias");
        WidgetState.setSidebarOpen("quicksettings", true);
        if (!WidgetState.quickSettingsOpen || WidgetState.quickSettingsScreenName !== "DP-1") fail(21, "qs open screen");
        if (!WidgetState.sidebarOpenOnScreen("right", "DP-1")) fail(37, "quicksettings open on DP-1");
        if (WidgetState.sidebarPopupInhibited !== false) fail(38, "quicksettings does not inhibit popup");
        WidgetState.setSidebarView("quicksettings", "network");
        if (WidgetState.quickSettingsView !== "network") fail(22, "qs network");
        WidgetState.setSidebarView("quicksettings", "bogus");
        if (WidgetState.quickSettingsView !== "network") fail(23, "invalid view noop");
        WidgetState.setSidebarOpen("quicksettings", false);
        if (WidgetState.quickSettingsOpen || WidgetState.quickSettingsScreenName !== "") fail(24, "qs close clear");
        if (WidgetState.sidebarOpenOnScreen("quicksettings", "DP-1")) fail(39, "qs closed screen");
        if (!WidgetState.sidebarOpenOnScreen("dashboard", "DP-1")) fail(40, "dashboard screen fallback");
        if (!WidgetState.dashboardSidebarOpen) fail(25, "dashboard remains");
        WidgetState.closeAllPopups();
        if (WidgetState.anySidebarOpen || WidgetState.dashboardSidebarOpen) fail(26, "close all");
        if (WidgetState.sidebarPopupInhibited !== false) fail(41, "popup inhibition cleared");
        if (WidgetState.sidebarState.dashboard.view !== "weather") fail(27, "view preserved after close");
        const expected = [
            ["open", "dashboard", true],
            ["view", "dashboard", "weather"],
            ["screen", "quicksettings", "DP-1"],
            ["open", "quicksettings", true],
            ["view", "quicksettings", "network"],
            ["open", "quicksettings", false],
            ["screen", "quicksettings", ""],
            ["open", "dashboard", false],
            ["dismiss"]
        ];
        if (JSON.stringify(root.events) !== JSON.stringify(expected)) fail(28, JSON.stringify(root.events));
        Qt.exit(0);
    }
}
"""
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            (tmp / "commons" / "lib").mkdir(parents=True)
            shutil.copy2(POLICY_PATH, tmp / "commons" / "lib" / "SidebarPolicy.js")
            (tmp / "qs" / "commons" / "lib").mkdir(parents=True)
            (tmp / "services").mkdir()
            shutil.copy2(POLICY_PATH, tmp / "qs" / "commons" / "lib" / "SidebarPolicy.js")
            shutil.copy2(SHELL_DIR / "commons" / "SidebarPolicy.qml", tmp / "qs" / "commons" / "SidebarPolicy.qml")
            (tmp / "qs" / "commons" / "qmldir").write_text(
                "module qs.commons\nsingleton SidebarPolicy 1.0 SidebarPolicy.qml\n",
                encoding="utf-8",
            )
            shutil.copy2(WIDGET_STATE, tmp / "services" / "WidgetState.qml")
            (tmp / "services" / "qmldir").write_text(
                "module probe.services\nsingleton WidgetState 1.0 WidgetState.qml\n",
                encoding="utf-8",
            )
            script = tmp / "probe.qml"
            script.write_text(probe, encoding="utf-8")
            result = subprocess.run(
                [str(QML_RUNNER), "-I", str(tmp), str(script)],
                capture_output=True,
                text=True,
                timeout=30,
                cwd=str(tmp),
                env={
                    **os.environ,
                    "HOME": str(tmp),
                    "QT_QPA_PLATFORM": "offscreen",
                    "LC_ALL": "C.UTF-8",
                },
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
