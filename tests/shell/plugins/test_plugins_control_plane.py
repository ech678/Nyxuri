"""Tests for P1 Plugins Control Plane & Dynamic Navigation.

Verifies:
1. ControlCenterWindow dynamically filters settings routes based on StateProjection.isEnabledUnit.
2. SpotlightCatalog gates route availability by StateProjection.isEnabledUnit.
3. PluginsPage provides built-in and third-party plugin lifecycle management.
4. PluginManagerService coordinates lifecycle commands via array arguments.
5. ShellPage is purified of unit switch toggles and dedicated to system diagnostics.
"""

import json
import shutil
import subprocess
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

SHELL = REPO_ROOT / "shell"
SERVICES = SHELL / "services"
SETTINGS = SHELL / "plugins" / "settings"

PLUGINS_PAGE_PARTS = (
    "PluginsPage.qml",
    "PluginsInstalledSection.qml",
    "PluginsBrowseSection.qml",
    "PluginsManualInstallSection.qml",
    "PluginsReposSection.qml",
    "PluginBuiltinRow.qml",
    "PluginThirdPartyRow.qml",
    "PluginCatalogCard.qml",
    "PluginRepoRow.qml",
)

DIAGNOSTIC_LABELS = {
    "configRead": "The configuration file could not be read; settings are running on defaults and changes are not being saved",
    "configWrite": "The configuration file could not be written; changes will be lost on restart",
    "configInvalid": "Configuration is invalid",
    "notificationRead": "Notification history could not be read; it will be replaced on the next save",
    "notificationWrite": "Notification history could not be written; it will be lost on restart",
    "circuitBreaker": "UI plugin circuit breaker tripped: %1",
    "manifestRejected": "Plugin manifest rejected: %1",
    "unhealthy": "Unhealthy",
    "paletteRead": "Unable to read the generated palette",
    "colorExtraction": "Color extraction failed",
    "templateMirror": "Failed to write the Noctalia palette mirror",
    "templateRender": "Template operation failed",
    "ledgerRead": "The unit ledger is unreadable; every unit is shown as enabled.",
    "widgetLoad": "Bar widget failed to load: %1",
}


def _diagnostic_issue_set(payload):
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node required")
    source = (SERVICES / "shell" / "ShellDiagnostics.js").read_text(encoding="utf-8").replace(".pragma library", "")
    script = (
        source
        + "\nconst set = buildIssueSet(" + json.dumps(payload) + ");\n"
        + "console.log(JSON.stringify({'errors': set.errors, 'window': selectBannerRows(set, 'window'), 'shell': selectBannerRows(set, 'shell'), 'plugins': selectBannerRows(set, 'plugins'), 'all': selectBannerRows(set)}));\n"
    )
    result = subprocess.run([node, "-"], input=script, capture_output=True, text=True)
    if result.returncode != 0:
        raise AssertionError(result.stderr)
    return json.loads(result.stdout.strip().splitlines()[-1])


class TestPluginsControlPlaneContract(unittest.TestCase):
    def test_control_center_filters_disabled_units(self):
        source = (SETTINGS / "ControlCenterWindow.qml").read_text(encoding="utf-8")
        self.assertIn("StateProjection.isEnabledUnit(entry.pluginId)", source)
        self.assertIn("onPagesChanged", source)
        self.assertIn("currentPage = Math.max(0, pages.length - 1)", source)

    def test_spotlight_catalog_gates_disabled_units(self):
        source = (SERVICES / "shell" / "SpotlightCatalog.qml").read_text(encoding="utf-8")
        self.assertIn("entry.pluginId && !StateProjection.isEnabledUnit(entry.pluginId)", source)
        self.assertIn("entry.pluginId && !PluginRegistry.dependenciesReady(entry.pluginId)", source)
        self.assertIn("SpotlightPolicy.entryGate(entry", source)
        self.assertIn("Connections {", source)
        self.assertIn("target: StateProjection", source)
        self.assertIn("function onUnitsChanged()", source)

    def test_state_projection_emits_units_changed(self):
        source = (SERVICES / "StateProjection.qml").read_text(encoding="utf-8")
        self.assertIn("signal unitsChanged", source)
        self.assertIn("root.unitsChanged()", source)

    def test_plugin_registry_populates_third_party_flag(self):
        source = (SERVICES / "PluginRegistry.qml").read_text(encoding="utf-8")
        self.assertIn("const isThirdParty = record.dir.indexOf(registry.pluginsDir) === 0", source)
        self.assertIn("isThirdParty: isThirdParty", source)

    def test_plugin_settings_supports_reset(self):
        source = (SERVICES / "PluginSettings.qml").read_text(encoding="utf-8")
        self.assertIn("function resetPlugin(pluginId)", source)

    def test_plugin_manager_service_api_and_guards(self):
        source = (SERVICES / "PluginManagerService.qml").read_text(encoding="utf-8")
        for token in (
            "pragma Singleton",
            "function installPlugin(",
            "function updatePlugin(",
            "function updateAllPlugins(",
            "function removePlugin(",
            "function resetPlugin(",
            "function openPluginDir(",
            "function addRepo(",
            "function editRepo(",
            "function removeRepo(",
            "function setRepoEnabled(",
            "function refreshRepos(",
            "function loadRepos(",
            "function loadCatalog(",
            "function checkUpdates(",
            "function loadInstalledMetadata(",
            "id: queryProc",
            "function _stripAnsi(",
            "signal operationFinished(",
            "Component.onDestruction:",
        ):
            self.assertIn(token, source, f"missing token in PluginManagerService: {token}")

    def test_shell_page_purified_of_switches(self):
        source = (SETTINGS / "pages" / "ShellPage.qml").read_text(encoding="utf-8")
        self.assertNotIn("PluginRegistry.toggles", source,
                         "ShellPage must not contain plugin switch toggles")
        self.assertIn("ShellControlService.setPageMounted(true)", source)
        self.assertIn("CompositorDriver.reconnect()", source)
        self.assertIn("ShellControlService.exportDiagnostics()", source)

    def test_plugins_page_composes_management_features(self):
        page = (SETTINGS / "PluginsPage.qml").read_text(encoding="utf-8")
        self.assertIn("PluginRegistry.toggles.filter(p => !p.isThirdParty)", page)
        self.assertIn("PluginRegistry.toggles.filter(p => p.isThirdParty)", page)
        for token in (
            "M3.ButtonGroup {",
            '"installed"',
            '"browse"',
            '"repos"',
            "PluginManagerService.loadCatalog(false)",
            "PluginsInstalledSection {",
            "PluginsBrowseSection {",
            "PluginsReposSection {",
        ):
            self.assertIn(token, page, f"missing repo management token in PluginsPage: {token}")
        source = "\n".join(
            (SETTINGS / name).read_text(encoding="utf-8") for name in PLUGINS_PAGE_PARTS
        )
        for token in (
            "UnitControlService.setUnit(",
            "PluginManagerService.resetPlugin(",
            "PluginManagerService.installPlugin(",
            "PluginManagerService.updatePlugin(",
            "PluginManagerService.removePlugin(",
            "PluginManagerService.openPluginDir(",
            "PluginManagerService.checkUpdates(",
            "PluginManagerService.updateAllPlugins(",
            "PluginManagerService.addRepo(",
            "PluginManagerService.editRepo(",
            "PluginManagerService.removeRepo(",
            "PluginManagerService.setRepoEnabled(",
            "PluginManagerService.refreshRepos(",
            "PluginManagerService.officialRepoAvailable",
        ):
            self.assertIn(token, source, f"missing management feature token: {token}")

    def test_t4_circuit_breaker_and_diagnostics_transparency(self):
        shell_root = (SHELL / "shell.qml").read_text(encoding="utf-8")
        self.assertIn("property bool tripped: false", shell_root)
        self.assertIn("ShellStartupService.recordUnitTripped(", shell_root)
        self.assertIn("ShellStartupService.clearUnitTripped(", shell_root)
        self.assertIn("ShellStartupService.clearAllTrippedUnits()", shell_root)

        startup = (SERVICES / "ShellStartupService.qml").read_text(encoding="utf-8")
        self.assertIn("function _loaderStatusName(", startup)
        self.assertIn("property var trippedUnits:", startup)
        self.assertIn('"tripped_units": root.trippedUnitList()', startup)

        registry = (SERVICES / "PluginRegistry.qml").read_text(encoding="utf-8")
        self.assertIn("property var failedPlugins: []", registry)

        control = (SERVICES / "shell" / "ShellDiagnosticsService.qml").read_text(encoding="utf-8")
        self.assertIn('state = "tripped"', control)
        self.assertIn("ShellStartupService.trippedUnitList()", control)
        self.assertIn("PluginRegistry.failedPlugins", control)
        self.assertIn('I18n.tr("UI plugin circuit breaker tripped: %1")', control)
        self.assertIn('I18n.tr("Plugin manifest rejected: %1")', control)

        diagnostics_js = (SERVICES / "shell" / "ShellDiagnostics.js").read_text(encoding="utf-8")
        for token in (
            "function buildIssueSet(",
            "function selectBannerRows(",
            '"unit:" +',
            '"plugin:" +',
            '"service:" +',
            '"template:" +',
            '"config:" +',
            '"config-write"',
        ):
            self.assertIn(token, diagnostics_js, token)

        for ui_file, scope in (
            ("ControlCenterWindow.qml", "window"),
            ("pages/ShellPage.qml", "shell"),
            ("PluginsPage.qml", "plugins"),
        ):
            text = (SETTINGS / ui_file).read_text(encoding="utf-8")
            self.assertIn('ShellDiagnosticsService.bannerRows("%s")' % scope, text, ui_file)
            for legacy in (
                "UI plugin circuit breaker tripped:",
                "Plugin manifest rejected:",
                "ShellStartupService.trippedUnitList()",
                "PluginRegistry.failedPlugins",
            ):
                self.assertNotIn(legacy, text, ui_file)

    def test_bar_widget_load_failures_are_reported_to_diagnostics(self):
        control = (SERVICES / "shell" / "ShellDiagnosticsService.qml").read_text(encoding="utf-8")
        for token in (
            "import qs.services.bar",
            "BarWidgetRegistry.loadFailureRows()",
            '"widgetLoad": I18n.tr("Bar widget failed to load: %1")',
        ):
            self.assertIn(token, control, token)
        registry = (SERVICES / "bar" / "BarWidgetRegistry.qml").read_text(encoding="utf-8")
        for token in (
            "property var loadFailures: ({})",
            "function reportLoadFailure(widgetId, message)",
            "function clearLoadFailure(widgetId)",
            "function loadFailureRows()",
        ):
            self.assertIn(token, registry, token)
        capsule = (SETTINGS.parent / "bar" / "host" / "BarCapsule.qml").read_text(encoding="utf-8")
        for token in (
            "function syncLoaderFailure(loader, widgetId, source)",
            "BarWidgetRegistry.reportLoadFailure(widgetId,",
            "BarWidgetRegistry.clearLoadFailure(widgetId)",
            "onStatusChanged: root.syncLoaderFailure(singleLoader, root.widgetName, singleLoader.source)",
            "onStatusChanged: root.syncLoaderFailure(memberLoader, memberSlot.modelData ? memberSlot.modelData.widgetId : \"\", memberLoader.source)",
        ):
            self.assertIn(token, capsule, token)

    def test_diagnostic_banners_are_host_owned_and_keep_transient_feedback(self):
        control = (SERVICES / "shell" / "ShellDiagnosticsService.qml").read_text(encoding="utf-8")
        for token in (
            "function issueSet()",
            "function bannerRows(scope)",
            "function diagnosticErrors()",
            "ShellDiagnostics.buildIssueSet({",
            "ShellDiagnostics.selectBannerRows(root.issueSet(), scope)",
            '"errors": root.diagnosticErrors()',
        ):
            self.assertIn(token, control, token)

        window = (SETTINGS / "ControlCenterWindow.qml").read_text(encoding="utf-8")
        self.assertIn("SettingsSearch.searchError", window)
        self.assertIn('ShellDiagnosticsService.bannerRows("window")', window)
        self.assertNotIn("ConfigService.degraded", window)
        self.assertNotIn("NotificationService.historyDegraded", window)

        shell = (SETTINGS / "pages" / "ShellPage.qml").read_text(encoding="utf-8")
        self.assertIn("ShellControlService.lastExportError", shell)
        self.assertIn('ShellDiagnosticsService.bannerRows("shell")', shell)
        self.assertNotIn("unhealthyServices", shell)
        self.assertNotIn("serviceBannerTone", shell)

        plugins = (SETTINGS / "PluginsPage.qml").read_text(encoding="utf-8")
        for token in (
            "PluginManagerService.lastError",
            "PluginManagerService.queryError",
            "PluginManagerService.lastOutput",
            'ShellDiagnosticsService.bannerRows("plugins")',
        ):
            self.assertIn(token, plugins, token)
        self.assertNotIn("UnitControlService.lastError", plugins)
        self.assertNotIn("StateProjection.degraded", plugins)


class TestHostDiagnosticBannerRows(unittest.TestCase):
    def test_issue_set_preserves_error_sources_and_scoped_banner_rows(self):
        payload = {
            "labels": DIAGNOSTIC_LABELS,
            "compositor": {"loadFailed": True, "message": "compositor boom"},
            "systemMonitor": {"error": True, "details": "monitor details", "message": "monitor raw"},
            "theme": {"paletteError": "palette bad", "generationError": "matugen bad"},
            "templates": {"paletteError": "", "mirrorError": "mirror bad", "renderErrors": {"greet": "boom"}},
            "config": {
                "degraded": False,
                "lastError": "",
                "diagnostics": [
                    {"source": "styles", "path": "styles.toml", "message": "bad value"},
                    {"path": "other.toml", "message": "second"},
                ],
                "writeFailed": True,
                "writeError": "disk full",
            },
            "notifications": {"historyDegraded": True, "historySaveFailed": True},
            "unitControl": {"lastError": "unit toggle failed"},
            "stateProjection": {"degraded": True},
            "units": {"tripped": [{"unit": "shell.dock", "reason": "crash"}]},
            "plugins": {"scanError": "scan failed", "failed": [{"id": "bad.plugin", "error": "manifest bad"}]},
            "services": {
                "reports": [
                    {"id": "shell.power", "state": "restarting", "restarts": 1, "maxRestarts": 3, "lastVerdict": "restart"},
                    {"id": "shell.dock", "state": "tripped", "restarts": 2, "maxRestarts": 2, "lastVerdict": "trip"},
                    {"id": "ok.service", "state": "ready", "restarts": 0, "maxRestarts": 2, "lastVerdict": ""},
                ],
                "startupFailure": "startup fatal",
            },
        }
        result = _diagnostic_issue_set(payload)
        self.assertEqual(
            [(entry["source"], entry["message"]) for entry in result["errors"]],
            [
                ("compositor", "compositor boom"),
                ("system-monitor", "monitor raw"),
                ("theme", "palette bad"),
                ("theme-generation", "matugen bad"),
                ("plugin-scan", "scan failed"),
                ("template-mirror", "mirror bad"),
                ("startup", "startup fatal"),
                ("unit:shell.dock", "crash"),
                ("plugin:bad.plugin", "manifest bad"),
                ("service:shell.power", "restarting (restart)"),
                ("service:shell.dock", "tripped (trip)"),
                ("template:greet", "boom"),
                ("config:styles", "bad value"),
                ("config:other.toml", "second (other.toml)"),
                ("config-write", "disk full"),
            ],
        )
        self.assertEqual(
            result["window"],
            [
                {"tone": "warning", "message": "Configuration is invalid", "detail": "styles: styles.toml — bad value (+1)"},
                {"tone": "error", "message": DIAGNOSTIC_LABELS["configWrite"], "detail": "disk full"},
                {"tone": "error", "message": DIAGNOSTIC_LABELS["notificationRead"], "detail": ""},
                {"tone": "error", "message": DIAGNOSTIC_LABELS["notificationWrite"], "detail": ""},
                {"tone": "error", "message": "UI plugin circuit breaker tripped: shell.dock (crash)", "detail": ""},
                {"tone": "warning", "message": "Plugin manifest rejected: bad.plugin: manifest bad", "detail": ""},
            ],
        )
        self.assertEqual(
            result["shell"],
            [
                {"tone": "error", "message": "compositor boom", "detail": ""},
                {"tone": "error", "message": "unit toggle failed", "detail": ""},
                {"tone": "error", "message": DIAGNOSTIC_LABELS["ledgerRead"], "detail": ""},
                {"tone": "error", "message": "monitor details", "detail": ""},
                {"tone": "error", "message": "Unhealthy: shell.power (restarting · 1/3), shell.dock (tripped · 2/2)", "detail": ""},
                {"tone": "error", "message": "Unable to read the generated palette: palette bad", "detail": ""},
                {"tone": "error", "message": "Color extraction failed: matugen bad", "detail": ""},
                {"tone": "error", "message": "Failed to write the Noctalia palette mirror: mirror bad", "detail": ""},
                {"tone": "warning", "message": "Template operation failed: greet: boom", "detail": ""},
            ],
        )
        self.assertEqual(
            result["plugins"],
            [
                {"tone": "error", "message": "unit toggle failed", "detail": ""},
                {"tone": "error", "message": DIAGNOSTIC_LABELS["ledgerRead"], "detail": ""},
            ],
        )
        self.assertEqual(len(result["all"]), 15)
        for row in result["all"]:
            self.assertEqual(set(row), {"tone", "message", "detail"})
        error_messages = {entry["source"]: entry["message"] for entry in result["errors"]}
        self.assertEqual(error_messages["compositor"], result["shell"][0]["message"])
        self.assertIn(error_messages["theme"], result["shell"][5]["message"])
        self.assertEqual(error_messages["config-write"], result["window"][1]["detail"])

    def test_issue_set_handles_healthy_degraded_and_template_failures(self):
        healthy = _diagnostic_issue_set({"labels": DIAGNOSTIC_LABELS})
        self.assertEqual(healthy["errors"], [])
        for scope in ("window", "shell", "plugins", "all"):
            self.assertEqual(healthy[scope], [])

        degraded = _diagnostic_issue_set({
            "labels": DIAGNOSTIC_LABELS,
            "config": {
                "degraded": True,
                "lastError": "config parse failed",
                "diagnostics": [{"source": "styles", "message": "bad"}],
                "writeFailed": False,
                "writeError": "",
            },
        })
        self.assertEqual(
            degraded["errors"],
            [
                {"source": "config", "message": "config parse failed"},
                {"source": "config:styles", "message": "bad"},
            ],
        )
        self.assertEqual(
            degraded["window"],
            [{"tone": "error", "message": DIAGNOSTIC_LABELS["configRead"], "detail": "config parse failed"}],
        )

        templated = _diagnostic_issue_set({
            "labels": DIAGNOSTIC_LABELS,
            "templates": {"paletteError": "template palette", "mirrorError": "mirror ignored", "renderErrors": {}},
        })
        self.assertEqual(
            templated["shell"],
            [{"tone": "error", "message": "Unable to read the generated palette: template palette", "detail": ""}],
        )

    def test_issue_set_surfaces_bar_widget_load_failures(self):
        failed = {"id": "weather", "message": "Unable to load bar widget: file:///x/WeatherBar.qml"}
        result = _diagnostic_issue_set({"labels": DIAGNOSTIC_LABELS, "widgets": {"failed": [failed]}})
        self.assertEqual(
            result["errors"],
            [{"source": "widget:weather", "message": failed["message"]}],
        )
        self.assertEqual(
            result["shell"],
            [{"tone": "warning", "message": "Bar widget failed to load: weather", "detail": failed["message"]}],
        )
        self.assertEqual(result["window"], [])
        self.assertEqual(result["plugins"], [])


if __name__ == "__main__":
    unittest.main()
