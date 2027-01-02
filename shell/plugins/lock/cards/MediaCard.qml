import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import ".."
import qs.commons
import qs.services
import qs.services.media
import qs.ui
import qs.ui.effects
import qs.commons.i18n
import qs.ui.m3 as M3

Rectangle {
    id: root

    property bool compact: false
    property var player: MediaService.active
    property bool hasMedia: player !== null
    property bool isPlaying: player && player.isPlaying
    property string artUrl: (player && player.trackArtUrl) ? player.trackArtUrl : ""
    property string title: (player && player.trackTitle) ? player.trackTitle : I18n.tr("No media")
    property string artist: (player && player.trackArtist) ? player.trackArtist : I18n.tr("Not playing")

    Layout.fillWidth: true
    implicitHeight: contentLayout.implicitHeight + LockMetrics.outerPadding * 2
    color: M3Tokens.color.m3surfaceContainer
    radius: LockMetrics.cardRadius
    clip: true
    layer.enabled: false

    Image {
        id: coverArt

        anchors.fill: parent
        source: root.artUrl
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: width
        sourceSize.height: height
        smooth: true
        visible: false
    }

    Rectangle {
        id: coverMask

        anchors.fill: parent
        visible: false
        layer.enabled: coverArt.status === Image.Ready

        gradient: Gradient {
            orientation: Gradient.Horizontal

            GradientStop {
                position: 0
                color: Qt.alpha(M3Tokens.color.m3scrim, 0.5)
            }

            GradientStop {
                position: 0.4
                color: Qt.alpha(M3Tokens.color.m3scrim, 0.2)
            }

            GradientStop {
                position: 0.8
                color: Qt.alpha(M3Tokens.color.m3scrim, 0)
            }
        }
    }

    MultiEffect {
        anchors.fill: parent
        source: coverArt
        maskEnabled: true
        maskSource: coverMask
        maskThresholdMin: 0.0
        maskSpreadAtMin: 1.0
        opacity: coverArt.status === Image.Ready ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            M3.EffectsAnim {
                speed: M3Motion.slow
            }
        }
    }

    Item {
        anchors.fill: parent
        visible: root.hasMedia && coverArt.status !== Image.Ready

        Text {
            anchors.centerIn: parent
            text: "music_note"
            renderType: M3Tokens.font.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
            font.hintingPreference: Font.PreferNoHinting
            color: M3Tokens.color.m3onSurfaceVariant
            font.family: M3Tokens.font.iconRounded
            font.pixelSize: M3Tokens.size.iconXL
            opacity: 0.2
        }
    }

    ColumnLayout {
        id: contentLayout

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: LockMetrics.outerPadding
        spacing: 0

        M3.Label {
            Layout.topMargin: root.compact ? 0 : M3Tokens.spacing.medium
            Layout.bottomMargin: root.compact ? M3Tokens.spacing.small : M3Tokens.spacing.medium
            visible: !root.compact
            role: "bodyLarge"
            emphasized: true
            fontKind: "numeric"
            text: I18n.tr("Now playing")
            color: M3Tokens.color.m3onSurfaceVariant
            elide: Text.ElideRight
        }

        M3.Label {
            Layout.fillWidth: true
            role: "headlineSmall"
            fontKind: "numeric"
            text: root.artist
            color: M3Tokens.color.m3primary
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }

        M3.Label {
            Layout.fillWidth: true
            role: "titleLarge"
            fontKind: "numeric"
            text: root.title
            color: M3Tokens.color.m3onSurface
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: root.compact ? M3Tokens.spacing.small : M3Tokens.spacing.extraLarge
            spacing: LockMetrics.outerPadding

            PlayerControl {
                icon: "skip_previous"
                canUse: root.hasMedia
                onClicked: {
                    if (root.player)
                        root.player.previous();
                }
            }

            PlayPauseButton {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: implicitHeight
                enabled: root.hasMedia
                opacity: enabled ? 1 : 0.45
                isPlaying: root.isPlaying
                playingBg: M3Tokens.color.m3primary
                playingFg: M3Tokens.color.m3onPrimary
                pausedBg: M3Tokens.color.m3primaryContainer
                pausedFg: M3Tokens.color.m3onPrimaryContainer
                stateLayerPlaying: M3Tokens.color.m3onPrimary
                stateLayerPaused: M3Tokens.color.m3onPrimaryContainer
                buttonSize: 64
                iconSize: 31
                iconFontFamily: M3Tokens.font.iconRounded
                morphExpandWidth: LockMetrics.outerPadding
                morphPressWidth: LockMetrics.outerPadding * 2
                morphPlayingRadius: M3Tokens.shape.large
                morphPressRadius: M3Tokens.shape.large
                onClicked: {
                    if (root.player)
                        root.player.togglePlaying();
                }
            }

            PlayerControl {
                icon: "skip_next"
                canUse: root.hasMedia
                onClicked: {
                    if (root.player)
                        root.player.next();
                }
            }
        }
    }

    layer.effect: RoundedMaskEffect {
        radius: root.radius
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
    }

    component PlayerControl: Rectangle {
        id: control

        property string icon: ""
        property bool active: false
        property bool canUse: true
        property color activeColor: M3Tokens.color.m3secondary
        property color activeContentColor: M3Tokens.color.m3onSecondary
        property color inactiveColor: M3Tokens.color.m3secondaryContainer
        property color inactiveContentColor: M3Tokens.color.m3onSecondaryContainer
        readonly property int baseWidth: 69
        readonly property int baseHeight: 59
        readonly property int iconBoxSize: M3Tokens.size.controlS

        signal clicked

        Layout.preferredWidth: baseWidth + (active ? LockMetrics.outerPadding : 0)
        implicitWidth: baseWidth
        implicitHeight: baseHeight
        color: control.active ? control.activeColor : control.inactiveColor
        radius: control.active || controlState.pressed ? M3Tokens.shape.large : Math.min(implicitWidth, implicitHeight) / 2
        opacity: canUse ? 1 : 0.45

        M3.StateLayer {
            id: controlStateLayer

            anchors.fill: parent
            enabled: control.canUse
            radius: parent.radius
            showFocusRing: false
            hovered: controlState.containsMouse
            pressed: controlState.pressed
            color: control.active ? control.activeContentColor : control.inactiveContentColor
        }

        Text {
            id: controlIcon

            renderType: M3Tokens.font.renderType === Text.CurveRendering ? Text.CurveRendering : Text.NativeRendering
            font.hintingPreference: Font.PreferNoHinting
            width: control.iconBoxSize
            height: control.iconBoxSize
            anchors.centerIn: parent
            text: control.icon
            color: control.active ? control.activeContentColor : control.inactiveContentColor
            font.family: M3Tokens.font.iconRounded
            font.pixelSize: M3Tokens.size.iconL
            font.weight: 500
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        MouseArea {
            id: controlState

            anchors.fill: parent
            enabled: control.canUse
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => controlStateLayer.startRipple(mouse.x, mouse.y)
            onReleased: controlStateLayer.finishRipple()
            onCanceled: controlStateLayer.clearRipple()
            onClicked: control.clicked()
        }

        Behavior on Layout.preferredWidth {
            M3.SpatialAnim {
                speed: M3Motion.fast
            }
        }

        Behavior on radius {
            M3.SpatialAnim {
                speed: M3Motion.fast
            }
        }

        Behavior on color {
            M3.ColorAnim {
                speed: M3Motion.normal
            }
        }
    }
}
