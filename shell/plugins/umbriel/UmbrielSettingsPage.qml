pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "./UmbrielPermissionsModel.js" as UmbrielPermissionsModel
import qs.ui.preferences

NexusPageBase {
    id: root

    title: SpotlightCatalog.title("compositor-umbriel")

    readonly property Item searchLeaf: root.flickable
    readonly property var driver: CompositorDriver.sessionCompositor === "umbriel" ? CompositorDriver.activeDriver : null
    readonly property var displays: root.driver && root.driver.displays ? root.driver.displays : []
    readonly property bool overridesEnabled: !!(root.driver && root.driver.configOverridesEnabled)
    readonly property bool previewActive: !!(root.driver && root.driver.previewActive)
    readonly property int previewSecondsLeft: root.driver ? Number(root.driver.previewSecondsLeft || 0) : 0
    readonly property string configStatusNotice: root.driver ? String(root.driver.configStatusNotice || "") : ""
    readonly property var globalShortcutApplications: root.driver && root.driver.globalShortcutApplications ? root.driver.globalShortcutApplications : []
    readonly property bool globalShortcutsLoading: !!(root.driver && root.driver.globalShortcutsLoading)
    readonly property string globalShortcutsError: root.driver ? String(root.driver.globalShortcutsError || "") : ""
    readonly property var inputCapturePermissions: root.driver && root.driver.inputCapturePermissions ? root.driver.inputCapturePermissions : []
    readonly property bool inputCaptureLoading: !!(root.driver && root.driver.inputCaptureLoading)
    readonly property string inputCaptureError: root.driver ? String(root.driver.inputCaptureError || "") : ""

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

    Component.onCompleted: {
        CompositorDriver.refreshConfig();
        if (root.driver && typeof root.driver.refreshPermissions === "function")
            root.driver.refreshPermissions();
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        Connections {
            target: CompositorDriver

            function onConnectedChanged() {
                if (CompositorDriver.connected && root.driver) {
                    CompositorDriver.refreshConfig();
                    if (typeof root.driver.refreshPermissions === "function")
                        root.driver.refreshPermissions();
                }
            }
        }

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
            text: I18n.tr("Displays")
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: root.configStatusNotice.length > 0 && !root.overridesEnabled
            tone: "info"
            message: root.configStatusNotice
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: root.driver !== null && root.driver.configError.length > 0
            tone: "error"
            message: root.driver ? root.driver.configError : ""
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: root.previewActive
            tone: "warning"
            message: I18n.tr("Display changes will revert in %1 seconds unless confirmed.").arg(root.previewSecondsLeft)
        }

        PreferenceAction {
            first: true
            visible: root.previewActive
            icon: "check"
            text: I18n.tr("Keep display changes")
            trailingIcon: "check"
            onClicked: {
                if (root.driver && typeof root.driver.confirmDisplayPreview === "function")
                    root.driver.confirmDisplayPreview();
            }
        }

        PreferenceAction {
            last: true
            visible: root.previewActive
            icon: "undo"
            text: I18n.tr("Revert display changes")
            trailingIcon: "undo"
            onClicked: {
                if (root.driver && typeof root.driver.revertDisplayPreview === "function")
                    root.driver.revertDisplayPreview();
            }
        }

        PreferenceInfo {
            first: true
            last: true
            visible: root.displays.length === 0
            icon: "monitor"
            label: I18n.tr("No displays detected")
        }

        Repeater {
            model: root.displays

            delegate: ColumnLayout {
                required property var modelData
                required property int index

                Layout.fillWidth: true
                spacing: M3Tokens.dp(2)

                PreferenceInfo {
                    first: true
                    icon: "monitor"
                    label: modelData.name + (modelData.label.length > 0 ? " · " + modelData.label : "")
                    value: modelData.mode
                    subtext: [Math.round(modelData.scale * 100) + "%", modelData.transform, modelData.hdr_active ? "HDR" : ""].filter(part => part.length > 0).join(" · ")
                }

                PreferenceSelect {
                    label: I18n.tr("Display mode")
                    icon: "aspect_ratio"
                    model: modelData.modes
                    currentValue: modelData.mode
                    enabled: root.overridesEnabled && !root.previewActive
                    onSelected: value => {
                        if (root.driver && typeof root.driver.previewDisplay === "function")
                            root.driver.previewDisplay(modelData.configKey, "mode", String(value));
                    }
                }

                PreferenceToggle {
                    icon: "sync"
                    text: I18n.tr("Variable refresh rate")
                    checked: modelData.vrr !== "disabled"
                    enabled: root.overridesEnabled && !root.previewActive
                    onToggled: checked => {
                        if (root.driver && typeof root.driver.setDisplay === "function")
                            root.driver.setDisplay(modelData.configKey, "vrr", checked ? "always" : "disabled");
                    }
                }

                PreferenceToggle {
                    icon: "bolt"
                    text: I18n.tr("Tearing")
                    checked: modelData.tearing
                    enabled: root.overridesEnabled && !root.previewActive
                    onToggled: checked => {
                        if (root.driver && typeof root.driver.setDisplay === "function")
                            root.driver.setDisplay(modelData.configKey, "tearing", checked);
                    }
                }

                PreferenceToggle {
                    icon: "brightness_high"
                    text: I18n.tr("HDR")
                    checked: modelData.hdr !== "off"
                    enabled: root.overridesEnabled && !root.previewActive
                    onToggled: checked => {
                        if (root.driver && typeof root.driver.setDisplay === "function")
                            root.driver.setDisplay(modelData.configKey, "hdr", checked ? "auto" : "off");
                    }
                }

                PreferenceToggle {
                    last: true
                    icon: "memory"
                    text: I18n.tr("Direct scanout")
                    checked: modelData.direct_scanout
                    enabled: root.overridesEnabled && !root.previewActive
                    onToggled: checked => {
                        if (root.driver && typeof root.driver.setDisplay === "function")
                            root.driver.setDisplay(modelData.configKey, "direct_scanout", checked);
                    }
                }
            }
        }

        PreferenceHeader {
            visible: root.overridesEnabled
            text: I18n.tr("Integration")
        }

        CompositorSetupPrompt {
            Layout.fillWidth: true
            visible: root.overridesEnabled && CompositorDriver.hasConfigFeature("hot-corners") && CompositorDriver.configState("hot-corners") !== "ready" && (CompositorDriver.configState("hot-corners") !== "loading" || CompositorDriver.configFeatureError.length > 0)
            title: I18n.tr("Hot corners integration")
            description: I18n.tr("Disable Umbriel's built-in hot corners so Nyxuri Shell hot corners can take over.")
            compositorLabel: CompositorDriver.compositorLabel
            integrationState: CompositorDriver.configState("hot-corners")
            busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === "hot-corners"
            blocked: CompositorDriver.configBusy
            error: CompositorDriver.configFeatureError
            onSetupRequested: CompositorDriver.setupConfig("hot-corners")
        }

        CompositorSetupPrompt {
            Layout.fillWidth: true
            visible: root.overridesEnabled && CompositorDriver.configState("overview") !== "unsupported" && CompositorDriver.configState("overview") !== "ready" && (CompositorDriver.configState("overview") !== "loading" || CompositorDriver.configFeatureError.length > 0)
            title: I18n.tr("Overview integration")
            description: I18n.tr("Make the overview background transparent for Nyxuri's overview wallpaper.")
            compositorLabel: CompositorDriver.compositorLabel
            integrationState: CompositorDriver.configState("overview")
            busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === "overview"
            blocked: CompositorDriver.configBusy
            error: CompositorDriver.configFeatureError
            onSetupRequested: CompositorDriver.setupConfig("overview")
        }

        CompositorSetupPrompt {
            Layout.fillWidth: true
            visible: root.overridesEnabled && CompositorDriver.hasConfigFeature("cursor") && CompositorDriver.configState("cursor") !== "ready" && (CompositorDriver.configState("cursor") !== "loading" || CompositorDriver.configFeatureError.length > 0)
            title: I18n.tr("Cursor integration")
            description: I18n.tr("Create or connect the Nyxuri cursor configuration.")
            compositorLabel: CompositorDriver.compositorLabel
            integrationState: CompositorDriver.configState("cursor")
            busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === "cursor"
            blocked: CompositorDriver.configBusy
            error: CompositorDriver.configFeatureError
            onSetupRequested: CompositorDriver.setupConfig("cursor")
        }

        PreferenceInfo {
            first: true
            last: true
            visible: root.overridesEnabled
            icon: "check_circle"
            label: I18n.tr("Integration status")
            subtext: [
                I18n.tr("Hot corners: %1").arg(CompositorDriver.configState("hot-corners")),
                I18n.tr("Overview: %1").arg(CompositorDriver.configState("overview")),
                I18n.tr("Cursor: %1").arg(CompositorDriver.configState("cursor"))
            ].join(" · ")
        }

        PreferenceHeader {
            text: I18n.tr("Global shortcuts")
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: root.globalShortcutsError.length > 0
            tone: "error"
            message: root.globalShortcutsError
        }

        PreferenceAction {
            first: true
            last: false
            icon: "refresh"
            text: I18n.tr("Refresh")
            trailingIcon: ""
            onClicked: {
                if (root.driver && typeof root.driver.refreshPermissions === "function")
                    root.driver.refreshPermissions();
            }
        }

        PreferenceAction {
            first: false
            last: root.globalShortcutApplications.length === 0 && !root.globalShortcutsLoading && root.globalShortcutsError.length > 0
            icon: "tune"
            text: I18n.tr("Open global shortcut editor")
            trailingIcon: "open_in_new"
            onClicked: {
                if (root.driver && typeof root.driver.openGlobalShortcutEditor === "function")
                    root.driver.openGlobalShortcutEditor();
            }
        }

        PreferenceInfo {
            first: false
            last: true
            visible: root.globalShortcutsLoading && root.globalShortcutApplications.length === 0
            icon: "hourglass_top"
            label: I18n.tr("Loading…")
        }

        PreferenceInfo {
            first: false
            last: true
            visible: !root.globalShortcutsLoading && root.globalShortcutApplications.length === 0 && root.globalShortcutsError.length === 0
            icon: "keyboard"
            label: I18n.tr("No global shortcut approvals")
        }

        Repeater {
            model: root.globalShortcutApplications

            delegate: PreferenceAction {
                required property var modelData
                required property int index

                first: false
                last: index === root.globalShortcutApplications.length - 1
                icon: modelData.live ? "sensors" : "history"
                text: root.applicationName(modelData.application)
                subtext: root.globalShortcutSubtext(modelData)
                trailingIcon: "delete"
                onClicked: {
                    if (root.driver && typeof root.driver.revokeGlobalShortcut === "function")
                        root.driver.revokeGlobalShortcut(modelData.application);
                }
            }
        }

        PreferenceHeader {
            text: I18n.tr("Input capture")
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: root.inputCaptureError.length > 0
            tone: "error"
            message: root.inputCaptureError
        }

        PreferenceAction {
            first: true
            last: root.inputCapturePermissions.length === 0 && !root.inputCaptureLoading && root.inputCaptureError.length > 0
            icon: "refresh"
            text: I18n.tr("Refresh")
            trailingIcon: ""
            onClicked: {
                if (root.driver && typeof root.driver.refreshPermissions === "function")
                    root.driver.refreshPermissions();
            }
        }

        PreferenceInfo {
            first: false
            last: true
            visible: root.inputCaptureLoading && root.inputCapturePermissions.length === 0
            icon: "hourglass_top"
            label: I18n.tr("Loading…")
        }

        PreferenceInfo {
            first: false
            last: true
            visible: !root.inputCaptureLoading && root.inputCapturePermissions.length === 0 && root.inputCaptureError.length === 0
            icon: "sensors"
            label: I18n.tr("No input capture grants")
        }

        Repeater {
            model: root.inputCapturePermissions

            delegate: PreferenceAction {
                required property var modelData
                required property int index

                first: false
                last: index === root.inputCapturePermissions.length - 1
                icon: "sensors"
                text: root.applicationName(modelData.application)
                subtext: root.inputCaptureSubtext(modelData)
                trailingIcon: "delete"
                onClicked: {
                    if (root.driver && typeof root.driver.revokeInputCapturePermission === "function")
                        root.driver.revokeInputCapturePermission(modelData.id);
                }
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
            last: !root.overridesEnabled
            icon: "description"
            label: I18n.tr("Configuration directory")
            subtext: Paths.xdgConfigHome + "/umbriel/config.toml"
        }

        PreferenceInfo {
            last: true
            visible: root.overridesEnabled
            icon: "tune"
            label: I18n.tr("Overrides file")
            subtext: root.driver ? String(root.driver.configOverridesPath || "") : ""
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
