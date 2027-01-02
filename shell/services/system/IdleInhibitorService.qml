// Fork & Trim: references/noctalia-legacy-v4/Services/Power/IdleInhibitorService.qml
// SPDX-License-Identifier: MIT
//
// Trimmed for Nyxuri: keeps multi-inhibitor tracking, optional timeout timer,
// and native Wayland IdleInhibitor via IdleInhibitorSurface; uses an argv-only
// systemd-inhibit Process fallback when the runtime lacks native IdleInhibitor
// (e.g. qs-rs), and syncs the manual toggle with SessionState.idleInhibited.

pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.commons.i18n
import qs.services

import qs.services.surfaces
Singleton {
    id: root

    property bool isInhibited: false
    property string reason: I18n.tr("Manually activated by user")
    property var activeInhibitors: []
    property var timeout: null // in seconds
    property bool nativeInhibitorAvailable: true
    property bool _nativeProbeDone: false
    readonly property bool _fallbackActive: root._nativeProbeDone && !root.nativeInhibitorAvailable && root.isInhibited && !CompositorDriver.fullscreenActive
    readonly property bool surfaceLoaded: inhibitorSurfaceLoader.item !== null

    function _ensureNativeProbe() {
        if (root._nativeProbeDone)
            return;
        root._nativeProbeDone = true;
        try {
            const probe = Qt.createQmlObject(
                'import QtQuick; import Quickshell.Wayland; IdleInhibitor { enabled: false }',
                root,
                "IdleInhibitorProbe"
            );
            if (probe) {
                probe.destroy();
                root.nativeInhibitorAvailable = true;
                return;
            }
        } catch (e) {
            console.info("IdleInhibitorService: native Wayland IdleInhibitor unavailable, using systemd-inhibit fallback");
        }
        root.nativeInhibitorAvailable = false;
    }

    function addInhibitor(id, reason) {
        const key = String(id || "").trim();
        if (!key)
            return false;
        if (root.activeInhibitors.includes(key))
            return false;
        const next = root.activeInhibitors.slice();
        next.push(key);
        root.activeInhibitors = next;
        root.updateInhibition(reason || "Application request");
        return true;
    }

    function removeInhibitor(id) {
        const key = String(id || "").trim();
        const index = root.activeInhibitors.indexOf(key);
        if (index === -1)
            return false;
        const next = root.activeInhibitors.slice();
        next.splice(index, 1);
        root.activeInhibitors = next;
        root.updateInhibition();
        return true;
    }

    function updateInhibition(newReason) {
        const shouldInhibit = root.activeInhibitors.length > 0;
        if (shouldInhibit === root.isInhibited)
            return;
        if (shouldInhibit) {
            root._ensureNativeProbe();
            root.reason = newReason || root.reason;
            root.isInhibited = true;
            LogService.info("idle-inhibitor", "Started inhibition: " + root.reason);
        } else {
            root.isInhibited = false;
            LogService.info("idle-inhibitor", "Stopped inhibition");
        }
    }

    function setInhibited(value) {
        if (!!value)
            root.addManualInhibitor(null);
        else
            root.removeManualInhibitor();
    }

    function manualToggle() {
        root.timeout = null;
        inhibitorTimeout.stop();
        if (root.activeInhibitors.includes("manual")) {
            root.removeManualInhibitor();
            return false;
        }
        root.addManualInhibitor(null);
        return true;
    }

    function toggle() {
        return root.manualToggle();
    }

    function changeTimeout(delta) {
        if (root.timeout === null && delta < 0)
            return;
        if (root.timeout === null && delta > 0) {
            root.addManualInhibitor(delta);
            return;
        }
        if (root.timeout + delta <= 0) {
            root.removeManualInhibitor();
            return;
        }
        root.addManualInhibitor(root.timeout + delta);
    }

    function addManualInhibitor(timeoutSec) {
        if (!root.activeInhibitors.includes("manual"))
            root.addInhibitor("manual", I18n.tr("Manually activated by user"));
        SessionState.setIdleInhibited(true);

        if (timeoutSec === null || timeoutSec === undefined) {
            root.timeout = null;
            inhibitorTimeout.stop();
        } else {
            root.timeout = Number(timeoutSec);
            inhibitorTimeout.start();
        }
    }

    function removeManualInhibitor() {
        if (root.timeout !== null) {
            root.timeout = null;
            inhibitorTimeout.stop();
        }
        if (root.activeInhibitors.includes("manual"))
            root.removeInhibitor("manual");
        SessionState.setIdleInhibited(false);
    }

    function _syncFromSessionState() {
        if (SessionState.idleInhibited) {
            if (!root.activeInhibitors.includes("manual"))
                root.addInhibitor("manual", I18n.tr("Manually activated by user"));
        } else if (root.activeInhibitors.includes("manual")) {
            root.removeInhibitor("manual");
        }
    }

    Timer {
        id: inhibitorTimeout
        repeat: true
        interval: 1000
        onTriggered: {
            if (root.timeout === null) {
                inhibitorTimeout.stop();
                return;
            }
            root.timeout -= 1;
            if (root.timeout <= 0)
                root.removeManualInhibitor();
        }
    }

    Loader {
        id: inhibitorSurfaceLoader
        active: root._nativeProbeDone && root.nativeInhibitorAvailable && root.isInhibited && !CompositorDriver.fullscreenActive
        sourceComponent: Item {
            id: inhibitorHost
            property var _inhibitor: null

            IdleInhibitorSurface {
                id: inhibitorSurface
            }

            // Dynamic creation keeps the singleton loadable on qs-rs runtimes
            // where Wayland IdleInhibitor type support is still landing.
            Component.onCompleted: {
                try {
                    const obj = Qt.createQmlObject(
                        'import QtQuick; import Quickshell.Wayland; IdleInhibitor {}',
                        inhibitorHost,
                        "IdleInhibitorDynamic"
                    );
                    if (obj) {
                        obj.window = inhibitorSurface;
                        obj.enabled = Qt.binding(() => root.isInhibited);
                        inhibitorHost._inhibitor = obj;
                    }
                } catch (e) {
                    console.warn("IdleInhibitorService: native IdleInhibitor unavailable:", e);
                }
            }

            Component.onDestruction: {
                if (inhibitorHost._inhibitor) {
                    inhibitorHost._inhibitor.destroy();
                    inhibitorHost._inhibitor = null;
                }
            }
        }
    }

    Process {
        id: systemdInhibitProcess
        running: root._fallbackActive
        command: [
            "systemd-inhibit",
            "--what=idle",
            "--who=nyxuri-shell",
            "--why=" + (root.reason || "Keep awake"),
            "--mode=block",
            "sleep",
            "infinity"
        ]
    }

    Connections {
        target: SessionState
        function onIdleInhibitedChanged() {
            root._syncFromSessionState();
        }
        function onStateLoaded() {
            root._syncFromSessionState();
        }
    }

    Component.onCompleted: {
        root._syncFromSessionState();
    }

    Component.onDestruction: {
        inhibitorTimeout.stop();
        systemdInhibitProcess.running = false;
        root.activeInhibitors = [];
        root.isInhibited = false;
    }
}
