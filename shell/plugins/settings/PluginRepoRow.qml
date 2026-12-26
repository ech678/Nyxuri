pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Single compact repository entity row (replaces 4 stacked full rows).
ConnectedRect {
    id: root

    required property var modelData
    required property int index
    property int totalCount: 0
    property string confirmingRemoveRepoSlug: ""
    property var formatTimestamp: null

    signal editRequested(var repo)
    signal removeRequested(string slug)

    Layout.fillWidth: true
    implicitHeight: Math.max(M3Tokens.dp(64), rowLayout.implicitHeight + M3Tokens.padding.medium * 2)

    readonly property bool isPending: PluginManagerService.busy && PluginManagerService.targetPluginId === root.modelData.slug
    readonly property bool isConfirmRemove: root.confirmingRemoveRepoSlug === root.modelData.slug

    RowLayout {
        id: rowLayout

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.largeIncreased
        anchors.rightMargin: M3Tokens.padding.largeIncreased
        spacing: M3Tokens.spacing.small

        MaterialSymbol {
            text: root.modelData.kind === "path" ? "folder" : "source"
            iconSize: M3Tokens.size.iconM
            fill: 1
            color: root.modelData.enabled === true ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                text: (root.modelData.name || root.modelData.slug) + (root.modelData.official ? " · " + I18n.tr("Preset") : "")
                color: M3Tokens.color.m3onSurface
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                font.weight: M3Tokens.type.baseline.bodyMedium.weight
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                text: {
                    if (root.isConfirmRemove)
                        return I18n.tr("Click confirm to drop subscription (installed plugins stay)");
                    const parts = [root.modelData.slug, root.modelData.kind];
                    if (root.modelData.ref)
                        parts.push(root.modelData.ref);
                    if (root.modelData.cached)
                        parts.push(I18n.tr("%1 plugin(s)").arg(root.modelData.plugin_count || 0));
                    else if (root.modelData.kind === "git")
                        parts.push(I18n.tr("Not cached"));
                    if (root.modelData.last_pulled && root.formatTimestamp)
                        parts.push(root.formatTimestamp(root.modelData.last_pulled));
                    return parts.join(" · ");
                }
                color: root.isConfirmRemove ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                elide: Text.ElideRight
            }
        }

        M3.IconButton {
            id: refreshRepoBtn

            visible: !root.isConfirmRemove
            size: "xs"
            variant: "standard"
            icon: "sync"
            enabled: !root.isPending
            accessibleName: I18n.tr("Refresh repository")
            onClicked: PluginManagerService.refreshRepos(root.modelData.slug, true)

            PopupToolTip {
                extraVisibleCondition: refreshRepoBtn.hovered
                text: refreshRepoBtn.accessibleName
            }
        }

        M3.IconButton {
            id: editRepoBtn

            visible: !root.isConfirmRemove
            size: "xs"
            variant: "standard"
            icon: "edit"
            enabled: !root.isPending
            accessibleName: I18n.tr("Edit repository")
            onClicked: root.editRequested(root.modelData)

            PopupToolTip {
                extraVisibleCondition: editRepoBtn.hovered
                text: editRepoBtn.accessibleName
            }
        }

        M3.Button {
            visible: root.isConfirmRemove
            size: "xs"
            variant: "filled"
            tone: "error"
            icon: "delete"
            text: I18n.tr("Confirm")
            enabled: !root.isPending
            onClicked: root.removeRequested(root.modelData.slug)
        }

        M3.IconButton {
            id: removeRepoBtn

            visible: !root.isConfirmRemove
            size: "xs"
            variant: "standard"
            tone: "error"
            icon: "delete"
            enabled: !root.isPending
            accessibleName: I18n.tr("Remove repository")
            onClicked: root.removeRequested(root.modelData.slug)

            PopupToolTip {
                extraVisibleCondition: removeRepoBtn.hovered
                text: removeRepoBtn.accessibleName
            }
        }

        M3.Switch {
            checked: root.modelData.enabled === true
            checkedIcon: "check"
            enabled: !root.isPending
            accessibleName: root.modelData.name || root.modelData.slug
            onToggled: PluginManagerService.setRepoEnabled(root.modelData.slug, checked)
        }
    }
}
