import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui

// Read-only M3 Expressive property row: leading icon, label + optional
// supporting text, right-aligned value. Pure display — zero interaction.
ConnectedRect {
    id: root

    property alias label: titleLabel.text
    property string subtext: ""
    property alias value: valueLabel.text
    property string icon: ""
    property color iconColor: M3Tokens.color.m3onSurfaceVariant

    Layout.fillWidth: true
    implicitHeight: column.implicitHeight + M3Tokens.padding.medium * 2

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.largeIncreased
        spacing: M3Tokens.spacing.small

        MaterialSymbol {
            visible: root.icon.length > 0
            Layout.preferredWidth: root.icon.length > 0 ? implicitWidth : 0
            text: root.icon
            iconSize: M3Tokens.size.iconM
            fill: 1
            color: root.iconColor
        }

        ColumnLayout {
            id: column

            Layout.fillWidth: true
            spacing: 0

            StyledText {
                id: titleLabel

                Layout.fillWidth: true
                color: M3Tokens.color.m3onSurface
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                font.weight: M3Tokens.type.baseline.bodyMedium.weight
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.subtext.length > 0
                text: root.subtext
                color: M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                font.weight: M3Tokens.type.baseline.labelSmall.weight
                elide: Text.ElideRight
            }
        }

        StyledText {
            id: valueLabel

            Layout.maximumWidth: root.width / 2
            horizontalAlignment: Text.AlignRight
            color: M3Tokens.color.m3onSurfaceVariant
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
            font.weight: M3Tokens.type.baseline.bodyMedium.weight
            elide: Text.ElideRight
        }
    }
}
