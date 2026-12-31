pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.net
import qs.services.shell
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences
import "../components"
import qs.ui.containers

// Connection profile editor subpage (in-window NexusPageBase with confirmed
// Forget dialog and padded IPv4 form fields).
NexusPageBase {
    id: root

    title: root.profile ? (root.profile.ssid || root.profile.name || I18n.tr("Network profile")) : I18n.tr("Network profile")
    isSubPage: true

    readonly property Item searchLeaf: root.flickable
    property var parentModal: null
    property var target: null

    readonly property bool isWired: target && target.type === "wired"
    property bool profileRemoved: false
    readonly property var profile: {
        if (!target || profileRemoved)
            return null;
        if (target.nativeSettings) {
            const profiles = isWired ? NetworkService.wiredProfiles : NetworkService.savedWifiProfiles;
            return profiles.find(item => item.uuid === target.uuid) || null;
        }
        const currentNetwork = !isWired ? NetworkService.allWifiNetworks.find(item => item.deviceName === target.deviceName && item.ssid === target.ssid) : null;
        const currentProfiles = currentNetwork ? currentNetwork.profiles : target.profiles;
        if (currentProfiles && currentProfiles.length > 0)
            return currentProfiles[0];
        if (isWired) {
            const interfaceName = String(target.deviceName || target.name || "");
            for (const wiredProfile of NetworkService.wiredProfiles) {
                if (wiredProfile.deviceName === interfaceName)
                    return wiredProfile;
            }
        }
        return null;
    }
    readonly property var nativeNetwork: target && target.nativeNetwork ? target.nativeNetwork : profile ? profile.nativeNetwork : null
    readonly property bool connectionIsActive: !!(nativeNetwork && nativeNetwork.connected)
    readonly property var wiredDevice: isWired && profile ? NetworkService.wiredDevices.find(device => device.deviceName === profile.deviceName) || null : null

    property var original: null
    property string loadedProfileUuid: ""
    property string mode: "auto"
    property string address: ""
    property string gateway: ""
    property string dns: ""
    property bool autoconnect: true
    property bool addressTouched: false
    property bool gatewayTouched: false
    property bool dnsTouched: false
    property bool saving: false
    property string errorMessage: ""
    property string successMessage: ""

    readonly property bool dirty: original && (mode !== original.method || address.trim() !== original.address || gateway.trim() !== original.gateway || normalizeDns(dns) !== normalizeDns(original.dns) || autoconnect !== original.autoconnect)
    readonly property bool addressValid: mode !== "manual" || validCidr(address)
    readonly property bool gatewayValid: mode !== "manual" || gateway.trim() === "" || validIpv4(gateway.trim())
    readonly property bool dnsValid: mode === "auto" || (mode === "manual" && normalizeDns(dns).length === 0) || (normalizeDns(dns).length > 0 && normalizeDns(dns).split(",").every(value => validIpv4(value)))
    readonly property bool formValid: addressValid && gatewayValid && dnsValid

    signal returnRequested
    signal profileForgotten

    onBackRequested: root.returnRequested()

    function validIpv4(value) {
        const parts = String(value || "").split(".");
        if (parts.length !== 4)
            return false;
        return parts.every(part => /^\d{1,3}$/.test(part) && Number(part) >= 0 && Number(part) <= 255);
    }

    function validCidr(value) {
        const pieces = String(value || "").trim().split("/");
        return pieces.length === 2 && validIpv4(pieces[0]) && /^\d{1,2}$/.test(pieces[1]) && Number(pieces[1]) >= 0 && Number(pieces[1]) <= 32;
    }

    function normalizeDns(value) {
        return String(value || "").trim().split(/[\s,]+/).filter(item => item.length > 0).join(",");
    }

    function loadProfile() {
        root.addressTouched = false;
        root.gatewayTouched = false;
        root.dnsTouched = false;
        const snapshot = NetworkService.profileSnapshot(root.profile);
        if (!snapshot) {
            root.original = null;
            root.loadedProfileUuid = "";
            return;
        }
        root.loadedProfileUuid = String(root.profile.uuid || "");
        root.original = snapshot;
        root.mode = snapshot.method;
        root.address = snapshot.address;
        root.gateway = snapshot.gateway;
        root.dns = snapshot.dns;
        root.autoconnect = snapshot.autoconnect;
    }

    function resetEditor() {
        root.profileRemoved = false;
        root.saving = false;
        root.errorMessage = "";
        root.successMessage = "";
        root.loadProfile();
    }

    Component.onCompleted: root.resetEditor()
    onTargetChanged: root.resetEditor()
    onProfileChanged: {
        const uuid = String(root.profile ? root.profile.uuid || "" : "");
        if (uuid === root.loadedProfileUuid)
            return;
        if (root.target && root.target.nativeSettings && uuid.length === 0 && root.loadedProfileUuid.length > 0) {
            root.profileRemoved = true;
            root.original = null;
            root.loadedProfileUuid = "";
            root.profileForgotten();
            return;
        }
        const discardedChanges = root.dirty;
        root.loadProfile();
        if (discardedChanges)
            root.errorMessage = I18n.tr("The active network profile changed; unapplied changes were discarded");
    }

    Item {
        width: parent.width
        implicitHeight: contentColumn.implicitHeight

        Connections {
            target: NetworkService

            function onProfileWriteSucceeded(uuid) {
                if (!root.profile || uuid !== root.profile.uuid)
                    return;
                root.saving = false;
                root.errorMessage = "";
                root.successMessage = root.nativeNetwork && root.nativeNetwork.connected ? I18n.tr("Profile saved; reconnect to fully apply the new IPv4 settings") : I18n.tr("Profile saved");
                root.loadProfile();
            }

            function onProfileWriteFailed(uuid, message) {
                if (!root.profile || uuid !== root.profile.uuid)
                    return;
                root.saving = false;
                root.successMessage = "";
                root.errorMessage = message;
            }

            function onProfileForgetSucceeded(uuid) {
                if (!root.target || uuid !== String(root.target.uuid || ""))
                    return;
                root.profileRemoved = true;
                root.profileForgotten();
            }

            function onProfileForgetFailed(uuid, message) {
                if (!root.target || uuid !== String(root.target.uuid || ""))
                    return;
                root.errorMessage = message;
            }
        }

        ColumnLayout {
            id: contentColumn

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: root.cappedWidth
            spacing: M3Tokens.dp(2)

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
                visible: root.errorMessage.length > 0
                tone: "error"
                message: root.errorMessage
            }

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
                visible: root.successMessage.length > 0
                tone: "info"
                iconName: "check_circle"
                message: root.successMessage
            }

            // Status & primary actions card
            PreferenceGroup {
                ConnectedRect {
                    Layout.fillWidth: true
                    implicitHeight: statusRow.implicitHeight + M3Tokens.padding.medium * 2

                    RowLayout {
                        id: statusRow

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: M3Tokens.padding.largeIncreased
                        anchors.rightMargin: M3Tokens.padding.largeIncreased
                        spacing: M3Tokens.spacing.small

                        MaterialSymbol {
                            text: root.isWired ? (root.connectionIsActive ? "link" : "link_off") : (root.connectionIsActive ? "wifi" : "bookmark")
                            iconSize: M3Tokens.size.iconM
                            fill: 1
                            color: root.connectionIsActive ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: root.connectionIsActive ? I18n.tr("Connected") : I18n.tr("Saved profile")
                            color: M3Tokens.color.m3onSurface
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                            font.weight: M3Tokens.type.baseline.bodyMedium.weight
                        }

                        M3.Button {
                            size: "xs"
                            variant: "tonal"
                            visible: root.connectionIsActive
                            text: I18n.tr("Disconnect")
                            icon: "link_off"
                            enabled: !NetworkService.busy
                            onClicked: NetworkService.disconnectNetwork(root.target)
                        }

                        M3.Button {
                            size: "xs"
                            variant: "filled"
                            visible: root.nativeNetwork && !root.connectionIsActive
                            text: I18n.tr("Connect")
                            icon: "link"
                            enabled: !NetworkService.busy && (!root.isWired || root.wiredDevice && root.wiredDevice.hasLink)
                            onClicked: {
                                if (root.profile)
                                    NetworkService.connectProfile(root.profile);
                                else
                                    NetworkService.connectNetwork(root.target, null);
                            }
                        }

                        M3.Button {
                            size: "xs"
                            variant: "outlined"
                            tone: "error"
                            visible: root.profile !== null && !root.isWired
                            text: I18n.tr("Forget")
                            icon: "delete"
                            enabled: !NetworkService.busy && !root.saving
                            onClicked: forgetDialog.open()
                        }
                    }
                }
            }

            // Basic information
            PreferenceHeader {
                text: I18n.tr("Basic information")
            }

            PreferenceGroup {
                PreferenceInfo {
                    icon: "badge"
                    label: I18n.tr("Profile name")
                    value: root.profile ? root.profile.name : I18n.tr("No editable profile")
                }

                PreferenceInfo {
                    visible: !root.isWired
                    icon: "wifi"
                    label: I18n.tr("SSID")
                    value: root.profile ? root.profile.ssid : "—"
                }

                PreferenceInfo {
                    icon: "settings_ethernet"
                    label: I18n.tr("Interface")
                    value: root.profile ? root.profile.deviceName : root.target ? root.target.deviceName || root.target.name : "—"
                }
            }

            // IPv4
            PreferenceHeader {
                visible: root.profile !== null
                text: I18n.tr("IPv4")
            }

            PreferenceGroup {
                visible: root.profile !== null

                PreferenceToggle {
                    icon: "sync"
                    text: I18n.tr("Connect automatically")
                    checked: root.autoconnect
                    onToggled: root.autoconnect = checked
                }

                PreferenceSelect {
                    icon: "dns"
                    label: I18n.tr("IP assignment")
                    model: [
                        {
                            "label": I18n.tr("Automatic (DHCP)"),
                            "value": "auto"
                        },
                        {
                            "label": I18n.tr("DHCP + custom DNS"),
                            "value": "auto-dns"
                        },
                        {
                            "label": I18n.tr("Manual"),
                            "value": "manual"
                        }
                    ]
                    currentValue: root.mode
                    inputRegionService: PopupInputRegionService
                    onSelected: value => {
                        root.mode = value;
                    }
                }

                ConnectedRect {
                    visible: root.mode === "manual"
                    Layout.fillWidth: true
                    implicitHeight: manualColumn.implicitHeight + M3Tokens.padding.medium * 2

                    ColumnLayout {
                        id: manualColumn

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: M3Tokens.padding.largeIncreased
                        anchors.rightMargin: M3Tokens.padding.largeIncreased
                        spacing: M3Tokens.spacing.small

                        OutlinedTextField {
                            Layout.fillWidth: true
                            labelText: I18n.tr("IPv4 address / CIDR")
                            text: root.address
                            errorText: root.addressTouched && !root.addressValid ? I18n.tr("Enter a valid IPv4 CIDR, such as 192.168.1.50/24") : ""
                            onTextChanged: root.address = text
                            onEditingFinished: root.addressTouched = true
                        }

                        OutlinedTextField {
                            Layout.fillWidth: true
                            labelText: I18n.tr("Gateway")
                            text: root.gateway
                            errorText: root.gatewayTouched && !root.gatewayValid ? I18n.tr("Enter a valid IPv4 gateway") : ""
                            onTextChanged: root.gateway = text
                            onEditingFinished: root.gatewayTouched = true
                        }
                    }
                }

                ConnectedRect {
                    visible: root.mode !== "auto"
                    Layout.fillWidth: true
                    implicitHeight: dnsField.implicitHeight + M3Tokens.padding.medium * 2

                    OutlinedTextField {
                        id: dnsField

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: M3Tokens.padding.largeIncreased
                        anchors.rightMargin: M3Tokens.padding.largeIncreased
                        labelText: I18n.tr("DNS")
                        text: root.dns
                        errorText: root.dnsTouched && !root.dnsValid ? I18n.tr("Enter at least one valid IPv4 DNS address") : ""
                        onTextChanged: root.dns = text
                        onEditingFinished: root.dnsTouched = true
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: M3Tokens.spacing.medium
                visible: root.profile && (root.dirty || root.saving)
                spacing: M3Tokens.spacing.small

                Item {
                    Layout.fillWidth: true
                }

                M3.LoadingIndicator {
                    Layout.preferredWidth: M3Tokens.dp(24)
                    Layout.preferredHeight: M3Tokens.dp(24)
                    size: M3Tokens.dp(24)
                    contained: false
                    running: root.saving
                    visible: root.saving
                }

                M3.Button {
                    size: "s"
                    variant: "filled"
                    text: I18n.tr("Apply")
                    icon: "save"
                    enabled: root.dirty && root.formValid && !root.saving
                    onClicked: {
                        root.errorMessage = "";
                        root.successMessage = "";
                        root.saving = NetworkService.writeProfile(root.profile, {
                            "method": root.mode,
                            "address": root.address.trim(),
                            "gateway": root.gateway.trim(),
                            "dns": root.normalizeDns(root.dns),
                            "autoconnect": root.autoconnect
                        });
                    }
                }
            }
        }

        MaterialDialog {
            id: forgetDialog

            anchors.centerIn: Overlay.overlay
            width: Math.min(M3Tokens.dp(420), root.width - M3Tokens.padding.large * 2)
            dialogTitle: root.profile ? I18n.tr("Forget “%1”?").arg(root.profile.ssid || root.profile.name) : I18n.tr("Forget network?")
            messageText: I18n.tr("This removes the saved Wi-Fi profile and password for this network.")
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
                        text: I18n.tr("Forget")
                        enabled: root.profile !== null && !NetworkService.busy && !root.saving
                        onClicked: {
                            root.errorMessage = "";
                            forgetDialog.close();
                            if (root.profile)
                                NetworkService.forgetProfile(root.profile);
                        }
                    }
                }
            }
        }
    }
}
