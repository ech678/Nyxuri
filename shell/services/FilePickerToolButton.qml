pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

Item {
    id: root

    property string iconName: ""
    property string tooltipText: ""
    property bool active: false
    readonly property bool pointerHovered: btnMouse.containsMouse

    signal clicked()

    implicitWidth: M3Tokens.dp(40)
    implicitHeight: M3Tokens.dp(40)

    Rectangle {
        anchors.fill: parent
        radius: Math.min(width, height) / 2
        color: root.active ? M3Tokens.color.m3secondaryContainer : "transparent"

        M3.StateLayer {
            id: stateLayer
            anchors.fill: parent
            enabled: root.enabled
            radius: Math.min(width, height) / 2
            hovered: btnMouse.containsMouse
            pressed: btnMouse.pressed
            color: root.active ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
        }

        MaterialSymbol {
            anchors.centerIn: parent
            text: root.iconName
            iconSize: M3Tokens.size.iconS
            fill: root.active ? 1 : 0
            color: root.active ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
            opacity: root.enabled ? 1 : M3Tokens.stateOpacity.disabledContent
        }
    }

    MouseArea {
        id: btnMouse
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPressed: mouse => stateLayer.startRipple(mouse.x, mouse.y)
        onReleased: stateLayer.finishRipple()
        onCanceled: stateLayer.clearRipple()
        onClicked: root.clicked()
    }

    PopupToolTip {
        extraVisibleCondition: root.pointerHovered && root.tooltipText !== ""
        text: root.tooltipText
    }
}
