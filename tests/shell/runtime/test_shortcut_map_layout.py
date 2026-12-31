import json
import subprocess
import unittest

from tests.utils import SHELL_DIR

MODULE = SHELL_DIR / "services" / "input" / "ShortcutMapLayout.js"
MAP = SHELL_DIR / "services" / "surfaces" / "ShortcutMap.qml"


def run_module(expr):
    lines = MODULE.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    names = [
        "DEFAULTS",
        "panelWidth",
        "listViewportWidth",
        "layoutForViewportWidth",
        "packColumns",
        "keyColumnPlan",
        "pageContentX",
    ]
    script = (
        "const ShortcutMapLayout = (() => {\n" + "\n".join(lines) + "\nreturn {"
        + ",".join(names) + "}; })();\nconst {"
        + ",".join(names) + "} = ShortcutMapLayout;\n" + expr
    )
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class ShortcutMapLayoutMathTest(unittest.TestCase):
    def test_panel_and_viewport_formulas_match_full_screen_overlay(self):
        out = run_module("""
console.log(JSON.stringify({
  panels: [1280, 1920, 1024, 800, 2560].map(w => Math.round(panelWidth(w) * 1000) / 1000),
  viewports: [1280, 1920, 1024, 800, 2560].map(w => Math.round(listViewportWidth(w) * 1000) / 1000)
}));
""")
        self.assertEqual(out["panels"], [1203.2, 1600, 962.56, 752, 1600])
        self.assertEqual(out["viewports"], [1139.2, 1536, 898.56, 688, 1536])

    def test_1280_uses_two_full_columns_and_1920_uses_three(self):
        out = run_module("""
const metrics = [1280, 1920].map(screen => {
  const viewport = listViewportWidth(screen);
  return Object.assign({screen, viewport}, layoutForViewportWidth(viewport));
});
console.log(JSON.stringify(metrics));
""")
        by_screen = {item["screen"]: item for item in out}
        narrow = by_screen[1280]
        self.assertEqual(narrow["columnsPerPage"], 2)
        self.assertEqual(narrow["columnWidth"], 549)
        self.assertEqual(narrow["pageStep"], 1178)
        self.assertLessEqual(narrow["usedWidth"], narrow["viewport"])
        self.assertEqual(narrow["pageStep"] % (narrow["columnWidth"] + narrow["columnSpacing"]), 0)

        wide = by_screen[1920]
        self.assertEqual(wide["columnsPerPage"], 3)
        self.assertEqual(wide["columnWidth"], 485)
        self.assertEqual(wide["pageStep"], 1575)
        self.assertLessEqual(wide["usedWidth"], wide["viewport"])
        self.assertEqual(wide["pageStep"] % (wide["columnWidth"] + wide["columnSpacing"]), 0)

        self.assertGreater(wide["viewport"] - wide["usedWidth"], -0.001)
        self.assertLess(wide["viewport"] - wide["usedWidth"], wide["columnSpacing"])

    def test_every_supported_width_packs_integer_columns_without_cutting_a_column(self):
        out = run_module("""
const results = [800, 1024, 1280, 1366, 1440, 1600, 1920, 2560].map(screen => {
  const viewport = listViewportWidth(screen);
  return Object.assign({screen, viewport}, layoutForViewportWidth(viewport));
});
console.log(JSON.stringify(results));
""")
        for item in out:
            self.assertGreaterEqual(item["columnsPerPage"], 1, item["screen"])
            self.assertGreater(item["columnWidth"], 0, item["screen"])
            self.assertLessEqual(item["usedWidth"], item["viewport"] + 0.001, item["screen"])
            self.assertLess(item["viewport"] - item["usedWidth"], item["columnSpacing"], item["screen"])
            self.assertEqual(
                item["pageStep"] % (item["columnWidth"] + item["columnSpacing"]),
                0,
                item["screen"],
            )
            self.assertGreaterEqual(item["columnWidth"] * 0.58, 240, item["screen"])

    def test_pack_columns_keeps_every_entry_once_and_inside_the_budget(self):
        out = run_module("""
const sections = [
  {title: "Windows", entries: Array.from({length: 26}, (_, i) => ({key: "Mod+" + i, name: "Window " + i}))},
  {title: "Workspaces", entries: Array.from({length: 9}, (_, i) => ({key: "Mod+Shift+" + i, name: "Workspace " + i}))},
  {title: "System", entries: Array.from({length: 4}, (_, i) => ({key: "Mod+Alt+" + i, name: "System " + i}))}
];
const columns = packColumns(sections, 756);
console.log(JSON.stringify({
  columns,
  entries: columns.flatMap(column => column.flatMap(block => block.entries.map(entry => entry.name)))
}));
""")
        self.assertEqual(out["entries"], [f"Window {i}" for i in range(26)] + [f"Workspace {i}" for i in range(9)] + [f"System {i}" for i in range(4)])
        self.assertGreaterEqual(len(out["columns"]), 3)
        header_blocks = 0
        for column in out["columns"]:
            for block in column:
                self.assertGreaterEqual(len(block["entries"]), 1)
                self.assertLessEqual(block["y"] + block["height"], 756 + 0.001)
                self.assertIn(block["headerHeight"], (0, 56))
                if block["headerHeight"] == 56:
                    header_blocks += 1
            for index in range(1, len(column)):
                self.assertGreaterEqual(column[index]["y"], column[index - 1]["y"] + column[index - 1]["height"])
        self.assertEqual(header_blocks, 3)

        full = run_module("""
const sections = [{title: "Windows", entries: Array.from({length: 30}, (_, i) => ({key: "Mod+" + i, name: "Window " + i}))}];
const columns = packColumns(sections, 489.6);
console.log(JSON.stringify({counts: columns.map(c => c[0].entries.length), heights: columns.map(c => c[0].height)}));
""")
        self.assertEqual(full["counts"], [7, 8, 8, 7])
        self.assertTrue(all(height <= 490 for height in full["heights"]))

    def test_key_column_budget_keeps_long_combos_readable_at_1280_and_1920(self):
        out = run_module("""
const narrow = layoutForViewportWidth(listViewportWidth(1280));
const wide = layoutForViewportWidth(listViewportWidth(1920));
const longest = 387;
console.log(JSON.stringify({
  narrow: keyColumnPlan(narrow.columnWidth, longest),
  wide: keyColumnPlan(wide.columnWidth, longest),
  short: keyColumnPlan(wide.columnWidth, 120),
  tiny: keyColumnPlan(wide.columnWidth, 900)
}));
""")
        self.assertGreaterEqual(out["wide"]["scale"], 0.7)
        self.assertGreaterEqual(out["narrow"]["scale"], 0.8)
        self.assertEqual(out["wide"]["keyWidth"], 281)
        self.assertEqual(out["narrow"]["keyWidth"], 318)
        self.assertGreaterEqual(out["wide"]["nameWidth"], 185)
        self.assertGreaterEqual(out["narrow"]["nameWidth"], 210)
        self.assertEqual(out["short"]["keyWidth"], 120)
        self.assertEqual(out["short"]["scale"], 1)
        self.assertEqual(out["short"]["keyWidth"] + 16 + out["short"]["nameWidth"], 485)
        self.assertLessEqual(out["tiny"]["scale"], 1)
        self.assertGreater(out["tiny"]["scale"], 0)
        self.assertEqual(out["tiny"]["keyWidth"], 281)

        for plan, width in ((out["narrow"], 549), (out["wide"], 485)):
            self.assertEqual(plan["keyWidth"] + 16 + plan["nameWidth"], width)

    def test_keyboard_paging_aligns_column_starts_and_clamps_to_content(self):
        out = run_module("""
const metrics = layoutForViewportWidth(listViewportWidth(1920));
const columns = 7;
const contentWidth = columns * metrics.columnWidth + (columns - 1) * metrics.columnSpacing;
const viewport = listViewportWidth(1920);
const steps = [];
let x = 0;
for (let i = 0; i < 4; ++i) {
  x = pageContentX(x, 1, contentWidth, viewport, metrics.pageStep);
  steps.push(x);
}
const back = pageContentX(steps[steps.length - 1], -1, contentWidth, viewport, metrics.pageStep);
console.log(JSON.stringify({metrics, contentWidth, viewport, steps, back}));
""")
        self.assertEqual(out["contentWidth"], 3635)
        self.assertEqual(out["viewport"], 1536)
        self.assertEqual(out["steps"][0], 1575)
        self.assertEqual(out["steps"][0] % (485 + 40), 0)
        self.assertEqual(out["steps"][1], 2099)
        self.assertEqual(out["steps"][2], 2099)
        self.assertEqual(out["back"], 524)

        even = run_module("""
const metrics = layoutForViewportWidth(listViewportWidth(1920));
const columns = 6;
const contentWidth = columns * metrics.columnWidth + (columns - 1) * metrics.columnSpacing;
const viewport = listViewportWidth(1920);
const x = pageContentX(0, 1, contentWidth, viewport, metrics.pageStep);
console.log(JSON.stringify({contentWidth, viewport, x, end: x + viewport}));
""")
        self.assertEqual(even["x"], even["contentWidth"] - even["viewport"])
        self.assertEqual(even["end"], even["contentWidth"])


class ShortcutMapStaticContractTest(unittest.TestCase):
    def test_map_uses_layout_module_and_integer_columns(self):
        source = MAP.read_text(encoding="utf-8")
        self.assertIn('import "../input/ShortcutMapLayout.js" as ShortcutMapLayout', source)
        self.assertIn("ShortcutMapLayout.layoutForViewportWidth(pages.width)", source)
        self.assertIn("readonly property var columnMetrics: ShortcutMapLayout.layoutForViewportWidth(pages.width)", source)
        self.assertIn("readonly property int columnWidth: Math.max(1, columnMetrics.columnWidth)", source)
        self.assertIn("readonly property real columnSpacing: columnMetrics.columnSpacing", source)
        self.assertIn("readonly property real pageStep: columnMetrics.pageStep", source)
        self.assertNotIn("Math.min(560, width)", source)
        self.assertNotIn("560", source)

    def test_map_packs_sections_and_pages_with_the_model(self):
        source = MAP.read_text(encoding="utf-8")
        self.assertIn("ShortcutMapLayout.packColumns(root.sections, Math.max(120, pages.height - 20))", source)
        self.assertIn("ShortcutMapLayout.pageContentX(contentX, 1, contentWidth, width, pageStep)", source)
        self.assertIn("ShortcutMapLayout.pageContentX(contentX, -1, contentWidth, width, pageStep)", source)
        self.assertIn("orientation: ListView.Horizontal", source)
        self.assertIn("clip: true", source)
        self.assertIn("ScrollBar.horizontal: StyledScrollBar", source)
        self.assertIn("WheelScrollController {", source)
        self.assertIn("Keys.onEscapePressed: root.dismissed()", source)
        self.assertIn("Keys.onRightPressed:", source)
        self.assertIn("Keys.onLeftPressed:", source)

    def test_entry_cells_shrink_long_key_rows_instead_of_clipping(self):
        source = MAP.read_text(encoding="utf-8")
        self.assertIn("ShortcutMapLayout.keyColumnPlan(entryCell.width, keyRow.implicitWidth)", source)
        self.assertIn("Layout.preferredWidth: entryCell.keyPlan.keyWidth", source)
        self.assertIn("scale: entryCell.keyPlan.scale", source)
        self.assertIn("transformOrigin: Item.Left", source)
        self.assertIn("Layout.fillWidth: true", source)
        self.assertIn("maximumLineCount: 2", source)
        self.assertNotIn("entryCell.width * 0.46", source)
        self.assertNotIn("contentWidth: keyRow.width", source)
        self.assertNotIn("contentWidth: keyRow.width", source)
        self.assertNotIn("contentHeight: height", source)
        self.assertIn("ShortcutKeycap {", source)

    def test_wrap_columns_are_fitted_to_the_viewport(self):
        source = MAP.read_text(encoding="utf-8")
        self.assertIn("spacing: columnSpacing", source)
        self.assertIn("width: pages.columnWidth", source)


if __name__ == "__main__":
    unittest.main()
