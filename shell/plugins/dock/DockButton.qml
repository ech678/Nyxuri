pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui.m3 as M3

Item {
    id: root

    property bool vertical: false
    property string dockPosition: "bottom"
    property bool customInteraction: false
    property bool customHovered: false
    property bool pointerPressActive: false
    property bool down: false
    property real buttonRadius: M3Tokens.shape.medium
    property color colBackground: "transparent"
    property color colBackgroundHover: M3Tokens.color.m3onSurface
    property color colRipple: M3Tokens.color.m3onSurface
    property Component contentItem: null

    readonly property bool pointerHovered: internalMouse.containsMouse
    readonly property bool buttonHovered: root.customInteraction ? root.customHovered : root.pointerHovered
    readonly property alias background: bgSurface

    signal clicked()

    function beginRipple(x, y) {
        stateLayer.startRipple(x, y);
    }

    function finishRipple() {
        stateLayer.finishRipple();
    }

    function clearRipple() {
        stateLayer.clearRipple();
    }

    Layout.fillHeight: !root.vertical
    Layout.fillWidth: root.vertical

    implicitWidth: M3Tokens.dp(50)
    implicitHeight: M3Tokens.dp(50)

    M3.Surface {
        id: bgSurface

        anchors.fill: parent
        implicitWidth: M3Tokens.dp(50)
        implicitHeight: M3Tokens.dp(50)
        radius: root.buttonRadius
        surfaceColor: root.colBackground

        M3.StateLayer {
            id: stateLayer

            anchors.fill: parent
            enabled: root.enabled
            radius: bgSurface.radius
            hovered: root.buttonHovered
            pressed: root.down || internalMouse.pressed
            hoverColor: root.colBackgroundHover
            pressedColor: root.colRipple
            color: root.colBackgroundHover
        }
    }

    Loader {
        id: contentLoader

        anchors.fill: parent
        sourceComponent: root.contentItem
    }

    MouseArea {
        id: internalMouse

        anchors.fill: parent
        enabled: root.enabled && !root.customInteraction
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => {
            root.pointerPressActive = true;
            root.down = true;
            stateLayer.startRipple(mouse.x, mouse.y);
        }
        onReleased: {
            root.down = false;
            root.pointerPressActive = false;
            stateLayer.finishRipple();
        }
        onCanceled: {
            root.down = false;
            root.pointerPressActive = false;
            stateLayer.clearRipple();
        }
        onClicked: root.clicked()
    }
}
