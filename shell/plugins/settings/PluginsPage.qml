pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "PluginsPageMath.js" as PluginsPageMath
import qs.ui.m3 as M3
import qs.ui.preferences

// Plugins control plane: three-tab management surface following Noctalia / DMS
// patterns adapted to Nyxuri's M3 Nexus scaffold and single-truth ledger:
// - Installed: built-in toggles/resets + third-party toggles, origin metadata,
//   batch/single update checks, settings jump, open dir, and safe uninstall.
// - Browse: offline-first catalog browser over user-enabled repositories with
//   search/filter chips + collapsible manual Git URL / subpath / ref install.
// - Repositories: full user control over plugin repos (optional community preset
//   is an optional preset — default disabled, never auto-fetched, disableable,
//   editable, removable, and restorable).
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("plugins")

    // Window contract surface — consumed by ControlCenterWindow.
    readonly property Item searchLeaf: root.flickable
    property var parentModal: null
    property bool presentationActive: false

    // Active tab: "installed" | "browse" | "repos"
    property string activeTab: "installed"

    property bool enableOnInstall: true

    // Browse state
    property string catalogQuery: ""
    property string catalogFilter: "all"

    readonly property var builtinPlugins: PluginRegistry.toggles.filter(p => !p.isThirdParty)
    readonly property var thirdPartyPlugins: PluginRegistry.toggles.filter(p => p.isThirdParty)
    readonly property var enabledRepos: (PluginManagerService.repos || []).filter(r => r.enabled === true)

    readonly property var availableCategories: PluginsPageMath.availableCategories(PluginManagerService.catalogEntries || [])

    readonly property var filteredCatalog: PluginsPageMath.filteredCatalog(PluginManagerService.catalogEntries || [], root.catalogQuery, root.catalogFilter, I18n.language || "en")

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

    function refreshLocalState() {
        // Strictly offline reads — never triggers remote git fetch automatically.
        PluginManagerService.loadRepos();
        PluginManagerService.loadInstalledMetadata();
        PluginManagerService.loadCatalog(false);
    }

    Component.onCompleted: root.refreshLocalState()

    onPresentationActiveChanged: {
        if (presentationActive)
            root.refreshLocalState();
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        // Sub-tab Switcher (M3E Connected ButtonGroup)
        M3.ButtonGroup {
            id: pluginsTabBar

            readonly property var tabList: [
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

            Layout.topMargin: M3Tokens.padding.extraSmall
            Layout.bottomMargin: M3Tokens.padding.small
            Layout.alignment: Qt.AlignLeft
            variant: "connected"
            size: "s"
            buttonVariant: "tonal"
            selectionMode: "single"
            selectionRequired: true
            model: tabList
            selectedIndex: root.activeTab === "browse" ? 1 : (root.activeTab === "repos" ? 2 : 0)
            onItemClicked: idx => {
                const value = pluginsTabBar.tabList[idx].value;
                root.activeTab = value;
                if (value === "browse")
                    PluginManagerService.loadCatalog(false);
                else if (value === "repos")
                    PluginManagerService.loadRepos();
            }
        }

        // ── TAB 1: Installed Plugins ──────────────────────────────────────────
        PluginsInstalledSection {
            visible: root.activeTab === "installed"
            parentModal: root.parentModal
            formatOriginSubtext: root.formatOriginSubtext
            settingsRouteForPlugin: root.settingsRouteForPlugin
            shortCommit: root.shortCommit
            builtinPlugins: root.builtinPlugins
            thirdPartyPlugins: root.thirdPartyPlugins
        }

        // ── TAB 2: Browse Repositories & Manual Install ───────────────────────
        PluginsBrowseSection {
            visible: root.activeTab === "browse"
            localizedText: root.localizedText
            filteredCatalog: root.filteredCatalog
            availableCategories: root.availableCategories
            enabledRepos: root.enabledRepos
            catalogFilter: root.catalogFilter
            enableOnInstall: root.enableOnInstall
            onCatalogQueryEdited: value => root.catalogQuery = value
            onCatalogFilterEdited: value => root.catalogFilter = value
            onEnableOnInstallEdited: value => root.enableOnInstall = value
            onManageReposRequested: root.activeTab = "repos"
        }

        // ── TAB 3: Repositories Management ────────────────────────────────────
        PluginsReposSection {
            visible: root.activeTab === "repos"
            formatTimestamp: root.formatTimestamp
        }

        // ── Status & Feedback Banners ─────────────────────────────────────────
        InlineStatusBanner {
            Layout.fillWidth: true
            Layout.topMargin: NexusStyle.spacing.small
            visible: PluginManagerService.lastError.length > 0
            tone: "error"
            message: PluginManagerService.lastError
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            Layout.topMargin: NexusStyle.spacing.small
            visible: PluginManagerService.queryError.length > 0
            tone: "warning"
            message: PluginManagerService.queryError
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            Layout.topMargin: NexusStyle.spacing.small
            visible: PluginManagerService.lastOutput.length > 0 && PluginManagerService.lastError.length === 0
            tone: "info"
            message: PluginManagerService.lastOutput
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            Layout.topMargin: NexusStyle.spacing.small
            visible: UnitControlService.lastError.length > 0
            tone: "error"
            message: UnitControlService.lastError
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            Layout.topMargin: NexusStyle.spacing.small
            visible: StateProjection.degraded
            tone: "error"
            message: I18n.tr("The unit ledger is unreadable; every unit is shown as enabled.")
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            Layout.topMargin: NexusStyle.spacing.small
            visible: ShellStartupService.trippedUnitList().length > 0
            tone: "error"
            message: I18n.tr("UI plugin circuit breaker tripped: %1").arg(ShellStartupService.trippedUnitList().map(entry => entry.unit + " (" + entry.reason + ")").join(", "))
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            Layout.topMargin: NexusStyle.spacing.small
            visible: (PluginRegistry.failedPlugins || []).length > 0
            tone: "warning"
            message: I18n.tr("Plugin manifest rejected: %1").arg((PluginRegistry.failedPlugins || []).map(entry => entry.id + ": " + entry.error).join("; "))
        }
    }
}
