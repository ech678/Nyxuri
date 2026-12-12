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
            "property bool lyricMediaFaceEnabled",
            "readonly property bool islandShowMediaFace",
            "function setIslandShowLyrics(",
            "function setLyricMediaFaceEnabled(",
            "function setIslandShowMediaFace(",
            '"islandShowLyrics": root.islandShowLyrics',
            '"lyricMediaFaceEnabled": root.lyricMediaFaceEnabled',
            "root.islandShowLyrics = theme.islandShowLyrics === true",
            "root.lyricMediaFaceEnabled = theme.lyricMediaFaceEnabled === true",
        ):
            self.assertIn(token, source, "lyrics config missing " + token)

    def test_island_lyrics_face(self):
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
        self.assertNotIn(
            '!(root.hasMedia && root.option("showMediaFace"))',
            island,
            "lyrics face must not be suppressed by showMediaFace",
        )
        face = read("plugins/bar/DiLyrics.qml")
        self.assertIn("LyricsService.displayText", face)
        self.assertIn("LyricsService.activeTranslation", face)
        self.assertIn("lyricAlbumArtTint", face)

    def test_media_face_lyric_line(self):
        media = read("plugins/bar/DiMedia.qml")
        self.assertIn("PersonalizationConfig.lyricMediaFaceEnabled && LyricsService.ready", media)
        self.assertIn("LyricsService.displayText", media)
        island = read("plugins/bar/DynamicIsland.qml")
        self.assertIn("lyricMediaFaceEnabled && LyricsService.ready", island)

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
            "Media face mode",
            "showMediaFace",
            "mediaAutoSwitch",
            "lyricsAutoSwitch",
            "preferredMediaFace",
            "Lyrics display",
            "islandShowLyrics",
            "lyricMediaFaceEnabled",
            "lyricSources",
            "lyricShowTranslation",
            "lyricAlbumArtTint",
            "lyricOffsetMs",
            "lyricFontSize",
        ):
            self.assertIn(token, core, "island lyrics settings missing " + token)


if __name__ == "__main__":
    unittest.main()
