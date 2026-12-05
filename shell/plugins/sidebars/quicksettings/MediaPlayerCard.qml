// Adapted from QmlMaterial (MIT) example/compositions/MediaCard.qml.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQml.Models
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n

Item {
    id: root

    property bool activeTracking: false
    property bool expanded: true
    property bool animationsEnabled: Appearance.animationsEnabled

    readonly property var player: MediaService.active ?? null
    readonly property bool hasPlayer: player !== null
    readonly property bool isPlaying: player ? !!player.isPlaying : false
    readonly property bool canControl: player ? !!player.canControl : false
    readonly property bool canGoPrevious: player ? !!player.canGoPrevious : false
    readonly property bool canGoNext: player ? !!player.canGoNext : false
    readonly property bool canSeek: player ? !!player.canSeek : false
    readonly property real trackLength: player && player.length > 0 ? Number(player.length) : 0
    readonly property real trackPosition: MediaService.currentPosition > 0
                                          ? MediaService.currentPosition
                                          : (player ? Math.max(0, Number(player.position) || 0) : 0)
    readonly property string artUrl: player && player.trackArtUrl ? String(player.trackArtUrl) : ""
    readonly property string trackTitle: player && player.trackTitle ? String(player.trackTitle) : I18n.tr("No media")
    readonly property string trackArtist: player && player.trackArtist ? String(player.trackArtist) : I18n.tr("Not playing")
    readonly property string outputDeviceLabel: VolumeService.sinkName.length > 0
                                                ? VolumeService.sinkName
                                                : I18n.tr("Audio output")
    property bool trackingPosition: false

    implicitWidth: 540
    implicitHeight: expanded ? 184 : 128

    function formatTime(seconds) {
        const total = Math.max(0, Math.floor(seconds || 0));
        const m = Math.floor(total / 60);
        const s = total % 60;
        return m + ":" + (s < 10 ? "0" : "") + s;
    }

    function closeOutputs() {
        outputMenu.close();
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

    onActiveTrackingChanged: {
        updatePositionTracking();
        if (!activeTracking)
            closeOutputs();
    }
    onHasPlayerChanged: updatePositionTracking()
    Component.onCompleted: updatePositionTracking()
    Component.onDestruction: {
        if (trackingPosition) {
            MediaService.releasePositionTracking();
            trackingPosition = false;
        }
    }

    // Full-bleed rounded album artwork backdrop (0.18 opacity over surfaceContainer)
    Item {
        id: artworkLayer

        anchors.fill: parent
        anchors.margins: 1

        Rectangle {
            id: artworkMask

            anchors.fill: parent
            radius: Math.max(0, Appearance.rounding.extraLarge - 1)
            visible: false
            layer.enabled: true
        }

        Image {
            id: coverImage

            anchors.fill: parent
            source: root.artUrl
            asynchronous: true
            retainWhileLoading: true
            cache: true
            smooth: true
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(768, 384)
            opacity: status === Image.Ready && root.artUrl.length > 0 ? 0.18 : 0
            visible: opacity > 0
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: artworkMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }

            Behavior on opacity {
                enabled: root.animationsEnabled
                NumberAnimation {
                    duration: Animations.durations.expressiveDefaultEffects
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Animations.curves.expressiveDefaultEffects
                }
            }
        }
    }

    // Top-left music note glyph
    MaterialSymbol {
        x: 16
        y: 16
        iconSize: NexusStyle.icon.medium
        text: "music_note"
        color: Appearance.colors.colOnSurface
    }

    // Top-right audio output selector pill
    RippleButton {
        id: outputButton

        x: parent.width - width - 16
        y: 16
        height: 32
        width: Math.min(implicitWidth, Math.max(0, parent.width * 0.5))
        implicitWidth: outputRow.implicitWidth + 16
        leftPadding: 8
        rightPadding: 8
        topPadding: 0
        bottomPadding: 0
        buttonRadius: NexusStyle.rounding.large
        buttonRadiusPressed: NexusStyle.rounding.small
        containerColor: Appearance.colors.colSecondaryContainer
        rippleColor: Appearance.colors.colOnSecondaryContainer
        hoverStateLayerColor: Appearance.colors.colOnSecondaryContainer
        focusStateLayerColor: Appearance.colors.colOnSecondaryContainer
        pressedStateLayerColor: Appearance.colors.colOnSecondaryContainer
        Accessible.name: I18n.tr("Audio output")
        onClicked: outputMenu.open()

        contentItem: RowLayout {
            id: outputRow

            spacing: 4

            MaterialSymbol {
                iconSize: 16
                text: VolumeService.nodeIconName(VolumeService.sink)
                color: Appearance.colors.colOnSecondaryContainer
            }

            StyledText {
                Layout.fillWidth: true
                Layout.maximumWidth: Math.max(0, root.width * 0.5 - 36)
                text: root.outputDeviceLabel
                font.pixelSize: NexusStyle.font.labelMedium
                font.weight: NexusStyle.font.labelMediumWeight
                color: Appearance.colors.colOnSecondaryContainer
                elide: Text.ElideRight
            }
        }

        StyledMenu {
            id: outputMenu

            parent: outputButton
            x: outputButton.width - width
            y: outputButton.height + Metrics.spacingXS
            transformOrigin: Item.TopRight

            Instantiator {
                model: VolumeService.outputDevices
                delegate: StyledMenuItem {
                    required property var modelData

                    text: VolumeService.nodeDisplayName(modelData)
                    iconName: VolumeService.nodeIconName(modelData)
                    checkable: true
                    checked: VolumeService.isDefaultOutput(modelData)
                    onTriggered: VolumeService.setDefaultOutput(modelData)
                }
                onObjectAdded: (index, object) => outputMenu.insertItem(index, object)
                onObjectRemoved: (index, object) => outputMenu.removeItem(object)
            }

            StyledMenuItem {
                visible: VolumeService.outputDevices.length === 0
                enabled: false
                iconName: "volume_off"
                text: I18n.tr("No audio output devices detected")
            }
        }
    }

    // Track metadata (title + artist)
    Column {
        id: metadata

        x: 16
        y: root.height - (root.expanded ? 64 : 16) - implicitHeight
        width: Math.max(0, parent.width - (root.expanded ? 96 : 176))
        spacing: 0

        StyledText {
            width: parent.width
            text: root.trackTitle
            font.pixelSize: NexusStyle.font.titleMedium
            font.weight: NexusStyle.font.titleWeight
            color: Appearance.colors.colOnSurface
            elide: Text.ElideRight
        }

        StyledText {
            width: parent.width
            text: root.trackArtist
            font.pixelSize: NexusStyle.font.bodyMedium
            color: Appearance.colors.colOnSurfaceVariant
            elide: Text.ElideRight
        }
    }

    // Morphing play/pause button (circle when paused -> squircle when playing)
    Item {
        x: parent.width - width - 16
        y: parent.height - (root.expanded ? 112 : 64)
        width: 48
        height: 48

        RippleButton {
            id: playButton

            property real morphRadius: down ? NexusStyle.rounding.medium : (root.isPlaying ? NexusStyle.rounding.large : 24)

            anchors.fill: parent
            enabled: root.hasPlayer && (root.player.canTogglePlaying ?? root.canControl)
            buttonRadius: morphRadius
            buttonRadiusPressed: morphRadius
            containerColor: root.isPlaying ? Appearance.colors.colPrimary : Appearance.colors.colSecondaryContainer
            rippleColor: root.isPlaying ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
            hoverStateLayerColor: rippleColor
            focusStateLayerColor: rippleColor
            pressedStateLayerColor: rippleColor
            Accessible.name: root.isPlaying ? I18n.tr("Pause") : I18n.tr("Play")
            onClicked: {
                if (root.player)
                    root.player.togglePlaying();
            }

            Behavior on morphRadius {
                enabled: root.animationsEnabled
                NumberAnimation {
                    duration: Animations.durations.expressiveFastSpatial
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Animations.curves.expressiveFastSpatial
                }
            }

            Behavior on containerColor {
                enabled: root.animationsEnabled
                ColorAnimation {
                    duration: Animations.durations.expressiveDefaultEffects
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Animations.curves.expressiveDefaultEffects
                }
            }

            contentItem: Item {
                MaterialSymbol {
                    anchors.centerIn: parent
                    iconSize: NexusStyle.icon.medium
                    text: root.isPlaying ? "pause" : "play_arrow"
                    fill: root.isPlaying ? 1 : 0
                    color: root.isPlaying ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
                }
            }

            StyledToolTip {
                text: root.isPlaying ? I18n.tr("Pause") : I18n.tr("Play")
                extraVisibleCondition: playButton.pointerHovered || playButton.visualFocus
            }
        }
    }

    // Bottom timeline row (previous / squiggly seek bar / next; swaps to elapsed / duration while seeking)
    Item {
        id: timeline

        readonly property bool showTime: root.expanded && seekBar.seeking

        x: root.expanded ? 0 : parent.width - 160
        y: parent.height - (root.expanded ? 48 : 64)
        width: root.expanded ? parent.width : 96
        height: 48

        IconButton {
            visible: !timeline.showTime
            x: 0
            controlSize: 48
            iconName: "skip_previous"
            iconSize: NexusStyle.icon.medium
            iconColor: Appearance.colors.colOnSurface
            enabled: root.canGoPrevious
            accessibleName: I18n.tr("Previous track")
            onClicked: MprisController.previousForPlayer(root.player)
        }

        StyledText {
            x: 0
            width: 48
            height: parent.height
            visible: timeline.showTime
            text: root.formatTime(seekBar.previewPosition)
            font.pixelSize: NexusStyle.font.bodySmall
            color: Appearance.colors.colOnSurfaceVariant
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        MediaSeekBar {
            id: seekBar

            visible: root.expanded
            x: 48
            width: Math.max(0, parent.width - 96)
            height: parent.height
            from: 0
            to: Math.max(1, root.trackLength)
            playbackPosition: root.trackPosition
            playing: root.isPlaying
            animationsEnabled: root.animationsEnabled
            seekAvailable: root.canSeek && root.trackLength > 0
            listening: root.activeTracking
            onSeekRequested: position => {
                if (root.player && root.canSeek && root.trackLength > 0) {
                    root.player.position = position;
                    MediaService.refreshPosition();
                }
            }
        }

        StyledText {
            x: parent.width - width
            width: 48
            height: parent.height
            visible: timeline.showTime
            text: root.formatTime(root.trackLength)
            font.pixelSize: NexusStyle.font.bodySmall
            color: Appearance.colors.colOnSurfaceVariant
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        IconButton {
            visible: !timeline.showTime
            x: parent.width - width
            controlSize: 48
            iconName: "skip_next"
            iconSize: NexusStyle.icon.medium
            iconColor: Appearance.colors.colOnSurface
            enabled: root.canGoNext
            accessibleName: I18n.tr("Next track")
            onClicked: MprisController.nextForPlayer(root.player)
        }
    }
}
