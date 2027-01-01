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
import qs.ui.m3 as M3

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
            radius: M3Tokens.shape.small
            color: Appearance.colors.colLayer2

            Item {
                id: thumbMaskBox

                anchors.fill: parent
                layer.enabled: visible && width > 0 && height > 0 && thumbImage.visible
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: thumbMaskBox.width
                        height: thumbMaskBox.height
                        radius: M3Tokens.shape.small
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
                font.pixelSize: M3Tokens.type.baseline.bodySmall.size * BarScale.font
                font.bold: true
                color: Appearance.colors.colOnLayer1
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                text: root.player?.trackArtist || I18n.tr("Not playing")
                font.family: Appearance.font.main
                font.pixelSize: M3Tokens.type.baseline.labelSmall.size * BarScale.font
                color: Appearance.colors.colOnLayer2
                elide: Text.ElideRight
            }

            RowLayout {
                spacing: 8

                M3.IconButton {
                    size: "xs"
                    widthVariant: "narrow"
                    variant: "standard"
                    icon: "skip_previous"
                    accessibleName: I18n.tr("Previous track")
                    onClicked: if (root.player?.canGoPrevious)
                        root.player.previous()
                }

                M3.IconButton {
                    size: "xs"
                    widthVariant: "narrow"
                    variant: "tonal"
                    icon: root.isPlaying ? "pause" : "play_arrow"
                    accessibleName: root.isPlaying ? I18n.tr("Pause") : I18n.tr("Play")
                    onClicked: if (root.player?.canControl)
                        root.player.playPause()
                }

                M3.IconButton {
                    size: "xs"
                    widthVariant: "narrow"
                    variant: "standard"
                    icon: "skip_next"
                    accessibleName: I18n.tr("Next track")
                    onClicked: if (root.player?.canGoNext)
                        root.player.next()
                }
            }
        }
    }
}
