pragma ComponentBehavior: Bound
// Fork & Trim: references/QmlMaterial/qml/indicator/FocusIndicator.qml (MIT)
// Adapted to pure Qt6 Rectangle per-corner radii + M3Tokens/M3Motion (zero C++).
import QtQuick
import qs.commons

// Material 3 dual-stroke keyboard focus ring (3dp secondary outer +
// 1dp onSecondary inner contrast ring, 2dp outer offset). Supports inset mode
// for clipped viewports.
Item {
    id: root

    property bool active: false
    property bool inset: false
    property color outerColor: M3Tokens.color.m3secondary
    property color innerColor: M3Tokens.color.m3onSecondary

    property real radius: 0
    property real topLeftRadius: root.radius
    property real topRightRadius: root.radius
    property real bottomLeftRadius: root.radius
    property real bottomRightRadius: root.radius

    readonly property real _outer: M3Tokens.size.focusRingOuter
    readonly property real _inner: M3Tokens.size.focusRingInner
    readonly property real _offset: M3Tokens.size.focusRingOffset
    readonly property real _cornerAdj: root.inset ? -(root._offset + root._outer) : (root._offset + root._outer)

    enabled: false
    z: 10
    anchors.fill: parent
    anchors.margins: root.inset ? root._offset : -(root._offset + root._outer)

    opacity: root.active ? 1 : 0
    visible: opacity > 0

    Behavior on opacity {
        enabled: M3Motion.enabled
        EffectsAnim {
            speed: M3Motion.fast
        }
    }

    Loader {
        anchors.fill: parent
        active: root.visible
        sourceComponent: ringsComp
    }

    Component {
        id: ringsComp

        Item {
            anchors.fill: parent

            // High-contrast inner stroke (drawn first so outer stroke stays crisp).
            Rectangle {
                anchors.fill: parent
                anchors.margins: root._outer - root._inner
                color: "transparent"
                antialiasing: true
                border.width: root._inner
                border.color: root.innerColor
                topLeftRadius: Math.max(0, root.topLeftRadius + root._cornerAdj - (root._outer - root._inner))
                topRightRadius: Math.max(0, root.topRightRadius + root._cornerAdj - (root._outer - root._inner))
                bottomLeftRadius: Math.max(0, root.bottomLeftRadius + root._cornerAdj - (root._outer - root._inner))
                bottomRightRadius: Math.max(0, root.bottomRightRadius + root._cornerAdj - (root._outer - root._inner))
            }

            // Primary outer focus stroke.
            Rectangle {
                anchors.fill: parent
                color: "transparent"
                antialiasing: true
                border.width: root._outer
                border.color: root.outerColor
                topLeftRadius: Math.max(0, root.topLeftRadius + root._cornerAdj)
                topRightRadius: Math.max(0, root.topRightRadius + root._cornerAdj)
                bottomLeftRadius: Math.max(0, root.bottomLeftRadius + root._cornerAdj)
                bottomRightRadius: Math.max(0, root.bottomRightRadius + root._cornerAdj)
            }
        }
    }
}
