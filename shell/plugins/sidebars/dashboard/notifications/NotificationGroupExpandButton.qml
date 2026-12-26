import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3

M3.Surface {
    id: root

    required property int count
    required property bool expanded
    property real fontSize: 12

    signal clicked
    property var altAction: null

    implicitHeight: Math.max(M3Tokens.dp(24), M3Tokens.dp(fontSize + 10))
    implicitWidth: Math.max(contentRow.implicitWidth + M3Tokens.padding.small * 2, M3Tokens.dp(32))
    radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
    animateRadius: false
    surfaceColor: M3Tokens.color.m3surfaceContainerHighest

    M3.StateLayer {
        id: stateLayer
        anchors.fill: parent
        radius: root.radius
        hovered: pointer.containsMouse
        pressed: pointer.pressed
        color: M3Tokens.color.m3onSurface
    }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        spacing: M3Tokens.dp(2)

        M3.Label {
            visible: root.count > 1
            role: "labelSmall"
            emphasized: true
            fontKind: "numeric"
            text: root.count > 20 ? "20+" : String(root.count)
            color: M3Tokens.color.m3onSurface
            maximumLineCount: 1
        }

        MaterialSymbol {
            text: "keyboard_arrow_down"
            iconSize: M3Tokens.dp(18)
            rotation: root.expanded ? 180 : 0
            color: M3Tokens.color.m3onSurface

            Behavior on rotation {
                enabled: M3Motion.activeFor(root)
                M3.SpatialAnim {
                    speed: M3Motion.normal
                }
            }
        }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => stateLayer.startRipple(mouse.x, mouse.y)
        onReleased: stateLayer.finishRipple()
        onCanceled: stateLayer.clearRipple()
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton && typeof root.altAction === "function")
                root.altAction();
            else
                root.clicked();
        }
    }
}
