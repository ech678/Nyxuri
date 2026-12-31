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
import "components"

// Browse section: live NexusSearchBar filtering (zero card-in-card nesting) +
// responsive 2-column PluginCatalogCard grid + collapsible manual Git install.
ColumnLayout {
    id: root

    property var filteredCatalog: []
    property var availableCategories: []
    property var enabledRepos: []
    property string catalogFilter: "all"
    property bool enableOnInstall: true
    property var localizedText: null

    signal catalogQueryEdited(string value)
    signal catalogFilterEdited(string value)
    signal enableOnInstallEdited(bool value)
    signal manageReposRequested

    Layout.fillWidth: true
    spacing: M3Tokens.spacing.small

    PreferenceHeader {
        id: browseHeader

        first: true
        text: I18n.tr("Browse repositories", "PluginsPage")

        SettingsSearchAnchor {
            id: browseAnchor
            target: browseHeader
            anchorId: "plugins.section.browse"
        }

        M3.Button {
            size: "xs"
            variant: "tonal"
            icon: "refresh"
            text: PluginManagerService.busy && PluginManagerService.activeOp === "repo-refresh" ? I18n.tr("Syncing…") : I18n.tr("Refresh")
            enabled: !PluginManagerService.busy && root.enabledRepos.length > 0
            onClicked: PluginManagerService.refreshRepos("", true)
        }
    }

    // Live search bar (instant filtering, zero double-nested ConnectedRect).
    RowLayout {
        Layout.fillWidth: true
        spacing: M3Tokens.spacing.small

        NexusSearchBar {
            id: catalogSearchBar

            Layout.fillWidth: true
            placeholderText: I18n.tr("Filter by name, id, author, or tag…")
            onTextChanged: root.catalogQueryEdited(text)
        }
    }

    Flow {
        Layout.fillWidth: true
        spacing: M3Tokens.spacing.extraSmall

        Repeater {
            model: ["all", "official", "available", "installed"].concat(root.availableCategories)

            delegate: M3.Button {
                required property string modelData
                size: "xs"
                variant: "tonal"
                toggleable: true
                autoToggle: false
                checked: root.catalogFilter === modelData
                text: {
                    if (modelData === "all")
                        return I18n.tr("All");
                    if (modelData === "official")
                        return I18n.tr("Community preset");
                    if (modelData === "available")
                        return I18n.tr("Not installed");
                    if (modelData === "installed")
                        return I18n.tr("Installed");
                    return modelData;
                }
                onClicked: root.catalogFilterEdited(modelData)
            }
        }
    }

    PreferenceGroup {
        PreferenceToggle {
            icon: "bolt"
            text: I18n.tr("Enable on install")
            subtext: I18n.tr("Immediately activate newly installed plugins")
            checked: root.enableOnInstall
            onToggled: root.enableOnInstallEdited(checked)
        }
    }

    // Empty / no enabled repos state
    PreferenceGroup {
        visible: root.filteredCatalog.length === 0

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: emptyCatalogCol.implicitHeight + M3Tokens.padding.large * 2

            ColumnLayout {
                id: emptyCatalogCol

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.spacing.small

                StyledText {
                    Layout.fillWidth: true
                    text: root.enabledRepos.length === 0 ? I18n.tr("No plugin repositories are enabled. Repositories are optional and never loaded automatically.") : I18n.tr("No plugins found in cached repositories. Click Refresh to sync enabled repositories.")
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                    wrapMode: Text.Wrap
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: M3Tokens.spacing.small

                    M3.Button {
                        size: "s"
                        variant: "text"
                        icon: "source"
                        text: I18n.tr("Manage repositories")
                        onClicked: root.manageReposRequested()
                    }

                    M3.Button {
                        size: "s"
                        variant: "filled"
                        visible: PluginManagerService.officialRepoAvailable
                        icon: "add"
                        text: I18n.tr("Add community repo")
                        enabled: !PluginManagerService.busy
                        onClicked: PluginManagerService.addRepo("official", "", "", "", false)
                    }
                }
            }
        }
    }

    // Responsive 2-column catalog grid
    GridLayout {
        visible: root.filteredCatalog.length > 0
        Layout.fillWidth: true
        columns: width < M3Tokens.dp(520) ? 1 : 2
        columnSpacing: M3Tokens.spacing.small
        rowSpacing: M3Tokens.spacing.small

        Repeater {
            model: root.filteredCatalog

            delegate: PluginCatalogCard {
                totalCount: root.filteredCatalog.length
                enableOnInstall: root.enableOnInstall
                localizedText: root.localizedText
            }
        }
    }

    PluginsManualInstallSection {
        enableOnInstall: root.enableOnInstall
    }
}
