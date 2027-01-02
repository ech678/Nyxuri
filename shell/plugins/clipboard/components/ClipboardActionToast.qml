pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.services
import qs.services.input
import qs.ui
import qs.ui.m3 as M3

Rectangle {
    id: root

    property string actionError: ""

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: M3Tokens.padding.large + (ClipboardService.lastUndoToken !== "" ? M3Tokens.dp(44) : 0)
    visible: root.actionError !== ""
    implicitWidth: actionErrorRow.implicitWidth + M3Tokens.padding.large
    implicitHeight: M3Tokens.dp(34)
    radius: M3Tokens.shape.full
    color: M3Tokens.color.m3errorContainer
    z: 26

    Row {
        id: actionErrorRow
        anchors.centerIn: parent
        spacing: M3Tokens.spacing.small

        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            text: "error"
            iconSize: M3Tokens.size.iconS
            color: M3Tokens.color.m3onErrorContainer
        }

        M3.Label {
            anchors.verticalCenter: parent.verticalCenter
            text: root.actionError
            textFormat: Text.PlainText
            role: "labelMedium"
            color: M3Tokens.color.m3onErrorContainer
        }
    }
}
