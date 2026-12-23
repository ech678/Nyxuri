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
        self.assertIn('String(view || "") === "drawer" ? "info"', sidebar)

    def test_gateway_weather_and_sidebar_alias_routing(self):
        gateway = self.read("services/ActionGateway.qml")
        self.assertIn('role === "weather"', gateway)
        self.assertIn('root.requestSidebarOpen(arg, "")', gateway)

    def test_application_scope_fallback(self):
        app = self.read("services/ApplicationService.qml")
        self.assertIn("_scopeSupport", app)
        self.assertIn('["env", "-C", String(workingDirectory), "--"]', app)

if __name__ == "__main__":
    unittest.main()
