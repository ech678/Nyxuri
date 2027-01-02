pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

import qs.services.input
Scope {
    id: root

    property bool active: false

    KeepWarm {
        id: clipboardKeepWarm
        active: root.active
        keepMs: 30000
    }

    Component.onCompleted: ActionGateway.registerHost("clipboardHost", root, "shell.clipboard")
    Component.onDestruction: {
        ActionGateway.unregisterHost("clipboardHost", root, "shell.clipboard");
    }

    // Keep ClipboardService alive while shell.clipboard is enabled so background
    // wl-paste watchers capture clipboard history before the first Mod+V open.
    readonly property bool _watcherBound: ClipboardService.watcherRunning
    readonly property var windowItem: clipboardLoader.item
    readonly property string windowPhase: windowItem ? windowItem.windowPhase : "hidden"

    function open(): string {
        if (!root.active) {
            root.active = true;
            if (windowItem)
                windowItem.openWindow();
            return "OPENING";
        }
        if (windowItem)
            windowItem.openWindow();
        return root.windowPhase.toUpperCase();
    }

    function close(): string {
        if (windowItem)
            windowItem.requestClose();
        return root.windowPhase.toUpperCase();
    }

    function toggle(): string {
        if (!root.active) {
            root.active = true;
            if (windowItem)
                windowItem.openWindow();
            return "OPENING";
        }
        if (windowItem)
            windowItem.toggleWindow();
        return root.windowPhase.toUpperCase();
    }

    IpcHandler {
        target: "clipboard"

        function toggle(): string {
            return root.toggle();
        }

        function open(): string {
            return root.open();
        }

        function close(): string {
            return root.close();
        }

        function lifecycle(): string {
            return JSON.stringify({
                phase: root.windowPhase,
                window_loaded: root.windowItem !== null,
                visible: root.windowItem ? root.windowItem.visible : false,
                watcher_running: ClipboardService.watcherRunning,
                external_watcher: ClipboardService.externalWatcherDetected,
                dependencies: ClipboardService.dependencies,
                available: ClipboardService.available,
                can_paste: ClipboardService.canPaste,
                paste_backend: ClipboardService.pasteBackend,
                entries_count: (ClipboardService.entries || []).length,
                error: ClipboardService.error
            });
        }
    }

    LazyLoader {
        id: clipboardLoader
        active: clipboardKeepWarm.retained

        ClipboardWindow {
            id: window

            Component.onCompleted: {
                if (root.active)
                    window.openWindow();
            }
            onClosedAndHidden: root.active = false
        }
    }
}
