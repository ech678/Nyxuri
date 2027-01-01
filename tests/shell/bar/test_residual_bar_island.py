import re
import subprocess
import unittest
from pathlib import Path

from tests.utils import REPO_ROOT, TempEnv

SHELL = REPO_ROOT / "shell"


def read(relative):
    return (SHELL / relative).read_text(encoding="utf-8")


class ResidualBarIslandContracts(unittest.TestCase):
    def setUp(self):
        self._env = TempEnv()
        self._env.__enter__()

    def tearDown(self):
        self._env.__exit__(None, None, None)

    def test_dynamic_island_battery_uses_defined_axis(self):
        source = read("plugins/bar/island/DynamicIsland.qml")
        self.assertNotIn("di.vertical", source)
        self.assertIn("visible: root.vertical", source)
        self.assertIn("visible: !root.vertical", source)

    def test_bar_capsule_group_right_click_ignores_members(self):
        source = read("plugins/bar/host/BarCapsule.qml")
        self.assertIn("id: memberSlot", source)
        self.assertIn("root.dispatchWidgetGesture(memberSlot.modelData, memberSlot.memberItem, g, capsuleBg)", source)
        self.assertIn("TapHandler {", source)

    def test_bar_drop_targets_compute_insertion_index(self):
        source = read("plugins/bar/settings/BarSectionGrid.qml")
        self.assertIn("function zoneDropIndex(overlay, overlayX, overlayY): int", source)
        self.assertIn("function groupMemberDropIndex(overlay, overlayX, overlayY): int", source)
        self.assertIn("index: box.zoneDropIndex(overlay, overlayX, overlayY)", source)
        self.assertIn("index: item.groupMemberDropIndex(overlay, overlayX, overlayY)", source)

    def test_idle_face_skips_icons_owning_widgets(self):
        source = read("plugins/bar/island/DiIdle.qml")
        self.assertIn("function laneHasWidget(widgetId): bool", source)
        self.assertIn("PersonalizationConfig.capsuleMembers(entry)", source)
        self.assertIn('!diIdleRoot.laneHasWidget("microphone")', source)
        self.assertIn('!diIdleRoot.laneHasWidget("volume")', source)
        self.assertIn('!diIdleRoot.laneHasWidget("network")', source)

    def test_island_probe_targets_lyrics_face(self):
        qml = read("scripts/dev/probe-bar.qml")
        self.assertIn("function islandLyricsFace(layout: string, visualizer: string, keepClock: string): string", qml)
        self.assertIn("islandLyricsLoader.active = true;", qml)
        self.assertNotIn("islandMediaFace", qml)
        self.assertNotIn("islandMediaLoader", qml)
        script = (SHELL / "scripts" / "dev" / "probe-bar.sh").read_text(encoding="utf-8")
        self.assertIn("islandLyricsFace", script)
        self.assertIn('"islandLyrics": {', script)
        self.assertNotIn("islandMediaFace", script)


if __name__ == "__main__":
    unittest.main()


if __name__ == "__main__":
    unittest.main()
