pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Single compact third-party plugin entity row (replaces 5 stacked full rows).
ConnectedRect {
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
    implicitHeight: Math.max(M3Tokens.dp(64), rowLayout.implicitHeight + M3Tokens.padding.medium * 2)

    readonly property bool isPending: UnitControlService.pendingUnitId === root.modelData.unitId || (PluginManagerService.busy && (PluginManagerService.targetPluginId === root.modelData.unitId || PluginManagerService.activeOp === "update-all"))
    readonly property bool isEnabled: StateProjection.isEnabledUnit(root.modelData.unitId)
    readonly property bool isTripped: !!ShellStartupService.trippedUnits[root.modelData.unitId]
    readonly property bool isUninstallConfirm: root.confirmingUninstallId === root.modelData.unitId
    readonly property var updInfo: (PluginManagerService.updateStatus || {})[root.modelData.unitId] || null
    readonly property bool hasUpdate: root.updInfo !== null && root.updInfo.has_update === true
    readonly property string settingsRouteId: root.settingsRouteForPlugin ? root.settingsRouteForPlugin(root.modelData.unitId) : ""
    readonly property string originSubtext: root.formatOriginSubtext ? root.formatOriginSubtext(root.modelData, root.isPending, root.isTripped, root.isEnabled) : ""

    RowLayout {
        id: rowLayout

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.largeIncreased
        spacing: M3Tokens.spacing.small

        MaterialSymbol {
            text: root.isTripped ? "error" : "extension"
            iconSize: M3Tokens.size.iconM
            fill: 1
            color: root.isTripped ? M3Tokens.color.m3error : (root.hasUpdate ? M3Tokens.color.m3tertiary : (root.isEnabled ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant))
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.small

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr(root.modelData.label)
                    color: M3Tokens.color.m3onSurface
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                    font.weight: M3Tokens.type.baseline.bodyMedium.weight
                    elide: Text.ElideRight
                }

                M3.Surface {
                    visible: root.hasUpdate
                    implicitWidth: updateBadge.implicitWidth + M3Tokens.padding.small * 2
                    implicitHeight: updateBadge.implicitHeight + M3Tokens.dp(2)
                    radius: M3Tokens.shape.full
                    surfaceColor: M3Tokens.color.m3primaryContainer

                    StyledText {
                        id: updateBadge
                        anchors.centerIn: parent
                        text: root.hasUpdate && root.updInfo && root.shortCommit ? root.shortCommit(root.updInfo.new_commit) : I18n.tr("Update")
                        color: M3Tokens.color.m3onPrimaryContainer
                        font.family: M3Tokens.font.mono
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                text: root.isUninstallConfirm ? I18n.tr("Click confirm to remove files from disk and ledger") : root.originSubtext
                color: root.isUninstallConfirm || root.isTripped ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                elide: Text.ElideRight
            }
        }

        M3.IconButton {
            id: settingsBtn

            visible: !root.isUninstallConfirm && root.settingsRouteId.length > 0 && root.isEnabled
            size: "xs"
            variant: "standard"
            icon: "settings"
            accessibleName: I18n.tr("Plugin settings")
            onClicked: {
                if (root.parentModal && typeof root.parentModal.openPage === "function")
                    root.parentModal.openPage(root.settingsRouteId);
            }

            PopupToolTip {
                extraVisibleCondition: settingsBtn.hovered
                text: settingsBtn.accessibleName
            }
        }

        M3.IconButton {
            id: updateBtn

            visible: !root.isUninstallConfirm
            size: "xs"
            variant: root.hasUpdate ? "tonal" : "standard"
            icon: root.hasUpdate ? "download" : "sync"
            enabled: !root.isPending
            accessibleName: root.hasUpdate ? I18n.tr("Update available (%1)").arg(root.shortCommit ? root.shortCommit(root.updInfo.new_commit) : "") : I18n.tr("Check for updates")
            onClicked: PluginManagerService.updatePlugin(root.modelData.unitId)

            PopupToolTip {
                extraVisibleCondition: updateBtn.hovered
                text: updateBtn.accessibleName
            }
        }

        M3.IconButton {
            id: openDirBtn

            visible: !root.isUninstallConfirm
            size: "xs"
            variant: "standard"
            icon: "folder_open"
            accessibleName: I18n.tr("Open source directory")
            onClicked: PluginManagerService.openPluginDir(root.modelData.dir)

            PopupToolTip {
                extraVisibleCondition: openDirBtn.hovered
                text: openDirBtn.accessibleName
            }
        }

        M3.Button {
            visible: root.isUninstallConfirm
            size: "xs"
            variant: "filled"
            tone: "error"
            icon: "delete"
            text: I18n.tr("Confirm")
            enabled: !root.isPending
            onClicked: root.uninstallRequested(root.modelData.unitId)
        }

        M3.IconButton {
            id: uninstallBtn

            visible: !root.isUninstallConfirm
            size: "xs"
            variant: "standard"
            tone: "error"
            icon: "delete"
            enabled: !root.isPending
            accessibleName: I18n.tr("Uninstall plugin")
            onClicked: root.uninstallRequested(root.modelData.unitId)

            PopupToolTip {
                extraVisibleCondition: uninstallBtn.hovered
                text: uninstallBtn.accessibleName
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
