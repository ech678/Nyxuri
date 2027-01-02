import base64
import importlib.util
import io
import json
import os
import sys
import unittest
from contextlib import redirect_stdout
from tests.shell._pc import read_personalization
from tests.utils import REPO_ROOT as REPO_ROOT_PATH

REPO_ROOT = str(REPO_ROOT_PATH)
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    full = os.path.join(SHELL, relative)
    if full.endswith("PersonalizationConfig.qml"):
        return read_personalization(full)
    with open(full, "r", encoding="utf-8") as handle:
        return handle.read()


def load_kugou_module():
    path = os.path.join(SHELL, "scripts", "media", "kugou_lyrics.py")
    spec = importlib.util.spec_from_file_location("kugou_lyrics_under_test", path)
    mod = importlib.util.module_from_spec(spec)
    sys.modules["kugou_lyrics_under_test"] = mod
    spec.loader.exec_module(mod)
    return mod


class LyricsServiceContracts(unittest.TestCase):
    def test_service_backend_and_parsing(self):
        source = read("services/media/LyricsService.qml")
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
            "lyricSecondaryMode",
            "activeSecondaryText",
            "activeRomaji",
            "activeWords",
            "cleanSecondary(",
            "function resync(",
            "function reanchor(",
            "boundaryTimer",
            "readPositionTimer",
            "playerLostTimer",
            "positionResynced",
        ):
            self.assertIn(token, source, "LyricsService missing " + token)

    def test_lyrics_service_holds_state_briefly_on_player_handoff(self):
        source = read("services/media/LyricsService.qml")
        self.assertIn("id: playerLostTimer", source)
        self.assertIn("if (root.state === \"ready\" || root.state === \"loading\")", source)
        self.assertIn("playerLostTimer.restart();", source)
        self.assertIn("playerLostTimer.stop();", source)
        self.assertIn("if (!root.player() && root.state !== \"idle\")", source)

    def test_media_palette_guards_inline_data_uri_covers(self):
        source = read("services/media/MediaPalette.qml")
        for token in (
            "function _isDataUri(url)",
            "function _requestKeyFor(url)",
            "property string _pendingArtKey",
            "if (_isDataUri(nextUrl))",
            "if (!wasResolving || root._pendingArtUrl === \"\")",
        ):
            self.assertIn(token, source, "MediaPalette missing " + token)

    def test_lyrics_service_skips_metadata_before_advancing_translation_index(self):
        source = read("services/media/LyricsService.qml")
        self.assertNotIn('if (line.startsWith("["))\n                    translationIndex += 1;', source)
        self.assertIn("timestamps.length === 0", source)

    def test_kugou_separates_romaji_and_translation_blocks(self):
        mod = load_kugou_module()
        # Put type=0 (romaji) BEFORE type=1 (translation) to verify block.type routing.
        lang_payload = {
            "content": [
                {
                    "type": 0,
                    "lyricContent": [["ko ", "n ", "ni ", "chi ", "wa"], ["sa ", "yo ", "na ", "ra"]],
                },
                {
                    "type": 1,
                    "lyricContent": [["你好"], ["再见"]],
                },
            ]
        }
        b64 = base64.b64encode(json.dumps(lang_payload, ensure_ascii=False).encode("utf-8")).decode("ascii")
        sample_krc = (
            "[ar:Artist]\n"
            "[ti:Song]\n"
            f"[language:{b64}]\n"
            "[0,1000]<0,500,0>こ<500,500,0>んにちは\n"
            "[1000,1000]<0,500,0>さ<500,500,0>よなら\n"
        )
        trans_lines, romaji_lines = mod.decode_language_tracks(sample_krc)
        self.assertEqual(trans_lines, ["你好", "再见"])
        self.assertEqual(romaji_lines, ["ko n ni chi wa", "sa yo na ra"])
        self.assertEqual(mod.translation_kind(sample_krc), "cjk")

        buf = io.StringIO()
        with redirect_stdout(buf):
            mod.emit(sample_krc, "kugou", True, "cjk")
        emitted = json.loads(buf.getvalue())
        self.assertEqual(emitted["translationLines"], ["你好", "再见"])
        self.assertEqual(emitted["romajiLines"], ["ko n ni chi wa", "sa yo na ra"])

        # Romaji-only track must still emit romajiLines instead of dropping them.
        romaji_only_payload = {
            "content": [{"type": 0, "lyricContent": [["a ", "ri ", "ga ", "to"]]}]
        }
        b64_romaji = base64.b64encode(json.dumps(romaji_only_payload).encode("utf-8")).decode("ascii")
        romaji_krc = f"[language:{b64_romaji}]\n[0,1000]<0,500,0>ありがとう\n"
        buf2 = io.StringIO()
        with redirect_stdout(buf2):
            mod.emit(romaji_krc, "kugou", True, mod.translation_kind(romaji_krc))
        emitted2 = json.loads(buf2.getvalue())
        self.assertEqual(emitted2["translation"], "romaji")
        self.assertEqual(emitted2["translationLines"], [])
        self.assertEqual(emitted2["romajiLines"], ["a ri ga to"])

    def test_config_axes_and_persistence(self):
        source = read("services/PersonalizationConfig.qml")
        for token in (
            "property bool islandShowLyrics",
            "function setIslandShowLyrics(",
            '"islandShowLyrics": root.islandShowLyrics',
            "root.islandShowLyrics = theme.islandShowLyrics !== false",
            "lyricSecondaryMode",
            "lyricMediaFaceEnabled",
        ):
            self.assertIn(token, source, "lyrics config missing " + token)
        for stale in ("islandShowMediaArt", "islandLyricsAutoSwitch",
                      "islandLyricsKeepClock", "islandLyricsMaxWidth",
                      "islandLyricsWidthMode", "islandLyricsKaraoke",
                      "islandLyricsVisualizer"):
            self.assertNotIn(stale, source, "stale lyrics alias returned: " + stale)

    def test_island_lyrics_face_with_optional_media_icon(self):
        self.assertFalse(
            os.path.exists(os.path.join(SHELL, "plugins/bar/island/DiMedia.qml")),
            "DiMedia.qml should be removed when keeping only the lyrics face",
        )
        island = read("plugins/bar/island/DynamicIsland.qml")
        for token in (
            'id: "lyrics"',
            "DiLyrics",
            "LyricsService",
            "function lyricsState(",
            'method === "lyrics"',
            "hasLyricsFace",
        ):
            self.assertIn(token, island, "island lyrics wiring missing " + token)
        face = read("plugins/bar/island/DiLyrics.qml")
        self.assertIn("LyricsService.displayText", face)
        self.assertIn("LyricsService.activeTranslation", face)
        self.assertIn("lyricAlbumArtTint", face)
        self.assertIn('di.option("showMediaArt")', face)
        self.assertIn("visible: diLyricsRoot.showMediaArt", face)
        self.assertIn("di.activePlayer?.trackArtUrl", face)
        # Modular refactor & font-crispness contracts: no whole-tree OpacityMask FBO over text.
        face_code = "\n".join(l for l in face.splitlines() if not l.lstrip().startswith("//"))
        self.assertNotIn("OpacityMask {", face_code)
        self.assertNotIn("layer.enabled: true", face_code)
        line_src = read("plugins/bar/island/DiLyricsLine.qml")
        line_code = "\n".join(l for l in line_src.splitlines() if not l.lstrip().startswith("//"))
        self.assertNotIn("OpacityMask {", line_code)
        self.assertNotIn("layer.enabled: true", line_code)
        self.assertIn("MediaPalette.extract", face)
        self.assertIn("CoverScheme {", face)
        self.assertIn("ColorUtils.ensureReadable", face)
        for subcomponent in (
            "DiLyricsLine.qml",
            "DiLyricsArt.qml",
            "DiLyricsSpectrum.qml",
            "DiLyricsVertical.qml",
        ):
            self.assertTrue(
                os.path.isfile(os.path.join(SHELL, "plugins", "bar", "island", subcomponent)),
                "Missing refactored component " + subcomponent,
            )

    def test_island_configurable_width_and_loading_hold(self):
        island = read("plugins/bar/island/DynamicIsland.qml")
        self.assertIn('root.option("lyricsMaxWidth")', island)
        self.assertIn('root.option("lyricsWidthMode")', island)
        self.assertIn("lyricsLoadingHold", island)
        defaults = read("services/bar/BarWidgetDefaults.js")
        for key in ("lyricsMaxWidth", "lyricsWidthMode", "lyricsLayout", "lyricsKaraoke", "lyricsVisualizer"):
            self.assertIn(key, defaults, "BarWidgetDefaults island missing " + key)
        self.assertIn("capsuleThickness", island)
        line_src = read("plugins/bar/island/DiLyricsLine.qml")
        self.assertIn("currentPageWidth", line_src)
        spec_src = read("plugins/bar/island/DiLyricsSpectrum.qml")
        self.assertIn("visible: root.hasSignal", spec_src)

    def test_lyrics_service_active_consumer_follows_island_lyrics(self):
        lyrics = read("services/media/LyricsService.qml")
        self.assertIn("PersonalizationConfig.islandInLayout && PersonalizationConfig.islandShowLyrics", lyrics)

    def test_lyrics_service_adopts_metadata_before_ready_and_bounds_cache(self):
        source = read("services/media/LyricsService.qml")
        adopt = source[source.index("function adopt("):source.index("function reportError(")]
        fields = (
            "root.lines = parsed.lines;",
            'root.source = String(source || "");',
            "root.matched = matched === true;",
            'root.translationKind = String(translationKind || "none");',
            "root.trackKey = trackKey;",
            'root.errorMessage = "";',
            'root.state = "ready";',
        )
        positions = []
        for field in fields:
            self.assertIn(field, adopt)
            positions.append(adopt.index(field))
        self.assertEqual(positions, sorted(positions))
        cache_write = source.index("root.cache[key] = {")
        cache_trim = source.index("const cachedKeys = Object.keys(root.cache);")
        adopt_call = source.index("root.adopt(key, parsed, document.source, document.matched === true, document.translation);")
        self.assertLess(cache_write, cache_trim)
        self.assertLess(cache_trim, adopt_call)
        self.assertIn("if (cachedKeys.length > 32) {", source)
        self.assertIn("for (let i = 0; i < cachedKeys.length - 32; i += 1)", source)
        self.assertIn("delete root.cache[cachedKeys[i]];", source)

    def test_di_lyrics_vertical_loader_preserves_bindings(self):
        face = read("plugins/bar/island/DiLyrics.qml")
        loader_at = face.index("sourceComponent: verticalLyricsComponent")
        component_at = face.index("id: verticalLyricsComponent")
        vertical_at = face.index("DiLyricsVertical {")
        self.assertLess(loader_at, component_at)
        self.assertLess(component_at, vertical_at)
        loader_block = face[face.index("Loader {"):face.index("Component {", loader_at)]
        for token in ("anchors.fill: parent", "active: di.vertical", "visible: di.vertical"):
            self.assertIn(token, loader_block)
        self.assertIn("visible: !di.vertical", face)
        vertical_block = face[vertical_at:face.index("id: horizontalFace", vertical_at)]
        for binding in (
            "anchors.fill: parent",
            "di: diLyricsRoot.di",
            "lyricText: diLyricsRoot.mainLyricText",
            "artUrl: diLyricsRoot.artUrl",
            "showMediaArt: diLyricsRoot.showMediaArt",
            "isPlaying: diLyricsRoot.isPlaying",
            "lyricColor: diLyricsRoot.lyricColor",
            "accentColor: diLyricsRoot.accentColor",
        ):
            self.assertIn(binding, vertical_block)

    def test_di_lyrics_line_caches_word_and_page_widths(self):
        line = read("plugins/bar/island/DiLyricsLine.qml")
        for token in (
            "property var _wordMetrics: ({})",
            "property var _pageWidths: ({})",
            "function wordPageMetrics(page): var",
            'const key = root._lineKey + "/" + page.first;',
            "root._wordMetrics[key] = prefixes;",
            "const metrics = wordPageMetrics(page);",
            "const beforePx = metrics[offset] ?? 0;",
            "const targetPx = Math.min(root.maxPageWidth, metrics[offset + 1] ?? 0);",
            "let pageWidth = root._pageWidths[pageId];",
            "root._pageWidths[pageId] = pageWidth;",
            "turnTo(pageId, page.text, pageWidth, false);",
        ):
            self.assertIn(token, line)
        self.assertEqual(line.count("root._wordMetrics = ({});"), 2)
        self.assertEqual(line.count("root._pageWidths = ({});"), 2)
        self.assertNotIn('list.slice(page.first, idx).map(w => w.text).join("")', line)
        self.assertNotIn("widthOf(sungText)", line)

    def test_di_lyrics_spectrum_samples_levels_once_per_update(self):
        spec = read("plugins/bar/island/DiLyricsSpectrum.qml")
        for token in (
            "property var levels: [0, 0, 0, 0]",
            "property bool signal: false",
            "readonly property bool hasSignal: root._acquired && IslandVisualizerService.cavaAvailable && root.signal",
            "function applyPoints(points): void",
            "root.applyPoints(IslandVisualizerService.points)",
            "root.applyPoints([])",
            "return root.levels[index] ?? 0;",
            "function syncLease(): void",
            "function onPointsChanged()",
            "ServiceRef {",
            "service: IslandVisualizerService",
            "active: root.active",
        ):
            self.assertIn(token, spec)
        self.assertEqual(spec.count("function applyPoints(points): void"), 1)
        self.assertEqual(spec.count("Math.floor((i + 0.5) * points.length / 4)"), 1)
        self.assertEqual(spec.count("root.applyPoints(IslandVisualizerService.points)"), 2)
        self.assertEqual(spec.count("root.applyPoints([])"), 2)
        self.assertNotIn("root.points", spec)
        self.assertNotIn("some(p => Number(p) > 0)", spec)

    def test_bar_lyrics_ipc(self):
        bar = read("plugins/bar/host/BarIpc.qml")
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
            "lyricSecondaryMode",
            "lyricsMaxWidth",
            "lyricsWidthMode",
            "lyricsKaraoke",
            "lyricsVisualizer",
        ):
            self.assertIn(token, core, "island lyrics settings missing " + token)
        for obsolete in ("Media face mode", "showMediaFace", "mediaAutoSwitch", "showMediaControls", "visualizerStyle"):
            self.assertNotIn(obsolete, core, "obsolete media face setting residue: " + obsolete)


if __name__ == "__main__":
    unittest.main()
