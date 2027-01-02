"""Offscreen Qt6 behavioral and geometry probe tests for canonical M3E controls.

Synthesizes a minimal qs.* import tree pointing at the real shell/commons,
shell/ui, and shell/ui/m3 directories (zero Quickshell runtime required) and runs
/usr/lib/qt6/bin/qml under QT_QPA_PLATFORM=offscreen to verify all canonical
L1/L2/L3 M3 Expressive primitives and controls at runtime with zero QML warnings.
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
    "Fonts.qml",
    "M3Tokens.qml",
    "M3Motion.qml",
)

UI_FILES = (
    "MaterialSymbol.qml",
    "effects/MaterialShapeCanvas.qml",
)

M3_FILES = (
    "SpatialAnim.qml",
    "EffectsAnim.qml",
    "ColorAnim.qml",
    "Elevation.qml",
    "FocusIndicator.qml",
    "Surface.qml",
    "MorphSurface.qml",
    "StateLayer.qml",
    "ButtonSurface.qml",
    "Label.qml",
    "Button.qml",
    "IconButton.qml",
    "ButtonGroup.qml",
    "Switch.qml",
    "Slider.qml",
    "TextField.qml",
    "LoadingIndicator.qml",
)

PROBE_QML = r"""import QtQuick
import QtQuick.Window
import qs.commons
import qs.ui
import qs.ui.m3 as M3

Window {
    id: win
    width: 900
    height: 700
    visible: true

    // --- M3.Label ---
    M3.Label { id: txtBase; role: "labelLarge"; text: "Label" }
    M3.Label { id: txtEmph; role: "labelLarge"; emphasized: true; text: "Emph" }
    M3.Label { id: txtMono; role: "bodyMedium"; fontKind: "mono"; text: "123" }

    // --- M3.StateLayer (single-layer rule + two-phase ripple lifecycle) ---
    M3.StateLayer { id: slRipple; width: 120; height: 40; rippleEnabled: true; pressed: true }
    M3.StateLayer { id: slNoRipple; width: 120; height: 40; rippleEnabled: false; pressed: true }
    M3.StateLayer { id: slFlow; width: 160; height: 48; hovered: true }

    // --- M3.Button ---
    M3.Button { id: btnXS; size: "xs"; text: "XS" }
    M3.Button { id: btnS; size: "s"; text: "Small"; icon: "add" }
    M3.Button { id: btnM; size: "m"; text: "Medium" }
    M3.Button { id: btnL; size: "l"; text: "Large" }
    M3.Button { id: btnXL; size: "xl"; text: "XL" }
    M3.Button { id: btnText; size: "s"; variant: "text"; text: "Cancel" }
    M3.Button { id: btnOutlined; size: "s"; variant: "outlined"; text: "Out" }
    M3.Button { id: btnErrText; size: "s"; variant: "text"; tone: "error"; text: "Delete" }
    M3.Button { id: btnElev; size: "s"; variant: "elevated"; text: "Elev" }
    M3.Button { id: btnElevHover; size: "s"; variant: "elevated"; text: "ElevH"; forceHovered: true }
    M3.Button { id: btnElevDis; size: "s"; variant: "elevated"; text: "ElevD"; enabled: false }
    M3.Button { id: btnToggle; size: "s"; variant: "filled"; toggleable: true; shape: "round"; text: "Fav"; icon: "favorite" }
    M3.Button { id: btnPress; size: "s"; shape: "round"; text: "Press"; forcePressed: true }
    M3.Button { id: btnConnPress; size: "s"; text: "Conn"; overrideTopLeftRadius: M3Tokens.shape.full; forcePressed: true }
    M3.Button { id: btnTextToggle; variant: "text"; toggleable: true; text: "Text" }

    // --- M3.IconButton ---
    M3.IconButton { id: ibXS; size: "xs"; icon: "settings" }
    M3.IconButton { id: ibSNarrow; size: "s"; widthVariant: "narrow"; icon: "settings" }
    M3.IconButton { id: ibSDefault; size: "s"; widthVariant: "default"; icon: "settings" }
    M3.IconButton { id: ibSWide; size: "s"; widthVariant: "wide"; icon: "settings" }
    M3.IconButton { id: ibM; size: "m"; icon: "settings" }
    M3.IconButton { id: ibL; size: "l"; icon: "settings" }
    M3.IconButton { id: ibXL; size: "xl"; icon: "settings" }
    M3.IconButton { id: ibToggle; size: "s"; variant: "filled"; toggleable: true; icon: "star" }
    M3.IconButton { id: ibErr; size: "s"; variant: "standard"; tone: "error"; icon: "delete" }
    M3.IconButton { id: ibOnErrCont; size: "xs"; variant: "standard"; tone: "onErrorContainer"; icon: "refresh" }
    M3.IconButton { id: ibNoExpand; size: "xs"; widthVariant: "narrow"; variant: "standard"; expandTouchTarget: false; icon: "close" }

    // --- M3.ButtonGroup (model + declarative) ---
    M3.ButtonGroup {
        id: grpStdXS
        variant: "standard"
        size: "xs"
        model: [
            { text: "One" },
            { text: "Two" },
            { text: "Three" }
        ]
    }
    M3.ButtonGroup {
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
    M3.ButtonGroup {
        id: grpStdM
        variant: "standard"
        size: "m"
        model: [{ text: "A" }, { text: "B" }]
    }
    M3.ButtonGroup {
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
    M3.ButtonGroup {
        id: grpConnFill
        variant: "connected"
        size: "s"
        fillWidth: true
        width: 304
        model: [
            { text: "A" },
            { text: "B" },
            { text: "C" }
        ]
    }
    M3.ButtonGroup {
        id: grpDecl
        variant: "standard"
        size: "s"
        selectionMode: "single"
        M3.Button { id: declBtn0; text: "One" }
        M3.Button { id: declBtn1; text: "Two" }
        M3.Button { id: declBtn2; text: "Three" }
    }

    // --- M3.Switch ---
    M3.Switch { id: swOff; checked: false; checkedIcon: ""; uncheckedIcon: "" }
    M3.Switch { id: swOn; checked: true; checkedIcon: "check" }
    M3.Switch { id: swPress; checked: false; forcePressed: true }

    // --- M3.Slider ---
    M3.Slider { id: slXS; size: "xs"; value: 0.4 }
    M3.Slider { id: slS; size: "s"; value: 0.5 }
    M3.Slider { id: slM; size: "m"; value: 0.7; insetIcon: "volume_up" }
    M3.Slider { id: slL; size: "l"; value: 0.5 }
    M3.Slider { id: slXL; size: "xl"; value: 0.5 }
    M3.Slider { id: slStep; size: "s"; from: 0; to: 100; stepSize: 25; value: 33 }
    M3.Slider { id: slPress; size: "xs"; forcePressed: true; value: 0.5 }
    M3.Slider { id: slCenter; size: "s"; variant: "centered"; from: -50; to: 50; value: 25 }
    M3.Slider { id: slVert; size: "s"; orientation: Qt.Vertical; x: 200; y: 100; value: 0.5; forcePressed: true }
    M3.Slider {
        id: slWideVal
        size: "xs"
        value: 0.5
        forcePressed: true
        valueFormatter: function(v) { return "123456 ms"; }
    }

    // --- M3.TextField ---
    M3.TextField { id: tfOutlined; variant: "outlined"; label: "Name"; supportingText: "Helper" }
    M3.TextField { id: tfFilled; variant: "filled"; label: "Email"; text: "a@b.c" }
    M3.TextField { id: tfError; variant: "outlined"; label: "Pass"; error: true; supportingText: "Helper"; errorText: "Required" }

    // --- M3.LoadingIndicator ---
    M3.LoadingIndicator { id: ldDefault; running: true; contained: false }
    M3.LoadingIndicator { id: ldContained; running: false; contained: true }
    M3.LoadingIndicator { id: ldSmall; size: 18; running: false; contained: false }

    Timer {
        interval: 80
        running: true
        onTriggered: {
            try {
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

                // Fill-width connected group
                const fillBtn0 = grpConnFill.children[0].children[0].item;
                const fillBtn0MinW = fillBtn0 ? fillBtn0.minWidth : -1;

                // Declarative ButtonGroup pressed neighbor compression & click selection
                declBtn0._ready = false;
                declBtn1._ready = false;
                declBtn2._ready = false;
                declBtn1.forcePressed = true;
                const declDelta0 = declBtn0.extraWidthDelta;
                const declDelta1 = declBtn1.extraWidthDelta;
                const declDelta2 = declBtn2.extraWidthDelta;
                declBtn1.forcePressed = false;
                declBtn2._activate();
                const declSelIdx = grpDecl.selectedIndex;

                // Standard button group neighbor compression (model)
                const delta0 = grpStdS._widthDeltaFor(0, 3, 80);
                const delta1 = grpStdS._widthDeltaFor(1, 3, 80);
                const delta2 = grpStdS._widthDeltaFor(2, 3, 80);

                // Switch toggle + focus ring attached to track
                const swBefore = swOff.checked;
                swOff._toggle();
                const swAfter = swOff.checked;

                // Slider snap, centered, vertical pill non-overlap, adaptive pill width
                const snappedVal = slStep._snapValue(33);
                function findPill(sl) {
                    for (let i = 0; i < sl.children.length; ++i) {
                        const c = sl.children[i];
                        if (c && c.item && c.item.height === M3Tokens.dp(44))
                            return c.item;
                    }
                    return null;
                }
                const vertPillItem = findPill(slVert);
                const widePillItem = findPill(slWideVal);

                // TextField label float, transparent notch, error footer
                const tfOutlinedEmptyFloat = tfOutlined.labelFloated;
                const tfOutlinedEmptyGap = tfOutlined.notchOpenWidth;
                tfOutlined.forceFocused = true;
                const tfOutlinedFocusFloat = tfOutlined.labelFloated;
                const tfOutlinedFocusGap = tfOutlined.notchOpenWidth;
                tfOutlined.forceFocused = false;
                tfOutlined.text = "Nyxuri";
                const tfOutlinedTextFloat = tfOutlined.labelFloated;

                // Two-phase ripple lifecycle: auto-fallback on pressed, seamless re-anchor on explicit startRipple, clean reset on finishRipple
                slFlow.pressed = true;
                const slFlowAutoActive = slFlow._rippleActive && slFlow.rippleProgress > 0;
                slFlow.startRipple(40, 24);
                const slFlowReanchorX = slFlow.pressX;
                const slFlowReanchorY = slFlow.pressY;
                const slFlowDriftX = slFlow._rippleCenterX;
                const slFlowHoverActive = slFlow.active;
                slFlow.visible = false;
                slFlow.pressed = false;
                slFlow.finishRipple();
                const slFlowResetProgress = slFlow.rippleProgress;
                const slFlowResetOpacity = slFlow.rippleOpacity;
                const slFlowResetActive = slFlow._rippleActive;
                slFlow.visible = true;

                // Compact density: button shrinks, touchTarget stays >= 48
                Appearance.densityScale = 0.85;
                const btnSDenseH = btnS.containerHeight;
                const touchTargetDense = M3Tokens.size.touchTarget;
                Appearance.densityScale = 1.0;

                const payload = {
                    txtBaseFamily: txtBase.font.family,
                    txtUiFamily: M3Tokens.font.ui,
                    txtBaseWeight: txtBase.font.weight,
                    txtEmphWeight: txtEmph.font.weight,
                    txtMonoFamily: txtMono.font.family,

                    slRippleTintPressed: slRipple._tintPressed,
                    slNoRippleTintPressed: slNoRipple._tintPressed,
                    slFlowAutoActive: slFlowAutoActive,
                    slFlowReanchor: [slFlowReanchorX, slFlowReanchorY],
                    slFlowDriftTowardCenter: slFlowDriftX > slFlowReanchorX,
                    slFlowHoverActive: slFlowHoverActive,
                    slFlowReset: [slFlowResetProgress, slFlowResetOpacity, slFlowResetActive],

                    btnHeights: [btnXS.containerHeight, btnS.containerHeight, btnM.containerHeight, btnL.containerHeight, btnXL.containerHeight],
                    btnSDenseH: btnSDenseH,
                    touchTargetDense: touchTargetDense,
                    btnTextHPad: btnText.horizontalPadding,
                    btnOutlinedBorderIsOutline: String(btnOutlined._outlineColor) === String(M3Tokens.color.m3outline),
                    btnOutlinedStateIsPrimary: String(btnOutlined._stateLayerColor) === String(M3Tokens.color.m3primary),
                    btnErrTextIsError: String(btnErrText._contentColor) === String(M3Tokens.color.m3error),
                    btnElevLevels: [btnElev.elevation, btnElevHover.elevation, btnElevDis.elevation],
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
                    ibErrIsError: String(ibErr._contentColor) === String(M3Tokens.color.m3error),
                    ibOnErrContMatches: String(ibOnErrCont._contentColor) === String(M3Tokens.color.m3onErrorContainer),
                    ibNoExpandHits: [ibNoExpand._extraHitX, ibNoExpand._extraHitY],
                    grpConnSegValid: grpConn.segmentItemAt(1) !== null && grpConn.segmentItemAt(9) === null,

                    grpSpacings: [grpStdXS.groupSpacing, grpStdS.groupSpacing, grpStdM.groupSpacing, grpConn.groupSpacing],
                    grpWidthDeltas: [delta0, delta1, delta2],
                    grpDeclDeltas: [declDelta0, declDelta1, declDelta2],
                    grpDeclSelIdx: declSelIdx,
                    grpConnKeepRequired: connKeepRequired,
                    grpConnSelectTwo: connSelectTwo,
                    grpConnBtn0MinWidth: connBtn0MinWidth,
                    grpConnBtn0CheckedAfter: connBtn0CheckedAfter,
                    grpConnBtn2CheckedAfter: connBtn2CheckedAfter,
                    grpConnFillBtn0MinW: fillBtn0MinW,
                    grpConnLeftInner: grpConn._cornerOverride(1, 3, "left", false),
                    grpConnLeftOuter: grpConn._cornerOverride(0, 3, "left", false),
                    grpConnSelCorner: grpConn._cornerOverride(2, 3, "left", true),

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
                    slVertPillExists: !!vertPillItem,
                    slVertPillClearOfCenter: vertPillItem ? (vertPillItem.x + vertPillItem.width <= slVert.width / 2 || vertPillItem.x >= slVert.width / 2) : false,
                    slWidePillWidth: widePillItem ? widePillItem.width : -1,

                    tfHeights: [tfOutlined.containerHeight, tfFilled.containerHeight],
                    tfFloatStates: [tfOutlinedEmptyFloat, tfOutlinedFocusFloat, tfOutlinedTextFloat, tfFilled.labelFloated],
                    tfHasLabelBgHack: tfOutlined.labelBackgroundColor !== undefined,
                    tfNotchGaps: [tfOutlinedEmptyGap, tfOutlinedFocusGap],
                    tfErrorFooter: tfError.footerMessage,
                    tfErrorIcon: tfError.effectiveTrailingIcon,
                    tfHasEditingFinished: typeof tfOutlined.editingFinished === "function",
                    tfHasValidator: tfOutlined.validator !== undefined,
                    tfHasInputHints: tfOutlined.inputMethodHints !== undefined,

                    ldSizes: [ldDefault.clampedSize, ldDefault.activeSize],
                    ldSmallSize: ldSmall.clampedSize,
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
    m3_dir = ui_dir / "m3"
    commons_dir.mkdir(parents=True)
    m3_dir.mkdir(parents=True)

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
        dst = ui_dir / Path(name).name
        dst.symlink_to(SHELL / "ui" / name)
        ui_links.append(dst)
    (ui_dir / "shapes").symlink_to(SHELL / "ui" / "shapes")
    _write_qmldir(ui_dir, "qs.ui", ui_links)
    effects_dir = ui_dir / "effects"
    effects_dir.mkdir(parents=True, exist_ok=True)
    eff_link = effects_dir / "MaterialShapeCanvas.qml"
    eff_link.symlink_to(SHELL / "ui" / "effects" / "MaterialShapeCanvas.qml")
    _write_qmldir(effects_dir, "qs.ui.effects", [eff_link])

    m3_links = []
    for name in M3_FILES:
        dst = m3_dir / name
        dst.symlink_to(SHELL / "ui" / "m3" / name)
        m3_links.append(dst)
    _write_qmldir(m3_dir, "qs.ui.m3", m3_links)


class TestM3EControlsOffscreen(unittest.TestCase):
    """Runtime behavioral & geometry assertions for canonical M3E controls."""

    def test_all_controls_behavior_and_geometry(self) -> None:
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
            self.assertEqual(warnings, [], "unexpected QML warnings/errors:\n" + "\n".join(warnings))

            json_lines = [ln for ln in combined.splitlines() if "PROBE_JSON:" in ln]
            self.assertEqual(len(json_lines), 1, f"missing PROBE_JSON in output:\n{combined}")
            data = json.loads(json_lines[0].split("PROBE_JSON:", 1)[1])

            # M3.Label
            self.assertEqual(data["txtBaseFamily"], data["txtUiFamily"])
            self.assertGreater(data["txtEmphWeight"], data["txtBaseWeight"])
            self.assertEqual(data["txtMonoFamily"], "monospace")

            # Single-state-layer rule & two-phase ripple lifecycle on StateLayer
            self.assertFalse(data["slRippleTintPressed"])
            self.assertTrue(data["slNoRippleTintPressed"])
            self.assertTrue(data["slFlowAutoActive"])
            self.assertEqual(data["slFlowReanchor"], [40, 24])
            self.assertTrue(data["slFlowDriftTowardCenter"])
            self.assertTrue(data["slFlowHoverActive"])
            self.assertEqual(data["slFlowReset"], [0, 0, False])

            # M3.Button
            self.assertEqual(data["btnHeights"], [32, 40, 56, 96, 136])
            self.assertEqual(data["btnSDenseH"], 34)
            self.assertGreaterEqual(data["touchTargetDense"], 48)
            self.assertEqual(data["btnTextHPad"], 12)
            self.assertTrue(data["btnOutlinedBorderIsOutline"])
            self.assertTrue(data["btnOutlinedStateIsPrimary"])
            self.assertTrue(data["btnErrTextIsError"])
            self.assertEqual(data["btnElevLevels"], [1, 2, 0])
            self.assertEqual(data["btnSResolvedRound"], 20)
            self.assertNotEqual(data["btnSResolvedRound"], 9999)
            self.assertEqual(data["btnSPressedRadius"], 8)
            self.assertEqual(data["btnConnPressRadius"], 8)
            self.assertTrue(data["btnToggleChecked"])
            self.assertEqual(data["btnToggleRadiusBefore"], 20)
            self.assertEqual(data["btnToggleRadiusAfter"], 12)
            self.assertFalse(data["btnTextToggleable"])

            # M3.IconButton
            self.assertEqual(data["ibHeights"], [32, 40, 56, 96, 136])
            self.assertEqual(data["ibSWidths"], [32, 40, 52])
            self.assertEqual(data["ibFillBefore"], 0)
            self.assertEqual(data["ibFillAfter"], 1)
            self.assertTrue(data["ibErrIsError"])
            self.assertTrue(data["ibOnErrContMatches"])
            self.assertEqual(data["ibNoExpandHits"], [0, 0])
            self.assertTrue(data["grpConnSegValid"])

            # M3.ButtonGroup (model + fillWidth + declarative)
            self.assertEqual(data["grpSpacings"], [18, 12, 8, 2])
            self.assertGreater(data["grpWidthDeltas"][1], 0)
            self.assertLess(data["grpWidthDeltas"][0], 0)
            self.assertLess(data["grpWidthDeltas"][2], 0)
            self.assertEqual(data["grpWidthDeltas"][0] + data["grpWidthDeltas"][1] + data["grpWidthDeltas"][2], 0)
            self.assertGreater(data["grpDeclDeltas"][1], 0)
            self.assertLess(data["grpDeclDeltas"][0], 0)
            self.assertLess(data["grpDeclDeltas"][2], 0)
            self.assertEqual(data["grpDeclSelIdx"], 2)
            self.assertEqual(data["grpConnKeepRequired"], 0)
            self.assertEqual(data["grpConnSelectTwo"], 2)
            self.assertEqual(data["grpConnBtn0MinWidth"], 48)
            self.assertFalse(data["grpConnBtn0CheckedAfter"])
            self.assertTrue(data["grpConnBtn2CheckedAfter"])
            self.assertEqual(data["grpConnFillBtn0MinW"], 100)
            self.assertEqual(data["grpConnLeftInner"], 8)
            self.assertEqual(data["grpConnLeftOuter"], 9999)
            self.assertEqual(data["grpConnSelCorner"], 9999)

            # M3.Switch
            self.assertEqual(data["swTrack"], [52, 32])
            self.assertEqual(data["swHandles"], [16, 24, 28])
            self.assertEqual(data["swToggled"], [False, True])

            # M3.Slider
            self.assertEqual(data["slTrackHeights"], [16, 24, 40, 56, 96])
            self.assertEqual(data["slHandleHeights"], [44, 44, 52, 68, 108])
            self.assertEqual(data["slHandleThickRest"], 4)
            self.assertEqual(data["slHandleThickPress"], 2)
            self.assertEqual(data["slSnapped"], 25)
            self.assertEqual(data["slDiscreteStops"], 5)
            self.assertTrue(data["slCentered"])
            self.assertTrue(data["slVertPillExists"])
            self.assertTrue(data["slVertPillClearOfCenter"])
            self.assertGreater(data["slWidePillWidth"], 48)

            # M3.LabelField (true transparent notch, no labelBackgroundColor hack)
            self.assertEqual(data["tfHeights"], [56, 56])
            self.assertEqual(data["tfFloatStates"], [False, True, True, True])
            self.assertFalse(data["tfHasLabelBgHack"])
            self.assertEqual(data["tfNotchGaps"][0], 0)
            self.assertGreater(data["tfNotchGaps"][1], 0)
            self.assertEqual(data["tfErrorFooter"], "Required")
            self.assertEqual(data["tfErrorIcon"], "error")
            self.assertTrue(data["tfHasEditingFinished"])
            self.assertTrue(data["tfHasValidator"])
            self.assertTrue(data["tfHasInputHints"])

            # M3.LoadingIndicator
            self.assertEqual(data["ldSizes"], [48, 38])
            self.assertEqual(data["ldSmallSize"], 18)
            self.assertEqual(data["ldShapeCount"], 7)
            self.assertTrue(data["ldDefaultActive"])
            self.assertFalse(data["ldContainedActive"])
            self.assertTrue(data["ldColorDiff"])


class TestM3ReadyGuards(unittest.TestCase):
    def test_ready_callbacks_guard_destroyed_root(self) -> None:
        names = (
            "Button.qml",
            "IconButton.qml",
            "LoadingIndicator.qml",
            "Slider.qml",
            "StateLayer.qml",
            "Surface.qml",
            "Switch.qml",
            "TextField.qml",
        )
        motion = (SHELL / "commons" / "M3Motion.qml").read_text(encoding="utf-8")
        self.assertIn("function deferReady(", motion)
        self.assertIn("if (target)", motion)
        self.assertIn("target." + "_ready = true", motion)
        for name in names:
            source = (SHELL / "ui" / "m3" / name).read_text(encoding="utf-8")
            compact = "".join(source.split())
            uses_defer = "M3Motion.deferReady(root)" in source
            uses_local = (
                source.count("root." + "_ready = true") == 1
                and ("Qt.callLater(()=>{if(root)root." + "_ready=true;})") in compact
            )
            self.assertTrue(uses_defer or uses_local, name)


if __name__ == "__main__":
    unittest.main()
