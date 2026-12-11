pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.commons.i18n

Singleton {
    id: root

    readonly property int focusTime: 25 * 60
    readonly property int breakTime: 5 * 60
    readonly property int longBreakTime: 15 * 60
    readonly property int cyclesBeforeLongBreak: 4
    readonly property int pomodoroSequenceDuration: focusTime * cyclesBeforeLongBreak + breakTime * (
                                                        cyclesBeforeLongBreak - 1) + longBreakTime

    property bool pomodoroRunning: false
    property bool pomodoroBreak: false
    property int pomodoroCycle: 0
    property real pomodoroStart: 0
    property int pomodoroSecondsLeft: focusTime

    property bool stopwatchRunning: false
    property real stopwatchStart: 0
    property int stopwatchTime: 0
    property var stopwatchLaps: []

    property string activeKind: ""

    readonly property bool pomodoroLongBreak: root.pomodoroBreak && root.pomodoroCycle + 1 === root.cyclesBeforeLongBreak
    readonly property int pomodoroLapDuration: root.pomodoroLongBreak ? root.longBreakTime : root.pomodoroBreak ? root.breakTime : root.focusTime
    readonly property bool hasActiveTimer: root.pomodoroRunning || root.stopwatchRunning || root.pomodoroSecondsLeft < root.focusTime || root.stopwatchTime > 0
    readonly property bool activeTimerRunning: root.pomodoroRunning || root.stopwatchRunning
    readonly property bool activeTimerIsStopwatch: root.activeKind === "stopwatch" || (root.activeKind !== "pomodoro" && root.stopwatchTime > 0)
    readonly property string activeTimerIcon: root.activeTimerIsStopwatch ? "av_timer" : root.pomodoroBreak ? "free_breakfast" : "timer"
    readonly property string activeTimerText: root.activeTimerIsStopwatch ? root.stopwatchText(root.stopwatchTime) : root.clockText(root.pomodoroSecondsLeft)

    readonly property string stateDir: Paths.stateHome
    readonly property string filePath: root.stateDir + "/nyxuri-timer.json"
    readonly property string legacyFilePath: root.stateDir + "/nyxuri-info-drawer.json"

    property bool storeReady: false
    property bool ready: false
    property bool pendingSave: false
    property bool timerFileMissing: false
    property string legacyText: ""

    function clockText(seconds) {
        const total = Math.max(0, Math.floor(Number(seconds) || 0));
        return Math.floor(total / 60).toString().padStart(2, "0") + ":" + (total % 60).toString().padStart(2, "0");
    }

    function stopwatchText(centiseconds) {
        const total = Math.max(0, Math.floor(Number(centiseconds) || 0));
        const minutes = Math.floor(total / 6000);
        const seconds = Math.floor((total % 6000) / 100);
        const tenths = Math.floor((total % 100) / 10);
        return minutes.toString().padStart(2, "0") + ":" + seconds.toString().padStart(2, "0") + "." + tenths;
    }

    function currentSeconds() {
        return Math.floor(Date.now() / 1000);
    }

    function currentCentiseconds() {
        return Math.floor(Date.now() / 10);
    }

    function normalizedPomodoroCycle(value) {
        const numberValue = Number(value);
        if (!Number.isFinite(numberValue))
            return 0;
        return Math.max(0, Math.floor(numberValue)) % root.cyclesBeforeLongBreak;
    }

    function pomodoroDurationFor(isBreak, cycle) {
        if (!isBreak)
            return root.focusTime;
        return root.normalizedPomodoroCycle(cycle) + 1 === root.cyclesBeforeLongBreak ? root.longBreakTime : root.breakTime;
    }

    function normalizedLaps(value) {
        if (!Array.isArray(value))
            return [];
        return value.filter(lap => Number.isFinite(Number(lap))).map(lap => Math.max(0, Math.floor(Number(lap))));
    }

    function scheduleSave() {
        root.pendingSave = true;
        if (!root.ready || !root.storeReady)
            return;
        saveTimer.restart();
    }

    function flushSave() {
        root.pendingSave = true;
        if (!root.ready || !root.storeReady)
            return;
        saveTimer.stop();
        root.save();
    }

    function save() {
        if (!root.storeReady || !root.ready)
            return;

        timerFile.setText(JSON.stringify({
                                             "schemaVersion": 1,
                                             "pomodoro": {
                                                 "running": root.pomodoroRunning,
                                                 "isBreak": root.pomodoroBreak,
                                                 "cycle": root.pomodoroCycle,
                                                 "start": root.pomodoroStart,
                                                 "secondsLeft": root.pomodoroSecondsLeft
                                             },
                                             "stopwatch": {
                                                 "running": root.stopwatchRunning,
                                                 "start": root.stopwatchStart,
                                                 "elapsed": root.stopwatchTime,
                                                 "laps": root.stopwatchLaps
                                             },
                                             "activeKind": root.activeKind
                                         }, null, 2));
        root.pendingSave = false;
    }

    function loadState(text) {
        const parsed = JSON.parse(text && text.trim().length > 0 ? text : "{}");
        const pomodoro = parsed.pomodoro && typeof parsed.pomodoro === "object" ? parsed.pomodoro : {};
        const stopwatch = parsed.stopwatch && typeof parsed.stopwatch === "object" ? parsed.stopwatch : {};
        const loadedCycle = Number(pomodoro.cycle);
        const loadedStart = Number(pomodoro.start);
        const loadedLeft = Number(pomodoro.secondsLeft);
        const loadedStopwatchStart = Number(stopwatch.start);
        const loadedStopwatchElapsed = Number(stopwatch.elapsed);
        const validStopwatchStart = Number.isFinite(loadedStopwatchStart) && loadedStopwatchStart > 0;

        root.pomodoroRunning = pomodoro.running === true;
        root.pomodoroBreak = pomodoro.isBreak === true;
        root.pomodoroCycle = Number.isFinite(loadedCycle) ? root.normalizedPomodoroCycle(loadedCycle) : 0;
        root.pomodoroStart = Number.isFinite(loadedStart) ? Math.max(0, Math.floor(loadedStart)) : 0;
        root.pomodoroSecondsLeft = Number.isFinite(loadedLeft) ? Math.max(0, Math.min(root.pomodoroLapDuration, Math.floor(loadedLeft))) : root.focusTime;
        root.stopwatchRunning = stopwatch.running === true && validStopwatchStart;
        root.stopwatchStart = validStopwatchStart ? Math.floor(loadedStopwatchStart) : 0;
        root.stopwatchTime = Number.isFinite(loadedStopwatchElapsed) ? Math.max(0, Math.floor(loadedStopwatchElapsed)) : 0;
        root.stopwatchLaps = root.normalizedLaps(stopwatch.laps);
        root.activeKind = ["pomodoro", "stopwatch"].indexOf(String(parsed.activeKind || "")) !== -1 ? String(parsed.activeKind) : "";
    }

    function loadLegacy(text) {
        const parsed = JSON.parse(text && text.trim().length > 0 ? text : "{}");
        root.loadState(JSON.stringify({
                                          "pomodoro": parsed.pomodoro,
                                          "stopwatch": parsed.stopwatch,
                                          "activeKind": parsed.pomodoro && parsed.pomodoro.running ? "pomodoro" : parsed.stopwatch && parsed.stopwatch.running ? "stopwatch" : ""
                                      }));
    }

    function persistPomodoro() {
        root.scheduleSave();
    }

    function notifyPomodoroStage() {
        let message = "";
        if (root.pomodoroLongBreak)
            message = I18n.tr("🌿 Long break: %1 minutes").arg(Math.floor(root.longBreakTime / 60));
        else if (root.pomodoroBreak)
            message = I18n.tr("☕ Break: %1 minutes").arg(Math.floor(root.breakTime / 60));
        else
            message = I18n.tr("🔴 Focus: %1 minutes").arg(Math.floor(root.focusTime / 60));

        ActionGateway.execute(["notify-send", I18n.tr("Pomodoro"), message, "-a", "Nyxuri Shell"], "timer:pomodoro-stage");
    }

    function refreshPomodoro() {
        if (!root.pomodoroRunning)
            return;

        const now = root.currentSeconds();
        let phaseStart = Number(root.pomodoroStart);
        let isBreak = root.pomodoroBreak;
        let cycle = root.normalizedPomodoroCycle(root.pomodoroCycle);
        let stateCorrected = cycle !== root.pomodoroCycle;
        let transitioned = false;

        if (!Number.isFinite(phaseStart) || phaseStart <= 0 || phaseStart > now) {
            phaseStart = now;
            stateCorrected = true;
        }

        let duration = root.pomodoroDurationFor(isBreak, cycle);
        while (now >= phaseStart + duration) {
            phaseStart += duration;
            if (isBreak)
                cycle = (cycle + 1) % root.cyclesBeforeLongBreak;
            isBreak = !isBreak;
            transitioned = true;
            duration = root.pomodoroDurationFor(isBreak, cycle);

            if (!isBreak && cycle === 0) {
                const fullSequences = Math.floor((now - phaseStart) / root.pomodoroSequenceDuration);
                if (fullSequences > 0)
                    phaseStart += fullSequences * root.pomodoroSequenceDuration;
            }
        }

        root.pomodoroBreak = isBreak;
        root.pomodoroCycle = cycle;
        root.pomodoroStart = phaseStart;
        root.pomodoroSecondsLeft = Math.max(0, duration - (now - phaseStart));

        if (transitioned || stateCorrected)
            root.scheduleSave();
        if (transitioned)
            root.notifyPomodoroStage();
    }

    function togglePomodoro() {
        if (root.pomodoroRunning) {
            root.refreshPomodoro();
            root.pomodoroRunning = false;
            root.activeKind = "pomodoro";
            root.flushSave();
            return;
        }

        const remaining = Math.max(0, Math.min(root.pomodoroLapDuration, root.pomodoroSecondsLeft));
        root.pomodoroStart = root.currentSeconds() - (root.pomodoroLapDuration - remaining);
        root.pomodoroRunning = true;
        root.activeKind = "pomodoro";
        root.flushSave();
    }

    function resetPomodoro() {
        root.pomodoroRunning = false;
        root.pomodoroBreak = false;
        root.pomodoroCycle = 0;
        root.pomodoroStart = root.currentSeconds();
        root.pomodoroSecondsLeft = root.focusTime;
        if (root.activeKind === "pomodoro")
            root.activeKind = "";
        root.flushSave();
    }

    function refreshStopwatch() {
        if (!root.stopwatchRunning)
            return;

        if (root.stopwatchStart <= 0)
            root.stopwatchStart = root.currentCentiseconds() - root.stopwatchTime;

        root.stopwatchTime = Math.max(0, root.currentCentiseconds() - root.stopwatchStart);
    }

    function toggleStopwatch() {
        if (root.stopwatchRunning)
            root.stopwatchPause();
        else
            root.stopwatchResume();
    }

    function stopwatchPause() {
        root.refreshStopwatch();
        root.stopwatchRunning = false;
        root.activeKind = "stopwatch";
        root.flushSave();
    }

    function stopwatchResume() {
        if (root.stopwatchTime === 0)
            root.stopwatchLaps = [];

        root.stopwatchStart = root.currentCentiseconds() - root.stopwatchTime;
        root.stopwatchRunning = true;
        root.activeKind = "stopwatch";
        root.flushSave();
    }

    function stopwatchReset() {
        root.stopwatchTime = 0;
        root.stopwatchStart = root.currentCentiseconds();
        root.stopwatchRunning = false;
        root.stopwatchLaps = [];
        if (root.activeKind === "stopwatch")
            root.activeKind = "";
        root.flushSave();
    }

    function stopwatchRecordLap() {
        if (!root.stopwatchRunning)
            return;

        root.refreshStopwatch();
        root.stopwatchLaps = [...root.stopwatchLaps, root.stopwatchTime];
        root.flushSave();
    }

    function toggleActiveTimer() {
        if (root.activeKind === "stopwatch")
            root.toggleStopwatch();
        else if (root.activeKind === "pomodoro")
            root.togglePomodoro();
        else if (root.pomodoroRunning || root.pomodoroSecondsLeft < root.focusTime)
            root.togglePomodoro();
        else if (root.stopwatchRunning || root.stopwatchTime > 0)
            root.toggleStopwatch();
        else
            root.togglePomodoro();
    }

    function resetActiveTimer() {
        if (root.activeTimerIsStopwatch)
            root.stopwatchReset();
        else
            root.resetPomodoro();
        root.activeKind = "";
    }

    Process {
        id: ensureStateDir
        command: ["mkdir", "-p", root.stateDir]
        running: true
        onExited: {
            root.storeReady = true;
            if (!root.ready)
                timerFile.reload();
            else if (root.pendingSave)
                root.save();
        }
    }

    FileView {
        id: timerFile
        path: root.filePath
        blockLoading: true
        blockWrites: true
        atomicWrites: true

        onLoaded: {
            let loaded = false;
            try {
                root.loadState(timerFile.text());
                loaded = true;
            } catch (error) {
                console.warn("TimerState failed to load; leaving the existing file untouched:", error);
            }
            root.ready = true;
            if (loaded)
                root.scheduleSave();
        }

        onLoadFailed: error => {
            if (!root.storeReady)
                return;

            if (error !== FileViewError.FileNotFound) {
                console.warn("TimerState failed to open; leaving the existing file untouched:", error);
                root.ready = true;
                return;
            }

            root.timerFileMissing = true;
            root.ready = true;
            legacyReader.running = true;
        }

        onSaveFailed: error => console.warn("TimerState failed to save:", error)
    }

    Process {
        id: legacyReader
        command: ["cat", root.legacyFilePath]
        property bool exited: false
        property bool streamed: false

        stdout: StdioCollector {
            onStreamFinished: {
                root.legacyText = this.text;
                legacyReader.streamed = true;
                root.maybeAdoptLegacy();
            }
        }

        onExited: (exitCode) => {
            legacyReader.exited = true;
            root.maybeAdoptLegacy();
        }
    }

    function maybeAdoptLegacy() {
        if (!root.timerFileMissing || !legacyReader.exited || !legacyReader.streamed)
            return;
        legacyReader.exited = false;
        legacyReader.streamed = false;
        try {
            root.loadLegacy(root.legacyText);
        } catch (error) {
            console.warn("TimerState legacy state unreadable; starting fresh:", error);
        }
        root.legacyText = "";
        root.scheduleSave();
    }

    Timer {
        id: saveTimer
        interval: 100
        repeat: false
        onTriggered: root.save()
    }

    Timer {
        id: pomodoroTimer
        interval: 1000
        running: root.pomodoroRunning
        repeat: true
        onTriggered: root.refreshPomodoro()
    }

    Timer {
        id: stopwatchTimer
        interval: 100
        running: root.stopwatchRunning
        repeat: true
        onTriggered: root.refreshStopwatch()
    }

    Component.onDestruction: {
        saveTimer.stop();
        if (root.pendingSave)
            root.save();
        pomodoroTimer.stop();
        stopwatchTimer.stop();
    }
}
