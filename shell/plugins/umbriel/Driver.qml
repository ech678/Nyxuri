// Umbriel compositor driver (T5 multi-compositor): speaks Umbriel's JSON-lines
// IPC (subscribe stream + serialized one-shot request socket) and projects
// outputs, workspaces, windows, overview, keyboard layouts, and TOML keybinds
// onto CompositorDriver using UmbrielModel.js (Fork & Trim from snowarch/iNiR).
// Mounted by SlotHost only when CompositorDriver.sessionCompositor === "umbriel".

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.shell
import "../../commons/lib/CompositorModel.js" as CompositorModel
import "../../commons/lib/DesktopEnv.js" as DesktopEnv
import "UmbrielModel.js" as UmbrielModel
import "UmbrielPermissionsModel.js" as UmbrielPermissionsModel
import "../../commons/Toml.js" as Toml

Scope {
    id: root

    readonly property string displayName: "Umbriel"

    function _desktopIncludes(name) {
        return DesktopEnv.sessionIncludes(Quickshell.env("XDG_CURRENT_DESKTOP") || Quickshell.env("XDG_SESSION_DESKTOP") || "", name);
    }

    readonly property string socketPath: {
        const explicit = String(Quickshell.env("UMBRIEL_SOCKET") || "");
        if (explicit.length > 0)
            return explicit;
        const runtime = String(Quickshell.env("XDG_RUNTIME_DIR") || "");
        const display = String(Quickshell.env("WAYLAND_DISPLAY") || "");
        return root._desktopIncludes("umbriel") && runtime.length > 0 && display.length > 0
            ? `${runtime}/umbriel-${display}.sock`
            : "";
    }

    readonly property bool isUmbriel: socketPath.length > 0
    readonly property bool available: isUmbriel
    property bool connected: false

    // Workspaces
    property var workspacesMap: ({})
    property var _umbrielWorkspaces: null
    property string currentOutput: ""

    ListModel {
        id: workspacesModel
    }
    readonly property alias workspaces: workspacesModel
    readonly property var workspaceList: Object.values(root.workspacesMap || {}).sort((a, b) => a.idx - b.idx)

    // Outputs
    property var outputs: ({
            count: 0
        })

    // Windows
    property var windows: []
    property var activeWindow: null
    readonly property alias focusedWindow: root.activeWindow

    // Keyboard layouts
    property var keyboardLayoutNames: []
    property int currentKeyboardLayoutIndex: 0
    readonly property string currentKeyboardLayoutName: (root.keyboardLayoutNames[root.currentKeyboardLayoutIndex] ?? "")
    signal keyboardLayoutsChanged

    // Overview & capabilities (honest Umbriel capability surface)
    property bool inOverview: false
    property string overviewMode: ""
    property string keyboardSubmap: ""
    property var screencastState: ({
            active: false,
            kind: "",
            target: "",
            following: false,
            serial: 0
        })
    readonly property bool screencastActive: root.screencastState.active === true
    readonly property string screencastKind: root.screencastState.kind || ""
    readonly property string screencastTarget: root.screencastState.target || ""
    readonly property bool screencastFollowing: root.screencastState.following === true
    readonly property bool supportsOverview: true
    readonly property bool supportsSpreadOverview: true
    readonly property bool supportsMinimize: true
    readonly property bool supportsMinimizeAnimation: false
    readonly property var minimizeEffects: []
    // Umbriel applies blur via [[layer_rule]] rather than ext-background-effect-v1.
    readonly property bool supportsBlurRegions: false
    // Native persisted overrides (--overrides / config-overrides IPC, post-1.1.0).
    readonly property bool supportsHotCornersConfig: configBackend.overridesEnabled
    readonly property bool supportsCursorConfig: configBackend.overridesEnabled
    readonly property bool supportsEffectsConfig: false
    readonly property bool supportsLayerRulesConfig: false
    readonly property bool supportsOverviewConfig: configBackend.overridesEnabled
    readonly property bool supportsShortcutMap: true
    readonly property bool supportsEyecareEffects: true

    // Config load status & compatibility flags
    property bool configLoadFailed: false
    readonly property string configError: configBackend.error
    property string compositorVersion: ""
    property bool compositorVersionReady: true
    property string compositorVersionError: ""

    readonly property bool hotCornersReady: !configBackend.overridesEnabled || configBackend.ready("hot-corners")
    readonly property bool overviewBackdropDetected: true
    readonly property bool overviewTransparentDetected: true
    readonly property bool overviewBackdropProbeComplete: true
    readonly property bool cursorIntegrationReady: configBackend.ready("cursor")
    readonly property bool cursorSyncBusy: configBackend.busy && configBackend.activeFeature === "cursor"
    readonly property string cursorLastError: configBackend.errorFeature === "cursor" ? configBackend.error : ""
    readonly property bool effectsIntegrationReady: false
    readonly property bool configBusy: configBackend.busy
    readonly property string activeConfigFeature: configBackend.activeFeature
    readonly property string configFeatureError: configBackend.error
    readonly property bool configProtocolSupported: configBackend.protocolSupported
    readonly property bool configOverridesEnabled: configBackend.overridesEnabled
    readonly property string configOverridesPath: configBackend.overridesPath
    readonly property string configStatusNotice: configBackend.statusNotice
    readonly property var displays: configBackend.displays
    readonly property bool previewActive: configBackend.previewActive
    readonly property int previewSecondsLeft: configBackend.previewSecondsLeft
    property bool eyecareActive: false
    readonly property bool eyecareManagedByDriver: true

    // Umbriel-only permission grants (kept off CompositorDriver facade)
    property var globalShortcutApplications: []
    property bool globalShortcutsLoading: false
    property string globalShortcutsError: ""
    property var inputCapturePermissions: []
    property bool inputCaptureLoading: false
    property string inputCaptureError: ""

    // ShortcutMap projection from ~/.config/umbriel/config.toml + [include] files
    readonly property string umbrielConfigDir: Paths.xdgConfigHome + "/umbriel"
    readonly property string umbrielMainConfig: umbrielConfigDir + "/config.toml"
    property var _includePaths: []
    property var _includeTexts: ({})
    property string shortcutModKey: "Super"
    property var shortcutEntries: []
    property string shortcutError: ""

    // Internal IPC state
    property var _umbrielIds: UmbrielModel.newIds()
    property var _umbrielQueue: []
    property var _umbrielCallbacks: ({})
    property var _unsupportedCommands: ({})
    property int _umbrielBatchSeq: 0
    property int _umbrielCurrentBatch: 0
    property bool _umbrielCurrentLast: false
    property bool _umbrielAwaitingReply: false
    property var _umbrielUnmapped: ({})
    property int _reconnectAttempt: 0
    property bool _windowsDirty: false
    property var _pendingWindows: []
    property var _latestFocusedWindowId: null

    function configState(feature) {
        return configBackend.state(feature);
    }

    function configReady(feature) {
        if (!configBackend.overridesEnabled && feature === "hot-corners")
            return true;
        return configBackend.ready(feature);
    }

    function refreshConfig() {
        mainConfigFile.reload();
        configBackend.refresh();
    }

    function setupConfig(feature) {
        configBackend.setup(feature);
    }

    function updateConfig(feature) {
        configBackend.update(feature);
    }

    function syncCursorConfig() {
        if (PersonalizationConfig.ready)
            configBackend.update("cursor");
    }

    function setDisplay(outputKey, key, value) {
        return configBackend.setDisplay(outputKey, key, value);
    }

    function previewDisplay(outputKey, key, value) {
        return configBackend.previewDisplay(outputKey, key, value);
    }

    function confirmDisplayPreview() {
        return configBackend.confirmDisplayPreview();
    }

    function revertDisplayPreview() {
        return configBackend.revertDisplayPreview();
    }
    function setEyecareEnabled(enabled) {
        eyecareToggleProc.command = [root.umbrielConfigDir + "/scripts/toggle-eyecare.sh", enabled ? "on" : "off"];
        eyecareToggleProc.running = true;
        return true;
    }

    function setEyecareTemperature(temp) {
        eyecareTempProc.command = [root.umbrielConfigDir + "/scripts/toggle-eyecare.sh", "set-temp", String(temp)];
        eyecareTempProc.running = true;
        return true;
    }

    Process {
        id: eyecareToggleProc
        onExited: eyecareFile.reload()
    }

    Process {
        id: eyecareTempProc
    }

    FileView {
        id: eyecareFile
        path: root.isUmbriel ? (root.umbrielConfigDir + "/eyecare.toml") : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.eyecareActive = /(?:^|\n)\s*enabled\s*=\s*false\b/.test(eyecareFile.text() || "")
        onLoadFailed: root.eyecareActive = false
    }

    UmbrielConfigBackend {
        id: configBackend

        supported: root.isUmbriel
        connected: root.connected
        driver: root
    }

    function _resolveConfigPath(raw, baseDir) {
        let p = String(raw || "").trim();
        if (!p)
            return "";
        if (p.startsWith("~/"))
            p = Paths.homeDir + "/" + p.slice(2);
        else if (!p.startsWith("/"))
            p = (baseDir || root.umbrielConfigDir) + "/" + p;
        return p;
    }

    function _extractIncludePaths(parsed, baseDir) {
        const out = [];
        const groups = [
            parsed && parsed.include ? parsed.include.files : null,
            parsed && parsed.include && parsed.include.optional ? parsed.include.optional.files : null
        ];
        for (let g = 0; g < groups.length; g++) {
            const list = Array.isArray(groups[g]) ? groups[g] : [];
            for (let i = 0; i < list.length; i++) {
                const p = root._resolveConfigPath(list[i], baseDir);
                if (p && out.indexOf(p) < 0)
                    out.push(p);
            }
        }
        return out;
    }

    function _dirOf(filePath) {
        const idx = String(filePath || "").lastIndexOf("/");
        return idx > 0 ? String(filePath).slice(0, idx) : root.umbrielConfigDir;
    }

    function _appendIncludes(paths) {
        if (!paths || paths.length === 0)
            return;
        const merged = root._includePaths.slice();
        let added = false;
        for (let i = 0; i < paths.length; i++) {
            const p = paths[i];
            if (p && p !== root.umbrielMainConfig && merged.indexOf(p) < 0) {
                merged.push(p);
                added = true;
            }
        }
        if (added)
            root._includePaths = merged;
    }

    function _rebuildShortcuts() {
        const texts = [mainConfigFile.text() || ""];
        for (let i = 0; i < root._includePaths.length; i++) {
            const p = root._includePaths[i];
            if (root._includeTexts[p] !== undefined)
                texts.push(root._includeTexts[p]);
        }
        root.shortcutEntries = UmbrielModel.shortcutEntries(texts);
    }

    FileView {
        id: mainConfigFile
        path: root.isUmbriel ? root.umbrielMainConfig : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.shortcutError = "";
            try {
                const parsed = Toml.parse(mainConfigFile.text());
                const modKey = parsed?.general?.mod_key;
                root.shortcutModKey = typeof modKey === "string" && modKey.length > 0 ? modKey : "Super";
                root._includeTexts = {};
                root._includePaths = root._extractIncludePaths(parsed, root.umbrielConfigDir);
            } catch (e) {
                root.shortcutError = String(e);
            }
            root._rebuildShortcuts();
        }
        onLoadFailed: {
            root._includePaths = [];
            root._includeTexts = {};
            root.shortcutEntries = [];
        }
    }

    Instantiator {
        model: root._includePaths
        delegate: FileView {
            required property string modelData
            path: modelData
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: {
                const content = text();
                const next = Object.assign({}, root._includeTexts);
                next[modelData] = content;
                root._includeTexts = next;
                try {
                    const parsed = Toml.parse(content);
                    root._appendIncludes(root._extractIncludePaths(parsed, root._dirOf(modelData)));
                } catch (e) {
                    console.warn("UmbrielDriver: failed to parse include TOML:", modelData, e);
                }
                root._rebuildShortcuts();
            }
            onLoadFailed: {
                const next = Object.assign({}, root._includeTexts);
                next[modelData] = "";
                root._includeTexts = next;
                root._rebuildShortcuts();
            }
        }
    }

    // Event stream socket
    Socket {
        id: eventStreamSocket
        path: root.socketPath
        connected: root.isUmbriel

        onConnectionStateChanged: {
            root.connected = eventStreamSocket.connected;
            if (eventStreamSocket.connected) {
                root._reconnectAttempt = 0;
                root._unsupportedCommands = ({});
                const payload = JSON.stringify({
                    cmd: "subscribe",
                    events: ["outputs", "workspaces", "windows", "overview", "keyboard_layout", "submap", "screencast"]
                }) + "\n";
                eventStreamSocket.write(payload);
                eventStreamSocket.flush();
                configBackend.refresh();
            } else if (root.isUmbriel) {
                root._scheduleReconnect();
            }
        }

        parser: SplitParser {
            onRead: line => {
                let event;
                try {
                    event = JSON.parse(line);
                } catch (e) {
                    return;
                }
                root.handleUmbrielEvent(event);
            }
        }
    }

    // Umbriel answers one request per connection and closes it; queue actions
    // sequentially so ordered composites (focus -> move) stay atomic.
    Socket {
        id: umbrielRequest
        path: root.socketPath
        property var current: null
        property var callback: null
        property var reply: null

        onConnectionStateChanged: {
            if (umbrielRequest.connected) {
                if (!umbrielRequest.current)
                    return;
                umbrielRequest.write(JSON.stringify(umbrielRequest.current) + "\n");
                umbrielRequest.flush();
                umbrielRequestTimeout.restart();
            } else if (root._umbrielAwaitingReply) {
                root.finishUmbrielRequest(1);
                Qt.callLater(root._umbrielNext);
            }
        }

        parser: SplitParser {
            onRead: line => {
                let exitCode = 0;
                let reply = null;
                try {
                    reply = JSON.parse(line);
                    if (reply && reply.err !== undefined) {
                        const isConfigDumpProbe = umbrielRequest.current?.cmd === "config-dump" && String(reply.err).indexOf("unknown command") >= 0;
                        if (!isConfigDumpProbe)
                            console.warn("UmbrielDriver: refused", umbrielRequest.current?.action ?? umbrielRequest.current?.cmd, "-", reply.err);
                        exitCode = 1;
                    }
                } catch (e) {
                    console.warn("UmbrielDriver: failed to parse IPC reply JSON:", e);
                }
                umbrielRequest.reply = reply;
                root.finishUmbrielRequest(exitCode);
                umbrielRequest.connected = false;
                Qt.callLater(root._umbrielNext);
            }
        }
    }

    Timer {
        id: umbrielRequestTimeout
        interval: 2000
        repeat: false
        onTriggered: {
            if (!root._umbrielAwaitingReply)
                return;
            const current = umbrielRequest.current;
            const cmd = String(current?.cmd || "");
            if (cmd.length > 0) {
                const next = Object.assign({}, root._unsupportedCommands);
                next[cmd] = true;
                root._unsupportedCommands = next;
                console.info("UmbrielDriver: command unsupported on this compositor", cmd);
            } else {
                console.warn("UmbrielDriver: did not answer", current?.action ?? "");
            }
            root.finishUmbrielRequest(1);
            umbrielRequest.connected = false;
            Qt.callLater(root._umbrielNext);
        }
    }

    Timer {
        id: reconnectTimer
        interval: 500
        repeat: false
        onTriggered: {
            if (!root.isUmbriel)
                return;
            eventStreamSocket.connected = false;
            Qt.callLater(() => {
                if (root.isUmbriel)
                    eventStreamSocket.connected = true;
            });
        }
    }

    function _scheduleReconnect() {
        if (reconnectTimer.running || !root.isUmbriel)
            return;
        const pow = Math.min(root._reconnectAttempt, 6);
        const base = Math.min(400 * Math.pow(2, pow), 10000);
        const jitter = Math.floor(Math.random() * (base / 4));
        reconnectTimer.interval = base + jitter;
        reconnectTimer.restart();
        root._reconnectAttempt++;
    }

    readonly property bool reconnecting: reconnectTimer.running

    function reconnect() {
        if (!root.isUmbriel)
            return false;
        root._reconnectAttempt = 0;
        if (eventStreamSocket.connected)
            return true;
        if (!reconnectTimer.running)
            root._scheduleReconnect();
        return true;
    }

    function _umbrielSend(requests, callback) {
        if (!root.isUmbriel || !eventStreamSocket.connected || !Array.isArray(requests) || requests.length === 0) {
            if (callback)
                callback(1);
            return false;
        }
        const batchId = ++root._umbrielBatchSeq;
        if (callback)
            root._umbrielCallbacks[batchId] = callback;
        for (let i = 0; i < requests.length; i++) {
            root._umbrielQueue.push({ req: requests[i], batchId: batchId, last: i === requests.length - 1 });
        }
        if (!umbrielRequest.current)
            root._umbrielNext();
        return true;
    }

    function _umbrielNext() {
        if (umbrielRequest.current || root._umbrielQueue.length === 0)
            return;
        const nextItem = root._umbrielQueue.shift();
        umbrielRequest.current = nextItem.req;
        umbrielRequest.callback = null;
        root._umbrielCurrentBatch = nextItem.batchId;
        root._umbrielCurrentLast = nextItem.last === true;
        root._umbrielAwaitingReply = true;
        umbrielRequest.reply = null;
        umbrielRequest.connected = true;
    }

    function finishUmbrielRequest(exitCode) {
        if (!root._umbrielAwaitingReply)
            return;
        root._umbrielAwaitingReply = false;
        umbrielRequestTimeout.stop();
        const batchId = root._umbrielCurrentBatch;
        const last = root._umbrielCurrentLast;
        root._umbrielCurrentBatch = 0;
        root._umbrielCurrentLast = false;
        umbrielRequest.current = null;
        umbrielRequest.callback = null;
        const reply = umbrielRequest.reply;
        umbrielRequest.reply = null;
        if (exitCode === 0 && !last)
            return;
        if (exitCode !== 0)
            root._umbrielQueue = root._umbrielQueue.filter(item => item.batchId !== batchId);
        const cb = root._umbrielCallbacks[batchId];
        delete root._umbrielCallbacks[batchId];
        if (cb)
            cb(exitCode, reply);
    }

    function _umbrielJsonRequest(request, callback) {
        if (!request || typeof request !== "object")
            return false;
        if (root._unsupportedCommands[String(request.cmd || "")] === true) {
            if (callback)
                Qt.callLater(() => callback(1, { err: "unsupported command" }));
            return true;
        }
        return root._umbrielSend([request], callback);
    }

    function _umbrielQuery(cmd, args, callback) {
        const request = { cmd: cmd };
        if (Array.isArray(args) && args.length > 0)
            request.args = args;
        return root._umbrielJsonRequest(request, callback);
    }

    function _permissionsError(message, reply) {
        if (reply && String(reply.err || "").indexOf("unsupported command") >= 0)
            return message;
        return reply && reply.err ? message + ": " + String(reply.err) : message;
    }

    function refreshPermissions() {
        root.refreshGlobalShortcuts();
        root.refreshInputCapturePermissions();
    }

    function refreshGlobalShortcuts() {
        root.globalShortcutsError = "";
        root.globalShortcutsLoading = true;
        root._umbrielQuery("global-shortcuts", [], function(code, reply) {
            root.globalShortcutsLoading = false;
            if (code !== 0 || !reply || !Array.isArray(reply.ok)) {
                root.globalShortcutsError = root._permissionsError(I18n.tr("Unable to read global shortcuts"), reply);
                return;
            }
            root.globalShortcutApplications = UmbrielPermissionsModel.parseGlobalShortcuts(reply.ok);
        });
    }

    function refreshInputCapturePermissions() {
        root.inputCaptureError = "";
        root.inputCaptureLoading = true;
        root._umbrielQuery("input-capture-permissions", [], function(code, reply) {
            root.inputCaptureLoading = false;
            if (code !== 0 || !reply || !Array.isArray(reply.ok)) {
                root.inputCaptureError = root._permissionsError(I18n.tr("Unable to read input capture permissions"), reply);
                return;
            }
            root.inputCapturePermissions = UmbrielPermissionsModel.parseInputCapturePermissions(reply.ok);
        });
    }

    function revokeGlobalShortcut(application) {
        root.globalShortcutsError = "";
        root._umbrielQuery("global-shortcuts-revoke", [String(application)], function(code, reply) {
            if (code !== 0) {
                root.globalShortcutsError = root._permissionsError(I18n.tr("Unable to change permissions"), reply);
                return;
            }
            root.refreshGlobalShortcuts();
        });
    }

    function openGlobalShortcutEditor() {
        root.globalShortcutsError = "";
        root._umbrielQuery("global-shortcuts-configure", [], function(code, reply) {
            if (code !== 0)
                root.globalShortcutsError = root._permissionsError(I18n.tr("Unable to change permissions"), reply);
        });
    }

    function revokeInputCapturePermission(id) {
        root.inputCaptureError = "";
        root._umbrielQuery("input-capture-revoke", [String(id)], function(code, reply) {
            if (code !== 0) {
                root.inputCaptureError = root._permissionsError(I18n.tr("Unable to change permissions"), reply);
                return;
            }
            root.refreshInputCapturePermissions();
        });
    }

    function _sendAction(niriStyleRequest, callback) {
        const requests = UmbrielModel.actionRequests(root._umbrielIds, niriStyleRequest, {
            workspaceRef: id => {
                const ws = root.workspacesMap[id];
                return ws ? { workspace: ws.idx, output: ws.output } : null;
            },
            focusedWindowKey: () => {
                const currentList = root._windowsDirty ? root._pendingWindows : root.windows;
                const focused = currentList.find(w => w.isFocused || w.is_focused);
                return focused ? UmbrielModel.windowKey(root._umbrielIds, focused.id) : null;
            }
        });
        if (requests.length === 0) {
            const name = Object.keys(niriStyleRequest?.Action ?? {})[0] ?? JSON.stringify(niriStyleRequest);
            if (!root._umbrielUnmapped[name]) {
                root._umbrielUnmapped[name] = true;
                console.info("UmbrielDriver: no equal action for", name);
            }
            if (callback)
                callback(1);
            return false;
        }
        return root._umbrielSend(requests, callback);
    }

    function handleUmbrielEvent(event) {
        const data = event?.data;
        switch (event?.event) {
        case "outputs":
            root._applyOutputs(UmbrielModel.outputs(root._umbrielIds, data));
            if (root._umbrielWorkspaces)
                root._applyWorkspaces(UmbrielModel.workspaces(root._umbrielIds, root._umbrielWorkspaces));
            break;
        case "workspaces":
            root._umbrielWorkspaces = data;
            root._applyWorkspaces(UmbrielModel.workspaces(root._umbrielIds, data));
            break;
        case "windows": {
            const next = UmbrielModel.windows(root._umbrielIds, data, Date.now());
            const focused = next.find(w => w.is_focused === true);
            root._latestFocusedWindowId = focused ? focused.id : null;
            root.scheduleWindowsUpdate(next);
            break;
        }
        case "overview": {
            const overview = UmbrielModel.overviewState(data);
            root.inOverview = overview.open;
            root.overviewMode = overview.mode;
            break;
        }
        case "submap":
            root.keyboardSubmap = UmbrielModel.submapName(data);
            break;
        case "screencast":
            root.screencastState = UmbrielModel.screencastState(data, root.screencastState);
            break;
        case "keyboard_layout":
            root.applyKeyboardLayouts(UmbrielModel.keyboardLayouts(data));
            break;
        default:
            if (event && event.err !== undefined)
                console.warn("UmbrielDriver: subscription refused:", event.err);
        }
    }

    function applyKeyboardLayouts(data) {
        if (!data || typeof data !== "object")
            return;
        const names = Array.isArray(data.names) ? data.names.slice() : [];
        const index = Number(data.current_idx);
        const nextIndex = isFinite(index) && index >= 0 && index < names.length ? index : 0;
        if (names.length === root.keyboardLayoutNames.length && names.every((name, i) => name === root.keyboardLayoutNames[i]) && nextIndex === root.currentKeyboardLayoutIndex)
            return;
        root.keyboardLayoutNames = names;
        root.currentKeyboardLayoutIndex = nextIndex;
        root.keyboardLayoutsChanged();
    }

    function _applyOutputs(outputsData) {
        const nextOutputs = Object.assign({}, outputsData);
        nextOutputs.count = Object.keys(outputsData || {}).length;
        root.outputs = nextOutputs;
        configBackend.setOutputs(root.outputs);

        const outputNames = Object.keys(outputsData || {});
        let nextCurrentOutput = "";
        for (const ws of Object.values(root.workspacesMap || {})) {
            if (ws.is_focused && ws.output) {
                nextCurrentOutput = ws.output;
                break;
            }
        }
        if ((!nextCurrentOutput || outputsData[nextCurrentOutput] === undefined) && outputNames.length > 0)
            nextCurrentOutput = outputNames[0];
        if (root.currentOutput !== nextCurrentOutput)
            root.currentOutput = nextCurrentOutput;

        if (windows.length > 0)
            windows = CompositorModel.sortWindowsByLayout(windows, root.workspacesMap, root.outputs);
        root.outputsChanged();
    }

    function _syncWorkspacesModel(list) {
        workspacesModel.clear();
        for (const ws of list) {
            workspacesModel.append({
                id: ws.id,
                idx: ws.idx,
                index: ws.index,
                name: ws.name || "",
                output: ws.output || "",
                isActive: ws.isActive,
                is_active: ws.is_active,
                activeWindowId: ws.activeWindowId || 0,
                active_window_id: ws.active_window_id || 0,
                windowCount: ws.windowCount || 0
            });
        }
    }

    function _applyWorkspaces(list) {
        const newWorkspaces = {};
        for (const ws of (list || [])) {
            const oldWs = root.workspacesMap[ws.id];
            const updatedWs = Object.assign({}, ws);
            updatedWs.index = ws.idx;
            updatedWs.isActive = !!ws.is_active;
            updatedWs.isFocused = !!ws.is_focused;
            updatedWs.activeWindowId = ws.active_window_id || (oldWs ? oldWs.activeWindowId : 0);
            updatedWs.windowCount = ws.window_count || 0;
            newWorkspaces[ws.id] = updatedWs;
        }
        root.workspacesMap = newWorkspaces;
        const sorted = Object.values(newWorkspaces).sort((a, b) => a.idx - b.idx);
        _syncWorkspacesModel(sorted);

        const focused = sorted.find(w => w.isFocused || w.is_focused) || null;
        if (focused)
            root.currentOutput = focused.output || "";
        root.workspacesChanged();
    }

    Timer {
        id: windowsUpdateTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (root._windowsDirty) {
                const nextWindows = CompositorModel.sortWindowsByLayout(root._pendingWindows, root.workspacesMap, root.outputs);
                root.windows = nextWindows;
                const nextActive = nextWindows.find(w => w.isFocused || w.is_focused) || null;
                if (root.activeWindow !== nextActive)
                    root.activeWindow = nextActive;
                root._windowsDirty = false;
                root.windowsChanged();
            }
        }
    }

    function _lookupApp(appId, title) {
        const app = ApplicationService ? ApplicationService.findById(appId) : null;
        const iconPath = app && app.icon ? ApplicationService.iconSource(app.icon) : (ApplicationService ? ApplicationService.iconSource(appId) : "");
        const appName = app ? (app.name || app.id) : (appId || title || "");
        return { appName: appName, iconPath: iconPath };
    }

    function scheduleWindowsUpdate(newWindowsList) {
        const enriched = (newWindowsList || []).map(w => CompositorModel.enrichWindow(w, root._lookupApp));
        const normalized = CompositorModel.normalizeWindowFocus(enriched, root._latestFocusedWindowId);
        root._pendingWindows = normalized;
        root._windowsDirty = true;
        if (!windowsUpdateTimer.running)
            windowsUpdateTimer.restart();
    }

    // --- Session & window/workspace verbs ---
    function toggleOverview() {
        return root._umbrielSend([{ cmd: "action", action: "overview-toggle" }]);
    }

    function toggleSpreadOverview() {
        return root._umbrielSend([{ cmd: "action", action: "overview-toggle", mode: "spread" }]);
    }

    function openSpreadOverview() {
        return root._umbrielSend([{ cmd: "action", action: "overview-open", mode: "spread" }]);
    }

    function stopScreencast() {
        return root._umbrielSend([{ cmd: "action", action: "screencast-clear" }]);
    }

    function refreshOutputs() {
        // Umbriel pushes output snapshots automatically over the subscribe stream.
    }

    function quitSession() {
        if (root._umbrielSend([{ cmd: "action", action: "session-quit", skip_confirmation: true }]))
            return true;
        try {
            Quickshell.execDetached(["umbriel", "msg", "session-quit", "--skip-confirmation"]);
            return true;
        } catch (err) {
            console.warn("UmbrielDriver: quit request failed:", err);
            return false;
        }
    }

    function setMonitorsPower(off, callback) {
        return root._umbrielSend([{ cmd: "action", action: off ? "dpms-off" : "dpms-on" }], callback);
    }

    function focusWorkspaceById(workspaceId) {
        return root._sendAction({
            "Action": {
                "FocusWorkspace": {
                    "reference": { "Id": Number(workspaceId) }
                }
            }
        });
    }

    function focusWorkspaceOnOutput(outputName, index) {
        return root._umbrielSend([{
            cmd: "action",
            action: "workspace-switch",
            workspace: Math.max(1, Math.round(Number(index) || 1)),
            output: String(outputName)
        }]);
    }

    function focusWorkspaceUp() {
        return root._umbrielSend([{ cmd: "action", action: "workspace-previous" }]);
    }

    function focusWorkspaceDown() {
        return root._umbrielSend([{ cmd: "action", action: "workspace-next" }]);
    }

    function scrollWorkspaceContent(direction) {
        return root._umbrielSend([{ cmd: "action", action: direction < 0 ? "window-focus-left" : "window-focus-right" }]);
    }

    function switchKeyboardLayout() {
        return root._umbrielSend([{ cmd: "action", action: "keyboard-layout-next" }]);
    }

    function focusWindow(windowId) {
        return root._sendAction({
            "Action": {
                "FocusWindow": { "id": Number(windowId) }
            }
        });
    }

    function closeWindow(windowId) {
        return root._sendAction({
            "Action": {
                "CloseWindow": { "id": Number(windowId) }
            }
        });
    }

    function minimizeWindow(windowId) {
        const key = UmbrielModel.windowKey(root._umbrielIds, windowId);
        if (!key)
            return false;
        return root._umbrielSend([{ cmd: "action", action: "window-minimize", window: key }]);
    }
    function restoreWindow(windowId, output) { return false; }
    function setFloatingParallaxOffsets(offsets) { return false; }
    function setWindowAnimationTargets(screenName, targets) { return false; }

    // --- Queries ---
    function windowById(id) {
        const list = root._windowsDirty ? root._pendingWindows : root.windows;
        return CompositorModel.windowById(list, id);
    }

    function workspacesForOutput(outputName) {
        return CompositorModel.workspacesForOutput(root.workspacesMap, outputName);
    }

    function activeWorkspaceForOutput(outputName) {
        return CompositorModel.activeWorkspaceForOutput(root.workspacesMap, outputName);
    }

    function windowsForWorkspace(wsId) {
        return CompositorModel.windowsForWorkspace(root.windows, wsId);
    }

    function fullscreenToplevelOnScreen(outputName) {
        return CompositorModel.fullscreenToplevelOnScreen(root.windows, root.workspacesMap, outputName);
    }

    function searchWindows(query) {
        return CompositorModel.searchWindows(root.windows, query);
    }

    function outputSnapshot() {
        return CompositorModel.outputSnapshot(root.outputs);
    }

    Component.onCompleted: {
        ShellStartupService.registerQmlResource("UmbrielDriver", "timer", reconnectTimer);
        ShellStartupService.registerQmlResource("UmbrielDriver", "timer", umbrielRequestTimeout);
        ShellStartupService.registerQmlResource("UmbrielDriver", "timer", windowsUpdateTimer);
        CompositorDriver.attachDriver(root);
    }

    Component.onDestruction: {
        CompositorDriver.detachDriver(root);
        ShellStartupService.unregisterQmlResources("UmbrielDriver", [
            { "object": reconnectTimer },
            { "object": umbrielRequestTimeout },
            { "object": windowsUpdateTimer }
        ]);
        if (eyecareToggleProc.running)
            eyecareToggleProc.running = false;
        if (eyecareTempProc.running)
            eyecareTempProc.running = false;
        windowsUpdateTimer.stop();
        reconnectTimer.stop();
        umbrielRequestTimeout.stop();
        eventStreamSocket.connected = false;
        umbrielRequest.connected = false;
        root._umbrielQueue = [];
        root._umbrielCallbacks = ({});
        root._umbrielAwaitingReply = false;
    }
}
