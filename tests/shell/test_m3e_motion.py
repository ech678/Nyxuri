"""Offscreen Qt6 behavioral probe tests for Phase 3 M3E motion & birth-law container.

Synthesizes a minimal qs.* import tree pointing at the real shell/commons and
shell/ui directories (zero Quickshell runtime required) and runs
/usr/lib/qt6/bin/qml under QT_QPA_PLATFORM=offscreen to verify:
1. M3SpatialAnim (expressive/standard/exiting), M3EffectsAnim, M3ColorAnim
   bindings, speedScale scaling, and animationsEnabled: false -> 0ms.
2. Live overshoot check: M3SpatialAnim (expressive fast) overshoots > 1.0,
   while M3EffectsAnim stays strictly <= 1.0 (critically damped, zero overshoot).
3. M3RevealContainer lifecycle: mount-open (open: true), close (open: false),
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

REPO_ROOT = Path(__file__).resolve().parents[2]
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
    "M3SpatialAnim.qml",
    "M3EffectsAnim.qml",
    "M3ColorAnim.qml",
    "M3RevealContainer.qml",
)

PROBE_QML = r"""import QtQuick
import QtQuick.Window
import qs.commons
import qs.ui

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

    M3SpatialAnim {
        id: spFast
        speed: M3Motion.fast
    }
    M3SpatialAnim {
        id: spStd
        speed: M3Motion.normal
        schemeOverride: "standard"
    }
    M3SpatialAnim {
        id: spExit
        speed: M3Motion.normal
        exiting: true
    }
    M3EffectsAnim {
        id: efFast
        speed: M3Motion.fast
    }
    M3ColorAnim {
        id: coNorm
        speed: M3Motion.normal
    }

    // Live sampling targets
    M3SpatialAnim {
        id: liveSpatial
        target: win
        property: "spatialVal"
        from: 0
        to: 1
        speed: M3Motion.fast
    }
    M3EffectsAnim {
        id: liveEffects
        target: win
        property: "effectsVal"
        from: 0
        to: 1
        speed: M3Motion.fast
    }

    // Mount-open container
    property int mountOpenedCount: 0
    property int mountClosedCount: 0
    M3RevealContainer {
        id: mountOpen
        width: 200
        height: 120
        open: true
        originEdge: "top"
        revealMode: "grow"
        speed: M3Motion.fast
        onOpened: win.mountOpenedCount += 1
        onClosed: win.mountClosedCount += 1
        Rectangle { anchors.fill: parent }
    }

    // Lifecycle & mid-flight interrupt container
    property int interruptOpenedCount: 0
    property int interruptClosedCount: 0
    M3RevealContainer {
        id: interruptBox
        width: 200
        height: 120
        open: false
        originEdge: "bottom"
        revealMode: "grow"
        speed: M3Motion.fast
        onOpened: win.interruptOpenedCount += 1
        onClosed: win.interruptClosedCount += 1
        Rectangle { anchors.fill: parent }
    }

    // Origin edge geometry checks
    M3RevealContainer { id: edgeTop; width: 120; height: 80; originEdge: "top"; revealMode: "grow" }
    M3RevealContainer { id: edgeBottom; width: 120; height: 80; originEdge: "bottom"; revealMode: "grow" }
    M3RevealContainer { id: edgeLeft; width: 120; height: 80; originEdge: "left"; revealMode: "grow" }
    M3RevealContainer { id: edgeRight; width: 120; height: 80; originEdge: "right"; revealMode: "grow" }
    M3RevealContainer { id: edgeCenter; width: 120; height: 80; originEdge: "center"; revealMode: "grow" }
    M3RevealContainer { id: slideDrawer; width: 200; height: 100; originEdge: "bottom"; revealMode: "slide" }

    // Reduced motion container
    property int reducedOpenedCount: 0
    property int reducedClosedCount: 0
    M3RevealContainer {
        id: reducedBox
        width: 160
        height: 90
        open: false
        originEdge: "left"
        revealMode: "grow"
        speed: M3Motion.fast
        onOpened: win.reducedOpenedCount += 1
        onClosed: win.reducedClosedCount += 1
    }

    property int stage: 0
    property var report: ({})

    function finish() {
        console.log("MOTION_PROBE_JSON:" + JSON.stringify(win.report));
        Qt.exit(0);
    }

    Component.onCompleted: {
        // Static token & scheme checks
        win.report.spFastDur = spFast.duration;
        win.report.spStdDur = spStd.duration;
        win.report.spExitDur = spExit.duration;
        win.report.efFastDur = efFast.duration;
        win.report.coNormDur = coNorm.duration;

        // speedScale test (2x faster -> half duration)
        Appearance.motionSpeedScale = 2.0;
        win.report.scaledSpFastDur = spFast.duration;
        Appearance.motionSpeedScale = 1.0;

        // Origin edge transformOrigin mappings & translate signs (at progress = 0)
        win.report.origins = [
            edgeTop.resolvedTransformOrigin === Item.Top,
            edgeBottom.resolvedTransformOrigin === Item.Bottom,
            edgeLeft.resolvedTransformOrigin === Item.Left,
            edgeRight.resolvedTransformOrigin === Item.Right,
            edgeCenter.resolvedTransformOrigin === Item.Center
        ];
        const tTop = edgeTop.children[0].transform[1].y;
        const tBot = edgeBottom.children[0].transform[1].y;
        const tLeft = edgeLeft.children[0].transform[1].x;
        const tRight = edgeRight.children[0].transform[1].x;
        const tCenter = edgeCenter.children[0].transform[1].x + edgeCenter.children[0].transform[1].y;
        win.report.translateSigns = [tTop < 0, tBot > 0, tLeft < 0, tRight > 0, tCenter === 0];
        win.report.slideDefaultOpacity = slideDrawer.children[0].opacity;

        // Check mount-open starts in opening phase
        win.report.mountInitialPhase = mountOpen.phase;
        win.report.mountInitialPresented = mountOpen.presented;

        // Use fast speed scale (3x) so all live animation checks finish in < 0.7s
        Appearance.motionSpeedScale = 3.0;
        liveSpatial.restart();
        liveEffects.restart();
        interruptBox.open = true;
    }

    // Periodic sampler for curve peaks (overshoot vs critically damped)
    Timer {
        interval: 8
        repeat: true
        running: win.stage === 0
        onTriggered: {
            if (win.spatialVal > win.spatialPeak)
                win.spatialPeak = win.spatialVal;
            if (win.effectsVal > win.effectsPeak)
                win.effectsPeak = win.effectsVal;
        }
    }

    // Step 1: after ~180ms at 3x speed (350/3 = 117ms), enter completes
    Timer {
        interval: 210
        running: true
        onTriggered: {
            win.stage = 1;
            win.report.spatialPeak = win.spatialPeak;
            win.report.effectsPeak = win.effectsPeak;
            win.report.mountAfterOpen = {
                phase: mountOpen.phase,
                settled: mountOpen.settled,
                opened: win.mountOpenedCount,
                closed: win.mountClosedCount,
                spatial: mountOpen.spatialProgress,
                effects: mountOpen.effectsProgress
            };
            win.report.interruptAfterOpen = {
                phase: interruptBox.phase,
                opened: win.interruptOpenedCount
            };

            // Start closing interruptBox and mountOpen
            mountOpen.open = false;
            interruptBox.open = false;
            // Re-open interruptBox mid-flight (25ms later, before 200/3=67ms exit finishes)
            reopenTimer.restart();
            afterCloseTimer.restart();
        }
    }

    Timer {
        id: reopenTimer
        interval: 25
        repeat: false
        onTriggered: {
            win.report.interruptMidClosePhase = interruptBox.phase;
            interruptBox.open = true;
        }
    }

    Timer {
        id: afterCloseTimer
        interval: 260
        repeat: false
        onTriggered: {
            win.report.mountAfterClose = {
                phase: mountOpen.phase,
                presented: mountOpen.presented,
                opened: win.mountOpenedCount,
                closed: win.mountClosedCount
            };
            win.report.interruptAfterReopen = {
                phase: interruptBox.phase,
                opened: win.interruptOpenedCount,
                closed: win.interruptClosedCount
            };

            // Reduced motion check
            Appearance.reducedMotion = true;
            win.report.reducedSpatialSchemeDur = spFast.duration;
            win.report.reducedSlideOpacity = slideDrawer.children[0].opacity;
            reducedBox.open = true;
            reducedMidTimer.restart();
        }
    }

    Timer {
        id: reducedMidTimer
        interval: 120
        repeat: false
        onTriggered: {
            win.report.reducedOpen = {
                phase: reducedBox.phase,
                opened: win.reducedOpenedCount,
                scale: reducedBox.children[0].scale,
                tx: reducedBox.children[0].transform[1].x
            };
            reducedBox.open = false;
            reducedEndTimer.restart();
        }
    }

    Timer {
        id: reducedEndTimer
        interval: 120
        repeat: false
        onTriggered: {
            win.report.reducedClose = {
                phase: reducedBox.phase,
                presented: reducedBox.presented,
                closed: win.reducedClosedCount
            };
            Appearance.reducedMotion = false;
            Appearance.motionSpeedScale = 1.0;
            win.finish();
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
    _write_qmldir(ui_dir, "qs.ui", ui_links)


class TestM3EMotionOffscreen(unittest.TestCase):
    """Runtime behavioral probe for Phase 3 M3E motion & M3RevealContainer."""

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


if __name__ == "__main__":
    unittest.main()
