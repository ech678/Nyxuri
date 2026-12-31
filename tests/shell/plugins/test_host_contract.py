import json
import re
import shutil
import subprocess
import unittest
from pathlib import Path

from tests.utils import REPO_ROOT, SHELL_DIR

CONTRACT = SHELL_DIR / "services" / "plugins" / "PluginHostContract.js"
PROTOCOL_SPEC = SHELL_DIR / "services" / "plugins" / "ProtocolSpec.js"


def _node_eval(script):
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node is unavailable")
    spec_source = "\n".join(
        line for line in PROTOCOL_SPEC.read_text(encoding="utf-8").splitlines()
        if not line.strip().startswith(".pragma")
    )
    source = CONTRACT.read_text(encoding="utf-8")
    source = "\n".join(
        line for line in source.splitlines()
        if not line.strip().startswith((".pragma", ".import"))
    )
    preamble = "const ProtocolSpec = (function() {\n" + spec_source + "\nreturn { SPEC: SPEC };\n})();\n"
    res = subprocess.run(
        [node, "-"],
        input=preamble + source + "\n" + script,
        capture_output=True,
        text=True,
        check=True,
    )
    return json.loads(res.stdout.strip().splitlines()[-1])


FIXTURES = r"""
const officialBar = {
  id: "shell.bar", domain: "bar", isThirdParty: false,
  settingsRoutes: [{id: "bar", aliases: ["general.bar", "bar"]}],
  settingsAnchors: [
    {id: "bar.modules.tray", aliases: ["pill", "tray"]},
    {id: "bar.modules.components", aliases: ["pill", "components"]}
  ],
  actions: []
};
const officialDock = {
  id: "shell.dock", domain: "dock", isThirdParty: false,
  settingsRoutes: [{id: "dock", aliases: ["general.dock"]}],
  settingsAnchors: [{id: "dock.section.appearance", aliases: ["pill", "blur"]}],
  actions: []
};
const officialSettings = {
  id: "shell.settings", domain: "settings", isThirdParty: false,
  settingsRoutes: [{id: "settings", aliases: ["general.settings"]}],
  settingsAnchors: [{id: "settings.section.log", aliases: ["theme"]}],
  actions: [{id: "nyxuri:shortcut-map:open", target: "shortcut-map", method: "open"}]
};
const officialSidebars = {
  id: "shell.sidebars", domain: "sidebars", isThirdParty: false,
  settingsRoutes: [{id: "sidebar", aliases: ["general.sidebar"]}],
  settingsAnchors: [{id: "sidebar.section.sidebars", aliases: ["sidebar-panel"]}],
  actions: [{id: "nyxuri:sidebar:open:dashboard", target: "sidebar", method: "open"}]
};
const officialLauncher = {
  id: "shell.launcher", domain: "launcher", isThirdParty: false,
  settingsRoutes: [],
  settingsAnchors: [],
  actions: [{id: "nyxuri:spotlight:search", target: "spotlight", method: "search"}]
};
const officialOffice = {
  id: "shell.office", domain: "office", isThirdParty: false,
  settingsRoutes: [],
  settingsAnchors: [],
  actions: [{id: "nyxuri:office:ping", target: "office-target", method: "ping"}]
};
const thirdPartyProbe = {
  id: "probe-plugin", domain: "probe-plugin", isThirdParty: true,
  settingsRoutes: [{id: "probe-route", aliases: ["probe.alias"]}],
  settingsAnchors: [{id: "probe-route.section.a", aliases: ["probe.a"]}],
  actions: [{id: "nyxuri:probe-plugin:ping", target: "probe-plugin", method: "ping"}]
};
const officialRecords = [officialBar, officialDock, officialSettings, officialSidebars, officialLauncher, officialOffice];
const mixedRecords = officialRecords.concat([thirdPartyProbe]);
function candidate(overrides) {
  return Object.assign({
    id: "io.github.candidate.widget",
    domain: "io.github.candidate.widget",
    isThirdParty: true,
    settingsRoutes: [{id: "candidate-route", aliases: ["candidate.alias"]}],
    settingsAnchors: [{id: "candidate-route.section.a", aliases: ["candidate.a"]}],
    actions: [{id: "nyxuri:io.github.candidate.widget:ping", target: "io.github.candidate.widget", method: "ping"}]
  }, overrides || {});
}
"""


class HostContractReservedTargetsTest(unittest.TestCase):
    def test_reserved_targets_cover_first_party_surfaces(self):
        data = _node_eval("""
console.log(JSON.stringify({
  reserved: RESERVED_ACTION_TARGETS.slice().sort(),
  domains: FIRST_PARTY_DOMAINS.slice().sort(),
  reservedSettings: isReservedTarget("settings"),
  reservedLock: isReservedTarget("lock"),
  reservedUnit: isReservedTarget("unit"),
  nonReserved: isReservedTarget("io.github.candidate.target")
}));
""")
        actual_domains = sorted(
            p.name for p in (SHELL_DIR / "plugins").iterdir() if p.is_dir()
        )
        self.assertEqual(data["domains"], actual_domains)
        self.assertTrue(data["reservedSettings"])
        self.assertTrue(data["reservedLock"])
        self.assertTrue(data["reservedUnit"])
        self.assertFalse(data["nonReserved"])

        shell_qml = (SHELL_DIR / "shell.qml").read_text(encoding="utf-8")
        target_pattern = re.compile(r"\bIpcHandler\s*\{")
        target_re = re.compile(r'\btarget\s*:\s*"([^"]+)"')

        def brace_block(text, start):
            depth = 0
            for index in range(start, len(text)):
                if text[index] == "{":
                    depth += 1
                elif text[index] == "}":
                    depth -= 1
                    if depth == 0:
                        return text[start:index + 1]
            return text[start:]

        ipc_targets = set()
        files = [SHELL_DIR / "shell.qml"] + sorted((SHELL_DIR / "plugins").rglob("*.qml"))
        for path in files:
            text = path.read_text(encoding="utf-8")
            for match in target_pattern.finditer(text):
                block = brace_block(text, match.end() - 1)
                found = target_re.search(block)
                if found:
                    ipc_targets.add(found.group(1))
        gateway = (SHELL_DIR / "services" / "ActionGateway.qml").read_text(encoding="utf-8")
        execute_start = gateway.index("function executeIntent(action)")
        execute_end = gateway.index("function execute(", execute_start)
        gateway_targets = set(re.findall(r'\bcase\s+"([^"]+)"\s*:', gateway[execute_start:execute_end]))
        gateway_targets.discard("default")
        expected = set(actual_domains) | ipc_targets | gateway_targets
        self.assertEqual(set(data["reserved"]), expected)


class HostContractClaimsTest(unittest.TestCase):
    def test_claims_from_mixed_records_tolerate_official_duplicate_aliases(self):
        data = _node_eval(FIXTURES + """
const claims = claimsFromRecords(mixedRecords);
console.log(JSON.stringify({
  pluginIds: claims.pluginIds,
  domains: claims.domains,
  settingsIds: claims.settingsIds,
  aliases: claims.aliases,
  actionIds: claims.actionIds,
  targets: claims.targets,
  pillOwner: claims.aliases.pill,
  duplicateAliasCount: Object.keys(claims.aliases).filter(k => k === "pill").length
}));
""")
        self.assertEqual(data["pluginIds"]["shell.bar"], "shell.bar")
        self.assertEqual(data["pluginIds"]["probe-plugin"], "probe-plugin")
        self.assertEqual(data["domains"]["bar"], "shell.bar")
        self.assertEqual(data["domains"]["probe-plugin"], "probe-plugin")
        self.assertEqual(data["settingsIds"]["sidebar"], "shell.sidebars")
        self.assertEqual(data["settingsIds"]["probe-route"], "probe-plugin")
        self.assertEqual(data["aliases"]["pill"], "shell.bar")
        self.assertEqual(data["aliases"]["probe.alias"], "probe-plugin")
        self.assertEqual(data["actionIds"]["nyxuri:spotlight:search"], "shell.launcher")
        self.assertEqual(data["actionIds"]["nyxuri:probe-plugin:ping"], "probe-plugin")
        self.assertEqual(data["targets"]["shortcut-map"], "shell.settings")
        self.assertEqual(data["targets"]["office-target"], "shell.office")
        self.assertEqual(data["targets"]["probe-plugin"], "probe-plugin")
        self.assertEqual(data["duplicateAliasCount"], 1)

    def test_object_map_records_are_accepted(self):
        data = _node_eval(FIXTURES + """
const claims = claimsFromRecords({bar: officialBar, probe: thirdPartyProbe});
console.log(JSON.stringify({bar: claims.pluginIds["shell.bar"], probe: claims.pluginIds["probe-plugin"]}));
""")
        self.assertEqual(data, {"bar": "shell.bar", "probe": "probe-plugin"})


class HostContractToolsTest(unittest.TestCase):
    def test_tool_actions_claims_and_conflicts(self):
        data = _node_eval("""
const existing = [{
  id: "noctalia", domain: "noctalia", isThirdParty: false,
  tools: [{id: "orbit-launcher", action: "launcher"}]
}];
const claims = claimsFromRecords(existing);
const candidate = {
  id: "io.github.candidate", domain: "io.github.candidate", isThirdParty: true,
  settingsRoutes: [], settingsAnchors: [], actions: [],
  tools: [{id: "candidate-launcher", action: "launcher", entry: "tools/run.py"}]
};
const allowed = Object.assign({}, candidate, {
  tools: [{id: "candidate-translate", action: "translate", entry: "tools/run.py"}]
});
console.log(JSON.stringify({
  toolActions: claims.toolActions,
  conflicts: validateCandidate(candidate, existing),
  allowed: validateCandidate(allowed, existing),
  mapConflicts: validateCandidate(candidate, {toolActions: claims.toolActions}),
  own: validateCandidate(candidate, [candidate], {excludeOwner: "io.github.candidate"})
}));
""")
        self.assertEqual(data["toolActions"], {"launcher": "noctalia"})
        self.assertEqual(
            data["conflicts"],
            ["tool action 'launcher' conflicts with existing tool owner 'noctalia'"],
        )
        self.assertEqual(data["allowed"], [])
        self.assertEqual(data["mapConflicts"], data["conflicts"])
        self.assertEqual(data["own"], [])


class HostContractValidationTest(unittest.TestCase):
    def test_clean_third_party_candidate_passes(self):
        data = _node_eval(FIXTURES + """
const c = candidate();
const raw = {
  id: "io.github.raw.widget",
  settings: [{id: "raw-route", aliases: ["raw.alias"]}],
  actions: [{id: "nyxuri:io.github.raw.widget:ping", target: "io.github.raw.widget", method: "ping"}]
};
console.log(JSON.stringify({
  normalized: validateCandidate(c, mixedRecords),
  raw: validateCandidate(raw, mixedRecords),
  empty: validateCandidate(c, [])
}));
""")
        self.assertEqual(data, {"normalized": [], "raw": [], "empty": []})

    def test_route_id_and_alias_collisions(self):
        data = _node_eval(FIXTURES + """
const routeId = validateCandidate(candidate({
  settingsRoutes: [{id: "sidebar", aliases: []}],
  settingsAnchors: [],
  actions: []
}), mixedRecords);
const aliasVsRoute = validateCandidate(candidate({
  settingsRoutes: [{id: "candidate-route", aliases: ["bar"]}],
  settingsAnchors: [],
  actions: []
}), mixedRecords);
const routeIdVsAlias = validateCandidate(candidate({
  settingsRoutes: [{id: "general.bar", aliases: []}],
  settingsAnchors: [],
  actions: []
}), mixedRecords);
const aliasVsAlias = validateCandidate(candidate({
  settingsRoutes: [{id: "candidate-route", aliases: ["pill"]}],
  settingsAnchors: [],
  actions: []
}), mixedRecords);
const aliasVsThirdAlias = validateCandidate(candidate({
  settingsRoutes: [{id: "candidate-route", aliases: ["probe.alias"]}],
  settingsAnchors: [],
  actions: []
}), mixedRecords);
const aliasVsActionId = validateCandidate(candidate({
  settingsRoutes: [{id: "candidate-route", aliases: ["nyxuri:probe-plugin:ping"]}],
  settingsAnchors: [],
  actions: []
}), mixedRecords);
const internalDuplicate = validateCandidate(candidate({
  settingsRoutes: [{id: "candidate-route", aliases: ["dup"]}],
  settingsAnchors: [{id: "candidate-route.section.a", aliases: ["dup"]}],
  actions: []
}), []);
const aliasOwnId = validateCandidate(candidate({
  settingsRoutes: [{id: "own.route", aliases: ["own.route"]}],
  settingsAnchors: [],
  actions: []
}), []);
console.log(JSON.stringify({routeId, aliasVsRoute, routeIdVsAlias, aliasVsAlias, aliasVsThirdAlias, aliasVsActionId, internalDuplicate, aliasOwnId}));
""")
        self.assertIn("settings id 'sidebar' conflicts with existing settings id owned by 'shell.sidebars'", data["routeId"])
        self.assertIn("alias 'bar' conflicts with existing settings id owned by 'shell.bar'", data["aliasVsRoute"])
        self.assertIn("settings id 'general.bar' conflicts with existing alias owned by 'shell.bar'", data["routeIdVsAlias"])
        self.assertIn("alias 'pill' conflicts with existing alias owned by 'shell.bar'", data["aliasVsAlias"])
        self.assertIn("alias 'probe.alias' conflicts with existing alias owned by 'probe-plugin'", data["aliasVsThirdAlias"])
        self.assertIn("alias 'nyxuri:probe-plugin:ping' conflicts with existing action id owned by 'probe-plugin'", data["aliasVsActionId"])
        self.assertIn("duplicate alias 'dup' in candidate", data["internalDuplicate"])
        self.assertIn("alias 'own.route' conflicts with candidate id", data["aliasOwnId"])

    def test_action_id_shape_and_collisions(self):
        data = _node_eval(FIXTURES + """
const officialCollision = validateCandidate(candidate({
  actions: [{id: "nyxuri:spotlight:search", target: "io.github.candidate.widget", method: "search"}]
}), mixedRecords);
const thirdPartyCollision = validateCandidate(candidate({
  actions: [{id: "nyxuri:probe-plugin:ping", target: "io.github.candidate.widget", method: "ping"}]
}), mixedRecords);
const badShape = validateCandidate(candidate({
  actions: [{id: "bad-action-id", target: "io.github.candidate.widget", method: "ping"}]
}), []);
const badArgShape = validateCandidate(candidate({
  actions: [
    {id: "nyxuri:io.github.candidate.widget:ping:arg", target: "io.github.candidate.widget", method: "ping"},
    {id: "nyxuri:io.github.candidate.widget:ping", target: "io.github.candidate.widget", method: "ping"}
  ]
}), []);
console.log(JSON.stringify({officialCollision, thirdPartyCollision, badShape, badArgShape}));
""")
        self.assertIn("action id 'nyxuri:spotlight:search' conflicts with existing action id owned by 'shell.launcher'", data["officialCollision"])
        self.assertIn("action id 'nyxuri:probe-plugin:ping' conflicts with existing action id owned by 'probe-plugin'", data["thirdPartyCollision"])
        self.assertTrue(any("must start with 'nyxuri:io.github.candidate.widget:ping'" in m for m in data["badShape"]))
        self.assertEqual(data["badArgShape"], [])

    def test_reserved_and_colliding_action_targets(self):
        data = _node_eval(FIXTURES + """
const reserved = ["settings", "unit", "lock", "launcher", "shortcut-map", "spotlight", "dock", "power-menu"].map(function(target) {
  return {target: target, conflicts: validateCandidate(candidate({
    actions: [{id: "nyxuri:" + target + ":ping", target: target, method: "ping"}]
  }), mixedRecords)};
});
const officialTarget = validateCandidate(candidate({
  actions: [{id: "nyxuri:office-target:ping", target: "office-target", method: "ping"}]
}), mixedRecords);
const thirdPartyTarget = validateCandidate(candidate({
  actions: [{id: "nyxuri:probe-plugin:other", target: "probe-plugin", method: "other"}]
}), mixedRecords);
const otherPluginId = validateCandidate(candidate({
  actions: [{id: "nyxuri:other-plugin:ping", target: "other-plugin", method: "ping"}]
}), mixedRecords.concat([{id: "other-plugin", domain: "other-plugin", isThirdParty: true, settingsRoutes: [], settingsAnchors: [], actions: []}]));
const ownTarget = validateCandidate(candidate({
  actions: [{id: "nyxuri:io.github.candidate.widget:ping", target: "io.github.candidate.widget", method: "ping"}]
}), mixedRecords);
console.log(JSON.stringify({reserved, officialTarget, thirdPartyTarget, otherPluginId, ownTarget}));
""")
        for item in data["reserved"]:
            self.assertTrue(
                any(f"target '{item['target']}' is reserved for first-party plugins" in m for m in item["conflicts"]),
                item,
            )
        self.assertTrue(any("target 'office-target' conflicts with existing owner 'shell.office'" in m for m in data["officialTarget"]))
        self.assertTrue(any("target 'probe-plugin' conflicts with existing owner 'probe-plugin'" in m for m in data["thirdPartyTarget"]))
        self.assertTrue(any("target 'other-plugin' conflicts with existing owner 'other-plugin'" in m for m in data["otherPluginId"]))
        self.assertEqual(data["ownTarget"], [])

    def test_plugin_identity_rules_and_first_party_baseline(self):
        data = _node_eval(FIXTURES + """
const firstPartyCollision = validateCandidate(candidate({id: "bar", domain: "bar"}), mixedRecords);
const staticDomain = validateCandidate(candidate({id: "bar", domain: "bar"}), []);
const reservedId = validateCandidate(candidate({id: "shell.evil", domain: "shell.evil"}), mixedRecords);
const reservedNy = validateCandidate(candidate({id: "nyxuri.evil", domain: "nyxuri.evil"}), mixedRecords);
const existingId = validateCandidate(candidate({id: "probe-plugin", domain: "probe-plugin"}), mixedRecords);
const domainCollision = validateCandidate(candidate({id: "io.github.candidate.widget", domain: "sidebars"}), mixedRecords);
const firstPartyExplicit = validateCandidate({
  id: "shell.bar", domain: "bar", isThirdParty: false,
  settingsRoutes: [{id: "sidebar", aliases: ["pill"]}],
  actions: [{id: "nyxuri:settings:ping", target: "settings", method: "ping"}]
}, mixedRecords);
const firstPartyInferred = validateCandidate({
  id: "shell.newplugin", domain: "newplugin",
  settingsRoutes: [{id: "bar", aliases: ["pill"]}],
  actions: []
}, mixedRecords);
console.log(JSON.stringify({firstPartyCollision, staticDomain, reservedId, reservedNy, existingId, domainCollision, firstPartyExplicit, firstPartyInferred}));
""")
        self.assertTrue(any("plugin id 'bar' collides with a first-party domain" in m for m in data["firstPartyCollision"]))
        self.assertTrue(any("plugin id 'bar' collides with a first-party domain" in m for m in data["staticDomain"]))
        self.assertTrue(any("plugin id 'shell.evil' uses a reserved namespace" in m for m in data["reservedId"]))
        self.assertTrue(any("plugin id 'nyxuri.evil' uses a reserved namespace" in m for m in data["reservedNy"]))
        self.assertTrue(any("plugin id 'probe-plugin' conflicts with existing plugin 'probe-plugin'" in m for m in data["existingId"]))
        self.assertTrue(any("plugin domain 'sidebars' collides with a first-party domain" in m for m in data["domainCollision"]))
        self.assertEqual(data["firstPartyExplicit"], [])
        self.assertEqual(data["firstPartyInferred"], [])

    def test_official_alias_history_and_self_exclusion(self):
        data = _node_eval(FIXTURES + """
const clean = candidate();
const validAgainstDuplicates = validateCandidate(clean, mixedRecords);
const claims = claimsFromRecords(mixedRecords.concat([clean]));
const excludedClaims = validateCandidate(clean, claims, {excludeOwner: clean.id});
const sameIdentity = validateCandidate(clean, claims);
const selfArray = validateCandidate(clean, mixedRecords.concat([clean]));
const otherSameId = Object.assign({}, clean);
const duplicateIdArray = validateCandidate(clean, mixedRecords.concat([otherSameId]));
const objectMap = validateCandidate(candidate({
  settingsRoutes: [{id: "candidate-route", aliases: ["unique-alias"]}],
  settingsAnchors: [],
  actions: []
}), {bar: officialBar, probe: thirdPartyProbe, dock: officialDock});
console.log(JSON.stringify({validAgainstDuplicates, excludedClaims, sameIdentity, selfArray, duplicateIdArray, objectMap}));
""")
        self.assertEqual(data["validAgainstDuplicates"], [])
        self.assertEqual(data["excludedClaims"], [])
        self.assertTrue(any("plugin id 'io.github.candidate.widget' conflicts with existing plugin" in m for m in data["sameIdentity"]))
        self.assertEqual(data["selfArray"], [])
        self.assertTrue(any("plugin id 'io.github.candidate.widget' conflicts with existing plugin" in m for m in data["duplicateIdArray"]))
        self.assertEqual(data["objectMap"], [])

    def test_mixed_conflict_report_aggregates_rules(self):
        data = _node_eval(FIXTURES + """
const conflicts = validateCandidate(candidate({
  settingsRoutes: [{id: "sidebar", aliases: ["pill", "general.bar"]}],
  settingsAnchors: [],
  actions: [
    {id: "nyxuri:probe-plugin:ping", target: "probe-plugin", method: "ping"},
    {id: "nyxuri:settings:other", target: "settings", method: "other"}
  ]
}), mixedRecords);
console.log(JSON.stringify({conflicts}));
""")
        joined = "\n".join(data["conflicts"])
        self.assertIn("settings id 'sidebar' conflicts with existing settings id owned by 'shell.sidebars'", joined)
        self.assertIn("alias 'pill' conflicts with existing alias owned by 'shell.bar'", joined)
        self.assertIn("alias 'general.bar' conflicts with existing alias owned by 'shell.bar'", joined)
        self.assertIn("action id 'nyxuri:probe-plugin:ping' conflicts with existing action id owned by 'probe-plugin'", joined)
        self.assertIn("action 'nyxuri:settings:other' target 'settings' is reserved for first-party plugins", joined)
        self.assertGreaterEqual(len(data["conflicts"]), 5)


class HostContractIdentityAndHandlerTest(unittest.TestCase):

    def test_plugin_identity_rejects_reserved_action_targets(self):
        data = _node_eval(FIXTURES + """
const reserved = ["sidebar", "spotlight", "theme", "unit", "shell", "shortcut-map", "power-menu"];
console.log(JSON.stringify({
  ids: reserved.map(function (target) {
    return {target: target, conflicts: validateCandidate(candidate({id: target, domain: target}), [])};
  }),
  domains: reserved.map(function (target) {
    return {target: target, conflicts: validateCandidate(candidate({id: "io.github.x", domain: target}), [])};
  }),
  allowed: ["probe.spotlight", "io.github.spotlight", "probe-plugin"].map(function (name) {
    return {name: name, conflicts: validateCandidate(candidate({id: name, domain: name}), [])};
  })
}));
""")
        for item in data["ids"]:
            self.assertIn(
                f"plugin id '{item['target']}' collides with a reserved action target",
                "\n".join(item["conflicts"]),
                item,
            )
        for item in data["domains"]:
            self.assertIn(
                f"plugin domain '{item['target']}' collides with a reserved action target",
                "\n".join(item["conflicts"]),
                item,
            )
        for item in data["allowed"]:
            self.assertEqual(item["conflicts"], [], item)

    def test_handler_claims_and_validation(self):
        data = _node_eval(FIXTURES + """
const handled = {
  id: "probe-handler",
  domain: "probe-handler",
  isThirdParty: true,
  settingsRoutes: [],
  settingsAnchors: [],
  actions: [{id: "nyxuri:probe-handler:ping", target: "probe-handler", method: "ping"}],
  handlers: {ipc: {"probe-handler": ["ping", "other"]}, intents: ["probe.intent"]}
};
const claims = claimsFromRecords([handled]);
const cand = {
  id: "io.github.candidate.widget",
  domain: "io.github.candidate.widget",
  isThirdParty: true,
  settingsRoutes: [],
  settingsAnchors: [],
  actions: [{id: "nyxuri:io.github.candidate.widget:ping", target: "io.github.candidate.widget", method: "ping"}]
};
const clean = validateHandlers(
  {ipc: [{target: "io.github.candidate.widget", methods: ["ping"]}], intents: []},
  cand, [handled]
);
const missing = validateHandlers({ipc: [], intents: []}, cand, [handled]);
const badMethod = validateHandlers(
  {ipc: [{target: "io.github.candidate.widget", methods: ["pong"]}], intents: []},
  cand, [handled]
);
const owner = validateHandlers(
  {ipc: [{target: "probe-handler", methods: ["ping"]}], intents: []},
  cand, [handled]
);
const reserved = validateHandlers(
  {ipc: [{target: "settings", methods: ["open"]}], intents: []},
  cand, [handled]
);
const dup = validateHandlers(
  {ipc: [{target: "io.github.candidate.widget", methods: ["ping"]},
         {target: "io.github.candidate.widget", methods: ["ping"]}], intents: []},
  cand, []
);
const both = validateHandlers(
  {ipc: [{target: "io.github.candidate.widget", methods: ["ping"]}],
   intents: [{target: "io.github.candidate.widget"}]},
  cand, []
);
const intentOk = validateHandlers(
  {ipc: [], intents: [{target: "io.github.candidate.widget"}]},
  cand, []
);
console.log(JSON.stringify({
  claims: {probeHandler: claims.targets["probe-handler"], intent: claims.targets["probe.intent"]},
  clean, missing, badMethod, owner, reserved, dup, both, intentOk
}));
""")
        self.assertEqual(data["claims"], {"probeHandler": "probe-handler", "intent": "probe-handler"})
        self.assertEqual(data["clean"], [])
        self.assertTrue(any(
            "has no IpcHandler or registerIntentHandler in the plugin" in m
            for m in data["missing"]
        ))
        self.assertTrue(any("has no IpcHandler method 'ping'" in m for m in data["badMethod"]))
        self.assertTrue(any(
            "IpcHandler target 'probe-handler' conflicts with existing owner 'probe-handler'" in m
            for m in data["owner"]
        ))
        self.assertTrue(any(
            "IpcHandler target 'settings' is reserved for first-party plugins" in m
            for m in data["reserved"]
        ))
        self.assertIn("duplicate IpcHandler target 'io.github.candidate.widget'", data["dup"])
        self.assertTrue(any(
            "declared as both IpcHandler and registerIntentHandler" in m for m in data["both"]
        ))
        self.assertEqual(data["intentOk"], [])


if __name__ == "__main__":
    unittest.main()
