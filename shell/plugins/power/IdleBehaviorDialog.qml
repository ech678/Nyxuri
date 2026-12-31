// Fork & Trim: references/noctalia-legacy-v4/Modules/Panels/Settings/Tabs/Idle/IdleCommandEditPopup.qml
// SPDX-License-Identifier: MIT
//
// Rebuilt on Nyxuri's MaterialDialog + Nexus Preference* atoms:
// supports preset selection (lock, screenOff, suspend, custom), name, timeout
// in seconds, argv-only command & resumeCommand, and delete for existing rows.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.shell
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences
import qs.ui.containers

MaterialDialog {
    id: root

    property int editIndex: -1
    property string behaviorId: ""
    property string presetValue: "custom"
    property string nameValue: ""
    property int timeoutValue: 300
    property string commandText: ""
    property string resumeCommandText: ""

    signal saved(int editIndex, var payload)
    signal deleted(int editIndex)

    readonly property var presetOptions: [
        {
            "label": I18n.tr("Lock"),
            "value": "lock"
        },
        {
            "label": I18n.tr("Screen Off"),
            "value": "screenOff"
        },
        {
            "label": I18n.tr("Lock & Suspend"),
            "value": "suspend"
        },
        {
            "label": I18n.tr("Custom"),
            "value": "custom"
        }
    ]

    function joinArgv(arr) {
        return Array.isArray(arr) ? arr.join(" ") : "";
    }

    function parseArgv(raw) {
        const trimmed = String(raw || "").trim();
        return trimmed.length > 0 ? trimmed.split(/\s+/).filter(part => part.length > 0) : [];
    }

    function defaultNameForPreset(preset) {
        switch (preset) {
        case "lock":
            return I18n.tr("Lock");
        case "screenOff":
            return I18n.tr("Screen Off");
        case "suspend":
            return I18n.tr("Lock & Suspend");
        default:
            return I18n.tr("Custom");
        }
    }

    function openForCreate() {
        root.editIndex = -1;
        root.behaviorId = "";
        root.presetValue = "custom";
        root.nameValue = "";
        root.timeoutValue = 300;
        root.commandText = "";
        root.resumeCommandText = "";
        root.open();
    }

    function openForEdit(index, entry) {
        const data = entry || {};
        root.editIndex = index;
        root.behaviorId = String(data.id || "");
        root.presetValue = String(data.preset || "custom");
        root.nameValue = String(data.name || "");
        root.timeoutValue = Math.max(0, Math.min(86400, Math.round(Number(data.timeout) || 0)));
        root.commandText = root.joinArgv(data.command);
        root.resumeCommandText = root.joinArgv(data.resumeCommand);
        root.open();
    }

    property var _nameInput: null
    property var _timeoutInput: null
    property var _commandInput: null
    property var _resumeCommandInput: null

    function _syncInputFields() {
        if (root._nameInput) {
            root._nameInput.field.text = root.nameValue;
            root._nameInput.isError = false;
        }
        if (root._timeoutInput) {
            root._timeoutInput.field.text = String(root.timeoutValue);
            root._timeoutInput.isError = false;
        }
        if (root._commandInput) {
            root._commandInput.field.text = root.commandText;
            root._commandInput.isError = false;
        }
        if (root._resumeCommandInput) {
            root._resumeCommandInput.field.text = root.resumeCommandText;
            root._resumeCommandInput.isError = false;
        }
    }

    anchors.centerIn: Overlay.overlay
    implicitWidth: M3Tokens.dp(480)
    dialogTitle: root.editIndex >= 0 ? I18n.tr("Edit idle behavior") : I18n.tr("Add idle behavior")

    onOpened: root._syncInputFields()

    contentComponent: ColumnLayout {
        id: formColumn

        spacing: M3Tokens.dp(2)

        Component.onCompleted: {
            root._nameInput = nameInput;
            root._timeoutInput = timeoutInput;
            root._commandInput = commandInput;
            root._resumeCommandInput = resumeCommandInput;
            root._syncInputFields();
        }
        Component.onDestruction: {
            root._nameInput = null;
            root._timeoutInput = null;
            root._commandInput = null;
            root._resumeCommandInput = null;
        }

        PreferenceSelect {
            first: true
            label: I18n.tr("Preset")
            model: root.presetOptions
            currentValue: root.presetValue
            inputRegionService: PopupInputRegionService
            onSelected: value => {
                const prevDefault = root.defaultNameForPreset(root.presetValue);
                root.presetValue = String(value);
                if (root.nameValue === "" || root.nameValue === prevDefault) {
                    root.nameValue = root.defaultNameForPreset(root.presetValue);
                    nameInput.field.text = root.nameValue;
                }
            }
        }

        PreferenceInput {
            id: nameInput
            label: I18n.tr("Name")
            placeholderText: root.defaultNameForPreset(root.presetValue)
            value: root.nameValue
            emptyIsValid: true
            onValueEdited: value => root.nameValue = value
            onEditingFinished: value => root.nameValue = value
        }

        PreferenceInput {
            id: timeoutInput
            label: I18n.tr("Timeout (seconds)")
            subtext: I18n.tr("0 disables this behavior")
            placeholderText: "300"
            value: String(root.timeoutValue)
            smallField: true
            emptyIsValid: false
            validate: /^\d+$/
            errorText: I18n.tr("Enter a whole number of seconds")
            onValueEdited: value => {
                if (/^\d+$/.test(value)) {
                    timeoutInput.isError = false;
                    root.timeoutValue = Math.max(0, Math.min(86400, parseInt(value, 10)));
                }
            }
            onEditingFinished: value => {
                if (/^\d+$/.test(value)) {
                    timeoutInput.isError = false;
                    root.timeoutValue = Math.max(0, Math.min(86400, parseInt(value, 10)));
                }
            }
        }

        PreferenceInput {
            id: commandInput
            label: I18n.tr("Command (argv)")
            subtext: I18n.tr("Optional binary and flags executed directly on idle")
            placeholderText: "notify-send Idle"
            value: root.commandText
            emptyIsValid: true
            onValueEdited: value => root.commandText = value
            onEditingFinished: value => root.commandText = value
        }

        PreferenceInput {
            id: resumeCommandInput
            last: true
            label: I18n.tr("Resume command (argv)")
            subtext: I18n.tr("Optional binary and flags executed on activity resume")
            placeholderText: "notify-send Active"
            value: root.resumeCommandText
            emptyIsValid: true
            onValueEdited: value => root.resumeCommandText = value
            onEditingFinished: value => root.resumeCommandText = value
        }
    }

    actionsComponent: RowLayout {
        spacing: M3Tokens.spacing.small

        M3.Button {
            visible: root.editIndex >= 0
            size: "s"
            variant: "text"
            tone: "error"
            text: I18n.tr("Delete")
            onClicked: {
                const idx = root.editIndex;
                root.close();
                root.deleted(idx);
            }
        }

        Item {
            Layout.fillWidth: true
        }

        M3.Button {
            size: "s"
            variant: "text"
            text: I18n.tr("Cancel")
            onClicked: root.close()
        }

        M3.Button {
            size: "s"
            variant: "filled"
            text: I18n.tr("Save")
            onClicked: {
                const rawTimeout = root._timeoutInput ? String(root._timeoutInput.field.text || "").trim() : String(root.timeoutValue);
                if (!/^\d+$/.test(rawTimeout)) {
                    if (root._timeoutInput) {
                        root._timeoutInput.isError = true;
                        root._timeoutInput.field.forceActiveFocus();
                    }
                    return;
                }
                const clampedTimeout = Math.max(0, Math.min(86400, parseInt(rawTimeout, 10)));
                root.timeoutValue = clampedTimeout;
                const rawName = root._nameInput ? String(root._nameInput.field.text || "") : root.nameValue;
                const finalName = rawName.trim() || root.defaultNameForPreset(root.presetValue);
                const rawCommand = root._commandInput ? String(root._commandInput.field.text || "") : root.commandText;
                const rawResume = root._resumeCommandInput ? String(root._resumeCommandInput.field.text || "") : root.resumeCommandText;
                const payload = {
                    "name": finalName,
                    "preset": root.presetValue,
                    "timeout": clampedTimeout,
                    "command": root.parseArgv(rawCommand),
                    "resumeCommand": root.parseArgv(rawResume)
                };
                if (root.editIndex < 0)
                    payload.enabled = true;
                const idx = root.editIndex;
                root.close();
                root.saved(idx, payload);
            }
        }
    }
}
