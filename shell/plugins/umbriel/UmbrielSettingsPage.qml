pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

NexusPageBase {
    id: root

    title: SpotlightCatalog.title("compositor-umbriel")

    readonly property Item searchLeaf: root.flickable
    property var parentModal: null
    property bool presentationActive: false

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

        PreferenceHeader {
            text: I18n.tr("Overview")
        }

        PreferenceToggle {
            first: true
            icon: "title"
            text: I18n.tr("Titles")
            checked: CompositorDriver.umbrielOverview.titles
            onToggled: checked => CompositorDriver.setUmbrielOverview("overview.titles", checked)
        }

        PreferenceToggle {
            icon: "close"
            text: I18n.tr("Close buttons")
            checked: CompositorDriver.umbrielOverview.close_buttons
            onToggled: checked => CompositorDriver.setUmbrielOverview("overview.close_buttons", checked)
        }

        PreferenceToggle {
            icon: "keyboard"
            text: I18n.tr("Shortcuts")
            checked: CompositorDriver.umbrielOverview.shortcuts
            onToggled: checked => CompositorDriver.setUmbrielOverview("overview.shortcuts", checked)
        }

        PreferenceToggle {
            icon: "blur_on"
            text: I18n.tr("Background blur")
            checked: CompositorDriver.umbrielOverview.background_blur
            onToggled: checked => CompositorDriver.setUmbrielOverview("overview.background_blur", checked)
        }

        PreferenceToggle {
            icon: "wallpaper"
            text: I18n.tr("Workspace wallpaper")
            checked: CompositorDriver.umbrielOverview.workspace_wallpaper
            onToggled: checked => CompositorDriver.setUmbrielOverview("overview.workspace_wallpaper", checked)
        }

        PreferenceToggle {
            icon: "layers"
            text: I18n.tr("Workspace shadow")
            checked: CompositorDriver.umbrielOverview.workspace_shadow
            onToggled: checked => CompositorDriver.setUmbrielOverview("overview.workspace_shadow", checked)
        }

        PreferenceToggle {
            last: true
            icon: "pan_tool"
            text: I18n.tr("Right button pan")
            checked: CompositorDriver.umbrielOverview.right_button_pan
            onToggled: checked => CompositorDriver.setUmbrielOverview("overview.right_button_pan", checked)
        }

        PreferenceHeader {
            text: I18n.tr("Spread")
        }

        PreferenceToggle {
            first: true
            icon: "workspaces"
            text: I18n.tr("All workspaces")
            checked: CompositorDriver.umbrielOverview.spread.all_workspaces
            onToggled: checked => CompositorDriver.setUmbrielOverview("overview.spread.all_workspaces", checked)
        }

        PreferenceToggle {
            icon: "monitor"
            text: I18n.tr("All outputs")
            checked: CompositorDriver.umbrielOverview.spread.all_outputs
            onToggled: checked => CompositorDriver.setUmbrielOverview("overview.spread.all_outputs", checked)
        }

        PreferenceToggle {
            last: true
            icon: "view_week"
            text: I18n.tr("Workspace strip")
            checked: CompositorDriver.umbrielOverview.spread.workspace_strip
            onToggled: checked => CompositorDriver.setUmbrielOverview("overview.spread.workspace_strip", checked)
        }

        PreferenceHeader {
            text: I18n.tr("Integration")
        }

        CompositorSetupPrompt {
            Layout.fillWidth: true
            visible: CompositorDriver.hasConfigFeature("hot-corners") && CompositorDriver.configState("hot-corners") !== "ready" && (CompositorDriver.configState("hot-corners") !== "loading" || CompositorDriver.configFeatureError.length > 0)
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
            visible: CompositorDriver.configState("overview") !== "unsupported" && CompositorDriver.configState("overview") !== "ready" && (CompositorDriver.configState("overview") !== "loading" || CompositorDriver.configFeatureError.length > 0)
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
            visible: CompositorDriver.hasConfigFeature("cursor") && CompositorDriver.configState("cursor") !== "ready" && (CompositorDriver.configState("cursor") !== "loading" || CompositorDriver.configFeatureError.length > 0)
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
            icon: "check_circle"
            label: I18n.tr("Integration status")
            subtext: [
                I18n.tr("Hot corners: %1").arg(CompositorDriver.configState("hot-corners")),
                I18n.tr("Overview: %1").arg(CompositorDriver.configState("overview")),
                I18n.tr("Cursor: %1").arg(CompositorDriver.configState("cursor"))
            ].join(" · ")
        }

        PreferenceHeader {
            text: I18n.tr("Displays")
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: CompositorDriver.umbrielPreviewActive
            tone: "warning"
            message: I18n.tr("Display changes will revert in 15 seconds unless confirmed.")
        }

        PreferenceAction {
            first: true
            visible: CompositorDriver.umbrielPreviewActive
            icon: "check"
            text: I18n.tr("Keep display changes")
            trailingIcon: "check"
            onClicked: CompositorDriver.confirmUmbrielDisplayPreview()
        }

        PreferenceAction {
            last: true
            visible: CompositorDriver.umbrielPreviewActive
            icon: "undo"
            text: I18n.tr("Revert display changes")
            trailingIcon: "undo"
            onClicked: CompositorDriver.revertUmbrielDisplayPreview()
        }

        PreferenceInfo {
            first: true
            last: true
            visible: CompositorDriver.umbrielDisplays.length === 0
            icon: "monitor"
            label: I18n.tr("No displays detected")
        }

        Repeater {
            model: CompositorDriver.umbrielDisplays

            delegate: ColumnLayout {
                required property var modelData
                required property int index

                Layout.fillWidth: true
                spacing: NexusStyle.padding.extraSmall / 2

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
                    enabled: !CompositorDriver.umbrielPreviewActive
                    onSelected: value => CompositorDriver.previewUmbrielDisplay(modelData.configKey, "mode", String(value))
                }

                PreferenceToggle {
                    icon: "sync"
                    text: I18n.tr("Variable refresh rate")
                    checked: modelData.vrr !== "disabled"
                    enabled: !CompositorDriver.umbrielPreviewActive
                    onToggled: checked => CompositorDriver.setUmbrielDisplay(modelData.configKey, "vrr", checked ? "always" : "disabled")
                }

                PreferenceToggle {
                    icon: "bolt"
                    text: I18n.tr("Tearing")
                    checked: modelData.tearing
                    enabled: !CompositorDriver.umbrielPreviewActive
                    onToggled: checked => CompositorDriver.setUmbrielDisplay(modelData.configKey, "tearing", checked)
                }

                PreferenceToggle {
                    icon: "brightness_high"
                    text: I18n.tr("HDR")
                    checked: modelData.hdr !== "off"
                    enabled: !CompositorDriver.umbrielPreviewActive
                    onToggled: checked => CompositorDriver.setUmbrielDisplay(modelData.configKey, "hdr", checked ? "auto" : "off")
                }

                PreferenceToggle {
                    last: true
                    icon: "memory"
                    text: I18n.tr("Direct scanout")
                    checked: modelData.direct_scanout
                    enabled: !CompositorDriver.umbrielPreviewActive
                    onToggled: checked => CompositorDriver.setUmbrielDisplay(modelData.configKey, "direct_scanout", checked)
                }
            }
        }
    }
}
