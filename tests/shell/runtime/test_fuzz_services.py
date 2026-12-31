import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

ROOT = REPO_ROOT
SHELL = ROOT / "shell"


class RuntimeServicesRegressionTest(unittest.TestCase):
    def read(self, relative):
        return (SHELL / relative).read_text(encoding="utf-8")

    def test_notification_history_keeps_live_in_scope(self):
        source = (SHELL / "services" / "NotificationService.qml").read_text(encoding="utf-8")
        loaded = source[source.index("id: notifFileView"):]
        loaded = loaded[:loaded.index("onLoadFailed:")]
        live_at = loaded.index("const live = root.list.filter")
        try_at = loaded.index("try {")
        self.assertLess(live_at, try_at)
        self.assertIn("root.list = live;", loaded)

    def test_services_timeout_and_generation_guards(self):
        updates = self.read("services/system/UpdatesService.qml")
        self.assertIn("_generation", updates)
        self.assertIn("root._generation += 1", updates)
        plugin = self.read("services/PluginRegistry.qml")
        self.assertIn("_scanTimedOut", plugin)
        weather = self.read("services/weather/WeatherBackend.qml")
        self.assertIn("requestEpoch", weather)
        self.assertIn("pendingRefresh", weather)
        self.assertIn("forecastLocationKey", weather)

    def test_runtime_plugin_and_command_guards(self):
        custom = self.read("services/bar/BarCustomCommandService.qml")
        self.assertIn("CommandRunner.run(", custom)
        self.assertIn("timeoutMs: 10000", custom)
        runner = self.read("services/CommandRunner.qml")
        self.assertIn("watchdog", runner)
        self.assertIn("onExited", runner)
        bluetooth = self.read("services/net/BluetoothPairingAgent.qml")
        self.assertIn("_probeInFlight", bluetooth)
        self.assertIn("_startAfterProbe", bluetooth)
        self.assertIn("/[\\r\\n]/.test(pin)", bluetooth)
        umbriel = self.read("plugins/umbriel/Driver.qml")
        self.assertIn("function finishUmbrielRequest(exitCode)", umbriel)
        niri = self.read("plugins/niri/Driver.qml")
        self.assertIn("effectsCheckProc.linkTarget.indexOf(\"effects_eyecare.kdl\") >= 0", niri)

    def test_theme_and_ui_preferences_guards(self):
        icon_theme = self.read("services/theme/IconThemeService.qml")
        self.assertIn("if (themeName === name)", icon_theme)
        prefs = self.read("services/UiPreferences.qml")
        self.assertIn("root.systemThemeLastError = \"\"", prefs)




if __name__ == "__main__":
    unittest.main()
