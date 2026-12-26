// Forked from pctrade/end4-pC modules/common/widgets/ClippedOutlineCircularProgress.qml
// at b881970bfc25ff92b0f72b751c810a178c5fc677 (GPL-3.0-or-later).
// Nyxuri adaptation: shell commons/ui import paths.
import qs.commons
import qs.ui
import QtQuick
import QtQuick.Shapes
import qs.ui.m3 as M3

Item {
    id: root
    property int implicitSize: 18
    property int lineWidth: 2
    property real value: 0
    property color colPrimary: Appearance?.colors.colOnSecondaryContainer ?? "#8EB840"
    property color colSecondary: ColorUtils.transparentize(colPrimary, 0.5) ?? "#888888"
    property real gapAngle: 360 / 18
    property bool enableAnimation: true
    property int animationDuration: 800
    property var easingType: Easing.OutCubic

    default property Item textMask: Item {}

    implicitWidth: implicitSize
    implicitHeight: implicitSize

    property real degree: value * 360
    property real centerX: root.width / 2
    property real centerY: root.height / 2
    property real arcRadius: root.implicitSize / 2 - root.lineWidth / 2
    property real startAngle: -90

    Behavior on degree {
        enabled: root.enableAnimation
        M3.SpatialAnim {
            speed: M3Motion.fast
            schemeOverride: "standard"
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.colPrimary
            strokeWidth: root.lineWidth
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.centerX
                centerY: root.centerY
                radiusX: root.arcRadius
                radiusY: root.arcRadius
                startAngle: root.startAngle + root.gapAngle
                sweepAngle: root.degree - root.gapAngle * 2
            }
        }

        ShapePath {
            strokeColor: root.colSecondary
            strokeWidth: root.lineWidth
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.centerX
                centerY: root.centerY
                radiusX: root.arcRadius
                radiusY: root.arcRadius
                startAngle: root.startAngle + root.degree + root.gapAngle
                sweepAngle: 360 - root.degree - root.gapAngle * 2
            }
        }
    }

    Item {
        anchors.fill: parent
        children: [root.textMask]
    }
}
