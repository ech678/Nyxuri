import QtQuick
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.legacy

// Floating bottom-center Undo Snackbar (zero footer chrome when idle)
Rectangle {
    id: root

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: NexusStyle.padding.large
    visible: ClipboardService.lastUndoToken !== ""
    implicitWidth: undoRow.implicitWidth + NexusStyle.padding.large
    implicitHeight: 34
    radius: NexusStyle.rounding.full
    color: Appearance.m3colors.m3inverseSurface
    z: 25

    StateLayer {
        anchors.fill: parent
        layerRadius: parent.radius
        hovered: undoMouse.containsMouse
        pressed: undoMouse.pressed
        color: Appearance.m3colors.m3inverseOnSurface
    }

    MouseArea {
        id: undoMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: ClipboardService.undoDelete()
    }

    Row {
        id: undoRow
        anchors.centerIn: parent
        spacing: NexusStyle.spacing.small

        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            text: "undo"
            iconSize: NexusStyle.icon.small
            color: Appearance.m3colors.m3inversePrimary
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: I18n.tr("Deleted · Undo (Ctrl+Z)")
            textFormat: Text.PlainText
            font.family: Fonts.ui
            font.pixelSize: NexusStyle.font.labelMedium
            font.weight: NexusStyle.font.labelMediumWeight
            color: Appearance.m3colors.m3inverseOnSurface
        }
    }
}
