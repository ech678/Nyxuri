"""Contract and offscreen Qt6 runtime tests for the M3 Expressive MediaPlayerCard."""

from __future__ import annotations

import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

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
        "module qs.commons\n"
        "singleton Appearance 1.0 Appearance.qml\n"
        "singleton M3Motion 1.0 M3Motion.qml\n",
        encoding="utf-8",
    )
    os.symlink(SHELL / "commons" / "M3Motion.qml", commons / "M3Motion.qml")
    (commons / "Appearance.qml").write_text(
        "pragma Singleton\nimport QtQuick\nQtObject {\n"
        "  readonly property bool animationsEnabled: true\n"
        "  readonly property string motionScheme: 'expressive'\n"
        "  readonly property real motionSpeedScale: 1.0\n"
        "  readonly property bool reducedMotion: false\n"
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
    ui = imports / "qs" / "ui"
    ui.mkdir(parents=True)
    (ui / "qmldir").write_text("module qs.ui\nUiStub 1.0 UiStub.qml\n", encoding="utf-8")
    (ui / "UiStub.qml").write_text("import QtQuick\nItem {}\n", encoding="utf-8")
    m3 = ui / "m3"
    m3.mkdir(parents=True, exist_ok=True)
    (m3 / "qmldir").write_text(
        "module qs.ui.m3\n"
        "SpatialAnim 1.0 SpatialAnim.qml\n"
        "EffectsAnim 1.0 EffectsAnim.qml\n",
        encoding="utf-8",
    )
    os.symlink(SHELL / "ui" / "m3" / "SpatialAnim.qml", m3 / "SpatialAnim.qml")
    os.symlink(SHELL / "ui" / "m3" / "EffectsAnim.qml", m3 / "EffectsAnim.qml")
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
        panel = (QUICKSETTINGS / "QuickSettings.qml").read_text(encoding="utf-8")
        sheet_frame = (SHELL / "plugins" / "sidebars" / "common" / "SidebarSheetFrame.qml").read_text(encoding="utf-8")
        squiggly = (QUICKSETTINGS / "SquigglyProgress.qml").read_text(encoding="utf-8")
        self.assertIn("MediaService.active ?? null", card)
        self.assertNotIn("primaryPlayer", card)
        self.assertIn("function closeOutputs()", card)
        self.assertIn("mediaCard.closeOutputs()", sidebar)
        # The card is embedded in the unified Quick Settings sheet and reached
        # through the lazy panel loader.
        self.assertIn("MediaPlayerCard {", panel)
        self.assertIn("activeTracking: root.mediaActive", panel)
        self.assertIn("mediaActive: root.contentOperational", sidebar)
        self.assertIn("readonly property var mediaCard: quickSettingsLoader.item ? quickSettingsLoader.item.mediaCard : null", sidebar)
        self.assertIn("cardRadius: M3Tokens.innerRadius(M3Tokens.shape.extraLargeIncreased, root.outerPadding)", panel)
        self.assertIn("antialiasing: true", sheet_frame)
        self.assertIn("VolumeService.outputDevices", card)
        self.assertIn("MediaSeekBar {", card)
        self.assertIn("property real cardRadius:", card)
        self.assertIn("fill: 1", card)
        self.assertIn("layer.samples: 4", card)
        self.assertIn("layer.smooth: true", card)
        self.assertIn("antialiasing: true", card)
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
        panel = (QUICKSETTINGS / "QuickSettings.qml").read_text(encoding="utf-8")
        sidebars_dir = SHELL / "plugins" / "sidebars"
        settings_page = "\n".join(
            p.read_text(encoding="utf-8")
            for p in [sidebars_dir / "GeneralSidebarPage.qml", *sorted(sidebars_dir.glob("Sidebar*Section.qml"))]
        )
        self.assertIn("implicitHeight: expanded ? 172 : 124", card)
        self.assertIn("seekBar.cancelSeek()", card)
        self.assertIn("expanded: !PersonalizationConfig.sidebarMediaCardCompact", panel)
        self.assertIn("PersonalizationConfig.sidebarMediaCardCompact", settings_page)
        self.assertIn("PersonalizationConfig.setSidebarMediaCardCompact", settings_page)

    def test_offscreen_squiggly_progress_and_seekbar(self):
        if not QML_RUNNER.exists():
            self.skipTest("qml runtime not available")

        # Exit codes double as the assertion channel: console.log output is
        # not portable across hosts (the Qt 6.12 qml tool swallows it), so
        # check i failing exits with 20 + i and the watchdog exits 99.
        checks = [
            ("wave defaults drifted",
             "wave.waveLength + ',' + wave.waveAmplitude + ',' + wave.waveSpeed + ',' + wave.strokeWidth === '24,4.5,24,4'"),
            ("active wave geometry has curved active subpath",
             "activeGeom.valid && activeGeom.hasCurves && activeGeom.activeSubpaths.length > 0 && activeGeom.activeSubpaths[0].segments[0].type === 'C'"),
            ("paused wave geometry stays flat",
             "pausedGeom.valid && !pausedGeom.hasCurves && pausedGeom.activeSubpaths.length > 0 && pausedGeom.activeSubpaths[0].segments[0].type === 'L'"),
            ("indicator amplitude ramps at edges",
             "wave._indicatorAmplitude(0.015) < 1 && wave._indicatorAmplitude(0.5) === 1 && wave._indicatorAmplitude(0.985) < 1"),
            ("active wave paints inactive lines",
             "activeGeom.inactiveLines.length > 0"),
            ("paused wave must not animate",
             "pausedWave.animating === false"),
            ("indeterminate wave halves its wavelength",
             "indetWave.waveLength === 20"),
            ("indeterminate wave geometry valid",
             "indetGeom.valid && indetGeom.hasCurves && indetGeom.activeSubpaths.length > 0 && indetGeom.inactiveLines.length > 0"),
            ("wave flows forward with offset",
             "(function () { wave.waveOffset = 0.1; const g1 = wave._computeGeometry(200, 24); wave.waveOffset = 0.2; return wave._computeGeometry(200, 24).activeSubpaths[0].segments[0].a1x > g1.activeSubpaths[0].segments[0].a1x; })() === true"),
            ("seek bar normalizes progress",
             "seek.normalizedProgress.toFixed(2) === '0.25'"),
            ("seek bar accepts accent color",
             "(seek.accentColor = '#ffaa44', String(seek.accentColor) === '#ffaa44')"),
            ("seek bar toggles indeterminate",
             "(seek.indeterminate = true, seek.indeterminate === true)"),
            ("disabled seek bar keeps normalized progress",
             "(seek.indeterminate = false, seek.seekAvailable = false, seek.normalizedProgress.toFixed(2) === '0.25')"),
        ]
        guards = "\n".join(
            f"        if (!({expr})) {{ Qt.exit({20 + i}); return; }}"
            for i, (_label, expr) in enumerate(checks)
        )
        live_labels = [
            "live waves are not animating",
            "live wave offset did not advance",
            "live indeterminate progress did not advance",
        ]
        live_base = 20 + len(checks)
        probe = f"""import QtQuick
import QtQuick.Window

Window {{
    width: 300
    height: 100
    visible: true

    property real offset1: -1
    property real indet1: -1

    SquigglyProgress {{
        id: wave
        width: 200
        height: 24
        progress: 0.5
        animate: true
        animationsEnabled: false
    }}

    SquigglyProgress {{
        id: pausedWave
        width: 200
        height: 24
        progress: 0.5
        animate: false
        animationsEnabled: false
    }}

    SquigglyProgress {{
        id: indetWave
        width: 200
        height: 24
        indeterminate: true
        animate: true
        animationsEnabled: false
    }}

    SquigglyProgress {{
        id: liveWave
        width: 200
        height: 24
        progress: 0.5
        animate: true
        animationsEnabled: true
    }}

    SquigglyProgress {{
        id: liveIndetWave
        width: 200
        height: 24
        indeterminate: true
        animate: true
        animationsEnabled: true
    }}

    MediaSeekBar {{
        id: seek
        width: 200
        height: 48
        from: 0
        to: 200
        playbackPosition: 50
        seekAvailable: true
    }}

    Component.onCompleted: {{
        const activeGeom = wave._computeGeometry(200, 24);
        const pausedGeom = pausedWave._computeGeometry(200, 24);
        const indetGeom = indetWave._computeGeometry(200, 24);

{guards}
    }}

    Timer {{
        interval: 40
        running: true
        onTriggered: {{
            offset1 = liveWave.waveOffset;
            indet1 = liveIndetWave._indeterminateProgress;
            if (!(liveWave.animating && liveIndetWave.animating)) {{ Qt.exit({live_base}); return; }}
        }}
    }}

    Timer {{
        interval: 260
        running: true
        onTriggered: {{
            const offset2 = liveWave.waveOffset;
            const indet2 = liveIndetWave._indeterminateProgress;
            if (!(offset2 > offset1 && offset1 >= 0)) {{ Qt.exit({live_base + 1}); return; }}
            if (!(indet2 > indet1 && indet1 >= 0)) {{ Qt.exit({live_base + 2}); return; }}
            Qt.exit(0);
        }}
    }}

    Timer {{
        interval: 3000
        running: true
        onTriggered: Qt.exit(99)
    }}
}}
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

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        if 20 <= result.returncode < live_base:
            self.fail(f"probe exit {result.returncode}: {checks[result.returncode - 20][0]}")
        if live_base <= result.returncode < live_base + len(live_labels):
            self.fail(f"probe exit {result.returncode}: {live_labels[result.returncode - live_base]}")
        if result.returncode == 99:
            self.fail("probe watchdog fired: live animation checks never completed")


if __name__ == "__main__":
    unittest.main()
