import QtQuick
import QtQuick.Layouts
import qs.services
import qs.commons
import qs.ui
import "../common"

Item {
    id: diTimersRoot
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
        visible: !diTimersRoot.di.vertical

        Item {
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 16
            implicitHeight: 16

            MaterialSymbol {
                anchors.fill: parent
                text: diTimersRoot.di.timerRunning() ? "pause" : "play_arrow"
                fill: 1
                iconSize: diTimersRoot.iconSize
                color: Appearance.colors.colOnLayer0
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: diTimersRoot.di.toggleActiveTimer()
            }
        }

        Item {
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 16
            implicitHeight: 16

            MaterialSymbol {
                anchors.fill: parent
                text: "stop_circle"
                fill: 1
                iconSize: diTimersRoot.iconSize
                color: Appearance.colors.colOnLayer0
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: diTimersRoot.di.resetActiveTimer()
            }
        }

        Item {
            Layout.fillWidth: true
        }

        StyledText {
            Layout.alignment: Qt.AlignVCenter
            text: diTimersRoot.di.timerValueText()
            font.pixelSize: diTimersRoot.textSize * BarScale.fontFor(diTimersRoot.di.widgetBar)
            font.features: {
                "tnum": 1
            }
            color: Appearance.colors.colOnLayer0
        }
    }

    ColumnLayout {
        id: columnFace
        anchors.fill: parent
        spacing: 1
        visible: diTimersRoot.di.vertical

        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 20
            Layout.preferredHeight: 20

            MaterialSymbol {
                anchors.fill: parent
                text: diTimersRoot.di.timerRunning() ? "pause" : "play_arrow"
                fill: 1
                iconSize: Math.min(diTimersRoot.iconSize, 20)
                color: Appearance.colors.colOnLayer0
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: diTimersRoot.di.toggleActiveTimer()
            }
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: diTimersRoot.di.timerValueText()
            font.pixelSize: M3Tokens.type.baseline.bodySmall.size * BarScale.fontFor(diTimersRoot.di.widgetBar)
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
                fill: 1
                iconSize: Math.min(diTimersRoot.iconSize, 20)
                color: Appearance.colors.colOnLayer0
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: diTimersRoot.di.resetActiveTimer()
            }
        }

        Item {
            Layout.fillHeight: true
        }
    }
}
