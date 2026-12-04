import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n

Item {
    id: root

    property bool activeTracking: false

    readonly property var player: MediaService.active ?? MediaService.primaryPlayer ?? null
    readonly property bool hasPlayer: player !== null
    readonly property bool isPlaying: player ? !!player.isPlaying : false
    readonly property bool canControl: player ? !!player.canControl : false
    readonly property bool canGoPrevious: player ? !!player.canGoPrevious : false
    readonly property bool canGoNext: player ? !!player.canGoNext : false
    readonly property bool canSeek: player ? !!player.canSeek : false
    readonly property real trackLength: player && player.length > 0 ? player.length : 0
    readonly property real trackPosition: MediaService.currentPosition > 0
                                          ? MediaService.currentPosition
                                          : (player ? Math.max(0, Number(player.position) || 0) : 0)
    readonly property string artUrl: player && player.trackArtUrl ? String(player.trackArtUrl) : ""
    readonly property string trackTitle: player && player.trackTitle ? String(player.trackTitle) : I18n.tr("No media")
    readonly property string trackArtist: player && player.trackArtist ? String(player.trackArtist) : I18n.tr("Not playing")
    property bool trackingPosition: false

    implicitHeight: mediaContent.implicitHeight + Appearance.spacing.panelPadding * 2

    function formatTime(seconds) {
        const total = Math.max(0, Math.floor(seconds || 0));
        const m = Math.floor(total / 60);
        const s = total % 60;
        return m + ":" + (s < 10 ? "0" : "") + s;
    }

    function updatePositionTracking() {
        const shouldTrack = root.activeTracking && root.hasPlayer;
        if (shouldTrack && !trackingPosition) {
            MediaService.acquirePositionTracking();
            trackingPosition = true;
        } else if (!shouldTrack && trackingPosition) {
            MediaService.releasePositionTracking();
            trackingPosition = false;
        }
    }

    onActiveTrackingChanged: updatePositionTracking()
    onHasPlayerChanged: updatePositionTracking()
    Component.onCompleted: updatePositionTracking()
    Component.onDestruction: {
        if (trackingPosition) {
            MediaService.releasePositionTracking();
            trackingPosition = false;
        }
    }

    ColumnLayout {
        id: mediaContent

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Appearance.spacing.panelPadding
        spacing: Metrics.spacingS

        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.spacingM

            Rectangle {
                Layout.preferredWidth: 48
                Layout.preferredHeight: 48
                radius: Appearance.rounding.medium
                color: Appearance.colors.colLayer1
                clip: true

                Image {
                    id: coverImage

                    anchors.fill: parent
                    source: root.artUrl
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 96
                    sourceSize.height: 96
                    smooth: true
                    visible: status === Image.Ready
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: coverImage.status !== Image.Ready
                    text: "music_note"
                    iconSize: Metrics.iconM
                    color: Appearance.colors.colOnSurfaceVariant
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    text: root.trackTitle
                    font.pixelSize: Typography.bodyMedium.pixelSize
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer0
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.trackArtist
                    font.pixelSize: Typography.bodySmall.pixelSize
                    color: Appearance.colors.colOnSurfaceVariant
                    elide: Text.ElideRight
                }
            }

            RowLayout {
                spacing: 4

                IconButton {
                    controlSize: 34
                    iconName: "skip_previous"
                    iconSize: 20
                    iconColor: Appearance.colors.colOnLayer0
                    enabled: root.canGoPrevious
                    opacity: enabled ? 1.0 : 0.4
                    accessibleName: I18n.tr("Previous track")
                    hoverStateLayerColor: Appearance.colors.colLayer1Hover
                    pressedStateLayerColor: Appearance.colors.colLayer1Active
                    onClicked: MprisController.previousForPlayer(root.player)
                }

                IconButton {
                    controlSize: 38
                    variant: "filled"
                    iconName: root.isPlaying ? "pause" : "play_arrow"
                    iconSize: 22
                    enabled: root.hasPlayer && (root.player.canTogglePlaying ?? root.canControl)
                    opacity: enabled ? 1.0 : 0.4
                    accessibleName: root.isPlaying ? I18n.tr("Pause") : I18n.tr("Play")
                    onClicked: {
                        if (root.player)
                            root.player.togglePlaying();
                    }
                }

                IconButton {
                    controlSize: 34
                    iconName: "skip_next"
                    iconSize: 20
                    iconColor: Appearance.colors.colOnLayer0
                    enabled: root.canGoNext
                    opacity: enabled ? 1.0 : 0.4
                    accessibleName: I18n.tr("Next track")
                    hoverStateLayerColor: Appearance.colors.colLayer1Hover
                    pressedStateLayerColor: Appearance.colors.colLayer1Active
                    onClicked: MprisController.nextForPlayer(root.player)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            StyledText {
                Layout.preferredWidth: 38
                horizontalAlignment: Text.AlignRight
                text: root.formatTime(seekSlider.pressed
                                      ? seekSlider.value * root.trackLength
                                      : root.trackPosition)
                font.pixelSize: Typography.labelSmall.pixelSize
                color: Appearance.colors.colOnSurfaceVariant
            }

            MaterialSplitSlider {
                id: seekSlider

                Layout.fillWidth: true
                Layout.preferredHeight: 30
                Layout.minimumHeight: 30
                configuration: MaterialSplitSlider.Configuration.Wavy
                enabled: root.canSeek && root.trackLength > 0
                from: 0
                to: 1
                usePercentTooltip: false
                tooltipContent: root.formatTime(seekSlider.value * root.trackLength)
                onMoved: {
                    if (root.player && root.canSeek && root.trackLength > 0) {
                        root.player.position = seekSlider.value * root.trackLength;
                        MediaService.refreshPosition();
                    }
                }

                Connections {
                    target: root
                    function onTrackPositionChanged() {
                        if (!seekSlider.pressed) {
                            seekSlider.value = root.trackLength > 0
                                               ? Math.max(0, Math.min(1, root.trackPosition / root.trackLength))
                                               : 0;
                        }
                    }
                    function onTrackLengthChanged() {
                        if (!seekSlider.pressed) {
                            seekSlider.value = root.trackLength > 0
                                               ? Math.max(0, Math.min(1, root.trackPosition / root.trackLength))
                                               : 0;
                        }
                    }
                }
            }

            StyledText {
                Layout.preferredWidth: 38
                horizontalAlignment: Text.AlignLeft
                text: root.formatTime(root.trackLength)
                font.pixelSize: Typography.labelSmall.pixelSize
                color: Appearance.colors.colOnSurfaceVariant
            }
        }
    }
}
