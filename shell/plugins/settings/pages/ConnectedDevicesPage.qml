pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import qs.services.net
import qs.services.shell
import qs.services.surfaces
import qs.commons.i18n
import qs.ui.preferences
import ".."

// Connected devices shell (M3 Expressive): uses PreferenceGroup across all
// sections, fixes the single-adapter orphan toggle bug, and cleanly collapses
// secondary groups when Bluetooth is powered off.
Item {
    id: root

    readonly property bool rendersPageTitle: true
    property bool showCompactBack: false
    property int searchRequestSerial: -1
    property string currentView: "overview" // "overview", "pairing", "device"
    property string selectedAddress: ""
    property string selectedAdapterId: ""
    property bool presentationActive: false
    property var parentModal: null
    readonly property bool subpageLoaded: subpageLoader.ready

    signal compactBackRequested

    readonly property var searchLeaf: currentView === "overview" ? overviewPage.flickable : subpageLoader.item ? (subpageLoader.item.searchLeaf || subpageLoader.item) : root

    function openSearchPath(path, serial) {
        const section = path.length ? path[0] : "overview";
        if (searchRequestSerial !== serial) {
            searchRequestSerial = serial;
            if (section === "bluetooth-pairing")
                root.currentView = "pairing";
            else
                root.currentView = "overview";
        }
        if (section === "bluetooth-pairing" && root.currentView !== "pairing")
            return "cancelled";
        if (section === "overview" && root.currentView !== "overview")
            return "cancelled";
        if (root.currentView === "overview")
            return "ready";
        if (!subpageLoader.ready || !subpageLoader.item)
            return "loading";
        return typeof subpageLoader.item.openSearchPath === "function" ? subpageLoader.item.openSearchPath(path.slice(1), serial) : "ready";
    }

    function openSection(section) {
        const wanted = String(section || "");
        if (wanted === "bluetooth-pairing") {
            root.currentView = "pairing";
            return true;
        }
        root.currentView = "overview";
        return false;
    }

    onCurrentViewChanged: {
        if (SettingsSearch.searchTarget && !SettingsSearch.applyingSearch && searchRequestSerial === SettingsSearch.searchSerial)
            SettingsSearch.cancelSearch();
        SettingsSearch.retrySearch();
    }

    function closeChildWindows() {
        if (subpageLoader.item && typeof subpageLoader.item.closeChildWindows === "function")
            subpageLoader.item.closeChildWindows();
        root.currentView = "overview";
    }

    function handleBack() {
        if (root.currentView !== "overview") {
            root.currentView = "overview";
            return true;
        }
        return false;
    }

    readonly property var savedDevices: BluetoothService.devices.filter(device => device.paired || device.bonded || device.trusted)

    readonly property string statusMessage: {
        if (BluetoothService.lastError.length > 0)
            return BluetoothService.lastError;
        if (!BluetoothService.available)
            return I18n.tr("No Bluetooth adapter detected or BlueZ is unavailable");
        if (BluetoothService.blocked)
            return I18n.tr("The Bluetooth adapter is blocked by rfkill");
        return "";
    }

    function deviceStatus(device) {
        if (device.blocked)
            return I18n.tr("Blocked");
        if (device.connected)
            return device.batteryAvailable ? I18n.tr("Connected · %1%").arg(device.batteryLevel) : I18n.tr("Connected");
        return "";
    }

    SettingsPageHost {
        id: subpageLoader

        anchors.fill: parent
        visible: root.currentView !== "overview"
        presentationActive: root.presentationActive && root.currentView !== "overview"
        source: {
            if (root.currentView === "pairing")
                return Qt.resolvedUrl("BluetoothPairingPage.qml");
            if (root.currentView === "device")
                return Qt.resolvedUrl("BluetoothDevicePage.qml");
            return "";
        }
        onLoaded: {
            SettingsSearch.retrySearch();
            if (!item)
                return;
            if ("parentModal" in item)
                item.parentModal = root.parentModal;
            if ("deviceAddress" in item)
                item.deviceAddress = root.selectedAddress;
            if ("deviceAdapterId" in item)
                item.deviceAdapterId = root.selectedAdapterId;
        }

        Connections {
            target: subpageLoader.item
            ignoreUnknownSignals: true
            function onReturnRequested() {
                root.currentView = "overview";
            }
        }
    }

    NexusPageBase {
        id: overviewPage

        anchors.fill: parent
        visible: root.currentView === "overview"
        showCompactBack: root.showCompactBack
        title: SpotlightCatalog.title("connected-devices")
        onCompactBackRequested: root.compactBackRequested()

        ColumnLayout {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: overviewPage.cappedWidth
            spacing: M3Tokens.dp(2)

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
                visible: root.statusMessage.length > 0
                tone: BluetoothService.lastError.length > 0 || !BluetoothService.available ? "error" : "warning"
                message: root.statusMessage
            }

            // Master switch leads the page cleanly.
            PreferenceGroup {
                PreferenceToggle {
                    icon: BluetoothService.enabled ? "bluetooth" : "bluetooth_disabled"
                    text: I18n.tr("Bluetooth")
                    subtext: BluetoothService.enabled ? I18n.tr("%1 saved").arg(root.savedDevices.length) : I18n.tr("Turn on to manage and pair devices")
                    checked: BluetoothService.enabled
                    enabled: BluetoothService.available && !BluetoothService.blocked && !BluetoothService.busy
                    onToggled: BluetoothService.setBluetoothEnabled(checked)
                }
            }

            // Saved devices
            PreferenceHeader {
                id: savedHeader

                visible: BluetoothService.enabled
                text: I18n.tr("Saved devices")

                SettingsSearchAnchor {
                    target: savedHeader
                    anchorId: "connected-devices.section.saved-devices"
                }
            }

            PreferenceGroup {
                visible: BluetoothService.enabled

                Repeater {
                    model: root.savedDevices

                    delegate: PreferenceAction {
                        required property var modelData

                        icon: BluetoothDeviceIcon.iconName(modelData)
                        text: modelData.name
                        subtext: root.deviceStatus(modelData)
                        enabled: BluetoothService.enabled
                        onClicked: {
                            root.selectedAddress = modelData.address;
                            root.selectedAdapterId = modelData.adapterId;
                            root.currentView = "device";
                        }
                    }
                }

                PreferenceInfo {
                    visible: root.savedDevices.length === 0
                    icon: "devices_other"
                    label: I18n.tr("No saved devices")
                }

                PreferenceAction {
                    enabled: BluetoothService.available && BluetoothService.enabled && !BluetoothService.blocked && !BluetoothService.busy
                    icon: "add"
                    text: I18n.tr("Pair new device")
                    onClicked: root.currentView = "pairing"
                }
            }

            // Bluetooth adapter (hidden completely when <= 1 adapter exists)
            PreferenceHeader {
                id: adapterHeader

                visible: BluetoothService.enabled && BluetoothService.adapters.length > 1
                text: I18n.tr("Bluetooth adapter")

                SettingsSearchAnchor {
                    target: adapterHeader
                    anchorId: "connected-devices.section.bluetooth-adapter"
                }
            }

            PreferenceGroup {
                visible: BluetoothService.enabled && BluetoothService.adapters.length > 1

                Repeater {
                    model: BluetoothService.adapters

                    delegate: PreferenceToggle {
                        required property var modelData

                        icon: modelData.blocked ? "bluetooth_disabled" : "settings_bluetooth"
                        text: modelData.name || modelData.id || I18n.tr("Bluetooth adapter")
                        subtext: modelData.blocked ? I18n.tr("%1 · Blocked by rfkill").arg(modelData.id) : modelData.id
                        checked: modelData.enabled
                        enabled: !modelData.blocked && !BluetoothService.busy
                        onToggled: BluetoothService.setAdapterEnabled(modelData, checked)
                    }
                }
            }

            // Advanced settings
            PreferenceHeader {
                id: advancedHeader

                visible: BluetoothService.enabled
                text: I18n.tr("Advanced settings")

                SettingsSearchAnchor {
                    target: advancedHeader
                    anchorId: "connected-devices.section.advanced-settings"
                }
            }

            PreferenceGroup {
                visible: BluetoothService.enabled

                PreferenceToggle {
                    icon: "visibility"
                    text: I18n.tr("Allow discovery")
                    subtext: I18n.tr("Let nearby devices see this computer")
                    checked: BluetoothService.discoverable
                    enabled: BluetoothService.enabled && !BluetoothService.busy
                    onToggled: BluetoothService.setDiscoverable(checked)
                }

                PreferenceToggle {
                    icon: "handshake"
                    text: I18n.tr("Allow pairing")
                    subtext: I18n.tr("Accept incoming pairing requests")
                    checked: BluetoothService.pairable
                    enabled: BluetoothService.enabled && !BluetoothService.busy
                    onToggled: BluetoothService.setPairable(checked)
                }
            }
        }
    }
}
