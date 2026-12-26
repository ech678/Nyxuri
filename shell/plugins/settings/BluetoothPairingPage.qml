pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences
import qs.ui.legacy

// Pair new device subpage (T3 M4): NexusPageBase subpage with its own back
// arrow; the discovery lease follows page-readiness, presentation and radio
// state exactly as before. Available-device rows carry a per-row pairing
// spinner — a trailing-state no atom holds — so they stay custom connected
// rows in the Caelestia list shape.
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("connected-devices.bluetooth-pairing")
    isSubPage: true

    // Window contract surface — consumed by the ConnectedDevices shell.
    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false
    property bool pageReady: false
    property bool discoveryLeaseAcquired: false
    property string pendingAddress: ""

    signal returnRequested

    function promptCardState() {
        return {
            visible: pairingPromptCard.visible,
            width: Math.round(pairingPromptCard.width),
            height: Math.round(pairingPromptCard.height),
            prompt: BluetoothPairingAgent.promptActive
        };
    }

    onBackRequested: root.returnRequested()

    function updateDiscoveryLease() {
        const requested = root.pageReady && root.presentationActive && BluetoothService.available && BluetoothService.enabled;
        if (requested && !root.discoveryLeaseAcquired) {
            BluetoothService.acquireDiscovery("control-center-bluetooth-pairing");
            root.discoveryLeaseAcquired = true;
        } else if (!requested && root.discoveryLeaseAcquired) {
            BluetoothService.releaseDiscovery("control-center-bluetooth-pairing");
            root.discoveryLeaseAcquired = false;
        }
    }

    function closeChildWindows() {
        if (root.discoveryLeaseAcquired) {
            BluetoothService.releaseDiscovery("control-center-bluetooth-pairing");
            root.discoveryLeaseAcquired = false;
        }
    }

    onPresentationActiveChanged: root.updateDiscoveryLease()
    Component.onCompleted: {
        root.pageReady = true;
        root.updateDiscoveryLease();
    }
    Component.onDestruction: root.closeChildWindows()

    Item {
        anchors.fill: parent

        Connections {
            function onAvailableChanged() {
                root.updateDiscoveryLease();
                if (!BluetoothService.available)
                    root.returnRequested();
            }

            function onEnabledChanged() {
                root.updateDiscoveryLease();
                if (!BluetoothService.enabled)
                    root.returnRequested();
            }

            function onOperationStarted(operation) {
                if (operation === "pair")
                    BluetoothPairingAgent.start();
            }

            function onOperationSucceeded(operation) {
                if (operation === "pair" && root.pendingAddress.length > 0) {
                    root.pendingAddress = "";
                    root.returnRequested();
                }
            }

            function onOperationFailed(operation, message) {
                if (operation === "pair")
                    root.pendingAddress = "";
            }

            target: BluetoothService
        }
    }

    component NearbyDeviceRow: ConnectedRect {
        id: nearbyRow

        required property var modelData
        required property int index

        Layout.fillWidth: true
        implicitHeight: nearbyRowLayout.implicitHeight + NexusStyle.padding.medium * 2
        first: nearbyRow.index === 0
        last: nearbyRow.index === nearbyList.count - 1

        M3.StateLayer {
            id: stateLayer
            anchors.fill: parent
            enabled: rowPress.enabled
            color: M3Tokens.color.m3onSurface
            hovered: rowPress.containsMouse
            pressed: rowPress.pressed
        }

        MouseArea {
            id: rowPress

            anchors.fill: parent
            enabled: !BluetoothService.busy && !nearbyRow.modelData.blocked
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => stateLayer.startRipple(mouse.x, mouse.y)
            onReleased: stateLayer.finishRipple()
            onCanceled: stateLayer.finishRipple()
            onClicked: {
                root.pendingAddress = nearbyRow.modelData.address;
                BluetoothPairingAgent.start();
                BluetoothService.pairDevice(nearbyRow.modelData);
            }
        }

        RowLayout {
            id: nearbyRowLayout

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: M3Tokens.padding.largeIncreased
            anchors.rightMargin: M3Tokens.padding.largeIncreased
            spacing: M3Tokens.spacing.large

            MaterialSymbol {
                text: BluetoothDeviceIcon.iconName(nearbyRow.modelData)
                iconSize: M3Tokens.size.iconM
                fill: 1
                color: M3Tokens.color.m3onSurfaceVariant
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.dp(2)

                StyledText {
                    Layout.fillWidth: true
                    text: nearbyRow.modelData.name
                    color: M3Tokens.color.m3onSurface
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: nearbyRow.modelData.pairing ? I18n.tr("Pairing…") : nearbyRow.modelData.address
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                    elide: Text.ElideRight
                }
            }

            MaterialLoadingIndicator {
                visible: nearbyRow.modelData.pairing
                Layout.preferredWidth: visible ? NexusStyle.icon.medium : 0
                Layout.preferredHeight: visible ? NexusStyle.icon.medium : 0
                running: visible
                contained: false
                accessibleName: I18n.tr("Pairing %1").arg(nearbyRow.modelData.name)
            }
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: BluetoothService.lastError.length > 0
            tone: "error"
            message: BluetoothService.lastError
        }

        ConnectedRect {
            id: pairingPromptCard

            Layout.fillWidth: true
            first: true
            last: true
            visible: BluetoothPairingAgent.promptActive
            implicitHeight: Math.max(140, pairingPromptContent.implicitHeight + NexusStyle.padding.medium * 2)
            color: Appearance.colors.colSurfaceContainerHigh

            ColumnLayout {
                id: pairingPromptContent

                anchors.fill: parent
                anchors.margins: NexusStyle.padding.largeIncreased
                spacing: NexusStyle.padding.small

                RowLayout {
                    Layout.fillWidth: true
                    spacing: NexusStyle.padding.small

                    MaterialSymbol {
                        text: BluetoothPairingAgent.requestKind === "pin" ? "pin" : "lock"
                        iconSize: NexusStyle.icon.medium
                        fill: 1
                        color: Appearance.colors.colPrimary
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: BluetoothPairingAgent.requestLabel
                        font.pixelSize: NexusStyle.font.bodyLarge
                        color: Appearance.colors.colOnSurface
                    }

                    StyledText {
                        visible: BluetoothPairingAgent.deviceName.length > 0
                        text: BluetoothPairingAgent.deviceName
                        font.pixelSize: NexusStyle.font.bodySmall
                        color: Appearance.colors.colOnSurfaceVariant
                    }
                }

                StyledText {
                    visible: BluetoothPairingAgent.passkey.length > 0
                    text: BluetoothPairingAgent.passkey
                    font.pixelSize: NexusStyle.font.displayMedium
                    font.weight: Font.DemiBold
                    font.features: {
                        "tnum": 1
                    }
                    color: Appearance.colors.colPrimary
                }

                MaterialFilledTextField {
                    id: pairingCodeField

                    Layout.fillWidth: true
                    visible: BluetoothPairingAgent.requestKind === "passkey" || BluetoothPairingAgent.requestKind === "pin"
                    labelText: BluetoothPairingAgent.requestKind === "pin" ? I18n.tr("PIN code") : I18n.tr("Passkey")
                    placeholderText: I18n.tr("Numbers only")
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: NexusStyle.padding.small

                    Item {
                        Layout.fillWidth: true
                    }

                    M3.Button {
                        size: "s"
                        variant: "text"
                        text: I18n.tr("Cancel")
                        onClicked: BluetoothPairingAgent.stop()
                    }

                    M3.Button {
                        size: "s"
                        variant: "tonal"
                        text: I18n.tr("Reject")
                        onClicked: BluetoothPairingAgent.reject()
                    }

                    M3.Button {
                        size: "s"
                        variant: "filled"
                        text: BluetoothPairingAgent.requestKind === "passkey" || BluetoothPairingAgent.requestKind === "pin" ? I18n.tr("Submit") : I18n.tr("Confirm")
                        enabled: BluetoothPairingAgent.requestKind !== "passkey" && BluetoothPairingAgent.requestKind !== "pin" || pairingCodeField.text.length > 0
                        onClicked: {
                            if (BluetoothPairingAgent.requestKind === "passkey")
                                BluetoothPairingAgent.submitPasskey(pairingCodeField.text);
                            else if (BluetoothPairingAgent.requestKind === "pin")
                                BluetoothPairingAgent.submitPin(pairingCodeField.text);
                            else
                                BluetoothPairingAgent.accept();
                        }
                    }
                }
            }
        }

        PreferenceHeader {
            id: nearbyHeader

            first: BluetoothPairingAgent.promptActive !== true
            text: I18n.tr("Nearby devices")

            SettingsSearchAnchor {
                id: searchAnchor0
                target: nearbyHeader
                anchorId: "connected-devices.bluetooth-pairing.section.nearby-devices"
            }
        }

        PreferenceInfo {
            first: true
            icon: BluetoothService.discovering ? "radar" : "search_off"
            label: BluetoothService.discovering ? I18n.tr("Searching for nearby devices") : I18n.tr("Waiting for Bluetooth scan")

            MaterialLoadingIndicator {
                anchors.right: parent.right
                anchors.rightMargin: NexusStyle.padding.largeIncreased
                anchors.verticalCenter: parent.verticalCenter
                visible: BluetoothService.discovering
                implicitWidth: visible ? NexusStyle.icon.medium : 0
                implicitHeight: visible ? NexusStyle.icon.medium : 0
                running: visible
                contained: false
                accessibleName: I18n.tr("Searching for nearby Bluetooth devices")
            }
        }

        Repeater {
            id: nearbyList

            model: BluetoothService.availableDevices

            delegate: NearbyDeviceRow {}
        }

        PreferenceInfo {
            first: false
            last: true
            visible: BluetoothService.availableDevices.length === 0
            icon: "devices_other"
            label: I18n.tr("No nearby devices found yet")
        }
    }
}
