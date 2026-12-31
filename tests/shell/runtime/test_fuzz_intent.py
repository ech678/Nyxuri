import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

ROOT = REPO_ROOT
SHELL = ROOT / "shell"


class IntentRoutingRegressionTest(unittest.TestCase):
    def read(self, relative):
        return (SHELL / relative).read_text(encoding="utf-8")

    def test_action_gateway_exposes_bar_button_targets(self):
        source = (SHELL / "services" / "ActionGateway.qml").read_text(encoding="utf-8")
        self.assertIn("function requestLauncherToggle()", source)
        self.assertIn("function requestSidebarToggleOnScreen(target, screenName)", source)
        self.assertIn("launcherHost.toggleWindow()", source)
        self.assertIn("sidebarHost.setSidebarOpen(", source)
        self.assertIn("sidebarHost.openOnScreen(", source)

    def test_intent_and_view_routing_fixes(self):
        gateway = self.read("services/ActionGateway.qml")
        self.assertIn('case "settings":', gateway)
        self.assertIn("Array.isArray(action.args)", gateway)
        self.assertIn('action.method', gateway)
        self.assertIn("function requestSidebarOpen(", gateway)
        brightness = self.read("plugins/bar/widgets/BrightnessWidget.qml")
        self.assertIn('requestSidebarOpenOnScreen("quicksettings", "settings", screenName)', brightness)
        self.assertNotIn('"display"', brightness)
        sidebar = self.read("plugins/sidebars/SidebarHostWindow.qml")
        self.assertIn("SidebarPolicy.openOnScreen(role, view)", sidebar)
        self.assertIn("SidebarPolicy.normalizeTarget(target)", sidebar)
        self.assertIn("SidebarPolicy.targetView(target)", sidebar)

    def test_gateway_weather_and_sidebar_alias_routing(self):
        gateway = self.read("services/ActionGateway.qml")
        self.assertIn("SidebarPolicy.openRequest(", gateway)
        self.assertIn("SidebarPolicy.openOnScreen(target, view)", gateway)
        self.assertNotIn('role === "weather"', gateway)
        self.assertIn('root.requestSidebarOpen(arg, "")', gateway)

    def test_application_scope_fallback(self):
        app = self.read("services/ApplicationService.qml")
        self.assertIn("_scopeSupport", app)
        self.assertIn('["env", "-C", String(workingDirectory), "--"]', app)

    def test_external_drag_state_lives_in_launcher(self):
        gateway = self.read("services/ActionGateway.qml")
        self.assertNotIn("externalDragActive", gateway)
        launcher_state = self.read("plugins/launcher/LauncherState.qml")
        self.assertIn("pragma Singleton", launcher_state)
        self.assertIn("property bool externalDragActive: false", launcher_state)
        self.assertIn("singleton LauncherState 1.0 LauncherState.qml", self.read("plugins/launcher/qmldir"))
        for rel in (
            "plugins/launcher/LauncherWindow.qml",
            "plugins/launcher/SpotlightAppDrag.qml",
            "plugins/launcher/SpotlightAppProvider.qml",
            "plugins/launcher/SpotlightSearchProvider.qml",
            "plugins/launcher/views/AppGridView.qml",
            "plugins/launcher/views/CaelestiaResultList.qml",
        ):
            text = self.read(rel)
            self.assertNotIn("ActionGateway.externalDragActive", text, rel)
            self.assertIn("LauncherState.externalDragActive", text, rel)
        self.assertIn("target: LauncherState", self.read("plugins/launcher/LauncherWindow.qml"))
        self.assertIn("target: LauncherState", self.read("plugins/launcher/SpotlightAppProvider.qml"))
        self.assertIn("target: LauncherState", self.read("plugins/launcher/SpotlightSearchProvider.qml"))
        self.assertIn('import ".."', self.read("plugins/launcher/views/CaelestiaResultList.qml"))

    def test_power_settings_route_is_host_capability(self):
        gateway = self.read("services/ActionGateway.qml")
        self.assertIn("function requestHostSettings(host)", gateway)
        self.assertIn('const route = host && host.settingsRouteId ? String(host.settingsRouteId) : "";', gateway)
        self.assertIn('return route !== "" ? root.requestSettingsOpen(route) : false;', gateway)
        self.assertNotIn('requestSettingsOpen("power")', gateway)
        self.assertIn("function hostRoles()", gateway)
        self.assertIn("readonly property var sessionHost", gateway)
        self.assertIn("root.sessionHost ? root.sessionHost.open(screen) === true : false", gateway)
        self.assertIn("root.settingsHost ? root.settingsHost.open(pageId || \"\") === true : false", gateway)
        self.assertNotIn("signal sessionOpenRequested", gateway)
        self.assertNotIn("signal settingsOpenRequested", gateway)
        self.assertNotIn("requestPowerSettings", gateway)
        self.assertNotIn("function launchApp", gateway)
        self.assertIn('readonly property string settingsRouteId: "power"', self.read("plugins/power/IdleBackend.qml"))
        content = self.read("plugins/sidebars/quicksettings/IdleContent.qml")
        self.assertIn("ActionGateway.requestHostSettings(panelRoot.powerHost)", content)
        self.assertNotIn("ActionGateway.requestPowerSettings()", content)
        self.assertIn('id = "power"', self.read("plugins/power/manifest.toml"))

if __name__ == "__main__":
    unittest.main()
