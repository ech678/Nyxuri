pragma Singleton

import QtCore
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.commons.i18n

Singleton {
    id: root

    readonly property string backendBinary: "parecord"
    property string backendState: "unknown"
    readonly property bool backendAvailable: root.backendState === "available"
    property string state: "idle"
    property string targetKind: "microphone"
    property string outputPath: ""
    property string outputDirectory: ""
    property string errorMessage: ""
    property double startedAtMs: 0
    property double finishedAtMs: 0
    property double _nowMs: Date.now()
    property bool _settling: false
    property int _deadProbes: 0
    property bool _pendingStart: false
    property bool _pendingStop: false
    property bool _discard: false
    property int lastExitCode: 0

    readonly property bool isStarting: root.state === "starting"
    readonly property bool isRecording: root.state === "recording"
    readonly property bool isStopping: root.state === "stopping"
    readonly property bool isCompleted: root.state === "completed"
    readonly property bool isError: root.state === "error"
    readonly property bool isActive: root.isStarting || root.isRecording || root.isStopping
    readonly property real elapsedMs: root.isActive && root.startedAtMs > 0 ? Math.max(0, root._nowMs - root.startedAtMs) : (root.isCompleted && root.finishedAtMs > root.startedAtMs ? root.finishedAtMs - root.startedAtMs : 0)

    signal started(string path)
    signal finished(string path)
    signal failed(string message)

    function pad(value) {
        return Math.floor(Math.max(0, value)).toString().padStart(2, "0");
    }

    function elapsedText() {
        const total = Math.floor(root.elapsedMs / 1000);
        return root.pad(total / 60) + ":" + root.pad(total % 60);
    }

    function directoryFor(target) {
        return target === "system" ? UiPreferences.recordingSystemAudioDirectory : UiPreferences.recordingMicrophoneDirectory;
    }

    function expandHome(path) {
        const value = String(path || "");
        if (value.startsWith("~/"))
            return String(Paths.homeDir) + value.slice(1);
        return value;
    }

    function stampNow() {
        const date = new Date();
        return date.getFullYear() + "-" + root.pad(date.getMonth() + 1) + "-" + root.pad(date.getDate()) + "_" + root.pad(date.getHours()) + "-" + root.pad(date.getMinutes()) + "-" + root.pad(date.getSeconds());
    }

    function sinkMonitorName() {
        const properties = VolumeService.nodeProperties(VolumeService.sink);
        const name = String(properties["node.name"] || VolumeService.sink?.name || "");
        return name.length > 0 ? name + ".monitor" : "@DEFAULT_MONITOR@";
    }

    function reportError(message) {
        root.errorMessage = String(message || "");
        root.state = "error";
        root._pendingStart = false;
        root._pendingStop = false;
        root._discard = false;
        root._settling = false;
        stopTimeout.stop();
        hardStopTimeout.stop();
        exitWatchdog.stop();
        root.failed(root.errorMessage);
    }

    function probeBackend() {
        if (verifyProcess.running)
            return;
        root.backendState = "checking";
        verifyProcess.running = true;
    }

    function start(target) {
        const kind = target === "system" ? "system" : "microphone";
        if (root.isActive || root.isStarting || recorder.running || ensureDirectory.running || outputCheck.running) {
            root.failed(I18n.tr("A recording is already running"));
            return false;
        }
        if (!root.backendAvailable) {
            root.probeBackend();
            root.reportError(I18n.tr("Recording backend is unavailable: %1").arg(root.backendBinary));
            return false;
        }
        const directory = root.expandHome(root.directoryFor(kind));
        root.targetKind = kind;
        root.outputDirectory = directory;
        root.outputPath = directory + "/Nyxuri_" + root.stampNow() + ".wav";
        root.errorMessage = "";
        root.startedAtMs = 0;
        root.finishedAtMs = 0;
        root._nowMs = Date.now();
        root._pendingStart = true;
        root._pendingStop = false;
        root._settling = false;
        root._discard = false;
        root._deadProbes = 0;
        root.lastExitCode = 0;
        stopTimeout.stop();
        hardStopTimeout.stop();
        exitWatchdog.stop();
        if (aliveProbe.running)
            aliveProbe.running = false;
        root.state = "starting";
        ensureDirectory.running = false;
        ensureDirectory.command = ["mkdir", "-p", directory];
        ensureDirectory.running = true;
        return true;
    }

    function stop() {
        if (root.isStarting) {
            root._pendingStart = false;
            root._pendingStop = false;
            if (ensureDirectory.running)
                ensureDirectory.running = false;
            if (outputCheck.running)
                outputCheck.running = false;
            root.state = "idle";
            return false;
        }
        if (!recorder.running) {
            if (root.isRecording || root.isStopping)
                root.handleRecorderExit(root.lastExitCode);
            return false;
        }
        root._pendingStop = true;
        root._nowMs = Date.now();
        root.state = "stopping";
        recorder.signal(2);
        stopTimeout.restart();
        exitWatchdog.stop();
        return true;
    }

    function handleRecorderExit(exitCode) {
        const wasStopping = root._pendingStop || root.state === "stopping";
        root.lastExitCode = Number(exitCode) || 0;
        stopTimeout.stop();
        hardStopTimeout.stop();
        exitWatchdog.stop();
        if (aliveProbe.running)
            aliveProbe.running = false;
        root._pendingStop = false;
        root._deadProbes = 0;
        if (root._discard) {
            root._discard = false;
            root._settling = false;
            root.state = "idle";
            return;
        }
        if (root._settling)
            return;
        if (root.state === "error" || root.state === "completed" || root.state === "idle")
            return;
        if (!wasStopping && root.lastExitCode !== 0) {
            root.reportError(I18n.tr("Recording failed"));
            return;
        }
        root._settling = true;
        root.state = "stopping";
        outputCheck.command = ["test", "-s", root.outputPath];
        outputCheck.running = true;
    }

    function completeWithPath() {
        root.finishedAtMs = Date.now();
        root._nowMs = root.finishedAtMs;
        root._settling = true;
        root.state = "completed";
        root.finished(root.outputPath);
    }

    function clear() {
        const busy = root.isActive || root.isStarting || recorder.running || ensureDirectory.running || outputCheck.running;
        root._discard = busy;
        root._pendingStart = false;
        if (ensureDirectory.running)
            ensureDirectory.running = false;
        if (outputCheck.running)
            outputCheck.running = false;
        if (aliveProbe.running)
            aliveProbe.running = false;
        exitWatchdog.stop();
        if (recorder.running) {
            root._pendingStop = true;
            recorder.signal(2);
            stopTimeout.restart();
        } else {
            stopTimeout.stop();
            hardStopTimeout.stop();
            root._pendingStop = false;
        }
        root._settling = false;
        root._deadProbes = 0;
        root.state = "idle";
        root.errorMessage = "";
        root.outputPath = "";
        root.startedAtMs = 0;
        root.finishedAtMs = 0;
    }

    Component.onCompleted: root.probeBackend()

    Timer {
        id: stopTimeout
        interval: 3000
        repeat: false
        onTriggered: {
            if (!recorder.running)
                return;
            recorder.signal(15);
            hardStopTimeout.restart();
        }
    }

    Timer {
        id: hardStopTimeout
        interval: 3000
        repeat: false
        onTriggered: {
            if (recorder.running)
                recorder.signal(9);
        }
    }

    Component.onDestruction: {
        elapsedTimer.stop();
        stopTimeout.stop();
        hardStopTimeout.stop();
        exitWatchdog.stop();
        if (aliveProbe.running)
            aliveProbe.running = false;
        if (ensureDirectory.running)
            ensureDirectory.running = false;
        if (outputCheck.running)
            outputCheck.running = false;
        if (recorder.running)
            recorder.signal(15);
    }

    Timer {
        id: elapsedTimer
        interval: 250
        repeat: true
        running: root.isActive
        onTriggered: root._nowMs = Date.now()
    }

    Process {
        id: verifyProcess
        command: ["which", root.backendBinary]
        onExited: exitCode => {
            root.backendState = exitCode === 0 ? "available" : "missing";
        }
    }

    Process {
        id: ensureDirectory
        command: ["mkdir", "-p", root.outputDirectory]
        onExited: exitCode => {
            if (root.state !== "starting" || !root._pendingStart)
                return;
            if (exitCode !== 0) {
                root.reportError(I18n.tr("Unable to create the recording folder"));
                return;
            }
            const args = [root.backendBinary, "--file", root.outputPath];
            if (root.targetKind === "system")
                args.push("--device", root.sinkMonitorName());
            root._pendingStart = false;
            recorder.command = args;
            recorder.running = true;
            root.startedAtMs = Date.now();
            root._nowMs = root.startedAtMs;
            root.state = "recording";
            root.started(root.outputPath);
        }
    }

    Timer {
        id: exitWatchdog
        interval: 700
        repeat: true
        running: root.isRecording && root.startedAtMs > 0 && !root._settling
        onTriggered: {
            if (root.state !== "recording" || root._settling)
                return;
            if (root.elapsedMs < 1200)
                return;
            if (ensureDirectory.running || aliveProbe.running)
                return;
            aliveProbe.command = ["python3", Paths.systemScriptsDir + "/process-match.py", root.backendBinary, root.outputPath];
            aliveProbe.running = true;
        }
    }

    Process {
        id: aliveProbe
        onExited: exitCode => {
            if (exitCode !== 1 || root._settling || root.state !== "recording")
                return;
            root._deadProbes += 1;
            if (root._deadProbes >= 2)
                root.handleRecorderExit(1);
        }
    }

    Process {
        id: recorder
        onExited: exitCode => root.handleRecorderExit(exitCode)
    }

    Process {
        id: outputCheck
        onExited: exitCode => {
            if (root._discard)
                return;
            if (exitCode !== 0) {
                root.reportError(I18n.tr("Recording file was not written"));
                return;
            }
            root.completeWithPath();
        }
    }
}
