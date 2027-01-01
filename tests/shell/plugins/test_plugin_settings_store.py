import json
import re
import shutil
import subprocess
import unittest
from pathlib import Path

from nyxuri.deploy import manifest as engine_manifest
from tests.utils import SHELL_DIR

PLUGIN_SETTINGS = SHELL_DIR / "services" / "PluginSettings.qml"
SETTINGS_SEARCH = SHELL_DIR / "services" / "shell" / "SettingsSearch.qml"
SETTINGS_SEARCH_POLICY = SHELL_DIR / "services" / "shell" / "SettingsSearchPolicy.js"
SETTINGS_SEARCH_ANCHOR = SHELL_DIR / "services" / "surfaces" / "SettingsSearchAnchor.qml"
SETTINGS_PAGE_HOST = SHELL_DIR / "plugins" / "settings" / "SettingsPageHost.qml"
CONTROL_CENTER_WINDOW = SHELL_DIR / "plugins" / "settings" / "ControlCenterWindow.qml"
SHELL_PLUGINS = SHELL_DIR / "plugins"


def _eval(body):
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node is unavailable")
    prefix = (
        "const fs = require('fs');\n"
        "const path = require('path');\n"
        f"const SHELL = {json.dumps(str(SHELL_DIR))};\n"
        "function load(rel, names) {\n"
        "  let code = fs.readFileSync(path.join(SHELL, rel), 'utf-8');\n"
        "  code = code.replace(/^\\.pragma library\\s*$/m, '');\n"
        "  return new Function(code + '\\nreturn {' + names.join(',') + '};')();\n"
        "}\n"
    )
    res = subprocess.run([node, "-e", prefix + body], capture_output=True, text=True)
    if res.returncode != 0:
        raise AssertionError("node eval failed: " + res.stderr[-4000:])
    return json.loads(res.stdout.strip().splitlines()[-1])


STORE_NAMES = [
    "isPluginId",
    "isLeafKey",
    "fullKey",
    "ownsKey",
    "read",
    "write",
    "reset",
    "fromConfigSection",
]


class PluginSettingsStoreTest(unittest.TestCase):

    def test_full_key_is_unambiguous(self):
        data = _eval(
            "const Store = load('services/config/PluginSettingsStore.js', "
            + json.dumps(STORE_NAMES) + ");\n"
            "console.log(JSON.stringify({\n"
            "  a: Store.fullKey('a', 'b'),\n"
            "  ab: Store.fullKey('a.b', 'c'),\n"
            "  shell: Store.fullKey('shell.bar', 'probe-enabled'),\n"
            "  rev: Store.fullKey('io.github.plugin', 'enabled'),\n"
            "  dottedKey: Store.fullKey('a', 'b.c'),\n"
            "  colonKey: Store.fullKey('a', 'b:c'),\n"
            "  slashKey: Store.fullKey('a', 'b/c'),\n"
            "  emptyKey: Store.fullKey('a', ''),\n"
            "  badId: Store.fullKey('/evil', 'k'),\n"
            "  underscore: Store.fullKey('a', '_k'),\n"
            "  validIds: ['a', 'a.b', 'shell.bar', 'probe-thirdparty', 'io.github.x'].map(Store.isPluginId),\n"
            "  leafKeys: ['enabled', 'probe-enabled', 'probeMode', '1'].map(Store.isLeafKey),\n"
            "  badLeaves: ['a.b', 'a:b', '_x', 'x/y', ''].map(Store.isLeafKey)\n"
            "}));\n"
        )
        self.assertEqual(data["a"], "a/b")
        self.assertEqual(data["ab"], "a.b/c")
        self.assertEqual(data["shell"], "shell.bar/probe-enabled")
        self.assertEqual(data["rev"], "io.github.plugin/enabled")
        self.assertEqual(data["dottedKey"], "")
        self.assertEqual(data["colonKey"], "")
        self.assertEqual(data["slashKey"], "")
        self.assertEqual(data["emptyKey"], "")
        self.assertEqual(data["badId"], "")
        self.assertEqual(data["underscore"], "")
        self.assertEqual(data["validIds"], [True, True, True, True, True])
        self.assertEqual(data["leafKeys"], [True, True, True, True])
        self.assertEqual(data["badLeaves"], [False, False, False, False, False])

    def test_reset_is_exact_for_dotted_plugin_ids(self):
        data = _eval(
            "const Store = load('services/config/PluginSettingsStore.js', "
            + json.dumps(STORE_NAMES) + ");\n"
            "let values = {};\n"
            "values = Store.write(values, 'a', 'b', 1);\n"
            "values = Store.write(values, 'a.b', 'c', 2);\n"
            "values = Store.write(values, 'a', 'd', false);\n"
            "const before = {\n"
            "  a: Store.read(values, 'a', 'b'),\n"
            "  ab: Store.read(values, 'a.b', 'c'),\n"
            "  falseValue: Store.read(values, 'a', 'd')\n"
            "};\n"
            "const reset = Store.reset(values, 'a');\n"
            "const after = {\n"
            "  removed: reset.removedKeys.slice().sort(),\n"
            "  a: Store.read(reset.values, 'a', 'b'),\n"
            "  ab: Store.read(reset.values, 'a.b', 'c'),\n"
            "  keys: Object.keys(reset.values)\n"
            "};\n"
            "console.log(JSON.stringify({before, after}));\n"
        )
        self.assertEqual(data["before"]["a"], {"found": True, "value": 1})
        self.assertEqual(data["before"]["ab"], {"found": True, "value": 2})
        self.assertEqual(data["before"]["falseValue"], {"found": True, "value": False})
        self.assertEqual(data["after"]["removed"], ["b", "d"])
        self.assertEqual(data["after"]["a"], {"found": False})
        self.assertEqual(data["after"]["ab"], {"found": True, "value": 2})
        self.assertEqual(data["after"]["keys"], ["a.b"])

    def test_falsy_values_and_config_section_roundtrip(self):
        data = _eval(
            "const Store = load('services/config/PluginSettingsStore.js', "
            + json.dumps(STORE_NAMES) + ");\n"
            "const section = {\n"
            "  'probe-thirdparty': { enabled: false, mode: 'first', level: 0, label: '' },\n"
            "  'a.b': { c: true },\n"
            "  bad: 'not-a-table'\n"
            "};\n"
            "const values = Store.fromConfigSection(section);\n"
            "console.log(JSON.stringify({\n"
            "  enabled: Store.read(values, 'probe-thirdparty', 'enabled'),\n"
            "  mode: Store.read(values, 'probe-thirdparty', 'mode'),\n"
            "  level: Store.read(values, 'probe-thirdparty', 'level'),\n"
            "  label: Store.read(values, 'probe-thirdparty', 'label'),\n"
            "  nested: Store.read(values, 'a.b', 'c'),\n"
            "  bad: Store.read(values, 'bad', 'x'),\n"
            "  missing: Store.read(values, 'probe-thirdparty', 'missing'),\n"
            "  invalidRead: Store.read(values, 'probe-thirdparty', 'a.b'),\n"
            "  invalidWrite: Store.write(values, 'probe-thirdparty', 'a.b', 1),\n"
            "  emptySection: Store.fromConfigSection(null)\n"
            "}));\n"
        )
        self.assertEqual(data["enabled"], {"found": True, "value": False})
        self.assertEqual(data["mode"], {"found": True, "value": "first"})
        self.assertEqual(data["level"], {"found": True, "value": 0})
        self.assertEqual(data["label"], {"found": True, "value": ""})
        self.assertEqual(data["nested"], {"found": True, "value": True})
        self.assertEqual(data["bad"], {"found": False})
        self.assertEqual(data["missing"], {"found": False})
        self.assertEqual(data["invalidRead"], {"found": False})
        self.assertIsNone(data["invalidWrite"])
        self.assertEqual(data["emptySection"], {})

    def test_ownership_check_scopes_keys_to_the_declaring_plugin(self):
        routes = [
            {"pluginId": "a", "controls": [{"key": "enabled"}, {"key": "level"}]},
            {"pluginId": "a.b", "controls": [{"key": "enabled"}, {"key": "mode"}]},
            {"pluginId": "shell.bar", "controls": []},
        ]
        data = _eval(
            "const Store = load('services/config/PluginSettingsStore.js', "
            + json.dumps(STORE_NAMES) + ");\n"
            "const routes = " + json.dumps(routes) + ";\n"
            "console.log(JSON.stringify({\n"
            "  aEnabled: Store.ownsKey(routes, 'a', 'enabled'),\n"
            "  aOther: Store.ownsKey(routes, 'a', 'mode'),\n"
            "  abEnabled: Store.ownsKey(routes, 'a.b', 'enabled'),\n"
            "  abMode: Store.ownsKey(routes, 'a.b', 'mode'),\n"
            "  bar: Store.ownsKey(routes, 'shell.bar', 'enabled'),\n"
            "  badKey: Store.ownsKey(routes, 'a', 'a.b'),\n"
            "  badRoutes: Store.ownsKey(null, 'a', 'enabled')\n"
            "}));\n"
        )
        self.assertEqual(
            data,
            {
                "aEnabled": True,
                "aOther": False,
                "abEnabled": True,
                "abMode": True,
                "bar": False,
                "badKey": False,
                "badRoutes": False,
            },
        )

    def test_plugin_settings_qml_uses_exact_store_contract(self):
        source = PLUGIN_SETTINGS.read_text(encoding="utf-8")
        for token in (
            'import "config/PluginSettingsStore.js" as SettingsStore',
            "return SettingsStore.fullKey(pluginId, key);",
            "SettingsStore.read(root.values, pluginId, key)",
            "SettingsStore.write(root.values, pluginId, key, val)",
            "SettingsStore.reset(root.values, pluginId)",
            "SettingsStore.fromConfigSection(plugins)",
            "SettingsStore.isPluginId(pluginId)",
            "SettingsStore.isLeafKey(key)",
            "SettingsStore.ownsKey(PluginRegistry.settingsRoutes, pluginId, key)",
            "root.valueChanged(root.fullKey(pluginId, key));",
            "result.removedKeys",
        ):
            self.assertIn(token, source, token)
        for forbidden in (
            'pluginId + "." + key',
            "pluginId + '.' + key",
            "k.indexOf(prefix) === 0",
            "next[id] = val",
        ):
            self.assertNotIn(forbidden, source, forbidden)


class SettingsSearchAnchorPolicyTest(unittest.TestCase):

    def _real_anchors(self):
        rows = []
        for domain_dir in sorted(SHELL_PLUGINS.iterdir()):
            if not domain_dir.is_dir() or domain_dir.name == "__pycache__":
                continue
            m = engine_manifest.load_manifest(domain_dir, namespace="shell.")
            for entry in m.settings:
                if "route" in entry:
                    rows.append(
                        {
                            "id": entry["id"],
                            "pluginId": m.id,
                            "pluginDomain": domain_dir.name,
                            "route": entry["route"],
                        }
                    )
        return rows

    def test_declared_owner_and_first_wins_policy(self):
        anchors = self._real_anchors()
        self.assertGreater(len(anchors), 40)
        sample = anchors[0]
        policy_names = ["declaredAnchor", "declaredOwner", "canRegister"]
        data = _eval(
            "const Policy = load('services/shell/SettingsSearchPolicy.js', "
            + json.dumps(policy_names) + ");\n"
            "const anchors = " + json.dumps(anchors) + ";\n"
            "const anchorId = " + json.dumps(sample["id"]) + ";\n"
            "const owner = " + json.dumps(sample["pluginId"]) + ";\n"
            "const first = {anchorId: anchorId, owner: owner};\n"
            "const second = {anchorId: anchorId, owner: owner};\n"
            "const registered = {};\n"
            "registered[anchorId] = first;\n"
            "console.log(JSON.stringify({\n"
            "  owner: Policy.declaredOwner(anchors, anchorId),\n"
            "  unknownOwner: Policy.declaredOwner(anchors, 'thirdparty.not-declared'),\n"
            "  firstOk: Policy.canRegister(anchors, {}, first),\n"
            "  missingOwner: Policy.canRegister(anchors, {}, {anchorId: anchorId}),\n"
            "  badOwnerType: Policy.canRegister(anchors, {}, {anchorId: anchorId, owner: 7}),\n"
            "  undeclaredMissingOwner: Policy.canRegister(anchors, {}, {anchorId: 'thirdparty.not-declared'}),\n"
            "  sameAgain: Policy.canRegister(anchors, registered, first),\n"
            "  overwrite: Policy.canRegister(anchors, registered, second),\n"
            "  undeclared: Policy.canRegister(anchors, {}, {anchorId: 'thirdparty.not-declared'}),\n"
            "  emptyId: Policy.canRegister(anchors, {}, {anchorId: ''}),\n"
            "  invalid: Policy.canRegister(anchors, {}, null),\n"
            "  wrongOwner: Policy.canRegister(anchors, {}, {anchorId: anchorId, owner: 'io.evil.plugin'}),\n"
            "  rightOwner: Policy.canRegister(anchors, {}, {anchorId: anchorId, owner: owner}),\n"
            "  allOwners: anchors.every(function (row) { return Policy.declaredOwner(anchors, row.id) === row.pluginId; })\n"
            "}));\n"
        )
        self.assertEqual(data["owner"], sample["pluginId"])
        self.assertEqual(data["unknownOwner"], "")
        self.assertEqual(data["firstOk"], {"ok": True, "owner": sample["pluginId"], "reason": ""})
        self.assertEqual(data["missingOwner"]["ok"], False)
        self.assertIn("missing its owner", data["missingOwner"]["reason"])
        self.assertEqual(data["missingOwner"]["owner"], sample["pluginId"])
        self.assertEqual(data["badOwnerType"]["ok"], False)
        self.assertIn("missing its owner", data["badOwnerType"]["reason"])
        self.assertEqual(data["undeclaredMissingOwner"]["ok"], False)
        self.assertIn("not declared", data["undeclaredMissingOwner"]["reason"])
        self.assertEqual(data["sameAgain"]["ok"], True)
        self.assertEqual(data["overwrite"]["ok"], False)
        self.assertIn("already registered", data["overwrite"]["reason"])
        self.assertEqual(data["undeclared"]["ok"], False)
        self.assertIn("not declared", data["undeclared"]["reason"])
        self.assertEqual(data["emptyId"]["ok"], False)
        self.assertEqual(data["invalid"]["ok"], False)
        self.assertEqual(data["wrongOwner"]["ok"], False)
        self.assertIn("owned by", data["wrongOwner"]["reason"])
        self.assertEqual(data["rightOwner"]["ok"], True)
        self.assertTrue(data["allOwners"])

    def test_owner_context_is_injected_before_page_construction(self):
        window = CONTROL_CENTER_WINDOW.read_text(encoding="utf-8")
        host = SETTINGS_PAGE_HOST.read_text(encoding="utf-8")
        anchor = SETTINGS_SEARCH_ANCHOR.read_text(encoding="utf-8")
        policy = SETTINGS_SEARCH_POLICY.read_text(encoding="utf-8")

        owner_assignment = 'pageLoader.owner = page ? String(page.pluginId || "") : ""'
        source_assignment = "pageLoader.source = target"
        self.assertIn(owner_assignment, window)
        self.assertIn(source_assignment, window)
        self.assertLess(window.index(owner_assignment), window.index(source_assignment))

        for token in (
            'property string owner: ""',
            "function contextOwner()",
            '"searchAnchorOwner" in item',
            'property string searchAnchorOwner: ""',
            "searchAnchorOwner: root.owner || root.contextOwner()",
        ):
            self.assertIn(token, host, token)
        create_index = host.index("pageComponent.createObject(")
        load_index = host.index("next.load(source, prewarmed)")
        self.assertLess(create_index, load_index)
        self.assertLess(host.index("searchAnchorOwner: root.owner || root.contextOwner()"), load_index)

        for token in (
            'property string owner: ""',
            "function resolveOwner()",
            '"searchAnchorOwner" in item',
            "root.owner = root.resolveOwner();",
            "SettingsSearch.registerSearchAnchor(root);",
        ):
            self.assertIn(token, anchor, token)
        self.assertLess(anchor.index("root.owner = root.resolveOwner();"), anchor.index("SettingsSearch.registerSearchAnchor(root);"))

        self.assertIn('typeof anchor.owner !== "string" || anchor.owner === ""', policy)
        self.assertIn("anchor.owner !== owner", policy)
        self.assertIn("missing its owner", policy)

    def test_first_party_anchor_sources_match_declared_owner_domain(self):
        owners = {}
        for domain_dir in sorted(SHELL_PLUGINS.iterdir()):
            if not domain_dir.is_dir() or domain_dir.name == "__pycache__":
                continue
            manifest = engine_manifest.load_manifest(domain_dir, namespace="shell.")
            for entry in manifest.settings:
                if "route" in entry:
                    owners[entry["id"]] = (domain_dir.name, manifest.id)
        sources = {}
        for qml in SHELL_PLUGINS.rglob("*.qml"):
            text = qml.read_text(encoding="utf-8")
            for match in re.finditer(r"SettingsSearchAnchor\s*\{([^}]*)\}", text, re.S):
                found = re.search(r'anchorId\s*:\s*"([^"]+)"', match.group(1))
                if found:
                    sources.setdefault(found.group(1), []).append(qml)
        missing = sorted(anchor_id for anchor_id in owners if anchor_id not in sources)
        mismatched = []
        for anchor_id, files in sources.items():
            if anchor_id not in owners:
                continue
            domain, _plugin_id = owners[anchor_id]
            for path in files:
                relative = path.relative_to(SHELL_PLUGINS)
                if relative.parts[0] != domain:
                    mismatched.append(f"{anchor_id}: {relative} is not under {domain}")
        self.assertEqual(missing, [])
        self.assertEqual(mismatched, [])

    def test_settings_search_uses_policy_and_identity_unregister(self):
        source = SETTINGS_SEARCH.read_text(encoding="utf-8")
        for token in (
            'import "SettingsSearchPolicy.js" as SearchPolicy',
            "SearchPolicy.canRegister(PluginRegistry.settingsAnchors, root._anchorMap, anchor)",
            "refused anchor registration",
            'decision.reason.indexOf("not declared") >= 0',
            "root._anchorMap[anchor.anchorId] !== anchor",
            "flushPendingAnchors",
            "_pendingAnchors",
            "function onPluginsChanged()",
        ):
            self.assertIn(token, source, token)


if __name__ == "__main__":
    unittest.main()
