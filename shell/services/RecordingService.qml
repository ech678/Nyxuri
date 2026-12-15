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
    property bool _discard: false
    property string _checkKind: ""
    property string _checkPath: ""
    property string _gifSourcePath: ""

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
        return date.getFullYear() + "-" + root.pad(date.getMonth() + 1) + "-" + root.pad(date.getDate()) + "_" + root.pad(date.getHours()) + "-" + root.pad(date.getMinutes()) + "-" + root.pad(date.getSeconds());
    }

    function reportError(message) {
        root.errorMessage = String(message || "");
        root.state = "error";
        root._pendingStart = false;
        root._pendingStop = false;
        root._gifPending = false;
        root._gifConvertStarted = false;
        root._discard = false;
        root._settling = false;
        stopTimeout.stop();
        hardStopTimeout.stop();
        exitWatchdog.stop();
        gifConvertDelay.stop();
        convertTimeout.stop();
        root.failed(root.errorMessage);
    }

    function clear() {
        const busy = root.isActive || root.isStarting || recorder.running || slurpProcess.running || ensureDirectory.running || convertProcess.running || outputCheck.running;
        root._discard = busy;
        root._pendingStart = false;
        if (slurpProcess.running)
            slurpProcess.running = false;
        if (ensureDirectory.running)
            ensureDirectory.running = false;
        if (convertProcess.running)
            convertProcess.running = false;
        if (outputCheck.running)
            outputCheck.running = false;
        if (aliveProbe.running)
            aliveProbe.running = false;
        gifConvertDelay.stop();
        exitWatchdog.stop();
        convertTimeout.stop();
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
        root._gifPending = false;
        root._gifConvertStarted = false;
        root._deadProbes = 0;
        root._checkKind = "";
        root._checkPath = "";
        root.state = "idle";
        root.errorMessage = "";
        root.outputPath = "";
        root.gifOutputPath = "";
        root._gifSourcePath = "";
        root.startedAtMs = 0;
        root.finishedAtMs = 0;
    }

    function probeBackend() {
        if (verifyProcess.running)
            return;
        root.backendState = "checking";
        verifyProcess.running = true;
    }

    function start(options) {
        const opts = options && typeof options === "object" ? options : ({});
        if (root.isActive || root.isStarting || recorder.running || slurpProcess.running || ensureDirectory.running || convertProcess.running || outputCheck.running) {
            root.failed(I18n.tr("A recording is already running"));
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
        root.outputPath = directory + "/Nyxuri_" + root.stampNow() + ".mp4";
        root.gifOutputPath = "";
        root._gifSourcePath = type === "gif" ? root.outputPath : "";
        root.pendingOptions = opts;
        root._pendingStart = true;
        root._pendingStop = false;
        root._settling = false;
        root._discard = false;
        root._deadProbes = 0;
        root._gifPending = false;
        root._gifConvertStarted = false;
        root._checkKind = "";
        root._checkPath = "";
        root.lastExitCode = 0;
        stopTimeout.stop();
        hardStopTimeout.stop();
        exitWatchdog.stop();
        gifConvertDelay.stop();
        convertTimeout.stop();
        if (aliveProbe.running)
            aliveProbe.running = false;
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
        if (root.isActive || root.isStarting || recorder.running || slurpProcess.running || ensureDirectory.running || convertProcess.running || outputCheck.running) {
            root.failed(I18n.tr("A recording is already running"));
            return false;
        }
        if (!root.backendAvailable) {
            root.probeBackend();
            root.reportError(I18n.tr("Recording backend is unavailable: %1").arg(root.backendBinary));
            return false;
        }
        root.recordingType = "video";
        root.targetOutputName = String(outputName || "");
        root.targetGeometry = "";
        root.targetKind = "region";
        root.errorMessage = "";
        root.finishedAtMs = 0;
        root.startedAtMs = 0;
        root._nowMs = Date.now();
        root.outputPath = "";
        root.outputDirectory = "";
        root._gifSourcePath = "";
        root.gifOutputPath = "";
        root._pendingStart = false;
        root._pendingStop = false;
        root._settling = false;
        root._discard = false;
        root._deadProbes = 0;
        root._gifPending = false;
        root._gifConvertStarted = false;
        root._checkKind = "";
        root._checkPath = "";
        root.lastExitCode = 0;
        stopTimeout.stop();
        hardStopTimeout.stop();
        exitWatchdog.stop();
        gifConvertDelay.stop();
        convertTimeout.stop();
        if (aliveProbe.running)
            aliveProbe.running = false;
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
            root._pendingStop = false;
            if (slurpProcess.running)
                slurpProcess.running = false;
            if (ensureDirectory.running)
                ensureDirectory.running = false;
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
            root._gifPending = false;
            root._gifConvertStarted = false;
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
        root.state = "finalizing";
        if (root.recordingType === "gif") {
            root._gifPending = true;
            gifConvertDelay.restart();
            return;
        }
        root.beginOutputCheck("video", root.outputPath);
    }

    function beginOutputCheck(kind, path) {
        root._checkKind = String(kind || "");
        root._checkPath = String(path || "");
        if (root._checkPath === "") {
            root.reportError(root._checkKind === "gif" ? I18n.tr("GIF conversion failed") : I18n.tr("Recording file was not written"));
            return;
        }
        outputCheck.command = ["test", "-s", root._checkPath];
        outputCheck.running = true;
    }

    function completeWithPath() {
        root.finishedAtMs = Date.now();
        root._nowMs = root.finishedAtMs;
        root._settling = true;
        root.state = "completed";
        root.finished(root.outputPath);
    }

    function convertGif() {
        const source = root._gifSourcePath !== "" ? root._gifSourcePath : root.outputPath;
        root.gifOutputPath = source.replace(/\.mp4$/, ".gif");
        root.state = "finalizing";
        root._gifConvertStarted = true;
        if (source === "" || root.gifOutputPath === "" || root.gifOutputPath === source) {
            root.reportError(I18n.tr("GIF conversion failed"));
            return;
        }
        convertProcess.command = ["ffmpeg", "-y", "-i", source, "-vf", "fps=15,scale=800:-1:flags=lanczos,split[s0][s1];[s0]palettegen[p];[s1][p]paletteuse", root.gifOutputPath];
        convertProcess.running = true;
        convertTimeout.restart();
    }

    function finishGif() {
        if (root.state === "completed")
            return;
        root.beginOutputCheck("gif", root.gifOutputPath);
    }

    property string gifOutputPath: ""

    Component.onCompleted: root.probeBackend()

    Component.onDestruction: {
        elapsedTimer.stop();
        stopTimeout.stop();
        hardStopTimeout.stop();
        exitWatchdog.stop();
        gifConvertDelay.stop();
        convertTimeout.stop();
        if (aliveProbe.running)
            aliveProbe.running = false;
        if (recorder.running)
            recorder.signal(15);
        if (slurpProcess.running)
            slurpProcess.running = false;
        if (ensureDirectory.running)
            ensureDirectory.running = false;
        if (convertProcess.running)
            convertProcess.running = false;
        if (outputCheck.running)
            outputCheck.running = false;
        if (cleanupProcess.running)
            cleanupProcess.running = false;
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
            if (root.state !== "starting" || !root._pendingStart)
                return;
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
        running: root.isRecording && root.startedAtMs > 0 && !root._settling
        onTriggered: {
            if (root.state !== "recording" || root._settling)
                return;
            if (root.elapsedMs < 1200)
                return;
            if (ensureDirectory.running || aliveProbe.running || recorder.running === false)
                return;
            aliveProbe.command = ["python3", Paths.systemScriptsDir + "/process-match.py", root.backendBinary, root.outputPath];
            aliveProbe.running = true;
        }
    }

    Process {
        id: aliveProbe
        onExited: exitCode => {
            if (exitCode !== 1 || root.state !== "recording" || root._settling)
                return;
            root._deadProbes += 1;
            if (root._deadProbes < 2)
                return;
            if (root.state === "recording")
                root.handleRecorderExit(1);
        }
    }

    Process {
        id: recorder
        onExited: exitCode => root.handleRecorderExit(exitCode)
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
        id: convertTimeout
        interval: 60000
        repeat: false
        onTriggered: {
            if (convertProcess.running)
                convertProcess.signal(9);
        }
    }

    Process {
        id: convertProcess
        onExited: exitCode => {
            convertTimeout.stop();
            if (root._discard)
                return;
            if (exitCode === 0) {
                root.finishGif();
                return;
            }
            root.reportError(I18n.tr("GIF conversion failed"));
        }
    }

    Process {
        id: outputCheck
        onExited: exitCode => {
            const kind = root._checkKind;
            root._checkKind = "";
            if (root._discard)
                return;
            if (exitCode !== 0) {
                root.reportError(kind === "gif" ? I18n.tr("GIF conversion failed") : I18n.tr("Recording file was not written"));
                return;
            }
            if (kind === "gif") {
                const rawPath = root._gifSourcePath;
                root.outputPath = root.gifOutputPath;
                if (rawPath !== "" && rawPath !== root.outputPath) {
                    cleanupProcess.command = ["rm", "-f", rawPath];
                    cleanupProcess.running = true;
                }
            }
            root.completeWithPath();
        }
    }

    Process {
        id: cleanupProcess
        onExited: exitCode => {
            if (exitCode !== 0)
                console.warn("[RecordingService] Failed to remove raw GIF source");
        }
    }

    Process {
        id: slurpProcess
        command: ["slurp"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.state !== "starting")
                    return;
                const geometry = String(this.text || "").trim();
                if (geometry.length === 0) {
                    root.state = "idle";
                    return;
                }
                root.targetGeometry = geometry;
                root._pendingStart = true;
                root.state = "starting";
                root.recordingType = "video";
                root.outputDirectory = root.expandHome(root.directoryFor("video"));
                root.outputPath = root.outputDirectory + "/Nyxuri_" + root.stampNow() + ".mp4";
                root._gifSourcePath = "";
                ensureDirectory.running = false;
                ensureDirectory.command = ["mkdir", "-p", root.outputDirectory];
                ensureDirectory.running = true;
            }
        }
        onExited: exitCode => {
            if (exitCode !== 0 && root.state === "starting" && !root._pendingStart) {
                root._pendingStart = false;
                root.state = "idle";
            }
        }
    }
}
