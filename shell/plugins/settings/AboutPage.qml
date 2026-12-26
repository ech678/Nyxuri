pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences

// About page (M3 Expressive): hero card with the product mark, then System /
// Software / Configuration segmented groups. Version data comes from
// SystemIdentityService (views never spawn processes themselves).
NexusPageBase {
    id: root

    title: I18n.tr("About")

    property bool justCopied: false

    Component.onCompleted: SystemIdentityService.ensureRuntimeVersions()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        // Hero
        ConnectedRect {
            Layout.fillWidth: true
            first: true
            last: true
            implicitHeight: heroColumn.implicitHeight + M3Tokens.padding.extraLarge * 2

            ColumnLayout {
                id: heroColumn

                anchors.centerIn: parent
                width: parent.width - M3Tokens.padding.largeIncreased * 2
                spacing: M3Tokens.spacing.small

                M3.Surface {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: M3Tokens.dp(72)
                    Layout.preferredHeight: M3Tokens.dp(72)
                    radius: M3Tokens.shape.extraLarge
                    animateRadius: false
                    surfaceColor: M3Tokens.color.m3primaryContainer

                    MaterialSymbol {
                        anchors.centerIn: parent
                        iconSize: M3Tokens.size.iconL
                        fill: 1
                        grade: 25
                        text: "nightlight"
                        color: M3Tokens.color.m3onPrimaryContainer
                    }
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Nyxuri Shell"
                    color: M3Tokens.color.m3onSurface
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.emphasized.headlineLarge.size)
                    font.weight: M3Tokens.type.emphasized.headlineLarge.weight
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: SystemIdentityService.quickshellVersion ? `Quickshell ${SystemIdentityService.quickshellVersion}` : "…"
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                }
            }
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            Layout.topMargin: M3Tokens.spacing.small
            visible: !SystemIdentityService.ready && SystemIdentityService.errorMessage !== ""
            tone: "error"
            message: SystemIdentityService.errorMessage
        }

        // System
        PreferenceHeader {
            text: I18n.tr("System")
        }

        PreferenceInfo {
            first: true
            label: I18n.tr("Hostname")
            value: SystemIdentityService.hostName
        }

        PreferenceInfo {
            label: I18n.tr("Device")
            value: SystemIdentityService.productName || SystemIdentityService.boardName
        }

        PreferenceInfo {
            label: I18n.tr("Distro")
            value: SystemIdentityService.distroName
        }

        PreferenceInfo {
            label: I18n.tr("Kernel")
            value: SystemIdentityService.kernelRelease
        }

        PreferenceInfo {
            last: true
            label: I18n.tr("Firmware")
            value: SystemIdentityService.biosVersion
        }

        // Software
        PreferenceHeader {
            text: I18n.tr("Software")
        }

        PreferenceInfo {
            first: true
            label: I18n.tr("Quickshell")
            value: SystemIdentityService.quickshellVersion || "…"
        }

        PreferenceInfo {
            last: true
            label: I18n.tr("Compositor")
            value: SystemIdentityService.wmName
        }

        // Configuration
        PreferenceHeader {
            text: I18n.tr("Configuration")
        }

        PreferenceAction {
            first: true
            icon: "edit"
            text: I18n.tr("Edit configuration file")
            subtext: PersonalizationConfig.filePath
            trailingIcon: ""
            onClicked: ApplicationService.openUrl(Paths.fileUrl(PersonalizationConfig.filePath))
        }

        PreferenceAction {
            last: true
            icon: "content_copy"
            text: I18n.tr("Copy configuration path")
            subtext: root.justCopied ? I18n.tr("Path copied") : ""
            trailingIcon: ""
            onClicked: {
                Quickshell.clipboardText = PersonalizationConfig.filePath;
                root.justCopied = true;
                copiedTimer.restart();
            }
        }

        Timer {
            id: copiedTimer

            interval: 1400
            onTriggered: root.justCopied = false
        }
    }
}
