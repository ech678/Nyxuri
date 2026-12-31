pragma ComponentBehavior: Bound

import QtQuick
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

// Add network subpage (in-window NexusPageBase with padded form card, no 2dp cramp).
NexusPageBase {
    id: root

    title: I18n.tr("Add network")
    isSubPage: true

    readonly property Item searchLeaf: root.flickable
    property var parentModal: null

    property bool submitting: false
    property string errorMessage: ""
    readonly property bool secure: securitySelect.currentValue === "personal"
    readonly property int ssidBytes: utf8Length(ssidField.text)
    readonly property bool validPassword: !secure || (passwordField.text.length >= 8 && passwordField.text.length <= 63) || /^[0-9A-Fa-f]{64}$/.test(passwordField.text)
    readonly property bool valid: ssidBytes > 0 && ssidBytes <= 32 && validPassword

    signal returnRequested
    signal completed

    onBackRequested: {
        root.clearSensitiveData();
        root.returnRequested();
    }

    function utf8Length(value) {
        try {
            return encodeURIComponent(String(value || "")).replace(/%[0-9A-Fa-f]{2}|./g, "x").length;
        } catch (error) {
            return 33;
        }
    }

    function clearSensitiveData() {
        passwordField.text = "";
    }

    function resetForm() {
        root.submitting = false;
        root.errorMessage = "";
        ssidField.text = "";
        hiddenSwitch.checked = false;
        securitySelect.currentValue = "personal";
        root.clearSensitiveData();
    }

    Component.onDestruction: root.clearSensitiveData()

    Item {
        width: parent.width
        implicitHeight: contentColumn.implicitHeight

        Connections {
            target: NetworkService

            function onAddWifiFinished(success, result, errorMessage) {
                if (!root.submitting)
                    return;
                root.submitting = false;
                if (success) {
                    root.resetForm();
                    root.completed();
                } else {
                    root.errorMessage = errorMessage;
                }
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

            PreferenceHeader {
                first: true
                text: I18n.tr("Network information")
            }

            PreferenceGroup {
                ConnectedRect {
                    Layout.fillWidth: true
                    implicitHeight: ssidField.implicitHeight + M3Tokens.padding.medium * 2

                    OutlinedTextField {
                        id: ssidField

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: M3Tokens.padding.largeIncreased
                        anchors.rightMargin: M3Tokens.padding.largeIncreased
                        labelText: I18n.tr("SSID")
                        errorText: root.ssidBytes > 32 ? I18n.tr("SSID can be at most 32 UTF-8 bytes") : ""
                    }
                }

                PreferenceToggle {
                    id: hiddenSwitch

                    icon: "visibility_off"
                    text: I18n.tr("Hidden network")
                    subtext: I18n.tr("Try to connect even when this SSID is not in the scan results")
                }

                PreferenceSelect {
                    id: securitySelect

                    icon: "lock"
                    label: I18n.tr("Security type")
                    model: [
                        {
                            "label": I18n.tr("WPA/WPA2 Personal"),
                            "value": "personal"
                        },
                        {
                            "label": I18n.tr("None / Open"),
                            "value": "open"
                        }
                    ]
                    currentValue: "personal"
                    inputRegionService: PopupInputRegionService
                }

                ConnectedRect {
                    visible: root.secure
                    Layout.fillWidth: true
                    implicitHeight: passwordField.implicitHeight + M3Tokens.padding.medium * 2

                    OutlinedTextField {
                        id: passwordField

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: M3Tokens.padding.largeIncreased
                        anchors.rightMargin: M3Tokens.padding.largeIncreased
                        labelText: I18n.tr("Password")
                        passwordToggle: true
                        errorText: text.length > 0 && !root.validPassword ? I18n.tr("Password must be 8–63 characters or a 64-digit hexadecimal PSK") : ""
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: M3Tokens.spacing.medium
                spacing: M3Tokens.spacing.small

                Item {
                    Layout.fillWidth: true
                }

                M3.LoadingIndicator {
                    Layout.preferredWidth: M3Tokens.dp(24)
                    Layout.preferredHeight: M3Tokens.dp(24)
                    size: M3Tokens.dp(24)
                    contained: false
                    running: root.submitting
                    visible: root.submitting
                }

                M3.Button {
                    size: "s"
                    variant: "filled"
                    text: I18n.tr("Connect and add")
                    icon: "add_link"
                    enabled: root.valid && !root.submitting
                    onClicked: {
                        root.errorMessage = "";
                        root.submitting = true;
                        NetworkService.addWifiNetwork(ssidField.text, hiddenSwitch.checked, root.secure, passwordField.text);
                    }
                }
            }
        }
    }
}
