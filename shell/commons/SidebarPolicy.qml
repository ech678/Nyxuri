pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import "lib/SidebarPolicy.js" as Impl

// Thin singleton facade over lib/SidebarPolicy.js so deep plugin views import via
// module namespace instead of deep relative paths.
QtObject {
    id: root
    readonly property var roleDefs: Impl.ROLES
    readonly property var roleOrder: Impl.ROLE_ORDER
    readonly property var extensions: Impl.EXTENSIONS
    readonly property var extensionOrder: Impl.EXTENSION_ORDER
    function setExtensionRoles(rows) { return Impl.setExtensionRoles(rows); }
    function extensionIds() { return Impl.extensionIds(); }
    function visibleExtensionRows(rows, isEnabledUnit, dependenciesReady) { return Impl.visibleExtensionRows(rows, isEnabledUnit, dependenciesReady); }
    function normalizeSide(value, fallback) { return Impl.normalizeSide(value, fallback); }
    function roleSide(roleId, positions) { return Impl.roleSide(roleId, positions); }
    function edgePeerPresented(roleId, presented, positions) { return Impl.edgePeerPresented(roleId, presented, positions); }
    function roleIds() { return Impl.roleIds(); }
    function defaultRole() { return Impl.defaultRole(); }
    function roles() { return Impl.roles(); }
    function role(id) { return Impl.role(id); }
    function resolveRole(value) { return Impl.resolveRole(value); }
    function targetView(target) { return Impl.targetView(target); }
    function normalizeTarget(value) { return Impl.normalizeTarget(value); }
    function views(roleId) { return Impl.views(roleId); }
    function viewIds(roleId) { return Impl.viewIds(roleId); }
    function view(roleId, viewId) { return Impl.view(roleId, viewId); }
    function viewFlag(roleId, viewId, flag) { return Impl.viewFlag(roleId, viewId, flag); }
    function viewInhibitsPopup(roleId, viewId) { return Impl.viewInhibitsPopup(roleId, viewId); }
    function viewPrimaryOnly(roleId, viewId) { return Impl.viewPrimaryOnly(roleId, viewId); }
    function popupInhibited(states, views) { return Impl.popupInhibited(states, views); }
    function configViews(roleId) { return Impl.configViews(roleId); }
    function configViewIds(roleId) { return Impl.configViewIds(roleId); }
    function configTargetEntries() { return Impl.configTargetEntries(); }
    function configTargets() { return Impl.configTargets(); }
    function subviewIds(roleId) { return Impl.subviewIds(roleId); }
    function defaultView(roleId) { return Impl.defaultView(roleId); }
    function normalizeView(roleId, viewId) { return Impl.normalizeView(roleId, viewId); }
    function initialState() { return Impl.initialState(); }
    function positionConfig(config) { return Impl.positionConfig(config); }
    function restoredPositions(config) { return Impl.restoredPositions(config); }
    function resolveOpenState(dashboard, quickSettings, preferred, dashboardSide, quickSettingsSide) { return Impl.resolveOpenState(dashboard, quickSettings, preferred, dashboardSide, quickSettingsSide); }
    function openFlag(value) { return Impl.openFlag(value); }
    function resolveSidebarStates(states, preferred, positions) { return Impl.resolveSidebarStates(states, preferred, positions); }
    function edgeOpen(side, dashboard, quickSettings, dashboardSide, quickSettingsSide) { return Impl.edgeOpen(side, dashboard, quickSettings, dashboardSide, quickSettingsSide); }
    function positionsShareEdge(positions) { return Impl.positionsShareEdge(positions); }
    function targetOpen(target, dashboard, quicksettings, view, quickSettingsView) { return Impl.targetOpen(target, dashboard, quicksettings, view, quickSettingsView); }
    function targetOpenState(target, openStates, viewByRole) { return Impl.targetOpenState(target, openStates, viewByRole); }
    function openOnScreen(target, view) { return Impl.openOnScreen(target, view); }
    function openRequest(target, view) { return Impl.openRequest(target, view); }
}
