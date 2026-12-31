"""S0-2 plugin manifest & microkernel closure contracts.

The PluginRegistry reads every shell/plugins/<domain>/manifest.toml at runtime
and derives the mount rows, switch rows, settings schema and searchable
actions from it — the hand-written host mirror (UnitCatalog.qml) is retired.
These tests weld the declarations to the blueprint tree and to the kernel's
event loop:

  - manifest id == root-derived registry id (the engine validator is the one truth)
  - kinds stay inside the six geometric slots (+ service); ui kinds get entry points
  - every shell plugin keeps one explicit label and a unique stacking order
  - the host instantiates zero units by name (PluginRegistry.units is the model)
  - entry points load as file:// URLs; the qs.plugins.* preheat list is gone
  - the bridge's `unit reload` event lands on a real IpcHandler
  - StateProjection is a read-only projection defaulting to enabled
"""

import json
import os
import re
import shutil
import subprocess
import tomllib
import unittest
from pathlib import Path

from nyxuri.deploy import manifest as engine_manifest
from tests.utils import REPO_ROOT as REPO_ROOT_PATH

REPO_ROOT = str(REPO_ROOT_PATH)
SHELL_DIR = os.path.join(REPO_ROOT, "shell")
PLUGINS_DIR = os.path.join(SHELL_DIR, "plugins")

FIVE_SLOTS = {"edge", "overlay", "drawer", "surface:desktop", "popup:notification"}
SHELL_KINDS = FIVE_SLOTS | {"service"}

UNIT_COMPONENTS = [
    "Bar {", "DockHost {", "Island {", "NotificationPopupHost {", "LauncherHost {",
    "Lock {", "SessionHost {", "SettingsHost {", "SidebarHostWindow {",
    "RegionSelector {", "WallpaperBackground {", "DesktopCardHost {",
]


def read(*parts):
    with open(os.path.join(SHELL_DIR, *parts), "r", encoding="utf-8") as f:
        return f.read()


def plugin_dirs():
    return sorted(d for d in os.listdir(PLUGINS_DIR)
                  if os.path.isdir(os.path.join(PLUGINS_DIR, d))
                  and d != "__pycache__")


class TestPluginManifestSync(unittest.TestCase):
    """Every blueprint declares itself; the engine parser is the one validator."""

    def test_every_plugin_ships_a_new_form_manifest(self):
        for domain in plugin_dirs():
            with self.subTest(plugin=domain):
                m = engine_manifest.load_manifest(
                    Path(PLUGINS_DIR) / domain, namespace="shell.")
                self.assertEqual(m.id, f"shell.{domain}")

    def test_kinds_stay_inside_the_slot_taxonomy(self):
        for domain in plugin_dirs():
            m = engine_manifest.load_manifest(
                Path(PLUGINS_DIR) / domain, namespace="shell.")
            for kind in m.kinds:
                self.assertIn(kind, SHELL_KINDS,
                              f"shell.{domain} declares unknown kind {kind}")

    def test_labels_and_stacking_orders_are_explicit(self):
        orders = {}
        for domain in plugin_dirs():
            m = engine_manifest.load_manifest(
                Path(PLUGINS_DIR) / domain, namespace="shell.")
            self.assertTrue(m.label, f"shell.{domain} must carry a label")
            self.assertNotIn(m.order, orders,
                             f"shell.{domain} and shell.{orders.get(m.order)} share order {m.order}")
            orders[m.order] = domain

    def test_entry_points_land_on_real_qml_roots(self):
        for domain in plugin_dirs():
            m = engine_manifest.load_manifest(
                Path(PLUGINS_DIR) / domain, namespace="shell.")
            self.assertTrue(m.entry_points, f"shell.{domain} declares no entry point")
            for kind, rel in m.entry_points.items():
                self.assertTrue(rel.endswith(".qml"))
                self.assertTrue(os.path.isfile(os.path.join(PLUGINS_DIR, domain, rel)),
                                f"missing entry point for shell.{domain}: {rel}")


class TestHostClosure(unittest.TestCase):
    """Microkernel closure: the host assembles, plugins own themselves."""

    def test_app_shell_instantiates_no_unit(self):
        app = read("shell.qml")
        for component in UNIT_COMPONENTS:
            self.assertNotIn(component, app,
                             f"shell.qml must not instantiate unit component: {component}")

    def test_slothost_is_the_only_loader_and_rides_the_registry(self):
        slot = read("shell.qml")
        self.assertIn("Repeater", slot)
        self.assertIn("PluginRegistry.units", slot)
        self.assertIn("StateProjection.isEnabledUnit(unit.unitId)", slot)
        # Cold-start gate: nothing mounts before the ledger's first absorb —
        # a disabled unit never flash-mounts (S1-3 probe find).
        self.assertIn("StateProjection.primed && root.slotActive(modelData)", slot)
        self.assertIn("source: modelData.entryUrl", slot)
        # The safety rule: a held session lock is never torn down mid-lock.
        self.assertIn("ActionGateway.unitProtected(unit.unitId)", slot)
        self.assertNotIn('unit.unitId === "shell.lock"', slot)
        # Slot arbitration is kind-keyed (S1-3 seating rule): a third-party
        # popup:notification host yields to island exactly like the
        # first-party one.
        self.assertIn('unit.kind === "popup:notification"', slot)

    def test_lock_protection_is_a_shared_gateway_predicate(self):
        slot = read("shell.qml")
        self.assertIn("ActionGateway.unitProtected(unit.unitId)", slot)
        self.assertIn("ActionGateway.lockEngaged", slot)
        control = read("services", "UnitControlService.qml")
        self.assertIn("return !ActionGateway.unitProtected(unitId);", control)
        self.assertNotIn('"shell.lock"', control)
        gateway = read("services", "ActionGateway.qml")
        for token in (
            'readonly property string lockUnitId: "shell.lock"',
            "readonly property bool lockEngaged: root.sessionLocker ? root.sessionLocker.active : false",
            "function unitProtected(unitId)",
            'return root.lockEngaged && String(unitId || "") === root.lockUnitId;',
        ):
            self.assertIn(token, gateway)
        self.assertIn("UnitControlService.canToggle(", read("plugins", "settings", "PluginBuiltinRow.qml"))

    def test_slothost_carries_no_preheat_imports(self):
        """loader-form.md: the preheat list retires with the registry. Plugin
        pools are never imported by the startup closure again — plugins speak
        relative imports (rules 2/3), shared layers are guaranteed by shell.qml."""
        slot = read("shell.qml")
        self.assertNotIn("import qs.plugins", slot)
        self.assertNotIn("import qs.app", slot)

    def test_shell_root_guarantees_the_shared_layer_pools(self):
        root = read("shell.qml")
        for module in ("qs.commons", "qs.commons.cards", "qs.commons.i18n",
                       "qs.services", "qs.services.cards", "qs.ui",
                       "qs.ui.m3", "qs.ui.preferences", "qs.ui.legacy"):
            self.assertIn(f"import {module}", root,
                          f"shell.qml must import {module} (loader-form rule 3)")

    def test_registry_resolves_entry_points_as_file_urls(self):
        helper = read("services", "plugins", "PluginManifest.js")
        self.assertIn('"file://"', helper)
        registry = read("services", "PluginRegistry.qml")
        self.assertIn("Manifest.validate", registry)
        self.assertIn("entryUrl: record.entryUrls[kind]", registry)

    def test_schema_routes_render_through_the_generic_page(self):
        # S0-3b: routes with `controls` carry no sourceUrl; the aggregator
        # loads its generic atom page and injects the route id.
        window = read("plugins", "settings", "ControlCenterWindow.qml")
        self.assertIn("SchemaSettingsPage.qml", window,
                      "schema routes must land on the generic renderer")
        host = read("plugins", "settings", "SettingsPageHost.qml")
        self.assertIn("item.settingsRoute = pageLayer.route", host,
                      "the page host must inject the route id")
        self.assertIn("pageLoader.route = page ? String(page.id || \"\") : \"\"", window,
                      "the aggregator must forward the active route to the page host")
        page = read("plugins", "settings", "SchemaSettingsPage.qml")
        for atom in ("PreferenceToggle", "PreferenceSelect", "PreferenceSlider",
                     "PreferenceStepper", "PreferenceInput"):
            self.assertIn(atom, page, f"the schema renderer must use {atom}")
        self.assertIn("PluginSettings.setValue", page,
                      "schema values persist through the host store")
        helper = read("services", "plugins", "PluginManifest.js")
        self.assertIn('entry.controls !== undefined', helper,
                      "the registry must route controls entries as routes, not anchors")

    def test_unit_roots_self_register_on_gateway(self):
        expectations = {
            os.path.join("plugins", "lock", "Lock.qml"): (
                'ActionGateway.registerHost("sessionLocker", root, "shell.lock")',
                'ActionGateway.unregisterHost("sessionLocker", root, "shell.lock")',
            ),
            os.path.join("plugins", "settings", "SettingsHost.qml"):
                (
                    'ActionGateway.registerHost("settingsHost", root, "shell.settings")',
                    'ActionGateway.unregisterHost("settingsHost", root, "shell.settings")',
                ),
            os.path.join("plugins", "sidebars", "SidebarHostWindow.qml"):
                (
                    'ActionGateway.registerHost("sidebarHost", root, "shell.sidebars")',
                    'ActionGateway.unregisterHost("sidebarHost", root, "shell.sidebars")',
                ),
            os.path.join("plugins", "bar", "island", "DynamicIsland.qml"):
                (
                    'ActionGateway.registerHost("islandHost", root, "shell.bar")',
                    'ActionGateway.unregisterHost("islandHost", root, "shell.bar")',
                ),
        }
        for rel, markers in expectations.items():
            content = read(*rel.split(os.sep))
            for marker in markers:
                self.assertIn(marker, content, f"unit root must self-register: {rel}")


class TestEventLoop(unittest.TestCase):
    """One event, one channel, one projection."""

    def test_bridge_delivers_over_quickshell_ipc(self):
        bridge = os.path.join(REPO_ROOT, "nyxuri", "host", "shell.py")
        with open(bridge, "r", encoding="utf-8") as f:
            content = f.read()
        self.assertIn('_ipc_call_direct(shell_dir, ["unit", "reload"], timeout=1.5)', content)

    def test_shell_handles_the_unit_event(self):
        app = read("shell.qml")
        self.assertIn('target: "unit"', app)
        self.assertIn("StateProjection.reload()", app)

    def test_projection_is_readonly_and_defaults_enabled(self):
        proj = read("services", "StateProjection.qml")
        self.assertIn('Paths.stateHome + "/state.json"', proj)
        self.assertIn("watchChanges: false", proj,
                      "reload happens on the unit-changed event only")
        self.assertIn('record.state === "enabled"', proj)
        self.assertIn("return true;", proj, "no ledger record must project as enabled")
        self.assertIn("primed", proj, "assembly waits for the first absorb")
        # The ledger's top-level key is `plugins` (R0-1); the retired `units`
        # key silently blanked the projection (S1-3 probe find).
        self.assertIn("parsed.plugins", proj)
        self.assertNotIn("parsed.units", proj)
        self.assertNotIn("setText", proj, "the shell never writes the ledger")

    def test_switches_route_through_the_kernel_verb(self):
        control = read("services", "UnitControlService.qml")
        self.assertIn('Paths.binHome + "/nyxuri"', control)
        # The full ledger key travels with the row: "shell.<domain>" for
        # first-party units, the reverse-DNS id for third-party plugins.
        self.assertIn('enable ? "on" : "off", unitId]', control)
        self.assertNotIn("state.json", control,
                         "no shell-side ledger writes, ever")


class TestSingletonRegistration(unittest.TestCase):
    """qmldir is the singleton registry (loader-form rule 2 addendum, S0-2 实机教训).

    A `pragma Singleton` file resolved through implicit or relative types
    WITHOUT a qmldir `singleton` registration yields a husk object — every
    method call dies with "TypeError: Property 'x' of object Y is not a
    function". The registry form is the only supported singleton shape in
    plugin directories; the weld below keeps file and registry in lockstep.
    """

    def _singletons(self):
        found = {}
        for base, dirs, files in os.walk(PLUGINS_DIR):
            dirs[:] = [d for d in dirs if d != "__pycache__"]
            for name in files:
                if not name.endswith(".qml"):
                    continue
                path = os.path.join(base, name)
                with open(path, "r", encoding="utf-8") as f:
                    head = f.read(512)
                if "pragma Singleton" in head:
                    found.setdefault(base, []).append(name)
        return found

    def test_every_pragma_singleton_is_registered(self):
        for base, names in self._singletons().items():
            qmldir = os.path.join(base, "qmldir")
            with open(qmldir, "r", encoding="utf-8") as f:
                lines = {line.strip() for line in f if line.strip()}
            for name in names:
                stem = name[:-4]
                entry = f"singleton {stem} 1.0 {name}"
                self.assertIn(entry, lines,
                              f"{base} must register its singleton: {entry}")

    def test_qmldir_lists_only_real_singletons(self):
        singletons = self._singletons()
        for base, dirs, files in os.walk(PLUGINS_DIR):
            dirs[:] = [d for d in dirs if d != "__pycache__"]
            if "qmldir" not in files:
                continue
            with open(os.path.join(base, "qmldir"), "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if not line or line.startswith("#"):
                        continue
                    # the singleton registry is the qmldir's only job:
                    # plain types keep implicit resolution, no type lists
                    self.assertTrue(line.startswith("singleton "),
                                    f"{base}/qmldir must stay a singleton-only registry: {line}")
                    name = line.split()[3] if len(line.split()) >= 4 else ""
                    self.assertIn(name, singletons.get(base, []),
                                  f"{base}/qmldir registers a non-singleton file: {name}")


class TestThirdPartyHeart(unittest.TestCase):
    """S1-3: the Omarchy heart, physically copied (commit c91fc6a) then trimmed.

    The guard is two-sided, auditable against the baseline diff. Organs: the
    process-guard trio, the segmented stream parser and the startup chain
    must stay in the file — losing them would be a residual stub, not a
    Fork & Trim. Scars: the shell.json switch and bar-layout machinery must
    stay gone — the ledger is the single switch truth and the registry is a
    read-only projection (unit-model.md §6).
    """

    ORGANS = [
        "scanProcess", "watcherReaper", "localPluginWatcher",
        "localPluginWatcherRestart", "parseScanOutput", "ensureUserDir",
        "reapOrphanedPluginWatchers", "localPluginIdForPath", "localPluginChanged",
        "pluginsChanged", "scanFinished", "pluginLoadFailed", "rescan",
    ]

    SCARS = [
        "shell.json", "shellConfigProvider", "shellConfigMutator", "setEnabled",
        "disabledPlugins", "canonicalWidgetId", "barSections", "Util.",
        "stampHostCapabilities", "trustedCapabilities", "moveBarEntry",
        "putBarWidget", "manifest.json",
    ]

    def test_heart_organs_survived_the_trim(self):
        heart = read("services", "PluginRegistry.qml")
        for organ in self.ORGANS:
            self.assertIn(organ, heart, f"heart organ missing: {organ}")

    def test_shell_json_machinery_stays_gone(self):
        heart = read("services", "PluginRegistry.qml")
        # The guard audits code, not prose — the trim-map comment names what
        # was cut on purpose.
        code = "\n".join(line for line in heart.splitlines()
                         if not line.strip().startswith("//"))
        for scar in self.SCARS:
            self.assertNotIn(scar, code, f"trimmed machinery came back: {scar}")

    def test_two_roots_and_reserved_namespaces(self):
        heart = read("services", "PluginRegistry.qml")
        self.assertIn("Paths.shareRoot", heart, "the repo root must stay scanned")
        self.assertIn("Paths.dataHome", heart, "the third-party root must be scanned")
        self.assertIn('idPrefix: "shell."', heart)
        self.assertIn("isReverseDns", heart, "third-party ids must be reverse-DNS gated")
        self.assertIn('"nyxuri."', heart, "reserved namespaces stay unclaimable")

    def test_views_still_feed_every_s0_consumer(self):
        heart = read("services", "PluginRegistry.qml")
        for view in ("units", "toggles", "settingsRoutes", "settingsAnchors", "actions"):
            self.assertIn(f"registry.{view} =", heart, f"S0-2 view lost: {view}")
        # Rows carry the full ledger key beside the domain id (S1-3 id 并轨).
        self.assertIn("unitId: record.id", heart)
        self.assertIn("entryUrl: record.entryUrls[kind]", heart)

    def test_third_party_drop_is_discovered_without_host_changes(self):
        """Adversarial gate, third-party form: both bare and reverse-DNS plugins
        dropped into the data root load through the same loader the shell registry
        mirrors (id = directory name, no prefix), and removing them leaves zero
        host-file knowledge behind."""
        import shutil

        from nyxuri.deploy import catalog as kernel_registry
        from tests.utils import TempEnv

        for pid in ("probe-bare-plugin", "zz.adversarial.probe"):
            with TempEnv() as ctx:
                plugin = ctx.env.data_dir / "plugins" / pid
                plugin.mkdir(parents=True)
                (plugin / "Probe.qml").write_text("import QtQuick\nItem {}\n", encoding="utf-8")
                (plugin / "manifest.toml").write_text(
                    f'schemaVersion = 1\nid = "{pid}"\nkinds = ["overlay"]\n'
                    f'\n[entryPoints]\noverlay = "Probe.qml"\n',
                    encoding="utf-8",
                )
                self.assertEqual(kernel_registry.plugin_origin(pid), "third-party")
                m = kernel_registry.load_plugin(pid)
                self.assertEqual(m.id, pid, "third-party id derives from the directory name")
                self.assertIn("overlay", m.entry_points)
                shutil.rmtree(plugin)
                self.assertIsNone(kernel_registry.plugin_dir(pid))
            # Zero host knowledge: no host file knows the drop-in id.
            for rel in (("shell.qml",), ("services", "PluginRegistry.qml"),
                        ("services", "plugins", "PluginManifest.js")):
                self.assertNotIn(pid, read(*rel),
                                 f"host file knows the temp plugin: {'/'.join(rel)}")


class TestRetiredMirrors(unittest.TestCase):
    """The host mirror is gone for good (S0-2 四件套之一)."""

    def test_unit_catalog_is_physically_gone(self):
        self.assertFalse(os.path.exists(os.path.join(SHELL_DIR, "app")))

    def test_no_code_references_the_unit_catalog(self):
        hits = []
        for base, dirs, files in os.walk(SHELL_DIR):
            dirs[:] = [d for d in dirs
                       if d not in ("references", "archive", "tests", "__pycache__")]
            for name in files:
                if not name.endswith((".qml", ".js", ".py")):
                    continue
                path = os.path.join(base, name)
                with open(path, "r", encoding="utf-8") as f:
                    for lineno, line in enumerate(f, 1):
                        if "UnitCatalog" in line:
                            hits.append(f"{os.path.relpath(path, SHELL_DIR)}:{lineno}")
        self.assertEqual(hits, [], f"UnitCatalog references left: {hits}")


class TestZeroHostChangesDiscovery(unittest.TestCase):
    """Adversarial gate (llms-wiki/testing.md): the "add a plugin = add a
    directory + manifest + code, zero host changes" claim must hold for a
    plugin the host has never seen — mount row, settings routes/anchors and
    searchable actions all discovered from the dropped-in manifest alone
    (PluginRegistry's find scan matches plugins/<domain>/manifest.toml at
    depth 2), and the tree carries no residue once it is removed."""

    TEMP_DOMAIN = "zz-adversarial"

    TEMP_MANIFEST = """schemaVersion = 1
id = "shell.zz-adversarial"
kinds = ["overlay"]
label = "Adversarial"
order = 999

[entryPoints]
overlay = "AdversarialHost.qml"

[[settings]]
id = "adversarial"
source = "AdversarialPage.qml"
title = "Adversarial"
description = "Round-trip probe"
context = "AdversarialHost"
icon = "science"
group = "system"
order = 999

[[settings]]
id = "adversarial.section.probe"
route = "adversarial"
title = "Probe"
context = "AdversarialPage"
icon = "science"

[[settings]]
id = "adversarial.tuning"
title = "Adversarial tuning"
description = "Schema-declared controls"
context = "AdversarialHost"
icon = "tune"
group = "system"
order = 998
controls = [
  { key = "probe-enabled", type = "switch", title = "Probe enabled", default = false },
  { key = "probe-depth", type = "spin", title = "Probe depth", min = 1, max = 9, default = 3 },
]

[[actions]]
id = "nyxuri:adversarial:ping"
target = "adversarial"
method = "ping"

[actions.search]
title = "Adversarial ping"
description = "Round-trip probe action"
context = "SpotlightActions"
icon = "network_ping"
"""

    def test_temp_plugin_round_trip(self):
        import shutil
        plugin = os.path.join(PLUGINS_DIR, self.TEMP_DOMAIN)
        self.assertFalse(os.path.exists(plugin), "fixture collision: temp plugin already exists")
        try:
            os.makedirs(plugin)
            for name in ("AdversarialHost.qml", "AdversarialPage.qml"):
                with open(os.path.join(plugin, name), "w", encoding="utf-8") as handle:
                    handle.write("import QtQuick\nItem {}\n")
            with open(os.path.join(plugin, "manifest.toml"), "w", encoding="utf-8") as handle:
                handle.write(self.TEMP_MANIFEST)
            m = engine_manifest.load_manifest(Path(plugin), namespace="shell.")
            self.assertEqual(m.id, "shell." + self.TEMP_DOMAIN)
            self.assertIn("overlay", m.entry_points)
            routes = [s for s in m.settings if "source" in s]
            schema_routes = [s for s in m.settings if "controls" in s]
            anchors = [s for s in m.settings if "route" in s]
            self.assertEqual(len(routes), 1, "settings route not discovered")
            self.assertEqual(len(anchors), 1, "search anchor not discovered")
            self.assertEqual(len(m.actions), 1, "searchable action not discovered")
            # S0-3b: schema routes (controls, no source) are discovered as
            # routes with their control descriptors normalised.
            self.assertEqual(len(schema_routes), 1, "schema route not discovered")
            self.assertEqual(schema_routes[0]["id"], "adversarial.tuning")
            self.assertEqual([c["key"] for c in schema_routes[0]["controls"]],
                             ["probe-enabled", "probe-depth"])
        finally:
            shutil.rmtree(plugin, ignore_errors=True)
        self.assertFalse(os.path.exists(plugin))
        # Zero host knowledge: no host file mentions the temp domain.
        for rel in (("shell.qml",),
                    ("services", "PluginRegistry.qml"), ("services", "plugins", "PluginManifest.js")):
            self.assertNotIn(self.TEMP_DOMAIN, read(*rel),
                             f"host file knows the temp plugin: {'/'.join(rel)}")


class TestIslandMergeContracts(unittest.TestCase):
    """B1: the island is a bar layout part — one plugin, one manifest.

    Pins the merge shape: island routes/actions ride the bar manifest, the
    island kind is retired from the closed vocabulary, and the island subtree
    carries no manifest of its own."""

    def test_bar_manifest_carries_the_island_face(self):
        manifest = read("plugins", "bar", "manifest.toml")
        for route_id in ("bar.island", "bar.island-clock",
                         "bar.island.section.island-style",
                         "bar.island.section.keyboard-indicators",
                         "bar.island.section.horizontal-clock"):
            self.assertIn(f'id = "{route_id}"', manifest)
        # B8.4: the hub/tools/lyrics/dashboard/closeAllOthers actions had no
        # IpcHandler behind them (Bar.qml owns `state` only), so they are gone
        # from the search surface instead of advertising dead capability.
        self.assertNotIn("[[actions]]", manifest)
        self.assertNotIn('availability = "island"', manifest)
        # Sources resolve inside the bar plugin's own subtree.
        self.assertIn('source = "island/IslandPage.qml"', manifest)

    def test_island_kind_is_retired_tree_wide(self):
        for manifest_path in Path(SHELL_DIR, "plugins").glob("*/manifest.toml"):
            with open(manifest_path, encoding="utf-8") as f:
                self.assertNotIn('"island"', f.read().split("kinds")[1].split("]")[0],
                                 f"{manifest_path} must not mount the retired island kind")

    def test_island_subtree_is_not_a_unit(self):
        self.assertFalse(os.path.isfile(os.path.join(SHELL_DIR, "plugins", "bar", "island",
                                                    "manifest.toml")),
                         "the island is a bar layout part, never its own unit")
        self.assertTrue(os.path.isfile(os.path.join(SHELL_DIR, "plugins", "bar",
                                                   "island", "DynamicIsland.qml")))

    def test_bar_root_hosts_the_island_loader(self):
        # D4a: the id->file registry lives in BarWidgetFiles.js; the inline
        # url maps in BarContent/VerticalBarContent retired.
        bar_files = read("plugins", "bar", "common", "lib", "BarWidgetFiles.js")
        self.assertIn('island: "island/DynamicIsland.qml"', bar_files)


class TestBarWidgetHostExtension(unittest.TestCase):
    def test_bar_widget_vocabulary_parity_with_engine(self):
        node = shutil.which("node")
        if not node:
            raise unittest.SkipTest("node is required for JS contract checks")
        spec_src = "\n".join(
            line for line in read("services", "plugins", "ProtocolSpec.js").splitlines()
            if not line.strip().startswith(".pragma")
        )
        manifest_src = "\n".join(
            line for line in read("services", "plugins", "PluginManifest.js").splitlines()
            if not line.strip().startswith((".pragma", ".import"))
        )
        tail = """
console.log(JSON.stringify({
  keys: BAR_WIDGET_KEYS,
  itemKeys: BAR_WIDGET_ITEM_KEYS,
  orientations: BAR_WIDGET_ORIENTATIONS,
  verticalModes: BAR_WIDGET_VERTICAL_MODES,
  palettes: BAR_WIDGET_PALETTES
}));
"""
        preamble = "const ProtocolSpec = (function() {\n" + spec_src + "\nreturn { SPEC: SPEC };\n})();\n"
        res = subprocess.run(
            [node, "-"],
            input=preamble + manifest_src + "\n" + tail,
            capture_output=True, text=True, check=True,
        )
        js = json.loads(res.stdout)
        self.assertEqual(js["palettes"], list(engine_manifest._BAR_WIDGET_PALETTES))
        self.assertEqual(sorted(js["keys"]), sorted(engine_manifest._BAR_WIDGET_KEYS))
        self.assertEqual(sorted(js["itemKeys"]), sorted(engine_manifest._BAR_WIDGET_ITEM_KEYS))
        self.assertEqual(js["orientations"], list(engine_manifest._BAR_WIDGET_ORIENTATIONS))
        self.assertEqual(js["verticalModes"], list(engine_manifest._BAR_WIDGET_VERTICAL_MODES))

    def test_registry_rows_and_consumers_carry_pill_metadata(self):
        plugin_registry = read("services", "PluginRegistry.qml")
        for token in ("materialPill: widget.materialPill !== false",
                      'palette: widget.palette || "default"'):
            self.assertIn(token, plugin_registry)
        bar_registry = read("services", "bar", "BarWidgetRegistry.qml")
        for token in ("function materialPill(widgetId)",
                      "function palette(widgetId)",
                      "materialPill: row.materialPill !== false",
                      'palette: row.palette || "default"'):
            self.assertIn(token, bar_registry)
        content = read("plugins", "bar", "host", "BarContent.qml")
        for token in ("function capsuleMembersFor(entry)",
                      "function paletteFor(name)",
                      "BarWidgetRegistry.palette(name)",
                      "function materialPillOverride(name)",
                      "BarWidgetRegistry.materialPill(name)",
                      "function capsulePaint(entryOrName)",
                      "BarLayoutEngine.capsulePaint(entryOrName, root)",
                      "BarPalette.pillContainer(root.capsulePaint(entryOrName).palette, M3Tokens.color)",
                      "pillPalette: root.capsulePaint(modelData).palette"):
            self.assertIn(token, content)
        engine = read("plugins", "bar", "common", "lib", "BarLayoutEngine.js")
        self.assertIn('import "BarCapsulePaintPolicy.js" as CapsulePaint', engine)
        self.assertIn("function capsulePaint(entryOrName, root)", engine)
        capsule = read("plugins", "bar", "host", "BarCapsule.qml")
        self.assertIn("BarPalette.pillInk(root.pillPalette, M3Tokens.color, ColorUtils)", capsule)
        self.assertNotIn("groupTintBucket", capsule)
        self.assertIn("function resolve(entryOrName, context)",
                      read("plugins", "bar", "common", "lib", "BarCapsulePaintPolicy.js"))

    def test_probe_bar_widget_declares_palette_and_uses_host_click_service(self):
        fixture = Path(SHELL_DIR, "scripts", "dev", "probe-thirdparty", "probe.thirdparty")
        m = engine_manifest.load_manifest(fixture)
        self.assertIs(m.bar_widget["materialPill"], True)
        self.assertEqual(m.bar_widget["palette"], "tertiary")
        widget_qml = (fixture / "ProbeBarWidgetState.qml").read_text(encoding="utf-8")
        self.assertIn("import qs.services", widget_qml)
        self.assertIn("BarClickActions.axisForButton(Qt.LeftButton)", widget_qml)
        self.assertIn("readonly property var ids: BarClickActions.ids",
                      read("plugins", "bar", "common", "BarWidgetActions.qml"))
        self.assertTrue(os.path.isfile(os.path.join(SHELL_DIR, "services", "bar", "BarClickActions.qml")))


class TestNiriActionNamesParity(unittest.TestCase):

    def _action_names(self):
        return [entry["name"] for entry in json.loads(read("scripts", "system", "niri-actions.json"))]

    def _catalog(self):
        return tomllib.loads(read("commons", "i18n", "zh_CN.toml"))

    def test_action_names_follow_the_binds_truth(self):
        source = read("plugins", "niri", "NiriActionNames.js")
        self.assertNotIn('case "', source)
        self.assertIn('return I18n.tr(name, "NiriActions");', source)
        names = self._action_names()
        self.assertTrue(names)
        for name in names:
            self.assertNotIn(f'"{name}"', source)
        catalog = self._catalog()
        actions = catalog["NiriActions"]
        self.assertEqual(set(actions), set(names))
        for name in names:
            self.assertNotEqual(actions[name], name)
        for stale in ("Island: cancel record", "Island: close all others", "Island: current style",
                      "Island: dashboard", "Island: hub", "Island: lyrics", "Island: tools",
                      "Sidebar drawer: toggle", "Sidebar drawer"):
            self.assertNotIn(stale, catalog)

    def test_command_names_match_their_catalog_section(self):
        source = read("plugins", "niri", "NiriActionNames.js")
        commands = set(re.findall(r'I18n\.tr\("((?:[^"\\]|\\.)*)", "NiriCommands"\)', source))
        self.assertTrue(commands)
        section = self._catalog()["NiriCommands"]
        self.assertEqual(set(section), commands)
        for key, value in section.items():
            self.assertNotEqual(value, key)

    def test_translated_and_command_names_resolve_through_the_catalogs(self):
        node = shutil.which("node")
        if not node:
            raise unittest.SkipTest("node is required for JS contract checks")
        catalog = self._catalog()
        names = self._action_names()
        payload = {"names": names,
                   "zh": {"NiriActions": catalog["NiriActions"], "NiriCommands": catalog["NiriCommands"]}}
        scripts = []
        for relative in ("commons/i18n/Translations.js", "plugins/niri/NiriActionNames.js"):
            text = read(*relative.split("/"))
            scripts.append("\n".join(line for line in text.splitlines()
                                     if not line.strip().startswith((".pragma", ".import"))))
        tail = "const payload = " + json.dumps(payload, ensure_ascii=False) + ";\n" + """
const I18n = { tr, t };
const assert = require("node:assert/strict");
setLanguage("zh_CN");
loadTranslations("zh_CN", payload.zh);
for (const name of payload.names) {
    const text = translated(name);
    assert.equal(text, tr(name, "NiriActions"));
    assert.notEqual(text, name);
}
assert.equal(translated("Unknown action"), "Unknown action");
assert.equal(commandName('spawn-sh "wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.1+ -l 1.0"'), tr("Increase volume", "NiriCommands"));
assert.equal(commandName('spawn "playerctl" "previous"'), tr("Previous track", "NiriCommands"));
assert.equal(commandName('spawn-sh "echo hi"'), "");
console.log(JSON.stringify({ count: payload.names.length }));
"""
        result = subprocess.run([node, "-"], input="\n".join(scripts) + "\n" + tail,
                                capture_output=True, text=True, check=True)
        self.assertEqual(json.loads(result.stdout)["count"], len(names))


if __name__ == "__main__":
    unittest.main()
