pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import qs.services
import qs.commons.i18n
import "ClipboardParser.js" as ClipboardParser
import "ClipboardState.js" as ClipboardState

Singleton {
    id: root

    readonly property string stateFilePath: Paths.stateHome + "/clipboard.json"
    readonly property string imageCacheDir: Paths.xdgCacheHome + "/nyxuri/clipboard"
    readonly property string undoDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/nyxuri-clipboard-undo"
    readonly property int maxPinLength: 8000

    property int historyLimit: 50
    property bool historyConfigLoaded: false
    property bool historyConfigBusy: false
    property var historyConfigError: null

    property bool loading: false
    property bool actionRunning: false
    property bool inspecting: false
    property bool available: false
    property bool canList: false
    property bool canRestore: false
    property bool canPaste: false
    property string pasteBackend: "none"
    property bool externalWatcherDetected: false
    readonly property bool watcherRunning: externalWatcherDetected || textWatcherProcess.running || imageWatcherProcess.running

    property var dependencies: ({
            cliphist: false,
            wlCopy: false,
            wlPaste: false,
            virtualKeyboard: false,
            wtype: false,
            ydotool: false
        })
    property var capabilities: ({
            inspect: false,
            preview: false,
            mimeRestore: false,
            mimeAwareStore: false,
            autoPaste: false
        })

    property var entries: []
    property var pins: []
    property var detailsById: ({})
    property var error: null
    property var lastActionError: null
    property int lastActionExitCode: -1
    property string lastActionStderr: ""
    property int revision: 0
    property int detailsRevision: 0

    property string lastUndoToken: ""
    property string lastUndoLabel: ""
    property string _undoFilePath: ""

    property bool _hasSetpriv: false
    property bool _probed: false
    property bool _stateLoaded: false
    property bool _selfCopy: false
    property bool _refreshQueued: false
    property int _watcherRestartCount: 0
    property int _maxWatcherRestarts: 5
    property bool _destroying: false

    property var _inspectQueue: []
    property string _priorityInspectId: ""
    property string _inspectId: ""
    property bool _discardInspect: false
    property string _inspectCachePath: ""

    property string _actionName: ""
    property string _actionId: ""
    property string _actionStdinPayload: ""
    property string _pendingPinId: ""
    property string _pendingDeleteId: ""
    property string _pendingDeleteRawLine: ""
    property string _pendingDeleteLabel: ""
    property string _pendingPasteId: ""
    property string _pendingPasteShortcut: ""

    signal restored(string id)
    signal pasteSucceeded(string id)
    signal pasteFailed(string id, string code, string message)
    signal deleted(string id)
    signal cleared
    signal inspected(string id)
    signal inspectFailed(string id, string code, string message)
    signal actionFailed(string action, string id, string code, string message)
    signal pinnedChanged
    signal undone

    function normalizedError(value, fallbackCode, fallbackMessage) {
        return ClipboardState.normalizeError(value, fallbackCode, fallbackMessage, text => I18n.tr(text));
    }

    function _hashText(text) {
        return ClipboardParser.hashText(text);
    }

    function _validEntryId(value) {
        return ClipboardParser.validEntryId(value);
    }

    function _bodyTruncated(rawLine) {
        return ClipboardParser.bodyTruncated(rawLine);
    }

    function _previewKey(text) {
        return ClipboardParser.previewKey(text);
    }

    function _stripBrowserMarkup(text) {
        return ClipboardParser.stripBrowserMarkup(text);
    }

    function _classifyText(rawText) {
        return ClipboardParser.classifyText(rawText);
    }

    function _parseCliphistLine(rawLine, limitPinnedKeys) {
        return ClipboardParser.parseCliphistLine(rawLine, limitPinnedKeys, root.detailsById);
    }

    function _buildPinEntry(pinObj) {
        return ClipboardParser.buildPinEntry(pinObj);
    }

    function _saveState() {
        stateFile.setText(ClipboardState.encodeState(root.historyLimit, root.pins));
    }

    function _syncWatchers() {
        if (root._destroying || !root._probed || !root._stateLoaded)
            return;
        const shouldRun = root.dependencies.cliphist && root.dependencies.wlPaste && !root.externalWatcherDetected;
        if (!shouldRun) {
            if (textWatcherProcess.running)
                textWatcherProcess.running = false;
            if (imageWatcherProcess.running)
                imageWatcherProcess.running = false;
            return;
        }
        const storeScript = Paths.systemScriptsDir + "/clipboard-store.sh";
        const limitStr = String(root.historyLimit);
        const prefix = root._hasSetpriv ? ["setpriv", "--pdeathsig", "TERM"] : [];
        if (!textWatcherProcess.running) {
            textWatcherProcess.command = prefix.concat(["wl-paste", "--type", "text", "--watch", storeScript, "--kind", "text", "--max-items", limitStr]);
            textWatcherProcess.running = true;
        }
        if (!imageWatcherProcess.running) {
            imageWatcherProcess.command = prefix.concat(["wl-paste", "--type", "image", "--watch", storeScript, "--kind", "image", "--max-items", limitStr]);
            imageWatcherProcess.running = true;
        }
    }

    function _restartWatchersForLimit() {
        if (textWatcherProcess.running)
            textWatcherProcess.running = false;
        if (imageWatcherProcess.running)
            imageWatcherProcess.running = false;
        root._watcherRestartCount = 0;
        watcherRestartTimer.restart();
    }

    function loadHistoryConfig() {
        root.historyConfigError = null;
        if (!root._stateLoaded)
            stateFile.reload();
        return true;
    }

    function setHistoryLimit(value) {
        const num = Number(value);
        if (!ClipboardState.validHistoryLimit(num)) {
            root.historyConfigError = root.normalizedError(null, "invalid_clipboard_limit", I18n.tr("History limit must be from 50 to 500 in steps of 50"));
            return false;
        }
        root.historyConfigError = null;
        root.historyLimit = num;
        root._saveState();
        root._restartWatchersForLimit();
        return true;
    }

    function refresh(limit) {
        if (!root.dependencies.cliphist) {
            if (root._probed) {
                root.available = false;
                root.canList = false;
                root.canRestore = false;
                root.entries = [];
                root.error = root.normalizedError(null, "cliphist_unavailable", I18n.tr("cliphist is missing; clipboard history cannot be read"));
                root.revision += 1;
            }
            return false;
        }
        if (listProcess.running) {
            root._refreshQueued = true;
            return false;
        }
        root._refreshQueued = false;
        root.loading = true;
        listProcess.command = ["cliphist", "list"];
        listProcess.running = true;
        return true;
    }

    function _applyListOutput(stdoutText, stderrText, exitCode) {
        root.loading = false;
        const stderrLow = String(stderrText || "").toLowerCase();
        const isEmptyDbFallback = exitCode !== 0 && root.dependencies.cliphist && (stderrLow.indexOf("store something") >= 0 || stderrLow.indexOf("no entries") >= 0);

        if (exitCode !== 0 && !isEmptyDbFallback) {
            root.available = root.dependencies.cliphist;
            root.canList = false;
            root.canRestore = root.dependencies.wlCopy;
            root.entries = [];
            root.error = root.normalizedError({
                code: "cliphist_list_failed",
                message: stderrText
            }, "cliphist_list_failed", I18n.tr("Unable to read clipboard history"));
            root.revision += 1;
            return;
        }

        const pinKeys = ClipboardState.pinKeyEntries(root.pins, root._previewKey);
        const rawLines = ClipboardState.listLines(stdoutText, root.historyLimit);
        const parsed = [];
        for (let i = 0; i < rawLines.length; i++) {
            const line = rawLines[i];
            const entry = root._parseCliphistLine(line, pinKeys);
            if (entry)
                parsed.push(entry);
        }

        root.available = true;
        root.canList = true;
        root.canRestore = root.dependencies.wlCopy;
        root.entries = parsed;
        root.pruneDetails(parsed);
        root.error = null;
        root.revision += 1;
    }

    function pruneDetails(activeEntries) {
        const activeIds = {};
        const source = Array.isArray(activeEntries) ? activeEntries : [];
        for (let i = 0; i < source.length; i++) {
            const id = String(source[i].id || "");
            if (id !== "")
                activeIds[id] = true;
        }
        const current = root.detailsById || {};
        const next = {};
        let changed = false;
        for (const id in current) {
            if (activeIds[id])
                next[id] = current[id];
            else
                changed = true;
        }
        if (!changed)
            return;
        root.detailsById = next;
        root.detailsRevision += 1;
    }

    function findEntry(id) {
        const target = String(id || "");
        if (!target)
            return null;
        if (target.startsWith("pin:")) {
            const pinObj = (root.pins || []).find(p => String(p.id) === target);
            return pinObj ? root._buildPinEntry(pinObj) : null;
        }
        return (root.entries || []).find(e => String(e.id || "") === target) || null;
    }

    function detail(id) {
        const target = String(id || "");
        if (!target)
            return null;
        if (target.startsWith("pin:"))
            return root.findEntry(target);
        return root.detailsById[target] || null;
    }

    function isPinnedEntry(entry) {
        if (!entry)
            return false;
        return !!entry.isPin || !!entry.pinned;
    }

    function restore(id, plainText) {
        const normalizedId = String(id || "");
        if (!normalizedId)
            return false;
        if (normalizedId.startsWith("pin:"))
            return root.restorePin(normalizedId, plainText);
        if (!root.dependencies.wlCopy) {
            const fail = root.normalizedError(null, "wl_copy_unavailable", I18n.tr("wl-copy is missing; clipboard contents cannot be restored"));
            root.lastActionError = fail;
            root.actionFailed("restore", normalizedId, fail.code, fail.message);
            return false;
        }
        if (actionProcess.running || root.actionRunning) {
            const busy = root.normalizedError(null, "clipboard_action_busy", I18n.tr("A clipboard operation is already running"));
            root.actionFailed("restore", normalizedId, busy.code, busy.message);
            return false;
        }
        const copyScript = Paths.systemScriptsDir + "/clipboard-copy.sh";
        const cmd = [copyScript, "--id", normalizedId];
        if (plainText === true)
            cmd.push("--plain");
        if (UiPreferences.clipboardOrderOnUse !== "promote")
            cmd.push("--skip-history");
        root._selfCopy = true;
        selfCopyResetTimer.restart();
        root.actionRunning = true;
        root.lastActionError = null;
        root._actionName = "restore";
        root._actionId = normalizedId;
        root._actionStdinPayload = "";
        actionProcess.stdinEnabled = false;
        actionProcess.command = cmd;
        actionProcess.running = true;
        return true;
    }

    function restorePin(pinId, plainText) {
        const target = String(pinId || "");
        const pinObj = (root.pins || []).find(p => String(p.id) === target);
        if (!pinObj)
            return false;
        if (!root.dependencies.wlCopy) {
            const fail = root.normalizedError(null, "wl_copy_unavailable", I18n.tr("wl-copy is missing; clipboard contents cannot be restored"));
            root.lastActionError = fail;
            root.actionFailed("restore", target, fail.code, fail.message);
            return false;
        }
        if (actionProcess.running || root.actionRunning) {
            const busy = root.normalizedError(null, "clipboard_action_busy", I18n.tr("A clipboard operation is already running"));
            root.actionFailed("restore", target, busy.code, busy.message);
            return false;
        }
        const copyScript = Paths.systemScriptsDir + "/clipboard-copy.sh";
        const cmd = [copyScript, "--skip-history"];
        if (plainText !== false)
            cmd.push("--plain");
        root._selfCopy = true;
        selfCopyResetTimer.restart();
        root.actionRunning = true;
        root.lastActionError = null;
        root._actionName = "restore";
        root._actionId = target;
        root._actionStdinPayload = String(pinObj.text || "");
        actionProcess.stdinEnabled = true;
        actionProcess.command = cmd;
        actionProcess.running = true;
        return true;
    }

    function restoreText(rawText) {
        const payload = String(rawText || "");
        if (!payload || !root.dependencies.wlCopy)
            return false;
        if (actionProcess.running || root.actionRunning)
            return false;
        const copyScript = Paths.systemScriptsDir + "/clipboard-copy.sh";
        root._selfCopy = true;
        selfCopyResetTimer.restart();
        root.actionRunning = true;
        root.lastActionError = null;
        root._actionName = "restore";
        root._actionId = "text";
        root._actionStdinPayload = payload;
        actionProcess.stdinEnabled = true;
        const cmd = [copyScript, "--plain"];
        if (UiPreferences.clipboardOrderOnUse !== "promote")
            cmd.push("--skip-history");
        actionProcess.command = cmd;
        actionProcess.running = true;
        return true;
    }

    function resolvePasteShortcut() {
        const mode = String(UiPreferences.clipboardAutoPasteMode || "auto");
        const win = CompositorDriver.focusedWindow;
        const appId = String(win && (win.appId || win.app_id) || "").toLowerCase();
        return ClipboardState.pasteShortcut(mode, appId);
    }

    function triggerPasteKeystroke(entryId, shortcut) {
        const id = String(entryId || "");
        if (!root.canPaste) {
            const fail = root.normalizedError(null, "clipboard_paste_unavailable", I18n.tr("Wayland virtual keyboard paste is unavailable"));
            root.pasteFailed(id, fail.code, fail.message);
            return false;
        }
        const resolved = String(shortcut || "") || root.resolvePasteShortcut();
        root._pendingPasteId = id;
        root._pendingPasteShortcut = resolved;
        pasteSettleTimer.restart();
        return true;
    }

    function togglePin(id) {
        const target = String(id || "");
        if (!target)
            return false;
        if (target.startsWith("pin:")) {
            root.unpin(target);
            return true;
        }
        const entry = root.findEntry(target);
        if (!entry || entry.payloadKind === "image" || entry.payloadKind === "binary")
            return false;
        if (entry.pinned && entry.pinId) {
            root.unpin(entry.pinId);
            return true;
        }
        return root.pinEntry(target);
    }

    function pinEntry(id) {
        const target = String(id || "");
        if (!target || target.startsWith("pin:"))
            return false;
        const entry = root.findEntry(target);
        if (!entry || entry.payloadKind === "image" || entry.payloadKind === "binary")
            return false;
        if (pinDecodeProcess.running)
            return false;
        root._pendingPinId = target;
        pinDecodeProcess.command = ["cliphist", "decode", target];
        pinDecodeProcess.running = true;
        return true;
    }

    function unpin(pinId) {
        const target = String(pinId || "");
        const nextPins = (root.pins || []).filter(p => String(p.id) !== target);
        if (nextPins.length === (root.pins || []).length)
            return false;
        root.pins = nextPins;
        root._saveState();
        root._recomputeEntryPinFlags();
        root.pinnedChanged();
        root.revision += 1;
        return true;
    }

    function _recomputeEntryPinFlags() {
        root.entries = ClipboardState.recomputePinFlags(root.entries, root.pins, root._previewKey, root._bodyTruncated);
    }

    function deleteEntry(id) {
        const target = String(id || "");
        if (!target)
            return false;
        if (target.startsWith("pin:"))
            return root.unpin(target);
        if (actionProcess.running || deletePrepProcess.running || root.actionRunning) {
            const busy = root.normalizedError(null, "clipboard_action_busy", I18n.tr("A clipboard operation is already running"));
            root.actionFailed("delete", target, busy.code, busy.message);
            return false;
        }
        const entry = root.findEntry(target);
        if (!entry || !entry.rawLine)
            return false;
        root.actionRunning = true;
        root._pendingDeleteId = target;
        root._pendingDeleteRawLine = entry.rawLine;
        root._pendingDeleteLabel = String(entry.preview || "").replace(/\s+/g, " ").trim().slice(0, 32);
        const undoPath = root.undoDir + "/last.bin";
        deletePrepProcess.command = ["python3", Paths.systemScriptsDir + "/clipboard-ops.py", "backup-delete", root.undoDir, target, undoPath];
        deletePrepProcess.running = true;
        return true;
    }

    function _executeDeleteAfterBackup(undoSaved, undoPath) {
        root.actionRunning = true;
        root.lastActionError = null;
        root._actionName = "delete";
        root._actionId = root._pendingDeleteId;
        root._actionStdinPayload = root._pendingDeleteRawLine + "\n";
        root._undoFilePath = undoSaved ? undoPath : "";
        actionProcess.stdinEnabled = true;
        actionProcess.command = ["cliphist", "delete"];
        actionProcess.running = true;
    }

    function undoDelete() {
        if (!root.lastUndoToken || !root._undoFilePath || undoRestoreProcess.running || root.actionRunning || deletePrepProcess.running)
            return false;
        const filePath = root._undoFilePath;
        root.actionRunning = true;
        root.lastActionError = null;
        undoRestoreProcess.command = ["python3", Paths.systemScriptsDir + "/clipboard-ops.py", "undo-delete", root.undoDir, String(root.historyLimit), filePath];
        undoRestoreProcess.running = true;
        return true;
    }

    function clear(keepPinned) {
        if (actionProcess.running || root.actionRunning) {
            const busy = root.normalizedError(null, "clipboard_action_busy", I18n.tr("A clipboard operation is already running"));
            root.actionFailed("clear", "", busy.code, busy.message);
            return false;
        }
        if (keepPinned === false && (root.pins || []).length > 0) {
            root.pins = [];
            root._saveState();
            root.pinnedChanged();
        }
        root.lastUndoToken = "";
        root.lastUndoLabel = "";
        undoExpireTimer.stop();
        root.actionRunning = true;
        root.lastActionError = null;
        root._actionName = "clear";
        root._actionId = "";
        root._actionStdinPayload = "";
        actionProcess.stdinEnabled = false;
        actionProcess.command = ["python3", Paths.systemScriptsDir + "/clipboard-ops.py", "clear", root.imageCacheDir];
        actionProcess.running = true;
        return true;
    }

    function inspect(id, priority, refreshEntry) {
        const normalizedId = String(id || "");
        if (normalizedId === "" || normalizedId.startsWith("pin:"))
            return false;
        if (!refreshEntry && root.detailsById[normalizedId])
            return true;
        if (root._inspectId === normalizedId)
            return true;
        if (priority) {
            root._priorityInspectId = normalizedId;
        } else if (root._inspectQueue.indexOf(normalizedId) < 0) {
            const nextQueue = root._inspectQueue.slice();
            nextQueue.push(normalizedId);
            root._inspectQueue = nextQueue;
        }
        root.startNextInspect();
        return true;
    }

    function releasePriorityInspect(id) {
        if (root._priorityInspectId !== String(id || ""))
            return;
        root._priorityInspectId = "";
        root.inspecting = root._inspectId !== "" || root._priorityInspectId !== "" || root._inspectQueue.length > 0;
    }

    function cancelPendingInspections() {
        root._inspectQueue = [];
        root._priorityInspectId = "";
        root.inspecting = root._inspectId !== "";
    }

    function startNextInspect() {
        if (inspectProcess.running || root._inspectId !== "" || (root._inspectQueue.length === 0 && root._priorityInspectId === ""))
            return;
        const nextQueue = root._inspectQueue.slice();
        root._inspectId = root._priorityInspectId || String(nextQueue.shift());
        root._priorityInspectId = "";
        root._inspectQueue = nextQueue.filter(id => id !== root._inspectId);

        const entry = root.findEntry(root._inspectId);
        if (!entry) {
            root._inspectId = "";
            root.inspecting = root._priorityInspectId !== "" || root._inspectQueue.length > 0;
            Qt.callLater(root.startNextInspect);
            return;
        }

        root._discardInspect = false;
        root.inspecting = true;

        if (entry.payloadKind === "image") {
            const ext = entry.imageExt || "png";
            const cachePath = root.imageCacheDir + "/" + entry.id + "." + ext;
            root._inspectCachePath = cachePath;
            inspectProcess.command = ["python3", Paths.systemScriptsDir + "/clipboard-ops.py", "inspect-image", root.imageCacheDir, entry.id, cachePath];
        } else {
            root._inspectCachePath = "";
            inspectProcess.command = ["cliphist", "decode", entry.id];
        }
        inspectProcess._out = "";
        inspectProcess._err = "";
        inspectProcess._outDone = false;
        inspectProcess._exited = false;
        inspectProcess._code = -1;
        inspectProcess.running = true;
    }

    FileView {
        id: stateFile
        path: root.stateFilePath
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onLoaded: {
            const decoded = ClipboardState.decodeState(stateFile.text());
            if (decoded.valid) {
                if (decoded.limit !== null)
                    root.historyLimit = decoded.limit;
                root.pins = decoded.pins;
            }
            root.historyConfigLoaded = true;
            root._stateLoaded = true;
            root._recomputeEntryPinFlags();
            root._syncWatchers();
            root.revision += 1;
        }
        onLoadFailed: {
            root.historyConfigLoaded = true;
            root._stateLoaded = true;
            root._syncWatchers();
        }
        onSaveFailed: error => console.warn("ClipboardService: failed to save state:", error)
    }

    Connections {
        target: Quickshell
        function onClipboardTextChanged() {
            if (!root._selfCopy && root._probed)
                clipboardDebounceTimer.restart();
        }
    }

    Timer {
        id: clipboardDebounceTimer
        interval: 350
        repeat: false
        onTriggered: root.refresh(root.historyLimit)
    }

    Timer {
        id: selfCopyResetTimer
        interval: 1500
        repeat: false
        onTriggered: root._selfCopy = false
    }

    Timer {
        id: undoExpireTimer
        interval: 5500
        repeat: false
        onTriggered: {
            if (undoRestoreProcess.running) {
                undoExpireTimer.restart();
                return;
            }
            root.lastUndoToken = "";
            root.lastUndoLabel = "";
            root._undoFilePath = "";
        }
    }

    Timer {
        id: watcherRestartTimer
        interval: 2000
        repeat: false
        onTriggered: root._syncWatchers()
    }

    Timer {
        id: pasteSettleTimer
        interval: 45
        repeat: false
        onTriggered: {
            if (root._destroying || !root._pendingPasteShortcut)
                return;
            if (pasteProcess.running)
                pasteProcess.running = false;
            pasteProcess.command = ["python3", Paths.systemScriptsDir + "/clipboard-paste.py", "--shortcut", root._pendingPasteShortcut];
            pasteProcess.running = true;
        }
    }

    Process {
        id: pasteProcess
        property string _err: ""
        onRunningChanged: {
            if (running)
                _err = "";
        }
        stderr: StdioCollector {
            onStreamFinished: pasteProcess._err = this.text
        }
        onExited: exitCode => {
            const id = root._pendingPasteId;
            root._pendingPasteId = "";
            root._pendingPasteShortcut = "";
            if (exitCode === 0) {
                root.pasteSucceeded(id);
            } else {
                const fail = root.normalizedError({
                    message: _err
                }, "clipboard_paste_failed", I18n.tr("Unable to inject paste keystroke into target window"));
                root.lastActionError = fail;
                root.pasteFailed(id, fail.code, fail.message);
            }
        }
    }

    Process {
        id: probeProcess
        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })
        command: ["python3", Paths.systemScriptsDir + "/clipboard-ops.py", "probe", Paths.stateHome, root.imageCacheDir, Paths.systemScriptsDir + "/clipboard-paste.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(this.text || "").split("\n");
                const map = {};
                let pasteProbe = null;
                for (let i = 0; i < lines.length; i++) {
                    const idx = lines[i].indexOf("=");
                    if (idx > 0) {
                        const key = lines[i].slice(0, idx).trim();
                        const val = lines[i].slice(idx + 1).trim();
                        if (key === "pasteJson") {
                            if (val !== "") {
                                try {
                                    pasteProbe = JSON.parse(val);
                                } catch (e) {
                                    pasteProbe = null;
                                }
                            }
                        } else {
                            map[key] = val === "1";
                        }
                    }
                }
                const pasteTools = pasteProbe && pasteProbe.tools ? pasteProbe.tools : {};
                root.dependencies = {
                    cliphist: !!map.cliphist,
                    wlCopy: !!map.wlCopy,
                    wlPaste: !!map.wlPaste,
                    virtualKeyboard: !!pasteTools.virtualKeyboard,
                    wtype: !!pasteTools.wtype,
                    ydotool: !!pasteTools.ydotool
                };
                const ready = root.dependencies.cliphist && root.dependencies.wlCopy && root.dependencies.wlPaste;
                const pasteSupported = !!(pasteProbe && pasteProbe.supported);
                root.canPaste = root.dependencies.wlCopy && pasteSupported;
                root.pasteBackend = pasteProbe && pasteProbe.backend ? String(pasteProbe.backend) : "none";
                root.capabilities = {
                    inspect: ready,
                    preview: ready,
                    mimeRestore: ready,
                    mimeAwareStore: ready,
                    autoPaste: root.canPaste
                };
                root._hasSetpriv = !!map.setpriv;
                root.externalWatcherDetected = !!map.extWatcher;
                root._probed = true;
                root._syncWatchers();
                root.refresh(root.historyLimit);
            }
        }
    }

    Process {
        id: textWatcherProcess
        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })
        onExited: exitCode => {
            if (!root._destroying && !root.externalWatcherDetected && root._watcherRestartCount < root._maxWatcherRestarts) {
                root._watcherRestartCount += 1;
                watcherRestartTimer.restart();
            }
        }
    }

    Process {
        id: imageWatcherProcess
        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })
        onExited: exitCode => {
            if (!root._destroying && !root.externalWatcherDetected && root._watcherRestartCount < root._maxWatcherRestarts) {
                root._watcherRestartCount += 1;
                watcherRestartTimer.restart();
            }
        }
    }

    Process {
        id: listProcess
        property string _out: ""
        property string _err: ""
        property bool _outDone: false
        property bool _exited: false
        property int _code: -1
        property bool _done: false

        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })

        function _tryFinish() {
            if (_done || !_outDone || !_exited)
                return;
            _done = true;
            root._applyListOutput(_out, _err, _code);
            if (root._refreshQueued)
                Qt.callLater(() => root.refresh(root.historyLimit));
        }

        onRunningChanged: {
            if (running) {
                _out = "";
                _err = "";
                _outDone = false;
                _exited = false;
                _code = -1;
                _done = false;
            }
        }
        stdout: StdioCollector {
            onStreamFinished: {
                listProcess._out = this.text;
                listProcess._outDone = true;
                listProcess._tryFinish();
            }
        }
        stderr: StdioCollector {
            onStreamFinished: listProcess._err = this.text
        }
        onExited: exitCode => {
            listProcess._code = exitCode;
            listProcess._exited = true;
            listProcess._tryFinish();
        }
    }

    Timer {
        id: listWatchdog
        interval: 6000
        repeat: false
        running: listProcess.running
        onTriggered: {
            if (!listProcess.running)
                return;
            listProcess._done = true;
            listProcess.running = false;
            root._applyListOutput("", "cliphist list timed out", 1);
            if (root._refreshQueued)
                Qt.callLater(() => root.refresh(root.historyLimit));
        }
    }

    Process {
        id: inspectProcess
        property string _out: ""
        property string _err: ""
        property bool _outDone: false
        property bool _exited: false
        property int _code: -1
        property bool _done: false

        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })

        function _tryFinish() {
            if (_done || !_outDone || !_exited)
                return;
            _done = true;
            const id = root._inspectId;
            const cachePath = root._inspectCachePath;
            const entry = root.findEntry(id);
            if (_code === 0 && entry && !root._discardInspect) {
                if (entry.payloadKind === "image" && cachePath !== "") {
                    const url = Paths.fileUrl(cachePath);
                    const nextDetails = Object.assign({}, root.detailsById);
                    nextDetails[id] = Object.assign({}, entry, {
                        previewUrl: url
                    });
                    root.detailsById = nextDetails;
                    root.detailsRevision += 1;
                    // Update matching entry's previewUrl in place for instant thumbnail binding
                    const nextEntries = root.entries.slice();
                    for (let i = 0; i < nextEntries.length; i++) {
                        if (String(nextEntries[i].id) === id) {
                            nextEntries[i] = Object.assign({}, nextEntries[i], {
                                previewUrl: url
                            });
                            break;
                        }
                    }
                    root.entries = nextEntries;
                    root.inspected(id);
                } else {
                    const fullText = root._stripBrowserMarkup(String(_out || "")).slice(0, 65536);
                    const classified = root._classifyText(fullText);
                    const lines = fullText.replace(/\r\n/g, "\n").split("\n");
                    const words = fullText.trim() === "" ? 0 : fullText.trim().split(/\s+/).length;
                    const nextDetails = Object.assign({}, root.detailsById);
                    nextDetails[id] = Object.assign({}, entry, classified, {
                        preview: fullText.slice(0, 400),
                        searchText: fullText,
                        characterCount: fullText.length,
                        wordCount: words,
                        textLineCount: lines.length,
                        byteSize: fullText.length
                    });
                    root.detailsById = nextDetails;
                    root.detailsRevision += 1;
                    root.inspected(id);
                }
            } else if (id !== "" && !root._discardInspect) {
                const fail = root.normalizedError({
                    message: _err
                }, "clipboard_inspect_failed", I18n.tr("Unable to inspect clipboard entry"));
                root.inspectFailed(id, fail.code, fail.message);
            }
            root._inspectId = "";
            root._inspectCachePath = "";
            root.inspecting = root._priorityInspectId !== "" || root._inspectQueue.length > 0;
            Qt.callLater(root.startNextInspect);
        }

        onRunningChanged: {
            if (!running && (root._priorityInspectId !== "" || root._inspectQueue.length > 0))
                Qt.callLater(root.startNextInspect);
            if (running)
                _done = false;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                inspectProcess._out = this.text;
                inspectProcess._outDone = true;
                inspectProcess._tryFinish();
            }
        }
        stderr: StdioCollector {
            onStreamFinished: inspectProcess._err = this.text
        }
        onExited: exitCode => {
            inspectProcess._code = exitCode;
            inspectProcess._exited = true;
            inspectProcess._tryFinish();
        }
    }

    Timer {
        id: inspectWatchdog
        interval: 7000
        repeat: false
        running: inspectProcess.running
        onTriggered: {
            if (!inspectProcess.running)
                return;
            inspectProcess._err = "cliphist inspect timed out";
            inspectProcess._code = 1;
            inspectProcess._outDone = true;
            inspectProcess._exited = true;
            inspectProcess._tryFinish();
            if (inspectProcess.running)
                inspectProcess.running = false;
        }
    }

    Process {
        id: deletePrepProcess
        property string _err: ""
        property bool _done: false

        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })

        onRunningChanged: {
            if (running) {
                _err = "";
                _done = false;
            }
        }

        stderr: StdioCollector {
            onStreamFinished: deletePrepProcess._err = this.text
        }

        function _fail(message) {
            const id = root._pendingDeleteId;
            root.actionRunning = false;
            const fail = root.normalizedError({
                message: message || deletePrepProcess._err
            }, "clipboard_backup_failed", I18n.tr("Clipboard operation failed"));
            root.lastActionError = fail;
            root.actionFailed("delete", id, fail.code, fail.message);
        }

        onExited: exitCode => {
            if (_done)
                return;
            _done = true;
            if (root._destroying) {
                root.actionRunning = false;
                return;
            }
            if (exitCode !== 0) {
                _fail(deletePrepProcess._err);
                return;
            }
            root._executeDeleteAfterBackup(true, root.undoDir + "/last.bin");
        }
    }

    Timer {
        id: deletePrepWatchdog
        interval: 12000
        repeat: false
        running: deletePrepProcess.running
        onTriggered: {
            if (!deletePrepProcess.running)
                return;
            deletePrepProcess._done = true;
            deletePrepProcess.running = false;
            if (!root._destroying)
                deletePrepProcess._fail("clipboard backup timed out");
        }
    }

    Process {
        id: undoRestoreProcess
        property string _err: ""
        property bool _done: false

        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })

        onRunningChanged: {
            if (running) {
                _err = "";
                _done = false;
            }
        }

        stderr: StdioCollector {
            onStreamFinished: undoRestoreProcess._err = this.text
        }

        function _fail(message) {
            root.actionRunning = false;
            const fail = root.normalizedError({
                message: message || undoRestoreProcess._err
            }, "clipboard_undo_failed", I18n.tr("Clipboard operation failed"));
            root.lastActionError = fail;
            root.actionFailed("undo", "", fail.code, fail.message);
        }

        onExited: exitCode => {
            if (_done)
                return;
            _done = true;
            if (root._destroying) {
                root.actionRunning = false;
                return;
            }
            if (exitCode === 0) {
                root.actionRunning = false;
                undoExpireTimer.stop();
                root.lastUndoToken = "";
                root.lastUndoLabel = "";
                root._undoFilePath = "";
                root.lastActionError = null;
                root.undone();
                root.refresh(root.historyLimit);
                return;
            }
            undoRestoreProcess._fail(undoRestoreProcess._err);
        }
    }

    Timer {
        id: undoRestoreWatchdog
        interval: 12000
        repeat: false
        running: undoRestoreProcess.running
        onTriggered: {
            if (!undoRestoreProcess.running)
                return;
            undoRestoreProcess._done = true;
            undoRestoreProcess.running = false;
            if (!root._destroying)
                undoRestoreProcess._fail("clipboard undo timed out");
        }
    }

    Process {
        id: pinDecodeProcess
        property string _err: ""
        property bool _decoded: false
        property bool _done: false

        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })

        onRunningChanged: {
            if (running) {
                _err = "";
                _decoded = false;
                _done = false;
            }
        }

        stdout: StdioCollector {
            onStreamFinished: {
                const decoded = root._stripBrowserMarkup(String(this.text || "")).slice(0, root.maxPinLength);
                pinDecodeProcess._decoded = decoded.trim().length > 0;
                if (!pinDecodeProcess._decoded)
                    return;
                const pinId = "pin:" + root._hashText(decoded);
                const exists = (root.pins || []).some(p => String(p.id) === pinId || p.text === decoded);
                if (exists)
                    return;
                root.pins = [
                    {
                        id: pinId,
                        text: decoded,
                        pinnedAt: Date.now()
                    }
                ].concat(root.pins || []);
                root._saveState();
                root._recomputeEntryPinFlags();
                root.pinnedChanged();
                root.revision += 1;
            }
        }
        stderr: StdioCollector {
            onStreamFinished: pinDecodeProcess._err = this.text
        }
        function _fail(message) {
            const target = root._pendingPinId;
            root._pendingPinId = "";
            const fail = root.normalizedError({
                message: message || pinDecodeProcess._err
            }, "clipboard_pin_failed", I18n.tr("Clipboard operation failed"));
            root.lastActionError = fail;
            root.actionFailed("pin", target, fail.code, fail.message);
        }
        onExited: exitCode => {
            if (_done)
                return;
            _done = true;
            if (root._destroying)
                return;
            if (exitCode === 0 && pinDecodeProcess._decoded)
                return;
            pinDecodeProcess._fail(pinDecodeProcess._err);
        }
    }

    Timer {
        id: pinDecodeWatchdog
        interval: 8000
        repeat: false
        running: pinDecodeProcess.running
        onTriggered: {
            if (!pinDecodeProcess.running)
                return;
            pinDecodeProcess._done = true;
            pinDecodeProcess.running = false;
            if (!root._destroying)
                pinDecodeProcess._fail("clipboard pin timed out");
        }
    }

    Process {
        id: actionProcess
        property string _err: ""
        property bool _done: false

        environment: ({
                "XDG_CACHE_HOME": Paths.xdgCacheHome
            })

        onRunningChanged: {
            if (running) {
                _err = "";
                _done = false;
                if (stdinEnabled && root._actionStdinPayload !== "") {
                    write(root._actionStdinPayload);
                    stdinEnabled = false;
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: actionProcess._err = this.text
        }
        onExited: exitCode => {
            if (_done)
                return;
            _done = true;
            root._completeAction(exitCode, String(_err || ""));
        }
    }

    Timer {
        id: actionWatchdog
        interval: 12000
        repeat: false
        running: actionProcess.running
        onTriggered: {
            if (!actionProcess.running)
                return;
            actionProcess._err = "clipboard action timed out";
            actionProcess._done = true;
            actionProcess.running = false;
            root._completeAction(1, "clipboard action timed out");
        }
    }

    function _completeAction(exitCode, errText) {
        root.actionRunning = false;
        root.lastActionExitCode = exitCode;
        root.lastActionStderr = String(errText || "").slice(0, 512);
        const act = root._actionName;
        const id = root._actionId;
        if (exitCode !== 0) {
            const code = act === "restore" ? "wl_copy_failed" : (act === "delete" ? "cliphist_delete_failed" : "cliphist_clear_failed");
            const fail = root.normalizedError({
                message: errText
            }, code, I18n.tr("Clipboard operation failed"));
            root.lastActionError = fail;
            root.actionFailed(act, id, fail.code, fail.message);
            return;
        }
        root.lastActionError = null;
        if (act === "restore") {
            root.restored(id);
        } else if (act === "delete") {
            if (root._inspectId === id)
                root._discardInspect = true;
            root.releasePriorityInspect(id);
            root.entries = (root.entries || []).filter(e => String(e.id || "") !== id);
            const nextDetails = Object.assign({}, root.detailsById);
            delete nextDetails[id];
            root.detailsById = nextDetails;
            root.detailsRevision += 1;
            if (root._undoFilePath !== "") {
                root.lastUndoToken = String(Date.now());
                root.lastUndoLabel = root._pendingDeleteLabel;
                undoExpireTimer.restart();
            }
            root.deleted(id);
        } else if (act === "clear") {
            root._discardInspect = true;
            root._inspectQueue = [];
            root._priorityInspectId = "";
            root.entries = [];
            root.detailsById = {};
            root.detailsRevision += 1;
            root.cleared();
        }
    }

    Component.onCompleted: probeProcess.running = true

    Component.onDestruction: {
        root._destroying = true;
        clipboardDebounceTimer.stop();
        selfCopyResetTimer.stop();
        undoExpireTimer.stop();
        watcherRestartTimer.stop();
        pasteSettleTimer.stop();
        if (probeProcess.running)
            probeProcess.running = false;
        if (pasteProcess.running)
            pasteProcess.running = false;
        if (textWatcherProcess.running)
            textWatcherProcess.running = false;
        if (imageWatcherProcess.running)
            imageWatcherProcess.running = false;
        if (listProcess.running)
            listProcess.running = false;
        if (inspectProcess.running)
            inspectProcess.running = false;
        if (actionProcess.running)
            actionProcess.running = false;
        if (deletePrepProcess.running)
            deletePrepProcess.running = false;
        if (undoRestoreProcess.running)
            undoRestoreProcess.running = false;
        if (pinDecodeProcess.running)
            pinDecodeProcess.running = false;
    }
}
