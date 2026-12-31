pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.ui
import qs.services
import qs.services.net
import qs.services.shell
import qs.services.surfaces
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences
import "../components"
import ".."
import "../sections"

// Network shell (M3 Expressive × Noctalia density): matches ConnectedDevicesPage
// with in-window SettingsPageHost subpages (overview | saved | add | profile),
// removing the discordant standalone NetworkConfigWindow popup. Nearby Wi-Fi
// list expands naturally with inline password entry right beneath the selected
// row, and Connection information renders as a compact 2-column spec grid.
Item {
    id: root

    readonly property bool rendersPageTitle: true
    property bool showCompactBack: false
    property bool presentationActive: false
    property var parentModal: null

    property string currentView: "overview" // "overview" | "saved" | "add" | "profile"
    property string profileReturnView: "overview"
    property var selectedProfile: null

    property var passwordTarget: null
    property string passwordDraft: ""
    property bool showAllNearby: false
    property bool initialLoadAttempted: false
    property bool initialLoading: false

    signal compactBackRequested

    readonly property var searchLeaf: currentView === "overview" ? overviewPage.flickable : subpageLoader.item ? (subpageLoader.item.searchLeaf || subpageLoader.item) : root

    readonly property var nearbyNetworks: NetworkService.nearbyWifiNetworks.filter(network => !network.active)
    readonly property var visibleNearbyNetworks: root.showAllNearby ? root.nearbyNetworks : root.nearbyNetworks.slice(0, 6)
    readonly property var activeNetwork: NetworkService.activeNetwork
    readonly property string activeConnectionKey: activeNetwork ? [activeNetwork.type, activeNetwork.deviceName, activeNetwork.name].join(":") : ""
    readonly property bool runtimeMatchesActive: activeNetwork !== null && NetworkService.runtimeDetails.interfaceName === String(activeNetwork.deviceName || "")
    readonly property bool multipleWifiDevices: NetworkService.wifiDevices.length > 1

    readonly property var unconfiguredWiredDevices: NetworkService.wiredDevices.filter(device => {
        return !NetworkService.wiredProfiles.some(profile => profile.deviceName === device.deviceName);
    })

    readonly property var connectionSpecs: {
        const active = root.activeNetwork;
        const details = NetworkService.runtimeDetails;
        const match = root.runtimeMatchesActive;
        const items = [
            {
                "label": I18n.tr("Interface"),
                "value": active ? (active.deviceName || "—") : "—"
            },
            {
                "label": I18n.tr("IP address"),
                "value": match && details.addresses && details.addresses.length > 0 ? details.addresses.join(", ") : "—"
            },
            {
                "label": I18n.tr("Gateway"),
                "value": match && details.gateway ? details.gateway : "—"
            },
            {
                "label": I18n.tr("DNS"),
                "value": match && details.dns && details.dns.length > 0 ? details.dns.join(", ") : "—"
            },
            {
                "label": I18n.tr("MAC"),
                "value": active && active.address ? active.address : "—"
            }
        ];
        if (active && active.type === "wifi") {
            items.push({
                "label": I18n.tr("Security type"),
                "value": active.security || I18n.tr("Unknown")
            });
            items.push({
                "label": I18n.tr("Frequency"),
                "value": match && details.frequency ? details.frequency : "—"
            });
        } else if (active && active.type === "wired") {
            items.push({
                "label": I18n.tr("Link speed"),
                "value": active.linkSpeed > 0 ? I18n.tr("%1 Mbps").arg(active.linkSpeed) : "—"
            });
        }
        return items;
    }

    function clearPasswordPrompt() {
        root.passwordDraft = "";
        root.passwordTarget = null;
    }

    function beginInitialLoad() {
        if (root.initialLoadAttempted || !NetworkService.available || !NetworkService.wifiAvailable || !NetworkService.wifiEnabled)
            return;

        root.initialLoadAttempted = true;
        root.initialLoading = root.nearbyNetworks.length === 0;
        if (root.initialLoading)
            initialLoadTimer.restart();
    }

    function finishInitialLoad() {
        root.initialLoading = false;
        initialLoadTimer.stop();
    }

    function connectivityException() {
        if (NetworkService.captivePortal)
            return I18n.tr("Sign-in required");
        if (NetworkService.limitedConnectivity)
            return I18n.tr("Limited connection");
        if (NetworkService.connected && NetworkService.connectivityKnown && !NetworkService.internetAvailable)
            return I18n.tr("No internet connection");
        return "";
    }

    function activeWifiDetails() {
        const details = [I18n.tr("Signal %1%").arg(NetworkService.signalStrength)];
        const exception = root.activeNetwork && root.activeNetwork.type === "wifi" ? root.connectivityException() : "";
        if (exception.length > 0)
            details.push(exception);
        return details.join(" · ");
    }

    function nearbyWifiDetails(network) {
        const details = [I18n.tr("Signal %1%").arg(network.strength)];
        if (root.multipleWifiDevices)
            details.push(network.deviceName);
        return details.join(" · ");
    }

    function profileForTarget(target) {
        if (!target)
            return null;

        let profiles = [];
        if (target.nativeSettings) {
            profiles = target.type === "wired" ? NetworkService.wiredProfiles : NetworkService.savedWifiProfiles;
            return profiles.find(profile => profile.uuid === target.uuid) || null;
        }
        if (target.type === "wired") {
            const interfaceName = String(target.deviceName || target.name || "");
            profiles = NetworkService.wiredProfiles.filter(profile => profile.deviceName === interfaceName);
        } else {
            profiles = target.profiles || [];
        }
        if (profiles.length === 0)
            return null;

        const activeUuid = root.runtimeMatchesActive ? String(NetworkService.runtimeDetails.connectionUuid || "") : "";
        const activeProfile = profiles.find(profile => activeUuid.length > 0 && profile.uuid === activeUuid) || null;
        if (activeProfile)
            return activeProfile;

        return profiles.length === 1 || !target.connected ? profiles[0] : null;
    }

    function wiredDeviceForProfile(profile) {
        if (!profile)
            return null;
        return NetworkService.wiredDevices.find(device => device.deviceName === profile.deviceName) || null;
    }

    function refreshRuntimeDetails() {
        if (root.activeNetwork && String(root.activeNetwork.deviceName || "").length > 0)
            NetworkService.requestRuntimeDetails(root.activeNetwork);
        else
            NetworkService.releaseRuntimeDetails();
    }

    function openProfileTarget(target, returnView) {
        const profile = root.profileForTarget(target) || target;
        if (!profile)
            return;
        root.selectedProfile = profile;
        root.profileReturnView = returnView || "overview";
        root.currentView = "profile";
    }

    function handleBack() {
        if (root.currentView === "profile") {
            root.currentView = root.profileReturnView || "overview";
            return true;
        }
        if (root.currentView !== "overview") {
            root.currentView = "overview";
            return true;
        }
        return false;
    }

    function closeChildWindows() {
        if (subpageLoader.item && typeof subpageLoader.item.closeChildWindows === "function")
            subpageLoader.item.closeChildWindows();
        root.clearPasswordPrompt();
        root.currentView = "overview";
    }

    onActiveConnectionKeyChanged: root.refreshRuntimeDetails()
    onNearbyNetworksChanged: {
        if (root.nearbyNetworks.length > 0)
            root.finishInitialLoad();
    }

    Component.onCompleted: {
        NetworkService.acquireScan("control-center-network");
        root.refreshRuntimeDetails();
        Qt.callLater(root.beginInitialLoad);
    }

    Component.onDestruction: {
        root.clearPasswordPrompt();
        initialLoadTimer.stop();
        NetworkService.releaseRuntimeDetails();
        NetworkService.releaseScan("control-center-network");
    }

    Connections {
        target: NetworkService

        function onOperationSucceeded(operation) {
            if (operation === "connect" || operation === "disconnect")
                root.refreshRuntimeDetails();
        }

        function onProfileWriteSucceeded(uuid) {
            root.refreshRuntimeDetails();
        }

        function onWifiEnabledChanged() {
            if (!NetworkService.wifiEnabled) {
                root.finishInitialLoad();
                root.initialLoadAttempted = false;
                root.clearPasswordPrompt();
            } else {
                Qt.callLater(root.beginInitialLoad);
            }
        }
    }

    Timer {
        id: initialLoadTimer

        interval: 4000
        repeat: false
        onTriggered: root.initialLoading = false
    }

    SettingsPageHost {
        id: subpageLoader

        anchors.fill: parent
        visible: root.currentView !== "overview"
        presentationActive: root.presentationActive && root.currentView !== "overview"
        source: {
            if (root.currentView === "saved")
                return Qt.resolvedUrl("SavedNetworksPage.qml");
            if (root.currentView === "add")
                return Qt.resolvedUrl("AddNetworkPage.qml");
            if (root.currentView === "profile")
                return Qt.resolvedUrl("../sections/NetworkProfileEditor.qml");
            return "";
        }
        onLoaded: {
            if (!item)
                return;
            if ("parentModal" in item)
                item.parentModal = root.parentModal;
            if (root.currentView === "profile" && "target" in item)
                item.target = root.selectedProfile;
        }

        Connections {
            target: subpageLoader.item
            ignoreUnknownSignals: true

            function onReturnRequested() {
                root.handleBack();
            }

            function onCompleted() {
                root.currentView = "overview";
            }

            function onProfileForgotten() {
                root.handleBack();
            }

            function onDetailRequested(profile) {
                root.openProfileTarget(profile, "saved");
            }
        }
    }

    // Inline Wi-Fi row with trailing saved/lock indicators and optional
    // password expansion directly beneath the tapped row.
    component WifiListRow: ConnectedRect {
        id: wifiListRow

        required property var modelData
        readonly property bool isPasswordTarget: root.passwordTarget !== null
            && root.passwordTarget.ssid === modelData.ssid
            && root.passwordTarget.deviceName === modelData.deviceName

        Layout.fillWidth: true
        implicitHeight: rowColumn.implicitHeight + M3Tokens.padding.medium * 2

        M3.StateLayer {
            id: stateLayer
            anchors.fill: parent
            enabled: !wifiListRow.isPasswordTarget
            color: M3Tokens.color.m3onSurface
            hovered: rowPress.containsMouse
            pressed: rowPress.pressed
        }

        MouseArea {
            id: rowPress

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => {
                if (!wifiListRow.isPasswordTarget)
                    stateLayer.startRipple(mouse.x, mouse.y);
            }
            onReleased: stateLayer.finishRipple()
            onCanceled: stateLayer.clearRipple()
            onClicked: {
                if (wifiListRow.modelData.isSecure && !wifiListRow.modelData.known) {
                    if (wifiListRow.isPasswordTarget) {
                        root.clearPasswordPrompt();
                    } else {
                        root.passwordDraft = "";
                        root.passwordTarget = wifiListRow.modelData;
                    }
                } else {
                    root.clearPasswordPrompt();
                    NetworkService.connectToWifiNetwork(wifiListRow.modelData);
                }
            }
        }

        ColumnLayout {
            id: rowColumn

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: M3Tokens.padding.largeIncreased
            anchors.rightMargin: M3Tokens.padding.largeIncreased
            spacing: M3Tokens.spacing.small

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.small

                MaterialSymbol {
                    text: NetworkService.wifiStrengthIcon(wifiListRow.modelData.strength)
                    iconSize: M3Tokens.size.iconM
                    fill: 1
                    color: M3Tokens.color.m3onSurfaceVariant
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: wifiListRow.modelData.ssid
                        color: M3Tokens.color.m3onSurface
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                        font.weight: M3Tokens.type.baseline.bodyMedium.weight
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.nearbyWifiDetails(wifiListRow.modelData)
                        color: M3Tokens.color.m3onSurfaceVariant
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                        elide: Text.ElideRight
                    }
                }

                MaterialSymbol {
                    visible: wifiListRow.modelData.known
                    text: "bookmark"
                    iconSize: M3Tokens.size.iconS
                    fill: 1
                    color: M3Tokens.color.m3onSurfaceVariant
                }

                MaterialSymbol {
                    visible: wifiListRow.modelData.isSecure
                    text: "lock"
                    iconSize: M3Tokens.size.iconS
                    fill: 1
                    color: M3Tokens.color.m3onSurfaceVariant
                }
            }

            // Inline password prompt attached directly to the chosen network row.
            ColumnLayout {
                visible: wifiListRow.isPasswordTarget
                Layout.fillWidth: true
                Layout.topMargin: M3Tokens.spacing.extraSmall
                spacing: M3Tokens.spacing.small

                OutlinedTextField {
                    id: inlinePasswordField

                    Layout.fillWidth: true
                    labelText: I18n.tr("Password for %1").arg(wifiListRow.modelData.ssid)
                    passwordToggle: true
                    text: root.passwordDraft
                    errorText: text.length > 0 && text.length < 8 ? I18n.tr("Password must be at least 8 characters") : ""
                    onTextChanged: {
                        if (wifiListRow.isPasswordTarget)
                            root.passwordDraft = text;
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: M3Tokens.spacing.small

                    Item {
                        Layout.fillWidth: true
                    }

                    M3.Button {
                        size: "s"
                        variant: "text"
                        text: I18n.tr("Cancel")
                        onClicked: root.clearPasswordPrompt()
                    }

                    M3.Button {
                        size: "s"
                        variant: "filled"
                        text: I18n.tr("Connect")
                        enabled: root.passwordDraft.length >= 8 && !NetworkService.busy
                        onClicked: {
                            const target = wifiListRow.modelData;
                            const secret = root.passwordDraft;
                            root.clearPasswordPrompt();
                            NetworkService.changePassword(target, secret);
                        }
                    }
                }
            }
        }
    }

    NexusPageBase {
        id: overviewPage

        anchors.fill: parent
        visible: root.currentView === "overview"
        showCompactBack: root.showCompactBack
        title: SpotlightCatalog.title("network")
        onCompactBackRequested: root.compactBackRequested()

        ColumnLayout {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: overviewPage.cappedWidth
            spacing: M3Tokens.dp(2)

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
                visible: !NetworkService.available || NetworkService.lastError.length > 0
                tone: "error"
                message: NetworkService.lastError.length > 0 ? NetworkService.lastError : I18n.tr("Network service unavailable")
            }

            // 1. Wired connections
            PreferenceHeader {
                id: wiredHeader

                first: true
                visible: NetworkService.wiredDevices.length > 0
                text: I18n.tr("Wired connections")

                SettingsSearchAnchor {
                    target: wiredHeader
                    anchorId: "network.section.wired-connections"
                }
            }

            PreferenceGroup {
                visible: NetworkService.wiredDevices.length > 0

                Repeater {
                    model: NetworkService.wiredProfiles

                    delegate: PreferenceAction {
                        id: wiredRow

                        required property var modelData
                        readonly property var device: root.wiredDeviceForProfile(modelData)
                        readonly property string detailText: {
                            const details = [];
                            const interfaceName = String(modelData.deviceName || "");
                            if (interfaceName.length > 0)
                                details.push(interfaceName);
                            if (!device)
                                return details.join(" · ");
                            if (!device.hasLink) {
                                details.push(I18n.tr("Network cable unplugged"));
                                return details.join(" · ");
                            }
                            if (device.connected && device.linkSpeed > 0)
                                details.push(I18n.tr("%1 Mbps").arg(device.linkSpeed));
                            if (device.connected && root.activeNetwork && root.activeNetwork.type === "wired" && root.activeNetwork.deviceName === device.deviceName) {
                                const exception = root.connectivityException();
                                if (exception.length > 0)
                                    details.push(exception);
                            }
                            return details.join(" · ");
                        }

                        icon: device && device.connected ? "link" : "link_off"
                        text: modelData.name || modelData.deviceName || I18n.tr("Wired network")
                        subtext: detailText
                        onClicked: root.openProfileTarget(modelData, "overview")
                    }
                }

                Repeater {
                    model: root.unconfiguredWiredDevices

                    delegate: PreferenceInfo {
                        required property var modelData

                        icon: modelData.connected ? "link" : "link_off"
                        label: modelData.name || I18n.tr("Wired network")
                        subtext: modelData.hasLink ? I18n.tr("No editable connection") : I18n.tr("Network cable unplugged")
                    }
                }
            }

            // 2. Wi-Fi master & active connection
            PreferenceHeader {
                id: wifiHeader

                first: NetworkService.wiredDevices.length === 0
                text: I18n.tr("Wi-Fi")

                SettingsSearchAnchor {
                    target: wifiHeader
                    anchorId: "network.section.wi-fi"
                }
            }

            PreferenceGroup {
                PreferenceToggle {
                    icon: NetworkService.wifiEnabled ? "wifi" : "wifi_off"
                    text: I18n.tr("Wi-Fi")
                    subtext: !NetworkService.available ? "" : !NetworkService.wifiAvailable ? I18n.tr("No wireless adapter detected") : !NetworkService.wifiHardwareEnabled ? I18n.tr("Disabled by a hardware switch or rfkill") : ""
                    checked: NetworkService.wifiEnabled
                    enabled: NetworkService.available && NetworkService.wifiAvailable && NetworkService.wifiHardwareEnabled && !NetworkService.busy
                    onToggled: NetworkService.setWifiEnabled(checked)
                }

                PreferenceAction {
                    visible: NetworkService.wifiEnabled && NetworkService.activeWifi !== null
                    icon: "signal_wifi_4_bar"
                    text: NetworkService.activeWifi ? NetworkService.activeWifi.ssid : ""
                    subtext: root.activeWifiDetails()
                    enabled: root.profileForTarget(NetworkService.activeWifi) !== null
                    trailingIcon: root.profileForTarget(NetworkService.activeWifi) !== null ? "settings" : ""
                    onClicked: root.openProfileTarget(NetworkService.activeWifi, "overview")
                }
            }

            // 3. Nearby networks (natural adaptive height, no trapped 308dp inner scroll)
            PreferenceHeader {
                visible: NetworkService.wifiEnabled
                text: I18n.tr("Nearby networks")

                M3.LoadingIndicator {
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.initialLoading
                    running: visible
                    contained: false
                    size: M3Tokens.dp(18)
                }

                M3.Button {
                    visible: !root.initialLoading && root.nearbyNetworks.length > 6
                    size: "xs"
                    variant: "text"
                    text: root.showAllNearby ? I18n.tr("Show fewer") : I18n.tr("Show all (%1)").arg(root.nearbyNetworks.length)
                    onClicked: root.showAllNearby = !root.showAllNearby
                }
            }

            PreferenceGroup {
                visible: NetworkService.wifiEnabled

                PreferenceInfo {
                    visible: root.initialLoading
                    icon: "radar"
                    label: I18n.tr("Searching for nearby networks")
                }

                PreferenceInfo {
                    visible: !root.initialLoading && root.nearbyNetworks.length === 0
                    icon: "search_off"
                    label: I18n.tr("No nearby networks found")
                }

                Repeater {
                    model: root.initialLoading ? [] : root.visibleNearbyNetworks

                    delegate: WifiListRow {}
                }
            }

            // 4. Other settings
            PreferenceHeader {
                text: I18n.tr("Other settings")
            }

            PreferenceGroup {
                PreferenceAction {
                    id: savedNetworksRow

                    icon: "bookmark"
                    text: I18n.tr("Saved networks")
                    subtext: NetworkService.savedWifiProfiles.length > 0 ? I18n.tr("%1 saved").arg(NetworkService.savedWifiProfiles.length) : ""
                    onClicked: root.currentView = "saved"

                    SettingsSearchAnchor {
                        target: savedNetworksRow
                        anchorId: "network.section.other-settings"
                    }
                }

                PreferenceAction {
                    icon: "add"
                    text: I18n.tr("Add network")
                    onClicked: root.currentView = "add"
                }
            }

            // 5. Connection information (Noctalia compact 2-column spec grid)
            PreferenceHeader {
                text: I18n.tr("Connection information")
            }

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
                visible: NetworkService.runtimeDetailsError.length > 0
                tone: "error"
                message: NetworkService.runtimeDetailsError
            }

            PreferenceGroup {
                ConnectedRect {
                    id: specCard

                    Layout.fillWidth: true
                    implicitHeight: specGrid.implicitHeight + M3Tokens.padding.medium * 2

                    SettingsSearchAnchor {
                        target: specCard
                        anchorId: "network.section.connection-information"
                    }

                    GridLayout {
                        id: specGrid

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: M3Tokens.padding.largeIncreased
                        anchors.rightMargin: M3Tokens.padding.largeIncreased
                        columns: width < M3Tokens.dp(460) ? 1 : 2
                        columnSpacing: M3Tokens.spacing.large
                        rowSpacing: M3Tokens.spacing.small

                        Repeater {
                            model: root.connectionSpecs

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
        }
    }
}
