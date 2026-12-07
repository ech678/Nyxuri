pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import qs.services
import "../../commons/WallpaperSource.js" as WallpaperSource
import qs.commons.i18n

Singleton {
    id: root

    readonly property string mpvpaperBinary: String(Quickshell.env("NYXURI_MPVPAPER_CMD") || "mpvpaper")
    readonly property bool mpvpaperOverridden: String(Quickshell.env("NYXURI_MPVPAPER_CMD") || "").length > 0

    property bool probeChecked: false
    property bool mpvpaperAvailable: false
    property string lastError: ""
    property var states: ({})

    property var _processes: ({})
    property var _pendingFallback: ({})
    property var _fallbacks: ({})
    property var _animationTicks: ({})

    function reportAnimationFrame(screenName, frame) {
        const name = String(screenName || "");
        if (name.length === 0)
            return;
        const next = {};
        for (const key in root._animationTicks)
            next[key] = root._animationTicks[key] || 0;
        next[name] = (next[name] || 0) + 1;
        root._animationTicks = next;
    }

    readonly property bool enabled: PersonalizationConfig.dynamicWallpaperEnabled
    readonly property string backendPreference: PersonalizationConfig.dynamicWallpaperBackend
    readonly property string backendLabel: root._resolveBackend().label

    signal stateChanged(string screenName)

    function kindOf(path) {
        const local = WallpaperSource.localPath(String(path || ""));
        if (local.length === 0)
            return "empty";
        if (/\.(mp4|webm|mkv|mov|avi|m4v)$/i.test(local))
            return "video";
        if (/\.(gif|webp|apng)$/i.test(local))
            return "animated";
        if (/\.(jpg|jpeg|png|bmp)$/i.test(local))
            return "static";
        return "empty";
    }

    function _resolveBackend() {
        if (root.backendPreference === "static")
            return {
                "mode": "fallback",
                "label": I18n.tr("Static first frame")
            };
        if (root.backendPreference === "auto" || root.backendPreference === "mpvpaper") {
            if (root.mpvpaperAvailable)
                return {
                    "mode": "mpvpaper",
                    "label": "mpvpaper"
                };
            return {
                "mode": "fallback",
                "label": I18n.tr("Static first frame (mpvpaper unavailable)")
            };
        }
        return {
            "mode": "fallback",
            "label": I18n.tr("Static first frame")
        };
    }

    function _setState(name, state) {
        const next = {};
        for (const key in root.states)
            next[key] = root.states[key];
        next[name] = state;
        root.states = next;
        root.stateChanged(name);
    }

    function defaultState() {
        return {
            "kind": "empty",
            "mode": "off",
            "path": "",
            "fallback": "",
            "backend": "",
            "active": false,
            "error": ""
        };
    }

    function stateForScreen(screenName) {
        return root.states[String(screenName || "")] || root.defaultState();
    }

    function fallbackPathForScreen(screenName) {
        const state = root.stateForScreen(screenName);
        return state.mode === "fallback" && String(state.fallback || "").length > 0 ? String(state.fallback) : "";
    }

    function nativeSourceForScreen(screenName) {
        const state = root.stateForScreen(screenName);
        return state.mode === "native" && String(state.path || "").length > 0 ? Paths.fileUrl(String(state.path)) : "";
    }

    function videoActiveForScreen(screenName) {
        const mode = root.stateForScreen(screenName).mode;
        return mode === "mpvpaper" || mode === "fallback";
    }

    function videoSourceForScreen(screenName) {
        return root.stateForScreen(screenName).kind === "video";
    }

    function statusJson() {
        const screens = Quickshell.screens || [];
        const payload = {};
        for (let i = 0; i < screens.length; i += 1) {
            const name = String(screens[i].name || "");
            if (name.length > 0)
                payload[name] = root.stateForScreen(name);
        }
        return JSON.stringify({
            enabled: root.enabled,
            preference: root.backendPreference,
            mpvpaperAvailable: root.mpvpaperAvailable,
            backendLabel: root.backendLabel,
            error: root.lastError,
            animationTicks: root._animationTicks,
            screens: payload
        });
    }

    function stopScreen(screenName) {
        const name = String(screenName || "");
        const process = root._processes[name];
        if (process) {
            process.running = false;
            const next = {};
            for (const key in root._processes) {
                if (key !== name)
                    next[key] = root._processes[key];
            }
            root._processes = next;
            process.destroy();
        }
    }

    function _spawnProcess(screenName, purpose, command) {
        root.stopScreen(screenName);
        const process = processComponent.createObject(root, {
            "screenName": String(screenName),
            "purpose": String(purpose)
        });
        if (!process)
            return null;
        root._processes[String(screenName)] = process;
        process.command = command;
        process.running = true;
        return process;
    }

    function _fallbackPath(screenName) {
        return "/tmp/nyxuri-dynamic-wallpaper-" + String(screenName || "screen").replace(/[^A-Za-z0-9_.-]/g, "_")
                + "-" + String(Date.now()) + ".png";
    }

    function applyScreen(name, path, kind) {
        root.stopScreen(name);
        if (!root.enabled || kind === "empty" || kind === "static") {
            root._setState(name, {
                "kind": kind,
                "mode": "off",
                "path": path,
                "fallback": "",
                "backend": "",
                "active": false,
                "error": ""
            });
            return;
        }
        if (kind === "animated") {
            root._setState(name, {
                "kind": kind,
                "mode": "native",
                "path": path,
                "fallback": "",
                "backend": "native",
                "active": true,
                "error": ""
            });
            return;
        }
        const resolved = root._resolveBackend();
        if (resolved.mode === "mpvpaper") {
            const process = root._spawnProcess(name, "mpvpaper", [root.mpvpaperBinary, "-o", "no-audio loop --no-config", name, path]);
            root._setState(name, {
                "kind": kind,
                "mode": process ? "mpvpaper" : "off",
                "path": path,
                "fallback": "",
                "backend": "mpvpaper",
                "active": process !== null,
                "error": process ? "" : I18n.tr("Unable to start mpvpaper")
            });
            return;
        }
        const target = root._fallbackPath(name);
        const pending = {};
        for (const key in root._pendingFallback)
            pending[key] = root._pendingFallback[key];
        pending[name] = target;
        root._pendingFallback = pending;
        root._spawnProcess(name, "ffmpeg", ["ffmpeg", "-y", "-loglevel", "error", "-i", path, "-frames:v", "1", "-q:v", "3", target]);
        root._setState(name, {
            "kind": kind,
            "mode": "fallback",
            "path": path,
            "fallback": "",
            "backend": "static",
            "active": false,
            "error": ""
        });
    }

    function refresh() {
        const screens = Quickshell.screens || [];
        const seen = ({});
        for (let i = 0; i < screens.length; i += 1) {
            const name = String(screens[i].name || "");
            if (name.length === 0)
                continue;
            seen[name] = true;
            const path = WallpaperSource.localPath(WallpaperService.wallpaperForScreen(name));
            const kind = root.kindOf(path);
            const current = root.stateForScreen(name);
            if (current.path === path && current.kind === kind && root._modeStillValid(current, kind))
                continue;
            root.applyScreen(name, path, kind);
        }
        for (const name in root.states) {
            if (!seen[name]) {
                root.stopScreen(name);
                const next = {};
                for (const key in root.states) {
                    if (key !== name)
                        next[key] = root.states[key];
                }
                root.states = next;
            }
        }
    }

    function _modeStillValid(state, kind) {
        if (!root.enabled || kind === "empty" || kind === "static")
            return state.mode === "off";
        if (kind === "animated")
            return state.mode === "native";
        return state.mode === root._resolveBackend().mode;
    }

    function handleProcessExit(process, exitCode) {
        const name = String(process.screenName || "");
        const purpose = String(process.purpose || "");
        if (root._processes[name] === process) {
            const next = {};
            for (const key in root._processes) {
                if (key !== name)
                    next[key] = root._processes[key];
            }
            root._processes = next;
        }
        if (purpose === "ffmpeg") {
            const current = root.stateForScreen(name);
            const target = String(root._pendingFallback[name] || "");
            if (current.mode !== "fallback" || target.length === 0)
                return;
            const pending = {};
            for (const key in root._pendingFallback) {
                if (key !== name)
                    pending[key] = root._pendingFallback[key];
            }
            root._pendingFallback = pending;
            if (exitCode === 0) {
                let next = {};
                for (const key in root._fallbacks)
                    next[key] = root._fallbacks[key];
                next[name] = target;
                root._fallbacks = next;
                root._setState(name, Object.assign({}, current, {
                    "fallback": target,
                    "active": true,
                    "error": ""
                }));
            } else {
                root._setState(name, Object.assign({}, current, {
                    "active": false,
                    "error": I18n.tr("Unable to decode the video first frame")
                }));
            }
            return;
        }
        if (purpose === "mpvpaper") {
            const current = root.stateForScreen(name);
            if (current.mode !== "mpvpaper")
                return;
            root._setState(name, Object.assign({}, current, {
                "active": false,
                "error": I18n.tr("mpvpaper exited unexpectedly")
            }));
        }
    }

    function probe() {
        root.probeChecked = true;
        if (root.mpvpaperOverridden) {
            root.mpvpaperAvailable = root.mpvpaperBinary.length > 0;
            refreshTimer.restart();
            return;
        }
        probeProcess.command = ["which", root.mpvpaperBinary];
        probeProcess.running = true;
    }

    Component.onCompleted: {
        root.probe();
        refreshTimer.start();
    }

    Component.onDestruction: {
        refreshTimer.stop();
        probeProcess.running = false;
        for (const name in root._processes) {
            const process = root._processes[name];
            if (process) {
                process.running = false;
                process.destroy();
            }
        }
        root._processes = ({});
        for (const name in root._fallbacks) {
            cleanupProcess.command = ["rm", "-f", String(root._fallbacks[name] || "")];
            cleanupProcess.running = true;
        }
        root._fallbacks = ({});
        root._pendingFallback = ({});
    }

    Timer {
        id: refreshTimer

        interval: 1200
        repeat: true
        running: false
        onTriggered: root.refresh()
    }

    Process {
        id: probeProcess
        command: ["which", "mpvpaper"]
        onExited: exitCode => {
            root.mpvpaperAvailable = exitCode === 0;
            refreshTimer.restart();
        }
    }

    Process {
        id: cleanupProcess
        command: ["rm", "-f"]
    }

    Component {
        id: processComponent

        Process {
            property string screenName: ""
            property string purpose: ""
            command: []
            stdinEnabled: false
            onExited: exitCode => root.handleProcessExit(this, exitCode)
        }
    }
}
