import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.services
import qs.services.net
import qs.commons.i18n
import "../../../commons/SidebarPolicy.js" as SidebarPolicy
import "../common"

WidgetPanel {
    id: root

    property string roleId: "quicksettings"
    property bool foreground: false
    readonly property bool isActive: root.foreground && WidgetState.sidebarView(root.roleId) === "bluetooth"
    property bool discoveryLeaseAcquired: false
    property bool initialLoadAttempted: false
    property bool initialLoading: false
    property bool refreshLoading: false
    property var pendingForgetDevice: null
    readonly property bool linearLoading: BluetoothService.busy && !refreshLoading
    readonly property string stateMessage: {
        if (BluetoothService.lastError.length > 0)
            return BluetoothService.lastError;
        if (!BluetoothService.available)
            return I18n.tr("No Bluetooth adapter detected or BlueZ is unavailable");
        if (!BluetoothService.enabled)
            return I18n.tr("Bluetooth is off");
        if (!root.initialLoading && !root.refreshLoading && BluetoothService.devices.length === 0)
            return I18n.tr("No Bluetooth devices discovered yet");
        return "";
    }

    function beginInitialLoad() {
        if (!root.isActive || !BluetoothService.available || !BluetoothService.enabled || root.initialLoadAttempted)
            return;
        initialLoadTimer.stop();
        root.initialLoadAttempted = true;
        root.initialLoading = BluetoothService.availableDevices.length === 0;
        if (root.initialLoading)
            initialLoadTimer.restart();
    }

    function finishInitialLoad() {
        initialLoading = false;
        initialLoadTimer.stop();
    }

    function finishTransientLoading() {
        finishInitialLoad();
        refreshLoading = false;
        refreshTimer.stop();
    }

    function updateDiscoveryLease() {
        if (isActive && !discoveryLeaseAcquired) {
            BluetoothService.acquireDiscovery("right-sidebar-bluetooth");
            discoveryLeaseAcquired = true;
            Qt.callLater(root.beginInitialLoad);
        } else if (!isActive && discoveryLeaseAcquired) {
            BluetoothService.releaseDiscovery("right-sidebar-bluetooth");
            discoveryLeaseAcquired = false;
            finishTransientLoading();
        }
    }

    function restartDiscoveryLease() {
        if (!root.discoveryLeaseAcquired || !BluetoothService.enabled || root.refreshLoading)
            return;
        finishInitialLoad();
        BluetoothService.releaseDiscovery("right-sidebar-bluetooth");
        BluetoothService.acquireDiscovery("right-sidebar-bluetooth");
        refreshLoading = true;
        refreshTimer.restart();
    }

    function deviceSupportingText(device) {
        const states = [];
        if (device.blocked)
            states.push(I18n.tr("Blocked"));
        else if (device.pairing)
            states.push(I18n.tr("Pairing"));
        else if (device.connected)
            states.push(I18n.tr("Connected"));
        else if (device.paired || device.bonded)
            states.push(I18n.tr("Paired"));
        else
            states.push(I18n.tr("Available"));
        if (device.batteryAvailable)
            states.push(I18n.tr("Battery %1%").arg(device.batteryLevel));
        return states.join(" · ");
    }

    title: I18n.tr("Bluetooth")
    icon: "bluetooth"
    busy: root.linearLoading
    showBackButton: true
    backAction: () => WidgetState.setSidebarView(root.roleId, SidebarPolicy.defaultView(root.roleId))
    onIsActiveChanged: updateDiscoveryLease()
    Component.onCompleted: updateDiscoveryLease()
    Component.onDestruction: {
        if (discoveryLeaseAcquired)
            BluetoothService.releaseDiscovery("right-sidebar-bluetooth");
    }

    Connections {
        target: BluetoothService
        function onAvailableDevicesChanged() {
            if (BluetoothService.availableDevices.length > 0)
                root.finishInitialLoad();
        }
        function onEnabledChanged() {
            if (!BluetoothService.enabled)
                root.finishTransientLoading();
            else if (root.isActive)
                Qt.callLater(root.beginInitialLoad);
        }
        function onOperationFailed(operation, message) {
            if (operation === "discovery") {
                root.refreshLoading = false;
                refreshTimer.stop();
            }
        }
    }

    Timer {
        id: initialLoadTimer
        interval: 4000
        repeat: false
        onTriggered: root.initialLoading = false
    }

    Timer {
        id: refreshTimer
        interval: 1600
        repeat: false
        onTriggered: root.refreshLoading = false
    }

    headerTools: RowLayout {
        spacing: M3Tokens.spacing.extraSmall

        M3.IconButton {
            size: "s"
            variant: "standard"
            enabled: BluetoothService.available && BluetoothService.enabled && !BluetoothService.busy && !root.refreshLoading
            icon: "refresh"
            accessibleName: I18n.tr("Scan for Bluetooth devices again")
            onClicked: root.restartDiscoveryLease()
        }

        M3.Switch {
            checked: BluetoothService.enabled
            enabled: BluetoothService.available && !BluetoothService.busy
            accessibleName: I18n.tr("Bluetooth switch")
            onToggled: isChecked => BluetoothService.setBluetoothEnabled(isChecked)
        }
    }

    SidebarFlickable {
        id: sidebarScroll
        maskCornerRadius: M3Tokens.shape.large
        maskTopCorners: true
        maskBottomCorners: true
        refreshEnabled: root.isActive && BluetoothService.available && BluetoothService.enabled && !BluetoothService.busy
        refreshing: root.refreshLoading
        onRefreshRequested: root.restartDiscoveryLease()

        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: width
        contentHeight: bluetoothContent.implicitHeight + sidebarScroll.contentTopInset

        ColumnLayout {
            id: bluetoothContent
            y: sidebarScroll.contentTopInset
            width: parent.width
            spacing: 0

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.bottomMargin: M3Tokens.spacing.small
                visible: root.stateMessage.length > 0
                tone: BluetoothService.lastError.length > 0 ? "error" : "info"
                message: root.stateMessage
            }

            // Connected devices (clean single-row items; Trust/Wake/Forget live in overflow menu)
            SectionLabel {
                first: true
                visible: BluetoothService.enabled && BluetoothService.connectedDevices.length > 0
                text: I18n.tr("Connected")
                supportingText: String(BluetoothService.connectedDevices.length)
            }

            SegmentedGroup {
                visible: BluetoothService.enabled && BluetoothService.connectedDevices.length > 0

                Repeater {
                    model: connectedPages.items

                    BluetoothDeviceRow {
                        required property var modelData
                        Layout.fillWidth: true
                        deviceData: modelData
                        deviceCategory: "connected"
                    }
                }
            }

            ListPagination {
                id: connectedPages
                Layout.topMargin: M3Tokens.spacing.extraSmall
                model: BluetoothService.connectedDevices
            }

            // Paired devices
            SectionLabel {
                visible: BluetoothService.enabled && BluetoothService.pairedDevices.length > 0
                text: I18n.tr("Paired")
                supportingText: String(BluetoothService.pairedDevices.length)
            }

            SegmentedGroup {
                visible: BluetoothService.enabled && BluetoothService.pairedDevices.length > 0

                Repeater {
                    model: pairedPages.items

                    BluetoothDeviceRow {
                        required property var modelData
                        Layout.fillWidth: true
                        deviceData: modelData
                        deviceCategory: "paired"
                    }
                }
            }

            ListPagination {
                id: pairedPages
                Layout.topMargin: M3Tokens.spacing.extraSmall
                model: BluetoothService.pairedDevices
            }

            // Available devices
            SectionLabel {
                visible: BluetoothService.enabled
                text: I18n.tr("Available devices")
                supportingText: BluetoothService.availableDevices.length > 0 ? String(BluetoothService.availableDevices.length) : ""
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: root.initialLoading && BluetoothService.availableDevices.length === 0 ? M3Tokens.dp(104) : 0
                visible: root.initialLoading && BluetoothService.availableDevices.length === 0
                opacity: root.initialLoading ? 1 : 0
                clip: true

                Column {
                    anchors.centerIn: parent
                    spacing: M3Tokens.spacing.small

                    M3.LoadingIndicator {
                        anchors.horizontalCenter: parent.horizontalCenter
                        running: root.initialLoading
                        accessibleName: I18n.tr("Searching for available Bluetooth devices")
                    }

                    M3.Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        role: "bodySmall"
                        text: I18n.tr("Searching for nearby devices")
                        color: M3Tokens.color.m3onSurfaceVariant
                    }
                }

                Behavior on Layout.preferredHeight {
                    enabled: M3Motion.activeFor(root)
                    M3.SpatialAnim {
                        speed: M3Motion.fast
                        schemeOverride: "standard"
                    }
                }
                Behavior on opacity {
                    enabled: M3Motion.activeFor(root)
                    M3.EffectsAnim {
                        speed: M3Motion.fast
                    }
                }
            }

            SegmentedGroup {
                visible: BluetoothService.enabled

                Repeater {
                    model: availablePages.items

                    BluetoothDeviceRow {
                        required property var modelData
                        Layout.fillWidth: true
                        deviceData: modelData
                        deviceCategory: "available"
                    }
                }

                SettingsRow {
                    Layout.fillWidth: true
                    visible: !root.initialLoading && !root.refreshLoading && BluetoothService.availableDevices.length === 0
                    iconName: "search_off"
                    title: I18n.tr("No available devices found")
                }
            }

            ListPagination {
                id: availablePages
                Layout.topMargin: M3Tokens.spacing.extraSmall
                model: BluetoothService.availableDevices
            }

            // Adapters & visibility
            SectionLabel {
                text: I18n.tr("Adapters")
                supportingText: BluetoothService.discovering ? I18n.tr("Scanning") : ""
            }

            SegmentedGroup {
                Repeater {
                    model: adapterPages.items

                    SettingsRow {
                        required property var modelData
                        Layout.fillWidth: true
                        iconName: modelData.blocked ? "bluetooth_disabled" : "settings_bluetooth"
                        title: modelData.name || modelData.id || I18n.tr("Bluetooth adapter")
                        supportingText: modelData.blocked ? I18n.tr("Blocked by rfkill") : modelData.enabled ? modelData.state : I18n.tr("Off")
                        highlighted: modelData.enabled

                        trailing: M3.Switch {
                            checked: modelData.enabled
                            enabled: !modelData.blocked && !BluetoothService.busy
                            accessibleName: I18n.tr("Toggle adapter ") + (modelData.name || modelData.id)
                            onToggled: isChecked => BluetoothService.setAdapterEnabled(modelData, isChecked)
                        }
                    }
                }

                SettingsRow {
                    Layout.fillWidth: true
                    visible: BluetoothService.available
                    iconName: "visibility"
                    title: I18n.tr("Allow discovery")
                    supportingText: I18n.tr("Let nearby devices find this computer")
                    enabled: BluetoothService.enabled

                    trailing: M3.Switch {
                        checked: BluetoothService.discoverable
                        enabled: BluetoothService.enabled && !BluetoothService.busy
                        accessibleName: I18n.tr("Bluetooth discoverability")
                        onToggled: isChecked => BluetoothService.setDiscoverable(isChecked)
                    }
                }

                SettingsRow {
                    Layout.fillWidth: true
                    visible: BluetoothService.available
                    iconName: "handshake"
                    title: I18n.tr("Allow pairing")
                    enabled: BluetoothService.enabled

                    trailing: M3.Switch {
                        checked: BluetoothService.pairable
                        enabled: BluetoothService.enabled && !BluetoothService.busy
                        accessibleName: I18n.tr("Bluetooth pairing")
                        onToggled: isChecked => BluetoothService.setPairable(isChecked)
                    }
                }
            }

            ListPagination {
                id: adapterPages
                Layout.topMargin: M3Tokens.spacing.extraSmall
                model: BluetoothService.adapters
            }

            // Bottom scroll clearance for rounded viewport mask
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: M3Tokens.dp(24)
            }
        }
    }

    MaterialDialog {
        id: forgetDialog

        width: Math.min(M3Tokens.dp(320), root.width - M3Tokens.dp(32))
        x: Math.round((root.width - width) / 2)
        y: Math.round((root.height - height) / 2)
        dialogTitle: I18n.tr("Forget Bluetooth device")
        messageText: root.pendingForgetDevice ? I18n.tr("This will delete the pairing information for “%1”.").arg(root.pendingForgetDevice.name) : ""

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
                    onClicked: {
                        forgetDialog.close();
                        root.pendingForgetDevice = null;
                    }
                }

                M3.Button {
                    size: "s"
                    variant: "filled"
                    tone: "error"
                    text: I18n.tr("Forget")
                    onClicked: {
                        const target = root.pendingForgetDevice;
                        forgetDialog.close();
                        root.pendingForgetDevice = null;
                        if (target)
                            BluetoothService.forgetDevice(target);
                    }
                }
            }
        }
    }

    component BluetoothDeviceRow: SettingsRow {
        id: deviceRow

        required property var deviceData
        property string deviceCategory: ""
        readonly property bool canManage: deviceRow.deviceData.paired || deviceRow.deviceData.bonded || deviceRow.deviceData.trusted

        iconName: BluetoothDeviceIcon.iconName(deviceData)
        title: deviceData.name
        supportingText: root.deviceSupportingText(deviceData)
        highlighted: deviceData.connected
        enabled: !deviceData.blocked

        trailing: RowLayout {
            spacing: M3Tokens.spacing.extraSmall

            M3.Button {
                size: "xs"
                variant: "tonal"
                visible: !deviceRow.deviceData.blocked
                enabled: !BluetoothService.busy
                text: deviceRow.deviceCategory === "connected" ? I18n.tr("Disconnect") : deviceRow.deviceCategory === "paired" ? I18n.tr("Connect") : I18n.tr("Pair")
                onClicked: {
                    if (deviceRow.deviceCategory === "connected")
                        BluetoothService.disconnectDevice(deviceRow.deviceData);
                    else if (deviceRow.deviceCategory === "paired")
                        BluetoothService.connectDevice(deviceRow.deviceData);
                    else
                        BluetoothService.pairDevice(deviceRow.deviceData);
                }
            }

            M3.IconButton {
                visible: deviceRow.canManage
                size: "xs"
                variant: "standard"
                enabled: !BluetoothService.busy
                icon: "more_vert"
                accessibleName: I18n.tr("Bluetooth device action")
                onClicked: deviceMenu.open()

                StyledMenu {
                    id: deviceMenu

                    StyledMenuItem {
                        iconName: "verified_user"
                        checkable: true
                        checked: !!deviceRow.deviceData.trusted
                        text: I18n.tr("Trust device")
                        onTriggered: BluetoothService.setDeviceTrusted(deviceRow.deviceData, !deviceRow.deviceData.trusted)
                    }

                    StyledMenuItem {
                        iconName: "power_settings_new"
                        checkable: true
                        checked: !!deviceRow.deviceData.wakeAllowed
                        text: I18n.tr("Wake computer")
                        onTriggered: BluetoothService.setDeviceWakeAllowed(deviceRow.deviceData, !deviceRow.deviceData.wakeAllowed)
                    }

                    StyledMenuItem {
                        iconName: "delete"
                        destructive: true
                        text: I18n.tr("Forget device")
                        onTriggered: {
                            root.pendingForgetDevice = deviceRow.deviceData;
                            forgetDialog.open();
                        }
                    }
                }
            }
        }
    }
}
