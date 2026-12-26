pragma Singleton

import QtQuick
import Quickshell
import qs.services
import "../commons/SidebarPolicy.js" as SidebarPolicy
import "ActionGatewayPolicy.js" as Policy

Singleton {
    id: root

    property var _hostValues: ({})
    property var _hostOwners: ({})
    readonly property var sessionLocker: root._hostValues.sessionLocker || null
    readonly property var settingsHost: root._hostValues.settingsHost || null
    readonly property var sidebarHost: root._hostValues.sidebarHost || null
    readonly property var islandHost: root._hostValues.islandHost || null
    readonly property var launcherHost: root._hostValues.launcherHost || null
    readonly property var clipboardHost: root._hostValues.clipboardHost || null
    readonly property var wallpaperHost: root._hostValues.wallpaperHost || null
    readonly property var sceneHost: root._hostValues.sceneHost || null
    readonly property var powerHost: root._hostValues.powerHost || null
    property var _intentHandlers: ({})

    function registerHost(role, host, owner) {
        const check = Policy.checkHostRegistration(role, owner);
        if (!host || !check.ok) {
            console.warn("[ActionGateway] Refused host registration:", role, "owner:", owner, "reason:", check.reason || "invalid-host");
            return false;
        }
        const key = String(role);
        const nextValues = Object.assign({}, root._hostValues);
        nextValues[key] = host;
        const nextOwners = Object.assign({}, root._hostOwners);
        nextOwners[key] = String(owner).trim();
        root._hostValues = nextValues;
        root._hostOwners = nextOwners;
        return true;
    }

    function unregisterHost(role, host, owner) {
        const key = String(role || "");
        const current = root._hostValues[key];
        if (current === undefined || current === null)
            return false;
        if (host !== undefined && host !== null && current !== host)
            return false;
        if (String(owner || "").trim() !== String(root._hostOwners[key] || ""))
            return false;
        const nextValues = Object.assign({}, root._hostValues);
        delete nextValues[key];
        const nextOwners = Object.assign({}, root._hostOwners);
        delete nextOwners[key];
        root._hostValues = nextValues;
        root._hostOwners = nextOwners;
        return true;
    }

    function registerIntentHandler(target, handler, owner) {
        if (!target || typeof handler !== "function")
            return false;
        const key = String(target);
        const existing = root._intentHandlers[key];
        const existingOwner = existing && typeof existing === "object" ? existing.owner : undefined;
        const check = Policy.checkIntentRegistration(key, owner, existingOwner);
        if (!check.ok) {
            console.warn("[ActionGateway] Refused intent handler for", key, "owner:", owner, "reason:", check.reason);
            return false;
        }
        const next = Object.assign({}, root._intentHandlers);
        next[key] = {handler: handler, owner: String(owner || "").trim()};
        root._intentHandlers = next;
        return true;
    }

    function unregisterIntentHandler(target, owner) {
        const key = String(target || "");
        const existing = root._intentHandlers[key];
        if (!key || existing === undefined)
            return false;
        const check = Policy.checkIntentRemoval(key, owner, existing.owner);
        if (!check.ok) {
            console.warn("[ActionGateway] Refused intent handler removal for", key, "owner:", owner, "reason:", check.reason);
            return false;
        }
        const next = Object.assign({}, root._intentHandlers);
        delete next[key];
        root._intentHandlers = next;
        return true;
    }

    function unregisterHandlersFor(owner) {
        const result = Policy.unregisterHandlersFor(root._intentHandlers, owner);
        if (!result.removed)
            return false;
        root._intentHandlers = result.handlers;
        return true;
    }

    // Safety fact owned by the lock unit: true while a session lock is held.
    // ActionGateway.unitProtected owns the teardown/disable guard for SlotHost
    // and UnitControlService; file watching freezes for the same duration.
    readonly property string lockUnitId: "shell.lock"
    readonly property bool lockEngaged: root.sessionLocker ? root.sessionLocker.active : false

    function unitProtected(unitId) {
        return root.lockEngaged && String(unitId || "") === root.lockUnitId;
    }

    property string pendingSecurePowerAction: ""

    Connections {
        target: root.sessionLocker
        function onSecured() {
            root.runSecurePowerAction(true);
        }
        function onActiveChanged() {
            if (root.sessionLocker && !root.sessionLocker.active) {
                pendingSecurePowerTimer.stop();
                root.pendingSecurePowerAction = "";
            }
        }
    }

    signal sessionOpenRequested(var screen)
    signal sessionCloseRequested
    signal sessionToggleRequested(var screen)
    signal settingsOpenRequested(string pageId)
    signal settingsCloseRequested
    signal settingsToggleRequested(string pageId)
    signal settingsSearchRequested(string searchId)

    // A secure power action must be confirmed by the session lock within this
    // window. Otherwise it is dropped, so it can never fire on an unrelated
    // secured() much later (e.g. the next idle lock).
    Timer {
        id: pendingSecurePowerTimer

        interval: 8000
        onTriggered: {
            if (root.pendingSecurePowerAction === "")
                return;
            console.warn("[ActionGateway] Dropped secure power action, lock never secured:", root.pendingSecurePowerAction);
            root.pendingSecurePowerAction = "";
        }
    }

    function requestSessionOpen(screen) {
        root.sessionOpenRequested(screen);
        return true;
    }

    function requestSessionClose() {
        root.sessionCloseRequested();
        return true;
    }

    function requestSessionToggle(screen) {
        root.sessionToggleRequested(screen);
        return true;
    }

    function requestSettingsOpen(pageId) {
        if (root.settingsHost)
            return root.settingsHost.open(pageId || "");
        root.settingsOpenRequested(pageId || "");
        return true;
    }

    function requestSettingsClose() {
        if (root.settingsHost)
            return root.settingsHost.close();
        root.settingsCloseRequested();
        return true;
    }

    function requestSettingsToggle(pageId) {
        if (root.settingsHost)
            return root.settingsHost.toggle(pageId || "");
        root.settingsToggleRequested(pageId || "");
        return true;
    }

    function requestSettingsSearch(searchId) {
        root.settingsSearchRequested(searchId || "");
        return true;
    }

    function requestHostSettings(host) {
        const route = host && host.settingsRouteId ? String(host.settingsRouteId) : "";
        return route !== "" ? root.requestSettingsOpen(route) : false;
    }

    function requestPowerSettings() {
        return root.requestHostSettings(root.powerHost);
    }

    function requestSidebarToggle(target) {
        if (!root.sidebarHost)
            return false;
        return root.sidebarHost.toggleSidebar(target || SidebarPolicy.defaultRole()) !== "INVALID_SIDE";
    }

    function refreshSidebarRoles(rows) {
        SidebarPolicy.setExtensionRoles(rows);
    }

    function requestSidebarOpen(target, view) {
        if (!root.sidebarHost)
            return false;
        const request = SidebarPolicy.openRequest(target || SidebarPolicy.defaultRole(), view);
        if (!request)
            return false;
        const screenName = root.sidebarHost.screen ? String(root.sidebarHost.screen.name || "") : "";
        return root.requestSidebarOpenOnScreen(request.role, request.view, screenName);
    }

    function requestSidebarOpenOnScreen(target, view, screenName) {
        if (!root.sidebarHost)
            return false;
        const request = SidebarPolicy.openOnScreen(target, view);
        if (!request)
            return false;
        const result = String(root.sidebarHost.openOnScreen(request.role, request.view, screenName) || "");
        return result !== "INVALID_SIDE" && result !== "INVALID_VIEW" && result !== "SCREEN_UNAVAILABLE";
    }

    function requestSidebarToggleOnScreen(target, screenName) {
        if (!root.sidebarHost)
            return false;
        const requested = target || SidebarPolicy.defaultRole();
        const role = SidebarPolicy.normalizeTarget(requested);
        if (role === "")
            return false;
        const open = root.sidebarHost.sidebarOpen(requested);
        if (open === null)
            return false;
        if (open) {
            root.sidebarHost.setSidebarOpen(role, false);
            return true;
        }
        const currentView = SidebarPolicy.normalizeView(role, WidgetState.sidebarView(role));
        const view = SidebarPolicy.targetView(requested) || currentView || SidebarPolicy.defaultView(role);
        return root.requestSidebarOpenOnScreen(role, view, String(screenName || ""));
    }

    function requestLauncherToggle() {
        if (!root.launcherHost)
            return false;
        root.launcherHost.toggleWindow();
        return true;
    }

    // Cross-domain desktop intents route here (unit-model.md §6). Covers
    // the gateway-owned intents; module-level capabilities (wallpaper
    // catalog actions, shortcut map) are bridged by the host's search
    // executor, which delegates everything else to this function.
    // Result semantics: "dispatch accepted", not "command completed".
    function executeIntent(action) {
        if (!action || !action.target)
            return false;
        const target = String(action.target);
        const entry = root._intentHandlers[target];
        if (entry && typeof entry.handler === "function")
            return Boolean(entry.handler(action));
        switch (target) {
        case "lock":
            return root.powerAction("lock", "launcher:search");
        case "island":
            return root.islandHost ? (root.islandHost.invoke(action.method) !== "ISLAND_UNAVAILABLE") : false;
        case "sidebar":
            {
                const arg = Array.isArray(action.args) && action.args.length > 0 ? String(action.args[0] || "") : String(action.argument || SidebarPolicy.defaultRole());
                const method = String(action.method || "toggle");
                if (method === "open") {
                    return root.requestSidebarOpen(arg, "");
                }
                if (method === "close") {
                    if (!root.sidebarHost)
                        return false;
                    const closed = String(root.sidebarHost.setSidebarOpen(arg, false) || "");
                    return closed !== "INVALID_SIDE";
                }
                return root.requestSidebarToggle(arg || SidebarPolicy.defaultRole());
            }
        case "launcher":
            if (!root.launcherHost)
                return false;
            root.launcherHost.toggleWindow();
            return true;
        case "settings":
            return root.requestSettingsOpen(action.argument || "");
        case "clipboard":
            if (!root.clipboardHost)
                return false;
            root.clipboardHost.toggle();
            return true;
        case "power-menu":
            return root.requestSessionOpen();
        default:
            {
                const method = String(action.method || "");
                if (!method)
                    return false;
                const argv = [Paths.shareRoot + "/nyxuri-shell", "--ipc", target, method];
                if (Array.isArray(action.args)) {
                    for (let i = 0; i < action.args.length; i++)
                        argv.push(String(action.args[i]));
                }
                return root.execute(argv, "intent:" + target);
            }
        }
    }

    // Result semantics: the boolean return value means "dispatch accepted",
    // not "command completed". execDetached is fire-and-forget; callers that
    // need user-visible outcome report it themselves (notify-send etc.).
    // Parameter shape: args must be a non-empty argument array (never a shell
    // string); owner must be a non-empty identifier (audited as LIFE001).
    function execute(args, owner) {
        if (!args || !Array.isArray(args) || args.length === 0) {
            console.warn("[ActionGateway] Invalid execution args:", JSON.stringify(args), "from owner:", owner);
            return false;
        }

        try {
            const cacheHome = String(Paths.xdgCacheHome || "");
            const launchArgs = cacheHome
                ? ["env", "-u", "QML_DISK_CACHE_PATH", "XDG_CACHE_HOME=" + cacheHome].concat(args)
                : args;
            Quickshell.execDetached(launchArgs);
            return true;
        } catch (err) {
            console.error("[ActionGateway] Failed to execute:", JSON.stringify(args), "Error:", err);
            return false;
        }
    }

    function runSecurePowerAction(force) {
        if (root.pendingSecurePowerAction === "")
            return;

        if (!force && root.sessionLocker && !root.sessionLocker.secure) {
            console.warn("[ActionGateway] Waiting for session locker to secure before", root.pendingSecurePowerAction);
            return;
        }

        const action = root.pendingSecurePowerAction;
        pendingSecurePowerTimer.stop();
        root.pendingSecurePowerAction = "";
        root.execute(["systemctl", action], "session:secure-power");
    }

    function requestSecurePowerAction(action) {
        if (root.pendingSecurePowerAction !== "")
            return;

        root.requestSessionClose();

        // shell.lock off: the secure handshake has no owner. Degrade
        // honestly — run the power action directly instead of parking it
        // behind a `secured()` that can never fire.
        if (!root.sessionLocker) {
            root.pendingSecurePowerAction = action;
            root.runSecurePowerAction(true);
            return;
        }

        const result = root.sessionLocker.open();
        if (result !== "LOCKED" && result !== "ALREADY_LOCKED") {
            console.warn("[ActionGateway] Locker refused lock before", action, "Result:", result);
            return;
        }

        root.pendingSecurePowerAction = action;
        pendingSecurePowerTimer.restart();
        if (root.sessionLocker && root.sessionLocker.secure) {
            root.runSecurePowerAction(true);
        }
    }

    // Power actions: "lock" | "logout" | "suspend" | "poweroff" | "hibernate"
    // | "reboot". Returns "dispatch accepted" (see execute()). suspend and
    // hibernate are deferred behind the secure lock and fire only once the
    // locker reports secured; an unsecured lock within 8s drops the pending
    // action (see requestSecurePowerAction).
    function powerAction(action, owner) {
        owner = owner || "session";
        switch (action) {
        case "lock":
            if (root.sessionLocker) {
                const res = root.sessionLocker.open();
                return res === "LOCKED" || res === "ALREADY_LOCKED";
            }
            return false;
        case "logout":
            return CompositorDriver.quitSession();
        case "suspend":
            root.requestSecurePowerAction("suspend");
            return true;
        case "poweroff":
            return root.execute(["systemctl", "poweroff"], owner);
        case "hibernate":
            root.requestSecurePowerAction("hibernate");
            return true;
        case "reboot":
            return root.execute(["systemctl", "reboot"], owner);
        default:
            console.warn("[ActionGateway] Unknown power action:", action, "from owner:", owner);
            return false;
        }
    }

    function launchApp(desktopFileOrCommand, args, owner) {
        owner = owner || "launcher";
        if (!desktopFileOrCommand || desktopFileOrCommand.trim() === "")
            return false;

        const target = desktopFileOrCommand.trim();
        if (target.endsWith(".desktop")) {
            return root.execute(["gio", "launch", target], owner);
        }

        const fullArgs = [target].concat(args || []);
        return root.execute(fullArgs, owner);
    }
}
