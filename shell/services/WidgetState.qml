pragma Singleton
import QtQuick
import "../commons/SidebarPolicy.js" as SidebarPolicy

QtObject {
    id: root

    property var _sidebarState: SidebarPolicy.initialState()
    readonly property var sidebarState: root._sidebarState
    property bool brightnessLocked: false
    property bool volumeLocked: false
    property bool micLocked: false
    property real lockedSinkVolume: 0

    // The shared host owns both panels on the same retained output.
    property string sidebarScreenName: ""
    property bool sidebarPresentationActive: false

    readonly property bool anySidebarOpen: root._anySidebarOpen()
    readonly property bool sidebarPopupInhibited: SidebarPolicy.popupInhibited(root._sidebarState)
    readonly property bool dashboardSidebarOpen: root.isSidebarOpen("dashboard")
    readonly property string dashboardSidebarView: root.sidebarView("dashboard")
    readonly property bool quickSettingsOpen: root.isSidebarOpen("quicksettings")
    readonly property string quickSettingsView: root.sidebarView("quicksettings")
    readonly property string quickSettingsScreenName: root.sidebarScreenNameFor("quicksettings")

    signal sidebarOpenChanged(string role, bool open)
    signal sidebarViewChanged(string role, string view)
    signal sidebarScreenChanged(string role, string screenName)
    signal transientSurfacesDismissRequested
    signal soundLockShakeRequested

    function _roleId(role) {
        const entry = SidebarPolicy.resolveRole(role);
        return entry ? entry.id : "";
    }

    function refreshExtensionRoles(rows) {
        const before = SidebarPolicy.roleIds();
        SidebarPolicy.setExtensionRoles(rows);
        const after = SidebarPolicy.roleIds();
        const next = Object.assign({}, root._sidebarState);
        for (let i = 0; i < after.length; ++i) {
            if (next[after[i]] === undefined)
                next[after[i]] = {
                    open: false,
                    view: SidebarPolicy.defaultView(after[i]),
                    screenName: ""
                };
        }
        let dropped = false;
        for (const key of Object.keys(next)) {
            if (after.indexOf(key) === -1) {
                delete next[key];
                dropped = true;
            }
        }
        if (dropped || JSON.stringify(before) !== JSON.stringify(after))
            root._sidebarState = next;
    }

    function _roleState(roleId) {
        const current = root._sidebarState[roleId];
        return current ? current : {
            open: false,
            view: SidebarPolicy.defaultView(roleId),
            screenName: ""
        };
    }

    function _anySidebarOpen() {
        const ids = SidebarPolicy.roleIds();
        for (let i = 0; i < ids.length; ++i) {
            if (root.isSidebarOpen(ids[i]))
                return true;
        }
        return false;
    }

    function isSidebarOpen(role) {
        const roleId = root._roleId(role);
        return roleId !== "" && root._roleState(roleId).open === true;
    }

    function sidebarView(role) {
        const roleId = root._roleId(role);
        if (roleId === "")
            return "";
        const current = root._sidebarState[roleId];
        return current && current.view ? current.view : SidebarPolicy.defaultView(roleId);
    }

    function sidebarScreenNameFor(role) {
        const roleId = root._roleId(role);
        return roleId === "" ? "" : String(root._roleState(roleId).screenName || "");
    }

    function sidebarOpenOnScreen(role, screenName) {
        const roleId = root._roleId(role);
        if (roleId === "" || !root.isSidebarOpen(roleId))
            return false;
        const roleScreen = root.sidebarScreenNameFor(roleId);
        const activeScreen = roleScreen !== "" ? roleScreen : root.sidebarScreenName;
        return activeScreen === String(screenName || "");
    }

    function sidebarOpenStatesOnScreen(screenName) {
        const out = {};
        const ids = SidebarPolicy.roleIds();
        for (let i = 0; i < ids.length; ++i)
            out[ids[i]] = root.sidebarOpenOnScreen(ids[i], screenName);
        return out;
    }

    function setSidebarOpen(role, open) {
        const roleId = root._roleId(role);
        if (roleId === "")
            return false;
        const current = root._roleState(roleId);
        const nextOpen = !!open;
        if (current.open === nextOpen && (nextOpen || current.screenName === ""))
            return true;
        const next = Object.assign({}, root._sidebarState);
        next[roleId] = Object.assign({}, current, {
            open: nextOpen,
            screenName: nextOpen ? current.screenName : ""
        });
        const openChanged = current.open !== nextOpen;
        const screenChanged = current.screenName !== next[roleId].screenName;
        root._sidebarState = next;
        if (openChanged)
            root.sidebarOpenChanged(roleId, nextOpen);
        if (screenChanged)
            root.sidebarScreenChanged(roleId, next[roleId].screenName);
        return true;
    }

    function setSidebarView(role, view) {
        const roleId = root._roleId(role);
        if (roleId === "")
            return false;
        const normalized = SidebarPolicy.normalizeView(roleId, view);
        if (normalized === "")
            return false;
        const current = root._roleState(roleId);
        if (current.view === normalized)
            return true;
        const next = Object.assign({}, root._sidebarState);
        next[roleId] = Object.assign({}, current, { view: normalized });
        root._sidebarState = next;
        root.sidebarViewChanged(roleId, normalized);
        return true;
    }

    function setSidebarScreenName(role, screenName) {
        const roleId = root._roleId(role);
        if (roleId === "")
            return false;
        const current = root._roleState(roleId);
        const nextName = String(screenName || "");
        if (current.screenName === nextName)
            return true;
        const next = Object.assign({}, root._sidebarState);
        next[roleId] = Object.assign({}, current, { screenName: nextName });
        root._sidebarState = next;
        root.sidebarScreenChanged(roleId, nextName);
        return true;
    }

    function sidebarHasPriority(screenName) {
        return screenName !== "" && sidebarPresentationActive && sidebarScreenName === screenName;
    }

    function closeAllPopups() {
        const ids = SidebarPolicy.roleIds();
        for (let i = 0; i < ids.length; ++i)
            root.setSidebarOpen(ids[i], false);
        transientSurfacesDismissRequested();
    }
}
