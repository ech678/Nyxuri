import QtQuick
import qs.commons
import qs.services
import qs.ui

Rectangle {
    id: root

    property string actionError: ""

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: NexusStyle.padding.large + (ClipboardService.lastUndoToken !== "" ? 44 : 0)
    visible: root.actionError !== ""
    implicitWidth: actionErrorRow.implicitWidth + NexusStyle.padding.large
    implicitHeight: 34
    radius: NexusStyle.rounding.full
    color: Appearance.colors.colErrorContainer
    z: 26

    Row {
        id: actionErrorRow
        anchors.centerIn: parent
        spacing: NexusStyle.spacing.small

        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            text: "error"
            iconSize: NexusStyle.icon.small
            color: Appearance.colors.colOnErrorContainer
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.actionError
            textFormat: Text.PlainText
            font.family: Fonts.ui
            font.pixelSize: NexusStyle.font.labelMedium
            font.weight: NexusStyle.font.labelMediumWeight
            color: Appearance.colors.colOnErrorContainer
        }
    }
}
