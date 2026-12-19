import QtQuick
import QtQuick.Shapes
import qs.commons

// Material 3 Expressive canonical interactive state layer + rounded-clipped
// radial ripple (combines Nyxuri's 5-state priority press > drag > hover >
// focus > selected with Caelestia's Shape/CurveRenderer radial ripple).
// Uses pure M3Tokens state opacities and M3EffectsAnim transitions; never
// overrides opacity with pre-mixed hover colors.
Item {
    id: root

    property bool hovered: false
    property bool focused: false
    property bool pressed: false
    property bool dragged: false
    property bool selected: false
    property bool selectedEnabled: false
    property bool rippleEnabled: true
    property bool showFocusRing: true

    property color color: M3Tokens.color.m3onSurface
    property color hoverColor: root.color
    property color focusColor: root.color
    property color pressedColor: root.color
    property color dragColor: root.color
    property color selectedColor: root.color

    property real hoverOpacity: M3Tokens.stateOpacity.hover
    property real focusOpacity: M3Tokens.stateOpacity.focus
    property real pressedOpacity: M3Tokens.stateOpacity.pressed
    property real dragOpacity: M3Tokens.stateOpacity.dragged
    property real selectedOpacity: M3Tokens.stateOpacity.selected

    // Corner inheritance: override explicitly or inherit from parent Rectangle.
    property real radius: root.parent && root.parent.radius !== undefined ? root.parent.radius : 0
    property real topLeftRadius: root.parent && root.parent.topLeftRadius !== undefined ? root.parent.topLeftRadius : root.radius
    property real topRightRadius: root.parent && root.parent.topRightRadius !== undefined ? root.parent.topRightRadius : root.radius
    property real bottomLeftRadius: root.parent && root.parent.bottomLeftRadius !== undefined ? root.parent.bottomLeftRadius : root.radius
    property real bottomRightRadius: root.parent && root.parent.bottomRightRadius !== undefined ? root.parent.bottomRightRadius : root.radius

    property real pressX: root.width / 2
    property real pressY: root.height / 2
    property real rippleRadius: 0
    property real rippleOpacity: 0
    property real _endRadiusAtPress: 0
    property bool _rippleHeld: false
    property bool _ready: false

    readonly property bool active: root.enabled && (root.pressed || root.dragged || root.hovered || root.focused || (root.selectedEnabled && root.selected))
    readonly property color activeColor: root.pressed ? root.pressedColor : root.dragged ? root.dragColor : root.hovered ? root.hoverColor : root.focused ? root.focusColor : (root.selectedEnabled && root.selected) ? root.selectedColor : root.color
    readonly property real activeOpacity: root.pressed ? root.pressedOpacity : root.dragged ? root.dragOpacity : root.hovered ? root.hoverOpacity : root.focused ? root.focusOpacity : root.selectedOpacity

    readonly property real endRadius: {
        const d1 = _distSq(0, 0);
        const d2 = _distSq(root.width, 0);
        const d3 = _distSq(0, root.height);
        const d4 = _distSq(root.width, root.height);
        return Math.sqrt(Math.max(d1, d2, d3, d4)) * 1.25;
    }

    function _distSq(x, y) {
        const dx = root.pressX - x;
        const dy = root.pressY - y;
        return dx * dx + dy * dy;
    }

    function _clampRadius(r) {
        return Math.max(0, Math.min(r, root.width / 2, root.height / 2));
    }

    function startRipple(x, y) {
        if (!root.rippleEnabled || !root.enabled)
            return;
        root.pressX = x;
        root.pressY = y;
        root._rippleHeld = true;
        rippleFadeAnim.stop();
        root.rippleRadius = 0;
        root.rippleOpacity = root.pressedOpacity;
        root._endRadiusAtPress = Math.max(1, root.endRadius);
        if (M3Motion.enabled) {
            rippleGrowAnim.restart();
        } else {
            root.rippleRadius = root._endRadiusAtPress;
        }
    }

    function finishRipple() {
        root._rippleHeld = false;
        if (!rippleGrowAnim.running && root.rippleOpacity > 0)
            rippleFadeAnim.restart();
    }

    function clearRipple() {
        root._rippleHeld = false;
        rippleGrowAnim.stop();
        rippleFadeAnim.stop();
        root.rippleRadius = 0;
        root.rippleOpacity = 0;
    }

    Component.onCompleted: Qt.callLater(() => { root._ready = true; })

    onRippleRadiusChanged: {
        if (!root._rippleHeld && root._endRadiusAtPress > 0 && root.rippleRadius >= root._endRadiusAtPress * 0.99 && !rippleFadeAnim.running)
            rippleFadeAnim.restart();
    }

    M3EffectsAnim {
        id: rippleGrowAnim
        alwaysRunToEnd: true
        target: root
        property: "rippleRadius"
        to: root._endRadiusAtPress
        speed: M3Motion.slow
    }

    M3EffectsAnim {
        id: rippleFadeAnim
        target: root
        property: "rippleOpacity"
        to: 0
        speed: M3Motion.slow
    }

    // Keyboard focus ring (M3 interaction.md §5/§10).
    Rectangle {
        id: focusRing
        z: 2
        visible: root.showFocusRing && root.enabled && root.focused
        anchors.fill: parent
        anchors.margins: -M3Tokens.dp(3)
        color: "transparent"
        border.width: M3Tokens.dp(2)
        border.color: M3Tokens.color.m3secondary
        topLeftRadius: Math.max(0, root.topLeftRadius + M3Tokens.dp(3))
        topRightRadius: Math.max(0, root.topRightRadius + M3Tokens.dp(3))
        bottomLeftRadius: Math.max(0, root.bottomLeftRadius + M3Tokens.dp(3))
        bottomRightRadius: Math.max(0, root.bottomRightRadius + M3Tokens.dp(3))
    }

    Rectangle {
        id: tintLayer
        anchors.fill: parent
        color: root.activeColor
        opacity: root.active ? root.activeOpacity : 0
        radius: root.radius
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius

        Behavior on opacity {
            enabled: root._ready && M3Motion.enabled
            M3EffectsAnim {
                speed: M3Motion.fast
            }
        }
    }

    Shape {
        id: rippleShape
        anchors.fill: parent
        visible: root.rippleEnabled && root.rippleOpacity > 0 && root.rippleRadius > 0
        opacity: root.rippleOpacity
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.pressedColor
            fillGradient: RadialGradient {
                centerX: root.pressX
                centerY: root.pressY
                centerRadius: Math.max(1, root.rippleRadius)
                focalX: root.pressX
                focalY: root.pressY

                GradientStop {
                    position: 0
                    color: Qt.alpha(root.pressedColor, 1)
                }
                GradientStop {
                    position: Math.max(0.01, Math.min(0.99, 1 - 0.2 * Math.max(1, root._endRadiusAtPress) / Math.max(1, root.rippleRadius)))
                    color: Qt.alpha(root.pressedColor, 1)
                }
                GradientStop {
                    position: 1
                    color: Qt.alpha(root.pressedColor, Math.max(0, Math.min(1, (root.rippleRadius / Math.max(1, root._endRadiusAtPress) - 0.9) / 0.1)))
                }
            }

            startX: root._clampRadius(root.topLeftRadius)
            startY: 0

            PathLine {
                x: root.width - root._clampRadius(root.topRightRadius)
                y: 0
            }
            PathArc {
                relativeX: root._clampRadius(root.topRightRadius)
                relativeY: root._clampRadius(root.topRightRadius)
                radiusX: root._clampRadius(root.topRightRadius)
                radiusY: root._clampRadius(root.topRightRadius)
            }
            PathLine {
                x: root.width
                y: root.height - root._clampRadius(root.bottomRightRadius)
            }
            PathArc {
                relativeX: -root._clampRadius(root.bottomRightRadius)
                relativeY: root._clampRadius(root.bottomRightRadius)
                radiusX: root._clampRadius(root.bottomRightRadius)
                radiusY: root._clampRadius(root.bottomRightRadius)
            }
            PathLine {
                x: root._clampRadius(root.bottomLeftRadius)
                y: root.height
            }
            PathArc {
                relativeX: -root._clampRadius(root.bottomLeftRadius)
                relativeY: -root._clampRadius(root.bottomLeftRadius)
                radiusX: root._clampRadius(root.bottomLeftRadius)
                radiusY: root._clampRadius(root.bottomLeftRadius)
            }
            PathLine {
                x: 0
                y: root._clampRadius(root.topLeftRadius)
            }
            PathArc {
                x: root._clampRadius(root.topLeftRadius)
                y: 0
                radiusX: root._clampRadius(root.topLeftRadius)
                radiusY: root._clampRadius(root.topLeftRadius)
            }
        }
    }
}
