pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "./UmbrielPermissionsModel.js" as UmbrielPermissionsModel

NexusPageBase {
    id: root

    title: SpotlightCatalog.title("compositor-umbriel")

    readonly property Item searchLeaf: root.flickable
    property var parentModal: null
    property bool presentationActive: false

    function applicationName(application) {
        const name = String(application || "");
        return name.length > 0 ? name : I18n.tr("Unidentified application");
    }

    function globalShortcutSubtext(application) {
        const parts = [application.live ? I18n.tr("Live") : I18n.tr("Remembered")];
        const shortcuts = Array.isArray(application.shortcuts) ? application.shortcuts : [];
        for (let i = 0; i < shortcuts.length; i++) {
            const shortcut = shortcuts[i];
            const label = shortcut.description || shortcut.id || I18n.tr("Unassigned");
            let line = label + " · " + (shortcut.trigger || I18n.tr("Unassigned"));
            if (shortcut.pending)
                line += " · " + I18n.tr("Pending approval");
            parts.push(line);
        }
        return parts.join(" · ");
    }

    function capabilityText(mask) {
        const keys = UmbrielPermissionsModel.inputCaptureCapabilityKeys(mask);
        const names = keys.map(key => key === "keyboard" ? I18n.tr("Keyboard") : key === "pointer" ? I18n.tr("Pointer") : I18n.tr("Unknown"));
        return names.length > 0 ? names.join(" + ") : I18n.tr("Unknown");
    }

    function persistText(mode) {
        const key = UmbrielPermissionsModel.inputCapturePersistModeKey(mode);
        if (key === "remembered")
            return I18n.tr("Remembered");
        if (key === "application")
            return I18n.tr("While the application runs");
        return I18n.tr("Unknown");
    }

    function inputCaptureSubtext(permission) {
        return root.capabilityText(permission.capabilities) + " · " + root.persistText(permission.persistMode);
    }

    Component.onCompleted: CompositorDriver.refreshPermissions()

    Connections {
        target: CompositorDriver

        function onConnectedChanged() {
            if (CompositorDriver.connected)
                CompositorDriver.refreshPermissions();
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: NexusStyle.padding.extraSmall / 2

        PreferenceHeader {
            first: true
            text: I18n.tr("Session and connection")
        }

        PreferenceAction {
            first: true
            last: true
            icon: "hub"
            text: I18n.tr("Umbriel IPC")
            subtext: !CompositorDriver.available
                ? I18n.tr("Umbriel session not detected")
                : CompositorDriver.connected ? I18n.tr("Connected") : CompositorDriver.reconnecting ? I18n.tr("Reconnecting") : I18n.tr("Disconnected")
            trailingIcon: CompositorDriver.available && !CompositorDriver.connected ? "restart_alt" : ""
            onClicked: {
                if (CompositorDriver.available && !CompositorDriver.connected)
                    CompositorDriver.reconnect();
            }
        }

        PreferenceHeader {
            text: I18n.tr("Global shortcuts")
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: CompositorDriver.globalShortcutsError.length > 0
            tone: "error"
            message: CompositorDriver.globalShortcutsError
        }

        PreferenceInfo {
            first: true
            last: true
            visible: CompositorDriver.globalShortcutsLoading && CompositorDriver.globalShortcutApplications.length === 0
            icon: "hourglass_top"
            label: I18n.tr("Loading…")
        }

        PreferenceInfo {
            first: true
            last: true
            visible: !CompositorDriver.globalShortcutsLoading && CompositorDriver.globalShortcutApplications.length === 0 && CompositorDriver.globalShortcutsError.length === 0
            icon: "keyboard"
            label: I18n.tr("No global shortcut approvals")
        }

        PreferenceAction {
            first: true
            last: CompositorDriver.globalShortcutApplications.length === 0
            icon: "refresh"
            text: I18n.tr("Refresh")
            trailingIcon: ""
            onClicked: CompositorDriver.refreshPermissions()
        }

        PreferenceAction {
            last: CompositorDriver.globalShortcutApplications.length === 0
            icon: "tune"
            text: I18n.tr("Open global shortcut editor")
            trailingIcon: "open_in_new"
            onClicked: CompositorDriver.openGlobalShortcutEditor()
        }

        Repeater {
            model: CompositorDriver.globalShortcutApplications

            delegate: PreferenceAction {
                required property var modelData
                required property int index

                first: index === 0
                last: index === CompositorDriver.globalShortcutApplications.length - 1
                icon: modelData.live ? "sensors" : "history"
                text: root.applicationName(modelData.application)
                subtext: root.globalShortcutSubtext(modelData)
                trailingIcon: "delete"
                onClicked: CompositorDriver.revokeGlobalShortcut(modelData.application)
            }
        }

        PreferenceHeader {
            text: I18n.tr("Input capture")
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: CompositorDriver.inputCaptureError.length > 0
            tone: "error"
            message: CompositorDriver.inputCaptureError
        }

        PreferenceInfo {
            first: true
            last: true
            visible: CompositorDriver.inputCaptureLoading && CompositorDriver.inputCapturePermissions.length === 0
            icon: "hourglass_top"
            label: I18n.tr("Loading…")
        }

        PreferenceInfo {
            first: true
            last: true
            visible: !CompositorDriver.inputCaptureLoading && CompositorDriver.inputCapturePermissions.length === 0 && CompositorDriver.inputCaptureError.length === 0
            icon: "sensors"
            label: I18n.tr("No input capture grants")
        }

        PreferenceAction {
            first: true
            last: CompositorDriver.inputCapturePermissions.length === 0
            icon: "refresh"
            text: I18n.tr("Refresh")
            trailingIcon: ""
            onClicked: CompositorDriver.refreshPermissions()
        }

        Repeater {
            model: CompositorDriver.inputCapturePermissions

            delegate: PreferenceAction {
                required property var modelData
                required property int index

                first: index === 0
                last: index === CompositorDriver.inputCapturePermissions.length - 1
                icon: "sensors"
                text: root.applicationName(modelData.application)
                subtext: root.inputCaptureSubtext(modelData)
                trailingIcon: "delete"
                onClicked: CompositorDriver.revokeInputCapturePermission(modelData.id)
            }
        }

        PreferenceHeader {
            text: I18n.tr("Capabilities and config")
        }

        PreferenceInfo {
            first: true
            icon: "blur_on"
            label: I18n.tr("Layer blur")
            subtext: I18n.tr("Managed natively by Umbriel [[layer_rule]] in config.toml / rules.toml")
        }

        PreferenceInfo {
            last: true
            icon: "description"
            label: I18n.tr("Configuration directory")
            subtext: Paths.xdgConfigHome + "/umbriel/config.toml"
        }

        PreferenceHeader {
            text: I18n.tr("Shortcuts")
        }

        PreferenceAction {
            first: true
            last: true
            icon: "keyboard"
            text: I18n.tr("Shortcut map")
            subtext: I18n.tr("View parsed Umbriel TOML key bindings")
            trailingIcon: "open_in_new"
            onClicked: ShortcutMapService.open()
        }
    }
}
