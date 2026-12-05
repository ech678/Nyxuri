// Nyxuri D4i: central executor for CustomButton telemetry polling.
// Plugin views must not own Process instances (audit-lifecycle LIFE008):
// CustomButton.qml registers a token here and polls on its own Timer; raw
// stdout comes back through the telemetry(token, rawOutput) signal and the
// view keeps parsing/formatting. Argv arrays only — never a shell string.

pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    signal telemetry(string token, string rawOutput)

    property int nextTokenId: 0
    property string activeToken: ""
    property bool busy: false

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
        telemetryProc.command = argv;
        telemetryProc.running = true;
        return true;
    }

    Component.onDestruction: {
        telemetryProc.running = false;
    }

    Process {
        id: telemetryProc

        command: []
        stdout: StdioCollector {
            onStreamFinished: {
                const token = root.activeToken;
                const raw = this.text;
                root.busy = false;
                root.activeToken = "";
                root.telemetry(token, raw);
            }
        }
    }
}
