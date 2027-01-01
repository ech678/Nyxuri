pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.services
import qs.services.input
import qs.services.net
import qs.services.shell
import qs.services.surfaces
import qs.services.system
import qs.services.theme
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences
import ".."
import qs.ui.containers

// Shell control plane (2 orthogonal sub-tabs: Status & Logs | Config & Diagnostics):
// - Removes misplaced Overview wallpaper toggle & dead Color picker stub
// - 2x2 compact resource sampling grid + capped 280dp scrollable session log
// - Confirmation MaterialDialog for Merge/Reset GUI overrides
// - Collapsible system directories list
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("shell")

    readonly property Item searchLeaf: root.flickable
    property var parentModal: null
    property bool presentationActive: false
    property string activeTab: "status"
    property string pendingOverrideAction: "" // "merge" | "reset"
    property string logText: ""

    readonly property var tabOptions: [
        {
            "label": I18n.tr("Status & Logs"),
            "icon": "monitor_heart",
            "value": "status"
        },
        {
            "label": I18n.tr("Config & Diagnostics"),
            "icon": "folder_open",
            "value": "diagnostics"
        }
    ]

    function showTab(tab) {
        const valid = tab === "diagnostics" ? "diagnostics" : "status";
        if (root.activeTab === valid)
            return;
        root.activeTab = valid;
        root.flickable.contentY = root.flickable.originY;
    }

    function tabForAnchor(anchorId) {
        return anchorId === "shell.section.diagnostics" ? "diagnostics" : "status";
    }

    function syncTabFromSearch() {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        if (id.indexOf("shell.section.") === 0)
            root.showTab(root.tabForAnchor(id));
    }

    function openSearchPath(path, serial) {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        const nextTab = root.tabForAnchor(id);
        root.showTab(nextTab);
        if (nextTab === "diagnostics" && !diagnosticsTabLoader.item)
            return "loading";
        if (nextTab === "status" && !statusTabLoader.item)
            return "loading";
        return "ready";
    }

    readonly property var statusBanners: {
        const list = [];
        if (CompositorDriver.configLoadFailed && CompositorDriver.configError.length > 0)
            list.push({ tone: "error", message: CompositorDriver.configError });
        if (UnitControlService.lastError.length > 0)
            list.push({ tone: "error", message: UnitControlService.lastError });
        if (StateProjection.degraded)
            list.push({ tone: "error", message: I18n.tr("The unit ledger is unreadable; every unit is shown as enabled.") });
        if (SystemMonitorService.error && SystemMonitorService.errorDetails.length > 0)
            list.push({ tone: "error", message: SystemMonitorService.errorDetails });
        const tripped = ShellStartupService.trippedUnitList();
        if (tripped.length > 0)
            list.push({ tone: "error", message: I18n.tr("UI plugin circuit breaker tripped: %1").arg(tripped.map(entry => entry.unit + " (" + entry.reason + ")").join(", ")) });
        const unhealthy = root.unhealthyServices();
        if (unhealthy.length > 0)
            list.push({ tone: root.serviceBannerTone(), message: I18n.tr("Unhealthy") + ": " + unhealthy.map(entry => entry.id + " (" + entry.state + " · " + entry.restarts + "/" + entry.maxRestarts + ")").join(", ") });
        const failed = PluginRegistry.failedPlugins || [];
        if (failed.length > 0)
            list.push({ tone: "warning", message: I18n.tr("Plugin manifest rejected: %1").arg(failed.map(entry => entry.id + ": " + entry.error).join("; ")) });
        if (ColorExtractionService.paletteError.length > 0)
            list.push({ tone: "error", message: I18n.tr("Unable to read the generated palette") + ": " + ColorExtractionService.paletteError });
        if (ColorExtractionService.generationError.length > 0)
            list.push({ tone: "error", message: I18n.tr("Color extraction failed") + ": " + ColorExtractionService.generationError });
        if (TemplateService.paletteError.length > 0 || TemplateService.mirrorError.length > 0)
            list.push({ tone: "error", message: TemplateService.paletteError.length > 0 ? I18n.tr("Unable to read the generated palette") + ": " + TemplateService.paletteError : I18n.tr("Failed to write the Noctalia palette mirror") + ": " + TemplateService.mirrorError });
        const renderErrKeys = Object.keys(TemplateService.renderErrors || {});
        if (renderErrKeys.length > 0)
            list.push({ tone: "warning", message: I18n.tr("Template operation failed") + ": " + renderErrKeys.map(id => id + ": " + String(TemplateService.renderErrors[id] || "")).join("; ") });
        if (ConfigService.degraded)
            list.push({ tone: "error", message: I18n.tr("The configuration file could not be read; settings are running on defaults and changes are not being saved") + (ConfigService.lastError.length > 0 ? ": " + ConfigService.lastError : "") });
        else if (ConfigService.diagnostics.length > 0) {
            const first = ConfigService.diagnostics[0] || ({});
            const suffix = ConfigService.diagnostics.length > 1 ? " (+" + (ConfigService.diagnostics.length - 1) + ")" : "";
            list.push({ tone: "warning", message: I18n.tr("Configuration is invalid") + ": " + (first.source ? first.source + ": " : "") + (first.path ? first.path + " — " : "") + String(first.message || "") + suffix });
        }
        if (ConfigService.writeFailed)
            list.push({ tone: "error", message: I18n.tr("The configuration file could not be written; changes will be lost on restart") + (ConfigService.writeError.length > 0 ? ": " + ConfigService.writeError : "") });
        return list;
    }

    function refreshLog() {
        root.logText = LogService.recentText(40);
    }

    function serviceReports() {
        return typeof ShellStartupService.serviceReportList === "function" ? ShellStartupService.serviceReportList() : [];
    }

    function unhealthyServices() {
        return root.serviceReports().filter(entry => entry.state === "restarting" || entry.state === "tripped");
    }

    function serviceBannerTone() {
        return root.serviceReports().some(entry => entry.state === "tripped") ? "error" : "warning";
    }

    Component.onCompleted: {
        root.syncTabFromSearch();
        root.refreshLog();
        ShellControlService.setPageMounted(true);
    }
    Component.onDestruction: ShellControlService.setPageMounted(false)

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
                id: shellTabBar

                Layout.topMargin: M3Tokens.padding.extraSmall
                Layout.alignment: Qt.AlignLeft
                variant: "connected"
                size: "s"
                buttonVariant: "tonal"
                selectionMode: "single"
                selectionRequired: true
                model: root.tabOptions
                selectedIndex: root.activeTab === "diagnostics" ? 1 : 0
                onItemClicked: idx => root.showTab(String(root.tabOptions[idx].value))
            }

            // Tab 1: Status & Logs (lazy-loaded async)
            Loader {
                id: statusTabLoader

                Layout.fillWidth: true
                active: root.activeTab === "status"
                visible: active
                asynchronous: true
                onLoaded: SettingsSearch.retrySearch()
                sourceComponent: ColumnLayout {
                    width: statusTabLoader.width
                    spacing: M3Tokens.dp(2)

                    // Hoisted diagnostic banners (zero instances when healthy)
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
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

                    // Modules & dependencies
                    PreferenceHeader {
                        first: true
                        text: I18n.tr("Modules & dependencies", "ShellPage")
                    }

                    PreferenceGroup {
                        PreferenceInfo {
                            id: startupRow

                            icon: "rocket_launch"
                            label: I18n.tr("Startup stage")
                            subtext: ShellStartupService.currentStage === ShellStartupService.stageFailed ? ShellStartupService.failureReason : ShellStartupService.currentStage

                            SettingsSearchAnchor {
                                id: modulesAnchor
                                target: startupRow
                                anchorId: "shell.section.modules"
                            }
                        }

                        PreferenceAction {
                            icon: "hub"
                            text: I18n.tr("%1 integration").arg(CompositorDriver.compositorLabel)
                            subtext: !CompositorDriver.available ? I18n.tr("Compositor session not detected") : CompositorDriver.connected ? I18n.tr("Connected") : CompositorDriver.reconnecting ? I18n.tr("Reconnecting") : I18n.tr("Disconnected")
                            trailingIcon: CompositorDriver.available && !CompositorDriver.connected ? "restart_alt" : ""
                            onClicked: {
                                if (CompositorDriver.available && !CompositorDriver.connected)
                                    CompositorDriver.reconnect();
                            }
                        }

                        PreferenceInfo {
                            icon: "wifi"
                            label: I18n.tr("Network")
                            value: NetworkService.available ? I18n.tr("Available") : I18n.tr("Unavailable")
                        }

                        PreferenceInfo {
                            icon: "bluetooth"
                            label: I18n.tr("Bluetooth")
                            value: BluetoothService.available ? I18n.tr("Available") : I18n.tr("Unavailable")
                        }

                        PreferenceInfo {
                            icon: "content_paste"
                            label: I18n.tr("Clipboard history")
                            subtext: {
                                const deps = ClipboardService.dependencies || ({});
                                const mark = value => value === true ? "✓" : "✗";
                                return "cliphist " + mark(deps.cliphist) + " · wl-copy " + mark(deps.wlCopy) + " · wl-paste " + mark(deps.wlPaste);
                            }
                        }

                        PreferenceAction {
                            icon: "monitoring"
                            text: I18n.tr("System monitor")
                            subtext: SystemMonitorService.statusText
                            trailingIcon: SystemMonitorService.error || SystemMonitorService.stale ? "restart_alt" : ""
                            onClicked: {
                                if (SystemMonitorService.error || SystemMonitorService.stale)
                                    SystemMonitorService.retry();
                            }
                        }

                        PreferenceAction {
                            visible: ColorExtractionService.paletteError.length > 0 || ColorExtractionService.generationError.length > 0
                            icon: "refresh"
                            text: I18n.tr("Retry")
                            subtext: I18n.tr("Re-generate dynamic Material 3 palette from the active wallpaper")
                            onClicked: ColorExtractionService.regenerateFromCurrentWallpaper()
                        }
                    }

                    // Resource sampling (compact 2x2 metric grid — static cells, zero per-tick delegate rebuilds)
                    PreferenceHeader {
                        text: I18n.tr("Resource sampling", "ShellPage")
                    }

                    PreferenceGroup {
                        PreferenceToggle {
                            id: samplingToggle

                            icon: "speed"
                            text: I18n.tr("Show resource usage")
                            subtext: I18n.tr("Numbers describe this shell process only. Sampling runs solely while this page is open and the switch is on.")
                            checked: UiPreferences.controlPlaneResourceSampling
                            onToggled: UiPreferences.setControlPlaneResourceSampling(checked)

                            SettingsSearchAnchor {
                                id: samplingAnchor
                                target: samplingToggle
                                anchorId: "shell.section.sampling"
                            }
                        }

                        ConnectedRect {
                            visible: ShellControlService.samplingActive
                            Layout.fillWidth: true
                            implicitHeight: metricGrid.implicitHeight + M3Tokens.padding.medium * 2

                            GridLayout {
                                id: metricGrid

                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: M3Tokens.padding.largeIncreased
                                anchors.rightMargin: M3Tokens.padding.largeIncreased
                                columns: width < M3Tokens.dp(420) ? 1 : 2
                                columnSpacing: M3Tokens.spacing.large
                                rowSpacing: M3Tokens.spacing.small

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    StyledText {
                                        text: I18n.tr("CPU")
                                        color: M3Tokens.color.m3onSurfaceVariant
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                    }
                                    StyledText {
                                        text: ShellControlService.cpuPercent >= 0 ? ShellControlService.cpuPercent.toFixed(1) + "%" : "—"
                                        color: M3Tokens.color.m3onSurface
                                        font.family: M3Tokens.font.mono
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                        font.weight: M3Tokens.type.emphasized.bodyMedium.weight
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    StyledText {
                                        text: I18n.tr("Memory (RSS)")
                                        color: M3Tokens.color.m3onSurfaceVariant
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                    }
                                    StyledText {
                                        text: ShellControlService.rssKb >= 0 ? (ShellControlService.rssKb / 1024).toFixed(1) + " MB" : "—"
                                        color: M3Tokens.color.m3onSurface
                                        font.family: M3Tokens.font.mono
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                        font.weight: M3Tokens.type.emphasized.bodyMedium.weight
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    StyledText {
                                        text: I18n.tr("Source")
                                        color: M3Tokens.color.m3onSurfaceVariant
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                    }
                                    StyledText {
                                        text: ShellControlService.samplingSource || "—"
                                        color: M3Tokens.color.m3onSurface
                                        font.family: M3Tokens.font.mono
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                        font.weight: M3Tokens.type.emphasized.bodyMedium.weight
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    StyledText {
                                        text: I18n.tr("Updated")
                                        color: M3Tokens.color.m3onSurfaceVariant
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                    }
                                    StyledText {
                                        text: ShellControlService.lastSampleMs > 0 ? Qt.formatDateTime(new Date(ShellControlService.lastSampleMs), "hh:mm:ss") : "—"
                                        color: M3Tokens.color.m3onSurface
                                        font.family: M3Tokens.font.mono
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                        font.weight: M3Tokens.type.emphasized.bodyMedium.weight
                                    }
                                }
                            }
                        }
                    }

                    // Session log (capped 280dp inner scrollable viewport + Copy/Refresh actions)
                    PreferenceHeader {
                        text: I18n.tr("Session log", "ShellPage")

                        M3.IconButton {
                            id: refreshLogBtn
                            size: "xs"
                            variant: "standard"
                            icon: "refresh"
                            accessibleName: I18n.tr("Refresh")
                            onClicked: root.refreshLog()

                            PopupToolTip {
                                extraVisibleCondition: refreshLogBtn.hovered
                                text: refreshLogBtn.accessibleName
                            }
                        }

                        M3.IconButton {
                            id: copyLogBtn
                            size: "xs"
                            variant: "standard"
                            icon: "content_copy"
                            accessibleName: I18n.tr("Copy log")
                            onClicked: Quickshell.clipboardText = root.logText || LogService.recentText(40)

                            PopupToolTip {
                                extraVisibleCondition: copyLogBtn.hovered
                                text: copyLogBtn.accessibleName
                            }
                        }
                    }

                    PreferenceGroup {
                        ConnectedRect {
                            id: logCard

                            Layout.fillWidth: true
                            implicitHeight: logColumn.implicitHeight + M3Tokens.padding.medium * 2

                            SettingsSearchAnchor {
                                id: logAnchor
                                target: logCard
                                anchorId: "shell.section.log"
                            }

                            ColumnLayout {
                                id: logColumn

                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: M3Tokens.padding.largeIncreased
                                anchors.rightMargin: M3Tokens.padding.largeIncreased
                                spacing: M3Tokens.spacing.small

                                StyledFlickable {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: Math.min(M3Tokens.dp(280), Math.max(M3Tokens.dp(120), logContentText.implicitHeight + M3Tokens.padding.small))
                                    contentWidth: width
                                    contentHeight: logContentText.implicitHeight
                                    clip: true

                                    StyledText {
                                        id: logContentText
                                        width: parent.width
                                        text: root.logText
                                        color: M3Tokens.color.m3onSurface
                                        font.family: M3Tokens.font.mono
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.monoSmall)
                                        wrapMode: Text.Wrap
                                    }
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: LogService.logPath + " · " + LogService.prevLogPath
                                    color: M3Tokens.color.m3onSurfaceVariant
                                    font.family: M3Tokens.font.mono
                                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                    elide: Text.ElideMiddle
                                }
                            }
                        }
                    }
                }
            }

            // Tab 2: Config & Diagnostics (lazy-loaded async)
            Loader {
                id: diagnosticsTabLoader

                Layout.fillWidth: true
                active: root.activeTab === "diagnostics"
                visible: active
                asynchronous: true
                onLoaded: SettingsSearch.retrySearch()
                sourceComponent: ColumnLayout {
                    width: diagnosticsTabLoader.width
                    spacing: M3Tokens.dp(2)

                    InlineStatusBanner {
                        Layout.fillWidth: true
                        Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
                        visible: ShellControlService.lastExportError.length > 0 || ShellControlService.lastExportPath.length > 0
                        tone: ShellControlService.lastExportError.length > 0 ? "error" : "info"
                        message: ShellControlService.lastExportError.length > 0 ? ShellControlService.lastExportError : I18n.tr("Diagnostics exported") + ": " + ShellControlService.lastExportPath
                    }

                    // Overrides & export
                    PreferenceHeader {
                        id: diagnosticsHeader

                        first: true
                        text: I18n.tr("Configuration & paths", "ShellPage")

                        SettingsSearchAnchor {
                            id: diagnosticsAnchor
                            target: diagnosticsHeader
                            anchorId: "shell.section.diagnostics"
                        }
                    }

                    PreferenceGroup {
                        PreferenceAction {
                            icon: "download"
                            text: I18n.tr("Export sanitized diagnostics")
                            subtext: I18n.tr("Writes a filtered JSON file to the cache directory; no environment variables or configuration contents are included.")
                            onClicked: ShellControlService.exportDiagnostics()
                        }

                        PreferenceAction {
                            icon: "merge_type"
                            text: I18n.tr("Merge GUI overrides into config.toml")
                            subtext: I18n.tr("Writes the effective settings to config.toml and clears overrides.toml.")
                            enabled: ConfigService.overrideCount > 0 && !ConfigService.degraded
                            onClicked: {
                                root.pendingOverrideAction = "merge";
                            }
                        }

                        PreferenceAction {
                            icon: "restart_alt"
                            text: I18n.tr("Reset GUI overrides")
                            subtext: I18n.tr("Clears overrides.toml and reverts to config.toml and built-in defaults.")
                            enabled: ConfigService.overrideCount > 0 && !ConfigService.degraded
                            onClicked: {
                                root.pendingOverrideAction = "reset";
                            }
                        }
                    }

                    // Active config files
                    PreferenceHeader {
                        text: I18n.tr("Configuration files")
                    }

                    PreferenceGroup {
                        PreferenceAction {
                            icon: "folder"
                            text: I18n.tr("User configuration")
                            subtext: ConfigService.userConfigPath
                            trailingIcon: "open_in_new"
                            onClicked: ApplicationService.openUrl(Paths.fileUrl(ConfigService.userConfigExists ? ConfigService.userConfigPath : Paths.configHome))
                        }

                        PreferenceAction {
                            icon: "tune"
                            text: I18n.tr("GUI overrides")
                            subtext: ConfigService.overridesPath + " · " + (ConfigService.overrideCount > 0 ? ConfigService.overrideCount + " " + I18n.tr("active") : I18n.tr("None"))
                            trailingIcon: "open_in_new"
                            onClicked: ApplicationService.openUrl(Paths.fileUrl(ConfigService.overridesExists ? ConfigService.overridesPath : Paths.stateHome))
                        }

                        PreferenceAction {
                            icon: "history"
                            text: I18n.tr("Session state")
                            subtext: SessionState.filePath
                            trailingIcon: "open_in_new"
                            onClicked: ApplicationService.openUrl(Paths.fileUrl(Paths.stateHome))
                        }
                    }

                    // Collapsible system directories (lazy bodyComponent)
                    PreferenceCollapsibleGroup {
                        title: I18n.tr("System directories")
                        subtitle: I18n.tr("Data, state, cache, and diagnostics folders")
                        icon: "folder_open"
                        expanded: false
                        bodyComponent: Component {
                            PreferenceGroup {
                                connectTop: false

                                PreferenceAction {
                                    icon: "folder"
                                    text: I18n.tr("Data")
                                    subtext: Paths.dataHome
                                    trailingIcon: "open_in_new"
                                    onClicked: ApplicationService.openUrl(Paths.fileUrl(Paths.dataHome))
                                }

                                PreferenceAction {
                                    icon: "folder"
                                    text: I18n.tr("State")
                                    subtext: Paths.stateHome
                                    trailingIcon: "open_in_new"
                                    onClicked: ApplicationService.openUrl(Paths.fileUrl(Paths.stateHome))
                                }

                                PreferenceAction {
                                    icon: "folder"
                                    text: I18n.tr("Cache")
                                    subtext: Paths.cacheHome
                                    trailingIcon: "open_in_new"
                                    onClicked: ApplicationService.openUrl(Paths.fileUrl(Paths.cacheHome))
                                }

                                PreferenceAction {
                                    icon: "folder"
                                    text: I18n.tr("Diagnostics")
                                    subtext: ShellControlService.diagnosticsDir
                                    trailingIcon: "open_in_new"
                                    onClicked: ApplicationService.openUrl(Paths.fileUrl(ShellControlService.diagnosticsDir))
                                }
                            }
                        }
                    }
                }
            }
        }

        Loader {
            id: overrideDialogLoader

            active: root.pendingOverrideAction !== ""
            onLoaded: {
                if (item && root.pendingOverrideAction !== "")
                    item.open();
            }
            sourceComponent: MaterialDialog {
                id: overrideDialog

                anchors.centerIn: Overlay.overlay
                width: Math.min(M3Tokens.dp(440), Math.max(M3Tokens.dp(320), root.width - M3Tokens.padding.large * 2))
                dialogTitle: root.pendingOverrideAction === "merge" ? I18n.tr("Merge GUI overrides?") : I18n.tr("Reset GUI overrides?")
                messageText: root.pendingOverrideAction === "merge"
                    ? I18n.tr("Writes the effective settings to config.toml and clears overrides.toml.")
                    : I18n.tr("Clears overrides.toml and reverts to config.toml and built-in defaults.")
                onClosed: root.pendingOverrideAction = ""
                actionsComponent: Component {
                    RowLayout {
                        spacing: M3Tokens.spacing.small

                        Item {
                            Layout.fillWidth: true
                        }

                        M3.Button {
                            size: "s"
                            variant: "text"
                            text: I18n.tr("Cancel")
                            onClicked: overrideDialog.close()
                        }

                        M3.Button {
                            size: "s"
                            variant: "filled"
                            tone: root.pendingOverrideAction === "reset" ? "error" : "default"
                            text: I18n.tr("Confirm")
                            onClicked: {
                                const action = root.pendingOverrideAction;
                                overrideDialog.close();
                                if (action === "merge")
                                    ConfigService.promoteOverridesToUserConfig();
                                else if (action === "reset")
                                    ConfigService.resetAllOverrides();
                            }
                        }
                    }
                }
            }
        }
    }
}
