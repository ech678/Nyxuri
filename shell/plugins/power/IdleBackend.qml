// Fork & Trim: references/noctalia-legacy-v4/Services/Power/IdleService.qml
// SPDX-License-Identifier: MIT
//
// Trimmed & adapted for Nyxuri's shell.power plugin:
// - Kept: guarded Qt.createQmlObject IdleMonitor creation (survives compositors
//   lacking ext-idle-notify-v1), 1s heartbeat idleSeconds counter, fadePending +
//   graceTimer + overlayCleanupTimer + _queuedStages, cancelFade, monitor restore.
// - Adapted: unified ConfigService [idle] section ({ enabled, fadeDuration,
//   behaviors }), argv-only command execution via ActionGateway.execute(argv, owner),
//   compositor DPMS via CompositorDriver.setMonitorsPower(), lock & secure
//   suspend via ActionGateway, and explicit Component.onDestruction teardown so
//   disabling shell.power destroys all monitors and timers cleanly.

import QtQuick
import Quickshell
import qs.commons.i18n
import qs.services
import "../../services/config/SchemaDefs.js" as SchemaDefs

Scope {
    id: root

    readonly property bool nativeIdleMonitorAvailable: _monitorsCreated
    property int idleSeconds: 0

    property bool enabled: true
    property int fadeDuration: 2
    property var behaviors: SchemaDefs.defaultIdleBehaviors()

    // Non-empty behavior id while fullscreen fade overlay is active.
    property string fadePending: ""
    property bool monitorsOff: false
    property string lastError: ""
    property var activeBehaviors: ({})

    readonly property bool storeReady: ConfigService.storeReady
    property bool _loading: true
    property bool _monitorsCreated: false
    property bool _screenOffActive: false
    property bool _compositorGuardActive: false
    property real _idleSinceMs: 0
    property int _statusObservers: 0
    property var _heartbeatMonitor: null
    property var _behaviorMonitors: ({})
    property var _queuedBehaviors: []
    property var _executedBehaviors: ({})

    Timer {
        id: graceTimer
        interval: Math.max(1, root.fadeDuration) * 1000
        repeat: false
        onTriggered: {
            const behaviorId = root.fadePending;
            root._executeBehaviorById(behaviorId);
            overlayCleanupTimer.start();
        }
    }

    Timer {
        id: overlayCleanupTimer
        interval: 500
        repeat: false
        onTriggered: {
            root.fadePending = "";
            root._runNextQueuedBehavior();
        }
    }

    Timer {
        id: idleCounter
        interval: 1000
        repeat: true
        running: root._idleSinceMs > 0 && root._statusObservers > 0
        onTriggered: root.idleSeconds = root.currentIdleSeconds()
    }

    function currentIdleSeconds() {
        if (root._idleSinceMs <= 0)
            return 0;
        return Math.max(1, Math.floor((Date.now() - root._idleSinceMs) / 1000));
    }

    function acquireStatusObserver() {
        root._statusObservers += 1;
        root._ensureHeartbeat();
        root.idleSeconds = root.currentIdleSeconds();
    }

    function releaseStatusObserver() {
        root._statusObservers = Math.max(0, root._statusObservers - 1);
        if (!root.enabled && root._statusObservers === 0)
            root._destroyHeartbeat();
    }

    function _behaviorById(behaviorId) {
        for (let i = 0; i < root.behaviors.length; ++i) {
            if (root.behaviors[i] && root.behaviors[i].id === behaviorId)
                return root.behaviors[i];
        }
        return null;
    }

    function _loadFromConfigStore() {
        const raw = ConfigService.getSection("idle", null);
        const src = raw && typeof raw === "object" && !Array.isArray(raw) ? raw : {};
        const nextEnabled = typeof src.enabled === "boolean" ? src.enabled : true;
        const fade = Number(src.fadeDuration);
        const nextFade = Number.isFinite(fade) ? Math.max(0, Math.min(60, Math.round(fade))) : 2;
        const nextBehaviors = SchemaDefs.normalizeIdleBehaviors(src.behaviors, SchemaDefs.defaultIdleBehaviors());
        const monitorsChanged = (root.enabled && !root._heartbeatMonitor) || root.enabled !== nextEnabled || JSON.stringify(root.behaviors) !== JSON.stringify(nextBehaviors);
        root._loading = true;
        root.enabled = nextEnabled;
        root.fadeDuration = nextFade;
        root.behaviors = nextBehaviors;
        root._loading = false;
        if (monitorsChanged)
            root._applyMonitors();
    }

    function _saveToConfigStore() {
        if (!root.storeReady || root._loading)
            return;
        ConfigService.updateSection("idle", {
            "enabled": root.enabled,
            "fadeDuration": root.fadeDuration,
            "behaviors": root.behaviors
        });
    }

    function setEnabled(value) {
        const next = !!value;
        if (root.enabled === next)
            return;
        root.lastError = "";
        root.enabled = next;
        if (!next)
            root._executedBehaviors = {};
        root._saveToConfigStore();
        root._applyMonitors();
    }

    function setFadeDuration(seconds) {
        const next = Math.max(0, Math.min(60, Math.round(Number(seconds) || 0)));
        if (root.fadeDuration === next)
            return;
        root.fadeDuration = next;
        root._saveToConfigStore();
    }

    function addBehavior(entry) {
        const next = root.behaviors.slice();
        const candidate = Object.assign({}, entry || {});
        if (!candidate.id)
            candidate.id = "custom-" + Date.now();
        next.push(candidate);
        root.behaviors = SchemaDefs.normalizeIdleBehaviors(next, root.behaviors);
        root._saveToConfigStore();
        root._applyMonitors();
    }

    function updateBehavior(index, props) {
        if (index < 0 || index >= root.behaviors.length)
            return;
        const next = root.behaviors.slice();
        next[index] = Object.assign({}, next[index], props || {});
        root.behaviors = SchemaDefs.normalizeIdleBehaviors(next, root.behaviors);
        root._saveToConfigStore();
        root._applyMonitors();
    }

    function removeBehavior(index) {
        if (index < 0 || index >= root.behaviors.length)
            return;
        const next = root.behaviors.slice();
        next.splice(index, 1);
        root.behaviors = SchemaDefs.normalizeIdleBehaviors(next, root.behaviors);
        root._saveToConfigStore();
        root._applyMonitors();
    }

    function reorderBehaviors(fromIndex, toIndex) {
        if (fromIndex < 0 || fromIndex >= root.behaviors.length || toIndex < 0 || toIndex >= root.behaviors.length || fromIndex === toIndex)
            return;
        const next = root.behaviors.slice();
        const item = next.splice(fromIndex, 1)[0];
        next.splice(toIndex, 0, item);
        root.behaviors = next;
        root._saveToConfigStore();
    }

    function cancelFade() {
        if (root.fadePending === "") {
            root._queuedBehaviors = [];
            root._restoreMonitors();
            return;
        }
        LogService.info("idle", "Fade cancelled for: " + root.fadePending);
        root.fadePending = "";
        root._queuedBehaviors = [];
        graceTimer.stop();
        overlayCleanupTimer.stop();
        root._restoreMonitors();
    }

    function _hasVirtualDisplay() {
        const screens = Quickshell.screens || [];
        for (let i = 0; i < screens.length; ++i) {
            const name = String(screens[i] && screens[i].name || "");
            if (/^(Virtual-|QXL-)/i.test(name))
                return true;
        }
        return false;
    }

    function _restoreMonitors() {
        if (!root._screenOffActive)
            return;
        root._screenOffActive = false;
        root.monitorsOff = false;
        LogService.info("idle", "Restoring monitors");
        const accepted = CompositorDriver.setMonitorsPower(false, exitCode => {
            if (exitCode !== 0) {
                LogService.warn("idle", "Restore monitors failed, exit code " + exitCode);
                root.lastError = I18n.tr("Compositor display power action failed, exit code ") + exitCode;
            }
        });
        // Fall back to detached dispatch when the prior monitor-power Process
        // is still exiting so wakeup is never dropped.
        if (!accepted && !CompositorDriver.setMonitorsPower(false))
            LogService.warn("idle", "Restore monitors request was rejected");
    }

    function _runResumeCommands() {
        const executed = root._executedBehaviors;
        root._executedBehaviors = {};
        const keys = Object.keys(executed);
        for (let i = 0; i < keys.length; ++i) {
            const behavior = root._behaviorById(keys[i]);
            if (!behavior || !Array.isArray(behavior.resumeCommand) || behavior.resumeCommand.length === 0)
                continue;
            ActionGateway.execute(behavior.resumeCommand, "power:idle-resume");
        }
    }

    function _queueBehavior(behaviorId) {
        if (behaviorId === root.fadePending)
            return;
        if (root._queuedBehaviors.indexOf(behaviorId) !== -1)
            return;
        const next = root._queuedBehaviors.slice();
        next.push(behaviorId);
        root._queuedBehaviors = next;
    }

    function _runNextQueuedBehavior() {
        if (root.fadePending !== "")
            return;
        if (root._idleSinceMs <= 0) {
            root._queuedBehaviors = [];
            return;
        }
        while (root._queuedBehaviors.length > 0) {
            const nextId = root._queuedBehaviors.shift();
            const behavior = root._behaviorById(nextId);
            if (!behavior || !behavior.enabled || behavior.timeout <= 0)
                continue;
            root._onBehaviorIdle(behavior);
            return;
        }
    }

    function _onBehaviorIdle(behavior) {
        if (!behavior || !root.enabled || IdleInhibitorService.isInhibited || CompositorDriver.gameActive || CompositorDriver.fullscreenActive)
            return;
        if (!behavior.enabled || behavior.timeout <= 0)
            return;

        if (root.fadeDuration <= 0) {
            root._executeBehavior(behavior);
            return;
        }

        if (root.fadePending !== "") {
            root._queueBehavior(behavior.id);
            return;
        }

        LogService.info("idle", "Idle fade started for: " + behavior.id);
        root.fadePending = behavior.id;
        graceTimer.restart();
    }

    function _executeBehaviorById(behaviorId) {
        const behavior = root._behaviorById(behaviorId);
        if (behavior)
            root._executeBehavior(behavior);
    }

    function _executeBehavior(behavior) {
        if (!behavior)
            return;
        root.lastError = "";
        LogService.info("idle", "Executing behavior: " + behavior.id + " (" + behavior.preset + ")");

        const execMap = Object.assign({}, root._executedBehaviors);
        execMap[behavior.id] = true;
        root._executedBehaviors = execMap;

        if (Array.isArray(behavior.command) && behavior.command.length > 0)
            ActionGateway.execute(behavior.command, "power:idle");

        if (behavior.preset === "lock") {
            const res = ActionGateway.sessionLocker ? ActionGateway.sessionLocker.open() : "shell.lock is off";
            if (res !== "LOCKED" && res !== "ALREADY_LOCKED") {
                root.lastError = I18n.tr("Lock-screen request failed: ") + String(res || "unknown");
            }
        } else if (behavior.preset === "screenOff") {
            if (root._hasVirtualDisplay()) {
                LogService.info("idle", "Skipping screenOff on virtual display to prevent layer-shell loss");
                return;
            }
            const accepted = CompositorDriver.setMonitorsPower(true, exitCode => {
                if (exitCode !== 0) {
                    root._screenOffActive = false;
                    root.monitorsOff = false;
                    root.lastError = I18n.tr("Compositor display power action failed, exit code ") + exitCode;
                }
            });
            if (accepted) {
                root._screenOffActive = true;
                root.monitorsOff = true;
            }
        } else if (behavior.preset === "suspend") {
            if (root._hasVirtualDisplay()) {
                LogService.info("idle", "Skipping suspend on virtual display to prevent VM wake failure");
                return;
            }
            if (!ActionGateway.powerAction("suspend", "idle"))
                root.lastError = I18n.tr("Suspend request was rejected");
        }
    }

    function _destroyBehaviorMonitors() {
        const keys = Object.keys(root._behaviorMonitors);
        for (let i = 0; i < keys.length; ++i) {
            const mon = root._behaviorMonitors[keys[i]];
            if (mon)
                mon.destroy();
        }
        root._behaviorMonitors = {};
        root.activeBehaviors = {};
    }

    function _setBehaviorActive(behaviorId, active) {
        const next = Object.assign({}, root.activeBehaviors);
        if (active)
            next[behaviorId] = true;
        else
            delete next[behaviorId];
        root.activeBehaviors = next;
    }

    function _destroyHeartbeat() {
        if (root._heartbeatMonitor) {
            const mon = root._heartbeatMonitor;
            root._heartbeatMonitor = null;
            mon.destroy();
        }
        root._idleSinceMs = 0;
        root.idleSeconds = 0;
    }

    function _syncCompositorGuard() {
        const active = CompositorDriver.gameActive || CompositorDriver.fullscreenActive;
        if (active && !root._compositorGuardActive) {
            root._compositorGuardActive = true;
            root.cancelFade();
            root._runResumeCommands();
        } else if (!active) {
            root._compositorGuardActive = false;
        }
        root._applyMonitors();
    }

    function _applyMonitors() {
        root._destroyBehaviorMonitors();
        if (root.enabled || root._statusObservers > 0)
            root._ensureHeartbeat();
        else
            root._destroyHeartbeat();

        if (!root.enabled || IdleInhibitorService.isInhibited || CompositorDriver.gameActive || CompositorDriver.fullscreenActive) {
            root.cancelFade();
            return;
        }

        const created = {};
        for (let i = 0; i < root.behaviors.length; ++i) {
            const b = root.behaviors[i];
            if (!b || !b.enabled || b.timeout <= 0)
                continue;
            try {
                const qml = `
                    import Quickshell.Wayland
                    IdleMonitor { timeout: ${Math.max(1, Math.round(b.timeout))}; respectInhibitors: true }
                `;

                const monitor = Qt.createQmlObject(qml, root, "IdleMonitor_" + b.id);
                const capturedId = b.id;
                monitor.isIdleChanged.connect(function () {
                    if (root._behaviorMonitors[capturedId] !== monitor)
                        return;
                    root._setBehaviorActive(capturedId, monitor.isIdle);
                    if (monitor.isIdle) {
                        const live = root._behaviorById(capturedId);
                        if (live)
                            root._onBehaviorIdle(live);
                    } else {
                        root.cancelFade();
                    }
                });
                created[b.id] = monitor;
                root._monitorsCreated = true;
            } catch (e) {
                LogService.warn("idle", "IdleMonitor unavailable for " + b.id + ": " + e);
                root._monitorsCreated = false;
            }
        }
        root._behaviorMonitors = created;
    }

    function _ensureHeartbeat() {
        if (root._heartbeatMonitor)
            return;
        try {
            const qml = `
                import Quickshell.Wayland
                IdleMonitor { timeout: 1; respectInhibitors: true }
            `;

            const monitor = Qt.createQmlObject(qml, root, "IdleMonitor_heartbeat");
            root._heartbeatMonitor = monitor;
            monitor.isIdleChanged.connect(function () {
                if (root._heartbeatMonitor !== monitor)
                    return;
                if (monitor.isIdle) {
                    root._idleSinceMs = Date.now() - 1000;
                    root.idleSeconds = 1;
                } else {
                    root._idleSinceMs = 0;
                    root.idleSeconds = 0;
                    root._runResumeCommands();
                    root.cancelFade();
                    overlayCleanupTimer.stop();
                }
            });
            root._monitorsCreated = true;
        } catch (e) {
            LogService.warn("idle", "Heartbeat IdleMonitor failed: " + e);
            root._monitorsCreated = false;
        }
    }

    Connections {
        target: ConfigService
        function onConfigLoaded() {
            root._loadFromConfigStore();
        }
        function onSectionChanged(path, data) {
            if (path === "idle")
                root._loadFromConfigStore();
        }
    }

    Connections {
        target: IdleInhibitorService
        function onIsInhibitedChanged() {
            if (IdleInhibitorService.isInhibited) {
                root.cancelFade();
                root._runResumeCommands();
            }
            root._applyMonitors();
        }
    }

    Connections {
        target: CompositorDriver
        function onGameActiveChanged() {
            root._syncCompositorGuard();
        }
        function onFullscreenActiveChanged() {
            root._syncCompositorGuard();
        }
    }

    Component.onCompleted: {
        if (ConfigService.storeReady)
            root._loadFromConfigStore();
    }

    Component.onDestruction: {
        graceTimer.stop();
        overlayCleanupTimer.stop();
        idleCounter.stop();
        root.fadePending = "";
        root._queuedBehaviors = [];
        root._destroyBehaviorMonitors();
        root._destroyHeartbeat();
        if (root._screenOffActive) {
            root._screenOffActive = false;
            root.monitorsOff = false;
            CompositorDriver.setMonitorsPower(false);
        }
    }
}
