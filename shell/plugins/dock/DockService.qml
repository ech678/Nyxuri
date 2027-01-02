pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.commons
import qs.services
import qs.services.shell
import "DockModel.js" as DockModel
import qs.commons.i18n

Singleton {
    id: root

    readonly property string filePath: ConfigService.filePath
    readonly property int revision: root._revision
    readonly property bool enabled: StateProjection.isEnabled("dock")
    onEnabledChanged: root.rebuild()

    // Dock options (persisted via ConfigService under [dock.options])
    readonly property string position: root._options.position
    readonly property string style: root._options.style
    readonly property string revealMode: root._options.revealMode
    readonly property int iconSize: root._options.iconSize
    readonly property int dockHeight: root._options.dockHeight
    readonly property bool showBackground: root._options.showBackground
    readonly property real opacity: root._options.opacity
    readonly property bool blurEnabled: root._options.blurEnabled
    readonly property int edgeMargin: root._options.edgeMargin
    readonly property bool enableDragReorder: root._options.enableDragReorder
    readonly property bool smartIndicator: root._options.smartIndicator
    readonly property bool showAllWindowDots: root._options.showAllWindowDots
    readonly property bool showOnOverview: root._options.showOnOverview
    readonly property int revealDelayMs: root._options.revealDelayMs

    // Live compositor state (projected from CompositorDriver only)
    readonly property var focusedWindow: CompositorDriver.focusedWindow
    readonly property int focusedWindowId: focusedWindow && focusedWindow.id !== undefined ? Number(focusedWindow.id) : -1
    readonly property bool hasActiveWindow: focusedWindow !== null && focusedWindow !== undefined
    readonly property bool screenLocked: GlobalStates.screenLocked

    // Reactive item model & live window map
    property var dockItems: []
    property var toplevelsByKey: ({})

    property bool ready: false
    property bool writable: false
    property string configError: ""
    property var _options: DockModel.defaults()
    property var _pinned: [
        {
            kind: "app",
            desktopId: "org.nyxuri.Settings"
        }
    ]
    property var _runningOrder: []
    property var _windowsByKey: ({})
    property var _focusOrder: ({})
    property var _pendingLaunches: ({})
    property int _focusSerial: 0
    property string _focusedWindowIdStr: ""
    property int _revision: 0

    signal activated(string key)

    ListModel {
        id: entries
    }

    function itemFor(key) {
        return root.dockItems.find(item => item.key === key) || null;
    }

    function windowsFor(key) {
        return (root._windowsByKey[key] || []).slice();
    }

    function _appDisplayName(application, windows, desktopId) {
        if (application && application.name)
            return String(application.name);
        if (windows && windows.length > 0) {
            const first = windows[0];
            if (first.appName)
                return String(first.appName);
            if (first.appId)
                return String(first.appId);
        }
        return String(desktopId || "");
    }

    function _appIconName(application, windows, desktopId) {
        if (application && application.icon)
            return String(application.icon);
        if (windows && windows.length > 0 && windows[0].iconPath)
            return String(windows[0].iconPath);
        return String(desktopId || "");
    }

    function iconSourceFor(iconName, desktopId) {
        const candidate = String(iconName || "").trim();
        if (candidate.length > 0)
            return ApplicationService.iconSource(candidate);
        const app = desktopId ? ApplicationService.findById(desktopId) : null;
        if (app && app.icon)
            return ApplicationService.iconSource(app.icon);
        return ApplicationService.iconSource(desktopId || "application-x-executable");
    }

    function _buildItem(key, application, windows, pinned) {
        const first = windows.length > 0 ? windows[0] : null;
        const id = application ? DockModel.desktopId(application.id) : key.startsWith("app:") ? key.slice(4) : (first ? String(first.appId || "") : "");
        return {
            key: key,
            desktopId: id,
            name: root._appDisplayName(application, windows, id),
            icon: root._appIconName(application, windows, id),
            symbol: String((application && application.symbol) || ""),
            pinned: pinned,
            isSeparator: false,
            available: !!application || windows.length > 0
        };
    }

    function rebuild() {
        if (!root.enabled) {
            if (entries.count > 0)
                entries.clear();
            if (root.dockItems.length > 0)
                root.dockItems = [];
            if (Object.keys(root.toplevelsByKey).length > 0)
                root.toplevelsByKey = ({});
            launchTimeout.stop();
            return;
        }

        const applications = ApplicationService.launcherApplications.filter(application => !application.dragOnly);
        const windows = CompositorDriver.connected ? CompositorDriver.searchWindows("") : [];
        const focusOrder = Object.create(null);
        for (const window of windows)
            focusOrder[window.id] = root._focusOrder[window.id] || 0;
        const focused = windows.find(window => window.isFocused);
        if (focused && String(focused.id) !== root._focusedWindowIdStr)
            focusOrder[focused.id] = ++root._focusSerial;
        root._focusedWindowIdStr = focused ? String(focused.id) : "";
        root._focusOrder = focusOrder;

        const groups = DockModel.groupWindows(windows, applications, focusOrder);
        const pending = DockModel.pendingLaunches(root._pendingLaunches, groups, Date.now());
        root._pendingLaunches = pending;

        const byKey = Object.create(null);
        for (const key of Object.keys(groups))
            byKey[key] = groups[key].windows;
        root._windowsByKey = byKey;

        const nextItems = [];
        const used = new Set();

        // 1. Pinned apps (keep configured order; skip uninstalled only if not running)
        for (const pinned of root._pinned) {
            const key = DockModel.pinnedKey(pinned);
            const app = ApplicationService.findById(pinned.desktopId);
            const wins = byKey[key] || [];
            if (!app && wins.length === 0)
                continue;
            used.add(key);
            nextItems.push(root._buildItem(key, app, wins, true));
        }

        // 2. Unpinned running apps in stable first-seen order
        const runningKeys = Object.keys(groups).filter(key => !used.has(key));
        const runningSet = new Set(runningKeys);
        const nextRunningOrder = root._runningOrder.filter(key => runningSet.has(key));
        for (const key of runningKeys) {
            if (nextRunningOrder.indexOf(key) < 0)
                nextRunningOrder.push(key);
        }
        root._runningOrder = nextRunningOrder;

        // Pending launches that are not yet running or pinned
        const pendingKeys = Object.keys(pending).filter(key => !used.has(key) && !runningSet.has(key));

        if (nextItems.length > 0 && (nextRunningOrder.length > 0 || pendingKeys.length > 0)) {
            nextItems.push({
                key: "separator",
                desktopId: "",
                name: "",
                icon: "",
                symbol: "",
                pinned: false,
                isSeparator: true,
                available: true
            });
        }

        for (const key of nextRunningOrder) {
            nextItems.push(root._buildItem(key, groups[key].application, groups[key].windows, false));
            used.add(key);
        }

        for (const key of pendingKeys) {
            const app = ApplicationService.findById(key.slice(4));
            nextItems.push(root._buildItem(key, app, [], false));
            used.add(key);
        }

        const tlMap = {};
        for (const item of nextItems)
            tlMap[item.key] = item.isSeparator ? [] : (byKey[item.key] || []);
        root.toplevelsByKey = tlMap;

        if (!DockModel.itemsEqual(root.dockItems, nextItems))
            root.dockItems = nextItems;

        root._revision++;
        launchTimeout.running = Object.keys(pending).length > 0;
    }

    function launch(keyOrDesktopId) {
        const raw = String(keyOrDesktopId || "");
        const item = root.itemFor(raw);
        const desktopId = item ? item.desktopId : DockModel.desktopId(raw.startsWith("app:") ? raw.slice(4) : raw);
        if (!desktopId)
            return false;
        const key = "app:" + desktopId;
        if (root._pendingLaunches[key] && root._pendingLaunches[key].deadline > Date.now())
            return true;
        const initialWindows = root.windowsFor(key).map(window => String(window.id));
        if (!SpotlightAppUsage.launch(desktopId))
            return false;
        if (desktopId !== ApplicationService.settingsApplication.id) {
            const next = Object.assign({}, root._pendingLaunches);
            next[key] = {
                deadline: Date.now() + 12000,
                windowIds: initialWindows
            };
            root._pendingLaunches = next;
        }
        root.rebuild();
        return true;
    }

    function activate(key) {
        const windows = root.windowsFor(key);
        if (windows.length === 0)
            return root.launch(key);
        const ok = root.focusWindow(windows[0].id);
        if (ok)
            root.activated(key);
        return ok;
    }

    function focusWindow(windowId) {
        if (!CompositorDriver.connected)
            return false;
        const win = CompositorDriver.windowById(windowId);
        if (!win || !win.id)
            return false;
        return CompositorDriver.focusWindow(win.id);
    }

    function closeWindow(windowId) {
        return CompositorDriver.connected && CompositorDriver.closeWindow(windowId);
    }

    function closeAllWindows(key) {
        if (!CompositorDriver.connected)
            return false;
        const wins = root.windowsFor(key);
        let any = false;
        for (const w of wins) {
            if (CompositorDriver.closeWindow(w.id))
                any = true;
        }
        return any;
    }

    function toggleOverview() {
        return CompositorDriver.toggleOverview();
    }

    function desktopActions(desktopId) {
        if (!desktopId)
            return [];
        return ApplicationService.actionsForApplication(desktopId);
    }

    function launchDesktopAction(desktopId, actionId) {
        if (!desktopId || !actionId)
            return false;
        return ApplicationService.launchApplicationAction(desktopId, actionId);
    }

    property bool _hasUnpersistedPreview: false

    function setOption(name, value, persist) {
        const normalized = DockModel.option(name, value);
        if (!root.ready || normalized === undefined)
            return false;
        const commit = persist !== false;
        if (root._options[name] === normalized) {
            if (commit && root._hasUnpersistedPreview) {
                root._hasUnpersistedPreview = false;
                root.save();
            }
            return true;
        }
        const next = Object.assign({}, root._options);
        next[name] = normalized;
        root._options = next;
        if (name !== "opacity")
            root.rebuild();
        if (commit) {
            root._hasUnpersistedPreview = false;
            root.save();
        } else {
            root._hasUnpersistedPreview = true;
        }
        return true;
    }

    function commitPinned(next) {
        if (!root.ready || next.length > 128)
            return false;
        root._pinned = next;
        root.rebuild();
        root.save();
        return true;
    }

    function pin(identifier, index) {
        const application = ApplicationService.findById(identifier);
        if (!application || application.dragOnly)
            return false;
        const id = DockModel.desktopId(application.id);
        const key = "app:" + id;
        if (root._pinned.some(entry => DockModel.pinnedKey(entry) === key))
            return true;
        const next = root._pinned.slice();
        const insertAt = typeof index === "number" && isFinite(index) && index >= 0 ? Math.min(next.length, Math.floor(index)) : next.length;
        next.splice(insertAt, 0, {
            kind: "app",
            desktopId: id
        });
        return root.commitPinned(next);
    }

    function unpin(keyOrDesktopId) {
        const raw = String(keyOrDesktopId || "");
        const key = raw.startsWith("app:") ? raw : "app:" + DockModel.desktopId(raw);
        const next = root._pinned.filter(entry => DockModel.pinnedKey(entry) !== key);
        return next.length !== root._pinned.length && root.commitPinned(next);
    }

    function togglePin(keyOrDesktopId) {
        const raw = String(keyOrDesktopId || "");
        const item = root.itemFor(raw);
        if (item && item.pinned)
            return root.unpin(item.key);
        const targetId = item ? item.desktopId : DockModel.desktopId(raw.startsWith("app:") ? raw.slice(4) : raw);
        const key = "app:" + targetId;
        if (root._pinned.some(entry => DockModel.pinnedKey(entry) === key))
            return root.unpin(key);
        return root.pin(targetId);
    }

    function reorderApps(fromKey, toKey) {
        if (!fromKey || !toKey || fromKey === toKey)
            return false;
        const fromItem = root.itemFor(fromKey);
        const toItem = root.itemFor(toKey);
        if (!fromItem || !toItem || fromItem.isSeparator || toItem.isSeparator)
            return false;

        if (fromItem.pinned && toItem.pinned) {
            const next = DockModel.movePinned(root._pinned, fromItem.key, toItem.key);
            return next !== null && root.commitPinned(next);
        }

        if (!fromItem.pinned && toItem.pinned) {
            // Dragging a running app into the pinned section pins it at that position.
            const targetIdx = root._pinned.findIndex(entry => DockModel.pinnedKey(entry) === toItem.key);
            if (targetIdx < 0)
                return false;
            return root.pin(fromItem.desktopId, targetIdx);
        }

        if (!fromItem.pinned && !toItem.pinned) {
            const fromIdx = root._runningOrder.indexOf(fromItem.key);
            const toIdx = root._runningOrder.indexOf(toItem.key);
            if (fromIdx >= 0 && toIdx >= 0) {
                const next = root._runningOrder.slice();
                const moved = next.splice(fromIdx, 1)[0];
                next.splice(toIdx, 0, moved);
                root._runningOrder = next;
                root.rebuild();
                return true;
            }
        }
        return false;
    }

    function save() {
        if (!root.ready || !root.writable)
            return;
        ConfigService.updateSection("dock", {
            "schemaVersion": 1,
            "options": root._options,
            "pinned": root._pinned
        });
    }

    function loadFromConfigStore() {
        const dockData = ConfigService.getSection("dock", null);
        if (dockData) {
            const config = DockModel.decodeConfig(dockData);
            root.loaded(config, true, config ? "" : I18n.tr("Dock configuration is invalid."));
        } else {
            root.loaded(null, true, "");
        }
    }

    function loaded(config, canWrite, error) {
        if (config) {
            root._options = config.options;
            root._pinned = config.pinned;
        }
        root.writable = canWrite;
        root.configError = error;
        root.ready = true;
        root.rebuild();
    }

    Connections {
        target: ConfigService
        function onConfigLoaded() {
            root.loadFromConfigStore();
        }
        function onSectionChanged(path, data) {
            if (path === "dock")
                root.loadFromConfigStore();
        }
    }

    Timer {
        id: launchTimeout
        interval: 500
        repeat: true
        onTriggered: root.rebuild()
    }

    Connections {
        target: root.enabled ? CompositorDriver : null
        function onWindowsChanged() {
            root.rebuild();
        }
        function onFocusedWindowChanged() {
            root.rebuild();
        }
        function onConnectedChanged() {
            root.rebuild();
        }
    }

    Connections {
        target: root.enabled ? ApplicationService : null
        function onLauncherApplicationsChanged() {
            root.rebuild();
        }
    }

    Connections {
        target: root.enabled ? SpotlightAppUsage : null
        function onRecordsChanged() {
            root.rebuild();
        }
    }

    Component.onCompleted: {
        if (ConfigService.storeReady)
            root.loadFromConfigStore();
        root.rebuild();
    }

    Component.onDestruction: {
        launchTimeout.stop();
    }
}
