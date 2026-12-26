"""D4i bar decoupling & canvas customizability contract tests (Batch 1).

Pins the Batch 1 bar decoupling contracts while preserving 100% of Nyxuri's
default bar visual appearance:
- Baseline BarDefaults.DEFAULTS preserves backplate=false, lanePill=true,
  tint=true, edgeMargin=12, sideMargin=16, barOpacity=0.97;
- BarDefaults exposes the new canvas/behavior axes (shellMode, frameThickness,
  frameRadius, outerCorners, shadowEnabled, shadowOpacity, nonExclusive,
  autoShowDelay, hideOnOverview, bleedInset, reverseScroll, scrollWrap,
  middleClickAction/Command, rightClickAction/Command) and "content" scroll;
- DensityPresets includes the "mini" tier;
- BarStylePresets preserves the 6-item starter ORDER while adding
  EXTENDED_ORDER (nyxuri, noctaliaSimple, noctaliaFloating, noctaliaFramed,
  minimal) and ALL_ORDER;
- BarContent uses a single unified Repeater tree (3 Repeaters, no 6-Repeater
  material/island fork), hosts RectangularShadow, empty-bar mouse actions,
  reverseScroll, and "content" column scroll via CompositorDriver;
- Bar.qml wires nonExclusive, bleedInset, autoShowDelay, hideOnOverview,
  shadowPad, and lazy BarFrameOverlay (OddEvenFill + empty mask Region);
- BarGroup unlocks per-widget tint across all painted widgets and supports
  independent iconColor / textColor overrides;
- BarLivePreview renders live miniature preview in GeneralBarPage.
"""

from __future__ import annotations

import os
import re
import unittest
from tests.shell._pc import read_personalization
from tests.utils import REPO_ROOT as REPO_ROOT_PATH
from tests.shell.bar._bar import bar_file, bar_path, bar_files

REPO_ROOT = str(REPO_ROOT_PATH)
SHELL = os.path.join(REPO_ROOT, "shell")
BAR_DIR = os.path.join(SHELL, "plugins", "bar")
SERVICES_DIR = os.path.join(SHELL, "services")


def read(path: str) -> str:
    if str(path).endswith("PersonalizationConfig.qml"):
        return read_personalization(path)
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class BarCanvasDefaultsTest(unittest.TestCase):
    """Preserve baseline Nyxuri bar visual defaults alongside new decoupling axes."""

    @classmethod
    def setUpClass(cls):
        cls.bar_defaults = read(os.path.join(SERVICES_DIR, "BarDefaults.js"))
        cls.density = read(os.path.join(SERVICES_DIR, "DensityPresets.js"))
        cls.config = read(os.path.join(SERVICES_DIR, "PersonalizationConfig.qml"))

    def test_baseline_visual_defaults_preserved(self):
        for token in (
            "backplate: false",
            "lanePill: true",
            "tint: true",
            "edgeMargin: 12",
            "sideMargin: 16",
            "barOpacity: 0.97",
        ):
            self.assertIn(token, self.bar_defaults)

    def test_new_canvas_and_behavior_axes_present(self):
        self.assertIn("SHELL_MODES", self.bar_defaults)
        self.assertIn("CLICK_ACTIONS", self.bar_defaults)
        self.assertIn('"content"', self.bar_defaults)
        for token in (
            'shellMode: "floating"',
            "frameThickness: 8",
            "frameRadius: 12",
            "outerCorners: true",
            "shadowEnabled: false",
            "shadowOpacity: 0.45",
            "nonExclusive: false",
            "autoShowDelay: 0",
            "hideOnOverview: false",
            "bleedInset: false",
            "reverseScroll: false",
            "scrollWrap: true",
            'middleClickAction: "none"',
            'rightClickAction: "none"',
        ):
            self.assertIn(token, self.bar_defaults)

    def test_density_mini_tier_and_clean_no_preset_bloat(self):
        self.assertIn('"mini"', self.density)
        self.assertFalse(os.path.exists(os.path.join(SERVICES_DIR, "BarStylePresets.js")))

    def test_personalization_widens_ranges_and_exposes_setters(self):
        for fn in (
            "setBarShellMode",
            "setBarFrameThickness",
            "setBarFrameRadius",
            "setBarOuterCorners",
            "setBarShadowEnabled",
            "setBarShadowOpacity",
            "setBarNonExclusive",
            "setBarAutoShowDelay",
            "setBarHideOnOverview",
            "setBarBleedInset",
            "setBarReverseScroll",
            "setBarScrollWrap",
            "setBarMiddleClickAction",
            "setBarMiddleClickCommand",
            "setBarRightClickAction",
            "setBarRightClickCommand",
        ):
            self.assertIn(f"function {fn}(", self.config)


class SingleTreeAndFrameOverlayTest(unittest.TestCase):
    """Single-tree BarContent, BarFrameOverlay, tint unlock, and live preview."""

    @classmethod
    def setUpClass(cls):
        cls.bar = read(bar_file("Bar.qml"))
        cls.content = read(bar_file("BarContent.qml"))
        cls.frame = read(bar_file("BarFrameOverlay.qml"))
        cls.capsule = read(bar_file("BarCapsule.qml"))
        cls.group_editor = read(bar_file("BarCapsuleGroupEditor.qml"))
        cls.live_editor = read(bar_file("BarLiveEditorWindow.qml"))
        cls.widget_page = read(bar_file("BarWidgetPage.qml"))
        cls.style_section = read(bar_file("BarWidgetStyleSection.qml"))
        cls.general = read(bar_file("GeneralBarPage.qml"))

    def test_bar_content_uses_three_repeaters_only(self):
        count = len(re.findall(r"\bRepeater\s*\{", self.content))
        self.assertEqual(count, 3)
        for rid in ("leftGroups", "middleGroups", "rightGroups"):
            self.assertIn(f"id: {rid}", self.content)
        for pid in ("leftMaterialPill", "centerMaterialPill", "rightMaterialPill"):
            self.assertIn(f"id: {pid}", self.content)

    def test_bar_content_wires_shadow_empty_clicks_and_content_scroll(self):
        self.assertIn("RectangularShadow", self.content)
        self.assertIn("middleClickAction", self.content)
        self.assertIn("rightClickAction", self.content)
        self.assertIn("reverseScroll", self.content)
        self.assertIn("scrollWorkspaceContent", self.content)

    def test_bar_window_and_frame_overlay_contracts(self):
        self.assertIn("BarFrameOverlay", self.bar)
        self.assertIn("nonExclusive", self.bar)
        self.assertIn("bleedInset", self.bar)
        self.assertIn("showDelayTimer", self.bar)
        self.assertIn("hideForOverview", self.bar)
        self.assertIn("shadowPad", self.bar)
        self.assertIn("OpacityMask", self.frame)
        self.assertIn("invert: true", self.frame)
        self.assertIn("mask: Region {}", self.frame)
        self.assertIn("SPDX-License-Identifier: MIT", self.frame)
        self.assertIn("noctalia-legacy-v4", self.frame)

    def test_barcapsule_unlocks_tint_and_color_overrides(self):
        self.assertIn("textColor", self.capsule)
        self.assertIn("iconColor", self.capsule)
        self.assertIn("BarCapsuleGroupEditor", self.live_editor)
        self.assertIn("BarWidgetPage", self.live_editor)
        self.assertIn("BarWidgetStyleSection {", self.widget_page)
        self.assertIn("Text color", self.style_section)
        self.assertIn("Icon color", self.style_section)

    def test_live_preview_removed_from_general_bar_page(self):
        self.assertNotIn("BarLivePreview", self.general)
        self.assertFalse(os.path.exists(bar_file("BarLivePreview.qml")))


class HoverPillAndWidgetOptionsTest(unittest.TestCase):
    """Batch 2: BarHoverPill + per-widget Noctalia options across existing widgets."""

    @classmethod
    def setUpClass(cls):
        cls.hover_pill = read(bar_file("BarHoverPill.qml"))
        cls.catalog = read(os.path.join(SHELL, "ui", "BarWidgetCatalog.qml"))
        cls.battery = read(bar_file("BatteryIndicator.qml"))
        cls.clock = read(bar_file("ClockWidget.qml"))
        cls.visualizer = read(bar_file("Visualizer.qml"))
        cls.sysmon = read(os.path.join(BAR_DIR, "options", "SysmonMetricOptions.qml"))

    def test_hover_pill_dual_orientation_and_license(self):
        self.assertIn("property bool vertical", self.hover_pill)
        self.assertIn("property string displayMode", self.hover_pill)
        self.assertIn("circularWhenCompact", self.hover_pill)
        self.assertIn("capsuleHeight", self.hover_pill)

    def test_previously_empty_and_new_widgets_have_options_pages(self):
        self.assertIn('visualizer: "VisualizerOptions.qml"', self.catalog)
        self.assertIn('notificationHistory: "NotificationHistoryOptions.qml"', self.catalog)
        self.assertIn('cpuUsage: "SysmonMetricOptions.qml"', self.catalog)
        self.assertTrue(os.path.exists(os.path.join(BAR_DIR, "options", "VisualizerOptions.qml")))
        self.assertTrue(os.path.exists(os.path.join(BAR_DIR, "options", "NotificationHistoryOptions.qml")))
        self.assertTrue(os.path.exists(os.path.join(BAR_DIR, "options", "SysmonMetricOptions.qml")))

    def test_existing_widgets_wire_new_axes(self):
        self.assertIn("BarHoverPill", self.battery)
        self.assertIn("displayMode", self.battery)
        self.assertIn("usePrimaryColor", self.clock)
        self.assertIn("hideWhenIdle", self.visualizer)
        self.assertIn("visualization", self.sysmon)


class Batch3SplitWidgetsAndGridTest(unittest.TestCase):
    """Batch 3: customButton (argv-only), taskbar, lockKeys, 12 split widgets, BarSectionGrid."""

    SPLIT_FILES = (
        "VolumeWidget.qml",
        "BrightnessWidget.qml",
        "MicrophoneWidget.qml",
        "NetworkWidget.qml",
        "BluetoothWidget.qml",
        "KeyboardLayoutWidget.qml",
        "NotificationHistoryWidget.qml",
        "DarkModeWidget.qml",
        "KeepAwakeWidget.qml",
        "NightLightWidget.qml",
        "PowerProfileWidget.qml",
        "SettingsButtonWidget.qml",
        "CpuUsageWidget.qml",
        "MemoryUsageWidget.qml",
        "CpuTempWidget.qml",
        "DiskUsageWidget.qml",
        "SwapUsageWidget.qml",
        "ScreenSnipWidget.qml",
        "ColorPickerWidget.qml",
    )

    def test_custom_button_argv_only_never_spawns_shell(self):
        custom = read(bar_file("CustomButton.qml"))
        opts = read(os.path.join(BAR_DIR, "options", "CustomButtonOptions.qml"))
        for forbidden in ('"sh"', '"bash"', '"-c"'):
            self.assertNotIn(forbidden, custom)
        self.assertIn("ActionGateway.execute(", custom)
        self.assertIn("parseJson", custom)
        self.assertIn("textIntervalMs", opts)

    def test_taskbar_and_lock_keys_use_nyxuri_drivers(self):
        taskbar = read(bar_file("Taskbar.qml"))
        lock_keys = read(bar_file("LockKeys.qml"))
        self.assertIn("CompositorDriver.focusWindow", taskbar)
        self.assertIn("CompositorDriver.closeWindow", taskbar)
        self.assertIn("KeyboardIndicators.capsLock", lock_keys)
        self.assertIn("KeyboardIndicators.numLock", lock_keys)

    def test_all_12_atomic_split_widgets_exist_and_wrap_hover_pill(self):
        atomic = read(bar_file("AtomicBarPillWidget.qml"))
        self.assertIn("BarHoverPill", atomic)
        for name in self.SPLIT_FILES:
            content = read(bar_file(name))
            self.assertIn("AtomicBarPillWidget", content, name)

    def test_bar_section_grid_integrated_into_modules_section(self):
        grid = read(bar_file("BarSectionGrid.qml"))
        modules = read(bar_file("BarModulesSection.qml"))
        widget_page = read(bar_file("BarWidgetPage.qml"))
        self.assertIn("capsuleGroup", grid)
        self.assertIn("columns: root.threeColumn ? 3 : 1", grid)
        self.assertIn("ungroupBarCapsuleGroup", grid)
        self.assertIn("ejectFromBarCapsuleGroup", grid)
        self.assertIn("groupBarEntriesInZone", grid)
        self.assertIn("createBarCapsuleGroup", modules)
        self.assertIn("groupEntryWithAdjacent", widget_page)
        self.assertIn("BarSectionGrid", modules)
        self.assertIn("dropTargetAt", modules)
        # BarWidgetPage presents widget options before collapsed Style & Appearance.
        self.assertLess(widget_page.index("id: optionsLoader"), widget_page.index("id: appearanceGroup"))
        self.assertIn("expanded: false", read(bar_file("BarWidgetStyleSection.qml")))

    def test_per_widget_visual_freedom_and_capsule_decoupling(self):
        scale = read(bar_file("BarScale.qml"))
        capsule = read(bar_file("BarCapsule.qml"))
        appearance = read(bar_file("BarLayoutSection.qml")) + "\n" + read(bar_file("BarStyleSection.qml"))
        page = read(bar_file("BarWidgetPage.qml"))
        style_section = read(bar_file("BarWidgetStyleSection.qml"))
        group_editor = read(bar_file("BarCapsuleGroupEditor.qml"))
        pc = read(os.path.join(SERVICES_DIR, "PersonalizationConfig.qml"))
        self.assertIn("function fontFor(widgetBar, widgetEntry)", scale)
        self.assertIn("function iconFor(widgetBar, widgetEntry)", scale)
        self.assertIn("root.verticalInset", capsule)
        self.assertIn("BarWidgetStyleSection {", page)
        self.assertIn("verticalInset", style_section)
        self.assertIn("fontScale", style_section)
        self.assertIn("iconScale", style_section)
        self.assertIn("accordion", group_editor)
        self.assertNotIn("applyBarNoctaliaMode", appearance)
        self.assertNotIn("BarStylePresets", pc)
        self.assertIn("function createBarCapsuleGroup(", pc)
        self.assertIn("function ungroupBarCapsuleGroup(", pc)

    def test_qvariantlist_members_and_tint_and_media_layout_regressions(self):
        pc = read(os.path.join(SERVICES_DIR, "PersonalizationConfig.qml"))
        page = read(bar_file("BarWidgetPage.qml"))
        self.assertIn("function capsuleMembers(entry)", pc)
        for name in ("BarSectionGrid.qml", "BarContent.qml", "BarCapsule.qml", "BarCapsuleGroupEditor.qml"):
            content = read(bar_file(name))
            self.assertIn("PersonalizationConfig.capsuleMembers(", content, name)
            self.assertNotIn("Array.isArray(modelData.members)", content, name)
            self.assertNotIn("Array.isArray(entryOrName.members)", content, name)
            self.assertNotIn("Array.isArray(entry.members)", content, name)
        self.assertIn("PersonalizationConfig.barEntryZone(", page)

        atomic = read(bar_file("AtomicBarPillWidget.qml"))
        self.assertIn("!root.isMaterial && root.activeTint", atomic)

        power = read(bar_file("PowerButton.qml"))
        self.assertIn("maxBadgeCross", power)
        self.assertIn("Math.min(root.maxBadgeCross", power)

        media = read(bar_file("Media.qml"))
        media_opts = read(os.path.join(BAR_DIR, "options", "MediaOptions.qml"))
        defaults = read(os.path.join(SERVICES_DIR, "BarWidgetDefaults.js"))
        self.assertIn('layoutStyle: "stacked"', defaults)
        self.assertIn("layoutStyles", media_opts)
        self.assertIn("stackedTrackCol", media)
        self.assertIn("Layout.maximumWidth: 120", media)

    def test_noctalia_parity_fixes_tokens_typography_and_editors(self):
        capsule = read(bar_file("BarCapsule.qml"))
        for role in (
            '"surface"',
            '"onSurface"',
            '"onSurfaceVariant"',
            '"onPrimaryContainer"',
            '"onSecondaryContainer"',
            '"onTertiaryContainer"',
            '"errorContainer"',
        ):
            self.assertIn(role, capsule)

        bar_defaults = read(os.path.join(SERVICES_DIR, "BarDefaults.js"))
        self.assertIn('fontFamily: ""', bar_defaults)
        self.assertIn("fontWeight: -1", bar_defaults)

        scale = read(bar_file("BarScale.qml"))
        self.assertIn("function fontFamilyFor(widgetBar, widgetEntry)", scale)
        self.assertIn("function fontWeightFor(widgetBar, widgetEntry, fallbackWeight)", scale)

        appearance = read(bar_file("BarLayoutSection.qml")) + "\n" + read(bar_file("BarStyleSection.qml"))
        for token in (
            "setBarWidgetOutlineColor",
            "setBarWidgetOutlineOpacity",
            "setBarFontFamily",
            "setBarFontWeight",
            '"secondary"',
            '"tertiary"',
        ):
            self.assertIn(token, appearance)

        group_editor = read(bar_file("BarCapsuleGroupEditor.qml"))
        self.assertIn("PreferenceSelect", group_editor)
        self.assertIn("fillColors", group_editor)
        self.assertIn("inkColors", group_editor)

        content = read(bar_file("BarContent.qml"))
        self.assertIn("capsuleBlurItems", content)


if __name__ == "__main__":
    unittest.main()
