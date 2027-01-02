pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import qs.services

Singleton {
    id: root

    signal brightnessChanged

    property var ddcMonitors: []
    property var pendingDdcMonitors: []
    property bool ddcRescanPending: false
    property int _ddcAvailable: -1
    property real fallbackBrightnessValue: 0.5
    property var monitors: []
    readonly property string focusedScreenName: CompositorDriver.currentOutput
    readonly property var activeScreen: root.getScreenByName(root.focusedScreenName) || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    readonly property var activeMonitor: root.getMonitorByName(root.focusedScreenName) || (root.monitors.length > 0 ? root.monitors[0] : null)
    readonly property real brightnessValue: root.activeMonitor ? root.activeMonitor.brightness : root.fallbackBrightnessValue

    QtObject {
        id: backlightState

        property bool available: false
        property string deviceName: ""
        property int maxBrightness: 100
        property real brightness: 0.5

        signal changed

        function refresh() {
            if (!readProc.running)
                readProc.running = true;
        }

        Component.onCompleted: refresh()

        readonly property Process readProc: Process {
            command: [Paths.systemScriptsDir + "/query-backlight.sh"]
            stdout: StdioCollector {
                onStreamFinished: {
                    const out = (this.text || "").trim();
                    if (!out) {
                        backlightState.available = false;
                        return;
                    }
                    const parts = out.split(",");
                    if (parts.length >= 5) {
                        backlightState.deviceName = parts[0];
                        const cur = parseFloat(parts[2]);
                        const max = parseFloat(parts[4]);
                        if (max > 0) {
                            backlightState.maxBrightness = max;
                            backlightState.brightness = cur / max;
                            backlightState.available = true;
                            backlightState.changed();
                        }
                    }
                }
            }
        }
    }

    Component.onCompleted: {
        root.rebuildMonitors();
    }

    // B8.4: external brightnessctl keys write sysfs directly; without a watch
    // the service stays stale and the island's brightness OSD never fires.
    FileView {
        path: backlightState.deviceName.length > 0 ? "/sys/class/backlight/" + backlightState.deviceName + "/brightness" : ""
        watchChanges: true
        onFileChanged: backlightState.refresh()
    }

    Connections {
        target: Quickshell

        function onScreensChanged() {
            root.rebuildMonitors();
        }
    }

    function rebuildMonitors() {
        for (let i = 0; i < root.monitors.length; i += 1)
            root.monitors[i].destroy();

        const next = [];
        for (let i = 0; i < Quickshell.screens.length; i += 1)
            next.push(monitorComponent.createObject(root, {
                screen: Quickshell.screens[i]
            }));

        root.monitors = next;
        root.rescanDdcMonitors();
    }

    Connections {
        target: backlightState
        function onChanged() {
            for (const monitor of root.monitors) {
                if (monitor.ready && !monitor.isDdc)
                    monitor.applyBacklight();
            }
        }
    }

    function backlightCommand(percent) {
        const command = ["brightnessctl", "--class", "backlight"];
        if (backlightState.deviceName.length > 0)
            command.push("--device", backlightState.deviceName);
        return command.concat(["s", percent + "%", "--quiet"]);
    }

    function clampBrightness(value, allowZero) {
        const numericValue = Number(value);
        const safeValue = isNaN(numericValue) ? root.fallbackBrightnessValue : numericValue;
        return Math.max(allowZero ? 0.0 : 0.01, Math.min(1.0, safeValue));
    }

    function normalizeConnectorName(name) {
        const raw = String(name || "").trim();
        if (raw.length === 0)
            return "";
        return raw.replace(/^card[0-9]+-/, "");
    }

    function getMonitorForScreen(screen) {
        if (!screen)
            return root.activeMonitor;
        return root.getMonitorByName(screen.name);
    }

    function getScreenByName(name) {
        const normalizedName = root.normalizeConnectorName(name);
        if (normalizedName.length === 0)
            return null;
        return Quickshell.screens.find(screen => root.normalizeConnectorName(screen.name) === normalizedName) || null;
    }

    function getMonitorByName(name) {
        const normalizedName = root.normalizeConnectorName(name);
        if (normalizedName.length === 0)
            return null;
        return root.monitors.find(m => root.normalizeConnectorName(m.screenName) === normalizedName) || null;
    }

    function setBrightness(val, allowZero) {
        root.setBrightnessForScreen(null, val, allowZero);
    }

    function setBrightnessForScreen(screen, val, allowZero) {
        const monitor = root.getMonitorForScreen(screen);
        if (monitor) {
            monitor.setBrightness(val, allowZero);
            return;
        }

        const safeVal = root.clampBrightness(val, allowZero);
        const pct = Math.round(safeVal * 100);
        fallbackBrightnessValue = safeVal;
        fallbackSetProc.exec(root.backlightCommand(pct));
        root.brightnessChanged();
    }

    function rescanDdcMonitors() {
        ddcDetectProcess.settled = true;
        root.ddcRescanPending = false;
        pendingDdcMonitors = [];
        if (ddcDetectProcess.running) {
            root.ddcRescanPending = true;
            ddcDetectProcess.running = false;
            return;
        }
        root.startDdcDetection();
    }

    function startDdcDetection() {
        root.ddcRescanPending = false;
        pendingDdcMonitors = [];
        if (root._ddcAvailable === 0) {
            root.ddcMonitors = [];
            root.initializeMonitor(0);
            return;
        }
        ddcDetectProcess.hasExited = false;
        ddcDetectProcess.lastExitCode = -1;
        if (root._ddcAvailable === -1) {
            ddcDetectProcess.probing = true;
            ddcDetectProcess.command = ["which", "ddcutil"];
        } else {
            ddcDetectProcess.probing = false;
            ddcDetectProcess.command = ["ddcutil", "detect", "--brief"];
        }
        ddcDetectProcess.settled = false;
        ddcDetectProcess.running = true;
    }

    function parseDdcBlock(data) {
        const block = String(data || "").trim();
        if (!block.startsWith("Display "))
            return;

        const lines = block.split("\n").map(line => line.trim());
        const busLine = lines.find(line => line.startsWith("I2C bus:"));
        const connectorLine = lines.find(line => line.startsWith("DRM connector:"));
        if (!busLine || !connectorLine)
            return;

        const busMatch = busLine.match(/\/dev\/i2c-([0-9]+)/);
        const connector = root.normalizeConnectorName(connectorLine.split(":").slice(1).join(":"));
        if (!busMatch || connector.length === 0)
            return;

        const next = pendingDdcMonitors.slice();
        next.push({
            name: connector,
            busNum: busMatch[1]
        });
        pendingDdcMonitors = next;
    }

    function initializeMonitor(index) {
        if (index >= root.monitors.length)
            return;
        root.monitors[index].initialize();
    }

    Process {
        id: ddcDetectProcess

        command: ["which", "ddcutil"]
        property bool settled: false
        property bool probing: true
        property bool hasExited: false
        property int lastExitCode: -1

        stdout: SplitParser {
            splitMarker: "\n\n"
            onRead: data => {
                if (!ddcDetectProcess.probing)
                    root.parseDdcBlock(data);
            }
        }

        function finishDetection() {
            if (ddcDetectProcess.running)
                return;
            if (!ddcDetectProcess.settled) {
                ddcDetectProcess.settled = true;
                if (ddcDetectProcess.probing) {
                    ddcDetectProcess.probing = false;
                    if (!root.ddcRescanPending && ddcDetectProcess.hasExited) {
                        if (ddcDetectProcess.lastExitCode === 0) {
                            root._ddcAvailable = 1;
                            root.startDdcDetection();
                            return;
                        }
                        root._ddcAvailable = 0;
                    }
                    root.ddcMonitors = [];
                    root.pendingDdcMonitors = [];
                    root.initializeMonitor(0);
                } else {
                    root.ddcMonitors = root.pendingDdcMonitors;
                    root.pendingDdcMonitors = [];
                    root.initializeMonitor(0);
                }
            }
            if (root.ddcRescanPending)
                root.startDdcDetection();
        }

        onRunningChanged: {
            if (ddcDetectProcess.running)
                return;
            Qt.callLater(ddcDetectProcess.finishDetection);
        }

        onExited: exitCode => {
            ddcDetectProcess.lastExitCode = exitCode;
            ddcDetectProcess.hasExited = true;
            ddcDetectProcess.finishDetection();
        }
    }

    Process {
        id: fallbackSetProc
        onExited: backlightState.refresh()
    }

    Component {
        id: monitorComponent

        QtObject {
            id: monitor

            required property var screen
            readonly property string screenName: screen ? screen.name : ""
            property bool isDdc: false
            property string busNum: ""
            property int rawMaxBrightness: 100
            property real brightness: root.fallbackBrightnessValue
            property bool ready: false
            property bool pendingSync: false
            property bool reading: false

            onBrightnessChanged: {
                if (reading)
                    return;

                root.fallbackBrightnessValue = brightness;
                root.brightnessChanged();

                if (!ready) {
                    pendingSync = true;
                    return;
                }

                scheduleSync();
            }

            function initialize() {
                ready = false;
                pendingSync = false;

                const connectorName = root.normalizeConnectorName(screenName);
                const match = root.ddcMonitors.find(m => root.normalizeConnectorName(m.name) === connectorName);
                isDdc = !!match;
                busNum = match ? match.busNum : "";
                refresh();
            }

            function applyBacklight() {
                if (!backlightState.available)
                    return;
                const previous = brightness;
                reading = true;
                rawMaxBrightness = backlightState.maxBrightness;
                brightness = backlightState.brightness;
                reading = false;
                root.fallbackBrightnessValue = brightness;
                // The reading guard above suppresses monitor.onBrightnessChanged,
                // so an external sysfs write has to announce itself here.
                if (Math.abs(previous - brightness) > 0.0001)
                    root.brightnessChanged();
            }

            function finishRead() {
                reading = false;
                ready = true;
                if (pendingSync) {
                    pendingSync = false;
                    scheduleSync();
                }
                root.initializeMonitor(root.monitors.indexOf(monitor) + 1);
            }

            function refresh() {
                if (!isDdc) {
                    applyBacklight();
                    finishRead();
                    return;
                }
                reading = true;
                readProcess.command = ["ddcutil", "-b", busNum, "getvcp", "10", "--brief"];
                readProcess.running = true;
            }

            function parseReadOutput(text) {
                const data = String(text || "").trim();
                if (data.length === 0)
                    return;

                if (isDdc) {
                    const fields = data.split(/\s+/);
                    if (fields.length < 5)
                        return;
                    const current = parseInt(fields[3]);
                    const max = parseInt(fields[4]);
                    if (!isNaN(current) && !isNaN(max) && max > 0) {
                        rawMaxBrightness = max;
                        brightness = Math.max(0, Math.min(1, current / max));
                    }
                    return;
                }
            }

            function setBrightness(value, allowZero) {
                brightness = root.clampBrightness(value, allowZero);
            }

            function scheduleSync() {
                if (isDdc)
                    ddcSetTimer.restart();
                else
                    syncBrightness();
            }

            function syncBrightness() {
                const safeBrightness = Math.max(0, Math.min(1, brightness));
                if (isDdc) {
                    const rawValue = Math.max(1, Math.floor(safeBrightness * rawMaxBrightness));
                    setProcess.exec(["ddcutil", "-b", busNum, "setvcp", "10", String(rawValue)]);
                    return;
                }

                const percent = Math.round(safeBrightness * 100);
                setProcess.exec(root.backlightCommand(percent));
            }

            readonly property Process readProcess: Process {
                stdout: StdioCollector {
                    onStreamFinished: monitor.parseReadOutput(this.text)
                }

                onExited: monitor.finishRead()
            }

            readonly property Process setProcess: Process {
                onExited: {
                    if (!monitor.isDdc)
                        backlightState.refresh();
                }
            }

            readonly property Timer ddcSetTimer: Timer {
                id: ddcSetTimer

                interval: 300
                running: false
                repeat: false
                onTriggered: monitor.syncBrightness()
            }
        }
    }

    Component.onDestruction: {
        if (ddcDetectProcess)
            ddcDetectProcess.running = false;
        if (fallbackSetProc)
            fallbackSetProc.running = false;
    }
}
