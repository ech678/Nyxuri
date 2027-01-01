import QtQuick
import QtQuick.Layouts
import qs.services
import qs.commons
import qs.ui
import "../common"

Item {
    id: diRecordingRoot
    required property Item di
    anchors {
        fill: parent
        leftMargin: di.isMaterial ? 4 : 8
        rightMargin: 10
        topMargin: 2
        bottomMargin: 2
    }

    readonly property real iconSize: di.isMaterial ? 24 : 18
    readonly property real textSize: di.isMaterial ? M3Tokens.type.baseline.bodyMedium.size : M3Tokens.type.baseline.bodySmall.size

    RowLayout {
        id: rowFace
        anchors.fill: parent
        spacing: 6
        visible: !diRecordingRoot.di.vertical

        MaterialSymbol {
            Layout.alignment: Qt.AlignVCenter
            text: diRecordingRoot.di.recordingControlIcon()
            iconSize: diRecordingRoot.iconSize
            fill: 1
            color: diRecordingRoot.di.recordingAccentColor()
        }

        StyledText {
            Layout.alignment: Qt.AlignVCenter
            text: diRecordingRoot.di.recordingElapsedText()
            font.pixelSize: diRecordingRoot.textSize * BarScale.fontFor(diRecordingRoot.di.widgetBar)
            font.features: {
                "tnum": 1
            }
            color: Appearance.colors.colOnLayer0
        }

        Item {
            Layout.fillWidth: true
        }

        Item {
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 20
            implicitHeight: 20

            MaterialSymbol {
                anchors.fill: parent
                text: "stop_circle"
                iconSize: diRecordingRoot.iconSize
                fill: 1
                color: Appearance.colors.colOnLayer0
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: diRecordingRoot.di.recordingStop()
            }
        }
    }

    ColumnLayout {
        id: columnFace
        anchors.fill: parent
        spacing: 1
        visible: diRecordingRoot.di.vertical

        MaterialSymbol {
            Layout.alignment: Qt.AlignHCenter
            text: diRecordingRoot.di.recordingControlIcon()
            iconSize: Math.min(diRecordingRoot.iconSize, 20)
            fill: 1
            color: diRecordingRoot.di.recordingAccentColor()
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: diRecordingRoot.di.recordingElapsedText()
            font.pixelSize: M3Tokens.type.baseline.bodySmall.size * BarScale.fontFor(diRecordingRoot.di.widgetBar)
            font.features: {
                "tnum": 1
            }
            color: Appearance.colors.colOnLayer0
        }

        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 20
            Layout.preferredHeight: 20

            MaterialSymbol {
                anchors.fill: parent
                text: "stop_circle"
                iconSize: Math.min(diRecordingRoot.iconSize, 20)
                fill: 1
                color: Appearance.colors.colOnLayer0
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: diRecordingRoot.di.recordingStop()
            }
        }

        Item {
            Layout.fillHeight: true
        }
    }
}
