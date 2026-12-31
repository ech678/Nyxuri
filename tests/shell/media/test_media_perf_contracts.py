import unittest

from tests.utils import SHELL_DIR


def read_media(relative):
    return (SHELL_DIR / relative).read_text(encoding="utf-8")


class IslandMediaPerfContracts(unittest.TestCase):
    def test_cava_line_parse_builds_one_numeric_array(self):
        source = read_media("services/media/IslandVisualizerService.qml")
        self.assertIn("stdout: SplitParser", source)
        self.assertIn("const parts = String(data).split(\";\");", source)
        self.assertIn("const value = parseFloat(parts[i]);", source)
        self.assertIn("if (value === value)", source)
        self.assertIn("root.points = values;", source)
        self.assertNotIn(".map(p => parseFloat", source)
        self.assertNotIn(".filter(p => !isNaN(p))", source)
        self.assertNotIn("p.trim()", source)

    def test_lyrics_face_does_not_resync_on_player_position_ticks(self):
        source = read_media("plugins/bar/island/DiLyrics.qml")
        target_at = source.index("target: (diLyricsRoot.activePlayer instanceof QtObject)")
        block_end = source.index("\n    }", target_at)
        player_block = source[target_at:block_end]
        self.assertNotIn("onPositionChanged", player_block)
        self.assertIn("onIsPlayingChanged", player_block)
        self.assertIn("function onPositionResynced(posMs)", source)
        self.assertIn("primaryLine.syncPosition(posMs);", source)
        self.assertIn("function onActiveIndexChanged()", source)
        self.assertIn("function onLinesChanged()", source)

    def test_spectrum_skips_unchanged_levels_and_hidden_tweens(self):
        source = read_media("plugins/bar/island/DiLyricsSpectrum.qml")
        for token in (
            "if (root.signal)",
            "if (root.signal !== any)",
            "const current = root.levels;",
            "current[0] === next[0] && current[1] === next[1] && current[2] === next[2] && current[3] === next[3]",
            "root.levels = next;",
            "height: root.height",
            "enabled: root.hasSignal",
        ):
            self.assertIn(token, source)
        self.assertEqual(source.count("root.levels = [0, 0, 0, 0];"), 1)
        self.assertEqual(source.count("root.levels = next;"), 1)

    def test_lyrics_art_skips_cover_load_while_hidden(self):
        art = read_media("plugins/bar/island/DiLyricsArt.qml")
        self.assertIn("property bool mediaVisible: true", art)
        self.assertIn("source: root.mediaVisible ? root.artUrl : \"\"", art)
        face = read_media("plugins/bar/island/DiLyrics.qml")
        self.assertIn("mediaVisible: diLyricsRoot.showMediaArt", face)
        vertical = read_media("plugins/bar/island/DiLyricsVertical.qml")
        self.assertIn("mediaVisible: root.showMediaArt", vertical)

    def test_lyrics_position_lease_follows_active_consumer(self):
        source = read_media("services/media/LyricsService.qml")
        self.assertEqual(source.count("MediaService.acquirePositionTracking()"), 1)
        self.assertEqual(source.count("MediaService.releasePositionTracking()"), 2)
        self.assertIn("property bool _positionLease: false", source)
        self.assertIn("function syncPositionLease(): void", source)
        self.assertIn("root._positionLease = true;", source)
        self.assertIn("root._positionLease = false;", source)
        active_at = source.index("onActiveConsumerChanged:")
        active_block = source[active_at:source.index("readonly property bool showTranslation", active_at)]
        self.assertIn("root.syncPositionLease();", active_block)
        completed_at = source.index("Component.onCompleted:")
        completed_block = source[completed_at:source.index("Component.onDestruction:", completed_at)]
        self.assertIn("root.syncPositionLease();", completed_block)
        self.assertNotIn("MediaService.acquirePositionTracking();", completed_block)


class BarMediaPerfContracts(unittest.TestCase):
    def test_media_progress_work_gates_on_visible_rings(self):
        source = read_media("plugins/bar/widgets/media/Media.qml")
        self.assertIn("running: root.isPlaying && (root.showProgressRing || root.vertical)", source)
        self.assertIn("interval: 1000", source)
        self.assertEqual(source.count("CircularProgress {"), 2)
        self.assertIn("active: root.vertical", source)
        self.assertIn("active: root.showProgressRing", source)
        self.assertNotIn("visible: root.showProgressRing", source)

    def test_media_skips_hidden_idle_avatar_and_album_art_loads(self):
        source = read_media("plugins/bar/widgets/media/Media.qml")
        self.assertIn('source: root.idleMode === "avatar" ? AvatarService.avatarUrl : ""', source)
        self.assertIn('source: root.showAlbumArt ? root.displayedArtFilePath : ""', source)

    def test_visualizer_instantiates_only_the_active_orientation(self):
        source = read_media("plugins/bar/widgets/media/VisualizerWidget.qml")
        self.assertIn("model: root.vertical ? 0 : root.barCount", source)
        self.assertIn("model: root.vertical ? root.barCount : 0", source)
        self.assertIn("height: root.height", source)
        self.assertIn("width: root.width", source)
        self.assertEqual(source.count("if (!root.visualActive)"), 2)
        self.assertNotIn("if (!root.visualActive || root.points.length === 0)", source)
        self.assertIn("CavaProcess {", source)


if __name__ == "__main__":
    unittest.main()
