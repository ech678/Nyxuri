pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

ColumnLayout {
    id: root

    required property var modelData
    required property int index
    property int totalCount: 0
    property string confirmingUninstallId: ""
    property var parentModal: null
    property var formatOriginSubtext: null
    property var settingsRouteForPlugin: null
    property var shortCommit: null

    signal uninstallRequested(string unitId)

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    readonly property bool isPending: UnitControlService.pendingUnitId === root.modelData.unitId || (PluginManagerService.busy && (PluginManagerService.targetPluginId === root.modelData.unitId || PluginManagerService.activeOp === "update-all"))
    readonly property bool isEnabled: StateProjection.isEnabledUnit(root.modelData.unitId)
    readonly property bool isTripped: !!ShellStartupService.trippedUnits[root.modelData.unitId]
    readonly property bool isUninstallConfirm: root.confirmingUninstallId === root.modelData.unitId
    readonly property var updInfo: (PluginManagerService.updateStatus || {})[root.modelData.unitId] || null
    readonly property bool hasUpdate: root.updInfo !== null && root.updInfo.has_update === true
    readonly property string settingsRouteId: root.settingsRouteForPlugin ? root.settingsRouteForPlugin(root.modelData.unitId) : ""
    readonly property var originInfo: (PluginManagerService.installedSources || {})[root.modelData.unitId] || null
    readonly property string originSubtext: root.formatOriginSubtext ? root.formatOriginSubtext(root.modelData, root.isPending, root.isTripped, root.isEnabled) : ""

    PreferenceToggle {
        first: false
        last: false
        text: I18n.tr(root.modelData.label)
        subtext: root.originSubtext
        checked: root.isEnabled
        enabled: !root.isPending && UnitControlService.canToggle(root.modelData.unitId)
        onToggled: UnitControlService.setUnit(root.modelData.unitId, checked)
    }

    PreferenceAction {
        visible: root.settingsRouteId.length > 0 && root.isEnabled
        icon: "settings"
        text: I18n.tr("Plugin settings")
        subtext: I18n.tr("Open settings page registered by this plugin")
        trailingIcon: "chevron_right"
        onClicked: {
            if (root.parentModal && typeof root.parentModal.openPage === "function")
                root.parentModal.openPage(root.settingsRouteId);
        }
    }

    PreferenceAction {
        icon: root.hasUpdate ? "system_update_alt" : "sync"
        text: root.hasUpdate ? I18n.tr("Update available (%1)").arg(root.shortCommit ? root.shortCommit(root.updInfo.new_commit) : "") : I18n.tr("Check for updates")
        subtext: root.originInfo && root.originInfo.url ? root.originInfo.url : I18n.tr("Pull fast-forward updates from origin Git repository")
        trailingIcon: root.hasUpdate ? "download" : "chevron_right"
        enabled: !root.isPending
        onClicked: PluginManagerService.updatePlugin(root.modelData.unitId)
    }

    PreferenceAction {
        icon: "folder_open"
        text: I18n.tr("Open source directory")
        subtext: root.modelData.dir
        trailingIcon: "open_in_new"
        onClicked: PluginManagerService.openPluginDir(root.modelData.dir)
    }

    PreferenceAction {
        last: root.index === root.totalCount - 1
        icon: "delete"
        text: root.isUninstallConfirm ? I18n.tr("Confirm permanent uninstallation?") : I18n.tr("Uninstall plugin")
        subtext: root.isUninstallConfirm ? I18n.tr("Click again to remove plugin files from disk and erase from ledger") : I18n.tr("Safely disable and remove this third-party plugin")
        trailingIcon: root.isUninstallConfirm ? "warning" : "chevron_right"
        enabled: !root.isPending
        onClicked: root.uninstallRequested(root.modelData.unitId)
    }
}
