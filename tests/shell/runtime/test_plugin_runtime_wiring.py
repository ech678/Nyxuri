import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from tests.utils import SHELL_DIR

HOST_WINDOW = SHELL_DIR / "plugins" / "sidebars" / "SidebarHostWindow.qml"
WIDGET_STATE = SHELL_DIR / "services" / "WidgetState.qml"
SHELL_QML = SHELL_DIR / "shell.qml"
REGISTRY = SHELL_DIR / "services" / "PluginRegistry.qml"
PERSONALIZATION = SHELL_DIR / "services" / "PersonalizationConfig.qml"
BAR_DEFAULTS = SHELL_DIR / "services" / "BarWidgetDefaults.js"
SERVICE_HEALTH = SHELL_DIR / "services" / "ServiceHealth.qml"
SERVICE_POLICY = SHELL_DIR / "services" / "ServiceHealthPolicy.js"
SCAN_PROTOCOL = SHELL_DIR / "services" / "PluginScanProtocol.js"


def _read(path):
    return Path(path).read_text(encoding="utf-8")


class RuntimeExtensionWiringTest(unittest.TestCase):
    def test_dependency_gate_and_hot_reload_tokens(self):
        shell = _read(SHELL_QML)
        for token in (
            "function dependencySettled(unit)",
            "if (!PluginRegistry.dependenciesReady(unit.unitId))",
            "ShellStartupService.isUnitLoaded(depUnit.unitId)",
            "property bool depsSettled: root.dependencySettled(modelData)",
            "property bool hotReloading: false",
            "property bool serviceRestarting: false",
            "&& !hotReloading && !serviceRestarting",
            "onItemChanged: {",
            "root.armHealFor(delegate, modelData);",
            "?v=\" + encodeURIComponent(modelData.sourceRevision)",
            "target: \"plugin\"",
            "function rescan(): string",
            "function revision(): string",
            "delegate: ServiceHealth",
            "unit: modelData",
            "PluginRegistry.units.filter(unit => unit.kind === \"service\")",
            "function slotFor(unitId, kind)",
            "if (!loader.active || !root.slotActive(unit)",
        ):
            self.assertIn(token, shell)
        registry = _read(REGISTRY)
        for token in (
            "const sourceRevision = String(record.sourceRevision || \"\")",
            "sourceRevision: sourceRevision",
            "const mountByPlugin = {};",
            "function mountDepth(pluginId, seen)",
            "mountRows[md].mountDepth = mountDepth(",
            "const unitsSignature = JSON.stringify(mountRows);",
            "if (unitsSignature !== registry._unitsSignature)",
            "property string _unitsSignature: \"\"",
            "function dependenciesReady(unitId, seen)",
            "function toggleRow(unitId)",
            "import qs.services",
            "if (!StateProjection.isEnabledUnit(dep))",
        ):
            self.assertIn(token, registry)
        bar_registry = _read(SHELL_DIR / "services" / "BarWidgetRegistry.qml")
        self.assertIn("PluginRegistry.dependenciesReady(row.unitId)", bar_registry)
        spotlight = _read(SHELL_DIR / "services" / "SpotlightCatalog.qml")
        self.assertIn("PluginRegistry.dependenciesReady(entry.pluginId)", spotlight)
        settings_window = _read(
            SHELL_DIR / "plugins" / "settings" / "ControlCenterWindow.qml")
        self.assertIn("PluginRegistry.dependenciesReady(entry.pluginId)", settings_window)

    def test_scan_revisions_flow_from_protocol_to_rows(self):
        protocol = _read(SCAN_PROTOCOL)
        self.assertIn("function _revision(group)", protocol)
        self.assertIn("fpRecord.sourceRevision = _revision(fpGroup);", protocol)
        self.assertIn("tpRecord.sourceRevision = _revision(tpGroup);", protocol)

    def test_service_supervision_contract(self):
        health = _read(SERVICE_HEALTH)
        for token in (
            "property var unit: null",
            "property var host: null",
            "readonly property var contract: Policy.contract(",
            "function evaluate()",
            "Policy.verdict(state)",
            "loader.serviceRestarting = true",
            "loader.tripped = true",
            "root.host.slotFor(root.unit.unitId, root.unit.kind)",
            "function _enabledNow()",
            "root.supervised && !!root.unit && StateProjection.isEnabledUnit(root.unit.unitId)",
            "ShellStartupService.recordUnitTripped(root.unit.unitId, \"service\", \"service-health\")",
            "root.maxRestarts",
            "root.backoffMs",
            "_armedAt = Date.now() + root.backoffMs",
            "if (root._armedAt > Date.now())",
            "ShellStartupService.recordServiceReport(",
            "ShellStartupService.clearServiceReport(root._reportedUnit)",
            "_report(\"restarting\")",
            "Component.onDestruction: {",
        ):
            self.assertIn(token, health)
        policy = _read(SERVICE_POLICY)
        for token in (
            "function contract(raw)",
            "function verdict(state)",
            "function ledgerSync(state)",
            "DEFAULT_READY_PROPERTY",
            "DEFAULT_ERROR_PROPERTY",
            "DEFAULT_TIMEOUT_MS",
            "MAX_RESTARTS",
            "DEFAULT_BACKOFF_MS",
            "maxRestarts: maxRestarts",
            "backoffMs: backoffMs",
        ):
            self.assertIn(token, policy)
        startup = _read(SHELL_DIR / "services" / "ShellStartupService.qml")
        for token in (
            "function recordServiceReport(unitId, state, restarts, maxRestarts, lastVerdict)",
            "function clearServiceReport(unitId)",
            "function serviceReportList()",
        ):
            self.assertIn(token, startup)
        diagnostics = _read(SHELL_DIR / "services" / "ShellDiagnostics.js")
        self.assertIn('"services": []', diagnostics)
        host_service = _read(SHELL_DIR / "services" / "ShellDiagnosticsService.qml")
        self.assertIn('"services": ShellStartupService.serviceReportList()', host_service)

    def test_service_health_rearms_on_ledger_and_plugin_changes(self):
        health = _read(SERVICE_HEALTH)
        for token in (
            "function _clearReport()",
            "function _rearm()",
            "function _enabledNow()",
            "function _syncFromLedger()",
            "Policy.ledgerSync(",
            "enabled: root._enabledNow(),",
            "wasEnabled: root._enabled,",
            "tripped: root._trippedHere,",
            "running: tick.running,",
            "reported: root._reportedUnit !== \"\"",
            "root._enabled = enabled;",
            "root._enabled = false;",
            "root._clearReport();",
            "root._armedAt = 0;",
            "root.restarts = 0;",
            "root._trippedHere = false;",
            "root.lastVerdict = \"\";",
            "loader.tripped = false;",
            "tick.start();",
            "tick.stop();",
            "Qt.callLater(root.evaluate);",
            "target: StateProjection",
            "function onUnitsChanged() {",
            "root._rearm();",
            "root._syncFromLedger();",
            "if (!root._enabledNow()) {",
        ):
            self.assertIn(token, health)
        rearm = health[health.index("function _rearm()"):health.index("function _syncFromLedger()")]
        self.assertLess(rearm.index("root._clearReport()"), rearm.index("tick.start()"))
        self.assertLess(rearm.index("loader.tripped = false"), rearm.index("Qt.callLater(root.evaluate)"))
        sync = health[health.index("function _syncFromLedger()"):health.index("function slot()")]
        self.assertIn("if (decision.rearm)", sync)
        self.assertIn("root._clearReport();", health[health.index("Component.onDestruction:"):])
        units_hook = health[health.index("target: StateProjection"):]
        self.assertIn("onUnitsChanged()", units_hook)
        self.assertIn("root._syncFromLedger();", units_hook)
        plugins_hook = health[health.index("target: PluginRegistry"):health.index("target: StateProjection")]
        self.assertIn("root._syncFromLedger();", plugins_hook)

    def test_third_party_sidebar_host_wiring(self):
        host = _read(HOST_WINDOW)
        for token in (
            "readonly property var extensionPanels:",
            "PluginRegistry.sidebarPanels",
            "SidebarPolicy.visibleExtensionRows(",
            "StateProjection.isEnabledUnit(unitId)",
            "PluginRegistry.dependenciesReady(unitId)",
            "model: root.extensionPanels",
            "anchors.left: modelData.side === \"left\" ? parent.left : undefined",
            "anchors.right: modelData.side === \"right\" ? parent.right : undefined",
            "item.panelWidth = extensionPanel.panelWidth;",
            "?v=\" + encodeURIComponent(modelData.sourceRevision)",
            "visible: WidgetState.isSidebarOpen(extensionPanel.roleId)",
            "SidebarPolicy.setExtensionRoles(rows);",
            "WidgetState.refreshExtensionRoles(rows);",
            "ActionGateway.refreshSidebarRoles(rows);",
            "root.syncExtensionRoles();",
            "root.overviewMaskItem(11)",
        ):
            self.assertIn(token, host)
        widget_state = _read(WIDGET_STATE)
        self.assertIn("function refreshExtensionRoles(rows)", widget_state)
        self.assertIn("SidebarPolicy.setExtensionRoles(rows);", widget_state)

    def test_plugin_bar_widget_singletons_sync(self):
        personalization = _read(PERSONALIZATION)
        self.assertIn("function syncPluginSingletonIds()", personalization)
        self.assertIn("BarWidgetDefaults.setPluginSingletonIds(ids);", personalization)
        self.assertIn("root.syncPluginSingletonIds();", personalization)
        defaults = _read(BAR_DEFAULTS)
        self.assertIn("function setPluginSingletonIds(ids)", defaults)
        self.assertIn("_BUILTIN_SINGLETON_IDS", defaults)
        bar_registry = _read(SHELL_DIR / "services" / "BarWidgetRegistry.qml")
        self.assertIn("?v=\" + encodeURIComponent(rev)", bar_registry)

    def test_plugin_singleton_ids_join_builtin_list(self):
        node = shutil.which("node")
        if not node:
            self.skipTest("node required")
        code = _read(BAR_DEFAULTS).replace(".pragma library", "")
        script = (
            "const D = (() => {\n" + code
            + "\nreturn { current: () => SINGLETON_IDS, setPluginSingletonIds }; })();\n"
            "D.setPluginSingletonIds(['probe.ext.two', 'probe.ext.one']);\n"
            "const withPlugins = D.current().slice();\n"
            "D.setPluginSingletonIds([]);\n"
            "const reset = D.current().slice();\n"
            "console.log(JSON.stringify({ withPlugins, reset }));\n"
        )
        result = subprocess.run([node, "-"], input=script, capture_output=True, text=True)
        if result.returncode != 0:
            self.fail(result.stderr)
        out = json.loads(result.stdout.strip().splitlines()[-1])
        self.assertEqual(out["withPlugins"], ["island", "probe.ext.two", "probe.ext.one"])
        self.assertEqual(out["reset"], ["island"])


class ServiceHealthPolicyBehaviorTest(unittest.TestCase):
    def _node(self, body):
        node = shutil.which("node")
        if not node:
            self.skipTest("node required")
        code = _read(SERVICE_POLICY).replace(".pragma library", "")
        script = (
            "const Policy = (() => {\n" + code
            + "\nreturn { contract, verdict, ledgerSync, MAX_RESTARTS, DEFAULT_BACKOFF_MS }; })();\n"
            + body
        )
        result = subprocess.run([node, "-"], input=script, capture_output=True, text=True)
        if result.returncode != 0:
            self.fail(result.stderr)
        return json.loads(result.stdout.strip().splitlines()[-1])

    def test_contract_defaults_and_clamping(self):
        out = self._node("""
const empty = Policy.contract(null);
const custom = Policy.contract({ readyProperty: "ready", errorProperty: "err", healthTimeoutMs: 1200, restart: "none" });
const bad = Policy.contract({ healthTimeoutMs: -5, restart: "weird" });
const tuned = Policy.contract({ maxRestarts: 7, backoffMs: 750 });
const clamped = Policy.contract({ maxRestarts: 99, backoffMs: 999999 });
const low = Policy.contract({ maxRestarts: 0, backoffMs: -5 });
console.log(JSON.stringify({
  empty,
  custom,
  bad,
  tuned,
  clamped,
  low,
  max: Policy.MAX_RESTARTS,
  defaultBackoff: Policy.DEFAULT_BACKOFF_MS
}));
""")
        self.assertEqual(out["empty"]["readyProperty"], "serviceReady")
        self.assertEqual(out["empty"]["errorProperty"], "serviceError")
        self.assertEqual(out["empty"]["healthTimeoutMs"], 5000)
        self.assertEqual(out["empty"]["restart"], "on-error")
        self.assertEqual(out["custom"]["healthTimeoutMs"], 1200)
        self.assertEqual(out["custom"]["restart"], "none")
        self.assertEqual(out["bad"]["healthTimeoutMs"], 5000)
        self.assertEqual(out["bad"]["restart"], "on-error")
        self.assertEqual(out["empty"]["maxRestarts"], 3)
        self.assertEqual(out["empty"]["backoffMs"], 0)
        self.assertEqual(out["tuned"]["maxRestarts"], 7)
        self.assertEqual(out["tuned"]["backoffMs"], 750)
        self.assertEqual(out["clamped"]["maxRestarts"], 10)
        self.assertEqual(out["clamped"]["backoffMs"], 60000)
        self.assertEqual(out["low"]["maxRestarts"], 3)
        self.assertEqual(out["low"]["backoffMs"], 0)
        self.assertEqual(out["max"], 3)
        self.assertEqual(out["defaultBackoff"], 0)

    def test_verdict_matrix(self):
        out = self._node("""
const cases = {
  ready: Policy.verdict({ ready: true, errored: false }),
  readyButError: Policy.verdict({ ready: true, errored: true, restart: "on-error", restarts: 0 }),
  errorOnError: Policy.verdict({ errored: true, restart: "on-error", restarts: 0 }),
  errorNone: Policy.verdict({ errored: true, restart: "none", restarts: 0 }),
  errorExhausted: Policy.verdict({ errored: true, restart: "on-error", restarts: 3 }),
  waiting: Policy.verdict({ ready: false, elapsedMs: 1000, timeoutMs: 5000 }),
  timeoutRestart: Policy.verdict({ ready: false, elapsedMs: 6000, timeoutMs: 5000, restart: "on-error", restarts: 1 }),
  timeNone: Policy.verdict({ ready: false, elapsedMs: 6000, timeoutMs: 5000, restart: "none", restarts: 0 }),
  timeoutExhausted: Policy.verdict({ ready: false, elapsedMs: 6000, timeoutMs: 5000, restart: "on-error", restarts: 3 }),
  customMaxRestart: Policy.verdict({ errored: true, restart: "on-error", restarts: 3, maxRestarts: 5 }),
  customMaxExhausted: Policy.verdict({ errored: true, restart: "on-error", restarts: 5, maxRestarts: 5 })
};
console.log(JSON.stringify(cases));
""")
        self.assertEqual(out, {
            "ready": "ok",
            "readyButError": "restart",
            "errorOnError": "restart",
            "errorNone": "trip",
            "errorExhausted": "trip",
            "waiting": "wait",
            "timeoutRestart": "restart",
            "timeNone": "none",
            "timeoutExhausted": "trip",
            "customMaxRestart": "restart",
            "customMaxExhausted": "trip",
        })

    def test_ledger_sync_rearm_matrix(self):
        out = self._node("""
const cases = {
  healthyRunning: Policy.ledgerSync({ enabled: true, wasEnabled: true, tripped: false, running: true, reported: true }),
  healthyStopped: Policy.ledgerSync({ enabled: true, wasEnabled: true, tripped: false, running: false, reported: false }),
  tripped: Policy.ledgerSync({ enabled: true, wasEnabled: true, tripped: true, running: false, reported: true }),
  enabled: Policy.ledgerSync({ enabled: true, wasEnabled: false, tripped: false, running: false, reported: false }),
  disabledFromEnabled: Policy.ledgerSync({ enabled: false, wasEnabled: true, tripped: false, running: true, reported: true }),
  disabledSettled: Policy.ledgerSync({ enabled: false, wasEnabled: false, tripped: false, running: false, reported: false }),
  disabledReported: Policy.ledgerSync({ enabled: false, wasEnabled: false, tripped: false, running: false, reported: true }),
  disabledRunning: Policy.ledgerSync({ enabled: false, wasEnabled: false, tripped: false, running: true, reported: false })
};
console.log(JSON.stringify(cases));
""")
        self.assertEqual(out["healthyRunning"], {"rearm": False, "reason": ""})
        self.assertEqual(out["healthyStopped"], {"rearm": True, "reason": "stopped"})
        self.assertEqual(out["tripped"], {"rearm": True, "reason": "tripped"})
        self.assertEqual(out["enabled"], {"rearm": True, "reason": "enabled"})
        self.assertEqual(out["disabledFromEnabled"], {"rearm": True, "reason": "disabled"})
        self.assertEqual(out["disabledSettled"], {"rearm": False, "reason": ""})
        self.assertEqual(out["disabledReported"], {"rearm": True, "reason": "disabled"})
        self.assertEqual(out["disabledRunning"], {"rearm": True, "reason": "disabled"})


class DiagnosticsServicesSanitizeTest(unittest.TestCase):
    def test_services_allowlist_is_sanitized_and_bounded(self):
        node = shutil.which("node")
        if not node:
            self.skipTest("node required")
        code = _read(SHELL_DIR / "services" / "ShellDiagnostics.js").replace(
            ".pragma library", "")
        script = code + """
const payload = buildDiagnostics({
  homePath: "/home/nyxuser",
  services: [
    { id: "probe.service\\nsecret=1", state: "restarting", restarts: 2.4,
      maxRestarts: 5, lastVerdict: "restart at /home/nyxuser/x", extra: "leak" },
    { id: "", state: "ready" },
    { id: "probe.ok", state: "ready", restarts: -3, maxRestarts: "7" }
  ]
});
console.log(JSON.stringify(payload.services));
"""
        result = subprocess.run([node, "-"], input=script, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        rows = json.loads(result.stdout.strip().splitlines()[-1])
        self.assertEqual(rows, [
            {
                "id": "probe.service secret=1",
                "state": "restarting",
                "restarts": 2,
                "maxRestarts": 5,
                "lastVerdict": "restart at ~/x",
            },
            {
                "id": "probe.ok",
                "state": "ready",
                "restarts": 0,
                "maxRestarts": 7,
                "lastVerdict": "",
            },
        ])
        self.assertNotIn("secret=1", json.dumps(rows[1]))
        self.assertNotIn("leak", json.dumps(rows))


class KeyboardIndicatorsLeaseContractTest(unittest.TestCase):
    def test_keyboard_indicators_requires_a_consumer_lease(self):
        indicators = _read(SHELL_DIR / "services" / "KeyboardIndicators.qml")
        for token in (
            "property var _leaseOwners: ({})",
            "property int leaseCount: 0",
            "readonly property bool active: root.leaseCount > 0",
            "property bool _popupReady: false",
            "function allocateLeaseId(prefix)",
            "function acquire(owner)",
            "function release(owner)",
            "if (root.leaseCount === 1)",
            "root.refreshLedPaths();",
            "if (root.leaseCount === 0)",
            "root._stopMonitoring();",
            "running: root.active && !root._destroying",
            "running: root.active && !root._destroying && (root.capsLockPaths.length + root.numLockPaths.length) > 0",
            "model: root.active ? root.capsLockPaths : []",
            "model: root.active ? root.numLockPaths : []",
            "if (!root._popupReady)",
            "root._popupReady = true;",
        ):
            self.assertIn(token, indicators)
        self.assertNotIn("running: !root._destroying\n", indicators)
        self.assertIn("if (root.active)\n            root.refreshLedPaths();", indicators)
        consumers = {
            "plugins/bar/widgets/LockKeys.qml": ("KeyboardIndicators.allocateLeaseId(", "KeyboardIndicators.acquire(", "KeyboardIndicators.release("),
            "plugins/bar/island/DynamicIsland.qml": ("KeyboardIndicators.allocateLeaseId(", "KeyboardIndicators.acquire(", "KeyboardIndicators.release("),
            "plugins/lock/LockContent.qml": ("KeyboardIndicators.allocateLeaseId(", "KeyboardIndicators.acquire(", "KeyboardIndicators.release("),
            "plugins/lock/DefaultLockStatus.qml": ("KeyboardIndicators.allocateLeaseId(", "KeyboardIndicators.acquire(", "KeyboardIndicators.release("),
        }
        for rel, tokens in consumers.items():
            source = _read(SHELL_DIR / rel)
            for token in tokens:
                self.assertIn(token, source, f"{rel} missing {token}")

    def test_spotlight_keyboard_lock_does_not_instantiate_indicators(self):
        spotlight = _read(SHELL_DIR / "services" / "SpotlightCatalog.qml")
        self.assertIn("readonly property bool keyboardLockAvailable: true", spotlight)
        self.assertNotIn("KeyboardIndicators", spotlight)


class ServiceHealthTickContractTest(unittest.TestCase):
    def test_inactive_stops_and_ok_settles_while_waiting_keeps_fast_tick(self):
        health = _read(SERVICE_HEALTH)
        for token in (
            "readonly property int activeTickInterval: 500",
            "readonly property int settledTickInterval: 5000",
            "function _tickAt(intervalMs)",
            "function _bindSlot()",
            "function _onLoaderChanged()",
            "target: root.slotLoader",
            "function onActiveChanged() {",
            "function onItemChanged() {",
            "function onStatusChanged() {",
            "root._onLoaderChanged();",
            "id: slotRetry",
            "root._tickAt(root.settledTickInterval);",
            "root._tickAt(root.activeTickInterval);",
        ):
            self.assertIn(token, health)
        evaluate = health[health.index("function evaluate()"):health.index("Timer {")]
        inactive = evaluate[evaluate.index("if (!loader.active) {"):]
        inactive = inactive[:inactive.index("return;")]
        self.assertIn("tick.stop();", inactive)
        self.assertNotIn("tick.start();", inactive)
        ok_block = evaluate[evaluate.index('if (verdict === "ok") {'):]
        ok_block = ok_block[:ok_block.index("return;")]
        self.assertIn("root._tickAt(root.settledTickInterval);", ok_block)
        self.assertNotIn("tick.stop();", ok_block)
        wait_block = evaluate[evaluate.index('if (verdict === "wait") {'):evaluate.index('if (verdict === "restart") {')]
        self.assertIn("root._tickAt(root.activeTickInterval);", wait_block)
        self.assertNotIn("tick.stop();", wait_block)
        missing = evaluate[evaluate.index("if (!loader) {"):evaluate.index("if (!loader.active) {")]
        self.assertIn("tick.stop();", missing)


class HostTimerLifecycleContractTest(unittest.TestCase):
    def test_heal_timer_is_armed_only_by_loader_failures(self):
        shell = _read(SHELL_QML)
        heal = shell[shell.index("Timer {\n            id: healTimer"):shell.index("Timer {\n            id: releaseSuppressed")]
        self.assertIn("running: false", heal)
        self.assertNotIn("running: true", heal)
        for token in (
            "function armHealFor(loader, unit)",
            "if (loader.status === Loader.Loading)",
            "if (loader.status === Loader.Error || loader.item === null)",
            "healTimer.restart();",
        ):
            self.assertIn(token, shell)
        self.assertGreaterEqual(shell.count("root.armHealFor(delegate, modelData);"), 4)

    def test_updates_service_lease_controls_periodic_refresh(self):
        updates = _read(SHELL_DIR / "services" / "UpdatesService.qml")
        for token in (
            "property var _leaseOwners: ({})",
            "function allocateLeaseId(prefix)",
            "function acquire(owner)",
            "function release(owner)",
            "if (root.leaseCount === 1) {",
            "refreshTimer.start();",
            "refreshTimer.stop();",
            "id: refreshTimer",
            "running: false",
        ):
            self.assertIn(token, updates)
        self.assertIn("Component.onCompleted: {", updates)
        completed = updates[updates.index("Component.onCompleted: {"):updates.index("Component.onDestruction: {")]
        self.assertIn("if (root.state === \"idle\" && root.lastCheckedAt === 0)", completed)
        self.assertIn("scheduleTimer.restart();", completed)
        self.assertNotIn("Component.onCompleted: scheduleTimer.restart()", updates)
        widget = _read(SHELL_DIR / "plugins" / "bar" / "widgets" / "UpdatesCount.qml")
        for token in ("UpdatesService.allocateLeaseId(", "UpdatesService.acquire(", "UpdatesService.release("):
            self.assertIn(token, widget)


class ShellDiagnosticsHostContractTest(unittest.TestCase):
    def test_host_service_owns_diagnostics_and_export(self):
        host = _read(SHELL_DIR / "services" / "ShellDiagnosticsService.qml")
        for token in (
            "pragma Singleton",
            "import \"ShellDiagnostics.js\" as ShellDiagnostics",
            "function buildUnitRows()",
            "function buildServiceModuleRows()",
            "function buildModules()",
            "function buildDiagnostics()",
            "function diagnosticsJson()",
            "function exportDiagnostics()",
            "function clearSampling()",
            "\"hosts\": ActionGateway.hostRoles()",
            "atomicWrites: true",
            "Component.onDestruction:",
            '["mkdir", "-p", root.diagnosticsDir]',
            "\"source\": \"config\"",
            "\"source\": \"config-write\"",
            "\"source\": \"theme-generation\"",
            "\"source\": \"service:\" + entry.id",
        ):
            self.assertIn(token, host)
        self.assertNotIn("hyprpicker", host)
        self.assertIn("root.buildUnitRows().filter(row => covered[row.id] !== true).concat(serviceRows)", host)

    def test_shell_ipc_does_not_depend_on_settings_host(self):
        shell = _read(SHELL_QML)
        self.assertIn("ShellDiagnosticsService.diagnosticsJson()", shell)
        self.assertNotIn("const host = ActionGateway.settingsHost;", shell)
        self.assertNotIn("host.diagnosticsJson()", shell)

    def test_settings_entrypoints_remain_compatible_delegates(self):
        host = _read(SHELL_DIR / "plugins" / "settings" / "SettingsHost.qml")
        self.assertIn("function diagnosticsJson(): string", host)
        self.assertIn("return ShellDiagnosticsService.diagnosticsJson();", host)
        control = _read(SHELL_DIR / "plugins" / "settings" / "ShellControlService.qml")
        for token in (
            "function buildUnitRows()",
            "function buildDiagnostics()",
            "function diagnosticsJson()",
            "function exportDiagnostics()",
            "return ShellDiagnosticsService.diagnosticsJson();",
            "return ShellDiagnosticsService.exportDiagnostics();",
            "readonly property string diagnosticsDir: ShellDiagnosticsService.diagnosticsDir",
            "readonly property string lastExportPath: ShellDiagnosticsService.lastExportPath",
            "readonly property string lastExportError: ShellDiagnosticsService.lastExportError",
            "property: \"samplingEnabled\"",
            "property: \"samplingCpuPercent\"",
            "property: \"samplingRssKb\"",
            "property: \"samplingLastSampleMs\"",
            "ShellDiagnosticsService.clearSampling();",
        ):
            self.assertIn(token, control)
        self.assertNotIn("ShellDiagnostics.buildDiagnostics(", control)


if __name__ == "__main__":
    unittest.main()
