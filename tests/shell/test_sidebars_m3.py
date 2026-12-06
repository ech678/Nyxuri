"""Contract, JS behavior, and offscreen Qt6 runtime tests for refreshed M3 sidebars."""
from __future__ import annotations

import json
import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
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
    i18n.mkdir(parents=True)
    ui.mkdir(parents=True)

    (imports / "qs" / "qmldir").write_text("module qs\n", encoding="utf-8")
    (commons / "qmldir").write_text(
        "module qs.commons\n"
        "singleton NexusStyle 1.0 NexusStyle.qml\n"
        "singleton Appearance 1.0 Appearance.qml\n"
        "singleton Animations 1.0 Animations.qml\n"
        "singleton Fonts 1.0 Fonts.qml\n",
        encoding="utf-8",
    )
    (commons / "NexusStyle.qml").write_text(
        "pragma Singleton\nimport QtQuick\nQtObject {\n"
        "  readonly property QtObject rounding: QtObject {\n"
        "    readonly property int small: 8\n"
        "    readonly property int medium: 12\n"
        "    readonly property int large: 16\n"
        "    readonly property int largeIncreased: 20\n"
        "    readonly property int extraLarge: 28\n"
        "    readonly property int full: 9999\n"
        "  }\n"
        "  readonly property QtObject padding: QtObject {\n"
        "    readonly property int extraSmall: 4\n"
        "    readonly property int small: 8\n"
        "    readonly property int medium: 12\n"
        "    readonly property int large: 16\n"
        "  }\n"
        "  readonly property QtObject spacing: QtObject {\n"
        "    readonly property int extraSmall: 4\n"
        "    readonly property int small: 8\n"
        "    readonly property int medium: 12\n"
        "    readonly property int large: 16\n"
        "  }\n"
        "  readonly property QtObject font: QtObject {\n"
        "    readonly property int labelMedium: 12\n"
        "    readonly property int labelMediumWeight: Font.Medium\n"
        "    readonly property int labelLarge: 14\n"
        "    readonly property int labelLargeWeight: Font.Medium\n"
        "    readonly property int bodySmall: 12\n"
        "    readonly property int bodyMedium: 14\n"
        "    readonly property int titleSmall: 14\n"
        "    readonly property int titleMedium: 16\n"
        "    readonly property int titleWeight: Font.Medium\n"
        "  }\n"
        "  readonly property QtObject icon: QtObject {\n"
        "    readonly property int small: 20\n"
        "    readonly property int medium: 24\n"
        "    readonly property int large: 32\n"
        "  }\n"
        "}\n",
        encoding="utf-8",
    )
    (commons / "Animations.qml").write_text(
        "pragma Singleton\nimport QtQuick\nQtObject {\n"
        "  readonly property QtObject durations: QtObject {\n"
        "    readonly property int small: 200\n"
        "    readonly property int normal: 400\n"
        "    readonly property int expressiveFastEffects: 150\n"
        "    readonly property int expressiveFastSpatial: 350\n"
        "    readonly property int expressiveDefaultSpatial: 500\n"
        "  }\n"
        "  readonly property QtObject curves: QtObject {\n"
        "    readonly property list<real> expressiveFastEffects: [0.31, 0.94, 0.34, 1.0, 1.0, 1.0]\n"
        "    readonly property list<real> expressiveFastSpatial: [0.42, 1.67, 0.21, 0.9, 1.0, 1.0]\n"
        "    readonly property list<real> expressiveDefaultSpatial: [0.38, 1.21, 0.22, 1.0, 1.0, 1.0]\n"
        "    readonly property list<real> emphasizedDecel: [0.05, 0.7, 0.1, 1.0, 1.0, 1.0]\n"
        "    readonly property list<real> emphasizedAccel: [0.3, 0.0, 0.8, 0.15, 1.0, 1.0]\n"
        "  }\n"
        "}\n",
        encoding="utf-8",
    )
    (commons / "Appearance.qml").write_text(
        "pragma Singleton\nimport QtQuick\nQtObject {\n"
        "  readonly property bool animationsEnabled: false\n"
        "  readonly property QtObject interaction: QtObject {\n"
        "    readonly property real hoverStateLayerOpacity: 0.08\n"
        "    readonly property real focusStateLayerOpacity: 0.10\n"
        "    readonly property real pressedStateLayerOpacity: 0.10\n"
        "    readonly property real dragStateLayerOpacity: 0.16\n"
        "    readonly property real selectedStateLayerOpacity: 0.10\n"
        "    readonly property int stateLayerTransitionDuration: 150\n"
        "  }\n"
        "  readonly property QtObject animation: QtObject {\n"
        "    readonly property QtObject expressiveFastEffects: QtObject {\n"
        "      readonly property int type: Easing.BezierSpline\n"
        "      readonly property list<real> bezierCurve: [0.31, 0.94, 0.34, 1.0, 1.0, 1.0]\n"
        "    }\n"
        "  }\n"
        "  readonly property QtObject m3colors: QtObject {\n"
        "    readonly property color m3primary: '#88d0ec'\n"
        "    readonly property color m3onPrimary: '#003544'\n"
        "    readonly property color m3primaryContainer: '#004d61'\n"
        "    readonly property color m3onPrimaryContainer: '#b8eaff'\n"
        "    readonly property color m3secondaryContainer: '#354a53'\n"
        "    readonly property color m3onSecondaryContainer: '#cfe6f1'\n"
        "    readonly property color m3surfaceContainerLowest: '#0a0f11'\n"
        "    readonly property color m3surfaceContainer: '#1b2023'\n"
        "    readonly property color m3surfaceContainerHigh: '#252b2d'\n"
        "    readonly property color m3surfaceContainerHighest: '#303638'\n"
        "    readonly property color m3onSurface: '#dee3e6'\n"
        "    readonly property color m3onSurfaceVariant: '#bfc8cc'\n"
        "    readonly property color m3outlineVariant: '#40484c'\n"
        "  }\n"
        "  readonly property QtObject colors: QtObject {\n"
        "    readonly property color colScrim: '#80000000'\n"
        "    readonly property color colOnSurface: '#dee3e6'\n"
        "  }\n"
        "  function applyAlpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a); }\n"
        "}\n",
        encoding="utf-8",
    )
    (commons / "Fonts.qml").write_text(
        "pragma Singleton\nimport QtQuick\nQtObject {\n"
        "  readonly property string ui: 'sans-serif'\n"
        "  readonly property string numeric: 'monospace'\n"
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
        "StateLayer 1.0 StateLayer.qml\n"
        "MaterialSymbol 1.0 MaterialSymbol.qml\n"
        "PopupToolTip 1.0 PopupToolTip.qml\n",
        encoding="utf-8",
    )
    for name in ("StateLayer.qml", "MaterialSymbol.qml"):
        (ui / name).write_text((SHELL / "ui" / name).read_text(encoding="utf-8"), encoding="utf-8")
    (ui / "PopupToolTip.qml").write_text(
        "import QtQuick\nItem {\n"
        "  property string text: ''\n"
        "  property bool extraVisibleCondition: false\n"
        "  property bool alternativeVisibleCondition: false\n"
        "  visible: false\n"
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

    def test_single_domain_relocations_and_retired_wrappers(self):
        self.assertFalse((SHELL / "ui" / "WidgetPanel.qml").exists())
        self.assertFalse((SHELL / "ui" / "SidebarFlickable.qml").exists())
        self.assertTrue((COMMON / "WidgetPanel.qml").is_file())
        self.assertTrue((COMMON / "SidebarFlickable.qml").is_file())
        self.assertTrue((COMMON / "SidebarShadeFrame.qml").is_file())
        self.assertTrue((COMMON / "ShadeDialogOverlay.qml").is_file())
        self.assertFalse((QUICKSETTINGS / "SettingsContent.qml").exists())
        self.assertFalse((QUICKSETTINGS / "QuickSettingsSurface.qml").exists())

    def test_unified_shade_replaces_detached_three_card_stacks(self):
        qs_sidebar = (QUICKSETTINGS / "QuickSettingsSidebar.qml").read_text(encoding="utf-8")
        db_sidebar = (DASHBOARD / "DashboardSidebar.qml").read_text(encoding="utf-8")
        self.assertIn("SidebarShadeFrame {", qs_sidebar)
        self.assertIn("ShadeDialogOverlay {", qs_sidebar)
        self.assertNotIn("secondarySurface", qs_sidebar)
        self.assertIn("SidebarShadeFrame {", db_sidebar)
        self.assertNotIn("notificationSurface", db_sidebar)
        self.assertNotIn("drawerSurface", db_sidebar)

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
toggleEnabled("bluetooth"); // must refuse to remove the last remaining toggle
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

    def test_offscreen_qml_renders_refreshed_primitives(self):
        if not QML_RUNNER.exists():
            self.skipTest("qml runtime not available")

        probe = """import QtQuick
Item {
    width: 460
    height: 600

    QuickToggleButton {
        id: pillBtn
        title: "Network"
        subtitle: "Home-WiFi"
        iconName: "wifi"
        toggled: false
        expanded: true
        hasAltAction: true
        baseCellWidth: 96
        baseCellHeight: 56
        cellSpacing: 8
        cellSize: 2
    }

    ShadeDialogOverlay {
        id: overlay
        anchors.fill: parent
        show: true
        Item { implicitHeight: 120 }
    }

    Component.onCompleted: {
        const offRadius = pillBtn.radius;
        pillBtn.toggled = true;
        const onRadius = pillBtn.radius;
        console.log("TILE_MORPH=" + offRadius + "->" + onRadius);
        console.log("OVERLAY_VISIBLE=" + overlay.visible);
        Qt.quit();
    }
}
"""
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            imports = _setup_mock_qs_tree(tmp)
            os.symlink(QUICKSETTINGS / "QuickToggleButton.qml", tmp / "QuickToggleButton.qml")
            os.symlink(COMMON / "ShadeDialogOverlay.qml", tmp / "ShadeDialogOverlay.qml")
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
        self.assertEqual(result.returncode, 0, output)
        self.assertIn("TILE_MORPH=28->16", output)
        self.assertIn("OVERLAY_VISIBLE=true", output)


if __name__ == "__main__":
    unittest.main()
