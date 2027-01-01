import math
import unittest

from tests.utils import SHELL_DIR

SIDEBARS = SHELL_DIR / "plugins" / "sidebars"
DASHBOARD = SIDEBARS / "dashboard"
QUICKSETTINGS = SIDEBARS / "quicksettings"
INFOTOOLS = DASHBOARD / "infotools"
WEATHER = SIDEBARS / "dashboard" / "weather"


class SidebarScrollChromeTest(unittest.TestCase):
    def test_quick_settings_uses_unified_sheet_and_scroll_mask(self):
        qs_sidebar = (QUICKSETTINGS / "QuickSettingsSidebar.qml").read_text(encoding="utf-8")
        qs_panel = (QUICKSETTINGS / "QuickSettings.qml").read_text(encoding="utf-8")
        # Android 16/17 layout: borderless sheet (Plan B) or true frameless floating
        # controls (Plan A), with detached media island beneath the QS panel.
        self.assertNotIn("FloatingCardSurface {", qs_sidebar)
        self.assertNotIn("id: unifiedIsland", qs_sidebar)
        self.assertIn("SidebarSheetFrame {", qs_sidebar)
        self.assertIn("id: mediaIsland", qs_sidebar)
        self.assertIn("id: subViewSurface", qs_sidebar)
        self.assertIn("QuickSettings {", qs_sidebar)
        self.assertIn("SidebarFlickable {", qs_panel)
        self.assertIn("maskCornerRadius: M3Tokens.shape.large", qs_panel)
        self.assertIn("maskBottomCorners: !root.frameless || contentHeight > height + 1", qs_panel)
        self.assertIn("contentHeight: contentColumn.implicitHeight", qs_panel)
        # Main content order: compact top strip -> headerless paired sliders -> tile grid.
        self.assertIn("id: headerRow", qs_panel)
        self.assertNotIn("MediaPlayerCard {", qs_panel)
        self.assertLess(qs_panel.index("id: headerRow"), qs_panel.index("QuickSliders {"))
        self.assertLess(qs_panel.index("QuickSliders {"), qs_panel.index("AndroidQuickPanel {"))
        self.assertLess(qs_sidebar.index("SidebarSheetFrame {"), qs_sidebar.index("id: mediaIsland"))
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

    def test_quick_settings_supports_width_and_height_modes(self):
        text = (QUICKSETTINGS / "QuickSettingsSidebar.qml").read_text(encoding="utf-8")
        self.assertIn("M3Tokens.dp(PersonalizationConfig.quickSettingsWidth)", text)
        self.assertIn('readonly property bool fullHeight: PersonalizationConfig.quickSettingsHeightMode === "full"', text)
        self.assertIn("property real sheetHeight: root.fullHeight", text)
        self.assertIn("Math.min(root.maxSheetHeight, Math.max(M3Tokens.dp(260), root.subViewFloorHeight, root.desiredContentHeight))", text)
        self.assertIn("quickSettingsLoader.item ? Math.ceil(quickSettingsLoader.item.desiredHeight) : 0", text)
        self.assertIn("readonly property alias blurBackgroundItem: sheetFrame.blurItem", text)
        settings = (SIDEBARS / "SidebarAppearanceSection.qml").read_text(encoding="utf-8")
        self.assertIn('label: I18n.tr("Quick settings width")', settings)
        self.assertIn('label: I18n.tr("Quick settings height")', settings)
        self.assertIn("PersonalizationConfig.setQuickSettingsWidth", settings)
        self.assertIn("PersonalizationConfig.setQuickSettingsHeightMode", settings)

    def test_notification_list_masks_scroll_viewport_and_footer(self):
        text = (DASHBOARD / "notifications" / "NotificationList.qml").read_text(encoding="utf-8")
        self.assertIn("footer: Item {", text)
        self.assertIn("height: listView.popup ? 0 : 16", text)
        self.assertIn("layer.enabled: listView.visible && listView.count > 0 && !listView.popup", text)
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
