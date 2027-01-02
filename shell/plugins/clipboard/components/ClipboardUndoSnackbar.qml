pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.services
import qs.services.input
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

// Floating bottom-center Undo Snackbar (zero footer chrome when idle)
Rectangle {
    id: root

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: M3Tokens.padding.large
    visible: ClipboardService.lastUndoToken !== ""
    implicitWidth: undoRow.implicitWidth + M3Tokens.padding.large
    implicitHeight: M3Tokens.dp(34)
    radius: M3Tokens.shape.full
    color: M3Tokens.color.m3inverseSurface
    z: 25

    M3.StateLayer {
        id: undoStateLayer
        anchors.fill: parent
        radius: parent.radius
        showFocusRing: false
        hovered: undoMouse.containsMouse
        pressed: undoMouse.pressed
        color: M3Tokens.color.m3inverseOnSurface
    }

    MouseArea {
        id: undoMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => undoStateLayer.startRipple(mouse.x, mouse.y)
        onReleased: undoStateLayer.finishRipple()
        onCanceled: undoStateLayer.clearRipple()
        onClicked: ClipboardService.undoDelete()
    }

    Row {
        id: undoRow
        anchors.centerIn: parent
        spacing: M3Tokens.spacing.small

        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            text: "undo"
            iconSize: M3Tokens.size.iconS
            color: M3Tokens.color.m3inversePrimary
        }

        M3.Label {
            anchors.verticalCenter: parent.verticalCenter
            text: I18n.tr("Deleted · Undo (Ctrl+Z)")
            textFormat: Text.PlainText
            role: "labelMedium"
            color: M3Tokens.color.m3inverseOnSurface
        }
    }
}
