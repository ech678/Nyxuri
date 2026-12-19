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
    }
}
