import os
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class NotificationGrowthContracts(unittest.TestCase):
    def test_notification_growth_wiring(self):
        notifs = read("plugins/bar/DiNotifs.qml")
        for token in (
            "RailGrowthPopup",
            "NotificationGrowthPopup",
            "notificationGrowthRequested",
            "notificationGrowthShowTimer",
            "notificationGrowthHideTimer",
        ):
            self.assertIn(token, notifs, "DiNotifs missing " + token)
        island = read("plugins/bar/DynamicIsland.qml")
        self.assertIn("property bool notificationGrowthRequested", island)
        self.assertIn('method === "notificationGrowth"', island)
        bar = read("plugins/bar/Bar.qml")
        self.assertIn("function notificationGrowth(", bar)
        content = read("plugins/bar/NotificationGrowthPopup.qml")
        for token in ("NotificationService.dismissPopup", "NotificationService.invokeDefaultAction", "summary", "body"):
            self.assertIn(token, content, "NotificationGrowthPopup missing " + token)


if __name__ == "__main__":
    unittest.main()
