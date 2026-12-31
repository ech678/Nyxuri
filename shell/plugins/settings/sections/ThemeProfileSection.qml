pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.services.system
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Profile appearance (relocated from retired AccountPage): avatar + dashboard
// banner image/color management with bounded image decoding.
ColumnLayout {
    id: root

    property var parentModal: null

    readonly property bool hasCustomBanner: PersonalizationConfig.bannerSource !== ""

    function closeChildWindows(): void {
        bannerEditor.close();
        avatarPicker.dismiss();
    }

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Profile")
    }

    PreferenceGroup {
        ConnectedRect {
            id: profileCard

            Layout.fillWidth: true
            implicitHeight: profileLayout.implicitHeight + M3Tokens.padding.large * 2

            SettingsSearchAnchor {
                target: profileCard
                anchorId: "theme.section.profile"
            }

            ColumnLayout {
                id: profileLayout

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.spacing.medium

                // Banner preview strip with avatar overlay (bounded decode size).
                Item {
                    id: bannerFrame

                    Layout.fillWidth: true
                    Layout.preferredHeight: M3Tokens.dp(108)

                    Rectangle {
                        anchors.fill: parent
                        radius: M3Tokens.shape.large
                        color: M3Tokens.color.m3surfaceContainerHigh
                    }

                    Item {
                        anchors.fill: parent
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: bannerMask
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1
                        }

                        Rectangle {
                            anchors.fill: parent
                            visible: bannerEditor.source !== "" && bannerEditor.source.startsWith("#")
                            color: bannerEditor.source.startsWith("#") ? bannerEditor.source : M3Tokens.color.m3surfaceContainerHigh
                        }

                        Image {
                            anchors.fill: parent
                            visible: bannerEditor.source !== "" && !bannerEditor.source.startsWith("#")
                            source: visible ? Paths.fileUrl(bannerEditor.source) : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: Qt.alpha(M3Tokens.color.m3scrim, 0.28)
                        }
                    }

                    Rectangle {
                        id: bannerMask

                        anchors.fill: parent
                        radius: M3Tokens.shape.large
                        color: M3Tokens.color.m3scrim
                        visible: false
                        layer.enabled: true
                    }

                    RowLayout {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: M3Tokens.padding.medium
                        spacing: M3Tokens.spacing.medium

                        Item {
                            Layout.preferredWidth: M3Tokens.dp(56)
                            Layout.preferredHeight: M3Tokens.dp(56)

                            Rectangle {
                                anchors.fill: parent
                                radius: M3Tokens.shape.full
                                color: M3Tokens.color.m3surfaceContainerHighest
                                border.width: M3Tokens.dp(2)
                                border.color: M3Tokens.color.m3outlineVariant
                            }

                            Image {
                                id: avatarImage

                                anchors.fill: parent
                                anchors.margins: M3Tokens.dp(2)
                                source: AvatarService.avatarUrl
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: false
                                sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                                layer.enabled: status === Image.Ready
                                layer.effect: MultiEffect {
                                    maskEnabled: true
                                    maskSource: avatarMask
                                    maskThresholdMin: 0.5
                                    maskSpreadAtMin: 1
                                }
                            }

                            Rectangle {
                                id: avatarMask

                                anchors.fill: parent
                                anchors.margins: M3Tokens.dp(2)
                                radius: M3Tokens.shape.full
                                color: M3Tokens.color.m3scrim
                                visible: false
                                layer.enabled: true
                            }

                            MaterialSymbol {
                                anchors.centerIn: parent
                                visible: avatarImage.status !== Image.Ready
                                text: "person"
                                iconSize: M3Tokens.size.iconM
                                fill: 1
                                color: M3Tokens.color.m3onSurfaceVariant
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: M3Tokens.dp(2)

                            M3.Label {
                                Layout.fillWidth: true
                                role: "titleMedium"
                                emphasized: true
                                color: M3Tokens.color.m3onSurface
                                text: SystemIdentityService.accountIdentity || I18n.tr("Profile")
                                elide: Text.ElideRight
                            }

                            M3.Label {
                                Layout.fillWidth: true
                                role: "bodySmall"
                                color: M3Tokens.color.m3onSurfaceVariant
                                text: root.hasCustomBanner ? I18n.tr("Custom dashboard banner") : I18n.tr("Following desktop wallpaper")
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                // Compact inline actions (zero extra modal jumps).
                Flow {
                    Layout.fillWidth: true
                    spacing: M3Tokens.spacing.small

                    M3.Button {
                        size: "s"
                        variant: "tonal"
                        icon: "add_photo_alternate"
                        text: I18n.tr("Change avatar")
                        onClicked: avatarPicker.openAt(Paths.homeDir)
                    }

                    M3.Button {
                        size: "s"
                        variant: "tonal"
                        icon: "wallpaper"
                        text: I18n.tr("Banner image")
                        onClicked: bannerEditor.chooseFile()
                    }

                    M3.Button {
                        size: "s"
                        variant: "tonal"
                        icon: "colorize"
                        text: I18n.tr("Banner color")
                        onClicked: bannerEditor.chooseColor()
                    }

                    M3.Button {
                        visible: root.hasCustomBanner
                        size: "s"
                        variant: "text"
                        icon: "restart_alt"
                        text: I18n.tr("Use wallpaper")
                        onClicked: bannerEditor.clear()
                    }
                }
            }
        }
    }

    Item {
        visible: false

        ProfileBannerEditor {
            id: bannerEditor
            parentModal: root.parentModal
        }

        Item {
            id: avatarPicker

            property bool requested: false
            property string pendingPath: ""

            function openAt(path) {
                pendingPath = String(path || "");
                requested = true;
                if (avatarPickerLoader.item) {
                    const target = pendingPath;
                    pendingPath = "";
                    avatarPickerLoader.item.openAt(target);
                }
            }

            function dismiss() {
                pendingPath = "";
                if (avatarPickerLoader.item)
                    avatarPickerLoader.item.dismiss();
                requested = false;
            }

            LazyLoader {
                id: avatarPickerLoader

                active: avatarPicker.requested
                onItemChanged: {
                    if (item && avatarPicker.requested) {
                        const target = avatarPicker.pendingPath;
                        avatarPicker.pendingPath = "";
                        item.openAt(target);
                    }
                }

                FilePickerWindow {
                    parentModal: root.parentModal
                    parentWindow: root.parentModal
                    requiresParentWindow: true
                    dialogTitle: I18n.tr("Choose avatar", "AccountProfileHeader")
                    onAccepted: (path, isDirectory) => {
                        if (!isDirectory)
                            AvatarService.setAvatar(path);
                        Qt.callLater(() => {
                            avatarPicker.requested = false;
                        });
                    }
                    onRejected: Qt.callLater(() => {
                        avatarPicker.requested = false;
                    })
                    onVisibleChanged: {
                        if (!visible)
                            Qt.callLater(() => {
                                avatarPicker.requested = false;
                            });
                    }
                }
            }
        }
    }
}
