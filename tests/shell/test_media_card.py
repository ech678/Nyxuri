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
        self.assertIn("MediaService.active ?? null", card)
        self.assertNotIn("primaryPlayer", card)
        self.assertIn("function closeOutputs()", card)
        self.assertIn("mediaCard.closeOutputs()", sidebar)
        self.assertIn("VolumeService.outputDevices", card)
        self.assertIn("MediaSeekBar {", card)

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
Item {
    width: 300
    height: 100

    SquigglyProgress {
        id: wave
        width: 200
        height: 16
        progress: 0.5
        animate: false
        animationsEnabled: false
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
        console.log("WAVE_DEFAULTS=" + wave.waveLength + "," + wave.waveAmplitude + "," + wave.waveSpeed + "," + wave.strokeWidth);
        console.log("WAVE_ACTIVE_VALID=" + (wave._geometry.active.indexOf("M ") === 0 && wave._geometry.active.indexOf("C ") > 0));
        console.log("WAVE_INACTIVE_VALID=" + (wave._geometry.inactive.indexOf("M ") === 0));
        console.log("WAVE_IDLE_ANIMATING=" + wave.animating);
        wave.transitionEnabled = true;
        console.log("WAVE_TRANSITION_CURVE=" + (wave._geometry.inactive.indexOf("C ") > 0));
        console.log("SEEK_NORM=" + seek.normalizedProgress.toFixed(2));
        seek.accentColor = "#ffaa44";
        console.log("SEEK_ACCENT=" + seek.accentColor);
        seek.seekAvailable = false;
        console.log("SEEK_DISABLED_NORM=" + seek.normalizedProgress.toFixed(2));
        Qt.quit();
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
                    "LC_ALL": "C.UTF-8",
                },
            )

        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        if output.strip() == "":
            self.skipTest("qml runtime produced no output (Qt 6.12 qml tool incompatibility in this environment)")
        self.assertIn("WAVE_DEFAULTS=20,1.5,8,2", output)
        self.assertIn("WAVE_ACTIVE_VALID=true", output)
        self.assertIn("WAVE_INACTIVE_VALID=true", output)
        self.assertIn("WAVE_IDLE_ANIMATING=false", output)
        self.assertIn("WAVE_TRANSITION_CURVE=true", output)
        self.assertIn("SEEK_NORM=0.25", output)
        self.assertIn("SEEK_ACCENT=#ffaa44", output)


if __name__ == "__main__":
    unittest.main()
