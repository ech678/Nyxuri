import json
import subprocess
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
BAR_DIR = REPO / "shell" / "plugins" / "bar"
ENGINE_JS = BAR_DIR / "BarLayoutEngine.js"
CONTENT_QML = BAR_DIR / "BarContent.qml"


def run_engine(expr):
    lines = ENGINE_JS.read_text(encoding="utf-8").splitlines()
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
  icons: ["brightness", "volume", "workspace", "content", "other"].map(getScrollIcon),
  tips: ["brightness", "volume", "workspace", "content", "other"].map(scrollTooltipKey)
}));
""")
        self.assertTrue(out["pills"])
        self.assertFalse(out["noTint"])
        self.assertEqual(out["black"], [False, False, False, False])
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
        self.assertIn('import "BarLayoutEngine.js" as BarLayoutEngine', content)
        for call in (
            "return BarLayoutEngine.primaryImplicit(layout, root.vertical);",
            "return BarLayoutEngine.overflowMeasure(entries, repeater, zone, root, OverflowLayout);",
            "return BarLayoutEngine.sameGroups(a, b);",
            "return BarLayoutEngine.filterLayout(entries, root);",
            "return BarLayoutEngine.shouldPaintMaterialPill(name, root);",
            "return BarLayoutEngine.getScrollIcon(action);",
        ):
            self.assertIn(call, content)
        for signature in (
            "function overflowMeasure(entries, repeater, zone)",
            "function resolveOverflow()",
            "function applyOverflow(entries, repeater, hidden, sizes, zone)",
            "function sameGroups(a, b)",
        ):
            self.assertIn(signature, content)


if __name__ == "__main__":
    unittest.main()
