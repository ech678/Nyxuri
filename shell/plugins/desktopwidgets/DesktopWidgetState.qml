pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import "WidgetCatalog.js" as Catalog

// Persistent store + editor session state for shell.desktopwidgets.
// Persists in Paths.stateHome/desktop-widgets.json (matching TimerState/TodoService)
// so ConfigService / overrides.toml / PersonalizationConfig stay untouched.
// Starts with an empty canvas on first run.
Singleton {
    id: root

    readonly property string stateDir: Paths.stateHome
    readonly property string filePath: stateDir + "/desktop-widgets.json"

    property bool storeReady: false
    property bool ready: false
    property bool loadCorrupt: false
    property string saveError: ""

    // Persisted model
    property var instances: []
    property bool locked: false
    property bool gridSnap: true
    property bool showSnapLines: true
    property bool shadow: true

    // Editor runtime state (never persisted)
    property bool editing: false
    property string editScreen: ""
    property var selectedIds: []
    property string inspectedId: ""
    property bool libraryOpen: false
    property bool keyboardFocus: false

    // Undo / Redo snapshot ring during edit sessions
    readonly property int maxHistory: 20
    property var _undoStack: []
    property var _redoStack: []
    readonly property bool canUndo: _undoStack.length > 0
    readonly property bool canRedo: _redoStack.length > 0

    property int _nextSeq: 1

    function _defaultState() {
        return {
            version: 1,
            instances: [],
            locked: false,
            gridSnap: true,
            showSnapLines: true,
            shadow: true
        };
    }

    function _clone(val) {
        try {
            return JSON.parse(JSON.stringify(val));
        } catch (e) {
            return val;
        }
    }

    function _normalizeInstance(raw, idx) {
        if (!raw || typeof raw !== "object")
            return null;
        const key = String(raw.key || "");
        const def = Catalog.byKey(key);
        if (!def)
            return null;
        const id = String(raw.id || (key + "-" + (idx + 1)));
        const defaults = Catalog.defaultConfigFor(key);
        const mergedCfg = Object.assign({}, defaults, raw.config && typeof raw.config === "object" ? raw.config : {});
        const scale = Number(raw.scale);
        const opacity = Number(raw.opacity);
        const x = Number(raw.x);
        const y = Number(raw.y);
        const z = Number(raw.z);
        return {
            id: id,
            key: key,
            screen: String(raw.screen || "all"),
            x: isFinite(x) ? x : 120,
            y: isFinite(y) ? y : 120,
            z: isFinite(z) ? z : idx,
            scale: isFinite(scale) ? Math.max(0.5, Math.min(2.5, scale)) : 1.0,
            opacity: isFinite(opacity) ? Math.max(0.1, Math.min(1.0, opacity)) : 1.0,
            showBackground: raw.showBackground !== undefined ? !!raw.showBackground : true,
            config: mergedCfg
        };
    }

    function _applyLoadedObject(obj) {
        const src = obj && typeof obj === "object" ? obj : _defaultState();
        const rawList = Array.isArray(src.instances) ? src.instances : [];
        const normalized = [];
        for (let i = 0; i < rawList.length; ++i) {
            const inst = _normalizeInstance(rawList[i], i);
            if (inst)
                normalized.push(inst);
        }
        root.instances = normalized;
        root.locked = src.locked === true;
        root.gridSnap = src.gridSnap !== false;
        root.showSnapLines = src.showSnapLines !== false;
        root.shadow = src.shadow !== false;
        root._syncMonitorLease();
    }

    function _snapshot() {
        return _clone({
            version: 1,
            instances: root.instances,
            locked: root.locked,
            gridSnap: root.gridSnap,
            showSnapLines: root.showSnapLines,
            shadow: root.shadow
        });
    }

    function _scheduleSave() {
        if (!root.storeReady || !root.ready || root.loadCorrupt)
            return;
        saveTimer.restart();
    }

    function _flushSave() {
        saveTimer.stop();
        if (!root.storeReady || !root.ready || root.loadCorrupt)
            return;
        stateFile.setText(JSON.stringify(root._snapshot(), null, 2));
    }

    function _syncMonitorLease() {
        const hasResources = root.instances.some(inst => inst.key === "resources");
        if (hasResources)
            SystemMonitorService.setConsumerModules("desktop-widgets", ["cpu", "memory", "disk"]);
        else
            SystemMonitorService.clearConsumer("desktop-widgets");
    }

    function pushHistory() {
        const snap = _clone(root.instances);
        const next = root._undoStack.concat([snap]);
        if (next.length > root.maxHistory)
            next.shift();
        root._undoStack = next;
        root._redoStack = [];
    }

    function undo() {
        if (root._undoStack.length === 0)
            return false;
        const current = _clone(root.instances);
        const undoCopy = root._undoStack.slice();
        const prev = undoCopy.pop();
        root._undoStack = undoCopy;
        root._redoStack = root._redoStack.concat([current]);
        root.instances = prev;
        root._syncMonitorLease();
        root._scheduleSave();
        return true;
    }

    function redo() {
        if (root._redoStack.length === 0)
            return false;
        const current = _clone(root.instances);
        const redoCopy = root._redoStack.slice();
        const next = redoCopy.pop();
        root._redoStack = redoCopy;
        root._undoStack = root._undoStack.concat([current]);
        root.instances = next;
        root._syncMonitorLease();
        root._scheduleSave();
        return true;
    }

    function instanceById(id) {
        const key = String(id || "");
        for (let i = 0; i < root.instances.length; ++i) {
            if (root.instances[i].id === key)
                return root.instances[i];
        }
        return null;
    }

    function countByKey(key) {
        const k = String(key || "");
        let n = 0;
        for (let i = 0; i < root.instances.length; ++i) {
            if (root.instances[i].key === k)
                n += 1;
        }
        return n;
    }

    function instancesForScreen(screenName) {
        const name = String(screenName || "");
        return root.instances.filter(inst => inst.screen === "all" || inst.screen === "" || inst.screen === name);
    }

    function hasInstancesOnScreen(screenName) {
        return root.instancesForScreen(screenName).length > 0;
    }

    function _generateId(key) {
        const base = String(key || "widget");
        let candidate = base + "-" + Date.now().toString(36) + "-" + (root._nextSeq++);
        while (root.instanceById(candidate) !== null)
            candidate = base + "-" + Date.now().toString(36) + "-" + (root._nextSeq++);
        return candidate;
    }

    function _maxZ() {
        let m = 0;
        for (let i = 0; i < root.instances.length; ++i) {
            if (root.instances[i].z > m)
                m = root.instances[i].z;
        }
        return m;
    }

    function addInstance(key, screenName, x, y) {
        const def = Catalog.byKey(key);
        if (!def)
            return null;
        if (!def.allowMultiple && root.countByKey(key) > 0) {
            const existing = root.instances.find(inst => inst.key === key);
            if (existing) {
                root.selectedIds = [existing.id];
                root.inspectedId = existing.id;
            }
            return existing || null;
        }
        root.pushHistory();
        const count = root.instances.length;
        const posX = (x !== undefined && isFinite(Number(x))) ? Number(x) : (120 + (count % 5) * 36);
        const posY = (y !== undefined && isFinite(Number(y))) ? Number(y) : (120 + (count % 5) * 36);
        const inst = {
            id: root._generateId(key),
            key: key,
            screen: String(screenName || "all"),
            x: posX,
            y: posY,
            z: root._maxZ() + 1,
            scale: 1.0,
            opacity: 1.0,
            showBackground: key !== "customText" && key !== "sticker" && key !== "visualizer",
            config: Catalog.defaultConfigFor(key)
        };
        root.instances = root.instances.concat([inst]);
        root.selectedIds = [inst.id];
        root._syncMonitorLease();
        root._scheduleSave();
        return inst;
    }

    function duplicateInstance(id) {
        const orig = root.instanceById(id);
        if (!orig)
            return null;
        const def = Catalog.byKey(orig.key);
        if (!def || !def.allowMultiple)
            return null;
        root.pushHistory();
        const copy = _clone(orig);
        copy.id = root._generateId(orig.key);
        copy.x = orig.x + 28;
        copy.y = orig.y + 28;
        copy.z = root._maxZ() + 1;
        root.instances = root.instances.concat([copy]);
        root.selectedIds = [copy.id];
        root.inspectedId = copy.id;
        root._syncMonitorLease();
        root._scheduleSave();
        return copy;
    }

    function removeInstances(ids) {
        const idList = Array.isArray(ids) ? ids.map(String) : [String(ids || "")];
        if (idList.length === 0)
            return;
        const next = root.instances.filter(inst => idList.indexOf(inst.id) === -1);
        if (next.length === root.instances.length)
            return;
        root.pushHistory();
        root.instances = next;
        root.selectedIds = root.selectedIds.filter(id => idList.indexOf(id) === -1);
        if (idList.indexOf(root.inspectedId) !== -1)
            root.inspectedId = "";
        root._syncMonitorLease();
        root._scheduleSave();
    }

    function updateInstance(id, patch, recordHistory) {
        const key = String(id || "");
        const idx = root.instances.findIndex(inst => inst.id === key);
        if (idx === -1)
            return;
        if (recordHistory)
            root.pushHistory();
        const next = root.instances.slice();
        const updated = Object.assign({}, next[idx], patch || {});
        if (updated.scale !== undefined)
            updated.scale = Math.max(0.5, Math.min(2.5, Number(updated.scale) || 1.0));
        if (updated.opacity !== undefined)
            updated.opacity = Math.max(0.1, Math.min(1.0, Number(updated.opacity) || 1.0));
        next[idx] = updated;
        root.instances = next;
        root._scheduleSave();
    }

    function updateInstancesBatch(patches, recordHistory) {
        if (!Array.isArray(patches) || patches.length === 0)
            return;
        if (recordHistory)
            root.pushHistory();
        const map = {};
        for (let i = 0; i < patches.length; ++i)
            map[String(patches[i].id)] = patches[i].patch;
        let changed = false;
        const next = root.instances.map(function (inst) {
            if (!map[inst.id])
                return inst;
            changed = true;
            return Object.assign({}, inst, map[inst.id]);
        });
        if (!changed)
            return;
        root.instances = next;
        root._scheduleSave();
    }

    function updateInstanceConfig(id, cfgKey, value, recordHistory) {
        const key = String(id || "");
        const idx = root.instances.findIndex(inst => inst.id === key);
        if (idx === -1)
            return;
        if (recordHistory)
            root.pushHistory();
        const next = root.instances.slice();
        const cfg = Object.assign({}, next[idx].config || {});
        cfg[String(cfgKey)] = value;
        next[idx] = Object.assign({}, next[idx], { config: cfg });
        root.instances = next;
        root._scheduleSave();
    }

    function resetInstanceConfig(id) {
        const inst = root.instanceById(id);
        if (!inst)
            return;
        root.updateInstance(id, {
            config: Catalog.defaultConfigFor(inst.key),
            scale: 1.0,
            opacity: 1.0,
            showBackground: inst.key !== "customText" && inst.key !== "sticker" && inst.key !== "visualizer"
        }, true);
    }

    function bringToFront(id) {
        const inst = root.instanceById(id);
        if (!inst)
            return;
        const top = root._maxZ();
        if (inst.z >= top && top > 0)
            return;
        root.updateInstance(id, { z: top + 1 }, false);
    }

    function resetPositions(screenName) {
        if (root.instances.length === 0)
            return;
        root.pushHistory();
        let i = 0;
        root.instances = root.instances.map(function (inst) {
            if (screenName && inst.screen !== "all" && inst.screen !== screenName)
                return inst;
            const pos = {
                x: 96 + (i % 4) * 288,
                y: 96 + Math.floor(i / 4) * 240,
                scale: 1.0
            };
            i += 1;
            return Object.assign({}, inst, pos);
        });
        root._scheduleSave();
    }

    function setLocked(value) {
        root.locked = !!value;
        root._scheduleSave();
    }

    function setGridSnap(value) {
        root.gridSnap = !!value;
        root._scheduleSave();
    }

    function setShowSnapLines(value) {
        root.showSnapLines = !!value;
        root._scheduleSave();
    }

    function setShadow(value) {
        root.shadow = !!value;
        root._scheduleSave();
    }

    function isSelected(id) {
        return root.selectedIds.indexOf(String(id || "")) !== -1;
    }

    function selectOnly(id) {
        const key = String(id || "");
        root.selectedIds = key === "" ? [] : [key];
        if (root.inspectedId !== "" && root.inspectedId !== key)
            root.inspectedId = "";
    }

    function toggleSelected(id) {
        const key = String(id || "");
        if (key === "")
            return;
        if (root.isSelected(key))
            root.selectedIds = root.selectedIds.filter(x => x !== key);
        else
            root.selectedIds = root.selectedIds.concat([key]);
    }

    function clearSelection() {
        root.selectedIds = [];
        root.inspectedId = "";
    }

    function startEditing(screenName, openLibrary) {
        root.editScreen = String(screenName || "");
        root.libraryOpen = !!openLibrary;
        root.inspectedId = "";
        root.editing = true;
    }

    function stopEditing() {
        root.editing = false;
        root.libraryOpen = false;
        root.inspectedId = "";
        root.selectedIds = [];
        root._undoStack = [];
        root._redoStack = [];
        root._flushSave();
    }

    function toggleEditing(screenName) {
        if (root.editing)
            root.stopEditing();
        else
            root.startEditing(screenName, false);
    }

    Timer {
        id: saveTimer

        interval: 220
        repeat: false
        onTriggered: root._flushSave()
    }

    Process {
        id: ensureStateDir

        command: ["mkdir", "-p", root.stateDir]
        running: true

        onExited: {
            root.storeReady = true;
            stateFile.reload();
        }
    }

    FileView {
        id: stateFile

        path: root.filePath
        blockWrites: true
        atomicWrites: true
        printErrors: false

        onLoaded: {
            try {
                const raw = stateFile.text().trim();
                const parsed = raw.length > 0 ? JSON.parse(raw) : root._defaultState();
                if (!parsed || typeof parsed !== "object" || Array.isArray(parsed))
                    throw new Error("desktop-widgets.json is not an object");
                root._applyLoadedObject(parsed);
                root.loadCorrupt = false;
            } catch (error) {
                console.warn("[DesktopWidgetState] failed to load:", error);
                root._applyLoadedObject(root._defaultState());
                root.loadCorrupt = true;
            }
            root.ready = true;
        }

        onLoadFailed: error => {
            if (!root.storeReady)
                return;
            if (error !== FileViewError.FileNotFound) {
                console.warn("[DesktopWidgetState] failed to open; keeping existing file untouched:", error);
                root.loadCorrupt = true;
                root.ready = true;
                return;
            }
            root.loadCorrupt = false;
            root._applyLoadedObject(root._defaultState());
            root.ready = true;
        }

        onSaved: root.saveError = ""
        onSaveFailed: error => {
            root.saveError = FileViewError.toString(error);
            console.warn("[DesktopWidgetState] failed to save:", root.saveError);
        }
    }

    Component.onDestruction: {
        saveTimer.stop();
        root._flushSave();
        SystemMonitorService.clearConsumer("desktop-widgets");
        if (ensureStateDir)
            ensureStateDir.running = false;
    }
}
