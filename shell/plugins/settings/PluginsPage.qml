pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.ui
import qs.commons.i18n
import "PluginsPageMath.js" as PluginsPageMath
import qs.ui.m3 as M3
import qs.ui.preferences

// Plugins control plane: 3 sub-tabs (Installed | Browse | Repositories) with
// top-mounted status banners and openSearchPath() tab switching.
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("plugins")

    readonly property Item searchLeaf: root.flickable
    property var parentModal: null
    property bool presentationActive: false

    property string activeTab: "installed"
    property bool enableOnInstall: true
    property string catalogQuery: ""
    property string catalogFilter: "all"

    readonly property var builtinPlugins: PluginRegistry.toggles.filter(p => !p.isThirdParty)
    readonly property var thirdPartyPlugins: PluginRegistry.toggles.filter(p => p.isThirdParty)
    readonly property var enabledRepos: (PluginManagerService.repos || []).filter(r => r.enabled === true)
    readonly property var availableCategories: PluginsPageMath.availableCategories(PluginManagerService.catalogEntries || [])
    readonly property var filteredCatalog: PluginsPageMath.filteredCatalog(PluginManagerService.catalogEntries || [], root.catalogQuery, root.catalogFilter, I18n.language || "en")

    readonly property var tabOptions: [
        {
            "value": "installed",
            "label": I18n.tr("Installed", "PluginsPage"),
            "icon": "inventory_2"
        },
        {
            "value": "browse",
            "label": I18n.tr("Browse", "PluginsPage"),
            "icon": "explore"
        },
        {
            "value": "repos",
            "label": I18n.tr("Repositories", "PluginsPage"),
            "icon": "source"
        }
    ]

    readonly property int activeTabIndex: root.activeTab === "browse" ? 1 : (root.activeTab === "repos" ? 2 : 0)

    function localizedText(value) {
        return PluginsPageMath.localizedText(value, I18n.language || "en");
    }

    function settingsRouteForPlugin(unitId) {
        return PluginsPageMath.settingsRouteForPlugin(PluginRegistry.settingsRoutes || [], unitId);
    }

    function shortCommit(sha) {
        return PluginsPageMath.shortCommit(sha);
    }

    function formatTimestamp(iso) {
        return PluginsPageMath.formatTimestamp(iso);
    }

    function formatOriginSubtext(modelData, isPending, isTripped, isEnabled) {
        return PluginsPageMath.formatOriginSubtext(modelData, isPending, isTripped, isEnabled, (PluginManagerService.installedSources || {})[modelData.unitId], text => I18n.tr(text));
    }

    function showTab(tab) {
        const value = tab === "browse" || tab === "repos" ? tab : "installed";
        root.activeTab = value;
        if (value === "browse")
            PluginManagerService.loadCatalog(false);
        else if (value === "repos")
            PluginManagerService.loadRepos();
    }

    function tabForAnchor(anchorId) {
        if (anchorId === "plugins.section.browse" || anchorId === "plugins.section.install")
            return "browse";
        if (anchorId === "plugins.section.repos")
            return "repos";
        return "installed";
    }

    function syncTabFromSearch() {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        if (id.indexOf("plugins.section.") === 0)
            root.showTab(root.tabForAnchor(id));
    }

    property bool _initialRefreshDone: false

    readonly property var statusBanners: {
        const list = [];
        if (PluginManagerService.lastError.length > 0)
            list.push({ tone: "error", message: PluginManagerService.lastError });
        if (PluginManagerService.queryError.length > 0)
            list.push({ tone: "warning", message: PluginManagerService.queryError });
        if (PluginManagerService.lastOutput.length > 0 && PluginManagerService.lastError.length === 0)
            list.push({ tone: "info", message: PluginManagerService.lastOutput });
        if (UnitControlService.lastError.length > 0)
            list.push({ tone: "error", message: UnitControlService.lastError });
        if (StateProjection.degraded)
            list.push({ tone: "error", message: I18n.tr("The unit ledger is unreadable; every unit is shown as enabled.") });
        const tripped = ShellStartupService.trippedUnitList();
        if (tripped.length > 0)
            list.push({ tone: "error", message: I18n.tr("UI plugin circuit breaker tripped: %1").arg(tripped.map(entry => entry.unit + " (" + entry.reason + ")").join(", ")) });
        const failed = PluginRegistry.failedPlugins || [];
        if (failed.length > 0)
            list.push({ tone: "warning", message: I18n.tr("Plugin manifest rejected: %1").arg(failed.map(entry => entry.id + ": " + entry.error).join("; ")) });
        return list;
    }

    function openSearchPath(path, serial) {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        const nextTab = root.tabForAnchor(id);
        root.showTab(nextTab);
        if (nextTab === "installed" && !installedTabLoader.item)
            return "loading";
        if (nextTab === "browse" && !browseTabLoader.item)
            return "loading";
        if (nextTab === "repos" && !reposTabLoader.item)
            return "loading";
        return "ready";
    }

    function refreshLocalState() {
        PluginManagerService.loadRepos();
        PluginManagerService.loadInstalledMetadata();
        PluginManagerService.loadCatalog(false);
    }

    Component.onCompleted: {
        root.syncTabFromSearch();
        root._initialRefreshDone = true;
        root.refreshLocalState();
    }

    onPresentationActiveChanged: {
        if (presentationActive) {
            if (root._initialRefreshDone)
                root._initialRefreshDone = false;
            else
                root.refreshLocalState();
        }
    }

    Item {
        width: parent.width
        implicitHeight: pageColumn.implicitHeight

        Connections {
            target: SettingsSearch
            function onSearchTargetChanged() {
                root.syncTabFromSearch();
            }
        }

        ColumnLayout {
            id: pageColumn

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: root.cappedWidth
            spacing: M3Tokens.spacing.medium

            M3.ButtonGroup {
                id: pluginsTabBar

                Layout.topMargin: M3Tokens.padding.extraSmall
                Layout.alignment: Qt.AlignLeft
                variant: "connected"
                size: "s"
                buttonVariant: "tonal"
                selectionMode: "single"
                selectionRequired: true
                model: root.tabOptions
                selectedIndex: root.activeTabIndex
                onItemClicked: idx => root.showTab(String(root.tabOptions[idx].value))
            }

            // Status & feedback banners (zero instances when healthy)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.extraSmall
                visible: root.statusBanners.length > 0

                Repeater {
                    model: root.statusBanners
                    delegate: InlineStatusBanner {
                        required property var modelData
                        Layout.fillWidth: true
                        tone: modelData.tone
                        message: modelData.message
                    }
                }
            }

            Loader {
                id: installedTabLoader
                Layout.fillWidth: true
                active: root.activeTab === "installed"
                visible: active
                asynchronous: true
                onLoaded: SettingsSearch.retrySearch()
                sourceComponent: PluginsInstalledSection {
                    width: installedTabLoader.width
                    parentModal: root.parentModal
                    formatOriginSubtext: root.formatOriginSubtext
                    settingsRouteForPlugin: root.settingsRouteForPlugin
                    shortCommit: root.shortCommit
                    builtinPlugins: root.builtinPlugins
                    thirdPartyPlugins: root.thirdPartyPlugins
                }
            }

            Loader {
                id: browseTabLoader
                Layout.fillWidth: true
                active: root.activeTab === "browse"
                visible: active
                asynchronous: true
                onLoaded: SettingsSearch.retrySearch()
                sourceComponent: PluginsBrowseSection {
                    width: browseTabLoader.width
                    localizedText: root.localizedText
                    filteredCatalog: root.filteredCatalog
                    availableCategories: root.availableCategories
                    enabledRepos: root.enabledRepos
                    catalogFilter: root.catalogFilter
                    enableOnInstall: root.enableOnInstall
                    onCatalogQueryEdited: value => root.catalogQuery = value
                    onCatalogFilterEdited: value => root.catalogFilter = value
                    onEnableOnInstallEdited: value => root.enableOnInstall = value
                    onManageReposRequested: root.showTab("repos")
                }
            }

            Loader {
                id: reposTabLoader
                Layout.fillWidth: true
                active: root.activeTab === "repos"
                visible: active
                asynchronous: true
                onLoaded: SettingsSearch.retrySearch()
                sourceComponent: PluginsReposSection {
                    width: reposTabLoader.width
                    formatTimestamp: root.formatTimestamp
                }
            }
        }
    }
}
