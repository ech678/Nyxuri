// Fork & Trim: shell/plugins/bar/RoundCorner.qml (from end4-pC)
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Shapes
import qs.commons

Item {
    id: root

    enum CornerEnum {
        TopLeft,
        TopRight,
        BottomLeft,
        BottomRight
    }
    property var corner: EdgeSkirtCorner.CornerEnum.TopLeft
    property int implicitSize: NexusStyle.rounding.extraLarge
    property color color: Appearance.m3colors.m3surface

    implicitWidth: implicitSize
    implicitHeight: implicitSize

    readonly property bool isTopLeft: corner === EdgeSkirtCorner.CornerEnum.TopLeft
    readonly property bool isBottomLeft: corner === EdgeSkirtCorner.CornerEnum.BottomLeft
    readonly property bool isTopRight: corner === EdgeSkirtCorner.CornerEnum.TopRight
    readonly property bool isBottomRight: corner === EdgeSkirtCorner.CornerEnum.BottomRight

    Shape {
        id: shape
        anchors.fill: parent
        layer.enabled: true
        layer.smooth: true
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            id: shapePath
            strokeWidth: 0
            fillColor: root.color
            pathHints: ShapePath.PathSolid & ShapePath.PathNonIntersecting

            startX: switch (root.corner) {
            case EdgeSkirtCorner.CornerEnum.TopLeft:
            case EdgeSkirtCorner.CornerEnum.BottomLeft:
                return 0;
            case EdgeSkirtCorner.CornerEnum.TopRight:
            case EdgeSkirtCorner.CornerEnum.BottomRight:
                return root.implicitSize;
            }
            startY: switch (root.corner) {
            case EdgeSkirtCorner.CornerEnum.TopLeft:
            case EdgeSkirtCorner.CornerEnum.TopRight:
                return 0;
            case EdgeSkirtCorner.CornerEnum.BottomLeft:
            case EdgeSkirtCorner.CornerEnum.BottomRight:
                return root.implicitSize;
            }
            PathAngleArc {
                moveToStart: false
                centerX: root.implicitSize - shapePath.startX
                centerY: root.implicitSize - shapePath.startY
                radiusX: root.implicitSize
                radiusY: root.implicitSize
                startAngle: switch (root.corner) {
                case EdgeSkirtCorner.CornerEnum.TopLeft:
                    return 180;
                case EdgeSkirtCorner.CornerEnum.TopRight:
                    return -90;
                case EdgeSkirtCorner.CornerEnum.BottomLeft:
                    return 90;
                case EdgeSkirtCorner.CornerEnum.BottomRight:
                    return 0;
                }
                sweepAngle: 90
            }
            PathLine {
                x: shapePath.startX
                y: shapePath.startY
            }
        }
    }
}
