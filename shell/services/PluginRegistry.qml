pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons.i18n
import qs.services
import "../commons/Toml.js" as Toml
import "plugins/PluginManifest.js" as Manifest
import "plugins/PluginHostContract.js" as HostContract
import "plugins/PluginActionHandlers.js" as ActionHandlers
import "plugins/PluginScanProtocol.js" as ScanProtocol

// PluginRegistry — the shell's plugin heart (S1-3). Physically copied from
// Omarchy 4's shell/services/PluginRegistry.qml (806 lines, commit c91fc6a
// is the untouched baseline) and trimmed in place (Fork & Trim). The trim
// map, auditable against the baseline diff:
//
//   KEPT verbatim — the process-guard trio (scanProcess /
//     watcherReaper, which now also creates the user dir, with its orphaned-inotifywait reaping / localPluginWatcher
//     inotify hot watch + restart timer), the segmented stream parser
//     (parseScanOutput), ensureUserDir, localPluginIdForPath, the scan →
//     reap → watch → rescan startup chain, the four signals and the
//     destruction stop.
//   CUT (~460 lines) — the shell.json switch and bar-layout machinery
//     (shellConfigProvider/Mutator, setEnabled, findBarLocation, move/put,
//     clone/restore, disabledPlugins). The ledger is the single switch truth;
//     flips route through UnitControlService → `nyxuri on/off` and re-project
//     via StateProjection. This registry is a read-only projection.
//   CUT (deferred with the facades, S1-0 ruling) — trustedCapabilities /
//     stampHostCapabilities; their only consumers are the Plugin*Api facades.
//   RELOCATED — validateManifest / isSafeEntryPoint / entryPointUrl: the same
//     containment invariants live in PluginManifest.js (isSafeRelPath +
//     absolute file:// resolution), one implementation instead of two. The
//     registry adds the root-dependent layer the manifest validator cannot
//     know: third-party ids must be reverse-DNS shaped and can never claim
//     the reserved "shell." / "nyxuri." namespaces or shadow first-party ids.
//   ADAPTED — three scan roots, ids derive from the ROOT (never content):
//     firstPartyDir  <shell>/plugins/<domain>/manifest.toml → "shell.<domain>"
//     pluginsDir     ~/.local/share/nyxuri/plugins/<id>/manifest.toml → the
//                    reverse-DNS id itself (watched live); configRootDir is a
//                    baseline-only claim source, never mounted or watched.
//     JSON manifests → manifest.toml via Toml.parse + Manifest.validate (the
//     S0-2 vocabulary, manifest-schema.md is the field authority). A manifest
//     that fails any check is rejected loudly; the rest of the registry still
//     stands. Entry points resolve to absolute file:// URLs (loader-form.md).
//
// The S0-2 views (units / toggles / settingsRoutes / settingsAnchors /
// actions) are re-derived from the merged records after every scan — every
// S0 consumer keeps its feed, now including third-party rows. Rows carry
// `unitId` (the full ledger key: "shell.<domain>" first-party, the
// reverse-DNS id third-party) beside `id` (the domain: display text and
// first-party slot arbitration).
Singleton {
    id: registry

    // Third-party root: the add verb's landing zone, watched for hot reload.
    readonly property string pluginsDir: Paths.dataHome + "/plugins"
    // Repo root: manifests are content — scanned at startup, never watched.
    readonly property string firstPartyDir: Paths.shareRoot + "/plugins"
    readonly property string configRootDir: {
        const root = String(Paths.shareRoot || "").replace(/\/+$/, "");
        const slash = root.lastIndexOf("/");
        return (slash > 0 ? root.slice(0, slash) : root) + "/plugins";
    }
    readonly property string idPrefix: "shell."

    // { pluginId: record } — validated records from both roots.
    property var installedPlugins: ({})
    property var configRootPlugins: []
    property var failedPlugins: []
    property int registryRevision: 0
    property bool scanning: false
    property bool ready: false

    // S0-2 views (并轨不丢失) — SlotHost, the switch UI, the settings
    // aggregator and the spotlight index all read these.
    // Mount rows (one per ui kind), sorted by (order, id, kind) — SlotHost's model.
    property var units: []
    // One row per plugin, sorted by (order, id) — the switch UI's model.
    property var toggles: []
    // Settings schema: navigable routes and search anchors.
    property var settingsRoutes: []
    property var settingsAnchors: []
    // Searchable fixed actions (the search index's include set).
    property var actions: []
    property var tools: []
    property string _unitsSignature: ""
    // Plugin-owned TOML translations ({ "<lang>": [ "<raw toml>", ... ] }).
    property var pluginI18n: ({})
    property var barWidgets: []
    property var sidebarPanels: []
    property var compositorPlugins: []

    signal pluginsChanged
    signal scanFinished
    signal pluginLoadFailed(string id, string error)
    signal localPluginChanged(string id)

    // ---------------------------------------------------------------- helpers

    // safe leaf name (bare or dotted); reserved namespaces are never third-party.
    function isReverseDns(name) {
        var key = String(name || "");
        if (!key || key !== key.trim())
            return false;
        if (key.indexOf("shell.") === 0 || key.indexOf("nyxuri.") === 0)
            return false;
        if (key.indexOf("/") !== -1 || key.indexOf("\\") !== -1 || key === "." || key === "..")
            return false;
        var labels = key.split(".");
        for (var i = 0; i < labels.length; i++) {
            if (!labels[i] || labels[i].charAt(0) === "-")
                return false;
        }
        return true;
    }

    // ---------------------------------------------------------------- views

    // The S0-2 projection, re-derived from the merged records after every
    // scan. `unitId` is the ledger key the switch plane speaks; `id` (the
    // domain) is what slot arbitration and display labels use.
    function deriveViews(merged) {
        const records = Object.keys(merged).map(id => merged[id]);
        records.sort((a, b) => (a.order - b.order) || (a.id < b.id ? -1 : 1));

        const mountRows = [];
        const toggleRows = [];
        const routes = [];
        const anchors = [];
        const acts = [];
        const toolRows = [];
        const barWidgetRows = [];
        const sidebarPanelRows = [];
        const compositorRows = [];
        for (let i = 0; i < records.length; i++) {
            const record = records[i];
            const isThirdParty = record.dir.indexOf(registry.pluginsDir) === 0;
            const dependencies = Array.isArray(record.dependencies) ? record.dependencies : [];
            const sourceRevision = String(record.sourceRevision || "");
            toggleRows.push({
                unitId: record.id,
                id: record.domain,
                pluginId: record.id,
                label: record.label,
                order: record.order,
                dir: record.dir,
                isThirdParty: isThirdParty,
                kinds: record.kinds,
                category: record.category || "",
                dependencies: dependencies,
                sourceRevision: sourceRevision
            });
            for (let k = 0; k < record.kinds.length; k++) {
                const kind = record.kinds[k];
                if (kind === "config" || kind === "bar-widget" || kind === "sidebar")
                    continue;
                mountRows.push({
                    unitId: record.id,
                    id: record.domain,
                    pluginId: record.id,
                    label: record.label,
                    category: record.category || "",
                    kind: kind,
                    order: record.order,
                entryUrl: record.entryUrls[kind],
                dependencies: dependencies,
                service: kind === "service" ? (record.service || null) : null,
                sourceRevision: sourceRevision
            });
            }
            for (let r = 0; r < record.settingsRoutes.length; r++)
                routes.push(Object.assign({
                    pluginId: record.id,
                    pluginDomain: record.domain,
                    pluginCategory: record.category || ""
                }, record.settingsRoutes[r]));
            for (let a = 0; a < record.settingsAnchors.length; a++)
                anchors.push(Object.assign({
                    pluginId: record.id,
                    pluginDomain: record.domain,
                    pluginCategory: record.category || ""
                }, record.settingsAnchors[a]));
            for (let s = 0; s < record.actions.length; s++)
                acts.push(Object.assign({
                    pluginId: record.id,
                    pluginCategory: record.category || "",
                    pluginDomain: record.domain
                }, record.actions[s]));
            const recordTools = Array.isArray(record.tools) ? record.tools : [];
            for (let t = 0; t < recordTools.length; t++) {
                const tool = recordTools[t];
                if (!tool || typeof tool !== "object")
                    continue;
                toolRows.push({
                    unitId: record.id,
                    pluginId: record.id,
                    action: tool.action,
                    id: tool.id,
                    entry: tool.entry,
                    entryUrl: tool.entryUrl || "",
                    args: Array.isArray(tool.args) ? tool.args : [],
                    label: tool.label || "",
                    description: tool.description || "",
                    available: true,
                    dependencies: dependencies
                });
            }
            const recordBarWidgets = Array.isArray(record.barWidgets) ? record.barWidgets : [];
            for (let w = 0; w < recordBarWidgets.length; w++) {
                const widget = recordBarWidgets[w];
                if (!widget || typeof widget !== "object")
                    continue;
                barWidgetRows.push({
                    unitId: record.id,
                    id: widget.id,
                    pluginId: record.id,
                    label: record.label,
                    order: record.order,
                    dir: record.dir,
                    isThirdParty: isThirdParty,
                    icon: widget.icon,
                    entry: widget.entry || "",
                    entryUrl: widget.entryUrl || "",
                    options: widget.options || "",
                    optionsUrl: widget.optionsUrl || "",
                    orientations: Array.isArray(widget.orientations) ? widget.orientations : ["horizontal"],
                    verticalMode: widget.verticalMode || "",
                    defaults: widget.defaults || {},
                    materialPill: widget.materialPill !== false,
                    palette: widget.palette || "default",
                    singleton: widget.singleton === true,
                    dependencies: dependencies,
                    sourceRevision: sourceRevision
                });
            }
            const recordSidebars = Array.isArray(record.sidebars) && record.sidebars.length > 0
                ? record.sidebars
                : (record.sidebar && typeof record.sidebar === "object" ? [record.sidebar] : []);
            for (let sb = 0; sb < recordSidebars.length; sb++) {
                const panel = recordSidebars[sb];
                if (!panel || typeof panel !== "object")
                    continue;
                sidebarPanelRows.push({
                    id: panel.id,
                    pluginId: record.id,
                    unitId: record.id,
                    pluginDomain: record.domain,
                    label: record.label,
                    icon: panel.icon,
                    side: panel.side,
                    aliases: Array.isArray(panel.aliases) ? panel.aliases : [],
                    width: panel.width,
                    entryUrl: panel.entryUrl || record.entryUrls["sidebar"] || "",
                    dependencies: dependencies,
                    order: record.order,
                    sourceRevision: sourceRevision
                });
            }
            if (record.category === "compositor" && record.compositor) {
                compositorRows.push({
                    unitId: record.id,
                    id: record.domain,
                    domain: record.domain,
                    pluginId: record.id,
                    label: record.label,
                    order: record.order,
                    rules: record.compositor.session,
                    capabilities: Array.isArray(record.compositor.capabilities)
                        ? record.compositor.capabilities : [],
                    dependencies: dependencies
                });
            }
        }
        mountRows.sort((a, b) => (a.order - b.order) || (a.id < b.id ? -1 : 1) || (a.kind < b.kind ? -1 : 1));
        const mountByPlugin = {};
        for (let m = 0; m < mountRows.length; m++) {
            if (mountByPlugin[mountRows[m].pluginId] === undefined)
                mountByPlugin[mountRows[m].pluginId] = mountRows[m];
        }
        const depthMemo = {};
        function mountDepth(pluginId, seen) {
            if (depthMemo[pluginId] !== undefined)
                return depthMemo[pluginId];
            const row = mountByPlugin[pluginId];
            if (!row || seen[pluginId])
                return 0;
            seen[pluginId] = true;
            let depth = 0;
            const deps = Array.isArray(row.dependencies) ? row.dependencies : [];
            for (let d = 0; d < deps.length; d++) {
                const dep = String(deps[d] || "");
                if (mountByPlugin[dep] === undefined)
                    continue;
                depth = Math.max(depth, mountDepth(dep, seen) + 1);
            }
            delete seen[pluginId];
            depthMemo[pluginId] = Math.min(depth, mountRows.length);
            return depthMemo[pluginId];
        }
        for (let md = 0; md < mountRows.length; md++)
            mountRows[md].mountDepth = mountDepth(mountRows[md].pluginId, {});
        mountRows.sort((a, b) => (a.mountDepth - b.mountDepth)
            || (a.order - b.order) || (a.id < b.id ? -1 : 1)
            || (a.kind < b.kind ? -1 : 1));
        routes.sort((a, b) => (a.order - b.order) || (a.id < b.id ? -1 : 1));
        anchors.sort((a, b) => (a.id < b.id ? -1 : 1));
        acts.sort((a, b) => (a.id < b.id ? -1 : 1));
        toolRows.sort((a, b) => (a.action < b.action ? -1 : a.action > b.action ? 1 : (a.pluginId < b.pluginId ? -1 : 1)));
        barWidgetRows.sort((a, b) => (a.order - b.order) || (a.id < b.id ? -1 : 1));
        sidebarPanelRows.sort((a, b) => (a.order - b.order) || (a.id < b.id ? -1 : 1));
        compositorRows.sort((a, b) => (a.order - b.order) || (a.id < b.id ? -1 : 1));

        const unitsSignature = JSON.stringify(mountRows);
        if (unitsSignature !== registry._unitsSignature) {
            registry._unitsSignature = unitsSignature;
            registry.units = mountRows;
        }
        registry.toggles = toggleRows;
        registry.settingsRoutes = routes;
        registry.settingsAnchors = anchors;
        registry.actions = acts;
        registry.tools = toolRows;
        registry.barWidgets = barWidgetRows;
        registry.sidebarPanels = sidebarPanelRows;
        registry.compositorPlugins = compositorRows;
    }

    // ---------------------------------------------------------------- scanning

    function toggleRow(unitId) {
        const rows = registry.toggles || [];
        for (let i = 0; i < rows.length; i++) {
            if (rows[i].unitId === unitId || rows[i].pluginId === unitId)
                return rows[i];
        }
        return null;
    }

    function dependenciesReady(unitId, seen) {
        const row = toggleRow(unitId);
        if (!row)
            return true;
        const guard = seen || {};
        if (guard[unitId])
            return true;
        guard[unitId] = true;
        const deps = Array.isArray(row.dependencies) ? row.dependencies : [];
        for (let d = 0; d < deps.length; d++) {
            const dep = String(deps[d] || "");
            if (!toggleRow(dep))
                continue;
            if (!StateProjection.isEnabledUnit(dep))
                return false;
            if (!dependenciesReady(dep, guard))
                return false;
        }
        return true;
    }

    function parseScanOutput(text) {
        const result = ScanProtocol.run(text, {
            roots: {
                configroot: registry.configRootDir,
                firstparty: registry.firstPartyDir,
                thirdparty: registry.pluginsDir
            },
            idPrefix: registry.idPrefix,
            parseToml: Toml.parse,
            validateManifest: Manifest.validate,
            baselineRecord: Manifest.baselineRecord,
            isReservedThirdPartyDomain: Manifest.isReservedThirdPartyDomain,
            isReverseDns: registry.isReverseDns,
            collectHandlers: ActionHandlers.collect,
            canonicalHandlers: ActionHandlers.canonical,
            validateCandidate: HostContract.validateCandidate,
            validateHandlers: HostContract.validateHandlers
        });
        const warnings = result.warnings || [];
        for (let wi = 0; wi < warnings.length; wi += 1)
            console.warn("PluginRegistry: " + warnings[wi]);
        const failures = result.failed || [];
        for (let fi = 0; fi < failures.length; fi += 1) {
            console.warn("PluginRegistry: plugin " + failures[fi].id + " rejected: " + failures[fi].error);
            registry.pluginLoadFailed(failures[fi].id, failures[fi].error);
        }
        registry.failedPlugins = failures;
        registry.installedPlugins = result.records;
        registry.configRootPlugins = result.configRootPlugins || [];
        registry.pluginI18n = result.pluginI18n || {};
        registry.deriveViews(result.records);
        registry.registryRevision++;
        registry.scanning = false;
        registry.ready = true;
        registry.pluginsChanged();
        registry.scanFinished();
    }

    property string scanError: ""
    property int _scanAttempts: 0
    property bool _scanTimedOut: false

    property Timer scanRetry: Timer {
        interval: 1500
        repeat: false
        onTriggered: registry.rescan()
    }

    property Timer scanHealRetry: Timer {
        interval: 30000
        repeat: true
        running: registry.scanError !== ""
        onTriggered: registry.rescan()
    }

    property Timer scanTimeout: Timer {
        interval: 30000
        repeat: false
        onTriggered: {
            if (!scanProcess.running)
                return;
            registry._scanTimedOut = true;
            scanProcess.running = false;
            registry.scanning = false;
            console.warn("PluginRegistry: manifest scan timed out; retaining previous registry");
            if (registry._scanAttempts < 3) {
                registry._scanAttempts += 1;
                registry.scanRetry.restart();
            } else {
                registry.scanError = I18n.tr("Unable to scan plugins");
            }
        }
    }

    property Process scanProcess: Process {
        onExited: function (exitCode) {
            scanTimeout.stop();
            registry.scanning = false;
            if (registry._scanTimedOut) {
                registry._scanTimedOut = false;
                return;
            }
            if (exitCode !== 0) {
                const detail = String(scanStderr.text || "").trim();
                console.warn("PluginRegistry: manifest scan failed with exit " + exitCode + (detail !== "" ? ": " + detail.split("\n").pop() : ""));
                if (registry._scanAttempts < 3) {
                    registry._scanAttempts += 1;
                    registry.scanRetry.restart();
                } else {
                    registry.scanError = detail.split("\n").pop() || I18n.tr("Unable to scan plugins");
                }
                return;
            }
            registry._scanAttempts = 0;
            registry.scanError = "";
            registry.parseScanOutput(scanStdout.text || "");
        }
        stdout: StdioCollector {
            id: scanStdout
            waitForEnd: true
        }
        stderr: StdioCollector {
            id: scanStderr
        }
    }

    // Quickshell does not take its Process children with it when it stops, so
    // every shell restart leaves this watcher running, reparented to init
    // (63 of them on one long-lived machine). Before starting our own, stop
    // any plugin watcher whose parent is no longer a shell; a live shell's
    // watcher — parented to it — is left alone. The [i] keeps this script's
    // own command line from matching its search.
    property Process watcherReaper: Process {
        onExited: {
            localPluginWatcher.running = true;
        }
    }

    function reapOrphanedPluginWatchers() {
        watcherReaper.command = ["bash", "-c", "mkdir -p \"$1\" 2>/dev/null; for p in $(pgrep -f '[i]notifywait -m -r -q -e close_write,create,delete,move' || true); do " + "tr '\\0' '\\n' < \"/proc/$p/cmdline\" 2>/dev/null | grep -Fxq \"$1\" || continue; " + "parent=$(ps -o ppid= -p \"$p\" 2>/dev/null | tr -d ' '); " + "[[ $parent =~ ^[0-9]+$ ]] || continue; " + "case \"$(ps -o comm= -p \"$parent\" 2>/dev/null)\" in quickshell|qs|qs-rs) ;; *) kill \"$p\" 2>/dev/null || true ;; esac; " + "done; true", "watcher-reaper", registry.pluginsDir];
        watcherReaper.running = true;
    }

    // A graceful stop takes the watcher with it; the reaper above covers the
    // stops that never run this (a killed or crashed shell).
    // Only the third-party root is a live feed; repo manifests change with
    // the shell itself, not under a running session.
    property Process localPluginWatcher: Process {
        property bool watcherStarted: false
        property int watcherRestartAttempts: 0
        property bool watcherUnavailableReported: false
        command: ["inotifywait", "-m", "-r", "-q", "-e", "close_write,create,delete,move", "--format", "%w%f", registry.pluginsDir]
        stdout: SplitParser {
            onRead: function (path) {
                var pluginId = registry.localPluginIdForPath(path);
                if (pluginId) {
                    registry.localPluginChanged(pluginId);
                    registry.localPluginReload.restart();
                }
            }
        }
        onStarted: watcherStarted = true
        onExited: (exitCode, exitStatus) => {
            // A missing optional inotifywait must not become a permanent
            // one-second spawn loop. A healthy monitor normally stays alive;
            // retry only after a real monitor has started and cap repeated
            // failures so a broken optional dependency cannot churn forever.
            if (watcherStarted && watcherRestartAttempts < 3) {
                watcherRestartAttempts += 1;
                localPluginWatcherRestart.restart();
            } else {
                console.warn("PluginRegistry: plugin watcher unavailable (exit " + exitCode + ")");
            }
        }
        onRunningChanged: {
            if (running || watcherStarted || watcherUnavailableReported)
                return;
            Qt.callLater(() => {
                if (running || watcherStarted || watcherUnavailableReported)
                    return;
                watcherUnavailableReported = true;
                console.warn("PluginRegistry: plugin watcher could not be started; third-party manifest changes are not watched");
            });
        }
    }

    property Timer localPluginWatcherRestart: Timer {
        interval: 1000
        onTriggered: {
            if (!localPluginWatcher.running)
                localPluginWatcher.running = true;
        }
    }

    // A burst of inotify events (a clone checkout, a manifest edit)
    // coalesces into one rescan. Omarchy wired this host-side (its shell.qml
    // injection factory, deferred here with the facades), so the heart owns
    // the connection itself.
    property Timer localPluginReload: Timer {
        interval: 150
        onTriggered: registry.rescan()
    }

    function rescan() {
        if (scanning)
            return;
        registry._scanTimedOut = false;
        scanning = true;
        // $0 = config root, $1 = first-party dir, $2 = third-party dir. The
        // scan script emits hex-framed records (manifest, inventory, i18n,
        // source) so manifest text can never forge a frame; config-root
        // manifests feed the Host Contract baseline only.
        scanProcess.command = ["bash", Paths.scriptsDir + "/system/plugin-scan.sh", registry.configRootDir, registry.firstPartyDir, registry.pluginsDir, "*/i18n/*.toml"];
        scanProcess.running = true;
        scanTimeout.restart();
    }

    function ensureUserDir() {
        // One reaper script now also creates the user dir, and the first scan
        // no longer waits behind it: the first-party scan is the critical path.
        registry.reapOrphanedPluginWatchers();
        registry.rescan();
    }

    function localPluginIdForPath(filePath) {
        var base = pluginsDir.replace(/\/$/, "") + "/";
        var path = String(filePath || "").trim();
        if (path.indexOf(base) !== 0)
            return "";

        var relative = path.slice(base.length);
        // Hidden entries are not plugins: clone staging dirs, remove backups.
        if (relative.indexOf(".") === 0)
            return "";
        if (relative.indexOf("/.git/") !== -1 || relative.endsWith("/.git"))
            return "";

        var slash = relative.indexOf("/");
        return slash === -1 ? relative : relative.slice(0, slash);
    }

    Component.onCompleted: ensureUserDir()

    Component.onDestruction: {
        scanTimeout.stop();
        scanProcess.running = false;
        watcherReaper.running = false;
        localPluginWatcherRestart.stop();
        localPluginReload.stop();
        localPluginWatcher.running = false;
    }
}
