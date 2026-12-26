import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

Item {
    id: root

    property int minute: 0
    property string style: "medium"
    property color color: Appearance.colors.colTertiary
    readonly property real handLength: 95
    readonly property real handWidth: root.style === "bold" ? 20 : root.style === "medium" ? 12 : 5

    anchors.fill: parent
    rotation: -90 + 6 * root.minute

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: parent.width / 2 - root.handWidth / 2 - 15 * (root.style === "classic")
        width: root.handLength
        height: root.handWidth
        radius: root.style === "classic" ? 2 : root.handWidth / 2
        color: root.color

        Behavior on height {
            M3.SpatialAnim {
                speed: M3Motion.fast
            }
        }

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
