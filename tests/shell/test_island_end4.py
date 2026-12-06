"""B3-2 island end4 morph faces contract tests.

Verifies:
  - DiNotifs.qml and DiOsd.qml exist and carry GPL-3 Fork & Trim headers
  - DiNotifs connects to TimeService, ThemeService, and NotificationService actions
  - DiOsd connects to dynamic island OSD bindings and VolumeService
  - DynamicIsland.qml contentProviders registers the timer face and alwaysWinIds
  - DynamicIsland.qml connects to RecordingService, AudioRecordingService,
    VolumeService, BrightnessService, KeyboardIndicators
  - No bare import qs statements in the end4 bundle
"""

import os
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
END4_DIR = os.path.join(REPO_ROOT, "shell", "plugins", "bar")


def read_end4(filename):
    with open(os.path.join(END4_DIR, filename), "r", encoding="utf-8") as f:
        return f.read()


class IslandEnd4FacesContractTest(unittest.TestCase):

    def test_end4_files_exist(self):
        expected_files = [
            "DynamicIsland.qml",
            "DiIdle.qml",
            "DiMedia.qml",
            "DiNotifs.qml",
            "DiOsd.qml",
        ]
        for name in expected_files:
            path = os.path.join(END4_DIR, name)
            self.assertTrue(os.path.isfile(path), f"Missing {name} in {END4_DIR}")

    def test_fork_and_trim_headers(self):
        for name in ["DynamicIsland.qml", "DiIdle.qml", "DiMedia.qml", "DiNotifs.qml", "DiOsd.qml"]:
            content = read_end4(name)
            self.assertIn("Fork & Trim: end4-pC", content, f"{name} missing Fork & Trim header")
            self.assertIn("GPL-3", content, f"{name} missing GPL-3 notice")

    def test_no_bare_import_qs(self):
        for name in ["DynamicIsland.qml", "DiIdle.qml", "DiMedia.qml", "DiNotifs.qml", "DiOsd.qml"]:
            content = read_end4(name)
            for line in content.splitlines():
                stripped = line.strip()
                self.assertFalse(
                    stripped == "import qs" or stripped.startswith("import qs "),
                    f"{name} contains invalid bare 'import qs': {line}"
                )

    def test_di_notifs_contracts(self):
        content = read_end4("DiNotifs.qml")
        self.assertIn("ThemeService.resolveIcon", content)
        self.assertIn("TimeService.hours", content)
        self.assertIn("NotificationService.dismissPopup", content)
        self.assertIn("NotificationService.invokeDefaultAction", content)
        self.assertIn("MaterialShapeWrappedMaterialSymbol", content)

    def test_di_osd_contracts(self):
        content = read_end4("DiOsd.qml")
        self.assertIn('di.iconForProviderId("osd")', content)
        self.assertIn("di.osdValueText()", content)
        self.assertIn("VolumeService", content)
        self.assertIn("MaterialShapeWrappedMaterialSymbol", content)

    def test_dynamic_island_providers_and_services(self):
        content = read_end4("DynamicIsland.qml")
        # All provider IDs present in contentProviders
        for provider_id in ['id: "osd"', 'id: "notification"', 'id: "battery"',
                            'id: "media"', 'id: "session"']:
            self.assertIn(provider_id, content, f"contentProviders missing {provider_id}")
        # Timer and recording faces are wired to shared services.
        self.assertIn('id: "timer"', content)
        self.assertIn("DiTimers", content)
        self.assertIn("TimerState", content)
        self.assertIn("function timerValueText()", content)
        self.assertIn("function toggleActiveTimer()", content)
        self.assertIn('id: "recording"', content)
        self.assertIn("DiRecording", content)
        self.assertIn("RecordingService", content)
        self.assertIn("AudioRecordingService", content)
        self.assertIn("function recordingStop()", content)

        # Preemption list contains osd and notification
        self.assertIn('"osd"', content)
        self.assertIn('"notification"', content)
        self.assertIn('"battery"', content)

        # Volume/brightness/keyboard OSD producers (B8.4): the island owns the
        # only writer of GlobalStates.osdKind, and defines what DiOsd reads.
        self.assertIn('GlobalStates.osdKind !== ""', content)
        self.assertIn("function osdValueText()", content)
        self.assertIn("VolumeService", content)
        self.assertIn("BrightnessService", content)
        self.assertIn("KeyboardIndicators", content)
        # Legacy island stopRecording IPC stays retired; the recording face
        # talks to the service instead.
        self.assertNotIn("stopRecording", content)

    def test_di_idle_three_segments_and_bell_retired(self):
        """D1: three-segment idle face (avatar left / clock centered / status
        right) and the notification bell is gone — unread belongs to the
        SystemIcons notification slot, the Revealer jitter died with it."""
        content = read_end4("DiIdle.qml")
        # The bell (unrevealed Revealer + notifications glyph + unread count)
        # must not come back.
        self.assertNotIn('"notifications"', content)
        self.assertNotIn("NotificationService.unread", content)
        self.assertNotIn("requestSidebarToggle(\"dashboard\")", content)
        # Three segments: avatar left-anchored, satellite centered, status
        # icons right-anchored. 批三: the rail face stacks the same three
        # segments along the track; the satellite centers via explicit x/y
        # (conditional anchors are forbidden) and the weather satellite
        # picks its row/column twin by axis.
        self.assertIn("id: statusIconsRow", content)
        self.assertIn("id: statusIconsColumn", content)
        self.assertIn("x: (parent.width - width) / 2", content)
        self.assertIn('sourceComponent: diIdleRoot.satellite === "clock" ? clockComponent : diIdleRoot.satellite === "weather" ? (diIdleRoot.railFace ? weatherComponent : weatherRowComponent) : null', content)
        # The idle width contract still feeds the island host; the rail
        # length rides the批三 callback.
        self.assertIn("di.idleTextContentWidth", content)
        self.assertIn("di.idleRailContentLength = diIdleRoot.computedRailLength", content)

    def test_di_media_b10_control_set(self):
        """B-10: the island media face carries the end4 control set — playback
        buttons behind showMediaControls, visualizerStyle dots/wave/none,
        and the wave holds its cava lease only while playing."""
        content = read_end4("DiMedia.qml")
        self.assertIn('di.option("showMediaControls")', content)
        self.assertIn('di.option("visualizerStyle")', content)
        self.assertIn("id: mediaControlsRow", content)
        self.assertIn("WaveVisualizer", content)
        self.assertIn("visualizerStyle === \"wave\"", content)
        self.assertIn("visualizerStyle === \"dots\"", content)
        # Lease: the wave's CavaProcess is active only while visible+playing.
        self.assertIn("active: visualizerCanvas.visible && (di.activePlayer?.isPlaying ?? false)", content)
        # end4 visibility chain: dots yield to the controls, none shows none.
        # 批三: both spectra and the control row are row-face features —
        # the rail compact face is art + play/pause.
        self.assertIn('visible: !di.vertical && !diMediaRoot.showMediaControls && diMediaRoot.visualizerStyle === "dots"', content)
        self.assertIn('visible: !di.vertical && diMediaRoot.showMediaControls', content)
        self.assertIn("visible: di.vertical\n            cursorShape: Qt.PointingHandCursor", content)


if __name__ == "__main__":
    unittest.main()
