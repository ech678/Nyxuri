pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Headless, zero-UI, demand-gated memory telemetry singleton.
// Monitors VmRSS (/proc/self/status) and deleted memfd mappings (/proc/self/maps)
// only when at least one consumer holds a ServiceRef or calls probe().
Singleton {
    id: root

    property int _refCount: 0
    readonly property bool hasConsumers: root._refCount > 0
    property int sampleIntervalMs: 30000

    property double rssKb: 0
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

    function probe() {
        statusFile.path = "";
        statusFile.path = "/proc/self/status";
        mapsFile.path = "";
        mapsFile.path = "/proc/self/maps";
    }

    function _parseStatus(text) {
        const match = /^VmRSS:\s+(\d+)\s+kB/m.exec(String(text || ""));
        if (!match)
            return;
        const kb = Number(match[1]);
        if (isFinite(kb) && kb >= 0) {
            root.rssKb = kb;
            root.warningHighRss = kb >= root.warningThresholdKb;
            root.lastSampledAt = Date.now();
        }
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

    FileView {
        id: statusFile
        path: ""
        preload: false
        printErrors: false
        onLoaded: root._parseStatus(text())
    }

    FileView {
        id: mapsFile
        path: ""
        preload: false
        printErrors: false
        onLoaded: root._parseMaps(text())
    }

    Component.onDestruction: sampleTimer.stop()
}
