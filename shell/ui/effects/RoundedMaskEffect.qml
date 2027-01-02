pragma ComponentBehavior: Bound

import QtQuick

// Single-pass pure Qt6 SDF rounded-corner mask effect.
// Replaces Qt5Compat OpacityMask + offscreen maskSource Rectangle (cuts 2 FBOs -> 1 FBO).
ShaderEffect {
    id: root

    property var source
    property real radius: 0
    property real topLeftRadius: root.radius
    property real topRightRadius: root.radius
    property real bottomRightRadius: root.radius
    property real bottomLeftRadius: root.radius
    property bool invertMask: false

    // Shader uniform names (std140 binding 0)
    readonly property vector2d itemSize: Qt.vector2d(Math.max(1, root.width), Math.max(1, root.height))
    readonly property vector4d radii: Qt.vector4d(
        Math.max(0, root.bottomRightRadius),
        Math.max(0, root.topRightRadius),
        Math.max(0, root.bottomLeftRadius),
        Math.max(0, root.topLeftRadius)
    )
    readonly property real invert: root.invertMask ? 1.0 : 0.0

    fragmentShader: Qt.resolvedUrl("shaders/qsb/rounded_mask.frag.qsb")
}
