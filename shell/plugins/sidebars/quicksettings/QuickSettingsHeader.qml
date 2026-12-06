// Adapted from references/iNiR/modules/ii/sidebarRight/SidebarProfileHeader.qml (Fork & Trim -> Material You / NexusStyle).
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import "../../../commons/WallpaperSource.js" as WallpaperSource
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

Rectangle {
    id: root

    property bool editMode: false
    property var panelScreen: null
    property bool compact: false

    signal editModeRequested
    signal settingsRequested
    signal powerRequested

    function closeMenus() {
        moreMenu.close();
    }

    readonly property string bannerPath: PersonalizationConfig.bannerSource || (ActionGateway.wallpaperHost ? ActionGateway.wallpaperHost.currentWallpaper : "")
    readonly property bool bannerIsImage: WallpaperSource.isImage(bannerPath)
    readonly property bool bannerIsSolid: WallpaperSource.isSolid(bannerPath)
    readonly property real bannerHeight: compact ? 0 : 68
    readonly property real avatarSize: compact ? 44 : 52
    readonly property real avatarOverlap: compact ? 0 : Math.round(avatarSize * 0.42)
    readonly property real footerHeight: compact ? (avatarSize + NexusStyle.padding.medium * 2) : Math.max(52, avatarSize - avatarOverlap + NexusStyle.padding.large)

    implicitHeight: bannerHeight + footerHeight
    radius: NexusStyle.rounding.largeIncreased
    color: Appearance.m3colors.m3surfaceContainerHigh
    clip: true

    // Compact wallpaper banner strip
    Rectangle {
        id: bannerArea

        visible: !root.compact
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.bannerHeight
        color: root.bannerIsSolid ? root.bannerPath : Appearance.m3colors.m3surfaceContainerHighest

        gradient: !root.bannerIsImage && !root.bannerIsSolid ? fallbackGrad : null

        Gradient {
            id: fallbackGrad
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: Appearance.m3colors.m3primaryContainer
            }
            GradientStop {
                position: 1
                color: Appearance.m3colors.m3tertiaryContainer
            }
        }

        Image {
            id: bannerImg
            anchors.fill: parent
            source: root.bannerIsImage ? Paths.fileUrl(root.bannerPath) : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            sourceSize.width: 720
            sourceSize.height: 200
            opacity: status === Image.Ready ? 1 : 0
            visible: opacity > 0

            Behavior on opacity {
                enabled: Appearance.animationsEnabled
                NumberAnimation {
                    duration: Animations.durations.expressiveFastEffects
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop {
                    position: 0.0
                    color: Appearance.applyAlpha(Appearance.m3colors.m3surfaceContainerHigh, 0.05)
                }
                GradientStop {
                    position: 1.0
                    color: Appearance.applyAlpha(Appearance.m3colors.m3surfaceContainerHigh, 0.52)
                }
            }
        }

        // Battery pill top-right when battery is present
        Rectangle {
            visible: Battery.available
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: NexusStyle.padding.small
            height: 26
            width: batteryRow.implicitWidth + NexusStyle.padding.medium
            radius: NexusStyle.rounding.full
            color: Appearance.applyAlpha(Appearance.m3colors.m3surfaceContainerLowest, 0.82)

            RowLayout {
                id: batteryRow
                anchors.centerIn: parent
                spacing: NexusStyle.spacing.extraSmall

                MaterialSymbol {
                    text: Battery.isCharging ? "battery_charging_full" : "battery_std"
                    iconSize: 16
                    fill: 1
                    color: Battery.isLowAndNotCharging ? Appearance.m3colors.m3error : Appearance.m3colors.m3primary
                }

                Text {
                    text: Math.round(Battery.percentage * 100) + "%"
                    font.family: Fonts.numeric
                    font.pixelSize: NexusStyle.font.labelMedium
                    font.weight: NexusStyle.font.labelMediumWeight
                    color: Appearance.m3colors.m3onSurface
                }
            }
        }
    }

    // Circular Avatar overlapping banner and footer
    Rectangle {
        id: avatarPlate

        x: NexusStyle.padding.large
        y: root.compact ? NexusStyle.padding.medium : (root.bannerHeight - root.avatarOverlap)
        z: 2
        width: root.avatarSize
        height: root.avatarSize
        radius: NexusStyle.rounding.full
        color: Appearance.m3colors.m3surfaceContainerHighest
        border.width: 2
        border.color: Appearance.m3colors.m3primary

        Image {
            id: avatarFallback
            anchors.fill: parent
            anchors.margins: 2
            source: Paths.fileUrl(Paths.defaultAvatar)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }

        Image {
            id: avatarImage
            anchors.fill: parent
            anchors.margins: 2
            source: AvatarService.avatarUrl
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            visible: false
        }

        Rectangle {
            id: avatarMask
            anchors.fill: parent
            anchors.margins: 2
            radius: NexusStyle.rounding.full
            visible: false
            layer.enabled: true
        }

        MultiEffect {
            anchors.fill: parent
            anchors.margins: 2
            source: avatarImage.status === Image.Ready ? avatarImage : avatarFallback
            maskEnabled: true
            maskSource: avatarMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            visible: avatarImage.status === Image.Ready || avatarFallback.status === Image.Ready
        }

        MaterialSymbol {
            anchors.centerIn: parent
            visible: avatarImage.status !== Image.Ready && avatarFallback.status !== Image.Ready
            text: "person"
            iconSize: NexusStyle.icon.medium
            fill: 1
            color: Appearance.m3colors.m3primary
        }
    }

    // Footer identity + M3 action cluster
    RowLayout {
        anchors.left: avatarPlate.right
        anchors.leftMargin: NexusStyle.spacing.medium
        anchors.right: parent.right
        anchors.rightMargin: NexusStyle.padding.medium
        anchors.top: bannerArea.visible ? bannerArea.bottom : parent.top
        anchors.bottom: parent.bottom
        spacing: NexusStyle.spacing.small

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 0

            Text {
                Layout.fillWidth: true
                text: SystemIdentityService.accountIdentity
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.titleSmall
                font.weight: NexusStyle.font.titleWeight
                color: Appearance.m3colors.m3onSurface
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                text: SystemIdentityService.distroName
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.bodySmall
                color: Appearance.m3colors.m3onSurfaceVariant
                elide: Text.ElideRight
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignVCenter
            spacing: NexusStyle.spacing.extraSmall

            HeaderActionButton {
                iconName: root.editMode ? "check" : "edit"
                toggled: root.editMode
                tooltipText: root.editMode ? I18n.tr("Done editing") : I18n.tr("Edit quick actions")
                onClicked: root.editModeRequested()
            }

            HeaderActionButton {
                iconName: "settings"
                tooltipText: I18n.tr("Settings")
                onClicked: root.settingsRequested()
            }

            HeaderActionButton {
                iconName: "power_settings_new"
                iconColorOverride: Appearance.m3colors.m3error
                tooltipText: I18n.tr("Power menu")
                onClicked: root.powerRequested()
            }

            HeaderActionButton {
                id: moreButton
                iconName: "more_horiz"
                toggled: moreMenu.opened
                tooltipText: I18n.tr("More")
                onClicked: moreMenu.open()

                StyledMenu {
                    id: moreMenu
                    parent: moreButton
                    x: moreButton.width - width
                    y: moreButton.height + NexusStyle.spacing.extraSmall
                    transformOrigin: Item.TopRight

                    StyledMenuItem {
                        iconName: "restart_alt"
                        text: I18n.tr("Restart Quickshell")
                        onTriggered: Quickshell.reload(true)
                    }
                }
            }
        }
    }

    component HeaderActionButton: RippleButton {
        id: hBtn

        property string iconName: ""
        property string tooltipText: ""
        property color iconColorOverride: "transparent"
        readonly property color resolvedIconColor: toggled ? Appearance.m3colors.m3onPrimaryContainer : (iconColorOverride.a > 0 ? iconColorOverride : Appearance.m3colors.m3onSurfaceVariant)

        implicitWidth: 34
        implicitHeight: 34
        buttonRadius: NexusStyle.rounding.full
        buttonRadiusPressed: NexusStyle.rounding.small
        containerColor: Appearance.m3colors.m3surfaceContainer
        colBackgroundToggled: Appearance.m3colors.m3primaryContainer
        colBackgroundToggledHover: Appearance.m3colors.m3primaryContainer
        rippleColor: resolvedIconColor
        hoverStateLayerColor: resolvedIconColor
        focusStateLayerColor: resolvedIconColor
        pressedStateLayerColor: resolvedIconColor
        Accessible.name: hBtn.tooltipText

        contentItem: MaterialSymbol {
            anchors.centerIn: parent
            text: hBtn.iconName
            iconSize: NexusStyle.icon.small
            fill: hBtn.toggled ? 1 : 0
            color: hBtn.resolvedIconColor
        }

        PopupToolTip {
            text: hBtn.tooltipText
            extraVisibleCondition: hBtn.pointerHovered || hBtn.visualFocus
        }
    }
}
