pragma ComponentBehavior: Bound
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.media
import qs.services.shell
import qs.services.system
import qs.ui
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Wayland
import "../../common"
import "../../host"
import "../../host/BarPalette.js" as BarPalette
import qs.ui.m3 as M3
import "../../components"
import qs.services.bar

// Pure media widget content. Outer capsule background, padding, and StateLayer
// hover belong exclusively to BarCapsule; all visual options (album art,
// progress ring, controls, artistFirst, idleMode) work identically with or
// without M3 tinting.
Item {
    id: root

    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"

    readonly property string layoutStyle: String(BarWidgetDefaults.option("media", root.widgetEntry, "layoutStyle") || "stacked")
    readonly property bool isStacked: root.layoutStyle !== "inline"
    readonly property real mediaMinWidth: BarWidgetDefaults.option("media", root.widgetEntry, "minWidth")
    readonly property real mediaMaxWidth: BarWidgetDefaults.option("media", root.widgetEntry, "maxWidth")
    readonly property bool showTitle: BarWidgetDefaults.option("media", root.widgetEntry, "showTitle") !== false
    readonly property bool showArtist: BarWidgetDefaults.option("media", root.widgetEntry, "showArtist") !== false
    readonly property bool artistFirst: BarWidgetDefaults.option("media", root.widgetEntry, "artistFirst") === true
    readonly property bool showAlbumArt: BarWidgetDefaults.option("media", root.widgetEntry, "showAlbumArt") !== false
    readonly property bool hasCustomArtSize: !!(root.widgetEntry && root.widgetEntry.overrides && root.widgetEntry.overrides.artSize !== undefined)
    readonly property real artSize: Math.max(16, root.hasCustomArtSize ? Number(root.widgetEntry.overrides.artSize) : (root.isStacked ? 26 : (Number(BarWidgetDefaults.option("media", root.widgetEntry, "artSize")) || 22)))
    readonly property bool showProgressRing: BarWidgetDefaults.option("media", root.widgetEntry, "showProgressRing") === true
    readonly property string idleMode: String(BarWidgetDefaults.option("media", root.widgetEntry, "idleMode") || "hide")
    readonly property bool alwaysVisible: BarWidgetDefaults.option("media", root.widgetEntry, "alwaysVisible") === true
    readonly property bool compactMode: BarWidgetDefaults.option("media", root.widgetEntry, "compactMode") === true
    readonly property bool showControls: BarWidgetDefaults.option("media", root.widgetEntry, "showControls") !== false
    readonly property string scrollAction: String(BarWidgetDefaults.option("media", root.widgetEntry, "scrollAction") || "none")

    readonly property MprisPlayer activePlayer: MprisController.barActivePlayer

    readonly property string popupMode: String(BarWidgetDefaults.option("media", root.widgetEntry, "popupMode") || "dock")
    property bool barMediaPopupVisible: false

    readonly property string artUrl: MprisController.artUrlOf(root.activePlayer) ?? ""
    readonly property string trackTitle: MprisController.titleOf(root.activePlayer) ?? ""
    readonly property string trackArtist: MprisController.artistOf(root.activePlayer) ?? ""
    readonly property string artworkTransitionKey: `${root.activePlayer?.dbusName ?? ""}\u001f${root.activePlayer?.uniqueId ?? 0}\u001f${root.artUrl}`
    readonly property bool isPlaying: root.activePlayer?.isPlaying ?? false
    readonly property bool hasTrack: root.trackTitle.length > 0
    readonly property bool shouldShow: root.idleMode !== "hide" || root.alwaysVisible || root.hasTrack
    readonly property bool barWidgetVisible: root.shouldShow
    readonly property bool hasContent: root.shouldShow

    onShouldShowChanged: {
        if (!root.shouldShow)
            root.barMediaPopupVisible = false;
    }

    // Probe telemetry contract preserved cleanly.
    readonly property bool probeMediaSurface: true
    readonly property real probeRowImplicitWidth: horizRow.implicitWidth
    readonly property real probeRowAssignedWidth: horizRow.width
    readonly property real probeWidgetWidth: root.width

    readonly property color mediaContainer: BarPalette.pillContainer("media", M3Tokens.color)
    readonly property color mediaInk: root.contentColor
    readonly property color playContainer: root.isPlaying ? M3Tokens.color.m3primary : M3Tokens.color.m3surfaceContainerLow
    readonly property color playInk: ColorUtils.ensureReadable(root.isPlaying ? M3Tokens.color.m3onPrimary : M3Tokens.color.m3onSurface, root.playContainer, 4.5)
    readonly property color playHover: ColorUtils.mix(root.playContainer, root.playInk, 1 - M3Tokens.stateOpacity.hover)
    readonly property color playActive: ColorUtils.mix(root.playContainer, root.playInk, 1 - M3Tokens.stateOpacity.pressed)
    readonly property color transparentHover: ColorUtils.applyAlpha(root.mediaInk, 0.12)
    readonly property color transparentActive: ColorUtils.applyAlpha(root.mediaInk, 0.22)

    readonly property real trackProgress: {
        const len = MprisController.lengthOf(root.activePlayer);
        if (!(len > 0))
            return 0;
        return Math.max(0, Math.min(1, MprisController.positionOf(root.activePlayer) / len));
    }

    MediaArtworkResolver {
        id: artworkResolver
        sourceUrl: root.artUrl
        title: root.trackTitle
        artist: root.trackArtist
    }

    readonly property bool artDownloaded: artworkResolver.ready
    readonly property string displayedArtFilePath: artworkResolver.ready ? artworkResolver.displaySource : ""

    Timer {
        running: root.isPlaying && (root.showProgressRing || root.vertical)
        interval: 1000
        repeat: true
        onTriggered: {
            if (root.activePlayer)
                root.activePlayer.positionChanged();
        }
    }

    property real allottedPrimarySize: -1
    readonly property real contentNaturalW: Math.max(root.mediaMinWidth, horizRow.implicitWidth)
    readonly property real naturalPrimarySize: !root.shouldShow ? 0 : (root.vertical ? root.implicitHeight : Math.min(root.mediaMaxWidth, root.contentNaturalW))
    readonly property real minimumPrimarySize: !root.shouldShow ? 0 : (root.vertical ? root.implicitHeight : root.mediaMinWidth)

    function toggleMediaSurface(): void {
        if (root.popupMode === "bar") {
            GlobalStates.mediaControlsOpen = false;
            root.barMediaPopupVisible = !root.barMediaPopupVisible;
        } else {
            root.barMediaPopupVisible = false;
            const screenName = root.QsWindow.window?.screen?.name ?? "";
            if (!ActionGateway.requestSidebarToggleOnScreen("quicksettings", screenName))
                ActionGateway.requestSidebarToggle("quicksettings");
        }
    }

    onPopupModeChanged: {
        if (root.popupMode !== "bar")
            root.barMediaPopupVisible = false;
    }

    Loader {
        active: root.barMediaPopupVisible && root.popupMode === "bar" && CompositorDriver.available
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

    StyledPopup {
        id: barMediaPopup
        widgetBar: root.widgetBar
        hoverTarget: root
        hoverActivates: false
        pinnedOpen: root.barMediaPopupVisible
        onRequestClose: root.barMediaPopupVisible = false

        Item {
            id: popupCardHost
            implicitWidth: popupCard.implicitWidth
            implicitHeight: popupCard.implicitHeight
            BarMediaPopup {
                id: popupCard
                player: root.activePlayer
                anchors.centerIn: parent
                presented: true
                onCloseRequested: root.barMediaPopupVisible = false
            }
        }
    }

    visible: root.shouldShow
    Layout.alignment: Qt.AlignVCenter
    implicitWidth: !root.shouldShow ? 0 : (root.vertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : Math.min(root.mediaMaxWidth, root.allottedPrimarySize > 0 ? Math.min(root.allottedPrimarySize, Math.max(root.minimumPrimarySize, horizRow.implicitWidth)) : Math.max(root.mediaMinWidth, horizRow.implicitWidth)))
    implicitHeight: !root.shouldShow ? 0 : (root.vertical ? Math.max(24, vertCircle.implicitHeight) : Math.max(22, horizRow.implicitHeight))

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.MiddleButton | Qt.BackButton | Qt.ForwardButton | Qt.LeftButton
        onPressed: event => {
            if (event.button === Qt.MiddleButton)
                root.activePlayer?.togglePlaying();
            else if (event.button === Qt.BackButton)
                MprisController.previousForPlayer(root.activePlayer);
            else if (event.button === Qt.ForwardButton)
                MprisController.nextForPlayer(root.activePlayer);
            else if (event.button === Qt.LeftButton)
                root.toggleMediaSurface();
        }
        onWheel: wheel => {
            if (root.scrollAction !== "volume") {
                wheel.accepted = false;
                return;
            }
            VolumeService.setSinkVolume(VolumeService.sinkVolume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05));
            wheel.accepted = true;
        }
    }

    // Vertical rail circular indicator + optional art.
    Item {
        id: vertCircle
        visible: root.vertical
        anchors.centerIn: parent
        implicitWidth: 26
        implicitHeight: 26

        Loader {
            anchors.centerIn: parent
            active: root.vertical
            sourceComponent: Component {
                CircularProgress {
                    lineWidth: 2
                    value: root.trackProgress
                    implicitSize: 24
                    colSecondary: Appearance.colors.colSecondaryContainer
                    colPrimary: Appearance.m3colors.m3primary
                }
            }
        }

        MaterialSymbol {
            anchors.centerIn: parent
            fill: 1
            text: "music_note"
            iconSize: M3Tokens.type.baseline.bodySmall.size * BarScale.iconFor(root.widgetBar, root.widgetEntry)
            color: root.mediaInk
        }
    }

    // Unified horizontal bar row.
    RowLayout {
        id: horizRow
        visible: !root.vertical
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 6

        // Idle Avatar branch (explicit idleMode === "avatar").
        RowLayout {
            visible: !root.hasTrack && root.idleMode === "avatar"
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                id: avatarRect
                implicitWidth: root.artSize
                implicitHeight: root.artSize
                radius: height / 2
                color: M3Tokens.color.m3primaryContainer
                Layout.alignment: Qt.AlignVCenter
                layer.enabled: root.idleMode === "avatar" && avatarImg.status === Image.Ready
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: avatarRect.width
                        height: avatarRect.height
                        radius: avatarRect.radius
                    }
                }

                Image {
                    id: avatarImg
                    anchors.fill: parent
                    source: root.idleMode === "avatar" ? AvatarService.avatarUrl : ""
                    sourceSize.width: Math.max(1, Math.ceil(avatarRect.width * Screen.devicePixelRatio))
                    sourceSize.height: Math.max(1, Math.ceil(avatarRect.height * Screen.devicePixelRatio))
                    asynchronous: true
                    cache: false
                    fillMode: Image.PreserveAspectCrop
                    onStatusChanged: {
                        if (status === Image.Error)
                            visible = false;
                    }
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "account_circle"
                    iconSize: Math.round(root.artSize * 0.72) * BarScale.iconFor(root.widgetBar, root.widgetEntry)
                    color: M3Tokens.color.m3onPrimaryContainer
                    visible: avatarImg.status === Image.Error || avatarImg.status === Image.Null
                }
            }

            ColumnLayout {
                visible: !root.compactMode
                readonly property bool hasSubLine: root.isStacked && SystemIdentityService.distroName !== ""
                spacing: root.isStacked ? -3 : 0
                Layout.topMargin: root.isStacked ? 2 : 0
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: true
                Layout.maximumWidth: root.isStacked ? 120 : 10000

                StyledText {
                    Layout.fillWidth: true
                    text: root.isStacked ? SystemIdentityService.accountName : (SystemIdentityService.accountName || SystemIdentityService.distroName)
                    font.pixelSize: M3Tokens.type.baseline.bodySmall.size * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                    font.family: BarScale.fontFamilyFor(root.widgetBar, root.widgetEntry)
                    font.weight: BarScale.fontWeightFor(root.widgetBar, root.widgetEntry)
                    color: root.mediaInk
                    elide: Text.ElideRight
                }

                StyledText {
                    visible: parent.hasSubLine
                    Layout.fillWidth: true
                    text: SystemIdentityService.distroName
                    font.pixelSize: M3Tokens.type.baseline.bodySmall.size * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                    font.family: BarScale.fontFamilyFor(root.widgetBar, root.widgetEntry)
                    font.weight: BarScale.fontWeightFor(root.widgetBar, root.widgetEntry)
                    color: root.mediaInk
                    opacity: 0.7
                    elide: Text.ElideRight
                }
            }
        }

        // Idle placeholder branch (idleMode === "placeholder" or alwaysVisible).
        RowLayout {
            visible: !root.hasTrack && root.idleMode !== "avatar"
            Layout.fillWidth: true
            spacing: 6

            MaterialSymbol {
                text: "music_note"
                iconSize: 16 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
                color: root.mediaInk
                Layout.alignment: Qt.AlignVCenter
            }

            StyledText {
                visible: !root.compactMode
                Layout.fillWidth: true
                text: I18n.tr("No media")
                font.pixelSize: M3Tokens.type.baseline.bodySmall.size * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                font.family: BarScale.fontFamilyFor(root.widgetBar, root.widgetEntry)
                font.weight: BarScale.fontWeightFor(root.widgetBar, root.widgetEntry)
                color: root.mediaInk
                elide: Text.ElideRight
            }
        }

        // Active track branch: art / progress ring + title/artist + optional controls.
        RowLayout {
            visible: root.hasTrack
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6

            Item {
                id: artSlot
                visible: root.showAlbumArt || root.showProgressRing || root.compactMode
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: root.isStacked ? -1 : 0
                implicitWidth: root.artSize
                implicitHeight: root.artSize

                Rectangle {
                    id: artRect
                    anchors.centerIn: parent
                    width: root.showProgressRing ? Math.max(14, root.artSize - 4) : root.artSize
                    height: width
                    radius: width / 2
                    color: ColorUtils.transparentize(root.mediaContainer, 0.5)
                    visible: root.showAlbumArt
                    layer.enabled: root.showAlbumArt && root.visible
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: artRect.width
                            height: artRect.height
                            radius: artRect.radius
                        }
                    }

                    MediaCrossSlideImage {
                        anchors.fill: parent
                        source: root.showAlbumArt ? root.displayedArtFilePath : ""
                        transitionKey: root.artworkTransitionKey
                        downloaded: root.artDownloaded
                        artRadius: artRect.radius
                        placeholderColor: root.mediaContainer
                        iconColor: root.mediaInk
                        iconSize: Math.round(root.artSize * 0.65) * BarScale.iconFor(root.widgetBar, root.widgetEntry)
                    }
                }

                MaterialSymbol {
                    visible: !root.showAlbumArt && (root.compactMode || root.showProgressRing)
                    anchors.centerIn: parent
                    text: root.isPlaying ? "pause" : "play_arrow"
                    iconSize: 15 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
                    fill: 1
                    color: root.mediaInk
                }

                Loader {
                    anchors.centerIn: parent
                    active: root.showProgressRing
                    sourceComponent: Component {
                        CircularProgress {
                            lineWidth: 2
                            value: root.trackProgress
                            implicitSize: root.artSize
                            colSecondary: ColorUtils.transparentize(root.mediaInk, 0.25)
                            colPrimary: Appearance.colors.colPrimary
                        }
                    }
                }
            }

            Item {
                id: trackLabelSlot
                visible: !root.compactMode && !root.isStacked && (root.showTitle || root.showArtist)
                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitWidth: trackLabel.implicitWidth
                implicitHeight: Math.max(artSlot.implicitHeight, trackLabel.implicitHeight)

                StyledText {
                    id: trackLabel
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    font.pixelSize: Math.round(M3Tokens.type.baseline.bodyMedium.size * 0.93 * BarScale.fontFor(root.widgetBar, root.widgetEntry))
                    font.family: BarScale.fontFamilyFor(root.widgetBar, root.widgetEntry)
                    font.weight: BarScale.fontWeightFor(root.widgetBar, root.widgetEntry, Font.Medium)
                    color: root.mediaInk
                    text: {
                        const t = root.showTitle ? root.trackTitle : "";
                        const a = (root.showArtist && root.trackArtist.length > 0) ? root.trackArtist : "";
                        if (t && a)
                            return root.artistFirst ? (a + " - " + t) : (t + " - " + a);
                        return t || a || I18n.tr("No media");
                    }
                }
            }

            ColumnLayout {
                id: stackedTrackCol
                visible: !root.compactMode && root.isStacked && (root.showTitle || root.showArtist)
                readonly property bool hasArtist: root.showArtist && root.trackArtist.length > 0
                readonly property bool hasBoth: root.showTitle && stackedTrackCol.hasArtist
                readonly property real stackedPx: M3Tokens.type.baseline.bodySmall.size * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                readonly property real soloPx: Math.round(M3Tokens.type.baseline.bodyMedium.size * 0.93 * BarScale.fontFor(root.widgetBar, root.widgetEntry))
                readonly property color subInk: root.contentColorOverridden ? Qt.alpha(root.contentColor, 0.7) : ColorUtils.readableSubtext(root.mediaInk, root.mediaContainer, 0.72)
                spacing: -4
                Layout.topMargin: stackedTrackCol.hasBoth ? 2 : 0
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: true
                Layout.maximumWidth: 120

                StyledText {
                    visible: stackedTrackCol.hasBoth
                    Layout.fillWidth: true
                    Layout.maximumWidth: 120
                    text: root.artistFirst ? root.trackArtist : root.trackTitle
                    font.pixelSize: stackedTrackCol.stackedPx
                    font.family: BarScale.fontFamilyFor(root.widgetBar, root.widgetEntry)
                    font.weight: BarScale.fontWeightFor(root.widgetBar, root.widgetEntry)
                    color: root.mediaInk
                    elide: Text.ElideRight
                    animateChange: true
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.maximumWidth: 120
                    text: {
                        if (stackedTrackCol.hasBoth)
                            return root.artistFirst ? root.trackTitle : root.trackArtist;
                        if (root.showTitle)
                            return root.trackTitle.length > 0 ? root.trackTitle : I18n.tr("No media");
                        return root.trackArtist || I18n.tr("No media");
                    }
                    font.pixelSize: stackedTrackCol.hasBoth ? stackedTrackCol.stackedPx : stackedTrackCol.soloPx
                    font.family: BarScale.fontFamilyFor(root.widgetBar, root.widgetEntry)
                    font.weight: BarScale.fontWeightFor(root.widgetBar, root.widgetEntry, stackedTrackCol.hasBoth ? Font.Normal : Font.Medium)
                    color: stackedTrackCol.hasBoth ? stackedTrackCol.subInk : root.mediaInk
                    elide: Text.ElideRight
                    animateChange: true
                }
            }

            M3.Surface {
                id: playBtn
                visible: root.showControls
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: root.isStacked ? 40 : 22
                implicitHeight: root.isStacked ? 23 : 22
                radius: root.isStacked ? (root.isPlaying ? M3Tokens.shape.small : 13) : 11
                surfaceColor: root.playContainer
                animateRadius: false

                HoverHandler { id: playHover }
                M3.StateLayer {
                    anchors.fill: parent
                    hovered: playHover.hovered
                    color: root.playInk
                    radius: playBtn.radius
                }
                TapHandler {
                    onTapped: root.activePlayer?.togglePlaying()
                }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.isPlaying ? "pause" : "play_arrow"
                    iconSize: (root.isStacked ? M3Tokens.type.baseline.bodyLarge.size : 14) * BarScale.iconFor(root.widgetBar, root.widgetEntry)
                    fill: 1
                    color: root.playInk
                }
            }

            M3.Surface {
                id: nextBtn
                visible: root.showControls
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: root.isStacked ? 26 : 22
                implicitHeight: root.isStacked ? 26 : 22
                Layout.leftMargin: root.isStacked ? -4 : 0
                Layout.rightMargin: root.isStacked ? -2 : 0
                radius: root.isStacked ? 13 : 11
                surfaceColor: "transparent"
                animateRadius: false

                HoverHandler { id: nextHover }
                M3.StateLayer {
                    anchors.fill: parent
                    hovered: nextHover.hovered
                    color: root.mediaInk
                    radius: nextBtn.radius
                }
                TapHandler {
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onTapped: (_pt, button) => {
                        if (button === Qt.RightButton)
                            MprisController.previousForPlayer(root.activePlayer);
                        else
                            MprisController.nextForPlayer(root.activePlayer);
                    }
                }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "skip_next"
                    iconSize: (root.isStacked ? M3Tokens.type.baseline.bodyLarge.size : 14) * BarScale.iconFor(root.widgetBar, root.widgetEntry)
                    fill: 1
                    color: root.mediaInk
                }
            }
        }
    }
}
