pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.net
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences
import qs.ui.containers

// Bluetooth device subpage: PreferenceGroup throughout, destructive Forget
// button uses semantic error tone, and MaterialDialog lives outside ColumnLayout.
NexusPageBase {
    id: root

    title: root.device ? root.device.name : I18n.tr("Bluetooth device")
    isSubPage: true

    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property string deviceAddress: ""
    property string deviceAdapterId: ""
    property bool pageReady: false
    readonly property var device: BluetoothService.devices.find(candidate => {
        return candidate.address === root.deviceAddress && (root.deviceAdapterId.length === 0 || candidate.adapterId === root.deviceAdapterId);
    }) || null
    readonly property bool deviceChanging: root.device && (root.device.connecting || root.device.disconnecting || root.device.pairing)

    signal returnRequested

    onBackRequested: root.returnRequested()

    function statusText() {
        if (!root.device)
            return "";
        if (root.device.blocked)
            return I18n.tr("Blocked");
        if (root.device.connecting)
            return I18n.tr("Connecting…");
        if (root.device.disconnecting)
            return I18n.tr("Disconnecting…");
        if (root.device.connected)
            return root.device.batteryAvailable ? I18n.tr("Connected · %1%").arg(root.device.batteryLevel) : I18n.tr("Connected");
        return I18n.tr("Saved");
    }

    function ensureDeviceAvailable() {
        if (root.pageReady && !root.device)
            root.returnRequested();
    }

    onDeviceChanged: root.ensureDeviceAvailable()
    Component.onCompleted: {
        root.pageReady = true;
        root.ensureDeviceAvailable();
    }

    Item {
        width: parent.width
        implicitHeight: pageColumn.implicitHeight

        Connections {
            target: BluetoothService

            function onEnabledChanged() {
                if (!BluetoothService.enabled)
                    root.returnRequested();
            }

            function onOperationSucceeded(operation) {
                if (operation === "forget")
                    root.returnRequested();
            }
        }

        ColumnLayout {
            id: pageColumn

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: root.cappedWidth
            spacing: M3Tokens.dp(2)

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
                visible: BluetoothService.lastError.length > 0
                tone: "error"
                message: BluetoothService.lastError
            }

            // Status & actions
            PreferenceGroup {
                ConnectedRect {
                    Layout.fillWidth: true
                    implicitHeight: statusRowLayout.implicitHeight + M3Tokens.padding.medium * 2

                    RowLayout {
                        id: statusRowLayout

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: M3Tokens.padding.largeIncreased
                        anchors.rightMargin: M3Tokens.padding.largeIncreased
                        spacing: M3Tokens.spacing.small

                        MaterialSymbol {
                            text: BluetoothDeviceIcon.iconName(root.device)
                            iconSize: M3Tokens.size.iconM
                            fill: 1
                            color: root.device && root.device.connected ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: root.statusText()
                            color: M3Tokens.color.m3onSurface
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                            font.weight: M3Tokens.type.baseline.bodyMedium.weight
                            elide: Text.ElideRight
                        }

                        M3.Button {
                            visible: root.device !== null
                            size: "xs"
                            variant: root.device && !root.device.connected ? "filled" : "tonal"
                            enabled: root.device && BluetoothService.enabled && !BluetoothService.busy && !root.deviceChanging && (!root.device.blocked || root.device.connected)
                            icon: root.device && root.device.connected ? "link_off" : "link"
                            text: root.device && root.device.connected ? I18n.tr("Disconnect") : I18n.tr("Connect")
                            onClicked: {
                                if (!root.device)
                                    return;
                                if (root.device.connected)
                                    BluetoothService.disconnectDevice(root.device);
                                else
                                    BluetoothService.connectDevice(root.device);
                            }
                        }

                        M3.Button {
                            visible: root.device !== null
                            size: "xs"
                            variant: "outlined"
                            tone: "error"
                            enabled: root.device !== null && !BluetoothService.busy
                            icon: "delete"
                            text: I18n.tr("Forget")
                            onClicked: forgetDialog.open()
                        }
                    }
                }
            }

            // Connection
            PreferenceHeader {
                text: I18n.tr("Connection", "Bluetooth settings section")
            }

            PreferenceGroup {
                PreferenceToggle {
                    icon: "verified_user"
                    text: I18n.tr("Trusted device")
                    checked: root.device ? root.device.trusted : false
                    enabled: root.device !== null && !BluetoothService.busy
                    onToggled: {
                        if (root.device)
                            BluetoothService.setDeviceTrusted(root.device, checked);
                    }
                }

                PreferenceToggle {
                    icon: "block"
                    text: I18n.tr("Block device")
                    checked: root.device ? root.device.blocked : false
                    enabled: root.device !== null && !BluetoothService.busy
                    onToggled: {
                        if (root.device)
                            BluetoothService.setDeviceBlocked(root.device, checked);
                    }
                }

                PreferenceToggle {
                    icon: "power_settings_new"
                    text: I18n.tr("Allow wake")
                    checked: root.device ? root.device.wakeAllowed : false
                    enabled: root.device !== null && !BluetoothService.busy
                    onToggled: {
                        if (root.device)
                            BluetoothService.setDeviceWakeAllowed(root.device, checked);
                    }
                }
            }

            // Device information
            PreferenceHeader {
                text: I18n.tr("Device information")
            }

            PreferenceGroup {
                ConnectedRect {
                    Layout.fillWidth: true
                    implicitHeight: batteryRowLayout.implicitHeight + M3Tokens.padding.medium * 2

                    RowLayout {
                        id: batteryRowLayout

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: M3Tokens.padding.largeIncreased
                        anchors.rightMargin: M3Tokens.padding.largeIncreased
                        spacing: M3Tokens.spacing.small

                        MaterialSymbol {
                            text: "battery_full"
                            iconSize: M3Tokens.size.iconM
                            fill: 1
                            color: M3Tokens.color.m3onSurfaceVariant
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: I18n.tr("Battery")
                                color: M3Tokens.color.m3onSurface
                                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                font.weight: M3Tokens.type.baseline.bodyMedium.weight
                                elide: Text.ElideRight
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: root.device && root.device.batteryAvailable ? I18n.tr("%1%").arg(root.device.batteryLevel) : I18n.tr("Unavailable")
                                color: M3Tokens.color.m3onSurfaceVariant
                                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                elide: Text.ElideRight
                            }
                        }

                        M3.Surface {
                            id: batteryTrack

                            readonly property real ratio: Math.max(0, Math.min(1, root.device && root.device.batteryAvailable ? root.device.battery : 0))

                            visible: root.device && root.device.batteryAvailable
                            Layout.preferredWidth: visible ? Math.min(M3Tokens.dp(180), Math.max(M3Tokens.dp(80), root.width * 0.28)) : 0
                            Layout.preferredHeight: M3Tokens.dp(8)
                            Layout.alignment: Qt.AlignVCenter
                            radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
                            animateRadius: false
                            surfaceColor: M3Tokens.color.m3secondaryContainer
                            Accessible.name: root.device && root.device.batteryAvailable ? I18n.tr("Device battery %1%").arg(root.device.batteryLevel) : I18n.tr("Device battery unavailable")

                            M3.Surface {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: Math.max(0, batteryTrack.width * batteryTrack.ratio)
                                radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
                                animateRadius: false
                                surfaceColor: M3Tokens.color.m3primary
                            }
                        }
                    }
                }

                PreferenceInfo {
                    icon: "fingerprint"
                    label: I18n.tr("Address")
                    value: root.device ? root.device.address : ""
                }

                PreferenceInfo {
                    icon: "settings_bluetooth"
                    label: I18n.tr("Adapter")
                    value: root.device ? root.device.adapterId : ""
                }
            }
        }

        MaterialDialog {
            id: forgetDialog

            anchors.centerIn: Overlay.overlay
            width: Math.min(M3Tokens.dp(420), root.width - M3Tokens.padding.large * 2)
            dialogTitle: root.device ? I18n.tr("Forget “%1”?").arg(root.device.name) : I18n.tr("Forget device?")
            messageText: I18n.tr("This removes the saved Bluetooth pairing information for this device.")

            actionsComponent: Component {
                RowLayout {
                    spacing: M3Tokens.spacing.small

                    Item {
                        Layout.fillWidth: true
                    }

                    M3.Button {
                        size: "s"
                        variant: "text"
                        text: I18n.tr("Cancel")
                        onClicked: forgetDialog.close()
                    }

                    M3.Button {
                        size: "s"
                        variant: "filled"
                        tone: "error"
                        enabled: root.device !== null && !BluetoothService.busy
                        text: I18n.tr("Forget")
                        onClicked: {
                            const target = root.device;
                            forgetDialog.close();
                            if (target)
                                BluetoothService.forgetDevice(target);
                        }
                    }
                }
            }
        }
    }
}
