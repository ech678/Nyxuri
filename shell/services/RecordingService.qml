pragma Singleton

import QtCore
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.commons.i18n

Singleton {
    id: root

    readonly property string backendBinary: "wf-recorder"
    property string backendState: "unknown"
    readonly property bool backendAvailable: root.backendState === "available"
    property string state: "idle"
    property string recordingType: "video"
    property string outputPath: ""
    property string outputDirectory: ""
    property string errorMessage: ""
    property double startedAtMs: 0
    property double finishedAtMs: 0
    property string targetKind: "output"
    property string targetOutputName: ""
    property string targetGeometry: ""
    property var pendingOptions: ({})

    property double _nowMs: Date.now()
    property bool _pendingStart: false
    property bool _pendingStop: false
    property bool _convertPending: false
    property int lastExitCode: 0
    property bool _settling: false
    property int _deadProbes: 0
    property bool _gifPending: false
    property bool _gifConvertStarted: false

    readonly property bool isStarting: root.state === "starting"
    readonly property bool isRecording: root.state === "recording"
    readonly property bool isStopping: root.state === "stopping"
    readonly property bool isFinalizing: root.state === "finalizing"
    readonly property bool isCompleted: root.state === "completed"
    readonly property bool isError: root.state === "error"
    readonly property bool isActive: root.isStarting || root.isRecording || root.isStopping || root.isFinalizing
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

    function directoryFor(type) {
        if (type === "gif")
            return UiPreferences.recordingGifDirectory;
        return UiPreferences.recordingVideoDirectory;
    }

    function expandHome(path) {
        const value = String(path || "");
        if (value.startsWith("~/"))
            return String(StandardPaths.writableLocation(StandardPaths.HomeLocation)) + value.slice(1);
        return value;
    }

    function stampNow() {
        const date = new Date();
        return date.getFullYear() + "-" + root.pad(date.getMonth() + 1) + "-" + root.pad(date.getDate()) + "_" + root.pad(
                    date.getHours()) + "-" + root.pad(date.getMinutes()) + "-" + root.pad(date.getSeconds());
    }

    function reportError(message) {
        root.errorMessage = String(message || "");
        root.state = "error";
        root._pendingStart = false;
        root._pendingStop = false;
        root.failed(root.errorMessage);
    }

    function clear() {
        if (root.isActive)
            root.stop();
        root.state = "idle";
        root.errorMessage = "";
        root.outputPath = "";
        root.startedAtMs = 0;
        root.finishedAtMs = 0;
        root._pendingStart = false;
        root._pendingStop = false;
        root._convertPending = false;
    }

    function probeBackend() {
        if (verifyProcess.running)
            return;
        root.backendState = "checking";
        verifyProcess.running = true;
    }

    function start(options) {
        const opts = options && typeof options === "object" ? options : ({});
        if (root.isActive || root.isStarting) {
            root.reportError(I18n.tr("A recording is already running"));
            return false;
        }
        if (!root.backendAvailable) {
            root.probeBackend();
            root.reportError(I18n.tr("Recording backend is unavailable: %1").arg(root.backendBinary));
            return false;
        }

        const type = opts.type === "gif" ? "gif" : "video";
        const directory = root.expandHome(root.directoryFor(type));
        root.recordingType = type;
        root.outputDirectory = directory;
        root.targetKind = opts.geometry ? "region" : "output";
        root.targetOutputName = String(opts.outputName || "");
        root.targetGeometry = String(opts.geometry || "");
        root.errorMessage = "";
        root.finishedAtMs = 0;
        root.startedAtMs = 0;
        root._nowMs = Date.now();
        root.outputPath = directory + "/Nyxuri_" + root.stampNow() + (type === "gif" ? ".mp4" : ".mp4");
        root.pendingOptions = opts;
        root._pendingStart = true;
        root._settling = false;
        root._deadProbes = 0;
        root._gifPending = false;
        root._gifConvertStarted = false;
        root.state = "starting";
        ensureDirectory.running = false;
        ensureDirectory.command = ["mkdir", "-p", directory];
        ensureDirectory.running = true;
        return true;
    }

    function startOutput(outputName) {
        return root.start({
                              "type": "video",
                              "outputName": String(outputName || "")
                          });
    }

    function startGif(options) {
        const opts = options && typeof options === "object" ? options : ({});
        return root.start({
                              "type": "gif",
                              "outputName": String(opts.outputName || ""),
                              "geometry": String(opts.geometry || "")
                          });
    }

    function startRegion(outputName) {
        if (root.isActive)
            return false;
        if (!root.backendAvailable) {
            root.probeBackend();
            root.reportError(I18n.tr("Recording backend is unavailable: %1").arg(root.backendBinary));
            return false;
        }
        root.targetOutputName = String(outputName || "");
        root.state = "starting";
        slurpProcess.running = true;
        return true;
    }

    function launchRecorder() {
        if (!root._pendingStart)
            return;
        root._pendingStart = false;
        const args = [root.backendBinary, "-f", root.outputPath];
        if (root.targetOutputName.length > 0)
            args.push("-o", root.targetOutputName);
        if (root.targetGeometry.length > 0)
            args.push("-g", root.targetGeometry);
        recorder.command = args;
        recorder.running = true;
        root.startedAtMs = Date.now();
        root._nowMs = root.startedAtMs;
        root.state = "recording";
        root.started(root.outputPath);
    }

    function stop() {
        if (root.isStarting) {
            root._pendingStart = false;
            root.state = "idle";
            return false;
        }
        if (!recorder.running) {
            if (root.isActive)
                root.settleAfterExit();
            return false;
        }
        root._pendingStop = true;
        root._nowMs = Date.now();
        recorder.signal(2);
        stopTimeout.restart();
        if (root.recordingType === "gif") {
            root.state = "finalizing";
            root._gifPending = true;
            gifConvertDelay.restart();
        } else {
            root.state = "stopping";
            root.settleAfterExit();
        }
        return true;
    }

    function settleAfterExit() {
        if (root._settling)
            return;
        root._settling = true;
        stopTimeout.stop();
        hardStopTimeout.stop();
        root._pendingStop = false;
        if (root.recordingType === "gif") {
            root.state = "finalizing";
            root._gifPending = true;
            return;
        }
        root.completeWithPath();
    }

    function completeWithPath() {
        root.finishedAtMs = Date.now();
        root._nowMs = root.finishedAtMs;
        root.state = "completed";
        root.finished(root.outputPath);
    }

    function convertGif() {
        gifOutputPath = root.outputPath.replace(/\.mp4$/, ".gif");
        root.state = "finalizing";
        root._gifConvertStarted = true;
        convertProcess.command = ["ffmpeg", "-y", "-i", root.outputPath, "-vf",
                                  "fps=15,scale=800:-1:flags=lanczos,split[s0][s1];[s0]palettegen[p];[s1][p]paletteuse",
                                  gifOutputPath];
        convertProcess.running = true;
        convertWatchdog.running = true;
    }

    function finishGif() {
        if (root.state === "completed")
            return;
        root.outputPath = gifOutputPath;
        root.completeWithPath();
    }

    property string gifOutputPath: ""

    Component.onCompleted: root.probeBackend()

    Component.onDestruction: {
        elapsedTimer.stop();
        stopTimeout.stop();
        hardStopTimeout.stop();
        exitWatchdog.stop();
        convertWatchdog.stop();
        gifConvertDelay.stop();
        if (aliveProbe.running)
            aliveProbe.running = false;
        if (gifProbe.running)
            gifProbe.running = false;
        if (recorder.running)
            recorder.signal(15);
        if (slurpProcess.running)
            slurpProcess.running = false;
        if (convertProcess.running)
            convertProcess.running = false;
    }

    Timer {
        id: elapsedTimer
        interval: 250
        repeat: true
        running: root.isActive
        onTriggered: root._nowMs = Date.now()
    }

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
            if (exitCode !== 0) {
                root.reportError(I18n.tr("Unable to create the recording folder"));
                return;
            }
            root.launchRecorder();
        }
    }

    Timer {
        id: exitWatchdog
        interval: 700
        repeat: true
        running: root.isActive && root.startedAtMs > 0 && !root._settling
        onTriggered: {
            if (root.state === "starting")
                return;
            if (root.state === "finalizing") {
                if (root._gifConvertStarted || convertProcess.running || gifProbe.running || aliveProbe.running)
                    return;
                aliveProbe.command = ["pgrep", "-f", root.outputPath];
                aliveProbe.running = true;
                return;
            }
            if (root._settling)
                return;
            if (root.elapsedMs < 1200)
                return;
            if (ensureDirectory.running || convertProcess.running || aliveProbe.running)
                return;
            aliveProbe.command = ["pgrep", "-f", root.outputPath];
            aliveProbe.running = true;
        }
    }

    Process {
        id: aliveProbe
        onExited: exitCode => {
            if (exitCode === 0) {
                root._deadProbes = 0;
                return;
            }
            root._deadProbes += 1;
            if (root._deadProbes < 2)
                return;
            if (root.isRecording || root.isStopping) {
                root.settleAfterExit();
                return;
            }
            if (root.state === "finalizing" && root._gifPending && !root._gifConvertStarted && !convertProcess.running) {
                root._gifPending = false;
                root._gifConvertStarted = true;
                root.convertGif();
            }
        }
    }

    Process {
        id: recorder
        onExited: exitCode => {
            root.lastExitCode = exitCode;
            root.settleAfterExit();
        }
    }

    Timer {
        id: gifConvertDelay
        interval: 1200
        repeat: false
        onTriggered: {
            if (root.state === "finalizing" && root._gifPending && !root._gifConvertStarted) {
                root._gifPending = false;
                root._gifConvertStarted = true;
                root.convertGif();
            }
        }
    }

    Timer {
        id: convertWatchdog
        interval: 700
        repeat: true
        running: root.state === "finalizing"
        onTriggered: {
            if (convertProcess.running || gifProbe.running)
                return;
            if (!convertProcess.running && root.state === "finalizing")
                gifProbe.command = ["pgrep", "-f", gifOutputPath];
            gifProbe.running = true;
        }
    }

    Process {
        id: gifProbe
        onExited: exitCode => {
            if (exitCode !== 0 && root.state === "finalizing") {
                convertWatchdog.stop();
                root.finishGif();
            }
        }
    }

    Process {
        id: convertProcess
        onExited: exitCode => {
            convertWatchdog.stop();
            if (exitCode === 0) {
                root.finishGif();
                return;
            }
            root.reportError(I18n.tr("GIF conversion failed"));
        }
    }

    Process {
        id: slurpProcess
        command: ["slurp"]
        stdout: StdioCollector {
            onStreamFinished: {
                const geometry = String(this.text || "").trim();
                if (geometry.length === 0) {
                    root.state = "idle";
                    return;
                }
                root.targetGeometry = geometry;
                root._pendingStart = true;
                root.state = "starting";
                root.outputPath = root.expandHome(root.directoryFor("video")) + "/Nyxuri_" + root.stampNow() + ".mp4";
                root.recordingType = "video";
                root.outputDirectory = root.expandHome(root.directoryFor("video"));
                ensureDirectory.running = false;
                ensureDirectory.command = ["mkdir", "-p", root.outputDirectory];
                ensureDirectory.running = true;
            }
        }
        onExited: exitCode => {
            if (exitCode !== 0) {
                root._pendingStart = false;
                root.state = "idle";
            }
        }
    }
}
