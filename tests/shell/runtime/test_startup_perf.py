import json
import re
import shutil
import subprocess
import unittest
from unittest.mock import patch

from tests.utils import REPO_ROOT, TempEnv

ROOT = REPO_ROOT
APPLICATION = (ROOT / "shell/services/ApplicationService.qml").read_text(encoding="utf-8")
IDENTITY = (ROOT / "shell/services/SystemIdentityService.qml").read_text(encoding="utf-8")
STARTUP = (ROOT / "shell/services/ShellStartupService.qml").read_text(encoding="utf-8")
STYLED = (ROOT / "shell/plugins/bar/components/StyledImage.qml").read_text(encoding="utf-8")
BAR_MEDIA_POPUP = (ROOT / "shell/plugins/bar/widgets/BarMediaPopup.qml").read_text(encoding="utf-8")


def block(text, start):
    opening = text.index("{", start)
    depth = 0
    for end in range(opening, len(text)):
        if text[end] == "{":
            depth += 1
        elif text[end] == "}":
            depth -= 1
            if depth == 0:
                return text[opening:end + 1]
    raise ValueError("unclosed JavaScript block")


def function(text, name):
    start = text.index("function " + name + "(")
    signature = text[start:text.index("{", start)]
    return re.sub(r"\):\s*(?:bool|void)\s*$", ") ", signature) + block(text, start)


class StartupPerfStaticContracts(unittest.TestCase):
    def test_application_scope_probe_is_on_demand(self):
        source = APPLICATION
        completed = block(source, source.index("Component.onCompleted:"))
        self.assertIn("root.refresh();", completed)
        self.assertNotIn("probeScope", completed)
        self.assertEqual(source.count("Component.onCompleted"), 1)
        launch = function(source, "launchCommand")
        self.assertIn('if (root._scopeSupport === "unknown")', launch)
        self.assertIn("root.probeScope();", launch)
        self.assertIn('["env", "-C", String(workingDirectory), "--"].concat(argv)', launch)
        self.assertIn('["systemd-run", "--user", "--scope", "--collect", "--quiet", "--slice=app.slice", "--expand-environment=no"]', launch)
        probe = function(source, "probeScope")
        self.assertIn("if (root._scopeSupport !== \"unknown\" || scopeProbe.running)", probe)
        self.assertIn("scopeProbe.running = true;", probe)
        self.assertIn("scopeProbeTimeout.restart();", probe)
        self.assertIn('root._scopeSupport = exitCode === 0 ? "available" : "unavailable";', source)
        self.assertIn('root._scopeSupport = "unavailable";', source)
        self.assertIn('command: ["systemd-run", "--user", "--scope", "--collect", "--quiet", "--", "true"]', source)

    def test_identity_initialization_joins_startup_queue_after_first_frame(self):
        source = IDENTITY
        handler = re.search(r"Component\.onCompleted:\s*(.+)", source).group(1).strip()
        self.assertEqual(handler, 'ShellStartupService.scheduleBackground("system-identity", () => root.initialize())')
        self.assertNotIn("Component.onCompleted: root.initialize()", source)
        self.assertEqual(source.count("Component.onCompleted"), 1)
        initialize = function(source, "initialize")
        self.assertIn("if (root._initializationStarted)", initialize)
        self.assertIn("_initializationStarted = true", initialize)
        self.assertIn('identityProcess.command = [root.commandName, "sysmon", "system", "--format", "json"]', initialize)
        self.assertIn("identityProcess.running = true", initialize)
        for token in (
            "function _consumeIdentity() {",
            "root.system = payload.system;",
            "root.ready = true;",
            "root.errorMessage = \"\";",
            'root.errorMessage = I18n.tr("Unable to read system identity");',
            "onExited: (exitCode, exitStatus) => {",
            "if (exitCode === 0)",
            "onRunningChanged: if (!running && !started && !root.ready)",
            'command: ["quickshell", "--version"]',
            "readonly property string uptimeText:",
            "readonly property string uptimeCompactText:",
            "if (identityProcess)",
            "identityProcess.running = false;",
            "if (gpuProcess)",
            "gpuProcess.running = false;",
            "if (versionProcess)",
            "versionProcess.running = false;",
        ):
            self.assertIn(token, source)

    def test_styled_image_bounds_source_size_by_layout_dpr_and_cap(self):
        source = STYLED
        self.assertIn("import QtQuick.Window", source)
        self.assertIn("property int maxSourceDimension: 1024", source)
        self.assertIn("readonly property real _sourceScale: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1", source)
        self.assertIn("sourceSize: Qt.size(Math.max(1, Math.min(root.maxSourceDimension, Math.ceil(width * root._sourceScale))), Math.max(1, Math.min(root.maxSourceDimension, Math.ceil(height * root._sourceScale))))", source)
        self.assertIn("id: root", source)

    def test_bar_media_popup_keeps_existing_decode_bound(self):
        self.assertIn("sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))", BAR_MEDIA_POPUP)


@unittest.skipUnless(shutil.which("node"), "node is needed for isolated JS behavior tests")
class StartupPerfBehaviorTests(unittest.TestCase):
    def run_js(self, script):
        with TempEnv() as env:
            with patch("subprocess.run", wraps=subprocess.run) as runner:
                result = subprocess.run(["node", "-"], input=script, text=True, capture_output=True,
                                        check=False, cwd=env.home, timeout=10)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(runner.call_args.args[0], ["node", "-"])
                self.assertNotIn("shell", runner.call_args.kwargs)
        self.assertEqual(json.loads(result.stdout), {"ok": True}, result.stderr)

    def identity_script(self, steps):
        queue_functions = ["scheduleBackground", "cancelBackground", "_scheduleBackgroundPump",
                           "_runBackgroundTask", "_updateBackgroundMetric", "_logBackgroundTask", "recordRealFirstFrame"]
        identity_functions = ["initialize", "_consumeIdentity", "ensureGpuModel", "ensureRuntimeVersions"]
        handler = re.search(r"Component\.onCompleted:\s*(.+)", IDENTITY).group(1).strip()
        script = """
const assert = require('node:assert/strict');
const output = console.log.bind(console);
const logs = [];
console.log = (...args) => logs.push(args.join(' '));
let now = 1000;
Date.now = () => now;
const turns = [];
const Qt = { callLater: callback => turns.push(callback) };
const I18n = { tr: value => value };
const root = {
    supportedSchemaVersion: 1,
    commandName: 'nyxuri-shell',
    system: {},
    ready: false,
    _initializationStarted: false,
    errorMessage: '',
    _versionProbeStarted: false,
    gpuModelName: '',
    _uptimeConsumers: {}
};
const identityProcess = { started: false, running: false, command: [] };
const gpuProcess = { running: false };
const versionProcess = { running: false };
const identityOutput = { text: '' };
const uptimeFile = { path: '' };
const monotonicTimer = { restartMs() {} };
"""
        for name in identity_functions:
            script += "\n" + function(IDENTITY, name) + "\nroot." + name + " = " + name + ";"
        script += "\n" + """
const ShellStartupService = (() => {
const root = {_backgroundQueue: [], _backgroundTaskStates: {}, backgroundRunning: false,
              backgroundMetrics: [], _backgroundPumpScheduled: false, _destroyed: false,
              _backgroundTaskRunning: false, _realFirstFrameRecorded: false, realFirstFrameTimestampMs: 0,
              initTimestampMs: Date.now(), realFirstFrameSource: ''};
"""
        for name in queue_functions:
            script += "\n" + function(STARTUP, name) + "\nroot." + name + " = " + name + ";"
        script += "\nreturn root;\n})();\n"
        script += "const complete = () => { " + handler + " };\n"
        script += "const drain = () => { while (turns.length) turns.shift()(); };\n"
        script += steps + "\noutput(JSON.stringify({ok: true}));\n"
        return script

    def test_identity_process_starts_only_after_first_frame_and_records_task_metrics(self):
        script = self.identity_script("""
complete();
assert.equal(root._initializationStarted, false);
assert.equal(identityProcess.running, false);
assert.equal(ShellStartupService._backgroundTaskStates['system-identity'], 'queued');
assert.equal(ShellStartupService.backgroundMetrics.length, 1);
assert.equal(ShellStartupService.backgroundMetrics[0].name, 'system-identity');
assert.equal(ShellStartupService.backgroundMetrics[0].status, 'scheduled');
assert.equal(turns.length, 0);
now = 1010;
ShellStartupService.recordRealFirstFrame('window');
assert.equal(turns.length, 1);
assert.equal(identityProcess.running, false);
turns.shift()();
assert.equal(identityProcess.running, true);
assert.deepEqual(identityProcess.command, ['nyxuri-shell', 'sysmon', 'system', '--format', 'json']);
assert.equal(root._initializationStarted, true);
assert.equal(ShellStartupService._backgroundTaskStates['system-identity'], 'completed');
assert.equal(ShellStartupService.backgroundMetrics[0].status, 'completed');
assert.equal(ShellStartupService.backgroundMetrics[0].error, '');
assert.equal(ShellStartupService.backgroundMetrics[0].started_ms, 10);
assert.equal(ShellStartupService.backgroundMetrics[0].finished_ms, 10);
identityProcess.running = false;
root.initialize();
assert.equal(identityProcess.running, false);
assert.deepEqual(identityProcess.command, ['nyxuri-shell', 'sysmon', 'system', '--format', 'json']);
drain();
assert.equal(ShellStartupService.backgroundRunning, false);
""")
        self.run_js(script)

    def test_identity_consumption_preserves_success_and_error_paths(self):
        script = self.identity_script("""
identityOutput.text = JSON.stringify({ schemaVersion: 1, system: { systemUser: 'alice', hostName: 'box', osName: 'Arch Linux', kernel: '6.12', wmName: 'niri', shellName: 'bash', architecture: 'x86_64' } });
root._consumeIdentity();
assert.equal(root.ready, true);
assert.equal(root.errorMessage, '');
assert.equal(root.system.systemUser, 'alice');
assert.equal(root.system.hostName, 'box');
assert.equal(root.system.osName, 'Arch Linux');
identityOutput.text = '{"schemaVersion": 2, "system": {}}';
root.ready = false;
root.errorMessage = '';
root._consumeIdentity();
assert.equal(root.ready, false);
assert.equal(root.errorMessage, 'Unable to read system identity');
identityOutput.text = 'not-json';
root._consumeIdentity();
assert.equal(root.ready, false);
assert.equal(root.errorMessage, 'Unable to read system identity');
identityOutput.text = JSON.stringify({ schemaVersion: 1, system: { systemUser: 'bob', hostName: 'box2' } });
root._consumeIdentity();
assert.equal(root.ready, true);
assert.equal(root.errorMessage, '');
assert.equal(root.system.systemUser, 'bob');
root.ensureGpuModel();
assert.equal(gpuProcess.running, true);
root.ensureRuntimeVersions();
assert.equal(versionProcess.running, true);
""")
        self.run_js(script)

    def test_cancelled_identity_task_never_starts_process(self):
        script = self.identity_script("""
complete();
ShellStartupService.cancelBackground('test teardown');
ShellStartupService.recordRealFirstFrame('window');
drain();
assert.equal(root._initializationStarted, false);
assert.equal(identityProcess.running, false);
assert.equal(identityProcess.command.length, 0);
assert.equal(ShellStartupService._backgroundTaskStates['system-identity'], 'cancelled: test teardown');
assert.equal(ShellStartupService.backgroundMetrics.length, 1);
assert.equal(ShellStartupService.backgroundMetrics[0].status, 'cancelled');
""")
        self.run_js(script)

    def application_script(self, steps):
        probe = function(APPLICATION, "probeScope")
        launch = function(APPLICATION, "launchCommand")
        completed = block(APPLICATION, APPLICATION.index("Component.onCompleted:"))
        script = """
const assert = require('node:assert/strict');
const output = console.log.bind(console);
const calls = [];
const ActionGateway = { execute: (command, context) => { calls.push({ command, context }); return true; } };
const scopeProbe = { running: false };
let timeoutRestarts = 0;
const scopeProbeTimeout = { restart: () => { timeoutRestarts += 1; } };
let refreshCalls = 0;
const root = { _scopeSupport: 'unknown', refresh: () => { refreshCalls += 1; } };
"""
        script += "\n" + probe + "\nroot.probeScope = probeScope;\n"
        script += "\n" + launch + "\nroot.launchCommand = launchCommand;\n"
        script += "const onCompleted = () => " + completed + ";\n"
        script += steps + "\noutput(JSON.stringify({ok: true}));\n"
        return script

    def test_application_scope_probe_is_on_demand_and_falls_back_without_startup_probe(self):
        script = self.application_script("""
onCompleted();
assert.equal(refreshCalls, 1);
assert.equal(scopeProbe.running, false);
assert.equal(timeoutRestarts, 0);
assert.equal(calls.length, 0);
assert.equal(root.launchCommand(['foo', '--bar'], '/tmp/work'), true);
assert.deepEqual(calls[0], { command: ['env', '-C', '/tmp/work', '--', 'foo', '--bar'], context: 'app-service:launch' });
assert.equal(scopeProbe.running, true);
assert.equal(timeoutRestarts, 1);
assert.equal(root.launchCommand(['foo'], '/tmp/other'), true);
assert.equal(scopeProbe.running, true);
assert.equal(timeoutRestarts, 1);
assert.deepEqual(calls[1].command, ['env', '-C', '/tmp/other', '--', 'foo']);
root._scopeSupport = 'available';
scopeProbe.running = false;
assert.equal(root.launchCommand(['foo', '--bar'], '/tmp/work'), true);
assert.deepEqual(calls[2].command, ['systemd-run', '--user', '--scope', '--collect', '--quiet', '--slice=app.slice', '--expand-environment=no', '--working-directory=/tmp/work', '--', 'foo', '--bar']);
assert.equal(root.launchCommand(['foo'], ''), true);
assert.deepEqual(calls[3].command, ['systemd-run', '--user', '--scope', '--collect', '--quiet', '--slice=app.slice', '--expand-environment=no', '--', 'foo']);
assert.equal(timeoutRestarts, 1);
root._scopeSupport = 'unavailable';
assert.equal(root.launchCommand(['foo'], ''), true);
assert.deepEqual(calls[4].command, ['foo']);
assert.equal(root.launchCommand([], '/tmp/work'), false);
assert.equal(calls.length, 5);
""")
        self.run_js(script)

    def test_styled_image_source_size_scales_with_dpr_and_caps(self):
        scale_expression = re.search(r"readonly property real _sourceScale:\s*(.+)", STYLED).group(1).strip()
        size_expression = re.search(r"sourceSize:\s*(.+)", STYLED).group(1).strip()
        cap = int(re.search(r"property int maxSourceDimension:\s*(\d+)", STYLED).group(1))
        script = """
const assert = require('node:assert/strict');
const output = console.log.bind(console);
const Qt = { size: (width, height) => ({ width, height }) };
const Screen = { devicePixelRatio: 1 };
const root = { maxSourceDimension: """ + str(cap) + """ };
function bounded(width, height, dpr) {
    Screen.devicePixelRatio = dpr;
    const _sourceScale = """ + scale_expression + """;
    root._sourceScale = _sourceScale;
    return """ + size_expression + """;
}
assert.deepEqual(bounded(22, 22, 2), { width: 44, height: 44 });
assert.deepEqual(bounded(22, 22, 0), { width: 22, height: 22 });
assert.deepEqual(bounded(10, 5, 1.5), { width: 15, height: 8 });
assert.deepEqual(bounded(1000, 800, 2), { width: 1024, height: 1024 });
assert.deepEqual(bounded(2048, 2048, 1), { width: 1024, height: 1024 });
output(JSON.stringify({ ok: true }));
"""
        self.run_js(script)


if __name__ == "__main__":
    unittest.main()
