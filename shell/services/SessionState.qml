pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../commons/Toml.js" as Toml
import "config/ConfigLayerEngine.js" as LayerEngine

// SessionState — ephemeral runtime and UI state (~/.local/state/nyxuri/session.toml).
// Separated from user config (config.toml) and GUI config overrides (overrides.toml)
// so toggling DND, inhibiting idle, dragging dashboard cards, or picking recent
// wallpaper colors never pollutes declarative dotfiles or triggers config reloads.
Singleton {
    id: root

    readonly property string filePath: Paths.stateHome + "/session.toml"

    property bool storeReady: false
    property bool degraded: false
    property string lastError: ""

    property bool dndEnabled: false
    property bool idleInhibited: false
    property bool controlPlaneResourceSampling: false
    property var recentWallpaperColors: []
    property var drawerGridLayout: ({})
    property var systemCards: ({})

    property bool _loading: false
    property bool _savePending: false
    property bool _writeInFlight: false
    property string _lastWrittenText: ""

    signal stateLoaded

    function _normalizedColors(raw) {
        if (!Array.isArray(raw))
            return [];
        const out = [];
        for (let i = 0; i < raw.length && out.length < 5; ++i) {
            const c = String(raw[i] || "").trim().toLowerCase();
            if (/^#([0-9a-f]{6}|[0-9a-f]{8})$/.test(c) && out.indexOf(c) === -1)
                out.push(c);
        }
        return out;
    }

    function _applyObject(parsed) {
        const src = LayerEngine.isPlainObject(parsed) ? parsed : {};
        const dnd = LayerEngine.isPlainObject(src.dnd) ? src.dnd : {};
        const idle = LayerEngine.isPlainObject(src.idle) ? src.idle : {};
        const debug = LayerEngine.isPlainObject(src.debug) ? src.debug : {};
        const wallpaper = LayerEngine.isPlainObject(src.wallpaper) ? src.wallpaper : {};
        const dashboard = LayerEngine.isPlainObject(src.dashboard) ? src.dashboard : {};

        root._loading = true;
        if (typeof dnd.enabled === "boolean")
            root.dndEnabled = dnd.enabled;
        if (typeof idle.inhibited === "boolean")
            root.idleInhibited = idle.inhibited;
        if (typeof debug.controlPlaneResourceSampling === "boolean")
            root.controlPlaneResourceSampling = debug.controlPlaneResourceSampling;
        if (Array.isArray(wallpaper.recentColors))
            root.recentWallpaperColors = root._normalizedColors(wallpaper.recentColors);
        if (LayerEngine.isPlainObject(dashboard.drawerGridLayout))
            root.drawerGridLayout = LayerEngine.cloneValue(dashboard.drawerGridLayout);
        if (LayerEngine.isPlainObject(dashboard.systemCards))
            root.systemCards = LayerEngine.cloneValue(dashboard.systemCards);
        root._loading = false;
    }

    function _toObject() {
        const out = {};
        if (root.dndEnabled)
            out.dnd = {
                enabled: true
            };
        if (root.idleInhibited)
            out.idle = {
                inhibited: true
            };
        if (root.controlPlaneResourceSampling)
            out.debug = {
                controlPlaneResourceSampling: true
            };
        if (Array.isArray(root.recentWallpaperColors) && root.recentWallpaperColors.length > 0)
            out.wallpaper = {
                recentColors: root.recentWallpaperColors.slice()
            };
        const hasDrawer = LayerEngine.isPlainObject(root.drawerGridLayout) && Object.keys(root.drawerGridLayout).length > 0;
        const hasCards = LayerEngine.isPlainObject(root.systemCards) && Object.keys(root.systemCards).length > 0;
        if (hasDrawer || hasCards) {
            out.dashboard = {};
            if (hasDrawer)
                out.dashboard.drawerGridLayout = LayerEngine.cloneValue(root.drawerGridLayout);
            if (hasCards)
                out.dashboard.systemCards = LayerEngine.cloneValue(root.systemCards);
        }
        return out;
    }

    function setDndEnabled(value) {
        const next = !!value;
        if (root.dndEnabled === next)
            return;
        root.dndEnabled = next;
        root.requestSave();
    }

    function setIdleInhibited(value) {
        const next = !!value;
        if (root.idleInhibited === next)
            return;
        root.idleInhibited = next;
        root.requestSave();
    }

    function setControlPlaneResourceSampling(value) {
        const next = value === true;
        if (root.controlPlaneResourceSampling === next)
            return;
        root.controlPlaneResourceSampling = next;
        root.requestSave();
    }

    function pushRecentWallpaperColor(hex) {
        const seed = String(hex || "").trim().toLowerCase();
        if (!/^#([0-9a-f]{6}|[0-9a-f]{8})$/.test(seed))
            return root.recentWallpaperColors;
        const next = root._normalizedColors([seed].concat(root.recentWallpaperColors));
        if (!LayerEngine.deepEqual(root.recentWallpaperColors, next)) {
            root.recentWallpaperColors = next;
            root.requestSave();
        }
        return next;
    }

    function setCardLayouts(cards, layout) {
        let changed = false;
        if (cards !== undefined) {
            const nextCards = LayerEngine.cloneValue(LayerEngine.isPlainObject(cards) ? cards : {});
            if (!LayerEngine.deepEqual(root.systemCards, nextCards)) {
                root.systemCards = nextCards;
                changed = true;
            }
        }
        if (layout !== undefined) {
            const nextLayout = LayerEngine.cloneValue(LayerEngine.isPlainObject(layout) ? layout : {});
            if (!LayerEngine.deepEqual(root.drawerGridLayout, nextLayout)) {
                root.drawerGridLayout = nextLayout;
                changed = true;
            }
        }
        if (changed)
            root.requestSave();
    }

    // One-time absorption of volatile keys found in legacy config.toml files.
    function absorbLegacyState(legacyRaw) {
        if (!LayerEngine.isPlainObject(legacyRaw))
            return;
        const idle = LayerEngine.isPlainObject(legacyRaw.idle) ? legacyRaw.idle : {};
        const prefs = LayerEngine.isPlainObject(legacyRaw.preferences) ? legacyRaw.preferences : {};
        const wallpaper = LayerEngine.isPlainObject(legacyRaw.wallpaper) ? legacyRaw.wallpaper : {};

        let changed = false;
        if (typeof prefs.dndEnabled === "boolean" && prefs.dndEnabled && !root.dndEnabled) {
            root.dndEnabled = true;
            changed = true;
        }
        if (typeof idle.inhibited === "boolean" && idle.inhibited && !root.idleInhibited) {
            root.idleInhibited = true;
            changed = true;
        }
        if (typeof prefs.controlPlaneResourceSampling === "boolean" && prefs.controlPlaneResourceSampling && !root.controlPlaneResourceSampling) {
            root.controlPlaneResourceSampling = true;
            changed = true;
        }
        if (Array.isArray(wallpaper.recentColors) && wallpaper.recentColors.length > 0 && root.recentWallpaperColors.length === 0) {
            root.recentWallpaperColors = root._normalizedColors(wallpaper.recentColors);
            changed = true;
        }
        if (LayerEngine.isPlainObject(prefs.drawerGridLayout) && Object.keys(prefs.drawerGridLayout).length > 0 && Object.keys(root.drawerGridLayout).length === 0) {
            root.drawerGridLayout = LayerEngine.cloneValue(prefs.drawerGridLayout);
            changed = true;
        }
        if (LayerEngine.isPlainObject(prefs.systemCards) && Object.keys(prefs.systemCards).length > 0 && Object.keys(root.systemCards).length === 0) {
            root.systemCards = LayerEngine.cloneValue(prefs.systemCards);
            changed = true;
        }
        if (changed)
            root.requestSave();
    }

    function requestSave() {
        if (root.degraded)
            return;
        if (!root.storeReady || root._loading) {
            root._savePending = true;
            return;
        }
        saveDebounce.restart();
    }

    function saveNow() {
        if (root.degraded) {
            root._savePending = false;
            return;
        }
        if (!root.storeReady || root._loading) {
            root._savePending = true;
            return;
        }
        root._savePending = false;
        try {
            const payload = root._toObject();
            const body = Object.keys(payload).length > 0 ? Toml.stringify(payload) : "";
            const text = "# Nyxuri Shell Session State (managed automatically)\n\n" + body;
            root._lastWrittenText = text;
            root._writeInFlight = true;
            writeGuard.restart();
            sessionFile.setText(text);
        } catch (e) {
            root._writeInFlight = false;
            root.lastError = String(e);
            console.warn("[SessionState] save failed:", e);
        }
    }

    Timer {
        id: saveDebounce
        interval: 80
        repeat: false
        onTriggered: root.saveNow()
    }

    Timer {
        id: reloadDebounce
        interval: 80
        repeat: false
        onTriggered: {
            if (!root._writeInFlight)
                sessionFile.reload();
        }
    }

    Timer {
        id: writeGuard
        interval: 250
        repeat: false
        onTriggered: root._writeInFlight = false
    }

    FileView {
        id: sessionFile

        path: root.filePath
        watchChanges: true
        blockLoading: true
        blockWrites: true
        atomicWrites: true
        onFileChanged: {
            if (!root._writeInFlight)
                reloadDebounce.restart();
        }
        onLoaded: {
            const rawText = sessionFile.text();
            if (root._writeInFlight && rawText === root._lastWrittenText) {
                root._writeInFlight = false;
                return;
            }
            root._writeInFlight = false;
            try {
                const trimmed = rawText.trim();
                const parsed = trimmed === "" ? {} : Toml.parse(trimmed);
                root._applyObject(parsed);
                root.lastError = "";
                root.degraded = false;
            } catch (error) {
                root.degraded = true;
                root.lastError = String(error);
                console.warn("[SessionState] parse error; leaving existing session state untouched:", error);
                root.storeReady = true;
                return;
            }
            root.storeReady = true;
            root.stateLoaded();
            if (root._savePending)
                root.saveNow();
        }
        onLoadFailed: error => {
            root.storeReady = true;
            if (error === FileViewError.FileNotFound) {
                root.degraded = false;
                root.lastError = "";
                root.stateLoaded();
                if (root._savePending)
                    root.saveNow();
            } else {
                root.degraded = true;
                root.lastError = String(error);
                console.warn("[SessionState] cannot read " + root.filePath + "; refusing to overwrite it:", error);
            }
        }
        onSaveFailed: error => {
            root._writeInFlight = false;
            root.lastError = String(error);
            console.warn("[SessionState] cannot write " + root.filePath + ":", error);
        }
    }

    Component.onCompleted: {
        ShellStartupService.registerQmlResource("SessionState", "fileview", sessionFile);
    }

    Component.onDestruction: {
        saveDebounce.stop();
        reloadDebounce.stop();
        writeGuard.stop();
        ShellStartupService.unregisterQmlResource("SessionState", "fileview", sessionFile);
    }
}
