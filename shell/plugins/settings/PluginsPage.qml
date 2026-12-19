pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// Plugins control plane: three-tab management surface following Noctalia / DMS
// patterns adapted to Nyxuri's M3 Nexus scaffold and single-truth ledger:
// - Installed: built-in toggles/resets + third-party toggles, origin metadata,
//   batch/single update checks, settings jump, open dir, and safe uninstall.
// - Browse: offline-first catalog browser over user-enabled repositories with
//   search/filter chips + collapsible manual Git URL / subpath / ref install.
// - Repositories: full user control over plugin repos (official community repo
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

    // Installed state
    property string confirmingUninstallId: ""
    property string confirmingResetId: ""

    // Manual install state
    property bool installExpanded: false
    property string installSourceUrl: ""
    property string installSubpath: ""
    property string installRef: ""
    property bool enableOnInstall: true

    // Browse state
    property string catalogQuery: ""
    property string catalogFilter: "all"

    // Repository management state
    property bool addRepoExpanded: false
    property string editingRepoSlug: ""
    property string confirmingRemoveRepoSlug: ""
    property string repoFormSlug: ""
    property string repoFormUrl: ""
    property string repoFormName: ""
    property string repoFormRef: ""
    property bool repoFormEnabled: true

    readonly property var builtinPlugins: PluginRegistry.toggles.filter(p => !p.isThirdParty)
    readonly property var thirdPartyPlugins: PluginRegistry.toggles.filter(p => p.isThirdParty)
    readonly property var enabledRepos: (PluginManagerService.repos || []).filter(r => r.enabled === true)

    readonly property var availableCategories: {
        const seen = {};
        const list = PluginManagerService.catalogEntries || [];
        for (let i = 0; i < list.length; i++) {
            const cat = String(list[i].category || "").trim();
            if (cat)
                seen[cat] = true;
            const tags = list[i].tags || [];
            for (let j = 0; j < tags.length; j++) {
                const t = String(tags[j] || "").trim();
                if (t)
                    seen[t] = true;
            }
        }
        return Object.keys(seen).sort();
    }

    readonly property var filteredCatalog: {
        const all = PluginManagerService.catalogEntries || [];
        const q = root.catalogQuery.trim().toLowerCase();
        const f = root.catalogFilter;
        const out = [];
        for (let i = 0; i < all.length; i++) {
            const e = all[i];
            if (f === "official" && e.official !== true)
                continue;
            if (f === "installed" && e.installed !== true)
                continue;
            if (f === "available" && e.installed === true)
                continue;
            if (f !== "all" && f !== "official" && f !== "installed" && f !== "available") {
                const cat = String(e.category || "").trim();
                const tags = e.tags || [];
                if (cat !== f && tags.indexOf(f) === -1)
                    continue;
            }
            if (q.length > 0) {
                const desc = root.localizedText(e.description);
                const hay = (String(e.id || "") + " " + String(e.name || "") + " " + desc + " " + String(e.author || "") + " " + String(e.repo_slug || "")).toLowerCase();
                if (hay.indexOf(q) === -1)
                    continue;
            }
            out.push(e);
        }
        return out;
    }

    function localizedText(value) {
        if (!value)
            return "";
        if (typeof value === "string")
            return value;
        if (typeof value === "object") {
            const lang = String(I18n.language || "en").toLowerCase();
            if (lang.indexOf("zh") === 0 && value.zh)
                return String(value.zh);
            if (value.en)
                return String(value.en);
            for (const k in value) {
                if (typeof value[k] === "string" && value[k].length > 0)
                    return value[k];
            }
        }
        return "";
    }

    function settingsRouteForPlugin(unitId) {
        const routes = PluginRegistry.settingsRoutes || [];
        for (let i = 0; i < routes.length; i++) {
            if (routes[i].pluginId === unitId)
                return routes[i].id;
        }
        return "";
    }

    function shortCommit(sha) {
        const s = String(sha || "").trim();
        return s.length > 7 ? s.slice(0, 7) : s;
    }

    function formatTimestamp(iso) {
        const raw = String(iso || "").trim();
        if (!raw)
            return "";
        const dt = new Date(raw);
        if (isNaN(dt.getTime()))
            return raw;
        const pad = n => n < 10 ? "0" + n : String(n);
        return dt.getFullYear() + "-" + pad(dt.getMonth() + 1) + "-" + pad(dt.getDate()) + " " + pad(dt.getHours()) + ":" + pad(dt.getMinutes());
    }

    function formatOriginSubtext(modelData, isPending, isTripped, isEnabled) {
        if (isPending)
            return I18n.tr("Applying…");
        if (isTripped)
            return I18n.tr("Failed (circuit breaker tripped — toggle to retry)");
        const parts = [isEnabled ? I18n.tr("Enabled") : I18n.tr("Disabled")];
        const src = (PluginManagerService.installedSources || {})[modelData.unitId];
        if (src) {
            if (src.repo_slug)
                parts.push(src.repo_slug);
            else if (src.local_only)
                parts.push(I18n.tr("Local"));
            else if (src.is_git)
                parts.push("git");
            if (src.subpath)
                parts.push("#" + src.subpath);
            if (src.commit)
                parts.push(root.shortCommit(src.commit));
        }
        return parts.join(" · ");
    }

    function resetRepoForm() {
        root.repoFormSlug = "";
        root.repoFormUrl = "";
        root.repoFormName = "";
        root.repoFormRef = "";
        root.repoFormEnabled = true;
        repoSlugField.clear();
        repoUrlField.clear();
        repoNameField.clear();
        repoRefField.clear();
    }

    function openEditRepo(repo) {
        root.addRepoExpanded = false;
        root.editingRepoSlug = repo.slug;
        root.repoFormSlug = repo.slug;
        root.repoFormUrl = repo.url || "";
        root.repoFormName = repo.name || "";
        root.repoFormRef = repo.ref || "";
        root.repoFormEnabled = repo.enabled === true;
        repoSlugField.field.text = root.repoFormSlug;
        repoUrlField.field.text = root.repoFormUrl;
        repoNameField.field.text = root.repoFormName;
        repoRefField.field.text = root.repoFormRef;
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
        spacing: NexusStyle.padding.extraSmall / 2

        // ── Sub-tab Switcher (M3 segmented pill) ──────────────────────────────
        Rectangle {
            Layout.topMargin: NexusStyle.padding.small
            Layout.bottomMargin: NexusStyle.padding.small
            implicitWidth: pluginsTabBar.implicitWidth + NexusStyle.padding.extraSmall * 2
            implicitHeight: pluginsTabBar.implicitHeight + NexusStyle.padding.extraSmall * 2
            radius: NexusStyle.rounding.full
            color: Appearance.m3colors.m3surfaceContainer

            StyledButtonGroup {
                id: pluginsTabBar

                anchors.centerIn: parent
                buttonHeight: 36
                horizontalPadding: 18
                currentValue: root.activeTab
                inactiveContainerColor: "transparent"
                inactiveContentColor: Appearance.m3colors.m3onSurfaceVariant
                model: [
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
                onValueSelected: value => {
                    root.activeTab = value;
                    if (value === "browse")
                        PluginManagerService.loadCatalog(false);
                    else if (value === "repos")
                        PluginManagerService.loadRepos();
                }
            }
        }

        // ── TAB 1: Installed Plugins ──────────────────────────────────────────
        ColumnLayout {
            id: installedTab

            visible: root.activeTab === "installed"
            Layout.fillWidth: true
            spacing: NexusStyle.padding.extraSmall / 2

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

                delegate: ColumnLayout {
                    id: builtinItem

                    required property var modelData
                    required property int index

                    Layout.fillWidth: true
                    spacing: 0

                    readonly property bool isPending: UnitControlService.pendingUnitId === builtinItem.modelData.unitId || (PluginManagerService.busy && PluginManagerService.targetPluginId === builtinItem.modelData.unitId)
                    readonly property bool isEnabled: StateProjection.isEnabledUnit(builtinItem.modelData.unitId)
                    readonly property bool isTripped: !!ShellStartupService.trippedUnits[builtinItem.modelData.unitId]
                    readonly property bool isResetConfirm: root.confirmingResetId === builtinItem.modelData.unitId
                    readonly property bool isCompositor: builtinItem.modelData.category === "compositor"
                    readonly property bool isActiveCompositor: isCompositor && builtinItem.modelData.id === CompositorDriver.sessionCompositor

                    PreferenceToggle {
                        first: false
                        last: false
                        text: I18n.tr(builtinItem.modelData.label)
                        subtext: builtinItem.isPending
                            ? I18n.tr("Applying…")
                            : builtinItem.isTripped
                                ? I18n.tr("Failed (circuit breaker tripped — toggle to retry)")
                                : builtinItem.isCompositor
                                    ? (builtinItem.isActiveCompositor
                                        ? (builtinItem.isEnabled ? I18n.tr("Active compositor driver") : I18n.tr("Disabled (active session compositor)"))
                                        : I18n.tr("Standby compositor driver (inactive in this session)"))
                                    : (builtinItem.isEnabled ? I18n.tr("Enabled") : I18n.tr("Disabled"))
                        checked: builtinItem.isEnabled
                        enabled: !builtinItem.isPending && UnitControlService.canToggle(builtinItem.modelData.unitId)
                        onToggled: UnitControlService.setUnit(builtinItem.modelData.unitId, checked)
                    }

                    PreferenceAction {
                        last: builtinItem.index === root.builtinPlugins.length - 1
                        icon: "restart_alt"
                        text: builtinItem.isResetConfirm ? I18n.tr("Confirm reset to default configuration?") : I18n.tr("Reset to default configuration")
                        subtext: builtinItem.isResetConfirm ? I18n.tr("Click again to clear custom options and revert to upstream defaults") : I18n.tr("Built-in system plugin · Cannot be uninstalled")
                        trailingIcon: builtinItem.isResetConfirm ? "check" : "chevron_right"
                        enabled: !builtinItem.isPending
                        onClicked: {
                            if (builtinItem.isResetConfirm) {
                                root.confirmingResetId = "";
                                PluginManagerService.resetPlugin(builtinItem.modelData.unitId, builtinItem.modelData.id);
                            } else {
                                root.confirmingResetId = builtinItem.modelData.unitId;
                            }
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
                        text: PluginManagerService.updateCount > 0
                            ? I18n.tr("%1 update(s) available", "PluginsPage").arg(PluginManagerService.updateCount)
                            : I18n.tr("%1 third-party plugin(s) installed", "PluginsPage").arg(root.thirdPartyPlugins.length)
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
                        text: PluginManagerService.busy && PluginManagerService.activeOp === "update-all"
                            ? I18n.tr("Updating…")
                            : I18n.tr("Update all (%1)").arg(PluginManagerService.updateCount)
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

                delegate: ColumnLayout {
                    id: thirdPartyItem

                    required property var modelData
                    required property int index

                    Layout.fillWidth: true
                    spacing: 0

                    readonly property bool isPending: UnitControlService.pendingUnitId === thirdPartyItem.modelData.unitId || (PluginManagerService.busy && (PluginManagerService.targetPluginId === thirdPartyItem.modelData.unitId || PluginManagerService.activeOp === "update-all"))
                    readonly property bool isEnabled: StateProjection.isEnabledUnit(thirdPartyItem.modelData.unitId)
                    readonly property bool isTripped: !!ShellStartupService.trippedUnits[thirdPartyItem.modelData.unitId]
                    readonly property bool isUninstallConfirm: root.confirmingUninstallId === thirdPartyItem.modelData.unitId
                    readonly property var updInfo: (PluginManagerService.updateStatus || {})[thirdPartyItem.modelData.unitId] || null
                    readonly property bool hasUpdate: updInfo !== null && updInfo.has_update === true
                    readonly property string settingsRouteId: root.settingsRouteForPlugin(thirdPartyItem.modelData.unitId)
                    readonly property var originInfo: (PluginManagerService.installedSources || {})[thirdPartyItem.modelData.unitId] || null

                    PreferenceToggle {
                        first: false
                        last: false
                        text: I18n.tr(thirdPartyItem.modelData.label)
                        subtext: root.formatOriginSubtext(thirdPartyItem.modelData, thirdPartyItem.isPending, thirdPartyItem.isTripped, thirdPartyItem.isEnabled)
                        checked: thirdPartyItem.isEnabled
                        enabled: !thirdPartyItem.isPending && UnitControlService.canToggle(thirdPartyItem.modelData.unitId)
                        onToggled: UnitControlService.setUnit(thirdPartyItem.modelData.unitId, checked)
                    }

                    PreferenceAction {
                        visible: thirdPartyItem.settingsRouteId.length > 0 && thirdPartyItem.isEnabled
                        icon: "settings"
                        text: I18n.tr("Plugin settings")
                        subtext: I18n.tr("Open settings page registered by this plugin")
                        trailingIcon: "chevron_right"
                        onClicked: {
                            if (root.parentModal && typeof root.parentModal.openPage === "function")
                                root.parentModal.openPage(thirdPartyItem.settingsRouteId);
                        }
                    }

                    PreferenceAction {
                        icon: thirdPartyItem.hasUpdate ? "system_update_alt" : "sync"
                        text: thirdPartyItem.hasUpdate
                            ? I18n.tr("Update available (%1)").arg(root.shortCommit(thirdPartyItem.updInfo.new_commit))
                            : I18n.tr("Check for updates")
                        subtext: thirdPartyItem.originInfo && thirdPartyItem.originInfo.url
                            ? thirdPartyItem.originInfo.url
                            : I18n.tr("Pull fast-forward updates from origin Git repository")
                        trailingIcon: thirdPartyItem.hasUpdate ? "download" : "chevron_right"
                        enabled: !thirdPartyItem.isPending
                        onClicked: PluginManagerService.updatePlugin(thirdPartyItem.modelData.unitId)
                    }

                    PreferenceAction {
                        icon: "folder_open"
                        text: I18n.tr("Open source directory")
                        subtext: thirdPartyItem.modelData.dir
                        trailingIcon: "open_in_new"
                        onClicked: PluginManagerService.openPluginDir(thirdPartyItem.modelData.dir)
                    }

                    PreferenceAction {
                        last: thirdPartyItem.index === root.thirdPartyPlugins.length - 1
                        icon: "delete"
                        text: thirdPartyItem.isUninstallConfirm ? I18n.tr("Confirm permanent uninstallation?") : I18n.tr("Uninstall plugin")
                        subtext: thirdPartyItem.isUninstallConfirm ? I18n.tr("Click again to remove plugin files from disk and erase from ledger") : I18n.tr("Safely disable and remove this third-party plugin")
                        trailingIcon: thirdPartyItem.isUninstallConfirm ? "warning" : "chevron_right"
                        enabled: !thirdPartyItem.isPending
                        onClicked: {
                            if (thirdPartyItem.isUninstallConfirm) {
                                root.confirmingUninstallId = "";
                                PluginManagerService.removePlugin(thirdPartyItem.modelData.unitId);
                            } else {
                                root.confirmingUninstallId = thirdPartyItem.modelData.unitId;
                            }
                        }
                    }
                }
            }
        }

        // ── TAB 2: Browse Repositories & Manual Install ───────────────────────
        ColumnLayout {
            id: browseTab

            visible: root.activeTab === "browse"
            Layout.fillWidth: true
            spacing: NexusStyle.padding.extraSmall / 2

            PreferenceHeader {
                first: true
                text: I18n.tr("Browse repositories", "PluginsPage")
            }

            // Search + refresh toolbar (offline-first: never auto-fetches)
            ConnectedRect {
                id: browseSearchCard

                first: true
                last: false
                Layout.fillWidth: true
                implicitHeight: browseSearchLayout.implicitHeight + NexusStyle.padding.medium * 2

                ColumnLayout {
                    id: browseSearchLayout

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: NexusStyle.padding.largeIncreased
                    anchors.rightMargin: NexusStyle.padding.largeIncreased
                    spacing: NexusStyle.padding.small

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: NexusStyle.padding.small

                        PreferenceInput {
                            id: catalogSearchField

                            Layout.fillWidth: true
                            first: true
                            last: true
                            label: I18n.tr("Search")
                            placeholderText: I18n.tr("Filter by name, id, author, or tag…")
                            onEditingFinished: value => root.catalogQuery = value
                        }

                        ActionButton {
                            iconName: "refresh"
                            text: PluginManagerService.busy && PluginManagerService.activeOp === "repo-refresh"
                                ? I18n.tr("Syncing…")
                                : I18n.tr("Refresh")
                            enabled: !PluginManagerService.busy && root.enabledRepos.length > 0
                            onClicked: PluginManagerService.refreshRepos("", true)
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: NexusStyle.padding.extraSmall

                        Repeater {
                            model: ["all", "official", "available", "installed"].concat(root.availableCategories)

                            delegate: ActionButton {
                                required property string modelData
                                filled: root.catalogFilter === modelData
                                text: {
                                    if (modelData === "all")
                                        return I18n.tr("All");
                                    if (modelData === "official")
                                        return I18n.tr("Official");
                                    if (modelData === "available")
                                        return I18n.tr("Not installed");
                                    if (modelData === "installed")
                                        return I18n.tr("Installed");
                                    return modelData;
                                }
                                onClicked: root.catalogFilter = modelData
                            }
                        }
                    }
                }

                SettingsSearchAnchor {
                    id: browseAnchor
                    target: browseSearchCard
                    anchorId: "plugins.section.browse"
                }
            }

            PreferenceToggle {
                first: false
                last: false
                text: I18n.tr("Enable on install")
                subtext: I18n.tr("Immediately activate newly installed plugins")
                checked: root.enableOnInstall
                onToggled: root.enableOnInstall = checked
            }

            // Empty / no enabled repos state
            ConnectedRect {
                visible: root.filteredCatalog.length === 0
                first: false
                last: true
                Layout.fillWidth: true
                implicitHeight: emptyCatalogCol.implicitHeight + NexusStyle.padding.large * 2

                ColumnLayout {
                    id: emptyCatalogCol

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: NexusStyle.padding.largeIncreased
                    anchors.rightMargin: NexusStyle.padding.largeIncreased
                    spacing: NexusStyle.padding.small

                    StyledText {
                        Layout.fillWidth: true
                        text: root.enabledRepos.length === 0
                            ? I18n.tr("No plugin repositories are enabled. Repositories are optional and never loaded automatically.")
                            : I18n.tr("No plugins found in cached repositories. Click Refresh to sync enabled repositories.")
                        color: Appearance.m3colors.m3onSurfaceVariant
                        font.pixelSize: NexusStyle.font.bodySmall
                        wrapMode: Text.Wrap
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: NexusStyle.padding.small

                        ActionButton {
                            iconName: "source"
                            text: I18n.tr("Manage repositories")
                            onClicked: root.activeTab = "repos"
                        }

                        ActionButton {
                            filled: true
                            visible: PluginManagerService.officialRepoAvailable
                            iconName: "add"
                            text: I18n.tr("Add official community repo")
                            enabled: !PluginManagerService.busy
                            onClicked: PluginManagerService.addRepo("official", "", "", "", false)
                        }
                    }
                }
            }

            Repeater {
                model: root.filteredCatalog

                delegate: ConnectedRect {
                    id: catalogCard

                    required property var modelData
                    required property int index

                    Layout.fillWidth: true
                    first: false
                    last: catalogCard.index === root.filteredCatalog.length - 1
                    implicitHeight: catalogCol.implicitHeight + NexusStyle.padding.medium * 2

                    readonly property bool isIncompatible: modelData.compatible === false
                    readonly property bool isInstalled: modelData.installed === true
                    readonly property string installKey: modelData.subpath ? (modelData.url + "#" + modelData.subpath) : modelData.url
                    readonly property bool isInstalling: PluginManagerService.busy && PluginManagerService.activeOp === "install" && (PluginManagerService.targetPluginId === catalogCard.installKey || PluginManagerService.targetPluginId === modelData.id)

                    ColumnLayout {
                        id: catalogCol

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: NexusStyle.padding.largeIncreased
                        anchors.rightMargin: NexusStyle.padding.largeIncreased
                        spacing: NexusStyle.padding.extraSmall

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: NexusStyle.padding.small

                            StyledText {
                                Layout.fillWidth: true
                                text: modelData.name || modelData.id
                                color: Appearance.m3colors.m3onSurface
                                font.pixelSize: NexusStyle.font.titleSmall
                                elide: Text.ElideRight
                            }

                            ActionButton {
                                visible: catalogCard.isInstalled
                                iconName: "check_circle"
                                text: I18n.tr("Installed")
                                enabled: false
                            }

                            ActionButton {
                                visible: !catalogCard.isInstalled && !catalogCard.isIncompatible
                                filled: true
                                iconName: "download"
                                text: catalogCard.isInstalling ? I18n.tr("Installing…") : I18n.tr("Install")
                                enabled: !PluginManagerService.busy
                                onClicked: PluginManagerService.installPlugin(
                                    modelData.url,
                                    root.enableOnInstall,
                                    modelData.subpath || "",
                                    modelData.ref || ""
                                )
                            }
                        }

                        StyledText {
                            Layout.fillWidth: true
                            visible: root.localizedText(modelData.description).length > 0
                            text: root.localizedText(modelData.description)
                            color: Appearance.m3colors.m3onSurfaceVariant
                            font.pixelSize: NexusStyle.font.bodySmall
                            wrapMode: Text.Wrap
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: {
                                const meta = [modelData.id];
                                if (modelData.version)
                                    meta.push("v" + modelData.version);
                                if (modelData.official)
                                    meta.push(I18n.tr("Official"));
                                if (modelData.external)
                                    meta.push(I18n.tr("External"));
                                meta.push(modelData.repo_slug);
                                if (modelData.author)
                                    meta.push(modelData.author);
                                if (modelData.subpath)
                                    meta.push("#" + modelData.subpath);
                                return meta.join(" · ");
                            }
                            color: Appearance.m3colors.m3outline
                            font.pixelSize: NexusStyle.font.labelSmall
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            visible: catalogCard.isIncompatible
                            text: I18n.tr("Incompatible: %1").arg(modelData.error || "")
                            color: Appearance.m3colors.m3error
                            font.pixelSize: NexusStyle.font.labelSmall
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }

            // Manual install section (preserved anchor + context)
            PreferenceHeader {
                Layout.topMargin: NexusStyle.spacing.medium
                text: I18n.tr("Manual install", "PluginsPage")
            }

            PreferenceAction {
                id: installHeaderAction

                first: true
                last: !root.installExpanded
                icon: "add"
                text: I18n.tr("Install plugin from Git URL", "PluginsPage")
                subtext: root.installExpanded ? I18n.tr("Enter repository Git URL or local directory below") : I18n.tr("Clone and register a community plugin")
                trailingIcon: root.installExpanded ? "expand_less" : "expand_more"
                onClicked: root.installExpanded = !root.installExpanded

                SettingsSearchAnchor {
                    id: installAnchor
                    target: installHeaderAction
                    anchorId: "plugins.section.install"
                }
            }

            ConnectedRect {
                id: installFormCard

                visible: root.installExpanded
                Layout.fillWidth: true
                first: false
                last: true
                implicitHeight: installLayout.implicitHeight + NexusStyle.padding.medium * 2

                ColumnLayout {
                    id: installLayout

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: NexusStyle.padding.largeIncreased
                    anchors.rightMargin: NexusStyle.padding.largeIncreased
                    spacing: NexusStyle.padding.small

                    PreferenceInput {
                        id: urlInputField

                        first: true
                        last: false
                        label: I18n.tr("Source")
                        placeholderText: "https://github.com/…#subpath or local path"
                        onEditingFinished: value => root.installSourceUrl = value
                    }

                    PreferenceInput {
                        id: subpathInputField

                        first: false
                        last: false
                        label: I18n.tr("Subpath (optional)")
                        placeholderText: "e.g. desktopwidgets"
                        onEditingFinished: value => root.installSubpath = value
                    }

                    PreferenceInput {
                        id: refInputField

                        first: false
                        last: false
                        label: I18n.tr("Branch / ref (optional)")
                        placeholderText: "e.g. main"
                        onEditingFinished: value => root.installRef = value
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: NexusStyle.padding.small

                        Item {
                            Layout.fillWidth: true
                        }

                        ActionButton {
                            text: I18n.tr("Cancel")
                            onClicked: {
                                root.installExpanded = false;
                                urlInputField.clear();
                                subpathInputField.clear();
                                refInputField.clear();
                                root.installSourceUrl = "";
                                root.installSubpath = "";
                                root.installRef = "";
                            }
                        }

                        ActionButton {
                            filled: true
                            iconName: "download"
                            text: PluginManagerService.busy && PluginManagerService.activeOp === "install" ? I18n.tr("Installing…") : I18n.tr("Install")
                            enabled: !PluginManagerService.busy && (urlInputField.field.text.trim().length > 0 || root.installSourceUrl.trim().length > 0)
                            onClicked: {
                                const src = (urlInputField.field.text || root.installSourceUrl).trim();
                                const sub = (subpathInputField.field.text || root.installSubpath).trim();
                                const ref = (refInputField.field.text || root.installRef).trim();
                                if (src.length > 0) {
                                    PluginManagerService.installPlugin(src, root.enableOnInstall, sub, ref);
                                    urlInputField.clear();
                                    subpathInputField.clear();
                                    refInputField.clear();
                                    root.installSourceUrl = "";
                                    root.installSubpath = "";
                                    root.installRef = "";
                                    root.installExpanded = false;
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── TAB 3: Repositories Management ────────────────────────────────────
        ColumnLayout {
            id: reposTab

            visible: root.activeTab === "repos"
            Layout.fillWidth: true
            spacing: NexusStyle.padding.extraSmall / 2

            PreferenceHeader {
                first: true
                text: I18n.tr("Plugin repositories", "PluginsPage")
            }

            ConnectedRect {
                id: reposIntroCard

                first: true
                last: false
                Layout.fillWidth: true
                implicitHeight: reposIntroRow.implicitHeight + NexusStyle.padding.medium * 2

                RowLayout {
                    id: reposIntroRow

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: NexusStyle.padding.largeIncreased
                    anchors.rightMargin: NexusStyle.padding.largeIncreased
                    spacing: NexusStyle.padding.small

                    MaterialSymbol {
                        text: "source"
                        iconSize: NexusStyle.icon.medium
                        color: Appearance.m3colors.m3primary
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Subscribe to Git collection repos or local plugin directories. Every repository — including the optional official community preset — can be disabled, edited, or removed.", "PluginsPage")
                        color: Appearance.m3colors.m3onSurfaceVariant
                        font.pixelSize: NexusStyle.font.bodySmall
                        wrapMode: Text.Wrap
                    }
                }

                SettingsSearchAnchor {
                    id: reposAnchor
                    target: reposIntroCard
                    anchorId: "plugins.section.repos"
                }
            }

            // Repository form toggle (Add custom)
            PreferenceAction {
                first: false
                last: !root.addRepoExpanded && root.editingRepoSlug === "" && (PluginManagerService.repos || []).length === 0
                icon: "add"
                text: root.editingRepoSlug !== ""
                    ? I18n.tr("Editing repository: %1").arg(root.editingRepoSlug)
                    : I18n.tr("Add custom repository")
                subtext: I18n.tr("Add a Git URL or read-only local directory of plugins")
                trailingIcon: (root.addRepoExpanded || root.editingRepoSlug !== "") ? "expand_less" : "expand_more"
                onClicked: {
                    if (root.editingRepoSlug !== "") {
                        root.editingRepoSlug = "";
                        root.resetRepoForm();
                    } else {
                        root.addRepoExpanded = !root.addRepoExpanded;
                    }
                }
            }

            // Add / Edit repository form
            ConnectedRect {
                visible: root.addRepoExpanded || root.editingRepoSlug !== ""
                Layout.fillWidth: true
                first: false
                last: (PluginManagerService.repos || []).length === 0
                implicitHeight: repoFormLayout.implicitHeight + NexusStyle.padding.medium * 2

                ColumnLayout {
                    id: repoFormLayout

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: NexusStyle.padding.largeIncreased
                    anchors.rightMargin: NexusStyle.padding.largeIncreased
                    spacing: NexusStyle.padding.small

                    PreferenceInput {
                        id: repoSlugField

                        first: true
                        last: false
                        enabled: root.editingRepoSlug === ""
                        label: I18n.tr("Slug")
                        placeholderText: "e.g. my-plugins (lowercase, digits, hyphens)"
                        onEditingFinished: value => root.repoFormSlug = value
                    }

                    PreferenceInput {
                        id: repoUrlField

                        first: false
                        last: false
                        label: I18n.tr("URL or path")
                        placeholderText: "https://github.com/user/repo or /path/to/plugins"
                        onEditingFinished: value => root.repoFormUrl = value
                    }

                    PreferenceInput {
                        id: repoNameField

                        first: false
                        last: false
                        label: I18n.tr("Display name (optional)")
                        placeholderText: "My Plugins"
                        onEditingFinished: value => root.repoFormName = value
                    }

                    PreferenceInput {
                        id: repoRefField

                        first: false
                        last: false
                        label: I18n.tr("Branch / ref (optional)")
                        placeholderText: "e.g. main"
                        onEditingFinished: value => root.repoFormRef = value
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: NexusStyle.padding.small

                        Item {
                            Layout.fillWidth: true
                        }

                        ActionButton {
                            text: I18n.tr("Cancel")
                            onClicked: {
                                root.addRepoExpanded = false;
                                root.editingRepoSlug = "";
                                root.resetRepoForm();
                            }
                        }

                        ActionButton {
                            filled: true
                            iconName: root.editingRepoSlug !== "" ? "save" : "add"
                            text: root.editingRepoSlug !== "" ? I18n.tr("Save") : I18n.tr("Add")
                            enabled: !PluginManagerService.busy
                                && (root.editingRepoSlug !== "" || (repoSlugField.field.text.trim().length > 0 || root.repoFormSlug.trim().length > 0))
                                && (repoUrlField.field.text.trim().length > 0 || root.repoFormUrl.trim().length > 0)
                            onClicked: {
                                const slug = (root.editingRepoSlug || repoSlugField.field.text || root.repoFormSlug).trim();
                                const url = (repoUrlField.field.text || root.repoFormUrl).trim();
                                const name = (repoNameField.field.text || root.repoFormName).trim();
                                const ref = (repoRefField.field.text || root.repoFormRef).trim();
                                if (root.editingRepoSlug !== "")
                                    PluginManagerService.editRepo(slug, name, url, ref);
                                else
                                    PluginManagerService.addRepo(slug, url, name, ref, true);
                                root.addRepoExpanded = false;
                                root.editingRepoSlug = "";
                                root.resetRepoForm();
                            }
                        }
                    }
                }
            }

            // Restore official preset option (shown only if user removed it)
            PreferenceAction {
                visible: PluginManagerService.officialRepoAvailable
                first: false
                last: (PluginManagerService.repos || []).length === 0
                icon: "restore"
                text: I18n.tr("Restore official community repository option")
                subtext: "https://github.com/ech678/nyxuri-plugins"
                trailingIcon: "add"
                enabled: !PluginManagerService.busy
                onClicked: PluginManagerService.addRepo("official", "", "", "", false)
            }

            // Repository rows
            Repeater {
                model: PluginManagerService.repos || []

                delegate: ColumnLayout {
                    id: repoItem

                    required property var modelData
                    required property int index

                    Layout.fillWidth: true
                    spacing: 0

                    readonly property bool isPending: PluginManagerService.busy && PluginManagerService.targetPluginId === repoItem.modelData.slug
                    readonly property bool isConfirmRemove: root.confirmingRemoveRepoSlug === repoItem.modelData.slug

                    PreferenceToggle {
                        first: false
                        last: false
                        text: (repoItem.modelData.name || repoItem.modelData.slug) + (repoItem.modelData.official ? " · " + I18n.tr("Official") : "")
                        subtext: {
                            const parts = [repoItem.modelData.slug, repoItem.modelData.kind];
                            if (repoItem.modelData.ref)
                                parts.push(repoItem.modelData.ref);
                            parts.push(repoItem.modelData.url);
                            if (repoItem.modelData.cached)
                                parts.push(I18n.tr("%1 plugin(s)").arg(repoItem.modelData.plugin_count || 0));
                            else if (repoItem.modelData.kind === "git")
                                parts.push(I18n.tr("Not cached"));
                            return parts.join(" · ");
                        }
                        checked: repoItem.modelData.enabled === true
                        enabled: !repoItem.isPending
                        onToggled: PluginManagerService.setRepoEnabled(repoItem.modelData.slug, checked)
                    }

                    PreferenceAction {
                        icon: "sync"
                        text: I18n.tr("Refresh repository")
                        subtext: repoItem.modelData.last_pulled
                            ? I18n.tr("Last synced: %1").arg(root.formatTimestamp(repoItem.modelData.last_pulled))
                            : (repoItem.modelData.kind === "path" ? I18n.tr("Local read-only directory") : I18n.tr("Fetch plugin index from remote repository"))
                        trailingIcon: "chevron_right"
                        enabled: !repoItem.isPending
                        onClicked: PluginManagerService.refreshRepos(repoItem.modelData.slug, true)
                    }

                    PreferenceAction {
                        icon: "edit"
                        text: I18n.tr("Edit repository")
                        subtext: I18n.tr("Change display name, URL, or branch")
                        trailingIcon: "chevron_right"
                        enabled: !repoItem.isPending
                        onClicked: root.openEditRepo(repoItem.modelData)
                    }

                    PreferenceAction {
                        last: repoItem.index === (PluginManagerService.repos || []).length - 1
                        icon: "delete"
                        text: repoItem.isConfirmRemove ? I18n.tr("Confirm remove repository?") : I18n.tr("Remove repository")
                        subtext: repoItem.isConfirmRemove
                            ? I18n.tr("Click again to remove subscription and mirror cache (installed plugins remain untouched)")
                            : I18n.tr("Drop subscription and cached clone; keep installed plugins")
                        trailingIcon: repoItem.isConfirmRemove ? "warning" : "chevron_right"
                        enabled: !repoItem.isPending
                        onClicked: {
                            if (repoItem.isConfirmRemove) {
                                root.confirmingRemoveRepoSlug = "";
                                PluginManagerService.removeRepo(repoItem.modelData.slug);
                            } else {
                                root.confirmingRemoveRepoSlug = repoItem.modelData.slug;
                            }
                        }
                    }
                }
            }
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
