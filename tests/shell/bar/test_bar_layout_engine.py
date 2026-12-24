import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT
from tests.shell.bar._bar import bar_file, bar_path, bar_files

REPO = REPO_ROOT
BAR_DIR = REPO / "shell" / "plugins" / "bar"
ENGINE_JS = bar_path("BarLayoutEngine.js")
OVERFLOW_JS = bar_path("BarOverflow.js")
CONTENT_QML = bar_path("BarContent.qml")


def run_engine(expr):
    lines = ENGINE_JS.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    result = subprocess.run(["node", "-"], input="\n".join(lines) + "\n" + expr,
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
  pills: shouldPaintMaterialPill("clock", {styleContext: {tint: true}}),
  noTint: shouldPaintMaterialPill("clock", {styleContext: {tint: false}}),
  black: ["workspaces", "separator", "island", "powerButton"].map(name => shouldPaintMaterialPill(name, {styleContext: {tint: true}})),
  overrideFalse: shouldPaintMaterialPill("probe.widget", {styleContext: {tint: true}, materialPillOverride: () => false}),
  overrideTrue: shouldPaintMaterialPill("workspaces", {styleContext: {tint: true}, materialPillOverride: () => true}),
  overrideUntinted: shouldPaintMaterialPill("probe.widget", {styleContext: {tint: false}, materialPillOverride: () => true}),
  overrideUndefined: shouldPaintMaterialPill("probe.widget", {styleContext: {tint: true}, materialPillOverride: () => undefined}),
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
        self.assertIn('import "../common/BarLayoutEngine.js" as BarLayoutEngine', content)
        self.assertIn('import "../common/BarOverflow.js" as BarOverflow', content)
        for call in (
            "return BarLayoutEngine.primaryImplicit(layout, root.vertical);",
            "return BarOverflow.measure(entries, repeater, zone, root, BarLayoutEngine, OverflowLayout);",
            "return BarOverflow.sameGroups(a, b);",
            "return BarLayoutEngine.filterLayout(entries, root);",
            "return BarLayoutEngine.shouldPaintMaterialPill(name, root);",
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
            "function materialPillOverride(name)",
            "return BarWidgetRegistry.materialPill(name);",
            "function shouldPaintMaterialPill(name)",
            "return BarLayoutEngine.shouldPaintMaterialPill(name, root);",
            "const palette = BarWidgetRegistry.palette(name);",
            "if (palette !== undefined)",
            "return M3Palette.containerFor(palette);",
            "return M3Palette.pillContainer(name);",
            'BarClickActions.dispatch(action, command, "bar:empty-click")',
        ):
            self.assertIn(token, content)
        capsule = bar_path("BarCapsule.qml").read_text(encoding="utf-8")
        for token in (
            'BarClickActions.option(entry ? entry.widgetId : "", entry, "rightClickAction")',
            "BarWidgetRegistry.isPluginWidget(root.widgetName)",
            "BarWidgetRegistry.palette",
            "M3Palette.containerInk(root.pluginPalette)",
        ):
            self.assertIn(token, capsule)
        self.assertNotIn("BarWidgetDefaults", capsule)
        palette = (REPO / "shell" / "commons" / "M3Palette.qml").read_text(encoding="utf-8")
        for token in (
            'case "primary":',
            'case "secondary":',
            'case "tertiary":',
            "function containerFor(token: string): color",
            "return pillContainer(String(token || \"default\"));",
            "function containerInk(token: string): color",
            "return pillInk(String(token || \"default\"));",
        ):
            self.assertIn(token, palette)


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
