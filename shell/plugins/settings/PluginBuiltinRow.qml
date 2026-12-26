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
    property string confirmingResetId: ""

    signal resetRequested(string unitId, string pluginId)

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    readonly property bool isPending: UnitControlService.pendingUnitId === root.modelData.unitId || (PluginManagerService.busy && PluginManagerService.targetPluginId === root.modelData.unitId)
    readonly property bool isEnabled: StateProjection.isEnabledUnit(root.modelData.unitId)
    readonly property bool isTripped: !!ShellStartupService.trippedUnits[root.modelData.unitId]
    readonly property bool isResetConfirm: root.confirmingResetId === root.modelData.unitId
    readonly property bool isCompositor: root.modelData.category === "compositor"
    readonly property bool isActiveCompositor: root.isCompositor && root.modelData.id === CompositorDriver.sessionCompositor

    PreferenceToggle {
        first: false
        last: false
        text: I18n.tr(root.modelData.label)
        subtext: root.isPending ? I18n.tr("Applying…") : root.isTripped ? I18n.tr("Failed (circuit breaker tripped — toggle to retry)") : root.isCompositor ? (root.isActiveCompositor ? (root.isEnabled ? I18n.tr("Active compositor driver") : I18n.tr("Disabled (active session compositor)")) : I18n.tr("Standby compositor driver (inactive in this session)")) : (root.isEnabled ? I18n.tr("Enabled") : I18n.tr("Disabled"))
        checked: root.isEnabled
        enabled: !root.isPending && UnitControlService.canToggle(root.modelData.unitId)
        onToggled: UnitControlService.setUnit(root.modelData.unitId, checked)
    }

    PreferenceAction {
        last: root.index === root.totalCount - 1
        icon: "restart_alt"
        text: root.isResetConfirm ? I18n.tr("Confirm reset to default configuration?") : I18n.tr("Reset to default configuration")
        subtext: root.isResetConfirm ? I18n.tr("Click again to clear custom options and revert to upstream defaults") : I18n.tr("Built-in system plugin · Cannot be uninstalled")
        trailingIcon: root.isResetConfirm ? "check" : "chevron_right"
        enabled: !root.isPending
        onClicked: root.resetRequested(root.modelData.unitId, root.modelData.id)
    }
}
