import json
import re
import shutil
import subprocess
import tempfile
import tomllib
import unittest
from pathlib import Path

from nyxuri.deploy import manifest as engine_manifest
from tests.utils import SHELL_DIR, shell_language_codes, shell_source_language, shell_translation_languages

PLUGINS_DIR = SHELL_DIR / "plugins"
PLUGIN_MANIFEST_JS = SHELL_DIR / "services" / "PluginManifest.js"
ACTION_GATEWAY = SHELL_DIR / "services" / "ActionGateway.qml"
PLUGIN_REGISTRY = SHELL_DIR / "services" / "PluginRegistry.qml"
SHELL_QML = SHELL_DIR / "shell.qml"


def _read(*parts):
    return SHELL_DIR.joinpath(*parts).read_text(encoding="utf-8")


def _node_eval(js_files, tail):
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node is required for JS contract checks")
    chunks = []
    for path in js_files:
        text = Path(path).read_text(encoding="utf-8")
        chunks.append("\n".join(
            line for line in text.splitlines()
            if not line.strip().startswith(".pragma")
        ))
    res = subprocess.run(
        [node, "-"],
        input="\n".join(chunks) + "\n" + tail,
        capture_output=True, text=True, check=True,
    )
    return json.loads(res.stdout)


def _brace_block(text, open_index):
    depth = 0
    for index in range(open_index, len(text)):
        char = text[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return text[open_index:index + 1]
    return text[open_index:]


def _ipc_handlers():
    handlers = {}
    files = [SHELL_QML] + sorted(PLUGINS_DIR.rglob("*.qml"))
    for path in files:
        text = path.read_text(encoding="utf-8")
        for match in re.finditer(r"\bIpcHandler\s*\{", text):
            block = _brace_block(text, match.end() - 1)
            target = re.search(r'\btarget\s*:\s*"([^"]+)"', block)
            if not target:
                continue
            handlers.setdefault(target.group(1), set()).update(
                re.findall(r"\bfunction\s+(\w+)\s*\(", block)
            )
    return handlers


def _manifest_docs():
    docs = {}
    for path in sorted(PLUGINS_DIR.glob("*/manifest.toml")):
        docs[path.parent.name] = tomllib.loads(path.read_text(encoding="utf-8"))
    return docs


def _catalog_dict(lang):
    data = tomllib.loads((SHELL_DIR / "commons" / "i18n" / f"{lang}.toml").read_text(encoding="utf-8"))
    for plugin_translation in sorted(PLUGINS_DIR.glob(f"*/i18n/{lang}.toml")):
        extra = tomllib.loads(plugin_translation.read_text(encoding="utf-8"))
        for key, value in extra.items():
            if isinstance(value, dict) and isinstance(data.get(key), dict):
                data[key].update(value)
            else:
                data[key] = value
    return data


class TestManifestVocabularyParity(unittest.TestCase):

    def test_python_and_js_vocabularies_match(self):
        js = _node_eval([PLUGIN_MANIFEST_JS], """
const out = {
  kinds: KINDS,
  settings: SETTINGS_KEYS,
  actions: ACTION_KEYS,
  actionsSearch: ACTION_SEARCH_KEYS,
  controlTypes: CONTROL_TYPES,
  controlKeys: CONTROL_KEYS,
  controlOptionKeys: CONTROL_OPTION_KEYS,
  confirmations: CONFIRMATIONS,
  availability: AVAILABILITY,
  compositor: COMPOSITOR_KEYS,
  compositorRules: COMPOSITOR_RULE_KEYS,
  compositorCapabilities: COMPOSITOR_CAPABILITIES,
  barWidget: BAR_WIDGET_KEYS,
  barWidgetItem: BAR_WIDGET_ITEM_KEYS,
  barWidgetOrientations: BAR_WIDGET_ORIENTATIONS,
  barWidgetVerticalModes: BAR_WIDGET_VERTICAL_MODES,
  barWidgetPalettes: BAR_WIDGET_PALETTES,
  sidebar: SIDEBAR_KEYS,
  sidebarItem: SIDEBAR_ITEM_KEYS,
  sidebarSides: SIDEBAR_SIDES,
  sidebarWidthMin: SIDEBAR_WIDTH_MIN,
  sidebarWidthMax: SIDEBAR_WIDTH_MAX,
  sidebarDefaultWidth: SIDEBAR_DEFAULT_WIDTH,
  serviceKeys: SERVICE_KEYS,
  serviceRestarts: SERVICE_RESTARTS,
  serviceHealthTimeoutMin: SERVICE_HEALTH_TIMEOUT_MIN,
  serviceHealthTimeoutMax: SERVICE_HEALTH_TIMEOUT_MAX,
  serviceDefaultHealthTimeout: SERVICE_DEFAULT_HEALTH_TIMEOUT,
  serviceMaxRestartsMin: SERVICE_MAX_RESTARTS_MIN,
  serviceMaxRestartsMax: SERVICE_MAX_RESTARTS_MAX,
  serviceDefaultMaxRestarts: SERVICE_DEFAULT_MAX_RESTARTS,
  serviceBackoffMin: SERVICE_BACKOFF_MIN,
  serviceBackoffMax: SERVICE_BACKOFF_MAX,
  serviceDefaultBackoff: SERVICE_DEFAULT_BACKOFF_MS,
  toolActions: TOOL_ACTIONS,
  toolKeys: TOOL_KEYS
};
console.log(JSON.stringify(out));
""")
        py = {
            "kinds": list(engine_manifest.KINDS),
            "settings": sorted(engine_manifest._ENTRY_KEYS),
            "actions": sorted(engine_manifest._ACTION_KEYS),
            "actionsSearch": sorted(engine_manifest._ACTION_SEARCH_KEYS),
            "controlTypes": list(engine_manifest._SETTING_CONTROL_TYPES),
            "controlKeys": sorted(engine_manifest._SETTING_CONTROL_KEYS),
            "controlOptionKeys": sorted(engine_manifest._SETTING_CONTROL_OPTION_KEYS),
            "confirmations": list(engine_manifest._CONFIRMATIONS),
            "availability": list(engine_manifest.AVAILABILITY),
            "compositor": sorted(engine_manifest._COMPOSITOR_KEYS),
            "compositorRules": sorted(engine_manifest._COMPOSITOR_RULE_KEYS),
            "compositorCapabilities": list(engine_manifest.COMPOSITOR_CAPABILITIES),
            "barWidget": sorted(engine_manifest._BAR_WIDGET_KEYS),
            "barWidgetItem": sorted(engine_manifest._BAR_WIDGET_ITEM_KEYS),
            "barWidgetOrientations": list(engine_manifest._BAR_WIDGET_ORIENTATIONS),
            "barWidgetVerticalModes": list(engine_manifest._BAR_WIDGET_VERTICAL_MODES),
            "barWidgetPalettes": list(engine_manifest._BAR_WIDGET_PALETTES),
            "sidebar": sorted(engine_manifest._SIDEBAR_KEYS),
            "sidebarItem": sorted(engine_manifest._SIDEBAR_ITEM_KEYS),
            "sidebarSides": list(engine_manifest._SIDEBAR_SIDES),
            "sidebarWidthMin": engine_manifest.SIDEBAR_WIDTH_MIN,
            "sidebarWidthMax": engine_manifest.SIDEBAR_WIDTH_MAX,
            "sidebarDefaultWidth": engine_manifest.SIDEBAR_DEFAULT_WIDTH,
            "serviceKeys": sorted(engine_manifest._SERVICE_KEYS),
            "serviceRestarts": list(engine_manifest._SERVICE_RESTARTS),
            "serviceHealthTimeoutMin": engine_manifest.SERVICE_HEALTH_TIMEOUT_MIN,
            "serviceHealthTimeoutMax": engine_manifest.SERVICE_HEALTH_TIMEOUT_MAX,
            "serviceDefaultHealthTimeout": engine_manifest.SERVICE_DEFAULT_HEALTH_TIMEOUT,
            "serviceMaxRestartsMin": engine_manifest.SERVICE_MAX_RESTARTS_MIN,
            "serviceMaxRestartsMax": engine_manifest.SERVICE_MAX_RESTARTS_MAX,
            "serviceDefaultMaxRestarts": engine_manifest.SERVICE_DEFAULT_MAX_RESTARTS,
            "serviceBackoffMin": engine_manifest.SERVICE_BACKOFF_MIN,
            "serviceBackoffMax": engine_manifest.SERVICE_BACKOFF_MAX,
            "serviceDefaultBackoff": engine_manifest.SERVICE_DEFAULT_BACKOFF_MS,
            "toolActions": list(engine_manifest.TOOL_ACTIONS),
            "toolKeys": sorted(engine_manifest._TOOL_KEYS),
        }
        for key in py:
            if isinstance(py[key], int):
                self.assertEqual(js[key], py[key], key)
            else:
                self.assertEqual(sorted(js[key]), sorted(py[key]), key)

    def test_compositor_engine_field_validation_parity(self):
        cases = [
            {"session": [{"desktop": "probe"}], "outputs_cmd": ["probe", "outputs"],
             "main": True, "start_cmd": "probe-session"},
            {"outputs_cmd": ["probe", "outputs"], "main": False, "start_cmd": "probe"},
            {"session": [{"env": ["PROBE_SOCKET"], "priority": 3}]},
            {"outputs_cmd": "probe"},
            {"outputs_cmd": []},
            {"outputs_cmd": ["probe", ""]},
            {"outputs_cmd": [1]},
            {"main": "true"},
            {"main": 1},
            {"start_cmd": ""},
            {"start_cmd": "   "},
            {"start_cmd": 5},
            {"bogus": 1, "session": [{"desktop": "probe"}]},
            {},
        ]
        js = _node_eval([PLUGIN_MANIFEST_JS], f"""
const cases = {json.dumps(cases)};
const out = cases.map(raw => {{
  const warnings = [];
  const result = _validateCompositor(raw, "compositor", message => warnings.push(message));
  return {{result, warnings}};
}});
console.log(JSON.stringify(out));
""")
        for raw, js_row in zip(cases, js):
            with self.subTest(raw=raw):
                try:
                    py_result = engine_manifest._validate_compositor(raw, "compositor")
                except ValueError:
                    self.assertIsNone(js_row["result"])
                    self.assertTrue(js_row["warnings"])
                else:
                    self.assertEqual(js_row["result"], py_result)

    def test_compositor_capabilities_validation_parity(self):
        cases = [
            {"session": [{"desktop": "probe"}], "capabilities": ["super-key-a11y"]},
            {"capabilities": ["super-key-a11y"]},
            {"capabilities": []},
            {"capabilities": "super-key-a11y"},
            {"capabilities": ["teleport"]},
            {"capabilities": ["super-key-a11y", "super-key-a11y"]},
            {"capabilities": [1]},
            {"session": [{"desktop": "probe"}], "capabilities": ["super-key-a11y"], "bogus": 1},
        ]
        js = _node_eval([PLUGIN_MANIFEST_JS], f"""
const cases = {json.dumps(cases)};
const out = cases.map(raw => {{
  const warnings = [];
  const result = _validateCompositor(raw, "compositor", message => warnings.push(message));
  return {{result, warnings}};
}});
console.log(JSON.stringify(out));
""")
        for raw, js_row in zip(cases, js):
            with self.subTest(raw=raw):
                try:
                    py_result = engine_manifest._validate_compositor(raw, "compositor")
                except ValueError:
                    self.assertIsNone(js_row["result"])
                    self.assertTrue(js_row["warnings"])
                else:
                    self.assertEqual(js_row["result"], py_result)

    def test_tools_validation_parity(self):
        cases = [
            {"id": "probe-run", "action": "launcher", "entry": "run.py"},
            {"id": "probe-full", "action": "translate", "entry": "tools/run.py",
             "args": ["--flag", "value"], "label": "Probe", "description": "Run it"},
            {"id": "probe-picker", "action": "wallpaper-picker", "entry": "run.py", "args": []},
            {"id": "probe-unknown", "action": "teleport", "entry": "run.py"},
            {"id": "probe-missing", "action": "launcher", "entry": "missing.py"},
            {"id": "probe-escape", "action": "launcher", "entry": "../run.py"},
            {"id": "probe-dup", "action": "launcher", "entry": "run.py"},
            {"id": "probe-args", "action": "launcher", "entry": "run.py", "args": "--x"},
            {"id": "probe-empty", "action": "launcher", "entry": "run.py", "label": ""},
            {"action": "launcher", "entry": "run.py"},
            {"id": "probe-bogus", "action": "launcher", "entry": "run.py", "bogus": 1},
        ]
        duplicate_cases = cases + [{"id": "probe-dup2", "action": "launcher", "entry": "run.py"}]
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / "tools").mkdir()
            (root / "run.py").write_text("#!/bin/sh\n", encoding="utf-8")
            (root / "tools" / "run.py").write_text("#!/bin/sh\n", encoding="utf-8")
            files = {"run.py": "f", "tools/run.py": "f"}
            js = _node_eval([PLUGIN_MANIFEST_JS], f"""
const rawCases = {json.dumps(cases)};
const dupCases = {json.dumps(duplicate_cases)};
const files = {json.dumps(files)};
function run(raw) {{
  const warnings = [];
  const result = _validateTools(raw, files, message => warnings.push(message));
  return {{result, warnings}};
}}
console.log(JSON.stringify({{single: rawCases.map(entry => run([entry])), duplicate: run(dupCases)}}));
""")
            for entry, js_row in zip(cases, js["single"]):
                with self.subTest(entry=entry):
                    raw = [entry]
                    try:
                        py_result = engine_manifest._validate_tools(raw, root)
                    except ValueError:
                        self.assertIsNone(js_row["result"])
                        self.assertTrue(js_row["warnings"])
                    else:
                        self.assertEqual(js_row["result"], py_result)
            try:
                engine_manifest._validate_tools(duplicate_cases, root)
            except ValueError:
                self.assertIsNone(js["duplicate"]["result"])
                self.assertTrue(js["duplicate"]["warnings"])
            else:
                self.fail("duplicate tool action was accepted")

    def test_bar_widget_validation_parity(self):
        single_cases = [
            {"icon": "science"},
            {"icon": "science", "materialPill": False, "palette": "primary"},
            {"icon": "science", "materialPill": True, "palette": "tertiary"},
            {"icon": "science", "materialPill": "yes"},
            {"icon": "science", "materialPill": 1},
            {"icon": "science", "palette": "pink"},
            {"icon": "science", "palette": 1},
            {"icon": "science", "palette": ""},
            {"icon": "science", "palette": "Primary"},
            {"icon": "science", "bogus": 1},
        ]
        multi_cases = [
            [{"id": "probe.widget", "icon": "science", "entry": "Widget.qml"}],
            [{"id": "probe.widget", "icon": "science", "entry": "Widget.qml",
              "materialPill": False, "palette": "secondary", "singleton": True}],
            [{"id": "probe.widget.a", "icon": "science", "entry": "Widget.qml",
              "materialPill": False},
             {"id": "probe.widget", "icon": "widgets", "entry": "Widget.qml",
              "palette": "tertiary"}],
            [{"id": "probe.widget", "icon": "science", "entry": "Widget.qml",
              "materialPill": "no"}],
            [{"id": "probe.widget", "icon": "science", "entry": "Widget.qml",
              "palette": "pink"}],
        ]
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / "Widget.qml").write_text("// entry\n", encoding="utf-8")
            files = {"Widget.qml": "f"}
            js = _node_eval([PLUGIN_MANIFEST_JS], f"""
const singleCases = {json.dumps(single_cases)};
const multiCases = {json.dumps(multi_cases)};
const files = {json.dumps(files)};
function runSingle(raw) {{
  const warnings = [];
  const result = _validateBarWidget(raw, "probe.widget", files, message => warnings.push(message));
  return {{result, warnings}};
}}
function runMulti(raw) {{
  const warnings = [];
  const result = _validateBarWidgets(raw, "probe.widget", files, message => warnings.push(message));
  return {{result, warnings}};
}}
console.log(JSON.stringify({{
  single: singleCases.map(runSingle),
  multi: multiCases.map(runMulti)
}}));
""")
            for raw, js_row in zip(single_cases, js["single"]):
                with self.subTest(kind="single", raw=raw):
                    try:
                        py_result = engine_manifest._validate_bar_widget(raw, "probe.widget", root)
                    except ValueError:
                        self.assertIsNone(js_row["result"])
                        self.assertTrue(js_row["warnings"])
                    else:
                        self.assertEqual(js_row["result"], py_result)
            for raw, js_row in zip(multi_cases, js["multi"]):
                with self.subTest(kind="multi", raw=raw):
                    try:
                        py_result = engine_manifest._validate_bar_widgets(raw, "probe.widget", root)
                    except ValueError:
                        self.assertIsNone(js_row["result"])
                        self.assertTrue(js_row["warnings"])
                    else:
                        self.assertEqual(js_row["result"], py_result)

    def test_sidebar_multi_validation_parity(self):
        single_cases = [
            {"id": "probe.multi.one", "icon": "notes", "side": "left"},
            {"icon": "notes", "side": "right", "aliases": ["a-one"], "width": 360},
        ]
        multi_cases = [
            [{"id": "probe.multi.one", "icon": "notes", "side": "left", "entry": "One.qml"}],
            [
                {"id": "probe.multi.one", "icon": "notes", "side": "left",
                 "aliases": ["multi-one"], "width": 360, "entry": "One.qml"},
                {"id": "probe.multi.two", "icon": "widgets", "side": "right", "entry": "Two.qml"},
            ],
            [{"id": "probe.multi.one", "icon": "notes", "side": "left", "entry": "Ghost.qml"}],
            [{"id": "probe.multi.one", "icon": "notes", "side": "left"}],
            [{"id": "probe.multi.one", "icon": "notes", "side": "left", "entry": "One.qml"},
             {"id": "probe.multi.one", "icon": "notes", "side": "right", "entry": "One.qml"}],
            [{"id": "other.panel", "icon": "notes", "side": "left", "entry": "One.qml"}],
            [{"id": "probe.multi.one", "icon": "notes", "side": "top", "entry": "One.qml"}],
            [{"id": "probe.multi.one", "icon": "notes", "side": "left",
              "entry": "One.qml", "bogus": 1}],
            [{"id": "probe.multi.one", "icon": "notes", "side": "left", "entry": "One.txt"}],
            [],
        ]
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / "One.qml").write_text("import QtQuick\nItem {}\n", encoding="utf-8")
            (root / "Two.qml").write_text("import QtQuick\nItem {}\n", encoding="utf-8")
            (root / "One.txt").write_text("entry\n", encoding="utf-8")
            files = {"One.qml": "f", "Two.qml": "f", "One.txt": "f"}
            js = _node_eval([PLUGIN_MANIFEST_JS], f"""
const singleCases = {json.dumps(single_cases)};
const multiCases = {json.dumps(multi_cases)};
const files = {json.dumps(files)};
function runSingle(raw) {{
  const warnings = [];
  const result = _validateSidebar(raw, "probe.multi", message => warnings.push(message));
  return {{result, warnings}};
}}
function runMulti(raw) {{
  const warnings = [];
  const result = _validateSidebars(raw, "probe.multi", files, message => warnings.push(message));
  return {{result, warnings}};
}}
console.log(JSON.stringify({{
  single: singleCases.map(runSingle),
  multi: multiCases.map(runMulti)
}}));
""")
            for raw, js_row in zip(single_cases, js["single"]):
                with self.subTest(kind="single", raw=raw):
                    try:
                        py_result = engine_manifest._validate_sidebar(raw, "probe.multi")
                    except ValueError:
                        self.assertIsNone(js_row["result"])
                        self.assertTrue(js_row["warnings"])
                    else:
                        self.assertEqual(js_row["result"], py_result)
            for raw, js_row in zip(multi_cases, js["multi"]):
                with self.subTest(kind="multi", raw=raw):
                    try:
                        py_result = engine_manifest._validate_sidebars(raw, "probe.multi", root)
                    except ValueError:
                        self.assertIsNone(js_row["result"])
                        self.assertTrue(js_row["warnings"])
                    else:
                        self.assertEqual(js_row["result"], py_result)

    def test_service_validation_parity(self):
        cases = [
            {},
            {"readyProperty": "ready", "errorProperty": "err", "healthTimeoutMs": 1200,
             "restart": "none", "maxRestarts": 7, "backoffMs": 750},
            {"restart": "always"},
            {"healthTimeoutMs": 499},
            {"healthTimeoutMs": 60001},
            {"healthTimeoutMs": True},
            {"maxRestarts": 0},
            {"maxRestarts": 11},
            {"maxRestarts": True},
            {"backoffMs": -1},
            {"backoffMs": 60001},
            {"backoffMs": 12.5},
            {"bogus": 1},
        ]
        js = _node_eval([PLUGIN_MANIFEST_JS], f"""
const cases = {json.dumps(cases)};
const out = cases.map(raw => {{
  const warnings = [];
  const result = _validateService(raw, message => warnings.push(message));
  return {{result, warnings}};
}});
console.log(JSON.stringify(out));
""")
        for raw, js_row in zip(cases, js):
            with self.subTest(raw=raw):
                try:
                    py_result = engine_manifest._validate_service(raw)
                except ValueError:
                    self.assertIsNone(js_row["result"])
                    self.assertTrue(js_row["warnings"])
                else:
                    self.assertEqual(js_row["result"], py_result)

    def test_reserved_third_party_domain_helper(self):
        result = _node_eval([PLUGIN_MANIFEST_JS], """
console.log(JSON.stringify({
  bar: isReservedThirdPartyDomain("bar", ["bar", "lock"]),
  custom: isReservedThirdPartyDomain("custom.tool", ["bar", "lock"]),
  empty: isReservedThirdPartyDomain("", ["bar"]),
  none: isReservedThirdPartyDomain("bar", [])
}));
""")
        self.assertEqual(result, {"bar": True, "custom": False, "empty": False, "none": False})
        self.assertIn("Manifest.isReservedThirdPartyDomain", _read("services", "PluginRegistry.qml"))


class TestBarHostClickAndPillContracts(unittest.TestCase):

    def test_host_click_service_is_canonical_and_facade_delegates(self):
        service = _read("services", "BarClickActions.qml")
        for token in (
            "pragma Singleton",
            "readonly property var ids:",
            "function label(id)",
            "function axisForButton(button)",
            "function option(widgetId, entry, key)",
            "function dispatch(action, command, owner)",
            "function dispatchMouse(widgetId, entry, button)",
            "Array.isArray(command)",
            "ActionGateway.execute(command, owner)",
        ):
            self.assertIn(token, service)
        facade = _read("plugins", "bar", "common", "BarWidgetActions.qml")
        self.assertIn("pragma Singleton", facade)
        for token in (
            "readonly property var ids: BarClickActions.ids",
            "return BarClickActions.label(id);",
            "return BarClickActions.axisForButton(button);",
            "return BarClickActions.dispatch(action, command, owner);",
            "return BarClickActions.dispatchMouse(widgetId, entry, button);",
        ):
            self.assertIn(token, facade)
        qmldir = _read("plugins", "bar", "common", "qmldir")
        self.assertIn("singleton BarWidgetActions 1.0 BarWidgetActions.qml", qmldir)

    def test_host_click_consumers_resolve_plugin_and_builtin_options(self):
        service = _read("services", "BarClickActions.qml")
        for token in (
            "if (BarWidgetRegistry.isPluginWidget(widgetId))",
            "return BarWidgetRegistry.option(widgetId, entry, key);",
            "return BarWidgetDefaults.option(widgetId, entry, key);",
            'root.dispatch(root.option(widgetId, entry, axis), root.option(widgetId, entry, "clickCommand"), "bar-widget:" + widgetId)',
        ):
            self.assertIn(token, service)
        capsule = _read("plugins", "bar", "host", "BarCapsule.qml")
        self.assertIn(
            'BarClickActions.option(entry ? entry.widgetId : "", entry, "rightClickAction")',
            capsule,
        )
        self.assertNotIn("BarWidgetDefaults.option", capsule)
        content = _read("plugins", "bar", "host", "BarContent.qml")
        self.assertIn('BarClickActions.dispatch(action, command, "bar:empty-click")', content)
        self.assertNotIn("BarWidgetActions.", content)

    def test_palette_and_material_pill_mapping_wiring(self):
        palette = _read("plugins", "bar", "host", "BarPalette.js")
        for token in (
            'case "primary":',
            'case "secondary":',
            'case "tertiary":',
            "function pillContainer(name, colors)",
            "function pillInk(name, colors, colorUtils)",
        ):
            self.assertIn(token, palette)
        content = _read("plugins", "bar", "host", "BarContent.qml")
        for token in (
            "function capsuleMembersFor(entry)",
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
            "pillPalette: root.capsulePaint(modelData).palette",
        ):
            self.assertIn(token, content)
        engine = _read("plugins", "bar", "common", "BarLayoutEngine.js")
        for token in (
            'import "BarCapsulePaintPolicy.js" as CapsulePaint',
            "CapsulePaint.resolve(entry, {",
            "root.materialPillOverride",
            "function capsulePaint(entryOrName, root)",
            "function shouldPaintMaterialPill(entryOrName, root)",
        ):
            self.assertIn(token, engine)
        capsule = _read("plugins", "bar", "host", "BarCapsule.qml")
        for token in (
            "property string pillPalette: \"\"",
            "BarPalette.pillInk(root.pillPalette, M3Tokens.color, ColorUtils)",
        ):
            self.assertIn(token, capsule)
        self.assertNotIn("groupTintBucket", capsule)
        self.assertNotIn("pluginPalette", capsule)
        policy = _read("plugins", "bar", "common", "BarCapsulePaintPolicy.js")
        for token in (
            'var GROUP_ID = "capsuleGroup"',
            "function builtinBucket(memberIds)",
            "function groupPalette(overrides, memberIds, context)",
            "function groupMaterialPill(overrides, memberIds, context)",
            "function resolve(entryOrName, context)",
        ):
            self.assertIn(token, policy)
        registry = _read("services", "BarWidgetRegistry.qml")
        for token in (
            "function materialPill(widgetId)",
            "function palette(widgetId)",
            "materialPill: row.materialPill !== false",
            'palette: row.palette || "default"',
        ):
            self.assertIn(token, registry)
        plugin_registry = _read("services", "PluginRegistry.qml")
        for token in (
            "materialPill: widget.materialPill !== false",
            'palette: widget.palette || "default"',
        ):
            self.assertIn(token, plugin_registry)


class TestManifestExtensionClosure(unittest.TestCase):

    def test_every_action_has_a_handler(self):
        ipc = _ipc_handlers()
        gateway = _read("services", "ActionGateway.qml")
        execute_start = gateway.index("function executeIntent(action)")
        execute_block = gateway[execute_start:]
        switch_targets = set(re.findall(r'\bcase\s+"([^"]+)"\s*:', execute_block))
        handler_sources = [SHELL_QML] + sorted(PLUGINS_DIR.rglob("*.qml"))
        registered = set()
        for path in handler_sources:
            registered.update(re.findall(r'registerIntentHandler\(\s*"([^"]+)"', path.read_text(encoding="utf-8")))
        wallpaper_cases = set(re.findall(
            r'\bcase\s+"([^"]+)"\s*:',
            re.search(r"function runCatalogAction\(.*?\n    \}", _read("plugins", "wallpaper", "WallpaperService.qml"), re.S).group(0),
        ))
        missing = []
        for domain, doc in _manifest_docs().items():
            for action in doc.get("actions", []):
                target = action.get("target", "")
                method = action.get("method", "")
                if target in registered:
                    if target == "wallpaper" and method not in wallpaper_cases:
                        missing.append(f"{domain}: wallpaper.{method} not in runCatalogAction")
                    continue
                if target in ipc and method in ipc[target]:
                    continue
                if target in switch_targets:
                    continue
                missing.append(f"{domain}: {action.get('id')} -> {target}.{method}")
        self.assertEqual(missing, [])

    def test_schema_default_fallback_helper(self):
        result = _node_eval(
            [SHELL_DIR / "services" / "config" / "PluginSettingsDefaults.js"],
            """
const routes = [
  {pluginId: "alpha", controls: [{key: "enabled", type: "switch", default: true}]},
  {pluginId: "alpha", controls: [{key: "count", type: "spin", default: 0}]},
  {pluginId: "alpha", controls: [{key: "label", type: "text", default: "x"}]},
  {pluginId: "beta", controls: [{key: "choice", type: "select", default: "b"}]},
  {pluginId: "beta", controls: [
    {key: "derivedSwitch", type: "switch"},
    {key: "derivedSelect", type: "select", options: [{value: "first", label: "First"}, {value: "second", label: "Second"}]},
    {key: "derivedSpin", type: "spin", min: -5, max: 5, step: 1},
    {key: "derivedText", type: "text"}
  ]}
];
console.log(JSON.stringify({
  enabled: defaultFor(routes, "alpha", "enabled"),
  count: defaultFor(routes, "alpha", "count"),
  label: defaultFor(routes, "alpha", "label"),
  choice: defaultFor(routes, "beta", "choice"),
  derived: [
    defaultFor(routes, "beta", "derivedSwitch"),
    defaultFor(routes, "beta", "derivedSelect"),
    defaultFor(routes, "beta", "derivedSpin"),
    defaultFor(routes, "beta", "derivedText")
  ],
  missing: defaultFor(routes, "alpha", "missing") === undefined,
  wrongPlugin: defaultFor(routes, "gamma", "choice") === undefined
}));
""",
        )
        self.assertEqual(
            result,
            {
                "enabled": True,
                "count": 0,
                "label": "x",
                "choice": "b",
                "derived": [False, "first", -5, ""],
                "missing": True,
                "wrongPlugin": True,
            },
        )
        settings = _read("services", "PluginSettings.qml")
        self.assertIn("SettingsDefaults.defaultFor(PluginRegistry.settingsRoutes", settings)
        self.assertIn("root.defaultValue(pluginId, key)", settings)
        page = _read("plugins", "settings", "SchemaSettingsPage.qml")
        self.assertNotIn("controlLoader.modelData.default ===", page)
        self.assertNotIn("controlLoader.modelData.key", page)
        self.assertIn("item.control = controlLoader.modelData", page)
        self.assertIn("property var control", page)
        window = _read("plugins", "settings", "ControlCenterWindow.qml")
        self.assertIn("pageLoader.route = page ? String(page.id || \"\") : \"\"", window)
        self.assertNotIn("controlLoader.modelData.key", page)
        self.assertIn("item.control = controlLoader.modelData", page)
        self.assertIn("property var control", page)
        window = _read("plugins", "settings", "ControlCenterWindow.qml")
        self.assertIn("pageLoader.route = page ? String(page.id || \"\") : \"\"", window)

    def test_thirdparty_probe_fixture_manifest_and_script(self):
        fixture = SHELL_DIR / "scripts" / "dev" / "probe-thirdparty"
        manifest = engine_manifest.load_manifest(fixture)
        self.assertEqual(manifest.id, "probe-thirdparty")
        self.assertEqual(manifest.kinds, ["overlay"])
        self.assertEqual(manifest.entry_points.get("overlay"), "ProbeOverlayState.qml")
        self.assertEqual(
            [route["id"] for route in manifest.settings],
            ["probe-thirdparty", "probe-controls", "probe-thirdparty.section.overlay"],
        )
        self.assertEqual(manifest.settings[2].get("route"), "probe-thirdparty")
        controls = manifest.settings[1]["controls"]
        self.assertEqual([control["key"] for control in controls], ["enabled", "mode", "level", "label"])
        self.assertEqual(
            [action["id"] for action in manifest.actions],
            ["nyxuri:probe-thirdparty:ping", "nyxuri:probe-thirdparty:mark"],
        )
        for name in ("ProbeOverlayState.qml", "ProbePage.qml", "ProbePageState.qml", "i18n/zh_CN.toml"):
            self.assertTrue((fixture / name).is_file(), name)
        widget_fixture = fixture / "probe.thirdparty"
        widget_manifest = engine_manifest.load_manifest(widget_fixture)
        self.assertEqual(widget_manifest.id, "probe.thirdparty")
        self.assertEqual(widget_manifest.kinds, ["bar-widget"])
        self.assertEqual(widget_manifest.entry_points.get("bar-widget"), "ProbeBarWidgetState.qml")
        self.assertEqual(widget_manifest.bar_widget["icon"], "science")
        self.assertEqual(widget_manifest.bar_widget["options"], "ProbeBarOptions.qml")
        self.assertEqual(widget_manifest.bar_widget["defaults"], {"probeMode": "on"})
        self.assertIs(widget_manifest.bar_widget["materialPill"], True)
        self.assertEqual(widget_manifest.bar_widget["palette"], "tertiary")
        self.assertIs(widget_manifest.bar_widgets[0]["materialPill"], True)
        self.assertEqual(widget_manifest.bar_widgets[0]["palette"], "tertiary")
        widget_qml = (widget_fixture / "ProbeBarWidgetState.qml").read_text(encoding="utf-8")
        self.assertIn("import qs.services", widget_qml)
        self.assertIn("BarClickActions.axisForButton(Qt.LeftButton)", widget_qml)
        self.assertTrue((widget_fixture / "ProbeBarOptions.qml").is_file())
        compositor_fixture = fixture / "probe.compositor"
        compositor_manifest = engine_manifest.load_manifest(compositor_fixture)
        self.assertEqual(compositor_manifest.id, "probe.compositor")
        self.assertEqual(compositor_manifest.category, "compositor")
        self.assertEqual(
            compositor_manifest.compositor["session"],
            [{"env": ["NYXURI_PROBE_COMPOSITOR"], "priority": 100}],
        )
        conflict_fixture = fixture / "probe.conflict"
        conflict_manifest = engine_manifest.load_manifest(conflict_fixture)
        self.assertEqual(conflict_manifest.id, "probe.conflict")
        self.assertEqual([route["id"] for route in conflict_manifest.settings], ["probe-thirdparty"])
        self.assertTrue((conflict_fixture / "i18n" / "zh_CN.toml").is_file())
        zh = tomllib.loads((fixture / "i18n" / "zh_CN.toml").read_text(encoding="utf-8"))
        self.assertEqual(zh["SpotlightActions"]["Probe ping"], "ZH_PROBE_PING")
        self.assertEqual(zh["SpotlightActions"]["Probe mark"], "ZH_PROBE_MARK")
        conflict_zh = tomllib.loads((conflict_fixture / "i18n" / "zh_CN.toml").read_text(encoding="utf-8"))
        self.assertIn("CONFLICT_SENTINEL_SHOULD_NOT_APPLY", conflict_zh["Conflict probe sentinel"])
        sidebar_fixture = fixture / "probe.sidebar"
        sidebar_manifest = engine_manifest.load_manifest(sidebar_fixture)
        self.assertEqual(sidebar_manifest.entry_points, {})
        self.assertEqual(
            [(panel["id"], panel["entry"]) for panel in sidebar_manifest.sidebars],
            [
                ("probe.sidebar.panel", "Panel.qml"),
                ("probe.sidebar.extra", "Panel.qml"),
            ],
        )
        script = (SHELL_DIR / "scripts" / "dev" / "probe-thirdparty.sh").read_text(encoding="utf-8")
        self.assertNotIn("pkill", script)
        self.assertIn("mktemp -d", script)
        for token in (
            "PASS: third-party plugin default off",
            "PASS: third-party bar widget hidden while disabled",
            "PASS: third-party compositor inactive while disabled",
            "PASS: third-party sidebar panel inactive while disabled",
            "PASS: third-party overlay mounted after enable",
            "PASS: third-party QML hot reload applied without shell restart",
            "PASS: third-party bar widget mounted after enable",
            "PASS: third-party compositor selected and mounted after enable",
            "PASS: third-party sidebar panel mounted after enable",
            "PASS: third-party sidebar opens through manifest alias",
            "PASS: third-party sidebar closes through sidebar IPC",
            "PASS: second third-party sidebar panel opens through manifest alias",
            "PASS: second third-party sidebar panel closes through sidebar IPC",
            "PASS: third-party host contract conflict rejected at runtime",
            "PASS: third-party IPC target answers ping",
            "PASS: schema defaults resolved from manifest and derived types",
            "PASS: third-party i18n merged from accepted plugin and conflict dictionary ignored",
            "PASS: third-party action executes through SpotlightCatalog and ActionGateway",
            "PASS: third-party bar widget options registered in BarWidgetRegistry",
            "PASS: third-party settings page loaded",
            "PASS: third-party manifest anchor registered in SettingsSearch",
            "PASS: third-party foreign anchor refused by owner policy",
            "PASS: third-party anchor search reveals page target",
            "PASS: third-party schema settings page opens",
            "PASS: third-party overlay unmounted after disable",
            "PASS: third-party bar widget unmounted after disable",
            "PASS: third-party compositor unmounted after disable",
            "PASS: third-party sidebar panel unmounted after disable",
            "PASS: shell log free of QML errors",
            "FAIL: shell log reports QML errors",
            "--plugin-dir",
            "PASS: external plugin",
            "PASS: external plugin $id settings page opens",
            "first_settings_page",
            "99-probe-language.toml",
        ):
            self.assertIn(token, script)

    def test_extension_control_plane_wiring(self):
        registry = _read("services", "PluginRegistry.qml")
        for token in (
            'import "PluginHostContract.js" as HostContract',
            "validateCandidate: HostContract.validateCandidate",
            "validateHandlers: HostContract.validateHandlers",
            'import "PluginScanProtocol.js" as ScanProtocol',
            "ScanProtocol.run(text",
            "registry.barWidgets = barWidgetRows",
            "registry.compositorPlugins = compositorRows",
            "registry.sidebarPanels = sidebarPanelRows",
            'if (kind === "config" || kind === "bar-widget" || kind === "sidebar")',
            "const recordBarWidgets = Array.isArray(record.barWidgets) ? record.barWidgets : [];",
            "const recordSidebars = Array.isArray(record.sidebars) && record.sidebars.length > 0",
            "panel.entryUrl || record.entryUrls[\"sidebar\"] || \"\"",
            'if (record.category === "compositor" && record.compositor) {',
            "property var barWidgets: []",
            "property var sidebarPanels: []",
            "property var compositorPlugins: []",
        ):
            self.assertIn(token, registry)
        driver = _read("services", "CompositorDriver.qml")
        self.assertIn("CompositorSession.resolve(entries", driver)
        self.assertNotIn("NIRI_SOCKET", driver)
        self.assertNotIn("UMBRIEL_SOCKET", driver)
        self.assertNotIn('_desktopIncludes("niri")', driver)
        self.assertIn("PluginRegistry.compositorPlugins", driver)
        bar_registry = _read("services", "BarWidgetRegistry.qml")
        for token in (
            "PluginRegistry.barWidgets",
            "StateProjection.isEnabledUnit(row.unitId)",
            "function sourceUrl(id)",
            "function optionsUrl(id)",
            "function option(widgetId, entry, key)",
        ):
            self.assertIn(token, bar_registry)
        content = _read("plugins", "bar", "host", "BarCapsule.qml")
        self.assertIn("BarWidgetRegistry.sourceUrl(", content)
        self.assertNotIn("PanelWindow", _read("commons", "CompositorSession.js"))

    def test_capability_and_tool_rows_wiring(self):
        registry = _read("services", "PluginRegistry.qml")
        for token in (
            "property var tools: []",
            "const toolRows = [];",
            "toolRows.push({",
            "unitId: record.id",
            "pluginId: record.id",
            "entryUrl: tool.entryUrl || \"\"",
            "available: true",
            "registry.tools = toolRows",
            "capabilities: Array.isArray(record.compositor.capabilities)",
        ):
            self.assertIn(token, registry)
        driver = _read("services", "CompositorDriver.qml")
        for token in (
            "readonly property var capabilities: CompositorSession.capabilities(",
            "function hasCapability(name)",
            "root.capabilities.indexOf(String(name || \"\")) !== -1",
        ):
            self.assertIn(token, driver)
        service = _read("services", "SuperKeyService.qml")
        self.assertIn('CompositorDriver.hasCapability("super-key-a11y")', service)
        self.assertNotIn('"niri"', service)
        session = _read("commons", "CompositorSession.js")
        for token in ("function capabilities(entries, resolution)", "function hasCapability(entries, resolution, name)"):
            self.assertIn(token, session)

    def test_settings_route_and_action_ids_are_globally_unique(self):
        route_ids = []
        action_ids = []
        for domain, doc in _manifest_docs().items():
            for entry in doc.get("settings", []):
                route_ids.append((entry["id"], domain))
            for action in doc.get("actions", []):
                action_ids.append((action["id"], domain))
        for label, values in (("settings", route_ids), ("actions", action_ids)):
            seen = {}
            duplicates = []
            for value, domain in values:
                if value in seen:
                    duplicates.append((value, seen[value], domain))
                seen[value] = domain
            self.assertEqual(duplicates, [], f"duplicate {label} ids: {duplicates}")

    def test_manifest_texts_resolve_in_supported_catalogs(self):
        translation_languages = shell_translation_languages()
        self.assertIn("zh_CN", translation_languages)
        for lang in translation_languages:
            catalog = _catalog_dict(lang)
            self._assert_manifest_texts_resolve(lang, catalog)
        for lang in shell_language_codes():
            self.assertTrue((SHELL_DIR / "commons" / "i18n" / f"{lang}.toml").is_file(), lang)
        self.assertTrue((SHELL_DIR / "commons" / "i18n" / f"{shell_source_language()}.toml").is_file())

    def _assert_manifest_texts_resolve(self, lang, catalog):
        missing = []
        for domain, doc in _manifest_docs().items():
            def check(key, context, where):
                if not isinstance(key, str) or not key:
                    return
                section = catalog.get(context)
                if isinstance(section, dict) and key in section:
                    return
                if key in catalog:
                    return
                missing.append(f"{lang}:{domain}:{where}:{context}:{key}")
            check(doc.get("label"), "", "label")
            description = doc.get("description")
            if isinstance(description, str):
                check(description, "", "description")
            elif isinstance(description, dict):
                for desc_lang, value in description.items():
                    check(value, "", f"description.{desc_lang}")
            for entry in doc.get("settings", []):
                context = entry.get("context", "")
                entry_id = entry.get("id", "")
                check(entry.get("title"), context, f"settings[{entry_id}].title")
                check(entry.get("description"), context, f"settings[{entry_id}].description")
                for control in entry.get("controls", []):
                    key = control.get("key", "")
                    check(control.get("title"), context, f"control[{key}].title")
                    check(control.get("description"), context, f"control[{key}].description")
                    for option in control.get("options", []) or []:
                        check(option.get("label"), context, f"control[{key}].option")
            for action in doc.get("actions", []):
                search = action.get("search")
                if isinstance(search, dict):
                    context = search.get("context", "")
                    check(search.get("title"), context, "actions.search.title")
                    check(search.get("description"), context, "actions.search.description")
        self.assertEqual(missing, [], f"manifest texts unresolved in {lang}: {missing}")


class TestHostExtensibilityContracts(unittest.TestCase):

    def test_host_ipc_targets_are_the_generic_host_surface(self):
        handlers = _ipc_handlers()
        host_targets = set()
        text = SHELL_QML.read_text(encoding="utf-8")
        for match in re.finditer(r"\bIpcHandler\s*\{", text):
            block = _brace_block(text, match.end() - 1)
            target = re.search(r'\btarget\s*:\s*"([^"]+)"', block)
            if target:
                host_targets.add(target.group(1))
        self.assertEqual(host_targets, {"unit", "plugin", "super-key", "shortcut-map", "theme", "shell", "wallpaper"})
        self.assertIn("shortcut-map", handlers)
        self.assertIn("open", handlers["shortcut-map"])

    def test_host_roles_self_register_and_clean_up(self):
        providers = {
            "sessionLocker": ("shell.lock", ("plugins", "lock", "Lock.qml")),
            "settingsHost": ("shell.settings", ("plugins", "settings", "SettingsHost.qml")),
            "sidebarHost": ("shell.sidebars", ("plugins", "sidebars", "SidebarHostWindow.qml")),
            "islandHost": ("shell.bar", ("plugins", "bar", "island", "DynamicIsland.qml")),
            "launcherHost": ("shell.launcher", ("plugins", "launcher", "LauncherHost.qml")),
            "clipboardHost": ("shell.clipboard", ("plugins", "clipboard", "ClipboardHost.qml")),
            "wallpaperHost": ("shell.wallpaper", ("plugins", "wallpaper", "WallpaperBackground.qml")),
            "sceneHost": ("shell.wallpaper", ("plugins", "wallpaper", "WallpaperBackground.qml")),
            "powerHost": ("shell.power", ("plugins", "power", "IdleHost.qml")),
            "sessionHost": ("shell.power", ("plugins", "power", "SessionHost.qml")),
        }
        for role, (owner, parts) in providers.items():
            text = _read(*parts)
            self.assertIn(f'ActionGateway.registerHost("{role}"', text, role)
            self.assertIn(f'ActionGateway.unregisterHost("{role}"', text, role)
            self.assertIn(f'"{owner}"', text, role)
        gateway = _read("services", "ActionGateway.qml")
        for token in (
            "function registerHost(role, host, owner)",
            "function unregisterHost(role, host, owner)",
            "function hostRoles()",
            "function registerIntentHandler(target, handler, owner)",
            "function unregisterIntentHandler(target, owner)",
            "function unregisterHandlersFor(owner)",
            "Policy.checkHostRegistration(role, owner)",
            "Policy.checkIntentRegistration(key, owner, existingOwner)",
            "Policy.checkIntentRemoval(key, owner, existing.owner)",
            "Policy.unregisterHandlersFor(root._intentHandlers, owner)",
        ):
            self.assertIn(token, gateway)
        self.assertNotIn("dockHost", gateway)
        self.assertIn("root.sessionHost ? root.sessionHost.open(screen) === true : false", gateway)
        self.assertIn("root.sessionHost ? root.sessionHost.close() === true : false", gateway)
        self.assertIn("root.sessionHost ? root.sessionHost.toggle(screen) === true : false", gateway)
        self.assertNotIn("signal sessionOpenRequested", gateway)
        self.assertNotIn("signal settingsOpenRequested", gateway)
        self.assertNotIn("requestPowerSettings", gateway)
        self.assertNotIn("function launchApp", gateway)
        self.assertNotIn("target: ActionGateway", _read("plugins", "power", "SessionHost.qml"))
        self.assertNotIn("target: ActionGateway", _read("plugins", "settings", "SettingsHost.qml"))
        shell = SHELL_QML.read_text(encoding="utf-8")
        self.assertNotIn("modelData.id ===", shell)
        self.assertNotIn("todoService", shell)
        self.assertNotIn("todoService", _read("plugins", "settings", "SettingsHost.qml"))
        self.assertNotIn("executeSearchAction", shell)
        self.assertIn("registerIntentHandler", shell)
        self.assertIn("registerIntentHandler", _read("plugins", "wallpaper", "WallpaperBackground.qml"))

    def test_action_gateway_owner_policy(self):
        node = shutil.which("node")
        if not node:
            self.skipTest("node is required for JS contract checks")

        def module(name, path, exports):
            text = Path(path).read_text(encoding="utf-8")
            lines = [
                line for line in text.splitlines()
                if not line.strip().startswith(".pragma") and not line.strip().startswith(".import")
            ]
            return "const %s = (() => {\n%s\nreturn { %s };\n})();" % (name, "\n".join(lines), exports)

        script = "\n".join([
            module(
                "HostContract",
                SHELL_DIR / "services" / "PluginHostContract.js",
                "isReservedTarget, RESERVED_ACTION_TARGETS",
            ),
            module(
                "Policy",
                SHELL_DIR / "services" / "ActionGatewayPolicy.js",
                "HOST_ROLE_DOMAINS, RESERVED_INTENT_OWNERS, hostOwner, isFirstPartyOwner, "
                "checkHostRegistration, checkIntentRegistration, checkIntentRemoval, unregisterHandlersFor",
            ),
            """
const out = {
  owners: ["sessionLocker", "settingsHost", "sidebarHost", "islandHost", "launcherHost",
           "clipboardHost", "wallpaperHost", "sceneHost", "powerHost", "sessionHost", "dockHost"].map(role => [role, Policy.hostOwner(role)]),
  hostOk: Policy.checkHostRegistration("sessionLocker", "shell.lock"),
  hostWrongOwner: Policy.checkHostRegistration("sessionLocker", "io.github.evil"),
  hostMissingOwner: Policy.checkHostRegistration("sessionLocker", ""),
  hostUnknown: Policy.checkHostRegistration("dockHost", "shell.dock"),
  intentReservedOk: Policy.checkIntentRegistration("wallpaper", "shell.wallpaper", undefined),
  intentReservedAlias: Policy.checkIntentRegistration("shortcut-map", "shell", undefined),
  intentReservedThirdParty: Policy.checkIntentRegistration("wallpaper", "io.github.evil", undefined),
  intentReservedSwitch: Policy.checkIntentRegistration("lock", "shell.lock", undefined),
  intentReservedNoOwner: Policy.checkIntentRegistration("shortcut-map", "", undefined),
  intentNewOk: Policy.checkIntentRegistration("probe.intent", "io.github.probe", undefined),
  intentSameOwner: Policy.checkIntentRegistration("probe.intent", "io.github.probe", "io.github.probe"),
  intentConflict: Policy.checkIntentRegistration("probe.intent", "io.github.other", "io.github.probe"),
  intentFirstPartyGuard: Policy.checkIntentRegistration("probe.intent", "io.github.other", "shell.bar"),
  intentFirstPartyTakeover: Policy.checkIntentRegistration("probe.intent", "shell.bar", "io.github.probe"),
  intentLegacyOk: Policy.checkIntentRegistration("probe.intent", undefined, undefined),
  removalOwned: Policy.checkIntentRemoval("wallpaper", "shell.wallpaper", "shell.wallpaper"),
  removalMissingOwner: Policy.checkIntentRemoval("wallpaper", undefined, "shell.wallpaper"),
  removalWrongOwner: Policy.checkIntentRemoval("wallpaper", "io.github.evil", "shell.wallpaper"),
  removalLegacy: Policy.checkIntentRemoval("probe.intent", undefined, ""),
  removalLegacyOwnerMismatch: Policy.checkIntentRemoval("probe.intent", "io.github.probe", ""),
  removalMissing: Policy.checkIntentRemoval("probe.intent", "io.github.probe", undefined),
  cleanup: Policy.unregisterHandlersFor({
    "wallpaper": {owner: "shell.wallpaper", handler: 1},
    "probe.intent": {owner: "io.github.probe", handler: 2},
    "probe.other": {owner: "io.github.other", handler: 3}
  }, "io.github.probe")
};
console.log(JSON.stringify(out));
""",
        ])
        result = subprocess.run([node, "-"], input=script, capture_output=True, text=True)
        if result.returncode != 0:
            self.fail(result.stderr)
        out = json.loads(result.stdout.strip().splitlines()[-1])
        self.assertEqual(out["owners"], [
            ["sessionLocker", "shell.lock"],
            ["settingsHost", "shell.settings"],
            ["sidebarHost", "shell.sidebars"],
            ["islandHost", "shell.bar"],
            ["launcherHost", "shell.launcher"],
            ["clipboardHost", "shell.clipboard"],
            ["wallpaperHost", "shell.wallpaper"],
            ["sceneHost", "shell.wallpaper"],
            ["powerHost", "shell.power"],
            ["sessionHost", "shell.power"],
            ["dockHost", ""],
        ])
        self.assertEqual(out["hostOk"], {"ok": True, "reason": ""})
        self.assertEqual(out["hostWrongOwner"], {"ok": False, "reason": "reserved-host"})
        self.assertEqual(out["hostMissingOwner"], {"ok": False, "reason": "missing-owner"})
        self.assertEqual(out["hostUnknown"], {"ok": False, "reason": "unknown-role"})
        self.assertEqual(out["intentReservedOk"], {"ok": True, "reason": ""})
        self.assertEqual(out["intentReservedAlias"], {"ok": True, "reason": ""})
        self.assertEqual(out["intentReservedThirdParty"], {"ok": False, "reason": "reserved-target-owner"})
        self.assertEqual(out["intentReservedSwitch"], {"ok": False, "reason": "reserved-target"})
        self.assertEqual(out["intentReservedNoOwner"], {"ok": False, "reason": "reserved-target-owner"})
        self.assertEqual(out["intentNewOk"], {"ok": True, "reason": ""})
        self.assertEqual(out["intentSameOwner"], {"ok": True, "reason": ""})
        self.assertEqual(out["intentConflict"], {"ok": False, "reason": "owner-conflict"})
        self.assertEqual(out["intentFirstPartyGuard"], {"ok": False, "reason": "first-party-owned"})
        self.assertEqual(out["intentFirstPartyTakeover"], {"ok": False, "reason": "owner-conflict"})
        self.assertEqual(out["intentLegacyOk"], {"ok": True, "reason": ""})
        self.assertEqual(out["removalOwned"], {"ok": True, "reason": ""})
        self.assertEqual(out["removalMissingOwner"], {"ok": False, "reason": "owner-required"})
        self.assertEqual(out["removalWrongOwner"], {"ok": False, "reason": "owner-mismatch"})
        self.assertEqual(out["removalLegacy"], {"ok": True, "reason": ""})
        self.assertEqual(out["removalLegacyOwnerMismatch"], {"ok": False, "reason": "owner-mismatch"})
        self.assertEqual(out["removalMissing"], {"ok": False, "reason": "missing-handler"})
        self.assertTrue(out["cleanup"]["removed"])
        self.assertEqual(sorted(out["cleanup"]["handlers"].keys()), ["probe.other", "wallpaper"])

    def test_shortcut_map_and_wallpaper_components_stay_in_host_or_domain(self):
        self.assertTrue((SHELL_DIR / "services" / "ShortcutMap.qml").is_file())
        self.assertFalse((PLUGINS_DIR / "settings" / "ShortcutMap.qml").exists())
        self.assertIn('Qt.resolvedUrl("services/ShortcutMap.qml")', _read("shell.qml"))
        self.assertTrue((SHELL_DIR / "services" / "WallpaperImageViewport.qml").is_file())
        self.assertTrue((SHELL_DIR / "services" / "ZenPaletteRenderer.qml").is_file())
        self.assertTrue((SHELL_DIR / "services" / "shaders" / "qsb" / "zen-palette.frag.qsb").is_file())
        self.assertTrue((PLUGINS_DIR / "wallpaper" / "WallpaperColorPicker.qml").is_file())
        self.assertIn("ActionGateway.wallpaperHost.openColorPicker", _read("plugins", "settings", "ProfileBannerEditor.qml"))
        self.assertIn('Qt.resolvedUrl("../../services/WallpaperImageViewport.qml")', _read("plugins", "lock", "DefaultLock.qml"))

    def test_no_dynamic_cross_plugin_loads(self):
        pattern = re.compile(r'Qt\.resolvedUrl\(\s*"([^"]+\.(?:qml|js))"\s*\)|Qt\.createComponent\(\s*"([^"]+\.(?:qml|js))"\s*\)')
        violations = []
        files = [SHELL_QML] + list(SHELL_DIR.joinpath("services").rglob("*.qml")) + list(PLUGINS_DIR.rglob("*.qml"))
        for path in files:
            rel = path.relative_to(SHELL_DIR).as_posix()
            current = path.relative_to(PLUGINS_DIR).parts[0].lower() if rel.startswith("plugins/") else ""
            text = path.read_text(encoding="utf-8")
            for match in pattern.finditer(text):
                target = match.group(1) or match.group(2)
                resolved = (path.parent / target).resolve()
                try:
                    target_rel = resolved.relative_to(PLUGINS_DIR.resolve()).as_posix()
                except ValueError:
                    continue
                domain = target_rel.split("/")[0].lower()
                if domain != current:
                    violations.append(f"{rel}: {target} -> {domain}")
        self.assertEqual(violations, [])


if __name__ == "__main__":
    unittest.main()
