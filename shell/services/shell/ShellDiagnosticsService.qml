pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons.i18n
import qs.services
import qs.services.input
import qs.services.net
import qs.services.system
import qs.services.theme
import qs.services.bar
import "ShellDiagnostics.js" as ShellDiagnostics

// Host-owned sanitized diagnostics assembly and export (decoupled from settings).
Singleton {
    id: root

    readonly property int samplingIntervalMs: 5000
    property bool samplingEnabled: false
    property real samplingCpuPercent: -1
    property real samplingRssKb: -1
    property double samplingLastSampleMs: 0

    readonly property string diagnosticsDir: Paths.cacheHome + "/diagnostics"
    property string lastExportPath: ""
    property string lastExportError: ""
    property string _pendingExportPath: ""
    property string _pendingExportJson: ""

    function clearSampling() {
        root.samplingEnabled = false;
        root.samplingCpuPercent = -1;
        root.samplingRssKb = -1;
        root.samplingLastSampleMs = 0;
    }

    readonly property var _issueLabels: {
        "configRead": I18n.tr("The configuration file could not be read; settings are running on defaults and changes are not being saved"),
        "configWrite": I18n.tr("The configuration file could not be written; changes will be lost on restart"),
        "configInvalid": I18n.tr("Configuration is invalid"),
        "notificationRead": I18n.tr("Notification history could not be read; it will be replaced on the next save"),
        "notificationWrite": I18n.tr("Notification history could not be written; it will be lost on restart"),
        "circuitBreaker": I18n.tr("UI plugin circuit breaker tripped: %1"),
        "manifestRejected": I18n.tr("Plugin manifest rejected: %1"),
        "unhealthy": I18n.tr("Unhealthy"),
        "paletteRead": I18n.tr("Unable to read the generated palette"),
        "colorExtraction": I18n.tr("Color extraction failed"),
        "templateMirror": I18n.tr("Failed to write the Noctalia palette mirror"),
        "templateRender": I18n.tr("Template operation failed"),
        "ledgerRead": I18n.tr("The unit ledger is unreadable; every unit is shown as enabled."),
        "widgetLoad": I18n.tr("Bar widget failed to load: %1")
    }

    function issueSet() {
        return ShellDiagnostics.buildIssueSet({
            "labels": root._issueLabels,
            "compositor": {
                "loadFailed": CompositorDriver.configLoadFailed,
                "message": CompositorDriver.configError
            },
            "systemMonitor": {
                "error": SystemMonitorService.error,
                "details": SystemMonitorService.errorDetails,
                "message": SystemMonitorService.errorMessage
            },
            "theme": {
                "paletteError": ColorExtractionService.paletteError,
                "generationError": ColorExtractionService.generationError
            },
            "templates": {
                "paletteError": TemplateService.paletteError,
                "mirrorError": TemplateService.mirrorError,
                "renderErrors": TemplateService.renderErrors || ({})
            },
            "config": {
                "degraded": ConfigService.degraded,
                "lastError": ConfigService.lastError,
                "diagnostics": ConfigService.diagnostics || [],
                "writeFailed": ConfigService.writeFailed,
                "writeError": ConfigService.writeError
            },
            "notifications": {
                "historyDegraded": NotificationService.historyDegraded,
                "historySaveFailed": NotificationService.historySaveFailed
            },
            "unitControl": {
                "lastError": UnitControlService.lastError
            },
            "stateProjection": {
                "degraded": StateProjection.degraded
            },
            "units": {
                "tripped": ShellStartupService.trippedUnitList()
            },
            "plugins": {
                "scanError": PluginRegistry.scanError,
                "failed": PluginRegistry.failedPlugins || []
            },
            "widgets": {
                "failed": BarWidgetRegistry.loadFailureRows()
            },
            "services": {
                "reports": ShellStartupService.serviceReportList(),
                "startupFailure": ShellStartupService.failureReason
            }
        });
    }

    function bannerRows(scope) {
        return ShellDiagnostics.selectBannerRows(root.issueSet(), scope);
    }

    function diagnosticErrors() {
        return root.issueSet().errors;
    }

    function buildUnitRows() {
        const census = ShellStartupService.qmlCensus();
        const loadedIds = (census && census.units && Array.isArray(census.units.loaded_ids)) ? census.units.loaded_ids : [];
        const tripped = ShellStartupService.trippedUnits || ({});
        return PluginRegistry.toggles.map(unit => {
            const on = StateProjection.isEnabledUnit(unit.unitId);
            const hasUiKind = Array.isArray(unit.kinds) && unit.kinds.some(kind => kind !== "config");
            let state = "unloaded";
            if (on) {
                if (tripped[unit.unitId])
                    state = "tripped";
                else if (!hasUiKind || loadedIds.indexOf(unit.unitId) >= 0)
                    state = "loaded";
                else
                    state = "inactive";
            }
            return {
                "id": unit.id,
                "unit": unit.unitId,
                "enabled": on,
                "state": state
            };
        });
    }

    function buildServiceModuleRows() {
        return [
            {
                "id": "overview",
                "enabled": PersonalizationConfig.overviewEnabled,
                "state": PersonalizationConfig.overviewEnabled ? "loaded" : "unloaded"
            },
            {
                "id": "clipboard",
                "enabled": true,
                "state": ClipboardService.available ? "ready" : "degraded"
            },
            {
                "id": "network",
                "enabled": true,
                "state": NetworkService.available ? "ready" : "degraded"
            },
            {
                "id": "bluetooth",
                "enabled": true,
                "state": BluetoothService.available ? "ready" : "degraded"
            },
            {
                "id": "system-monitor",
                "enabled": true,
                "state": SystemMonitorService.state
            }
        ];
    }

    function buildModules() {
        const seen = ({});
        const out = [];
        const rows = root.buildUnitRows().concat(root.buildServiceModuleRows());
        for (const row of rows) {
            if (!row || !row.id || seen[row.id] === true)
                continue;
            seen[row.id] = true;
            out.push(row);
        }
        return out;
    }

    function buildDiagnostics() {
        const metrics = ShellStartupService.startupMetrics();
        const now = Date.now();
        const deps = ClipboardService.dependencies || ({});
        return ShellDiagnostics.buildDiagnostics({
            "homePath": Paths.homeDir,
            "generatedAtMs": now,
            "stage": metrics.stage,
            "uptimeMs": now - ShellStartupService.initTimestampMs,
            "firstFrameMs": metrics.first_frame_ms,
            "readyMs": metrics.ready_ms,
            "ipcReadyMs": metrics.ipc_ready_ms,
            "compositorPresent": CompositorDriver.available,
            "compositorConnected": CompositorDriver.connected,
            "compositorReconnecting": CompositorDriver.reconnecting,
            "samplingEnabled": root.samplingEnabled,
            "samplingIntervalMs": root.samplingIntervalMs,
            "samplingCpuPercent": root.samplingCpuPercent,
            "samplingRssKb": root.samplingRssKb,
            "samplingLastSampleMs": root.samplingLastSampleMs,
            "samplingDeletedMemfdCount": MemoryPressureService.deletedMemfdCount,
            "samplingWarningHighRss": MemoryPressureService.warningHighRss,
            "samplingVmHwmKb": MemoryPressureService.vmHwmKb,
            "samplingRssAnonKb": MemoryPressureService.rssAnonKb,
            "samplingRssFileKb": MemoryPressureService.rssFileKb,
            "samplingRssShmemKb": MemoryPressureService.rssShmemKb,
            "samplingThreadCount": MemoryPressureService.threadCount,
            "samplingPssKb": MemoryPressureService.pssKb,
            "samplingPssDirtyKb": MemoryPressureService.pssDirtyKb,
            "samplingAnonHugePagesKb": MemoryPressureService.anonHugePagesKb,
            "modules": root.buildModules(),
            "services": ShellStartupService.serviceReportList(),
            "dependencies": [
                {
                    "id": "wl-copy",
                    "available": deps.wlCopy === true,
                    "probed": true
                },
                {
                    "id": "wl-paste",
                    "available": deps.wlPaste === true,
                    "probed": true
                },
                {
                    "id": "cliphist",
                    "available": deps.cliphist === true,
                    "probed": true
                }
            ],
            "errors": root.diagnosticErrors(),
            "hosts": ActionGateway.hostRoles(),
            "paths": {
                "config": Paths.configHome,
                "data": Paths.dataHome,
                "state": Paths.stateHome,
                "cache": Paths.cacheHome,
                "diagnostics": root.diagnosticsDir
            }
        });
    }

    function diagnosticsJson() {
        return JSON.stringify(root.buildDiagnostics(), null, 2);
    }

    function exportDiagnostics() {
        if (ensureDiagnosticsDir.running)
            return false;
        root.lastExportError = "";
        root.lastExportPath = "";
        const stamp = new Date().toISOString().replace(/[:.]/g, "-");
        root._pendingExportPath = root.diagnosticsDir + "/nyxuri-shell-" + stamp + ".json";
        root._pendingExportJson = root.diagnosticsJson();
        ensureDiagnosticsDir.command = ["mkdir", "-p", root.diagnosticsDir];
        ensureDiagnosticsDir.running = true;
        return true;
    }

    function _finishExport(exitCode) {
        const target = root._pendingExportPath;
        const json = root._pendingExportJson;
        root._pendingExportPath = "";
        root._pendingExportJson = "";
        if (exitCode !== 0 || target === "" || json === "") {
            root.lastExportError = I18n.tr("Could not create the diagnostics directory");
            return;
        }
        root.lastExportPath = target;
        exportFile.path = target;
        exportFile.setText(json);
    }

    ServiceRef {
        service: MemoryPressureService
        active: root.samplingEnabled
    }

    Process {
        id: ensureDiagnosticsDir

        onExited: exitCode => root._finishExport(exitCode)
    }

    FileView {
        id: exportFile

        atomicWrites: true
        onSaveFailed: {
            root.lastExportPath = "";
            root.lastExportError = I18n.tr("Could not write the diagnostics file");
        }
    }

    Component.onDestruction: {
        if (ensureDiagnosticsDir)
            ensureDiagnosticsDir.running = false;
        root._pendingExportPath = "";
        root._pendingExportJson = "";
    }
}
