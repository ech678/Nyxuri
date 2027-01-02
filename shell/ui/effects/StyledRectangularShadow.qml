pragma ComponentBehavior: Bound

import QtQuick
import qs.commons

OuterShadowEffect {
    required property var target

    anchors.fill: target
    radius: target.radius
    blur: 9
    offset: Qt.vector2d(0.0, 1.0)
    spread: 1
    color: Qt.alpha(M3Tokens.color.m3shadow, 0.3)
}
