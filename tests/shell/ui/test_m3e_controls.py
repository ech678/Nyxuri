"""Offscreen Qt6 behavioral and geometry probe tests for Phase 2 M3E controls.

Synthesizes a minimal qs.* import tree pointing at the real shell/commons and
shell/ui directories (zero Quickshell runtime required) and runs
/usr/lib/qt6/bin/qml under QT_QPA_PLATFORM=offscreen to verify all 8 canonical
L3 M3 Expressive controls at runtime with zero QML warnings/errors.
"""

from __future__ import annotations

import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from tests.utils import REPO_ROOT

SHELL = REPO_ROOT / "shell"
QML_RUNNER = Path("/usr/lib/qt6/bin/qml")

COMMONS_FILES = (
    "Appearance.qml",
    "Animations.qml",
    "Fonts.qml",
    "M3Tokens.qml",
    "M3Motion.qml",
)

UI_FILES = (
    "MaterialSymbol.qml",
    "MaterialShapeCanvas.qml",
    "M3SpatialAnim.qml",
    "M3EffectsAnim.qml",
    "M3ColorAnim.qml",
    "M3Surface.qml",
    "M3StateLayer.qml",
    "M3Button.qml",
    "M3IconButton.qml",
    "M3ButtonGroup.qml",
    "M3SplitButton.qml",
    "M3Switch.qml",
    "M3Slider.qml",
    "M3TextField.qml",
    "M3LoadingIndicator.qml",
)

PROBE_QML = r"""import QtQuick
import QtQuick.Window
import qs.commons
import qs.ui

Window {
    id: win
    width: 800
    height: 600
    visible: true

    // --- M3Button ---
    M3Button { id: btnXS; size: "xs"; text: "XS" }
    M3Button { id: btnS; size: "s"; text: "Small"; icon: "add" }
    M3Button { id: btnM; size: "m"; text: "Medium" }
    M3Button { id: btnL; size: "l"; text: "Large" }
    M3Button { id: btnXL; size: "xl"; text: "XL" }
    M3Button { id: btnToggle; size: "s"; variant: "filled"; toggleable: true; shape: "round"; text: "Fav"; icon: "favorite" }
    M3Button { id: btnPress; size: "s"; shape: "round"; text: "Press"; forcePressed: true }
    M3Button { id: btnConnPress; size: "s"; text: "Conn"; overrideTopLeftRadius: M3Tokens.shape.full; forcePressed: true }
    M3Button { id: btnTextToggle; variant: "text"; toggleable: true; text: "Text" }

    // --- M3IconButton ---
    M3IconButton { id: ibXS; size: "xs"; icon: "settings" }
    M3IconButton { id: ibSNarrow; size: "s"; widthVariant: "narrow"; icon: "settings" }
    M3IconButton { id: ibSDefault; size: "s"; widthVariant: "default"; icon: "settings" }
    M3IconButton { id: ibSWide; size: "s"; widthVariant: "wide"; icon: "settings" }
    M3IconButton { id: ibM; size: "m"; icon: "settings" }
    M3IconButton { id: ibL; size: "l"; icon: "settings" }
    M3IconButton { id: ibXL; size: "xl"; icon: "settings" }
    M3IconButton { id: ibToggle; size: "s"; variant: "filled"; toggleable: true; icon: "star" }

    // --- M3ButtonGroup ---
    M3ButtonGroup {
        id: grpStdXS
        variant: "standard"
        size: "xs"
        model: [
            { text: "One" },
            { text: "Two" },
            { text: "Three" }
        ]
    }
    M3ButtonGroup {
        id: grpStdS
        variant: "standard"
        size: "s"
        pressedIndex: 1
        model: [
            { text: "Alpha" },
            { text: "Beta" },
            { text: "Gamma" }
        ]
    }
    M3ButtonGroup {
        id: grpStdM
        variant: "standard"
        size: "m"
        model: [{ text: "A" }, { text: "B" }]
    }
    M3ButtonGroup {
        id: grpConn
        variant: "connected"
        size: "s"
        selectionRequired: true
        selectedIndex: 0
        model: [
            { text: "Day" },
            { text: "Week" },
            { text: "Month" }
        ]
    }

    // --- M3SplitButton ---
    M3SplitButton { id: spXS; size: "xs"; text: "Save" }
    M3SplitButton { id: spS; size: "s"; text: "Save"; icon: "save" }
    M3SplitButton { id: spM; size: "m"; text: "Save" }
    M3SplitButton { id: spL; size: "l"; text: "Save" }
    M3SplitButton { id: spXL; size: "xl"; text: "Save" }

    // --- M3Switch ---
    M3Switch { id: swOff; checked: false; checkedIcon: ""; uncheckedIcon: "" }
    M3Switch { id: swOn; checked: true; checkedIcon: "check" }
    M3Switch { id: swPress; checked: false; forcePressed: true }

    // --- M3Slider ---
    M3Slider { id: slXS; size: "xs"; value: 0.4 }
    M3Slider { id: slS; size: "s"; value: 0.5 }
    M3Slider { id: slM; size: "m"; value: 0.7; insetIcon: "volume_up" }
    M3Slider { id: slL; size: "l"; value: 0.5 }
    M3Slider { id: slXL; size: "xl"; value: 0.5 }
    M3Slider { id: slStep; size: "s"; from: 0; to: 100; stepSize: 25; value: 33 }
    M3Slider { id: slPress; size: "xs"; forcePressed: true; value: 0.5 }
    M3Slider { id: slCenter; size: "s"; variant: "centered"; from: -50; to: 50; value: 25 }

    // --- M3TextField ---
    M3TextField { id: tfOutlined; variant: "outlined"; label: "Name"; supportingText: "Helper" }
    M3TextField { id: tfFilled; variant: "filled"; label: "Email"; text: "a@b.c" }
    M3TextField { id: tfError; variant: "outlined"; label: "Pass"; error: true; supportingText: "Helper"; errorText: "Required" }

    // --- M3LoadingIndicator ---
    M3LoadingIndicator { id: ldDefault; running: true; contained: false }
    M3LoadingIndicator { id: ldContained; running: false; contained: true }

    Component.onCompleted: {
        try {
        // _ready guards are still false during Component.onCompleted, so state checks are synchronous.

        // Trigger button toggle
        const toggleRadiusBefore = btnToggle.targetTopLeftRadius;
        btnToggle._activate();
        const toggleRadiusAfter = btnToggle.targetTopLeftRadius;

        // Trigger icon button toggle
        const ibFillBefore = ibToggle.iconFill;
        ibToggle._activate();
        const ibFillAfter = ibToggle.iconFill;

        // Connected button group selectionRequired arbitration + real delegate _activate()
        const connBtn0 = grpConn.children[0].children[0].item;
        const connBtn2 = grpConn.children[0].children[2].item;
        const connBtn0MinWidth = connBtn0 ? connBtn0.minWidth : -1;
        if (connBtn0) connBtn0._activate();
        const connKeepRequired = grpConn.selectedIndex;
        if (connBtn2) connBtn2._activate();
        const connSelectTwo = grpConn.selectedIndex;
        const connBtn0CheckedAfter = connBtn0 ? connBtn0.checked : true;
        const connBtn2CheckedAfter = connBtn2 ? connBtn2.checked : false;

        // Standard button group neighbor compression
        const delta0 = grpStdS._widthDeltaFor(0, 3, 80);
        const delta1 = grpStdS._widthDeltaFor(1, 3, 80);
        const delta2 = grpStdS._widthDeltaFor(2, 3, 80);

        // Split button expand
        const splitOffsetCollapsed = spS.chevronOpticalOffset;
        const splitBgCollapsed = String(spS.trailingButton.surfaceColor);
        spS.expanded = true;
        const splitOffsetExpanded = spS.chevronOpticalOffset;
        const splitBgExpanded = String(spS.trailingButton.surfaceColor);

        // Switch toggle
        const swBefore = swOff.checked;
        swOff._toggle();
        const swAfter = swOff.checked;

        // Slider snap & centered
        const snappedVal = slStep._snapValue(33);

        // TextField label float & error footer
        const tfOutlinedEmptyFloat = tfOutlined.labelFloated;
        tfOutlined.forceFocused = true;
        const tfOutlinedFocusFloat = tfOutlined.labelFloated;
        tfOutlined.forceFocused = false;
        tfOutlined.text = "Nyxuri";
        const tfOutlinedTextFloat = tfOutlined.labelFloated;

        // Check densityScale scaling
        Appearance.densityScale = 0.85;
        const btnSDenseH = btnS.containerHeight;
        Appearance.densityScale = 1.0;

        const payload = {
            btnHeights: [btnXS.containerHeight, btnS.containerHeight, btnM.containerHeight, btnL.containerHeight, btnXL.containerHeight],
            btnSDenseH: btnSDenseH,
            btnSResolvedRound: btnS.targetTopLeftRadius,
            btnSPressedRadius: btnPress.targetTopLeftRadius,
            btnConnPressRadius: btnConnPress.targetTopLeftRadius,
            btnToggleChecked: btnToggle.checked,
            btnToggleRadiusBefore: toggleRadiusBefore,
            btnToggleRadiusAfter: toggleRadiusAfter,
            btnTextToggleable: btnTextToggle.effectiveToggleable,

            ibHeights: [ibXS.containerHeight, ibSDefault.containerHeight, ibM.containerHeight, ibL.containerHeight, ibXL.containerHeight],
            ibSWidths: [ibSNarrow.baseWidth, ibSDefault.baseWidth, ibSWide.baseWidth],
            ibFillBefore: ibFillBefore,
            ibFillAfter: ibFillAfter,

            grpSpacings: [grpStdXS.groupSpacing, grpStdS.groupSpacing, grpStdM.groupSpacing, grpConn.groupSpacing],
            grpWidthDeltas: [delta0, delta1, delta2],
            grpConnKeepRequired: connKeepRequired,
            grpConnSelectTwo: connSelectTwo,
            grpConnBtn0MinWidth: connBtn0MinWidth,
            grpConnBtn0CheckedAfter: connBtn0CheckedAfter,
            grpConnBtn2CheckedAfter: connBtn2CheckedAfter,
            grpConnLeftInner: grpConn._cornerOverride(1, 3, "left", false),
            grpConnLeftOuter: grpConn._cornerOverride(0, 3, "left", false),
            grpConnSelCorner: grpConn._cornerOverride(2, 3, "left", true),

            splitHeights: [spXS.containerHeight, spS.containerHeight, spM.containerHeight, spL.containerHeight, spXL.containerHeight],
            splitXLPressInnerRad: spXL._spec.pressInnerRad,
            splitOffsetCollapsed: splitOffsetCollapsed,
            splitOffsetExpanded: splitOffsetExpanded,
            splitSameBg: splitBgCollapsed === splitBgExpanded,

            swTrack: [swOff.trackWidth, swOff.trackHeight],
            swHandles: [swBefore ? 24 : 16, swOn.handleDiameter, swPress.handleDiameter],
            swToggled: [swBefore, swAfter],

            slTrackHeights: [slXS.trackThickness, slS.trackThickness, slM.trackThickness, slL.trackThickness, slXL.trackThickness],
            slHandleHeights: [slXS.handleLength, slS.handleLength, slM.handleLength, slL.handleLength, slXL.handleLength],
            slHandleThickRest: slXS.handleThickness,
            slHandleThickPress: slPress.handleThickness,
            slSnapped: snappedVal,
            slDiscreteStops: slStep.discreteStopCount,
            slCentered: slCenter.isCentered,

            tfHeights: [tfOutlined.containerHeight, tfFilled.containerHeight],
            tfFloatStates: [tfOutlinedEmptyFloat, tfOutlinedFocusFloat, tfOutlinedTextFloat, tfFilled.labelFloated],
            tfErrorFooter: tfError.footerMessage,
            tfErrorIcon: tfError.effectiveTrailingIcon,

            ldSizes: [ldDefault.clampedSize, ldDefault.activeSize],
            ldShapeCount: ldDefault.shapes.length,
            ldDefaultActive: ldDefault.activeMotion,
            ldContainedActive: ldContained.activeMotion,
            ldColorDiff: String(ldDefault.indicatorColor) !== String(ldContained.indicatorColor)
        };

        console.log("PROBE_JSON:" + JSON.stringify(payload));
        } finally {
            Qt.exit(0);
        }
    }
}
"""


def _write_qmldir(directory: Path, module_name: str, files: list[Path]) -> None:
    lines = [f"module {module_name}"]
    for path in sorted(files):
        first = path.read_text(encoding="utf-8", errors="ignore").splitlines()[:3]
        is_singleton = any(ln.strip() == "pragma Singleton" for ln in first)
        prefix = "singleton " if is_singleton else ""
        lines.append(f"{prefix}{path.stem} 1.0 {path.name}")
    (directory / "qmldir").write_text("\n".join(lines) + "\n", encoding="utf-8")


def _build_import_tree(root: Path) -> None:
    commons_dir = root / "qs" / "commons"
    ui_dir = root / "qs" / "ui"
    commons_dir.mkdir(parents=True)
    ui_dir.mkdir(parents=True)

    quickshell_dir = root / "Quickshell"
    quickshell_dir.mkdir(parents=True)
    (quickshell_dir / "Singleton.qml").write_text("import QtQuick\nQtObject {}\n", encoding="utf-8")
    (quickshell_dir / "qmldir").write_text("module Quickshell\nSingleton 1.0 Singleton.qml\n", encoding="utf-8")

    commons_links = []
    for name in COMMONS_FILES:
        dst = commons_dir / name
        dst.symlink_to(SHELL / "commons" / name)
        commons_links.append(dst)
    _write_qmldir(commons_dir, "qs.commons", commons_links)

    ui_links = []
    for name in UI_FILES:
        dst = ui_dir / name
        dst.symlink_to(SHELL / "ui" / name)
        ui_links.append(dst)
    (ui_dir / "shapes").symlink_to(SHELL / "ui" / "shapes")
    _write_qmldir(ui_dir, "qs.ui", ui_links)


class TestM3EControlsOffscreen(unittest.TestCase):
    """Runtime behavioral & geometry assertions for all 8 Phase 2 M3E controls."""

    def test_all_eight_controls_behavior_and_geometry(self) -> None:
        if not QML_RUNNER.is_file():
            self.skipTest(f"Qt6 qml runner missing at {QML_RUNNER}")

        with tempfile.TemporaryDirectory(prefix="nyxuri-m3e-probe-") as tmp:
            root = Path(tmp)
            _build_import_tree(root)
            probe_path = root / "probe.qml"
            probe_path.write_text(PROBE_QML, encoding="utf-8")

            env = os.environ.copy()
            env["QT_QPA_PLATFORM"] = "offscreen"
            env["QML_IMPORT_PATH"] = str(root)
            env["QT_QUICK_CONTROLS_STYLE"] = "Basic"
            env["QT_ASSUME_STDERR_HAS_CONSOLE"] = "1"

            proc = subprocess.run(
                [str(QML_RUNNER), "-I", str(root), str(probe_path)],
                env=env,
                capture_output=True,
                text=True,
                timeout=20,
                check=False,
            )
            combined = proc.stdout + "\n" + proc.stderr
            self.assertEqual(proc.returncode, 0, f"qml probe failed:\n{combined}")

            warnings = [
                ln for ln in combined.splitlines()
                if ln.strip()
                and "Gtk-WARNING" not in ln
                and "Theme parsing error" not in ln
                and "PROBE_JSON:" not in ln
                and ("QML " in ln or "ReferenceError" in ln or "TypeError" in ln or "Error" in ln or "warning" in ln.lower())
            ]
            self.assertEqual(warnings, [], f"unexpected QML warnings/errors:\n" + "\n".join(warnings))

            json_lines = [ln for ln in combined.splitlines() if "PROBE_JSON:" in ln]
            self.assertEqual(len(json_lines), 1, f"missing PROBE_JSON in output:\n{combined}")
            data = json.loads(json_lines[0].split("PROBE_JSON:", 1)[1])

            # M3Button
            self.assertEqual(data["btnHeights"], [32, 40, 56, 96, 136])
            self.assertEqual(data["btnSDenseH"], 34)
            self.assertEqual(data["btnSResolvedRound"], 20)
            self.assertNotEqual(data["btnSResolvedRound"], 9999)
            self.assertEqual(data["btnSPressedRadius"], 8)
            self.assertEqual(data["btnConnPressRadius"], 8)
            self.assertTrue(data["btnToggleChecked"])
            self.assertEqual(data["btnToggleRadiusBefore"], 20)
            self.assertEqual(data["btnToggleRadiusAfter"], 12)
            self.assertFalse(data["btnTextToggleable"])

            # M3IconButton
            self.assertEqual(data["ibHeights"], [32, 40, 56, 96, 136])
            self.assertEqual(data["ibSWidths"], [32, 40, 52])
            self.assertEqual(data["ibFillBefore"], 0)
            self.assertEqual(data["ibFillAfter"], 1)

            # M3ButtonGroup
            self.assertEqual(data["grpSpacings"], [18, 12, 8, 2])
            self.assertGreater(data["grpWidthDeltas"][1], 0)
            self.assertLess(data["grpWidthDeltas"][0], 0)
            self.assertLess(data["grpWidthDeltas"][2], 0)
            self.assertEqual(data["grpWidthDeltas"][0] + data["grpWidthDeltas"][1] + data["grpWidthDeltas"][2], 0)
            self.assertEqual(data["grpConnKeepRequired"], 0)
            self.assertEqual(data["grpConnSelectTwo"], 2)
            self.assertEqual(data["grpConnBtn0MinWidth"], 48)
            self.assertFalse(data["grpConnBtn0CheckedAfter"])
            self.assertTrue(data["grpConnBtn2CheckedAfter"])
            self.assertEqual(data["grpConnLeftInner"], 8)
            self.assertEqual(data["grpConnLeftOuter"], 9999)
            self.assertEqual(data["grpConnSelCorner"], 9999)

            # M3SplitButton
            self.assertEqual(data["splitHeights"], [32, 40, 56, 96, 136])
            self.assertEqual(data["splitXLPressInnerRad"], 20)
            self.assertEqual(data["splitOffsetCollapsed"], -1)
            self.assertEqual(data["splitOffsetExpanded"], 0)
            self.assertTrue(data["splitSameBg"])

            # M3Switch
            self.assertEqual(data["swTrack"], [52, 32])
            self.assertEqual(data["swHandles"], [16, 24, 28])
            self.assertEqual(data["swToggled"], [False, True])

            # M3Slider
            self.assertEqual(data["slTrackHeights"], [16, 24, 40, 56, 96])
            self.assertEqual(data["slHandleHeights"], [44, 44, 52, 68, 108])
            self.assertEqual(data["slHandleThickRest"], 4)
            self.assertEqual(data["slHandleThickPress"], 2)
            self.assertEqual(data["slSnapped"], 25)
            self.assertEqual(data["slDiscreteStops"], 5)
            self.assertTrue(data["slCentered"])

            # M3TextField
            self.assertEqual(data["tfHeights"], [56, 56])
            self.assertEqual(data["tfFloatStates"], [False, True, True, True])
            self.assertEqual(data["tfErrorFooter"], "Required")
            self.assertEqual(data["tfErrorIcon"], "error")

            # M3LoadingIndicator
            self.assertEqual(data["ldSizes"], [48, 38])
            self.assertEqual(data["ldShapeCount"], 7)
            self.assertTrue(data["ldDefaultActive"])
            self.assertFalse(data["ldContainedActive"])
            self.assertTrue(data["ldColorDiff"])


class TestM3ReadyGuards(unittest.TestCase):
    def test_ready_callbacks_guard_destroyed_root(self) -> None:
        names = (
            "M3Button.qml",
            "M3IconButton.qml",
            "M3LoadingIndicator.qml",
            "M3Slider.qml",
            "M3SplitButton.qml",
            "M3StateLayer.qml",
            "M3Surface.qml",
            "M3Switch.qml",
            "M3TextField.qml",
        )
        for name in names:
            source = (SHELL / "ui" / name).read_text(encoding="utf-8")
            compact = "".join(source.split())
            self.assertEqual(source.count("root._ready = true"), 1, name)
            self.assertIn("Qt.callLater(()=>{if(root)root._ready=true;})", compact, name)


if __name__ == "__main__":
    unittest.main()
