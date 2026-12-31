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
    readonly property bool isActive: root.foreground && WidgetState.sidebarView(root.roleId) === "network"
    property bool scanLeaseAcquired: false
    property bool initialLoadAttempted: false
    property bool initialLoading: false
    property bool refreshLoading: false
    property var pendingForgetNetwork: null
    readonly property bool networkUsable: NetworkService.available && NetworkService.wifiAvailable && NetworkService.wifiEnabled
    readonly property var savedWifiProfiles: NetworkService.savedWifiProfiles
    readonly property var availableWifiNetworks: NetworkService.availableWifiNetworks
    readonly property bool linearLoading: NetworkService.busy && !refreshLoading
    readonly property string stateMessage: {
        if (NetworkService.lastError.length > 0)
            return NetworkService.lastError;
        if (!NetworkService.available)
            return I18n.tr("NetworkManager is currently unavailable");
        if (!NetworkService.wifiAvailable)
            return I18n.tr("No Wi-Fi device detected");
        if (!NetworkService.wifiHardwareEnabled)
            return I18n.tr("Wi-Fi is blocked by a hardware switch or rfkill");
        if (!NetworkService.wifiEnabled)
            return I18n.tr("Wi-Fi is off");
        return "";
    }

    function beginInitialLoad() {
        if (!root.isActive || !root.networkUsable || root.initialLoadAttempted)
            return;
        initialLoadTimer.stop();
        root.initialLoadAttempted = true;
        initialLoading = NetworkService.availableWifiNetworks.length === 0;
        if (initialLoading)
            initialLoadTimer.restart();
    }

    function finishTransientLoading() {
        initialLoading = false;
        refreshLoading = false;
        initialLoadTimer.stop();
        refreshTimer.stop();
    }

    function updateScanLease() {
        if (isActive && !scanLeaseAcquired) {
            NetworkService.acquireScan("right-sidebar-network");
            scanLeaseAcquired = true;
            Qt.callLater(root.beginInitialLoad);
        } else if (!isActive && scanLeaseAcquired) {
            NetworkService.releaseScan("right-sidebar-network");
            scanLeaseAcquired = false;
            finishTransientLoading();
            NetworkService.cancelPasswordRequest(null);
        }
    }

    function requestRefresh() {
        if (!root.networkUsable || root.refreshLoading)
            return;
        initialLoading = false;
        initialLoadTimer.stop();
        refreshLoading = true;
        refreshTimer.restart();
        NetworkService.requestScan();
    }

    function connectivityText() {
        const parts = [];
        if (NetworkService.captivePortal)
            parts.push(I18n.tr("Network sign-in required"));
        else if (NetworkService.limitedConnectivity)
            parts.push(I18n.tr("Network connectivity is limited"));
        else if (NetworkService.internetAvailable)
            parts.push(I18n.tr("Connected"));
        else if (NetworkService.connected)
            parts.push(I18n.tr("No internet access"));
        else
            parts.push(I18n.tr("No active connection"));
        if (NetworkService.wifiConnected && NetworkService.activeWifi) {
            parts.push(NetworkService.signalStrength + "%");
            parts.push(NetworkService.activeWifi.isSecure ? I18n.tr("Protected") : I18n.tr("Open"));
            if (NetworkService.activeWifi.deviceName)
                parts.push(NetworkService.activeWifi.deviceName);
        }
        return parts.join(" · ");
    }

    function savedProfileDetails(profile) {
        const details = [];
        const profileName = String(profile.name || "");
        const ssid = String(profile.ssid || "");
        if (profileName.length > 0 && profileName !== ssid)
            details.push(ssid);
        if (profile.ipv4Method === "manual")
            details.push(I18n.tr("Manual IPv4"));
        else if (profile.customDns)
            details.push(I18n.tr("DHCP + custom DNS"));
        else
            details.push(I18n.tr("Automatic (DHCP)"));
        if (profile.autoconnect)
            details.push(I18n.tr("Connect automatically"));
        return details.join(" · ");
    }

    function forgetTargetLabel(target) {
        if (!target)
            return "";
        const name = String(target.name || target.ssid || "");
        if (!target.uuid)
            return name;
        const details = root.savedProfileDetails(target);
        return details.length > 0 ? name + " · " + details : name;
    }

    title: I18n.tr("Network")
    icon: "wifi"
    busy: root.linearLoading
    showBackButton: true
    backAction: () => WidgetState.setSidebarView(root.roleId, SidebarPolicy.defaultView(root.roleId))
    onIsActiveChanged: updateScanLease()
    onAvailableWifiNetworksChanged: {
        if (NetworkService.availableWifiNetworks.length > 0)
            root.finishTransientLoading();
    }
    Component.onCompleted: updateScanLease()
    Component.onDestruction: {
        if (scanLeaseAcquired)
            NetworkService.releaseScan("right-sidebar-network");
        NetworkService.cancelPasswordRequest(null);
    }

    Connections {
        target: NetworkService
        function onWifiEnabledChanged() {
            if (!NetworkService.wifiEnabled)
                root.finishTransientLoading();
            else if (root.isActive)
                Qt.callLater(root.beginInitialLoad);
        }
        function onOperationFailed(operation, message) {
            if (operation === "scan") {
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
        interval: 4000
        repeat: false
        onTriggered: root.refreshLoading = false
    }

    headerTools: RowLayout {
        spacing: M3Tokens.spacing.extraSmall

        M3.IconButton {
            size: "s"
            variant: "standard"
            enabled: root.networkUsable && !root.refreshLoading
            icon: "refresh"
            accessibleName: I18n.tr("Refresh network list")
            onClicked: root.requestRefresh()
        }

        M3.Switch {
            checked: NetworkService.wifiEnabled
            enabled: NetworkService.available && NetworkService.wifiAvailable && NetworkService.wifiHardwareEnabled && !NetworkService.busy
            accessibleName: I18n.tr("Wi-Fi switch")
            onToggled: isChecked => NetworkService.setWifiEnabled(isChecked)
        }
    }

    SidebarFlickable {
        id: sidebarScroll
        maskCornerRadius: M3Tokens.shape.large
        maskTopCorners: true
        maskBottomCorners: true
        refreshEnabled: root.isActive && root.networkUsable && !NetworkService.busy
        refreshing: root.refreshLoading
        onRefreshRequested: root.requestRefresh()

        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: width
        contentHeight: networkContent.implicitHeight + sidebarScroll.contentTopInset

        ColumnLayout {
            id: networkContent
            y: sidebarScroll.contentTopInset
            width: parent.width
            spacing: 0

            // Merged active connection hero card (replaces duplicate status + details sections)
            SettingsRow {
                Layout.fillWidth: true
                first: true
                last: true
                iconName: NetworkService.wifiIconName("lan")
                title: NetworkService.activeNetwork ? NetworkService.activeConnection : I18n.tr("Not connected")
                supportingText: root.connectivityText()
                highlighted: NetworkService.connected

                trailing: RowLayout {
                    spacing: M3Tokens.spacing.extraSmall

                    M3.Button {
                        visible: NetworkService.activeWifi !== null
                        size: "xs"
                        variant: "tonal"
                        text: I18n.tr("Disconnect")
                        enabled: !NetworkService.busy
                        onClicked: NetworkService.disconnectWifiNetwork()
                    }

                    MaterialSymbol {
                        visible: NetworkService.activeWifi === null
                        text: NetworkService.internetAvailable ? "language" : NetworkService.captivePortal ? "captive_portal" : "public_off"
                        iconSize: M3Tokens.size.iconS
                        color: NetworkService.connected ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurfaceVariant
                    }
                }
            }

            M3.Button {
                Layout.fillWidth: true
                Layout.topMargin: M3Tokens.spacing.small
                visible: NetworkService.captivePortal
                size: "s"
                variant: "filled"
                text: I18n.tr("Open network portal")
                onClicked: {
                    WidgetState.closeAllPopups();
                    NetworkService.openPublicWifiPortal();
                }
            }

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.topMargin: M3Tokens.spacing.small
                visible: root.stateMessage.length > 0
                tone: NetworkService.lastError.length > 0 ? "error" : "info"
                message: root.stateMessage
            }

            // Wired connections
            SectionLabel {
                visible: NetworkService.wiredDevices.length > 0
                text: I18n.tr("Wired connections")
            }

            SegmentedGroup {
                visible: NetworkService.wiredDevices.length > 0

                Repeater {
                    model: wiredPages.items

                    SettingsRow {
                        required property var modelData
                        Layout.fillWidth: true
                        title: modelData.name
                        iconName: "lan"
                        highlighted: modelData.connected
                        supportingText: !modelData.hasLink ? I18n.tr("Network cable unplugged") : modelData.linkSpeed > 0 ? I18n.tr("%1 Mbps").arg(modelData.linkSpeed) : ""
                        trailing: M3.Button {
                            size: "xs"
                            variant: "tonal"
                            text: modelData.connected ? I18n.tr("Disconnect") : I18n.tr("Connect")
                            enabled: modelData.hasLink && !NetworkService.busy
                            onClicked: {
                                if (modelData.connected)
                                    NetworkService.disconnectNetwork(modelData);
                                else
                                    NetworkService.connectNetwork(modelData);
                            }
                        }
                    }
                }
                ListPagination {
                    id: wiredPages
                    model: NetworkService.wiredDevices
                }
            }

            // Available networks
            SectionLabel {
                visible: root.networkUsable
                text: I18n.tr("Available networks")
                supportingText: I18n.tr("%n network(s)", NetworkService.availableWifiNetworks.length)
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: root.initialLoading ? M3Tokens.dp(104) : 0
                visible: root.initialLoading
                opacity: root.initialLoading ? 1 : 0
                clip: true

                Column {
                    anchors.centerIn: parent
                    spacing: M3Tokens.spacing.small

                    M3.LoadingIndicator {
                        anchors.horizontalCenter: parent.horizontalCenter
                        running: root.initialLoading
                        accessibleName: I18n.tr("Searching for available networks")
                    }

                    M3.Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        role: "bodySmall"
                        text: I18n.tr("Searching for available networks")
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
                visible: root.networkUsable

                Repeater {
                    model: availablePages.items

                    WifiNetworkItem {
                        required property var modelData
                        Layout.fillWidth: true
                        wifiNetwork: modelData
                    }
                }

                SettingsRow {
                    Layout.fillWidth: true
                    visible: !root.initialLoading && !root.refreshLoading && NetworkService.availableWifiNetworks.length === 0
                    iconName: "search_off"
                    title: I18n.tr("No available networks found")
                }
            }

            ListPagination {
                id: availablePages
                Layout.topMargin: M3Tokens.spacing.extraSmall
                model: NetworkService.availableWifiNetworks
            }

            // Saved networks
            SectionLabel {
                visible: root.networkUsable && root.savedWifiProfiles.length > 0
                text: I18n.tr("Saved networks")
            }

            SegmentedGroup {
                visible: root.networkUsable && root.savedWifiProfiles.length > 0

                Repeater {
                    model: savedPages.items

                    SavedWifiProfileItem {
                        required property var modelData
                        Layout.fillWidth: true
                        profile: modelData
                    }
                }
            }

            ListPagination {
                id: savedPages
                Layout.topMargin: M3Tokens.spacing.extraSmall
                model: root.savedWifiProfiles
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
        dialogTitle: I18n.tr("Forget network")
        messageText: root.pendingForgetNetwork ? I18n.tr("This will delete the saved connection for “%1”.").arg(root.forgetTargetLabel(root.pendingForgetNetwork)) : ""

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
                        root.pendingForgetNetwork = null;
                    }
                }

                M3.Button {
                    size: "s"
                    variant: "filled"
                    tone: "error"
                    text: I18n.tr("Forget")
                    onClicked: {
                        const target = root.pendingForgetNetwork;
                        forgetDialog.close();
                        root.pendingForgetNetwork = null;
                        if (target) {
                            if (target.uuid && target.nativeSettings)
                                NetworkService.forgetProfile(target);
                            else
                                NetworkService.forgetNetwork(target);
                        }
                    }
                }
            }
        }
    }

    component SavedWifiProfileItem: SettingsRow {
        id: profileRoot

        required property var profile
        readonly property bool targetBusy: NetworkService.connectTargetUuid.length > 0 && NetworkService.connectTargetUuid === String(profile.uuid || "")

        iconName: NetworkService.wifiStrengthIcon(profile.strength)
        title: profile.name || profile.ssid
        supportingText: root.savedProfileDetails(profile)
        interactive: !NetworkService.busy
        onClicked: NetworkService.connectProfile(profileRoot.profile)

        trailing: RowLayout {
            spacing: M3Tokens.spacing.extraSmall

            M3.LoadingIndicator {
                visible: profileRoot.targetBusy
                running: profileRoot.targetBusy
                size: M3Tokens.dp(20)
                accessibleName: I18n.tr("Connecting")
            }

            M3.IconButton {
                size: "xs"
                variant: "standard"
                enabled: !NetworkService.busy
                icon: "more_vert"
                accessibleName: I18n.tr("Network action")
                onClicked: profileMenu.open()

                StyledMenu {
                    id: profileMenu

                    StyledMenuItem {
                        iconName: "delete"
                        destructive: true
                        text: I18n.tr("Forget network")
                        onTriggered: {
                            root.pendingForgetNetwork = profileRoot.profile;
                            forgetDialog.open();
                        }
                    }
                }
            }
        }
    }

    component WifiNetworkItem: M3.MorphSurface {
        id: itemRoot

        required property var wifiNetwork
        property bool isSegmentedRow: true
        property bool first: true
        property bool last: true
        property bool showPassword: false
        readonly property bool networkActive: !!wifiNetwork.active
        readonly property bool networkSecure: !!wifiNetwork.isSecure
        readonly property bool networkKnown: !!wifiNetwork.known
        readonly property bool networkAskingPassword: !!wifiNetwork.askingPassword
        readonly property bool targetBusy: NetworkService.wifiConnectTarget && NetworkService.wifiConnectTarget.ssid === wifiNetwork.ssid
        readonly property real promptHeight: networkAskingPassword ? passwordContent.implicitHeight + M3Tokens.padding.medium : 0
        readonly property real outerRadius: M3Tokens.shape.large
        readonly property real innerRadius: M3Tokens.shape.extraSmall

        function submitPassword() {
            const password = passwordField.text;
            if (password.length === 0)
                return;
            passwordField.clear();
            passwordField.focus = false;
            showPassword = false;
            NetworkService.changePassword(wifiNetwork, password);
        }

        implicitHeight: rowInner.implicitHeight + promptHeight
        height: implicitHeight
        tonalElevation: 2
        animateRadius: true
        radiusAnimSpeed: M3Motion.fast
        clip: true
        surfaceColor: networkActive ? M3Tokens.color.m3primaryContainer : M3Tokens.color.m3surfaceContainerHigh
        topLeftRadius: networkActive || networkAskingPassword || first ? outerRadius : innerRadius
        topRightRadius: networkActive || networkAskingPassword || first ? outerRadius : innerRadius
        bottomLeftRadius: networkActive || networkAskingPassword || last ? outerRadius : innerRadius
        bottomRightRadius: networkActive || networkAskingPassword || last ? outerRadius : innerRadius

        onNetworkAskingPasswordChanged: {
            if (!networkAskingPassword) {
                passwordField.clear();
                passwordField.focus = false;
                showPassword = false;
            }
        }

        SettingsRow {
            id: rowInner
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            first: itemRoot.first
            last: itemRoot.last && !itemRoot.networkAskingPassword
            iconName: NetworkService.wifiStrengthIcon(wifiNetwork.strength)
            title: wifiNetwork.ssid
            supportingText: networkActive
                ? I18n.tr("Connected · ") + wifiNetwork.strength + "%"
                : (networkKnown ? I18n.tr("Saved · ") : "") + (networkSecure ? wifiNetwork.security : I18n.tr("Open network")) + " · " + wifiNetwork.strength + "%"
            interactive: !NetworkService.busy && !networkAskingPassword
            highlighted: networkActive
            onClicked: NetworkService.connectToWifiNetwork(itemRoot.wifiNetwork)

            trailing: RowLayout {
                spacing: M3Tokens.spacing.extraSmall

                MaterialSymbol {
                    visible: itemRoot.networkSecure && !itemRoot.networkActive
                    text: "lock"
                    iconSize: M3Tokens.dp(18)
                    color: M3Tokens.color.m3onSurfaceVariant
                }

                M3.LoadingIndicator {
                    visible: itemRoot.targetBusy
                    running: itemRoot.targetBusy
                    size: M3Tokens.dp(20)
                    accessibleName: I18n.tr("Connecting")
                }

                M3.IconButton {
                    visible: itemRoot.networkKnown
                    size: "xs"
                    variant: "standard"
                    enabled: !NetworkService.busy
                    icon: "more_vert"
                    accessibleName: I18n.tr("Network action")
                    onClicked: networkMenu.open()

                    StyledMenu {
                        id: networkMenu

                        StyledMenuItem {
                            visible: itemRoot.networkActive
                            iconName: "link_off"
                            text: I18n.tr("Disconnect")
                            onTriggered: NetworkService.disconnectNetwork(itemRoot.wifiNetwork)
                        }

                        StyledMenuItem {
                            iconName: "delete"
                            destructive: true
                            text: I18n.tr("Forget network")
                            onTriggered: {
                                root.pendingForgetNetwork = itemRoot.wifiNetwork;
                                forgetDialog.open();
                            }
                        }
                    }
                }
            }
        }

        Item {
            height: itemRoot.promptHeight
            opacity: itemRoot.networkAskingPassword ? 1 : 0
            clip: true

            anchors {
                left: parent.left
                right: parent.right
                top: rowInner.bottom
            }

            ColumnLayout {
                id: passwordContent
                spacing: M3Tokens.spacing.small

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    leftMargin: M3Tokens.padding.medium
                    rightMargin: M3Tokens.padding.medium
                    topMargin: M3Tokens.padding.small
                }

                M3.TextField {
                    id: passwordField
                    Layout.fillWidth: true
                    variant: "outlined"
                    placeholderText: I18n.tr("Network password")
                    echoMode: itemRoot.showPassword ? TextInput.Normal : TextInput.Password
                    inputMethodHints: Qt.ImhSensitiveData
                    enabled: !NetworkService.busy
                    trailingIcon: itemRoot.showPassword ? "visibility_off" : "visibility"
                    trailingClickable: true
                    onTrailingClicked: itemRoot.showPassword = !itemRoot.showPassword
                    onAccepted: itemRoot.submitPassword()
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
                        onClicked: NetworkService.cancelPasswordRequest(itemRoot.wifiNetwork)
                    }

                    M3.Button {
                        size: "s"
                        variant: "filled"
                        text: I18n.tr("Connect")
                        onClicked: itemRoot.submitPassword()
                    }
                }
            }

            Behavior on height {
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

        Behavior on height {
            enabled: M3Motion.activeFor(root)
            M3.SpatialAnim {
                speed: M3Motion.fast
                schemeOverride: "standard"
            }
        }
    }
}
