import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services

Rectangle {
    id: root
    radius: M3Tokens.shape.small
    property color bgColor: Appearance.colors.colSurfaceContainerHigh
    property color fgColor: Appearance.colors.colOnSurfaceVariant
    color: root.bgColor
    implicitWidth: columnLayout.implicitWidth + 14 * 2
    implicitHeight: columnLayout.implicitHeight + 10 * 2
    Layout.fillWidth: true
    property alias title: title.text
    property alias value: value.text
    property alias symbol: symbol.text

    ColumnLayout {
        id: columnLayout
        anchors {
            fill: parent
            margins: 10
        }
        spacing: -4

        RowLayout {
            Layout.fillWidth: true

            StyledText {
                id: title
                Layout.alignment: Qt.AlignLeft
                font.pixelSize: M3Tokens.type.baseline.bodySmall.size
                color: root.fgColor
            }

            Item {
                Layout.fillWidth: true
            }

            MaterialSymbol {
                id: symbol
                Layout.alignment: Qt.AlignRight
                fill: 0
                iconSize: M3Tokens.type.baseline.bodyLarge.size
                color: root.fgColor
            }
        }

        StyledText {
            id: value
            font.pixelSize: M3Tokens.type.baseline.bodyMedium.size
            color: root.fgColor
            opacity: 0.6
        }
    }
}
