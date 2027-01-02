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
            "errors": [
                {
                    "source": "compositor",
                    "message": CompositorDriver.configError
                },
                {
                    "source": "system-monitor",
                    "message": SystemMonitorService.errorMessage
                },
                {
                    "source": "theme",
                    "message": ColorExtractionService.paletteError
                },
                {
                    "source": "theme-generation",
                    "message": ColorExtractionService.generationError
                },
                {
                    "source": "plugin-scan",
                    "message": PluginRegistry.scanError
                },
                {
                    "source": "template-palette",
                    "message": TemplateService.paletteError
                },
                {
                    "source": "template-mirror",
                    "message": TemplateService.mirrorError
                },
                {
                    "source": "startup",
                    "message": ShellStartupService.failureReason
                }
            ].concat(ShellStartupService.trippedUnitList().map(entry => ({
                        "source": "unit:" + entry.unit,
                        "message": entry.reason
                    }))).concat((PluginRegistry.failedPlugins || []).map(entry => ({
                        "source": "plugin:" + entry.id,
                        "message": entry.error
                    }))).concat(ShellStartupService.serviceReportList().filter(entry => {
                        return entry.state === "restarting" || entry.state === "tripped";
                    }).map(entry => ({
                        "source": "service:" + entry.id,
                        "message": entry.state + (entry.lastVerdict ? " (" + entry.lastVerdict + ")" : "")
                    }))).concat(Object.keys(TemplateService.renderErrors || {}).map(id => ({
                        "source": "template:" + id,
                        "message": String((TemplateService.renderErrors || {})[id] || "")
                    }))).concat(ConfigService.degraded ? [{
                        "source": "config",
                        "message": ConfigService.lastError
                    }] : []).concat((ConfigService.diagnostics || []).map(entry => ({
                        "source": "config:" + String(entry.source || entry.path || "diagnostic"),
                        "message": String(entry.message || "") + (entry.path && !entry.source ? " (" + entry.path + ")" : "")
                    }))).concat(ConfigService.writeFailed && ConfigService.writeError !== "" ? [{
                        "source": "config-write",
                        "message": ConfigService.writeError
                    }] : []),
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
