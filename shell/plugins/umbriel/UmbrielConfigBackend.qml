pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.commons
import qs.services
import qs.services.theme
import qs.commons.i18n
import "./UmbrielConfigModel.js" as ConfigModel

// Native-IPC configuration backend for Umbriel (post-1.1.0).
// Speaks config-dump, config-overrides, and output-preview/confirm/revert over
// Driver's serialized request socket. Zero FileView writes, zero TOML parsing.
Scope {
    id: root

    property bool supported: false
    property bool connected: false
    property var driver: null

    property var effectiveConfig: ({})
    property var persistedOverrides: ({})
    property string overridesPath: ""
    property bool protocolSupported: false
    property bool _probeUnsupported: false
    property bool _probePending: false
    property bool overridesEnabled: false
    property bool loaded: false
    property bool busy: false
    property string activeFeature: ""
    property string error: ""
    property string errorFeature: ""
    property string statusNotice: ""

    property var runtimeOutputs: ({})
    property var displays: []

    property bool previewActive: false
    property int previewId: 0
    property int previewSecondsLeft: 0

    function state(feature) {
        if (!root.supported || !root.overridesEnabled)
            return "unsupported";
        if (["hot-corners", "overview", "cursor"].indexOf(feature) < 0)
            return "unsupported";
        if (!root.loaded)
            return "loading";
        return ConfigModel.featureState(root.effectiveConfig, feature);
    }

    function ready(feature) {
        return root.state(feature) === "ready";
    }

    function options(feature) {
        if (feature === "cursor") {
            return {
                theme: IconThemeService.effectiveCursorTheme(),
                size: PersonalizationConfig.cursorSize,
                hideTyping: PersonalizationConfig.cursorHideWhenTyping,
                hideAfter: PersonalizationConfig.cursorHideAfterInactiveMs
            };
        }
        return {};
    }

    function _syncDisplay() {
        root.displays = ConfigModel.outputSettings(root.effectiveConfig || ({}), root.runtimeOutputs);
    }

    function setOutputs(outputs) {
        root.runtimeOutputs = outputs || ({});
        root._syncDisplay();
    }

    function _errText(fallback, reply) {
        return reply && reply.err ? fallback + ": " + String(reply.err) : fallback;
    }

    function _clearPreview() {
        previewCountdownTimer.stop();
        root.previewActive = false;
        root.previewId = 0;
        root.previewSecondsLeft = 0;
    }

    function refresh() {
        if (!root.supported || !root.connected || !root.driver || root._probeUnsupported || root._probePending)
            return;
        root._probePending = true;
        root.driver._umbrielJsonRequest({ cmd: "config-dump" }, function(code, reply) {
            root._probePending = false;
            root.loaded = true;
            if (code !== 0 || !reply || !reply.ok || typeof reply.ok !== "object") {
                // Tagged v1.1.0 lacks config-dump / --overrides IPC: degrade cleanly to read-only.
                if (!reply || String(reply.err || "").indexOf("unknown command") >= 0)
                    root._probeUnsupported = true;
                root.protocolSupported = false;
                root.overridesEnabled = false;
                root.overridesPath = "";
                root.effectiveConfig = ({});
                root.persistedOverrides = ({});
                root.error = "";
                root.statusNotice = I18n.tr("Read-only: persisted overrides require an Umbriel build with --overrides and config-dump IPC support.");
                root._syncDisplay();
                return;
            }
            const ok = reply.ok;
            root.protocolSupported = true;
            root.effectiveConfig = ok.effective && typeof ok.effective === "object" ? ok.effective : ({});
            root.persistedOverrides = ok.overrides && typeof ok.overrides === "object" ? ok.overrides : ({});
            root.overridesPath = typeof ok.overrides_path === "string" ? ok.overrides_path : "";
            root.overridesEnabled = root.overridesPath.length > 0;
            root.error = "";
            root.statusNotice = root.overridesEnabled
                ? ""
                : I18n.tr("Read-only: start Umbriel with --overrides ~/.local/state/nyxuri/umbriel-overrides.toml to edit settings here.");
            root._syncDisplay();
        });
    }

    function applyOverrides(feature, patch) {
        if (!root.supported || !root.connected || !root.driver || !patch)
            return false;
        if (!root.overridesEnabled) {
            root.errorFeature = feature || "";
            root.error = root.statusNotice || I18n.tr("Persisted overrides are not enabled (--overrides)");
            return false;
        }
        root.busy = true;
        root.activeFeature = feature || "";
        root.error = "";
        root.errorFeature = "";
        const req = {
            cmd: "config-overrides",
            set: patch.set || ({}),
            unset: Array.isArray(patch.unset) ? patch.unset : []
        };
        return root.driver._umbrielJsonRequest(req, function(code, reply) {
            root.busy = false;
            root.activeFeature = "";
            if (code !== 0 || !reply || !reply.ok) {
                root.errorFeature = feature || "";
                root.error = root._errText(I18n.tr("Unable to save changes"), reply);
                return;
            }
            const ok = reply.ok;
            if (ok.effective && typeof ok.effective === "object")
                root.effectiveConfig = ok.effective;
            if (ok.overrides && typeof ok.overrides === "object")
                root.persistedOverrides = ok.overrides;
            root._syncDisplay();
        });
    }

    function setup(feature) {
        const patch = ConfigModel.integrationPatch(feature, root.options(feature));
        return root.applyOverrides(feature, patch);
    }

    function update(feature) {
        if (!root.ready(feature))
            return false;
        const patch = ConfigModel.integrationPatch(feature, root.options(feature));
        return root.applyOverrides(feature, patch);
    }

    function setDisplay(outputKey, key, value) {
        const patch = ConfigModel.displayPatch(outputKey, key, value);
        if (!patch)
            return false;
        return root.applyOverrides("display", patch);
    }

    function previewDisplay(outputKey, key, value) {
        if (!root.supported || !root.connected || !root.driver)
            return false;
        if (!root.overridesEnabled) {
            root.errorFeature = "display";
            root.error = root.statusNotice || I18n.tr("Persisted overrides are not enabled (--overrides)");
            return false;
        }
        const patch = ConfigModel.displayPatch(outputKey, key, value);
        if (!patch)
            return false;
        root.busy = true;
        root.activeFeature = "display";
        root.error = "";
        root.errorFeature = "";
        return root.driver._umbrielJsonRequest({ cmd: "output-preview", set: patch.set }, function(code, reply) {
            root.busy = false;
            root.activeFeature = "";
            if (code !== 0 || !reply || !reply.ok || typeof reply.ok !== "object") {
                root.errorFeature = "display";
                root.error = root._errText(I18n.tr("Unable to preview display mode"), reply);
                return;
            }
            const timeoutMs = Number(reply.ok.timeout_ms) || 15000;
            root.previewId = Number(reply.ok.id) || 0;
            root.previewSecondsLeft = Math.max(1, Math.ceil(timeoutMs / 1000));
            root.previewActive = root.previewId > 0;
            if (root.previewActive)
                previewCountdownTimer.restart();
        });
    }

    function confirmDisplayPreview() {
        if (!root.previewActive || !root.driver || root.previewId <= 0)
            return false;
        const id = root.previewId;
        root.busy = true;
        root.activeFeature = "display";
        return root.driver._umbrielJsonRequest({ cmd: "output-confirm", id: id }, function(code, reply) {
            root.busy = false;
            root.activeFeature = "";
            root._clearPreview();
            if (code !== 0) {
                root.errorFeature = "display";
                root.error = root._errText(I18n.tr("Unable to confirm display changes"), reply);
            }
            root.refresh();
        });
    }

    function revertDisplayPreview() {
        if (!root.previewActive || !root.driver || root.previewId <= 0)
            return false;
        const id = root.previewId;
        root.busy = true;
        root.activeFeature = "display";
        return root.driver._umbrielJsonRequest({ cmd: "output-revert", id: id }, function(code, reply) {
            root.busy = false;
            root.activeFeature = "";
            root._clearPreview();
            if (code !== 0) {
                root.errorFeature = "display";
                root.error = root._errText(I18n.tr("Unable to revert display changes"), reply);
            }
            root.refresh();
        });
    }

    // Pure UI countdown; Umbriel's own wl_event_loop owns the real 15s rollback timer.
    Timer {
        id: previewCountdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (root.previewSecondsLeft <= 1) {
                root._clearPreview();
                root.refresh();
                return;
            }
            root.previewSecondsLeft -= 1;
        }
    }

    onConnectedChanged: {
        if (root.connected)
            root.refresh();
        else {
            root._probeUnsupported = false;
            root._probePending = false;
            root._clearPreview();
        }
    }

    Component.onCompleted: {
        ShellStartupService.registerQmlResource("UmbrielConfigBackend", "timer", previewCountdownTimer);
        if (root.connected)
            root.refresh();
    }

    Component.onDestruction: {
        ShellStartupService.unregisterQmlResources("UmbrielConfigBackend", [
            { "object": previewCountdownTimer }
        ]);
        previewCountdownTimer.stop();
        root._clearPreview();
    }
}
