import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

// Shell control plane (T3 M4): NexusPageBase scaffold + M1 atom rows. Every
// row still binds straight to its owning service — the page mirrors no state.
// Monitoring keeps its real lifecycle: mounting this page arms the sampler
// only when the user opted in, unmounting disarms it unconditionally.
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("shell")

    // Window contract surface — consumed by ControlCenterWindow.
    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false

    Component.onCompleted: ShellControlService.setPageMounted(true)
    Component.onDestruction: ShellControlService.setPageMounted(false)

    function serviceReports() {
        return typeof ShellStartupService.serviceReportList === "function" ? ShellStartupService.serviceReportList() : [];
    }

    function unhealthyServices() {
        return root.serviceReports().filter(entry => entry.state === "restarting" || entry.state === "tripped");
    }

    function serviceBannerTone() {
        return root.serviceReports().some(entry => entry.state === "tripped") ? "error" : "warning";
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        // Modules & dependencies
        PreferenceHeader {
            first: true
            text: I18n.tr("Modules & dependencies", "ShellPage")
        }

        PreferenceInfo {
            id: startupRow

            first: true
            icon: "rocket_launch"
            label: I18n.tr("Startup stage")
            subtext: ShellStartupService.currentStage === ShellStartupService.stageFailed ? ShellStartupService.failureReason : ShellStartupService.currentStage + " · " + (Math.max(0, Date.now() - ShellStartupService.initTimestampMs) / 1000).toFixed(1) + "s"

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

        PreferenceToggle {
            text: I18n.tr("Overview wallpaper")
            checked: PersonalizationConfig.overviewEnabled
            onToggled: PersonalizationConfig.setOverviewEnabled(checked)
        }

        PreferenceInfo {
            icon: "wifi"
            label: I18n.tr("Network")
            subtext: NetworkService.available ? I18n.tr("Available") : I18n.tr("NetworkManager backend unavailable")
        }

        PreferenceInfo {
            icon: "bluetooth"
            label: I18n.tr("Bluetooth")
            subtext: BluetoothService.available ? I18n.tr("Available") : I18n.tr("No Bluetooth adapter detected")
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

        PreferenceInfo {
            icon: "colorize"
            label: I18n.tr("Color picker")
            subtext: I18n.tr("Availability not checked")
        }

        PreferenceAction {
            last: true
            icon: "monitoring"
            text: I18n.tr("System monitor")
            subtext: SystemMonitorService.statusText
            trailingIcon: SystemMonitorService.error || SystemMonitorService.stale ? "restart_alt" : ""
            onClicked: {
                if (SystemMonitorService.error || SystemMonitorService.stale)
                    SystemMonitorService.retry();
            }
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: CompositorDriver.configLoadFailed && CompositorDriver.configError.length > 0
            tone: "error"
            message: CompositorDriver.configError
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: UnitControlService.lastError.length > 0
            tone: "error"
            message: UnitControlService.lastError
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: StateProjection.degraded
            tone: "error"
            message: I18n.tr("The unit ledger is unreadable; every unit is shown as enabled.")
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: SystemMonitorService.error && SystemMonitorService.errorDetails.length > 0
            tone: "error"
            message: SystemMonitorService.errorDetails
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: ShellStartupService.trippedUnitList().length > 0
            tone: "error"
            message: I18n.tr("UI plugin circuit breaker tripped: %1").arg(ShellStartupService.trippedUnitList().map(entry => entry.unit + " (" + entry.reason + ")").join(", "))
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: root.unhealthyServices().length > 0
            tone: root.serviceBannerTone()
            message: I18n.tr("Unhealthy") + ": " + root.unhealthyServices().map(entry => entry.id + " (" + entry.state + " · " + entry.restarts + "/" + entry.maxRestarts + ")").join(", ")
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: (PluginRegistry.failedPlugins || []).length > 0
            tone: "warning"
            message: I18n.tr("Plugin manifest rejected: %1").arg((PluginRegistry.failedPlugins || []).map(entry => entry.id + ": " + entry.error).join("; "))
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: ColorExtractionService.paletteError.length > 0
            tone: "error"
            message: I18n.tr("Unable to read the generated palette") + ": " + ColorExtractionService.paletteError
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: ColorExtractionService.generationError.length > 0
            tone: "error"
            message: I18n.tr("Color extraction failed") + ": " + ColorExtractionService.generationError
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: TemplateService.paletteError.length > 0 || TemplateService.mirrorError.length > 0
            tone: "error"
            message: TemplateService.paletteError.length > 0 ? I18n.tr("Unable to read the generated palette") + ": " + TemplateService.paletteError : I18n.tr("Failed to write the Noctalia palette mirror") + ": " + TemplateService.mirrorError
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: Object.keys(TemplateService.renderErrors || {}).length > 0
            tone: "warning"
            message: I18n.tr("Template operation failed") + ": " + Object.keys(TemplateService.renderErrors || {}).map(id => id + ": " + String(TemplateService.renderErrors[id] || "")).join("; ")
        }

        PreferenceAction {
            visible: ColorExtractionService.paletteError.length > 0 || ColorExtractionService.generationError.length > 0
            icon: "refresh"
            text: I18n.tr("Retry")
            subtext: I18n.tr("Re-generate dynamic Material 3 palette from the active wallpaper")
            onClicked: ColorExtractionService.regenerateFromCurrentWallpaper()
        }

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: M3Tokens.padding.small
            Layout.rightMargin: M3Tokens.padding.small
            text: I18n.tr("notify-send availability cannot be probed; a missing notification daemon degrades at the environment level.")
            color: M3Tokens.color.m3onSurfaceVariant
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
            wrapMode: Text.Wrap
        }

        // Session log
        PreferenceHeader {
            text: I18n.tr("Session log", "ShellPage")
        }

        ConnectedRect {
            id: logCard

            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: logColumn.implicitHeight + M3Tokens.padding.medium * 2

            ColumnLayout {
                id: logColumn

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.spacing.small

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Last 40 entries of this session — theme generation, template renders and unit switches report here. The full log plus one previous session live under the state directory.")
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                    wrapMode: Text.Wrap
                }

                StyledText {
                    Layout.fillWidth: true
                    text: LogService.recentText(40)
                    color: M3Tokens.color.m3onSurface
                    font.family: PersonalizationConfig.monoFontFamily
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.monoSmall)
                    wrapMode: Text.Wrap
                }

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Log files: ") + LogService.logPath + "  ·  " + LogService.prevLogPath
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.family: PersonalizationConfig.monoFontFamily
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.monoSmall)
                    wrapMode: Text.Wrap
                }
            }

            SettingsSearchAnchor {
                id: logAnchor
                target: logCard
                anchorId: "shell.section.log"
            }
        }

        // Resource sampling
        PreferenceHeader {
            text: I18n.tr("Resource sampling", "ShellPage")
        }

        PreferenceToggle {
            id: samplingToggle

            first: true
            last: !ShellControlService.samplingActive
            text: I18n.tr("Show resource usage")
            subtext: I18n.tr("Numbers describe this shell process only. Sampling runs solely while this page is open and the switch is on; closing the page leaves no timer behind.")
            checked: UiPreferences.controlPlaneResourceSampling
            onToggled: UiPreferences.setControlPlaneResourceSampling(checked)

            SettingsSearchAnchor {
                id: samplingAnchor
                target: samplingToggle
                anchorId: "shell.section.sampling"
            }
        }

        PreferenceInfo {
            visible: ShellControlService.samplingActive
            icon: "memory"
            label: I18n.tr("CPU")
            value: ShellControlService.cpuPercent >= 0 ? ShellControlService.cpuPercent.toFixed(1) + "%" : "—"
        }

        PreferenceInfo {
            visible: ShellControlService.samplingActive
            icon: "developer_board"
            label: I18n.tr("Memory (RSS)")
            value: ShellControlService.rssKb >= 0 ? (ShellControlService.rssKb / 1024).toFixed(1) + " MB" : "—"
        }

        PreferenceInfo {
            visible: ShellControlService.samplingActive
            icon: "source"
            label: I18n.tr("Source")
            value: ShellControlService.samplingSource
        }

        PreferenceInfo {
            visible: ShellControlService.samplingActive
            last: true
            icon: "schedule"
            label: I18n.tr("Updated")
            value: ShellControlService.lastSampleMs > 0 ? Qt.formatDateTime(new Date(ShellControlService.lastSampleMs), "hh:mm:ss") : "—"
        }

        // Configuration & paths
        PreferenceHeader {
            text: I18n.tr("Configuration & paths", "ShellPage")
        }

        PreferenceAction {
            id: configPathRow

            first: true
            icon: "folder"
            text: I18n.tr("User configuration")
            subtext: ConfigService.userConfigPath
            trailingIcon: "open_in_new"
            onClicked: ApplicationService.openUrl(Paths.fileUrl(ConfigService.userConfigExists ? ConfigService.userConfigPath : Paths.configHome))

            SettingsSearchAnchor {
                id: diagnosticsAnchor
                target: configPathRow
                anchorId: "shell.section.diagnostics"
            }
        }

        PreferenceAction {
            icon: "tune"
            text: I18n.tr("GUI overrides")
            subtext: ConfigService.overridesPath + "  ·  " + (ConfigService.overrideCount > 0 ? ConfigService.overrideCount + " " + I18n.tr("active") : I18n.tr("None"))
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

        PreferenceAction {
            icon: "merge_type"
            text: I18n.tr("Merge GUI overrides into config.toml")
            subtext: I18n.tr("Writes the effective settings to config.toml and clears overrides.toml.")
            enabled: ConfigService.overrideCount > 0 && !ConfigService.degraded
            onClicked: ConfigService.promoteOverridesToUserConfig()
        }

        PreferenceAction {
            icon: "restart_alt"
            text: I18n.tr("Reset GUI overrides")
            subtext: I18n.tr("Clears overrides.toml and reverts to config.toml and built-in defaults.")
            enabled: ConfigService.overrideCount > 0 && !ConfigService.degraded
            onClicked: ConfigService.resetAllOverrides()
        }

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

        PreferenceAction {
            last: true
            icon: "download"
            text: I18n.tr("Export sanitized diagnostics")
            subtext: I18n.tr("Writes a filtered JSON file to the cache directory; no environment variables or configuration contents are included.")
            onClicked: ShellControlService.exportDiagnostics()
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: ShellControlService.lastExportError.length > 0 || ShellControlService.lastExportPath.length > 0
            tone: ShellControlService.lastExportError.length > 0 ? "error" : "info"
            message: ShellControlService.lastExportError.length > 0 ? ShellControlService.lastExportError : I18n.tr("Diagnostics exported") + ": " + ShellControlService.lastExportPath
        }
    }
}
