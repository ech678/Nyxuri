// Nyxuri D4i: central executor for CustomButton telemetry polling.
// Plugin views must not own Process instances (audit-lifecycle LIFE008):
// CustomButton.qml registers a token here and polls on its own Timer; raw
// stdout comes back through the telemetry(token, rawOutput) signal and the
// view keeps parsing/formatting. Argv arrays only — never a shell string.

pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services

Item {
    id: root

    signal telemetry(string token, string rawOutput)

    property int nextTokenId: 0
    property string activeToken: ""
    property bool busy: false
    property var _activeHandle: null

    function nextToken() {
        root.nextTokenId += 1;
        return "customButton-" + root.nextTokenId;
    }

    // Pull-based poll: a single execution slot serves every registered
    // button; callers hitting a busy slot are skipped until their next tick.
    function poll(token, args) {
        if (root.busy || !Array.isArray(args) || args.length === 0)
            return false;
        const argv = args.map(part => String(part || "").trim()).filter(part => part.length > 0);
        if (argv.length === 0)
            return false;
        root.busy = true;
        root.activeToken = String(token || "");
        root._activeHandle = CommandRunner.run(argv, { timeoutMs: 10000 }, result => {
            root._activeHandle = null;
            const finishedToken = root.activeToken;
            root.busy = false;
            root.activeToken = "";
            root.telemetry(finishedToken, result.timedOut ? "" : String(result.stdout || ""));
        });
        return true;
    }

    Component.onDestruction: {
        const handle = root._activeHandle;
        root._activeHandle = null;
        if (handle && typeof handle.cancel === "function")
            handle.cancel();
        root.busy = false;
        root.activeToken = "";
    }
}
