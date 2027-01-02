"""Offscreen Qt6 runtime and static contracts for United Design Stage 2.

Verifies:
1. M3Tokens.material (Solid | Frost | reserved glass seam): dark/light alpha
   calibration, automatic fallback to α=1.0 when blur is off, global vs
   per-surface opacity override precedence, and solid zero-blur (strictly
   decoupled from surface borders).
2. CompositorBlurRegion lazy region tracking: zero dynamic Region/TransformWatcher
   objects when Solid/blurEnabled=false/window hidden; creates on demand when
   active and tears down immediately when deactivated.
3. Static anti-regression: dead shellGlobalBorder*/globalBorder* knobs are gone,
   all 6 core surfaces expose symmetric follow-global opacity + blur controls,
   Clipboard no longer borrows spotlight opacity/blur, and Dock drops hardcoded
   0.56 / 0.82 / 0.94 alpha values.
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
from tests.utils import REPO_ROOT, SHELL_DIR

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
    def test_material_truth_table_and_lazy_blur_region_tracking(self) -> None:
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
        blurEnabled: M3Tokens.material.globalShouldBlur
        radius: bg.radius
    }

    function snap(label) {
        return {
            label: label,
            mode: M3Tokens.material.mode,
            isSolid: M3Tokens.material.isSolid,
            isFrost: M3Tokens.material.isFrost,
            isGlass: M3Tokens.material.isGlass,
            globalAlpha: Number(M3Tokens.material.globalSurfaceAlpha.toFixed(2)),
            globalTranslucent: M3Tokens.material.globalTranslucent,
            globalShouldBlur: M3Tokens.material.globalShouldBlur,
            cardAlphaBase: Number(M3Tokens.material.frostedCardColor(M3Tokens.color.m3surfaceContainer, "base").a.toFixed(3)),
            cardAlphaHigh: Number(M3Tokens.material.frostedCardColor(M3Tokens.color.m3surfaceContainerHigh, "high").a.toFixed(3)),
            cardAlphaInset: Number(M3Tokens.material.frostedCardColor(M3Tokens.color.m3surfaceContainerLowest, "inset").a.toFixed(3)),
            surfAutoAlpha: Number(M3Tokens.material.surfaceAlpha(-1, true).toFixed(2)),
            surfBlurOffAlpha: Number(M3Tokens.material.surfaceAlpha(-1, false).toFixed(2)),
            surfOverrideAlpha: Number(M3Tokens.material.surfaceAlpha(0.45, true).toFixed(2)),
            surfOverrideNoBlur: M3Tokens.material.shouldBlur(0.45, false),
            surfOverrideBlur: M3Tokens.material.shouldBlur(0.45, true),
            regionCount: blur.regionObjects.length,
            clipWatcherAlive: blur.clipTransformWatcher !== null,
            trackingActive: blur.regionTrackingActive,
            blurRegionIsNull: fakeWin.backgroundEffect.blurRegion === null,
            blurRegionChildCount: fakeWin.backgroundEffect.blurRegion ? fakeWin.backgroundEffect.blurRegion.regions.length : -1,
            watcherCompileCount: blur.watcherCompileCount,
            explicitNoBlurAlpha: Number(M3Tokens.material.surfaceAlpha(0.97, false).toFixed(2))
        };
    }

    Timer {
        interval: 20
        running: true
        onTriggered: {
            const results = [];

            // 1. Frost dark + blur on, window hidden -> zero region objects
            Appearance.matugenMode = "dark";
            Appearance.materialMode = "frost";
            Appearance.surfaceOpacityOverride = -1;
            Appearance.compositorBlurEnabled = true;
            fakeWin.visible = false;
            results.push(host.snap("frost_dark_hidden"));

            // 2. Frost dark + blur on, window visible -> creates region on demand
            fakeWin.visible = true;
            results.push(host.snap("frost_dark_visible"));

            // 3. Frost light + blur on
            Appearance.matugenMode = "light";
            results.push(host.snap("frost_light_visible"));

            // 4. Solid auto -> alpha 1.0, rim 0, shouldBlur false, regions torn down
            Appearance.materialMode = "solid";
            results.push(host.snap("solid_auto"));

            // 5. Frost + global blur off -> falls back to opaque 1.0, regions torn down
            Appearance.materialMode = "frost";
            Appearance.compositorBlurEnabled = false;
            results.push(host.snap("frost_blur_off"));

            // 6. Explicit global override 0.60 with blur on -> respects 0.60; surface 0.45 wins
            Appearance.compositorBlurEnabled = true;
            Appearance.surfaceOpacityOverride = 0.60;
            results.push(host.snap("global_override_060"));

            // 7. Reserved glass seam maps safely onto Frost behavior
            Appearance.materialMode = "glass";
            Appearance.surfaceOpacityOverride = -1;
            results.push(host.snap("glass_seam"));

            // 8. Global blur off + explicit global override 0.60 -> keeps user 0.60, disables blur
            Appearance.compositorBlurEnabled = false;
            Appearance.surfaceOpacityOverride = 0.60;
            results.push(host.snap("blur_off_override_060"));

            // 9. Dynamic additionalRegions update does not hit early return & reuses cached watcher Component
            Appearance.compositorBlurEnabled = true;
            Appearance.surfaceOpacityOverride = -1;
            const prevRegion = blur.regionObjects[0];
            const extraReg = Qt.createQmlObject('import Quickshell; Region {}', host, "extraReg");
            blur.additionalRegions = [extraReg];
            blur.commit();
            const afterExtra = host.snap("additional_regions_updated");
            afterExtra.sameRegionObj = blur.regionObjects[0] === prevRegion;
            const bg2 = Qt.createQmlObject('import QtQuick; Rectangle { width: 120; height: 80; radius: 12; visible: true; opacity: 1 }', host, "bg2");
            blur.backgroundItem = bg2;
            blur.commit();
            afterExtra.rebuiltWatcherAlive = blur.regionObjects[0] && blur.regionObjects[0].geometryWatcher !== null;
            afterExtra.watcherCompileCountAfterRebuild = blur.watcherCompileCount;
            results.push(afterExtra);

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

        fdh = by_label["frost_dark_hidden"]
        self.assertEqual(fdh["globalAlpha"], 0.9)
        self.assertTrue(fdh["globalTranslucent"])
        self.assertTrue(fdh["globalShouldBlur"])
        self.assertEqual(fdh["cardAlphaBase"], 0.055)
        self.assertEqual(fdh["cardAlphaHigh"], 0.08)
        self.assertEqual(fdh["cardAlphaInset"], 0.24)
        self.assertEqual(fdh["surfBlurOffAlpha"], 1.0)
        self.assertEqual(fdh["regionCount"], 0)
        self.assertFalse(fdh["clipWatcherAlive"])
        self.assertTrue(fdh["blurRegionIsNull"])

        fdv = by_label["frost_dark_visible"]
        self.assertTrue(fdv["trackingActive"])
        self.assertEqual(fdv["regionCount"], 1)
        self.assertFalse(fdv["clipWatcherAlive"])

        flv = by_label["frost_light_visible"]
        self.assertEqual(flv["globalAlpha"], 0.9)
        self.assertEqual(flv["cardAlphaBase"], 0.04)
        self.assertEqual(flv["cardAlphaHigh"], 0.055)
        self.assertEqual(flv["cardAlphaInset"], 0.06)
        self.assertEqual(flv["regionCount"], 1)

        solid = by_label["solid_auto"]
        self.assertTrue(solid["isSolid"])
        self.assertEqual(solid["globalAlpha"], 1.0)
        self.assertFalse(solid["globalTranslucent"])
        self.assertFalse(solid["globalShouldBlur"])
        self.assertEqual(solid["cardAlphaBase"], 1.0)
        self.assertEqual(solid["regionCount"], 0)
        self.assertFalse(solid["blurRegionIsNull"])
        self.assertEqual(solid["blurRegionChildCount"], 0)

        fbo = by_label["frost_blur_off"]
        self.assertEqual(fbo["globalAlpha"], 1.0)
        self.assertFalse(fbo["globalTranslucent"])
        self.assertFalse(fbo["globalShouldBlur"])
        self.assertEqual(fbo["cardAlphaBase"], 1.0)
        self.assertEqual(fbo["regionCount"], 0)
        self.assertFalse(fbo["blurRegionIsNull"])
        self.assertEqual(fbo["blurRegionChildCount"], 0)

        ovr = by_label["global_override_060"]
        self.assertEqual(ovr["globalAlpha"], 0.60)
        self.assertEqual(ovr["surfAutoAlpha"], 0.60)
        self.assertEqual(ovr["surfBlurOffAlpha"], 1.0)
        self.assertEqual(ovr["explicitNoBlurAlpha"], 0.97)
        self.assertEqual(ovr["surfOverrideAlpha"], 0.45)
        self.assertTrue(ovr["surfOverrideBlur"])
        self.assertFalse(ovr["surfOverrideNoBlur"])
        self.assertEqual(ovr["regionCount"], 1)

        glass = by_label["glass_seam"]
        self.assertEqual(glass["mode"], "glass")
        self.assertTrue(glass["isGlass"])
        self.assertTrue(glass["isFrost"])
        self.assertEqual(glass["globalAlpha"], 0.9)

        bo_ovr = by_label["blur_off_override_060"]
        self.assertEqual(bo_ovr["globalAlpha"], 0.60)
        self.assertEqual(bo_ovr["surfBlurOffAlpha"], 1.0)
        self.assertFalse(bo_ovr["globalShouldBlur"])
        self.assertEqual(bo_ovr["regionCount"], 0)

        extra = by_label["additional_regions_updated"]
        self.assertEqual(extra["regionCount"], 1)
        self.assertEqual(extra["blurRegionChildCount"], 3)
        self.assertTrue(extra["sameRegionObj"])
        self.assertTrue(extra["rebuiltWatcherAlive"])
        self.assertEqual(extra["watcherCompileCount"], 1)
        self.assertEqual(extra["watcherCompileCountAfterRebuild"], 1)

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

        frosted_pages = (
            SHELL_DIR / "plugins" / "power" / "PowerPage.qml",
            SHELL_DIR / "plugins" / "settings" / "pages" / "ThemePage.qml",
            SHELL_DIR / "plugins" / "settings" / "pages" / "BluetoothPairingPage.qml",
            SHELL_DIR / "plugins" / "settings" / "sections" / "ThemeColorSchemeSection.qml",
            SHELL_DIR / "plugins" / "settings" / "sections" / "TemplateGridSection.qml",
            SHELL_DIR / "plugins" / "settings" / "sections" / "LocationPicker.qml",
            SHELL_DIR / "plugins" / "bar" / "settings" / "BarModulesSection.qml",
            SHELL_DIR / "plugins" / "bar" / "settings" / "BarSectionGrid.qml",
            SHELL_DIR / "plugins" / "settings" / "sections" / "ThemeProfileSection.qml",
        )
        for page in frosted_pages:
            self.assertIn(
                "M3Tokens.material.frostedCardColor(",
                page.read_text(encoding="utf-8"),
                f"{page.relative_to(SHELL_DIR)} missing frostedCardColor()",
            )


if __name__ == "__main__":
    unittest.main()
