import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.services.net
import qs.services.theme
import qs.ui
import qs.commons
import qs.commons.i18n
import "../common"
import qs.ui.m3 as M3
import qs.ui.effects

LazyLoader {
    id: promptLoader

    active: BluetoothPairingAgent.promptActive

    component: PanelWindow {
        id: root

        visible: true
        color: "transparent"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        WlrLayershell.namespace: "nyxuri-shell-bluetooth-pairing"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        WlrLayershell.exclusionMode: ExclusionMode.Ignore

        CompositorBlurRegion {
            targetWindow: root
            backgroundItem: card
            radius: card.radius
        }

    Rectangle {
        id: card

        anchors.centerIn: parent
        width: 420
        height: content.implicitHeight + 40
        radius: M3Tokens.shape.extraLarge
        color: BlurService.backgroundColor(M3Tokens.color.m3surfaceContainerHigh)
        border.width: 1
        border.color: Appearance.colors.colOutlineVariant

        ColumnLayout {
            id: content

            anchors {
                fill: parent
                margins: 20
            }
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                MaterialSymbol {
                    text: "lock"
                    iconSize: 26
                    fill: 1
                    color: Appearance.colors.colPrimary
                }

                StyledText {
                    Layout.fillWidth: true
                    text: BluetoothPairingAgent.requestLabel
                    font.pixelSize: M3Tokens.type.baseline.titleLarge.size * BarScale.font
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnSurface
                }
            }

            StyledText {
                Layout.fillWidth: true
                visible: BluetoothPairingAgent.deviceName.length > 0 || BluetoothPairingAgent.deviceAddress.length > 0
                text: BluetoothPairingAgent.deviceName.length > 0 ? BluetoothPairingAgent.deviceName : BluetoothPairingAgent.deviceAddress
                font.pixelSize: M3Tokens.type.baseline.bodyMedium.size * BarScale.font
                color: Appearance.colors.colOnSurfaceVariant
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                visible: BluetoothPairingAgent.passkey.length > 0
                text: BluetoothPairingAgent.passkey
                font.pixelSize: M3Tokens.type.baseline.displayMedium.size * BarScale.font
                font.weight: Font.Bold
                font.features: {
                    "tnum": 1
                }
                color: Appearance.colors.colPrimary
            }

            M3.TextField {
                id: codeField

                Layout.fillWidth: true
                variant: "filled"
                visible: BluetoothPairingAgent.requestKind === "passkey" || BluetoothPairingAgent.requestKind === "pin"
                label: BluetoothPairingAgent.requestKind === "pin" ? I18n.tr("PIN code") : I18n.tr("Passkey")
                placeholderText: I18n.tr("Numbers only")
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item {
                    Layout.fillWidth: true
                }

                Rectangle {
                    width: 96
                    height: 40
                    radius: 20
                    color: cancelArea.containsMouse ? Appearance.colors.colLayer1Hover : Appearance.colors.colLayer1

                    StyledText {
                        anchors.centerIn: parent
                        text: I18n.tr("Cancel")
                        color: Appearance.colors.colOnSurface
                    }

                    MouseArea {
                        id: cancelArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: BluetoothPairingAgent.stop()
                    }
                }

                Rectangle {
                    width: 96
                    height: 40
                    radius: 20
                    color: rejectArea.containsMouse ? Appearance.colors.colErrorContainer : Appearance.colors.colLayer2

                    StyledText {
                        anchors.centerIn: parent
                        text: I18n.tr("Reject")
                        color: Appearance.colors.colOnSurface
                    }

                    MouseArea {
                        id: rejectArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: BluetoothPairingAgent.reject()
                    }
                }

                Rectangle {
                    width: 112
                    height: 40
                    radius: 20
                    color: Appearance.colors.colPrimary
                    opacity: confirmArea.containsMouse ? 0.9 : 1

                    StyledText {
                        anchors.centerIn: parent
                        text: BluetoothPairingAgent.requestKind === "passkey" || BluetoothPairingAgent.requestKind === "pin" ? I18n.tr("Submit") : I18n.tr("Confirm")
                        color: Appearance.colors.colOnPrimary
                    }

                    MouseArea {
                        id: confirmArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (BluetoothPairingAgent.requestKind === "passkey")
                                BluetoothPairingAgent.submitPasskey(codeField.text);
                            else if (BluetoothPairingAgent.requestKind === "pin")
                                BluetoothPairingAgent.submitPin(codeField.text);
                            else
                                BluetoothPairingAgent.accept();
                        }
                    }
                }
            }
        }
    }
    }
}
