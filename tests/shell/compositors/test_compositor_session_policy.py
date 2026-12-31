import itertools
import json
import shutil
import subprocess
import unittest

from tests.utils import SHELL_DIR

SESSION_JS = SHELL_DIR / "commons" / "lib" / "CompositorSession.js"

NIRI_RULES = [
    {"desktop": "niri", "env": ["NIRI_SOCKET"], "priority": 30},
    {"desktop": "niri", "priority": 5},
    {"env": ["NIRI_SOCKET"], "priority": 0},
]

UMBRIEL_RULES = [
    {"env": ["UMBRIEL_SOCKET"], "priority": 10},
    {"desktop": "umbriel", "env": ["XDG_RUNTIME_DIR", "WAYLAND_DISPLAY"], "priority": 20},
    {"desktop": "umbriel", "priority": -5},
]

BUILTIN_ENTRIES = [
    {
        "unitId": "shell.niri",
        "id": "niri",
        "domain": "niri",
        "pluginId": "shell.niri",
        "label": "Niri",
        "order": 5,
        "rules": NIRI_RULES,
    },
    {
        "unitId": "shell.umbriel",
        "id": "umbriel",
        "domain": "umbriel",
        "pluginId": "shell.umbriel",
        "label": "Umbriel",
        "order": 6,
        "rules": UMBRIEL_RULES,
    },
]


def _node_eval(script):
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node is unavailable")
    source = SESSION_JS.read_text(encoding="utf-8")
    source = "\n".join(
        line for line in source.splitlines()
        if not line.strip().startswith(".pragma")
    )
    res = subprocess.run(
        [node, "-"],
        input=source + "\n" + script,
        capture_output=True,
        text=True,
        check=True,
    )
    return json.loads(res.stdout.strip().splitlines()[-1])


def _old_detect(d_niri, d_umbriel, s_niri, s_umbriel, runtime, display):
    umbriel_desktop = d_umbriel and runtime and display
    has_umbriel = s_umbriel or umbriel_desktop
    has_niri = s_niri
    if has_umbriel and ((not has_niri) or (not d_niri)):
        return "umbriel"
    if has_niri or d_niri:
        return "niri"
    if d_umbriel:
        return "umbriel"
    return None


class CompositorSessionEquivalenceTest(unittest.TestCase):
    def test_all_64_environment_combinations_match_legacy_predicate(self):
        cases = []
        expected = []
        for d_niri, d_umbriel, s_niri, s_umbriel, runtime, display in itertools.product([0, 1], repeat=6):
            desktop_tokens = []
            if d_niri:
                desktop_tokens.append("niri")
            if d_umbriel:
                desktop_tokens.append("umbriel")
            env = {
                "NIRI_SOCKET": "niri.sock" if s_niri else "",
                "UMBRIEL_SOCKET": "umbriel.sock" if s_umbriel else "",
                "XDG_RUNTIME_DIR": "/run/user/1000" if runtime else "",
                "WAYLAND_DISPLAY": "wayland-1" if display else "",
            }
            cases.append({"env": env, "desktopRaw": ":".join(desktop_tokens)})
            expected.append(_old_detect(d_niri, d_umbriel, s_niri, s_umbriel, runtime, display))
        payload = json.dumps({"entries": BUILTIN_ENTRIES, "cases": cases})
        actual = _node_eval(
            "const payload = " + payload + ";\n"
            "const out = payload.cases.map(function (c) {\n"
            "  const r = resolve(payload.entries, c.env, c.desktopRaw);\n"
            "  return r ? r.domain : null;\n"
            "});\n"
            "console.log(JSON.stringify(out));\n"
        )
        self.assertEqual(len(actual), 64)
        for index, (got, want) in enumerate(zip(actual, expected)):
            with self.subTest(case=index):
                self.assertEqual(got, want, cases[index])

    def test_real_and_nested_session_cases(self):
        cases = [
            ("plain sway", "", {}, None),
            ("niri real", "niri", {"NIRI_SOCKET": "s", "XDG_RUNTIME_DIR": "r", "WAYLAND_DISPLAY": "w"}, "niri"),
            ("umbriel real", "umbriel", {"UMBRIEL_SOCKET": "s", "XDG_RUNTIME_DIR": "r", "WAYLAND_DISPLAY": "w"}, "umbriel"),
            ("niri nested in umbriel", "niri", {"NIRI_SOCKET": "s", "UMBRIEL_SOCKET": "outer", "XDG_RUNTIME_DIR": "r", "WAYLAND_DISPLAY": "w"}, "niri"),
            ("umbriel nested in niri", "umbriel", {"NIRI_SOCKET": "outer", "UMBRIEL_SOCKET": "s", "XDG_RUNTIME_DIR": "r", "WAYLAND_DISPLAY": "w"}, "umbriel"),
            ("only niri socket", "", {"NIRI_SOCKET": "s"}, "niri"),
            ("only umbriel socket", "", {"UMBRIEL_SOCKET": "s"}, "umbriel"),
            ("both sockets no desktop", "", {"NIRI_SOCKET": "s", "UMBRIEL_SOCKET": "s"}, "umbriel"),
            ("desktop niri only", "niri", {}, "niri"),
            ("desktop umbriel only", "umbriel", {}, "umbriel"),
            ("colon desktop tokens", "gnome:niri", {}, "niri"),
            ("unknown desktop", "sway", {}, None),
        ]
        payload = json.dumps({"entries": BUILTIN_ENTRIES, "cases": cases})
        actual = _node_eval(
            "const payload = " + payload + ";\n"
            "const out = payload.cases.map(function (c) {\n"
            "  const r = resolve(payload.entries, c[2], c[1]);\n"
            "  return {name: c[0], domain: r ? r.domain : null, pluginId: r ? r.pluginId : null, order: r ? r.order : null, ruleIndex: r ? r.ruleIndex : null, priority: r ? r.priority : null};\n"
            "});\n"
            "console.log(JSON.stringify(out));\n"
        )
        for item, case in zip(actual, cases):
            with self.subTest(name=item["name"]):
                self.assertEqual(item["domain"], case[3])
                if case[3] is not None:
                    self.assertIn(item["pluginId"], ("shell.niri", "shell.umbriel"))
                    self.assertIsInstance(item["order"], int)
                    self.assertIsInstance(item["ruleIndex"], int)
                    self.assertIsInstance(item["priority"], int)


class CompositorSessionRuleTest(unittest.TestCase):
    def test_rule_matches_semantics(self):
        data = _node_eval("""
const env = {NIRI_SOCKET: "sock", XDG_RUNTIME_DIR: "rt", WAYLAND_DISPLAY: "", EMPTY: ""};
const fn = function (name) { return name === "NIRI_SOCKET" ? "sock" : ""; };
console.log(JSON.stringify({
  desktopOnly: ruleMatches({desktop: "niri"}, env, "niri"),
  desktopToken: ruleMatches({desktop: "niri"}, env, "gnome:niri"),
  desktopCase: ruleMatches({desktop: "NIRI"}, env, "niri"),
  desktopMiss: ruleMatches({desktop: "niri"}, env, "umbriel"),
  envOnly: ruleMatches({env: ["NIRI_SOCKET"]}, env, ""),
  envMissing: ruleMatches({env: ["UMBRIEL_SOCKET"]}, env, ""),
  envAll: ruleMatches({desktop: "umbriel", env: ["XDG_RUNTIME_DIR", "WAYLAND_DISPLAY"]}, env, "umbriel"),
  envEmptyValue: ruleMatches({desktop: "umbriel", env: ["XDG_RUNTIME_DIR", "WAYLAND_DISPLAY"]}, env, "umbriel"),
  envFn: ruleMatches({env: ["NIRI_SOCKET"]}, fn, ""),
  neither: ruleMatches({priority: 5}, env, "niri"),
  emptyRule: ruleMatches({}, env, "niri"),
  priorityOnly: ruleMatches({priority: 100}, env, "niri")
}));
""")
        self.assertTrue(data["desktopOnly"])
        self.assertTrue(data["desktopToken"])
        self.assertTrue(data["desktopCase"])
        self.assertFalse(data["desktopMiss"])
        self.assertTrue(data["envOnly"])
        self.assertFalse(data["envMissing"])
        self.assertFalse(data["envAll"])
        self.assertFalse(data["envEmptyValue"])
        self.assertTrue(data["envFn"])
        self.assertFalse(data["neither"])
        self.assertFalse(data["emptyRule"])
        self.assertFalse(data["priorityOnly"])

    def test_env_ok_with_all_required_values(self):
        data = _node_eval("""
console.log(JSON.stringify({
  ok: ruleMatches({desktop: "umbriel", env: ["XDG_RUNTIME_DIR", "WAYLAND_DISPLAY"]}, {XDG_RUNTIME_DIR: "rt", WAYLAND_DISPLAY: "w"}, "umbriel"),
  desktopWithoutSocket: ruleMatches({desktop: "niri", env: ["NIRI_SOCKET"]}, {NIRI_SOCKET: ""}, "niri"),
  emptyEnvArray: ruleMatches({desktop: "niri", env: []}, {}, "niri")
}));
""")
        self.assertTrue(data["ok"])
        self.assertFalse(data["desktopWithoutSocket"])
        self.assertTrue(data["emptyEnvArray"])


class CompositorSessionOrderingTest(unittest.TestCase):
    def test_priority_order_id_and_rule_index_tiebreaks(self):
        entries = [
            {"unitId": "shell.slow", "id": "slow", "domain": "slow", "pluginId": "shell.slow", "label": "Slow", "order": 1, "rules": [{"env": ["A"], "priority": 5}]},
            {"unitId": "shell.fast", "id": "fast", "domain": "fast", "pluginId": "shell.fast", "label": "Fast", "order": 9, "rules": [{"env": ["A"], "priority": 20}]},
            {"unitId": "io.github.desk", "id": "desk", "domain": "desk", "pluginId": "io.github.desk", "label": "Desk", "order": 50, "rules": [{"desktop": "desk", "env": ["A"], "priority": 20}]},
            {"unitId": "io.github.alpha", "id": "alpha", "domain": "alpha", "pluginId": "io.github.alpha", "label": "Alpha", "order": 20, "rules": [{"env": ["B"], "priority": 1}]},
            {"unitId": "io.github.beta", "id": "beta", "domain": "beta", "pluginId": "io.github.beta", "label": "Beta", "order": 15, "rules": [{"env": ["B"], "priority": 1}]},
            {"unitId": "io.github.gamma", "id": "gamma", "domain": "gamma", "pluginId": "io.github.gamma", "label": "Gamma", "order": 15, "rules": [{"env": ["B"], "priority": 1}]},
            {"unitId": "shell.multi", "id": "multi", "domain": "multi", "pluginId": "shell.multi", "label": "Multi", "order": 30, "rules": [
                {"env": ["C"], "priority": 4},
                {"env": ["C"], "priority": 6}
            ]}
        ]
        data = _node_eval(
            "const entries = " + json.dumps(entries) + ";\n"
            "function pick(env, desktop) { const r = resolve(entries, env, desktop); return r ? {domain: r.domain, ruleIndex: r.ruleIndex, priority: r.priority, order: r.order} : null; }\n"
            "console.log(JSON.stringify({a: pick({A: '1'}, ''), b: pick({B: '1'}, ''), c: pick({C: '1'}, ''), desk: pick({A: '1'}, 'desk'), none: pick({}, 'desk')}));\n"
        )
        self.assertEqual(data["a"], {"domain": "fast", "ruleIndex": 0, "priority": 20, "order": 9})
        self.assertEqual(data["b"], {"domain": "beta", "ruleIndex": 0, "priority": 1, "order": 15})
        self.assertEqual(data["c"], {"domain": "multi", "ruleIndex": 1, "priority": 6, "order": 30})
        self.assertEqual(data["desk"], {"domain": "desk", "ruleIndex": 0, "priority": 20, "order": 50})
        self.assertIsNone(data["none"])

    def test_same_priority_prefers_desktop_rule_over_env_only(self):
        entries = [
            {"unitId": "shell.envonly", "id": "envonly", "domain": "envonly", "pluginId": "shell.envonly", "label": "Env Only", "order": 1, "rules": [{"env": ["A"], "priority": 3}]},
            {"unitId": "shell.desktop", "id": "desktop", "domain": "desktop", "pluginId": "shell.desktop", "label": "Desktop", "order": 99, "rules": [{"desktop": "desk", "env": ["A"], "priority": 3}]}
        ]
        data = _node_eval(
            "const entries = " + json.dumps(entries) + ";\n"
            "const r = resolve(entries, {A: '1'}, 'desk');\n"
            "const e = resolve(entries, {A: '1'}, '');\n"
            "console.log(JSON.stringify({desktop: r ? r.domain : null, env: e ? e.domain : null}));\n"
        )
        self.assertEqual(data, {"desktop": "desktop", "env": "envonly"})

    def test_legacy_priority_equivalence_for_contradictory_env(self):
        data = _node_eval(
            "const entries = " + json.dumps(BUILTIN_ENTRIES) + ";\n"
            "const r = resolve(entries, {NIRI_SOCKET: '', UMBRIEL_SOCKET: 's', XDG_RUNTIME_DIR: '', WAYLAND_DISPLAY: ''}, 'niri');\n"
            "console.log(JSON.stringify({domain: r ? r.domain : null, priority: r ? r.priority : null}));\n"
        )
        self.assertEqual(data, {"domain": "umbriel", "priority": 10})

    def test_third_party_entries_and_no_match(self):
        entries = BUILTIN_ENTRIES + [
            {
                "unitId": "io.github.mycomp.driver",
                "id": "mycomp",
                "domain": "mycomp",
                "pluginId": "io.github.mycomp.driver",
                "label": "MyComp",
                "order": 20,
                "rules": [
                    {"desktop": "mycomp", "env": ["MYCOMP_SOCKET"], "priority": 40},
                    {"env": ["MYCOMP_SOCKET"], "priority": 2},
                ],
            }
        ]
        data = _node_eval(
            "const entries = " + json.dumps(entries) + ";\n"
            "function pick(env, desktop) { const r = resolve(entries, env, desktop); return r ? {domain: r.domain, pluginId: r.pluginId, ruleIndex: r.ruleIndex} : null; }\n"
            "console.log(JSON.stringify({\n"
            "  desktop: pick({NIRI_SOCKET: 'outer', MYCOMP_SOCKET: 's'}, 'mycomp'),\n"
            "  socketOnly: pick({MYCOMP_SOCKET: 's'}, ''),\n"
            "  niriStill: pick({NIRI_SOCKET: 's'}, 'niri'),\n"
            "  none: pick({}, ''),\n"
            "  emptyEntries: resolve([], {NIRI_SOCKET: 's'}, 'niri')\n"
            "}));\n"
        )
        self.assertEqual(data["desktop"], {"domain": "mycomp", "pluginId": "io.github.mycomp.driver", "ruleIndex": 0})
        self.assertEqual(data["socketOnly"], {"domain": "mycomp", "pluginId": "io.github.mycomp.driver", "ruleIndex": 1})
        self.assertEqual(data["niriStill"], {"domain": "niri", "pluginId": "shell.niri", "ruleIndex": 0})
        self.assertIsNone(data["none"])
        self.assertIsNone(data["emptyEntries"])

    def test_env_function_and_return_shape(self):
        entries = [
            {"unitId": "io.github.custom", "id": "custom", "domain": "custom", "pluginId": "io.github.custom", "label": "Custom", "order": 7, "rules": [{"env": ["CUSTOM_SOCKET"], "priority": 2}]}
        ]
        data = _node_eval(
            "const entries = " + json.dumps(entries) + ";\n"
            "const r = resolve(entries, function (name) { return name === 'CUSTOM_SOCKET' ? 'yes' : ''; }, '');\n"
            "console.log(JSON.stringify({hasRule: !!(r && r.rule), keys: r ? Object.keys(r).sort() : [], domain: r ? r.domain : null, pluginId: r ? r.pluginId : null, order: r ? r.order : null, priority: r ? r.priority : null, ruleIndex: r ? r.ruleIndex : null}));\n"
        )
        self.assertTrue(data["hasRule"])
        self.assertEqual(data["keys"], ["domain", "order", "pluginId", "priority", "rule", "ruleIndex"])
        self.assertEqual(data["domain"], "custom")
        self.assertEqual(data["pluginId"], "io.github.custom")
        self.assertEqual(data["order"], 7)
        self.assertEqual(data["priority"], 2)
        self.assertEqual(data["ruleIndex"], 0)

    def test_desktop_tiebreak_with_equal_priority_and_different_orders(self):
        entries = [
            {"unitId": "shell.env", "id": "env", "domain": "env", "pluginId": "shell.env", "label": "Env", "order": 1, "rules": [{"env": ["X"], "priority": 0}]},
            {"unitId": "shell.desk", "id": "desk", "domain": "desk", "pluginId": "shell.desk", "label": "Desk", "order": 100, "rules": [{"desktop": "desk", "priority": 0}]}
        ]
        data = _node_eval(
            "const entries = " + json.dumps(entries) + ";\n"
            "const a = resolve(entries, {X: '1'}, 'desk');\n"
            "const b = resolve(entries, {X: '1'}, '');\n"
            "console.log(JSON.stringify({both: a ? a.domain : null, envOnly: b ? b.domain : null}));\n"
        )
        self.assertEqual(data, {"both": "desk", "envOnly": "env"})


class CompositorRegistryRowShapeTest(unittest.TestCase):
    def test_real_registry_rows_resolve_plugin_id_and_domain_separately(self):
        data = _node_eval(
            "const entries = " + json.dumps(BUILTIN_ENTRIES) + ";\n"
            "const niri = resolve(entries, {NIRI_SOCKET: 's'}, 'niri');\n"
            "const umbriel = resolve(entries, {UMBRIEL_SOCKET: 's'}, 'umbriel');\n"
            "const all = entries.concat([{unitId: 'io.github.mycomp.driver', id: 'mycomp', domain: 'mycomp', pluginId: 'io.github.mycomp.driver', label: 'MyComp', order: 20, rules: [{env: ['MYCOMP_SOCKET'], priority: 40}]}]);\n"
            "const tp = resolve(all, {MYCOMP_SOCKET: 's'}, 'mycomp');\n"
            "console.log(JSON.stringify({\n"
            "  niri: niri ? {domain: niri.domain, pluginId: niri.pluginId} : null,\n"
            "  umbriel: umbriel ? {domain: umbriel.domain, pluginId: umbriel.pluginId} : null,\n"
            "  tp: tp ? {domain: tp.domain, pluginId: tp.pluginId} : null,\n"
            "  niriLabel: label(entries, niri),\n"
            "  umbrielLabel: label(entries, umbriel),\n"
            "  tpLabel: label(all, tp),\n"
            "  missingLabel: label(entries, null),\n"
            "  unknownLabel: label(entries, {domain: 'ghost', pluginId: 'shell.ghost'})\n"
            "}));\n"
        )
        self.assertEqual(data["niri"], {"domain": "niri", "pluginId": "shell.niri"})
        self.assertEqual(data["umbriel"], {"domain": "umbriel", "pluginId": "shell.umbriel"})
        self.assertEqual(data["tp"], {"domain": "mycomp", "pluginId": "io.github.mycomp.driver"})
        self.assertEqual(data["niriLabel"], "Niri")
        self.assertEqual(data["umbrielLabel"], "Umbriel")
        self.assertEqual(data["tpLabel"], "MyComp")
        self.assertEqual(data["missingLabel"], "")
        self.assertEqual(data["unknownLabel"], "")

    def test_label_prefers_plugin_id_and_falls_back_to_domain(self):
        data = _node_eval("""
const entries = [
  {id: "niri", domain: "niri", pluginId: "shell.niri", label: "Niri"},
  {id: "alias", domain: "alias", pluginId: "io.github.alias", label: "Alias"},
  {domain: "bare", label: "Bare"}
];
console.log(JSON.stringify({
  pluginId: label(entries, {domain: "other", pluginId: "shell.niri"}),
  noPluginIdMatchDomain: label(entries, {domain: "alias", pluginId: "missing"}),
  domainOnly: label(entries, {domain: "bare", pluginId: ""}),
  empty: label([], {domain: "niri", pluginId: "shell.niri"}),
  nullEntries: label(null, {domain: "niri", pluginId: "shell.niri"})
}));
""")
        self.assertEqual(data, {
            "pluginId": "Niri",
            "noPluginIdMatchDomain": "Alias",
            "domainOnly": "Bare",
            "empty": "",
            "nullEntries": "",
        })

    def test_driver_label_uses_session_label_helper(self):
        driver = (SHELL_DIR / "services" / "CompositorDriver.qml").read_text(encoding="utf-8")
        self.assertIn("CompositorSession.label(PluginRegistry.compositorPlugins, root.sessionResolution)", driver)
        self.assertNotIn("rows[i].pluginId === root.sessionResolution.pluginId", driver)
        self.assertIn("_driver.displayName", driver)


class CompositorCapabilitiesTest(unittest.TestCase):
    def test_capabilities_resolve_from_matching_session_row(self):
        entries = [
            {"unitId": "shell.niri", "id": "niri", "domain": "niri",
             "pluginId": "shell.niri", "label": "Niri", "order": 5,
             "rules": NIRI_RULES, "capabilities": ["super-key-a11y"]},
            {"unitId": "shell.umbriel", "id": "umbriel", "domain": "umbriel",
             "pluginId": "shell.umbriel", "label": "Umbriel", "order": 6,
             "rules": UMBRIEL_RULES, "capabilities": []},
            {"unitId": "io.github.ghost", "id": "ghost", "domain": "ghost",
             "pluginId": "io.github.ghost", "label": "Ghost", "order": 1,
             "rules": [{"env": ["GHOST_SOCKET"], "priority": 50}]},
        ]
        data = _node_eval(
            "const entries = " + json.dumps(entries) + ";\n"
            "const niri = resolve(entries, {NIRI_SOCKET: 's'}, 'niri');\n"
            "const umbriel = resolve(entries, {UMBRIEL_SOCKET: 's'}, 'umbriel');\n"
            "const ghost = resolve(entries, {GHOST_SOCKET: 's'}, 'ghost');\n"
            "console.log(JSON.stringify({\n"
            "  niri: capabilities(entries, niri),\n"
            "  niriHas: hasCapability(entries, niri, 'super-key-a11y'),\n"
            "  umbriel: capabilities(entries, umbriel),\n"
            "  umbrielHas: hasCapability(entries, umbriel, 'super-key-a11y'),\n"
            "  ghost: capabilities(entries, ghost),\n"
            "  ghostHas: hasCapability(entries, ghost, 'super-key-a11y'),\n"
            "  missing: capabilities(entries, null),\n"
            "  emptyName: hasCapability(entries, niri, ''),\n"
            "  domainFallback: capabilities([{domain: 'niri', capabilities: ['super-key-a11y']}], {domain: 'niri', pluginId: 'gone'})\n"
            "}));\n"
        )
        self.assertEqual(data["niri"], ["super-key-a11y"])
        self.assertTrue(data["niriHas"])
        self.assertEqual(data["umbriel"], [])
        self.assertFalse(data["umbrielHas"])
        self.assertEqual(data["ghost"], [])
        self.assertFalse(data["ghostHas"])
        self.assertEqual(data["missing"], [])
        self.assertFalse(data["emptyName"])
        self.assertEqual(data["domainFallback"], ["super-key-a11y"])

    def test_shell_compositor_manifests_declare_capabilities(self):
        import tomllib
        niri = tomllib.loads((SHELL_DIR / "plugins" / "niri" / "manifest.toml").read_text(encoding="utf-8"))
        umbriel = tomllib.loads((SHELL_DIR / "plugins" / "umbriel" / "manifest.toml").read_text(encoding="utf-8"))
        self.assertEqual(niri["compositor"]["capabilities"], ["super-key-a11y"])
        self.assertNotIn("capabilities", umbriel["compositor"])


if __name__ == "__main__":
    unittest.main()
