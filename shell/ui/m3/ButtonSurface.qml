pragma ComponentBehavior: Bound
// Modeled on references/QmlMaterial/qml/button/ButtonSurface.qml (MIT).
import QtQuick
import qs.commons

// Shared morphing interactive surface shell for M3 buttons, icon buttons,
// and chips. Bundles MorphSurface + Elevation + StateLayer + dual-stroke
// FocusIndicator so individual controls stay thin and declarative.
MorphSurface {
    id: root

    property bool hovered: false
    property bool focused: false
    property bool pressed: false
    property bool selected: false
    property bool selectedEnabled: false
    property color stateLayerColor: M3Tokens.color.m3onSurface
    property bool rippleEnabled: true
    property bool showFocusRing: true

    function startRipple(x, y) {
        stateLayer.startRipple(x, y);
    }

    function finishRipple() {
        stateLayer.finishRipple();
    }

    function clearRipple() {
        stateLayer.clearRipple();
    }

    animateRadius: true
    radiusAnimSpeed: M3Motion.fast

    StateLayer {
        id: stateLayer

        anchors.fill: parent
        enabled: root.enabled
        color: root.stateLayerColor
        hovered: root.hovered
        focused: root.focused
        pressed: root.pressed
        selected: root.selected
        selectedEnabled: root.selectedEnabled
        rippleEnabled: root.rippleEnabled
        showFocusRing: root.showFocusRing
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
    }
}
