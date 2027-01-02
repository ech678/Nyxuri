pragma ComponentBehavior: Bound

import QtQuick

// Single-pass pure Qt6 SDF rounded-rect cutout effect for framed bar overlays.
// Replaces frameFill + cutoutMask + inverted OpacityMask (cuts 2 full-screen FBOs -> 0 FBOs).
ShaderEffect {
    id: root

    property color frameColor: "transparent"
    property real holeX: 0
    property real holeY: 0
    property real holeW: 0
    property real holeH: 0
    property real holeRadius: 0

    // Shader uniform names (std140 binding 0)
    readonly property vector2d itemSize: Qt.vector2d(Math.max(1, root.width), Math.max(1, root.height))
    readonly property vector2d holeCenter: Qt.vector2d(root.holeX + root.holeW * 0.5, root.holeY + root.holeH * 0.5)
    readonly property vector2d holeHalfSize: Qt.vector2d(Math.max(0, root.holeW * 0.5), Math.max(0, root.holeH * 0.5))

    fragmentShader: Qt.resolvedUrl("shaders/qsb/frame_cutout.frag.qsb")
}
