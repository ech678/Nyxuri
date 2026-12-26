import QtQuick
import Qt5Compat.GraphicalEffects
import qs.commons

// Material 3 Expressive canonical interactive state layer + lightweight
// GPU-batched expanding ripple. Pure Rectangle (zero Shape.CurveRenderer
// triangulation or shader compile stutter), exact M3 state opacities
// (8% hover / 10% focus / 10% press / 16% drag), fast 150ms ripple, and
// on-demand 2dp keyboard focus ring.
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

    readonly property bool _isCircle: root.width > 0 && root.height > 0
        && Math.abs(root.width - root.height) <= 2
        && root.topLeftRadius >= Math.min(root.width, root.height) / 2 - 1

    readonly property real endRadius: {
        if (root._isCircle)
            return Math.min(root.width, root.height) / 2;
        const d1 = _distSq(0, 0);
        const d2 = _distSq(root.width, 0);
        const d3 = _distSq(0, root.height);
        const d4 = _distSq(root.width, root.height);
        return Math.sqrt(Math.max(d1, d2, d3, d4));
    }

    function _distSq(x, y) {
        const dx = root.pressX - x;
        const dy = root.pressY - y;
        return dx * dx + dy * dy;
    }

    function startRipple(x, y) {
        if (!root.rippleEnabled || !root.enabled)
            return;
        root.pressX = root._isCircle ? root.width / 2 : x;
        root.pressY = root._isCircle ? root.height / 2 : y;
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

    Component.onCompleted: Qt.callLater(() => { if (root) root._ready = true; })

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
        speed: M3Motion.fast
    }

    M3EffectsAnim {
        id: rippleFadeAnim
        target: root
        property: "rippleOpacity"
        to: 0
        speed: M3Motion.fast
    }

    // Keyboard focus ring (M3 interaction.md §5/§10) — loaded only while focused.
    Loader {
        id: focusRingLoader
        z: 2
        anchors.fill: parent
        active: root.showFocusRing && root.enabled && root.focused
        sourceComponent: focusRingComp
    }

    Component {
        id: focusRingComp

        Rectangle {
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

    // Lightweight GPU-batched expanding ripple loaded strictly while active.
    Loader {
        id: rippleLoader
        anchors.fill: parent
        active: root.rippleEnabled && (root.rippleOpacity > 0 || root.rippleRadius > 0)
        sourceComponent: rippleShapeComp
    }

    Component {
        id: rippleShapeComp

        Item {
            anchors.fill: parent
            clip: true
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: root.width
                    height: root.height
                    color: "white"
                    antialiasing: true
                    topLeftRadius: root.topLeftRadius
                    topRightRadius: root.topRightRadius
                    bottomLeftRadius: root.bottomLeftRadius
                    bottomRightRadius: root.bottomRightRadius
                }
            }

            Rectangle {
                x: root.pressX - root.rippleRadius
                y: root.pressY - root.rippleRadius
                width: root.rippleRadius * 2
                height: root.rippleRadius * 2
                radius: root.rippleRadius
                color: root.pressedColor
                opacity: root.rippleOpacity
            }
        }
    }
}
