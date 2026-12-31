import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
SETTINGS = REPO / "shell" / "plugins" / "settings" / "sections"
MATH = SETTINGS / "TemplateGridSectionMath.js"
SECTION = SETTINGS / "TemplateGridSection.qml"


def run_grid(expr):
    lines = MATH.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    names = [
        "deriveTemplateId", "shortPath", "categoryLabel", "isEntryActive",
        "isEntryRendering", "entryTooltip", "entrySubtitle",
    ]
    script = (
        "const TemplateGridSectionMath = (() => {\n" + "\n".join(lines) + "\nreturn {"
        + ",".join(names) + "}; })();\nconst {"
        + ",".join(names) + "} = TemplateGridSectionMath;\n" + expr
    )
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class TemplateGridSectionMathTest(unittest.TestCase):
    def test_ids_paths_and_labels(self):
        out = run_grid("""
const tr = s => "T:" + s;
console.log(JSON.stringify({
  ids: [
    deriveTemplateId("/home/me/.config/matugen/templates/my template.conf"),
    deriveTemplateId("foo.bar.baz"),
    deriveTemplateId("simple"),
    deriveTemplateId("/dir/"),
    deriveTemplateId(""),
    deriveTemplateId(null),
    deriveTemplateId("a-b_c.d.json")
  ],
  paths: [
    shortPath("/home/me/file.conf", "/home/me"),
    shortPath("/home/me", "/home/me"),
    shortPath("/other/file.conf", "/home/me"),
    shortPath("", "/home/me"),
    shortPath("/home/me/file.conf", ""),
    shortPath(undefined, "/home/me")
  ],
  labels: ["", "terminal", "audio", "editor", "launcher", "system", "compositor", "input", "browser", "user", "weird"].map(c => categoryLabel(c, tr))
}));
""")
        self.assertEqual(out["ids"], [
            "my-template", "foo.bar", "simple", "", "", "", "a-b_c.d",
        ])
        self.assertEqual(out["paths"], [
            "~/file.conf", "/home/me", "/other/file.conf", "", "/home/me/file.conf", "",
        ])
        self.assertEqual(out["labels"], [
            "T:All", "T:Terminal", "T:Audio", "T:Editor", "T:Launcher",
            "T:System", "T:Compositor", "T:Input", "T:Browser", "T:User templates", "T:Other",
        ])

    def test_entry_state_tooltips_and_subtitles(self):
        out = run_grid("""
const tr = s => "T:" + s;
const enabled = {a: true, b: false};
const enabledFn = id => enabled[id] === true;
const sp = p => "~/" + String(p || "").split("/").pop();
const cat = c => "C:" + c;
const base = {valid: true, compositorSupported: true, compositor: "niri", memberIds: ["a"], category: "terminal", outputPaths: ["/home/me/out.conf"], renderError: "", error: "", origin: "builtin", primaryOutput: "/home/me/primary.conf"};
const entry = over => Object.assign({}, base, over);
const opts = e => ({isRendering: isEntryRendering(e, "rendering-id"), translate: tr, shortPath: sp, categoryLabel: cat});
console.log(JSON.stringify({
  active: [
    isEntryActive(null, enabledFn),
    isEntryActive(entry({valid: false}), enabledFn),
    isEntryActive(entry({memberIds: []}), enabledFn),
    isEntryActive(entry({memberIds: ["a"]}), enabledFn),
    isEntryActive(entry({memberIds: ["a", "b"]}), enabledFn),
    isEntryActive(entry({memberIds: ["b"]}), enabledFn)
  ],
  rendering: [
    isEntryRendering(null, "rendering-id"),
    isEntryRendering(entry({}), ""),
    isEntryRendering(entry({memberIds: ["a", "rendering-id"]}), "rendering-id"),
    isEntryRendering(entry({}), "rendering-id")
  ],
  tooltips: [
    entryTooltip(null, sp, tr),
    entryTooltip(entry({}), sp, tr),
    entryTooltip(entry({outputPaths: [], description: "Desc"}), sp, tr),
    entryTooltip(entry({outputPaths: [], description: "Desc", compositorSupported: false}), sp, tr),
    entryTooltip(entry({renderError: "Boom"}), sp, tr),
    entryTooltip(entry({valid: false, error: "Missing"}), sp, tr)
  ],
  subtitles: [
    entrySubtitle(entry({memberIds: ["rendering-id"]}), opts(entry({memberIds: ["rendering-id"]}))),
    entrySubtitle(entry({renderError: "Boom"}), opts(entry({}))),
    entrySubtitle(entry({valid: false}), opts(entry({}))),
    entrySubtitle(entry({compositorSupported: false}), opts(entry({}))),
    entrySubtitle(entry({compositorSupported: false, compositor: ""}), opts(entry({}))),
    entrySubtitle(entry({origin: "user"}), opts(entry({}))),
    entrySubtitle(entry({memberIds: ["a", "b"]}), opts(entry({}))),
    entrySubtitle(entry({category: "audio"}), opts(entry({})))
  ]
}));
""")
        self.assertEqual(out["active"], [False, False, False, True, False, False])
        self.assertEqual(out["rendering"], [False, False, True, False])
        self.assertEqual(out["tooltips"], [
            "", "~/out.conf", "Desc",
            "Desc\nT:Compositor: niri", "~/out.conf\nBoom", "~/out.conf\nMissing",
        ])
        self.assertEqual(out["subtitles"], [
            "T:Rendering…", "T:Render failed", "T:Missing file",
            "niri", "T:Unavailable", "~/primary.conf",
            "T:%1 files".replace("%1", "2"), "C:audio",
        ])

    def test_section_delegates_to_math_module(self):
        section = SECTION.read_text(encoding="utf-8")
        self.assertIn('import "TemplateGridSectionMath.js" as TemplateGridSectionMath', section)
        for call in (
            "return TemplateGridSectionMath.deriveTemplateId(path);",
            "return TemplateGridSectionMath.shortPath(path, Paths.homeDir);",
            "return TemplateGridSectionMath.categoryLabel(category, text => I18n.tr(text));",
            "return TemplateGridSectionMath.isEntryActive(entry, id => PersonalizationConfig.isMatugenTemplateEnabled(id));",
            "return TemplateGridSectionMath.isEntryRendering(entry, TemplateService.renderingId);",
            "return TemplateGridSectionMath.entryTooltip(entry, path => root.shortPath(path), text => I18n.tr(text));",
            "return TemplateGridSectionMath.entrySubtitle(entry, {",
        ):
            self.assertIn(call, section)

    def test_template_search_is_aliased_to_the_search_bar(self):
        section = SECTION.read_text(encoding="utf-8")
        self.assertIn("readonly property alias searchText: templateSearch.text", section)
        self.assertIn("id: templateSearch", section)
        self.assertIn("templateSearch.clear();", section)
        self.assertIn("const query = root.searchText.toLowerCase().trim();", section)
        self.assertNotRegex(section, r"(?m)^\s*text:\s*root\.searchText\s*$")
        self.assertNotIn("onTextChanged: root.searchText = text", section)


if __name__ == "__main__":
    unittest.main()
