pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root

    readonly property bool supportedCompositor: CompositorDriver.hasCapability("super-key-a11y")
    readonly property bool revealRequested: {
        const configs = PersonalizationConfig.barConfigs;
        if (!Array.isArray(configs))
            return false;
        for (let i = 0; i < configs.length; i += 1) {
            const axes = configs[i] ? configs[i].axes : null;
            if (axes && axes.superReveal === true)
                return true;
        }
        return false;
    }
    readonly property bool shouldWatch: root.supportedCompositor && root.revealRequested
    readonly property bool active: watcher.running
    readonly property bool ready: root._watcherReady
    property bool _watcherReady: false
    property bool _started: false
    property bool _warned: false
    property bool _dependencyMissing: false
    property bool _destroying: false

    function ensureStarted(): void {
        root._started = true;
        root._syncWatcher();
    }

    function _syncWatcher(): void {
        if (root._destroying)
            return;
        const want = root._started && root.shouldWatch && !root._dependencyMissing;
        if (want && !watcher.running) {
            watcher.running = true;
        } else if (!want && watcher.running) {
            retryTimer.stop();
            watcher.running = false;
            root._resetState();
        }
    }

    function _resetState(): void {
        root._watcherReady = false;
        if (GlobalStates.superDown)
            GlobalStates.superDown = false;
    }

    function _handleLine(line): void {
        const value = String(line || "").trim().toLowerCase();
        if (value === "ready") {
            root._watcherReady = true;
            root._warned = false;
            LogService.debug("super-key", "Held-Super watcher ready");
            return;
        }
        if (value === "down") {
            root._watcherReady = true;
            GlobalStates.superDown = true;
            return;
        }
        if (value === "up") {
            GlobalStates.superDown = false;
        }
    }

    Component.onCompleted: root.ensureStarted()
    Component.onDestruction: {
        root._destroying = true;
        retryTimer.stop();
        watcher.running = false;
        root._resetState();
    }
    onSupportedCompositorChanged: root._syncWatcher()
    onRevealRequestedChanged: root._syncWatcher()

    Process {
        id: watcher

        command: ["python3", Paths.scriptPath("system", "super-key-watch.py")]
        running: false

        onExited: code => {
            root._resetState();
            if (code === 2) {
                root._dependencyMissing = true;
                if (!root._warned) {
                    root._warned = true;
                    LogService.warn("super-key", "Held-Super reveal needs python-gobject (Gio); install it and restart the shell to enable");
                }
                return;
            }
            if (code !== 0 && !root._warned) {
                root._warned = true;
                LogService.warn("super-key", "Held-Super watcher exited (" + code + "); Retrying while the active compositor declares super-key-a11y");
            }
            if (!root._destroying && root._started && root.shouldWatch)
                retryTimer.restart();
        }

        stdout: SplitParser {
            onRead: line => root._handleLine(line)
        }
    }

    Timer {
        id: retryTimer
        interval: 5000
        repeat: false
        onTriggered: root.ensureStarted()
    }
}
