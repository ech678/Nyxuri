// Fork & Trim: end4-pC modules/ii/background/widgets/media/MediaWidget.qml
// Wired to Nyxuri MediaService + LyricsService (removed curl Process downloader).
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import "../.."

Item {
    id: root

    property var instanceData: null
    property var widgetConfig: ({})
    property bool showSurface: true
    property Item frameItem: null

    readonly property bool showLyrics: widgetConfig.showLyrics !== false
    readonly property bool showProgress: widgetConfig.showProgress !== false
    readonly property MprisPlayer player: MediaService.active
    readonly property bool hasPlayer: player !== null
    readonly property bool isPlaying: player ? player.isPlaying : false
    readonly property string title: player && player.trackTitle ? player.trackTitle : I18n.tr("Nothing playing")
    readonly property string artist: player && player.trackArtist ? player.trackArtist : (hasPlayer ? I18n.tr("Unknown artist") : I18n.tr("Start a media player"))
    readonly property string artUrl: player && player.trackArtUrl ? String(player.trackArtUrl) : ""
    readonly property real duration: player && player.lengthSupported ? Math.max(0, Number(player.length) || 0) : 0
    readonly property real position: Math.max(0, Math.min(duration, Number(MediaService.currentPosition) || 0))
    readonly property real progress: duration > 0 ? (position / duration) : 0

    function fmtTime(sec) {
        const s = Math.max(0, Math.floor(Number(sec) || 0));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    Component.onCompleted: MediaService.acquirePositionTracking()
    Component.onDestruction: MediaService.releasePositionTracking()

    implicitWidth: 320
    implicitHeight: (showLyrics && LyricsService.activeText.length > 0) ? 168 : 138

    WidgetCard {
        anchors.fill: parent
        showSurface: root.showSurface
        surfaceColor: Appearance.m3colors.m3surfaceContainerHigh
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: NexusStyle.padding.large
        spacing: NexusStyle.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: NexusStyle.spacing.medium

            // Album artwork
            Rectangle {
                width: 68
                height: 68
                radius: NexusStyle.rounding.large
                color: Appearance.m3colors.m3primaryContainer
                clip: true

                Image {
                    id: coverImg

                    anchors.fill: parent
                    source: root.artUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: status === Image.Ready
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "music_note"
                    iconSize: NexusStyle.icon.large
                    color: Appearance.m3colors.m3onPrimaryContainer
                    visible: coverImg.status !== Image.Ready
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    text: root.title
                    font.pixelSize: NexusStyle.font.titleSmall
                    font.weight: NexusStyle.font.titleWeight
                    color: Appearance.m3colors.m3onSurface
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.artist
                    font.pixelSize: NexusStyle.font.bodySmall
                    color: Appearance.m3colors.m3onSurfaceVariant
                    elide: Text.ElideRight
                }

                // Playback controls
                RowLayout {
                    Layout.topMargin: 2
                    spacing: NexusStyle.spacing.extraSmall

                    IconButton {
                        controlSize: 32
                        iconSize: 18
                        iconName: "skip_previous"
                        enabled: root.hasPlayer && root.player.canGoPrevious
                        onClicked: if (root.player) root.player.previous()
                    }

                    IconButton {
                        controlSize: 34
                        iconSize: 20
                        variant: "filled"
                        iconName: root.isPlaying ? "pause" : "play_arrow"
                        enabled: root.hasPlayer && root.player.canTogglePlaying
                        onClicked: if (root.player) root.player.togglePlaying()
                    }

                    IconButton {
                        controlSize: 32
                        iconSize: 18
                        iconName: "skip_next"
                        enabled: root.hasPlayer && root.player.canGoNext
                        onClicked: if (root.player) root.player.next()
                    }
                }
            }
        }

        // Optional synced lyric line
        StyledText {
            visible: root.showLyrics && LyricsService.activeText.length > 0
            Layout.fillWidth: true
            text: LyricsService.activeText
            font.pixelSize: NexusStyle.font.bodySmall
            color: Appearance.m3colors.m3primary
            elide: Text.ElideRight
        }

        // Optional progress bar
        ColumnLayout {
            visible: root.showProgress && root.hasPlayer && root.duration > 0
            Layout.fillWidth: true
            spacing: 2

            Rectangle {
                Layout.fillWidth: true
                height: 4
                radius: NexusStyle.rounding.full
                color: Appearance.m3colors.m3surfaceContainerHighest

                Rectangle {
                    width: parent.width * root.progress
                    height: parent.height
                    radius: parent.radius
                    color: Appearance.m3colors.m3primary
                }
            }

            RowLayout {
                Layout.fillWidth: true

                StyledText {
                    text: root.fmtTime(root.position)
                    font.family: Fonts.mono
                    font.pixelSize: NexusStyle.font.labelSmall
                    color: Appearance.m3colors.m3onSurfaceVariant
                }

                Item { Layout.fillWidth: true }

                StyledText {
                    text: root.fmtTime(root.duration)
                    font.family: Fonts.mono
                    font.pixelSize: NexusStyle.font.labelSmall
                    color: Appearance.m3colors.m3onSurfaceVariant
                }
            }
        }
    }
}
