import os
import unittest
from tests.utils import REPO_ROOT as REPO_ROOT_PATH

REPO_ROOT = str(REPO_ROOT_PATH)
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class PairingSubpageContracts(unittest.TestCase):
    def test_pairing_page_load_blockers_fixed(self):
        page = read("plugins/settings/pages/BluetoothPairingPage.qml")
        self.assertNotIn("disabled: !rowPress.enabled", page)
        self.assertIn("enabled: rowPress.enabled", page)
        self.assertEqual(page.count("Connections {"), 1)
        self.assertLess(page.find("Item {\n        anchors.fill: parent"), page.find("Connections {"),
                        "Connections must stay wrapped out of the NexusPageBase default property")
        self.assertEqual(page.count("target: BluetoothService"), 1)

    def test_connected_devices_routes_pairing_subpage(self):
        devices = read("plugins/settings/pages/ConnectedDevicesPage.qml")
        self.assertIn("function openSection(section)", devices)
        self.assertIn('root.currentView = "pairing"', devices)
        self.assertIn("SettingsPageHost {", devices)
        self.assertIn("subpageLoaded", devices)
        settings = read("plugins/settings/SettingsHost.qml")
        self.assertIn("subpage: item && item.subpageLoaded", settings)
        self.assertIn("function state(): string", settings)


if __name__ == "__main__":
    unittest.main()
