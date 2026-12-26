pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Single compact built-in plugin entity row (replaces 2 stacked full rows).
ConnectedRect {
    id: root

    required property var modelData
    required property int index
    property int totalCount: 0
    property string confirmingResetId: ""

    signal resetRequested(string unitId, string pluginId)

    Layout.fillWidth: true
    implicitHeight: Math.max(M3Tokens.dp(60), rowLayout.implicitHeight + M3Tokens.padding.medium * 2)

    readonly property bool isPending: UnitControlService.pendingUnitId === root.modelData.unitId || (PluginManagerService.busy && PluginManagerService.targetPluginId === root.modelData.unitId)
    readonly property bool isEnabled: StateProjection.isEnabledUnit(root.modelData.unitId)
    readonly property bool isTripped: !!ShellStartupService.trippedUnits[root.modelData.unitId]
    readonly property bool isResetConfirm: root.confirmingResetId === root.modelData.unitId
    readonly property bool isCompositor: root.modelData.category === "compositor"
    readonly property bool isActiveCompositor: root.isCompositor && root.modelData.id === CompositorDriver.sessionCompositor

    RowLayout {
        id: rowLayout

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.largeIncreased
        spacing: M3Tokens.spacing.small

        MaterialSymbol {
            text: root.isTripped ? "error" : (root.isCompositor ? "view_carousel" : "widgets")
            iconSize: M3Tokens.size.iconM
            fill: 1
            color: root.isTripped ? M3Tokens.color.m3error : (root.isEnabled ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant)
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                text: I18n.tr(root.modelData.label)
                color: M3Tokens.color.m3onSurface
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                font.weight: M3Tokens.type.baseline.bodyMedium.weight
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                text: root.isResetConfirm
                    ? I18n.tr("Click confirm to reset custom options to defaults")
                    : root.isPending
                        ? I18n.tr("Applying…")
                        : root.isTripped
                            ? I18n.tr("Failed (circuit breaker tripped — toggle to retry)")
                            : root.isCompositor
                                ? (root.isActiveCompositor ? (root.isEnabled ? I18n.tr("Active compositor driver") : I18n.tr("Disabled (active session compositor)")) : I18n.tr("Standby compositor driver (inactive in this session)"))
                                : (root.isEnabled ? I18n.tr("Enabled") : I18n.tr("Disabled"))
                color: root.isResetConfirm || root.isTripped ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                elide: Text.ElideRight
            }
        }

        M3.Button {
            visible: root.isResetConfirm
            size: "xs"
            variant: "filled"
            tone: "error"
            icon: "restart_alt"
            text: I18n.tr("Confirm")
            enabled: !root.isPending
            onClicked: root.resetRequested(root.modelData.unitId, root.modelData.id)
        }

        M3.IconButton {
            id: resetBtn

            visible: !root.isResetConfirm
            size: "xs"
            variant: "standard"
            icon: "restart_alt"
            enabled: !root.isPending
            accessibleName: I18n.tr("Reset to default configuration")
            onClicked: root.resetRequested(root.modelData.unitId, root.modelData.id)

            PopupToolTip {
                extraVisibleCondition: resetBtn.hovered
                text: resetBtn.accessibleName
            }
        }

        M3.Switch {
            checked: root.isEnabled
            checkedIcon: "check"
            enabled: !root.isPending && UnitControlService.canToggle(root.modelData.unitId)
            accessibleName: I18n.tr(root.modelData.label)
            onToggled: UnitControlService.setUnit(root.modelData.unitId, checked)
        }
    }
}
