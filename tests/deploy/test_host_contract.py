import json
import shutil
import subprocess
import unittest

from nyxuri.deploy import host_contract as hc
from tests.utils import SHELL_DIR, TempEnv

CONTRACT_FILE = SHELL_DIR / "services" / "plugins" / "PluginHostContract.js"
PROTOCOL_SPEC_FILE = SHELL_DIR / "services" / "plugins" / "ProtocolSpec.js"

OFFICIAL_BAR = {
    "id": "shell.bar",
    "domain": "bar",
    "isThirdParty": False,
    "settingsRoutes": [{"id": "bar", "aliases": ["general.bar", "bar"]}],
    "settingsAnchors": [
        {"id": "bar.modules.tray", "aliases": ["pill", "tray"]},
        {"id": "bar.modules.components", "aliases": ["pill", "components"]},
    ],
    "actions": [],
}

OFFICIAL_DOCK = {
    "id": "shell.dock",
    "domain": "dock",
    "isThirdParty": False,
    "settingsRoutes": [{"id": "dock", "aliases": ["general.dock"]}],
    "settingsAnchors": [
        {"id": "dock.section.appearance", "aliases": ["pill", "blur"]},
    ],
    "actions": [],
}

OFFICIAL_SETTINGS = {
    "id": "shell.settings",
    "domain": "settings",
    "isThirdParty": False,
    "settingsRoutes": [{"id": "settings", "aliases": ["general.settings"]}],
    "settingsAnchors": [{"id": "settings.section.log", "aliases": ["theme"]}],
    "actions": [
        {"id": "nyxuri:shortcut-map:open", "target": "shortcut-map", "method": "open"},
    ],
}

OFFICIAL_SIDEBARS = {
    "id": "shell.sidebars",
    "domain": "sidebars",
    "isThirdParty": False,
    "settingsRoutes": [{"id": "sidebar", "aliases": ["general.sidebar"]}],
    "settingsAnchors": [
        {"id": "sidebar.section.sidebars", "aliases": ["sidebar-panel"]},
    ],
    "actions": [
        {"id": "nyxuri:sidebar:open:dashboard", "target": "sidebar", "method": "open"},
    ],
}

OFFICIAL_LAUNCHER = {
    "id": "shell.launcher",
    "domain": "launcher",
    "isThirdParty": False,
    "settingsRoutes": [],
    "settingsAnchors": [],
    "actions": [
        {"id": "nyxuri:spotlight:search", "target": "spotlight", "method": "search"},
    ],
}

OFFICIAL_OFFICE = {
    "id": "shell.office",
    "domain": "office",
    "isThirdParty": False,
    "settingsRoutes": [],
    "settingsAnchors": [],
    "actions": [
        {"id": "nyxuri:office:ping", "target": "office-target", "method": "ping"},
    ],
}

THIRD_PARTY_PROBE = {
    "id": "probe-plugin",
    "domain": "probe-plugin",
    "isThirdParty": True,
    "settingsRoutes": [{"id": "probe-route", "aliases": ["probe.alias"]}],
    "settingsAnchors": [
        {"id": "probe-route.section.a", "aliases": ["probe.a"]},
    ],
    "actions": [
        {"id": "nyxuri:probe-plugin:ping", "target": "probe-plugin", "method": "ping"},
    ],
}

OFFICIAL_RECORDS = [
    OFFICIAL_BAR,
    OFFICIAL_DOCK,
    OFFICIAL_SETTINGS,
    OFFICIAL_SIDEBARS,
    OFFICIAL_LAUNCHER,
    OFFICIAL_OFFICE,
]

MIXED_RECORDS = OFFICIAL_RECORDS + [THIRD_PARTY_PROBE]

EXTENSION_RECORDS = [
    {
        "id": "probe.dep.base",
        "domain": "probe.dep.base",
        "isThirdParty": True,
        "settingsRoutes": [],
        "settingsAnchors": [],
        "actions": [],
    },
    {
        "id": "probe.dep.mid",
        "domain": "probe.dep.mid",
        "isThirdParty": True,
        "settingsRoutes": [],
        "settingsAnchors": [],
        "actions": [],
        "dependencies": ["probe.dep.base"],
    },
    {
        "id": "fastfetch",
        "domain": "fastfetch",
        "isThirdParty": False,
        "settingsRoutes": [],
        "settingsAnchors": [],
        "actions": [],
        "dependencies": [],
    },
    {
        "id": "probe.widget.child",
        "domain": "probe.widget.child",
        "isThirdParty": True,
        "settingsRoutes": [],
        "settingsAnchors": [],
        "actions": [],
        "barWidgets": [
            {"id": "probe.widget.child.clock", "icon": "x", "entry": "Clock.qml"},
        ],
    },
    {
        "id": "probe.side.owner",
        "domain": "probe.side.owner",
        "isThirdParty": True,
        "settingsRoutes": [],
        "settingsAnchors": [],
        "actions": [],
        "sidebar": {
            "id": "probe.side.panel",
            "icon": "notes",
            "side": "left",
            "aliases": ["probe.side.owner.alias"],
            "width": 420,
        },
    },
    {
        "id": "probe.multi.owner",
        "domain": "probe.multi.owner",
        "isThirdParty": True,
        "settingsRoutes": [],
        "settingsAnchors": [],
        "actions": [],
        "sidebars": [
            {
                "id": "probe.multi.owner.one",
                "icon": "notes",
                "side": "left",
                "aliases": ["multi-one"],
                "width": 360,
            },
            {
                "id": "probe.multi.owner.two",
                "icon": "widgets",
                "side": "right",
                "aliases": ["multi-two"],
                "width": 420,
            },
        ],
    },
]

CYCLE_RECORDS = EXTENSION_RECORDS + [
    {
        "id": "probe.cycle.a",
        "domain": "probe.cycle.a",
        "isThirdParty": True,
        "settingsRoutes": [],
        "settingsAnchors": [],
        "actions": [],
        "dependencies": ["probe.cycle.b"],
    },
    {
        "id": "probe.cycle.b",
        "domain": "probe.cycle.b",
        "isThirdParty": True,
        "settingsRoutes": [],
        "settingsAnchors": [],
        "actions": [],
        "dependencies": ["io.github.candidate.widget"],
    },
]


def _candidate(**overrides):
    record = {
        "id": "io.github.candidate.widget",
        "domain": "io.github.candidate.widget",
        "isThirdParty": True,
        "settingsRoutes": [
            {"id": "candidate-route", "aliases": ["candidate.alias"]},
        ],
        "settingsAnchors": [
            {"id": "candidate-route.section.a", "aliases": ["candidate.a"]},
        ],
        "actions": [
            {
                "id": "nyxuri:io.github.candidate.widget:ping",
                "target": "io.github.candidate.widget",
                "method": "ping",
            },
        ],
    }
    record.update(overrides)
    return record


def _action(target, method="ping", action_id=None):
    return {
        "id": action_id if action_id is not None else f"nyxuri:{target}:{method}",
        "target": target,
        "method": method,
    }


def _node_eval(script):
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node is unavailable")
    spec_source = "\n".join(
        line for line in PROTOCOL_SPEC_FILE.read_text(encoding="utf-8").splitlines()
        if not line.strip().startswith(".pragma")
    )
    source = CONTRACT_FILE.read_text(encoding="utf-8")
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


def _scenario(candidate, existing=None, exclude_owner=""):
    item = {"candidate": candidate, "existing": existing if existing is not None else []}
    if exclude_owner:
        item["options"] = {"excludeOwner": exclude_owner}
    return item


def _scenarios():
    scenarios = [
        _scenario(_candidate(), MIXED_RECORDS),
        _scenario(_candidate(), []),
        _scenario({
            "id": "io.github.raw.widget",
            "settings": [{"id": "raw-route", "aliases": ["raw.alias"]}],
            "actions": [
                {
                    "id": "nyxuri:io.github.raw.widget:ping",
                    "target": "io.github.raw.widget",
                    "method": "ping",
                }
            ],
        }, MIXED_RECORDS),
        _scenario({
            "id": "io.github.raw.widget",
            "settings": [{"id": "raw-route", "aliases": "raw.alias"}],
        }, MIXED_RECORDS),
        _scenario({
            "id": "io.github.origin.widget",
            "origin": "third-party",
            "settings": [],
        }, MIXED_RECORDS),
        _scenario({
            "id": "bar",
            "origin": "official",
            "settings": [],
        }, MIXED_RECORDS),
        _scenario({
            "id": "shell.newplugin",
            "domain": "newplugin",
            "settingsRoutes": [{"id": "bar", "aliases": ["pill"]}],
            "actions": [],
        }, MIXED_RECORDS),
        _scenario(_candidate(settingsRoutes=[{"id": "sidebar", "aliases": []}],
                             settingsAnchors=[], actions=[]), MIXED_RECORDS),
        _scenario(_candidate(settingsRoutes=[{"id": "candidate-route", "aliases": ["bar"]}],
                             settingsAnchors=[], actions=[]), MIXED_RECORDS),
        _scenario(_candidate(settingsRoutes=[{"id": "general.bar", "aliases": []}],
                             settingsAnchors=[], actions=[]), MIXED_RECORDS),
        _scenario(_candidate(settingsRoutes=[{"id": "candidate-route", "aliases": ["pill"]}],
                             settingsAnchors=[], actions=[]), MIXED_RECORDS),
        _scenario(_candidate(settingsRoutes=[{"id": "candidate-route", "aliases": ["probe.alias"]}],
                             settingsAnchors=[], actions=[]), MIXED_RECORDS),
        _scenario(_candidate(
            settingsRoutes=[{"id": "candidate-route",
                             "aliases": ["nyxuri:probe-plugin:ping"]}],
            settingsAnchors=[], actions=[]), MIXED_RECORDS),
        _scenario(_candidate(
            settingsRoutes=[{"id": "candidate-route", "aliases": ["dup"]}],
            settingsAnchors=[{"id": "candidate-route.section.a", "aliases": ["dup"]}],
            actions=[],
        ), []),
        _scenario(_candidate(
            settingsRoutes=[{"id": "own.route", "aliases": ["own.route"]}],
            settingsAnchors=[], actions=[],
        ), []),
        _scenario(_candidate(
            settingsRoutes=[{"id": "sidebar", "aliases": []},
                            {"id": "sidebar", "aliases": []}],
            settingsAnchors=[], actions=[],
        ), MIXED_RECORDS),
        _scenario(_candidate(actions=[
            _action("io.github.candidate.widget", "search",
                    "nyxuri:spotlight:search"),
        ]), MIXED_RECORDS),
        _scenario(_candidate(actions=[
            _action("io.github.candidate.widget", "ping", "nyxuri:probe-plugin:ping"),
        ]), MIXED_RECORDS),
        _scenario(_candidate(actions=[
            _action("io.github.candidate.widget", "ping", "bad-action-id"),
        ]), []),
        _scenario(_candidate(actions=[
            _action("io.github.candidate.widget", "ping",
                    "nyxuri:io.github.candidate.widget:ping:arg"),
            _action("io.github.candidate.widget", "ping"),
        ]), []),
        _scenario(_candidate(actions=[_action("io.github.candidate.target")]),
                  MIXED_RECORDS),
        _scenario(_candidate(actions=[
            _action("office-target", "ping", "nyxuri:office-target:ping"),
        ]), MIXED_RECORDS),
        _scenario(_candidate(actions=[
            _action("probe-plugin", "other", "nyxuri:probe-plugin:other"),
        ]), MIXED_RECORDS),
        _scenario(_candidate(actions=[
            _action("other-plugin", "ping", "nyxuri:other-plugin:ping"),
        ]), MIXED_RECORDS + [{
            "id": "other-plugin",
            "domain": "other-plugin",
            "isThirdParty": True,
            "settingsRoutes": [],
            "settingsAnchors": [],
            "actions": [],
        }]),
        _scenario(_candidate(id="bar", domain="bar"), MIXED_RECORDS),
        _scenario(_candidate(id="bar", domain="bar"), []),
        _scenario(_candidate(id="shell.evil", domain="shell.evil"), MIXED_RECORDS),
        _scenario(_candidate(id="nyxuri.evil", domain="nyxuri.evil"), MIXED_RECORDS),
        _scenario(_candidate(id="io.github.x", domain="shell.evil"), MIXED_RECORDS),
        _scenario(_candidate(id="probe-plugin", domain="probe-plugin"), MIXED_RECORDS),
        _scenario(_candidate(id="office", domain="office"), MIXED_RECORDS),
        _scenario(_candidate(id="io.github.x", domain="office"), MIXED_RECORDS),
        _scenario(_candidate(id="io.github.x", domain="probe-plugin"), MIXED_RECORDS),
        _scenario(_candidate(domain="sidebars"), MIXED_RECORDS),
        _scenario(_candidate(actions=[
            _action("office", "ping", "nyxuri:office:ping"),
        ]), MIXED_RECORDS),
        _scenario({
            "id": "shell.bar",
            "domain": "bar",
            "isThirdParty": False,
            "settingsRoutes": [{"id": "sidebar", "aliases": ["pill"]}],
            "actions": [_action("settings", "ping", "nyxuri:settings:ping")],
        }, MIXED_RECORDS),
        _scenario(_candidate(), MIXED_RECORDS + [_candidate()]),
        _scenario(_candidate(), MIXED_RECORDS + [_candidate()],
                  "io.github.candidate.widget"),
        _scenario(_candidate(), hc.claims_from_records(MIXED_RECORDS)),
        _scenario(_candidate(), hc.claims_from_records(MIXED_RECORDS + [_candidate()])),
        _scenario(_candidate(), hc.claims_from_records(MIXED_RECORDS + [_candidate()]),
                  "io.github.candidate.widget"),
        _scenario(_candidate(), {"bar": OFFICIAL_BAR, "probe": THIRD_PARTY_PROBE,
                                 "dock": OFFICIAL_DOCK}),
        _scenario(_candidate(
            settingsRoutes=[{"id": "sidebar", "aliases": ["pill", "general.bar"]}],
            settingsAnchors=[],
            actions=[
                _action("probe-plugin", "ping", "nyxuri:probe-plugin:ping"),
                _action("settings", "other", "nyxuri:settings:other"),
            ],
        ), MIXED_RECORDS),
        _scenario(_candidate(actions=[
            {"id": "bad-action-id", "target": "", "method": "ping"},
            _action("settings", "ping", "nyxuri:settings:ping"),
        ]), MIXED_RECORDS),
        _scenario(_candidate(id="spotlight", domain="spotlight"), MIXED_RECORDS),
        _scenario(_candidate(id="spotlight", domain="spotlight"), []),
        _scenario(_candidate(id="sidebar", domain="sidebar"), []),
        _scenario(_candidate(id="sidebar", domain="sidebar"), MIXED_RECORDS),
        _scenario(_candidate(id="theme", domain="theme"), []),
        _scenario(_candidate(id="unit", domain="unit"), MIXED_RECORDS),
        _scenario(_candidate(id="io.github.x", domain="unit"), MIXED_RECORDS),
        _scenario(_candidate(id="io.github.x", domain="spotlight"), []),
        _scenario(_candidate(id="probe.spotlight", domain="probe.spotlight"), MIXED_RECORDS),
        _scenario(_candidate(id="io.github.spotlight", domain="io.github.spotlight"), MIXED_RECORDS),
        _scenario(_candidate(id="probe.plugin", domain="probe.plugin"), MIXED_RECORDS),
        _scenario(_candidate(tools=[
            {"id": "candidate-translate", "action": "translate", "entry": "tools/run.py"},
        ]), MIXED_RECORDS),
        _scenario(_candidate(tools=[
            {"id": "candidate-launcher", "action": "launcher", "entry": "tools/run.py"},
        ]), OFFICIAL_RECORDS + [{
            "id": "noctalia",
            "domain": "noctalia",
            "isThirdParty": False,
            "settingsRoutes": [],
            "settingsAnchors": [],
            "actions": [],
            "tools": [{"id": "orbit-launcher", "action": "launcher"}],
        }]),
        _scenario(_candidate(tools=[
            {"id": "candidate-launcher", "action": "launcher", "entry": "tools/run.py"},
        ]), []),
    ]
    for target in ("settings", "unit", "lock", "launcher", "shortcut-map",
                   "spotlight", "dock", "power-menu", "shell", "theme", "timer"):
        scenarios.append(_scenario(_candidate(actions=[
            _action(target, "ping", f"nyxuri:{target}:ping"),
        ]), MIXED_RECORDS))
    scenarios.extend([
        _scenario(_candidate(dependencies=["probe.dep.mid"]), EXTENSION_RECORDS),
        _scenario(_candidate(dependencies=["fastfetch"]), EXTENSION_RECORDS),
        _scenario(_candidate(dependencies=["shell.bar"]), MIXED_RECORDS),
        _scenario(_candidate(dependencies=["probe.dep.ghost"]), EXTENSION_RECORDS),
        _scenario(_candidate(dependencies=["io.github.candidate.widget"]), EXTENSION_RECORDS),
        _scenario(_candidate(dependencies=["probe.cycle.a"]), CYCLE_RECORDS),
        _scenario(_candidate(dependencies=["probe.dep.mid"]),
                  hc.claims_from_records(EXTENSION_RECORDS)),
        _scenario(_candidate(barWidgets=[
            {"id": "io.github.candidate.widget.clock", "icon": "x", "entry": "Clock.qml"},
            {"id": "io.github.candidate.widget", "icon": "y", "entry": "Main.qml"},
        ]), MIXED_RECORDS),
        _scenario(_candidate(barWidgets=[
            {"id": "io.github.candidate.widget.clock", "icon": "x", "entry": "Clock.qml"},
            {"id": "io.github.candidate.widget.clock", "icon": "y", "entry": "Clock2.qml"},
        ]), []),
        _scenario(_candidate(barWidgets=[
            {"id": "island", "icon": "x", "entry": "Widget.qml"},
        ]), []),
        _scenario(_candidate(id="probe.widget", domain="probe.widget", barWidgets=[
            {"id": "probe.widget.child.clock", "icon": "x", "entry": "Clock.qml"},
        ]), EXTENSION_RECORDS),
        _scenario(_candidate(barWidgets=[
            {"id": "other.plugin.clock", "icon": "x", "entry": "Clock.qml"},
        ]), []),
        _scenario(_candidate(barWidget={"icon": "science"}), MIXED_RECORDS),
        _scenario(_candidate(sidebar={"icon": "notes", "side": "left"}), MIXED_RECORDS),
        _scenario(_candidate(sidebar={
            "id": "io.github.candidate.widget.notes", "icon": "notes",
            "side": "left", "aliases": ["notes", "notebook"], "width": 420,
        }), MIXED_RECORDS),
        _scenario(_candidate(sidebar={"id": "dashboard", "icon": "notes", "side": "left"}),
                  MIXED_RECORDS),
        _scenario(_candidate(sidebar={"id": "notes", "icon": "notes", "side": "left"}),
                  MIXED_RECORDS),
        _scenario(_candidate(sidebar={
            "id": "probe.side.panel", "icon": "notes", "side": "left",
            "aliases": ["probe.side.owner.alias"],
        }), EXTENSION_RECORDS),
        _scenario(_candidate(sidebar={
            "id": "io.github.candidate.widget.notes", "icon": "notes", "side": "left",
            "aliases": ["dashboard"],
        }), MIXED_RECORDS),
        _scenario(_candidate(sidebar={
            "id": "io.github.candidate.widget.notes", "icon": "notes", "side": "left",
            "aliases": ["io.github.candidate.widget.notes"],
        }), MIXED_RECORDS),
        _scenario({
            "id": "probe.side.two",
            "domain": "probe.side.two",
            "isThirdParty": True,
            "settingsRoutes": [],
            "settingsAnchors": [],
            "actions": [],
            "sidebarPanels": [
                {"id": "probe.side.two", "icon": "x", "side": "left", "aliases": []},
                {"id": "probe.side.two", "icon": "y", "side": "right", "aliases": []},
            ],
        }, []),
        _scenario(_candidate(id="probe.multi.candidate", domain="probe.multi.candidate", sidebars=[
            {"id": "probe.multi.candidate.one", "icon": "notes", "side": "left",
             "aliases": ["candidate-one"]},
            {"id": "probe.multi.candidate.two", "icon": "widgets", "side": "right",
             "aliases": ["candidate-two"]},
        ]), EXTENSION_RECORDS),
        _scenario(_candidate(sidebars=[
            {"id": "probe.multi.owner.one", "icon": "notes", "side": "left"},
            {"id": "probe.multi.owner.two", "icon": "widgets", "side": "right",
             "aliases": ["multi-two"]},
        ]), EXTENSION_RECORDS),
        _scenario(_candidate(sidebars=[
            {"id": "dashboard", "icon": "notes", "side": "left"},
        ]), EXTENSION_RECORDS),
        _scenario(_candidate(sidebars=[
            {"id": "probe.multi.dup.one", "icon": "notes", "side": "left"},
            {"id": "probe.multi.dup.one", "icon": "widgets", "side": "right"},
        ]), EXTENSION_RECORDS),
    ])
    return scenarios


class HostContractConstantsParityTest(unittest.TestCase):
    def test_constants_and_predicates_match_shell_contract(self):
        data = _node_eval("""
console.log(JSON.stringify({
  domains: FIRST_PARTY_DOMAINS,
  prefixes: RESERVED_PLUGIN_PREFIXES,
  targets: RESERVED_ACTION_TARGETS,
  reserved: ["settings", "lock", "unit", "io.github.x", ""].map(isReservedTarget),
  thirdParty: [
    {id: "a", isThirdParty: true},
    {id: "shell.a", isThirdParty: false},
    {id: "shell.a"},
    {id: "a"},
    {id: "a", origin: "third-party"},
    {id: "a", origin: "official"},
    {id: "a", origin: "shell"},
    {id: "a", isThirdParty: true, origin: "official"}
  ].map(isThirdPartyRecord)
}));
""")
        self.assertEqual(hc.FIRST_PARTY_DOMAINS, data["domains"])
        self.assertEqual(hc.RESERVED_PLUGIN_PREFIXES, data["prefixes"])
        self.assertEqual(hc.RESERVED_ACTION_TARGETS, data["targets"])
        self.assertEqual(
            [hc.is_reserved_target(target)
             for target in ("settings", "lock", "unit", "io.github.x", "")],
            data["reserved"],
        )
        self.assertEqual(
            [
                hc.is_third_party_record(record)
                for record in (
                    {"id": "a", "isThirdParty": True},
                    {"id": "shell.a", "isThirdParty": False},
                    {"id": "shell.a"},
                    {"id": "a"},
                    {"id": "a", "origin": "third-party"},
                    {"id": "a", "origin": "official"},
                    {"id": "a", "origin": "shell"},
                    {"id": "a", "isThirdParty": True, "origin": "official"},
                )
            ],
            data["thirdParty"],
        )

    def test_reserved_action_targets_include_first_party_surfaces(self):
        for target in ("settings", "lock", "unit", "launcher", "sidebar", "spotlight"):
            self.assertTrue(hc.is_reserved_target(target), target)
        self.assertFalse(hc.is_reserved_target("io.github.candidate.target"))
        self.assertFalse(hc.is_reserved_target(""))
        self.assertFalse(hc.is_reserved_target(None))

    def test_extension_reserved_vocabularies_match_shell_contract(self):
        from nyxuri.deploy import manifest as engine_manifest

        data = _node_eval("""
console.log(JSON.stringify({
  barWidgetIds: RESERVED_BAR_WIDGET_IDS,
  sidebarVocabulary: RESERVED_SIDEBAR_VOCABULARY
}));
""")
        self.assertEqual(data["barWidgetIds"], hc.RESERVED_BAR_WIDGET_IDS)
        self.assertEqual(data["sidebarVocabulary"], hc.RESERVED_SIDEBAR_VOCABULARY)
        self.assertEqual(
            list(engine_manifest.SIDEBAR_BUILTIN_VOCABULARY),
            hc.RESERVED_SIDEBAR_VOCABULARY,
        )


class HostContractClaimsTest(unittest.TestCase):
    def test_claims_cover_ids_domains_settings_aliases_actions_targets(self):
        claims = hc.claims_from_records(MIXED_RECORDS)
        self.assertEqual(claims["pluginIds"]["shell.bar"], "shell.bar")
        self.assertEqual(claims["pluginIds"]["probe-plugin"], "probe-plugin")
        self.assertEqual(claims["domains"]["bar"], "shell.bar")
        self.assertEqual(claims["domains"]["probe-plugin"], "probe-plugin")
        self.assertEqual(claims["settingsIds"]["sidebar"], "shell.sidebars")
        self.assertEqual(claims["settingsIds"]["probe-route"], "probe-plugin")
        self.assertEqual(claims["aliases"]["pill"], "shell.bar")
        self.assertEqual(claims["aliases"]["probe.alias"], "probe-plugin")
        self.assertEqual(claims["actionIds"]["nyxuri:spotlight:search"], "shell.launcher")
        self.assertEqual(claims["actionIds"]["nyxuri:probe-plugin:ping"], "probe-plugin")
        self.assertEqual(claims["targets"]["shortcut-map"], "shell.settings")
        self.assertEqual(claims["targets"]["office-target"], "shell.office")
        self.assertEqual(claims["targets"]["probe-plugin"], "probe-plugin")
        self.assertEqual(claims["targets"]["shell.bar"], "shell.bar")
        self.assertEqual(sum(1 for key in claims["aliases"] if key == "pill"), 1)

    def test_claims_accept_raw_settings_and_maps_and_single_records(self):
        raw = {
            "id": "raw-plugin",
            "settings": [
                {"id": "raw-route", "aliases": "raw.alias"},
                {"id": "raw-route.section.a", "aliases": ["raw.a", ""]},
            ],
        }
        claims = hc.claims_from_records(raw)
        self.assertEqual(claims["settingsIds"], {
            "raw-route": "raw-plugin",
            "raw-route.section.a": "raw-plugin",
        })
        self.assertEqual(claims["aliases"], {
            "raw.alias": "raw-plugin",
            "raw.a": "raw-plugin",
        })
        mapped = hc.claims_from_records({"bar": OFFICIAL_BAR, "probe": THIRD_PARTY_PROBE})
        self.assertEqual(mapped["pluginIds"]["shell.bar"], "shell.bar")
        self.assertEqual(mapped["pluginIds"]["probe-plugin"], "probe-plugin")
        single = hc.claims_from_record(OFFICIAL_SIDEBARS)
        self.assertEqual(single["settingsIds"]["sidebar"], "shell.sidebars")
        self.assertEqual(single["aliases"]["sidebar-panel"], "shell.sidebars")

    def test_claims_cover_all_multi_sidebar_panels(self):
        claims = hc.claims_from_records([{
            "id": "probe.multi.owner",
            "domain": "probe.multi.owner",
            "sidebars": [
                {"id": "probe.multi.owner.one", "aliases": ["multi-one"]},
                {"id": "probe.multi.owner.two", "aliases": ["multi-two", "multi-two-again"]},
            ],
        }])
        self.assertEqual(claims["sidebarIds"], {
            "probe.multi.owner.one": "probe.multi.owner",
            "probe.multi.owner.two": "probe.multi.owner",
        })
        self.assertEqual(claims["sidebarAliases"], {
            "multi-one": "probe.multi.owner",
            "multi-two": "probe.multi.owner",
            "multi-two-again": "probe.multi.owner",
        })

    def test_claims_parity_with_shell_contract(self):
        records = MIXED_RECORDS
        mapped = {"bar": OFFICIAL_BAR, "probe": THIRD_PARTY_PROBE}
        raw = {
            "id": "raw-plugin",
            "settings": [
                {"id": "raw-route", "aliases": "raw.alias"},
                {"id": "raw-route.section.a", "aliases": ["raw.a", ""]},
            ],
        }
        tool_records = [{
            "id": "probe-tools",
            "domain": "probe-tools",
            "isThirdParty": True,
            "tools": [
                {"id": "probe-translate", "action": "translate", "entry": "tools/run.py"},
                {"id": "probe-launcher", "action": "launcher", "entry": "tools/run.py"},
            ],
        }]
        payload = json.dumps([records, mapped, [raw], tool_records])
        data = _node_eval(
            "const payload = " + payload + ";\n"
            "console.log(JSON.stringify(payload.map(claimsFromRecords)));\n"
        )
        self.assertEqual(hc.claims_from_records(records), data[0])
        self.assertEqual(hc.claims_from_records(mapped), data[1])
        self.assertEqual(hc.claims_from_records([raw]), data[2])
        self.assertEqual(hc.claims_from_records(tool_records), data[3])
        self.assertEqual(
            data[3]["toolActions"],
            {"translate": "probe-tools", "launcher": "probe-tools"},
        )


class HostContractValidationTest(unittest.TestCase):
    def test_clean_third_party_candidate_passes(self):
        self.assertEqual(hc.validate_candidate(_candidate(), MIXED_RECORDS), [])
        self.assertEqual(hc.validate_candidate(_candidate(), []), [])
        raw = {
            "id": "io.github.raw.widget",
            "settings": [{"id": "raw-route", "aliases": ["raw.alias"]}],
            "actions": [
                {
                    "id": "nyxuri:io.github.raw.widget:ping",
                    "target": "io.github.raw.widget",
                    "method": "ping",
                }
            ],
        }
        self.assertEqual(hc.validate_candidate(raw, MIXED_RECORDS), [])

    def test_route_id_and_alias_collisions(self):
        cases = [
            (_candidate(settingsRoutes=[{"id": "sidebar", "aliases": []}],
                        settingsAnchors=[], actions=[]),
             "settings id 'sidebar' conflicts with existing settings id owned by 'shell.sidebars'"),
            (_candidate(settingsRoutes=[{"id": "candidate-route", "aliases": ["bar"]}],
                        settingsAnchors=[], actions=[]),
             "alias 'bar' conflicts with existing settings id owned by 'shell.bar'"),
            (_candidate(settingsRoutes=[{"id": "general.bar", "aliases": []}],
                        settingsAnchors=[], actions=[]),
             "settings id 'general.bar' conflicts with existing alias owned by 'shell.bar'"),
            (_candidate(settingsRoutes=[{"id": "candidate-route", "aliases": ["pill"]}],
                        settingsAnchors=[], actions=[]),
             "alias 'pill' conflicts with existing alias owned by 'shell.bar'"),
            (_candidate(settingsRoutes=[{"id": "candidate-route", "aliases": ["probe.alias"]}],
                        settingsAnchors=[], actions=[]),
             "alias 'probe.alias' conflicts with existing alias owned by 'probe-plugin'"),
            (_candidate(settingsRoutes=[{"id": "candidate-route",
                                         "aliases": ["nyxuri:probe-plugin:ping"]}],
                        settingsAnchors=[], actions=[]),
             "alias 'nyxuri:probe-plugin:ping' conflicts with existing action id "
             "owned by 'probe-plugin'"),
            (_candidate(settingsRoutes=[{"id": "candidate-route", "aliases": ["dup"]}],
                        settingsAnchors=[{"id": "candidate-route.section.a", "aliases": ["dup"]}],
                        actions=[]),
             "duplicate alias 'dup' in candidate"),
            (_candidate(settingsRoutes=[{"id": "own.route", "aliases": ["own.route"]}],
                        settingsAnchors=[], actions=[]),
             "alias 'own.route' conflicts with candidate id"),
        ]
        for candidate, message in cases:
            conflicts = hc.validate_candidate(candidate, MIXED_RECORDS)
            self.assertIn(message, conflicts)

    def test_action_id_shape_and_collisions(self):
        official = hc.validate_candidate(_candidate(actions=[
            _action("io.github.candidate.widget", "search", "nyxuri:spotlight:search"),
        ]), MIXED_RECORDS)
        self.assertIn(
            "action id 'nyxuri:spotlight:search' conflicts with existing action id "
            "owned by 'shell.launcher'",
            official,
        )
        third = hc.validate_candidate(_candidate(actions=[
            _action("io.github.candidate.widget", "ping", "nyxuri:probe-plugin:ping"),
        ]), MIXED_RECORDS)
        self.assertIn(
            "action id 'nyxuri:probe-plugin:ping' conflicts with existing action id "
            "owned by 'probe-plugin'",
            third,
        )
        bad = hc.validate_candidate(_candidate(actions=[
            _action("io.github.candidate.widget", "ping", "bad-action-id"),
        ]), [])
        self.assertTrue(any(
            "must start with 'nyxuri:io.github.candidate.widget:ping'" in message
            for message in bad
        ))
        arg_ok = hc.validate_candidate(_candidate(actions=[
            _action("io.github.candidate.widget", "ping",
                    "nyxuri:io.github.candidate.widget:ping:arg"),
            _action("io.github.candidate.widget", "ping"),
        ]), [])
        self.assertEqual(arg_ok, [])

    def test_reserved_and_colliding_action_targets(self):
        for target in ("settings", "unit", "lock", "launcher", "shortcut-map",
                       "spotlight", "dock", "power-menu"):
            conflicts = hc.validate_candidate(_candidate(actions=[
                _action(target, "ping", f"nyxuri:{target}:ping"),
            ]), MIXED_RECORDS)
            self.assertTrue(
                any(
                    f"target '{target}' is reserved for first-party plugins" in message
                    for message in conflicts
                ),
                target,
            )
        official = hc.validate_candidate(_candidate(actions=[
            _action("office-target", "ping", "nyxuri:office-target:ping"),
        ]), MIXED_RECORDS)
        self.assertTrue(any(
            "target 'office-target' conflicts with existing owner 'shell.office'" in message
            for message in official
        ))
        domain_target = hc.validate_candidate(_candidate(actions=[
            _action("office", "ping", "nyxuri:office:ping"),
        ]), MIXED_RECORDS)
        self.assertTrue(any(
            "target 'office' conflicts with existing owner 'shell.office'" in message
            for message in domain_target
        ))
        third = hc.validate_candidate(_candidate(actions=[
            _action("probe-plugin", "other", "nyxuri:probe-plugin:other"),
        ]), MIXED_RECORDS)
        self.assertTrue(any(
            "target 'probe-plugin' conflicts with existing owner 'probe-plugin'" in message
            for message in third
        ))
        other = hc.validate_candidate(_candidate(actions=[
            _action("other-plugin", "ping", "nyxuri:other-plugin:ping"),
        ]), MIXED_RECORDS + [{
            "id": "other-plugin",
            "domain": "other-plugin",
            "isThirdParty": True,
            "settingsRoutes": [],
            "settingsAnchors": [],
            "actions": [],
        }])
        self.assertTrue(any(
            "target 'other-plugin' conflicts with existing owner 'other-plugin'" in message
            for message in other
        ))
        own = hc.validate_candidate(_candidate(), MIXED_RECORDS)
        self.assertEqual(own, [])
        allowed = hc.validate_candidate(_candidate(actions=[
            _action("io.github.candidate.target", "ping",
                    "nyxuri:io.github.candidate.target:ping"),
        ]), MIXED_RECORDS)
        self.assertEqual(allowed, [])

    def test_plugin_identity_rules_and_first_party_baseline(self):
        first_party = hc.validate_candidate(_candidate(id="bar", domain="bar"),
                                            MIXED_RECORDS)
        self.assertTrue(any(
            "plugin id 'bar' collides with a first-party domain" in message
            for message in first_party
        ))
        static = hc.validate_candidate(_candidate(id="bar", domain="bar"), [])
        self.assertTrue(any(
            "plugin id 'bar' collides with a first-party domain" in message
            for message in static
        ))
        reserved = hc.validate_candidate(
            _candidate(id="shell.evil", domain="shell.evil"), MIXED_RECORDS)
        self.assertTrue(any(
            "plugin id 'shell.evil' uses a reserved namespace" in message
            for message in reserved
        ))
        reserved_domain = hc.validate_candidate(
            _candidate(id="io.github.x", domain="shell.evil"), MIXED_RECORDS)
        self.assertTrue(any(
            "plugin domain 'shell.evil' uses a reserved namespace" in message
            for message in reserved_domain
        ))
        existing = hc.validate_candidate(
            _candidate(id="probe-plugin", domain="probe-plugin"), MIXED_RECORDS)
        self.assertTrue(any(
            "plugin id 'probe-plugin' conflicts with existing plugin 'probe-plugin'" in message
            for message in existing
        ))
        domain = hc.validate_candidate(_candidate(domain="sidebars"), MIXED_RECORDS)
        self.assertTrue(any(
            "plugin domain 'sidebars' collides with a first-party domain" in message
            for message in domain
        ))
        id_vs_domain = hc.validate_candidate(
            _candidate(id="office", domain="office"), MIXED_RECORDS)
        self.assertTrue(any(
            "plugin id 'office' conflicts with existing domain of 'shell.office'" in message
            for message in id_vs_domain
        ))
        domain_vs_domain = hc.validate_candidate(
            _candidate(id="io.github.x", domain="office"), MIXED_RECORDS)
        self.assertTrue(any(
            "plugin domain 'office' conflicts with existing domain of 'shell.office'" in message
            for message in domain_vs_domain
        ))
        domain_vs_id = hc.validate_candidate(
            _candidate(id="io.github.x", domain="probe-plugin"), MIXED_RECORDS)
        self.assertTrue(any(
            "plugin domain 'probe-plugin' conflicts with existing plugin 'probe-plugin'"
            in message
            for message in domain_vs_id
        ))
        explicit_first_party = hc.validate_candidate({
            "id": "shell.bar",
            "domain": "bar",
            "isThirdParty": False,
            "settingsRoutes": [{"id": "sidebar", "aliases": ["pill"]}],
            "actions": [_action("settings", "ping", "nyxuri:settings:ping")],
        }, MIXED_RECORDS)
        self.assertEqual(explicit_first_party, [])
        inferred_first_party = hc.validate_candidate({
            "id": "shell.newplugin",
            "domain": "newplugin",
            "settingsRoutes": [{"id": "bar", "aliases": ["pill"]}],
            "actions": [],
        }, MIXED_RECORDS)
        self.assertEqual(inferred_first_party, [])
        inferred_third_party = hc.validate_candidate(
            {"id": "lock", "settingsRoutes": [], "actions": []}, MIXED_RECORDS)
        self.assertTrue(any(
            "plugin id 'lock' collides with a first-party domain" in message
            for message in inferred_third_party
        ))
        official_origin = hc.validate_candidate(
            {"id": "bar", "origin": "official", "settings": []}, MIXED_RECORDS)
        self.assertEqual(official_origin, [])

    def test_plugin_identity_rejects_reserved_action_targets(self):
        for target in ("sidebar", "spotlight", "theme", "unit", "shell",
                       "shortcut-map", "power-menu", "control-center"):
            id_conflicts = hc.validate_candidate(
                _candidate(id=target, domain=target), MIXED_RECORDS)
            self.assertTrue(any(
                f"plugin id '{target}' collides with a reserved action target" in message
                for message in id_conflicts
            ), target)
            domain_conflicts = hc.validate_candidate(
                _candidate(id="io.github.x", domain=target), [])
            self.assertTrue(any(
                f"plugin domain '{target}' collides with a reserved action target" in message
                for message in domain_conflicts
            ), target)
        for allowed in ("probe.spotlight", "io.github.spotlight", "probe-plugin"):
            self.assertEqual(
                hc.validate_candidate(
                    _candidate(id=allowed, domain=allowed), []),
                [],
                allowed,
            )

    def test_official_alias_history_and_self_exclusion(self):
        clean = _candidate()
        self.assertEqual(hc.validate_candidate(clean, MIXED_RECORDS), [])
        claims = hc.claims_from_records(MIXED_RECORDS + [clean])
        self.assertEqual(
            hc.validate_candidate(clean, claims, exclude_owner=clean["id"]), []
        )
        self.assertEqual(
            hc.validate_candidate(clean, claims,
                                  options={"excludeOwner": clean["id"]}),
            [],
        )
        self.assertTrue(
            hc.validate_candidate(clean, claims)
        )
        self.assertEqual(
            hc.validate_candidate(clean, MIXED_RECORDS + [clean]), []
        )
        other_same_id = dict(clean)
        duplicate = hc.validate_candidate(clean, MIXED_RECORDS + [other_same_id])
        self.assertTrue(any(
            "plugin id 'io.github.candidate.widget' conflicts with existing plugin" in message
            for message in duplicate
        ))
        self.assertEqual(
            hc.validate_candidate(clean, MIXED_RECORDS + [clean],
                                  exclude_owner=clean["id"]),
            [],
        )
        object_map = hc.validate_candidate(_candidate(
            settingsRoutes=[{"id": "candidate-route", "aliases": ["unique-alias"]}],
            settingsAnchors=[], actions=[],
        ), {"bar": OFFICIAL_BAR, "probe": THIRD_PARTY_PROBE, "dock": OFFICIAL_DOCK})
        self.assertEqual(object_map, [])

    def test_mixed_conflict_report_aggregates_rules(self):
        conflicts = hc.validate_candidate(_candidate(
            settingsRoutes=[{"id": "sidebar", "aliases": ["pill", "general.bar"]}],
            settingsAnchors=[],
            actions=[
                _action("probe-plugin", "ping", "nyxuri:probe-plugin:ping"),
                _action("settings", "other", "nyxuri:settings:other"),
            ],
        ), MIXED_RECORDS)
        joined = "\n".join(conflicts)
        self.assertIn(
            "settings id 'sidebar' conflicts with existing settings id owned by 'shell.sidebars'",
            joined,
        )
        self.assertIn("alias 'pill' conflicts with existing alias owned by 'shell.bar'", joined)
        self.assertIn(
            "alias 'general.bar' conflicts with existing alias owned by 'shell.bar'", joined
        )
        self.assertIn(
            "action id 'nyxuri:probe-plugin:ping' conflicts with existing action id "
            "owned by 'probe-plugin'",
            joined,
        )
        self.assertIn(
            "action 'nyxuri:settings:other' target 'settings' is reserved for first-party plugins",
            joined,
        )
        self.assertGreaterEqual(len(conflicts), 5)
        self.assertEqual(len(conflicts), len(set(conflicts)))

    def test_validate_candidate_matches_shell_contract_scenarios(self):
        scenarios = _scenarios()
        data = _node_eval(
            "const scenarios = " + json.dumps(scenarios) + ";\n"
            "console.log(JSON.stringify(scenarios.map(function (s) {\n"
            "  return validateCandidate(s.candidate, s.existing, s.options || {});\n"
            "})));\n"
        )
        self.assertEqual(len(data), len(scenarios))
        for index, (scenario, expected) in enumerate(zip(scenarios, data)):
            options = scenario.get("options") or {}
            actual = hc.validate_candidate(
                scenario["candidate"],
                scenario["existing"],
                exclude_owner=options.get("excludeOwner", ""),
            )
            with self.subTest(index=index):
                self.assertEqual(actual, expected)


HANDLER_EXISTING = MIXED_RECORDS + [{
    "id": "probe-handler",
    "domain": "probe-handler",
    "isThirdParty": True,
    "settingsRoutes": [],
    "settingsAnchors": [],
    "actions": [
        {"id": "nyxuri:probe-handler:ping", "target": "probe-handler", "method": "ping"},
    ],
    "handlers": {
        "ipc": {"probe-handler": ["ping", "other"]},
        "intents": ["probe.intent"],
    },
}]


def _handler_candidate(actions=None):
    record = {
        "id": "io.github.candidate.widget",
        "domain": "io.github.candidate.widget",
        "isThirdParty": True,
        "settingsRoutes": [],
        "settingsAnchors": [],
        "actions": actions if actions is not None else [
            {
                "id": "nyxuri:io.github.candidate.widget:ping",
                "target": "io.github.candidate.widget",
                "method": "ping",
            }
        ],
    }
    return record


def _handler_scenarios():
    own = [{"id": "nyxuri:io.github.candidate.widget:ping",
            "target": "io.github.candidate.widget", "method": "ping"}]
    return [
        {"declarations": {"ipc": [{"target": "io.github.candidate.widget",
                                    "methods": ["ping"]}], "intents": []},
         "candidate": _handler_candidate(), "existing": HANDLER_EXISTING},
        {"declarations": {"ipc": [], "intents": [{"target": "io.github.candidate.widget"}]},
         "candidate": _handler_candidate(), "existing": HANDLER_EXISTING},
        {"declarations": {"ipc": [{"target": "io.github.candidate.widget",
                                    "methods": ["pong"]}], "intents": []},
         "candidate": _handler_candidate(), "existing": HANDLER_EXISTING},
        {"declarations": {"ipc": [], "intents": []},
         "candidate": _handler_candidate(), "existing": HANDLER_EXISTING},
        {"declarations": {"ipc": [{"target": "io.github.candidate.widget",
                                    "methods": ["ping"]},
                                   {"target": "io.github.candidate.widget",
                                    "methods": ["ping"]}], "intents": []},
         "candidate": _handler_candidate(), "existing": []},
        {"declarations": {"ipc": [{"target": "io.github.candidate.widget",
                                    "methods": ["ping", "ping"]}], "intents": []},
         "candidate": _handler_candidate(), "existing": []},
        {"declarations": {"ipc": [{"target": "io.github.candidate.widget",
                                    "methods": ["ping"]}],
                           "intents": [{"target": "io.github.candidate.widget"}]},
         "candidate": _handler_candidate(), "existing": []},
        {"declarations": {"ipc": [], "intents": [{"target": "io.github.candidate.widget"},
                                                  {"target": "io.github.candidate.widget"}]},
         "candidate": _handler_candidate(), "existing": []},
        {"declarations": {"ipc": [{"target": "settings", "methods": ["open"]}], "intents": []},
         "candidate": _handler_candidate(actions=[]), "existing": HANDLER_EXISTING},
        {"declarations": {"ipc": [], "intents": [{"target": "lock"}]},
         "candidate": _handler_candidate(actions=[]), "existing": HANDLER_EXISTING},
        {"declarations": {"ipc": [{"target": "probe-handler", "methods": ["x"]}], "intents": []},
         "candidate": _handler_candidate(actions=[]), "existing": HANDLER_EXISTING},
        {"declarations": {"ipc": [], "intents": [{"target": "probe-plugin"}]},
         "candidate": _handler_candidate(actions=[]), "existing": HANDLER_EXISTING},
        {"declarations": {"ipc": [], "intents": [{"target": "probe.intent"}]},
         "candidate": _handler_candidate(actions=[]), "existing": HANDLER_EXISTING},
        {"declarations": {"ipc": [{"target": "probe-handler", "methods": ["x"]}], "intents": []},
         "candidate": _handler_candidate(actions=own), "existing": HANDLER_EXISTING},
        {"declarations": {"ipc": [{"target": "__proto__", "methods": ["x"]}], "intents": []},
         "candidate": _handler_candidate(actions=[]), "existing": []},
        {"declarations": {"ipc": [], "intents": []},
         "candidate": {"id": "shell.candidate", "domain": "candidate", "isThirdParty": False,
                       "actions": own}, "existing": HANDLER_EXISTING},
        {"declarations": {"ipc": [], "intents": [{"target": "probe-handler"}]},
         "candidate": _handler_candidate(actions=[]), "existing": HANDLER_EXISTING},
    ]


class HostContractHandlersTest(unittest.TestCase):

    def test_claims_include_handler_targets(self):
        claims = hc.claims_from_records(HANDLER_EXISTING)
        self.assertEqual(claims["targets"]["probe-handler"], "probe-handler")
        self.assertEqual(claims["targets"]["probe.intent"], "probe-handler")
        self.assertEqual(claims["actionIds"]["nyxuri:probe-handler:ping"], "probe-handler")

    def test_handler_validation_rules(self):
        scenarios = _handler_scenarios()
        by_index = {
            index: hc.validate_handlers(
                scenario["declarations"],
                scenario["candidate"],
                scenario["existing"],
            )
            for index, scenario in enumerate(scenarios)
        }
        self.assertEqual(by_index[0], [])
        self.assertEqual(by_index[1], [])
        self.assertTrue(any(
            "has no IpcHandler method 'ping'" in message for message in by_index[2]))
        self.assertTrue(any(
            "has no IpcHandler or registerIntentHandler in the plugin" in message
            for message in by_index[3]))
        self.assertIn("duplicate IpcHandler target 'io.github.candidate.widget'", by_index[4])
        self.assertIn("duplicate IpcHandler method 'io.github.candidate.widget.ping'",
                      by_index[5])
        self.assertIn(
            "target 'io.github.candidate.widget' is declared as both IpcHandler and "
            "registerIntentHandler",
            by_index[6],
        )
        self.assertIn("duplicate registerIntentHandler target 'io.github.candidate.widget'",
                      by_index[7])
        self.assertIn("IpcHandler target 'settings' is reserved for first-party plugins",
                      by_index[8])
        self.assertIn("registerIntentHandler target 'lock' is reserved for first-party plugins",
                      by_index[9])
        self.assertIn("IpcHandler target 'probe-handler' conflicts with existing owner 'probe-handler'",
                      by_index[10])
        self.assertIn("registerIntentHandler target 'probe-plugin' conflicts with existing owner 'probe-plugin'",
                      by_index[11])
        self.assertIn(
            "registerIntentHandler target 'probe.intent' conflicts with existing owner 'probe-handler'",
            by_index[12],
        )
        self.assertIn("IpcHandler target 'probe-handler' conflicts with existing owner 'probe-handler'",
                      by_index[13])
        self.assertIn("invalid IpcHandler target '__proto__'", by_index[14])
        self.assertEqual(by_index[15], [])
        self.assertIn(
            "registerIntentHandler target 'probe-handler' conflicts with existing owner 'probe-handler'",
            by_index[16],
        )

    def test_claims_and_handlers_parity_with_shell_contract(self):
        handler_records = HANDLER_EXISTING
        claims_data = _node_eval(
            "console.log(JSON.stringify(claimsFromRecords("
            + json.dumps(handler_records) + ")));"
        )
        self.assertEqual(hc.claims_from_records(handler_records), claims_data)
        scenarios = _handler_scenarios()
        data = _node_eval(
            "const scenarios = " + json.dumps(scenarios) + ";\n"
            "console.log(JSON.stringify(scenarios.map(function (s) {\n"
            "  return validateHandlers(s.declarations, s.candidate, s.existing, s.options || {});\n"
            "})));\n"
        )
        self.assertEqual(len(data), len(scenarios))
        for index, (scenario, expected) in enumerate(zip(scenarios, data)):
            actual = hc.validate_handlers(
                scenario["declarations"],
                scenario["candidate"],
                scenario["existing"],
            )
            with self.subTest(index=index):
                self.assertEqual(actual, expected)

    def test_handler_targets_block_candidate_actions(self):
        candidate = _candidate(actions=[
            _action("probe-handler", "ping", "nyxuri:probe-handler:ping"),
        ])
        python_conflicts = hc.validate_candidate(candidate, HANDLER_EXISTING)
        js_conflicts = _node_eval(
            "console.log(JSON.stringify(validateCandidate("
            + json.dumps(candidate) + ", " + json.dumps(HANDLER_EXISTING) + ")));"
        )
        self.assertEqual(python_conflicts, js_conflicts)
        self.assertTrue(any(
            "action 'nyxuri:probe-handler:ping' target 'probe-handler' conflicts with "
            "existing owner 'probe-handler'" in message
            for message in python_conflicts
        ))


class HostContractToolsTest(unittest.TestCase):
    def test_tool_actions_are_claimed_and_conflicts_reported(self):
        existing = [{
            "id": "noctalia",
            "domain": "noctalia",
            "isThirdParty": False,
            "settingsRoutes": [],
            "settingsAnchors": [],
            "actions": [],
            "tools": [{"id": "orbit-launcher", "action": "launcher"}],
        }]
        claims = hc.claims_from_records(existing)
        self.assertEqual(claims["toolActions"], {"launcher": "noctalia"})
        candidate = _candidate(tools=[
            {"id": "candidate-launcher", "action": "launcher", "entry": "tools/run.py"},
        ])
        expected = "tool action 'launcher' conflicts with existing tool owner 'noctalia'"
        self.assertIn(expected, hc.validate_candidate(candidate, existing))
        self.assertIn(expected, hc.validate_candidate(candidate, claims))
        allowed = _candidate(tools=[
            {"id": "candidate-translate", "action": "translate", "entry": "tools/run.py"},
        ])
        self.assertEqual(hc.validate_candidate(allowed, existing), [])
        self.assertEqual(hc.validate_candidate(allowed, claims), [])

    def test_same_plugin_tool_actions_survive_update_exclusion(self):
        candidate = _candidate(tools=[
            {"id": "candidate-launcher", "action": "launcher", "entry": "tools/run.py"},
        ])
        own_existing = [{
            "id": candidate["id"],
            "domain": candidate["domain"],
            "isThirdParty": True,
            "settingsRoutes": [],
            "settingsAnchors": [],
            "actions": [],
            "tools": [{"id": "candidate-launcher", "action": "launcher"}],
        }]
        self.assertEqual(
            hc.validate_candidate(candidate, own_existing, exclude_owner=candidate["id"]),
            [],
        )

    def test_config_root_tools_join_install_baseline(self):
        from nyxuri.deploy import sources

        with TempEnv():
            installed = sources._installed_records("")
            candidate = {
                "id": "probe.tools",
                "domain": "probe.tools",
                "isThirdParty": True,
                "settingsRoutes": [],
                "settingsAnchors": [],
                "actions": [],
                "tools": [{"id": "probe-launcher", "action": "launcher", "entry": "tools/run.py"}],
            }
            conflicts = hc.validate_candidate(candidate, installed)
            self.assertIn(
                "tool action 'launcher' conflicts with existing tool owner 'noctalia'",
                conflicts,
            )
            allowed = dict(
                candidate,
                id="probe.translate",
                domain="probe.translate",
                tools=[{"id": "probe-translate", "action": "translate", "entry": "tools/run.py"}],
            )
            self.assertEqual(hc.validate_candidate(allowed, installed), [])


class HostContractExtensionPlatformTest(unittest.TestCase):
    @staticmethod
    def _js(candidate, existing, exclude_owner=""):
        options = json.dumps({"excludeOwner": exclude_owner}) if exclude_owner else "{}"
        return _node_eval(
            "console.log(JSON.stringify(validateCandidate("
            + json.dumps(candidate) + ", " + json.dumps(existing) + ", " + options + ")));"
        )

    def test_extension_claims_preserve_dependencies_and_owner_maps(self):
        records = EXTENSION_RECORDS + [
            {
                "id": "probe.claims.legacy",
                "domain": "probe.claims.legacy",
                "isThirdParty": True,
                "settingsRoutes": [],
                "settingsAnchors": [],
                "actions": [],
                "barWidget": {"icon": "x"},
                "dependencies": ["probe.dep.base", "probe.dep.only"],
            },
            {
                "id": "probe.claims.child",
                "domain": "probe.claims.child",
                "isThirdParty": True,
                "settingsRoutes": [],
                "settingsAnchors": [],
                "actions": [],
                "barWidgets": [
                    {"id": "probe.claims.child.clock"},
                    {"id": "probe.claims.child.weather"},
                ],
                "sidebar": {
                    "id": "probe.claims.child.notes",
                    "icon": "notes",
                    "side": "left",
                    "aliases": ["notebook", "probe.claims.alias"],
                    "width": 420,
                },
            },
        ]
        claims = hc.claims_from_records(records)
        data = _node_eval(
            "console.log(JSON.stringify(claimsFromRecords(" + json.dumps(records) + ")));"
        )
        self.assertEqual(claims, data)
        self.assertEqual(claims["barWidgetIds"], {
            "probe.widget.child.clock": "probe.widget.child",
            "probe.claims.legacy": "probe.claims.legacy",
            "probe.claims.child.clock": "probe.claims.child",
            "probe.claims.child.weather": "probe.claims.child",
        })
        self.assertEqual(claims["sidebarIds"], {
            "probe.side.panel": "probe.side.owner",
            "probe.multi.owner.one": "probe.multi.owner",
            "probe.multi.owner.two": "probe.multi.owner",
            "probe.claims.child.notes": "probe.claims.child",
        })
        self.assertEqual(claims["sidebarAliases"], {
            "probe.side.owner.alias": "probe.side.owner",
            "multi-one": "probe.multi.owner",
            "multi-two": "probe.multi.owner",
            "notebook": "probe.claims.child",
            "probe.claims.alias": "probe.claims.child",
        })
        self.assertEqual(claims["dependencies"], {
            "probe.dep.mid": ["probe.dep.base"],
            "probe.claims.legacy": ["probe.dep.base", "probe.dep.only"],
        })
        self.assertNotIn("probe.dep.only", claims["pluginIds"])
        self.assertNotIn("probe.dep.only", claims["domains"])
        self.assertNotIn("probe.dep.only", claims["targets"])
        self.assertEqual(claims["pluginIds"]["probe.dep.base"], "probe.dep.base")

    def test_dependency_validation_and_cycle_messages(self):
        cases = [
            (
                _candidate(dependencies=["probe.dep.ghost"]),
                EXTENSION_RECORDS,
                "dependency 'probe.dep.ghost' is not installed",
            ),
            (
                _candidate(dependencies=["io.github.candidate.widget"]),
                [],
                "dependency 'io.github.candidate.widget' is a self-dependency",
            ),
        ]
        for candidate, existing, expected in cases:
            with self.subTest(expected=expected):
                conflicts = hc.validate_candidate(candidate, existing)
                self.assertIn(expected, conflicts)
                self.assertEqual(self._js(candidate, existing), conflicts)
        cycle_candidate = _candidate(dependencies=["probe.cycle.a"])
        cycle_message = (
            "dependency cycle detected: io.github.candidate.widget -> "
            "probe.cycle.a -> probe.cycle.b -> io.github.candidate.widget"
        )
        conflicts = hc.validate_candidate(cycle_candidate, CYCLE_RECORDS)
        self.assertIn(cycle_message, conflicts)
        self.assertEqual(self._js(cycle_candidate, CYCLE_RECORDS), conflicts)
        claims = hc.claims_from_records(CYCLE_RECORDS)
        self.assertIn(cycle_message, hc.validate_candidate(cycle_candidate, claims))
        self.assertEqual(self._js(cycle_candidate, claims), hc.validate_candidate(cycle_candidate, claims))
        valid = hc.validate_candidate(
            _candidate(dependencies=["probe.dep.mid", "fastfetch", "shell.bar"]),
            EXTENSION_RECORDS + MIXED_RECORDS,
        )
        self.assertEqual(valid, [])
        self.assertEqual(
            self._js(_candidate(dependencies=["probe.dep.mid", "fastfetch", "shell.bar"]),
                     EXTENSION_RECORDS + MIXED_RECORDS),
            [],
        )

    def test_bar_widget_claim_conflicts(self):
        base = {"icon": "x", "entry": "Widget.qml"}
        cases = [
            (
                _candidate(barWidgets=[{"id": "island", **base}]),
                [],
                "bar widget id 'island' is reserved for built-in widgets",
            ),
            (
                _candidate(barWidgets=[{"id": "capsuleGroup", **base}]),
                [],
                "bar widget id 'capsuleGroup' is reserved for built-in widgets",
            ),
            (
                _candidate(barWidgets=[{"id": "clock", **base}]),
                [],
                "bar widget id 'clock' is reserved for built-in widgets",
            ),
            (
                _candidate(barWidgets=[{"id": "other.plugin.clock", **base}]),
                [],
                "bar widget id 'other.plugin.clock' must be namespaced under plugin "
                "'io.github.candidate.widget'",
            ),
            (
                _candidate(barWidgets=[
                    {"id": "io.github.candidate.widget.clock", **base},
                    {"id": "io.github.candidate.widget.clock", **base},
                ]),
                [],
                "duplicate bar widget id 'io.github.candidate.widget.clock' in candidate",
            ),
            (
                _candidate(
                    id="probe.widget",
                    domain="probe.widget",
                    barWidgets=[{"id": "probe.widget.child.clock", **base}],
                ),
                EXTENSION_RECORDS,
                "bar widget id 'probe.widget.child.clock' conflicts with existing widget "
                "owned by 'probe.widget.child'",
            ),
        ]
        for candidate, existing, expected in cases:
            with self.subTest(expected=expected):
                conflicts = hc.validate_candidate(candidate, existing)
                self.assertIn(expected, conflicts)
                self.assertEqual(self._js(candidate, existing), conflicts)
        valid = _candidate(barWidgets=[
            {"id": "io.github.candidate.widget", **base},
            {"id": "io.github.candidate.widget.clock", **base},
        ])
        self.assertEqual(hc.validate_candidate(valid, EXTENSION_RECORDS), [])
        self.assertEqual(self._js(valid, EXTENSION_RECORDS), [])
        legacy = _candidate(barWidget={"icon": "science"})
        self.assertEqual(hc.validate_candidate(legacy, MIXED_RECORDS), [])
        self.assertEqual(self._js(legacy, MIXED_RECORDS), [])

    def test_sidebar_claim_conflicts(self):
        cases = [
            (
                _candidate(sidebar={"id": "dashboard", "icon": "notes", "side": "left"}),
                MIXED_RECORDS,
                "sidebar id 'dashboard' collides with a built-in sidebar role",
            ),
            (
                _candidate(sidebar={"id": "notes", "icon": "notes", "side": "left"}),
                MIXED_RECORDS,
                "sidebar id 'notes' must be namespaced (contain '.')",
            ),
            (
                _candidate(sidebar={
                    "id": "io.github.candidate.widget.notes",
                    "icon": "notes",
                    "side": "left",
                    "aliases": ["left"],
                }),
                MIXED_RECORDS,
                "sidebar alias 'left' collides with a built-in sidebar role",
            ),
            (
                _candidate(sidebar={
                    "id": "io.github.candidate.widget.notes",
                    "icon": "notes",
                    "side": "left",
                    "aliases": ["io.github.candidate.widget.notes"],
                }),
                [],
                "sidebar alias 'io.github.candidate.widget.notes' conflicts with "
                "candidate sidebar id",
            ),
            (
                _candidate(sidebar={
                    "id": "io.github.candidate.widget.notes",
                    "icon": "notes",
                    "side": "left",
                    "aliases": ["notes", "notes"],
                }),
                [],
                "duplicate sidebar alias 'notes' in candidate",
            ),
            (
                _candidate(sidebar={
                    "id": "probe.side.panel",
                    "icon": "notes",
                    "side": "left",
                }),
                EXTENSION_RECORDS,
                "sidebar id 'probe.side.panel' conflicts with existing sidebar "
                "owned by 'probe.side.owner'",
            ),
            (
                _candidate(sidebar={
                    "id": "io.github.candidate.widget.notes",
                    "icon": "notes",
                    "side": "left",
                    "aliases": ["probe.side.owner.alias"],
                }),
                EXTENSION_RECORDS,
                "sidebar alias 'probe.side.owner.alias' conflicts with existing "
                "sidebar alias owned by 'probe.side.owner'",
            ),
        ]
        for candidate, existing, expected in cases:
            with self.subTest(expected=expected):
                conflicts = hc.validate_candidate(candidate, existing)
                self.assertIn(expected, conflicts)
                self.assertEqual(self._js(candidate, existing), conflicts)

    def test_sidebar_identity_relations_with_existing_owners(self):
        existing = [
            {
                "id": "probe.owner.plugin",
                "domain": "probe.owner.domain",
                "isThirdParty": True,
                "settingsRoutes": [],
                "settingsAnchors": [],
                "actions": [],
                "sidebar": {
                    "id": "probe.owner.sidebar",
                    "icon": "notes",
                    "side": "left",
                    "aliases": ["probe.owner.alias"],
                    "width": 420,
                },
            },
        ]
        plugin_candidate = _candidate(sidebar={
            "id": "probe.owner.plugin",
            "icon": "notes",
            "side": "left",
        })
        conflicts = hc.validate_candidate(plugin_candidate, existing)
        self.assertIn(
            "sidebar id 'probe.owner.plugin' conflicts with existing plugin "
            "'probe.owner.plugin'",
            conflicts,
        )
        domain_candidate = _candidate(sidebar={
            "id": "probe.owner.domain",
            "icon": "notes",
            "side": "left",
        })
        conflicts = hc.validate_candidate(domain_candidate, existing)
        self.assertIn(
            "sidebar id 'probe.owner.domain' conflicts with existing domain of "
            "'probe.owner.plugin'",
            conflicts,
        )
        alias_candidate = _candidate(sidebar={
            "id": "probe.owner.alias",
            "icon": "notes",
            "side": "left",
        })
        conflicts = hc.validate_candidate(alias_candidate, existing)
        self.assertIn(
            "sidebar id 'probe.owner.alias' conflicts with existing sidebar alias "
            "owned by 'probe.owner.plugin'",
            conflicts,
        )
        for candidate in (plugin_candidate, domain_candidate, alias_candidate):
            self.assertEqual(self._js(candidate, existing),
                             hc.validate_candidate(candidate, existing))
        panels_candidate = {
            "id": "probe.side.two",
            "domain": "probe.side.two",
            "isThirdParty": True,
            "settingsRoutes": [],
            "settingsAnchors": [],
            "actions": [],
            "sidebarPanels": [
                {"id": "probe.side.two", "icon": "x", "side": "left", "aliases": []},
                {"id": "probe.side.two", "icon": "y", "side": "right", "aliases": []},
            ],
        }
        conflicts = hc.validate_candidate(panels_candidate, [])
        self.assertIn("duplicate sidebar id 'probe.side.two' in candidate", conflicts)
        self.assertEqual(self._js(panels_candidate, []), conflicts)
        valid = _candidate(sidebar={
            "id": "io.github.candidate.widget.notes",
            "icon": "notes",
            "side": "right",
            "aliases": ["notes", "notebook"],
            "width": 600,
        })
        self.assertEqual(hc.validate_candidate(valid, MIXED_RECORDS), [])
        self.assertEqual(self._js(valid, MIXED_RECORDS), [])

    def test_update_exclusion_ignores_own_extension_claims(self):
        old = {
            "id": "io.github.candidate.widget",
            "domain": "io.github.candidate.widget",
            "isThirdParty": True,
            "settingsRoutes": [],
            "settingsAnchors": [],
            "actions": [],
            "barWidgets": [
                {"id": "io.github.candidate.widget.clock", "icon": "old", "entry": "Old.qml"},
            ],
            "sidebar": {
                "id": "io.github.candidate.widget.old",
                "icon": "old",
                "side": "left",
                "aliases": ["old-alias"],
                "width": 420,
            },
            "dependencies": ["probe.dep.base"],
        }
        candidate = _candidate(
            barWidgets=[
                {"id": "io.github.candidate.widget.clock", "icon": "new", "entry": "New.qml"},
            ],
            sidebar={
                "id": "io.github.candidate.widget.new",
                "icon": "new",
                "side": "right",
                "aliases": ["new-alias"],
                "width": 420,
            },
            dependencies=["probe.dep.mid"],
        )
        self.assertEqual(
            hc.validate_candidate(
                candidate, EXTENSION_RECORDS + [old], exclude_owner=candidate["id"]), []
        )
        self.assertEqual(
            self._js(candidate, EXTENSION_RECORDS + [old], candidate["id"]), []
        )

    def test_config_root_baseline_dependencies(self):
        from nyxuri.deploy import sources

        with TempEnv():
            installed = sources._installed_records("")
            ids = {record["id"] for record in installed}
            self.assertIn("fastfetch", ids)
            self.assertIn("shell.bar", ids)
            allowed = _candidate(dependencies=["fastfetch", "shell.bar", "kitty"])
            self.assertEqual(hc.validate_candidate(allowed, installed), [])
            missing = _candidate(dependencies=["probe.dep.ghost"])
            conflicts = hc.validate_candidate(missing, installed)
            self.assertIn("dependency 'probe.dep.ghost' is not installed", conflicts)
            self.assertEqual(conflicts, self._js(missing, installed))

    def test_config_root_baseline_bar_widget_and_sidebar_claims(self):
        from nyxuri.deploy import sources

        with TempEnv() as ctx:
            root = ctx.home / "config-root-src"
            widget = root / "probe.baseline.widget"
            widget.mkdir(parents=True)
            (widget / "Widget.qml").write_text("import QtQuick\nItem {}\n", encoding="utf-8")
            (widget / "manifest.toml").write_text(
                'schemaVersion = 1\nid = "probe.baseline.widget"\nkinds = ["bar-widget"]\n'
                '[entryPoints]\n"bar-widget" = "Widget.qml"\n\n[barWidget]\nicon = "science"\n',
                encoding="utf-8",
            )
            sidebar = root / "probe.baseline.sidebar"
            sidebar.mkdir(parents=True)
            (sidebar / "Panel.qml").write_text("import QtQuick\nItem {}\n", encoding="utf-8")
            (sidebar / "manifest.toml").write_text(
                'schemaVersion = 1\nid = "probe.baseline.sidebar"\nkinds = ["sidebar"]\n'
                '[entryPoints]\nsidebar = "Panel.qml"\n\n[sidebar]\n'
                'id = "probe.baseline.panel"\nicon = "notes"\nside = "left"\n'
                'aliases = ["baseline-alias"]\n',
                encoding="utf-8",
            )
            ctx.env.plugins_src = root
            installed = sources._installed_records("")
            claims = hc.claims_from_records(installed)
            self.assertEqual(
                claims["barWidgetIds"]["probe.baseline.widget"],
                "probe.baseline.widget",
            )
            self.assertEqual(
                claims["sidebarIds"]["probe.baseline.panel"],
                "probe.baseline.sidebar",
            )
            self.assertEqual(
                claims["sidebarAliases"]["baseline-alias"],
                "probe.baseline.sidebar",
            )
            widget_candidate = _candidate(
                id="probe.baseline",
                domain="probe.baseline",
                barWidgets=[
                    {"id": "probe.baseline.widget", "icon": "x", "entry": "Widget.qml"},
                ],
            )
            conflicts = hc.validate_candidate(widget_candidate, installed)
            self.assertIn(
                "bar widget id 'probe.baseline.widget' conflicts with existing widget "
                "owned by 'probe.baseline.widget'",
                conflicts,
            )
            sidebar_candidate = _candidate(
                id="probe.baseline.side",
                domain="probe.baseline.side",
                sidebar={
                    "id": "probe.baseline.panel",
                    "icon": "notes",
                    "side": "left",
                    "aliases": ["baseline-alias"],
                },
            )
            conflicts = hc.validate_candidate(sidebar_candidate, installed)
            self.assertIn(
                "sidebar id 'probe.baseline.panel' conflicts with existing sidebar "
                "owned by 'probe.baseline.sidebar'",
                conflicts,
            )
            self.assertIn(
                "sidebar alias 'baseline-alias' conflicts with existing sidebar alias "
                "owned by 'probe.baseline.sidebar'",
                conflicts,
            )


class TestClaimStrListBoundaries(unittest.TestCase):
    def test_shared_str_list_keeps_claim_and_catalog_boundaries(self):
        from nyxuri.deploy.claim_utils import str_list

        self.assertEqual(str_list("alias"), [])
        self.assertEqual(str_list("alias", allow_scalar=True), ["alias"])
        self.assertEqual(str_list("", allow_scalar=True), [])
        self.assertEqual(str_list(("a", "", " b ", 3), allow_scalar=True), ["a", " b "])
        self.assertEqual(str_list([" a ", " ", "", 7], allow_tuple=False, strip=True), ["a"])
        self.assertEqual(str_list(("a", "b"), allow_tuple=False, strip=True), [])

    def test_claim_aliases_accept_scalar_and_tuple_without_trimming(self):
        scalar = _candidate(settingsRoutes=[{"id": "raw-route", "aliases": "raw.alias"}])
        tuple_record = _candidate(settingsRoutes=[{"id": "tuple-route", "aliases": (" x ", "y")}])
        claims = hc.claims_from_records([scalar, tuple_record])
        self.assertEqual(claims["aliases"]["raw.alias"], scalar["id"])
        self.assertEqual(claims["aliases"][" x "], tuple_record["id"])
        self.assertEqual(claims["aliases"]["y"], tuple_record["id"])


if __name__ == "__main__":
    unittest.main()
