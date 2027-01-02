"""Offscreen Qt6 behavioral and geometry probe tests for M3 PlainTooltip.

Loads the real shell/ui/containers/TooltipCoordinator.js and
shell/ui/containers/PopupToolTip.qml against a minimal Quickshell stub module
(zero live Wayland compositor required) and runs /usr/lib/qt6/bin/qml under
QT_QPA_PLATFORM=offscreen.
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
    "Label.qml",
)

QUICKSHELL_STUB = """pragma Singleton
import QtQuick
QtObject {
    property var screens: []
}
"""

QUICKSHELL_EDGES_STUB = """import QtQuick
QtObject {
    enum Edge {
        Top = 1,
        Bottom = 2,
        Left = 4,
        Right = 8
    }
}
"""

QUICKSHELL_ADJUSTMENT_STUB = """import QtQuick
QtObject {
    enum Mode {
        None = 0,
        SlideX = 1,
        SlideY = 2,
        Slide = 3,
        FlipX = 4,
        FlipY = 8,
        Flip = 12
    }
}
"""

QUICKSHELL_QSWINDOW_STUB = """pragma Singleton
import QtQuick
QtObject {
    property var window: null
}
"""

QUICKSHELL_REGION_STUB = """import QtQuick
QtObject {
    property var item: null
}
"""

QUICKSHELL_ANCHOR_STUB = """import QtQuick
QtObject {
    property var window: null
    property var item: null
    property int edges: 0
    property int gravity: 0
    property int adjustment: 0
    function updateAnchor() {}
}
"""

QUICKSHELL_POPUP_STUB = """import QtQuick
QtObject {
    default property list<QtObject> data
    property bool visible: false
    property color color: "transparent"
    property real implicitWidth: 0
    property real implicitHeight: 0
    property var mask: null
    property PopupAnchor anchor: PopupAnchor {}
}
"""

PROBE_QML = r"""import QtQuick
import QtQuick.Window
import qs.commons
import qs.ui
import "imports/qs/ui/TooltipCoordinator.js" as TooltipCoordinator

Window {
    id: win
    width: 480
    height: 320
    visible: true

    Item {
        id: anchorA
        width: 40
        height: 40
        property bool hovered: false
        property bool pressed: false

        PopupToolTip {
            id: tipA
            text: "Refresh"
            delay: 40
        }
    }

    Item {
        id: anchorB
        x: 60
        width: 40
        height: 40
        property bool hovered: false
        property bool pressed: false

        PopupToolTip {
            id: tipB
            text: "Delete"
            delay: 40
        }
    }

    Item {
        id: anchorDefault
        x: 120
        width: 40
        height: 40
        property bool hovered: false
        property bool pressed: false

        PopupToolTip {
            id: tipDefault
            text: "Settings"
        }
    }

    Item {
        id: barTop
        readonly property string popupEdge: "top"
        Item {
            id: anchorBarTop
            PopupToolTip { id: tipBarTop; text: "Bar top" }
        }
    }

    Item {
        id: barBottom
        readonly property string popupEdge: "bottom"
        Item {
            id: anchorBarBottom
            PopupToolTip { id: tipBarBottom; text: "Bar bottom" }
        }
    }

    Item {
        id: barLeft
        readonly property string popupEdge: "left"
        Item {
            id: anchorBarLeft
            PopupToolTip { id: tipBarLeft; text: "Bar left" }
        }
    }

    Item {
        id: barRight
        readonly property string popupEdge: "right"
        Item {
            id: anchorBarRight
            PopupToolTip { id: tipBarRight; text: "Bar right" }
        }
    }

    property var report: ({})
    property int phase: 0

    function findCard(item) {
        if (!item)
            return null;
        if (item.radius !== undefined && item.color !== undefined && item.scale !== undefined)
            return item;
        const kids = item.children || [];
        for (let i = 0; i < kids.length; i += 1) {
            const hit = findCard(kids[i]);
            if (hit)
                return hit;
        }
        return null;
    }

    Timer {
        id: driver
        interval: 25
        repeat: false
        running: true
        onTriggered: {
            if (win.phase === 0) {
                TooltipCoordinator.reset();
                win.report.coordDefault = TooltipCoordinator.effectiveDelay(-1);
                let closedByPreempt = false;
                const t1 = TooltipCoordinator.allocateToken();
                const t2 = TooltipCoordinator.allocateToken();
                TooltipCoordinator.claim(t1, () => { closedByPreempt = true; });
                win.report.coordActive = TooltipCoordinator.currentActiveToken() === t1;
                win.report.coordWhileActive = TooltipCoordinator.effectiveDelay(-1);
                TooltipCoordinator.claim(t2, null);
                win.report.coordPreemptCallback = closedByPreempt;
                win.report.coordPreempted = TooltipCoordinator.currentActiveToken() === t2;
                TooltipCoordinator.release(t2, true);
                win.report.coordReleased = TooltipCoordinator.currentActiveToken() === 0;
                win.report.coordWarm = TooltipCoordinator.effectiveDelay(-1);
                TooltipCoordinator.reset();

                win.report.idleChildren = tipDefault.children.length;
                win.report.idleLoaders = tipDefault.data.filter(o => o && o.active !== undefined && o.sourceComponent !== undefined).length;
                win.report.idleTimers = tipDefault.data.filter(o => o && o.interval !== undefined && o.repeat !== undefined).length;

                win.report.edges = {
                    def: tipDefault.resolvedAnchorEdges(),
                    top: tipBarTop.resolvedAnchorEdges(),
                    bottom: tipBarBottom.resolvedAnchorEdges(),
                    left: tipBarLeft.resolvedAnchorEdges(),
                    right: tipBarRight.resolvedAnchorEdges()
                };

                // Hover anchorA -> must NOT open immediately at 0ms.
                anchorA.hovered = true;
                win.report.openAt0ms = tipA.internalVisibleCondition;

                win.phase = 1;
                driver.interval = 90;
                driver.restart();
            } else if (win.phase === 1) {
                win.report.openAfterDelayA = tipA.internalVisibleCondition;
                win.report.fallbackA = tipA.usingFallback;
                win.report.tokenSetAfterA = TooltipCoordinator.currentActiveToken() > 0;

                // Inspect card styling inside dynamically created fallback ToolTip.
                const foundCard = win.findCard(tipA.popupContentItem);
                if (foundCard) {
                    win.report.cardRadius = foundCard.radius;
                    win.report.cardHeight = foundCard.height;
                    win.report.cardAlpha = foundCard.color.a;
                    win.report.cardColorMatches = Qt.colorEqual(foundCard.color, M3Tokens.color.m3inverseSurface);
                    win.report.cardNoClip = foundCard.clip === false;
                } else {
                    win.report.cardRadius = -1;
                }

                // Trigger anchorB while tipA is open -> tipB must preempt tipA.
                anchorB.hovered = true;
                win.phase = 2;
                driver.interval = 90;
                driver.restart();
            } else if (win.phase === 2) {
                win.report.openAWhenBActive = tipA.internalVisibleCondition;
                win.report.openBActive = tipB.internalVisibleCondition;
                win.report.tokenActiveForB = TooltipCoordinator.currentActiveToken() > 0;

                // Pressing anchorB must immediately release token & dismiss tooltip.
                anchorB.pressed = true;
                win.report.tokenAfterPress = TooltipCoordinator.currentActiveToken();

                console.log("PROBE_JSON:" + JSON.stringify(win.report));
                Qt.quit();
            }
        }
    }
}
"""


def _build_sandbox(tmp: Path) -> Path:
    imports = tmp / "imports"
    commons = imports / "qs" / "commons"
    ui = imports / "qs" / "ui"
    m3 = ui / "m3"
    qs_stub = imports / "Quickshell"
    for d in (commons, ui, m3, qs_stub):
        d.mkdir(parents=True, exist_ok=True)

    (imports / "qs" / "qmldir").write_text("module qs\n", encoding="utf-8")

    # commons
    commons_lines = ["module qs.commons"]
    for name in COMMONS_FILES:
        (commons / name).symlink_to(SHELL / "commons" / name)
        commons_lines.append(f"singleton {Path(name).stem} 1.0 {name}")
    (commons / "qmldir").write_text("\n".join(commons_lines) + "\n", encoding="utf-8")

    # qs.ui.m3
    m3_lines = ["module qs.ui.m3"]
    for name in M3_FILES:
        (m3 / name).symlink_to(SHELL / "ui" / "m3" / name)
        m3_lines.append(f"{Path(name).stem} 1.0 {name}")
    (m3 / "qmldir").write_text("\n".join(m3_lines) + "\n", encoding="utf-8")

    # qs.ui (real PopupToolTip + real TooltipCoordinator.js)
    (ui / "PopupToolTip.qml").symlink_to(SHELL / "ui" / "containers" / "PopupToolTip.qml")
    (ui / "TooltipCoordinator.js").symlink_to(SHELL / "ui" / "containers" / "TooltipCoordinator.js")
    (ui / "qmldir").write_text(
        "module qs.ui\n"
        "PopupToolTip 1.0 PopupToolTip.qml\n",
        encoding="utf-8",
    )

    # Minimal Quickshell stub module so PopupToolTip imports resolve cleanly.
    (qs_stub / "Singleton.qml").write_text("import QtQuick\nQtObject {}\n", encoding="utf-8")
    (qs_stub / "Quickshell.qml").write_text(QUICKSHELL_STUB, encoding="utf-8")
    (qs_stub / "Edges.qml").write_text(QUICKSHELL_EDGES_STUB, encoding="utf-8")
    (qs_stub / "PopupAdjustment.qml").write_text(QUICKSHELL_ADJUSTMENT_STUB, encoding="utf-8")
    (qs_stub / "QsWindow.qml").write_text(QUICKSHELL_QSWINDOW_STUB, encoding="utf-8")
    (qs_stub / "Region.qml").write_text(QUICKSHELL_REGION_STUB, encoding="utf-8")
    (qs_stub / "PopupAnchor.qml").write_text(QUICKSHELL_ANCHOR_STUB, encoding="utf-8")
    (qs_stub / "PopupWindow.qml").write_text(QUICKSHELL_POPUP_STUB, encoding="utf-8")
    (qs_stub / "qmldir").write_text(
        "module Quickshell\n"
        "Singleton 1.0 Singleton.qml\n"
        "singleton Quickshell 1.0 Quickshell.qml\n"
        "Edges 1.0 Edges.qml\n"
        "PopupAdjustment 1.0 PopupAdjustment.qml\n"
        "singleton QsWindow 1.0 QsWindow.qml\n"
        "Region 1.0 Region.qml\n"
        "PopupAnchor 1.0 PopupAnchor.qml\n"
        "PopupWindow 1.0 PopupWindow.qml\n",
        encoding="utf-8",
    )

    probe = tmp / "probe.qml"
    probe.write_text(PROBE_QML, encoding="utf-8")
    return probe


@unittest.skipUnless(QML_RUNNER.is_file(), "Qt6 qml runner not installed")
class TestM3PlainTooltip(unittest.TestCase):
    def test_coordinator_delay_preemption_and_geometry(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            probe = _build_sandbox(tmp)
            env = dict(os.environ)
            env["QT_QPA_PLATFORM"] = "offscreen"
            env["QT_QUICK_CONTROLS_STYLE"] = "Basic"
            env["QML2_IMPORT_PATH"] = str(tmp / "imports")
            env["QML_IMPORT_PATH"] = str(tmp / "imports")
            proc = subprocess.run(
                [str(QML_RUNNER), "-I", str(tmp / "imports"), str(probe)],
                env=env,
                capture_output=True,
                text=True,
                timeout=15,
                check=False,
            )
            self.assertEqual(proc.returncode, 0, f"stdout:\n{proc.stdout}\nstderr:\n{proc.stderr}")
            combined = proc.stdout + "\n" + proc.stderr
            line = next((ln for ln in combined.splitlines() if "PROBE_JSON:" in ln), None)
            self.assertIsNotNone(line, f"missing PROBE_JSON in output:\n{combined}")
            data = json.loads(line.split("PROBE_JSON:", 1)[1].strip())

            # Coordinator timing & O(1) preemption callback
            self.assertEqual(data["coordDefault"], 500)
            self.assertTrue(data["coordActive"])
            self.assertEqual(data["coordWhileActive"], 120)
            self.assertTrue(data["coordPreemptCallback"])
            self.assertTrue(data["coordPreempted"])
            self.assertTrue(data["coordReleased"])
            self.assertEqual(data["coordWarm"], 120)

            # Idle zero-resident-child guarantees
            self.assertEqual(data["idleChildren"], 0)
            self.assertEqual(data["idleLoaders"], 0)
            self.assertEqual(data["idleTimers"], 0)

            # Smart contextual anchor edges (default = Top / above element)
            self.assertEqual(
                data["edges"],
                {"def": 1, "top": 2, "bottom": 1, "left": 8, "right": 4},
            )

            # Delayed open + single-active preemption + press dismissal
            self.assertFalse(data["openAt0ms"])
            self.assertTrue(data["openAfterDelayA"])
            self.assertTrue(data["fallbackA"])
            self.assertTrue(data["tokenSetAfterA"])
            self.assertFalse(data["openAWhenBActive"])
            self.assertTrue(data["openBActive"])
            self.assertTrue(data["tokenActiveForB"])
            self.assertEqual(data["tokenAfterPress"], 0)

            # Exact M3 PlainTooltip geometry & material
            self.assertEqual(data["cardRadius"], 4)
            self.assertGreaterEqual(data["cardHeight"], 24)
            self.assertAlmostEqual(data["cardAlpha"], 1.0, places=3)
            self.assertTrue(data["cardColorMatches"])
            self.assertTrue(data["cardNoClip"])


if __name__ == "__main__":
    unittest.main()
