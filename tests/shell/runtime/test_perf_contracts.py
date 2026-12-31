import unittest

from tests.utils import SHELL_DIR

LAUNCHER = SHELL_DIR / "nyxuri-shell"
CLOCK = SHELL_DIR / "plugins" / "bar" / "island" / "clock" / "ClockContent.qml"
LOCK = SHELL_DIR / "plugins" / "lock" / "DefaultLockContent.qml"
THEME = SHELL_DIR / "services" / "ThemeService.qml"
LOCK_STATUS = SHELL_DIR / "plugins" / "lock" / "DefaultLockStatus.qml"
LOCK_ROOT = SHELL_DIR / "plugins" / "lock" / "DefaultLock.qml"
DI_IDLE = SHELL_DIR / "plugins" / "bar" / "island" / "DiIdle.qml"
STARTUP = SHELL_DIR / "services" / "ShellStartupService.qml"
SIDEBAR_HOST = SHELL_DIR / "plugins" / "sidebars" / "SidebarHostWindow.qml"
DASHBOARD = SHELL_DIR / "plugins" / "sidebars" / "dashboard" / "DashboardSidebar.qml"
QUICKSETTINGS = SHELL_DIR / "plugins" / "sidebars" / "quicksettings" / "QuickSettingsSidebar.qml"


class PerformanceContractTest(unittest.TestCase):
    def test_timezone_env_is_derived_without_spawning_tools(self):
        launcher = LAUNCHER.read_text(encoding="utf-8")
        for token in (
            "prepare_timezone_env() {",
            '[ "${TZ+x}" = "x" ] && return 0',
            "readlink -f /etc/localtime",
            "*/zoneinfo/*",
            "/etc/timezone",
            'export TZ="$zone"',
            'prepare_timezone_env\nexec qs -p "${SHELL_DIR}" --no-duplicate "$@"',
        ):
            self.assertIn(token, launcher)
        self.assertNotIn("timedatectl", launcher)
        self.assertGreaterEqual(launcher.count("prepare_timezone_env"), 3)

    def test_clock_date_strings_update_only_when_the_day_or_language_changes(self):
        clock = CLOCK.read_text(encoding="utf-8")
        for token in (
            'property string _dateKey: ""',
            '(d.getMonth() + 1) + "-" + d.getDate() + "|" + I18nService.language',
            "if (dateKey !== root._dateKey)",
            "root._dateKey = dateKey;",
            "root.dateStr = root.formatDate(d);",
            "root.verticalDateParts = root.sideDateParts(d);",
        ):
            self.assertIn(token, clock)
        self.assertEqual(clock.count("root.dateStr = root.formatDate(d);"), 1)
        self.assertEqual(clock.count("root.verticalDateParts = root.sideDateParts(d);"), 1)

    def test_lock_date_is_cached_and_not_reformatted_every_tick(self):
        lock = LOCK.read_text(encoding="utf-8")
        for token in (
            'property string dateText: ""',
            "function refreshDate() {",
            "root._dateKey = key;",
            "root.dateText = date.toLocaleDateString(",
            "text: root.dateText",
            "triggeredOnStart: true",
        ):
            self.assertIn(token, lock)
        self.assertEqual(lock.count("toLocaleDateString("), 1)
        self.assertNotIn("root.now.toLocaleDateString", lock)

    def test_theme_mode_and_scheme_reply_before_palette_regeneration(self):
        theme = THEME.read_text(encoding="utf-8")
        self.assertGreaterEqual(
            theme.count("Qt.callLater(ColorExtractionService.regenerateFromCurrentWallpaper);"), 2)
        self.assertNotIn("        ColorExtractionService.regenerateFromCurrentWallpaper();", theme)

    def test_weather_lease_is_acquired_only_for_visible_weather_consumers(self):
        di_idle = DI_IDLE.read_text(encoding="utf-8")
        for token in (
            "function syncWeatherLease() {",
            'const wanted = diIdleRoot.satellite === "weather";',
            "onSatelliteChanged: diIdleRoot.syncWeatherLease()",
        ):
            self.assertIn(token, di_idle)
        lock_status = LOCK_STATUS.read_text(encoding="utf-8")
        for token in (
            "property bool active: true",
            "function syncWeatherLease() {",
            "if (root.active && weatherLeaseId === \"\")",
            "onActiveChanged: {",
            "root.syncWeatherLease();",
            "root.syncKeyboardLease();",
            "KeyboardIndicators.acquire(keyboardLeaseId);",
        ):
            self.assertIn(token, lock_status)
        lock_content = LOCK.read_text(encoding="utf-8")
        self.assertIn("property bool active: true", lock_content)
        self.assertIn("running: root.active", lock_content)
        self.assertIn("active: root.active", lock_content)
        self.assertIn("active: root.lock ? root.lock.locked : false", LOCK_ROOT.read_text(encoding="utf-8"))

    def test_sidebar_roles_and_subviews_are_loaded_lazily(self):
        startup = STARTUP.read_text(encoding="utf-8")
        self.assertIn("property bool postFirstFrame: false", startup)
        self.assertIn("root.postFirstFrame = true", startup)
        host = SIDEBAR_HOST.read_text(encoding="utf-8")
        for token in (
            "readonly property bool panelsPresented: root.anyPanelPresented()",
            "onAnySidebarOpenChanged:",
            "onPanelsPresentedChanged:",
            "root._rolesOpen || root.anySidebarOpen",
            "property bool _postFrameReady: false",
            "readonly property bool postFrameWanted: PersonalizationConfig.keepSidebarsLoaded && ShellStartupService.postFirstFrame && !root._postFrameReady",
            "onPostFrameWantedChanged: root.prewarmAfterFirstFrame()",
            "root.prewarmAfterFirstFrame();",
            "Qt.callLater(() => {",
            "active: root.rolesMounted",
        ):
            self.assertIn(token, host)
        dashboard = DASHBOARD.read_text(encoding="utf-8")
        for token in (
            "readonly property var notificationList: notificationLoader.item",
            "readonly property var toolsPane: toolsLoader.item",
            "active: root.contentRetained && root.isInfoView",
            "active: root.contentRetained && root.isToolsView",
            "sourceComponent: notificationListComponent",
            "sourceComponent: toolsPaneComponent",
            "sourceComponent: weatherComponent",
        ):
            self.assertIn(token, dashboard)
        qs = QUICKSETTINGS.read_text(encoding="utf-8")
        # The unified panel loads once when the sidebar is retained; subviews
        # and the media card ride that lazy root instead of eager components.
        for token in (
            "id: quickSettingsLoader",
            "active: root.contentRetained",
            "sourceComponent: quickSettingsComponent",
            "readonly property var mediaCard: quickSettingsLoader.item ? quickSettingsLoader.item.mediaCard : null",
            "mediaActive: root.contentOperational",
            "id: subViewLoader",
            "active: root.contentRetained && root.hasSubView",
            "sourceComponent: root.hasSubView ? (root.subViewComponents[root.activeSubView] || null) : null",
        ):
            self.assertIn(token, qs)

    def test_large_banner_avatar_and_preview_images_are_decode_bounded(self):
        for path in (
            SHELL_DIR / "plugins" / "settings" / "ThemeProfileSection.qml",
            SHELL_DIR / "ui" / "AccountProfileHeader.qml",
            SHELL_DIR / "plugins" / "lock" / "DefaultLockContent.qml",
            SHELL_DIR / "plugins" / "clipboard" / "ClipboardPreviewPane.qml",
            SHELL_DIR / "ui" / "NotificationVisual.qml",
            SHELL_DIR / "plugins" / "bar" / "widgets" / "BarMediaPopup.qml",
        ):
            source = path.read_text(encoding="utf-8")
            self.assertIn("sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))", source, str(path))


if __name__ == "__main__":
    unittest.main()
