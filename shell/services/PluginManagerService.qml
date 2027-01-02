pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.services.shell
import qs.commons
import qs.commons.i18n

// PluginManagerService — coordinates third-party plugin lifecycle operations
// (add, remove, update, update-all), repository management (list, add, edit,
// remove, enable/disable, refresh, browse), and config resets.
// Views never spawn processes themselves (LIFE008); all operations dispatch
// via parameter arrays to the nyxuri engine CLI (LIFE004).
//
// Two separate Process channels keep read-only JSON queries (`queryProc`,
// lock-free in CLI) from colliding with state-mutating operations (`proc`).
Singleton {
    id: root

    // Mutation channel state
    readonly property bool busy: proc.running
    property string activeOp: ""
    property string targetPluginId: ""
    property string lastOutput: ""
    property string lastError: ""
    property bool _started: false

    // Read-only query channel state
    readonly property bool queryBusy: queryProc.running || _queryQueue.length > 0
    property string activeQuery: ""
    property string queryError: ""
    property bool _queryStarted: false
    property var _queryQueue: []

    // Cached projections populated via JSON queries
    property var repos: []
    property bool officialRepoAvailable: false
    property var catalogEntries: []
    property var catalogErrors: []
    property var installedSources: ({})
    property var updateStatus: ({})
    readonly property int updateCount: {
        let count = 0;
        const map = root.updateStatus || {};
        for (const k in map) {
            if (map[k] && map[k].has_update === true)
                count++;
        }
        return count;
    }

    signal operationFinished(string op, string pluginId, bool success, string message)
    signal catalogChanged
    signal updatesChanged

    // --------------------------------------------------------- plugin actions

    function _stripAnsi(text) {
        return String(text || "").replace(/\u001b\[[0-9;?]*[ -/]*[@-~]/g, "").trim();
    }

    function installPlugin(source, enable, subpath, ref) {
        if (root.busy || !source || String(source).trim() === "")
            return false;
        const src = String(source).trim();
        const sub = subpath ? String(subpath).trim() : "";
        const branch = ref ? String(ref).trim() : "";
        const targetKey = sub.length > 0 ? (src + "#" + sub) : src;
        root._prepare("install", targetKey);
        const args = [Paths.binHome + "/nyxuri", "add", src];
        if (sub.length > 0) {
            args.push("--path");
            args.push(sub);
        }
        if (branch.length > 0) {
            args.push("--ref");
            args.push(branch);
        }
        if (enable === true)
            args.push("--enable");
        proc.command = args;
        proc.running = true;
        watchdog.restart();
        spawnWatch.restart();
        LogService.info("plugins", "dispatch install: " + targetKey);
        return true;
    }

    function updatePlugin(pluginId) {
        if (root.busy || !pluginId)
            return false;
        root._prepare("update", pluginId);
        proc.command = [Paths.binHome + "/nyxuri", "update", pluginId, "-y"];
        proc.running = true;
        watchdog.restart();
        spawnWatch.restart();
        LogService.info("plugins", "dispatch update: " + pluginId);
        return true;
    }

    function updateAllPlugins() {
        if (root.busy)
            return false;
        root._prepare("update-all", "");
        proc.command = [Paths.binHome + "/nyxuri", "update", "--all", "-y"];
        proc.running = true;
        watchdog.restart();
        spawnWatch.restart();
        LogService.info("plugins", "dispatch update-all");
        return true;
    }

    function removePlugin(pluginId) {
        if (root.busy || !pluginId)
            return false;
        root._prepare("remove", pluginId);
        proc.command = [Paths.binHome + "/nyxuri", "remove", pluginId, "-y"];
        proc.running = true;
        watchdog.restart();
        spawnWatch.restart();
        LogService.info("plugins", "dispatch remove: " + pluginId);
        return true;
    }

    function resetPlugin(pluginId, domain) {
        if (root.busy || !pluginId)
            return false;
        PluginSettings.resetPlugin(pluginId);
        root._prepare("reset", pluginId);
        proc.command = [Paths.binHome + "/nyxuri", "use", domain || pluginId, "default"];
        proc.running = true;
        watchdog.restart();
        spawnWatch.restart();
        LogService.info("plugins", "dispatch reset: " + pluginId);
        return true;
    }

    function openPluginDir(dir) {
        if (!dir)
            return false;
        ApplicationService.openUrl(Paths.fileUrl(dir));
        return true;
    }

    // ----------------------------------------------------------- repo actions

    function addRepo(slug, url, name, ref, enabled) {
        const cleanSlug = String(slug || "").trim();
        if (root.busy || !cleanSlug)
            return false;
        root._prepare("repo-add", cleanSlug);
        const args = [Paths.binHome + "/nyxuri", "repo", "add", cleanSlug];
        const cleanUrl = String(url || "").trim();
        if (cleanUrl.length > 0)
            args.push(cleanUrl);
        const cleanName = String(name || "").trim();
        if (cleanName.length > 0) {
            args.push("--name");
            args.push(cleanName);
        }
        const cleanRef = String(ref || "").trim();
        if (cleanRef.length > 0) {
            args.push("--ref");
            args.push(cleanRef);
        }
        if (enabled === false)
            args.push("--disabled");
        proc.command = args;
        proc.running = true;
        watchdog.restart();
        spawnWatch.restart();
        LogService.info("plugins", "dispatch repo-add: " + cleanSlug);
        return true;
    }

    function editRepo(slug, name, url, ref) {
        const cleanSlug = String(slug || "").trim();
        if (root.busy || !cleanSlug)
            return false;
        const args = [Paths.binHome + "/nyxuri", "repo", "edit", cleanSlug];
        let hasChange = false;
        if (name !== undefined && name !== null) {
            args.push("--name");
            args.push(String(name).trim());
            hasChange = true;
        }
        if (url !== undefined && url !== null && String(url).trim().length > 0) {
            args.push("--url");
            args.push(String(url).trim());
            hasChange = true;
        }
        if (ref !== undefined && ref !== null) {
            args.push("--ref");
            args.push(String(ref).trim());
            hasChange = true;
        }
        if (!hasChange)
            return false;
        root._prepare("repo-edit", cleanSlug);
        proc.command = args;
        proc.running = true;
        watchdog.restart();
        spawnWatch.restart();
        LogService.info("plugins", "dispatch repo-edit: " + cleanSlug);
        return true;
    }

    function removeRepo(slug) {
        const cleanSlug = String(slug || "").trim();
        if (root.busy || !cleanSlug)
            return false;
        root._prepare("repo-remove", cleanSlug);
        proc.command = [Paths.binHome + "/nyxuri", "repo", "remove", cleanSlug];
        proc.running = true;
        watchdog.restart();
        spawnWatch.restart();
        LogService.info("plugins", "dispatch repo-remove: " + cleanSlug);
        return true;
    }

    function setRepoEnabled(slug, enabled) {
        const cleanSlug = String(slug || "").trim();
        if (root.busy || !cleanSlug)
            return false;
        const verb = enabled ? "enable" : "disable";
        root._prepare("repo-toggle", cleanSlug);
        proc.command = [Paths.binHome + "/nyxuri", "repo", verb, cleanSlug];
        proc.running = true;
        watchdog.restart();
        spawnWatch.restart();
        LogService.info("plugins", "dispatch repo-" + verb + ": " + cleanSlug);
        return true;
    }

    function refreshRepos(slug, force) {
        if (root.busy)
            return false;
        const cleanSlug = slug ? String(slug).trim() : "";
        root._prepare("repo-refresh", cleanSlug);
        const args = [Paths.binHome + "/nyxuri", "repo", "refresh"];
        if (cleanSlug.length > 0)
            args.push(cleanSlug);
        if (force === true)
            args.push("--force");
        proc.command = args;
        proc.running = true;
        watchdog.restart();
        spawnWatch.restart();
        LogService.info("plugins", "dispatch repo-refresh: " + (cleanSlug || "all"));
        return true;
    }

    // ---------------------------------------------------------- read queries

    function loadRepos() {
        root._enqueueQuery("repos", [Paths.binHome + "/nyxuri", "repo", "list", "--json"]);
    }

    // Strictly offline by default — callers must pass refresh=true explicitly.
    function loadCatalog(refresh, force, repoSlug, query) {
        const args = [Paths.binHome + "/nyxuri", "repo", "browse", "--json"];
        if (query && String(query).trim().length > 0)
            args.push(String(query).trim());
        if (repoSlug && String(repoSlug).trim().length > 0) {
            args.push("--repo");
            args.push(String(repoSlug).trim());
        }
        if (refresh === true)
            args.push("--refresh");
        if (force === true)
            args.push("--force");
        root._enqueueQuery("catalog", args);
    }

    function loadInstalledMetadata() {
        root._enqueueQuery("metadata", [Paths.binHome + "/nyxuri", "list", "--json"]);
    }

    function checkUpdates(pluginId) {
        const args = [Paths.binHome + "/nyxuri", "update", "--check"];
        if (pluginId && String(pluginId).trim().length > 0)
            args.push(String(pluginId).trim());
        args.push("--json");
        root._enqueueQuery("updates", args);
    }

    function _enqueueQuery(kind, command) {
        const queue = root._queryQueue.slice();
        for (let i = queue.length - 1; i >= 0; i--) {
            if (queue[i].kind === kind)
                queue.splice(i, 1);
        }
        queue.push({ kind: kind, command: command });
        root._queryQueue = queue;
        root._drainQueryQueue();
    }

    function _drainQueryQueue() {
        if (queryProc.running || root._queryQueue.length === 0)
            return;
        const queue = root._queryQueue.slice();
        const next = queue.shift();
        root._queryQueue = queue;
        root.activeQuery = next.kind;
        root._queryStarted = false;
        queryProc.command = next.command;
        queryProc.running = true;
        queryWatchdog.restart();
        querySpawnWatch.restart();
    }

    function _finishQuery(code) {
        queryWatchdog.stop();
        querySpawnWatch.stop();
        const kind = root.activeQuery;
        root.activeQuery = "";
        const rawOut = (queryOutCollector.text || "").trim();
        const rawErr = root._stripAnsi(queryErrCollector.text || "");
        if (code !== 0) {
            root.queryError = rawErr || root._stripAnsi(rawOut) || ("Query " + kind + " failed (exit " + code + ")");
            LogService.warn("plugins", root.queryError);
        } else {
            root.queryError = "";
            try {
                const payload = JSON.parse(rawOut || "{}");
                if (kind === "repos") {
                    root.repos = Array.isArray(payload.repos) ? payload.repos : [];
                    root.officialRepoAvailable = payload.official_available === true;
                } else if (kind === "catalog") {
                    root.catalogEntries = Array.isArray(payload.entries) ? payload.entries : [];
                    root.catalogErrors = Array.isArray(payload.errors) ? payload.errors : [];
                    if (payload.official_available !== undefined)
                        root.officialRepoAvailable = payload.official_available === true;
                    root.catalogChanged();
                } else if (kind === "metadata") {
                    const map = {};
                    const items = Array.isArray(payload.plugins) ? payload.plugins : [];
                    for (let i = 0; i < items.length; i++) {
                        if (items[i] && items[i].source)
                            map[items[i].id] = items[i].source;
                    }
                    root.installedSources = map;
                } else if (kind === "updates") {
                    const nextMap = Object.assign({}, root.updateStatus || {});
                    const items = Array.isArray(payload.updates) ? payload.updates : [];
                    if (items.length !== 1) {
                        for (const k in nextMap)
                            delete nextMap[k];
                    }
                    for (let i = 0; i < items.length; i++) {
                        if (items[i] && items[i].id)
                            nextMap[items[i].id] = items[i];
                    }
                    root.updateStatus = nextMap;
                    root.updatesChanged();
                }
            } catch (e) {
                root.queryError = "Invalid JSON response for " + kind + ": " + e;
                LogService.warn("plugins", root.queryError);
            }
        }
        root._drainQueryQueue();
    }

    // ------------------------------------------------------------- internals

    function _prepare(op, pluginId) {
        root.activeOp = op;
        root.targetPluginId = pluginId;
        root.lastOutput = "";
        root.lastError = "";
        root._started = false;
    }

    function _spawnWatchCheck() {
        if (root._started || root.activeOp === "")
            return;
        proc.running = false;
        watchdog.stop();
        const op = root.activeOp;
        const target = root.targetPluginId;
        root.lastError = I18n.tr("The nyxuri command line tool is unavailable");
        LogService.error("plugins", root.lastError);
        root.operationFinished(op, target, false, root.lastError);
        root.activeOp = "";
        root.targetPluginId = "";
    }

    function _finish(code) {
        watchdog.stop();
        spawnWatch.stop();
        if (root.activeOp === "")
            return;
        const stdoutText = root._stripAnsi(outCollector.text || "");
        const stderrText = root._stripAnsi(errCollector.text || "");
        root.lastOutput = stdoutText;
        const op = root.activeOp;
        const target = root.targetPluginId;

        let ok = code === 0;
        if (code !== 0 && op === "reset" && stdoutText.indexOf("没有名为 'default' 的形态") !== -1) {
            root.lastOutput = "Config reset to defaults.";
            ok = true;
        }

        if (!ok) {
            root.lastError = stderrText || stdoutText || ("Operation " + op + " failed (exit " + code + ")");
            LogService.error("plugins", root.lastError);
            root.operationFinished(op, target, false, root.lastError);
        } else {
            root.operationFinished(op, target, true, root.lastOutput);
            LogService.info("plugins", "operation " + op + " succeeded for " + target);
            if (op.indexOf("repo-") === 0) {
                root.loadRepos();
                root.loadCatalog(false);
            } else if (op === "install" || op === "remove" || op === "update" || op === "update-all") {
                root.loadInstalledMetadata();
                root.loadCatalog(false);
                if (op === "update" && target) {
                    const next = Object.assign({}, root.updateStatus || {});
                    delete next[target];
                    root.updateStatus = next;
                    root.updatesChanged();
                } else if (op === "update-all" || op === "remove") {
                    if (op === "update-all")
                        root.updateStatus = {};
                    else if (target) {
                        const next = Object.assign({}, root.updateStatus || {});
                        delete next[target];
                        root.updateStatus = next;
                    }
                    root.updatesChanged();
                }
            }
        }
        root.activeOp = "";
        root.targetPluginId = "";
    }

    Process {
        id: proc

        stdout: StdioCollector {
            id: outCollector
        }
        stderr: StdioCollector {
            id: errCollector
        }
        onStarted: root._started = true
        onExited: (code, status) => root._finish(code)
    }

    Process {
        id: queryProc

        stdout: StdioCollector {
            id: queryOutCollector
        }
        stderr: StdioCollector {
            id: queryErrCollector
        }
        onStarted: root._queryStarted = true
        onExited: (code, status) => root._finishQuery(code)
    }

    Timer {
        id: spawnWatch

        interval: 1500
        repeat: false
        onTriggered: root._spawnWatchCheck()
    }

    Timer {
        id: querySpawnWatch

        interval: 1500
        repeat: false
        onTriggered: {
            if (root._queryStarted || root.activeQuery === "")
                return;
            queryProc.running = false;
            queryWatchdog.stop();
            root.queryError = I18n.tr("The nyxuri command line tool is unavailable");
            root.activeQuery = "";
            root._drainQueryQueue();
        }
    }

    Timer {
        id: watchdog

        interval: 120000
        onTriggered: {
            if (!proc.running)
                return;
            proc.running = false;
            root.lastError = "Plugin operation timed out";
            root.operationFinished(root.activeOp, root.targetPluginId, false, root.lastError);
            root.activeOp = "";
            root.targetPluginId = "";
        }
    }

    Timer {
        id: queryWatchdog

        interval: 120000
        onTriggered: {
            if (!queryProc.running)
                return;
            queryProc.running = false;
            root.queryError = "Plugin query timed out";
            root.activeQuery = "";
            root._drainQueryQueue();
        }
    }

    Component.onDestruction: {
        watchdog.stop();
        spawnWatch.stop();
        queryWatchdog.stop();
        querySpawnWatch.stop();
        proc.running = false;
        queryProc.running = false;
    }
}
