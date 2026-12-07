import os
import unittest

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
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
        content = read("plugins/bar/ClockWidgetPopup.qml")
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


if __name__ == "__main__":
    unittest.main()
