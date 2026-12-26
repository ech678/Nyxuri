pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.preferences
import qs.ui.legacy

ColumnLayout {
    id: root

    property var builtinPlugins: []
    property var thirdPartyPlugins: []
    property var parentModal: null
    property var formatOriginSubtext: null
    property var settingsRouteForPlugin: null
    property var shortCommit: null

    // Installed state
    property string confirmingResetId: ""
    property string confirmingUninstallId: ""

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Built-in plugins", "PluginsPage")
    }

    ConnectedRect {
        id: builtinNoticeCard

        first: true
        last: root.builtinPlugins.length === 0
        Layout.fillWidth: true
        implicitHeight: builtinNoticeRow.implicitHeight + NexusStyle.padding.medium * 2

        RowLayout {
            id: builtinNoticeRow

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: NexusStyle.padding.largeIncreased
            anchors.rightMargin: NexusStyle.padding.largeIncreased
            spacing: NexusStyle.padding.small

            MaterialSymbol {
                text: "verified_user"
                iconSize: NexusStyle.icon.medium
                color: Appearance.m3colors.m3primary
            }

            StyledText {
                Layout.fillWidth: true
                text: I18n.tr("System built-in plugins provide core desktop capabilities. They can be disabled but cannot be uninstalled.", "PluginsPage")
                color: Appearance.m3colors.m3onSurfaceVariant
                font.pixelSize: NexusStyle.font.bodySmall
                wrapMode: Text.Wrap
            }
        }

        SettingsSearchAnchor {
            id: builtinAnchor
            target: builtinNoticeCard
            anchorId: "plugins.section.builtin"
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

    // Third-party Plugins Section
    PreferenceHeader {
        Layout.topMargin: NexusStyle.spacing.medium
        text: I18n.tr("Third-party plugins", "PluginsPage")
    }

    ConnectedRect {
        id: thirdPartyToolbar

        visible: root.thirdPartyPlugins.length > 0
        first: true
        last: false
        Layout.fillWidth: true
        implicitHeight: toolbarRow.implicitHeight + NexusStyle.padding.small * 2

        RowLayout {
            id: toolbarRow

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: NexusStyle.padding.largeIncreased
            anchors.rightMargin: NexusStyle.padding.largeIncreased
            spacing: NexusStyle.padding.small

            StyledText {
                Layout.fillWidth: true
                text: PluginManagerService.updateCount > 0 ? I18n.tr("%1 update(s) available", "PluginsPage").arg(PluginManagerService.updateCount) : I18n.tr("%1 third-party plugin(s) installed", "PluginsPage").arg(root.thirdPartyPlugins.length)
                color: PluginManagerService.updateCount > 0 ? Appearance.m3colors.m3primary : Appearance.m3colors.m3onSurfaceVariant
                font.pixelSize: NexusStyle.font.bodySmall
            }

            ActionButton {
                iconName: "refresh"
                text: PluginManagerService.activeQuery === "updates" ? I18n.tr("Checking…") : I18n.tr("Check all updates")
                enabled: !PluginManagerService.queryBusy
                onClicked: PluginManagerService.checkUpdates("")
            }

            ActionButton {
                filled: true
                visible: PluginManagerService.updateCount > 0
                iconName: "download"
                text: PluginManagerService.busy && PluginManagerService.activeOp === "update-all" ? I18n.tr("Updating…") : I18n.tr("Update all (%1)").arg(PluginManagerService.updateCount)
                enabled: !PluginManagerService.busy
                onClicked: PluginManagerService.updateAllPlugins()
            }
        }
    }

    PreferenceInfo {
        id: emptyThirdPartyNotice

        visible: root.thirdPartyPlugins.length === 0
        first: true
        last: true
        icon: "info"
        label: I18n.tr("No third-party plugins installed yet")
        subtext: I18n.tr("Install from Browse or Repositories, or add manually via Git URL.")

        SettingsSearchAnchor {
            id: thirdPartyAnchor
            target: emptyThirdPartyNotice
            anchorId: "plugins.section.thirdparty"
        }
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
