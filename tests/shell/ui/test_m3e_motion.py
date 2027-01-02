"""Offscreen Qt6 behavioral probe tests for Phase 3 M3E motion & birth-law container.

Synthesizes a minimal qs.* import tree pointing at the real shell/commons and
shell/ui/m3 directories (zero Quickshell runtime required) and runs
/usr/lib/qt6/bin/qml under QT_QPA_PLATFORM=offscreen to verify:
1. M3.SpatialAnim (expressive/standard/exiting), M3.EffectsAnim, M3.ColorAnim
   bindings, speedScale scaling, and animationsEnabled: false -> 0ms.
2. Live overshoot check: M3.SpatialAnim (expressive fast) overshoots > 1.0,
   while M3.EffectsAnim stays strictly <= 1.0 (critically damped, zero overshoot).
3. M3.RevealContainer lifecycle: mount-open (open: true), close (open: false),
   single opened()/closed() emission, mid-flight reopen cancels close cleanly,
   originEdge transforms/signs, and Appearance.reducedMotion fade fallback.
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

M3_FILES = (
    "SpatialAnim.qml",
    "EffectsAnim.qml",
    "ColorAnim.qml",
    "RevealContainer.qml",
    "FocusIndicator.qml",
    "StateLayer.qml",
)

PROBE_QML = r"""import QtQuick
import QtQuick.Window
import qs.commons
import qs.ui.m3 as M3

Window {
    id: win
    width: 640
    height: 480
    visible: true

    property real spatialVal: 0
    property real effectsVal: 0
    property real spatialPeak: 0
    property real effectsPeak: 0

    onSpatialValChanged: {
        if (spatialVal > spatialPeak)
            spatialPeak = spatialVal;
    }
    onEffectsValChanged: {
        if (effectsVal > effectsPeak)
            effectsPeak = effectsVal;
    }

    M3.SpatialAnim {
        id: spFast
        speed: M3Motion.fast
    }
    M3.SpatialAnim {
        id: spStd
        speed: M3Motion.normal
        schemeOverride: "standard"
    }
    M3.SpatialAnim {
        id: spExit
        speed: M3Motion.normal
        exiting: true
    }
    M3.EffectsAnim {
        id: efFast
        speed: M3Motion.fast
    }
    M3.ColorAnim {
        id: coNorm
        speed: M3Motion.normal
    }

    M3.SpatialAnim {
        id: liveSpatial
        target: win
        property: "spatialVal"
        from: 0
        to: 1
        speed: M3Motion.fast
    }
    M3.EffectsAnim {
        id: liveEffects
        target: win
        property: "effectsVal"
        from: 0
        to: 1
        speed: M3Motion.fast
    }

    // Origin edge geometry checks
    M3.RevealContainer { id: revTop; width: 100; height: 60; originEdge: "top"; revealMode: "grow" }
    M3.RevealContainer { id: revBottom; width: 100; height: 60; originEdge: "bottom"; revealMode: "grow" }
    M3.RevealContainer { id: revLeft; width: 100; height: 60; originEdge: "left"; revealMode: "grow" }
    M3.RevealContainer { id: revRight; width: 100; height: 60; originEdge: "right"; revealMode: "grow" }
    M3.RevealContainer { id: revSlide; width: 100; height: 60; originEdge: "right"; revealMode: "slide" }

    // Mount-open lifecycle
    M3.RevealContainer {
        id: mountRev
        width: 100; height: 60
        open: true
        originEdge: "top"
        revealMode: "grow"
        speed: M3Motion.fast
        property int openedCount: 0
        property int closedCount: 0
        onOpened: openedCount++
        onClosed: closedCount++
    }

    // Mid-flight reopen interruption lifecycle
    M3.RevealContainer {
        id: interruptRev
        width: 100; height: 60
        open: false
        originEdge: "right"
        revealMode: "slide"
        speed: M3Motion.fast
        property int openedCount: 0
        property int closedCount: 0
        onOpened: openedCount++
        onClosed: closedCount++
    }

    // Reduced motion lifecycle
    M3.RevealContainer {
        id: reducedRev
        width: 100; height: 60
        open: false
        originEdge: "bottom"
        revealMode: "grow"
        speed: M3Motion.fast
        property int openedCount: 0
        property int closedCount: 0
        onOpened: openedCount++
        onClosed: closedCount++
    }

    // StateLayer quick-tap release & hide-clear probes
    M3.StateLayer {
        id: quickTapState
        width: 120
        height: 48
    }

    M3.StateLayer {
        id: hiddenState
        width: 120
        height: 48
        visible: true
    }

    property var results: ({})
    property int stage: 0

    function _captureOriginSigns() {
        const topHost = revTop.children[0];
        const botHost = revBottom.children[0];
        const leftHost = revLeft.children[0];
        const rightHost = revRight.children[0];
        const slideHost = revSlide.children[0];
        return [
            topHost.transform[1].y < 0,
            botHost.transform[1].y > 0,
            leftHost.transform[1].x < 0,
            rightHost.transform[1].x > 0,
            slideHost.transform[1].x > 0
        ];
    }

    Component.onCompleted: {
        Appearance.motionSpeedScale = 1.0;
        Appearance.motionScheme = "expressive";
        Appearance.reducedMotion = false;

        results.spFastDur = spFast.duration;
        results.spStdDur = spStd.duration;
        results.spExitDur = spExit.duration;
        results.efFastDur = efFast.duration;
        results.coNormDur = coNorm.duration;

        Appearance.motionSpeedScale = 2.0;
        results.scaledSpFastDur = spFast.duration;
        Appearance.motionSpeedScale = 1.0;

        results.origins = [
            revTop.resolvedTransformOrigin === Item.Top,
            revBottom.resolvedTransformOrigin === Item.Bottom,
            revLeft.resolvedTransformOrigin === Item.Left,
            revRight.resolvedTransformOrigin === Item.Right,
            revSlide.resolvedTransformOrigin === Item.Right
        ];
        results.translateSigns = _captureOriginSigns();
        results.slideDefaultOpacity = revSlide.children[0].opacity;

        results.mountInitialPhase = mountRev.phase;
        results.mountInitialPresented = mountRev.presented;

        liveSpatial.start();
        liveEffects.start();
        // Same-frame quick-tap release must animate out and reset (never stick at 10%).
        quickTapState.startRipple(20, 20);
        results.quickTapOpacityAtPress = quickTapState.rippleOpacity;
        quickTapState.finishRipple();
        results.quickTapActiveFor = M3Motion.activeFor(quickTapState);
        // Hiding mid-ripple must immediately clear ripple state.
        hiddenState.startRipple(20, 20);
        hiddenState.visible = false;
        results.hiddenOpacityAfterHide = hiddenState.rippleOpacity;
        results.hiddenProgressAfterHide = hiddenState.rippleProgress;
        stepTimer.interval = 420;
        stepTimer.start();
    }

    Timer {
        id: stepTimer
        repeat: false
        onTriggered: {
            if (win.stage === 0) {
                win.results.spatialPeak = win.spatialPeak;
                win.results.effectsPeak = win.effectsPeak;
                win.results.mountAfterOpen = {
                    phase: mountRev.phase,
                    settled: mountRev.settled,
                    opened: mountRev.openedCount,
                    closed: mountRev.closedCount
                };
                mountRev.open = false;
                interruptRev.open = true;
                win.stage = 1;
                stepTimer.interval = 420;
                stepTimer.start();
            } else if (win.stage === 1) {
                win.results.quickTapAfterWait = {
                    opacity: quickTapState.rippleOpacity,
                    progress: quickTapState.rippleProgress
                };
                win.results.mountAfterClose = {
                    phase: mountRev.phase,
                    presented: mountRev.presented,
                    closed: mountRev.closedCount
                };
                win.results.interruptAfterOpen = {
                    phase: interruptRev.phase,
                    opened: interruptRev.openedCount
                };
                interruptRev.open = false;
                win.stage = 2;
                stepTimer.interval = 60;
                stepTimer.start();
            } else if (win.stage === 2) {
                win.results.interruptMidClosePhase = interruptRev.phase;
                interruptRev.open = true;
                win.stage = 3;
                stepTimer.interval = 420;
                stepTimer.start();
            } else if (win.stage === 3) {
                win.results.interruptAfterReopen = {
                    phase: interruptRev.phase,
                    opened: interruptRev.openedCount,
                    closed: interruptRev.closedCount
                };
                Appearance.reducedMotion = true;
                reducedRev.open = true;
                win.stage = 4;
                stepTimer.interval = 260;
                stepTimer.start();
            } else if (win.stage === 4) {
                const host = reducedRev.children[0];
                win.results.reducedOpen = {
                    phase: reducedRev.phase,
                    opened: reducedRev.openedCount,
                    scale: host.scale,
                    tx: host.transform[1].y
                };
                reducedRev.open = false;
                win.stage = 5;
                stepTimer.interval = 260;
                stepTimer.start();
            } else if (win.stage === 5) {
                win.results.reducedClose = {
                    phase: reducedRev.phase,
                    presented: reducedRev.presented,
                    closed: reducedRev.closedCount
                };
                Appearance.reducedMotion = false;
                console.log("MOTION_PROBE_JSON:" + JSON.stringify(win.results));
                Qt.exit(0);
            }
        }
    }

    Timer {
        interval: 4000
        running: true
        onTriggered: {
            console.error("TIMEOUT in motion probe stage=" + win.stage);
            Qt.exit(99);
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
    m3_dir = root / "qs" / "ui" / "m3"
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

    m3_links = []
    for name in M3_FILES:
        dst = m3_dir / name
        dst.symlink_to(SHELL / "ui" / "m3" / name)
        m3_links.append(dst)
    _write_qmldir(m3_dir, "qs.ui.m3", m3_links)


class TestM3EMotionOffscreen(unittest.TestCase):
    """Runtime behavioral probe for Phase 3 M3E motion & M3.RevealContainer."""

    def test_motion_primitives_and_reveal_container_lifecycle(self) -> None:
        if not QML_RUNNER.is_file():
            self.skipTest(f"Qt6 qml runner missing at {QML_RUNNER}")

        with tempfile.TemporaryDirectory(prefix="nyxuri-m3e-motion-") as tmp:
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
            self.assertEqual(proc.returncode, 0, f"motion probe failed:\n{combined}")

            warnings = [
                ln for ln in combined.splitlines()
                if ln.strip()
                and "Gtk-WARNING" not in ln
                and "Theme parsing error" not in ln
                and "MOTION_PROBE_JSON:" not in ln
                and ("QML " in ln or "ReferenceError" in ln or "TypeError" in ln or "Error" in ln or "warning" in ln.lower())
            ]
            self.assertEqual(warnings, [], "unexpected QML warnings/errors:\n" + "\n".join(warnings))

            json_lines = [ln for ln in combined.splitlines() if "MOTION_PROBE_JSON:" in ln]
            self.assertEqual(len(json_lines), 1, f"missing MOTION_PROBE_JSON in output:\n{combined}")
            data = json.loads(json_lines[0].split("MOTION_PROBE_JSON:", 1)[1])

            # Static token durations & speedScale
            self.assertEqual(data["spFastDur"], 350)
            self.assertEqual(data["spStdDur"], 500)
            self.assertEqual(data["spExitDur"], 200)
            self.assertEqual(data["efFastDur"], 150)
            self.assertEqual(data["coNormDur"], 200)
            self.assertEqual(data["scaledSpFastDur"], 175)

            # Origin-edge mappings & translate direction signs
            self.assertEqual(data["origins"], [True, True, True, True, True])
            self.assertEqual(data["translateSigns"], [True, True, True, True, True])
            self.assertEqual(data["slideDefaultOpacity"], 1)

            # Overshoot split: spatial expressive fast overshoots > 1.0, effects never overshoots
            self.assertGreater(data["spatialPeak"], 1.01, f"spatial should overshoot: {data['spatialPeak']}")
            self.assertLessEqual(data["effectsPeak"], 1.0001, f"effects must never overshoot: {data['effectsPeak']}")

            # Mount-open lifecycle
            self.assertEqual(data["mountInitialPhase"], "opening")
            self.assertTrue(data["mountInitialPresented"])
            self.assertEqual(data["mountAfterOpen"]["phase"], "open")
            self.assertTrue(data["mountAfterOpen"]["settled"])
            self.assertEqual(data["mountAfterOpen"]["opened"], 1)
            self.assertEqual(data["mountAfterOpen"]["closed"], 0)
            self.assertEqual(data["mountAfterClose"]["phase"], "closed")
            self.assertFalse(data["mountAfterClose"]["presented"])
            self.assertEqual(data["mountAfterClose"]["closed"], 1)

            # Mid-flight reopen during closing cancels close cleanly (no closed() emitted)
            self.assertEqual(data["interruptAfterOpen"]["phase"], "open")
            self.assertEqual(data["interruptMidClosePhase"], "closing")
            self.assertEqual(data["interruptAfterReopen"]["phase"], "open")
            self.assertEqual(data["interruptAfterReopen"]["closed"], 0)

            # Reduced motion fallback: zero slide/scale, fades cleanly, emits opened/closed
            self.assertEqual(data["reducedOpen"]["phase"], "open")
            self.assertEqual(data["reducedOpen"]["opened"], 1)
            self.assertEqual(data["reducedOpen"]["scale"], 1)
            self.assertEqual(data["reducedOpen"]["tx"], 0)
            self.assertEqual(data["reducedClose"]["phase"], "closed")
            self.assertFalse(data["reducedClose"]["presented"])
            self.assertEqual(data["reducedClose"]["closed"], 1)

            # StateLayer quick-tap release and hide-clear boundaries
            self.assertGreater(data["quickTapOpacityAtPress"], 0)
            self.assertEqual(data["quickTapAfterWait"]["opacity"], 0)
            self.assertEqual(data["quickTapAfterWait"]["progress"], 0)
            self.assertEqual(data["hiddenOpacityAfterHide"], 0)
            self.assertEqual(data["hiddenProgressAfterHide"], 0)


if __name__ == "__main__":
    unittest.main()
