pragma ComponentBehavior: Bound
import qs.services
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.commons
import qs.ui
import "../../services/BarWidgetDefaults.js" as BarWidgetDefaults
import "BarStyle.js" as BarStyle

Item {
    id: root
    property color contentColor: Appearance.colors.colOnSecondaryContainer
    property bool contentColorOverridden: false
    signal styleEditorRequested

    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    property bool isMaterial: BarStyle.isTinted(root.barAxes)
    readonly property real mediaMinWidth: BarWidgetDefaults.option("media", root.widgetEntry, "minWidth")
    readonly property real mediaMaxWidth: BarWidgetDefaults.option("media", root.widgetEntry, "maxWidth")
    readonly property bool showTitle: BarWidgetDefaults.option("media", root.widgetEntry, "showTitle")
    readonly property bool showArtist: BarWidgetDefaults.option("media", root.widgetEntry, "showArtist")
    readonly property bool showAlbumArt: BarWidgetDefaults.option("media", root.widgetEntry, "showAlbumArt")
    readonly property bool alwaysVisible: BarWidgetDefaults.option("media", root.widgetEntry, "alwaysVisible")
    readonly property bool compactMode: BarWidgetDefaults.option("media", root.widgetEntry, "compactMode")
    readonly property bool showVisualizer: BarWidgetDefaults.option("media", root.widgetEntry, "showVisualizer")
    readonly property bool showControls: BarWidgetDefaults.option("media", root.widgetEntry, "showControls")
    readonly property string scrollAction: BarWidgetDefaults.option("media", root.widgetEntry, "scrollAction")
    readonly property MprisPlayer activePlayer: {
        const preferred = Config.options.bar.m3.media.preferredPlayer.trim().toLowerCase();
        if (preferred.length === 0)
            return MprisController.activePlayer;
        const _ = MprisController.players.length;
        for (const p of MprisController.players) {
            if ((p.identity ?? "").toLowerCase().includes(preferred) || (p.desktopEntry ?? "").toLowerCase().includes(preferred))
                return p;
        }
        return MprisController.activePlayer;
    }

    readonly property string cleanedTitle: root.trackTitle.length > 0 ? root.trackTitle : Translation.tr("No media")
    readonly property string popupMode: Config.options?.media?.popupMode ?? "dock"
    property bool barMediaPopupVisible: false
    property bool railMediaPopupVisible: false
    property bool _railMediaPopupClosing: false

    readonly property string artUrl: MprisController.artUrlOf(activePlayer) ?? ""
    readonly property string trackTitle: MprisController.titleOf(activePlayer) ?? ""
    readonly property string trackArtist: MprisController.artistOf(activePlayer) ?? ""
    readonly property string artworkTransitionKey: `${activePlayer?.dbusName ?? ""}\u001f${activePlayer?.uniqueId ?? 0}\u001f${root.artUrl}`
    property bool isPlaying: activePlayer?.isPlaying ?? false
    property bool hasTrack: trackTitle.length > 0
    readonly property bool shouldShow: root.alwaysVisible || (Config.options?.bar?.m3?.media?.alwaysVisible ?? false) || root.hasTrack
    // BarGroup's group chrome keys off this, not Item.visible: `visible` is
    // effective visibility, so a collapsed group would mask the widget forever.
    readonly property bool barWidgetVisible: root.shouldShow
    // Probe surface (scripts/dev/probe-bar.sh): the D1 fill contract — the
    // material row must never paint wider than the widget's clamped box.
    readonly property bool probeMediaSurface: true
    readonly property real probeRowImplicitWidth: materialRow.implicitWidth
    readonly property real probeRowAssignedWidth: materialRow.width
    readonly property real probeWidgetWidth: root.width
    readonly property color mediaContainer: M3Palette.pillContainer("media")
    readonly property color mediaInk: root.contentColorOverridden ? root.contentColor : M3Palette.pillInk("media")
    readonly property color playContainer: root.isPlaying ? M3Palette.primary : M3Palette.surfaceContainerLow
    readonly property color playInk: ColorUtils.ensureReadable(root.isPlaying ? M3Palette.primaryForeground : M3Palette.surfaceForeground, root.playContainer, 4.5)
    // end4 hover semantics: playing mixes toward the hover layer (0.87),
    // paused jumps to the primary-container hover pair.
    readonly property color playHover: root.isPlaying ? ColorUtils.mix(M3Palette.primary, Appearance.colors.colLayer1Hover, 0.87) : M3Palette.primaryContainerHover
    readonly property color playActive: root.isPlaying ? ColorUtils.mix(M3Palette.primary, Appearance.colors.colLayer1Active, 0.7) : M3Palette.primaryContainerActive
    readonly property color transparentHover: ColorUtils.applyAlpha(root.mediaInk, 0.12)
    readonly property color transparentActive: ColorUtils.applyAlpha(root.mediaInk, 0.22)

    visible: root.shouldShow
    // D1: the pill content must respect the widget's clamped width. When a
    // compressed lane squeezes the widget below its implicit width the
    // material cluster used to keep its full implicit width centered on the
    // shrunken box (no fill, no elide, no clip), bleeding text out of both
    // pill ends. Clip is the last-resort guard for transient polish states.
    clip: true

    readonly property bool artDownloaded: artworkResolver.ready
    readonly property string displayedArtFilePath: artworkResolver.ready ? artworkResolver.displaySource : ""

    MediaArtworkResolver {
        id: artworkResolver
        sourceUrl: root.artUrl
        title: root.trackTitle
        artist: root.trackArtist
    }

    Layout.fillHeight: true
    // D4d flexible protocol (bar-config.md D4d): the overflow resolver's
    // shrink phase allots between naturalPrimarySize and minimumPrimarySize
    // BEFORE anything leaves the bar; allottedPrimarySize (-1 = none) is the
    // resolver's decision and clamps inside [min, max] exactly like a
    // natural width. The natural size is the UNCLAMPED row width — the
    // resolver must see the true want, not the already-clamped implicit.
    property real allottedPrimarySize: -1
    readonly property real naturalPrimarySize: !root.shouldShow ? 0 : root.vertical ? root.implicitHeight : Math.max(root.mediaMinWidth, (isMaterial ? materialRow.implicitWidth : rowLayout.implicitWidth + 8))
    readonly property real minimumPrimarySize: !root.shouldShow ? 0 : root.vertical ? root.implicitHeight : root.mediaMinWidth
    implicitWidth: !root.shouldShow ? 0 : vertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : Math.max(root.mediaMinWidth, Math.min((root.allottedPrimarySize > 0 ? root.allottedPrimarySize : (isMaterial ? materialRow.implicitWidth : rowLayout.implicitWidth + 8)), root.mediaMaxWidth))
    implicitHeight: vertical ? (isMaterial ? 32 : mediaCircProg.implicitHeight) : PersonalizationConfig.resolvedBarHeight(root.barAxes)

    Timer {
        running: activePlayer?.playbackState == MprisPlaybackState.Playing
        interval: Config.options?.resources?.updateInterval ?? 1000
        repeat: true
        onTriggered: activePlayer.positionChanged()
    }

    function toggleMediaSurface(): void {
        if (root.popupMode === "bar") {
            GlobalStates.mediaControlsOpen = false;
            root.barMediaPopupVisible = !root.barMediaPopupVisible;
        } else {
            root.barMediaPopupVisible = false;
            GlobalStates.mediaControlsOpen = !GlobalStates.mediaControlsOpen;
        }
    }

    onPopupModeChanged: {
        if (root.popupMode !== "bar")
            root.barMediaPopupVisible = false;
    }

    // Keep the same From bar contract as the stock/vertical bar. M3 owns the
    // anchor and chrome; BarMediaPopup remains the canonical player content.
    Loader {
        active: root.barMediaPopupVisible && root.popupMode === "bar"
        sourceComponent: PanelWindow {
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "quickshell:mediaBackdrop"

            MouseArea {
                anchors.fill: parent
                onClicked: root.barMediaPopupVisible = false
            }
        }
    }

    Loader {
        id: barMediaPopupLoader
        active: (root.barMediaPopupVisible || _closing) && root.popupMode === "bar"
        property bool _closing: false

        Connections {
            target: root
            function onBarMediaPopupVisibleChanged() {
                if (!root.barMediaPopupVisible) {
                    barMediaPopupLoader._closing = true;
                    closeTimer.restart();
                }
            }
        }

        Timer {
            id: closeTimer
            interval: Math.max(50, Appearance.animation.elementMoveFast.duration + 40)
            onTriggered: barMediaPopupLoader._closing = false
        }

        sourceComponent: PopupWindow {
            visible: true
            color: "transparent"
            anchor {
                window: root.QsWindow.window
                item: root
                edges: root.barAxes.position === "bottom" ? Edges.Top : root.barAxes.position === "top"
                                                                              ? Edges.Bottom :
                                                                                root.barAxes.position === "left"
                                                                                ? Edges.Right : Edges.Left
                gravity: root.barAxes.position === "bottom" ? Edges.Top : root.barAxes.position === "top"
                                                                                ? Edges.Bottom :
                                                                                  root.barAxes.position === "left"
                                                                                  ? Edges.Right : Edges.Left
            }
            implicitWidth: mediaPopupContent.width + Appearance.sizes.elevationMargin * 2
            implicitHeight: mediaPopupContent.height + Appearance.sizes.elevationMargin * 2

            BarMediaPopup {
                id: mediaPopupContent
                anchors.centerIn: parent
                onCloseRequested: root.barMediaPopupVisible = false
                property bool presented: false
                Component.onCompleted: Qt.callLater(() => {
                    mediaPopupContent.presented = root.barMediaPopupVisible;
                })
                Connections {
                    target: root
                    function onBarMediaPopupVisibleChanged() {
                        mediaPopupContent.presented = root.barMediaPopupVisible;
                    }
                }
                opacity: presented ? 1 : 0
                scale: presented ? 1 : 0.975
                transformOrigin: root.barAxes.position === "bottom" ? Item.Bottom : Item.Top
                Behavior on opacity {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Appearance.animation.elementMoveFast.duration
                        easing.type: Appearance.animation.elementMoveFast.type
                        easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                    }
                }
                Behavior on scale {
                    enabled: Appearance.animationsEnabled
                    NumberAnimation {
                        duration: Appearance.animation.elementMoveFast.duration
                        easing.type: Appearance.animation.elementMoveFast.type
                        easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                    }
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.MiddleButton | Qt.BackButton | Qt.ForwardButton | Qt.RightButton | Qt.LeftButton
        hoverEnabled: root.barAxes.hoverPopouts
        onPressed: event => {
            if (event.button === Qt.MiddleButton)
                activePlayer?.togglePlaying();
            else if (event.button === Qt.BackButton)
                MprisController.previousForPlayer(activePlayer);
            else if (event.button === Qt.ForwardButton || event.button === Qt.RightButton)
                MprisController.nextForPlayer(activePlayer);
            else if (event.button === Qt.LeftButton) {
                if (root.vertical) {
                    root._railMediaPopupClosing = false;
                    root.railMediaPopupVisible = !root.railMediaPopupVisible;
                    root.barMediaPopupVisible = false;
                } else {
                    root.toggleMediaSurface();
                }
            }
        }
        onEntered: {
            if (root.vertical && root.barAxes.hoverPopouts && root.activePlayer !== null)
                root.railMediaPopupVisible = true;
        }
        onExited: {
            if (root.vertical && root.barAxes.hoverPopouts)
                root.railMediaPopupVisible = false;
        }
        onPressAndHold: event => {
            if (event.button === Qt.RightButton)
                root.styleEditorRequested();
        }
        // D4b scrollAction axis: "volume" steps the default sink like the
        // bar edge scroll; "none" leaves the wheel to the lane.
        onWheel: wheel => {
            if (root.scrollAction !== "volume") {
                wheel.accepted = false;
                return;
            }
            VolumeService.setSinkVolume(VolumeService.sinkVolume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05));
            wheel.accepted = true;
        }
    }

    RailGrowthPopup {
        anchorItem: root
        contentComponent: railMediaPopupContent
        presented: root.railMediaPopupVisible || GlobalStates.railMediaPopupOpen
        closing: root._railMediaPopupClosing
        barAxes: root.barAxes
    }

    Component {
        id: railMediaPopupContent

        Item {
            implicitWidth: 340
            implicitHeight: 120

            BarMediaPopup {
                anchors.centerIn: parent
                onCloseRequested: root.railMediaPopupVisible = false
            }
        }
    }

    // Vertical default
    Loader {
        id: mediaCircProg
        active: root.vertical && !root.isMaterial
        visible: active
        anchors.centerIn: parent
        sourceComponent: CircularProgress {
            implicitSize: 20
            lineWidth: Appearance.rounding.unsharpen
            value: MprisController.lengthOf(root.activePlayer) > 0 ? MprisController.positionOf(root.activePlayer) / MprisController.lengthOf(root.activePlayer) : 0
            colPrimary: root.contentColor
            enableAnimation: false
            Item {
                anchors.centerIn: parent
                width: 20
                height: 20
                MaterialSymbol {
                    anchors.centerIn: parent
                    fill: 1
                    text: root.activePlayer?.isPlaying ? "pause" : "music_note"
                    iconSize: NexusStyle.font.bodyLarge * BarScale.iconFor(root.widgetBar, root.widgetEntry)
                    color: root.contentColor
                }
            }
        }
    }

    // Vertical Material
    Rectangle {
        visible: root.vertical && root.isMaterial
        anchors.centerIn: parent
        color: root.mediaContainer
        radius: root.widgetEntry?.overrides?.radius !== undefined ? Number(root.widgetEntry.overrides.radius) : Appearance.rounding.full
        implicitWidth: 32
        implicitHeight: 32

        MaterialSymbol {
            anchors.centerIn: parent
            fill: 1
            text: root.activePlayer?.isPlaying ? "pause" : "music_note"
            iconSize: NexusStyle.font.bodyLarge * BarScale.iconFor(root.widgetBar, root.widgetEntry)
            color: root.mediaInk
        }
    }

    // Horizontal default
    Loader {
        id: rowLayout
        active: !root.vertical && !root.isMaterial
        visible: active
        anchors.fill: parent
        sourceComponent: RowLayout {
            spacing: 4
            CircularProgress {
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: 3
                implicitSize: 20
                lineWidth: Appearance.rounding.unsharpen
                value: MprisController.lengthOf(root.activePlayer) > 0 ? MprisController.positionOf(root.activePlayer) / MprisController.lengthOf(root.activePlayer) : 0
                colPrimary: root.contentColorOverridden ? root.contentColor : Appearance.colors.colOnLayer1
                enableAnimation: false
                Item {
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    MaterialSymbol {
                        anchors.centerIn: parent
                        fill: 1
                        text: root.activePlayer?.isPlaying ? "pause" : "music_note"
                        iconSize: NexusStyle.font.bodyLarge * BarScale.iconFor(root.widgetBar, root.widgetEntry)
                        color: root.contentColorOverridden ? root.contentColor : Appearance.colors.colOnLayer1
                    }
                }
            }
            StyledText {
                visible: root.showTitle
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: true
                Layout.rightMargin: 0
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: NexusStyle.font.bodyMedium * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                elide: Text.ElideRight
                color: root.contentColorOverridden ? root.contentColor : Appearance.colors.colOnLayer1
                text: (!root.showArtist || (Config.options?.bar?.m3?.media?.onlyTitle ?? false)) ? root.cleanedTitle : `${root.cleanedTitle}${MprisController.artistOf(root.activePlayer) ? ' • ' + MprisController.artistOf(root.activePlayer) : ''}`
            }
        }
    }

    // Horizontal Material
    Loader {
        id: materialRow
        active: !root.vertical && root.isMaterial
        visible: active
        // Fill (not centerIn): the row adapts to the widget's clamped width
        // and the fillWidth texts elide into whatever space is left, matching
        // the non-material branch's contract. iNiR's formula stays the single
        // width authority (implicitWidth is unaffected by the assigned width).
        anchors.fill: parent
        sourceComponent: RowLayout {
            id: innerRow
            anchors.fill: parent
            spacing: 6

            // No player
            Loader {
                active: !root.hasTrack
                visible: active
                Layout.alignment: Qt.AlignVCenter
                sourceComponent: RowLayout {
                    spacing: 6

                    // Avatar
                    Rectangle {
                        id: avatarRect
                        implicitWidth: 26
                        implicitHeight: 26
                        radius: Appearance.rounding.full
                        color: M3Palette.primaryContainer
                        Layout.alignment: Qt.AlignVCenter

                        layer.enabled: true
                        layer.effect: OpacityMask {
                            maskSource: Rectangle {
                                width: avatarRect.width
                                height: avatarRect.height
                                radius: avatarRect.radius
                            }
                        }

                        Image {
                            id: avatarImage
                            anchors.fill: parent
                            // Upstream hardcoded ~/.face. iNiR already resolves
                            // the avatar across AccountsService and the two
                            // ricer paths, so use its primary source.
                            source: AvatarService.avatarUrl
                            sourceSize.width: avatarRect.width * 2
                            sourceSize.height: avatarRect.height * 2
                            fillMode: Image.PreserveAspectCrop
                            onStatusChanged: {
                                if (status === Image.Error)
                                    visible = false;
                            }
                        }

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "account_circle"
                            iconSize: NexusStyle.font.bodyLarge * BarScale.iconFor(root.widgetBar)
                            color: M3Palette.primaryContainerForeground
                            visible: avatarImage.status === Image.Error || avatarImage.status === Image.Null
                        }
                    }

                    ColumnLayout {
                        spacing: -3
                        Layout.alignment: Qt.AlignVCenter
                        Layout.topMargin: 2

                        StyledText {
                            text: SystemIdentityService.accountName
                            font.pixelSize: NexusStyle.font.bodySmall * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                            color: root.mediaInk
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            Layout.maximumWidth: 120
                        }

                        StyledText {
                            id: distroLabel
                            font.pixelSize: NexusStyle.font.bodySmall * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                            color: root.mediaInk
                            opacity: 0.7
                            elide: Text.ElideRight
                            Layout.rightMargin: 8
                            Layout.fillWidth: true
                            Layout.maximumWidth: 120
                            text: SystemIdentityService.distroName
                        }
                    }
                }
            }

            // Player
            Loader {
                active: root.hasTrack
                visible: active
                Layout.alignment: Qt.AlignVCenter
                sourceComponent: RowLayout {
                    spacing: 6

                    // Art
                    Rectangle {
                        id: artRect
                        visible: root.showAlbumArt
                        implicitWidth: 26
                        implicitHeight: 26
                        radius: Appearance.rounding.full
                        color: root.mediaContainer
                        Layout.alignment: Qt.AlignVCenter

                        // Rounded mask for the artwork. MediaCrossSlideImage
                        // clips its slide layers rectangle-only, so without this
                        // the cover renders square inside a rounded placeholder.
                        layer.enabled: true
                        layer.effect: OpacityMask {
                            maskSource: Rectangle {
                                width: artRect.width
                                height: artRect.height
                                radius: artRect.radius
                            }
                        }

                        MediaCrossSlideImage {
                            anchors.fill: parent
                            source: root.displayedArtFilePath
                            transitionKey: root.artworkTransitionKey
                            downloaded: root.artDownloaded
                            artRadius: artRect.radius
                            placeholderColor: root.mediaContainer
                            iconColor: root.mediaInk
                            iconSize: NexusStyle.font.bodyLarge * BarScale.iconFor(root.widgetBar)
                        }
                    }

                    // Title + Artist
                    ColumnLayout {
                        visible: !root.compactMode
                        spacing: -4
                        Layout.alignment: Qt.AlignVCenter
                        Layout.topMargin: 2

                        StyledText {
                            id: artistText
                            visible: root.showArtist && !(Config.options?.bar?.m3?.media?.onlyTitle ?? false) && root.trackArtist.length > 0
                            text: root.trackArtist
                            font.pixelSize: NexusStyle.font.bodySmall * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                            color: root.mediaInk
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            Layout.maximumWidth: 120
                            animateChange: true
                        }
                        StyledText {
                            id: titleText
                            readonly property bool titleOnly: !root.showArtist || (Config.options?.bar?.m3?.media?.onlyTitle ?? false)
                            Layout.topMargin: (titleOnly || root.trackArtist.length === 0) ? -13 : 0
                            text: root.trackTitle.length > 0 ? root.trackTitle : Translation.tr("No media")
                            font.pixelSize: titleOnly ? NexusStyle.font.bodyMedium * BarScale.fontFor(root.widgetBar, root.widgetEntry) : NexusStyle.font.bodySmall * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                            font.weight: titleOnly ? Font.Medium : Font.Normal
                            color: titleOnly ? root.mediaInk : (root.contentColorOverridden ? Qt.alpha(root.contentColor, 0.7) : ColorUtils.readableSubtext(root.mediaInk, root.mediaContainer, 0.72))
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            Layout.maximumWidth: 120
                            animateChange: true
                        }
                    }

                    // Play/Pause
                    RippleButton {
                        visible: root.showControls
                        implicitWidth: 40
                        implicitHeight: 23
                        buttonRadius: root.isPlaying ? Appearance.rounding.normal : 13
                        colBackground: root.playContainer
                        colBackgroundHover: root.playHover
                        colRipple: root.playActive
                        downAction: () => root.activePlayer?.togglePlaying()
                        contentItem: MaterialSymbol {
                            anchors.centerIn: parent
                            horizontalAlignment: Text.AlignHCenter
                            text: root.isPlaying ? "pause" : "play_arrow"
                            iconSize: NexusStyle.font.bodyLarge * BarScale.iconFor(root.widgetBar)
                            fill: 1
                            color: root.playInk
                        }
                    }

                    // Next
                    RippleButton {
                        visible: root.showControls
                        implicitWidth: 26
                        implicitHeight: 26
                        Layout.leftMargin: -4
                        Layout.rightMargin: -2
                        buttonRadius: 13
                        colBackground: "transparent"
                        colBackgroundHover: root.transparentHover
                        colRipple: root.transparentActive
                        downAction: () => MprisController.nextForPlayer(root.activePlayer)
                        altAction: () => MprisController.previousForPlayer(root.activePlayer)
                        contentItem: MaterialSymbol {
                            anchors.centerIn: parent
                            horizontalAlignment: Text.AlignHCenter
                            text: "skip_next"
                            iconSize: NexusStyle.font.bodyLarge * BarScale.iconFor(root.widgetBar)
                            fill: 1
                            color: root.mediaInk
                        }
                    }
                }
            }
        }
    }
}
