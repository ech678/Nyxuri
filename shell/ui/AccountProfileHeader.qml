pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import QtQuick.Effects
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

Rectangle {
    id: root

    property string wallpaperPath: ""
    property string previewWallpaperPath: ""
    property Component wallpaperComponent
    property bool wallpaperIsImage: false
    property bool colorWallpaper: false
    property string avatarUrl: ""
    property string fallbackAvatarUrl: ""
    property string accountIdentity: ""
    property string distroId: "linux"
    property string distroName: "Linux"
    property string uptimeText: ""
    property bool showNetworkStatus: false
    property string networkIconName: "wifi_off"
    property string networkStatusText: ""
    property string networkStatusDetail: ""
    property string avatarActionLabel: I18n.tr("Change avatar")
    property real coverHeight: Math.max(150, Math.min(220, width * 0.23))
    property real profileAreaHeight: 120
    property real avatarSize: 104
    property real avatarCoverFraction: 0.42

    signal bannerFileActivated
    signal bannerColorActivated
    signal bannerCleared

    signal avatarActivated
    signal networkActivated

    property color surfaceColor: Appearance.m3colors.m3surfaceContainerHigh
    readonly property color profileSurfaceColor: surfaceColor

    function distroLogo() {
        const logos = {
            "arch": "󰣇",
            "archlinux": "󰣇",
            "cachyos": "󰣇",
            "endeavouros": "",
            "manjaro": "",
            "fedora": "",
            "ubuntu": "",
            "debian": "",
            "opensuse": "",
            "nixos": "",
            "gentoo": "",
            "void": "",
            "alpine": ""
        };
        return logos[String(root.distroId || "").toLowerCase()] || "";
    }

    implicitHeight: coverHeight + profileAreaHeight
    radius: Appearance.rounding.extraLarge
    color: profileSurfaceColor
    antialiasing: true
    clip: true

    Rectangle {
        id: cover

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.coverHeight
        topLeftRadius: root.radius
        topRightRadius: root.radius
        color: root.colorWallpaper ? root.wallpaperPath : Appearance.m3colors.m3surfaceContainerHighest

        gradient: !root.wallpaperIsImage && !root.colorWallpaper ? fallbackGradient : null

        Gradient {
            id: fallbackGradient
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.7)
            }
            GradientStop {
                position: 1
                color: Appearance.colors.colLayer1
            }
        }

        Item {
            id: wallpaperImage
            anchors.fill: parent
            // Keep the image subtree visible to Qt's scene graph. The layer
            // applies the mask directly, including after palette-to-image changes.
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: coverMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
            opacity: ready ? 1 : 0
            Behavior on opacity {
                M3.EffectsAnim {
                    speed: M3Motion.normal
                }
            }
            readonly property bool ready: coverLoader.item !== null && coverLoader.item.ready === true

            Loader {
                id: coverLoader
                anchors.fill: parent
                sourceComponent: root.wallpaperComponent
            }
        }

        Rectangle {
            id: coverMask

            anchors.fill: parent
            topLeftRadius: root.radius
            topRightRadius: root.radius
            color: "black"
            visible: false
            layer.enabled: true
        }

        Rectangle {
            anchors.fill: parent
            topLeftRadius: root.radius
            topRightRadius: root.radius
            color: Appearance.applyAlpha(Appearance.colors.colPrimary, 0.08)
        }
        WallpaperActions {
            anchors.fill: parent
            topRadius: root.radius
            bottomRadius: 0
            fileTooltip: I18n.tr("Choose banner image")
            clearTooltip: I18n.tr("Reset to desktop wallpaper")
            onChooseFile: root.bannerFileActivated()
            onChooseColor: root.bannerColorActivated()
            onClearWallpaper: root.bannerCleared()
        }
    }

    Rectangle {
        id: avatarFrame
        x: Appearance.spacing.panelPadding
        y: root.coverHeight - root.avatarSize * root.avatarCoverFraction
        z: 2
        width: root.avatarSize
        height: root.avatarSize
        radius: Appearance.rounding.full
        color: "transparent"

        Rectangle {
            id: avatarSurface

            anchors.fill: parent
            radius: Appearance.rounding.full
            color: Appearance.colors.colSurfaceContainerHigh
            border.color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.4)
            border.width: 2

            Image {
                id: fallbackAvatar
                anchors.fill: parent
                anchors.margins: avatarSurface.border.width
                source: root.fallbackAvatarUrl
                sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                visible: false
            }

            Image {
                id: profileAvatar
                anchors.fill: parent
                anchors.margins: avatarSurface.border.width
                source: root.avatarUrl
                sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                visible: false
            }

            Rectangle {
                id: avatarMask
                anchors.fill: parent
                anchors.margins: avatarSurface.border.width
                radius: Appearance.rounding.full
                visible: false
                layer.enabled: true
            }

            MultiEffect {
                anchors.fill: parent
                anchors.margins: avatarSurface.border.width
                source: profileAvatar.status === Image.Ready ? profileAvatar : fallbackAvatar
                maskEnabled: true
                maskSource: avatarMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
                visible: profileAvatar.status === Image.Ready || fallbackAvatar.status === Image.Ready
            }

            MaterialSymbol {
                anchors.centerIn: parent
                visible: profileAvatar.status !== Image.Ready && fallbackAvatar.status !== Image.Ready
                text: "account_circle"
                iconSize: 42
                color: Appearance.colors.colPrimary
            }

            Rectangle {
                anchors.fill: parent
                radius: Appearance.rounding.full
                color: Appearance.applyAlpha(Appearance.m3colors.m3scrim, 0.68)
                opacity: avatarButton.pointerHovered ? 1 : 0

                Behavior on opacity {
                    M3.EffectsAnim {
                        speed: M3Motion.fast
                    }
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "edit"
                    iconSize: 28
                    fill: 1
                    color: Appearance.colors.colOnImage
                }
            }
        }

        M3.StateLayer {
            id: avatarState

            anchors.fill: parent
            radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            color: Appearance.colors.colOnImage
            hovered: avatarButton.containsMouse
            pressed: avatarButton.pressed
            focused: avatarButton.activeFocus
        }

        MouseArea {
            id: avatarButton

            readonly property bool pointerHovered: containsMouse

            anchors.fill: parent
            activeFocusOnTab: true
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            Accessible.role: Accessible.Button
            Accessible.name: root.avatarActionLabel
            Accessible.onPressAction: root.avatarActivated()
            onPressed: mouse => avatarState.startRipple(mouse.x, mouse.y)
            onReleased: avatarState.finishRipple()
            onCanceled: avatarState.clearRipple()
            onClicked: {
                focus = false;
                root.avatarActivated();
            }
        }
    }

    RowLayout {
        id: profileDetails

        anchors.left: avatarFrame.right
        anchors.leftMargin: Appearance.spacing.large
        anchors.right: parent.right
        anchors.rightMargin: Appearance.spacing.large
        anchors.top: cover.bottom
        height: root.profileAreaHeight
        spacing: Appearance.spacing.large

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: Appearance.spacing.xSmall

            StyledText {
                Layout.fillWidth: true
                text: root.accountIdentity
                color: Appearance.colors.colOnSurface
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.titleLarge
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.small

                StyledText {
                    text: root.distroLogo()
                    color: Appearance.colors.colPrimary
                    font.family: Fonts.numeric
                    font.pixelSize: NexusStyle.font.bodyLarge
                }

                StyledText {
                    Layout.minimumWidth: 0
                    Layout.maximumWidth: Math.max(0, profileDetails.width * 0.32)
                    text: root.distroName
                    color: Appearance.colors.colOnSurfaceVariant
                    font.family: Fonts.ui
                    font.pixelSize: NexusStyle.font.bodyMedium
                    elide: Text.ElideRight
                }

                MaterialSymbol {
                    text: "schedule"
                    iconSize: 18
                    color: Appearance.colors.colOnSurfaceVariant
                }

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Up for %1").arg(root.uptimeText)
                    color: Appearance.colors.colOnSurfaceVariant
                    font.family: Fonts.ui
                    font.pixelSize: NexusStyle.font.bodyMedium
                    elide: Text.ElideRight
                }
            }
        }

        M3.Surface {
            id: networkBtn

            Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
            visible: root.showNetworkStatus
            Layout.maximumWidth: Math.max(48, profileDetails.width * 0.4)
            implicitWidth: networkContent.implicitWidth + M3Tokens.padding.large * 2
            implicitHeight: M3Tokens.dp(48)
            radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            animateRadius: false
            surfaceColor: "transparent"
            Accessible.role: Accessible.Button
            Accessible.name: root.networkStatusDetail.length > 0 ? root.networkStatusText + ", " + root.networkStatusDetail : root.networkStatusText
            Accessible.onPressAction: root.networkActivated()

            M3.StateLayer {
                id: networkState

                anchors.fill: parent
                color: M3Tokens.color.m3primary
                hovered: networkMouse.containsMouse
                pressed: networkMouse.pressed
            }

            RowLayout {
                id: networkContent

                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - M3Tokens.padding.large * 2)
                spacing: M3Tokens.spacing.small

                MaterialSymbol {
                    Layout.alignment: Qt.AlignVCenter
                    text: root.networkIconName
                    iconSize: M3Tokens.size.iconS
                    fill: 1
                    color: M3Tokens.color.m3primary
                }

                ColumnLayout {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.maximumWidth: M3Tokens.dp(180)
                    spacing: 0

                    M3.Label {
                        Layout.fillWidth: true
                        role: "bodyMedium"
                        emphasized: true
                        text: root.networkStatusText
                        color: M3Tokens.color.m3onSurface
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    M3.Label {
                        Layout.fillWidth: true
                        visible: root.networkStatusDetail.length > 0
                        role: "labelSmall"
                        text: root.networkStatusDetail
                        color: M3Tokens.color.m3onSurfaceVariant
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }
            }

            MouseArea {
                id: networkMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => networkState.startRipple(mouse.x, mouse.y)
                onReleased: networkState.finishRipple()
                onCanceled: networkState.clearRipple()
                onClicked: root.networkActivated()
            }
        }
    }
}
