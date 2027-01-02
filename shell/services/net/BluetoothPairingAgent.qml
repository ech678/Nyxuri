pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.commons.i18n

Singleton {
    id: root

    readonly property string helperPath: String(Quickshell.env("NYXURI_BLUETOOTH_AGENT_CMD") || "bluetoothctl")
    readonly property bool usesOverride: String(Quickshell.env("NYXURI_BLUETOOTH_AGENT_CMD") || "").length > 0

    property bool probeChecked: false
    property bool helperFound: false
    property bool _probeInFlight: false
    property bool _startAfterProbe: false
    property bool _startAfterExit: false
    property bool _processExited: true
    property string state: "idle"
    property string requestKind: ""
    property string deviceAddress: ""
    property string deviceName: ""
    property string passkey: ""
    property string lastResult: ""
    property string lastAnswer: ""
    property string errorMessage: ""

    readonly property bool available: root.helperFound
    readonly property bool running: agentProcess.running
    readonly property bool promptActive: root.state === "prompting"
    readonly property bool busy: root.state === "starting" || root.state === "responding"
    readonly property string requestLabel: {
        switch (root.requestKind) {
        case "passkey-confirm":
            return I18n.tr("Confirm pairing passkey");
        case "passkey":
            return I18n.tr("Enter pairing passkey");
        case "pin":
            return I18n.tr("Enter pairing PIN");
        case "confirm":
            return I18n.tr("Confirm pairing request");
        case "authorize":
            return I18n.tr("Authorize pairing service");
        case "display":
            return I18n.tr("Pairing passkey");
        default:
            return I18n.tr("Bluetooth pairing");
        }
    }

    signal promptOpened
    signal promptResolved(bool accepted)

    function resetPrompt() {
        root.requestKind = "";
        root.deviceAddress = "";
        root.deviceName = "";
        root.passkey = "";
    }

    function start() {
        if (root.promptActive || root.busy)
            return false;
        if (!root.probeChecked) {
            root._startAfterProbe = true;
            root.probe();
            if (!root._probeInFlight) {
                root._startAfterProbe = false;
                return root._beginStart();
            }
            return true;
        }
        if (root._probeInFlight) {
            root._startAfterProbe = true;
            return true;
        }
        return root._beginStart();
    }

    function _beginStart() {
        if (!root.helperFound) {
            root.state = "unavailable";
            root.errorMessage = I18n.tr("Bluetooth pairing agent is unavailable");
            return false;
        }
        if (!root._processExited) {
            root._startAfterExit = true;
            return true;
        }
        root.resetPrompt();
        root.state = "starting";
        root.lastResult = "";
        root.lastAnswer = "";
        root.errorMessage = "";
        root._processExited = false;
        agentProcess.command = [root.helperPath];
        agentProcess.running = true;
        return true;
    }

    function stop() {
        root._startAfterProbe = false;
        root._startAfterExit = false;
        if (agentProcess.running)
            agentProcess.running = false;
        root.state = "idle";
        root.resetPrompt();
    }

    function _resolvePairing(result, accepted) {
        root.lastResult = result;
        root.errorMessage = result === "failed" ? I18n.tr("Pairing failed") : "";
        root.state = result;
        root.resetPrompt();
        root.promptResolved(accepted);
        if (agentProcess.running)
            agentProcess.running = false;
    }

    function probe() {
        root.probeChecked = true;
        if (root.usesOverride) {
            root._probeInFlight = false;
            root.helperFound = root.helperPath.length > 0;
            return;
        }
        root._probeInFlight = true;
        probeProcess.command = ["which", root.helperPath];
        probeProcess.running = true;
    }

    function respond(answer) {
        const text = String(answer ?? "");
        if (!root.promptActive || !agentProcess.running || /[\r\n]/.test(text) || text.indexOf("\u0000") >= 0)
            return false;
        root.lastAnswer = text;
        agentProcess.write(text + "\n");
        root.state = "responding";
        root.resetPrompt();
        return true;
    }

    function accept() {
        return root.respond("yes");
    }

    function reject() {
        return root.respond("no");
    }

    function submitPasskey(value) {
        const digits = String(value || "").replace(/\D/g, "");
        if (digits.length === 0)
            return false;
        return root.respond(digits);
    }

    function submitPin(value) {
        const pin = String(value || "").trim();
        if (pin.length === 0 || /[\r\n]/.test(pin))
            return false;
        return root.respond(pin);
    }

    function parseDevice(line) {
        const match = String(line || "").match(/\[(?:NEW|CHG)\]\s+Device\s+([0-9A-Fa-f:]{17})\s*(.*)$/);
        if (!match)
            return false;
        root.deviceAddress = String(match[1]).toUpperCase();
        const rest = String(match[2] || "").trim();
        if (rest.length > 0 && !rest.startsWith("Connected") && !rest.startsWith("Trusted"))
            root.deviceName = rest;
        return true;
    }

    function handleLine(line) {
        const text = String(line || "").trim();
        if (text.length === 0)
            return;
        root.parseDevice(text);

        let match = text.match(/Confirm passkey\s+(\d+)/i);
        if (match) {
            root.requestKind = "passkey-confirm";
            root.passkey = String(match[1]);
            root.state = "prompting";
            root.promptOpened();
            return;
        }
        match = text.match(/Enter passkey/i) || text.match(/Enter the passkey/i);
        if (match) {
            root.requestKind = "passkey";
            root.passkey = "";
            root.state = "prompting";
            root.promptOpened();
            return;
        }
        match = text.match(/Enter PIN code/i) || text.match(/Enter the PIN/i);
        if (match) {
            root.requestKind = "pin";
            root.state = "prompting";
            root.promptOpened();
            return;
        }
        match = text.match(/Display passkey\s+(\d+)/i) || text.match(/Passkey:\s*(\d+)/i);
        if (match) {
            root.requestKind = "display";
            root.passkey = String(match[1]);
            root.state = "prompting";
            root.promptOpened();
            return;
        }
        if (/Authorize service/i.test(text)) {
            root.requestKind = "authorize";
            root.state = "prompting";
            root.promptOpened();
            return;
        }
        if (/Request confirmation/i.test(text) || /Confirm pairing/i.test(text)) {
            root.requestKind = "confirm";
            root.state = "prompting";
            root.promptOpened();
            return;
        }
        if (/Pairing successful|Pairing complete|paired successfully/i.test(text)) {
            root._resolvePairing("paired", true);
            return;
        }
        if (/Failed to pair|Pairing failed|AuthenticationFailed|Authentication rejected|Pairing rejected/i.test(text)) {
            root._resolvePairing("failed", false);
        }
    }

    // Lazy probe: start() probes on demand so idle boot spawns zero subprocesses.

    Connections {
        target: BluetoothService

        function onOperationStarted(operation) {
            if (operation === "pair")
                root.start();
        }
    }

    Component.onDestruction: {
        probeProcess.running = false;
        root._startAfterExit = false;
        agentProcess.running = false;
    }

    Process {
        id: probeProcess
        command: ["which", "bluetoothctl"]
        onExited: exitCode => {
            root._probeInFlight = false;
            root.helperFound = exitCode === 0;
            if (root._startAfterProbe) {
                root._startAfterProbe = false;
                root.start();
            }
        }
    }

    Process {
        id: agentProcess
        command: [root.helperPath]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root.handleLine(line)
        }
        stderr: SplitParser {
            onRead: line => root.handleLine(line)
        }
        onExited: exitCode => {
            root._processExited = true;
            if (root._startAfterExit) {
                root._startAfterExit = false;
                root.start();
                return;
            }
            if (root.state === "paired" || root.state === "failed")
                return;
            if (root.promptActive) {
                root.lastResult = "failed";
                root.errorMessage = I18n.tr("Pairing agent exited");
                root.state = "failed";
                root.resetPrompt();
                root.promptResolved(false);
                return;
            }
            root.state = "idle";
        }
    }
}
