pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.surfaces
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

ColumnLayout {
    id: root

    property var builtinPlugins: []
    property var thirdPartyPlugins: []
    property var parentModal: null
    property var formatOriginSubtext: null
    property var settingsRouteForPlugin: null
    property var shortCommit: null

    property string confirmingResetId: ""
    property string confirmingUninstallId: ""

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        id: builtinHeader

        first: true
        text: I18n.tr("Built-in plugins", "PluginsPage")

        SettingsSearchAnchor {
            id: builtinAnchor
            target: builtinHeader
            anchorId: "plugins.section.builtin"
        }
    }

    PreferenceGroup {
        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: builtinNoticeRow.implicitHeight + M3Tokens.padding.small * 2

            RowLayout {
                id: builtinNoticeRow

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.spacing.small

                MaterialSymbol {
                    text: "verified_user"
                    iconSize: M3Tokens.size.iconS
                    color: M3Tokens.color.m3primary
                }

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("System built-in plugins provide core desktop capabilities. They can be disabled but cannot be uninstalled.", "PluginsPage")
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                    wrapMode: Text.Wrap
                }
            }
        }

        Repeater {
            model: root.builtinPlugins

            delegate: PluginBuiltinRow {
                confirmingResetId: root.confirmingResetId
                totalCount: root.builtinPlugins.length
                onResetRequested: (unitId, pluginId) => {
                    if (root.confirmingResetId === unitId) {
                        root.confirmingResetId = "";
                        PluginManagerService.resetPlugin(unitId, pluginId);
                    } else {
                        root.confirmingResetId = unitId;
                    }
                }
            }
        }
    }

    // Third-party plugins header with hoisted Check/Update actions
    PreferenceHeader {
        id: thirdPartyHeader

        text: I18n.tr("Third-party plugins", "PluginsPage")

        // Anchor lives on the always-visible header (never hidden when plugins exist).
        SettingsSearchAnchor {
            id: thirdPartyAnchor
            target: thirdPartyHeader
            anchorId: "plugins.section.thirdparty"
        }

        M3.Button {
            visible: root.thirdPartyPlugins.length > 0
            size: "xs"
            variant: "text"
            icon: "refresh"
            text: PluginManagerService.activeQuery === "updates" ? I18n.tr("Checking…") : I18n.tr("Check all updates")
            enabled: !PluginManagerService.queryBusy
            onClicked: PluginManagerService.checkUpdates("")
        }

        M3.Button {
            visible: root.thirdPartyPlugins.length > 0 && PluginManagerService.updateCount > 0
            size: "xs"
            variant: "filled"
            icon: "download"
            text: PluginManagerService.busy && PluginManagerService.activeOp === "update-all" ? I18n.tr("Updating…") : I18n.tr("Update all (%1)").arg(PluginManagerService.updateCount)
            enabled: !PluginManagerService.busy
            onClicked: PluginManagerService.updateAllPlugins()
        }
    }

    PreferenceGroup {
        PreferenceInfo {
            visible: root.thirdPartyPlugins.length === 0
            icon: "info"
            label: I18n.tr("No third-party plugins installed yet")
            subtext: I18n.tr("Install from Browse or Repositories, or add manually via Git URL.")
        }

        Repeater {
            model: root.thirdPartyPlugins

            delegate: PluginThirdPartyRow {
                confirmingUninstallId: root.confirmingUninstallId
                totalCount: root.thirdPartyPlugins.length
                parentModal: root.parentModal
                formatOriginSubtext: root.formatOriginSubtext
                settingsRouteForPlugin: root.settingsRouteForPlugin
                shortCommit: root.shortCommit
                onUninstallRequested: unitId => {
                    if (root.confirmingUninstallId === unitId) {
                        root.confirmingUninstallId = "";
                        PluginManagerService.removePlugin(unitId);
                    } else {
                        root.confirmingUninstallId = unitId;
                    }
                }
            }
        }
    }
}
