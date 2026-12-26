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
    property string confirmingRemoveRepoSlug: ""
    property var formatTimestamp: null

    signal editRequested(var repo)
    signal removeRequested(string slug)

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    readonly property bool isPending: PluginManagerService.busy && PluginManagerService.targetPluginId === root.modelData.slug
    readonly property bool isConfirmRemove: root.confirmingRemoveRepoSlug === root.modelData.slug

    PreferenceToggle {
        first: false
        last: false
        text: (root.modelData.name || root.modelData.slug) + (root.modelData.official ? " · " + I18n.tr("Preset") : "")
        subtext: {
            const parts = [root.modelData.slug, root.modelData.kind];
            if (root.modelData.ref)
                parts.push(root.modelData.ref);
            parts.push(root.modelData.url);
            if (root.modelData.cached)
                parts.push(I18n.tr("%1 plugin(s)").arg(root.modelData.plugin_count || 0));
            else if (root.modelData.kind === "git")
                parts.push(I18n.tr("Not cached"));
            return parts.join(" · ");
        }
        checked: root.modelData.enabled === true
        enabled: !root.isPending
        onToggled: PluginManagerService.setRepoEnabled(root.modelData.slug, checked)
    }

    PreferenceAction {
        icon: "sync"
        text: I18n.tr("Refresh repository")
        subtext: root.modelData.last_pulled ? I18n.tr("Last synced: %1").arg(root.formatTimestamp ? root.formatTimestamp(root.modelData.last_pulled) : "") : (root.modelData.kind === "path" ? I18n.tr("Local read-only directory") : I18n.tr("Fetch plugin index from remote repository"))
        trailingIcon: "chevron_right"
        enabled: !root.isPending
        onClicked: PluginManagerService.refreshRepos(root.modelData.slug, true)
    }

    PreferenceAction {
        icon: "edit"
        text: I18n.tr("Edit repository")
        subtext: I18n.tr("Change display name, URL, or branch")
        trailingIcon: "chevron_right"
        enabled: !root.isPending
        onClicked: root.editRequested(root.modelData)
    }

    PreferenceAction {
        last: root.index === root.totalCount - 1
        icon: "delete"
        text: root.isConfirmRemove ? I18n.tr("Confirm remove repository?") : I18n.tr("Remove repository")
        subtext: root.isConfirmRemove ? I18n.tr("Click again to remove subscription and mirror cache (installed plugins remain untouched)") : I18n.tr("Drop subscription and cached clone; keep installed plugins")
        trailingIcon: root.isConfirmRemove ? "warning" : "chevron_right"
        enabled: !root.isPending
        onClicked: root.removeRequested(root.modelData.slug)
    }
}
