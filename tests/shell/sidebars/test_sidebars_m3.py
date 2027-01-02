"""Contract, JS behavior, and offscreen Qt6 runtime tests for Nyxuri sidebars."""
from __future__ import annotations

import json
import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

SHELL = REPO_ROOT / "shell"
SIDEBARS = SHELL / "plugins" / "sidebars"
QUICKSETTINGS = SIDEBARS / "quicksettings"
COMMON = SIDEBARS / "common"
DASHBOARD = SIDEBARS / "dashboard"
QML_RUNNER = Path("/usr/lib/qt6/bin/qml")


def _balanced(text: str, start: int, open_ch: str, close_ch: str) -> str:
    idx = text.index(open_ch, start)
    depth = 0
    for j in range(idx, len(text)):
        if text[j] == open_ch:
            depth += 1
        elif text[j] == close_ch:
            depth -= 1
            if depth == 0:
                return text[idx : j + 1]
    raise ValueError(f"Unbalanced {open_ch}")


def _fn_source(path: Path, name: str) -> str:
    text = path.read_text(encoding="utf-8")
    idx = text.index(f"function {name}(")
    return text[idx : text.index("{", idx)] + _balanced(text, idx, "{", "}")


def _run_node(script: str):
    out = subprocess.run(["node", "-"], input=script, capture_output=True, text=True, check=True)
    return json.loads(out.stdout.strip().splitlines()[-1])


def _setup_mock_qs_tree(tmp: Path) -> Path:
    imports = tmp / "imports"
    commons = imports / "qs" / "commons"
    i18n = commons / "i18n"
    ui = imports / "qs" / "ui"
    m3 = ui / "m3"
    services = imports / "qs" / "services"
    for d in (i18n, m3, services):
        d.mkdir(parents=True)

    (imports / "qs" / "qmldir").write_text("module qs\n", encoding="utf-8")
    (commons / "qmldir").write_text(
        "module qs.commons\n"
        "singleton Appearance 1.0 Appearance.qml\n"
        "singleton Fonts 1.0 Fonts.qml\n"
        "singleton M3Motion 1.0 M3Motion.qml\n"
        "singleton M3Tokens 1.0 M3Tokens.qml\n",
        encoding="utf-8",
    )
    for name in ("M3Motion.qml", "M3Tokens.qml"):
        os.symlink(SHELL / "commons" / name, commons / name)
    (commons / "Appearance.qml").write_text(
        "pragma Singleton\nimport QtQuick\nQtObject {\n"
        "  readonly property bool animationsEnabled: false\n"
        "  readonly property string motionScheme: 'expressive'\n"
        "  readonly property real motionSpeedScale: 1.0\n"
        "  readonly property bool reducedMotion: false\n"
        "  readonly property real densityScale: 1.0\n"
        "  readonly property real cornerRadiusScale: 1.0\n"
        "  readonly property real uiFontScale: 1.0\n"
        "  readonly property QtObject m3colors: QtObject {\n"
        "    readonly property bool darkmode: true\n"
        "    readonly property color m3surface: '#111417'\n"
        "    readonly property color m3surfaceDim: '#111417'\n"
        "    readonly property color m3surfaceBright: '#373a3d'\n"
        "    readonly property color m3surfaceContainerLowest: '#0a0f11'\n"
        "    readonly property color m3surfaceContainerLow: '#191c1f'\n"
        "    readonly property color m3surfaceContainer: '#1b2023'\n"
        "    readonly property color m3surfaceContainerHigh: '#252b2d'\n"
        "    readonly property color m3surfaceContainerHighest: '#303638'\n"
        "    readonly property color m3onSurface: '#dee3e6'\n"
        "    readonly property color m3onSurfaceVariant: '#bfc8cc'\n"
        "    readonly property color m3outline: '#899296'\n"
        "    readonly property color m3outlineVariant: '#40484c'\n"
        "    readonly property color m3primary: '#88d0ec'\n"
        "    readonly property color m3onPrimary: '#003544'\n"
        "    readonly property color m3primaryContainer: '#004d61'\n"
        "    readonly property color m3onPrimaryContainer: '#b8eaff'\n"
        "    readonly property color m3primaryFixed: '#b8eaff'\n"
        "    readonly property color m3primaryFixedDim: '#88d0ec'\n"
        "    readonly property color m3onPrimaryFixed: '#001f29'\n"
        "    readonly property color m3onPrimaryFixedVariant: '#004d61'\n"
        "    readonly property color m3secondary: '#b4cad5'\n"
        "    readonly property color m3onSecondary: '#1f333c'\n"
        "    readonly property color m3secondaryContainer: '#354a53'\n"
        "    readonly property color m3onSecondaryContainer: '#cfe6f1'\n"
        "    readonly property color m3tertiary: '#d8bce0'\n"
        "    readonly property color m3onTertiary: '#3c2944'\n"
        "    readonly property color m3tertiaryContainer: '#533f5c'\n"
        "    readonly property color m3onTertiaryContainer: '#f4d9fc'\n"
        "    readonly property color m3error: '#ffb4ab'\n"
        "    readonly property color m3onError: '#690005'\n"
        "    readonly property color m3errorContainer: '#93000a'\n"
        "    readonly property color m3onErrorContainer: '#ffdad6'\n"
        "    readonly property color m3inverseSurface: '#dee3e6'\n"
        "    readonly property color m3inverseOnSurface: '#2e3134'\n"
        "    readonly property color m3inversePrimary: '#006780'\n"
        "    readonly property color m3scrim: '#000000'\n"
        "    readonly property color m3shadow: '#000000'\n"
        "    readonly property color m3success: '#7dd881'\n"
        "  }\n"
        "  function applyAlpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a); }\n"
        "}\n",
        encoding="utf-8",
    )
    (commons / "Fonts.qml").write_text(
        "pragma Singleton\nimport QtQuick\nQtObject {\n"
        "  readonly property string ui: 'sans-serif'\n"
        "  readonly property string mono: 'monospace'\n"
        "  readonly property string numeric: 'monospace'\n"
        "  readonly property string expressive: 'sans-serif'\n"
        "  readonly property string materialSymbolsRounded: 'sans-serif'\n"
        "  readonly property string materialSymbolsOutlined: 'sans-serif'\n"
        "  readonly property int renderType: Text.NativeRendering\n"
        "  readonly property int hintingPreference: Font.PreferDefaultHinting\n"
        "}\n",
        encoding="utf-8",
    )
    (i18n / "qmldir").write_text("module qs.commons.i18n\nsingleton I18n 1.0 I18n.qml\n", encoding="utf-8")
    (i18n / "I18n.qml").write_text(
        "pragma Singleton\nimport QtQuick\nQtObject { function tr(s) { return s; } }\n",
        encoding="utf-8",
    )
    (ui / "qmldir").write_text(
        "module qs.ui\n"
        "MaterialSymbol 1.0 MaterialSymbol.qml\n"
        "PopupToolTip 1.0 PopupToolTip.qml\n",
        encoding="utf-8",
    )
    (ui / "MaterialSymbol.qml").write_text((SHELL / "ui" / "MaterialSymbol.qml").read_text(encoding="utf-8"), encoding="utf-8")
    (ui / "PopupToolTip.qml").write_text(
        "import QtQuick\nItem {\n"
        "  property string text: ''\n"
        "  property bool extraVisibleCondition: false\n"
        "  property bool alternativeVisibleCondition: false\n"
        "  visible: false\n"
        "}\n",
        encoding="utf-8",
    )
    m3_files = sorted(p.name for p in (SHELL / "ui" / "m3").glob("*.qml"))
    (m3 / "qmldir").write_text(
        "module qs.ui.m3\n" + "\n".join(f"{Path(n).stem} 1.0 {n}" for n in m3_files) + "\n",
        encoding="utf-8",
    )
    for n in m3_files:
        os.symlink(SHELL / "ui" / "m3" / n, m3 / n)
    effects = ui / "effects"
    effects.mkdir(parents=True, exist_ok=True)
    (effects / "qmldir").write_text(
        "module qs.ui.effects\n"
        "OuterShadowEffect 1.0 OuterShadowEffect.qml\n",
        encoding="utf-8",
    )
    os.symlink(SHELL / "ui" / "effects" / "OuterShadowEffect.qml", effects / "OuterShadowEffect.qml")
    os.symlink(SHELL / "ui" / "effects" / "shaders", effects / "shaders")
    (services / "qmldir").write_text(
        "module qs.services\n"
        "singleton PersonalizationConfig 1.0 PersonalizationConfig.qml\n",
        encoding="utf-8",
    )
    (services / "PersonalizationConfig.qml").write_text(
        "pragma Singleton\nimport QtQuick\nQtObject {\n"
        "  property real sidebarOpacity: 0.92;\n"
        "  property real shellBackgroundOpacity: 0.95;\n"
        "  property bool sidebarFramed: true;\n"
        "  property int dashboardSidebarWidth: 420;\n"
        "  property int quickSettingsWidth: 440;\n"
        "  property string quickSettingsHeightMode: 'auto';\n"
        "}\n",
        encoding="utf-8",
    )
    return imports


class TestSidebarsRefresh(unittest.TestCase):
    def test_inir_dialects_fully_trimmed_from_sidebars(self):
        forbidden = (
            "zzzEverywhere",
            "angelEverywhere",
            "regaliaEverywhere",
            "inirEverywhere",
            "auroraEverywhere",
            "editorialEverywhere",
            "GlassBackground",
            "RegaliaPlate",
            "ZzzPanelBackdrop",
            "MascotImage",
            "Config.options",
        )
        for qml in sorted(SIDEBARS.rglob("*.qml")):
            src = qml.read_text(encoding="utf-8")
            for token in forbidden:
                self.assertNotIn(token, src, f"{qml.relative_to(SHELL)} leaked upstream dialect token: {token}")

    def test_single_domain_relocations_and_retired_experimental_files(self):
        self.assertFalse((SHELL / "ui" / "WidgetPanel.qml").exists())
        self.assertFalse((SHELL / "ui" / "SidebarFlickable.qml").exists())
        self.assertTrue((COMMON / "WidgetPanel.qml").is_file())
        self.assertTrue((COMMON / "SidebarFlickable.qml").is_file())
        self.assertTrue((COMMON / "FloatingIsland.qml").is_file())
        self.assertTrue((COMMON / "SidebarSheetFrame.qml").is_file())
        self.assertTrue((COMMON / "SectionLabel.qml").is_file())
        self.assertTrue((COMMON / "SegmentedGroup.qml").is_file())
        self.assertTrue((DASHBOARD / "infotools" / "ToolsPane.qml").is_file())
        # Active quicksettings main panel files
        for restored in (
            QUICKSETTINGS / "QuickSettingsSidebar.qml",
            QUICKSETTINGS / "QuickSettings.qml",
            QUICKSETTINGS / "QuickSliders.qml",
            QUICKSETTINGS / "AndroidQuickPanel.qml",
            QUICKSETTINGS / "QuickToggleButton.qml",
            QUICKSETTINGS / "QuickToggleGroup.qml",
        ):
            self.assertTrue(restored.is_file(), f"restored file missing: {restored}")
        # Removed legacy/experimental files and retired dashboard wrappers
        for retired in (
            SHELL / "ui" / "legacy" / "QuickMaterialSlider.qml",
            COMMON / "FloatingCardSurface.qml",
            COMMON / "SettingsSection.qml",
            QUICKSETTINGS / "SettingsActionRow.qml",
            QUICKSETTINGS / "QuickSettingsFooter.qml",
            DASHBOARD / "ProfileHeaderCard.qml",
            DASHBOARD / "infotools" / "InfoToolDrawer.qml",
            DASHBOARD / "infotools" / "ToolSecondaryTabBar.qml",
            DASHBOARD / "infotools" / "ToolSecondaryTabButton.qml",
            DASHBOARD / "notifications" / "NotificationStatusButton.qml",
            QUICKSETTINGS / "ControlTile.qml",
            QUICKSETTINGS / "ControlTileGrid.qml",
            QUICKSETTINGS / "ControlSlidersBlock.qml",
            QUICKSETTINGS / "ControlFooterBar.qml",
            QUICKSETTINGS / "ControlDetailHost.qml",
            QUICKSETTINGS / "VerticalCapsuleSlider.qml",
            QUICKSETTINGS / "ControlBentoConstellation.qml",
            QUICKSETTINGS / "ControlFooterPills.qml",
            QUICKSETTINGS / "GammaControlPage.qml",
        ):
            self.assertFalse(retired.exists(), f"retired file should stay deleted: {retired}")

    def test_restored_quicksettings_places_media_card_at_bottom(self):
        qs_sidebar = (QUICKSETTINGS / "QuickSettingsSidebar.qml").read_text(encoding="utf-8")
        qs_panel = (QUICKSETTINGS / "QuickSettings.qml").read_text(encoding="utf-8")
        qs_toggle = (QUICKSETTINGS / "QuickToggleButton.qml").read_text(encoding="utf-8")
        qs_sliders = (QUICKSETTINGS / "QuickSliders.qml").read_text(encoding="utf-8")
        sheet_frame = (COMMON / "SidebarSheetFrame.qml").read_text(encoding="utf-8")
        host_win = (SIDEBARS / "SidebarHostWindow.qml").read_text(encoding="utf-8")
        # Borderless M3 sheet (framed) or true frameless floating controls,
        # with a detached FloatingIsland media card below the QS panel.
        self.assertIn("SidebarSheetFrame {", qs_sidebar)
        self.assertNotIn("id: unifiedIsland", qs_sidebar)
        self.assertIn("id: mediaIsland", qs_sidebar)
        self.assertNotIn("id: shadeScrim", qs_sidebar)
        self.assertIn("id: subViewSurface", qs_sidebar)
        self.assertIn("QuickSettings {", qs_sidebar)
        self.assertIn("quickSettingsLoader", qs_sidebar)
        self.assertIn("subViewLoader", qs_sidebar)
        self.assertIn("readonly property var mediaCard: mediaLoader.item", qs_sidebar)
        self.assertIn("mediaIsland.blurItem", qs_sidebar)
        self.assertIn("mediaIsland.containsPoint(root, hostX, hostY)", qs_sidebar)
        # Compact Android 16 Desktop top strip (no title/clock/battery/embedded media) -> paired sliders -> tile grid.
        self.assertIn("id: headerRow", qs_panel)
        self.assertNotIn("MediaPlayerCard {", qs_panel)
        self.assertNotIn("batteryPill", qs_panel)
        self.assertNotIn('I18n.tr("Quick Settings")', qs_panel)
        self.assertLess(qs_panel.index("id: headerRow"), qs_panel.index("id: sidebarScroll"))
        self.assertIn("id: editButton", qs_panel)
        self.assertIn("id: settingsButton", qs_panel)
        self.assertIn("id: powerButton", qs_panel)
        self.assertIn("id: nightButton", qs_sliders)
        self.assertIn("id: audioDetailsButton", qs_sliders)
        # Android 16 QPR1 monolithic dual-target tile & headerless M3E sliders.
        self.assertIn("readonly property bool dualTarget:", qs_toggle)
        self.assertIn("id: iconBox", qs_toggle)
        self.assertIn("M3Tokens.innerRadius(root.bodyRadius, root.innerPad)", qs_toggle)
        self.assertIn("Qt.alpha(M3Tokens.color.m3scrim, 0.30)", qs_toggle)
        self.assertNotIn("splitLayout", qs_toggle)
        self.assertNotIn("chevron_right", qs_toggle)
        self.assertNotIn("SliderHeader", qs_sliders)
        self.assertIn('insetIconAnchor: "end"', qs_sliders)
        # Borderless soft tonal sheet (no harsh 1px outline or Lowest dark slab).
        self.assertIn("border.width: 0", sheet_frame)
        self.assertIn("borderWidth: 0", qs_sidebar)
        # Hollow OuterShadowEffect sits directly behind Surface (no animHost alpha-bleed or dark underlay).
        floating_island = (COMMON / "FloatingIsland.qml").read_text(encoding="utf-8")
        for name, src in (("SidebarSheetFrame", sheet_frame), ("FloatingIsland", floating_island)):
            self.assertNotIn("id: animHost", src, f"{name} must not wrap Elevation + Surface in animHost")
            self.assertLess(src.index("OuterShadowEffect {"), src.index("M3.Surface {"), f"{name} OuterShadowEffect must sit behind Surface")
        # Host blur & Esc contract
        self.assertIn("backgroundItem: root.primaryBlurBackgroundItem()", host_win)
        self.assertIn("additionalBackgroundItems: root.blurBackgroundItems()", host_win)
        self.assertIn("SidebarPolicy.subviewIds(role)", host_win)

    def test_quicksettings_volume_sliders_capped_at_100_percent(self):
        qs_sliders = (QUICKSETTINGS / "QuickSliders.qml").read_text(encoding="utf-8")
        sound_block = qs_sliders[qs_sliders.index("id: soundWrap"):]
        self.assertIn("to: 1.0", sound_block)
        self.assertNotIn("1.5", sound_block)
        self.assertNotIn("markerRatio", sound_block)
        self.assertNotIn("m3tertiary", sound_block)
        self.assertIn("Math.min(1.0, soundSlider.value", sound_block)

        vol_slider = (COMMON / "VolumeSlider.qml").read_text(encoding="utf-8")
        self.assertIn("to: 1.0", vol_slider)
        self.assertNotIn("maxVolume", vol_slider)
        self.assertNotIn("isOverdrive", vol_slider)
        self.assertNotIn("markerRatio", vol_slider)
        self.assertNotIn("m3tertiary", vol_slider)

        for name in ("AudioContent.qml", "MicrophoneContent.qml"):
            content = (QUICKSETTINGS / name).read_text(encoding="utf-8")
            self.assertNotIn("maxVolume", content, f"{name} should not pass removed maxVolume prop")

    def test_subview_components_bind_foreground_to_content_operational(self):
        qs_sidebar = (QUICKSETTINGS / "QuickSettingsSidebar.qml").read_text(encoding="utf-8")
        for component in ("subNetworkComponent", "subBluetoothComponent", "subIdleComponent", "subAudioComponent", "subMicrophoneComponent"):
            start = qs_sidebar.index("id: " + component)
            block = qs_sidebar[start:qs_sidebar.index("Component {", start)]
            self.assertIn("foreground: root.contentOperational", block, f"{component} must bind foreground")
        night_block = qs_sidebar[qs_sidebar.index("id: subNightComponent"):]
        self.assertNotIn("foreground: root.contentOperational", night_block)

    def test_quick_toggle_config_behavior(self):
        cfg = QUICKSETTINGS / "QuickToggleConfig.qml"
        fns = "\n".join(
            _fn_source(cfg, fn)
            for fn in ("defaultToggles", "normalizeToggles", "indexOfType", "refreshBindings", "toggleEnabled", "toggleSize", "move", "resetDefaults")
        )
        script = f"""
let saved = null;
const root = {{
  availableTypes: ["network", "bluetooth", "caffeine", "mic", "audio", "theme", "dnd", "night"],
  toggles: [],
  save: () => {{ saved = JSON.parse(JSON.stringify(root.toggles)); }}
}};
{fns}
Object.assign(root, {{ defaultToggles, normalizeToggles, indexOfType, refreshBindings, toggleEnabled, toggleSize, move, resetDefaults }});
root.toggles = root.normalizeToggles([{{type: "network", size: 2}}, {{type: "network", size: 1}}, {{type: "bogus", size: 2}}, {{type: "mic", size: 9}}]);
const norm = JSON.parse(JSON.stringify(root.toggles));
toggleEnabled("bluetooth");
const afterAdd = JSON.parse(JSON.stringify(root.toggles));
toggleSize("bluetooth");
const afterResize = JSON.parse(JSON.stringify(root.toggles));
move("bluetooth", -1);
const afterMove = JSON.parse(JSON.stringify(root.toggles));
toggleEnabled("network");
toggleEnabled("mic");
const afterRemoveToOne = JSON.parse(JSON.stringify(root.toggles));
toggleEnabled("bluetooth");
const afterLastGuard = JSON.parse(JSON.stringify(root.toggles));
resetDefaults();
const afterReset = JSON.parse(JSON.stringify(root.toggles));
console.log(JSON.stringify({{norm, afterAdd, afterResize, afterMove, afterRemoveToOne, afterLastGuard, afterReset}}));
"""
        r = _run_node(script)
        self.assertEqual(r["norm"], [{"type": "network", "size": 2}, {"type": "mic", "size": 1}])
        self.assertEqual(r["afterAdd"], [{"type": "network", "size": 2}, {"type": "mic", "size": 1}, {"type": "bluetooth", "size": 1}])
        self.assertEqual(r["afterResize"][-1], {"type": "bluetooth", "size": 2})
        self.assertEqual([t["type"] for t in r["afterMove"]], ["network", "bluetooth", "mic"])
        self.assertEqual(r["afterRemoveToOne"], [{"type": "bluetooth", "size": 2}])
        self.assertEqual(r["afterLastGuard"], [{"type": "bluetooth", "size": 2}])
        self.assertEqual(len(r["afterReset"]), 8)
        self.assertEqual(sum(t["size"] for t in r["afterReset"]), 12)

    def test_offscreen_qml_renders_dashboard_sheet_and_segmented_rows(self):
        if not QML_RUNNER.exists():
            self.skipTest("qml runtime not available")

        probe = """import QtQuick
import qs.commons
import qs.ui.m3 as M3

Item {
    width: 480
    height: 480

    SidebarSheetFrame {
        id: sheet
        width: 420
        height: 120
        active: true
        framed: true
        revealProgress: 1
        Item { implicitHeight: 80 }
    }

    SegmentedGroup {
        id: segGroup
        y: 160
        width: 360

        SettingsRow {
            id: rowA
            title: "First"
        }
        SettingsRow {
            id: rowB
            title: "Middle"
            highlighted: true
        }
        SettingsRow {
            id: rowC
            title: "Last"
        }
    }

    Component.onCompleted: {
        // SidebarSheetFrame: 32dp radius, 16dp padding (concentric 16dp inner), borderless warm Low surface
        if (!sheet.visible || !sheet.blurItem || sheet.sheetRadius !== 32 || sheet.contentPadding !== 16) { Qt.exit(10); return; }
        if (sheet.surfaceItem.surfaceColor.r !== M3Tokens.color.m3surfaceContainerLow.r) { Qt.exit(11); return; }
        if (sheet.surfaceItem.border.width !== 0) { Qt.exit(16); return; }
        sheet.framed = false;
        if (sheet.contentPadding !== 0) { Qt.exit(12); return; }
        // SegmentedGroup syncs first/last edges and highlighted row uses primaryContainer
        segGroup.syncEdges();
        if (!rowA.first || rowA.last) { Qt.exit(13); return; }
        if (rowB.first || rowB.last || rowB.surfaceColor !== M3Tokens.color.m3primaryContainer) { Qt.exit(14); return; }
        if (rowC.first || !rowC.last) { Qt.exit(15); return; }
        Qt.exit(0);
    }
}
"""
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            imports = _setup_mock_qs_tree(tmp)
            os.symlink(COMMON / "SidebarSheetFrame.qml", tmp / "SidebarSheetFrame.qml")
            os.symlink(COMMON / "SegmentedGroup.qml", tmp / "SegmentedGroup.qml")
            os.symlink(COMMON / "SettingsRow.qml", tmp / "SettingsRow.qml")
            script = tmp / "probe.qml"
            script.write_text(probe, encoding="utf-8")
            result = subprocess.run(
                [str(QML_RUNNER), str(script)],
                capture_output=True,
                text=True,
                timeout=30,
                cwd=str(tmp),
                env={
                    **os.environ,
                    "QT_QPA_PLATFORM": "offscreen",
                    "QML_IMPORT_PATH": str(imports),
                    "QML2_IMPORT_PATH": str(imports),
                    "LC_ALL": "C.UTF-8",
                },
            )
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, f"probe exit {result.returncode}: {output}")

    def test_dashboard_single_track_tab_bar_and_no_nested_groups(self):
        db_sidebar = (DASHBOARD / "DashboardSidebar.qml").read_text(encoding="utf-8")
        db_content = (DASHBOARD / "DashboardSidebarContent.qml").read_text(encoding="utf-8")
        weather_view = (DASHBOARD / "weather" / "WeatherView.qml").read_text(encoding="utf-8")
        self.assertIn("SidebarSheetFrame {", db_sidebar)
        self.assertIn("contentPadding: 0", db_sidebar)
        self.assertIn("id: unifiedIsland", db_sidebar)
        self.assertNotIn("id: switcherIsland", db_sidebar)
        self.assertNotIn("id: notifIsland", db_sidebar)
        self.assertNotIn("id: toolsIsland", db_sidebar)
        self.assertNotIn("id: weatherIsland", db_sidebar)
        self.assertIn("embedded: true", db_sidebar)
        self.assertIn("topChromeInset: tabBar.height", db_sidebar)
        self.assertIn("overlayMode:", db_sidebar)
        self.assertIn("property bool embedded: false", weather_view)
        self.assertIn("property real topChromeInset: 0", weather_view)
        self.assertIn("visible: !root.embedded", weather_view)
        self.assertNotIn("showTrack", db_content)
        self.assertIn("id: bottomDivider", db_content)
        self.assertIn("id: activeIndicator", db_content)
        self.assertIn("property bool overlayMode: false", db_content)
        self.assertNotIn("M3.ButtonGroup", db_content)
        self.assertNotIn("NumberAnimation", db_content)
        tools = (DASHBOARD / "infotools" / "ToolsPane.qml").read_text(encoding="utf-8")
        todo = (DASHBOARD / "infotools" / "TodoWidget.qml").read_text(encoding="utf-8")
        timer = (DASHBOARD / "infotools" / "TimerWidget.qml").read_text(encoding="utf-8")
        for name, src in (("ToolsPane", tools), ("TodoWidget", todo), ("TimerWidget", timer)):
            self.assertNotIn("M3.ButtonGroup", src, f"{name} must not stack a nested ButtonGroup")
            self.assertNotIn("FilterChip", src, f"{name} must not stack FilterChip navigation rows")
        self.assertIn("id: secondaryIndicator", tools)
        self.assertIn("InfoDrawerState.selectedTab", tools)
        self.assertIn("CalendarWidget", tools)
        self.assertIn("TodoWidget", tools)
        self.assertNotIn("id: fabButton", todo)
        notif_group = (DASHBOARD / "notifications" / "NotificationGroup.qml").read_text(encoding="utf-8")
        notif_view = (DASHBOARD / "notifications" / "NotificationListView.qml").read_text(encoding="utf-8")
        notif_list = (DASHBOARD / "notifications" / "NotificationList.qml").read_text(encoding="utf-8")
        self.assertIn("firstInList", notif_group)
        self.assertIn("lastInList", notif_group)
        self.assertIn("firstInList: index === 0", notif_view)
        self.assertIn("MaterialShapeCanvas", notif_list)

    def test_widget_panel_back_button_uses_m3_icon_button(self):
        panel = (COMMON / "WidgetPanel.qml").read_text(encoding="utf-8")
        self.assertIn("M3.IconButton {", panel)
        self.assertIn('variant: "tonal"', panel)
        self.assertIn("property bool busy:", panel)
        self.assertIn("property alias footer:", panel)
        self.assertNotIn("hoverStateLayerColor", panel)
        self.assertNotIn("pressedStateLayerColor", panel)

    def test_relative_and_m3_imports_complete(self):
        def strip_comments(text: str) -> str:
            text = re.sub(r"//.*", "", text)
            return re.sub(r"/\*.*?\*/", "", text, flags=re.S)

        common_types = {p.stem for p in COMMON.glob("*.qml")}
        dir_types = {
            p.parent.relative_to(SIDEBARS).as_posix(): set()
            for p in SIDEBARS.rglob("*.qml")
        }
        for p in SIDEBARS.rglob("*.qml"):
            dir_types[p.parent.relative_to(SIDEBARS).as_posix()].add(p.stem)

        errors = []
        for qml in sorted(SIDEBARS.rglob("*.qml")):
            rel_dir = qml.parent.relative_to(SIDEBARS)
            if rel_dir.parts and rel_dir.parts[0] == "common":
                continue
            src = strip_comments(qml.read_text(encoding="utf-8"))
            imports = re.findall(r"^\s*import\s+(.+?)\s*$", src, flags=re.M)
            imported_dirs = {rel_dir.as_posix()}
            for imp in imports:
                target = imp.strip()
                if target.startswith('"') and target.endswith('"'):
                    resolved = (qml.parent / target.strip('"')).resolve()
                    try:
                        imported_dirs.add(resolved.relative_to(SIDEBARS).as_posix())
                    except ValueError:
                        pass

            if re.search(r"\bM3\.[A-Z]\w*", src):
                if not re.search(r"^\s*import\s+qs\.ui\.m3\s+as\s+M3\b", src, flags=re.M):
                    errors.append(f"{qml.relative_to(SHELL)}: uses M3.* without 'import qs.ui.m3 as M3'")

            depth = len(rel_dir.parts)
            expected_common = ('"common"', '"./common"') if depth == 0 else ('"' + "../" * depth + 'common"',)
            has_common_import = any(imp.strip() in expected_common for imp in imports)
            for ctype in sorted(common_types):
                if re.search(rf"(?:^|[\s:;(\[])({ctype})\s*\{{", src) and not has_common_import:
                    errors.append(
                        f"{qml.relative_to(SHELL)}: uses {ctype} without import {expected_common[0]}"
                    )

            available = set()
            for d in imported_dirs:
                available |= dir_types.get(d, set())
            for other_dir, types in sorted(dir_types.items()):
                if other_dir in imported_dirs or other_dir == "common":
                    continue
                for otype in sorted(types):
                    if otype in available:
                        continue
                    if re.search(rf"(?:^|[\s:;(\[])({otype})\s*\{{", src):
                        errors.append(
                            f"{qml.relative_to(SHELL)}: uses {otype} (from {other_dir}) without relative import"
                        )

        self.assertEqual(errors, [], "Missing imports in shell/plugins/sidebars:\n" + "\n".join(errors))


if __name__ == "__main__":
    unittest.main()
