import math
import unittest

from tests.utils import SHELL_DIR

SIDEBARS = SHELL_DIR / "plugins" / "sidebars"
DASHBOARD = SIDEBARS / "dashboard"
QUICKSETTINGS = SIDEBARS / "quicksettings"
INFOTOOLS = DASHBOARD / "infotools"
WEATHER = DASHBOARD / "weather"


class SidebarScrollChromeTest(unittest.TestCase):
    def test_quick_settings_primary_masks_bottom_corners_only(self):
        text = (QUICKSETTINGS / "QuickSettings.qml").read_text(encoding="utf-8")
        self.assertIn("maskCornerRadius: 20", text)
        self.assertIn("maskTopCorners: false", text)
        self.assertIn("maskBottomCorners: true", text)
        flickable = (SIDEBARS / "common" / "SidebarFlickable.qml").read_text(encoding="utf-8")
        self.assertIn("layer.enabled: root.maskCornerRadius > 0 && (root.maskTopCorners || root.maskBottomCorners)", flickable)
        self.assertIn("maskSource: Rectangle", flickable)
        self.assertIn("antialiasing: true", flickable)

    def test_quick_settings_subviews_mask_both_corners(self):
        for name in ("NetworkContent", "BluetoothContent", "AudioContent", "MicrophoneContent", "IdleContent"):
            text = (QUICKSETTINGS / f"{name}.qml").read_text(encoding="utf-8")
            self.assertIn("maskCornerRadius: 20", text, name)
            self.assertIn("maskTopCorners: true", text, name)
            self.assertIn("maskBottomCorners: true", text, name)
        night = (QUICKSETTINGS / "NightModeContent.qml").read_text(encoding="utf-8")
        self.assertIn("GammaControlPage {", night)
        self.assertIn("maskCornerRadius: 20", night)
        scaffold = (SHELL_DIR / "ui" / "preferences" / "NexusPageBase.qml").read_text(encoding="utf-8")
        self.assertIn("layer.enabled: root.maskCornerRadius > 0", scaffold)
        self.assertIn("topLeftRadius: root.maskTopCorners ? root.maskCornerRadius : 0", scaffold)
        self.assertIn("bottomRightRadius: root.maskBottomCorners ? root.maskCornerRadius : 0", scaffold)

    def test_quick_settings_primary_height_is_protected_from_secondary_reserve(self):
        text = (QUICKSETTINGS / "QuickSettingsSidebar.qml").read_text(encoding="utf-8")
        self.assertIn(
            "readonly property real minPrimaryHeight: Math.min(primaryNaturalHeight, Math.max(0, availableTotalHeight - mediaHeight - cardGap))",
            text,
        )
        self.assertIn(
            "readonly property real targetPrimaryHeight: Math.round(Math.min(primaryNaturalHeight, Math.max(minPrimaryHeight, availableTotalHeight - mediaHeight - cardGap - secondaryReserve)))",
            text,
        )

    def test_notification_list_masks_scroll_viewport_and_footer(self):
        text = (DASHBOARD / "notifications" / "NotificationList.qml").read_text(encoding="utf-8")
        self.assertIn("footer: Item {", text)
        self.assertIn("height: listView.popup ? 0 : 16", text)
        self.assertIn("layer.enabled: true", text)
        self.assertIn("layer.effect: OpacityMask", text)
        self.assertIn("topLeftRadius: 16", text)
        self.assertIn("bottomRightRadius: 16", text)
        self.assertIn("antialiasing: true", text)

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

    def test_dashboard_720_prioritizes_profile_height(self):
        sidebar = (DASHBOARD / "DashboardSidebar.qml").read_text(encoding="utf-8")
        content = (DASHBOARD / "DashboardSidebarContent.qml").read_text(encoding="utf-8")
        profile = (DASHBOARD / "ProfileHeaderCard.qml").read_text(encoding="utf-8")
        personalization = (SHELL_DIR / "services" / "PersonalizationConfig.qml").read_text(encoding="utf-8")
        metrics = (SHELL_DIR / "commons" / "Metrics.qml").read_text(encoding="utf-8")

        self.assertIn("Math.max(0.75, Math.min(1.0, layoutHeight / 1300))", sidebar)
        self.assertIn("Math.round(NexusStyle.padding.large * uiScale)", sidebar)
        self.assertIn("Math.round(NexusStyle.spacing.medium * uiScale)", sidebar)
        self.assertIn("Math.ceil((infoDrawer && infoDrawer.implicitHeight", sidebar)
        self.assertIn("Math.ceil((sidebarContentLoader.item ? sidebarContentLoader.item.desiredPrimaryHeight : (isInfoView ? 300 : 620)) * uiScale + cardPad * 2)", sidebar)
        self.assertIn("readonly property real targetPrimaryHeight: Math.round(Math.min(primaryNaturalHeight, availableTotalHeight))", sidebar)
        self.assertIn("readonly property real availableAfterPrimary: Math.max(0, availableTotalHeight - targetPrimaryHeight - cardGap * 2)", sidebar)
        self.assertIn("readonly property real targetDrawerHeight: isInfoView ? Math.min(naturalDrawerHeight, availableAfterPrimary) : 0", sidebar)
        self.assertIn("readonly property bool notificationsCompact: isInfoView && !emptyNotificationsCollapsed && maxNotificationHeight < Math.ceil(160 * uiScale)", sidebar)
        self.assertIn("return maxNotificationHeight >= naturalNotificationHeight ? Math.round(naturalNotificationHeight) : 0;", sidebar)
        self.assertNotIn("maxPrimaryHeight", sidebar)
        self.assertIn("Math.ceil(52 + NexusStyle.spacing.medium", content)
        self.assertIn("coverHeight: Math.round(width / 2.5)", profile)
        self.assertIn("profileAreaHeight: 112", profile)
        self.assertIn("property int sidebarWidth: 420", personalization)
        self.assertIn("readonly property real sidebarWidthComfortable: 540 * root.scale", metrics)
        self.assertIn("configuredBaseWidth: PersonalizationConfig.sidebarWidth === 420 ? Metrics.sidebarWidthComfortable", sidebar)
        drawer = (INFOTOOLS / "InfoToolDrawer.qml").read_text(encoding="utf-8")
        self.assertIn("implicitHeight: collapsed ? collapsedRow.implicitHeight : 336", drawer)

        def layout(available_total_height, layout_height, sidebar_width=459, notification_natural=None):
            ui_scale = max(0.75, min(1.0, layout_height / 1300))
            card_pad = round(16 * ui_scale)
            card_gap = round(12 * ui_scale)
            content_width = sidebar_width / ui_scale - 32
            cover_height = round(content_width / 2.5)
            profile_height = cover_height + 112
            desired_primary = math.ceil(52 + 12 + profile_height)
            primary_natural = math.ceil(desired_primary * ui_scale + card_pad * 2)
            drawer_natural = math.ceil(336 * ui_scale + card_pad * 2)
            target_primary = round(min(primary_natural, available_total_height))
            available_after_primary = max(0, available_total_height - target_primary - card_gap * 2)
            target_drawer = min(drawer_natural, available_after_primary)
            drawer_top = round(max(0, available_total_height - target_drawer))
            notification_top = round(target_primary + card_gap)
            max_notification = max(0, drawer_top - card_gap - notification_top)
            empty_collapsed = max_notification < math.ceil(160 * ui_scale)
            compact_height = math.ceil(52 * ui_scale + card_pad * 2)
            natural_notification = notification_natural or math.ceil(156 * ui_scale + card_pad * 2)
            if empty_collapsed:
                target_notification = compact_height if max_notification >= compact_height else 0
            else:
                target_notification = round(
                    min(max_notification, max(min(math.ceil(160 * ui_scale), max_notification), natural_notification))
                )
            return {
                "profile": primary_natural,
                "primary": target_primary,
                "drawer": target_drawer,
                "notification": target_notification,
                "max_notification": max_notification,
                "compact_height": compact_height,
                "compact": empty_collapsed,
                "drawer_natural": drawer_natural,
                "notification_natural": natural_notification,
            }

        for sidebar_width in (459, 320, 640):
            at_720 = layout(642, 720, sidebar_width)
            self.assertEqual(at_720["primary"], at_720["profile"])
            self.assertGreaterEqual(at_720["primary"], at_720["profile"])
            self.assertGreater(at_720["drawer"], 0)
            self.assertTrue(at_720["compact"])

        at_720_default = layout(642, 720, 459)
        self.assertEqual(at_720_default["drawer"], at_720_default["drawer_natural"])
        self.assertEqual(at_720_default["notification"], 0)
        at_720_narrow = layout(642, 720, 320)
        self.assertEqual(at_720_narrow["notification"], at_720_narrow["compact_height"])
        self.assertEqual(at_720_narrow["drawer"], at_720_narrow["drawer_natural"])
        at_720_wide = layout(642, 720, 640)
        self.assertLess(at_720_wide["drawer"], at_720_wide["drawer_natural"])
        self.assertEqual(at_720_wide["notification"], 0)

        at_768 = layout(688, 768, 459)
        self.assertEqual(at_768["primary"], at_768["profile"])
        self.assertTrue(at_768["compact"])
        self.assertEqual(at_768["notification"], at_768["compact_height"])
        self.assertLess(at_768["notification"], at_768["notification_natural"])

        at_low = layout(500, 720, 459)
        self.assertEqual(at_low["primary"], at_low["profile"])
        self.assertLess(at_low["drawer"], at_low["drawer_natural"])
        self.assertEqual(at_low["notification"], 0)

        at_1080 = layout(1000, 1080, 459)
        self.assertEqual(at_1080["primary"], at_1080["profile"])
        self.assertEqual(at_1080["drawer"], at_1080["drawer_natural"])
        self.assertFalse(at_1080["compact"])
        self.assertEqual(at_1080["notification"], at_1080["notification_natural"])

        at_1080_long = layout(1000, 1080, 459, notification_natural=600)
        self.assertEqual(at_1080_long["primary"], at_1080_long["profile"])
        self.assertFalse(at_1080_long["compact"])
        self.assertEqual(at_1080_long["notification"], at_1080_long["max_notification"])
        self.assertGreater(at_1080_long["notification"], at_1080["notification"])
        self.assertLess(at_1080_long["notification"], at_1080_long["notification_natural"])

    def test_info_tool_drawer_scrim_and_list_bottom_clearance(self):
        todo = (INFOTOOLS / "TodoWidget.qml").read_text(encoding="utf-8")
        self.assertIn("radius: NexusStyle.rounding.largeIncreased", todo)
        self.assertNotIn("radius: Appearance.rounding.small", todo)
        self.assertIn("listBottomPadding: root.fabSize + root.fabMargins * 2", todo)
        self.assertIn("anchors.rightMargin: root.fabMargins", todo)
        self.assertIn("anchors.bottomMargin: root.fabMargins", todo)
        drawer = (INFOTOOLS / "InfoToolDrawer.qml").read_text(encoding="utf-8")
        self.assertIn("radius: NexusStyle.rounding.largeIncreased", drawer)
        self.assertIn("anchors.rightMargin: 10", drawer)
        task_list = (INFOTOOLS / "TaskList.qml").read_text(encoding="utf-8")
        self.assertIn("anchors.bottomMargin: root.listBottomPadding", task_list)
        stopwatch = (INFOTOOLS / "Stopwatch.qml").read_text(encoding="utf-8")
        self.assertIn("anchors.bottom: controlButtons.top", stopwatch)
        self.assertIn("anchors.bottomMargin: 16", stopwatch)


if __name__ == "__main__":
    unittest.main()
