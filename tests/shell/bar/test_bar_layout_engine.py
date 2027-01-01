import json
import shutil
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT
from tests.shell.bar._bar import bar_file, bar_path, bar_files

REPO = REPO_ROOT
BAR_DIR = REPO / "shell" / "plugins" / "bar"
ENGINE_JS = bar_path("BarLayoutEngine.js")
POLICY_JS = bar_path("BarCapsulePaintPolicy.js")
OVERFLOW_JS = bar_path("BarOverflow.js")
CONTENT_QML = bar_path("BarContent.qml")


def _strip_js(text):
    return "\n".join(
        line for line in text.splitlines()
        if not line.strip().startswith((".pragma", ".import"))
    )


def run_engine(expr):
    script = (
        "const CapsulePaint = (() => {\n%s\nreturn { resolve, builtinBucket };\n})();\n%s\n%s"
        % (_strip_js(POLICY_JS.read_text(encoding="utf-8")),
           _strip_js(ENGINE_JS.read_text(encoding="utf-8")), expr)
    )
    result = subprocess.run(["node", "-"], input=script,
                            capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


def run_overflow(expr):
    lines = OVERFLOW_JS.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    result = subprocess.run(["node", "-"], input="\n".join(lines) + "\n" + expr,
                            capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class BarLayoutEngineTest(unittest.TestCase):
    def test_filter_primary_and_equality(self):
        out = run_engine("""
const root = {trayHasItems: false, batteryAvailable: false};
const entries = [
  {widgetId: "workspaces", enabled: true},
  {widgetId: "tray", enabled: true},
  {widgetId: "battery", enabled: true},
  {widgetId: "clock", enabled: false},
  null,
  {widgetId: "island"}
];
const layout = {implicitWidth: 42, implicitHeight: 24};
console.log(JSON.stringify({
  filtered: filterLayout(entries, root),
  allGates: filterLayout(entries, {trayHasItems: true, batteryAvailable: true}),
  implicit: [primaryImplicit(layout, false), primaryImplicit(layout, true)],
  same: [sameGroups([1, 2], [1, 2]), sameGroups([1], [1, 2]), sameGroups(null, [])]
}));
""")
        self.assertEqual([item["widgetId"] for item in out["filtered"]], ["workspaces", "island"])
        self.assertEqual([item["widgetId"] for item in out["allGates"]], ["workspaces", "tray", "battery", "island"])
        self.assertEqual(out["implicit"], [42, 24])
        self.assertEqual(out["same"], [True, False, False])

    def test_overflow_measurement_flattens_overrides(self):
        out = run_engine("""
const entries = [
  {widgetId: "clock", overrides: {overflowPriority: 5}},
  {widgetId: "media", overrides: {overflowPlacement: "bar"}},
  {widgetId: "workspaces"}
];
const repeater = {
  count: 3,
  itemAt: i => [
    {overflowEntrySize: 100, overflowEntryMin: 40},
    {overflowEntrySize: 200, overflowEntryMin: 80},
    {overflowEntrySize: 60, overflowEntryMin: 30}
  ][i]
};
const calls = [];
const OverflowLayout = {
  placement: (flat, fallback) => { calls.push(["place", flat, fallback]); return flat.overflowPlacement || fallback; },
  priority: flat => { calls.push(["prio", flat]); return flat.overflowPriority || 1; }
};
const root = {axes: {leftOverflowMode: "bar", middleOverflowMode: "auto"}};
console.log(JSON.stringify({
  left: overflowMeasure(entries, repeater, "left", root, OverflowLayout),
  middle: overflowMeasure(entries, null, "middle", root, OverflowLayout),
  calls: calls.length
}));
""")
        self.assertEqual(out["left"], [
            {"size": 100, "min": 40, "mode": "bar", "priority": 5},
            {"size": 200, "min": 80, "mode": "bar", "priority": 1},
            {"size": 60, "min": 30, "mode": "bar", "priority": 1},
        ])
        self.assertEqual(out["middle"], [
            {"size": 0, "min": 0, "mode": "auto", "priority": 5},
            {"size": 0, "min": 0, "mode": "bar", "priority": 1},
            {"size": 0, "min": 0, "mode": "auto", "priority": 1},
        ])
        self.assertEqual(out["calls"], 12)

    def test_pill_scroll_maps_are_single_sourced(self):
        out = run_engine("""
console.log(JSON.stringify({
  pills: shouldPaintMaterialPill("clock", {styleContext: {capsuleTint: true}}),
  noTint: shouldPaintMaterialPill("clock", {styleContext: {capsuleTint: false}}),
  black: ["workspaces", "separator", "island", "powerButton"].map(name => shouldPaintMaterialPill(name, {styleContext: {capsuleTint: true}})),
  overrideFalse: shouldPaintMaterialPill("probe.widget", {styleContext: {capsuleTint: true}, materialPillOverride: () => false}),
  overrideTrue: shouldPaintMaterialPill("workspaces", {styleContext: {capsuleTint: true}, materialPillOverride: () => true}),
  overrideUntinted: shouldPaintMaterialPill("probe.widget", {styleContext: {capsuleTint: false}, materialPillOverride: () => true}),
  overrideUndefined: shouldPaintMaterialPill("probe.widget", {styleContext: {capsuleTint: true}, materialPillOverride: () => undefined}),
  icons: ["brightness", "volume", "workspace", "content", "other"].map(getScrollIcon),
  tips: ["brightness", "volume", "workspace", "content", "other"].map(scrollTooltipKey)
}));
""")
        self.assertTrue(out["pills"])
        self.assertFalse(out["noTint"])
        self.assertEqual(out["black"], [False, False, False, False])
        self.assertEqual(out["overrideFalse"], False)
        self.assertEqual(out["overrideTrue"], True)
        self.assertEqual(out["overrideUntinted"], False)
        self.assertEqual(out["overrideUndefined"], True)
        self.assertEqual(out["icons"], ["light_mode", "volume_up", "workspaces", "swap_horiz", ""])
        self.assertEqual(out["tips"], [
            "Scroll to change brightness",
            "Scroll to change volume",
            "Scroll to switch workspaces",
            "Scroll to pan columns",
            "",
        ])

    def test_content_host_delegates_and_keeps_contracts(self):
        content = CONTENT_QML.read_text(encoding="utf-8")
        overflow = OVERFLOW_JS.read_text(encoding="utf-8")
        self.assertIn('import "../common/lib/BarLayoutEngine.js" as BarLayoutEngine', content)
        self.assertIn('import "../common/lib/BarOverflow.js" as BarOverflow', content)
        for call in (
            "return BarLayoutEngine.primaryImplicit(layout, root.vertical);",
            "return BarOverflow.measure(entries, repeater, zone, root, BarLayoutEngine, OverflowLayout);",
            "return BarOverflow.sameGroups(a, b);",
            "return BarLayoutEngine.filterLayout(entries, root);",
            "return BarLayoutEngine.capsulePaint(entryOrName, root);",
            "return root.capsulePaint(entryOrName).paint;",
            "return BarLayoutEngine.getScrollIcon(action);",
        ):
            self.assertIn(call, content)
        for call in (
            "return BarLayoutEngine.overflowMeasure(entries, repeater, zone, root, OverflowLayout);",
            "function sameGroups(a, b) {",
            "function fitSpan(start, middle, end, vertical, margin, spacing, maxSpan) {",
        ):
            self.assertIn(call, overflow)
        for signature in (
            "function overflowMeasure(entries, repeater, zone)",
            "function resolveOverflow()",
            "function applyOverflow(entries, repeater, hidden, sizes, zone)",
            "function sameGroups(a, b)",
        ):
            self.assertIn(signature, content)

    def test_material_pill_and_palette_wiring(self):
        content = CONTENT_QML.read_text(encoding="utf-8")
        for token in (
            "function capsuleMembersFor(entry)",
            "return PersonalizationConfig.capsuleMembers(entry).filter(member => member && member.enabled !== false);",
            "function paletteFor(name)",
            "return BarWidgetRegistry.palette(name);",
            "function materialPillOverride(name)",
            "return BarWidgetRegistry.materialPill(name);",
            "function capsulePaint(entryOrName)",
            "return BarLayoutEngine.capsulePaint(entryOrName, root);",
            "function shouldPaintMaterialPill(entryOrName)",
            "return root.capsulePaint(entryOrName).paint;",
            "function getMaterialPillColor(entryOrName)",
            "return BarPalette.pillContainer(root.capsulePaint(entryOrName).palette, M3Tokens.color);",
            "paintMaterialPill: root.shouldPaintMaterialPill(modelData)",
            "bgColor: root.getMaterialPillColor(modelData)",
            "pillPalette: root.capsulePaint(modelData).palette",
            'BarClickActions.dispatch(spec, "bar:dead-zone", { screen: root.screen })',
        ):
            self.assertIn(token, content)
        capsule = bar_path("BarCapsule.qml").read_text(encoding="utf-8")
        for token in (
            "BarClickActions.resolveBindings(",
            "property string pillPalette: \"\"",
            "BarPalette.pillInk(root.pillPalette, M3Tokens.color, ColorUtils)",
        ):
            self.assertIn(token, capsule)
        self.assertNotIn("groupTintBucket", capsule)
        self.assertNotIn("pluginPalette", capsule)
        self.assertNotIn("BarWidgetDefaults", capsule)
        palette = (REPO / "shell" / "plugins" / "bar" / "host" / "BarPalette.js").read_text(encoding="utf-8")
        for token in (
            'case "primary":',
            'case "secondary":',
            'case "tertiary":',
            "function pillContainer(name, colors)",
            "function pillInk(name, colors, colorUtils)",
            "function pillAccent(name, accent, colors, colorUtils)",
        ):
            self.assertIn(token, palette)


class BarCapsulePaintPolicyTest(unittest.TestCase):
    def test_group_palette_material_pill_aggregation_and_overrides(self):
        node = shutil.which("node")
        if not node:
            self.skipTest("node required")
        policy = _strip_js(POLICY_JS.read_text(encoding="utf-8"))
        script = "const Policy = (() => {\n%s\nreturn { resolve, builtinBucket };\n})();\n" % policy + """
const palettes = {
  "probe.one": "tertiary",
  "probe.two": "tertiary",
  "probe.other": "primary",
  "probe.plain": "default",
  "probe.off": "secondary"
};
const pills = {
  "probe.one": true,
  "probe.two": true,
  "probe.other": true,
  "probe.plain": true,
  "probe.off": false
};
const ctx = {
  tint: true,
  paletteFor: id => palettes[id],
  materialPillFor: id => pills[id]
};
const withMembers = (members, extra) => Object.assign({}, ctx, {members: members}, extra || {});
const pair = (overrides, members, extra) => Policy.resolve(
  {widgetId: "capsuleGroup", overrides: overrides || {}}, withMembers(members, extra));
const cases = {
  standaloneBuiltin: Policy.resolve("clock", ctx),
  standaloneBlacklisted: Policy.resolve({widgetId: "workspaces"}, ctx),
  standalonePlugin: Policy.resolve({widgetId: "probe.one"}, ctx),
  standalonePluginOff: Policy.resolve({widgetId: "probe.off"}, ctx),
  standaloneUntinted: Policy.resolve({widgetId: "probe.one"}, withMembers([], {tint: false})),
  groupBuiltinMonitor: pair({}, [{widgetId: "cpuUsage"}, {widgetId: "clock"}]),
  groupBuiltinDefault: pair({}, [{widgetId: "clock"}]),
  groupPluginAgreed: pair({}, [{widgetId: "probe.one"}, {widgetId: "probe.two"}]),
  groupPluginMixed: pair({}, [{widgetId: "probe.one"}, {widgetId: "probe.other"}]),
  groupPluginDefault: pair({}, [{widgetId: "probe.plain"}]),
  groupPluginBuiltin: pair({}, [{widgetId: "probe.one"}, {widgetId: "cpuUsage"}]),
  groupAllOff: pair({}, [{widgetId: "probe.off"}, {widgetId: "probe.off"}]),
  groupOneOff: pair({}, [{widgetId: "probe.off"}, {widgetId: "probe.one"}]),
  groupOverridePalette: pair({palette: "secondary"}, [{widgetId: "cpuUsage"}]),
  groupOverrideDefaultPalette: pair({palette: "default"}, [{widgetId: "cpuUsage"}]),
  groupOverridePillOff: pair({materialPill: false}, [{widgetId: "probe.one"}]),
  groupOverridePillOn: pair({materialPill: true}, [{widgetId: "probe.off"}]),
  groupOverrideUntinted: pair({materialPill: true}, [{widgetId: "probe.one"}], {tint: false}),
  groupDisabledMemberIgnored: pair({}, [{widgetId: "probe.one"}, {widgetId: "probe.off", enabled: false}]),
  groupEmpty: pair({}, []),
  buckets: [["cpuUsage"], ["volume"], ["clock"], ["clock", "volume"]].map(ids => Policy.builtinBucket(ids))
};
console.log(JSON.stringify(cases));
"""
        result = subprocess.run([node, "-"], input=script, capture_output=True, text=True)
        if result.returncode != 0:
            self.fail(result.stderr)
        out = json.loads(result.stdout.strip().splitlines()[-1])
        self.assertEqual(out["standaloneBuiltin"], {"group": False, "paint": True, "palette": "clock"})
        self.assertEqual(out["standaloneBlacklisted"], {"group": False, "paint": False, "palette": "workspaces"})
        self.assertEqual(out["standalonePlugin"], {"group": False, "paint": True, "palette": "tertiary"})
        self.assertEqual(out["standalonePluginOff"], {"group": False, "paint": False, "palette": "secondary"})
        self.assertEqual(out["standaloneUntinted"], {"group": False, "paint": False, "palette": "tertiary"})
        self.assertEqual(out["groupBuiltinMonitor"], {"group": True, "paint": True, "palette": "monitor"})
        self.assertEqual(out["groupBuiltinDefault"], {"group": True, "paint": True, "palette": "default"})
        self.assertEqual(out["groupPluginAgreed"], {"group": True, "paint": True, "palette": "tertiary"})
        self.assertEqual(out["groupPluginMixed"], {"group": True, "paint": True, "palette": "default"})
        self.assertEqual(out["groupPluginDefault"], {"group": True, "paint": True, "palette": "default"})
        self.assertEqual(out["groupPluginBuiltin"], {"group": True, "paint": True, "palette": "monitor"})
        self.assertEqual(out["groupAllOff"], {"group": True, "paint": False, "palette": "secondary"})
        self.assertEqual(out["groupOneOff"], {"group": True, "paint": True, "palette": "default"})
        self.assertEqual(out["groupOverridePalette"], {"group": True, "paint": True, "palette": "secondary"})
        self.assertEqual(out["groupOverrideDefaultPalette"], {"group": True, "paint": True, "palette": "default"})
        self.assertEqual(out["groupOverridePillOff"], {"group": True, "paint": False, "palette": "tertiary"})
        self.assertEqual(out["groupOverridePillOn"], {"group": True, "paint": True, "palette": "secondary"})
        self.assertEqual(out["groupOverrideUntinted"], {"group": True, "paint": False, "palette": "tertiary"})
        self.assertEqual(out["groupDisabledMemberIgnored"], {"group": True, "paint": True, "palette": "tertiary"})
        self.assertEqual(out["groupEmpty"], {"group": True, "paint": True, "palette": "default"})
        self.assertEqual(out["buckets"], ["monitor", "indicators", "default", "indicators"])


class BarOverflowTest(unittest.TestCase):
    def test_segment_roles_and_hidden_ids(self):
        out = run_overflow("""
const entries = [{widgetId: "a"}, {widgetId: "b"}, {widgetId: "c"}];
const repeater = {count: 3, itemAt: i => [{hasContent: true}, {hasContent: false}, null][i]};
const SegmentRoles = {resolve: (items, participating) => ({
  ids: items.map(item => item.widgetId),
  participating
})};
console.log(JSON.stringify({
  roles: segmentRoles(entries, repeater, SegmentRoles),
  noRepeater: segmentRoles(entries, null, SegmentRoles),
  hidden: hiddenIds([{widgetName: "media"}], [{widgetName: "timer"}], [{widgetName: "battery"}])
}));
""")
        self.assertEqual(out["roles"], {"ids": ["a", "b", "c"], "participating": [True, False, True]})
        self.assertEqual(out["noRepeater"]["participating"], [True, True, True])
        self.assertEqual(out["hidden"], ["media", "timer", "battery"])

    def test_apply_and_same_groups(self):
        out = run_overflow("""
const makeGroup = (name, padding, overflowWidget) => ({
  name,
  padding,
  overflowWidget,
  inOverflow: false,
  setOverflowAllotment(value) { this.allotment = value; }
});
const groups = [makeGroup("first", 4, true), makeGroup("second", 6, false), makeGroup("last", 2, true)];
const repeater = {count: 4, itemAt: i => [groups[0], groups[1], null, groups[2]][i]};
const result = apply([{}, {}, {}, {}], repeater, [0, 3], [100, 60, 40, 30]);
console.log(JSON.stringify({
  hidden: result.hiddenGroups.map(group => group.name),
  assignments: result.assignments.map(item => ({
    name: item.group.name,
    hidden: item.hidden,
    allotment: item.allotment
  })),
  groups: groups.map(group => ({inOverflow: group.inOverflow, allotment: group.allotment})),
  same: [sameGroups([1, 2], [1, 2]), sameGroups([1], [1, 2]), sameGroups(null, [])]
}));
""")
        self.assertEqual(out["hidden"], ["first", "last"])
        self.assertEqual(out["assignments"], [
            {"name": "first", "hidden": True, "allotment": 92},
            {"name": "second", "hidden": False, "allotment": 48},
            {"name": "last", "hidden": True, "allotment": 26},
        ])
        self.assertTrue(all(not group["inOverflow"] for group in out["groups"]))
        self.assertEqual(out["same"], [True, False, False])

    def test_solve_builds_resolver_options(self):
        out = run_overflow("""
let captured = null;
const OverflowLayout = {
  resolve: (plan, options, previous) => {
    captured = {plan, options, previous};
    return {hidden: {left: [1]}, sizes: {left: [10]}, fits: true};
  }
};
const result = solve({left: []}, {
  length: 900,
  margin: 8,
  spacing: 6,
  triggerSize: 40,
  positions: {left: 2, center: 1, right: 0}
}, {left: [0]}, OverflowLayout);
console.log(JSON.stringify({result, captured}));
""")
        self.assertEqual(out["result"], {"hidden": {"left": [1]}, "sizes": {"left": [10]}, "fits": True})
        self.assertEqual(out["captured"]["plan"], {"left": []})
        self.assertEqual(out["captured"]["previous"], {"left": [0]})
        self.assertEqual(out["captured"]["options"], {
            "length": 900, "start": 8, "end": 8, "spacing": 6, "triggerSize": 40,
            "positions": {"left": 2, "center": 1, "right": 0}, "restoreMargin": 4,
        })

    def test_fit_span_geometry(self):
        out = run_overflow("""
const row = {
  start: {width: 100, height: 30, hasContent: true},
  middle: {width: 200, height: 30, hasContent: true},
  end: {width: 50, height: 30, hasContent: true}
};
const rail = {
  start: {width: 30, height: 100, hasContent: true},
  middle: {width: 30, height: 50, hasContent: true},
  end: {width: 30, height: 20, hasContent: true}
};
console.log(JSON.stringify({
  row: fitSpan(row.start, row.middle, row.end, false, 10, 8, 1000),
  clamped: fitSpan(row.start, row.middle, row.end, false, 10, 8, 300),
  noMiddle: fitSpan(row.start, {width: 0, height: 30, hasContent: false}, row.end, false, 10, 8, 1000),
  rail: fitSpan(rail.start, rail.middle, rail.end, true, 4, 2, 500)
}));
""")
        self.assertEqual(out["row"], 386)
        self.assertEqual(out["clamped"], 300)
        self.assertEqual(out["noMiddle"], 178)
        self.assertEqual(out["rail"], 186)


if __name__ == "__main__":
    unittest.main()
