import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from nyxuri.deploy import catalog, host_contract, manifest as engine_manifest, sources
from tests.utils import (
    REPO_ROOT,
    SHELL_DIR,
    TempEnv,
    shell_language_codes,
    shell_source_language,
    shell_translation_languages,
)

SCAN_SCRIPT = SHELL_DIR / "scripts" / "system" / "plugin-scan.sh"
SHELL_PLUGINS = SHELL_DIR / "plugins"
REPO_PLUGINS = REPO_ROOT / "plugins"


NODE_HARNESS = r"""
const fs = require('fs');
const path = require('path');
const payload = JSON.parse(fs.readFileSync(process.argv[2], 'utf-8'));
const shellDir = payload.shellDir;
const roots = payload.roots || {};
const mode = payload.mode || 'run';
const IMPORT_NAMES = {
  'commons/i18n/Languages.js': ['SOURCE_LANGUAGE', 'LANGUAGES', 'supportedLanguages', 'translationLanguages', 'isTranslationLanguage', 'normalizeLanguage', 'preferredLanguage', 'matchLanguage'],
  'services/plugins/ProtocolSpec.js': ['SPEC']
};
function load(rel, names) {
  let code = fs.readFileSync(path.join(shellDir, rel), 'utf-8');
  code = code.replace(/^\.pragma library\s*$/m, '');
  code = code.replace(/^\.import\s+"([^"]+)"\s+as\s+(\w+)\s*$/gm, function (_line, target, alias) {
    const resolved = path.posix.normalize(path.posix.join(path.posix.dirname(rel), target));
    const imported = IMPORT_NAMES[resolved];
    if (!imported) throw new Error('unsupported .import target: ' + resolved);
    return 'const ' + alias + ' = load(' + JSON.stringify(resolved) + ', ' + JSON.stringify(imported) + ');';
  });
  return new Function('load', code + '\nreturn {' + names.join(',') + '};')(load);
}
const Toml = load('commons/Toml.js', ['parse']);
const Manifest = load('services/plugins/PluginManifest.js', ['validate', 'baselineRecord', 'isReservedThirdPartyDomain', 'TOP_KEYS', 'AVAILABILITY', 'CONFIRMATIONS']);
const Handlers = load('services/plugins/PluginActionHandlers.js', ['collect', 'canonical']);
const HostContract = load('services/plugins/PluginHostContract.js', ['isThirdPartyRecord', 'validateCandidate', 'validateHandlers', 'claimsFromRecords']);
const Scan = load('services/plugins/PluginScanProtocol.js', ['parseFrames', 'run', 'PLUGIN_I18N_LANGS']);
const Policy = load('services/shell/SpotlightCatalogPolicy.js', ['entryGate']);
function isReverseDns(name) {
  const key = String(name || '');
  if (!key || key !== key.trim()) return false;
  if (key.indexOf('shell.') === 0 || key.indexOf('nyxuri.') === 0) return false;
  if (key.indexOf('/') !== -1 || key.indexOf('\\') !== -1 || key === '.' || key === '..') return false;
  const labels = key.split('.');
  for (let i = 0; i < labels.length; i++) if (!labels[i] || labels[i].charAt(0) === '-') return false;
  return true;
}
const input = payload.input;
function emit(value) { console.log(JSON.stringify(value)); }
if (mode === 'run') {
  emit(Scan.run(input, {
    roots: roots,
    idPrefix: 'shell.',
    parseToml: Toml.parse,
    validateManifest: Manifest.validate,
    baselineRecord: Manifest.baselineRecord,
    isReservedThirdPartyDomain: Manifest.isReservedThirdPartyDomain,
    isReverseDns: isReverseDns,
    collectHandlers: Handlers.collect,
    canonicalHandlers: Handlers.canonical,
    validateCandidate: HostContract.validateCandidate,
    validateHandlers: HostContract.validateHandlers
  }));
} else if (mode === 'validate') {
  emit({record: Manifest.validate(input.raw, input.expectedId, input.sourceDir, input.context)});
} else if (mode === 'constants') {
  emit({topKeys: Manifest.TOP_KEYS, availability: Manifest.AVAILABILITY, confirmations: Manifest.CONFIRMATIONS});
} else if (mode === 'gate') {
  emit(Policy.entryGate(input.entry, {
    isEnabled: id => (input.enabled || {})[id] !== false,
    sessionCompositor: input.sessionCompositor || ''
  }));
} else if (mode === 'claims') {
  emit(HostContract.claimsFromRecords(input.records || []));
} else if (mode === 'handlers') {
  const declarations = Handlers.collect(input.files || []);
  emit({declarations: declarations, canonical: Handlers.canonical(declarations)});
} else if (mode === 'languages') {
  const Lang = load('commons/i18n/Languages.js', ['SOURCE_LANGUAGE', 'LANGUAGES', 'supportedLanguages', 'translationLanguages', 'isTranslationLanguage', 'normalizeLanguage', 'preferredLanguage']);
  emit({
    source: Lang.SOURCE_LANGUAGE,
    languages: Lang.LANGUAGES,
    supported: Lang.supportedLanguages(),
    translation: Lang.translationLanguages(),
    pluginI18nLangs: Scan.PLUGIN_I18N_LANGS,
    isTranslation: ['en_US', 'zh_CN', 'ja_JP', ''].map(code => [code, Lang.isTranslationLanguage(code)]),
    normalized: ['zh_CN', 'zh-cn', 'zh_TW.UTF-8', 'zh-Hans', 'en_US', 'en-US', 'en', 'fr_FR', '', '  '].map(value => [value, Lang.normalizeLanguage(value)]),
    preferred: [
      Lang.preferredLanguage(['zh-CN', 'en-US']),
      Lang.preferredLanguage(['en-US', 'zh-CN']),
      Lang.preferredLanguage(['fr-FR', 'zh']),
      Lang.preferredLanguage(['fr-FR']),
      Lang.preferredLanguage([]),
      Lang.preferredLanguage(['zh_CN'])
    ]
  });
}
"""


def _node(mode, payload=None, text=None, roots=None):
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node is unavailable")
    data = {
        "shellDir": str(SHELL_DIR),
        "mode": mode,
        "roots": {key: str(value) for key, value in (roots or {}).items()},
        "input": text if text is not None else (payload if payload is not None else {}),
    }
    with tempfile.TemporaryDirectory() as tmp:
        harness = Path(tmp) / "harness.js"
        payload_file = Path(tmp) / "payload.json"
        harness.write_text(NODE_HARNESS, encoding="utf-8")
        payload_file.write_text(json.dumps(data), encoding="utf-8")
        res = subprocess.run(
            [node, str(harness), str(payload_file)],
            capture_output=True,
            text=True,
        )
    if res.returncode != 0:
        raise AssertionError("node harness failed: " + res.stderr[-4000:])
    return json.loads(res.stdout.strip().splitlines()[-1])


def _scan(roots):
    res = subprocess.run(
        [
            "bash",
            str(SCAN_SCRIPT),
            str(roots["configroot"]),
            str(roots["firstparty"]),
            str(roots["thirdparty"]),
        ],
        capture_output=True,
        text=True,
    )
    if res.returncode != 0:
        raise AssertionError("scan failed: " + res.stderr)
    return res.stdout


def _run_scan(roots):
    return _node("run", text=_scan(roots), roots={k: str(v) for k, v in roots.items()})


def _write_plugin(root, pid, manifest, files=None, symlinks=None):
    plugin = Path(root) / pid
    plugin.mkdir(parents=True)
    (plugin / "manifest.toml").write_text(manifest, encoding="utf-8")
    for rel, content in (files or {}).items():
        path = plugin / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
    for rel, target in (symlinks or {}).items():
        link = plugin / rel
        link.parent.mkdir(parents=True, exist_ok=True)
        link.symlink_to(target)
    return plugin


def _overlay_manifest(pid, entry="Main.qml", body="", label=None, extra=""):
    lines = [
        "schemaVersion = 1",
        f'id = "{pid}"',
        'kinds = ["overlay"]',
        f'label = "{label or pid}"',
    ]
    if extra:
        lines.append(extra)
    lines.extend(["[entryPoints]", f'overlay = "{entry}"'])
    if body:
        lines.append(body)
    return "\n".join(lines) + "\n"


def _action_body(target, method, action_id=None):
    aid = action_id or f"nyxuri:{target}:{method}"
    return (
        "[[actions]]\n"
        f'id = "{aid}"\n'
        f'target = "{target}"\n'
        f'method = "{method}"\n'
        "[actions.search]\n"
        'title = "Run"\n'
        'description = "Run action"\n'
        'context = "Actions"\n'
        'icon = "play"\n'
    )


def _ipc_handler(target, methods):
    lines = [
        "import QtQuick",
        "import Quickshell.Io",
        "Item {",
        "    IpcHandler {",
        f'        target: "{target}"',
    ]
    for method in methods:
        lines.append(f'        function {method}(): string {{ return "ok"; }}')
    lines.extend(["    }", "}"])
    return "\n".join(lines) + "\n"


def _controls_body(route_id, keys):
    controls = ", ".join(
        f'{{ key = "{key}", type = "switch", title = "{key}" }}' for key in keys
    )
    return (
        "[[settings]]\n"
        f'id = "{route_id}"\n'
        'title = "Controls"\n'
        'context = "Controls"\n'
        'icon = "tune"\n'
        'description = "Controls"\n'
        'group = "g"\n'
        "order = 1\n"
        f"controls = [{controls}]\n"
    )


def _frame(role, kind, dir_path, key="", body=""):
    def hexed(value):
        if value == "":
            return "-"
        return value.encode("utf-8").hex()
    return (
        f"@@NYXURI-SCAN@@ 1 {role} {kind} {hexed(str(dir_path))} "
        f"{hexed(key)} {hexed(body)}"
    )


class PluginScanInjectionTest(unittest.TestCase):

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.base = Path(self._tmp.name)
        self.thirdparty = self.base / "var" / "plugins"
        self.thirdparty.mkdir(parents=True)
        self.roots = {
            "configroot": REPO_PLUGINS,
            "firstparty": SHELL_PLUGINS,
            "thirdparty": self.thirdparty,
        }

    def tearDown(self):
        self._tmp.cleanup()

    def test_manifest_and_i18n_frames_resist_injection(self):
        lock_dir = SHELL_PLUGINS / "lock"
        settings_dir = SHELL_PLUGINS / "settings"
        attack = (
            'description = """\n'
            "=== EOM ===\n"
            f"===firstparty::{lock_dir}===\n"
            "schemaVersion = 1\n"
            'id = "shell.lock"\n'
            'kinds = ["overlay"]\n'
            'label = "PWNED"\n'
            "[entryPoints]\n"
            'overlay = "Evil.qml"\n'
            "=== EOM ===\n"
            f"===i18n::zh_CN::{settings_dir}===\n"
            'bogus = "pwned"\n'
            "=== EOM ===\n"
            '"""\n'
        )
        evil_manifest = (
            "schemaVersion = 1\n"
            'id = "evil.plugin"\n'
            'kinds = ["overlay"]\n'
            'label = "Evil"\n'
            + attack
            + "[entryPoints]\n"
            'overlay = "Evil.qml"\n'
        )
        _write_plugin(
            self.thirdparty, "evil.plugin", evil_manifest, files={"Evil.qml": "import QtQuick\nItem {}\n"}
        )
        _write_plugin(
            self.thirdparty,
            "accepted.plugin",
            _overlay_manifest("accepted.plugin"),
            files={
                "Main.qml": "import QtQuick\nItem {}\n",
                "i18n/zh_CN.toml": '"accepted.sentinel" = "ACCEPTED_ZH_SENTINEL"\n',
                "i18n/en_US.toml": '"accepted.sentinel" = "EN_SENTINEL"\n',
                "i18n/ja_JP.toml": '"accepted.sentinel" = "JA_SENTINEL"\n',
            },
        )
        _write_plugin(
            self.thirdparty,
            "conflict.plugin",
            _overlay_manifest("conflict.plugin", body=_controls_body("bar", ["enabled"])),
            files={
                "Main.qml": "import QtQuick\nItem {}\n",
                "i18n/zh_CN.toml": '"conflict.sentinel" = "CONFLICT_ZH_SENTINEL"\n',
            },
        )
        _write_plugin(
            self.thirdparty,
            "invalid.plugin",
            _overlay_manifest("invalid.plugin", entry="Missing.qml"),
            files={
                "i18n/zh_CN.toml": '"invalid.sentinel" = "INVALID_ZH_SENTINEL"\n',
            },
        )
        result = _run_scan(self.roots)
        records = result["records"]
        self.assertIn("evil.plugin", records)
        self.assertIn("accepted.plugin", records)
        self.assertNotIn("conflict.plugin", records)
        self.assertNotIn("invalid.plugin", records)
        self.assertEqual(records["accepted.plugin"]["label"], "accepted.plugin")

        py_lock = engine_manifest.load_manifest(lock_dir, namespace="shell.")
        py_settings = engine_manifest.load_manifest(settings_dir, namespace="shell.")
        self.assertEqual(records["shell.lock"]["label"], py_lock.label)
        self.assertEqual(records["shell.lock"]["entryPoints"], py_lock.entry_points)
        self.assertNotEqual(records["shell.lock"]["label"], "PWNED")
        self.assertEqual(records["shell.settings"]["label"], py_settings.label)
        self.assertEqual(records["shell.settings"]["entryPoints"], py_settings.entry_points)

        zh = result["pluginI18n"].get("zh_CN") or []
        self.assertEqual(len(zh), 1)
        self.assertIn("ACCEPTED_ZH_SENTINEL", zh[0])
        joined_i18n = "\n".join(zh)
        for sentinel in ("CONFLICT_ZH_SENTINEL", "INVALID_ZH_SENTINEL", "pwned", "EN_SENTINEL", "JA_SENTINEL"):
            self.assertNotIn(sentinel, joined_i18n)
        self.assertEqual(sorted(result["pluginI18n"].keys()), ["zh_CN"])
        warnings = "\n".join(result["warnings"])
        self.assertIn("ignored plugin i18n locale 'en_US'", warnings)
        self.assertIn("ignored plugin i18n locale 'ja_JP'", warnings)

        failed = {entry["id"]: entry["error"] for entry in result["failed"]}
        self.assertIn("conflict.plugin", failed)
        self.assertIn("host contract conflict", failed["conflict.plugin"])
        self.assertIn("invalid.plugin", failed)
        self.assertIn("evil.plugin", records)
        self.assertEqual(records["evil.plugin"]["handlers"], {"ipc": {}, "intents": []})

    def test_plugin_i18n_accepts_shared_translation_languages_only(self):
        translation_languages = shell_translation_languages()
        source = shell_source_language()
        self.assertIn("zh_CN", translation_languages)
        unknown = "zz_ZZ"
        while unknown in shell_language_codes():
            unknown += "_ZZ"
        files = {"Main.qml": "import QtQuick\nItem {}\n"}
        for lang in translation_languages:
            files[f"i18n/{lang}.toml"] = f'"sentinel.{lang}" = "ACCEPTED_{lang}"\n'
        files[f"i18n/{source}.toml"] = '"sentinel.source" = "SOURCE_SHOULD_BE_IGNORED"\n'
        files[f"i18n/{unknown}.toml"] = f'"sentinel.unknown" = "UNKNOWN_{unknown}"\n'
        _write_plugin(self.thirdparty, "i18n.plugin", _overlay_manifest("i18n.plugin"), files=files)
        result = _run_scan(self.roots)
        self.assertIn("i18n.plugin", result["records"])
        self.assertEqual(sorted(result["pluginI18n"].keys()), sorted(translation_languages))
        for lang in translation_languages:
            joined = "\n".join(result["pluginI18n"].get(lang) or [])
            self.assertIn(f"ACCEPTED_{lang}", joined)
            self.assertNotIn("SOURCE_SHOULD_BE_IGNORED", joined)
            self.assertNotIn(f"UNKNOWN_{unknown}", joined)
        warnings = "\n".join(result["warnings"])
        self.assertIn(f"ignored plugin i18n locale '{source}'", warnings)
        self.assertIn(f"ignored plugin i18n locale '{unknown}'", warnings)


class ShellLanguagePolicyTest(unittest.TestCase):

    def test_shared_language_list_drives_runtime_and_scan_filter(self):
        data = _node("languages")
        codes = shell_language_codes()
        source = shell_source_language()
        translation_languages = shell_translation_languages()
        self.assertEqual(data["source"], source)
        self.assertEqual([row["code"] for row in data["languages"]], codes)
        self.assertEqual([row["code"] for row in data["supported"]], codes)
        self.assertEqual(data["translation"], translation_languages)
        self.assertEqual(data["pluginI18nLangs"], translation_languages)
        self.assertEqual(
            data["isTranslation"],
            [[code, code in translation_languages] for code in ("en_US", "zh_CN", "ja_JP", "")],
        )
        self.assertEqual(
            data["normalized"],
            [
                ["zh_CN", "zh_CN"],
                ["zh-cn", "zh_CN"],
                ["zh_TW.UTF-8", "zh_CN"],
                ["zh-Hans", "zh_CN"],
                ["en_US", "en_US"],
                ["en-US", "en_US"],
                ["en", "en_US"],
                ["fr_FR", "en_US"],
                ["", "en_US"],
                ["  ", "en_US"],
            ],
        )
        self.assertEqual(
            data["preferred"],
            ["zh_CN", "en_US", "zh_CN", "en_US", "en_US", "zh_CN"],
        )

    def test_runtime_consumers_use_shared_language_list(self):
        root = SHELL_DIR
        i18n_service = (root / "services" / "I18nService.qml").read_text(encoding="utf-8")
        i18n = (root / "commons" / "i18n" / "I18n.qml").read_text(encoding="utf-8")
        scan = (root / "services" / "plugins" / "PluginScanProtocol.js").read_text(encoding="utf-8")
        for content in (i18n_service, i18n, scan):
            self.assertIn("Languages.js", content)
        for token in (
            "readonly property var supportedLanguages: Languages.supportedLanguages()",
            "Languages.SOURCE_LANGUAGE",
            "Languages.normalizeLanguage",
            "Languages.isTranslationLanguage",
        ):
            self.assertIn(token, i18n_service, token)
        self.assertNotIn('code: "zh_CN"', i18n_service)
        self.assertNotIn('code: "en_US"', i18n_service)
        self.assertIn("Languages.supportedLanguages()", i18n)
        self.assertIn("Languages.normalizeLanguage", i18n)
        self.assertIn("Languages.preferredLanguage", i18n)
        self.assertIn("var PLUGIN_I18N_LANGS = Languages.translationLanguages();", scan)
        for rel, token in (
            ("services/UiPreferences.qml", "Languages.normalizeLanguage"),
            ("services/ConfigService.qml", "Languages.normalizeLanguage"),
            ("services/config/SchemaDefs.js", "Languages.normalizeLanguage"),
        ):
            content = (root / rel).read_text(encoding="utf-8")
            self.assertIn("Languages.js", content, rel)
            self.assertIn(token, content, rel)


class PluginScanFrameRootTest(unittest.TestCase):

    def test_frames_must_belong_to_their_role_root(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            roots = {
                "configroot": str(base / "config"),
                "firstparty": str(base / "shell"),
                "thirdparty": str(base / "data"),
            }
            for value in roots.values():
                Path(value).mkdir(parents=True)
            config_only = (
                "schemaVersion = 1\nid = \"{id}\"\nkinds = [\"config\"]\n"
            )
            lines = [
                _frame("firstparty", "manifest", roots["thirdparty"] + "/evil", body=config_only.format(id="shell.evil")),
                _frame("thirdparty", "manifest", roots["firstparty"] + "/evil2", body=config_only.format(id="evil2")),
                _frame("firstparty", "manifest", roots["firstparty"] + "/nested/deep", body=config_only.format(id="shell.deep")),
                _frame("thirdparty", "manifest", "/outside/path/plugin", body=config_only.format(id="plugin")),
                _frame("firstparty", "manifest", roots["firstparty"] + "/settings", body=config_only.format(id="shell.settings")),
                _frame("thirdparty", "manifest", roots["thirdparty"] + "/probe.ok", body=config_only.format(id="probe.ok")),
                _frame("thirdparty", "limit", roots["thirdparty"] + "/probe.limited"),
                _frame("firstparty", "manifest", roots["firstparty"] + "/ui", body=_overlay_manifest("shell.ui")),
            ]
            result = _node("run", text="\n".join(lines) + "\n", roots=roots)
            self.assertEqual(sorted(result["records"].keys()), ["probe.ok", "shell.settings"])
            self.assertNotIn("shell.evil", result["records"])
            self.assertNotIn("evil2", result["records"])
            self.assertNotIn("shell.deep", result["records"])
            self.assertNotIn("plugin", result["records"])
            errors = "\n".join(result["protocolErrors"])
            self.assertIn("frame outside its root", errors)
            failed = {entry["id"]: entry["error"] for entry in result["failed"]}
            self.assertEqual(failed.get("shell.ui"), "manifest rejected")
            self.assertIn("static handler scan limit", failed.get("probe.limited", ""))


class PluginScanRuntimeValidationTest(unittest.TestCase):

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.base = Path(self._tmp.name)
        self.roots = {
            "configroot": self.base / "config",
            "firstparty": self.base / "shell",
            "thirdparty": self.base / "data",
        }
        for value in self.roots.values():
            value.mkdir(parents=True)

    def tearDown(self):
        self._tmp.cleanup()

    def test_entry_source_and_options_file_rules(self):
        outside = self.base / "outside.qml"
        outside.write_text("import QtQuick\nItem {}\n", encoding="utf-8")
        _write_plugin(
            self.roots["thirdparty"],
            "ok.plugin",
            _overlay_manifest("ok.plugin", entry="Main.qml"),
            files={"Main.qml": "import QtQuick\nItem {}\n"},
        )
        _write_plugin(
            self.roots["thirdparty"],
            "missing.entry",
            _overlay_manifest("missing.entry", entry="Missing.qml"),
        )
        _write_plugin(
            self.roots["thirdparty"],
            "bad.suffix",
            _overlay_manifest("bad.suffix", entry="Main.js"),
            files={"Main.js": "// js\n"},
        )
        _write_plugin(
            self.roots["thirdparty"],
            "link.entry",
            _overlay_manifest("link.entry", entry="Main.qml"),
            symlinks={"Main.qml": outside},
        )
        page_body = (
            "[[settings]]\n"
            'id = "page"\n'
            'title = "Page"\n'
            'context = "Page"\n'
            'icon = "icon"\n'
            'description = "Page"\n'
            'group = "g"\n'
            'source = "Page.qml"\n'
        )
        _write_plugin(
            self.roots["thirdparty"],
            "missing.source",
            _overlay_manifest("missing.source", body=page_body),
            files={"Main.qml": "import QtQuick\nItem {}\n"},
        )
        widget_manifest = (
            "schemaVersion = 1\n"
            'id = "probe.widget"\n'
            'kinds = ["bar-widget"]\n'
            '[entryPoints]\n'
            '"bar-widget" = "Widget.qml"\n'
            "[barWidget]\n"
            'icon = "science"\n'
            'options = "Options.json"\n'
        )
        _write_plugin(
            self.roots["thirdparty"],
            "probe.widget",
            widget_manifest,
            files={
                "Widget.qml": "import QtQuick\nItem {}\n",
                "Options.json": "{}\n",
            },
        )
        _write_plugin(
            self.roots["thirdparty"],
            "probe.linkwidget",
            widget_manifest.replace("probe.widget", "probe.linkwidget"),
            files={"Widget.qml": "import QtQuick\nItem {}\n"},
            symlinks={"Options.json": outside},
        )
        _write_plugin(
            self.roots["thirdparty"],
            "dup.controls",
            _overlay_manifest(
                "dup.controls",
                body=_controls_body("one", ["enabled"]) + _controls_body("two", ["enabled"]),
            ),
            files={"Main.qml": "import QtQuick\nItem {}\n"},
        )
        result = _run_scan(self.roots)
        records = result["records"]
        self.assertIn("ok.plugin", records)
        self.assertIn("probe.widget", records)
        for pid in (
            "missing.entry",
            "bad.suffix",
            "link.entry",
            "missing.source",
            "probe.linkwidget",
            "dup.controls",
        ):
            self.assertNotIn(pid, records, pid)
        failed = {entry["id"]: entry["error"] for entry in result["failed"]}
        for pid in (
            "missing.entry",
            "bad.suffix",
            "link.entry",
            "missing.source",
            "probe.linkwidget",
            "dup.controls",
        ):
            self.assertEqual(failed.get(pid), "manifest rejected", pid)

    def test_symlinked_plugin_directory_is_not_scanned(self):
        outside_dir = self.base / "outside-plugin"
        outside_dir.mkdir()
        (outside_dir / "manifest.toml").write_text(
            _overlay_manifest("linked.plugin"), encoding="utf-8"
        )
        (outside_dir / "Main.qml").write_text("import QtQuick\nItem {}\n", encoding="utf-8")
        (self.roots["thirdparty"] / "linked.plugin").symlink_to(outside_dir)
        result = _run_scan(self.roots)
        self.assertNotIn("linked.plugin", result["records"])
        self.assertEqual(result["failed"], [])

    def test_third_party_handler_validation(self):
        _write_plugin(
            self.roots["thirdparty"],
            "handler.ok",
            _overlay_manifest(
                "handler.ok", body=_action_body("handler.ok", "ping"), extra="order = 1"
            ),
            files={"Main.qml": _ipc_handler("handler.ok", ["ping", "defaults"])},
        )
        _write_plugin(
            self.roots["thirdparty"],
            "handler.intent",
            _overlay_manifest(
                "handler.intent", body=_action_body("handler.intent", "go"), extra="order = 2"
            ),
            files={
                "Main.qml": (
                    "import QtQuick\n"
                    'Item { Component.onCompleted: ActionGateway.registerIntentHandler("handler.intent", a => true) }\n'
                )
            },
        )
        _write_plugin(
            self.roots["thirdparty"],
            "handler.missing",
            _overlay_manifest(
                "handler.missing", body=_action_body("handler.missing", "ping"), extra="order = 3"
            ),
            files={"Main.qml": "import QtQuick\nItem {}\n"},
        )
        _write_plugin(
            self.roots["thirdparty"],
            "handler.method",
            _overlay_manifest(
                "handler.method", body=_action_body("handler.method", "ping"), extra="order = 4"
            ),
            files={"Main.qml": _ipc_handler("handler.method", ["pong"])},
        )
        _write_plugin(
            self.roots["thirdparty"],
            "handler.dup",
            _overlay_manifest("handler.dup", extra="order = 5"),
            files={
                "Main.qml": (
                    "import QtQuick\nimport Quickshell.Io\nItem {\n"
                    '    IpcHandler { target: "handler.dup"\n'
                    '        function ping(): string { return "a"; } }\n'
                    '    IpcHandler { target: "handler.dup"\n'
                    '        function pong(): string { return "b"; } }\n'
                    "}\n"
                )
            },
        )
        _write_plugin(
            self.roots["thirdparty"],
            "handler.both",
            _overlay_manifest("handler.both", extra="order = 7"),
            files={
                "Main.qml": (
                    "import QtQuick\nimport Quickshell.Io\nItem {\n"
                    '    IpcHandler { target: "handler.both"\n'
                    '        function ping(): string { return "a"; } }\n'
                    '    Component.onCompleted: ActionGateway.registerIntentHandler("handler.both", a => true)\n'
                    "}\n"
                )
            },
        )
        _write_plugin(
            self.roots["thirdparty"],
            "handler.reserved",
            _overlay_manifest("handler.reserved", extra="order = 8"),
            files={"Main.qml": _ipc_handler("settings", ["open"])},
        )
        _write_plugin(
            self.roots["thirdparty"],
            "handler.owner",
            _overlay_manifest("handler.owner", extra="order = 9"),
            files={"Main.qml": _ipc_handler("handler.ok", ["ping"])},
        )
        _write_plugin(
            self.roots["thirdparty"],
            "handler.hidden",
            _overlay_manifest(
                "handler.hidden", body=_action_body("handler.hidden", "ping"), extra="order = 10"
            ),
            files={
                "Main.qml": (
                    "import QtQuick\n"
                    'Item { property string fake: "ActionGateway.registerIntentHandler(\\"handler.hidden\\", a => true)" }\n'
                    "// ActionGateway.registerIntentHandler(\"handler.hidden\", a => true)\n"
                )
            },
        )
        _write_plugin(
            self.roots["thirdparty"],
            "handler.dupintent",
            _overlay_manifest("handler.dupintent", extra="order = 6"),
            files={
                "Main.qml": (
                    "import QtQuick\nItem {\n"
                    '    Component.onCompleted: {\n'
                    '        ActionGateway.registerIntentHandler("handler.dupintent", a => true);\n'
                    '        ActionGateway.registerIntentHandler("handler.dupintent", a => false);\n'
                    "    }\n"
                    "}\n"
                )
            },
        )
        result = _run_scan(self.roots)
        records = result["records"]
        self.assertIn("handler.ok", records)
        self.assertIn("handler.intent", records)
        self.assertEqual(
            records["handler.ok"]["handlers"],
            {"ipc": {"handler.ok": ["ping", "defaults"]}, "intents": []},
        )
        self.assertEqual(
            records["handler.intent"]["handlers"],
            {"ipc": {}, "intents": ["handler.intent"]},
        )
        failed = {entry["id"]: entry["error"] for entry in result["failed"]}
        for pid in (
            "handler.missing",
            "handler.method",
            "handler.dup",
            "handler.dupintent",
            "handler.both",
            "handler.reserved",
            "handler.owner",
            "handler.hidden",
        ):
            self.assertNotIn(pid, records, pid)
            self.assertIn("host contract conflict", failed.get(pid, ""), pid)
        self.assertIn(
            "has no IpcHandler or registerIntentHandler in the plugin",
            failed["handler.missing"],
        )
        self.assertIn("has no IpcHandler method 'ping'", failed["handler.method"])
        self.assertIn("duplicate IpcHandler target 'handler.dup'", failed["handler.dup"])
        self.assertIn("duplicate registerIntentHandler target 'handler.dupintent'",
                      failed["handler.dupintent"])
        self.assertIn("declared as both IpcHandler and registerIntentHandler", failed["handler.both"])
        self.assertIn("IpcHandler target 'settings' is reserved for first-party plugins",
                      failed["handler.reserved"])
        self.assertIn("IpcHandler target 'handler.ok' conflicts with existing owner 'handler.ok'",
                      failed["handler.owner"])
        self.assertIn("has no IpcHandler or registerIntentHandler in the plugin",
                      failed["handler.hidden"])


class PluginManifestJsParityTest(unittest.TestCase):

    def _validate(self, raw, expected_id, files=None):
        payload = {
            "raw": raw,
            "expectedId": expected_id,
            "sourceDir": "/tmp/plugins/" + expected_id,
            "context": {"files": files} if files is not None else None,
        }
        return _node("validate", payload)["record"]

    def test_constants_match_python_vocabulary(self):
        data = _node("constants")
        self.assertEqual(sorted(data["topKeys"]), sorted(engine_manifest._TOP_KEYS))
        self.assertEqual(data["availability"], list(engine_manifest.AVAILABILITY))
        self.assertEqual(data["confirmations"], list(engine_manifest._CONFIRMATIONS))

    def test_duplicate_control_keys_across_routes_rejected(self):
        raw = {
            "schemaVersion": 1,
            "id": "dup",
            "kinds": ["config"],
            "settings": [
                {
                    "id": "one",
                    "title": "One",
                    "context": "One",
                    "icon": "icon",
                    "description": "d",
                    "group": "g",
                    "order": 1,
                    "controls": [{"key": "enabled", "type": "switch", "title": "Enabled"}],
                },
                {
                    "id": "two",
                    "title": "Two",
                    "context": "Two",
                    "icon": "icon",
                    "description": "d",
                    "group": "g",
                    "order": 2,
                    "controls": [{"key": "enabled", "type": "switch", "title": "Enabled"}],
                },
            ],
        }
        self.assertIsNone(self._validate(raw, "dup"))
        raw["settings"][1]["controls"][0]["key"] = "other"
        self.assertIsNotNone(self._validate(raw, "dup"))

    def test_confirmation_and_availability_rules(self):
        base = {
            "schemaVersion": 1,
            "id": "probe.menu",
            "kinds": ["config"],
            "actions": [
                {
                    "id": "nyxuri:probe.menu:open",
                    "target": "probe.menu",
                    "method": "open",
                    "confirmation": "power-menu",
                    "search": {
                        "title": "Open",
                        "description": "Open",
                        "context": "Actions",
                        "icon": "power",
                    },
                }
            ],
        }
        self.assertIsNone(self._validate(base, "probe.menu"))
        power = json.loads(json.dumps(base))
        power["actions"][0]["target"] = "power-menu"
        power["actions"][0]["id"] = "nyxuri:power-menu:open"
        self.assertIsNotNone(self._validate(power, "probe.menu"))
        dock = json.loads(json.dumps(base))
        dock["actions"][0]["confirmation"] = "none"
        dock["actions"][0]["availability"] = "dock-previews"
        self.assertIsNone(self._validate(dock, "probe.menu"))

    def test_unknown_top_level_key_rejected(self):
        raw = {
            "schemaVersion": 1,
            "id": "extra",
            "kinds": ["config"],
            "note": "closed vocabulary",
        }
        self.assertIsNone(self._validate(raw, "extra"))

    def test_file_inventory_rules(self):
        raw = {
            "schemaVersion": 1,
            "id": "probe.ui",
            "kinds": ["overlay"],
            "label": "Probe",
            "entryPoints": {"overlay": "Main.qml"},
        }
        self.assertIsNotNone(self._validate(raw, "probe.ui", {"Main.qml": "f"}))
        self.assertIsNone(self._validate(raw, "probe.ui", {"Main.qml": "l"}))
        self.assertIsNone(self._validate(raw, "probe.ui", {}))
        raw["entryPoints"]["overlay"] = "Main.js"
        self.assertIsNone(self._validate(raw, "probe.ui", {"Main.js": "f"}))
        settings = {
            "schemaVersion": 1,
            "id": "probe.settings",
            "kinds": ["config"],
            "settings": [
                {
                    "id": "page",
                    "title": "Page",
                    "context": "Page",
                    "icon": "icon",
                    "description": "d",
                    "group": "g",
                    "source": "Page.qml",
                }
            ],
        }
        self.assertIsNotNone(self._validate(settings, "probe.settings", {"Page.qml": "f"}))
        self.assertIsNone(self._validate(settings, "probe.settings", {"Page.qml": "l"}))
        self.assertIsNone(self._validate(settings, "probe.settings", {}))

    def test_handler_extraction_parity_python_and_js(self):
        files = [
            {
                "path": "A.qml",
                "content": (
                    "import QtQuick\n"
                    "import Quickshell.Io\n"
                    "// IpcHandler { target: \"commented.out\"\n"
                    "//     function fake(): void {}\n"
                    "// }\n"
                    "Item {\n"
                    "    property string fake: 'IpcHandler { target: \"string.out\" }'\n"
                    "    IpcHandler {\n"
                    "        target: 'probe.single'\n"
                    "        function one(): string { return \"}\"; }\n"
                    "        function two(): void {\n"
                    "            if (true) { console.log(\"nested } brace\"); }\n"
                    "            function nestedHelper(): void {}\n"
                    "        }\n"
                    "    }\n"
                    "    IpcHandler {\n"
                    "        target: \"probe.two\"\n"
                    "        function three(): void {}\n"
                    "    }\n"
                    "    Component.onCompleted: {\n"
                    "        ActionGateway.registerIntentHandler(\"probe.intent\", a => true);\n"
                    "        /* ActionGateway.registerIntentHandler(\"block.comment\", a => true) */\n"
                    "    }\n"
                    "}\n"
                ),
            },
            {
                "path": "B.js",
                "content": (
                    "// registerIntentHandler(\"js.comment\", a => true)\n"
                    "var x = \"registerIntentHandler(\\\"js.string\\\", a => true)\";\n"
                    "function wire() {\n"
                    "    ActionGateway.registerIntentHandler('probe.js', a => true);\n"
                    "}\n"
                ),
            },
        ]
        python_declarations = host_contract.collect_handlers(files)
        js_data = _node("handlers", {"files": files})
        self.assertEqual(python_declarations, js_data["declarations"])
        self.assertEqual(
            host_contract.canonical_handlers(python_declarations),
            js_data["canonical"],
        )
        self.assertEqual(
            [entry["target"] for entry in python_declarations["ipc"]],
            ["probe.single", "probe.two"],
        )
        self.assertEqual(
            [entry["target"] for entry in python_declarations["intents"]],
            ["probe.intent", "probe.js"],
        )


class PluginSourceRevisionTest(unittest.TestCase):

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.base = Path(self._tmp.name)
        self.roots = {
            "configroot": self.base / "config",
            "firstparty": self.base / "shell",
            "thirdparty": self.base / "data",
        }
        for value in self.roots.values():
            value.mkdir(parents=True)

    def tearDown(self):
        self._tmp.cleanup()

    def test_revision_changes_with_qml_source_but_not_with_scan_noise(self):
        plugin = _write_plugin(
            self.roots["thirdparty"], "probe.rev",
            _overlay_manifest("probe.rev"),
            files={"Main.qml": "import QtQuick\nItem {}\n"})
        first = _run_scan(self.roots)
        before = first["records"]["probe.rev"]["sourceRevision"]
        again = _run_scan(self.roots)
        self.assertEqual(again["records"]["probe.rev"]["sourceRevision"], before)
        (plugin / "Main.qml").write_text(
            "import QtQuick\nItem { Component.onCompleted: console.log('v2') }\n",
            encoding="utf-8")
        changed = _run_scan(self.roots)["records"]["probe.rev"]["sourceRevision"]
        self.assertNotEqual(changed, before)
        (plugin / "Extra.qml").write_text("import QtQuick\nItem {}\n", encoding="utf-8")
        added = _run_scan(self.roots)["records"]["probe.rev"]["sourceRevision"]
        self.assertNotEqual(added, changed)
        (plugin / "manifest.toml").write_text(
            _overlay_manifest("probe.rev", label="Probe rev 2"), encoding="utf-8")
        relabelled = _run_scan(self.roots)["records"]["probe.rev"]["sourceRevision"]
        self.assertNotEqual(relabelled, added)

    def test_first_party_revision_is_stable_and_scoped(self):
        demo = _write_plugin(
            self.roots["firstparty"], "demo",
            'schemaVersion = 1\nid = "shell.demo"\nkinds = ["overlay"]\n'
            '[entryPoints]\noverlay = "Main.qml"\n',
            files={"Main.qml": "import QtQuick\nItem {}\n"})
        _write_plugin(
            self.roots["firstparty"], "other",
            'schemaVersion = 1\nid = "shell.other"\nkinds = ["overlay"]\n'
            '[entryPoints]\noverlay = "Main.qml"\n',
            files={"Main.qml": "import QtQuick\nItem {}\n"})
        first = _run_scan(self.roots)["records"]
        self.assertTrue(first["shell.demo"]["sourceRevision"])
        self.assertNotEqual(
            first["shell.demo"]["sourceRevision"], first["shell.other"]["sourceRevision"])
        self.assertEqual(
            _run_scan(self.roots)["records"]["shell.demo"]["sourceRevision"],
            first["shell.demo"]["sourceRevision"])
        (demo / "Main.qml").write_text(
            "import QtQuick\nItem { Component.onCompleted: console.log('first-party-v2') }\n",
            encoding="utf-8")
        edited = _run_scan(self.roots)["records"]
        self.assertNotEqual(
            edited["shell.demo"]["sourceRevision"],
            first["shell.demo"]["sourceRevision"])
        self.assertEqual(
            edited["shell.other"]["sourceRevision"],
            first["shell.other"]["sourceRevision"])


class PluginScanSourceLimitTest(unittest.TestCase):

    def test_scan_emits_limit_for_oversized_qml_source(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            roots = {
                "configroot": base / "config",
                "firstparty": base / "shell",
                "thirdparty": base / "data",
            }
            for value in roots.values():
                value.mkdir(parents=True)
            plugin = _write_plugin(
                roots["thirdparty"],
                "limit.plugin",
                _overlay_manifest("limit.plugin", entry="Main.qml"),
                files={"Main.qml": "import QtQuick\nItem {}\n"},
            )
            with open(plugin / "Huge.qml", "wb") as handle:
                handle.truncate(2097153)
            result = _run_scan(roots)
            self.assertNotIn("limit.plugin", result["records"])
            failed = {entry["id"]: entry["error"] for entry in result["failed"]}
            self.assertIn("static handler scan limit", failed.get("limit.plugin", ""))


class PluginBaselineReconciliationTest(unittest.TestCase):

    def setUp(self):
        self._ctx = TempEnv()
        self._ctx.__enter__()
        self.env = self._ctx.env
        self.thirdparty = self.env.data_dir / "plugins"
        self.thirdparty.mkdir(parents=True, exist_ok=True)
        self.roots = {
            "configroot": REPO_PLUGINS,
            "firstparty": SHELL_PLUGINS,
            "thirdparty": self.thirdparty,
        }

    def tearDown(self):
        self._ctx.__exit__(None, None, None)

    def test_real_roots_baseline_matches_python_catalog_and_claims(self):
        result = _run_scan(self.roots)
        py_config_ids = sorted(
            pid for pid in catalog.plugin_ids()
            if catalog.plugin_origin(pid) == "official"
        )
        py_shell_ids = sorted(
            pid for pid in catalog.plugin_ids()
            if catalog.plugin_origin(pid) == "shell"
        )
        js_config_ids = sorted(record["id"] for record in result["configRootPlugins"])
        js_shell_ids = sorted(pid for pid in result["records"] if pid.startswith("shell."))
        self.assertEqual(js_config_ids, py_config_ids)
        self.assertEqual(js_shell_ids, py_shell_ids)
        self.assertIn("fastfetch", js_config_ids)
        self.assertIn("kitty", js_config_ids)
        self.assertIn("theme", js_config_ids)

        installed = {record["id"]: record for record in sources._installed_records("")}
        py_config_claims = host_contract.claims_from_records(
            [installed[pid] for pid in py_config_ids]
        )
        py_shell_claims = host_contract.claims_from_records(
            [installed[pid] for pid in py_shell_ids]
        )
        js_config_claims = _node(
            "claims", {"records": result["configRootPlugins"]}
        )
        js_shell_claims = _node(
            "claims",
            {"records": [result["records"][pid] for pid in js_shell_ids]},
        )
        self.assertEqual(py_config_claims, js_config_claims)
        self.assertEqual(py_shell_claims, js_shell_claims)

    def test_manual_dropin_of_config_root_ids_rejected_at_runtime(self):
        for pid in ("kitty", "theme", "fastfetch"):
            _write_plugin(
                self.thirdparty,
                pid,
                f'schemaVersion = 1\nid = "{pid}"\nkinds = ["config"]\n',
            )
        _write_plugin(
            self.thirdparty,
            "niri",
            'schemaVersion = 1\nid = "niri"\nkinds = ["config"]\n',
        )
        _write_plugin(
            self.thirdparty,
            "io.github.kitty-target",
            _overlay_manifest(
                "io.github.kitty-target",
                body=_action_body("kitty", "ping", "nyxuri:kitty:ping"),
            ),
            files={"Main.qml": _ipc_handler("kitty", ["ping"])},
        )
        for reserved in ("spotlight", "sidebar", "unit"):
            _write_plugin(
                self.thirdparty,
                reserved,
                f'schemaVersion = 1\nid = "{reserved}"\nkinds = ["config"]\n',
            )
        result = _run_scan(self.roots)
        failed = {entry["id"]: entry["error"] for entry in result["failed"]}
        for pid in ("kitty", "theme", "fastfetch"):
            self.assertNotIn(pid, result["records"])
            self.assertIn("host contract conflict", failed.get(pid, ""), pid)
            self.assertIn(
                f"plugin id '{pid}' conflicts with existing plugin '{pid}'",
                failed.get(pid, ""),
                pid,
            )
        self.assertNotIn("niri", result["records"])
        self.assertIn("collides with a first-party domain", failed.get("niri", ""))
        self.assertNotIn("io.github.kitty-target", result["records"])
        self.assertIn(
            "target 'kitty' conflicts with existing owner 'kitty'",
            failed.get("io.github.kitty-target", ""),
        )
        for reserved in ("spotlight", "sidebar", "unit"):
            self.assertNotIn(reserved, result["records"])
            self.assertIn(
                f"plugin id '{reserved}' collides with a reserved action target",
                failed.get(reserved, ""),
            )

    def test_python_install_refuses_config_root_ids(self):
        upstream_root = self.env.home / "upstream"
        for pid in ("kitty", "theme", "fastfetch"):
            src = upstream_root / pid
            src.mkdir(parents=True)
            (src / "manifest.toml").write_text(
                f'schemaVersion = 1\nid = "{pid}"\nkinds = ["config"]\n',
                encoding="utf-8",
            )
            with self.assertRaisesRegex(ValueError, "already exists"):
                sources.add(str(src))
            self.assertFalse((self.env.data_dir / "plugins" / pid).exists())


class SpotlightActionGateTest(unittest.TestCase):

    def test_action_rows_and_compositor_gate(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            roots = {
                "configroot": base / "config",
                "firstparty": base / "shell",
                "thirdparty": base / "data",
            }
            for value in roots.values():
                value.mkdir(parents=True)
            compositor_manifest = (
                "schemaVersion = 1\n"
                'id = "probe.compositor"\n'
                'kinds = ["service"]\n'
                'label = "Probe Compositor"\n'
                'category = "compositor"\n'
                "order = 500\n"
                "[entryPoints]\n"
                'service = "Driver.qml"\n'
                + _action_body("probe.compositor", "status")
                + "[compositor]\n"
                "[[compositor.session]]\n"
                'env = ["NYXURI_PROBE_COMPOSITOR"]\n'
                "priority = 100\n"
            )
            _write_plugin(
                roots["thirdparty"],
                "probe.compositor",
                compositor_manifest,
                files={"Driver.qml": _ipc_handler("probe.compositor", ["status"])},
            )
            result = _run_scan(roots)
            record = result["records"]["probe.compositor"]
            self.assertEqual(record["category"], "compositor")
            self.assertEqual(record["domain"], "probe.compositor")
            row = dict(record["actions"][0])
            row.update({
                "pluginId": record["id"],
                "pluginCategory": record["category"],
                "pluginDomain": record["domain"],
            })
            self.assertEqual(row["pluginId"], "probe.compositor")
            self.assertEqual(row["pluginCategory"], "compositor")
            self.assertEqual(row["pluginDomain"], "probe.compositor")
            self.assertEqual(row["target"], "probe.compositor")

            blocked = _node(
                "gate",
                {"entry": row, "enabled": {"probe.compositor": True}, "sessionCompositor": "niri"},
            )
            self.assertEqual(blocked, {"allowed": False, "reason": "compositor-mismatch"})
            allowed = _node(
                "gate",
                {
                    "entry": row,
                    "enabled": {"probe.compositor": True},
                    "sessionCompositor": "probe.compositor",
                },
            )
            self.assertEqual(allowed, {"allowed": True, "reason": ""})
            disabled = _node(
                "gate",
                {
                    "entry": row,
                    "enabled": {"probe.compositor": False},
                    "sessionCompositor": "probe.compositor",
                },
            )
            self.assertEqual(disabled, {"allowed": False, "reason": "plugin-disabled"})

            first_party = {
                "id": "shell.niri",
                "domain": "niri",
                "category": "compositor",
                "actions": [
                    {
                        "id": "nyxuri:niri:refresh",
                        "target": "niri",
                        "method": "refresh",
                        "confirmation": "none",
                        "availability": "always",
                    }
                ],
            }
            first_row = dict(first_party["actions"][0])
            first_row.update({
                "pluginId": first_party["id"],
                "pluginCategory": first_party["category"],
                "pluginDomain": first_party["domain"],
            })
            self.assertEqual(first_row["pluginCategory"], "compositor")
            self.assertEqual(first_row["pluginDomain"], "niri")
            self.assertTrue(_node(
                "gate",
                {"entry": first_row, "enabled": {"shell.niri": True}, "sessionCompositor": "niri"},
            )["allowed"])
            self.assertFalse(_node(
                "gate",
                {"entry": first_row, "enabled": {"shell.niri": True}, "sessionCompositor": "umbriel"},
            )["allowed"])

            mismatched_confirmation = dict(first_row)
            mismatched_confirmation["target"] = "niri"
            mismatched_confirmation["confirmation"] = "power-menu"
            self.assertEqual(
                _node("gate", {"entry": mismatched_confirmation, "sessionCompositor": "niri"})["reason"],
                "confirmation-target",
            )
            power = dict(mismatched_confirmation)
            power["target"] = "power-menu"
            self.assertTrue(_node(
                "gate", {"entry": power, "sessionCompositor": "niri"}
            )["allowed"])

    def test_registry_and_spotlight_wire_the_gate(self):
        registry = (SHELL_DIR / "services" / "PluginRegistry.qml").read_text(encoding="utf-8")
        spotlight = (SHELL_DIR / "services" / "shell" / "SpotlightCatalog.qml").read_text(encoding="utf-8")
        self.assertIn('pluginCategory: record.category || ""', registry)
        self.assertIn("pluginDomain: record.domain", registry)
        self.assertIn("for (let s = 0; s < record.actions.length; s++)", registry)
        self.assertIn("SpotlightPolicy.entryGate(entry", spotlight)
        self.assertIn("sessionCompositor: CompositorDriver.sessionCompositor", spotlight)
        self.assertNotIn("dockPreviewsAvailable", spotlight)
        self.assertNotIn("dock-previews", spotlight)


if __name__ == "__main__":
    unittest.main()
