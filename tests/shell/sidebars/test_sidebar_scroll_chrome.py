import math
import unittest

from tests.utils import SHELL_DIR

SIDEBARS = SHELL_DIR / "plugins" / "sidebars"
DASHBOARD = SIDEBARS / "dashboard"
QUICKSETTINGS = SIDEBARS / "quicksettings"
INFOTOOLS = DASHBOARD / "infotools"
WEATHER = SIDEBARS / "dashboard" / "weather"


class SidebarScrollChromeTest(unittest.TestCase):
    def test_quick_settings_uses_floating_cards_and_scroll_mask(self):
        qs_sidebar = (QUICKSETTINGS / "QuickSettingsSidebar.qml").read_text(encoding="utf-8")
        self.assertIn("FloatingCardSurface {", qs_sidebar)
        self.assertIn("QuickSettings {", qs_sidebar)
        self.assertIn("SidebarFlickable {", (QUICKSETTINGS / "QuickSettings.qml").read_text(encoding="utf-8"))
        # Media card is placed at the bottom: primary -> secondary -> media
        self.assertLess(qs_sidebar.index("id: primarySurface"), qs_sidebar.index("id: secondarySurface"))
        self.assertLess(qs_sidebar.index("id: secondarySurface"), qs_sidebar.index("id: mediaSurface"))
        flickable = (SIDEBARS / "common" / "SidebarFlickable.qml").read_text(encoding="utf-8")
        self.assertIn("layer.enabled: root.maskCornerRadius > 0 && (root.maskTopCorners || root.maskBottomCorners)", flickable)
        self.assertIn("maskSource: Rectangle", flickable)
        self.assertIn("antialiasing: true", flickable)

    def test_quick_settings_subviews_mask_both_corners_with_bottom_spacer(self):
        for name in ("NetworkContent", "BluetoothContent", "AudioContent", "MicrophoneContent", "IdleContent", "NightModeContent"):
            text = (QUICKSETTINGS / f"{name}.qml").read_text(encoding="utf-8")
            self.assertIn("maskCornerRadius: M3Tokens.shape.large", text, name)
            self.assertIn("maskTopCorners: true", text, name)
            self.assertIn("maskBottomCorners: true", text, name)
            self.assertIn("Layout.preferredHeight: M3Tokens.dp(24)", text, name)
            self.assertNotIn("SettingsSection", text, name)
            self.assertNotIn("scale: 0.8", text, name)

    def test_quick_settings_reserves_media_card_at_bottom(self):
        text = (QUICKSETTINGS / "QuickSettingsSidebar.qml").read_text(encoding="utf-8")
        self.assertIn("readonly property real mediaTopY:", text)
        self.assertIn("readonly property real primaryTopY: Math.round(root.topClearance)", text)
        self.assertIn("readonly property real maxSecondaryHeight:", text)
        self.assertIn("mediaHeight - cardGap * 2", text)

    def test_notification_list_masks_scroll_viewport_and_footer(self):
        text = (DASHBOARD / "notifications" / "NotificationList.qml").read_text(encoding="utf-8")
        self.assertIn("footer: Item {", text)
        self.assertIn("height: listView.popup ? 0 : 16", text)
        self.assertIn("layer.enabled: true", text)
        self.assertIn("layer.effect: OpacityMask", text)
        self.assertIn("topLeftRadius: 20", text)
        self.assertIn("bottomRightRadius: 20", text)
        self.assertIn("antialiasing: true", text)
        self.assertNotIn("NotificationStatusButton", text)

    def test_weather_forecast_card_panes_mask_bottom_corners(self):
        for name in ("DailyForecastTrendCard", "HourlyForecastTrendCard"):
            text = (WEATHER / f"{name}.qml").read_text(encoding="utf-8")
            self.assertIn("import Qt5Compat.GraphicalEffects", text, name)
            self.assertIn("id: trendPane", text, name)
            self.assertIn("layer.effect: OpacityMask", text, name)
            self.assertIn("width: trendPane.width", text, name)
            self.assertIn("height: trendPane.height", text, name)
            self.assertIn("bottomLeftRadius: 26", text, name)
            self.assertIn("bottomRightRadius: 26", text, name)
            self.assertIn("topLeftRadius: 0", text, name)
            self.assertIn("topRightRadius: 0", text, name)

    def test_dashboard_three_tab_sheet_and_tools_pane(self):
        sidebar = (DASHBOARD / "DashboardSidebar.qml").read_text(encoding="utf-8")
        content = (DASHBOARD / "DashboardSidebarContent.qml").read_text(encoding="utf-8")
        tools = (INFOTOOLS / "ToolsPane.qml").read_text(encoding="utf-8")

        self.assertIn("SidebarSheetFrame {", sidebar)
        self.assertIn("contentPadding: 0", sidebar)
        self.assertIn("id: unifiedIsland", sidebar)
        self.assertIn("PersonalizationConfig.dashboardSidebarWidth", sidebar)
        self.assertIn("id: bottomDivider", content)
        self.assertIn("id: activeIndicator", content)
        self.assertNotIn("showTrack", content)
        self.assertNotIn("M3.ButtonGroup", content)
        self.assertNotIn("M3.ButtonGroup", tools)
        self.assertNotIn("FilterChip", tools)
        self.assertIn("id: secondaryIndicator", tools)
        self.assertFalse((DASHBOARD / "ProfileHeaderCard.qml").exists())
        self.assertFalse((INFOTOOLS / "InfoToolDrawer.qml").exists())
        self.assertFalse((INFOTOOLS / "ToolSecondaryTabBar.qml").exists())
        self.assertFalse((INFOTOOLS / "ToolSecondaryTabButton.qml").exists())

    def test_tools_widgets_use_pure_qtquick_m3_tabs(self):
        todo = (INFOTOOLS / "TodoWidget.qml").read_text(encoding="utf-8")
        timer = (INFOTOOLS / "TimerWidget.qml").read_text(encoding="utf-8")
        self.assertNotIn("import QtQuick.Controls", todo)
        self.assertNotIn("SwipeView", todo)
        self.assertNotIn("M3.ButtonGroup", todo)
        self.assertNotIn("FilterChip", todo)
        self.assertNotIn("id: fabButton", todo)
        self.assertNotIn("import QtQuick.Controls", timer)
        self.assertNotIn("SwipeView", timer)
        self.assertNotIn("M3.ButtonGroup", timer)
        self.assertNotIn("FilterChip", timer)
        self.assertIn("signal tabChangeRequested(int tabIndex)", timer)
        stopwatch = (INFOTOOLS / "Stopwatch.qml").read_text(encoding="utf-8")
        self.assertIn("anchors.bottom: controlButtons.top", stopwatch)
        self.assertIn("anchors.bottomMargin: 16", stopwatch)


if __name__ == "__main__":
    unittest.main()
