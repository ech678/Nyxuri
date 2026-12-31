"""Adversarial parity fuzz tests locking Python <-> JS protocol interpreters to 100% agreement."""

from __future__ import annotations

import json
import random
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import Any

from nyxuri.deploy import host_contract as hc
from nyxuri.deploy import manifest as mf
from nyxuri.deploy import protocol_spec as ps
from tests.utils import SHELL_DIR

JS_SPEC = SHELL_DIR / "services" / "plugins" / "ProtocolSpec.js"
JS_MANIFEST = SHELL_DIR / "services" / "plugins" / "PluginManifest.js"
JS_CONTRACT = SHELL_DIR / "services" / "plugins" / "PluginHostContract.js"


def _strip_directives(path: Path) -> str:
    return "\n".join(
        line
        for line in path.read_text(encoding="utf-8").splitlines()
        if not line.strip().startswith((".pragma", ".import"))
    )


def _node_run(script: str, payload: Any) -> Any:
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node is unavailable")
    spec_src = _strip_directives(JS_SPEC)
    manifest_src = _strip_directives(JS_MANIFEST)
    contract_src = _strip_directives(JS_CONTRACT)
    bundle = (
        "const ProtocolSpec = (function () {\n" + spec_src + "\nreturn { SPEC: SPEC };\n})();\n"
        "const Manifest = (function () {\n" + manifest_src + "\nreturn {\n"
        "  validate, baselineRecord, SCHEMA_VERSION, KINDS, TOP_KEYS,\n"
        "  AVAILABILITY, CONFIRMATIONS, BAR_WIDGET_KEYS, BAR_WIDGET_ITEM_KEYS,\n"
        "  BAR_WIDGET_ORIENTATIONS, BAR_WIDGET_VERTICAL_MODES, BAR_WIDGET_PALETTES,\n"
        "  SIDEBAR_KEYS, SIDEBAR_ITEM_KEYS, SIDEBAR_SIDES, SIDEBAR_BUILTIN_VOCABULARY,\n"
        "  SERVICE_KEYS, SERVICE_RESTARTS, TOOL_ACTIONS, TOOL_KEYS\n"
        "};\n})();\n"
        "const Contract = (function () {\n" + contract_src + "\nreturn {\n"
        "  FIRST_PARTY_DOMAINS, RESERVED_PLUGIN_PREFIXES, RESERVED_BAR_WIDGET_IDS,\n"
        "  RESERVED_SIDEBAR_VOCABULARY, RESERVED_ACTION_TARGETS,\n"
        "  claimsFromRecords, validateCandidate, validateHandlers, isReservedTarget, isThirdPartyRecord\n"
        "};\n})();\n"
        "const PAYLOAD = " + json.dumps(payload, ensure_ascii=False) + ";\n"
        + script
    )
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as tmp:
        tmp.write(bundle)
        tmp_path = Path(tmp.name)
    try:
        proc = subprocess.run([node, str(tmp_path)], capture_output=True, text=True, check=True)
        return json.loads(proc.stdout)
    finally:
        tmp_path.unlink(missing_ok=True)


def _toml_scalar(value: Any) -> str:
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        return repr(value)
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, list):
        return "[" + ", ".join(_toml_scalar(v) for v in value) + "]"
    if isinstance(value, dict):
        return "{ " + ", ".join(f"{json.dumps(k)} = {_toml_scalar(v)}" for k, v in value.items()) + " }"
    raise TypeError(f"unsupported TOML value: {value!r}")


def _to_toml(data: dict[str, Any]) -> str:
    lines: list[str] = []
    tables: list[tuple[str, Any]] = []
    for key, value in data.items():
        if isinstance(value, dict):
            tables.append((key, value))
        elif isinstance(value, list) and value and all(isinstance(x, dict) for x in value):
            tables.append((key, value))
        else:
            lines.append(f"{json.dumps(key)} = {_toml_scalar(value)}")
    for key, value in tables:
        if isinstance(value, dict):
            lines.append(f"\n[{key}]")
            for k2, v2 in value.items():
                lines.append(f"{json.dumps(k2)} = {_toml_scalar(v2)}")
        else:
            for item in value:
                lines.append(f"\n[[{key}]]")
                for k2, v2 in item.items():
                    lines.append(f"{json.dumps(k2)} = {_toml_scalar(v2)}")
    return "\n".join(lines) + "\n"


def _build_manifest_cases() -> list[dict[str, Any]]:
    rng = random.Random(20261231)
    cases: list[dict[str, Any]] = []
    pid = "io.example.fuzz"

    def add(raw: dict[str, Any], files: dict[str, str] | None = None, name: str = "") -> None:
        base_files = {"Main.qml": "f", "Opt.qml": "f", "Page.qml": "f", "Panel.qml": "f", "run.sh": "f", "bad.txt": "f"}
        if files is not None:
            base_files = files
        cases.append({"name": name or f"case_{len(cases)}", "id": pid, "raw": raw, "files": base_files})

    # Core structural & retired/unknown keys
    for sv in (None, 0, 1, 2, "1", True):
        raw: dict[str, Any] = {"id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}}
        if sv is not None:
            raw["schemaVersion"] = sv
        add(raw, name=f"sv_{sv!r}")

    for rk in ("deploy", "detect", "runtime", "merge", "unknownKey"):
        add({"schemaVersion": 1, "id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}, rk: True}, name=f"key_{rk}")

    for bad_id in ("other.id", "shell.bar", "nyxuri.x", "bad id", "", "-bad"):
        add({"schemaVersion": 1, "id": bad_id, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}}, name=f"id_{bad_id!r}")

    # Kinds & entry points & symlinks/traversal/control chars
    for kinds, ep in [
        ([], {}),
        (["overlay", "overlay"], {"overlay": "Main.qml"}),
        (["bogus"], {"bogus": "Main.qml"}),
        (["overlay"], {}),
        (["overlay"], {"overlay": "../Main.qml"}),
        (["overlay"], {"overlay": "/abs/Main.qml"}),
        (["overlay"], {"overlay": "bad.txt"}),
        (["overlay"], {"overlay": "missing.qml"}),
        (["overlay"], {"overlay": "link.qml"}),
        (["overlay"], {"overlay": "Main\x00.qml"}),
        (["overlay"], {"overlay": "sub/link.qml"}),
        (["overlay", "drawer"], {"overlay": "Main.qml", "drawer": "Panel.qml"}),
    ]:
        add(
            {"schemaVersion": 1, "id": pid, "kinds": kinds, "entryPoints": ep},
            files={"Main.qml": "f", "Panel.qml": "f", "bad.txt": "f", "link.qml": "l", "sub": "l", "sub/link.qml": "f"},
            name=f"kinds_{len(cases)}",
        )

    # Order / label
    for order in (-10, 0, 42, 1.5, True, "1"):
        add({"schemaVersion": 1, "id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}, "order": order}, name=f"order_{order!r}")
    for label in ("Good", "", "   ", 123):
        add({"schemaVersion": 1, "id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}, "label": label}, name=f"label_{label!r}")

    # Dependencies
    for deps in ([], ["other.plugin"], ["other.plugin", "other.plugin"], [pid], ["bad id"], [""], "not-list"):
        add({"schemaVersion": 1, "id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}, "dependencies": deps}, name=f"deps_{len(cases)}")

    # Settings routes / controls / anchors fuzz
    base_route = {
        "id": "main",
        "title": "Main",
        "context": "ctx",
        "icon": "tune",
        "source": "Page.qml",
        "description": "desc",
        "group": "general",
        "order": 1,
    }
    add({"schemaVersion": 1, "id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}, "settings": [base_route]}, name="settings_valid_route")
    add({"schemaVersion": 1, "id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}, "settings": [base_route, {"id": "main.a", "title": "A", "context": "c", "icon": "i", "route": "main"}]}, name="settings_valid_anchor")
    add({"schemaVersion": 1, "id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}, "settings": [dict(base_route, order=True)]}, name="settings_bool_order")
    add({"schemaVersion": 1, "id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}, "settings": [dict(base_route, order=2.5)]}, name="settings_float_order")
    add({"schemaVersion": 1, "id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}, "settings": [dict(base_route, title="   ")]}, name="settings_blank_title")
    add({"schemaVersion": 1, "id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}, "settings": [{"id": "orphan", "title": "A", "context": "c", "icon": "i", "route": "missing"}]}, name="settings_orphan_anchor")
    add({"schemaVersion": 1, "id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}, "settings": [dict(base_route, id="a.b.c")]}, name="settings_deep_nest")
    for ctype, extra in [
        ("switch", {"default": True}),
        ("switch", {"default": "yes"}),
        ("text", {"default": "hello"}),
        ("text", {"default": "   "}),
        ("text", {"default": 42}),
        ("slider", {"min": 0, "max": 10, "step": 0.5, "default": 5}),
        ("slider", {"min": 10, "max": 10, "default": 10}),
        ("slider", {"min": 0, "max": 10, "step": -1}),
        ("slider", {"min": 0, "max": 10, "default": 11}),
        ("spin", {"min": 1, "max": 5, "default": 3}),
        ("spin", {"min": 1, "max": 5, "default": True}),
        ("select", {"options": [{"value": "a", "label": "A"}], "default": "a"}),
        ("select", {"options": [{"value": "a", "label": "A"}], "default": "b"}),
        ("select", {"options": [{"value": "a", "label": "A"}, {"value": "a", "label": "Dup"}]}),
        ("select", {"options": []}),
        ("bogus", {}),
    ]:
        ctrl = {"key": "k1", "type": ctype, "title": "K", **extra}
        route = {"id": "schema", "title": "S", "context": "c", "icon": "i", "controls": [ctrl], "description": "d", "group": "g"}
        add({"schemaVersion": 1, "id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}, "settings": [route]}, name=f"ctrl_{ctype}_{len(cases)}")

    # Actions
    for target, method, conf, avail in [
        ("io.example.fuzz", "ping", "none", "always"),
        ("power-menu", "open", "power-menu", "always"),
        ("power-menu", "open", "none", "always"),
        ("io.example.fuzz", "ping", "power-menu", "always"),
        ("io.example.fuzz", "ping", "bad", "always"),
        ("io.example.fuzz", "ping", "none", "bad"),
        ("io.example.fuzz", "ping", "none", "island"),
    ]:
        action = {
            "id": f"nyxuri:{target}:{method}",
            "target": target,
            "method": method,
            "confirmation": conf,
            "availability": avail,
            "search": {"title": "T", "description": "D", "context": "C", "icon": "I"},
        }
        add({"schemaVersion": 1, "id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}, "actions": [action]}, name=f"act_{len(cases)}")

    # BarWidget / BarWidgets
    for raw in [
        {"schemaVersion": 1, "id": pid, "kinds": ["bar-widget"], "entryPoints": {"bar-widget": "Main.qml"}, "barWidget": {"icon": "star"}},
        {"schemaVersion": 1, "id": pid, "kinds": ["bar-widget"], "entryPoints": {"bar-widget": "Main.qml"}, "barWidget": {"icon": "star", "orientations": ["horizontal", "vertical"], "verticalMode": "stack", "palette": "primary", "materialPill": False, "options": "Opt.qml", "defaults": {"flag": True, "num": 3, "tags": ["a"]}}},
        {"schemaVersion": 1, "id": pid, "kinds": ["bar-widget"], "entryPoints": {"bar-widget": "Main.qml"}, "barWidget": {"icon": "star", "orientations": ["vertical"]}},
        {"schemaVersion": 1, "id": pid, "kinds": ["bar-widget"], "entryPoints": {"bar-widget": "Main.qml"}, "barWidget": {"icon": "star", "verticalMode": "stack"}},
        {"schemaVersion": 1, "id": pid, "kinds": ["bar-widget"], "entryPoints": {"bar-widget": "Main.qml"}, "barWidget": {"icon": "star", "palette": "invalid"}},
        {"schemaVersion": 1, "id": pid, "kinds": ["bar-widget"], "entryPoints": {"bar-widget": "Main.qml"}, "barWidget": {"icon": "star", "defaults": {"bad-key": 1}}},
        {"schemaVersion": 1, "id": pid, "kinds": ["bar-widget"], "entryPoints": {"bar-widget": "Main.qml"}, "barWidget": {"icon": "star"}, "barWidgets": [{"id": pid, "icon": "x", "entry": "Main.qml"}]},
        {"schemaVersion": 1, "id": pid, "kinds": ["bar-widget"], "entryPoints": {}, "barWidgets": [{"id": f"{pid}.one", "icon": "x", "entry": "Main.qml", "singleton": True}]},
        {"schemaVersion": 1, "id": pid, "kinds": ["bar-widget"], "entryPoints": {"bar-widget": "Main.qml"}, "barWidgets": [{"id": f"{pid}.one", "icon": "x", "entry": "Main.qml"}]},
        {"schemaVersion": 1, "id": pid, "kinds": ["bar-widget"], "entryPoints": {}, "barWidgets": [{"id": "wrong.one", "icon": "x", "entry": "Main.qml"}]},
    ]:
        add(raw, name=f"bw_{len(cases)}")

    # Sidebar / Sidebars
    for raw in [
        {"schemaVersion": 1, "id": pid, "kinds": ["sidebar"], "entryPoints": {"sidebar": "Panel.qml"}, "sidebar": {"icon": "notes", "side": "left"}},
        {"schemaVersion": 1, "id": pid, "kinds": ["sidebar"], "entryPoints": {"sidebar": "Panel.qml"}, "sidebar": {"icon": "notes", "side": "right", "width": 280, "aliases": ["my.notes"]}},
        {"schemaVersion": 1, "id": pid, "kinds": ["sidebar"], "entryPoints": {"sidebar": "Panel.qml"}, "sidebar": {"icon": "notes", "side": "right", "width": 279}},
        {"schemaVersion": 1, "id": pid, "kinds": ["sidebar"], "entryPoints": {"sidebar": "Panel.qml"}, "sidebar": {"icon": "notes", "side": "right", "width": 721}},
        {"schemaVersion": 1, "id": pid, "kinds": ["sidebar"], "entryPoints": {"sidebar": "Panel.qml"}, "sidebar": {"icon": "notes", "side": "right", "width": True}},
        {"schemaVersion": 1, "id": pid, "kinds": ["sidebar"], "entryPoints": {"sidebar": "Panel.qml"}, "sidebar": {"icon": "notes", "side": "top"}},
        {"schemaVersion": 1, "id": pid, "kinds": ["sidebar"], "entryPoints": {"sidebar": "Panel.qml"}, "sidebar": {"icon": "notes", "side": "left", "aliases": ["weather"]}},
        {"schemaVersion": 1, "id": pid, "kinds": ["sidebar"], "entryPoints": {"sidebar": "Panel.qml"}, "sidebar": {"icon": "notes", "side": "left", "aliases": ["Upper"]}},
        {"schemaVersion": 1, "id": pid, "kinds": ["sidebar"], "entryPoints": {}, "sidebars": [{"id": f"{pid}.s1", "icon": "n", "side": "left", "entry": "Panel.qml"}]},
        {"schemaVersion": 1, "id": pid, "kinds": ["sidebar"], "entryPoints": {}, "sidebars": [{"id": f"{pid}.s1", "icon": "n", "side": "left", "entry": "../Panel.qml"}]},
        {"schemaVersion": 1, "id": pid, "kinds": ["sidebar"], "entryPoints": {"sidebar": "Panel.qml"}, "sidebar": {"icon": "n", "side": "left"}, "sidebars": [{"id": f"{pid}.s1", "icon": "n", "side": "left", "entry": "Panel.qml"}]},
    ]:
        add(raw, name=f"sb_{len(cases)}")

    # Service
    for svc in [
        {},
        {"readyProperty": "isReady", "errorProperty": "lastError", "healthTimeoutMs": 500, "restart": "none", "maxRestarts": 1, "backoffMs": 0},
        {"readyProperty": "same", "errorProperty": "same"},
        {"readyProperty": "BadName"},
        {"healthTimeoutMs": 499},
        {"healthTimeoutMs": 60001},
        {"healthTimeoutMs": 1000.5},
        {"restart": "always"},
        {"maxRestarts": 0},
        {"maxRestarts": 11},
        {"backoffMs": -1},
        {"backoffMs": 60001},
        {"unknown": 1},
    ]:
        add({"schemaVersion": 1, "id": pid, "kinds": ["service"], "entryPoints": {"service": "Main.qml"}, "service": svc}, name=f"svc_{len(cases)}")
    add({"schemaVersion": 1, "id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}, "service": {}}, name="svc_wrong_kind")

    # Tools
    for tools in [
        [{"id": "t1", "action": "launcher", "entry": "run.sh"}],
        [{"id": "t1", "action": "translate", "entry": "run.sh", "args": ["--json"], "label": "Tr", "description": "Desc"}],
        [{"id": "t1", "action": "bogus", "entry": "run.sh"}],
        [{"id": "t1", "action": "launcher", "entry": "missing.sh"}],
        [{"id": "t1", "action": "launcher", "entry": "run.sh", "args": [1]}],
        [{"id": "t1", "action": "launcher", "entry": "run.sh", "label": "  "}],
        [{"id": "t1", "action": "launcher", "entry": "run.sh"}, {"id": "t2", "action": "launcher", "entry": "run.sh"}],
    ]:
        add({"schemaVersion": 1, "id": pid, "kinds": ["overlay"], "entryPoints": {"overlay": "Main.qml"}, "tools": tools}, name=f"tools_{len(cases)}")

    # Compositor
    for cmp_cfg in [
        {"session": [{"desktop": "foo", "env": ["FOO_SIG"], "priority": 10}]},
        {"session": [{"desktop": "foo"}], "capabilities": ["super-key-a11y"], "outputs_cmd": ["cmd", "arg"], "main": True, "start_cmd": "foo-start"},
        {"session": []},
        {"session": [{}]},
        {"session": [{"env": ["1BAD"]}]},
        {"session": [{"desktop": "foo", "priority": True}]},
        {"session": [{"desktop": "foo"}], "capabilities": ["unknown"]},
        {"session": [{"desktop": "foo"}], "main": "yes"},
        {"session": [{"desktop": "foo"}], "start_cmd": "   "},
        {"capabilities": ["super-key-a11y"]},
    ]:
        add({"schemaVersion": 1, "id": pid, "category": "compositor", "kinds": ["service"], "entryPoints": {"service": "Main.qml"}, "compositor": cmp_cfg}, name=f"cmp_{len(cases)}")
    add({"schemaVersion": 1, "id": pid, "category": "other", "kinds": ["service"], "entryPoints": {"service": "Main.qml"}, "compositor": {"session": [{"desktop": "x"}]}}, name="cmp_wrong_cat")

    # Randomized fuzz batch to exceed 160 total cases
    kinds_pool = ["overlay", "drawer", "service", "edge"]
    palettes = list(mf._BAR_WIDGET_PALETTES) + ["nope"]
    sides = list(mf._SIDEBAR_SIDES) + ["center"]
    restarts = list(mf._SERVICE_RESTARTS) + ["crash"]
    while len(cases) < 180:
        kind = rng.choice(["overlay", "service", "bar-widget", "sidebar"])
        raw = {"schemaVersion": rng.choice([1, 1, 1, 2]), "id": pid, "kinds": [kind], "entryPoints": {kind: rng.choice(["Main.qml", "Panel.qml", "bad.txt"])}}
        if rng.random() < 0.4:
            raw["order"] = rng.choice([-5, 0, 12, 3.2, False])
        if rng.random() < 0.4:
            raw["label"] = rng.choice(["Label", " ", ""])
        if kind == "bar-widget":
            orient = rng.choice([["horizontal"], ["vertical"], ["horizontal", "vertical"], []])
            bw: dict[str, Any] = {"icon": rng.choice(["x", " "]), "orientations": orient, "palette": rng.choice(palettes)}
            if rng.random() < 0.6:
                bw["verticalMode"] = rng.choice(["stack", "rotate", "iconPopup", "flip"])
            if rng.random() < 0.4:
                bw["materialPill"] = rng.choice([True, False, "yes"])
            raw["barWidget"] = bw
        elif kind == "sidebar":
            sb: dict[str, Any] = {"icon": rng.choice(["n", ""]), "side": rng.choice(sides), "width": rng.choice([279, 280, 420, 720, 721, 400.5, True])}
            if rng.random() < 0.5:
                sb["aliases"] = rng.choice([["ok.alias"], ["Bad"], ["weather"], []])
            raw["sidebar"] = sb
        elif kind == "service":
            raw["service"] = {
                "readyProperty": rng.choice(["serviceReady", "ready", "9bad"]),
                "errorProperty": rng.choice(["serviceError", "ready", "err"]),
                "healthTimeoutMs": rng.choice([499, 500, 5000, 60000, 60001]),
                "restart": rng.choice(restarts),
                "maxRestarts": rng.choice([0, 1, 3, 10, 11]),
                "backoffMs": rng.choice([-1, 0, 100, 60000, 60001]),
            }
        elif rng.random() < 0.3:
            raw["kinds"] = rng.sample(kinds_pool, 2)
            raw["entryPoints"] = {k: "Main.qml" for k in raw["kinds"]}
        add(raw, name=f"fuzz_{len(cases)}")
    return cases


def _build_contract_cases() -> list[dict[str, Any]]:
    rng = random.Random(20261231)
    cases: list[dict[str, Any]] = []
    proto_names = ["__proto__", "constructor", "prototype"]
    ids_pool = [
        "io.example.a", "io.example.b", "io.example.c", "io.example.d",
        "bar", "settings", "shell.bar", "nyxuri.fake", "weather", "island",
        "capsuleGroup", "lock", "unit", "io.example.a.w1", "io.example.a.s1",
    ] + proto_names

    base_existing = [
        {"id": "shell.bar", "domain": "bar", "isThirdParty": False, "settingsRoutes": [{"id": "bar", "aliases": ["pill"]}], "actions": []},
        {"id": "io.example.b", "domain": "io.example.b", "isThirdParty": True, "dependencies": ["io.example.c"], "settingsRoutes": [{"id": "b.route", "aliases": ["b.alias"]}], "actions": [{"id": "nyxuri:io.example.b:run", "target": "io.example.b", "method": "run"}], "tools": [{"id": "b.tool", "action": "launcher"}], "barWidgets": [{"id": "io.example.b.w"}], "sidebars": [{"id": "io.example.b.s", "aliases": ["b.salias"]}]},
        {"id": "io.example.c", "domain": "io.example.c", "isThirdParty": True, "dependencies": ["io.example.d"], "settingsRoutes": [], "actions": []},
        {"id": "io.example.d", "domain": "io.example.d", "isThirdParty": True, "dependencies": [], "settingsRoutes": [], "actions": []},
    ]

    # Targeted edge cases (prototype pollution, cycles of length 1..4, reserved ids, excludeOwner)
    for target in proto_names:
        cases.append({
            "candidate": {"id": "io.example.a", "isThirdParty": True, "actions": [{"id": f"nyxuri:{target}:go", "target": target, "method": "go"}]},
            "existing": base_existing,
            "options": {},
            "declarations": {"ipc": [{"target": target, "methods": ["go"]}], "intents": [{"target": target}]},
        })

    # Cycles of len 1, 2, 3, 4
    for deps, extra in [
        (["io.example.a"], []),
        (["io.example.b"], [{"id": "io.example.b", "dependencies": ["io.example.a"]}]),
        (["io.example.b"], [{"id": "io.example.b", "dependencies": ["io.example.c"]}, {"id": "io.example.c", "dependencies": ["io.example.a"]}]),
        (["io.example.b"], [{"id": "io.example.b", "dependencies": ["io.example.c"]}, {"id": "io.example.c", "dependencies": ["io.example.d"]}, {"id": "io.example.d", "dependencies": ["io.example.a"]}]),
    ]:
        cases.append({
            "candidate": {"id": "io.example.a", "isThirdParty": True, "dependencies": deps},
            "existing": extra or base_existing,
            "options": {},
            "declarations": {"ipc": [], "intents": []},
        })

    # Random fuzz batch to 180 total cases
    while len(cases) < 180:
        cid = rng.choice(ids_pool)
        domain = rng.choice([cid, "bar", "settings", "shell.x", "io.example.custom", "io.example.b"])
        settings = []
        if rng.random() < 0.6:
            settings.append({"id": rng.choice(["s.id", "b.route", "b.alias", "dup.id"]), "aliases": rng.sample(["dup.id", "b.alias", "ok.a", "b.route"], rng.randint(0, 3))})
        actions = []
        if rng.random() < 0.7:
            t = rng.choice([cid, "io.example.b", "settings", "io.example.a", "missing.target", *proto_names])
            m = rng.choice(["ping", "run", "open"])
            aid = rng.choice([f"nyxuri:{t}:{m}", f"nyxuri:{t}:{m}:sub", "wrong.prefix", "b.route"])
            actions.append({"id": aid, "target": t, "method": m})
        tools = [{"id": "t", "action": rng.choice(["launcher", "translate"])}] if rng.random() < 0.3 else []
        deps = rng.sample(["io.example.a", "io.example.b", "io.example.c", "io.example.d", "missing.dep"], rng.randint(0, 2))
        bw_list = [{"id": rng.choice([cid, f"{cid}.w1", "io.example.b.w", "island", "capsuleGroup", "bare", "other.w"])}] if rng.random() < 0.4 else []
        sb_list = [{"id": rng.choice([f"{cid}.s1", "io.example.b.s", "weather", "bare", "b.salias", ""]), "aliases": rng.sample(["weather", "Upper", "b.salias", "io.example.b.s", f"{cid}.s1", "ok.sa"], rng.randint(0, 2))}] if rng.random() < 0.4 else []
        cand: dict[str, Any] = {
            "id": cid,
            "domain": domain,
            "isThirdParty": rng.choice([True, True, True, False]),
            "settingsRoutes": settings,
            "actions": actions,
            "tools": tools,
            "dependencies": deps,
            "barWidgets": bw_list,
            "sidebars": sb_list,
        }
        opts = {"excludeOwner": rng.choice(["", "io.example.b", cid])}
        ipc = []
        if rng.random() < 0.7:
            ipc_t = rng.choice([cid, "io.example.b", "settings", "io.example.a", *proto_names])
            ipc.append({"target": ipc_t, "methods": rng.choice([["ping"], ["ping", "ping"], ["other"], []])})
        intents = []
        if rng.random() < 0.4:
            intents.append({"target": rng.choice([cid, "io.example.b", "settings", *proto_names])})
        cases.append({
            "candidate": cand,
            "existing": base_existing,
            "options": opts,
            "declarations": {"ipc": ipc, "intents": intents},
        })
    return cases


class TestProtocolSpecParity(unittest.TestCase):
    def test_spec_json_js_and_python_constants_match(self) -> None:
        spec = ps.load_protocol_spec()
        self.assertEqual(ps.JS_SPEC_PATH.read_text(encoding="utf-8"), ps.render_js_spec(spec))
        js = _node_run(
            """
console.log(JSON.stringify({
  spec: ProtocolSpec.SPEC,
  manifest: {
    SCHEMA_VERSION: Manifest.SCHEMA_VERSION,
    KINDS: Manifest.KINDS,
    TOP_KEYS: Manifest.TOP_KEYS,
    AVAILABILITY: Manifest.AVAILABILITY,
    CONFIRMATIONS: Manifest.CONFIRMATIONS,
    BAR_WIDGET_KEYS: Manifest.BAR_WIDGET_KEYS,
    BAR_WIDGET_ITEM_KEYS: Manifest.BAR_WIDGET_ITEM_KEYS,
    BAR_WIDGET_ORIENTATIONS: Manifest.BAR_WIDGET_ORIENTATIONS,
    BAR_WIDGET_VERTICAL_MODES: Manifest.BAR_WIDGET_VERTICAL_MODES,
    BAR_WIDGET_PALETTES: Manifest.BAR_WIDGET_PALETTES,
    SIDEBAR_KEYS: Manifest.SIDEBAR_KEYS,
    SIDEBAR_ITEM_KEYS: Manifest.SIDEBAR_ITEM_KEYS,
    SIDEBAR_SIDES: Manifest.SIDEBAR_SIDES,
    SIDEBAR_BUILTIN_VOCABULARY: Manifest.SIDEBAR_BUILTIN_VOCABULARY,
    SERVICE_KEYS: Manifest.SERVICE_KEYS,
    SERVICE_RESTARTS: Manifest.SERVICE_RESTARTS,
    TOOL_ACTIONS: Manifest.TOOL_ACTIONS,
    TOOL_KEYS: Manifest.TOOL_KEYS
  },
  contract: {
    FIRST_PARTY_DOMAINS: Contract.FIRST_PARTY_DOMAINS,
    RESERVED_PLUGIN_PREFIXES: Contract.RESERVED_PLUGIN_PREFIXES,
    RESERVED_BAR_WIDGET_IDS: Contract.RESERVED_BAR_WIDGET_IDS,
    RESERVED_SIDEBAR_VOCABULARY: Contract.RESERVED_SIDEBAR_VOCABULARY,
    RESERVED_ACTION_TARGETS: Contract.RESERVED_ACTION_TARGETS
  }
}));
""",
            {},
        )
        self.assertEqual(js["spec"], spec)
        self.assertEqual(js["manifest"]["SCHEMA_VERSION"], mf.SCHEMA_VERSION)
        self.assertEqual(js["manifest"]["KINDS"], list(mf.KINDS))
        self.assertEqual(sorted(js["manifest"]["TOP_KEYS"]), sorted(mf._TOP_KEYS))
        self.assertEqual(js["manifest"]["AVAILABILITY"], list(mf.AVAILABILITY))
        self.assertEqual(js["manifest"]["CONFIRMATIONS"], list(mf._CONFIRMATIONS))
        self.assertEqual(sorted(js["manifest"]["BAR_WIDGET_KEYS"]), sorted(mf._BAR_WIDGET_KEYS))
        self.assertEqual(sorted(js["manifest"]["BAR_WIDGET_ITEM_KEYS"]), sorted(mf._BAR_WIDGET_ITEM_KEYS))
        self.assertEqual(js["manifest"]["BAR_WIDGET_ORIENTATIONS"], list(mf._BAR_WIDGET_ORIENTATIONS))
        self.assertEqual(js["manifest"]["BAR_WIDGET_VERTICAL_MODES"], list(mf._BAR_WIDGET_VERTICAL_MODES))
        self.assertEqual(js["manifest"]["BAR_WIDGET_PALETTES"], list(mf._BAR_WIDGET_PALETTES))
        self.assertEqual(sorted(js["manifest"]["SIDEBAR_KEYS"]), sorted(mf._SIDEBAR_KEYS))
        self.assertEqual(sorted(js["manifest"]["SIDEBAR_ITEM_KEYS"]), sorted(mf._SIDEBAR_ITEM_KEYS))
        self.assertEqual(js["manifest"]["SIDEBAR_SIDES"], list(mf._SIDEBAR_SIDES))
        self.assertEqual(js["manifest"]["SIDEBAR_BUILTIN_VOCABULARY"], list(mf.SIDEBAR_BUILTIN_VOCABULARY))
        self.assertEqual(sorted(js["manifest"]["SERVICE_KEYS"]), sorted(mf._SERVICE_KEYS))
        self.assertEqual(js["manifest"]["SERVICE_RESTARTS"], list(mf._SERVICE_RESTARTS))
        self.assertEqual(js["manifest"]["TOOL_ACTIONS"], list(mf.TOOL_ACTIONS))
        self.assertEqual(sorted(js["manifest"]["TOOL_KEYS"]), sorted(mf._TOOL_KEYS))
        self.assertEqual(js["contract"]["FIRST_PARTY_DOMAINS"], hc.FIRST_PARTY_DOMAINS)
        self.assertEqual(js["contract"]["RESERVED_PLUGIN_PREFIXES"], hc.RESERVED_PLUGIN_PREFIXES)
        self.assertEqual(js["contract"]["RESERVED_BAR_WIDGET_IDS"], hc.RESERVED_BAR_WIDGET_IDS)
        self.assertEqual(js["contract"]["RESERVED_SIDEBAR_VOCABULARY"], hc.RESERVED_SIDEBAR_VOCABULARY)
        self.assertEqual(js["contract"]["RESERVED_ACTION_TARGETS"], hc.RESERVED_ACTION_TARGETS)

    def test_manifest_adversarial_parity_fuzz(self) -> None:
        cases = _build_manifest_cases()
        self.assertGreaterEqual(len(cases), 160)
        py_results: list[dict[str, Any]] = []
        with tempfile.TemporaryDirectory() as tmpdir:
            root = Path(tmpdir)
            for idx, case in enumerate(cases):
                pdir = root / f"case_{idx}"
                pdir.mkdir()
                for rel, ftype in case["files"].items():
                    target = pdir / rel
                    if target.exists() or target.is_symlink():
                        continue
                    if any((pdir / p).is_symlink() for p in Path(rel).parents if str(p) != "."):
                        continue
                    target.parent.mkdir(parents=True, exist_ok=True)
                    if ftype == "f":
                        target.write_text("ok", encoding="utf-8")
                    elif ftype == "l":
                        target.symlink_to(root / "nonexistent")
                # Rename dir to expected id so load_manifest checks id == namespace + dir.name
                actual = root / f"dir_{idx}" / case["id"]
                actual.parent.mkdir()
                pdir.rename(actual)
                (actual / "manifest.toml").write_text(_to_toml(case["raw"]), encoding="utf-8")
                try:
                    m = mf.load_manifest(actual, origin="third-party")
                    py_results.append({
                        "ok": True,
                        "id": m.id,
                        "kinds": m.kinds,
                        "order": m.order,
                        "label": m.label,
                        "category": m.category,
                        "dependencies": m.dependencies,
                        "entryPoints": m.entry_points,
                        "barWidgets": m.bar_widgets,
                        "sidebars": m.sidebars,
                        "service": m.service,
                        "compositor": m.compositor,
                        "tools": m.tools,
                    })
                except Exception as exc:
                    py_results.append({"ok": False, "error": str(exc)})

        js_results = _node_run(
            """
const origWarn = console.warn;
console.warn = function () {};
const out = PAYLOAD.map(function (c) {
  const rec = Manifest.validate(c.raw, c.id, "/tmp/" + c.id, { files: c.files });
  if (!rec) return { ok: false };
  return {
    ok: true,
    id: rec.id,
    kinds: rec.kinds,
    order: rec.order,
    label: rec.label,
    category: rec.category,
    dependencies: rec.dependencies,
    entryPoints: rec.entryPoints,
    barWidgets: rec.barWidgets.map(function (w) {
      const copy = Object.assign({}, w);
      delete copy.entryUrl;
      delete copy.optionsUrl;
      return copy;
    }),
    sidebars: rec.sidebars.map(function (s) {
      const copy = Object.assign({}, s);
      delete copy.entryUrl;
      return copy;
    }),
    service: rec.service,
    compositor: rec.compositor,
    tools: rec.tools.map(function (t) {
      const copy = Object.assign({}, t);
      delete copy.entryUrl;
      return copy;
    })
  };
});
console.warn = origWarn;
console.log(JSON.stringify(out));
""",
            cases,
        )
        mismatches = []
        for case, py, js in zip(cases, py_results, js_results):
            if py["ok"] != js["ok"]:
                mismatches.append((case["name"], py, js))
            elif py["ok"]:
                py_clean = {k: v for k, v in py.items() if k != "ok"}
                js_clean = {k: v for k, v in js.items() if k != "ok"}
                if py_clean != js_clean:
                    mismatches.append((case["name"], py_clean, js_clean))
        self.assertEqual(mismatches, [], f"Found {len(mismatches)} manifest parity mismatches; first: {mismatches[:3]}")

    def test_host_contract_adversarial_parity_fuzz(self) -> None:
        cases = _build_contract_cases()
        self.assertGreaterEqual(len(cases), 160)
        py_results = [
            {
                "claims": hc.claims_from_records([c["candidate"], *c["existing"]]),
                "candidateConflicts": hc.validate_candidate(c["candidate"], c["existing"], options=c["options"]),
                "handlerConflicts": hc.validate_handlers(c["declarations"], c["candidate"], c["existing"], options=c["options"]),
            }
            for c in cases
        ]
        js_results = _node_run(
            """
const out = PAYLOAD.map(function (c) {
  return {
    claims: Contract.claimsFromRecords([c.candidate].concat(c.existing)),
    candidateConflicts: Contract.validateCandidate(c.candidate, c.existing, c.options),
    handlerConflicts: Contract.validateHandlers(c.declarations, c.candidate, c.existing, c.options)
  };
});
console.log(JSON.stringify(out));
""",
            cases,
        )
        mismatches = [
            (idx, py, js)
            for idx, (py, js) in enumerate(zip(py_results, js_results))
            if py != js
        ]
        self.assertEqual(mismatches, [], f"Found {len(mismatches)} contract parity mismatches; first: {mismatches[:2]}")


if __name__ == "__main__":
    unittest.main()
