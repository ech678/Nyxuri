
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import unittest
from tests.shell._pc import read_personalization
from tests.utils import REPO_ROOT as REPO_ROOT_PATH
from tests.shell.bar._bar import bar_file, bar_path, bar_files

REPO_ROOT = str(REPO_ROOT_PATH)
SHELL = os.path.join(REPO_ROOT, "shell")
BAR_DIR = os.path.join(SHELL, "plugins", "bar")
SERVICES_DIR = os.path.join(SHELL, "services")
BAR_SERVICES_DIR = os.path.join(SERVICES_DIR, "bar")
UI_DIR = os.path.join(SHELL, "ui")


def read(path: str) -> str:
    if str(path).endswith("PersonalizationConfig.qml"):
        return read_personalization(path)
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def js_ids(content: str, header: str) -> set[str]:
    """Extract the quoted ids under `var <header> = [ ... ]` in a .pragma
    library JS file (flat string list only)."""
    match = re.search(rf"var {header} = \[(.*?)\];", content, re.S)
    assert match, f"{header} list not found"
    return set(re.findall(r'"([a-zA-Z_][a-zA-Z0-9_]*)"', match.group(1)))


def js_object_keys(content: str, header: str) -> set[str]:
    """Extract top-level keys under `var <header> = { ... }` (one nesting
    level, brace-balanced scan starting inside the opening brace)."""
    match = re.search(rf"var {header} = \{{", content)
    assert match, f"{header} table not found"
    depth = 1
    keys: set[str] = set()
    pos = match.end()
    pattern = re.compile(r"^[ \t]*([a-zA-Z_][a-zA-Z0-9_]*):", re.M)
    while pos < len(content):
        char = content[pos]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                break
        elif char == "\n" and depth == 1:
            line_match = pattern.match(content, pos + 1)
            if line_match:
                keys.add(line_match.group(1))
        pos += 1
    return keys


class RegistryAlignmentTest(unittest.TestCase):
    """Adding a widget is exactly three code registrations plus the D4b
    options-page map (four id-bearing surfaces), and the id sets cannot
    drift apart."""

    @classmethod
    def setUpClass(cls):
        cls.defaults = read(os.path.join(BAR_SERVICES_DIR, "BarWidgetDefaults.js"))
        cls.catalog = read(os.path.join(UI_DIR, "BarWidgetCatalog.qml"))
        cls.files = read(bar_file("BarWidgetFiles.js"))
        cls.ids = js_ids(cls.defaults, "IDS")
        cls.defaults_keys = js_object_keys(cls.defaults, "DEFAULTS")
        cls.catalog_ids = set(re.findall(r'id: "([a-zA-Z_][a-zA-Z0-9_]*)"', cls.catalog))
        cls.files_keys = js_object_keys(cls.files, "FILES")

    def test_id_sets_identical(self):
        self.assertTrue(self.ids, "IDS list is empty")
        self.assertEqual(self.ids, self.catalog_ids,
                         "ui/BarWidgetCatalog.qml ids diverge from BarWidgetDefaults.IDS")
        self.assertEqual(self.ids, self.files_keys,
                         "plugins/bar/common/lib/BarWidgetFiles.js ids diverge from BarWidgetDefaults.IDS")

    def test_defaults_cover_every_widget(self):
        # CONTAINER_IDS ("capsuleGroup") also has a DEFAULTS table alongside every active widget ID.
        self.assertEqual(self.ids | {"capsuleGroup"}, self.defaults_keys,
                         "every widget id needs a DEFAULTS entry (empty table is fine)")

    def test_whitelist_is_derived_not_duplicated(self):
        pc = read(os.path.join(SERVICES_DIR, "PersonalizationConfig.qml"))
        self.assertIn("BarWidgetDefaults.isKnownId", pc,
                      "lane normalization must resolve ids through BarWidgetDefaults")
        self.assertNotIn("barComponentIds", pc)

    def test_canonical_ids_and_spacer_exist_without_legacy_aliases(self):
        for stale in ("LEGACY_ID_ALIASES", "LEGACY_BUNDLED_IDS", "canonicalId",
                      "expandLegacyBundledMembers"):
            self.assertNotIn(stale, self.defaults)
        self.assertIn("spacer", self.ids)
        self.assertIn('spacer: "widgets/controls/Spacer.qml"', self.files)
        self.assertTrue(os.path.exists(bar_file("Spacer.qml")))

    def test_singleton_list_covers_island(self):
        singletons = js_ids(self.defaults, "SINGLETON_IDS")
        self.assertEqual(singletons, {"island"})


class FallbackChainTest(unittest.TestCase):
    """The single option() entry point and the injection protocol."""

    def test_option_implements_three_layers(self):
        defaults = read(os.path.join(BAR_SERVICES_DIR, "BarWidgetDefaults.js"))
        self.assertIn("function option(widgetId, entry, key)", defaults)
        # Layer order: entry overrides -> widget defaults -> common fallback.
        self.assertLess(defaults.index("entry.overrides[key] !== undefined"),
                        defaults.index("DEFAULTS[widgetId]"))
        self.assertLess(defaults.index("DEFAULTS[widgetId]"),
                        defaults.index("COMMON_DEFAULTS[key]"))

    def test_spacer_consumes_the_injection_protocol(self):
        spacer = read(bar_file("Spacer.qml"))
        self.assertIn("property var widgetEntry: null", spacer)
        self.assertIn('BarWidgetDefaults.option("spacer", root.widgetEntry, "size")', spacer)
        self.assertNotIn("PersonalizationConfig", spacer,
                         "a widget must not read the store directly")

    def test_hosts_inject_entries(self):
        # D4g: one host file serves both orientations.
        engine = read(bar_file("BarLayoutEngine.js"))
        for name in ("BarContent.qml",):
            content = read(bar_file(name))
            self.assertIn("widgetEntry: modelData", content, name)
            # Disabled entries are not instantiated at all.
            self.assertIn("return BarLayoutEngine.filterLayout(entries, root);", content, name)
        self.assertIn("entry.enabled !== false", engine)

    def test_bar_capsule_carries_the_entry(self):
        capsule = read(bar_file("BarCapsule.qml"))
        self.assertIn("property var widgetEntry: null", capsule)
        self.assertIn("function applyContext(item, entry)", capsule)
        self.assertIn("item.widgetEntry !== undefined", capsule)

class BarConfigsSchemaTest(unittest.TestCase):
    """barConfigs truth, derived views and entry-granular mutations."""

    @classmethod
    def setUpClass(cls):
        cls.pc = read(os.path.join(SERVICES_DIR, "PersonalizationConfig.qml"))

    def test_single_truth_with_derived_views(self):
        self.assertIn("property var barConfigs: root.defaultBarConfigs()", self.pc)
        self.assertIn('readonly property var barLayoutLeft: PersonalizationBar.laneIds("left")', self.pc)
        self.assertIn('readonly property var barLayoutEntriesLeft: root.laneEntries("left")', self.pc)
        # D4e: the island scan spans every bar entry (the island lives on
        # exactly one bar, whichever it is).
        self.assertIn('readonly property bool islandInLayout: root.anyBarUsesWidget("island")', self.pc)
        self.assertNotIn("property var barLeadingComponents", self.pc)
        self.assertNotIn("property var barTrailingComponents", self.pc)

    def test_normalize_accepts_strings_and_objects(self):
        self.assertIn("raw.widgetId !== undefined ? raw.widgetId : raw.id", self.pc)
        self.assertIn("raw.enabled !== false", self.pc)
        self.assertIn("overrides", self.pc)
        # Singleton dedupe during normalize, duplicates otherwise legal.
        self.assertIn("SINGLETON_IDS.indexOf(normalizedId) !== -1", self.pc)

    def test_entry_mutations_exist(self):
        for fn in ("function setBarLaneEntries(zone, entries)",
                   "function setBarEntryEnabled(uid, enabled)",
                   "function setBarEntryOverride(uid, key, value)",
                   "function addBarEntry(zone, widgetId, index, targetGroupUid)",
                   "function moveBarEntry(uid, zone, index, targetGroupUid)",
                   "function removeBarEntry(uid)",
                   "function toggleBarEntryEnabled(uid)"):
            self.assertIn(fn, self.pc)

    def test_mutations_clone_reassign_notify_once(self):
        self.assertIn("function withBarConfigs(mutator)", self.pc)
        self.assertIn("root.barConfigs = next", self.pc)

    def test_uid_session_scoped_never_persisted(self):
        # serializeBarEntry builds the persisted shape; the entry envelope
        # (uid) must not leak into it.
        norm = read(os.path.join(SERVICES_DIR, "personalization", "PersonalizationBarNormalize.js"))
        body = norm[norm.index("function serializeBarEntry(entry)"):]
        body = body[:body.index("\nfunction ")]
        self.assertNotIn("uid", body)


class MinimalWriteTest(unittest.TestCase):
    """The [bar] section only carries deviations."""

    @classmethod
    def setUpClass(cls):
        cls.pc = read(os.path.join(SERVICES_DIR, "PersonalizationConfig.qml"))

    def test_diff_pipeline_present(self):
        for fn in ("function barSectionJson()",
                   "function barSectionRaw()",
                   "function barSectionDefaults()",
                   "function diffSparseSection(value, defaults)",
                   "function sparseBarConfigs()"):
            self.assertIn(fn, self.pc)

    def test_default_equal_entries_collapse_to_strings(self):
        body = self.pc[self.pc.index("function serializeBarEntry"):]
        body = body[:body.index("\n    function ")]
        self.assertIn("return entry.widgetId;", body)

    def test_all_default_bar_section_disappears(self):
        # D4g 批四 fix: toJson keeps the section object (possibly `{}`) so
        # updateSections' merge-overwrite actually clears a section that
        # became all-default; the file contract lives at the boundary —
        # saveNow drops emptied sections before stringify.
        self.assertNotIn("delete json.bar", self.pc,
                         "the key delete lost the section-clearing race with the merge")
        config_service = read(os.path.join(SERVICES_DIR, "ConfigService.qml"))
        self.assertIn("function saveNow", config_service)
        self.assertIn("Object.keys(value).length === 0", config_service)

    def test_config_version_written(self):
        self.assertIn('"configVersion": ConfigService.schemaVersion', self.pc)


class SchemaFreezeTest(unittest.TestCase):

    @classmethod
    def setUpClass(cls):
        cls.config_service = read(os.path.join(SERVICES_DIR, "ConfigService.qml"))
        cls.pc = read(os.path.join(SERVICES_DIR, "PersonalizationConfig.qml"))

    def test_migration_chain_is_gone(self):
        self.assertFalse(os.path.exists(os.path.join(SERVICES_DIR, "ConfigMigrations.js")))
        self.assertNotIn("ConfigMigrations", self.config_service)
        self.assertNotIn("ConfigMigrations", self.pc)
        for stale in ("migrateConfig", "configVersionDirty", "resolveBarLayouts",
                      "normalizedBarLayoutIds"):
            self.assertNotIn(stale, self.pc)

    def test_current_schema_written(self):
        self.assertIn("readonly property int schemaVersion: 8", self.config_service)
        self.assertIn("nyxuri-config-schema: \" + root.schemaVersion", self.config_service)
        self.assertIn('"configVersion": ConfigService.schemaVersion', self.pc)

    def test_load_reads_parsed_tree_directly(self):
        self.assertIn("function loadFromObject(parsed) {\n        const source = configSection(parsed);", self.pc)
        self.assertNotIn("migrateConfig(parsed", self.pc)

    def test_retired_ids_are_not_recognized_or_aliased(self):
        if not shutil.which("node"):
            self.skipTest("node required for JS engine regression")
        defaults = os.path.join(BAR_SERVICES_DIR, "BarWidgetDefaults.js")
        script = (
            "const fs = require('fs');"
            "const src = fs.readFileSync(process.argv[1], 'utf8').replace(/^\\.pragma[^\\n]*\\n/, '');"
            "eval(src);"
            "console.log(JSON.stringify({"
            "known: ['clock','tray','separator','spacer','capsuleGroup'].map(id => isKnownId(id)),"
            "retired: ['systemIcons','systemMonitor','utilButtons','quickSettings','divisor','divider','clockWidget','sysTray','resources','batteryIndicator','dynamicIsland'].map(id => isKnownId(id)),"
            "canonicalId: typeof canonicalId,"
            "legacyAliases: typeof LEGACY_ID_ALIASES"
            "}));"
        )
        result = subprocess.run(["node", "-e", script, defaults], capture_output=True, text=True, check=True)
        data = json.loads(result.stdout)
        self.assertTrue(all(data["known"]), data)
        self.assertFalse(any(data["retired"]), data)
        self.assertEqual(data["canonicalId"], "undefined")
        self.assertEqual(data["legacyAliases"], "undefined")


class CatalogConsumersTest(unittest.TestCase):
    """The settings surfaces consume the unified catalog (D4e e4 list editor)."""

    def test_card_uses_catalog_and_entries(self):
        modules = read(bar_file("BarModulesSection.qml"))
        grid = read(bar_file("BarSectionGrid.qml"))
        self.assertIn("widgetCatalog: BarWidgetRegistry", modules)
        self.assertNotIn("BarWidgetCatalog {", modules)
        self.assertIn("PersonalizationConfig.barLayoutEntriesLeft", grid)
        self.assertNotIn("PersonalizationConfig.barComponentOptions", modules)
        picker = read(bar_file("BarWidgetPickerPopup.qml"))
        self.assertIn("BarWidgetRegistry.options()", picker)

    def test_field_supports_entries_and_enabled_toggle(self):
        section = read(bar_file("BarSectionGrid.qml"))
        self.assertIn("signal configureRequested(string uid)", section)
        self.assertIn("PersonalizationConfig.toggleBarEntryEnabled(", section)
        self.assertIn("PersonalizationConfig.removeBarEntry(", section)

    def test_coordinator_drags_by_uid(self):
        modules = read(bar_file("BarModulesSection.qml"))
        self.assertIn("property string dragUid:", modules)
        self.assertIn("PersonalizationConfig.moveBarEntry(uid, zone, index, groupUid)", modules)

    def test_catalog_labels_lazy_translated(self):
        catalog = read(os.path.join(UI_DIR, "BarWidgetCatalog.qml"))
        # Untranslated literals + displayName() resolution (dictionary loads
        # after construction).
        self.assertIn('label: "Clock"', catalog)
        self.assertIn("function displayName(entry)", catalog)
        self.assertIn("return I18n.tr(entry.label)", catalog)


class ProbeSurfaceTest(unittest.TestCase):
    """The runtime probe exposes the D4a evidence (drove by
    test_bar_runtime's full run; the global ok gate includes d4a)."""

    def test_probe_functions_registered(self):
        probe = read(os.path.join(SHELL, "scripts", "dev", "probe-bar.qml"))
        for fn in ("function d4aEntriesSet(scene: string): string",
                   "function d4aEntriesDump(): string",
                   "function d4aSingletons(): string",
                   "function d4aPersistence(): string"):
            self.assertIn(fn, probe)
        self.assertNotIn("ConfigMigrations", probe)

    def test_probe_reports_widget_ids_in_lanes(self):
        probe = read(os.path.join(SHELL, "scripts", "dev", "probe-bar.sh"))
        self.assertIn('"d4a": {', probe)
        self.assertIn("d4a_ok ", probe, "the global ok gate must include the d4a evidence")


if __name__ == "__main__":
    unittest.main()
