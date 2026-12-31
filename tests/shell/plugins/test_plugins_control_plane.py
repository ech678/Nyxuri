"""Tests for P1 Plugins Control Plane & Dynamic Navigation.

Verifies:
1. ControlCenterWindow dynamically filters settings routes based on StateProjection.isEnabledUnit.
2. SpotlightCatalog gates route availability by StateProjection.isEnabledUnit.
3. PluginsPage provides built-in and third-party plugin lifecycle management.
4. PluginManagerService coordinates lifecycle commands via array arguments.
5. ShellPage is purified of unit switch toggles and dedicated to system diagnostics.
"""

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


class TestPluginsControlPlaneContract(unittest.TestCase):
    def test_control_center_filters_disabled_units(self):
        source = (SETTINGS / "ControlCenterWindow.qml").read_text(encoding="utf-8")
        self.assertIn("StateProjection.isEnabledUnit(entry.pluginId)", source)
        self.assertIn("onPagesChanged", source)
        self.assertIn("currentPage = Math.max(0, pages.length - 1)", source)

    def test_spotlight_catalog_gates_disabled_units(self):
        source = (SERVICES / "SpotlightCatalog.qml").read_text(encoding="utf-8")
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
        source = (SETTINGS / "ShellPage.qml").read_text(encoding="utf-8")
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

        diagnostics = (SERVICES / "ShellDiagnosticsService.qml").read_text(encoding="utf-8")
        self.assertIn('state = "tripped"', diagnostics)
        self.assertIn("ShellStartupService.trippedUnitList()", diagnostics)
        self.assertIn("PluginRegistry.failedPlugins", diagnostics)
        control = (SETTINGS / "ShellControlService.qml").read_text(encoding="utf-8")
        self.assertIn("return ShellDiagnosticsService.buildDiagnostics();", control)
        self.assertIn("return ShellDiagnosticsService.exportDiagnostics();", control)

        for ui_file in ("ControlCenterWindow.qml", "ShellPage.qml", "PluginsPage.qml"):
            text = (SETTINGS / ui_file).read_text(encoding="utf-8")
            self.assertIn("UI plugin circuit breaker tripped:", text, ui_file)
            self.assertIn("Plugin manifest rejected:", text, ui_file)


if __name__ == "__main__":
    unittest.main()
