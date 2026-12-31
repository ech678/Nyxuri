import os
import unittest
from tests.utils import REPO_ROOT as REPO_ROOT_PATH

REPO_ROOT = str(REPO_ROOT_PATH)
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class DockPanelContracts(unittest.TestCase):
    def test_pinned_service_backed_by_config_store(self):
        source = read("services/shell/DockPinned.qml")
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

    def test_config_bridge_removed_for_dock(self):
        self.assertFalse(os.path.exists(os.path.join(SHELL, "services", "Config.qml")))
        widget = read("plugins/bar/widgets/compositor/DocktoPanel.qml")
        self.assertNotIn("monochromeIcons", widget)
        self.assertNotIn("Desaturate", widget)

    def test_widget_uses_live_services(self):
        widget = read("plugins/bar/widgets/compositor/DocktoPanel.qml")
        for token in (
            "CompositorDriver.available",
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
        self.assertIn('"dockToPanel"', read("services/bar/BarWidgetDefaults.js"))
        self.assertIn("dockToPanel", read("plugins/bar/common/lib/BarWidgetFiles.js"))
        self.assertIn('id: "dockToPanel"', read("ui/BarWidgetCatalog.qml"))
        bar = read("plugins/bar/host/BarIpc.qml")
        self.assertIn('target: "dockToPanel"', bar)
        for function in ("function setPinned(", "function toggle("):
            self.assertIn(function, bar)


if __name__ == "__main__":
    unittest.main()
