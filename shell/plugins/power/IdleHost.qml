import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

import qs.services.system
// Service entry point for shell.power (kinds = ["overlay", "service"]).
// Instantiates IdleBackend + IdleFadeOverlay and self-registers on
// ActionGateway.powerHost; unloading shell.power tears down all monitors.
Scope {
    id: root

    IdleBackend {
        id: idleBackend
    }

    IdleFadeOverlay {
        backend: idleBackend
    }

    IpcHandler {
        target: "idle"

        function status(): string {
            return JSON.stringify({
                enabled: idleBackend.enabled,
                inhibited: IdleInhibitorService.isInhibited,
                idleSeconds: idleBackend.currentIdleSeconds(),
                fadePending: idleBackend.fadePending,
                fadeDuration: idleBackend.fadeDuration,
                nativeIdleMonitorAvailable: idleBackend.nativeIdleMonitorAvailable
            });
        }

        function cancel(): void {
            idleBackend.cancelFade();
        }

        function setEnabled(enabled: bool): void {
            idleBackend.setEnabled(enabled);
        }
    }

    Component.onCompleted: {
        ActionGateway.registerHost("powerHost", idleBackend, "shell.power");
    }

    Component.onDestruction: {
        ActionGateway.unregisterHost("powerHost", idleBackend, "shell.power");
    }
}
