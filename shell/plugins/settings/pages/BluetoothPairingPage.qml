pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.net
import qs.services.shell
import qs.services.surfaces
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Pair new device subpage: single root content child wrapper (no competing
// Connections Item), scanning indicator hoisted into PreferenceHeader actions,
// and PreferenceGroup ensuring seamless corners on row 0.
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("connected-devices.bluetooth-pairing")
    isSubPage: true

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

    component NearbyDeviceRow: ConnectedRect {
        id: nearbyRow

        required property var modelData

        Layout.fillWidth: true
        implicitHeight: nearbyRowLayout.implicitHeight + M3Tokens.padding.medium * 2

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
            onCanceled: stateLayer.clearRipple()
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
            spacing: M3Tokens.spacing.small

            MaterialSymbol {
                text: BluetoothDeviceIcon.iconName(nearbyRow.modelData)
                iconSize: M3Tokens.size.iconM
                fill: 1
                color: M3Tokens.color.m3onSurfaceVariant
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: nearbyRow.modelData.name
                    color: M3Tokens.color.m3onSurface
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                    font.weight: M3Tokens.type.baseline.bodyMedium.weight
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: nearbyRow.modelData.pairing ? I18n.tr("Pairing…") : nearbyRow.modelData.address
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                    elide: Text.ElideRight
                }
            }

            M3.LoadingIndicator {
                visible: nearbyRow.modelData.pairing
                Layout.preferredWidth: visible ? M3Tokens.size.iconM : 0
                Layout.preferredHeight: visible ? M3Tokens.size.iconM : 0
                size: M3Tokens.size.iconM
                running: visible
                contained: false
                accessibleName: I18n.tr("Pairing %1").arg(nearbyRow.modelData.name)
            }
        }
    }

    Item {
        width: parent.width
        implicitHeight: pageColumn.implicitHeight

        Connections {
            target: BluetoothService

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

            PreferenceGroup {
                visible: BluetoothPairingAgent.promptActive

                ConnectedRect {
                    id: pairingPromptCard

                    Layout.fillWidth: true
                    implicitHeight: Math.max(M3Tokens.dp(140), pairingPromptContent.implicitHeight + M3Tokens.padding.large * 2)
                    surfaceColor: M3Tokens.material.frostedCardColor(M3Tokens.color.m3surfaceContainerHigh, "high")

                    ColumnLayout {
                        id: pairingPromptContent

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
                                text: BluetoothPairingAgent.requestKind === "pin" ? "pin" : "lock"
                                iconSize: M3Tokens.size.iconM
                                fill: 1
                                color: M3Tokens.color.m3primary
                            }

                            M3.Label {
                                Layout.fillWidth: true
                                role: "bodyLarge"
                                text: BluetoothPairingAgent.requestLabel
                                color: M3Tokens.color.m3onSurface
                            }

                            M3.Label {
                                visible: BluetoothPairingAgent.deviceName.length > 0
                                role: "bodySmall"
                                text: BluetoothPairingAgent.deviceName
                                color: M3Tokens.color.m3onSurfaceVariant
                            }
                        }

                        M3.Label {
                            visible: BluetoothPairingAgent.passkey.length > 0
                            role: "displayMedium"
                            fontKind: "numeric"
                            text: BluetoothPairingAgent.passkey
                            font.weight: Font.DemiBold
                            font.features: {
                                "tnum": 1
                            }
                            color: M3Tokens.color.m3primary
                        }

                        M3.TextField {
                            id: pairingCodeField

                            Layout.fillWidth: true
                            variant: "outlined"
                            visible: BluetoothPairingAgent.requestKind === "passkey" || BluetoothPairingAgent.requestKind === "pin"
                            label: BluetoothPairingAgent.requestKind === "pin" ? I18n.tr("PIN code") : I18n.tr("Passkey")
                            placeholderText: I18n.tr("Numbers only")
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
            }

            PreferenceHeader {
                id: nearbyHeader

                first: !BluetoothPairingAgent.promptActive
                text: I18n.tr("Nearby devices")

                SettingsSearchAnchor {
                    target: nearbyHeader
                    anchorId: "connected-devices.bluetooth-pairing.section.nearby-devices"
                }

                M3.LoadingIndicator {
                    Layout.alignment: Qt.AlignVCenter
                    visible: BluetoothService.discovering
                    size: M3Tokens.dp(18)
                    running: visible
                    contained: false
                    accessibleName: I18n.tr("Searching for nearby Bluetooth devices")
                }
            }

            PreferenceGroup {
                Repeater {
                    model: BluetoothService.availableDevices

                    delegate: NearbyDeviceRow {}
                }

                PreferenceInfo {
                    visible: BluetoothService.availableDevices.length === 0
                    icon: BluetoothService.discovering ? "radar" : "devices_other"
                    label: BluetoothService.discovering ? I18n.tr("Searching for nearby devices") : I18n.tr("No nearby devices found yet")
                }
            }
        }
    }
}
