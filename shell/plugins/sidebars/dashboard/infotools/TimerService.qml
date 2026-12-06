pragma Singleton

import QtQuick
import Quickshell
import qs.services as Services

Singleton {
    id: root

    readonly property int focusTime: Services.TimerState.focusTime
    readonly property int breakTime: Services.TimerState.breakTime
    readonly property int longBreakTime: Services.TimerState.longBreakTime
    readonly property int cyclesBeforeLongBreak: Services.TimerState.cyclesBeforeLongBreak
    readonly property int pomodoroSequenceDuration: Services.TimerState.pomodoroSequenceDuration

    readonly property bool pomodoroRunning: Services.TimerState.pomodoroRunning
    readonly property bool pomodoroBreak: Services.TimerState.pomodoroBreak
    readonly property int pomodoroCycle: Services.TimerState.pomodoroCycle
    readonly property bool pomodoroLongBreak: Services.TimerState.pomodoroLongBreak
    readonly property int pomodoroLapDuration: Services.TimerState.pomodoroLapDuration
    readonly property int pomodoroSecondsLeft: Services.TimerState.pomodoroSecondsLeft

    readonly property bool stopwatchRunning: Services.TimerState.stopwatchRunning
    readonly property int stopwatchTime: Services.TimerState.stopwatchTime
    readonly property var stopwatchLaps: Services.TimerState.stopwatchLaps

    function currentSeconds() {
        return Services.TimerState.currentSeconds();
    }

    function currentCentiseconds() {
        return Services.TimerState.currentCentiseconds();
    }

    function normalizedPomodoroCycle(value) {
        return Services.TimerState.normalizedPomodoroCycle(value);
    }

    function pomodoroDurationFor(isBreak, cycle) {
        return Services.TimerState.pomodoroDurationFor(isBreak, cycle);
    }

    function syncFromStore() {
    }

    function persistPomodoro() {
        Services.TimerState.persistPomodoro();
    }

    function notifyPomodoroStage() {
        Services.TimerState.notifyPomodoroStage();
    }

    function refreshPomodoro() {
        Services.TimerState.refreshPomodoro();
    }

    function togglePomodoro() {
        Services.TimerState.togglePomodoro();
    }

    function resetPomodoro() {
        Services.TimerState.resetPomodoro();
    }

    function refreshStopwatch() {
        Services.TimerState.refreshStopwatch();
    }

    function toggleStopwatch() {
        Services.TimerState.toggleStopwatch();
    }

    function stopwatchPause() {
        Services.TimerState.stopwatchPause();
    }

    function stopwatchResume() {
        Services.TimerState.stopwatchResume();
    }

    function stopwatchReset() {
        Services.TimerState.stopwatchReset();
    }

    function stopwatchRecordLap() {
        Services.TimerState.stopwatchRecordLap();
    }
}
