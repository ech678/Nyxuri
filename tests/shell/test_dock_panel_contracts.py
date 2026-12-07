import os
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class DockPanelContracts(unittest.TestCase):
    def test_pinned_service_backed_by_config_store(self):
        source = read("services/DockPinned.qml")
        for token in (
            "pragma Singleton",
            "ConfigService.getSection(root.sectionPath, null)",
            "ConfigService.updateSection(root.sectionPath, next)",
            "function toggle(",
            "function setPinnedIds(",
            "function normalizePinned(",
            "onSectionChanged(path, data)",
        ):
            self.assertIn(token, source, "DockPinned missing " + token)

    def test_config_bridge_serves_dock_groups(self):
        source = read("services/Config.qml")
        self.assertIn("pinnedApps: DockPinned.pinned", source)
        self.assertIn("readonly property bool monochromeIcons: false", source)
        self.assertIn("readonly property QtObject dockToPanel: QtObject", source)

    def test_widget_uses_live_services(self):
        widget = read("plugins/bar/DocktoPanel.qml")
        for token in (
            "CompositorDriver.connected",
            "CompositorDriver.focusWindow(",
            "CompositorDriver.closeWindow(",
            "ApplicationService.launchApplication(",
            "ApplicationService.launchApplicationAction(",
            "ApplicationService.findById(",
            "DockPinned.toggle(",
            "DockPinned.setPinnedIds(",
            "function toplevelFor(",
            "root.appEntryFor(",
        ):
            self.assertIn(token, widget, "DocktoPanel missing " + token)
        for legacy in ("CompositorService.", "AppSearch.", "TaskbarApps.", "ShellLayoutController"):
            self.assertNotIn(legacy, widget, "DocktoPanel legacy reference " + legacy)

    def test_registry_and_ipc(self):
        self.assertIn('"dockToPanel"', read("services/BarWidgetDefaults.js"))
        self.assertIn("dockToPanel", read("plugins/bar/BarWidgetFiles.js"))
        self.assertIn('id: "dockToPanel"', read("ui/BarWidgetCatalog.qml"))
        bar = read("plugins/bar/Bar.qml")
        self.assertIn('target: "dockToPanel"', bar)
        for function in ("function setPinned(", "function toggle("):
            self.assertIn(function, bar)


if __name__ == "__main__":
    unittest.main()
