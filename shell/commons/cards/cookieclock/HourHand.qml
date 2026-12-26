import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

Item {
    id: root

    property int hour: 0
    property int minute: 0
    property string style: "fill"
    property color color: Appearance.colors.colPrimary
    readonly property real handLength: 72
    readonly property real handWidth: 20
    readonly property real fillAlpha: root.style === "hollow" ? 0 : 1

    anchors.fill: parent
    rotation: -90 + 30 * (root.hour + root.minute / 60)

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: (parent.width - root.handWidth) / 2 - 15 * (root.style === "classic")
        width: root.handLength
        height: root.style === "classic" ? 8 : root.handWidth
        radius: root.style === "classic" ? 2 : root.handWidth / 2
        color: Qt.rgba(root.color.r, root.color.g, root.color.b, root.fillAlpha)
        border.color: root.color
        border.width: 4

        Behavior on x {
            M3.SpatialAnim {
                speed: M3Motion.fast
            }
        }
    }

    Behavior on rotation {
        RotationAnimation {
            direction: RotationAnimation.Clockwise
            duration: M3Motion.spatialSpec(M3Motion.normal).duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: M3Motion.spatialSpec(M3Motion.normal).bezierCurve
        }
    }
}
