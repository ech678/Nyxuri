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
    property bool _done: false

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
        root._done = false;
        telemetryProc._out = "";
        telemetryProc.command = argv;
        telemetryProc.running = true;
        pollTimeout.restart();
        return true;
    }

    function _finish(output) {
        if (root._done)
            return;
        root._done = true;
        pollTimeout.stop();
        const token = root.activeToken;
        root.busy = false;
        root.activeToken = "";
        root.telemetry(token, String(output || ""));
    }

    Component.onDestruction: {
        pollTimeout.stop();
        telemetryProc.running = false;
    }

    Timer {
        id: pollTimeout
        interval: 10000
        repeat: false
        onTriggered: {
            if (!telemetryProc.running)
                return;
            telemetryProc.running = false;
            root._finish("");
        }
    }

    Process {
        id: telemetryProc
        property string _out: ""

        command: []
        onRunningChanged: {
            if (running) {
                _out = "";
                root._done = false;
            }
        }
        stdout: StdioCollector {
            onStreamFinished: {
                telemetryProc._out = this.text;
            }
        }
        onExited: exitCode => {
            if (!root._done)
                root._finish(telemetryProc._out);
        }
    }
}
