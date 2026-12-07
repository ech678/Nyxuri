import os
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class RailGrowthContracts(unittest.TestCase):
    def test_growth_popup_infrastructure(self):
        popup = read("plugins/bar/RailGrowthPopup.qml")
        for token in (
            "PopupWindow",
            "anchorItem",
            "contentComponent",
            "presented",
            "Edges.Right",
            "Edges.Left",
            "implicitWidth",
            "implicitHeight",
        ):
            self.assertIn(token, popup, "RailGrowthPopup missing " + token)

    def test_active_window_hover_popup(self):
        widget = read("plugins/bar/ActiveWindow.qml")
        for token in (
            "HoverHandler",
            "windowShowTimer",
            "windowHideTimer",
            "RailGrowthPopup",
            "GlobalStates.railWindowPopupOpen",
            "root.vertical && mouse.button === Qt.LeftButton",
        ):
            self.assertIn(token, widget, "ActiveWindow missing " + token)
        content = read("plugins/bar/ActiveWindowPopup.qml")
        self.assertIn("CompositorDriver.focusedWindow", content)
        self.assertIn("CompositorDriver.closeWindow", content)

    def test_media_widget_rail_popup(self):
        media = read("plugins/bar/Media.qml")
        for token in (
            "railMediaPopupVisible",
            "RailGrowthPopup",
            "GlobalStates.railMediaPopupOpen",
            "onEntered:",
            "onExited:",
            "BarMediaPopup",
        ):
            self.assertIn(token, media, "Media missing " + token)

    def test_island_media_growth(self):
        island = read("plugins/bar/DynamicIsland.qml")
        for token in (
            "mediaGrowthRequested",
            'method === "mediaGrowth"',
            "badgesColumn",
            "root.badgeProviders.length > 0 && root.vertical",
        ):
            self.assertIn(token, island, "island growth missing " + token)
        media = read("plugins/bar/DiMedia.qml")
        for token in ("RailGrowthPopup", "IslandMediaGrowthPopup", "mediaGrowthShowTimer", "onMediaGrowthRequestedChanged"):
            self.assertIn(token, media, "DiMedia growth missing " + token)
        content = read("plugins/bar/IslandMediaGrowthPopup.qml")
        for token in ("Visualizer", "playPause", "trackTitle", "trackArtist", "skip_next", "skip_previous"):
            self.assertIn(token, content, "island media growth content missing " + token)
        bar = read("plugins/bar/Bar.qml")
        self.assertIn("function mediaGrowth(", bar)


if __name__ == "__main__":
    unittest.main()
