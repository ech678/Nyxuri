import os
import unittest
from tests.utils import REPO_ROOT as REPO_ROOT_PATH

REPO_ROOT = str(REPO_ROOT_PATH)
SHELL = os.path.join(REPO_ROOT, "shell")


def read(relative):
    with open(os.path.join(SHELL, relative), "r", encoding="utf-8") as handle:
        return handle.read()


class DeadCodeRemoved(unittest.TestCase):
    """Dead-code cleanup: these files had zero consumers, no qmldir/manifest
    entry, and no script reference; they were replaced by live implementations
    (DashboardSidebarContent, WallpaperTransitionSurface, SystemMonitorService)."""

    FILES = (
        "commons/RecordingState.js",
        "plugins/sidebars/dashboard/InfoView.qml",
        "plugins/wallpaper/ProfileWallpaper.qml",
        "services/ResourceUsage.qml",
    )

    def test_dead_files_are_gone(self):
        for relative in self.FILES:
            self.assertFalse(os.path.exists(os.path.join(SHELL, relative)), relative + " is dead code")


class UptimeSingleSource(unittest.TestCase):
    """Uptime is owned by SystemIdentityService (lease-driven); DateTime must
    not poll /proc/uptime on its own and the clock popup leases the field."""

    def test_datetime_has_no_uptime_poller(self):
        content = read("services/DateTime.qml")
        self.assertNotIn("/proc/uptime", content)
        self.assertNotIn("FileView", content)
        self.assertNotIn("uptimeTimer", content)
        self.assertNotIn("property string uptime:", content)

    def test_system_identity_owns_uptime(self):
        content = read("services/SystemIdentityService.qml")
        self.assertIn("readonly property string uptimeText:", content)
        self.assertIn("readonly property string uptimeCompactText:", content)
        self.assertIn("function formatUptimeCompact(", content)
        self.assertIn("_uptimeConsumers", content)

    def test_clock_popup_leases_uptime(self):
        content = read("plugins/bar/widgets/ClockWidgetPopup.qml")
        self.assertIn('SystemIdentityService.setUptimeConsumer("bar.clock-popup"', content)
        self.assertIn("SystemIdentityService.uptimeCompactText", content)
        self.assertNotIn("DateTime.uptime", content)

    def test_only_system_identity_reads_proc_uptime(self):
        readers = []
        for root, dirs, files in os.walk(SHELL):
            dirs[:] = [d for d in dirs if d not in ("vendor", "references", "archive")]
            for name in files:
                if not name.endswith((".qml", ".js")):
                    continue
                path = os.path.join(root, name)
                with open(path, "r", encoding="utf-8", errors="replace") as handle:
                    if "/proc/uptime" in handle.read():
                        readers.append(os.path.relpath(path, SHELL))
        self.assertEqual(readers, [os.path.join("services", "SystemIdentityService.qml")])


class LegacyCompatRemoved(unittest.TestCase):

    def test_timer_state_has_no_drawer_migration(self):
        content = read("services/TimerState.qml")
        for token in ("legacyFilePath", "legacyText", "legacyReader", "loadLegacy", "maybeAdoptLegacy", "nyxuri-info-drawer.json"):
            self.assertNotIn(token, content)
        self.assertIn('nyxuri-timer.json', content)

    def test_dock_model_drops_retired_option_aliases(self):
        content = read("plugins/dock/DockModel.js")
        for token in ("Legacy option mappings", "rawOptions.autoHide", "rawOptions.surfaceStyle"):
            self.assertNotIn(token, content)

    def test_system_card_state_has_no_v1_v2_migration(self):
        content = read("commons/cards/SystemCardState.js")
        for token in ("legacyWallpaper", "version >= 4", "raw.column * 160", "raw.row * 168"):
            self.assertNotIn(token, content)

    def test_bar_hover_pill_has_no_retired_background_props(self):
        content = read("plugins/bar/common/BarHoverPill.qml")
        self.assertNotIn("property color pillColor", content)
        self.assertNotIn("property color hoverColor", content)
        self.assertNotIn("Legacy background props", content)

    def test_clipboard_has_no_compat_constant(self):
        content = read("services/ClipboardService.qml")
        self.assertNotIn("Retained compatibility constants", content)
        self.assertNotIn("property string commandName", content)

    def test_niri_legacy_wrappers_are_gone(self):
        for relative in ("scripts/system/manage-niri-effects.sh",
                         "scripts/theme/write-niri-cursor-config.sh",
                         "services/weather/WeatherMath.js",
                         "services/ClipboardParser.js",
                         "services/PersonalizationNormalize.js"):
            exists = os.path.exists(os.path.join(SHELL, relative))
            if relative.endswith(("WeatherMath.js", "ClipboardParser.js", "PersonalizationNormalize.js")):
                self.assertTrue(exists, relative + " must exist")
            else:
                self.assertFalse(exists, relative + " is retired")
        niri = read("scripts/system/niri_config.py")
        self.assertNotIn("def legacy(", niri)
        self.assertNotIn("'qs', '-c', 'clavis'", niri)

    def test_extracted_libraries_are_the_single_sources(self):
        self.assertIn('import "WeatherMath.js" as WeatherMath', read("services/weather/WeatherBackend.qml"))
        self.assertIn('import "../../services/ClipboardParser.js" as ClipboardParser', read("plugins/clipboard/ClipboardWindow.qml"))
        self.assertIn('import "PersonalizationNormalize.js" as Normalize', read("services/PersonalizationConfig.qml"))


if __name__ == "__main__":
    unittest.main()
