// Niri compositor driver (S0-5 / T5): the sole runtime file allowed to speak
// niri's dialect — NIRI_SOCKET IPC, `niri msg` argv, `niri --version` probe,
// KDL config backend, and niri eyecare symlink/scripts live inside this plugin.
// Mounted by SlotHost only when CompositorDriver.sessionCompositor === "niri".

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons
import qs.services
import "../../commons/CompositorModel.js" as CompositorModel

Scope {
    id: root

    readonly property string displayName: "Niri"
    readonly property string socketPath: Quickshell.env("NIRI_SOCKET")
    readonly property bool isNiri: socketPath.length > 0
    readonly property bool available: isNiri
    property bool connected: false

    // Workspaces
    property var workspacesMap: ({})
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
    property int _fetchOutputsGen: 0

    // Windows
    property var windows: []
    property var activeWindow: null
    readonly property alias focusedWindow: root.activeWindow

    // Keyboard layouts
    property var keyboardLayoutNames: []
    property int currentKeyboardLayoutIndex: 0
    readonly property string currentKeyboardLayoutName: (root.keyboardLayoutNames[root.currentKeyboardLayoutIndex] ?? "")
    signal keyboardLayoutsChanged

    // Overview & capabilities
    property bool inOverview: false
    readonly property bool supportsOverview: true
    readonly property bool supportsMinimize: false
    readonly property bool supportsMinimizeAnimation: false
    readonly property var minimizeEffects: []
    readonly property bool supportsBlurRegions: true
    readonly property bool supportsHotCornersConfig: true
    readonly property bool supportsCursorConfig: true
    readonly property bool supportsEffectsConfig: true
    readonly property bool supportsLayerRulesConfig: true
    readonly property bool supportsShortcutMap: true
    readonly property bool supportsEyecareEffects: true

    // Config load status
    property bool configLoadFailed: false
    property string configError: ""

    // Version probe
    property string compositorVersion: ""
    property bool compositorVersionReady: false
    property string compositorVersionError: ""

    // Internal state
    property int _reconnectAttempt: 0
    property bool _windowsDirty: false
    property var _pendingWindows: []
    property var _latestFocusedWindowId: null

    // KDL config backend (formerly NiriConfigService)
    NiriConfigBackend {
        id: configBackend
    }

    readonly property bool hotCornersReady: configBackend.ready("hot-corners")
    readonly property bool overviewBackdropDetected: configBackend.snapshot.overviewBackdrop === true
    readonly property bool overviewTransparentDetected: configBackend.snapshot.overviewTransparent === true
    readonly property bool overviewBackdropProbeComplete: configBackend.revision !== ""
    readonly property bool cursorIntegrationReady: configBackend.ready("cursor")
    readonly property bool cursorSyncBusy: configBackend.busy && configBackend.activeFeature === "cursor"
    readonly property string cursorLastError: configBackend.error
    readonly property bool effectsIntegrationReady: configBackend.ready("effects")
    readonly property bool configBusy: configBackend.busy
    readonly property string activeConfigFeature: configBackend.activeFeature
    readonly property string configFeatureError: configBackend.error
    readonly property var shortcutEntries: configBackend.shortcutEntries
    readonly property string shortcutModKey: configBackend.shortcutModKey
    readonly property string shortcutError: configBackend.error

    function configState(feature) {
        return configBackend.state(feature);
    }

    function configReady(feature) {
        return configBackend.ready(feature);
    }

    function refreshConfig() {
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

    // Niri eyecare symlink / wlsunset reconciliation
    property bool eyecareActive: false
    readonly property bool eyecareManagedByDriver: true

    function setEyecareEnabled(enabled) {
        eyecareToggleProc.command = [Paths.xdgConfigHome + "/niri/scripts/toggle-eyecare.sh", enabled ? "on" : "off"];
        eyecareToggleProc.running = true;
        return true;
    }

    function setEyecareTemperature(temp) {
        eyecareTempProc.command = [Paths.xdgConfigHome + "/niri/scripts/toggle-eyecare.sh", "set-temp", String(temp)];
        eyecareTempProc.running = true;
        return true;
    }

    function checkEyecareSync() {
        if (!effectsCheckProc.running)
            effectsCheckProc.running = true;
    }

    Process {
        id: eyecareToggleProc
        onExited: root.checkEyecareSync()
    }

    Process {
        id: eyecareTempProc
    }

    Process {
        id: effectsCheckProc
        command: ["readlink", Paths.xdgConfigHome + "/niri/effects.kdl"]
        property string linkTarget: ""
        onRunningChanged: {
            if (running)
                effectsCheckProc.linkTarget = "";
        }
        onExited: exitCode => {
            if (exitCode !== 0 || effectsCheckProc.linkTarget === "")
                return;
            root.eyecareActive = effectsCheckProc.linkTarget.indexOf("effects_eyecare.kdl") >= 0;
        }
        stdout: StdioCollector {
            onStreamFinished: effectsCheckProc.linkTarget = (this.text || "").trim()
        }
    }

    // Sockets
    Socket {
        id: eventStreamSocket
        path: root.socketPath
        connected: root.isNiri

        onConnectionStateChanged: {
            root._updateConnectionStatus();
            if (eventStreamSocket.connected) {
                root._reconnectAttempt = 0;
                root._sendRaw(eventStreamSocket, '"EventStream"');
                root.fetchOutputs();
                root.fetchKeyboardLayouts();
            } else if (root.isNiri) {
                root._scheduleReconnect();
            }
        }

        parser: SplitParser {
            onRead: line => {
                try {
                    const event = JSON.parse(line);
                    root.handleNiriEvent(event);
                } catch (e) {
                    // Ignore malformed event stream lines
                }
            }
        }
    }

    Socket {
        id: requestSocket
        path: root.socketPath
        connected: root.isNiri

        onConnectionStateChanged: {
            root._updateConnectionStatus();
            if (!requestSocket.connected && root.isNiri) {
                root._scheduleReconnect();
            }
        }
    }

    function _updateConnectionStatus() {
        const next = eventStreamSocket.connected && requestSocket.connected;
        if (root.connected !== next) {
            root.connected = next;
        }
    }

    function _sendRaw(sock, data) {
        if (!sock || !sock.connected)
            return false;
        try {
            const json = typeof data === "string" ? data : JSON.stringify(data);
            const message = json.endsWith("\n") ? json : json + "\n";
            sock.write(message);
            sock.flush();
            return true;
        } catch (e) {
            console.warn("NiriDriver: send error:", e);
            return false;
        }
    }

    function send(request) {
        if (!root.isNiri || !requestSocket.connected)
            return false;
        return root._sendRaw(requestSocket, request);
    }

    Timer {
        id: reconnectTimer
        interval: 500
        repeat: false
        onTriggered: {
            if (!root.isNiri)
                return;
            eventStreamSocket.connected = false;
            requestSocket.connected = false;
            Qt.callLater(() => {
                if (root.isNiri) {
                    eventStreamSocket.connected = true;
                    requestSocket.connected = true;
                }
            });
        }
    }

    function _scheduleReconnect() {
        if (reconnectTimer.running || !root.isNiri)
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
        if (!root.isNiri)
            return false;
        root._reconnectAttempt = 0;
        if (eventStreamSocket.connected && requestSocket.connected)
            return true;
        if (!reconnectTimer.running)
            root._scheduleReconnect();
        return true;
    }

    Process {
        id: fetchOutputsProcess
        command: ["niri", "msg", "-j", "outputs"]

        onRunningChanged: {
            if (running)
                fetchOutputsWatchdog.restart();
            else
                fetchOutputsWatchdog.stop();
        }

        stdout: StdioCollector {
            id: fetchOutputsCollector
            onStreamFinished: {
                const text = String(fetchOutputsCollector.text || "");
                if (text.length > 262144) {
                    console.warn("NiriDriver: outputs response exceeded 256 KiB");
                    root.compositorVersionError = "outputs response too large";
                    return;
                }
                try {
                    const data = JSON.parse(text);
                    root._applyOutputs(data);
                } catch (e) {
                    console.warn("NiriDriver: Failed to parse outputs JSON:", e);
                }
            }
        }
    }

    Timer {
        id: fetchOutputsWatchdog
        interval: 3000
        repeat: false
        onTriggered: {
            if (!fetchOutputsProcess.running)
                return;
            console.warn("NiriDriver: outputs query timed out");
            fetchOutputsProcess.running = false;
            root.fetchOutputs();
        }
    }

    Timer {
        id: fetchOutputsDebounce
        interval: 200
        repeat: false
        onTriggered: {
            if (root.isNiri && !fetchOutputsProcess.running) {
                root._fetchOutputsGen++;
                fetchOutputsProcess.running = true;
            }
        }
    }

    function fetchOutputs() {
        if (!root.isNiri)
            return;
        fetchOutputsDebounce.restart();
    }

    function fetchKeyboardLayouts() {
        if (!root.isNiri || fetchKeyboardLayoutsProcess.running)
            return;
        fetchKeyboardLayoutsProcess.running = true;
    }

    Process {
        id: fetchKeyboardLayoutsProcess

        command: ["niri", "msg", "-j", "keyboard-layouts"]
        onRunningChanged: {
            if (running)
                fetchKeyboardLayoutsWatchdog.restart();
            else
                fetchKeyboardLayoutsWatchdog.stop();
        }
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(this.text);
                    root.applyKeyboardLayouts(data);
                } catch (e) {
                    // Event stream still carries later changes.
                }
            }
        }
    }

    Timer {
        id: fetchKeyboardLayoutsWatchdog
        interval: 5000
        repeat: false
        onTriggered: {
            if (!fetchKeyboardLayoutsProcess.running)
                return;
            console.warn("NiriDriver: keyboard-layouts query timed out");
            fetchKeyboardLayoutsProcess.running = false;
            root.fetchKeyboardLayouts();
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

    function refreshOutputs() {
        fetchOutputs();
    }

    function _applyOutputs(outputsData) {
        const nextOutputs = Object.assign({}, outputsData);
        nextOutputs.count = Object.keys(outputsData || {}).length;
        root.outputs = nextOutputs;

        const outputNames = Object.keys(outputsData || {});
        let nextCurrentOutput = "";
        for (const ws of Object.values(root.workspacesMap || {})) {
            if (ws.is_focused && ws.output) {
                nextCurrentOutput = ws.output;
                break;
            }
        }
        if ((!nextCurrentOutput || outputsData[nextCurrentOutput] === undefined) && outputNames.length > 0) {
            nextCurrentOutput = outputNames[0];
        }
        if (root.currentOutput !== nextCurrentOutput) {
            root.currentOutput = nextCurrentOutput;
        }

        if (windows.length > 0) {
            windows = CompositorModel.sortWindowsByLayout(windows, root.workspacesMap, root.outputs);
        }
        root.outputsChanged();
    }

    function outputSnapshot() {
        return CompositorModel.outputSnapshot(root.outputs);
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
                if (root.activeWindow !== nextActive) {
                    root.activeWindow = nextActive;
                }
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
        if (!windowsUpdateTimer.running) {
            windowsUpdateTimer.restart();
        }
    }

    // Event Stream dispatch
    function handleNiriEvent(event) {
        const eventType = Object.keys(event)[0];
        switch (eventType) {
        case 'WorkspacesChanged':
            handleWorkspacesChanged(event.WorkspacesChanged);
            break;
        case 'WorkspaceActivated':
            handleWorkspaceActivated(event.WorkspaceActivated);
            break;
        case 'WorkspaceActiveWindowChanged':
            handleWorkspaceActiveWindowChanged(event.WorkspaceActiveWindowChanged);
            break;
        case 'WindowFocusChanged':
            handleWindowFocusChanged(event.WindowFocusChanged);
            break;
        case 'WindowsChanged':
            handleWindowsChanged(event.WindowsChanged);
            break;
        case 'WindowClosed':
            handleWindowClosed(event.WindowClosed);
            break;
        case 'WindowOpenedOrChanged':
            handleWindowOpenedOrChanged(event.WindowOpenedOrChanged);
            break;
        case 'WindowLayoutsChanged':
            handleWindowLayoutsChanged(event.WindowLayoutsChanged);
            break;
        case 'OutputsChanged':
            handleOutputsChanged(event.OutputsChanged);
            break;
        case 'KeyboardLayoutsChanged':
            root.applyKeyboardLayouts(event.KeyboardLayoutsChanged?.keyboard_layouts ?? event.KeyboardLayoutsChanged);
            break;
        case 'KeyboardLayoutSwitched':
            {
                const idx = Number(event.KeyboardLayoutSwitched?.idx);
                if (isFinite(idx) && idx !== root.currentKeyboardLayoutIndex) {
                    root.currentKeyboardLayoutIndex = idx;
                    root.keyboardLayoutsChanged();
                }
                break;
            }
        case 'OverviewOpenedOrClosed':
            handleOverviewChanged(event.OverviewOpenedOrClosed);
            break;
        case 'ConfigLoaded':
            handleConfigLoaded(event.ConfigLoaded);
            break;
        }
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

    function handleWorkspacesChanged(data) {
        const newWorkspaces = {};
        for (const ws of (data.workspaces || [])) {
            const oldWs = root.workspacesMap[ws.id];
            const updatedWs = Object.assign({}, ws);
            updatedWs.index = ws.idx;
            updatedWs.isActive = !!ws.is_active;
            updatedWs.isFocused = !!ws.is_focused;
            updatedWs.activeWindowId = ws.active_window_id || (oldWs ? oldWs.activeWindowId : 0);
            newWorkspaces[ws.id] = updatedWs;
        }

        root.workspacesMap = newWorkspaces;
        const sorted = Object.values(newWorkspaces).sort((a, b) => a.idx - b.idx);
        _syncWorkspacesModel(sorted);

        const focused = sorted.find(w => w.isFocused || w.is_focused) || null;
        if (focused) {
            currentOutput = focused.output || "";
        }

        root.workspacesChanged();
    }

    function handleWorkspaceActivated(data) {
        const ws = root.workspacesMap[data.id];
        if (!ws)
            return;
        const output = ws.output;
        const updatedWorkspaces = {};
        let hasChanges = false;

        for (const id in root.workspacesMap) {
            const workspace = root.workspacesMap[id];
            const got_activated = workspace.id === data.id;
            const needsUpdate = (workspace.output === output) || data.focused;

            if (!needsUpdate) {
                updatedWorkspaces[id] = workspace;
                continue;
            }

            const updatedWs = Object.assign({}, workspace);
            if (workspace.output === output) {
                updatedWs.is_active = got_activated;
                updatedWs.isActive = got_activated;
            }
            if (data.focused) {
                updatedWs.is_focused = got_activated;
                updatedWs.isFocused = got_activated;
            }

            updatedWorkspaces[id] = updatedWs;
            hasChanges = true;
        }

        if (!hasChanges)
            return;
        root.workspacesMap = updatedWorkspaces;
        const sorted = Object.values(updatedWorkspaces).sort((a, b) => a.idx - b.idx);
        _syncWorkspacesModel(sorted);

        const focused = sorted.find(w => w.isFocused || w.is_focused) || null;
        if (focused) {
            currentOutput = focused.output || "";
        }

        root.workspacesChanged();
    }

    function handleWindowFocusChanged(data) {
        const focusedWindowId = data.id;
        root._latestFocusedWindowId = focusedWindowId;

        const currentList = root._windowsDirty ? root._pendingWindows : root.windows;
        scheduleWindowsUpdate(currentList);

        const focusedWindow = currentList.find(w => w.id === focusedWindowId);
        if (focusedWindow) {
            const ws = root.workspacesMap[focusedWindow.workspace_id];
            if (ws && (ws.active_window_id !== focusedWindowId || ws.activeWindowId !== focusedWindowId)) {
                const updatedWs = Object.assign({}, ws);
                updatedWs.active_window_id = focusedWindowId;
                updatedWs.activeWindowId = focusedWindowId;
                const updatedWorkspaces = {};
                for (const id in root.workspacesMap) {
                    updatedWorkspaces[id] = id === String(focusedWindow.workspace_id) ? updatedWs : root.workspacesMap[id];
                }
                root.workspacesMap = updatedWorkspaces;
            }
        }
    }

    function handleWorkspaceActiveWindowChanged(data) {
        const ws = root.workspacesMap[data.workspace_id];
        if (!ws)
            return;
        const updatedWs = Object.assign({}, ws);
        updatedWs.active_window_id = data.active_window_id;
        updatedWs.activeWindowId = data.active_window_id;

        const updatedWorkspaces = {};
        for (const id in root.workspacesMap) {
            updatedWorkspaces[id] = id === String(data.workspace_id) ? updatedWs : root.workspacesMap[id];
        }
        root.workspacesMap = updatedWorkspaces;
    }

    function handleWindowsChanged(data) {
        const focused = (data.windows || []).find(w => w.is_focused === true);
        root._latestFocusedWindowId = focused ? focused.id : null;
        scheduleWindowsUpdate(data.windows || []);
    }

    function handleWindowClosed(data) {
        const currentList = _windowsDirty ? _pendingWindows : windows;
        const updatedWindows = currentList.filter(w => w.id !== data.id);
        scheduleWindowsUpdate(updatedWindows);
    }

    function handleWindowOpenedOrChanged(data) {
        if (!data.window)
            return;
        const window = data.window;
        if (window.is_focused === true)
            root._latestFocusedWindowId = window.id;
        const currentList = _windowsDirty ? _pendingWindows : windows;
        const existingIndex = currentList.findIndex(w => w.id === window.id);
        let updatedWindows;

        if (existingIndex >= 0) {
            updatedWindows = [...currentList];
            updatedWindows[existingIndex] = window;
        } else {
            updatedWindows = [...currentList, window];
        }

        scheduleWindowsUpdate(updatedWindows);
    }

    function handleWindowLayoutsChanged(data) {
        if (!data.changes)
            return;
        const currentList = _windowsDirty ? _pendingWindows : windows;
        const updatedWindows = [...currentList];
        let hasChanges = false;

        for (const change of data.changes) {
            const windowId = change[0];
            const layoutData = change[1];
            const windowIndex = updatedWindows.findIndex(w => w.id === windowId);
            if (windowIndex < 0)
                continue;

            const updatedWindow = Object.assign({}, updatedWindows[windowIndex]);
            updatedWindow.layout = layoutData;
            const pos = layoutData?.pos_in_scrolling_layout;
            if (Array.isArray(pos)) {
                updatedWindow.layoutColumn = pos[0];
                updatedWindow.layoutRow = pos[1];
                updatedWindow.hasLayoutPosition = true;
            }
            updatedWindows[windowIndex] = updatedWindow;
            hasChanges = true;
        }

        if (hasChanges) {
            scheduleWindowsUpdate(updatedWindows);
        }
    }

    function handleOutputsChanged(data) {
        fetchOutputs();
    }

    function handleOverviewChanged(data) {
        const next = !!data.is_open;
        if (root.inOverview !== next) {
            root.inOverview = next;
        }
    }

    function handleConfigLoaded(data) {
        const failed = !!(data && data.failed);
        root.configLoadFailed = failed;
        root.configError = (failed && data && data.error) ? data.error : "";
    }

    property var _monitorsPowerCallback: null

    function setMonitorsPower(off, callback) {
        const args = ["niri", "msg", "action", off ? "power-off-monitors" : "power-on-monitors"];
        if (!callback) {
            try {
                Quickshell.execDetached(args);
                return true;
            } catch (err) {
                console.warn("NiriDriver: monitor power request failed:", err);
                return false;
            }
        }
        if (monitorsPowerProcess.running)
            return false;
        root._monitorsPowerCallback = callback;
        monitorsPowerProcess.exec(args);
        return true;
    }

    function quitSession() {
        try {
            Quickshell.execDetached(["niri", "msg", "action", "quit", "--skip-confirmation"]);
            return true;
        } catch (err) {
            console.warn("NiriDriver: quit request failed:", err);
            return false;
        }
    }

    Process {
        id: monitorsPowerProcess

        onExited: exitCode => {
            const cb = root._monitorsPowerCallback;
            root._monitorsPowerCallback = null;
            if (cb)
                cb(exitCode);
        }
    }

    Process {
        id: versionProcess
        command: ["niri", "--version"]
        property bool armed: false
        running: root.isNiri && armed
        onRunningChanged: {
            if (running)
                versionWatchdog.restart();
            else
                versionWatchdog.stop();
        }

        stdout: StdioCollector {
            id: versionOutput
        }

        stderr: StdioCollector {
            id: versionError
        }

        onExited: exitCode => {
            if (exitCode === 0 && String(versionOutput.text || "").length > 4096) {
                root.compositorVersion = "";
                root.compositorVersionError = "version response too large";
                root.compositorVersionReady = true;
                return;
            }
            if (exitCode === 0) {
                root.compositorVersion = versionOutput.text.trim();
                root.compositorVersionError = "";
            } else {
                root.compositorVersion = "";
                root.compositorVersionError = versionError.text.trim();
            }
            root.compositorVersionReady = true;
        }
    }

    Timer {
        id: versionWatchdog
        interval: 3000
        repeat: false
        onTriggered: {
            if (!versionProcess.running)
                return;
            versionProcess.running = false;
            root.compositorVersion = "";
            root.compositorVersionError = "version probe timed out";
            root.compositorVersionReady = true;
        }
    }

    function toggleOverview() {
        return send({
            "Action": {
                "ToggleOverview": {}
            }
        });
    }

    function focusWorkspaceById(workspaceId) {
        return send({
            "Action": {
                "FocusWorkspace": {
                    "reference": {
                        "Id": Number(workspaceId)
                    }
                }
            }
        });
    }

    function focusWorkspaceOnOutput(outputName, index) {
        send({
            "Action": {
                "FocusMonitor": {
                    "target": {
                        "Name": String(outputName)
                    }
                }
            }
        });
        return send({
            "Action": {
                "FocusWorkspace": {
                    "reference": {
                        "Index": Math.max(1, Math.round(Number(index) || 1))
                    }
                }
            }
        });
    }

    function focusWorkspaceUp() {
        return send({
            "Action": {
                "FocusWorkspaceUp": {}
            }
        });
    }

    function focusWorkspaceDown() {
        return send({
            "Action": {
                "FocusWorkspaceDown": {}
            }
        });
    }

    function scrollWorkspaceContent(direction) {
        if (direction < 0) {
            return send({
                "Action": {
                    "FocusColumnLeft": {}
                }
            });
        }
        return send({
            "Action": {
                "FocusColumnRight": {}
            }
        });
    }

    function switchKeyboardLayout() {
        return send({
            "Action": {
                "SwitchLayout": {
                    "layout": "Next"
                }
            }
        });
    }

    function focusWindow(windowId) {
        return send({
            "Action": {
                "FocusWindow": {
                    "id": Number(windowId)
                }
            }
        });
    }

    function closeWindow(windowId) {
        return send({
            "Action": {
                "CloseWindow": {
                    "id": Number(windowId)
                }
            }
        });
    }

    function minimizeWindow(windowId) {
        return false;
    }

    function restoreWindow(windowId, output) {
        return false;
    }

    function setFloatingParallaxOffsets(offsets) {
        return false;
    }

    function setWindowAnimationTargets(screenName, targets) {
        return false;
    }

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

    Component.onCompleted: {
        ShellStartupService.registerQmlResource("NiriDriver", "timer", reconnectTimer);
        ShellStartupService.registerQmlResource("NiriDriver", "timer", fetchOutputsDebounce);
        ShellStartupService.registerQmlResource("NiriDriver", "timer", fetchOutputsWatchdog);
        ShellStartupService.registerQmlResource("NiriDriver", "timer", windowsUpdateTimer);
        ShellStartupService.registerQmlResource("NiriDriver", "process", fetchOutputsProcess);
        ShellStartupService.registerQmlResource("NiriDriver", "process", monitorsPowerProcess);
        ShellStartupService.registerQmlResource("NiriDriver", "process", versionProcess);
        ShellStartupService.registerQmlResource("NiriDriver", "timer", versionWatchdog);
        CompositorDriver.attachDriver(root);
        root.checkEyecareSync();
        Qt.callLater(() => {
            versionProcess.armed = true;
        });
    }

    Component.onDestruction: {
        CompositorDriver.detachDriver(root);
        ShellStartupService.unregisterQmlResources("NiriDriver", [
            { "object": reconnectTimer },
            { "object": fetchOutputsDebounce },
            { "object": fetchOutputsWatchdog },
            { "object": windowsUpdateTimer },
            { "object": fetchOutputsProcess },
            { "object": monitorsPowerProcess },
            { "object": versionProcess },
            { "object": versionWatchdog }
        ]);
        windowsUpdateTimer.stop();
        fetchOutputsDebounce.stop();
        fetchOutputsWatchdog.stop();
        reconnectTimer.stop();
        versionWatchdog.stop();
        eventStreamSocket.connected = false;
        requestSocket.connected = false;
        if (fetchOutputsProcess.running)
            fetchOutputsProcess.running = false;
        if (monitorsPowerProcess.running)
            monitorsPowerProcess.running = false;
        if (versionProcess.running)
            versionProcess.running = false;
        if (effectsCheckProc.running)
            effectsCheckProc.running = false;
        if (eyecareToggleProc.running)
            eyecareToggleProc.running = false;
        if (eyecareTempProc.running)
            eyecareTempProc.running = false;
    }
}
