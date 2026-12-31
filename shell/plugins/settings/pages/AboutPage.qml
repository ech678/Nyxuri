pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.services.system
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences

// About page (M3 Expressive × Noctalia VersionSubTab density):
// - Complete ControlCenterWindow contract surface + search anchor
// - Deduplicated hero card + Copy system summary action
// - Compact 2-column System & Software spec sheet
// - Fixed-height Configuration rows (zero copy-height jump)
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("about")

    readonly property Item searchLeaf: root.flickable
    property var parentModal: null
    property bool presentationActive: false

    property bool justCopiedPath: false
    property bool justCopiedSummary: false

    readonly property var specItems: [
        {
            "label": I18n.tr("Hostname"),
            "value": SystemIdentityService.hostName || "—"
        },
        {
            "label": I18n.tr("Device"),
            "value": SystemIdentityService.productName || SystemIdentityService.boardName || "—"
        },
        {
            "label": I18n.tr("Distro"),
            "value": SystemIdentityService.distroName || "—"
        },
        {
            "label": I18n.tr("Kernel"),
            "value": SystemIdentityService.kernelRelease || "—"
        },
        {
            "label": I18n.tr("Firmware"),
            "value": SystemIdentityService.biosVersion || "—"
        },
        {
            "label": I18n.tr("Quickshell"),
            "value": SystemIdentityService.quickshellVersion || "…"
        },
        {
            "label": I18n.tr("Compositor"),
            "value": SystemIdentityService.wmName || "—"
        }
    ]

    function systemSummaryText() {
        const lines = ["Nyxuri Shell"];
        for (let i = 0; i < root.specItems.length; ++i)
            lines.push(root.specItems[i].label + ": " + root.specItems[i].value);
        return lines.join("\n");
    }

    Component.onCompleted: SystemIdentityService.ensureRuntimeVersions()

    Item {
        width: parent.width
        implicitHeight: pageColumn.implicitHeight

        Timer {
            id: copiedPathTimer
            interval: 1400
            onTriggered: root.justCopiedPath = false
        }

        Timer {
            id: copiedSummaryTimer
            interval: 1400
            onTriggered: root.justCopiedSummary = false
        }

        ColumnLayout {
            id: pageColumn

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: root.cappedWidth
            spacing: M3Tokens.dp(2)

            // Hero
            PreferenceGroup {
                ConnectedRect {
                    Layout.fillWidth: true
                    implicitHeight: heroColumn.implicitHeight + M3Tokens.padding.extraLarge * 2

                    ColumnLayout {
                        id: heroColumn

                        anchors.centerIn: parent
                        width: parent.width - M3Tokens.padding.largeIncreased * 2
                        spacing: M3Tokens.spacing.small

                        M3.Surface {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: M3Tokens.dp(68)
                            Layout.preferredHeight: M3Tokens.dp(68)
                            radius: M3Tokens.shape.extraLarge
                            animateRadius: false
                            surfaceColor: M3Tokens.color.m3primaryContainer

                            MaterialSymbol {
                                anchors.centerIn: parent
                                iconSize: M3Tokens.size.iconL
                                fill: 1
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
                            text: I18n.tr("Wayland desktop shell powered by Quickshell")
                            color: M3Tokens.color.m3onSurfaceVariant
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                        }

                        M3.Button {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: M3Tokens.spacing.extraSmall
                            size: "s"
                            variant: "tonal"
                            icon: root.justCopiedSummary ? "check" : "content_copy"
                            text: root.justCopiedSummary ? I18n.tr("Copied") : I18n.tr("Copy system summary")
                            onClicked: {
                                Quickshell.clipboardText = root.systemSummaryText();
                                root.justCopiedSummary = true;
                                copiedSummaryTimer.restart();
                            }
                        }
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

            // System & software (2-column compact spec sheet)
            PreferenceHeader {
                id: systemHeader

                text: I18n.tr("System & software")

                SettingsSearchAnchor {
                    target: systemHeader
                    anchorId: "about.section.system"
                }
            }

            PreferenceGroup {
                ConnectedRect {
                    Layout.fillWidth: true
                    implicitHeight: specGrid.implicitHeight + M3Tokens.padding.large * 2

                    GridLayout {
                        id: specGrid

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: M3Tokens.padding.largeIncreased
                        anchors.rightMargin: M3Tokens.padding.largeIncreased
                        columns: width < M3Tokens.dp(460) ? 1 : 2
                        columnSpacing: M3Tokens.spacing.large
                        rowSpacing: M3Tokens.spacing.medium

                        Repeater {
                            model: root.specItems

                            delegate: ColumnLayout {
                                required property var modelData

                                Layout.fillWidth: true
                                spacing: 0

                                StyledText {
                                    Layout.fillWidth: true
                                    text: modelData.label
                                    color: M3Tokens.color.m3onSurfaceVariant
                                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                    elide: Text.ElideRight
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: modelData.value
                                    color: M3Tokens.color.m3onSurface
                                    font.family: M3Tokens.font.mono
                                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                                    elide: Text.ElideMiddle
                                }
                            }
                        }
                    }
                }
            }

            // Configuration
            PreferenceHeader {
                text: I18n.tr("Configuration")
            }

            PreferenceGroup {
                PreferenceAction {
                    icon: "edit"
                    text: I18n.tr("Edit configuration file")
                    subtext: PersonalizationConfig.filePath
                    trailingIcon: "open_in_new"
                    onClicked: ApplicationService.openUrl(Paths.fileUrl(PersonalizationConfig.filePath))
                }

                PreferenceAction {
                    icon: root.justCopiedPath ? "check" : "content_copy"
                    text: I18n.tr("Copy configuration path")
                    subtext: root.justCopiedPath ? I18n.tr("Path copied") : PersonalizationConfig.filePath
                    trailingIcon: ""
                    onClicked: {
                        Quickshell.clipboardText = PersonalizationConfig.filePath;
                        root.justCopiedPath = true;
                        copiedPathTimer.restart();
                    }
                }
            }
        }
    }
}
