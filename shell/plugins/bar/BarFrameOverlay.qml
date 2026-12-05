// Fork & Trim: noctalia-legacy-v4 Modules/MainScreen/Backgrounds/BarBackground.qml
// + Modules/MainScreen/BarExclusionZone.qml
// SPDX-License-Identifier: MIT
//
// Adapted for Nyxuri D4 multi-bar: instantiated lazily by Bar.qml ONLY when
// `axes.shellMode === "framed"`. Draws a full-screen frame with a rounded inner
// viewport cutout (`frameThickness` on non-bar edges and `barThickness` on the
// bar edge, `frameRadius` inner rounding) using a non-interactive PanelWindow
// (`mask: Region {}`) and `OpacityMask { invert: true }` (immune to Qt
// CurveRenderer diagonal triangulation artifacts), plus optional exclusion strips
// on the 3 non-bar edges so tiled windows do not clip under the frame.

import QtQuick
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.services

Item {
    id: root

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

    PanelWindow {
        id: frameWindow

        screen: root.screen
        visible: !root.hiddenForOverview
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "nyxuri-shell-bar-frame"
        WlrLayershell.layer: WlrLayer.Top
        mask: Region {}

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        readonly property real screenW: frameWindow.width > 0 ? frameWindow.width : (root.screen?.width ?? 0)
        readonly property real screenH: frameWindow.height > 0 ? frameWindow.height : (root.screen?.height ?? 0)
        readonly property real holeX: root.barPosition === "left" ? root.barThickness : root.frameThickness
        readonly property real holeY: root.barPosition === "top" ? root.barThickness : root.frameThickness
        readonly property real holeW: Math.max(4, screenW - (root.barPosition === "left" || root.barPosition === "right" ? (root.barThickness + root.frameThickness) : (root.frameThickness * 2)))
        readonly property real holeH: Math.max(4, screenH - (root.barPosition === "top" || root.barPosition === "bottom" ? (root.barThickness + root.frameThickness) : (root.frameThickness * 2)))
        readonly property real effRadius: Math.min(root.frameRadius, holeW / 2, holeH / 2)
        readonly property bool renderable: screenW > 0 && screenH > 0 && holeW > 0 && holeH > 0

        Item {
            anchors.fill: parent
            visible: frameWindow.renderable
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
                    x: frameWindow.holeX
                    y: frameWindow.holeY
                    width: frameWindow.holeW
                    height: frameWindow.holeH
                    radius: frameWindow.effRadius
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
                x: frameWindow.holeX - root.borderWidth
                y: frameWindow.holeY - root.borderWidth
                width: frameWindow.holeW + root.borderWidth * 2
                height: frameWindow.holeH + root.borderWidth * 2
                radius: frameWindow.effRadius + root.borderWidth
                color: "transparent"
                border.width: root.borderWidth
                border.color: root.borderColor
                antialiasing: true
            }
        }
    }

    // Exclusion strips for the 3 non-bar frame edges.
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
