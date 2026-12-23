// Fork & Trim: noctalia-legacy-v4 Modules/MainScreen/Backgrounds/BarBackground.qml
// + Modules/MainScreen/BarExclusionZone.qml
// SPDX-License-Identifier: MIT
//
// Adapted for Nyxuri D4 multi-bar: instantiated lazily by Bar.qml ONLY when
// `axes.shellMode === "framed"`. Draws the frame with a rounded inner viewport
// cutout (`frameThickness` on non-bar edges and `barThickness` on the bar edge,
// `frameRadius` inner rounding) using `OpacityMask { invert: true }` (immune to
// Qt CurveRenderer diagonal triangulation artifacts), plus optional exclusion
// strips on the 3 non-bar edges so tiled windows do not clip under the frame.
//
// Single-surface contract (real-machine evidence, 2026-12-05): the frame is
// drawn INSIDE the bar's own PanelWindow — when framed, Bar.qml grows that
// window to the whole output and this Item fills it. A separate frame window
// (even when stacked below the bar) floats apart from the bar in the niri
// overview: the ring/band and the widget layer must live on ONE surface.
// Only the exclusion strips remain windows (reservations, zero visuals).

import QtQuick
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.services

Item {
    id: root

    objectName: "barFrameOverlayRoot"
    // Probe seam (scripts/dev/probe-bar.sh framed phase): the composed
    // ring/band visuals (frameFill + inverted OpacityMask) plus a geometry
    // report for the single surface check.
    readonly property alias frameVisualProbe: frameVisual
    readonly property var frameGeometryProbe: ({
            "w": Math.round(root.width),
            "h": Math.round(root.height),
            "visible": root.visible,
            "renderable": root.renderable
        })

    required property ShellScreen screen
    required property var axes
    required property real barThickness
    required property color frameColor
    required property real frameOpacity
    required property bool reserveEdges
    required property bool bleedInset
    required property bool hiddenForOverview

    readonly property string barPosition: root.axes?.position ?? "top"
    readonly property real frameThickness: root.axes?.frameThickness ?? 8
    readonly property real frameRadius: root.axes?.frameRadius ?? 12
    readonly property real borderWidth: root.axes?.borderEnabled ? Math.max(0, root.axes?.borderThickness ?? 1) : 0
    readonly property color borderColor: PersonalizationConfig.barSurfaceBorderColor(Appearance.colors.colLayer0Border, root.axes)

    // The host window is the output when framed; keep the screen as fallback
    // for the first layout pass.
    readonly property real screenW: root.width > 0 ? root.width : (root.screen?.width ?? 0)
    readonly property real screenH: root.height > 0 ? root.height : (root.screen?.height ?? 0)
    readonly property real holeX: root.barPosition === "left" ? root.barThickness : root.frameThickness
    readonly property real holeY: root.barPosition === "top" ? root.barThickness : root.frameThickness
    readonly property real holeW: Math.max(4, root.screenW - (root.barPosition === "left" || root.barPosition === "right" ? (root.barThickness + root.frameThickness) : (root.frameThickness * 2)))
    readonly property real holeH: Math.max(4, root.screenH - (root.barPosition === "top" || root.barPosition === "bottom" ? (root.barThickness + root.frameThickness) : (root.frameThickness * 2)))
    readonly property real effRadius: Math.min(root.frameRadius, root.holeW / 2, root.holeH / 2)
    readonly property bool renderable: root.screenW > 0 && root.screenH > 0 && root.holeW > 0 && root.holeH > 0

    visible: !root.hiddenForOverview && root.renderable

    Item {
        id: frameVisual
        anchors.fill: parent
        opacity: root.frameOpacity

        Rectangle {
            id: frameFill
            anchors.fill: parent
            color: root.frameColor
            visible: false
        }

        Item {
            id: cutoutMask
            anchors.fill: parent
            visible: false

            Rectangle {
                x: root.holeX
                y: root.holeY
                width: root.holeW
                height: root.holeH
                radius: root.effRadius
                color: "#ffffff"
                antialiasing: true
            }
        }

        OpacityMask {
            anchors.fill: parent
            source: frameFill
            maskSource: cutoutMask
            invert: true
        }

        Rectangle {
            visible: root.borderWidth > 0
            x: root.holeX - root.borderWidth
            y: root.holeY - root.borderWidth
            width: root.holeW + root.borderWidth * 2
            height: root.holeH + root.borderWidth * 2
            radius: root.effRadius + root.borderWidth
            color: "transparent"
            border.width: root.borderWidth
            border.color: root.borderColor
            antialiasing: true
        }
    }

    // Exclusion strips for the 3 non-bar frame edges. These stay separate
    // windows: they reserve zones only and draw nothing.
    Repeater {
        model: ["top", "bottom", "left", "right"].filter(edge => edge !== root.barPosition)

        PanelWindow {
            required property string modelData
            readonly property string edge: modelData
            readonly property bool verticalEdge: edge === "left" || edge === "right"
            readonly property real bleedPx: root.bleedInset ? (1.0 / Math.max(1, root.screen?.devicePixelRatio ?? 1)) : 0
            readonly property real zoneThickness: Math.max(0, root.frameThickness - bleedPx)

            screen: root.screen
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "nyxuri-shell-bar-frame-zone-" + edge
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            exclusiveZone: root.reserveEdges ? zoneThickness : 0
            implicitWidth: verticalEdge ? zoneThickness : 0
            implicitHeight: verticalEdge ? 0 : zoneThickness

            anchors {
                top: edge === "top" || verticalEdge
                bottom: edge === "bottom" || verticalEdge
                left: edge === "left" || !verticalEdge
                right: edge === "right" || !verticalEdge
            }
        }
    }
}
