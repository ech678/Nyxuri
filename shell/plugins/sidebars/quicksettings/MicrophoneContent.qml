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
        if (VolumeService.inputDevices.length === 0 && !VolumeService.inputAvailable)
            return I18n.tr("No microphone devices detected");
        return "";
    }

    title: I18n.tr("Microphone")
    icon: "mic"
    showBackButton: true
    backAction: () => WidgetState.setSidebarView(root.roleId, SidebarPolicy.defaultView(root.roleId))

    headerTools: M3.IconButton {
        size: "s"
        variant: "tonal"
        toggleable: true
        autoToggle: false
        checked: WidgetState.micLocked
        icon: WidgetState.micLocked ? "lock" : "lock_open"
        accessibleName: WidgetState.micLocked ? I18n.tr("Unlock microphone") : I18n.tr("Lock microphone")
        onClicked: WidgetState.micLocked = !WidgetState.micLocked
    }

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

            SectionLabel {
                first: true
                visible: VolumeService.ready && VolumeService.inputAvailable
                text: I18n.tr("Input")
            }

            SegmentedGroup {
                visible: VolumeService.ready && VolumeService.inputAvailable

                VolumeSlider {
                    Layout.fillWidth: true
                    maxVolume: 1.0
                    title: VolumeService.sourceName || I18n.tr("Default input")
                    supportingText: VolumeService.nodeSupportingText(VolumeService.source)
                    iconName: "mic"
                    volume: VolumeService.sourceVolume
                    muted: VolumeService.sourceMuted
                    available: VolumeService.inputAvailable
                    showMuteButton: true
                    onVolumeMoved: value => VolumeService.setSourceVolume(value)
                    onMuteRequested: VolumeService.toggleSourceMute()
                }
            }

            SectionLabel {
                visible: VolumeService.ready && VolumeService.inputDevices.length > 0
                text: I18n.tr("Input devices")
            }

            SegmentedGroup {
                visible: VolumeService.ready && VolumeService.inputDevices.length > 0

                Repeater {
                    model: VolumeService.inputDevices

                    SettingsRow {
                        required property var modelData
                        readonly property bool isDefault: VolumeService.isDefaultInput(modelData)

                        Layout.fillWidth: true
                        title: VolumeService.nodeDisplayName(modelData)
                        supportingText: VolumeService.nodeSupportingText(modelData)
                        iconName: VolumeService.nodeIconName(modelData)
                        highlighted: isDefault
                        interactive: !isDefault
                        onClicked: VolumeService.setDefaultInput(modelData)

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

            // Bottom scroll clearance for rounded viewport mask
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: M3Tokens.dp(24)
            }
        }
    }
}
