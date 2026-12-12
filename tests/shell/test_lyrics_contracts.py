import os
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class LyricsServiceContracts(unittest.TestCase):
    def test_service_backend_and_parsing(self):
        source = read("services/LyricsService.qml")
        for token in (
            "pragma Singleton",
            "NYXURI_LYRICS_SCRIPT",
            "kugou_lyrics.py",
            "function parseLines(",
            "function updateActiveIndex(",
            "function sync(",
            "function refresh(",
            "function fetch(",
            "activeConsumer",
            "fetchTimeout",
            "Component.onDestruction",
            "MediaService.acquirePositionTracking()",
            "lyricOffsetMs",
            "lyricShowTranslation",
        ):
            self.assertIn(token, source, "LyricsService missing " + token)

    def test_config_axes_and_persistence(self):
        source = read("services/PersonalizationConfig.qml")
        for token in (
            "property bool islandShowLyrics",
            "readonly property bool islandShowMediaArt",
            "readonly property bool islandLyricsAutoSwitch",
            "readonly property bool islandLyricsKeepClock",
            "function setIslandShowLyrics(",
            "function setIslandShowMediaArt(",
            '"islandShowLyrics": root.islandShowLyrics',
            "root.islandShowLyrics = theme.islandShowLyrics === true",
        ):
            self.assertIn(token, source, "lyrics config missing " + token)

    def test_island_lyrics_face_with_optional_media_icon(self):
        self.assertFalse(
            os.path.exists(os.path.join(SHELL, "plugins/bar/DiMedia.qml")),
            "DiMedia.qml should be removed when keeping only the lyrics face",
        )
        island = read("plugins/bar/DynamicIsland.qml")
        for token in (
            'id: "lyrics"',
            "DiLyrics",
            "LyricsService",
            "function lyricsState(",
            'method === "lyrics"',
            "hasLyricsFace",
        ):
            self.assertIn(token, island, "island lyrics wiring missing " + token)
        face = read("plugins/bar/DiLyrics.qml")
        self.assertIn("LyricsService.displayText", face)
        self.assertIn("LyricsService.activeTranslation", face)
        self.assertIn("lyricAlbumArtTint", face)
        self.assertIn('di.option("showMediaArt")', face)
        self.assertIn("visible: diLyricsRoot.showMediaArt", face)
        self.assertIn("di.activePlayer?.trackArtUrl", face)

    def test_lyrics_service_active_consumer_follows_island_lyrics(self):
        lyrics = read("services/LyricsService.qml")
        self.assertIn("PersonalizationConfig.islandInLayout && PersonalizationConfig.islandShowLyrics", lyrics)

    def test_bar_lyrics_ipc(self):
        bar = read("plugins/bar/Bar.qml")
        for token in (
            'target: "lyrics"',
            "function status(): string",
            "function refresh(): string",
            "function setEnabled(",
            "function mediaLine(",
            "function setSource(",
            "function setTranslation(",
            "function offset(",
        ):
            self.assertIn(token, bar, "bar lyrics IPC missing " + token)

    def test_island_settings_lyrics_section(self):
        page = read("plugins/bar/island/IslandPage.qml")
        opts = read("plugins/bar/options/IslandOptions.qml")
        core = read("plugins/bar/options/IslandCoreSection.qml")
        self.assertIn("IslandCoreSection {", page)
        self.assertIn("IslandCoreSection {", opts)
        for token in (
            "Lyrics face mode",
            "lyricsAutoSwitch",
            "Show media icon",
            "showMediaArt",
            "Keep clock in lyrics face",
            "lyricsKeepClock",
            "islandShowLyrics",
            "lyricSources",
            "lyricShowTranslation",
            "lyricAlbumArtTint",
            "lyricOffsetMs",
            "lyricFontSize",
        ):
            self.assertIn(token, core, "island lyrics settings missing " + token)
        for obsolete in ("Media face mode", "showMediaFace", "mediaAutoSwitch", "showMediaControls", "visualizerStyle"):
            self.assertNotIn(obsolete, core, "obsolete media face setting residue: " + obsolete)


if __name__ == "__main__":
    unittest.main()
