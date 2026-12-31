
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

SENTINEL_AXES = {"spacing", "innerPadding", "widgetPadding", "radius"}


def read(path: str) -> str:
    if str(path).endswith("PersonalizationConfig.qml"):
        return read_personalization(path)
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def js_var_body(content: str, header: str) -> str:
    """The assignment body of `var <header> = { ... }` (brace-balanced)."""
    match = re.search(rf"var {header} = \{{", content)
    assert match, f"{header} table not found"
    depth = 1
    pos = match.end()
    start = pos
    while pos < len(content):
        char = content[pos]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return content[start:pos]
        pos += 1
    raise AssertionError(f"{header} table is unbalanced")


def js_object_keys(body: str) -> set[str]:
    return set(re.findall(r'^\s{4}([a-zA-Z_][a-zA-Z0-9_]*):', body, re.M))


class BarDefaultsTest(unittest.TestCase):
    """The bar-level axes table: sentinels preserve the pre-D4c visual."""

    @classmethod
    def setUpClass(cls):
        cls.defaults = read(os.path.join(SERVICES_DIR, "bar", "BarDefaults.js"))

    def test_sentinel_geometry_axes(self):
        body = js_var_body(self.defaults, "DEFAULTS")
        for key in SENTINEL_AXES:
            self.assertIsNotNone(re.search(rf"^\s+{key}: -1,$", body, re.M), msg=key)

    def test_defaults_keep_pre_d4c_values(self):
        body = js_var_body(self.defaults, "DEFAULTS")
        checks = {
            "position": '"top"',
            "autoHide": "false",
            "backplate": "false",
            "lanePill": "true",
            "tint": "true",
            "widgetStyle": '"fused"',
            "capsuleRadius": '"pill"',
            "groupColor": '"layer1"',
            "barThickness": "36",
            "verticalThickness": "36",
            "edgeMargin": "12",
            "sideMargin": "16",
            "sideMarginPercent": "0",
            "squareCorners": "false",
            "fontScale": "1.0",
            "surfaceColor": '"default"',
            "surfaceTransparency": "-1",
            "borderEnabled": "false",
            "widgetTransparency": "1.0",
            "widgetOutlineEnabled": "false",
        }
        for key, value in checks.items():
            self.assertIn(f"\n    {key}: {value},", body, f"{key} default changed")

    def test_widget_style_vocabulary_includes_capsule_and_flat(self):
        match = re.search(r"var WIDGET_STYLES = \[(.*?)\];", self.defaults, re.S)
        self.assertIsNotNone(match)
        modes = set(re.findall(r'"([a-z]+)"', match.group(1)))
        self.assertEqual(modes, {"capsule", "fused", "flat"})

    def test_baselines_carry_the_normalized_values(self):
        self.assertIn("return style.vertical ? -4 : -7;", self.defaults)
        self.assertIn("if (style.isCapsule)", self.defaults)
        self.assertIn("return style.gapsOut;", self.defaults)
        self.assertIn("return 6;", self.defaults)

    def test_shadow_axes_are_registered_out(self):
        body = js_var_body(self.defaults, "DEFAULTS")
        for key in ("shadowIntensity", "shadowColor", "shadowDirection"):
            self.assertNotIn(f"\n    {key}:", body, f"{key} must not ship as a live axis")
        self.assertIn("\n    shadowEnabled: false,", body)
        self.assertIn("\n    shadowOpacity: 0.45,", body)

    def test_is_custom_color_guard(self):
        self.assertIn("function isCustomColor(value)", self.defaults)
        self.assertIn("function resolvedRadius(axes, styleRadius)", self.defaults)


class StoreShapeTest(unittest.TestCase):
    """The store: axes on the entry, derived views, no retired reads."""

    @classmethod
    def setUpClass(cls):
        cls.pc = read(os.path.join(SERVICES_DIR, "PersonalizationConfig.qml"))

    def test_normalize_bar_axes_covers_the_whole_table(self):
        defaults = read(os.path.join(SERVICES_DIR, "bar", "BarDefaults.js"))
        table = js_object_keys(js_var_body(defaults, "DEFAULTS"))
        match = re.search(r"function normalizeBarAxes\(raw\) \{(.*?)\n    \}", self.pc, re.S)
        self.assertIsNotNone(match, "normalizeBarAxes not found")
        body = match.group(1)
        missing = [key for key in table if not re.search(rf"\b{key}:", body)]
        self.assertEqual(missing, [], f"normalizeBarAxes misses axes: {missing}")

    def test_bar_level_views_are_derived_not_assigned(self):
        for prop in ("barPosition", "barScreenList", "barTint", "barThickness",
                     "barVerticalThickness", "barEdgeMargin"):
            self.assertRegex(
                self.pc,
                rf"readonly property \w+ {prop}: root\.activeBarConfig\(\)\.axes\.",
                msg=prop,
            )
        self.assertNotIn('setValue("barPosition"', self.pc)
        self.assertNotIn('setValue("barShowBackground"', self.pc)
        self.assertNotIn('setValue("barAutoHide"', self.pc)
        self.assertNotIn('setValue("barScreenList"', self.pc)

    def test_setters_write_through_the_entry(self):
        self.assertIn("function setBarAxis(key, value)", self.pc)
        for setter in ("setBarPosition", "setBarThickness", "setBarSideMarginPercent",
                       "setBarSpacing", "setBarInnerPadding", "setBarWidgetPadding",
                       "setBarSquareCorners", "setBarRadius", "setBarFontScale",
                       "setBarSurfaceColor", "setBarSurfaceTransparency",
                       "setBarBorderEnabled", "setBarWidgetOutlineEnabled",
                       "setBarWidgetTransparency"):
            self.assertIn(f"function {setter}(", self.pc)

    def test_widget_styles_api_retired(self):
        for gone in ("barWidgetStyleEntry", "setBarWidgetStyle(mode", "resetBarWidgetStyle",
                     "normalizedBarWidgetStyles", "property var barWidgetStyles"):
            self.assertNotIn(gone, self.pc, gone)
        for qml_path in bar_files(".qml"):
            content = read(str(qml_path))
            for gone in ("setBarWidgetStyle(mode", "resetBarWidgetStyle(", "barWidgetStyleEntry"):
                self.assertNotIn(gone, content, f"{qml_path.name} still reads {gone}")

    def test_entry_style_writers_are_uid_addressed(self):
        self.assertIn("function setBarEntryStyle(uid, key, value)", self.pc)
        self.assertIn("function resetBarEntryStyle(uid)", self.pc)

    def test_flat_bar_keys_left_the_section(self):
        match = re.search(r"function barSectionRaw\(\) \{(.*?)\n    \}", self.pc, re.S)
        self.assertIsNotNone(match)
        body = match.group(1)
        for key in ("position", "autoHide", "screenList", "showBackground", "cornerStyle",
                    "borderless", "groupColor", "widgetStyles", "barThickness",
                    "verticalThickness", "edgeMargin", "sideMargin"):
            self.assertNotIn(f'"{key}":', body, f"[bar] section still writes {key}")

    def test_sparse_configs_emit_axes(self):
        # D4e: per-entry diff — sparseBarConfigs folds every entry through
        # sparseBarConfigEntry, which carries the axes emission loop.
        match = re.search(r"function sparseBarConfigs\(\) \{(.*?)\n    \}", self.pc, re.S)
        self.assertIsNotNone(match)
        self.assertIn("sparseBarConfigEntry", match.group(1))
        entry = re.search(r"function sparseBarConfigEntry\((.*?)\n    \}", self.pc, re.S)
        self.assertIsNotNone(entry)
        self.assertIn("Object.keys(BarDefaults.DEFAULTS)", entry.group(1))


class ConsumptionTest(unittest.TestCase):
    """Lane hosts and BarGroup consume the axes; the fusion is SegmentRoles."""

    BAR_SURFACE_FONT_FILES = (
        "ClockWidget.qml", "Workspaces.qml", "Media.qml",
        "ActiveWindow.qml", "BatteryIndicator.qml", "WeatherBar.qml",
        "SysTray.qml", "Separator.qml", "CpuUsageWidget.qml",
        "LauncherButton.qml", "PowerButton.qml", "DynamicIsland.qml",
    )
    SETTINGS_SURFACE_FILES = (
        "BarManagerCard.qml", "BarSectionGrid.qml", "BarWidgetPickerPopup.qml",
        "BarModulesSection.qml",
        "BarLayoutSection.qml", "BarStyleSection.qml", "BarSegmentedRow.qml", "BarBehaviorSection.qml",
        "GeneralBarPage.qml", "BarWidgetPage.qml",
    )

    @classmethod
    def setUpClass(cls):
        # D4g: one host file serves both orientations.
        cls.content = read(bar_file("BarContent.qml"))
        cls.hosts = (cls.content,)
        cls.group = read(bar_file("BarCapsule.qml"))

    def test_lane_geometry_resolves_through_the_store(self):
        # D4e: the host resolves through its OWN entry's axes (per-bar);
        # the resolved* functions take the axes argument. D4g: the rail
        # keeps the vertical spacing ladder in the same file.
        self.assertIn("PersonalizationConfig.resolvedBarInnerPadding(root.axes)", self.content)
        self.assertIn("PersonalizationConfig.resolvedBarSpacing(false, root.axes)", self.content)
        self.assertIn("PersonalizationConfig.resolvedBarSpacing(true, root.axes)", self.content)
        for host in self.hosts:
            self.assertIn("property var barConfig: PersonalizationConfig.activeBarConfig()", host)
            self.assertIn("readonly property var axes: root.barConfig ? root.barConfig.axes : BarDefaults.defaults", host)
            self.assertIn("filterLayout(root.barConfig ? root.barConfig.lanes.left : [])", host)
        self.assertNotIn('borderless === "transparent" ? -7', self.content)
        self.assertNotIn("? -4 :", self.content)

    def test_segment_roles_fork_is_verbatim_dux(self):
        roles = read(bar_file("SegmentRoles.js"))
        self.assertIn("Fork & Trim: dux-shell", roles)
        self.assertIn('id === "spacer" || id === "separator" || id === "capsuleGroup"', roles)
        self.assertIn('roles[run[0]] = "first"', roles)

    def test_bargroup_consumes_segment_role_not_indices(self):
        self.assertIn('property string segmentRole: "solo"', self.group)
        self.assertIn('root.segmentRole === "first"', self.group)
        self.assertNotIn("property int currentIndex", self.group)
        self.assertNotIn("property int totalCount", self.group)
        for host in self.hosts:
            self.assertNotIn("totalCount:", host)
            self.assertRegex(host, r'segmentRole: root\.(left|middle|right)SegmentRoles\[index\] \?\? "solo"')

    def test_lane_roles_read_live_participation(self):
        for host in self.hosts:
            self.assertIn("function laneSegmentRoles(entries, repeater)", host)
        overflow = read(bar_file("BarOverflow.js"))
        self.assertIn("function segmentRoles(entries, repeater, SegmentRoles)", overflow)
        self.assertIn("participating.push(item === null ? true : item.hasContent);", overflow)
        self.assertIn("return BarOverflow.segmentRoles(entries, repeater, SegmentRoles);", self.content)

    def test_shell_radius_flows_through_one_alias(self):
        for host in self.hosts:
            self.assertIn("readonly property real shellRadius: PersonalizationConfig.resolvedBarShellRadius(Appearance.rounding.screenRounding, root.axes)", host)
        bar = read(bar_file("Bar.qml"))
        self.assertIn("readonly property real shellRadius: PersonalizationConfig.resolvedBarShellRadius(Appearance.rounding.screenRounding, barRoot.axes)", bar)
        self.assertIn("root.shellRadius", self.content)

    def test_flat_mode_capsule_chrome(self):
        self.assertIn("root.styleContext.capsuleFlat", self.group)
        self.assertIn("root.showsBackground", self.group)

    def test_widget_layer_axes_reach_the_capsule(self):
        # D4e: the capsule resolves through the injected per-bar axes.
        self.assertIn("property var barAxes: PersonalizationConfig.barAxes", self.group)
        self.assertIn("root.resolvedDefaultFill", self.group)
        self.assertIn("PersonalizationConfig.resolvedBarWidgetPadding(root.paintMaterialPill, root.barAxes)", self.group)
        self.assertIn("PersonalizationConfig.barWidgetOutlineWidth(", self.group)
        self.assertIn("PersonalizationConfig.barWidgetOutlineColor(", self.group)

    def test_percent_margin_replaces_the_px_axis_in_geometry(self):
        bar = read(bar_file("Bar.qml"))
        self.assertIn("readonly property real sideMarginPx", bar)
        self.assertIn("barRoot.sideMarginPx", bar)

    def test_bar_scale_singleton_registered_and_font_only(self):
        qmldir = read(bar_file("common/qmldir"))
        self.assertIn("singleton BarScale 1.0 BarScale.qml", qmldir)
        scale = read(bar_file("BarScale.qml"))
        self.assertIn("function fontFor(widgetBar, widgetEntry)", scale)
        self.assertIn("function iconFor(widgetBar, widgetEntry)", scale)
        self.assertIn("axes.fontScale", scale)
        self.assertIn("axes.iconScale", scale)

    def test_bar_surface_files_scale_type_reads(self):
        # Every NexusStyle.font.* read on a bar surface scales through
        # BarScale.font / BarScale.fontFor(...) or BarScale.icon / BarScale.iconFor(...).
        unscaled = re.compile(r"NexusStyle\.font\.[a-zA-Z]+(?![a-zA-Z])(?![^\n]*BarScale\.(font|icon))")
        for name in self.BAR_SURFACE_FONT_FILES:
            content = read(bar_file(name))
            reads = [m.group(0) for m in unscaled.finditer(content)
                     if not m.group(0).endswith("Weight")]
            self.assertEqual(reads, [], f"{name} has unscaled type reads: {reads}")

    def test_settings_surfaces_stay_unscaled(self):
        for name in self.SETTINGS_SURFACE_FILES:
            content = read(bar_file(name))
            self.assertNotIn("BarScale.font", content, f"{name} is settings surface, never scaled")

    def test_options_pages_stay_unscaled(self):
        options_dir = os.path.join(BAR_DIR, "options")
        for name in os.listdir(options_dir):
            if not name.endswith(".qml"):
                continue
            content = read(os.path.join(options_dir, name))
            self.assertNotIn("BarScale.font", content, f"options/{name} is settings surface")


class SettingsPageTest(unittest.TestCase):
    """The appearance tab exposes the D4c axes through named setters."""

    @classmethod
    def setUpClass(cls):
        cls.page = read(bar_file("BarLayoutSection.qml")) + "\n" + read(bar_file("BarStyleSection.qml"))
        cls.behavior = read(bar_file("BarBehaviorSection.qml"))

    def test_d4c_rows_exist(self):
        for call in ('PersonalizationConfig.setBarSideMarginPercent(', 'PersonalizationConfig.setBarSpacing(',
                     'PersonalizationConfig.setBarInnerPadding(', 'PersonalizationConfig.setBarWidgetPadding(',
                     'PersonalizationConfig.setBarFontScale(', 'PersonalizationConfig.setBarSquareCorners(',
                     'PersonalizationConfig.setBarRadius(', 'PersonalizationConfig.setBarSurfaceColor(',
                     'PersonalizationConfig.setBarSurfaceTransparency(', 'PersonalizationConfig.setBarBorderEnabled(',
                     'PersonalizationConfig.setBarWidgetOutlineEnabled(', 'PersonalizationConfig.setBarWidgetTransparency(',
                     'PersonalizationConfig.setBarBackplate('):
            self.assertIn(call, self.page, call)
        for call in ('PersonalizationConfig.setBarScreenList(', 'PersonalizationConfig.setBarAutoHideMode('):
            self.assertIn(call, self.behavior, call)

    def test_sentinel_rows_render_auto(self):
        self.assertIn('I18n.tr("Auto")', self.page)

    def test_no_direct_setvalue_on_bar_axes(self):
        self.assertNotIn('setValue("bar', self.page)


if __name__ == "__main__":
    unittest.main()
