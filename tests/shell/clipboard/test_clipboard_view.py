import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
PLUGIN = REPO / "shell" / "plugins" / "clipboard"
PARSER = REPO / "shell" / "services" / "input" / "ClipboardParser.js"
VIEW = PLUGIN / "ClipboardView.js"
WINDOW = PLUGIN / "ClipboardWindow.qml"


def load_lib(path):
    lines = path.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    return "\n".join(lines)


def run_view(expr):
    script = load_lib(PARSER) + "\n" + load_lib(VIEW) + "\n" + expr
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class ClipboardViewTest(unittest.TestCase):
    def test_counts_and_effective_category(self):
        out = run_view("""
const source = [
  {id: "p1", isPin: true, preview: "pinned"},
  {id: "1", payloadKind: "image"},
  {id: "2", colorHex: "#abc"},
  {id: "3", textSubtype: "link"},
  {id: "4", textSubtype: "code"},
  {id: "5", payloadKind: "file-list"},
  {id: "6", payloadKind: "text", preview: "plain"}
];
const counts = categoryCounts(source, entryCategory);
console.log(JSON.stringify({
  counts: counts,
  effective: [
    resolveEffectiveCategory("link", counts),
    resolveEffectiveCategory("pinned", counts),
    resolveEffectiveCategory("unknown", counts),
    resolveEffectiveCategory("all", counts)
  ],
  visible: visibleCategories([
    {value: "all"}, {value: "pinned"}, {value: "image"}, {value: "link"}, {value: "code"}, {value: "color"}, {value: "file"}
  ], {pinned: 0, image: 1, link: 1, code: 0, color: 0, file: 0}, "image").map(c => c.value)
}));
""")
        self.assertEqual(out["counts"], {"pinned": 1, "image": 1, "link": 1, "code": 1, "color": 1, "file": 1})
        self.assertEqual(out["effective"], ["link", "pinned", "all", "all"])
        self.assertEqual(out["visible"], ["all", "image", "link"])

    def test_filters_search_and_index_helpers(self):
        out = run_view("""
const source = [
  {id: "1", isPin: true, preview: "Pinned note", searchText: "pinned note"},
  {id: "2", pinned: true, preview: "Pinned history", searchText: "pinned history"},
  {id: "3", payloadKind: "image", preview: "PNG", searchText: "image/png"},
  {id: "4", preview: "Link", searchText: "https://example.com", files: [{name: "doc.pdf"}], mimeType: "text/uri-list"}
];
const pick = list => list.map(e => e.id);
console.log(JSON.stringify({
  all: pick(filterEntries(source, "all", "", entryCategory)),
  pinned: pick(filterEntries(source, "pinned", "", entryCategory)),
  image: pick(filterEntries(source, "image", "", entryCategory)),
  searchMeta: pick(filterEntries(source, "all", "EXAMPLE", entryCategory)),
  searchFileName: pick(filterEntries(source, "all", "doc.pdf", entryCategory)),
  searchMime: pick(filterEntries(source, "all", "png", entryCategory)),
  index: [indexOfEntryId(source, "3"), indexOfEntryId(source, ""), indexOfEntryId(source, "missing")],
  menu: menuIndex(source, "4"),
  restore: [findRestoredIndex(source, "2"), findRestoredIndex(source, "missing"), findRestoredIndex(source, "")],
  clamp: [clampIndex(0, 3), clampIndex(4, -2), clampIndex(4, 9), clampIndex(4, 2)],
  layouts: [nextLayout("notes"), nextLayout("details"), nextLayout("default"), nextLayout("other")],
  cycle: [cycleCategoryValue([{value: "all"}, {value: "image"}, {value: "link"}], "image", 1), cycleCategoryValue([{value: "all"}, {value: "image"}], "missing", -1), cycleCategoryValue([{value: "all"}], "all", 1)]
}));
""")
        self.assertEqual(out["all"], ["1", "2", "3", "4"])
        self.assertEqual(out["pinned"], ["1", "2"])
        self.assertEqual(out["image"], ["3"])
        self.assertEqual(out["searchMeta"], ["4"])
        self.assertEqual(out["searchFileName"], ["4"])
        self.assertEqual(out["searchMime"], ["3"])
        self.assertEqual(out["index"], [2, -1, -1])
        self.assertEqual(out["menu"], 3)
        self.assertEqual(out["restore"], [1, -1, -1])
        self.assertEqual(out["clamp"], [-1, 0, 3, 2])
        self.assertEqual(out["layouts"], ["details", "default", "notes", "notes"])
        self.assertEqual(out["cycle"], ["link", "image", "all"])

    def test_window_delegates_to_view_math(self):
        window = WINDOW.read_text(encoding="utf-8")
        self.assertIn('import "ClipboardView.js" as ClipboardView', window)
        for call in (
            "ClipboardView.indexOfEntryId(root.filteredEntries, id)",
            "ClipboardView.menuIndex(root.filteredEntries, root._menuEntryId)",
            "ClipboardView.nextLayout(root.layoutMode)",
            "ClipboardView.categoryCounts(source, root.entryCategory)",
            "ClipboardView.resolveEffectiveCategory(root.activeCategory, counts)",
            "ClipboardView.filterEntries(source, effectiveCategory, needle, root.entryCategory)",
            "ClipboardView.clampIndex(root.filteredEntries.length, idx)",
            "ClipboardView.cycleCategoryValue(cats, root.activeCategory, delta)",
        ):
            self.assertIn(call, window)
        self.assertNotIn("const counts = {", window)


if __name__ == "__main__":
    unittest.main()
