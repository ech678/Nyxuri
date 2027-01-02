pragma ComponentBehavior: Bound

import QtQuick
import qs.commons

// Zero-FBO analytical SDF outer drop shadow for translucent overlays.
// Strictly hollow inside the caster rounded rect (d <= 0 => alpha = 0) so
// translucent panels never stack dark shadow mud behind backdrop blur.
Item {
    id: root

    property int level: 0
    property real radius: 0
    property real blur: -1
    property vector2d offset: Qt.vector2d(0, 0)
    property real spread: 0
    property color color: M3Tokens.color.m3shadow
    property real shadowOpacity: -1

    readonly property var _spec: M3Tokens.shadowSpec(root.level)
    readonly property bool _useSpec: root.blur < 0
    readonly property real _blur: root._useSpec ? M3Tokens.dp(root._spec.blur) : Math.max(0, root.blur)
    readonly property vector2d _offset: root._useSpec ? Qt.vector2d(0, M3Tokens.dp(root._spec.offsetY)) : root.offset
    readonly property real _spread: root._useSpec ? root._spec.spread : root.spread
    readonly property real _alpha: root.shadowOpacity >= 0
        ? Math.max(0, Math.min(1, root.shadowOpacity))
        : (root._useSpec ? root._spec.opacity : root.color.a)
    readonly property color _color: Qt.rgba(root.color.r, root.color.g, root.color.b, root._alpha)
    readonly property real _pad: Math.ceil(root._blur + Math.max(0, root._spread) + Math.max(Math.abs(root._offset.x), Math.abs(root._offset.y))) + 2

    enabled: false

    ShaderEffect {
        x: -root._pad
        y: -root._pad
        width: root.width + root._pad * 2
        height: root.height + root._pad * 2
        visible: root.visible && root.width > 0 && root.height > 0 && root._blur > 0 && root._color.a > 0.001

        readonly property color shadowColor: root._color
        readonly property vector2d quadSize: Qt.vector2d(Math.max(1, width), Math.max(1, height))
        readonly property vector2d casterHalfSize: Qt.vector2d(Math.max(0, root.width * 0.5), Math.max(0, root.height * 0.5))
        readonly property vector2d shadowOffset: root._offset
        readonly property real casterRadius: Math.max(0, Math.min(root.radius, Math.min(root.width, root.height) / 2))
        readonly property real shadowBlur: root._blur
        readonly property real shadowSpread: root._spread

        fragmentShader: Qt.resolvedUrl("shaders/qsb/outer_shadow.frag.qsb")
    }
}
