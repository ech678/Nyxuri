// CompositorDriver (S0-5 / T5): the shell-facing compositor surface.
// Consumers bind to this singleton only; compositor-specific dialects live
// inside shell/plugins/<compositor>/Driver.qml, which register onto this
// facade when mounted by SlotHost for the active session compositor.
// Interface vocabulary stays desktop-intent; no compositor socket/argv/dialect
// belongs here.

pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.commons.i18n
import qs.services
import "../commons/lib/CompositorModel.js" as CompositorModel
import "../commons/lib/CompositorSession.js" as CompositorSession

Singleton {
    id: root

    // Active driver instance registered by the mounted compositor plugin.
    property var _driver: null
    // Narrow read-only escape hatch for same-compositor settings pages (avoids
    // polluting this cross-compositor facade with compositor-specific knobs).
    readonly property var activeDriver: _driver

    ListModel {
        id: emptyWorkspacesModel
    }

    function _envValue(name) {
        return Quickshell.env(String(name || "")) || "";
    }

    readonly property string sessionDesktop: Quickshell.env("XDG_CURRENT_DESKTOP")
        || Quickshell.env("XDG_SESSION_DESKTOP") || ""
    readonly property var sessionResolution: {
        const revision = PluginRegistry.registryRevision;
        const entries = PluginRegistry.compositorPlugins;
        return CompositorSession.resolve(entries, root._envValue, root.sessionDesktop);
    }
    readonly property string sessionCompositor: root.sessionResolution ? root.sessionResolution.domain : ""
    readonly property string compositorLabel: {
        if (_driver && _driver.displayName)
            return _driver.displayName;
        return CompositorSession.label(PluginRegistry.compositorPlugins, root.sessionResolution) || I18n.tr("Compositor");
    }
    readonly property var capabilities: CompositorSession.capabilities(PluginRegistry.compositorPlugins, root.sessionResolution)

    function hasCapability(name) {
        return root.capabilities.indexOf(String(name || "")) !== -1;
    }

    function attachDriver(driver) {
        if (!driver || root._driver === driver)
            return;
        if (root._driver) {
            if (typeof root._driver.keyboardLayoutsChanged === "object") {
                try {
                    root._driver.keyboardLayoutsChanged.disconnect(root.keyboardLayoutsChanged);
                } catch (e) {
                    console.warn("CompositorDriver: disconnect keyboardLayoutsChanged failed:", e);
                }
            }
            if (typeof root._driver.workspacesChanged === "object") {
                try {
                    root._driver.workspacesChanged.disconnect(root.workspacesChanged);
                } catch (e) {
                    console.warn("CompositorDriver: disconnect workspacesChanged failed:", e);
                }
            }
        }
        root._driver = driver;
        if (driver.keyboardLayoutsChanged) {
            try {
                driver.keyboardLayoutsChanged.connect(root.keyboardLayoutsChanged);
            } catch (e) {
                console.warn("CompositorDriver: connect keyboardLayoutsChanged failed:", e);
            }
        }
        if (driver.workspacesChanged) {
            try {
                driver.workspacesChanged.connect(root.workspacesChanged);
            } catch (e) {
                console.warn("CompositorDriver: connect workspacesChanged failed:", e);
            }
        }
        root.driverChanged();
    }

    function detachDriver(driver) {
        if (!driver || root._driver !== driver)
            return;
        if (driver.keyboardLayoutsChanged) {
            try {
                driver.keyboardLayoutsChanged.disconnect(root.keyboardLayoutsChanged);
            } catch (e) {
                console.warn("CompositorDriver: detach keyboardLayoutsChanged failed:", e);
            }
        }
        if (driver.workspacesChanged) {
            try {
                driver.workspacesChanged.disconnect(root.workspacesChanged);
            } catch (e) {
                console.warn("CompositorDriver: detach workspacesChanged failed:", e);
            }
        }
        root._driver = null;
        root.driverChanged();
    }

    signal driverChanged
    signal keyboardLayoutsChanged

    // --- Session & connection state ---
    readonly property bool available: _driver ? !!_driver.available : false
    readonly property bool connected: _driver ? !!_driver.connected : false
    readonly property bool reconnecting: _driver ? !!_driver.reconnecting : false

    // --- Compositor version (probe result; consumers interpret it) ---
    readonly property string compositorVersion: _driver ? (_driver.compositorVersion || "") : ""
    readonly property bool compositorVersionReady: _driver ? !!_driver.compositorVersionReady : false
    readonly property string compositorVersionError: _driver ? (_driver.compositorVersionError || "") : ""

    // --- Capability flags (honest degradation, not wishful defaults) ---
    readonly property bool supportsOverview: _driver ? !!_driver.supportsOverview : false
    readonly property bool supportsSpreadOverview: _driver ? !!_driver.supportsSpreadOverview : false
    readonly property bool supportsMinimize: _driver ? !!_driver.supportsMinimize : false
    readonly property bool supportsMinimizeAnimation: _driver ? !!_driver.supportsMinimizeAnimation : false
    readonly property var minimizeEffects: _driver && _driver.minimizeEffects ? _driver.minimizeEffects : []
    readonly property bool supportsBlurRegions: _driver ? !!_driver.supportsBlurRegions : false
    readonly property bool supportsHotCornersConfig: _driver ? !!_driver.supportsHotCornersConfig : false
    readonly property bool supportsCursorConfig: _driver ? !!_driver.supportsCursorConfig : false
    readonly property bool supportsEffectsConfig: _driver ? !!_driver.supportsEffectsConfig : false
    readonly property bool supportsLayerRulesConfig: _driver ? !!_driver.supportsLayerRulesConfig : false
    readonly property bool supportsShortcutMap: _driver ? !!_driver.supportsShortcutMap : false
    readonly property bool supportsEyecareEffects: _driver ? !!_driver.supportsEyecareEffects : false

    // --- Mirrored state ---
    readonly property var workspaces: _driver && _driver.workspaces ? _driver.workspaces : emptyWorkspacesModel
    readonly property var workspaceList: _driver && _driver.workspaceList ? _driver.workspaceList : []
    readonly property string currentOutput: _driver ? (_driver.currentOutput || "") : ""
    readonly property var outputs: _driver && _driver.outputs ? _driver.outputs : ({ count: 0 })
    readonly property var windows: _driver && _driver.windows ? _driver.windows : []
    readonly property var focusedWindow: _driver ? (_driver.focusedWindow || null) : null
    readonly property bool fullscreenActive: CompositorModel.anyFullscreen(root.windows)
    readonly property bool gameActive: CompositorModel.anyGameFullscreen(root.windows)
    readonly property var fullscreenOutputs: CompositorModel.fullscreenOutputs(root.windows, root.workspaceList)
    readonly property var gameOutputs: CompositorModel.gameOutputs(root.windows, root.workspaceList)
    readonly property var keyboardLayoutNames: _driver && _driver.keyboardLayoutNames ? _driver.keyboardLayoutNames : []
    readonly property int currentKeyboardLayoutIndex: _driver ? Number(_driver.currentKeyboardLayoutIndex || 0) : 0
    readonly property string currentKeyboardLayoutName: _driver ? (_driver.currentKeyboardLayoutName || "") : ""
    readonly property bool inOverview: _driver ? !!_driver.inOverview : false
    readonly property bool configLoadFailed: _driver ? !!_driver.configLoadFailed : false
    readonly property string configError: _driver ? (_driver.configError || "") : ""

    // --- Config integration & shortcut map projection ---
    readonly property bool hotCornersReady: _driver ? !!_driver.hotCornersReady : false
    readonly property bool overviewBackdropDetected: _driver ? !!_driver.overviewBackdropDetected : false
    readonly property bool overviewTransparentDetected: _driver ? !!_driver.overviewTransparentDetected : false
    readonly property bool overviewBackdropProbeComplete: _driver ? !!_driver.overviewBackdropProbeComplete : true
    readonly property string overviewMode: _driver ? (_driver.overviewMode || "") : ""
    readonly property string keyboardSubmap: _driver ? (_driver.keyboardSubmap || "") : ""
    readonly property var screencastState: _driver && _driver.screencastState ? _driver.screencastState : ({
            active: false,
            kind: "",
            target: "",
            following: false,
            serial: 0
        })
    readonly property bool screencastActive: _driver ? !!_driver.screencastActive : false
    readonly property string screencastKind: _driver ? (_driver.screencastKind || "") : ""
    readonly property string screencastTarget: _driver ? (_driver.screencastTarget || "") : ""
    readonly property bool screencastFollowing: _driver ? !!_driver.screencastFollowing : false
    readonly property bool cursorIntegrationReady: _driver ? !!_driver.cursorIntegrationReady : false
    readonly property bool cursorSyncBusy: _driver ? !!_driver.cursorSyncBusy : false
    readonly property string cursorLastError: _driver ? (_driver.cursorLastError || "") : ""
    readonly property bool effectsIntegrationReady: _driver ? !!_driver.effectsIntegrationReady : false
    readonly property bool configBusy: _driver ? !!_driver.configBusy : false
    readonly property string activeConfigFeature: _driver ? (_driver.activeConfigFeature || "") : ""
    readonly property string configFeatureError: _driver ? (_driver.configFeatureError || "") : ""
    readonly property var shortcutEntries: _driver && _driver.shortcutEntries ? _driver.shortcutEntries : []
    readonly property string shortcutModKey: _driver ? (_driver.shortcutModKey || "Super") : "Super"
    readonly property string shortcutError: _driver ? (_driver.shortcutError || "") : ""
    readonly property bool eyecareActive: _driver ? !!_driver.eyecareActive : false
    readonly property bool eyecareManagedByDriver: _driver ? !!_driver.eyecareManagedByDriver : false

    function hasConfigFeature(feature) {
        if (!_driver)
            return false;
        if (feature === "cursor")
            return !!_driver.supportsCursorConfig;
        if (feature === "effects")
            return !!_driver.supportsEffectsConfig;
        if (feature === "layer-rules")
            return !!_driver.supportsLayerRulesConfig;
        if (feature === "hot-corners")
            return !!_driver.supportsHotCornersConfig;
        return false;
    }

    function configState(feature) {
        return _driver && typeof _driver.configState === "function" ? _driver.configState(feature) : "unsupported";
    }

    function configReady(feature) {
        return _driver && typeof _driver.configReady === "function" ? !!_driver.configReady(feature) : false;
    }

    function refreshConfig() {
        if (_driver && typeof _driver.refreshConfig === "function")
            _driver.refreshConfig();
    }

    function setupConfig(feature) {
        if (_driver && typeof _driver.setupConfig === "function")
            _driver.setupConfig(feature);
    }

    function updateConfig(feature) {
        if (_driver && typeof _driver.updateConfig === "function")
            _driver.updateConfig(feature);
    }

    function syncCursorConfig() {
        if (_driver && typeof _driver.syncCursorConfig === "function")
            _driver.syncCursorConfig();
    }

    function setEyecareEnabled(enabled) {
        if (_driver && typeof _driver.setEyecareEnabled === "function")
            return !!_driver.setEyecareEnabled(enabled);
        return false;
    }

    function setEyecareTemperature(temp) {
        if (_driver && typeof _driver.setEyecareTemperature === "function")
            return !!_driver.setEyecareTemperature(temp);
        return false;
    }

    // --- Session verbs ---
    function toggleOverview() {
        return _driver && typeof _driver.toggleOverview === "function" ? _driver.toggleOverview() : false;
    }

    function toggleSpreadOverview() {
        return _driver && typeof _driver.toggleSpreadOverview === "function" ? _driver.toggleSpreadOverview() : false;
    }

    function openSpreadOverview() {
        return _driver && typeof _driver.openSpreadOverview === "function" ? _driver.openSpreadOverview() : false;
    }

    function stopScreencast() {
        return _driver && typeof _driver.stopScreencast === "function" ? _driver.stopScreencast() : false;
    }

    function reconnect() {
        return _driver && typeof _driver.reconnect === "function" ? _driver.reconnect() : false;
    }

    function refreshOutputs() {
        if (_driver && typeof _driver.refreshOutputs === "function")
            _driver.refreshOutputs();
    }

    // End the compositor session (logout). Fire-and-forget: the request is
    // detached so it survives the shell's own teardown.
    function quitSession() {
        return _driver && typeof _driver.quitSession === "function" ? _driver.quitSession() : false;
    }

    // Monitor power. Pass a callback(exitCode) for managed use (idle policy
    // needs the outcome); omit it for fire-and-forget (idle teardown).
    function setMonitorsPower(off, callback) {
        return _driver && typeof _driver.setMonitorsPower === "function" ? _driver.setMonitorsPower(off, callback) : false;
    }

    // --- Window & workspace verbs ---
    function focusWorkspaceById(workspaceId) {
        return _driver && typeof _driver.focusWorkspaceById === "function" ? _driver.focusWorkspaceById(workspaceId) : false;
    }

    function focusWorkspaceOnOutput(outputName, index) {
        return _driver && typeof _driver.focusWorkspaceOnOutput === "function" ? _driver.focusWorkspaceOnOutput(outputName, index) : false;
    }

    function focusWorkspaceUp() {
        return _driver && typeof _driver.focusWorkspaceUp === "function" ? _driver.focusWorkspaceUp() : false;
    }

    function focusWorkspaceDown() {
        return _driver && typeof _driver.focusWorkspaceDown === "function" ? _driver.focusWorkspaceDown() : false;
    }

    function scrollWorkspaceContent(direction) {
        return _driver && typeof _driver.scrollWorkspaceContent === "function" ? _driver.scrollWorkspaceContent(direction) : false;
    }

    function switchKeyboardLayout() {
        return _driver && typeof _driver.switchKeyboardLayout === "function" ? _driver.switchKeyboardLayout() : false;
    }

    function focusWindow(windowId) {
        return _driver && typeof _driver.focusWindow === "function" ? _driver.focusWindow(windowId) : false;
    }

    function closeWindow(windowId) {
        return _driver && typeof _driver.closeWindow === "function" ? _driver.closeWindow(windowId) : false;
    }

    function minimizeWindow(windowId) {
        return _driver && typeof _driver.minimizeWindow === "function" ? _driver.minimizeWindow(windowId) : false;
    }

    function restoreWindow(windowId, output) {
        return _driver && typeof _driver.restoreWindow === "function" ? _driver.restoreWindow(windowId, output) : false;
    }

    function setFloatingParallaxOffsets(offsets) {
        return _driver && typeof _driver.setFloatingParallaxOffsets === "function" ? _driver.setFloatingParallaxOffsets(offsets) : false;
    }

    function setWindowAnimationTargets(screenName, targets) {
        return _driver && typeof _driver.setWindowAnimationTargets === "function" ? _driver.setWindowAnimationTargets(screenName, targets) : false;
    }

    // --- Queries ---
    function windowById(id) {
        return _driver && typeof _driver.windowById === "function" ? _driver.windowById(id) : null;
    }

    function workspacesForOutput(outputName) {
        return _driver && typeof _driver.workspacesForOutput === "function" ? _driver.workspacesForOutput(outputName) : [];
    }

    function activeWorkspaceForOutput(outputName) {
        return _driver && typeof _driver.activeWorkspaceForOutput === "function" ? _driver.activeWorkspaceForOutput(outputName) : null;
    }

    function windowsForWorkspace(wsId) {
        return _driver && typeof _driver.windowsForWorkspace === "function" ? _driver.windowsForWorkspace(wsId) : [];
    }

    function fullscreenToplevelOnScreen(outputName) {
        return _driver && typeof _driver.fullscreenToplevelOnScreen === "function" ? !!_driver.fullscreenToplevelOnScreen(outputName) : false;
    }

    function searchWindows(query) {
        return _driver && typeof _driver.searchWindows === "function" ? _driver.searchWindows(query) : [];
    }

    function outputSnapshot() {
        return _driver && typeof _driver.outputSnapshot === "function" ? _driver.outputSnapshot() : [];
    }
}
