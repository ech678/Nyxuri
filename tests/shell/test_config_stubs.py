import os
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class ConfigStubContracts(unittest.TestCase):
    def test_dead_stubs_removed(self):
        config = read("services/PersonalizationConfig.qml")
        self.assertNotIn("islandLayoutMigrated", config)
        self.assertNotIn("barLayoutAllowedIds", config)
        self.assertIn("root.barConfigs = root.normalizeBarConfigs(bar.configs);", config)

    def test_spotlight_grid_columns_wired(self):
        grid = read("plugins/launcher/SpotlightAppGrid.qml")
        self.assertIn("PersonalizationConfig.spotlightGridColumns", grid)
        self.assertIn("Math.floor(width / style.appGridCellWidth)", grid)
        panel = read("plugins/launcher/SpotlightResultsPanel.qml")
        self.assertIn("readonly property int appGridColumns: appGrid.columns", panel)
        page = read("plugins/launcher/SpotlightPage.qml")
        self.assertIn("setSpotlightGridColumns", page)
        self.assertIn('I18n.tr("Grid columns")', page)
        host = read("plugins/launcher/LauncherHost.qml")
        self.assertIn("function gridState(", host)
        self.assertIn("appGridColumns", host)

    def test_hot_corner_actions_have_settings_and_dispatch(self):
        page = read("plugins/bar/BarAppearanceSection.qml")
        for token in (
            "hotCornerActionOptions",
            "hotCornerIds",
            "PersonalizationConfig.setHotCornerAction(modelData",
            'I18n.tr("Hot corners")',
        ):
            self.assertIn(token, page, "hot corner settings missing " + token)
        shell = read("shell.qml")
        self.assertIn('action === "overview"', shell)
        self.assertIn("ActionGateway.requestSidebarOpenOnScreen(target[0], target[1], screenName)", shell)
        config = read("services/PersonalizationConfig.qml")
        self.assertIn("readonly property var hotCornerActionIds", config)
        self.assertIn("function setHotCornerAction(corner, action)", config)

    def test_recording_directories_consumed(self):
        ui = read("services/UiPreferences.qml")
        for key in ("recordingVideoDirectory", "recordingGifDirectory", "recordingMicrophoneDirectory", "recordingSystemAudioDirectory"):
            self.assertIn(key, ui)
        self.assertIn("UiPreferences.recordingVideoDirectory", read("services/RecordingService.qml"))
        self.assertIn("UiPreferences.recordingGifDirectory", read("services/RecordingService.qml"))
        self.assertIn("UiPreferences.recordingMicrophoneDirectory", read("services/AudioRecordingService.qml"))
        self.assertIn("UiPreferences.recordingSystemAudioDirectory", read("services/AudioRecordingService.qml"))
        self.assertIn("recordingVideoDirectory", read("plugins/bar/island/IslandPage.qml"))

    def test_lyrics_axes_consumed(self):
        config = read("services/PersonalizationConfig.qml")
        for key in ("islandShowLyrics", "lyricMediaFaceEnabled", "lyricShowTranslation", "lyricOffsetMs", "lyricFontSize", "lyricAlbumArtTint"):
            self.assertIn("property", config)
            self.assertIn(key, config)
        self.assertIn("islandShowLyrics", read("plugins/bar/DynamicIsland.qml"))
        self.assertIn("lyricMediaFaceEnabled", read("plugins/bar/DynamicIsland.qml"))
        self.assertIn("lyricShowTranslation", read("plugins/bar/DiLyrics.qml"))
        self.assertIn("lyricOffsetMs", read("services/LyricsService.qml"))
        self.assertIn("lyricFontSize", read("plugins/bar/island/IslandPage.qml"))
        self.assertIn("lyricAlbumArtTint", read("plugins/bar/DiLyrics.qml"))


if __name__ == "__main__":
    unittest.main()
