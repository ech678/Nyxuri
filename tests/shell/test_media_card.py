"""Contract and offscreen Qt6 runtime tests for the M3 Expressive MediaPlayerCard."""

from __future__ import annotations

import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
SHELL = REPO_ROOT / "shell"
QUICKSETTINGS = SHELL / "plugins" / "sidebars" / "quicksettings"
QML_RUNNER = Path("/usr/lib/qt6/bin/qml")


def _setup_mock_qs_imports(root: Path) -> Path:
    """Create minimal qs.commons + qs.commons.i18n import tree for offscreen qml."""
    imports = root / "imports"
    commons = imports / "qs" / "commons"
    i18n = commons / "i18n"
    i18n.mkdir(parents=True)
    (imports / "qs" / "qmldir").write_text("module qs\n", encoding="utf-8")
    (commons / "qmldir").write_text(
        "module qs.commons\nsingleton Appearance 1.0 Appearance.qml\n",
        encoding="utf-8",
    )
    (commons / "Appearance.qml").write_text(
        "pragma Singleton\nimport QtQuick\nQtObject {\n"
        "  readonly property bool animationsEnabled: true\n"
        "  readonly property QtObject colors: QtObject {\n"
        "    readonly property color colPrimary: '#88d0ec'\n"
        "  }\n"
        "  readonly property QtObject rounding: QtObject {\n"
        "    readonly property int small: 8\n"
        "  }\n"
        "  function applyAlpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a); }\n"
        "}\n",
        encoding="utf-8",
    )
    (i18n / "qmldir").write_text(
        "module qs.commons.i18n\nsingleton I18n 1.0 I18n.qml\n",
        encoding="utf-8",
    )
    (i18n / "I18n.qml").write_text(
        "pragma Singleton\nimport QtQuick\nQtObject { function tr(s) { return s; } }\n",
        encoding="utf-8",
    )
    return imports


class TestMediaCardContracts(unittest.TestCase):

    def test_expressive_card_files_follow_design_tokens(self):
        for name in ("SquigglyProgress.qml", "MediaSeekBar.qml", "MediaPlayerCard.qml"):
            src = (QUICKSETTINGS / name).read_text(encoding="utf-8")
            self.assertNotRegex(src, r"(?:font\.)?pixelSize:\s*\d", f"{name} has literal pixelSize")
            self.assertNotIn("MaterialSplitSlider", src, f"{name} still references MaterialSplitSlider")

    def test_media_card_wires_sidebar_close_and_active_player(self):
        card = (QUICKSETTINGS / "MediaPlayerCard.qml").read_text(encoding="utf-8")
        sidebar = (QUICKSETTINGS / "QuickSettingsSidebar.qml").read_text(encoding="utf-8")
        floating_surface = (SHELL / "plugins" / "sidebars" / "common" / "FloatingCardSurface.qml").read_text(encoding="utf-8")
        squiggly = (QUICKSETTINGS / "SquigglyProgress.qml").read_text(encoding="utf-8")
        self.assertIn("MediaService.active ?? null", card)
        self.assertNotIn("primaryPlayer", card)
        self.assertIn("function closeOutputs()", card)
        self.assertIn("mediaCard.closeOutputs()", sidebar)
        self.assertIn("cardRadius: mediaSurface.cardRadius / root.uiScale", sidebar)
        self.assertIn("borderWidth: mediaCard.hasReadyArt ? 0 : 1", sidebar)
        self.assertIn("blurEnabled: !mediaCard.hasReadyArt", sidebar)
        self.assertIn('surfaceColor: mediaCard.hasReadyArt ? "transparent"', sidebar)
        self.assertIn("activeTracking: root.contentOperational\n", sidebar)
        self.assertIn("VolumeService.outputDevices", card)
        self.assertIn("MediaSeekBar {", card)
        self.assertIn("property real cardRadius:", card)
        self.assertIn("fill: 1", card)
        self.assertIn("iconFill: 1", card)
        self.assertIn("layer.samples: 4", card)
        self.assertIn("layer.smooth: true", card)
        self.assertIn("antialiasing: true", card)
        self.assertIn("antialiasing: true", floating_surface)
        self.assertIn("Canvas {", squiggly)
        self.assertIn("NumberAnimation {", squiggly)
        self.assertIn("antialiasing: true", squiggly)
        self.assertIn("smooth: true", squiggly)
        self.assertNotIn("FrameAnimation", squiggly)
        self.assertNotIn("PathSvg", squiggly)
        seekbar = (QUICKSETTINGS / "MediaSeekBar.qml").read_text(encoding="utf-8")
        self.assertNotIn("forceActiveFocus", seekbar)
        self.assertIn("antialiasing: true", seekbar)

    def test_media_card_uses_cover_palette_and_scrim(self):
        card = (QUICKSETTINGS / "MediaPlayerCard.qml").read_text(encoding="utf-8")
        self.assertIn("MediaPalette.extract(", card)
        self.assertIn("CoverScheme {", card)
        self.assertIn("ColorUtils.ensureReadable(", card)
        self.assertIn("ColorUtils.readableAccentInk(", card)
        self.assertIn("id: artworkBackdrop", card)
        self.assertIn("id: artworkBlurClip", card)
        self.assertIn("id: artworkScrim", card)
        self.assertIn("autoPaddingEnabled: false", card)
        self.assertIn("blurEnabled: true", card)
        self.assertIn("accentColor: root.cardPrimary", card)
        self.assertNotIn("0.18", card)

    def test_media_card_supports_compact_mode(self):
        card = (QUICKSETTINGS / "MediaPlayerCard.qml").read_text(encoding="utf-8")
        sidebar = (QUICKSETTINGS / "QuickSettingsSidebar.qml").read_text(encoding="utf-8")
        settings_page = (SHELL / "plugins" / "sidebars" / "GeneralSidebarPage.qml").read_text(encoding="utf-8")
        self.assertIn("implicitHeight: expanded ? 184 : 128", card)
        self.assertIn("seekBar.cancelSeek()", card)
        self.assertIn("expanded: !PersonalizationConfig.sidebarMediaCardCompact", sidebar)
        self.assertIn("PersonalizationConfig.sidebarMediaCardCompact", settings_page)
        self.assertIn("PersonalizationConfig.setSidebarMediaCardCompact", settings_page)

    def test_offscreen_squiggly_progress_and_seekbar(self):
        if not QML_RUNNER.exists():
            self.skipTest("qml runtime not available")

        probe = """import QtQuick
import QtQuick.Window

Window {
    width: 300
    height: 100
    visible: true

    property real offset1: -1
    property real indet1: -1

    SquigglyProgress {
        id: wave
        width: 200
        height: 24
        progress: 0.5
        animate: true
        animationsEnabled: false
    }

    SquigglyProgress {
        id: pausedWave
        width: 200
        height: 24
        progress: 0.5
        animate: false
        animationsEnabled: false
    }

    SquigglyProgress {
        id: indetWave
        width: 200
        height: 24
        indeterminate: true
        animate: true
        animationsEnabled: false
    }

    SquigglyProgress {
        id: liveWave
        width: 200
        height: 24
        progress: 0.5
        animate: true
        animationsEnabled: true
    }

    SquigglyProgress {
        id: liveIndetWave
        width: 200
        height: 24
        indeterminate: true
        animate: true
        animationsEnabled: true
    }

    MediaSeekBar {
        id: seek
        width: 200
        height: 48
        from: 0
        to: 200
        playbackPosition: 50
        seekAvailable: true
    }

    Component.onCompleted: {
        const activeGeom = wave._computeGeometry(200, 24);
        const pausedGeom = pausedWave._computeGeometry(200, 24);
        const indetGeom = indetWave._computeGeometry(200, 24);

        console.log("WAVE_DEFAULTS=" + wave.waveLength + "," + wave.waveAmplitude + "," + wave.waveSpeed + "," + wave.strokeWidth);
        console.log("WAVE_ACTIVE_VALID=" + (activeGeom.valid && activeGeom.hasCurves && activeGeom.activeSubpaths.length > 0 && activeGeom.activeSubpaths[0].segments[0].type === "C"));
        console.log("WAVE_PAUSED_FLAT=" + (pausedGeom.valid && !pausedGeom.hasCurves && pausedGeom.activeSubpaths.length > 0 && pausedGeom.activeSubpaths[0].segments[0].type === "L"));
        console.log("WAVE_EDGE_RAMP=" + (wave._indicatorAmplitude(0.015) < 1 && wave._indicatorAmplitude(0.5) === 1 && wave._indicatorAmplitude(0.985) < 1));
        console.log("WAVE_INACTIVE_VALID=" + (activeGeom.inactiveLines.length > 0));
        console.log("WAVE_IDLE_ANIMATING=" + pausedWave.animating);
        console.log("WAVE_INDETERMINATE_WL=" + indetWave.waveLength);
        console.log("WAVE_INDETERMINATE_VALID=" + (indetGeom.valid && indetGeom.hasCurves && indetGeom.activeSubpaths.length > 0 && indetGeom.inactiveLines.length > 0));

        wave.waveOffset = 0.1;
        const g1 = wave._computeGeometry(200, 24);
        wave.waveOffset = 0.2;
        const g2 = wave._computeGeometry(200, 24);
        console.log("WAVE_FORWARD_FLOW=" + (g2.activeSubpaths[0].segments[0].a1x > g1.activeSubpaths[0].segments[0].a1x));

        console.log("SEEK_NORM=" + seek.normalizedProgress.toFixed(2));
        seek.accentColor = "#ffaa44";
        console.log("SEEK_ACCENT=" + seek.accentColor);
        seek.indeterminate = true;
        console.log("SEEK_INDETERMINATE=" + seek.indeterminate);
        seek.indeterminate = false;
        seek.seekAvailable = false;
        console.log("SEEK_DISABLED_NORM=" + seek.normalizedProgress.toFixed(2));
    }

    Timer {
        interval: 40
        running: true
        onTriggered: {
            offset1 = liveWave.waveOffset;
            indet1 = liveIndetWave._indeterminateProgress;
            console.log("LIVE_ANIMATING=" + (liveWave.animating && liveIndetWave.animating));
        }
    }

    Timer {
        interval: 260
        running: true
        onTriggered: {
            const offset2 = liveWave.waveOffset;
            const indet2 = liveIndetWave._indeterminateProgress;
            console.log("LIVE_OFFSET_ADVANCED=" + (offset2 > offset1 && offset1 >= 0));
            console.log("LIVE_INDET_ADVANCED=" + (indet2 > indet1 && indet1 >= 0));
            Qt.quit();
        }
    }

    Timer {
        interval: 3000
        running: true
        onTriggered: Qt.quit()
    }
}
"""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            imports = _setup_mock_qs_imports(root)
            for fname in ("SquigglyProgress.qml", "MediaSeekBar.qml"):
                os.symlink(QUICKSETTINGS / fname, root / fname)
            script = root / "probe.qml"
            script.write_text(probe, encoding="utf-8")
            result = subprocess.run(
                [str(QML_RUNNER), str(script)],
                capture_output=True,
                text=True,
                timeout=30,
                cwd=str(root),
                env={
                    **os.environ,
                    "QT_QPA_PLATFORM": "offscreen",
                    "QML_IMPORT_PATH": str(imports),
                    "QML2_IMPORT_PATH": str(imports),
                    "QT_LOGGING_RULES": "qml.debug=true",
                    "LC_ALL": "C.UTF-8",
                },
            )

        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        if output.strip() == "":
            self.skipTest("qml runtime produced no output (Qt 6.12 qml tool incompatibility in this environment)")
        self.assertIn("WAVE_DEFAULTS=24,4.5,24,4", output)
        self.assertIn("WAVE_ACTIVE_VALID=true", output)
        self.assertIn("WAVE_PAUSED_FLAT=true", output)
        self.assertIn("WAVE_EDGE_RAMP=true", output)
        self.assertIn("WAVE_INACTIVE_VALID=true", output)
        self.assertIn("WAVE_IDLE_ANIMATING=false", output)
        self.assertIn("WAVE_INDETERMINATE_WL=20", output)
        self.assertIn("WAVE_INDETERMINATE_VALID=true", output)
        self.assertIn("WAVE_FORWARD_FLOW=true", output)
        self.assertIn("LIVE_ANIMATING=true", output)
        self.assertIn("LIVE_OFFSET_ADVANCED=true", output)
        self.assertIn("LIVE_INDET_ADVANCED=true", output)
        self.assertIn("SEEK_NORM=0.25", output)
        self.assertIn("SEEK_ACCENT=#ffaa44", output)
        self.assertIn("SEEK_INDETERMINATE=true", output)
        self.assertIn("SEEK_DISABLED_NORM=0.25", output)


if __name__ == "__main__":
    unittest.main()
