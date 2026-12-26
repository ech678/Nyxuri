pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

NexusPageBase {
    id: root

    title: SpotlightCatalog.title("compositor-niri")

    readonly property Item searchLeaf: root.flickable
    property var parentModal: null
    property bool presentationActive: false

    Component.onCompleted: CompositorDriver.refreshConfig()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        PreferenceHeader {
            first: true
            text: I18n.tr("Session and connection")
        }

        PreferenceAction {
            first: true
            last: !CompositorDriver.configLoadFailed
            icon: "hub"
            text: I18n.tr("Niri IPC")
            subtext: !CompositorDriver.available
                ? I18n.tr("Niri session not detected")
                : CompositorDriver.connected
                    ? I18n.tr("Connected") + (CompositorDriver.compositorVersion !== "" ? " · " + CompositorDriver.compositorVersion : "")
                    : CompositorDriver.reconnecting ? I18n.tr("Reconnecting") : I18n.tr("Disconnected")
            trailingIcon: CompositorDriver.available && !CompositorDriver.connected ? "restart_alt" : ""
            onClicked: {
                if (CompositorDriver.available && !CompositorDriver.connected)
                    CompositorDriver.reconnect();
            }
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: CompositorDriver.configLoadFailed && CompositorDriver.configError.length > 0
            tone: "error"
            message: CompositorDriver.configError
        }

        PreferenceHeader {
            text: I18n.tr("KDL integration")
        }

        CompositorSetupPrompt {
            Layout.fillWidth: true
            title: I18n.tr("Hot corners integration")
            description: I18n.tr("Disable Niri's built-in hot corner so Nyxuri Shell hot corners can take over.")
            compositorLabel: CompositorDriver.compositorLabel
            integrationState: CompositorDriver.configState("hot-corners")
            busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === "hot-corners"
            blocked: CompositorDriver.configBusy
            error: CompositorDriver.configFeatureError
            onSetupRequested: CompositorDriver.setupConfig("hot-corners")
        }

        CompositorSetupPrompt {
            Layout.fillWidth: true
            title: I18n.tr("Overview integration")
            description: I18n.tr("Create or connect backdrop rules and make the global workspace background transparent.")
            compositorLabel: CompositorDriver.compositorLabel
            integrationState: CompositorDriver.configState("layer-rules")
            busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === "layer-rules"
            blocked: CompositorDriver.configBusy
            error: CompositorDriver.configFeatureError
            onSetupRequested: CompositorDriver.setupConfig("layer-rules")
        }

        CompositorSetupPrompt {
            Layout.fillWidth: true
            title: I18n.tr("Background effects")
            description: I18n.tr("Create or connect the Nyxuri X-Ray rules.")
            compositorLabel: CompositorDriver.compositorLabel
            integrationState: CompositorDriver.configState("effects")
            busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === "effects"
            blocked: CompositorDriver.configBusy
            error: CompositorDriver.configFeatureError
            onSetupRequested: CompositorDriver.setupConfig("effects")
        }

        CompositorSetupPrompt {
            Layout.fillWidth: true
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
                I18n.tr("Overview: %1").arg(CompositorDriver.configState("layer-rules")),
                I18n.tr("Effects: %1").arg(CompositorDriver.configState("effects")),
                I18n.tr("Cursor: %1").arg(CompositorDriver.configState("cursor"))
            ].join(" · ")
        }

        PreferenceHeader {
            text: I18n.tr("Shortcuts")
        }

        PreferenceAction {
            first: true
            last: true
            icon: "keyboard"
            text: I18n.tr("Shortcut map")
            subtext: I18n.tr("View parsed Niri key bindings")
            trailingIcon: "open_in_new"
            onClicked: ShortcutMapService.open()
        }
    }
}
