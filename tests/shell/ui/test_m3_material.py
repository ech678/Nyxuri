"""Offscreen Qt6 runtime and static contracts for protocol blur & pure M3 surfaces.

Verifies:
1. CompositorBlurRegion lifecycle in offscreen Qt6:
   - Global OFF (compositorBlurEnabled = false, e.g. Umbriel native blur):
     leaves blurRegion === null with zero dynamic Region/TransformWatcher objects
     across visible, animating, and hidden transitions.
   - Protocol ON (compositorBlurEnabled = true, e.g. Niri):
     * Active + visible + regionActive = true submits rounded combinedRegion with
       1px edgeInset, windowClipRegion, and cached TransformWatcherComponent.
     * Inactive (regionActive = false, blurEnabled = false, or hidden) tears down
       dynamic regions and clears blurRegion to null.
     * Dynamic additionalRegions update reuses the existing region object, and
       rebuild reuses the cached TransformWatcherComponent.
2. Static anti-regression:
   - Zero frostedCardColor( / M3Tokens.material / shellMaterialMode /
     colorAnimationsSuppressed / blurFollowsCompositorRules / compositorBlurFollowsRules.
   - Dead shellGlobalBorder*/globalBorder* knobs remain removed.
   - Blur stays decoupled from automatic 1px borders.
   - All 6 core surfaces retain symmetric follow-theme opacity + CompositorDriver-gated
     blur controls, Clipboard stays independent of spotlight*, Dock drops hardcoded alpha,
     and ThemeTransparencySection anchors search to opacitySlider + guides Umbriel users.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

from tests.shell._scan import live_files
from tests.utils import SHELL_DIR

QML_RUNNER = Path("/usr/lib/qt6/bin/qml")
COMMONS_FILES = ("Appearance.qml", "Fonts.qml", "M3Tokens.qml")


def _write_harness(root: Path) -> Path:
    imports = root / "imports"
    qs_commons = imports / "qs" / "commons"
    qs_effects = imports / "qs" / "ui" / "effects"
    quickshell = imports / "Quickshell"
    qs_wayland = quickshell / "Wayland"
    for d in (qs_commons, qs_effects, quickshell, qs_wayland):
        d.mkdir(parents=True, exist_ok=True)

    (qs_commons / "qmldir").write_text(
        "module qs.commons\n"
        "singleton Appearance 1.0 Appearance.qml\n"
        "singleton Fonts 1.0 Fonts.qml\n"
        "singleton M3Tokens 1.0 M3Tokens.qml\n",
        encoding="utf-8",
    )
    for name in COMMONS_FILES:
        os.symlink(SHELL_DIR / "commons" / name, qs_commons / name)

    (qs_effects / "qmldir").write_text(
        "module qs.ui.effects\n"
        "CompositorBlurRegion 1.0 CompositorBlurRegion.qml\n",
        encoding="utf-8",
    )
    stubbed = (SHELL_DIR / "ui" / "effects" / "CompositorBlurRegion.qml").read_text(encoding="utf-8")
    # Qt6 QML forbids declaring uppercase property names on a synthetic QtObject;
    # alias only the C++ BackgroundEffect property access in this temp harness copy.
    (qs_effects / "CompositorBlurRegion.qml").write_text(
        stubbed.replace("import Quickshell.Wayland\n", "")
        .replace(".BackgroundEffect", ".backgroundEffect")
        .replace(
            "property bool destroying: false\n",
            "property bool destroying: false\n    property int watcherCompileCount: 0\n",
        )
        .replace(
            "const comp = Qt.createQmlObject(",
            "root.watcherCompileCount += 1;\n                const comp = Qt.createQmlObject(",
        ),
        encoding="utf-8",
    )

    (quickshell / "qmldir").write_text(
        "module Quickshell\n"
        "singleton Quickshell 1.0 Quickshell.qml\n"
        "Singleton 1.0 Singleton.qml\n"
        "Intersection 1.0 Intersection.qml\n"
        "Region 1.0 Region.qml\n"
        "TransformWatcher 1.0 TransformWatcher.qml\n",
        encoding="utf-8",
    )
    (quickshell / "Quickshell.qml").write_text(
        "pragma Singleton\nimport QtQuick\nQtObject { property var screens: [] }\n",
        encoding="utf-8",
    )
    (quickshell / "Singleton.qml").write_text(
        "import QtQuick\nQtObject {}\n",
        encoding="utf-8",
    )
    (quickshell / "Intersection.qml").write_text(
        "import QtQuick\nQtObject {\n"
        "  enum Mode {\n"
        "    Combine = 0,\n"
        "    Intersect = 1,\n"
        "    Subtract = 2\n"
        "  }\n"
        "}\n",
        encoding="utf-8",
    )
    (quickshell / "Region.qml").write_text(
        "import QtQuick\nQtObject {\n"
        "  property var item: null\n"
        "  property real radius: 0\n"
        "  property int intersection: 0\n"
        "  default property list<Region> regions\n"
        "  signal changed()\n"
        "}\n",
        encoding="utf-8",
    )
    (quickshell / "TransformWatcher.qml").write_text(
        "import QtQuick\nQtObject {\n"
        "  property var a: null\n"
        "  property var b: null\n"
        "  signal transformChanged()\n"
        "}\n",
        encoding="utf-8",
    )
    (qs_wayland / "qmldir").write_text("module Quickshell.Wayland\n", encoding="utf-8")
    return imports


class TestM3MaterialAndBlurGating(unittest.TestCase):
    @unittest.skipUnless(QML_RUNNER.is_file(), "/usr/lib/qt6/bin/qml not available")
    def test_compositor_blur_region_lifecycle(self) -> None:
        probe_qml = """
import QtQuick
import qs.commons
import qs.ui.effects

Item {
    id: host
    width: 400
    height: 300

    Rectangle {
        id: bg
        width: 240
        height: 160
        radius: 28
        visible: true
        opacity: 1
    }

    QtObject {
        id: fakeWin
        property bool visible: false
        property real width: 400
        property real height: 300
        property Item contentItem: host
        property QtObject backgroundEffect: QtObject {
            property var blurRegion: null
        }
        signal resourcesLost()
        signal windowConnected()
    }

    CompositorBlurRegion {
        id: blur
        targetWindow: fakeWin
        backgroundItem: bg
        radius: bg.radius
    }

    function snap(label) {
        const reg = fakeWin.backgroundEffect.blurRegion;
        return {
            label: label,
            trackingActive: blur.regionTrackingActive,
            regionCount: blur.regionObjects.length,
            clipWatcherAlive: blur.clipTransformWatcher !== null,
            blurRegionIsNull: reg === null,
            blurRegionChildCount: reg ? reg.regions.length : -1,
            watcherCompileCount: blur.watcherCompileCount
        };
    }

    Timer {
        interval: 20
        running: true
        onTriggered: {
            const results = [];

            // --- Compositor-managed / global OFF (compositorBlurEnabled = false) ---
            Appearance.compositorBlurEnabled = false;
            blur.blurEnabled = true;
            blur.regionActive = true;
            fakeWin.visible = true;
            results.push(host.snap("global_off_visible"));

            blur.regionActive = false;
            results.push(host.snap("global_off_animating"));

            fakeWin.visible = false;
            results.push(host.snap("global_off_hidden"));

            // --- Protocol mode (compositorBlurEnabled = true, e.g. Niri) ---
            Appearance.compositorBlurEnabled = true;
            blur.blurEnabled = true;
            blur.regionActive = true;
            fakeWin.visible = true;
            blur.commit();
            results.push(host.snap("niri_on_active"));

            // Animating (regionActive = false) -> tears down regions, clears to null
            blur.regionActive = false;
            results.push(host.snap("niri_on_animating"));

            // Active again -> rebuilds and submits rounded region
            blur.regionActive = true;
            blur.commit();
            results.push(host.snap("niri_on_settled_again"));

            // Dynamic additionalRegions update + rebuild reuses cached watcher Component
            const prevRegion = blur.regionObjects[0];
            const extraReg = Qt.createQmlObject('import Quickshell; Region {}', host, "extraReg");
            blur.additionalRegions = [extraReg];
            blur.commit();
            const afterExtra = host.snap("niri_additional_regions_updated");
            afterExtra.sameRegionObj = blur.regionObjects[0] === prevRegion;
            const bg2 = Qt.createQmlObject('import QtQuick; Rectangle { width: 120; height: 80; radius: 12; visible: true; opacity: 1 }', host, "bg2");
            blur.backgroundItem = bg2;
            blur.commit();
            afterExtra.rebuiltWatcherAlive = blur.regionObjects[0] && blur.regionObjects[0].geometryWatcher !== null;
            afterExtra.watcherCompileCountAfterRebuild = blur.watcherCompileCount;
            results.push(afterExtra);

            // Surface blur OFF -> tears down regions and clears to null
            blur.blurEnabled = false;
            results.push(host.snap("niri_surface_off"));

            // Hidden while enabled -> tears down regions and clears to null
            blur.blurEnabled = true;
            fakeWin.visible = false;
            results.push(host.snap("niri_on_hidden"));

            console.log("RESULT:" + JSON.stringify(results));
            Qt.quit();
        }
    }
}
"""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            imports = _write_harness(root)
            probe = root / "probe.qml"
            probe.write_text(probe_qml, encoding="utf-8")
            env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "QML_IMPORT_PATH": str(imports)}
            proc = subprocess.run(
                [str(QML_RUNNER), "-I", str(imports), str(probe)],
                capture_output=True,
                text=True,
                env=env,
                timeout=15,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, f"qml failed:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}")
            lines = [ln for ln in (proc.stdout + "\n" + proc.stderr).splitlines() if "RESULT:" in ln]
            self.assertEqual(len(lines), 1, f"Missing RESULT line:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}")
            payload = lines[0].split("RESULT:", 1)[1].strip()
            by_label = {row["label"]: row for row in json.loads(payload)}

        for key in ("global_off_visible", "global_off_animating", "global_off_hidden"):
            row = by_label[key]
            self.assertFalse(row["trackingActive"], key)
            self.assertEqual(row["regionCount"], 0, key)
            self.assertFalse(row["clipWatcherAlive"], key)
            self.assertTrue(row["blurRegionIsNull"], key)

        # Niri assertions: rounded combinedRegion when active, torn down when inactive/OFF/hidden
        for key in ("niri_on_active", "niri_on_settled_again"):
            row = by_label[key]
            self.assertTrue(row["trackingActive"], key)
            self.assertEqual(row["regionCount"], 1, key)
            self.assertFalse(row["blurRegionIsNull"], key)

        for key in ("niri_on_animating", "niri_surface_off", "niri_on_hidden"):
            row = by_label[key]
            self.assertFalse(row["trackingActive"], key)
            self.assertEqual(row["regionCount"], 0, key)
            self.assertTrue(row["blurRegionIsNull"], key)

        extra = by_label["niri_additional_regions_updated"]
        self.assertEqual(extra["regionCount"], 1)
        self.assertEqual(extra["blurRegionChildCount"], 3)
        self.assertTrue(extra["sameRegionObj"])
        self.assertTrue(extra["rebuiltWatcherAlive"])
        self.assertEqual(extra["watcherCompileCount"], 1)
        self.assertEqual(extra["watcherCompileCountAfterRebuild"], 1)

    def test_stage2_material_and_suppression_removed(self) -> None:
        hits = []
        pattern = re.compile(
            r"M3Tokens\.material\b|frostedCardColor\s*\(|\b(shellMaterialMode|colorAnimationsSuppressed|suppressColorAnimationsBriefly|blurFollowsCompositorRules|compositorBlurFollowsRules)\b"
        )
        for path in live_files(SHELL_DIR, (".qml", ".js", ".toml")):
            text = path.read_text(encoding="utf-8", errors="ignore")
            for m in pattern.finditer(text):
                hits.append(f"{path.relative_to(SHELL_DIR).as_posix()}: {m.group(0)}")
        self.assertEqual(hits, [], f"Removed Stage 2 material/suppression APIs found: {hits}")

    def test_dead_global_border_knobs_removed(self) -> None:
        hits = []
        pattern = re.compile(r"\b(shellGlobalBorderEnabled|shellGlobalBorderOpacity|globalBorderEnabled|globalBorderOpacity)\b")
        for path in live_files(SHELL_DIR, (".qml", ".js", ".toml")):
            text = path.read_text(encoding="utf-8", errors="ignore")
            for m in pattern.finditer(text):
                hits.append(f"{path.relative_to(SHELL_DIR).as_posix()}: {m.group(1)}")
        self.assertEqual(hits, [], f"Dead global border knobs reintroduced: {hits}")

    def test_blur_decoupled_from_surface_borders(self) -> None:
        hits = []
        pattern = re.compile(
            r"\b(globalRimWidth|globalRimColor|frostRimColor|barSurfaceRimWidth|barSurfaceRimColor)\b"
            r"|M3Tokens\.material\.rim(?:Width|Color)\b"
        )
        for path in live_files(SHELL_DIR, (".qml", ".js")):
            text = path.read_text(encoding="utf-8", errors="ignore")
            for m in pattern.finditer(text):
                hits.append(f"{path.relative_to(SHELL_DIR).as_posix()}: {m.group(0)}")
        self.assertEqual(hits, [], f"Blur/border auto-rim coupling reintroduced: {hits}")

    def test_six_surfaces_have_symmetric_material_controls(self) -> None:
        surfaces = {
            "bar": SHELL_DIR / "plugins" / "bar" / "settings" / "BarStyleSection.qml",
            "sidebars": SHELL_DIR / "plugins" / "sidebars" / "SidebarAppearanceSection.qml",
            "spotlight": SHELL_DIR / "plugins" / "launcher" / "SpotlightPage.qml",
            "notifications": SHELL_DIR / "plugins" / "notifications" / "NotificationsPage.qml",
            "clipboard": SHELL_DIR / "plugins" / "clipboard" / "ClipboardPage.qml",
            "dock": SHELL_DIR / "plugins" / "dock" / "DockPage.qml",
        }
        for name, path in surfaces.items():
            src = path.read_text(encoding="utf-8")
            self.assertIn('I18n.tr("Follow theme opacity")', src, f"{name} missing Follow theme opacity toggle")
            self.assertIn("blur_on", src, f"{name} missing blur toggle")
            self.assertIn("visible: CompositorDriver.supportsBlurRegions", src, f"{name} blur toggle not gated by supportsBlurRegions")
            self.assertIn("BlurService.enabled", src, f"{name} blur toggle not gated by BlurService.enabled")
            self.assertIn("onCommitted:", src, f"{name} opacity slider must commit on release")

        clip_win = (SHELL_DIR / "plugins" / "clipboard" / "ClipboardWindow.qml").read_text(encoding="utf-8")
        self.assertNotIn("spotlightOpacity", clip_win)
        self.assertNotIn("spotlightBlurEnabled", clip_win)
        self.assertIn("clipboardOpacity", clip_win)
        self.assertIn("clipboardBlurEnabled", clip_win)

        dock_float = (SHELL_DIR / "plugins" / "dock" / "DockFloatBackground.qml").read_text(encoding="utf-8")
        for alpha in ("0.56", "0.82"):
            self.assertNotIn(alpha, dock_float, f"DockFloatBackground kept hardcoded alpha {alpha}")
        self.assertIn("z: -1", dock_float, "DockFloatBackground shadow must sit behind the surface")
        dock_surf = (SHELL_DIR / "plugins" / "dock" / "DockSurface.qml").read_text(encoding="utf-8")
        self.assertNotIn("0.94", dock_surf)
        self.assertNotIn("Appearance.colors.colSurfaceContainer", dock_surf)
        dock_menu = (SHELL_DIR / "plugins" / "dock" / "DockContextMenu.qml").read_text(encoding="utf-8")
        self.assertNotIn("Appearance.colors.colSurfaceContainer", dock_menu)

        theme_scheme = (SHELL_DIR / "plugins" / "settings" / "sections" / "ThemeColorSchemeSection.qml").read_text(encoding="utf-8")
        self.assertIn("import qs.services.shell", theme_scheme)

        # Global ThemeTransparencySection uses simple direct opacity (default 0.82) + gated blur toggle + Umbriel guide.
        transparency = (SHELL_DIR / "plugins" / "settings" / "sections" / "ThemeTransparencySection.qml").read_text(encoding="utf-8")
        self.assertIn("import qs.services.shell", transparency)
        self.assertIn("target: opacitySlider", transparency)
        self.assertIn("umbriel/appearance.toml", transparency)
        self.assertNotIn("Follow default opacity", transparency)
        self.assertIn('I18n.tr("Panel background opacity")', transparency)
        self.assertIn("PersonalizationConfig.setShellBackgroundOpacity(0.82, true)", transparency)

        # FloatingWindows stay solid pure M3 so compositor window rules own opacity/blur once.
        for rel in (
            "plugins/settings/ControlCenterWindow.qml",
            "services/FilePickerWindow.qml",
            "plugins/wallpaper/components/WallpaperColorPicker.qml",
        ):
            src = (SHELL_DIR / rel).read_text(encoding="utf-8")
            self.assertNotIn("BlurService.backgroundColor(", src, f"{rel} must not double-apply shellBackgroundOpacity")

        # Remaining Layer-Shell overlays participate in shellBackgroundOpacity + CompositorBlurRegion.
        for rel in (
            "plugins/bar/common/StyledPopup.qml",
            "services/surfaces/ShortcutMap.qml",
            "plugins/bar/host/BluetoothPairingPrompt.qml",
        ):
            src = (SHELL_DIR / rel).read_text(encoding="utf-8")
            self.assertIn("BlurService.backgroundColor(", src, f"{rel} missing BlurService.backgroundColor")
            self.assertIn("CompositorBlurRegion {", src, f"{rel} missing CompositorBlurRegion")

        # Layer-Shell default opacity is 0.82 for crisp frosted blur without washing out text.
        schema = (SHELL_DIR / "services" / "config" / "SchemaDefs.js").read_text(encoding="utf-8")
        self.assertIn("shellBackgroundOpacity: { type: \"real\", min: 0, max: 1, default: 0.82 }", schema)
        pcfg = (SHELL_DIR / "services" / "PersonalizationConfig.qml").read_text(encoding="utf-8")
        self.assertIn("property real shellBackgroundOpacity: 0.82", pcfg)
        codec = (SHELL_DIR / "services" / "personalization" / "PersonalizationBarCodec.js").read_text(encoding="utf-8")
        self.assertIn("? 0.82", codec)

        # Translucent overlays use hollow zero-FBO OuterShadowEffect so shadows never muddy blur.
        self.assertTrue((SHELL_DIR / "ui" / "effects" / "OuterShadowEffect.qml").is_file())
        self.assertTrue((SHELL_DIR / "ui" / "effects" / "shaders" / "qsb" / "outer_shadow.frag.qsb").is_file())
        styled_shadow = (SHELL_DIR / "ui" / "effects" / "StyledRectangularShadow.qml").read_text(encoding="utf-8")
        self.assertIn("OuterShadowEffect {", styled_shadow)
        for rel in (
            "plugins/sidebars/common/SidebarSheetFrame.qml",
            "plugins/sidebars/common/FloatingIsland.qml",
            "plugins/sidebars/quicksettings/QuickSettingsSidebar.qml",
            "plugins/launcher/components/SpotlightResultsPanel.qml",
        ):
            src = (SHELL_DIR / rel).read_text(encoding="utf-8")
            self.assertIn("OuterShadowEffect {", src, f"{rel} must use hollow OuterShadowEffect")


if __name__ == "__main__":
    unittest.main()
