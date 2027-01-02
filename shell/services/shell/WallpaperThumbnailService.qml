pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Out-of-process lossless PNG thumbnail cache for wallpaper/file picker grids.
// Stores only path->thumbPath strings (bounded LRU map), zero pixel buffers.
Singleton {
    id: root

    readonly property string cacheDir: Paths.cacheHome + "/thumbs"
    readonly property string scriptPath: Paths.systemScriptsDir + "/wallpaper-thumbs.py"
    readonly property int maxEntries: 512
    readonly property int maxBatchSize: 24

    property int revision: 0
    property var _cache: ({})
    property var _cacheOrder: []
    property var _queued: ({})
    property var _queue: []
    property var _activeKeys: ({})
    property int _activeWidth: 480
    property int _activeHeight: 320
    property string _stdoutBuffer: ""
    property bool _destroying: false

    function _key(path, width, height) {
        return String(path || "") + "|" + width + "x" + height;
    }

    function _remember(key, thumbPath) {
        if (!key || !thumbPath)
            return;
        const next = Object.assign({}, root._cache);
        next[key] = thumbPath;
        const order = root._cacheOrder.filter(entry => entry !== key);
        order.push(key);
        while (order.length > root.maxEntries) {
            const oldest = order.shift();
            delete next[oldest];
        }
        root._cache = next;
        root._cacheOrder = order;
    }

    function thumbnailUrl(path, width, height) {
        const cleanPath = String(path || "").trim();
        if (cleanPath === "")
            return "";
        const w = Math.max(16, Math.round(Number(width) || 480));
        const h = Math.max(16, Math.round(Number(height) || 320));
        const key = root._key(cleanPath, w, h);
        const cached = root._cache[key];
        if (cached)
            return Paths.fileUrl(cached);
        root.request(cleanPath, w, h);
        return "";
    }

    function request(path, width, height) {
        const cleanPath = String(path || "").trim();
        if (cleanPath === "" || root._destroying)
            return;
        const w = Math.max(16, Math.round(Number(width) || 480));
        const h = Math.max(16, Math.round(Number(height) || 320));
        const key = root._key(cleanPath, w, h);
        if (root._cache[key] || root._queued[key] || root._activeKeys[key])
            return;
        root._queued[key] = true;
        root._queue.push({
            "key": key,
            "path": cleanPath,
            "width": w,
            "height": h
        });
        if (!workerProcess.running && !dispatchTimer.running)
            dispatchTimer.restart();
    }

    function requestBatch(paths, width, height) {
        const list = Array.isArray(paths) ? paths : [];
        for (let i = 0; i < list.length; i += 1)
            root.request(list[i], width, height);
    }

    function _dispatchNext() {
        if (root._destroying || workerProcess.running || root._queue.length === 0)
            return;
        const first = root._queue[0];
        const w = first.width;
        const h = first.height;
        const batchPaths = [];
        const remaining = [];
        const activeKeys = ({});
        for (let i = 0; i < root._queue.length; i += 1) {
            const entry = root._queue[i];
            if (batchPaths.length < root.maxBatchSize && entry.width === w && entry.height === h) {
                delete root._queued[entry.key];
                activeKeys[entry.key] = true;
                batchPaths.push(entry.path);
            } else {
                remaining.push(entry);
            }
        }
        root._queue = remaining;
        root._activeKeys = activeKeys;
        root._activeWidth = w;
        root._activeHeight = h;
        root._stdoutBuffer = "";
        workerProcess.command = [
            "python3",
            root.scriptPath,
            "--cache-dir",
            root.cacheDir,
            "--width",
            String(w),
            "--height",
            String(h),
            "--stdin-json"
        ];
        workerProcess.payload = JSON.stringify(batchPaths);
        workerProcess.stdinEnabled = true;
        workerProcess.running = true;
    }

    // Batch-insert an entire worker response in one shallow copy so delegates
    // only re-evaluate once per batch instead of 24x per batch.
    function _handleResult(text) {
        let parsed = null;
        try {
            parsed = JSON.parse(String(text || ""));
        } catch (err) {
            return;
        }
        const items = parsed && parsed.items && typeof parsed.items === "object" ? parsed.items : null;
        if (!items)
            return;
        const keys = Object.keys(items);
        if (keys.length === 0)
            return;
        let next = null;
        let order = null;
        let changed = false;
        for (let i = 0; i < keys.length; i += 1) {
            const src = keys[i];
            const out = String(items[src] || "");
            if (out === "")
                continue;
            const k = root._key(src, root._activeWidth, root._activeHeight);
            if ((next ? next[k] : root._cache[k]) !== out) {
                if (next === null) {
                    next = Object.assign({}, root._cache);
                    order = root._cacheOrder.slice();
                }
                next[k] = out;
                const prevIdx = order.indexOf(k);
                if (prevIdx >= 0)
                    order.splice(prevIdx, 1);
                order.push(k);
                changed = true;
            }
        }
        if (changed && next !== null && order !== null) {
            while (order.length > root.maxEntries) {
                const oldest = order.shift();
                delete next[oldest];
            }
            root._cache = next;
            root._cacheOrder = order;
            root.revision += 1;
        }
    }

    // One-shot low-priority eviction of thumbnail files untouched for >15 days.
    Process {
        id: pruneProcess
        command: ["find", root.cacheDir, "-type", "f", "-name", "*.png", "-mtime", "+15", "-delete"]
    }

    Timer {
        id: pruneTimer
        interval: 45000
        repeat: false
        running: true
        onTriggered: {
            if (!root._destroying && !pruneProcess.running)
                pruneProcess.running = true;
        }
    }

    Timer {
        id: dispatchTimer
        interval: 25
        repeat: false
        onTriggered: root._dispatchNext()
    }

    Process {
        id: workerProcess
        property string payload: ""
        stdinEnabled: false

        onStarted: {
            if (workerProcess.payload !== "") {
                workerProcess.write(workerProcess.payload);
                workerProcess.payload = "";
            }
            workerProcess.stdinEnabled = false;
        }

        stdout: StdioCollector {
            onStreamFinished: root._stdoutBuffer = text
        }

        onExited: exitCode => {
            if (exitCode === 0 && root._stdoutBuffer !== "")
                root._handleResult(root._stdoutBuffer);
            root._activeKeys = ({});
            root._stdoutBuffer = "";
            if (!root._destroying && root._queue.length > 0)
                dispatchTimer.restart();
        }
    }

    Component.onDestruction: {
        root._destroying = true;
        dispatchTimer.stop();
        pruneTimer.stop();
        if (workerProcess.running)
            workerProcess.running = false;
        if (pruneProcess.running)
            pruneProcess.running = false;
        root._queue = [];
        root._queued = ({});
        root._activeKeys = ({});
    }
}
