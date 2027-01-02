pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property string stageInit: "INIT"
    readonly property string stageFirstFrame: "FIRST_FRAME"
    readonly property string stageReady: "READY"
    readonly property string stageIpcReady: "IPC_READY"
    readonly property string stageFailed: "FAILED"

    property string currentStage: stageInit
    property double initTimestampMs: Date.now()
    property double firstFrameTimestampMs: 0
    property double readyTimestampMs: 0
    property double ipcReadyTimestampMs: 0
    // Real first frame: stamped by the first window that actually commits a
    // frame (frameSwapped). firstFrameTimestampMs above is the legacy
    // Qt.callLater marker and is kept only as a comparison baseline.
    property double realFirstFrameTimestampMs: 0
    property string realFirstFrameSource: ""
    property bool postFirstFrame: false
    property string failureReason: ""

    // Background startup work is deliberately serialized.  A singleton's
    // Component.onCompleted may run while the shell is assembling, so work
    // that is not needed for the first frame is queued here and receives one
    // event-loop turn at a time.  The queue is also the cancellation boundary
    // used during teardown or a failed startup.
    property var _backgroundQueue: []
    property var _backgroundTaskStates: ({})
    property bool backgroundRunning: false
    property var backgroundMetrics: []
    property bool _backgroundPumpScheduled: false
    property bool _backgroundTaskRunning: false
    property bool _destroyed: false
    property bool _realFirstFrameRecorded: false

    // Live QML census.  The host registers one record per Loader/delegate;
    // records are removed when the delegate is destroyed so the snapshot
    // reflects the current object tree rather than a startup estimate.
    property var _qmlLoaderRecords: ({})
    property var _qmlResourceRecords: []
    property var trippedUnits: ({})
    property var serviceReports: ({})

    function _loaderKey(unitId, kind) {
        return String(unitId || "") + "::" + String(kind || "");
    }

    function _loaderStatusName(loader) {
        if (!loader)
            return "unknown";
        if (loader.statusName !== undefined)
            return String(loader.statusName || "unknown");
        switch (loader.status) {
        case Loader.Null:
            return "null";
        case Loader.Ready:
            return "ready";
        case Loader.Loading:
            return "loading";
        case Loader.Error:
            return "error";
        default:
            return "unknown";
        }
    }

    function registerQmlLoader(unitId, kind, loader) {
        if (!loader)
            return;
        const next = Object.assign({}, root._qmlLoaderRecords);
        next[root._loaderKey(unitId, kind)] = {
            "unit": String(unitId || ""),
            "kind": String(kind || ""),
            "active": !!loader.active,
            "loaded": !!loader.item,
            "tripped": !!loader.tripped,
            "status": root._loaderStatusName(loader)
        };
        root._qmlLoaderRecords = next;
    }

    function updateQmlLoader(unitId, kind, loader) {
        if (!loader)
            return;
        const key = root._loaderKey(unitId, kind);
        if (root._qmlLoaderRecords[key] === undefined) {
            root.registerQmlLoader(unitId, kind, loader);
            return;
        }
        const next = Object.assign({}, root._qmlLoaderRecords);
        next[key] = {
            "unit": String(unitId || ""),
            "kind": String(kind || ""),
            "active": !!loader.active,
            "loaded": !!loader.item,
            "tripped": !!loader.tripped,
            "status": root._loaderStatusName(loader)
        };
        root._qmlLoaderRecords = next;
    }

    function isUnitLoaded(unitId) {
        const records = root._qmlLoaderRecords;
        for (const key in records) {
            const record = records[key];
            if (record && record.unit === unitId && record.loaded === true)
                return true;
        }
        return false;
    }

    function recordUnitTripped(unitId, kind, reason) {
        const key = String(unitId || "");
        if (!key)
            return;
        const next = Object.assign({}, root.trippedUnits);
        next[key] = {
            "unit": key,
            "kind": String(kind || ""),
            "reason": String(reason || "compiled-empty"),
            "timestampMs": Date.now()
        };
        root.trippedUnits = next;
    }

    function clearUnitTripped(unitId) {
        const key = String(unitId || "");
        if (!key || root.trippedUnits[key] === undefined)
            return;
        const next = Object.assign({}, root.trippedUnits);
        delete next[key];
        root.trippedUnits = next;
    }

    function clearAllTrippedUnits() {
        if (Object.keys(root.trippedUnits).length === 0)
            return;
        root.trippedUnits = ({});
    }

    function trippedUnitList() {
        return Object.keys(root.trippedUnits).sort().map(key => root.trippedUnits[key]);
    }

    function recordServiceReport(unitId, state, restarts, maxRestarts, lastVerdict) {
        const key = String(unitId || "");
        if (!key)
            return;
        const nextState = String(state || "");
        const nextRestarts = Math.max(0, Number(restarts) || 0);
        const nextMaxRestarts = Math.max(0, Number(maxRestarts) || 0);
        const nextVerdict = String(lastVerdict || "");
        const previous = root.serviceReports[key];
        if (previous && previous.state === nextState && previous.restarts === nextRestarts
                && previous.maxRestarts === nextMaxRestarts
                && previous.lastVerdict === nextVerdict)
            return;
        const next = Object.assign({}, root.serviceReports);
        next[key] = {
            "id": key,
            "state": nextState,
            "restarts": nextRestarts,
            "maxRestarts": nextMaxRestarts,
            "lastVerdict": nextVerdict
        };
        root.serviceReports = next;
    }

    function clearServiceReport(unitId) {
        const key = String(unitId || "");
        if (!key || root.serviceReports[key] === undefined)
            return;
        const next = Object.assign({}, root.serviceReports);
        delete next[key];
        root.serviceReports = next;
    }

    function serviceReportList() {
        return Object.keys(root.serviceReports).sort().map(key => root.serviceReports[key]);
    }

    function unregisterQmlLoader(unitId, kind) {
        const key = root._loaderKey(unitId, kind);
        if (root._qmlLoaderRecords[key] === undefined)
            return;
        const next = Object.assign({}, root._qmlLoaderRecords);
        delete next[key];
        root._qmlLoaderRecords = next;
    }

    // Resource records hold the QObject reference so a service can unregister
    // exactly the instance it registered. This avoids static estimates while
    // keeping the census safe for singleton teardown.
    function registerQmlResource(owner, kind, object) {
        if (!object)
            return;
        const next = root._qmlResourceRecords.filter(record => record.object !== object);
        next.push({
            "owner": String(owner || "unknown"),
            "kind": String(kind || "unknown"),
            "object": object
        });
        root._qmlResourceRecords = next;
    }

    function unregisterQmlResource(owner, kind, object) {
        root._qmlResourceRecords = root._qmlResourceRecords.filter(record => {
            return record.object !== object || record.owner !== String(owner || "unknown") || record.kind !== String(kind || "unknown");
        });
    }

    function unregisterQmlResources(owner, entries) {
        const name = String(owner || "unknown");
        const objects = (entries || []).map(entry => entry.object);
        root._qmlResourceRecords = root._qmlResourceRecords.filter(record => {
            return record.owner !== name || objects.indexOf(record.object) < 0;
        });
    }

    function _emptyResourceState() {
        return {
            "total": 0,
            "running": 0,
            "stopped": 0,
            "unknown": 0
        };
    }

    function _resourceRunningState(object) {
        const running = object ? object.running : undefined;
        if (typeof running !== "boolean")
            return "unknown";
        return running ? "running" : "stopped";
    }

    function qmlCensus(): var {
        const records = Object.keys(root._qmlLoaderRecords).map(key => root._qmlLoaderRecords[key]);
        const active = records.filter(record => record.active);
        const loaded = records.filter(record => record.loaded);
        const loading = records.filter(record => record.status === "loading");
        const errors = records.filter(record => record.status === "error");
        const tripped = records.filter(record => record.tripped);
        const units = {};
        const loadedUnits = {};
        records.forEach(record => units[record.unit] = true);
        loaded.forEach(record => loadedUnits[record.unit] = true);
        const unitIds = Object.keys(units).sort();
        const loadedUnitIds = Object.keys(loadedUnits).sort();
        const resourceCounts = {};
        const resourceOwners = {};
        const resourceStates = {
            "timer": root._emptyResourceState(),
            "process": root._emptyResourceState()
        };
        const resourceStateOwners = {};
        root._qmlResourceRecords.forEach(record => {
            resourceCounts[record.kind] = (resourceCounts[record.kind] || 0) + 1;
            const owner = String(record.owner || "unknown");
            if (!resourceOwners[owner])
                resourceOwners[owner] = {};
            resourceOwners[owner][record.kind] = (resourceOwners[owner][record.kind] || 0) + 1;
            if (record.kind !== "timer" && record.kind !== "process")
                return;
            const state = root._resourceRunningState(record.object);
            resourceStates[record.kind].total++;
            resourceStates[record.kind][state]++;
            if (!resourceStateOwners[owner])
                resourceStateOwners[owner] = {};
            if (!resourceStateOwners[owner][record.kind])
                resourceStateOwners[owner][record.kind] = root._emptyResourceState();
            resourceStateOwners[owner][record.kind].total++;
            resourceStateOwners[owner][record.kind][state]++;
        });
        const counts = {
            "loaders": records.length,
            "timers": resourceCounts.timer || 0,
            "processes": resourceCounts.process || 0,
            "fileviews": resourceCounts.fileview || 0,
            "connections": resourceCounts.connections || 0,
            "delegates": loaded.length,
            "canvas": null,
            "layers": null,
            "windows": resourceCounts.window || 0
        };
        return {
            "schema": 1,
            "status": "partial",
            "reason": "SlotHost and explicitly registered service resources are live; Canvas/layer remain unsupported",
            "loaders": {
                "declared": records.length,
                "active": active.length,
                "loaded": loaded.length,
                "loading": loading.length,
                "errors": errors.length,
                "tripped": tripped.length
            },
            "units": {
                "declared": unitIds.length,
                "active": active.map(record => record.unit).filter((value, index, values) => values.indexOf(value) === index).sort().length,
                "loaded": loadedUnitIds.length,
                "ids": unitIds,
                "loaded_ids": loadedUnitIds
            },
            "resources": counts,
            "resource_owners": resourceOwners,
            "resource_states": resourceStates,
            "resource_state_owners": resourceStateOwners,
            "qml_resources": {
                "status": "partial",
                "reason": "loaders plus explicitly registered service resources; Timer/Process running state is live; Canvas/layer remain unsupported",
                "counts": counts,
                "owners": resourceOwners,
                "states": resourceStates,
                "state_owners": resourceStateOwners
            }
        };
    }

    signal stageChanged(string stage)

    function scheduleBackground(name, callback): bool {
        const taskName = String(name || "background");
        if (root._destroyed || typeof callback !== "function")
            return false;
        const state = root._backgroundTaskStates[taskName];
        if (state === "queued" || state === "running" || state === "completed")
            return false;

        const states = Object.assign({}, root._backgroundTaskStates);
        states[taskName] = "queued";
        root._backgroundTaskStates = states;
        const queue = root._backgroundQueue.slice();
        // Diagnostic wall-clock offsets only, not a monotonic performance clock.
        const metrics = root.backgroundMetrics.slice();
        const metricIndex = metrics.length;
        metrics.push({
            "name": taskName,
            "status": "scheduled",
            "queued_ms": Date.now() - root.initTimestampMs,
            "started_ms": null,
            "finished_ms": null,
            "elapsed_ms": null,
            "error": "",
            "reason": ""
        });
        root.backgroundMetrics = metrics;
        queue.push({
            "name": taskName,
            "callback": callback,
            "metricIndex": metricIndex
        });
        root._backgroundQueue = queue;
        if (!root.backgroundRunning) {
            root.backgroundRunning = true;
            if (root._realFirstFrameRecorded)
                root._scheduleBackgroundPump();
        }
        return true;
    }

    function cancelBackground(reason: string): void {
        const why = String(reason || "service destroyed");
        const states = Object.assign({}, root._backgroundTaskStates);
        root._backgroundQueue.forEach(task => {
            if (states[task.name] === "queued") {
                states[task.name] = "cancelled: " + why;
                const finished = Date.now() - root.initTimestampMs;
                root._updateBackgroundMetric(task, {
                    "status": "cancelled",
                    "finished_ms": finished,
                    "reason": why
                });
                root._logBackgroundTask("cancelled", task.name, finished, why);
            }
        });
        root._backgroundTaskStates = states;
        root._backgroundQueue = [];
        root.backgroundRunning = false;
        root._backgroundPumpScheduled = false;
        root._destroyed = true;
    }

    function _scheduleBackgroundPump(): void {
        if (root._destroyed || !root._realFirstFrameRecorded || root._backgroundPumpScheduled)
            return;
        root._backgroundPumpScheduled = true;
        Qt.callLater(() => {
            root._backgroundPumpScheduled = false;
            root._runBackgroundTask();
        });
    }

    function _updateBackgroundMetric(task, changes): void {
        const metrics = root.backgroundMetrics.slice();
        metrics[task.metricIndex] = Object.assign({}, metrics[task.metricIndex], changes);
        root.backgroundMetrics = metrics;
    }

    function _logBackgroundTask(status, name, elapsed, reason): void {
        // JSON quoting keeps task names and exception/cancellation reasons on one line.
        console.log("[ShellStartup] background-task " + status + " name=" + JSON.stringify(name) + " elapsed_ms=" + elapsed + (reason ? " reason=" + JSON.stringify(reason) : ""));
    }

    function _runBackgroundTask(): void {
        if (root._destroyed || !root._realFirstFrameRecorded || root._backgroundTaskRunning)
            return;
        if (root._backgroundQueue.length === 0) {
            root.backgroundRunning = false;
            return;
        }

        const queue = root._backgroundQueue.slice();
        const task = queue.shift();
        root._backgroundQueue = queue;
        root._backgroundTaskRunning = true;
        const states = Object.assign({}, root._backgroundTaskStates);
        states[task.name] = "running";
        root._backgroundTaskStates = states;
        const started = Date.now() - root.initTimestampMs;
        root._updateBackgroundMetric(task, {
            "status": "running",
            "started_ms": started
        });
        root._logBackgroundTask("started", task.name, started, "");
        let error = "";
        let failed = false;
        try {
            task.callback();
        } catch (exception) {
            failed = true;
            error = String(exception);
        }
        const finished = Date.now() - root.initTimestampMs;
        const status = failed ? "failed" : "completed";
        const completedStates = Object.assign({}, root._backgroundTaskStates);
        completedStates[task.name] = status;
        root._backgroundTaskStates = completedStates;
        root._updateBackgroundMetric(task, {
            "status": status,
            "finished_ms": finished,
            "elapsed_ms": finished - started,
            "error": error
        });
        root._logBackgroundTask(status, task.name, finished, error);
        root._backgroundTaskRunning = false;
        root._scheduleBackgroundPump();
    }

    function recordFirstFrame(): void {
        if (root.firstFrameTimestampMs === 0) {
            root.firstFrameTimestampMs = Date.now();
            root.setStage(stageFirstFrame);
        }
    }

    function recordRealFirstFrame(source: string): void {
        if (root._realFirstFrameRecorded)
            return;
        root._realFirstFrameRecorded = true;
        root.realFirstFrameTimestampMs = Date.now();
        root.realFirstFrameSource = String(source || "unknown");
        console.log("[ShellStartup] REAL_FIRST_FRAME source:", root.realFirstFrameSource, "(elapsed:", (root.realFirstFrameTimestampMs - root.initTimestampMs) + "ms)");
        root.postFirstFrame = true;
        if (root.backgroundRunning)
            root._scheduleBackgroundPump();
    }

    function recordCoreReady(): void {
        if (root.readyTimestampMs === 0) {
            root.readyTimestampMs = Date.now();
            root.setStage(stageReady);
        }
    }

    function recordIpcReady(): void {
        if (root.ipcReadyTimestampMs === 0) {
            root.ipcReadyTimestampMs = Date.now();
            root.setStage(stageIpcReady);
        }
    }

    function recordFailure(reason: string): void {
        root.failureReason = reason || "unknown";
        root.setStage(stageFailed);
    }

    function setStage(stage: string): void {
        if (root.currentStage !== stage) {
            root.currentStage = stage;
            console.log("[ShellStartup] Stage transition ->", stage, "(elapsed:", (Date.now() - root.initTimestampMs) + "ms)");
            root.stageChanged(stage);
        }
    }

    function startupMetrics(): var {
        const census = root.qmlCensus();
        return {
            "stage": root.currentStage,
            "elapsed_ms": Date.now() - root.initTimestampMs,
            "first_frame_ms": root.firstFrameTimestampMs > 0 ? (root.firstFrameTimestampMs - root.initTimestampMs) : -1,
            "ready_ms": root.readyTimestampMs > 0 ? (root.readyTimestampMs - root.initTimestampMs) : -1,
            "ipc_ready_ms": root.ipcReadyTimestampMs > 0 ? (root.ipcReadyTimestampMs - root.initTimestampMs) : -1,
            "real_first_frame_ms": root.realFirstFrameTimestampMs > 0 ? (root.realFirstFrameTimestampMs - root.initTimestampMs) : -1,
            "real_first_frame_source": root.realFirstFrameSource,
            "failure_reason": root.failureReason,
            "background_running": root.backgroundRunning,
            "background_queue": root._backgroundQueue.length,
            "background_tasks": root.backgroundMetrics,
            "tripped_units": root.trippedUnitList(),
            "qml_census": census,
            "qml_resources": census.qml_resources
        };
    }

    Component.onDestruction: root.cancelBackground("service destroyed")
}
