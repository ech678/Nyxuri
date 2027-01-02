pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Headless, zero-UI, demand-gated memory telemetry singleton.
// Monitors /proc/self/status, /proc/self/smaps_rollup, and deleted memfd
// mappings (/proc/self/maps) only when a consumer holds a ServiceRef or calls probe().
Singleton {
    id: root

    property int _refCount: 0
    readonly property bool hasConsumers: root._refCount > 0
    property int _pressureRefCount: 0
    readonly property bool hasPressureWatchers: root._pressureRefCount > 0
    property int sampleIntervalMs: 30000

    property double rssKb: 0
    property double vmHwmKb: 0
    property double rssAnonKb: 0
    property double rssFileKb: 0
    property double rssShmemKb: 0
    property int threadCount: 0
    property double pssKb: 0
    property double pssDirtyKb: 0
    property double anonHugePagesKb: 0
    property double memTotalKb: 0
    property double memAvailableKb: 0
    readonly property bool systemPressureOver: root.memTotalKb > 0
        && root.memAvailableKb > 0
        && root.memAvailableKb < Math.max(768 * 1024, root.memTotalKb * 0.10)
    property int deletedMemfdCount: 0
    property double lastSampledAt: 0
    property bool warningHighRss: false
    property double warningThresholdKb: 512 * 1024

    function acquire() {
        root._refCount += 1;
        if (root._refCount === 1)
            root.probe();
    }

    function release() {
        root._refCount = Math.max(0, root._refCount - 1);
    }

    function acquirePressure() {
        root._pressureRefCount += 1;
        if (root._pressureRefCount === 1) {
            meminfoFile.path = "";
            meminfoFile.path = "/proc/meminfo";
        }
    }

    function releasePressure() {
        root._pressureRefCount = Math.max(0, root._pressureRefCount - 1);
    }

    function probe() {
        statusFile.path = "";
        statusFile.path = "/proc/self/status";
        smapsRollupFile.path = "";
        smapsRollupFile.path = "/proc/self/smaps_rollup";
        mapsFile.path = "";
        mapsFile.path = "/proc/self/maps";
        meminfoFile.path = "";
        meminfoFile.path = "/proc/meminfo";
    }

    function _parseKbField(text, fieldName) {
        const re = new RegExp("^" + fieldName + ":\\s+(\\d+)\\s+kB", "m");
        const match = re.exec(text);
        if (!match)
            return -1;
        const val = Number(match[1]);
        return isFinite(val) && val >= 0 ? val : -1;
    }

    function _parseStatus(text) {
        const raw = String(text || "");
        const rss = root._parseKbField(raw, "VmRSS");
        if (rss >= 0) {
            root.rssKb = rss;
            root.warningHighRss = rss >= root.warningThresholdKb;
            root.lastSampledAt = Date.now();
        }
        const hwm = root._parseKbField(raw, "VmHWM");
        if (hwm >= 0)
            root.vmHwmKb = hwm;
        const anon = root._parseKbField(raw, "RssAnon");
        if (anon >= 0)
            root.rssAnonKb = anon;
        const file = root._parseKbField(raw, "RssFile");
        if (file >= 0)
            root.rssFileKb = file;
        const shmem = root._parseKbField(raw, "RssShmem");
        if (shmem >= 0)
            root.rssShmemKb = shmem;
        const threadsMatch = /^Threads:\s+(\d+)/m.exec(raw);
        if (threadsMatch) {
            const count = Math.round(Number(threadsMatch[1]));
            if (isFinite(count) && count >= 0)
                root.threadCount = count;
        }
    }

    function _parseSmapsRollup(text) {
        const raw = String(text || "");
        const pss = root._parseKbField(raw, "Pss");
        if (pss >= 0)
            root.pssKb = pss;
        const pssDirty = root._parseKbField(raw, "Pss_Dirty");
        if (pssDirty >= 0)
            root.pssDirtyKb = pssDirty;
        const huge = root._parseKbField(raw, "AnonHugePages");
        if (huge >= 0)
            root.anonHugePagesKb = huge;
    }

    function _parseMeminfo(text) {
        const raw = String(text || "");
        const total = root._parseKbField(raw, "MemTotal");
        if (total > 0)
            root.memTotalKb = total;
        const avail = root._parseKbField(raw, "MemAvailable");
        if (avail >= 0)
            root.memAvailableKb = avail;
    }

    function _parseMaps(text) {
        const lines = String(text || "").split("\n");
        let count = 0;
        for (let i = 0; i < lines.length; i += 1) {
            const line = lines[i];
            if (line.indexOf("/memfd:") !== -1 && line.indexOf("(deleted)") !== -1)
                count += 1;
        }
        root.deletedMemfdCount = count;
    }

    Timer {
        id: sampleTimer
        interval: Math.max(5000, root.sampleIntervalMs)
        repeat: true
        running: root.hasConsumers
        onTriggered: root.probe()
    }

    // Lightweight 15s system MemAvailable probe active only while a KeepWarm
    // surface is closed and retained (zero idle timers when nothing is warm).
    Timer {
        id: pressureTimer
        interval: 15000
        repeat: true
        running: root.hasPressureWatchers
        onTriggered: {
            meminfoFile.path = "";
            meminfoFile.path = "/proc/meminfo";
        }
    }

    FileView {
        id: meminfoFile
        path: ""
        preload: false
        printErrors: false
        onLoaded: root._parseMeminfo(text())
    }

    FileView {
        id: statusFile
        path: ""
        preload: false
        printErrors: false
        onLoaded: root._parseStatus(text())
    }

    FileView {
        id: smapsRollupFile
        path: ""
        preload: false
        printErrors: false
        onLoaded: root._parseSmapsRollup(text())
    }

    FileView {
        id: mapsFile
        path: ""
        preload: false
        printErrors: false
        onLoaded: root._parseMaps(text())
    }

    Component.onDestruction: {
        sampleTimer.stop();
        pressureTimer.stop();
    }
}
