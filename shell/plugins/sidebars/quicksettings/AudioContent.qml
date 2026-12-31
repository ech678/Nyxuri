import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.services
import qs.services.media
import qs.commons.i18n
import "../../../commons/SidebarPolicy.js" as SidebarPolicy
import "../common"

WidgetPanel {
    id: root

    property string roleId: "quicksettings"
    property bool foreground: false
    readonly property string stateMessage: {
        if (VolumeService.lastError.length > 0)
            return VolumeService.lastError;
        if (!VolumeService.ready)
            return I18n.tr("Connecting to the PipeWire audio service");
        if (VolumeService.outputDevices.length === 0 && !VolumeService.outputAvailable)
            return I18n.tr("No audio output devices detected");
        return "";
    }

    title: I18n.tr("Sound")
    icon: "volume_up"
    showBackButton: true
    backAction: () => WidgetState.setSidebarView(root.roleId, SidebarPolicy.defaultView(root.roleId))

    footer: M3.Button {
        Layout.fillWidth: true
        size: "s"
        variant: "tonal"
        icon: "open_in_new"
        text: I18n.tr("Open advanced sound settings")
        onClicked: {
            WidgetState.closeAllPopups();
            VolumeService.openMixer();
        }
    }

    SidebarFlickable {
        id: sidebarScroll
        maskCornerRadius: M3Tokens.shape.large
        maskTopCorners: true
        maskBottomCorners: true
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: width
        contentHeight: content.implicitHeight + sidebarScroll.contentTopInset

        ColumnLayout {
            id: content
            y: sidebarScroll.contentTopInset
            width: parent.width
            spacing: 0

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.bottomMargin: M3Tokens.spacing.small
                visible: root.stateMessage.length > 0
                tone: VolumeService.lastError.length > 0 ? "error" : "info"
                message: root.stateMessage
            }

            // Master output slider
            SectionLabel {
                first: true
                visible: VolumeService.ready && VolumeService.outputAvailable
                text: I18n.tr("Output")
            }

            SegmentedGroup {
                visible: VolumeService.ready && VolumeService.outputAvailable

                VolumeSlider {
                    Layout.fillWidth: true
                    title: VolumeService.sinkName || I18n.tr("Default output")
                    supportingText: VolumeService.nodeSupportingText(VolumeService.sink)
                    iconName: VolumeService.nodeIconName(VolumeService.sink)
                    volume: VolumeService.sinkVolume
                    muted: VolumeService.sinkMuted
                    available: VolumeService.outputAvailable
                    showMuteButton: true
                    onVolumeMoved: value => VolumeService.setSinkVolume(value)
                    onMuteRequested: VolumeService.toggleSinkMute()
                }
            }

            // Output device single-select segmented list (tap to switch default)
            SectionLabel {
                visible: VolumeService.ready && VolumeService.outputDevices.length > 0
                text: I18n.tr("Output devices")
            }

            SegmentedGroup {
                visible: VolumeService.ready && VolumeService.outputDevices.length > 0

                Repeater {
                    model: VolumeService.outputDevices

                    SettingsRow {
                        required property var modelData
                        readonly property bool isDefault: VolumeService.isDefaultOutput(modelData)

                        Layout.fillWidth: true
                        title: VolumeService.nodeDisplayName(modelData)
                        supportingText: VolumeService.nodeSupportingText(modelData)
                        iconName: VolumeService.nodeIconName(modelData)
                        highlighted: isDefault
                        interactive: !isDefault
                        onClicked: VolumeService.setDefaultOutput(modelData)

                        trailing: MaterialSymbol {
                            visible: isDefault
                            text: "check_circle"
                            iconSize: M3Tokens.size.iconS
                            fill: 1
                            color: M3Tokens.color.m3onPrimaryContainer
                        }
                    }
                }
            }

            // Application volume streams
            SectionLabel {
                visible: VolumeService.ready && VolumeService.outputAvailable
                text: I18n.tr("Application volume")
                supportingText: VolumeService.playbackStreams.length > 0 ? String(VolumeService.playbackStreams.length) : ""
            }

            SegmentedGroup {
                visible: VolumeService.ready && VolumeService.outputAvailable

                Repeater {
                    model: VolumeService.playbackStreams

                    VolumeSlider {
                        required property var modelData
                        Layout.fillWidth: true
                        maxVolume: 1.0
                        title: VolumeService.applicationDisplayName(modelData)
                        supportingText: VolumeService.nodeSupportingText(modelData)
                        iconSource: VolumeService.applicationIconSource(modelData)
                        volume: VolumeService.nodeVolume(modelData)
                        muted: VolumeService.nodeMuted(modelData)
                        showMuteButton: true
                        onVolumeMoved: value => VolumeService.setNodeVolume(modelData, value)
                        onMuteRequested: VolumeService.toggleNodeMute(modelData)
                    }
                }

                SettingsRow {
                    Layout.fillWidth: true
                    visible: VolumeService.playbackStreams.length === 0
                    iconName: "music_off"
                    title: I18n.tr("No active application audio")
                }
            }

            // Bottom scroll clearance for rounded viewport mask
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: M3Tokens.dp(24)
            }
        }
    }
}
