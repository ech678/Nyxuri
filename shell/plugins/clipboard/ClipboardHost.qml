import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Scope {
    id: root

    property bool active: false

    Component.onCompleted: ActionGateway.clipboardHost = root
    Component.onDestruction: {
        if (ActionGateway.clipboardHost === root)
            ActionGateway.clipboardHost = null;
    }

    readonly property var windowItem: clipboardLoader.item
    readonly property string windowPhase: windowItem ? windowItem.windowPhase : "hidden"

    function open(): string {
        if (!root.active) {
            root.active = true;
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
                visible: root.windowItem ? root.windowItem.visible : false
            });
        }
    }

    LazyLoader {
        id: clipboardLoader
        active: root.active

        ClipboardWindow {
            id: window

            Component.onCompleted: window.openWindow()
            onClosedAndHidden: root.active = false
        }
    }
}
