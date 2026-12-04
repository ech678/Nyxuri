pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.commons
import qs.services
import qs.commons.i18n

Singleton {
    id: root

    // Policy defaults intentionally avoid automatic suspend and brightness changes.
    // Every stage remains independently configurable through configureStage().
    property bool policyEnabled: true
    property bool dimEnabled: false
    property real dimTimeout: 300
    property bool dimRespectInhibitors: true
    property real dimFraction: 0.35

    property bool lockEnabled: true
    property real lockTimeout: 600
    property bool lockRespectInhibitors: true

    property bool displayOffEnabled: true
    property real displayOffTimeout: 900
    property bool displayOffRespectInhibitors: true

    property bool suspendEnabled: false
    property real suspendTimeout: 1800
    property bool suspendRespectInhibitors: true

    // Plugged-in mode has its own action policy. Inhibitor behavior remains
    // inherited from the regular policy so the manual Keep awake toggle works
    // consistently in both power states.
    property bool pluggedInDimEnabled: false
    property real pluggedInDimTimeout: 300
    property bool pluggedInLockEnabled: false
    property real pluggedInLockTimeout: 600
    property bool pluggedInDisplayOffEnabled: false
    property real pluggedInDisplayOffTimeout: 900
    property bool pluggedInSuspendEnabled: false
    property real pluggedInSuspendTimeout: 1800

    readonly property string policyConfigDir: Paths.configHome
    readonly property string policyConfigPath: ConfigService.filePath
    readonly property bool policyReady: policyStoreReady && !policyLoading
    readonly property bool policyStoreReady: ConfigService.storeReady
    property bool policyLoading: true

    property bool inhibited: SessionState.idleInhibited
    Connections {
        target: SessionState
        function onIdleInhibitedChanged() {
            root.inhibited = SessionState.idleInhibited;
        }
    }
    readonly property bool powerConnected: PowerService.present && PowerService.powerConnected
    readonly property bool activeDimEnabled: root.powerConnected ? root.pluggedInDimEnabled : root.dimEnabled
    readonly property real activeDimTimeout: root.powerConnected ? root.pluggedInDimTimeout : root.dimTimeout
    readonly property bool activeLockEnabled: root.powerConnected ? root.pluggedInLockEnabled : root.lockEnabled
    readonly property real activeLockTimeout: root.powerConnected ? root.pluggedInLockTimeout : root.lockTimeout
    readonly property bool activeDisplayOffEnabled: root.powerConnected ? root.pluggedInDisplayOffEnabled : root.displayOffEnabled
    readonly property real activeDisplayOffTimeout: root.powerConnected ? root.pluggedInDisplayOffTimeout : root.displayOffTimeout
    readonly property bool activeSuspendEnabled: root.powerConnected ? root.pluggedInSuspendEnabled : root.suspendEnabled
    readonly property real activeSuspendTimeout: root.powerConnected ? root.pluggedInSuspendTimeout : root.suspendTimeout
    property bool dimmed: false
    property bool displaysOff: false
    readonly property bool busy: lockPending || _displayPowerBusy || suspendPending
    property string lastError: ""

    readonly property var stages: [
        {
            "name": "dim",
            "enabled": activeDimEnabled,
            "timeout": activeDimTimeout,
            "respectInhibitors": dimRespectInhibitors,
            "active": dimMonitor.isIdle
        },
        {
            "name": "lock",
            "enabled": activeLockEnabled,
            "timeout": activeLockTimeout,
            "respectInhibitors": lockRespectInhibitors,
            "active": lockMonitor.isIdle
        },
        {
            "name": "displayOff",
            "enabled": activeDisplayOffEnabled,
            "timeout": activeDisplayOffTimeout,
            "respectInhibitors": displayOffRespectInhibitors,
            "active": displayOffMonitor.isIdle
        },
        {
            "name": "suspend",
            "enabled": activeSuspendEnabled,
            "timeout": activeSuspendTimeout,
            "respectInhibitors": suspendRespectInhibitors,
            "active": suspendMonitor.isIdle
        }
    ]

    property bool lockPending: false
    property bool suspendPending: false
    property bool _desiredDisplaysOff: false
    property bool _displayCommandTargetOff: false
    property bool _displayPowerBusy: false
    property var _savedBrightness: ({})

    signal operationStarted(string operation)
    signal operationSucceeded(string operation)
    signal operationFailed(string operation, string message)
    signal lockRequested
    signal suspendRequested

    function setInhibited(value) {
        const requested = !!value;
        if (root.inhibited === requested)
            return;

        root.lastError = "";
        root.operationStarted("set-inhibited");
        root.inhibited = requested;
        SessionState.setIdleInhibited(requested);
        root.operationSucceeded("set-inhibited");
    }

    function toggleInhibited() {
        root.setInhibited(!root.inhibited);
    }

    function toggle() {
        root.toggleInhibited();
    }

    function setPolicyEnabled(value) {
        const requested = !!value;
        if (root.policyEnabled === requested)
            return;
        root.lastError = "";
        root.operationStarted("set-policy-enabled");
        root.policyEnabled = requested;
        root.savePolicy();
        root.operationSucceeded("set-policy-enabled");
    }

    function setDimFraction(value) {
        const requested = Math.max(0.05, Math.min(1, Number(value || 0)));
        if (Math.abs(root.dimFraction - requested) < 0.0001)
            return;
        root.lastError = "";
        root.operationStarted("set-dim-fraction");
        root.dimFraction = requested;
        root.savePolicy();
        root.operationSucceeded("set-dim-fraction");
    }

    function stagePropertyPrefix(stage, pluggedIn) {
        const name = String(stage || "");
        if (["dim", "lock", "displayOff", "suspend"].indexOf(name) === -1)
            return "";
        if (!pluggedIn)
            return name;
        return "pluggedIn" + name.charAt(0).toUpperCase() + name.slice(1);
    }

    function configureStage(stage, enabled, timeout, respectInhibitors = true, pluggedIn = false) {
        const name = String(stage || "");
        const prefix = root.stagePropertyPrefix(name, pluggedIn);
        if (prefix.length === 0) {
            root.lastError = I18n.tr("Unknown idle stage: ") + name;
            root.operationFailed("configure-stage", root.lastError);
            return;
        }

        const normalizedTimeout = Math.max(0, Number(timeout || 0));
        root.lastError = "";
        root.operationStarted("configure-stage");
        root[prefix + "Enabled"] = !!enabled;
        root[prefix + "Timeout"] = normalizedTimeout;
        if (!pluggedIn)
            root[prefix + "RespectInhibitors"] = !!respectInhibitors;
        root.savePolicy();
        root.operationSucceeded("configure-stage");
    }

    function _policyDefaults() {
        return {
            "policyEnabled": true,
            "dimEnabled": false,
            "dimTimeout": 300,
            "dimRespectInhibitors": true,
            "dimFraction": 0.35,
            "lockEnabled": true,
            "lockTimeout": 600,
            "lockRespectInhibitors": true,
            "displayOffEnabled": true,
            "displayOffTimeout": 900,
            "displayOffRespectInhibitors": true,
            "suspendEnabled": false,
            "suspendTimeout": 1800,
            "suspendRespectInhibitors": true,
            "pluggedInDimEnabled": false,
            "pluggedInDimTimeout": 300,
            "pluggedInLockEnabled": false,
            "pluggedInLockTimeout": 600,
            "pluggedInDisplayOffEnabled": false,
            "pluggedInDisplayOffTimeout": 900,
            "pluggedInSuspendEnabled": false,
            "pluggedInSuspendTimeout": 1800
        };
    }

    function _policyBool(data, key, fallback) {
        return typeof data[key] === "boolean" ? data[key] : fallback;
    }

    function _policyNumber(data, key, fallback, minimum, maximum) {
        const value = Number(data[key]);
        if (!Number.isFinite(value))
            return fallback;
        return Math.max(minimum, Math.min(maximum, value));
    }

    function needsPolicyMigration(data) {
        return !data || typeof data !== "object" || Array.isArray(data);
    }

    function loadPolicy(data) {
        const values = data && typeof data === "object" ? data : {};
        const defaults = root._policyDefaults();
        const pluggedInValues = values.pluggedIn && typeof values.pluggedIn === "object" && !Array.isArray(values.pluggedIn)
                                ? values.pluggedIn : {};
        root.policyLoading = true;
        root.policyEnabled = root._policyBool(values, "policyEnabled", defaults.policyEnabled);
        root.dimEnabled = root._policyBool(values, "dimEnabled", defaults.dimEnabled);
        root.dimTimeout = root._policyNumber(values, "dimTimeout", defaults.dimTimeout, 0, 86400);
        root.dimRespectInhibitors = root._policyBool(values, "dimRespectInhibitors", defaults.dimRespectInhibitors);
        root.dimFraction = root._policyNumber(values, "dimFraction", defaults.dimFraction, 0.05, 1);
        root.lockEnabled = root._policyBool(values, "lockEnabled", defaults.lockEnabled);
        root.lockTimeout = root._policyNumber(values, "lockTimeout", defaults.lockTimeout, 0, 86400);
        root.lockRespectInhibitors = root._policyBool(values, "lockRespectInhibitors", defaults.lockRespectInhibitors);
        root.displayOffEnabled = root._policyBool(values, "displayOffEnabled", defaults.displayOffEnabled);
        root.displayOffTimeout = root._policyNumber(values, "displayOffTimeout", defaults.displayOffTimeout, 0, 86400);
        root.displayOffRespectInhibitors = root._policyBool(values, "displayOffRespectInhibitors", defaults.displayOffRespectInhibitors);
        root.suspendEnabled = root._policyBool(values, "suspendEnabled", defaults.suspendEnabled);
        root.suspendTimeout = root._policyNumber(values, "suspendTimeout", defaults.suspendTimeout, 0, 86400);
        root.suspendRespectInhibitors = root._policyBool(values, "suspendRespectInhibitors", defaults.suspendRespectInhibitors);
        root.pluggedInDimEnabled = root._policyBool(pluggedInValues, "dimEnabled", defaults.pluggedInDimEnabled);
        root.pluggedInDimTimeout = root._policyNumber(pluggedInValues, "dimTimeout", defaults.pluggedInDimTimeout, 0, 86400);
        root.pluggedInLockEnabled = root._policyBool(pluggedInValues, "lockEnabled", defaults.pluggedInLockEnabled);
        root.pluggedInLockTimeout = root._policyNumber(pluggedInValues, "lockTimeout", defaults.pluggedInLockTimeout, 0, 86400);
        root.pluggedInDisplayOffEnabled = root._policyBool(pluggedInValues, "displayOffEnabled", defaults.pluggedInDisplayOffEnabled);
        root.pluggedInDisplayOffTimeout = root._policyNumber(pluggedInValues, "displayOffTimeout", defaults.pluggedInDisplayOffTimeout, 0, 86400);
        root.pluggedInSuspendEnabled = root._policyBool(pluggedInValues, "suspendEnabled", defaults.pluggedInSuspendEnabled);
        root.pluggedInSuspendTimeout = root._policyNumber(pluggedInValues, "suspendTimeout", defaults.pluggedInSuspendTimeout, 0, 86400);
        root.policyLoading = false;
    }

    function policyJson() {
        return {
            "policyEnabled": root.policyEnabled,
            "dimEnabled": root.dimEnabled,
            "dimTimeout": root.dimTimeout,
            "dimRespectInhibitors": root.dimRespectInhibitors,
            "dimFraction": root.dimFraction,
            "lockEnabled": root.lockEnabled,
            "lockTimeout": root.lockTimeout,
            "lockRespectInhibitors": root.lockRespectInhibitors,
            "displayOffEnabled": root.displayOffEnabled,
            "displayOffTimeout": root.displayOffTimeout,
            "displayOffRespectInhibitors": root.displayOffRespectInhibitors,
            "suspendEnabled": root.suspendEnabled,
            "suspendTimeout": root.suspendTimeout,
            "suspendRespectInhibitors": root.suspendRespectInhibitors,
            "pluggedIn": {
                "dimEnabled": root.pluggedInDimEnabled,
                "dimTimeout": root.pluggedInDimTimeout,
                "lockEnabled": root.pluggedInLockEnabled,
                "lockTimeout": root.pluggedInLockTimeout,
                "displayOffEnabled": root.pluggedInDisplayOffEnabled,
                "displayOffTimeout": root.pluggedInDisplayOffTimeout,
                "suspendEnabled": root.pluggedInSuspendEnabled,
                "suspendTimeout": root.pluggedInSuspendTimeout
            }
        };
    }

    function savePolicy() {
        if (!root.policyStoreReady || root.policyLoading)
            return;
        ConfigService.updateSection("idle", root.policyJson());
    }

    function loadFromConfigStore() {
        const idleData = ConfigService.getSection("idle", null);
        if (idleData)
            root.loadPolicy(idleData);
        else
            root.loadPolicy({});
    }

    Connections {
        target: ConfigService
        function onConfigLoaded() {
            root.loadFromConfigStore();
        }
        function onSectionChanged(path, data) {
            if (path === "idle")
                root.loadFromConfigStore();
        }
    }

    function _monitorEnabled(stageEnabled, timeout, respectInhibitors) {
        const inhibited = respectInhibitors && root.inhibited;
        return root.policyEnabled && stageEnabled && timeout > 0 && !inhibited;
    }

    function _setDimmed(value) {
        const requested = !!value;
        if (root.dimmed === requested)
            return;

        if (requested) {
            const saved = {};
            for (const monitor of BrightnessService.monitors) {
                if (!monitor || !monitor.screen)
                    continue;
                saved[monitor.screenName] = Number(monitor.brightness);
                BrightnessService.setBrightnessForScreen(monitor.screen, Math.max(0.05, Number(monitor.brightness) * root.dimFraction));
            }
            root._savedBrightness = saved;
            root.dimmed = true;
            return;
        }

        const previous = root._savedBrightness;
        root._savedBrightness = {};
        root.dimmed = false;
        for (const monitor of BrightnessService.monitors) {
            if (!monitor || !monitor.screen || previous[monitor.screenName] === undefined)
                continue;
            BrightnessService.setBrightnessForScreen(monitor.screen, Number(previous[monitor.screenName]));
        }
    }

    function _requestLock() {
        if (root.lockPending)
            return;
        root.lastError = "";
        root.lockPending = true;
        root.operationStarted("lock");
        root.lockRequested();
    }

    function reportLockResult(result) {
        if (!root.lockPending)
            return;
        root.lockPending = false;
        if (result === "LOCKED" || result === "ALREADY_LOCKED") {
            root.operationSucceeded("lock");
            return;
        }
        root.lastError = I18n.tr("Lock-screen request failed: ") + String(result || "unknown");
        root.operationFailed("lock", root.lastError);
    }

    function _setDisplaysOff(value) {
        root._desiredDisplaysOff = !!value;
        if (root._displayPowerBusy)
            return;
        if (root.displaysOff === root._desiredDisplaysOff)
            return;

        root._displayCommandTargetOff = root._desiredDisplaysOff;
        root.lastError = "";
        const accepted = CompositorDriver.setMonitorsPower(root._displayCommandTargetOff, exitCode => root._finishDisplayPower(exitCode));
        if (!accepted)
            return;
        root._displayPowerBusy = true;
        root.operationStarted(root._displayCommandTargetOff ? "display-off" : "display-on");
    }

    function _finishDisplayPower(exitCode) {
        root._displayPowerBusy = false;
        const operation = root._displayCommandTargetOff ? "display-off" : "display-on";
        if (exitCode === 0) {
            root.displaysOff = root._displayCommandTargetOff;
            root.operationSucceeded(operation);
        } else {
            root.lastError = I18n.tr("Compositor display power action failed, exit code ") + exitCode;
            root.operationFailed(operation, root.lastError);
        }

        if (root.displaysOff !== root._desiredDisplaysOff)
            Qt.callLater(root._setDisplaysOff, root._desiredDisplaysOff);
    }

    function _requestSuspend() {
        if (root.suspendPending)
            return;
        root.lastError = "";
        root.suspendPending = true;
        root.operationStarted("suspend");
        root.suspendRequested();
    }

    function reportSuspendResult(success) {
        if (!root.suspendPending)
            return;
        root.suspendPending = false;
        if (success) {
            root.operationSucceeded("suspend");
            return;
        }
        root.lastError = I18n.tr("Suspend request was rejected");
        root.operationFailed("suspend", root.lastError);
    }

    IdleInhibitorSurface {
        id: inhibitorSurface
    }

    IdleInhibitor {
        window: inhibitorSurface
        enabled: root.inhibited
    }

    IdleMonitor {
        id: dimMonitor
        timeout: Math.max(1, root.activeDimTimeout)
        respectInhibitors: root.dimRespectInhibitors
        enabled: root._monitorEnabled(root.activeDimEnabled, root.activeDimTimeout, root.dimRespectInhibitors)

        onIsIdleChanged: root._setDimmed(isIdle)
    }

    IdleMonitor {
        id: lockMonitor
        timeout: Math.max(1, root.activeLockTimeout)
        respectInhibitors: root.lockRespectInhibitors
        enabled: root._monitorEnabled(root.activeLockEnabled, root.activeLockTimeout, root.lockRespectInhibitors)

        onIsIdleChanged: {
            if (isIdle)
                root._requestLock();
        }
    }

    IdleMonitor {
        id: displayOffMonitor
        timeout: Math.max(1, root.activeDisplayOffTimeout)
        respectInhibitors: root.displayOffRespectInhibitors
        enabled: root._monitorEnabled(root.activeDisplayOffEnabled, root.activeDisplayOffTimeout, root.displayOffRespectInhibitors)

        onIsIdleChanged: root._setDisplaysOff(isIdle)
    }

    IdleMonitor {
        id: suspendMonitor
        timeout: Math.max(1, root.activeSuspendTimeout)
        respectInhibitors: root.suspendRespectInhibitors
        enabled: root._monitorEnabled(root.activeSuspendEnabled, root.activeSuspendTimeout, root.suspendRespectInhibitors)

        onIsIdleChanged: {
            if (isIdle)
                root._requestSuspend();
        }
    }

    Component.onCompleted: {
        if (ConfigService.storeReady)
            root.loadFromConfigStore();
    }

    onInhibitedChanged: {
        if (inhibited) {
            root._setDimmed(false);
            root._setDisplaysOff(false);
        }
    }

    Component.onDestruction: {
        root._setDimmed(false);
        // No callback: the restore request must be detached so it survives
        // this teardown (the host-owned managed channel dies with us).
        if (root.displaysOff)
            CompositorDriver.setMonitorsPower(false);
    }
}
