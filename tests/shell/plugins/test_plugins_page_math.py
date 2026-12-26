import json
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

REPO = REPO_ROOT
SETTINGS = REPO / "shell" / "plugins" / "settings"
MATH = SETTINGS / "PluginsPageMath.js"
PAGE = SETTINGS / "PluginsPage.qml"


def run_plugins(expr):
    lines = MATH.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    names = [
        "localizedText", "availableCategories", "filteredCatalog",
        "settingsRouteForPlugin", "shortCommit", "formatTimestamp",
        "formatOriginSubtext",
    ]
    script = (
        "const PluginsPageMath = (() => {\n" + "\n".join(lines) + "\nreturn {"
        + ",".join(names) + "}; })();\nconst {"
        + ",".join(names) + "} = PluginsPageMath;\n" + expr
    )
    result = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class PluginsPageMathTest(unittest.TestCase):
    def test_localization_categories_and_routes(self):
        out = run_plugins("""
const entries = [
  {category: " tools ", tags: ["ai", " local "], id: "a"},
  {category: "ai", tags: [], id: "b"},
  {category: "", tags: ["tools", "  "], id: "c"}
];
console.log(JSON.stringify({
  localized: [
    localizedText(null, "en"),
    localizedText("plain", "en"),
    localizedText({en: "English", zh: "中文"}, "zh-CN"),
    localizedText({en: "English", zh: "中文"}, "en"),
    localizedText({ja: "日本語", fr: "Français"}, "de"),
    localizedText({}, "en"),
    localizedText(7, "en")
  ],
  categories: availableCategories(entries),
  emptyCategories: availableCategories(null),
  routes: [
    settingsRouteForPlugin([{pluginId: "bar", id: "bar-settings"}, {pluginId: "x", id: "y"}], "x"),
    settingsRouteForPlugin([{pluginId: "bar", id: "bar-settings"}], "missing"),
    settingsRouteForPlugin(null, "x")
  ],
  commits: [shortCommit("1234567890abcdef"), shortCommit("1234567"), shortCommit("  abcdef123  "), shortCommit(null), shortCommit("")],
  timestamps: [formatTimestamp(""), formatTimestamp("not-a-date"), formatTimestamp("2026-12-21T08:05:00")]
}));
""")
        self.assertEqual(out["localized"], ["", "plain", "中文", "English", "日本語", "", ""])
        self.assertEqual(out["categories"], ["ai", "local", "tools"])
        self.assertEqual(out["emptyCategories"], [])
        self.assertEqual(out["routes"], ["y", "", ""])
        self.assertEqual(out["commits"], ["1234567", "1234567", "abcdef1", "", ""])
        self.assertEqual(out["timestamps"][0], "")
        self.assertEqual(out["timestamps"][1], "not-a-date")
        self.assertRegex(out["timestamps"][2], r"^2026-12-21 \d\d:\d\d$")

    def test_catalog_filtering_and_origin_subtext(self):
        out = run_plugins("""
const catalog = [
  {id: "orbit", name: "Orbit", description: {en: "Launcher", zh: "启动器"}, author: "Nyx", repo_slug: "nyxuri/orbit", official: true, installed: true, category: "tools", tags: ["launcher"]},
  {id: "weather", name: "Weather", description: "Weather widget", author: "Nyx", repo_slug: "nyxuri/weather", official: false, installed: false, category: "desktop", tags: ["widget"]},
  {id: "local", name: "Local Tool", description: "Local things", author: "Me", repo_slug: "", official: false, installed: true, category: "tools", tags: []}
];
const pick = list => list.map(e => e.id);
const tr = s => "T:" + s;
console.log(JSON.stringify({
  all: pick(filteredCatalog(catalog, "", "all", "en")),
  official: pick(filteredCatalog(catalog, "", "official", "en")),
  installed: pick(filteredCatalog(catalog, "", "installed", "en")),
  available: pick(filteredCatalog(catalog, "", "available", "en")),
  category: pick(filteredCatalog(catalog, "", "desktop", "en")),
  tag: pick(filteredCatalog(catalog, "", "launcher", "en")),
  queryName: pick(filteredCatalog(catalog, "ORBIT", "all", "en")),
  queryDescZh: pick(filteredCatalog(catalog, "启动器", "all", "zh")),
  queryAuthor: pick(filteredCatalog(catalog, "me", "all", "en")),
  queryRepo: pick(filteredCatalog(catalog, "nyxuri/weather", "all", "en")),
  noMatch: pick(filteredCatalog(catalog, "zzz", "all", "en")),
  origin: [
    formatOriginSubtext({unitId: "u1"}, true, false, true, null, tr),
    formatOriginSubtext({unitId: "u1"}, false, true, true, null, tr),
    formatOriginSubtext({unitId: "u1"}, false, false, true, {repo_slug: "owner/repo", commit: "abcdef123456", subpath: "plugins/x"}, tr),
    formatOriginSubtext({unitId: "u1"}, false, false, false, {local_only: true}, tr),
    formatOriginSubtext({unitId: "u1"}, false, false, true, {is_git: true}, tr),
    formatOriginSubtext({unitId: "u1"}, false, false, true, null, tr)
  ]
}));
""")
        self.assertEqual(out["all"], ["orbit", "weather", "local"])
        self.assertEqual(out["official"], ["orbit"])
        self.assertEqual(out["installed"], ["orbit", "local"])
        self.assertEqual(out["available"], ["weather"])
        self.assertEqual(out["category"], ["weather"])
        self.assertEqual(out["tag"], ["orbit"])
        self.assertEqual(out["queryName"], ["orbit"])
        self.assertEqual(out["queryDescZh"], ["orbit"])
        self.assertEqual(out["queryAuthor"], ["local"])
        self.assertEqual(out["queryRepo"], ["weather"])
        self.assertEqual(out["noMatch"], [])
        self.assertEqual(out["origin"], [
            "T:Applying…",
            "T:Failed (circuit breaker tripped — toggle to retry)",
            "T:Enabled · owner/repo · #plugins/x · abcdef1",
            "T:Disabled · T:Local",
            "T:Enabled · git",
            "T:Enabled",
        ])

    def test_page_delegates_to_math_module(self):
        page = PAGE.read_text(encoding="utf-8")
        self.assertIn('import "PluginsPageMath.js" as PluginsPageMath', page)
        for token in (
            "PluginsPageMath.availableCategories(PluginManagerService.catalogEntries || [])",
            "PluginsPageMath.filteredCatalog(PluginManagerService.catalogEntries || [], root.catalogQuery, root.catalogFilter, I18n.language || \"en\")",
            "return PluginsPageMath.localizedText(value, I18n.language || \"en\");",
            "return PluginsPageMath.settingsRouteForPlugin(PluginRegistry.settingsRoutes || [], unitId);",
            "return PluginsPageMath.shortCommit(sha);",
            "return PluginsPageMath.formatTimestamp(iso);",
            "return PluginsPageMath.formatOriginSubtext(modelData, isPending, isTripped, isEnabled, (PluginManagerService.installedSources || {})[modelData.unitId], text => I18n.tr(text));",
        ):
            self.assertIn(token, page)
        for signature in (
            "function localizedText(value)",
            "function settingsRouteForPlugin(unitId)",
            "function shortCommit(sha)",
            "function formatTimestamp(iso)",
            "function formatOriginSubtext(modelData, isPending, isTripped, isEnabled)",
        ):
            self.assertIn(signature, page)


if __name__ == "__main__":
    unittest.main()
