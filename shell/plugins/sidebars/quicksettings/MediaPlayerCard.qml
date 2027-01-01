// Adapted from QmlMaterial (MIT) example/compositions/MediaCard.qml.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQml.Models
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.services
import qs.services.media
import qs.commons.i18n
import qs.ui.containers

Item {
    id: root

    property bool activeTracking: false
    property bool expanded: true
    property bool animationsEnabled: Appearance.animationsEnabled
    property real cardRadius: M3Tokens.shape.extraLarge

    readonly property var player: MediaService.active ?? null
    readonly property bool hasPlayer: player !== null
    readonly property bool isPlaying: player ? !!player.isPlaying : false
    readonly property bool canControl: player ? !!player.canControl : false
    readonly property bool canGoPrevious: player ? !!player.canGoPrevious : false
    readonly property bool canGoNext: player ? !!player.canGoNext : false
    readonly property bool canSeek: player ? !!player.canSeek : false
    readonly property real trackLength: player && player.length > 0 ? Number(player.length) : 0
    readonly property real trackPosition: MediaService.currentPosition > 0 ? MediaService.currentPosition : (player ? Math.max(0, Number(player.position) || 0) : 0)
    readonly property string artUrl: player && player.trackArtUrl ? String(player.trackArtUrl) : ""
    readonly property string trackTitle: player && player.trackTitle ? String(player.trackTitle) : I18n.tr("No media")
    readonly property string trackArtist: player && player.trackArtist ? String(player.trackArtist) : (player && player.identity ? String(player.identity) : (root.isPlaying ? "" : I18n.tr("Not playing")))
    readonly property string outputDeviceLabel: VolumeService.sinkName.length > 0 ? VolumeService.sinkName : I18n.tr("Audio output")
    property bool trackingPosition: false

    readonly property bool hasReadyArt: coverImage.status === Image.Ready && root.artUrl.length > 0
    readonly property color artSeedColor: MediaPalette.primary.a > 0 ? MediaPalette.primary : M3Tokens.color.m3primary
    readonly property color scrimBaseColor: ColorUtils.mix(ColorUtils.applyAlpha(M3Tokens.color.m3scrim, 1.0), ColorUtils.colorWithLightness(root.artSeedColor, 0.14), 0.45)
    readonly property color cardOnSurface: root.hasReadyArt ? ColorUtils.ensureReadable(ColorUtils.mix(Appearance.colors.colOnImage, root.artSeedColor, 0.88), root.scrimBaseColor, 4.5) : M3Tokens.color.m3onSurface
    readonly property color cardOnSurfaceVariant: root.hasReadyArt ? ColorUtils.ensureReadable(ColorUtils.mix(Appearance.colors.colOnImageMuted, root.artSeedColor, 0.78), root.scrimBaseColor, 4.5) : M3Tokens.color.m3onSurfaceVariant
    readonly property color cardPrimary: root.hasReadyArt ? ColorUtils.readableAccentInk(coverScheme.colPrimary, root.scrimBaseColor, 3.5, Appearance.colors.colOnImage) : M3Tokens.color.m3primary
    readonly property color cardOnPrimary: root.hasReadyArt ? ColorUtils.ensureReadable(coverScheme.colOnPrimary, root.cardPrimary, 4.5) : M3Tokens.color.m3onPrimary
    readonly property color cardSecondaryContainer: root.hasReadyArt ? ColorUtils.applyAlpha(ColorUtils.mix(ColorUtils.colorWithLightness(root.artSeedColor, 0.26), root.scrimBaseColor, 0.65), 0.90) : M3Tokens.color.m3secondaryContainer
    readonly property color cardOnSecondaryContainer: root.hasReadyArt ? ColorUtils.ensureReadable(root.cardOnSurface, ColorUtils.applyAlpha(root.cardSecondaryContainer, 1.0), 4.5) : M3Tokens.color.m3onSecondaryContainer

    CoverScheme {
        id: coverScheme

        color: root.artSeedColor
    }

    implicitWidth: M3Tokens.dp(376)
    implicitHeight: expanded ? 172 : 124

    Behavior on implicitHeight {
        enabled: root.animationsEnabled && root.activeTracking
        M3.SpatialAnim {
            speed: M3Motion.fast
        }
    }

    onExpandedChanged: {
        if (!expanded && seekBar.seeking)
            seekBar.cancelSeek();
    }

    function formatTime(seconds) {
        const total = Math.max(0, Math.floor(seconds || 0));
        const m = Math.floor(total / 60);
        const s = total % 60;
        return m + ":" + (s < 10 ? "0" : "") + s;
    }

    function closeOutputs() {
        outputMenu.close();
    }

    function syncCoverPalette() {
        if (!root.activeTracking || !root.hasPlayer || root.artUrl.length === 0)
            return;
        MediaPalette.extract(root.artUrl, M3Tokens.color.m3primary);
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
        syncCoverPalette();
        if (!activeTracking)
            closeOutputs();
    }
    onHasPlayerChanged: {
        updatePositionTracking();
        syncCoverPalette();
    }
    onArtUrlChanged: syncCoverPalette()
    Component.onCompleted: {
        updatePositionTracking();
        syncCoverPalette();
    }
    Component.onDestruction: {
        if (trackingPosition) {
            MediaService.releasePositionTracking();
            trackingPosition = false;
        }
    }

    Connections {
        target: Appearance.colors

        function onColPrimaryChanged() {
            root.syncCoverPalette();
        }
    }

    // Subtle tonal wash when no album art is loaded (lush, never flat gray)
    Rectangle {
        anchors.fill: parent
        visible: !root.hasReadyArt
        radius: root.cardRadius
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop {
                position: 0.0
                color: "transparent"
            }
            GradientStop {
                position: 1.0
                color: Qt.alpha(M3Tokens.color.m3primaryContainer, 0.16)
            }
        }
    }

    // Full-bleed M3 Expressive artwork backdrop: opaque cover-tinted base +
    // oversampled soft-blurred album art + directional dark scrim, masked once
    // on the composite layer so blur padding never bleeds outside corners.
    Rectangle {
        id: artworkMask

        anchors.fill: artworkLayer
        radius: root.cardRadius
        antialiasing: true
        visible: false
        layer.enabled: artworkLayer.layer.enabled
        layer.smooth: true
    }

    Item {
        id: artworkLayer

        anchors.fill: parent
        layer.enabled: coverImage.opacity > 0
        layer.smooth: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: artworkMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }

        Rectangle {
            id: artworkBackdrop

            anchors.fill: parent
            color: root.scrimBaseColor
            opacity: coverImage.opacity
            visible: opacity > 0

            Behavior on color {
                enabled: root.animationsEnabled
                M3.ColorAnim {
                    speed: M3Motion.normal
                }
            }
        }

        Item {
            id: artworkBlurClip

            anchors.fill: parent
            clip: true

            Image {
                id: coverImage

                anchors.fill: parent
                anchors.margins: -M3Tokens.dp(16)
                source: root.artUrl
                asynchronous: true
                retainWhileLoading: true
                cache: false
                smooth: true
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                opacity: root.hasReadyArt ? 1 : 0
                visible: opacity > 0
                layer.enabled: opacity > 0
                layer.textureSize: Qt.size(Math.max(1, Math.round(width * 0.25)), Math.max(1, Math.round(height * 0.25)))
                layer.effect: MultiEffect {
                    autoPaddingEnabled: false
                    blurEnabled: true
                    blur: 0.35
                    blurMax: 24
                    saturation: -0.05
                }

                Behavior on opacity {
                    enabled: root.animationsEnabled
                    M3.EffectsAnim {
                        speed: M3Motion.normal
                    }
                }
            }
        }

        Rectangle {
            id: artworkScrim

            anchors.fill: parent
            opacity: coverImage.opacity
            visible: opacity > 0

            gradient: Gradient {
                orientation: Gradient.Vertical

                GradientStop {
                    position: 0.0
                    color: ColorUtils.applyAlpha(root.scrimBaseColor, 0.42)
                }

                GradientStop {
                    position: 0.55
                    color: ColorUtils.applyAlpha(root.scrimBaseColor, 0.64)
                }

                GradientStop {
                    position: 1.0
                    color: ColorUtils.applyAlpha(root.scrimBaseColor, 0.84)
                }
            }
        }
    }

    // Top-left music note glyph
    MaterialSymbol {
        x: M3Tokens.padding.large
        y: M3Tokens.padding.large + Math.round((outputButton.height - implicitHeight) * 0.5)
        iconSize: M3Tokens.size.iconM
        text: "music_note"
        color: root.cardOnSurface
    }

    // Top-right audio output selector pill (pure M3.MorphSurface + M3.StateLayer)
    M3.MorphSurface {
        id: outputButton

        x: parent.width - width - M3Tokens.padding.large
        y: M3Tokens.padding.large
        height: M3Tokens.dp(32)
        width: Math.min(implicitWidth, Math.max(M3Tokens.dp(96), parent.width * 0.48))
        implicitWidth: outputRow.implicitWidth + M3Tokens.padding.largeIncreased
        radius: M3Tokens.resolvedRadius(outputMouse.pressed ? M3Tokens.shape.small : M3Tokens.shape.full, width, height)
        surfaceColor: root.cardSecondaryContainer
        animateColor: root.animationsEnabled
        animateRadius: root.animationsEnabled
        colorAnimSpeed: M3Motion.normal
        radiusAnimSpeed: M3Motion.fast
        Accessible.role: Accessible.Button
        Accessible.name: I18n.tr("Audio output")

        M3.StateLayer {
            id: outputState
            anchors.fill: parent
            radius: outputButton.radius
            hovered: outputMouse.containsMouse
            pressed: outputMouse.pressed
            color: root.cardOnSecondaryContainer
        }

        RowLayout {
            id: outputRow

            anchors.centerIn: parent
            spacing: M3Tokens.dp(6)

            MaterialSymbol {
                iconSize: M3Tokens.dp(16)
                text: VolumeService.nodeIconName(VolumeService.sink)
                color: root.cardOnSecondaryContainer
            }

            M3.Label {
                Layout.fillWidth: true
                Layout.maximumWidth: Math.max(0, root.width * 0.48 - M3Tokens.dp(40))
                role: "labelMedium"
                emphasized: true
                text: root.outputDeviceLabel
                color: root.cardOnSecondaryContainer
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        MouseArea {
            id: outputMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => outputState.startRipple(mouse.x, mouse.y)
            onReleased: outputState.finishRipple()
            onCanceled: outputState.clearRipple()
            onClicked: outputMenu.open()
        }

        StyledMenu {
            id: outputMenu

            parent: outputButton
            x: outputButton.width - width
            y: outputButton.height + M3Tokens.spacing.extraSmall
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

        x: M3Tokens.padding.large
        y: Math.round(playButtonWrap.y + (playButtonWrap.height - implicitHeight) * 0.5)
        width: Math.max(0, parent.width - (root.expanded ? M3Tokens.dp(96) : M3Tokens.dp(176)))
        spacing: M3Tokens.dp(2)

        Behavior on width {
            enabled: root.animationsEnabled && root.activeTracking
            M3.SpatialAnim {
                speed: M3Motion.fast
            }
        }

        M3.Label {
            width: parent.width
            role: "titleMedium"
            emphasized: true
            text: root.trackTitle
            color: root.cardOnSurface
            elide: Text.ElideRight
            maximumLineCount: 1
        }

        M3.Label {
            width: parent.width
            role: "bodyMedium"
            text: root.trackArtist
            color: root.cardOnSurfaceVariant
            elide: Text.ElideRight
            maximumLineCount: 1
        }
    }

    // Morphing play/pause button (circle when paused -> squircle when playing)
    Item {
        id: playButtonWrap

        x: parent.width - width - M3Tokens.padding.large
        y: parent.height - (root.expanded ? M3Tokens.dp(106) : M3Tokens.dp(62))
        width: M3Tokens.dp(48)
        height: M3Tokens.dp(48)

        M3.MorphSurface {
            id: playButton

            readonly property bool interactive: root.hasPlayer && (root.player.canTogglePlaying ?? root.canControl)
            property real morphRadius: M3Tokens.resolvedRadius(
                playMouse.pressed ? M3Tokens.shape.medium : (root.isPlaying ? M3Tokens.shape.large : M3Tokens.shape.full),
                width,
                height
            )

            anchors.fill: parent
            enabled: interactive
            opacity: interactive ? 1 : M3Tokens.stateOpacity.disabledContent
            radius: morphRadius
            animateColor: root.animationsEnabled
            animateRadius: root.animationsEnabled
            colorAnimSpeed: M3Motion.normal
            radiusAnimSpeed: M3Motion.fast
            surfaceColor: root.isPlaying ? root.cardPrimary : root.cardSecondaryContainer
            Accessible.role: Accessible.Button
            Accessible.name: root.isPlaying ? I18n.tr("Pause") : I18n.tr("Play")

            M3.StateLayer {
                id: playState
                anchors.fill: parent
                radius: playButton.radius
                hovered: playMouse.containsMouse
                pressed: playMouse.pressed
                color: root.isPlaying ? root.cardOnPrimary : root.cardOnSecondaryContainer
            }

            MaterialSymbol {
                anchors.centerIn: parent
                iconSize: M3Tokens.size.iconM
                text: root.isPlaying ? "pause" : "play_arrow"
                fill: 1
                color: root.isPlaying ? root.cardOnPrimary : root.cardOnSecondaryContainer
            }

            MouseArea {
                id: playMouse
                anchors.fill: parent
                enabled: playButton.interactive
                hoverEnabled: true
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onPressed: mouse => playState.startRipple(mouse.x, mouse.y)
                onReleased: playState.finishRipple()
                onCanceled: playState.clearRipple()
                onClicked: {
                    if (root.player)
                        root.player.togglePlaying();
                }
            }

            PopupToolTip {
                text: root.isPlaying ? I18n.tr("Pause") : I18n.tr("Play")
                extraVisibleCondition: playMouse.containsMouse
            }
        }
    }

    // Bottom timeline row (previous / squiggly seek bar / next; swaps to elapsed / duration while seeking)
    Item {
        id: timeline

        readonly property bool showTime: root.expanded && seekBar.seeking

        x: root.expanded ? M3Tokens.padding.small : parent.width - M3Tokens.dp(160)
        y: parent.height - (root.expanded ? M3Tokens.dp(48) : M3Tokens.dp(64))
        width: root.expanded ? parent.width - M3Tokens.padding.large : M3Tokens.dp(96)
        height: M3Tokens.dp(48)

        Behavior on x {
            enabled: root.animationsEnabled && root.activeTracking
            M3.SpatialAnim {
                speed: M3Motion.fast
            }
        }

        Behavior on width {
            enabled: root.animationsEnabled && root.activeTracking
            M3.SpatialAnim {
                speed: M3Motion.fast
            }
        }

        M3.Surface {
            visible: !timeline.showTime
            x: 0
            width: M3Tokens.dp(48)
            height: M3Tokens.dp(48)
            radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            surfaceColor: "transparent"
            animateColor: false
            animateRadius: false
            opacity: root.canGoPrevious ? 1 : M3Tokens.stateOpacity.disabledContent

            M3.StateLayer {
                id: prevState
                anchors.fill: parent
                radius: parent.radius
                hovered: prevMouse.containsMouse
                pressed: prevMouse.pressed
                color: root.cardOnSurface
            }

            MaterialSymbol {
                anchors.centerIn: parent
                text: "skip_previous"
                iconSize: M3Tokens.size.iconM
                fill: 1
                color: root.cardOnSurface
            }

            MouseArea {
                id: prevMouse
                anchors.fill: parent
                enabled: root.canGoPrevious
                hoverEnabled: true
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onPressed: mouse => prevState.startRipple(mouse.x, mouse.y)
                onReleased: prevState.finishRipple()
                onCanceled: prevState.clearRipple()
                onClicked: MprisController.previousForPlayer(root.player)
            }
        }

        M3.Label {
            x: 0
            width: M3Tokens.dp(48)
            height: parent.height
            visible: timeline.showTime
            role: "bodySmall"
            fontKind: "numeric"
            text: root.formatTime(seekBar.previewPosition)
            color: root.cardOnSurfaceVariant
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        MediaSeekBar {
            id: seekBar

            opacity: root.expanded ? 1 : 0
            visible: opacity > 0
            x: M3Tokens.dp(48)
            width: Math.max(0, parent.width - M3Tokens.dp(96))
            height: parent.height
            from: 0
            to: Math.max(1, root.trackLength)
            playbackPosition: root.trackPosition
            playing: root.isPlaying
            indeterminate: root.isPlaying && root.trackLength <= 0
            animationsEnabled: root.animationsEnabled
            seekAvailable: root.expanded && root.canSeek && root.trackLength > 0
            listening: root.activeTracking && root.expanded
            accentColor: root.cardPrimary
            onSeekRequested: position => {
                if (root.player && root.canSeek && root.trackLength > 0) {
                    root.player.position = position;
                    MediaService.refreshPosition();
                }
            }

            Behavior on opacity {
                enabled: root.animationsEnabled && root.activeTracking
                M3.EffectsAnim {
                    speed: M3Motion.normal
                }
            }
        }

        M3.Label {
            x: parent.width - width
            width: M3Tokens.dp(48)
            height: parent.height
            visible: timeline.showTime
            role: "bodySmall"
            fontKind: "numeric"
            text: root.formatTime(root.trackLength)
            color: root.cardOnSurfaceVariant
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        M3.Surface {
            visible: !timeline.showTime
            x: parent.width - width
            width: M3Tokens.dp(48)
            height: M3Tokens.dp(48)
            radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            surfaceColor: "transparent"
            animateColor: false
            animateRadius: false
            opacity: root.canGoNext ? 1 : M3Tokens.stateOpacity.disabledContent

            M3.StateLayer {
                id: nextState
                anchors.fill: parent
                radius: parent.radius
                hovered: nextMouse.containsMouse
                pressed: nextMouse.pressed
                color: root.cardOnSurface
            }

            MaterialSymbol {
                anchors.centerIn: parent
                text: "skip_next"
                iconSize: M3Tokens.size.iconM
                fill: 1
                color: root.cardOnSurface
            }

            MouseArea {
                id: nextMouse
                anchors.fill: parent
                enabled: root.canGoNext
                hoverEnabled: true
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onPressed: mouse => nextState.startRipple(mouse.x, mouse.y)
                onReleased: nextState.finishRipple()
                onCanceled: nextState.clearRipple()
                onClicked: MprisController.nextForPlayer(root.player)
            }
        }
    }
}
