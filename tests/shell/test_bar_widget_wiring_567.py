import os
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class BarWidgetWiring567Contracts(unittest.TestCase):
    def test_ids_files_catalog_are_in_sync(self):
        ids = read("services/BarWidgetDefaults.js")
        files = read("plugins/bar/BarWidgetFiles.js")
        catalog = read("ui/BarWidgetCatalog.qml")
        for widget_id in ("networkSpeed", "leftSidebarButton", "rightSidebarButton", "updatesCount"):
            self.assertIn('"' + widget_id + '"', ids, "IDS missing " + widget_id)
            self.assertIn(widget_id, files, "BarWidgetFiles missing " + widget_id)
            self.assertIn('id: "' + widget_id + '"', catalog, "catalog missing " + widget_id)

    def test_network_speed_uses_live_services(self):
        widget = read("plugins/bar/NetworkSpeed.qml")
        for token in (
            "SystemMonitorService.network",
            "setConsumerModules(\"bar-network-speed\", [\"network\"])",
            "clearConsumer(\"bar-network-speed\")",
            "NetworkSpeedPopup",
        ):
            self.assertIn(token, widget, "NetworkSpeed missing " + token)
        popup = read("plugins/bar/NetworkSpeedPopup.qml")
        self.assertIn("NetworkService.activeNetwork", popup)
        self.assertIn("NetworkService.wifiConnected", popup)
        self.assertIn("NetworkService.signalStrength", popup)
        self.assertNotIn("Network.", popup, "legacy iNiR Network singleton reference remains")
        self.assertIn("import M3Shapes", popup)
        self.assertIn("import qs.commons.i18n", popup)

    def test_sidebar_buttons_route_through_gateway(self):
        left = read("plugins/bar/LeftSidebarButton.qml")
        self.assertIn("WidgetState.dashboardSidebarOpen", left)
        self.assertIn('ActionGateway.requestSidebarToggle("dashboard")', left)
        self.assertNotIn("ShellLayoutController", left)
        self.assertNotIn("SystemInfo.", left)
        self.assertNotIn("Booru", left)
        right = read("plugins/bar/RightSidebarButton.qml")
        self.assertIn("WidgetState.quickSettingsOpen", right)
        self.assertIn('ActionGateway.requestSidebarToggle("quicksettings")', right)
        self.assertNotIn("ShellLayoutController", right)

    def test_updates_service_and_widget(self):
        service = read("services/UpdatesService.qml")
        for token in (
            "pragma Singleton",
            "checkupdates",
            "pacman",
            "-Qu",
            "\"which\"",
            "criticalPackages",
            "updateStronglyAdvised",
            "function refresh(",
            "Component.onDestruction",
            "NYXURI_UPDATES_OFFICIAL_CMD",
        ):
            self.assertIn(token, service, "UpdatesService missing " + token)
        widget = read("plugins/bar/UpdatesCount.qml")
        self.assertIn("UpdatesService.count", widget)
        self.assertIn("UpdatesService.refresh(", widget)
        self.assertIn("UpdatesService.updateStronglyAdvised", widget)
        self.assertNotIn("Updates.", widget, "legacy Updates singleton reference remains")
        bar = read("plugins/bar/Bar.qml")
        self.assertIn('target: "updates"', bar)
        self.assertIn("UpdatesService.refresh()", bar)


if __name__ == "__main__":
    unittest.main()
