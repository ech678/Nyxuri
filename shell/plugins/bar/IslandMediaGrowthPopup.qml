import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

Rectangle {
    id: root

    property var player: null

    implicitWidth: 360
    implicitHeight: content.implicitHeight + 24
    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer1
    border.width: 1
    border.color: Appearance.colors.colOutlineVariant

    ColumnLayout {
        id: content

        anchors {
            fill: parent
            margins: 12
        }
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 48
                Layout.preferredHeight: 48
                radius: Appearance.rounding.small
                color: Appearance.colors.colLayer2
                clip: true

                Image {
                    anchors.fill: parent
                    source: root.player ? String(root.player.trackArtUrl || "") : ""
                    fillMode: Image.PreserveAspectCrop
                    visible: source !== "" && status === Image.Ready
                    asynchronous: true
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "music_note"
                    iconSize: 24
                    color: Appearance.colors.colOnLayer2
                    visible: !root.player || !root.player.trackArtUrl
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                StyledText {
                    Layout.fillWidth: true
                    text: root.player ? String(root.player.trackTitle || "") : I18n.tr("No media")
                    font.pixelSize: NexusStyle.font.bodyMedium * BarScale.font
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer1
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.player ? String(root.player.trackArtist || "") : I18n.tr("Not playing")
                    font.pixelSize: NexusStyle.font.labelSmall * BarScale.font
                    color: Appearance.colors.colOnLayer2
                    elide: Text.ElideRight
                }
            }

            RowLayout {
                spacing: 6

                Item {
                    width: 32
                    height: 32

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "skip_previous"
                        iconSize: 22
                        color: Appearance.colors.colOnLayer1
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player && root.player.canGoPrevious !== false) root.player.previous()
                    }
                }

                Item {
                    width: 36
                    height: 36

                    Rectangle {
                        anchors.centerIn: parent
                        width: 36
                        height: 36
                        radius: 18
                        color: Appearance.colors.colPrimary

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: root.player && root.player.isPlaying ? "pause" : "play_arrow"
                            iconSize: 22
                            fill: 1
                            color: Appearance.colors.colOnPrimary
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player && root.player.canControl !== false) root.player.playPause()
                    }
                }

                Item {
                    width: 32
                    height: 32

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "skip_next"
                        iconSize: 22
                        color: Appearance.colors.colOnLayer1
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player && root.player.canGoNext !== false) root.player.next()
                    }
                }
            }
        }

        Visualizer {
            Layout.fillWidth: true
            Layout.preferredHeight: 26
        }
    }
}
