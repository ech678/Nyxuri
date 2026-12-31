import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.services.media
import qs.ui
import qs.commons.i18n
import "../../common"
import qs.ui.legacy

Rectangle {
    id: root

    signal closeRequested
    property bool presented: false

    width: 320
    height: 100
    color: "transparent"

    property var player: MprisController.barActivePlayer
    property bool isPlaying: player && player.isPlaying

    RowLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 12

        Rectangle {
            Layout.preferredWidth: 64
            Layout.preferredHeight: 64
            radius: Appearance.rounding.small
            color: Appearance.colors.colLayer2

            Item {
                id: thumbMaskBox

                anchors.fill: parent
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: thumbMaskBox.width
                        height: thumbMaskBox.height
                        radius: Appearance.rounding.small
                        color: "white"
                        antialiasing: true
                    }
                }

                Image {
                    id: thumbImage

                    anchors.fill: parent
                    source: root.player?.trackArtUrl ?? ""
                    sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    visible: source !== "" && status === Image.Ready
                }
            }

            MaterialSymbol {
                anchors.centerIn: parent
                text: "music_note"
                iconSize: 28
                color: Appearance.colors.colOnLayer2
                visible: !root.player?.trackArtUrl || thumbImage.status !== Image.Ready
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 2

            StyledText {
                Layout.fillWidth: true
                text: root.player?.trackTitle || I18n.tr("No media")
                font.family: Appearance.font.main
                font.pixelSize: NexusStyle.font.bodySmall * BarScale.font
                font.bold: true
                color: Appearance.colors.colOnLayer1
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                text: root.player?.trackArtist || I18n.tr("Not playing")
                font.family: Appearance.font.main
                font.pixelSize: NexusStyle.font.labelSmall * BarScale.font
                color: Appearance.colors.colOnLayer2
                elide: Text.ElideRight
            }

            RowLayout {
                spacing: 8

                RippleButton {
                    implicitWidth: 28
                    implicitHeight: 28
                    onClicked: if (root.player?.canGoPrevious)
                        root.player.previous()
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "skip_previous"
                        iconSize: 18
                        color: Appearance.colors.colOnLayer1
                    }
                }

                RippleButton {
                    implicitWidth: 28
                    implicitHeight: 28
                    onClicked: if (root.player?.canControl)
                        root.player.playPause()
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: root.isPlaying ? "pause" : "play_arrow"
                        iconSize: 20
                        color: Appearance.colors.colPrimary
                    }
                }

                RippleButton {
                    implicitWidth: 28
                    implicitHeight: 28
                    onClicked: if (root.player?.canGoNext)
                        root.player.next()
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "skip_next"
                        iconSize: 18
                        color: Appearance.colors.colOnLayer1
                    }
                }
            }
        }
    }
}
