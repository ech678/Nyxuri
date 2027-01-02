pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import qs.services
import qs.commons.i18n
import "ClipboardParser.js" as ClipboardParser
import "ClipboardState.js" as ClipboardState
import "ClipboardHistory.js" as ClipboardHistory
import "ClipboardProbe.js" as ClipboardProbe
import "ClipboardActions.js" as ClipboardActions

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
    readonly property bool watcherRunning: externalWatcherDetected || clipProcesses.watcherActive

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
            root.clipProcesses.stopWatchers();
            return;
        }
        const storeScript = Paths.systemScriptsDir + "/clipboard-store.sh";
        const limitStr = String(root.historyLimit);
        const prefix = root._hasSetpriv ? ["setpriv", "--pdeathsig", "TERM"] : [];
        root.clipProcesses.startTextWatcher(prefix.concat(["wl-paste", "--type", "text", "--watch", storeScript, "--kind", "text", "--max-items", limitStr]));
        root.clipProcesses.startImageWatcher(prefix.concat(["wl-paste", "--type", "image", "--watch", storeScript, "--kind", "image", "--max-items", limitStr]));
    }

    function _restartWatchersForLimit() {
        root.clipProcesses.stopWatchers();
        root._watcherRestartCount = 0;
        watcherRestartTimer.restart();
    }

    function _onWatcherExited() {
        if (!root._destroying && !root.externalWatcherDetected && root._watcherRestartCount < root._maxWatcherRestarts) {
            root._watcherRestartCount += 1;
            watcherRestartTimer.restart();
        }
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

    function ensureProbed() {
        if (root._probed)
            return;
        clipProcesses.startProbe(["python3", Paths.systemScriptsDir + "/clipboard-ops.py", "probe", Paths.stateHome, root.imageCacheDir, Paths.systemScriptsDir + "/clipboard-paste.py"]);
    }

    function refresh(limit) {
        if (!root._probed)
            root.ensureProbed();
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
        if (root.clipProcesses.listRunning) {
            root._refreshQueued = true;
            return false;
        }
        root._refreshQueued = false;
        root.loading = true;
        root.clipProcesses.startList(["cliphist", "list"]);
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

    function _finishList(stdoutText, stderrText, exitCode) {
        root._applyListOutput(stdoutText, stderrText, exitCode);
        if (root._refreshQueued)
            Qt.callLater(() => root.refresh(root.historyLimit));
    }

    function pruneDetails(activeEntries) {
        const result = ClipboardHistory.pruneDetails(root.detailsById, activeEntries);
        if (!result.changed)
            return;
        root.detailsById = result.details;
        root.detailsRevision += 1;
    }

    function findEntry(id) {
        return ClipboardHistory.findEntry(root.entries, root.pins, id, root._buildPinEntry);
    }

    function detail(id) {
        return ClipboardHistory.detailEntry(root.entries, root.pins, root.detailsById, id, root._buildPinEntry);
    }

    function isPinnedEntry(entry) {
        if (!entry)
            return false;
        return !!entry.isPin || !!entry.pinned;
    }

    function _failAction(action, id, code, message) {
        const fail = root.normalizedError(null, code, message);
        root.lastActionError = fail;
        root.actionFailed(action, id, fail.code, fail.message);
        return false;
    }

    function _beginAction(plan) {
        if (plan.selfCopy) {
            root._selfCopy = true;
            selfCopyResetTimer.restart();
        }
        root.actionRunning = true;
        root.lastActionError = null;
        root._actionName = plan.name;
        root._actionId = plan.id;
        root._actionStdinPayload = plan.stdinPayload;
        root.clipProcesses.startAction(plan.command, plan.stdinPayload, plan.stdinEnabled);
    }

    function restore(id, plainText) {
        const normalizedId = String(id || "");
        if (!normalizedId)
            return false;
        if (normalizedId.startsWith("pin:"))
            return root.restorePin(normalizedId, plainText);
        if (!root.dependencies.wlCopy)
            return root._failAction("restore", normalizedId, "wl_copy_unavailable", I18n.tr("wl-copy is missing; clipboard contents cannot be restored"));
        if (root.clipProcesses.actionRunning || root.actionRunning)
            return root._failAction("restore", normalizedId, "clipboard_action_busy", I18n.tr("A clipboard operation is already running"));
        root._beginAction(ClipboardActions.restorePlan(Paths.systemScriptsDir + "/clipboard-copy.sh", normalizedId, plainText === true, UiPreferences.clipboardOrderOnUse !== "promote"));
        return true;
    }

    function restorePin(pinId, plainText) {
        const target = String(pinId || "");
        const pinObj = (root.pins || []).find(p => String(p.id) === target);
        if (!pinObj)
            return false;
        if (!root.dependencies.wlCopy)
            return root._failAction("restore", target, "wl_copy_unavailable", I18n.tr("wl-copy is missing; clipboard contents cannot be restored"));
        if (root.clipProcesses.actionRunning || root.actionRunning)
            return root._failAction("restore", target, "clipboard_action_busy", I18n.tr("A clipboard operation is already running"));
        root._beginAction(ClipboardActions.restorePinPlan(Paths.systemScriptsDir + "/clipboard-copy.sh", target, String(pinObj.text || ""), plainText !== false));
        return true;
    }

    function restoreText(rawText) {
        const payload = String(rawText || "");
        if (!payload || !root.dependencies.wlCopy || root.clipProcesses.actionRunning || root.actionRunning)
            return false;
        root._beginAction(ClipboardActions.restoreTextPlan(Paths.systemScriptsDir + "/clipboard-copy.sh", payload, UiPreferences.clipboardOrderOnUse !== "promote"));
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

    function _finishPaste(exitCode, stderrText) {
        const id = root._pendingPasteId;
        root._pendingPasteId = "";
        root._pendingPasteShortcut = "";
        if (exitCode === 0) {
            root.pasteSucceeded(id);
        } else {
            const fail = root.normalizedError({
                message: stderrText
            }, "clipboard_paste_failed", I18n.tr("Unable to inject paste keystroke into target window"));
            root.lastActionError = fail;
            root.pasteFailed(id, fail.code, fail.message);
        }
    }

    function togglePin(id) {
        const next = ClipboardHistory.togglePinPlan(root.entries, root.pins, id, root._buildPinEntry);
        if (!next)
            return false;
        if (next.action === "unpin")
            return root.unpin(next.id);
        return root.pinEntry(next.id);
    }

    function pinEntry(id) {
        const target = String(id || "");
        if (!ClipboardHistory.canPinEntry(root.entries, root.pins, target, root._buildPinEntry))
            return false;
        if (root.clipProcesses.pinDecodeRunning)
            return false;
        root._pendingPinId = target;
        root.clipProcesses.startPinDecode(["cliphist", "decode", target]);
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

    function _failPinDecode(message) {
        const target = root._pendingPinId;
        root._pendingPinId = "";
        const fail = root.normalizedError({
            message: message || ""
        }, "clipboard_pin_failed", I18n.tr("Clipboard operation failed"));
        root.lastActionError = fail;
        root.actionFailed("pin", target, fail.code, fail.message);
    }

    function _finishPinDecode(stdoutText, stderrText, exitCode) {
        const decoded = root._stripBrowserMarkup(String(stdoutText || "")).slice(0, root.maxPinLength);
        const decodedValid = decoded.trim().length > 0;
        if (decodedValid) {
            const added = ClipboardHistory.addPin(root.pins, decoded, root._hashText);
            if (added.changed) {
                root.pins = added.pins;
                root._saveState();
                root._recomputeEntryPinFlags();
                root.pinnedChanged();
                root.revision += 1;
            }
        }
        if (root._destroying)
            return;
        if (exitCode === 0 && decodedValid)
            return;
        root._failPinDecode(stderrText);
    }

    function _onPinDecodeTimedOut() {
        if (!root._destroying)
            root._failPinDecode("clipboard pin timed out");
    }

    function deleteEntry(id) {
        const target = String(id || "");
        if (!target)
            return false;
        if (target.startsWith("pin:"))
            return root.unpin(target);
        if (root.clipProcesses.actionRunning || root.clipProcesses.deletePrepRunning || root.actionRunning)
            return root._failAction("delete", target, "clipboard_action_busy", I18n.tr("A clipboard operation is already running"));
        const entry = root.findEntry(target);
        if (!entry || !entry.rawLine)
            return false;
        root.actionRunning = true;
        root._pendingDeleteId = target;
        root._pendingDeleteRawLine = entry.rawLine;
        root._pendingDeleteLabel = String(entry.preview || "").replace(/\s+/g, " ").trim().slice(0, 32);
        const undoPath = root.undoDir + "/last.bin";
        root.clipProcesses.startDeletePrep(["python3", Paths.systemScriptsDir + "/clipboard-ops.py", "backup-delete", root.undoDir, target, undoPath]);
        return true;
    }

    function _failDeletePrep(message) {
        const id = root._pendingDeleteId;
        root.actionRunning = false;
        const fail = root.normalizedError({
            message: message || ""
        }, "clipboard_backup_failed", I18n.tr("Clipboard operation failed"));
        root.lastActionError = fail;
        root.actionFailed("delete", id, fail.code, fail.message);
    }

    function _finishDeletePrep(exitCode, stderrText) {
        if (root._destroying) {
            root.actionRunning = false;
            return;
        }
        if (exitCode !== 0) {
            root._failDeletePrep(stderrText);
            return;
        }
        root._executeDeleteAfterBackup(true, root.undoDir + "/last.bin");
    }

    function _onDeletePrepTimedOut() {
        if (!root._destroying)
            root._failDeletePrep("clipboard backup timed out");
    }

    function _executeDeleteAfterBackup(undoSaved, undoPath) {
        root.actionRunning = true;
        root.lastActionError = null;
        root._actionName = "delete";
        root._actionId = root._pendingDeleteId;
        root._actionStdinPayload = root._pendingDeleteRawLine + "\n";
        root._undoFilePath = undoSaved ? undoPath : "";
        root.clipProcesses.startAction(["cliphist", "delete"], root._actionStdinPayload, true);
    }

    function _failUndo(message) {
        root.actionRunning = false;
        const fail = root.normalizedError({
            message: message || ""
        }, "clipboard_undo_failed", I18n.tr("Clipboard operation failed"));
        root.lastActionError = fail;
        root.actionFailed("undo", "", fail.code, fail.message);
    }

    function _finishUndo(exitCode, stderrText) {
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
        root._failUndo(stderrText);
    }

    function _onUndoRestoreTimedOut() {
        if (!root._destroying)
            root._failUndo("clipboard undo timed out");
    }

    function undoDelete() {
        if (!root.lastUndoToken || !root._undoFilePath || root.clipProcesses.undoRestoreRunning || root.actionRunning || root.clipProcesses.deletePrepRunning)
            return false;
        const filePath = root._undoFilePath;
        root.actionRunning = true;
        root.lastActionError = null;
        root.clipProcesses.startUndoRestore(["python3", Paths.systemScriptsDir + "/clipboard-ops.py", "undo-delete", root.undoDir, String(root.historyLimit), filePath]);
        return true;
    }

    function clear(keepPinned) {
        if (root.clipProcesses.actionRunning || root.actionRunning)
            return root._failAction("clear", "", "clipboard_action_busy", I18n.tr("A clipboard operation is already running"));
        if (keepPinned === false && (root.pins || []).length > 0) {
            root.pins = [];
            root._saveState();
            root.pinnedChanged();
        }
        root.lastUndoToken = "";
        root.lastUndoLabel = "";
        undoExpireTimer.stop();
        root._beginAction({
            name: "clear",
            id: "",
            command: ["python3", Paths.systemScriptsDir + "/clipboard-ops.py", "clear", root.imageCacheDir],
            stdinPayload: "",
            stdinEnabled: false,
            selfCopy: false
        });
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
        if (root.clipProcesses.inspectRunning || root._inspectId !== "" || (root._inspectQueue.length === 0 && root._priorityInspectId === ""))
            return;
        const next = ClipboardHistory.nextInspect(root._inspectQueue, root._priorityInspectId, root.findEntry);
        root._inspectQueue = next.queue;
        root._priorityInspectId = "";
        if (!next.entry) {
            root._inspectId = "";
            root.inspecting = root._priorityInspectId !== "" || root._inspectQueue.length > 0;
            Qt.callLater(root.startNextInspect);
            return;
        }
        root._inspectId = next.id;
        root._discardInspect = false;
        root.inspecting = true;
        if (next.entry.payloadKind === "image") {
            const ext = next.entry.imageExt || "png";
            const cachePath = root.imageCacheDir + "/" + next.entry.id + "." + ext;
            root._inspectCachePath = cachePath;
            root.clipProcesses.startInspect(["python3", Paths.systemScriptsDir + "/clipboard-ops.py", "inspect-image", root.imageCacheDir, next.entry.id, cachePath]);
        } else {
            root._inspectCachePath = "";
            root.clipProcesses.startInspect(["cliphist", "decode", next.entry.id]);
        }
    }

    function _finishInspect(stdoutText, stderrText, exitCode) {
        const id = root._inspectId;
        const entry = root.findEntry(id);
        const result = ClipboardHistory.inspectResult({
            id: id,
            entry: entry,
            stdoutText: stdoutText,
            exitCode: exitCode,
            cachePath: root._inspectCachePath,
            fileUrl: root._inspectCachePath !== "" ? Paths.fileUrl(root._inspectCachePath) : "",
            detailsById: root.detailsById,
            entries: root.entries,
            discard: root._discardInspect
        });
        if (result.ok) {
            root.detailsById = result.detailsById;
            root.detailsRevision += 1;
            if (result.entries)
                root.entries = result.entries;
            root.inspected(id);
        } else if (id !== "" && !root._discardInspect) {
            const fail = root.normalizedError({
                message: stderrText
            }, "clipboard_inspect_failed", I18n.tr("Unable to inspect clipboard entry"));
            root.inspectFailed(id, fail.code, fail.message);
        }
        root._inspectId = "";
        root._inspectCachePath = "";
        root.inspecting = root._priorityInspectId !== "" || root._inspectQueue.length > 0;
        Qt.callLater(root.startNextInspect);
    }

    function _onProbeOutput(stdoutText) {
        const probe = ClipboardProbe.parseProbeOutput(stdoutText);
        root.dependencies = probe.dependencies;
        root.canPaste = probe.canPaste;
        root.pasteBackend = probe.pasteBackend;
        root.capabilities = probe.capabilities;
        root._hasSetpriv = probe.hasSetpriv;
        root.externalWatcherDetected = probe.externalWatcherDetected;
        root._probed = true;
        root._syncWatchers();
        root.refresh(root.historyLimit);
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
            if (root.clipProcesses.undoRestoreRunning) {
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
            root.clipProcesses.startPaste(["python3", Paths.systemScriptsDir + "/clipboard-paste.py", "--shortcut", root._pendingPasteShortcut]);
        }
    }

    property alias clipProcesses: clipboardProcesses

    ClipboardProcesses {
        id: clipboardProcesses
        onProbeFinished: stdoutText => root._onProbeOutput(stdoutText)
        onWatcherExited: root._onWatcherExited()
        onListFinished: (stdoutText, stderrText, exitCode) => root._finishList(stdoutText, stderrText, exitCode)
        onListTimedOut: root._finishList("", "cliphist list timed out", 1)
        onInspectFinished: (stdoutText, stderrText, exitCode) => root._finishInspect(stdoutText, stderrText, exitCode)
        onInspectTimedOut: root._finishInspect("", "cliphist inspect timed out", 1)
        onPasteFinished: (exitCode, stderrText) => root._finishPaste(exitCode, stderrText)
        onDeletePrepFinished: (exitCode, stderrText) => root._finishDeletePrep(exitCode, stderrText)
        onDeletePrepTimedOut: root._onDeletePrepTimedOut()
        onUndoRestoreFinished: (exitCode, stderrText) => root._finishUndo(exitCode, stderrText)
        onUndoRestoreTimedOut: root._onUndoRestoreTimedOut()
        onPinDecodeFinished: (stdoutText, stderrText, exitCode) => root._finishPinDecode(stdoutText, stderrText, exitCode)
        onPinDecodeTimedOut: root._onPinDecodeTimedOut()
        onActionFinished: (exitCode, stderrText) => root._completeAction(exitCode, String(stderrText || ""))
        onActionTimedOut: root._completeAction(1, "clipboard action timed out")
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

    Component.onCompleted: {
        if (typeof ShellStartupService !== "undefined" && ShellStartupService && typeof ShellStartupService.scheduleBackground === "function")
            ShellStartupService.scheduleBackground("clipboard-probe", () => root.ensureProbed());
        else
            Qt.callLater(() => root.ensureProbed());
    }

    Component.onDestruction: {
        root._destroying = true;
        clipboardDebounceTimer.stop();
        selfCopyResetTimer.stop();
        undoExpireTimer.stop();
        watcherRestartTimer.stop();
        pasteSettleTimer.stop();
        root.clipProcesses.shutdown();
    }
}
