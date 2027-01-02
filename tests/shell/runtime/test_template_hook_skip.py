import json
import os
import shlex
import shutil
import signal
import subprocess
import tempfile
import time
import unittest
from contextlib import contextmanager
from pathlib import Path

from nyxuri.host.shell_paths import resolve_qs_bin
from tests.utils import SHELL_DIR

TEMPLATE_SERVICE = SHELL_DIR / "services/theme/TemplateService.qml"

TOKENS = [
    "background", "error", "error_container", "inverse_on_surface", "inverse_primary",
    "inverse_surface", "on_background", "on_error", "on_error_container", "on_primary",
    "on_primary_container", "on_primary_fixed", "on_primary_fixed_variant", "on_secondary",
    "on_secondary_container", "on_secondary_fixed", "on_secondary_fixed_variant",
    "on_surface", "on_surface_variant", "on_tertiary", "on_tertiary_container",
    "on_tertiary_fixed", "on_tertiary_fixed_variant", "outline", "outline_variant",
    "primary", "primary_container", "primary_fixed", "primary_fixed_dim", "scrim",
    "secondary", "secondary_container", "secondary_fixed", "secondary_fixed_dim",
    "shadow", "source_color", "surface", "surface_bright", "surface_container",
    "surface_container_high", "surface_container_highest", "surface_container_low",
    "surface_container_lowest", "surface_dim", "surface_tint", "surface_variant",
    "tertiary", "tertiary_container", "tertiary_fixed", "tertiary_fixed_dim",
]

DARK = {name: "#%06x" % (0x010000 + index * 0x0301) for index, name in enumerate(TOKENS)}
LIGHT = {name: "#%06x" % (0x800000 + index * 0x0301) for index, name in enumerate(TOKENS)}


def base_palette():
    return {
        "schemaVersion": 1,
        "mode": "dark",
        "scheme": "scheme-content",
        "source_color": DARK["primary"],
        "dark": dict(DARK),
        "light": dict(LIGHT),
    }


def template_input(token):
    return f"{token} = {{{{colors.{token}.default.hex}}}}\n"


def rendered(token, palette=None):
    return f"{token} = {(palette or DARK)[token]}\n"


def palette_with_token(token, value):
    data = base_palette()
    data["dark"][token] = value
    data["light"][token] = value
    return data


def _write(path, text, mode=None):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")
    if mode is not None:
        path.chmod(mode)


def _lines(*lines):
    return "\n".join(lines) + "\n"


class TemplateServiceHarness:
    def __init__(self, root, specs, enabled=(), palette=None):
        self.root = root
        self.home = root / "home"
        self.config = self.home / ".config"
        self.generated = self.config / "nyxuri/profiles/default/generated"
        self.target = self.generated / "nyxuri"
        self.shell = root / "shell"
        self.services = self.shell / "services"
        self.commons = self.shell / "commons"
        self.runtime = root / "run"
        self.log_path = root / "qs.log"
        self.hook_log = root / "hook.log"
        self.mirror_path = self.config / "noctalia/palettes/nyxuri.json"
        self.palette = palette or base_palette()
        self.specs = specs
        self.enabled = list(enabled)
        self.proc = None
        self._log_file = None
        self._build()

    def _build(self):
        self.target.mkdir(parents=True)
        (self.config / "noctalia/palettes").mkdir(parents=True)
        (self.config / "matugen").mkdir(parents=True)
        (self.config / "matugen/config.toml").write_text("", encoding="utf-8")
        self.runtime.mkdir(mode=0o700)
        (self.target / "palette-modes.json").write_text(json.dumps(self.palette), encoding="utf-8")
        self.services.mkdir(parents=True, exist_ok=True)
        self.commons.mkdir(parents=True, exist_ok=True)
        (self.services / "theme").mkdir(parents=True, exist_ok=True)
        (self.services / "shell").mkdir(parents=True, exist_ok=True)
        shutil.copy2(TEMPLATE_SERVICE, self.services / "theme" / "TemplateService.qml")
        shutil.copy2(SHELL_DIR / "services" / "theme" / "TemplateServiceLogic.js", self.services / "theme" / "TemplateServiceLogic.js")
        shutil.copy2(SHELL_DIR / "services" / "CommandRunner.qml", self.services / "CommandRunner.qml")
        (self.commons / "lib").mkdir(parents=True, exist_ok=True)
        for name in ("ThemeColor.js", "ThemePalette.js", "TemplateExpr.js"):
            shutil.copy2(SHELL_DIR / "commons" / "lib" / name, self.commons / "lib" / name)
        _write(self.commons / "HarnessAnchor.qml", "pragma Singleton\nimport QtQuick\nimport Quickshell\nSingleton {}\n")
        i18n = self.commons / "i18n"
        _write(i18n / "qmldir", "module qs.commons.i18n\nsingleton I18n 1.0 I18n.qml\n")
        _write(i18n / "I18n.qml", "pragma Singleton\nimport QtQuick\nQtObject { function tr(s) { return s; } }\n")
        _write(self.services / "Paths.qml", _lines(
            "pragma Singleton",
            "import QtQuick",
            "import Quickshell",
            "Singleton {",
            "    id: root",
            '    readonly property string homeDir: Quickshell.env("HOME")',
            '    readonly property string xdgConfigHome: Quickshell.env("XDG_CONFIG_HOME")',
            '    readonly property string xdgCacheHome: Quickshell.env("XDG_CACHE_HOME")',
            '    readonly property string scriptsDir: Quickshell.shellDir + "/scripts"',
            '    readonly property string userMatugenDir: root.xdgConfigHome + "/matugen"',
            '    readonly property string generatedHome: Quickshell.env("NYXURI_SHELL_GENERATED_HOME")',
            '    function scriptPath(group, name) { return root.scriptsDir + "/" + group + "/" + name; }',
            "}",
        ))
        _write(self.services / "LogService.qml", _lines(
            "pragma Singleton",
            "import QtQuick",
            "import Quickshell",
            "Singleton {",
            "    id: root",
            "    property var entries: []",
            '    function info(scope, message) { root.entries.push(scope + ":" + message); }',
            '    function warn(scope, message) { root.entries.push(scope + ":" + message); }',
            '    function error(scope, message) { root.entries.push(scope + ":" + message); }',
            "}",
        ))
        _write(self.services / "CompositorDriver.qml", _lines(
            "pragma Singleton",
            "import QtQuick",
            "import Quickshell",
            'Singleton { readonly property string sessionCompositor: "" }',
        ))
        _write(self.services / "shell" / "FileActionService.qml", _lines(
            "pragma Singleton",
            "import QtQuick",
            "import Quickshell",
            "Singleton { function run(name, path) { return false; } }",
        ))
        _write(self.services / "theme" / "ColorExtractionService.qml", _lines(
            "pragma Singleton",
            "import QtQuick",
            "import Quickshell",
            "Singleton {",
            "    id: root",
            "    property int regenerations: 0",
            "    function regenerateFromCurrentWallpaper() { root.regenerations += 1; }",
            "}",
        ))
        enabled_map = {template_id: True for template_id in self.enabled}
        _write(self.services / "PersonalizationConfig.qml", _lines(
            "pragma Singleton",
            "import QtQuick",
            "import Quickshell",
            "Singleton {",
            "    id: root",
            '    property string themeMode: "dark"',
            f"    property var matugenTemplates: ({json.dumps(enabled_map)})",
            "    property bool ready: true",
            "    signal settingsLoaded()",
            "    function isMatugenTemplateEnabled(id) { return root.matugenTemplates[id] === true; }",
            "    function setMatugenTemplateEnabled(id, enabled) {",
            "        if (root.isMatugenTemplateEnabled(id) === enabled)",
            "            return false;",
            "        const next = Object.assign({}, root.matugenTemplates);",
            "        next[id] = enabled;",
            "        root.matugenTemplates = next;",
            "        return true;",
            "    }",
            "    function discoverMatugenTemplates(templates) {}",
            "    function removeMatugenTemplate(id) {}",
            "}",
        ))
        templates = []
        for spec in self.specs:
            template_id = spec["id"]
            input_path = self.shell / "templates" / (template_id + ".conf")
            output_path = self.config / "app" / (template_id + ".conf")
            _write(input_path, spec["input"])
            if "initial_output" in spec:
                _write(output_path, spec["initial_output"])
            hook = ""
            if spec.get("hook", True):
                hook = f"printf '%s\\n' {shlex.quote(template_id)} >> {shlex.quote(str(self.hook_log))}"
                if spec.get("hook_exit"):
                    hook += f"; exit {int(spec['hook_exit'])}"
            templates.append({
                "id": template_id,
                "origin": "builtin",
                "valid": True,
                "inputPath": str(input_path),
                "outputPath": str(output_path),
                "postHook": hook,
                "hasPostHook": bool(hook),
                "compositor": "",
                "title": template_id,
                "category": "misc",
                "group": "",
                "error": "",
            })
        script = self.shell / "scripts/theme/manage-matugen-templates.sh"
        listing = json.dumps({"schemaVersion": 1, "templates": templates, "errors": []})
        _write(script, "#!/usr/bin/env bash\ncat <<'JSON'\n" + listing + "\nJSON\n", 0o755)
        ids = json.dumps([spec["id"] for spec in self.specs])
        palette_json = json.dumps(json.dumps(self.palette))
        _write(self.shell / "shell.qml", _lines(
            "import QtQuick",
            "import Quickshell",
            "import Quickshell.Io",
            "import qs.services",
            "import qs.services.shell",
            "import qs.services.theme",
            "",
            "ShellRoot {",
            f"    readonly property string initialPaletteJson: {palette_json}",
            "    IpcHandler {",
            '        target: "tpl"',
            "        function state(): string {",
            "            return JSON.stringify({",
            "                ready: TemplateService.ready,",
            "                templates: TemplateService.templates.length,",
            "                queue: TemplateService.renderQueue.length,",
            "                forced: TemplateService.forcedHookIds,",
            "                rendering: TemplateService.renderingId,",
            "                renderingOutput: TemplateService.renderingOutput,",
            "                hook: TemplateService.hookRunning,",
            "                errors: TemplateService.renderErrors,",
            "                tokens: Object.keys(TemplateService.tokenColors).length,",
            "                activeMode: TemplateService.activeMode,",
            "                paletteError: TemplateService.paletteError,",
            "                mirrorError: TemplateService.mirrorError,",
            "                logs: LogService.entries,",
            "                regenerations: ColorExtractionService.regenerations",
            "            });",
            "        }",
            f'        function enableTemplates(): string {{ TemplateService.setTemplateEnabled({ids}, true); return "OK"; }}',
            f'        function retryTemplates(): string {{ TemplateService.retryTemplate({ids}); return "OK"; }}',
            '        function retryOne(id: string): string { TemplateService.retryTemplate([id]); return "OK"; }',
            '        function rerender(): string { TemplateService.renderAll(); return "OK"; }',
            '        function applySame(): string { TemplateService.applyPaletteModes(JSON.parse(initialPaletteJson)); return "OK"; }',
            "    }",
            "}",
        ))
        self.env = {
            **os.environ,
            "HOME": str(self.home),
            "XDG_CONFIG_HOME": str(self.config),
            "XDG_CACHE_HOME": str(self.home / ".cache"),
            "XDG_DATA_HOME": str(self.home / ".local/share"),
            "XDG_STATE_HOME": str(self.home / ".local/state"),
            "XDG_RUNTIME_DIR": str(self.runtime),
            "NYXURI_SHELL_GENERATED_HOME": str(self.generated),
            "QML_IMPORT_PATH": str(self.root / "no-such-import"),
            "QML2_IMPORT_PATH": str(self.root / "no-such-import"),
            "QT_QPA_PLATFORM": "offscreen",
            "LC_ALL": "C.UTF-8",
        }

    def start(self):
        qs_bin = resolve_qs_bin()
        if not qs_bin:
            raise RuntimeError("qs-rs / quickshell binary not available")
        self.qs_bin = qs_bin
        self._log_file = open(self.log_path, "w+", encoding="utf-8")
        self.proc = subprocess.Popen(
            [self.qs_bin, "-p", str(self.shell), "--no-duplicate"],
            env=self.env,
            stdout=self._log_file,
            stderr=subprocess.STDOUT,
            start_new_session=True,
        )
        deadline = time.monotonic() + 20
        while time.monotonic() < deadline:
            if self.proc.poll() is not None:
                raise AssertionError("quickshell harness exited:\n" + self.qslog())
            try:
                state = self.state()
            except (RuntimeError, subprocess.TimeoutExpired, json.JSONDecodeError):
                state = None
            if state and state["ready"] and state["tokens"] > 0:
                return self
            time.sleep(0.05)
        raise AssertionError("quickshell harness never became ready:\n" + self.qslog())

    def stop(self):
        if self.proc is None:
            return
        try:
            os.killpg(self.proc.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        if self.proc.poll() is None:
            try:
                self.proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                os.killpg(self.proc.pid, signal.SIGKILL)
                self.proc.wait(timeout=5)
        self.proc = None
        if getattr(self, "_log_file", None) is not None:
            self._log_file.close()
            self._log_file = None

    def call(self, method, *args):
        return subprocess.run(
            [getattr(self, "qs_bin", None) or resolve_qs_bin() or "qs", "-p", str(self.shell), "ipc", "call", "tpl", method, *args],
            env=self.env,
            capture_output=True,
            text=True,
            timeout=10,
        )

    def state(self):
        result = self.call("state")
        if result.returncode != 0 or not result.stdout.strip().startswith("{"):
            raise RuntimeError("state unavailable: " + result.stderr + result.stdout)
        return json.loads(result.stdout)

    def qslog(self):
        try:
            return self.log_path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            return ""

    def wait_until(self, predicate, description, timeout=20):
        deadline = time.monotonic() + timeout
        last = None
        while time.monotonic() < deadline:
            if self.proc is not None and self.proc.poll() is not None:
                raise AssertionError("quickshell harness exited while waiting for " + description + ":\n" + self.qslog())
            try:
                last = self.state()
                if predicate(last):
                    return last
            except (RuntimeError, subprocess.TimeoutExpired, json.JSONDecodeError):
                pass
            time.sleep(0.05)
        raise AssertionError("timed out waiting for " + description + "; state=" + json.dumps(last) + "\n" + self.qslog())

    def wait_idle(self, timeout=20):
        return self.wait_until(
            lambda state: state["rendering"] == "" and state["queue"] == 0 and not state["hook"],
            "render queue idle",
            timeout,
        )

    def wait_log_count(self, fragment, count, timeout=20):
        def ready(state):
            return sum(1 for entry in template_logs(state) if fragment in entry) >= count
        return self.wait_until(ready, f"{count} log entries containing {fragment}", timeout)

    def hook_lines(self):
        if not self.hook_log.exists():
            return []
        return self.hook_log.read_text(encoding="utf-8").splitlines()

    def write_palette(self, palette):
        replacement = self.target / "palette-modes.new"
        replacement.write_text(json.dumps(palette), encoding="utf-8")
        replacement.replace(self.target / "palette-modes.json")

    def write_input(self, template_id, text):
        _write(self.shell / "templates" / (template_id + ".conf"), text)

    def output_text(self, template_id):
        return (self.config / "app" / (template_id + ".conf")).read_text(encoding="utf-8")


def template_logs(state):
    return [entry.split(":", 1)[1] for entry in state["logs"] if entry.startswith("template:")]


@contextmanager
def running_harness(specs, enabled=(), palette=None):
    with tempfile.TemporaryDirectory() as tmp:
        harness = TemplateServiceHarness(Path(tmp), specs, enabled=enabled, palette=palette)
        try:
            harness.start()
            yield harness
        finally:
            harness.stop()


@unittest.skipUnless(resolve_qs_bin(), "qs-rs / quickshell not available")
class TemplateHookSkipRuntime(unittest.TestCase):
    def test_explicit_enable_and_retry_force_hooks_when_output_unchanged(self):
        specs = [
            {"id": "tpl_a", "input": template_input("primary"), "initial_output": rendered("primary")},
            {"id": "tpl_b", "input": template_input("surface"), "initial_output": rendered("surface")},
        ]
        with running_harness(specs) as harness:
            self.assertEqual(harness.hook_lines(), [])
            self.assertEqual(harness.call("enableTemplates").returncode, 0)
            state = harness.wait_until(lambda s: len(harness.hook_lines()) == 2 and s["rendering"] == "" and s["queue"] == 0, "enable hooks")
            self.assertEqual(harness.hook_lines(), ["tpl_a", "tpl_b"])
            self.assertEqual(state["errors"], {})
            self.assertFalse(state["hook"])
            logs = template_logs(state)
            self.assertTrue(any("rendered tpl_a" in line for line in logs))
            self.assertTrue(any("hook: " in line for line in logs))
            self.assertFalse(any("unchanged" in line for line in logs))

            self.assertEqual(harness.call("retryTemplates").returncode, 0)
            state = harness.wait_until(lambda s: len(harness.hook_lines()) == 4 and s["rendering"] == "" and s["queue"] == 0, "retry hooks")
            self.assertEqual(harness.hook_lines(), ["tpl_a", "tpl_b", "tpl_a", "tpl_b"])
            self.assertEqual(state["errors"], {})
            self.assertFalse(state["hook"])

    def test_render_all_and_palette_reload_skip_unchanged_hooks(self):
        specs = [
            {"id": "tpl_a", "input": template_input("primary"), "initial_output": rendered("primary")},
            {"id": "tpl_b", "input": template_input("surface"), "initial_output": rendered("surface")},
        ]
        with running_harness(specs, enabled=("tpl_a", "tpl_b")) as harness:
            state = harness.wait_until(
                lambda s: s["rendering"] == "" and s["queue"] == 0
                and any("unchanged tpl_a" in line for line in template_logs(s))
                and any("unchanged tpl_b" in line for line in template_logs(s)),
                "startup renderAll skips hooks",
            )
            self.assertEqual(harness.hook_lines(), [])
            self.assertEqual(state["errors"], {})
            self.assertTrue(harness.mirror_path.is_file())
            self.assertEqual(state["activeMode"], "dark")
            boot_render_all = sum(1 for line in template_logs(state) if "renderAll: 2 templates" in line)
            boot_unchanged = sum(1 for line in template_logs(state) if "unchanged tpl_" in line)

            self.assertEqual(harness.call("rerender").returncode, 0)
            state = harness.wait_until(
                lambda s: sum(1 for line in template_logs(s) if "renderAll: 2 templates" in line) > boot_render_all
                and s["rendering"] == "" and s["queue"] == 0,
                "unchanged renderAll",
            )
            self.assertEqual(harness.hook_lines(), [])
            self.assertGreater(sum(1 for line in template_logs(state) if "unchanged tpl_" in line), boot_unchanged)

            harness.write_input("tpl_a", template_input("primary") + "changed = yes\n")
            self.assertEqual(harness.call("rerender").returncode, 0)
            state = harness.wait_until(lambda s: harness.hook_lines() == ["tpl_a"] and s["rendering"] == "" and s["queue"] == 0, "changed template hook")
            self.assertEqual(harness.hook_lines(), ["tpl_a"])
            self.assertEqual(state["errors"], {})
            self.assertEqual(harness.output_text("tpl_a"), rendered("primary") + "changed = yes\n")
            self.assertEqual(harness.output_text("tpl_b"), rendered("surface"))
            logs = template_logs(state)
            self.assertTrue(any("rendered tpl_a" in line for line in logs))
            self.assertTrue(any("unchanged tpl_b" in line for line in logs))

            render_all_count = sum(1 for line in logs if "renderAll: 2 templates" in line)
            unchanged_count = sum(1 for line in logs if "unchanged tpl_" in line)
            self.assertEqual(harness.call("applySame").returncode, 0)
            time.sleep(0.2)
            state = harness.wait_idle()
            self.assertEqual(sum(1 for line in template_logs(state) if "renderAll: 2 templates" in line), render_all_count)
            self.assertEqual(sum(1 for line in template_logs(state) if "unchanged tpl_" in line), unchanged_count)
            self.assertEqual(harness.hook_lines(), ["tpl_a"])

            harness.write_palette(palette_with_token("error", "#123456"))
            state = harness.wait_until(
                lambda s: sum(1 for line in template_logs(s) if "renderAll: 2 templates" in line) > render_all_count
                and s["rendering"] == "" and s["queue"] == 0,
                "palette reload with unused token change",
            )
            self.assertEqual(harness.hook_lines(), ["tpl_a"])
            render_all_count = sum(1 for line in template_logs(state) if "renderAll: 2 templates" in line)

            changed_palette = palette_with_token("primary", "#112233")
            harness.write_palette(changed_palette)
            state = harness.wait_until(
                lambda s: harness.hook_lines() == ["tpl_a", "tpl_a"] and s["rendering"] == "" and s["queue"] == 0,
                "palette reload changing rendered output",
            )
            self.assertEqual(harness.hook_lines(), ["tpl_a", "tpl_a"])
            self.assertEqual(state["errors"], {})
            self.assertEqual(harness.output_text("tpl_a"), rendered("primary", {"primary": "#112233"}) + "changed = yes\n")
            self.assertEqual(harness.output_text("tpl_b"), rendered("surface"))
            self.assertGreater(sum(1 for line in template_logs(state) if "renderAll: 2 templates" in line), render_all_count)

    def test_hook_failure_is_recorded_and_preserved_across_unchanged_rerender(self):
        specs = [
            {"id": "tpl_a", "input": template_input("primary"), "initial_output": "stale\n", "hook_exit": 7},
            {"id": "tpl_b", "input": template_input("surface"), "initial_output": "stale\n"},
        ]
        with running_harness(specs, enabled=("tpl_a", "tpl_b")) as harness:
            state = harness.wait_until(
                lambda s: "tpl_a" in s["errors"] and s["rendering"] == "" and s["queue"] == 0 and not s["hook"],
                "hook failure recorded",
            )
            self.assertIn("Hook failed with exit code 7", state["errors"]["tpl_a"])
            self.assertNotIn("tpl_b", state["errors"])
            self.assertEqual(harness.hook_lines(), ["tpl_a", "tpl_b"])
            self.assertEqual(harness.output_text("tpl_a"), rendered("primary"))
            self.assertEqual(harness.output_text("tpl_b"), rendered("surface"))

            self.assertEqual(harness.call("rerender").returncode, 0)
            state = harness.wait_until(
                lambda s: any("unchanged tpl_a" in line for line in template_logs(s))
                and any("unchanged tpl_b" in line for line in template_logs(s))
                and s["rendering"] == "" and s["queue"] == 0,
                "unchanged rerender after hook failure",
            )
            self.assertEqual(harness.hook_lines(), ["tpl_a", "tpl_b"])
            self.assertIn("tpl_a", state["errors"])
            self.assertIn("Hook failed with exit code 7", state["errors"]["tpl_a"])
            self.assertFalse(state["hook"])

            self.assertEqual(harness.call("retryOne", "tpl_a").returncode, 0)
            state = harness.wait_until(
                lambda s: len(harness.hook_lines()) == 3 and s["rendering"] == "" and s["queue"] == 0,
                "explicit retry after hook failure",
            )
            self.assertEqual(harness.hook_lines(), ["tpl_a", "tpl_b", "tpl_a"])
            self.assertIn("Hook failed with exit code 7", state["errors"]["tpl_a"])
            self.assertFalse(state["hook"])


class TemplateHookSkipContract(unittest.TestCase):
    def setUp(self):
        self.source = TEMPLATE_SERVICE.read_text(encoding="utf-8")

    def _block(self, start, end):
        begin = self.source.index(start)
        finish = self.source.index(end, begin)
        return self.source[begin:finish]

    def test_render_all_is_non_forced_and_render_template_marks_forced(self):
        render_all = self._block("function renderAll()", "function renderTemplate(id)")
        self.assertIn("root.forcedHookIds = root.forcedHookIds.filter(id => root.renderQueue.indexOf(id) !== -1);", render_all)
        self.assertIn("root.renderNext();", render_all)
        self.assertNotIn("forcedHookIds.push", render_all)
        render_template = self._block("function renderTemplate(id)", "property var renderQueue:")
        self.assertIn("root.forcedHookIds.indexOf(id) === -1", render_template)
        self.assertIn("root.forcedHookIds.push(id);", render_template)
        self.assertIn("if (!root.ready || Object.keys(root.tokenColors).length === 0)", render_template)
        self.assertIn("root.renderQueue.push(id);", render_template)
        retry = self._block("function retryTemplate(idOrIds)", "function displayEntries()")
        self.assertIn("root.forcedHookIds.push(id);", retry)
        self.assertIn("ColorExtractionService.regenerateFromCurrentWallpaper();", retry)
        self.assertIn("root.renderTemplate(id);", retry)
        self.assertIn("PersonalizationConfig.isMatugenTemplateEnabled(id)", retry)

    def test_write_output_skips_hook_for_unchanged_output_unless_forced(self):
        write_output = self._block("function writeOutput()", "function renderUnchanged()")
        unchanged = write_output[write_output.index("if (root.outputContent === root.pendingRendered)"):]
        self.assertIn("if (root.renderingForceHook) {", unchanged)
        forced_at = unchanged.index("if (root.renderingForceHook) {")
        render_saved_at = unchanged.index("root.renderSaved();", forced_at)
        render_unchanged_at = unchanged.index("root.renderUnchanged();", render_saved_at)
        set_text_at = unchanged.index("templateOutput.setText(root.pendingRendered);", render_unchanged_at)
        self.assertLess(forced_at, render_saved_at)
        self.assertLess(render_saved_at, render_unchanged_at)
        self.assertLess(render_unchanged_at, set_text_at)
        self.assertIn("root.watchStep(\"Output write\");", unchanged[render_unchanged_at:set_text_at + 60])

        render_unchanged = self._block("function renderUnchanged()", "function renderSaved()")
        self.assertIn("root.renderDone();", render_unchanged)
        self.assertNotIn("renderSaved", render_unchanged)
        self.assertNotIn("hookProcess", render_unchanged)
        self.assertNotIn("watchStep", render_unchanged)
        self.assertNotIn("stepWatchdog", render_unchanged)

        render_saved = self._block("function renderSaved()", "function finishHook(")
        self.assertIn("const hook = root.renderingHook;", render_saved)
        self.assertIn("if (hook === \"\")", render_saved)
        self.assertIn("hookProcessComponent.createObject(root);", render_saved)
        self.assertIn("root.watchStep(\"Hook\");", render_saved)
        self.assertIn("process.running = true;", render_saved)

    def test_render_done_resets_force_and_queue_uses_per_render_force_flag(self):
        render_next = self._block("function renderNext()", "FileView {")
        self.assertIn("const forceHook = root.forcedHookIds.indexOf(id) !== -1;", render_next)
        self.assertIn("root.forcedHookIds = root.forcedHookIds.filter(item => item !== id);", render_next)
        self.assertIn("root.renderingForceHook = forceHook;", render_next)
        self.assertLess(render_next.index("root.renderingForceHook = forceHook;"), render_next.index("root.renderingId = id;"))
        render_done = self._block("function renderDone()", "Connections {")
        self.assertIn("stepWatchdog.stop();", render_done)
        self.assertIn("root.renderingForceHook = false;", render_done)
        self.assertIn("Qt.callLater(root.renderNext);", render_done)
        self.assertIn("root.renderingId = \"\";", render_done)

    def test_palette_modes_unchanged_skips_render_all_and_redundant_mirror_write(self):
        apply_modes = self._block("function applyPaletteModes(data)", "// Managed artifact:")
        self.assertIn("const signature = JSON.stringify(dark) + \"\\n\" + JSON.stringify(light) + \"\\n\" + optsKey;", apply_modes)
        self.assertIn("const unchanged = Object.keys(root.tokenColors).length > 0 && signature === root._paletteSignature;", apply_modes)
        self.assertIn("root._paletteSignature = signature;", apply_modes)
        changed_at = apply_modes.index("if (!unchanged) {")
        retry_at = apply_modes.index("if (!root._mirrorReady || root._mirrorText === \"\")", changed_at)
        changed = apply_modes[changed_at:retry_at]
        unchanged = apply_modes[retry_at:]
        self.assertIn("root.tokenColors = colors;", changed)
        self.assertIn("root.writeMirror(dark, light);", changed)
        self.assertIn("root.renderAll();", changed)
        self.assertNotIn("renderAll", unchanged)
        self.assertIn("root.writeMirror(dark, light);", unchanged)
        write_mirror = self._block("function writeMirror(", "function templateById(")
        self.assertIn("const text = JSON.stringify(body, null, 2) + \"\\n\";", write_mirror)
        self.assertIn("if (root._mirrorReady && text === root._mirrorText)", write_mirror)
        self.assertIn("root._mirrorText = text;", write_mirror)
        self.assertIn("mirrorFile.setText(text);", write_mirror)
        mirror_file = self._block("id: mirrorFile", "function applyPaletteModes(data)")
        self.assertIn("onLoaded: root._mirrorReady = true", mirror_file)
        self.assertIn("onLoadFailed: root._mirrorReady = false", mirror_file)
        self.assertIn("root._mirrorReady = true;", mirror_file)
        self.assertIn("root._mirrorReady = false;", mirror_file)

    def test_theme_service_boots_template_service_post_first_frame(self):
        theme_service = (SHELL_DIR / "services/ThemeService.qml").read_text(encoding="utf-8")
        self.assertIn('ShellStartupService.scheduleBackground("template-service-boot"', theme_service)
        self.assertIn("TemplateService.ready", theme_service)


if __name__ == "__main__":
    unittest.main()
