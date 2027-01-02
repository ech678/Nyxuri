pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import qs.commons

// Canonical M3 Elevation shadow primitive (Level 0–5).
// Uses Qt6 native GPU-accelerated RectangularShadow (zero FBO, cached).
// Level 0 instantiates nothing via on-demand Loader.
Item {
    id: root

    property int level: 0
    property real radius: 0
    property color shadowColor: M3Tokens.color.m3shadow

    readonly property var _spec: M3Tokens.shadowSpec(root.level)

    enabled: false

    Loader {
        anchors.fill: parent
        active: root.level > 0 && root.visible && root.width > 0 && root.height > 0
        sourceComponent: shadowComp
    }

    Component {
        id: shadowComp

        RectangularShadow {
            anchors.fill: parent
            radius: Math.max(0, Math.min(root.radius, Math.min(width, height) / 2))
            blur: M3Tokens.dp(root._spec.blur)
            offset: Qt.vector2d(0, M3Tokens.dp(root._spec.offsetY))
            spread: root._spec.spread
            color: Qt.alpha(root.shadowColor, root._spec.opacity)
            cached: true
        }
    }
}
