pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.input
import qs.services.shell
import qs.services.surfaces
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences
import qs.ui.containers

// Niri compositor page: replaces 4 stacked identical "First-time setup" cards
// and the raw dot-joined status string with individual clear integration rows.
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("compositor-niri")

    readonly property Item searchLeaf: root.flickable
    property var parentModal: null
    property bool presentationActive: false

    readonly property var integrationItems: [
        {
            "feature": "hot-corners",
            "icon": "touch_app",
            "title": I18n.tr("Hot corners integration"),
            "desc": I18n.tr("Disable Niri's built-in hot corner so Nyxuri Shell hot corners can take over.")
        },
        {
            "feature": "layer-rules",
            "icon": "dashboard",
            "title": I18n.tr("Overview integration"),
            "desc": I18n.tr("Create or connect backdrop rules and make the global workspace background transparent.")
        },
        {
            "feature": "effects",
            "icon": "blur_on",
            "title": I18n.tr("Background effects"),
            "desc": I18n.tr("Create or connect the Nyxuri X-Ray rules.")
        },
        {
            "feature": "cursor",
            "icon": "arrow_selector_tool",
            "title": I18n.tr("Cursor integration"),
            "desc": I18n.tr("Create or connect the Nyxuri cursor configuration.")
        }
    ]

    function stateLabel(state) {
        if (state === "ready")
            return I18n.tr("Ready");
        if (state === "loading")
            return I18n.tr("Checking…");
        if (state === "unsupported")
            return I18n.tr("Unsupported");
        return I18n.tr("Needs setup");
    }

    Component.onCompleted: CompositorDriver.refreshConfig()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        InlineStatusBanner {
            Layout.fillWidth: true
            Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
            visible: CompositorDriver.configLoadFailed && CompositorDriver.configError.length > 0
            tone: "error"
            message: CompositorDriver.configError
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
            visible: CompositorDriver.configFeatureError.length > 0
            tone: "error"
            message: CompositorDriver.configFeatureError
        }

        // 1. Session & connection
        PreferenceHeader {
            first: true
            text: I18n.tr("Session and connection")
        }

        PreferenceGroup {
            PreferenceAction {
                id: ipcRow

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

                SettingsSearchAnchor {
                    target: ipcRow
                    anchorId: "compositor-niri.section.connection"
                }
            }
        }

        // 2. KDL integration (individual status rows + inline Configure action)
        PreferenceHeader {
            text: I18n.tr("KDL integration")

            M3.IconButton {
                id: refreshBtn
                size: "xs"
                variant: "standard"
                icon: "refresh"
                accessibleName: I18n.tr("Refresh")
                onClicked: CompositorDriver.refreshConfig()

                PopupToolTip {
                    extraVisibleCondition: refreshBtn.hovered
                    text: refreshBtn.accessibleName
                }
            }
        }

        PreferenceGroup {
            id: integrationGroup

            SettingsSearchAnchor {
                target: integrationGroup
                anchorId: "compositor-niri.section.integration"
            }

            Repeater {
                model: root.integrationItems

                delegate: ConnectedRect {
                    id: featureRow

                    required property var modelData
                    readonly property string state: CompositorDriver.configState(modelData.feature)
                    readonly property bool ready: state === "ready"
                    readonly property bool busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === modelData.feature
                    readonly property bool actionable: !ready && state !== "unsupported" && state !== "loading"

                    Layout.fillWidth: true
                    implicitHeight: Math.max(M3Tokens.dp(60), featureLayout.implicitHeight + M3Tokens.padding.medium * 2)

                    RowLayout {
                        id: featureLayout

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: M3Tokens.padding.largeIncreased
                        anchors.rightMargin: M3Tokens.padding.largeIncreased
                        spacing: M3Tokens.spacing.small

                        MaterialSymbol {
                            text: featureRow.ready ? "check_circle" : featureRow.modelData.icon
                            iconSize: M3Tokens.size.iconM
                            fill: 1
                            color: featureRow.ready ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: featureRow.modelData.title
                                color: M3Tokens.color.m3onSurface
                                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                font.weight: M3Tokens.type.baseline.bodyMedium.weight
                                elide: Text.ElideRight
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: featureRow.modelData.desc
                                color: M3Tokens.color.m3onSurfaceVariant
                                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                elide: Text.ElideRight
                            }
                        }

                        StyledText {
                            visible: !featureRow.actionable && !featureRow.busy
                            text: root.stateLabel(featureRow.state)
                            color: featureRow.ready ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelMedium.size)
                            font.weight: M3Tokens.type.baseline.labelMedium.weight
                        }

                        M3.LoadingIndicator {
                            visible: featureRow.busy
                            size: M3Tokens.dp(18)
                            running: visible
                            contained: false
                        }

                        M3.Button {
                            visible: featureRow.actionable && !featureRow.busy
                            size: "xs"
                            variant: "tonal"
                            enabled: !CompositorDriver.configBusy
                            text: I18n.tr("Configure")
                            onClicked: CompositorDriver.setupConfig(featureRow.modelData.feature)
                        }
                    }
                }
            }
        }

        // 3. Shortcuts
        PreferenceHeader {
            text: I18n.tr("Shortcuts")
        }

        PreferenceGroup {
            PreferenceAction {
                icon: "keyboard"
                text: I18n.tr("Shortcut map")
                subtext: I18n.tr("View parsed Niri key bindings")
                trailingIcon: "open_in_new"
                onClicked: ShortcutMapService.open()
            }
        }
    }
}
