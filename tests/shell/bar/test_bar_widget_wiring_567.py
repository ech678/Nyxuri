import os
import unittest
from tests.utils import REPO_ROOT as REPO_ROOT_PATH

REPO_ROOT = str(REPO_ROOT_PATH)
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class BarWidgetWiring567Contracts(unittest.TestCase):
    def test_ids_files_catalog_are_in_sync(self):
        ids = read("services/bar/BarWidgetDefaults.js")
        files = read("plugins/bar/common/lib/BarWidgetFiles.js")
        catalog = read("ui/BarWidgetCatalog.qml")
        for widget_id in ("networkSpeed", "leftSidebarButton", "rightSidebarButton", "updatesCount"):
            self.assertIn('"' + widget_id + '"', ids, "IDS missing " + widget_id)
            self.assertIn(widget_id, files, "BarWidgetFiles missing " + widget_id)
            self.assertIn('id: "' + widget_id + '"', catalog, "catalog missing " + widget_id)

    def test_network_speed_uses_live_services(self):
        widget = read("plugins/bar/widgets/system/NetworkSpeed.qml")
        for token in (
            "SystemMonitorService.network",
            "setConsumerModules(\"bar-network-speed\", [\"network\"])",
            "clearConsumer(\"bar-network-speed\")",
            "NetworkSpeedPopup",
        ):
            self.assertIn(token, widget, "NetworkSpeed missing " + token)
        popup = read("plugins/bar/widgets/system/NetworkSpeedPopup.qml")
        self.assertIn("NetworkService.activeNetwork", popup)
        self.assertIn("NetworkService.wifiConnected", popup)
        self.assertIn("NetworkService.signalStrength", popup)
        self.assertNotIn("Network.", popup, "legacy iNiR Network singleton reference remains")
        self.assertIn("import M3Shapes", popup)
        self.assertIn("import qs.commons.i18n", popup)

    def test_sidebar_buttons_route_through_gateway(self):
        button = read("plugins/bar/widgets/controls/SidebarButton.qml")
        self.assertIn("WidgetState.isSidebarOpen(root.sidebarId)", button)
        self.assertNotIn("WidgetState.dashboardSidebarOpen", button)
        self.assertNotIn("WidgetState.quickSettingsOpen", button)
        self.assertIn('"quicksettings" : "dashboard"', button)
        gestures = read("services/bar/BarGestureActions.js")
        self.assertIn("leftSidebarButton", gestures)
        self.assertIn("rightSidebarButton", gestures)
        self.assertNotIn("ShellLayoutController", button)
        self.assertNotIn("SystemInfo.", button)
        self.assertNotIn("Booru", button)

    def test_updates_service_and_widget(self):
        service = read("services/system/UpdatesService.qml")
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
        widget = read("plugins/bar/widgets/system/UpdatesCount.qml")
        self.assertIn("UpdatesService.count", widget)
        self.assertIn("UpdatesService.updateStronglyAdvised", widget)
        self.assertNotIn("Updates.", widget, "legacy Updates singleton reference remains")
        bar = read("plugins/bar/host/BarIpc.qml")
        self.assertIn('target: "updates"', bar)
        self.assertIn("UpdatesService.refresh()", bar)


if __name__ == "__main__":
    unittest.main()
